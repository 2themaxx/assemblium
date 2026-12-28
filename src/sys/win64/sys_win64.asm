; src/sys/win64/sys_win64.asm - Native Windows x64 OS Syscall & Entry Layer
; Assemblium v0.9.0 - 100% Pure x86-64 NASM Assembly (zero C, zero msvcrt/ucrt)
;
; Links strictly against standard Windows OS DLL import libraries:
;   kernel32.lib, ws2_32.lib, bcrypt.lib, crypt32.lib
;
; Features:
;   - Native _start entry point parsing GetCommandLineA -> argc/argv & WSAStartup
;   - 512-slot Virtual FD table unifying Win32 HANDLEs, Winsock SOCKETs, and memfds
;   - Strict W^X VirtualAlloc/VirtualProtect (NEVER PAGE_EXECUTE_READWRITE!)
;   - Live Windows Root CA Store (CertOpenSystemStoreA("ROOT")) -> virtual PEM bundle
;   - Virtual /etc/resolv.conf & /usr/share/fonts/* -> C:\Windows\Fonts\*.ttf remapping
;   - Complete Winsock2 translation (WSAPoll, ioctlsocket FIONBIO, setsockopt, errno)

%include "syscall.inc"
%include "abi.inc"
%include "src/sys/win64/abi_win64.inc"

; ----------------------------------------------------------------------------
; Core Entry Point (System V AMD64)
; ----------------------------------------------------------------------------
extern assemblium_main

; ----------------------------------------------------------------------------
; Windows OS DLL Imports (Microsoft x64 ABI)
; ----------------------------------------------------------------------------
; kernel32.lib
extern ExitProcess
extern GetCommandLineA
extern GetStdHandle
extern GetCurrentProcess
extern GetCurrentProcessId
extern GetModuleFileNameA
extern VirtualAlloc
extern VirtualProtect
extern VirtualFree
extern FlushInstructionCache
extern CreateFileA
extern ReadFile
extern WriteFile
extern CloseHandle
extern SetFilePointerEx
extern GetFileSizeEx
extern GetFileAttributesExA
extern FlushFileBuffers
extern MoveFileExA
extern DeleteFileA
extern RemoveDirectoryA
extern QueryPerformanceCounter
extern QueryPerformanceFrequency
extern GetSystemTimeAsFileTime
extern Sleep
extern SwitchToThread
extern K32GetProcessMemoryInfo

; ws2_32.lib
extern WSAStartup
extern WSAGetLastError
extern WSAPoll
extern socket
extern connect
extern accept
extern bind
extern listen
extern send
extern recv
extern sendto
extern recvfrom
extern setsockopt
extern getsockname
extern ioctlsocket
extern closesocket

; bcrypt.lib
extern BCryptGenRandom

; crypt32.lib
extern CertOpenSystemStoreA
extern CertEnumCertificatesInStore
extern CertCloseStore

; ----------------------------------------------------------------------------
; Win32 / Winsock Constants
; ----------------------------------------------------------------------------
%define STD_INPUT_HANDLE        -10
%define STD_OUTPUT_HANDLE       -11
%define STD_ERROR_HANDLE        -12

%define INVALID_HANDLE_VALUE    -1
%define INVALID_SOCKET_VAL      -1
%define SOCKET_ERROR_VAL        -1

%define GENERIC_READ            0x80000000
%define GENERIC_WRITE           0x40000000
%define FILE_SHARE_ALL          7
%define CREATE_ALWAYS           2
%define OPEN_EXISTING           3
%define OPEN_ALWAYS             4
%define TRUNCATE_EXISTING       5
%define FILE_ATTRIBUTE_NORMAL   0x80
%define FILE_ATTRIBUTE_DIR      0x10
%define MOVEFILE_REPLACE_EXIST  1

%define MEM_COMMIT              0x1000
%define MEM_RESERVE             0x2000
%define MEM_RELEASE             0x8000
%define PAGE_NOACCESS           0x01
%define PAGE_READONLY           0x02
%define PAGE_READWRITE          0x04
%define PAGE_EXECUTE_READ       0x20

%define BCRYPT_SYS_RNG          2

%define WIN_SOL_SOCKET          0xFFFF
%define WIN_SO_REUSEADDR        0x0004
%define WIN_SO_SNDBUF           0x1001
%define WIN_SO_RCVBUF           0x1002
%define WIN_SO_SNDTIMEO         0x1005
%define WIN_SO_RCVTIMEO         0x1006
%define WIN_FIONBIO             0x8004667E

%define WIN_POLLERR             0x0001
%define WIN_POLLHUP             0x0002
%define WIN_POLLNVAL            0x0004
%define WIN_POLLWRNORM          0x0010
%define WIN_POLLRDNORM          0x0100
%define WIN_POLLRDBAND          0x0200

%define WSAEINTR                10004
%define WSAEWOULDBLOCK          10035
%define WSAEINPROGRESS          10036
%define WSAECONNRESET           10054
%define WSAETIMEDOUT            10060
%define WSAECONNREFUSED         10061

%define LINUX_MSG_DONTWAIT      0x40
%define LINUX_SO_SNDBUF         7
%define LINUX_SO_RCVBUF         8
%define LINUX_SO_RCVTIMEO       20
%define LINUX_SO_SNDTIMEO       21
%define STAT_ST_MODE            24

; Virtual FD Table (512 slots x 64 bytes = 32 KB)
%define VFD_MAX                 512
%define VFD_SIZE                64
%define VFD_TYPE                0       ; dword: 0=free, 1=FILE, 2=SOCKET, 3=MEMBUF
%define VFD_FLAGS               4       ; dword: bit0=NONBLOCK, bit1=OWNED_MEM, bit2=WRITABLE
%define VFD_HANDLE              8       ; qword: HANDLE / SOCKET / buf_ptr
%define VFD_POS                 16      ; qword: current offset (MEMBUF)
%define VFD_LEN                 24      ; qword: valid bytes (MEMBUF)
%define VFD_CAP                 32      ; qword: allocated capacity (MEMBUF)

%define VFD_NONE                0
%define VFD_FILE                1
%define VFD_SOCKET              2
%define VFD_MEMBUF              3

%define VFD_FL_NONBLOCK         1
%define VFD_FL_OWNED_MEM        2
%define VFD_FL_WRITABLE         4

%define CA_PEM_BUF_CAP          (2 * 1024 * 1024)
%define MEMFD_INIT_CAP          (256 * 1024)
%define MAX_ARGV                64
%define ARGBUF_CAP              8192

section .rodata

str_ca_bundle_path:     db "/etc/ssl/certs/ca-certificates.crt", 0
str_resolv_path:        db "/etc/resolv.conf", 0
str_fonts_prefix:       db "/usr/share/fonts/", 0
str_resolv_content:     db "nameserver 1.1.1.1", 10, "nameserver 8.8.8.8", 10
STR_RESOLV_LEN          equ ($ - str_resolv_content)

str_store_root:         db "ROOT", 0
str_pem_begin:          db "-----BEGIN CERTIFICATE-----", 10
STR_PEM_BEGIN_LEN       equ ($ - str_pem_begin)
str_pem_end:            db 10, "-----END CERTIFICATE-----", 10
STR_PEM_END_LEN         equ ($ - str_pem_end)
b64_table:              db "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

str_win_font_reg1:      db "C:\Windows\Fonts\segoeui.ttf", 0
str_win_font_reg2:      db "C:\Windows\Fonts\arial.ttf", 0
str_win_font_bold1:     db "C:\Windows\Fonts\segoeuib.ttf", 0
str_win_font_bold2:     db "C:\Windows\Fonts\arialbd.ttf", 0
str_win_font_mono1:     db "C:\Windows\Fonts\consola.ttf", 0
str_win_font_mono2:     db "C:\Windows\Fonts\cour.ttf", 0

section .bss
alignb 16
global g_sys_syscall_count, g_sys_sandbox_active
g_sys_syscall_count:    resq 1
g_sys_sandbox_active:   resd 1
                        resd 1
g_qpc_freq:             resq 1
g_ca_pem_ptr:           resq 1
g_ca_pem_len:           resq 1
g_ca_loaded:            resd 1
                        resd 1

alignb 64
g_vfd_table:            resb (VFD_MAX * VFD_SIZE)

alignb 16
g_argv:                 resq (MAX_ARGV + 1)
g_arg_buf:              resb ARGBUF_CAP

section .text

global _start
global sys_read, sys_write, sys_openat, sys_close, sys_lseek
global sys_stat, sys_fstat, sys_fsync, sys_fcntl, sys_renameat, sys_unlinkat
global sys_mmap, sys_mprotect, sys_munmap
global sys_socket, sys_connect, sys_accept, sys_sendto, sys_recvfrom
global sys_bind, sys_listen, sys_setsockopt, sys_getsockname, sys_poll
global sys_exit, sys_clock_gettime, sys_getrandom, sys_nanosleep
global sys_sched_yield, sys_getpid, sys_memfd_create
global sys_install_seccomp_sandbox, sys_test_seccomp_violation
global sys_write_all, sys_read_full
global sys_now_us, sys_now_unix_sec, sys_get_rss_kb, sys_get_self_size

; ============================================================================
; _start - Windows x64 PE Console Entry Point (zero CRT)
; ============================================================================
_start:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 448                ; 408B WSADATA + 32B shadow + pad

    ; 1. Initialize QPC frequency
    lea rcx, [rel g_qpc_freq]
    WIN64_CALL QueryPerformanceFrequency
    cmp qword [rel g_qpc_freq], 0
    jne .qpc_ok
    mov qword [rel g_qpc_freq], 10000000
.qpc_ok:

    ; 2. Initialize stdin(0), stdout(1), stderr(2) in virtual FD table
    lea rbx, [rel g_vfd_table]

    mov ecx, STD_INPUT_HANDLE
    WIN64_CALL GetStdHandle
    mov dword [rbx + 0*VFD_SIZE + VFD_TYPE], VFD_FILE
    mov [rbx + 0*VFD_SIZE + VFD_HANDLE], rax

    mov ecx, STD_OUTPUT_HANDLE
    WIN64_CALL GetStdHandle
    mov dword [rbx + 1*VFD_SIZE + VFD_TYPE], VFD_FILE
    mov [rbx + 1*VFD_SIZE + VFD_HANDLE], rax

    mov ecx, STD_ERROR_HANDLE
    WIN64_CALL GetStdHandle
    mov dword [rbx + 2*VFD_SIZE + VFD_TYPE], VFD_FILE
    mov [rbx + 2*VFD_SIZE + VFD_HANDLE], rax

    ; 3. Initialize Winsock 2.2
    mov ecx, 0x0202
    lea rdx, [rsp + 32]         ; &wsadata (408 bytes)
    WIN64_CALL WSAStartup

    ; 4. Parse GetCommandLineA() into clean argc / argv[]
    WIN64_CALL GetCommandLineA
    mov rsi, rax                ; cmdline ptr
    lea rdi, [rel g_arg_buf]
    lea r12, [rel g_argv]
    xor r13d, r13d              ; argc = 0
    lea r14, [rel g_arg_buf + ARGBUF_CAP - 2]

    test rsi, rsi
    jz .args_ready

.skip_ws:
    movzx eax, byte [rsi]
    test al, al
    jz .args_ready
    cmp al, ' '
    je .ws_next
    cmp al, 9
    je .ws_next
    jmp .parse_arg
.ws_next:
    inc rsi
    jmp .skip_ws

.parse_arg:
    cmp r13d, MAX_ARGV
    jae .args_ready
    cmp rdi, r14
    jae .args_ready
    mov [r12 + r13*8], rdi      ; argv[argc] = dst_ptr
    inc r13d
    xor ecx, ecx                ; in_quotes = 0

.arg_char:
    movzx eax, byte [rsi]
    test al, al
    jz .arg_end
    cmp al, '"'
    jne .not_quote
    xor ecx, 1
    inc rsi
    jmp .arg_char
.not_quote:
    test ecx, ecx
    jnz .store_char
    cmp al, ' '
    je .arg_end
    cmp al, 9
    je .arg_end
.store_char:
    cmp rdi, r14
    jae .skip_char
    mov [rdi], al
    inc rdi
.skip_char:
    inc rsi
    jmp .arg_char

.arg_end:
    mov byte [rdi], 0
    inc rdi
    jmp .skip_ws

.args_ready:
    mov qword [r12 + r13*8], 0  ; argv[argc] = NULL

    ; 5. Invoke Assemblium cross-OS entry point (System V AMD64 ABI)
    mov rdi, r13                ; argc
    mov rsi, r12                ; argv
    xor edx, edx                ; envp = NULL
    call assemblium_main

    ; 6. Exit cleanly
    mov ecx, eax
    WIN64_CALL ExitProcess
    hlt

; ============================================================================
; Internal Helpers: VFD allocation & lookup
; ============================================================================
; vfd_alloc() -> eax = fd (3..511) or -24 (-EMFILE)
vfd_alloc:
    lea rcx, [rel g_vfd_table]
    mov eax, 3
.loop:
    cmp eax, VFD_MAX
    jae .full
    mov rdx, rax
    shl rdx, 6
    cmp dword [rcx + rdx + VFD_TYPE], VFD_NONE
    je .found
    inc eax
    jmp .loop
.found:
    mov dword [rcx + rdx + VFD_FLAGS], 0
    mov qword [rcx + rdx + VFD_HANDLE], 0
    mov qword [rcx + rdx + VFD_POS], 0
    mov qword [rcx + rdx + VFD_LEN], 0
    mov qword [rcx + rdx + VFD_CAP], 0
    ret
.full:
    mov rax, -24
    ret

; vfd_ptr(edi=fd) -> rax = VfdEntry* or 0 if invalid/closed
vfd_ptr:
    cmp edi, VFD_MAX
    jae .bad
    mov eax, edi
    shl rax, 6
    lea rcx, [rel g_vfd_table]
    add rax, rcx
    cmp dword [rax + VFD_TYPE], VFD_NONE
    je .bad
    ret
.bad:
    xor eax, eax
    ret

; wsa_err_to_errno() -> rax = negative Linux errno
wsa_err_to_errno:
    WIN64_CALL WSAGetLastError
    cmp eax, WSAEWOULDBLOCK
    je .eagain
    cmp eax, WSAEINPROGRESS
    je .einprog
    cmp eax, WSAEINTR
    je .eintr
    cmp eax, WSAECONNREFUSED
    je .econnref
    cmp eax, WSAECONNRESET
    je .econnrst
    cmp eax, WSAETIMEDOUT
    je .etimedout
    mov rax, -5
    ret
.eagain:
    mov rax, -EAGAIN
    ret
.einprog:
    mov rax, -EINPROGRESS
    ret
.eintr:
    mov rax, -EINTR
    ret
.econnref:
    mov rax, -111
    ret
.econnrst:
    mov rax, -104
    ret
.etimedout:
    mov rax, -110
    ret

; local_cstr_eq(rdi=a, rsi=b) -> eax = 1 if equal, 0 otherwise
local_cstr_eq:
    xor ecx, ecx
.loop:
    mov al, [rdi + rcx]
    mov dl, [rsi + rcx]
    cmp al, dl
    jne .no
    test al, al
    jz .yes
    inc ecx
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; local_has_prefix(rdi=str, rsi=prefix) -> eax = 1 if str starts with prefix
local_has_prefix:
    xor ecx, ecx
.loop:
    mov dl, [rsi + rcx]
    test dl, dl
    jz .yes
    cmp byte [rdi + rcx], dl
    jne .no
    inc ecx
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; local_contains_ci4(rdi=str, esi=4-byte lowercase pattern e.g. 'bold' or 'mono') -> eax=1/0
local_contains_ci4:
    mov r8, rdi
.scan:
    cmp byte [r8], 0
    je .no
    cmp byte [r8 + 1], 0
    je .no
    cmp byte [r8 + 2], 0
    je .no
    cmp byte [r8 + 3], 0
    je .no
    mov eax, [r8]
    or eax, 0x20202020
    cmp eax, esi
    je .yes
    inc r8
    jmp .scan
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; win64_norm_path(rdi=src_cstr, rsi=dst_512)
; Strips leading '/' before drive letter (e.g. /C:/foo -> C:\foo) and converts '/' -> '\'.
win64_norm_path:
    test rdi, rdi
    jz .empty
    ; Check /X:/ pattern
    cmp byte [rdi], '/'
    jne .copy
    movzx eax, byte [rdi + 1]
    or al, 0x20
    cmp al, 'a'
    jb .copy
    cmp al, 'z'
    ja .copy
    cmp byte [rdi + 2], ':'
    jne .copy
    inc rdi
.copy:
    xor ecx, ecx
.loop:
    cmp ecx, 511
    jae .term
    mov al, [rdi + rcx]
    test al, al
    jz .term
    cmp al, '/'
    jne .put
    mov al, '\'
.put:
    mov [rsi + rcx], al
    inc ecx
    jmp .loop
.term:
    mov byte [rsi + rcx], 0
    ret
.empty:
    mov byte [rsi], 0
    ret

; ============================================================================
; Internal: win64_load_root_cas() -> rax = 0 ok (g_ca_pem_ptr/len populated), -1 err
; Enumerates Windows "ROOT" Certificate Store via crypt32.dll and Base64-encodes
; all ASN.1 DER certs into a cached PEM bundle for Assemblium's pure-ASM X.509 verifier.
; ============================================================================
win64_load_root_cas:
    cmp dword [rel g_ca_loaded], 0
    je .do_load
    cmp qword [rel g_ca_pem_len], 0
    je .fail_fast
    xor eax, eax
    ret
.fail_fast:
    mov rax, -1
    ret

.do_load:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov dword [rel g_ca_loaded], 1

    ; Allocate 2 MB PEM cache buffer
    xor ecx, ecx
    mov edx, CA_PEM_BUF_CAP
    mov r8d, (MEM_COMMIT | MEM_RESERVE)
    mov r9d, PAGE_READWRITE
    WIN64_CALL VirtualAlloc
    test rax, rax
    jz .err
    mov [rel g_ca_pem_ptr], rax
    mov r12, rax                ; out_base
    xor r13, r13                ; out_pos = 0

    ; hStore = CertOpenSystemStoreA(0, "ROOT")
    xor ecx, ecx
    lea rdx, [rel str_store_root]
    WIN64_CALL CertOpenSystemStoreA
    test rax, rax
    jz .err
    mov rbx, rax                ; hStore
    xor r14, r14                ; pCertContext = NULL

.cert_loop:
    mov rcx, rbx
    mov rdx, r14
    WIN64_CALL CertEnumCertificatesInStore
    test rax, rax
    jz .enum_done
    mov r14, rax                ; pCertContext

    ; Check X509_ASN_ENCODING (bit 0) and valid pbCertEncoded / cbCertEncoded
    test dword [r14 + 0], 1
    jz .cert_loop
    mov rsi, [r14 + 8]          ; pbCertEncoded
    mov r15d, [r14 + 16]        ; cbCertEncoded
    test rsi, rsi
    jz .cert_loop
    test r15d, r15d
    jz .cert_loop

    ; Estimate PEM size <= cb*2 + 128; ensure buffer space
    mov rax, r15
    shl rax, 1
    add rax, 128
    add rax, r13
    cmp rax, CA_PEM_BUF_CAP
    jae .cert_loop

    ; Append "-----BEGIN CERTIFICATE-----\n"
    lea rdi, [r12 + r13]
    lea rdx, [rel str_pem_begin]
    xor ecx, ecx
.cp_beg:
    mov al, [rdx + rcx]
    mov [rdi + rcx], al
    inc ecx
    cmp ecx, STR_PEM_BEGIN_LEN
    jb .cp_beg
    add r13, STR_PEM_BEGIN_LEN

    ; Base64 encode rsi[0..r15d) into r12+r13, inserting '\n' every 64 output chars
    lea r8, [rel b64_table]
    xor r9d, r9d                ; src_idx = 0
    xor r10d, r10d              ; line_col = 0
.b64_loop:
    cmp r9d, r15d
    jae .b64_done

    mov eax, r15d
    sub eax, r9d                ; remaining bytes (>= 1)
    movzx ecx, byte [rsi + r9]
    shl ecx, 16
    cmp eax, 1
    je .b64_rem1
    movzx edx, byte [rsi + r9 + 1]
    shl edx, 8
    or ecx, edx
    cmp eax, 2
    je .b64_rem2

    ; 3 bytes -> 4 base64 chars
    movzx edx, byte [rsi + r9 + 2]
    or ecx, edx
    add r9d, 3

    mov edx, ecx
    shr edx, 18
    and edx, 0x3F
    mov al, [r8 + rdx]
    mov [r12 + r13], al
    inc r13

    mov edx, ecx
    shr edx, 12
    and edx, 0x3F
    mov al, [r8 + rdx]
    mov [r12 + r13], al
    inc r13

    mov edx, ecx
    shr edx, 6
    and edx, 0x3F
    mov al, [r8 + rdx]
    mov [r12 + r13], al
    inc r13

    mov edx, ecx
    and edx, 0x3F
    mov al, [r8 + rdx]
    mov [r12 + r13], al
    inc r13

    add r10d, 4
    cmp r10d, 64
    jb .b64_loop
    mov byte [r12 + r13], 10
    inc r13
    xor r10d, r10d
    jmp .b64_loop

.b64_rem2:
    add r9d, 2
    mov edx, ecx
    shr edx, 18
    and edx, 0x3F
    mov al, [r8 + rdx]
    mov [r12 + r13], al
    inc r13
    mov edx, ecx
    shr edx, 12
    and edx, 0x3F
    mov al, [r8 + rdx]
    mov [r12 + r13], al
    inc r13
    mov edx, ecx
    shr edx, 6
    and edx, 0x3F
    mov al, [r8 + rdx]
    mov [r12 + r13], al
    inc r13
    mov byte [r12 + r13], '='
    inc r13
    jmp .b64_done

.b64_rem1:
    inc r9d
    mov edx, ecx
    shr edx, 18
    and edx, 0x3F
    mov al, [r8 + rdx]
    mov [r12 + r13], al
    inc r13
    mov edx, ecx
    shr edx, 12
    and edx, 0x3F
    mov al, [r8 + rdx]
    mov [r12 + r13], al
    inc r13
    mov byte [r12 + r13], '='
    inc r13
    mov byte [r12 + r13], '='
    inc r13

.b64_done:
    ; Append "\n-----END CERTIFICATE-----\n"
    lea rdi, [r12 + r13]
    lea rdx, [rel str_pem_end]
    xor ecx, ecx
.cp_end:
    mov al, [rdx + rcx]
    mov [rdi + rcx], al
    inc ecx
    cmp ecx, STR_PEM_END_LEN
    jb .cp_end
    add r13, STR_PEM_END_LEN
    jmp .cert_loop

.enum_done:
    mov rcx, rbx
    xor edx, edx
    WIN64_CALL CertCloseStore

    mov [rel g_ca_pem_len], r13
    test r13, r13
    jz .err
    xor eax, eax
    jmp .ret

.err:
    mov rax, -1
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Virtual Memory (STRICT W^X: ZERO PAGE_EXECUTE_READWRITE!)
; ============================================================================

; sys_mmap(rdi=addr, rsi=len, edx=prot, ecx=flags, r8=fd, r9=offset) -> rax
sys_mmap:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    mov rbx, rdi                ; addr hint (usually 0)
    ; Determine allocation type and Win32 protection (STRICT W^X!)
    cmp edx, PROT_NONE
    je .prot_none
    mov r8d, (MEM_COMMIT | MEM_RESERVE)
    cmp edx, PROT_READ
    je .prot_ro
    cmp edx, PROT_RX
    je .prot_rx
    cmp edx, PROT_EXEC
    je .prot_rx
    mov r9d, PAGE_READWRITE
    jmp .do_alloc
.prot_none:
    ; Reserve guard-paged virtual address space without committing RAM
    mov r8d, MEM_RESERVE
    mov r9d, PAGE_NOACCESS
    jmp .do_alloc
.prot_ro:
    mov r9d, PAGE_READONLY
    jmp .do_alloc
.prot_rx:
    mov r9d, PAGE_EXECUTE_READ
.do_alloc:
    mov rcx, rbx                ; lpAddress
    mov rdx, rsi                ; dwSize
    WIN64_CALL VirtualAlloc
    test rax, rax
    jz .oom
    pop rbx
    ret
.oom:
    mov rax, -12                ; -ENOMEM
    pop rbx
    ret

; sys_mprotect(rdi=addr, rsi=len, edx=prot) -> rax = 0 ok, <0 err
; Supports committing MEM_RESERVE sub-ranges (WASM guard memory) and W^X RW->RX flips.
sys_mprotect:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    sub rsp, 16                 ; [rsp]=dwOldProtect
    mov rbx, rdi                ; addr
    mov r12, rsi                ; len

    ; Map Linux PROT_* -> Win32 PAGE_* (NEVER PAGE_EXECUTE_READWRITE!)
    cmp edx, PROT_NONE
    je .p_none
    cmp edx, PROT_READ
    je .p_ro
    test edx, PROT_EXEC
    jnz .p_rx
    mov r13d, PAGE_READWRITE
    jmp .try_vp
.p_none:
    mov r13d, PAGE_NOACCESS
    jmp .try_vp
.p_ro:
    mov r13d, PAGE_READONLY
    jmp .try_vp
.p_rx:
    mov r13d, PAGE_EXECUTE_READ

.try_vp:
    mov rcx, rbx
    mov rdx, r12
    mov r8d, r13d
    mov r9, rsp                 ; &oldProtect
    WIN64_CALL VirtualProtect
    test eax, eax
    jnz .vp_ok

    ; If VirtualProtect failed on MEM_RESERVE-only pages (e.g. wasm.asm grow), commit them!
    cmp r13d, PAGE_NOACCESS
    je .fail
    mov rcx, rbx
    mov rdx, r12
    mov r8d, MEM_COMMIT
    mov r9d, r13d
    WIN64_CALL VirtualAlloc
    test rax, rax
    jz .fail

.vp_ok:
    cmp r13d, PAGE_EXECUTE_READ
    jne .ret_ok
    WIN64_CALL GetCurrentProcess
    mov rcx, rax
    mov rdx, rbx
    mov r8, r12
    WIN64_CALL FlushInstructionCache
.ret_ok:
    xor eax, eax
    jmp .done
.fail:
    mov rax, -12
.done:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; sys_munmap(rdi=addr, rsi=len) -> rax = 0 ok, <0 err
sys_munmap:
    lock inc qword [rel g_sys_syscall_count]
    test rdi, rdi
    jz .ok
    mov rcx, rdi
    xor edx, edx
    mov r8d, MEM_RELEASE
    WIN64_CALL VirtualFree
    test eax, eax
    jz .err
.ok:
    xor eax, eax
    ret
.err:
    mov rax, -22
    ret

; ============================================================================
; File & Virtual FD I/O
; ============================================================================

; sys_openat(edi=dirfd, rsi=path, edx=flags, ecx=mode) -> rax = vfd or <0
sys_openat:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 544                ; [rsp..rsp+511]=norm_path

    mov r12, rsi                ; original path
    mov r13d, edx               ; flags
    test r12, r12
    jz .enoent

    ; 1. Virtual intercept: /etc/ssl/certs/ca-certificates.crt
    mov rdi, r12
    lea rsi, [rel str_ca_bundle_path]
    call local_cstr_eq
    test eax, eax
    jz .chk_resolv

    call win64_load_root_cas
    test rax, rax
    js .enoent
    call vfd_alloc
    test rax, rax
    js .done
    mov rbx, rax
    mov rdx, rax
    shl rdx, 6
    lea rcx, [rel g_vfd_table]
    mov dword [rcx + rdx + VFD_TYPE], VFD_MEMBUF
    mov dword [rcx + rdx + VFD_FLAGS], 0
    mov r8, [rel g_ca_pem_ptr]
    mov r9, [rel g_ca_pem_len]
    mov [rcx + rdx + VFD_HANDLE], r8
    mov qword [rcx + rdx + VFD_POS], 0
    mov [rcx + rdx + VFD_LEN], r9
    mov [rcx + rdx + VFD_CAP], r9
    mov rax, rbx
    jmp .done

.chk_resolv:
    ; 2. Virtual intercept: /etc/resolv.conf
    mov rdi, r12
    lea rsi, [rel str_resolv_path]
    call local_cstr_eq
    test eax, eax
    jz .chk_fonts

    call vfd_alloc
    test rax, rax
    js .done
    mov rbx, rax
    mov rdx, rax
    shl rdx, 6
    lea rcx, [rel g_vfd_table]
    mov dword [rcx + rdx + VFD_TYPE], VFD_MEMBUF
    mov dword [rcx + rdx + VFD_FLAGS], 0
    lea r8, [rel str_resolv_content]
    mov [rcx + rdx + VFD_HANDLE], r8
    mov qword [rcx + rdx + VFD_POS], 0
    mov qword [rcx + rdx + VFD_LEN], STR_RESOLV_LEN
    mov qword [rcx + rdx + VFD_CAP], STR_RESOLV_LEN
    mov rax, rbx
    jmp .done

.chk_fonts:
    ; 3. Virtual intercept: /usr/share/fonts/* -> C:\Windows\Fonts\*.ttf
    mov rdi, r12
    lea rsi, [rel str_fonts_prefix]
    call local_has_prefix
    test eax, eax
    jz .open_real

    ; Pick Bold / Mono / Regular Windows TTF + fallback
    mov rdi, r12
    mov esi, 'bold'
    call local_contains_ci4
    test eax, eax
    jnz .font_bold

    mov rdi, r12
    mov esi, 'mono'
    call local_contains_ci4
    test eax, eax
    jnz .font_mono

    lea rbx, [rel str_win_font_reg1]
    lea r14, [rel str_win_font_reg2]
    jmp .open_font
.font_bold:
    lea rbx, [rel str_win_font_bold1]
    lea r14, [rel str_win_font_bold2]
    jmp .open_font
.font_mono:
    lea rbx, [rel str_win_font_mono1]
    lea r14, [rel str_win_font_mono2]

.open_font:
    ; Try primary Windows font, then fallback
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 64
    mov rcx, rbx
    mov edx, GENERIC_READ
    mov r8d, FILE_SHARE_ALL
    xor r9d, r9d
    mov dword [rsp + 32], OPEN_EXISTING
    mov dword [rsp + 40], FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, INVALID_HANDLE_VALUE
    jne .font_opened
    mov rcx, r14
    mov edx, GENERIC_READ
    mov r8d, FILE_SHARE_ALL
    xor r9d, r9d
    mov dword [rsp + 32], OPEN_EXISTING
    mov dword [rsp + 40], FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 48], 0
    call CreateFileA
.font_opened:
    mov rsp, rbp
    pop rbp
    cmp rax, INVALID_HANDLE_VALUE
    je .enoent
    mov r14, rax
    jmp .register_handle

.open_real:
    ; 4. Normalize path and open via CreateFileA
    mov rdi, r12
    mov rsi, rsp
    call win64_norm_path

    ; Access mode
    mov eax, r13d
    and eax, 3
    cmp eax, O_WRONLY
    je .acc_w
    cmp eax, O_RDWR
    je .acc_rw
    mov edx, GENERIC_READ
    jmp .chk_disp
.acc_w:
    mov edx, GENERIC_WRITE
    jmp .chk_disp
.acc_rw:
    mov edx, (GENERIC_READ | GENERIC_WRITE)

.chk_disp:
    ; Creation disposition
    mov eax, r13d
    and eax, (O_CREAT | O_TRUNC)
    cmp eax, (O_CREAT | O_TRUNC)
    je .disp_ca
    test r13d, O_CREAT
    jnz .disp_oa
    test r13d, O_TRUNC
    jnz .disp_te
    mov r10d, OPEN_EXISTING
    jmp .call_cf
.disp_ca:
    mov r10d, CREATE_ALWAYS
    jmp .call_cf
.disp_oa:
    mov r10d, OPEN_ALWAYS
    jmp .call_cf
.disp_te:
    mov r10d, TRUNCATE_EXISTING

.call_cf:
    mov r11, rsp                ; norm_path pointer
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 64
    mov rcx, r11                ; lpFileName
    ; edx already holds dwDesiredAccess
    mov r8d, FILE_SHARE_ALL
    xor r9d, r9d
    mov [rsp + 32], r10d        ; dwCreationDisposition
    mov dword [rsp + 40], FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 48], 0
    call CreateFileA
    mov rsp, rbp
    pop rbp

    cmp rax, INVALID_HANDLE_VALUE
    je .enoent
    mov r14, rax

.register_handle:
    call vfd_alloc
    test rax, rax
    js .close_and_fail
    mov rdx, rax
    shl rdx, 6
    lea rcx, [rel g_vfd_table]
    mov dword [rcx + rdx + VFD_TYPE], VFD_FILE
    mov [rcx + rdx + VFD_HANDLE], r14
    jmp .done

.close_and_fail:
    push rax
    mov rcx, r14
    WIN64_CALL CloseHandle
    pop rax
    jmp .done

.enoent:
    mov rax, -2                 ; -ENOENT
.done:
    add rsp, 544
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; sys_memfd_create(rdi=name, esi=flags) -> rax = vfd or <0
sys_memfd_create:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    xor ecx, ecx
    mov edx, MEMFD_INIT_CAP
    mov r8d, (MEM_COMMIT | MEM_RESERVE)
    mov r9d, PAGE_READWRITE
    WIN64_CALL VirtualAlloc
    test rax, rax
    jz .oom
    mov rbx, rax

    call vfd_alloc
    test rax, rax
    js .free_err
    mov rdx, rax
    shl rdx, 6
    lea rcx, [rel g_vfd_table]
    mov dword [rcx + rdx + VFD_TYPE], VFD_MEMBUF
    mov dword [rcx + rdx + VFD_FLAGS], (VFD_FL_OWNED_MEM | VFD_FL_WRITABLE)
    mov [rcx + rdx + VFD_HANDLE], rbx
    mov qword [rcx + rdx + VFD_POS], 0
    mov qword [rcx + rdx + VFD_LEN], 0
    mov qword [rcx + rdx + VFD_CAP], MEMFD_INIT_CAP
    pop rbx
    ret
.free_err:
    push rax
    mov rcx, rbx
    xor edx, edx
    mov r8d, MEM_RELEASE
    WIN64_CALL VirtualFree
    pop rax
    pop rbx
    ret
.oom:
    mov rax, -12
    pop rbx
    ret

; sys_read(edi=fd, rsi=buf, rdx=len) -> rax = bytes read, 0 EOF, <0 err
sys_read:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    sub rsp, 16                 ; [rsp]=dwBytesRead

    mov r12, rsi                ; buf
    mov r13, rdx                ; len
    call vfd_ptr
    test rax, rax
    jz .ebadf
    mov rbx, rax

    mov eax, [rbx + VFD_TYPE]
    cmp eax, VFD_FILE
    je .rd_file
    cmp eax, VFD_SOCKET
    je .rd_sock
    cmp eax, VFD_MEMBUF
    je .rd_mem
    jmp .ebadf

.rd_file:
    test r13, r13
    jz .ret_zero
    ; Clamp chunk to 0x7FFFFFFF for 32-bit ReadFile count
    mov r8, r13
    mov rax, 0x7FFFFFFF
    cmp r8, rax
    jbe .rf_go
    mov r8, rax
.rf_go:
    mov dword [rsp], 0
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 48
    mov rcx, [rbx + VFD_HANDLE]
    mov rdx, r12
    lea r9, [rbp + 8]           ; &dwBytesRead
    mov qword [rsp + 32], 0     ; lpOverlapped = NULL
    call ReadFile
    mov rsp, rbp
    pop rbp
    test eax, eax
    jz .rf_eof_or_err
    mov eax, [rsp]
    jmp .done
.rf_eof_or_err:
    ; Return 0 on broken pipe / EOF so stdin/pipe readers exit cleanly
    xor eax, eax
    jmp .done

.rd_sock:
    mov rcx, [rbx + VFD_HANDLE]
    mov rdx, r12
    mov r8d, r13d
    xor r9d, r9d
    WIN64_CALL recv
    cmp eax, SOCKET_ERROR_VAL
    je .sock_err
    movsxd rax, eax
    jmp .done
.sock_err:
    call wsa_err_to_errno
    jmp .done

.rd_mem:
    mov rax, [rbx + VFD_LEN]
    mov rcx, [rbx + VFD_POS]
    cmp rcx, rax
    jae .ret_zero
    sub rax, rcx                ; avail
    cmp rax, r13
    jbe .rm_copy
    mov rax, r13
.rm_copy:
    test rax, rax
    jz .ret_zero
    mov r8, [rbx + VFD_HANDLE]
    add r8, rcx
    xor r9, r9
.rm_loop:
    mov dl, [r8 + r9]
    mov [r12 + r9], dl
    inc r9
    cmp r9, rax
    jb .rm_loop
    add [rbx + VFD_POS], rax
    jmp .done

.ret_zero:
    xor eax, eax
    jmp .done
.ebadf:
    mov rax, -9
.done:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; sys_write(edi=fd, rsi=buf, rdx=len) -> rax = bytes written or <0 err
sys_write:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 16                 ; [rsp]=dwBytesWritten

    mov r12, rsi                ; buf
    mov r13, rdx                ; len
    call vfd_ptr
    test rax, rax
    jz .ebadf
    mov rbx, rax

    mov eax, [rbx + VFD_TYPE]
    cmp eax, VFD_FILE
    je .wr_file
    cmp eax, VFD_SOCKET
    je .wr_sock
    cmp eax, VFD_MEMBUF
    je .wr_mem
    jmp .ebadf

.wr_file:
    test r13, r13
    jz .ret_zero
    mov r8, r13
    mov rax, 0x7FFFFFFF
    cmp r8, rax
    jbe .wf_go
    mov r8, rax
.wf_go:
    mov dword [rsp], 0
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 48
    mov rcx, [rbx + VFD_HANDLE]
    mov rdx, r12
    lea r9, [rbp + 8]           ; &dwBytesWritten
    mov qword [rsp + 32], 0
    call WriteFile
    mov rsp, rbp
    pop rbp
    test eax, eax
    jz .eio
    mov eax, [rsp]
    jmp .done

.wr_sock:
    mov rcx, [rbx + VFD_HANDLE]
    mov rdx, r12
    mov r8d, r13d
    xor r9d, r9d
    WIN64_CALL send
    cmp eax, SOCKET_ERROR_VAL
    je .sock_err
    movsxd rax, eax
    jmp .done
.sock_err:
    call wsa_err_to_errno
    jmp .done

.wr_mem:
    test dword [rbx + VFD_FLAGS], VFD_FL_WRITABLE
    jz .ebadf
    test r13, r13
    jz .ret_zero
    mov rax, [rbx + VFD_POS]
    add rax, r13                ; needed end offset
    cmp rax, [rbx + VFD_CAP]
    jbe .wm_copy

    ; Grow VirtualAlloc buffer to max(cap*2, needed rounded to 64KB)
    mov r14, [rbx + VFD_CAP]
    shl r14, 1
    cmp r14, rax
    jae .wm_alloc
    lea r14, [rax + 65535]
    and r14, ~65535
.wm_alloc:
    xor ecx, ecx
    mov rdx, r14
    mov r8d, (MEM_COMMIT | MEM_RESERVE)
    mov r9d, PAGE_READWRITE
    WIN64_CALL VirtualAlloc
    test rax, rax
    jz .enomem
    ; Copy old VFD_LEN bytes
    mov r8, [rbx + VFD_HANDLE]
    mov r9, [rbx + VFD_LEN]
    xor rcx, rcx
.wm_grow_cp:
    cmp rcx, r9
    jae .wm_grow_done
    mov dl, [r8 + rcx]
    mov [rax + rcx], dl
    inc rcx
    jmp .wm_grow_cp
.wm_grow_done:
    mov [rbx + VFD_HANDLE], rax
    mov [rbx + VFD_CAP], r14
    ; Free old buffer
    mov rcx, r8
    xor edx, edx
    mov r8d, MEM_RELEASE
    WIN64_CALL VirtualFree

.wm_copy:
    mov r8, [rbx + VFD_HANDLE]
    mov r9, [rbx + VFD_POS]
    add r8, r9
    xor rcx, rcx
.wm_cp_loop:
    cmp rcx, r13
    jae .wm_cp_done
    mov dl, [r12 + rcx]
    mov [r8 + rcx], dl
    inc rcx
    jmp .wm_cp_loop
.wm_cp_done:
    add r9, r13
    mov [rbx + VFD_POS], r9
    cmp r9, [rbx + VFD_LEN]
    jbe .wm_ret
    mov [rbx + VFD_LEN], r9
.wm_ret:
    mov rax, r13
    jmp .done

.ret_zero:
    xor eax, eax
    jmp .done
.enomem:
    mov rax, -12
    jmp .done
.eio:
    mov rax, -5
    jmp .done
.ebadf:
    mov rax, -9
.done:
    add rsp, 16
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; sys_close(edi=fd) -> rax = 0 ok, <0 err
sys_close:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    mov r12d, edi
    call vfd_ptr
    test rax, rax
    jz .ebadf
    mov rbx, rax

    mov eax, [rbx + VFD_TYPE]
    mov dword [rbx + VFD_TYPE], VFD_NONE
    mov rcx, [rbx + VFD_HANDLE]
    mov qword [rbx + VFD_HANDLE], 0

    cmp eax, VFD_SOCKET
    je .cl_sock
    cmp eax, VFD_MEMBUF
    je .cl_mem
    cmp eax, VFD_FILE
    jne .ok
    ; Do not close inherited stdin/stdout/stderr handles 0..2
    cmp r12d, 3
    jb .ok
    WIN64_CALL CloseHandle
    jmp .ok

.cl_sock:
    WIN64_CALL closesocket
    jmp .ok

.cl_mem:
    test dword [rbx + VFD_FLAGS], VFD_FL_OWNED_MEM
    jz .ok
    test rcx, rcx
    jz .ok
    xor edx, edx
    mov r8d, MEM_RELEASE
    WIN64_CALL VirtualFree
.ok:
    xor eax, eax
    pop r12
    pop rbx
    ret
.ebadf:
    mov rax, -9
    pop r12
    pop rbx
    ret

; sys_lseek(edi=fd, rsi=offset, edx=whence) -> rax = new offset or <0
sys_lseek:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    sub rsp, 16                 ; [rsp]=LARGE_INTEGER newPos

    mov r12, rsi                ; offset
    mov r13d, edx               ; whence (0=SET, 1=CUR, 2=END matches Win32 FILE_BEGIN/CURRENT/END!)
    call vfd_ptr
    test rax, rax
    jz .ebadf
    mov rbx, rax

    mov eax, [rbx + VFD_TYPE]
    cmp eax, VFD_FILE
    je .sk_file
    cmp eax, VFD_MEMBUF
    je .sk_mem
    jmp .espipe

.sk_file:
    mov rcx, [rbx + VFD_HANDLE]
    mov rdx, r12
    mov r8, rsp                 ; &newPos
    mov r9d, r13d
    WIN64_CALL SetFilePointerEx
    test eax, eax
    jz .einval
    mov rax, [rsp]
    jmp .done

.sk_mem:
    cmp r13d, 0
    je .sm_set
    cmp r13d, 1
    je .sm_cur
    cmp r13d, 2
    je .sm_end
    jmp .einval
.sm_set:
    mov rax, r12
    jmp .sm_apply
.sm_cur:
    mov rax, [rbx + VFD_POS]
    add rax, r12
    jmp .sm_apply
.sm_end:
    mov rax, [rbx + VFD_LEN]
    add rax, r12
.sm_apply:
    test rax, rax
    js .einval
    mov [rbx + VFD_POS], rax
    jmp .done

.espipe:
    mov rax, -29
    jmp .done
.einval:
    mov rax, -22
    jmp .done
.ebadf:
    mov rax, -9
.done:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; sys_stat(rdi=path, rsi=stat_buf144) -> rax = 0 ok, <0 err
sys_stat:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    sub rsp, 560                ; [rsp..rsp+511]=norm_path, [rsp+512..547]=WIN32_FILE_ATTRIBUTE_DATA

    mov rbx, rsi                ; stat_buf
    ; Zero 144 bytes of stat_buf
    xor ecx, ecx
.z_loop:
    mov qword [rbx + rcx], 0
    add ecx, 8
    cmp ecx, STAT_SIZE
    jb .z_loop

    mov rsi, rsp
    call win64_norm_path

    mov rcx, rsp                ; lpFileName
    xor edx, edx                ; GetFileExInfoStandard = 0
    lea r8, [rsp + 512]         ; &fad
    WIN64_CALL GetFileAttributesExA
    test eax, eax
    jz .enoent

    ; Combine nFileSizeHigh (+28) and nFileSizeLow (+32)
    mov eax, [rsp + 512 + 28]
    shl rax, 32
    mov ecx, [rsp + 512 + 32]
    or rax, rcx
    mov [rbx + STAT_ST_SIZE], rax

    ; Populate ST_MODE (+24)
    mov eax, [rsp + 512 + 0]
    test eax, FILE_ATTRIBUTE_DIR
    jnz .is_dir
    mov dword [rbx + STAT_ST_MODE], 0x81A4  ; S_IFREG | 0644
    jmp .ok
.is_dir:
    mov dword [rbx + STAT_ST_MODE], 0x41ED  ; S_IFDIR | 0755
.ok:
    xor eax, eax
    jmp .done
.enoent:
    mov rax, -2
.done:
    add rsp, 560
    pop r12
    pop rbx
    ret

; sys_fstat(edi=fd, rsi=stat_buf144) -> rax = 0 ok, <0 err
sys_fstat:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    sub rsp, 16                 ; [rsp]=LARGE_INTEGER fileSize

    mov r12, rsi                ; stat_buf
    xor ecx, ecx
.z_loop:
    mov qword [r12 + rcx], 0
    add ecx, 8
    cmp ecx, STAT_SIZE
    jb .z_loop

    call vfd_ptr
    test rax, rax
    jz .ebadf
    mov rbx, rax

    mov eax, [rbx + VFD_TYPE]
    cmp eax, VFD_MEMBUF
    je .fs_mem
    cmp eax, VFD_FILE
    jne .ebadf

    mov rcx, [rbx + VFD_HANDLE]
    mov rdx, rsp
    WIN64_CALL GetFileSizeEx
    test eax, eax
    jz .ebadf
    mov rax, [rsp]
    mov [r12 + STAT_ST_SIZE], rax
    mov dword [r12 + STAT_ST_MODE], 0x81A4
    xor eax, eax
    jmp .done

.fs_mem:
    mov rax, [rbx + VFD_LEN]
    mov [r12 + STAT_ST_SIZE], rax
    mov dword [r12 + STAT_ST_MODE], 0x81A4
    xor eax, eax
    jmp .done

.ebadf:
    mov rax, -9
.done:
    add rsp, 16
    pop r12
    pop rbx
    ret

; sys_fsync(edi=fd) -> rax = 0 ok
sys_fsync:
    lock inc qword [rel g_sys_syscall_count]
    call vfd_ptr
    test rax, rax
    jz .ok
    cmp dword [rax + VFD_TYPE], VFD_FILE
    jne .ok
    mov rcx, [rax + VFD_HANDLE]
    WIN64_CALL FlushFileBuffers
.ok:
    xor eax, eax
    ret

; sys_renameat(edi=olddirfd, rsi=oldpath, edx=newdirfd, rcx=newpath) -> rax = 0 ok, <0 err
sys_renameat:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    sub rsp, 1024               ; [rsp..511]=old, [rsp+512..1023]=new
    mov rbx, rcx                ; newpath
    mov rdi, rsi
    mov rsi, rsp
    call win64_norm_path
    mov rdi, rbx
    lea rsi, [rsp + 512]
    call win64_norm_path

    mov rcx, rsp
    lea rdx, [rsp + 512]
    mov r8d, MOVEFILE_REPLACE_EXIST
    WIN64_CALL MoveFileExA
    test eax, eax
    jz .err
    xor eax, eax
    jmp .done
.err:
    mov rax, -2
.done:
    add rsp, 1024
    pop rbx
    ret

; sys_unlinkat(edi=dirfd, rsi=path, edx=flags) -> rax = 0 ok, <0 err
sys_unlinkat:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    sub rsp, 512
    mov ebx, edx                ; flags
    mov rdi, rsi
    mov rsi, rsp
    call win64_norm_path

    mov rcx, rsp
    test ebx, 0x200             ; AT_REMOVEDIR
    jnz .rmdir
    WIN64_CALL DeleteFileA
    jmp .chk
.rmdir:
    WIN64_CALL RemoveDirectoryA
.chk:
    test eax, eax
    jz .err
    xor eax, eax
    jmp .done
.err:
    mov rax, -2
.done:
    add rsp, 512
    pop rbx
    ret

; sys_fcntl(edi=fd, esi=cmd, edx=arg) -> rax
sys_fcntl:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    sub rsp, 16                 ; [rsp]=u_long mode
    mov r12d, esi               ; cmd
    mov r13d, edx               ; arg
    call vfd_ptr
    test rax, rax
    jz .ebadf
    mov rbx, rax

    cmp r12d, F_GETFL
    je .getfl
    cmp r12d, F_SETFL
    je .setfl
    xor eax, eax
    jmp .done

.getfl:
    xor eax, eax
    test dword [rbx + VFD_FLAGS], VFD_FL_NONBLOCK
    jz .done
    mov eax, O_NONBLOCK
    jmp .done

.setfl:
    cmp dword [rbx + VFD_TYPE], VFD_SOCKET
    jne .ok
    xor eax, eax
    test r13d, O_NONBLOCK
    jz .set_mode
    mov eax, 1
.set_mode:
    mov [rsp], eax
    mov rcx, [rbx + VFD_HANDLE]
    mov edx, WIN_FIONBIO
    mov r8, rsp
    WIN64_CALL ioctlsocket
    test eax, eax
    jnz .err
    cmp dword [rsp], 0
    je .clr_nb
    or dword [rbx + VFD_FLAGS], VFD_FL_NONBLOCK
    jmp .ok
.clr_nb:
    and dword [rbx + VFD_FLAGS], ~VFD_FL_NONBLOCK
.ok:
    xor eax, eax
    jmp .done
.err:
    call wsa_err_to_errno
    jmp .done
.ebadf:
    mov rax, -9
.done:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Networking (Winsock2 Translation)
; ============================================================================

; sys_socket(edi=domain, esi=type, edx=protocol) -> rax = vfd or <0
sys_socket:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    sub rsp, 16                 ; [rsp]=u_long nb_mode

    mov ebx, edi                ; domain
    mov r12d, esi               ; type (+ possible SOCK_NONBLOCK)
    mov r13d, edx               ; protocol

    mov ecx, ebx
    mov edx, r12d
    and edx, 0xFF
    mov r8d, r13d
    WIN64_CALL socket
    cmp rax, INVALID_SOCKET_VAL
    je .sock_err
    mov rbx, rax                ; SOCKET handle

    ; If SOCK_NONBLOCK (0x800) was set in type, enable FIONBIO
    xor r13d, r13d
    test r12d, O_NONBLOCK
    jz .alloc_fd
    mov dword [rsp], 1
    mov rcx, rbx
    mov edx, WIN_FIONBIO
    mov r8, rsp
    WIN64_CALL ioctlsocket
    mov r13d, VFD_FL_NONBLOCK

.alloc_fd:
    call vfd_alloc
    test rax, rax
    js .close_fail
    mov rdx, rax
    shl rdx, 6
    lea rcx, [rel g_vfd_table]
    mov dword [rcx + rdx + VFD_TYPE], VFD_SOCKET
    mov [rcx + rdx + VFD_FLAGS], r13d
    mov [rcx + rdx + VFD_HANDLE], rbx
    jmp .done

.close_fail:
    push rax
    mov rcx, rbx
    WIN64_CALL closesocket
    pop rax
    jmp .done
.sock_err:
    call wsa_err_to_errno
.done:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; sys_connect(edi=fd, rsi=addr, edx=addrlen) -> rax = 0 or <0
sys_connect:
    lock inc qword [rel g_sys_syscall_count]
    push r12
    push r13
    mov r12, rsi
    mov r13d, edx
    call vfd_ptr
    test rax, rax
    jz .ebadf
    cmp dword [rax + VFD_TYPE], VFD_SOCKET
    jne .ebadf
    mov rcx, [rax + VFD_HANDLE]
    mov rdx, r12
    mov r8d, r13d
    WIN64_CALL connect
    test eax, eax
    jnz .err
    xor eax, eax
    jmp .done
.err:
    call wsa_err_to_errno
    jmp .done
.ebadf:
    mov rax, -9
.done:
    pop r13
    pop r12
    ret

; sys_bind(edi=fd, rsi=addr, edx=addrlen) -> rax = 0 or <0
sys_bind:
    lock inc qword [rel g_sys_syscall_count]
    push r12
    push r13
    mov r12, rsi
    mov r13d, edx
    call vfd_ptr
    test rax, rax
    jz .ebadf
    cmp dword [rax + VFD_TYPE], VFD_SOCKET
    jne .ebadf
    mov rcx, [rax + VFD_HANDLE]
    mov rdx, r12
    mov r8d, r13d
    WIN64_CALL bind
    test eax, eax
    jnz .err
    xor eax, eax
    jmp .done
.err:
    call wsa_err_to_errno
    jmp .done
.ebadf:
    mov rax, -9
.done:
    pop r13
    pop r12
    ret

; sys_listen(edi=fd, esi=backlog) -> rax = 0 or <0
sys_listen:
    lock inc qword [rel g_sys_syscall_count]
    push r12
    mov r12d, esi
    call vfd_ptr
    test rax, rax
    jz .ebadf
    cmp dword [rax + VFD_TYPE], VFD_SOCKET
    jne .ebadf
    mov rcx, [rax + VFD_HANDLE]
    mov edx, r12d
    WIN64_CALL listen
    test eax, eax
    jnz .err
    xor eax, eax
    jmp .done
.err:
    call wsa_err_to_errno
    jmp .done
.ebadf:
    mov rax, -9
.done:
    pop r12
    ret

; sys_accept(edi=fd, rsi=addr, rdx=addrlen_ptr) -> rax = new vfd or <0
sys_accept:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13, rdx
    call vfd_ptr
    test rax, rax
    jz .ebadf
    cmp dword [rax + VFD_TYPE], VFD_SOCKET
    jne .ebadf
    mov rcx, [rax + VFD_HANDLE]
    mov rdx, r12
    mov r8, r13
    WIN64_CALL accept
    cmp rax, INVALID_SOCKET_VAL
    je .err
    mov rbx, rax
    call vfd_alloc
    test rax, rax
    js .cl_fail
    mov rdx, rax
    shl rdx, 6
    lea rcx, [rel g_vfd_table]
    mov dword [rcx + rdx + VFD_TYPE], VFD_SOCKET
    mov [rcx + rdx + VFD_HANDLE], rbx
    jmp .done
.cl_fail:
    push rax
    mov rcx, rbx
    WIN64_CALL closesocket
    pop rax
    jmp .done
.err:
    call wsa_err_to_errno
    jmp .done
.ebadf:
    mov rax, -9
.done:
    pop r13
    pop r12
    pop rbx
    ret

; sys_getsockname(edi=fd, rsi=addr, rdx=addrlen_ptr) -> rax = 0 or <0
sys_getsockname:
    lock inc qword [rel g_sys_syscall_count]
    push r12
    push r13
    mov r12, rsi
    mov r13, rdx
    call vfd_ptr
    test rax, rax
    jz .ebadf
    cmp dword [rax + VFD_TYPE], VFD_SOCKET
    jne .ebadf
    mov rcx, [rax + VFD_HANDLE]
    mov rdx, r12
    mov r8, r13
    WIN64_CALL getsockname
    test eax, eax
    jnz .err
    xor eax, eax
    jmp .done
.err:
    call wsa_err_to_errno
    jmp .done
.ebadf:
    mov rax, -9
.done:
    pop r13
    pop r12
    ret

; sys_setsockopt(edi=fd, esi=level, edx=optname, rcx=optval, r8d=optlen) -> rax = 0 or <0
sys_setsockopt:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16                 ; [rsp]=DWORD ms timeout scratch

    mov r12d, esi               ; level
    mov r13d, edx               ; optname
    mov r14, rcx                ; optval
    mov r15d, r8d               ; optlen

    call vfd_ptr
    test rax, rax
    jz .ebadf
    cmp dword [rax + VFD_TYPE], VFD_SOCKET
    jne .ebadf
    mov rbx, [rax + VFD_HANDLE]

    ; Translate Linux SOL_SOCKET (1) -> Windows 0xFFFF and option codes
    cmp r12d, SOL_SOCKET
    jne .chk_tcp
    mov r12d, WIN_SOL_SOCKET
    cmp r13d, SO_REUSEADDR
    je .opt_reuse
    cmp r13d, LINUX_SO_RCVBUF
    je .opt_rcvbuf
    cmp r13d, LINUX_SO_SNDBUF
    je .opt_sndbuf
    cmp r13d, LINUX_SO_RCVTIMEO
    je .opt_rcvtimeo
    cmp r13d, LINUX_SO_SNDTIMEO
    je .opt_sndtimeo
    jmp .do_call

.opt_reuse:
    mov r13d, WIN_SO_REUSEADDR
    jmp .do_call
.opt_rcvbuf:
    mov r13d, WIN_SO_RCVBUF
    jmp .do_call
.opt_sndbuf:
    mov r13d, WIN_SO_SNDBUF
    jmp .do_call
.opt_rcvtimeo:
    mov r13d, WIN_SO_RCVTIMEO
    jmp .conv_timeval
.opt_sndtimeo:
    mov r13d, WIN_SO_SNDTIMEO
.conv_timeval:
    ; Convert Linux struct timeval (16B) -> DWORD milliseconds
    cmp r15d, 16
    jb .do_call
    mov rax, [r14]              ; tv_sec
    imul rax, 1000
    mov rcx, [r14 + 8]          ; tv_usec
    xor edx, edx
    mov r8d, 1000
    push rax
    mov rax, rcx
    div r8
    pop rcx
    add eax, ecx
    mov [rsp], eax
    mov r14, rsp
    mov r15d, 4
    jmp .do_call

.chk_tcp:
    ; IPPROTO_TCP (6) & TCP_NODELAY (1) match identically on Windows!
.do_call:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 48
    mov rcx, rbx
    mov edx, r12d
    mov r8d, r13d
    mov r9, r14
    mov [rsp + 32], r15d
    call setsockopt
    mov rsp, rbp
    pop rbp
    test eax, eax
    jnz .err
    xor eax, eax
    jmp .done
.err:
    call wsa_err_to_errno
    jmp .done
.ebadf:
    mov rax, -9
.done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; sys_sendto(edi=fd, rsi=buf, rdx=len, ecx=flags, r8=dest, r9d=addrlen) -> rax
sys_sendto:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rsi                ; buf
    mov r13d, edx               ; len
    mov r14, r8                 ; dest_addr
    mov r15d, r9d               ; addrlen

    call vfd_ptr
    test rax, rax
    jz .ebadf
    cmp dword [rax + VFD_TYPE], VFD_SOCKET
    jne .ebadf
    mov rbx, [rax + VFD_HANDLE]

    ; Strip Linux-only flags (MSG_NOSIGNAL=0x4000, MSG_DONTWAIT=0x40) -> pass flags=0
    test r14, r14
    jz .use_send

    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 48
    mov rcx, rbx
    mov rdx, r12
    mov r8d, r13d
    xor r9d, r9d                ; flags = 0
    mov [rsp + 32], r14         ; to
    mov [rsp + 40], r15d        ; tolen
    call sendto
    mov rsp, rbp
    pop rbp
    jmp .chk

.use_send:
    mov rcx, rbx
    mov rdx, r12
    mov r8d, r13d
    xor r9d, r9d
    WIN64_CALL send

.chk:
    cmp eax, SOCKET_ERROR_VAL
    je .err
    movsxd rax, eax
    jmp .done
.err:
    call wsa_err_to_errno
    jmp .done
.ebadf:
    mov rax, -9
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; sys_recvfrom(edi=fd, rsi=buf, rdx=len, ecx=flags, r8=src, r9=addrlen_ptr) -> rax
sys_recvfrom:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp..rsp+15]=WSAPOLLFD, [rsp+16]=flags

    mov r12, rsi                ; buf
    mov r13d, edx               ; len
    mov [rsp + 16], ecx         ; flags
    mov r14, r8                 ; src_addr
    mov r15, r9                 ; addrlen_ptr

    call vfd_ptr
    test rax, rax
    jz .ebadf
    cmp dword [rax + VFD_TYPE], VFD_SOCKET
    jne .ebadf
    mov rbx, rax                ; VfdEntry*

    ; Handle Linux MSG_DONTWAIT (0x40) on blocking sockets via 0ms WSAPoll
    test dword [rsp + 16], LINUX_MSG_DONTWAIT
    jz .do_recv
    test dword [rbx + VFD_FLAGS], VFD_FL_NONBLOCK
    jnz .do_recv

    mov rax, [rbx + VFD_HANDLE]
    mov [rsp + 0], rax          ; WSAPOLLFD.fd
    mov word [rsp + 8], WIN_POLLRDNORM
    mov word [rsp + 10], 0
    mov dword [rsp + 12], 0
    mov rcx, rsp
    mov edx, 1
    xor r8d, r8d                ; timeout = 0ms
    WIN64_CALL WSAPoll
    test eax, eax
    jz .ret_eagain
    js .err

.do_recv:
    mov rcx, [rbx + VFD_HANDLE]
    test r14, r14
    jz .use_recv

    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 48
    mov rdx, r12
    mov r8d, r13d
    xor r9d, r9d                ; flags = 0
    mov [rsp + 32], r14         ; from
    mov [rsp + 40], r15         ; fromlen
    call recvfrom
    mov rsp, rbp
    pop rbp
    jmp .chk

.use_recv:
    mov rdx, r12
    mov r8d, r13d
    xor r9d, r9d
    WIN64_CALL recv

.chk:
    cmp eax, SOCKET_ERROR_VAL
    je .err
    movsxd rax, eax
    jmp .done
.ret_eagain:
    mov rax, -EAGAIN
    jmp .done
.err:
    call wsa_err_to_errno
    jmp .done
.ebadf:
    mov rax, -9
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; sys_poll(rdi=fds, rsi=nfds, edx=timeout_ms) -> rax = ready count, 0 timeout, <0 err
; Translates Linux pollfd (8B) <-> Winsock WSAPOLLFD (16B) & bitflags!
sys_poll:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [rsp..1023] = WSAPOLLFD[64] (1024B), [rsp+1024..1279] = orig_idx[64] (256B)
    sub rsp, 1288

    mov r12, rdi                ; Linux pollfd*
    mov r13, rsi                ; nfds
    mov r14d, edx               ; timeout_ms
    cmp r13, 64
    jbe .cnt_ok
    mov r13, 64
.cnt_ok:

    xor r15d, r15d              ; wsa_count = 0
    xor ebx, ebx                ; i = 0
.build_loop:
    cmp rbx, r13
    jae .build_done
    mov word [r12 + rbx*8 + 6], 0   ; clear Linux revents

    mov edi, [r12 + rbx*8 + 0]      ; fd
    test edi, edi
    js .next_fd
    call vfd_ptr
    test rax, rax
    jz .next_fd
    cmp dword [rax + VFD_TYPE], VFD_SOCKET
    jne .next_fd

    ; Populate WSAPOLLFD[r15]
    mov r8, r15
    shl r8, 4
    mov rdx, [rax + VFD_HANDLE]
    mov [rsp + r8 + 0], rdx         ; SOCKET fd
    ; Map Linux events -> Winsock events
    movzx ecx, word [r12 + rbx*8 + 4]
    xor edx, edx
    test ecx, POLLIN
    jz .m_out
    or edx, WIN_POLLRDNORM
.m_out:
    test ecx, POLLOUT
    jz .m_store
    or edx, WIN_POLLWRNORM
.m_store:
    mov [rsp + r8 + 8], dx          ; events
    mov word [rsp + r8 + 10], 0     ; revents
    mov dword [rsp + r8 + 12], 0
    mov [rsp + 1024 + r15*4], ebx   ; orig_idx[r15] = i
    inc r15d

.next_fd:
    inc ebx
    jmp .build_loop

.build_done:
    test r15d, r15d
    jnz .call_wsapoll
    ; No sockets to poll: honor timeout via Sleep
    test r14d, r14d
    jle .ret_zero
    mov ecx, r14d
    WIN64_CALL Sleep
.ret_zero:
    xor eax, eax
    jmp .done

.call_wsapoll:
    mov rcx, rsp
    mov edx, r15d
    mov r8d, r14d
    WIN64_CALL WSAPoll
    test eax, eax
    js .wsa_err
    jz .done

    ; Translate Winsock revents back to Linux POLLIN/POLLOUT/POLLERR/POLLHUP
    mov r13d, eax               ; save ready count
    xor ebx, ebx
.map_back:
    cmp ebx, r15d
    jae .ret_cnt
    mov r8, rbx
    shl r8, 4
    movzx ecx, word [rsp + r8 + 10]
    test ecx, ecx
    jz .mb_next
    xor edx, edx
    test ecx, (WIN_POLLRDNORM | WIN_POLLRDBAND)
    jz .mb_out
    or edx, POLLIN
.mb_out:
    test ecx, WIN_POLLWRNORM
    jz .mb_err
    or edx, POLLOUT
.mb_err:
    test ecx, (WIN_POLLERR | WIN_POLLNVAL)
    jz .mb_hup
    or edx, POLLERR
.mb_hup:
    test ecx, WIN_POLLHUP
    jz .mb_wr
    or edx, POLLHUP
.mb_wr:
    mov eax, [rsp + 1024 + rbx*4]
    mov [r12 + rax*8 + 6], dx
.mb_next:
    inc ebx
    jmp .map_back

.ret_cnt:
    mov eax, r13d
    jmp .done
.wsa_err:
    call wsa_err_to_errno
.done:
    add rsp, 1288
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Time, Random, Process, Sandbox Stubs & Telemetry
; ============================================================================

; sys_clock_gettime(edi=clk_id, rsi=timespec16) -> rax = 0
sys_clock_gettime:
    lock inc qword [rel g_sys_syscall_count]
    push rbx
    sub rsp, 16
    mov rbx, rsi
    cmp edi, CLOCK_MONOTONIC
    je .mono

    ; CLOCK_REALTIME via GetSystemTimeAsFileTime
    mov rcx, rsp
    WIN64_CALL GetSystemTimeAsFileTime
    mov rax, [rsp]
    mov rcx, 116444736000000000
    sub rax, rcx
    jns .rt_pos
    xor eax, eax
.rt_pos:
    xor edx, edx
    mov r8, 10000000
    div r8                      ; rax = sec, rdx = 100ns remainder
    mov [rbx + 0], rax
    imul rdx, 100
    mov [rbx + 8], rdx
    xor eax, eax
    add rsp, 16
    pop rbx
    ret

.mono:
    mov rcx, rsp
    WIN64_CALL QueryPerformanceCounter
    mov rax, [rsp]
    mov r8, [rel g_qpc_freq]
    xor edx, edx
    div r8                      ; rax = sec, rdx = rem ticks
    mov [rbx + 0], rax
    mov rax, rdx
    mov r9, 1000000000
    mul r9                      ; rdx:rax = rem * 1e9
    div r8                      ; rax = nsec
    mov [rbx + 8], rax
    xor eax, eax
    add rsp, 16
    pop rbx
    ret

; sys_now_us() -> rax = monotonic microseconds
sys_now_us:
    sub rsp, 16
    mov rcx, rsp
    WIN64_CALL QueryPerformanceCounter
    mov rax, [rsp]
    mov r8, [rel g_qpc_freq]
    xor edx, edx
    div r8                      ; rax = sec, rdx = rem ticks
    mov rcx, rax
    imul rcx, 1000000
    mov rax, rdx
    mov r9, 1000000
    mul r9
    div r8
    add rax, rcx
    add rsp, 16
    ret

; sys_now_unix_sec() -> rax = Unix epoch seconds (UTC)
sys_now_unix_sec:
    sub rsp, 16
    mov rcx, rsp
    WIN64_CALL GetSystemTimeAsFileTime
    mov rax, [rsp]
    mov rcx, 116444736000000000
    sub rax, rcx
    jns .pos
    xor eax, eax
    add rsp, 16
    ret
.pos:
    xor edx, edx
    mov r8, 10000000
    div r8
    add rsp, 16
    ret

; sys_getrandom(rdi=buf, rsi=len, edx=flags) -> rax = len or <0
sys_getrandom:
    lock inc qword [rel g_sys_syscall_count]
    push r12
    mov r12, rsi
    xor ecx, ecx                ; hAlgorithm = NULL
    mov rdx, rdi                ; pbBuffer
    mov r8d, esi                ; cbBuffer
    mov r9d, BCRYPT_SYS_RNG     ; BCRYPT_USE_SYSTEM_PREFERRED_RNG
    WIN64_CALL BCryptGenRandom
    test eax, eax
    jnz .err
    mov rax, r12
    pop r12
    ret
.err:
    mov rax, -5
    pop r12
    ret

; sys_nanosleep(rdi=req_ts, rsi=rem_ts) -> rax = 0
sys_nanosleep:
    lock inc qword [rel g_sys_syscall_count]
    test rdi, rdi
    jz .done
    mov rax, [rdi + 0]          ; tv_sec
    imul rax, 1000
    mov rcx, [rdi + 8]          ; tv_nsec
    add rcx, 999999
    xor edx, edx
    mov r8, 1000000
    push rax
    mov rax, rcx
    div r8
    pop rcx
    add ecx, eax
    WIN64_CALL Sleep
.done:
    xor eax, eax
    ret

; sys_sched_yield() -> rax = 0
sys_sched_yield:
    lock inc qword [rel g_sys_syscall_count]
    WIN64_CALL SwitchToThread
    xor eax, eax
    ret

; sys_getpid() -> rax = current Win32 process ID
sys_getpid:
    lock inc qword [rel g_sys_syscall_count]
    WIN64_CALL GetCurrentProcessId
    mov eax, eax
    ret

; sys_exit(edi=code)
sys_exit:
    mov ecx, edi
    WIN64_CALL ExitProcess
    hlt

; sys_install_seccomp_sandbox() -> rax = 0 (clean stub on Windows)
sys_install_seccomp_sandbox:
    xor eax, eax
    ret

; sys_test_seccomp_violation() -> rax = 0 (clean stub on Windows)
sys_test_seccomp_violation:
    xor eax, eax
    ret

; sys_get_rss_kb() -> rax = WorkingSetSize / 1024
sys_get_rss_kb:
    sub rsp, 88                 ; PROCESS_MEMORY_COUNTERS (72 bytes)
    mov dword [rsp], 72         ; cb = sizeof(PROCESS_MEMORY_COUNTERS)
    WIN64_CALL GetCurrentProcess
    mov rcx, rax
    mov rdx, rsp
    mov r8d, 72
    WIN64_CALL K32GetProcessMemoryInfo
    test eax, eax
    jz .fail
    mov rax, [rsp + 16]         ; WorkingSetSize (SIZE_T)
    shr rax, 10                 ; bytes -> KB
    add rsp, 88
    ret
.fail:
    xor eax, eax
    add rsp, 88
    ret

; sys_get_self_size() -> rax = byte size of current .exe
sys_get_self_size:
    sub rsp, 560                ; [rsp..511]=exe path, [rsp+512..547]=WIN32_FILE_ATTRIBUTE_DATA
    xor ecx, ecx
    mov rdx, rsp
    mov r8d, 512
    WIN64_CALL GetModuleFileNameA
    test eax, eax
    jz .fail
    mov rcx, rsp
    xor edx, edx
    lea r8, [rsp + 512]
    WIN64_CALL GetFileAttributesExA
    test eax, eax
    jz .fail
    mov eax, [rsp + 512 + 28]
    shl rax, 32
    mov ecx, [rsp + 512 + 32]
    or rax, rcx
    add rsp, 560
    ret
.fail:
    xor eax, eax
    add rsp, 560
    ret

; ============================================================================
; Reliable I/O Loops (System V AMD64)
; ============================================================================

; sys_write_all(rdi=fd, rsi=buf, rdx=len) -> rax = total written or <0
sys_write_all:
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

; sys_read_full(rdi=fd, rsi=buf, rdx=len) -> rax = total read or <0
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
