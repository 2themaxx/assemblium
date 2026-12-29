; src/net/dns.asm - Pure x86-64 Assembly UDP DNS A-record resolver
; Resolves localhost, dotted-quad IPv4 literals, or queries nameserver from
; /etc/resolv.conf (fallback 1.1.1.1) over UDP port 53.

%include "syscall.inc"
%include "abi.inc"

%ifdef AARCH64
extern android_resolve
%endif
extern sys_openat, sys_read, sys_close
extern sys_socket, sys_sendto, sys_recvfrom, sys_poll
extern sys_getrandom, sys_now_us
extern str_eq_ci, str_casecmp

section .rodata
path_resolv:    db "/etc/resolv.conf", 0
str_localhost:  db "localhost"
str_nameserver: db "nameserver"

%define DNS_CACHE_ENTRIES   16
%define DNS_CE_VALID        0       ; dword
%define DNS_CE_IP           4       ; dword (network byte order)
%define DNS_CE_HOST_LEN     8       ; dword
%define DNS_CE_PAD          12      ; dword
%define DNS_CE_HOST         16      ; 256 bytes
%define DNS_CE_SIZE         272

section .bss
align 8
dns_cache_next: resd 1
dns_cache_pad:  resd 1
dns_cache:      resb (DNS_CACHE_ENTRIES * DNS_CE_SIZE)

section .text

global dns_resolve

; ----------------------------------------------------------------------------
; parse_ipv4(rdi=str, rsi=len, rdx=out_u32_ptr) -> rax = 0 ok, -1 err
; Parses dotted-quad IPv4 "a.b.c.d" (each 0..255) into network byte order.
; ----------------------------------------------------------------------------
parse_ipv4:
    xor r8, r8                  ; idx in str
    xor r9d, r9d                ; octet index (0..3)
.octet_loop:
    cmp r8, rsi
    jae .fail
    xor eax, eax                ; octet value
    xor ecx, ecx                ; digit count
.digit_loop:
    cmp r8, rsi
    jae .digit_done
    movzx r10d, byte [rdi + r8]
    sub r10d, '0'
    cmp r10d, 9
    ja .digit_done
    imul eax, eax, 10
    add eax, r10d
    cmp eax, 255
    ja .fail
    inc ecx
    inc r8
    jmp .digit_loop
.digit_done:
    test ecx, ecx
    jz .fail
    mov [rdx + r9], al
    inc r9d
    cmp r9d, 4
    je .check_end
    cmp r8, rsi
    jae .fail
    cmp byte [rdi + r8], '.'
    jne .fail
    inc r8
    jmp .octet_loop
.check_end:
    cmp r8, rsi
    jne .fail
    xor eax, eax
    ret
.fail:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; dns_skip_name(rdi=pkt, rsi=pkt_len, rdx=off) -> rax = next offset or -1
; Skips a DNS wire-format domain name, handling labels and 0xC0 pointers.
; ----------------------------------------------------------------------------
dns_skip_name:
    xor r8d, r8d                ; label count guard
.loop:
    cmp rdx, rsi
    jae .fail
    movzx eax, byte [rdi + rdx]
    test eax, eax
    jz .zero_end
    mov ecx, eax
    and ecx, 0xC0
    cmp ecx, 0xC0
    je .ptr_end
    test ecx, ecx
    jnz .fail
    ; Standard label of length eax
    lea rdx, [rdx + rax + 1]
    cmp rdx, rsi
    ja .fail
    inc r8d
    cmp r8d, 128
    ja .fail
    jmp .loop
.zero_end:
    lea rax, [rdx + 1]
    ret
.ptr_end:
    lea rax, [rdx + 2]
    cmp rax, rsi
    ja .fail
    ret
.fail:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; dns_resolve(rdi=host_ptr, rsi=host_len, rdx=out_ipv4_netorder_ptr) -> rax
; Returns 0 on success (stores 4-byte network-order IPv4 at [rdx]), -1 on err.
; ----------------------------------------------------------------------------
; Stack frame layout (rbp-relative; rbx..r15 saved at [rbp-8..rbp-40]):
%define DNS_NS_IP       44      ; dword: nameserver IPv4 (net order)
%define DNS_TXID        48      ; word: 16-bit transaction ID
%define DNS_FD          52      ; dword: UDP socket fd
%define DNS_QLEN        56      ; dword: built DNS query length
%define DNS_SOCKADDR    72      ; 16 bytes: sockaddr_in
%define DNS_POLLFD      80      ; 8 bytes: struct pollfd
%define DNS_QUERY       592     ; 512 bytes: query packet
%define DNS_RESP        1104    ; 512 bytes: response packet
%define DNS_RESOLV      3152    ; 2048 bytes: /etc/resolv.conf buffer
%define DNS_HOST_PTR    3160    ; qword: saved host_ptr for cache store
%define DNS_HOST_LEN    3168    ; qword: saved host_len for cache store
%define DNS_FRAME       3128    ; 40 + 3128 = 3168 (divisible by 16)

dns_resolve:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, DNS_FRAME

    mov r12, rdi                ; host_ptr
    mov r13, rsi                ; host_len
    mov r14, rdx                ; out_ipv4_ptr
    mov dword [rbp - DNS_FD], -1

    ; Validate args
    test r12, r12
    jz .fail
    test r14, r14
    jz .fail
    test r13, r13
    jz .fail
    ; Strip single trailing dot if FQDN (e.g. "example.com.")
    cmp r13, 1
    jbe .len_chk
    cmp byte [r12 + r13 - 1], '.'
    jne .len_chk
    dec r13
.len_chk:
    cmp r13, 253
    ja .fail
    mov [rbp - DNS_HOST_PTR], r12
    mov [rbp - DNS_HOST_LEN], r13

    ; 1. Fast path: "localhost" (case-insensitive) -> 127.0.0.1
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel str_localhost]
    mov ecx, 9
    call str_eq_ci
    test rax, rax
    jz .check_ipv4_literal
    mov dword [r14], 0x0100007F
    xor eax, eax
    jmp .ret

.check_ipv4_literal:
    ; 2. Fast path: dotted-quad IPv4 literal
    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    call parse_ipv4
    test rax, rax
    jz .ret

    ; 2.5. Fast path: 16-entry in-memory DNS cache (0 syscalls)
    lea rbx, [rel dns_cache]
    mov r15d, DNS_CACHE_ENTRIES
.cache_scan:
    cmp dword [rbx + DNS_CE_VALID], 0
    je .cache_next
    mov ecx, [rbx + DNS_CE_HOST_LEN]
    cmp rcx, r13
    jne .cache_next
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rbx + DNS_CE_HOST]
    call str_eq_ci
    test rax, rax
    jz .cache_next
    mov eax, [rbx + DNS_CE_IP]
    mov [r14], eax
    xor eax, eax
    jmp .ret
.cache_next:
    add rbx, DNS_CE_SIZE
    dec r15d
    jnz .cache_scan

    ; 3. Read /etc/resolv.conf for first IPv4 nameserver (fallback 1.1.1.1)
    mov dword [rbp - DNS_NS_IP], 0x01010101
    mov edi, AT_FDCWD
    lea rsi, [rel path_resolv]
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
%ifdef AARCH64
    test rax, rax
    jns .have_resolv
    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    call android_resolve        ; 0 found, 1 no such host, -1 not Android
    test rax, rax
    jz .ret
    jg .fail
    jmp .build_query
.have_resolv:
%endif
    test rax, rax
    js .build_query
    mov rbx, rax                ; resolv fd
    mov rdi, rbx
    lea rsi, [rbp - DNS_RESOLV]
    mov edx, 2047
    call sys_read
    mov r15, rax                ; bytes read
    mov rdi, rbx
    call sys_close
    test r15, r15
    jle .build_query

    ; Scan resolv.conf line by line
    lea rbx, [rbp - DNS_RESOLV]
    lea r15, [rbx + r15]        ; end ptr
.rc_line:
    cmp rbx, r15
    jae .build_query
    ; Skip leading spaces/tabs
.rc_ws:
    cmp rbx, r15
    jae .build_query
    movzx eax, byte [rbx]
    cmp al, ' '
    je .rc_ws_next
    cmp al, 9
    je .rc_ws_next
    jmp .rc_chk_kw
.rc_ws_next:
    inc rbx
    jmp .rc_ws
.rc_chk_kw:
    cmp al, '#'
    je .rc_skip_line
    cmp al, 10
    je .rc_next_char
    cmp al, 13
    je .rc_next_char
    ; Need at least 11 bytes ("nameserver ")
    mov rax, r15
    sub rax, rbx
    cmp rax, 11
    jb .rc_skip_line
    mov rdi, rbx
    lea rsi, [rel str_nameserver]
    mov edx, 10
    call str_casecmp
    test rax, rax
    jnz .rc_skip_line
    movzx eax, byte [rbx + 10]
    cmp al, ' '
    je .rc_got_ns
    cmp al, 9
    jne .rc_skip_line
.rc_got_ns:
    add rbx, 11
    ; Skip whitespace before IP token
.rc_ip_ws:
    cmp rbx, r15
    jae .build_query
    movzx eax, byte [rbx]
    cmp al, ' '
    je .rc_ip_ws_next
    cmp al, 9
    je .rc_ip_ws_next
    jmp .rc_ip_tok
.rc_ip_ws_next:
    inc rbx
    jmp .rc_ip_ws
.rc_ip_tok:
    mov rdi, rbx                ; token start
.rc_ip_end:
    cmp rbx, r15
    jae .rc_ip_parse
    movzx eax, byte [rbx]
    cmp al, ' '
    jbe .rc_ip_parse
    cmp al, '#'
    je .rc_ip_parse
    inc rbx
    jmp .rc_ip_end
.rc_ip_parse:
    mov rsi, rbx
    sub rsi, rdi                ; token len
    lea rdx, [rbp - DNS_NS_IP]
    call parse_ipv4
    test rax, rax
    jz .build_query             ; found valid IPv4 nameserver
.rc_skip_line:
    cmp rbx, r15
    jae .build_query
    cmp byte [rbx], 10
    je .rc_next_char
    inc rbx
    jmp .rc_skip_line
.rc_next_char:
    inc rbx
    jmp .rc_line

.build_query:
    ; 4. Generate 2-byte random TXID
    lea rdi, [rbp - DNS_TXID]
    mov esi, 2
    xor edx, edx
    call sys_getrandom
    cmp rax, 2
    je .txid_ok
    call sys_now_us
    mov [rbp - DNS_TXID], ax
.txid_ok:
    ; Build 12-byte DNS header
    lea rbx, [rbp - DNS_QUERY]
    movzx eax, word [rbp - DNS_TXID]
    mov [rbx + 0], ax           ; TXID
    mov word [rbx + 2], 0x0001  ; Flags: 0x0100 BE (RD=1)
    mov word [rbx + 4], 0x0100  ; QDCOUNT = 1 (BE)
    mov word [rbx + 6], 0       ; ANCOUNT = 0
    mov word [rbx + 8], 0       ; NSCOUNT = 0
    mov word [rbx + 10], 0      ; ARCOUNT = 0

    ; Encode QNAME labels starting at offset 12
    mov r8d, 12                 ; qpos
    xor r9, r9                  ; host idx
.lbl_loop:
    cmp r9, r13
    jae .lbl_done
    mov r10d, r8d               ; save length-byte position
    inc r8d
    xor r11d, r11d              ; label len
.lbl_char:
    cmp r9, r13
    jae .lbl_end
    movzx eax, byte [r12 + r9]
    cmp al, '.'
    je .lbl_dot
    inc r11d
    cmp r11d, 63
    ja .fail
    mov [rbx + r8], al
    inc r8d
    inc r9
    jmp .lbl_char
.lbl_dot:
    inc r9
.lbl_end:
    test r11d, r11d
    jz .fail                    ; empty label (e.g. "..")
    mov [rbx + r10], r11b
    jmp .lbl_loop
.lbl_done:
    mov byte [rbx + r8], 0      ; root label terminator
    inc r8d
    mov word [rbx + r8], 0x0100 ; QTYPE = A (1, BE)
    mov word [rbx + r8 + 2], 0x0100 ; QCLASS = IN (1, BE)
    add r8d, 4
    mov [rbp - DNS_QLEN], r8d

    ; 5. Open UDP socket
    mov edi, AF_INET
    mov esi, SOCK_DGRAM
    xor edx, edx
    call sys_socket
    test rax, rax
    js .fail
    mov [rbp - DNS_FD], eax

    ; Fill sockaddr_in (nameserver:53)
    lea rbx, [rbp - DNS_SOCKADDR]
    mov word [rbx + 0], AF_INET
    mov word [rbx + 2], 0x3500  ; port 53 in network byte order
    mov eax, [rbp - DNS_NS_IP]
    mov [rbx + 4], eax
    mov qword [rbx + 8], 0

    ; 6. Send & poll with up to 2 retries (3 total attempts)
    mov r15d, 3
.try_loop:
    mov edi, [rbp - DNS_FD]
    lea rsi, [rbp - DNS_QUERY]
    mov edx, [rbp - DNS_QLEN]
    xor ecx, ecx
    lea r8, [rbp - DNS_SOCKADDR]
    mov r9d, 16
    call sys_sendto
    test rax, rax
    js .close_fail

.poll_wait:
    lea rdi, [rbp - DNS_POLLFD]
    mov eax, [rbp - DNS_FD]
    mov [rdi + 0], eax
    mov word [rdi + 4], POLLIN
    mov word [rdi + 6], 0
    mov esi, 1
    mov edx, 3000               ; 3000 ms timeout
    call sys_poll
    cmp rax, -EINTR
    je .poll_wait
    test rax, rax
    js .close_fail
    jz .next_try                ; timeout
    test word [rbp - DNS_POLLFD + 6], POLLIN
    jz .next_try

    ; Receive UDP response
    mov edi, [rbp - DNS_FD]
    lea rsi, [rbp - DNS_RESP]
    mov edx, 512
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call sys_recvfrom
    cmp rax, 12
    jl .next_try
    mov r12, rax                ; rlen (r12 no longer needs host_ptr)

    ; Validate TXID, QR=1, RCODE=0, ANCOUNT>=1
    lea rbx, [rbp - DNS_RESP]
    movzx eax, word [rbx + 0]
    cmp ax, [rbp - DNS_TXID]
    jne .next_try
    test byte [rbx + 2], 0x80   ; QR=1?
    jz .close_fail
    test byte [rbx + 3], 0x0F   ; RCODE==0?
    jnz .close_fail

    ; QDCOUNT & ANCOUNT (big-endian)
    movzx r8d, word [rbx + 4]
    rol r8w, 8                  ; qdcount
    movzx r9d, word [rbx + 6]
    rol r9w, 8                  ; ancount
    test r9d, r9d
    jz .close_fail

    ; Skip Question section
    mov r13d, 12                ; offset
.skip_q:
    test r8d, r8d
    jz .parse_ans
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    push r8
    push r9
    call dns_skip_name
    pop r9
    pop r8
    test rax, rax
    js .close_fail
    add rax, 4                  ; skip QTYPE + QCLASS
    cmp rax, r12
    ja .close_fail
    mov r13, rax
    dec r8d
    jmp .skip_q

.parse_ans:
    test r9d, r9d
    jz .close_fail
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    push r9
    call dns_skip_name
    pop r9
    test rax, rax
    js .close_fail
    mov r13, rax
    ; Need 10-byte RR header: TYPE(2), CLASS(2), TTL(4), RDLENGTH(2)
    lea rax, [r13 + 10]
    cmp rax, r12
    ja .close_fail
    movzx eax, word [rbx + r13 + 0]
    rol ax, 8                   ; TYPE
    movzx ecx, word [rbx + r13 + 2]
    rol cx, 8                   ; CLASS
    movzx edx, word [rbx + r13 + 8]
    rol dx, 8                   ; RDLENGTH
    add r13, 10
    lea r10, [r13 + rdx]
    cmp r10, r12
    ja .close_fail

    ; Check TYPE == 1 (A), CLASS == 1 (IN), RDLENGTH == 4
    cmp eax, 1
    jne .skip_rdata
    cmp ecx, 1
    jne .skip_rdata
    cmp edx, 4
    jne .skip_rdata

    ; Found A record! Copy 4 IPv4 bytes in network byte order
    mov eax, [rbx + r13]
    mov [r14], eax

    ; Store into dns_cache[dns_cache_next++ & 15]
    mov edx, [rel dns_cache_next]
    mov ecx, edx
    inc edx
    and edx, DNS_CACHE_ENTRIES - 1
    mov [rel dns_cache_next], edx
    imul rcx, rcx, DNS_CE_SIZE
    lea rdi, [rel dns_cache]
    add rdi, rcx
    mov dword [rdi + DNS_CE_VALID], 1
    mov [rdi + DNS_CE_IP], eax
    mov rcx, [rbp - DNS_HOST_LEN]
    mov [rdi + DNS_CE_HOST_LEN], ecx
    mov rsi, [rbp - DNS_HOST_PTR]
    lea rdi, [rdi + DNS_CE_HOST]
    cld
    rep movsb

    mov edi, [rbp - DNS_FD]
    call sys_close
    xor eax, eax
    jmp .ret

.skip_rdata:
    mov r13, r10
    dec r9d
    jmp .parse_ans

.next_try:
    dec r15d
    jnz .try_loop

.close_fail:
    mov edi, [rbp - DNS_FD]
    test edi, edi
    js .fail
    call sys_close
.fail:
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
