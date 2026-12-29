// android.S - what the browser needs from Android, hand-written for arm64.
//
// Linked into assemblium-arm64 (Linux and Android share one binary). The sources in src/ call
// in here from %ifdef AARCH64 blocks, always after the usual Linux path has failed or when
// "--display android" was given. Uses the port's own ABI (arm64/README.md): arguments in
// x0-x3, result in x8, return address on the x28 stack.
//
// Display protocol, spoken with arm64/android/host.S:
//   fd 3  SOCK_SEQPACKET. Host to browser: 32-byte EV_* records from include/abi.inc.
//         Browser to host: one byte for each finished frame.
//         End of file on either side means "quit".
//   fd 4  memfd with three frames of FRAME_MAX bytes (RGBA, rows packed) and a control page.
//         Each side owns one frame and exchanges it for the free one in a single atomic step,
//         so neither waits and no frame is written while the other side reads it.

.include "macros.inc"
.include "android.inc"

.set SYS_getdents64, 61
.set SYS_ppoll, 73
.set SYS_openat, 56
.set SYS_close, 57
.set SYS_read, 63
.set SYS_write, 64
.set SYS_rt_sigaction, 134
.set SYS_socket, 198
.set SYS_connect, 203
.set SYS_setsockopt, 208
.set SYS_munmap, 215
.set SYS_mmap, 222

.macro sys nr
    mov x8, #\nr
    svc #0
.endm

.section .bss, "aw", %nobits
.balign 8
frames:     .skip 8             // mapping of fd 4
back:       .skip 4             // frame we own; the free one is 0, the host starts with 2
fling_v:    .skip 4             // kinetic scroll speed, 1/256 px per 16 ms
fling_acc:  .skip 4             // fraction of a pixel carried over
fling_pos:  .skip 8             // where the finger left the screen
old_len:    .skip 4             // address bar text set aside by android_url_tap
old_url:    .skip URL_MAX_LEN

.section .rodata, "a", %progbits
dir_fonts:  .asciz "/system/fonts/"
// font file the Linux build asks for, then the Android file for the same role
font_map:
    .asciz "DejaVuSans.ttf"
    .asciz "Roboto-Regular.ttf"
    .asciz "DejaVuSans-Bold.ttf"
    .asciz "Roboto-Bold.ttf"
    .asciz "LiberationSans-Bold.ttf"
    .asciz "SourceSansPro-Bold.ttf"
    .asciz "DejaVuSansMono.ttf"
    .asciz "DroidSansMono.ttf"
    .asciz "NotoNaskhArabic-Regular.ttf"
    .asciz "NotoNaskhArabic-Regular.ttf"
    .asciz "LiberationSans-Regular.ttf"
    .asciz "NotoSansSymbols-Regular-Subsetted.ttf"
    .asciz "DejaVuSerif.ttf"
    .asciz "NotoSerif-Regular.ttf"
    .asciz "DejaVuSerif-Bold.ttf"
    .asciz "NotoSerif-Bold.ttf"
    .byte 0
ca_dirs:
    .asciz "/apex/com.android.conscrypt/cacerts"    // Android 14 and later
    .asciz "/system/etc/security/cacerts"
    .byte 0
netd_path:  .asciz "/dev/socket/dnsproxyd"
.set NETD_PATH_LEN, . - netd_path
netd_cmd:   .asciz "getaddrinfo "
netd_tail:  .asciz " ^ 0 2 1 0 0"           // service, flags, AF_INET, SOCK_STREAM, protocol, netId

.section .text, "ax", %progbits

// ---------------------------------------------------------------- start-up

// android_init(): apps inherit a seccomp filter that raises SIGSYS for system calls Android
// does not know, such as Landlock. Turn each one into -ENOSYS, which the callers expect.
.global android_init
android_init:
    sub x28, x28, #32
    adr x9, on_sigsys
    mov x10, #4                     // SA_SIGINFO
    stp x9, x10, [x28]
    stp xzr, xzr, [x28, #16]
    mov x0, #31                     // SIGSYS
    mov x1, x28
    mov x2, #0
    mov x3, #8
    sys SYS_rt_sigaction
    add x28, x28, #32
    return

on_sigsys:                          // C ABI: x2 = ucontext, regs[0] at 184
    mov x0, #-38
    str x0, [x2, #184]
    ret

// ---------------------------------------------------------------- display

// android_connect(state, w, h, envp) -> 0 or -1
.global android_connect
android_connect:
    mov x0, #0
    adr_l x9, back
    mov w10, #1
    str w10, [x9]
    ldr x1, =SHM_SIZE
    mov x2, #3                      // PROT_READ | PROT_WRITE
    mov x3, #1                      // MAP_SHARED
    mov x4, #4
    mov x5, #0
    sys SYS_mmap
    cmn x0, #4095
    b.hs 1f
    adrp x9, frames
    str x0, [x9, :lo12:frames]
    mov x8, #0
    return
1:  mov x8, #-1
    return

.global android_set_title, android_close
android_set_title:
android_close:
    mov x8, #0
    return

// android_present(&g_state + BS_X11, fb) -> 0 or -1
.global android_present
android_present:
    ldr x9, [x1, #FB_PIXELS]
    cbz x9, 9f
    ldp w12, w13, [x1, #FB_WIDTH]
    ldrsw x14, [x1, #FB_STRIDE]
    mov w10, #MAX_DIM
    cmp w12, w10
    csel w12, w12, w10, lo
    cmp w13, w10
    csel w13, w13, w10, lo
    adrp x10, frames
    ldr x10, [x10, :lo12:frames]
    adrp x15, back
    ldr w11, [x15, :lo12:back]
    mov x16, #SHM_CTL
    add x5, x10, x16                // control page
    mov x16, #FRAME_MAX
    madd x10, x11, x16, x10

    sub x0, x0, #BS_X11             // g_state
    mov w17, #0
    ldr w16, [x0, #BS_URL_FOCUSED]
    ldr w15, [x0, #BS_CONSOLE_FOCUSED]
    orr w16, w16, w15
    mov w15, #BS_FIND_OPEN
    ldr w15, [x0, x15]
    orr w16, w16, w15
    mov w15, #BS_STYLE_EDIT_FOCUSED
    ldr w15, [x0, x15]
    orr w16, w16, w15
    cmp w16, #0
    cset w17, ne
    ldr w16, [x0, #BS_FOCUSED_NODE]
    tbnz w16, #31, 1f
    orr w17, w17, #FLAG_TEXT
1:  ldr w16, [x0, #BS_HIST_POS]
    cmp w16, #0
    b.le 1f
    orr w17, w17, #FLAG_BACK
1:  add x16, x5, #CTL_HDR
    add x16, x16, x11, lsl #4
    stp w12, w13, [x16]
    str w17, [x16, #8]

    cbz w12, 8f
    cbz w13, 8f
2:  mov x15, x9                     // one row, BGRA to RGBA
    mov w16, w12
3:  subs w16, w16, #16
    b.lo 4f
    ld4 {v0.16b, v1.16b, v2.16b, v3.16b}, [x15], #64
    mov v4.16b, v0.16b
    mov v0.16b, v2.16b
    mov v2.16b, v4.16b
    movi v3.16b, #255
    st4 {v0.16b, v1.16b, v2.16b, v3.16b}, [x10], #64
    b 3b
4:  adds w16, w16, #16
    b.eq 6f
5:  ldr w17, [x15], #4
    rev w17, w17
    ror w17, w17, #8
    orr w17, w17, #0xff000000
    str w17, [x10], #4
    subs w16, w16, #1
    b.ne 5b
6:  add x9, x9, x14
    subs w13, w13, #1
    b.ne 2b
8:  orr w11, w11, #CTL_NEW
    swap_free w12, w11, x5, w13
    and w12, w12, #3
    adrp x15, back
    str w12, [x15, :lo12:back]
    mov x0, #3
    sub x1, x28, #8
    mov x2, #1
    sys SYS_write
    cmp x0, #1
    csetm x8, ne
    return
9:  mov x8, #-1
    return

// android_poll_event(state, extra_fd, timeout_ms, ev) -> 1 event, 2 extra_fd, 0 timeout, -1 quit
.global android_poll_event
android_poll_event:
    mov w12, w1
    mov w13, w2
    mov x14, x3
    adrp x15, fling_v
    add x15, x15, :lo12:fling_v     // [x15] speed, [x15, 4] carry
    sub x28, x28, #32               // pollfd[2], timespec
.Lagain:
    mov w9, #3
    mov w10, #1                     // POLLIN, revents = 0
    stp w9, w10, [x28]
    stp w12, w10, [x28, #8]
    ldr w9, [x15]
    mov w10, #16
    cmp w13, w10
    ccmp w9, #0, #4, gt
    csel w10, w10, w13, ne          // a fling runs at 16 ms steps
    mov w11, #1000
    udiv w16, w10, w11
    msub w10, w16, w11, w10
    mov w11, #16960
    movk w11, #15, lsl #16          // 1000000
    umull x10, w10, w11
    stp x16, x10, [x28, #16]
    mov x0, x28
    mvn w1, w12
    lsr w1, w1, #31                 // extra_fd >= 0
    add w1, w1, #1
    add x2, x28, #16
    mov x3, #0
    mov x4, #8
    sys SYS_ppoll
    cmn x0, #4                      // EINTR
    b.eq .Lagain
    tbnz x0, #63, .Lquit
    cbz x0, .Ltick
    ldrh w9, [x28, #6]
    tbnz w9, #0, .Lread
    cbnz w9, .Lquit
    mov x8, #2
    b .Ldone
.Lread:
    mov x0, #3
    mov x1, x14
    mov x2, #EV_SIZE
    sys SYS_read
    cmp x0, #EV_SIZE
    b.ne .Lquit
    ldr w9, [x14, #EV_TYPE]
    cmp w9, #EV_FLING
    b.ne 1f
    ldr w9, [x14, #EV_H]
    stp w9, wzr, [x15]
    ldur x9, [x14, #EV_X]
    stur x9, [x15, #8]
    b .Lagain
1:  cmp w9, #EV_RESIZE              // anything else the user does ends the fling
    b.eq 2f
    str wzr, [x15]
2:  mov x8, #1
    b .Ldone
.Ltick:
    ldp w9, w10, [x15]
    cbz w9, .Lidle
    add w10, w10, w9
    asr w11, w10, #8                // whole pixels
    sub w10, w10, w11, lsl #8
    sub w16, w9, w9, asr #4         // friction
    add w17, w16, #96
    cmp w17, #192
    csel w16, wzr, w16, ls
    stp w16, w10, [x15]
    cbz w11, .Lidle
    stp xzr, xzr, [x14]
    stp xzr, xzr, [x14, #16]
    mov w9, #EV_SCROLL
    str w9, [x14, #EV_TYPE]
    ldur x9, [x15, #8]              // DevTools scrolls if the finger was over it
    stur x9, [x14, #EV_X]
    str w11, [x14, #EV_H]
    mov x8, #1
    b .Ldone
.Lidle:
    mov x8, #0
    b .Ldone
.Lquit:
    mov x8, #-1
.Ldone:
    add x28, x28, #32
    return

// A touch keyboard has no quick way to select the old address, so a tap on the address bar
// empties it. Tapping anywhere without having typed brings the address back.

// android_url_tap(&g_state): about to focus the address bar
.global android_url_tap
android_url_tap:
    mov w9, #BS_DISPLAY_BACKEND
    ldr w9, [x0, x9]
    cmp w9, #2
    ldr w10, [x0, #BS_URL_FOCUSED]
    ccmp w10, #0, #0, eq
    b.ne 2f
    ldr w11, [x0, #BS_URL_LEN]
    str wzr, [x0, #BS_URL_LEN]
    adr_l x12, old_len
    str w11, [x12], #4
    add x13, x0, #BS_URL_BUF
    mov w14, #0
1:  ldrb w15, [x13, x14]
    strb w15, [x12, x14]
    add w14, w14, #1
    cmp w14, #URL_MAX_LEN
    b.lo 1b
    strb wzr, [x13]
2:  return

// android_url_restore(&g_state): a tap, before it is handled
.global android_url_restore
android_url_restore:
    adr_l x12, old_len
    ldr w11, [x12]
    str wzr, [x12], #4
    ldr w9, [x0, #BS_URL_FOCUSED]
    cbz w9, 2f
    ldr w9, [x0, #BS_URL_LEN]
    cbnz w9, 2f
    cbz w11, 2f
    str w11, [x0, #BS_URL_LEN]
    add x13, x0, #BS_URL_BUF
    mov w14, #0
1:  ldrb w15, [x12, x14]
    strb w15, [x13, x14]
    add w14, w14, #1
    cmp w14, #URL_MAX_LEN
    b.lo 1b
2:  return

// ---------------------------------------------------------------- files

// android_open_font(linux_path) -> fd or negative
.global android_open_font
android_open_font:
    mov x9, x0                      // x9 = name after the last '/'
1:  ldrb w10, [x0], #1
    cmp w10, #'/'
    csel x9, x0, x9, eq
    cbnz w10, 1b
    adr_l x1, font_map
2:  ldrb w10, [x1]
    cbz w10, 8f
    mov x11, x9
    mov w14, #0                     // difference found
3:  ldrb w10, [x1], #1
    ldrb w12, [x11]
    cmp w10, w12
    csinc w14, w14, wzr, eq
    cinc x11, x11, eq
    cbnz w10, 3b
    cbz w14, 5f
4:  ldrb w10, [x1], #1              // skip the Android name
    cbnz w10, 4b
    b 2b
5:  sub x28, x28, #96
    mov x11, x28
    adr_l x2, dir_fonts
6:  ldrb w10, [x2], #1
    cbz w10, 7f
    strb w10, [x11], #1
    b 6b
7:  ldrb w10, [x1], #1
    strb w10, [x11], #1
    cbnz w10, 7b
    mov x0, #-100
    mov x1, x28
    mov x2, #0
    mov x3, #0
    sys SYS_openat
    add x28, x28, #96
    mov x8, x0
    return
8:  mov x8, #-2
    return

// android_load_cas(&size) -> all system root certificates as one PEM buffer, or 0
.set CA_BUF, 4 << 20
.global android_load_cas
android_load_cas:
    str x19, [x28, #-8]!
    sub x28, x28, #(4096 - 8)
    mov x19, x0
    mov x0, #0
    mov x1, #CA_BUF
    mov x2, #3
    mov x3, #0x22                   // MAP_PRIVATE | MAP_ANONYMOUS
    mov x4, #-1
    mov x5, #0
    sys SYS_mmap
    mov x12, x0                     // buffer
    mov x13, #0                     // bytes used
    cmn x0, #4095
    b.hs .Lca_none
    adr_l x14, ca_dirs
.Lca_dir:
    ldrb w9, [x14]
    cbz w9, .Lca_end
    mov x0, #-100
    mov x1, x14
    mov x2, #0x4000                 // O_DIRECTORY
    mov x3, #0
    sys SYS_openat
1:  ldrb w9, [x14], #1
    cbnz w9, 1b
    tbnz x0, #63, .Lca_dir
    mov x15, x0
.Lca_list:
    mov x0, x15
    mov x1, x28
    mov x2, #4000
    sys SYS_getdents64
    cmp x0, #0
    b.le .Lca_close
    mov x16, x28
    add x17, x28, x0
.Lca_entry:
    cmp x16, x17
    b.hs .Lca_list
    ldrb w9, [x16, #19]
    cmp w9, #'.'
    b.eq .Lca_next
    mov x0, x15
    add x1, x16, #19
    mov x2, #0
    mov x3, #0
    sys SYS_openat
    tbnz x0, #63, .Lca_next
    mov x11, x0
2:  mov x0, x11
    add x1, x12, x13
    mov x2, #CA_BUF - 1
    subs x2, x2, x13
    b.eq 3f
    sys SYS_read
    cmp x0, #0
    b.le 3f
    add x13, x13, x0
    b 2b
3:  mov x0, x11
    sys SYS_close
    mov w9, #10                     // a file may lack its last newline
    strb w9, [x12, x13]
    add x9, x13, #1
    mov x10, #CA_BUF - 1
    cmp x9, x10
    csel x13, x9, x13, lo
.Lca_next:
    ldrh w9, [x16, #16]
    add x16, x16, x9
    b .Lca_entry
.Lca_close:
    mov x0, x15
    sys SYS_close
    cbz x13, .Lca_dir               // empty directory: try the next one
.Lca_end:
    add x9, x13, #4095
    and x9, x9, #~4095
    add x0, x12, x9                 // give back what was not used
    mov x1, #CA_BUF
    subs x1, x1, x9
    b.eq 4f
    sys SYS_munmap
4:  cbz x13, .Lca_none
    str x13, [x19]
    mov x8, x12
    b .Lca_ret
.Lca_none:
    mov x8, #0
.Lca_ret:
    add x28, x28, #(4096 - 8)
    ldr x19, [x28], #8
    return

// ---------------------------------------------------------------- DNS

// android_resolve(host, len, &ipv4) -> 0 found, 1 no such host, -1 no resolver here
// Android has no /etc/resolv.conf. Ask netd over the socket that its C library uses, so
// that private DNS, VPNs and the current network's servers apply.
.global android_resolve
android_resolve:
    sub x28, x28, #384              // sockaddr_un, then the command and the reply
    mov x12, x0
    mov x13, x1
    mov x14, x2
    cmp x1, #253
    b.hi .Lr_nohost
    mov x0, #1                      // AF_UNIX
    mov x1, #1                      // SOCK_STREAM
    movk x1, #8, lsl #16            // SOCK_CLOEXEC
    mov x2, #0
    sys SYS_socket
    tbnz x0, #63, .Lr_none
    mov x15, x0
    mov w9, #1
    strh w9, [x28]
    adr_l x9, netd_path
    add x10, x28, #2
1:  ldrb w11, [x9], #1
    strb w11, [x10], #1
    cbnz w11, 1b
    mov x1, x28
    mov x2, #2 + NETD_PATH_LEN
    sys SYS_connect
    cbnz x0, .Lr_none_close
    mov x9, #15                     // SO_RCVTIMEO, 15 s
    stp x9, xzr, [x28]
    mov x0, x15
    mov x1, #1
    mov x2, #20
    mov x3, x28
    mov x4, #16
    sys SYS_setsockopt

    mov x10, x28
    adr_l x9, netd_cmd
2:  ldrb w11, [x9], #1
    cbz w11, 3f
    strb w11, [x10], #1
    b 2b
3:  cbz x13, .Lr_nohost_close
4:  ldrb w11, [x12], #1
    cmp w11, #' '                   // would end the argument
    b.ls .Lr_nohost_close
    strb w11, [x10], #1
    subs x13, x13, #1
    b.ne 4b
    adr_l x9, netd_tail
5:  ldrb w11, [x9], #1
    strb w11, [x10], #1
    cbnz w11, 5b
    mov x0, x15
    mov x1, x28
    sub x2, x10, x28
    sys SYS_write
    tbnz x0, #63, .Lr_none_close

    // "222\0", 1, ai_flags, ai_family, ai_socktype, ai_protocol, 16, sockaddr_in: 44 bytes
    mov x16, #0
6:  mov x0, x15
    add x1, x28, x16
    mov x2, #44
    sub x2, x2, x16
    sys SYS_read
    cmp x0, #0
    b.le 7f
    add x16, x16, x0
    cmp x16, #44
    b.lo 6b
7:  cmp x16, #4
    b.lo .Lr_none_close
    ldr w9, [x28]
    movz w10, #0x3232               // "222"
    movk w10, #0x0032, lsl #16
    cmp w9, w10
    b.ne .Lr_nohost_close
    cmp x16, #44
    b.lo .Lr_nohost_close
    ldrh w9, [x28, #28]             // sin_family
    cmp w9, #2
    b.ne .Lr_nohost_close
    ldr w9, [x28, #32]
    str w9, [x14]
    mov x12, #0
    b .Lr_close
.Lr_nohost_close:
    mov x12, #1
    b .Lr_close
.Lr_none_close:
    mov x12, #-1
.Lr_close:
    mov x0, x15
    sys SYS_close
    mov x8, x12
    b .Lr_ret
.Lr_nohost:
    mov x8, #1
    b .Lr_ret
.Lr_none:
    mov x8, #-1
.Lr_ret:
    add x28, x28, #384
    return
