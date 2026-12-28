; src/sys/alsa.asm - Raw Linux Kernel ALSA PCM ioctl Playback (Zero libasound.so!)
; Direct /dev/snd/pcmC*D*p openat + SNDRV_PCM_IOCTL_* syscalls on x86-64 Linux.
; Cleanly returns 0 (silent/WAV fallback, zero crash) when audio devices are unavailable.
;
; Exports:
;   alsa_init(edi=sample_rate, esi=channels) -> eax (1=active, 0=unavailable/fallback)
;   alsa_write_pcm(rdi=s16_buf, esi=num_frames) -> rax (frames written, or 0 if inactive)
;   alsa_is_active() -> eax (1 if open and configured, 0 otherwise)
;   alsa_close()

%include "syscall.inc"
%include "abi.inc"

extern sys_openat, sys_close, sys_ioctl
extern mem_zero

; ============================================================================
; Exact Linux x86-64 ALSA UAPI Constants (/usr/include/sound/asound.h)
; ============================================================================
%define SNDRV_PCM_IOCTL_PVERSION        0x80044100
%define SNDRV_PCM_IOCTL_HW_REFINE       0xC2604110
%define SNDRV_PCM_IOCTL_HW_PARAMS       0xC2604111
%define SNDRV_PCM_IOCTL_SW_PARAMS       0xC0884113
%define SNDRV_PCM_IOCTL_PREPARE         0x00004140
%define SNDRV_PCM_IOCTL_DROP            0x00004143
%define SNDRV_PCM_IOCTL_DRAIN           0x00004144
%define SNDRV_PCM_IOCTL_WRITEI_FRAMES   0x40184150

; struct snd_pcm_hw_params (608 bytes)
%define HWP_SIZE                608
%define HWP_FLAGS               0
%define HWP_MASKS               4       ; 3 * 32 bytes (ACCESS=0, FORMAT=1, SUBFORMAT=2)
%define HWP_MASK_ACCESS         4       ; mask[0]
%define HWP_MASK_FORMAT         36      ; mask[1]
%define HWP_MASK_SUBFORMAT      68      ; mask[2]
%define HWP_INTERVALS           260     ; 12 * 12 bytes (first_interval = 8)
%define HWP_INT_SAMPLE_BITS     260     ; idx 0 (param 8)
%define HWP_INT_FRAME_BITS      272     ; idx 1 (param 9)
%define HWP_INT_CHANNELS        284     ; idx 2 (param 10)
%define HWP_INT_RATE            296     ; idx 3 (param 11)
%define HWP_INT_PERIOD_TIME     308     ; idx 4 (param 12)
%define HWP_INT_PERIOD_SIZE     320     ; idx 5 (param 13)
%define HWP_INT_PERIOD_BYTES    332     ; idx 6 (param 14)
%define HWP_INT_PERIODS         344     ; idx 7 (param 15)
%define HWP_INT_BUFFER_TIME     356     ; idx 8 (param 16)
%define HWP_INT_BUFFER_SIZE     368     ; idx 9 (param 17)
%define HWP_INT_BUFFER_BYTES    380     ; idx 10 (param 18)
%define HWP_INT_TICK_TIME       392     ; idx 11 (param 19)
%define HWP_RMASK               512
%define HWP_CMASK               516
%define HWP_INFO                520
%define HWP_MSBITS              524
%define HWP_RATE_NUM            528
%define HWP_RATE_DEN            532
%define HWP_FIFO_SIZE           536

; snd_interval flags (offset +8): bit0=openmin, bit1=openmax, bit2=integer, bit3=empty
%define INT_FLAG_INTEGER        4

; Access / Format / Subformat bit indices
%define SNDRV_PCM_ACCESS_RW_INTERLEAVED 3   ; bit 3 -> 0x08
%define SNDRV_PCM_FORMAT_S16_LE         2   ; bit 2 -> 0x04
%define SNDRV_PCM_SUBFORMAT_STD         0   ; bit 0 -> 0x01

; struct snd_pcm_sw_params (136 bytes)
%define SWP_SIZE                136
%define SWP_TSTAMP_MODE         0
%define SWP_PERIOD_STEP         4
%define SWP_AVAIL_MIN           16
%define SWP_START_THRESHOLD     32
%define SWP_STOP_THRESHOLD      40
%define SWP_SILENCE_THRESHOLD   48
%define SWP_SILENCE_SIZE        56
%define SWP_BOUNDARY            64

; struct snd_xferi (24 bytes)
%define XFERI_RESULT            0
%define XFERI_BUF               8
%define XFERI_FRAMES            16
%define XFERI_SIZE              24

%define EPIPE                   32
%define ESTRPIPE                86

section .rodata
alsa_dev_0: db "/dev/snd/pcmC0D0p", 0
alsa_dev_1: db "/dev/snd/pcmC1D0p", 0
alsa_dev_2: db "/dev/snd/pcmC0D3p", 0

section .data
align 8
alsa_dev_table:
    dq alsa_dev_0
    dq alsa_dev_1
    dq alsa_dev_2
%define ALSA_DEV_COUNT 3
g_alsa_fd:          dd -1
g_alsa_active:      dd 0
g_alsa_rate:        dd 44100
g_alsa_channels:    dd 2
g_alsa_pversion:    dd 0
g_alsa_period_sz:   dd 1024
g_alsa_buffer_sz:   dd 4096

section .text

global alsa_init, alsa_write_pcm, alsa_is_active, alsa_close

; ============================================================================
; Internal: alsa_fill_hw_params(rdi=hwp_ptr, esi=rate, edx=channels)
; Initializes snd_pcm_hw_params with all-open masks/intervals then narrows
; to S16_LE, RW_INTERLEAVED, STD subformat, requested channels & sample rate.
; ============================================================================
alsa_fill_hw_params:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi               ; rate
    mov r13d, edx               ; channels

    mov rdi, rbx
    mov esi, HWP_SIZE
    call mem_zero

    ; Set rmask = 0xFFFFFFFF (refine all parameters)
    mov dword [rbx + HWP_RMASK], 0xFFFFFFFF

    ; Mask 0: ACCESS = SNDRV_PCM_ACCESS_RW_INTERLEAVED (bit 3)
    mov dword [rbx + HWP_MASK_ACCESS], (1 << SNDRV_PCM_ACCESS_RW_INTERLEAVED)
    ; Mask 1: FORMAT = SNDRV_PCM_FORMAT_S16_LE (bit 2)
    mov dword [rbx + HWP_MASK_FORMAT], (1 << SNDRV_PCM_FORMAT_S16_LE)
    ; Mask 2: SUBFORMAT = SNDRV_PCM_SUBFORMAT_STD (bit 0)
    mov dword [rbx + HWP_MASK_SUBFORMAT], (1 << SNDRV_PCM_SUBFORMAT_STD)

    ; Initialize all 12 intervals to [0, 0xFFFFFFFF], flags=0
    xor ecx, ecx
.init_int:
    cmp ecx, 12
    jae .set_params
    imul eax, ecx, 12
    mov dword [rbx + HWP_INTERVALS + rax + 0], 0
    mov dword [rbx + HWP_INTERVALS + rax + 4], 0xFFFFFFFF
    mov dword [rbx + HWP_INTERVALS + rax + 8], 0
    inc ecx
    jmp .init_int

.set_params:
    ; Channels = [channels, channels], integer
    mov [rbx + HWP_INT_CHANNELS + 0], r13d
    mov [rbx + HWP_INT_CHANNELS + 4], r13d
    mov dword [rbx + HWP_INT_CHANNELS + 8], INT_FLAG_INTEGER

    ; Rate = [rate, rate], integer
    mov [rbx + HWP_INT_RATE + 0], r12d
    mov [rbx + HWP_INT_RATE + 4], r12d
    mov dword [rbx + HWP_INT_RATE + 8], INT_FLAG_INTEGER

    ; Period size range: [256, 4096], integer
    mov dword [rbx + HWP_INT_PERIOD_SIZE + 0], 256
    mov dword [rbx + HWP_INT_PERIOD_SIZE + 4], 4096
    mov dword [rbx + HWP_INT_PERIOD_SIZE + 8], INT_FLAG_INTEGER

    ; Periods range: [2, 8], integer
    mov dword [rbx + HWP_INT_PERIODS + 0], 2
    mov dword [rbx + HWP_INT_PERIODS + 4], 8
    mov dword [rbx + HWP_INT_PERIODS + 8], INT_FLAG_INTEGER

    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; alsa_init(edi=sample_rate, esi=channels) -> eax (1=active, 0=fallback)
; Probes /dev/snd/pcmC0D0p, pcmC1D0p, pcmC0D3p via raw Linux syscalls.
; ============================================================================
alsa_init:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, HWP_SIZE + SWP_SIZE + 32
    ; Stack layout:
    ;   [rsp + 0 .. 607]    = struct snd_pcm_hw_params
    ;   [rsp + 608 .. 743]  = struct snd_pcm_sw_params
    ;   [rsp + 744 .. 747]  = int pversion

    ; Close any existing handle first
    cmp dword [rel g_alsa_fd], 0
    jl .defaults
    push rdi
    push rsi
    call alsa_close
    pop rsi
    pop rdi

.defaults:
    mov r12d, edi               ; sample_rate
    test r12d, r12d
    jnz .chk_ch
    mov r12d, 44100
.chk_ch:
    mov r13d, esi               ; channels
    cmp r13d, 1
    je .ch_ok
    cmp r13d, 2
    je .ch_ok
    mov r13d, 2
.ch_ok:
    mov [rel g_alsa_rate], r12d
    mov [rel g_alsa_channels], r13d

    xor r14d, r14d              ; device probe index
.probe_loop:
    cmp r14d, ALSA_DEV_COUNT
    jae .fail_all

    lea rax, [rel alsa_dev_table]
    mov rsi, [rax + r14 * 8]    ; path
    mov edi, AT_FDCWD
    mov edx, (O_RDWR | O_NONBLOCK)
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .next_dev

    mov r15d, eax               ; candidate pcm fd

    ; 1. Query protocol version: SNDRV_PCM_IOCTL_PVERSION
    mov dword [rsp + HWP_SIZE + SWP_SIZE], 0
    mov edi, r15d
    mov rsi, SNDRV_PCM_IOCTL_PVERSION
    lea rdx, [rsp + HWP_SIZE + SWP_SIZE]
    call sys_ioctl
    test rax, rax
    js .close_and_next
    mov eax, [rsp + HWP_SIZE + SWP_SIZE]
    mov [rel g_alsa_pversion], eax

    ; 2. Configure HW_PARAMS (try requested rate/ch, then 48000 Hz stereo fallback)
    mov rdi, rsp
    mov esi, r12d
    mov edx, r13d
    call alsa_fill_hw_params
    mov edi, r15d
    mov rsi, SNDRV_PCM_IOCTL_HW_PARAMS
    mov rdx, rsp
    call sys_ioctl
    test rax, rax
    jns .hw_ok

    ; Retry with 48000 Hz / 2 ch (common on HDMI / HDA codecs)
    mov rdi, rsp
    mov esi, 48000
    mov edx, 2
    call alsa_fill_hw_params
    mov edi, r15d
    mov rsi, SNDRV_PCM_IOCTL_HW_PARAMS
    mov rdx, rsp
    call sys_ioctl
    test rax, rax
    js .close_and_next
    mov dword [rel g_alsa_rate], 48000
    mov dword [rel g_alsa_channels], 2

.hw_ok:
    mov eax, [rsp + HWP_INT_PERIOD_SIZE]
    test eax, eax
    jnz .ps_ok
    mov eax, 1024
.ps_ok:
    mov [rel g_alsa_period_sz], eax
    mov ecx, [rsp + HWP_INT_BUFFER_SIZE]
    test ecx, ecx
    jnz .bs_ok
    mov ecx, 4096
.bs_ok:
    mov [rel g_alsa_buffer_sz], ecx

    ; 3. Configure SW_PARAMS (best effort: sets start_threshold so writes start immediately)
    lea rdi, [rsp + HWP_SIZE]
    mov esi, SWP_SIZE
    call mem_zero
    lea rbx, [rsp + HWP_SIZE]
    mov dword [rbx + SWP_PERIOD_STEP], 1
    mov eax, [rel g_alsa_period_sz]
    mov [rbx + SWP_AVAIL_MIN], rax
    mov [rbx + SWP_START_THRESHOLD], rax
    mov eax, [rel g_alsa_buffer_sz]
    mov [rbx + SWP_STOP_THRESHOLD], rax
    mov edi, r15d
    mov rsi, SNDRV_PCM_IOCTL_SW_PARAMS
    mov rdx, rbx
    call sys_ioctl
    ; Ignore SW_PARAMS failure if driver accepts default sw_params

    ; 4. SNDRV_PCM_IOCTL_PREPARE
    mov edi, r15d
    mov rsi, SNDRV_PCM_IOCTL_PREPARE
    xor edx, edx
    call sys_ioctl
    test rax, rax
    js .close_and_next

    ; Success!
    mov [rel g_alsa_fd], r15d
    mov dword [rel g_alsa_active], 1
    mov eax, 1
    jmp .done

.close_and_next:
    mov edi, r15d
    call sys_close
.next_dev:
    inc r14d
    jmp .probe_loop

.fail_all:
    mov dword [rel g_alsa_fd], -1
    mov dword [rel g_alsa_active], 0
    xor eax, eax

.done:
    add rsp, HWP_SIZE + SWP_SIZE + 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; alsa_write_pcm(rdi=s16_buf, esi=num_frames) -> rax (frames written or 0)
; Issues SNDRV_PCM_IOCTL_WRITEI_FRAMES with XRUN (-EPIPE) auto-recovery.
; ============================================================================
alsa_write_pcm:
    cmp dword [rel g_alsa_active], 0
    je .ret0
    test rdi, rdi
    jz .ret0
    test esi, esi
    jle .ret0

    push rbx
    push r12
    sub rsp, XFERI_SIZE + 8

    mov r12d, [rel g_alsa_fd]
    test r12d, r12d
    js .fail_0

    mov qword [rsp + XFERI_RESULT], 0
    mov [rsp + XFERI_BUF], rdi
    mov eax, esi
    mov [rsp + XFERI_FRAMES], rax

    mov edi, r12d
    mov rsi, SNDRV_PCM_IOCTL_WRITEI_FRAMES
    mov rdx, rsp
    call sys_ioctl
    test rax, rax
    jns .ok

    ; Recover from underrun (-EPIPE) or suspend (-ESTRPIPE)
    cmp rax, -EPIPE
    je .recover
    cmp rax, -ESTRPIPE
    je .recover
    ; -EAGAIN on nonblocking device: silently drop frame without error
    jmp .fail_0

.recover:
    mov edi, r12d
    mov rsi, SNDRV_PCM_IOCTL_PREPARE
    xor edx, edx
    call sys_ioctl
    test rax, rax
    js .fail_0
    mov qword [rsp + XFERI_RESULT], 0
    mov edi, r12d
    mov rsi, SNDRV_PCM_IOCTL_WRITEI_FRAMES
    mov rdx, rsp
    call sys_ioctl
    test rax, rax
    js .fail_0

.ok:
    mov rax, [rsp + XFERI_RESULT]
    jmp .out

.fail_0:
    xor eax, eax
.out:
    add rsp, XFERI_SIZE + 8
    pop r12
    pop rbx
    ret

.ret0:
    xor eax, eax
    ret

; ============================================================================
; alsa_is_active() -> eax (1 if ALSA PCM device is open and active, else 0)
; ============================================================================
alsa_is_active:
    mov eax, [rel g_alsa_active]
    ret

; ============================================================================
; alsa_close()
; Drops pending frames and closes /dev/snd/pcm* fd cleanly.
; ============================================================================
alsa_close:
    mov eax, [rel g_alsa_fd]
    test eax, eax
    js .done
    push rax
    mov edi, eax
    mov rsi, SNDRV_PCM_IOCTL_DROP
    xor edx, edx
    call sys_ioctl
    pop rdi
    call sys_close
    mov dword [rel g_alsa_fd], -1
    mov dword [rel g_alsa_active], 0
.done:
    ret
