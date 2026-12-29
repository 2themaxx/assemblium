// Translated from src/render/wayland.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/wayland.asm - Native Raw Wayland Wire Protocol Client (Zero libwayland-client)
// 100% Pure x86-64 NASM Assembly. Zero C, zero libc, zero external libraries.
//
// Speaks Wayland binary wire protocol directly over AF_UNIX SOCK_STREAM socket at
// $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY (fallback wayland-0):
//   - wl_display (id 1): sync (op 0), get_registry (op 1)
//   - wl_registry (id 2): global events (op 0), bind (op 0)
//   - wl_compositor (id 3): create_surface (op 0 -> id 7)
//   - wl_shm (id 4): create_pool (op 0 -> id 11 with SCM_RIGHTS memfd)
//   - wl_shm_pool (id 11): create_buffer (op 0 -> id 12 ARGB8888), destroy (op 1)
//   - wl_buffer (id 12): destroy (op 0)
//   - wl_surface (id 7): attach (op 1), damage (op 2), commit (op 6), destroy (op 0)
//   - xdg_wm_base (id 5): get_xdg_surface (op 2 -> id 8), pong (op 3)
//   - xdg_surface (id 8): get_toplevel (op 1 -> id 9), ack_configure (op 4)
//   - xdg_toplevel (id 9): set_title (op 2), configure/close events
//   - wl_seat (id 6): get_pointer (op 0 -> id 13), get_keyboard (op 1 -> id 14)
//
// Exports:
//   wl_is_available(rdi=envp) -> eax (1 if available, 0 otherwise)
//   wl_connect(rdi=wl_state_ptr, esi=width, edx=height, rcx=envp) -> rax=0 ok, -1 err
//   wl_set_title(rdi=wl_state_ptr, rsi=title_ptr, rdx=title_len)
//   wl_present(rdi=wl_state_ptr, rsi=fb_ptr) -> rax=0 ok, -1 err
//   wl_poll_event(rdi=wl_state_ptr, esi=extra_fd, edx=timeout_ms, rcx=ev_out) -> rax
//   wl_close(rdi=wl_state_ptr)

// ============================================================================
// WlState Struct (96 bytes exact — fits cleanly inside X11_SIZE / BS_X11)
// ============================================================================

// WL_GLOBALS_MASK bits

// Fixed Wayland Client Object IDs

// Linux evdev button codes

.section .rodata, "a", %progbits
.balign 4

env_wl_display:
    .ascii "WAYLAND_DISPLAY="
    .byte 0
env_xdg_runtime:
    .ascii "XDG_RUNTIME_DIR="
    .byte 0
default_wl_disp:
    .ascii "wayland-0"
    .byte 0
wl_memfd_name:
    .ascii "assemblium-wl-shm"
    .byte 0
wl_default_title:
    .ascii "Assemblium"

iface_compositor:
    .ascii "wl_compositor"
    .byte 0
iface_shm:
    .ascii "wl_shm"
    .byte 0
iface_xdg_wm_base:
    .ascii "xdg_wm_base"
    .byte 0
iface_seat:
    .ascii "wl_seat"
    .byte 0

// Linux evdev keycode -> lowercase ASCII (keycodes 0..57)
evdev_lower:
    .byte 0, 0, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x30, 0x2d, 0x3d, 0, 0
    .byte 0x71, 0x77, 0x65, 0x72, 0x74, 0x79, 0x75, 0x69, 0x6f, 0x70, 0x5b, 0x5d, 0, 0, 0x61, 0x73
    .byte 0x64, 0x66, 0x67, 0x68, 0x6a, 0x6b, 0x6c, 0x3b, 39, 0x60, 0, 0x5c, 0x7a, 0x78, 0x63, 0x76
    .byte 0x62, 0x6e, 0x6d, 0x2c, 0x2e, 0x2f, 0, 0x2a, 0, 0x20

// Linux evdev keycode -> shifted ASCII (keycodes 0..57)
evdev_upper:
    .byte 0, 0, 0x21, 0x40, 0x23, 0x24, 0x25, 0x5e, 0x26, 0x2a, 0x28, 0x29, 0x5f, 0x2b, 0, 0
    .byte 0x51, 0x57, 0x45, 0x52, 0x54, 0x59, 0x55, 0x49, 0x4f, 0x50, 0x7b, 0x7d, 0, 0, 0x41, 0x53
    .byte 0x44, 0x46, 0x47, 0x48, 0x4a, 0x4b, 0x4c, 0x3a, 0x22, 0x7e, 0, 0x7c, 0x5a, 0x58, 0x43, 0x56
    .byte 0x42, 0x4e, 0x4d, 0x3c, 0x3e, 0x3f, 0, 0x2a, 0, 0x20

.section .text, "ax", %progbits
.balign 16

.global wl_is_available
.global wl_connect
.global wl_set_title
.global wl_present
.global wl_poll_event
.global wl_close

// ============================================================================
// Internal helper: wl_find_env(rdi=envp, rsi=key_cstr, rdx=key_len) -> rax = val_ptr or 0
// ============================================================================
wl_find_env:
    cbz x0, wl_find_env.not_found
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // envp
    mov x21, x1    // key
    mov x22, x2    // key_len
wl_find_env.loop:
    ldr x0, [x19]
    cbz x0, wl_find_env.none
    mov x1, x21
    mov x2, x22
    call str_ncmp
    cbz x8, wl_find_env.found
    add x19, x19, #8
    b wl_find_env.loop
wl_find_env.found:
    ldr x8, [x19]
    add x8, x8, x22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
wl_find_env.none:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
wl_find_env.not_found:
    mov w8, #0
    return

// ============================================================================
// Internal helper: wl_build_sock_path(rdi=envp, rsi=out_buf_108, edx=require_disp_env)
//   -> rax = path_len (>0) or 0 on error
// Builds $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY (or absolute $WAYLAND_DISPLAY).
// ============================================================================
wl_build_sock_path:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov x19, x0    // envp
    mov x21, x1    // out_buf
    mov w24, w2    // require_disp_env

// Find WAYLAND_DISPLAY=
    mov x0, x19
    adrp x1, env_wl_display
    add x1, x1, :lo12:env_wl_display
    mov w2, #16
    call wl_find_env
    mov x22, x8    // disp_val (or 0)

// Find XDG_RUNTIME_DIR=
    mov x0, x19
    adrp x1, env_xdg_runtime
    add x1, x1, :lo12:env_xdg_runtime
    mov w2, #16
    call wl_find_env
    mov x23, x8    // xdg_val (or 0)

// Check requirements
    cbz w24, wl_build_sock_path.allow_fallback
    cbz x22, wl_build_sock_path.fail
    ldrb w14, [x22]
    cbz w14, wl_build_sock_path.fail
    cbz x23, wl_build_sock_path.fail
    ldrb w14, [x23]
    cbz w14, wl_build_sock_path.fail
    b wl_build_sock_path.build

wl_build_sock_path.allow_fallback:
    cbz x22, wl_build_sock_path.use_default_disp
    ldrb w14, [x22]
    cbnz w14, wl_build_sock_path.build
wl_build_sock_path.use_default_disp:
    adrp x22, default_wl_disp
    add x22, x22, :lo12:default_wl_disp

wl_build_sock_path.build:
// If WAYLAND_DISPLAY starts with '/', copy it directly
    ldrb w14, [x22]
    cmp w14, #47
    b.ne wl_build_sock_path.join_dir
    mov x0, x22
    call str_len
    cbz x8, wl_build_sock_path.fail
    cmp x8, #107
    b.hi wl_build_sock_path.fail
    mov x19, x8
    mov x0, x21
    mov x1, x22
    mov x2, x19
    call mem_copy
    strb wzr, [x21, x19]
    mov x8, x19
    b wl_build_sock_path.done

wl_build_sock_path.join_dir:
    cbz x23, wl_build_sock_path.fail
    mov x0, x23
    call str_len
    cbz x8, wl_build_sock_path.fail
    mov x19, x8    // xdg_len
    mov x0, x22
    call str_len
    cbz x8, wl_build_sock_path.fail
    mov x24, x8    // disp_len
    add x8, x19, x24    // xdg_len + '/' + disp_len
    add x8, x8, #1
    cmp x8, #107
    b.hi wl_build_sock_path.fail

    mov x0, x21
    mov x1, x23
    mov x2, x19
    call mem_copy
    mov w14, #47
    strb w14, [x21, x19]
    add x0, x21, x19
    add x0, x0, #1
    mov x1, x22
    mov x2, x24
    call mem_copy
    add x8, x19, x24
    add x8, x8, #1
    strb wzr, [x21, x8]
    b wl_build_sock_path.done

wl_build_sock_path.fail:
    mov w8, #0
wl_build_sock_path.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal helper: wl_send_raw(edi=fd, rsi=buf, edx=len, ecx=pass_fd_or_neg1) -> rax=0 ok, <0 err
// Sends a Wayland wire message over SOCK_STREAM with optional SCM_RIGHTS fd.
// ============================================================================
wl_send_raw:
    cmp w3, #0
    b.pl wl_send_raw.send_with_fd
// Plain stream send via sendmsg(MSG_NOSIGNAL)
wl_send_raw.plain_send:
    str x19, [x28, #-8]!
    sub x28, x28, #112    // [rsp+0..15]=iov, [rsp+16..71]=msghdr
    mov w19, w0
    str x1, [x28]
    mov w8, w2
    str x8, [x28, #8]
    mov w8, #0
    str x8, [x28, #16]    // msg_name
    str x8, [x28, #24]    // msg_namelen
    mov x4, x28
    str x4, [x28, #32]    // msg_iov
    mov x14, #1    // msg_iovlen
    str x14, [x28, #40]
    str x8, [x28, #48]    // msg_control
    str x8, [x28, #56]    // msg_controllen
    str x8, [x28, #64]    // msg_flags
wl_send_raw.plain_retry:
    mov w0, w19
    add x1, x28, #16
    mov w2, #16384    // mov edx, MSG_NOSIGNAL
    call sys_sendmsg
    cmn x8, #4
    b.eq wl_send_raw.plain_retry
    cmp x8, #0
    b.le wl_send_raw.plain_err
// Advance if partial write
    ldr x14, [x28, #8]
    sub x14, x14, x8
    str x14, [x28, #8]
    ldr x14, [x28]
    add x14, x14, x8
    str x14, [x28]
    ldr x14, [x28, #8]
    cmp x14, #0
    b.hi wl_send_raw.plain_retry
    mov w8, #0
    add x28, x28, #112
    ldr x19, [x28], #8
    return
wl_send_raw.plain_err:
    mov x8, #-1
    add x28, x28, #112
    ldr x19, [x28], #8
    return

wl_send_raw.send_with_fd:
    str x19, [x28, #-8]!
    sub x28, x28, #128    // [rsp+0..15]=iov, [rsp+16..71]=msghdr, [rsp+72..95]=cmsg
    mov w19, w0
    str x1, [x28]
    mov w8, w2
    str x8, [x28, #8]

    mov w8, #0
    str x8, [x28, #16]    // msg_name
    str x8, [x28, #24]    // msg_namelen
    mov x4, x28
    str x4, [x28, #32]    // msg_iov
    mov x14, #1    // msg_iovlen
    str x14, [x28, #40]
    add x4, x28, #72
    str x4, [x28, #48]    // msg_control
    mov x14, #24    // mov qword [rsp + 56], CMSG_SPACE_FD
    str x14, [x28, #56]
    str x8, [x28, #64]    // msg_flags

    mov x14, #20    // mov qword [rsp + 72], CMSG_LEN_FD
    str x14, [x28, #72]
    mov w14, #1    // mov dword [rsp + 80], SOL_SOCKET
    str w14, [x28, #80]
    mov w14, #1    // mov dword [rsp + 84], SCM_RIGHTS
    str w14, [x28, #84]
    str w3, [x28, #88]    // fd
    str wzr, [x28, #92]

wl_send_raw.fd_retry:
    mov w0, w19
    add x1, x28, #16
    mov w2, #16384    // mov edx, MSG_NOSIGNAL
    call sys_sendmsg
    cmn x8, #4
    b.eq wl_send_raw.fd_retry
    cmp x8, #0
    b.le wl_send_raw.fd_err
    mov w8, #0
    add x28, x28, #128
    ldr x19, [x28], #8
    return
wl_send_raw.fd_err:
    mov x8, #-1
    add x28, x28, #128
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal helper: wl_send_bind(rdi=wl, esi=name, rdx=iface_cstr, ecx=ver, r8d=new_id)
// Sends wl_registry(2).bind(name, iface, ver, new_id) [opcode 0].
// ============================================================================
wl_send_bind:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #128    // message buffer (up to 112 bytes)

    mov x19, x0    // wl
    mov w21, w1    // name
    mov x22, x2    // iface_cstr
    mov w23, w3    // version
    mov w24, w4    // new_id

    mov x0, x22
    call str_len
    add x8, x8, #1    // len_with_nul
    cmp x8, #64
    b.hi wl_send_bind.done
    mov x3, x8    // rcx = len_with_nul
    add x2, x8, #3
    and x2, x2, #0xfffffffffffffffc    // rdx = padded_len

// Total size = 8 (hdr) + 4 (name) + 4 (str_len) + padded_len + 4 (ver) + 4 (new_id)
    add x4, x2, #24

// Zero buffer
    stp x2, x3, [x28, #-16]!
    str x4, [x28, #-8]!
    mov x0, x28
    add x0, x0, #24
    mov x1, x4
    call mem_zero
    ldp x4, x2, [x28], #16
    ldr x3, [x28], #8

// Header
    mov w14, #2    // mov dword [rsp + 0], WL_ID_REGISTRY
    str w14, [x28]
    mov w8, w4
    lsl w8, w8, #16    // opcode 0 (bind)
    str w8, [x28, #4]
    str w21, [x28, #8]    // global name
    str w3, [x28, #12]    // interface string len (with NUL)

// Copy interface string including NUL
    stp x4, x2, [x28, #-16]!
    add x0, x28, #32    // rsp + 16
    mov x1, x22
    mov x2, x3
    call mem_copy
    ldp x4, x2, [x28], #16

// version and new_id at offset 16 + padded_len
    add x16, x28, x2
    str w23, [x16, #16]
    add x16, x28, x2
    str w24, [x16, #20]

    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x28
    mov w2, w4
    mov w3, #-1
    call wl_send_raw

wl_send_bind.done:
    add x28, x28, #128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal helper: wl_recv_more(rdi=wl) -> rax = bytes read (>0), 0 EOF, <0 err
// Compacts WL_RX_BUF and reads incoming Wayland wire bytes via recvmsg,
// closing any ancillary SCM_RIGHTS FDs (e.g. wl_keyboard.keymap) to avoid leaks.
// ============================================================================
wl_recv_more:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #120    // [rsp+0..15]=iov, [rsp+16..71]=msghdr, [rsp+72..95]=cmsg

    mov x19, x0
    ldr x21, [x19, #64]    // mov r12, [rbx + WL_RX_BUF]
    cbz x21, wl_recv_more.err

// Compact unread bytes to offset 0 if WL_RX_OFF > 0
    ldr w8, [x19, #72]    // mov eax, [rbx + WL_RX_OFF]
    cbz w8, wl_recv_more.no_compact
    ldr w3, [x19, #76]    // mov ecx, [rbx + WL_RX_LEN]
    sub w3, w3, w8
    str wzr, [x19, #72]    // mov dword [rbx + WL_RX_OFF], 0
    str w3, [x19, #76]    // mov [rbx + WL_RX_LEN], ecx
    cbz w3, wl_recv_more.no_compact
    mov x0, x21
    add x1, x21, x8
    mov w2, w3
    call mem_copy
wl_recv_more.no_compact:
    ldr w8, [x19, #76]    // mov eax, [rbx + WL_RX_LEN]
    mov w3, #4096    // mov ecx, WL_RX_CAP
    sub w3, w3, w8
    cmp w3, #0
    b.le wl_recv_more.err

    add x2, x21, x8
    str x2, [x28]    // iov_base
    str x3, [x28, #8]    // iov_len

    mov w8, #0
    str x8, [x28, #16]
    str x8, [x28, #24]
    mov x2, x28
    str x2, [x28, #32]
    mov x14, #1
    str x14, [x28, #40]
    add x2, x28, #72
    str x2, [x28, #48]
    mov x14, #24    // mov qword [rsp + 56], CMSG_SPACE_FD
    str x14, [x28, #56]
    str x8, [x28, #64]
    str x8, [x28, #72]
    str x8, [x28, #80]
    str x8, [x28, #88]

wl_recv_more.retry:
    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    add x1, x28, #16
    mov w2, #0
    call sys_recvmsg
    cmn x8, #4
    b.eq wl_recv_more.retry
    cmp x8, #0
    b.le wl_recv_more.done

    ldr w14, [x19, #76]    // add [rbx + WL_RX_LEN], eax
    add w14, w14, w8
    str w14, [x19, #76]

// Close any received SCM_RIGHTS fd (e.g. wl_keyboard keymap fd)
    ldr x3, [x28, #56]
    cmp x3, #20    // cmp rcx, CMSG_LEN_FD
    b.lo wl_recv_more.done
    ldr w14, [x28, #80]    // cmp dword [rsp + 80], SOL_SOCKET
    cmp w14, #1
    b.ne wl_recv_more.done
    ldr w14, [x28, #84]    // cmp dword [rsp + 84], SCM_RIGHTS
    cmp w14, #1
    b.ne wl_recv_more.done
    ldr w0, [x28, #88]
    cmp w0, #0
    b.mi wl_recv_more.done
    str x8, [x28, #-8]!
    call sys_close
    ldr x8, [x28], #8
    b wl_recv_more.done

wl_recv_more.err:
    mov x8, #-1
wl_recv_more.done:
    add x28, x28, #120
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal helper: wl_dispatch_one(rdi=wl, rsi=ev_out_or_null)
//   -> eax = 1 if UI event written to ev_out, 0 if protocol event handled, -1 if need more bytes
// Consumes one complete Wayland message from WL_RX_BUF if available.
// ============================================================================
wl_dispatch_one:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48    // scratch for small reply messages (pong, ack_configure, get_ptr/kbd)

    mov x19, x0    // wl
    mov x21, x1    // ev_out (may be NULL)

    ldr w8, [x19, #76]    // mov eax, [rbx + WL_RX_LEN]
    ldr w3, [x19, #72]    // mov ecx, [rbx + WL_RX_OFF]
    sub w8, w8, w3    // avail bytes
    cmp w8, #8
    b.lo wl_dispatch_one.need_more

    ldr x22, [x19, #64]    // mov r13, [rbx + WL_RX_BUF]
    add x22, x22, x3    // msg_ptr

    ldr w23, [x22]    // obj_id
    ldr w24, [x22, #4]    // (size << 16) | opcode
    mov w2, w24
    lsr w2, w2, #16    // msg_size
    cmp w2, #8
    b.lo wl_dispatch_one.bad_msg
    cmp w8, w2
    b.lo wl_dispatch_one.need_more

// Advance rx offset past this message
    add w3, w3, w2
    str w3, [x19, #72]    // mov [rbx + WL_RX_OFF], ecx
    ldr w15, [x19, #76]    // cmp ecx, [rbx + WL_RX_LEN]
    cmp w3, w15
    b.ne wl_dispatch_one.do_dispatch
    str wzr, [x19, #72]    // mov dword [rbx + WL_RX_OFF], 0
    str wzr, [x19, #76]    // mov dword [rbx + WL_RX_LEN], 0

wl_dispatch_one.do_dispatch:
    and w24, w24, #0xffff    // opcode

// --- wl_registry (id=2), op 0 = global(name, iface, version) ---
    cmp w23, #2    // cmp r14d, WL_ID_REGISTRY
    b.ne wl_dispatch_one.chk_sync_cb
    cbnz w24, wl_dispatch_one.handled
    cmp w2, #20
    b.lo wl_dispatch_one.handled
    ldr w8, [x22, #8]    // global name
    ldr w3, [x22, #12]    // str_len (includes NUL)
    cbz w3, wl_dispatch_one.handled
    add w4, w3, #3
    and w4, w4, #0xfffffffc    // padded str len
    add w5, w4, #20
    cmp w5, w2
    b.hi wl_dispatch_one.handled
    add x16, x22, x4    // version
    ldr w9, [x16, #16]
    add x10, x22, #16    // iface_str

// Check "wl_compositor" (len 14 incl NUL)
    ldr w14, [x22, #12]
    cmp w14, #14
    b.ne wl_dispatch_one.chk_g_shm
    stp x10, x9, [x28, #-16]!
    mov x0, x10
    adrp x1, iface_compositor
    add x1, x1, :lo12:iface_compositor
    mov w2, #14
    call str_ncmp
    ldp x10, x9, [x28], #16
    cbnz x8, wl_dispatch_one.chk_g_shm
// Bind wl_compositor (id 3, ver min(ver, 4))
    mov w3, w9
    cmp w3, #4
    b.ls wl_dispatch_one.vc_ok
    mov w3, #4
wl_dispatch_one.vc_ok:
    mov x0, x19
    ldr w1, [x22, #8]
    adrp x2, iface_compositor
    add x2, x2, :lo12:iface_compositor
    mov w4, #3    // mov r8d, WL_ID_COMPOSITOR
    call wl_send_bind
    ldr w14, [x19, #32]    // or dword [rbx + WL_GLOBALS_MASK], WLG_COMPOSITOR
    orr w14, w14, #0x1
    str w14, [x19, #32]
    b wl_dispatch_one.handled

wl_dispatch_one.chk_g_shm:
    ldr w14, [x22, #12]    // "wl_shm\0"
    cmp w14, #7
    b.ne wl_dispatch_one.chk_g_xdg
    stp x10, x9, [x28, #-16]!
    mov x0, x10
    adrp x1, iface_shm
    add x1, x1, :lo12:iface_shm
    mov w2, #7
    call str_ncmp
    ldp x10, x9, [x28], #16
    cbnz x8, wl_dispatch_one.chk_g_xdg
    mov x0, x19
    ldr w1, [x22, #8]
    adrp x2, iface_shm
    add x2, x2, :lo12:iface_shm
    mov w3, #1
    mov w4, #4    // mov r8d, WL_ID_SHM
    call wl_send_bind
    ldr w14, [x19, #32]    // or dword [rbx + WL_GLOBALS_MASK], WLG_SHM
    orr w14, w14, #0x2
    str w14, [x19, #32]
    b wl_dispatch_one.handled

wl_dispatch_one.chk_g_xdg:
    ldr w14, [x22, #12]    // "xdg_wm_base\0"
    cmp w14, #12
    b.ne wl_dispatch_one.chk_g_seat
    stp x10, x9, [x28, #-16]!
    mov x0, x10
    adrp x1, iface_xdg_wm_base
    add x1, x1, :lo12:iface_xdg_wm_base
    mov w2, #12
    call str_ncmp
    ldp x10, x9, [x28], #16
    cbnz x8, wl_dispatch_one.chk_g_seat
    mov w3, w9
    cmp w3, #2
    b.ls wl_dispatch_one.vx_ok
    mov w3, #2
wl_dispatch_one.vx_ok:
    mov x0, x19
    ldr w1, [x22, #8]
    adrp x2, iface_xdg_wm_base
    add x2, x2, :lo12:iface_xdg_wm_base
    mov w4, #5    // mov r8d, WL_ID_XDG_WM_BASE
    call wl_send_bind
    ldr w14, [x19, #32]    // or dword [rbx + WL_GLOBALS_MASK], WLG_XDG_WM_BASE
    orr w14, w14, #0x4
    str w14, [x19, #32]
    b wl_dispatch_one.handled

wl_dispatch_one.chk_g_seat:
    ldr w14, [x22, #12]    // "wl_seat\0"
    cmp w14, #8
    b.ne wl_dispatch_one.handled
    stp x10, x9, [x28, #-16]!
    mov x0, x10
    adrp x1, iface_seat
    add x1, x1, :lo12:iface_seat
    mov w2, #8
    call str_ncmp
    ldp x10, x9, [x28], #16
    cbnz x8, wl_dispatch_one.handled
    mov w3, w9
    cmp w3, #5
    b.ls wl_dispatch_one.vs_ok
    mov w3, #5
wl_dispatch_one.vs_ok:
    mov x0, x19
    ldr w1, [x22, #8]
    adrp x2, iface_seat
    add x2, x2, :lo12:iface_seat
    mov w4, #6    // mov r8d, WL_ID_SEAT
    call wl_send_bind
    ldr w14, [x19, #32]    // or dword [rbx + WL_GLOBALS_MASK], WLG_SEAT
    orr w14, w14, #0x8
    str w14, [x19, #32]
    b wl_dispatch_one.handled

// --- wl_callback (id=10), op 0 = done ---
wl_dispatch_one.chk_sync_cb:
    cmp w23, #10    // cmp r14d, WL_ID_SYNC_CB
    b.ne wl_dispatch_one.chk_xdg_base
    cbnz w24, wl_dispatch_one.handled
    mov w14, #1    // mov dword [rbx + WL_SYNC_DONE], 1
    str w14, [x19, #36]
    b wl_dispatch_one.handled

// --- xdg_wm_base (id=5), op 0 = ping(serial) -> reply pong(serial) ---
wl_dispatch_one.chk_xdg_base:
    cmp w23, #5    // cmp r14d, WL_ID_XDG_WM_BASE
    b.ne wl_dispatch_one.chk_xdg_surf
    cbnz w24, wl_dispatch_one.handled
    cmp w2, #12
    b.lo wl_dispatch_one.handled
    mov w14, #5    // mov dword [rsp + 0], WL_ID_XDG_WM_BASE
    str w14, [x28]
    movz w14, #0x3    // op 3 = pong
    movk w14, #0xc, lsl #16
    str w14, [x28, #4]
    ldr w8, [x22, #8]    // serial
    str w8, [x28, #8]
    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x28
    mov w2, #12
    mov w3, #-1
    call wl_send_raw
    b wl_dispatch_one.handled

// --- xdg_surface (id=8), op 0 = configure(serial) -> reply ack_configure(serial) ---
wl_dispatch_one.chk_xdg_surf:
    cmp w23, #8    // cmp r14d, WL_ID_XDG_SURFACE
    b.ne wl_dispatch_one.chk_xdg_top
    cbnz w24, wl_dispatch_one.handled
    cmp w2, #12
    b.lo wl_dispatch_one.handled
    mov w14, #8    // mov dword [rsp + 0], WL_ID_XDG_SURFACE
    str w14, [x28]
    movz w14, #0x4    // op 4 = ack_configure
    movk w14, #0xc, lsl #16
    str w14, [x28, #4]
    ldr w8, [x22, #8]    // serial
    str w8, [x28, #8]
    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x28
    mov w2, #12
    mov w3, #-1
    call wl_send_raw

    mov w14, #1    // mov dword [rbx + WL_CONFIGURED], 1
    str w14, [x19, #40]

// If xdg_toplevel sent new non-zero dimensions, emit EV_RESIZE
    cbz x21, wl_dispatch_one.handled
    ldr w8, [x19, #56]    // mov eax, [rbx + WL_PENDING_W]
    ldr w3, [x19, #60]    // mov ecx, [rbx + WL_PENDING_H]
    str wzr, [x19, #56]    // mov dword [rbx + WL_PENDING_W], 0
    str wzr, [x19, #60]    // mov dword [rbx + WL_PENDING_H], 0
    cmp w8, #0
    b.le wl_dispatch_one.emit_expose
    cmp w3, #0
    b.le wl_dispatch_one.emit_expose
    ldr w15, [x19, #4]    // cmp eax, [rbx + WL_WIDTH]
    cmp w8, w15
    b.ne wl_dispatch_one.do_ev_resize
    ldr w15, [x19, #8]    // cmp ecx, [rbx + WL_HEIGHT]
    cmp w3, w15
    b.eq wl_dispatch_one.emit_expose
wl_dispatch_one.do_ev_resize:
    str w8, [x19, #4]    // mov [rbx + WL_WIDTH], eax
    str w3, [x19, #8]    // mov [rbx + WL_HEIGHT], ecx
    mov x0, x21
    mov w1, #32    // mov esi, EV_SIZE
    stp x3, x8, [x28, #-16]!
    call mem_zero
    ldp x3, x8, [x28], #16
    mov w14, #2    // mov dword [r12 + EV_TYPE], EV_RESIZE
    str w14, [x21]
    str w8, [x21, #24]    // mov [r12 + EV_W], eax
    str w3, [x21, #28]    // mov [r12 + EV_H], ecx
    mov w8, #1
    b wl_dispatch_one.ret

wl_dispatch_one.emit_expose:
    mov x0, x21
    mov w1, #32    // mov esi, EV_SIZE
    call mem_zero
    mov w14, #1    // mov dword [r12 + EV_TYPE], EV_EXPOSE
    str w14, [x21]
    mov w8, #1
    b wl_dispatch_one.ret

// --- xdg_toplevel (id=9): op 0 = configure(w, h, states), op 1 = close() ---
wl_dispatch_one.chk_xdg_top:
    cmp w23, #9    // cmp r14d, WL_ID_XDG_TOPLEVEL
    b.ne wl_dispatch_one.chk_seat
    cbz w24, wl_dispatch_one.top_configure
    cmp w24, #1
    b.ne wl_dispatch_one.handled
// close -> emit EV_CLOSE
    cbz x21, wl_dispatch_one.handled
    mov x0, x21
    mov w1, #32    // mov esi, EV_SIZE
    call mem_zero
    mov w14, #6    // mov dword [r12 + EV_TYPE], EV_CLOSE
    str w14, [x21]
    mov w8, #1
    b wl_dispatch_one.ret
wl_dispatch_one.top_configure:
    cmp w2, #16
    b.lo wl_dispatch_one.handled
    ldr w8, [x22, #8]
    str w8, [x19, #56]    // mov [rbx + WL_PENDING_W], eax
    ldr w8, [x22, #12]
    str w8, [x19, #60]    // mov [rbx + WL_PENDING_H], eax
    b wl_dispatch_one.handled

// --- wl_seat (id=6), op 0 = capabilities(caps) ---
wl_dispatch_one.chk_seat:
    cmp w23, #6    // cmp r14d, WL_ID_SEAT
    b.ne wl_dispatch_one.chk_pointer
    cbnz w24, wl_dispatch_one.handled
    cmp w2, #12
    b.lo wl_dispatch_one.handled
    ldr w23, [x22, #8]    // capabilities bitmask (1=pointer, 2=keyboard)
    tst w23, #0x1
    b.eq wl_dispatch_one.seat_kbd
    ldr w14, [x19, #32]    // test dword [rbx + WL_GLOBALS_MASK], WLG_POINTER
    tst w14, #0x10
    b.ne wl_dispatch_one.seat_kbd
    ldr w14, [x19, #32]    // or dword [rbx + WL_GLOBALS_MASK], WLG_POINTER
    orr w14, w14, #0x10
    str w14, [x19, #32]
    mov w14, #6    // mov dword [rsp + 0], WL_ID_SEAT
    str w14, [x28]
    mov w14, #0xc0000    // op 0 = get_pointer
    str w14, [x28, #4]
    mov w14, #13    // mov dword [rsp + 8], WL_ID_POINTER
    str w14, [x28, #8]
    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x28
    mov w2, #12
    mov w3, #-1
    call wl_send_raw
wl_dispatch_one.seat_kbd:
    tst w23, #0x2
    b.eq wl_dispatch_one.handled
    ldr w14, [x19, #32]    // test dword [rbx + WL_GLOBALS_MASK], WLG_KEYBOARD
    tst w14, #0x20
    b.ne wl_dispatch_one.handled
    ldr w14, [x19, #32]    // or dword [rbx + WL_GLOBALS_MASK], WLG_KEYBOARD
    orr w14, w14, #0x20
    str w14, [x19, #32]
    mov w14, #6    // mov dword [rsp + 0], WL_ID_SEAT
    str w14, [x28]
    movz w14, #0x1    // op 1 = get_keyboard
    movk w14, #0xc, lsl #16
    str w14, [x28, #4]
    mov w14, #14    // mov dword [rsp + 8], WL_ID_KEYBOARD
    str w14, [x28, #8]
    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x28
    mov w2, #12
    mov w3, #-1
    call wl_send_raw
    b wl_dispatch_one.handled

// --- wl_pointer (id=13): enter(0), motion(2), button(3), axis(4) ---
wl_dispatch_one.chk_pointer:
    cmp w23, #13    // cmp r14d, WL_ID_POINTER
    b.ne wl_dispatch_one.chk_keyboard
    // enter(serial, surface, fixed x, fixed y)
    cbz w24, wl_dispatch_one.ptr_enter
    cmp w24, #2    // motion(time, fixed x, fixed y)
    b.eq wl_dispatch_one.ptr_motion
    cmp w24, #3    // button(serial, time, button, state)
    b.eq wl_dispatch_one.ptr_button
    cmp w24, #4    // axis(time, axis, fixed value)
    b.eq wl_dispatch_one.ptr_axis
    b wl_dispatch_one.handled

wl_dispatch_one.ptr_enter:
    cmp w2, #24
    b.lo wl_dispatch_one.handled
    ldr w8, [x22, #16]
    asr w8, w8, #8
    str w8, [x19, #44]    // mov [rbx + WL_PTR_X], eax
    ldr w8, [x22, #20]
    asr w8, w8, #8
    str w8, [x19, #48]    // mov [rbx + WL_PTR_Y], eax
    b wl_dispatch_one.handled

wl_dispatch_one.ptr_motion:
    cmp w2, #20
    b.lo wl_dispatch_one.handled
    ldr w8, [x22, #12]
    asr w8, w8, #8
    str w8, [x19, #44]    // mov [rbx + WL_PTR_X], eax
    ldr w3, [x22, #16]
    asr w3, w3, #8
    str w3, [x19, #48]    // mov [rbx + WL_PTR_Y], ecx
    cbz x21, wl_dispatch_one.handled
    mov x0, x21
    mov w1, #32    // mov esi, EV_SIZE
    call mem_zero
    mov w14, #5    // mov dword [r12 + EV_TYPE], EV_MOUSE_MOVE
    str w14, [x21]
    ldr w8, [x19, #44]    // mov eax, [rbx + WL_PTR_X]
    str w8, [x21, #4]    // mov [r12 + EV_X], eax
    ldr w8, [x19, #48]    // mov eax, [rbx + WL_PTR_Y]
    str w8, [x21, #8]    // mov [r12 + EV_Y], eax
    mov w8, #1
    b wl_dispatch_one.ret

wl_dispatch_one.ptr_button:
    cmp w2, #24
    b.lo wl_dispatch_one.handled
    ldr w14, [x22, #20]    // state == WL_POINTER_BUTTON_STATE_PRESSED
    cmp w14, #1
    b.ne wl_dispatch_one.handled
    cbz x21, wl_dispatch_one.handled
    ldr w8, [x22, #16]    // linux evdev button code
    mov w3, #1
    cmp w8, #272    // cmp eax, BTN_LEFT
    b.eq wl_dispatch_one.btn_mapped
    mov w3, #3
    cmp w8, #273    // cmp eax, BTN_RIGHT
    b.eq wl_dispatch_one.btn_mapped
    mov w3, #2
    cmp w8, #274    // cmp eax, BTN_MIDDLE
    b.eq wl_dispatch_one.btn_mapped
    b wl_dispatch_one.handled
wl_dispatch_one.btn_mapped:
    str x3, [x28, #-8]!
    mov x0, x21
    mov w1, #32    // mov esi, EV_SIZE
    call mem_zero
    ldr x3, [x28], #8
    mov w14, #4    // mov dword [r12 + EV_TYPE], EV_MOUSE_DOWN
    str w14, [x21]
    str w3, [x21, #20]    // mov [r12 + EV_BUTTON], ecx
    ldr w8, [x19, #44]    // mov eax, [rbx + WL_PTR_X]
    str w8, [x21, #4]    // mov [r12 + EV_X], eax
    ldr w8, [x19, #48]    // mov eax, [rbx + WL_PTR_Y]
    str w8, [x21, #8]    // mov [r12 + EV_Y], eax
    mov w8, #1
    b wl_dispatch_one.ret

wl_dispatch_one.ptr_axis:
    cmp w2, #20
    b.lo wl_dispatch_one.handled
    // vertical scroll axis
    ldr w14, [x22, #12]
    cbnz w14, wl_dispatch_one.handled
    cbz x21, wl_dispatch_one.handled
    ldr w8, [x22, #16]    // wl_fixed_t delta
    cmp w8, #0
    b.eq wl_dispatch_one.handled
    mov w3, #5    // wheel down (positive delta)
    b.pl wl_dispatch_one.axis_emit
    mov w3, #4    // wheel up (negative delta)
wl_dispatch_one.axis_emit:
    str x3, [x28, #-8]!
    mov x0, x21
    mov w1, #32    // mov esi, EV_SIZE
    call mem_zero
    ldr x3, [x28], #8
    mov w14, #4    // mov dword [r12 + EV_TYPE], EV_MOUSE_DOWN
    str w14, [x21]
    str w3, [x21, #20]    // mov [r12 + EV_BUTTON], ecx
    ldr w8, [x19, #44]    // mov eax, [rbx + WL_PTR_X]
    str w8, [x21, #4]    // mov [r12 + EV_X], eax
    ldr w8, [x19, #48]    // mov eax, [rbx + WL_PTR_Y]
    str w8, [x21, #8]    // mov [r12 + EV_Y], eax
    mov w8, #1
    b wl_dispatch_one.ret

// --- wl_keyboard (id=14): key(3), modifiers(4) ---
wl_dispatch_one.chk_keyboard:
    cmp w23, #14    // cmp r14d, WL_ID_KEYBOARD
    b.ne wl_dispatch_one.handled
    cmp w24, #4    // modifiers(serial, depressed, latched, locked, group)
    b.eq wl_dispatch_one.kbd_mods
    cmp w24, #3    // key(serial, time, key, state)
    b.ne wl_dispatch_one.handled
    cmp w2, #24
    b.lo wl_dispatch_one.handled
    ldr w14, [x22, #20]    // state == pressed
    cmp w14, #1
    b.ne wl_dispatch_one.handled
    cbz x21, wl_dispatch_one.handled

// Translate Linux evdev keycode in eax -> ASCII / UIKEY_*
    ldr w8, [x22, #16]
    cmp w8, #14
    b.eq wl_dispatch_one.k_bs
    cmp w8, #28
    b.eq wl_dispatch_one.k_enter
    cmp w8, #96
    b.eq wl_dispatch_one.k_enter
    cmp w8, #1
    b.eq wl_dispatch_one.k_esc
    cmp w8, #15
    b.eq wl_dispatch_one.k_tab
    cmp w8, #103
    b.eq wl_dispatch_one.k_up
    cmp w8, #108
    b.eq wl_dispatch_one.k_down
    cmp w8, #105
    b.eq wl_dispatch_one.k_left
    cmp w8, #106
    b.eq wl_dispatch_one.k_right
    cmp w8, #104
    b.eq wl_dispatch_one.k_pgup
    cmp w8, #109
    b.eq wl_dispatch_one.k_pgdn
    cmp w8, #102
    b.eq wl_dispatch_one.k_home
    cmp w8, #107
    b.eq wl_dispatch_one.k_end
    cmp w8, #111
    b.eq wl_dispatch_one.k_del
    cmp w8, #88
    b.eq wl_dispatch_one.k_f12

    cmp w8, #57
    b.hi wl_dispatch_one.handled
    adrp x3, evdev_lower
    add x3, x3, :lo12:evdev_lower
    ldr w14, [x19, #52]    // test dword [rbx + WL_MODS], MOD_SHIFT
    tst w14, #0x1
    b.eq wl_dispatch_one.k_tbl
    adrp x3, evdev_upper
    add x3, x3, :lo12:evdev_upper
wl_dispatch_one.k_tbl:
    ldrb w8, [x3, x8]
    cbz w8, wl_dispatch_one.handled
    b wl_dispatch_one.k_emit

wl_dispatch_one.k_bs:
    mov w8, #257    // .k_bs:    mov eax, UIKEY_BACKSPACE
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_enter:
    mov w8, #258    // .k_enter: mov eax, UIKEY_ENTER
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_esc:
    mov w8, #259    // .k_esc:   mov eax, UIKEY_ESCAPE
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_tab:
    mov w8, #260    // .k_tab:   mov eax, UIKEY_TAB
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_up:
    mov w8, #261    // .k_up:    mov eax, UIKEY_UP
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_down:
    mov w8, #262    // .k_down:  mov eax, UIKEY_DOWN
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_left:
    mov w8, #263    // .k_left:  mov eax, UIKEY_LEFT
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_right:
    mov w8, #264    // .k_right: mov eax, UIKEY_RIGHT
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_pgup:
    mov w8, #265    // .k_pgup:  mov eax, UIKEY_PGUP
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_pgdn:
    mov w8, #266    // .k_pgdn:  mov eax, UIKEY_PGDN
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_home:
    mov w8, #267    // .k_home:  mov eax, UIKEY_HOME
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_end:
    mov w8, #268    // .k_end:   mov eax, UIKEY_END
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_del:
    mov w8, #269    // .k_del:   mov eax, UIKEY_DELETE
    b wl_dispatch_one.k_emit
wl_dispatch_one.k_f12:
    mov w8, #270    // .k_f12:   mov eax, UIKEY_F12

wl_dispatch_one.k_emit:
    str x8, [x28, #-8]!
    mov x0, x21
    mov w1, #32    // mov esi, EV_SIZE
    call mem_zero
    ldr x8, [x28], #8
    mov w14, #3    // mov dword [r12 + EV_TYPE], EV_KEYPRESS
    str w14, [x21]
    str w8, [x21, #12]    // mov [r12 + EV_KEY], eax
    ldr w3, [x19, #52]    // mov ecx, [rbx + WL_MODS]
    str w3, [x21, #16]    // mov [r12 + EV_MODS], ecx
    mov w8, #1
    b wl_dispatch_one.ret

wl_dispatch_one.kbd_mods:
    cmp w2, #24
    b.lo wl_dispatch_one.handled
    ldr w8, [x22, #12]    // mods_depressed (XKB standard bits: 0=Shift, 2=Ctrl, 3=Alt)
    mov w3, #0
    tst w8, #0x1
    b.eq wl_dispatch_one.km_ctrl
    orr w3, w3, #0x1    // or ecx, MOD_SHIFT
wl_dispatch_one.km_ctrl:
    tst w8, #0x4
    b.eq wl_dispatch_one.km_alt
    orr w3, w3, #0x2    // or ecx, MOD_CTRL
wl_dispatch_one.km_alt:
    tst w8, #0x8
    b.eq wl_dispatch_one.km_store
    orr w3, w3, #0x4    // or ecx, MOD_ALT
wl_dispatch_one.km_store:
    str w3, [x19, #52]    // mov [rbx + WL_MODS], ecx
    b wl_dispatch_one.handled

wl_dispatch_one.bad_msg:
// Malformed packet length -> flush buffer
    str wzr, [x19, #72]    // mov dword [rbx + WL_RX_OFF], 0
    str wzr, [x19, #76]    // mov dword [rbx + WL_RX_LEN], 0
wl_dispatch_one.need_more:
    mov w8, #-1
    b wl_dispatch_one.ret
wl_dispatch_one.handled:
    mov w8, #0
wl_dispatch_one.ret:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// wl_is_available(rdi=envp) -> eax = 1 if $WAYLAND_DISPLAY & $XDG_RUNTIME_DIR set
//                              and socket exists, else 0
// ============================================================================
wl_is_available:
    sub x28, x28, #264    // [rsp+0..111]=path_buf, [rsp+112..255]=statbuf(144)

    mov x1, x28
    mov w2, #1    // require both WAYLAND_DISPLAY and XDG_RUNTIME_DIR
    call wl_build_sock_path
    cbz x8, wl_is_available.no

    mov x0, x28
    add x1, x28, #112
    call sys_stat
    cmp x8, #0
    b.mi wl_is_available.no

    mov w8, #1
    add x28, x28, #264
    return
wl_is_available.no:
    mov w8, #0
    add x28, x28, #264
    return

// ============================================================================
// wl_connect(rdi=wl_state_ptr, esi=width, edx=height, rcx=envp) -> rax = 0 ok, -1 err
// Connects to Wayland compositor, binds globals, creates xdg_toplevel window,
// and sets up zero-copy wl_shm memfd buffer.
// ============================================================================
wl_connect:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #200
// [rbp -  48] = envp
// [rbp - 160] = sockaddr_un (112 bytes: rbp-160..rbp-49)
// [rbp - 224] = wire scratch (64 bytes: rbp-224..rbp-161)
// [rbp - 232] = pollfd (8 bytes: rbp-232..rbp-225)

    mov x19, x0    // wl_state_ptr
    mov w21, w1    // width
    mov w22, w2    // height
    str x3, [x20, #-48]    // envp

// Zero WlState (96 bytes)
    mov x0, x19
    mov w1, #96    // mov esi, WL_SIZE
    call mem_zero
    mov w14, #-1    // mov dword [rbx + WL_FD], -1
    str w14, [x19]
    mov w14, #-1    // mov dword [rbx + WL_MEMFD], -1
    str w14, [x19, #12]

    cmp w21, #0
    b.gt wl_connect.w_ok
    mov w21, #1280    // mov r12d, ASSEMBLIUM_DEFAULT_W
wl_connect.w_ok:
    cmp w22, #0
    b.gt wl_connect.h_ok
    mov w22, #800    // mov r13d, ASSEMBLIUM_DEFAULT_H
wl_connect.h_ok:
    str w21, [x19, #4]    // mov [rbx + WL_WIDTH], r12d
    str w22, [x19, #8]    // mov [rbx + WL_HEIGHT], r13d

// 1. Build socket path into sockaddr_un.sun_path
    sub x0, x20, #160
    mov w1, #112
    call mem_zero
    mov w14, #1    // mov word [rbp - 160], AF_UNIX
    strh w14, [x20, #-160]

    ldr x0, [x20, #-48]    // envp
    sub x1, x20, #158    // sun_path
    mov w2, #0    // allow fallback "wayland-0"
    call wl_build_sock_path
    cbz x8, wl_connect.fail
    mov x23, x8    // path_len

// 2. Connect AF_UNIX SOCK_STREAM socket
    mov w0, #1    // mov edi, AF_UNIX
    mov w1, #1    // mov esi, SOCK_STREAM
    mov w2, #0
    call sys_socket
    cmp x8, #0
    b.mi wl_connect.fail
    str w8, [x19]    // mov [rbx + WL_FD], eax

    mov w0, w8
    sub x1, x20, #160
    add w2, w23, #3    // 2 (family) + path_len + 1 (NUL)
    call sys_connect
    cmp x8, #0
    b.mi wl_connect.fail

// 3. Allocate 4KB receive buffer
    mov w0, #4096    // mov edi, WL_RX_CAP
    call mem_alloc_pages
    cbz x8, wl_connect.fail
    str x8, [x19, #64]    // mov [rbx + WL_RX_BUF], rax

// 4. Send wl_display.get_registry(2) + wl_display.sync(10)
    sub x23, x20, #224
// get_registry (id=1, op=1, size=12, new_id=2)
    mov w14, #1    // mov dword [r14 + 0], WL_ID_DISPLAY
    str w14, [x23]
    movz w14, #0x1
    movk w14, #0xc, lsl #16
    str w14, [x23, #4]
    mov w14, #2    // mov dword [r14 + 8], WL_ID_REGISTRY
    str w14, [x23, #8]
// sync (id=1, op=0, size=12, new_id=10)
    mov w14, #1    // mov dword [r14 + 12], WL_ID_DISPLAY
    str w14, [x23, #12]
    mov w14, #0xc0000
    str w14, [x23, #16]
    mov w14, #10    // mov dword [r14 + 20], WL_ID_SYNC_CB
    str w14, [x23, #20]

    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x23
    mov w2, #24
    mov w3, #-1
    call wl_send_raw
    cmp x8, #0
    b.mi wl_connect.fail

// 5. Roundtrip: process registry globals until wl_callback(10).done
wl_connect.sync_loop:
    // cmp dword [rbx + WL_SYNC_DONE], 0
    ldr w14, [x19, #36]
    cbnz w14, wl_connect.sync_done
    mov x0, x19
    mov w1, #0
    call wl_dispatch_one
    cmp w8, #0
    b.pl wl_connect.sync_loop

// Poll for more bytes from compositor (2000ms timeout)
    ldr w8, [x19]    // mov eax, [rbx + WL_FD]
    str w8, [x20, #-232]
    mov w14, #1
    strh w14, [x20, #-228]
    strh wzr, [x20, #-226]
    sub x0, x20, #232
    mov w1, #1
    mov w2, #2000
    call sys_poll
    cmn x8, #4
    b.eq wl_connect.sync_loop
    cmp x8, #0
    b.le wl_connect.fail

    mov x0, x19
    call wl_recv_more
    cmp x8, #0
    b.le wl_connect.fail
    b wl_connect.sync_loop

wl_connect.sync_done:
// Require at least wl_compositor and wl_shm
    ldr w8, [x19, #32]    // mov eax, [rbx + WL_GLOBALS_MASK]
    and w8, w8, #0x3    // and eax, (WLG_COMPOSITOR | WLG_SHM)
    cmp w8, #3    // cmp eax, (WLG_COMPOSITOR | WLG_SHM)
    b.ne wl_connect.fail

// 6. wl_compositor(3).create_surface(id=7) [op 0]
    mov w14, #3    // mov dword [r14 + 0], WL_ID_COMPOSITOR
    str w14, [x23]
    mov w14, #0xc0000
    str w14, [x23, #4]
    mov w14, #7    // mov dword [r14 + 8], WL_ID_SURFACE
    str w14, [x23, #8]
    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x23
    mov w2, #12
    mov w3, #-1
    call wl_send_raw
    cmp x8, #0
    b.mi wl_connect.fail

// 7. If xdg_wm_base bound, create xdg_surface(8) + xdg_toplevel(9) + title + initial commit
    ldr w14, [x19, #32]    // test dword [rbx + WL_GLOBALS_MASK], WLG_XDG_WM_BASE
    tst w14, #0x4
    b.eq wl_connect.setup_shm

// xdg_wm_base(5).get_xdg_surface(id=8, surface=7) [op 2]
    mov w14, #5    // mov dword [r14 + 0], WL_ID_XDG_WM_BASE
    str w14, [x23]
    movz w14, #0x2
    movk w14, #0x10, lsl #16
    str w14, [x23, #4]
    mov w14, #8    // mov dword [r14 + 8], WL_ID_XDG_SURFACE
    str w14, [x23, #8]
    mov w14, #7    // mov dword [r14 + 12], WL_ID_SURFACE
    str w14, [x23, #12]
// xdg_surface(8).get_toplevel(id=9) [op 1]
    mov w14, #8    // mov dword [r14 + 16], WL_ID_XDG_SURFACE
    str w14, [x23, #16]
    movz w14, #0x1
    movk w14, #0xc, lsl #16
    str w14, [x23, #20]
    mov w14, #9    // mov dword [r14 + 24], WL_ID_XDG_TOPLEVEL
    str w14, [x23, #24]

    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x23
    mov w2, #28
    mov w3, #-1
    call wl_send_raw
    cmp x8, #0
    b.mi wl_connect.fail

// Set default window title
    mov x0, x19
    adrp x1, wl_default_title
    add x1, x1, :lo12:wl_default_title
    mov w2, #10
    call wl_set_title

// Initial empty commit on wl_surface(7) so compositor sends xdg_surface.configure
    mov w14, #7    // mov dword [r14 + 0], WL_ID_SURFACE
    str w14, [x23]
    movz w14, #0x6    // op 6 = commit
    movk w14, #0x8, lsl #16
    str w14, [x23, #4]
    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x23
    mov w2, #8
    mov w3, #-1
    call wl_send_raw
    cmp x8, #0
    b.mi wl_connect.fail

wl_connect.setup_shm:
// 8. Zero-copy wl_shm: memfd + MAP_SHARED + wl_shm.create_pool(SCM_RIGHTS) + create_buffer
    mov w8, w21
    mul w8, w22, w8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #24]    // mov [rbx + WL_SHM_SIZE], rax
    mov x24, x8    // shm_size

    adrp x0, wl_memfd_name
    add x0, x0, :lo12:wl_memfd_name
    mov x1, x24
    call ipc_create_memfd
    cmp x8, #0
    b.mi wl_connect.fail
    str w8, [x19, #12]    // mov [rbx + WL_MEMFD], eax

    mov w0, #0
    mov x1, x24
    mov w2, #3    // mov edx, PROT_RW
    mov w3, #1    // mov ecx, MAP_SHARED
    ldr w4, [x19, #12]    // mov r8d, [rbx + WL_MEMFD]
    mov w5, #0
    call sys_mmap
    cmn x8, #4096
    b.hs wl_connect.fail
    str x8, [x19, #16]    // mov [rbx + WL_SHM_PTR], rax

// wl_shm(4).create_pool(id=11, fd=memfd, size=shm_size) [op 0]
    mov w14, #4    // mov dword [r14 + 0], WL_ID_SHM
    str w14, [x23]
    mov w14, #0x100000
    str w14, [x23, #4]
    mov w14, #11    // mov dword [r14 + 8], WL_ID_SHM_POOL
    str w14, [x23, #8]
    str w24, [x23, #12]
    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x23
    mov w2, #16
    ldr w3, [x19, #12]    // mov ecx, [rbx + WL_MEMFD]  ; SCM_RIGHTS fd
    call wl_send_raw
    cmp x8, #0
    b.mi wl_connect.fail

// wl_shm_pool(11).create_buffer(id=12, offset=0, w, h, stride=w*4, format=0 ARGB8888) [op 0]
    mov w14, #11    // mov dword [r14 + 0], WL_ID_SHM_POOL
    str w14, [x23]
    mov w14, #0x200000
    str w14, [x23, #4]
    mov w14, #12    // mov dword [r14 + 8], WL_ID_BUFFER
    str w14, [x23, #8]
    str wzr, [x23, #12]    // offset
    str w21, [x23, #16]    // width
    str w22, [x23, #20]    // height
    mov w8, w21
    lsl w8, w8, #2
    str w8, [x23, #24]    // stride
    str wzr, [x23, #28]    // WL_SHM_FORMAT_ARGB8888
    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x23
    mov w2, #32
    mov w3, #-1
    call wl_send_raw
    cmp x8, #0
    b.mi wl_connect.fail

    mov w14, #1    // mov dword [rbx + WL_FLAGS], 1  ; emit initial EV_EXPOSE
    str w14, [x19, #80]
    mov w8, #0
    b wl_connect.ret

wl_connect.fail:
    mov x0, x19
    call wl_close
    mov x8, #-1
wl_connect.ret:
    add x28, x28, #200
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// wl_set_title(rdi=wl_state_ptr, rsi=title_ptr, rdx=title_len)
// Sends xdg_toplevel(9).set_title(string) [opcode 2].
// ============================================================================
wl_set_title:
    cbz x0, wl_set_title.ret_now
    ldr w14, [x0]    // cmp dword [rdi + WL_FD], 0
    cmp w14, #0
    b.lt wl_set_title.ret_now
    ldr w14, [x0, #32]    // test dword [rdi + WL_GLOBALS_MASK], WLG_XDG_WM_BASE
    tst w14, #0x4
    b.eq wl_set_title.ret_now
    cbz x1, wl_set_title.ret_now

    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #288    // 12-byte hdr + up to 240-byte title + NUL + pad

    mov x19, x0
    mov x21, x1
    mov x22, x2
    cmp x22, #240
    b.ls wl_set_title.len_ok
    mov w22, #240
wl_set_title.len_ok:
    mov x0, x28
    mov w1, #272
    call mem_zero

    add x8, x22, #1    // str_len including NUL
    add x3, x8, #3
    and x3, x3, #0xfffffffffffffffc    // padded str len
    add x3, x3, #12    // total message size

    mov w14, #9    // mov dword [rsp + 0], WL_ID_XDG_TOPLEVEL
    str w14, [x28]
    mov w2, w3
    lsl w2, w2, #16
    orr w2, w2, #0x2    // op 2 = set_title
    str w2, [x28, #4]
    str w8, [x28, #8]    // len_with_nul

    str x3, [x28, #-8]!
    add x0, x28, #20    // rsp + 12
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr x2, [x28], #8    // total bytes

    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x28
    mov w3, #-1
    call wl_send_raw

    add x28, x28, #288
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
wl_set_title.ret_now:
    return

// ============================================================================
// wl_present(rdi=wl_state_ptr, rsi=fb_ptr) -> rax = 0 ok, -1 err
// Copies/presents framebuffer pixels via wl_shm buffer + attach + damage + commit.
// ============================================================================
wl_present:
    cbz x0, wl_present.err_early
    cbz x1, wl_present.err_early
    ldr w14, [x0]    // cmp dword [rdi + WL_FD], 0
    cmp w14, #0
    b.lt wl_present.err_early
    // cmp qword [rdi + WL_SHM_PTR], 0
    ldr x14, [x0, #16]
    cbz x14, wl_present.err_early
    // cmp qword [rsi + FB_PIXELS], 0
    ldr x14, [x1]
    cbz x14, wl_present.err_early

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64    // 52-byte wire batch (attach 20 + damage 24 + commit 8)

    mov x19, x0    // wl
    mov x21, x1    // fb_ptr

    ldr x1, [x21]    // mov rsi, [r12 + FB_PIXELS]
    ldr x0, [x19, #16]    // mov rdi, [rbx + WL_SHM_PTR]
    cmp x0, x1
    b.eq wl_present.send_commit    // already zero-copy shared buffer

// Row-clipped copy from fb to wl_shm buffer
    ldr w22, [x21, #16]    // mov r13d, [r12 + FB_WIDTH]
    ldr w15, [x19, #4]    // cmp r13d, [rbx + WL_WIDTH]
    cmp w22, w15
    b.le wl_present.cw_ok
    ldr w22, [x19, #4]    // mov r13d, [rbx + WL_WIDTH]
wl_present.cw_ok:
    ldr w23, [x21, #20]    // mov r14d, [r12 + FB_HEIGHT]
    ldr w15, [x19, #8]    // cmp r14d, [rbx + WL_HEIGHT]
    cmp w23, w15
    b.le wl_present.ch_ok
    ldr w23, [x19, #8]    // mov r14d, [rbx + WL_HEIGHT]
wl_present.ch_ok:
    cmp w22, #0
    b.le wl_present.send_commit
    cmp w23, #0
    b.le wl_present.send_commit

// Fast path if widths match
    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    ldr w15, [x19, #4]    // cmp eax, [rbx + WL_WIDTH]
    cmp w8, w15
    b.ne wl_present.row_copy
    mov w8, w22
    mul w8, w23, w8
    lsl x8, x8, #2
    ldr x15, [x19, #24]    // cmp rax, [rbx + WL_SHM_SIZE]
    cmp x8, x15
    b.ls wl_present.fast_sz_ok
    ldr x8, [x19, #24]    // mov rax, [rbx + WL_SHM_SIZE]
wl_present.fast_sz_ok:
    mov x2, x8
    call mem_copy
    b wl_present.send_commit

wl_present.row_copy:
    ldr w4, [x21, #24]    // mov r8d, [r12 + FB_STRIDE]  ; src stride
    ldr w5, [x19, #4]    // mov r9d, [rbx + WL_WIDTH]
    lsl w5, w5, #2    // dst stride
    mov w24, w22
    lsl w24, w24, #2    // copy bytes per row
wl_present.rc_loop:
    stp x1, x0, [x28, #-16]!
    stp x5, x4, [x28, #-16]!
    mov x2, x24
    call mem_copy
    ldp x5, x4, [x28], #16
    ldp x1, x0, [x28], #16
    add x0, x0, x5
    add x1, x1, x4
    subs w23, w23, #1
    b.ne wl_present.rc_loop

wl_present.send_commit:
// Batch: wl_surface(7).attach(12, 0, 0) [20B] + damage(0, 0, w, h) [24B] + commit() [8B] = 52B
// attach (op 1)
    mov w14, #7    // mov dword [rsp + 0], WL_ID_SURFACE
    str w14, [x28]
    movz w14, #0x1
    movk w14, #0x14, lsl #16
    str w14, [x28, #4]
    mov w14, #12    // mov dword [rsp + 8], WL_ID_BUFFER
    str w14, [x28, #8]
    str wzr, [x28, #12]
    str wzr, [x28, #16]
// damage (op 2)
    mov w14, #7    // mov dword [rsp + 20], WL_ID_SURFACE
    str w14, [x28, #20]
    movz w14, #0x2
    movk w14, #0x18, lsl #16
    str w14, [x28, #24]
    str wzr, [x28, #28]
    str wzr, [x28, #32]
    ldr w8, [x19, #4]    // mov eax, [rbx + WL_WIDTH]
    str w8, [x28, #36]
    ldr w8, [x19, #8]    // mov eax, [rbx + WL_HEIGHT]
    str w8, [x28, #40]
// commit (op 6)
    mov w14, #7    // mov dword [rsp + 44], WL_ID_SURFACE
    str w14, [x28, #44]
    movz w14, #0x6
    movk w14, #0x8, lsl #16
    str w14, [x28, #48]

    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    mov x1, x28
    mov w2, #52
    mov w3, #-1
    call wl_send_raw
    cmp x8, #0
    b.mi wl_present.fail

    mov w8, #0
    b wl_present.done
wl_present.fail:
    mov x8, #-1
wl_present.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
wl_present.err_early:
    mov x8, #-1
    return

// ============================================================================
// wl_poll_event(rdi=wl_state_ptr, esi=extra_fd, edx=timeout_ms, rcx=ev_out) -> rax
// Same contract as x11_poll_event:
//   1 = Wayland event written to ev_out
//   2 = extra_fd readable
//   0 = timeout
//  -1 = error / disconnect
// ============================================================================
wl_poll_event:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #24    // [rsp+0..15]=pollfd[2]

    mov x19, x0    // wl
    mov w21, w1    // extra_fd
    mov w22, w2    // timeout_ms
    mov x23, x3    // ev_out

    cbz x19, wl_poll_event.err
    ldr w14, [x19]    // cmp dword [rbx + WL_FD], 0
    cmp w14, #0
    b.lt wl_poll_event.err

// Emit one initial EV_EXPOSE right after connect
    ldr w14, [x19, #80]    // test dword [rbx + WL_FLAGS], 1
    tst w14, #0x1
    b.eq wl_poll_event.drain_buffered
    ldr w14, [x19, #80]    // and dword [rbx + WL_FLAGS], ~1
    and w14, w14, #0xfffffffe
    str w14, [x19, #80]
    cbz x23, wl_poll_event.drain_buffered
    mov x0, x23
    mov w1, #32    // mov esi, EV_SIZE
    call mem_zero
    mov w14, #1    // mov dword [r14 + EV_TYPE], EV_EXPOSE
    str w14, [x23]
    mov w8, #1
    b wl_poll_event.done

wl_poll_event.drain_buffered:
    mov x0, x19
    mov x1, x23
    call wl_dispatch_one
    cmp w8, #1
    b.eq wl_poll_event.done    // UI event ready
    cbz w8, wl_poll_event.drain_buffered    // protocol event handled; check next buffered msg

wl_poll_event.poll_again:
    ldr w8, [x19]    // mov eax, [rbx + WL_FD]
    str w8, [x28]
    mov w14, #1
    strh w14, [x28, #4]
    strh wzr, [x28, #6]
    mov w1, #1
    cmp w21, #0
    b.mi wl_poll_event.do_poll
    str w21, [x28, #8]
    mov w14, #1
    strh w14, [x28, #12]
    strh wzr, [x28, #14]
    mov w1, #2
wl_poll_event.do_poll:
    mov x0, x28
    mov w2, w22
    call sys_poll
    cmn x8, #4
    b.eq wl_poll_event.poll_again
    cmp x8, #0
    b.mi wl_poll_event.err
    b.eq wl_poll_event.timeout

// Check Wayland socket revents
    ldrh w8, [x28, #6]
    tst w8, #0x1
    b.ne wl_poll_event.read_wl
    tst w8, #0x18
    b.ne wl_poll_event.err

// Check extra_fd revents
    cmp w21, #0
    b.mi wl_poll_event.timeout
    ldrh w8, [x28, #14]
    mov w13, #25
    tst w8, w13
    b.ne wl_poll_event.extra_ready
    b wl_poll_event.timeout

wl_poll_event.read_wl:
    mov x0, x19
    call wl_recv_more
    cmp x8, #0
    b.le wl_poll_event.err
    mov w22, #0    // subsequent poll is non-blocking
    b wl_poll_event.drain_buffered

wl_poll_event.extra_ready:
    mov w8, #2
    b wl_poll_event.done
wl_poll_event.timeout:
    mov w8, #0
    b wl_poll_event.done
wl_poll_event.err:
    mov x8, #-1
wl_poll_event.done:
    add x28, x28, #24
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// wl_close(rdi=wl_state_ptr)
// Destroys Wayland buffer/pool/surface, closes socket & memfd, unmaps SHM & rx buf.
// ============================================================================
wl_close:
    cbz x0, wl_close.ret_now
    str x19, [x28, #-8]!
    sub x28, x28, #32

    mov x19, x0
    ldr w8, [x19]    // mov eax, [rbx + WL_FD]
    cmp w8, #0
    b.mi wl_close.close_shm

// Best-effort destroy buffer(12), pool(11), surface(7)
    mov w14, #12    // mov dword [rsp + 0], WL_ID_BUFFER
    str w14, [x28]
    mov w14, #0x80000    // wl_buffer.destroy
    str w14, [x28, #4]
    mov w14, #11    // mov dword [rsp + 8], WL_ID_SHM_POOL
    str w14, [x28, #8]
    movz w14, #0x1    // wl_shm_pool.destroy
    movk w14, #0x8, lsl #16
    str w14, [x28, #12]
    mov w14, #7    // mov dword [rsp + 16], WL_ID_SURFACE
    str w14, [x28, #16]
    mov w14, #0x80000    // wl_surface.destroy
    str w14, [x28, #20]
    mov w0, w8
    mov x1, x28
    mov w2, #24
    mov w3, #-1
    call wl_send_raw

    ldr w0, [x19]    // mov edi, [rbx + WL_FD]
    call sys_close
    mov w14, #-1    // mov dword [rbx + WL_FD], -1
    str w14, [x19]

wl_close.close_shm:
    ldr x0, [x19, #16]    // mov rdi, [rbx + WL_SHM_PTR]
    cbz x0, wl_close.close_memfd
    ldr x1, [x19, #24]    // mov rsi, [rbx + WL_SHM_SIZE]
    call sys_munmap
    str xzr, [x19, #16]    // mov qword [rbx + WL_SHM_PTR], 0
    str xzr, [x19, #24]    // mov qword [rbx + WL_SHM_SIZE], 0

wl_close.close_memfd:
    ldr w0, [x19, #12]    // mov edi, [rbx + WL_MEMFD]
    cmp w0, #0
    b.mi wl_close.free_rx
    call sys_close
    mov w14, #-1    // mov dword [rbx + WL_MEMFD], -1
    str w14, [x19, #12]

wl_close.free_rx:
    ldr x0, [x19, #64]    // mov rdi, [rbx + WL_RX_BUF]
    cbz x0, wl_close.done
    mov w1, #4096    // mov rsi, WL_RX_CAP
    call mem_free_pages
    str xzr, [x19, #64]    // mov qword [rbx + WL_RX_BUF], 0
    str wzr, [x19, #72]    // mov dword [rbx + WL_RX_OFF], 0
    str wzr, [x19, #76]    // mov dword [rbx + WL_RX_LEN], 0

wl_close.done:
    add x28, x28, #32
    ldr x19, [x28], #8
wl_close.ret_now:
    return
