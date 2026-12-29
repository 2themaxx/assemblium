// Translated from src/net/h3.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/h3.asm - Pure x86-64 Assembly HTTP/3 (RFC 9114) + QPACK (RFC 9204) Client
// Runs over real QUIC v1 (src/net/quic.asm) with RFC 7541/9204 Huffman decoding,
// gzip/deflate decompression, redirect Location capture, and Cookie jar integration.
// Zero libc, zero external libraries. System V AMD64 ABI.

// Decoded header classification tags

.section .rodata, "a", %progbits
.balign 4

// HTTP/3 unidirectional control stream init:
//   Stream type 0x00 (Control) + Frame type 0x04 (SETTINGS) + Length 0x00 (empty)
h3_ctrl_stream_blob:
    .byte 0, 4, 0

// Pre-encoded QPACK static request headers (Literal Field Line With Name Reference, T=1):
//   user-agent (95 = 15+80):      0x5F, 0x50, len=39, "Assemblium/0.4 (Linux x86_64; Pure ASM)"
//   accept (29 = 15+14):          0x5F, 0x0E, len=49, "text/html,text/css,image/png,image/jpeg,*/*;q=0.8"
//   accept-encoding (31 = 15+16): 0x5F, 0x10, len=8,  "br, gzip"
//   accept-language (72 = 15+57): 0x5F, 0x39, len=14, "en-US,en;q=0.9"
h3_qpack_static_req:
    .byte 95, 80, 40
    .ascii "Assemblium/0.4 (Linux aarch64; Pure ASM)"
    .byte 95, 14, 49
    .ascii "text/html,text/css,image/png,image/jpeg,*/*;q=0.8"
    .byte 95, 16, 8
    .ascii "br, gzip"
    .byte 95, 57, 14
    .ascii "en-US,en;q=0.9"

// Header name literals for literal-name matching
h3_name_status:
    .ascii ":status"
h3_name_location:
    .ascii "location"
h3_name_ctype:
    .ascii "content-type"
h3_name_ce:
    .ascii "content-encoding"
h3_name_setcookie:
    .ascii "set-cookie"
h3_tok_br:
    .ascii "br"
h3_tok_gzip:
    .ascii "gzip"
h3_tok_deflate:
    .ascii "deflate"

// RFC 9204 Appendix A static table values for response-relevant indices
qst_100:
    .ascii "100"
qst_103:
    .ascii "103"
qst_200:
    .ascii "200"
qst_204:
    .ascii "204"
qst_206:
    .ascii "206"
qst_302:
    .ascii "302"
qst_304:
    .ascii "304"
qst_400:
    .ascii "400"
qst_403:
    .ascii "403"
qst_404:
    .ascii "404"
qst_421:
    .ascii "421"
qst_425:
    .ascii "425"
qst_500:
    .ascii "500"
qst_503:
    .ascii "503"
qst_br:
    .ascii "br"
qst_gz:
    .ascii "gzip"
qst_ct44:
    .ascii "application/dns-message"
qst_ct45:
    .ascii "application/javascript"
qst_ct46:
    .ascii "application/json"
qst_ct47:
    .ascii "application/x-www-form-urlencoded"
qst_ct48:
    .ascii "image/gif"
qst_ct49:
    .ascii "image/jpeg"
qst_ct50:
    .ascii "image/png"
qst_ct51:
    .ascii "text/css"
qst_ct52:
    .ascii "text/html; charset=utf-8"
qst_ct53:
    .ascii "text/plain"
qst_ct54:
    .ascii "text/plain;charset=utf-8"

// Compact lookup table for relevant QPACK static indices:
// Entry (8 bytes): db index, db htag, db val_len, db 0, dd (val_ptr - qst_base)
qst_base:

.balign 4
qpack_st_table:
    .byte 12, 2, 0, 0
    .word 0
    .byte 14, 5, 0, 0
    .word 0
    .byte 24, 1, 3, 0
    .word qst_103-qst_base
    .byte 25, 1, 3, 0
    .word qst_200-qst_base
    .byte 26, 1, 3, 0
    .word qst_304-qst_base
    .byte 27, 1, 3, 0
    .word qst_404-qst_base
    .byte 28, 1, 3, 0
    .word qst_503-qst_base
    .byte 42, 4, 2, 0
    .word qst_br-qst_base
    .byte 43, 4, 4, 0
    .word qst_gz-qst_base
    .byte 44, 3, 23, 0
    .word qst_ct44-qst_base
    .byte 45, 3, 22, 0
    .word qst_ct45-qst_base
    .byte 46, 3, 16, 0
    .word qst_ct46-qst_base
    .byte 47, 3, 33, 0
    .word qst_ct47-qst_base
    .byte 48, 3, 9, 0
    .word qst_ct48-qst_base
    .byte 49, 3, 10, 0
    .word qst_ct49-qst_base
    .byte 50, 3, 9, 0
    .word qst_ct50-qst_base
    .byte 51, 3, 8, 0
    .word qst_ct51-qst_base
    .byte 52, 3, 24, 0
    .word qst_ct52-qst_base
    .byte 53, 3, 10, 0
    .word qst_ct53-qst_base
    .byte 54, 3, 24, 0
    .word qst_ct54-qst_base
    .byte 63, 1, 3, 0
    .word qst_100-qst_base
    .byte 64, 1, 3, 0
    .word qst_204-qst_base
    .byte 65, 1, 3, 0
    .word qst_206-qst_base
    .byte 66, 1, 3, 0
    .word qst_302-qst_base
    .byte 67, 1, 3, 0
    .word qst_400-qst_base
    .byte 68, 1, 3, 0
    .word qst_403-qst_base
    .byte 69, 1, 3, 0
    .word qst_421-qst_base
    .byte 70, 1, 3, 0
    .word qst_425-qst_base
    .byte 71, 1, 3, 0
    .word qst_500-qst_base

.section .text, "ax", %progbits
.balign 16

.global h3_fetch
.global qpack_decode_block

// ----------------------------------------------------------------------------
// Internal: qpack_encode_int(rdi=dst, esi=first_high, edx=prefix_bits, rcx=val) -> rax=new_dst
// ----------------------------------------------------------------------------
qpack_encode_int:
    mov x4, x3
    mov w3, w2
    mov w8, #1
    lsl w8, w8, w3
    sub w8, w8, #1
    cmp x4, x8
    b.hs qpack_encode_int.multi
    mov w8, w4
    orr w8, w8, w1
    strb w8, [x0]
    add x0, x0, #1
    mov x8, x0
    return
qpack_encode_int.multi:
    orr w1, w1, w8
    strb w1, [x0]
    add x0, x0, #1
    sub x4, x4, x8
qpack_encode_int.lp:
    cmp x4, #128
    b.lo qpack_encode_int.last
    mov w8, w4
    and w8, w8, #0x7f
    orr w8, w8, #0x80
    strb w8, [x0]
    add x0, x0, #1
    lsr x4, x4, #7
    b qpack_encode_int.lp
qpack_encode_int.last:
    strb w4, [x0]
    add x0, x0, #1
    mov x8, x0
    return

// ----------------------------------------------------------------------------
// Internal: qpack_encode_str(rdi=dst, rsi=str, rdx=len) -> rax=new_dst
// Encodes raw QPACK string (H=0, 7-bit prefix length + bytes).
// ----------------------------------------------------------------------------
qpack_encode_str:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1
    mov x22, x2
    mov w1, #0    // H=0
    mov w2, #7
    mov x3, x22
    call qpack_encode_int
    mov x19, x8
    cbz x22, qpack_encode_str.done
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call mem_copy
    add x19, x19, x22
qpack_encode_str.done:
    mov x8, x19
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: qpack_decode_int(rdi=ptr, rsi=end, edx=prefix_bits) -> rax=val (-1 err), rdx=new_ptr
// ----------------------------------------------------------------------------
qpack_decode_int:
    cmp x0, x1
    b.hs qpack_decode_int.err
    mov w3, w2
    mov w4, #1
    lsl w4, w4, w3
    sub w4, w4, #1
    ldrb w8, [x0]
    add x0, x0, #1
    and w8, w8, w4
    cmp w8, w4
    b.lo qpack_decode_int.ok
    mov w5, #0
qpack_decode_int.lp:
    cmp x0, x1
    b.hs qpack_decode_int.err
    cmp w5, #28
    b.hi qpack_decode_int.err
    ldrb w9, [x0]
    add x0, x0, #1
    mov w10, w9
    and w10, w10, #0x7f
    mov w3, w5
    lsl x10, x10, x3
    add x8, x8, x10
    add w5, w5, #7
    tst w9, #0x80
    b.ne qpack_decode_int.lp
qpack_decode_int.ok:
    mov x2, x0
    return
qpack_decode_int.err:
    mov x8, #-1
    mov x2, x0
    return

// ----------------------------------------------------------------------------
// Internal: qpack_decode_str_pfx(rdi=ptr, rsi=end, edx=prefix_bits, ecx=huff_bit_mask,
//                                r8=dst, r9=dst_cap) -> rax=dec_len (-1 err), rdx=new_ptr
// Decodes a QPACK string with arbitrary prefix width (7 for values, 3 for literal names).
// ----------------------------------------------------------------------------
qpack_decode_str_pfx:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    cmp x0, x1
    b.hs qpack_decode_str_pfx.err
    mov x21, x1    // end
    mov x22, x4    // dst
    mov x23, x5    // dst_cap
    ldrb w19, [x0]
    and w19, w19, w3    // non-zero iff Huffman bit set
    call qpack_decode_int    // rax=wire_len, rdx=data_start
    cmp x8, #0
    b.mi qpack_decode_str_pfx.err
    mov x24, x2
    add x3, x24, x8    // after_ptr
    cmp x3, x21
    b.hi qpack_decode_str_pfx.err
    str x3, [x28, #-8]!
    cbnz w19, qpack_decode_str_pfx.huff
    mov x19, x8
    cmp x19, x23
    b.ls qpack_decode_str_pfx.raw_cp
    mov x19, x23
qpack_decode_str_pfx.raw_cp:
    mov x0, x22
    mov x1, x24
    mov x2, x19
    call mem_copy
    mov x8, x19
    ldr x2, [x28], #8
    b qpack_decode_str_pfx.ret
qpack_decode_str_pfx.huff:
    mov x0, x24
    mov x1, x8
    mov x2, x22
    mov x3, x23
    call hpack_huffman_decode
    ldr x2, [x28], #8
    b qpack_decode_str_pfx.ret
qpack_decode_str_pfx.err:
    mov x8, #-1
    mov x2, x0
qpack_decode_str_pfx.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: qpack_static_lookup(rdi=idx) -> eax=htag, rdx=val_ptr, ecx=val_len
// ----------------------------------------------------------------------------
qpack_static_lookup:
    adrp x4, qpack_st_table
    add x4, x4, :lo12:qpack_st_table
    mov w5, #0
qpack_static_lookup.lp:
    cmp w5, #29    // cmp r9d, QPACK_ST_COUNT
    b.hs qpack_static_lookup.miss
    add x16, x4, x5, lsl #3
    ldrb w8, [x16]
    cmp x8, x0
    b.eq qpack_static_lookup.hit
    add w5, w5, #1
    b qpack_static_lookup.lp
qpack_static_lookup.hit:
    add x16, x4, x5, lsl #3    // htag
    ldrb w8, [x16, #1]
    add x16, x4, x5, lsl #3    // val_len
    ldrb w3, [x16, #2]
    add x16, x4, x5, lsl #3    // signed rel offset from qst_base
    ldrsw x2, [x16, #4]
    adrp x9, qst_base
    add x9, x9, :lo12:qst_base
    add x2, x2, x9
    return
qpack_static_lookup.miss:
    mov w8, #0
    mov w2, #0
    mov w3, #0
    return

// ----------------------------------------------------------------------------
// Internal: qpack_classify_name(rdi=name, rsi=nlen) -> eax=HTAG_*
// ----------------------------------------------------------------------------
qpack_classify_name:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0
    mov x21, x1

    cmp x21, #7
    b.ne qpack_classify_name.c_loc
    adrp x2, h3_name_status
    add x2, x2, :lo12:h3_name_status
    mov w3, #7
    call str_eq_ci
    cbz x8, qpack_classify_name.none
    mov w8, #1    // mov eax, HTAG_STATUS
    b qpack_classify_name.ret
qpack_classify_name.c_loc:
    cmp x21, #8
    b.ne qpack_classify_name.c_sc
    adrp x2, h3_name_location
    add x2, x2, :lo12:h3_name_location
    mov w3, #8
    call str_eq_ci
    cbz x8, qpack_classify_name.none
    mov w8, #2    // mov eax, HTAG_LOCATION
    b qpack_classify_name.ret
qpack_classify_name.c_sc:
    cmp x21, #10
    b.ne qpack_classify_name.c_ct
    adrp x2, h3_name_setcookie
    add x2, x2, :lo12:h3_name_setcookie
    mov w3, #10
    call str_eq_ci
    cbz x8, qpack_classify_name.none
    mov w8, #5    // mov eax, HTAG_SETCOOKIE
    b qpack_classify_name.ret
qpack_classify_name.c_ct:
    cmp x21, #12
    b.ne qpack_classify_name.c_ce
    adrp x2, h3_name_ctype
    add x2, x2, :lo12:h3_name_ctype
    mov w3, #12
    call str_eq_ci
    cbz x8, qpack_classify_name.none
    mov w8, #3    // mov eax, HTAG_CTYPE
    b qpack_classify_name.ret
qpack_classify_name.c_ce:
    cmp x21, #16
    b.ne qpack_classify_name.none
    adrp x2, h3_name_ce
    add x2, x2, :lo12:h3_name_ce
    mov w3, #16
    call str_eq_ci
    cbz x8, qpack_classify_name.none
    mov w8, #4    // mov eax, HTAG_CE
    b qpack_classify_name.ret
qpack_classify_name.none:
    mov w8, #0
qpack_classify_name.ret:
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// Internal: h3_apply_header(rdi=resp, esi=htag, rdx=val, rcx=vlen, r8=ce_out_ptr, r9=url_struct)
// ----------------------------------------------------------------------------
h3_apply_header:
    cbz w1, h3_apply_header.ret_fast
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #16    // [0]=tmp_num
    mov x19, x0    // resp
    mov x21, x2    // val
    mov x22, x3    // vlen
    mov x23, x4    // ce_out_ptr
    mov x24, x5    // url_struct

    cmp w1, #1    // cmp esi, HTAG_STATUS
    b.eq h3_apply_header.do_status
    cmp w1, #2    // cmp esi, HTAG_LOCATION
    b.eq h3_apply_header.do_loc
    cmp w1, #3    // cmp esi, HTAG_CTYPE
    b.eq h3_apply_header.do_ctype
    cmp w1, #4    // cmp esi, HTAG_CE
    b.eq h3_apply_header.do_ce
    cmp w1, #5    // cmp esi, HTAG_SETCOOKIE
    b.eq h3_apply_header.do_setcookie
    b h3_apply_header.done

h3_apply_header.do_status:
    mov x0, x21
    mov x1, x22
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    str w8, [x19]    // mov [rbx + RESP_STATUS], eax
    b h3_apply_header.done

h3_apply_header.do_loc:
    mov x3, x22
    cmp x3, #1023    // cmp rcx, URL_MAX_LEN - 1
    b.lo h3_apply_header.loc_ok
    mov w3, #1023    // mov rcx, URL_MAX_LEN - 1
h3_apply_header.loc_ok:
    mov x22, x3
    add x0, x19, #48    // lea rdi, [rbx + RESP_FINAL_URL]
    mov x1, x21
    mov x2, x22
    call mem_copy
    add x16, x19, x22    // mov byte [rbx + RESP_FINAL_URL + r13], 0
    strb wzr, [x16, #48]
    str w22, [x19, #40]    // mov [rbx + RESP_FINAL_URL_LEN], r13d
    b h3_apply_header.done

h3_apply_header.do_ctype:
    mov x3, x22
    cmp x3, #127    // cmp rcx, CTYPE_MAX_LEN - 1
    b.lo h3_apply_header.ct_ok
    mov w3, #127    // mov rcx, CTYPE_MAX_LEN - 1
h3_apply_header.ct_ok:
    mov x22, x3
    add x0, x19, #1072    // lea rdi, [rbx + RESP_CTYPE]
    mov x1, x21
    mov x2, x22
    call mem_copy
    add x16, x19, x22    // mov byte [rbx + RESP_CTYPE + r13], 0
    strb wzr, [x16, #1072]
    str w22, [x19, #44]    // mov [rbx + RESP_CTYPE_LEN], r13d
    b h3_apply_header.done

h3_apply_header.do_ce:
    mov x0, x21
    mov x1, x22
    adrp x2, h3_tok_br
    add x2, x2, :lo12:h3_tok_br
    mov w3, #2
    call str_find_substr_ci
    cmp x8, #0
    b.mi h3_apply_header.ce_gz
    mov w14, #3
    str w14, [x23]
    b h3_apply_header.done
h3_apply_header.ce_gz:
    mov x0, x21
    mov x1, x22
    adrp x2, h3_tok_gzip
    add x2, x2, :lo12:h3_tok_gzip
    mov w3, #4
    call str_find_substr_ci
    cmp x8, #0
    b.mi h3_apply_header.ce_def
    mov w14, #1
    str w14, [x23]
    b h3_apply_header.done
h3_apply_header.ce_def:
    mov x0, x21
    mov x1, x22
    adrp x2, h3_tok_deflate
    add x2, x2, :lo12:h3_tok_deflate
    mov w3, #7
    call str_find_substr_ci
    cmp x8, #0
    b.mi h3_apply_header.done
    mov w14, #2
    str w14, [x23]
    b h3_apply_header.done

h3_apply_header.do_setcookie:
    add x0, x24, #16    // lea rdi, [r15 + URL_HOST]
    ldr w1, [x24, #8]    // mov esi, [r15 + URL_HOST_LEN]
    mov x2, x21
    mov w3, w22
    call http_cookie_set

h3_apply_header.done:
    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
h3_apply_header.ret_fast:
    return

// ----------------------------------------------------------------------------
// Internal: qpack_decode_block(rdi=blk, rsi=blk_len, rdx=resp, rcx=ce_out_ptr,
//                              r8=url_struct, r9=kv_scratch_8k) -> rax (0 ok, -1 err)
// Decodes RFC 9204 QPACK field section (static table + literal with/without Huffman).
// ----------------------------------------------------------------------------
qpack_decode_block:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// [0]=end, [8]=resp, [16]=ce_out, [24]=url_struct, [32]=name_buf, [40]=val_buf, [48]=htag

    mov x21, x0    // cur
    add x8, x0, x1
    str x8, [x28]    // end
    str x2, [x28, #8]    // resp
    str x3, [x28, #16]    // ce_out
    str x4, [x28, #24]    // url_struct
    str x5, [x28, #32]    // name_buf (4 KB)
    add x8, x5, #4096    // lea rax, [r9 + H3_KV_CAP]
    str x8, [x28, #40]    // val_buf (4 KB)

// 1. Decode 2-varint prefix: Required Insert Count (8-bit) + Delta Base (7-bit)
    mov x0, x21
    ldr x1, [x28]
    mov w2, #8
    call qpack_decode_int
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2

    mov x0, x21
    ldr x1, [x28]
    mov w2, #7
    call qpack_decode_int
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2

// 2. Decode field lines
qpack_decode_block.lp:
    ldr x15, [x28]
    cmp x21, x15
    b.hs qpack_decode_block.ok
    ldrb w8, [x21]

// Case A: Indexed Field Line (1 T xxxxxx)
    tst w8, #0x80
    b.eq qpack_decode_block.chk_nameref
    mov w22, w8
    and w22, w22, #0x40    // T bit (1=static)
    mov x0, x21
    ldr x1, [x28]
    mov w2, #6
    call qpack_decode_int
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2
    cbz w22, qpack_decode_block.lp    // ignore dynamic ref (table cap is 0)
    mov x0, x8
    call qpack_static_lookup    // eax=htag, rdx=val_ptr, ecx=val_len
    cbz w8, qpack_decode_block.lp
    ldr x0, [x28, #8]
    mov w1, w8
// rdx = val_ptr, rcx = val_len
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    call h3_apply_header
    b qpack_decode_block.lp

qpack_decode_block.chk_nameref:
// Case B: Literal Field Line With Name Reference (01 N T xxxx)
    tst w8, #0x40
    b.eq qpack_decode_block.chk_litname
    mov w22, w8
    and w22, w22, #0x10    // T bit (1=static)
    mov x0, x21
    ldr x1, [x28]
    mov w2, #4
    call qpack_decode_int
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2
    mov w23, #0    // htag = 0
    cbz w22, qpack_decode_block.nr_val
    mov x0, x8
    call qpack_static_lookup
    mov w23, w8
qpack_decode_block.nr_val:
    mov x0, x21
    ldr x1, [x28]
    mov w2, #7
    mov w3, #128
    ldr x4, [x28, #40]    // val_buf
    mov w5, #4096    // mov r9d, H3_KV_CAP
    call qpack_decode_str_pfx
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2
    cbz w23, qpack_decode_block.lp
    ldr x0, [x28, #8]
    mov w1, w23
    ldr x2, [x28, #40]
    mov x3, x8
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    call h3_apply_header
    b qpack_decode_block.lp

qpack_decode_block.chk_litname:
// Case C: Literal Field Line With Literal Name (001 N H xxx)
    tst w8, #0x20
    b.eq qpack_decode_block.chk_postbase
    mov x0, x21
    ldr x1, [x28]
    mov w2, #3    // RFC 9204 4.5.6: 3-bit prefix!
    mov w3, #8    // H bit is bit 3!
    ldr x4, [x28, #32]    // name_buf
    mov w5, #4096    // mov r9d, H3_KV_CAP
    call qpack_decode_str_pfx
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2
    ldr x0, [x28, #32]
    mov x1, x8
    call qpack_classify_name
    mov w23, w8

// Decode value string (7-bit prefix, H=0x80)
    mov x0, x21
    ldr x1, [x28]
    mov w2, #7
    mov w3, #128
    ldr x4, [x28, #40]    // val_buf
    mov w5, #4096    // mov r9d, H3_KV_CAP
    call qpack_decode_str_pfx
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2
    cbz w23, qpack_decode_block.lp
    ldr x0, [x28, #8]
    mov w1, w23
    ldr x2, [x28, #40]
    mov x3, x8
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    call h3_apply_header
    b qpack_decode_block.lp

qpack_decode_block.chk_postbase:
// Indexed Post-Base (0001xxxx) or Literal Post-Base Name Ref (0000Nxxx)
    tst w8, #0x10
    b.eq qpack_decode_block.pb_lit
    mov x0, x21
    ldr x1, [x28]
    mov w2, #4
    call qpack_decode_int
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2
    b qpack_decode_block.lp
qpack_decode_block.pb_lit:
    mov x0, x21
    ldr x1, [x28]
    mov w2, #3
    call qpack_decode_int
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2
    mov x0, x21
    ldr x1, [x28]
    mov w2, #7
    mov w3, #128
    ldr x4, [x28, #40]
    mov w5, #4096    // mov r9d, H3_KV_CAP
    call qpack_decode_str_pfx
    cmp x8, #0
    b.mi qpack_decode_block.err
    mov x21, x2
    b qpack_decode_block.lp

qpack_decode_block.ok:
    mov w8, #0
    b qpack_decode_block.ret
qpack_decode_block.err:
    mov x8, #-1
qpack_decode_block.ret:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// h3_fetch(rdi=url_ptr, esi=method, rdx=post_body, rcx=post_len, r8=resp_ptr, r9d=insecure_flag)
// -> rax = 0 ok, -1 err.
// ----------------------------------------------------------------------------

h3_fetch:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1288    // sub rsp, H3_FRAME

    str xzr, [x20, #-96]    // mov qword [rbp - H3_QCONN], 0
    str xzr, [x20, #-104]    // mov qword [rbp - H3_BUF_PTR], 0
    str xzr, [x20, #-112]    // mov qword [rbp - H3_BUF_CAP], 0
    str xzr, [x20, #-128]    // mov qword [rbp - H3_SCRATCH], 0
    str wzr, [x20, #-168]    // mov dword [rbp - H3_CONTENT_ENC], 0
    str wzr, [x20, #-180]    // mov dword [rbp - H3_GOT_HDRS], 0

    cbz x0, h3_fetch.fail
    cbz x4, h3_fetch.fail

    str x0, [x20, #-56]    // mov [rbp - H3_URL_PTR], rdi
    str w1, [x20, #-64]    // mov [rbp - H3_METHOD], esi
    str x2, [x20, #-72]    // mov [rbp - H3_POST_BODY], rdx
    str x3, [x20, #-80]    // mov [rbp - H3_POST_LEN], rcx
    str x4, [x20, #-88]    // mov [rbp - H3_RESP], r8
    str w5, [x20, #-68]    // mov [rbp - H3_INSECURE], r9d

// Zero HttpResponse
    mov x0, x4
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero

    call sys_now_us
    str x8, [x20, #-48]    // mov [rbp - H3_START_US], rax

// Parse URL (supports NUL-terminated URL string OR pre-parsed Url*)
    ldr x21, [x20, #-56]    // mov r12, [rbp - H3_URL_PTR]
    ldr w14, [x21]    // cmp dword [r12], SCHEME_HTTPS
    cmp w14, #2
    b.ne h3_fetch.parse_cstr
// Pre-parsed Url*
    sub x0, x20, #1328    // lea rdi, [rbp - H3_URL_STRUCT]
    mov x1, x21
    mov w2, #1088    // mov edx, URL_SIZE
    call mem_copy
    str wzr, [x20, #-176]    // mov dword [rbp - H3_URL_LEN], 0
    b h3_fetch.url_ok
h3_fetch.parse_cstr:
    mov x0, x21
    call str_len
    cbz x8, h3_fetch.fail
    str w8, [x20, #-176]    // mov [rbp - H3_URL_LEN], eax
    mov x0, x21
    mov x1, x8
    sub x2, x20, #1328    // lea rdx, [rbp - H3_URL_STRUCT]
    call url_parse
    cmp x8, #0
    b.mi h3_fetch.fail
h3_fetch.url_ok:
    sub x19, x20, #1328    // lea rbx, [rbp - H3_URL_STRUCT]
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne h3_fetch.fail

// 1. DNS resolve (timed)
    call sys_now_us
    str x8, [x20, #-152]    // mov [rbp - H3_DNS_T0], rax
    add x0, x19, #16    // lea rdi, [rbx + URL_HOST]
    ldr w1, [x19, #8]    // mov esi, [rbx + URL_HOST_LEN]
    sub x2, x20, #160    // lea rdx, [rbp - H3_IPV4]
    call dns_resolve
    cmp x8, #0
    b.mi h3_fetch.fail
    call sys_now_us
    ldr x15, [x20, #-152]    // sub rax, [rbp - H3_DNS_T0]
    sub x8, x8, x15
    str w8, [x20, #-164]    // mov [rbp - H3_DNS_US], eax

// 2. Connect QUIC v1 (UDP + TLS 1.3 + fail-closed X.509)
    ldr w0, [x20, #-160]    // mov edi, [rbp - H3_IPV4]
    ldr w1, [x19, #4]    // mov esi, [rbx + URL_PORT]
    add x2, x19, #16    // lea rdx, [rbx + URL_HOST]
    ldr w3, [x20, #-68]    // mov ecx, [rbp - H3_INSECURE]
    call quic_connect
    cbz x8, h3_fetch.fail
    str x8, [x20, #-96]    // mov [rbp - H3_QCONN], rax

// Allocate 16 KB scratch + 256 KB stream 0 receive buffer
    mov w0, #16384
    call mem_alloc_pages
    cbz x8, h3_fetch.fail
    str x8, [x20, #-128]    // mov [rbp - H3_SCRATCH], rax

    mov w0, #0x40000    // mov edi, H3_INIT_CAP
    call mem_alloc_pages
    cbz x8, h3_fetch.fail
    str x8, [x20, #-104]    // mov [rbp - H3_BUF_PTR], rax
    mov x14, #0x40000    // mov qword [rbp - H3_BUF_CAP], H3_INIT_CAP
    str x14, [x20, #-112]
    str xzr, [x20, #-120]    // mov qword [rbp - H3_BUF_LEN], 0

// 3. Open HTTP/3 client control stream (stream 2, type 0x00, empty SETTINGS)
    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    mov w1, #2
    adrp x2, h3_ctrl_stream_blob
    add x2, x2, :lo12:h3_ctrl_stream_blob
    mov w3, #3    // mov ecx, H3_CTRL_STREAM_LEN
    mov w4, #0    // fin = 0 (control stream stays open)
    call quic_stream_send
    cmp x8, #0
    b.mi h3_fetch.fail

// 4. Encode HTTP/3 HEADERS frame payload (QPACK) into scratch + 16
    ldr x21, [x20, #-128]    // mov r12, [rbp - H3_SCRATCH]
    add x22, x21, #16    // QPACK start
    mov x0, x22

// QPACK prefix: Required Insert Count = 0, Delta Base = 0
    strh wzr, [x0]
    add x0, x0, #2

// :method (GET=0xD1, POST=0xD4)
    mov w14, #209
    bfi x8, x14, #0, #8
    ldr w14, [x20, #-64]    // cmp dword [rbp - H3_METHOD], HTTP_POST
    cmp w14, #1
    b.ne h3_fetch.m_emit
    mov w14, #212
    bfi x8, x14, #0, #8
h3_fetch.m_emit:
    strb w8, [x0]
    add x0, x0, #1

// :scheme https (0xD7)
    mov w14, #215
    strb w14, [x0]
    add x0, x0, #1

// :path (0xC1 for "/", else 0x51 + literal)
    add x1, x19, #272    // lea rsi, [rbx + URL_PATH]
    ldr w2, [x19, #12]    // mov edx, [rbx + URL_PATH_LEN]
    cbz w2, h3_fetch.p_root
    cmp w2, #1
    b.ne h3_fetch.p_lit
    ldrb w14, [x1]
    cmp w14, #47
    b.eq h3_fetch.p_root
h3_fetch.p_lit:
    mov w14, #81
    strb w14, [x0]
    add x0, x0, #1
    call qpack_encode_str
    mov x0, x8
    b h3_fetch.emit_auth
h3_fetch.p_root:
    mov w14, #193
    strb w14, [x0]
    add x0, x0, #1

h3_fetch.emit_auth:
// :authority (0x50 + host)
    mov w14, #80
    strb w14, [x0]
    add x0, x0, #1
    add x1, x19, #16    // lea rsi, [rbx + URL_HOST]
    ldr w2, [x19, #8]    // mov edx, [rbx + URL_HOST_LEN]
    call qpack_encode_str
    mov x0, x8

// Static request headers (user-agent, accept, accept-encoding: gzip, accept-language)
    adrp x1, h3_qpack_static_req
    add x1, x1, :lo12:h3_qpack_static_req
    mov w2, #123    // mov edx, H3_QPACK_STATIC_REQ_LEN
    call mem_copy
    add x0, x8, #123    // lea rdi, [rax + H3_QPACK_STATIC_REQ_LEN]

// Optional Cookie header (static index 5 = 0x55) from cookie jar
    str x0, [x28, #-8]!
    add x0, x19, #16    // lea rdi, [rbx + URL_HOST]
    ldr w1, [x19, #8]    // mov esi, [rbx + URL_HOST_LEN]
    add x2, x21, #12288    // cookie scratch (2 KB)
    mov w3, #1024
    call http_cookie_get
    ldr x0, [x28], #8
    cbz x8, h3_fetch.chk_post_hdrs
    mov w14, #85
    strb w14, [x0]
    add x0, x0, #1
    add x1, x21, #12288
    mov x2, x8
    call qpack_encode_str
    mov x0, x8

h3_fetch.chk_post_hdrs:
    ldr w14, [x20, #-64]    // cmp dword [rbp - H3_METHOD], HTTP_POST
    cmp w14, #1
    b.ne h3_fetch.wrap_hdrs
// content-type: application/x-www-form-urlencoded (static 47 = 0xEF)
    mov w14, #239
    strb w14, [x0]
    add x0, x0, #1
// content-length (static 4 = 0x54)
    mov w14, #84
    strb w14, [x0]
    add x0, x0, #1
    str x0, [x28, #-8]!
    ldr x0, [x20, #-80]    // mov rdi, [rbp - H3_POST_LEN]
    sub x1, x20, #240    // lea rsi, [rbp - H3_NUM_STR]
    call u64_to_dec
    ldr x0, [x28], #8
    sub x1, x20, #240    // lea rsi, [rbp - H3_NUM_STR]
    mov x2, x8
    call qpack_encode_str
    mov x0, x8

h3_fetch.wrap_hdrs:
// Compute QPACK length & prepend HTTP/3 HEADERS frame header (type=0x01, len=varint)
    mov x23, x0
    sub x23, x23, x22    // qpack_len
    add x0, x21, #1
    mov x1, x23
    call quic_varint_encode    // rax = 1, 2, or 4
// Move frame header directly before r13 (r13 - (1 + rax))
    sub x24, x22, #1
    sub x24, x24, x8    // frame_start
    mov w14, #1    // HEADERS frame type
    strb w14, [x24]
    add x0, x24, #1
    mov x1, x23
    str x8, [x28, #-8]!
    call quic_varint_encode
    ldr x8, [x28], #8
    add x3, x23, x8    // total HEADERS frame bytes
    add x3, x3, #1

// Send HEADERS frame on stream 0 (fin=1 if GET or empty POST)
    mov w4, #1
    ldr w14, [x20, #-64]    // cmp dword [rbp - H3_METHOD], HTTP_POST
    cmp w14, #1
    b.ne h3_fetch.send_hdrs
    // cmp qword [rbp - H3_POST_LEN], 0
    ldr x14, [x20, #-80]
    cbz x14, h3_fetch.send_hdrs
    // cmp qword [rbp - H3_POST_BODY], 0
    ldr x14, [x20, #-72]
    cbz x14, h3_fetch.send_hdrs
    mov w4, #0    // DATA follows
h3_fetch.send_hdrs:
    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    mov w1, #0    // stream 0
    mov x2, x24
    str x4, [x28, #-8]!
    call quic_stream_send
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi h3_fetch.fail

// If POST with body: send HTTP/3 DATA frame header (type=0x00, len=post_len) + body with FIN=1
    cbnz w4, h3_fetch.recv_loop
    strb wzr, [x21]    // DATA frame type
    add x0, x21, #1
    ldr x1, [x20, #-80]    // mov rsi, [rbp - H3_POST_LEN]
    call quic_varint_encode
    add x3, x8, #1
    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    mov w1, #0
    mov x2, x21
    mov w4, #0
    call quic_stream_send
    cmp x8, #0
    b.mi h3_fetch.fail

    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    mov w1, #0
    ldr x2, [x20, #-72]    // mov rdx, [rbp - H3_POST_BODY]
    ldr x3, [x20, #-80]    // mov rcx, [rbp - H3_POST_LEN]
    mov w4, #1    // fin = 1
    call quic_stream_send
    cmp x8, #0
    b.mi h3_fetch.fail

// 5. Receive entire HTTP/3 stream 0 response until FIN
h3_fetch.recv_loop:
    ldr x21, [x20, #-104]    // mov r12, [rbp - H3_BUF_PTR]
    ldr x22, [x20, #-112]    // mov r13, [rbp - H3_BUF_CAP]
    ldr x23, [x20, #-120]    // mov r14, [rbp - H3_BUF_LEN]

// Grow buffer if < 32 KB free and cap < 4 MB
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #32768
    b.hs h3_fetch.do_recv
    cmp x22, #4194304    // cmp r13, H3_MAX_CAP
    b.hs h3_fetch.do_recv
    lsl x24, x22, #1
    cmp x24, #4194304    // cmp r15, H3_MAX_CAP
    b.ls h3_fetch.grow_do
    mov w24, #0x400000    // mov r15, H3_MAX_CAP
h3_fetch.grow_do:
    mov x0, x24
    call mem_alloc_pages
    cbz x8, h3_fetch.do_recv
    str x8, [x28, #-8]!
    mov x0, x8
    mov x1, x21
    mov x2, x23
    call mem_copy
    mov x0, x21
    mov x1, x22
    call mem_free_pages
    ldr x8, [x28], #8
    mov x21, x8
    mov x22, x24
    str x21, [x20, #-104]    // mov [rbp - H3_BUF_PTR], r12
    str x22, [x20, #-112]    // mov [rbp - H3_BUF_CAP], r13

h3_fetch.do_recv:
    mov x3, x22
    sub x3, x3, x23
    subs x3, x3, #1    // reserve 1 byte for NUL
    b.le h3_fetch.parse_h3
    str wzr, [x20, #-172]    // mov dword [rbp - H3_FIN], 0
    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    mov w1, #0    // stream 0
    add x2, x21, x23
    sub x4, x20, #172    // lea r8,  [rbp - H3_FIN]
    call quic_stream_recv
    cmp x8, #0
    b.mi h3_fetch.fail
    add x23, x23, x8
    str x23, [x20, #-120]    // mov [rbp - H3_BUF_LEN], r14
    // cmp dword [rbp - H3_FIN], 0
    ldr w14, [x20, #-172]
    cbnz w14, h3_fetch.parse_h3
    cbz x8, h3_fetch.parse_h3
    b h3_fetch.recv_loop

// 6. Parse HTTP/3 frames sequentially; compact DATA frames in-place to H3_BUF_PTR[0..]
h3_fetch.parse_h3:
    ldr x21, [x20, #-104]    // mov r12, [rbp - H3_BUF_PTR]  ; dst (also base)
    mov x22, x21    // cur parse ptr
    mov x23, x21
    ldr x15, [x20, #-120]    // add r14, [rbp - H3_BUF_LEN]  ; end
    add x23, x23, x15
    mov w24, #0    // out_body_len = 0

h3_fetch.h3_fr_lp:
    cmp x22, x23
    b.hs h3_fetch.h3_fr_done
// Frame Type varint
    mov x0, x22
    mov x1, x23
    sub x1, x1, x22
    sub x2, x20, #192    // lea rdx, [rbp - H3_VI_TMP]
    call quic_varint_decode
    cmp x8, #0
    b.mi h3_fetch.h3_fr_done
    add x22, x22, x8

// Frame Length varint
    mov x0, x22
    mov x1, x23
    sub x1, x1, x22
    sub x2, x20, #200    // lea rdx, [rbp - H3_VI_TMP2]
    call quic_varint_decode
    cmp x8, #0
    b.mi h3_fetch.h3_fr_done
    add x22, x22, x8

    ldr x3, [x20, #-200]    // mov rcx, [rbp - H3_VI_TMP2]  ; flen
    add x8, x22, x3
    cmp x8, x23
    b.hi h3_fetch.h3_fr_done    // truncated frame -> stop

    ldr x8, [x20, #-192]    // mov rax, [rbp - H3_VI_TMP]  ; ftype
    cbz x8, h3_fetch.h3_data
    cmp x8, #1
    b.eq h3_fetch.h3_headers
// Ignore GREASE / unknown frame types
    add x22, x22, x3
    b h3_fetch.h3_fr_lp

h3_fetch.h3_headers:
    str x3, [x28, #-8]!
    mov x0, x22
    mov x1, x3
    ldr x2, [x20, #-88]    // mov rdx, [rbp - H3_RESP]
    sub x3, x20, #168    // lea rcx, [rbp - H3_CONTENT_ENC]
    sub x4, x20, #1328    // lea r8,  [rbp - H3_URL_STRUCT]
    ldr x5, [x20, #-128]    // mov r9,  [rbp - H3_SCRATCH]
    add x5, x5, #4096    // 8 KB kv scratch
    call qpack_decode_block
    ldr x3, [x28], #8
    add x22, x22, x3
    cmp x8, #0
    b.mi h3_fetch.fail
    mov w14, #1    // mov dword [rbp - H3_GOT_HDRS], 1
    str w14, [x20, #-180]
    b h3_fetch.h3_fr_lp

h3_fetch.h3_data:
// Copy DATA payload forward into [r12 + r15] (always dst <= src!)
    cbz x3, h3_fetch.h3_fr_lp
    str x3, [x28, #-8]!
    add x0, x21, x24
    mov x1, x22
    mov x2, x3
    call mem_copy
    ldr x3, [x28], #8
    add x24, x24, x3
    add x22, x22, x3
    b h3_fetch.h3_fr_lp

h3_fetch.h3_fr_done:
    // cmp dword [rbp - H3_GOT_HDRS], 0
    ldr w14, [x20, #-180]
    cbz w14, h3_fetch.fail
    str x24, [x20, #-144]    // mov [rbp - H3_BODY_OUT_LEN], r15
    ldr x2, [x20, #-88]    // mov rdx, [rbp - H3_RESP]
    str x24, [x2, #1296]    // mov [rdx + RESP_RAW_WIRE_LEN], r15

// 7. Optional br / gzip / deflate decompression
    ldr w8, [x20, #-168]    // mov eax, [rbp - H3_CONTENT_ENC]
    cbz w8, h3_fetch.finish
    cbz x24, h3_fetch.finish

    cmp w8, #3
    b.ne h3_fetch.dec_gz_def

// Brotli (Content-Encoding: br)
    ldr x0, [x20, #-104]    // mov rdi, [rbp - H3_BUF_PTR]
    ldr x1, [x20, #-144]    // mov rsi, [rbp - H3_BODY_OUT_LEN]
    sub x2, x20, #192    // lea rdx, [rbp - H3_VI_TMP]  ; out_ptr
    sub x3, x20, #136    // lea rcx, [rbp - H3_DEC_LEN]  ; out_len
    sub x4, x20, #200    // lea r8,  [rbp - H3_VI_TMP2]  ; out_cap
    call brotli_decompress
    cmp x8, #0
    b.mi h3_fetch.fail
    ldr x0, [x20, #-104]    // mov rdi, [rbp - H3_BUF_PTR]
    ldr x1, [x20, #-112]    // mov rsi, [rbp - H3_BUF_CAP]
    call mem_free_pages
    ldr x8, [x20, #-192]    // mov rax, [rbp - H3_VI_TMP]
    str x8, [x20, #-104]    // mov [rbp - H3_BUF_PTR], rax
    ldr x8, [x20, #-200]    // mov rax, [rbp - H3_VI_TMP2]
    str x8, [x20, #-112]    // mov [rbp - H3_BUF_CAP], rax
    ldr x8, [x20, #-136]    // mov rax, [rbp - H3_DEC_LEN]
    str x8, [x20, #-144]    // mov [rbp - H3_BODY_OUT_LEN], rax
    ldr x2, [x20, #-88]    // mov rdx, [rbp - H3_RESP]
    mov w14, #1    // mov dword [rdx + RESP_USED_BR], 1
    str w14, [x2, #1312]
    b h3_fetch.finish

h3_fetch.dec_gz_def:
    lsl x23, x24, #3
    cmp x23, #524288
    b.hs h3_fetch.dec_cap_chk
    mov w23, #0x80000
h3_fetch.dec_cap_chk:
    cmp x23, #4194304    // cmp r14, H3_MAX_CAP
    b.ls h3_fetch.dec_round
    mov w23, #0x400000    // mov r14, H3_MAX_CAP
h3_fetch.dec_round:
    add x23, x23, #4095
    and x23, x23, #0xfffffffffffff000

h3_fetch.dec_try:
    mov x0, x23
    call mem_alloc_pages
    cbz x8, h3_fetch.finish
    mov x22, x8    // dec_buf

    ldr x0, [x20, #-104]    // mov rdi, [rbp - H3_BUF_PTR]
    ldr x1, [x20, #-144]    // mov rsi, [rbp - H3_BODY_OUT_LEN]
    mov x2, x22
    sub x3, x23, #1
    sub x4, x20, #136    // lea r8,  [rbp - H3_DEC_LEN]
    ldr w14, [x20, #-168]    // cmp dword [rbp - H3_CONTENT_ENC], 1
    cmp w14, #1
    b.eq h3_fetch.do_gzip
    call inflate_zlib
    cmp x8, #0
    b.pl h3_fetch.dec_ok
    ldr x0, [x20, #-104]    // mov rdi, [rbp - H3_BUF_PTR]
    ldr x1, [x20, #-144]    // mov rsi, [rbp - H3_BODY_OUT_LEN]
    mov x2, x22
    sub x3, x23, #1
    sub x4, x20, #136    // lea r8,  [rbp - H3_DEC_LEN]
    call inflate_raw
    cmp x8, #0
    b.pl h3_fetch.dec_ok
    b h3_fetch.dec_retry
h3_fetch.do_gzip:
    call inflate_gzip
    cmp x8, #0
    b.pl h3_fetch.dec_ok

h3_fetch.dec_retry:
    mov x0, x22
    mov x1, x23
    call mem_free_pages
    cmp x23, #4194304    // cmp r14, H3_MAX_CAP
    b.hs h3_fetch.finish
    mov w23, #0x400000    // mov r14, H3_MAX_CAP
    b h3_fetch.dec_try

h3_fetch.dec_ok:
    ldr x0, [x20, #-104]    // mov rdi, [rbp - H3_BUF_PTR]
    ldr x1, [x20, #-112]    // mov rsi, [rbp - H3_BUF_CAP]
    call mem_free_pages
    str x22, [x20, #-104]    // mov [rbp - H3_BUF_PTR], r13
    str x23, [x20, #-112]    // mov [rbp - H3_BUF_CAP], r14
    ldr x8, [x20, #-136]    // mov rax, [rbp - H3_DEC_LEN]
    str x8, [x20, #-144]    // mov [rbp - H3_BODY_OUT_LEN], rax

h3_fetch.finish:
// NUL-terminate body
    ldr x21, [x20, #-104]    // mov r12, [rbp - H3_BUF_PTR]
    ldr x22, [x20, #-144]    // mov r13, [rbp - H3_BODY_OUT_LEN]
    ldr x23, [x20, #-112]    // mov r14, [rbp - H3_BUF_CAP]
    cmp x22, x23
    b.hs h3_fetch.set_resp
    strb wzr, [x21, x22]

h3_fetch.set_resp:
    ldr x24, [x20, #-88]    // mov r15, [rbp - H3_RESP]
    str x21, [x24, #8]    // mov [r15 + RESP_BODY_PTR], r12
    str x22, [x24, #16]    // mov [r15 + RESP_BODY_LEN], r13
    str x23, [x24, #24]    // mov [r15 + RESP_BODY_CAP], r14
    str xzr, [x20, #-104]    // mov qword [rbp - H3_BUF_PTR], 0  ; ownership transferred to resp

    mov w14, #1    // mov dword [r15 + RESP_USED_TLS], 1
    str w14, [x24, #4]
    str wzr, [x24, #1280]    // mov dword [r15 + RESP_USED_H2], 0
    mov w14, #1    // mov dword [r15 + RESP_USED_H3], 1
    str w14, [x24, #1304]

    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    call quic_is_cert_verified
    str w8, [x24, #1284]    // mov [r15 + RESP_CERT_VERIFIED], eax

    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    call quic_is_pq
    str w8, [x24, #1308]    // mov [r15 + RESP_USED_PQ], eax

    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    call quic_get_hs_us
    str w8, [x24, #1292]    // mov [r15 + RESP_TLS_US], eax

    ldr w8, [x20, #-164]    // mov eax, [rbp - H3_DNS_US]
    str w8, [x24, #1288]    // mov [r15 + RESP_DNS_US], eax

// Preserve Location in RESP_FINAL_URL for redirect statuses; otherwise store fetched URL
    ldr w8, [x24]    // mov eax, [r15 + RESP_STATUS]
    cmp w8, #301
    b.eq h3_fetch.keep_loc
    cmp w8, #302
    b.eq h3_fetch.keep_loc
    cmp w8, #303
    b.eq h3_fetch.keep_loc
    cmp w8, #307
    b.eq h3_fetch.keep_loc
    cmp w8, #308
    b.eq h3_fetch.keep_loc
    ldr w3, [x20, #-176]    // mov ecx, [rbp - H3_URL_LEN]
    cbz w3, h3_fetch.clr_loc
    cmp w3, #1023    // cmp ecx, URL_MAX_LEN - 1
    b.lo h3_fetch.u_ok
    mov w3, #1023    // mov ecx, URL_MAX_LEN - 1
h3_fetch.u_ok:
    str x3, [x28, #-8]!
    add x0, x24, #48    // lea rdi, [r15 + RESP_FINAL_URL]
    ldr x1, [x20, #-56]    // mov rsi, [rbp - H3_URL_PTR]
    mov x2, x3
    call mem_copy
    ldr x3, [x28], #8
    add x16, x24, x3    // mov byte [r15 + RESP_FINAL_URL + rcx], 0
    strb wzr, [x16, #48]
    str w3, [x24, #40]    // mov [r15 + RESP_FINAL_URL_LEN], ecx
    b h3_fetch.keep_loc
h3_fetch.clr_loc:
    str wzr, [x24, #40]    // mov dword [r15 + RESP_FINAL_URL_LEN], 0
    strb wzr, [x24, #48]    // mov byte [r15 + RESP_FINAL_URL], 0

h3_fetch.keep_loc:
    call sys_now_us
    ldr x15, [x20, #-48]    // sub rax, [rbp - H3_START_US]
    sub x8, x8, x15
    str x8, [x24, #32]    // mov [r15 + RESP_ELAPSED_US], rax

// Cleanup scratch & QUIC connection
    ldr x0, [x20, #-128]    // mov rdi, [rbp - H3_SCRATCH]
    mov w1, #16384
    call mem_free_pages
    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    call quic_close

    mov w8, #0
    b h3_fetch.ret

h3_fetch.fail:
    ldr x0, [x20, #-104]    // mov rdi, [rbp - H3_BUF_PTR]
    ldr x1, [x20, #-112]    // mov rsi, [rbp - H3_BUF_CAP]
    cbz x0, h3_fetch.f_scr
    call mem_free_pages
h3_fetch.f_scr:
    ldr x0, [x20, #-128]    // mov rdi, [rbp - H3_SCRATCH]
    cbz x0, h3_fetch.f_qc
    mov w1, #16384
    call mem_free_pages
h3_fetch.f_qc:
    ldr x0, [x20, #-96]    // mov rdi, [rbp - H3_QCONN]
    cbz x0, h3_fetch.f_ret
    call quic_close
h3_fetch.f_ret:
    mov x8, #-1
h3_fetch.ret:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

