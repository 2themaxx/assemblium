; src/sys/isolation.asm - Multi-Process Site Isolation (Browser Compositor + Isolated Renderers)
; 100% Pure x86-64 NASM Assembly. Zero C, zero libc, zero libseccomp, zero external libraries.
;
; Architecture:
;   - Browser Compositor manages up to MAX_TABS (8) isolated OS renderer child processes.
;   - Each tab has a dedicated SOCK_SEQPACKET IPC channel and a zero-copy MAP_SHARED memfd framebuffer.
;   - Each renderer child drops privileges immediately after fork():
;       1. Attempts unshare(CLONE_NEWUSER | CLONE_NEWNET) (gracefully ignores -EPERM under AppArmor).
;       2. Installs Landlock LSM ruleset allowing read-only access ONLY to /usr/share/fonts.
;       3. Installs strict seccomp-bpf syscall allowlist (blocks execve, ptrace, fork, clone, socket, etc.).
;   - A SIGILL crash (ud2) in any renderer tab terminates only that child; Browser and sibling tabs survive.
;
; Exports:
;   iso_init_browser() -> rax=0
;   iso_spawn_renderer(edi=tab_idx, esi=width, edx=height) -> rax=child_pid or <0
;   iso_renderer_ping(edi=tab_idx) -> rax=0 ok, -2 crashed
;   iso_renderer_render_html(edi=tab_idx, rsi=html_ptr, rdx=html_len, ecx=w, r8d=h) -> rax=0 ok, -2 crashed
;   iso_renderer_inject_crash(edi=tab_idx) -> rax=0 if crash cleanly caught & isolated, -1 err
;   iso_renderer_test_sandbox(edi=tab_idx) -> rax=0 if Landlock+seccomp blocked unauthorized open, -1 err
;   iso_get_info(edi=tab_idx, rsi=pid_out, rdx=crashed_out, rcx=memfd_bytes_out, r8=landlock_out) -> eax=active_count
;   iso_get_shm_pixels(edi=tab_idx) -> rax=pixels_ptr or 0
;   iso_kill_renderer(edi=tab_idx)
;   iso_shutdown_all()

%include "syscall.inc"
%include "abi.inc"

extern sys_fork, sys_wait4, sys_kill, sys_close, sys_mmap, sys_munmap
extern sys_openat, sys_prctl, sys_seccomp, sys_unshare, sys_exit_group
extern sys_landlock_create_ruleset, sys_landlock_add_rule, sys_landlock_restrict_self
extern sys_getpid, sys_nanosleep
extern ipc_create_pair, ipc_create_memfd, ipc_send_msg, ipc_recv_msg
extern mem_zero, mem_copy

; ============================================================================
; IPC Protocol Constants
; ============================================================================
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
%define EACCES                  13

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
%define ISO_LANDLOCK_OK         44      ; dword
%define ISO_SECCOMP_OK          48      ; dword
%define ISO_CONTENT_H           52      ; dword
%define ISO_NODE_COUNT          56      ; dword
%define ISO_PAD                 60      ; dword
%define ISO_TAB_SIZE            64

section .rodata

str_memfd_name:     db "assemblium-fb", 0
str_fonts_dir:      db "/usr/share/fonts", 0
str_etc_shadow:     db "/etc/shadow", 0
str_etc_passwd:     db "/etc/passwd", 0
%ifdef AARCH64
str_droid_fonts:    db "/system/fonts", 0
str_droid_hosts:    db "/system/etc/hosts", 0
%endif

; Strict Renderer Classic BPF Syscall Allowlist (zero libseccomp)
; Allows ONLY: read, write, close, poll, mmap, mprotect, munmap,
;              sendmsg, recvmsg, exit, futex, clock_gettime, exit_group, openat.
; Blocks execve, ptrace, fork, clone, socket, connect, mount, kill, etc.
%macro RBPF_STMT 2
    dw %1
    db 0, 0
    dd %2
%endmacro
%macro RBPF_JUMP 4
    dw %1
    db %2, %3
    dd %4
%endmacro

align 8
renderer_seccomp_bpf:
    ; [0] Load seccomp_data.arch (offset 4)
    RBPF_STMT BPF_LD_W_ABS, 4
    ; [1] Verify AUDIT_ARCH_X86_64 -> skip kill to [3]
    RBPF_JUMP BPF_JMP_JEQ_K, 1, 0, AUDIT_ARCH_X86_64
    ; [2] Wrong arch -> KILL_PROC
    RBPF_STMT BPF_RET_K, SECCOMP_RET_KILL_PROC
    ; [3] Load seccomp_data.nr (offset 0)
    RBPF_STMT BPF_LD_W_ABS, 0
    ; [4..17] 14 allowlisted syscalls -> jump to [19] ALLOW
    RBPF_JUMP BPF_JMP_JEQ_K, 14, 0, SYS_read
    RBPF_JUMP BPF_JMP_JEQ_K, 13, 0, SYS_write
    RBPF_JUMP BPF_JMP_JEQ_K, 12, 0, SYS_close
    RBPF_JUMP BPF_JMP_JEQ_K, 11, 0, SYS_poll
    RBPF_JUMP BPF_JMP_JEQ_K, 10, 0, SYS_mmap
    RBPF_JUMP BPF_JMP_JEQ_K, 9,  0, SYS_mprotect
    RBPF_JUMP BPF_JMP_JEQ_K, 8,  0, SYS_munmap
    RBPF_JUMP BPF_JMP_JEQ_K, 7,  0, SYS_sendmsg
    RBPF_JUMP BPF_JMP_JEQ_K, 6,  0, SYS_recvmsg
    RBPF_JUMP BPF_JMP_JEQ_K, 5,  0, SYS_exit
    RBPF_JUMP BPF_JMP_JEQ_K, 4,  0, SYS_futex
    RBPF_JUMP BPF_JMP_JEQ_K, 3,  0, SYS_clock_gettime
    RBPF_JUMP BPF_JMP_JEQ_K, 2,  0, SYS_exit_group
    RBPF_JUMP BPF_JMP_JEQ_K, 1,  0, SYS_openat
    ; [18] Default: KILL_PROC
    RBPF_STMT BPF_RET_K, SECCOMP_RET_KILL_PROC
    ; [19] ALLOW
    RBPF_STMT BPF_RET_K, SECCOMP_RET_ALLOW
RENDERER_BPF_COUNT equ (($ - renderer_seccomp_bpf) / 8)

section .bss
alignb 64
g_iso_tabs:         resb (MAX_TABS * ISO_TAB_SIZE)
g_iso_initialized:  resd 1
                    resd 1

section .text

global iso_init_browser, iso_spawn_renderer, iso_renderer_ping
global iso_renderer_render_html, iso_renderer_inject_crash, iso_renderer_test_sandbox
global iso_get_info, iso_get_shm_pixels, iso_kill_renderer, iso_shutdown_all

; ============================================================================
; Internal helper: iso_tab_ptr(edi=tab_idx) -> rax = IsoTab* or 0 if invalid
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
; Internal helper: iso_mark_crashed(rdi=tab_ptr)
; Reaps child (non-blocking) if dead, marks tab.crashed = 1, closes ipc_fd.
; ============================================================================
iso_mark_crashed:
    push rbx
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
    xor ecx, ecx
    call sys_wait4
.done:
    add rsp, 16
    pop rbx
    ret

; ============================================================================
; Internal helper: iso_check_alive(rdi=tab_ptr) -> rax = 0 alive, -1 inactive, -2 crashed
; ============================================================================
iso_check_alive:
    push rbx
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
    xor ecx, ecx
    call sys_wait4
    test rax, rax
    jg .just_died
    xor eax, eax
    add rsp, 16
    pop rbx
    ret
.just_died:
    mov rdi, rbx
    call iso_mark_crashed
.crashed:
    mov rax, -2
    add rsp, 16
    pop rbx
    ret
.inactive:
    mov rax, -1
    add rsp, 16
    pop rbx
    ret

; ============================================================================
; iso_init_browser() -> rax = 0
; Initializes the IsoTab table for all MAX_TABS slots.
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
; Internal: renderer_lockdown(rdi=landlock_ok_out, rsi=seccomp_ok_out)
; Executed strictly inside child renderer right after fork():
;   1. Attempts unshare(CLONE_NEWUSER | CLONE_NEWNET), ignoring -EPERM.
;   2. Installs Landlock LSM allowing read-only access ONLY to /usr/share/fonts.
;   3. Installs strict Renderer seccomp-bpf allowlist.
; ============================================================================
renderer_lockdown:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 40                 ; [rsp+0..15]=landlock/fprog, [rsp+16..31]=path_beneath

    mov r12, rdi                ; landlock_ok_out
    mov r13, rsi                ; seccomp_ok_out
    mov dword [r12], 0
    mov dword [r13], 0

    ; 1. Best-effort user/network namespace isolation (gracefully ignore -EPERM)
    mov edi, (CLONE_NEWUSER | CLONE_NEWNET)
    call sys_unshare

    ; 2. Landlock LSM (Linux >= 5.13): handled_access_fs = LANDLOCK_ACCESS_FS_ALL_V1
    mov qword [rsp + 0], LANDLOCK_ACCESS_FS_ALL_V1
    lea rdi, [rsp + 0]
    mov esi, 8                  ; sizeof(u64 handled_access_fs) for ABI v1
    xor edx, edx                ; flags = 0
    call sys_landlock_create_ruleset
    test rax, rax
    js .install_seccomp
    mov rbx, rax                ; ruleset_fd

    ; Allow read-only access ONLY to /usr/share/fonts if present
    mov edi, AT_FDCWD
    lea rsi, [rel str_fonts_dir]
    mov edx, O_PATH
    xor ecx, ecx
    call sys_openat
%ifdef AARCH64
    test rax, rax
    jns .have_fonts
    mov edi, AT_FDCWD
    lea rsi, [rel str_droid_fonts]
    mov edx, O_PATH
    xor ecx, ecx
    call sys_openat
.have_fonts:
%endif
    test rax, rax
    js .enforce_landlock
    mov r14, rax                ; font_fd

    ; Packed 12-byte struct landlock_path_beneath_attr { u64 allowed_access; s32 parent_fd; }
    mov qword [rsp + 16], (LANDLOCK_ACCESS_FS_READ_FILE | LANDLOCK_ACCESS_FS_READ_DIR)
    mov [rsp + 24], r14d
    mov edi, ebx                ; ruleset_fd
    mov esi, LANDLOCK_RULE_PATH_BENEATH
    lea rdx, [rsp + 16]
    xor ecx, ecx                ; flags = 0
    call sys_landlock_add_rule

    mov edi, r14d
    call sys_close

.enforce_landlock:
    ; prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) required before landlock_restrict_self
    mov edi, PR_SET_NO_NEW_PRIVS
    mov esi, 1
    xor edx, edx
    xor ecx, ecx
    xor r8d, r8d
    call sys_prctl
    test rax, rax
    js .close_ruleset

    mov edi, ebx                ; ruleset_fd
    xor esi, esi                ; flags = 0
    call sys_landlock_restrict_self
    test rax, rax
    js .close_ruleset
    mov dword [r12], 1          ; landlock_ok = 1

.close_ruleset:
    mov edi, ebx
    call sys_close

.install_seccomp:
    ; 3. Strict Renderer seccomp-bpf allowlist
    mov edi, PR_SET_NO_NEW_PRIVS
    mov esi, 1
    xor edx, edx
    xor ecx, ecx
    xor r8d, r8d
    call sys_prctl
    test rax, rax
    js .done

    ; struct sock_fprog { uint16_t len; pad[6]; struct sock_filter *filter; }
    mov word [rsp + 0], RENDERER_BPF_COUNT
    mov word [rsp + 2], 0
    mov dword [rsp + 4], 0
    lea rax, [rel renderer_seccomp_bpf]
    mov [rsp + 8], rax

    mov edi, SECCOMP_SET_MODE_FILTER
    xor esi, esi
    lea rdx, [rsp + 0]
    call sys_seccomp
    test rax, rax
    js .done
    mov dword [r13], 1          ; seccomp_ok = 1

.done:
    add rsp, 40
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: renderer_fill_rect(rdi=pixels, esi=fb_w, edx=fb_h, ecx=x, r8d=y, r9d=rw, [rsp+8]=rh, [rsp+16]=col)
; Safe clipped rectangle fill into zero-copy MAP_SHARED ARGB8888 framebuffer.
; ============================================================================
renderer_fill_rect:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r10d, [rsp + 48]        ; rh (5 pushes * 8 + ret 8 = 48)
    mov r11d, [rsp + 56]        ; color

    ; Clip bounds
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

    movsxd r12, esi             ; stride in pixels
    movsxd r13, r8d
    imul r13, r12
    movsxd rax, ecx
    add r13, rax
    shl r13, 2
    add r13, rdi                ; row_ptr
    shl r12, 2                  ; stride in bytes

    mov r14d, r10d              ; rows remaining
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
; Internal: renderer_paint_html(rdi=html, rsi=html_len, rdx=shm_ptr, ecx=w, r8d=h, r9=out_pair_2dwords)
; Self-contained DOM/CSS-lite HTML scanner & rasterizer inside the isolated renderer.
; Writes real BGRA/ARGB8888 pixels directly into the zero-copy MAP_SHARED memfd framebuffer,
; outputs (content_h, node_count) in [r9] and [r9+4].
; ============================================================================
renderer_paint_html:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; [rbp-48]=shm_ptr, [rbp-52]=w, [rbp-56]=h, [rbp-60]=cur_y, [rbp-64]=nodes, [rbp-72]=out_pair

    mov [rbp - 48], rdx         ; shm_ptr
    mov [rbp - 52], ecx         ; w
    mov [rbp - 56], r8d         ; h
    mov [rbp - 72], r9          ; out_pair

    mov r12, rdi                ; html_ptr
    mov r13, rsi                ; html_len

    ; Clear framebuffer to clean page white (0xFFFFFFFF)
    mov rdi, rdx
    mov eax, ecx
    imul rax, r8                ; total pixels
    mov rcx, rax
    mov eax, 0xFFFFFFFF
    cld
    rep stosd

    ; Paint subtle top document accent bar (4px height)
    mov eax, 0xFF1F6FEB         ; accent blue
    push rax
    push qword 4                ; rh
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    xor ecx, ecx                ; x=0
    xor r8d, r8d                ; y=0
    mov r9d, esi                ; rw=w
    call renderer_fill_rect
    add rsp, 16

    mov dword [rbp - 60], 20    ; cur_y = 20
    mov dword [rbp - 64], 0     ; node_count = 0
    xor r14, r14                ; pos = 0

.scan_loop:
    cmp r14, r13
    jae .scan_done
    movzx eax, byte [r12 + r14]
    cmp al, '<'
    je .handle_tag

    ; Text run outside tags: skip leading whitespace
    cmp al, ' '
    jbe .skip_char

    ; Measure text run until '<' or end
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
    sub rax, r14                ; text length in chars
    mov r14, r15
    ; Render visible text line bar (width = min(len * 8, w - 40), height = 10)
    shl eax, 3
    mov ecx, [rbp - 52]
    sub ecx, 40
    cmp ecx, 16
    jl .txt_advance
    cmp eax, ecx
    jle .txt_w_ok
    mov eax, ecx
.txt_w_ok:
    mov r8d, [rbp - 60]
    cmp r8d, [rbp - 56]
    jge .txt_advance
    mov r9d, eax                ; rw
    mov eax, 0xFF1F2328         ; dark ink text band
    push rax
    push qword 10               ; rh
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    mov ecx, 20                 ; x=20
    call renderer_fill_rect
    add rsp, 16
.txt_advance:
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

    ; Opening HTML element tag: increment DOM node count
    inc dword [rbp - 64]

    ; Inspect tag prefix (lowercase first 2 chars)
    movzx ebx, byte [r12 + r14]
    or bl, 0x20
    xor ecx, ecx
    lea rax, [r14 + 1]
    cmp rax, r13
    jae .tag_classified
    movzx ecx, byte [r12 + r14 + 1]
    or cl, 0x20

.tag_classified:
    ; Heading <h1>..<h6> -> render blue-tinted header box
    cmp bl, 'h'
    jne .chk_hr
    cmp cl, '1'
    jb .chk_hr
    cmp cl, '6'
    ja .chk_hr
    mov r8d, [rbp - 60]
    cmp r8d, [rbp - 56]
    jge .h_adv
    mov r9d, [rbp - 52]
    sub r9d, 40
    cmp r9d, 32
    jl .h_adv
    mov eax, 0xFF0969DA         ; heading accent
    push rax
    push qword 24               ; rh
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    mov ecx, 20
    call renderer_fill_rect
    add rsp, 16
.h_adv:
    add dword [rbp - 60], 34
    jmp .skip_to_gt

.chk_hr:
    cmp bl, 'h'
    jne .chk_div
    cmp cl, 'r'
    jne .chk_div
    mov r8d, [rbp - 60]
    cmp r8d, [rbp - 56]
    jge .hr_adv
    mov r9d, [rbp - 52]
    sub r9d, 40
    cmp r9d, 16
    jl .hr_adv
    mov eax, 0xFFD0D7DE         ; divider gray
    push rax
    push qword 2
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    mov ecx, 20
    call renderer_fill_rect
    add rsp, 16
.hr_adv:
    add dword [rbp - 60], 12
    jmp .skip_to_gt

.chk_div:
    ; <div> / <p> / <section> / <article> -> subtle card strip
    cmp bl, 'd'
    je .paint_block
    cmp bl, 'p'
    je .paint_block
    cmp bl, 's'
    je .paint_block
    jmp .skip_to_gt

.paint_block:
    mov r8d, [rbp - 60]
    cmp r8d, [rbp - 56]
    jge .blk_adv
    mov r9d, [rbp - 52]
    sub r9d, 40
    cmp r9d, 16
    jl .blk_adv
    mov eax, 0xFFF0F4F8         ; light block surface
    push rax
    push qword 14
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    mov ecx, 20
    call renderer_fill_rect
    add rsp, 16
.blk_adv:
    add dword [rbp - 60], 20

.skip_to_gt:
    cmp r14, r13
    jae .scan_done
    cmp byte [r12 + r14], '>'
    je .found_gt
    inc r14
    jmp .skip_to_gt
.found_gt:
    inc r14
    jmp .scan_loop

.scan_done:
    mov r9, [rbp - 72]
    mov eax, [rbp - 60]         ; content_h
    mov [r9 + 0], eax
    mov eax, [rbp - 64]         ; node_count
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
; Internal: iso_renderer_child_main(edi=ipc_fd, esi=memfd, rdx=shm_ptr, rcx=shm_size, r8d=w, r9d=h)
; Main loop of an isolated renderer child process. Never returns.
; ============================================================================
iso_renderer_child_main:
    push rbp
    mov rbp, rsp
    sub rsp, 96
    ; Local frame:
    ;   [rbp -  8] = ipc_fd (dword) | memfd (dword at rbp-4)
    ;   [rbp - 16] = shm_ptr
    ;   [rbp - 24] = shm_size
    ;   [rbp - 32] = width (dword) | height (dword at rbp-28)
    ;   [rbp - 40] = rx_buf (64KB mmap)
    ;   [rbp - 48] = landlock_ok (dword) | seccomp_ok (dword at rbp-44)
    ;   [rbp - 64] = msg_type (dword) | reply_buf (16 bytes at rbp-60..rbp-45? keep separate!)
    ;   [rbp - 64] = msg_type (dword)
    ;   [rbp - 80] = reply_buf (16 bytes: rbp-80..rbp-65)

    mov [rbp - 8], edi
    mov [rbp - 4], esi
    mov [rbp - 16], rdx
    mov [rbp - 24], rcx
    mov [rbp - 32], r8d
    mov [rbp - 28], r9d

    ; Allocate 64KB IPC receive buffer before entering seccomp
    xor edi, edi
    mov esi, ISO_RX_BUF_SIZE
    mov edx, PROT_RW
    mov ecx, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .child_exit_err
    mov [rbp - 40], rax

    ; Apply Landlock LSM + strict seccomp-bpf lockdown
    lea rdi, [rbp - 48]         ; &landlock_ok
    lea rsi, [rbp - 44]         ; &seccomp_ok
    call renderer_lockdown

    ; Notify parent Browser Compositor that lockdown is active
    mov eax, [rbp - 48]
    mov [rbp - 80], eax         ; landlock_ok
    mov eax, [rbp - 44]
    mov [rbp - 76], eax         ; seccomp_ok
    mov edi, [rbp - 8]          ; ipc_fd
    mov esi, IPC_REP_READY
    lea rdx, [rbp - 80]
    mov ecx, 8
    mov r8d, -1
    call ipc_send_msg
    test rax, rax
    js .child_exit_err

.ipc_loop:
    mov edi, [rbp - 8]          ; ipc_fd
    lea rsi, [rbp - 64]         ; &msg_type
    mov rdx, [rbp - 40]         ; rx_buf
    mov ecx, ISO_RX_BUF_SIZE
    xor r8d, r8d                ; no fd expected
    mov r9d, -1                 ; blocking recv
    call ipc_recv_msg
    test rax, rax
    js .child_exit_ok           ; parent closed IPC -> exit cleanly

    mov rbx, rax                ; payload_len
    mov eax, [rbp - 64]         ; msg_type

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
    mov r8d, -1
    call ipc_send_msg
    jmp .ipc_loop

.cmd_render:
    ; Payload format: [u32 req_w, u32 req_h, html_bytes...]
    mov rdi, [rbp - 40]
    mov ecx, [rbp - 32]         ; default tab w
    mov r8d, [rbp - 28]         ; default tab h
    cmp rbx, 8
    jb .render_empty
    mov eax, [rdi + 0]
    test eax, eax
    jle .w_clamped
    cmp eax, ecx
    jg .w_clamped
    mov ecx, eax
.w_clamped:
    mov eax, [rdi + 4]
    test eax, eax
    jle .h_clamped
    cmp eax, r8d
    jg .h_clamped
    mov r8d, eax
.h_clamped:
    add rdi, 8
    sub rbx, 8
    jmp .do_paint
.render_empty:
    xor ebx, ebx
.do_paint:
    mov rsi, rbx                ; html_len
    mov rdx, [rbp - 16]         ; shm_ptr
    lea r9, [rbp - 80]          ; [content_h, node_count]
    call renderer_paint_html

    mov edi, [rbp - 8]
    mov esi, IPC_REP_RENDERED
    lea rdx, [rbp - 80]
    mov ecx, 8
    mov r8d, -1
    call ipc_send_msg
    jmp .ipc_loop

.cmd_crash:
    ; Deliberately trigger SIGILL inside the isolated renderer child ONLY!
    ud2

.cmd_test_sandbox:
    ; Attempt unauthorized openat("/etc/shadow", O_RDONLY) -> must fail with -EACCES
    mov edi, AT_FDCWD
    lea rsi, [rel str_etc_shadow]
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
%ifdef AARCH64
    cmp rax, -2                 ; ENOENT: Android has no shadow file
    jne .have_shadow
    mov edi, AT_FDCWD
    lea rsi, [rel str_droid_hosts]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
.have_shadow:
%endif
    mov r12, rax                ; openat_err
    test rax, rax
    js .chk_passwd
    ; Unexpectedly opened -> close and fail
    mov edi, eax
    call sys_close
    jmp .reply_sandbox

.chk_passwd:
    ; Also verify world-readable /etc/passwd is blocked by Landlock with -EACCES!
    mov edi, AT_FDCWD
    lea rsi, [rel str_etc_passwd]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .reply_sandbox
    ; Unexpectedly opened /etc/passwd -> Landlock did not block it!
    mov edi, eax
    call sys_close
    xor r12d, r12d              ; report 0 (open succeeded -> failure!)

.reply_sandbox:
    mov [rbp - 80], r12d        ; openat_err (expect -13 == -EACCES)
    mov eax, [rbp - 48]
    mov [rbp - 76], eax         ; landlock_ok
    mov eax, [rbp - 44]
    mov [rbp - 72], eax         ; seccomp_ok
    mov edi, [rbp - 8]
    mov esi, IPC_REP_SANDBOX_OK
    lea rdx, [rbp - 80]
    mov ecx, 12
    mov r8d, -1
    call ipc_send_msg
    jmp .ipc_loop

.child_exit_ok:
    mov edi, [rbp - 8]
    call sys_close
    mov rdi, [rbp - 40]
    mov esi, ISO_RX_BUF_SIZE
    call sys_munmap
    xor edi, edi
    call sys_exit_group

.child_exit_err:
    mov edi, 1
    call sys_exit_group

; ============================================================================
; iso_spawn_renderer(edi=tab_idx, esi=width, edx=height) -> rax = child_pid or <0
; Creates zero-copy MAP_SHARED memfd + SOCK_SEQPACKET pair, forks isolated renderer.
; ============================================================================
iso_spawn_renderer:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    ; [rbp - 48] = tab_idx (dword) | width (dword at rbp-44)
    ; [rbp - 56] = height (dword) | memfd (dword at rbp-52)
    ; [rbp - 64] = shm_ptr
    ; [rbp - 72] = shm_size
    ; [rbp - 80] = fds[2] (8 bytes: fds[0] at rbp-80, fds[1] at rbp-76)
    ; [rbp - 88] = rep_type (dword)
    ; [rbp - 96] = ready_payload (8 bytes: landlock_ok, seccomp_ok)

    cmp dword [rel g_iso_initialized], 0
    jne .already_init
    push rdi
    push rsi
    push rdx
    call iso_init_browser
    pop rdx
    pop rsi
    pop rdi
.already_init:

    cmp edi, MAX_TABS
    jae .err_early
    mov [rbp - 48], edi

    ; Default/clamp dimensions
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
    mov [rbp - 44], esi
    mov [rbp - 56], edx

    ; Clean up any existing renderer in this slot
    mov edi, [rbp - 48]
    call iso_kill_renderer

    ; Compute page-aligned framebuffer byte size = align4096(w * h * 4)
    mov eax, [rbp - 44]
    imul eax, [rbp - 56]
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    mov [rbp - 72], rax

    ; Create zero-copy memfd
    lea rdi, [rel str_memfd_name]
    mov rsi, rax
    call ipc_create_memfd
    test rax, rax
    js .err_early
    mov [rbp - 52], eax         ; memfd

    ; Map MAP_SHARED before fork() so Browser and Renderer share exact physical pages
    xor edi, edi
    mov rsi, [rbp - 72]
    mov edx, PROT_RW
    mov ecx, MAP_SHARED
    mov r8d, [rbp - 52]
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .err_close_memfd
    mov [rbp - 64], rax         ; shm_ptr

    ; Create SOCK_SEQPACKET IPC pair
    lea rdi, [rbp - 80]
    call ipc_create_pair
    test rax, rax
    js .err_unmap_shm

    ; Fork isolated renderer process
    call sys_fork
    test rax, rax
    js .err_close_pair
    jz .in_child

    ; ---- PARENT (Browser Compositor) ----
    mov r12, rax                ; child_pid
    ; Close child's end of socketpair
    mov edi, [rbp - 76]
    call sys_close

    ; Populate IsoTab entry
    mov edi, [rbp - 48]
    call iso_tab_ptr
    mov rbx, rax
    mov dword [rbx + ISO_ACTIVE], 1
    mov [rbx + ISO_PID], r12d
    mov eax, [rbp - 80]
    mov [rbx + ISO_IPC_FD], eax
    mov eax, [rbp - 52]
    mov [rbx + ISO_MEMFD], eax
    mov rax, [rbp - 64]
    mov [rbx + ISO_SHM_PTR], rax
    mov rax, [rbp - 72]
    mov [rbx + ISO_SHM_SIZE], rax
    mov eax, [rbp - 44]
    mov [rbx + ISO_WIDTH], eax
    mov eax, [rbp - 56]
    mov [rbx + ISO_HEIGHT], eax
    mov dword [rbx + ISO_CRASHED], 0
    mov dword [rbx + ISO_LANDLOCK_OK], 0
    mov dword [rbx + ISO_SECCOMP_OK], 0

    ; Wait for child's IPC_REP_READY handshake confirming lockdown completion
    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rbp - 88]
    lea rdx, [rbp - 96]
    mov ecx, 8
    xor r8d, r8d
    mov r9d, 3000               ; 3s startup timeout
    call ipc_recv_msg
    cmp rax, 8
    jl .err_kill_tab
    cmp dword [rbp - 88], IPC_REP_READY
    jne .err_kill_tab

    mov eax, [rbp - 96]
    mov [rbx + ISO_LANDLOCK_OK], eax
    mov eax, [rbp - 92]
    mov [rbx + ISO_SECCOMP_OK], eax

    mov rax, r12                ; return child_pid
    jmp .ret

.in_child:
    ; ---- CHILD (Isolated Renderer) ----
    ; Close parent's end of our socketpair
    mov edi, [rbp - 80]
    call sys_close

    ; Close ALL sibling tabs' IPC sockets & memfds (true per-tab isolation)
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

    mov edi, [rbp - 76]         ; child ipc_fd
    mov esi, [rbp - 52]         ; memfd
    mov rdx, [rbp - 64]         ; shm_ptr
    mov rcx, [rbp - 72]         ; shm_size
    mov r8d, [rbp - 44]         ; width
    mov r9d, [rbp - 56]         ; height
    jmp iso_renderer_child_main

.err_kill_tab:
    mov edi, [rbp - 48]
    call iso_kill_renderer
    mov rax, -1
    jmp .ret

.err_close_pair:
    mov edi, [rbp - 80]
    call sys_close
    mov edi, [rbp - 76]
    call sys_close
.err_unmap_shm:
    mov rdi, [rbp - 64]
    mov rsi, [rbp - 72]
    call sys_munmap
.err_close_memfd:
    mov edi, [rbp - 52]
    call sys_close
.err_early:
    mov rax, -1
.ret:
    add rsp, 56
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
    push rbx
    sub rsp, 32                 ; [rsp+0]=rep_type, [rsp+8]=rep_buf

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
    mov r8d, -1
    call ipc_send_msg
    test rax, rax
    js .died

    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    mov ecx, 16
    xor r8d, r8d
    mov r9d, 2000
    call ipc_recv_msg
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
    add rsp, 32
    pop rbx
    ret

; ============================================================================
; iso_renderer_render_html(edi=tab_idx, rsi=html_ptr, rdx=html_len, ecx=w, r8d=h)
;   -> rax = 0 ok, -2 crashed, -1 err
; Sends HTML bytes to isolated renderer; renderer paints into zero-copy MAP_SHARED memfd.
; ============================================================================
iso_renderer_render_html:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp+0]=rep_type, [rsp+8]=rep_pair[2], [rsp+16]=w, [rsp+20]=h, [rsp+24]=tx_buf

    mov r12, rsi                ; html_ptr
    mov r13, rdx                ; html_len
    mov [rsp + 16], ecx         ; w
    mov [rsp + 20], r8d         ; h

    call iso_tab_ptr
    test rax, rax
    jz .err
    mov rbx, rax

    mov rdi, rbx
    call iso_check_alive
    test rax, rax
    js .ret

    ; Clamp HTML length to single SOCK_SEQPACKET payload limit
    test r12, r12
    jnz .ptr_ok
    xor r13d, r13d
.ptr_ok:
    cmp r13, ISO_MAX_HTML_IPC
    jbe .len_ok
    mov r13, ISO_MAX_HTML_IPC
.len_ok:

    ; Build temporary send buffer [u32 w, u32 h, html_bytes...] via mmap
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
    mov [rsp + 24], rax         ; tx_buf

    mov rdi, rax
    mov eax, [rsp + 16]         ; w
    mov [rdi + 0], eax
    mov eax, [rsp + 20]         ; h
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
    mov r8d, -1
    call ipc_send_msg
    mov r12, rax                ; save send status

    ; Free tx_buf
    mov rdi, [rsp + 24]
    mov rsi, r15
    call sys_munmap

    test r12, r12
    js .died

    ; Receive IPC_REP_RENDERED (content_h, node_count)
    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    mov ecx, 8
    xor r8d, r8d
    mov r9d, 5000
    call ipc_recv_msg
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
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; iso_renderer_inject_crash(edi=tab_idx) -> rax = 0 if crash cleanly caught & isolated, -1 err
; Sends IPC_CMD_CRASH -> child executes ud2 (SIGILL) -> parent catches EOF, reaps child,
; marks tab.crashed=1, keeps Browser Compositor and all sibling tabs alive.
; ============================================================================
iso_renderer_inject_crash:
    push rbx
    sub rsp, 32                 ; [rsp+0]=rep_type, [rsp+8]=buf, [rsp+16]=wstatus

    call iso_tab_ptr
    test rax, rax
    jz .err
    mov rbx, rax

    mov rdi, rbx
    call iso_check_alive
    test rax, rax
    js .err

    ; Tell child renderer to execute ud2
    mov edi, [rbx + ISO_IPC_FD]
    mov esi, IPC_CMD_CRASH
    xor edx, edx
    xor ecx, ecx
    mov r8d, -1
    call ipc_send_msg
    test rax, rax
    js .err

    ; Wait for IPC channel to break on child SIGILL death
    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    mov ecx, 8
    xor r8d, r8d
    mov r9d, 2000
    call ipc_recv_msg
    test rax, rax
    jns .err                    ; unexpected normal reply

    ; Reap crashed child cleanly (no zombie) and verify signal termination
    mov dword [rsp + 16], 0
.wait_retry:
    mov edi, [rbx + ISO_PID]
    lea rsi, [rsp + 16]
    xor edx, edx                ; blocking wait4 (child already closed fd on death)
    xor ecx, ecx
    call sys_wait4
    cmp rax, -EINTR
    je .wait_retry
    test rax, rax
    jle .err

    ; Mark tab crashed and close parent IPC socket
    mov dword [rbx + ISO_CRASHED], 1
    mov edi, [rbx + ISO_IPC_FD]
    test edi, edi
    js .chk_sig
    call sys_close
    mov dword [rbx + ISO_IPC_FD], -1

.chk_sig:
    ; Verify child terminated by signal (WTERMSIG = wstatus & 0x7F != 0)
    mov eax, [rsp + 16]
    and eax, 0x7F
    test eax, eax
    jz .err

    xor eax, eax                ; 0 = crash cleanly caught & isolated
    jmp .ret

.err:
    mov rax, -1
.ret:
    add rsp, 32
    pop rbx
    ret

; ============================================================================
; iso_renderer_test_sandbox(edi=tab_idx) -> rax = 0 if Landlock+seccomp blocked open, -1 err
; ============================================================================
iso_renderer_test_sandbox:
    push rbx
    sub rsp, 32                 ; [rsp+0]=rep_type, [rsp+8..19]=payload (openat_err, landlock, seccomp)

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
    mov r8d, -1
    call ipc_send_msg
    test rax, rax
    js .died

    mov edi, [rbx + ISO_IPC_FD]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    mov ecx, 12
    xor r8d, r8d
    mov r9d, 2000
    call ipc_recv_msg
    cmp rax, 12
    jl .died
    cmp dword [rsp + 0], IPC_REP_SANDBOX_OK
    jne .err

    mov eax, [rsp + 12]         ; landlock_ok
    mov [rbx + ISO_LANDLOCK_OK], eax
    mov ecx, [rsp + 16]         ; seccomp_ok
    mov [rbx + ISO_SECCOMP_OK], ecx

    ; Require openat_err == -EACCES (-13), landlock_ok == 1, seccomp_ok == 1
    cmp dword [rsp + 8], -EACCES
    jne .err
    cmp eax, 1
    jne .err
    cmp ecx, 1
    jne .err

    xor eax, eax
    jmp .ret

.died:
    mov rdi, rbx
    call iso_mark_crashed
.err:
    mov rax, -1
.ret:
    add rsp, 32
    pop rbx
    ret

; ============================================================================
; iso_get_info(edi=tab_idx, rsi=pid_out, rdx=crashed_out, rcx=memfd_bytes_out, r8=landlock_out)
;   -> eax = active_renderer_count (non-crashed active renderers across all tabs)
; ============================================================================
iso_get_info:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rsi                ; pid_out (dword*)
    mov r13, rdx                ; crashed_out (dword*)
    mov r14, rcx                ; memfd_bytes_out (qword*)
    mov r15, r8                 ; landlock_out (dword*)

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
    jz .o_landlock
    mov rax, [rbx + ISO_SHM_SIZE]
    mov [r14], rax
.o_landlock:
    test r15, r15
    jz .count_active
    mov eax, [rbx + ISO_LANDLOCK_OK]
    mov [r15], eax

.count_active:
    xor eax, eax                ; count = 0
    xor ecx, ecx                ; i = 0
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
; Gracefully shuts down (or kills) tab renderer, reaps PID, unmaps SHM, closes FDs.
; ============================================================================
iso_kill_renderer:
    push rbx
    push r12
    sub rsp, 40                 ; [rsp+0]=wstatus, [rsp+16]=timespec(16 bytes)

    call iso_tab_ptr
    test rax, rax
    jz .done
    mov rbx, rax
    cmp dword [rbx + ISO_ACTIVE], 0
    je .done

    ; Ask child to exit cleanly if IPC socket is open
    mov edi, [rbx + ISO_IPC_FD]
    test edi, edi
    js .reap_child
    mov esi, IPC_CMD_SHUTDOWN
    xor edx, edx
    xor ecx, ecx
    mov r8d, -1
    call ipc_send_msg
    mov edi, [rbx + ISO_IPC_FD]
    call sys_close
    mov dword [rbx + ISO_IPC_FD], -1

.reap_child:
    mov eax, [rbx + ISO_PID]
    test eax, eax
    jle .cleanup_shm
    cmp dword [rbx + ISO_CRASHED], 0
    jne .cleanup_shm

    ; Give child up to ~50ms to exit cleanly after SHUTDOWN
    mov r12d, 10
.reap_poll:
    mov edi, [rbx + ISO_PID]
    lea rsi, [rsp + 0]
    mov edx, WNOHANG
    xor ecx, ecx
    call sys_wait4
    test rax, rax
    jnz .cleanup_shm            ; reaped or ECHILD
    dec r12d
    jz .force_kill
    mov qword [rsp + 16], 0
    mov qword [rsp + 24], 5000000   ; 5 ms
    lea rdi, [rsp + 16]
    xor esi, esi
    call sys_nanosleep
    jmp .reap_poll

.force_kill:
    mov edi, [rbx + ISO_PID]
    mov esi, SIGKILL
    call sys_kill
.wait_kill:
    mov edi, [rbx + ISO_PID]
    lea rsi, [rsp + 0]
    xor edx, edx
    xor ecx, ecx
    call sys_wait4
    cmp rax, -EINTR
    je .wait_kill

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
    add rsp, 40
    pop r12
    pop rbx
    ret

; ============================================================================
; iso_shutdown_all()
; Shuts down all active renderer processes cleanly.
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
