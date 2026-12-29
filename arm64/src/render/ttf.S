// Translated from src/render/ttf.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/ttf.asm - Pure x86-64 TrueType (.ttf) Vector Font Rasterizer
// SFNT parser (head/maxp/cmap4/hhea/hmtx/loca/glyf simple+compound),
// quadratic Bezier flattener, 4x vertical supersampled AA scanline rasterizer,
// and 512-slot hash glyph cache. Zero FreeType, zero C, zero libc.

// Named font slot indices

// Style flag bits for ttf_set_style

// TtfFont descriptor (128 bytes each, for primary + up to 2 fallback fonts)

// Cache slot header layout (32 bytes)

// Scratch buffer offsets (total 384 KB)

// Transform struct (48 bytes): 6 doubles (m00, m01, m10, m11, tx, ty)

.section .rodata, "a", %progbits
.balign 8
.balign 8
ttf_default_path:
    .ascii "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
    .byte 0
ttf_bold_path:
    .ascii "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    .byte 0
ttf_bold_fb_path:
    .ascii "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
    .byte 0
ttf_mono_path:
    .ascii "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
    .byte 0
ttf_mono_fb_path:
    .ascii "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf"
    .byte 0
ttf_arabic_path:
    .ascii "/usr/share/fonts/truetype/noto/NotoNaskhArabic-Regular.ttf"
    .byte 0
ttf_fallback1_path:
    .ascii "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"
    .byte 0
ttf_fallback2_path:
    .ascii "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf"
    .byte 0
ttf_serif_bold_path:
    .ascii "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"
    .byte 0
ttf_serif_bold_fb:
    .ascii "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf"
    .byte 0
ttf_dbl_half:
    .xword 0x3fe0000000000000
ttf_dbl_quarter:
    .xword 0x3fd0000000000000
ttf_dbl_one:
    .xword 0x3ff0000000000000
ttf_dbl_255:
    .xword 0x406fe00000000000
ttf_dbl_inv16384:
    .xword 0x3f10000000000000    // 1.0 / 16384.0
ttf_dbl_inv8:
    .xword 0x3fc0000000000000    // 1.0 / 8.0
ttf_dbl_eps:
    .xword 0x3eb0c6f7a0b5ed8d
ttf_sub_offsets:
    .xword 0x3fc0000000000000, 0x3fd8000000000000, 0x3fe4000000000000, 0x3fec000000000000

// Font slot search order tables (terminated by -1)
ttf_order_reg:
    .byte 0, 3, 4, 5, -1
ttf_order_bold:
    .byte 1, 0, 3, 4, 5, -1
ttf_order_mono:
    .byte 2, 0, 3, 4, 5, -1
ttf_order_serif:
    .byte 5, 0, 3, 4, -1
ttf_order_serif_b:
    .byte 6, 5, 1, 0, 3, 4, -1

// Compact 42-entry Arabic Presentation Forms-B table for U+0621..U+064A
// Each entry: dw isolated, final, initial, medial (0 = form does not exist)
.balign 2
ttf_arabic_forms:
    .hword 0xfe80, 0, 0, 0    // 0x0621 HAMZA (U)
    .hword 0xfe81, 0xfe82, 0, 0    // 0x0622 ALEF WITH MADDA ABOVE (R)
    .hword 0xfe83, 0xfe84, 0, 0    // 0x0623 ALEF WITH HAMZA ABOVE (R)
    .hword 0xfe85, 0xfe86, 0, 0    // 0x0624 WAW WITH HAMZA ABOVE (R)
    .hword 0xfe87, 0xfe88, 0, 0    // 0x0625 ALEF WITH HAMZA BELOW (R)
    .hword 0xfe89, 0xfe8a, 0xfe8b, 0xfe8c    // 0x0626 YEH WITH HAMZA ABOVE (D)
    .hword 0xfe8d, 0xfe8e, 0, 0    // 0x0627 ALEF (R)
    .hword 0xfe8f, 0xfe90, 0xfe91, 0xfe92    // 0x0628 BEH (D)
    .hword 0xfe93, 0xfe94, 0, 0    // 0x0629 TEH MARBUTA (R)
    .hword 0xfe95, 0xfe96, 0xfe97, 0xfe98    // 0x062A TEH (D)
    .hword 0xfe99, 0xfe9a, 0xfe9b, 0xfe9c    // 0x062B THEH (D)
    .hword 0xfe9d, 0xfe9e, 0xfe9f, 0xfea0    // 0x062C JEEM (D)
    .hword 0xfea1, 0xfea2, 0xfea3, 0xfea4    // 0x062D HAH (D)
    .hword 0xfea5, 0xfea6, 0xfea7, 0xfea8    // 0x062E KHAH (D)
    .hword 0xfea9, 0xfeaa, 0, 0    // 0x062F DAL (R)
    .hword 0xfeab, 0xfeac, 0, 0    // 0x0630 THAL (R)
    .hword 0xfead, 0xfeae, 0, 0    // 0x0631 REH (R)
    .hword 0xfeaf, 0xfeb0, 0, 0    // 0x0632 ZAIN (R)
    .hword 0xfeb1, 0xfeb2, 0xfeb3, 0xfeb4    // 0x0633 SEEN (D)
    .hword 0xfeb5, 0xfeb6, 0xfeb7, 0xfeb8    // 0x0634 SHEEN (D)
    .hword 0xfeb9, 0xfeba, 0xfebb, 0xfebc    // 0x0635 SAD (D)
    .hword 0xfebd, 0xfebe, 0xfebf, 0xfec0    // 0x0636 DAD (D)
    .hword 0xfec1, 0xfec2, 0xfec3, 0xfec4    // 0x0637 TAH (D)
    .hword 0xfec5, 0xfec6, 0xfec7, 0xfec8    // 0x0638 ZAH (D)
    .hword 0xfec9, 0xfeca, 0xfecb, 0xfecc    // 0x0639 AIN (D)
    .hword 0xfecd, 0xfece, 0xfecf, 0xfed0    // 0x063A GHAIN (D)
    .hword 0, 0, 0, 0    // 0x063B (unused)
    .hword 0, 0, 0, 0    // 0x063C (unused)
    .hword 0, 0, 0, 0    // 0x063D (unused)
    .hword 0, 0, 0, 0    // 0x063E (unused)
    .hword 0, 0, 0, 0    // 0x063F (unused)
    .hword 0x640, 0x640, 0x640, 0x640    // 0x0640 TATWEEL (D)
    .hword 0xfed1, 0xfed2, 0xfed3, 0xfed4    // 0x0641 FEH (D)
    .hword 0xfed5, 0xfed6, 0xfed7, 0xfed8    // 0x0642 QAF (D)
    .hword 0xfed9, 0xfeda, 0xfedb, 0xfedc    // 0x0643 KAF (D)
    .hword 0xfedd, 0xfede, 0xfedf, 0xfee0    // 0x0644 LAM (D)
    .hword 0xfee1, 0xfee2, 0xfee3, 0xfee4    // 0x0645 MEEM (D)
    .hword 0xfee5, 0xfee6, 0xfee7, 0xfee8    // 0x0646 NOON (D)
    .hword 0xfee9, 0xfeea, 0xfeeb, 0xfeec    // 0x0647 HEH (D)
    .hword 0xfeed, 0xfeee, 0, 0    // 0x0648 WAW (R)
    .hword 0xfeef, 0xfef0, 0, 0    // 0x0649 ALEF MAKSURA (R)
    .hword 0xfef1, 0xfef2, 0xfef3, 0xfef4    // 0x064A YEH (D)

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_ttf_active:
    .skip 4
g_ttf_units_per_em:
    .skip 4
g_ttf_loca_fmt:
    .skip 4
g_ttf_num_glyphs:
    .skip 4
g_ttf_ascent:
    .skip 4
g_ttf_descent:
    .skip 4
g_ttf_num_hmetrics:
    .skip 4
g_ttf_cmap4_segs:
    .skip 4
g_ttf_cmap12_groups:
    .skip 4
g_ttf_font_cnt:
    .skip 4
g_ttf_style:
    .skip 4
g_ttf_clip_active:
    .skip 4
g_ttf_clip_x0:
    .skip 4
g_ttf_clip_y0:
    .skip 4
g_ttf_clip_x1:
    .skip 4
g_ttf_clip_y1:
    .skip 4

g_ttf_data:
    .skip 8
g_ttf_size:
    .skip 8
g_ttf_cmap4_ptr:
    .skip 8
g_ttf_cmap12_ptr:
    .skip 8
g_ttf_hmtx_ptr:
    .skip 8
g_ttf_hmtx_len:
    .skip 8
g_ttf_loca_ptr:
    .skip 8
g_ttf_loca_len:
    .skip 8
g_ttf_glyf_ptr:
    .skip 8
g_ttf_glyf_len:
    .skip 8
g_ttf_cache_ptr:
    .skip 8
g_ttf_scratch_ptr:
    .skip 8

.balign 8
g_ttf_fonts:
    .skip 896

g_ttf_cache_hits:
    .skip 8
g_ttf_cache_misses:
    .skip 8

// Rasterizer working state (single-threaded main renderer)
g_ttf_edge_cnt:
    .skip 4
g_ttf_bbox_valid:
    .skip 4
g_ttf_min_x:
    .skip 8
g_ttf_max_x:
    .skip 8
g_ttf_min_y:
    .skip 8
g_ttf_max_y:
    .skip 8

.section .text, "ax", %progbits
.balign 16

.global ttf_init
.global ttf_load_memory
.global ttf_is_active
.global ttf_get_cache_stats
.global ttf_set_style
.global ttf_get_style
.global ttf_has_bold_font
.global ttf_has_mono_font
.global ttf_set_clip
.global ttf_clear_clip
.global ttf_shape_bidi
.global ttf_measure_char
.global ttf_measure_text
.global ttf_draw_char
.global ttf_draw_text
.global utf8_decode_next
.global g_ttf_cache_hits
.global g_ttf_cache_misses

// ============================================================================
// utf8_decode_next(rdi=ptr, rsi=rem_len) -> eax=unicode_codepoint, edx=bytes_consumed
// Decodes 1/2/3/4-byte UTF-8 sequences cleanly; gracefully falls back to
// ISO-8859-1 / CP1252 single-byte mapping for legacy non-UTF-8 pages/strings.
// ============================================================================
utf8_decode_next:
    cmp x1, #0
    b.le utf8_decode_next.empty
    ldrb w8, [x0]
    cmp w8, #128
    b.lo utf8_decode_next.ascii

// 2-byte UTF-8: 110xxxxx 10xxxxxx (lead byte 0xC2..0xDF)
    cmp w8, #194
    b.lo utf8_decode_next.legacy_byte
    cmp w8, #223
    b.hi utf8_decode_next.chk3
    cmp x1, #2
    b.lo utf8_decode_next.legacy_byte
    ldrb w3, [x0, #1]
    mov w2, w3
    and w2, w2, #0xc0
    cmp w2, #128
    b.ne utf8_decode_next.legacy_byte
    and w8, w8, #0x1f
    lsl w8, w8, #6
    and w3, w3, #0x3f
    orr w8, w8, w3
    mov w2, #2
    return

utf8_decode_next.chk3:
// 3-byte UTF-8: 1110xxxx 10xxxxxx 10xxxxxx (lead byte 0xE0..0xEF)
    cmp w8, #239
    b.hi utf8_decode_next.chk4
    cmp x1, #3
    b.lo utf8_decode_next.legacy_byte
    ldrb w3, [x0, #1]
    mov w2, w3
    and w2, w2, #0xc0
    cmp w2, #128
    b.ne utf8_decode_next.legacy_byte
    ldrb w4, [x0, #2]
    mov w2, w4
    and w2, w2, #0xc0
    cmp w2, #128
    b.ne utf8_decode_next.legacy_byte
    and w8, w8, #0xf
    lsl w8, w8, #12
    and w3, w3, #0x3f
    lsl w3, w3, #6
    and w4, w4, #0x3f
    orr w8, w8, w3
    orr w8, w8, w4
// Reject overlong (< 0x800) or UTF-16 surrogates (0xD800..0xDFFF)
    cmp w8, #2048
    b.lo utf8_decode_next.legacy_byte
    mov w13, #55296
    cmp w8, w13
    b.lo utf8_decode_next.ok3
    mov w13, #57343
    cmp w8, w13
    b.ls utf8_decode_next.legacy_byte
utf8_decode_next.ok3:
    mov w2, #3
    return

utf8_decode_next.chk4:
// 4-byte UTF-8: 11110xxx 10xxxxxx 10xxxxxx 10xxxxxx (lead byte 0xF0..0xF4)
    cmp w8, #244
    b.hi utf8_decode_next.legacy_byte
    cmp x1, #4
    b.lo utf8_decode_next.legacy_byte
    ldrb w3, [x0, #1]
    mov w2, w3
    and w2, w2, #0xc0
    cmp w2, #128
    b.ne utf8_decode_next.legacy_byte
    ldrb w4, [x0, #2]
    mov w2, w4
    and w2, w2, #0xc0
    cmp w2, #128
    b.ne utf8_decode_next.legacy_byte
    ldrb w5, [x0, #3]
    mov w2, w5
    and w2, w2, #0xc0
    cmp w2, #128
    b.ne utf8_decode_next.legacy_byte
    and w8, w8, #0x7
    lsl w8, w8, #18
    and w3, w3, #0x3f
    lsl w3, w3, #12
    and w4, w4, #0x3f
    lsl w4, w4, #6
    and w5, w5, #0x3f
    orr w8, w8, w3
    orr w8, w8, w4
    orr w8, w8, w5
    cmp w8, #65536
    b.lo utf8_decode_next.legacy_byte
    movn w13, #0xffef, lsl #16
    cmp w8, w13
    b.hi utf8_decode_next.legacy_byte
    mov w2, #4
    return

utf8_decode_next.ascii:
    cmp w8, #32
    b.hs utf8_decode_next.ascii_ok
    mov w8, #32
utf8_decode_next.ascii_ok:
    mov w2, #1
    return

utf8_decode_next.legacy_byte:
    ldrb w0, [x0]
    call _ttf_map_byte
    mov w2, #1
    return

utf8_decode_next.empty:
    mov w8, #32
    mov w2, #0
    return

// ============================================================================
// Internal helper: _ttf_map_byte(edi=raw_byte) -> eax=unicode_codepoint
// Maps internal Latin-1 / CP1252 DOM bytes to BMP Unicode codepoints.
// ============================================================================
_ttf_map_byte:
    and w0, w0, #0xff
    cmp w0, #32
    b.lo _ttf_map_byte.sp
    cmp w0, #126
    b.ls _ttf_map_byte.direct
    cmp w0, #160
    b.hs _ttf_map_byte.direct
    cmp w0, #128
    b.eq _ttf_map_byte.euro
    cmp w0, #149
    b.eq _ttf_map_byte.bullet
    cmp w0, #150
    b.eq _ttf_map_byte.ndash
    cmp w0, #151
    b.eq _ttf_map_byte.mdash
_ttf_map_byte.sp:
    mov w8, #32
    return
_ttf_map_byte.direct:
    mov w8, w0
    return
_ttf_map_byte.euro:
    mov w8, #8364
    return
_ttf_map_byte.bullet:
    mov w8, #8226
    return
_ttf_map_byte.ndash:
    mov w8, #8211
    return
_ttf_map_byte.mdash:
    mov w8, #8212
    return

// ============================================================================
// Internal helper: _ttf_floor(xmm0=val) -> eax (int32 floor)
// ============================================================================
_ttf_floor:
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt1
    mov w8, #0x80000000
.Lt1:
    scvtf d1, w8
    fcmp d1, d0
    b.le _ttf_floor.ok
    sub w8, w8, #1
_ttf_floor.ok:
    return

// ============================================================================
// Internal helper: _ttf_ceil(xmm0=val) -> eax (int32 ceil)
// ============================================================================
_ttf_ceil:
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt2
    mov w8, #0x80000000
.Lt2:
    scvtf d1, w8
    fcmp d1, d0
    b.ge _ttf_ceil.ok
    add w8, w8, #1
_ttf_ceil.ok:
    return

// ============================================================================
// ttf_is_active() -> eax (1 if loaded, 0 otherwise)
// ============================================================================
ttf_is_active:
    adrp x16, g_ttf_active
    ldr w8, [x16, :lo12:g_ttf_active]
    return

// ============================================================================
// ttf_set_style(edi=style_flags)
// bit 0 (1) = Bold, bit 1 (2) = Monospace, bit 2 (4) = Italic, bit 3 (8) = Serif
// ============================================================================
ttf_set_style:
    and w0, w0, #0xf
    adrp x16, g_ttf_style
    str w0, [x16, :lo12:g_ttf_style]
    return

// ============================================================================
// ttf_get_style() -> eax (active style_flags)
// ============================================================================
ttf_get_style:
    adrp x16, g_ttf_style
    ldr w8, [x16, :lo12:g_ttf_style]
    return

// ============================================================================
// ttf_has_bold_font() -> eax (1 if dedicated Bold TTF slot loaded, 0 otherwise)
// ============================================================================
ttf_has_bold_font:
    adrp x8, g_ttf_fonts
    add x8, x8, :lo12:g_ttf_fonts
    ldr w8, [x8, #128]    // mov eax, [rax + (TF_SLOT_BOLD * TF_STRUCT_SIZE) + TF_ACTIVE]
    return

// ============================================================================
// ttf_has_mono_font() -> eax (1 if dedicated Mono TTF slot loaded, 0 otherwise)
// ============================================================================
ttf_has_mono_font:
    adrp x8, g_ttf_fonts
    add x8, x8, :lo12:g_ttf_fonts
    ldr w8, [x8, #256]    // mov eax, [rax + (TF_SLOT_MONO * TF_STRUCT_SIZE) + TF_ACTIVE]
    return

// ============================================================================
// ttf_set_clip(edi=x0, esi=y0, edx=x1, ecx=y1)
// Activates clip rect for TrueType glyph blitting.
// ============================================================================
ttf_set_clip:
    adrp x16, g_ttf_clip_x0
    str w0, [x16, :lo12:g_ttf_clip_x0]
    adrp x16, g_ttf_clip_y0
    str w1, [x16, :lo12:g_ttf_clip_y0]
    adrp x16, g_ttf_clip_x1
    str w2, [x16, :lo12:g_ttf_clip_x1]
    adrp x16, g_ttf_clip_y1
    str w3, [x16, :lo12:g_ttf_clip_y1]
    mov w14, #1
    adrp x16, g_ttf_clip_active
    str w14, [x16, :lo12:g_ttf_clip_active]
    return

// ============================================================================
// ttf_clear_clip()
// Resets TrueType glyph clip rect to full framebuffer.
// ============================================================================
ttf_clear_clip:
    adrp x16, g_ttf_clip_active
    str wzr, [x16, :lo12:g_ttf_clip_active]
    return

// ============================================================================
// ttf_get_cache_stats(rdi=hits_out, rsi=misses_out)
// ============================================================================
ttf_get_cache_stats:
    cbz x0, ttf_get_cache_stats.no_h
    adrp x16, g_ttf_cache_hits
    ldr x8, [x16, :lo12:g_ttf_cache_hits]
    str x8, [x0]
ttf_get_cache_stats.no_h:
    cbz x1, ttf_get_cache_stats.done
    adrp x16, g_ttf_cache_misses
    ldr x8, [x16, :lo12:g_ttf_cache_misses]
    str x8, [x1]
ttf_get_cache_stats.done:
    return

// ============================================================================
// Internal: _ttf_bind_font(rdi=font_ptr)
// Binds a TtfFont slot to the active rasterizer global table pointers.
// ============================================================================
_ttf_bind_font:
    ldr w8, [x0, #4]    // mov eax, [rdi + TF_UNITS_PER_EM]
    adrp x16, g_ttf_units_per_em
    str w8, [x16, :lo12:g_ttf_units_per_em]
    ldr w8, [x0, #8]    // mov eax, [rdi + TF_LOCA_FMT]
    adrp x16, g_ttf_loca_fmt
    str w8, [x16, :lo12:g_ttf_loca_fmt]
    ldr w8, [x0, #12]    // mov eax, [rdi + TF_NUM_GLYPHS]
    adrp x16, g_ttf_num_glyphs
    str w8, [x16, :lo12:g_ttf_num_glyphs]
    ldr w8, [x0, #16]    // mov eax, [rdi + TF_ASCENT]
    adrp x16, g_ttf_ascent
    str w8, [x16, :lo12:g_ttf_ascent]
    ldr w8, [x0, #20]    // mov eax, [rdi + TF_DESCENT]
    adrp x16, g_ttf_descent
    str w8, [x16, :lo12:g_ttf_descent]
    ldr w8, [x0, #24]    // mov eax, [rdi + TF_NUM_HMETRICS]
    adrp x16, g_ttf_num_hmetrics
    str w8, [x16, :lo12:g_ttf_num_hmetrics]
    ldr w8, [x0, #28]    // mov eax, [rdi + TF_CMAP4_SEGS]
    adrp x16, g_ttf_cmap4_segs
    str w8, [x16, :lo12:g_ttf_cmap4_segs]
    ldr w8, [x0, #32]    // mov eax, [rdi + TF_CMAP12_GROUPS]
    adrp x16, g_ttf_cmap12_groups
    str w8, [x16, :lo12:g_ttf_cmap12_groups]
    ldr x8, [x0, #40]    // mov rax, [rdi + TF_DATA]
    adrp x16, g_ttf_data
    str x8, [x16, :lo12:g_ttf_data]
    ldr x8, [x0, #48]    // mov rax, [rdi + TF_SIZE_BYTES]
    adrp x16, g_ttf_size
    str x8, [x16, :lo12:g_ttf_size]
    ldr x8, [x0, #56]    // mov rax, [rdi + TF_CMAP4_PTR]
    adrp x16, g_ttf_cmap4_ptr
    str x8, [x16, :lo12:g_ttf_cmap4_ptr]
    ldr x8, [x0, #64]    // mov rax, [rdi + TF_CMAP12_PTR]
    adrp x16, g_ttf_cmap12_ptr
    str x8, [x16, :lo12:g_ttf_cmap12_ptr]
    ldr x8, [x0, #72]    // mov rax, [rdi + TF_HMTX_PTR]
    adrp x16, g_ttf_hmtx_ptr
    str x8, [x16, :lo12:g_ttf_hmtx_ptr]
    ldr x8, [x0, #80]    // mov rax, [rdi + TF_HMTX_LEN]
    adrp x16, g_ttf_hmtx_len
    str x8, [x16, :lo12:g_ttf_hmtx_len]
    ldr x8, [x0, #88]    // mov rax, [rdi + TF_LOCA_PTR]
    adrp x16, g_ttf_loca_ptr
    str x8, [x16, :lo12:g_ttf_loca_ptr]
    ldr x8, [x0, #96]    // mov rax, [rdi + TF_LOCA_LEN]
    adrp x16, g_ttf_loca_len
    str x8, [x16, :lo12:g_ttf_loca_len]
    ldr x8, [x0, #104]    // mov rax, [rdi + TF_GLYF_PTR]
    adrp x16, g_ttf_glyf_ptr
    str x8, [x16, :lo12:g_ttf_glyf_ptr]
    ldr x8, [x0, #112]    // mov rax, [rdi + TF_GLYF_LEN]
    adrp x16, g_ttf_glyf_len
    str x8, [x16, :lo12:g_ttf_glyf_len]
    return

// ============================================================================
// Internal: _ttf_parse_sfnt_into(rdi=sfnt_ptr, rsi=sfnt_len, rdx=font_ptr) -> rax=1/0
// Parses head/maxp/cmap(format 4 + format 12)/hhea/hmtx/loca/glyf into font_ptr.
// ============================================================================
_ttf_parse_sfnt_into:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #152    // 6 pushes + ret + 152 = 208 (16-byte aligned!)

// Locals on stack:
// [rsp + 0]   = head_ptr
// [rsp + 8]   = maxp_ptr
// [rsp + 16]  = cmap_ptr
// [rsp + 24]  = hhea_ptr
// [rsp + 32]  = cmap_len
// [rsp + 40]  = hmtx_ptr
// [rsp + 48]  = hmtx_len
// [rsp + 56]  = loca_ptr
// [rsp + 64]  = loca_len
// [rsp + 72]  = glyf_ptr
// [rsp + 80]  = glyf_len
// [rsp + 88]  = units_per_em (d) / loca_fmt (d)
// [rsp + 96]  = num_glyphs (d) / num_hmetrics (d)
// [rsp + 104] = ascent (d) / descent (d)
// [rsp + 112] = font_ptr (qword)
// [rsp + 120] = cmap12_ptr (qword)
// [rsp + 128] = cmap12_groups (d) / cmap4_segs (d)

    mov x19, x0    // font_base
    mov x22, x1    // font_size
    str x2, [x28, #112]    // font_ptr
    cbz x19, _ttf_parse_sfnt_into.fail
    cbz x2, _ttf_parse_sfnt_into.fail
    cmp x22, #64
    b.lo _ttf_parse_sfnt_into.fail
    mov x13, #0x2000000
    cmp x22, x13
    b.hi _ttf_parse_sfnt_into.fail

// Validate SFNT offset table: numTables at +4 (BE)
    ldrh w23, [x19, #4]
    rev16 w14, w23
    bfi x23, x14, #0, #16
    cbz w23, _ttf_parse_sfnt_into.fail
    cmp w23, #256
    b.hi _ttf_parse_sfnt_into.fail
    mov w8, w23
    lsl w8, w8, #4
    add w8, w8, #12
    cmp x8, x22
    b.hi _ttf_parse_sfnt_into.fail

// Clear local table pointers
    mov w8, #0
    str x8, [x28]
    str x8, [x28, #8]
    str x8, [x28, #16]
    str x8, [x28, #24]
    str x8, [x28, #32]
    str x8, [x28, #40]
    str x8, [x28, #48]
    str x8, [x28, #56]
    str x8, [x28, #64]
    str x8, [x28, #72]
    str x8, [x28, #80]
    str x8, [x28, #120]
    str x8, [x28, #128]

// Scan SFNT table directory
    mov w3, #0
_ttf_parse_sfnt_into.dir_loop:
    cmp w3, w23
    b.hs _ttf_parse_sfnt_into.dir_done
    mov w8, w3
    lsl w8, w8, #4
    add x4, x19, x8
    add x4, x4, #12
    ldr w5, [x4]
    ldr w9, [x4, #8]
    rev w9, w9
    ldr w10, [x4, #12]
    rev w10, w10

    add x8, x9, x10
    cmp x8, x22
    b.hi _ttf_parse_sfnt_into.dir_next
    add x2, x19, x9

    movz w13, #0x6568
    movk w13, #0x6461, lsl #16
    cmp w5, w13
    b.eq _ttf_parse_sfnt_into.t_head
    movz w13, #0x616d
    movk w13, #0x7078, lsl #16
    cmp w5, w13
    b.eq _ttf_parse_sfnt_into.t_maxp
    movz w13, #0x6d63
    movk w13, #0x7061, lsl #16
    cmp w5, w13
    b.eq _ttf_parse_sfnt_into.t_cmap
    movz w13, #0x6868
    movk w13, #0x6165, lsl #16
    cmp w5, w13
    b.eq _ttf_parse_sfnt_into.t_hhea
    movz w13, #0x6d68
    movk w13, #0x7874, lsl #16
    cmp w5, w13
    b.eq _ttf_parse_sfnt_into.t_hmtx
    movz w13, #0x6f6c
    movk w13, #0x6163, lsl #16
    cmp w5, w13
    b.eq _ttf_parse_sfnt_into.t_loca
    movz w13, #0x6c67
    movk w13, #0x6679, lsl #16
    cmp w5, w13
    b.eq _ttf_parse_sfnt_into.t_glyf
    b _ttf_parse_sfnt_into.dir_next

_ttf_parse_sfnt_into.t_head:
    cmp w10, #54
    b.lo _ttf_parse_sfnt_into.dir_next
    str x2, [x28]
    b _ttf_parse_sfnt_into.dir_next
_ttf_parse_sfnt_into.t_maxp:
    cmp w10, #6
    b.lo _ttf_parse_sfnt_into.dir_next
    str x2, [x28, #8]
    b _ttf_parse_sfnt_into.dir_next
_ttf_parse_sfnt_into.t_cmap:
    cmp w10, #12
    b.lo _ttf_parse_sfnt_into.dir_next
    str x2, [x28, #16]
    str x10, [x28, #32]
    b _ttf_parse_sfnt_into.dir_next
_ttf_parse_sfnt_into.t_hhea:
    cmp w10, #36
    b.lo _ttf_parse_sfnt_into.dir_next
    str x2, [x28, #24]
    b _ttf_parse_sfnt_into.dir_next
_ttf_parse_sfnt_into.t_hmtx:
    str x2, [x28, #40]
    str x10, [x28, #48]
    b _ttf_parse_sfnt_into.dir_next
_ttf_parse_sfnt_into.t_loca:
    str x2, [x28, #56]
    str x10, [x28, #64]
    b _ttf_parse_sfnt_into.dir_next
_ttf_parse_sfnt_into.t_glyf:
    str x2, [x28, #72]
    str x10, [x28, #80]
_ttf_parse_sfnt_into.dir_next:
    add w3, w3, #1
    b _ttf_parse_sfnt_into.dir_loop

_ttf_parse_sfnt_into.dir_done:
    ldr x14, [x28]
    cbz x14, _ttf_parse_sfnt_into.fail
    ldr x14, [x28, #8]
    cbz x14, _ttf_parse_sfnt_into.fail
    ldr x14, [x28, #16]
    cbz x14, _ttf_parse_sfnt_into.fail
    ldr x14, [x28, #24]
    cbz x14, _ttf_parse_sfnt_into.fail
    ldr x14, [x28, #40]
    cbz x14, _ttf_parse_sfnt_into.fail
    ldr x14, [x28, #56]
    cbz x14, _ttf_parse_sfnt_into.fail
    ldr x14, [x28, #72]
    cbz x14, _ttf_parse_sfnt_into.fail

// Parse head
    ldr x4, [x28]
    ldrh w8, [x4, #18]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    cbz w8, _ttf_parse_sfnt_into.fail
    str w8, [x28, #88]
    ldrh w8, [x4, #50]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    str w8, [x28, #92]

// Parse maxp
    ldr x4, [x28, #8]
    ldrh w8, [x4, #4]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    cbz w8, _ttf_parse_sfnt_into.fail
    str w8, [x28, #96]

// Parse hhea
    ldr x4, [x28, #24]
    ldrh w8, [x4, #4]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    str w8, [x28, #104]
    ldrh w8, [x4, #6]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    str w8, [x28, #108]
    ldrh w8, [x4, #34]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    cbz w8, _ttf_parse_sfnt_into.fail
// Validate hmtx table has at least numOfLongHorMetrics * 4 bytes (or clamp)
    ldr x3, [x28, #48]    // hmtx_len
    lsr x3, x3, #2    // max valid hMetrics entries
    cbz x3, _ttf_parse_sfnt_into.fail
    cmp x8, x3
    b.ls _ttf_parse_sfnt_into.hm_ok
    mov w8, w3
_ttf_parse_sfnt_into.hm_ok:
    str w8, [x28, #100]

// Parse cmap: locate BOTH format 4 (BMP) AND format 12 (full Unicode) subtables!
    ldr x4, [x28, #16]    // cmap_ptr
    ldr x5, [x28, #32]    // cmap_len
    ldrh w9, [x4, #2]
    rev16 w14, w9    // numSubtables
    bfi x9, x14, #0, #16
    mov w3, #0
    mov w24, #0    // best format 4 subtable ptr
_ttf_parse_sfnt_into.cmap_loop:
    cmp w3, w9
    b.hs _ttf_parse_sfnt_into.cmap_done
    lsl x8, x3, #3
    add x8, x8, #12
    cmp x8, x5
    b.hi _ttf_parse_sfnt_into.cmap_done
    add x2, x4, x3, lsl #3
    add x2, x2, #4
    ldrh w8, [x2]
    rev16 w14, w8    // platformID
    bfi x8, x14, #0, #16
    ldrh w1, [x2, #2]
    rev16 w14, w1    // encodingID
    bfi x1, x14, #0, #16
    ldr w0, [x2, #4]
    rev w0, w0    // subtable offset
    add x10, x0, #16
    cmp x10, x5
    b.hi _ttf_parse_sfnt_into.cmap_next
    add x10, x4, x0    // subtable ptr
    ldrh w21, [x10]
    rev16 w14, w21    // format
    bfi x21, x14, #0, #16

    cmp w21, #4
    b.eq _ttf_parse_sfnt_into.cmap_f4
    cmp w21, #12
    b.eq _ttf_parse_sfnt_into.cmap_f12
    b _ttf_parse_sfnt_into.cmap_next

_ttf_parse_sfnt_into.cmap_f4:
    cmp w8, #3
    b.ne _ttf_parse_sfnt_into.cmap4_chk0
    cmp w1, #1
    b.ne _ttf_parse_sfnt_into.cmap_next
    mov x24, x10    // preferred (3, 1)
    b _ttf_parse_sfnt_into.cmap_next
_ttf_parse_sfnt_into.cmap4_chk0:
    cbnz w8, _ttf_parse_sfnt_into.cmap_next
    cbnz x24, _ttf_parse_sfnt_into.cmap_next
    mov x24, x10
    b _ttf_parse_sfnt_into.cmap_next

_ttf_parse_sfnt_into.cmap_f12:
// Validate format 12: u32 numGroups at +12, 12 bytes per group starting at +16
    ldr w2, [x10, #12]
    rev w2, w2    // numGroups
    cbz w2, _ttf_parse_sfnt_into.cmap_next
    cmp w2, #131072
    b.hi _ttf_parse_sfnt_into.cmap_next
    mov x13, #12
    mul x21, x2, x13
    add x21, x21, #16
    add x21, x21, x0
    cmp x21, x5
    b.hi _ttf_parse_sfnt_into.cmap_next
// Prefer platform 3 enc 10 or platform 0 enc 4, else first valid format 12
    cmp w8, #3
    b.ne _ttf_parse_sfnt_into.cmap12_chk0
    cmp w1, #10
    b.ne _ttf_parse_sfnt_into.cmap12_fb
    str x10, [x28, #120]
    str w2, [x28, #128]
    b _ttf_parse_sfnt_into.cmap_next
_ttf_parse_sfnt_into.cmap12_chk0:
    cbnz w8, _ttf_parse_sfnt_into.cmap_next
    cmp w1, #4
    b.ne _ttf_parse_sfnt_into.cmap12_fb
    ldr x14, [x28, #120]
    cbnz x14, _ttf_parse_sfnt_into.cmap_next
    str x10, [x28, #120]
    str w2, [x28, #128]
    b _ttf_parse_sfnt_into.cmap_next
_ttf_parse_sfnt_into.cmap12_fb:
    ldr x14, [x28, #120]
    cbnz x14, _ttf_parse_sfnt_into.cmap_next
    str x10, [x28, #120]
    str w2, [x28, #128]
_ttf_parse_sfnt_into.cmap_next:
    add w3, w3, #1
    b _ttf_parse_sfnt_into.cmap_loop

_ttf_parse_sfnt_into.cmap_done:
    mov w21, #0    // cmap4_segs = 0
    cbz x24, _ttf_parse_sfnt_into.chk_any_cmap
    ldrh w21, [x24, #6]
    rev16 w14, w21
    bfi x21, x14, #0, #16
    tst w21, #0x1
    b.ne _ttf_parse_sfnt_into.bad_cmap4    // segCountX2 must be even
    lsr w21, w21, #1    // segCount
    cbz w21, _ttf_parse_sfnt_into.bad_cmap4
// Verify entire format 4 header + 4*segCount arrays fit inside cmap table
    mov x8, x24
    ldr x15, [x28, #16]    // subtable offset inside cmap
    sub x8, x8, x15
    mov x3, x21
    lsl x3, x3, #3    // 8 * segCount
    add x8, x8, x3
    add x8, x8, #16    // 14-byte header + 2-byte reservedPad
    ldr x15, [x28, #32]    // <= cmap_len?
    cmp x8, x15
    b.ls _ttf_parse_sfnt_into.chk_any_cmap
_ttf_parse_sfnt_into.bad_cmap4:
    mov w21, #0
    mov w24, #0    // invalid format 4
_ttf_parse_sfnt_into.chk_any_cmap:
    str w21, [x28, #132]
    mov x8, x24
    ldr x15, [x28, #120]
    orr x8, x8, x15
    cmp x8, #0
    b.eq _ttf_parse_sfnt_into.fail    // need at least format 4 or format 12

// Commit parsed fields into font_ptr
    ldr x2, [x28, #112]
    str x19, [x2, #40]    // mov [rdx + TF_DATA], rbx
    str x22, [x2, #48]    // mov [rdx + TF_SIZE_BYTES], r13
    str x24, [x2, #56]    // mov [rdx + TF_CMAP4_PTR], r15
    ldr w8, [x28, #132]
    str w8, [x2, #28]    // mov [rdx + TF_CMAP4_SEGS], eax
    ldr x8, [x28, #120]
    str x8, [x2, #64]    // mov [rdx + TF_CMAP12_PTR], rax
    ldr w8, [x28, #128]
    str w8, [x2, #32]    // mov [rdx + TF_CMAP12_GROUPS], eax
    ldr x8, [x28, #40]
    str x8, [x2, #72]    // mov [rdx + TF_HMTX_PTR], rax
    ldr x8, [x28, #48]
    str x8, [x2, #80]    // mov [rdx + TF_HMTX_LEN], rax
    ldr x8, [x28, #56]
    str x8, [x2, #88]    // mov [rdx + TF_LOCA_PTR], rax
    ldr x8, [x28, #64]
    str x8, [x2, #96]    // mov [rdx + TF_LOCA_LEN], rax
    ldr x8, [x28, #72]
    str x8, [x2, #104]    // mov [rdx + TF_GLYF_PTR], rax
    ldr x8, [x28, #80]
    str x8, [x2, #112]    // mov [rdx + TF_GLYF_LEN], rax
    ldr w8, [x28, #88]
    str w8, [x2, #4]    // mov [rdx + TF_UNITS_PER_EM], eax
    ldr w8, [x28, #92]
    str w8, [x2, #8]    // mov [rdx + TF_LOCA_FMT], eax
    ldr w8, [x28, #96]
    str w8, [x2, #12]    // mov [rdx + TF_NUM_GLYPHS], eax
    ldr w8, [x28, #100]
    str w8, [x2, #24]    // mov [rdx + TF_NUM_HMETRICS], eax
    ldr w8, [x28, #104]
    str w8, [x2, #16]    // mov [rdx + TF_ASCENT], eax
    ldr w8, [x28, #108]
    str w8, [x2, #20]    // mov [rdx + TF_DESCENT], eax
    mov w14, #1    // mov dword [rdx + TF_ACTIVE], 1
    str w14, [x2]

    mov w8, #1
    b _ttf_parse_sfnt_into.epilogue
_ttf_parse_sfnt_into.fail:
    mov w8, #0
_ttf_parse_sfnt_into.epilogue:
    add x28, x28, #152
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _ttf_ensure_buffers() -> rax=1 ok, 0 fail
// Ensures 512-slot glyph cache & 384KB scratch buffer are allocated, clears cache.
// ============================================================================
_ttf_ensure_buffers:
    adrp x16, g_ttf_cache_ptr
    ldr x8, [x16, :lo12:g_ttf_cache_ptr]
    cbnz x8, _ttf_ensure_buffers.clear_cache
    mov w0, #0x800000    // mov rdi, TTF_CACHE_SLOTS * TTF_SLOT_SIZE
    call mem_alloc_pages
    cbz x8, _ttf_ensure_buffers.fail
    adrp x16, g_ttf_cache_ptr
    str x8, [x16, :lo12:g_ttf_cache_ptr]
_ttf_ensure_buffers.clear_cache:
    mov x2, x8
    mov w3, #1024    // mov ecx, TTF_CACHE_SLOTS
_ttf_ensure_buffers.init_cache:
    mov w14, #-1    // mov dword [rdx + TSLOT_CP], -1
    str w14, [x2]
    add x2, x2, #8192    // add rdx, TTF_SLOT_SIZE
    subs w3, w3, #1
    b.ne _ttf_ensure_buffers.init_cache

    adrp x16, g_ttf_scratch_ptr
    ldr x14, [x16, :lo12:g_ttf_scratch_ptr]
    cbnz x14, _ttf_ensure_buffers.ok
    mov w0, #0x60000    // mov rdi, TTF_SCRATCH_SIZE
    call mem_alloc_pages
    cbz x8, _ttf_ensure_buffers.fail
    adrp x16, g_ttf_scratch_ptr
    str x8, [x16, :lo12:g_ttf_scratch_ptr]
_ttf_ensure_buffers.ok:
    adrp x16, g_ttf_cache_hits
    str xzr, [x16, :lo12:g_ttf_cache_hits]
    adrp x16, g_ttf_cache_misses
    str xzr, [x16, :lo12:g_ttf_cache_misses]
    mov w8, #1
    return
_ttf_ensure_buffers.fail:
    mov w8, #0
    return

// ============================================================================
// ttf_load_memory(rdi=sfnt_ptr, rsi=sfnt_len) -> rax=1 if loaded, 0 on error
// Parses an in-memory SFNT (.ttf) buffer into primary slot 0 (preserving any
// loaded style/fallback fonts in slots 1..5) and clears the glyph cache.
// ============================================================================
ttf_load_memory:
    str x19, [x28, #-8]!
    adrp x19, g_ttf_fonts
    add x19, x19, :lo12:g_ttf_fonts
    mov x2, x19
    call _ttf_parse_sfnt_into
    cbz w8, ttf_load_memory.fail
    call _ttf_ensure_buffers
    cbz w8, ttf_load_memory.fail
    mov x0, x19
    call _ttf_bind_font
    adrp x16, g_ttf_font_cnt
    ldr w14, [x16, :lo12:g_ttf_font_cnt]
    cmp w14, #1
    b.hs ttf_load_memory.cnt_ok
    mov w14, #1
    adrp x16, g_ttf_font_cnt
    str w14, [x16, :lo12:g_ttf_font_cnt]
ttf_load_memory.cnt_ok:
    adrp x16, g_ttf_style
    str wzr, [x16, :lo12:g_ttf_style]
    mov w14, #1
    adrp x16, g_ttf_active
    str w14, [x16, :lo12:g_ttf_active]
    mov w8, #1
    ldr x19, [x28], #8
    return
ttf_load_memory.fail:
    mov w8, #0
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _ttf_load_file_into(rdi=path_cstr, rsi=font_ptr) -> rax=1 ok, 0 fail
// ============================================================================
_ttf_load_file_into:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #152    // stat buf (144) + align

    mov x19, x1    // font_ptr
    mov x1, x0    // path
    mov x22, x0
    mov w0, #-100    // mov edi, AT_FDCWD
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.pl _ttf_load_file_into.opened
    mov x0, x22
    call android_open_font    // the same role in /system/fonts
_ttf_load_file_into.opened:
    cmp x8, #0
    b.mi _ttf_load_file_into.fail
    mov w21, w8    // fd

    mov w0, w21
    mov x1, x28
    call sys_fstat
    cmp x8, #0
    b.mi _ttf_load_file_into.fail_close

    ldr x22, [x28, #48]    // mov r13, [rsp + STAT_ST_SIZE]
    cmp x22, #64
    b.lo _ttf_load_file_into.fail_close
    mov x13, #0x2000000
    cmp x22, x13
    b.hi _ttf_load_file_into.fail_close

    mov w0, #0
    mov x1, x22
    mov w2, #1    // mov edx, PROT_READ
    mov w3, #2    // mov ecx, MAP_PRIVATE
    mov w4, w21
    mov w5, #0
    call sys_mmap
    str x8, [x28, #-8]!
    mov w0, w21
    call sys_close
    ldr x8, [x28], #8
    cmn x8, #4096
    b.hs _ttf_load_file_into.fail

    mov x0, x8
    mov x1, x22
    mov x2, x19
    call _ttf_parse_sfnt_into
    b _ttf_load_file_into.epilogue

_ttf_load_file_into.fail_close:
    mov w0, w21
    call sys_close
_ttf_load_file_into.fail:
    mov w8, #0
_ttf_load_file_into.epilogue:
    add x28, x28, #152
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// ttf_init(rdi=path_cstr_or_null) -> rax=1 if loaded, 0 if unavailable
// Loads primary Regular + Bold + Monospace + Arabic + Unicode fallback fonts
// into dedicated slots g_ttf_fonts[0..5]. Gracefully skips missing optional
// system fonts; returns 0 immediately if explicit user --font path fails!
// ============================================================================
ttf_init:
    stp x21, x19, [x28, #-16]!
    adrp x16, g_ttf_active
    ldr w14, [x16, :lo12:g_ttf_active]
    cbnz w14, ttf_init.ret_one

    mov x21, x0    // optional custom primary path
    adrp x19, g_ttf_fonts
    add x19, x19, :lo12:g_ttf_fonts
    adrp x16, g_ttf_font_cnt
    str wzr, [x16, :lo12:g_ttf_font_cnt]
    adrp x16, g_ttf_style
    str wzr, [x16, :lo12:g_ttf_style]

// Slot 0 (Regular): user path if specified, else DejaVuSans.ttf
    mov x0, x21
    cbnz x0, ttf_init.have_p0
    adrp x0, ttf_default_path
    add x0, x0, :lo12:ttf_default_path
ttf_init.have_p0:
    mov x1, x19    // lea rsi, [rbx + TF_SLOT_REG * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbnz w8, ttf_init.p0_ok
// If user explicitly passed --font <path> and it failed, fall back to embedded bitmap AA!
    cbnz x21, ttf_init.fail
// If default DejaVuSans.ttf missing, try LiberationSans-Regular.ttf as Slot 0
    adrp x0, ttf_fallback1_path
    add x0, x0, :lo12:ttf_fallback1_path
    mov x1, x19    // lea rsi, [rbx + TF_SLOT_REG * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbz w8, ttf_init.fail
ttf_init.p0_ok:
    mov w14, #1
    adrp x16, g_ttf_font_cnt
    str w14, [x16, :lo12:g_ttf_font_cnt]

// Slot 1 (Bold): DejaVuSans-Bold.ttf -> fallback LiberationSans-Bold.ttf
    adrp x0, ttf_bold_path
    add x0, x0, :lo12:ttf_bold_path
    add x1, x19, #128    // lea rsi, [rbx + TF_SLOT_BOLD * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbnz w8, ttf_init.bold_ok
    adrp x0, ttf_bold_fb_path
    add x0, x0, :lo12:ttf_bold_fb_path
    add x1, x19, #128    // lea rsi, [rbx + TF_SLOT_BOLD * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbz w8, ttf_init.load_mono
ttf_init.bold_ok:
    adrp x16, g_ttf_font_cnt
    ldr w14, [x16, :lo12:g_ttf_font_cnt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_ttf_font_cnt]

ttf_init.load_mono:
// Slot 2 (Monospace): DejaVuSansMono.ttf -> fallback LiberationMono-Regular.ttf
    adrp x0, ttf_mono_path
    add x0, x0, :lo12:ttf_mono_path
    add x1, x19, #256    // lea rsi, [rbx + TF_SLOT_MONO * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbnz w8, ttf_init.mono_ok
    adrp x0, ttf_mono_fb_path
    add x0, x0, :lo12:ttf_mono_fb_path
    add x1, x19, #256    // lea rsi, [rbx + TF_SLOT_MONO * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbz w8, ttf_init.load_arabic
ttf_init.mono_ok:
    adrp x16, g_ttf_font_cnt
    ldr w14, [x16, :lo12:g_ttf_font_cnt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_ttf_font_cnt]

ttf_init.load_arabic:
// Slot 3 (Arabic fallback): NotoNaskhArabic-Regular.ttf
    adrp x0, ttf_arabic_path
    add x0, x0, :lo12:ttf_arabic_path
    add x1, x19, #384    // lea rsi, [rbx + TF_SLOT_ARABIC * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbz w8, ttf_init.load_fb1
    adrp x16, g_ttf_font_cnt
    ldr w14, [x16, :lo12:g_ttf_font_cnt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_ttf_font_cnt]

ttf_init.load_fb1:
// Slot 4 (Unicode fallback 1): LiberationSans-Regular.ttf
    adrp x0, ttf_fallback1_path
    add x0, x0, :lo12:ttf_fallback1_path
    add x1, x19, #512    // lea rsi, [rbx + TF_SLOT_FB1 * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbz w8, ttf_init.load_fb2
    adrp x16, g_ttf_font_cnt
    ldr w14, [x16, :lo12:g_ttf_font_cnt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_ttf_font_cnt]

ttf_init.load_fb2:
// Slot 5 (Unicode fallback 2 / Serif Regular): DejaVuSerif.ttf
    adrp x0, ttf_fallback2_path
    add x0, x0, :lo12:ttf_fallback2_path
    add x1, x19, #640    // lea rsi, [rbx + TF_SLOT_FB2 * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbz w8, ttf_init.load_serif_bold
    adrp x16, g_ttf_font_cnt
    ldr w14, [x16, :lo12:g_ttf_font_cnt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_ttf_font_cnt]

ttf_init.load_serif_bold:
// Slot 6 (Serif Bold): DejaVuSerif-Bold.ttf -> fallback LiberationSerif-Bold.ttf
    adrp x0, ttf_serif_bold_path
    add x0, x0, :lo12:ttf_serif_bold_path
    add x1, x19, #768    // lea rsi, [rbx + TF_SLOT_SERIF_BOLD * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbnz w8, ttf_init.sb_ok
    adrp x0, ttf_serif_bold_fb
    add x0, x0, :lo12:ttf_serif_bold_fb
    add x1, x19, #768    // lea rsi, [rbx + TF_SLOT_SERIF_BOLD * TF_STRUCT_SIZE]
    call _ttf_load_file_into
    cbz w8, ttf_init.finalize
ttf_init.sb_ok:
    adrp x16, g_ttf_font_cnt
    ldr w14, [x16, :lo12:g_ttf_font_cnt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_ttf_font_cnt]

ttf_init.finalize:
    call _ttf_ensure_buffers
    cbz w8, ttf_init.fail
    mov x0, x19    // lea rdi, [rbx + TF_SLOT_REG * TF_STRUCT_SIZE]
    call _ttf_bind_font
    mov w14, #1
    adrp x16, g_ttf_active
    str w14, [x16, :lo12:g_ttf_active]

ttf_init.ret_one:
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
ttf_init.fail:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: _ttf_find_glyph_in_font(rdi=font_ptr, esi=codepoint) -> eax=glyph_id
// Supports BOTH cmap format 12 (full Unicode U+0000..U+10FFFF, O(log N) binary
// search) AND cmap format 4 (BMP U+0000..U+FFFF). Returns 0 if missing.
// ============================================================================
_ttf_find_glyph_in_font:
// Try cmap format 12 first if available (covers full Unicode including BMP!)
    ldr x4, [x0, #64]    // mov r8, [rdi + TF_CMAP12_PTR]
    cbz x4, _ttf_find_glyph_in_font.try_fmt4
    ldr w5, [x0, #32]    // mov r9d, [rdi + TF_CMAP12_GROUPS]
    cbz w5, _ttf_find_glyph_in_font.try_fmt4

// Binary search groups[0..r9d-1] at r8 + 16 (each group = 12 bytes)
    add x10, x4, #16
    mov w3, #0    // lo = 0
    sub w2, w5, #1    // hi = numGroups - 1
_ttf_find_glyph_in_font.f12_bs:
    cmp w3, w2
    b.gt _ttf_find_glyph_in_font.f12_miss
    mov w8, w3
    add w8, w8, w2
    lsr w8, w8, #1    // mid
    mov x13, #12
    mul x9, x8, x13
    ldr w4, [x10, x9]
    rev w4, w4    // startCharCode
    cmp w1, w4
    b.lo _ttf_find_glyph_in_font.f12_go_left
    add x16, x10, x9
    ldr w5, [x16, #4]
    rev w5, w5    // endCharCode
    cmp w1, w5
    b.hi _ttf_find_glyph_in_font.f12_go_right
// Found group! glyph = startGlyphID + (cp - startCharCode)
    add x16, x10, x9
    ldr w8, [x16, #8]
    rev w8, w8    // startGlyphID
    sub w1, w1, w4
    add w8, w8, w1
    ldr w15, [x0, #12]    // cmp eax, [rdi + TF_NUM_GLYPHS]
    cmp w8, w15
    b.hs _ttf_find_glyph_in_font.notdef
    return
_ttf_find_glyph_in_font.f12_go_left:
    sub w2, w8, #1
    b _ttf_find_glyph_in_font.f12_bs
_ttf_find_glyph_in_font.f12_go_right:
    add w3, w8, #1
    b _ttf_find_glyph_in_font.f12_bs
_ttf_find_glyph_in_font.f12_miss:
// Fall through to format 4 in case cmap12 was sparse

_ttf_find_glyph_in_font.try_fmt4:
    mov w13, #65535
    cmp w1, w13
    b.hi _ttf_find_glyph_in_font.notdef
    ldr x4, [x0, #56]    // mov r8, [rdi + TF_CMAP4_PTR]
    cbz x4, _ttf_find_glyph_in_font.notdef
    ldr w5, [x0, #28]    // mov r9d, [rdi + TF_CMAP4_SEGS]
    mov w9, w5
    lsl w9, w9, #1    // segCountX2

    add x10, x4, #14    // endCode[]
    mov w3, #0    // i = 0
_ttf_find_glyph_in_font.seg_loop:
    cmp w3, w5
    b.hs _ttf_find_glyph_in_font.notdef
    ldrh w8, [x10, x3, lsl #1]
    rev16 w14, w8    // endCode[i]
    bfi x8, x14, #0, #16
    cmp w1, w8
    b.ls _ttf_find_glyph_in_font.found_seg
    add w3, w3, #1
    b _ttf_find_glyph_in_font.seg_loop

_ttf_find_glyph_in_font.found_seg:
    add x2, x10, x9
    add x2, x2, #2
    ldrh w8, [x2, x3, lsl #1]
    rev16 w14, w8    // startCode[i]
    bfi x8, x14, #0, #16
    cmp w1, w8
    b.lo _ttf_find_glyph_in_font.notdef
    mov w5, w8    // save startCode[i]

    add x2, x2, x9
    ldrh w4, [x2, x3, lsl #1]
    rev16 w14, w4    // idDelta[i]
    bfi x4, x14, #0, #16

    add x2, x2, x9
    add x10, x2, x3, lsl #1    // &idRangeOffset[i]
    ldrh w8, [x10]
    rev16 w14, w8    // ro
    bfi x8, x14, #0, #16
    cbnz w8, _ttf_find_glyph_in_font.indirect

    add w8, w1, w4
    and w8, w8, #0xffff
    ldr w15, [x0, #12]    // cmp eax, [rdi + TF_NUM_GLYPHS]
    cmp w8, w15
    b.hs _ttf_find_glyph_in_font.notdef
    return

_ttf_find_glyph_in_font.indirect:
    mov w2, w1
    sub w2, w2, w5
    add x10, x10, x8
    add x8, x10, x2, lsl #1
// Bounds-check indirect glyphIdArray read against SFNT buffer
    ldr x3, [x0, #40]    // mov rcx, [rdi + TF_DATA]
    cmp x8, x3
    b.lo _ttf_find_glyph_in_font.notdef
    ldr x15, [x0, #48]    // add rcx, [rdi + TF_SIZE_BYTES]
    add x3, x3, x15
    add x2, x8, #2
    cmp x2, x3
    b.hi _ttf_find_glyph_in_font.notdef
    ldrh w8, [x8]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    cbz w8, _ttf_find_glyph_in_font.notdef
    add w8, w8, w4
    and w8, w8, #0xffff
    ldr w15, [x0, #12]    // cmp eax, [rdi + TF_NUM_GLYPHS]
    cmp w8, w15
    b.hs _ttf_find_glyph_in_font.notdef
    return

_ttf_find_glyph_in_font.notdef:
    mov w8, #0
    return

// ============================================================================
// Internal: _ttf_glyph_advance_px(edi=glyph_id, esi=px_size) -> eax=adv_px
// ============================================================================
_ttf_glyph_advance_px:
    adrp x16, g_ttf_hmtx_ptr
    ldr x4, [x16, :lo12:g_ttf_hmtx_ptr]
    cbz x4, _ttf_glyph_advance_px.zero
    adrp x16, g_ttf_num_hmetrics
    ldr w3, [x16, :lo12:g_ttf_num_hmetrics]
    cbz w3, _ttf_glyph_advance_px.zero
    cmp w0, w3
    b.lo _ttf_glyph_advance_px.idx_ok
    sub w0, w3, #1
_ttf_glyph_advance_px.idx_ok:
    mov w8, w0
    lsl x8, x8, #2
    add x8, x8, #2
    adrp x16, g_ttf_hmtx_len
    ldr x15, [x16, :lo12:g_ttf_hmtx_len]
    cmp x8, x15
    b.hi _ttf_glyph_advance_px.zero
    add x16, x4, x0, lsl #2
    ldrh w8, [x16]
    rev16 w14, w8    // advanceWidth (font units)
    bfi x8, x14, #0, #16
    cbz w8, _ttf_glyph_advance_px.zero
    mul w8, w1, w8
    adrp x16, g_ttf_units_per_em
    ldr w3, [x16, :lo12:g_ttf_units_per_em]
    cbz w3, _ttf_glyph_advance_px.zero
    mov w2, w3
    lsr w2, w2, #1
    add w8, w8, w2    // + unitsPerEm / 2 (round)
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cbnz w8, _ttf_glyph_advance_px.done
    mov w8, #1
_ttf_glyph_advance_px.done:
    return
_ttf_glyph_advance_px.zero:
    mov w8, #0
    return

// ============================================================================
// Internal: _ttf_clamp_px(edi=px_size) -> eax (clamped to 10..72)
// ============================================================================
_ttf_clamp_px:
    mov w8, w0
    cmp w8, #10
    b.ge _ttf_clamp_px.hi
    mov w8, #10
_ttf_clamp_px.hi:
    cmp w8, #72
    b.le _ttf_clamp_px.ok
    mov w8, #72
_ttf_clamp_px.ok:
    return

// ============================================================================
// Internal: _ttf_emit_edge(xmm0=x0, xmm1=y0, xmm2=x1, xmm3=y1)
// Appends a non-horizontal edge (normalized so y0 < y1) to SCR_EDGES and
// updates g_ttf_min/max_x/y bounding box.
// ============================================================================
_ttf_emit_edge:
// Update bounding box for both endpoints regardless of horizontal
    adrp x16, g_ttf_bbox_valid
    ldr w14, [x16, :lo12:g_ttf_bbox_valid]
    cbnz w14, _ttf_emit_edge.bb_upd
    adrp x16, g_ttf_min_x
    str d0, [x16, :lo12:g_ttf_min_x]
    adrp x16, g_ttf_max_x
    str d0, [x16, :lo12:g_ttf_max_x]
    adrp x16, g_ttf_min_y
    str d1, [x16, :lo12:g_ttf_min_y]
    adrp x16, g_ttf_max_y
    str d1, [x16, :lo12:g_ttf_max_y]
    mov w14, #1
    adrp x16, g_ttf_bbox_valid
    str w14, [x16, :lo12:g_ttf_bbox_valid]
_ttf_emit_edge.bb_upd:
    adrp x16, g_ttf_min_x
    ldr d4, [x16, :lo12:g_ttf_min_x]
    fcmgt d17, d0, d4
    bsl v17.8b, v4.8b, v0.8b
    fmov d4, d17
    fcmgt d17, d2, d4
    bsl v17.8b, v4.8b, v2.8b
    fmov d4, d17
    adrp x16, g_ttf_min_x
    str d4, [x16, :lo12:g_ttf_min_x]
    adrp x16, g_ttf_max_x
    ldr d4, [x16, :lo12:g_ttf_max_x]
    fcmgt d17, d4, d0
    bsl v17.8b, v4.8b, v0.8b
    fmov d4, d17
    fcmgt d17, d4, d2
    bsl v17.8b, v4.8b, v2.8b
    fmov d4, d17
    adrp x16, g_ttf_max_x
    str d4, [x16, :lo12:g_ttf_max_x]
    adrp x16, g_ttf_min_y
    ldr d4, [x16, :lo12:g_ttf_min_y]
    fcmgt d17, d1, d4
    bsl v17.8b, v4.8b, v1.8b
    fmov d4, d17
    fcmgt d17, d3, d4
    bsl v17.8b, v4.8b, v3.8b
    fmov d4, d17
    adrp x16, g_ttf_min_y
    str d4, [x16, :lo12:g_ttf_min_y]
    adrp x16, g_ttf_max_y
    ldr d4, [x16, :lo12:g_ttf_max_y]
    fcmgt d17, d4, d1
    bsl v17.8b, v4.8b, v1.8b
    fmov d4, d17
    fcmgt d17, d4, d3
    bsl v17.8b, v4.8b, v3.8b
    fmov d4, d17
    adrp x16, g_ttf_max_y
    str d4, [x16, :lo12:g_ttf_max_y]

// Skip near-horizontal segments (|y1 - y0| < eps)
    mov v4.d[0], v3.d[0]
    fsub d4, d4, d1
// Check y0 == y1
    fcmp d1, d3
    b.eq _ttf_emit_edge.done
    b.vs _ttf_emit_edge.done

    adrp x16, g_ttf_edge_cnt
    ldr w8, [x16, :lo12:g_ttf_edge_cnt]
    cmp w8, #4096    // cmp eax, TTF_MAX_EDGES
    b.hs _ttf_emit_edge.done

// Normalize so y0 < y1, dir = +1 if original y1 > y0 else -1
    mov w14, #1
    bfi x3, x14, #0, #8
    fcmp d3, d1
    b.gt _ttf_emit_edge.store
    mov w14, #255
    bfi x3, x14, #0, #8
// Swap (xmm0, xmm1) <-> (xmm2, xmm3)
    mov v4.16b, v0.16b
    mov v0.16b, v2.16b
    mov v2.16b, v4.16b
    mov v4.16b, v1.16b
    mov v1.16b, v3.16b
    mov v3.16b, v4.16b

_ttf_emit_edge.store:
    adrp x16, g_ttf_scratch_ptr
    ldr x4, [x16, :lo12:g_ttf_scratch_ptr]
    sxtw x2, w8
    add x16, x4, x2    // mov [r8 + SCR_EDGE_DIR + rdx], cl
    add x16, x16, #245760
    strb w3, [x16, #0]
    lsl x2, x2, #5    // * 32
    add x5, x4, x2    // lea r9, [r8 + SCR_EDGES + rdx]
    add x5, x5, #114688
    str d0, [x5]
    str d1, [x5, #8]
    str d2, [x5, #16]
    str d3, [x5, #24]
    add w8, w8, #1
    adrp x16, g_ttf_edge_cnt
    str w8, [x16, :lo12:g_ttf_edge_cnt]
_ttf_emit_edge.done:
    return

// ============================================================================
// Internal: _ttf_flatten_quad(xmm0=x0, xmm1=y0, xmm2=cx, xmm3=cy, xmm4=x2, xmm5=y2)
// Flattens quadratic Bezier into TTF_BEZIER_STEPS (8) line segments.
// ============================================================================
_ttf_flatten_quad:
    sub x28, x28, #88    // save 6 doubles + prev_x, prev_y + step (aligned)
    str d0, [x28]    // x0
    str d1, [x28, #8]    // y0
    str d2, [x28, #16]    // cx
    str d3, [x28, #24]    // cy
    str d4, [x28, #32]    // x2
    str d5, [x28, #40]    // y2
    str d0, [x28, #48]    // prev_x = x0
    str d1, [x28, #56]    // prev_y = y0
    mov w14, #1    // step = 1..TTF_BEZIER_STEPS
    str w14, [x28, #64]

_ttf_flatten_quad.qloop:
    ldr w8, [x28, #64]
    cmp w8, #8    // cmp eax, TTF_BEZIER_STEPS
    b.gt _ttf_flatten_quad.done

// t = step / 8.0, u = 1.0 - t
    scvtf d6, w8
    adrp x16, ttf_dbl_inv8    // t
    add x16, x16, :lo12:ttf_dbl_inv8
    ldr d16, [x16]
    fmul d6, d6, d16
    adrp x16, ttf_dbl_one
    add x16, x16, :lo12:ttf_dbl_one
    ldr d7, [x16]
    fsub d7, d7, d6    // u = 1 - t

// B(t) = u*u*P0 + 2*u*t*C + t*t*P2
    mov v8.d[0], v7.d[0]
    fmul d8, d8, d7    // u^2
    mov v9.d[0], v7.d[0]
    fmul d9, d9, d6
    fadd d9, d9, d9    // 2*u*t
    mov v10.d[0], v6.d[0]
    fmul d10, d10, d6    // t^2

// nx = u^2*x0 + 2ut*cx + t^2*x2
    ldr d2, [x28]
    fmul d2, d2, d8
    ldr d0, [x28, #16]
    fmul d0, d0, d9
    fadd d2, d2, d0
    ldr d0, [x28, #32]
    fmul d0, d0, d10
    fadd d2, d2, d0    // nx

// ny = u^2*y0 + 2ut*cy + t^2*y2
    ldr d3, [x28, #8]
    fmul d3, d3, d8
    ldr d1, [x28, #24]
    fmul d1, d1, d9
    fadd d3, d3, d1
    ldr d1, [x28, #40]
    fmul d1, d1, d10
    fadd d3, d3, d1    // ny

    str d2, [x28, #72]    // save nx
    str d3, [x28, #80]    // save ny

    ldr d0, [x28, #48]    // prev_x
    ldr d1, [x28, #56]    // prev_y
    call _ttf_emit_edge

    ldr d2, [x28, #72]
    ldr d3, [x28, #80]
    str d2, [x28, #48]
    str d3, [x28, #56]

    ldr w14, [x28, #64]
    add w14, w14, #1
    str w14, [x28, #64]
    b _ttf_flatten_quad.qloop

_ttf_flatten_quad.done:
    add x28, x28, #88
    return

// ============================================================================
// Internal: _ttf_collect_glyph(edi=glyph_id, rsi=xform_ptr, edx=depth)
// Extracts simple or compound glyph contours, transforms points via xform_ptr,
// flattens quadratic Beziers, and appends edges to SCR_EDGES.
// ============================================================================
_ttf_collect_glyph:
    cmp w2, #4
    b.ge _ttf_collect_glyph.ret_now
    adrp x16, g_ttf_num_glyphs
    ldr w15, [x16, :lo12:g_ttf_num_glyphs]
    cmp w0, w15
    b.hs _ttf_collect_glyph.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #152    // 6 pushes + ret + 152 = 208 (16-byte aligned!)

// Locals:
// [rbp - 48]  = xform_ptr
// [rbp - 52]  = depth
// [rbp - 56]  = num_contours
// [rbp - 60]  = num_points
// [rbp - 64]  = contour_idx
// [rbp - 68]  = c_start
// [rbp - 72]  = c_end
// [rbp - 76]  = has_off
// [rbp - 88]  = start_x (double)
// [rbp - 96]  = start_y (double)
// [rbp - 104] = cur_x (double)
// [rbp - 112] = cur_y (double)
// [rbp - 120] = ctrl_x (double)
// [rbp - 128] = ctrl_y (double)
// [rbp - 176] = child_xform (48 bytes: rbp-176 .. rbp-129)
    str x1, [x20, #-48]
    str w2, [x20, #-52]

// Lookup glyph offset in loca
    adrp x16, g_ttf_loca_ptr
    ldr x4, [x16, :lo12:g_ttf_loca_ptr]
    adrp x16, g_ttf_loca_fmt
    ldr w14, [x16, :lo12:g_ttf_loca_fmt]
    cbnz w14, _ttf_collect_glyph.loca32
// 16-bit loca: offset = u16_be * 2
    add w8, w0, #1
    lsl w8, w8, #1
    adrp x16, g_ttf_loca_len
    ldr x15, [x16, :lo12:g_ttf_loca_len]
    cmp x8, x15
    b.hs _ttf_collect_glyph.done
    ldrh w5, [x4, x0, lsl #1]
    rev16 w14, w5
    bfi x5, x14, #0, #16
    lsl w5, w5, #1
    add x16, x4, x0, lsl #1
    ldrh w9, [x16, #2]
    rev16 w14, w9
    bfi x9, x14, #0, #16
    lsl w9, w9, #1
    b _ttf_collect_glyph.loca_ok
_ttf_collect_glyph.loca32:
    add w8, w0, #1
    lsl w8, w8, #2
    adrp x16, g_ttf_loca_len
    ldr x15, [x16, :lo12:g_ttf_loca_len]
    cmp x8, x15
    b.hs _ttf_collect_glyph.done
    ldr w5, [x4, x0, lsl #2]
    rev w5, w5
    add x16, x4, x0, lsl #2
    ldr w9, [x16, #4]
    rev w9, w9

_ttf_collect_glyph.loca_ok:
    cmp w5, w9
    b.hs _ttf_collect_glyph.done    // empty glyph (space etc.)
    adrp x16, g_ttf_glyf_len
    ldr x8, [x16, :lo12:g_ttf_glyf_len]
    cmp x9, x8
    b.hi _ttf_collect_glyph.done
    mov w10, w9
    sub w10, w10, w5    // glyph_byte_len
    cmp w10, #10
    b.lo _ttf_collect_glyph.done

    adrp x16, g_ttf_glyf_ptr
    ldr x21, [x16, :lo12:g_ttf_glyf_ptr]
    add x21, x21, x5    // glyph_ptr
    add x22, x21, x10    // glyph_end

    ldrh w8, [x21]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8    // numberOfContours
    cmp w8, #0
    b.eq _ttf_collect_glyph.done
    b.mi _ttf_collect_glyph.compound_glyph

// ========================================================================
// Simple Glyph (numberOfContours > 0)
// ========================================================================
    cmp w8, #512    // cmp eax, TTF_MAX_CONTOURS
    b.gt _ttf_collect_glyph.done
    str w8, [x20, #-56]    // num_contours
    adrp x16, g_ttf_scratch_ptr
    ldr x19, [x16, :lo12:g_ttf_scratch_ptr]

// Read endPtsOfContours[0..num_contours-1]
    add x23, x21, #10    // cursor
    mov w3, w8
    lsl w3, w3, #1
    add x2, x23, x3
    add x2, x2, #2
    cmp x2, x22
    b.hi _ttf_collect_glyph.done

    mov w3, #0
    mov w24, #0    // last_end
_ttf_collect_glyph.read_endpts:
    ldr w15, [x20, #-56]
    cmp w3, w15
    b.hs _ttf_collect_glyph.endpts_done
    ldrh w2, [x23]
    rev16 w14, w2
    bfi x2, x14, #0, #16
    cmp w2, #4096    // cmp edx, TTF_MAX_POINTS
    b.hs _ttf_collect_glyph.done
    cbz w3, _ttf_collect_glyph.ep_ok
    cmp w2, w24
    b.lo _ttf_collect_glyph.done    // reject non-monotonic endPtsOfContours
_ttf_collect_glyph.ep_ok:
    strh w2, [x19, x3, lsl #1]    // mov [rbx + SCR_ENDPTS + rcx * 2], dx
    mov w24, w2
    add x23, x23, #2
    add w3, w3, #1
    b _ttf_collect_glyph.read_endpts
_ttf_collect_glyph.endpts_done:
    add w24, w24, #1    // num_points = last_end + 1
    cmp w24, #4096    // cmp r15d, TTF_MAX_POINTS
    b.gt _ttf_collect_glyph.done
    str w24, [x20, #-60]    // num_points

// Skip instructions: instructionLength (u16 BE)
    ldrh w8, [x23]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    add x23, x23, #2
    add x23, x23, x8
    cmp x23, x22
    b.hi _ttf_collect_glyph.done

// Read flags[num_points] with REPEAT bit (0x08)
    mov w3, #0    // pt_idx
_ttf_collect_glyph.read_flags:
    cmp w3, w24
    b.hs _ttf_collect_glyph.flags_done
    cmp x23, x22
    b.hs _ttf_collect_glyph.done
    ldrb w8, [x23]
    add x23, x23, #1
    add x16, x19, x3    // mov [rbx + SCR_FLAGS + rcx], al
    strb w8, [x16, #2048]
    add w3, w3, #1
    tst w8, #0x8
    b.eq _ttf_collect_glyph.read_flags
    cmp x23, x22
    b.hs _ttf_collect_glyph.done
    ldrb w2, [x23]    // repeat count
    add x23, x23, #1
_ttf_collect_glyph.rep_flag:
    cbz w2, _ttf_collect_glyph.read_flags
    cmp w3, w24
    b.hs _ttf_collect_glyph.flags_done
    add x16, x19, x3    // mov [rbx + SCR_FLAGS + rcx], al
    strb w8, [x16, #2048]
    add w3, w3, #1
    sub w2, w2, #1
    b _ttf_collect_glyph.rep_flag
_ttf_collect_glyph.flags_done:

// Read xCoords (delta-encoded -> SCR_RAW_X)
    mov w3, #0
    mov w4, #0    // cur_x = 0
_ttf_collect_glyph.read_x:
    cmp w3, w24
    b.hs _ttf_collect_glyph.x_done
    add x16, x19, x3    // movzx eax, byte [rbx + SCR_FLAGS + rcx]
    ldrb w8, [x16, #2048]
    tst w8, #0x2    // X_SHORT_VECTOR
    b.ne _ttf_collect_glyph.x_short
    tst w8, #0x10    // X_IS_SAME
    b.ne _ttf_collect_glyph.x_store
// Signed 16-bit BE delta
    add x2, x23, #2
    cmp x2, x22
    b.hi _ttf_collect_glyph.done
    ldrh w2, [x23]
    rev16 w14, w2
    bfi x2, x14, #0, #16
    sxth w2, w2
    add w4, w4, w2
    add x23, x23, #2
    b _ttf_collect_glyph.x_store
_ttf_collect_glyph.x_short:
    cmp x23, x22
    b.hs _ttf_collect_glyph.done
    ldrb w2, [x23]
    add x23, x23, #1
    tst w8, #0x10    // positive if set
    b.ne _ttf_collect_glyph.x_pos
    neg w2, w2
_ttf_collect_glyph.x_pos:
    add w4, w4, w2
_ttf_collect_glyph.x_store:
    add x16, x19, x3, lsl #2    // mov [rbx + SCR_RAW_X + rcx * 4], r8d
    add x16, x16, #73728
    str w4, [x16, #0]
    add w3, w3, #1
    b _ttf_collect_glyph.read_x
_ttf_collect_glyph.x_done:

// Read yCoords (delta-encoded -> SCR_RAW_Y)
    mov w3, #0
    mov w4, #0    // cur_y = 0
_ttf_collect_glyph.read_y:
    cmp w3, w24
    b.hs _ttf_collect_glyph.y_done
    add x16, x19, x3    // movzx eax, byte [rbx + SCR_FLAGS + rcx]
    ldrb w8, [x16, #2048]
    tst w8, #0x4    // Y_SHORT_VECTOR
    b.ne _ttf_collect_glyph.y_short
    tst w8, #0x20    // Y_IS_SAME
    b.ne _ttf_collect_glyph.y_store
    add x2, x23, #2
    cmp x2, x22
    b.hi _ttf_collect_glyph.done
    ldrh w2, [x23]
    rev16 w14, w2
    bfi x2, x14, #0, #16
    sxth w2, w2
    add w4, w4, w2
    add x23, x23, #2
    b _ttf_collect_glyph.y_store
_ttf_collect_glyph.y_short:
    cmp x23, x22
    b.hs _ttf_collect_glyph.done
    ldrb w2, [x23]
    add x23, x23, #1
    tst w8, #0x20
    b.ne _ttf_collect_glyph.y_pos
    neg w2, w2
_ttf_collect_glyph.y_pos:
    add w4, w4, w2
_ttf_collect_glyph.y_store:
    add x16, x19, x3, lsl #2    // mov [rbx + SCR_RAW_Y + rcx * 4], r8d
    add x16, x16, #90112
    str w4, [x16, #0]
    add w3, w3, #1
    b _ttf_collect_glyph.read_y
_ttf_collect_glyph.y_done:

// Transform all points (RAW_X, RAW_Y) via xform -> (SCR_PTS_X, SCR_PTS_Y)
    ldr x5, [x20, #-48]    // xform_ptr
    ldr d4, [x5]    // movsd xmm4, [r9 + XF_M00]
    ldr d5, [x5, #8]    // movsd xmm5, [r9 + XF_M01]
    ldr d6, [x5, #16]    // movsd xmm6, [r9 + XF_M10]
    ldr d7, [x5, #24]    // movsd xmm7, [r9 + XF_M11]
    ldr d8, [x5, #32]    // movsd xmm8, [r9 + XF_TX]
    ldr d9, [x5, #40]    // movsd xmm9, [r9 + XF_TY]
    mov w3, #0
_ttf_collect_glyph.xform_pts:
    cmp w3, w24
    b.hs _ttf_collect_glyph.contours_init
    add x16, x19, x3, lsl #2    // cvtsi2sd xmm0, dword [rbx + SCR_RAW_X + rcx * 4]
    add x16, x16, #73728
    ldr w14, [x16, #0]
    scvtf d0, w14
    add x16, x19, x3, lsl #2    // cvtsi2sd xmm1, dword [rbx + SCR_RAW_Y + rcx * 4]
    add x16, x16, #90112
    ldr w14, [x16, #0]
    scvtf d1, w14
    mov v2.d[0], v0.d[0]
    fmul d2, d2, d4
    mov v3.d[0], v1.d[0]
    fmul d3, d3, d5
    fadd d2, d2, d3
    fadd d2, d2, d8
    add x16, x19, x3, lsl #3    // movsd [rbx + SCR_PTS_X + rcx * 8], xmm2
    str d2, [x16, #8192]
    fmul d0, d0, d6
    fmul d1, d1, d7
    fadd d0, d0, d1
    fadd d0, d0, d9
    add x16, x19, x3, lsl #3    // movsd [rbx + SCR_PTS_Y + rcx * 8], xmm0
    add x16, x16, #40960
    str d0, [x16, #0]
    add w3, w3, #1
    b _ttf_collect_glyph.xform_pts

// Walk each contour & flatten quadratic Beziers into edges
_ttf_collect_glyph.contours_init:
    str wzr, [x20, #-64]    // contour_idx = 0
    str wzr, [x20, #-68]    // c_start = 0

_ttf_collect_glyph.contour_loop:
    ldr w8, [x20, #-64]
    ldr w15, [x20, #-56]
    cmp w8, w15
    b.hs _ttf_collect_glyph.done
    ldrh w21, [x19, x8, lsl #1]    // movzx r12d, word [rbx + SCR_ENDPTS + rax * 2]  ; c_end
    ldr w22, [x20, #-68]    // c_start
    str w21, [x20, #-72]
    cmp w21, w22
    b.le _ttf_collect_glyph.next_contour    // degenerate 1-point contour

// Determine starting on-curve point (start_x, start_y) and iteration [r14d .. r15d]
    add x16, x19, x22    // movzx eax, byte [rbx + SCR_FLAGS + r13]
    ldrb w8, [x16, #2048]
    tst w8, #0x1
    b.ne _ttf_collect_glyph.c_first_on

    add x16, x19, x21    // movzx eax, byte [rbx + SCR_FLAGS + r12]
    ldrb w8, [x16, #2048]
    tst w8, #0x1
    b.ne _ttf_collect_glyph.c_last_on

// Both first and last off-curve: start = midpoint(last, first), iterate r13..r12
    add x16, x19, x21, lsl #3    // movsd xmm0, [rbx + SCR_PTS_X + r12 * 8]
    ldr d0, [x16, #8192]
    add x16, x19, x22, lsl #3    // addsd xmm0, [rbx + SCR_PTS_X + r13 * 8]
    ldr d16, [x16, #8192]
    fadd d0, d0, d16
    adrp x16, ttf_dbl_half
    add x16, x16, :lo12:ttf_dbl_half
    ldr d16, [x16]
    fmul d0, d0, d16
    add x16, x19, x21, lsl #3    // movsd xmm1, [rbx + SCR_PTS_Y + r12 * 8]
    add x16, x16, #40960
    ldr d1, [x16, #0]
    add x16, x19, x22, lsl #3    // addsd xmm1, [rbx + SCR_PTS_Y + r13 * 8]
    add x16, x16, #40960
    ldr d16, [x16, #0]
    fadd d1, d1, d16
    adrp x16, ttf_dbl_half
    add x16, x16, :lo12:ttf_dbl_half
    ldr d16, [x16]
    fmul d1, d1, d16
    mov w23, w22    // iter_i = c_start
    mov w24, w21    // iter_end = c_end (inclusive)
    b _ttf_collect_glyph.c_have_start

_ttf_collect_glyph.c_first_on:
    add x16, x19, x22, lsl #3    // movsd xmm0, [rbx + SCR_PTS_X + r13 * 8]
    ldr d0, [x16, #8192]
    add x16, x19, x22, lsl #3    // movsd xmm1, [rbx + SCR_PTS_Y + r13 * 8]
    add x16, x16, #40960
    ldr d1, [x16, #0]
    add w23, w22, #1    // iter_i = c_start + 1
    mov w24, w21    // iter_end = c_end
    b _ttf_collect_glyph.c_have_start

_ttf_collect_glyph.c_last_on:
    add x16, x19, x21, lsl #3    // movsd xmm0, [rbx + SCR_PTS_X + r12 * 8]
    ldr d0, [x16, #8192]
    add x16, x19, x21, lsl #3    // movsd xmm1, [rbx + SCR_PTS_Y + r12 * 8]
    add x16, x16, #40960
    ldr d1, [x16, #0]
    mov w23, w22    // iter_i = c_start
    sub w24, w21, #1    // iter_end = c_end - 1

_ttf_collect_glyph.c_have_start:
    str d0, [x20, #-88]    // start_x
    str d1, [x20, #-96]    // start_y
    str d0, [x20, #-104]    // cur_x
    str d1, [x20, #-112]    // cur_y
    str wzr, [x20, #-76]    // has_off = 0

_ttf_collect_glyph.pt_loop:
    cmp w23, w24
    b.gt _ttf_collect_glyph.close_contour
    add x16, x19, x23, lsl #3    // movsd xmm4, [rbx + SCR_PTS_X + r14 * 8]
    ldr d4, [x16, #8192]
    add x16, x19, x23, lsl #3    // movsd xmm5, [rbx + SCR_PTS_Y + r14 * 8]
    add x16, x16, #40960
    ldr d5, [x16, #0]
    add x16, x19, x23    // movzx eax, byte [rbx + SCR_FLAGS + r14]
    ldrb w8, [x16, #2048]
    tst w8, #0x1
    b.eq _ttf_collect_glyph.pt_off

// On-curve point (xmm4, xmm5)
    ldr w14, [x20, #-76]
    cbz w14, _ttf_collect_glyph.pt_on_line
// Flatten quad (cur, ctrl, pt)
    ldr d0, [x20, #-104]
    ldr d1, [x20, #-112]
    ldr d2, [x20, #-120]
    ldr d3, [x20, #-128]
    str d4, [x20, #-104]
    str d5, [x20, #-112]
    str wzr, [x20, #-76]
    call _ttf_flatten_quad
    b _ttf_collect_glyph.pt_next

_ttf_collect_glyph.pt_on_line:
    ldr d0, [x20, #-104]
    ldr d1, [x20, #-112]
    mov v2.16b, v4.16b
    mov v3.16b, v5.16b
    str d4, [x20, #-104]
    str d5, [x20, #-112]
    call _ttf_emit_edge
    b _ttf_collect_glyph.pt_next

_ttf_collect_glyph.pt_off:
// Off-curve point (xmm4, xmm5)
    ldr w14, [x20, #-76]
    cbz w14, _ttf_collect_glyph.pt_off_store
// Consecutive off-curve: implicit midpoint = (ctrl + pt) * 0.5
    ldr d2, [x20, #-120]
    ldr d3, [x20, #-128]
    mov v6.d[0], v2.d[0]
    fadd d6, d6, d4
    adrp x16, ttf_dbl_half    // mid_x
    add x16, x16, :lo12:ttf_dbl_half
    ldr d16, [x16]
    fmul d6, d6, d16
    mov v7.d[0], v3.d[0]
    fadd d7, d7, d5
    adrp x16, ttf_dbl_half    // mid_y
    add x16, x16, :lo12:ttf_dbl_half
    ldr d16, [x16]
    fmul d7, d7, d16
// Update ctrl = pt, emit quad (cur, old_ctrl, mid), cur = mid
    str d4, [x20, #-120]
    str d5, [x20, #-128]
    ldr d0, [x20, #-104]
    ldr d1, [x20, #-112]
    str d6, [x20, #-104]
    str d7, [x20, #-112]
    mov v4.16b, v6.16b
    mov v5.16b, v7.16b
    call _ttf_flatten_quad
    b _ttf_collect_glyph.pt_next

_ttf_collect_glyph.pt_off_store:
    str d4, [x20, #-120]
    str d5, [x20, #-128]
    mov w14, #1
    str w14, [x20, #-76]

_ttf_collect_glyph.pt_next:
    add w23, w23, #1
    b _ttf_collect_glyph.pt_loop

_ttf_collect_glyph.close_contour:
    ldr d4, [x20, #-88]    // start_x
    ldr d5, [x20, #-96]    // start_y
    ldr w14, [x20, #-76]
    cbz w14, _ttf_collect_glyph.close_line
    ldr d0, [x20, #-104]
    ldr d1, [x20, #-112]
    ldr d2, [x20, #-120]
    ldr d3, [x20, #-128]
    call _ttf_flatten_quad
    b _ttf_collect_glyph.next_contour
_ttf_collect_glyph.close_line:
    ldr d0, [x20, #-104]
    ldr d1, [x20, #-112]
    mov v2.16b, v4.16b
    mov v3.16b, v5.16b
    call _ttf_emit_edge

_ttf_collect_glyph.next_contour:
    ldr w8, [x20, #-72]
    add w8, w8, #1
    str w8, [x20, #-68]    // c_start = c_end + 1
    ldr w14, [x20, #-64]
    add w14, w14, #1
    str w14, [x20, #-64]
    b _ttf_collect_glyph.contour_loop

// ========================================================================
// Compound Glyph (numberOfContours < 0)
// ========================================================================
_ttf_collect_glyph.compound_glyph:
    add x23, x21, #10    // cursor
_ttf_collect_glyph.comp_loop:
    add x8, x23, #4
    cmp x8, x22
    b.hi _ttf_collect_glyph.done
    ldrh w24, [x23]
    rev16 w14, w24    // comp flags
    bfi x24, x14, #0, #16
    ldrh w19, [x23, #2]
    rev16 w14, w19    // subGlyphId
    bfi x19, x14, #0, #16
    add x23, x23, #4

// Parse args (arg1, arg2)
    mov w8, #0    // dx = 0
    mov w3, #0    // dy = 0
    tst w24, #0x1    // ARG_1_AND_2_ARE_WORDS
    b.ne _ttf_collect_glyph.comp_words
    add x2, x23, #2
    cmp x2, x22
    b.hi _ttf_collect_glyph.done
    ldrsb w8, [x23]
    ldrsb w3, [x23, #1]
    add x23, x23, #2
    b _ttf_collect_glyph.comp_args_done
_ttf_collect_glyph.comp_words:
    add x2, x23, #4
    cmp x2, x22
    b.hi _ttf_collect_glyph.done
    ldrh w8, [x23]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    ldrh w3, [x23, #2]
    rev16 w14, w3
    bfi x3, x14, #0, #16
    sxth w3, w3
    add x23, x23, #4
_ttf_collect_glyph.comp_args_done:
// Only use dx/dy if ARGS_ARE_XY_VALUES (0x0002) is set
    tst w24, #0x2
    b.ne _ttf_collect_glyph.comp_xy_ok
    mov w8, #0
    mov w3, #0
_ttf_collect_glyph.comp_xy_ok:
    scvtf d4, w8    // cdx
    scvtf d5, w3    // cdy

// Default 2x2 identity: c00=1, c01=0, c10=0, c11=1
    adrp x16, ttf_dbl_one
    add x16, x16, :lo12:ttf_dbl_one
    ldr d0, [x16]
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, ttf_dbl_one
    add x16, x16, :lo12:ttf_dbl_one
    ldr d3, [x16]

    tst w24, #0x8    // WE_HAVE_A_SCALE
    b.ne _ttf_collect_glyph.comp_s1
    tst w24, #0x40    // WE_HAVE_AN_X_AND_Y_SCALE
    b.ne _ttf_collect_glyph.comp_s2
    tst w24, #0x80    // WE_HAVE_A_TWO_BY_TWO
    b.ne _ttf_collect_glyph.comp_s4
    b _ttf_collect_glyph.comp_compose

_ttf_collect_glyph.comp_s1:
    add x2, x23, #2
    cmp x2, x22
    b.hi _ttf_collect_glyph.done
    ldrh w8, [x23]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    add x23, x23, #2
    scvtf d0, w8
    adrp x16, ttf_dbl_inv16384
    add x16, x16, :lo12:ttf_dbl_inv16384
    ldr d16, [x16]
    fmul d0, d0, d16
    mov v3.16b, v0.16b
    b _ttf_collect_glyph.comp_compose

_ttf_collect_glyph.comp_s2:
    add x2, x23, #4
    cmp x2, x22
    b.hi _ttf_collect_glyph.done
    ldrh w8, [x23]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    scvtf d0, w8
    adrp x16, ttf_dbl_inv16384
    add x16, x16, :lo12:ttf_dbl_inv16384
    ldr d16, [x16]
    fmul d0, d0, d16
    ldrh w8, [x23, #2]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    scvtf d3, w8
    adrp x16, ttf_dbl_inv16384
    add x16, x16, :lo12:ttf_dbl_inv16384
    ldr d16, [x16]
    fmul d3, d3, d16
    add x23, x23, #4
    b _ttf_collect_glyph.comp_compose

_ttf_collect_glyph.comp_s4:
    add x2, x23, #8
    cmp x2, x22
    b.hi _ttf_collect_glyph.done
    ldrh w8, [x23]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    scvtf d0, w8
    adrp x16, ttf_dbl_inv16384
    add x16, x16, :lo12:ttf_dbl_inv16384
    ldr d16, [x16]
    fmul d0, d0, d16
    ldrh w8, [x23, #2]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    scvtf d2, w8
    adrp x16, ttf_dbl_inv16384
    add x16, x16, :lo12:ttf_dbl_inv16384
    ldr d16, [x16]
    fmul d2, d2, d16
    ldrh w8, [x23, #4]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    scvtf d1, w8
    adrp x16, ttf_dbl_inv16384
    add x16, x16, :lo12:ttf_dbl_inv16384
    ldr d16, [x16]
    fmul d1, d1, d16
    ldrh w8, [x23, #6]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    scvtf d3, w8
    adrp x16, ttf_dbl_inv16384
    add x16, x16, :lo12:ttf_dbl_inv16384
    ldr d16, [x16]
    fmul d3, d3, d16
    add x23, x23, #8

_ttf_collect_glyph.comp_compose:
// Compose child_xform = parent_xform * comp_xform into [rbp - 176]
    ldr x5, [x20, #-48]
    sub x4, x20, #176
// n00 = p00*c00 + p01*c10
    ldr d6, [x5]    // movsd xmm6, [r9 + XF_M00]
    fmul d6, d6, d0
    ldr d7, [x5, #8]    // movsd xmm7, [r9 + XF_M01]
    fmul d7, d7, d2
    fadd d6, d6, d7
    str d6, [x4]    // movsd [r8 + XF_M00], xmm6
// n01 = p00*c01 + p01*c11
    ldr d6, [x5]    // movsd xmm6, [r9 + XF_M00]
    fmul d6, d6, d1
    ldr d7, [x5, #8]    // movsd xmm7, [r9 + XF_M01]
    fmul d7, d7, d3
    fadd d6, d6, d7
    str d6, [x4, #8]    // movsd [r8 + XF_M01], xmm6
// n10 = p10*c00 + p11*c10
    ldr d6, [x5, #16]    // movsd xmm6, [r9 + XF_M10]
    fmul d6, d6, d0
    ldr d7, [x5, #24]    // movsd xmm7, [r9 + XF_M11]
    fmul d7, d7, d2
    fadd d6, d6, d7
    str d6, [x4, #16]    // movsd [r8 + XF_M10], xmm6
// n11 = p10*c01 + p11*c11
    ldr d6, [x5, #16]    // movsd xmm6, [r9 + XF_M10]
    fmul d6, d6, d1
    ldr d7, [x5, #24]    // movsd xmm7, [r9 + XF_M11]
    fmul d7, d7, d3
    fadd d6, d6, d7
    str d6, [x4, #24]    // movsd [r8 + XF_M11], xmm6
// ntx = p00*cdx + p01*cdy + ptx
    ldr d6, [x5]    // movsd xmm6, [r9 + XF_M00]
    fmul d6, d6, d4
    ldr d7, [x5, #8]    // movsd xmm7, [r9 + XF_M01]
    fmul d7, d7, d5
    fadd d6, d6, d7
    ldr d16, [x5, #32]    // addsd xmm6, [r9 + XF_TX]
    fadd d6, d6, d16
    str d6, [x4, #32]    // movsd [r8 + XF_TX], xmm6
// nty = p10*cdx + p11*cdy + pty
    ldr d6, [x5, #16]    // movsd xmm6, [r9 + XF_M10]
    fmul d6, d6, d4
    ldr d7, [x5, #24]    // movsd xmm7, [r9 + XF_M11]
    fmul d7, d7, d5
    fadd d6, d6, d7
    ldr d16, [x5, #40]    // addsd xmm6, [r9 + XF_TY]
    fadd d6, d6, d16
    str d6, [x4, #40]    // movsd [r8 + XF_TY], xmm6

// Recurse into subGlyphId
    mov w0, w19
    mov x1, x4
    ldr w2, [x20, #-52]
    add w2, w2, #1
    call _ttf_collect_glyph

    tst w24, #0x20    // MORE_COMPONENTS
    b.ne _ttf_collect_glyph.comp_loop

_ttf_collect_glyph.done:
    add x28, x28, #152
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
_ttf_collect_glyph.ret_now:
    return

// ============================================================================
// Internal: _ttf_rasterize_slot(rdi=slot_ptr, esi=glyph_id, edx=px_size)
// Flattens glyph into edges and scanline-rasterizes with 4x vertical
// supersampling + analytic horizontal AA coverage into slot_ptr->TSLOT_BITMAP.
// ============================================================================
_ttf_rasterize_slot:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #120    // 6 pushes + ret + 120 = 176 (16-byte aligned!)

// Locals:
// [rbp - 48]  = slot_ptr
// [rbp - 52]  = glyph_id
// [rbp - 56]  = px_size
// [rbp - 60]  = w
// [rbp - 64]  = h
// [rbp - 68]  = cur_y
// [rbp - 72]  = sub_s (0..3)
// [rbp - 76]  = isect_cnt
// [rbp - 128] = root_xform (48 bytes: rbp-128 .. rbp-81)
    str x0, [x20, #-48]
    str w1, [x20, #-52]
    str w2, [x20, #-56]

// Defensive guard: never divide by zero if unitsPerEm == 0
    adrp x16, g_ttf_units_per_em
    ldr w14, [x16, :lo12:g_ttf_units_per_em]
    cbz w14, _ttf_rasterize_slot.done

// Compute advance width in pixels & ascent_px for baseline alignment
    mov w0, w1
    mov w1, w2
    call _ttf_glyph_advance_px
    ldr x4, [x20, #-48]
    str w8, [x4, #8]    // mov [r8 + TSLOT_ADV], eax
    adrp x16, g_ttf_ascent
    ldr w8, [x16, :lo12:g_ttf_ascent]
    ldr w14, [x20, #-56]
    mul w8, w14, w8
    asr w2, w8, #31
    adrp x16, g_ttf_units_per_em
    ldr w15, [x16, :lo12:g_ttf_units_per_em]
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str w8, [x4, #28]    // mov [r8 + TSLOT_ASCENT], eax
    str wzr, [x4, #12]    // mov dword [r8 + TSLOT_XOFF], 0
    str wzr, [x4, #16]    // mov dword [r8 + TSLOT_YOFF], 0
    str wzr, [x4, #20]    // mov dword [r8 + TSLOT_W], 0
    str wzr, [x4, #24]    // mov dword [r8 + TSLOT_H], 0

// Setup root transform: m00 = scale, m11 = -scale (TrueType Y-UP -> Screen Y-DOWN)
    ldr w14, [x20, #-56]
    scvtf d0, w14
    adrp x16, g_ttf_units_per_em
    ldr w14, [x16, :lo12:g_ttf_units_per_em]
    scvtf d1, w14
    fdiv d0, d0, d1    // scale = px_size / unitsPerEm
    movi v2.2d, #0
    mov v3.d[0], v2.d[0]
    fsub d3, d3, d0    // -scale

    sub x5, x20, #128
    str d0, [x5]    // movsd [r9 + XF_M00], xmm0
    str d2, [x5, #8]    // movsd [r9 + XF_M01], xmm2
    str d2, [x5, #16]    // movsd [r9 + XF_M10], xmm2
    str d3, [x5, #24]    // movsd [r9 + XF_M11], xmm3
    str d2, [x5, #32]    // movsd [r9 + XF_TX], xmm2
    str d2, [x5, #40]    // movsd [r9 + XF_TY], xmm2

    adrp x16, g_ttf_edge_cnt
    str wzr, [x16, :lo12:g_ttf_edge_cnt]
    adrp x16, g_ttf_bbox_valid
    str wzr, [x16, :lo12:g_ttf_bbox_valid]

    ldr w0, [x20, #-52]
    mov x1, x5
    mov w2, #0
    call _ttf_collect_glyph

    adrp x16, g_ttf_edge_cnt
    ldr w21, [x16, :lo12:g_ttf_edge_cnt]
    cbz w21, _ttf_rasterize_slot.done

// Compute integer bounding box [ix0..ix1) x [iy0..iy1)
    adrp x16, g_ttf_min_x
    ldr d0, [x16, :lo12:g_ttf_min_x]
    call _ttf_floor
    mov w22, w8    // ix0
    adrp x16, g_ttf_max_x
    ldr d0, [x16, :lo12:g_ttf_max_x]
    call _ttf_ceil
    mov w23, w8    // ix1
    adrp x16, g_ttf_min_y
    ldr d0, [x16, :lo12:g_ttf_min_y]
    call _ttf_floor
    mov w24, w8    // iy0
    adrp x16, g_ttf_max_y
    ldr d0, [x16, :lo12:g_ttf_max_y]
    call _ttf_ceil
    mov w19, w8    // iy1

    sub w23, w23, w22    // w = ix1 - ix0
    sub w19, w19, w24    // h = iy1 - iy0
    cmp w23, #0
    b.le _ttf_rasterize_slot.done
    cmp w19, #0
    b.le _ttf_rasterize_slot.done

// Clamp w, h to fit in cache slot (max 88x88)
    cmp w23, #88
    b.le _ttf_rasterize_slot.w_ok
    mov w23, #88
_ttf_rasterize_slot.w_ok:
    cmp w19, #88
    b.le _ttf_rasterize_slot.h_ok
    mov w19, #88
_ttf_rasterize_slot.h_ok:
    str w23, [x20, #-60]    // w
    str w19, [x20, #-64]    // h

    ldr x4, [x20, #-48]
    str w22, [x4, #12]    // mov [r8 + TSLOT_XOFF], r13d
    str w24, [x4, #16]    // mov [r8 + TSLOT_YOFF], r15d
    str w23, [x4, #20]    // mov [r8 + TSLOT_W], r14d
    str w19, [x4, #24]    // mov [r8 + TSLOT_H], ebx

// Shift all edges by (-ix0, -iy0) so bitmap sits in [0..w] x [0..h]
    scvtf d6, w22
    scvtf d7, w24
    adrp x16, g_ttf_scratch_ptr
    ldr x19, [x16, :lo12:g_ttf_scratch_ptr]
    add x5, x19, #114688    // lea r9, [rbx + SCR_EDGES]
    mov w3, #0
_ttf_rasterize_slot.shift_edges:
    cmp w3, w21
    b.hs _ttf_rasterize_slot.scan_init
    ldr d0, [x5]
    fsub d0, d0, d6
    str d0, [x5]
    ldr d0, [x5, #8]
    fsub d0, d0, d7
    str d0, [x5, #8]
    ldr d0, [x5, #16]
    fsub d0, d0, d6
    str d0, [x5, #16]
    ldr d0, [x5, #24]
    fsub d0, d0, d7
    str d0, [x5, #24]
    add x5, x5, #32
    add w3, w3, #1
    b _ttf_rasterize_slot.shift_edges

// ========================================================================
// Scanline Rasterization (4x Vertical Supersampling + Analytic Horizontal AA)
// ========================================================================
_ttf_rasterize_slot.scan_init:
    str wzr, [x20, #-68]    // cur_y = 0

_ttf_rasterize_slot.row_loop:
    ldr w8, [x20, #-68]
    ldr w15, [x20, #-64]    // cur_y < h
    cmp w8, w15
    b.ge _ttf_rasterize_slot.done

// Clear coverage row SCR_COV[0..w-1]
    movi v0.2d, #0
    ldr w3, [x20, #-60]
    add x5, x19, #258048    // lea r9, [rbx + SCR_COV]
_ttf_rasterize_slot.clr_cov:
    str d0, [x5]
    add x5, x5, #8
    subs w3, w3, #1
    b.ne _ttf_rasterize_slot.clr_cov

// 4 vertical subsamples s = 0..3
    str wzr, [x20, #-72]
_ttf_rasterize_slot.sub_loop:
    ldr w8, [x20, #-72]
    cmp w8, #4
    b.ge _ttf_rasterize_slot.emit_row

// sy = cur_y + ttf_sub_offsets[s]
    ldr w14, [x20, #-68]
    scvtf d8, w14
    adrp x2, ttf_sub_offsets
    add x2, x2, :lo12:ttf_sub_offsets
    ldr d16, [x2, x8, lsl #3]    // sy
    fadd d8, d8, d16

// Collect all active edge intersections with y0 <= sy < y1
    mov w22, #0    // isect_cnt = 0
    mov w3, #0    // e = 0
    add x5, x19, #114688    // lea r9, [rbx + SCR_EDGES]
    add x9, x19, #245760    // lea r10, [rbx + SCR_EDGE_DIR]
_ttf_rasterize_slot.edge_scan:
    cmp w3, w21
    b.hs _ttf_rasterize_slot.sort_isects
    ldr d1, [x5, #8]    // y0
    fcmp d8, d1
    b.lt _ttf_rasterize_slot.edge_next
    ldr d3, [x5, #24]    // y1
    fcmp d8, d3
    b.ge _ttf_rasterize_slot.edge_next
    cmp w22, #256    // cmp r13d, TTF_MAX_ISECTS
    b.hs _ttf_rasterize_slot.sort_isects

// ix = x0 + (sy - y0) * (x1 - x0) / (y1 - y0)
    ldr d0, [x5]    // x0
    ldr d2, [x5, #16]    // x1
    fsub d2, d2, d0    // dx
    mov v4.d[0], v8.d[0]
    fsub d4, d4, d1    // sy - y0
    fsub d3, d3, d1    // dy (strictly > 0)
    fmul d2, d2, d4
    fdiv d2, d2, d3
    fadd d0, d0, d2    // ix

    add x16, x19, x22, lsl #3    // movsd [rbx + SCR_ISECT_X + r13 * 8], xmm0
    add x16, x16, #253952
    str d0, [x16, #0]
    ldrsb w8, [x9, x3]
    add x16, x19, x22, lsl #2    // mov [rbx + SCR_ISECT_DIR + r13 * 4], eax
    add x16, x16, #253952
    str w8, [x16, #2048]
    add w22, w22, #1

_ttf_rasterize_slot.edge_next:
    add x5, x5, #32
    add w3, w3, #1
    b _ttf_rasterize_slot.edge_scan

// Insertion sort intersections by x ascending
_ttf_rasterize_slot.sort_isects:
    cmp w22, #2
    b.lt _ttf_rasterize_slot.next_sub
    mov w3, #1
_ttf_rasterize_slot.ins_outer:
    cmp w3, w22
    b.hs _ttf_rasterize_slot.fill_spans
    add x16, x19, x3, lsl #3    // movsd xmm0, [rbx + SCR_ISECT_X + rcx * 8]
    add x16, x16, #253952
    ldr d0, [x16, #0]
    add x16, x19, x3, lsl #2    // mov edx, [rbx + SCR_ISECT_DIR + rcx * 4]
    add x16, x16, #253952
    ldr w2, [x16, #2048]
    sxtw x8, w3
    sub x8, x8, #1
_ttf_rasterize_slot.ins_inner:
    cmp x8, #0
    b.mi _ttf_rasterize_slot.ins_place
    add x16, x19, x8, lsl #3    // movsd xmm1, [rbx + SCR_ISECT_X + rax * 8]
    add x16, x16, #253952
    ldr d1, [x16, #0]
    fcmp d1, d0
    b.le _ttf_rasterize_slot.ins_place
    add x16, x19, x8, lsl #3    // movsd [rbx + SCR_ISECT_X + rax * 8 + 8], xmm1
    add x16, x16, #253952
    str d1, [x16, #8]
    add x16, x19, x8, lsl #2    // mov r8d, [rbx + SCR_ISECT_DIR + rax * 4]
    add x16, x16, #253952
    ldr w4, [x16, #2048]
    add x16, x19, x8, lsl #2    // mov [rbx + SCR_ISECT_DIR + rax * 4 + 4], r8d
    add x16, x16, #253952
    str w4, [x16, #2052]
    sub x8, x8, #1
    b _ttf_rasterize_slot.ins_inner
_ttf_rasterize_slot.ins_place:
    add x16, x19, x8, lsl #3    // movsd [rbx + SCR_ISECT_X + rax * 8 + 8], xmm0
    add x16, x16, #253952
    str d0, [x16, #8]
    add x16, x19, x8, lsl #2    // mov [rbx + SCR_ISECT_DIR + rax * 4 + 4], edx
    add x16, x16, #253952
    str w2, [x16, #2052]
    add w3, w3, #1
    b _ttf_rasterize_slot.ins_outer

// Walk sorted intersections with non-zero winding rule & analytic horizontal AA
_ttf_rasterize_slot.fill_spans:
    mov w23, #0    // winding = 0
    mov w3, #0    // i = 0
    ldr w24, [x20, #-60]    // w
    scvtf d9, w24    // (double)w
    movi v10.2d, #0    // 0.0
    adrp x16, ttf_dbl_quarter    // 0.25
    add x16, x16, :lo12:ttf_dbl_quarter
    ldr d11, [x16]

_ttf_rasterize_slot.span_loop:
    add w8, w3, #1
    cmp w8, w22
    b.hs _ttf_rasterize_slot.next_sub
    add x16, x19, x3, lsl #2    // add r14d, [rbx + SCR_ISECT_DIR + rcx * 4]
    add x16, x16, #253952
    ldr w15, [x16, #2048]
    add w23, w23, w15
    cbz w23, _ttf_rasterize_slot.span_next

// Covered horizontal interval [xa, xb], clamped to [0, w]
    add x16, x19, x3, lsl #3    // movsd xmm0, [rbx + SCR_ISECT_X + rcx * 8]  ; xa
    add x16, x16, #253952
    ldr d0, [x16, #0]
    add x16, x19, x3, lsl #3    // movsd xmm1, [rbx + SCR_ISECT_X + rcx * 8 + 8]  ; xb
    add x16, x16, #253952
    ldr d1, [x16, #8]
    fcmgt d17, d0, d10
    bsl v17.8b, v0.8b, v10.8b
    fmov d0, d17
    fcmgt d17, d9, d0
    bsl v17.8b, v0.8b, v9.8b
    fmov d0, d17
    fcmgt d17, d1, d10
    bsl v17.8b, v1.8b, v10.8b
    fmov d1, d17
    fcmgt d17, d9, d1
    bsl v17.8b, v1.8b, v9.8b
    fmov d1, d17
    fcmp d1, d0
    b.le _ttf_rasterize_slot.span_next

// pxa = (int)xa, pxb = (int)xb
    fmov x12, d0    // pxa
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w4, d0
    tbnz w12, #31, .Lt3
    mov w4, #0x80000000
.Lt3:
    fmov x12, d1    // pxb
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w5, d1
    tbnz w12, #31, .Lt4
    mov w5, #0x80000000
.Lt4:
    cmp w4, w24
    b.ge _ttf_rasterize_slot.span_next
    cmp w4, w5
    b.ne _ttf_rasterize_slot.span_multi

// Entire interval inside single pixel pxa
    mov v2.d[0], v1.d[0]
    fsub d2, d2, d0
    fmul d2, d2, d11
    add x16, x19, x4, lsl #3    // addsd xmm2, [rbx + SCR_COV + r8 * 8]
    add x16, x16, #258048
    ldr d16, [x16, #0]
    fadd d2, d2, d16
    add x16, x19, x4, lsl #3    // movsd [rbx + SCR_COV + r8 * 8], xmm2
    add x16, x16, #258048
    str d2, [x16, #0]
    b _ttf_rasterize_slot.span_next

_ttf_rasterize_slot.span_multi:
// Left partial pixel pxa: cov += (pxa + 1 - xa) * 0.25
    add w8, w4, #1
    scvtf d2, w8
    fsub d2, d2, d0
    fmul d2, d2, d11
    add x16, x19, x4, lsl #3    // addsd xmm2, [rbx + SCR_COV + r8 * 8]
    add x16, x16, #258048
    ldr d16, [x16, #0]
    fadd d2, d2, d16
    add x16, x19, x4, lsl #3    // movsd [rbx + SCR_COV + r8 * 8], xmm2
    add x16, x16, #258048
    str d2, [x16, #0]

// Full interior pixels (pxa + 1 .. min(pxb, w) - 1)
    mov w9, w5
    cmp w9, w24
    b.le _ttf_rasterize_slot.mid_loop
    mov w9, w24
_ttf_rasterize_slot.mid_loop:
    cmp w8, w9
    b.ge _ttf_rasterize_slot.right_partial
    add x16, x19, x8, lsl #3    // movsd xmm2, [rbx + SCR_COV + rax * 8]
    add x16, x16, #258048
    ldr d2, [x16, #0]
    fadd d2, d2, d11
    add x16, x19, x8, lsl #3    // movsd [rbx + SCR_COV + rax * 8], xmm2
    add x16, x16, #258048
    str d2, [x16, #0]
    add w8, w8, #1
    b _ttf_rasterize_slot.mid_loop

_ttf_rasterize_slot.right_partial:
    cmp w5, w24
    b.ge _ttf_rasterize_slot.span_next
    scvtf d2, w5
    mov v3.d[0], v1.d[0]
    fsub d3, d3, d2    // xb - pxb
    fmul d3, d3, d11
    add x16, x19, x5, lsl #3    // addsd xmm3, [rbx + SCR_COV + r9 * 8]
    add x16, x16, #258048
    ldr d16, [x16, #0]
    fadd d3, d3, d16
    add x16, x19, x5, lsl #3    // movsd [rbx + SCR_COV + r9 * 8], xmm3
    add x16, x16, #258048
    str d3, [x16, #0]

_ttf_rasterize_slot.span_next:
    add w3, w3, #1
    b _ttf_rasterize_slot.span_loop

_ttf_rasterize_slot.next_sub:
    ldr w14, [x20, #-72]
    add w14, w14, #1
    str w14, [x20, #-72]
    b _ttf_rasterize_slot.sub_loop

// Convert coverage row SCR_COV[0..w-1] -> u8 alpha[0..255] in slot bitmap
_ttf_rasterize_slot.emit_row:
    ldr w8, [x20, #-68]
    ldr w14, [x20, #-60]    // row_off = cur_y * w
    mul w8, w14, w8
    ldr x4, [x20, #-48]
    add x4, x4, x8    // lea r8, [r8 + TSLOT_BITMAP + rax]
    add x4, x4, #32
    mov w3, #0
    ldr w2, [x20, #-60]
    adrp x16, ttf_dbl_255
    add x16, x16, :lo12:ttf_dbl_255
    ldr d5, [x16]
    adrp x16, ttf_dbl_half
    add x16, x16, :lo12:ttf_dbl_half
    ldr d6, [x16]
_ttf_rasterize_slot.conv_px:
    cmp w3, w2
    b.hs _ttf_rasterize_slot.next_row
    add x16, x19, x3, lsl #3    // movsd xmm0, [rbx + SCR_COV + rcx * 8]
    add x16, x16, #258048
    ldr d0, [x16, #0]
    fmul d0, d0, d5
    fadd d0, d0, d6
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt5
    mov w8, #0x80000000
.Lt5:
    cmp w8, #0
    b.pl _ttf_rasterize_slot.c_hi
    mov w8, #0
_ttf_rasterize_slot.c_hi:
    cmp w8, #255
    b.le _ttf_rasterize_slot.c_st
    mov w8, #255
_ttf_rasterize_slot.c_st:
    strb w8, [x4, x3]
    add w3, w3, #1
    b _ttf_rasterize_slot.conv_px

_ttf_rasterize_slot.next_row:
    ldr w14, [x20, #-68]
    add w14, w14, #1
    str w14, [x20, #-68]
    b _ttf_rasterize_slot.row_loop

_ttf_rasterize_slot.done:
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _ttf_get_glyph_slot(edi=codepoint, esi=px_size) -> rax=slot_ptr
// Looks up (cp, px_size, style_flags) in hash cache; rasterizes on miss.
// Uses style-preferred font search order (Mono / Bold / Regular + Fallbacks).
// ============================================================================
_ttf_get_glyph_slot:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!

    mov w21, w0    // cp
    mov w0, w1
    call _ttf_clamp_px
    mov w22, w8    // clamped px_size

// Pack style_key into high 16 bits of cache key: key_px = (style << 16) | px_size
    adrp x16, g_ttf_style
    ldr w2, [x16, :lo12:g_ttf_style]
    and w2, w2, #0x7
    mov w8, w2
    lsl w8, w8, #16
    orr w8, w8, w22    // eax = key_px
    str x8, [x28, #-8]!    // [rsp] = key_px (16-byte aligned: 3+1 pushes = 4 -> wait check below!)

// Hash: ((cp * 2654435761) ^ (px_size * 40503) ^ (style * 97)) & (TTF_CACHE_SLOTS - 1)
    movz w13, #0x79b1
    movk w13, #0x9e37, lsl #16
    mul w8, w21, w13
    mov w13, #40503
    mul w3, w22, w13
    eor w8, w8, w3
    mov w13, #97
    mul w2, w2, w13
    eor w8, w8, w2
    and w8, w8, #0x3ff    // and eax, TTF_CACHE_SLOTS - 1

    lsl x8, x8, #13    // * 8192 (TTF_SLOT_SIZE)
    adrp x16, g_ttf_cache_ptr
    ldr x15, [x16, :lo12:g_ttf_cache_ptr]
    add x8, x8, x15
    mov x19, x8    // slot_ptr

    ldr w3, [x28]    // key_px
    ldr w14, [x19]    // cmp [rbx + TSLOT_CP], r12d
    cmp w14, w21
    b.ne _ttf_get_glyph_slot.miss
    ldr w14, [x19, #4]    // cmp [rbx + TSLOT_PX], ecx
    cmp w14, w3
    b.ne _ttf_get_glyph_slot.miss

    add x28, x28, #8
    adrp x16, g_ttf_cache_hits
    ldr x14, [x16, :lo12:g_ttf_cache_hits]
    add x14, x14, #1
    str x14, [x16, :lo12:g_ttf_cache_hits]
    mov x8, x19
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

_ttf_get_glyph_slot.miss:
    adrp x16, g_ttf_cache_misses
    ldr x14, [x16, :lo12:g_ttf_cache_misses]
    add x14, x14, #1
    str x14, [x16, :lo12:g_ttf_cache_misses]
// Select style-preferred font slot search order table
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #8    // align stack: 3 + 1 + 2 pushes = 6 (even) + 8 = aligned!
    adrp x23, g_ttf_fonts
    add x23, x23, :lo12:g_ttf_fonts
    adrp x16, g_ttf_style
    ldr w8, [x16, :lo12:g_ttf_style]
    tst w8, #0x2    // test eax, TTF_STYLE_MONO
    b.ne _ttf_get_glyph_slot.ord_mono
    tst w8, #0x8    // test eax, TTF_STYLE_SERIF
    b.ne _ttf_get_glyph_slot.ord_serif_chk
    tst w8, #0x1    // test eax, TTF_STYLE_BOLD
    b.ne _ttf_get_glyph_slot.ord_bold
    adrp x24, ttf_order_reg
    add x24, x24, :lo12:ttf_order_reg
    b _ttf_get_glyph_slot.ord_go
_ttf_get_glyph_slot.ord_serif_chk:
    tst w8, #0x1    // test eax, TTF_STYLE_BOLD
    b.ne _ttf_get_glyph_slot.ord_serif_bold
    adrp x24, ttf_order_serif
    add x24, x24, :lo12:ttf_order_serif
    b _ttf_get_glyph_slot.ord_go
_ttf_get_glyph_slot.ord_serif_bold:
    adrp x24, ttf_order_serif_b
    add x24, x24, :lo12:ttf_order_serif_b
    b _ttf_get_glyph_slot.ord_go
_ttf_get_glyph_slot.ord_mono:
    adrp x24, ttf_order_mono
    add x24, x24, :lo12:ttf_order_mono
    b _ttf_get_glyph_slot.ord_go
_ttf_get_glyph_slot.ord_bold:
    adrp x24, ttf_order_bold
    add x24, x24, :lo12:ttf_order_bold
_ttf_get_glyph_slot.ord_go:
    mov w3, #0    // table index
_ttf_get_glyph_slot.fb_loop:
    ldrsb w8, [x24, x3]
    cmp w8, #0
    b.mi _ttf_get_glyph_slot.fb_miss
    lsl x2, x8, #7    // imul rdx, rax, TF_STRUCT_SIZE
    add x0, x23, x2
    // cmp dword [rdi + TF_ACTIVE], 0
    ldr w14, [x0]
    cbz w14, _ttf_get_glyph_slot.fb_next
    stp x0, x3, [x28, #-16]!
    mov w1, w21    // codepoint
    call _ttf_find_glyph_in_font
    ldp x0, x3, [x28], #16
    cbnz w8, _ttf_get_glyph_slot.fb_hit
_ttf_get_glyph_slot.fb_next:
    add w3, w3, #1
    b _ttf_get_glyph_slot.fb_loop
_ttf_get_glyph_slot.fb_miss:
    mov w8, #0    // chosen glyph_id = 0 (.notdef)
    mov x2, x23    // chosen font_ptr = primary slot 0
    b _ttf_get_glyph_slot.fb_done
_ttf_get_glyph_slot.fb_hit:
    mov x2, x0    // font_ptr that has this glyph!
_ttf_get_glyph_slot.fb_done:
    str x8, [x28, #-8]!    // save glyph_id (sub rsp, 8 -> need 16-align before call!)
    sub x28, x28, #8
    mov x0, x2
    call _ttf_bind_font
    add x28, x28, #8
    ldr x1, [x28], #8    // glyph_id
    mov x0, x19    // slot_ptr
    mov w2, w22    // px_size
    call _ttf_rasterize_slot
    add x28, x28, #8
    ldp x24, x23, [x28], #16

    ldr x3, [x28], #8    // key_px = (style << 16) | px_size
    str w21, [x19]    // mov [rbx + TSLOT_CP], r12d
    str w3, [x19, #4]    // mov [rbx + TSLOT_PX], ecx
    mov x8, x19
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _ttf_has_bidi_bytes(rdi=str, rsi=len) -> eax (1 if any byte >= 0xD6)
// Ultra-fast scan: pure ASCII / Latin-1 / European text returns 0 immediately.
// ============================================================================
_ttf_has_bidi_bytes:
    mov w3, #0
_ttf_has_bidi_bytes.lp:
    cmp x3, x1
    b.hs _ttf_has_bidi_bytes.no
    ldrb w14, [x0, x3]
    cmp w14, #214
    b.hs _ttf_has_bidi_bytes.yes
    add x3, x3, #1
    b _ttf_has_bidi_bytes.lp
_ttf_has_bidi_bytes.yes:
    mov w8, #1
    return
_ttf_has_bidi_bytes.no:
    mov w8, #0
    return

// ============================================================================
// Internal: _ttf_ar_join_class(edi=cp) -> eax
//   0 = non-joining, 1 = right-joining, 2 = dual-joining, 3 = transparent mark
// ============================================================================
_ttf_ar_join_class:
    cmp w0, #1611
    b.lo _ttf_ar_join_class.chk_letter
    cmp w0, #1631
    b.ls _ttf_ar_join_class.trans
    cmp w0, #1648
    b.eq _ttf_ar_join_class.trans
_ttf_ar_join_class.chk_letter:
    cmp w0, #1569
    b.lo _ttf_ar_join_class.none
    cmp w0, #1610
    b.hi _ttf_ar_join_class.none
    sub w0, w0, #1569
    adrp x4, ttf_arabic_forms
    add x4, x4, :lo12:ttf_arabic_forms
    add x16, x4, x0, lsl #3
    ldrh w14, [x16, #4]
    cbnz w14, _ttf_ar_join_class.dual
    add x16, x4, x0, lsl #3
    ldrh w14, [x16, #2]
    cbnz w14, _ttf_ar_join_class.right
_ttf_ar_join_class.none:
    mov w8, #0
    return
_ttf_ar_join_class.right:
    mov w8, #1
    return
_ttf_ar_join_class.dual:
    mov w8, #2
    return
_ttf_ar_join_class.trans:
    mov w8, #3
    return

// ============================================================================
// Internal: _ttf_is_rtl(edi=cp) -> eax (1 if Strong RTL, 0 otherwise)
// Covers Hebrew (U+0590..U+05FF), Arabic (U+0600..U+065F, U+066A..U+06FF),
// and Arabic Presentation Forms-A/B (U+FB50..U+FDFF, U+FE70..U+FEFF).
// ============================================================================
_ttf_is_rtl:
    cmp w0, #1424
    b.lo _ttf_is_rtl.no
    cmp w0, #1631
    b.ls _ttf_is_rtl.yes
    cmp w0, #1642
    b.lo _ttf_is_rtl.no
    cmp w0, #1791
    b.ls _ttf_is_rtl.yes
    mov w13, #64336
    cmp w0, w13
    b.lo _ttf_is_rtl.no
    mov w13, #65023
    cmp w0, w13
    b.ls _ttf_is_rtl.yes
    mov w13, #65136
    cmp w0, w13
    b.lo _ttf_is_rtl.no
    mov w13, #65279
    cmp w0, w13
    b.ls _ttf_is_rtl.yes
_ttf_is_rtl.no:
    mov w8, #0
    return
_ttf_is_rtl.yes:
    mov w8, #1
    return

// ============================================================================
// Internal: _ttf_is_bidi_neutral(edi=cp) -> eax (1 if space/punctuation)
// ============================================================================
_ttf_is_bidi_neutral:
    cmp w0, #32
    b.lo _ttf_is_bidi_neutral.no
    cmp w0, #47
    b.ls _ttf_is_bidi_neutral.yes
    cmp w0, #58
    b.lo _ttf_is_bidi_neutral.no
    cmp w0, #64
    b.ls _ttf_is_bidi_neutral.yes
    cmp w0, #91
    b.lo _ttf_is_bidi_neutral.no
    cmp w0, #96
    b.ls _ttf_is_bidi_neutral.yes
    cmp w0, #123
    b.lo _ttf_is_bidi_neutral.no
    cmp w0, #126
    b.ls _ttf_is_bidi_neutral.yes
    cmp w0, #160
    b.eq _ttf_is_bidi_neutral.yes
_ttf_is_bidi_neutral.no:
    mov w8, #0
    return
_ttf_is_bidi_neutral.yes:
    mov w8, #1
    return

// ============================================================================
// Internal: _ttf_mirror_bracket(edi=cp) -> eax (mirrored bracket for RTL runs)
// ============================================================================
_ttf_mirror_bracket:
    mov w8, w0
    cmp w0, #40
    b.eq _ttf_mirror_bracket.rp
    cmp w0, #41
    b.eq _ttf_mirror_bracket.lp
    cmp w0, #91
    b.eq _ttf_mirror_bracket.rb
    cmp w0, #93
    b.eq _ttf_mirror_bracket.lb
    cmp w0, #123
    b.eq _ttf_mirror_bracket.rc
    cmp w0, #125
    b.eq _ttf_mirror_bracket.lc
    cmp w0, #60
    b.eq _ttf_mirror_bracket.gt
    cmp w0, #62
    b.eq _ttf_mirror_bracket.lt
    return
_ttf_mirror_bracket.rp:
    mov w8, #41
    return
_ttf_mirror_bracket.lp:
    mov w8, #40
    return
_ttf_mirror_bracket.rb:
    mov w8, #93
    return
_ttf_mirror_bracket.lb:
    mov w8, #91
    return
_ttf_mirror_bracket.rc:
    mov w8, #125
    return
_ttf_mirror_bracket.lc:
    mov w8, #123
    return
_ttf_mirror_bracket.gt:
    mov w8, #62
    return
_ttf_mirror_bracket.lt:
    mov w8, #60
    return

// ============================================================================
// ttf_shape_bidi(rdi=src_utf8, rsi=src_len, rdx=out_codepoints_u32, ecx=max_cps)
// -> eax = num_cps
// Pure-ASM Unicode BiDi + Arabic Contextual Shaper:
// - Fast path when all bytes < 0xD6 (ASCII/Latin/European: decode only, 0 BiDi)
// - Arabic contextual joining (U+0621..U+064A -> Presentation Forms-B)
// - 4 Lam+Alef ligatures (U+0644 + U+0622/0623/0625/0627 -> U+FEF5..U+FEFC)
// - Visual reversal of contiguous RTL runs (Arabic/Hebrew + sandwiched neutrals)
// ============================================================================
ttf_shape_bidi:
    cbz x0, ttf_shape_bidi.ret_zero_fast
    cmp x1, #0
    b.le ttf_shape_bidi.ret_zero_fast
    cbz x2, ttf_shape_bidi.ret_zero_fast
    cmp w3, #0
    b.le ttf_shape_bidi.ret_zero_fast

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // 6 pushes + ret = 56; + 24 = 80 (16-byte aligned)

    mov x21, x0    // src_utf8
    mov x22, x1    // src_len
    mov x23, x2    // out_cps
    mov w24, w3    // max_cps

// Fast scan for any byte >= 0xD6
    call _ttf_has_bidi_bytes
    str w8, [x28]    // [rsp] = has_bidi

// Pass 1: Decode UTF-8 codepoints into out_cps[0..n-1]
    mov w20, #0    // n = 0
ttf_shape_bidi.dec_loop:
    cmp x22, #0
    b.le ttf_shape_bidi.dec_done
    cmp w20, w24
    b.ge ttf_shape_bidi.dec_done
    mov x0, x21
    mov x1, x22
    call utf8_decode_next    // eax = cp, edx = consumed
    cmp w2, #0
    b.le ttf_shape_bidi.dec_done
    str w8, [x23, x20, lsl #2]
    add w20, w20, #1
    add x21, x21, x2
    sub x22, x22, x2
    b ttf_shape_bidi.dec_loop

ttf_shape_bidi.dec_done:
    ldr w14, [x28]    // pure ASCII/Latin fast exit!
    cbz w14, ttf_shape_bidi.done
    cmp w20, #0
    b.le ttf_shape_bidi.done

// Pass 2: Arabic contextual joining + Lam+Alef ligatures (in-place)
    mov w21, #0    // read_i = 0
    mov w22, #0    // write_i = 0
    mov w19, #0    // prev_joins_left = 0

ttf_shape_bidi.ar_loop:
    cmp w21, w20
    b.ge ttf_shape_bidi.ar_done
    ldr w8, [x23, x21, lsl #2]    // cp

// Transparent diacritics (U+064B..U+065F, U+0670) preserve prev_joins_left
    cmp w8, #1611
    b.lo ttf_shape_bidi.ar_chk_lam
    cmp w8, #1631
    b.ls ttf_shape_bidi.ar_trans
    cmp w8, #1648
    b.ne ttf_shape_bidi.ar_chk_lam
ttf_shape_bidi.ar_trans:
    str w8, [x23, x22, lsl #2]
    add w22, w22, #1
    add w21, w21, #1
    b ttf_shape_bidi.ar_loop

ttf_shape_bidi.ar_chk_lam:
// Check Lam (U+0644) + Alef (0x0622/0623/0625/0627) ligatures
    cmp w8, #1604
    b.ne ttf_shape_bidi.ar_chk_range
    add w2, w21, #1
    cmp w2, w20
    b.ge ttf_shape_bidi.ar_chk_range
    ldr w3, [x23, x2, lsl #2]
    mov w4, #65269    // Lam + Alef Madda
    cmp w3, #1570
    b.eq ttf_shape_bidi.ar_lig
    mov w4, #65271    // Lam + Alef Hamza Above
    cmp w3, #1571
    b.eq ttf_shape_bidi.ar_lig
    mov w4, #65273    // Lam + Alef Hamza Below
    cmp w3, #1573
    b.eq ttf_shape_bidi.ar_lig
    mov w4, #65275    // Lam + Alef
    cmp w3, #1575
    b.ne ttf_shape_bidi.ar_chk_range
ttf_shape_bidi.ar_lig:
    cbz w19, ttf_shape_bidi.ar_lig_iso
    add w4, w4, #1    // final form (FEF6/FEF8/FEFA/FEFC)
ttf_shape_bidi.ar_lig_iso:
    str w4, [x23, x22, lsl #2]
    add w22, w22, #1
    mov w19, #0    // Lam+Alef ends in Alef -> does not join left
    add w21, w21, #2
    b ttf_shape_bidi.ar_loop

ttf_shape_bidi.ar_chk_range:
    cmp w8, #1569
    b.lo ttf_shape_bidi.ar_passthrough
    cmp w8, #1610
    b.hi ttf_shape_bidi.ar_passthrough

// Lookup Presentation Forms-B entry for (cp - 0x0621)
    mov w3, w8
    sub w3, w3, #1569
    adrp x4, ttf_arabic_forms
    add x4, x4, :lo12:ttf_arabic_forms
    add x4, x4, x3, lsl #3
    ldrh w5, [x4]    // isolated
    cbz w5, ttf_shape_bidi.ar_passthrough    // unused slot 0x063B..0x063F

    ldrh w9, [x4, #2]    // final (non-zero => can join right)
    ldrh w10, [x4, #4]    // initial (non-zero => can join left)
    ldrh w24, [x4, #6]    // medial

// Look ahead past transparent marks for next char joining class
    mov w2, #0    // next_joins_right = 0
    add w3, w21, #1
ttf_shape_bidi.ar_lookahead:
    cmp w3, w20
    b.ge ttf_shape_bidi.ar_choose
    ldr w0, [x23, x3, lsl #2]
    call _ttf_ar_join_class    // preserves r8..r11, r12..r15, rcx, rdx, rbx
    cmp w8, #3    // transparent mark?
    b.eq ttf_shape_bidi.ar_la_next
    cmp w8, #1    // right-joining or dual-joining?
    b.lo ttf_shape_bidi.ar_choose
    mov w2, #1    // next_joins_right = 1
    b ttf_shape_bidi.ar_choose
ttf_shape_bidi.ar_la_next:
    add w3, w3, #1
    b ttf_shape_bidi.ar_lookahead

ttf_shape_bidi.ar_choose:
// jr = (ebx != 0) && (r10d != 0)
// jl = (edx != 0) && (r11d != 0)
    mov w3, #0    // bit0 = jr, bit1 = jl
    cbz w19, ttf_shape_bidi.ar_no_jr
    cbz w9, ttf_shape_bidi.ar_no_jr
    orr w3, w3, #0x1
ttf_shape_bidi.ar_no_jr:
    cbz w2, ttf_shape_bidi.ar_no_jl
    cbz w10, ttf_shape_bidi.ar_no_jl
    orr w3, w3, #0x2
ttf_shape_bidi.ar_no_jl:
    mov w8, w5    // default: isolated
    cmp w3, #3
    b.eq ttf_shape_bidi.ar_use_med
    cmp w3, #1
    b.eq ttf_shape_bidi.ar_use_fin
    cmp w3, #2
    b.eq ttf_shape_bidi.ar_use_ini
    b ttf_shape_bidi.ar_emit
ttf_shape_bidi.ar_use_med:
    mov w8, w24
    b ttf_shape_bidi.ar_emit
ttf_shape_bidi.ar_use_fin:
    mov w8, w9
    b ttf_shape_bidi.ar_emit
ttf_shape_bidi.ar_use_ini:
    mov w8, w10
ttf_shape_bidi.ar_emit:
    str w8, [x23, x22, lsl #2]
    add w22, w22, #1
// Update prev_joins_left = (initial != 0)
    mov w19, #0
    cmp w10, #0
    cset w12, ne
    bfi x19, x12, #0, #8
    add w21, w21, #1
    b ttf_shape_bidi.ar_loop

ttf_shape_bidi.ar_passthrough:
    str w8, [x23, x22, lsl #2]
    add w22, w22, #1
    mov w19, #0
    add w21, w21, #1
    b ttf_shape_bidi.ar_loop

ttf_shape_bidi.ar_done:
    mov w20, w22    // updated codepoint count

// Pass 3: Visual reversal of contiguous RTL runs
    mov w21, #0    // i = 0
ttf_shape_bidi.bidi_loop:
    cmp w21, w20
    b.ge ttf_shape_bidi.done
    ldr w0, [x23, x21, lsl #2]
    call _ttf_is_rtl
    cbz w8, ttf_shape_bidi.bidi_next

// Extend RTL run [r12d .. r13d] bridging neutrals followed by another RTL char
    mov w22, w21    // run_end = run_start
    add w19, w21, #1    // j = run_start + 1
ttf_shape_bidi.bidi_ext:
    cmp w19, w20
    b.ge ttf_shape_bidi.bidi_rev
    ldr w0, [x23, x19, lsl #2]
    call _ttf_is_rtl
    cbz w8, ttf_shape_bidi.bidi_chk_neut
    mov w22, w19    // extend run_end to this RTL char
    add w19, w19, #1
    b ttf_shape_bidi.bidi_ext
ttf_shape_bidi.bidi_chk_neut:
    ldr w0, [x23, x19, lsl #2]
    call _ttf_is_bidi_neutral
    cbz w8, ttf_shape_bidi.bidi_rev    // LTR char terminates RTL run
    add w19, w19, #1
    b ttf_shape_bidi.bidi_ext

ttf_shape_bidi.bidi_rev:
// Reverse out_cps[r12d .. r13d] in-place and mirror paired brackets
    mov w3, w21    // lo
    mov w2, w22    // hi
ttf_shape_bidi.rev_lp:
    cmp w3, w2
    b.ge ttf_shape_bidi.rev_mid
    ldr w0, [x23, x3, lsl #2]
    call _ttf_mirror_bracket
    mov w4, w8
    ldr w0, [x23, x2, lsl #2]
    call _ttf_mirror_bracket
    str w8, [x23, x3, lsl #2]
    str w4, [x23, x2, lsl #2]
    add w3, w3, #1
    sub w2, w2, #1
    b ttf_shape_bidi.rev_lp
ttf_shape_bidi.rev_mid:
    cmp w3, w2
    b.ne ttf_shape_bidi.rev_done
    ldr w0, [x23, x3, lsl #2]
    call _ttf_mirror_bracket
    str w8, [x23, x3, lsl #2]
ttf_shape_bidi.rev_done:
    add w21, w22, #1
    b ttf_shape_bidi.bidi_loop

ttf_shape_bidi.bidi_next:
    add w21, w21, #1
    b ttf_shape_bidi.bidi_loop

ttf_shape_bidi.done:
    mov w8, w20
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

ttf_shape_bidi.ret_zero_fast:
    mov w8, #0
    return

// ============================================================================
// ttf_measure_char(edi=codepoint, esi=px_size) -> eax (advance width in px)
// ============================================================================
ttf_measure_char:
    adrp x16, g_ttf_active
    ldr w14, [x16, :lo12:g_ttf_active]
    cbz w14, ttf_measure_char.inactive
    str x19, [x28, #-8]!
    mov w19, w0
    mov w0, w1
    call _ttf_clamp_px
    mov w1, w8
    mov w0, w19
    call _ttf_get_glyph_slot
    ldr w8, [x8, #8]    // mov eax, [rax + TSLOT_ADV]
    ldr x19, [x28], #8
    return
ttf_measure_char.inactive:
    mov w8, #8
    return

// ============================================================================
// ttf_measure_text(rdi=str, esi=len, edx=px_size) -> eax (total width in px)
// Fast path when all bytes < 0xD6; shapes BiDi/Arabic when bytes >= 0xD6.
// ============================================================================
ttf_measure_text:
    mov w8, #0
    cbz x0, ttf_measure_text.ret_now
    cmp w1, #0
    b.le ttf_measure_text.ret_now
    adrp x16, g_ttf_active
    ldr w14, [x16, :lo12:g_ttf_active]
    cbz w14, ttf_measure_text.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov x21, x0    // str
    mov w22, w1    // rem_len
    mov w0, w2
    call _ttf_clamp_px
    mov w23, w8    // px_size
    mov w19, #0    // total_w = 0

// Fast scan: if all bytes < 0xD6, skip BiDi completely
    mov x0, x21
    sxtw x1, w22
    call _ttf_has_bidi_bytes
    cbnz w8, ttf_measure_text.bidi_measure

ttf_measure_text.loop:
    cmp w22, #0
    b.le ttf_measure_text.done
    mov x0, x21
    sxtw x1, w22
    call utf8_decode_next    // eax = codepoint, edx = consumed
    cmp w2, #0
    b.le ttf_measure_text.done
    add x21, x21, x2
    sub w22, w22, w2
    mov w0, w8
    mov w1, w23
    call _ttf_get_glyph_slot
    ldr w15, [x8, #8]    // add ebx, [rax + TSLOT_ADV]
    add w19, w19, w15
    b ttf_measure_text.loop

ttf_measure_text.bidi_measure:
    sub x28, x28, #2056    // 512 u32 cps (2048 B) + 8 align (6 pushes + 2056 = 2112, 16-aligned!)
    mov x0, x21
    sxtw x1, w22
    mov x2, x28
    mov w3, #512
    call ttf_shape_bidi    // eax = num_cps
    mov w24, w8
    mov w22, #0    // i = 0
ttf_measure_text.bm_loop:
    cmp w22, w24
    b.ge ttf_measure_text.bm_done
    ldr w0, [x28, x22, lsl #2]
    mov w1, w23
    call _ttf_get_glyph_slot
    ldr w15, [x8, #8]    // add ebx, [rax + TSLOT_ADV]
    add w19, w19, w15
    add w22, w22, #1
    b ttf_measure_text.bm_loop
ttf_measure_text.bm_done:
    add x28, x28, #2056

ttf_measure_text.done:
    mov w8, w19
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
ttf_measure_text.ret_now:
    return

// ============================================================================
// ttf_draw_char(rdi=fb, esi=x, edx=y, ecx=codepoint, r8d=px_size, r9d=color) -> eax (adv)
// Alpha-blends cached 8-bit AA glyph bitmap into fb at baseline (y + ascent_px).
// Honors active clip rect (ttf_set_clip) and semi-transparent ARGB color alpha.
// ============================================================================
ttf_draw_char:
    adrp x16, g_ttf_active
    ldr w14, [x16, :lo12:g_ttf_active]
    cbz w14, ttf_draw_char.ret_zero
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, ttf_draw_char.ret_zero

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // 6 pushes + ret = 56; + 72 = 128 (16-byte aligned!)

// Stack layout:
// [rsp + 0]  = fb_ptr
// [rsp + 8]  = draw_x (i32)
// [rsp + 12] = draw_y (i32)
// [rsp + 16] = color (u32)
// [rsp + 20] = eff_x0 (i32)
// [rsp + 24] = eff_y0 (i32)
// [rsp + 28] = eff_x1 (i32)
// [rsp + 32] = eff_y1 (i32)
// [rsp + 36] = dst_x0 (i32)
// [rsp + 40] = dst_y0 (i32)
// [rsp + 44] = adv_px (i32)
// [rsp + 48] = col_alpha (u32: 1..255)
// [rsp + 52] = fg_opaque (u32)
    str x0, [x28]
    str w1, [x28, #8]
    str w2, [x28, #12]
    str w5, [x28, #16]

    mov w0, w4
    call _ttf_clamp_px
    mov w21, w8    // px_size

// Fetch (or rasterize) glyph slot
    mov w0, w3    // codepoint
    mov w1, w21    // px_size
    call _ttf_get_glyph_slot
    mov x19, x8    // slot_ptr

    ldr w8, [x19, #8]    // mov eax, [rbx + TSLOT_ADV]
    str w8, [x28, #44]    // saved adv_px

// Check color alpha (if color == 0x00000000 transparent, skip drawing)
    ldr w8, [x28, #16]
    cbz w8, ttf_draw_char.done
    mov w3, w8
    lsr w3, w3, #24    // alpha byte
    cbnz w3, ttf_draw_char.have_alpha
    mov w3, #255    // defensive: non-zero 0x00RRGGBB treated as opaque
ttf_draw_char.have_alpha:
    str w3, [x28, #48]    // col_alpha (1..255)
    orr w8, w8, #0xff000000
    str w8, [x28, #52]    // fg_opaque

    ldr w22, [x19, #20]    // mov r13d, [rbx + TSLOT_W]
    ldr w23, [x19, #24]    // mov r14d, [rbx + TSLOT_H]
    cmp w22, #0
    b.le ttf_draw_char.done
    cmp w23, #0
    b.le ttf_draw_char.done

// dst_y0 = draw_y + slot->ascent_px + yoff
    ldr w8, [x19, #28]    // mov eax, [rbx + TSLOT_ASCENT]
    ldr w15, [x28, #12]
    add w8, w8, w15
    ldr w15, [x19, #16]    // add eax, [rbx + TSLOT_YOFF]
    add w8, w8, w15
    str w8, [x28, #40]    // dst_y0

// dst_x0 = draw_x + xoff
    ldr w8, [x28, #8]
    ldr w15, [x19, #12]    // add eax, [rbx + TSLOT_XOFF]
    add w8, w8, w15
    str w8, [x28, #36]    // dst_x0

// Compute effective clip rect clamped to [0..FB_WIDTH, 0..FB_HEIGHT]
    ldr x21, [x28]    // fb_ptr
    mov w8, #0    // eff_x0 = 0
    mov w2, #0    // eff_y0 = 0
    ldr w9, [x21, #16]    // mov r10d, [r12 + FB_WIDTH]  ; eff_x1 = FB_WIDTH
    ldr w10, [x21, #20]    // mov r11d, [r12 + FB_HEIGHT]  ; eff_y1 = FB_HEIGHT
    adrp x16, g_ttf_clip_active
    ldr w14, [x16, :lo12:g_ttf_clip_active]
    cbz w14, ttf_draw_char.clip_ready
    adrp x16, g_ttf_clip_x0
    ldr w3, [x16, :lo12:g_ttf_clip_x0]
    cmp w3, w8
    csel w8, w3, w8, gt
    adrp x16, g_ttf_clip_y0
    ldr w3, [x16, :lo12:g_ttf_clip_y0]
    cmp w3, w2
    csel w2, w3, w2, gt
    adrp x16, g_ttf_clip_x1
    ldr w3, [x16, :lo12:g_ttf_clip_x1]
    cmp w3, w9
    csel w9, w3, w9, lt
    adrp x16, g_ttf_clip_y1
    ldr w3, [x16, :lo12:g_ttf_clip_y1]
    cmp w3, w10
    csel w10, w3, w10, lt
ttf_draw_char.clip_ready:
    cmp w8, w9
    b.ge ttf_draw_char.done
    cmp w2, w10
    b.ge ttf_draw_char.done
    str w8, [x28, #20]    // eff_x0
    str w2, [x28, #24]    // eff_y0
    str w9, [x28, #28]    // eff_x1
    str w10, [x28, #32]    // eff_y1

// Quick visibility reject against effective clip rect
    ldr w3, [x28, #36]
    cmp w3, w9
    b.ge ttf_draw_char.done
    add w3, w3, w22
    cmp w3, w8
    b.le ttf_draw_char.done
    ldr w3, [x28, #40]
    cmp w3, w10
    b.ge ttf_draw_char.done
    add w3, w3, w23
    cmp w3, w2
    b.le ttf_draw_char.done

// Preload SSE2 8-bit alpha-blend constants
    ldr w8, [x28, #52]    // fg_opaque
    movi v6.2d, #0
    fmov s5, w8
    zip1 v5.16b, v5.16b, v6.16b    // [fgB, fgG, fgR, fgA]
    mov w8, #127
    fmov s7, w8
    mov v17.16b, v7.16b    // [127, 127, 127, 127]
    mov v17.h[1], v7.h[0]
    mov v17.h[2], v7.h[0]
    mov v17.h[3], v7.h[0]
    mov v7.16b, v17.16b
    mov w8, #255
    fmov s8, w8
    mov v17.16b, v8.16b    // [255, 255, 255, 255]
    mov v17.h[1], v8.h[0]
    mov v17.h[2], v8.h[0]
    mov v17.h[3], v8.h[0]
    mov v8.16b, v17.16b
    mov w8, #1
    fmov s9, w8
    mov v17.16b, v9.16b    // [1, 1, 1, 1]
    mov v17.h[1], v9.h[0]
    mov v17.h[2], v9.h[0]
    mov v17.h[3], v9.h[0]
    mov v9.16b, v17.16b

    add x24, x19, #32    // lea r15, [rbx + TSLOT_BITMAP]  ; src_row
    ldr x4, [x21]    // mov r8, [r12 + FB_PIXELS]
    ldrsw x5, [x21, #24]    // movsxd r9, dword [r12 + FB_STRIDE]
    ldr w9, [x28, #20]    // eff_x0
    ldr w10, [x28, #28]    // eff_x1
    ldr w21, [x28, #48]    // col_alpha (1..255)
    ldr w19, [x28, #52]    // fg_opaque

    mov w3, #0    // by = 0..h-1
ttf_draw_char.by_loop:
    cmp w3, w23
    b.ge ttf_draw_char.done
    ldr w2, [x28, #40]    // dst_y0
    add w2, w2, w3    // py = dst_y0 + by
    ldr w15, [x28, #24]    // py < eff_y0?
    cmp w2, w15
    b.lt ttf_draw_char.by_next
    ldr w15, [x28, #32]    // py >= eff_y1?
    cmp w2, w15
    b.ge ttf_draw_char.done

    sxtw x8, w2
    mul x8, x5, x8
    add x8, x8, x4    // dst_row = fb_pixels + py * stride

    mov w1, #0    // bx = 0..w-1
ttf_draw_char.bx_loop:
    cmp w1, w22
    b.ge ttf_draw_char.by_next
    ldrb w0, [x24, x1]    // glyph alpha (0..255)
    cbz w0, ttf_draw_char.bx_next

    ldr w2, [x28, #36]    // dst_x0
    add w2, w2, w1    // px = dst_x0 + bx
    cmp w2, w9    // px < eff_x0?
    b.lt ttf_draw_char.bx_next
    cmp w2, w10    // px >= eff_x1?
    b.ge ttf_draw_char.by_next

    cmp w21, #255
    b.eq ttf_draw_char.alpha_ready
    mul w0, w21, w0
    add w0, w0, #128
    lsr w0, w0, #8
    cbz w0, ttf_draw_char.bx_next
ttf_draw_char.alpha_ready:
    cmp w0, #255
    b.eq ttf_draw_char.px_opaque

// Exact 8-bit alpha blend: (fg*a + bg*(255-a) + 127) / 255
    ldr s0, [x8, x2, lsl #2]
    zip1 v0.16b, v0.16b, v6.16b    // bg
    fmov s1, w0
    mov v17.16b, v1.16b    // a
    mov v17.h[1], v1.h[0]
    mov v17.h[2], v1.h[0]
    mov v17.h[3], v1.h[0]
    mov v1.16b, v17.16b
    mov v2.16b, v8.16b
    sub v2.8h, v2.8h, v1.8h    // 255 - a
    mul v0.8h, v0.8h, v2.8h    // bg * (255 - a)
    mul v1.8h, v1.8h, v5.8h    // fg * a
    add v0.8h, v0.8h, v1.8h
    add v0.8h, v0.8h, v7.8h    // + 127
    mov v3.16b, v0.16b
    ushr v3.8h, v3.8h, #8
    add v0.8h, v0.8h, v3.8h
    add v0.8h, v0.8h, v9.8h    // + 1
    ushr v0.8h, v0.8h, #8
    sqxtun v17.8b, v0.8h
    sqxtun2 v17.16b, v6.8h
    mov v0.16b, v17.16b
    fmov w0, s0
    orr w0, w0, #0xff000000
    str w0, [x8, x2, lsl #2]
    b ttf_draw_char.bx_next

ttf_draw_char.px_opaque:
    str w19, [x8, x2, lsl #2]

ttf_draw_char.bx_next:
    add w1, w1, #1
    b ttf_draw_char.bx_loop

ttf_draw_char.by_next:
    add x24, x24, x22
    add w3, w3, #1
    b ttf_draw_char.by_loop

ttf_draw_char.done:
    ldr w8, [x28, #44]    // adv_px
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

ttf_draw_char.ret_zero:
    mov w8, #0
    return

// ============================================================================
// ttf_draw_text(rdi=fb, esi=x, edx=y, rcx=str, r8=len, r9d=px_size,
//               [rsp+8]=color) -> eax (total_adv_px)
// Draws UTF-8 text with TrueType; fast path when bytes < 0xD6, full BiDi +
// Arabic contextual shaping when bytes >= 0xD6.
// ============================================================================
ttf_draw_text:
    ldr w8, [x28, #8]    // color (before pushes)
    cbz x3, ttf_draw_text.ret_zero
    cmp x4, #0
    b.le ttf_draw_text.ret_zero
    adrp x16, g_ttf_active
    ldr w14, [x16, :lo12:g_ttf_active]
    cbz w14, ttf_draw_text.ret_zero
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, ttf_draw_text.ret_zero

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // 6 pushes + ret = 56; + 40 = 96 (16-byte aligned!)

    str x0, [x28]    // fb
    str w1, [x28, #8]    // cur_x
    str w2, [x28, #12]    // y
    str w5, [x28, #16]    // px_size
    str w8, [x28, #20]    // color
    mov x21, x3    // str
    mov x22, x4    // len
    mov w19, #0    // total_adv = 0

    mov x0, x21
    mov x1, x22
    call _ttf_has_bidi_bytes
    cbnz w8, ttf_draw_text.bidi_draw

ttf_draw_text.ascii_loop:
    cmp x22, #0
    b.le ttf_draw_text.done
    mov x0, x21
    mov x1, x22
    call utf8_decode_next
    cmp w2, #0
    b.le ttf_draw_text.done
    add x21, x21, x2
    sub x22, x22, x2
    ldr x0, [x28]
    ldr w1, [x28, #8]
    ldr w2, [x28, #12]
    mov w3, w8
    ldr w4, [x28, #16]
    ldr w5, [x28, #20]
    call ttf_draw_char
    ldr w14, [x28, #8]
    add w14, w14, w8
    str w14, [x28, #8]
    add w19, w19, w8
    b ttf_draw_text.ascii_loop

ttf_draw_text.bidi_draw:
    sub x28, x28, #2048    // 512 u32 codepoints (keeps 16-byte alignment!)
    mov x0, x21
    mov x1, x22
    mov x2, x28
    mov w3, #512
    call ttf_shape_bidi    // eax = num_cps
    mov w23, w8
    mov w24, #0    // i = 0
ttf_draw_text.bd_loop:
    cmp w24, w23
    b.ge ttf_draw_text.bd_done
    ldr x0, [x28, #2048]
    ldr w1, [x28, #2056]
    ldr w2, [x28, #2060]
    ldr w3, [x28, x24, lsl #2]
    ldr w4, [x28, #2064]
    ldr w5, [x28, #2068]
    call ttf_draw_char
    ldr w14, [x28, #2056]
    add w14, w14, w8
    str w14, [x28, #2056]
    add w19, w19, w8
    add w24, w24, #1
    b ttf_draw_text.bd_loop
ttf_draw_text.bd_done:
    add x28, x28, #2048

ttf_draw_text.done:
    mov w8, w19
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
ttf_draw_text.ret_zero:
    mov w8, #0
    return
