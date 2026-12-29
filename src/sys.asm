; src/sys.asm - Raw Linux x86-64 syscall wrappers & telemetry helpers
; Zero libc, zero external libraries.

%include "syscall.inc"

section .rodata
proc_status_path: db "/proc/self/status", 0
proc_exe_path:    db "/proc/self/exe", 0
vmrss_key:        db "VmRSS:", 0

; Classic BPF strict syscall allowlist for --sandbox (zero libseccomp)
; struct sock_filter { uint16_t code; uint8_t jt; uint8_t jf; uint32_t k; }
%macro BPF_STMT 2
    dw %1
    db 0, 0
    dd %2
%endmacro
%macro BPF_JUMP 4
    dw %1
    db %2, %3
    dd %4
%endmacro

align 8
seccomp_bpf_insns:
    ; [0] Load seccomp_data.arch (offset 4)
    BPF_STMT BPF_LD_W_ABS, 4
    ; [1] If arch == AUDIT_ARCH_X86_64, skip kill to [3]
    BPF_JUMP BPF_JMP_JEQ_K, 1, 0, AUDIT_ARCH_X86_64
    ; [2] Wrong arch -> KILL_PROCESS
    BPF_STMT BPF_RET_K, SECCOMP_RET_KILL_PROC
    ; [3] Load seccomp_data.nr (offset 0)
    BPF_STMT BPF_LD_W_ABS, 0
    ; [4..46] 43 allowlisted Linux x86-64 syscalls -> jump to [48] ALLOW
    BPF_JUMP BPF_JMP_JEQ_K, 43, 0, SYS_read
    BPF_JUMP BPF_JMP_JEQ_K, 42, 0, SYS_write
    BPF_JUMP BPF_JMP_JEQ_K, 41, 0, SYS_close
    BPF_JUMP BPF_JMP_JEQ_K, 40, 0, SYS_stat
    BPF_JUMP BPF_JMP_JEQ_K, 39, 0, SYS_fstat
    BPF_JUMP BPF_JMP_JEQ_K, 38, 0, SYS_poll
    BPF_JUMP BPF_JMP_JEQ_K, 37, 0, SYS_lseek
    BPF_JUMP BPF_JMP_JEQ_K, 36, 0, SYS_mmap
    BPF_JUMP BPF_JMP_JEQ_K, 35, 0, SYS_mprotect
    BPF_JUMP BPF_JMP_JEQ_K, 34, 0, SYS_munmap
    BPF_JUMP BPF_JMP_JEQ_K, 33, 0, SYS_ioctl
    BPF_JUMP BPF_JMP_JEQ_K, 32, 0, SYS_pread64
    BPF_JUMP BPF_JMP_JEQ_K, 31, 0, SYS_pwrite64
    BPF_JUMP BPF_JMP_JEQ_K, 30, 0, SYS_sched_yield
    BPF_JUMP BPF_JMP_JEQ_K, 29, 0, SYS_nanosleep
    BPF_JUMP BPF_JMP_JEQ_K, 28, 0, SYS_getpid
    BPF_JUMP BPF_JMP_JEQ_K, 27, 0, SYS_socket
    BPF_JUMP BPF_JMP_JEQ_K, 26, 0, SYS_connect
    BPF_JUMP BPF_JMP_JEQ_K, 25, 0, SYS_accept
    BPF_JUMP BPF_JMP_JEQ_K, 24, 0, SYS_sendto
    BPF_JUMP BPF_JMP_JEQ_K, 23, 0, SYS_recvfrom
    BPF_JUMP BPF_JMP_JEQ_K, 22, 0, SYS_sendmsg
    BPF_JUMP BPF_JMP_JEQ_K, 21, 0, SYS_recvmsg
    BPF_JUMP BPF_JMP_JEQ_K, 20, 0, SYS_shutdown
    BPF_JUMP BPF_JMP_JEQ_K, 19, 0, SYS_bind
    BPF_JUMP BPF_JMP_JEQ_K, 18, 0, SYS_listen
    BPF_JUMP BPF_JMP_JEQ_K, 17, 0, SYS_getsockname
    BPF_JUMP BPF_JMP_JEQ_K, 16, 0, SYS_setsockopt
    BPF_JUMP BPF_JMP_JEQ_K, 15, 0, SYS_clone
    BPF_JUMP BPF_JMP_JEQ_K, 14, 0, SYS_exit
    BPF_JUMP BPF_JMP_JEQ_K, 13, 0, SYS_fcntl
    BPF_JUMP BPF_JMP_JEQ_K, 12, 0, SYS_fsync
    BPF_JUMP BPF_JMP_JEQ_K, 11, 0, SYS_ftruncate
    BPF_JUMP BPF_JMP_JEQ_K, 10, 0, SYS_futex
    BPF_JUMP BPF_JMP_JEQ_K, 9,  0, SYS_getdents64
    BPF_JUMP BPF_JMP_JEQ_K, 8,  0, SYS_clock_gettime
    BPF_JUMP BPF_JMP_JEQ_K, 7,  0, SYS_exit_group
    BPF_JUMP BPF_JMP_JEQ_K, 6,  0, SYS_openat
    BPF_JUMP BPF_JMP_JEQ_K, 5,  0, SYS_mkdirat
    BPF_JUMP BPF_JMP_JEQ_K, 4,  0, SYS_unlinkat
    BPF_JUMP BPF_JMP_JEQ_K, 3,  0, SYS_renameat
    BPF_JUMP BPF_JMP_JEQ_K, 2,  0, SYS_getrandom
    BPF_JUMP BPF_JMP_JEQ_K, 1,  0, SYS_memfd_create
    ; [47] Default: KILL_PROCESS (blocks execve, ptrace, fork, mount, etc.)
    BPF_STMT BPF_RET_K, SECCOMP_RET_KILL_PROC
    ; [48] ALLOW
    BPF_STMT BPF_RET_K, SECCOMP_RET_ALLOW
SECCOMP_BPF_COUNT equ (($ - seccomp_bpf_insns) / 8)

section .bss
align 8
g_sys_syscall_count:  resq 1
g_sys_sandbox_active: resd 1
                      resd 1

section .text

global sys_read, sys_write, sys_openat, sys_close, sys_lseek
global sys_mmap, sys_mprotect, sys_munmap, sys_poll
global sys_socket, sys_connect, sys_accept, sys_sendto, sys_recvfrom
global sys_bind, sys_listen, sys_setsockopt, sys_shutdown, sys_getsockname
global sys_exit, sys_exit_group, sys_clock_gettime, sys_getrandom
global sys_stat, sys_fstat, sys_fcntl, sys_nanosleep, sys_getpid
global sys_prctl, sys_seccomp, sys_futex, sys_sched_yield
global sys_socketpair, sys_sendmsg, sys_recvmsg, sys_fork, sys_wait4, sys_kill
global sys_ftruncate, sys_memfd_create, sys_unshare
global sys_ioctl, sys_pread64, sys_pwrite64, sys_fsync, sys_getdents64
global sys_mkdirat, sys_unlinkat, sys_renameat
global sys_landlock_create_ruleset, sys_landlock_add_rule, sys_landlock_restrict_self
global sys_install_seccomp_sandbox, sys_test_seccomp_violation
global g_sys_syscall_count, g_sys_sandbox_active
global sys_write_all, sys_read_full
global sys_now_us, sys_now_unix_sec, sys_get_rss_kb, sys_get_self_size

; ----------------------------------------------------------------------------
; Thin Linux x86-64 syscall wrappers (System V AMD64 -> kernel ABI)
; Kernel uses: rax=num, rdi, rsi, rdx, r10, r8, r9; clobbers rcx, r11
; ----------------------------------------------------------------------------

sys_read:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_read
    syscall
    ret

sys_write:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_write
    syscall
    ret

sys_openat:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_openat
    mov r10, rcx
    syscall
    ret

sys_close:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_close
    syscall
    ret

sys_lseek:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_lseek
    syscall
    ret

sys_mmap:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_mmap
    mov r10, rcx
    syscall
    ret

sys_mprotect:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_mprotect
    syscall
    ret

sys_munmap:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_munmap
    syscall
    ret

sys_poll:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_poll
    syscall
    ret

sys_socket:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_socket
    syscall
    ret

sys_connect:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_connect
    syscall
    ret

sys_accept:
    lock inc qword [rel g_sys_syscall_count]
%ifdef AARCH64
    xor r10d, r10d              ; accept4 flags
%endif
    mov eax, SYS_accept
    syscall
    ret

sys_sendto:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_sendto
    mov r10, rcx
    syscall
    ret

sys_recvfrom:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_recvfrom
    mov r10, rcx
    syscall
    ret

sys_bind:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_bind
    syscall
    ret

sys_listen:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_listen
    syscall
    ret

sys_setsockopt:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_setsockopt
    mov r10, rcx
    syscall
    ret

sys_shutdown:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_shutdown
    syscall
    ret

sys_getsockname:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_getsockname
    syscall
    ret

sys_exit:
    mov eax, SYS_exit_group
    syscall
    mov eax, SYS_exit
    syscall
    hlt

sys_exit_group:
    mov eax, SYS_exit_group
    syscall
    hlt

sys_clock_gettime:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_clock_gettime
    syscall
    ret

sys_getrandom:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_getrandom
    syscall
    ret

sys_stat:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_stat
    syscall
    ret

sys_fstat:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_fstat
    syscall
    ret

sys_fcntl:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_fcntl
    syscall
    ret

sys_nanosleep:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_nanosleep
    syscall
    ret

sys_getpid:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_getpid
    syscall
    ret

sys_prctl:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_prctl
    mov r10, rcx
    syscall
    ret

sys_seccomp:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_seccomp
    syscall
    ret

sys_futex:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_futex
    mov r10, rcx
    syscall
    ret

sys_sched_yield:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_sched_yield
    syscall
    ret

sys_socketpair:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_socketpair
    mov r10, rcx
    syscall
    ret

sys_sendmsg:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_sendmsg
    syscall
    ret

sys_recvmsg:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_recvmsg
    syscall
    ret

sys_fork:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_fork
    syscall
    ret

sys_wait4:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_wait4
    mov r10, rcx
    syscall
    ret

sys_kill:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_kill
    syscall
    ret

sys_ftruncate:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_ftruncate
    syscall
    ret

sys_memfd_create:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_memfd_create
    syscall
    ret

sys_unshare:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_unshare
    syscall
    ret

sys_landlock_create_ruleset:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_landlock_create_ruleset
    syscall
    ret

sys_landlock_add_rule:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_landlock_add_rule
    mov r10, rcx
    syscall
    ret

sys_landlock_restrict_self:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_landlock_restrict_self
    syscall
    ret

sys_ioctl:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_ioctl
    syscall
    ret

sys_pread64:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_pread64
    mov r10, rcx
    syscall
    ret

sys_pwrite64:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_pwrite64
    mov r10, rcx
    syscall
    ret

sys_fsync:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_fsync
    syscall
    ret

sys_getdents64:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_getdents64
    syscall
    ret

sys_mkdirat:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_mkdirat
    syscall
    ret

sys_unlinkat:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_unlinkat
    syscall
    ret

sys_renameat:
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_renameat
    mov r10, rcx
    syscall
    ret

; ----------------------------------------------------------------------------
; sys_install_seccomp_sandbox() -> rax = 0 ok, <0 errno
; Installs strict BPF syscall allowlist via prctl(NO_NEW_PRIVS) + seccomp().
; ----------------------------------------------------------------------------
sys_install_seccomp_sandbox:
    sub rsp, 24
    ; prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0)
    mov edi, PR_SET_NO_NEW_PRIVS
    mov esi, 1
    xor edx, edx
    xor r10d, r10d
    xor r8d, r8d
    mov eax, SYS_prctl
    lock inc qword [rel g_sys_syscall_count]
    syscall
    test rax, rax
    js .fail
    ; struct sock_fprog { uint16_t len; pad[6]; struct sock_filter *filter; }
    mov word [rsp], SECCOMP_BPF_COUNT
    mov word [rsp + 2], 0
    mov dword [rsp + 4], 0
    lea rcx, [rel seccomp_bpf_insns]
    mov [rsp + 8], rcx
    ; seccomp(SECCOMP_SET_MODE_FILTER, 0, &fprog)
    mov edi, SECCOMP_SET_MODE_FILTER
    xor esi, esi
    mov rdx, rsp
    mov eax, SYS_seccomp
    lock inc qword [rel g_sys_syscall_count]
    syscall
    test rax, rax
    js .fail
    mov dword [rel g_sys_sandbox_active], 1
    xor eax, eax
.fail:
    add rsp, 24
    ret

; ----------------------------------------------------------------------------
; sys_test_seccomp_violation()
; Deliberately invokes disallowed ptrace(101) to prove seccomp-bpf kills proc.
; ----------------------------------------------------------------------------
sys_test_seccomp_violation:
    xor edi, edi
    xor esi, esi
    xor edx, edx
    xor r10d, r10d
    mov eax, SYS_ptrace         ; (disallowed by BPF allowlist)
    syscall
    ret

; ----------------------------------------------------------------------------
; sys_write_all(rdi=fd, rsi=buf, rdx=len) -> rax = total written or <0 on error
; ----------------------------------------------------------------------------
sys_write_all:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                ; fd
    mov r12, rsi                ; buf
    mov r13, rdx                ; remaining
    xor r14, r14                ; total written
.loop:
    test r13, r13
    jz .done
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov eax, SYS_write
    syscall
    cmp rax, -EINTR
    je .loop
    cmp rax, -EAGAIN
    je .loop
    test rax, rax
    jle .err
    add r12, rax
    sub r13, rax
    add r14, rax
    jmp .loop
.done:
    mov rax, r14
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.err:
    test rax, rax
    js .ret_err
    mov rax, -1
.ret_err:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; sys_read_full(rdi=fd, rsi=buf, rdx=len) -> rax = bytes read (may be < len on EOF) or <0
; ----------------------------------------------------------------------------
sys_read_full:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    xor r14, r14
.loop:
    test r13, r13
    jz .done
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov eax, SYS_read
    syscall
    cmp rax, -EINTR
    je .loop
    test rax, rax
    js .err
    jz .done                    ; EOF
    add r12, rax
    sub r13, rax
    add r14, rax
    jmp .loop
.done:
    mov rax, r14
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.err:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; sys_now_us() -> rax = CLOCK_MONOTONIC timestamp in microseconds
; ----------------------------------------------------------------------------
sys_now_us:
    sub rsp, 24
    mov edi, CLOCK_MONOTONIC
    mov rsi, rsp
    mov eax, SYS_clock_gettime
    syscall
    mov rax, [rsp]              ; tv_sec
    imul rax, 1000000
    mov rcx, [rsp + 8]          ; tv_nsec
    ; divide tv_nsec by 1000
    mov rdx, 0
    mov r8, 1000
    push rax
    mov rax, rcx
    div r8
    pop rcx
    add rax, rcx
    add rsp, 24
    ret

; ----------------------------------------------------------------------------
; sys_now_unix_sec() -> rax = CLOCK_REALTIME seconds since 1970-01-01 UTC
; ----------------------------------------------------------------------------
sys_now_unix_sec:
    sub rsp, 24
    mov edi, CLOCK_REALTIME
    mov rsi, rsp
    mov eax, SYS_clock_gettime
    syscall
    mov rax, [rsp]
    add rsp, 24
    ret

; ----------------------------------------------------------------------------
; sys_get_rss_kb() -> rax = current VmRSS in KB from /proc/self/status (0 on err)
; ----------------------------------------------------------------------------
sys_get_rss_kb:
    push rbx
    push r12
    sub rsp, 2056               ; 2048-byte read buffer + align
    mov edi, AT_FDCWD
    lea rsi, [rel proc_status_path]
    xor edx, edx                ; O_RDONLY
    xor r10d, r10d
    mov eax, SYS_openat
    syscall
    test rax, rax
    js .fail
    mov rbx, rax                ; fd
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 2047
    mov eax, SYS_read
    syscall
    mov r12, rax                ; bytes read
    mov rdi, rbx
    mov eax, SYS_close
    syscall
    test r12, r12
    jle .fail
    mov byte [rsp + r12], 0
    ; Scan for "VmRSS:"
    mov rsi, rsp
    lea rdi, [rsp + r12]
.scan:
    cmp rsi, rdi
    jae .fail
    cmp dword [rsi], "VmRS"
    jne .next
    cmp word [rsi + 4], "S:"
    jne .next
    add rsi, 6
    ; Skip whitespace
.ws:
    cmp rsi, rdi
    jae .fail
    movzx eax, byte [rsi]
    cmp al, ' '
    je .ws_inc
    cmp al, 9
    je .ws_inc
    jmp .parse_num
.ws_inc:
    inc rsi
    jmp .ws
.parse_num:
    xor eax, eax
.dig:
    cmp rsi, rdi
    jae .done
    movzx ecx, byte [rsi]
    sub ecx, '0'
    cmp ecx, 9
    ja .done
    imul rax, 10
    add rax, rcx
    inc rsi
    jmp .dig
.next:
    inc rsi
    jmp .scan
.fail:
    xor eax, eax
.done:
    add rsp, 2056
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; sys_get_self_size() -> rax = byte size of /proc/self/exe (0 on err)
; ----------------------------------------------------------------------------
sys_get_self_size:
    sub rsp, STAT_SIZE + 8
    lea rdi, [rel proc_exe_path]
    mov rsi, rsp
    mov eax, SYS_stat
    syscall
    test rax, rax
    js .fail
    mov rax, [rsp + STAT_ST_SIZE]
    add rsp, STAT_SIZE + 8
    ret
.fail:
    xor eax, eax
    add rsp, STAT_SIZE + 8
    ret
