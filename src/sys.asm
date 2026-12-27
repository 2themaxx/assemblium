; src/sys.asm - Raw Linux x86-64 syscall wrappers & telemetry helpers
; Zero libc, zero external libraries.

%include "syscall.inc"

section .rodata
proc_status_path: db "/proc/self/status", 0
proc_exe_path:    db "/proc/self/exe", 0
vmrss_key:        db "VmRSS:", 0

section .text

global sys_read, sys_write, sys_openat, sys_close
global sys_mmap, sys_mprotect, sys_munmap, sys_poll
global sys_socket, sys_connect, sys_accept, sys_sendto, sys_recvfrom
global sys_bind, sys_listen, sys_setsockopt, sys_shutdown
global sys_exit, sys_clock_gettime, sys_getrandom
global sys_stat, sys_fstat, sys_fcntl, sys_nanosleep, sys_getpid
global sys_write_all, sys_read_full
global sys_now_us, sys_now_unix_sec, sys_get_rss_kb, sys_get_self_size

; ----------------------------------------------------------------------------
; Thin Linux x86-64 syscall wrappers (System V AMD64 -> kernel ABI)
; Kernel uses: rax=num, rdi, rsi, rdx, r10, r8, r9; clobbers rcx, r11
; ----------------------------------------------------------------------------

sys_read:
    mov eax, SYS_read
    syscall
    ret

sys_write:
    mov eax, SYS_write
    syscall
    ret

sys_openat:
    mov eax, SYS_openat
    mov r10, rcx
    syscall
    ret

sys_close:
    mov eax, SYS_close
    syscall
    ret

sys_mmap:
    mov eax, SYS_mmap
    mov r10, rcx
    syscall
    ret

sys_mprotect:
    mov eax, SYS_mprotect
    syscall
    ret

sys_munmap:
    mov eax, SYS_munmap
    syscall
    ret

sys_poll:
    mov eax, SYS_poll
    syscall
    ret

sys_socket:
    mov eax, SYS_socket
    syscall
    ret

sys_connect:
    mov eax, SYS_connect
    syscall
    ret

sys_accept:
    mov eax, SYS_accept
    syscall
    ret

sys_sendto:
    mov eax, SYS_sendto
    mov r10, rcx
    syscall
    ret

sys_recvfrom:
    mov eax, SYS_recvfrom
    mov r10, rcx
    syscall
    ret

sys_bind:
    mov eax, SYS_bind
    syscall
    ret

sys_listen:
    mov eax, SYS_listen
    syscall
    ret

sys_setsockopt:
    mov eax, SYS_setsockopt
    mov r10, rcx
    syscall
    ret

sys_shutdown:
    mov eax, SYS_shutdown
    syscall
    ret

sys_exit:
    mov eax, SYS_exit
    syscall
    hlt

sys_clock_gettime:
    mov eax, SYS_clock_gettime
    syscall
    ret

sys_getrandom:
    mov eax, SYS_getrandom
    syscall
    ret

sys_stat:
    mov eax, SYS_stat
    syscall
    ret

sys_fstat:
    mov eax, SYS_fstat
    syscall
    ret

sys_fcntl:
    mov eax, SYS_fcntl
    syscall
    ret

sys_nanosleep:
    mov eax, SYS_nanosleep
    syscall
    ret

sys_getpid:
    mov eax, SYS_getpid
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
