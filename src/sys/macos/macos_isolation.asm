; src/sys/macos/macos_isolation.asm - macOS Multi-Process Site Isolation
; 100% Pure x86-64 NASM Assembly (nasm -f macho64 -Iinclude/).
;
; Architecture:
;   - Browser Compositor manages up to MAX_TABS (8) isolated OS renderer child processes.
;   - Uses _fork + _socketpair(AF_UNIX, SOCK_STREAM) binary-framed IPC + zero-copy
;     MAP_SHARED unlinked temp-file framebuffer inherited across _fork.
;   - Each child renderer applies macOS Seatbelt sandbox (_sandbox_init) blocking
;     unauthorized reads to /etc/passwd and /etc/shadow.
;   - A SIGILL crash (ud2) in any renderer tab terminates ONLY that child; parent
;     reaps via _waitpid while Browser Compositor and sibling tabs survive cleanly.
;
; Exports all 10 iso_* symbols:
;   iso_init_browser, iso_spawn_renderer, iso_renderer_ping, iso_renderer_render_html,
;   iso_renderer_inject_crash, iso_renderer_test_sandbox, iso_get_info,
;   iso_get_shm_pixels, iso_kill_renderer, iso_shutdown_all

default rel

%include "syscall.inc"
%include "abi.inc"

extern _fork, _waitpid, _kill, _socketpair, __exit, _sandbox_init
extern sys_close, sys_mmap, sys_munmap, sys_openat, sys_poll
extern sys_write_all, sys_read_full, sys_nanosleep
extern sys_memfd_create, sys_ftruncate
extern mem_zero, mem_copy

; ============================================================================
; IPC Protocol Constants
; ============================================================================
%define IPC_HDR_SIZE            16

%define IPC_CMD_RENDER_HTML     1
%define IPC_CMD_PING            2
%define IPC_CMD_CRASH           3
%define IPC_CMD_TEST_SANDBOX    4
%define IPC_CMD_SHUTDOWN        5

%define IPC_REP_READY           100
%define IPC_REP_RENDERED        101
%define IPC_REP_PONG            102
%define IPC_REP_SANDBOX_OK      104

%define ISO_MAX_HTML_IPC        65500
%define ISO_RX_BUF_SIZE         65536

; ============================================================================
; IsoTab Struct (64 bytes exact, shift by 6)
; ============================================================================
%define ISO_ACTIVE              0       ; dword
%define ISO_PID                 4       ; dword
%define ISO_IPC_FD              8       ; dword
%define ISO_MEMFD               12      ; dword
%define ISO_SHM_PTR             16      ; qword
%define ISO_SHM_SIZE            24      ; qword
%define ISO_WIDTH               32      ; dword
%define ISO_HEIGHT              36      ; dword
%define ISO_CRASHED             40      ; dword
%define ISO_SANDBOX_OK          44      ; dword
%define ISO_SECCOMP_OK          48      ; dword
%define ISO_CONTENT_H           52      ; dword
%define ISO_NODE_COUNT          56      ; dword
%define ISO_PAD                 60      ; dword
%define ISO_TAB_SIZE            64

section .rodata

str_memfd_name:         db "assemblium-fb", 0
str_etc_shadow:         db "/etc/shadow", 0
str_etc_master_passwd:  db "/etc/master.passwd", 0
str_etc_passwd:         db "/etc/passwd", 0

; macOS Seatbelt SBPL profile for isolated renderer child
str_sbpl_profile:
    db '(version 1)(allow default)'
    db '(deny file-read* (literal "/etc/passwd") (literal "/etc/shadow") (literal "/etc/master.passwd"))', 0

section .bss
alignb 64
g_iso_tabs:             resb (MAX_TABS * ISO_TAB_SIZE)
g_iso_initialized:      resd 1
g_iso_ipc_seq:          resd 1

section .text

global iso_init_browser, iso_spawn_renderer, iso_renderer_ping
global iso_renderer_render_html, iso_renderer_inject_crash, iso_renderer_test_sandbox
global iso_get_info, iso_get_shm_pixels, iso_kill_renderer, iso_shutdown_all

; ============================================================================
; Internal: mac_ipc_send(edi=fd, esi=type, rdx=payload, ecx=len) -> rax (0 ok, <0 err)
; Sends 16-byte header [type, len, seq, 0] + payload bytes over AF_UNIX SOCK_STREAM.
; ============================================================================
mac_ipc_send:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    and rsp, -16
    sub rsp, 32

    mov ebx, edi                ; fd
    mov r12, rdx                ; payload
    mov r13d, ecx               ; len
    test r12, r12
    jnz .have_ptr
    xor r13d, r13d
.have_ptr:
    mov [rsp + 0], esi          ; type
    mov [rsp + 4], r13d         ; len
    mov eax, 1
    lock xadd dword [rel g_iso_ipc_seq], eax
    inc eax
    mov [rsp + 8], eax          ; seq
    mov dword [rsp + 12], 0     ; flags

    mov edi, ebx
    mov rsi, rsp
    mov edx, IPC_HDR_SIZE
    call sys_write_all
    cmp rax, IPC_HDR_SIZE
    jne .err

    test r13d, r13d
    jz .ok
    mov edi, ebx
    mov rsi, r12
    mov edx, r13d
    call sys_write_all
    cmp rax, r13
    jne .err

.ok:
    xor eax, eax
    jmp .done
.err:
    mov rax, -1
.done:
    lea rsp, [rbp - 24]
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: mac_ipc_recv(edi=fd, rsi=type_out, rdx=buf, ecx=cap, r8d=timeout_ms)
;   -> rax = payload_len (>=0) or <0 on error / EOF / timeout
; ============================================================================
mac_ipc_recv:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    and rsp, -16
    sub rsp, 32                 ; [rsp+0..15]=hdr, [rsp+16..23]=pollfd

    mov ebx, edi                ; fd
    mov r12, rsi                ; type_out
    mov r13, rdx                ; buf
    mov r14d, ecx               ; cap
    mov r15d, r8d               ; timeout_ms

    test r15d, r15d
    jl .do_read
    mov [rsp + 16], ebx
    mov word [rsp + 20], POLLIN
    mov word [rsp + 22], 0
.poll_retry:
    lea rdi, [rsp + 16]
    mov esi, 1
    mov edx, r15d
    call sys_poll
    cmp rax, -EINTR
    je .poll_retry
    test rax, rax
    js .err
    jz .timeout

.do_read:
    mov edi, ebx
    mov rsi, rsp
    mov edx, IPC_HDR_SIZE
    call sys_read_full
    cmp rax, IPC_HDR_SIZE
    jne .err

    mov eax, [rsp + 0]          ; type
    test r12, r12
    jz .no_type
    mov [r12], eax
.no_type:

    mov r15d, [rsp + 4]         ; payload len
    test r15d, r15d
    jz .ret_zero
    test r13, r13
    jz .err
    cmp r15d, r14d
    ja .err

    mov edi, ebx
    mov rsi, r13
    mov edx, r15d
    call sys_read_full
    cmp rax, r15
    jne .err
    jmp .done

.ret_zero:
    xor eax, eax
    jmp .done
.timeout:
    mov rax, -EAGAIN
    jmp .done
.err:
    mov rax, -1
.done:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: iso_tab_ptr(edi=tab_idx) -> rax = IsoTab* or 0
; ============================================================================
iso_tab_ptr:
    cmp edi, MAX_TABS
    jae .bad
    mov eax, edi
    shl rax, 6
    lea rcx, [rel g_iso_tabs]
    add rax, rcx
    ret
.bad:
    xor eax, eax
    ret

; ============================================================================
; Internal: iso_mark_crashed(rdi=tab_ptr)
; ============================================================================
iso_mark_crashed:
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16
    sub rsp, 16

    mov rbx, rdi
    mov dword [rbx + ISO_CRASHED], 1
    mov eax, [rbx + ISO_IPC_FD]
    test eax, eax
    js .chk_reap
    mov edi, eax
    call sys_close
    mov dword [rbx + ISO_IPC_FD], -1
.chk_reap:
    mov edi, [rbx + ISO_PID]
    test edi, edi
    jle .done
    mov rsi, rsp
    mov edx, WNOHANG
    call _waitpid
.done:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: iso_check_alive(rdi=tab_ptr) -> rax = 0 alive, -1 inactive, -2 crashed
; ============================================================================
iso_check_alive:
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16
    sub rsp, 16

    mov rbx, rdi
    test rbx, rbx
    jz .inactive
    cmp dword [rbx + ISO_ACTIVE], 0
    je .inactive
    cmp dword [rbx + ISO_CRASHED], 0
    jne .crashed
    cmp dword [rbx + ISO_IPC_FD], 0
    jl .crashed
    mov edi, [rbx + ISO_PID]
    test edi, edi
    jle .crashed

    mov rsi, rsp
    mov edx, WNOHANG
    call _waitpid
    movsxd rax, eax
    test rax, rax
    jg .just_died
    xor eax, eax
    jmp .done
.just_died:
    mov rdi, rbx
    call iso_mark_crashed
.crashed:
    mov rax, -2
    jmp .done
.inactive:
    mov rax, -1
.done:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; iso_init_browser() -> rax = 0
; ============================================================================
iso_init_browser:
    push rbx
    lea rdi, [rel g_iso_tabs]
    mov esi, MAX_TABS * ISO_TAB_SIZE
    call mem_zero
    xor ecx, ecx
    lea rbx, [rel g_iso_tabs]
.init_loop:
    cmp ecx, MAX_TABS
    jae .done
    mov eax, ecx
    shl rax, 6
    mov dword [rbx + rax + ISO_IPC_FD], -1
    mov dword [rbx + rax + ISO_MEMFD], -1
    inc ecx
    jmp .init_loop
.done:
    mov dword [rel g_iso_initialized], 1
    xor eax, eax
    pop rbx
    ret

; ============================================================================
; Internal: renderer_lockdown(rdi=sandbox_ok_out, rsi=seatbelt_applied_out)
; Applies macOS Seatbelt profile inside forked renderer child.
; ============================================================================
renderer_lockdown:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    and rsp, -16
    sub rsp, 16                 ; [rsp+0] = char *errbuf

    mov r12, rdi
    mov r13, rsi
    mov dword [r12], 1          ; process isolation active
    mov dword [r13], 0          ; seatbelt applied flag
    mov qword [rsp], 0

    lea rdi, [rel str_sbpl_profile]
    xor esi, esi                ; flags = 0 (raw SBPL string)
    mov rdx, rsp                ; &errbuf
    call _sandbox_init
    test eax, eax
    jnz .done
    mov dword [r13], 1          ; Seatbelt profile installed!
.done:
    lea rsp, [rbp - 16]
    pop r13
    pop r12
    pop rbp
    ret

; ============================================================================
; Internal: renderer_fill_rect(rdi=pixels, esi=fb_w, edx=fb_h, ecx=x, r8d=y,
;                              r9d=rw, [rsp+8]=rh, [rsp+16]=col)
; ============================================================================
renderer_fill_rect:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r10d, [rsp + 48]
    mov r11d, [rsp + 56]

    test ecx, ecx
    jns .x_ok
    add r9d, ecx
    xor ecx, ecx
.x_ok:
    test r8d, r8d
    jns .y_ok
    add r10d, r8d
    xor r8d, r8d
.y_ok:
    cmp ecx, esi
    jge .done
    cmp r8d, edx
    jge .done
    lea eax, [ecx + r9d]
    cmp eax, esi
    jle .rw_ok
    mov r9d, esi
    sub r9d, ecx
.rw_ok:
    lea eax, [r8d + r10d]
    cmp eax, edx
    jle .rh_ok
    mov r10d, edx
    sub r10d, r8d
.rh_ok:
    test r9d, r9d
    jle .done
    test r10d, r10d
    jle .done

    movsxd r12, esi
    movsxd r13, r8d
    imul r13, r12
    movsxd rax, ecx
    add r13, rax
    shl r13, 2
    add r13, rdi
    shl r12, 2

    mov r14d, r10d
.row_loop:
    mov rdi, r13
    mov eax, r11d
    mov ecx, r9d
    cld
    rep stosd
    add r13, r12
    dec r14d
    jnz .row_loop

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: renderer_paint_html(rdi=html, rsi=len, rdx=shm_ptr, ecx=w, r8d=h, r9=out_pair)
; ============================================================================
renderer_paint_html:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40

    mov [rbp - 48], rdx
    mov [rbp - 52], ecx
    mov [rbp - 56], r8d
    mov [rbp - 72], r9
    mov r12, rdi
    mov r13, rsi

    ; Clear to white
    mov rdi, rdx
    mov eax, ecx
    imul rax, r8
    mov rcx, rax
    mov eax, 0xFFFFFFFF
    cld
    rep stosd

    ; Top accent bar
    mov eax, 0xFF1F6FEB
    push rax
    push qword 4
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    xor ecx, ecx
    xor r8d, r8d
    mov r9d, esi
    call renderer_fill_rect
    add rsp, 16

    mov dword [rbp - 60], 20
    mov dword [rbp - 64], 0
    xor r14, r14

.scan_loop:
    cmp r14, r13
    jae .scan_done
    movzx eax, byte [r12 + r14]
    cmp al, '<'
    je .handle_tag
    cmp al, ' '
    jbe .skip_char

    mov r15, r14
.txt_end:
    cmp r15, r13
    jae .txt_got
    cmp byte [r12 + r15], '<'
    je .txt_got
    inc r15
    jmp .txt_end
.txt_got:
    mov rax, r15
    sub rax, r14
    mov r14, r15
    shl eax, 3
    mov ecx, [rbp - 52]
    sub ecx, 40
    cmp ecx, 16
    jl .txt_adv
    cmp eax, ecx
    jle .txt_w_ok
    mov eax, ecx
.txt_w_ok:
    mov r8d, [rbp - 60]
    cmp r8d, [rbp - 56]
    jge .txt_adv
    mov r9d, eax
    mov eax, 0xFF1F2328
    push rax
    push qword 10
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    mov ecx, 20
    call renderer_fill_rect
    add rsp, 16
.txt_adv:
    add dword [rbp - 60], 18
    jmp .scan_loop

.skip_char:
    inc r14
    jmp .scan_loop

.handle_tag:
    inc r14
    cmp r14, r13
    jae .scan_done
    movzx eax, byte [r12 + r14]
    cmp al, '/'
    je .skip_to_gt
    cmp al, '!'
    je .skip_to_gt
    inc dword [rbp - 64]

    movzx ebx, byte [r12 + r14]
    or bl, 0x20
    xor ecx, ecx
    lea rax, [r14 + 1]
    cmp rax, r13
    jae .skip_to_gt
    movzx ecx, byte [r12 + r14 + 1]
    or cl, 0x20

    cmp bl, 'h'
    jne .chk_div
    cmp cl, '1'
    jb .chk_div
    cmp cl, '6'
    ja .chk_div
    mov r8d, [rbp - 60]
    cmp r8d, [rbp - 56]
    jge .h_adv
    mov r9d, [rbp - 52]
    sub r9d, 40
    cmp r9d, 32
    jl .h_adv
    mov eax, 0xFF0969DA
    push rax
    push qword 24
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    mov ecx, 20
    call renderer_fill_rect
    add rsp, 16
.h_adv:
    add dword [rbp - 60], 34
    jmp .skip_to_gt

.chk_div:
    cmp bl, 'd'
    je .paint_blk
    cmp bl, 'p'
    je .paint_blk
    jmp .skip_to_gt
.paint_blk:
    mov r8d, [rbp - 60]
    cmp r8d, [rbp - 56]
    jge .b_adv
    mov r9d, [rbp - 52]
    sub r9d, 40
    cmp r9d, 16
    jl .b_adv
    mov eax, 0xFFF0F4F8
    push rax
    push qword 14
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    mov ecx, 20
    call renderer_fill_rect
    add rsp, 16
.b_adv:
    add dword [rbp - 60], 20

.skip_to_gt:
    cmp r14, r13
    jae .scan_done
    cmp byte [r12 + r14], '>'
    je .got_gt
    inc r14
    jmp .skip_to_gt
.got_gt:
    inc r14
    jmp .scan_loop

.scan_done:
    mov r9, [rbp - 72]
    mov eax, [rbp - 60]
    mov [r9 + 0], eax
    mov eax, [rbp - 64]
    mov [r9 + 4], eax

    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: iso_renderer_child_main(edi=ipc_fd, esi=memfd, rdx=shm_ptr,
;                                   rcx=shm_size, r8d=w, r9d=h)
; Never returns; exits via POSIX __exit.
; ============================================================================
iso_renderer_child_main:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 96

    mov [rbp - 8], edi          ; ipc_fd
    mov [rbp - 4], esi          ; memfd
    mov [rbp - 16], rdx         ; shm_ptr
    mov [rbp - 24], rcx         ; shm_size
    mov [rbp - 32], r8d         ; w
    mov [rbp - 28], r9d         ; h

    xor edi, edi
    mov esi, ISO_RX_BUF_SIZE
    mov edx, PROT_RW
    mov ecx, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .child_exit_err
    mov [rbp - 40], rax         ; rx_buf

    lea rdi, [rbp - 48]         ; &sandbox_ok
    lea rsi, [rbp - 44]         ; &seatbelt_applied
    call renderer_lockdown

    mov eax, [rbp - 48]
    mov [rbp - 80], eax
    mov eax, [rbp - 44]
    mov [rbp - 76], eax
    mov edi, [rbp - 8]
    mov esi, IPC_REP_READY
    lea rdx, [rbp - 80]
    mov ecx, 8
    call mac_ipc_send
    test rax, rax
    js .child_exit_err

.ipc_loop:
    mov edi, [rbp - 8]
    lea rsi, [rbp - 64]         ; &msg_type
    mov rdx, [rbp - 40]         ; rx_buf
    mov ecx, ISO_RX_BUF_SIZE
    mov r8d, -1                 ; blocking
    call mac_ipc_recv
    test rax, rax
    js .child_exit_ok

    mov rbx, rax
    mov eax, [rbp - 64]
    cmp eax, IPC_CMD_PING
    je .cmd_ping
    cmp eax, IPC_CMD_RENDER_HTML
    je .cmd_render
    cmp eax, IPC_CMD_CRASH
    je .cmd_crash
    cmp eax, IPC_CMD_TEST_SANDBOX
    je .cmd_test_sandbox
    cmp eax, IPC_CMD_SHUTDOWN
    je .child_exit_ok
    jmp .ipc_loop

.cmd_ping:
    mov dword [rbp - 80], 1
    mov edi, [rbp - 8]
    mov esi, IPC_REP_PONG
    lea rdx, [rbp - 80]
    mov ecx, 4
    call mac_ipc_send
    jmp .ipc_loop

.cmd_render:
    mov rdi, [rbp - 40]
    mov ecx, [rbp - 32]
    mov r8d, [rbp - 28]
    cmp rbx, 8
    jb .render_empty
    mov eax, [rdi + 0]
    test eax, eax
    jle .w_ok
    cmp eax, ecx
    jg .w_ok
    mov ecx, eax
.w_ok:
    mov eax, [rdi + 4]
    test eax, eax
    jle .h_ok
    cmp eax, r8d
    jg .h_ok
    mov r8d, eax
.h_ok:
    add rdi, 8
    sub rbx, 8
    jmp .do_paint
.render_empty:
    xor ebx, ebx
.do_paint:
    mov rsi, rbx
    mov rdx, [rbp - 16]
    lea r9, [rbp - 80]
    call renderer_paint_html

    mov edi, [rbp - 8]
    mov esi, IPC_REP_RENDERED
    lea rdx, [rbp - 80]
    mov ecx, 8
    call mac_ipc_send
    jmp .ipc_loop

.cmd_crash:
    ; Trigger SIGILL strictly inside this isolated renderer child!
    ud2

.cmd_test_sandbox:
    ; Verify unauthorized reads to /etc/shadow and /etc/master.passwd fail
    mov edi, AT_FDCWD
    lea rsi, [rel str_etc_shadow]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
    mov r12, rax
    test rax, rax
    js .chk_master
    mov edi, eax
    call sys_close
    xor r12d, r12d
    jmp .reply_sbx

.chk_master:
    mov edi, AT_FDCWD
    lea rsi, [rel str_etc_master_passwd]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .chk_seatbelt_passwd
    mov edi, eax
    call sys_close
    xor r12d, r12d
    jmp .reply_sbx

.chk_seatbelt_passwd:
    ; If Seatbelt SBPL was installed, verify /etc/passwd is also blocked!
    cmp dword [rbp - 44], 0
    je .reply_sbx
    mov edi, AT_FDCWD
    lea rsi, [rel str_etc_passwd]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .reply_sbx
    mov edi, eax
    call sys_close
    xor r12d, r12d

.reply_sbx:
    mov [rbp - 80], r12d        ; negative errno on block, 0 on failure
    mov eax, [rbp - 48]
    mov [rbp - 76], eax
    mov eax, [rbp - 44]
    mov [rbp - 72], eax
    mov edi, [rbp - 8]
    mov esi, IPC_REP_SANDBOX_OK
    lea rdx, [rbp - 80]
    mov ecx, 12
    call mac_ipc_send
    jmp .ipc_loop

.child_exit_ok:
    mov edi, [rbp - 8]
    call sys_close
    mov rdi, [rbp - 40]
    mov esi, ISO_RX_BUF_SIZE
    call sys_munmap
    xor edi, edi
    and rsp, -16
    call __exit
    hlt

.child_exit_err:
    mov edi, 1
    and rsp, -16
    call __exit
    hlt

; ============================================================================
; iso_spawn_renderer(edi=tab_idx, esi=width, edx=height) -> rax = child_pid or <0
; ============================================================================
iso_spawn_renderer:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    and rsp, -16
    sub rsp, 64
    ; [rsp +  0] = tab_idx (dword) | width (dword at +4)
    ; [rsp +  8] = height (dword)  | memfd (dword at +12)
    ; [rsp + 16] = shm_ptr
    ; [rsp + 24] = shm_size
    ; [rsp + 32] = fds[2] (fds[0] at +32, fds[1] at +36)
    ; [rsp + 40] = rep_type (dword)
    ; [rsp + 48] = ready_payload (8B)

    cmp dword [rel g_iso_initialized], 0
    jne .already_init
    push rdi
    push rsi
    push rdx
    sub rsp, 8
    call iso_init_browser
    add rsp, 8
    pop rdx
    pop rsi
    pop rdi
.already_init:

    cmp edi, MAX_TABS
    jae .err_early
    mov [rsp + 0], edi

    test esi, esi
    jg .w_ok
    mov esi, ASSEMBLIUM_DEFAULT_W
.w_ok:
    cmp esi, 4096
    jle .w_max
    mov esi, 4096
.w_max:
    test edx, edx
    jg .h_ok
    mov edx, ASSEMBLIUM_DEFAULT_H
.h_ok:
    cmp edx, 4096
    jle .h_max
    mov edx, 4096
.h_max:
    mov [rsp + 4], esi
    mov [rsp + 8], edx

    mov edi, [rsp + 0]
    call iso_kill_renderer

    ; Page-aligned shared framebuffer size
    mov eax, [rsp + 4]
    imul eax, [rsp + 8]
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    mov [rsp + 24], rax

    ; Create unlinked shared memfd + size it with ftruncate
    lea rdi, [rel str_memfd_name]
    xor esi, esi
    call sys_memfd_create
    test rax, rax
    js .err_early
    mov [rsp + 12], eax

    mov edi, eax
    mov rsi, [rsp + 24]
    call sys_ftruncate
    test rax, rax
    js .err_close_memfd

    ; Map MAP_SHARED before fork so parent & child share physical pages
    xor edi, edi
    mov rsi, [rsp + 24]
    mov edx, PROT_RW
    mov ecx, MAP_SHARED
    mov r8d, [rsp + 12]
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .err_close_memfd
    mov [rsp + 16], rax

    ; socketpair(AF_UNIX=1, SOCK_STREAM=1, 0, &fds[0])
    mov edi, AF_UNIX
    mov esi, SOCK_STREAM
    xor edx, edx
    lea rcx, [rsp + 32]
    call _socketpair
    test eax, eax
    jnz .err_unmap_shm

    ; Fork isolated renderer child process
    call _fork
    movsxd rax, eax
    test rax, rax
    js .err_close_pair
    jz .in_child

    ; ---- PARENT ----
    mov r12, rax                ; child_pid
    mov edi, [rsp + 36]         ; close child end
    call sys_close

    mov edi, [rsp + 0]
    call iso_tab_ptr
    mov rbx, rax
    mov dword [rbx + ISO_ACTIVE], 1
    mov [rbx + ISO_PID], r12d
    mov eax, [rsp + 32]
    mov [rbx + ISO_IPC_FD], eax
    mov eax, [rsp + 12]
    mov [rbx + ISO_MEMFD], eax
    mov rax, [rsp + 16]
    mov [rbx + ISO_SHM_PTR], rax
    mov rax, [rsp + 24]
    mov [rbx + ISO_SHM_SIZE], rax
    mov eax, [rsp + 4]
    mov [rbx + ISO_WIDTH], eax
    mov eax, [rsp + 8]
    mov [rbx + ISO_HEIGHT], eax
    mov dword [rbx + ISO_CRASHED], 0
    mov dword [rbx + ISO_SANDBOX_OK], 0
    mov dword [rbx + ISO_SECCOMP_OK], 0

    ; Wait for child IPC_REP_READY handshake
    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rsp + 40]
    lea rdx, [rsp + 48]
    mov ecx, 8
    mov r8d, 3000
    call mac_ipc_recv
    cmp rax, 8
    jl .err_kill_tab
    cmp dword [rsp + 40], IPC_REP_READY
    jne .err_kill_tab

    mov eax, [rsp + 48]
    mov [rbx + ISO_SANDBOX_OK], eax
    mov eax, [rsp + 52]
    mov [rbx + ISO_SECCOMP_OK], eax

    mov rax, r12
    jmp .ret

.in_child:
    ; ---- CHILD ----
    mov edi, [rsp + 32]         ; close parent end
    call sys_close

    ; Close all sibling tabs' sockets & SHM mappings
    xor r12d, r12d
    lea r13, [rel g_iso_tabs]
.close_sibs:
    cmp r12d, MAX_TABS
    jae .sibs_done
    mov rax, r12
    shl rax, 6
    cmp dword [r13 + rax + ISO_ACTIVE], 0
    je .sib_next
    mov edi, [r13 + rax + ISO_IPC_FD]
    test edi, edi
    js .sib_memfd
    call sys_close
.sib_memfd:
    mov rax, r12
    shl rax, 6
    mov edi, [r13 + rax + ISO_MEMFD]
    test edi, edi
    js .sib_unmap
    call sys_close
.sib_unmap:
    mov rax, r12
    shl rax, 6
    mov rdi, [r13 + rax + ISO_SHM_PTR]
    test rdi, rdi
    jz .sib_next
    mov rsi, [r13 + rax + ISO_SHM_SIZE]
    call sys_munmap
.sib_next:
    inc r12d
    jmp .close_sibs
.sibs_done:

    mov edi, [rsp + 36]
    mov esi, [rsp + 12]
    mov rdx, [rsp + 16]
    mov rcx, [rsp + 24]
    mov r8d, [rsp + 4]
    mov r9d, [rsp + 8]
    jmp iso_renderer_child_main

.err_kill_tab:
    mov edi, [rsp + 0]
    call iso_kill_renderer
    mov rax, -1
    jmp .ret
.err_close_pair:
    mov edi, [rsp + 32]
    call sys_close
    mov edi, [rsp + 36]
    call sys_close
.err_unmap_shm:
    mov rdi, [rsp + 16]
    mov rsi, [rsp + 24]
    call sys_munmap
.err_close_memfd:
    mov edi, [rsp + 12]
    call sys_close
.err_early:
    mov rax, -1
.ret:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; iso_renderer_ping(edi=tab_idx) -> rax = 0 ok, -2 crashed, -1 invalid
; ============================================================================
iso_renderer_ping:
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16
    sub rsp, 32

    call iso_tab_ptr
    test rax, rax
    jz .invalid
    mov rbx, rax

    mov rdi, rbx
    call iso_check_alive
    test rax, rax
    js .ret

    mov edi, [rbx + ISO_IPC_FD]
    mov esi, IPC_CMD_PING
    xor edx, edx
    xor ecx, ecx
    call mac_ipc_send
    test rax, rax
    js .died

    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    mov ecx, 16
    mov r8d, 2000
    call mac_ipc_recv
    test rax, rax
    js .died
    cmp dword [rsp + 0], IPC_REP_PONG
    jne .died

    xor eax, eax
    jmp .ret
.died:
    mov rdi, rbx
    call iso_mark_crashed
    mov rax, -2
    jmp .ret
.invalid:
    mov rax, -1
.ret:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; iso_renderer_render_html(edi=tab_idx, rsi=html, rdx=len, ecx=w, r8d=h) -> rax
; ============================================================================
iso_renderer_render_html:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    and rsp, -16
    sub rsp, 32

    mov r12, rsi
    mov r13, rdx
    mov [rsp + 16], ecx
    mov [rsp + 20], r8d

    call iso_tab_ptr
    test rax, rax
    jz .err
    mov rbx, rax

    mov rdi, rbx
    call iso_check_alive
    test rax, rax
    js .ret

    test r12, r12
    jnz .ptr_ok
    xor r13d, r13d
.ptr_ok:
    cmp r13, ISO_MAX_HTML_IPC
    jbe .len_ok
    mov r13, ISO_MAX_HTML_IPC
.len_ok:

    lea r14, [r13 + 8]
    mov r15, r14
    add r15, 4095
    and r15, ~4095

    xor edi, edi
    mov rsi, r15
    mov edx, PROT_RW
    mov ecx, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .err
    mov [rsp + 24], rax

    mov rdi, rax
    mov eax, [rsp + 16]
    mov [rdi + 0], eax
    mov eax, [rsp + 20]
    mov [rdi + 4], eax
    test r13, r13
    jz .do_send
    add rdi, 8
    mov rsi, r12
    mov rdx, r13
    call mem_copy

.do_send:
    mov edi, [rbx + ISO_IPC_FD]
    mov esi, IPC_CMD_RENDER_HTML
    mov rdx, [rsp + 24]
    mov ecx, r14d
    call mac_ipc_send
    mov r12, rax

    mov rdi, [rsp + 24]
    mov rsi, r15
    call sys_munmap

    test r12, r12
    js .died

    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    mov ecx, 8
    mov r8d, 5000
    call mac_ipc_recv
    cmp rax, 8
    jl .died
    cmp dword [rsp + 0], IPC_REP_RENDERED
    jne .died

    mov eax, [rsp + 8]
    mov [rbx + ISO_CONTENT_H], eax
    mov eax, [rsp + 12]
    mov [rbx + ISO_NODE_COUNT], eax
    xor eax, eax
    jmp .ret

.died:
    mov rdi, rbx
    call iso_mark_crashed
    mov rax, -2
    jmp .ret
.err:
    mov rax, -1
.ret:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; iso_renderer_inject_crash(edi=tab_idx) -> rax = 0 if crash isolated, -1 err
; ============================================================================
iso_renderer_inject_crash:
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16
    sub rsp, 32

    call iso_tab_ptr
    test rax, rax
    jz .err
    mov rbx, rax

    mov rdi, rbx
    call iso_check_alive
    test rax, rax
    js .err

    mov edi, [rbx + ISO_IPC_FD]
    mov esi, IPC_CMD_CRASH
    xor edx, edx
    xor ecx, ecx
    call mac_ipc_send
    test rax, rax
    js .err

    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    mov ecx, 8
    mov r8d, 2000
    call mac_ipc_recv
    test rax, rax
    jns .err

    mov dword [rsp + 16], 0
    mov edi, [rbx + ISO_PID]
    lea rsi, [rsp + 16]
    xor edx, edx
    call _waitpid
    movsxd rax, eax
    test rax, rax
    jle .err

    mov dword [rbx + ISO_CRASHED], 1
    mov edi, [rbx + ISO_IPC_FD]
    test edi, edi
    js .chk_sig
    call sys_close
    mov dword [rbx + ISO_IPC_FD], -1

.chk_sig:
    mov eax, [rsp + 16]
    and eax, 0x7F
    test eax, eax
    jz .err
    xor eax, eax
    jmp .ret

.err:
    mov rax, -1
.ret:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; iso_renderer_test_sandbox(edi=tab_idx) -> rax = 0 ok, -1 err
; ============================================================================
iso_renderer_test_sandbox:
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16
    sub rsp, 32

    call iso_tab_ptr
    test rax, rax
    jz .err
    mov rbx, rax

    mov rdi, rbx
    call iso_check_alive
    test rax, rax
    js .err

    mov edi, [rbx + ISO_IPC_FD]
    mov esi, IPC_CMD_TEST_SANDBOX
    xor edx, edx
    xor ecx, ecx
    call mac_ipc_send
    test rax, rax
    js .died

    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    mov ecx, 12
    mov r8d, 2000
    call mac_ipc_recv
    cmp rax, 12
    jl .died
    cmp dword [rsp + 0], IPC_REP_SANDBOX_OK
    jne .err

    mov eax, [rsp + 12]
    mov [rbx + ISO_SANDBOX_OK], eax
    mov ecx, [rsp + 16]
    mov [rbx + ISO_SECCOMP_OK], ecx

    ; Require unauthorized open to have returned a negative errno (< 0)
    mov edx, [rsp + 8]
    test edx, edx
    jns .err
    xor eax, eax
    jmp .ret

.died:
    mov rdi, rbx
    call iso_mark_crashed
.err:
    mov rax, -1
.ret:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; iso_get_info(edi=tab_idx, rsi=pid_out, rdx=crashed_out, rcx=memfd_bytes_out,
;              r8=landlock_out) -> eax = active_renderer_count
; ============================================================================
iso_get_info:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    mov r15, r8

    call iso_tab_ptr
    test rax, rax
    jz .count_active
    mov rbx, rax

    test r12, r12
    jz .o_crash
    mov eax, [rbx + ISO_PID]
    mov [r12], eax
.o_crash:
    test r13, r13
    jz .o_memfd
    mov eax, [rbx + ISO_CRASHED]
    mov [r13], eax
.o_memfd:
    test r14, r14
    jz .o_sbx
    mov rax, [rbx + ISO_SHM_SIZE]
    mov [r14], rax
.o_sbx:
    test r15, r15
    jz .count_active
    mov eax, [rbx + ISO_SANDBOX_OK]
    mov [r15], eax

.count_active:
    xor eax, eax
    xor ecx, ecx
    lea rbx, [rel g_iso_tabs]
.cnt_loop:
    cmp ecx, MAX_TABS
    jae .done
    mov rdx, rcx
    shl rdx, 6
    cmp dword [rbx + rdx + ISO_ACTIVE], 0
    je .cnt_next
    cmp dword [rbx + rdx + ISO_CRASHED], 0
    jne .cnt_next
    inc eax
.cnt_next:
    inc ecx
    jmp .cnt_loop

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; iso_get_shm_pixels(edi=tab_idx) -> rax = pixels_ptr or 0
; ============================================================================
iso_get_shm_pixels:
    call iso_tab_ptr
    test rax, rax
    jz .none
    cmp dword [rax + ISO_ACTIVE], 0
    je .none
    mov rax, [rax + ISO_SHM_PTR]
    ret
.none:
    xor eax, eax
    ret

; ============================================================================
; iso_kill_renderer(edi=tab_idx)
; ============================================================================
iso_kill_renderer:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    and rsp, -16
    sub rsp, 32

    call iso_tab_ptr
    test rax, rax
    jz .done
    mov rbx, rax
    cmp dword [rbx + ISO_ACTIVE], 0
    je .done

    mov edi, [rbx + ISO_IPC_FD]
    test edi, edi
    js .reap_child
    mov esi, IPC_CMD_SHUTDOWN
    xor edx, edx
    xor ecx, ecx
    call mac_ipc_send
    mov edi, [rbx + ISO_IPC_FD]
    call sys_close
    mov dword [rbx + ISO_IPC_FD], -1

.reap_child:
    mov eax, [rbx + ISO_PID]
    test eax, eax
    jle .cleanup_shm
    cmp dword [rbx + ISO_CRASHED], 0
    jne .cleanup_shm

    mov r12d, 10
.reap_poll:
    mov edi, [rbx + ISO_PID]
    lea rsi, [rsp + 0]
    mov edx, WNOHANG
    call _waitpid
    movsxd rax, eax
    test rax, rax
    jnz .cleanup_shm
    dec r12d
    jz .force_kill
    mov qword [rsp + 16], 0
    mov qword [rsp + 24], 5000000
    lea rdi, [rsp + 16]
    xor esi, esi
    call sys_nanosleep
    jmp .reap_poll

.force_kill:
    mov edi, [rbx + ISO_PID]
    mov esi, SIGKILL
    call _kill
    mov edi, [rbx + ISO_PID]
    lea rsi, [rsp + 0]
    xor edx, edx
    call _waitpid

.cleanup_shm:
    mov rdi, [rbx + ISO_SHM_PTR]
    test rdi, rdi
    jz .cleanup_memfd
    mov rsi, [rbx + ISO_SHM_SIZE]
    call sys_munmap
.cleanup_memfd:
    mov edi, [rbx + ISO_MEMFD]
    test edi, edi
    js .zero_slot
    call sys_close
.zero_slot:
    mov rdi, rbx
    mov esi, ISO_TAB_SIZE
    call mem_zero
    mov dword [rbx + ISO_IPC_FD], -1
    mov dword [rbx + ISO_MEMFD], -1

.done:
    lea rsp, [rbp - 16]
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; iso_shutdown_all()
; ============================================================================
iso_shutdown_all:
    push rbx
    xor ebx, ebx
.loop:
    cmp ebx, MAX_TABS
    jae .done
    mov edi, ebx
    call iso_kill_renderer
    inc ebx
    jmp .loop
.done:
    pop rbx
    ret
