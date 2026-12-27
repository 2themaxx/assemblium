; src/sys/ipc.asm - Binary SOCK_SEQPACKET IPC, SCM_RIGHTS FD Passing & memfd Zero-Copy SHM
; 100% Pure x86-64 NASM Assembly. Zero C, zero libc, zero external libraries.
;
; Message wire format (16-byte header + payload bytes):
;   uint32_t type
;   uint32_t len
;   uint32_t seq
;   uint32_t flags   (bit 0 = SCM_RIGHTS fd attached)
;
; Exports:
;   ipc_create_pair(rdi=fds_out_2dwords) -> rax=0 ok, <0 err
;   ipc_create_memfd(rdi=name_cstr, rsi=size_bytes) -> rax=fd or <0
;   ipc_send_msg(edi=fd, esi=msg_type, rdx=payload_ptr, ecx=payload_len, r8d=pass_fd_or_neg1) -> rax=0 ok, <0 err
;   ipc_recv_msg(edi=fd, rsi=type_out, rdx=buf_ptr, ecx=buf_cap, r8=recv_fd_out_or_null, r9d=timeout_ms) -> rax=payload_len or <0

%include "syscall.inc"

extern sys_socketpair, sys_memfd_create, sys_ftruncate, sys_sendmsg, sys_recvmsg
extern sys_poll, sys_close

%define IPC_HDR_SIZE        16
%define IPC_FLAG_HAS_FD     1
%define MSG_NOSIGNAL        0x4000
%define CMSG_LEN_FD         20
%define CMSG_SPACE_FD       24

section .bss
align 4
g_ipc_seq:      resd 1

section .text

global ipc_create_pair, ipc_create_memfd, ipc_send_msg, ipc_recv_msg

; ============================================================================
; ipc_create_pair(rdi=fds_out_2dwords) -> rax = 0 ok, <0 err
; Creates a connected AF_UNIX SOCK_SEQPACKET socket pair.
; ============================================================================
ipc_create_pair:
    mov rcx, rdi                ; sv[2]
    mov edi, AF_UNIX
    mov esi, SOCK_SEQPACKET
    xor edx, edx
    jmp sys_socketpair

; ============================================================================
; ipc_create_memfd(rdi=name_cstr, rsi=size_bytes) -> rax = fd or <0
; Creates an anonymous memfd and sizes it with ftruncate for zero-copy SHM.
; ============================================================================
ipc_create_memfd:
    push rbx
    push r12
    sub rsp, 8
    mov r12, rsi                ; size_bytes

    xor esi, esi                ; flags = 0
    call sys_memfd_create
    test rax, rax
    js .fail
    mov rbx, rax                ; fd

    mov rdi, rbx
    mov rsi, r12
    call sys_ftruncate
    test rax, rax
    js .fail_close

    mov rax, rbx
    add rsp, 8
    pop r12
    pop rbx
    ret

.fail_close:
    push rax
    sub rsp, 8
    mov rdi, rbx
    call sys_close
    add rsp, 8
    pop rax
.fail:
    add rsp, 8
    pop r12
    pop rbx
    ret

; ============================================================================
; ipc_send_msg(edi=fd, esi=msg_type, rdx=payload_ptr, ecx=payload_len, r8d=pass_fd_or_neg1)
;   -> rax = 0 ok, <0 err
; Sends 16-byte binary header + optional payload via 2-element iovec sendmsg,
; attaching an SCM_RIGHTS control message whenever pass_fd_or_neg1 >= 0.
; ============================================================================
; Stack layout (16-byte aligned before calls; push rbx = 1 push -> sub rsp, 144):
;   [rsp +   0.. 15] = ipc_hdr (16 bytes)
;   [rsp +  16.. 47] = iovec[2] (32 bytes)
;   [rsp +  48..103] = msghdr (56 bytes)
;   [rsp + 104..127] = cmsghdr + int fd + pad (24 bytes)
ipc_send_msg:
    push rbx
    sub rsp, 144

    mov ebx, edi                ; fd

    ; Normalize payload_len to 0 if payload_ptr is NULL
    test rdx, rdx
    jnz .have_ptr
    xor ecx, ecx
.have_ptr:

    ; Populate 16-byte IPC header
    mov [rsp + 0], esi          ; type
    mov [rsp + 4], ecx          ; len
    mov eax, 1
    lock xadd dword [rel g_ipc_seq], eax
    inc eax
    mov [rsp + 8], eax          ; seq
    xor eax, eax
    test r8d, r8d
    js .no_fd_flag
    mov eax, IPC_FLAG_HAS_FD
.no_fd_flag:
    mov [rsp + 12], eax         ; flags

    ; Populate iovec[0] = header, iovec[1] = payload
    lea rax, [rsp + 0]
    mov [rsp + 16], rax         ; iov[0].iov_base
    mov qword [rsp + 24], IPC_HDR_SIZE
    mov [rsp + 32], rdx         ; iov[1].iov_base
    mov eax, ecx
    mov [rsp + 40], rax         ; iov[1].iov_len (zero-extended)

    ; Zero msghdr (56 bytes at rsp+48..103)
    xor eax, eax
    mov [rsp + 48], rax         ; msg_name
    mov [rsp + 56], rax         ; msg_namelen + pad
    lea r9, [rsp + 16]
    mov [rsp + 64], r9          ; msg_iov
    mov r9d, 1
    test ecx, ecx
    jz .iov_one
    mov r9d, 2
.iov_one:
    mov [rsp + 72], r9          ; msg_iovlen
    mov [rsp + 80], rax         ; msg_control
    mov [rsp + 88], rax         ; msg_controllen
    mov [rsp + 96], rax         ; msg_flags + pad

    ; Optional SCM_RIGHTS control message when r8d >= 0
    test r8d, r8d
    js .do_send
    mov qword [rsp + 104], CMSG_LEN_FD      ; cmsg_len = 20
    mov dword [rsp + 112], SOL_SOCKET       ; cmsg_level = 1
    mov dword [rsp + 116], SCM_RIGHTS       ; cmsg_type = 1
    mov [rsp + 120], r8d                    ; passed fd
    mov dword [rsp + 124], 0                ; alignment pad
    lea r9, [rsp + 104]
    mov [rsp + 80], r9                      ; msg_control
    mov qword [rsp + 88], CMSG_SPACE_FD     ; msg_controllen = 24

.do_send:
    mov edi, ebx
    lea rsi, [rsp + 48]
    mov edx, MSG_NOSIGNAL
    call sys_sendmsg
    cmp rax, -EINTR
    je .do_send
    test rax, rax
    js .ret
    xor eax, eax
.ret:
    add rsp, 144
    pop rbx
    ret

; ============================================================================
; ipc_recv_msg(edi=fd, rsi=type_out, rdx=buf_ptr, ecx=buf_cap, r8=recv_fd_out_or_null, r9d=timeout_ms)
;   -> rax = payload_len (>=0) or <0 on error / EOF / timeout
; Optionally polls fd for timeout_ms (>=0), receives via recvmsg, extracts
; header type, payload bytes, and optional SCM_RIGHTS fd.
; ============================================================================
; Stack layout (5 pushes -> sub rsp, 160 keeps rsp 16-byte aligned):
;   [rsp +   0.. 15] = ipc_hdr (16 bytes)
;   [rsp +  16.. 47] = iovec[2] (32 bytes)
;   [rsp +  48..103] = msghdr (56 bytes)
;   [rsp + 104..135] = cmsg buffer (32 bytes)
;   [rsp + 136..143] = pollfd (8 bytes)
;   [rsp + 144..147] = timeout_ms (4 bytes)
ipc_recv_msg:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 160

    mov ebx, edi                ; fd
    mov r12, rsi                ; type_out
    mov r13, rdx                ; buf_ptr
    mov r14d, ecx               ; buf_cap
    mov r15, r8                 ; recv_fd_out
    mov [rsp + 144], r9d        ; timeout_ms

    ; Default received fd to -1 if caller provided output pointer
    test r15, r15
    jz .chk_poll
    mov dword [r15], -1

.chk_poll:
    cmp dword [rsp + 144], 0
    jl .do_recv
    mov [rsp + 136], ebx        ; pollfd.fd
    mov word [rsp + 140], POLLIN
    mov word [rsp + 142], 0
.poll_retry:
    lea rdi, [rsp + 136]
    mov esi, 1
    mov edx, [rsp + 144]
    call sys_poll
    cmp rax, -EINTR
    je .poll_retry
    test rax, rax
    js .ret
    jz .timeout

.do_recv:
    ; Normalize buf_cap to 0 if buf_ptr is NULL
    test r13, r13
    jnz .have_buf
    xor r14d, r14d
.have_buf:

    ; Zero header and cmsg buffer
    xor eax, eax
    mov [rsp + 0], rax
    mov [rsp + 8], rax
    mov [rsp + 104], rax
    mov [rsp + 112], rax
    mov [rsp + 120], rax
    mov [rsp + 128], rax

    ; Populate iovec[0] = hdr, iovec[1] = buf
    lea rax, [rsp + 0]
    mov [rsp + 16], rax
    mov qword [rsp + 24], IPC_HDR_SIZE
    mov [rsp + 32], r13
    mov eax, r14d
    mov [rsp + 40], rax

    ; Populate msghdr
    xor eax, eax
    mov [rsp + 48], rax         ; msg_name
    mov [rsp + 56], rax         ; msg_namelen
    lea rcx, [rsp + 16]
    mov [rsp + 64], rcx         ; msg_iov
    mov ecx, 1
    test r14d, r14d
    jz .rx_iov_one
    mov ecx, 2
.rx_iov_one:
    mov [rsp + 72], rcx         ; msg_iovlen
    lea rcx, [rsp + 104]
    mov [rsp + 80], rcx         ; msg_control
    mov qword [rsp + 88], CMSG_SPACE_FD
    mov [rsp + 96], rax         ; msg_flags

.recv_retry:
    mov edi, ebx
    lea rsi, [rsp + 48]
    xor edx, edx
    call sys_recvmsg
    cmp rax, -EINTR
    je .recv_retry
    test rax, rax
    js .ret
    cmp rax, IPC_HDR_SIZE
    jb .eof_err

    ; Save received payload length = rax - IPC_HDR_SIZE
    sub rax, IPC_HDR_SIZE
    mov ecx, [rsp + 4]          ; hdr.len
    cmp rax, rcx
    jbe .len_ok
    mov rax, rcx
.len_ok:
    mov rbx, rax                ; rbx = payload_len

    ; Store msg_type if requested
    test r12, r12
    jz .chk_cmsg
    mov eax, [rsp + 0]
    mov [r12], eax

.chk_cmsg:
    ; Check for SCM_RIGHTS fd in ancillary data
    mov rcx, [rsp + 88]         ; msg_controllen
    cmp rcx, CMSG_LEN_FD
    jb .done_ok
    cmp qword [rsp + 104], CMSG_LEN_FD
    jb .done_ok
    cmp dword [rsp + 112], SOL_SOCKET
    jne .done_ok
    cmp dword [rsp + 116], SCM_RIGHTS
    jne .done_ok

    mov eax, [rsp + 120]        ; received fd
    test r15, r15
    jz .close_unwanted_fd
    mov [r15], eax
    jmp .done_ok

.close_unwanted_fd:
    test eax, eax
    js .done_ok
    mov edi, eax
    call sys_close

.done_ok:
    mov rax, rbx
    jmp .ret

.timeout:
    mov rax, -EAGAIN
    jmp .ret

.eof_err:
    mov rax, -1

.ret:
    add rsp, 160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
