// Translated from src/render/pdf_view.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/pdf_view.asm - Pure x86-64 NASM Native Built-In PDF Viewer (v0.8.0)
// Opens PDF 1.4-1.7 documents directly inside a browser tab with zero pdf.js/Poppler.
// Features:
//   - Classic xref tables, PDF 1.5+ compressed /XRef streams (FlateDecode + PNG
//     predictors), /ObjStm object streams, and linear N G obj fallback scan
//   - Recursive /Pages -> /Kids page tree (up to 256 pages) with /MediaBox, /CropBox,
//     and /Resources inheritance
//   - Full graphics state stack (q/Q, 2D affine CTM cm, RGB/Gray/CMYK colors)
//   - Vector path builder & software rasterizer (m/l/c/v/y/h/re, cubic Bezier
//     flattening, nonzero & even-odd scanline fill, stroked paths, clipping W/W*)
//   - Text engine (BT/ET, Tf bold/mono/italic detection, Td/TD/T*/Tm/TL, Tj/'/"/TJ,
//     literal escapes & octal & hex strings via fb_draw_text_styled)
//   - Embedded Image XObjects (Do): DCTDecode JPEG, FlateDecode & raw RGB/Gray/CMYK,
//     plus Form XObjects
//   - Dark PDF viewer toolbar (36px) with Prev/Next navigation and 50%-200% zoom

// ============================================================================
// Constants & Limits
// ============================================================================

// XrefEntry (16 bytes)

// PageEntry (64 bytes, shift by 6)

// Graphics State Stack Entry (96 bytes)

// Operand Stack Entry (24 bytes)

// Scratch Buffer Offsets (512 KB total)

// ============================================================================
// Read-Only Data
// ============================================================================
.section .rodata, "a", %progbits
.balign 8
.balign 8
pv_d0:
    .xword 0x0
pv_d1:
    .xword 0x3ff0000000000000
pv_dneg1:
    .xword 0xbff0000000000000
pv_dhalf:
    .xword 0x3fe0000000000000
pv_d255:
    .xword 0x406fe00000000000
pv_d10:
    .xword 0x4024000000000000
pv_d100:
    .xword 0x4059000000000000
pv_d1000:
    .xword 0x408f400000000000
pv_d612:
    .xword 0x4083200000000000
pv_d792:
    .xword 0x4088c00000000000
pv_d12:
    .xword 0x4028000000000000
pv_d96_72:
    .xword 0x3ff5555555555555    // 96.0 / 72.0
pv_dinv12:
    .xword 0x3fb5555555555555    // 1.0 / 12.0
pv_d3:
    .xword 0x4008000000000000
pv_dascent:
    .xword 0x3fe999999999999a
pv_deps:
    .xword 0x3eb0c6f7a0b5ed8d
pv_dneg1000:
    .xword 0xc08f400000000000

s_pdf_sig:
    .ascii "%PDF-"
s_startxref:
    .ascii "startxref"
s_xref:
    .ascii "xref"
s_trailer:
    .ascii "trailer"
s_stream:
    .ascii "stream"
s_endstream:
    .ascii "endstream"
s_endobj:
    .ascii "endobj"
s_def_title:
    .ascii "Document.pdf"
    .byte 0

// PDF Dictionary Keys
k_Root:
    .ascii "Root"
    .byte 0
k_Prev:
    .ascii "Prev"
    .byte 0
k_Size:
    .ascii "Size"
    .byte 0
k_Type:
    .ascii "Type"
    .byte 0
k_Subtype:
    .ascii "Subtype"
    .byte 0
k_Pages:
    .ascii "Pages"
    .byte 0
k_Page:
    .ascii "Page"
    .byte 0
k_Kids:
    .ascii "Kids"
    .byte 0
k_MediaBox:
    .ascii "MediaBox"
    .byte 0
k_CropBox:
    .ascii "CropBox"
    .byte 0
k_Resources:
    .ascii "Resources"
    .byte 0
k_Contents:
    .ascii "Contents"
    .byte 0
k_Length:
    .ascii "Length"
    .byte 0
k_Filter:
    .ascii "Filter"
    .byte 0
k_DecodeParms:
    .ascii "DecodeParms"
    .byte 0
k_Predictor:
    .ascii "Predictor"
    .byte 0
k_Columns:
    .ascii "Columns"
    .byte 0
k_Colors:
    .ascii "Colors"
    .byte 0
k_BPC:
    .ascii "BitsPerComponent"
    .byte 0
k_W:
    .byte 0x57, 0
k_Index:
    .ascii "Index"
    .byte 0
k_XRef:
    .ascii "XRef"
    .byte 0
k_XRefStm:
    .ascii "XRefStm"
    .byte 0
k_First:
    .ascii "First"
    .byte 0
k_N:
    .byte 0x4e, 0
k_Font:
    .ascii "Font"
    .byte 0
k_BaseFont:
    .ascii "BaseFont"
    .byte 0
k_XObject:
    .ascii "XObject"
    .byte 0
k_Image:
    .ascii "Image"
    .byte 0
k_Form:
    .ascii "Form"
    .byte 0
k_Width:
    .ascii "Width"
    .byte 0
k_Height:
    .ascii "Height"
    .byte 0
k_ColorSpace:
    .ascii "ColorSpace"
    .byte 0
k_Matrix:
    .ascii "Matrix"
    .byte 0
k_Catalog:
    .ascii "Catalog"
    .byte 0

// Filter / ColorSpace / Style substrings
k_FlateDecode:
    .ascii "FlateDecode"
    .byte 0
k_Fl:
    .ascii "Fl"
    .byte 0
k_DCTDecode:
    .ascii "DCTDecode"
    .byte 0
k_DCT:
    .ascii "DCT"
    .byte 0
k_DeviceGray:
    .ascii "DeviceGray"
    .byte 0
k_DeviceCMYK:
    .ascii "DeviceCMYK"
    .byte 0
k_G_short:
    .byte 0x47, 0
k_CMYK_short:
    .ascii "CMYK"
    .byte 0
k_Bold:
    .ascii "bold"
    .byte 0
k_Black:
    .ascii "black"
    .byte 0
k_Heavy:
    .ascii "heavy"
    .byte 0
k_Courier:
    .ascii "courier"
    .byte 0
k_Mono:
    .ascii "mono"
    .byte 0
k_Italic:
    .ascii "italic"
    .byte 0
k_Oblique:
    .ascii "oblique"
    .byte 0

// Toolbar UI strings
s_tb_pdf:
    .ascii "PDF"
    .byte 0
s_tb_prev:
    .ascii "< Prev"
    .byte 0
s_tb_next:
    .ascii "Next >"
    .byte 0
s_tb_page:
    .ascii "Page "
    .byte 0
s_tb_slash:
    .ascii " / "
    .byte 0
s_tb_minus:
    .byte 0x2d, 0
s_tb_plus:
    .byte 0x2b, 0

// ============================================================================
// BSS (Zero-Initialized State, 0 Bytes on Disk)
// ============================================================================
.section .bss, "aw", %nobits
.balign 8
.balign 8
g_pv_active:
    .skip 4
g_pv_cur_page:
    .skip 4
g_pv_page_count:
    .skip 4
g_pv_zoom_pct:
    .skip 4
g_pv_drawn_ops:
    .skip 4
g_pv_drawn_imgs:
    .skip 4
g_pv_title_len:
    .skip 4
g_pv_pad0:
    .skip 4

g_pv_pdf_ptr:
    .skip 8
g_pv_pdf_len:
    .skip 8
g_pv_pdf_cap:
    .skip 8
g_pv_xref_ptr:
    .skip 8
g_pv_xref_cap:
    .skip 8
g_pv_scratch:
    .skip 8
g_pv_scratch_cap:
    .skip 8

// Cached decompressed ObjStm (for PDF 1.5+ Type 2 compressed objects)
g_pv_ostm_num:
    .skip 4
g_pv_ostm_first:
    .skip 4
g_pv_ostm_n:
    .skip 4
g_pv_ostm_pad:
    .skip 4
g_pv_ostm_ptr:
    .skip 8
g_pv_ostm_len:
    .skip 8
g_pv_ostm_cap:
    .skip 8

// Active Render Context (valid during pdf_view_render_page)
g_pv_fb:
    .skip 8
g_pv_res_ptr:
    .skip 8    // current page /Resources dict ptr
g_pv_res_end:
    .skip 8    // current page /Resources dict end
g_pv_vp_x0:
    .skip 4
g_pv_vp_y0:
    .skip 4
g_pv_vp_x1:
    .skip 4
g_pv_vp_y1:
    .skip 4
g_pv_gdepth:
    .skip 4    // current graphics state index (0..15)
g_pv_seg_cnt:
    .skip 4    // current path segment count
g_pv_has_cur:
    .skip 4    // 1 if path current point valid
g_pv_pending_clip:
    .skip 4    // 1 if W/W* pending
g_pv_in_text:
    .skip 4    // 1 if inside BT..ET
g_pv_form_depth:
    .skip 4    // Form XObject recursion guard

.balign 8
g_pv_cur_x:
    .skip 8    // f64 path current point (user space)
g_pv_cur_y:
    .skip 8
g_pv_sub_x:
    .skip 8    // f64 subpath start (user space)
g_pv_sub_y:
    .skip 8
g_pv_tm:
    .skip 48    // Text Matrix [a b c d e f]
g_pv_tlm:
    .skip 48    // Text Line Matrix [a b c d e f]
g_pv_tl:
    .skip 8    // Text Leading (f64)

g_pv_title:
    .skip 128
.balign 8
g_pv_pages:
    .skip 16384    // 16 KB

// ============================================================================
// Code Section
// ============================================================================
.section .text, "ax", %progbits
.balign 16

.global pdf_view_is_pdf
.global pdf_view_load
.global pdf_view_paint_toolbar
.global pdf_view_render_page
.global pdf_view_handle_click
.global pdf_view_handle_key
.global pdf_view_get_info
.global pdf_view_close

// ============================================================================
// Section 1: Low-Level PDF Lexer & Parser Primitives
// ============================================================================

// _pv_is_ws(dil=byte) -> eax (1 if PDF whitespace else 0)
_pv_is_ws:
    and w14, w0, #0xff
    cmp w14, #32
    b.eq _pv_is_ws.y
    and w14, w0, #0xff
    cmp w14, #10
    b.eq _pv_is_ws.y
    and w14, w0, #0xff
    cmp w14, #13
    b.eq _pv_is_ws.y
    and w14, w0, #0xff
    cmp w14, #9
    b.eq _pv_is_ws.y
    and w14, w0, #0xff
    cmp w14, #12
    b.eq _pv_is_ws.y
    and w14, w0, #0xff
    cbz w14, _pv_is_ws.y
    mov w8, #0
    return
_pv_is_ws.y:
    mov w8, #1
    return

// _pv_is_delim(dil=byte) -> eax (1 if PDF delimiter or whitespace else 0)
_pv_is_delim:
    call _pv_is_ws
    cbnz w8, _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #40
    b.eq _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #41
    b.eq _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #60
    b.eq _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #62
    b.eq _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #91
    b.eq _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #93
    b.eq _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #123
    b.eq _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #125
    b.eq _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #47
    b.eq _pv_is_delim.y
    and w14, w0, #0xff
    cmp w14, #37
    b.eq _pv_is_delim.y
    mov w8, #0
    return
_pv_is_delim.y:
    mov w8, #1
    return

// _pv_skip_ws(rdi=ptr, rsi=end) -> rax=new_ptr
// Skips PDF whitespace and %...EOL comments.
_pv_skip_ws:
    mov x8, x0
_pv_skip_ws.lp:
    cmp x8, x1
    b.hs _pv_skip_ws.done
    ldrb w2, [x8]
    and w14, w2, #0xff
    cmp w14, #32
    b.eq _pv_skip_ws.adv
    and w14, w2, #0xff
    cmp w14, #10
    b.eq _pv_skip_ws.adv
    and w14, w2, #0xff
    cmp w14, #13
    b.eq _pv_skip_ws.adv
    and w14, w2, #0xff
    cmp w14, #9
    b.eq _pv_skip_ws.adv
    and w14, w2, #0xff
    cmp w14, #12
    b.eq _pv_skip_ws.adv
    and w14, w2, #0xff
    cbz w14, _pv_skip_ws.adv
    and w14, w2, #0xff
    cmp w14, #37
    b.ne _pv_skip_ws.done
// Skip comment until CR or LF
_pv_skip_ws.cmt:
    add x8, x8, #1
    cmp x8, x1
    b.hs _pv_skip_ws.done
    ldrb w2, [x8]
    and w14, w2, #0xff
    cmp w14, #10
    b.eq _pv_skip_ws.adv
    and w14, w2, #0xff
    cmp w14, #13
    b.eq _pv_skip_ws.adv
    b _pv_skip_ws.cmt
_pv_skip_ws.adv:
    add x8, x8, #1
    b _pv_skip_ws.lp
_pv_skip_ws.done:
    return

// _pv_parse_int(rdi=ptr, rsi=end, rdx=out_end_ptr) -> rax=i64, ecx=1 ok / 0 fail
_pv_parse_int:
    stp x21, x19, [x28, #-16]!
    mov x21, x2    // out_end_ptr
    call _pv_skip_ws
    mov x19, x8
    mov w8, #0
    mov w3, #0
    mov w4, #0    // neg
    cmp x19, x1
    b.hs _pv_parse_int.fail
    ldrb w2, [x19]
    and w14, w2, #0xff
    cmp w14, #45
    b.ne _pv_parse_int.chk_plus
    mov w4, #1
    add x19, x19, #1
    b _pv_parse_int.digits
_pv_parse_int.chk_plus:
    and w14, w2, #0xff
    cmp w14, #43
    b.ne _pv_parse_int.digits
    add x19, x19, #1
_pv_parse_int.digits:
    cmp x19, x1
    b.hs _pv_parse_int.chk_ok
    ldrb w2, [x19]
    sub w2, w2, #48
    cmp w2, #9
    b.hi _pv_parse_int.chk_ok
    mov x13, #10
    mul x8, x8, x13
    add x8, x8, x2
    add w3, w3, #1
    add x19, x19, #1
    b _pv_parse_int.digits
_pv_parse_int.chk_ok:
    cbz w3, _pv_parse_int.fail
    cbz w4, _pv_parse_int.pos
    neg x8, x8
_pv_parse_int.pos:
    cbz x21, _pv_parse_int.ok
    str x19, [x21]
_pv_parse_int.ok:
    mov w3, #1
    ldp x21, x19, [x28], #16
    return
_pv_parse_int.fail:
    cbz x21, _pv_parse_int.f2
    str x19, [x21]
_pv_parse_int.f2:
    mov w8, #0
    mov w3, #0
    ldp x21, x19, [x28], #16
    return

// _pv_parse_num(rdi=ptr, rsi=end, rdx=out_end_ptr) -> xmm0=f64, eax=1 ok / 0 fail
_pv_parse_num:
    stp x21, x19, [x28, #-16]!
    mov x21, x2
    call _pv_skip_ws
    mov x19, x8
    movi v0.2d, #0
    mov w3, #0    // digit count
    mov w4, #0    // neg
    cmp x19, x1
    b.hs _pv_parse_num.fail
    ldrb w2, [x19]
    and w14, w2, #0xff
    cmp w14, #45
    b.ne _pv_parse_num.chk_p
    mov w4, #1
    add x19, x19, #1
    b _pv_parse_num.int_lp
_pv_parse_num.chk_p:
    and w14, w2, #0xff
    cmp w14, #43
    b.ne _pv_parse_num.int_lp
    add x19, x19, #1
_pv_parse_num.int_lp:
    cmp x19, x1
    b.hs _pv_parse_num.done_num
    ldrb w2, [x19]
    and w14, w2, #0xff
    cmp w14, #46
    b.eq _pv_parse_num.frac
    sub w2, w2, #48
    cmp w2, #9
    b.hi _pv_parse_num.done_num
    adrp x16, pv_d10
    ldr d16, [x16, :lo12:pv_d10]
    fmul d0, d0, d16
    scvtf d1, w2
    fadd d0, d0, d1
    add w3, w3, #1
    add x19, x19, #1
    b _pv_parse_num.int_lp
_pv_parse_num.frac:
    add x19, x19, #1
    adrp x16, pv_d1    // div = 1.0
    ldr d2, [x16, :lo12:pv_d1]
_pv_parse_num.frac_lp:
    cmp x19, x1
    b.hs _pv_parse_num.done_num
    ldrb w2, [x19]
    sub w2, w2, #48
    cmp w2, #9
    b.hi _pv_parse_num.done_num
    adrp x16, pv_d10
    ldr d16, [x16, :lo12:pv_d10]
    fmul d2, d2, d16
    scvtf d1, w2
    fdiv d1, d1, d2
    fadd d0, d0, d1
    add w3, w3, #1
    add x19, x19, #1
    b _pv_parse_num.frac_lp
_pv_parse_num.done_num:
    cbz w3, _pv_parse_num.fail
    cbz w4, _pv_parse_num.pos
    adrp x16, pv_dneg1
    ldr d16, [x16, :lo12:pv_dneg1]
    fmul d0, d0, d16
_pv_parse_num.pos:
    cbz x21, _pv_parse_num.ok
    str x19, [x21]
_pv_parse_num.ok:
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
_pv_parse_num.fail:
    cbz x21, _pv_parse_num.f2
    str x19, [x21]
_pv_parse_num.f2:
    movi v0.2d, #0
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// _pv_name_eq(rdi=tok_ptr, rsi=tok_len, rdx=cstr) -> eax (1 if equal else 0)
_pv_name_eq:
    mov w3, #0
_pv_name_eq.lp:
    ldrb w8, [x2, x3]
    cmp x3, x1
    b.hs _pv_name_eq.end_tok
    and w14, w8, #0xff
    cbz w14, _pv_name_eq.no
    and w14, w8, #0xff
    ldrb w15, [x0, x3]
    cmp w14, w15
    b.ne _pv_name_eq.no
    add x3, x3, #1
    b _pv_name_eq.lp
_pv_name_eq.end_tok:
    and w14, w8, #0xff
    cbnz w14, _pv_name_eq.no
    mov w8, #1
    return
_pv_name_eq.no:
    mov w8, #0
    return

// _pv_substr_ci(rdi=hay, rsi=hlen, rdx=needle_lower_cstr) -> eax (1 if found)
_pv_substr_ci:
    stp x21, x19, [x28, #-16]!
    mov w4, #0
_pv_substr_ci.nlen:
    ldrb w14, [x2, x4]
    cbz w14, _pv_substr_ci.got_nlen
    add x4, x4, #1
    b _pv_substr_ci.nlen
_pv_substr_ci.got_nlen:
    cbz x4, _pv_substr_ci.yes
    cmp x4, x1
    b.hi _pv_substr_ci.no
    sub x1, x1, x4
    mov w5, #0
_pv_substr_ci.outer:
    cmp x5, x1
    b.hi _pv_substr_ci.no
    mov w9, #0
_pv_substr_ci.inner:
    cmp x9, x4
    b.hs _pv_substr_ci.yes
    add x10, x5, x9
    ldrb w8, [x0, x10]
    and w14, w8, #0xff
    cmp w14, #65
    b.lo _pv_substr_ci.lc_ok
    and w14, w8, #0xff
    cmp w14, #90
    b.hi _pv_substr_ci.lc_ok
    add w14, w8, #32
    bfi x8, x14, #0, #8
_pv_substr_ci.lc_ok:
    and w14, w8, #0xff
    ldrb w15, [x2, x9]
    cmp w14, w15
    b.ne _pv_substr_ci.next_o
    add x9, x9, #1
    b _pv_substr_ci.inner
_pv_substr_ci.next_o:
    add x5, x5, #1
    b _pv_substr_ci.outer
_pv_substr_ci.yes:
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
_pv_substr_ci.no:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// _pv_skip_lit_str(rdi=ptr_at_lparen, rsi=end) -> rax=after_rparen
_pv_skip_lit_str:
    mov x8, x0
    cmp x8, x1
    b.hs _pv_skip_lit_str.done
    ldrb w14, [x8]
    cmp w14, #40
    b.ne _pv_skip_lit_str.done
    add x8, x8, #1
    mov w3, #1    // paren depth
_pv_skip_lit_str.lp:
    cmp x8, x1
    b.hs _pv_skip_lit_str.done
    ldrb w2, [x8]
    add x8, x8, #1
    and w14, w2, #0xff
    cmp w14, #92
    b.ne _pv_skip_lit_str.chk_p
    cmp x8, x1
    b.hs _pv_skip_lit_str.done
    add x8, x8, #1
    b _pv_skip_lit_str.lp
_pv_skip_lit_str.chk_p:
    and w14, w2, #0xff
    cmp w14, #40
    b.ne _pv_skip_lit_str.chk_c
    add w3, w3, #1
    b _pv_skip_lit_str.lp
_pv_skip_lit_str.chk_c:
    and w14, w2, #0xff
    cmp w14, #41
    b.ne _pv_skip_lit_str.lp
    subs w3, w3, #1
    b.ne _pv_skip_lit_str.lp
_pv_skip_lit_str.done:
    return

// _pv_skip_value(rdi=ptr, rsi=end) -> rax=after_val
// Skips one complete PDF value (including N G R indirect reference).
_pv_skip_value:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1    // end
    call _pv_skip_ws
    mov x19, x8
    mov x22, x8    // start ptr to guarantee strict forward progress!
    cmp x19, x21
    b.hs _pv_skip_value.ret_rbx

    ldrb w8, [x19]
// Literal string (...)
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _pv_skip_value.chk_lt
    mov x0, x19
    mov x1, x21
    call _pv_skip_lit_str
    mov x19, x8
    b _pv_skip_value.ret_rbx

_pv_skip_value.chk_lt:
    and w14, w8, #0xff
    cmp w14, #60
    b.ne _pv_skip_value.chk_arr
    add x3, x19, #1
    cmp x3, x21
    b.hs _pv_skip_value.adv1
    ldrb w14, [x3]
    cmp w14, #60
    b.eq _pv_skip_value.dict
// Hex string <...>
    add x19, x19, #1
_pv_skip_value.hex_lp:
    cmp x19, x21
    b.hs _pv_skip_value.ret_rbx
    ldrb w8, [x19]
    add x19, x19, #1
    and w14, w8, #0xff
    cmp w14, #62
    b.ne _pv_skip_value.hex_lp
    b _pv_skip_value.ret_rbx

_pv_skip_value.dict:
    add x19, x19, #2
    mov w22, #1    // dict depth
_pv_skip_value.dict_lp:
    cmp x19, x21
    b.hs _pv_skip_value.ret_rbx
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _pv_skip_value.d_cmt
    mov x0, x19
    mov x1, x21
    call _pv_skip_lit_str
    mov x19, x8
    b _pv_skip_value.dict_lp
_pv_skip_value.d_cmt:
    and w14, w8, #0xff
    cmp w14, #37
    b.ne _pv_skip_value.d_lt
    mov x0, x19
    mov x1, x21
    call _pv_skip_ws
    mov x19, x8
    b _pv_skip_value.dict_lp
_pv_skip_value.d_lt:
    and w14, w8, #0xff
    cmp w14, #60
    b.ne _pv_skip_value.d_gt
    add x3, x19, #1
    cmp x3, x21
    b.hs _pv_skip_value.d_adv
    ldrb w14, [x3]
    cmp w14, #60
    b.ne _pv_skip_value.d_adv
    add w22, w22, #1
    add x19, x19, #2
    b _pv_skip_value.dict_lp
_pv_skip_value.d_gt:
    and w14, w8, #0xff
    cmp w14, #62
    b.ne _pv_skip_value.d_adv
    add x3, x19, #1
    cmp x3, x21
    b.hs _pv_skip_value.d_adv
    ldrb w14, [x3]
    cmp w14, #62
    b.ne _pv_skip_value.d_adv
    add x19, x19, #2
    subs w22, w22, #1
    b.ne _pv_skip_value.dict_lp
    b _pv_skip_value.ret_rbx
_pv_skip_value.d_adv:
    add x19, x19, #1
    b _pv_skip_value.dict_lp

_pv_skip_value.chk_arr:
    and w14, w8, #0xff
    cmp w14, #91
    b.ne _pv_skip_value.chk_name
    add x19, x19, #1
    mov w22, #1    // array depth
_pv_skip_value.arr_lp:
    cmp x19, x21
    b.hs _pv_skip_value.ret_rbx
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _pv_skip_value.a_cmt
    mov x0, x19
    mov x1, x21
    call _pv_skip_lit_str
    mov x19, x8
    b _pv_skip_value.arr_lp
_pv_skip_value.a_cmt:
    and w14, w8, #0xff
    cmp w14, #37
    b.ne _pv_skip_value.a_lb
    mov x0, x19
    mov x1, x21
    call _pv_skip_ws
    mov x19, x8
    b _pv_skip_value.arr_lp
_pv_skip_value.a_lb:
    and w14, w8, #0xff
    cmp w14, #91
    b.ne _pv_skip_value.a_rb
    add w22, w22, #1
    add x19, x19, #1
    b _pv_skip_value.arr_lp
_pv_skip_value.a_rb:
    and w14, w8, #0xff
    cmp w14, #93
    b.ne _pv_skip_value.a_adv
    add x19, x19, #1
    subs w22, w22, #1
    b.ne _pv_skip_value.arr_lp
    b _pv_skip_value.ret_rbx
_pv_skip_value.a_adv:
    add x19, x19, #1
    b _pv_skip_value.arr_lp

_pv_skip_value.chk_name:
    and w14, w8, #0xff
    cmp w14, #47
    b.ne _pv_skip_value.atom
    add x19, x19, #1
_pv_skip_value.name_lp:
    cmp x19, x21
    b.hs _pv_skip_value.ret_rbx
    ldrb w0, [x19]
    call _pv_is_delim
    cbnz w8, _pv_skip_value.ret_rbx
    add x19, x19, #1
    b _pv_skip_value.name_lp

_pv_skip_value.atom:
// Check if this is "N G R" indirect reference
    mov x0, x19
    mov x1, x21
    sub x28, x28, #16
    mov x2, x28
    call _pv_parse_int
    cbz w3, _pv_skip_value.plain_atom
    ldr x0, [x28]
    mov x1, x21
    add x2, x28, #8
    call _pv_parse_int
    cbz w3, _pv_skip_value.atom_one_num
    ldr x0, [x28, #8]
    mov x1, x21
    call _pv_skip_ws
    cmp x8, x21
    b.hs _pv_skip_value.atom_one_num
    ldrb w14, [x8]
    cmp w14, #82
    b.ne _pv_skip_value.atom_one_num
    add x8, x8, #1
    cmp x8, x21
    b.hs _pv_skip_value.is_ref
    ldrb w0, [x8]
    str x8, [x28, #-8]!
    call _pv_is_delim
    mov w3, w8
    ldr x8, [x28], #8
    cbz w3, _pv_skip_value.atom_one_num
_pv_skip_value.is_ref:
    mov x19, x8
    add x28, x28, #16
    b _pv_skip_value.ret_rbx
_pv_skip_value.atom_one_num:
// Fall through to consume full token (in case it was float like 12.34)
_pv_skip_value.plain_atom:
    add x28, x28, #16
_pv_skip_value.tok_lp:
    cmp x19, x21
    b.hs _pv_skip_value.ret_rbx
    ldrb w0, [x19]
    call _pv_is_delim
    cbnz w8, _pv_skip_value.tok_chk
    add x19, x19, #1
    b _pv_skip_value.tok_lp
_pv_skip_value.tok_chk:
    cmp x19, x22
    b.ne _pv_skip_value.ret_rbx
_pv_skip_value.adv1:
    add x19, x19, #1
_pv_skip_value.ret_rbx:
    mov x8, x19
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// _pv_check_ref(rdi=ptr, rsi=end) -> eax = obj_num (>0 if "N G R", else 0)
_pv_check_ref:
    str x19, [x28, #-8]!
    sub x28, x28, #16
    mov x19, x1
    mov x2, x28
    call _pv_parse_int
    cbz w3, _pv_check_ref.no
    cmp x8, #1
    b.lt _pv_check_ref.no
    cmp x8, #8192    // cmp rax, PDFV_MAX_OBJS
    b.ge _pv_check_ref.no
    str x8, [x28, #8]    // obj_num
    ldr x0, [x28]
    mov x1, x19
    mov x2, x28
    call _pv_parse_int
    cbz w3, _pv_check_ref.no
    ldr x0, [x28]
    mov x1, x19
    call _pv_skip_ws
    cmp x8, x19
    b.hs _pv_check_ref.no
    ldrb w14, [x8]
    cmp w14, #82
    b.ne _pv_check_ref.no
    add x8, x8, #1
    cmp x8, x19
    b.hs _pv_check_ref.yes
    ldrb w0, [x8]
    call _pv_is_delim
    cbz w8, _pv_check_ref.no
_pv_check_ref.yes:
    ldr w8, [x28, #8]
    add x28, x28, #16
    ldr x19, [x28], #8
    return
_pv_check_ref.no:
    mov w8, #0
    add x28, x28, #16
    ldr x19, [x28], #8
    return

// _pv_dict_find(rdi=dict_ptr, rsi=dict_end, rdx=key_cstr) -> rax=val_ptr (or 0), rdx=val_end
_pv_dict_find:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x1    // dict_end
    mov x22, x2    // key_cstr

    call _pv_skip_ws
    mov x19, x8
    add x3, x19, #2
    cmp x3, x21
    b.hi _pv_dict_find.not_found
    ldrb w14, [x19]
    cmp w14, #60
    b.ne _pv_dict_find.not_found
    ldrb w14, [x19, #1]
    cmp w14, #60
    b.ne _pv_dict_find.not_found
    add x19, x19, #2

_pv_dict_find.pair_lp:
    mov x0, x19
    mov x1, x21
    call _pv_skip_ws
    mov x19, x8
    add x3, x19, #2
    cmp x3, x21
    b.hi _pv_dict_find.not_found
    ldrb w14, [x19]
    cmp w14, #62
    b.ne _pv_dict_find.chk_key
    ldrb w14, [x19, #1]
    cmp w14, #62
    b.eq _pv_dict_find.not_found
_pv_dict_find.chk_key:
    ldrb w14, [x19]
    cmp w14, #47
    b.ne _pv_dict_find.not_found
    add x19, x19, #1
    mov x23, x19    // key_start
_pv_dict_find.kscan:
    cmp x19, x21
    b.hs _pv_dict_find.not_found
    ldrb w0, [x19]
    call _pv_is_delim
    cbnz w8, _pv_dict_find.kdone
    add x19, x19, #1
    b _pv_dict_find.kscan
_pv_dict_find.kdone:
    mov x24, x19
    sub x24, x24, x23    // key_len

// Skip whitespace to value start
    mov x0, x19
    mov x1, x21
    call _pv_skip_ws
    mov x19, x8    // val_start

// Find end of value
    mov x0, x19
    mov x1, x21
    call _pv_skip_value
    str x8, [x28, #-8]!    // save val_end

// Compare key name
    mov x0, x23
    mov x1, x24
    mov x2, x22
    call _pv_name_eq
    ldr x2, [x28], #8    // val_end
    cbnz w8, _pv_dict_find.found

    mov x19, x2
    b _pv_dict_find.pair_lp

_pv_dict_find.found:
    mov x8, x19    // val_start, rdx = val_end
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
_pv_dict_find.not_found:
    mov w8, #0
    mov w2, #0
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Section 2: Object Resolver, XRef Tables, /XRef Streams & /ObjStm
// ============================================================================

// _pv_find_substr(rdi=hay, rsi=hay_end, rdx=needle, rcx=nlen) -> rax=ptr or 0
_pv_find_substr:
    stp x21, x19, [x28, #-16]!
    mov x4, x1
    sub x4, x4, x0
    cmp x4, x3
    b.lo _pv_find_substr.no
    sub x1, x1, x3    // max start ptr
_pv_find_substr.lp:
    cmp x0, x1
    b.hi _pv_find_substr.no
    mov w5, #0
_pv_find_substr.cmp_lp:
    cmp x5, x3
    b.hs _pv_find_substr.yes
    ldrb w14, [x0, x5]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x2, x5]
    cmp w14, w15
    b.ne _pv_find_substr.next
    add x5, x5, #1
    b _pv_find_substr.cmp_lp
_pv_find_substr.next:
    add x0, x0, #1
    b _pv_find_substr.lp
_pv_find_substr.yes:
    mov x8, x0
    ldp x21, x19, [x28], #16
    return
_pv_find_substr.no:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// _pv_find_endobj(rdi=start, rsi=limit) -> rax=end_ptr (at endobj or limit)
_pv_find_endobj:
    adrp x2, s_endobj
    add x2, x2, :lo12:s_endobj
    mov w3, #6
    str x1, [x28, #-8]!
    call _pv_find_substr
    ldr x1, [x28], #8
    cbnz x8, _pv_find_endobj.ret
    mov x8, x1
_pv_find_endobj.ret:
    return

// _pv_load_objstm_real(edi=objstm_num) -> eax (0 ok, -1 err)
// Decompresses /ObjStm into g_pv_ostm_* cache.
_pv_load_objstm_real:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40

    mov w21, w0    // objstm_num
    adrp x16, g_pv_ostm_num
    ldr w15, [x16, :lo12:g_pv_ostm_num]
    cmp w21, w15
    b.ne _pv_load_objstm_real.do_load
    adrp x16, g_pv_ostm_ptr
    ldr x14, [x16, :lo12:g_pv_ostm_ptr]
    cbnz x14, _pv_load_objstm_real.ok_ret

_pv_load_objstm_real.do_load:
// Free previous cached ObjStm
    adrp x16, g_pv_ostm_ptr
    ldr x0, [x16, :lo12:g_pv_ostm_ptr]
    adrp x16, g_pv_ostm_cap
    ldr x1, [x16, :lo12:g_pv_ostm_cap]
    cbz x0, _pv_load_objstm_real.cleared
    call mem_free_pages
    adrp x16, g_pv_ostm_ptr
    str xzr, [x16, :lo12:g_pv_ostm_ptr]
    adrp x16, g_pv_ostm_len
    str xzr, [x16, :lo12:g_pv_ostm_len]
    adrp x16, g_pv_ostm_cap
    str xzr, [x16, :lo12:g_pv_ostm_cap]
    adrp x16, g_pv_ostm_num
    str wzr, [x16, :lo12:g_pv_ostm_num]
_pv_load_objstm_real.cleared:
// Look up objstm_num in xref (must be Type 1)
    cmp w21, #1
    b.lt _pv_load_objstm_real.fail
    cmp w21, #8192    // cmp r12d, PDFV_MAX_OBJS
    b.ge _pv_load_objstm_real.fail
    adrp x16, g_pv_xref_ptr
    ldr x19, [x16, :lo12:g_pv_xref_ptr]
    mov w8, w21
    lsl x8, x8, #4
    add x16, x19, x8    // cmp byte [rbx + rax + XE_TYPE], 1
    ldrb w14, [x16, #12]
    cmp w14, #1
    b.ne _pv_load_objstm_real.fail
    ldr x22, [x19, x8]    // mov r13, [rbx + rax + XE_OFFSET]
    adrp x16, g_pv_pdf_ptr
    ldr x15, [x16, :lo12:g_pv_pdf_ptr]
    add x22, x22, x15
    adrp x16, g_pv_pdf_ptr
    ldr x23, [x16, :lo12:g_pv_pdf_ptr]
    adrp x16, g_pv_pdf_len
    ldr x15, [x16, :lo12:g_pv_pdf_len]
    add x23, x23, x15
    cmp x22, x23
    b.hs _pv_load_objstm_real.fail

// Skip "N G obj"
    mov x0, x22
    mov x1, x23
    mov x2, x28
    call _pv_parse_int
    ldr x0, [x28]
    mov x1, x23
    mov x2, x28
    call _pv_parse_int
    ldr x0, [x28]
    mov x1, x23
    call _pv_skip_ws
    add x8, x8, #3    // skip "obj"
    mov x0, x8
    mov x1, x23
    call _pv_skip_ws
    mov x22, x8    // dict_start

    mov x0, x22
    mov x1, x23
    call _pv_skip_value
    mov x24, x8    // dict_end

// Read /First and /N
    mov x0, x22
    mov x1, x24
    adrp x2, k_First
    add x2, x2, :lo12:k_First
    call _pv_dict_find
    cbz x8, _pv_load_objstm_real.fail
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    cbz w3, _pv_load_objstm_real.fail
    str w8, [x28, #8]    // first

    mov x0, x22
    mov x1, x24
    adrp x2, k_N
    add x2, x2, :lo12:k_N
    call _pv_dict_find
    cbz x8, _pv_load_objstm_real.fail
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    cbz w3, _pv_load_objstm_real.fail
    str w8, [x28, #12]    // N

// Decode stream
    mov x0, x22
    mov x1, x24
    mov x2, x23
    add x3, x28, #16    // out_len
    add x4, x28, #24    // out_cap (0 if borrowed)
    call _pv_decode_stream
    cbz x8, _pv_load_objstm_real.fail

// If borrowed (cap == 0), copy into owned buffer
    ldr x3, [x28, #24]
    cbnz x3, _pv_load_objstm_real.store_cache
    mov x19, x8    // src
    ldr x24, [x28, #16]    // len
    add x0, x24, #4096
    and x0, x0, #0xfffffffffffff000
    str x0, [x28, #24]
    call mem_alloc_pages
    cbz x8, _pv_load_objstm_real.fail
    str x8, [x28, #-8]!
    mov x0, x8
    mov x1, x19
    mov x2, x24
    call mem_copy
    ldr x8, [x28], #8

_pv_load_objstm_real.store_cache:
    adrp x16, g_pv_ostm_ptr
    str x8, [x16, :lo12:g_pv_ostm_ptr]
    ldr x3, [x28, #16]
    adrp x16, g_pv_ostm_len
    str x3, [x16, :lo12:g_pv_ostm_len]
    ldr x3, [x28, #24]
    adrp x16, g_pv_ostm_cap
    str x3, [x16, :lo12:g_pv_ostm_cap]
    adrp x16, g_pv_ostm_num
    str w21, [x16, :lo12:g_pv_ostm_num]
    ldr w8, [x28, #8]
    adrp x16, g_pv_ostm_first
    str w8, [x16, :lo12:g_pv_ostm_first]
    ldr w8, [x28, #12]
    adrp x16, g_pv_ostm_n
    str w8, [x16, :lo12:g_pv_ostm_n]

_pv_load_objstm_real.ok_ret:
    mov w8, #0
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
_pv_load_objstm_real.fail:
    mov w8, #-1
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// _pv_resolve_obj(edi=obj_num, rsi=out_end_ptr) -> rax=body_ptr (or 0)
_pv_resolve_obj:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24

    mov w21, w0    // obj_num
    mov x22, x1    // out_end_ptr
    cmp w21, #1
    b.lt _pv_resolve_obj.fail
    cmp w21, #8192    // cmp r12d, PDFV_MAX_OBJS
    b.ge _pv_resolve_obj.fail

    adrp x16, g_pv_xref_ptr
    ldr x19, [x16, :lo12:g_pv_xref_ptr]
    cbz x19, _pv_resolve_obj.fail
    mov w8, w21
    lsl x8, x8, #4
    add x16, x19, x8    // movzx ecx, byte [rbx + rax + XE_TYPE]
    ldrb w3, [x16, #12]
    cmp w3, #1
    b.eq _pv_resolve_obj.type1
    cmp w3, #2
    b.eq _pv_resolve_obj.type2
    b _pv_resolve_obj.fail

_pv_resolve_obj.type1:
    ldr x23, [x19, x8]    // mov r14, [rbx + rax + XE_OFFSET]
    adrp x16, g_pv_pdf_ptr
    ldr x24, [x16, :lo12:g_pv_pdf_ptr]
    mov x2, x24
    adrp x16, g_pv_pdf_len    // pdf_end
    ldr x15, [x16, :lo12:g_pv_pdf_len]
    add x2, x2, x15
    add x23, x23, x24    // obj_ptr
    cmp x23, x2
    b.hs _pv_resolve_obj.fail

// Parse "N G obj"
    mov x0, x23
    mov x1, x2
    mov x2, x28
    str x1, [x28, #-8]!
    call _pv_parse_int
    ldr x1, [x28], #8
    cbz w3, _pv_resolve_obj.fail
    ldr x0, [x28]
    mov x2, x28
    str x1, [x28, #-8]!
    call _pv_parse_int
    ldr x1, [x28], #8
    cbz w3, _pv_resolve_obj.fail
    ldr x0, [x28]
    str x1, [x28, #-8]!
    call _pv_skip_ws
    ldr x1, [x28], #8
    add x3, x8, #3
    cmp x3, x1
    b.hi _pv_resolve_obj.fail
    ldrb w14, [x8]
    cmp w14, #111
    b.ne _pv_resolve_obj.fail
    ldrb w14, [x8, #1]
    cmp w14, #98
    b.ne _pv_resolve_obj.fail
    ldrb w14, [x8, #2]
    cmp w14, #106
    b.ne _pv_resolve_obj.fail
    add x8, x8, #3
    mov x0, x8
    str x1, [x28, #-8]!
    call _pv_skip_ws
    ldr x1, [x28], #8
    mov x23, x8    // body_start

// Compute end of object (endobj or pdf_end)
    cbz x22, _pv_resolve_obj.ret_t1
    mov x0, x23
// limit scan to 256 KB or pdf_end if stream isn't huge, actually use pdf_end
    call _pv_find_endobj
    str x8, [x22]
_pv_resolve_obj.ret_t1:
    mov x8, x23
    b _pv_resolve_obj.done

_pv_resolve_obj.type2:
    ldr w0, [x19, x8]    // mov edi, [rbx + rax + XE_OFFSET]  ; objstm_num
    add x16, x19, x8    // mov r15d, [rbx + rax + XE_GEN]  ; idx_in_objstm
    ldr w24, [x16, #8]
    call _pv_load_objstm_real
    cbnz w8, _pv_resolve_obj.fail

    adrp x16, g_pv_ostm_ptr
    ldr x23, [x16, :lo12:g_pv_ostm_ptr]
    adrp x16, g_pv_ostm_first
    ldr w8, [x16, :lo12:g_pv_ostm_first]
    add x19, x23, x8    // header_end = data_start
    adrp x16, g_pv_ostm_len
    ldr x3, [x16, :lo12:g_pv_ostm_len]
    add x2, x23, x3    // ostm_end
    cmp x19, x2
    b.hi _pv_resolve_obj.fail

// Walk pairs (obj_num, rel_off) until index == r15d
    sub x28, x28, #32
    str x19, [x28]    // data_start
    str x2, [x28, #8]    // ostm_end
    str wzr, [x28, #16]    // cur_idx
    str x23, [x28, #24]    // cur_ptr
_pv_resolve_obj.ostm_lp:
    ldr w3, [x28, #16]
    adrp x16, g_pv_ostm_n
    ldr w15, [x16, :lo12:g_pv_ostm_n]
    cmp w3, w15
    b.ge _pv_resolve_obj.ostm_fail
    ldr x0, [x28, #24]
    ldr x1, [x28]
    add x2, x28, #24
    call _pv_parse_int    // obj_num
    ldr x0, [x28, #24]
    ldr x1, [x28]
    add x2, x28, #24
    call _pv_parse_int    // rel_off
    ldr w3, [x28, #16]
    cmp w3, w24
    b.eq _pv_resolve_obj.ostm_found
    ldr w14, [x28, #16]
    add w14, w14, #1
    str w14, [x28, #16]
    b _pv_resolve_obj.ostm_lp

_pv_resolve_obj.ostm_found:
    ldr x19, [x28]
    ldr x2, [x28, #8]
    add x28, x28, #32
    add x8, x8, x19    // obj_ptr = data_start + rel_off
    cmp x8, x2
    b.hs _pv_resolve_obj.fail
    cbz x22, _pv_resolve_obj.done
    str x2, [x22]
    b _pv_resolve_obj.done
_pv_resolve_obj.ostm_fail:
    add x28, x28, #32
    b _pv_resolve_obj.fail

_pv_resolve_obj.fail:
    mov w8, #0
_pv_resolve_obj.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// _pv_resolve_val(rdi=val_ptr, rsi=val_end, rdx=out_end_ptr) -> rax=resolved_ptr
_pv_resolve_val:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w3, #4    // max ref hops
_pv_resolve_val.lp:
    str x3, [x28, #-8]!
    mov x0, x19
    mov x1, x21
    call _pv_check_ref
    ldr x3, [x28], #8
    cbz w8, _pv_resolve_val.done
    str x3, [x28, #-8]!
    mov w0, w8
    mov x1, x28    // temp slot
    sub x28, x28, #8
    mov x1, x28
    call _pv_resolve_obj
    ldr x2, [x28]
    add x28, x28, #8
    ldr x3, [x28], #8
    cbz x8, _pv_resolve_val.fail
    mov x19, x8
    mov x21, x2
    subs w3, w3, #1
    b.ne _pv_resolve_val.lp
_pv_resolve_val.done:
    cbz x22, _pv_resolve_val.ret
    str x21, [x22]
_pv_resolve_val.ret:
    mov x8, x19
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
_pv_resolve_val.fail:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Section 3: Stream Extraction, FlateDecode & PNG Predictor Unfiltering
// ============================================================================

// _pv_paeth(edi=a, esi=b, edx=c) -> eax
_pv_paeth:
    mov w8, w0
    add w8, w8, w1
    sub w8, w8, w2    // p = a + b - c
    mov w3, w8
    subs w3, w3, w0
    b.pl _pv_paeth.pa
    neg w3, w3
_pv_paeth.pa:
    mov w4, w8
    subs w4, w4, w1
    b.pl _pv_paeth.pb
    neg w4, w4
_pv_paeth.pb:
    mov w5, w8
    subs w5, w5, w2
    b.pl _pv_paeth.pc
    neg w5, w5
_pv_paeth.pc:
    cmp w3, w4
    b.gt _pv_paeth.chk_bc
    cmp w3, w5
    b.gt _pv_paeth.ret_c
    mov w8, w0
    return
_pv_paeth.chk_bc:
    cmp w4, w5
    b.gt _pv_paeth.ret_c
    mov w8, w1
    return
_pv_paeth.ret_c:
    mov w8, w2
    return

// _pv_unfilter_png(rdi=buf, rsi=in_len, edx=row_bytes, ecx=bpp) -> rax=out_len
// In-place PNG predictor unfilter (filters 0..4) for FlateDecode /DecodeParms.
_pv_unfilter_png:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov x21, x0    // buf
    mov x22, x1    // in_len
    mov w23, w2    // row_bytes
    mov w24, w3    // bpp
    cmp w23, #0
    b.le _pv_unfilter_png.ret_same
    cmp w24, #0
    b.gt _pv_unfilter_png.bpp_ok
    mov w24, #1
_pv_unfilter_png.bpp_ok:
    add w19, w23, #1    // in_stride = row_bytes + 1
    mov w4, #0    // in_pos = 0
    mov w5, #0    // out_pos = 0

_pv_unfilter_png.row_lp:
    add x8, x4, x19
    cmp x8, x22
    b.hi _pv_unfilter_png.done

    ldrb w20, [x21, x4]    // filter_type (0..4)
    add x4, x4, #1    // skip filter byte
    add x19, x21, x4    // in_row_ptr
    add x10, x21, x5    // out_row_ptr
    mov w9, #0    // col = 0
_pv_unfilter_png.col_lp:
    cmp w9, w23
    b.ge _pv_unfilter_png.next_row
    ldrb w8, [x19, x9]

    cbz w20, _pv_unfilter_png.store
    cmp w20, #1
    b.eq _pv_unfilter_png.f_sub
    cmp w20, #2
    b.eq _pv_unfilter_png.f_up
    cmp w20, #3
    b.eq _pv_unfilter_png.f_avg
    cmp w20, #4
    b.eq _pv_unfilter_png.f_paeth
    b _pv_unfilter_png.store

_pv_unfilter_png.f_sub:
    cmp w9, w24
    b.lt _pv_unfilter_png.store
    mov w3, w9
    sub w3, w3, w24
    ldrb w15, [x10, x3]
    add w14, w8, w15
    bfi x8, x14, #0, #8
    b _pv_unfilter_png.store

_pv_unfilter_png.f_up:
    cbz x5, _pv_unfilter_png.store
    mov x2, x10
    sub x2, x2, x23
    ldrb w15, [x2, x9]
    add w14, w8, w15
    bfi x8, x14, #0, #8
    b _pv_unfilter_png.store

_pv_unfilter_png.f_avg:
    mov w2, #0    // left
    cmp w9, w24
    b.lt _pv_unfilter_png.avg_up
    mov w3, w9
    sub w3, w3, w24
    ldrb w2, [x10, x3]
_pv_unfilter_png.avg_up:
    mov w3, #0    // up
    cbz x5, _pv_unfilter_png.avg_do
    mov x0, x10
    sub x0, x0, x23
    ldrb w3, [x0, x9]
_pv_unfilter_png.avg_do:
    add w2, w2, w3
    lsr w2, w2, #1
    add w14, w8, w2
    bfi x8, x14, #0, #8
    b _pv_unfilter_png.store

_pv_unfilter_png.f_paeth:
    str x8, [x28, #-8]!
    mov w0, #0    // a (left)
    mov w1, #0    // b (up)
    mov w2, #0    // c (up-left)
    cmp w9, w24
    b.lt _pv_unfilter_png.p_b
    mov w3, w9
    sub w3, w3, w24
    ldrb w0, [x10, x3]
_pv_unfilter_png.p_b:
    cbz x5, _pv_unfilter_png.p_do
    mov x8, x10
    sub x8, x8, x23
    ldrb w1, [x8, x9]
    cmp w9, w24
    b.lt _pv_unfilter_png.p_do
    mov w3, w9
    sub w3, w3, w24
    ldrb w2, [x8, x3]
_pv_unfilter_png.p_do:
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    call _pv_paeth
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    mov w2, w8
    ldr x8, [x28], #8
    add w14, w8, w2
    bfi x8, x14, #0, #8

_pv_unfilter_png.store:
    strb w8, [x10, x9]
    add w9, w9, #1
    b _pv_unfilter_png.col_lp

_pv_unfilter_png.next_row:
    add x4, x4, x23
    add x5, x5, x23
    add x19, x23, #1    // restore in_stride = row_bytes + 1
    b _pv_unfilter_png.row_lp

_pv_unfilter_png.done:
    mov x8, x5
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
_pv_unfilter_png.ret_same:
    mov x8, x22
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// _pv_dict_has_filter(rdi=dict_start, rsi=dict_end, rdx=name1_cstr, rcx=name2_cstr) -> eax (1/0)
_pv_dict_has_filter:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x21, x2    // name1
    mov x22, x3    // name2
    adrp x2, k_Filter
    add x2, x2, :lo12:k_Filter
    call _pv_dict_find
    cbz x8, _pv_dict_has_filter.no
    sub x28, x28, #16
    mov x0, x8
    mov x1, x2
    mov x2, x28
    call _pv_resolve_val
    mov x19, x8
    ldr x23, [x28]
    add x28, x28, #16
    cbz x19, _pv_dict_has_filter.no
    mov x0, x19
    mov x1, x23
    call _pv_skip_ws
    mov x19, x8
    cmp x19, x23
    b.hs _pv_dict_has_filter.no
    ldrb w14, [x19]
    cmp w14, #91
    b.ne _pv_dict_has_filter.chk_name
    add x19, x19, #1
    mov x0, x19
    mov x1, x23
    call _pv_skip_ws
    mov x19, x8
_pv_dict_has_filter.chk_name:
    cmp x19, x23
    b.hs _pv_dict_has_filter.no
    ldrb w14, [x19]
    cmp w14, #47
    b.ne _pv_dict_has_filter.no
    add x19, x19, #1
    mov x0, x19
_pv_dict_has_filter.scan:
    cmp x19, x23
    b.hs _pv_dict_has_filter.done_s
    str x0, [x28, #-8]!
    ldrb w0, [x19]
    call _pv_is_delim
    ldr x0, [x28], #8
    cbnz w8, _pv_dict_has_filter.done_s
    add x19, x19, #1
    b _pv_dict_has_filter.scan
_pv_dict_has_filter.done_s:
    mov x1, x19
    sub x1, x1, x0
    stp x1, x0, [x28, #-16]!
    mov x2, x21
    call _pv_name_eq
    ldp x1, x0, [x28], #16
    cbnz w8, _pv_dict_has_filter.yes
    cbz x22, _pv_dict_has_filter.no
    mov x2, x22
    call _pv_name_eq
    cbnz w8, _pv_dict_has_filter.yes
_pv_dict_has_filter.no:
    mov w8, #0
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
_pv_dict_has_filter.yes:
    mov w8, #1
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// _pv_get_raw_stream(rdi=dict_start, rsi=dict_end, rdx=limit_end, rcx=out_len_ptr) -> rax=raw_ptr or 0
_pv_get_raw_stream:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24

    mov x21, x0    // dict_start
    mov x22, x1    // dict_end
    mov x23, x2    // limit_end
    mov x24, x3    // out_len_ptr

// Find "stream" right after dict_end
    mov x0, x22
    mov x1, x23
    call _pv_skip_ws
    add x3, x8, #6
    cmp x3, x23
    b.hi _pv_get_raw_stream.fail
    ldr w14, [x8]
    movz w13, #0x7473
    movk w13, #0x6572, lsl #16
    cmp w14, w13
    b.ne _pv_get_raw_stream.fail
    ldrh w14, [x8, #4]
    mov w13, #28001
    cmp w14, w13
    b.ne _pv_get_raw_stream.fail
    add x8, x8, #6
// Skip CR+LF or LF
    cmp x8, x23
    b.hs _pv_get_raw_stream.fail
    ldrb w14, [x8]
    cmp w14, #13
    b.ne _pv_get_raw_stream.chk_lf
    add x8, x8, #1
    cmp x8, x23
    b.hs _pv_get_raw_stream.fail
_pv_get_raw_stream.chk_lf:
    ldrb w14, [x8]
    cmp w14, #10
    b.ne _pv_get_raw_stream.got_start
    add x8, x8, #1
_pv_get_raw_stream.got_start:
    mov x19, x8    // raw_start

// Try /Length from dict
    mov x0, x21
    mov x1, x22
    adrp x2, k_Length
    add x2, x2, :lo12:k_Length
    call _pv_dict_find
    cbz x8, _pv_get_raw_stream.scan_end
    mov x0, x8
    mov x1, x2
    mov x2, x28
    call _pv_resolve_val
    cbz x8, _pv_get_raw_stream.scan_end
    mov x0, x8
    ldr x1, [x28]
    mov w2, #0
    call _pv_parse_int
    cbz w3, _pv_get_raw_stream.scan_end
    cmp x8, #0
    b.mi _pv_get_raw_stream.scan_end
    add x3, x19, x8
    cmp x3, x23
    b.hi _pv_get_raw_stream.scan_end
    str x8, [x24]
    mov x8, x19
    b _pv_get_raw_stream.ret

_pv_get_raw_stream.scan_end:
    mov x0, x19
    mov x1, x23
    adrp x2, s_endstream
    add x2, x2, :lo12:s_endstream
    mov w3, #9
    call _pv_find_substr
    cbz x8, _pv_get_raw_stream.fail
// Trim trailing LF/CR before endstream
    cmp x8, x19
    b.ls _pv_get_raw_stream.len_z
    ldrb w14, [x8, #-1]
    cmp w14, #10
    b.ne _pv_get_raw_stream.no_lf
    sub x8, x8, #1
_pv_get_raw_stream.no_lf:
    cmp x8, x19
    b.ls _pv_get_raw_stream.len_z
    ldrb w14, [x8, #-1]
    cmp w14, #13
    b.ne _pv_get_raw_stream.len_z
    sub x8, x8, #1
_pv_get_raw_stream.len_z:
    sub x8, x8, x19
    str x8, [x24]
    mov x8, x19
    b _pv_get_raw_stream.ret

_pv_get_raw_stream.fail:
    mov w8, #0
_pv_get_raw_stream.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// _pv_decode_stream(rdi=dict_start, rsi=dict_end, rdx=limit_end,
//                   rcx=out_len_ptr, r8=out_cap_ptr) -> rax=data_ptr or 0
// If *out_cap_ptr > 0, caller must call mem_free_pages(rax, *out_cap_ptr).
_pv_decode_stream:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56

    mov x21, x0    // dict_start
    mov x22, x1    // dict_end
    mov x23, x3    // out_len_ptr
    mov x24, x4    // out_cap_ptr
    str xzr, [x24]

    mov x3, x28    // raw_len
    call _pv_get_raw_stream
    cbz x8, _pv_decode_stream.fail
    mov x19, x8    // raw_ptr
    str x8, [x28, #8]

// Check if /Filter is FlateDecode
    mov x0, x21
    mov x1, x22
    adrp x2, k_FlateDecode
    add x2, x2, :lo12:k_FlateDecode
    adrp x3, k_Fl
    add x3, x3, :lo12:k_Fl
    call _pv_dict_has_filter
    cbnz w8, _pv_decode_stream.do_flate

// Uncompressed stream: zero-copy return!
    ldr x8, [x28]
    str x8, [x23]
    mov x8, x19
    b _pv_decode_stream.done

_pv_decode_stream.do_flate:
// Start output cap = max(raw_len * 8, 256 KB)
    ldr x8, [x28]
    lsl x8, x8, #3
    cmp x8, #262144
    b.hs _pv_decode_stream.cap_ok
    mov w8, #0x40000
_pv_decode_stream.cap_ok:
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #16]    // dst_cap

_pv_decode_stream.retry_flate:
    ldr x0, [x28, #16]
    mov x13, #0x2000000
    cmp x0, x13
    b.hi _pv_decode_stream.fail
    call mem_alloc_pages
    cbz x8, _pv_decode_stream.fail
    str x8, [x28, #24]    // dst_ptr

    ldr x0, [x28, #8]    // raw_ptr
    ldr x1, [x28]    // raw_len
    mov x2, x8    // dst_ptr
    ldr x3, [x28, #16]    // dst_cap
    add x4, x28, #32    // out_len
    call inflate_zlib
    cbz x8, _pv_decode_stream.flate_ok

// Fallback: try inflate_raw if zlib header absent
    ldr x0, [x28, #8]
    ldr x1, [x28]
    ldr x2, [x28, #24]
    ldr x3, [x28, #16]
    add x4, x28, #32
    call inflate_raw
    cbz x8, _pv_decode_stream.flate_ok

// Failed: free & grow buffer 4x and retry
    ldr x0, [x28, #24]
    ldr x1, [x28, #16]
    call mem_free_pages
    ldr x14, [x28, #16]
    lsl x14, x14, #2
    str x14, [x28, #16]
    b _pv_decode_stream.retry_flate

_pv_decode_stream.flate_ok:
// Check /DecodeParms for PNG predictor (10..15)
    mov x0, x21
    mov x1, x22
    adrp x2, k_DecodeParms
    add x2, x2, :lo12:k_DecodeParms
    call _pv_dict_find
    cbz x8, _pv_decode_stream.flate_ret
    mov x0, x8
    mov x1, x2
    add x2, x28, #40
    call _pv_resolve_val
    cbz x8, _pv_decode_stream.flate_ret
    mov x21, x8    // dp_start
    ldr x22, [x28, #40]    // dp_end

    mov x0, x21
    mov x1, x22
    adrp x2, k_Predictor
    add x2, x2, :lo12:k_Predictor
    call _pv_dict_find
    cbz x8, _pv_decode_stream.flate_ret
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    cbz w3, _pv_decode_stream.flate_ret
    cmp x8, #10
    b.lt _pv_decode_stream.flate_ret
    cmp x8, #15
    b.gt _pv_decode_stream.flate_ret

// Read /Columns (default 1), /Colors (default 1), /BitsPerComponent (default 8)
    mov w14, #1    // columns
    str w14, [x28, #40]
    mov w14, #1    // colors
    str w14, [x28, #44]
    mov w14, #8    // bpc
    str w14, [x28, #48]

    mov x0, x21
    mov x1, x22
    adrp x2, k_Columns
    add x2, x2, :lo12:k_Columns
    call _pv_dict_find
    cbz x8, _pv_decode_stream.dp_cols_ok
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    cbz w3, _pv_decode_stream.dp_cols_ok
    str w8, [x28, #40]
_pv_decode_stream.dp_cols_ok:
    mov x0, x21
    mov x1, x22
    adrp x2, k_Colors
    add x2, x2, :lo12:k_Colors
    call _pv_dict_find
    cbz x8, _pv_decode_stream.dp_col_ok
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    cbz w3, _pv_decode_stream.dp_col_ok
    str w8, [x28, #44]
_pv_decode_stream.dp_col_ok:
    mov x0, x21
    mov x1, x22
    adrp x2, k_BPC
    add x2, x2, :lo12:k_BPC
    call _pv_dict_find
    cbz x8, _pv_decode_stream.dp_bpc_ok
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    cbz w3, _pv_decode_stream.dp_bpc_ok
    str w8, [x28, #48]
_pv_decode_stream.dp_bpc_ok:
// bpp = (colors * bpc + 7) >> 3
    ldr w3, [x28, #44]
    ldr w14, [x28, #48]
    mul w3, w14, w3
    add w3, w3, #7
    lsr w3, w3, #3
// row_bytes = (columns * colors * bpc + 7) >> 3
    ldr w2, [x28, #40]
    ldr w14, [x28, #44]
    mul w2, w14, w2
    ldr w14, [x28, #48]
    mul w2, w14, w2
    add w2, w2, #7
    lsr w2, w2, #3

    ldr x0, [x28, #24]
    ldr x1, [x28, #32]
    call _pv_unfilter_png
    str x8, [x28, #32]

_pv_decode_stream.flate_ret:
    ldr x8, [x28, #32]
    str x8, [x23]
    ldr x8, [x28, #16]
    str x8, [x24]
    ldr x8, [x28, #24]
    b _pv_decode_stream.done

_pv_decode_stream.fail:
    mov w8, #0
_pv_decode_stream.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Section 4: XRef Parser (Classic, PDF 1.5+ /XRef Stream, Linear Fallback)
// ============================================================================

// _pv_read_be(rdi=ptr, esi=nbytes) -> rax=u64
_pv_read_be:
    mov w8, #0
    cmp w1, #0
    b.le _pv_read_be.done
_pv_read_be.lp:
    lsl x8, x8, #8
    ldrb w2, [x0]
    orr x8, x8, x2
    add x0, x0, #1
    subs w1, w1, #1
    b.ne _pv_read_be.lp
_pv_read_be.done:
    return

// _pv_parse_xref_at(rdi=xref_off, rsi=root_obj_out_ptr, rdx=prev_off_out_ptr) -> eax (0 ok, -1 err)
_pv_parse_xref_at:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104

    str x1, [x28]    // root_obj_out_ptr
    str x2, [x28, #8]    // prev_off_out_ptr
    mov x14, #-1    // *prev_off = -1
    str x14, [x2]

    adrp x16, g_pv_pdf_ptr
    ldr x21, [x16, :lo12:g_pv_pdf_ptr]
    mov x22, x21
    adrp x16, g_pv_pdf_len    // pdf_end
    ldr x15, [x16, :lo12:g_pv_pdf_len]
    add x22, x22, x15
    add x19, x21, x0
    cmp x19, x22
    b.hs _pv_parse_xref_at.fail

    mov x0, x19
    mov x1, x22
    call _pv_skip_ws
    mov x19, x8
    add x3, x19, #4
    cmp x3, x22
    b.hi _pv_parse_xref_at.fail

// Check if classic "xref"
    ldr w14, [x19]
    movz w13, #0x7278
    movk w13, #0x6665, lsl #16
    cmp w14, w13
    b.ne _pv_parse_xref_at.try_xref_stream

// --- Classic xref table ---
    add x19, x19, #4
_pv_parse_xref_at.subsec_lp:
    mov x0, x19
    mov x1, x22
    call _pv_skip_ws
    mov x19, x8
    add x3, x19, #7
    cmp x3, x22
    b.hi _pv_parse_xref_at.fail
    ldr w14, [x19]
    movz w13, #0x7274
    movk w13, #0x6961, lsl #16
    cmp w14, w13
    b.eq _pv_parse_xref_at.classic_trailer

// Parse first_obj and count
    mov x0, x19
    mov x1, x22
    add x2, x28, #16
    call _pv_parse_int
    cbz w3, _pv_parse_xref_at.classic_trailer
    mov x23, x8    // first_obj
    ldr x0, [x28, #16]
    mov x1, x22
    add x2, x28, #16
    call _pv_parse_int
    cbz w3, _pv_parse_xref_at.fail
    mov x24, x8    // count
    ldr x19, [x28, #16]

_pv_parse_xref_at.entry_lp:
    cmp x24, #0
    b.le _pv_parse_xref_at.subsec_lp
// Parse offset, gen, flag ('n' or 'f')
    mov x0, x19
    mov x1, x22
    add x2, x28, #16
    call _pv_parse_int
    cbz w3, _pv_parse_xref_at.subsec_lp
    str x8, [x28, #24]    // off
    ldr x0, [x28, #16]
    mov x1, x22
    add x2, x28, #16
    call _pv_parse_int
    cbz w3, _pv_parse_xref_at.subsec_lp
    str w8, [x28, #32]    // gen
    ldr x0, [x28, #16]
    mov x1, x22
    call _pv_skip_ws
    cmp x8, x22
    b.hs _pv_parse_xref_at.fail
    ldrb w2, [x8]
    add x19, x8, #1
    and w14, w2, #0xff
    cmp w14, #110
    b.ne _pv_parse_xref_at.next_entry
    cmp x23, #1
    b.lt _pv_parse_xref_at.next_entry
    cmp x23, #8192    // cmp r14, PDFV_MAX_OBJS
    b.ge _pv_parse_xref_at.next_entry
    adrp x16, g_pv_xref_ptr
    ldr x3, [x16, :lo12:g_pv_xref_ptr]
    mov x8, x23
    lsl x8, x8, #4
    // cmp byte [rcx + rax + XE_TYPE], 0
    add x16, x3, x8    // newer incremental update already stored
    ldrb w14, [x16, #12]
    cbnz w14, _pv_parse_xref_at.next_entry
    ldr x2, [x28, #24]
    str x2, [x3, x8]    // mov [rcx + rax + XE_OFFSET], rdx
    ldr w2, [x28, #32]
    add x16, x3, x8    // mov [rcx + rax + XE_GEN], edx
    str w2, [x16, #8]
    mov w14, #1    // mov byte [rcx + rax + XE_TYPE], 1
    add x16, x3, x8
    strb w14, [x16, #12]
_pv_parse_xref_at.next_entry:
    add x23, x23, #1
    sub x24, x24, #1
    b _pv_parse_xref_at.entry_lp

_pv_parse_xref_at.classic_trailer:
// Find "<<" after "trailer"
    mov x0, x19
    mov x1, x22
    adrp x2, s_trailer
    add x2, x2, :lo12:s_trailer
    mov w3, #7
    call _pv_find_substr
    cbz x8, _pv_parse_xref_at.ok_ret
    add x8, x8, #7
    mov x0, x8
    mov x1, x22
    call _pv_skip_ws
    mov x23, x8    // dict_start
    mov x0, x23
    mov x1, x22
    call _pv_skip_value
    mov x24, x8    // dict_end
    b _pv_parse_xref_at.read_trailer_keys

// --- PDF 1.5+ Cross-Reference Stream ---
_pv_parse_xref_at.try_xref_stream:
// Parse "N G obj"
    mov x0, x19
    mov x1, x22
    add x2, x28, #16
    call _pv_parse_int
    cbz w3, _pv_parse_xref_at.fail
    ldr x0, [x28, #16]
    mov x1, x22
    add x2, x28, #16
    call _pv_parse_int
    cbz w3, _pv_parse_xref_at.fail
    ldr x0, [x28, #16]
    mov x1, x22
    call _pv_skip_ws
    add x3, x8, #3
    cmp x3, x22
    b.hi _pv_parse_xref_at.fail
    ldrb w14, [x8]
    cmp w14, #111
    b.ne _pv_parse_xref_at.fail
    add x8, x8, #3
    mov x0, x8
    mov x1, x22
    call _pv_skip_ws
    mov x23, x8    // dict_start
    mov x0, x23
    mov x1, x22
    call _pv_skip_value
    mov x24, x8    // dict_end

// Parse /W [w1 w2 w3]
    mov x0, x23
    mov x1, x24
    adrp x2, k_W
    add x2, x2, :lo12:k_W
    call _pv_dict_find
    cbz x8, _pv_parse_xref_at.fail
    mov x0, x8
    mov x1, x2
    call _pv_skip_ws
    ldrb w14, [x8]
    cmp w14, #91
    b.ne _pv_parse_xref_at.fail
    add x8, x8, #1
    mov x0, x8
// rsi still holds val_end (preserved by _pv_skip_ws)
    add x2, x28, #16
    str x1, [x28, #-8]!
    call _pv_parse_int
    ldr x1, [x28], #8
    str w8, [x28, #40]    // w1
    ldr x0, [x28, #16]
    add x2, x28, #16
    str x1, [x28, #-8]!
    call _pv_parse_int
    ldr x1, [x28], #8
    str w8, [x28, #44]    // w2
    ldr x0, [x28, #16]
    add x2, x28, #16
    str x1, [x28, #-8]!
    call _pv_parse_int
    ldr x1, [x28], #8
    str w8, [x28, #48]    // w3

// row_w = w1 + w2 + w3
    ldr w8, [x28, #40]
    ldr w15, [x28, #44]
    add w8, w8, w15
    ldr w15, [x28, #48]
    add w8, w8, w15
    cmp w8, #0
    b.le _pv_parse_xref_at.fail
    cmp w8, #24
    b.gt _pv_parse_xref_at.fail
    str w8, [x28, #52]    // row_w

// Decode stream
    mov x0, x23
    mov x1, x24
    mov x2, x22
    add x3, x28, #56    // data_len
    add x4, x28, #64    // data_cap
    call _pv_decode_stream
    cbz x8, _pv_parse_xref_at.fail
    str x8, [x28, #72]    // data_ptr

// Parse /Index [first count ...] or default [0 /Size]
    mov x0, x23
    mov x1, x24
    adrp x2, k_Index
    add x2, x2, :lo12:k_Index
    call _pv_dict_find
    cbnz x8, _pv_parse_xref_at.have_index

// Default: first=0, count=/Size
    mov x0, x23
    mov x1, x24
    adrp x2, k_Size
    add x2, x2, :lo12:k_Size
    call _pv_dict_find
    cbz x8, _pv_parse_xref_at.xstm_free
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    str xzr, [x28, #80]    // cur_data_off
    mov w19, #0    // first = 0
    mov x3, x8    // count = Size
    call _pv_parse_xref_at.process_xstm_range
    b _pv_parse_xref_at.xstm_free

_pv_parse_xref_at.have_index:
    str xzr, [x28, #80]    // cur_data_off
    str x2, [x28, #88]    // idx_end
    mov x0, x8
    mov x1, x2
    call _pv_skip_ws
    ldrb w14, [x8]
    cmp w14, #91
    b.ne _pv_parse_xref_at.xstm_free
    add x8, x8, #1
    str x8, [x28, #96]    // idx_cur
_pv_parse_xref_at.idx_lp:
    ldr x0, [x28, #96]
    ldr x1, [x28, #88]
    add x2, x28, #96
    call _pv_parse_int
    cbz w3, _pv_parse_xref_at.xstm_free
    mov x19, x8    // first
    ldr x0, [x28, #96]
    ldr x1, [x28, #88]
    add x2, x28, #96
    call _pv_parse_int
    cbz w3, _pv_parse_xref_at.xstm_free
    mov x3, x8    // count
    call _pv_parse_xref_at.process_xstm_range
    b _pv_parse_xref_at.idx_lp

_pv_parse_xref_at.xstm_free:
    ldr x0, [x28, #72]
    ldr x1, [x28, #64]
    cbz x1, _pv_parse_xref_at.read_trailer_keys
    call mem_free_pages

_pv_parse_xref_at.read_trailer_keys:
// Extract /Root if not yet found
    ldr x8, [x28]
    ldr w14, [x8]
    cbnz w14, _pv_parse_xref_at.chk_prev
    mov x0, x23
    mov x1, x24
    adrp x2, k_Root
    add x2, x2, :lo12:k_Root
    call _pv_dict_find
    cbz x8, _pv_parse_xref_at.chk_prev
    mov x0, x8
    mov x1, x2
    call _pv_check_ref
    cbz w8, _pv_parse_xref_at.chk_prev
    ldr x3, [x28]
    str w8, [x3]

_pv_parse_xref_at.chk_prev:
    mov x0, x23
    mov x1, x24
    adrp x2, k_Prev
    add x2, x2, :lo12:k_Prev
    call _pv_dict_find
    cbz x8, _pv_parse_xref_at.ok_ret
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    cbz w3, _pv_parse_xref_at.ok_ret
    ldr x3, [x28, #8]
    str x8, [x3]

_pv_parse_xref_at.ok_ret:
    mov w8, #0
    b _pv_parse_xref_at.ret
_pv_parse_xref_at.fail:
    mov w8, #-1
_pv_parse_xref_at.ret:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Local helper (shares _pv_parse_xref_at stack frame, rsp+8 adjusted by call):
// rbx = first_obj, rcx = count
_pv_parse_xref_at.process_xstm_range:
    stp x22, x21, [x28, #-16]!
    mov x21, x19    // obj_num
    mov x22, x3    // rem
_pv_parse_xref_at.xr_lp:
    cmp x22, #0
    b.le _pv_parse_xref_at.xr_done
    ldr x8, [x28, #104]    // cur_data_off
    ldrsw x2, [x28, #76]    // row_w
    add x4, x8, x2
    ldr x15, [x28, #80]    // data_len
    cmp x4, x15
    b.hi _pv_parse_xref_at.xr_done
    str x4, [x28, #104]

    ldr x5, [x28, #96]
    add x5, x5, x8    // row_ptr
// field 1 (type, defaults to 1 if w1==0)
    ldr w1, [x28, #64]    // w1
    cbnz w1, _pv_parse_xref_at.rd_f1
    mov w9, #1
    b _pv_parse_xref_at.rd_f2
_pv_parse_xref_at.rd_f1:
    mov x0, x5
    call _pv_read_be
    mov w9, w8    // type
    ldr w8, [x28, #64]
    add x5, x5, x8
_pv_parse_xref_at.rd_f2:
    mov x0, x5
    ldr w1, [x28, #68]    // w2
    call _pv_read_be
    mov x10, x8    // f2
    ldr w8, [x28, #68]
    add x5, x5, x8
    mov x0, x5
    ldr w1, [x28, #72]    // w3
    call _pv_read_be    // f3 in rax

    cmp x21, #1
    b.lt _pv_parse_xref_at.xr_next
    cmp x21, #8192    // cmp r12, PDFV_MAX_OBJS
    b.ge _pv_parse_xref_at.xr_next
    cmp w9, #1
    b.eq _pv_parse_xref_at.xr_store
    cmp w9, #2
    b.ne _pv_parse_xref_at.xr_next
_pv_parse_xref_at.xr_store:
    adrp x16, g_pv_xref_ptr
    ldr x2, [x16, :lo12:g_pv_xref_ptr]
    mov x4, x21
    lsl x4, x4, #4
    // cmp byte [rdx + r8 + XE_TYPE], 0
    add x16, x2, x4
    ldrb w14, [x16, #12]
    cbnz w14, _pv_parse_xref_at.xr_next
    str x10, [x2, x4]    // mov [rdx + r8 + XE_OFFSET], r11
    add x16, x2, x4    // mov [rdx + r8 + XE_GEN], eax
    str w8, [x16, #8]
    add x16, x2, x4    // mov [rdx + r8 + XE_TYPE], r10b
    strb w9, [x16, #12]
_pv_parse_xref_at.xr_next:
    add x21, x21, #1
    sub x22, x22, #1
    b _pv_parse_xref_at.xr_lp
_pv_parse_xref_at.xr_done:
    ldp x22, x21, [x28], #16
    return

// _pv_linear_scan(rdi=root_obj_out_ptr)
// Graceful fallback: scans whole PDF for "N G obj" and finds /Type /Catalog if root==0.
_pv_linear_scan:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24

    str x0, [x28, #16]    // root_obj_out_ptr
    adrp x16, g_pv_pdf_ptr
    ldr x21, [x16, :lo12:g_pv_pdf_ptr]
    mov x22, x21
    adrp x16, g_pv_pdf_len    // pdf_end
    ldr x15, [x16, :lo12:g_pv_pdf_len]
    add x22, x22, x15
    mov x19, x21    // cur

_pv_linear_scan.scan_lp:
    cmp x19, x22
    b.hs _pv_linear_scan.done
// Must be at start of file or right after CR/LF
    cmp x19, x21
    b.eq _pv_linear_scan.try_obj
    ldrb w14, [x19, #-1]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #10
    b.eq _pv_linear_scan.try_obj
    and w14, w8, #0xff
    cmp w14, #13
    b.ne _pv_linear_scan.adv

_pv_linear_scan.try_obj:
    ldrb w8, [x19]
    sub w8, w8, #48
    cmp w8, #9
    b.hi _pv_linear_scan.adv

    mov x0, x19
    mov x1, x22
    mov x2, x28
    call _pv_parse_int
    cbz w3, _pv_linear_scan.adv
    cmp x8, #1
    b.lt _pv_linear_scan.adv
    cmp x8, #8192    // cmp rax, PDFV_MAX_OBJS
    b.ge _pv_linear_scan.adv
    mov x23, x8    // obj_num

    ldr x0, [x28]
    mov x1, x22
    add x2, x28, #8
    call _pv_parse_int
    cbz w3, _pv_linear_scan.adv
    mov x24, x8    // gen

    ldr x0, [x28, #8]
    mov x1, x22
    call _pv_skip_ws
    add x3, x8, #3
    cmp x3, x22
    b.hi _pv_linear_scan.adv
    ldrb w14, [x8]
    cmp w14, #111
    b.ne _pv_linear_scan.adv
    ldrb w14, [x8, #1]
    cmp w14, #98
    b.ne _pv_linear_scan.adv
    ldrb w14, [x8, #2]
    cmp w14, #106
    b.ne _pv_linear_scan.adv
    add x8, x8, #3
    cmp x8, x22
    b.hs _pv_linear_scan.record
    ldrb w0, [x8]
    str x8, [x28, #-8]!
    call _pv_is_delim
    mov w3, w8
    ldr x8, [x28], #8
    cbz w3, _pv_linear_scan.adv

_pv_linear_scan.record:
    adrp x16, g_pv_xref_ptr
    ldr x2, [x16, :lo12:g_pv_xref_ptr]
    mov x3, x23
    lsl x3, x3, #4
    // cmp byte [rdx + rcx + XE_TYPE], 0
    add x16, x2, x3
    ldrb w14, [x16, #12]
    cbnz w14, _pv_linear_scan.chk_cat
    mov x4, x19
    sub x4, x4, x21
    str x4, [x2, x3]    // mov [rdx + rcx + XE_OFFSET], r8
    add x16, x2, x3    // mov [rdx + rcx + XE_GEN], r15d
    str w24, [x16, #8]
    mov w14, #1    // mov byte [rdx + rcx + XE_TYPE], 1
    add x16, x2, x3
    strb w14, [x16, #12]

_pv_linear_scan.chk_cat:
    ldr x2, [x28, #16]
    ldr w14, [x2]
    cbnz w14, _pv_linear_scan.skip_body
// Check if this object's dict has /Type /Catalog
    mov x0, x8
    mov x1, x22
    call _pv_skip_ws
    add x3, x8, #2
    cmp x3, x22
    b.hi _pv_linear_scan.skip_body
    ldrh w14, [x8]
    mov w13, #15420
    cmp w14, w13
    b.ne _pv_linear_scan.skip_body
    str x8, [x28, #-8]!
    mov x0, x8
    mov x1, x22
    call _pv_skip_value
    mov x1, x8
    ldr x0, [x28], #8
    adrp x2, k_Type
    add x2, x2, :lo12:k_Type
    call _pv_dict_find
    cbz x8, _pv_linear_scan.skip_body
    ldrb w14, [x8]
    cmp w14, #47
    b.ne _pv_linear_scan.skip_body
    add x8, x8, #1
    sub x2, x2, x8
    mov x0, x8
    mov x1, x2
    adrp x2, k_Catalog
    add x2, x2, :lo12:k_Catalog
    call _pv_name_eq
    cbz w8, _pv_linear_scan.skip_body
    ldr x2, [x28, #16]
    str w23, [x2]

_pv_linear_scan.skip_body:
    add x19, x19, #4
    b _pv_linear_scan.scan_lp
_pv_linear_scan.adv:
    add x19, x19, #1
    b _pv_linear_scan.scan_lp
_pv_linear_scan.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Section 5: Page Tree Traversal
// ============================================================================

// _pv_parse_rect4(rdi=arr_ptr, rsi=arr_end, rdx=out_4_f64_ptr) -> eax (1 ok, 0 fail)
_pv_parse_rect4:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #16
    mov x21, x1
    mov x22, x2
    call _pv_skip_ws
    cmp x8, x21
    b.hs _pv_parse_rect4.fail
    ldrb w14, [x8]
    cmp w14, #91
    b.ne _pv_parse_rect4.fail
    add x8, x8, #1
    mov x19, x8
    mov w3, #0
_pv_parse_rect4.lp:
    cmp w3, #4
    b.ge _pv_parse_rect4.ok
    str x3, [x28, #-8]!
    mov x0, x19
    mov x1, x21
    add x2, x28, #8
    call _pv_parse_num
    ldr x3, [x28], #8
    cbz w8, _pv_parse_rect4.fail
    str d0, [x22, x3, lsl #3]
    ldr x19, [x28]
    add w3, w3, #1
    b _pv_parse_rect4.lp
_pv_parse_rect4.ok:
    mov w8, #1
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
_pv_parse_rect4.fail:
    mov w8, #0
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// _pv_collect_pages(edi=obj_num, rsi=inh_mb_ptr, rdx=inh_res_ptr, rcx=inh_res_len,
//                   r8d=inh_res_obj, r9d=depth)
_pv_collect_pages:
    cmp w5, #16
    b.ge _pv_collect_pages.ret_early
    adrp x16, g_pv_page_count    // cmp dword [rel g_pv_page_count], PDFV_MAX_PAGES
    ldr w14, [x16, :lo12:g_pv_page_count]
    cmp w14, #256
    b.ge _pv_collect_pages.ret_early

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104

// Locals:
// [rsp+0..31]  = cur_mb[4] (f64)
// [rsp+32]     = cur_res_ptr
// [rsp+40]     = cur_res_len
// [rsp+48]     = cur_res_obj (u32)
// [rsp+52]     = depth (u32)
// [rsp+56]     = obj_num (u32)
// [rsp+64]     = dict_end
// [rsp+72]     = kids_cur
// [rsp+80]     = kids_end
    str w0, [x28, #56]
    str x2, [x28, #32]
    str x3, [x28, #40]
    str w4, [x28, #48]
    str w5, [x28, #52]

// Copy inherited MediaBox
    ldr d0, [x1]
    str d0, [x28]
    ldr d0, [x1, #8]
    str d0, [x28, #8]
    ldr d0, [x1, #16]
    str d0, [x28, #16]
    ldr d0, [x1, #24]
    str d0, [x28, #24]

// Resolve object
    add x1, x28, #64
    call _pv_resolve_obj
    cbz x8, _pv_collect_pages.done
    mov x21, x8    // dict_start
    ldr x22, [x28, #64]    // obj_end
    mov x0, x21
    mov x1, x22
    call _pv_skip_value
    mov x22, x8    // dict_end

// Override MediaBox if present
    mov x0, x21
    mov x1, x22
    adrp x2, k_MediaBox
    add x2, x2, :lo12:k_MediaBox
    call _pv_dict_find
    cbz x8, _pv_collect_pages.chk_crop
    mov x0, x8
    mov x1, x2
    add x2, x28, #88
    call _pv_resolve_val
    cbz x8, _pv_collect_pages.chk_crop
    mov x0, x8
    ldr x1, [x28, #88]
    mov x2, x28
    call _pv_parse_rect4

_pv_collect_pages.chk_crop:
    mov x0, x21
    mov x1, x22
    adrp x2, k_CropBox
    add x2, x2, :lo12:k_CropBox
    call _pv_dict_find
    cbz x8, _pv_collect_pages.chk_res
    mov x0, x8
    mov x1, x2
    add x2, x28, #88
    call _pv_resolve_val
    cbz x8, _pv_collect_pages.chk_res
    mov x0, x8
    ldr x1, [x28, #88]
    mov x2, x28
    call _pv_parse_rect4

_pv_collect_pages.chk_res:
    mov x0, x21
    mov x1, x22
    adrp x2, k_Resources
    add x2, x2, :lo12:k_Resources
    call _pv_dict_find
    cbz x8, _pv_collect_pages.chk_kids
    mov x23, x8
    mov x24, x2
    mov x0, x23
    mov x1, x24
    call _pv_check_ref
    cbz w8, _pv_collect_pages.res_inline
    str w8, [x28, #48]
    str xzr, [x28, #32]
    str xzr, [x28, #40]
    b _pv_collect_pages.chk_kids
_pv_collect_pages.res_inline:
    str wzr, [x28, #48]
    str x23, [x28, #32]
    sub x24, x24, x23
    str x24, [x28, #40]

_pv_collect_pages.chk_kids:
// Check if /Kids present (intermediate /Pages node)
    mov x0, x21
    mov x1, x22
    adrp x2, k_Kids
    add x2, x2, :lo12:k_Kids
    call _pv_dict_find
    cbz x8, _pv_collect_pages.leaf_page

    mov x0, x8
    mov x1, x2
    add x2, x28, #80
    call _pv_resolve_val
    cbz x8, _pv_collect_pages.done
    mov x0, x8
    ldr x1, [x28, #80]
    call _pv_skip_ws
    ldr x15, [x28, #80]
    cmp x8, x15
    b.hs _pv_collect_pages.done
    ldrb w14, [x8]
    cmp w14, #91
    b.ne _pv_collect_pages.done
    add x8, x8, #1
    str x8, [x28, #72]

_pv_collect_pages.kids_lp:
    adrp x16, g_pv_page_count    // cmp dword [rel g_pv_page_count], PDFV_MAX_PAGES
    ldr w14, [x16, :lo12:g_pv_page_count]
    cmp w14, #256
    b.ge _pv_collect_pages.done
    ldr x0, [x28, #72]
    ldr x1, [x28, #80]
    call _pv_skip_ws
    str x8, [x28, #72]
    ldr x15, [x28, #80]
    cmp x8, x15
    b.hs _pv_collect_pages.done
    ldrb w14, [x8]
    cmp w14, #93
    b.eq _pv_collect_pages.done

// Parse child ref N G R
    mov x0, x8
    ldr x1, [x28, #80]
    call _pv_skip_value
    mov x23, x8    // after_val
    ldr x0, [x28, #72]
    mov x1, x23
    call _pv_check_ref
    str x23, [x28, #72]
    cbz w8, _pv_collect_pages.kids_lp

    mov w0, w8
    mov x1, x28
    ldr x2, [x28, #32]
    ldr x3, [x28, #40]
    ldr w4, [x28, #48]
    ldr w5, [x28, #52]
    add w5, w5, #1
    call _pv_collect_pages
    b _pv_collect_pages.kids_lp

_pv_collect_pages.leaf_page:
    adrp x16, g_pv_page_count
    ldr w8, [x16, :lo12:g_pv_page_count]
    cmp w8, #256    // cmp eax, PDFV_MAX_PAGES
    b.ge _pv_collect_pages.done
    mov w3, w8
    add w8, w8, #1
    adrp x16, g_pv_page_count
    str w8, [x16, :lo12:g_pv_page_count]
    lsl x3, x3, #6    // * PG_SIZE (64)
    adrp x19, g_pv_pages
    add x19, x19, :lo12:g_pv_pages
    add x19, x19, x3

    ldr w8, [x28, #56]
    str w8, [x19]    // mov [rbx + PG_OBJ_NUM], eax
    ldr w8, [x28, #48]
    str w8, [x19, #4]    // mov [rbx + PG_RES_OBJ], eax
    ldr x8, [x28, #32]
    str x8, [x19, #8]    // mov [rbx + PG_RES_PTR], rax
    ldr x8, [x28, #40]
    str x8, [x19, #16]    // mov [rbx + PG_RES_LEN], rax
    ldr d0, [x28]
    str d0, [x19, #24]    // movsd [rbx + PG_MB_X0], xmm0
    ldr d0, [x28, #8]
    str d0, [x19, #32]    // movsd [rbx + PG_MB_Y0], xmm0
    ldr d0, [x28, #16]
    str d0, [x19, #40]    // movsd [rbx + PG_MB_X1], xmm0
    ldr d0, [x28, #24]
    str d0, [x19, #48]    // movsd [rbx + PG_MB_Y1], xmm0

_pv_collect_pages.done:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
_pv_collect_pages.ret_early:
    return

// ============================================================================
// Section 6: Matrix Math, Path Builder & Software Rasterizer
// ============================================================================

// _pv_cur_gs() -> rax = GState* (clobbers ONLY rax!)
_pv_cur_gs:
    adrp x16, g_pv_gdepth
    ldr w8, [x16, :lo12:g_pv_gdepth]
    mov w13, #96    // imul eax, GS_SIZE
    mul w8, w8, w13
    add x8, x8, #143360    // add rax, PVS_GSTACK
    adrp x16, g_pv_scratch
    ldr x15, [x16, :lo12:g_pv_scratch]
    add x8, x8, x15
    return

// _pv_mat_mul(rdi=A, rsi=B, rdx=OUT) -> OUT = A * B (all 6-double [a b c d e f])
// Safe if OUT aliases A or B.
_pv_mat_mul:
    sub x28, x28, #48
// a' = A.a*B.a + A.b*B.c
    ldr d0, [x0]
    ldr d16, [x1]
    fmul d0, d0, d16
    ldr d1, [x0, #8]
    ldr d16, [x1, #16]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x28]
// b' = A.a*B.b + A.b*B.d
    ldr d0, [x0]
    ldr d16, [x1, #8]
    fmul d0, d0, d16
    ldr d1, [x0, #8]
    ldr d16, [x1, #24]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x28, #8]
// c' = A.c*B.a + A.d*B.c
    ldr d0, [x0, #16]
    ldr d16, [x1]
    fmul d0, d0, d16
    ldr d1, [x0, #24]
    ldr d16, [x1, #16]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x28, #16]
// d' = A.c*B.b + A.d*B.d
    ldr d0, [x0, #16]
    ldr d16, [x1, #8]
    fmul d0, d0, d16
    ldr d1, [x0, #24]
    ldr d16, [x1, #24]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x28, #24]
// e' = A.e*B.a + A.f*B.c + B.e
    ldr d0, [x0, #32]
    ldr d16, [x1]
    fmul d0, d0, d16
    ldr d1, [x0, #40]
    ldr d16, [x1, #16]
    fmul d1, d1, d16
    fadd d0, d0, d1
    ldr d16, [x1, #32]
    fadd d0, d0, d16
    str d0, [x28, #32]
// f' = A.e*B.b + A.f*B.d + B.f
    ldr d0, [x0, #32]
    ldr d16, [x1, #8]
    fmul d0, d0, d16
    ldr d1, [x0, #40]
    ldr d16, [x1, #24]
    fmul d1, d1, d16
    fadd d0, d0, d1
    ldr d16, [x1, #40]
    fadd d0, d0, d16
    str d0, [x28, #40]

    ldr x8, [x28]
    str x8, [x2]
    ldr x8, [x28, #8]
    str x8, [x2, #8]
    ldr x8, [x28, #16]
    str x8, [x2, #16]
    ldr x8, [x28, #24]
    str x8, [x2, #24]
    ldr x8, [x28, #32]
    str x8, [x2, #32]
    ldr x8, [x28, #40]
    str x8, [x2, #40]
    add x28, x28, #48
    return

// _pv_xf_pt(xmm0=x, xmm1=y) -> xmm0=px, xmm1=py (transforms by current CTM)
_pv_xf_pt:
    call _pv_cur_gs    // rax = gs
    mov v2.d[0], v0.d[0]
    ldr d16, [x8]    // mulsd xmm2, [rax + GS_A]
    fmul d2, d2, d16
    mov v3.d[0], v1.d[0]
    ldr d16, [x8, #16]    // mulsd xmm3, [rax + GS_C]
    fmul d3, d3, d16
    fadd d2, d2, d3
    ldr d16, [x8, #32]    // addsd xmm2, [rax + GS_E]
    fadd d2, d2, d16

    ldr d16, [x8, #8]    // mulsd xmm0, [rax + GS_B]
    fmul d0, d0, d16
    ldr d16, [x8, #24]    // mulsd xmm1, [rax + GS_D]
    fmul d1, d1, d16
    fadd d0, d0, d1
    ldr d16, [x8, #40]    // addsd xmm0, [rax + GS_F]
    fadd d0, d0, d16
    mov v1.d[0], v0.d[0]
    mov v0.d[0], v2.d[0]
    return

// _pv_add_seg_user(xmm0=x0, xmm1=y0, xmm2=x1, xmm3=y1)
// Transforms endpoints through current CTM and appends to PVS_SEGS.
_pv_add_seg_user:
    adrp x16, g_pv_seg_cnt
    ldr w8, [x16, :lo12:g_pv_seg_cnt]
    cmp w8, #4096    // cmp eax, PDFV_MAX_SEGS
    b.ge _pv_add_seg_user.full
    sub x28, x28, #40
    str d2, [x28, #16]
    str d3, [x28, #24]
    call _pv_xf_pt
    str d0, [x28]
    str d1, [x28, #8]
    ldr d0, [x28, #16]
    ldr d1, [x28, #24]
    call _pv_xf_pt

    adrp x16, g_pv_seg_cnt
    ldr w3, [x16, :lo12:g_pv_seg_cnt]
    adrp x16, g_pv_seg_cnt
    ldr w14, [x16, :lo12:g_pv_seg_cnt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_seg_cnt]
    lsl x3, x3, #5    // * 32
    adrp x16, g_pv_scratch
    ldr x2, [x16, :lo12:g_pv_scratch]
    add x2, x2, x3    // lea rdx, [rdx + PVS_SEGS + rcx]
    ldr d2, [x28]
    str d2, [x2]
    ldr d2, [x28, #8]
    str d2, [x2, #8]
    str d0, [x2, #16]
    str d1, [x2, #24]
    add x28, x28, #40
_pv_add_seg_user.full:
    return

// _pv_cubic_flatten(xmm0=x1, xmm1=y1, xmm2=x2, xmm3=y2, xmm4=x3, xmm5=y3)
// Flattens cubic Bezier from (g_pv_cur_x, g_pv_cur_y) into PDFV_BEZIER_STEPS segments.
_pv_cubic_flatten:
    str x19, [x28, #-8]!
    sub x28, x28, #80
// Save control points P0..P3
    adrp x16, g_pv_cur_x
    ldr x8, [x16, :lo12:g_pv_cur_x]
    str x8, [x28]    // x0
    adrp x16, g_pv_cur_y
    ldr x8, [x16, :lo12:g_pv_cur_y]
    str x8, [x28, #8]    // y0
    str d0, [x28, #16]    // x1
    str d1, [x28, #24]    // y1
    str d2, [x28, #32]    // x2
    str d3, [x28, #40]    // y2
    str d4, [x28, #48]    // x3
    str d5, [x28, #56]    // y3
    ldr x8, [x28]
    str x8, [x28, #64]    // prev_x
    ldr x8, [x28, #8]
    str x8, [x28, #72]    // prev_y

    mov w19, #1
_pv_cubic_flatten.lp:
    cmp w19, #12    // cmp ebx, PDFV_BEZIER_STEPS
    b.gt _pv_cubic_flatten.done
    scvtf d6, w19
    adrp x16, pv_dinv12    // t
    ldr d16, [x16, :lo12:pv_dinv12]
    fmul d6, d6, d16
    adrp x16, pv_d1
    ldr d7, [x16, :lo12:pv_d1]
    fsub d7, d7, d6    // u = 1 - t

// B0 = u^3, B1 = 3*u^2*t, B2 = 3*u*t^2, B3 = t^3
    mov v8.d[0], v7.d[0]
    fmul d8, d8, d7    // u^2
    mov v9.d[0], v6.d[0]
    fmul d9, d9, d6    // t^2

    mov v10.d[0], v8.d[0]
    fmul d10, d10, d7    // B0 = u^3
    mov v11.d[0], v8.d[0]
    fmul d11, d11, d6
    adrp x16, pv_d3    // B1 = 3*u^2*t
    ldr d16, [x16, :lo12:pv_d3]
    fmul d11, d11, d16
    mov v12.d[0], v7.d[0]
    fmul d12, d12, d9
    adrp x16, pv_d3    // B2 = 3*u*t^2
    ldr d16, [x16, :lo12:pv_d3]
    fmul d12, d12, d16
    mov v13.d[0], v9.d[0]
    fmul d13, d13, d6    // B3 = t^3

// nx = B0*x0 + B1*x1 + B2*x2 + B3*x3
    mov v2.d[0], v10.d[0]
    ldr d16, [x28]
    fmul d2, d2, d16
    mov v0.d[0], v11.d[0]
    ldr d16, [x28, #16]
    fmul d0, d0, d16
    fadd d2, d2, d0
    mov v0.d[0], v12.d[0]
    ldr d16, [x28, #32]
    fmul d0, d0, d16
    fadd d2, d2, d0
    mov v0.d[0], v13.d[0]
    ldr d16, [x28, #48]
    fmul d0, d0, d16
    fadd d2, d2, d0

// ny = B0*y0 + B1*y1 + B2*y2 + B3*y3
    mov v3.d[0], v10.d[0]
    ldr d16, [x28, #8]
    fmul d3, d3, d16
    mov v0.d[0], v11.d[0]
    ldr d16, [x28, #24]
    fmul d0, d0, d16
    fadd d3, d3, d0
    mov v0.d[0], v12.d[0]
    ldr d16, [x28, #40]
    fmul d0, d0, d16
    fadd d3, d3, d0
    mov v0.d[0], v13.d[0]
    ldr d16, [x28, #56]
    fmul d0, d0, d16
    fadd d3, d3, d0

    ldr d0, [x28, #64]
    ldr d1, [x28, #72]
    str d2, [x28, #64]
    str d3, [x28, #72]
    call _pv_add_seg_user
    add w19, w19, #1
    b _pv_cubic_flatten.lp

_pv_cubic_flatten.done:
    ldr x8, [x28, #48]
    adrp x16, g_pv_cur_x
    str x8, [x16, :lo12:g_pv_cur_x]
    ldr x8, [x28, #56]
    adrp x16, g_pv_cur_y
    str x8, [x16, :lo12:g_pv_cur_y]
    add x28, x28, #80
    ldr x19, [x28], #8
    return

// _pv_close_subpath()
_pv_close_subpath:
    adrp x16, g_pv_has_cur
    ldr w14, [x16, :lo12:g_pv_has_cur]
    cbz w14, _pv_close_subpath.ret
    adrp x16, g_pv_cur_x
    ldr d0, [x16, :lo12:g_pv_cur_x]
    adrp x16, g_pv_cur_y
    ldr d1, [x16, :lo12:g_pv_cur_y]
    adrp x16, g_pv_sub_x
    ldr d2, [x16, :lo12:g_pv_sub_x]
    adrp x16, g_pv_sub_y
    ldr d3, [x16, :lo12:g_pv_sub_y]
    fcmp d0, d2
    b.vs .Lt1
    b.ne _pv_close_subpath.emit
.Lt1:
    fcmp d1, d3
    b.eq _pv_close_subpath.ret
    b.vs _pv_close_subpath.ret
_pv_close_subpath.emit:
    adrp x16, g_pv_cur_x
    str d2, [x16, :lo12:g_pv_cur_x]
    adrp x16, g_pv_cur_y
    str d3, [x16, :lo12:g_pv_cur_y]
    b _pv_add_seg_user
_pv_close_subpath.ret:
    return

// _pv_apply_pending_clip()
// If W/W* was set, intersects current GState clip rect with current path bbox.
_pv_apply_pending_clip:
    adrp x16, g_pv_pending_clip
    ldr w14, [x16, :lo12:g_pv_pending_clip]
    cbz w14, _pv_apply_pending_clip.ret
    adrp x16, g_pv_pending_clip
    str wzr, [x16, :lo12:g_pv_pending_clip]
    adrp x16, g_pv_seg_cnt
    ldr w3, [x16, :lo12:g_pv_seg_cnt]
    cmp w3, #0
    b.le _pv_apply_pending_clip.ret

    str x19, [x28, #-8]!
    adrp x16, g_pv_scratch
    ldr x2, [x16, :lo12:g_pv_scratch]
    // lea rdx, [rdx + PVS_SEGS]
    ldr d0, [x2]    // min_x
    ldr d1, [x2, #8]    // min_y
    mov v2.d[0], v0.d[0]    // max_x
    mov v3.d[0], v1.d[0]    // max_y
    mov w8, #0
_pv_apply_pending_clip.bb_lp:
    cmp w8, w3
    b.ge _pv_apply_pending_clip.bb_done
    mov x4, x8
    lsl x4, x4, #5
    ldr d16, [x2, x4]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    add x16, x2, x4
    ldr d16, [x16, #16]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    ldr d16, [x2, x4]
    fcmgt d17, d2, d16
    bsl v17.8b, v2.8b, v16.8b
    fmov d2, d17
    add x16, x2, x4
    ldr d16, [x16, #16]
    fcmgt d17, d2, d16
    bsl v17.8b, v2.8b, v16.8b
    fmov d2, d17
    add x16, x2, x4
    ldr d16, [x16, #8]
    fcmgt d17, d16, d1
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    add x16, x2, x4
    ldr d16, [x16, #24]
    fcmgt d17, d16, d1
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    add x16, x2, x4
    ldr d16, [x16, #8]
    fcmgt d17, d3, d16
    bsl v17.8b, v3.8b, v16.8b
    fmov d3, d17
    add x16, x2, x4
    ldr d16, [x16, #24]
    fcmgt d17, d3, d16
    bsl v17.8b, v3.8b, v16.8b
    fmov d3, d17
    add w8, w8, #1
    b _pv_apply_pending_clip.bb_lp
_pv_apply_pending_clip.bb_done:
    fmov x12, d0    // x0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w1, d0
    tbnz w12, #31, .Lt2
    mov w1, #0x80000000
.Lt2:
    fmov x12, d1    // y0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w2, d1
    tbnz w12, #31, .Lt3
    mov w2, #0x80000000
.Lt3:
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d2, d2, d16
    fmov x12, d2    // x1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w4, d2
    tbnz w12, #31, .Lt4
    mov w4, #0x80000000
.Lt4:
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d3, d3, d16
    fmov x12, d3    // y1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w5, d3
    tbnz w12, #31, .Lt5
    mov w5, #0x80000000
.Lt5:

    call _pv_cur_gs
    mov x19, x8
    mov w8, w1    // x0
    ldr w15, [x19, #76]    // cmp eax, [rbx + GS_CLIP_X0]
    cmp w8, w15
    ldr w14, [x19, #76]    // cmovl eax, [rbx + GS_CLIP_X0]
    csel w8, w14, w8, lt
    ldr w15, [x19, #80]    // cmp edx, [rbx + GS_CLIP_Y0]
    cmp w2, w15
    ldr w14, [x19, #80]    // cmovl edx, [rbx + GS_CLIP_Y0]
    csel w2, w14, w2, lt
    ldr w15, [x19, #84]    // cmp r8d, [rbx + GS_CLIP_X1]
    cmp w4, w15
    ldr w14, [x19, #84]    // cmovg r8d, [rbx + GS_CLIP_X1]
    csel w4, w14, w4, gt
    ldr w15, [x19, #88]    // cmp r9d, [rbx + GS_CLIP_Y1]
    cmp w5, w15
    ldr w14, [x19, #88]    // cmovg r9d, [rbx + GS_CLIP_Y1]
    csel w5, w14, w5, gt
    str w8, [x19, #76]    // mov [rbx + GS_CLIP_X0], eax
    str w2, [x19, #80]    // mov [rbx + GS_CLIP_Y0], edx
    str w4, [x19, #84]    // mov [rbx + GS_CLIP_X1], r8d
    str w5, [x19, #88]    // mov [rbx + GS_CLIP_Y1], r9d

    adrp x16, g_pv_fb
    ldr x0, [x16, :lo12:g_pv_fb]
    mov w1, w8
// edx = y0
    mov w3, w4
    sub w3, w3, w8
    sub w5, w5, w2
    mov w4, w5
    call fb_set_clip
    ldr x19, [x28], #8
_pv_apply_pending_clip.ret:
    return

// _pv_fill_path(edi=rule: 0=nonzero, 1=evenodd)
// Scanline polygon rasterizer for current PVS_SEGS using GS_FILL_COL.
_pv_fill_path:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40

    str w0, [x28]    // rule
    call _pv_close_subpath

    adrp x16, g_pv_seg_cnt
    ldr w3, [x16, :lo12:g_pv_seg_cnt]
    cmp w3, #0
    b.le _pv_fill_path.done

    call _pv_cur_gs
    mov x19, x8    // gs
    ldr w8, [x19, #48]    // mov eax, [rbx + GS_FILL_COL]
    str w8, [x28, #4]    // col
    ldr w8, [x19, #76]    // mov eax, [rbx + GS_CLIP_X0]
    str w8, [x28, #8]
    ldr w8, [x19, #80]    // mov eax, [rbx + GS_CLIP_Y0]
    str w8, [x28, #12]
    ldr w8, [x19, #84]    // mov eax, [rbx + GS_CLIP_X1]
    str w8, [x28, #16]
    ldr w8, [x19, #88]    // mov eax, [rbx + GS_CLIP_Y1]
    str w8, [x28, #20]

// Compute path Y bounds
    adrp x16, g_pv_scratch
    ldr x21, [x16, :lo12:g_pv_scratch]
    // lea r12, [r12 + PVS_SEGS]
    ldr d0, [x21, #8]    // min_y
    mov v1.d[0], v0.d[0]    // max_y
    mov w8, #0
_pv_fill_path.yb_lp:
    cmp w8, w3
    b.ge _pv_fill_path.yb_done
    mov x2, x8
    lsl x2, x2, #5
    add x16, x21, x2
    ldr d16, [x16, #8]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    add x16, x21, x2
    ldr d16, [x16, #24]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    add x16, x21, x2
    ldr d16, [x16, #8]
    fcmgt d17, d1, d16
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    add x16, x21, x2
    ldr d16, [x16, #24]
    fcmgt d17, d1, d16
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    add w8, w8, #1
    b _pv_fill_path.yb_lp
_pv_fill_path.yb_done:
    fmov x12, d0    // y_start
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w23, d0
    tbnz w12, #31, .Lt6
    mov w23, #0x80000000
.Lt6:
    adrp x16, pv_d1
    ldr d16, [x16, :lo12:pv_d1]
    fadd d1, d1, d16
    fmov x12, d1    // y_end
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w24, d1
    tbnz w12, #31, .Lt7
    mov w24, #0x80000000
.Lt7:
    ldr w15, [x28, #12]
    cmp w23, w15
    ldr w14, [x28, #12]
    csel w23, w14, w23, lt
    ldr w15, [x28, #20]
    cmp w24, w15
    ldr w14, [x28, #20]
    csel w24, w14, w24, gt
    cmp w23, w24
    b.ge _pv_fill_path.done

    adrp x16, g_pv_drawn_ops
    ldr w14, [x16, :lo12:g_pv_drawn_ops]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_drawn_ops]

    adrp x16, g_pv_fb
    ldr x19, [x16, :lo12:g_pv_fb]
    str x3, [x28, #24]    // seg_cnt

_pv_fill_path.scan_y:
    cmp w23, w24
    b.ge _pv_fill_path.done

    scvtf d6, w23
    adrp x16, pv_dhalf    // sy = py + 0.5
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d6, d6, d16

// Collect intersections
    adrp x16, g_pv_scratch
    ldr x4, [x16, :lo12:g_pv_scratch]
    add x5, x4, #131072    // lea r9, [r8 + PVS_ISECT_X]
    add x9, x4, #131072    // lea r10, [r8 + PVS_ISECT_DIR]
    add x9, x9, #2048
    mov w10, #0    // nisect = 0
    mov w3, #0    // i = 0
    ldr w2, [x28, #24]
_pv_fill_path.seg_lp:
    cmp w3, w2
    b.ge _pv_fill_path.sort_isects
    mov x8, x3
    lsl x8, x8, #5
    add x16, x21, x8    // y0
    ldr d0, [x16, #8]
    add x16, x21, x8    // y1
    ldr d1, [x16, #24]

// Check crossing: (y0 <= sy && y1 > sy) -> dir=+1; (y1 <= sy && y0 > sy) -> dir=-1
    mov w0, #0
    fcmp d0, d6
    b.gt _pv_fill_path.chk_down
    fcmp d1, d6
    b.le _pv_fill_path.next_seg
    mov w0, #1
    b _pv_fill_path.do_isect
_pv_fill_path.chk_down:
    fcmp d1, d6
    b.gt _pv_fill_path.next_seg
    mov w0, #-1
_pv_fill_path.do_isect:
    cmp w10, #256    // cmp r11d, PDFV_MAX_ISECTS
    b.ge _pv_fill_path.next_seg
// ix = x0 + (sy - y0) * (x1 - x0) / (y1 - y0)
    ldr d2, [x21, x8]    // x0
    add x16, x21, x8    // x1
    ldr d3, [x16, #16]
    fsub d3, d3, d2
    mov v4.d[0], v6.d[0]
    fsub d4, d4, d0
    fmul d3, d3, d4
    fsub d1, d1, d0
    fdiv d3, d3, d1
    fadd d2, d2, d3
    str d2, [x5, x10, lsl #3]
    str w0, [x9, x10, lsl #2]
    add w10, w10, #1
_pv_fill_path.next_seg:
    add w3, w3, #1
    b _pv_fill_path.seg_lp

_pv_fill_path.sort_isects:
    cmp w10, #2
    b.lt _pv_fill_path.next_y
// Insertion sort by X
    mov w3, #1
_pv_fill_path.ins_o:
    cmp w3, w10
    b.ge _pv_fill_path.fill_spans
    ldr d0, [x5, x3, lsl #3]
    ldr w1, [x9, x3, lsl #2]
    sub x2, x3, #1
_pv_fill_path.ins_i:
    cmp x2, #0
    b.mi _pv_fill_path.ins_put
    ldr d16, [x5, x2, lsl #3]
    fcmp d0, d16
    b.ge _pv_fill_path.ins_put
    ldr d1, [x5, x2, lsl #3]
    add x16, x5, x2, lsl #3
    str d1, [x16, #8]
    ldr w8, [x9, x2, lsl #2]
    add x16, x9, x2, lsl #2
    str w8, [x16, #4]
    sub x2, x2, #1
    b _pv_fill_path.ins_i
_pv_fill_path.ins_put:
    add x16, x5, x2, lsl #3
    str d0, [x16, #8]
    add x16, x9, x2, lsl #2
    str w1, [x16, #4]
    add x3, x3, #1
    b _pv_fill_path.ins_o

_pv_fill_path.fill_spans:
// Compute dst_row = fb->pixels + py * stride
    ldrsw x0, [x19, #24]    // movsxd rdi, dword [rbx + FB_STRIDE]
    sxtw x8, w23
    mul x0, x8, x0
    ldr x15, [x19]    // add rdi, [rbx + FB_PIXELS]
    add x0, x0, x15

    mov w3, #0    // i = 0
    mov w2, #0    // winding / parity
    ldr w4, [x28, #4]    // fill_col
_pv_fill_path.span_lp:
    add w8, w3, #1
    cmp w8, w10
    b.ge _pv_fill_path.next_y

    ldr w14, [x28]
    cbnz w14, _pv_fill_path.eo_rule
    ldr w15, [x9, x3, lsl #2]
    add w2, w2, w15
    cbz w2, _pv_fill_path.span_next
    b _pv_fill_path.draw_span
_pv_fill_path.eo_rule:
    eor w2, w2, #0x1
    cbz w2, _pv_fill_path.span_next

_pv_fill_path.draw_span:
    ldr d0, [x5, x3, lsl #3]
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d0, d0, d16
    fmov x12, d0    // x0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w1, d0
    tbnz w12, #31, .Lt8
    mov w1, #0x80000000
.Lt8:
    add x16, x5, x3, lsl #3
    ldr d1, [x16, #8]
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d1, d1, d16
    fmov x12, d1    // x1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d1
    tbnz w12, #31, .Lt9
    mov w8, #0x80000000
.Lt9:
    ldr w15, [x28, #8]
    cmp w1, w15
    ldr w14, [x28, #8]
    csel w1, w14, w1, lt
    ldr w15, [x28, #16]
    cmp w8, w15
    ldr w14, [x28, #16]
    csel w8, w14, w8, gt
    cmp w1, w8
    b.ge _pv_fill_path.span_next
_pv_fill_path.px_lp:
    str w4, [x0, x1, lsl #2]
    add w1, w1, #1
    cmp w1, w8
    b.lt _pv_fill_path.px_lp

_pv_fill_path.span_next:
    add w3, w3, #1
    b _pv_fill_path.span_lp

_pv_fill_path.next_y:
    add w23, w23, #1
    b _pv_fill_path.scan_y

_pv_fill_path.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// _pv_stroke_path()
// Strokes current PVS_SEGS with GS_STROKE_COL and scaled GS_LINE_W.
_pv_stroke_path:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40

    adrp x16, g_pv_seg_cnt
    ldr w8, [x16, :lo12:g_pv_seg_cnt]
    cmp w8, #0
    b.le _pv_stroke_path.done
    adrp x16, g_pv_drawn_ops
    ldr w14, [x16, :lo12:g_pv_drawn_ops]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_drawn_ops]

    call _pv_cur_gs
    mov x19, x8
    ldr w8, [x19, #52]    // mov eax, [rbx + GS_STROKE_COL]
    str w8, [x28]    // stroke_col

// Compute pixel stroke width = max(1, round(line_w * hypot(a, b)))
    ldr d0, [x19]    // movsd xmm0, [rbx + GS_A]
    fmul d0, d0, d0
    ldr d1, [x19, #8]    // movsd xmm1, [rbx + GS_B]
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    ldr d16, [x19, #56]    // mulsd xmm0, [rbx + GS_LINE_W]
    fmul d0, d0, d16
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt10
    mov w8, #0x80000000
.Lt10:
    cmp w8, #1
    b.ge _pv_stroke_path.sw_min
    mov w8, #1
_pv_stroke_path.sw_min:
    cmp w8, #24
    b.le _pv_stroke_path.sw_max
    mov w8, #24
_pv_stroke_path.sw_max:
    str w8, [x28, #4]    // sw
    mov w2, w8
    lsr w2, w2, #1
    str w2, [x28, #8]    // half_sw

    adrp x16, g_pv_scratch
    ldr x21, [x16, :lo12:g_pv_scratch]
    // lea r12, [r12 + PVS_SEGS]
    adrp x16, g_pv_seg_cnt
    ldr w22, [x16, :lo12:g_pv_seg_cnt]
    mov w23, #0    // seg idx

_pv_stroke_path.seg_lp:
    cmp w23, w22
    b.ge _pv_stroke_path.done
    mov x8, x23
    lsl x8, x8, #5
    ldr d0, [x21, x8]    // x0
    add x16, x21, x8    // y0
    ldr d1, [x16, #8]
    add x16, x21, x8    // x1
    ldr d2, [x16, #16]
    add x16, x21, x8    // y1
    ldr d3, [x16, #24]

    mov v4.d[0], v2.d[0]
    fsub d4, d4, d0    // dx
    mov v5.d[0], v3.d[0]
    fsub d5, d5, d1    // dy

// |dx| and |dy|
    fmov x12, d4
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d4
    tbnz w12, #31, .Lt11
    mov w8, #0x80000000
.Lt11:
    cmp w8, #0
    b.pl _pv_stroke_path.adx
    neg w8, w8
_pv_stroke_path.adx:
    fmov x12, d5
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d5
    tbnz w12, #31, .Lt12
    mov w3, #0x80000000
.Lt12:
    cmp w3, #0
    b.pl _pv_stroke_path.ady
    neg w3, w3
_pv_stroke_path.ady:
// Fast path for axis-aligned horizontal/vertical lines
    cbnz w3, _pv_stroke_path.chk_vert
// Horizontal line
    fcmgt d17, d2, d0
    bsl v17.8b, v0.8b, v2.8b
    fmov d0, d17
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w1, d0
    tbnz w12, #31, .Lt13
    mov w1, #0x80000000
.Lt13:
    fmov x12, d1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w2, d1
    tbnz w12, #31, .Lt14
    mov w2, #0x80000000
.Lt14:
    ldr w15, [x28, #8]
    sub w2, w2, w15
    add w3, w8, #1
    ldr w4, [x28, #4]
    adrp x16, g_pv_fb
    ldr x0, [x16, :lo12:g_pv_fb]
    ldr w5, [x28]
    call fb_fill_rect
    b _pv_stroke_path.next_seg

_pv_stroke_path.chk_vert:
    cbnz w8, _pv_stroke_path.diag
// Vertical line
    fcmgt d17, d3, d1
    bsl v17.8b, v1.8b, v3.8b
    fmov d1, d17
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w1, d0
    tbnz w12, #31, .Lt15
    mov w1, #0x80000000
.Lt15:
    ldr w15, [x28, #8]
    sub w1, w1, w15
    fmov x12, d1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w2, d1
    tbnz w12, #31, .Lt16
    mov w2, #0x80000000
.Lt16:
    mov w4, w3
    add w4, w4, #1
    ldr w3, [x28, #4]
    adrp x16, g_pv_fb
    ldr x0, [x16, :lo12:g_pv_fb]
    ldr w5, [x28]
    call fb_fill_rect
    b _pv_stroke_path.next_seg

_pv_stroke_path.diag:
// DDA steps = max(|dx|, |dy|), capped at 4096
    cmp w8, w3
    csel w8, w3, w8, lt
    cmp w8, #4096
    b.le _pv_stroke_path.st_ok
    mov w8, #4096
_pv_stroke_path.st_ok:
    mov w24, w8    // steps
    scvtf d6, w8
    fdiv d4, d4, d6    // step_x
    fdiv d5, d5, d6    // step_y
    str d0, [x28, #16]    // cur_x
    str d1, [x28, #24]    // cur_y
    str d4, [x28, #32]
// save step_y in xmm7? Wait, fb_fill_rect clobbers xmm0..xmm6! Save on stack!
    sub x28, x28, #16
    str d5, [x28]    // step_y
    mov w19, #0
_pv_stroke_path.dda_lp:
    cmp w19, w24
    b.gt _pv_stroke_path.dda_done
    ldr d0, [x28, #32]
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w1, d0
    tbnz w12, #31, .Lt17
    mov w1, #0x80000000
.Lt17:
    ldr w15, [x28, #24]
    sub w1, w1, w15
    ldr d1, [x28, #40]
    fmov x12, d1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w2, d1
    tbnz w12, #31, .Lt18
    mov w2, #0x80000000
.Lt18:
    ldr w15, [x28, #24]
    sub w2, w2, w15
    ldr w3, [x28, #20]
    mov w4, w3
    ldr w5, [x28, #16]
    adrp x16, g_pv_fb
    ldr x0, [x16, :lo12:g_pv_fb]
    call fb_fill_rect

    ldr d0, [x28, #32]
    ldr d16, [x28, #48]
    fadd d0, d0, d16
    str d0, [x28, #32]
    ldr d1, [x28, #40]
    ldr d16, [x28]
    fadd d1, d1, d16
    str d1, [x28, #40]
    add w19, w19, #1
    b _pv_stroke_path.dda_lp
_pv_stroke_path.dda_done:
    add x28, x28, #16

_pv_stroke_path.next_seg:
    add w23, w23, #1
    b _pv_stroke_path.seg_lp

_pv_stroke_path.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Section 7: PDF String Decoding, Font Style & Text Rendering
// ============================================================================

// _pv_hex_val(dil=ascii) -> eax (0..15 or -1)
_pv_hex_val:
    and w8, w0, #0xff
    and w14, w8, #0xff
    cmp w14, #48
    b.lo _pv_hex_val.no
    and w14, w8, #0xff
    cmp w14, #57
    b.ls _pv_hex_val.dig
    and w14, w8, #0xff
    cmp w14, #65
    b.lo _pv_hex_val.no
    and w14, w8, #0xff
    cmp w14, #70
    b.ls _pv_hex_val.up
    and w14, w8, #0xff
    cmp w14, #97
    b.lo _pv_hex_val.no
    and w14, w8, #0xff
    cmp w14, #102
    b.hi _pv_hex_val.no
    sub w8, w8, #87
    return
_pv_hex_val.up:
    sub w8, w8, #55
    return
_pv_hex_val.dig:
    sub w8, w8, #48
    return
_pv_hex_val.no:
    mov w8, #-1
    return

// _pv_emit_latin1_utf8(rdi=dst, rsi=dst_pos, rdx=dst_cap, cl=byte) -> rax=new_pos
_pv_emit_latin1_utf8:
    mov x8, x1
    and w14, w3, #0xff
    cmp w14, #32
    b.hs _pv_emit_latin1_utf8.chk_hi
// Keep tab as space, skip other control chars
    and w14, w3, #0xff
    cmp w14, #9
    b.ne _pv_emit_latin1_utf8.ret
    mov w14, #32
    bfi x3, x14, #0, #8
_pv_emit_latin1_utf8.chk_hi:
    and w14, w3, #0xff
    cmp w14, #128
    b.hs _pv_emit_latin1_utf8.utf2
    cmp x8, x2
    b.hs _pv_emit_latin1_utf8.ret
    strb w3, [x0, x8]
    add x8, x8, #1
    return
_pv_emit_latin1_utf8.utf2:
    add x4, x8, #2
    cmp x4, x2
    b.hi _pv_emit_latin1_utf8.ret
    and w5, w3, #0xff
    mov w9, w5
    lsr w9, w9, #6
    orr w9, w9, #0xc0
    strb w9, [x0, x8]
    and w5, w5, #0x3f
    orr w5, w5, #0x80
    add x16, x0, x8
    strb w5, [x16, #1]
    add x8, x8, #2
_pv_emit_latin1_utf8.ret:
    return

// _pv_decode_pdf_str(rdi=src, rsi=len, edx=is_hex, rcx=dst, r8=dst_cap) -> rax=out_len
// Unescapes literal (...) strings (incl. \n/\r/\t/\(/\)/\\/\ooo octal) and <hex> strings,
// outputting clean UTF-8.
_pv_decode_pdf_str:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov x21, x0    // src
    mov x22, x1    // len
    mov x23, x3    // dst
    mov x24, x4    // dst_cap
    mov w19, #0    // out_pos = 0
    mov w5, #0    // i = 0

    cbnz w2, _pv_decode_pdf_str.hex_mode

// --- Literal string mode ---
_pv_decode_pdf_str.lit_lp:
    cmp x5, x22
    b.hs _pv_decode_pdf_str.done
    ldrb w3, [x21, x5]
    add x5, x5, #1
    and w14, w3, #0xff
    cmp w14, #92
    b.ne _pv_decode_pdf_str.emit_c
    cmp x5, x22
    b.hs _pv_decode_pdf_str.done
    ldrb w3, [x21, x5]
    add x5, x5, #1
    and w14, w3, #0xff
    cmp w14, #110
    b.eq _pv_decode_pdf_str.esc_n
    and w14, w3, #0xff
    cmp w14, #114
    b.eq _pv_decode_pdf_str.esc_r
    and w14, w3, #0xff
    cmp w14, #116
    b.eq _pv_decode_pdf_str.esc_t
    and w14, w3, #0xff
    cmp w14, #98
    b.eq _pv_decode_pdf_str.lit_lp
    and w14, w3, #0xff
    cmp w14, #102
    b.eq _pv_decode_pdf_str.lit_lp
    and w14, w3, #0xff    // \<LF> line continuation
    cmp w14, #10
    b.eq _pv_decode_pdf_str.lit_lp
    and w14, w3, #0xff    // \<CR>[<LF>] line continuation
    cmp w14, #13
    b.ne _pv_decode_pdf_str.chk_oct
    cmp x5, x22
    b.hs _pv_decode_pdf_str.lit_lp
    ldrb w14, [x21, x5]
    cmp w14, #10
    b.ne _pv_decode_pdf_str.lit_lp
    add x5, x5, #1
    b _pv_decode_pdf_str.lit_lp
_pv_decode_pdf_str.esc_n:
    mov w14, #32
    bfi x3, x14, #0, #8
    b _pv_decode_pdf_str.emit_c
_pv_decode_pdf_str.esc_r:
    mov w14, #32
    bfi x3, x14, #0, #8
    b _pv_decode_pdf_str.emit_c
_pv_decode_pdf_str.esc_t:
    mov w14, #32
    bfi x3, x14, #0, #8
    b _pv_decode_pdf_str.emit_c
_pv_decode_pdf_str.chk_oct:
    and w14, w3, #0xff
    cmp w14, #48
    b.lo _pv_decode_pdf_str.emit_c
    and w14, w3, #0xff
    cmp w14, #55
    b.hi _pv_decode_pdf_str.emit_c
    sub w3, w3, #48    // first octal digit
// Up to 2 more octal digits
    mov w2, #2
_pv_decode_pdf_str.oct_lp:
    cmp x5, x22
    b.hs _pv_decode_pdf_str.emit_c
    ldrb w8, [x21, x5]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo _pv_decode_pdf_str.emit_c
    and w14, w8, #0xff
    cmp w14, #55
    b.hi _pv_decode_pdf_str.emit_c
    lsl w3, w3, #3
    sub w8, w8, #48
    orr w3, w3, w8
    add x5, x5, #1
    subs w2, w2, #1
    b.ne _pv_decode_pdf_str.oct_lp
_pv_decode_pdf_str.emit_c:
    mov x0, x23
    mov x1, x19
    mov x2, x24
    call _pv_emit_latin1_utf8
    mov x19, x8
    b _pv_decode_pdf_str.lit_lp

// --- Hex string mode ---
_pv_decode_pdf_str.hex_mode:
    mov w9, #-1    // pending high nibble
_pv_decode_pdf_str.hex_lp:
    cmp x5, x22
    b.hs _pv_decode_pdf_str.hex_tail
    ldrb w0, [x21, x5]
    add x5, x5, #1
    call _pv_hex_val
    cmp w8, #0
    b.mi _pv_decode_pdf_str.hex_lp
    cmp w9, #0
    b.pl _pv_decode_pdf_str.hex_lo
    mov w9, w8
    b _pv_decode_pdf_str.hex_lp
_pv_decode_pdf_str.hex_lo:
    lsl w9, w9, #4
    orr w8, w8, w9
    mov w9, #-1
    mov w3, w8
    mov x0, x23
    mov x1, x19
    mov x2, x24
    call _pv_emit_latin1_utf8
    mov x19, x8
    b _pv_decode_pdf_str.hex_lp
_pv_decode_pdf_str.hex_tail:
    cmp w9, #0
    b.mi _pv_decode_pdf_str.done
    lsl w9, w9, #4
    mov w3, w9
    mov x0, x23
    mov x1, x19
    mov x2, x24
    call _pv_emit_latin1_utf8
    mov x19, x8

_pv_decode_pdf_str.done:
    mov x8, x19
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// _pv_resolve_font_style(rdi=font_name_ptr, rsi=font_name_len) -> eax=style_flags
// Looks up /Resources -> /Font -> /name -> /BaseFont to detect Bold / Mono / Italic.
_pv_resolve_font_style:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88

    mov x21, x0    // font_name
    mov x22, x1    // font_name_len
    mov w23, #0    // style = 0

// Copy font_name to NUL-terminated buffer [rsp..rsp+63]
    mov x3, x22
    cmp x3, #62
    b.ls _pv_resolve_font_style.n_ok
    mov w3, #62
_pv_resolve_font_style.n_ok:
    mov x0, x28
    mov x1, x21
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    strb wzr, [x28, x3]

// Check page /Resources -> /Font -> /name -> /BaseFont
    adrp x16, g_pv_res_ptr
    ldr x0, [x16, :lo12:g_pv_res_ptr]
    adrp x16, g_pv_res_end
    ldr x1, [x16, :lo12:g_pv_res_end]
    cbz x0, _pv_resolve_font_style.check_str
    adrp x2, k_Font
    add x2, x2, :lo12:k_Font
    call _pv_dict_find
    cbz x8, _pv_resolve_font_style.check_str
    mov x0, x8
    mov x1, x2
    add x2, x28, #64
    call _pv_resolve_val
    cbz x8, _pv_resolve_font_style.check_str
    mov x0, x8
    ldr x1, [x28, #64]
    mov x2, x28    // font_name cstr
    call _pv_dict_find
    cbz x8, _pv_resolve_font_style.check_str
    mov x0, x8
    mov x1, x2
    add x2, x28, #64
    call _pv_resolve_val
    cbz x8, _pv_resolve_font_style.check_str
    mov x0, x8
    ldr x1, [x28, #64]
    adrp x2, k_BaseFont
    add x2, x2, :lo12:k_BaseFont
    call _pv_dict_find
    cbz x8, _pv_resolve_font_style.check_str
// Use BaseFont name for style detection!
    mov x21, x8
    mov x22, x2
    sub x22, x22, x8

_pv_resolve_font_style.check_str:
    mov x0, x21
    mov x1, x22
    adrp x2, k_Bold
    add x2, x2, :lo12:k_Bold
    call _pv_substr_ci
    cbnz w8, _pv_resolve_font_style.set_bold
    mov x0, x21
    mov x1, x22
    adrp x2, k_Black
    add x2, x2, :lo12:k_Black
    call _pv_substr_ci
    cbnz w8, _pv_resolve_font_style.set_bold
    mov x0, x21
    mov x1, x22
    adrp x2, k_Heavy
    add x2, x2, :lo12:k_Heavy
    call _pv_substr_ci
    cbz w8, _pv_resolve_font_style.chk_mono
_pv_resolve_font_style.set_bold:
    orr w23, w23, #0x1

_pv_resolve_font_style.chk_mono:
    mov x0, x21
    mov x1, x22
    adrp x2, k_Courier
    add x2, x2, :lo12:k_Courier
    call _pv_substr_ci
    cbnz w8, _pv_resolve_font_style.set_mono
    mov x0, x21
    mov x1, x22
    adrp x2, k_Mono
    add x2, x2, :lo12:k_Mono
    call _pv_substr_ci
    cbz w8, _pv_resolve_font_style.chk_ital
_pv_resolve_font_style.set_mono:
    orr w23, w23, #0x2

_pv_resolve_font_style.chk_ital:
    mov x0, x21
    mov x1, x22
    adrp x2, k_Italic
    add x2, x2, :lo12:k_Italic
    call _pv_substr_ci
    cbnz w8, _pv_resolve_font_style.set_ital
    mov x0, x21
    mov x1, x22
    adrp x2, k_Oblique
    add x2, x2, :lo12:k_Oblique
    call _pv_substr_ci
    cbz w8, _pv_resolve_font_style.done
_pv_resolve_font_style.set_ital:
    orr w23, w23, #0x4

_pv_resolve_font_style.done:
    mov w8, w23
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// _pv_render_text_str(rdi=raw_str, rsi=raw_len, edx=is_hex)
// Decodes PDF string and renders at TM * CTM via fb_draw_text_styled, advancing TM.
_pv_render_text_str:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #72

// Decode into PVS_TEXT_BUF
    adrp x16, g_pv_scratch
    ldr x3, [x16, :lo12:g_pv_scratch]
    add x3, x3, #135168    // add rcx, PVS_TEXT_BUF
    mov w4, #8190
    call _pv_decode_pdf_str
    cmp x8, #0
    b.le _pv_render_text_str.done
    mov x21, x8    // utf8_len
    adrp x16, g_pv_scratch
    ldr x22, [x16, :lo12:g_pv_scratch]
    add x22, x22, #135168    // add r13, PVS_TEXT_BUF  ; utf8_ptr

// Compute combined matrix T = TM * CTM at [rsp+0..47]
    call _pv_cur_gs
    mov x19, x8    // gs
    adrp x0, g_pv_tm
    add x0, x0, :lo12:g_pv_tm
    mov x1, x19
    mov x2, x28
    call _pv_mat_mul

// Effective pixel height = fabs(GS_FONT_SIZE) * hypot(T.c, T.d)
    ldr d0, [x28, #16]    // T.c
    fmul d0, d0, d0
    ldr d1, [x28, #24]    // T.d
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0    // scale_y
    ldr d2, [x19, #64]    // movsd xmm2, [rbx + GS_FONT_SIZE]
    adrp x16, pv_d0
    ldr d16, [x16, :lo12:pv_d0]
    fcmp d2, d16
    b.ge _pv_render_text_str.fs_pos
    adrp x16, pv_dneg1
    ldr d16, [x16, :lo12:pv_dneg1]
    fmul d2, d2, d16
_pv_render_text_str.fs_pos:
    adrp x16, pv_deps
    ldr d16, [x16, :lo12:pv_deps]
    fcmp d2, d16
    b.gt _pv_render_text_str.fs_nz
    adrp x16, pv_d1
    ldr d2, [x16, :lo12:pv_d1]
_pv_render_text_str.fs_nz:
    fmul d0, d0, d2
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d0, d0, d16
    fmov x12, d0    // px_size
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w23, d0
    tbnz w12, #31, .Lt19
    mov w23, #0x80000000
.Lt19:
    cmp w23, #6
    b.ge _pv_render_text_str.px_min
    mov w23, #6
_pv_render_text_str.px_min:
    cmp w23, #120
    b.le _pv_render_text_str.px_max
    mov w23, #120
_pv_render_text_str.px_max:

// Baseline origin in fb: (T.e, T.f); draw top y = round(T.f - px_size * 0.80)
    ldr d0, [x28, #32]    // T.e
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d0, d0, d16
    fmov x12, d0    // draw_x
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w1, d0
    tbnz w12, #31, .Lt20
    mov w1, #0x80000000
.Lt20:

    scvtf d1, w23
    adrp x16, pv_dascent
    ldr d16, [x16, :lo12:pv_dascent]
    fmul d1, d1, d16
    ldr d2, [x28, #40]    // T.f
    fsub d2, d2, d1
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d2, d2, d16
    fmov x12, d2    // draw_y
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w2, d2
    tbnz w12, #31, .Lt21
    mov w2, #0x80000000
.Lt21:

// Render text via fb_draw_text_styled
    adrp x16, g_pv_fb
    ldr x0, [x16, :lo12:g_pv_fb]
    mov x3, x22
    mov x4, x21
    ldr w5, [x19, #48]    // mov r9d, [rbx + GS_FILL_COL]
    ldr w8, [x19, #72]    // mov eax, [rbx + GS_FONT_STYLE]
    sub x28, x28, #16
    str w23, [x28]    // px_size
    str w8, [x28, #8]    // style_flags
    call fb_draw_text_styled
    add x28, x28, #16

    adrp x16, g_pv_drawn_ops
    ldr w14, [x16, :lo12:g_pv_drawn_ops]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_drawn_ops]

// Advance TM.e by adv_px / hypot(CTM.a, CTM.b)
    cmp w8, #0
    b.le _pv_render_text_str.done
    scvtf d0, w8    // adv_px
    ldr d1, [x19]    // movsd xmm1, [rbx + GS_A]
    fmul d1, d1, d1
    ldr d2, [x19, #8]    // movsd xmm2, [rbx + GS_B]
    fmul d2, d2, d2
    fadd d1, d1, d2
    fsqrt d1, d1
    adrp x16, pv_deps
    ldr d16, [x16, :lo12:pv_deps]
    fcmp d1, d16
    b.le _pv_render_text_str.done
    fdiv d0, d0, d1
    adrp x16, g_pv_tm+32
    ldr d16, [x16, :lo12:g_pv_tm+32]
    fadd d0, d0, d16
    adrp x16, g_pv_tm+32
    str d0, [x16, :lo12:g_pv_tm+32]

_pv_render_text_str.done:
    add x28, x28, #72
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Section 8: Image & Form XObject Rendering (Do)
// ============================================================================

// _pv_render_xobject(rdi=name_ptr, rsi=name_len)
_pv_render_xobject:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #168

// Copy name to NUL-terminated buffer [rsp..rsp+63]
    mov x3, x1
    cmp x3, #62
    b.ls _pv_render_xobject.n_ok
    mov w3, #62
_pv_render_xobject.n_ok:
    mov x21, x0
    mov x0, x28
    mov x1, x21
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    strb wzr, [x28, x3]

// Look up /Resources -> /XObject -> /name
    adrp x16, g_pv_res_ptr
    ldr x0, [x16, :lo12:g_pv_res_ptr]
    adrp x16, g_pv_res_end
    ldr x1, [x16, :lo12:g_pv_res_end]
    cbz x0, _pv_render_xobject.done
    adrp x2, k_XObject
    add x2, x2, :lo12:k_XObject
    call _pv_dict_find
    cbz x8, _pv_render_xobject.done
    mov x0, x8
    mov x1, x2
    add x2, x28, #64
    call _pv_resolve_val
    cbz x8, _pv_render_xobject.done
    mov x0, x8
    ldr x1, [x28, #64]
    mov x2, x28
    call _pv_dict_find
    cbz x8, _pv_render_xobject.done
    mov x0, x8
    mov x1, x2
    add x2, x28, #64    // obj_end
    call _pv_resolve_val
    cbz x8, _pv_render_xobject.done

    mov x21, x8    // xobj dict_start
    ldr x23, [x28, #64]    // obj_end
    mov x0, x21
    mov x1, x23
    call _pv_skip_value
    mov x22, x8    // xobj dict_end

// Check /Subtype
    mov x0, x21
    mov x1, x22
    adrp x2, k_Subtype
    add x2, x2, :lo12:k_Subtype
    call _pv_dict_find
    cbz x8, _pv_render_xobject.done
    ldrb w14, [x8]
    cmp w14, #47
    b.ne _pv_render_xobject.done
    add x8, x8, #1
    sub x2, x2, x8
    str x8, [x28, #72]
    str x2, [x28, #80]

    mov x0, x8
    mov x1, x2
    adrp x2, k_Image
    add x2, x2, :lo12:k_Image
    call _pv_name_eq
    cbnz w8, _pv_render_xobject.do_image

    ldr x0, [x28, #72]
    ldr x1, [x28, #80]
    adrp x2, k_Form
    add x2, x2, :lo12:k_Form
    call _pv_name_eq
    cbz w8, _pv_render_xobject.done

// --- Form XObject ---
    adrp x16, g_pv_form_depth
    ldr w14, [x16, :lo12:g_pv_form_depth]
    cmp w14, #4
    b.ge _pv_render_xobject.done
    adrp x16, g_pv_form_depth
    ldr w14, [x16, :lo12:g_pv_form_depth]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_form_depth]
// Save GState (push q)
    call _pv_op_q
// Decode form stream
    mov x0, x21
    mov x1, x22
    mov x2, x23
    add x3, x28, #88    // flen
    add x4, x28, #96    // fcap
    call _pv_decode_stream
    cbz x8, _pv_render_xobject.form_pop
    str x8, [x28, #104]
// Apply optional /Matrix
    mov x0, x21
    mov x1, x22
    adrp x2, k_Matrix
    add x2, x2, :lo12:k_Matrix
    call _pv_dict_find
    cbz x8, _pv_render_xobject.form_run
// Parse 6 numbers into [rsp+112..159]
    mov x0, x8
    mov x1, x2
    call _pv_skip_ws
    ldrb w14, [x8]
    cmp w14, #91
    b.ne _pv_render_xobject.form_run
    add x8, x8, #1
    mov x19, x8
    mov w3, #0
_pv_render_xobject.fm_lp:
    cmp w3, #6
    b.ge _pv_render_xobject.fm_mul
    str x3, [x28, #-8]!
    mov x0, x19
    mov x1, x22
    add x2, x28, #80
    call _pv_parse_num
    ldr x3, [x28], #8
    cbz w8, _pv_render_xobject.form_run
    add x16, x28, x3, lsl #3
    str d0, [x16, #112]
    ldr x19, [x28, #72]
    add w3, w3, #1
    b _pv_render_xobject.fm_lp
_pv_render_xobject.fm_mul:
    call _pv_cur_gs
    add x0, x28, #112
    mov x1, x8
    mov x2, x8
    call _pv_mat_mul
_pv_render_xobject.form_run:
    ldr x0, [x28, #104]
    ldr x1, [x28, #88]
    call _pv_exec_stream
    ldr x0, [x28, #104]
    ldr x1, [x28, #96]
    cbz x1, _pv_render_xobject.form_pop
    call mem_free_pages
_pv_render_xobject.form_pop:
    call _pv_op_Q
    adrp x16, g_pv_form_depth
    ldr w14, [x16, :lo12:g_pv_form_depth]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_pv_form_depth]
    b _pv_render_xobject.done

// --- Image XObject ---
_pv_render_xobject.do_image:
// Compute destination box by transforming unit square corners (0,0),(1,0),(0,1),(1,1)
    movi v0.2d, #0
    movi v1.2d, #0
    call _pv_xf_pt
    str d0, [x28, #112]    // min_x
    str d1, [x28, #120]    // min_y
    str d0, [x28, #128]    // max_x
    str d1, [x28, #136]    // max_y

    adrp x16, pv_d1
    ldr d0, [x16, :lo12:pv_d1]
    movi v1.2d, #0
    call _pv_xf_pt
    ldr d16, [x28, #112]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x28, #112]
    ldr d16, [x28, #120]
    fcmgt d17, d16, d1
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    str d1, [x28, #120]
    adrp x16, pv_d1
    ldr d0, [x16, :lo12:pv_d1]
    movi v1.2d, #0
    call _pv_xf_pt
    ldr d16, [x28, #128]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x28, #128]
    ldr d16, [x28, #136]
    fcmgt d17, d1, d16
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    str d1, [x28, #136]

    movi v0.2d, #0
    adrp x16, pv_d1
    ldr d1, [x16, :lo12:pv_d1]
    call _pv_xf_pt
    ldr d16, [x28, #112]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x28, #112]
    ldr d16, [x28, #120]
    fcmgt d17, d16, d1
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    str d1, [x28, #120]
    movi v0.2d, #0
    adrp x16, pv_d1
    ldr d1, [x16, :lo12:pv_d1]
    call _pv_xf_pt
    ldr d16, [x28, #128]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x28, #128]
    ldr d16, [x28, #136]
    fcmgt d17, d1, d16
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    str d1, [x28, #136]

    adrp x16, pv_d1
    ldr d0, [x16, :lo12:pv_d1]
    adrp x16, pv_d1
    ldr d1, [x16, :lo12:pv_d1]
    call _pv_xf_pt
    ldr d16, [x28, #112]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x28, #112]
    ldr d16, [x28, #120]
    fcmgt d17, d16, d1
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    str d1, [x28, #120]
    adrp x16, pv_d1
    ldr d0, [x16, :lo12:pv_d1]
    adrp x16, pv_d1
    ldr d1, [x16, :lo12:pv_d1]
    call _pv_xf_pt
    ldr d16, [x28, #128]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x28, #128]
    ldr d16, [x28, #136]
    fcmgt d17, d1, d16
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    str d1, [x28, #136]

    ldr d0, [x28, #112]
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt22
    mov w8, #0x80000000
.Lt22:
    str w8, [x28, #144]    // dst_x
    ldr d1, [x28, #120]
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d1, d1, d16
    fmov x12, d1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w2, d1
    tbnz w12, #31, .Lt23
    mov w2, #0x80000000
.Lt23:
    str w2, [x28, #148]    // dst_y
    ldr d2, [x28, #128]
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d2, d2, d16
    fmov x12, d2
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d2
    tbnz w12, #31, .Lt24
    mov w3, #0x80000000
.Lt24:
    sub w3, w3, w8
    str w3, [x28, #152]    // dst_w
    ldr d3, [x28, #136]
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d3, d3, d16
    fmov x12, d3
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w4, d3
    tbnz w12, #31, .Lt25
    mov w4, #0x80000000
.Lt25:
    sub w4, w4, w2
    str w4, [x28, #156]    // dst_h
    cmp w3, #0
    b.le _pv_render_xobject.done
    cmp w4, #0
    b.le _pv_render_xobject.done

// Check if /Filter is DCTDecode (JPEG)
    mov x0, x21
    mov x1, x22
    adrp x2, k_DCTDecode
    add x2, x2, :lo12:k_DCTDecode
    adrp x3, k_DCT
    add x3, x3, :lo12:k_DCT
    call _pv_dict_has_filter
    cbnz w8, _pv_render_xobject.img_jpeg

// --- FlateDecode or Uncompressed RGB / Gray / CMYK Image ---
    mov x0, x21
    mov x1, x22
    adrp x2, k_Width
    add x2, x2, :lo12:k_Width
    call _pv_dict_find
    cbz x8, _pv_render_xobject.done
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    str w8, [x28, #72]    // iw
    cmp w8, #1
    b.lt _pv_render_xobject.done
    cmp w8, #4096
    b.gt _pv_render_xobject.done

    mov x0, x21
    mov x1, x22
    adrp x2, k_Height
    add x2, x2, :lo12:k_Height
    call _pv_dict_find
    cbz x8, _pv_render_xobject.done
    mov x0, x8
    mov x1, x2
    mov w2, #0
    call _pv_parse_int
    str w8, [x28, #76]    // ih
    cmp w8, #1
    b.lt _pv_render_xobject.done
    cmp w8, #4096
    b.gt _pv_render_xobject.done

// Determine channels from /ColorSpace (default 3=RGB; 1=Gray; 4=CMYK)
    mov w14, #3
    str w14, [x28, #80]
    mov x0, x21
    mov x1, x22
    adrp x2, k_ColorSpace
    add x2, x2, :lo12:k_ColorSpace
    call _pv_dict_find
    cbz x8, _pv_render_xobject.cs_ok
    mov x19, x8
    mov x24, x2
    sub x24, x24, x19
    mov x0, x19
    mov x1, x24
    adrp x2, k_DeviceGray
    add x2, x2, :lo12:k_DeviceGray
    call _pv_substr_ci
    cbnz w8, _pv_render_xobject.cs_gray
    mov x0, x19
    mov x1, x24
    adrp x2, k_DeviceCMYK
    add x2, x2, :lo12:k_DeviceCMYK
    call _pv_substr_ci
    cbnz w8, _pv_render_xobject.cs_cmyk
    b _pv_render_xobject.cs_ok
_pv_render_xobject.cs_gray:
    mov w14, #1
    str w14, [x28, #80]
    b _pv_render_xobject.cs_ok
_pv_render_xobject.cs_cmyk:
    mov w14, #4
    str w14, [x28, #80]
_pv_render_xobject.cs_ok:

// Decode stream
    mov x0, x21
    mov x1, x22
    mov x2, x23
    add x3, x28, #88    // slen
    add x4, x28, #96    // scap
    call _pv_decode_stream
    cbz x8, _pv_render_xobject.done
    str x8, [x28, #104]    // sptr

// Allocate BGRA buffer iw * ih * 4
    ldr w3, [x28, #76]
    ldr w8, [x28, #72]
    mul x8, x3, x8
    mov x24, x8    // npixels
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #64]    // bgra_cap
    mov x0, x8
    call mem_alloc_pages
    cbz x8, _pv_render_xobject.raw_free_s
    mov x19, x8    // bgra_ptr

// Convert raw pixels -> BGRA
    ldr x1, [x28, #104]    // src
    ldr x4, [x28, #88]    // slen
    ldr w2, [x28, #80]    // nch
    mov w3, #0    // px_idx
    mov w5, #0    // src_off
_pv_render_xobject.conv_lp:
    cmp x3, x24
    b.hs _pv_render_xobject.conv_done
    add x9, x5, x2
    cmp x9, x4
    b.hi _pv_render_xobject.conv_done
    cmp w2, #1
    b.eq _pv_render_xobject.c_gray
    cmp w2, #4
    b.eq _pv_render_xobject.c_cmyk
// RGB (3 bytes)
    ldrb w8, [x1, x5]    // R
    lsl w8, w8, #16
    add x16, x1, x5    // G
    ldrb w10, [x16, #1]
    lsl w10, w10, #8
    orr w8, w8, w10
    add x16, x1, x5    // B
    ldrb w10, [x16, #2]
    orr w8, w8, w10
    orr w8, w8, #0xff000000
    b _pv_render_xobject.c_put
_pv_render_xobject.c_gray:
    ldrb w8, [x1, x5]
    mov w10, w8
    lsl w10, w10, #8
    orr w8, w8, w10
    lsl w10, w10, #8
    orr w8, w8, w10
    orr w8, w8, #0xff000000
    b _pv_render_xobject.c_put
_pv_render_xobject.c_cmyk:
// R = (255-C)*(255-K)/255, etc.
    add x16, x1, x5
    ldrb w8, [x16, #3]
    mov w10, #255
    sub w10, w10, w8    // 255 - K
    ldrb w8, [x1, x5]
    mov w0, #255
    sub w0, w0, w8
    mul w0, w10, w0
    lsr w0, w0, #8    // R
    lsl w0, w0, #16
    add x16, x1, x5
    ldrb w8, [x16, #1]
    mov w9, #255
    sub w9, w9, w8
    mul w9, w10, w9
    lsr w9, w9, #8    // G
    lsl w9, w9, #8
    orr w0, w0, w9
    add x16, x1, x5
    ldrb w8, [x16, #2]
    mov w9, #255
    sub w9, w9, w8
    mul w9, w10, w9
    lsr w9, w9, #8    // B
    orr w0, w0, w9
    orr w0, w0, #0xff000000
    mov w8, w0
_pv_render_xobject.c_put:
    str w8, [x19, x3, lsl #2]
    add x5, x5, x2
    add x3, x3, #1
    b _pv_render_xobject.conv_lp

_pv_render_xobject.conv_done:
// Blit BGRA image into destination rectangle
    adrp x16, g_pv_fb
    ldr x0, [x16, :lo12:g_pv_fb]
    ldr w1, [x28, #144]
    ldr w2, [x28, #148]
    ldr w3, [x28, #152]
    ldr w4, [x28, #156]
    mov x5, x19
    ldr w8, [x28, #72]
    ldr w9, [x28, #76]
    sub x28, x28, #16
    str w8, [x28]
    str w9, [x28, #8]
    call fb_blit_image_scaled
    add x28, x28, #16

    adrp x16, g_pv_drawn_imgs
    ldr w14, [x16, :lo12:g_pv_drawn_imgs]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_drawn_imgs]
    adrp x16, g_pv_drawn_ops
    ldr w14, [x16, :lo12:g_pv_drawn_ops]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_drawn_ops]

    mov x0, x19
    ldr x1, [x28, #64]
    call mem_free_pages

_pv_render_xobject.raw_free_s:
    ldr x0, [x28, #104]
    ldr x1, [x28, #96]
    cbz x1, _pv_render_xobject.done
    call mem_free_pages
    b _pv_render_xobject.done

_pv_render_xobject.img_jpeg:
    mov x0, x21
    mov x1, x22
    mov x2, x23
    add x3, x28, #88    // raw_len
    call _pv_get_raw_stream
    cbz x8, _pv_render_xobject.done
    mov x0, x8    // jpeg_data
    ldr x1, [x28, #88]    // jpeg_len
    add x2, x28, #96    // &pixels
    add x3, x28, #72    // &iw
    add x4, x28, #76    // &ih
    add x5, x28, #104    // &alloc_sz
    call jpeg_decode
    cbnz x8, _pv_render_xobject.done

    adrp x16, g_pv_fb
    ldr x0, [x16, :lo12:g_pv_fb]
    ldr w1, [x28, #144]
    ldr w2, [x28, #148]
    ldr w3, [x28, #152]
    ldr w4, [x28, #156]
    ldr x5, [x28, #96]
    ldr w8, [x28, #72]
    ldr w9, [x28, #76]
    sub x28, x28, #16
    str w8, [x28]
    str w9, [x28, #8]
    call fb_blit_image_scaled
    add x28, x28, #16

    adrp x16, g_pv_drawn_imgs
    ldr w14, [x16, :lo12:g_pv_drawn_imgs]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_drawn_imgs]
    adrp x16, g_pv_drawn_ops
    ldr w14, [x16, :lo12:g_pv_drawn_ops]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_drawn_ops]

    ldr x0, [x28, #96]
    ldr x1, [x28, #104]
    call mem_free_pages

_pv_render_xobject.done:
    add x28, x28, #168
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Section 9: PDF Content Stream Interpreter
// ============================================================================

// _pv_clamp255(xmm0=f64 in 0..1) -> eax (0..255)
_pv_clamp255:
    adrp x16, pv_d255
    ldr d16, [x16, :lo12:pv_d255]
    fmul d0, d0, d16
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt26
    mov w8, #0x80000000
.Lt26:
    cmp w8, #0
    b.pl _pv_clamp255.hi
    mov w8, #0
    return
_pv_clamp255.hi:
    cmp w8, #255
    b.le _pv_clamp255.ok
    mov w8, #255
_pv_clamp255.ok:
    return

// _pv_op_q(): push graphics state
_pv_op_q:
    adrp x16, g_pv_gdepth
    ldr w8, [x16, :lo12:g_pv_gdepth]
    cmp w8, #15    // cmp eax, PDFV_MAX_GSTACK - 1
    b.ge _pv_op_q.ret
    adrp x16, g_pv_scratch
    ldr x3, [x16, :lo12:g_pv_scratch]
    mov w13, #96    // imul edx, eax, GS_SIZE
    mul w2, w8, w13
    add x1, x3, x2    // lea rsi, [rcx + PVS_GSTACK + rdx]
    add x1, x1, #143360
    add x0, x1, #96    // lea rdi, [rsi + GS_SIZE]
    mov w2, #96    // mov edx, GS_SIZE
    call mem_copy
    adrp x16, g_pv_gdepth
    ldr w14, [x16, :lo12:g_pv_gdepth]
    add w14, w14, #1
    str w14, [x16, :lo12:g_pv_gdepth]
_pv_op_q.ret:
    return

// _pv_op_Q(): pop graphics state and restore clip rect
_pv_op_Q:
    adrp x16, g_pv_gdepth
    ldr w8, [x16, :lo12:g_pv_gdepth]
    cmp w8, #0
    b.le _pv_op_Q.ret
    adrp x16, g_pv_gdepth
    ldr w14, [x16, :lo12:g_pv_gdepth]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_pv_gdepth]
    call _pv_cur_gs
    adrp x16, g_pv_fb
    ldr x0, [x16, :lo12:g_pv_fb]
    ldr w1, [x8, #76]    // mov esi, [rax + GS_CLIP_X0]
    ldr w2, [x8, #80]    // mov edx, [rax + GS_CLIP_Y0]
    ldr w3, [x8, #84]    // mov ecx, [rax + GS_CLIP_X1]
    sub w3, w3, w1
    ldr w4, [x8, #88]    // mov r8d, [rax + GS_CLIP_Y1]
    sub w4, w4, w2
    call fb_set_clip
_pv_op_Q.ret:
    return

// _pv_op_num(rdi=op_base, esi=idx) -> xmm0=f64 (0.0 if not numeric)
_pv_op_num:
    mov w13, #24    // imul eax, esi, OP_SIZE
    mul w8, w1, w13
    ldr w14, [x0, x8]    // cmp dword [rdi + rax + OP_KIND], OPK_NUM
    cmp w14, #1
    b.ne _pv_op_num.zero
    add x16, x0, x8    // movsd xmm0, [rdi + rax + OP_VAL]
    ldr d0, [x16, #8]
    return
_pv_op_num.zero:
    movi v0.2d, #0
    return

// _pv_exec_op(rdi=op_ptr, rsi=op_len, edx=op_cnt)
// Dispatches a PDF content stream operator with operands in PVS_OPSTACK[0..op_cnt-1].
_pv_exec_op:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72

    mov x21, x0    // op_ptr
    mov x22, x1    // op_len
    mov w23, w2    // op_cnt
    adrp x16, g_pv_scratch
    ldr x24, [x16, :lo12:g_pv_scratch]
    add x24, x24, #143360    // add r15, PVS_OPSTACK  ; op_base
    add x24, x24, #2048

    cmp x22, #1
    b.eq _pv_exec_op.len1
    cmp x22, #2
    b.eq _pv_exec_op.len2
    cmp x22, #3
    b.eq _pv_exec_op.len3
    b _pv_exec_op.done

// --- 1-character operators ---
_pv_exec_op.len1:
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #113
    b.eq _pv_exec_op.do_q
    and w14, w8, #0xff
    cmp w14, #81
    b.eq _pv_exec_op.do_Q
    and w14, w8, #0xff
    cmp w14, #109
    b.eq _pv_exec_op.do_m
    and w14, w8, #0xff
    cmp w14, #108
    b.eq _pv_exec_op.do_l
    and w14, w8, #0xff
    cmp w14, #99
    b.eq _pv_exec_op.do_c
    and w14, w8, #0xff
    cmp w14, #118
    b.eq _pv_exec_op.do_v
    and w14, w8, #0xff
    cmp w14, #121
    b.eq _pv_exec_op.do_y
    and w14, w8, #0xff
    cmp w14, #104
    b.eq _pv_exec_op.do_h
    and w14, w8, #0xff
    cmp w14, #119
    b.eq _pv_exec_op.do_w
    and w14, w8, #0xff
    cmp w14, #83
    b.eq _pv_exec_op.do_S
    and w14, w8, #0xff
    cmp w14, #115
    b.eq _pv_exec_op.do_s
    and w14, w8, #0xff
    cmp w14, #102
    b.eq _pv_exec_op.do_f
    and w14, w8, #0xff
    cmp w14, #70
    b.eq _pv_exec_op.do_f
    and w14, w8, #0xff
    cmp w14, #66
    b.eq _pv_exec_op.do_B
    and w14, w8, #0xff
    cmp w14, #98
    b.eq _pv_exec_op.do_b
    and w14, w8, #0xff
    cmp w14, #87
    b.eq _pv_exec_op.do_W
    and w14, w8, #0xff
    cmp w14, #110
    b.eq _pv_exec_op.do_n
    and w14, w8, #0xff
    cmp w14, #103
    b.eq _pv_exec_op.do_g
    and w14, w8, #0xff
    cmp w14, #71
    b.eq _pv_exec_op.do_G
    and w14, w8, #0xff
    cmp w14, #107
    b.eq _pv_exec_op.do_k
    and w14, w8, #0xff
    cmp w14, #75
    b.eq _pv_exec_op.do_K
    and w14, w8, #0xff    // '\''
    cmp w14, #39
    b.eq _pv_exec_op.do_quote
    and w14, w8, #0xff
    cmp w14, #34
    b.eq _pv_exec_op.do_dquote
    b _pv_exec_op.done

// --- 2-character operators ---
_pv_exec_op.len2:
    ldrh w8, [x21]
    and w14, w8, #0xffff
    mov w13, #28003
    cmp w14, w13
    b.eq _pv_exec_op.do_cm
    and w14, w8, #0xffff
    mov w13, #25970
    cmp w14, w13
    b.eq _pv_exec_op.do_re
    and w14, w8, #0xffff
    mov w13, #26482
    cmp w14, w13
    b.eq _pv_exec_op.do_rg
    and w14, w8, #0xffff
    mov w13, #18258
    cmp w14, w13
    b.eq _pv_exec_op.do_RG
    and w14, w8, #0xffff
    mov w13, #25459
    cmp w14, w13
    b.eq _pv_exec_op.do_sc
    and w14, w8, #0xffff
    mov w13, #17235
    cmp w14, w13
    b.eq _pv_exec_op.do_SC
    and w14, w8, #0xffff
    mov w13, #10854
    cmp w14, w13
    b.eq _pv_exec_op.do_fstar
    and w14, w8, #0xffff
    mov w13, #10818
    cmp w14, w13
    b.eq _pv_exec_op.do_Bstar
    and w14, w8, #0xffff
    mov w13, #10850
    cmp w14, w13
    b.eq _pv_exec_op.do_bstar
    and w14, w8, #0xffff
    mov w13, #10839
    cmp w14, w13
    b.eq _pv_exec_op.do_W
    and w14, w8, #0xffff
    mov w13, #21570
    cmp w14, w13
    b.eq _pv_exec_op.do_BT
    and w14, w8, #0xffff
    mov w13, #21573
    cmp w14, w13
    b.eq _pv_exec_op.do_ET
    and w14, w8, #0xffff
    mov w13, #26196
    cmp w14, w13
    b.eq _pv_exec_op.do_Tf
    and w14, w8, #0xffff
    mov w13, #25684
    cmp w14, w13
    b.eq _pv_exec_op.do_Td
    and w14, w8, #0xffff
    mov w13, #17492
    cmp w14, w13
    b.eq _pv_exec_op.do_TD
    and w14, w8, #0xffff
    mov w13, #10836
    cmp w14, w13
    b.eq _pv_exec_op.do_Tstar
    and w14, w8, #0xffff
    mov w13, #27988
    cmp w14, w13
    b.eq _pv_exec_op.do_Tm
    and w14, w8, #0xffff
    mov w13, #19540
    cmp w14, w13
    b.eq _pv_exec_op.do_TL
    and w14, w8, #0xffff
    mov w13, #27220
    cmp w14, w13
    b.eq _pv_exec_op.do_Tj
    and w14, w8, #0xffff
    mov w13, #19028
    cmp w14, w13
    b.eq _pv_exec_op.do_TJ
    and w14, w8, #0xffff
    mov w13, #28484
    cmp w14, w13
    b.eq _pv_exec_op.do_Do
    b _pv_exec_op.done

// --- 3-character operators ---
_pv_exec_op.len3:
    ldrh w8, [x21]
    ldrb w3, [x21, #2]
    and w14, w8, #0xffff
    mov w13, #25459
    cmp w14, w13
    b.ne _pv_exec_op.chk_SCN
    and w14, w3, #0xff
    cmp w14, #110
    b.eq _pv_exec_op.do_sc
    b _pv_exec_op.done
_pv_exec_op.chk_SCN:
    and w14, w8, #0xffff
    mov w13, #17235
    cmp w14, w13
    b.ne _pv_exec_op.done
    and w14, w3, #0xff
    cmp w14, #78
    b.eq _pv_exec_op.do_SC
    b _pv_exec_op.done

// --- Graphics State Ops ---
_pv_exec_op.do_q:
    call _pv_op_q
    b _pv_exec_op.done
_pv_exec_op.do_Q:
    call _pv_op_Q
    b _pv_exec_op.done

_pv_exec_op.do_cm:
    cmp w23, #6
    b.lt _pv_exec_op.done
    sub w23, w23, #6
    mov w19, #0
_pv_exec_op.cm_ld:
    mov x0, x24
    add w1, w23, w19
    call _pv_op_num
    str d0, [x28, x19, lsl #3]
    add w19, w19, #1
    cmp w19, #6
    b.lt _pv_exec_op.cm_ld
    call _pv_cur_gs
    mov x0, x28
    mov x1, x8
    mov x2, x8
    call _pv_mat_mul
    b _pv_exec_op.done

_pv_exec_op.do_w:
    cmp w23, #1
    b.lt _pv_exec_op.done
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    call _pv_cur_gs
    str d0, [x8, #56]    // movsd [rax + GS_LINE_W], xmm0
    b _pv_exec_op.done

// --- Color Ops ---
_pv_exec_op.do_g:
    cmp w23, #1
    b.lt _pv_exec_op.done
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    call _pv_clamp255
    mov w2, w8
    lsl w2, w2, #8
    orr w8, w8, w2
    lsl w2, w2, #8
    orr w8, w8, w2
    orr w8, w8, #0xff000000
    mov w3, w8
    call _pv_cur_gs
    str w3, [x8, #48]    // mov [rax + GS_FILL_COL], ecx
    b _pv_exec_op.done

_pv_exec_op.do_G:
    cmp w23, #1
    b.lt _pv_exec_op.done
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    call _pv_clamp255
    mov w2, w8
    lsl w2, w2, #8
    orr w8, w8, w2
    lsl w2, w2, #8
    orr w8, w8, w2
    orr w8, w8, #0xff000000
    mov w3, w8
    call _pv_cur_gs
    str w3, [x8, #52]    // mov [rax + GS_STROKE_COL], ecx
    b _pv_exec_op.done

_pv_exec_op.do_rg:
    cmp w23, #3
    b.lt _pv_exec_op.done
    call _pv_exec_op.pack_rgb3
    mov w3, w8
    call _pv_cur_gs
    str w3, [x8, #48]    // mov [rax + GS_FILL_COL], ecx
    b _pv_exec_op.done

_pv_exec_op.do_RG:
    cmp w23, #3
    b.lt _pv_exec_op.done
    call _pv_exec_op.pack_rgb3
    mov w3, w8
    call _pv_cur_gs
    str w3, [x8, #52]    // mov [rax + GS_STROKE_COL], ecx
    b _pv_exec_op.done

_pv_exec_op.do_k:
    cmp w23, #4
    b.lt _pv_exec_op.done
    call _pv_exec_op.pack_cmyk4
    mov w3, w8
    call _pv_cur_gs
    str w3, [x8, #48]    // mov [rax + GS_FILL_COL], ecx
    b _pv_exec_op.done

_pv_exec_op.do_K:
    cmp w23, #4
    b.lt _pv_exec_op.done
    call _pv_exec_op.pack_cmyk4
    mov w3, w8
    call _pv_cur_gs
    str w3, [x8, #52]    // mov [rax + GS_STROKE_COL], ecx
    b _pv_exec_op.done

_pv_exec_op.do_sc:
// Dispatch by number of numeric operands (1=gray, 3=RGB, 4=CMYK)
    cmp w23, #4
    b.ge _pv_exec_op.do_k
    cmp w23, #3
    b.eq _pv_exec_op.do_rg
    cmp w23, #1
    b.ge _pv_exec_op.do_g
    b _pv_exec_op.done

_pv_exec_op.do_SC:
    cmp w23, #4
    b.ge _pv_exec_op.do_K
    cmp w23, #3
    b.eq _pv_exec_op.do_RG
    cmp w23, #1
    b.ge _pv_exec_op.do_G
    b _pv_exec_op.done

// --- Path Construction Ops ---
_pv_exec_op.do_m:
    cmp w23, #2
    b.lt _pv_exec_op.done
    mov x0, x24
    sub w1, w23, #2
    call _pv_op_num
    adrp x16, g_pv_cur_x
    str d0, [x16, :lo12:g_pv_cur_x]
    adrp x16, g_pv_sub_x
    str d0, [x16, :lo12:g_pv_sub_x]
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    adrp x16, g_pv_cur_y
    str d0, [x16, :lo12:g_pv_cur_y]
    adrp x16, g_pv_sub_y
    str d0, [x16, :lo12:g_pv_sub_y]
    mov w14, #1
    adrp x16, g_pv_has_cur
    str w14, [x16, :lo12:g_pv_has_cur]
    b _pv_exec_op.done

_pv_exec_op.do_l:
    cmp w23, #2
    b.lt _pv_exec_op.done
    mov x0, x24
    sub w1, w23, #2
    call _pv_op_num
    str d0, [x28]
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    str d0, [x28, #8]
    adrp x16, g_pv_cur_x
    ldr d0, [x16, :lo12:g_pv_cur_x]
    adrp x16, g_pv_cur_y
    ldr d1, [x16, :lo12:g_pv_cur_y]
    ldr d2, [x28]
    ldr d3, [x28, #8]
    adrp x16, g_pv_cur_x
    str d2, [x16, :lo12:g_pv_cur_x]
    adrp x16, g_pv_cur_y
    str d3, [x16, :lo12:g_pv_cur_y]
    call _pv_add_seg_user
    b _pv_exec_op.done

_pv_exec_op.do_c:
    cmp w23, #6
    b.lt _pv_exec_op.done
    sub w23, w23, #6
    mov w19, #0
_pv_exec_op.c_ld:
    mov x0, x24
    add w1, w23, w19
    call _pv_op_num
    str d0, [x28, x19, lsl #3]
    add w19, w19, #1
    cmp w19, #6
    b.lt _pv_exec_op.c_ld
    ldr d0, [x28]
    ldr d1, [x28, #8]
    ldr d2, [x28, #16]
    ldr d3, [x28, #24]
    ldr d4, [x28, #32]
    ldr d5, [x28, #40]
    call _pv_cubic_flatten
    b _pv_exec_op.done

_pv_exec_op.do_v:
    cmp w23, #4
    b.lt _pv_exec_op.done
    sub w23, w23, #4
    mov w19, #0
_pv_exec_op.v_ld:
    mov x0, x24
    add w1, w23, w19
    call _pv_op_num
    str d0, [x28, x19, lsl #3]
    add w19, w19, #1
    cmp w19, #4
    b.lt _pv_exec_op.v_ld
    adrp x16, g_pv_cur_x
    ldr d0, [x16, :lo12:g_pv_cur_x]
    adrp x16, g_pv_cur_y
    ldr d1, [x16, :lo12:g_pv_cur_y]
    ldr d2, [x28]
    ldr d3, [x28, #8]
    ldr d4, [x28, #16]
    ldr d5, [x28, #24]
    call _pv_cubic_flatten
    b _pv_exec_op.done

_pv_exec_op.do_y:
    cmp w23, #4
    b.lt _pv_exec_op.done
    sub w23, w23, #4
    mov w19, #0
_pv_exec_op.y_ld:
    mov x0, x24
    add w1, w23, w19
    call _pv_op_num
    str d0, [x28, x19, lsl #3]
    add w19, w19, #1
    cmp w19, #4
    b.lt _pv_exec_op.y_ld
    ldr d0, [x28]
    ldr d1, [x28, #8]
    ldr d2, [x28, #16]
    ldr d3, [x28, #24]
    mov v4.d[0], v2.d[0]
    mov v5.d[0], v3.d[0]
    call _pv_cubic_flatten
    b _pv_exec_op.done

_pv_exec_op.do_h:
    call _pv_close_subpath
    b _pv_exec_op.done

_pv_exec_op.do_re:
    cmp w23, #4
    b.lt _pv_exec_op.done
    sub w23, w23, #4
    mov x0, x24
    mov w1, w23
    call _pv_op_num
    str d0, [x28]    // x
    mov x0, x24
    add w1, w23, #1
    call _pv_op_num
    str d0, [x28, #8]    // y
    mov x0, x24
    add w1, w23, #2
    call _pv_op_num
    ldr d16, [x28]
    fadd d0, d0, d16
    str d0, [x28, #16]    // x + w
    mov x0, x24
    add w1, w23, #3
    call _pv_op_num
    ldr d16, [x28, #8]
    fadd d0, d0, d16
    str d0, [x28, #24]    // y + h

// 4 closed edges
    ldr d0, [x28]
    ldr d1, [x28, #8]
    ldr d2, [x28, #16]
    ldr d3, [x28, #8]
    call _pv_add_seg_user
    ldr d0, [x28, #16]
    ldr d1, [x28, #8]
    ldr d2, [x28, #16]
    ldr d3, [x28, #24]
    call _pv_add_seg_user
    ldr d0, [x28, #16]
    ldr d1, [x28, #24]
    ldr d2, [x28]
    ldr d3, [x28, #24]
    call _pv_add_seg_user
    ldr d0, [x28]
    ldr d1, [x28, #24]
    ldr d2, [x28]
    ldr d3, [x28, #8]
    call _pv_add_seg_user

    ldr x8, [x28]
    adrp x16, g_pv_cur_x
    str x8, [x16, :lo12:g_pv_cur_x]
    adrp x16, g_pv_sub_x
    str x8, [x16, :lo12:g_pv_sub_x]
    ldr x8, [x28, #8]
    adrp x16, g_pv_cur_y
    str x8, [x16, :lo12:g_pv_cur_y]
    adrp x16, g_pv_sub_y
    str x8, [x16, :lo12:g_pv_sub_y]
    mov w14, #1
    adrp x16, g_pv_has_cur
    str w14, [x16, :lo12:g_pv_has_cur]
    b _pv_exec_op.done

// --- Path Painting & Clipping Ops ---
_pv_exec_op.do_W:
    mov w14, #1
    adrp x16, g_pv_pending_clip
    str w14, [x16, :lo12:g_pv_pending_clip]
    b _pv_exec_op.done

_pv_exec_op.do_n:
    call _pv_apply_pending_clip
    b _pv_exec_op.clear_path

_pv_exec_op.do_S:
    call _pv_stroke_path
    call _pv_apply_pending_clip
    b _pv_exec_op.clear_path

_pv_exec_op.do_s:
    call _pv_close_subpath
    call _pv_stroke_path
    call _pv_apply_pending_clip
    b _pv_exec_op.clear_path

_pv_exec_op.do_f:
    mov w0, #0
    call _pv_fill_path
    call _pv_apply_pending_clip
    b _pv_exec_op.clear_path

_pv_exec_op.do_fstar:
    mov w0, #1
    call _pv_fill_path
    call _pv_apply_pending_clip
    b _pv_exec_op.clear_path

_pv_exec_op.do_B:
    mov w0, #0
    call _pv_fill_path
    call _pv_stroke_path
    call _pv_apply_pending_clip
    b _pv_exec_op.clear_path

_pv_exec_op.do_Bstar:
    mov w0, #1
    call _pv_fill_path
    call _pv_stroke_path
    call _pv_apply_pending_clip
    b _pv_exec_op.clear_path

_pv_exec_op.do_b:
    call _pv_close_subpath
    mov w0, #0
    call _pv_fill_path
    call _pv_stroke_path
    call _pv_apply_pending_clip
    b _pv_exec_op.clear_path

_pv_exec_op.do_bstar:
    call _pv_close_subpath
    mov w0, #1
    call _pv_fill_path
    call _pv_stroke_path
    call _pv_apply_pending_clip
_pv_exec_op.clear_path:
    adrp x16, g_pv_seg_cnt
    str wzr, [x16, :lo12:g_pv_seg_cnt]
    adrp x16, g_pv_has_cur
    str wzr, [x16, :lo12:g_pv_has_cur]
    b _pv_exec_op.done

// --- Text Ops ---
_pv_exec_op.do_BT:
    mov w14, #1
    adrp x16, g_pv_in_text
    str w14, [x16, :lo12:g_pv_in_text]
// Reset TM and TLM to identity [1 0 0 1 0 0]
    adrp x16, pv_d1
    ldr d0, [x16, :lo12:pv_d1]
    movi v1.2d, #0
    adrp x16, g_pv_tm
    str d0, [x16, :lo12:g_pv_tm]
    adrp x16, g_pv_tm+8
    str d1, [x16, :lo12:g_pv_tm+8]
    adrp x16, g_pv_tm+16
    str d1, [x16, :lo12:g_pv_tm+16]
    adrp x16, g_pv_tm+24
    str d0, [x16, :lo12:g_pv_tm+24]
    adrp x16, g_pv_tm+32
    str d1, [x16, :lo12:g_pv_tm+32]
    adrp x16, g_pv_tm+40
    str d1, [x16, :lo12:g_pv_tm+40]
    adrp x16, g_pv_tlm
    str d0, [x16, :lo12:g_pv_tlm]
    adrp x16, g_pv_tlm+8
    str d1, [x16, :lo12:g_pv_tlm+8]
    adrp x16, g_pv_tlm+16
    str d1, [x16, :lo12:g_pv_tlm+16]
    adrp x16, g_pv_tlm+24
    str d0, [x16, :lo12:g_pv_tlm+24]
    adrp x16, g_pv_tlm+32
    str d1, [x16, :lo12:g_pv_tlm+32]
    adrp x16, g_pv_tlm+40
    str d1, [x16, :lo12:g_pv_tlm+40]
    b _pv_exec_op.done

_pv_exec_op.do_ET:
    adrp x16, g_pv_in_text
    str wzr, [x16, :lo12:g_pv_in_text]
    b _pv_exec_op.done

_pv_exec_op.do_Tf:
    cmp w23, #2
    b.lt _pv_exec_op.done
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    call _pv_cur_gs
    str d0, [x8, #64]    // movsd [rax + GS_FONT_SIZE], xmm0
// Font name operand is at r14d - 2
    sub w3, w23, #2
    mov w13, #24    // imul ecx, OP_SIZE
    mul w3, w3, w13
    ldr w14, [x24, x3]    // cmp dword [r15 + rcx + OP_KIND], OPK_NAME
    cmp w14, #2
    b.ne _pv_exec_op.done
    add x16, x24, x3    // mov rdi, [r15 + rcx + OP_VAL]
    ldr x0, [x16, #8]
    add x16, x24, x3    // mov rsi, [r15 + rcx + OP_LEN]
    ldr x1, [x16, #16]
    call _pv_resolve_font_style
    mov w3, w8
    call _pv_cur_gs
    str w3, [x8, #72]    // mov [rax + GS_FONT_STYLE], ecx
    b _pv_exec_op.done

_pv_exec_op.do_TL:
    cmp w23, #1
    b.lt _pv_exec_op.done
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    adrp x16, g_pv_tl
    str d0, [x16, :lo12:g_pv_tl]
    b _pv_exec_op.done

_pv_exec_op.do_TD:
    cmp w23, #2
    b.lt _pv_exec_op.done
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    adrp x16, pv_dneg1
    ldr d16, [x16, :lo12:pv_dneg1]
    fmul d0, d0, d16
    adrp x16, g_pv_tl
    str d0, [x16, :lo12:g_pv_tl]
// Fall through to Td!
_pv_exec_op.do_Td:
    cmp w23, #2
    b.lt _pv_exec_op.done
    mov x0, x24
    sub w1, w23, #2
    call _pv_op_num
    str d0, [x28, #32]    // tx
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    str d0, [x28, #40]    // ty
    call _pv_exec_op.apply_td
    b _pv_exec_op.done

_pv_exec_op.do_Tstar:
    movi v0.2d, #0
    str d0, [x28, #32]
    adrp x16, g_pv_tl
    ldr d0, [x16, :lo12:g_pv_tl]
    adrp x16, pv_dneg1
    ldr d16, [x16, :lo12:pv_dneg1]
    fmul d0, d0, d16
    str d0, [x28, #40]
    call _pv_exec_op.apply_td
    b _pv_exec_op.done

_pv_exec_op.do_Tm:
    cmp w23, #6
    b.lt _pv_exec_op.done
    sub w23, w23, #6
    mov w19, #0
_pv_exec_op.tm_ld:
    mov x0, x24
    add w1, w23, w19
    call _pv_op_num
    adrp x8, g_pv_tm
    add x8, x8, :lo12:g_pv_tm
    str d0, [x8, x19, lsl #3]
    adrp x8, g_pv_tlm
    add x8, x8, :lo12:g_pv_tlm
    str d0, [x8, x19, lsl #3]
    add w19, w19, #1
    cmp w19, #6
    b.lt _pv_exec_op.tm_ld
    b _pv_exec_op.done

_pv_exec_op.do_quote:
_pv_exec_op.do_dquote:
    movi v0.2d, #0
    str d0, [x28, #32]
    adrp x16, g_pv_tl
    ldr d0, [x16, :lo12:g_pv_tl]
    adrp x16, pv_dneg1
    ldr d16, [x16, :lo12:pv_dneg1]
    fmul d0, d0, d16
    str d0, [x28, #40]
    call _pv_exec_op.apply_td
// Fall through to Tj!
_pv_exec_op.do_Tj:
    cmp w23, #1
    b.lt _pv_exec_op.done
    sub w3, w23, #1
    mov w13, #24    // imul ecx, OP_SIZE
    mul w3, w3, w13
    ldr w8, [x24, x3]    // mov eax, [r15 + rcx + OP_KIND]
    cmp w8, #3    // cmp eax, OPK_STR
    b.eq _pv_exec_op.tj_lit
    cmp w8, #4    // cmp eax, OPK_HEX
    b.ne _pv_exec_op.done
    mov w2, #1
    b _pv_exec_op.tj_go
_pv_exec_op.tj_lit:
    mov w2, #0
_pv_exec_op.tj_go:
    add x16, x24, x3    // mov rdi, [r15 + rcx + OP_VAL]
    ldr x0, [x16, #8]
    add x16, x24, x3    // mov rsi, [r15 + rcx + OP_LEN]
    ldr x1, [x16, #16]
    call _pv_render_text_str
    b _pv_exec_op.done

_pv_exec_op.do_TJ:
    cmp w23, #1
    b.lt _pv_exec_op.done
    sub w3, w23, #1
    mov w13, #24    // imul ecx, OP_SIZE
    mul w3, w3, w13
    ldr w14, [x24, x3]    // cmp dword [r15 + rcx + OP_KIND], OPK_ARR
    cmp w14, #5
    b.ne _pv_exec_op.done
    add x16, x24, x3    // mov rbx, [r15 + rcx + OP_VAL]  ; arr_start (after '[')
    ldr x19, [x16, #8]
    mov x22, x19
    add x16, x24, x3    // add r13, [r15 + rcx + OP_LEN]  ; arr_end (before ']')
    ldr x15, [x16, #16]
    add x22, x22, x15
_pv_exec_op.tj_arr_lp:
    mov x0, x19
    mov x1, x22
    call _pv_skip_ws
    mov x19, x8
    cmp x19, x22
    b.hs _pv_exec_op.done
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #40
    b.eq _pv_exec_op.tja_lit
    and w14, w8, #0xff
    cmp w14, #60
    b.eq _pv_exec_op.tja_hex
// Numeric kerning adjustment (in thousandths of text space unit)
    mov x0, x19
    mov x1, x22
    add x2, x28, #56
    call _pv_parse_num
    cbz w8, _pv_exec_op.tja_skip
    ldr x19, [x28, #56]
// dx = (-adj / 1000.0) * font_size
    adrp x16, pv_dneg1000
    ldr d16, [x16, :lo12:pv_dneg1000]
    fdiv d0, d0, d16
    call _pv_cur_gs
    ldr d16, [x8, #64]    // mulsd xmm0, [rax + GS_FONT_SIZE]
    fmul d0, d0, d16
    adrp x16, g_pv_tm+32
    ldr d16, [x16, :lo12:g_pv_tm+32]
    fadd d0, d0, d16
    adrp x16, g_pv_tm+32
    str d0, [x16, :lo12:g_pv_tm+32]
    b _pv_exec_op.tj_arr_lp
_pv_exec_op.tja_lit:
    mov x0, x19
    mov x1, x22
    call _pv_skip_lit_str
    str x8, [x28, #64]    // after ')'
    add x0, x19, #1
    mov x1, x8
    sub x1, x1, x0
    cmp x1, #0
    b.le _pv_exec_op.tja_adv
    sub x1, x1, #1
    mov w2, #0
    call _pv_render_text_str
_pv_exec_op.tja_adv:
    ldr x19, [x28, #64]
    b _pv_exec_op.tj_arr_lp
_pv_exec_op.tja_hex:
    add x19, x19, #1
    mov x0, x19
_pv_exec_op.tja_hscan:
    cmp x19, x22
    b.hs _pv_exec_op.done
    ldrb w14, [x19]
    cmp w14, #62
    b.eq _pv_exec_op.tja_hgo
    add x19, x19, #1
    b _pv_exec_op.tja_hscan
_pv_exec_op.tja_hgo:
    mov x1, x19
    sub x1, x1, x0
    add x19, x19, #1
    str x19, [x28, #64]
    mov w2, #1
    call _pv_render_text_str
    ldr x19, [x28, #64]
    b _pv_exec_op.tj_arr_lp
_pv_exec_op.tja_skip:
    add x19, x19, #1
    b _pv_exec_op.tj_arr_lp

_pv_exec_op.do_Do:
    cmp w23, #1
    b.lt _pv_exec_op.done
    sub w3, w23, #1
    mov w13, #24    // imul ecx, OP_SIZE
    mul w3, w3, w13
    ldr w14, [x24, x3]    // cmp dword [r15 + rcx + OP_KIND], OPK_NAME
    cmp w14, #2
    b.ne _pv_exec_op.done
    add x16, x24, x3    // mov rdi, [r15 + rcx + OP_VAL]
    ldr x0, [x16, #8]
    add x16, x24, x3    // mov rsi, [r15 + rcx + OP_LEN]
    ldr x1, [x16, #16]
    call _pv_render_xobject
    b _pv_exec_op.done

_pv_exec_op.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Local helper: pack top 3 numeric operands -> eax = 0xFFRRGGBB
_pv_exec_op.pack_rgb3:
    mov x0, x24
    sub w1, w23, #3
    call _pv_op_num
    call _pv_clamp255
    lsl w8, w8, #16
    orr w8, w8, #0xff000000
    str x8, [x28, #-8]!
    mov x0, x24
    sub w1, w23, #2
    call _pv_op_num
    call _pv_clamp255
    lsl w8, w8, #8
    ldr x14, [x28]
    orr x14, x14, x8
    str x14, [x28]
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num
    call _pv_clamp255
    ldr x3, [x28], #8
    orr w8, w8, w3
    return

// Local helper: pack top 4 numeric operands CMYK -> eax = 0xFFRRGGBB
_pv_exec_op.pack_cmyk4:
    sub x28, x28, #16
    mov x0, x24
    sub w1, w23, #1
    call _pv_op_num    // K
    adrp x16, pv_d1
    ldr d1, [x16, :lo12:pv_d1]
    fsub d1, d1, d0    // 1 - K
    str d1, [x28]

    mov x0, x24
    sub w1, w23, #4
    call _pv_op_num    // C
    adrp x16, pv_d1
    ldr d1, [x16, :lo12:pv_d1]
    fsub d1, d1, d0
    ldr d16, [x28]
    fmul d1, d1, d16
    mov v0.d[0], v1.d[0]
    call _pv_clamp255
    lsl w8, w8, #16
    orr w8, w8, #0xff000000
    str w8, [x28, #8]

    mov x0, x24
    sub w1, w23, #3
    call _pv_op_num    // M
    adrp x16, pv_d1
    ldr d1, [x16, :lo12:pv_d1]
    fsub d1, d1, d0
    ldr d16, [x28]
    fmul d1, d1, d16
    mov v0.d[0], v1.d[0]
    call _pv_clamp255
    lsl w8, w8, #8
    ldr w14, [x28, #8]
    orr w14, w14, w8
    str w14, [x28, #8]

    mov x0, x24
    sub w1, w23, #2
    call _pv_op_num    // Y
    adrp x16, pv_d1
    ldr d1, [x16, :lo12:pv_d1]
    fsub d1, d1, d0
    ldr d16, [x28]
    fmul d1, d1, d16
    mov v0.d[0], v1.d[0]
    call _pv_clamp255
    ldr w15, [x28, #8]
    orr w8, w8, w15
    add x28, x28, #16
    return

// Local helper: apply Td with tx=[rsp+8+32], ty=[rsp+8+40]
_pv_exec_op.apply_td:
    adrp x16, pv_d1
    ldr d0, [x16, :lo12:pv_d1]
    movi v1.2d, #0
    str d0, [x28, #8]
    str d1, [x28, #16]
    str d1, [x28, #24]
    str d0, [x28, #32]
    add x0, x28, #8
    adrp x1, g_pv_tlm
    add x1, x1, :lo12:g_pv_tlm
    adrp x2, g_pv_tlm
    add x2, x2, :lo12:g_pv_tlm
    call _pv_mat_mul
    adrp x0, g_pv_tm
    add x0, x0, :lo12:g_pv_tm
    adrp x1, g_pv_tlm
    add x1, x1, :lo12:g_pv_tlm
    mov w2, #48
    b mem_copy

// _pv_exec_stream(rdi=stream_ptr, rsi=stream_len)
// Tokenizes a PDF content stream and dispatches operators.
_pv_exec_stream:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24

    mov x19, x0    // cur
    add x21, x0, x1    // end
    adrp x16, g_pv_scratch
    ldr x22, [x16, :lo12:g_pv_scratch]
    add x22, x22, #143360    // add r13, PVS_OPSTACK  ; op_base
    add x22, x22, #2048
    mov w23, #0    // op_cnt = 0

_pv_exec_stream.tok_lp:
    mov x0, x19
    mov x1, x21
    call _pv_skip_ws
    mov x19, x8
    cmp x19, x21
    b.hs _pv_exec_stream.done

    ldrb w8, [x19]

// Literal string (...)
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _pv_exec_stream.chk_lt
    mov x0, x19
    mov x1, x21
    call _pv_skip_lit_str
    mov x24, x8    // after ')'
    cmp w23, #64    // cmp r14d, PDFV_MAX_OPS
    b.ge _pv_exec_stream.adv_lit
    mov w13, #24    // imul ecx, r14d, OP_SIZE
    mul w3, w23, w13
    mov w14, #3    // mov dword [r13 + rcx + OP_KIND], OPK_STR
    str w14, [x22, x3]
    add x2, x19, #1
    add x16, x22, x3    // mov [r13 + rcx + OP_VAL], rdx
    str x2, [x16, #8]
    mov x8, x24
    sub x8, x8, x2
    cmp x8, #0
    b.le _pv_exec_stream.lit_z
    sub x8, x8, #1
_pv_exec_stream.lit_z:
    add x16, x22, x3    // mov [r13 + rcx + OP_LEN], rax
    str x8, [x16, #16]
    add w23, w23, #1
_pv_exec_stream.adv_lit:
    mov x19, x24
    b _pv_exec_stream.tok_lp

_pv_exec_stream.chk_lt:
    and w14, w8, #0xff
    cmp w14, #60
    b.ne _pv_exec_stream.chk_arr
    add x3, x19, #1
    cmp x3, x21
    b.hs _pv_exec_stream.done
    ldrb w14, [x3]
    cmp w14, #60
    b.ne _pv_exec_stream.hex_str
// Inline dictionary << ... >>: skip
    mov x0, x19
    mov x1, x21
    call _pv_skip_value
    mov x19, x8
    b _pv_exec_stream.tok_lp
_pv_exec_stream.hex_str:
    add x19, x19, #1
    mov x24, x19
_pv_exec_stream.hs_lp:
    cmp x19, x21
    b.hs _pv_exec_stream.done
    ldrb w14, [x19]
    cmp w14, #62
    b.eq _pv_exec_stream.hs_done
    add x19, x19, #1
    b _pv_exec_stream.hs_lp
_pv_exec_stream.hs_done:
    cmp w23, #64    // cmp r14d, PDFV_MAX_OPS
    b.ge _pv_exec_stream.hs_adv
    mov w13, #24    // imul ecx, r14d, OP_SIZE
    mul w3, w23, w13
    mov w14, #4    // mov dword [r13 + rcx + OP_KIND], OPK_HEX
    str w14, [x22, x3]
    add x16, x22, x3    // mov [r13 + rcx + OP_VAL], r15
    str x24, [x16, #8]
    mov x8, x19
    sub x8, x8, x24
    add x16, x22, x3    // mov [r13 + rcx + OP_LEN], rax
    str x8, [x16, #16]
    add w23, w23, #1
_pv_exec_stream.hs_adv:
    add x19, x19, #1
    b _pv_exec_stream.tok_lp

_pv_exec_stream.chk_arr:
    and w14, w8, #0xff
    cmp w14, #91
    b.ne _pv_exec_stream.chk_name
    mov x0, x19
    mov x1, x21
    call _pv_skip_value
    mov x24, x8    // after ']'
    cmp w23, #64    // cmp r14d, PDFV_MAX_OPS
    b.ge _pv_exec_stream.arr_adv
    mov w13, #24    // imul ecx, r14d, OP_SIZE
    mul w3, w23, w13
    mov w14, #5    // mov dword [r13 + rcx + OP_KIND], OPK_ARR
    str w14, [x22, x3]
    add x2, x19, #1
    add x16, x22, x3    // mov [r13 + rcx + OP_VAL], rdx
    str x2, [x16, #8]
    mov x8, x24
    sub x8, x8, x2
    cmp x8, #0
    b.le _pv_exec_stream.arr_z
    sub x8, x8, #1
_pv_exec_stream.arr_z:
    add x16, x22, x3    // mov [r13 + rcx + OP_LEN], rax
    str x8, [x16, #16]
    add w23, w23, #1
_pv_exec_stream.arr_adv:
    mov x19, x24
    b _pv_exec_stream.tok_lp

_pv_exec_stream.chk_name:
    and w14, w8, #0xff
    cmp w14, #47
    b.ne _pv_exec_stream.chk_num
    add x19, x19, #1
    mov x24, x19
_pv_exec_stream.nm_lp:
    cmp x19, x21
    b.hs _pv_exec_stream.nm_done
    ldrb w0, [x19]
    call _pv_is_delim
    cbnz w8, _pv_exec_stream.nm_done
    add x19, x19, #1
    b _pv_exec_stream.nm_lp
_pv_exec_stream.nm_done:
    cmp w23, #64    // cmp r14d, PDFV_MAX_OPS
    b.ge _pv_exec_stream.tok_lp
    mov w13, #24    // imul ecx, r14d, OP_SIZE
    mul w3, w23, w13
    mov w14, #2    // mov dword [r13 + rcx + OP_KIND], OPK_NAME
    str w14, [x22, x3]
    add x16, x22, x3    // mov [r13 + rcx + OP_VAL], r15
    str x24, [x16, #8]
    mov x8, x19
    sub x8, x8, x24
    add x16, x22, x3    // mov [r13 + rcx + OP_LEN], rax
    str x8, [x16, #16]
    add w23, w23, #1
    b _pv_exec_stream.tok_lp

_pv_exec_stream.chk_num:
// Number starts with digit, '+', '-', or '.'
    and w14, w8, #0xff
    cmp w14, #45
    b.eq _pv_exec_stream.is_num
    and w14, w8, #0xff
    cmp w14, #43
    b.eq _pv_exec_stream.is_num
    and w14, w8, #0xff
    cmp w14, #46
    b.eq _pv_exec_stream.is_num
    and w14, w8, #0xff
    cmp w14, #48
    b.lo _pv_exec_stream.is_op
    and w14, w8, #0xff
    cmp w14, #57
    b.hi _pv_exec_stream.is_op
_pv_exec_stream.is_num:
    mov x0, x19
    mov x1, x21
    mov x2, x28
    call _pv_parse_num
    cbz w8, _pv_exec_stream.is_op
    cmp w23, #64    // cmp r14d, PDFV_MAX_OPS
    b.ge _pv_exec_stream.num_adv
    mov w13, #24    // imul ecx, r14d, OP_SIZE
    mul w3, w23, w13
    mov w14, #1    // mov dword [r13 + rcx + OP_KIND], OPK_NUM
    str w14, [x22, x3]
    add x16, x22, x3    // movsd [r13 + rcx + OP_VAL], xmm0
    str d0, [x16, #8]
    add x16, x22, x3    // mov qword [r13 + rcx + OP_LEN], 0
    str xzr, [x16, #16]
    add w23, w23, #1
_pv_exec_stream.num_adv:
    ldr x19, [x28]
    b _pv_exec_stream.tok_lp

_pv_exec_stream.is_op:
// Operator token (or stray delimiter)
    mov x24, x19
    ldrb w0, [x19]
    call _pv_is_delim
    cbz w8, _pv_exec_stream.op_lp
    add x19, x19, #1
    b _pv_exec_stream.tok_lp
_pv_exec_stream.op_lp:
    cmp x19, x21
    b.hs _pv_exec_stream.op_done
    ldrb w0, [x19]
    call _pv_is_delim
    cbnz w8, _pv_exec_stream.op_done
    add x19, x19, #1
    b _pv_exec_stream.op_lp
_pv_exec_stream.op_done:
    mov x0, x24
    mov x1, x19
    sub x1, x1, x24
    mov w2, w23
    call _pv_exec_op
    mov w23, #0    // clear operand stack after operator
    b _pv_exec_stream.tok_lp

_pv_exec_stream.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// _pv_exec_content_obj(edi=obj_num)
_pv_exec_content_obj:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #32

    mov x1, x28    // obj_end
    call _pv_resolve_obj
    cbz x8, _pv_exec_content_obj.done
    mov x21, x8    // dict_start
    mov x0, x21
    ldr x1, [x28]
    call _pv_skip_value
    mov x19, x8    // dict_end

    mov x0, x21
    mov x1, x19
    ldr x2, [x28]
    add x3, x28, #8    // slen
    add x4, x28, #16    // scap
    call _pv_decode_stream
    cbz x8, _pv_exec_content_obj.done
    str x8, [x28, #24]

    mov x0, x8
    ldr x1, [x28, #8]
    call _pv_exec_stream

    ldr x0, [x28, #24]
    ldr x1, [x28, #16]
    cbz x1, _pv_exec_content_obj.done
    call mem_free_pages

_pv_exec_content_obj.done:
    add x28, x28, #32
    ldp x21, x19, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Section 10: Sleek Dark PDF Viewer Toolbar & Public C-ABI API
// ============================================================================

// ----------------------------------------------------------------------------
// pdf_view_is_pdf(rdi=data_ptr, rsi=data_len) -> eax (1 if %PDF- in first 1024B)
// ----------------------------------------------------------------------------
pdf_view_is_pdf:
    cbz x0, pdf_view_is_pdf.no
    cmp x1, #5
    b.lo pdf_view_is_pdf.no
    cmp x1, #1024
    b.ls pdf_view_is_pdf.len_ok
    mov w1, #1024
pdf_view_is_pdf.len_ok:
    sub x1, x1, #5
    mov w3, #0
pdf_view_is_pdf.lp:
    cmp x3, x1
    b.hi pdf_view_is_pdf.no
    ldr w14, [x0, x3]
    movz w13, #0x5025
    movk w13, #0x4644, lsl #16
    cmp w14, w13
    b.ne pdf_view_is_pdf.next
    add x16, x0, x3
    ldrb w14, [x16, #4]
    cmp w14, #45
    b.eq pdf_view_is_pdf.yes
pdf_view_is_pdf.next:
    add x3, x3, #1
    b pdf_view_is_pdf.lp
pdf_view_is_pdf.yes:
    mov w8, #1
    return
pdf_view_is_pdf.no:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// pdf_view_close() -> void
// Frees all PDF viewer mmap buffers cleanly.
// ----------------------------------------------------------------------------
pdf_view_close:
    str x19, [x28, #-8]!
    adrp x16, g_pv_pdf_ptr
    ldr x0, [x16, :lo12:g_pv_pdf_ptr]
    adrp x16, g_pv_pdf_cap
    ldr x1, [x16, :lo12:g_pv_pdf_cap]
    cbz x0, pdf_view_close.f_xref
    call mem_free_pages
    adrp x16, g_pv_pdf_ptr
    str xzr, [x16, :lo12:g_pv_pdf_ptr]
    adrp x16, g_pv_pdf_len
    str xzr, [x16, :lo12:g_pv_pdf_len]
    adrp x16, g_pv_pdf_cap
    str xzr, [x16, :lo12:g_pv_pdf_cap]
pdf_view_close.f_xref:
    adrp x16, g_pv_xref_ptr
    ldr x0, [x16, :lo12:g_pv_xref_ptr]
    adrp x16, g_pv_xref_cap
    ldr x1, [x16, :lo12:g_pv_xref_cap]
    cbz x0, pdf_view_close.f_scr
    call mem_free_pages
    adrp x16, g_pv_xref_ptr
    str xzr, [x16, :lo12:g_pv_xref_ptr]
    adrp x16, g_pv_xref_cap
    str xzr, [x16, :lo12:g_pv_xref_cap]
pdf_view_close.f_scr:
    adrp x16, g_pv_scratch
    ldr x0, [x16, :lo12:g_pv_scratch]
    adrp x16, g_pv_scratch_cap
    ldr x1, [x16, :lo12:g_pv_scratch_cap]
    cbz x0, pdf_view_close.f_ostm
    call mem_free_pages
    adrp x16, g_pv_scratch
    str xzr, [x16, :lo12:g_pv_scratch]
    adrp x16, g_pv_scratch_cap
    str xzr, [x16, :lo12:g_pv_scratch_cap]
pdf_view_close.f_ostm:
    adrp x16, g_pv_ostm_ptr
    ldr x0, [x16, :lo12:g_pv_ostm_ptr]
    adrp x16, g_pv_ostm_cap
    ldr x1, [x16, :lo12:g_pv_ostm_cap]
    cbz x0, pdf_view_close.reset
    call mem_free_pages
    adrp x16, g_pv_ostm_ptr
    str xzr, [x16, :lo12:g_pv_ostm_ptr]
    adrp x16, g_pv_ostm_len
    str xzr, [x16, :lo12:g_pv_ostm_len]
    adrp x16, g_pv_ostm_cap
    str xzr, [x16, :lo12:g_pv_ostm_cap]
pdf_view_close.reset:
    mov w8, #0
    adrp x16, g_pv_active
    str w8, [x16, :lo12:g_pv_active]
    adrp x16, g_pv_cur_page
    str w8, [x16, :lo12:g_pv_cur_page]
    adrp x16, g_pv_page_count
    str w8, [x16, :lo12:g_pv_page_count]
    adrp x16, g_pv_drawn_ops
    str w8, [x16, :lo12:g_pv_drawn_ops]
    adrp x16, g_pv_drawn_imgs
    str w8, [x16, :lo12:g_pv_drawn_imgs]
    adrp x16, g_pv_ostm_num
    str w8, [x16, :lo12:g_pv_ostm_num]
    mov w14, #100
    adrp x16, g_pv_zoom_pct
    str w14, [x16, :lo12:g_pv_zoom_pct]
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// pdf_view_load(rdi=data_ptr, rsi=data_len, rdx=title_ptr, ecx=title_len) -> eax
// Returns 0 ok, -1 err. Parses PDF & prepares page 0 at 100% zoom.
// ----------------------------------------------------------------------------
pdf_view_load:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88

    mov x21, x0    // data_ptr
    mov x22, x1    // data_len
    mov x23, x2    // title_ptr
    mov w24, w3    // title_len

    call pdf_view_close

    mov x0, x21
    mov x1, x22
    call pdf_view_is_pdf
    cbz w8, pdf_view_load.fail

// Copy title (or default "Document.pdf")
    cbz x23, pdf_view_load.def_title
    cmp w24, #0
    b.le pdf_view_load.def_title
    cmp w24, #120
    b.le pdf_view_load.tlen_ok
    mov w24, #120
pdf_view_load.tlen_ok:
    adrp x0, g_pv_title
    add x0, x0, :lo12:g_pv_title
    mov x1, x23
    mov w2, w24
    call mem_copy
    adrp x0, g_pv_title
    add x0, x0, :lo12:g_pv_title
    strb wzr, [x0, x24]
    adrp x16, g_pv_title_len
    str w24, [x16, :lo12:g_pv_title_len]
    b pdf_view_load.alloc_bufs
pdf_view_load.def_title:
    adrp x0, g_pv_title
    add x0, x0, :lo12:g_pv_title
    adrp x1, s_def_title
    add x1, x1, :lo12:s_def_title
    mov w2, #13
    call mem_copy
    mov w14, #12
    adrp x16, g_pv_title_len
    str w14, [x16, :lo12:g_pv_title_len]

pdf_view_load.alloc_bufs:
// Allocate owned copy of PDF bytes
    add x0, x22, #4096
    and x0, x0, #0xfffffffffffff000
    adrp x16, g_pv_pdf_cap
    str x0, [x16, :lo12:g_pv_pdf_cap]
    call mem_alloc_pages
    cbz x8, pdf_view_load.fail
    adrp x16, g_pv_pdf_ptr
    str x8, [x16, :lo12:g_pv_pdf_ptr]
    adrp x16, g_pv_pdf_len
    str x22, [x16, :lo12:g_pv_pdf_len]
    mov x0, x8
    mov x1, x21
    mov x2, x22
    call mem_copy

// Allocate xref table (128 KB, zeroed by mmap)
    mov w0, #0x20000    // mov rdi, PDFV_XREF_ALLOC
    adrp x16, g_pv_xref_cap
    str x0, [x16, :lo12:g_pv_xref_cap]
    call mem_alloc_pages
    cbz x8, pdf_view_load.fail
    adrp x16, g_pv_xref_ptr
    str x8, [x16, :lo12:g_pv_xref_ptr]

// Allocate scratch buffer (512 KB)
    mov w0, #0x80000    // mov rdi, PDFV_SCRATCH_SIZE
    adrp x16, g_pv_scratch_cap
    str x0, [x16, :lo12:g_pv_scratch_cap]
    call mem_alloc_pages
    cbz x8, pdf_view_load.fail
    adrp x16, g_pv_scratch
    str x8, [x16, :lo12:g_pv_scratch]

// --- Parse startxref -> xref chain ---
    str wzr, [x28]    // root_obj = 0
    adrp x16, g_pv_pdf_ptr
    ldr x21, [x16, :lo12:g_pv_pdf_ptr]
    mov x22, x21
    adrp x16, g_pv_pdf_len    // pdf_end
    ldr x15, [x16, :lo12:g_pv_pdf_len]
    add x22, x22, x15

// Search backwards in last 2048 bytes for "startxref"
    mov x19, x22
    sub x19, x19, #2048
    cmp x19, x21
    b.hs pdf_view_load.sxref_go
    mov x19, x21
pdf_view_load.sxref_go:
// Find LAST occurrence of "startxref"
    mov w23, #0    // last_found = 0
pdf_view_load.sxref_lp:
    mov x0, x19
    mov x1, x22
    adrp x2, s_startxref
    add x2, x2, :lo12:s_startxref
    mov w3, #9
    call _pv_find_substr
    cbz x8, pdf_view_load.sxref_done
    mov x23, x8
    add x19, x8, #9
    b pdf_view_load.sxref_lp
pdf_view_load.sxref_done:
    cbz x23, pdf_view_load.do_linear

    add x0, x23, #9
    mov x1, x22
    mov w2, #0
    call _pv_parse_int
    cbz w3, pdf_view_load.do_linear

// Follow xref -> /Prev chain (up to 16 hops)
    mov w24, #16
pdf_view_load.xref_chain:
    cmp x8, #0
    b.mi pdf_view_load.after_xref
    adrp x16, g_pv_pdf_len
    ldr x15, [x16, :lo12:g_pv_pdf_len]
    cmp x8, x15
    b.hs pdf_view_load.after_xref
    mov x0, x8
    mov x1, x28    // &root_obj
    add x2, x28, #8    // &prev_off
    call _pv_parse_xref_at
    cbnz w8, pdf_view_load.after_xref
    ldr x8, [x28, #8]
    subs w24, w24, #1
    b.ne pdf_view_load.xref_chain

pdf_view_load.after_xref:
    ldr w14, [x28]
    cbnz w14, pdf_view_load.have_root
pdf_view_load.do_linear:
    mov x0, x28
    call _pv_linear_scan
    ldr w14, [x28]
    cbz w14, pdf_view_load.fail

pdf_view_load.have_root:
// Ensure catalog object is resolvable; if not, run linear scan to fill gaps
    ldr w0, [x28]
    add x1, x28, #16
    call _pv_resolve_obj
    cbnz x8, pdf_view_load.got_cat
    mov x0, x28
    call _pv_linear_scan
    ldr w0, [x28]
    add x1, x28, #16
    call _pv_resolve_obj
    cbz x8, pdf_view_load.fail

pdf_view_load.got_cat:
    mov x21, x8    // catalog dict_start
    ldr x22, [x28, #16]    // catalog obj_end
    mov x0, x21
    mov x1, x22
    call _pv_skip_value
    mov x22, x8    // catalog dict_end

// Find /Pages in Catalog
    mov x0, x21
    mov x1, x22
    adrp x2, k_Pages
    add x2, x2, :lo12:k_Pages
    call _pv_dict_find
    cbz x8, pdf_view_load.fail
    mov x0, x8
    mov x1, x2
    call _pv_check_ref
    cbz w8, pdf_view_load.fail

// Default MediaBox [0, 0, 612, 792] at [rsp+24..55]
    movi v0.2d, #0
    str d0, [x28, #24]
    str d0, [x28, #32]
    adrp x16, pv_d612
    ldr d0, [x16, :lo12:pv_d612]
    str d0, [x28, #40]
    adrp x16, pv_d792
    ldr d0, [x16, :lo12:pv_d792]
    str d0, [x28, #48]

// Collect pages recursively!
    mov w0, w8    // pages_obj_num
    add x1, x28, #24    // default MediaBox
    mov w2, #0    // inh_res_ptr
    mov w3, #0    // inh_res_len
    mov w4, #0    // inh_res_obj
    mov w5, #0    // depth = 0
    call _pv_collect_pages

// If 0 pages found (e.g. broken xref for pages), try linear scan + retry once!
    adrp x16, g_pv_page_count
    ldr w14, [x16, :lo12:g_pv_page_count]
    cmp w14, #0
    b.gt pdf_view_load.loaded_ok
    mov x0, x28
    call _pv_linear_scan
// Re-find /Pages
    ldr w0, [x28]
    add x1, x28, #16
    call _pv_resolve_obj
    cbz x8, pdf_view_load.fail
    mov x21, x8
    mov x0, x21
    ldr x1, [x28, #16]
    call _pv_skip_value
    mov x0, x21
    mov x1, x8
    adrp x2, k_Pages
    add x2, x2, :lo12:k_Pages
    call _pv_dict_find
    cbz x8, pdf_view_load.fail
    mov x0, x8
    mov x1, x2
    call _pv_check_ref
    cbz w8, pdf_view_load.fail
    mov w0, w8
    add x1, x28, #24
    mov w2, #0
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call _pv_collect_pages
    adrp x16, g_pv_page_count
    ldr w14, [x16, :lo12:g_pv_page_count]
    cmp w14, #0
    b.le pdf_view_load.fail

pdf_view_load.loaded_ok:
    mov w14, #1
    adrp x16, g_pv_active
    str w14, [x16, :lo12:g_pv_active]
    adrp x16, g_pv_cur_page
    str wzr, [x16, :lo12:g_pv_cur_page]
    mov w14, #100
    adrp x16, g_pv_zoom_pct
    str w14, [x16, :lo12:g_pv_zoom_pct]
    adrp x16, g_pv_drawn_ops
    str wzr, [x16, :lo12:g_pv_drawn_ops]
    adrp x16, g_pv_drawn_imgs
    str wzr, [x16, :lo12:g_pv_drawn_imgs]
    mov w8, #0
    b pdf_view_load.ret

pdf_view_load.fail:
    call pdf_view_close
    mov w8, #-1
pdf_view_load.ret:
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// pdf_view_paint_toolbar(rdi=fb_ptr, esi=vp_y0) -> void
// Paints sleek 36px dark PDF viewer toolbar (#161b22 bg, #30363d bottom border):
//   Left:   [PDF] badge + filename/title
//   Center: [< Prev] [Page X / N] [Next >]
//   Right:  [-] [100%] [+]
// ----------------------------------------------------------------------------
pdf_view_paint_toolbar:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88

    mov x19, x0    // fb
    mov w21, w1    // vp_y0
    ldr w22, [x19, #16]    // mov r13d, [rbx + FB_WIDTH]  ; win_w
    mov w23, w22
    lsr w23, w23, #1    // cx = win_w / 2

// Clip to toolbar band
    mov x0, x19
    mov w1, #0
    mov w2, w21
    mov w3, w22
    mov w4, #36    // mov r8d, PDFV_TOOLBAR_H
    call fb_set_clip

// Toolbar background #161b22
    mov x0, x19
    mov w1, #0
    mov w2, w21
    mov w3, w22
    mov w4, #36    // mov r8d, PDFV_TOOLBAR_H
    movz w5, #0x1b22
    movk w5, #0xff16, lsl #16
    call fb_fill_rect

// Bottom 1px border #30363d
    mov x0, x19
    mov w1, #0
    add w2, w21, #35    // lea edx, [r12d + PDFV_TOOLBAR_H - 1]
    mov w3, w22
    mov w4, #1
    movz w5, #0x363d
    movk w5, #0xff30, lsl #16
    call fb_fill_rect

// --- Left: red [PDF] pill + title ---
    mov x0, x19
    mov w1, #12
    add w2, w21, #8
    mov w3, #36
    mov w4, #20
    movz w5, #0x3633
    movk w5, #0xffda, lsl #16
    call fb_fill_rounded_rect

    mov x0, x19
    mov w1, #18
    add w2, w21, #11
    adrp x3, s_tb_pdf
    add x3, x3, :lo12:s_tb_pdf
    mov w4, #3
    mov w5, #-1
    sub x28, x28, #16
    mov x14, #11
    str x14, [x28]
    mov x14, #1    // bold
    str x14, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16

    mov x0, x19
    mov w1, #56
    add w2, w21, #10
    adrp x3, g_pv_title
    add x3, x3, :lo12:g_pv_title
    adrp x16, g_pv_title_len
    ldr w4, [x16, :lo12:g_pv_title_len]
    movz w5, #0xedf3
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #13
    str x14, [x28]
    str xzr, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16

// --- Center: [< Prev] [Page X / N] [Next >] ---
// < Prev button: x = cx - 122, w = 68, h = 24, y = vp_y0 + 6
    mov x0, x19
    sub w1, w23, #122
    add w2, w21, #6
    mov w3, #68
    mov w4, #24
    movz w5, #0x262d
    movk w5, #0xff21, lsl #16
    call fb_fill_rounded_rect
    mov x0, x19
    sub w1, w23, #122
    add w2, w21, #6
    mov w3, #68
    mov w4, #24
    movz w5, #0x363d
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline
    movz w5, #0xedf3
    movk w5, #0xffe6, lsl #16
    adrp x16, g_pv_cur_page
    ldr w14, [x16, :lo12:g_pv_cur_page]
    cmp w14, #0
    b.gt pdf_view_paint_toolbar.prev_col_ok
    movz w5, #0x7681
    movk w5, #0xff6e, lsl #16
pdf_view_paint_toolbar.prev_col_ok:
    mov x0, x19
    sub w1, w23, #110
    add w2, w21, #11
    adrp x3, s_tb_prev
    add x3, x3, :lo12:s_tb_prev
    mov w4, #6
    sub x28, x28, #16
    mov x14, #12
    str x14, [x28]
    mov x14, #1
    str x14, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16

// Page X / N badge: x = cx - 50, w = 100, h = 24, y = vp_y0 + 6
    mov x0, x19
    sub w1, w23, #50
    add w2, w21, #6
    mov w3, #100
    mov w4, #24
    movz w5, #0x1117
    movk w5, #0xff0d, lsl #16
    call fb_fill_rounded_rect
    mov x0, x19
    sub w1, w23, #50
    add w2, w21, #6
    mov w3, #100
    mov w4, #24
    movz w5, #0x363d
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline

// Format "Page X / N" into [rsp..rsp+63]
    mov x0, x28
    adrp x1, s_tb_page
    add x1, x1, :lo12:s_tb_page
    mov w2, #5
    call mem_copy
    mov w24, #5
    adrp x16, g_pv_cur_page
    ldr w0, [x16, :lo12:g_pv_cur_page]
    add w0, w0, #1
    add x1, x28, x24
    call u64_to_dec
    add w24, w24, w8
    add x0, x28, x24
    adrp x1, s_tb_slash
    add x1, x1, :lo12:s_tb_slash
    mov w2, #3
    call mem_copy
    add w24, w24, #3
    adrp x16, g_pv_page_count
    ldr w0, [x16, :lo12:g_pv_page_count]
    add x1, x28, x24
    call u64_to_dec
    add w24, w24, w8

// Center text inside 100px badge
    mov x0, x28
    mov w1, w24
    mov w2, #12
    mov w3, #0
    call fb_measure_text_styled
    mov w3, #100
    sub w3, w3, w8
    asr w3, w3, #1
    sub w1, w23, #50
    add w1, w1, w3
    mov x0, x19
    add w2, w21, #11
    mov x3, x28
    mov w4, w24
    movz w5, #0xd1d9
    movk w5, #0xffc9, lsl #16
    sub x28, x28, #16
    mov x14, #12
    str x14, [x28]
    str xzr, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16

// Next > button: x = cx + 54, w = 68, h = 24, y = vp_y0 + 6
    mov x0, x19
    add w1, w23, #54
    add w2, w21, #6
    mov w3, #68
    mov w4, #24
    movz w5, #0x262d
    movk w5, #0xff21, lsl #16
    call fb_fill_rounded_rect
    mov x0, x19
    add w1, w23, #54
    add w2, w21, #6
    mov w3, #68
    mov w4, #24
    movz w5, #0x363d
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline
    movz w5, #0xedf3
    movk w5, #0xffe6, lsl #16
    adrp x16, g_pv_cur_page
    ldr w8, [x16, :lo12:g_pv_cur_page]
    add w8, w8, #1
    adrp x16, g_pv_page_count
    ldr w15, [x16, :lo12:g_pv_page_count]
    cmp w8, w15
    b.lt pdf_view_paint_toolbar.next_col_ok
    movz w5, #0x7681
    movk w5, #0xff6e, lsl #16
pdf_view_paint_toolbar.next_col_ok:
    mov x0, x19
    add w1, w23, #66
    add w2, w21, #11
    adrp x3, s_tb_next
    add x3, x3, :lo12:s_tb_next
    mov w4, #6
    sub x28, x28, #16
    mov x14, #12
    str x14, [x28]
    mov x14, #1
    str x14, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16

// --- Right: [-] [100%] [+] ---
// '-' button: x = win_w - 126, w = 28, h = 24
    mov x0, x19
    sub w1, w22, #126
    add w2, w21, #6
    mov w3, #28
    mov w4, #24
    movz w5, #0x262d
    movk w5, #0xff21, lsl #16
    call fb_fill_rounded_rect
    mov x0, x19
    sub w1, w22, #126
    add w2, w21, #6
    mov w3, #28
    mov w4, #24
    movz w5, #0x363d
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline
    mov x0, x19
    sub w1, w22, #115
    add w2, w21, #10
    adrp x3, s_tb_minus
    add x3, x3, :lo12:s_tb_minus
    mov w4, #1
    movz w5, #0xedf3
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #14
    str x14, [x28]
    mov x14, #1
    str x14, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16

// Zoom % badge: x = win_w - 94, w = 54, h = 24
    mov x0, x19
    sub w1, w22, #94
    add w2, w21, #6
    mov w3, #54
    mov w4, #24
    movz w5, #0x1117
    movk w5, #0xff0d, lsl #16
    call fb_fill_rounded_rect
    mov x0, x19
    sub w1, w22, #94
    add w2, w21, #6
    mov w3, #54
    mov w4, #24
    movz w5, #0x363d
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline

    adrp x16, g_pv_zoom_pct
    ldr w0, [x16, :lo12:g_pv_zoom_pct]
    mov x1, x28
    call u64_to_dec
    mov w24, w8
    mov w14, #37
    strb w14, [x28, x24]
    add w24, w24, #1
    mov x0, x28
    mov w1, w24
    mov w2, #12
    mov w3, #0
    call fb_measure_text_styled
    mov w3, #54
    sub w3, w3, w8
    asr w3, w3, #1
    sub w1, w22, #94
    add w1, w1, w3
    mov x0, x19
    add w2, w21, #11
    mov x3, x28
    mov w4, w24
    movz w5, #0xa6ff
    movk w5, #0xff58, lsl #16
    sub x28, x28, #16
    mov x14, #12
    str x14, [x28]
    mov x14, #1
    str x14, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16

// '+' button: x = win_w - 36, w = 28, h = 24
    mov x0, x19
    sub w1, w22, #36
    add w2, w21, #6
    mov w3, #28
    mov w4, #24
    movz w5, #0x262d
    movk w5, #0xff21, lsl #16
    call fb_fill_rounded_rect
    mov x0, x19
    sub w1, w22, #36
    add w2, w21, #6
    mov w3, #28
    mov w4, #24
    movz w5, #0x363d
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline
    mov x0, x19
    sub w1, w22, #26
    add w2, w21, #10
    adrp x3, s_tb_plus
    add x3, x3, :lo12:s_tb_plus
    mov w4, #1
    movz w5, #0xedf3
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #14
    str x14, [x28]
    mov x14, #1
    str x14, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16

    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// pdf_view_render_page(rdi=fb_ptr, esi=vp_y0, edx=vp_h, ecx=scroll_y) -> eax
// Paints dark desk (#21262d) + shadowed white PDF page + rendered content + toolbar.
// Returns total scrollable content height in px.
// ----------------------------------------------------------------------------
pdf_view_render_page:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104

    cbz x0, pdf_view_render_page.ret_zero
    adrp x16, g_pv_active
    ldr w14, [x16, :lo12:g_pv_active]
    cbz w14, pdf_view_render_page.ret_zero
    adrp x16, g_pv_page_count
    ldr w14, [x16, :lo12:g_pv_page_count]
    cmp w14, #0
    b.le pdf_view_render_page.ret_zero

    mov x19, x0    // fb
    adrp x16, g_pv_fb
    str x19, [x16, :lo12:g_pv_fb]
    mov w21, w1    // vp_y0
    mov w22, w2    // vp_h
    mov w23, w3    // scroll_y
    str w21, [x28]
    str w22, [x28, #4]
    str w23, [x28, #8]

// Clip to viewport and paint dark desk background #21262d
    mov x0, x19
    mov w1, #0
    mov w2, w21
    ldr w3, [x19, #16]    // mov ecx, [rbx + FB_WIDTH]
    mov w4, w22
    call fb_set_clip

    mov x0, x19
    mov w1, #0
    mov w2, w21
    ldr w3, [x19, #16]    // mov ecx, [rbx + FB_WIDTH]
    mov w4, w22
    movz w5, #0x262d
    movk w5, #0xff21, lsl #16
    call fb_fill_rect

// Look up current PageEntry
    adrp x16, g_pv_cur_page
    ldr w8, [x16, :lo12:g_pv_cur_page]
    adrp x16, g_pv_page_count
    ldr w15, [x16, :lo12:g_pv_page_count]
    cmp w8, w15
    b.lt pdf_view_render_page.pg_idx_ok
    mov w8, #0
    adrp x16, g_pv_cur_page
    str w8, [x16, :lo12:g_pv_cur_page]
pdf_view_render_page.pg_idx_ok:
    lsl x8, x8, #6    // * PG_SIZE (64)
    adrp x24, g_pv_pages
    add x24, x24, :lo12:g_pv_pages
    add x24, x24, x8    // r15 = PageEntry*
    str x24, [x28, #16]

// Compute scale = (zoom_pct / 100.0) * (96.0 / 72.0)
    adrp x16, g_pv_zoom_pct
    ldr w14, [x16, :lo12:g_pv_zoom_pct]
    scvtf d0, w14
    adrp x16, pv_d100
    ldr d16, [x16, :lo12:pv_d100]
    fdiv d0, d0, d16
    adrp x16, pv_d96_72
    ldr d16, [x16, :lo12:pv_d96_72]
    fmul d0, d0, d16
    str d0, [x28, #24]    // scale

// page_w_pt = mb_x1 - mb_x0, page_h_pt = mb_y1 - mb_y0
    ldr d1, [x24, #40]    // movsd xmm1, [r15 + PG_MB_X1]
    ldr d16, [x24, #24]    // subsd xmm1, [r15 + PG_MB_X0]
    fsub d1, d1, d16
    adrp x16, pv_d1
    ldr d16, [x16, :lo12:pv_d1]
    fcmp d1, d16
    b.ge pdf_view_render_page.pw_ok
    adrp x16, pv_d612
    ldr d1, [x16, :lo12:pv_d612]
pdf_view_render_page.pw_ok:
    ldr d2, [x24, #48]    // movsd xmm2, [r15 + PG_MB_Y1]
    ldr d16, [x24, #32]    // subsd xmm2, [r15 + PG_MB_Y0]
    fsub d2, d2, d16
    adrp x16, pv_d1
    ldr d16, [x16, :lo12:pv_d1]
    fcmp d2, d16
    b.ge pdf_view_render_page.ph_ok
    adrp x16, pv_d792
    ldr d2, [x16, :lo12:pv_d792]
pdf_view_render_page.ph_ok:
    fmul d1, d1, d0
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d1, d1, d16
    fmov x12, d1    // page_w_px
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d1
    tbnz w12, #31, .Lt27
    mov w8, #0x80000000
.Lt27:
    cmp w8, #16
    b.ge pdf_view_render_page.pwx_min
    mov w8, #16
pdf_view_render_page.pwx_min:
    cmp w8, #8192
    b.le pdf_view_render_page.pwx_max
    mov w8, #8192
pdf_view_render_page.pwx_max:
    str w8, [x28, #32]    // page_w_px

    fmul d2, d2, d0
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d2, d2, d16
    fmov x12, d2    // page_h_px
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d2
    tbnz w12, #31, .Lt28
    mov w3, #0x80000000
.Lt28:
    cmp w3, #16
    b.ge pdf_view_render_page.phx_min
    mov w3, #16
pdf_view_render_page.phx_min:
    cmp w3, #8192
    b.le pdf_view_render_page.phx_max
    mov w3, #8192
pdf_view_render_page.phx_max:
    str w3, [x28, #36]    // page_h_px

// Center page horizontally in framebuffer
    ldr w2, [x19, #16]    // mov edx, [rbx + FB_WIDTH]
    sub w2, w2, w8
    asr w2, w2, #1
    cmp w2, #16
    b.ge pdf_view_render_page.px_ok
    mov w2, #16
pdf_view_render_page.px_ok:
    str w2, [x28, #40]    // page_x

// page_y = vp_y0 + PDFV_TOOLBAR_H + PDFV_PAGE_TOP_PAD - scroll_y
    mov w8, w21
    add w8, w8, #56    // add eax, PDFV_TOOLBAR_H + PDFV_PAGE_TOP_PAD
    sub w8, w8, w23
    str w8, [x28, #44]    // page_y

// Total scrollable content height
    ldr w8, [x28, #36]
    add w8, w8, #84    // add eax, PDFV_TOOLBAR_H + PDFV_PAGE_TOP_PAD + PDFV_PAGE_BOT_PAD
    str w8, [x28, #48]    // total_content_h

// Clip to content area below toolbar
    mov w2, w21
    add w2, w2, #36    // add edx, PDFV_TOOLBAR_H
    mov w4, w22
    sub w4, w4, #36    // sub r8d, PDFV_TOOLBAR_H
    cmp w4, #0
    b.le pdf_view_render_page.paint_tb

    mov x0, x19
    mov w1, #0
    ldr w3, [x19, #16]    // mov ecx, [rbx + FB_WIDTH]
    call fb_set_clip

// Soft drop shadow behind white PDF page sheet
    mov x0, x19
    ldr w1, [x28, #40]
    ldr w2, [x28, #44]
    ldr w3, [x28, #32]
    ldr w4, [x28, #36]
    mov w5, #0    // sx = 0
    sub x28, x28, #48
    mov x14, #4    // sy = 4
    str x14, [x28]
    mov x14, #14    // blur = 14
    str x14, [x28, #8]
    str xzr, [x28, #16]    // spread = 0
    movz x14, #0x5500, lsl #16    // col
    str x14, [x28, #24]
    mov x14, #2    // radius = 2
    str x14, [x28, #32]
    call fb_draw_box_shadow
    add x28, x28, #48

// White page sheet + subtle border
    mov x0, x19
    ldr w1, [x28, #40]
    ldr w2, [x28, #44]
    ldr w3, [x28, #32]
    ldr w4, [x28, #36]
    mov w5, #-1
    call fb_fill_rect

    mov x0, x19
    ldr w1, [x28, #40]
    ldr w2, [x28, #44]
    ldr w3, [x28, #32]
    ldr w4, [x28, #36]
    movz w5, #0x363d
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline

// Compute page clip rect intersected with viewport content area
    ldr w8, [x28, #40]    // cx0 = max(0, page_x)
    cmp w8, #0
    b.pl pdf_view_render_page.cx0_ok
    mov w8, #0
pdf_view_render_page.cx0_ok:
    ldr w3, [x28, #40]
    ldr w15, [x28, #32]    // cx1 = min(fb_w, page_x + page_w_px)
    add w3, w3, w15
    ldr w15, [x19, #16]    // cmp ecx, [rbx + FB_WIDTH]
    cmp w3, w15
    b.le pdf_view_render_page.cx1_ok
    ldr w3, [x19, #16]    // mov ecx, [rbx + FB_WIDTH]
pdf_view_render_page.cx1_ok:
    ldr w2, [x28, #44]    // cy0 = max(vp_y0 + 36, page_y)
    mov w1, w21
    add w1, w1, #36    // add esi, PDFV_TOOLBAR_H
    cmp w2, w1
    csel w2, w1, w2, lt
    ldr w4, [x28, #44]
    ldr w15, [x28, #36]    // cy1 = min(vp_y0 + vp_h, page_y + page_h_px)
    add w4, w4, w15
    mov w1, w21
    add w1, w1, w22
    cmp w4, w1
    csel w4, w1, w4, gt
    ldr w15, [x19, #20]    // cmp r8d, [rbx + FB_HEIGHT]
    cmp w4, w15
    ldr w14, [x19, #20]    // cmovg r8d, [rbx + FB_HEIGHT]
    csel w4, w14, w4, gt

    adrp x16, g_pv_vp_x0
    str w8, [x16, :lo12:g_pv_vp_x0]
    adrp x16, g_pv_vp_y0
    str w2, [x16, :lo12:g_pv_vp_y0]
    adrp x16, g_pv_vp_x1
    str w3, [x16, :lo12:g_pv_vp_x1]
    adrp x16, g_pv_vp_y1
    str w4, [x16, :lo12:g_pv_vp_y1]

    cmp w8, w3
    b.ge pdf_view_render_page.paint_tb
    cmp w2, w4
    b.ge pdf_view_render_page.paint_tb

    mov x0, x19
    mov w1, w8
// edx = cy0
    sub w3, w3, w8
    sub w4, w4, w2
    call fb_set_clip

// Initialize Graphics State #0
    adrp x16, g_pv_gdepth
    str wzr, [x16, :lo12:g_pv_gdepth]
    adrp x16, g_pv_seg_cnt
    str wzr, [x16, :lo12:g_pv_seg_cnt]
    adrp x16, g_pv_has_cur
    str wzr, [x16, :lo12:g_pv_has_cur]
    adrp x16, g_pv_pending_clip
    str wzr, [x16, :lo12:g_pv_pending_clip]
    adrp x16, g_pv_in_text
    str wzr, [x16, :lo12:g_pv_in_text]
    adrp x16, g_pv_form_depth
    str wzr, [x16, :lo12:g_pv_form_depth]
    adrp x16, g_pv_drawn_ops
    str wzr, [x16, :lo12:g_pv_drawn_ops]
    adrp x16, g_pv_drawn_imgs
    str wzr, [x16, :lo12:g_pv_drawn_imgs]
    movi v0.2d, #0
    adrp x16, g_pv_tl
    str d0, [x16, :lo12:g_pv_tl]

    call _pv_cur_gs    // rax = gs0
    ldr d0, [x28, #24]    // scale
    str d0, [x8]    // movsd [rax + GS_A], xmm0
    movi v1.2d, #0
    str d1, [x8, #8]    // movsd [rax + GS_B], xmm1
    str d1, [x8, #16]    // movsd [rax + GS_C], xmm1
    mov v2.d[0], v0.d[0]
    adrp x16, pv_dneg1
    ldr d16, [x16, :lo12:pv_dneg1]
    fmul d2, d2, d16
    str d2, [x8, #24]    // movsd [rax + GS_D], xmm2  ; -scale
// e = page_x - mb_x0 * scale
    ldr w14, [x28, #40]
    scvtf d3, w14
    ldr d4, [x24, #24]    // movsd xmm4, [r15 + PG_MB_X0]
    fmul d4, d4, d0
    fsub d3, d3, d4
    str d3, [x8, #32]    // movsd [rax + GS_E], xmm3
// f = page_y + mb_y1 * scale
    ldr w14, [x28, #44]
    scvtf d3, w14
    ldr d4, [x24, #48]    // movsd xmm4, [r15 + PG_MB_Y1]
    fmul d4, d4, d0
    fadd d3, d3, d4
    str d3, [x8, #40]    // movsd [rax + GS_F], xmm3

    mov w14, #0xff000000    // mov dword [rax + GS_FILL_COL], 0xFF000000
    str w14, [x8, #48]
    mov w14, #0xff000000    // mov dword [rax + GS_STROKE_COL], 0xFF000000
    str w14, [x8, #52]
    adrp x16, pv_d1
    ldr d0, [x16, :lo12:pv_d1]
    str d0, [x8, #56]    // movsd [rax + GS_LINE_W], xmm0
    adrp x16, pv_d12
    ldr d0, [x16, :lo12:pv_d12]
    str d0, [x8, #64]    // movsd [rax + GS_FONT_SIZE], xmm0
    str wzr, [x8, #72]    // mov dword [rax + GS_FONT_STYLE], 0
    adrp x16, g_pv_vp_x0
    ldr w3, [x16, :lo12:g_pv_vp_x0]
    str w3, [x8, #76]    // mov [rax + GS_CLIP_X0], ecx
    adrp x16, g_pv_vp_y0
    ldr w3, [x16, :lo12:g_pv_vp_y0]
    str w3, [x8, #80]    // mov [rax + GS_CLIP_Y0], ecx
    adrp x16, g_pv_vp_x1
    ldr w3, [x16, :lo12:g_pv_vp_x1]
    str w3, [x8, #84]    // mov [rax + GS_CLIP_X1], ecx
    adrp x16, g_pv_vp_y1
    ldr w3, [x16, :lo12:g_pv_vp_y1]
    str w3, [x8, #88]    // mov [rax + GS_CLIP_Y1], ecx

// Resolve page /Resources dict
    adrp x16, g_pv_res_ptr
    str xzr, [x16, :lo12:g_pv_res_ptr]
    adrp x16, g_pv_res_end
    str xzr, [x16, :lo12:g_pv_res_end]
    ldr w0, [x24, #4]    // mov edi, [r15 + PG_RES_OBJ]
    cbz w0, pdf_view_render_page.res_from_ptr
    add x1, x28, #56
    call _pv_resolve_obj
    cbz x8, pdf_view_render_page.open_page
    adrp x16, g_pv_res_ptr
    str x8, [x16, :lo12:g_pv_res_ptr]
    mov x0, x8
    ldr x1, [x28, #56]
    call _pv_skip_value
    adrp x16, g_pv_res_end
    str x8, [x16, :lo12:g_pv_res_end]
    b pdf_view_render_page.open_page
pdf_view_render_page.res_from_ptr:
    ldr x8, [x24, #8]    // mov rax, [r15 + PG_RES_PTR]
    cbz x8, pdf_view_render_page.open_page
    adrp x16, g_pv_res_ptr
    str x8, [x16, :lo12:g_pv_res_ptr]
    ldr x15, [x24, #16]    // add rax, [r15 + PG_RES_LEN]
    add x8, x8, x15
    adrp x16, g_pv_res_end
    str x8, [x16, :lo12:g_pv_res_end]

pdf_view_render_page.open_page:
// Resolve page dictionary and execute /Contents
    ldr w0, [x24]    // mov edi, [r15 + PG_OBJ_NUM]
    add x1, x28, #56
    call _pv_resolve_obj
    cbz x8, pdf_view_render_page.paint_tb
    mov x23, x8    // page dict_start
    mov x0, x23
    ldr x1, [x28, #56]
    call _pv_skip_value
    mov x1, x8    // page dict_end
    mov x0, x23
    adrp x2, k_Contents
    add x2, x2, :lo12:k_Contents
    call _pv_dict_find
    cbz x8, pdf_view_render_page.paint_tb

    mov x23, x8    // cont_val
    mov x24, x2    // cont_end

// Case 1: /Contents N G R (could resolve to stream OR array of stream refs!)
    mov x0, x23
    mov x1, x24
    call _pv_check_ref
    cbz w8, pdf_view_render_page.chk_cont_arr
    str w8, [x28, #64]    // obj_num
    mov w0, w8
    add x1, x28, #56
    call _pv_resolve_obj
    cbz x8, pdf_view_render_page.paint_tb
    ldrb w14, [x8]
    cmp w14, #91
    b.eq pdf_view_render_page.cont_is_arr_resolved
// Single content stream object!
    ldr w0, [x28, #64]
    call _pv_exec_content_obj
    b pdf_view_render_page.paint_tb

pdf_view_render_page.cont_is_arr_resolved:
    mov x23, x8
    ldr x24, [x28, #56]

pdf_view_render_page.chk_cont_arr:
    mov x0, x23
    mov x1, x24
    call _pv_skip_ws
    cmp x8, x24
    b.hs pdf_view_render_page.paint_tb
    ldrb w14, [x8]
    cmp w14, #91
    b.ne pdf_view_render_page.paint_tb
    add x8, x8, #1
    str x8, [x28, #72]    // arr_cur
    str x24, [x28, #80]    // arr_end

pdf_view_render_page.cont_arr_lp:
    ldr x0, [x28, #72]
    ldr x1, [x28, #80]
    call _pv_skip_ws
    str x8, [x28, #72]
    ldr x15, [x28, #80]
    cmp x8, x15
    b.hs pdf_view_render_page.paint_tb
    ldrb w14, [x8]
    cmp w14, #93
    b.eq pdf_view_render_page.paint_tb

    mov x0, x8
    ldr x1, [x28, #80]
    call _pv_skip_value
    str x8, [x28, #88]    // next_cur
    ldr x0, [x28, #72]
    mov x1, x8
    call _pv_check_ref
    ldr x3, [x28, #88]
    str x3, [x28, #72]
    cbz w8, pdf_view_render_page.cont_arr_lp
    mov w0, w8
    call _pv_exec_content_obj
    b pdf_view_render_page.cont_arr_lp

pdf_view_render_page.paint_tb:
    mov x0, x19
    ldr w1, [x28]
    call pdf_view_paint_toolbar

    mov x0, x19
    call fb_clear_clip

    ldr w8, [x28, #48]    // total_content_h
    b pdf_view_render_page.ret

pdf_view_render_page.ret_zero:
    mov w8, #0
pdf_view_render_page.ret:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// pdf_view_handle_click(edi=win_x, esi=win_y, edx=vp_y0, ecx=win_w) -> eax
// Returns 1 if handled & needs repaint, 0 otherwise.
// ----------------------------------------------------------------------------
pdf_view_handle_click:
    adrp x16, g_pv_active
    ldr w14, [x16, :lo12:g_pv_active]
    cbz w14, pdf_view_handle_click.not_handled

// Check toolbar Y range [vp_y0 .. vp_y0 + 36)
    mov w8, w1
    subs w8, w8, w2
    b.mi pdf_view_handle_click.not_handled
    cmp w8, #36    // cmp eax, PDFV_TOOLBAR_H
    b.ge pdf_view_handle_click.not_handled

    mov w4, w3
    lsr w4, w4, #1    // cx = win_w / 2

// < Prev button: [cx - 122 .. cx - 54)
    sub w8, w4, #122
    cmp w0, w8
    b.lt pdf_view_handle_click.chk_next
    sub w8, w4, #54
    cmp w0, w8
    b.ge pdf_view_handle_click.chk_next
    adrp x16, g_pv_cur_page
    ldr w14, [x16, :lo12:g_pv_cur_page]
    cmp w14, #0
    b.le pdf_view_handle_click.not_handled
    adrp x16, g_pv_cur_page
    ldr w14, [x16, :lo12:g_pv_cur_page]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_pv_cur_page]
    mov w8, #1
    return

pdf_view_handle_click.chk_next:
// Next > button: [cx + 54 .. cx + 122)
    add w8, w4, #54
    cmp w0, w8
    b.lt pdf_view_handle_click.chk_zout
    add w8, w4, #122
    cmp w0, w8
    b.ge pdf_view_handle_click.chk_zout
    adrp x16, g_pv_cur_page
    ldr w8, [x16, :lo12:g_pv_cur_page]
    add w8, w8, #1
    adrp x16, g_pv_page_count
    ldr w15, [x16, :lo12:g_pv_page_count]
    cmp w8, w15
    b.ge pdf_view_handle_click.not_handled
    adrp x16, g_pv_cur_page
    str w8, [x16, :lo12:g_pv_cur_page]
    mov w8, #1
    return

pdf_view_handle_click.chk_zout:
// Zoom '-' button: [win_w - 126 .. win_w - 98)
    sub w8, w3, #126
    cmp w0, w8
    b.lt pdf_view_handle_click.chk_zreset
    sub w8, w3, #98
    cmp w0, w8
    b.ge pdf_view_handle_click.chk_zreset
    adrp x16, g_pv_zoom_pct
    ldr w8, [x16, :lo12:g_pv_zoom_pct]
    cmp w8, #50
    b.le pdf_view_handle_click.not_handled
    sub w8, w8, #25
    cmp w8, #50
    b.ge pdf_view_handle_click.zo_ok
    mov w8, #50
pdf_view_handle_click.zo_ok:
    adrp x16, g_pv_zoom_pct
    str w8, [x16, :lo12:g_pv_zoom_pct]
    mov w8, #1
    return

pdf_view_handle_click.chk_zreset:
// Zoom % badge: [win_w - 94 .. win_w - 40) -> reset to 100%
    sub w8, w3, #94
    cmp w0, w8
    b.lt pdf_view_handle_click.chk_zin
    sub w8, w3, #40
    cmp w0, w8
    b.ge pdf_view_handle_click.chk_zin
    adrp x16, g_pv_zoom_pct
    ldr w14, [x16, :lo12:g_pv_zoom_pct]
    cmp w14, #100
    b.eq pdf_view_handle_click.not_handled
    mov w14, #100
    adrp x16, g_pv_zoom_pct
    str w14, [x16, :lo12:g_pv_zoom_pct]
    mov w8, #1
    return

pdf_view_handle_click.chk_zin:
// Zoom '+' button: [win_w - 36 .. win_w - 8)
    sub w8, w3, #36
    cmp w0, w8
    b.lt pdf_view_handle_click.not_handled
    sub w8, w3, #8
    cmp w0, w8
    b.ge pdf_view_handle_click.not_handled
    adrp x16, g_pv_zoom_pct
    ldr w8, [x16, :lo12:g_pv_zoom_pct]
    cmp w8, #200
    b.ge pdf_view_handle_click.not_handled
    add w8, w8, #25
    cmp w8, #200
    b.le pdf_view_handle_click.zi_ok
    mov w8, #200
pdf_view_handle_click.zi_ok:
    adrp x16, g_pv_zoom_pct
    str w8, [x16, :lo12:g_pv_zoom_pct]
    mov w8, #1
    return

pdf_view_handle_click.not_handled:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// pdf_view_handle_key(edi=key) -> eax (1 if handled & needs repaint, 0 else)
// Handles Left/Right/PgUp/PgDn/Home/End (page nav) and +/-/0 (zoom).
// ----------------------------------------------------------------------------
pdf_view_handle_key:
    adrp x16, g_pv_active
    ldr w14, [x16, :lo12:g_pv_active]
    cbz w14, pdf_view_handle_key.no

    cmp w0, #263    // cmp edi, UIKEY_LEFT
    b.eq pdf_view_handle_key.prev
    cmp w0, #265    // cmp edi, UIKEY_PGUP
    b.eq pdf_view_handle_key.prev
    cmp w0, #264    // cmp edi, UIKEY_RIGHT
    b.eq pdf_view_handle_key.next
    cmp w0, #266    // cmp edi, UIKEY_PGDN
    b.eq pdf_view_handle_key.next
    cmp w0, #267    // cmp edi, UIKEY_HOME
    b.eq pdf_view_handle_key.first
    cmp w0, #268    // cmp edi, UIKEY_END
    b.eq pdf_view_handle_key.last
    cmp w0, #43
    b.eq pdf_view_handle_key.zin
    cmp w0, #61
    b.eq pdf_view_handle_key.zin
    cmp w0, #45
    b.eq pdf_view_handle_key.zout
    cmp w0, #95
    b.eq pdf_view_handle_key.zout
    cmp w0, #48
    b.eq pdf_view_handle_key.zreset
    b pdf_view_handle_key.no

pdf_view_handle_key.prev:
    adrp x16, g_pv_cur_page
    ldr w14, [x16, :lo12:g_pv_cur_page]
    cmp w14, #0
    b.le pdf_view_handle_key.no
    adrp x16, g_pv_cur_page
    ldr w14, [x16, :lo12:g_pv_cur_page]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_pv_cur_page]
    mov w8, #1
    return

pdf_view_handle_key.next:
    adrp x16, g_pv_cur_page
    ldr w8, [x16, :lo12:g_pv_cur_page]
    add w8, w8, #1
    adrp x16, g_pv_page_count
    ldr w15, [x16, :lo12:g_pv_page_count]
    cmp w8, w15
    b.ge pdf_view_handle_key.no
    adrp x16, g_pv_cur_page
    str w8, [x16, :lo12:g_pv_cur_page]
    mov w8, #1
    return

pdf_view_handle_key.first:
    adrp x16, g_pv_cur_page
    ldr w14, [x16, :lo12:g_pv_cur_page]
    cbz w14, pdf_view_handle_key.no
    adrp x16, g_pv_cur_page
    str wzr, [x16, :lo12:g_pv_cur_page]
    mov w8, #1
    return

pdf_view_handle_key.last:
    adrp x16, g_pv_page_count
    ldr w8, [x16, :lo12:g_pv_page_count]
    subs w8, w8, #1
    b.mi pdf_view_handle_key.no
    adrp x16, g_pv_cur_page
    ldr w15, [x16, :lo12:g_pv_cur_page]
    cmp w8, w15
    b.eq pdf_view_handle_key.no
    adrp x16, g_pv_cur_page
    str w8, [x16, :lo12:g_pv_cur_page]
    mov w8, #1
    return

pdf_view_handle_key.zin:
    adrp x16, g_pv_zoom_pct
    ldr w8, [x16, :lo12:g_pv_zoom_pct]
    cmp w8, #200
    b.ge pdf_view_handle_key.no
    add w8, w8, #25
    cmp w8, #200
    b.le pdf_view_handle_key.zi_s
    mov w8, #200
pdf_view_handle_key.zi_s:
    adrp x16, g_pv_zoom_pct
    str w8, [x16, :lo12:g_pv_zoom_pct]
    mov w8, #1
    return

pdf_view_handle_key.zout:
    adrp x16, g_pv_zoom_pct
    ldr w8, [x16, :lo12:g_pv_zoom_pct]
    cmp w8, #50
    b.le pdf_view_handle_key.no
    sub w8, w8, #25
    cmp w8, #50
    b.ge pdf_view_handle_key.zo_s
    mov w8, #50
pdf_view_handle_key.zo_s:
    adrp x16, g_pv_zoom_pct
    str w8, [x16, :lo12:g_pv_zoom_pct]
    mov w8, #1
    return

pdf_view_handle_key.zreset:
    adrp x16, g_pv_zoom_pct
    ldr w14, [x16, :lo12:g_pv_zoom_pct]
    cmp w14, #100
    b.eq pdf_view_handle_key.no
    mov w14, #100
    adrp x16, g_pv_zoom_pct
    str w14, [x16, :lo12:g_pv_zoom_pct]
    mov w8, #1
    return

pdf_view_handle_key.no:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// pdf_view_get_info(rdi=out_info_32b) -> eax (active)
// [0]=active, [4]=cur_page, [8]=page_count, [12]=zoom_pct,
// [16]=page_w_pt, [20]=page_h_pt, [24]=drawn_ops, [28]=drawn_imgs
// ----------------------------------------------------------------------------
pdf_view_get_info:
    cbz x0, pdf_view_get_info.ret_act
    adrp x16, g_pv_active
    ldr w8, [x16, :lo12:g_pv_active]
    str w8, [x0]
    adrp x16, g_pv_cur_page
    ldr w8, [x16, :lo12:g_pv_cur_page]
    str w8, [x0, #4]
    adrp x16, g_pv_page_count
    ldr w8, [x16, :lo12:g_pv_page_count]
    str w8, [x0, #8]
    adrp x16, g_pv_zoom_pct
    ldr w8, [x16, :lo12:g_pv_zoom_pct]
    str w8, [x0, #12]
    adrp x16, g_pv_drawn_ops
    ldr w8, [x16, :lo12:g_pv_drawn_ops]
    str w8, [x0, #24]
    adrp x16, g_pv_drawn_imgs
    ldr w8, [x16, :lo12:g_pv_drawn_imgs]
    str w8, [x0, #28]

// Page width & height in points
    mov w3, #0
    mov w2, #0
    adrp x16, g_pv_page_count
    ldr w14, [x16, :lo12:g_pv_page_count]
    cmp w14, #0
    b.le pdf_view_get_info.put_wh
    adrp x16, g_pv_cur_page
    ldr w8, [x16, :lo12:g_pv_cur_page]
    adrp x16, g_pv_page_count
    ldr w15, [x16, :lo12:g_pv_page_count]
    cmp w8, w15
    b.ge pdf_view_get_info.put_wh
    lsl x8, x8, #6
    adrp x4, g_pv_pages
    add x4, x4, :lo12:g_pv_pages
    add x4, x4, x8
    ldr d0, [x4, #40]    // movsd xmm0, [r8 + PG_MB_X1]
    ldr d16, [x4, #24]    // subsd xmm0, [r8 + PG_MB_X0]
    fsub d0, d0, d16
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d0
    tbnz w12, #31, .Lt29
    mov w3, #0x80000000
.Lt29:
    ldr d1, [x4, #48]    // movsd xmm1, [r8 + PG_MB_Y1]
    ldr d16, [x4, #32]    // subsd xmm1, [r8 + PG_MB_Y0]
    fsub d1, d1, d16
    adrp x16, pv_dhalf
    ldr d16, [x16, :lo12:pv_dhalf]
    fadd d1, d1, d16
    fmov x12, d1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w2, d1
    tbnz w12, #31, .Lt30
    mov w2, #0x80000000
.Lt30:
pdf_view_get_info.put_wh:
    str w3, [x0, #16]
    str w2, [x0, #20]

pdf_view_get_info.ret_act:
    adrp x16, g_pv_active
    ldr w8, [x16, :lo12:g_pv_active]
    return
