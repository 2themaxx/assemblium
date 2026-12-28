; src/sys/win64/win64_audio.asm - Native Windows WinMM waveOut PCM Playback
; Assemblium v0.9.1 - 100% Pure x86-64 NASM Assembly (zero C, zero libc)
;
; Links strictly against winmm.lib (waveOutOpen, waveOutPrepareHeader,
; waveOutWrite, waveOutUnprepareHeader, waveOutReset, waveOutClose).
; Cleanly returns 0 (silent/WAV fallback, zero crash) when headless or no audio device.
;
; Exports:
;   alsa_init(edi=sample_rate, esi=channels) -> eax (1=active, 0=unavailable)
;   alsa_write_pcm(rdi=s16_buf, esi=num_frames) -> rax (frames written, or 0)
;   alsa_is_active() -> eax (1 if active, 0 otherwise)
;   alsa_close()

%include "src/sys/win64/abi_win64.inc"

extern mem_copy, mem_zero

; winmm.lib
extern waveOutOpen
extern waveOutPrepareHeader
extern waveOutWrite
extern waveOutUnprepareHeader
extern waveOutReset
extern waveOutClose

%define WAVE_MAPPER             0xFFFFFFFF
%define WAVE_FORMAT_PCM         1
%define WHDR_DONE               0x00000001
%define WHDR_PREPARED           0x00000002

%define WAVEHDR_SIZE            48
%define AUDIO_RING_SLOTS        4
%define AUDIO_SLOT_BYTES        16384

section .bss
alignb 16
g_hwaveout:         resq 1
g_audio_active:     resd 1
g_audio_rate:       resd 1
g_audio_channels:   resd 1
g_audio_ring_idx:   resd 1

alignb 16
g_wave_hdrs:        resb (AUDIO_RING_SLOTS * WAVEHDR_SIZE)
alignb 16
g_audio_bufs:       resb (AUDIO_RING_SLOTS * AUDIO_SLOT_BYTES)

section .text

global alsa_init, alsa_write_pcm, alsa_is_active, alsa_close

; ============================================================================
; alsa_is_active() -> eax (1 if waveOut device is open, 0 otherwise)
; ============================================================================
alsa_is_active:
    mov eax, [rel g_audio_active]
    ret

; ============================================================================
; alsa_init(edi=sample_rate, esi=channels) -> eax (1=active, 0=fallback)
; ============================================================================
alsa_init:
    push rbx
    push r12
    push r13
    sub rsp, 32                 ; [rsp..rsp+17] = WAVEFORMATEX (18 bytes)

    mov r12d, edi
    mov r13d, esi

    cmp dword [rel g_audio_active], 0
    je .defaults
    call alsa_close

.defaults:
    test r12d, r12d
    jnz .chk_ch
    mov r12d, 44100
.chk_ch:
    cmp r13d, 1
    je .ch_ok
    cmp r13d, 2
    je .ch_ok
    mov r13d, 2
.ch_ok:
    mov [rel g_audio_rate], r12d
    mov [rel g_audio_channels], r13d

    ; Populate WAVEFORMATEX
    mov word [rsp + 0], WAVE_FORMAT_PCM         ; wFormatTag
    mov [rsp + 2], r13w                         ; nChannels
    mov [rsp + 4], r12d                         ; nSamplesPerSec
    mov eax, r13d
    shl eax, 1                                  ; nBlockAlign = channels * 2
    mov [rsp + 12], ax
    imul eax, r12d                              ; nAvgBytesPerSec
    mov [rsp + 8], eax
    mov word [rsp + 14], 16                     ; wBitsPerSample
    mov word [rsp + 16], 0                      ; cbSize

    ; waveOutOpen(&g_hwaveout, WAVE_MAPPER, &wfx, 0, 0, 0)
    lea r10, [rsp]
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 64
    lea rcx, [rel g_hwaveout]
    mov edx, WAVE_MAPPER
    mov r8, r10
    xor r9d, r9d
    mov qword [rsp + 32], 0
    mov dword [rsp + 40], 0
    call waveOutOpen
    mov rsp, rbp
    pop rbp

    test eax, eax
    jnz .fail

    lea rdi, [rel g_wave_hdrs]
    mov esi, AUDIO_RING_SLOTS * WAVEHDR_SIZE
    call mem_zero
    mov dword [rel g_audio_ring_idx], 0
    mov dword [rel g_audio_active], 1
    mov eax, 1
    jmp .done

.fail:
    mov qword [rel g_hwaveout], 0
    mov dword [rel g_audio_active], 0
    xor eax, eax
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; alsa_write_pcm(rdi=s16_buf, esi=num_frames) -> rax (frames written or 0)
; ============================================================================
alsa_write_pcm:
    cmp dword [rel g_audio_active], 0
    je .ret0
    test rdi, rdi
    jz .ret0
    test esi, esi
    jle .ret0

    push rbx
    push r12
    push r13
    push r14

    mov r12, rdi                ; s16_buf
    mov eax, [rel g_audio_channels]
    shl eax, 1                  ; bytes_per_frame = ch * 2
    mov r14d, eax
    mov eax, esi
    imul eax, r14d              ; byte_len
    cmp eax, AUDIO_SLOT_BYTES
    jbe .len_ok
    mov eax, AUDIO_SLOT_BYTES
.len_ok:
    mov r13d, eax               ; clamped byte_len

    ; Pick next ring slot
    mov eax, [rel g_audio_ring_idx]
    mov ecx, eax
    inc ecx
    and ecx, (AUDIO_RING_SLOTS - 1)
    mov [rel g_audio_ring_idx], ecx

    lea rbx, [rel g_wave_hdrs]
    imul ecx, eax, WAVEHDR_SIZE
    add rbx, rcx                ; WAVEHDR*

    ; If previously prepared: if not yet done, drop silently; else unprepare
    test dword [rbx + 24], WHDR_PREPARED
    jz .prep_slot
    test dword [rbx + 24], WHDR_DONE
    jz .drop_frame

    push rax
    mov rcx, [rel g_hwaveout]
    mov rdx, rbx
    mov r8d, WAVEHDR_SIZE
    WIN64_CALL waveOutUnprepareHeader
    pop rax

.prep_slot:
    imul eax, eax, AUDIO_SLOT_BYTES
    lea rdi, [rel g_audio_bufs]
    add rdi, rax                ; slot_buf
    push rdi
    mov rsi, r12
    mov edx, r13d
    call mem_copy
    pop rdi

    mov [rbx + 0], rdi          ; lpData
    mov [rbx + 8], r13d         ; dwBufferLength
    mov dword [rbx + 12], 0
    mov qword [rbx + 16], 0
    mov dword [rbx + 24], 0     ; dwFlags
    mov dword [rbx + 28], 0
    mov qword [rbx + 32], 0
    mov qword [rbx + 40], 0

    mov rcx, [rel g_hwaveout]
    mov rdx, rbx
    mov r8d, WAVEHDR_SIZE
    WIN64_CALL waveOutPrepareHeader
    test eax, eax
    jnz .drop_frame

    mov rcx, [rel g_hwaveout]
    mov rdx, rbx
    mov r8d, WAVEHDR_SIZE
    WIN64_CALL waveOutWrite
    test eax, eax
    jnz .drop_frame

    ; Return frames written = byte_len / bytes_per_frame
    mov eax, r13d
    xor edx, edx
    div r14d
    jmp .done

.drop_frame:
    xor eax, eax
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.ret0:
    xor eax, eax
    ret

; ============================================================================
; alsa_close()
; ============================================================================
alsa_close:
    cmp dword [rel g_audio_active], 0
    je .ret
    push rbx
    push r12

    mov rcx, [rel g_hwaveout]
    test rcx, rcx
    jz .clr
    WIN64_CALL waveOutReset

    xor r12d, r12d
.unp_loop:
    cmp r12d, AUDIO_RING_SLOTS
    jae .close_dev
    imul eax, r12d, WAVEHDR_SIZE
    lea rbx, [rel g_wave_hdrs]
    add rbx, rax
    test dword [rbx + 24], WHDR_PREPARED
    jz .unp_next
    mov rcx, [rel g_hwaveout]
    mov rdx, rbx
    mov r8d, WAVEHDR_SIZE
    WIN64_CALL waveOutUnprepareHeader
.unp_next:
    inc r12d
    jmp .unp_loop

.close_dev:
    mov rcx, [rel g_hwaveout]
    WIN64_CALL waveOutClose
.clr:
    mov qword [rel g_hwaveout], 0
    mov dword [rel g_audio_active], 0
    pop r12
    pop rbx
.ret:
    ret
