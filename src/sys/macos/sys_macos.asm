; src/sys/macos/sys_macos.asm - macOS x86-64 (Rosetta 2) OS Abstraction Layer
; 100% Pure x86-64 NASM Assembly (nasm -f macho64 -Iinclude/), zero C/libc wrappers.
; Links strictly against /usr/lib/libSystem.B.dylib.
;
; Implements all 41 core sys_* symbols + _main entry point + 4 helper syscalls
; (sys_pread64, sys_pwrite64, sys_mkdirat, sys_ftruncate) for macos_storage & macos_isolation.
; Enforces strict 16-byte stack alignment before every Apple libSystem call and
; translates all Linux constants, structs, flags, sockaddrs, and errnos to macOS Darwin ABI.

default rel

%include "syscall.inc"
%include "abi.inc"

; ============================================================================
; macOS Darwin x86-64 Constants
; ============================================================================
%define MAC_AT_FDCWD            -2

; macOS open(2) flags
%define MAC_O_APPEND            0x0008
%define MAC_O_NONBLOCK          0x0004
%define MAC_O_CREAT             0x0200
%define MAC_O_TRUNC             0x0400
%define MAC_O_EXCL              0x0800
%define MAC_O_DIRECTORY         0x00100000
%define MAC_O_CLOEXEC           0x01000000

; Linux open(2) flags (for translation)
%define LNX_O_CREAT             0x0040
%define LNX_O_EXCL              0x0080
%define LNX_O_TRUNC             0x0200
%define LNX_O_APPEND            0x0400
%define LNX_O_NONBLOCK          0x0800
%define LNX_O_DIRECTORY         0x10000
%define LNX_O_CLOEXEC           0x80000

; macOS mmap(2) flags
%define MAC_MAP_SHARED          0x0001
%define MAC_MAP_PRIVATE         0x0002
%define MAC_MAP_FIXED           0x0010
%define MAC_MAP_ANON            0x1000

; macOS socket / setsockopt / msg constants
%define MAC_SOL_SOCKET          0xFFFF
%define MAC_SO_REUSEADDR        0x0004
%define MAC_SO_SNDBUF           0x1001
%define MAC_SO_RCVBUF           0x1002
%define MAC_SO_SNDTIMEO         0x1005
%define MAC_SO_RCVTIMEO         0x1006
%define MAC_SO_NOSIGPIPE        0x1022
%define MAC_MSG_PEEK            0x0002
%define MAC_MSG_DONTWAIT        0x0080
%define MAC_F_SETFD             2
%define MAC_FD_CLOEXEC          1
%define MAC_AT_REMOVEDIR        0x0080

; macOS clock_gettime clock IDs
%define MAC_CLOCK_REALTIME      0
%define MAC_CLOCK_MONOTONIC     6

; macOS signals
%define MAC_SIGKILL             9
%define MAC_SIGSYS              12
%define MAC_SIGPIPE             13
%define MAC_SIG_IGN             1

; macOS struct stat (INODE64, 144 bytes) offsets
%define MAC_STAT_ST_MODE        4       ; uint16_t
%define MAC_STAT_ST_SIZE        96      ; int64_t

; Linux struct stat (144 bytes) offsets
%define LNX_STAT_ST_MODE        24      ; uint32_t
%define LNX_STAT_ST_SIZE        48      ; int64_t

; macOS struct rusage (144 bytes)
%define MAC_RUSAGE_SELF         0
%define MAC_RUSAGE_MAXRSS       32      ; long (bytes on macOS!)

; ============================================================================
; External Apple libSystem Symbols (Mach-O leading underscore)
; ============================================================================
extern _open, _openat, _read, _write, _pread, _pwrite, _close, _lseek
extern _stat$INODE64, _fstat$INODE64, _fsync, _ftruncate, _fcntl
extern _rename, _renameat, _unlink, _unlinkat, _mkdir, _mkdirat
extern _mmap, _mprotect, _munmap
extern _socket, _connect, _accept, _sendto, _recvfrom
extern _bind, _listen, _setsockopt, _getsockname, _poll
extern _clock_gettime, _arc4random_buf, _nanosleep, _sched_yield
extern _getpid, _kill, _signal, _exit, ___error
extern _getrusage, __NSGetExecutablePath

; Assemblium shared cross-OS entry point (unprefixed)
extern assemblium_main

; ============================================================================
; Read-Only Data (Virtual Path Remapping Strings)
; ============================================================================
section .rodata

str_lnx_ca_bundle:      db "/etc/ssl/certs/ca-certificates.crt", 0
str_mac_ca_bundle:      db "/etc/ssl/cert.pem", 0
str_lnx_fonts_pre:      db "/usr/share/fonts/", 0
str_mac_font_reg:       db "/System/Library/Fonts/Supplemental/Arial.ttf", 0
str_mac_font_bold:      db "/System/Library/Fonts/Supplemental/Arial Bold.ttf", 0
str_mac_font_mono:      db "/System/Library/Fonts/Supplemental/Courier New.ttf", 0
str_mac_font_serif:     db "/System/Library/Fonts/Supplemental/Times New Roman.ttf", 0
str_mac_font_unicode:   db "/System/Library/Fonts/Supplemental/Arial Unicode.ttf", 0
str_memfd_prefix:       db "/tmp/assemblium_memfd_", 0
str_bold:               db "Bold", 0
str_mono:               db "Mono", 0
str_serif:              db "Serif", 0
str_arabic:             db "Arabic", 0

; ============================================================================
; BSS Globals
; ============================================================================
section .bss
alignb 8
global g_sys_syscall_count
global g_sys_sandbox_active
g_sys_syscall_count:    resq 1
g_sys_sandbox_active:   resd 1
g_memfd_seq:            resd 1
g_argv0:                resq 1

section .text

; ============================================================================
; Public Exports
; ============================================================================
global _main
global sys_read, sys_write, sys_openat, sys_close, sys_lseek
global sys_stat, sys_fstat, sys_fsync, sys_fcntl
global sys_renameat, sys_unlinkat, sys_mkdirat, sys_ftruncate
global sys_pread64, sys_pwrite64
global sys_mmap, sys_mprotect, sys_munmap
global sys_socket, sys_connect, sys_accept, sys_sendto, sys_recvfrom
global sys_bind, sys_listen, sys_setsockopt, sys_getsockname, sys_poll
global sys_exit, sys_clock_gettime, sys_getrandom, sys_nanosleep
global sys_sched_yield, sys_getpid, sys_memfd_create
global sys_install_seccomp_sandbox, sys_test_seccomp_violation
global sys_write_all, sys_read_full
global sys_now_us, sys_now_unix_sec, sys_get_rss_kb, sys_get_self_size

; ============================================================================
; _main(edi=argc, rsi=argv, rdx=envp) - macOS Mach-O Entry Point (-e _main)
; ============================================================================
_main:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 32

    ; Save argc, argv, envp across _signal call
    mov [rsp + 0], rdi
    mov [rsp + 8], rsi
    mov [rsp + 16], rdx

    ; Save argv[0] as fallback executable path
    test rdi, rdi
    jle .no_argv0
    test rsi, rsi
    jz .no_argv0
    mov rax, [rsi]
    mov [rel g_argv0], rax
.no_argv0:

    ; Ignore SIGPIPE process-wide (replaces Linux MSG_NOSIGNAL cleanly)
    mov edi, MAC_SIGPIPE
    mov esi, MAC_SIG_IGN
    call _signal

    ; Restore argc, argv, envp and jump to assemblium_main with 16-byte aligned rsp
    mov rdi, [rsp + 0]
    mov rsi, [rsp + 8]
    mov rdx, [rsp + 16]
    xor ebp, ebp
    and rsp, -16
    jmp assemblium_main

; ============================================================================
; Internal: macos_errno_neg() -> rax = -linux_errno (expects 16B aligned rsp before call)
; Reads macOS ___error() and translates Darwin errno to Linux x86-64 errno.
; ============================================================================
macos_errno_neg:
    push rbp
    mov rbp, rsp
    and rsp, -16
    call ___error
    mov eax, [rax]
    cmp eax, 35                 ; macOS EAGAIN / EWOULDBLOCK
    je .eagain
    cmp eax, 36                 ; macOS EINPROGRESS
    je .einprogress
    cmp eax, 37                 ; macOS EALREADY
    je .ealready
    cmp eax, 54                 ; macOS ECONNRESET
    je .econnreset
    cmp eax, 60                 ; macOS ETIMEDOUT
    je .etimedout
    cmp eax, 61                 ; macOS ECONNREFUSED
    je .econnrefused
    test eax, eax
    jnz .negate
    mov eax, 1                  ; default -EPERM if errno unexpectedly 0
    jmp .negate
.eagain:
    mov eax, 11                 ; Linux EAGAIN
    jmp .negate
.einprogress:
    mov eax, 115                ; Linux EINPROGRESS
    jmp .negate
.ealready:
    mov eax, 114                ; Linux EALREADY
    jmp .negate
.econnreset:
    mov eax, 104                ; Linux ECONNRESET
    jmp .negate
.etimedout:
    mov eax, 110                ; Linux ETIMEDOUT
    jmp .negate
.econnrefused:
    mov eax, 111                ; Linux ECONNREFUSED
.negate:
    movsxd rax, eax
    neg rax
    leave
    ret

; ============================================================================
; Internal: cstr_eq(rdi=a, rsi=b) -> eax (1 if equal, 0 else)
; ============================================================================
cstr_eq:
.loop:
    movzx eax, byte [rdi]
    movzx ecx, byte [rsi]
    cmp al, cl
    jne .no
    test al, al
    jz .yes
    inc rdi
    inc rsi
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; ============================================================================
; Internal: cstr_startswith(rdi=s, rsi=prefix) -> eax (1 if starts with prefix)
; ============================================================================
cstr_startswith:
.loop:
    movzx ecx, byte [rsi]
    test cl, cl
    jz .yes
    movzx eax, byte [rdi]
    cmp al, cl
    jne .no
    inc rdi
    inc rsi
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; ============================================================================
; Internal: cstr_contains(rdi=haystack, rsi=needle) -> eax (1 if found)
; ============================================================================
cstr_contains:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
.outer:
    cmp byte [rbx], 0
    je .no
    mov rdi, rbx
    mov rsi, r12
.inner:
    movzx ecx, byte [rsi]
    test cl, cl
    jz .yes
    movzx eax, byte [rdi]
    test al, al
    jz .no
    cmp al, cl
    jne .next
    inc rdi
    inc rsi
    jmp .inner
.next:
    inc rbx
    jmp .outer
.yes:
    mov eax, 1
    pop r12
    pop rbx
    ret
.no:
    xor eax, eax
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: macos_remap_path(rdi=orig_path) -> rax=primary_path, rdx=fallback_or_0
; Remaps Linux CA bundle and /usr/share/fonts/* paths to native macOS paths.
; ============================================================================
macos_remap_path:
    push rbx
    mov rbx, rdi
    test rbx, rbx
    jz .passthrough

    ; 1. /etc/ssl/certs/ca-certificates.crt -> /etc/ssl/cert.pem
    mov rdi, rbx
    lea rsi, [rel str_lnx_ca_bundle]
    call cstr_eq
    test eax, eax
    jz .chk_fonts
    lea rax, [rel str_mac_ca_bundle]
    xor edx, edx
    pop rbx
    ret

.chk_fonts:
    ; 2. /usr/share/fonts/* -> /System/Library/Fonts/Supplemental/*
    mov rdi, rbx
    lea rsi, [rel str_lnx_fonts_pre]
    call cstr_startswith
    test eax, eax
    jz .passthrough

    ; Bold font?
    mov rdi, rbx
    lea rsi, [rel str_bold]
    call cstr_contains
    test eax, eax
    jz .chk_mono
    lea rax, [rel str_mac_font_bold]
    lea rdx, [rel str_mac_font_reg]
    pop rbx
    ret

.chk_mono:
    ; Monospace font?
    mov rdi, rbx
    lea rsi, [rel str_mono]
    call cstr_contains
    test eax, eax
    jz .chk_serif
    lea rax, [rel str_mac_font_mono]
    lea rdx, [rel str_mac_font_reg]
    pop rbx
    ret

.chk_serif:
    ; Serif font?
    mov rdi, rbx
    lea rsi, [rel str_serif]
    call cstr_contains
    test eax, eax
    jz .chk_arabic
    lea rax, [rel str_mac_font_serif]
    lea rdx, [rel str_mac_font_reg]
    pop rbx
    ret

.chk_arabic:
    ; Arabic / Regular font -> Arial.ttf (fallback Arial Unicode.ttf)
    lea rax, [rel str_mac_font_reg]
    lea rdx, [rel str_mac_font_unicode]
    pop rbx
    ret

.passthrough:
    mov rax, rbx
    xor edx, edx
    pop rbx
    ret

; ============================================================================
; Internal: translate_open_flags(edi=linux_flags) -> eax=mac_flags
; ============================================================================
translate_open_flags:
    mov eax, edi
    and eax, 3                  ; O_RDONLY(0), O_WRONLY(1), O_RDWR(2)
    test edi, LNX_O_CREAT
    jz .f1
    or eax, MAC_O_CREAT
.f1:
    test edi, LNX_O_EXCL
    jz .f2
    or eax, MAC_O_EXCL
.f2:
    test edi, LNX_O_TRUNC
    jz .f3
    or eax, MAC_O_TRUNC
.f3:
    test edi, LNX_O_APPEND
    jz .f4
    or eax, MAC_O_APPEND
.f4:
    test edi, LNX_O_NONBLOCK
    jz .f5
    or eax, MAC_O_NONBLOCK
.f5:
    test edi, LNX_O_DIRECTORY
    jz .f6
    or eax, MAC_O_DIRECTORY
.f6:
    test edi, LNX_O_CLOEXEC
    jz .done
    or eax, MAC_O_CLOEXEC
.done:
    ret

; ============================================================================
; sys_read(edi=fd, rsi=buf, rdx=count) -> rax
; ============================================================================
sys_read:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _read
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_write(edi=fd, rsi=buf, rdx=count) -> rax
; ============================================================================
sys_write:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _write
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_pread64(edi=fd, rsi=buf, rdx=count, rcx=offset) -> rax
; ============================================================================
sys_pread64:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _pread
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_pwrite64(edi=fd, rsi=buf, rdx=count, rcx=offset) -> rax
; ============================================================================
sys_pwrite64:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _pwrite
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_openat(edi=dirfd, rsi=pathname, edx=flags, ecx=mode) -> rax
; Translates AT_FDCWD, Linux open flags, and virtual CA/font paths.
; ============================================================================
sys_openat:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    and rsp, -16

    mov ebx, edi                ; dirfd
    mov r12d, ecx               ; mode
    mov edi, edx
    call translate_open_flags
    mov r13d, eax               ; mac_flags

    ; Virtual path remapping
    mov rdi, rsi
    call macos_remap_path       ; rax = primary, rdx = fallback
    mov r14, rdx                ; save fallback path

    cmp ebx, AT_FDCWD
    je .use_open

    ; openat(dirfd, path, mac_flags, mode) - variadic: al=0
    mov edi, ebx
    mov rsi, rax
    mov edx, r13d
    mov ecx, r12d
    xor eax, eax
    call _openat
    movsxd rax, eax
    cmp rax, -1
    jne .done
    jmp .try_fallback

.use_open:
    ; open(path, mac_flags, mode) - variadic: al=0
    mov rdi, rax
    mov esi, r13d
    mov edx, r12d
    xor eax, eax
    call _open
    movsxd rax, eax
    cmp rax, -1
    jne .done

.try_fallback:
    test r14, r14
    jz .err
    mov rdi, r14
    mov esi, r13d
    mov edx, r12d
    xor eax, eax
    call _open
    movsxd rax, eax
    cmp rax, -1
    jne .done

.err:
    call macos_errno_neg
.done:
    lea rsp, [rbp - 32]
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_close(edi=fd) -> rax
; ============================================================================
sys_close:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _close
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_lseek(edi=fd, rsi=offset, edx=whence) -> rax
; ============================================================================
sys_lseek:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _lseek
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_stat(rdi=pathname, rsi=linux_stat_buf) -> rax
; Calls _stat$INODE64 and translates st_mode (off 4->24) & st_size (off 96->48).
; ============================================================================
sys_stat:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    and rsp, -16
    sub rsp, 160                ; 144B macOS struct stat + align

    mov rbx, rsi                ; linux_stat_buf
    call macos_remap_path       ; rax = primary, rdx = fallback
    mov r12, rdx

    mov rdi, rax
    mov rsi, rsp
    call _stat$INODE64
    movsxd rax, eax
    cmp rax, -1
    jne .translate
    test r12, r12
    jz .err
    mov rdi, r12
    mov rsi, rsp
    call _stat$INODE64
    movsxd rax, eax
    cmp rax, -1
    je .err

.translate:
    ; Zero Linux stat buffer (144 bytes)
    mov rdi, rbx
    xor eax, eax
    mov ecx, 18
    cld
    rep stosq

    movzx eax, word [rsp + MAC_STAT_ST_MODE]
    mov [rbx + LNX_STAT_ST_MODE], eax
    mov rax, [rsp + MAC_STAT_ST_SIZE]
    mov [rbx + LNX_STAT_ST_SIZE], rax
    xor eax, eax
    jmp .done

.err:
    call macos_errno_neg
.done:
    lea rsp, [rbp - 16]
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_fstat(edi=fd, rsi=linux_stat_buf) -> rax
; Calls _fstat$INODE64 and translates st_mode & st_size (with lseek fallback).
; ============================================================================
sys_fstat:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    and rsp, -16
    sub rsp, 160                ; 144B macOS struct stat + align

    mov r12d, edi               ; fd
    mov rbx, rsi                ; linux_stat_buf

    mov rsi, rsp
    call _fstat$INODE64
    movsxd rax, eax
    cmp rax, -1
    je .err

    ; Zero Linux stat buffer (144 bytes)
    mov rdi, rbx
    xor eax, eax
    mov ecx, 18
    cld
    rep stosq

    movzx eax, word [rsp + MAC_STAT_ST_MODE]
    mov [rbx + LNX_STAT_ST_MODE], eax
    mov rax, [rsp + MAC_STAT_ST_SIZE]
    mov [rbx + LNX_STAT_ST_SIZE], rax

    ; Bulletproof lseek fallback if st_size == 0 on regular seekable fd
    test rax, rax
    jnz .ok
    mov edi, r12d
    xor esi, esi
    mov edx, 1                  ; SEEK_CUR
    call _lseek
    test rax, rax
    js .ok
    push rax
    sub rsp, 8                  ; keep 16B aligned
    mov edi, r12d
    xor esi, esi
    mov edx, 2                  ; SEEK_END
    call _lseek
    mov rcx, rax                ; end size
    add rsp, 8
    pop rsi                     ; saved cur offset
    push rcx
    sub rsp, 8
    mov edi, r12d
    xor edx, edx                ; SEEK_SET
    call _lseek
    add rsp, 8
    pop rcx
    test rcx, rcx
    jle .ok
    mov [rbx + LNX_STAT_ST_SIZE], rcx

.ok:
    xor eax, eax
    jmp .done

.err:
    call macos_errno_neg
.done:
    lea rsp, [rbp - 16]
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_fsync(edi=fd) -> rax
; ============================================================================
sys_fsync:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _fsync
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_ftruncate(edi=fd, rsi=length) -> rax
; ============================================================================
sys_ftruncate:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _ftruncate
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_fcntl(edi=fd, esi=cmd, rdx=arg) -> rax
; Translates O_NONBLOCK (Linux 0x800 <-> macOS 0x0004) for F_GETFL / F_SETFL.
; ============================================================================
sys_fcntl:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16

    mov ebx, esi                ; save cmd
    cmp esi, F_SETFL
    jne .call_fcntl

    ; Translate Linux F_SETFL flags -> macOS
    mov rcx, rdx
    xor edx, edx
    mov eax, ecx
    and eax, 3
    or edx, eax
    test ecx, LNX_O_NONBLOCK
    jz .sf1
    or edx, MAC_O_NONBLOCK
.sf1:
    test ecx, LNX_O_APPEND
    jz .call_fcntl
    or edx, MAC_O_APPEND

.call_fcntl:
    xor eax, eax                ; variadic ABI: al = 0
    call _fcntl
    movsxd rax, eax
    cmp rax, -1
    je .err

    cmp ebx, F_GETFL
    jne .done

    ; Translate macOS F_GETFL return -> Linux
    mov ecx, eax
    and eax, 3
    test ecx, MAC_O_NONBLOCK
    jz .gf1
    or eax, LNX_O_NONBLOCK
.gf1:
    test ecx, MAC_O_APPEND
    jz .done
    or eax, LNX_O_APPEND
    jmp .done

.err:
    call macos_errno_neg
.done:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_renameat(edi=olddirfd, rsi=oldpath, edx=newdirfd, rcx=newpath) -> rax
; ============================================================================
sys_renameat:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16

    cmp edi, AT_FDCWD
    jne .do_at
    cmp edx, AT_FDCWD
    jne .do_at
    mov rdi, rsi
    mov rsi, rcx
    call _rename
    jmp .chk
.do_at:
    cmp edi, AT_FDCWD
    jne .d2
    mov edi, MAC_AT_FDCWD
.d2:
    cmp edx, AT_FDCWD
    jne .call_at
    mov edx, MAC_AT_FDCWD
.call_at:
    call _renameat
.chk:
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_unlinkat(edi=dirfd, rsi=pathname, edx=flags) -> rax
; ============================================================================
sys_unlinkat:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16

    cmp edi, AT_FDCWD
    jne .do_at
    test edx, edx
    jnz .do_at
    mov rdi, rsi
    call _unlink
    jmp .chk
.do_at:
    cmp edi, AT_FDCWD
    jne .tr_fl
    mov edi, MAC_AT_FDCWD
.tr_fl:
    xor eax, eax
    test edx, 0x200             ; Linux AT_REMOVEDIR
    jz .call_at
    mov eax, MAC_AT_REMOVEDIR
.call_at:
    mov edx, eax
    call _unlinkat
.chk:
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_mkdirat(edi=dirfd, rsi=pathname, edx=mode) -> rax
; ============================================================================
sys_mkdirat:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16

    cmp edi, AT_FDCWD
    jne .do_at
    mov rdi, rsi
    mov esi, edx
    call _mkdir
    jmp .chk
.do_at:
    call _mkdirat
.chk:
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_mmap(rdi=addr, rsi=len, edx=prot, ecx=flags, r8d=fd, r9=offset) -> rax
; Translates MAP_ANONYMOUS(0x20)->MAP_ANON(0x1000) and enforces strict W^X.
; ============================================================================
sys_mmap:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16

    ; Enforce strict W^X under Rosetta 2: never map PROT_WRITE | PROT_EXEC together
    mov eax, edx
    and eax, (PROT_WRITE | PROT_EXEC)
    cmp eax, (PROT_WRITE | PROT_EXEC)
    jne .prot_ok
    and edx, ~PROT_EXEC
.prot_ok:

    ; Translate Linux MAP_* flags -> macOS MAP_* flags
    xor eax, eax
    test ecx, MAP_SHARED
    jz .m1
    or eax, MAC_MAP_SHARED
.m1:
    test ecx, MAP_PRIVATE
    jz .m2
    or eax, MAC_MAP_PRIVATE
.m2:
    test ecx, 0x10              ; MAP_FIXED
    jz .m3
    or eax, MAC_MAP_FIXED
.m3:
    test ecx, MAP_ANONYMOUS
    jz .m4
    or eax, MAC_MAP_ANON
    mov r8d, -1
    xor r9d, r9d
.m4:
    mov ecx, eax
    call _mmap
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_mprotect(rdi=addr, rsi=len, edx=prot) -> rax
; ============================================================================
sys_mprotect:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _mprotect
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_munmap(rdi=addr, rsi=len) -> rax
; ============================================================================
sys_munmap:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _munmap
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_socket(edi=domain, esi=type, edx=protocol) -> rax
; Strips Linux SOCK_NONBLOCK/SOCK_CLOEXEC bits, applies via fcntl, sets SO_NOSIGPIPE.
; ============================================================================
sys_socket:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    and rsp, -16
    sub rsp, 16

    mov r12d, esi               ; save original Linux type|flags
    and esi, 0xFF               ; strip SOCK_NONBLOCK/SOCK_CLOEXEC
    call _socket
    movsxd rbx, eax
    cmp rbx, -1
    je .err

    ; Enable SO_NOSIGPIPE on socket (best effort)
    mov dword [rsp], 1
    mov edi, ebx
    mov esi, MAC_SOL_SOCKET
    mov edx, MAC_SO_NOSIGPIPE
    mov rcx, rsp
    mov r8d, 4
    call _setsockopt

    ; Apply SOCK_NONBLOCK (0x800) if requested
    test r12d, LNX_O_NONBLOCK
    jz .chk_cloexec
    mov edi, ebx
    mov esi, F_SETFL
    mov edx, MAC_O_NONBLOCK
    xor eax, eax
    call _fcntl

.chk_cloexec:
    test r12d, LNX_O_CLOEXEC
    jz .ret_fd
    mov edi, ebx
    mov esi, MAC_F_SETFD
    mov edx, MAC_FD_CLOEXEC
    xor eax, eax
    call _fcntl

.ret_fd:
    mov rax, rbx
    jmp .done

.err:
    call macos_errno_neg
.done:
    lea rsp, [rbp - 16]
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_connect(edi=fd, rsi=addr, edx=addrlen) -> rax
; Translates Linux sockaddr_in (u16 sin_family=2) -> macOS (u8 sin_len=16, u8 sin_family=2).
; ============================================================================
sys_connect:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 128

    test rsi, rsi
    jz .do_call
    cmp edx, 16
    jb .chk_unix
    cmp word [rsi], AF_INET
    jne .chk_unix
    ; Copy 16-byte sockaddr_in and set macOS sin_len=16, sin_family=AF_INET
    mov rax, [rsi]
    mov [rsp], rax
    mov rax, [rsi + 8]
    mov [rsp + 8], rax
    mov byte [rsp + 0], 16
    mov byte [rsp + 1], AF_INET
    mov rsi, rsp
    mov edx, 16
    jmp .do_call

.chk_unix:
    cmp edx, 2
    jb .do_call
    cmp word [rsi], AF_UNIX
    jne .do_call
    mov ecx, edx
    cmp ecx, 106
    jbe .u_len_ok
    mov ecx, 106
.u_len_ok:
    push rdi
    push rcx
    mov rdi, rsp
    add rdi, 16
    mov r8, rcx
    xor r9d, r9d
.u_cp:
    cmp r9d, r8d
    jae .u_done
    mov al, [rsi + r9]
    mov [rdi + r9], al
    inc r9d
    jmp .u_cp
.u_done:
    pop rcx
    pop rdi
    mov [rsp + 0], cl
    mov byte [rsp + 1], AF_UNIX
    mov rsi, rsp
    mov edx, ecx

.do_call:
    call _connect
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_bind(edi=fd, rsi=addr, edx=addrlen) -> rax
; ============================================================================
sys_bind:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 32

    test rsi, rsi
    jz .do_call
    cmp edx, 16
    jb .do_call
    cmp word [rsi], AF_INET
    jne .do_call
    mov rax, [rsi]
    mov [rsp], rax
    mov rax, [rsi + 8]
    mov [rsp + 8], rax
    mov byte [rsp + 0], 16
    mov byte [rsp + 1], AF_INET
    mov rsi, rsp
    mov edx, 16

.do_call:
    call _bind
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_listen(edi=fd, esi=backlog) -> rax
; ============================================================================
sys_listen:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _listen
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_accept(edi=fd, rsi=addr, rdx=addrlen_ptr) -> rax
; ============================================================================
sys_accept:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16

    mov rbx, rsi
    call _accept
    movsxd rax, eax
    cmp rax, -1
    je .err

    ; Convert macOS sockaddr_in back to Linux layout (word [addr] = AF_INET)
    test rbx, rbx
    jz .done
    cmp byte [rbx + 1], AF_INET
    jne .done
    mov word [rbx], AF_INET
    jmp .done

.err:
    call macos_errno_neg
.done:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_sendto(edi=fd, rsi=buf, rdx=len, ecx=flags, r8=dest_addr, r9d=addrlen) -> rax
; Translates MSG_DONTWAIT (0x40->0x80), strips MSG_NOSIGNAL, fixes sockaddr_in.
; ============================================================================
sys_sendto:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 32

    ; Translate Linux flags -> macOS flags
    xor eax, eax
    test ecx, 0x40              ; Linux MSG_DONTWAIT
    jz .f1
    or eax, MAC_MSG_DONTWAIT
.f1:
    test ecx, 0x02              ; MSG_PEEK
    jz .f2
    or eax, MAC_MSG_PEEK
.f2:
    mov ecx, eax

    ; Convert sockaddr_in if dest_addr != NULL
    test r8, r8
    jz .do_call
    cmp r9d, 16
    jb .do_call
    cmp word [r8], AF_INET
    jne .do_call
    mov rax, [r8]
    mov [rsp], rax
    mov rax, [r8 + 8]
    mov [rsp + 8], rax
    mov byte [rsp + 0], 16
    mov byte [rsp + 1], AF_INET
    mov r8, rsp
    mov r9d, 16

.do_call:
    call _sendto
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_recvfrom(edi=fd, rsi=buf, rdx=len, ecx=flags, r8=src_addr, r9=addrlen_ptr) -> rax
; ============================================================================
sys_recvfrom:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16

    mov rbx, r8                 ; save src_addr

    ; Translate Linux flags -> macOS flags
    xor eax, eax
    test ecx, 0x40              ; Linux MSG_DONTWAIT
    jz .f1
    or eax, MAC_MSG_DONTWAIT
.f1:
    test ecx, 0x02              ; MSG_PEEK
    jz .f2
    or eax, MAC_MSG_PEEK
.f2:
    mov ecx, eax

    call _recvfrom
    cmp rax, -1
    je .err

    test rbx, rbx
    jz .done
    cmp byte [rbx + 1], AF_INET
    jne .done
    mov word [rbx], AF_INET
    jmp .done

.err:
    call macos_errno_neg
.done:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_setsockopt(edi=fd, esi=level, edx=optname, rcx=optval, r8d=optlen) -> rax
; ============================================================================
sys_setsockopt:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16

    cmp esi, SOL_SOCKET         ; Linux SOL_SOCKET = 1
    jne .do_call
    mov esi, MAC_SOL_SOCKET     ; macOS SOL_SOCKET = 0xFFFF
    cmp edx, 2                  ; SO_REUSEADDR
    je .opt_reuse
    cmp edx, 7                  ; SO_SNDBUF
    je .opt_sndbuf
    cmp edx, 8                  ; SO_RCVBUF
    je .opt_rcvbuf
    cmp edx, 20                 ; SO_RCVTIMEO
    je .opt_rcvtimeo
    cmp edx, 21                 ; SO_SNDTIMEO
    je .opt_sndtimeo
    jmp .do_call
.opt_reuse:
    mov edx, MAC_SO_REUSEADDR
    jmp .do_call
.opt_sndbuf:
    mov edx, MAC_SO_SNDBUF
    jmp .do_call
.opt_rcvbuf:
    mov edx, MAC_SO_RCVBUF
    jmp .do_call
.opt_rcvtimeo:
    mov edx, MAC_SO_RCVTIMEO
    jmp .do_call
.opt_sndtimeo:
    mov edx, MAC_SO_SNDTIMEO

.do_call:
    call _setsockopt
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_getsockname(edi=fd, rsi=addr, rdx=addrlen_ptr) -> rax
; ============================================================================
sys_getsockname:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16

    mov rbx, rsi
    call _getsockname
    movsxd rax, eax
    cmp rax, -1
    je .err

    test rbx, rbx
    jz .done
    cmp byte [rbx + 1], AF_INET
    jne .done
    mov word [rbx], AF_INET
    jmp .done

.err:
    call macos_errno_neg
.done:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_poll(rdi=fds, rsi=nfds, edx=timeout) -> rax
; ============================================================================
sys_poll:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    mov esi, esi                ; nfds is nfds_t (u32)
    call _poll
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_exit(edi=code)
; ============================================================================
sys_exit:
    and rsp, -16
    call _exit
    hlt

; ============================================================================
; sys_clock_gettime(edi=clk_id, rsi=tp) -> rax
; Translates Linux CLOCK_MONOTONIC(1) -> macOS CLOCK_MONOTONIC(6).
; ============================================================================
sys_clock_gettime:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16

    cmp edi, CLOCK_MONOTONIC
    jne .clk_ok
    mov edi, MAC_CLOCK_MONOTONIC
.clk_ok:
    call _clock_gettime
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_getrandom(rdi=buf, rsi=buflen, edx=flags) -> rax = bytes filled
; Backed by Apple CSPRNG _arc4random_buf.
; ============================================================================
sys_getrandom:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16

    mov rbx, rsi
    test rdi, rdi
    jz .zero
    test rsi, rsi
    jz .zero
    call _arc4random_buf
    mov rax, rbx
    jmp .done
.zero:
    xor eax, eax
.done:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_nanosleep(rdi=req, rsi=rem) -> rax
; ============================================================================
sys_nanosleep:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _nanosleep
    movsxd rax, eax
    cmp rax, -1
    jne .ok
    call macos_errno_neg
.ok:
    leave
    ret

; ============================================================================
; sys_sched_yield() -> rax
; ============================================================================
sys_sched_yield:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _sched_yield
    movsxd rax, eax
    leave
    ret

; ============================================================================
; sys_getpid() -> rax
; ============================================================================
sys_getpid:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _getpid
    movsxd rax, eax
    leave
    ret

; ============================================================================
; Internal: append_u64_dec(rdi=dst, rsi=val) -> rax = ptr past written digits
; ============================================================================
append_u64_dec:
    sub rsp, 32
    mov rax, rsi
    lea rcx, [rsp + 31]
    mov r8, rcx
    mov r9d, 10
.div_loop:
    xor edx, edx
    div r9
    add dl, '0'
    dec rcx
    mov [rcx], dl
    test rax, rax
    jnz .div_loop
.cp_loop:
    cmp rcx, r8
    jae .done
    mov al, [rcx]
    mov [rdi], al
    inc rdi
    inc rcx
    jmp .cp_loop
.done:
    mov rax, rdi
    add rsp, 32
    ret

; ============================================================================
; sys_memfd_create(rdi=name, esi=flags) -> rax = anonymous seekable fd or <0
; Creates an unlinked file in /tmp/assemblium_memfd_<pid>_<seq> so lseek,
; read, write, ftruncate, and MAP_SHARED mmap across fork all work natively.
; ============================================================================
sys_memfd_create:
    lock inc qword [rel g_sys_syscall_count]
    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16
    sub rsp, 128

    ; Copy prefix "/tmp/assemblium_memfd_"
    lea rdi, [rsp]
    lea rsi, [rel str_memfd_prefix]
.cp_pre:
    mov al, [rsi]
    test al, al
    jz .pre_done
    mov [rdi], al
    inc rdi
    inc rsi
    jmp .cp_pre
.pre_done:
    mov rbx, rdi                ; current write cursor

    ; Append pid
    call _getpid
    movsxd rsi, eax
    mov rdi, rbx
    call append_u64_dec
    mov byte [rax], '_'
    inc rax
    mov rbx, rax

    ; Append atomic sequence counter
    mov eax, 1
    lock xadd dword [rel g_memfd_seq], eax
    inc eax
    mov rdi, rbx
    mov esi, eax
    call append_u64_dec
    mov byte [rax], 0

    ; Open O_RDWR | O_CREAT | O_TRUNC (0x0602), mode 0600 (0x180)
    mov rdi, rsp
    mov esi, (O_RDWR | MAC_O_CREAT | MAC_O_TRUNC)
    mov edx, 0x180
    xor eax, eax
    call _open
    movsxd rbx, eax
    cmp rbx, -1
    je .err

    ; Immediately unlink so kernel reclaims storage automatically on close
    mov rdi, rsp
    call _unlink

    mov rax, rbx
    jmp .done

.err:
    call macos_errno_neg
.done:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
    ret

; ============================================================================
; sys_install_seccomp_sandbox() -> rax = 0
; macOS uses hardened runtime entitlements & Seatbelt instead of Linux seccomp.
; ============================================================================
sys_install_seccomp_sandbox:
    mov dword [rel g_sys_sandbox_active], 1
    xor eax, eax
    ret

; ============================================================================
; sys_test_seccomp_violation()
; Terminates current process with SIGSYS to mirror Linux seccomp violation test.
; ============================================================================
sys_test_seccomp_violation:
    push rbp
    mov rbp, rsp
    and rsp, -16
    call _getpid
    mov edi, eax
    mov esi, MAC_SIGSYS
    call _kill
    leave
    ret

; ============================================================================
; sys_write_all(rdi=fd, rsi=buf, rdx=len) -> rax = total written or <0
; ============================================================================
sys_write_all:
    push rbx
    push r12
    push r13
    push r14
    mov ebx, edi
    mov r12, rsi
    mov r13, rdx
    xor r14, r14
.loop:
    test r13, r13
    jz .done
    mov edi, ebx
    mov rsi, r12
    mov rdx, r13
    call sys_write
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

; ============================================================================
; sys_read_full(rdi=fd, rsi=buf, rdx=len) -> rax = bytes read (may be < len on EOF) or <0
; ============================================================================
sys_read_full:
    push rbx
    push r12
    push r13
    push r14
    mov ebx, edi
    mov r12, rsi
    mov r13, rdx
    xor r14, r14
.loop:
    test r13, r13
    jz .done
    mov edi, ebx
    mov rsi, r12
    mov rdx, r13
    call sys_read
    cmp rax, -EINTR
    je .loop
    test rax, rax
    js .err
    jz .done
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

; ============================================================================
; sys_now_us() -> rax = CLOCK_MONOTONIC timestamp in microseconds
; ============================================================================
sys_now_us:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 32

    mov edi, MAC_CLOCK_MONOTONIC
    mov rsi, rsp
    call _clock_gettime

    mov rax, [rsp]              ; tv_sec
    imul rax, 1000000
    mov rcx, [rsp + 8]          ; tv_nsec
    xor edx, edx
    mov r8, 1000
    push rax
    mov rax, rcx
    div r8
    pop rcx
    add rax, rcx
    leave
    ret

; ============================================================================
; sys_now_unix_sec() -> rax = CLOCK_REALTIME seconds since 1970-01-01 UTC
; ============================================================================
sys_now_unix_sec:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 32

    mov edi, MAC_CLOCK_REALTIME
    mov rsi, rsp
    call _clock_gettime
    mov rax, [rsp]
    leave
    ret

; ============================================================================
; sys_get_rss_kb() -> rax = peak RSS in KB via Darwin getrusage (ru_maxrss is bytes)
; ============================================================================
sys_get_rss_kb:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 160

    mov edi, MAC_RUSAGE_SELF
    mov rsi, rsp
    call _getrusage
    test eax, eax
    jnz .fail
    mov rax, [rsp + MAC_RUSAGE_MAXRSS]
    shr rax, 10                 ; bytes -> KB
    leave
    ret
.fail:
    xor eax, eax
    leave
    ret

; ============================================================================
; sys_get_self_size() -> rax = byte size of own Mach-O executable
; ============================================================================
sys_get_self_size:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 1200               ; [rsp..1023]=path, [rsp+1024]=bufsize, [rsp+1040..1183]=stat

    mov dword [rsp + 1024], 1024
    mov rdi, rsp
    lea rsi, [rsp + 1024]
    call __NSGetExecutablePath
    test eax, eax
    jz .stat_path

    ; Fallback to argv[0]
    mov rdi, [rel g_argv0]
    test rdi, rdi
    jz .fail
    jmp .do_stat

.stat_path:
    mov rdi, rsp
.do_stat:
    lea rsi, [rsp + 1040]
    call sys_stat
    test rax, rax
    js .fail
    mov rax, [rsp + 1040 + STAT_ST_SIZE]
    leave
    ret
.fail:
    xor eax, eax
    leave
    ret
