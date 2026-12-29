// Translated from src/util.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/util.asm - String, integer conversion, URL parsing/resolution, I/O helpers

.section .rodata, "a", %progbits
.balign 4
hex_digits:
    .ascii "0123456789abcdef"
str_http_pre:
    .ascii "http://"
str_https_pre:
    .ascii "https://"
str_file_pre:
    .ascii "file://"

.section .text, "ax", %progbits
.balign 16

.global str_len
.global str_cmp
.global str_ncmp
.global str_casecmp
.global str_eq
.global str_eq_ci
.global str_find_char
.global str_find_substr
.global str_find_substr_ci
.global u64_to_dec
.global i64_to_dec
.global u64_to_hex
.global dec_to_i64
.global hex_to_u64
.global url_parse
.global url_resolve
.global url_encode
.global print_str
.global print_cstr
.global print_u64

// ----------------------------------------------------------------------------
// str_len(rdi=cstr) -> rax = length
// ----------------------------------------------------------------------------
str_len:
    mov w8, #0
str_len.loop:
    ldrb w14, [x0, x8]
    cbz w14, str_len.done
    add x8, x8, #1
    b str_len.loop
str_len.done:
    return

// ----------------------------------------------------------------------------
// str_cmp(rdi=a, rsi=b) -> rax
// ----------------------------------------------------------------------------
str_cmp:
str_cmp.loop:
    ldrb w8, [x0]
    ldrb w3, [x1]
    cmp w8, w3
    b.ne str_cmp.diff
    cbz w8, str_cmp.eq
    add x0, x0, #1
    add x1, x1, #1
    b str_cmp.loop
str_cmp.eq:
    mov w8, #0
    return
str_cmp.diff:
    sub w8, w8, w3
    sxtw x8, w8
    return

// ----------------------------------------------------------------------------
// str_ncmp(rdi=a, rsi=b, rdx=n) -> rax
// ----------------------------------------------------------------------------
str_ncmp:
    mov w8, #0
    cbz x2, str_ncmp.done
str_ncmp.loop:
    ldrb w8, [x0]
    ldrb w3, [x1]
    cmp w8, w3
    b.ne str_ncmp.diff
    cbz w8, str_ncmp.eq
    add x0, x0, #1
    add x1, x1, #1
    subs x2, x2, #1
    b.ne str_ncmp.loop
str_ncmp.eq:
    mov w8, #0
    return
str_ncmp.diff:
    sub w8, w8, w3
    sxtw x8, w8
str_ncmp.done:
    return

// ----------------------------------------------------------------------------
// str_casecmp(rdi=a, rsi=b, rdx=n) -> rax = 0 if equal (ASCII CI)
// ----------------------------------------------------------------------------
str_casecmp:
    mov w8, #0
    cbz x2, str_casecmp.done
str_casecmp.loop:
    ldrb w8, [x0]
    ldrb w3, [x1]
// lowercase al
    and w14, w8, #0xff
    cmp w14, #65
    b.lo str_casecmp.a_ok
    and w14, w8, #0xff
    cmp w14, #90
    b.hi str_casecmp.a_ok
    add w14, w8, #32
    bfi x8, x14, #0, #8
str_casecmp.a_ok:
    and w14, w3, #0xff
    cmp w14, #65
    b.lo str_casecmp.c_ok
    and w14, w3, #0xff
    cmp w14, #90
    b.hi str_casecmp.c_ok
    add w14, w3, #32
    bfi x3, x14, #0, #8
str_casecmp.c_ok:
    cmp w8, w3
    b.ne str_casecmp.diff
    add x0, x0, #1
    add x1, x1, #1
    subs x2, x2, #1
    b.ne str_casecmp.loop
    mov w8, #0
    return
str_casecmp.diff:
    sub w8, w8, w3
    sxtw x8, w8
str_casecmp.done:
    return

// ----------------------------------------------------------------------------
// str_eq(rdi=a, rsi=alen, rdx=b, rcx=blen) -> rax = 1 if equal else 0
// ----------------------------------------------------------------------------
str_eq:
    cmp x1, x3
    b.ne str_eq.no
    cbz x1, str_eq.yes
str_eq.loop:
    ldrb w14, [x0]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x2]
    cmp w14, w15
    b.ne str_eq.no
    add x0, x0, #1
    add x2, x2, #1
    subs x1, x1, #1
    b.ne str_eq.loop
str_eq.yes:
    mov w8, #1
    return
str_eq.no:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// str_eq_ci(rdi=a, rsi=alen, rdx=b, rcx=blen) -> rax = 1 if equal CI else 0
// ----------------------------------------------------------------------------
str_eq_ci:
    cmp x1, x3
    b.ne str_eq_ci.no
    mov x4, x1
    mov x1, x2
    mov x2, x4
    call str_casecmp
    cbnz x8, str_eq_ci.no
    mov w8, #1
    return
str_eq_ci.no:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// str_find_char(rdi=buf, rsi=len, rdx=ch) -> rax = index or -1
// ----------------------------------------------------------------------------
str_find_char:
    mov w3, #0
str_find_char.loop:
    cmp x3, x1
    b.hs str_find_char.not_found
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    and w15, w2, #0xff
    cmp w14, w15
    b.eq str_find_char.found
    add x3, x3, #1
    b str_find_char.loop
str_find_char.found:
    mov x8, x3
    return
str_find_char.not_found:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// str_find_substr(rdi=hay, rsi=hay_len, rdx=needle, rcx=needle_len) -> rax = idx or -1
// ----------------------------------------------------------------------------
str_find_substr:
    cbz x3, str_find_substr.zero
    cmp x3, x1
    b.hi str_find_substr.not_found
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // hay
    mov x21, x1
    sub x21, x21, x3    // max start index
    mov x22, x2    // needle
    mov x23, x3    // needle_len
    mov w4, #0    // i
str_find_substr.outer:
    cmp x4, x21
    b.hi str_find_substr.fail
    mov w5, #0    // j
str_find_substr.inner:
    cmp x5, x23
    b.hs str_find_substr.match
    ldrb w14, [x19, x4]
    bfi x8, x14, #0, #8
// wait: need [rbx + r8 + r9]
    add x9, x19, x4
    ldrb w14, [x9, x5]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x22, x5]
    cmp w14, w15
    b.ne str_find_substr.next
    add x5, x5, #1
    b str_find_substr.inner
str_find_substr.next:
    add x4, x4, #1
    b str_find_substr.outer
str_find_substr.match:
    mov x8, x4
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
str_find_substr.fail:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
str_find_substr.not_found:
    mov x8, #-1
    return
str_find_substr.zero:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// str_find_substr_ci(rdi=hay, rsi=hay_len, rdx=needle, rcx=needle_len) -> rax = idx or -1
// ----------------------------------------------------------------------------
str_find_substr_ci:
    cbz x3, str_find_substr_ci.zero
    cmp x3, x1
    b.hi str_find_substr_ci.not_found
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    sub x21, x21, x3
    mov x22, x2
    mov x23, x3
    mov w24, #0
str_find_substr_ci.outer:
    cmp x24, x21
    b.hi str_find_substr_ci.fail
    add x0, x19, x24
    mov x1, x22
    mov x2, x23
    call str_casecmp
    cbz x8, str_find_substr_ci.match
    add x24, x24, #1
    b str_find_substr_ci.outer
str_find_substr_ci.match:
    mov x8, x24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
str_find_substr_ci.fail:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
str_find_substr_ci.not_found:
    mov x8, #-1
    return
str_find_substr_ci.zero:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// u64_to_dec(rdi=val, rsi=buf) -> rax = length (writes NUL-terminated ASCII)
// ----------------------------------------------------------------------------
u64_to_dec:
    sub x28, x28, #32
    mov x8, x0
    add x4, x28, #31
    mov w3, #0    // digit count
    mov w5, #10
    cbnz x8, u64_to_dec.div_loop
    mov w14, #48
    strb w14, [x1]
    strb wzr, [x1, #1]
    mov w8, #1
    add x28, x28, #32
    return
u64_to_dec.div_loop:
    mov w2, #0
    udiv x12, x8, x5
    msub x2, x12, x5, x8
    mov x8, x12
    add w14, w2, #48
    bfi x2, x14, #0, #8
    strb w2, [x4]
    sub x4, x4, #1
    add x3, x3, #1
    cbnz x8, u64_to_dec.div_loop
// Copy digits forward into rsi
    add x4, x4, #1
    mov x8, x3
    mov w2, #0
u64_to_dec.copy:
    cmp x2, x3
    b.hs u64_to_dec.done
    ldrb w14, [x4, x2]
    bfi x9, x14, #0, #8
    strb w9, [x1, x2]
    add x2, x2, #1
    b u64_to_dec.copy
u64_to_dec.done:
    strb wzr, [x1, x3]
    add x28, x28, #32
    return

// ----------------------------------------------------------------------------
// i64_to_dec(rdi=val, rsi=buf) -> rax = length
// ----------------------------------------------------------------------------
i64_to_dec:
    cmp x0, #0
    b.pl u64_to_dec
    mov w14, #45
    strb w14, [x1]
    add x1, x1, #1
    neg x0, x0
    call u64_to_dec
    add x8, x8, #1
    return

// ----------------------------------------------------------------------------
// u64_to_hex(rdi=val, rsi=buf, rdx=min_digits) -> rax = length
// ----------------------------------------------------------------------------
u64_to_hex:
    sub x28, x28, #32
    adrp x5, hex_digits
    add x5, x5, :lo12:hex_digits
    mov x8, x0
    add x4, x28, #31
    mov w3, #0
    cmp x2, #1
    b.ge u64_to_hex.loop
    mov w2, #1
u64_to_hex.loop:
    mov x9, x8
    and w9, w9, #0xf
    ldrb w14, [x5, x9]
    bfi x9, x14, #0, #8
    strb w9, [x4]
    sub x4, x4, #1
    add x3, x3, #1
    lsr x8, x8, #4
    cbnz x8, u64_to_hex.loop
    cmp x3, x2
    b.lo u64_to_hex.loop
    add x4, x4, #1
    mov x8, x3
    mov w9, #0
u64_to_hex.copy:
    cmp x9, x3
    b.hs u64_to_hex.done
    ldrb w14, [x4, x9]
    bfi x10, x14, #0, #8
    strb w10, [x1, x9]
    add x9, x9, #1
    b u64_to_hex.copy
u64_to_hex.done:
    strb wzr, [x1, x3]
    add x28, x28, #32
    return

// ----------------------------------------------------------------------------
// dec_to_i64(rdi=buf, rsi=len, rdx=out_val_ptr) -> rax = chars consumed
// ----------------------------------------------------------------------------
dec_to_i64:
    mov w4, #0    // idx
    mov w5, #0    // neg flag
    mov w8, #0    // acc
// skip leading spaces
dec_to_i64.ws:
    cmp x4, x1
    b.hs dec_to_i64.finish
    ldrb w3, [x0, x4]
    and w14, w3, #0xff
    cmp w14, #32
    b.eq dec_to_i64.ws_inc
    and w14, w3, #0xff
    cmp w14, #9
    b.eq dec_to_i64.ws_inc
    b dec_to_i64.sign
dec_to_i64.ws_inc:
    add x4, x4, #1
    b dec_to_i64.ws
dec_to_i64.sign:
    and w14, w3, #0xff
    cmp w14, #45
    b.ne dec_to_i64.plus
    mov w5, #1
    add x4, x4, #1
    b dec_to_i64.digits
dec_to_i64.plus:
    and w14, w3, #0xff
    cmp w14, #43
    b.ne dec_to_i64.digits
    add x4, x4, #1
dec_to_i64.digits:
    mov x9, x4    // start of digits
dec_to_i64.dloop:
    cmp x4, x1
    b.hs dec_to_i64.finish
    ldrb w3, [x0, x4]
    sub w3, w3, #48
    cmp w3, #9
    b.hi dec_to_i64.finish
    mov x13, #10
    mul x8, x8, x13
    add x8, x8, x3
    add x4, x4, #1
    b dec_to_i64.dloop
dec_to_i64.finish:
    cbz w5, dec_to_i64.store
    neg x8, x8
dec_to_i64.store:
    cbz x2, dec_to_i64.ret
    str x8, [x2]
dec_to_i64.ret:
    mov x8, x4
    return

// ----------------------------------------------------------------------------
// hex_to_u64(rdi=buf, rsi=len, rdx=out_val_ptr) -> rax = chars consumed
// ----------------------------------------------------------------------------
hex_to_u64:
    mov w4, #0
    mov w8, #0
hex_to_u64.ws:
    cmp x4, x1
    b.hs hex_to_u64.done
    ldrb w3, [x0, x4]
    and w14, w3, #0xff
    cmp w14, #32
    b.eq hex_to_u64.ws_inc
    and w14, w3, #0xff
    cmp w14, #9
    b.eq hex_to_u64.ws_inc
    b hex_to_u64.loop
hex_to_u64.ws_inc:
    add x4, x4, #1
    b hex_to_u64.ws
hex_to_u64.loop:
    cmp x4, x1
    b.hs hex_to_u64.done
    ldrb w3, [x0, x4]
    and w14, w3, #0xff
    cmp w14, #48
    b.lo hex_to_u64.done
    and w14, w3, #0xff
    cmp w14, #57
    b.ls hex_to_u64.dig
    and w14, w3, #0xff
    cmp w14, #97
    b.lo hex_to_u64.upper
    and w14, w3, #0xff
    cmp w14, #102
    b.hi hex_to_u64.done
    sub w3, w3, #87
    b hex_to_u64.acc
hex_to_u64.upper:
    and w14, w3, #0xff
    cmp w14, #65
    b.lo hex_to_u64.done
    and w14, w3, #0xff
    cmp w14, #70
    b.hi hex_to_u64.done
    sub w3, w3, #55
    b hex_to_u64.acc
hex_to_u64.dig:
    sub w3, w3, #48
hex_to_u64.acc:
    lsl x8, x8, #4
    orr x8, x8, x3
    add x4, x4, #1
    b hex_to_u64.loop
hex_to_u64.done:
    cbz x2, hex_to_u64.ret
    str x8, [x2]
hex_to_u64.ret:
    mov x8, x4
    return

// ----------------------------------------------------------------------------
// url_parse(rdi=url_str, rsi=url_len, rdx=out_url_struct) -> rax = 0 ok, -1 err
// Parses http://, https://, file:// into Url struct. Strips #fragment.
// ----------------------------------------------------------------------------
url_parse:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0    // url_str
    mov x22, x1    // url_len
    mov x19, x2    // out Url*

// Zero struct
    mov x0, x19
    mov w1, #1088    // mov rsi, URL_SIZE
    call mem_zero

// Trim leading whitespace
url_parse.trim_l:
    cbz x22, url_parse.fail
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq url_parse.tl_next
    and w14, w8, #0xff
    cmp w14, #9
    b.eq url_parse.tl_next
    and w14, w8, #0xff
    cmp w14, #10
    b.eq url_parse.tl_next
    and w14, w8, #0xff
    cmp w14, #13
    b.eq url_parse.tl_next
    b url_parse.trim_r
url_parse.tl_next:
    add x21, x21, #1
    sub x22, x22, #1
    b url_parse.trim_l
url_parse.trim_r:
    cbz x22, url_parse.fail
    add x16, x21, x22
    ldrb w8, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq url_parse.tr_next
    and w14, w8, #0xff
    cmp w14, #9
    b.eq url_parse.tr_next
    and w14, w8, #0xff
    cmp w14, #10
    b.eq url_parse.tr_next
    and w14, w8, #0xff
    cmp w14, #13
    b.eq url_parse.tr_next
    b url_parse.strip_frag
url_parse.tr_next:
    sub x22, x22, #1
    b url_parse.trim_r

url_parse.strip_frag:
// Truncate at '#'
    mov x0, x21
    mov x1, x22
    mov w2, #35
    call str_find_char
    cmp x8, #0
    b.mi url_parse.check_scheme
    mov x22, x8

url_parse.check_scheme:
// Check "https://"
    cmp x22, #8
    b.lo url_parse.chk_http
    mov x0, x21
    adrp x1, str_https_pre
    add x1, x1, :lo12:str_https_pre
    mov w2, #8
    call str_casecmp
    cbnz x8, url_parse.chk_http
    mov w14, #2    // mov dword [rbx + URL_SCHEME], SCHEME_HTTPS
    str w14, [x19]
    mov w14, #443    // mov dword [rbx + URL_PORT], 443
    str w14, [x19, #4]
    add x21, x21, #8
    sub x22, x22, #8
    b url_parse.parse_authority

url_parse.chk_http:
    cmp x22, #7
    b.lo url_parse.chk_file
    mov x0, x21
    adrp x1, str_http_pre
    add x1, x1, :lo12:str_http_pre
    mov w2, #7
    call str_casecmp
    cbnz x8, url_parse.chk_file
    mov w14, #1    // mov dword [rbx + URL_SCHEME], SCHEME_HTTP
    str w14, [x19]
    mov w14, #80    // mov dword [rbx + URL_PORT], 80
    str w14, [x19, #4]
    add x21, x21, #7
    sub x22, x22, #7
    b url_parse.parse_authority

url_parse.chk_file:
    cmp x22, #7
    b.lo url_parse.fail
    mov x0, x21
    adrp x1, str_file_pre
    add x1, x1, :lo12:str_file_pre
    mov w2, #7
    call str_casecmp
    cbnz x8, url_parse.fail
    mov w14, #3    // mov dword [rbx + URL_SCHEME], SCHEME_FILE
    str w14, [x19]
    str wzr, [x19, #4]    // mov dword [rbx + URL_PORT], 0
    add x21, x21, #7
    sub x22, x22, #7
// Entire remainder is path
    cmp x22, #767    // cmp r13, PATH_MAX_LEN - 1
    b.lo url_parse.file_len_ok
    mov w22, #767    // mov r13, PATH_MAX_LEN - 1
url_parse.file_len_ok:
    add x0, x19, #272    // lea rdi, [rbx + URL_PATH]
    mov x1, x21
    mov x2, x22
    call mem_copy
    add x16, x19, x22    // mov byte [rbx + URL_PATH + r13], 0
    strb wzr, [x16, #272]
    str w22, [x19, #12]    // mov [rbx + URL_PATH_LEN], r13d
    mov w8, #0
    b url_parse.ret

url_parse.parse_authority:
// Find first '/' or '?' to split host[:port] from path
    mov w23, #0    // i = 0
url_parse.find_slash:
    cmp x23, x22
    b.hs url_parse.auth_end
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #47
    b.eq url_parse.auth_end
    and w14, w8, #0xff
    cmp w14, #63
    b.eq url_parse.auth_end
    add x23, x23, #1
    b url_parse.find_slash
url_parse.auth_end:
// Authority is r12[0..r14)
    cbz x23, url_parse.fail
// Check for ':' (port) inside authority
    mov x0, x21
    mov x1, x23
    mov w2, #58
    call str_find_char
    cmp x8, #0
    b.mi url_parse.no_port
    mov x24, x8    // host_len = colon idx
// Parse port after colon
    add x0, x21, x24
    add x0, x0, #1
    mov x1, x23
    sub x1, x1, x24
    sub x1, x1, #1
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    cmp w8, #0
    b.le url_parse.fail
    mov w13, #65535
    cmp w8, w13
    b.hi url_parse.fail
    str w8, [x19, #4]    // mov [rbx + URL_PORT], eax
    b url_parse.copy_host
url_parse.no_port:
    mov x24, x23
url_parse.copy_host:
    cbz x24, url_parse.fail
    cmp x24, #255    // cmp r15, HOST_MAX_LEN - 1
    b.hs url_parse.fail
    add x0, x19, #16    // lea rdi, [rbx + URL_HOST]
    mov x1, x21
    mov x2, x24
    call mem_copy
    add x16, x19, x24    // mov byte [rbx + URL_HOST + r15], 0
    strb wzr, [x16, #16]
    str w24, [x19, #8]    // mov [rbx + URL_HOST_LEN], r15d

// Copy path
    mov x3, x22
    sub x3, x3, x23    // rem path len
    cbz x3, url_parse.default_path
    ldrb w14, [x21, x23]
    cmp w14, #63
    b.eq url_parse.query_only
    cmp x3, #767    // cmp rcx, PATH_MAX_LEN - 1
    b.lo url_parse.plen_ok
    mov w3, #767    // mov rcx, PATH_MAX_LEN - 1
url_parse.plen_ok:
    str w3, [x19, #12]    // mov [rbx + URL_PATH_LEN], ecx
    add x0, x19, #272    // lea rdi, [rbx + URL_PATH]
    add x1, x21, x23
    mov x2, x3
    call mem_copy
    ldr w8, [x19, #12]    // mov eax, [rbx + URL_PATH_LEN]
    add x16, x19, x8    // mov byte [rbx + URL_PATH + rax], 0
    strb wzr, [x16, #272]
    mov w8, #0
    b url_parse.ret

url_parse.query_only:
// Prepend '/' before '?...'
    cmp x3, #766    // cmp rcx, PATH_MAX_LEN - 2
    b.lo url_parse.qlen_ok
    mov w3, #766    // mov rcx, PATH_MAX_LEN - 2
url_parse.qlen_ok:
    mov w14, #47    // mov byte [rbx + URL_PATH], '/'
    strb w14, [x19, #272]
    add x0, x19, #273    // lea rdi, [rbx + URL_PATH + 1]
    add x1, x21, x23
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x3, x3, #1
    str w3, [x19, #12]    // mov [rbx + URL_PATH_LEN], ecx
    add x16, x19, x3    // mov byte [rbx + URL_PATH + rcx], 0
    strb wzr, [x16, #272]
    mov w8, #0
    b url_parse.ret

url_parse.default_path:
    mov w14, #47    // mov byte [rbx + URL_PATH], '/'
    strb w14, [x19, #272]
    strb wzr, [x19, #273]    // mov byte [rbx + URL_PATH + 1], 0
    mov w14, #1    // mov dword [rbx + URL_PATH_LEN], 1
    str w14, [x19, #12]
    mov w8, #0
    b url_parse.ret

url_parse.fail:
    mov x8, #-1
url_parse.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// url_resolve(rdi=base_url_struct, rsi=rel_str, rdx=rel_len, rcx=out_buf, r8=out_cap) -> rax = out_len
// Resolves absolute, protocol-relative (//), root-relative (/), query (?...),
// and directory-relative URLs against base_url_struct.
// ----------------------------------------------------------------------------
url_resolve:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // base Url*
    mov x21, x1    // rel_str
    mov x22, x2    // rel_len
    mov x23, x3    // out_buf
    mov x24, x4    // out_cap
    sub x24, x24, #1    // leave room for NUL

// Guard against NULL rel_str pointer
    cbz x21, url_resolve.empty_rel

// Trim leading whitespace from rel
url_resolve.tl:
    cbz x22, url_resolve.empty_rel
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq url_resolve.tl_inc
    and w14, w8, #0xff
    cmp w14, #9
    b.eq url_resolve.tl_inc
    and w14, w8, #0xff
    cmp w14, #10
    b.eq url_resolve.tl_inc
    and w14, w8, #0xff
    cmp w14, #13
    b.eq url_resolve.tl_inc
    b url_resolve.check_abs
url_resolve.tl_inc:
    add x21, x21, #1
    sub x22, x22, #1
    b url_resolve.tl

url_resolve.check_abs:
// Check http://, https://, file://
    cmp x22, #8
    b.lo url_resolve.chk_abs_7
    mov x0, x21
    adrp x1, str_https_pre
    add x1, x1, :lo12:str_https_pre
    mov w2, #8
    call str_casecmp
    cbz x8, url_resolve.copy_raw
url_resolve.chk_abs_7:
    cmp x22, #7
    b.lo url_resolve.chk_proto_rel
    mov x0, x21
    adrp x1, str_http_pre
    add x1, x1, :lo12:str_http_pre
    mov w2, #7
    call str_casecmp
    cbz x8, url_resolve.copy_raw
    mov x0, x21
    adrp x1, str_file_pre
    add x1, x1, :lo12:str_file_pre
    mov w2, #7
    call str_casecmp
    cbz x8, url_resolve.copy_raw

url_resolve.chk_proto_rel:
// Check "//host/..."
    cmp x22, #2
    b.lo url_resolve.chk_root_rel
    ldrh w14, [x21]
    mov w13, #12079
    cmp w14, w13
    b.ne url_resolve.chk_root_rel
// Emit base scheme + ":" + rel
    mov w4, #0    // out_pos
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTP
    cmp w14, #1
    b.eq url_resolve.pr_http
    movz w14, #0x7468
    movk w14, #0x7074, lsl #16
    str w14, [x23]
    mov w14, #14963
    strh w14, [x23, #4]
    mov w4, #6
    b url_resolve.pr_append
url_resolve.pr_http:
    movz w14, #0x7468
    movk w14, #0x7074, lsl #16
    str w14, [x23]
    mov w14, #58
    strb w14, [x23, #4]
    mov w4, #5
url_resolve.pr_append:
    mov x2, x24
    sub x2, x2, x4
    cmp x22, x2
    csel x2, x22, x2, lo
    add x0, x23, x4
    mov x1, x21
    stp x4, x2, [x28, #-16]!
    call mem_copy
    ldp x4, x2, [x28], #16
    add x4, x4, x2
    strb wzr, [x23, x4]
    mov x8, x4
    b url_resolve.ret

url_resolve.copy_raw:
    cmp x22, x24
    csel x22, x24, x22, hi
    mov x0, x23
    mov x1, x21
    mov x2, x22
    call mem_copy
    strb wzr, [x23, x22]
    mov x8, x22
    b url_resolve.ret

url_resolve.empty_rel:
// Just reconstruct base URL
    mov w22, #0

url_resolve.chk_root_rel:
// First emit scheme://host[:port] into r14
    mov w4, #0    // out_pos
    ldr w8, [x19]    // mov eax, [rbx + URL_SCHEME]
    cmp w8, #3    // cmp eax, SCHEME_FILE
    b.eq url_resolve.emit_file_pre
    cmp w8, #1    // cmp eax, SCHEME_HTTP
    b.eq url_resolve.emit_http_pre
// https://
    movz w14, #0x7468
    movk w14, #0x7074, lsl #16
    str w14, [x23]
    movz w14, #0x3a73
    movk w14, #0x2f2f, lsl #16
    str w14, [x23, #4]
    mov w4, #8
    b url_resolve.emit_host
url_resolve.emit_http_pre:
    movz w14, #0x7468
    movk w14, #0x7074, lsl #16
    str w14, [x23]
    movz w14, #0x2f3a
    movk w14, #0x202f, lsl #16
    str w14, [x23, #4]
    mov w4, #7
    b url_resolve.emit_host
url_resolve.emit_file_pre:
    movz w14, #0x6966
    movk w14, #0x656c, lsl #16
    str w14, [x23]
    movz w14, #0x2f3a
    movk w14, #0x202f, lsl #16
    str w14, [x23, #4]
    mov w4, #7
    b url_resolve.emit_path

url_resolve.emit_host:
    ldr w3, [x19, #8]    // mov ecx, [rbx + URL_HOST_LEN]
    mov x2, x24
    sub x2, x2, x4
    cmp x3, x2
    csel x3, x2, x3, hi
    add x0, x23, x4
    add x1, x19, #16    // lea rsi, [rbx + URL_HOST]
    mov x2, x3
    stp x4, x3, [x28, #-16]!
    call mem_copy
    ldp x4, x3, [x28], #16
    add x4, x4, x3
// Emit :port if non-default
    ldr w8, [x19, #4]    // mov eax, [rbx + URL_PORT]
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne url_resolve.chk_http_port
    cmp w8, #443
    b.eq url_resolve.emit_path
    b url_resolve.write_port
url_resolve.chk_http_port:
    cmp w8, #80
    b.eq url_resolve.emit_path
url_resolve.write_port:
    cmp x4, x24
    b.hs url_resolve.finish_pos
    mov w14, #58
    strb w14, [x23, x4]
    add x4, x4, #1
    sub x28, x28, #32
    mov w0, w8
    mov x1, x28
    str x4, [x28, #-8]!
    call u64_to_dec
    ldr x4, [x28], #8
    mov x3, x8
    mov x2, x24
    sub x2, x2, x4
    cmp x3, x2
    csel x3, x2, x3, hi
    add x0, x23, x4
    mov x1, x28
    mov x2, x3
    stp x4, x3, [x28, #-16]!
    call mem_copy
    ldp x4, x3, [x28], #16
    add x28, x28, #32
    add x4, x4, x3

url_resolve.emit_path:
// Strip leading "./" segments from directory-relative URLs (e.g. "./_app/...")
url_resolve.strip_dot_slash:
    cmp x22, #2
    b.lo url_resolve.after_dot_slash
    ldrh w14, [x21]
    mov w13, #12078
    cmp w14, w13
    b.ne url_resolve.after_dot_slash
    add x21, x21, #2
    sub x22, x22, #2
    b url_resolve.strip_dot_slash
url_resolve.after_dot_slash:
    cbz x22, url_resolve.emit_base_path
    ldrb w14, [x21]
    cmp w14, #47
    b.eq url_resolve.append_rel
    ldrb w14, [x21]
    cmp w14, #63
    b.eq url_resolve.append_base_no_query
// Directory-relative: copy base path up to and including last '/'
    ldr w3, [x19, #12]    // mov ecx, [rbx + URL_PATH_LEN]
    add x1, x19, #272    // lea rsi, [rbx + URL_PATH]
// Strip query from base path first
    mov w5, #0
    mov w9, #0    // last slash pos + 1
url_resolve.find_dir:
    cmp w5, w3
    b.hs url_resolve.got_dir
    ldrb w8, [x1, x5]
    and w14, w8, #0xff
    cmp w14, #63
    b.eq url_resolve.got_dir
    and w14, w8, #0xff
    cmp w14, #47
    b.ne url_resolve.fd_next
    add w9, w5, #1
url_resolve.fd_next:
    add w5, w5, #1
    b url_resolve.find_dir
url_resolve.got_dir:
    cbnz w9, url_resolve.copy_dir
// No slash in base path -> emit '/'
    cmp x4, x24
    b.hs url_resolve.finish_pos
    mov w14, #47
    strb w14, [x23, x4]
    add x4, x4, #1
    b url_resolve.append_rel
url_resolve.copy_dir:
    mov x2, x24
    sub x2, x2, x4
    cmp x9, x2
    csel x9, x2, x9, hi
    add x0, x23, x4
    add x1, x19, #272    // lea rsi, [rbx + URL_PATH]
    mov x2, x9
    stp x4, x9, [x28, #-16]!
    call mem_copy
    ldp x4, x9, [x28], #16
    add x4, x4, x9
    b url_resolve.append_rel

url_resolve.append_base_no_query:
    ldr w3, [x19, #12]    // mov ecx, [rbx + URL_PATH_LEN]
    add x1, x19, #272    // lea rsi, [rbx + URL_PATH]
    mov w5, #0
url_resolve.fq:
    cmp w5, w3
    b.hs url_resolve.fq_done
    ldrb w14, [x1, x5]
    cmp w14, #63
    b.eq url_resolve.fq_done
    add w5, w5, #1
    b url_resolve.fq
url_resolve.fq_done:
    mov x2, x24
    sub x2, x2, x4
    cmp x5, x2
    csel x5, x2, x5, hi
    add x0, x23, x4
    add x1, x19, #272    // lea rsi, [rbx + URL_PATH]
    mov x2, x5
    stp x4, x5, [x28, #-16]!
    call mem_copy
    ldp x4, x5, [x28], #16
    add x4, x4, x5
    b url_resolve.append_rel

url_resolve.emit_base_path:
    ldr w3, [x19, #12]    // mov ecx, [rbx + URL_PATH_LEN]
    mov x2, x24
    sub x2, x2, x4
    cmp x3, x2
    csel x3, x2, x3, hi
    add x0, x23, x4
    add x1, x19, #272    // lea rsi, [rbx + URL_PATH]
    mov x2, x3
    stp x4, x3, [x28, #-16]!
    call mem_copy
    ldp x4, x3, [x28], #16
    add x4, x4, x3
    b url_resolve.finish_pos

url_resolve.append_rel:
    mov x2, x24
    sub x2, x2, x4
    cmp x22, x2
    csel x22, x2, x22, hi
    add x0, x23, x4
    mov x1, x21
    mov x2, x22
    stp x4, x22, [x28, #-16]!
    call mem_copy
    ldp x4, x22, [x28], #16
    add x4, x4, x22

url_resolve.finish_pos:
    strb wzr, [x23, x4]
    mov x8, x4
url_resolve.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// url_encode(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax = out_len
// ----------------------------------------------------------------------------
url_encode:
    mov w4, #0    // in idx
    mov w5, #0    // out idx
    adrp x9, hex_digits
    add x9, x9, :lo12:hex_digits
    sub x3, x3, #1    // reserve NUL
url_encode.loop:
    cmp x4, x1
    b.hs url_encode.done
    ldrb w8, [x0, x4]
// Unreserved: A-Z a-z 0-9 - _ . ~
    and w14, w8, #0xff
    cmp w14, #65
    b.lo url_encode.chk_dig
    and w14, w8, #0xff
    cmp w14, #90
    b.ls url_encode.safe
    and w14, w8, #0xff
    cmp w14, #97
    b.lo url_encode.chk_special
    and w14, w8, #0xff
    cmp w14, #122
    b.ls url_encode.safe
    and w14, w8, #0xff
    cmp w14, #126
    b.eq url_encode.safe
    b url_encode.esc
url_encode.chk_dig:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo url_encode.chk_special2
    and w14, w8, #0xff
    cmp w14, #57
    b.ls url_encode.safe
    b url_encode.esc
url_encode.chk_special:
    and w14, w8, #0xff
    cmp w14, #95
    b.eq url_encode.safe
    b url_encode.esc
url_encode.chk_special2:
    and w14, w8, #0xff
    cmp w14, #45
    b.eq url_encode.safe
    and w14, w8, #0xff
    cmp w14, #46
    b.eq url_encode.safe
    and w14, w8, #0xff
    cmp w14, #32
    b.eq url_encode.space
    b url_encode.esc
url_encode.space:
    cmp x5, x3
    b.hs url_encode.done
    mov w14, #43
    strb w14, [x2, x5]
    add x5, x5, #1
    add x4, x4, #1
    b url_encode.loop
url_encode.safe:
    cmp x5, x3
    b.hs url_encode.done
    strb w8, [x2, x5]
    add x5, x5, #1
    add x4, x4, #1
    b url_encode.loop
url_encode.esc:
    add x10, x5, #3
    cmp x10, x3
    b.hi url_encode.done
    mov w14, #37
    strb w14, [x2, x5]
    mov w10, w8
    lsr w10, w10, #4
    and w10, w10, #0xf
    ldrb w14, [x9, x10]
    bfi x10, x14, #0, #8
    add x16, x2, x5
    strb w10, [x16, #1]
    and w8, w8, #0xf
    ldrb w14, [x9, x8]
    bfi x8, x14, #0, #8
    add x16, x2, x5
    strb w8, [x16, #2]
    add x5, x5, #3
    add x4, x4, #1
    b url_encode.loop
url_encode.done:
    strb wzr, [x2, x5]
    mov x8, x5
    return

// ----------------------------------------------------------------------------
// print_str(rdi=fd, rsi=ptr, rdx=len)
// ----------------------------------------------------------------------------
print_str:
    b sys_write_all

// ----------------------------------------------------------------------------
// print_cstr(rdi=fd, rsi=cstr)
// ----------------------------------------------------------------------------
print_cstr:
    stp x1, x0, [x28, #-16]!
    mov x0, x1
    call str_len
    mov x2, x8
    ldp x1, x0, [x28], #16
    b sys_write_all

// ----------------------------------------------------------------------------
// print_u64(rdi=fd, rsi=val)
// ----------------------------------------------------------------------------
print_u64:
    str x19, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x0, x1
    mov x1, x28
    call u64_to_dec
    mov x0, x19
    mov x1, x28
    mov x2, x8
    call sys_write_all
    add x28, x28, #32
    ldr x19, [x28], #8
    return
