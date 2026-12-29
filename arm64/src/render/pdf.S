// Translated from src/render/pdf.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/pdf.asm - Pure x86-64 Assembly Standards-Compliant PDF 1.4 Generator
// Zero C, zero libc, zero Cairo/Poppler.
// Exports BS_LAYOUT & BS_DOC directly to PDF 1.4 with vector geometry, Type1 fonts
// (/Helvetica + /Courier), embedded DeviceRGB Image/Canvas XObjects, clickable URI
// Link annotations, and exact ISO 32000-1 20-byte xref table entries.

// PdfBuf descriptor (24 bytes)

// Registered Image XObject entry (32 bytes)

// Registered Link Annotation entry (32 bytes)

.section .rodata, "a", %progbits
.balign 4
.balign 4
pf_margin_x:
    .word 0x41e00000
pf_page_w_in:
    .word 0x440b0000    // 612 - 2*28
pf_top_y:
    .word 0x443f0000    // 792 - 28
pf_min_y:
    .word 0x41800000
pf_max_y:
    .word 0x44450000
pf_min_vpw:
    .word 0x44160000
pf_100:
    .word 0x42c80000
pf_inv255:
    .word 0x3b808080    // 1.0 / 255.0
pf_text_sz1:
    .word 0x41400000
pf_text_sz2:
    .word 0x41b00000
pf_ascent1:
    .word 0x41500000
pf_ascent2:
    .word 0x41c00000
pf_min_font:
    .word 0x40d00000
pf_max_font:
    .word 0x41e00000
pf_hline_h:
    .word 0x3f400000
pf_pad_btn:
    .word 0x40c00000

s_pdf_hdr:
    .ascii "%PDF-1.4"
    .byte 10, 0x25, 226, 227, 207, 211, 10, 0
s_obj1:
    .ascii "1 0 obj"
    .byte 10
    .ascii "<< /Type /Catalog /Pages 2 0 R >>"
    .byte 10
    .ascii "endobj"
    .byte 10, 0
s_obj2:
    .ascii "2 0 obj"
    .byte 10
    .ascii "<< /Type /Pages /Kids [3 0 R] /Count 1 >>"
    .byte 10
    .ascii "endobj"
    .byte 10, 0
s_obj3_a:
    .ascii "3 0 obj"
    .byte 10
    .ascii "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R /F2 5 0 R >>"
    .byte 0
s_obj3_xobj:
    .ascii " /XObject <<"
    .byte 0
s_obj3_xend:
    .ascii " >>"
    .byte 0
s_obj3_cont:
    .ascii " >> /Contents 6 0 R"
    .byte 0
s_obj3_ann:
    .ascii " /Annots ["
    .byte 0
s_obj3_aend:
    .byte 0x5d, 0
s_obj3_end:
    .ascii " >>"
    .byte 10
    .ascii "endobj"
    .byte 10, 0
s_obj4:
    .ascii "4 0 obj"
    .byte 10
    .ascii "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>"
    .byte 10
    .ascii "endobj"
    .byte 10, 0
s_obj5:
    .ascii "5 0 obj"
    .byte 10
    .ascii "<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>"
    .byte 10
    .ascii "endobj"
    .byte 10, 0
s_obj6_a:
    .ascii "6 0 obj"
    .byte 10
    .ascii "<< /Length "
    .byte 0
s_stream_st:
    .ascii " >>"
    .byte 10
    .ascii "stream"
    .byte 10, 0
s_stream_en:
    .byte 10
    .ascii "endstream"
    .byte 10
    .ascii "endobj"
    .byte 10, 0
s_im_prefix:
    .ascii " /Im"
    .byte 0
s_ref_tail:
    .ascii " 0 R"
    .byte 0
s_obj_hdr_t:
    .ascii " 0 obj"
    .byte 10, 0
s_img_a:
    .ascii "<< /Type /XObject /Subtype /Image /Width "
    .byte 0
s_img_b:
    .ascii " /Height "
    .byte 0
s_img_c:
    .ascii " /ColorSpace /DeviceRGB /BitsPerComponent 8 /Length "
    .byte 0
s_lnk_a:
    .ascii "<< /Type /Annot /Subtype /Link /Rect ["
    .byte 0
s_lnk_b:
    .ascii "] /Border [0 0 0] /A << /S /URI /URI "
    .byte 0
s_lnk_c:
    .ascii " >> >>"
    .byte 10
    .ascii "endobj"
    .byte 10, 0
s_xref_a:
    .ascii "xref"
    .byte 10
    .ascii "0 "
    .byte 0
s_xref_free:
    .ascii "0000000000 65535 f "
    .byte 10, 0
s_xref_used:
    .ascii " 00000 n "
    .byte 10, 0
s_trailer_a:
    .ascii "trailer"
    .byte 10
    .ascii "<< /Size "
    .byte 0
s_trailer_b:
    .ascii " /Root 1 0 R >>"
    .byte 10
    .ascii "startxref"
    .byte 10, 0
s_eof:
    .byte 10
    .ascii "%%EOF"
    .byte 10, 0

s_attr_href:
    .ascii "href"
    .byte 0
s_rg_fill:
    .ascii " rg"
    .byte 10, 0
s_rg_stroke:
    .ascii " RG"
    .byte 10, 0
s_re_f:
    .ascii " re f"
    .byte 10, 0
s_re_s:
    .ascii " 0.75 w "
    .byte 0
s_re_s_end:
    .ascii " re S"
    .byte 10, 0
s_bt_f1:
    .ascii "BT /F1 "
    .byte 0
s_bt_f2:
    .ascii "BT /F2 "
    .byte 0
s_tf:
    .ascii " Tf "
    .byte 0
s_td:
    .ascii " Td "
    .byte 0
s_tj_et:
    .ascii " Tj ET"
    .byte 10, 0
s_q_cm_a:
    .ascii "q "
    .byte 0
s_q_cm_b:
    .ascii " 0 0 "
    .byte 0
s_q_cm_c:
    .ascii " cm /Im"
    .byte 0
s_q_cm_d:
    .ascii " Do Q"
    .byte 10, 0
s_white_bg:
    .ascii "1 1 1 rg 0 0 612 792 re f"
    .byte 10, 0
s_input_bg:
    .ascii "0.99 0.99 1 rg "
    .byte 0
s_input_bd:
    .ascii "0.75 0.78 0.82 RG 0.75 w "
    .byte 0

.section .text, "ax", %progbits
.balign 16

.global pdf_export_file

// ============================================================================
// Buffer Append Helpers (all take rdi = PdfBuf*)
// ============================================================================

_pb_byte:
    ldr x8, [x0, #8]    // mov rax, [rdi + PBUF_LEN]
    ldr x15, [x0, #16]    // cmp rax, [rdi + PBUF_CAP]
    cmp x8, x15
    b.hs _pb_byte.full
    ldr x3, [x0]    // mov rcx, [rdi + PBUF_PTR]
    strb w1, [x3, x8]
    add x8, x8, #1
    str x8, [x0, #8]    // mov [rdi + PBUF_LEN], rax
_pb_byte.full:
    return

_pb_bytes:
// rdi=buf, rsi=src, rdx=len
    cbz x2, _pb_bytes.done
    ldr x8, [x0, #8]    // mov rax, [rdi + PBUF_LEN]
    add x3, x8, x2
    ldr x15, [x0, #16]    // cmp rcx, [rdi + PBUF_CAP]
    cmp x3, x15
    b.hi _pb_bytes.done
    stp x2, x0, [x28, #-16]!
    ldr x0, [x0]    // mov rdi, [rdi + PBUF_PTR]
    add x0, x0, x8
    call mem_copy
    ldp x2, x0, [x28], #16
    ldr x14, [x0, #8]    // add [rdi + PBUF_LEN], rdx
    add x14, x14, x2
    str x14, [x0, #8]
_pb_bytes.done:
    return

_pb_cstr:
// rdi=buf, rsi=cstr
    mov w2, #0
_pb_cstr.len_lp:
    ldrb w14, [x1, x2]
    cbz w14, _pb_cstr.copy
    add x2, x2, #1
    b _pb_cstr.len_lp
_pb_cstr.copy:
    b _pb_bytes

_pb_u64:
// rdi=buf, rsi=val
    str x19, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x8, x1
    add x4, x28, #24
    mov w3, #0
    mov w5, #10
    cbnz x8, _pb_u64.div_lp
    sub x4, x4, #1
    mov w14, #48
    strb w14, [x4]
    mov w3, #1
    b _pb_u64.emit
_pb_u64.div_lp:
    mov w2, #0
    udiv x12, x8, x5
    msub x2, x12, x5, x8
    mov x8, x12
    add w14, w2, #48
    bfi x2, x14, #0, #8
    sub x4, x4, #1
    strb w2, [x4]
    add w3, w3, #1
    cbnz x8, _pb_u64.div_lp
_pb_u64.emit:
    mov x0, x19
    mov x1, x4
    mov x2, x3
    call _pb_bytes
    add x28, x28, #32
    ldr x19, [x28], #8
    return

_pb_u64_pad10:
// rdi=buf, rsi=val -> always emits exactly 10 ASCII digits (zero-padded)
    str x19, [x28, #-8]!
    sub x28, x28, #16
    mov x19, x0
    mov x8, x1
    mov w3, #10
    mov w5, #10
_pb_u64_pad10.lp:
    sub w3, w3, #1
    mov w2, #0
    udiv x12, x8, x5
    msub x2, x12, x5, x8
    mov x8, x12
    add w14, w2, #48
    bfi x2, x14, #0, #8
    strb w2, [x28, x3]
    cbnz w3, _pb_u64_pad10.lp
    mov x0, x19
    mov x1, x28
    mov w2, #10
    call _pb_bytes
    add x28, x28, #16
    ldr x19, [x28], #8
    return

_pb_fixed2:
// rdi=buf, xmm0=val_f32 -> emits decimal with up to 2 fractional digits
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0

    adrp x16, pf_100
    ldr s16, [x16, :lo12:pf_100]
    fmul s0, s0, s16
    fmov w12, s0    // signed hundredths
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtns x21, s0
    tbnz w12, #31, .Lt1
    mov x21, #0x8000000000000000
.Lt1:
    cmp x21, #0
    b.pl _pb_fixed2.pos
    neg x21, x21
    mov x0, x19
    mov w14, #45
    bfi x1, x14, #0, #8
    call _pb_byte
_pb_fixed2.pos:
    mov x8, x21
    mov w2, #0
    mov w3, #100
    udiv x12, x8, x3    // rax = whole, rdx = frac (0..99)
    msub x2, x12, x3, x8
    mov x8, x12
    mov x21, x2
    mov x0, x19
    mov x1, x8
    call _pb_u64

    cbz x21, _pb_fixed2.done
    mov x0, x19
    mov w14, #46
    bfi x1, x14, #0, #8
    call _pb_byte
    mov x8, x21
    mov w2, #0
    mov w3, #10
    udiv x12, x8, x3    // al = tenths, dl = hundredths
    msub x2, x12, x3, x8
    mov x8, x12
    str x2, [x28, #-8]!
    mov x0, x19
    add w1, w8, #48
    call _pb_byte
    ldr x2, [x28], #8
    mov x0, x19
    add w1, w2, #48
    call _pb_byte
_pb_fixed2.done:
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

_pb_rgb_triplet:
// rdi=buf, esi=0xAARRGGBB -> emits "R G B"
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0
    mov w21, w1

// R = (col >> 16) & 0xFF
    mov w8, w21
    lsr w8, w8, #16
    and w8, w8, #0xff
    scvtf s0, w8
    adrp x16, pf_inv255
    ldr s16, [x16, :lo12:pf_inv255]
    fmul s0, s0, s16
    mov x0, x19
    call _pb_fixed2

    mov x0, x19
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte

// G = (col >> 8) & 0xFF
    mov w8, w21
    lsr w8, w8, #8
    and w8, w8, #0xff
    scvtf s0, w8
    adrp x16, pf_inv255
    ldr s16, [x16, :lo12:pf_inv255]
    fmul s0, s0, s16
    mov x0, x19
    call _pb_fixed2

    mov x0, x19
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte

// B = col & 0xFF
    mov w8, w21
    and w8, w8, #0xff
    scvtf s0, w8
    adrp x16, pf_inv255
    ldr s16, [x16, :lo12:pf_inv255]
    fmul s0, s0, s16
    mov x0, x19
    call _pb_fixed2

    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

_pb_rgb_fill:
    str x19, [x28, #-8]!
    mov x19, x0
    call _pb_rgb_triplet
    mov x0, x19
    adrp x1, s_rg_fill
    add x1, x1, :lo12:s_rg_fill
    call _pb_cstr
    ldr x19, [x28], #8
    return

_pb_rgb_stroke:
    str x19, [x28, #-8]!
    mov x19, x0
    call _pb_rgb_triplet
    mov x0, x19
    adrp x1, s_rg_stroke
    add x1, x1, :lo12:s_rg_stroke
    call _pb_cstr
    ldr x19, [x28], #8
    return

// _pb_pdf_str(rdi=buf, rsi=ptr, rdx=len)
// Emits PDF literal string "(...)" escaping '(', ')', '\' and mapping UTF-8 Latin-1.
_pb_pdf_str:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0
    mov x21, x1
    mov x22, x2

    mov x0, x19
    mov w14, #40
    bfi x1, x14, #0, #8
    call _pb_byte

    mov w23, #0
_pb_pdf_str.lp:
    cmp x23, x22
    b.hs _pb_pdf_str.end_str
    ldrb w8, [x21, x23]
    add x23, x23, #1

// Decode 2-byte UTF-8 Latin-1 (0xC2..0xC3 followed by 0x80..0xBF)
    and w14, w8, #0xff
    cmp w14, #194
    b.eq _pb_pdf_str.utf2
    and w14, w8, #0xff
    cmp w14, #195
    b.eq _pb_pdf_str.utf2
    and w14, w8, #0xff
    cmp w14, #128
    b.lo _pb_pdf_str.ascii
// Other UTF-8 multibyte (e.g. em-dash 0xE2 0x80 0x94 -> '-')
    and w14, w8, #0xff
    cmp w14, #226
    b.ne _pb_pdf_str.skip_hi
    cmp x23, x22
    b.hs _pb_pdf_str.skip_hi
    ldrb w3, [x21, x23]
    and w14, w3, #0xff
    cmp w14, #128
    b.ne _pb_pdf_str.skip_hi
    add x23, x23, #2
    mov w14, #45
    bfi x8, x14, #0, #8
    b _pb_pdf_str.ascii
_pb_pdf_str.skip_hi:
// Skip continuation or non-Latin-1 bytes cleanly
    and w14, w8, #0xff
    cmp w14, #224
    b.lo _pb_pdf_str.lp
    and w14, w8, #0xff
    cmp w14, #240
    b.lo _pb_pdf_str.skip2
    add x23, x23, #3
    b _pb_pdf_str.lp
_pb_pdf_str.skip2:
    add x23, x23, #2
    b _pb_pdf_str.lp

_pb_pdf_str.utf2:
    cmp x23, x22
    b.hs _pb_pdf_str.end_str
    ldrb w3, [x21, x23]
    add x23, x23, #1
    sub w14, w8, #192
    bfi x8, x14, #0, #8
    lsl w14, w8, #6
    bfi x8, x14, #0, #8
    and w14, w3, #0xffffff3f
    bfi x3, x14, #0, #8
    orr w14, w8, w3    // WinAnsi Latin-1 byte (0x80..0xFF)
    bfi x8, x14, #0, #8
    b _pb_pdf_str.emit_ch

_pb_pdf_str.ascii:
    and w14, w8, #0xff
    cmp w14, #32
    b.hs _pb_pdf_str.chk_esc
    mov w14, #32
    bfi x8, x14, #0, #8
_pb_pdf_str.chk_esc:
    and w14, w8, #0xff
    cmp w14, #40
    b.eq _pb_pdf_str.need_esc
    and w14, w8, #0xff
    cmp w14, #41
    b.eq _pb_pdf_str.need_esc
    and w14, w8, #0xff
    cmp w14, #92
    b.eq _pb_pdf_str.need_esc
    b _pb_pdf_str.emit_ch
_pb_pdf_str.need_esc:
    str x8, [x28, #-8]!
    mov x0, x19
    mov w14, #92
    bfi x1, x14, #0, #8
    call _pb_byte
    ldr x8, [x28], #8
_pb_pdf_str.emit_ch:
    mov x0, x19
    bfi x1, x8, #0, #8
    call _pb_byte
    b _pb_pdf_str.lp

_pb_pdf_str.end_str:
    mov x0, x19
    mov w14, #41
    bfi x1, x14, #0, #8
    call _pb_byte

    add x28, x28, #8
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// pdf_export_file(rdi=bs_ptr, rsi=out_path_cstr) -> rax = 0 ok, -1 err
// ============================================================================
// Stack frame layout (rbp-relative, callee-saved at rbp-8..rbp-40):
//   [rbp - 48]   = bs_ptr
//   [rbp - 56]   = out_path_cstr
//   [rbp - 80]   = PdfBuf stream_buf (24 bytes)
//   [rbp - 104]  = PdfBuf file_buf   (24 bytes)
//   [rbp - 108]  = scale_f32
//   [rbp - 112]  = num_imgs (u32)
//   [rbp - 116]  = num_links (u32)
//   [rbp - 120]  = cur_item_idx (u32)
//   [rbp - 128]  = xref_offset (u64)
//   [rbp - 144]  = canvas info scratch (pixels[8], cw[4], ch[4])
//   [rbp - 160]  = href scratch (ptr[8], len[8])
//   [rbp - 416]  = img_table[8]   (8 * 32 = 256 bytes)
//   [rbp - 2464] = link_table[64] (64 * 32 = 2048 bytes)
//   [rbp - 3232] = obj_offsets[96] (96 * 8 = 768 bytes)
pdf_export_file:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #3208    // rbp - 3248 (16-byte aligned!)

    cbz x0, pdf_export_file.ret_err
    cbz x1, pdf_export_file.ret_err

    str x0, [x20, #-48]    // bs_ptr
    str x1, [x20, #-56]    // out_path_cstr
    str xzr, [x20, #-80]    // mov qword [rbp - 80 + PBUF_PTR], 0
    str xzr, [x20, #-72]    // mov qword [rbp - 80 + PBUF_LEN], 0
    str xzr, [x20, #-104]    // mov qword [rbp - 104 + PBUF_PTR], 0
    str xzr, [x20, #-96]    // mov qword [rbp - 104 + PBUF_LEN], 0
    str wzr, [x20, #-112]    // num_imgs = 0
    str wzr, [x20, #-116]    // num_links = 0

// Allocate demand-paged buffers for content stream & final PDF file
    mov w0, #0x200000    // mov rdi, PDF_STREAM_CAP
    call mem_alloc_pages
    cbz x8, pdf_export_file.fail
    str x8, [x20, #-80]    // mov [rbp - 80 + PBUF_PTR], rax
    str xzr, [x20, #-72]    // mov qword [rbp - 80 + PBUF_LEN], 0
    mov x14, #0x200000    // mov qword [rbp - 80 + PBUF_CAP], PDF_STREAM_CAP
    str x14, [x20, #-64]

    mov w0, #0x1000000    // mov rdi, PDF_FILE_CAP
    call mem_alloc_pages
    cbz x8, pdf_export_file.fail
    str x8, [x20, #-104]    // mov [rbp - 104 + PBUF_PTR], rax
    str xzr, [x20, #-96]    // mov qword [rbp - 104 + PBUF_LEN], 0
    mov x14, #0x1000000    // mov qword [rbp - 104 + PBUF_CAP], PDF_FILE_CAP
    str x14, [x20, #-88]

// Compute scale = 556.0 / max(LAY_VIEWPORT_W, 600)
    ldr x19, [x20, #-48]
    ldr w8, [x19, #324]    // mov eax, [rbx + BS_LAYOUT + LAY_VIEWPORT_W]
    cmp w8, #600
    b.ge pdf_export_file.vpw_ok
    mov w8, #1000
pdf_export_file.vpw_ok:
    scvtf s1, w8
    adrp x16, pf_page_w_in
    ldr s0, [x16, :lo12:pf_page_w_in]
    fdiv s0, s0, s1
    str s0, [x20, #-108]    // scale_f32

// Start page stream with crisp white page backdrop
    sub x0, x20, #80
    adrp x1, s_white_bg
    add x1, x1, :lo12:s_white_bg
    call _pb_cstr

// ------------------------------------------------------------------------
// Pass 1: Translate all LayoutItems in BS_LAYOUT into PDF content stream
// ------------------------------------------------------------------------
    ldr x19, [x20, #-48]
    ldr x21, [x19, #288]    // mov r12, [rbx + BS_LAYOUT + LAY_ITEMS_PTR]
    ldr w22, [x19, #296]    // mov r13d, [rbx + BS_LAYOUT + LAY_ITEM_COUNT]
    cbz x21, pdf_export_file.collect_links
    mov w23, #0    // item index

pdf_export_file.item_lp:
    cmp w23, w22
    b.ge pdf_export_file.collect_links
    str w23, [x20, #-120]

    mov x24, x23
    lsl x24, x24, #6    // * LITEM_SIZE (64)
    add x24, x24, x21    // r15 = LayoutItem*

// Map layout box to PDF coordinates:
//   px = 28 + x * scale
//   pw = w * scale
//   ph = h * scale
//   py_bot = 764 - (y + h) * scale
    ldr s15, [x20, #-108]    // scale
    ldr w14, [x24, #4]    // cvtsi2ss xmm0, dword [r15 + LITEM_X]
    scvtf s0, w14
    fmul s0, s0, s15
    adrp x16, pf_margin_x    // xmm0 = px
    ldr s16, [x16, :lo12:pf_margin_x]
    fadd s0, s0, s16
    ldr w14, [x24, #12]    // cvtsi2ss xmm1, dword [r15 + LITEM_W]
    scvtf s1, w14
    fmul s1, s1, s15    // xmm1 = pw
    ldr w14, [x24, #16]    // cvtsi2ss xmm2, dword [r15 + LITEM_H]
    scvtf s2, w14
    fmul s2, s2, s15    // xmm2 = ph
    ldr w8, [x24, #8]    // mov eax, [r15 + LITEM_Y]
    ldr w15, [x24, #16]    // add eax, [r15 + LITEM_H]
    add w8, w8, w15
    scvtf s3, w8
    fmul s3, s3, s15
    adrp x16, pf_top_y
    ldr s4, [x16, :lo12:pf_top_y]
    fsub s4, s4, s3    // xmm4 = py_bot

// Skip items completely below printable page 1 bottom margin
    mov v5.s[0], v4.s[0]
    fadd s5, s5, s2    // py_top
    adrp x16, pf_min_y
    ldr s16, [x16, :lo12:pf_min_y]
    fcmp s5, s16
    b.lt pdf_export_file.next_item
    adrp x16, pf_max_y
    ldr s16, [x16, :lo12:pf_max_y]
    fcmp s4, s16
    b.gt pdf_export_file.next_item

// Save px, py_bot, pw, ph on stack across helper calls
    sub x28, x28, #16
    str s0, [x28]    // px
    str s4, [x28, #4]    // py_bot
    str s1, [x28, #8]    // pw
    str s2, [x28, #12]    // ph

    ldr w8, [x24]    // mov eax, [r15 + LITEM_KIND]
    cmp w8, #1    // cmp eax, LKIND_RECT
    b.eq pdf_export_file.emit_rect
    cmp w8, #7    // cmp eax, LKIND_RECT_OUTLINE
    b.eq pdf_export_file.emit_outline
    cmp w8, #4    // cmp eax, LKIND_HLINE
    b.eq pdf_export_file.emit_hline
    cmp w8, #2    // cmp eax, LKIND_TEXT
    b.eq pdf_export_file.emit_text
    cmp w8, #5    // cmp eax, LKIND_INPUT
    b.eq pdf_export_file.emit_input
    cmp w8, #6    // cmp eax, LKIND_BUTTON
    b.eq pdf_export_file.emit_button
    cmp w8, #3    // cmp eax, LKIND_IMAGE
    b.eq pdf_export_file.emit_image
    cmp w8, #8    // cmp eax, LKIND_CANVAS
    b.eq pdf_export_file.emit_canvas
    b pdf_export_file.item_pop

pdf_export_file.emit_rect:
// r g b rg x y w h re f
    sub x0, x20, #80
    ldr w1, [x24, #24]    // mov esi, [r15 + LITEM_BG]
    call _pb_rgb_fill
    sub x0, x20, #80
    ldr s0, [x28]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #4]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #8]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #12]
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_re_f
    add x1, x1, :lo12:s_re_f
    call _pb_cstr
    b pdf_export_file.item_pop

pdf_export_file.emit_outline:
    sub x0, x20, #80
    ldr w1, [x24, #20]    // mov esi, [r15 + LITEM_FG]
    call _pb_rgb_stroke
    sub x0, x20, #80
    adrp x1, s_re_s
    add x1, x1, :lo12:s_re_s
    call _pb_cstr
    sub x0, x20, #80
    ldr s0, [x28]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #4]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #8]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #12]
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_re_s_end
    add x1, x1, :lo12:s_re_s_end
    call _pb_cstr
    b pdf_export_file.item_pop

pdf_export_file.emit_hline:
    sub x0, x20, #80
    ldr w1, [x24, #20]    // mov esi, [r15 + LITEM_FG]
    call _pb_rgb_fill
    sub x0, x20, #80
    ldr s0, [x28]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #4]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #8]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    adrp x16, pf_hline_h
    ldr s0, [x16, :lo12:pf_hline_h]
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_re_f
    add x1, x1, :lo12:s_re_f
    call _pb_cstr
    b pdf_export_file.item_pop

pdf_export_file.emit_input:
// Fill light box + stroke border
    sub x0, x20, #80
    adrp x1, s_input_bg
    add x1, x1, :lo12:s_input_bg
    call _pb_cstr
    sub x0, x20, #80
    ldr s0, [x28]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #4]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #8]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #12]
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_re_f
    add x1, x1, :lo12:s_re_f
    call _pb_cstr

    sub x0, x20, #80
    adrp x1, s_input_bd
    add x1, x1, :lo12:s_input_bd
    call _pb_cstr
    sub x0, x20, #80
    ldr s0, [x28]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #4]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #8]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #12]
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_re_s_end
    add x1, x1, :lo12:s_re_s_end
    call _pb_cstr
    b pdf_export_file.emit_ctrl_label

pdf_export_file.emit_button:
    sub x0, x20, #80
    ldr w1, [x24, #24]    // mov esi, [r15 + LITEM_BG]
    call _pb_rgb_fill
    sub x0, x20, #80
    ldr s0, [x28]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #4]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #8]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #12]
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_re_f
    add x1, x1, :lo12:s_re_f
    call _pb_cstr

pdf_export_file.emit_ctrl_label:
    // cmp qword [r15 + LITEM_PTR], 0
    ldr x14, [x24, #32]
    cbz x14, pdf_export_file.item_pop
    ldr w14, [x24, #40]    // cmp dword [r15 + LITEM_LEN], 0
    cmp w14, #0
    b.le pdf_export_file.item_pop
// Draw button/input label inset by 4pt
    sub x0, x20, #80
    ldr w1, [x24, #20]    // mov esi, [r15 + LITEM_FG]
    call _pb_rgb_fill
    sub x0, x20, #80
    adrp x1, s_bt_f1
    add x1, x1, :lo12:s_bt_f1
    call _pb_cstr
    adrp x16, pf_text_sz1
    ldr s0, [x16, :lo12:pf_text_sz1]
    ldr s16, [x20, #-108]
    fmul s0, s0, s16
    adrp x16, pf_min_font
    ldr s16, [x16, :lo12:pf_min_font]
    fcmgt s17, s0, s16
    bsl v17.8b, v0.8b, v16.8b
    fmov s0, s17
    sub x0, x20, #80
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_tf
    add x1, x1, :lo12:s_tf
    call _pb_cstr
    ldr s0, [x28]
    adrp x16, pf_pad_btn
    ldr s16, [x16, :lo12:pf_pad_btn]
    fadd s0, s0, s16
    sub x0, x20, #80
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    ldr s0, [x28, #4]
    adrp x16, pf_pad_btn
    ldr s16, [x16, :lo12:pf_pad_btn]
    fadd s0, s0, s16
    sub x0, x20, #80
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_td
    add x1, x1, :lo12:s_td
    call _pb_cstr
    sub x0, x20, #80
    ldr x1, [x24, #32]    // mov rsi, [r15 + LITEM_PTR]
    ldr w2, [x24, #40]    // mov edx, [r15 + LITEM_LEN]
    call _pb_pdf_str
    sub x0, x20, #80
    adrp x1, s_tj_et
    add x1, x1, :lo12:s_tj_et
    call _pb_cstr
    b pdf_export_file.item_pop

pdf_export_file.emit_text:
    // cmp qword [r15 + LITEM_PTR], 0
    ldr x14, [x24, #32]
    cbz x14, pdf_export_file.item_pop
    ldr w14, [x24, #40]    // cmp dword [r15 + LITEM_LEN], 0
    cmp w14, #0
    b.le pdf_export_file.item_pop

    sub x0, x20, #80
    ldr w1, [x24, #20]    // mov esi, [r15 + LITEM_FG]
    call _pb_rgb_fill

    sub x0, x20, #80
    ldr w14, [x24, #44]    // test dword [r15 + LITEM_FLAGS], LFLAG_MONO
    tst w14, #0x20
    b.ne pdf_export_file.et_mono
    adrp x1, s_bt_f1
    add x1, x1, :lo12:s_bt_f1
    b pdf_export_file.et_font
pdf_export_file.et_mono:
    adrp x1, s_bt_f2
    add x1, x1, :lo12:s_bt_f2
pdf_export_file.et_font:
    call _pb_cstr

// Font size = (LFLAG_SCALE2 ? 22 : 12) * scale, clamped to [6.5, 28.0]
    ldr w14, [x24, #44]    // test dword [r15 + LITEM_FLAGS], LFLAG_SCALE2
    tst w14, #0x4
    b.ne pdf_export_file.et_sz2
    adrp x16, pf_text_sz1
    ldr s0, [x16, :lo12:pf_text_sz1]
    adrp x16, pf_ascent1
    ldr s1, [x16, :lo12:pf_ascent1]
    b pdf_export_file.et_sz_go
pdf_export_file.et_sz2:
    adrp x16, pf_text_sz2
    ldr s0, [x16, :lo12:pf_text_sz2]
    adrp x16, pf_ascent2
    ldr s1, [x16, :lo12:pf_ascent2]
pdf_export_file.et_sz_go:
    ldr s16, [x20, #-108]
    fmul s0, s0, s16
    adrp x16, pf_min_font
    ldr s16, [x16, :lo12:pf_min_font]
    fcmgt s17, s0, s16
    bsl v17.8b, v0.8b, v16.8b
    fmov s0, s17
    adrp x16, pf_max_font
    ldr s16, [x16, :lo12:pf_max_font]
    fcmgt s17, s16, s0
    bsl v17.8b, v0.8b, v16.8b
    fmov s0, s17
// Baseline y = 764 - (item.y + ascent) * scale
    ldr w14, [x24, #8]    // cvtsi2ss xmm2, dword [r15 + LITEM_Y]
    scvtf s2, w14
    fadd s2, s2, s1
    ldr s16, [x20, #-108]
    fmul s2, s2, s16
    adrp x16, pf_top_y
    ldr s3, [x16, :lo12:pf_top_y]
    fsub s3, s3, s2    // baseline_y
    str s3, [x28, #4]    // overwrite saved py_bot with baseline_y

    sub x0, x20, #80
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_tf
    add x1, x1, :lo12:s_tf
    call _pb_cstr
    sub x0, x20, #80
    ldr s0, [x28]
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #4]
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_td
    add x1, x1, :lo12:s_td
    call _pb_cstr
    sub x0, x20, #80
    ldr x1, [x24, #32]    // mov rsi, [r15 + LITEM_PTR]
    ldr w2, [x24, #40]    // mov edx, [r15 + LITEM_LEN]
    call _pb_pdf_str
    sub x0, x20, #80
    adrp x1, s_tj_et
    add x1, x1, :lo12:s_tj_et
    call _pb_cstr
    b pdf_export_file.item_pop

pdf_export_file.emit_image:
// Look up decoded ImageAsset in BS_DOC
    ldr w8, [x24, #40]    // mov eax, [r15 + LITEM_LEN]
    cmp w8, #0
    b.mi pdf_export_file.item_pop
    ldr x19, [x20, #-48]
    ldr w15, [x19, #80]    // cmp eax, [rbx + BS_DOC + DOC_IMAGE_COUNT]
    cmp w8, w15
    b.ge pdf_export_file.item_pop
    ldr x3, [x19, #72]    // mov rcx, [rbx + BS_DOC + DOC_IMAGES_PTR]
    cbz x3, pdf_export_file.item_pop
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    add x3, x3, x8
    // cmp dword [rcx + IMG_VALID], 0
    ldr w14, [x3, #36]
    cbz w14, pdf_export_file.item_pop
    ldr x8, [x3]    // mov rax, [rcx + IMG_PIXELS]
    ldr w2, [x3, #16]    // mov edx, [rcx + IMG_WIDTH]
    ldr w3, [x3, #20]    // mov ecx, [rcx + IMG_HEIGHT]
    b pdf_export_file.register_raster

pdf_export_file.emit_canvas:
    str xzr, [x20, #-144]
    str wzr, [x20, #-136]
    str wzr, [x20, #-132]
    ldrsw x0, [x24, #40]    // movsxd rdi, dword [r15 + LITEM_LEN]
    sub x1, x20, #144
    sub x2, x20, #136
    sub x3, x20, #132
    call canvas_get_info
    cbz w8, pdf_export_file.item_pop
    ldr x8, [x20, #-144]
    ldr w2, [x20, #-136]
    ldr w3, [x20, #-132]

pdf_export_file.register_raster:
// rax=pixels, edx=w, ecx=h
    cbz x8, pdf_export_file.item_pop
    cmp w2, #0
    b.le pdf_export_file.item_pop
    cmp w3, #0
    b.le pdf_export_file.item_pop

    ldr w4, [x20, #-112]    // num_imgs
    cmp w4, #8    // cmp r8d, PDF_MAX_IMGS
    b.hs pdf_export_file.item_pop

// Register into img_table[r8d]
    mov x5, x4
    lsl x5, x5, #5    // * PIMG_SIZE (32)
    sub x9, x20, #416
    add x9, x9, x5
    str x8, [x9]    // mov [r10 + PIMG_PIXELS], rax
    str w2, [x9, #8]    // mov [r10 + PIMG_W], edx
    str w3, [x9, #12]    // mov [r10 + PIMG_H], ecx
// Downsample 2x if >512px to keep raw RGB PDF snappy & compact
    mov w10, #1
    cmp w2, #512
    b.gt pdf_export_file.img_ds2
    cmp w3, #512
    b.le pdf_export_file.img_step_ok
pdf_export_file.img_ds2:
    mov w10, #2
pdf_export_file.img_step_ok:
    str w10, [x9, #16]    // mov [r10 + PIMG_STEP], r11d
    mov w8, w2
    cmp w10, #2
    b.ne pdf_export_file.iw_ok
    lsr w8, w8, #1
pdf_export_file.iw_ok:
    str w8, [x9, #20]    // mov [r10 + PIMG_OUT_W], eax
    mov w8, w3
    cmp w10, #2
    b.ne pdf_export_file.ih_ok
    lsr w8, w8, #1
pdf_export_file.ih_ok:
    str w8, [x9, #24]    // mov [r10 + PIMG_OUT_H], eax
    ldr w14, [x20, #-112]
    add w14, w14, #1
    str w14, [x20, #-112]

// Emit: q pw 0 0 ph px py_bot cm /Im{r8d} Do Q
    sub x28, x28, #16    // keep 16-byte stack alignment
    str x4, [x28]
    sub x0, x20, #80
    adrp x1, s_q_cm_a
    add x1, x1, :lo12:s_q_cm_a
    call _pb_cstr
    sub x0, x20, #80
    ldr s0, [x28, #24]    // pw (+16 for sub rsp, 16)
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_q_cm_b
    add x1, x1, :lo12:s_q_cm_b
    call _pb_cstr
    sub x0, x20, #80
    ldr s0, [x28, #28]    // ph
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #16]    // px
    call _pb_fixed2
    sub x0, x20, #80
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    sub x0, x20, #80
    ldr s0, [x28, #20]    // py_bot
    call _pb_fixed2
    sub x0, x20, #80
    adrp x1, s_q_cm_c
    add x1, x1, :lo12:s_q_cm_c
    call _pb_cstr
    ldr x4, [x28]
    add x28, x28, #16
    sub x0, x20, #80
    mov x1, x4
    call _pb_u64
    sub x0, x20, #80
    adrp x1, s_q_cm_d
    add x1, x1, :lo12:s_q_cm_d
    call _pb_cstr

pdf_export_file.item_pop:
    add x28, x28, #16
pdf_export_file.next_item:
    ldr w23, [x20, #-120]
    add w23, w23, #1
    b pdf_export_file.item_lp

// ------------------------------------------------------------------------
// Pass 2: Collect clickable HKIND_LINK annotations from LAY_HITS_PTR
// ------------------------------------------------------------------------
pdf_export_file.collect_links:
    ldr x19, [x20, #-48]
    ldr x21, [x19, #304]    // mov r12, [rbx + BS_LAYOUT + LAY_HITS_PTR]
    ldr w22, [x19, #312]    // mov r13d, [rbx + BS_LAYOUT + LAY_HIT_COUNT]
    cbz x21, pdf_export_file.assemble_pdf
    mov w23, #0

pdf_export_file.hit_lp:
    cmp w23, w22
    b.ge pdf_export_file.assemble_pdf
    ldr w14, [x20, #-116]    // cmp dword [rbp - 116], PDF_MAX_LINKS
    cmp w14, #64
    b.hs pdf_export_file.assemble_pdf

    mov x24, x23
    lsl x24, x24, #5    // * HIT_SIZE (32)
    add x24, x24, x21
    ldr w14, [x24]    // cmp dword [r15 + HIT_KIND], HKIND_LINK
    cmp w14, #1
    b.ne pdf_export_file.hit_next

// Resolve href attribute on HIT_NODE_IDX
    str xzr, [x20, #-160]
    str xzr, [x20, #-152]
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr w1, [x24, #20]    // mov esi, [r15 + HIT_NODE_IDX]
    adrp x2, s_attr_href
    add x2, x2, :lo12:s_attr_href
    mov w3, #4
    sub x4, x20, #160
    sub x5, x20, #152
    call dom_get_attr
    cbz w8, pdf_export_file.hit_next
    ldr x14, [x20, #-152]
    cmp x14, #0
    b.le pdf_export_file.hit_next

// Convert hit box to PDF rect [x0, y0, x1, y1]
    ldr s15, [x20, #-108]
    ldr w14, [x24, #4]    // cvtsi2ss xmm0, dword [r15 + HIT_X]
    scvtf s0, w14
    fmul s0, s0, s15
    adrp x16, pf_margin_x    // x0
    ldr s16, [x16, :lo12:pf_margin_x]
    fadd s0, s0, s16
    ldr w14, [x24, #12]    // cvtsi2ss xmm1, dword [r15 + HIT_W]
    scvtf s1, w14
    fmul s1, s1, s15
    fadd s1, s1, s0    // x1
    ldr w8, [x24, #8]    // mov eax, [r15 + HIT_Y]
    scvtf s3, w8
    fmul s3, s3, s15
    adrp x16, pf_top_y
    ldr s4, [x16, :lo12:pf_top_y]
    fsub s4, s4, s3    // y1 (top)
    ldr w15, [x24, #16]    // add eax, [r15 + HIT_H]
    add w8, w8, w15
    scvtf s2, w8
    fmul s2, s2, s15
    adrp x16, pf_top_y
    ldr s3, [x16, :lo12:pf_top_y]
    fsub s3, s3, s2    // y0 (bottom)

    adrp x16, pf_min_y
    ldr s16, [x16, :lo12:pf_min_y]
    fcmp s4, s16
    b.lt pdf_export_file.hit_next
    adrp x16, pf_max_y
    ldr s16, [x16, :lo12:pf_max_y]
    fcmp s3, s16
    b.gt pdf_export_file.hit_next

    ldr w8, [x20, #-116]
    lsl x8, x8, #5    // * PLNK_SIZE (32)
    sub x0, x20, #2464
    add x0, x0, x8
    ldr x8, [x20, #-160]
    str x8, [x0]    // mov [rdi + PLNK_URI_PTR], rax
    ldr x8, [x20, #-152]
    str x8, [x0, #8]    // mov [rdi + PLNK_URI_LEN], rax
    str s0, [x0, #16]    // movss [rdi + PLNK_X0], xmm0
    str s3, [x0, #20]    // movss [rdi + PLNK_Y0], xmm3
    str s1, [x0, #24]    // movss [rdi + PLNK_X1], xmm1
    str s4, [x0, #28]    // movss [rdi + PLNK_Y1], xmm4
    ldr w14, [x20, #-116]
    add w14, w14, #1
    str w14, [x20, #-116]

pdf_export_file.hit_next:
    add w23, w23, #1
    b pdf_export_file.hit_lp

// ------------------------------------------------------------------------
// Pass 3: Assemble Complete PDF 1.4 File with Exact Object Offsets & xref
// ------------------------------------------------------------------------
pdf_export_file.assemble_pdf:
    sub x21, x20, #104    // file_buf*
    sub x22, x20, #3232    // obj_offsets* (qword[96])

// Header
    mov x0, x21
    adrp x1, s_pdf_hdr
    add x1, x1, :lo12:s_pdf_hdr
    call _pb_cstr

// Obj 1: Catalog
    ldr x8, [x21, #8]    // mov rax, [r12 + PBUF_LEN]
    str x8, [x22, #8]
    mov x0, x21
    adrp x1, s_obj1
    add x1, x1, :lo12:s_obj1
    call _pb_cstr

// Obj 2: Pages
    ldr x8, [x21, #8]    // mov rax, [r12 + PBUF_LEN]
    str x8, [x22, #16]
    mov x0, x21
    adrp x1, s_obj2
    add x1, x1, :lo12:s_obj2
    call _pb_cstr

// Obj 3: Page (with dynamic /XObject and /Annots dictionaries)
    ldr x8, [x21, #8]    // mov rax, [r12 + PBUF_LEN]
    str x8, [x22, #24]
    mov x0, x21
    adrp x1, s_obj3_a
    add x1, x1, :lo12:s_obj3_a
    call _pb_cstr

    ldr w14, [x20, #-112]
    cbz w14, pdf_export_file.p3_no_xobj
    mov x0, x21
    adrp x1, s_obj3_xobj
    add x1, x1, :lo12:s_obj3_xobj
    call _pb_cstr
    mov w23, #0
pdf_export_file.p3_im_lp:
    ldr w15, [x20, #-112]
    cmp w23, w15
    b.hs pdf_export_file.p3_im_done
    mov x0, x21
    adrp x1, s_im_prefix
    add x1, x1, :lo12:s_im_prefix
    call _pb_cstr
    mov x0, x21
    mov x1, x23
    call _pb_u64
    mov x0, x21
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    mov x0, x21
    add x1, x23, #7    // Image XObject ID = 7 + i
    call _pb_u64
    mov x0, x21
    adrp x1, s_ref_tail
    add x1, x1, :lo12:s_ref_tail
    call _pb_cstr
    add w23, w23, #1
    b pdf_export_file.p3_im_lp
pdf_export_file.p3_im_done:
    mov x0, x21
    adrp x1, s_obj3_xend
    add x1, x1, :lo12:s_obj3_xend
    call _pb_cstr
pdf_export_file.p3_no_xobj:
    mov x0, x21
    adrp x1, s_obj3_cont
    add x1, x1, :lo12:s_obj3_cont
    call _pb_cstr

    ldr w14, [x20, #-116]
    cbz w14, pdf_export_file.p3_end
    mov x0, x21
    adrp x1, s_obj3_ann
    add x1, x1, :lo12:s_obj3_ann
    call _pb_cstr
    mov w24, #7
    ldr w15, [x20, #-112]    // first annot obj_id = 7 + num_imgs
    add w24, w24, w15
    mov w23, #0
pdf_export_file.p3_an_lp:
    ldr w15, [x20, #-116]
    cmp w23, w15
    b.hs pdf_export_file.p3_an_done
    mov x0, x21
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    mov x0, x21
    add x1, x24, x23
    call _pb_u64
    mov x0, x21
    adrp x1, s_ref_tail
    add x1, x1, :lo12:s_ref_tail
    call _pb_cstr
    add w23, w23, #1
    b pdf_export_file.p3_an_lp
pdf_export_file.p3_an_done:
    mov x0, x21
    adrp x1, s_obj3_aend
    add x1, x1, :lo12:s_obj3_aend
    call _pb_cstr
pdf_export_file.p3_end:
    mov x0, x21
    adrp x1, s_obj3_end
    add x1, x1, :lo12:s_obj3_end
    call _pb_cstr

// Obj 4: Helvetica
    ldr x8, [x21, #8]    // mov rax, [r12 + PBUF_LEN]
    str x8, [x22, #32]
    mov x0, x21
    adrp x1, s_obj4
    add x1, x1, :lo12:s_obj4
    call _pb_cstr

// Obj 5: Courier
    ldr x8, [x21, #8]    // mov rax, [r12 + PBUF_LEN]
    str x8, [x22, #40]
    mov x0, x21
    adrp x1, s_obj5
    add x1, x1, :lo12:s_obj5
    call _pb_cstr

// Obj 6: Page Content Stream
    ldr x8, [x21, #8]    // mov rax, [r12 + PBUF_LEN]
    str x8, [x22, #48]
    mov x0, x21
    adrp x1, s_obj6_a
    add x1, x1, :lo12:s_obj6_a
    call _pb_cstr
    mov x0, x21
    ldr x1, [x20, #-72]    // mov rsi, [rbp - 80 + PBUF_LEN]
    call _pb_u64
    mov x0, x21
    adrp x1, s_stream_st
    add x1, x1, :lo12:s_stream_st
    call _pb_cstr
    mov x0, x21
    ldr x1, [x20, #-80]    // mov rsi, [rbp - 80 + PBUF_PTR]
    ldr x2, [x20, #-72]    // mov rdx, [rbp - 80 + PBUF_LEN]
    call _pb_bytes
    mov x0, x21
    adrp x1, s_stream_en
    add x1, x1, :lo12:s_stream_en
    call _pb_cstr

// Obj 7 .. 7+num_imgs-1: Image XObjects (DeviceRGB 8-bit)
    mov w23, #0
pdf_export_file.emit_img_objs:
    ldr w15, [x20, #-112]
    cmp w23, w15
    b.hs pdf_export_file.emit_link_objs

    add w24, w23, #7
    ldr x8, [x21, #8]    // mov rax, [r12 + PBUF_LEN]
    str x8, [x22, x24, lsl #3]

    mov x0, x21
    mov x1, x24
    call _pb_u64
    mov x0, x21
    adrp x1, s_obj_hdr_t
    add x1, x1, :lo12:s_obj_hdr_t
    call _pb_cstr

    mov x8, x23
    lsl x8, x8, #5
    sub x19, x20, #416
    add x19, x19, x8    // PdfImgEntry*

    mov x0, x21
    adrp x1, s_img_a
    add x1, x1, :lo12:s_img_a
    call _pb_cstr
    mov x0, x21
    ldr w1, [x19, #20]    // mov esi, [rbx + PIMG_OUT_W]
    call _pb_u64
    mov x0, x21
    adrp x1, s_img_b
    add x1, x1, :lo12:s_img_b
    call _pb_cstr
    mov x0, x21
    ldr w1, [x19, #24]    // mov esi, [rbx + PIMG_OUT_H]
    call _pb_u64
    mov x0, x21
    adrp x1, s_img_c
    add x1, x1, :lo12:s_img_c
    call _pb_cstr

// RGB byte length = out_w * out_h * 3
    ldr w8, [x19, #20]    // mov eax, [rbx + PIMG_OUT_W]
    ldr w14, [x19, #24]    // imul eax, [rbx + PIMG_OUT_H]
    mul w8, w14, w8
    add x1, x8, x8, lsl #1
    mov x0, x21
    call _pb_u64
    mov x0, x21
    adrp x1, s_stream_st
    add x1, x1, :lo12:s_stream_st
    call _pb_cstr

// Emit raw RGB bytes (BGRA -> RGB alpha-composited over white)
    ldr w4, [x19, #24]    // mov r8d, [rbx + PIMG_OUT_H]
    ldr w5, [x19, #20]    // mov r9d, [rbx + PIMG_OUT_W]
    ldr w9, [x19, #16]    // mov r10d, [rbx + PIMG_STEP]
    ldr w10, [x19, #8]    // mov r11d, [rbx + PIMG_W]  ; src stride in pixels
    mov w3, #0    // oy = 0..out_h-1
pdf_export_file.im_y:
    cmp w3, w4
    b.hs pdf_export_file.im_rgb_done
    mov w8, w3
    mul w8, w9, w8
    mul w8, w10, w8
    lsl x8, x8, #2
    ldr x15, [x19]    // add rax, [rbx + PIMG_PIXELS]  ; src row ptr
    add x8, x8, x15
    mov w2, #0    // ox = 0..out_w-1
pdf_export_file.im_x:
    cmp w2, w5
    b.hs pdf_export_file.im_next_y
// Check capacity for 3 bytes
    ldr x1, [x21, #8]    // mov rsi, [r12 + PBUF_LEN]
    add x0, x1, #3
    ldr x15, [x21, #16]    // cmp rdi, [r12 + PBUF_CAP]
    cmp x0, x15
    b.hi pdf_export_file.im_rgb_done
    ldr x0, [x21]    // mov rdi, [r12 + PBUF_PTR]
    add x0, x0, x1

    str x2, [x28, #-8]!
    mul w2, w9, w2
    ldr w1, [x8, x2, lsl #2]    // BGRA pixel: [B, G, R, A]
    ldr x2, [x28], #8

    mov w24, w1
    lsr w24, w24, #24    // alpha (0..255)
    cmp w24, #255
    b.eq pdf_export_file.im_opaque
// Alpha blend over white: c_out = (c * a + 255 * (255 - a)) >> 8
    stp x8, x23, [x28, #-16]!
    mov w23, #255
    sub w23, w23, w24
    mov w13, #255    // bg_term = 255 * (255 - a)
    mul w23, w23, w13
// R
    mov w8, w1
    lsr w8, w8, #16
    and w8, w8, #0xff
    mul w8, w24, w8
    add w8, w8, w23
    lsr w8, w8, #8
    strb w8, [x0]
// G
    mov w8, w1
    lsr w8, w8, #8
    and w8, w8, #0xff
    mul w8, w24, w8
    add w8, w8, w23
    lsr w8, w8, #8
    strb w8, [x0, #1]
// B
    mov w8, w1
    and w8, w8, #0xff
    mul w8, w24, w8
    add w8, w8, w23
    lsr w8, w8, #8
    strb w8, [x0, #2]
    ldp x8, x23, [x28], #16
    b pdf_export_file.im_px_adv

pdf_export_file.im_opaque:
    strb w1, [x0, #2]    // B
    lsr w1, w1, #8
    strb w1, [x0, #1]    // G
    lsr w1, w1, #8
    strb w1, [x0]    // R
pdf_export_file.im_px_adv:
    ldr x14, [x21, #8]    // add qword [r12 + PBUF_LEN], 3
    add x14, x14, #3
    str x14, [x21, #8]
    add w2, w2, #1
    b pdf_export_file.im_x
pdf_export_file.im_next_y:
    add w3, w3, #1
    b pdf_export_file.im_y
pdf_export_file.im_rgb_done:
    mov x0, x21
    adrp x1, s_stream_en
    add x1, x1, :lo12:s_stream_en
    call _pb_cstr

    add w23, w23, #1
    b pdf_export_file.emit_img_objs

// Emit Link Annotation Objects
pdf_export_file.emit_link_objs:
    mov w23, #0
pdf_export_file.lnk_obj_lp:
    ldr w15, [x20, #-116]
    cmp w23, w15
    b.hs pdf_export_file.emit_xref

    mov w24, #7
    ldr w15, [x20, #-112]
    add w24, w24, w15
    add w24, w24, w23    // obj_id

    ldr x8, [x21, #8]    // mov rax, [r12 + PBUF_LEN]
    str x8, [x22, x24, lsl #3]

    mov x0, x21
    mov x1, x24
    call _pb_u64
    mov x0, x21
    adrp x1, s_obj_hdr_t
    add x1, x1, :lo12:s_obj_hdr_t
    call _pb_cstr
    mov x0, x21
    adrp x1, s_lnk_a
    add x1, x1, :lo12:s_lnk_a
    call _pb_cstr

    mov x8, x23
    lsl x8, x8, #5
    sub x19, x20, #2464
    add x19, x19, x8    // PdfLinkEntry*

    mov x0, x21
    ldr s0, [x19, #16]    // movss xmm0, [rbx + PLNK_X0]
    call _pb_fixed2
    mov x0, x21
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    mov x0, x21
    ldr s0, [x19, #20]    // movss xmm0, [rbx + PLNK_Y0]
    call _pb_fixed2
    mov x0, x21
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    mov x0, x21
    ldr s0, [x19, #24]    // movss xmm0, [rbx + PLNK_X1]
    call _pb_fixed2
    mov x0, x21
    mov w14, #32
    bfi x1, x14, #0, #8
    call _pb_byte
    mov x0, x21
    ldr s0, [x19, #28]    // movss xmm0, [rbx + PLNK_Y1]
    call _pb_fixed2

    mov x0, x21
    adrp x1, s_lnk_b
    add x1, x1, :lo12:s_lnk_b
    call _pb_cstr
    mov x0, x21
    ldr x1, [x19]    // mov rsi, [rbx + PLNK_URI_PTR]
    ldr x2, [x19, #8]    // mov rdx, [rbx + PLNK_URI_LEN]
    call _pb_pdf_str
    mov x0, x21
    adrp x1, s_lnk_c
    add x1, x1, :lo12:s_lnk_c
    call _pb_cstr

    add w23, w23, #1
    b pdf_export_file.lnk_obj_lp

// Emit xref table, trailer, startxref, %%EOF
pdf_export_file.emit_xref:
    mov w24, #7
    ldr w15, [x20, #-112]
    add w24, w24, w15
    ldr w15, [x20, #-116]    // total_objs
    add w24, w24, w15

    ldr x8, [x21, #8]    // mov rax, [r12 + PBUF_LEN]
    str x8, [x20, #-128]    // xref_offset

    mov x0, x21
    adrp x1, s_xref_a
    add x1, x1, :lo12:s_xref_a
    call _pb_cstr
    mov x0, x21
    mov x1, x24
    call _pb_u64
    mov x0, x21
    mov w14, #10
    bfi x1, x14, #0, #8
    call _pb_byte
    mov x0, x21
    adrp x1, s_xref_free
    add x1, x1, :lo12:s_xref_free
    call _pb_cstr

    mov w23, #1
pdf_export_file.xref_lp:
    cmp w23, w24
    b.hs pdf_export_file.emit_trailer
    mov x0, x21
    ldr x1, [x22, x23, lsl #3]
    call _pb_u64_pad10
    mov x0, x21
    adrp x1, s_xref_used
    add x1, x1, :lo12:s_xref_used
    call _pb_cstr
    add w23, w23, #1
    b pdf_export_file.xref_lp

pdf_export_file.emit_trailer:
    mov x0, x21
    adrp x1, s_trailer_a
    add x1, x1, :lo12:s_trailer_a
    call _pb_cstr
    mov x0, x21
    mov x1, x24
    call _pb_u64
    mov x0, x21
    adrp x1, s_trailer_b
    add x1, x1, :lo12:s_trailer_b
    call _pb_cstr
    mov x0, x21
    ldr x1, [x20, #-128]
    call _pb_u64
    mov x0, x21
    adrp x1, s_eof
    add x1, x1, :lo12:s_eof
    call _pb_cstr

// Write PDF file to disk via raw Linux syscalls
    mov w0, #-100    // mov edi, AT_FDCWD
    ldr x1, [x20, #-56]
    mov w2, #577    // mov edx, O_WRONLY | O_CREAT | O_TRUNC
    mov w3, #420
    call sys_openat
    cmp x8, #0
    b.mi pdf_export_file.fail
    mov x19, x8    // fd

    mov x0, x19
    ldr x1, [x21]    // mov rsi, [r12 + PBUF_PTR]
    ldr x2, [x21, #8]    // mov rdx, [r12 + PBUF_LEN]
    call sys_write_all
    mov x23, x8

    mov x0, x19
    call sys_close

    ldr x15, [x21, #8]    // cmp r14, [r12 + PBUF_LEN]
    cmp x23, x15
    b.ne pdf_export_file.fail
    mov w19, #0    // success = 0
    b pdf_export_file.cleanup

pdf_export_file.fail:
    mov x19, #-1
pdf_export_file.cleanup:
    ldr x0, [x20, #-80]    // mov rdi, [rbp - 80 + PBUF_PTR]
    cbz x0, pdf_export_file.c_file
    mov w1, #0x200000    // mov rsi, PDF_STREAM_CAP
    call mem_free_pages
pdf_export_file.c_file:
    ldr x0, [x20, #-104]    // mov rdi, [rbp - 104 + PBUF_PTR]
    cbz x0, pdf_export_file.done
    mov w1, #0x1000000    // mov rsi, PDF_FILE_CAP
    call mem_free_pages
pdf_export_file.done:
    mov x8, x19
    b pdf_export_file.out
pdf_export_file.ret_err:
    mov x8, #-1
pdf_export_file.out:
    add x28, x28, #3208
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
