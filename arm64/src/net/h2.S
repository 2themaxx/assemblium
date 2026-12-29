// Translated from src/net/h2.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/h2.asm - Pure x86-64 Assembly HTTP/2 Multiplexing (RFC 7540) + HPACK (RFC 7541)
// Zero libc, zero external libraries. System V AMD64 ABI.

// ============================================================================
// Constants & Internal Layouts
// ============================================================================

// Layout inside H2CONN_DYNTAB_PTR (64 KB):
//   +0..+3:    dword head_idx (0..255, index of newest entry)
//   +4..+7:    dword pool_pos (current bump offset in string pool)
//   +16..+4111: 256 descriptors (16 bytes each):
//              +0: dword data_off (offset from pool base)
//              +4: word  name_len
//              +6: word  val_len
//              +8: dword rfc_size (name_len + val_len + 32)
//              +12: dword pad
//   +4112..+61455: 57344-byte string pool (56 KB)
//   +61456..+65535: 4080-byte temp compaction buffer (live data <= 4096-32 = 4064B)

// Per-stream state array entry (16 bytes)

// ============================================================================
// Read-only data: RFC 7541 Huffman Table, Static Table, HTTP/2 Wire Constants
// ============================================================================
.section .rodata, "a", %progbits
.balign 4

// RFC 7541 Appendix B canonical Huffman symbol counts for bit lengths 0..30
// (excluding EOS at length 30; EOS is the 4th code of length 30 = 0x3fffffff)
hpack_huff_count:
    .byte 0, 0, 0, 0, 0, 10, 26, 32, 6, 0, 5, 3, 2, 6, 2, 3
    .byte 0, 0, 0, 3, 8, 13, 26, 29, 12, 4, 15, 19, 29, 0, 3

// RFC 7541 Appendix B symbols 0..255 sorted canonically by (bitlen, symbol)
hpack_huff_syms:
    .byte 48, 49, 50, 97, 99, 101, 105, 111, 115, 116, 32, 37, 45, 46, 47, 51
    .byte 52, 53, 54, 55, 56, 57, 61, 65, 95, 98, 100, 102, 103, 104, 108, 109
    .byte 110, 112, 114, 117, 58, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76
    .byte 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 89, 106, 107, 113, 118
    .byte 119, 120, 121, 122, 38, 42, 44, 59, 88, 90, 33, 34, 40, 41, 63, 39
    .byte 43, 124, 35, 62, 0, 36, 64, 91, 93, 126, 94, 125, 60, 96, 123, 92
    .byte 195, 208, 128, 130, 131, 162, 184, 194, 224, 226, 153, 161, 167, 172, 176, 177
    .byte 179, 209, 216, 217, 227, 229, 230, 129, 132, 133, 134, 136, 146, 154, 156, 160
    .byte 163, 164, 169, 170, 173, 178, 181, 185, 186, 187, 189, 190, 196, 198, 228, 232
    .byte 233, 1, 135, 137, 138, 139, 140, 141, 143, 147, 149, 150, 151, 152, 155, 157
    .byte 158, 165, 166, 168, 174, 175, 180, 182, 183, 188, 191, 197, 231, 239, 9, 142
    .byte 144, 145, 148, 159, 171, 206, 215, 225, 236, 237, 199, 207, 234, 235, 192, 193
    .byte 200, 201, 202, 205, 210, 213, 218, 219, 238, 240, 242, 243, 255, 203, 204, 211
    .byte 212, 214, 221, 222, 223, 241, 244, 245, 246, 247, 248, 250, 251, 252, 253, 254
    .byte 2, 3, 4, 5, 6, 7, 8, 11, 12, 14, 15, 16, 17, 18, 19, 20
    .byte 21, 23, 24, 25, 26, 27, 28, 29, 30, 31, 127, 220, 249, 10, 13, 22

// RFC 7541 Appendix A Static Table (indices 1..61)

hpack_st_data:
st_1:
    .byte 10
    .ascii ":authority"
    .byte 0
    .ascii ""
st_2:
    .byte 7
    .ascii ":method"
    .byte 3
    .ascii "GET"
st_3:
    .byte 7
    .ascii ":method"
    .byte 4
    .ascii "POST"
st_4:
    .byte 5
    .ascii ":path"
    .byte 1, 0x2f
st_5:
    .byte 5
    .ascii ":path"
    .byte 11
    .ascii "/index.html"
st_6:
    .byte 7
    .ascii ":scheme"
    .byte 4
    .ascii "http"
st_7:
    .byte 7
    .ascii ":scheme"
    .byte 5
    .ascii "https"
st_8:
    .byte 7
    .ascii ":status"
    .byte 3
    .ascii "200"
st_9:
    .byte 7
    .ascii ":status"
    .byte 3
    .ascii "204"
st_10:
    .byte 7
    .ascii ":status"
    .byte 3
    .ascii "206"
st_11:
    .byte 7
    .ascii ":status"
    .byte 3
    .ascii "304"
st_12:
    .byte 7
    .ascii ":status"
    .byte 3
    .ascii "400"
st_13:
    .byte 7
    .ascii ":status"
    .byte 3
    .ascii "404"
st_14:
    .byte 7
    .ascii ":status"
    .byte 3
    .ascii "500"
st_15:
    .byte 14
    .ascii "accept-charset"
    .byte 0
    .ascii ""
st_16:
    .byte 15
    .ascii "accept-encoding"
    .byte 13
    .ascii "gzip, deflate"
st_17:
    .byte 15
    .ascii "accept-language"
    .byte 0
    .ascii ""
st_18:
    .byte 13
    .ascii "accept-ranges"
    .byte 0
    .ascii ""
st_19:
    .byte 6
    .ascii "accept"
    .byte 0
    .ascii ""
st_20:
    .byte 27
    .ascii "access-control-allow-origin"
    .byte 0
    .ascii ""
st_21:
    .byte 3
    .ascii "age"
    .byte 0
    .ascii ""
st_22:
    .byte 5
    .ascii "allow"
    .byte 0
    .ascii ""
st_23:
    .byte 13
    .ascii "authorization"
    .byte 0
    .ascii ""
st_24:
    .byte 13
    .ascii "cache-control"
    .byte 0
    .ascii ""
st_25:
    .byte 19
    .ascii "content-disposition"
    .byte 0
    .ascii ""
st_26:
    .byte 16
    .ascii "content-encoding"
    .byte 0
    .ascii ""
st_27:
    .byte 16
    .ascii "content-language"
    .byte 0
    .ascii ""
st_28:
    .byte 14
    .ascii "content-length"
    .byte 0
    .ascii ""
st_29:
    .byte 16
    .ascii "content-location"
    .byte 0
    .ascii ""
st_30:
    .byte 13
    .ascii "content-range"
    .byte 0
    .ascii ""
st_31:
    .byte 12
    .ascii "content-type"
    .byte 0
    .ascii ""
st_32:
    .byte 6
    .ascii "cookie"
    .byte 0
    .ascii ""
st_33:
    .byte 4
    .ascii "date"
    .byte 0
    .ascii ""
st_34:
    .byte 4
    .ascii "etag"
    .byte 0
    .ascii ""
st_35:
    .byte 6
    .ascii "expect"
    .byte 0
    .ascii ""
st_36:
    .byte 7
    .ascii "expires"
    .byte 0
    .ascii ""
st_37:
    .byte 4
    .ascii "from"
    .byte 0
    .ascii ""
st_38:
    .byte 4
    .ascii "host"
    .byte 0
    .ascii ""
st_39:
    .byte 8
    .ascii "if-match"
    .byte 0
    .ascii ""
st_40:
    .byte 17
    .ascii "if-modified-since"
    .byte 0
    .ascii ""
st_41:
    .byte 13
    .ascii "if-none-match"
    .byte 0
    .ascii ""
st_42:
    .byte 8
    .ascii "if-range"
    .byte 0
    .ascii ""
st_43:
    .byte 19
    .ascii "if-unmodified-since"
    .byte 0
    .ascii ""
st_44:
    .byte 13
    .ascii "last-modified"
    .byte 0
    .ascii ""
st_45:
    .byte 4
    .ascii "link"
    .byte 0
    .ascii ""
st_46:
    .byte 8
    .ascii "location"
    .byte 0
    .ascii ""
st_47:
    .byte 12
    .ascii "max-forwards"
    .byte 0
    .ascii ""
st_48:
    .byte 18
    .ascii "proxy-authenticate"
    .byte 0
    .ascii ""
st_49:
    .byte 19
    .ascii "proxy-authorization"
    .byte 0
    .ascii ""
st_50:
    .byte 5
    .ascii "range"
    .byte 0
    .ascii ""
st_51:
    .byte 7
    .ascii "referer"
    .byte 0
    .ascii ""
st_52:
    .byte 7
    .ascii "refresh"
    .byte 0
    .ascii ""
st_53:
    .byte 11
    .ascii "retry-after"
    .byte 0
    .ascii ""
st_54:
    .byte 6
    .ascii "server"
    .byte 0
    .ascii ""
st_55:
    .byte 10
    .ascii "set-cookie"
    .byte 0
    .ascii ""
st_56:
    .byte 25
    .ascii "strict-transport-security"
    .byte 0
    .ascii ""
st_57:
    .byte 17
    .ascii "transfer-encoding"
    .byte 0
    .ascii ""
st_58:
    .byte 10
    .ascii "user-agent"
    .byte 0
    .ascii ""
st_59:
    .byte 4
    .ascii "vary"
    .byte 0
    .ascii ""
st_60:
    .byte 3
    .ascii "via"
    .byte 0
    .ascii ""
st_61:
    .byte 16
    .ascii "www-authenticate"
    .byte 0
    .ascii ""

.balign 2
hpack_st_offs:
    .hword st_1-hpack_st_data, st_2-hpack_st_data, st_3-hpack_st_data, st_4-hpack_st_data
    .hword st_5-hpack_st_data, st_6-hpack_st_data, st_7-hpack_st_data, st_8-hpack_st_data
    .hword st_9-hpack_st_data, st_10-hpack_st_data, st_11-hpack_st_data, st_12-hpack_st_data
    .hword st_13-hpack_st_data, st_14-hpack_st_data, st_15-hpack_st_data, st_16-hpack_st_data
    .hword st_17-hpack_st_data, st_18-hpack_st_data, st_19-hpack_st_data, st_20-hpack_st_data
    .hword st_21-hpack_st_data, st_22-hpack_st_data, st_23-hpack_st_data, st_24-hpack_st_data
    .hword st_25-hpack_st_data, st_26-hpack_st_data, st_27-hpack_st_data, st_28-hpack_st_data
    .hword st_29-hpack_st_data, st_30-hpack_st_data, st_31-hpack_st_data, st_32-hpack_st_data
    .hword st_33-hpack_st_data, st_34-hpack_st_data, st_35-hpack_st_data, st_36-hpack_st_data
    .hword st_37-hpack_st_data, st_38-hpack_st_data, st_39-hpack_st_data, st_40-hpack_st_data
    .hword st_41-hpack_st_data, st_42-hpack_st_data, st_43-hpack_st_data, st_44-hpack_st_data
    .hword st_45-hpack_st_data, st_46-hpack_st_data, st_47-hpack_st_data, st_48-hpack_st_data
    .hword st_49-hpack_st_data, st_50-hpack_st_data, st_51-hpack_st_data, st_52-hpack_st_data
    .hword st_53-hpack_st_data, st_54-hpack_st_data, st_55-hpack_st_data, st_56-hpack_st_data
    .hword st_57-hpack_st_data, st_58-hpack_st_data, st_59-hpack_st_data, st_60-hpack_st_data
    .hword st_61-hpack_st_data

// HTTP/2 Client Connection Preface (24B) + Initial SETTINGS (27B) + Conn WINDOW_UPDATE (13B) = 64B
h2_client_init_blob:
    .ascii "PRI * HTTP/2.0"
    .byte 13, 10, 13, 10
    .ascii "SM"
    .byte 13, 10, 13, 10
// SETTINGS frame: len=18, type=0x04, flags=0x00, stream=0
    .byte 0, 0, 18, 4, 0, 0, 0, 0, 0
    .byte 0, 2, 0, 0, 0, 0    // SETTINGS_ENABLE_PUSH = 0
    .byte 0, 4, 0, 64, 0, 0    // SETTINGS_INITIAL_WINDOW_SIZE = 4 MB
    .byte 0, 6, 0, 1, 0, 0    // SETTINGS_MAX_HEADER_LIST_SIZE = 65536
// WINDOW_UPDATE frame: len=4, type=0x08, flags=0x00, stream=0, inc=0x003F0000
    .byte 0, 0, 4, 8, 0, 0, 0, 0, 0
    .byte 0, 63, 0, 0

// Empty SETTINGS ACK frame (9 bytes)
h2_settings_ack:
    .byte 0, 0, 0, 4, 1, 0, 0, 0, 0

// Pre-encoded static request HPACK headers (literal without indexing, raw strings):
//   user-agent (58):      0x0F, 0x2B, 39, "Assemblium/0.2 (Linux x86_64; Pure ASM)"
//   accept (19):          0x0F, 0x04, 49, "text/html,text/css,image/png,image/jpeg,*/*;q=0.8"
//   accept-encoding (16): 0x0F, 0x01, 8,  "br, gzip"
//   accept-language (17): 0x0F, 0x02, 14, "en-US,en;q=0.9"
h2_static_req_hdrs:
    .byte 15, 43, 40
    .ascii "Assemblium/0.2 (Linux aarch64; Pure ASM)"
    .byte 15, 4, 49
    .ascii "text/html,text/css,image/png,image/jpeg,*/*;q=0.8"
    .byte 15, 1, 8
    .ascii "br, gzip"
    .byte 15, 2, 14
    .ascii "en-US,en;q=0.9"

// Pre-encoded POST content-type header: index 31 (0x0F, 0x10), len 33
h2_post_ctype_hdr:
    .byte 15, 16, 33
    .ascii "application/x-www-form-urlencoded"

// Response header matching strings
h2_hdr_status:
    .ascii ":status"
h2_hdr_location:
    .ascii "location"
h2_hdr_ctype:
    .ascii "content-type"
h2_hdr_ce:
    .ascii "content-encoding"
h2_tok_br:
    .ascii "br"
h2_tok_gzip:
    .ascii "gzip"
h2_tok_deflate:
    .ascii "deflate"

// ============================================================================
// Code Section
// ============================================================================
.section .text, "ax", %progbits
.balign 16

.global hpack_huffman_decode
.global hpack_decode_block
.global h2_init_conn
.global h2_close_conn
.global h2_fetch_multi
.global h2_fetch_one

// ----------------------------------------------------------------------------
// hpack_huffman_decode(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax
// RFC 7541 Appendix B canonical MSB-first Huffman decoder.
// Returns decoded length (>= 0) on success, or -1 on error (EOS / bad pad / overflow).
// ----------------------------------------------------------------------------
hpack_huffman_decode:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov x21, x0    // src
    mov x22, x1    // src_len
    mov x23, x2    // dst
    mov x24, x3    // dst_cap

    mov w4, #0    // dst_pos = 0
    mov w5, #0    // d = 0 (canonical code delta)
    mov w9, #0    // sym_idx = 0
    mov w10, #0    // bit_len = 0 (0..30)
    mov w19, #1    // all_ones = 1 (tracks valid EOS padding)

    adrp x0, hpack_huff_count
    add x0, x0, :lo12:hpack_huff_count
    adrp x1, hpack_huff_syms
    add x1, x1, :lo12:hpack_huff_syms

    mov w3, #0    // src_pos = 0
hpack_huffman_decode.byte_loop:
    cmp x3, x22
    b.hs hpack_huffman_decode.end_input
    ldrb w2, [x21, x3]    // cur byte
    add x3, x3, #1
    mov w14, #8    // 8 bits in byte (MSB first)
    bfi x2, x14, #8, #8
hpack_huffman_decode.bit_loop:
// Extract MSB of dl into eax (0 or 1)
    ubfx w15, w2, #7, #1
    lsl w14, w2, #1
    bfi x2, x14, #0, #8
    negs wzr, w15
    cset w12, lo
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    and w19, w19, w8    // all_ones &= bit
    add w10, w10, #1    // bit_len++
    lsl w5, w5, #1
    orr w5, w5, w8    // d = (d << 1) | bit

    ldrb w8, [x0, x10]    // c = count[bit_len]
    cmp w5, w8
    b.lo hpack_huffman_decode.emit_sym
    sub w5, w5, w8    // d -= c
    add w9, w9, w8    // sym_idx += c
    cmp w10, #30
    b.hs hpack_huffman_decode.err    // EOS or invalid 30+ bit code
    ubfx w14, w2, #8, #8
    lsl w12, w14, #24
    mov w13, #0x1000000
    cmp w12, w13
    sub w14, w14, #1
    bfi x2, x14, #8, #8
    b.ne hpack_huffman_decode.bit_loop
    b hpack_huffman_decode.byte_loop

hpack_huffman_decode.emit_sym:
    cmp x4, x24
    b.hs hpack_huffman_decode.err    // destination overflow
    add w9, w9, w5
    ldrb w14, [x1, x9]
    bfi x8, x14, #0, #8
    strb w8, [x23, x4]
    add x4, x4, #1
// Reset state for next symbol
    mov w5, #0
    mov w9, #0
    mov w10, #0
    mov w19, #1
    ubfx w14, w2, #8, #8
    lsl w12, w14, #24
    mov w13, #0x1000000
    cmp w12, w13
    sub w14, w14, #1
    bfi x2, x14, #8, #8
    b.ne hpack_huffman_decode.bit_loop
    b hpack_huffman_decode.byte_loop

hpack_huffman_decode.end_input:
// Trailing padding must be 0..7 bits, all 1s
    cbz w10, hpack_huffman_decode.ok
    cmp w10, #7
    b.hi hpack_huffman_decode.err
    cbz w19, hpack_huffman_decode.err
hpack_huffman_decode.ok:
    mov x8, x4
    b hpack_huffman_decode.ret
hpack_huffman_decode.err:
    mov x8, #-1
hpack_huffman_decode.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: h2_tls_write_all(rdi=tls, rsi=buf, rdx=len) -> rax (0 ok, -1 err)
// ----------------------------------------------------------------------------
h2_tls_write_all:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // tls
    mov x21, x1    // buf
    mov x22, x2    // rem
h2_tls_write_all.loop:
    cbz x22, h2_tls_write_all.ok
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call tls_write
    cmp x8, #0
    b.le h2_tls_write_all.err
    add x21, x21, x8
    sub x22, x22, x8
    b h2_tls_write_all.loop
h2_tls_write_all.ok:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
h2_tls_write_all.err:
    mov x8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: h2_tls_read_exact(rdi=tls, rsi=buf, rdx=len) -> rax (0 ok, -1 err)
// ----------------------------------------------------------------------------
h2_tls_read_exact:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
h2_tls_read_exact.loop:
    cbz x22, h2_tls_read_exact.ok
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call tls_read
    cmp x8, #0
    b.le h2_tls_read_exact.err
    add x21, x21, x8
    sub x22, x22, x8
    b h2_tls_read_exact.loop
h2_tls_read_exact.ok:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
h2_tls_read_exact.err:
    mov x8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: h2_send_win_update(rdi=tls, esi=stream_id, edx=increment) -> rax
// ----------------------------------------------------------------------------
h2_send_win_update:
    sub x28, x28, #24    // 13-byte frame + align
    strb wzr, [x28]
    strb wzr, [x28, #1]
    mov w14, #4    // len = 4
    strb w14, [x28, #2]
    mov w14, #8    // type = WINDOW_UPDATE
    strb w14, [x28, #3]
    strb wzr, [x28, #4]    // flags = 0
    rev w1, w1
    str w1, [x28, #5]    // stream_id (BE)
    and w2, w2, #0x7fffffff
    rev w2, w2
    str w2, [x28, #9]    // increment (31-bit BE)
    mov x1, x28
    mov w2, #13
    call h2_tls_write_all
    add x28, x28, #24
    return

// ----------------------------------------------------------------------------
// Internal: hpack_encode_int(rdi=dst, esi=first_byte_high, edx=prefix_bits, rcx=val)
// -> rax = new_dst
// ----------------------------------------------------------------------------
hpack_encode_int:
    mov x4, x3    // val
    mov w3, w2
    mov w8, #1
    lsl w8, w8, w3
    sub w8, w8, #1    // mask = (1 << prefix_bits) - 1
    cmp x4, x8
    b.hs hpack_encode_int.multi
    mov w8, w4
    orr w8, w8, w1
    strb w8, [x0]
    add x0, x0, #1
    mov x8, x0
    return
hpack_encode_int.multi:
    orr w1, w1, w8
    strb w1, [x0]
    add x0, x0, #1
    sub x4, x4, x8
hpack_encode_int.lp:
    cmp x4, #128
    b.lo hpack_encode_int.last
    mov w8, w4
    and w8, w8, #0x7f
    orr w8, w8, #0x80
    strb w8, [x0]
    add x0, x0, #1
    lsr x4, x4, #7
    b hpack_encode_int.lp
hpack_encode_int.last:
    strb w4, [x0]
    add x0, x0, #1
    mov x8, x0
    return

// ----------------------------------------------------------------------------
// Internal: hpack_encode_str(rdi=dst, rsi=str, rdx=len) -> rax = new_dst
// Encodes raw HPACK string (H=0, 7-bit prefix length + bytes).
// ----------------------------------------------------------------------------
hpack_encode_str:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1    // str
    mov x22, x2    // len
    mov w1, #0    // H=0
    mov w2, #7    // 7-bit prefix
    mov x3, x22
    call hpack_encode_int
    mov x19, x8    // dst after len
    cbz x22, hpack_encode_str.done
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call mem_copy
    add x19, x19, x22
hpack_encode_str.done:
    mov x8, x19
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: hpack_decode_int(rdi=ptr, rsi=end, edx=prefix_bits)
// -> rax = value (or -1 on error), rdx = new_ptr
// ----------------------------------------------------------------------------
hpack_decode_int:
    cmp x0, x1
    b.hs hpack_decode_int.err
    mov w3, w2
    mov w4, #1
    lsl w4, w4, w3
    sub w4, w4, #1    // mask = (1 << prefix_bits) - 1
    ldrb w8, [x0]
    add x0, x0, #1
    and w8, w8, w4
    cmp w8, w4
    b.lo hpack_decode_int.ok
    mov w5, #0    // shift = 0
hpack_decode_int.lp:
    cmp x0, x1
    b.hs hpack_decode_int.err
    cmp w5, #28
    b.hi hpack_decode_int.err
    ldrb w9, [x0]
    add x0, x0, #1
    mov w10, w9
    and w10, w10, #0x7f
    mov w3, w5
    lsl x10, x10, x3
    add x8, x8, x10
    add w5, w5, #7
    tst w9, #0x80
    b.ne hpack_decode_int.lp
hpack_decode_int.ok:
    mov x2, x0
    return
hpack_decode_int.err:
    mov x8, #-1
    mov x2, x0
    return

// ----------------------------------------------------------------------------
// Internal: hpack_decode_str(rdi=ptr, rsi=end, rdx=dst, rcx=dst_cap)
// -> rax = decoded_len (or -1 on error), rdx = new_ptr
// ----------------------------------------------------------------------------
hpack_decode_str:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    cmp x0, x1
    b.hs hpack_decode_str.err
    mov x21, x1    // end
    mov x22, x2    // dst
    mov x23, x3    // dst_cap
    ldrb w19, [x0]
    lsr w19, w19, #7    // ebx = H flag (0 or 1)
    mov w2, #7
    call hpack_decode_int    // rax = wire len, rdx = data start
    cmp x8, #0
    b.mi hpack_decode_str.err
    mov x24, x2    // data start
    add x3, x24, x8    // after_ptr
    cmp x3, x21
    b.hi hpack_decode_str.err
    str x3, [x28, #-8]!    // save after_ptr (stack aligned: 5 pushes + 1 push = 48B)
    cbnz w19, hpack_decode_str.huff
// Raw string literal (clamp copy to dst_cap if giant header)
    mov x19, x8
    cmp x19, x23
    b.ls hpack_decode_str.raw_ok
    mov x19, x23
hpack_decode_str.raw_ok:
    mov x0, x22
    mov x1, x24
    mov x2, x19
    call mem_copy
    mov x8, x19
    ldr x2, [x28], #8    // after_ptr
    b hpack_decode_str.ret
hpack_decode_str.huff:
    mov x0, x24
    mov x1, x8
    mov x2, x22
    mov x3, x23
    call hpack_huffman_decode
    ldr x2, [x28], #8    // after_ptr
    b hpack_decode_str.ret
hpack_decode_str.err:
    mov x8, #-1
    mov x2, x0
hpack_decode_str.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: hpack_dyntab_evict_to(rdi=h2_ptr, esi=target_max_bytes)
// Evicts oldest dynamic table entries until DYNTAB_LEN <= target_max_bytes.
// ----------------------------------------------------------------------------
hpack_dyntab_evict_to:
    ldr x4, [x0, #32]    // mov r8, [rdi + H2CONN_DYNTAB_PTR]
    cbz x4, hpack_dyntab_evict_to.done
    ldr w3, [x0, #48]    // mov ecx, [rdi + H2CONN_DYNTAB_CNT]
    ldr w2, [x0, #40]    // mov edx, [rdi + H2CONN_DYNTAB_LEN]
    ldr w5, [x4]    // mov r9d, [r8 + DT_HEAD]
hpack_dyntab_evict_to.lp:
    cbz w3, hpack_dyntab_evict_to.store
    cmp w2, w1
    b.ls hpack_dyntab_evict_to.store
// Oldest slot = (head - (cnt - 1)) & 255
    mov w8, w5
    sub w8, w8, w3
    add w8, w8, #1
    and w8, w8, #0xff
    lsl w8, w8, #4    // * DT_ENT_SIZE (16)
    add x16, x4, x8    // sub edx, [r8 + DT_DESCS + rax + DT_ENT_RFCSZ]
    ldr w15, [x16, #24]
    sub w2, w2, w15
    sub w3, w3, #1
    b hpack_dyntab_evict_to.lp
hpack_dyntab_evict_to.store:
    str w3, [x0, #48]    // mov [rdi + H2CONN_DYNTAB_CNT], ecx
    str w2, [x0, #40]    // mov [rdi + H2CONN_DYNTAB_LEN], edx
    cbnz w3, hpack_dyntab_evict_to.done
    str wzr, [x4, #4]    // mov dword [r8 + DT_POOL_POS], 0
hpack_dyntab_evict_to.done:
    return

// ----------------------------------------------------------------------------
// Internal: hpack_dyntab_insert(rdi=h2_ptr, rsi=name, rdx=nlen, rcx=val, r8=vlen)
// Inserts (name, val) into HPACK dynamic table per RFC 7541 Section 4.4.
// ----------------------------------------------------------------------------
hpack_dyntab_insert:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #16    // [0]=val, [8]=vlen

    mov x19, x0    // h2
    mov x21, x1    // name
    mov x22, x2    // nlen
    str x3, [x28]    // val
    str x4, [x28, #8]    // vlen

    ldr x23, [x19, #32]    // mov r14, [rbx + H2CONN_DYNTAB_PTR]
    cbz x23, hpack_dyntab_insert.done

// rfc_size = nlen + vlen + 32
    add x24, x22, x4
    add x24, x24, #32
    ldr w8, [x19, #44]    // mov eax, [rbx + H2CONN_DYNTAB_CAP]
    cmp x24, x8
    b.ls hpack_dyntab_insert.fits
// Oversized entry empties dynamic table (RFC 7541 4.4)
    str wzr, [x19, #48]    // mov dword [rbx + H2CONN_DYNTAB_CNT], 0
    str wzr, [x19, #40]    // mov dword [rbx + H2CONN_DYNTAB_LEN], 0
    str wzr, [x23, #4]    // mov dword [r14 + DT_POOL_POS], 0
    b hpack_dyntab_insert.done

hpack_dyntab_insert.fits:
// Evict until DYNTAB_LEN + rfc_size <= DYNTAB_CAP
    mov w1, w8
    sub w1, w1, w24
    mov x0, x19
    call hpack_dyntab_evict_to

// Also cap entry count at 255
    ldr w14, [x19, #48]    // cmp dword [rbx + H2CONN_DYNTAB_CNT], 255
    cmp w14, #255
    b.lo hpack_dyntab_insert.chk_pool
    ldr w3, [x19, #48]    // mov ecx, [rbx + H2CONN_DYNTAB_CNT]
    ldr w8, [x23]    // mov eax, [r14 + DT_HEAD]
    sub w8, w8, w3
    add w8, w8, #1
    and w8, w8, #0xff
    lsl w8, w8, #4
    add x16, x23, x8    // mov edx, [r14 + DT_DESCS + rax + DT_ENT_RFCSZ]
    ldr w2, [x16, #24]
    ldr w14, [x19, #40]    // sub [rbx + H2CONN_DYNTAB_LEN], edx
    sub w14, w14, w2
    str w14, [x19, #40]
    ldr w14, [x19, #48]    // dec dword [rbx + H2CONN_DYNTAB_CNT]
    sub w14, w14, #1
    str w14, [x19, #48]

hpack_dyntab_insert.chk_pool:
// Check if string pool needs compaction
    ldr w8, [x23, #4]    // mov eax, [r14 + DT_POOL_POS]
    ldr x3, [x28, #8]    // vlen
    add x2, x8, x22
    add x2, x2, x3
    cmp x2, #57344    // cmp rdx, DT_POOL_LIMIT
    b.ls hpack_dyntab_insert.pool_ready

// Compact live entries' strings (<= 4064 bytes total) through DT_COMPACT_TMP
    mov w8, #0    // compact_off = 0
    ldr w3, [x19, #48]    // mov ecx, [rbx + H2CONN_DYNTAB_CNT]
    mov w2, #0    // k = 0..cnt-1
hpack_dyntab_insert.cmp_lp:
    cmp w2, w3
    b.hs hpack_dyntab_insert.cmp_back
    ldr w4, [x23]    // mov r8d, [r14 + DT_HEAD]
    sub w4, w4, w2
    and w4, w4, #0xff
    lsl w4, w4, #4
    add x5, x23, x4    // lea r9, [r14 + DT_DESCS + r8]
    add x5, x5, #16
    ldr w1, [x5]    // mov esi, [r9 + DT_ENT_OFF]
    ldrh w9, [x5, #4]    // movzx r10d, word [r9 + DT_ENT_NLEN]
    ldrh w10, [x5, #6]    // movzx r11d, word [r9 + DT_ENT_VLEN]
    add w9, w9, w10    // total bytes for entry
    str w8, [x5]    // mov [r9 + DT_ENT_OFF], eax  ; new offset
    stp x3, x8, [x28, #-16]!
    stp x9, x2, [x28, #-16]!
    add x0, x23, x8    // lea rdi, [r14 + DT_COMPACT_TMP + rax]
    add x0, x0, #61440
    add x0, x0, #16
    add x1, x23, x1    // lea rsi, [r14 + DT_POOL + rsi]
    add x1, x1, #4096
    add x1, x1, #16
    mov x2, x9
    call mem_copy
    ldp x9, x2, [x28], #16
    ldp x3, x8, [x28], #16
    add w8, w8, w9
    add w2, w2, #1
    b hpack_dyntab_insert.cmp_lp
hpack_dyntab_insert.cmp_back:
    sub x28, x28, #8
    str x8, [x28, #-8]!
    add x0, x23, #4096    // lea rdi, [r14 + DT_POOL]
    add x0, x0, #16
    add x1, x23, #61440    // lea rsi, [r14 + DT_COMPACT_TMP]
    add x1, x1, #16
    mov x2, x8
    call mem_copy
    ldr x8, [x28], #8
    add x28, x28, #8
    str w8, [x23, #4]    // mov [r14 + DT_POOL_POS], eax

hpack_dyntab_insert.pool_ready:
// Advance head = (head + 1) & 255
    ldr w8, [x23]    // mov eax, [r14 + DT_HEAD]
    add w8, w8, #1
    and w8, w8, #0xff
    str w8, [x23]    // mov [r14 + DT_HEAD], eax

// Fill descriptor
    lsl w8, w8, #4
    add x5, x23, x8    // lea r9, [r14 + DT_DESCS + rax]
    add x5, x5, #16
    ldr w2, [x23, #4]    // mov edx, [r14 + DT_POOL_POS]
    str w2, [x5]    // mov [r9 + DT_ENT_OFF], edx
    strh w22, [x5, #4]    // mov [r9 + DT_ENT_NLEN], r13w
    ldr x8, [x28, #8]
    strh w8, [x5, #6]    // mov [r9 + DT_ENT_VLEN], ax
    str w24, [x5, #8]    // mov [r9 + DT_ENT_RFCSZ], r15d

// Copy name & value into string pool
    add x0, x23, x2    // lea rdi, [r14 + DT_POOL + rdx]
    add x0, x0, #4096
    add x0, x0, #16
    mov x1, x21
    mov x2, x22
    call mem_copy
    add x0, x8, x22
    ldr x1, [x28]    // val
    ldr x2, [x28, #8]    // vlen
    call mem_copy

    mov x8, x22
    ldr x15, [x28, #8]
    add x8, x8, x15
    ldr w14, [x23, #4]    // add [r14 + DT_POOL_POS], eax
    add w14, w14, w8
    str w14, [x23, #4]
    ldr w14, [x19, #48]    // inc dword [rbx + H2CONN_DYNTAB_CNT]
    add w14, w14, #1
    str w14, [x19, #48]
    ldr w14, [x19, #40]    // add [rbx + H2CONN_DYNTAB_LEN], r15d
    add w14, w14, w24
    str w14, [x19, #40]

hpack_dyntab_insert.done:
    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: hpack_lookup(rdi=h2_ptr, rsi=index, rdx=out_name_ptr, rcx=out_nlen_ptr,
//                        r8=out_val_ptr, r9=out_vlen_ptr) -> rax (0 ok, -1 err)
// Looks up 1-based HPACK index in static (1..61) or dynamic (62..) table.
// ----------------------------------------------------------------------------
hpack_lookup:
    cbz x1, hpack_lookup.err
    cmp x1, #61
    b.hi hpack_lookup.dyn
// Static table lookup
    sub x1, x1, #1
    adrp x8, hpack_st_offs
    add x8, x8, :lo12:hpack_st_offs
    ldrh w8, [x8, x1, lsl #1]
    adrp x9, hpack_st_data
    add x9, x9, :lo12:hpack_st_data
    add x9, x9, x8
    ldrb w10, [x9]    // nlen
    add x9, x9, #1
    str x9, [x2]    // name_ptr
    str x10, [x3]    // nlen
    add x9, x9, x10
    ldrb w10, [x9]    // vlen
    add x9, x9, #1
    cbz x4, hpack_lookup.ok
    str x9, [x4]    // val_ptr
    str x10, [x5]    // vlen
hpack_lookup.ok:
    mov w8, #0
    return
hpack_lookup.dyn:
    sub x1, x1, #62    // k = 0..cnt-1
    ldr w8, [x0, #48]    // mov eax, [rdi + H2CONN_DYNTAB_CNT]
    cmp x1, x8
    b.hs hpack_lookup.err
    ldr x9, [x0, #32]    // mov r10, [rdi + H2CONN_DYNTAB_PTR]
    cbz x9, hpack_lookup.err
    ldr w8, [x9]    // mov eax, [r10 + DT_HEAD]
    sub w8, w8, w1
    and w8, w8, #0xff
    lsl w8, w8, #4
    add x10, x9, x8    // lea r11, [r10 + DT_DESCS + rax]
    add x10, x10, #16
    ldr w8, [x10]    // mov eax, [r11 + DT_ENT_OFF]
    add x8, x9, x8    // lea rax, [r10 + DT_POOL + rax]
    add x8, x8, #4096
    add x8, x8, #16
    str x8, [x2]    // name_ptr
    ldrh w9, [x10, #4]    // movzx r10d, word [r11 + DT_ENT_NLEN]
    str x9, [x3]    // nlen
    cbz x4, hpack_lookup.ok
    add x8, x8, x9
    str x8, [x4]    // val_ptr
    ldrh w9, [x10, #6]    // movzx r10d, word [r11 + DT_ENT_VLEN]
    str x9, [x5]    // vlen
    mov w8, #0
    return
hpack_lookup.err:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// Internal: h2_apply_header(rdi=resp_or_null, rsi=st_ptr_or_null,
//                           rdx=name, rcx=nlen, r8=val, r9=vlen)
// Extracts :status, location, content-type, content-encoding into HttpResponse.
// ----------------------------------------------------------------------------
h2_apply_header:
    cbz x0, h2_apply_header.ret_fast
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #16    // [0]=tmp_num
    mov x19, x0    // resp
    mov x21, x1    // st_ptr
    mov x22, x2    // name
    mov x23, x3    // nlen
    mov x24, x4    // val
    str x5, [x28, #8]    // vlen

// 1. ":status" (7)
    cmp x23, #7
    b.ne h2_apply_header.chk_loc
    mov x0, x22
    mov w1, #7
    adrp x2, h2_hdr_status
    add x2, x2, :lo12:h2_hdr_status
    mov w3, #7
    call str_eq_ci
    cbz x8, h2_apply_header.done
    mov x0, x24
    ldr x1, [x28, #8]
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    str w8, [x19]    // mov [rbx + RESP_STATUS], eax
    b h2_apply_header.done

h2_apply_header.chk_loc:
// 2. "location" (8)
    cmp x23, #8
    b.ne h2_apply_header.chk_ctype
    mov x0, x22
    mov w1, #8
    adrp x2, h2_hdr_location
    add x2, x2, :lo12:h2_hdr_location
    mov w3, #8
    call str_eq_ci
    cbz x8, h2_apply_header.done
    ldr x3, [x28, #8]
    cmp x3, #1023    // cmp rcx, URL_MAX_LEN - 1
    b.lo h2_apply_header.loc_ok
    mov w3, #1023    // mov rcx, URL_MAX_LEN - 1
h2_apply_header.loc_ok:
    mov x23, x3
    add x0, x19, #48    // lea rdi, [rbx + RESP_FINAL_URL]
    mov x1, x24
    mov x2, x23
    call mem_copy
    add x16, x19, x23    // mov byte [rbx + RESP_FINAL_URL + r14], 0
    strb wzr, [x16, #48]
    str w23, [x19, #40]    // mov [rbx + RESP_FINAL_URL_LEN], r14d
    b h2_apply_header.done

h2_apply_header.chk_ctype:
// 3. "content-type" (12)
    cmp x23, #12
    b.ne h2_apply_header.chk_ce
    mov x0, x22
    mov w1, #12
    adrp x2, h2_hdr_ctype
    add x2, x2, :lo12:h2_hdr_ctype
    mov w3, #12
    call str_eq_ci
    cbz x8, h2_apply_header.done
    ldr x3, [x28, #8]
    cmp x3, #127    // cmp rcx, CTYPE_MAX_LEN - 1
    b.lo h2_apply_header.ct_ok
    mov w3, #127    // mov rcx, CTYPE_MAX_LEN - 1
h2_apply_header.ct_ok:
    mov x23, x3
    add x0, x19, #1072    // lea rdi, [rbx + RESP_CTYPE]
    mov x1, x24
    mov x2, x23
    call mem_copy
    add x16, x19, x23    // mov byte [rbx + RESP_CTYPE + r14], 0
    strb wzr, [x16, #1072]
    str w23, [x19, #44]    // mov [rbx + RESP_CTYPE_LEN], r14d
    b h2_apply_header.done

h2_apply_header.chk_ce:
// 4. "content-encoding" (16)
    cmp x23, #16
    b.ne h2_apply_header.done
    mov x0, x22
    mov w1, #16
    adrp x2, h2_hdr_ce
    add x2, x2, :lo12:h2_hdr_ce
    mov w3, #16
    call str_eq_ci
    cbz x8, h2_apply_header.done
    cbz x21, h2_apply_header.done
    mov x0, x24
    ldr x1, [x28, #8]
    adrp x2, h2_tok_br
    add x2, x2, :lo12:h2_tok_br
    mov w3, #2
    call str_find_substr_ci
    cmp x8, #0
    b.mi h2_apply_header.chk_gzip
    mov w14, #3    // mov dword [r12 + ST_ENC], 3
    str w14, [x21]
    b h2_apply_header.done
h2_apply_header.chk_gzip:
    mov x0, x24
    ldr x1, [x28, #8]
    adrp x2, h2_tok_gzip
    add x2, x2, :lo12:h2_tok_gzip
    mov w3, #4
    call str_find_substr_ci
    cmp x8, #0
    b.mi h2_apply_header.chk_deflate
    mov w14, #1    // mov dword [r12 + ST_ENC], 1
    str w14, [x21]
    b h2_apply_header.done
h2_apply_header.chk_deflate:
    mov x0, x24
    ldr x1, [x28, #8]
    adrp x2, h2_tok_deflate
    add x2, x2, :lo12:h2_tok_deflate
    mov w3, #7
    call str_find_substr_ci
    cmp x8, #0
    b.mi h2_apply_header.done
    mov w14, #2    // mov dword [r12 + ST_ENC], 2
    str w14, [x21]

h2_apply_header.done:
    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
h2_apply_header.ret_fast:
    return

// ----------------------------------------------------------------------------
// Internal: hpack_decode_block(rdi=h2, rsi=blk, rdx=blk_len, rcx=scratch,
//                              r8=resp_or_null, r9=st_or_null) -> rax (0 ok, -1 err)
// Decodes a complete RFC 7541 header block, updating dynamic table & response.
// ----------------------------------------------------------------------------

hpack_decode_block:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88    // sub rsp, HB_FRAME

    str x0, [x28]    // mov [rsp + HB_H2], rdi
    mov x21, x1    // cur ptr
    add x8, x1, x2
    str x8, [x28, #8]    // mov [rsp + HB_END], rax
    str x3, [x28, #16]    // mov [rsp + HB_SCRATCH], rcx
    str x4, [x28, #24]    // mov [rsp + HB_RESP], r8
    str x5, [x28, #32]    // mov [rsp + HB_ST], r9

hpack_decode_block.loop:
    ldr x15, [x28, #8]    // cmp r12, [rsp + HB_END]
    cmp x21, x15
    b.hs hpack_decode_block.ok
    ldrb w8, [x21]

// Case 1: Indexed Header Field (1xxxxxxx)
    tst w8, #0x80
    b.eq hpack_decode_block.chk_inc_idx
    mov x0, x21
    ldr x1, [x28, #8]    // mov rsi, [rsp + HB_END]
    mov w2, #7
    call hpack_decode_int
    cmp x8, #0
    b.le hpack_decode_block.err    // index 0 or error
    mov x21, x2
    ldr x0, [x28]    // mov rdi, [rsp + HB_H2]
    mov x1, x8
    add x2, x28, #40    // lea rdx, [rsp + HB_NPTR]
    add x3, x28, #48    // lea rcx, [rsp + HB_NLEN]
    add x4, x28, #56    // lea r8,  [rsp + HB_VPTR]
    add x5, x28, #64    // lea r9,  [rsp + HB_VLEN]
    call hpack_lookup
    cmp x8, #0
    b.mi hpack_decode_block.err
    ldr x0, [x28, #24]    // mov rdi, [rsp + HB_RESP]
    ldr x1, [x28, #32]    // mov rsi, [rsp + HB_ST]
    ldr x2, [x28, #40]    // mov rdx, [rsp + HB_NPTR]
    ldr x3, [x28, #48]    // mov rcx, [rsp + HB_NLEN]
    ldr x4, [x28, #56]    // mov r8,  [rsp + HB_VPTR]
    ldr x5, [x28, #64]    // mov r9,  [rsp + HB_VLEN]
    call h2_apply_header
    b hpack_decode_block.loop

hpack_decode_block.chk_inc_idx:
// Case 2: Literal with Incremental Indexing (01xxxxxx)
    tst w8, #0x40
    b.eq hpack_decode_block.chk_size_upd
    mov w14, #1    // mov dword [rsp + HB_INDEXING], 1
    str w14, [x28, #72]
    mov w2, #6
    b hpack_decode_block.decode_literal

hpack_decode_block.chk_size_upd:
// Case 3: Dynamic Table Size Update (001xxxxx)
    tst w8, #0x20
    b.eq hpack_decode_block.lit_no_idx
    mov x0, x21
    ldr x1, [x28, #8]    // mov rsi, [rsp + HB_END]
    mov w2, #5
    call hpack_decode_int
    cmp x8, #0
    b.mi hpack_decode_block.err
    mov x21, x2
    cmp x8, #4096    // cmp rax, H2_DYNTAB_MAX_RFC
    b.ls hpack_decode_block.sz_ok
    mov w8, #4096    // mov rax, H2_DYNTAB_MAX_RFC
hpack_decode_block.sz_ok:
    ldr x0, [x28]    // mov rdi, [rsp + HB_H2]
    str w8, [x0, #44]    // mov [rdi + H2CONN_DYNTAB_CAP], eax
    mov w1, w8
    call hpack_dyntab_evict_to
    b hpack_decode_block.loop

hpack_decode_block.lit_no_idx:
// Case 4: Literal without Indexing (0000xxxx) / Never Indexed (0001xxxx)
    str wzr, [x28, #72]    // mov dword [rsp + HB_INDEXING], 0
    mov w2, #4

hpack_decode_block.decode_literal:
    mov x0, x21
    ldr x1, [x28, #8]    // mov rsi, [rsp + HB_END]
    call hpack_decode_int    // rax = name index (0 if literal name), rdx = new_ptr
    cmp x8, #0
    b.mi hpack_decode_block.err
    mov x21, x2
    ldr x22, [x28, #16]    // mov r13, [rsp + HB_SCRATCH]
    add x23, x22, #98304    // lea r14, [r13 + H2_NAME_BUF_OFF]  ; name_buf
    add x24, x22, #114688    // lea r15, [r13 + H2_VAL_BUF_OFF]  ; val_buf

    cbz x8, hpack_decode_block.lit_name
// Indexed name -> copy into name_buf (safe against dynamic table eviction!)
    ldr x0, [x28]    // mov rdi, [rsp + HB_H2]
    mov x1, x8
    add x2, x28, #40    // lea rdx, [rsp + HB_NPTR]
    add x3, x28, #48    // lea rcx, [rsp + HB_NLEN]
    mov w4, #0
    mov w5, #0
    call hpack_lookup
    cmp x8, #0
    b.mi hpack_decode_block.err
    ldr x19, [x28, #48]    // mov rbx, [rsp + HB_NLEN]
    cmp x19, #16384    // cmp rbx, H2_KV_BUF_CAP
    b.ls hpack_decode_block.n_ok
    mov w19, #16384    // mov rbx, H2_KV_BUF_CAP
hpack_decode_block.n_ok:
    mov x0, x23
    ldr x1, [x28, #40]    // mov rsi, [rsp + HB_NPTR]
    mov x2, x19
    call mem_copy
    str x19, [x28, #48]    // mov [rsp + HB_NLEN], rbx
    b hpack_decode_block.dec_val

hpack_decode_block.lit_name:
    mov x0, x21
    ldr x1, [x28, #8]    // mov rsi, [rsp + HB_END]
    mov x2, x23
    mov w3, #16384    // mov ecx, H2_KV_BUF_CAP
    call hpack_decode_str
    cmp x8, #0
    b.mi hpack_decode_block.err
    str x8, [x28, #48]    // mov [rsp + HB_NLEN], rax
    mov x21, x2

hpack_decode_block.dec_val:
    mov x0, x21
    ldr x1, [x28, #8]    // mov rsi, [rsp + HB_END]
    mov x2, x24
    mov w3, #16384    // mov ecx, H2_KV_BUF_CAP
    call hpack_decode_str
    cmp x8, #0
    b.mi hpack_decode_block.err
    str x8, [x28, #64]    // mov [rsp + HB_VLEN], rax
    mov x21, x2

// Insert into dynamic table if Incremental Indexing
    // cmp dword [rsp + HB_INDEXING], 0
    ldr w14, [x28, #72]
    cbz w14, hpack_decode_block.apply_lit
    ldr x0, [x28]    // mov rdi, [rsp + HB_H2]
    mov x1, x23
    ldr x2, [x28, #48]    // mov rdx, [rsp + HB_NLEN]
    mov x3, x24
    ldr x4, [x28, #64]    // mov r8,  [rsp + HB_VLEN]
    call hpack_dyntab_insert

hpack_decode_block.apply_lit:
    ldr x0, [x28, #24]    // mov rdi, [rsp + HB_RESP]
    ldr x1, [x28, #32]    // mov rsi, [rsp + HB_ST]
    mov x2, x23
    ldr x3, [x28, #48]    // mov rcx, [rsp + HB_NLEN]
    mov x4, x24
    ldr x5, [x28, #64]    // mov r9,  [rsp + HB_VLEN]
    call h2_apply_header
    b hpack_decode_block.loop

hpack_decode_block.ok:
    mov w8, #0
    b hpack_decode_block.ret
hpack_decode_block.err:
    mov x8, #-1
hpack_decode_block.ret:
    add x28, x28, #88    // add rsp, HB_FRAME
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// h2_init_conn(rdi=h2_ptr, rsi=tls_conn_ptr) -> rax (0 ok, -1 err)
// Initializes HTTP/2 connection, allocates 64 KB HPACK dynamic table, sends
// client connection preface + initial SETTINGS + connection WINDOW_UPDATE.
// ----------------------------------------------------------------------------
h2_init_conn:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8    // 16-byte align
    cbz x0, h2_init_conn.fail
    cbz x1, h2_init_conn.fail
    mov x19, x0    // h2_ptr
    mov x21, x1    // tls_conn_ptr

// Zero H2Conn (64 bytes)
    mov x0, x19
    mov w1, #64    // mov esi, H2CONN_SIZE
    call mem_zero

    str x21, [x19]    // mov [rbx + H2CONN_TLS_PTR], r12
    mov w14, #1    // mov dword [rbx + H2CONN_NEXT_STREAM], 1
    str w14, [x19, #8]
    mov w14, #65535    // mov dword [rbx + H2CONN_PEER_WIN], 65535
    str w14, [x19, #12]
    mov w14, #65535    // mov dword [rbx + H2CONN_LOCAL_WIN], 65535
    str w14, [x19, #16]
    mov w14, #16384    // mov dword [rbx + H2CONN_MAX_FRAME], 16384
    str w14, [x19, #20]
    mov w14, #4096    // mov dword [rbx + H2CONN_DYNTAB_CAP], H2_DYNTAB_MAX_RFC
    str w14, [x19, #44]

// Allocate 64 KB dynamic table
    mov w0, #0x10000    // mov edi, H2_DYNTAB_ALLOC
    call mem_alloc_pages
    cbz x8, h2_init_conn.fail
    str x8, [x19, #32]    // mov [rbx + H2CONN_DYNTAB_PTR], rax
    str wzr, [x8]    // mov dword [rax + DT_HEAD], 0
    str wzr, [x8, #4]    // mov dword [rax + DT_POOL_POS], 0

// Send preface + SETTINGS + WINDOW_UPDATE in a single TLS record
    mov x0, x21
    adrp x1, h2_client_init_blob
    add x1, x1, :lo12:h2_client_init_blob
    mov w2, #64
    call h2_tls_write_all
    cmp x8, #0
    b.mi h2_init_conn.fail_free

    mov w14, #1    // mov dword [rbx + H2CONN_ACTIVE], 1
    str w14, [x19, #24]
    mov w8, #0
    b h2_init_conn.ret

h2_init_conn.fail_free:
    ldr x0, [x19, #32]    // mov rdi, [rbx + H2CONN_DYNTAB_PTR]
    mov w1, #0x10000    // mov esi, H2_DYNTAB_ALLOC
    call mem_free_pages
    str xzr, [x19, #32]    // mov qword [rbx + H2CONN_DYNTAB_PTR], 0
h2_init_conn.fail:
    mov x8, #-1
h2_init_conn.ret:
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// h2_close_conn(rdi=h2_ptr)
// Frees HPACK dynamic table and marks HTTP/2 connection inactive.
// ----------------------------------------------------------------------------
h2_close_conn:
    cbz x0, h2_close_conn.done
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x0, [x19, #32]    // mov rdi, [rbx + H2CONN_DYNTAB_PTR]
    cbz x0, h2_close_conn.clear
    mov w1, #0x10000    // mov esi, H2_DYNTAB_ALLOC
    call mem_free_pages
h2_close_conn.clear:
    str xzr, [x19, #32]    // mov qword [rbx + H2CONN_DYNTAB_PTR], 0
    str wzr, [x19, #24]    // mov dword [rbx + H2CONN_ACTIVE], 0
    str wzr, [x19, #48]    // mov dword [rbx + H2CONN_DYNTAB_CNT], 0
    str wzr, [x19, #40]    // mov dword [rbx + H2CONN_DYNTAB_LEN], 0
    ldr x19, [x28], #8
h2_close_conn.done:
    return

// ----------------------------------------------------------------------------
// Internal: h2_finalize_stream(rdi=h2, rsi=req, rdx=st_ptr)
// Decompresses gzip/deflate body if needed, NUL-terminates, populates telemetry.
// ----------------------------------------------------------------------------
h2_finalize_stream:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [0]=dec_len, [8]=dec_buf, [16]=dec_cap

    mov x19, x0    // h2
    mov x21, x1    // req
    mov x22, x2    // st_ptr
    ldr x23, [x21, #32]    // mov r14, [r12 + H2REQ_RESP_PTR]

// Decompress if Content-Encoding was br (3), gzip (1), or deflate (2)
    ldr w8, [x22]    // mov eax, [r13 + ST_ENC]
    cbz w8, h2_finalize_stream.nul_term
    ldr x3, [x23, #16]    // mov rcx, [r14 + RESP_BODY_LEN]
    cbz x3, h2_finalize_stream.nul_term

    cmp w8, #3
    b.ne h2_finalize_stream.dec_gz_def

// Brotli (Content-Encoding: br)
    ldr x0, [x23, #8]    // mov rdi, [r14 + RESP_BODY_PTR]
    ldr x1, [x23, #16]    // mov rsi, [r14 + RESP_BODY_LEN]
    add x2, x28, #8    // &dec_buf
    mov x3, x28    // &dec_len
    add x4, x28, #16    // &dec_cap
    call brotli_decompress
    cmp x8, #0
    b.mi h2_finalize_stream.nul_term
    ldr x0, [x23, #8]    // mov rdi, [r14 + RESP_BODY_PTR]
    ldr x1, [x23, #24]    // mov rsi, [r14 + RESP_BODY_CAP]
    call mem_free_pages
    ldr x8, [x28, #8]
    str x8, [x23, #8]    // mov [r14 + RESP_BODY_PTR], rax
    ldr x8, [x28, #16]
    str x8, [x23, #24]    // mov [r14 + RESP_BODY_CAP], rax
    ldr x8, [x28]
    str x8, [x23, #16]    // mov [r14 + RESP_BODY_LEN], rax
    mov w14, #1    // mov dword [r14 + RESP_USED_BR], 1
    str w14, [x23, #1312]
    b h2_finalize_stream.nul_term

h2_finalize_stream.dec_gz_def:
// Estimate output buffer: max(body_len * 8, 512 KB), capped at 4 MB
    lsl x24, x3, #3
    cmp x24, #524288
    b.hs h2_finalize_stream.cap_chk
    mov w24, #0x80000
h2_finalize_stream.cap_chk:
    cmp x24, #4194304    // cmp r15, H2_BODY_MAX_CAP
    b.ls h2_finalize_stream.cap_align
    mov w24, #0x400000    // mov r15, H2_BODY_MAX_CAP
h2_finalize_stream.cap_align:
    add x24, x24, #4095
    and x24, x24, #0xfffffffffffff000

h2_finalize_stream.dec_try:
    mov x0, x24
    call mem_alloc_pages
    cbz x8, h2_finalize_stream.nul_term
    str x8, [x28, #8]    // dec_buf
    mov x5, x8

    ldr x0, [x23, #8]    // mov rdi, [r14 + RESP_BODY_PTR]
    ldr x1, [x23, #16]    // mov rsi, [r14 + RESP_BODY_LEN]
    mov x2, x5
    sub x3, x24, #1
    mov x4, x28    // &dec_len
    ldr w14, [x22]    // cmp dword [r13 + ST_ENC], 1
    cmp w14, #1
    b.eq h2_finalize_stream.do_gzip
    call inflate_zlib
    cmp x8, #0
    b.pl h2_finalize_stream.dec_ok
    ldr x0, [x23, #8]    // mov rdi, [r14 + RESP_BODY_PTR]
    ldr x1, [x23, #16]    // mov rsi, [r14 + RESP_BODY_LEN]
    ldr x2, [x28, #8]
    sub x3, x24, #1
    mov x4, x28
    call inflate_raw
    cmp x8, #0
    b.pl h2_finalize_stream.dec_ok
    b h2_finalize_stream.dec_retry
h2_finalize_stream.do_gzip:
    call inflate_gzip
    cmp x8, #0
    b.pl h2_finalize_stream.dec_ok

h2_finalize_stream.dec_retry:
    ldr x0, [x28, #8]
    mov x1, x24
    call mem_free_pages
    cmp x24, #4194304    // cmp r15, H2_BODY_MAX_CAP
    b.hs h2_finalize_stream.nul_term
    mov w24, #0x400000    // mov r15, H2_BODY_MAX_CAP
    b h2_finalize_stream.dec_try

h2_finalize_stream.dec_ok:
    ldr x0, [x23, #8]    // mov rdi, [r14 + RESP_BODY_PTR]
    ldr x1, [x23, #24]    // mov rsi, [r14 + RESP_BODY_CAP]
    call mem_free_pages
    ldr x8, [x28, #8]
    str x8, [x23, #8]    // mov [r14 + RESP_BODY_PTR], rax
    str x24, [x23, #24]    // mov [r14 + RESP_BODY_CAP], r15
    ldr x8, [x28]
    str x8, [x23, #16]    // mov [r14 + RESP_BODY_LEN], rax

h2_finalize_stream.nul_term:
    ldr x8, [x23, #8]    // mov rax, [r14 + RESP_BODY_PTR]
    cbz x8, h2_finalize_stream.chk_redir
    ldr x3, [x23, #16]    // mov rcx, [r14 + RESP_BODY_LEN]
    ldr x15, [x23, #24]    // cmp rcx, [r14 + RESP_BODY_CAP]
    cmp x3, x15
    b.hs h2_finalize_stream.chk_redir
    strb wzr, [x8, x3]

h2_finalize_stream.chk_redir:
// Preserve Location in RESP_FINAL_URL only for redirect statuses (301/302/303/307/308)
    ldr w8, [x23]    // mov eax, [r14 + RESP_STATUS]
    cmp w8, #301
    b.eq h2_finalize_stream.set_meta
    cmp w8, #302
    b.eq h2_finalize_stream.set_meta
    cmp w8, #303
    b.eq h2_finalize_stream.set_meta
    cmp w8, #307
    b.eq h2_finalize_stream.set_meta
    cmp w8, #308
    b.eq h2_finalize_stream.set_meta
    str wzr, [x23, #40]    // mov dword [r14 + RESP_FINAL_URL_LEN], 0
    strb wzr, [x23, #48]    // mov byte [r14 + RESP_FINAL_URL], 0

h2_finalize_stream.set_meta:
    ldr x3, [x19]    // mov rcx, [rbx + H2CONN_TLS_PTR]
    mov w14, #1    // mov dword [r14 + RESP_USED_TLS], 1
    str w14, [x23, #4]
    mov w14, #1    // mov dword [r14 + RESP_USED_H2], 1
    str w14, [x23, #1280]
    ldr w8, [x3, #372]    // mov eax, [rcx + TLS_CERT_VERIFIED]
    str w8, [x23, #1284]    // mov [r14 + RESP_CERT_VERIFIED], eax
    ldr w8, [x3, #380]    // mov eax, [rcx + TLS_HS_US]
    str w8, [x23, #1292]    // mov [r14 + RESP_TLS_US], eax
    mov w14, #1    // mov dword [r12 + H2REQ_DONE], 1
    str w14, [x21, #44]

    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: h2_find_stream(rdi=reqs_arr, esi=req_count, edx=stream_id) -> rax=idx or -1
// Finds an unfinished stream matching stream_id.
// ----------------------------------------------------------------------------
h2_find_stream:
    mov w3, #0
h2_find_stream.lp:
    cmp w3, w1
    b.hs h2_find_stream.not_found
    mov x13, #48    // imul rax, rcx, H2REQ_SIZE
    mul x8, x3, x13
    add x16, x0, x8    // cmp [rdi + rax + H2REQ_STREAM_ID], edx
    ldr w14, [x16, #40]
    cmp w14, w2
    b.ne h2_find_stream.next
    // cmp dword [rdi + rax + H2REQ_DONE], 0
    add x16, x0, x8
    ldr w14, [x16, #44]
    cbnz w14, h2_find_stream.not_found
    mov x8, x3
    return
h2_find_stream.next:
    add w3, w3, #1
    b h2_find_stream.lp
h2_find_stream.not_found:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// h2_fetch_multi(rdi=h2_ptr, rsi=host_ptr, rdx=host_len, rcx=reqs_arr, r8=req_count) -> rax
// Concurrently sends req_count (1..32) HTTP/2 requests and demultiplexes all responses.
// Returns 0 if at least 1 stream succeeded, -1 on transport error.
// ----------------------------------------------------------------------------

h2_fetch_multi:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #680    // sub rsp, FM_FRAME

    str xzr, [x20, #-88]    // mov qword [rbp - FM_SCRATCH], 0
    cbz x0, h2_fetch_multi.fail
    ldr w14, [x0, #24]    // cmp dword [rdi + H2CONN_ACTIVE], 1
    cmp w14, #1
    b.ne h2_fetch_multi.fail
    cbz x3, h2_fetch_multi.fail
    cbz x4, h2_fetch_multi.fail
    cmp x4, #32    // cmp r8, H2_MAX_STREAMS
    b.hi h2_fetch_multi.fail

    str x0, [x20, #-48]    // mov [rbp - FM_H2], rdi
    ldr x8, [x0]    // mov rax, [rdi + H2CONN_TLS_PTR]
    str x8, [x20, #-56]    // mov [rbp - FM_TLS], rax
    str x1, [x20, #-64]    // mov [rbp - FM_HOST_PTR], rsi
    str x2, [x20, #-72]    // mov [rbp - FM_HOST_LEN], rdx
    str x3, [x20, #-80]    // mov [rbp - FM_REQS], rcx
    str w4, [x20, #-96]    // mov [rbp - FM_COUNT], r8d
    str w4, [x20, #-100]    // mov [rbp - FM_REMAINING], r8d
    str wzr, [x20, #-104]    // mov dword [rbp - FM_CONN_UNACKED], 0
    str wzr, [x20, #-108]    // mov dword [rbp - FM_CONT_SID], 0
    str wzr, [x20, #-112]    // mov dword [rbp - FM_CONT_END], 0
    str wzr, [x20, #-116]    // mov dword [rbp - FM_CONT_LEN], 0

// Zero per-stream state array
    sub x0, x20, #720    // lea rdi, [rbp - FM_STREAMS]
    mov w1, #512    // mov esi, H2_MAX_STREAMS * ST_SIZE
    call mem_zero

// Allocate 128 KB scratch buffer
    mov w0, #0x20000    // mov edi, H2_SCRATCH_SIZE
    call mem_alloc_pages
    cbz x8, h2_fetch_multi.fail
    str x8, [x20, #-88]    // mov [rbp - FM_SCRATCH], rax

// ============================================================================
// Phase A: Send ALL req_count requests concurrently
// ============================================================================
    mov w21, #0    // i = 0
h2_fetch_multi.send_loop:
    ldr w15, [x20, #-96]    // cmp r12d, [rbp - FM_COUNT]
    cmp w21, w15
    b.hs h2_fetch_multi.recv_loop

    mov x13, #48    // imul r13, r12, H2REQ_SIZE
    mul x22, x21, x13
    ldr x15, [x20, #-80]    // add r13, [rbp - FM_REQS]  ; r13 = &reqs[i]
    add x22, x22, x15
    ldr x23, [x22, #32]    // mov r14, [r13 + H2REQ_RESP_PTR]

// Zero HttpResponse and allocate initial 64 KB body buffer
    mov x0, x23
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero
    mov w0, #0x10000    // mov edi, H2_BODY_INIT_CAP
    call mem_alloc_pages
    cbz x8, h2_fetch_multi.transport_err
    str x8, [x23, #8]    // mov [r14 + RESP_BODY_PTR], rax
    mov x14, #0x10000    // mov qword [r14 + RESP_BODY_CAP], H2_BODY_INIT_CAP
    str x14, [x23, #24]
    str xzr, [x23, #16]    // mov qword [r14 + RESP_BODY_LEN], 0
    str xzr, [x23, #1296]    // mov qword [r14 + RESP_RAW_WIRE_LEN], 0

// Assign odd stream ID
    ldr x19, [x20, #-48]    // mov rbx, [rbp - FM_H2]
    ldr w24, [x19, #8]    // mov r15d, [rbx + H2CONN_NEXT_STREAM]
    add w8, w24, #2
    str w8, [x19, #8]    // mov [rbx + H2CONN_NEXT_STREAM], eax
    str w24, [x22, #40]    // mov [r13 + H2REQ_STREAM_ID], r15d
    str wzr, [x22, #44]    // mov dword [r13 + H2REQ_DONE], 0

// Build HPACK header block starting at scratch + 9
    ldr x19, [x20, #-88]    // mov rbx, [rbp - FM_SCRATCH]
    add x0, x19, #9

// 1. :method (0x82 GET / 0x83 POST)
    mov w14, #130
    bfi x8, x14, #0, #8
    ldr w14, [x22, #12]    // cmp dword [r13 + H2REQ_METHOD], HTTP_POST
    cmp w14, #1
    b.ne h2_fetch_multi.emit_method
    mov w14, #131
    bfi x8, x14, #0, #8
h2_fetch_multi.emit_method:
    strb w8, [x0]
    add x0, x0, #1

// 2. :scheme https (0x87)
    mov w14, #135
    strb w14, [x0]
    add x0, x0, #1

// 3. :path (0x84 if "/" or empty, else literal idx 4 = 0x04 + str)
    ldr x1, [x22]    // mov rsi, [r13 + H2REQ_PATH_PTR]
    ldr w2, [x22, #8]    // mov edx, [r13 + H2REQ_PATH_LEN]
    cbz w2, h2_fetch_multi.path_root
    cmp w2, #1
    b.ne h2_fetch_multi.path_lit
    ldrb w14, [x1]
    cmp w14, #47
    b.eq h2_fetch_multi.path_root
h2_fetch_multi.path_lit:
    mov w14, #4
    strb w14, [x0]
    add x0, x0, #1
    call hpack_encode_str
    mov x0, x8
    b h2_fetch_multi.emit_auth
h2_fetch_multi.path_root:
    mov w14, #132
    strb w14, [x0]
    add x0, x0, #1

h2_fetch_multi.emit_auth:
// 4. :authority (literal idx 1 = 0x01 + host)
    mov w14, #1
    strb w14, [x0]
    add x0, x0, #1
    ldr x1, [x20, #-64]    // mov rsi, [rbp - FM_HOST_PTR]
    ldr x2, [x20, #-72]    // mov rdx, [rbp - FM_HOST_LEN]
    call hpack_encode_str
    mov x0, x8

// 5. Static headers (user-agent, accept, accept-encoding, accept-language)
    adrp x1, h2_static_req_hdrs
    add x1, x1, :lo12:h2_static_req_hdrs
    mov w2, #123
    call mem_copy
    add x0, x8, #123

// 6. If POST: content-type + content-length
    ldr w14, [x22, #12]    // cmp dword [r13 + H2REQ_METHOD], HTTP_POST
    cmp w14, #1
    b.ne h2_fetch_multi.hdrs_ready
    adrp x1, h2_post_ctype_hdr
    add x1, x1, :lo12:h2_post_ctype_hdr
    mov w2, #36
    call mem_copy
    add x0, x8, #36

// content-length (index 28 -> 0x0F, 0x0D)
    mov w14, #15
    strb w14, [x0]
    mov w14, #13
    strb w14, [x0, #1]
    add x0, x0, #2
    sub x28, x28, #8
    str x0, [x28, #-8]!
    ldr x0, [x22, #24]    // mov rdi, [r13 + H2REQ_BODY_LEN]
    sub x1, x20, #208    // lea rsi, [rbp - FM_NUM_STR]
    call u64_to_dec
    ldr x0, [x28], #8
    add x28, x28, #8
    sub x1, x20, #208    // lea rsi, [rbp - FM_NUM_STR]
    mov x2, x8
    call hpack_encode_str
    mov x0, x8

h2_fetch_multi.hdrs_ready:
// Write 9-byte HEADERS frame header at rbx
    add x3, x19, #9
    mov x8, x0
    sub x8, x8, x3    // payload_len
    strb w8, [x19, #2]
    lsr w8, w8, #8
    strb w8, [x19, #1]
    lsr w8, w8, #8
    strb w8, [x19]
    mov w14, #1    // type = HEADERS
    strb w14, [x19, #3]

// Flags: END_HEADERS (0x04) | END_STREAM (0x01 if GET or no POST body)
    mov w14, #5    // END_HEADERS | END_STREAM
    bfi x8, x14, #0, #8
    ldr w14, [x22, #12]    // cmp dword [r13 + H2REQ_METHOD], HTTP_POST
    cmp w14, #1
    b.ne h2_fetch_multi.set_hflags
    // cmp qword [r13 + H2REQ_BODY_LEN], 0
    ldr x14, [x22, #24]
    cbz x14, h2_fetch_multi.set_hflags
    // cmp qword [r13 + H2REQ_BODY_PTR], 0
    ldr x14, [x22, #16]
    cbz x14, h2_fetch_multi.set_hflags
    mov w14, #4    // END_HEADERS only (DATA follows)
    bfi x8, x14, #0, #8
h2_fetch_multi.set_hflags:
    strb w8, [x19, #4]

    mov w8, w24
    rev w8, w8
    str w8, [x19, #5]    // stream_id (BE)

// Send HEADERS frame
    mov x2, x0
    sub x2, x2, x19    // total frame bytes (9 + payload_len)
    ldr x0, [x20, #-56]    // mov rdi, [rbp - FM_TLS]
    mov x1, x19
    call h2_tls_write_all
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err

// Send POST body DATA frame(s) if any
    ldr w14, [x22, #12]    // cmp dword [r13 + H2REQ_METHOD], HTTP_POST
    cmp w14, #1
    b.ne h2_fetch_multi.next_send
    ldr x23, [x22, #24]    // mov r14, [r13 + H2REQ_BODY_LEN]
    cbz x23, h2_fetch_multi.next_send
    ldr x10, [x22, #16]    // mov r11, [r13 + H2REQ_BODY_PTR]
    cbz x10, h2_fetch_multi.next_send

h2_fetch_multi.post_data_lp:
    mov x3, x23
    ldr x2, [x20, #-48]    // mov rdx, [rbp - FM_H2]
    ldr w8, [x2, #20]    // mov eax, [rdx + H2CONN_MAX_FRAME]
    cmp x3, x8
    b.ls h2_fetch_multi.pd_sz_ok
    mov x3, x8
h2_fetch_multi.pd_sz_ok:
// Build 9-byte DATA header at FM_HDR9
    sub x2, x20, #152    // lea rdx, [rbp - FM_HDR9]
    mov w8, w3
    strb w8, [x2, #2]
    lsr w8, w8, #8
    strb w8, [x2, #1]
    lsr w8, w8, #8
    strb w8, [x2]
    strb wzr, [x2, #3]    // type = DATA
    bfi x8, xzr, #0, #8
    cmp x3, x23
    b.lo h2_fetch_multi.pd_flags
    mov w14, #1    // END_STREAM on last DATA chunk
    bfi x8, x14, #0, #8
h2_fetch_multi.pd_flags:
    strb w8, [x2, #4]
    mov w8, w24
    rev w8, w8
    str w8, [x2, #5]

    stp x3, x10, [x28, #-16]!
    ldr x0, [x20, #-56]    // mov rdi, [rbp - FM_TLS]
    sub x1, x20, #152    // lea rsi, [rbp - FM_HDR9]
    mov w2, #9
    call h2_tls_write_all
    ldp x3, x10, [x28], #16
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err

    stp x3, x10, [x28, #-16]!
    ldr x0, [x20, #-56]    // mov rdi, [rbp - FM_TLS]
    mov x1, x10
    mov x2, x3
    call h2_tls_write_all
    ldp x3, x10, [x28], #16
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err

    add x10, x10, x3
    subs x23, x23, x3
    b.ne h2_fetch_multi.post_data_lp

h2_fetch_multi.next_send:
    add w21, w21, #1
    b h2_fetch_multi.send_loop

// ============================================================================
// Phase B: Multiplexed Frame Receive Loop
// ============================================================================
h2_fetch_multi.recv_loop:
    ldr w14, [x20, #-100]    // cmp dword [rbp - FM_REMAINING], 0
    cmp w14, #0
    b.le h2_fetch_multi.done_all

// Read 9-byte frame header
    ldr x0, [x20, #-56]    // mov rdi, [rbp - FM_TLS]
    sub x1, x20, #152    // lea rsi, [rbp - FM_HDR9]
    mov w2, #9
    call h2_tls_read_exact
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err

    sub x2, x20, #152    // lea rdx, [rbp - FM_HDR9]
    ldrb w8, [x2]
    lsl w8, w8, #16
    ldrb w3, [x2, #1]
    lsl w3, w3, #8
    orr w8, w8, w3
    ldrb w3, [x2, #2]
    orr w8, w8, w3
    str w8, [x20, #-120]    // mov [rbp - FM_FLEN], eax  ; 24-bit payload length

    ldrb w3, [x2, #3]
    str w3, [x20, #-124]    // mov [rbp - FM_FTYPE], ecx
    ldrb w3, [x2, #4]
    str w3, [x20, #-128]    // mov [rbp - FM_FFLAGS], ecx

    ldr w3, [x2, #5]
    rev w3, w3
    and w3, w3, #0x7fffffff
    str w3, [x20, #-132]    // mov [rbp - FM_FSID], ecx

// Guard frame payload size <= 64 KB
    cmp w8, #65536    // cmp eax, H2_FRAME_BUF_CAP
    b.hi h2_fetch_multi.transport_err
    cbz w8, h2_fetch_multi.dispatch

// Read frame payload into scratch + H2_FRAME_BUF_OFF
    ldr x0, [x20, #-56]    // mov rdi, [rbp - FM_TLS]
    ldr x1, [x20, #-88]    // mov rsi, [rbp - FM_SCRATCH]
    mov w2, w8
    call h2_tls_read_exact
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err

h2_fetch_multi.dispatch:
    ldr w8, [x20, #-124]    // mov eax, [rbp - FM_FTYPE]
    cbz w8, h2_fetch_multi.on_data
    cmp w8, #1
    b.eq h2_fetch_multi.on_headers
    cmp w8, #9
    b.eq h2_fetch_multi.on_continuation
    cmp w8, #4
    b.eq h2_fetch_multi.on_settings
    cmp w8, #6
    b.eq h2_fetch_multi.on_ping
    cmp w8, #8
    b.eq h2_fetch_multi.on_win_update
    cmp w8, #3
    b.eq h2_fetch_multi.on_rst_stream
    cmp w8, #7
    b.eq h2_fetch_multi.on_goaway
    b h2_fetch_multi.recv_loop    // ignore PRIORITY, PUSH_PROMISE, unknown

// --- SETTINGS (0x04) ---
h2_fetch_multi.on_settings:
    ldr w14, [x20, #-128]    // test dword [rbp - FM_FFLAGS], 0x01
    tst w14, #0x1
    b.ne h2_fetch_multi.recv_loop    // already an ACK
// Parse 6-byte (id, val) pairs
    ldr x21, [x20, #-88]    // mov r12, [rbp - FM_SCRATCH]
    ldr w22, [x20, #-120]    // mov r13d, [rbp - FM_FLEN]
    mov w23, #0
h2_fetch_multi.set_lp:
    add w8, w23, #6
    cmp w8, w22
    b.hi h2_fetch_multi.send_set_ack
    ldrh w8, [x21, x23]
    rev16 w14, w8    // setting id
    bfi x8, x14, #0, #16
    add x16, x21, x23
    ldr w3, [x16, #2]
    rev w3, w3    // setting val
    ldr x19, [x20, #-48]    // mov rbx, [rbp - FM_H2]
    cmp w8, #4    // SETTINGS_INITIAL_WINDOW_SIZE
    b.ne h2_fetch_multi.chk_s5
    str w3, [x19, #12]    // mov [rbx + H2CONN_PEER_WIN], ecx
    b h2_fetch_multi.set_next
h2_fetch_multi.chk_s5:
    cmp w8, #5    // SETTINGS_MAX_FRAME_SIZE
    b.ne h2_fetch_multi.set_next
    cmp w3, #16384
    b.lo h2_fetch_multi.set_next
    cmp w3, #65536    // cmp ecx, H2_FRAME_BUF_CAP
    b.ls h2_fetch_multi.s5_ok
    mov w3, #0x10000    // mov ecx, H2_FRAME_BUF_CAP
h2_fetch_multi.s5_ok:
    str w3, [x19, #20]    // mov [rbx + H2CONN_MAX_FRAME], ecx
h2_fetch_multi.set_next:
    add w23, w23, #6
    b h2_fetch_multi.set_lp
h2_fetch_multi.send_set_ack:
    ldr x0, [x20, #-56]    // mov rdi, [rbp - FM_TLS]
    adrp x1, h2_settings_ack
    add x1, x1, :lo12:h2_settings_ack
    mov w2, #9
    call h2_tls_write_all
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err
    b h2_fetch_multi.recv_loop

// --- PING (0x06) ---
h2_fetch_multi.on_ping:
    ldr w14, [x20, #-128]    // test dword [rbp - FM_FFLAGS], 0x01
    tst w14, #0x1
    b.ne h2_fetch_multi.recv_loop
    ldr w14, [x20, #-120]    // cmp dword [rbp - FM_FLEN], 8
    cmp w14, #8
    b.ne h2_fetch_multi.recv_loop
    sub x0, x20, #176    // lea rdi, [rbp - FM_PING17]
    strb wzr, [x0]
    strb wzr, [x0, #1]
    mov w14, #8    // len = 8
    strb w14, [x0, #2]
    mov w14, #6    // type = PING
    strb w14, [x0, #3]
    mov w14, #1    // flags = ACK
    strb w14, [x0, #4]
    str wzr, [x0, #5]
    ldr x1, [x20, #-88]    // mov rsi, [rbp - FM_SCRATCH]
    ldr x8, [x1]
    str x8, [x0, #9]
    mov x1, x0
    ldr x0, [x20, #-56]    // mov rdi, [rbp - FM_TLS]
    mov w2, #17
    call h2_tls_write_all
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err
    b h2_fetch_multi.recv_loop

// --- WINDOW_UPDATE (0x08) ---
h2_fetch_multi.on_win_update:
    // cmp dword [rbp - FM_FSID], 0
    ldr w14, [x20, #-132]
    cbnz w14, h2_fetch_multi.recv_loop
    ldr w14, [x20, #-120]    // cmp dword [rbp - FM_FLEN], 4
    cmp w14, #4
    b.ne h2_fetch_multi.recv_loop
    ldr x1, [x20, #-88]    // mov rsi, [rbp - FM_SCRATCH]
    ldr w8, [x1]
    rev w8, w8
    and w8, w8, #0x7fffffff
    ldr x19, [x20, #-48]    // mov rbx, [rbp - FM_H2]
    ldr w14, [x19, #12]    // add [rbx + H2CONN_PEER_WIN], eax
    add w14, w14, w8
    str w14, [x19, #12]
    b h2_fetch_multi.recv_loop

// --- RST_STREAM (0x03) ---
h2_fetch_multi.on_rst_stream:
    ldr x0, [x20, #-80]    // mov rdi, [rbp - FM_REQS]
    ldr w1, [x20, #-96]    // mov esi, [rbp - FM_COUNT]
    ldr w2, [x20, #-132]    // mov edx, [rbp - FM_FSID]
    call h2_find_stream
    cmp x8, #0
    b.mi h2_fetch_multi.recv_loop
    mov x13, #48    // imul rcx, rax, H2REQ_SIZE
    mul x3, x8, x13
    ldr x15, [x20, #-80]    // add rcx, [rbp - FM_REQS]
    add x3, x3, x15
    mov w14, #1    // mov dword [rcx + H2REQ_DONE], 1
    str w14, [x3, #44]
    ldr w14, [x20, #-100]    // dec dword [rbp - FM_REMAINING]
    sub w14, w14, #1
    str w14, [x20, #-100]
    b h2_fetch_multi.recv_loop

// --- GOAWAY (0x07) ---
h2_fetch_multi.on_goaway:
    ldr x19, [x20, #-48]    // mov rbx, [rbp - FM_H2]
    str wzr, [x19, #24]    // mov dword [rbx + H2CONN_ACTIVE], 0
// Mark unfinished streams done and exit loop
    mov w3, #0
h2_fetch_multi.ga_lp:
    ldr w15, [x20, #-96]    // cmp ecx, [rbp - FM_COUNT]
    cmp w3, w15
    b.hs h2_fetch_multi.done_all
    mov x13, #48    // imul rdx, rcx, H2REQ_SIZE
    mul x2, x3, x13
    ldr x15, [x20, #-80]    // add rdx, [rbp - FM_REQS]
    add x2, x2, x15
    mov w14, #1    // mov dword [rdx + H2REQ_DONE], 1
    str w14, [x2, #44]
    add w3, w3, #1
    b h2_fetch_multi.ga_lp

// --- HEADERS (0x01) ---
h2_fetch_multi.on_headers:
    ldr x21, [x20, #-88]    // mov r12, [rbp - FM_SCRATCH]  ; p = frame_buf
    ldr w22, [x20, #-120]    // mov r13d, [rbp - FM_FLEN]  ; plen = flen
    ldr w23, [x20, #-128]    // mov r14d, [rbp - FM_FFLAGS]
    mov w24, #0    // pad_len = 0

// Strip PADDED (0x08)
    tst w23, #0x8
    b.eq h2_fetch_multi.h_chk_prio
    cmp w22, #1
    b.lo h2_fetch_multi.recv_loop
    ldrb w24, [x21]
    add x21, x21, #1
    sub w22, w22, #1
h2_fetch_multi.h_chk_prio:
// Strip PRIORITY (0x20)
    tst w23, #0x20
    b.eq h2_fetch_multi.h_chk_pad
    cmp w22, #5
    b.lo h2_fetch_multi.recv_loop
    add x21, x21, #5
    sub w22, w22, #5
h2_fetch_multi.h_chk_pad:
    cmp w24, w22
    b.hi h2_fetch_multi.recv_loop
    sub w22, w22, w24    // r12..r12+r13 = HPACK block fragment

// Check END_HEADERS (0x04)
    tst w23, #0x4
    b.ne h2_fetch_multi.decode_hdr_now

// Buffer fragment for upcoming CONTINUATION frame(s)
    ldr w8, [x20, #-132]    // mov eax, [rbp - FM_FSID]
    str w8, [x20, #-108]    // mov [rbp - FM_CONT_SID], eax
    mov w8, w23
    and w8, w8, #0x1
    str w8, [x20, #-112]    // mov [rbp - FM_CONT_END], eax
    cmp w22, #32768    // cmp r13d, H2_HDR_BLK_CAP
    b.ls h2_fetch_multi.h_cp_ok
    mov w22, #32768    // mov r13d, H2_HDR_BLK_CAP
h2_fetch_multi.h_cp_ok:
    str w22, [x20, #-116]    // mov [rbp - FM_CONT_LEN], r13d
    ldr x0, [x20, #-88]    // mov rdi, [rbp - FM_SCRATCH]
    add x0, x0, #65536    // add rdi, H2_HDR_BLK_OFF
    mov x1, x21
    mov w2, w22
    call mem_copy
    b h2_fetch_multi.recv_loop

h2_fetch_multi.decode_hdr_now:
// Find matching stream (may be -1; still decode HPACK to keep dynamic table synced!)
    ldr x0, [x20, #-80]    // mov rdi, [rbp - FM_REQS]
    ldr w1, [x20, #-96]    // mov esi, [rbp - FM_COUNT]
    ldr w2, [x20, #-132]    // mov edx, [rbp - FM_FSID]
    call h2_find_stream
    mov x19, x8    // stream idx or -1
    mov w4, #0    // resp = NULL
    mov w5, #0    // st = NULL
    cmp x19, #0
    b.mi h2_fetch_multi.h_do_dec
    mov x13, #48    // imul rcx, rbx, H2REQ_SIZE
    mul x3, x19, x13
    ldr x15, [x20, #-80]    // add rcx, [rbp - FM_REQS]
    add x3, x3, x15
    ldr x4, [x3, #32]    // mov r8, [rcx + H2REQ_RESP_PTR]
    lsl x5, x19, #4    // imul r9, rbx, ST_SIZE
    add x5, x20, x5    // lea r9, [rbp - FM_STREAMS + r9]
    sub x5, x5, #720
    mov w14, #1    // mov dword [r9 + ST_GOT_HDRS], 1
    str w14, [x5, #8]
h2_fetch_multi.h_do_dec:
    ldr x0, [x20, #-48]    // mov rdi, [rbp - FM_H2]
    mov x1, x21
    mov w2, w22
    ldr x3, [x20, #-88]    // mov rcx, [rbp - FM_SCRATCH]
    call hpack_decode_block
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err

// If END_STREAM (0x01) set on valid stream, finalize it
    cmp x19, #0
    b.mi h2_fetch_multi.recv_loop
    ldr w14, [x20, #-128]    // test dword [rbp - FM_FFLAGS], 0x01
    tst w14, #0x1
    b.eq h2_fetch_multi.recv_loop
    ldr x0, [x20, #-48]    // mov rdi, [rbp - FM_H2]
    mov x13, #48    // imul rsi, rbx, H2REQ_SIZE
    mul x1, x19, x13
    ldr x15, [x20, #-80]    // add rsi, [rbp - FM_REQS]
    add x1, x1, x15
    lsl x2, x19, #4    // imul rdx, rbx, ST_SIZE
    add x2, x20, x2    // lea rdx, [rbp - FM_STREAMS + rdx]
    sub x2, x2, #720
    call h2_finalize_stream
    ldr w14, [x20, #-100]    // dec dword [rbp - FM_REMAINING]
    sub w14, w14, #1
    str w14, [x20, #-100]
    b h2_fetch_multi.recv_loop

// --- CONTINUATION (0x09) ---
h2_fetch_multi.on_continuation:
    ldr w22, [x20, #-120]    // mov r13d, [rbp - FM_FLEN]
    ldr w3, [x20, #-116]    // mov ecx, [rbp - FM_CONT_LEN]
    mov w8, #32768    // mov eax, H2_HDR_BLK_CAP
    sub w8, w8, w3
    cmp w22, w8
    b.ls h2_fetch_multi.c_cp_ok
    mov w22, w8
h2_fetch_multi.c_cp_ok:
    ldr x0, [x20, #-88]    // mov rdi, [rbp - FM_SCRATCH]
    add x0, x0, #65536    // add rdi, H2_HDR_BLK_OFF
    add x0, x0, x3
    ldr x1, [x20, #-88]    // mov rsi, [rbp - FM_SCRATCH]
    mov w2, w22
    call mem_copy
    ldr w14, [x20, #-116]    // add [rbp - FM_CONT_LEN], r13d
    add w14, w14, w22
    str w14, [x20, #-116]

    ldr w14, [x20, #-128]    // test dword [rbp - FM_FFLAGS], 0x04
    tst w14, #0x4
    b.eq h2_fetch_multi.recv_loop    // more CONTINUATION frames follow

// Complete header block in H2_HDR_BLK_OFF[0..FM_CONT_LEN)
    ldr x0, [x20, #-80]    // mov rdi, [rbp - FM_REQS]
    ldr w1, [x20, #-96]    // mov esi, [rbp - FM_COUNT]
    ldr w2, [x20, #-108]    // mov edx, [rbp - FM_CONT_SID]
    call h2_find_stream
    mov x19, x8
    mov w4, #0
    mov w5, #0
    cmp x19, #0
    b.mi h2_fetch_multi.c_do_dec
    mov x13, #48    // imul rcx, rbx, H2REQ_SIZE
    mul x3, x19, x13
    ldr x15, [x20, #-80]    // add rcx, [rbp - FM_REQS]
    add x3, x3, x15
    ldr x4, [x3, #32]    // mov r8, [rcx + H2REQ_RESP_PTR]
    lsl x5, x19, #4    // imul r9, rbx, ST_SIZE
    add x5, x20, x5    // lea r9, [rbp - FM_STREAMS + r9]
    sub x5, x5, #720
    mov w14, #1    // mov dword [r9 + ST_GOT_HDRS], 1
    str w14, [x5, #8]
h2_fetch_multi.c_do_dec:
    ldr x0, [x20, #-48]    // mov rdi, [rbp - FM_H2]
    ldr x1, [x20, #-88]    // mov rsi, [rbp - FM_SCRATCH]
    add x1, x1, #65536    // add rsi, H2_HDR_BLK_OFF
    ldr w2, [x20, #-116]    // mov edx, [rbp - FM_CONT_LEN]
    ldr x3, [x20, #-88]    // mov rcx, [rbp - FM_SCRATCH]
    call hpack_decode_block
    str wzr, [x20, #-108]    // mov dword [rbp - FM_CONT_SID], 0
    str wzr, [x20, #-116]    // mov dword [rbp - FM_CONT_LEN], 0
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err

    cmp x19, #0
    b.mi h2_fetch_multi.recv_loop
    // cmp dword [rbp - FM_CONT_END], 0
    ldr w14, [x20, #-112]
    cbz w14, h2_fetch_multi.recv_loop
    ldr x0, [x20, #-48]    // mov rdi, [rbp - FM_H2]
    mov x13, #48    // imul rsi, rbx, H2REQ_SIZE
    mul x1, x19, x13
    ldr x15, [x20, #-80]    // add rsi, [rbp - FM_REQS]
    add x1, x1, x15
    lsl x2, x19, #4    // imul rdx, rbx, ST_SIZE
    add x2, x20, x2    // lea rdx, [rbp - FM_STREAMS + rdx]
    sub x2, x2, #720
    call h2_finalize_stream
    ldr w14, [x20, #-100]    // dec dword [rbp - FM_REMAINING]
    sub w14, w14, #1
    str w14, [x20, #-100]
    b h2_fetch_multi.recv_loop

// --- DATA (0x00) ---
h2_fetch_multi.on_data:
    ldr x21, [x20, #-88]    // mov r12, [rbp - FM_SCRATCH]  ; p
    ldr w22, [x20, #-120]    // mov r13d, [rbp - FM_FLEN]  ; dlen
    ldr w23, [x20, #-128]    // mov r14d, [rbp - FM_FFLAGS]
    mov w24, w22    // full wire frame payload len for flow control

// Connection-level flow control window replenishment
    ldr w14, [x20, #-104]    // add [rbp - FM_CONN_UNACKED], r15d
    add w14, w14, w24
    str w14, [x20, #-104]
    ldr w14, [x20, #-104]    // cmp dword [rbp - FM_CONN_UNACKED], 32768
    cmp w14, #32768
    b.lo h2_fetch_multi.d_strip_pad
    ldr x0, [x20, #-56]    // mov rdi, [rbp - FM_TLS]
    mov w1, #0    // stream 0
    ldr w2, [x20, #-104]    // mov edx, [rbp - FM_CONN_UNACKED]
    str wzr, [x20, #-104]    // mov dword [rbp - FM_CONN_UNACKED], 0
    call h2_send_win_update
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err

h2_fetch_multi.d_strip_pad:
    tst w23, #0x8
    b.eq h2_fetch_multi.d_find_st
    cmp w22, #1
    b.lo h2_fetch_multi.recv_loop
    ldrb w8, [x21]    // pad_len
    add x21, x21, #1
    sub w22, w22, #1
    cmp w8, w22
    b.hi h2_fetch_multi.recv_loop
    sub w22, w22, w8    // unpadded data len

h2_fetch_multi.d_find_st:
    ldr x0, [x20, #-80]    // mov rdi, [rbp - FM_REQS]
    ldr w1, [x20, #-96]    // mov esi, [rbp - FM_COUNT]
    ldr w2, [x20, #-132]    // mov edx, [rbp - FM_FSID]
    call h2_find_stream
    cmp x8, #0
    b.mi h2_fetch_multi.recv_loop
    mov x19, x8    // stream index

    mov x13, #48    // imul rcx, rbx, H2REQ_SIZE
    mul x3, x19, x13
    ldr x15, [x20, #-80]    // add rcx, [rbp - FM_REQS]  ; rcx = req
    add x3, x3, x15
    ldr x4, [x3, #32]    // mov r8, [rcx + H2REQ_RESP_PTR]  ; r8 = resp

    cbz w22, h2_fetch_multi.d_chk_end

// Grow body buffer if needed (up to 4 MB)
    ldr x5, [x4, #16]    // mov r9, [r8 + RESP_BODY_LEN]
    add x9, x5, x22
    add x9, x9, #1
    ldr x10, [x4, #24]    // mov r11, [r8 + RESP_BODY_CAP]
    cmp x9, x10
    b.ls h2_fetch_multi.d_copy
// Double capacity until >= r10 or H2_BODY_MAX_CAP
h2_fetch_multi.d_grow_calc:
    cmp x10, #4194304    // cmp r11, H2_BODY_MAX_CAP
    b.hs h2_fetch_multi.d_clamp
    lsl x10, x10, #1
    cmp x10, #4194304    // cmp r11, H2_BODY_MAX_CAP
    b.ls h2_fetch_multi.d_grow_chk
    mov w10, #0x400000    // mov r11, H2_BODY_MAX_CAP
h2_fetch_multi.d_grow_chk:
    cmp x10, x9
    b.lo h2_fetch_multi.d_grow_calc

    sub x28, x28, #8
    stp x5, x4, [x28, #-16]!
    str x10, [x28, #-8]!
    mov x0, x10
    call mem_alloc_pages
    ldp x10, x5, [x28], #16
    ldr x4, [x28], #8
    add x28, x28, #8
    cbz x8, h2_fetch_multi.d_clamp
    stp x4, x8, [x28, #-16]!
    stp x10, x5, [x28, #-16]!
    mov x0, x8
    ldr x1, [x4, #8]    // mov rsi, [r8 + RESP_BODY_PTR]
    mov x2, x5
    call mem_copy
    ldr x4, [x28, #16]
    ldr x0, [x4, #8]    // mov rdi, [r8 + RESP_BODY_PTR]
    ldr x1, [x4, #24]    // mov rsi, [r8 + RESP_BODY_CAP]
    call mem_free_pages
    ldp x10, x5, [x28], #16
    ldp x4, x8, [x28], #16
    str x8, [x4, #8]    // mov [r8 + RESP_BODY_PTR], rax
    str x10, [x4, #24]    // mov [r8 + RESP_BODY_CAP], r11
    b h2_fetch_multi.d_copy

h2_fetch_multi.d_clamp:
// Clamp append to remaining cap - 1
    ldr x8, [x4, #24]    // mov rax, [r8 + RESP_BODY_CAP]
    sub x8, x8, x5
    subs x8, x8, #1
    b.le h2_fetch_multi.d_flow
    cmp x22, x8
    csel x22, x8, x22, hi

h2_fetch_multi.d_copy:
    ldr x0, [x4, #8]    // mov rdi, [r8 + RESP_BODY_PTR]
    ldr x15, [x4, #16]    // add rdi, [r8 + RESP_BODY_LEN]
    add x0, x0, x15
    mov x1, x21
    mov w2, w22
    mov x21, x4
    call mem_copy
    ldr x14, [x21, #16]    // add [r12 + RESP_BODY_LEN], r13
    add x14, x14, x22
    str x14, [x21, #16]
    ldr x14, [x21, #1296]    // add [r12 + RESP_RAW_WIRE_LEN], r13
    add x14, x14, x22
    str x14, [x21, #1296]

h2_fetch_multi.d_flow:
// Per-stream WINDOW_UPDATE if not END_STREAM and >= 32 KB un-acked
    tst w23, #0x1
    b.ne h2_fetch_multi.d_chk_end
    lsl x3, x19, #4    // imul rcx, rbx, ST_SIZE
    add x5, x20, x3    // lea r9, [rbp - FM_STREAMS + rcx]
    sub x5, x5, #720
    ldr w14, [x5, #4]    // add [r9 + ST_RX_UNACKED], r15d
    add w14, w14, w24
    str w14, [x5, #4]
    ldr w14, [x5, #4]    // cmp dword [r9 + ST_RX_UNACKED], 32768
    cmp w14, #32768
    b.lo h2_fetch_multi.d_chk_end
    ldr x0, [x20, #-56]    // mov rdi, [rbp - FM_TLS]
    ldr w1, [x20, #-132]    // mov esi, [rbp - FM_FSID]
    ldr w2, [x5, #4]    // mov edx, [r9 + ST_RX_UNACKED]
    str wzr, [x5, #4]    // mov dword [r9 + ST_RX_UNACKED], 0
    call h2_send_win_update
    cmp x8, #0
    b.mi h2_fetch_multi.transport_err

h2_fetch_multi.d_chk_end:
    tst w23, #0x1
    b.eq h2_fetch_multi.recv_loop
    ldr x0, [x20, #-48]    // mov rdi, [rbp - FM_H2]
    mov x13, #48    // imul rsi, rbx, H2REQ_SIZE
    mul x1, x19, x13
    ldr x15, [x20, #-80]    // add rsi, [rbp - FM_REQS]
    add x1, x1, x15
    lsl x2, x19, #4    // imul rdx, rbx, ST_SIZE
    add x2, x20, x2    // lea rdx, [rbp - FM_STREAMS + rdx]
    sub x2, x2, #720
    call h2_finalize_stream
    ldr w14, [x20, #-100]    // dec dword [rbp - FM_REMAINING]
    sub w14, w14, #1
    str w14, [x20, #-100]
    b h2_fetch_multi.recv_loop

// ============================================================================
// Cleanup & Return
// ============================================================================
h2_fetch_multi.transport_err:
    ldr x19, [x20, #-48]    // mov rbx, [rbp - FM_H2]
    str wzr, [x19, #24]    // mov dword [rbx + H2CONN_ACTIVE], 0

h2_fetch_multi.done_all:
// Count completed valid streams; free buffers of any unfinished/failed streams
    mov w21, #0    // i = 0
    mov w22, #0    // ok_count = 0
h2_fetch_multi.chk_res_lp:
    ldr w15, [x20, #-96]    // cmp r12d, [rbp - FM_COUNT]
    cmp w21, w15
    b.hs h2_fetch_multi.free_scratch
    mov x13, #48    // imul r14, r12, H2REQ_SIZE
    mul x23, x21, x13
    ldr x15, [x20, #-80]    // add r14, [rbp - FM_REQS]
    add x23, x23, x15
    ldr x24, [x23, #32]    // mov r15, [r14 + H2REQ_RESP_PTR]
    ldr w14, [x23, #44]    // cmp dword [r14 + H2REQ_DONE], 1
    cmp w14, #1
    b.ne h2_fetch_multi.free_one
    // cmp dword [r15 + RESP_STATUS], 0
    ldr w14, [x24]
    cbz w14, h2_fetch_multi.free_one
    add w22, w22, #1
    b h2_fetch_multi.chk_res_next
h2_fetch_multi.free_one:
    ldr x0, [x24, #8]    // mov rdi, [r15 + RESP_BODY_PTR]
    ldr x1, [x24, #24]    // mov rsi, [r15 + RESP_BODY_CAP]
    cbz x0, h2_fetch_multi.chk_res_next
    call mem_free_pages
    str xzr, [x24, #8]    // mov qword [r15 + RESP_BODY_PTR], 0
    str xzr, [x24, #16]    // mov qword [r15 + RESP_BODY_LEN], 0
    str xzr, [x24, #24]    // mov qword [r15 + RESP_BODY_CAP], 0
h2_fetch_multi.chk_res_next:
    add w21, w21, #1
    b h2_fetch_multi.chk_res_lp

h2_fetch_multi.free_scratch:
    ldr x0, [x20, #-88]    // mov rdi, [rbp - FM_SCRATCH]
    cbz x0, h2_fetch_multi.ret_chk
    mov w1, #0x20000    // mov esi, H2_SCRATCH_SIZE
    call mem_free_pages

h2_fetch_multi.ret_chk:
    cbz w22, h2_fetch_multi.fail
    mov w8, #0
    b h2_fetch_multi.ret
h2_fetch_multi.fail:
    mov x8, #-1
h2_fetch_multi.ret:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// h2_fetch_one(rdi=h2_ptr, rsi=host_ptr, rdx=host_len, rcx=path_ptr, r8=path_len,
//              r9=out_resp_ptr) -> rax (0 ok, -1 err)
// Convenience wrapper around h2_fetch_multi for a single GET request.
// ----------------------------------------------------------------------------
h2_fetch_one:
    sub x28, x28, #56    // H2REQ_SIZE (48) + 8 align
    str x3, [x28]    // mov [rsp + H2REQ_PATH_PTR], rcx
    str w4, [x28, #8]    // mov [rsp + H2REQ_PATH_LEN], r8d
    str wzr, [x28, #12]    // mov dword [rsp + H2REQ_METHOD], HTTP_GET
    str xzr, [x28, #16]    // mov qword [rsp + H2REQ_BODY_PTR], 0
    str xzr, [x28, #24]    // mov qword [rsp + H2REQ_BODY_LEN], 0
    str x5, [x28, #32]    // mov [rsp + H2REQ_RESP_PTR], r9
    str wzr, [x28, #40]    // mov dword [rsp + H2REQ_STREAM_ID], 0
    str wzr, [x28, #44]    // mov dword [rsp + H2REQ_DONE], 0
    mov x3, x28
    mov w4, #1
    call h2_fetch_multi
    add x28, x28, #56
    return

