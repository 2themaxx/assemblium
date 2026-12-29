// Translated from src/net/dns.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/dns.asm - Pure x86-64 Assembly UDP DNS A-record resolver
// Resolves localhost, dotted-quad IPv4 literals, or queries nameserver from
// /etc/resolv.conf (fallback 1.1.1.1) over UDP port 53.

.section .rodata, "a", %progbits
.balign 4
path_resolv:
    .ascii "/etc/resolv.conf"
    .byte 0
str_localhost:
    .ascii "localhost"
str_nameserver:
    .ascii "nameserver"

.section .bss, "aw", %nobits
.balign 8
.balign 8
dns_cache_next:
    .skip 4
dns_cache_pad:
    .skip 4
dns_cache:
    .skip 4352

.section .text, "ax", %progbits
.balign 16

.global dns_resolve

// ----------------------------------------------------------------------------
// parse_ipv4(rdi=str, rsi=len, rdx=out_u32_ptr) -> rax = 0 ok, -1 err
// Parses dotted-quad IPv4 "a.b.c.d" (each 0..255) into network byte order.
// ----------------------------------------------------------------------------
parse_ipv4:
    mov w4, #0    // idx in str
    mov w5, #0    // octet index (0..3)
parse_ipv4.octet_loop:
    cmp x4, x1
    b.hs parse_ipv4.fail
    mov w8, #0    // octet value
    mov w3, #0    // digit count
parse_ipv4.digit_loop:
    cmp x4, x1
    b.hs parse_ipv4.digit_done
    ldrb w9, [x0, x4]
    sub w9, w9, #48
    cmp w9, #9
    b.hi parse_ipv4.digit_done
    mov w13, #10
    mul w8, w8, w13
    add w8, w8, w9
    cmp w8, #255
    b.hi parse_ipv4.fail
    add w3, w3, #1
    add x4, x4, #1
    b parse_ipv4.digit_loop
parse_ipv4.digit_done:
    cbz w3, parse_ipv4.fail
    strb w8, [x2, x5]
    add w5, w5, #1
    cmp w5, #4
    b.eq parse_ipv4.check_end
    cmp x4, x1
    b.hs parse_ipv4.fail
    ldrb w14, [x0, x4]
    cmp w14, #46
    b.ne parse_ipv4.fail
    add x4, x4, #1
    b parse_ipv4.octet_loop
parse_ipv4.check_end:
    cmp x4, x1
    b.ne parse_ipv4.fail
    mov w8, #0
    return
parse_ipv4.fail:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// dns_skip_name(rdi=pkt, rsi=pkt_len, rdx=off) -> rax = next offset or -1
// Skips a DNS wire-format domain name, handling labels and 0xC0 pointers.
// ----------------------------------------------------------------------------
dns_skip_name:
    mov w4, #0    // label count guard
dns_skip_name.loop:
    cmp x2, x1
    b.hs dns_skip_name.fail
    ldrb w8, [x0, x2]
    cbz w8, dns_skip_name.zero_end
    mov w3, w8
    and w3, w3, #0xc0
    cmp w3, #192
    b.eq dns_skip_name.ptr_end
    cbnz w3, dns_skip_name.fail
// Standard label of length eax
    add x2, x2, x8
    add x2, x2, #1
    cmp x2, x1
    b.hi dns_skip_name.fail
    add w4, w4, #1
    cmp w4, #128
    b.hi dns_skip_name.fail
    b dns_skip_name.loop
dns_skip_name.zero_end:
    add x8, x2, #1
    return
dns_skip_name.ptr_end:
    add x8, x2, #2
    cmp x8, x1
    b.hi dns_skip_name.fail
    return
dns_skip_name.fail:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// dns_resolve(rdi=host_ptr, rsi=host_len, rdx=out_ipv4_netorder_ptr) -> rax
// Returns 0 on success (stores 4-byte network-order IPv4 at [rdx]), -1 on err.
// ----------------------------------------------------------------------------
// Stack frame layout (rbp-relative; rbx..r15 saved at [rbp-8..rbp-40]):

dns_resolve:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #3128    // sub rsp, DNS_FRAME

    mov x21, x0    // host_ptr
    mov x22, x1    // host_len
    mov x23, x2    // out_ipv4_ptr
    mov w14, #-1    // mov dword [rbp - DNS_FD], -1
    str w14, [x20, #-52]

// Validate args
    cbz x21, dns_resolve.fail
    cbz x23, dns_resolve.fail
    cbz x22, dns_resolve.fail
// Strip single trailing dot if FQDN (e.g. "example.com.")
    cmp x22, #1
    b.ls dns_resolve.len_chk
    add x16, x21, x22
    ldrb w14, [x16, #-1]
    cmp w14, #46
    b.ne dns_resolve.len_chk
    sub x22, x22, #1
dns_resolve.len_chk:
    cmp x22, #253
    b.hi dns_resolve.fail
    sub x16, x20, #3160    // mov [rbp - DNS_HOST_PTR], r12
    str x21, [x16]
    sub x16, x20, #3168    // mov [rbp - DNS_HOST_LEN], r13
    str x22, [x16]

// 1. Fast path: "localhost" (case-insensitive) -> 127.0.0.1
    mov x0, x21
    mov x1, x22
    adrp x2, str_localhost
    add x2, x2, :lo12:str_localhost
    mov w3, #9
    call str_eq_ci
    cbz x8, dns_resolve.check_ipv4_literal
    movz w14, #0x7f
    movk w14, #0x100, lsl #16
    str w14, [x23]
    mov w8, #0
    b dns_resolve.ret

dns_resolve.check_ipv4_literal:
// 2. Fast path: dotted-quad IPv4 literal
    mov x0, x21
    mov x1, x22
    mov x2, x23
    call parse_ipv4
    cbz x8, dns_resolve.ret

// 2.5. Fast path: 16-entry in-memory DNS cache (0 syscalls)
    adrp x19, dns_cache
    add x19, x19, :lo12:dns_cache
    mov w24, #16    // mov r15d, DNS_CACHE_ENTRIES
dns_resolve.cache_scan:
    // cmp dword [rbx + DNS_CE_VALID], 0
    ldr w14, [x19]
    cbz w14, dns_resolve.cache_next
    ldr w3, [x19, #8]    // mov ecx, [rbx + DNS_CE_HOST_LEN]
    cmp x3, x22
    b.ne dns_resolve.cache_next
    mov x0, x21
    mov x1, x22
    add x2, x19, #16    // lea rdx, [rbx + DNS_CE_HOST]
    call str_eq_ci
    cbz x8, dns_resolve.cache_next
    ldr w8, [x19, #4]    // mov eax, [rbx + DNS_CE_IP]
    str w8, [x23]
    mov w8, #0
    b dns_resolve.ret
dns_resolve.cache_next:
    add x19, x19, #272    // add rbx, DNS_CE_SIZE
    subs w24, w24, #1
    b.ne dns_resolve.cache_scan

// 3. Read /etc/resolv.conf for first IPv4 nameserver (fallback 1.1.1.1)
    mov w14, #0x1010101    // mov dword [rbp - DNS_NS_IP], 0x01010101
    str w14, [x20, #-44]
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, path_resolv
    add x1, x1, :lo12:path_resolv
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.pl dns_resolve.have_resolv
    mov x0, x21
    mov x1, x22
    mov x2, x23
    call android_resolve    // 0 found, 1 no such host, -1 not Android
    cmp x8, #0
    b.eq dns_resolve.ret
    b.gt dns_resolve.fail
    b dns_resolve.build_query
dns_resolve.have_resolv:
    cmp x8, #0
    b.mi dns_resolve.build_query
    mov x19, x8    // resolv fd
    mov x0, x19
    sub x1, x20, #3152    // lea rsi, [rbp - DNS_RESOLV]
    mov w2, #2047
    call sys_read
    mov x24, x8    // bytes read
    mov x0, x19
    call sys_close
    cmp x24, #0
    b.le dns_resolve.build_query

// Scan resolv.conf line by line
    sub x19, x20, #3152    // lea rbx, [rbp - DNS_RESOLV]
    add x24, x19, x24    // end ptr
dns_resolve.rc_line:
    cmp x19, x24
    b.hs dns_resolve.build_query
// Skip leading spaces/tabs
dns_resolve.rc_ws:
    cmp x19, x24
    b.hs dns_resolve.build_query
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq dns_resolve.rc_ws_next
    and w14, w8, #0xff
    cmp w14, #9
    b.eq dns_resolve.rc_ws_next
    b dns_resolve.rc_chk_kw
dns_resolve.rc_ws_next:
    add x19, x19, #1
    b dns_resolve.rc_ws
dns_resolve.rc_chk_kw:
    and w14, w8, #0xff
    cmp w14, #35
    b.eq dns_resolve.rc_skip_line
    and w14, w8, #0xff
    cmp w14, #10
    b.eq dns_resolve.rc_next_char
    and w14, w8, #0xff
    cmp w14, #13
    b.eq dns_resolve.rc_next_char
// Need at least 11 bytes ("nameserver ")
    mov x8, x24
    sub x8, x8, x19
    cmp x8, #11
    b.lo dns_resolve.rc_skip_line
    mov x0, x19
    adrp x1, str_nameserver
    add x1, x1, :lo12:str_nameserver
    mov w2, #10
    call str_casecmp
    cbnz x8, dns_resolve.rc_skip_line
    ldrb w8, [x19, #10]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq dns_resolve.rc_got_ns
    and w14, w8, #0xff
    cmp w14, #9
    b.ne dns_resolve.rc_skip_line
dns_resolve.rc_got_ns:
    add x19, x19, #11
// Skip whitespace before IP token
dns_resolve.rc_ip_ws:
    cmp x19, x24
    b.hs dns_resolve.build_query
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq dns_resolve.rc_ip_ws_next
    and w14, w8, #0xff
    cmp w14, #9
    b.eq dns_resolve.rc_ip_ws_next
    b dns_resolve.rc_ip_tok
dns_resolve.rc_ip_ws_next:
    add x19, x19, #1
    b dns_resolve.rc_ip_ws
dns_resolve.rc_ip_tok:
    mov x0, x19    // token start
dns_resolve.rc_ip_end:
    cmp x19, x24
    b.hs dns_resolve.rc_ip_parse
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls dns_resolve.rc_ip_parse
    and w14, w8, #0xff
    cmp w14, #35
    b.eq dns_resolve.rc_ip_parse
    add x19, x19, #1
    b dns_resolve.rc_ip_end
dns_resolve.rc_ip_parse:
    mov x1, x19
    sub x1, x1, x0    // token len
    sub x2, x20, #44    // lea rdx, [rbp - DNS_NS_IP]
    call parse_ipv4
    cbz x8, dns_resolve.build_query    // found valid IPv4 nameserver
dns_resolve.rc_skip_line:
    cmp x19, x24
    b.hs dns_resolve.build_query
    ldrb w14, [x19]
    cmp w14, #10
    b.eq dns_resolve.rc_next_char
    add x19, x19, #1
    b dns_resolve.rc_skip_line
dns_resolve.rc_next_char:
    add x19, x19, #1
    b dns_resolve.rc_line

dns_resolve.build_query:
// 4. Generate 2-byte random TXID
    sub x0, x20, #48    // lea rdi, [rbp - DNS_TXID]
    mov w1, #2
    mov w2, #0
    call sys_getrandom
    cmp x8, #2
    b.eq dns_resolve.txid_ok
    call sys_now_us
    strh w8, [x20, #-48]    // mov [rbp - DNS_TXID], ax
dns_resolve.txid_ok:
// Build 12-byte DNS header
    sub x19, x20, #592    // lea rbx, [rbp - DNS_QUERY]
    ldrh w8, [x20, #-48]    // movzx eax, word [rbp - DNS_TXID]
    strh w8, [x19]    // TXID
    mov w14, #1    // Flags: 0x0100 BE (RD=1)
    strh w14, [x19, #2]
    mov w14, #256    // QDCOUNT = 1 (BE)
    strh w14, [x19, #4]
    strh wzr, [x19, #6]    // ANCOUNT = 0
    strh wzr, [x19, #8]    // NSCOUNT = 0
    strh wzr, [x19, #10]    // ARCOUNT = 0

// Encode QNAME labels starting at offset 12
    mov w4, #12    // qpos
    mov w5, #0    // host idx
dns_resolve.lbl_loop:
    cmp x5, x22
    b.hs dns_resolve.lbl_done
    mov w9, w4    // save length-byte position
    add w4, w4, #1
    mov w10, #0    // label len
dns_resolve.lbl_char:
    cmp x5, x22
    b.hs dns_resolve.lbl_end
    ldrb w8, [x21, x5]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq dns_resolve.lbl_dot
    add w10, w10, #1
    cmp w10, #63
    b.hi dns_resolve.fail
    strb w8, [x19, x4]
    add w4, w4, #1
    add x5, x5, #1
    b dns_resolve.lbl_char
dns_resolve.lbl_dot:
    add x5, x5, #1
dns_resolve.lbl_end:
    cbz w10, dns_resolve.fail    // empty label (e.g. "..")
    strb w10, [x19, x9]
    b dns_resolve.lbl_loop
dns_resolve.lbl_done:
    strb wzr, [x19, x4]    // root label terminator
    add w4, w4, #1
    mov w14, #256    // QTYPE = A (1, BE)
    strh w14, [x19, x4]
    mov w14, #256    // QCLASS = IN (1, BE)
    add x16, x19, x4
    strh w14, [x16, #2]
    add w4, w4, #4
    str w4, [x20, #-56]    // mov [rbp - DNS_QLEN], r8d

// 5. Open UDP socket
    mov w0, #2    // mov edi, AF_INET
    mov w1, #2    // mov esi, SOCK_DGRAM
    mov w2, #0
    call sys_socket
    cmp x8, #0
    b.mi dns_resolve.fail
    str w8, [x20, #-52]    // mov [rbp - DNS_FD], eax

// Fill sockaddr_in (nameserver:53)
    sub x19, x20, #72    // lea rbx, [rbp - DNS_SOCKADDR]
    mov w14, #2    // mov word [rbx + 0], AF_INET
    strh w14, [x19]
    mov w14, #13568    // port 53 in network byte order
    strh w14, [x19, #2]
    ldr w8, [x20, #-44]    // mov eax, [rbp - DNS_NS_IP]
    str w8, [x19, #4]
    str xzr, [x19, #8]

// 6. Send & poll with up to 2 retries (3 total attempts)
    mov w24, #3
dns_resolve.try_loop:
    ldr w0, [x20, #-52]    // mov edi, [rbp - DNS_FD]
    sub x1, x20, #592    // lea rsi, [rbp - DNS_QUERY]
    ldr w2, [x20, #-56]    // mov edx, [rbp - DNS_QLEN]
    mov w3, #0
    sub x4, x20, #72    // lea r8, [rbp - DNS_SOCKADDR]
    mov w5, #16
    call sys_sendto
    cmp x8, #0
    b.mi dns_resolve.close_fail

dns_resolve.poll_wait:
    sub x0, x20, #80    // lea rdi, [rbp - DNS_POLLFD]
    ldr w8, [x20, #-52]    // mov eax, [rbp - DNS_FD]
    str w8, [x0]
    mov w14, #1
    strh w14, [x0, #4]
    strh wzr, [x0, #6]
    mov w1, #1
    mov w2, #3000    // 3000 ms timeout
    call sys_poll
    cmn x8, #4
    b.eq dns_resolve.poll_wait
    cmp x8, #0
    b.mi dns_resolve.close_fail
    b.eq dns_resolve.next_try    // timeout
    ldrh w14, [x20, #-74]    // test word [rbp - DNS_POLLFD + 6], POLLIN
    tst w14, #0x1
    b.eq dns_resolve.next_try

// Receive UDP response
    ldr w0, [x20, #-52]    // mov edi, [rbp - DNS_FD]
    sub x1, x20, #1104    // lea rsi, [rbp - DNS_RESP]
    mov w2, #512
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call sys_recvfrom
    cmp x8, #12
    b.lt dns_resolve.next_try
    mov x21, x8    // rlen (r12 no longer needs host_ptr)

// Validate TXID, QR=1, RCODE=0, ANCOUNT>=1
    sub x19, x20, #1104    // lea rbx, [rbp - DNS_RESP]
    ldrh w8, [x19]
    and w14, w8, #0xffff    // cmp ax, [rbp - DNS_TXID]
    ldrh w15, [x20, #-48]
    cmp w14, w15
    b.ne dns_resolve.next_try
    ldrb w14, [x19, #2]    // QR=1?
    tst w14, #0x80
    b.eq dns_resolve.close_fail
    ldrb w14, [x19, #3]    // RCODE==0?
    tst w14, #0xf
    b.ne dns_resolve.close_fail

// QDCOUNT & ANCOUNT (big-endian)
    ldrh w4, [x19, #4]
    rev16 w14, w4    // qdcount
    bfi x4, x14, #0, #16
    ldrh w5, [x19, #6]
    rev16 w14, w5    // ancount
    bfi x5, x14, #0, #16
    cbz w5, dns_resolve.close_fail

// Skip Question section
    mov w22, #12    // offset
dns_resolve.skip_q:
    cbz w4, dns_resolve.parse_ans
    mov x0, x19
    mov x1, x21
    mov x2, x22
    stp x5, x4, [x28, #-16]!
    call dns_skip_name
    ldp x5, x4, [x28], #16
    cmp x8, #0
    b.mi dns_resolve.close_fail
    add x8, x8, #4    // skip QTYPE + QCLASS
    cmp x8, x21
    b.hi dns_resolve.close_fail
    mov x22, x8
    sub w4, w4, #1
    b dns_resolve.skip_q

dns_resolve.parse_ans:
    cbz w5, dns_resolve.close_fail
    mov x0, x19
    mov x1, x21
    mov x2, x22
    str x5, [x28, #-8]!
    call dns_skip_name
    ldr x5, [x28], #8
    cmp x8, #0
    b.mi dns_resolve.close_fail
    mov x22, x8
// Need 10-byte RR header: TYPE(2), CLASS(2), TTL(4), RDLENGTH(2)
    add x8, x22, #10
    cmp x8, x21
    b.hi dns_resolve.close_fail
    ldrh w8, [x19, x22]
    rev16 w14, w8    // TYPE
    bfi x8, x14, #0, #16
    add x16, x19, x22
    ldrh w3, [x16, #2]
    rev16 w14, w3    // CLASS
    bfi x3, x14, #0, #16
    add x16, x19, x22
    ldrh w2, [x16, #8]
    rev16 w14, w2    // RDLENGTH
    bfi x2, x14, #0, #16
    add x22, x22, #10
    add x9, x22, x2
    cmp x9, x21
    b.hi dns_resolve.close_fail

// Check TYPE == 1 (A), CLASS == 1 (IN), RDLENGTH == 4
    cmp w8, #1
    b.ne dns_resolve.skip_rdata
    cmp w3, #1
    b.ne dns_resolve.skip_rdata
    cmp w2, #4
    b.ne dns_resolve.skip_rdata

// Found A record! Copy 4 IPv4 bytes in network byte order
    ldr w8, [x19, x22]
    str w8, [x23]

// Store into dns_cache[dns_cache_next++ & 15]
    adrp x16, dns_cache_next
    ldr w2, [x16, :lo12:dns_cache_next]
    mov w3, w2
    add w2, w2, #1
    and w2, w2, #0xf    // and edx, DNS_CACHE_ENTRIES - 1
    adrp x16, dns_cache_next
    str w2, [x16, :lo12:dns_cache_next]
    mov x13, #272    // imul rcx, rcx, DNS_CE_SIZE
    mul x3, x3, x13
    adrp x0, dns_cache
    add x0, x0, :lo12:dns_cache
    add x0, x0, x3
    mov w14, #1    // mov dword [rdi + DNS_CE_VALID], 1
    str w14, [x0]
    str w8, [x0, #4]    // mov [rdi + DNS_CE_IP], eax
    sub x16, x20, #3168    // mov rcx, [rbp - DNS_HOST_LEN]
    ldr x3, [x16]
    str w3, [x0, #8]    // mov [rdi + DNS_CE_HOST_LEN], ecx
    sub x16, x20, #3160    // mov rsi, [rbp - DNS_HOST_PTR]
    ldr x1, [x16]
    add x0, x0, #16    // lea rdi, [rdi + DNS_CE_HOST]
    bl __rep_movsb

    ldr w0, [x20, #-52]    // mov edi, [rbp - DNS_FD]
    call sys_close
    mov w8, #0
    b dns_resolve.ret

dns_resolve.skip_rdata:
    mov x22, x9
    sub w5, w5, #1
    b dns_resolve.parse_ans

dns_resolve.next_try:
    subs w24, w24, #1
    b.ne dns_resolve.try_loop

dns_resolve.close_fail:
    ldr w0, [x20, #-52]    // mov edi, [rbp - DNS_FD]
    cmp w0, #0
    b.mi dns_resolve.fail
    call sys_close
dns_resolve.fail:
    mov x8, #-1
dns_resolve.ret:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
