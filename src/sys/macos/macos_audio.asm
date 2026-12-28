; src/sys/macos/macos_audio.asm - macOS AudioToolbox (AudioQueue) PCM Playback
; 100% Pure x86-64 NASM Assembly (nasm -f macho64 -Iinclude/).
; Cleanly returns 0 (silent/WAV fallback, zero crash) on headless macOS CI runners.
;
; Exports:
;   alsa_init(edi=sample_rate, esi=channels) -> eax (1=active, 0=fallback)
;   alsa_write_pcm(rdi=s16_buf, esi=num_frames) -> rax (frames written, or 0)
;   alsa_is_active() -> eax (1=active, 0=inactive)
;   alsa_close()

default rel

%define AQ_NUM_BUFS             4
%define AQ_BUF_BYTES            16384

; AudioStreamBasicDescription (40 bytes)
%define ASBD_SAMPLE_RATE        0       ; Float64
%define ASBD_FORMAT_ID          8       ; UInt32 ('lpcm' = 0x6C70636D)
%define ASBD_FORMAT_FLAGS       12      ; UInt32 (kLinearPCMFormatFlagIsSignedInteger|IsPacked = 12)
%define ASBD_BYTES_PER_PKT      16      ; UInt32
%define ASBD_FRAMES_PER_PKT     20      ; UInt32
%define ASBD_BYTES_PER_FRAME    24      ; UInt32
%define ASBD_CHANNELS           28      ; UInt32
%define ASBD_BITS_PER_CHAN      32      ; UInt32
%define ASBD_RESERVED           36      ; UInt32

%define K_AUDIO_FORMAT_LPCM     0x6C70636D
%define K_LPCM_S16_PACKED       12

; AudioQueueBuffer offsets (x86-64 LP64)
%define AQB_CAPACITY            0       ; UInt32
%define AQB_AUDIO_DATA          8       ; void*
%define AQB_BYTE_SIZE           16      ; UInt32

extern _AudioQueueNewOutput
extern _AudioQueueAllocateBuffer
extern _AudioQueueEnqueueBuffer
extern _AudioQueueStart
extern _AudioQueueStop
extern _AudioQueueDispose
extern mem_copy

section .bss
alignb 8
g_aq_ref:               resq 1
g_aq_bufs:              resq AQ_NUM_BUFS
g_aq_buf_free:          resb AQ_NUM_BUFS
                        resb 4
g_aq_active:            resd 1
g_aq_rate:              resd 1
g_aq_channels:          resd 1
g_aq_frame_bytes:       resd 1

section .text

global alsa_init, alsa_write_pcm, alsa_is_active, alsa_close

; ============================================================================
; Internal: aq_output_callback(rdi=userData, rsi=inAQ, rdx=inBuffer)
; Invoked by AudioToolbox when a queued buffer finishes playing; marks slot free.
; ============================================================================
aq_output_callback:
    lea rax, [rel g_aq_bufs]
    lea rcx, [rel g_aq_buf_free]
    xor r8d, r8d
.find:
    cmp r8d, AQ_NUM_BUFS
    jae .done
    cmp [rax + r8 * 8], rdx
    jne .next
    mov byte [rcx + r8], 1
    ret
.next:
    inc r8d
    jmp .find
.done:
    ret

; ============================================================================
; alsa_init(edi=sample_rate, esi=channels) -> eax (1=active, 0=fallback)
; ============================================================================
alsa_init:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    and rsp, -16
    sub rsp, 64                 ; [rsp+0..39]=ASBD, [rsp+48]=stack arg 7

    ; Close any existing queue first
    cmp dword [rel g_aq_active], 0
    je .set_defaults
    push rdi
    push rsi
    call alsa_close
    pop rsi
    pop rdi

.set_defaults:
    mov r12d, edi               ; sample_rate
    test r12d, r12d
    jg .chk_ch
    mov r12d, 44100
.chk_ch:
    mov r13d, esi               ; channels
    cmp r13d, 1
    je .ch_ok
    cmp r13d, 2
    je .ch_ok
    mov r13d, 2
.ch_ok:
    mov [rel g_aq_rate], r12d
    mov [rel g_aq_channels], r13d
    lea ebx, [r13d * 2]         ; bytes_per_frame = channels * 2
    mov [rel g_aq_frame_bytes], ebx

    ; Fill 40-byte AudioStreamBasicDescription (S16_LE packed interleaved)
    cvtsi2sd xmm0, r12d
    movsd [rsp + ASBD_SAMPLE_RATE], xmm0
    mov dword [rsp + ASBD_FORMAT_ID], K_AUDIO_FORMAT_LPCM
    mov dword [rsp + ASBD_FORMAT_FLAGS], K_LPCM_S16_PACKED
    mov [rsp + ASBD_BYTES_PER_PKT], ebx
    mov dword [rsp + ASBD_FRAMES_PER_PKT], 1
    mov [rsp + ASBD_BYTES_PER_FRAME], ebx
    mov [rsp + ASBD_CHANNELS], r13d
    mov dword [rsp + ASBD_BITS_PER_CHAN], 16
    mov dword [rsp + ASBD_RESERVED], 0

    ; AudioQueueNewOutput(&asbd, cb, NULL, NULL, NULL, 0, &g_aq_ref)
    mov rdi, rsp
    lea rsi, [rel aq_output_callback]
    xor edx, edx                ; inUserData = NULL
    xor ecx, ecx                ; inCallbackRunLoop = NULL (internal AQ thread)
    xor r8d, r8d                ; inCallbackRunLoopMode = NULL
    xor r9d, r9d                ; inFlags = 0
    lea rax, [rel g_aq_ref]
    mov [rsp + 0 + 48], rax     ; temporary save
    ; Pass 7th arg at [rsp + 0] on a 16-byte aligned sub-frame
    sub rsp, 16
    mov [rsp + 0], rax
    lea rdi, [rsp + 16]         ; &asbd
    call _AudioQueueNewOutput
    add rsp, 16
    test eax, eax
    jnz .fail_clean

    ; Allocate AQ_NUM_BUFS buffers
    xor ebx, ebx
.alloc_loop:
    cmp ebx, AQ_NUM_BUFS
    jae .start_q
    mov rdi, [rel g_aq_ref]
    mov esi, AQ_BUF_BYTES
    lea rdx, [rel g_aq_bufs]
    lea rdx, [rdx + rbx * 8]
    call _AudioQueueAllocateBuffer
    test eax, eax
    jnz .fail_dispose
    lea rcx, [rel g_aq_buf_free]
    mov byte [rcx + rbx], 1
    inc ebx
    jmp .alloc_loop

.start_q:
    mov rdi, [rel g_aq_ref]
    xor esi, esi                ; inStartTime = NULL (immediate)
    call _AudioQueueStart
    test eax, eax
    jnz .fail_dispose

    mov dword [rel g_aq_active], 1
    mov eax, 1
    jmp .done

.fail_dispose:
    mov rdi, [rel g_aq_ref]
    test rdi, rdi
    jz .fail_clean
    mov esi, 1
    call _AudioQueueDispose
.fail_clean:
    mov qword [rel g_aq_ref], 0
    mov dword [rel g_aq_active], 0
    xor eax, eax
.done:
    lea rsp, [rbp - 24]
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; alsa_write_pcm(rdi=s16_buf, esi=num_frames) -> rax (frames written or 0)
; ============================================================================
alsa_write_pcm:
    cmp dword [rel g_aq_active], 0
    je .ret0
    test rdi, rdi
    jz .ret0
    test esi, esi
    jle .ret0

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    and rsp, -16

    mov r12, rdi                ; s16_buf
    mov r13d, esi               ; num_frames

    ; Find a free AudioQueueBuffer slot
    lea rcx, [rel g_aq_buf_free]
    xor ebx, ebx
.find_slot:
    cmp ebx, AQ_NUM_BUFS
    jae .no_buf
    xor eax, eax
    xchg al, [rcx + rbx]
    test al, al
    jnz .got_slot
    inc ebx
    jmp .find_slot

.got_slot:
    lea rax, [rel g_aq_bufs]
    mov r14, [rax + rbx * 8]    ; AudioQueueBufferRef

    ; Clamp bytes to AQ_BUF_BYTES
    mov eax, [rel g_aq_frame_bytes]
    imul eax, r13d
    cmp eax, AQ_BUF_BYTES
    jbe .bytes_ok
    mov eax, AQ_BUF_BYTES
    xor edx, edx
    div dword [rel g_aq_frame_bytes]
    mov r13d, eax
    imul eax, [rel g_aq_frame_bytes]
.bytes_ok:
    mov [r14 + AQB_BYTE_SIZE], eax

    ; Copy PCM samples into AudioQueueBuffer->mAudioData
    mov rdi, [r14 + AQB_AUDIO_DATA]
    mov rsi, r12
    mov edx, eax
    call mem_copy

    ; AudioQueueEnqueueBuffer(g_aq_ref, buf, 0, NULL)
    mov rdi, [rel g_aq_ref]
    mov rsi, r14
    xor edx, edx
    xor ecx, ecx
    call _AudioQueueEnqueueBuffer
    test eax, eax
    jnz .reclaim_fail

    mov eax, r13d
    jmp .done

.reclaim_fail:
    lea rcx, [rel g_aq_buf_free]
    mov byte [rcx + rbx], 1
.no_buf:
    xor eax, eax
.done:
    lea rsp, [rbp - 32]
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.ret0:
    xor eax, eax
    ret

; ============================================================================
; alsa_is_active() -> eax (1 if active, 0 otherwise)
; ============================================================================
alsa_is_active:
    mov eax, [rel g_aq_active]
    ret

; ============================================================================
; alsa_close()
; ============================================================================
alsa_close:
    mov rax, [rel g_aq_ref]
    test rax, rax
    jz .ret_fast

    push rbp
    mov rbp, rsp
    and rsp, -16

    mov rdi, [rel g_aq_ref]
    mov esi, 1                  ; immediate = true
    call _AudioQueueStop

    mov rdi, [rel g_aq_ref]
    mov esi, 1
    call _AudioQueueDispose

    mov qword [rel g_aq_ref], 0
    mov dword [rel g_aq_active], 0
    leave
.ret_fast:
    ret
