// Translated from src/sys/alsa.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/sys/alsa.asm - Raw Linux Kernel ALSA PCM ioctl Playback (Zero libasound.so!)
// Direct /dev/snd/pcmC*D*p openat + SNDRV_PCM_IOCTL_* syscalls on x86-64 Linux.
// Cleanly returns 0 (silent/WAV fallback, zero crash) when audio devices are unavailable.
//
// Exports:
//   alsa_init(edi=sample_rate, esi=channels) -> eax (1=active, 0=unavailable/fallback)
//   alsa_write_pcm(rdi=s16_buf, esi=num_frames) -> rax (frames written, or 0 if inactive)
//   alsa_is_active() -> eax (1 if open and configured, 0 otherwise)
//   alsa_close()

// ============================================================================
// Exact Linux x86-64 ALSA UAPI Constants (/usr/include/sound/asound.h)
// ============================================================================

// struct snd_pcm_hw_params (608 bytes)

// snd_interval flags (offset +8): bit0=openmin, bit1=openmax, bit2=integer, bit3=empty

// Access / Format / Subformat bit indices

// struct snd_pcm_sw_params (136 bytes)

// struct snd_xferi (24 bytes)

.section .rodata, "a", %progbits
.balign 4
alsa_dev_0:
    .ascii "/dev/snd/pcmC0D0p"
    .byte 0
alsa_dev_1:
    .ascii "/dev/snd/pcmC1D0p"
    .byte 0
alsa_dev_2:
    .ascii "/dev/snd/pcmC0D3p"
    .byte 0

.section .data, "aw", %progbits
.balign 8
.balign 8
alsa_dev_table:
    .xword alsa_dev_0
    .xword alsa_dev_1
    .xword alsa_dev_2
g_alsa_fd:
    .word -1
g_alsa_active:
    .word 0
g_alsa_rate:
    .word 0xac44
g_alsa_channels:
    .word 2
g_alsa_pversion:
    .word 0
g_alsa_period_sz:
    .word 0x400
g_alsa_buffer_sz:
    .word 0x1000

.section .text, "ax", %progbits
.balign 16

.global alsa_init
.global alsa_write_pcm
.global alsa_is_active
.global alsa_close

// ============================================================================
// Internal: alsa_fill_hw_params(rdi=hwp_ptr, esi=rate, edx=channels)
// Initializes snd_pcm_hw_params with all-open masks/intervals then narrows
// to S16_LE, RW_INTERLEAVED, STD subformat, requested channels & sample rate.
// ============================================================================
alsa_fill_hw_params:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1    // rate
    mov w22, w2    // channels

    mov x0, x19
    mov w1, #608    // mov esi, HWP_SIZE
    call mem_zero

// Set rmask = 0xFFFFFFFF (refine all parameters)
    mov w14, #-1    // mov dword [rbx + HWP_RMASK], 0xFFFFFFFF
    str w14, [x19, #512]

// Mask 0: ACCESS = SNDRV_PCM_ACCESS_RW_INTERLEAVED (bit 3)
    mov w14, #8    // mov dword [rbx + HWP_MASK_ACCESS], (1 << SNDRV_PCM_ACCESS_RW_INTERLEAVED)
    str w14, [x19, #4]
// Mask 1: FORMAT = SNDRV_PCM_FORMAT_S16_LE (bit 2)
    mov w14, #4    // mov dword [rbx + HWP_MASK_FORMAT], (1 << SNDRV_PCM_FORMAT_S16_LE)
    str w14, [x19, #36]
// Mask 2: SUBFORMAT = SNDRV_PCM_SUBFORMAT_STD (bit 0)
    mov w14, #1    // mov dword [rbx + HWP_MASK_SUBFORMAT], (1 << SNDRV_PCM_SUBFORMAT_STD)
    str w14, [x19, #68]

// Initialize all 12 intervals to [0, 0xFFFFFFFF], flags=0
    mov w3, #0
alsa_fill_hw_params.init_int:
    cmp w3, #12
    b.hs alsa_fill_hw_params.set_params
    mov w13, #12
    mul w8, w3, w13
    add x16, x19, x8    // mov dword [rbx + HWP_INTERVALS + rax + 0], 0
    str wzr, [x16, #260]
    mov w14, #-1    // mov dword [rbx + HWP_INTERVALS + rax + 4], 0xFFFFFFFF
    add x16, x19, x8
    str w14, [x16, #264]
    add x16, x19, x8    // mov dword [rbx + HWP_INTERVALS + rax + 8], 0
    str wzr, [x16, #268]
    add w3, w3, #1
    b alsa_fill_hw_params.init_int

alsa_fill_hw_params.set_params:
// Channels = [channels, channels], integer
    str w22, [x19, #284]    // mov [rbx + HWP_INT_CHANNELS + 0], r13d
    str w22, [x19, #288]    // mov [rbx + HWP_INT_CHANNELS + 4], r13d
    mov w14, #4    // mov dword [rbx + HWP_INT_CHANNELS + 8], INT_FLAG_INTEGER
    str w14, [x19, #292]

// Rate = [rate, rate], integer
    str w21, [x19, #296]    // mov [rbx + HWP_INT_RATE + 0], r12d
    str w21, [x19, #300]    // mov [rbx + HWP_INT_RATE + 4], r12d
    mov w14, #4    // mov dword [rbx + HWP_INT_RATE + 8], INT_FLAG_INTEGER
    str w14, [x19, #304]

// Period size range: [256, 4096], integer
    mov w14, #256    // mov dword [rbx + HWP_INT_PERIOD_SIZE + 0], 256
    str w14, [x19, #320]
    mov w14, #4096    // mov dword [rbx + HWP_INT_PERIOD_SIZE + 4], 4096
    str w14, [x19, #324]
    mov w14, #4    // mov dword [rbx + HWP_INT_PERIOD_SIZE + 8], INT_FLAG_INTEGER
    str w14, [x19, #328]

// Periods range: [2, 8], integer
    mov w14, #2    // mov dword [rbx + HWP_INT_PERIODS + 0], 2
    str w14, [x19, #344]
    mov w14, #8    // mov dword [rbx + HWP_INT_PERIODS + 4], 8
    str w14, [x19, #348]
    mov w14, #4    // mov dword [rbx + HWP_INT_PERIODS + 8], INT_FLAG_INTEGER
    str w14, [x19, #352]

    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// alsa_init(edi=sample_rate, esi=channels) -> eax (1=active, 0=fallback)
// Probes /dev/snd/pcmC0D0p, pcmC1D0p, pcmC0D3p via raw Linux syscalls.
// ============================================================================
alsa_init:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #776    // sub rsp, HWP_SIZE + SWP_SIZE + 32
// Stack layout:
//   [rsp + 0 .. 607]    = struct snd_pcm_hw_params
//   [rsp + 608 .. 743]  = struct snd_pcm_sw_params
//   [rsp + 744 .. 747]  = int pversion

// Close any existing handle first
    adrp x16, g_alsa_fd
    ldr w14, [x16, :lo12:g_alsa_fd]
    cmp w14, #0
    b.lt alsa_init.defaults
    stp x1, x0, [x28, #-16]!
    call alsa_close
    ldp x1, x0, [x28], #16

alsa_init.defaults:
    mov w21, w0    // sample_rate
    cbnz w21, alsa_init.chk_ch
    mov w21, #44100
alsa_init.chk_ch:
    mov w22, w1    // channels
    cmp w22, #1
    b.eq alsa_init.ch_ok
    cmp w22, #2
    b.eq alsa_init.ch_ok
    mov w22, #2
alsa_init.ch_ok:
    adrp x16, g_alsa_rate
    str w21, [x16, :lo12:g_alsa_rate]
    adrp x16, g_alsa_channels
    str w22, [x16, :lo12:g_alsa_channels]

    mov w23, #0    // device probe index
alsa_init.probe_loop:
    cmp w23, #3    // cmp r14d, ALSA_DEV_COUNT
    b.hs alsa_init.fail_all

    adrp x8, alsa_dev_table
    add x8, x8, :lo12:alsa_dev_table
    ldr x1, [x8, x23, lsl #3]    // path
    mov w0, #-100    // mov edi, AT_FDCWD
    mov w2, #2050    // mov edx, (O_RDWR | O_NONBLOCK)
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi alsa_init.next_dev

    mov w24, w8    // candidate pcm fd

// 1. Query protocol version: SNDRV_PCM_IOCTL_PVERSION
    str wzr, [x28, #744]    // mov dword [rsp + HWP_SIZE + SWP_SIZE], 0
    mov w0, w24
    movz w1, #0x4100    // mov rsi, SNDRV_PCM_IOCTL_PVERSION
    movk w1, #0x8004, lsl #16
    add x2, x28, #744    // lea rdx, [rsp + HWP_SIZE + SWP_SIZE]
    call sys_ioctl
    cmp x8, #0
    b.mi alsa_init.close_and_next
    ldr w8, [x28, #744]    // mov eax, [rsp + HWP_SIZE + SWP_SIZE]
    adrp x16, g_alsa_pversion
    str w8, [x16, :lo12:g_alsa_pversion]

// 2. Configure HW_PARAMS (try requested rate/ch, then 48000 Hz stereo fallback)
    mov x0, x28
    mov w1, w21
    mov w2, w22
    call alsa_fill_hw_params
    mov w0, w24
    movz w1, #0x4111    // mov rsi, SNDRV_PCM_IOCTL_HW_PARAMS
    movk w1, #0xc260, lsl #16
    mov x2, x28
    call sys_ioctl
    cmp x8, #0
    b.pl alsa_init.hw_ok

// Retry with 48000 Hz / 2 ch (common on HDMI / HDA codecs)
    mov x0, x28
    mov w1, #48000
    mov w2, #2
    call alsa_fill_hw_params
    mov w0, w24
    movz w1, #0x4111    // mov rsi, SNDRV_PCM_IOCTL_HW_PARAMS
    movk w1, #0xc260, lsl #16
    mov x2, x28
    call sys_ioctl
    cmp x8, #0
    b.mi alsa_init.close_and_next
    mov w14, #48000
    adrp x16, g_alsa_rate
    str w14, [x16, :lo12:g_alsa_rate]
    mov w14, #2
    adrp x16, g_alsa_channels
    str w14, [x16, :lo12:g_alsa_channels]

alsa_init.hw_ok:
    ldr w8, [x28, #320]    // mov eax, [rsp + HWP_INT_PERIOD_SIZE]
    cbnz w8, alsa_init.ps_ok
    mov w8, #1024
alsa_init.ps_ok:
    adrp x16, g_alsa_period_sz
    str w8, [x16, :lo12:g_alsa_period_sz]
    ldr w3, [x28, #368]    // mov ecx, [rsp + HWP_INT_BUFFER_SIZE]
    cbnz w3, alsa_init.bs_ok
    mov w3, #4096
alsa_init.bs_ok:
    adrp x16, g_alsa_buffer_sz
    str w3, [x16, :lo12:g_alsa_buffer_sz]

// 3. Configure SW_PARAMS (best effort: sets start_threshold so writes start immediately)
    add x0, x28, #608    // lea rdi, [rsp + HWP_SIZE]
    mov w1, #136    // mov esi, SWP_SIZE
    call mem_zero
    add x19, x28, #608    // lea rbx, [rsp + HWP_SIZE]
    mov w14, #1    // mov dword [rbx + SWP_PERIOD_STEP], 1
    str w14, [x19, #4]
    adrp x16, g_alsa_period_sz
    ldr w8, [x16, :lo12:g_alsa_period_sz]
    str x8, [x19, #16]    // mov [rbx + SWP_AVAIL_MIN], rax
    str x8, [x19, #32]    // mov [rbx + SWP_START_THRESHOLD], rax
    adrp x16, g_alsa_buffer_sz
    ldr w8, [x16, :lo12:g_alsa_buffer_sz]
    str x8, [x19, #40]    // mov [rbx + SWP_STOP_THRESHOLD], rax
    mov w0, w24
    movz w1, #0x4113    // mov rsi, SNDRV_PCM_IOCTL_SW_PARAMS
    movk w1, #0xc088, lsl #16
    mov x2, x19
    call sys_ioctl
// Ignore SW_PARAMS failure if driver accepts default sw_params

// 4. SNDRV_PCM_IOCTL_PREPARE
    mov w0, w24
    mov w1, #16704    // mov rsi, SNDRV_PCM_IOCTL_PREPARE
    mov w2, #0
    call sys_ioctl
    cmp x8, #0
    b.mi alsa_init.close_and_next

// Success!
    adrp x16, g_alsa_fd
    str w24, [x16, :lo12:g_alsa_fd]
    mov w14, #1
    adrp x16, g_alsa_active
    str w14, [x16, :lo12:g_alsa_active]
    mov w8, #1
    b alsa_init.done

alsa_init.close_and_next:
    mov w0, w24
    call sys_close
alsa_init.next_dev:
    add w23, w23, #1
    b alsa_init.probe_loop

alsa_init.fail_all:
    mov w14, #-1
    adrp x16, g_alsa_fd
    str w14, [x16, :lo12:g_alsa_fd]
    adrp x16, g_alsa_active
    str wzr, [x16, :lo12:g_alsa_active]
    mov w8, #0

alsa_init.done:
    add x28, x28, #776    // add rsp, HWP_SIZE + SWP_SIZE + 32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// alsa_write_pcm(rdi=s16_buf, esi=num_frames) -> rax (frames written or 0)
// Issues SNDRV_PCM_IOCTL_WRITEI_FRAMES with XRUN (-EPIPE) auto-recovery.
// ============================================================================
alsa_write_pcm:
    adrp x16, g_alsa_active
    ldr w14, [x16, :lo12:g_alsa_active]
    cbz w14, alsa_write_pcm.ret0
    cbz x0, alsa_write_pcm.ret0
    cmp w1, #0
    b.le alsa_write_pcm.ret0

    stp x21, x19, [x28, #-16]!
    sub x28, x28, #32    // sub rsp, XFERI_SIZE + 8

    adrp x16, g_alsa_fd
    ldr w21, [x16, :lo12:g_alsa_fd]
    cmp w21, #0
    b.mi alsa_write_pcm.fail_0

    str xzr, [x28]    // mov qword [rsp + XFERI_RESULT], 0
    str x0, [x28, #8]    // mov [rsp + XFERI_BUF], rdi
    mov w8, w1
    str x8, [x28, #16]    // mov [rsp + XFERI_FRAMES], rax

    mov w0, w21
    movz w1, #0x4150    // mov rsi, SNDRV_PCM_IOCTL_WRITEI_FRAMES
    movk w1, #0x4018, lsl #16
    mov x2, x28
    call sys_ioctl
    cmp x8, #0
    b.pl alsa_write_pcm.ok

// Recover from underrun (-EPIPE) or suspend (-ESTRPIPE)
    cmn x8, #32
    b.eq alsa_write_pcm.recover
    cmn x8, #86
    b.eq alsa_write_pcm.recover
// -EAGAIN on nonblocking device: silently drop frame without error
    b alsa_write_pcm.fail_0

alsa_write_pcm.recover:
    mov w0, w21
    mov w1, #16704    // mov rsi, SNDRV_PCM_IOCTL_PREPARE
    mov w2, #0
    call sys_ioctl
    cmp x8, #0
    b.mi alsa_write_pcm.fail_0
    str xzr, [x28]    // mov qword [rsp + XFERI_RESULT], 0
    mov w0, w21
    movz w1, #0x4150    // mov rsi, SNDRV_PCM_IOCTL_WRITEI_FRAMES
    movk w1, #0x4018, lsl #16
    mov x2, x28
    call sys_ioctl
    cmp x8, #0
    b.mi alsa_write_pcm.fail_0

alsa_write_pcm.ok:
    ldr x8, [x28]    // mov rax, [rsp + XFERI_RESULT]
    b alsa_write_pcm.out

alsa_write_pcm.fail_0:
    mov w8, #0
alsa_write_pcm.out:
    add x28, x28, #32    // add rsp, XFERI_SIZE + 8
    ldp x21, x19, [x28], #16
    return

alsa_write_pcm.ret0:
    mov w8, #0
    return

// ============================================================================
// alsa_is_active() -> eax (1 if ALSA PCM device is open and active, else 0)
// ============================================================================
alsa_is_active:
    adrp x16, g_alsa_active
    ldr w8, [x16, :lo12:g_alsa_active]
    return

// ============================================================================
// alsa_close()
// Drops pending frames and closes /dev/snd/pcm* fd cleanly.
// ============================================================================
alsa_close:
    adrp x16, g_alsa_fd
    ldr w8, [x16, :lo12:g_alsa_fd]
    cmp w8, #0
    b.mi alsa_close.done
    str x8, [x28, #-8]!
    mov w0, w8
    mov w1, #16707    // mov rsi, SNDRV_PCM_IOCTL_DROP
    mov w2, #0
    call sys_ioctl
    ldr x0, [x28], #8
    call sys_close
    mov w14, #-1
    adrp x16, g_alsa_fd
    str w14, [x16, :lo12:g_alsa_fd]
    adrp x16, g_alsa_active
    str wzr, [x16, :lo12:g_alsa_active]
alsa_close.done:
    return
