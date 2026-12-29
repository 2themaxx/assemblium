// Translated from src/sys/isolation.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/sys/isolation.asm - Multi-Process Site Isolation (Browser Compositor + Isolated Renderers)
// 100% Pure x86-64 NASM Assembly. Zero C, zero libc, zero libseccomp, zero external libraries.
//
// Architecture:
//   - Browser Compositor manages up to MAX_TABS (8) isolated OS renderer child processes.
//   - Each tab has a dedicated SOCK_SEQPACKET IPC channel and a zero-copy MAP_SHARED memfd framebuffer.
//   - Each renderer child drops privileges immediately after fork():
//       1. Attempts unshare(CLONE_NEWUSER | CLONE_NEWNET) (gracefully ignores -EPERM under AppArmor).
//       2. Installs Landlock LSM ruleset allowing read-only access ONLY to /usr/share/fonts.
//       3. Installs strict seccomp-bpf syscall allowlist (blocks execve, ptrace, fork, clone, socket, etc.).
//   - A SIGILL crash (ud2) in any renderer tab terminates only that child; Browser and sibling tabs survive.
//
// Exports:
//   iso_init_browser() -> rax=0
//   iso_spawn_renderer(edi=tab_idx, esi=width, edx=height) -> rax=child_pid or <0
//   iso_renderer_ping(edi=tab_idx) -> rax=0 ok, -2 crashed
//   iso_renderer_render_html(edi=tab_idx, rsi=html_ptr, rdx=html_len, ecx=w, r8d=h) -> rax=0 ok, -2 crashed
//   iso_renderer_inject_crash(edi=tab_idx) -> rax=0 if crash cleanly caught & isolated, -1 err
//   iso_renderer_test_sandbox(edi=tab_idx) -> rax=0 if Landlock+seccomp blocked unauthorized open, -1 err
//   iso_get_info(edi=tab_idx, rsi=pid_out, rdx=crashed_out, rcx=memfd_bytes_out, r8=landlock_out) -> eax=active_count
//   iso_get_shm_pixels(edi=tab_idx) -> rax=pixels_ptr or 0
//   iso_kill_renderer(edi=tab_idx)
//   iso_shutdown_all()

// ============================================================================
// IPC Protocol Constants
// ============================================================================

// ============================================================================
// IsoTab Struct (64 bytes exact, shift by 6)
// ============================================================================

.section .rodata, "a", %progbits
.balign 8

str_memfd_name:
    .ascii "assemblium-fb"
    .byte 0
str_fonts_dir:
    .ascii "/usr/share/fonts"
    .byte 0
str_etc_shadow:
    .ascii "/etc/shadow"
    .byte 0
str_etc_passwd:
    .ascii "/etc/passwd"
    .byte 0
str_droid_fonts:
    .ascii "/system/fonts"
    .byte 0
str_droid_hosts:
    .ascii "/system/etc/hosts"
    .byte 0

// Strict Renderer Classic BPF Syscall Allowlist (zero libseccomp)
// Allows ONLY: read, write, close, poll, mmap, mprotect, munmap,
//              sendmsg, recvmsg, exit, futex, clock_gettime, exit_group, openat.
// Blocks execve, ptrace, fork, clone, socket, connect, mount, kill, etc.

.balign 8
renderer_seccomp_bpf:
    .hword 32
    .byte 0, 0
    .word 4
    .hword 21
    .byte 1, 0
    .word 0xc00000b7
    .hword 6
    .byte 0, 0
    .word 0x80000000
    .hword 32
    .byte 0, 0
    .word 0
    .hword 21
    .byte 14, 0
    .word 63
    .hword 21
    .byte 13, 0
    .word 64
    .hword 21
    .byte 12, 0
    .word 57
    .hword 21
    .byte 11, 0
    .word 73
    .hword 21
    .byte 10, 0
    .word 222
    .hword 21
    .byte 9, 0
    .word 226
    .hword 21
    .byte 8, 0
    .word 215
    .hword 21
    .byte 7, 0
    .word 211
    .hword 21
    .byte 6, 0
    .word 212
    .hword 21
    .byte 5, 0
    .word 93
    .hword 21
    .byte 4, 0
    .word 98
    .hword 21
    .byte 3, 0
    .word 113
    .hword 21
    .byte 2, 0
    .word 94
    .hword 21
    .byte 1, 0
    .word 56
    .hword 6
    .byte 0, 0
    .word 0x80000000
    .hword 6
    .byte 0, 0
    .word 0x7fff0000
// [0] Load seccomp_data.arch (offset 4)
// [1] Verify AUDIT_ARCH_X86_64 -> skip kill to [3]
// [2] Wrong arch -> KILL_PROC
// [3] Load seccomp_data.nr (offset 0)
// [4..17] 14 allowlisted syscalls -> jump to [19] ALLOW
// [18] Default: KILL_PROC
// [19] ALLOW

.section .bss, "aw", %nobits
.balign 64
.balign 64
g_iso_tabs:
    .skip 512
g_iso_initialized:
    .skip 4
    .skip 4

.section .text, "ax", %progbits
.balign 16

.global iso_init_browser
.global iso_spawn_renderer
.global iso_renderer_ping
.global iso_renderer_render_html
.global iso_renderer_inject_crash
.global iso_renderer_test_sandbox
.global iso_get_info
.global iso_get_shm_pixels
.global iso_kill_renderer
.global iso_shutdown_all

// ============================================================================
// Internal helper: iso_tab_ptr(edi=tab_idx) -> rax = IsoTab* or 0 if invalid
// ============================================================================
iso_tab_ptr:
    cmp w0, #8    // cmp edi, MAX_TABS
    b.hs iso_tab_ptr.bad
    mov w8, w0
    lsl x8, x8, #6
    adrp x3, g_iso_tabs
    add x3, x3, :lo12:g_iso_tabs
    add x8, x8, x3
    return
iso_tab_ptr.bad:
    mov w8, #0
    return

// ============================================================================
// Internal helper: iso_mark_crashed(rdi=tab_ptr)
// Reaps child (non-blocking) if dead, marks tab.crashed = 1, closes ipc_fd.
// ============================================================================
iso_mark_crashed:
    str x19, [x28, #-8]!
    sub x28, x28, #16
    mov x19, x0
    mov w14, #1    // mov dword [rbx + ISO_CRASHED], 1
    str w14, [x19, #40]
    ldr w8, [x19, #8]    // mov eax, [rbx + ISO_IPC_FD]
    cmp w8, #0
    b.mi iso_mark_crashed.chk_reap
    mov w0, w8
    call sys_close
    mov w14, #-1    // mov dword [rbx + ISO_IPC_FD], -1
    str w14, [x19, #8]
iso_mark_crashed.chk_reap:
    ldr w0, [x19, #4]    // mov edi, [rbx + ISO_PID]
    cmp w0, #0
    b.le iso_mark_crashed.done
    mov x1, x28
    mov w2, #1
    mov w3, #0
    call sys_wait4
iso_mark_crashed.done:
    add x28, x28, #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal helper: iso_check_alive(rdi=tab_ptr) -> rax = 0 alive, -1 inactive, -2 crashed
// ============================================================================
iso_check_alive:
    str x19, [x28, #-8]!
    sub x28, x28, #16
    mov x19, x0
    cbz x19, iso_check_alive.inactive
    // cmp dword [rbx + ISO_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, iso_check_alive.inactive
    // cmp dword [rbx + ISO_CRASHED], 0
    ldr w14, [x19, #40]
    cbnz w14, iso_check_alive.crashed
    ldr w14, [x19, #8]    // cmp dword [rbx + ISO_IPC_FD], 0
    cmp w14, #0
    b.lt iso_check_alive.crashed
    ldr w0, [x19, #4]    // mov edi, [rbx + ISO_PID]
    cmp w0, #0
    b.le iso_check_alive.crashed
    mov x1, x28
    mov w2, #1
    mov w3, #0
    call sys_wait4
    cmp x8, #0
    b.gt iso_check_alive.just_died
    mov w8, #0
    add x28, x28, #16
    ldr x19, [x28], #8
    return
iso_check_alive.just_died:
    mov x0, x19
    call iso_mark_crashed
iso_check_alive.crashed:
    mov x8, #-2
    add x28, x28, #16
    ldr x19, [x28], #8
    return
iso_check_alive.inactive:
    mov x8, #-1
    add x28, x28, #16
    ldr x19, [x28], #8
    return

// ============================================================================
// iso_init_browser() -> rax = 0
// Initializes the IsoTab table for all MAX_TABS slots.
// ============================================================================
iso_init_browser:
    str x19, [x28, #-8]!
    adrp x0, g_iso_tabs
    add x0, x0, :lo12:g_iso_tabs
    mov w1, #512    // mov esi, MAX_TABS * ISO_TAB_SIZE
    call mem_zero
    mov w3, #0
    adrp x19, g_iso_tabs
    add x19, x19, :lo12:g_iso_tabs
iso_init_browser.init_loop:
    cmp w3, #8    // cmp ecx, MAX_TABS
    b.hs iso_init_browser.done
    mov w8, w3
    lsl x8, x8, #6
    mov w14, #-1    // mov dword [rbx + rax + ISO_IPC_FD], -1
    add x16, x19, x8
    str w14, [x16, #8]
    mov w14, #-1    // mov dword [rbx + rax + ISO_MEMFD], -1
    add x16, x19, x8
    str w14, [x16, #12]
    add w3, w3, #1
    b iso_init_browser.init_loop
iso_init_browser.done:
    mov w14, #1
    adrp x16, g_iso_initialized
    str w14, [x16, :lo12:g_iso_initialized]
    mov w8, #0
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: renderer_lockdown(rdi=landlock_ok_out, rsi=seccomp_ok_out)
// Executed strictly inside child renderer right after fork():
//   1. Attempts unshare(CLONE_NEWUSER | CLONE_NEWNET), ignoring -EPERM.
//   2. Installs Landlock LSM allowing read-only access ONLY to /usr/share/fonts.
//   3. Installs strict Renderer seccomp-bpf allowlist.
// ============================================================================
renderer_lockdown:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #40    // [rsp+0..15]=landlock/fprog, [rsp+16..31]=path_beneath

    mov x21, x0    // landlock_ok_out
    mov x22, x1    // seccomp_ok_out
    str wzr, [x21]
    str wzr, [x22]

// 1. Best-effort user/network namespace isolation (gracefully ignore -EPERM)
    movz w0, #0x5000, lsl #16    // mov edi, (CLONE_NEWUSER | CLONE_NEWNET)
    call sys_unshare

// 2. Landlock LSM (Linux >= 5.13): handled_access_fs = LANDLOCK_ACCESS_FS_ALL_V1
    mov x14, #8191    // mov qword [rsp + 0], LANDLOCK_ACCESS_FS_ALL_V1
    str x14, [x28]
    mov x0, x28
    mov w1, #8    // sizeof(u64 handled_access_fs) for ABI v1
    mov w2, #0    // flags = 0
    call sys_landlock_create_ruleset
    cmp x8, #0
    b.mi renderer_lockdown.install_seccomp
    mov x19, x8    // ruleset_fd

// Allow read-only access ONLY to /usr/share/fonts if present
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, str_fonts_dir
    add x1, x1, :lo12:str_fonts_dir
    mov w2, #0x200000    // mov edx, O_PATH
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.pl renderer_lockdown.have_fonts
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, str_droid_fonts
    add x1, x1, :lo12:str_droid_fonts
    mov w2, #0x200000    // mov edx, O_PATH
    mov w3, #0
    call sys_openat
renderer_lockdown.have_fonts:
    cmp x8, #0
    b.mi renderer_lockdown.enforce_landlock
    mov x23, x8    // font_fd

// Packed 12-byte struct landlock_path_beneath_attr { u64 allowed_access; s32 parent_fd; }
    mov x14, #12    // mov qword [rsp + 16], (LANDLOCK_ACCESS_FS_READ_FILE | LANDLOCK_ACCESS_FS_READ_DIR)
    str x14, [x28, #16]
    str w23, [x28, #24]
    mov w0, w19    // ruleset_fd
    mov w1, #1    // mov esi, LANDLOCK_RULE_PATH_BENEATH
    add x2, x28, #16
    mov w3, #0    // flags = 0
    call sys_landlock_add_rule

    mov w0, w23
    call sys_close

renderer_lockdown.enforce_landlock:
// prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) required before landlock_restrict_self
    mov w0, #38    // mov edi, PR_SET_NO_NEW_PRIVS
    mov w1, #1
    mov w2, #0
    mov w3, #0
    mov w4, #0
    call sys_prctl
    cmp x8, #0
    b.mi renderer_lockdown.close_ruleset

    mov w0, w19    // ruleset_fd
    mov w1, #0    // flags = 0
    call sys_landlock_restrict_self
    cmp x8, #0
    b.mi renderer_lockdown.close_ruleset
    mov w14, #1    // landlock_ok = 1
    str w14, [x21]

renderer_lockdown.close_ruleset:
    mov w0, w19
    call sys_close

renderer_lockdown.install_seccomp:
// 3. Strict Renderer seccomp-bpf allowlist
    mov w0, #38    // mov edi, PR_SET_NO_NEW_PRIVS
    mov w1, #1
    mov w2, #0
    mov w3, #0
    mov w4, #0
    call sys_prctl
    cmp x8, #0
    b.mi renderer_lockdown.done

// struct sock_fprog { uint16_t len; pad[6]; struct sock_filter *filter; }
    mov w14, #20    // mov word [rsp + 0], RENDERER_BPF_COUNT
    strh w14, [x28]
    strh wzr, [x28, #2]
    str wzr, [x28, #4]
    adrp x8, renderer_seccomp_bpf
    add x8, x8, :lo12:renderer_seccomp_bpf
    str x8, [x28, #8]

    mov w0, #1    // mov edi, SECCOMP_SET_MODE_FILTER
    mov w1, #0
    mov x2, x28
    call sys_seccomp
    cmp x8, #0
    b.mi renderer_lockdown.done
    mov w14, #1    // seccomp_ok = 1
    str w14, [x22]

renderer_lockdown.done:
    add x28, x28, #40
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: renderer_fill_rect(rdi=pixels, esi=fb_w, edx=fb_h, ecx=x, r8d=y, r9d=rw, [rsp+8]=rh, [rsp+16]=col)
// Safe clipped rectangle fill into zero-copy MAP_SHARED ARGB8888 framebuffer.
// ============================================================================
renderer_fill_rect:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    ldr w9, [x28, #48]    // rh (5 pushes * 8 + ret 8 = 48)
    ldr w10, [x28, #56]    // color

// Clip bounds
    cmp w3, #0
    b.pl renderer_fill_rect.x_ok
    add w5, w5, w3
    mov w3, #0
renderer_fill_rect.x_ok:
    cmp w4, #0
    b.pl renderer_fill_rect.y_ok
    add w9, w9, w4
    mov w4, #0
renderer_fill_rect.y_ok:
    cmp w3, w1
    b.ge renderer_fill_rect.done
    cmp w4, w2
    b.ge renderer_fill_rect.done
    add w8, w3, w5
    cmp w8, w1
    b.le renderer_fill_rect.rw_ok
    mov w5, w1
    sub w5, w5, w3
renderer_fill_rect.rw_ok:
    add w8, w4, w9
    cmp w8, w2
    b.le renderer_fill_rect.rh_ok
    mov w9, w2
    sub w9, w9, w4
renderer_fill_rect.rh_ok:
    cmp w5, #0
    b.le renderer_fill_rect.done
    cmp w9, #0
    b.le renderer_fill_rect.done

    sxtw x21, w1    // stride in pixels
    sxtw x22, w4
    mul x22, x21, x22
    sxtw x8, w3
    add x22, x22, x8
    lsl x22, x22, #2
    add x22, x22, x0    // row_ptr
    lsl x21, x21, #2    // stride in bytes

    mov w23, w9    // rows remaining
renderer_fill_rect.row_loop:
    mov x0, x22
    mov w8, w10
    mov w3, w5
    bl __rep_stosd
    add x22, x22, x21
    subs w23, w23, #1
    b.ne renderer_fill_rect.row_loop

renderer_fill_rect.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: renderer_paint_html(rdi=html, rsi=html_len, rdx=shm_ptr, ecx=w, r8d=h, r9=out_pair_2dwords)
// Self-contained DOM/CSS-lite HTML scanner & rasterizer inside the isolated renderer.
// Writes real BGRA/ARGB8888 pixels directly into the zero-copy MAP_SHARED memfd framebuffer,
// outputs (content_h, node_count) in [r9] and [r9+4].
// ============================================================================
renderer_paint_html:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // [rbp-48]=shm_ptr, [rbp-52]=w, [rbp-56]=h, [rbp-60]=cur_y, [rbp-64]=nodes, [rbp-72]=out_pair

    str x2, [x20, #-48]    // shm_ptr
    str w3, [x20, #-52]    // w
    str w4, [x20, #-56]    // h
    str x5, [x20, #-72]    // out_pair

    mov x21, x0    // html_ptr
    mov x22, x1    // html_len

// Clear framebuffer to clean page white (0xFFFFFFFF)
    mov x0, x2
    mov w8, w3
    mul x8, x4, x8    // total pixels
    mov x3, x8
    mov w8, #-1
    bl __rep_stosd

// Paint subtle top document accent bar (4px height)
    movz w8, #0x6feb    // accent blue
    movk w8, #0xff1f, lsl #16
    str x8, [x28, #-8]!
    mov x14, #4    // rh
    str x14, [x28, #-8]!
    ldr x0, [x20, #-48]
    ldr w1, [x20, #-52]
    ldr w2, [x20, #-56]
    mov w3, #0    // x=0
    mov w4, #0    // y=0
    mov w5, w1    // rw=w
    call renderer_fill_rect
    add x28, x28, #16

    mov w14, #20    // cur_y = 20
    str w14, [x20, #-60]
    str wzr, [x20, #-64]    // node_count = 0
    mov w23, #0    // pos = 0

renderer_paint_html.scan_loop:
    cmp x23, x22
    b.hs renderer_paint_html.scan_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #60
    b.eq renderer_paint_html.handle_tag

// Text run outside tags: skip leading whitespace
    and w14, w8, #0xff
    cmp w14, #32
    b.ls renderer_paint_html.skip_char

// Measure text run until '<' or end
    mov x24, x23
renderer_paint_html.txt_end:
    cmp x24, x22
    b.hs renderer_paint_html.txt_got
    ldrb w14, [x21, x24]
    cmp w14, #60
    b.eq renderer_paint_html.txt_got
    add x24, x24, #1
    b renderer_paint_html.txt_end
renderer_paint_html.txt_got:
    mov x8, x24
    sub x8, x8, x23    // text length in chars
    mov x23, x24
// Render visible text line bar (width = min(len * 8, w - 40), height = 10)
    lsl w8, w8, #3
    ldr w3, [x20, #-52]
    sub w3, w3, #40
    cmp w3, #16
    b.lt renderer_paint_html.txt_advance
    cmp w8, w3
    b.le renderer_paint_html.txt_w_ok
    mov w8, w3
renderer_paint_html.txt_w_ok:
    ldr w4, [x20, #-60]
    ldr w15, [x20, #-56]
    cmp w4, w15
    b.ge renderer_paint_html.txt_advance
    mov w5, w8    // rw
    movz w8, #0x2328    // dark ink text band
    movk w8, #0xff1f, lsl #16
    str x8, [x28, #-8]!
    mov x14, #10    // rh
    str x14, [x28, #-8]!
    ldr x0, [x20, #-48]
    ldr w1, [x20, #-52]
    ldr w2, [x20, #-56]
    mov w3, #20    // x=20
    call renderer_fill_rect
    add x28, x28, #16
renderer_paint_html.txt_advance:
    ldr w14, [x20, #-60]
    add w14, w14, #18
    str w14, [x20, #-60]
    b renderer_paint_html.scan_loop

renderer_paint_html.skip_char:
    add x23, x23, #1
    b renderer_paint_html.scan_loop

renderer_paint_html.handle_tag:
    add x23, x23, #1
    cmp x23, x22
    b.hs renderer_paint_html.scan_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #47
    b.eq renderer_paint_html.skip_to_gt
    and w14, w8, #0xff
    cmp w14, #33
    b.eq renderer_paint_html.skip_to_gt

// Opening HTML element tag: increment DOM node count
    ldr w14, [x20, #-64]
    add w14, w14, #1
    str w14, [x20, #-64]

// Inspect tag prefix (lowercase first 2 chars)
    ldrb w19, [x21, x23]
    orr w14, w19, #0x20
    bfi x19, x14, #0, #8
    mov w3, #0
    add x8, x23, #1
    cmp x8, x22
    b.hs renderer_paint_html.tag_classified
    add x16, x21, x23
    ldrb w3, [x16, #1]
    orr w14, w3, #0x20
    bfi x3, x14, #0, #8

renderer_paint_html.tag_classified:
// Heading <h1>..<h6> -> render blue-tinted header box
    and w14, w19, #0xff
    cmp w14, #104
    b.ne renderer_paint_html.chk_hr
    and w14, w3, #0xff
    cmp w14, #49
    b.lo renderer_paint_html.chk_hr
    and w14, w3, #0xff
    cmp w14, #54
    b.hi renderer_paint_html.chk_hr
    ldr w4, [x20, #-60]
    ldr w15, [x20, #-56]
    cmp w4, w15
    b.ge renderer_paint_html.h_adv
    ldr w5, [x20, #-52]
    sub w5, w5, #40
    cmp w5, #32
    b.lt renderer_paint_html.h_adv
    movz w8, #0x69da    // heading accent
    movk w8, #0xff09, lsl #16
    str x8, [x28, #-8]!
    mov x14, #24    // rh
    str x14, [x28, #-8]!
    ldr x0, [x20, #-48]
    ldr w1, [x20, #-52]
    ldr w2, [x20, #-56]
    mov w3, #20
    call renderer_fill_rect
    add x28, x28, #16
renderer_paint_html.h_adv:
    ldr w14, [x20, #-60]
    add w14, w14, #34
    str w14, [x20, #-60]
    b renderer_paint_html.skip_to_gt

renderer_paint_html.chk_hr:
    and w14, w19, #0xff
    cmp w14, #104
    b.ne renderer_paint_html.chk_div
    and w14, w3, #0xff
    cmp w14, #114
    b.ne renderer_paint_html.chk_div
    ldr w4, [x20, #-60]
    ldr w15, [x20, #-56]
    cmp w4, w15
    b.ge renderer_paint_html.hr_adv
    ldr w5, [x20, #-52]
    sub w5, w5, #40
    cmp w5, #16
    b.lt renderer_paint_html.hr_adv
    movz w8, #0xd7de    // divider gray
    movk w8, #0xffd0, lsl #16
    str x8, [x28, #-8]!
    mov x14, #2
    str x14, [x28, #-8]!
    ldr x0, [x20, #-48]
    ldr w1, [x20, #-52]
    ldr w2, [x20, #-56]
    mov w3, #20
    call renderer_fill_rect
    add x28, x28, #16
renderer_paint_html.hr_adv:
    ldr w14, [x20, #-60]
    add w14, w14, #12
    str w14, [x20, #-60]
    b renderer_paint_html.skip_to_gt

renderer_paint_html.chk_div:
// <div> / <p> / <section> / <article> -> subtle card strip
    and w14, w19, #0xff
    cmp w14, #100
    b.eq renderer_paint_html.paint_block
    and w14, w19, #0xff
    cmp w14, #112
    b.eq renderer_paint_html.paint_block
    and w14, w19, #0xff
    cmp w14, #115
    b.eq renderer_paint_html.paint_block
    b renderer_paint_html.skip_to_gt

renderer_paint_html.paint_block:
    ldr w4, [x20, #-60]
    ldr w15, [x20, #-56]
    cmp w4, w15
    b.ge renderer_paint_html.blk_adv
    ldr w5, [x20, #-52]
    sub w5, w5, #40
    cmp w5, #16
    b.lt renderer_paint_html.blk_adv
    movz w8, #0xf4f8    // light block surface
    movk w8, #0xfff0, lsl #16
    str x8, [x28, #-8]!
    mov x14, #14
    str x14, [x28, #-8]!
    ldr x0, [x20, #-48]
    ldr w1, [x20, #-52]
    ldr w2, [x20, #-56]
    mov w3, #20
    call renderer_fill_rect
    add x28, x28, #16
renderer_paint_html.blk_adv:
    ldr w14, [x20, #-60]
    add w14, w14, #20
    str w14, [x20, #-60]

renderer_paint_html.skip_to_gt:
    cmp x23, x22
    b.hs renderer_paint_html.scan_done
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.eq renderer_paint_html.found_gt
    add x23, x23, #1
    b renderer_paint_html.skip_to_gt
renderer_paint_html.found_gt:
    add x23, x23, #1
    b renderer_paint_html.scan_loop

renderer_paint_html.scan_done:
    ldr x5, [x20, #-72]
    ldr w8, [x20, #-60]    // content_h
    str w8, [x5]
    ldr w8, [x20, #-64]    // node_count
    str w8, [x5, #4]

    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: iso_renderer_child_main(edi=ipc_fd, esi=memfd, rdx=shm_ptr, rcx=shm_size, r8d=w, r9d=h)
// Main loop of an isolated renderer child process. Never returns.
// ============================================================================
iso_renderer_child_main:
    str x20, [x28, #-8]!
    mov x20, x28
    sub x28, x28, #96
// Local frame:
//   [rbp -  8] = ipc_fd (dword) | memfd (dword at rbp-4)
//   [rbp - 16] = shm_ptr
//   [rbp - 24] = shm_size
//   [rbp - 32] = width (dword) | height (dword at rbp-28)
//   [rbp - 40] = rx_buf (64KB mmap)
//   [rbp - 48] = landlock_ok (dword) | seccomp_ok (dword at rbp-44)
//   [rbp - 64] = msg_type (dword) | reply_buf (16 bytes at rbp-60..rbp-45? keep separate!)
//   [rbp - 64] = msg_type (dword)
//   [rbp - 80] = reply_buf (16 bytes: rbp-80..rbp-65)

    str w0, [x20, #-8]
    str w1, [x20, #-4]
    str x2, [x20, #-16]
    str x3, [x20, #-24]
    str w4, [x20, #-32]
    str w5, [x20, #-28]

// Allocate 64KB IPC receive buffer before entering seccomp
    mov w0, #0
    mov w1, #0x10000    // mov esi, ISO_RX_BUF_SIZE
    mov w2, #3    // mov edx, PROT_RW
    mov w3, #34    // mov ecx, MAP_PRIV_ANON
    mov x4, #-1
    mov w5, #0
    call sys_mmap
    cmn x8, #4096
    b.hs iso_renderer_child_main.child_exit_err
    str x8, [x20, #-40]

// Apply Landlock LSM + strict seccomp-bpf lockdown
    sub x0, x20, #48    // &landlock_ok
    sub x1, x20, #44    // &seccomp_ok
    call renderer_lockdown

// Notify parent Browser Compositor that lockdown is active
    ldr w8, [x20, #-48]
    str w8, [x20, #-80]    // landlock_ok
    ldr w8, [x20, #-44]
    str w8, [x20, #-76]    // seccomp_ok
    ldr w0, [x20, #-8]    // ipc_fd
    mov w1, #100    // mov esi, IPC_REP_READY
    sub x2, x20, #80
    mov w3, #8
    mov w4, #-1
    call ipc_send_msg
    cmp x8, #0
    b.mi iso_renderer_child_main.child_exit_err

iso_renderer_child_main.ipc_loop:
    ldr w0, [x20, #-8]    // ipc_fd
    sub x1, x20, #64    // &msg_type
    ldr x2, [x20, #-40]    // rx_buf
    mov w3, #0x10000    // mov ecx, ISO_RX_BUF_SIZE
    mov w4, #0    // no fd expected
    mov w5, #-1    // blocking recv
    call ipc_recv_msg
    cmp x8, #0
    b.mi iso_renderer_child_main.child_exit_ok    // parent closed IPC -> exit cleanly

    mov x19, x8    // payload_len
    ldr w8, [x20, #-64]    // msg_type

    cmp w8, #2    // cmp eax, IPC_CMD_PING
    b.eq iso_renderer_child_main.cmd_ping
    cmp w8, #1    // cmp eax, IPC_CMD_RENDER_HTML
    b.eq iso_renderer_child_main.cmd_render
    cmp w8, #3    // cmp eax, IPC_CMD_CRASH
    b.eq iso_renderer_child_main.cmd_crash
    cmp w8, #4    // cmp eax, IPC_CMD_TEST_SANDBOX
    b.eq iso_renderer_child_main.cmd_test_sandbox
    cmp w8, #5    // cmp eax, IPC_CMD_SHUTDOWN
    b.eq iso_renderer_child_main.child_exit_ok
    b iso_renderer_child_main.ipc_loop

iso_renderer_child_main.cmd_ping:
    mov w14, #1
    str w14, [x20, #-80]
    ldr w0, [x20, #-8]
    mov w1, #102    // mov esi, IPC_REP_PONG
    sub x2, x20, #80
    mov w3, #4
    mov w4, #-1
    call ipc_send_msg
    b iso_renderer_child_main.ipc_loop

iso_renderer_child_main.cmd_render:
// Payload format: [u32 req_w, u32 req_h, html_bytes...]
    ldr x0, [x20, #-40]
    ldr w3, [x20, #-32]    // default tab w
    ldr w4, [x20, #-28]    // default tab h
    cmp x19, #8
    b.lo iso_renderer_child_main.render_empty
    ldr w8, [x0]
    cmp w8, #0
    b.le iso_renderer_child_main.w_clamped
    cmp w8, w3
    b.gt iso_renderer_child_main.w_clamped
    mov w3, w8
iso_renderer_child_main.w_clamped:
    ldr w8, [x0, #4]
    cmp w8, #0
    b.le iso_renderer_child_main.h_clamped
    cmp w8, w4
    b.gt iso_renderer_child_main.h_clamped
    mov w4, w8
iso_renderer_child_main.h_clamped:
    add x0, x0, #8
    sub x19, x19, #8
    b iso_renderer_child_main.do_paint
iso_renderer_child_main.render_empty:
    mov w19, #0
iso_renderer_child_main.do_paint:
    mov x1, x19    // html_len
    ldr x2, [x20, #-16]    // shm_ptr
    sub x5, x20, #80    // [content_h, node_count]
    call renderer_paint_html

    ldr w0, [x20, #-8]
    mov w1, #101    // mov esi, IPC_REP_RENDERED
    sub x2, x20, #80
    mov w3, #8
    mov w4, #-1
    call ipc_send_msg
    b iso_renderer_child_main.ipc_loop

iso_renderer_child_main.cmd_crash:
// Deliberately trigger SIGILL inside the isolated renderer child ONLY!
    udf #0

iso_renderer_child_main.cmd_test_sandbox:
// Attempt unauthorized openat("/etc/shadow", O_RDONLY) -> must fail with -EACCES
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, str_etc_shadow
    add x1, x1, :lo12:str_etc_shadow
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmn x8, #2    // ENOENT: Android has no shadow file
    b.ne iso_renderer_child_main.have_shadow
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, str_droid_hosts
    add x1, x1, :lo12:str_droid_hosts
    mov w2, #0
    mov w3, #0
    call sys_openat
iso_renderer_child_main.have_shadow:
    mov x21, x8    // openat_err
    cmp x8, #0
    b.mi iso_renderer_child_main.chk_passwd
// Unexpectedly opened -> close and fail
    mov w0, w8
    call sys_close
    b iso_renderer_child_main.reply_sandbox

iso_renderer_child_main.chk_passwd:
// Also verify world-readable /etc/passwd is blocked by Landlock with -EACCES!
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, str_etc_passwd
    add x1, x1, :lo12:str_etc_passwd
    mov w2, #0
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi iso_renderer_child_main.reply_sandbox
// Unexpectedly opened /etc/passwd -> Landlock did not block it!
    mov w0, w8
    call sys_close
    mov w21, #0    // report 0 (open succeeded -> failure!)

iso_renderer_child_main.reply_sandbox:
    str w21, [x20, #-80]    // openat_err (expect -13 == -EACCES)
    ldr w8, [x20, #-48]
    str w8, [x20, #-76]    // landlock_ok
    ldr w8, [x20, #-44]
    str w8, [x20, #-72]    // seccomp_ok
    ldr w0, [x20, #-8]
    mov w1, #104    // mov esi, IPC_REP_SANDBOX_OK
    sub x2, x20, #80
    mov w3, #12
    mov w4, #-1
    call ipc_send_msg
    b iso_renderer_child_main.ipc_loop

iso_renderer_child_main.child_exit_ok:
    ldr w0, [x20, #-8]
    call sys_close
    ldr x0, [x20, #-40]
    mov w1, #0x10000    // mov esi, ISO_RX_BUF_SIZE
    call sys_munmap
    mov w0, #0
    call sys_exit_group

iso_renderer_child_main.child_exit_err:
    mov w0, #1
    call sys_exit_group

// ============================================================================
// iso_spawn_renderer(edi=tab_idx, esi=width, edx=height) -> rax = child_pid or <0
// Creates zero-copy MAP_SHARED memfd + SOCK_SEQPACKET pair, forks isolated renderer.
// ============================================================================
iso_spawn_renderer:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// [rbp - 48] = tab_idx (dword) | width (dword at rbp-44)
// [rbp - 56] = height (dword) | memfd (dword at rbp-52)
// [rbp - 64] = shm_ptr
// [rbp - 72] = shm_size
// [rbp - 80] = fds[2] (8 bytes: fds[0] at rbp-80, fds[1] at rbp-76)
// [rbp - 88] = rep_type (dword)
// [rbp - 96] = ready_payload (8 bytes: landlock_ok, seccomp_ok)

    adrp x16, g_iso_initialized
    ldr w14, [x16, :lo12:g_iso_initialized]
    cbnz w14, iso_spawn_renderer.already_init
    stp x1, x0, [x28, #-16]!
    str x2, [x28, #-8]!
    call iso_init_browser
    ldp x2, x1, [x28], #16
    ldr x0, [x28], #8
iso_spawn_renderer.already_init:

    cmp w0, #8    // cmp edi, MAX_TABS
    b.hs iso_spawn_renderer.err_early
    str w0, [x20, #-48]

// Default/clamp dimensions
    cmp w1, #0
    b.gt iso_spawn_renderer.w_ok
    mov w1, #1280    // mov esi, ASSEMBLIUM_DEFAULT_W
iso_spawn_renderer.w_ok:
    cmp w1, #4096
    b.le iso_spawn_renderer.w_max
    mov w1, #4096
iso_spawn_renderer.w_max:
    cmp w2, #0
    b.gt iso_spawn_renderer.h_ok
    mov w2, #800    // mov edx, ASSEMBLIUM_DEFAULT_H
iso_spawn_renderer.h_ok:
    cmp w2, #4096
    b.le iso_spawn_renderer.h_max
    mov w2, #4096
iso_spawn_renderer.h_max:
    str w1, [x20, #-44]
    str w2, [x20, #-56]

// Clean up any existing renderer in this slot
    ldr w0, [x20, #-48]
    call iso_kill_renderer

// Compute page-aligned framebuffer byte size = align4096(w * h * 4)
    ldr w8, [x20, #-44]
    ldr w14, [x20, #-56]
    mul w8, w14, w8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x20, #-72]

// Create zero-copy memfd
    adrp x0, str_memfd_name
    add x0, x0, :lo12:str_memfd_name
    mov x1, x8
    call ipc_create_memfd
    cmp x8, #0
    b.mi iso_spawn_renderer.err_early
    str w8, [x20, #-52]    // memfd

// Map MAP_SHARED before fork() so Browser and Renderer share exact physical pages
    mov w0, #0
    ldr x1, [x20, #-72]
    mov w2, #3    // mov edx, PROT_RW
    mov w3, #1    // mov ecx, MAP_SHARED
    ldr w4, [x20, #-52]
    mov w5, #0
    call sys_mmap
    cmn x8, #4096
    b.hs iso_spawn_renderer.err_close_memfd
    str x8, [x20, #-64]    // shm_ptr

// Create SOCK_SEQPACKET IPC pair
    sub x0, x20, #80
    call ipc_create_pair
    cmp x8, #0
    b.mi iso_spawn_renderer.err_unmap_shm

// Fork isolated renderer process
    call sys_fork
    cmp x8, #0
    b.mi iso_spawn_renderer.err_close_pair
    b.eq iso_spawn_renderer.in_child

// ---- PARENT (Browser Compositor) ----
    mov x21, x8    // child_pid
// Close child's end of socketpair
    ldr w0, [x20, #-76]
    call sys_close

// Populate IsoTab entry
    ldr w0, [x20, #-48]
    call iso_tab_ptr
    mov x19, x8
    mov w14, #1    // mov dword [rbx + ISO_ACTIVE], 1
    str w14, [x19]
    str w21, [x19, #4]    // mov [rbx + ISO_PID], r12d
    ldr w8, [x20, #-80]
    str w8, [x19, #8]    // mov [rbx + ISO_IPC_FD], eax
    ldr w8, [x20, #-52]
    str w8, [x19, #12]    // mov [rbx + ISO_MEMFD], eax
    ldr x8, [x20, #-64]
    str x8, [x19, #16]    // mov [rbx + ISO_SHM_PTR], rax
    ldr x8, [x20, #-72]
    str x8, [x19, #24]    // mov [rbx + ISO_SHM_SIZE], rax
    ldr w8, [x20, #-44]
    str w8, [x19, #32]    // mov [rbx + ISO_WIDTH], eax
    ldr w8, [x20, #-56]
    str w8, [x19, #36]    // mov [rbx + ISO_HEIGHT], eax
    str wzr, [x19, #40]    // mov dword [rbx + ISO_CRASHED], 0
    str wzr, [x19, #44]    // mov dword [rbx + ISO_LANDLOCK_OK], 0
    str wzr, [x19, #48]    // mov dword [rbx + ISO_SECCOMP_OK], 0

// Wait for child's IPC_REP_READY handshake confirming lockdown completion
    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    sub x1, x20, #88
    sub x2, x20, #96
    mov w3, #8
    mov w4, #0
    mov w5, #3000    // 3s startup timeout
    call ipc_recv_msg
    cmp x8, #8
    b.lt iso_spawn_renderer.err_kill_tab
    ldr w14, [x20, #-88]    // cmp dword [rbp - 88], IPC_REP_READY
    cmp w14, #100
    b.ne iso_spawn_renderer.err_kill_tab

    ldr w8, [x20, #-96]
    str w8, [x19, #44]    // mov [rbx + ISO_LANDLOCK_OK], eax
    ldr w8, [x20, #-92]
    str w8, [x19, #48]    // mov [rbx + ISO_SECCOMP_OK], eax

    mov x8, x21    // return child_pid
    b iso_spawn_renderer.ret

iso_spawn_renderer.in_child:
// ---- CHILD (Isolated Renderer) ----
// Close parent's end of our socketpair
    ldr w0, [x20, #-80]
    call sys_close

// Close ALL sibling tabs' IPC sockets & memfds (true per-tab isolation)
    mov w21, #0
    adrp x22, g_iso_tabs
    add x22, x22, :lo12:g_iso_tabs
iso_spawn_renderer.close_sibs:
    cmp w21, #8    // cmp r12d, MAX_TABS
    b.hs iso_spawn_renderer.sibs_done
    mov x8, x21
    lsl x8, x8, #6
    // cmp dword [r13 + rax + ISO_ACTIVE], 0
    ldr w14, [x22, x8]
    cbz w14, iso_spawn_renderer.sib_next
    add x16, x22, x8    // mov edi, [r13 + rax + ISO_IPC_FD]
    ldr w0, [x16, #8]
    cmp w0, #0
    b.mi iso_spawn_renderer.sib_memfd
    call sys_close
iso_spawn_renderer.sib_memfd:
    mov x8, x21
    lsl x8, x8, #6
    add x16, x22, x8    // mov edi, [r13 + rax + ISO_MEMFD]
    ldr w0, [x16, #12]
    cmp w0, #0
    b.mi iso_spawn_renderer.sib_unmap
    call sys_close
iso_spawn_renderer.sib_unmap:
    mov x8, x21
    lsl x8, x8, #6
    add x16, x22, x8    // mov rdi, [r13 + rax + ISO_SHM_PTR]
    ldr x0, [x16, #16]
    cbz x0, iso_spawn_renderer.sib_next
    add x16, x22, x8    // mov rsi, [r13 + rax + ISO_SHM_SIZE]
    ldr x1, [x16, #24]
    call sys_munmap
iso_spawn_renderer.sib_next:
    add w21, w21, #1
    b iso_spawn_renderer.close_sibs
iso_spawn_renderer.sibs_done:

    ldr w0, [x20, #-76]    // child ipc_fd
    ldr w1, [x20, #-52]    // memfd
    ldr x2, [x20, #-64]    // shm_ptr
    ldr x3, [x20, #-72]    // shm_size
    ldr w4, [x20, #-44]    // width
    ldr w5, [x20, #-56]    // height
    b iso_renderer_child_main

iso_spawn_renderer.err_kill_tab:
    ldr w0, [x20, #-48]
    call iso_kill_renderer
    mov x8, #-1
    b iso_spawn_renderer.ret

iso_spawn_renderer.err_close_pair:
    ldr w0, [x20, #-80]
    call sys_close
    ldr w0, [x20, #-76]
    call sys_close
iso_spawn_renderer.err_unmap_shm:
    ldr x0, [x20, #-64]
    ldr x1, [x20, #-72]
    call sys_munmap
iso_spawn_renderer.err_close_memfd:
    ldr w0, [x20, #-52]
    call sys_close
iso_spawn_renderer.err_early:
    mov x8, #-1
iso_spawn_renderer.ret:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// iso_renderer_ping(edi=tab_idx) -> rax = 0 ok, -2 crashed, -1 invalid
// ============================================================================
iso_renderer_ping:
    str x19, [x28, #-8]!
    sub x28, x28, #32    // [rsp+0]=rep_type, [rsp+8]=rep_buf

    call iso_tab_ptr
    cbz x8, iso_renderer_ping.invalid
    mov x19, x8

    mov x0, x19
    call iso_check_alive
    cmp x8, #0
    b.mi iso_renderer_ping.ret

    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    mov w1, #2    // mov esi, IPC_CMD_PING
    mov w2, #0
    mov w3, #0
    mov w4, #-1
    call ipc_send_msg
    cmp x8, #0
    b.mi iso_renderer_ping.died

    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    mov x1, x28
    add x2, x28, #8
    mov w3, #16
    mov w4, #0
    mov w5, #2000
    call ipc_recv_msg
    cmp x8, #0
    b.mi iso_renderer_ping.died
    ldr w14, [x28]    // cmp dword [rsp + 0], IPC_REP_PONG
    cmp w14, #102
    b.ne iso_renderer_ping.died

    mov w8, #0
    b iso_renderer_ping.ret

iso_renderer_ping.died:
    mov x0, x19
    call iso_mark_crashed
    mov x8, #-2
    b iso_renderer_ping.ret

iso_renderer_ping.invalid:
    mov x8, #-1
iso_renderer_ping.ret:
    add x28, x28, #32
    ldr x19, [x28], #8
    return

// ============================================================================
// iso_renderer_render_html(edi=tab_idx, rsi=html_ptr, rdx=html_len, ecx=w, r8d=h)
//   -> rax = 0 ok, -2 crashed, -1 err
// Sends HTML bytes to isolated renderer; renderer paints into zero-copy MAP_SHARED memfd.
// ============================================================================
iso_renderer_render_html:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [rsp+0]=rep_type, [rsp+8]=rep_pair[2], [rsp+16]=w, [rsp+20]=h, [rsp+24]=tx_buf

    mov x21, x1    // html_ptr
    mov x22, x2    // html_len
    str w3, [x28, #16]    // w
    str w4, [x28, #20]    // h

    call iso_tab_ptr
    cbz x8, iso_renderer_render_html.err
    mov x19, x8

    mov x0, x19
    call iso_check_alive
    cmp x8, #0
    b.mi iso_renderer_render_html.ret

// Clamp HTML length to single SOCK_SEQPACKET payload limit
    cbnz x21, iso_renderer_render_html.ptr_ok
    mov w22, #0
iso_renderer_render_html.ptr_ok:
    mov x13, #65500    // cmp r13, ISO_MAX_HTML_IPC
    cmp x22, x13
    b.ls iso_renderer_render_html.len_ok
    mov w22, #65500    // mov r13, ISO_MAX_HTML_IPC
iso_renderer_render_html.len_ok:

// Build temporary send buffer [u32 w, u32 h, html_bytes...] via mmap
    add x23, x22, #8
    mov x24, x23
    add x24, x24, #4095
    and x24, x24, #0xfffffffffffff000

    mov w0, #0
    mov x1, x24
    mov w2, #3    // mov edx, PROT_RW
    mov w3, #34    // mov ecx, MAP_PRIV_ANON
    mov x4, #-1
    mov w5, #0
    call sys_mmap
    cmn x8, #4096
    b.hs iso_renderer_render_html.err
    str x8, [x28, #24]    // tx_buf

    mov x0, x8
    ldr w8, [x28, #16]    // w
    str w8, [x0]
    ldr w8, [x28, #20]    // h
    str w8, [x0, #4]
    cbz x22, iso_renderer_render_html.do_send
    add x0, x0, #8
    mov x1, x21
    mov x2, x22
    call mem_copy

iso_renderer_render_html.do_send:
    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    mov w1, #1    // mov esi, IPC_CMD_RENDER_HTML
    ldr x2, [x28, #24]
    mov w3, w23
    mov w4, #-1
    call ipc_send_msg
    mov x21, x8    // save send status

// Free tx_buf
    ldr x0, [x28, #24]
    mov x1, x24
    call sys_munmap

    cmp x21, #0
    b.mi iso_renderer_render_html.died

// Receive IPC_REP_RENDERED (content_h, node_count)
    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    mov x1, x28
    add x2, x28, #8
    mov w3, #8
    mov w4, #0
    mov w5, #5000
    call ipc_recv_msg
    cmp x8, #8
    b.lt iso_renderer_render_html.died
    ldr w14, [x28]    // cmp dword [rsp + 0], IPC_REP_RENDERED
    cmp w14, #101
    b.ne iso_renderer_render_html.died

    ldr w8, [x28, #8]
    str w8, [x19, #52]    // mov [rbx + ISO_CONTENT_H], eax
    ldr w8, [x28, #12]
    str w8, [x19, #56]    // mov [rbx + ISO_NODE_COUNT], eax
    mov w8, #0
    b iso_renderer_render_html.ret

iso_renderer_render_html.died:
    mov x0, x19
    call iso_mark_crashed
    mov x8, #-2
    b iso_renderer_render_html.ret

iso_renderer_render_html.err:
    mov x8, #-1
iso_renderer_render_html.ret:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// iso_renderer_inject_crash(edi=tab_idx) -> rax = 0 if crash cleanly caught & isolated, -1 err
// Sends IPC_CMD_CRASH -> child executes ud2 (SIGILL) -> parent catches EOF, reaps child,
// marks tab.crashed=1, keeps Browser Compositor and all sibling tabs alive.
// ============================================================================
iso_renderer_inject_crash:
    str x19, [x28, #-8]!
    sub x28, x28, #32    // [rsp+0]=rep_type, [rsp+8]=buf, [rsp+16]=wstatus

    call iso_tab_ptr
    cbz x8, iso_renderer_inject_crash.err
    mov x19, x8

    mov x0, x19
    call iso_check_alive
    cmp x8, #0
    b.mi iso_renderer_inject_crash.err

// Tell child renderer to execute ud2
    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    mov w1, #3    // mov esi, IPC_CMD_CRASH
    mov w2, #0
    mov w3, #0
    mov w4, #-1
    call ipc_send_msg
    cmp x8, #0
    b.mi iso_renderer_inject_crash.err

// Wait for IPC channel to break on child SIGILL death
    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    mov x1, x28
    add x2, x28, #8
    mov w3, #8
    mov w4, #0
    mov w5, #2000
    call ipc_recv_msg
    cmp x8, #0
    b.pl iso_renderer_inject_crash.err    // unexpected normal reply

// Reap crashed child cleanly (no zombie) and verify signal termination
    str wzr, [x28, #16]
iso_renderer_inject_crash.wait_retry:
    ldr w0, [x19, #4]    // mov edi, [rbx + ISO_PID]
    add x1, x28, #16
    mov w2, #0    // blocking wait4 (child already closed fd on death)
    mov w3, #0
    call sys_wait4
    cmn x8, #4
    b.eq iso_renderer_inject_crash.wait_retry
    cmp x8, #0
    b.le iso_renderer_inject_crash.err

// Mark tab crashed and close parent IPC socket
    mov w14, #1    // mov dword [rbx + ISO_CRASHED], 1
    str w14, [x19, #40]
    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    cmp w0, #0
    b.mi iso_renderer_inject_crash.chk_sig
    call sys_close
    mov w14, #-1    // mov dword [rbx + ISO_IPC_FD], -1
    str w14, [x19, #8]

iso_renderer_inject_crash.chk_sig:
// Verify child terminated by signal (WTERMSIG = wstatus & 0x7F != 0)
    ldr w8, [x28, #16]
    and w8, w8, #0x7f
    cbz w8, iso_renderer_inject_crash.err

    mov w8, #0    // 0 = crash cleanly caught & isolated
    b iso_renderer_inject_crash.ret

iso_renderer_inject_crash.err:
    mov x8, #-1
iso_renderer_inject_crash.ret:
    add x28, x28, #32
    ldr x19, [x28], #8
    return

// ============================================================================
// iso_renderer_test_sandbox(edi=tab_idx) -> rax = 0 if Landlock+seccomp blocked open, -1 err
// ============================================================================
iso_renderer_test_sandbox:
    str x19, [x28, #-8]!
    sub x28, x28, #32    // [rsp+0]=rep_type, [rsp+8..19]=payload (openat_err, landlock, seccomp)

    call iso_tab_ptr
    cbz x8, iso_renderer_test_sandbox.err
    mov x19, x8

    mov x0, x19
    call iso_check_alive
    cmp x8, #0
    b.mi iso_renderer_test_sandbox.err

    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    mov w1, #4    // mov esi, IPC_CMD_TEST_SANDBOX
    mov w2, #0
    mov w3, #0
    mov w4, #-1
    call ipc_send_msg
    cmp x8, #0
    b.mi iso_renderer_test_sandbox.died

    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    mov x1, x28
    add x2, x28, #8
    mov w3, #12
    mov w4, #0
    mov w5, #2000
    call ipc_recv_msg
    cmp x8, #12
    b.lt iso_renderer_test_sandbox.died
    ldr w14, [x28]    // cmp dword [rsp + 0], IPC_REP_SANDBOX_OK
    cmp w14, #104
    b.ne iso_renderer_test_sandbox.err

    ldr w8, [x28, #12]    // landlock_ok
    str w8, [x19, #44]    // mov [rbx + ISO_LANDLOCK_OK], eax
    ldr w3, [x28, #16]    // seccomp_ok
    str w3, [x19, #48]    // mov [rbx + ISO_SECCOMP_OK], ecx

// Require openat_err == -EACCES (-13), landlock_ok == 1, seccomp_ok == 1
    ldr w14, [x28, #8]
    cmn w14, #13
    b.ne iso_renderer_test_sandbox.err
    cmp w8, #1
    b.ne iso_renderer_test_sandbox.err
    cmp w3, #1
    b.ne iso_renderer_test_sandbox.err

    mov w8, #0
    b iso_renderer_test_sandbox.ret

iso_renderer_test_sandbox.died:
    mov x0, x19
    call iso_mark_crashed
iso_renderer_test_sandbox.err:
    mov x8, #-1
iso_renderer_test_sandbox.ret:
    add x28, x28, #32
    ldr x19, [x28], #8
    return

// ============================================================================
// iso_get_info(edi=tab_idx, rsi=pid_out, rdx=crashed_out, rcx=memfd_bytes_out, r8=landlock_out)
//   -> eax = active_renderer_count (non-crashed active renderers across all tabs)
// ============================================================================
iso_get_info:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov x21, x1    // pid_out (dword*)
    mov x22, x2    // crashed_out (dword*)
    mov x23, x3    // memfd_bytes_out (qword*)
    mov x24, x4    // landlock_out (dword*)

    call iso_tab_ptr
    cbz x8, iso_get_info.count_active
    mov x19, x8

    cbz x21, iso_get_info.o_crash
    ldr w8, [x19, #4]    // mov eax, [rbx + ISO_PID]
    str w8, [x21]
iso_get_info.o_crash:
    cbz x22, iso_get_info.o_memfd
    ldr w8, [x19, #40]    // mov eax, [rbx + ISO_CRASHED]
    str w8, [x22]
iso_get_info.o_memfd:
    cbz x23, iso_get_info.o_landlock
    ldr x8, [x19, #24]    // mov rax, [rbx + ISO_SHM_SIZE]
    str x8, [x23]
iso_get_info.o_landlock:
    cbz x24, iso_get_info.count_active
    ldr w8, [x19, #44]    // mov eax, [rbx + ISO_LANDLOCK_OK]
    str w8, [x24]

iso_get_info.count_active:
    mov w8, #0    // count = 0
    mov w3, #0    // i = 0
    adrp x19, g_iso_tabs
    add x19, x19, :lo12:g_iso_tabs
iso_get_info.cnt_loop:
    cmp w3, #8    // cmp ecx, MAX_TABS
    b.hs iso_get_info.done
    mov x2, x3
    lsl x2, x2, #6
    // cmp dword [rbx + rdx + ISO_ACTIVE], 0
    ldr w14, [x19, x2]
    cbz w14, iso_get_info.cnt_next
    // cmp dword [rbx + rdx + ISO_CRASHED], 0
    add x16, x19, x2
    ldr w14, [x16, #40]
    cbnz w14, iso_get_info.cnt_next
    add w8, w8, #1
iso_get_info.cnt_next:
    add w3, w3, #1
    b iso_get_info.cnt_loop

iso_get_info.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// iso_get_shm_pixels(edi=tab_idx) -> rax = pixels_ptr or 0
// ============================================================================
iso_get_shm_pixels:
    call iso_tab_ptr
    cbz x8, iso_get_shm_pixels.none
    // cmp dword [rax + ISO_ACTIVE], 0
    ldr w14, [x8]
    cbz w14, iso_get_shm_pixels.none
    ldr x8, [x8, #16]    // mov rax, [rax + ISO_SHM_PTR]
    return
iso_get_shm_pixels.none:
    mov w8, #0
    return

// ============================================================================
// iso_kill_renderer(edi=tab_idx)
// Gracefully shuts down (or kills) tab renderer, reaps PID, unmaps SHM, closes FDs.
// ============================================================================
iso_kill_renderer:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #40    // [rsp+0]=wstatus, [rsp+16]=timespec(16 bytes)

    call iso_tab_ptr
    cbz x8, iso_kill_renderer.done
    mov x19, x8
    // cmp dword [rbx + ISO_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, iso_kill_renderer.done

// Ask child to exit cleanly if IPC socket is open
    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    cmp w0, #0
    b.mi iso_kill_renderer.reap_child
    mov w1, #5    // mov esi, IPC_CMD_SHUTDOWN
    mov w2, #0
    mov w3, #0
    mov w4, #-1
    call ipc_send_msg
    ldr w0, [x19, #8]    // mov edi, [rbx + ISO_IPC_FD]
    call sys_close
    mov w14, #-1    // mov dword [rbx + ISO_IPC_FD], -1
    str w14, [x19, #8]

iso_kill_renderer.reap_child:
    ldr w8, [x19, #4]    // mov eax, [rbx + ISO_PID]
    cmp w8, #0
    b.le iso_kill_renderer.cleanup_shm
    // cmp dword [rbx + ISO_CRASHED], 0
    ldr w14, [x19, #40]
    cbnz w14, iso_kill_renderer.cleanup_shm

// Give child up to ~50ms to exit cleanly after SHUTDOWN
    mov w21, #10
iso_kill_renderer.reap_poll:
    ldr w0, [x19, #4]    // mov edi, [rbx + ISO_PID]
    mov x1, x28
    mov w2, #1
    mov w3, #0
    call sys_wait4
    cbnz x8, iso_kill_renderer.cleanup_shm    // reaped or ECHILD
    subs w21, w21, #1
    b.eq iso_kill_renderer.force_kill
    str xzr, [x28, #16]
    movz x14, #0x4b40    // 5 ms
    movk x14, #0x4c, lsl #16
    str x14, [x28, #24]
    add x0, x28, #16
    mov w1, #0
    call sys_nanosleep
    b iso_kill_renderer.reap_poll

iso_kill_renderer.force_kill:
    ldr w0, [x19, #4]    // mov edi, [rbx + ISO_PID]
    mov w1, #9
    call sys_kill
iso_kill_renderer.wait_kill:
    ldr w0, [x19, #4]    // mov edi, [rbx + ISO_PID]
    mov x1, x28
    mov w2, #0
    mov w3, #0
    call sys_wait4
    cmn x8, #4
    b.eq iso_kill_renderer.wait_kill

iso_kill_renderer.cleanup_shm:
    ldr x0, [x19, #16]    // mov rdi, [rbx + ISO_SHM_PTR]
    cbz x0, iso_kill_renderer.cleanup_memfd
    ldr x1, [x19, #24]    // mov rsi, [rbx + ISO_SHM_SIZE]
    call sys_munmap
iso_kill_renderer.cleanup_memfd:
    ldr w0, [x19, #12]    // mov edi, [rbx + ISO_MEMFD]
    cmp w0, #0
    b.mi iso_kill_renderer.zero_slot
    call sys_close
iso_kill_renderer.zero_slot:
    mov x0, x19
    mov w1, #64    // mov esi, ISO_TAB_SIZE
    call mem_zero
    mov w14, #-1    // mov dword [rbx + ISO_IPC_FD], -1
    str w14, [x19, #8]
    mov w14, #-1    // mov dword [rbx + ISO_MEMFD], -1
    str w14, [x19, #12]

iso_kill_renderer.done:
    add x28, x28, #40
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// iso_shutdown_all()
// Shuts down all active renderer processes cleanly.
// ============================================================================
iso_shutdown_all:
    str x19, [x28, #-8]!
    mov w19, #0
iso_shutdown_all.loop:
    cmp w19, #8    // cmp ebx, MAX_TABS
    b.hs iso_shutdown_all.done
    mov w0, w19
    call iso_kill_renderer
    add w19, w19, #1
    b iso_shutdown_all.loop
iso_shutdown_all.done:
    ldr x19, [x28], #8
    return
