// Translated from src/sys/ipc.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/sys/ipc.asm - Binary SOCK_SEQPACKET IPC, SCM_RIGHTS FD Passing & memfd Zero-Copy SHM
// 100% Pure x86-64 NASM Assembly. Zero C, zero libc, zero external libraries.
//
// Message wire format (16-byte header + payload bytes):
//   uint32_t type
//   uint32_t len
//   uint32_t seq
//   uint32_t flags   (bit 0 = SCM_RIGHTS fd attached)
//
// Exports:
//   ipc_create_pair(rdi=fds_out_2dwords) -> rax=0 ok, <0 err
//   ipc_create_memfd(rdi=name_cstr, rsi=size_bytes) -> rax=fd or <0
//   ipc_send_msg(edi=fd, esi=msg_type, rdx=payload_ptr, ecx=payload_len, r8d=pass_fd_or_neg1) -> rax=0 ok, <0 err
//   ipc_recv_msg(edi=fd, rsi=type_out, rdx=buf_ptr, ecx=buf_cap, r8=recv_fd_out_or_null, r9d=timeout_ms) -> rax=payload_len or <0

.section .bss, "aw", %nobits
.balign 4
.balign 4
g_ipc_seq:
    .skip 4

.section .text, "ax", %progbits
.balign 16

.global ipc_create_pair
.global ipc_create_memfd
.global ipc_send_msg
.global ipc_recv_msg

// ============================================================================
// ipc_create_pair(rdi=fds_out_2dwords) -> rax = 0 ok, <0 err
// Creates a connected AF_UNIX SOCK_SEQPACKET socket pair.
// ============================================================================
ipc_create_pair:
    mov x3, x0    // sv[2]
    mov w0, #1    // mov edi, AF_UNIX
    mov w1, #5    // mov esi, SOCK_SEQPACKET
    mov w2, #0
    b sys_socketpair

// ============================================================================
// ipc_create_memfd(rdi=name_cstr, rsi=size_bytes) -> rax = fd or <0
// Creates an anonymous memfd and sizes it with ftruncate for zero-copy SHM.
// ============================================================================
ipc_create_memfd:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    mov x21, x1    // size_bytes

    mov w1, #0    // flags = 0
    call sys_memfd_create
    cmp x8, #0
    b.mi ipc_create_memfd.fail
    mov x19, x8    // fd

    mov x0, x19
    mov x1, x21
    call sys_ftruncate
    cmp x8, #0
    b.mi ipc_create_memfd.fail_close

    mov x8, x19
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

ipc_create_memfd.fail_close:
    str x8, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x19
    call sys_close
    add x28, x28, #8
    ldr x8, [x28], #8
ipc_create_memfd.fail:
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// ipc_send_msg(edi=fd, esi=msg_type, rdx=payload_ptr, ecx=payload_len, r8d=pass_fd_or_neg1)
//   -> rax = 0 ok, <0 err
// Sends 16-byte binary header + optional payload via 2-element iovec sendmsg,
// attaching an SCM_RIGHTS control message whenever pass_fd_or_neg1 >= 0.
// ============================================================================
// Stack layout (16-byte aligned before calls; push rbx = 1 push -> sub rsp, 144):
//   [rsp +   0.. 15] = ipc_hdr (16 bytes)
//   [rsp +  16.. 47] = iovec[2] (32 bytes)
//   [rsp +  48..103] = msghdr (56 bytes)
//   [rsp + 104..127] = cmsghdr + int fd + pad (24 bytes)
ipc_send_msg:
    str x19, [x28, #-8]!
    sub x28, x28, #144

    mov w19, w0    // fd

// Normalize payload_len to 0 if payload_ptr is NULL
    cbnz x2, ipc_send_msg.have_ptr
    mov w3, #0
ipc_send_msg.have_ptr:

// Populate 16-byte IPC header
    str w1, [x28]    // type
    str w3, [x28, #4]    // len
    mov w8, #1
    adrp x16, g_ipc_seq
    add x16, x16, :lo12:g_ipc_seq
.Lt1:
    ldaxr w14, [x16]
    add w15, w14, w8
    stlxr w13, w15, [x16]
    cbnz w13, .Lt1
    dmb ish
    mov w8, w14
    add w8, w8, #1
    str w8, [x28, #8]    // seq
    mov w8, #0
    cmp w4, #0
    b.mi ipc_send_msg.no_fd_flag
    mov w8, #1    // mov eax, IPC_FLAG_HAS_FD
ipc_send_msg.no_fd_flag:
    str w8, [x28, #12]    // flags

// Populate iovec[0] = header, iovec[1] = payload
    mov x8, x28
    str x8, [x28, #16]    // iov[0].iov_base
    mov x14, #16    // mov qword [rsp + 24], IPC_HDR_SIZE
    str x14, [x28, #24]
    str x2, [x28, #32]    // iov[1].iov_base
    mov w8, w3
    str x8, [x28, #40]    // iov[1].iov_len (zero-extended)

// Zero msghdr (56 bytes at rsp+48..103)
    mov w8, #0
    str x8, [x28, #48]    // msg_name
    str x8, [x28, #56]    // msg_namelen + pad
    add x5, x28, #16
    str x5, [x28, #64]    // msg_iov
    mov w5, #1
    cbz w3, ipc_send_msg.iov_one
    mov w5, #2
ipc_send_msg.iov_one:
    str x5, [x28, #72]    // msg_iovlen
    str x8, [x28, #80]    // msg_control
    str x8, [x28, #88]    // msg_controllen
    str x8, [x28, #96]    // msg_flags + pad

// Optional SCM_RIGHTS control message when r8d >= 0
    cmp w4, #0
    b.mi ipc_send_msg.do_send
    mov x14, #20    // mov qword [rsp + 104], CMSG_LEN_FD  ; cmsg_len = 20
    str x14, [x28, #104]
    mov w14, #1    // mov dword [rsp + 112], SOL_SOCKET  ; cmsg_level = 1
    str w14, [x28, #112]
    mov w14, #1    // mov dword [rsp + 116], SCM_RIGHTS  ; cmsg_type = 1
    str w14, [x28, #116]
    str w4, [x28, #120]    // passed fd
    str wzr, [x28, #124]    // alignment pad
    add x5, x28, #104
    str x5, [x28, #80]    // msg_control
    mov x14, #24    // mov qword [rsp + 88], CMSG_SPACE_FD  ; msg_controllen = 24
    str x14, [x28, #88]

ipc_send_msg.do_send:
    mov w0, w19
    add x1, x28, #48
    mov w2, #16384    // mov edx, MSG_NOSIGNAL
    call sys_sendmsg
    cmn x8, #4
    b.eq ipc_send_msg.do_send
    cmp x8, #0
    b.mi ipc_send_msg.ret
    mov w8, #0
ipc_send_msg.ret:
    add x28, x28, #144
    ldr x19, [x28], #8
    return

// ============================================================================
// ipc_recv_msg(edi=fd, rsi=type_out, rdx=buf_ptr, ecx=buf_cap, r8=recv_fd_out_or_null, r9d=timeout_ms)
//   -> rax = payload_len (>=0) or <0 on error / EOF / timeout
// Optionally polls fd for timeout_ms (>=0), receives via recvmsg, extracts
// header type, payload bytes, and optional SCM_RIGHTS fd.
// ============================================================================
// Stack layout (5 pushes -> sub rsp, 160 keeps rsp 16-byte aligned):
//   [rsp +   0.. 15] = ipc_hdr (16 bytes)
//   [rsp +  16.. 47] = iovec[2] (32 bytes)
//   [rsp +  48..103] = msghdr (56 bytes)
//   [rsp + 104..135] = cmsg buffer (32 bytes)
//   [rsp + 136..143] = pollfd (8 bytes)
//   [rsp + 144..147] = timeout_ms (4 bytes)
ipc_recv_msg:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #160

    mov w19, w0    // fd
    mov x21, x1    // type_out
    mov x22, x2    // buf_ptr
    mov w23, w3    // buf_cap
    mov x24, x4    // recv_fd_out
    str w5, [x28, #144]    // timeout_ms

// Default received fd to -1 if caller provided output pointer
    cbz x24, ipc_recv_msg.chk_poll
    mov w14, #-1
    str w14, [x24]

ipc_recv_msg.chk_poll:
    ldr w14, [x28, #144]
    cmp w14, #0
    b.lt ipc_recv_msg.do_recv
    str w19, [x28, #136]    // pollfd.fd
    mov w14, #1
    strh w14, [x28, #140]
    strh wzr, [x28, #142]
ipc_recv_msg.poll_retry:
    add x0, x28, #136
    mov w1, #1
    ldr w2, [x28, #144]
    call sys_poll
    cmn x8, #4
    b.eq ipc_recv_msg.poll_retry
    cmp x8, #0
    b.mi ipc_recv_msg.ret
    b.eq ipc_recv_msg.timeout

ipc_recv_msg.do_recv:
// Normalize buf_cap to 0 if buf_ptr is NULL
    cbnz x22, ipc_recv_msg.have_buf
    mov w23, #0
ipc_recv_msg.have_buf:

// Zero header and cmsg buffer
    mov w8, #0
    str x8, [x28]
    str x8, [x28, #8]
    str x8, [x28, #104]
    str x8, [x28, #112]
    str x8, [x28, #120]
    str x8, [x28, #128]

// Populate iovec[0] = hdr, iovec[1] = buf
    mov x8, x28
    str x8, [x28, #16]
    mov x14, #16    // mov qword [rsp + 24], IPC_HDR_SIZE
    str x14, [x28, #24]
    str x22, [x28, #32]
    mov w8, w23
    str x8, [x28, #40]

// Populate msghdr
    mov w8, #0
    str x8, [x28, #48]    // msg_name
    str x8, [x28, #56]    // msg_namelen
    add x3, x28, #16
    str x3, [x28, #64]    // msg_iov
    mov w3, #1
    cbz w23, ipc_recv_msg.rx_iov_one
    mov w3, #2
ipc_recv_msg.rx_iov_one:
    str x3, [x28, #72]    // msg_iovlen
    add x3, x28, #104
    str x3, [x28, #80]    // msg_control
    mov x14, #24    // mov qword [rsp + 88], CMSG_SPACE_FD
    str x14, [x28, #88]
    str x8, [x28, #96]    // msg_flags

ipc_recv_msg.recv_retry:
    mov w0, w19
    add x1, x28, #48
    mov w2, #0
    call sys_recvmsg
    cmn x8, #4
    b.eq ipc_recv_msg.recv_retry
    cmp x8, #0
    b.mi ipc_recv_msg.ret
    cmp x8, #16    // cmp rax, IPC_HDR_SIZE
    b.lo ipc_recv_msg.eof_err

// Save received payload length = rax - IPC_HDR_SIZE
    sub x8, x8, #16    // sub rax, IPC_HDR_SIZE
    ldr w3, [x28, #4]    // hdr.len
    cmp x8, x3
    b.ls ipc_recv_msg.len_ok
    mov x8, x3
ipc_recv_msg.len_ok:
    mov x19, x8    // rbx = payload_len

// Store msg_type if requested
    cbz x21, ipc_recv_msg.chk_cmsg
    ldr w8, [x28]
    str w8, [x21]

ipc_recv_msg.chk_cmsg:
// Check for SCM_RIGHTS fd in ancillary data
    ldr x3, [x28, #88]    // msg_controllen
    cmp x3, #20    // cmp rcx, CMSG_LEN_FD
    b.lo ipc_recv_msg.done_ok
    ldr x14, [x28, #104]    // cmp qword [rsp + 104], CMSG_LEN_FD
    cmp x14, #20
    b.lo ipc_recv_msg.done_ok
    ldr w14, [x28, #112]    // cmp dword [rsp + 112], SOL_SOCKET
    cmp w14, #1
    b.ne ipc_recv_msg.done_ok
    ldr w14, [x28, #116]    // cmp dword [rsp + 116], SCM_RIGHTS
    cmp w14, #1
    b.ne ipc_recv_msg.done_ok

    ldr w8, [x28, #120]    // received fd
    cbz x24, ipc_recv_msg.close_unwanted_fd
    str w8, [x24]
    b ipc_recv_msg.done_ok

ipc_recv_msg.close_unwanted_fd:
    cmp w8, #0
    b.mi ipc_recv_msg.done_ok
    mov w0, w8
    call sys_close

ipc_recv_msg.done_ok:
    mov x8, x19
    b ipc_recv_msg.ret

ipc_recv_msg.timeout:
    mov x8, #-11
    b ipc_recv_msg.ret

ipc_recv_msg.eof_err:
    mov x8, #-1

ipc_recv_msg.ret:
    add x28, x28, #160
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
