// Translated from src/render/svg.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/svg.asm - Pure x86-64 SVG Vector Graphics Renderer
// Supports standalone <img src="*.svg"> (svg_decode_xml) and inline DOM <svg>
// (svg_render_dom_node): viewBox + preserveAspectRatio, full 2D affine transforms
// (translate/scale/rotate/matrix/skewX/skewY), <g> inheritance, <defs>/<symbol>
// + <use href="#id">, <rect rx ry>, <circle>, <ellipse>, <line>, <polyline>,
// <polygon>, complete <path d="M/m/L/l/H/h/V/v/C/c/S/s/Q/q/T/t/A/a/Z/z">,
// nonzero & evenodd fill rules, <text>, currentColor inheritance, CSS sizing,
// hex/rgb/rgba/named colors, and anti-aliased rasterizer.
// Zero C, zero libc, zero external libraries.

// Scratch layout (320 KB)

// SVG State Stack entry (128 bytes, shift by 7)

// XML attribute pair (32 bytes)

.section .rodata, "a", %progbits
.balign 16
.balign 8
svg_d0:
    .xword 0x0
svg_d1:
    .xword 0x3ff0000000000000
svg_dneg1:
    .xword 0xbff0000000000000
svg_dhalf:
    .xword 0x3fe0000000000000
svg_dquarter:
    .xword 0x3fd0000000000000
svg_d255:
    .xword 0x406fe00000000000
svg_d10:
    .xword 0x4024000000000000
svg_d01:
    .xword 0x3fb999999999999a
svg_d16:
    .xword 0x4030000000000000
svg_d8:
    .xword 0x4020000000000000
svg_d300:
    .xword 0x4072c00000000000
svg_d150:
    .xword 0x4062c00000000000
svg_d2:
    .xword 0x4000000000000000
svg_d3:
    .xword 0x4008000000000000
svg_dinv8:
    .xword 0x3fc0000000000000
svg_dinv12:
    .xword 0x3fb5555555555555
svg_d64:
    .xword 0x4050000000000000
svg_d640:
    .xword 0x4084000000000000
svg_d800:
    .xword 0x4089000000000000
svg_d600:
    .xword 0x4082c00000000000
svg_d360:
    .xword 0x4076800000000000
svg_d1e9:
    .xword 0x41cdcd6500000000
svg_d1e15:
    .xword 0x430c6bf526340000
svg_deps:
    .xword 0x3eb0c6f7a0b5ed8d
svg_deps18:
    .xword 0x3c32725dd1d243ac
svg_ddeg2rad:
    .xword 0x3f91df46a2529d39
svg_d2pi:
    .xword 0x401921fb54442d18
svg_dpi8:
    .xword 0x3fd921fb54442d18
svg_dpt2px:
    .xword 0x3ff5555555555555
svg_din2px:
    .xword 0x4058000000000000
svg_dcm2px:
    .xword 0x4042e5cb972e5cb9
svg_dmm2px:
    .xword 0x400e3c78f1e3c78f
.balign 16
svg_sign_mask:
    .xword 0x7fffffffffffffff, 0x7fffffffffffffff
svg_neg_mask:
    .xword 0x8000000000000000, 0x8000000000000000
svg_sub_y:
    .xword 0x3fc0000000000000, 0x3fd8000000000000, 0x3fe4000000000000, 0x3fec000000000000

// Unit circle (cos, sin) for 32 vertices (step = 2*pi/32)
svg_cos32:
    .xword 0x3ff0000000000000, 0x3fef6297cff6eb07, 0x3fed906bcf310028, 0x3fea9b66290e4816
    .xword 0x3fe6a09e6681151e, 0x3fe1c73b39abb717, 0x3fd87de2a6b841fa, 0x3fc8f8b83c60c831
    .xword 0x0, 0xbfc8f8b83c60c831, 0xbfd87de2a6b841fa, 0xbfe1c73b39abb717
    .xword 0xbfe6a09e6681151e, 0xbfea9b66290e4816, 0xbfed906bcf310028, 0xbfef6297cff6eb07
    .xword 0xbff0000000000000, 0xbfef6297cff6eb07, 0xbfed906bcf310028, 0xbfea9b66290e4816
    .xword 0xbfe6a09e6681151e, 0xbfe1c73b39abb717, 0xbfd87de2a6b841fa, 0xbfc8f8b83c60c831
    .xword 0x0, 0x3fc8f8b83c60c831, 0x3fd87de2a6b841fa, 0x3fe1c73b39abb717
    .xword 0x3fe6a09e6681151e, 0x3fea9b66290e4816, 0x3fed906bcf310028, 0x3fef6297cff6eb07
svg_sin32:
    .xword 0x0, 0x3fc8f8b83c60c831, 0x3fd87de2a6b841fa, 0x3fe1c73b39abb717
    .xword 0x3fe6a09e6681151e, 0x3fea9b66290e4816, 0x3fed906bcf310028, 0x3fef6297cff6eb07
    .xword 0x3ff0000000000000, 0x3fef6297cff6eb07, 0x3fed906bcf310028, 0x3fea9b66290e4816
    .xword 0x3fe6a09e6681151e, 0x3fe1c73b39abb717, 0x3fd87de2a6b841fa, 0x3fc8f8b83c60c831
    .xword 0x0, 0xbfc8f8b83c60c831, 0xbfd87de2a6b841fa, 0xbfe1c73b39abb717
    .xword 0xbfe6a09e6681151e, 0xbfea9b66290e4816, 0xbfed906bcf310028, 0xbfef6297cff6eb07
    .xword 0xbff0000000000000, 0xbfef6297cff6eb07, 0xbfed906bcf310028, 0xbfea9b66290e4816
    .xword 0xbfe6a09e6681151e, 0xbfe1c73b39abb717, 0xbfd87de2a6b841fa, 0xbfc8f8b83c60c831

// Tag names
st_svg:
    .ascii "svg"
st_g:
    .byte 0x67
st_a:
    .byte 0x61
st_rect:
    .ascii "rect"
st_circle:
    .ascii "circle"
st_ellipse:
    .ascii "ellipse"
st_line:
    .ascii "line"
st_polyline:
    .ascii "polyline"
st_polygon:
    .ascii "polygon"
st_path:
    .ascii "path"
st_text:
    .ascii "text"
st_use:
    .ascii "use"
st_defs:
    .ascii "defs"
st_style:
    .ascii "style"
st_clippath:
    .ascii "clipPath"
st_mask:
    .ascii "mask"
st_symbol:
    .ascii "symbol"
st_title:
    .ascii "title"
st_desc:
    .ascii "desc"
st_metadata:
    .ascii "metadata"
st_lingrad:
    .ascii "linearGradient"
st_radgrad:
    .ascii "radialGradient"
st_filter:
    .ascii "filter"
st_pattern:
    .ascii "pattern"
st_script:
    .ascii "script"
st_marker:
    .ascii "marker"

// Attribute names
sa_width:
    .ascii "width"
sa_height:
    .ascii "height"
sa_viewbox:
    .ascii "viewBox"
sa_par:
    .ascii "preserveAspectRatio"
sa_color:
    .ascii "color"
sa_fill:
    .ascii "fill"
sa_fill_rule:
    .ascii "fill-rule"
sa_stroke:
    .ascii "stroke"
sa_stroke_w:
    .ascii "stroke-width"
sa_opacity:
    .ascii "opacity"
sa_fill_op:
    .ascii "fill-opacity"
sa_stroke_op:
    .ascii "stroke-opacity"
sa_transform:
    .ascii "transform"
sa_style:
    .ascii "style"
sa_id:
    .ascii "id"
sa_href:
    .ascii "href"
sa_xlink_href:
    .ascii "xlink:href"
sa_x:
    .byte 0x78
sa_y:
    .byte 0x79
sa_rx:
    .ascii "rx"
sa_ry:
    .ascii "ry"
sa_cx:
    .ascii "cx"
sa_cy:
    .ascii "cy"
sa_r:
    .byte 0x72
sa_x1:
    .ascii "x1"
sa_y1:
    .ascii "y1"
sa_x2:
    .ascii "x2"
sa_y2:
    .ascii "y2"
sa_points:
    .ascii "points"
sa_d:
    .byte 0x64
sa_font_size:
    .ascii "font-size"

// Keyword values
sv_none:
    .ascii "none"
sv_transparent:
    .ascii "transparent"
sv_currentcolor:
    .ascii "currentColor"
sv_evenodd:
    .ascii "evenodd"
sv_nonzero:
    .ascii "nonzero"
sv_rgb:
    .ascii "rgb("
sv_rgba:
    .ascii "rgba("
sv_translate:
    .ascii "translate("
sv_translatex:
    .ascii "translateX("
sv_translatey:
    .ascii "translateY("
sv_scale:
    .ascii "scale("
sv_scalex:
    .ascii "scaleX("
sv_scaley:
    .ascii "scaleY("
sv_rotate:
    .ascii "rotate("
sv_matrix:
    .ascii "matrix("
sv_skewx:
    .ascii "skewX("
sv_skewy:
    .ascii "skewY("

// Unit suffixes
su_px:
    .ascii "px"
su_em:
    .ascii "em"
su_rem:
    .ascii "rem"
su_pt:
    .ascii "pt"
su_pc:
    .ascii "pc"
su_in:
    .ascii "in"
su_cm:
    .ascii "cm"
su_mm:
    .ascii "mm"

// Named SVG colors
sc_black:
    .ascii "black"
sc_white:
    .ascii "white"
sc_red:
    .ascii "red"
sc_green:
    .ascii "green"
sc_blue:
    .ascii "blue"
sc_yellow:
    .ascii "yellow"
sc_cyan:
    .ascii "cyan"
sc_aqua:
    .ascii "aqua"
sc_magenta:
    .ascii "magenta"
sc_fuchsia:
    .ascii "fuchsia"
sc_orange:
    .ascii "orange"
sc_purple:
    .ascii "purple"
sc_gray:
    .ascii "gray"
sc_grey:
    .ascii "grey"
sc_pink:
    .ascii "pink"
sc_gold:
    .ascii "gold"
sc_navy:
    .ascii "navy"
sc_teal:
    .ascii "teal"
sc_lime:
    .ascii "lime"
sc_silver:
    .ascii "silver"
sc_maroon:
    .ascii "maroon"
sc_olive:
    .ascii "olive"
sc_indigo:
    .ascii "indigo"
sc_coral:
    .ascii "coral"
sc_crimson:
    .ascii "crimson"
sc_steelblue:
    .ascii "steelblue"
sc_dodgerblue:
    .ascii "dodgerblue"
sc_tomato:
    .ascii "tomato"
sc_forestgreen:
    .ascii "forestgreen"
sc_lightgray:
    .ascii "lightgray"
sc_lightgrey:
    .ascii "lightgrey"
sc_darkgray:
    .ascii "darkgray"
sc_darkgrey:
    .ascii "darkgrey"
sc_dimgray:
    .ascii "dimgray"
sc_dimgrey:
    .ascii "dimgrey"
sc_brown:
    .ascii "brown"
sc_violet:
    .ascii "violet"
sc_skyblue:
    .ascii "skyblue"
sc_royalblue:
    .ascii "royalblue"
sc_slategray:
    .ascii "slategray"
sc_rebeccapurple:
    .ascii "rebeccapurple"
sc_darkblue:
    .ascii "darkblue"
sc_darkgreen:
    .ascii "darkgreen"
sc_darkred:
    .ascii "darkred"
sc_lightblue:
    .ascii "lightblue"
sc_lightgreen:
    .ascii "lightgreen"
sc_whitesmoke:
    .ascii "whitesmoke"

.balign 8
svg_named_colors:
    .xword sc_black
    .word 0xff000000, 5
    .xword sc_white
    .word 0xffffffff, 5
    .xword sc_red
    .word 0xffff0000, 3
    .xword sc_green
    .word 0xff008000, 5
    .xword sc_blue
    .word 0xff0000ff, 4
    .xword sc_yellow
    .word 0xffffff00, 6
    .xword sc_cyan
    .word 0xff00ffff, 4
    .xword sc_aqua
    .word 0xff00ffff, 4
    .xword sc_magenta
    .word 0xffff00ff, 7
    .xword sc_fuchsia
    .word 0xffff00ff, 7
    .xword sc_orange
    .word 0xffffa500, 6
    .xword sc_purple
    .word 0xff800080, 6
    .xword sc_gray
    .word 0xff808080, 4
    .xword sc_grey
    .word 0xff808080, 4
    .xword sc_pink
    .word 0xffffc0cb, 4
    .xword sc_gold
    .word 0xffffd700, 4
    .xword sc_navy
    .word 0xff000080, 4
    .xword sc_teal
    .word 0xff008080, 4
    .xword sc_lime
    .word 0xff00ff00, 4
    .xword sc_silver
    .word 0xffc0c0c0, 6
    .xword sc_maroon
    .word 0xff800000, 6
    .xword sc_olive
    .word 0xff808000, 5
    .xword sc_indigo
    .word 0xff4b0082, 6
    .xword sc_coral
    .word 0xffff7f50, 5
    .xword sc_crimson
    .word 0xffdc143c, 7
    .xword sc_steelblue
    .word 0xff4682b4, 9
    .xword sc_dodgerblue
    .word 0xff1e90ff, 10
    .xword sc_tomato
    .word 0xffff6347, 6
    .xword sc_forestgreen
    .word 0xff228b22, 11
    .xword sc_lightgray
    .word 0xffd3d3d3, 9
    .xword sc_lightgrey
    .word 0xffd3d3d3, 9
    .xword sc_darkgray
    .word 0xffa9a9a9, 8
    .xword sc_darkgrey
    .word 0xffa9a9a9, 8
    .xword sc_dimgray
    .word 0xff696969, 7
    .xword sc_dimgrey
    .word 0xff696969, 7
    .xword sc_brown
    .word 0xffa52a2a, 5
    .xword sc_violet
    .word 0xffee82ee, 6
    .xword sc_skyblue
    .word 0xff87ceeb, 7
    .xword sc_royalblue
    .word 0xff4169e1, 9
    .xword sc_slategray
    .word 0xff708090, 9
    .xword sc_rebeccapurple
    .word 0xff663399, 13
    .xword sc_darkblue
    .word 0xff00008b, 8
    .xword sc_darkgreen
    .word 0xff006400, 9
    .xword sc_darkred
    .word 0xff8b0000, 7
    .xword sc_lightblue
    .word 0xffadd8e6, 9
    .xword sc_lightgreen
    .word 0xff90ee90, 10
    .xword sc_whitesmoke
    .word 0xfff5f5f5, 10

// Skip-tag table: (ptr, len) pairs (16 bytes each)
.balign 8
svg_skip_tags:
    .xword st_defs, 4
    .xword st_style, 5
    .xword st_clippath, 8
    .xword st_mask, 4
    .xword st_symbol, 6
    .xword st_title, 5
    .xword st_desc, 4
    .xword st_metadata, 8
    .xword st_lingrad, 14
    .xword st_radgrad, 14
    .xword st_filter, 6
    .xword st_pattern, 7
    .xword st_script, 6
    .xword st_marker, 6

.section .bss, "aw", %nobits
.balign 16
.balign 8
g_svg_pixels:
    .skip 8
g_svg_scratch:
    .skip 8
g_svg_cur_doc:
    .skip 8
g_svg_xml_ptr:
    .skip 8
g_svg_xml_len:
    .skip 8
g_svg_em_px:
    .skip 8
g_svg_w:
    .skip 4
g_svg_h:
    .skip 4
g_svg_root_has_vb:
    .skip 4
g_svg_edge_cnt:
    .skip 4
g_svg_seg_cnt:
    .skip 4
g_svg_sp:
    .skip 4
g_svg_skip_dep:
    .skip 4
g_svg_use_dep:
    .skip 4
g_svg_elem_budget:
    .skip 4
g_svg_init_cc:
    .skip 4
g_svg_css_w:
    .skip 4
g_svg_css_h:
    .skip 4
g_svg_css_h_auto:
    .skip 4
g_svg_attr_cnt:
    .skip 4
.balign 16
g_svg_stack:
    .skip 2048
g_svg_attrs:
    .skip 1024

.section .text, "ax", %progbits
.balign 16

.global svg_decode_xml
.global svg_render_dom_node

// ============================================================================
// Internal: _svg_deg_to_rad(xmm0=deg) -> xmm0=rad in (-2*pi, 2*pi)
// NaN/Inf-safe angle reduction modulo 360 degrees.
// ============================================================================
_svg_deg_to_rad:
    fcmp d0, d0
    b.vs _svg_deg_to_rad.zero
    mov v1.16b, v0.16b
    adrp x16, svg_sign_mask
    ldr q16, [x16, :lo12:svg_sign_mask]
    and v1.16b, v1.16b, v16.16b
    adrp x16, svg_d1e9
    ldr d16, [x16, :lo12:svg_d1e9]
    fcmp d1, d16
    b.gt _svg_deg_to_rad.zero
    mov v1.16b, v0.16b
    adrp x16, svg_d360
    ldr d16, [x16, :lo12:svg_d360]
    fdiv d1, d1, d16
    fmov x12, d1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d1
    tbnz w12, #31, .Lt1
    mov x8, #0x8000000000000000
.Lt1:
    scvtf d1, x8
    adrp x16, svg_d360
    ldr d16, [x16, :lo12:svg_d360]
    fmul d1, d1, d16
    fsub d0, d0, d1
    adrp x16, svg_ddeg2rad
    ldr d16, [x16, :lo12:svg_ddeg2rad]
    fmul d0, d0, d16
    return
_svg_deg_to_rad.zero:
    movi v0.2d, #0
    return

// ============================================================================
// Internal: _svg_sincos(xmm0=radians) -> xmm0=sin, xmm1=cos
// Hardware x87 fsincos with NaN/range safety.
// ============================================================================
_svg_sincos:
    fcmp d0, d0
    b.vs _svg_sincos.zero
    mov v1.16b, v0.16b
    adrp x16, svg_sign_mask
    ldr q16, [x16, :lo12:svg_sign_mask]
    and v1.16b, v1.16b, v16.16b
    adrp x16, svg_d1e9
    ldr d16, [x16, :lo12:svg_d1e9]
    fcmp d1, d16
    b.gt _svg_sincos.zero
    sub x28, x28, #24
    str d0, [x28]
    ldr d20, [x28]
    fmov d16, d20
    bl __sincos
    fmov d20, d16
    fmov d21, d17
    str d21, [x28, #8]    // cos (ST0)
    str d20, [x28]    // sin (ST1)
    ldr d0, [x28]
    ldr d1, [x28, #8]
    add x28, x28, #24
    return
_svg_sincos.zero:
    movi v0.2d, #0
    adrp x16, svg_d1
    ldr d1, [x16, :lo12:svg_d1]
    return

// ============================================================================
// Internal: _svg_atan2(xmm0=y, xmm1=x) -> xmm0=atan2(y, x)
// Hardware x87 fpatan.
// ============================================================================
_svg_atan2:
    fcmp d0, d0
    b.vs _svg_atan2.zero
    fcmp d1, d1
    b.vs _svg_atan2.zero
    sub x28, x28, #24
    str d0, [x28]    // y
    str d1, [x28, #8]    // x
    ldr d20, [x28]    // ST0 = y
    ldr d21, [x28, #8]    // ST0 = x, ST1 = y
    fmov d16, d20    // ST0 = atan2(y, x)
    fmov d17, d21
    bl __atan2
    fmov d20, d16
    str d20, [x28]
    ldr d0, [x28]
    add x28, x28, #24
    return
_svg_atan2.zero:
    movi v0.2d, #0
    return

// ============================================================================
// Internal: _svg_parse_double(rdi=ptr, rsi=len, rdx=out_consumed_ptr) -> xmm0
// Tight SVG number tokenizer: handles optional ws/comma, leading dot (.5),
// consecutive decimals (.5.25 -> 0.5, 0.25), sign-delimited numbers (10-5),
// scientific notation (1e-5), and safe overflow clamping to [-1e9, 1e9].
// Returns consumed bytes in *rdx (0 if no number found).
// ============================================================================
_svg_parse_double:
    movi v0.2d, #0
    mov w4, #0    // pos = 0
_svg_parse_double.skip:
    cmp x4, x1
    b.hs _svg_parse_double.no_num
    ldrb w8, [x0, x4]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_parse_double.s_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq _svg_parse_double.s_inc
    b _svg_parse_double.chk_sign
_svg_parse_double.s_inc:
    add x4, x4, #1
    b _svg_parse_double.skip

_svg_parse_double.chk_sign:
    mov w5, #0    // neg = 0
    and w14, w8, #0xff
    cmp w14, #45
    b.ne _svg_parse_double.chk_plus
    mov w5, #1
    add x4, x4, #1
    b _svg_parse_double.digits
_svg_parse_double.chk_plus:
    and w14, w8, #0xff
    cmp w14, #43
    b.ne _svg_parse_double.digits
    add x4, x4, #1

_svg_parse_double.digits:
    mov w9, #0    // got_digit = 0
    adrp x16, svg_d10
    ldr d1, [x16, :lo12:svg_d10]
    adrp x16, svg_d1e15
    ldr d4, [x16, :lo12:svg_d1e15]
_svg_parse_double.int_loop:
    cmp x4, x1
    b.hs _svg_parse_double.finish
    ldrb w8, [x0, x4]
    sub w8, w8, #48
    cmp w8, #9
    b.hi _svg_parse_double.chk_dot
    fcmp d0, d4
    b.ge _svg_parse_double.int_skip_mul
    fmul d0, d0, d1
    scvtf d2, w8
    fadd d0, d0, d2
_svg_parse_double.int_skip_mul:
    mov w9, #1
    add x4, x4, #1
    b _svg_parse_double.int_loop

_svg_parse_double.chk_dot:
    ldrb w14, [x0, x4]
    cmp w14, #46
    b.ne _svg_parse_double.chk_exp
    add x4, x4, #1
    adrp x16, svg_d01    // scale = 0.1
    ldr d3, [x16, :lo12:svg_d01]
    mov w3, #0    // frac_digits = 0
_svg_parse_double.frac_loop:
    cmp x4, x1
    b.hs _svg_parse_double.finish
    ldrb w8, [x0, x4]
    sub w8, w8, #48
    cmp w8, #9
    b.hi _svg_parse_double.chk_exp
    cmp w3, #18
    b.hs _svg_parse_double.frac_skip
    scvtf d2, w8
    fmul d2, d2, d3
    fadd d0, d0, d2
    adrp x16, svg_d01
    ldr d16, [x16, :lo12:svg_d01]
    fmul d3, d3, d16
    add w3, w3, #1
_svg_parse_double.frac_skip:
    mov w9, #1
    add x4, x4, #1
    b _svg_parse_double.frac_loop

_svg_parse_double.chk_exp:
    cbz w9, _svg_parse_double.no_num
    cmp x4, x1
    b.hs _svg_parse_double.finish
    ldrb w8, [x0, x4]
    and w14, w8, #0xff
    cmp w14, #101
    b.eq _svg_parse_double.try_exp
    and w14, w8, #0xff
    cmp w14, #69
    b.ne _svg_parse_double.finish
_svg_parse_double.try_exp:
// Only consume e/E if followed by [+-]?[0-9]
    mov x10, x4    // save pos before 'e'
    add x4, x4, #1
    mov w3, #0    // exp_neg = 0 (stored in bit 31)
    cmp x4, x1
    b.hs _svg_parse_double.exp_revert
    ldrb w8, [x0, x4]
    and w14, w8, #0xff
    cmp w14, #45
    b.ne _svg_parse_double.ep_p
    mov w3, #1
    add x4, x4, #1
    b _svg_parse_double.ep_chk_dig
_svg_parse_double.ep_p:
    and w14, w8, #0xff
    cmp w14, #43
    b.ne _svg_parse_double.ep_chk_dig
    add x4, x4, #1
_svg_parse_double.ep_chk_dig:
    cmp x4, x1
    b.hs _svg_parse_double.exp_revert
    ldrb w8, [x0, x4]
    sub w8, w8, #48
    cmp w8, #9
    b.hi _svg_parse_double.exp_revert
// Valid exponent digits follow
    str x3, [x28, #-8]!    // save exp_neg
    mov w3, #0    // exp_val = 0
_svg_parse_double.ep_loop:
    cmp x4, x1
    b.hs _svg_parse_double.ep_apply
    ldrb w8, [x0, x4]
    sub w8, w8, #48
    cmp w8, #9
    b.hi _svg_parse_double.ep_apply
    cmp w3, #100
    b.ge _svg_parse_double.ep_skip
    mov w13, #10
    mul w3, w3, w13
    add w3, w3, w8
_svg_parse_double.ep_skip:
    add x4, x4, #1
    b _svg_parse_double.ep_loop
_svg_parse_double.ep_apply:
    ldr x10, [x28], #8    // r11 = exp_neg
    cbz w3, _svg_parse_double.finish
    cbnz w10, _svg_parse_double.ep_div
    cmp w3, #20
    b.le _svg_parse_double.ep_mul
    adrp x16, svg_d1e9
    ldr d0, [x16, :lo12:svg_d1e9]
    b _svg_parse_double.finish
_svg_parse_double.ep_mul:
    adrp x16, svg_d10
    ldr d16, [x16, :lo12:svg_d10]
    fmul d0, d0, d16
    subs w3, w3, #1
    b.ne _svg_parse_double.ep_mul
    b _svg_parse_double.finish
_svg_parse_double.ep_div:
    cmp w3, #30
    b.le _svg_parse_double.ep_div_loop
    movi v0.2d, #0
    b _svg_parse_double.finish
_svg_parse_double.ep_div_loop:
    adrp x16, svg_d01
    ldr d16, [x16, :lo12:svg_d01]
    fmul d0, d0, d16
    subs w3, w3, #1
    b.ne _svg_parse_double.ep_div_loop
    b _svg_parse_double.finish
_svg_parse_double.exp_revert:
    mov x4, x10

_svg_parse_double.finish:
    cbz w9, _svg_parse_double.no_num
// Clamp magnitude to 1e9 for safe int/bbox math
    adrp x16, svg_d1e9
    ldr d16, [x16, :lo12:svg_d1e9]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    cbz w5, _svg_parse_double.ret_ok
    movi v2.2d, #0
    fsub d2, d2, d0
    mov v0.16b, v2.16b
_svg_parse_double.ret_ok:
    cbz x2, _svg_parse_double.ret_now
    str x4, [x2]
_svg_parse_double.ret_now:
    return
_svg_parse_double.no_num:
    movi v0.2d, #0
    cbz x2, _svg_parse_double.ret_now
    str xzr, [x2]
    return

// ============================================================================
// Internal: _svg_parse_arc_flag(rdi=ptr, rsi=len, rdx=out_consumed_ptr) -> eax
// Parses a single SVG arc boolean flag ('0' or '1') after optional ws/commas.
// Handles compact flags with no separator (e.g., "015" -> 0, 1, then 5).
// Returns 0 or 1 on success, -1 on failure.
// ============================================================================
_svg_parse_arc_flag:
    mov w4, #0
_svg_parse_arc_flag.skip:
    cmp x4, x1
    b.hs _svg_parse_arc_flag.fail
    ldrb w8, [x0, x4]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_parse_arc_flag.inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq _svg_parse_arc_flag.inc
    and w14, w8, #0xff
    cmp w14, #48
    b.eq _svg_parse_arc_flag.got0
    and w14, w8, #0xff
    cmp w14, #49
    b.eq _svg_parse_arc_flag.got1
    b _svg_parse_arc_flag.fail
_svg_parse_arc_flag.inc:
    add x4, x4, #1
    b _svg_parse_arc_flag.skip
_svg_parse_arc_flag.got0:
    add x4, x4, #1
    cbz x2, _svg_parse_arc_flag.r0
    str x4, [x2]
_svg_parse_arc_flag.r0:
    mov w8, #0
    return
_svg_parse_arc_flag.got1:
    add x4, x4, #1
    cbz x2, _svg_parse_arc_flag.r1
    str x4, [x2]
_svg_parse_arc_flag.r1:
    mov w8, #1
    return
_svg_parse_arc_flag.fail:
    cbz x2, _svg_parse_arc_flag.rf
    str xzr, [x2]
_svg_parse_arc_flag.rf:
    mov w8, #-1
    return

// ============================================================================
// Internal: _svg_parse_length(rdi=ptr, rsi=len, xmm0=em_px) -> xmm0 (px or 0.0)
// Parses SVG/CSS length with px/em/rem/pt/pc/in/cm/mm; returns 0.0 for '%' or err.
// ============================================================================
_svg_parse_length:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    str d0, [x28, #16]    // em_px
    mov x21, x0
    mov x22, x1
    mov x2, x28
    call _svg_parse_double
    ldr x19, [x28]
    cbz x19, _svg_parse_length.zero
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_parse_length.zero
    str d0, [x28, #8]    // val

// Skip whitespace before unit suffix
_svg_parse_length.ws:
    cmp x19, x22
    b.hs _svg_parse_length.ret_val
    ldrb w14, [x21, x19]
    cmp w14, #32
    b.hi _svg_parse_length.chk_unit
    add x19, x19, #1
    b _svg_parse_length.ws

_svg_parse_length.chk_unit:
    mov x8, x22
    sub x8, x8, x19
    ldrb w14, [x21, x19]
    cmp w14, #37
    b.eq _svg_parse_length.zero

    cmp x8, #3
    b.lo _svg_parse_length.u2
    add x0, x21, x19
    adrp x1, su_rem
    add x1, x1, :lo12:su_rem
    mov w2, #3
    call str_casecmp
    cbz x8, _svg_parse_length.do_rem
    mov x8, x22
    sub x8, x8, x19
_svg_parse_length.u2:
    cmp x8, #2
    b.lo _svg_parse_length.ret_val
    add x0, x21, x19
    adrp x1, su_em
    add x1, x1, :lo12:su_em
    mov w2, #2
    call str_casecmp
    cbz x8, _svg_parse_length.do_em
    add x0, x21, x19
    adrp x1, su_pt
    add x1, x1, :lo12:su_pt
    mov w2, #2
    call str_casecmp
    cbz x8, _svg_parse_length.do_pt
    add x0, x21, x19
    adrp x1, su_pc
    add x1, x1, :lo12:su_pc
    mov w2, #2
    call str_casecmp
    cbz x8, _svg_parse_length.do_rem
    add x0, x21, x19
    adrp x1, su_in
    add x1, x1, :lo12:su_in
    mov w2, #2
    call str_casecmp
    cbz x8, _svg_parse_length.do_in
    add x0, x21, x19
    adrp x1, su_cm
    add x1, x1, :lo12:su_cm
    mov w2, #2
    call str_casecmp
    cbz x8, _svg_parse_length.do_cm
    add x0, x21, x19
    adrp x1, su_mm
    add x1, x1, :lo12:su_mm
    mov w2, #2
    call str_casecmp
    cbz x8, _svg_parse_length.do_mm
    b _svg_parse_length.ret_val

_svg_parse_length.do_em:
    ldr d0, [x28, #8]
    ldr d16, [x28, #16]
    fmul d0, d0, d16
    b _svg_parse_length.done
_svg_parse_length.do_rem:
    ldr d0, [x28, #8]
    adrp x16, svg_d16
    ldr d16, [x16, :lo12:svg_d16]
    fmul d0, d0, d16
    b _svg_parse_length.done
_svg_parse_length.do_pt:
    ldr d0, [x28, #8]
    adrp x16, svg_dpt2px
    ldr d16, [x16, :lo12:svg_dpt2px]
    fmul d0, d0, d16
    b _svg_parse_length.done
_svg_parse_length.do_in:
    ldr d0, [x28, #8]
    adrp x16, svg_din2px
    ldr d16, [x16, :lo12:svg_din2px]
    fmul d0, d0, d16
    b _svg_parse_length.done
_svg_parse_length.do_cm:
    ldr d0, [x28, #8]
    adrp x16, svg_dcm2px
    ldr d16, [x16, :lo12:svg_dcm2px]
    fmul d0, d0, d16
    b _svg_parse_length.done
_svg_parse_length.do_mm:
    ldr d0, [x28, #8]
    adrp x16, svg_dmm2px
    ldr d16, [x16, :lo12:svg_dmm2px]
    fmul d0, d0, d16
    b _svg_parse_length.done
_svg_parse_length.ret_val:
    ldr d0, [x28, #8]
    b _svg_parse_length.done
_svg_parse_length.zero:
    movi v0.2d, #0
_svg_parse_length.done:
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_hex_nib(al) -> eax (0..15 or -1)
// ============================================================================
_svg_hex_nib:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo _svg_hex_nib.bad
    and w14, w8, #0xff
    cmp w14, #57
    b.ls _svg_hex_nib.d
    and w14, w8, #0xff
    cmp w14, #97
    b.lo _svg_hex_nib.u
    and w14, w8, #0xff
    cmp w14, #102
    b.hi _svg_hex_nib.bad
    and w8, w8, #0xff
    sub w8, w8, #87
    return
_svg_hex_nib.u:
    and w14, w8, #0xff
    cmp w14, #65
    b.lo _svg_hex_nib.bad
    and w14, w8, #0xff
    cmp w14, #70
    b.hi _svg_hex_nib.bad
    and w8, w8, #0xff
    sub w8, w8, #55
    return
_svg_hex_nib.d:
    and w8, w8, #0xff
    sub w8, w8, #48
    return
_svg_hex_nib.bad:
    mov w8, #-1
    return

// ============================================================================
// Internal: _svg_parse_color(rdi=ptr, rsi=len, rdx=out_argb) -> eax
//   Returns: 1=concrete color, 2=none/transparent, 3=currentColor, 0=fail
// ============================================================================
_svg_parse_color:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x2

// Trim whitespace
_svg_parse_color.tl:
    cbz x1, _svg_parse_color.fail
    ldrb w14, [x0]
    cmp w14, #32
    b.hi _svg_parse_color.tr
    add x0, x0, #1
    sub x1, x1, #1
    b _svg_parse_color.tl
_svg_parse_color.tr:
    cbz x1, _svg_parse_color.fail
    add x16, x0, x1
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi _svg_parse_color.trimmed
    sub x1, x1, #1
    b _svg_parse_color.tr
_svg_parse_color.trimmed:
    mov x21, x0
    mov x22, x1

// Check "none" / "transparent" / "currentColor"
    mov x0, x21
    mov x1, x22
    adrp x2, sv_none
    add x2, x2, :lo12:sv_none
    mov w3, #4
    call str_eq_ci
    cbnz w8, _svg_parse_color.ret_none
    mov x0, x21
    mov x1, x22
    adrp x2, sv_transparent
    add x2, x2, :lo12:sv_transparent
    mov w3, #11
    call str_eq_ci
    cbnz w8, _svg_parse_color.ret_none
    mov x0, x21
    mov x1, x22
    adrp x2, sv_currentcolor
    add x2, x2, :lo12:sv_currentcolor
    mov w3, #12
    call str_eq_ci
    cbnz w8, _svg_parse_color.ret_cc

    ldrb w14, [x21]
    cmp w14, #35
    b.eq _svg_parse_color.hex

// Check rgb( or rgba(
    cmp x22, #6
    b.lo _svg_parse_color.named
    mov x0, x21
    adrp x1, sv_rgb
    add x1, x1, :lo12:sv_rgb
    mov w2, #4
    call str_casecmp
    cbz x8, _svg_parse_color.do_rgb
    mov x0, x21
    adrp x1, sv_rgba
    add x1, x1, :lo12:sv_rgba
    mov w2, #5
    call str_casecmp
    cbz x8, _svg_parse_color.do_rgba
    b _svg_parse_color.named

_svg_parse_color.hex:
    cmp x22, #4
    b.eq _svg_parse_color.hex3
    cmp x22, #5
    b.eq _svg_parse_color.hex4
    cmp x22, #7
    b.eq _svg_parse_color.hex6
    cmp x22, #9
    b.eq _svg_parse_color.hex8
    b _svg_parse_color.fail

_svg_parse_color.hex3:
    ldrb w14, [x21, #1]
    bfi x8, x14, #0, #8
    call _svg_hex_nib
    cmp w8, #0
    b.mi _svg_parse_color.fail
    mov w13, #17
    mul w23, w8, w13
    ldrb w14, [x21, #2]
    bfi x8, x14, #0, #8
    call _svg_hex_nib
    cmp w8, #0
    b.mi _svg_parse_color.fail
    mov w13, #17
    mul w24, w8, w13
    ldrb w14, [x21, #3]
    bfi x8, x14, #0, #8
    call _svg_hex_nib
    cmp w8, #0
    b.mi _svg_parse_color.fail
    mov w13, #17
    mul w8, w8, w13
    lsl w23, w23, #16
    lsl w24, w24, #8
    orr w8, w8, w23
    orr w8, w8, w24
    orr w8, w8, #0xff000000
    b _svg_parse_color.ok

_svg_parse_color.hex4:
    ldrb w14, [x21, #4]
    bfi x8, x14, #0, #8
    call _svg_hex_nib
    cmp w8, #0
    b.mi _svg_parse_color.fail
    mov w13, #17
    mul w3, w8, w13
    cbz w3, _svg_parse_color.ret_none
    lsl w3, w3, #24
    str w3, [x28, #16]
    ldrb w14, [x21, #1]
    bfi x8, x14, #0, #8
    call _svg_hex_nib
    cmp w8, #0
    b.mi _svg_parse_color.fail
    mov w13, #17
    mul w23, w8, w13
    ldrb w14, [x21, #2]
    bfi x8, x14, #0, #8
    call _svg_hex_nib
    cmp w8, #0
    b.mi _svg_parse_color.fail
    mov w13, #17
    mul w24, w8, w13
    ldrb w14, [x21, #3]
    bfi x8, x14, #0, #8
    call _svg_hex_nib
    cmp w8, #0
    b.mi _svg_parse_color.fail
    mov w13, #17
    mul w8, w8, w13
    lsl w23, w23, #16
    lsl w24, w24, #8
    orr w8, w8, w23
    orr w8, w8, w24
    ldr w15, [x28, #16]
    orr w8, w8, w15
    b _svg_parse_color.ok

_svg_parse_color.hex6:
    mov w3, #0
    mov w23, #0
_svg_parse_color.h6:
    cmp w3, #6
    b.hs _svg_parse_color.h6_ok
    add x16, x21, x3
    ldrb w14, [x16, #1]
    bfi x8, x14, #0, #8
    call _svg_hex_nib
    cmp w8, #0
    b.mi _svg_parse_color.fail
    lsl w23, w23, #4
    orr w23, w23, w8
    add w3, w3, #1
    b _svg_parse_color.h6
_svg_parse_color.h6_ok:
    mov w8, w23
    orr w8, w8, #0xff000000
    b _svg_parse_color.ok

_svg_parse_color.hex8:
    mov w3, #0
    mov w23, #0
_svg_parse_color.h8:
    cmp w3, #8
    b.hs _svg_parse_color.h8_ok
    add x16, x21, x3
    ldrb w14, [x16, #1]
    bfi x8, x14, #0, #8
    call _svg_hex_nib
    cmp w8, #0
    b.mi _svg_parse_color.fail
    lsl w23, w23, #4
    orr w23, w23, w8
    add w3, w3, #1
    b _svg_parse_color.h8
_svg_parse_color.h8_ok:
// r14d = RRGGBBAA -> convert to AARRGGBB
    mov w8, w23
    and w8, w8, #0xff
    cbz w8, _svg_parse_color.ret_none
    lsl w8, w8, #24
    lsr w23, w23, #8
    orr w8, w8, w23
    b _svg_parse_color.ok

_svg_parse_color.do_rgb:
    mov w23, #4
    mov w14, #255    // alpha = 255
    str w14, [x28, #16]
    b _svg_parse_color.rgb_go
_svg_parse_color.do_rgba:
    mov w23, #5
    mov w14, #255
    str w14, [x28, #16]
_svg_parse_color.rgb_go:
    mov w24, #0
_svg_parse_color.rgb_loop:
    cmp w24, #3
    b.hs _svg_parse_color.rgb_opt_a
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    add x2, x28, #24
    call _svg_parse_double
    ldr x8, [x28, #24]
    cbz x8, _svg_parse_color.fail
    add x23, x23, x8
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt2
    mov w8, #0x80000000
.Lt2:
    cmp w8, #0
    b.pl _svg_parse_color.rc_hi
    mov w8, #0
_svg_parse_color.rc_hi:
    cmp w8, #255
    b.le _svg_parse_color.rc_st
    mov w8, #255
_svg_parse_color.rc_st:
    str w8, [x28, x24, lsl #2]
    add w24, w24, #1
    b _svg_parse_color.rgb_loop

_svg_parse_color.rgb_opt_a:
// Skip optional '/' separator (CSS Color 4 rgb(r g b / a))
_svg_parse_color.rgb_sep:
    cmp x23, x22
    b.hs _svg_parse_color.rgb_pack
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_parse_color.rs_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq _svg_parse_color.rs_inc
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_parse_color.rs_inc
    b _svg_parse_color.rgb_a_parse
_svg_parse_color.rs_inc:
    add x23, x23, #1
    b _svg_parse_color.rgb_sep
_svg_parse_color.rgb_a_parse:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    add x2, x28, #24
    call _svg_parse_double
    ldr x14, [x28, #24]
    cbz x14, _svg_parse_color.rgb_pack
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    adrp x16, svg_d1
    ldr d16, [x16, :lo12:svg_d1]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    adrp x16, svg_d255
    ldr d16, [x16, :lo12:svg_d255]
    fmul d0, d0, d16
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt3
    mov w8, #0x80000000
.Lt3:
    cmp w8, #0
    b.le _svg_parse_color.ret_none
    cmp w8, #255
    b.le _svg_parse_color.ra_ok
    mov w8, #255
_svg_parse_color.ra_ok:
    str w8, [x28, #16]

_svg_parse_color.rgb_pack:
    ldr w8, [x28, #16]
    lsl w8, w8, #24
    ldr w3, [x28]
    lsl w3, w3, #16
    orr w8, w8, w3
    ldr w3, [x28, #4]
    lsl w3, w3, #8
    orr w8, w8, w3
    ldr w15, [x28, #8]
    orr w8, w8, w15
    b _svg_parse_color.ok

_svg_parse_color.named:
    mov w23, #0
    adrp x24, svg_named_colors
    add x24, x24, :lo12:svg_named_colors
_svg_parse_color.nloop:
    cmp w23, #47    // cmp r14d, SVG_NAMED_COUNT
    b.hs _svg_parse_color.fail
    mov x8, x23
    lsl x8, x8, #4
    add x16, x24, x8
    ldr w3, [x16, #12]
    cmp x3, x22
    b.ne _svg_parse_color.nnext
    mov x0, x21
    ldr x1, [x24, x8]
    mov x2, x22
    call str_casecmp
    cbz x8, _svg_parse_color.nhit
_svg_parse_color.nnext:
    add w23, w23, #1
    b _svg_parse_color.nloop
_svg_parse_color.nhit:
    mov x8, x23
    lsl x8, x8, #4
    add x16, x24, x8
    ldr w8, [x16, #8]
    b _svg_parse_color.ok

_svg_parse_color.ok:
    cbz x19, _svg_parse_color.ok1
    str w8, [x19]
_svg_parse_color.ok1:
    mov w8, #1
    b _svg_parse_color.ret
_svg_parse_color.ret_none:
    mov w8, #2
    b _svg_parse_color.ret
_svg_parse_color.ret_cc:
    mov w8, #3
    b _svg_parse_color.ret
_svg_parse_color.fail:
    mov w8, #0
_svg_parse_color.ret:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_blend_pixel(edi=x, esi=y, edx=rgb_argb, ecx=alpha_0_255)
// Porter-Duff source-over alpha blend onto g_svg_pixels[y*w + x].
// ============================================================================
_svg_blend_pixel:
    cmp w0, #0
    b.mi _svg_blend_pixel.done
    adrp x16, g_svg_w
    ldr w15, [x16, :lo12:g_svg_w]
    cmp w0, w15
    b.ge _svg_blend_pixel.done
    cmp w1, #0
    b.mi _svg_blend_pixel.done
    adrp x16, g_svg_h
    ldr w15, [x16, :lo12:g_svg_h]
    cmp w1, w15
    b.ge _svg_blend_pixel.done
    cmp w3, #0
    b.le _svg_blend_pixel.done
    cmp w3, #255
    b.le _svg_blend_pixel.a_ok
    mov w3, #255
_svg_blend_pixel.a_ok:
    mov w8, w1
    adrp x16, g_svg_w
    ldr w14, [x16, :lo12:g_svg_w]
    mul w8, w14, w8
    add w8, w8, w0
    adrp x16, g_svg_pixels
    ldr x4, [x16, :lo12:g_svg_pixels]
    add x4, x4, x8, lsl #2

    cmp w3, #255
    b.ne _svg_blend_pixel.blend
    orr w2, w2, #0xff000000
    str w2, [x4]
    return

_svg_blend_pixel.blend:
    ldr w5, [x4]    // dst BGRA
    mov w9, w5
    lsr w9, w9, #24    // dst_a
    cbnz w9, _svg_blend_pixel.blend_over
// Destination is fully transparent: store straight RGBA with alpha=ecx
    mov w8, w2
    and w8, w8, #0xffffff
    lsl w3, w3, #24
    orr w8, w8, w3
    str w8, [x4]
    return

_svg_blend_pixel.blend_over:
    mov w10, #255
    sub w10, w10, w3    // inv_a = 255 - sa

// Blue
    mov w8, w2
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w0, w5
    and w0, w0, #0xff
    mul w0, w10, w0
    add w8, w8, w0
    add w8, w8, #127
    mov w1, w8
    lsr w1, w1, #8
    add w8, w8, w1
    add w8, w8, #1
    lsr w8, w8, #8
    mov w1, w8

// Green
    mov w8, w2
    lsr w8, w8, #8
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w0, w5
    lsr w0, w0, #8
    and w0, w0, #0xff
    mul w0, w10, w0
    add w8, w8, w0
    add w8, w8, #127
    mov w0, w8
    lsr w0, w0, #8
    add w8, w8, w0
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #8
    orr w1, w1, w8

// Red
    mov w8, w2
    lsr w8, w8, #16
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w0, w5
    lsr w0, w0, #16
    and w0, w0, #0xff
    mul w0, w10, w0
    add w8, w8, w0
    add w8, w8, #127
    mov w0, w8
    lsr w0, w0, #8
    add w8, w8, w0
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #16
    orr w1, w1, w8

// Alpha
    mov w8, w9
    mul w8, w10, w8
    add w8, w8, #127
    mov w0, w8
    lsr w0, w0, #8
    add w8, w8, w0
    add w8, w8, #1
    lsr w8, w8, #8
    add w8, w8, w3
    cmp w8, #255
    b.le _svg_blend_pixel.oa_ok
    mov w8, #255
_svg_blend_pixel.oa_ok:
    lsl w8, w8, #24
    orr w1, w1, w8
    str w1, [x4]
_svg_blend_pixel.done:
    return

// ============================================================================
// Internal: _svg_cur_state() -> rax = &g_svg_stack[g_svg_sp]
// ============================================================================
_svg_cur_state:
    adrp x16, g_svg_sp
    ldr w8, [x16, :lo12:g_svg_sp]
    lsl x8, x8, #7    // * 128 (SST_SIZE)
    adrp x3, g_svg_stack
    add x3, x3, :lo12:g_svg_stack
    add x8, x8, x3
    return

// ============================================================================
// Internal: _svg_push_state() / _svg_pop_state()
// ============================================================================
_svg_push_state:
    adrp x16, g_svg_sp
    ldr w8, [x16, :lo12:g_svg_sp]
    add w3, w8, #1
    cmp w3, #16    // cmp ecx, SVG_MAX_DEPTH
    b.ge _svg_push_state.done
    lsl x8, x8, #7
    adrp x2, g_svg_stack
    add x2, x2, :lo12:g_svg_stack
    add x1, x2, x8
    add x0, x1, #128    // lea rdi, [rsi + SST_SIZE]
    mov w2, #128    // mov edx, SST_SIZE
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    adrp x16, g_svg_sp
    str w3, [x16, :lo12:g_svg_sp]
_svg_push_state.done:
    return

_svg_pop_state:
    adrp x16, g_svg_sp
    ldr w8, [x16, :lo12:g_svg_sp]
    cmp w8, #0
    b.le _svg_pop_state.done
    sub w8, w8, #1
    adrp x16, g_svg_sp
    str w8, [x16, :lo12:g_svg_sp]
_svg_pop_state.done:
    return

// ============================================================================
// Internal: _svg_mul_matrix(xmm0=ta, xmm1=tb, xmm2=tc, xmm3=td, xmm4=te, xmm5=tf)
// Post-multiplies current state's 2D affine matrix M = M * T.
//   a' = a*ta + c*tb    c' = a*tc + c*td    e' = a*te + c*tf + e
//   b' = b*ta + d*tb    d' = b*tc + d*td    f' = b*te + d*tf + f
// ============================================================================
_svg_mul_matrix:
    call _svg_cur_state
    ldr d6, [x8]    // movsd xmm6, [rax + SST_A]
    ldr d7, [x8, #8]    // movsd xmm7, [rax + SST_B]
    ldr d8, [x8, #16]    // movsd xmm8, [rax + SST_C]
    ldr d9, [x8, #24]    // movsd xmm9, [rax + SST_D]

// a' = a*ta + c*tb
    mov v10.16b, v6.16b
    fmul d10, d10, d0
    mov v11.16b, v8.16b
    fmul d11, d11, d1
    fadd d10, d10, d11
    str d10, [x8]    // movsd [rax + SST_A], xmm10

// b' = b*ta + d*tb
    mov v10.16b, v7.16b
    fmul d10, d10, d0
    mov v11.16b, v9.16b
    fmul d11, d11, d1
    fadd d10, d10, d11
    str d10, [x8, #8]    // movsd [rax + SST_B], xmm10

// c' = a*tc + c*td
    mov v10.16b, v6.16b
    fmul d10, d10, d2
    mov v11.16b, v8.16b
    fmul d11, d11, d3
    fadd d10, d10, d11
    str d10, [x8, #16]    // movsd [rax + SST_C], xmm10

// d' = b*tc + d*td
    mov v10.16b, v7.16b
    fmul d10, d10, d2
    mov v11.16b, v9.16b
    fmul d11, d11, d3
    fadd d10, d10, d11
    str d10, [x8, #24]    // movsd [rax + SST_D], xmm10

// e' = a*te + c*tf + e
    mov v10.16b, v6.16b
    fmul d10, d10, d4
    mov v11.16b, v8.16b
    fmul d11, d11, d5
    fadd d10, d10, d11
    ldr d16, [x8, #32]    // addsd xmm10, [rax + SST_E]
    fadd d10, d10, d16
    str d10, [x8, #32]    // movsd [rax + SST_E], xmm10

// f' = b*te + d*tf + f
    mov v10.16b, v7.16b
    fmul d10, d10, d4
    mov v11.16b, v9.16b
    fmul d11, d11, d5
    fadd d10, d10, d11
    ldr d16, [x8, #40]    // addsd xmm10, [rax + SST_F]
    fadd d10, d10, d16
    str d10, [x8, #40]    // movsd [rax + SST_F], xmm10
    return

// ============================================================================
// Internal: _svg_xform_pt(xmm0=x, xmm1=y) -> xmm0=tx, xmm1=ty
// Applies active state's 2D affine matrix (a,b,c,d,e,f).
// ============================================================================
_svg_xform_pt:
    call _svg_cur_state
    mov v2.16b, v0.16b
    ldr d16, [x8]    // mulsd xmm2, [rax + SST_A]
    fmul d2, d2, d16
    mov v3.16b, v1.16b
    ldr d16, [x8, #16]    // mulsd xmm3, [rax + SST_C]
    fmul d3, d3, d16
    fadd d2, d2, d3
    ldr d16, [x8, #32]    // addsd xmm2, [rax + SST_E]
    fadd d2, d2, d16

    ldr d16, [x8, #8]    // mulsd xmm0, [rax + SST_B]
    fmul d0, d0, d16
    ldr d16, [x8, #24]    // mulsd xmm1, [rax + SST_D]
    fmul d1, d1, d16
    fadd d1, d1, d0
    ldr d16, [x8, #40]    // addsd xmm1, [rax + SST_F]
    fadd d1, d1, d16
    mov v0.16b, v2.16b
    return

// ============================================================================
// Internal: _svg_add_seg(xmm0=x0, xmm1=y0, xmm2=x1, xmm3=y1)
// Transforms endpoints via active 2D affine matrix and appends to both fill
// edge list (if non-horizontal) and stroke segment list. Rejects NaN coords.
// ============================================================================
_svg_add_seg:
    call _svg_cur_state
// Transform (x0, y0) -> (xmm4, xmm5)
    mov v4.16b, v0.16b
    ldr d16, [x8]    // mulsd xmm4, [rax + SST_A]
    fmul d4, d4, d16
    mov v6.16b, v1.16b
    ldr d16, [x8, #16]    // mulsd xmm6, [rax + SST_C]
    fmul d6, d6, d16
    fadd d4, d4, d6
    ldr d16, [x8, #32]    // addsd xmm4, [rax + SST_E]
    fadd d4, d4, d16

    mov v5.16b, v0.16b
    ldr d16, [x8, #8]    // mulsd xmm5, [rax + SST_B]
    fmul d5, d5, d16
    mov v6.16b, v1.16b
    ldr d16, [x8, #24]    // mulsd xmm6, [rax + SST_D]
    fmul d6, d6, d16
    fadd d5, d5, d6
    ldr d16, [x8, #40]    // addsd xmm5, [rax + SST_F]
    fadd d5, d5, d16

// Transform (x1, y1) -> (xmm6, xmm7)
    mov v6.16b, v2.16b
    ldr d16, [x8]    // mulsd xmm6, [rax + SST_A]
    fmul d6, d6, d16
    mov v7.16b, v3.16b
    ldr d16, [x8, #16]    // mulsd xmm7, [rax + SST_C]
    fmul d7, d7, d16
    fadd d6, d6, d7
    ldr d16, [x8, #32]    // addsd xmm6, [rax + SST_E]
    fadd d6, d6, d16

    ldr d16, [x8, #8]    // mulsd xmm2, [rax + SST_B]
    fmul d2, d2, d16
    ldr d16, [x8, #24]    // mulsd xmm3, [rax + SST_D]
    fmul d3, d3, d16
    fadd d2, d2, d3
    ldr d16, [x8, #40]    // addsd xmm2, [rax + SST_F]
    fadd d2, d2, d16

    mov v0.16b, v4.16b
    mov v1.16b, v5.16b
    mov v3.16b, v2.16b
    mov v2.16b, v6.16b

// Reject NaN coordinates
    fcmp d0, d0
    b.vs _svg_add_seg.done
    fcmp d1, d1
    b.vs _svg_add_seg.done
    fcmp d2, d2
    b.vs _svg_add_seg.done
    fcmp d3, d3
    b.vs _svg_add_seg.done

    adrp x16, g_svg_scratch
    ldr x4, [x16, :lo12:g_svg_scratch]
// Append to stroke segments list
    adrp x16, g_svg_seg_cnt
    ldr w8, [x16, :lo12:g_svg_seg_cnt]
    cmp w8, #4096    // cmp eax, SVG_MAX_SEGS
    b.hs _svg_add_seg.chk_fill_edge
    sxtw x2, w8
    lsl x2, x2, #5
    add x5, x4, x2    // lea r9, [r8 + SSCR_SEGS + rdx]
    add x5, x5, #135168
    str d0, [x5]
    str d1, [x5, #8]
    str d2, [x5, #16]
    str d3, [x5, #24]
    add w8, w8, #1
    adrp x16, g_svg_seg_cnt
    str w8, [x16, :lo12:g_svg_seg_cnt]

_svg_add_seg.chk_fill_edge:
    fcmp d1, d3
    b.eq _svg_add_seg.done
    b.vs _svg_add_seg.done
    adrp x16, g_svg_edge_cnt
    ldr w8, [x16, :lo12:g_svg_edge_cnt]
    cmp w8, #4096    // cmp eax, SVG_MAX_EDGES
    b.hs _svg_add_seg.done
    mov w14, #1
    bfi x3, x14, #0, #8
    fcmp d3, d1
    b.gt _svg_add_seg.store_edge
    mov w14, #255
    bfi x3, x14, #0, #8
    mov v4.16b, v0.16b
    mov v0.16b, v2.16b
    mov v2.16b, v4.16b
    mov v4.16b, v1.16b
    mov v1.16b, v3.16b
    mov v3.16b, v4.16b
_svg_add_seg.store_edge:
    sxtw x2, w8
    add x16, x4, x2    // mov [r8 + SSCR_EDIR + rdx], cl
    add x16, x16, #131072
    strb w3, [x16, #0]
    lsl x2, x2, #5
    add x5, x4, x2    // lea r9, [r8 + SSCR_EDGES + rdx]
    str d0, [x5]
    str d1, [x5, #8]
    str d2, [x5, #16]
    str d3, [x5, #24]
    add w8, w8, #1
    adrp x16, g_svg_edge_cnt
    str w8, [x16, :lo12:g_svg_edge_cnt]
_svg_add_seg.done:
    return

// ============================================================================
// Internal: _svg_fill_edges()
// Scanline-rasterizes collected SSCR_EDGES with 4x vertical supersampling
// + analytic horizontal AA using active state's fill color, opacity, and
// fill-rule (nonzero or evenodd).
// ============================================================================
_svg_fill_edges:
    call _svg_cur_state
    // cmp byte [rax + SST_HAS_FILL], 0
    ldrb w14, [x8, #96]
    cbz w14, _svg_fill_edges.ret_now
    adrp x16, g_svg_edge_cnt
    ldr w14, [x16, :lo12:g_svg_edge_cnt]
    cbz w14, _svg_fill_edges.ret_now

// Resolve effective fill color (currentColor if SST_FILL_IS_CC)
    ldr w3, [x8, #80]    // mov ecx, [rax + SST_FILL_COL]
    // cmp byte [rax + SST_FILL_IS_CC], 0
    ldrb w14, [x8, #99]
    cbz w14, _svg_fill_edges.fc_ok
    ldr w3, [x8, #88]    // mov ecx, [rax + SST_CUR_COLOR]
_svg_fill_edges.fc_ok:
    mov w2, w3
    lsr w2, w2, #24
    cbz w2, _svg_fill_edges.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // 6 pushes + ret + 72 = 128 (16-byte aligned)

    adrp x16, g_svg_edge_cnt
    ldr w21, [x16, :lo12:g_svg_edge_cnt]
    adrp x16, g_svg_scratch
    ldr x19, [x16, :lo12:g_svg_scratch]
    str w3, [x20, #-48]    // fill_col
    ldrb w4, [x8, #98]    // movzx r8d, byte [rax + SST_FILL_RULE]
    str w4, [x20, #-72]    // fill_rule (0=nonzero, 1=evenodd)

    scvtf d0, w2    // col_alpha (0..255)
    ldr d16, [x8, #56]    // mulsd xmm0, [rax + SST_OPACITY]
    fmul d0, d0, d16
    ldr d16, [x8, #64]    // mulsd xmm0, [rax + SST_FILL_OP]
    fmul d0, d0, d16
    str d0, [x20, #-56]    // alpha_scale = opacity * fill_op * col_a

// Find min_y / max_y across edges to avoid scanning empty rows
    adrp x16, g_svg_h    // y_min = h
    ldr w23, [x16, :lo12:g_svg_h]
    mov w24, #0    // y_max = 0
    mov w3, #0
    mov x5, x19    // lea r9, [rbx + SSCR_EDGES]
_svg_fill_edges.bb_y:
    cmp w3, w21
    b.hs _svg_fill_edges.bb_y_done
    ldr d0, [x5, #8]
    adrp x16, svg_dneg1
    ldr d16, [x16, :lo12:svg_dneg1]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    adrp x16, svg_d600
    ldr d16, [x16, :lo12:svg_d600]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt4
    mov w8, #0x80000000
.Lt4:
    sub w8, w8, #1
    cmp w8, w23
    b.ge _svg_fill_edges.bby1
    mov w23, w8
_svg_fill_edges.bby1:
    ldr d0, [x5, #24]
    adrp x16, svg_dneg1
    ldr d16, [x16, :lo12:svg_dneg1]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    adrp x16, svg_d600
    ldr d16, [x16, :lo12:svg_d600]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt5
    mov w8, #0x80000000
.Lt5:
    add w8, w8, #2
    cmp w8, w24
    b.le _svg_fill_edges.bby2
    mov w24, w8
_svg_fill_edges.bby2:
    add x5, x5, #32
    add w3, w3, #1
    b _svg_fill_edges.bb_y
_svg_fill_edges.bb_y_done:
    cmp w23, #0
    b.pl _svg_fill_edges.ym0
    mov w23, #0
_svg_fill_edges.ym0:
    adrp x16, g_svg_h
    ldr w15, [x16, :lo12:g_svg_h]
    cmp w24, w15
    b.le _svg_fill_edges.ym1
    adrp x16, g_svg_h
    ldr w24, [x16, :lo12:g_svg_h]
_svg_fill_edges.ym1:
    str w23, [x20, #-60]    // cur_y
    str w24, [x20, #-64]    // y_end

_svg_fill_edges.row_loop:
    ldr w8, [x20, #-60]
    ldr w15, [x20, #-64]
    cmp w8, w15
    b.ge _svg_fill_edges.done

// Clear coverage row [0..w-1]
    movi v0.2d, #0
    adrp x16, g_svg_w
    ldr w3, [x16, :lo12:g_svg_w]
    add x5, x19, #270336    // lea r9, [rbx + SSCR_COV]
_svg_fill_edges.clr_cov:
    str d0, [x5]
    add x5, x5, #8
    subs w3, w3, #1
    b.ne _svg_fill_edges.clr_cov

// 4 vertical subsamples
    str wzr, [x20, #-68]
_svg_fill_edges.sub_loop:
    ldr w8, [x20, #-68]
    cmp w8, #4
    b.ge _svg_fill_edges.emit_row

    ldr w14, [x20, #-60]
    scvtf d8, w14
    adrp x2, svg_sub_y
    add x2, x2, :lo12:svg_sub_y
    ldr d16, [x2, x8, lsl #3]
    fadd d8, d8, d16

    mov w22, #0    // isect_cnt
    mov w3, #0
    mov x5, x19    // lea r9, [rbx + SSCR_EDGES]
    add x9, x19, #131072    // lea r10, [rbx + SSCR_EDIR]
_svg_fill_edges.escan:
    cmp w3, w21
    b.hs _svg_fill_edges.esort
    ldr d1, [x5, #8]
    fcmp d8, d1
    b.lt _svg_fill_edges.enext
    ldr d3, [x5, #24]
    fcmp d8, d3
    b.ge _svg_fill_edges.enext
    cmp w22, #256    // cmp r13d, SVG_MAX_ISECTS
    b.hs _svg_fill_edges.esort

    ldr d0, [x5]
    ldr d2, [x5, #16]
    fsub d2, d2, d0
    mov v4.d[0], v8.d[0]
    fsub d4, d4, d1
    fsub d3, d3, d1
    fmul d2, d2, d4
    fdiv d2, d2, d3
    fadd d0, d0, d2
    add x16, x19, x22, lsl #3    // movsd [rbx + SSCR_ISECT_X + r13 * 8], xmm0
    add x16, x16, #266240
    str d0, [x16, #0]
    ldrsb w8, [x9, x3]
    add x16, x19, x22, lsl #2    // mov [rbx + SSCR_ISECT_DIR + r13 * 4], eax
    add x16, x16, #266240
    str w8, [x16, #2048]
    add w22, w22, #1
_svg_fill_edges.enext:
    add x5, x5, #32
    add w3, w3, #1
    b _svg_fill_edges.escan

_svg_fill_edges.esort:
    cmp w22, #2
    b.lt _svg_fill_edges.next_sub
    mov w3, #1
_svg_fill_edges.io:
    cmp w3, w22
    b.hs _svg_fill_edges.spans
    add x16, x19, x3, lsl #3    // movsd xmm0, [rbx + SSCR_ISECT_X + rcx * 8]
    add x16, x16, #266240
    ldr d0, [x16, #0]
    add x16, x19, x3, lsl #2    // mov edx, [rbx + SSCR_ISECT_DIR + rcx * 4]
    add x16, x16, #266240
    ldr w2, [x16, #2048]
    sxtw x8, w3
    sub x8, x8, #1
_svg_fill_edges.ii:
    cmp x8, #0
    b.mi _svg_fill_edges.ip
    add x16, x19, x8, lsl #3    // movsd xmm1, [rbx + SSCR_ISECT_X + rax * 8]
    add x16, x16, #266240
    ldr d1, [x16, #0]
    fcmp d1, d0
    b.le _svg_fill_edges.ip
    add x16, x19, x8, lsl #3    // movsd [rbx + SSCR_ISECT_X + rax * 8 + 8], xmm1
    add x16, x16, #266240
    str d1, [x16, #8]
    add x16, x19, x8, lsl #2    // mov r8d, [rbx + SSCR_ISECT_DIR + rax * 4]
    add x16, x16, #266240
    ldr w4, [x16, #2048]
    add x16, x19, x8, lsl #2    // mov [rbx + SSCR_ISECT_DIR + rax * 4 + 4], r8d
    add x16, x16, #266240
    str w4, [x16, #2052]
    sub x8, x8, #1
    b _svg_fill_edges.ii
_svg_fill_edges.ip:
    add x16, x19, x8, lsl #3    // movsd [rbx + SSCR_ISECT_X + rax * 8 + 8], xmm0
    add x16, x16, #266240
    str d0, [x16, #8]
    add x16, x19, x8, lsl #2    // mov [rbx + SSCR_ISECT_DIR + rax * 4 + 4], edx
    add x16, x16, #266240
    str w2, [x16, #2052]
    add w3, w3, #1
    b _svg_fill_edges.io

_svg_fill_edges.spans:
    mov w23, #0    // winding
    mov w3, #0
    adrp x16, g_svg_w
    ldr w24, [x16, :lo12:g_svg_w]
    scvtf d9, w24
    movi v10.2d, #0
    adrp x16, svg_dquarter
    ldr d11, [x16, :lo12:svg_dquarter]
_svg_fill_edges.sloop:
    add w8, w3, #1
    cmp w8, w22
    b.hs _svg_fill_edges.next_sub
    add x16, x19, x3, lsl #2    // add r14d, [rbx + SSCR_ISECT_DIR + rcx * 4]
    add x16, x16, #266240
    ldr w15, [x16, #2048]
    add w23, w23, w15
    ldr w14, [x20, #-72]
    cbz w14, _svg_fill_edges.chk_nz
    tst w23, #0x1    // evenodd parity
    b.eq _svg_fill_edges.snext
    b _svg_fill_edges.do_span
_svg_fill_edges.chk_nz:
    // nonzero winding
    cbz w23, _svg_fill_edges.snext
_svg_fill_edges.do_span:
    add x16, x19, x3, lsl #3    // movsd xmm0, [rbx + SSCR_ISECT_X + rcx * 8]
    add x16, x16, #266240
    ldr d0, [x16, #0]
    add x16, x19, x3, lsl #3    // movsd xmm1, [rbx + SSCR_ISECT_X + rcx * 8 + 8]
    add x16, x16, #266240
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
    b.le _svg_fill_edges.snext
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w4, d0
    tbnz w12, #31, .Lt6
    mov w4, #0x80000000
.Lt6:
    fmov x12, d1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w5, d1
    tbnz w12, #31, .Lt7
    mov w5, #0x80000000
.Lt7:
    cmp w4, w24
    b.ge _svg_fill_edges.snext
    cmp w4, w5
    b.ne _svg_fill_edges.smulti
    mov v2.d[0], v1.d[0]
    fsub d2, d2, d0
    fmul d2, d2, d11
    add x16, x19, x4, lsl #3    // addsd xmm2, [rbx + SSCR_COV + r8 * 8]
    add x16, x16, #270336
    ldr d16, [x16, #0]
    fadd d2, d2, d16
    add x16, x19, x4, lsl #3    // movsd [rbx + SSCR_COV + r8 * 8], xmm2
    add x16, x16, #270336
    str d2, [x16, #0]
    b _svg_fill_edges.snext
_svg_fill_edges.smulti:
    add w8, w4, #1
    scvtf d2, w8
    fsub d2, d2, d0
    fmul d2, d2, d11
    add x16, x19, x4, lsl #3    // addsd xmm2, [rbx + SSCR_COV + r8 * 8]
    add x16, x16, #270336
    ldr d16, [x16, #0]
    fadd d2, d2, d16
    add x16, x19, x4, lsl #3    // movsd [rbx + SSCR_COV + r8 * 8], xmm2
    add x16, x16, #270336
    str d2, [x16, #0]
    mov w9, w5
    cmp w9, w24
    b.le _svg_fill_edges.smid
    mov w9, w24
_svg_fill_edges.smid:
    cmp w8, w9
    b.ge _svg_fill_edges.sr
    add x16, x19, x8, lsl #3    // movsd xmm2, [rbx + SSCR_COV + rax * 8]
    add x16, x16, #270336
    ldr d2, [x16, #0]
    fadd d2, d2, d11
    add x16, x19, x8, lsl #3    // movsd [rbx + SSCR_COV + rax * 8], xmm2
    add x16, x16, #270336
    str d2, [x16, #0]
    add w8, w8, #1
    b _svg_fill_edges.smid
_svg_fill_edges.sr:
    cmp w5, w24
    b.ge _svg_fill_edges.snext
    scvtf d2, w5
    mov v3.d[0], v1.d[0]
    fsub d3, d3, d2
    fmul d3, d3, d11
    add x16, x19, x5, lsl #3    // addsd xmm3, [rbx + SSCR_COV + r9 * 8]
    add x16, x16, #270336
    ldr d16, [x16, #0]
    fadd d3, d3, d16
    add x16, x19, x5, lsl #3    // movsd [rbx + SSCR_COV + r9 * 8], xmm3
    add x16, x16, #270336
    str d3, [x16, #0]
_svg_fill_edges.snext:
    add w3, w3, #1
    b _svg_fill_edges.sloop

_svg_fill_edges.next_sub:
    ldr w14, [x20, #-68]
    add w14, w14, #1
    str w14, [x20, #-68]
    b _svg_fill_edges.sub_loop

_svg_fill_edges.emit_row:
    mov w23, #0    // x = 0..w-1
    adrp x16, g_svg_w
    ldr w24, [x16, :lo12:g_svg_w]
_svg_fill_edges.px_loop:
    cmp w23, w24
    b.ge _svg_fill_edges.next_row
    add x16, x19, x23, lsl #3    // movsd xmm0, [rbx + SSCR_COV + r14 * 8]
    add x16, x16, #270336
    ldr d0, [x16, #0]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_fill_edges.px_next
    ldr d16, [x20, #-56]    // cov * alpha_scale
    fmul d0, d0, d16
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d0
    tbnz w12, #31, .Lt8
    mov w3, #0x80000000
.Lt8:
    cmp w3, #0
    b.le _svg_fill_edges.px_next
    mov w0, w23
    ldr w1, [x20, #-60]
    ldr w2, [x20, #-48]
    call _svg_blend_pixel
_svg_fill_edges.px_next:
    add w23, w23, #1
    b _svg_fill_edges.px_loop

_svg_fill_edges.next_row:
    ldr w14, [x20, #-60]
    add w14, w14, #1
    str w14, [x20, #-60]
    b _svg_fill_edges.row_loop

_svg_fill_edges.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
_svg_fill_edges.ret_now:
    return

// ============================================================================
// Internal: _svg_stroke_segs()
// Draws anti-aliased thick capsules for all segments in SSCR_SEGS.
// Computes accurate matrix column-norm scale under rotation/scale.
// ============================================================================
_svg_stroke_segs:
    call _svg_cur_state
    // cmp byte [rax + SST_HAS_STROKE], 0
    ldrb w14, [x8, #97]
    cbz w14, _svg_stroke_segs.ret_now
    adrp x16, g_svg_seg_cnt
    ldr w14, [x16, :lo12:g_svg_seg_cnt]
    cbz w14, _svg_stroke_segs.ret_now
    ldr d0, [x8, #48]    // movsd xmm0, [rax + SST_STROKE_W]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_stroke_segs.ret_now

// Resolve stroke color (currentColor if SST_STROKE_IS_CC)
    ldr w3, [x8, #84]    // mov ecx, [rax + SST_STROKE_COL]
    // cmp byte [rax + SST_STROKE_IS_CC], 0
    ldrb w14, [x8, #100]
    cbz w14, _svg_stroke_segs.sc_ok
    ldr w3, [x8, #88]    // mov ecx, [rax + SST_CUR_COLOR]
_svg_stroke_segs.sc_ok:
    mov w2, w3
    lsr w2, w2, #24
    cbz w2, _svg_stroke_segs.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104    // 6 pushes + ret + 104 = 160 (16-byte aligned)

    str w3, [x20, #-48]    // stroke_col

// Matrix scale = 0.5 * (sqrt(a^2 + b^2) + sqrt(c^2 + d^2))
    ldr d1, [x8]    // movsd xmm1, [rax + SST_A]
    fmul d1, d1, d1
    ldr d2, [x8, #8]    // movsd xmm2, [rax + SST_B]
    fmul d2, d2, d2
    fadd d1, d1, d2
    fsqrt d1, d1

    ldr d2, [x8, #16]    // movsd xmm2, [rax + SST_C]
    fmul d2, d2, d2
    ldr d3, [x8, #24]    // movsd xmm3, [rax + SST_D]
    fmul d3, d3, d3
    fadd d2, d2, d3
    fsqrt d2, d2

    fadd d1, d1, d2
    adrp x16, svg_dhalf    // avg_scale
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d1, d1, d16
    fmul d0, d0, d1
    adrp x16, svg_dhalf    // half_w = stroke_w * avg_scale * 0.5
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d0, d0, d16
    adrp x16, svg_dquarter
    ldr d16, [x16, :lo12:svg_dquarter]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    adrp x16, svg_d64    // cap radius at 64px for fuzz safety
    ldr d16, [x16, :lo12:svg_d64]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x20, #-56]    // radius (half_w)

    scvtf d1, w2    // col_a
    ldr d16, [x8, #56]    // mulsd xmm1, [rax + SST_OPACITY]
    fmul d1, d1, d16
    ldr d16, [x8, #72]    // mulsd xmm1, [rax + SST_STROKE_OP]
    fmul d1, d1, d16
    str d1, [x20, #-64]    // alpha_scale

    adrp x16, g_svg_scratch
    ldr x19, [x16, :lo12:g_svg_scratch]
    mov w21, #0    // seg_idx
_svg_stroke_segs.seg_loop:
    adrp x16, g_svg_seg_cnt
    ldr w15, [x16, :lo12:g_svg_seg_cnt]
    cmp w21, w15
    b.ge _svg_stroke_segs.done

    mov x8, x21
    lsl x8, x8, #5
    add x5, x19, x8    // lea r9, [rbx + SSCR_SEGS + rax]
    add x5, x5, #135168
    ldr d0, [x5]    // x0
    ldr d1, [x5, #8]    // y0
    ldr d2, [x5, #16]    // x1
    ldr d3, [x5, #24]    // y1
    str d0, [x20, #-72]
    str d1, [x20, #-80]
    mov v4.d[0], v2.d[0]
    fsub d4, d4, d0
    mov v5.d[0], v3.d[0]
    fsub d5, d5, d1
    str d4, [x20, #-88]    // dx
    str d5, [x20, #-96]    // dy
    mov v6.d[0], v4.d[0]
    fmul d6, d6, d4
    mov v7.d[0], v5.d[0]
    fmul d7, d7, d5
    fadd d6, d6, d7    // len2
    str d6, [x20, #-104]

// Bounding box [bx0..bx1] x [by0..by1], clamped safely before int cast
    mov v6.d[0], v0.d[0]
    fcmgt d17, d2, d6
    bsl v17.8b, v6.8b, v2.8b
    fmov d6, d17
    ldr d16, [x20, #-56]
    fsub d6, d6, d16
    adrp x16, svg_d1
    ldr d16, [x16, :lo12:svg_d1]
    fsub d6, d6, d16
    adrp x16, svg_dneg1
    ldr d16, [x16, :lo12:svg_dneg1]
    fcmgt d17, d6, d16
    bsl v17.8b, v6.8b, v16.8b
    fmov d6, d17
    adrp x16, svg_d800
    ldr d16, [x16, :lo12:svg_d800]
    fcmgt d17, d16, d6
    bsl v17.8b, v6.8b, v16.8b
    fmov d6, d17
    fmov x12, d6    // bx0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w22, d6
    tbnz w12, #31, .Lt9
    mov w22, #0x80000000
.Lt9:

    mov v6.d[0], v0.d[0]
    fcmgt d17, d6, d2
    bsl v17.8b, v6.8b, v2.8b
    fmov d6, d17
    ldr d16, [x20, #-56]
    fadd d6, d6, d16
    adrp x16, svg_d2
    ldr d16, [x16, :lo12:svg_d2]
    fadd d6, d6, d16
    adrp x16, svg_dneg1
    ldr d16, [x16, :lo12:svg_dneg1]
    fcmgt d17, d6, d16
    bsl v17.8b, v6.8b, v16.8b
    fmov d6, d17
    adrp x16, svg_d800
    ldr d16, [x16, :lo12:svg_d800]
    fcmgt d17, d16, d6
    bsl v17.8b, v6.8b, v16.8b
    fmov d6, d17
    fmov x12, d6    // bx1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w23, d6
    tbnz w12, #31, .Lt10
    mov w23, #0x80000000
.Lt10:

    mov v6.d[0], v1.d[0]
    fcmgt d17, d3, d6
    bsl v17.8b, v6.8b, v3.8b
    fmov d6, d17
    ldr d16, [x20, #-56]
    fsub d6, d6, d16
    adrp x16, svg_d1
    ldr d16, [x16, :lo12:svg_d1]
    fsub d6, d6, d16
    adrp x16, svg_dneg1
    ldr d16, [x16, :lo12:svg_dneg1]
    fcmgt d17, d6, d16
    bsl v17.8b, v6.8b, v16.8b
    fmov d6, d17
    adrp x16, svg_d600
    ldr d16, [x16, :lo12:svg_d600]
    fcmgt d17, d16, d6
    bsl v17.8b, v6.8b, v16.8b
    fmov d6, d17
    fmov x12, d6    // by0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w24, d6
    tbnz w12, #31, .Lt11
    mov w24, #0x80000000
.Lt11:

    mov v6.d[0], v1.d[0]
    fcmgt d17, d6, d3
    bsl v17.8b, v6.8b, v3.8b
    fmov d6, d17
    ldr d16, [x20, #-56]
    fadd d6, d6, d16
    adrp x16, svg_d2
    ldr d16, [x16, :lo12:svg_d2]
    fadd d6, d6, d16
    adrp x16, svg_dneg1
    ldr d16, [x16, :lo12:svg_dneg1]
    fcmgt d17, d6, d16
    bsl v17.8b, v6.8b, v16.8b
    fmov d6, d17
    adrp x16, svg_d600
    ldr d16, [x16, :lo12:svg_d600]
    fcmgt d17, d16, d6
    bsl v17.8b, v6.8b, v16.8b
    fmov d6, d17
    fmov x12, d6    // by1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d6
    tbnz w12, #31, .Lt12
    mov w3, #0x80000000
.Lt12:

    cmp w22, #0
    b.pl _svg_stroke_segs.bx0_ok
    mov w22, #0
_svg_stroke_segs.bx0_ok:
    adrp x16, g_svg_w
    ldr w15, [x16, :lo12:g_svg_w]
    cmp w23, w15
    b.le _svg_stroke_segs.bx1_ok
    adrp x16, g_svg_w
    ldr w23, [x16, :lo12:g_svg_w]
_svg_stroke_segs.bx1_ok:
    cmp w24, #0
    b.pl _svg_stroke_segs.by0_ok
    mov w24, #0
_svg_stroke_segs.by0_ok:
    adrp x16, g_svg_h
    ldr w15, [x16, :lo12:g_svg_h]
    cmp w3, w15
    b.le _svg_stroke_segs.by1_ok
    adrp x16, g_svg_h
    ldr w3, [x16, :lo12:g_svg_h]
_svg_stroke_segs.by1_ok:
    str w22, [x20, #-112]    // bx0
    str w23, [x20, #-116]    // bx1
    str w3, [x20, #-120]    // by1

_svg_stroke_segs.py_loop:
    ldr w15, [x20, #-120]
    cmp w24, w15
    b.ge _svg_stroke_segs.seg_next
    ldr w22, [x20, #-112]
_svg_stroke_segs.px_loop:
    ldr w15, [x20, #-116]
    cmp w22, w15
    b.ge _svg_stroke_segs.py_next

    scvtf d0, w22
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fadd d0, d0, d16
    ldr d16, [x20, #-72]    // vx
    fsub d0, d0, d16
    scvtf d1, w24
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fadd d1, d1, d16
    ldr d16, [x20, #-80]    // vy
    fsub d1, d1, d16

    movi v2.2d, #0    // t = 0
    ldr d3, [x20, #-104]    // len2
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d3, d16
    b.le _svg_stroke_segs.got_t
    mov v2.d[0], v0.d[0]
    ldr d16, [x20, #-88]
    fmul d2, d2, d16
    mov v4.d[0], v1.d[0]
    ldr d16, [x20, #-96]
    fmul d4, d4, d16
    fadd d2, d2, d4
    fdiv d2, d2, d3
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmgt d17, d2, d16
    bsl v17.8b, v2.8b, v16.8b
    fmov d2, d17
    adrp x16, svg_d1
    ldr d16, [x16, :lo12:svg_d1]
    fcmgt d17, d16, d2
    bsl v17.8b, v2.8b, v16.8b
    fmov d2, d17
_svg_stroke_segs.got_t:
    mov v4.d[0], v2.d[0]
    ldr d16, [x20, #-88]
    fmul d4, d4, d16
    fsub d0, d0, d4
    mov v5.d[0], v2.d[0]
    ldr d16, [x20, #-96]
    fmul d5, d5, d16
    fsub d1, d1, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0    // dist

    ldr d1, [x20, #-56]
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fadd d1, d1, d16
    fsub d1, d1, d0
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d1, d16
    b.le _svg_stroke_segs.px_next
    adrp x16, svg_d1
    ldr d16, [x16, :lo12:svg_d1]
    fcmgt d17, d16, d1
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    ldr d16, [x20, #-64]
    fmul d1, d1, d16
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fadd d1, d1, d16
    fmov x12, d1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d1
    tbnz w12, #31, .Lt13
    mov w3, #0x80000000
.Lt13:
    cmp w3, #0
    b.le _svg_stroke_segs.px_next
    mov w0, w22
    mov w1, w24
    ldr w2, [x20, #-48]
    call _svg_blend_pixel

_svg_stroke_segs.px_next:
    add w22, w22, #1
    b _svg_stroke_segs.px_loop
_svg_stroke_segs.py_next:
    add w24, w24, #1
    b _svg_stroke_segs.py_loop

_svg_stroke_segs.seg_next:
    add w21, w21, #1
    b _svg_stroke_segs.seg_loop

_svg_stroke_segs.done:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
_svg_stroke_segs.ret_now:
    return

// ============================================================================
// Internal: _svg_is_skip_tag(rdi=tag_ptr, rsi=tag_len) -> eax (1 if skip, 0 no)
// ============================================================================
_svg_is_skip_tag:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x21, x0
    mov x22, x1
    mov w19, #0
    adrp x23, svg_skip_tags
    add x23, x23, :lo12:svg_skip_tags
_svg_is_skip_tag.loop:
    cmp w19, #14    // cmp ebx, SVG_SKIP_TAG_COUNT
    b.hs _svg_is_skip_tag.no
    mov x8, x19
    lsl x8, x8, #4
    add x16, x23, x8
    ldr x3, [x16, #8]
    cmp x3, x22
    b.ne _svg_is_skip_tag.next
    mov x0, x21
    mov x1, x22
    ldr x2, [x23, x8]
    call str_eq_ci
    cbnz w8, _svg_is_skip_tag.yes
_svg_is_skip_tag.next:
    add w19, w19, #1
    b _svg_is_skip_tag.loop
_svg_is_skip_tag.yes:
    mov w8, #1
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
_svg_is_skip_tag.no:
    mov w8, #0
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: _svg_find_attr(rdi=name_ptr, esi=name_len, rdx=out_vp, rcx=out_vl) -> eax (1/0)
// ============================================================================
_svg_find_attr:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov w22, w1
    mov x23, x2
    mov x24, x3
    mov w19, #0
_svg_find_attr.loop:
    adrp x16, g_svg_attr_cnt
    ldr w15, [x16, :lo12:g_svg_attr_cnt]
    cmp w19, w15
    b.hs _svg_find_attr.miss
    mov x8, x19
    lsl x8, x8, #5
    adrp x4, g_svg_attrs
    add x4, x4, :lo12:g_svg_attrs
    add x4, x4, x8
    str x4, [x28, #-8]!
    ldr x0, [x4]    // mov rdi, [r8 + XA_NPTR]
    ldr x1, [x4, #8]    // mov rsi, [r8 + XA_NLEN]
    mov x2, x21
    mov w3, w22
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, _svg_find_attr.hit
    add w19, w19, #1
    b _svg_find_attr.loop
_svg_find_attr.hit:
    cbz x23, _svg_find_attr.hl
    ldr x8, [x4, #16]    // mov rax, [r8 + XA_VPTR]
    str x8, [x23]
_svg_find_attr.hl:
    cbz x24, _svg_find_attr.hret
    ldr x8, [x4, #24]    // mov rax, [r8 + XA_VLEN]
    str x8, [x24]
_svg_find_attr.hret:
    mov w8, #1
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
_svg_find_attr.miss:
    mov w8, #0
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_attr_double(rdi=name, esi=nlen, xmm0=default) -> xmm0
// ============================================================================
_svg_attr_double:
    sub x28, x28, #40
    str d0, [x28, #24]
    mov x2, x28
    add x3, x28, #8
    call _svg_find_attr
    cbz w8, _svg_attr_double.def
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x28, #16
    call _svg_parse_double
    ldr x14, [x28, #16]
    cbz x14, _svg_attr_double.def
    add x28, x28, #40
    return
_svg_attr_double.def:
    ldr d0, [x28, #24]
    add x28, x28, #40
    return

// ============================================================================
// Internal: _svg_apply_transform(rdi=str, rsi=len)
// Parses translate/translateX/translateY/scale/scaleX/scaleY/rotate/matrix/
// skewX/skewY chains into current state's 2D affine matrix.
// ============================================================================
_svg_apply_transform:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #88    // 4 pushes + ret + 88 = 128 (16-byte aligned)
// [rsp]=cons, [rsp+8..55]=v0..v5, [rsp+56]=sin, [rsp+64]=cos
    mov x21, x0
    mov x22, x1
    mov w23, #0    // pos

_svg_apply_transform.loop:
    cmp x23, x22
    b.hs _svg_apply_transform.done
    mov x8, x22
    sub x8, x8, x23

// Check "translate(" (10)
    cmp x8, #10
    b.lo _svg_apply_transform.chk_tx
    add x0, x21, x23
    adrp x1, sv_translate
    add x1, x1, :lo12:sv_translate
    mov w2, #10
    call str_casecmp
    cbnz x8, _svg_apply_transform.chk_tx
    add x23, x23, #10
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    str d0, [x28, #8]    // tx
    movi v0.2d, #0
    str d0, [x28, #16]    // ty = 0
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.do_tr
    str d0, [x28, #16]
_svg_apply_transform.do_tr:
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, svg_d1
    ldr d3, [x16, :lo12:svg_d1]
    ldr d4, [x28, #8]
    ldr d5, [x28, #16]
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.chk_tx:
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #11
    b.lo _svg_apply_transform.chk_ty
    add x0, x21, x23
    adrp x1, sv_translatex
    add x1, x1, :lo12:sv_translatex
    mov w2, #11
    call str_casecmp
    cbnz x8, _svg_apply_transform.chk_ty
    add x23, x23, #11
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    mov v4.d[0], v0.d[0]
    movi v5.2d, #0
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, svg_d1
    ldr d3, [x16, :lo12:svg_d1]
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.chk_ty:
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #11
    b.lo _svg_apply_transform.chk_sc
    add x0, x21, x23
    adrp x1, sv_translatey
    add x1, x1, :lo12:sv_translatey
    mov w2, #11
    call str_casecmp
    cbnz x8, _svg_apply_transform.chk_sc
    add x23, x23, #11
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    mov v5.16b, v0.16b
    movi v4.2d, #0
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, svg_d1
    ldr d3, [x16, :lo12:svg_d1]
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.chk_sc:
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #6
    b.lo _svg_apply_transform.chk_sx
    add x0, x21, x23
    adrp x1, sv_scale
    add x1, x1, :lo12:sv_scale
    mov w2, #6
    call str_casecmp
    cbnz x8, _svg_apply_transform.chk_sx
    add x23, x23, #6
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    str d0, [x28, #8]    // sx
    str d0, [x28, #16]    // sy = sx
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.do_sc
    str d0, [x28, #16]
_svg_apply_transform.do_sc:
    ldr d0, [x28, #8]
    movi v1.2d, #0
    movi v2.2d, #0
    ldr d3, [x28, #16]
    movi v4.2d, #0
    movi v5.2d, #0
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.chk_sx:
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #7
    b.lo _svg_apply_transform.chk_sy
    add x0, x21, x23
    adrp x1, sv_scalex
    add x1, x1, :lo12:sv_scalex
    mov w2, #7
    call str_casecmp
    cbnz x8, _svg_apply_transform.chk_sy
    add x23, x23, #7
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, svg_d1
    ldr d3, [x16, :lo12:svg_d1]
    movi v4.2d, #0
    movi v5.2d, #0
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.chk_sy:
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #7
    b.lo _svg_apply_transform.chk_rot
    add x0, x21, x23
    adrp x1, sv_scaley
    add x1, x1, :lo12:sv_scaley
    mov w2, #7
    call str_casecmp
    cbnz x8, _svg_apply_transform.chk_rot
    add x23, x23, #7
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    mov v3.16b, v0.16b
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v1.2d, #0
    movi v2.2d, #0
    movi v4.2d, #0
    movi v5.2d, #0
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.chk_rot:
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #7
    b.lo _svg_apply_transform.chk_mat
    add x0, x21, x23
    adrp x1, sv_rotate
    add x1, x1, :lo12:sv_rotate
    mov w2, #7
    call str_casecmp
    cbnz x8, _svg_apply_transform.chk_mat
    add x23, x23, #7
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    str d0, [x28, #8]    // angle deg
    movi v0.2d, #0
    str d0, [x28, #16]    // cx = 0
    str d0, [x28, #24]    // cy = 0
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.do_rot
    str d0, [x28, #16]    // cx
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.do_rot
    str d0, [x28, #24]    // cy
_svg_apply_transform.do_rot:
    ldr d0, [x28, #8]
    call _svg_deg_to_rad
    call _svg_sincos    // xmm0=sin, xmm1=cos
    str d0, [x28, #56]    // s
    str d1, [x28, #64]    // c
// te = cx - c*cx + s*cy
// tf = cy - s*cx - c*cy
    ldr d4, [x28, #16]    // cx
    mov v6.d[0], v1.d[0]
    fmul d6, d6, d4    // c*cx
    fsub d4, d4, d6    // cx - c*cx
    mov v6.d[0], v0.d[0]
    ldr d16, [x28, #24]    // s*cy
    fmul d6, d6, d16
    fadd d4, d4, d6    // te

    ldr d5, [x28, #24]    // cy
    mov v6.d[0], v0.d[0]
    ldr d16, [x28, #16]    // s*cx
    fmul d6, d6, d16
    fsub d5, d5, d6    // cy - s*cx
    mov v6.d[0], v1.d[0]
    ldr d16, [x28, #24]    // c*cy
    fmul d6, d6, d16
    fsub d5, d5, d6    // tf

// T = (c, s, -s, c, te, tf)
    mov v1.16b, v0.16b    // tb = s
    movi v2.2d, #0
    fsub d2, d2, d0    // tc = -s
    ldr d0, [x28, #64]    // ta = c
    mov v3.16b, v0.16b    // td = c
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.chk_mat:
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #7
    b.lo _svg_apply_transform.chk_skx
    add x0, x21, x23
    adrp x1, sv_matrix
    add x1, x1, :lo12:sv_matrix
    mov w2, #7
    call str_casecmp
    cbnz x8, _svg_apply_transform.chk_skx
    add x23, x23, #7
    mov w19, #0
_svg_apply_transform.mat_rd:
    cmp w19, #6
    b.hs _svg_apply_transform.do_mat
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    add x16, x28, x19, lsl #3
    str d0, [x16, #8]
    add w19, w19, #1
    b _svg_apply_transform.mat_rd
_svg_apply_transform.do_mat:
    ldr d0, [x28, #8]
    ldr d1, [x28, #16]
    ldr d2, [x28, #24]
    ldr d3, [x28, #32]
    ldr d4, [x28, #40]
    ldr d5, [x28, #48]
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.chk_skx:
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #6
    b.lo _svg_apply_transform.chk_sky
    add x0, x21, x23
    adrp x1, sv_skewx
    add x1, x1, :lo12:sv_skewx
    mov w2, #6
    call str_casecmp
    cbnz x8, _svg_apply_transform.chk_sky
    add x23, x23, #6
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    call _svg_deg_to_rad
    call _svg_sincos    // xmm0=sin, xmm1=cos
    mov v2.16b, v1.16b
    adrp x16, svg_sign_mask
    ldr q16, [x16, :lo12:svg_sign_mask]
    and v2.16b, v2.16b, v16.16b
    adrp x16, svg_deps
    ldr d16, [x16, :lo12:svg_deps]
    fcmp d2, d16
    b.le _svg_apply_transform.skip_rp
    fdiv d0, d0, d1    // tan
    mov v2.16b, v0.16b    // tc = tan
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v1.2d, #0
    adrp x16, svg_d1
    ldr d3, [x16, :lo12:svg_d1]
    movi v4.2d, #0
    movi v5.2d, #0
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.chk_sky:
    mov x8, x22
    sub x8, x8, x23
    cmp x8, #6
    b.lo _svg_apply_transform.inc
    add x0, x21, x23
    adrp x1, sv_skewy
    add x1, x1, :lo12:sv_skewy
    mov w2, #6
    call str_casecmp
    cbnz x8, _svg_apply_transform.inc
    add x23, x23, #6
    call _svg_apply_transform.tr_rd
    b.eq _svg_apply_transform.skip_rp
    call _svg_deg_to_rad
    call _svg_sincos
    mov v2.16b, v1.16b
    adrp x16, svg_sign_mask
    ldr q16, [x16, :lo12:svg_sign_mask]
    and v2.16b, v2.16b, v16.16b
    adrp x16, svg_deps
    ldr d16, [x16, :lo12:svg_deps]
    fcmp d2, d16
    b.le _svg_apply_transform.skip_rp
    fdiv d0, d0, d1
    mov v1.16b, v0.16b    // tb = tan
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v2.2d, #0
    adrp x16, svg_d1
    ldr d3, [x16, :lo12:svg_d1]
    movi v4.2d, #0
    movi v5.2d, #0
    call _svg_mul_matrix
    b _svg_apply_transform.skip_rp

_svg_apply_transform.skip_rp:
    cmp x23, x22
    b.hs _svg_apply_transform.done
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #41
    b.eq _svg_apply_transform.loop
    b _svg_apply_transform.skip_rp

_svg_apply_transform.inc:
    add x23, x23, #1
    b _svg_apply_transform.loop

// Local helper: read double from r12+r14, advance r14, ZF=1 on fail
_svg_apply_transform.tr_rd:
    sub x28, x28, #24    // 16-byte align + local consumed slot at [rsp]
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    mov x2, x28
    call _svg_parse_double
    ldr x8, [x28]
    add x28, x28, #24
    add x23, x23, x8
    cmp x8, #0
    return

_svg_apply_transform.done:
    add x28, x28, #88
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: _svg_apply_paint_prop(rdi=name, rsi=nlen, rdx=val, rcx=vlen)
// Applies a single presentation property (color, fill, fill-rule, stroke,
// stroke-width, opacity, fill-opacity, stroke-opacity, font-size, transform).
// ============================================================================
_svg_apply_paint_prop:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=col_out, [rsp+8]=consumed
    mov x21, x0
    mov x22, x1
    mov x23, x2
    mov x24, x3
    call _svg_cur_state
    mov x19, x8

// color
    mov x0, x21
    mov x1, x22
    adrp x2, sa_color
    add x2, x2, :lo12:sa_color
    mov w3, #5
    call str_eq_ci
    cbnz w8, _svg_apply_paint_prop.do_color

// fill
    mov x0, x21
    mov x1, x22
    adrp x2, sa_fill
    add x2, x2, :lo12:sa_fill
    mov w3, #4
    call str_eq_ci
    cbnz w8, _svg_apply_paint_prop.do_fill

// fill-rule
    mov x0, x21
    mov x1, x22
    adrp x2, sa_fill_rule
    add x2, x2, :lo12:sa_fill_rule
    mov w3, #9
    call str_eq_ci
    cbnz w8, _svg_apply_paint_prop.do_frule

// stroke
    mov x0, x21
    mov x1, x22
    adrp x2, sa_stroke
    add x2, x2, :lo12:sa_stroke
    mov w3, #6
    call str_eq_ci
    cbnz w8, _svg_apply_paint_prop.do_stroke

// stroke-width
    mov x0, x21
    mov x1, x22
    adrp x2, sa_stroke_w
    add x2, x2, :lo12:sa_stroke_w
    mov w3, #12
    call str_eq_ci
    cbnz w8, _svg_apply_paint_prop.do_sw

// opacity
    mov x0, x21
    mov x1, x22
    adrp x2, sa_opacity
    add x2, x2, :lo12:sa_opacity
    mov w3, #7
    call str_eq_ci
    cbnz w8, _svg_apply_paint_prop.do_op

// fill-opacity
    mov x0, x21
    mov x1, x22
    adrp x2, sa_fill_op
    add x2, x2, :lo12:sa_fill_op
    mov w3, #12
    call str_eq_ci
    cbnz w8, _svg_apply_paint_prop.do_fop

// stroke-opacity
    mov x0, x21
    mov x1, x22
    adrp x2, sa_stroke_op
    add x2, x2, :lo12:sa_stroke_op
    mov w3, #14
    call str_eq_ci
    cbnz w8, _svg_apply_paint_prop.do_sop

// font-size
    mov x0, x21
    mov x1, x22
    adrp x2, sa_font_size
    add x2, x2, :lo12:sa_font_size
    mov w3, #9
    call str_eq_ci
    cbnz w8, _svg_apply_paint_prop.do_fs
    b _svg_apply_paint_prop.done

_svg_apply_paint_prop.do_color:
    mov x0, x23
    mov x1, x24
    mov x2, x28
    call _svg_parse_color
    cmp w8, #1
    b.ne _svg_apply_paint_prop.done
    ldr w8, [x28]
    str w8, [x19, #88]    // mov [rbx + SST_CUR_COLOR], eax
    // cmp byte [rbx + SST_FILL_IS_CC], 0
    ldrb w14, [x19, #99]
    cbz w14, _svg_apply_paint_prop.dc_st
    str w8, [x19, #80]    // mov [rbx + SST_FILL_COL], eax
_svg_apply_paint_prop.dc_st:
    // cmp byte [rbx + SST_STROKE_IS_CC], 0
    ldrb w14, [x19, #100]
    cbz w14, _svg_apply_paint_prop.done
    str w8, [x19, #84]    // mov [rbx + SST_STROKE_COL], eax
    b _svg_apply_paint_prop.done

_svg_apply_paint_prop.do_fill:
    mov x0, x23
    mov x1, x24
    mov x2, x28
    call _svg_parse_color
    cmp w8, #2
    b.eq _svg_apply_paint_prop.fill_none
    cmp w8, #3
    b.eq _svg_apply_paint_prop.fill_cc
    cmp w8, #1
    b.ne _svg_apply_paint_prop.done
    ldr w8, [x28]
    str w8, [x19, #80]    // mov [rbx + SST_FILL_COL], eax
    mov w14, #1    // mov byte [rbx + SST_HAS_FILL], 1
    strb w14, [x19, #96]
    strb wzr, [x19, #99]    // mov byte [rbx + SST_FILL_IS_CC], 0
    b _svg_apply_paint_prop.done
_svg_apply_paint_prop.fill_cc:
    ldr w8, [x19, #88]    // mov eax, [rbx + SST_CUR_COLOR]
    str w8, [x19, #80]    // mov [rbx + SST_FILL_COL], eax
    mov w14, #1    // mov byte [rbx + SST_HAS_FILL], 1
    strb w14, [x19, #96]
    mov w14, #1    // mov byte [rbx + SST_FILL_IS_CC], 1
    strb w14, [x19, #99]
    b _svg_apply_paint_prop.done
_svg_apply_paint_prop.fill_none:
    strb wzr, [x19, #96]    // mov byte [rbx + SST_HAS_FILL], 0
    strb wzr, [x19, #99]    // mov byte [rbx + SST_FILL_IS_CC], 0
    b _svg_apply_paint_prop.done

_svg_apply_paint_prop.do_frule:
// Trim whitespace from val
_svg_apply_paint_prop.fr_tl:
    cbz x24, _svg_apply_paint_prop.done
    ldrb w14, [x23]
    cmp w14, #32
    b.hi _svg_apply_paint_prop.fr_tr
    add x23, x23, #1
    sub x24, x24, #1
    b _svg_apply_paint_prop.fr_tl
_svg_apply_paint_prop.fr_tr:
    cbz x24, _svg_apply_paint_prop.done
    add x16, x23, x24
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi _svg_apply_paint_prop.fr_cmp
    sub x24, x24, #1
    b _svg_apply_paint_prop.fr_tr
_svg_apply_paint_prop.fr_cmp:
    mov x0, x23
    mov x1, x24
    adrp x2, sv_evenodd
    add x2, x2, :lo12:sv_evenodd
    mov w3, #7
    call str_eq_ci
    cbz w8, _svg_apply_paint_prop.fr_nz
    mov w14, #1    // mov byte [rbx + SST_FILL_RULE], 1
    strb w14, [x19, #98]
    b _svg_apply_paint_prop.done
_svg_apply_paint_prop.fr_nz:
    mov x0, x23
    mov x1, x24
    adrp x2, sv_nonzero
    add x2, x2, :lo12:sv_nonzero
    mov w3, #7
    call str_eq_ci
    cbz w8, _svg_apply_paint_prop.done
    strb wzr, [x19, #98]    // mov byte [rbx + SST_FILL_RULE], 0
    b _svg_apply_paint_prop.done

_svg_apply_paint_prop.do_stroke:
    mov x0, x23
    mov x1, x24
    mov x2, x28
    call _svg_parse_color
    cmp w8, #2
    b.eq _svg_apply_paint_prop.stroke_none
    cmp w8, #3
    b.eq _svg_apply_paint_prop.stroke_cc
    cmp w8, #1
    b.ne _svg_apply_paint_prop.done
    ldr w8, [x28]
    str w8, [x19, #84]    // mov [rbx + SST_STROKE_COL], eax
    mov w14, #1    // mov byte [rbx + SST_HAS_STROKE], 1
    strb w14, [x19, #97]
    strb wzr, [x19, #100]    // mov byte [rbx + SST_STROKE_IS_CC], 0
    b _svg_apply_paint_prop.done
_svg_apply_paint_prop.stroke_cc:
    ldr w8, [x19, #88]    // mov eax, [rbx + SST_CUR_COLOR]
    str w8, [x19, #84]    // mov [rbx + SST_STROKE_COL], eax
    mov w14, #1    // mov byte [rbx + SST_HAS_STROKE], 1
    strb w14, [x19, #97]
    mov w14, #1    // mov byte [rbx + SST_STROKE_IS_CC], 1
    strb w14, [x19, #100]
    b _svg_apply_paint_prop.done
_svg_apply_paint_prop.stroke_none:
    strb wzr, [x19, #97]    // mov byte [rbx + SST_HAS_STROKE], 0
    strb wzr, [x19, #100]    // mov byte [rbx + SST_STROKE_IS_CC], 0
    b _svg_apply_paint_prop.done

_svg_apply_paint_prop.do_sw:
    mov x0, x23
    mov x1, x24
    add x2, x28, #8
    call _svg_parse_double
    ldr x14, [x28, #8]
    cbz x14, _svg_apply_paint_prop.done
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x19, #48]    // movsd [rbx + SST_STROKE_W], xmm0
    b _svg_apply_paint_prop.done

_svg_apply_paint_prop.do_op:
    mov x0, x23
    mov x1, x24
    add x2, x28, #8
    call _svg_parse_double
    ldr x14, [x28, #8]
    cbz x14, _svg_apply_paint_prop.done
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    adrp x16, svg_d1
    ldr d16, [x16, :lo12:svg_d1]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    ldr d16, [x19, #56]    // mulsd xmm0, [rbx + SST_OPACITY]
    fmul d0, d0, d16
    str d0, [x19, #56]    // movsd [rbx + SST_OPACITY], xmm0
    b _svg_apply_paint_prop.done

_svg_apply_paint_prop.do_fop:
    mov x0, x23
    mov x1, x24
    add x2, x28, #8
    call _svg_parse_double
    ldr x14, [x28, #8]
    cbz x14, _svg_apply_paint_prop.done
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    adrp x16, svg_d1
    ldr d16, [x16, :lo12:svg_d1]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x19, #64]    // movsd [rbx + SST_FILL_OP], xmm0
    b _svg_apply_paint_prop.done

_svg_apply_paint_prop.do_sop:
    mov x0, x23
    mov x1, x24
    add x2, x28, #8
    call _svg_parse_double
    ldr x14, [x28, #8]
    cbz x14, _svg_apply_paint_prop.done
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    adrp x16, svg_d1
    ldr d16, [x16, :lo12:svg_d1]
    fcmgt d17, d16, d0
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    str d0, [x19, #72]    // movsd [rbx + SST_STROKE_OP], xmm0
    b _svg_apply_paint_prop.done

_svg_apply_paint_prop.do_fs:
    mov x0, x23
    mov x1, x24
    add x2, x28, #8
    call _svg_parse_double
    ldr x14, [x28, #8]
    cbz x14, _svg_apply_paint_prop.done
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt14
    mov w8, #0x80000000
.Lt14:
    cmp w8, #8
    b.ge _svg_apply_paint_prop.fs_hi
    mov w8, #8
_svg_apply_paint_prop.fs_hi:
    cmp w8, #72
    b.le _svg_apply_paint_prop.fs_st
    mov w8, #72
_svg_apply_paint_prop.fs_st:
    str w8, [x19, #92]    // mov [rbx + SST_FONT_SIZE], eax

_svg_apply_paint_prop.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_apply_style_str(rdi=str, rsi=len)
// Parses semicolon-separated inline CSS style="fill:...;stroke:...;transform:..."
// ============================================================================
_svg_apply_style_str:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov w23, #0
_svg_apply_style_str.loop:
    cmp x23, x22
    b.hs _svg_apply_style_str.done
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.ls _svg_apply_style_str.inc
    ldrb w14, [x21, x23]
    cmp w14, #59
    b.eq _svg_apply_style_str.inc
    mov x24, x23
_svg_apply_style_str.fc:
    cmp x23, x22
    b.hs _svg_apply_style_str.done
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #58
    b.eq _svg_apply_style_str.got_c
    and w14, w8, #0xff
    cmp w14, #59
    b.eq _svg_apply_style_str.inc
    add x23, x23, #1
    b _svg_apply_style_str.fc
_svg_apply_style_str.got_c:
    mov x19, x23
    sub x19, x19, x24    // prop_len
    add x23, x23, #1
    mov x4, x23    // val_start
_svg_apply_style_str.fs:
    cmp x23, x22
    b.hs _svg_apply_style_str.got_v
    ldrb w14, [x21, x23]
    cmp w14, #59
    b.eq _svg_apply_style_str.got_v
    add x23, x23, #1
    b _svg_apply_style_str.fs
_svg_apply_style_str.got_v:
    mov x3, x23
    sub x3, x3, x4    // val_len
    add x8, x21, x24
_svg_apply_style_str.tp:
    cbz x19, _svg_apply_style_str.loop
    add x16, x8, x19
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi _svg_apply_style_str.tp_ok
    sub x19, x19, #1
    b _svg_apply_style_str.tp
_svg_apply_style_str.tp_ok:
// Check if prop == "transform"
    stp x19, x8, [x28, #-16]!
    stp x3, x4, [x28, #-16]!
    mov x0, x8
    mov x1, x19
    adrp x2, sa_transform
    add x2, x2, :lo12:sa_transform
    mov w3, #9
    call str_eq_ci
    mov w5, w8
    ldp x3, x4, [x28], #16
    ldp x19, x8, [x28], #16
    cbz w5, _svg_apply_style_str.paint_prop
    add x0, x21, x4
    mov x1, x3
    call _svg_apply_transform
    b _svg_apply_style_str.loop
_svg_apply_style_str.paint_prop:
    mov x0, x8
    mov x1, x19
    add x2, x21, x4
    call _svg_apply_paint_prop
    b _svg_apply_style_str.loop
_svg_apply_style_str.inc:
    add x23, x23, #1
    b _svg_apply_style_str.loop
_svg_apply_style_str.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_apply_common_attrs()
// Applies transform, presentation attributes, and inline style from g_svg_attrs.
// ============================================================================
_svg_apply_common_attrs:
    str x19, [x28, #-8]!
    sub x28, x28, #24
// Check transform attribute
    adrp x0, sa_transform
    add x0, x0, :lo12:sa_transform
    mov w1, #9
    mov x2, x28
    add x3, x28, #8
    call _svg_find_attr
    cbz w8, _svg_apply_common_attrs.attrs_loop_init
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call _svg_apply_transform

_svg_apply_common_attrs.attrs_loop_init:
    mov w19, #0
_svg_apply_common_attrs.aloop:
    adrp x16, g_svg_attr_cnt
    ldr w15, [x16, :lo12:g_svg_attr_cnt]
    cmp w19, w15
    b.hs _svg_apply_common_attrs.chk_style
    mov x8, x19
    lsl x8, x8, #5
    adrp x4, g_svg_attrs
    add x4, x4, :lo12:g_svg_attrs
    add x4, x4, x8
    ldr x0, [x4]    // mov rdi, [r8 + XA_NPTR]
    ldr x1, [x4, #8]    // mov rsi, [r8 + XA_NLEN]
    ldr x2, [x4, #16]    // mov rdx, [r8 + XA_VPTR]
    ldr x3, [x4, #24]    // mov rcx, [r8 + XA_VLEN]
    call _svg_apply_paint_prop
    add w19, w19, #1
    b _svg_apply_common_attrs.aloop

_svg_apply_common_attrs.chk_style:
    adrp x0, sa_style
    add x0, x0, :lo12:sa_style
    mov w1, #5
    mov x2, x28
    add x3, x28, #8
    call _svg_find_attr
    cbz w8, _svg_apply_common_attrs.done
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call _svg_apply_style_str
_svg_apply_common_attrs.done:
    add x28, x28, #24
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_extract_style_dim(rdi=style_ptr, rsi=style_len, rdx=prop, ecx=plen) -> xmm0
// Extracts width/height CSS length from inline style="..." attribute (0.0 if none).
// ============================================================================
_svg_extract_style_dim:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x21, x0
    mov x22, x1
    str x2, [x28]    // prop_ptr
    str w3, [x28, #8]    // prop_len
    mov w23, #0
_svg_extract_style_dim.loop:
    cmp x23, x22
    b.hs _svg_extract_style_dim.none
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.ls _svg_extract_style_dim.inc
    ldrb w14, [x21, x23]
    cmp w14, #59
    b.eq _svg_extract_style_dim.inc
    mov x24, x23
_svg_extract_style_dim.fc:
    cmp x23, x22
    b.hs _svg_extract_style_dim.none
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #58
    b.eq _svg_extract_style_dim.got_c
    and w14, w8, #0xff
    cmp w14, #59
    b.eq _svg_extract_style_dim.inc
    add x23, x23, #1
    b _svg_extract_style_dim.fc
_svg_extract_style_dim.got_c:
    mov x19, x23
    sub x19, x19, x24
    add x23, x23, #1
    mov x4, x23
_svg_extract_style_dim.fs:
    cmp x23, x22
    b.hs _svg_extract_style_dim.got_v
    ldrb w14, [x21, x23]
    cmp w14, #59
    b.eq _svg_extract_style_dim.got_v
    add x23, x23, #1
    b _svg_extract_style_dim.fs
_svg_extract_style_dim.got_v:
    mov x5, x23
    sub x5, x5, x4    // val_len
    add x8, x21, x24
_svg_extract_style_dim.tp:
    cbz x19, _svg_extract_style_dim.loop
    add x16, x8, x19
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi _svg_extract_style_dim.tp_ok
    sub x19, x19, #1
    b _svg_extract_style_dim.tp
_svg_extract_style_dim.tp_ok:
    str x4, [x28, #16]
    str x5, [x28, #24]
    mov x0, x8
    mov x1, x19
    ldr x2, [x28]
    ldr w3, [x28, #8]
    call str_eq_ci
    cbz w8, _svg_extract_style_dim.loop
    ldr x4, [x28, #16]
    add x0, x21, x4
    ldr x1, [x28, #24]
    adrp x16, g_svg_em_px
    ldr d0, [x16, :lo12:g_svg_em_px]
    call _svg_parse_length
    b _svg_extract_style_dim.done
_svg_extract_style_dim.inc:
    add x23, x23, #1
    b _svg_extract_style_dim.loop
_svg_extract_style_dim.none:
    movi v0.2d, #0
_svg_extract_style_dim.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_draw_rect()
// Renders <rect x y width height rx ry> (symmetrical rounded or sharp).
// ============================================================================
_svg_draw_rect:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #80    // 3 pushes + ret + 80 = 112 (16-byte aligned)
// [rbp-24]=x, [rbp-32]=y, [rbp-40]=w, [rbp-48]=h, [rbp-56]=rx, [rbp-64]=ry
// [rbp-72]=px, [rbp-80]=py, [rbp-88]=fx, [rbp-96]=fy
    adrp x0, sa_x
    add x0, x0, :lo12:sa_x
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x20, #-24]
    adrp x0, sa_y
    add x0, x0, :lo12:sa_y
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x20, #-32]
    adrp x0, sa_width
    add x0, x0, :lo12:sa_width
    mov w1, #5
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x20, #-40]
    adrp x0, sa_height
    add x0, x0, :lo12:sa_height
    mov w1, #6
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x20, #-48]

    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_draw_rect.done
    ldr d0, [x20, #-40]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_draw_rect.done

// Parse rx and ry with SVG default cross-fallback
    adrp x0, sa_rx
    add x0, x0, :lo12:sa_rx
    mov w1, #2
    adrp x16, svg_dneg1
    ldr d0, [x16, :lo12:svg_dneg1]
    call _svg_attr_double
    str d0, [x20, #-56]
    adrp x0, sa_ry
    add x0, x0, :lo12:sa_ry
    mov w1, #2
    adrp x16, svg_dneg1
    ldr d0, [x16, :lo12:svg_dneg1]
    call _svg_attr_double
    str d0, [x20, #-64]

    ldr d4, [x20, #-56]
    ldr d5, [x20, #-64]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d4, d16
    b.ge _svg_draw_rect.rx_ok
// rx omitted
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d5, d16
    b.lt _svg_draw_rect.both_zero
    mov v4.16b, v5.16b
    b _svg_draw_rect.ry_ok
_svg_draw_rect.rx_ok:
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d5, d16
    b.ge _svg_draw_rect.ry_ok
    mov v5.16b, v4.16b
    b _svg_draw_rect.ry_ok
_svg_draw_rect.both_zero:
    movi v4.2d, #0
    movi v5.2d, #0
_svg_draw_rect.ry_ok:
    str d4, [x20, #-56]
    str d5, [x20, #-64]

    adrp x16, g_svg_edge_cnt
    str wzr, [x16, :lo12:g_svg_edge_cnt]
    adrp x16, g_svg_seg_cnt
    str wzr, [x16, :lo12:g_svg_seg_cnt]

    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d4, d16
    b.le _svg_draw_rect.sharp
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d5, d16
    b.gt _svg_draw_rect.rounded

_svg_draw_rect.sharp:
    ldr d0, [x20, #-24]
    ldr d1, [x20, #-32]
    mov v2.d[0], v0.d[0]
    ldr d16, [x20, #-40]
    fadd d2, d2, d16
    mov v3.d[0], v1.d[0]
    call _svg_add_seg

    ldr d0, [x20, #-24]
    ldr d16, [x20, #-40]
    fadd d0, d0, d16
    ldr d1, [x20, #-32]
    mov v2.d[0], v0.d[0]
    mov v3.d[0], v1.d[0]
    ldr d16, [x20, #-48]
    fadd d3, d3, d16
    call _svg_add_seg

    ldr d0, [x20, #-24]
    ldr d16, [x20, #-40]
    fadd d0, d0, d16
    ldr d1, [x20, #-32]
    ldr d16, [x20, #-48]
    fadd d1, d1, d16
    ldr d2, [x20, #-24]
    mov v3.d[0], v1.d[0]
    call _svg_add_seg

    ldr d0, [x20, #-24]
    ldr d1, [x20, #-32]
    ldr d16, [x20, #-48]
    fadd d1, d1, d16
    mov v2.d[0], v0.d[0]
    ldr d3, [x20, #-32]
    call _svg_add_seg
    b _svg_draw_rect.raster

_svg_draw_rect.rounded:
// Clamp rx <= w/2, ry <= h/2
    ldr d0, [x20, #-40]
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d0, d0, d16
    fcmgt d17, d0, d4
    bsl v17.8b, v4.8b, v0.8b
    fmov d4, d17
    str d4, [x20, #-56]
    ldr d0, [x20, #-48]
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d0, d0, d16
    fcmgt d17, d0, d5
    bsl v17.8b, v5.8b, v0.8b
    fmov d5, d17
    str d5, [x20, #-64]

// Emit 4 symmetric quarter-arcs (9 vertices each = 36 total), then close
    mov w21, #0    // have_prev = 0
    mov w19, #0    // q = 0..3 (BR, BL, TL, TR)
_svg_draw_rect.q_loop:
    cmp w19, #4
    b.ge _svg_draw_rect.rr_close
    mov w3, w19
    lsl w3, w3, #3    // start angle index = q * 8
    add w2, w3, #8    // end angle index = q * 8 + 8 (inclusive)
_svg_draw_rect.a_loop:
    cmp w3, w2
    b.gt _svg_draw_rect.q_next
    mov w8, w3
    and w8, w8, #0x1f
    adrp x4, svg_cos32
    add x4, x4, :lo12:svg_cos32
    adrp x5, svg_sin32
    add x5, x5, :lo12:svg_sin32
    ldr d2, [x4, x8, lsl #3]
    ldr d16, [x20, #-56]
    fmul d2, d2, d16
    ldr d3, [x5, x8, lsl #3]
    ldr d16, [x20, #-64]
    fmul d3, d3, d16

    cbz w19, _svg_draw_rect.c_br
    cmp w19, #1
    b.eq _svg_draw_rect.c_bl
    cmp w19, #2
    b.eq _svg_draw_rect.c_tl
// TR: (x + w - rx, y + ry)
    ldr d0, [x20, #-24]
    ldr d16, [x20, #-40]
    fadd d0, d0, d16
    ldr d16, [x20, #-56]
    fsub d0, d0, d16
    ldr d1, [x20, #-32]
    ldr d16, [x20, #-64]
    fadd d1, d1, d16
    b _svg_draw_rect.c_add
_svg_draw_rect.c_br:
    ldr d0, [x20, #-24]
    ldr d16, [x20, #-40]
    fadd d0, d0, d16
    ldr d16, [x20, #-56]
    fsub d0, d0, d16
    ldr d1, [x20, #-32]
    ldr d16, [x20, #-48]
    fadd d1, d1, d16
    ldr d16, [x20, #-64]
    fsub d1, d1, d16
    b _svg_draw_rect.c_add
_svg_draw_rect.c_bl:
    ldr d0, [x20, #-24]
    ldr d16, [x20, #-56]
    fadd d0, d0, d16
    ldr d1, [x20, #-32]
    ldr d16, [x20, #-48]
    fadd d1, d1, d16
    ldr d16, [x20, #-64]
    fsub d1, d1, d16
    b _svg_draw_rect.c_add
_svg_draw_rect.c_tl:
    ldr d0, [x20, #-24]
    ldr d16, [x20, #-56]
    fadd d0, d0, d16
    ldr d1, [x20, #-32]
    ldr d16, [x20, #-64]
    fadd d1, d1, d16
_svg_draw_rect.c_add:
    fadd d2, d2, d0
    fadd d3, d3, d1
    cbz w21, _svg_draw_rect.rr_first
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    str d2, [x20, #-72]
    str d3, [x20, #-80]
    stp x2, x3, [x28, #-16]!
    call _svg_add_seg
    ldp x2, x3, [x28], #16
    b _svg_draw_rect.a_next
_svg_draw_rect.rr_first:
    str d2, [x20, #-72]
    str d3, [x20, #-80]
    str d2, [x20, #-88]
    str d3, [x20, #-96]
    mov w21, #1
_svg_draw_rect.a_next:
    add w3, w3, #1
    b _svg_draw_rect.a_loop
_svg_draw_rect.q_next:
    add w19, w19, #1
    b _svg_draw_rect.q_loop

_svg_draw_rect.rr_close:
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    ldr d2, [x20, #-88]
    ldr d3, [x20, #-96]
    call _svg_add_seg

_svg_draw_rect.raster:
    call _svg_fill_edges
    call _svg_stroke_segs
_svg_draw_rect.done:
    add x28, x28, #80
    ldp x21, x19, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Internal: _svg_draw_ellipse_common(xmm0=cx, xmm1=cy, xmm2=rx, xmm3=ry)
// ============================================================================
_svg_draw_ellipse_common:
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d2, d16
    b.le _svg_draw_ellipse_common.ret_now
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d3, d16
    b.le _svg_draw_ellipse_common.ret_now
    str x19, [x28, #-8]!
    sub x28, x28, #64
    str d0, [x28]
    str d1, [x28, #8]
    str d2, [x28, #16]
    str d3, [x28, #24]

    adrp x16, g_svg_edge_cnt
    str wzr, [x16, :lo12:g_svg_edge_cnt]
    adrp x16, g_svg_seg_cnt
    str wzr, [x16, :lo12:g_svg_seg_cnt]

    mov w19, #0
_svg_draw_ellipse_common.el_loop:
    cmp w19, #33
    b.ge _svg_draw_ellipse_common.el_rast
    mov w8, w19
    and w8, w8, #0x1f
    adrp x4, svg_cos32
    add x4, x4, :lo12:svg_cos32
    adrp x5, svg_sin32
    add x5, x5, :lo12:svg_sin32
    ldr d2, [x4, x8, lsl #3]
    ldr d16, [x28, #16]
    fmul d2, d2, d16
    ldr d16, [x28]
    fadd d2, d2, d16
    ldr d3, [x5, x8, lsl #3]
    ldr d16, [x28, #24]
    fmul d3, d3, d16
    ldr d16, [x28, #8]
    fadd d3, d3, d16
    cbz w19, _svg_draw_ellipse_common.el_first
    ldr d0, [x28, #32]
    ldr d1, [x28, #40]
    str d2, [x28, #32]
    str d3, [x28, #40]
    call _svg_add_seg
    b _svg_draw_ellipse_common.el_next
_svg_draw_ellipse_common.el_first:
    str d2, [x28, #32]
    str d3, [x28, #40]
_svg_draw_ellipse_common.el_next:
    add w19, w19, #1
    b _svg_draw_ellipse_common.el_loop

_svg_draw_ellipse_common.el_rast:
    call _svg_fill_edges
    call _svg_stroke_segs
    add x28, x28, #64
    ldr x19, [x28], #8
_svg_draw_ellipse_common.ret_now:
    return

// ============================================================================
// Internal: _svg_draw_circle() / _svg_draw_ellipse() / _svg_draw_line()
// ============================================================================
_svg_draw_circle:
    sub x28, x28, #40
    adrp x0, sa_cx
    add x0, x0, :lo12:sa_cx
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28]
    adrp x0, sa_cy
    add x0, x0, :lo12:sa_cy
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28, #8]
    adrp x0, sa_r
    add x0, x0, :lo12:sa_r
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    mov v2.16b, v0.16b
    mov v3.16b, v0.16b
    ldr d0, [x28]
    ldr d1, [x28, #8]
    call _svg_draw_ellipse_common
    add x28, x28, #40
    return

_svg_draw_ellipse:
    sub x28, x28, #40
    adrp x0, sa_cx
    add x0, x0, :lo12:sa_cx
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28]
    adrp x0, sa_cy
    add x0, x0, :lo12:sa_cy
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28, #8]
    adrp x0, sa_rx
    add x0, x0, :lo12:sa_rx
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28, #16]
    adrp x0, sa_ry
    add x0, x0, :lo12:sa_ry
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    mov v3.16b, v0.16b
    ldr d0, [x28]
    ldr d1, [x28, #8]
    ldr d2, [x28, #16]
    call _svg_draw_ellipse_common
    add x28, x28, #40
    return

_svg_draw_line:
    sub x28, x28, #40
    adrp x0, sa_x1
    add x0, x0, :lo12:sa_x1
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28]
    adrp x0, sa_y1
    add x0, x0, :lo12:sa_y1
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28, #8]
    adrp x0, sa_x2
    add x0, x0, :lo12:sa_x2
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28, #16]
    adrp x0, sa_y2
    add x0, x0, :lo12:sa_y2
    mov w1, #2
    movi v0.2d, #0
    call _svg_attr_double
    mov v3.16b, v0.16b
    adrp x16, g_svg_edge_cnt
    str wzr, [x16, :lo12:g_svg_edge_cnt]
    adrp x16, g_svg_seg_cnt
    str wzr, [x16, :lo12:g_svg_seg_cnt]
    ldr d0, [x28]
    ldr d1, [x28, #8]
    ldr d2, [x28, #16]
    call _svg_add_seg
// Inside <use>/<symbol> with CSS-styled stroke (e.g. Feather/Lucide icons), fall back to currentColor
    adrp x16, g_svg_use_dep
    ldr w14, [x16, :lo12:g_svg_use_dep]
    cmp w14, #0
    b.le _svg_draw_line.dl_stroke
    call _svg_cur_state
    // cmp byte [rax + SST_HAS_STROKE], 0
    ldrb w14, [x8, #97]
    cbnz w14, _svg_draw_line.dl_stroke
    mov w14, #1    // mov byte [rax + SST_HAS_STROKE], 1
    strb w14, [x8, #97]
    mov w14, #1    // mov byte [rax + SST_STROKE_IS_CC], 1
    strb w14, [x8, #100]
    adrp x16, svg_d2
    ldr d0, [x16, :lo12:svg_d2]
    str d0, [x8, #48]    // movsd [rax + SST_STROKE_W], xmm0
_svg_draw_line.dl_stroke:
    call _svg_stroke_segs
    add x28, x28, #40
    return

// ============================================================================
// Internal: _svg_draw_poly(edi=close_flag: 0=polyline, 1=polygon)
// ============================================================================
_svg_draw_poly:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64
    mov w19, w0

    adrp x0, sa_points
    add x0, x0, :lo12:sa_points
    mov w1, #6
    mov x2, x28
    add x3, x28, #8
    call _svg_find_attr
    cbz w8, _svg_draw_poly.done

    ldr x21, [x28]
    ldr x22, [x28, #8]
    mov w23, #0
    mov w24, #0
    adrp x16, g_svg_edge_cnt
    str wzr, [x16, :lo12:g_svg_edge_cnt]
    adrp x16, g_svg_seg_cnt
    str wzr, [x16, :lo12:g_svg_seg_cnt]

_svg_draw_poly.loop:
    cmp w24, #4096    // cmp r15d, SVG_MAX_EDGES
    b.ge _svg_draw_poly.finish
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    add x2, x28, #16
    call _svg_parse_double
    ldr x14, [x28, #16]
    cbz x14, _svg_draw_poly.finish
    str d0, [x28, #56]
    ldr x15, [x28, #16]
    add x23, x23, x15

    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    add x2, x28, #16
    call _svg_parse_double
    ldr x14, [x28, #16]
    cbz x14, _svg_draw_poly.finish
    ldr x15, [x28, #16]
    add x23, x23, x15
    mov v3.16b, v0.16b
    ldr d2, [x28, #56]

    cbz w24, _svg_draw_poly.first_pt
    ldr d0, [x28, #40]
    ldr d1, [x28, #48]
    str d2, [x28, #40]
    str d3, [x28, #48]
    call _svg_add_seg
    add w24, w24, #1
    b _svg_draw_poly.loop
_svg_draw_poly.first_pt:
    str d2, [x28, #24]
    str d3, [x28, #32]
    str d2, [x28, #40]
    str d3, [x28, #48]
    add w24, w24, #1
    b _svg_draw_poly.loop

_svg_draw_poly.finish:
    cmp w24, #2
    b.lt _svg_draw_poly.done
    cbz w19, _svg_draw_poly.rast
    ldr d0, [x28, #40]
    ldr d1, [x28, #48]
    ldr d2, [x28, #24]
    ldr d3, [x28, #32]
    call _svg_add_seg
_svg_draw_poly.rast:
    cbz w19, _svg_draw_poly.only_stroke
    call _svg_fill_edges
    b _svg_draw_poly.do_stroke_poly
_svg_draw_poly.only_stroke:
    adrp x16, g_svg_use_dep
    ldr w14, [x16, :lo12:g_svg_use_dep]
    cmp w14, #0
    b.le _svg_draw_poly.do_stroke_poly
    call _svg_cur_state
    // cmp byte [rax + SST_HAS_STROKE], 0
    ldrb w14, [x8, #97]
    cbnz w14, _svg_draw_poly.do_stroke_poly
    mov w14, #1    // mov byte [rax + SST_HAS_STROKE], 1
    strb w14, [x8, #97]
    mov w14, #1    // mov byte [rax + SST_STROKE_IS_CC], 1
    strb w14, [x8, #100]
    adrp x16, svg_d2
    ldr d0, [x16, :lo12:svg_d2]
    str d0, [x8, #48]    // movsd [rax + SST_STROKE_W], xmm0
_svg_draw_poly.do_stroke_poly:
    call _svg_stroke_segs
_svg_draw_poly.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_flatten_quad(xmm0=x0,xmm1=y0,xmm2=cx,xmm3=cy,xmm4=x2,xmm5=y2)
// ============================================================================
_svg_flatten_quad:
    sub x28, x28, #88
    str d0, [x28]
    str d1, [x28, #8]
    str d2, [x28, #16]
    str d3, [x28, #24]
    str d4, [x28, #32]
    str d5, [x28, #40]
    str d0, [x28, #48]
    str d1, [x28, #56]
    mov w14, #1
    str w14, [x28, #64]
_svg_flatten_quad.ql:
    ldr w8, [x28, #64]
    cmp w8, #8
    b.gt _svg_flatten_quad.qd
    scvtf d6, w8
    adrp x16, svg_dinv8
    ldr d16, [x16, :lo12:svg_dinv8]
    fmul d6, d6, d16
    adrp x16, svg_d1
    ldr d7, [x16, :lo12:svg_d1]
    fsub d7, d7, d6
    mov v8.d[0], v7.d[0]
    fmul d8, d8, d7
    mov v9.d[0], v7.d[0]
    fmul d9, d9, d6
    fadd d9, d9, d9
    mov v10.d[0], v6.d[0]
    fmul d10, d10, d6

    ldr d2, [x28]
    fmul d2, d2, d8
    ldr d0, [x28, #16]
    fmul d0, d0, d9
    fadd d2, d2, d0
    ldr d0, [x28, #32]
    fmul d0, d0, d10
    fadd d2, d2, d0

    ldr d3, [x28, #8]
    fmul d3, d3, d8
    ldr d1, [x28, #24]
    fmul d1, d1, d9
    fadd d3, d3, d1
    ldr d1, [x28, #40]
    fmul d1, d1, d10
    fadd d3, d3, d1

    str d2, [x28, #72]
    str d3, [x28, #80]
    ldr d0, [x28, #48]
    ldr d1, [x28, #56]
    call _svg_add_seg
    ldr d2, [x28, #72]
    ldr d3, [x28, #80]
    str d2, [x28, #48]
    str d3, [x28, #56]
    ldr w14, [x28, #64]
    add w14, w14, #1
    str w14, [x28, #64]
    b _svg_flatten_quad.ql
_svg_flatten_quad.qd:
    add x28, x28, #88
    return

// ============================================================================
// Internal: _svg_flatten_cubic(rdi=pts_ptr: 8 doubles x0,y0,c1x,c1y,c2x,c2y,x3,y3)
// ============================================================================
_svg_flatten_cubic:
    str x19, [x28, #-8]!
    sub x28, x28, #48
    mov x19, x0
    ldr d0, [x19]
    ldr d1, [x19, #8]
    str d0, [x28]
    str d1, [x28, #8]
    mov w14, #1
    str w14, [x28, #32]
_svg_flatten_cubic.cl:
    ldr w8, [x28, #32]
    cmp w8, #12
    b.gt _svg_flatten_cubic.cd
    scvtf d6, w8
    adrp x16, svg_dinv12
    ldr d16, [x16, :lo12:svg_dinv12]
    fmul d6, d6, d16
    adrp x16, svg_d1
    ldr d7, [x16, :lo12:svg_d1]
    fsub d7, d7, d6
    mov v8.d[0], v7.d[0]
    fmul d8, d8, d7
    mov v9.d[0], v8.d[0]
    fmul d8, d8, d7
    fmul d9, d9, d6
    adrp x16, svg_d3
    ldr d16, [x16, :lo12:svg_d3]
    fmul d9, d9, d16
    mov v10.d[0], v6.d[0]
    fmul d10, d10, d6
    mov v11.d[0], v10.d[0]
    fmul d10, d10, d7
    adrp x16, svg_d3
    ldr d16, [x16, :lo12:svg_d3]
    fmul d10, d10, d16
    fmul d11, d11, d6

    ldr d2, [x19]
    fmul d2, d2, d8
    ldr d0, [x19, #16]
    fmul d0, d0, d9
    fadd d2, d2, d0
    ldr d0, [x19, #32]
    fmul d0, d0, d10
    fadd d2, d2, d0
    ldr d0, [x19, #48]
    fmul d0, d0, d11
    fadd d2, d2, d0

    ldr d3, [x19, #8]
    fmul d3, d3, d8
    ldr d1, [x19, #24]
    fmul d1, d1, d9
    fadd d3, d3, d1
    ldr d1, [x19, #40]
    fmul d1, d1, d10
    fadd d3, d3, d1
    ldr d1, [x19, #56]
    fmul d1, d1, d11
    fadd d3, d3, d1

    str d2, [x28, #16]
    str d3, [x28, #24]
    ldr d0, [x28]
    ldr d1, [x28, #8]
    call _svg_add_seg
    ldr d2, [x28, #16]
    ldr d3, [x28, #24]
    str d2, [x28]
    str d3, [x28, #8]
    ldr w14, [x28, #32]
    add w14, w14, #1
    str w14, [x28, #32]
    b _svg_flatten_cubic.cl
_svg_flatten_cubic.cd:
    add x28, x28, #48
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_flatten_arc(rdi=arc_params_ptr)
// W3C SVG 1.1 Appendix F.6.5/F.6.6 Endpoint-to-Center Elliptical Arc conversion
// flattened into 4..16 polyline segments.
// arc_params layout (64 bytes):
//   [0]=x1, [8]=y1, [16]=rx, [24]=ry, [32]=phi_deg, [40]=x2, [48]=y2,
//   [56]=large_arc (dword), [60]=sweep (dword)
// ============================================================================
_svg_flatten_arc:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #200    // 4 pushes + ret + 200 = 240 (16-byte aligned)
    mov x19, x0

// Local slots off rbp (starting at rbp-40 down to rbp-224):
// -40: rx, -48: ry, -56: sin_p, -64: cos_p
// -72: x1p, -80: y1p, -88: cxp, -96: cyp
// -104: cx, -112: cy, -120: theta1, -128: dtheta
// -136: ux, -144: uy, -152: vx, -160: vy
// -168: prev_x, -176: prev_y, -184: nx, -192: ny
// -200: inv_n (double)

// Check x1 == x2 && y1 == y2 -> zero-length arc
    ldr d0, [x19]    // x1
    ldr d1, [x19, #8]    // y1
    ldr d2, [x19, #40]    // x2
    ldr d3, [x19, #48]    // y2
    fcmp d0, d2
    b.vs .Lt15
    b.ne _svg_flatten_arc.not_same
.Lt15:
    fcmp d1, d3
    b.eq _svg_flatten_arc.done
    b.vs _svg_flatten_arc.done
_svg_flatten_arc.not_same:

// rx = |rx|, ry = |ry|
    ldr d4, [x19, #16]
    adrp x16, svg_sign_mask
    ldr q16, [x16, :lo12:svg_sign_mask]
    and v4.16b, v4.16b, v16.16b
    ldr d5, [x19, #24]
    adrp x16, svg_sign_mask
    ldr q16, [x16, :lo12:svg_sign_mask]
    and v5.16b, v5.16b, v16.16b
    adrp x16, svg_deps
    ldr d16, [x16, :lo12:svg_deps]
    fcmp d4, d16
    b.le _svg_flatten_arc.straight
    adrp x16, svg_deps
    ldr d16, [x16, :lo12:svg_deps]
    fcmp d5, d16
    b.le _svg_flatten_arc.straight
    str d4, [x20, #-40]    // rx
    str d5, [x20, #-48]    // ry

// sin_p, cos_p = sincos(deg2rad(phi_deg))
    ldr d0, [x19, #32]
    call _svg_deg_to_rad
    call _svg_sincos
    str d0, [x20, #-56]    // sin_p
    str d1, [x20, #-64]    // cos_p

// Step 1: dx2 = (x1 - x2)/2, dy2 = (y1 - y2)/2
    ldr d2, [x19]
    ldr d16, [x19, #40]
    fsub d2, d2, d16
    adrp x16, svg_dhalf    // dx2
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d2, d2, d16
    ldr d3, [x19, #8]
    ldr d16, [x19, #48]
    fsub d3, d3, d16
    adrp x16, svg_dhalf    // dy2
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d3, d3, d16

// x1p = cos_p*dx2 + sin_p*dy2
    mov v4.16b, v1.16b
    fmul d4, d4, d2
    mov v5.16b, v0.16b
    fmul d5, d5, d3
    fadd d4, d4, d5
    str d4, [x20, #-72]    // x1p

// y1p = -sin_p*dx2 + cos_p*dy2
    fmul d1, d1, d3    // cos_p*dy2
    fmul d0, d0, d2    // sin_p*dx2
    fsub d1, d1, d0
    str d1, [x20, #-80]    // y1p

// Step 2: Radius correction (F.6.6)
    ldr d6, [x20, #-40]    // rx
    fmul d6, d6, d6    // rx2
    ldr d7, [x20, #-48]    // ry
    fmul d7, d7, d7    // ry2
    mov v8.16b, v4.16b
    fmul d8, d8, d8    // x1p2
    mov v9.16b, v1.16b
    fmul d9, d9, d9    // y1p2

    mov v10.16b, v8.16b
    fdiv d10, d10, d6
    mov v11.16b, v9.16b
    fdiv d11, d11, d7
    fadd d10, d10, d11    // lambda
    adrp x16, svg_d1
    ldr d16, [x16, :lo12:svg_d1]
    fcmp d10, d16
    b.le _svg_flatten_arc.rad_ok
    fsqrt d10, d10
    ldr d0, [x20, #-40]
    fmul d0, d0, d10
    str d0, [x20, #-40]
    fmul d0, d0, d0
    mov v6.16b, v0.16b    // updated rx2
    ldr d0, [x20, #-48]
    fmul d0, d0, d10
    str d0, [x20, #-48]
    fmul d0, d0, d0
    mov v7.16b, v0.16b    // updated ry2
_svg_flatten_arc.rad_ok:

// Step 3: Center (cxp, cyp)
// den = rx2*y1p2 + ry2*x1p2
    mov v2.16b, v6.16b
    fmul d2, d2, d9    // rx2*y1p2
    mov v3.16b, v7.16b
    fmul d3, d3, d8    // ry2*x1p2
    fadd d2, d2, d3    // den
// num = rx2*ry2 - den
    mov v0.16b, v6.16b
    fmul d0, d0, d7
    fsub d0, d0, d2    // num
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmgt d17, d0, d16
    bsl v17.8b, v0.8b, v16.8b
    fmov d0, d17
    movi v1.2d, #0    // coef = 0
    adrp x16, svg_deps18
    ldr d16, [x16, :lo12:svg_deps18]
    fcmp d2, d16
    b.le _svg_flatten_arc.got_coef
    fdiv d0, d0, d2
    fsqrt d1, d0    // coef = sqrt(num/den)
_svg_flatten_arc.got_coef:
    ldr w8, [x19, #56]    // large_arc
    ldr w15, [x19, #60]    // sweep
    cmp w8, w15
    b.ne _svg_flatten_arc.coef_sign_ok
    movi v0.2d, #0
    fsub d0, d0, d1
    mov v1.16b, v0.16b    // negate coef when fA == fS
_svg_flatten_arc.coef_sign_ok:
// cxp = coef * (rx * y1p / ry)
    ldr d0, [x20, #-40]
    ldr d16, [x20, #-80]
    fmul d0, d0, d16
    ldr d16, [x20, #-48]
    fdiv d0, d0, d16
    fmul d0, d0, d1
    str d0, [x20, #-88]    // cxp
// cyp = -coef * (ry * x1p / rx)
    ldr d2, [x20, #-48]
    ldr d16, [x20, #-72]
    fmul d2, d2, d16
    ldr d16, [x20, #-40]
    fdiv d2, d2, d16
    fmul d2, d2, d1
    movi v3.2d, #0
    fsub d3, d3, d2
    str d3, [x20, #-96]    // cyp

// Step 4: (cx, cy) = R(phi)*(cxp, cyp) + midpoint
    ldr d4, [x19]
    ldr d16, [x19, #40]
    fadd d4, d4, d16
    adrp x16, svg_dhalf    // mx
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d4, d4, d16
    ldr d5, [x19, #8]
    ldr d16, [x19, #48]
    fadd d5, d5, d16
    adrp x16, svg_dhalf    // my
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d5, d5, d16

    ldr d6, [x20, #-64]    // cos_p
    fmul d6, d6, d0    // cos_p * cxp
    ldr d7, [x20, #-56]    // sin_p
    fmul d7, d7, d3    // sin_p * cyp
    fsub d6, d6, d7
    fadd d6, d6, d4
    str d6, [x20, #-104]    // cx

    ldr d6, [x20, #-56]
    fmul d6, d6, d0    // sin_p * cxp
    ldr d7, [x20, #-64]
    fmul d7, d7, d3    // cos_p * cyp
    fadd d6, d6, d7
    fadd d6, d6, d5
    str d6, [x20, #-112]    // cy

// Step 5: Compute theta1 and dtheta using atan2(cross, dot)
// ux = (x1p - cxp) / rx, uy = (y1p - cyp) / ry
    ldr d0, [x20, #-72]
    ldr d16, [x20, #-88]
    fsub d0, d0, d16
    ldr d16, [x20, #-40]
    fdiv d0, d0, d16
    str d0, [x20, #-136]    // ux
    ldr d1, [x20, #-80]
    ldr d16, [x20, #-96]
    fsub d1, d1, d16
    ldr d16, [x20, #-48]
    fdiv d1, d1, d16
    str d1, [x20, #-144]    // uy

// vx = (-x1p - cxp) / rx, vy = (-y1p - cyp) / ry
    movi v2.2d, #0
    ldr d16, [x20, #-72]
    fsub d2, d2, d16
    ldr d16, [x20, #-88]
    fsub d2, d2, d16
    ldr d16, [x20, #-40]
    fdiv d2, d2, d16
    str d2, [x20, #-152]    // vx
    movi v3.2d, #0
    ldr d16, [x20, #-80]
    fsub d3, d3, d16
    ldr d16, [x20, #-96]
    fsub d3, d3, d16
    ldr d16, [x20, #-48]
    fdiv d3, d3, d16
    str d3, [x20, #-160]    // vy

// theta1 = atan2(uy, ux)
    ldr d0, [x20, #-144]
    ldr d1, [x20, #-136]
    call _svg_atan2
    str d0, [x20, #-120]    // theta1

// dtheta = atan2(ux*vy - uy*vx, ux*vx + uy*vy)
    ldr d0, [x20, #-136]
    ldr d16, [x20, #-160]    // ux*vy
    fmul d0, d0, d16
    ldr d2, [x20, #-144]
    ldr d16, [x20, #-152]    // uy*vx
    fmul d2, d2, d16
    fsub d0, d0, d2    // cross
    ldr d1, [x20, #-136]
    ldr d16, [x20, #-152]    // ux*vx
    fmul d1, d1, d16
    ldr d2, [x20, #-144]
    ldr d16, [x20, #-160]    // uy*vy
    fmul d2, d2, d16
    fadd d1, d1, d2    // dot
    call _svg_atan2

// Adjust dtheta sign according to sweep flag
    ldr w14, [x19, #60]
    cbnz w14, _svg_flatten_arc.sw_pos
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_flatten_arc.dth_ok
    adrp x16, svg_d2pi
    ldr d16, [x16, :lo12:svg_d2pi]
    fsub d0, d0, d16
    b _svg_flatten_arc.dth_ok
_svg_flatten_arc.sw_pos:
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.ge _svg_flatten_arc.dth_ok
    adrp x16, svg_d2pi
    ldr d16, [x16, :lo12:svg_d2pi]
    fadd d0, d0, d16
_svg_flatten_arc.dth_ok:
    str d0, [x20, #-128]    // dtheta

// Choose step count N = clamp(ceil(|dtheta| / (pi/8)), 4, 16)
    adrp x16, svg_sign_mask
    ldr q16, [x16, :lo12:svg_sign_mask]
    and v0.16b, v0.16b, v16.16b
    adrp x16, svg_dpi8
    ldr d16, [x16, :lo12:svg_dpi8]
    fdiv d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w21, d0
    tbnz w12, #31, .Lt16
    mov w21, #0x80000000
.Lt16:
    add w21, w21, #1
    cmp w21, #4
    b.ge _svg_flatten_arc.n_hi
    mov w21, #4
_svg_flatten_arc.n_hi:
    cmp w21, #16
    b.le _svg_flatten_arc.n_ok
    mov w21, #16
_svg_flatten_arc.n_ok:
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    scvtf d1, w21
    fdiv d0, d0, d1
    str d0, [x20, #-200]    // inv_n = 1.0 / N

    ldr d0, [x19]
    ldr d1, [x19, #8]
    str d0, [x20, #-168]    // prev_x = x1
    str d1, [x20, #-176]    // prev_y = y1
    mov w22, #1    // i = 1..N

_svg_flatten_arc.arc_loop:
    cmp w22, w21
    b.gt _svg_flatten_arc.done
    cmp w22, w21
    b.ne _svg_flatten_arc.arc_mid
// Exact endpoint on final segment
    ldr d2, [x19, #40]
    ldr d3, [x19, #48]
    b _svg_flatten_arc.arc_emit
_svg_flatten_arc.arc_mid:
    scvtf d0, w22
    ldr d16, [x20, #-200]
    fmul d0, d0, d16
    ldr d16, [x20, #-128]
    fmul d0, d0, d16
    ldr d16, [x20, #-120]    // ang = theta1 + dtheta * (i / N)
    fadd d0, d0, d16
    call _svg_sincos    // xmm0=sa, xmm1=ca
    ldr d16, [x20, #-40]    // ex = rx * ca
    fmul d1, d1, d16
    ldr d16, [x20, #-48]    // ey = ry * sa
    fmul d0, d0, d16
// nx = cos_p*ex - sin_p*ey + cx
    ldr d2, [x20, #-64]
    fmul d2, d2, d1
    ldr d4, [x20, #-56]
    fmul d4, d4, d0
    fsub d2, d2, d4
    ldr d16, [x20, #-104]
    fadd d2, d2, d16
// ny = sin_p*ex + cos_p*ey + cy
    ldr d3, [x20, #-56]
    fmul d3, d3, d1
    ldr d4, [x20, #-64]
    fmul d4, d4, d0
    fadd d3, d3, d4
    ldr d16, [x20, #-112]
    fadd d3, d3, d16
_svg_flatten_arc.arc_emit:
    str d2, [x20, #-184]
    str d3, [x20, #-192]
    ldr d0, [x20, #-168]
    ldr d1, [x20, #-176]
    call _svg_add_seg
    ldr d2, [x20, #-184]
    ldr d3, [x20, #-192]
    str d2, [x20, #-168]
    str d3, [x20, #-176]
    add w22, w22, #1
    b _svg_flatten_arc.arc_loop

_svg_flatten_arc.straight:
    ldr d0, [x19]
    ldr d1, [x19, #8]
    ldr d2, [x19, #40]
    ldr d3, [x19, #48]
    call _svg_add_seg

_svg_flatten_arc.done:
    add x28, x28, #200
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _svg_draw_path()
// Complete SVG <path d="..."> parser & rasterizer:
//   M/m, L/l, H/h, V/v, C/c, S/s, Q/q, T/t, A/a, Z/z
// with smooth control point reflection, compact arc flags, and iteration cap.
// ============================================================================
_svg_draw_path:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #216    // 6 pushes + ret + 216 = 272 (16-byte aligned)
// [rbp-48]=d_ptr, [rbp-56]=d_len, [rbp-64]=cons
// [rbp-72]=cur_x, [rbp-80]=cur_y, [rbp-88]=start_x, [rbp-96]=start_y
// [rbp-160..rbp-97] = scratch 64B (cubic pts[8] or arc params)
// [rbp-168]=last_c2x, [rbp-176]=last_c2y
// [rbp-184]=last_qx, [rbp-192]=last_qy
// [rbp-196]=prev_cmd (dword), [rbp-200]=iter_cnt (dword)

    adrp x0, sa_d
    add x0, x0, :lo12:sa_d
    mov w1, #1
    sub x2, x20, #48
    sub x3, x20, #56
    call _svg_find_attr
    cbz w8, _svg_draw_path.done

    ldr x21, [x20, #-48]
    ldr x22, [x20, #-56]
    mov w23, #0    // pos
    mov w24, #0    // active cmd = 0
    movi v0.2d, #0
    str d0, [x20, #-72]
    str d0, [x20, #-80]
    str d0, [x20, #-88]
    str d0, [x20, #-96]
    str d0, [x20, #-168]
    str d0, [x20, #-176]
    str d0, [x20, #-184]
    str d0, [x20, #-192]
    str wzr, [x20, #-196]
    str wzr, [x20, #-200]
    adrp x16, g_svg_edge_cnt
    str wzr, [x16, :lo12:g_svg_edge_cnt]
    adrp x16, g_svg_seg_cnt
    str wzr, [x16, :lo12:g_svg_seg_cnt]

_svg_draw_path.ploop:
    ldr w8, [x20, #-200]
    cmp w8, #4096    // cmp eax, SVG_MAX_PATH_ITERS
    b.ge _svg_draw_path.prast
    add w8, w8, #1
    str w8, [x20, #-200]

_svg_draw_path.pskip:
    cmp x23, x22
    b.hs _svg_draw_path.prast
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_draw_path.ps_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq _svg_draw_path.ps_inc
    b _svg_draw_path.pchk
_svg_draw_path.ps_inc:
    add x23, x23, #1
    b _svg_draw_path.pskip

_svg_draw_path.pchk:
    mov w3, w8
    orr w3, w3, #0x20
    and w14, w3, #0xff
    cmp w14, #97
    b.lo _svg_draw_path.pdispatch
    and w14, w3, #0xff
    cmp w14, #122
    b.hi _svg_draw_path.pdispatch
    mov w24, w8    // new cmd
    add x23, x23, #1

_svg_draw_path.pdispatch:
    cmp w24, #77
    b.eq _svg_draw_path.cmd_M
    cmp w24, #109
    b.eq _svg_draw_path.cmd_m
    cmp w24, #76
    b.eq _svg_draw_path.cmd_L
    cmp w24, #108
    b.eq _svg_draw_path.cmd_l
    cmp w24, #72
    b.eq _svg_draw_path.cmd_H
    cmp w24, #104
    b.eq _svg_draw_path.cmd_h
    cmp w24, #86
    b.eq _svg_draw_path.cmd_V
    cmp w24, #118
    b.eq _svg_draw_path.cmd_v
    cmp w24, #67
    b.eq _svg_draw_path.cmd_C
    cmp w24, #99
    b.eq _svg_draw_path.cmd_c
    cmp w24, #83
    b.eq _svg_draw_path.cmd_S
    cmp w24, #115
    b.eq _svg_draw_path.cmd_s
    cmp w24, #81
    b.eq _svg_draw_path.cmd_Q
    cmp w24, #113
    b.eq _svg_draw_path.cmd_q
    cmp w24, #84
    b.eq _svg_draw_path.cmd_T
    cmp w24, #116
    b.eq _svg_draw_path.cmd_t
    cmp w24, #65
    b.eq _svg_draw_path.cmd_A
    cmp w24, #97
    b.eq _svg_draw_path.cmd_a
    cmp w24, #90
    b.eq _svg_draw_path.cmd_Z
    cmp w24, #122
    b.eq _svg_draw_path.cmd_Z
    add x23, x23, #1
    b _svg_draw_path.ploop

_svg_draw_path.cmd_M:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-72]
    str d0, [x20, #-88]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-80]
    str d0, [x20, #-96]
    mov w14, #77
    str w14, [x20, #-196]
    mov w24, #76    // subsequent pairs are implicit L
    b _svg_draw_path.ploop

_svg_draw_path.cmd_m:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-72]
    str d0, [x20, #-88]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    str d0, [x20, #-80]
    str d0, [x20, #-96]
    mov w14, #109
    str w14, [x20, #-196]
    mov w24, #108
    b _svg_draw_path.ploop

_svg_draw_path.cmd_L:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-160]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    mov v3.16b, v0.16b
    ldr d2, [x20, #-160]
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    str d2, [x20, #-72]
    str d3, [x20, #-80]
    mov w14, #76
    str w14, [x20, #-196]
    call _svg_add_seg
    b _svg_draw_path.ploop

_svg_draw_path.cmd_l:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-160]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    mov v3.16b, v0.16b
    ldr d2, [x20, #-160]
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    str d2, [x20, #-72]
    str d3, [x20, #-80]
    mov w14, #108
    str w14, [x20, #-196]
    call _svg_add_seg
    b _svg_draw_path.ploop

_svg_draw_path.cmd_H:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    mov v2.16b, v0.16b
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    mov v3.16b, v1.16b
    str d2, [x20, #-72]
    mov w14, #72
    str w14, [x20, #-196]
    call _svg_add_seg
    b _svg_draw_path.ploop

_svg_draw_path.cmd_h:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    mov v2.16b, v0.16b
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    mov v3.16b, v1.16b
    str d2, [x20, #-72]
    mov w14, #104
    str w14, [x20, #-196]
    call _svg_add_seg
    b _svg_draw_path.ploop

_svg_draw_path.cmd_V:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    mov v3.16b, v0.16b
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    mov v2.16b, v0.16b
    str d3, [x20, #-80]
    mov w14, #86
    str w14, [x20, #-196]
    call _svg_add_seg
    b _svg_draw_path.ploop

_svg_draw_path.cmd_v:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    mov v3.16b, v0.16b
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    mov v2.16b, v0.16b
    str d3, [x20, #-80]
    mov w14, #118
    str w14, [x20, #-196]
    call _svg_add_seg
    b _svg_draw_path.ploop

_svg_draw_path.cmd_Q:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-160]
    str d0, [x20, #-184]    // last_qx
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-152]
    str d0, [x20, #-192]    // last_qy
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-144]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    mov v5.16b, v0.16b
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    ldr d2, [x20, #-160]
    ldr d3, [x20, #-152]
    ldr d4, [x20, #-144]
    str d4, [x20, #-72]
    str d5, [x20, #-80]
    mov w14, #81
    str w14, [x20, #-196]
    call _svg_flatten_quad
    b _svg_draw_path.ploop

_svg_draw_path.cmd_q:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-160]
    str d0, [x20, #-184]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    str d0, [x20, #-152]
    str d0, [x20, #-192]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-144]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    mov v5.16b, v0.16b
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    ldr d2, [x20, #-160]
    ldr d3, [x20, #-152]
    ldr d4, [x20, #-144]
    str d4, [x20, #-72]
    str d5, [x20, #-80]
    mov w14, #113
    str w14, [x20, #-196]
    call _svg_flatten_quad
    b _svg_draw_path.ploop

_svg_draw_path.cmd_T:
// Reflect last quadratic control point if prev was Q/q/T/t
    ldr w8, [x20, #-196]
    orr w8, w8, #0x20
    and w14, w8, #0xff
    cmp w14, #113
    b.eq _svg_draw_path.t_refl
    and w14, w8, #0xff
    cmp w14, #116
    b.eq _svg_draw_path.t_refl
    ldr d2, [x20, #-72]
    ldr d3, [x20, #-80]
    b _svg_draw_path.t_got_c
_svg_draw_path.t_refl:
    ldr d2, [x20, #-72]
    fadd d2, d2, d2
    ldr d16, [x20, #-184]
    fsub d2, d2, d16
    ldr d3, [x20, #-80]
    fadd d3, d3, d3
    ldr d16, [x20, #-192]
    fsub d3, d3, d16
_svg_draw_path.t_got_c:
    str d2, [x20, #-160]
    str d3, [x20, #-152]
    str d2, [x20, #-184]
    str d3, [x20, #-192]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-144]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    mov v5.16b, v0.16b
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    ldr d2, [x20, #-160]
    ldr d3, [x20, #-152]
    ldr d4, [x20, #-144]
    str d4, [x20, #-72]
    str d5, [x20, #-80]
    mov w14, #84
    str w14, [x20, #-196]
    call _svg_flatten_quad
    b _svg_draw_path.ploop

_svg_draw_path.cmd_t:
    ldr w8, [x20, #-196]
    orr w8, w8, #0x20
    and w14, w8, #0xff
    cmp w14, #113
    b.eq _svg_draw_path.tr_refl
    and w14, w8, #0xff
    cmp w14, #116
    b.eq _svg_draw_path.tr_refl
    ldr d2, [x20, #-72]
    ldr d3, [x20, #-80]
    b _svg_draw_path.tr_got_c
_svg_draw_path.tr_refl:
    ldr d2, [x20, #-72]
    fadd d2, d2, d2
    ldr d16, [x20, #-184]
    fsub d2, d2, d16
    ldr d3, [x20, #-80]
    fadd d3, d3, d3
    ldr d16, [x20, #-192]
    fsub d3, d3, d16
_svg_draw_path.tr_got_c:
    str d2, [x20, #-160]
    str d3, [x20, #-152]
    str d2, [x20, #-184]
    str d3, [x20, #-192]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-144]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    mov v5.16b, v0.16b
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    ldr d2, [x20, #-160]
    ldr d3, [x20, #-152]
    ldr d4, [x20, #-144]
    str d4, [x20, #-72]
    str d5, [x20, #-80]
    mov w14, #116
    str w14, [x20, #-196]
    call _svg_flatten_quad
    b _svg_draw_path.ploop

_svg_draw_path.cmd_C:
    ldr d0, [x20, #-72]
    str d0, [x20, #-160]
    ldr d0, [x20, #-80]
    str d0, [x20, #-152]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-144]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-136]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-128]
    str d0, [x20, #-168]    // last_c2x
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-120]
    str d0, [x20, #-176]    // last_c2y
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-112]
    str d0, [x20, #-72]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-104]
    str d0, [x20, #-80]
    mov w14, #67
    str w14, [x20, #-196]
    sub x0, x20, #160
    call _svg_flatten_cubic
    b _svg_draw_path.ploop

_svg_draw_path.cmd_c:
    ldr d0, [x20, #-72]
    str d0, [x20, #-160]
    ldr d0, [x20, #-80]
    str d0, [x20, #-152]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-144]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    str d0, [x20, #-136]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-128]
    str d0, [x20, #-168]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    str d0, [x20, #-120]
    str d0, [x20, #-176]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-112]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    str d0, [x20, #-104]
    ldr d0, [x20, #-112]
    str d0, [x20, #-72]
    ldr d0, [x20, #-104]
    str d0, [x20, #-80]
    mov w14, #99
    str w14, [x20, #-196]
    sub x0, x20, #160
    call _svg_flatten_cubic
    b _svg_draw_path.ploop

_svg_draw_path.cmd_S:
    ldr d0, [x20, #-72]
    str d0, [x20, #-160]
    ldr d1, [x20, #-80]
    str d1, [x20, #-152]
    ldr w8, [x20, #-196]
    orr w8, w8, #0x20
    and w14, w8, #0xff
    cmp w14, #99
    b.eq _svg_draw_path.s_refl
    and w14, w8, #0xff
    cmp w14, #115
    b.eq _svg_draw_path.s_refl
    str d0, [x20, #-144]
    str d1, [x20, #-136]
    b _svg_draw_path.s_rd
_svg_draw_path.s_refl:
    fadd d0, d0, d0
    ldr d16, [x20, #-168]
    fsub d0, d0, d16
    str d0, [x20, #-144]
    fadd d1, d1, d1
    ldr d16, [x20, #-176]
    fsub d1, d1, d16
    str d1, [x20, #-136]
_svg_draw_path.s_rd:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-128]
    str d0, [x20, #-168]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-120]
    str d0, [x20, #-176]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-112]
    str d0, [x20, #-72]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-104]
    str d0, [x20, #-80]
    mov w14, #83
    str w14, [x20, #-196]
    sub x0, x20, #160
    call _svg_flatten_cubic
    b _svg_draw_path.ploop

_svg_draw_path.cmd_s:
    ldr d0, [x20, #-72]
    str d0, [x20, #-160]
    ldr d1, [x20, #-80]
    str d1, [x20, #-152]
    ldr w8, [x20, #-196]
    orr w8, w8, #0x20
    and w14, w8, #0xff
    cmp w14, #99
    b.eq _svg_draw_path.sr_refl
    and w14, w8, #0xff
    cmp w14, #115
    b.eq _svg_draw_path.sr_refl
    str d0, [x20, #-144]
    str d1, [x20, #-136]
    b _svg_draw_path.sr_rd
_svg_draw_path.sr_refl:
    fadd d0, d0, d0
    ldr d16, [x20, #-168]
    fsub d0, d0, d16
    str d0, [x20, #-144]
    fadd d1, d1, d1
    ldr d16, [x20, #-176]
    fsub d1, d1, d16
    str d1, [x20, #-136]
_svg_draw_path.sr_rd:
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-128]
    str d0, [x20, #-168]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    str d0, [x20, #-120]
    str d0, [x20, #-176]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-112]
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    str d0, [x20, #-104]
    ldr d0, [x20, #-112]
    str d0, [x20, #-72]
    ldr d0, [x20, #-104]
    str d0, [x20, #-80]
    mov w14, #115
    str w14, [x20, #-196]
    sub x0, x20, #160
    call _svg_flatten_cubic
    b _svg_draw_path.ploop

_svg_draw_path.cmd_A:
    ldr d0, [x20, #-72]
    str d0, [x20, #-160]    // x1
    ldr d0, [x20, #-80]
    str d0, [x20, #-152]    // y1
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-144]    // rx
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-136]    // ry
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-128]    // x_rot
    call _svg_draw_path.read_flag
    b.mi _svg_draw_path.prast
    str w8, [x20, #-104]    // large_arc
    call _svg_draw_path.read_flag
    b.mi _svg_draw_path.prast
    str w8, [x20, #-100]    // sweep
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-120]    // x2
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-112]    // y2
    ldr d0, [x20, #-120]
    str d0, [x20, #-72]
    ldr d0, [x20, #-112]
    str d0, [x20, #-80]
    mov w14, #65
    str w14, [x20, #-196]
    sub x0, x20, #160
    call _svg_flatten_arc
    b _svg_draw_path.ploop

_svg_draw_path.cmd_a:
    ldr d0, [x20, #-72]
    str d0, [x20, #-160]    // x1
    ldr d0, [x20, #-80]
    str d0, [x20, #-152]    // y1
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-144]    // rx
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-136]    // ry
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    str d0, [x20, #-128]    // x_rot
    call _svg_draw_path.read_flag
    b.mi _svg_draw_path.prast
    str w8, [x20, #-104]    // large_arc
    call _svg_draw_path.read_flag
    b.mi _svg_draw_path.prast
    str w8, [x20, #-100]    // sweep
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-72]
    fadd d0, d0, d16
    str d0, [x20, #-120]    // x2
    call _svg_draw_path.read_d
    b.eq _svg_draw_path.prast
    ldr d16, [x20, #-80]
    fadd d0, d0, d16
    str d0, [x20, #-112]    // y2
    ldr d0, [x20, #-120]
    str d0, [x20, #-72]
    ldr d0, [x20, #-112]
    str d0, [x20, #-80]
    mov w14, #97
    str w14, [x20, #-196]
    sub x0, x20, #160
    call _svg_flatten_arc
    b _svg_draw_path.ploop

_svg_draw_path.cmd_Z:
    ldr d0, [x20, #-72]
    ldr d1, [x20, #-80]
    ldr d2, [x20, #-88]
    ldr d3, [x20, #-96]
    str d2, [x20, #-72]
    str d3, [x20, #-80]
    mov w14, #90
    str w14, [x20, #-196]
    call _svg_add_seg
    mov w24, #0
    b _svg_draw_path.ploop

// Local helper: reads double at r12+r14, advances r14, sets ZF=1 on EOF/fail
_svg_draw_path.read_d:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    sub x2, x20, #64
    call _svg_parse_double
    ldr x8, [x20, #-64]
    add x23, x23, x8
    cmp x8, #0
    return

// Local helper: reads single arc flag at r12+r14, advances r14, sets SF=1 on fail
_svg_draw_path.read_flag:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    sub x2, x20, #64
    call _svg_parse_arc_flag
    ldr x15, [x20, #-64]
    add x23, x23, x15
    cmp w8, #0
    return

_svg_draw_path.prast:
    call _svg_fill_edges
    call _svg_stroke_segs
_svg_draw_path.done:
    add x28, x28, #216
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _svg_draw_text(rdi=txt_ptr, esi=txt_len)
// ============================================================================
_svg_draw_text:
    cbz x0, _svg_draw_text.ret_now
    cmp w1, #0
    b.le _svg_draw_text.ret_now

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64
    mov x21, x0
    mov w22, w1

    adrp x16, g_svg_pixels
    ldr x8, [x16, :lo12:g_svg_pixels]
    str x8, [x28]    // mov [rsp + FB_PIXELS], rax
    str xzr, [x28, #8]    // mov qword [rsp + FB_ALLOC_SIZE], 0
    adrp x16, g_svg_w
    ldr w8, [x16, :lo12:g_svg_w]
    str w8, [x28, #16]    // mov [rsp + FB_WIDTH], eax
    lsl w8, w8, #2
    str w8, [x28, #24]    // mov [rsp + FB_STRIDE], eax
    adrp x16, g_svg_h
    ldr w8, [x16, :lo12:g_svg_h]
    str w8, [x28, #20]    // mov [rsp + FB_HEIGHT], eax

    adrp x0, sa_x
    add x0, x0, :lo12:sa_x
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28, #48]
    adrp x0, sa_y
    add x0, x0, :lo12:sa_y
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    mov v1.16b, v0.16b
    ldr d0, [x28, #48]
    call _svg_xform_pt
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w23, d0
    tbnz w12, #31, .Lt17
    mov w23, #0x80000000
.Lt17:
    fmov x12, d1
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w24, d1
    tbnz w12, #31, .Lt18
    mov w24, #0x80000000
.Lt18:

    call _svg_cur_state
    // cmp byte [rax + SST_HAS_FILL], 0
    ldrb w14, [x8, #96]
    cbz w14, _svg_draw_text.done
    ldr w3, [x8, #80]    // mov ecx, [rax + SST_FILL_COL]
    // cmp byte [rax + SST_FILL_IS_CC], 0
    ldrb w14, [x8, #99]
    cbz w14, _svg_draw_text.tc_ok
    ldr w3, [x8, #88]    // mov ecx, [rax + SST_CUR_COLOR]
_svg_draw_text.tc_ok:
    orr w3, w3, #0xff000000
    str w3, [x28, #40]
    ldr w8, [x8, #92]    // mov eax, [rax + SST_FONT_SIZE]
    str w8, [x28, #44]
    mov w2, w8
    mov w13, #3
    mul w2, w2, w13
    lsr w2, w2, #2
    sub w24, w24, w2

    call ttf_is_active
    cbz w8, _svg_draw_text.fb_fallback

    mov w19, #0
_svg_draw_text.ttf_loop:
    cmp w19, w22
    b.ge _svg_draw_text.done
    mov x0, x28
    mov w1, w23
    mov w2, w24
    ldrb w3, [x21, x19]
    ldr w4, [x28, #44]
    ldr w5, [x28, #40]
    call ttf_draw_char
    add w23, w23, w8
    add w19, w19, #1
    b _svg_draw_text.ttf_loop

_svg_draw_text.fb_fallback:
    mov x0, x28
    mov w1, w23
    mov w2, w24
    mov x3, x21
    mov w4, w22
    ldr w5, [x28, #40]
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16

_svg_draw_text.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
_svg_draw_text.ret_now:
    return

// ============================================================================
// Internal: _svg_apply_viewbox_matrix(xmm0=vb_x, xmm1=vb_y, xmm2=vb_w, xmm3=vb_h,
//                                     xmm4=dst_w, xmm5=dst_h, edi=preserve_ar)
// Post-multiplies viewBox mapping onto current state.
// If preserve_ar != 0, applies SVG default xMidYMid meet; else stretches.
// ============================================================================
_svg_apply_viewbox_matrix:
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d2, d16
    b.le _svg_apply_viewbox_matrix.ret_now
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d3, d16
    b.le _svg_apply_viewbox_matrix.ret_now
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d4, d16
    b.le _svg_apply_viewbox_matrix.ret_now
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d5, d16
    b.le _svg_apply_viewbox_matrix.ret_now

// sx = dst_w / vb_w, sy = dst_h / vb_h
    mov v6.16b, v4.16b
    fdiv d6, d6, d2    // sx
    mov v7.16b, v5.16b
    fdiv d7, d7, d3    // sy

    cbz w0, _svg_apply_viewbox_matrix.non_uniform
// Uniform xMidYMid meet: s = min(sx, sy)
    fcmgt d17, d7, d6
    bsl v17.8b, v6.8b, v7.8b
    fmov d6, d17
    mov v7.16b, v6.16b
// tx = (dst_w - vb_w * s) * 0.5 - vb_x * s
    mov v8.16b, v2.16b
    fmul d8, d8, d6
    fsub d4, d4, d8
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d4, d4, d16
    fmul d0, d0, d6
    fsub d4, d4, d0    // tx
// ty = (dst_h - vb_h * s) * 0.5 - vb_y * s
    mov v8.16b, v3.16b
    fmul d8, d8, d7
    fsub d5, d5, d8
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fmul d5, d5, d16
    fmul d1, d1, d7
    fsub d5, d5, d1    // ty
    b _svg_apply_viewbox_matrix.apply

_svg_apply_viewbox_matrix.non_uniform:
    movi v4.2d, #0
    fsub d4, d4, d0
    fmul d4, d4, d6    // tx = -vb_x * sx
    movi v5.2d, #0
    fsub d5, d5, d1
    fmul d5, d5, d7    // ty = -vb_y * sy

_svg_apply_viewbox_matrix.apply:
    mov v0.16b, v6.16b    // ta = sx
    movi v1.2d, #0    // tb = 0
    movi v2.2d, #0    // tc = 0
    mov v3.16b, v7.16b    // td = sy
// xmm4 = te, xmm5 = tf
    call _svg_mul_matrix
_svg_apply_viewbox_matrix.ret_now:
    return

// ============================================================================
// Internal: _svg_find_dom_id(rdi=doc_ptr, rsi=id_ptr, rdx=id_len) -> eax (idx or -1)
// Scans DOM document for an element with matching id="..." attribute.
// ============================================================================
_svg_find_dom_id:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // doc_ptr
    mov x21, x1    // id_ptr
    mov x22, x2    // id_len
    cmp x22, #0
    b.le _svg_find_dom_id.miss

    ldr w23, [x19, #32]    // mov r14d, [rbx + DOC_NODE_COUNT]
    cmp w23, #131072    // cmp r14d, DOM_MAX_NODES
    b.le _svg_find_dom_id.cnt_ok
    mov w23, #0x20000    // mov r14d, DOM_MAX_NODES
_svg_find_dom_id.cnt_ok:
    mov w24, #0    // node_idx = 0
_svg_find_dom_id.nloop:
    cmp w24, w23
    b.ge _svg_find_dom_id.miss
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    add x4, x8, x3
    ldr w14, [x4]    // cmp dword [r8 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne _svg_find_dom_id.nnext
    ldr w8, [x4, #40]    // mov eax, [r8 + NODE_FIRST_ATTR]
    ldr x5, [x19, #40]    // mov r9, [rbx + DOC_ATTRS_PTR]
    ldr w9, [x19, #48]    // mov r10d, [rbx + DOC_ATTR_COUNT]
_svg_find_dom_id.aloop:
    cmp w8, #0
    b.mi _svg_find_dom_id.nnext
    cmp w8, w9
    b.ge _svg_find_dom_id.nnext
    sxtw x3, w8
    lsl x3, x3, #5
    add x10, x5, x3
// Quick check: attr name len == 2 && val len == id_len
    ldr w14, [x10, #8]    // cmp dword [r11 + ATTR_NAME_LEN], 2
    cmp w14, #2
    b.ne _svg_find_dom_id.anext
    ldr w3, [x10, #24]    // mov ecx, [r11 + ATTR_VAL_LEN]
    cmp x3, x22
    b.ne _svg_find_dom_id.anext
    ldr x0, [x10]    // mov rdi, [r11 + ATTR_NAME_PTR]
    cbz x0, _svg_find_dom_id.anext
    ldrb w2, [x0]
    orr w2, w2, #0x20
    and w14, w2, #0xff
    cmp w14, #105
    b.ne _svg_find_dom_id.anext
    ldrb w2, [x0, #1]
    orr w2, w2, #0x20
    and w14, w2, #0xff
    cmp w14, #100
    b.ne _svg_find_dom_id.anext
// Exact byte match on id value
    ldr x0, [x10, #16]    // mov rdi, [r11 + ATTR_VAL_PTR]
    cbz x0, _svg_find_dom_id.anext
    mov w3, #0
_svg_find_dom_id.vcmp:
    cmp x3, x22
    b.hs _svg_find_dom_id.hit
    ldrb w14, [x0, x3]
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    ldrb w15, [x21, x3]
    cmp w14, w15
    b.ne _svg_find_dom_id.anext
    add x3, x3, #1
    b _svg_find_dom_id.vcmp
_svg_find_dom_id.anext:
    ldr w8, [x10, #12]    // mov eax, [r11 + ATTR_NEXT]
    b _svg_find_dom_id.aloop
_svg_find_dom_id.nnext:
    add w24, w24, #1
    b _svg_find_dom_id.nloop
_svg_find_dom_id.hit:
    mov w8, w24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
_svg_find_dom_id.miss:
    mov w8, #-1
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _svg_find_xml_id(rdi=xml, rsi=len, rdx=id, rcx=id_len,
//                            r8=out_start, r9=out_end) -> eax (1 found, 0 no)
// Locates an XML element with id="..." and returns its full byte span.
// ============================================================================
_svg_find_xml_id:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // aligned
// [rbp-48]=id_ptr, [rbp-56]=id_len, [rbp-64]=out_s, [rbp-72]=out_e
// [rbp-80]=tag_start, [rbp-88]=self_close
    str x2, [x20, #-48]
    str x3, [x20, #-56]
    str x4, [x20, #-64]
    str x5, [x20, #-72]
    mov x21, x0    // xml
    mov x22, x1    // len
    mov w23, #0    // pos

_svg_find_xml_id.scan:
    cmp x23, x22
    b.hs _svg_find_xml_id.miss
    ldrb w14, [x21, x23]
    cmp w14, #60
    b.eq _svg_find_xml_id.lt
    add x23, x23, #1
    b _svg_find_xml_id.scan

_svg_find_xml_id.lt:
    str x23, [x20, #-80]    // tag_start
    add x23, x23, #1
    cmp x23, x22
    b.hs _svg_find_xml_id.miss
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #63
    b.eq _svg_find_xml_id.sk_gt
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_find_xml_id.sk_gt
    and w14, w8, #0xff
    cmp w14, #33
    b.eq _svg_find_xml_id.sk_cmt

// Skip tag name
_svg_find_xml_id.tn:
    cmp x23, x22
    b.hs _svg_find_xml_id.miss
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_find_xml_id.attrs
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_find_xml_id.no_hit_gt
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_find_xml_id.attrs
    add x23, x23, #1
    b _svg_find_xml_id.tn

_svg_find_xml_id.attrs:
    mov w24, #0    // matched_id = 0
    str xzr, [x20, #-88]    // self_close = 0
_svg_find_xml_id.al:
    cmp x23, x22
    b.hs _svg_find_xml_id.miss
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_find_xml_id.aws
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_find_xml_id.agt
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_find_xml_id.aslash

    mov x19, x23    // an_start
_svg_find_xml_id.an:
    cmp x23, x22
    b.hs _svg_find_xml_id.miss
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #61
    b.eq _svg_find_xml_id.an_e
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_find_xml_id.an_e
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_find_xml_id.an_e
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_find_xml_id.an_e
    add x23, x23, #1
    b _svg_find_xml_id.an
_svg_find_xml_id.an_e:
    mov x4, x23
    sub x4, x4, x19    // an_len
_svg_find_xml_id.aw1:
    cmp x23, x22
    b.hs _svg_find_xml_id.miss
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi _svg_find_xml_id.aeq
    add x23, x23, #1
    b _svg_find_xml_id.aw1
_svg_find_xml_id.aeq:
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne _svg_find_xml_id.al
    add x23, x23, #1
_svg_find_xml_id.aw2:
    cmp x23, x22
    b.hs _svg_find_xml_id.miss
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi _svg_find_xml_id.av
    add x23, x23, #1
    b _svg_find_xml_id.aw2
_svg_find_xml_id.av:
    ldrb w3, [x21, x23]
    and w14, w3, #0xff
    cmp w14, #34
    b.eq _svg_find_xml_id.aq
    and w14, w3, #0xff
    cmp w14, #39
    b.eq _svg_find_xml_id.aq
    mov x5, x23
_svg_find_xml_id.auq:
    cmp x23, x22
    b.hs _svg_find_xml_id.av_chk
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_find_xml_id.av_chk
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_find_xml_id.av_chk
    add x23, x23, #1
    b _svg_find_xml_id.auq
_svg_find_xml_id.aq:
    add x23, x23, #1
    mov x5, x23
_svg_find_xml_id.aqs:
    cmp x23, x22
    b.hs _svg_find_xml_id.av_chk
    ldrb w14, [x21, x23]
    and w15, w3, #0xff
    cmp w14, w15
    b.eq _svg_find_xml_id.aqe
    add x23, x23, #1
    b _svg_find_xml_id.aqs
_svg_find_xml_id.aqe:
    mov x9, x23
    sub x9, x9, x5
    add x23, x23, #1
    b _svg_find_xml_id.av_cmp
_svg_find_xml_id.av_chk:
    mov x9, x23
    sub x9, x9, x5
_svg_find_xml_id.av_cmp:
// Check if attr name is "id" (len 2) and val == target id
    cmp x4, #2
    b.ne _svg_find_xml_id.al
    ldr x15, [x20, #-56]
    cmp x9, x15
    b.ne _svg_find_xml_id.al
    ldrb w8, [x21, x19]
    orr w8, w8, #0x20
    and w14, w8, #0xff
    cmp w14, #105
    b.ne _svg_find_xml_id.al
    add x16, x21, x19
    ldrb w8, [x16, #1]
    orr w8, w8, #0x20
    and w14, w8, #0xff
    cmp w14, #100
    b.ne _svg_find_xml_id.al
    ldr x0, [x20, #-48]
    add x1, x21, x5
    mov w3, #0
_svg_find_xml_id.id_eq:
    cmp x3, x9
    b.hs _svg_find_xml_id.id_hit
    ldrb w14, [x1, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x0, x3]
    cmp w14, w15
    b.ne _svg_find_xml_id.al
    add x3, x3, #1
    b _svg_find_xml_id.id_eq
_svg_find_xml_id.id_hit:
    mov w24, #1
    b _svg_find_xml_id.al

_svg_find_xml_id.aws:
    add x23, x23, #1
    b _svg_find_xml_id.al
_svg_find_xml_id.aslash:
    add x23, x23, #1
    cmp x23, x22
    b.hs _svg_find_xml_id.miss
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.ne _svg_find_xml_id.al
    mov x14, #1
    str x14, [x20, #-88]
    add x23, x23, #1
    b _svg_find_xml_id.tag_end
_svg_find_xml_id.agt:
    add x23, x23, #1
_svg_find_xml_id.tag_end:
    cbz w24, _svg_find_xml_id.scan
// Matched opening tag!
    ldr x14, [x20, #-88]
    cbnz x14, _svg_find_xml_id.found_slice

// Find matching closing tag by nesting depth
    mov w19, #1    // depth = 1
_svg_find_xml_id.find_close:
    cmp x23, x22
    b.hs _svg_find_xml_id.found_slice
    ldrb w14, [x21, x23]
    cmp w14, #60
    b.eq _svg_find_xml_id.fc_lt
    add x23, x23, #1
    b _svg_find_xml_id.find_close
_svg_find_xml_id.fc_lt:
    add x23, x23, #1
    cmp x23, x22
    b.hs _svg_find_xml_id.found_slice
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_find_xml_id.fc_close
    and w14, w8, #0xff
    cmp w14, #33
    b.eq _svg_find_xml_id.fc_skip
    and w14, w8, #0xff
    cmp w14, #63
    b.eq _svg_find_xml_id.fc_skip
// Scan nested opening tag respecting quotes to detect self-close
    mov w3, #0    // quote = 0
    mov w2, #0    // prev_slash = 0
_svg_find_xml_id.fc_open:
    cmp x23, x22
    b.hs _svg_find_xml_id.found_slice
    ldrb w8, [x21, x23]
    add x23, x23, #1
    cbnz w3, _svg_find_xml_id.fc_inq
    and w14, w8, #0xff
    cmp w14, #34
    b.eq _svg_find_xml_id.fc_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq _svg_find_xml_id.fc_sq
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_find_xml_id.fc_ogt
    and w14, w8, #0xff
    cmp w14, #47
    cset w12, eq
    bfi x2, x12, #0, #8
    b _svg_find_xml_id.fc_open
_svg_find_xml_id.fc_sq:
    mov w3, w8
    mov w2, #0
    b _svg_find_xml_id.fc_open
_svg_find_xml_id.fc_inq:
    cmp w8, w3
    b.ne _svg_find_xml_id.fc_open
    mov w3, #0
    b _svg_find_xml_id.fc_open
_svg_find_xml_id.fc_ogt:
    cbnz w2, _svg_find_xml_id.find_close    // self-closing nested tag
    add w19, w19, #1
    b _svg_find_xml_id.find_close
_svg_find_xml_id.fc_close:
    cmp x23, x22
    b.hs _svg_find_xml_id.found_slice
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #62
    b.ne _svg_find_xml_id.fc_close
    subs w19, w19, #1
    b.eq _svg_find_xml_id.found_slice
    b _svg_find_xml_id.find_close
_svg_find_xml_id.fc_skip:
    cmp x23, x22
    b.hs _svg_find_xml_id.found_slice
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #62
    b.ne _svg_find_xml_id.fc_skip
    b _svg_find_xml_id.find_close

_svg_find_xml_id.found_slice:
    ldr x8, [x20, #-80]
    add x3, x21, x8
    ldr x2, [x20, #-64]
    str x3, [x2]
    add x3, x21, x23
    ldr x2, [x20, #-72]
    str x3, [x2]
    mov w8, #1
    b _svg_find_xml_id.ret

_svg_find_xml_id.no_hit_gt:
    add x23, x23, #1
    b _svg_find_xml_id.scan
_svg_find_xml_id.sk_cmt:
    add x8, x23, #3
    cmp x8, x22
    b.hs _svg_find_xml_id.sk_gt
    add x16, x21, x23
    ldrb w14, [x16, #1]
    cmp w14, #45
    b.ne _svg_find_xml_id.sk_gt
    add x16, x21, x23
    ldrb w14, [x16, #2]
    cmp w14, #45
    b.ne _svg_find_xml_id.sk_gt
    add x23, x23, #3
_svg_find_xml_id.cm_l:
    add x8, x23, #2
    cmp x8, x22
    b.hs _svg_find_xml_id.miss
    ldrb w14, [x21, x23]
    cmp w14, #45
    b.ne _svg_find_xml_id.cm_i
    add x16, x21, x23
    ldrb w14, [x16, #1]
    cmp w14, #45
    b.ne _svg_find_xml_id.cm_i
    add x16, x21, x23
    ldrb w14, [x16, #2]
    cmp w14, #62
    b.ne _svg_find_xml_id.cm_i
    add x23, x23, #3
    b _svg_find_xml_id.scan
_svg_find_xml_id.cm_i:
    add x23, x23, #1
    b _svg_find_xml_id.cm_l
_svg_find_xml_id.sk_gt:
    cmp x23, x22
    b.hs _svg_find_xml_id.miss
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_find_xml_id.scan
    b _svg_find_xml_id.sk_gt

_svg_find_xml_id.miss:
    mov w8, #0
_svg_find_xml_id.ret:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _svg_draw_use()
// Resolves <use href="#id" x="..." y="..." width="..." height="..."/>
// in either DOM mode (g_svg_cur_doc != 0) or XML mode (g_svg_xml_ptr != 0).
// ============================================================================
_svg_draw_use:
    adrp x16, g_svg_use_dep    // cmp dword [rel g_svg_use_dep], SVG_MAX_USE_DEPTH
    ldr w14, [x16, :lo12:g_svg_use_dep]
    cmp w14, #4
    b.ge _svg_draw_use.ret_now
    adrp x16, g_svg_elem_budget
    ldr w14, [x16, :lo12:g_svg_elem_budget]
    cmp w14, #0
    b.le _svg_draw_use.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104    // 6 pushes + ret + 104 = 160 (16-byte aligned)
// [rbp-48]=href_ptr, [rbp-56]=href_len
// [rbp-64]=ux, [rbp-72]=uy, [rbp-80]=uw, [rbp-88]=uh
// [rbp-96]=frag_s, [rbp-104]=frag_e
// [rbp-112]=vb_x, [rbp-120]=vb_y, [rbp-128]=vb_w, [rbp-136]=vb_h

// Find href or xlink:href
    adrp x0, sa_href
    add x0, x0, :lo12:sa_href
    mov w1, #4
    sub x2, x20, #48
    sub x3, x20, #56
    call _svg_find_attr
    cbnz w8, _svg_draw_use.got_href
    adrp x0, sa_xlink_href
    add x0, x0, :lo12:sa_xlink_href
    mov w1, #10
    sub x2, x20, #48
    sub x3, x20, #56
    call _svg_find_attr
    cbz w8, _svg_draw_use.done

_svg_draw_use.got_href:
    ldr x21, [x20, #-48]
    ldr x22, [x20, #-56]
_svg_draw_use.tl:
    cbz x22, _svg_draw_use.done
    ldrb w14, [x21]
    cmp w14, #32
    b.hi _svg_draw_use.tr
    add x21, x21, #1
    sub x22, x22, #1
    b _svg_draw_use.tl
_svg_draw_use.tr:
    cbz x22, _svg_draw_use.done
    add x16, x21, x22
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi _svg_draw_use.chk_hash
    sub x22, x22, #1
    b _svg_draw_use.tr
_svg_draw_use.chk_hash:
    ldrb w14, [x21]
    cmp w14, #35
    b.ne _svg_draw_use.done
    add x21, x21, #1
    sub x22, x22, #1
    cbz x22, _svg_draw_use.done

// Read <use> x, y, width, height before target attrs overwrite g_svg_attrs
    adrp x0, sa_x
    add x0, x0, :lo12:sa_x
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x20, #-64]
    adrp x0, sa_y
    add x0, x0, :lo12:sa_y
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x20, #-72]
    adrp x0, sa_width
    add x0, x0, :lo12:sa_width
    mov w1, #5
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x20, #-80]
    adrp x0, sa_height
    add x0, x0, :lo12:sa_height
    mov w1, #6
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x20, #-88]

// Apply translate(x, y) if non-zero
    ldr d4, [x20, #-64]
    ldr d5, [x20, #-72]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d4, d16
    b.vs .Lt19
    b.ne _svg_draw_use.do_tr
.Lt19:
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d5, d16
    b.eq _svg_draw_use.no_tr
    b.vs _svg_draw_use.no_tr
_svg_draw_use.do_tr:
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, svg_d1
    ldr d3, [x16, :lo12:svg_d1]
    call _svg_mul_matrix
_svg_draw_use.no_tr:

    adrp x16, g_svg_use_dep
    ldr w14, [x16, :lo12:g_svg_use_dep]
    add w14, w14, #1
    str w14, [x16, :lo12:g_svg_use_dep]

    adrp x16, g_svg_cur_doc
    ldr x19, [x16, :lo12:g_svg_cur_doc]
    cbz x19, _svg_draw_use.xml_mode

// --- DOM mode <use> ---
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call _svg_find_dom_id
    cmp w8, #0
    b.mi _svg_draw_use.use_end
    mov w23, w8    // target_idx

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x24, x8, x3    // target DomNode*

    mov x0, x19
    mov w1, w23
    call _svg_load_dom_attrs

// Check if target is <symbol>, <svg>, <g>, or <a>
    ldr w14, [x24, #4]    // cmp dword [r15 + NODE_TAG_ID], TAG_SVG
    cmp w14, #45
    b.eq _svg_draw_use.dom_sym
    ldr w14, [x24, #4]    // cmp dword [r15 + NODE_TAG_ID], TAG_A
    cmp w14, #21
    b.eq _svg_draw_use.dom_grp
    ldr x0, [x24, #24]    // mov rdi, [r15 + NODE_TEXT_PTR]
    ldr w1, [x24, #32]    // mov esi, [r15 + NODE_TEXT_LEN]
    cbz x0, _svg_draw_use.use_end
    cmp w1, #0
    b.le _svg_draw_use.use_end

    mov x21, x0
    mov w22, w1
    adrp x2, st_symbol
    add x2, x2, :lo12:st_symbol
    mov w3, #6
    call str_eq_ci
    cbnz w8, _svg_draw_use.dom_sym

    mov x0, x21
    mov x1, x22
    adrp x2, st_g
    add x2, x2, :lo12:st_g
    mov w3, #1
    call str_eq_ci
    cbnz w8, _svg_draw_use.dom_grp

// Target is a leaf shape (<path>, <rect>, <circle>, etc.)
    mov x0, x21
    mov x1, x22
    mov w2, #0
    mov w3, #0
    call _svg_dispatch_elem
    b _svg_draw_use.use_end

_svg_draw_use.dom_sym:
    call _svg_push_state
    call _svg_apply_common_attrs
// If target <symbol> has viewBox, map it using <use width/height>, OR outer <svg> canvas
// ONLY when outer <svg> itself had no viewBox (avoids double-scaling viewBox on <svg> + <symbol>!)
    ldr d4, [x20, #-80]
    ldr d5, [x20, #-88]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d4, d16
    b.gt _svg_draw_use.ds_w_ok
    adrp x16, g_svg_root_has_vb
    ldr w14, [x16, :lo12:g_svg_root_has_vb]
    cbnz w14, _svg_draw_use.dom_sym_kids
    adrp x16, g_svg_w
    ldr w14, [x16, :lo12:g_svg_w]
    scvtf d4, w14
_svg_draw_use.ds_w_ok:
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d5, d16
    b.gt _svg_draw_use.ds_h_ok
    adrp x16, g_svg_root_has_vb
    ldr w14, [x16, :lo12:g_svg_root_has_vb]
    cbnz w14, _svg_draw_use.dom_sym_kids
    adrp x16, g_svg_h
    ldr w14, [x16, :lo12:g_svg_h]
    scvtf d5, w14
_svg_draw_use.ds_h_ok:
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d4, d16
    b.le _svg_draw_use.dom_sym_kids
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d5, d16
    b.le _svg_draw_use.dom_sym_kids
    str d4, [x20, #-80]
    str d5, [x20, #-88]
    adrp x0, sa_viewbox
    add x0, x0, :lo12:sa_viewbox
    mov w1, #7
    sub x2, x20, #96
    sub x3, x20, #104
    call _svg_find_attr
    cbz w8, _svg_draw_use.dom_sym_kids
    ldr x0, [x20, #-96]
    ldr x1, [x20, #-104]
    sub x2, x20, #136
    call _svg_parse_viewbox
    cbz w8, _svg_draw_use.dom_sym_kids
    ldr d0, [x20, #-136]
    ldr d1, [x20, #-128]
    ldr d2, [x20, #-120]
    ldr d3, [x20, #-112]
    ldr d4, [x20, #-80]
    ldr d5, [x20, #-88]
    mov w0, #1
    call _svg_apply_viewbox_matrix
_svg_draw_use.dom_sym_kids:
    ldr w23, [x24, #12]    // mov r14d, [r15 + NODE_FIRST_CHILD]
_svg_draw_use.dsk_l:
    cmp w23, #0
    b.mi _svg_draw_use.dom_pop
    mov x0, x19
    mov w1, w23
    call _svg_walk_dom
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x16, x8, x3    // mov r14d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w23, [x16, #20]
    b _svg_draw_use.dsk_l

_svg_draw_use.dom_grp:
    call _svg_push_state
    call _svg_apply_common_attrs
    b _svg_draw_use.dom_sym_kids

_svg_draw_use.dom_pop:
    call _svg_pop_state
    b _svg_draw_use.use_end

// --- XML mode <use> ---
_svg_draw_use.xml_mode:
    adrp x16, g_svg_xml_ptr
    ldr x0, [x16, :lo12:g_svg_xml_ptr]
    adrp x16, g_svg_xml_len
    ldr x1, [x16, :lo12:g_svg_xml_len]
    cbz x0, _svg_draw_use.use_end
    mov x2, x21
    mov x3, x22
    sub x4, x20, #96
    sub x5, x20, #104
    call _svg_find_xml_id
    cbz w8, _svg_draw_use.use_end
    ldr x0, [x20, #-96]
    ldr x1, [x20, #-104]
    sub x1, x1, x0
    cmp x1, #0
    b.le _svg_draw_use.use_end
    ldr d0, [x20, #-80]
    ldr d1, [x20, #-88]
    call _svg_render_xml_fragment

_svg_draw_use.use_end:
    adrp x16, g_svg_use_dep
    ldr w14, [x16, :lo12:g_svg_use_dep]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_svg_use_dep]
_svg_draw_use.done:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
_svg_draw_use.ret_now:
    return

// ============================================================================
// Internal: _svg_parse_viewbox(rdi=str, rsi=len, rdx=out_4doubles) -> eax (1/0)
// Parses 4 doubles (vx, vy, vw, vh) into [rdx..rdx+31]. Returns 1 if vw>0 & vh>0.
// ============================================================================
_svg_parse_viewbox:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #24    // [rsp]=cons
    mov x21, x0
    mov x22, x1
    mov x23, x2
    mov w19, #0

    mov w3, #0
_svg_parse_viewbox.loop:
    cmp w3, #4
    b.hs _svg_parse_viewbox.chk
    str x3, [x28, #-8]!
    add x0, x21, x19
    mov x1, x22
    sub x1, x1, x19
    add x2, x28, #8    // [rsp+8] after push rcx = original [rsp]
    call _svg_parse_double
    ldr x3, [x28], #8
    ldr x8, [x28]
    cbz x8, _svg_parse_viewbox.fail
    add x19, x19, x8
    str d0, [x23, x3, lsl #3]
    add w3, w3, #1
    b _svg_parse_viewbox.loop
_svg_parse_viewbox.chk:
    ldr d0, [x23, #16]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_parse_viewbox.fail
    ldr d0, [x23, #24]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_parse_viewbox.fail
    mov w8, #1
    b _svg_parse_viewbox.ret
_svg_parse_viewbox.fail:
    mov w8, #0
_svg_parse_viewbox.ret:
    add x28, x28, #24
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: _svg_setup_canvas(rdi=img_asset_ptr, esi=req_w, edx=req_h) -> eax
// Smart sizing: CSS CE_WIDTH/CE_HEIGHT -> inline style -> <svg width/height>
// (px/em/rem, ignoring %) -> req_w/req_h -> viewBox [8..640] -> 300x150.
// ============================================================================
_svg_setup_canvas:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #152    // 4 pushes + ret + 152 = 192 (16-byte aligned)
// [rbp-40]=img_asset, [rbp-44]=req_w, [rbp-48]=req_h
// [rbp-56]=w_dbl, [rbp-64]=h_dbl
// [rbp-96..rbp-65]=vb (4 doubles: -96=vx, -88=vy, -80=vw, -72=vh)
// [rbp-104]=vp, [rbp-112]=vl, [rbp-116]=has_vb, [rbp-120]=preserve_ar
    str x0, [x20, #-40]
    str w1, [x20, #-44]
    str w2, [x20, #-48]
    str wzr, [x20, #-116]
    mov w14, #1    // preserveAspectRatio default = xMidYMid meet
    str w14, [x20, #-120]

    movi v0.2d, #0
    str d0, [x20, #-56]
    str d0, [x20, #-64]
    str d0, [x20, #-96]
    str d0, [x20, #-88]
    str d0, [x20, #-80]
    str d0, [x20, #-72]

// Parse optional viewBox="vx vy vw vh"
    adrp x0, sa_viewbox
    add x0, x0, :lo12:sa_viewbox
    mov w1, #7
    sub x2, x20, #104
    sub x3, x20, #112
    call _svg_find_attr
    cbz w8, _svg_setup_canvas.no_vb
    ldr x0, [x20, #-104]
    ldr x1, [x20, #-112]
    sub x2, x20, #96
    call _svg_parse_viewbox
    str w8, [x20, #-116]
_svg_setup_canvas.no_vb:
    ldr w8, [x20, #-116]
    adrp x16, g_svg_root_has_vb
    str w8, [x16, :lo12:g_svg_root_has_vb]

// Check preserveAspectRatio="none"
    adrp x0, sa_par
    add x0, x0, :lo12:sa_par
    mov w1, #19
    sub x2, x20, #104
    sub x3, x20, #112
    call _svg_find_attr
    cbz w8, _svg_setup_canvas.par_done
    ldr x0, [x20, #-104]
    ldr x1, [x20, #-112]
    adrp x2, sv_none
    add x2, x2, :lo12:sv_none
    mov w3, #4
    call str_eq_ci
    cbz w8, _svg_setup_canvas.par_done
    str wzr, [x20, #-120]
_svg_setup_canvas.par_done:

// 1) CSS computed width/height (from css_get_ext in svg_render_dom_node)
    adrp x16, g_svg_css_w
    ldr w8, [x16, :lo12:g_svg_css_w]
    cmp w8, #0
    b.le _svg_setup_canvas.chk_css_h
    scvtf d0, w8
    str d0, [x20, #-56]
_svg_setup_canvas.chk_css_h:
    adrp x16, g_svg_css_h
    ldr w8, [x16, :lo12:g_svg_css_h]
    cmp w8, #0
    b.le _svg_setup_canvas.chk_style_dim
    scvtf d0, w8
    str d0, [x20, #-64]

_svg_setup_canvas.chk_style_dim:
// 2) Inline style="width:...; height:..." if CSS didn't supply them
    adrp x0, sa_style
    add x0, x0, :lo12:sa_style
    mov w1, #5
    sub x2, x20, #104
    sub x3, x20, #112
    call _svg_find_attr
    cbz w8, _svg_setup_canvas.chk_attr_dim
    ldr d0, [x20, #-56]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.gt _svg_setup_canvas.st_chk_h
    ldr x0, [x20, #-104]
    ldr x1, [x20, #-112]
    adrp x2, sa_width
    add x2, x2, :lo12:sa_width
    mov w3, #5
    call _svg_extract_style_dim
    str d0, [x20, #-56]
_svg_setup_canvas.st_chk_h:
    ldr d0, [x20, #-64]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.gt _svg_setup_canvas.chk_attr_dim
    ldr x0, [x20, #-104]
    ldr x1, [x20, #-112]
    adrp x2, sa_height
    add x2, x2, :lo12:sa_height
    mov w3, #6
    call _svg_extract_style_dim
    str d0, [x20, #-64]

_svg_setup_canvas.chk_attr_dim:
// 3) <svg width="..." height="..."> attributes (with px/em/rem, ignoring %)
    ldr d0, [x20, #-56]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.gt _svg_setup_canvas.attr_chk_h
    adrp x0, sa_width
    add x0, x0, :lo12:sa_width
    mov w1, #5
    sub x2, x20, #104
    sub x3, x20, #112
    call _svg_find_attr
    cbz w8, _svg_setup_canvas.attr_chk_h
    ldr x0, [x20, #-104]
    ldr x1, [x20, #-112]
    adrp x16, g_svg_em_px
    ldr d0, [x16, :lo12:g_svg_em_px]
    call _svg_parse_length
    str d0, [x20, #-56]
_svg_setup_canvas.attr_chk_h:
    adrp x16, g_svg_css_h_auto
    ldr w14, [x16, :lo12:g_svg_css_h_auto]
    cbnz w14, _svg_setup_canvas.chk_req
    ldr d0, [x20, #-64]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.gt _svg_setup_canvas.chk_req
    adrp x0, sa_height
    add x0, x0, :lo12:sa_height
    mov w1, #6
    sub x2, x20, #104
    sub x3, x20, #112
    call _svg_find_attr
    cbz w8, _svg_setup_canvas.chk_req
    ldr x0, [x20, #-104]
    ldr x1, [x20, #-112]
    adrp x16, g_svg_em_px
    ldr d0, [x16, :lo12:g_svg_em_px]
    call _svg_parse_length
    str d0, [x20, #-64]

_svg_setup_canvas.chk_req:
// 4) Caller req_w / req_h fallback (svg_decode_xml)
    ldr d0, [x20, #-56]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.gt _svg_setup_canvas.req_chk_h
    ldr w14, [x20, #-44]
    cmp w14, #0
    b.le _svg_setup_canvas.req_chk_h
    ldr w14, [x20, #-44]
    scvtf d0, w14
    str d0, [x20, #-56]
_svg_setup_canvas.req_chk_h:
    ldr d0, [x20, #-64]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.gt _svg_setup_canvas.chk_aspect
    ldr w14, [x20, #-48]
    cmp w14, #0
    b.le _svg_setup_canvas.chk_aspect
    ldr w14, [x20, #-48]
    scvtf d0, w14
    str d0, [x20, #-64]

_svg_setup_canvas.chk_aspect:
// 5) Derive single missing dimension from viewBox aspect ratio, or use
//    intrinsic viewBox clamped to [8..640] preserving aspect ratio!
    ldr d0, [x20, #-56]
    ldr d1, [x20, #-64]
    mov w8, #0
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    cset w12, gt    // al = has_w
    bfi x8, x12, #0, #8
    mov w2, #0
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d1, d16
    cset w12, gt    // dl = has_h
    bfi x2, x12, #0, #8

    and w14, w8, #0xff
    cbnz w14, _svg_setup_canvas.have_w
    and w14, w2, #0xff
    cbnz w14, _svg_setup_canvas.only_h

// Neither width nor height specified: use viewBox if present
    ldr w14, [x20, #-116]
    cbz w14, _svg_setup_canvas.def_300x150
    ldr d0, [x20, #-80]    // vb_w
    ldr d1, [x20, #-72]    // vb_h
// Clamp intrinsic viewBox fallback to [8..640] preserving aspect ratio
    mov v2.16b, v0.16b
    fcmgt d17, d2, d1    // max_dim
    bsl v17.8b, v2.8b, v1.8b
    fmov d2, d17
    adrp x16, svg_d8
    ldr d16, [x16, :lo12:svg_d8]
    fcmp d2, d16
    b.ge _svg_setup_canvas.vb_chk_hi
// Scale tiny viewBox (e.g. 0..1) up to 16px max dim
    adrp x16, svg_d16
    ldr d3, [x16, :lo12:svg_d16]
    fdiv d3, d3, d2
    fmul d0, d0, d3
    fmul d1, d1, d3
_svg_setup_canvas.vb_chk_hi:
    mov v2.16b, v0.16b
    fcmgt d17, d2, d1
    bsl v17.8b, v2.8b, v1.8b
    fmov d2, d17
    adrp x16, svg_d640
    ldr d16, [x16, :lo12:svg_d640]
    fcmp d2, d16
    b.le _svg_setup_canvas.dims_ready
    adrp x16, svg_d640
    ldr d3, [x16, :lo12:svg_d640]
    fdiv d3, d3, d2
    fmul d0, d0, d3
    fmul d1, d1, d3
    b _svg_setup_canvas.dims_ready

_svg_setup_canvas.def_300x150:
    adrp x16, svg_d300
    ldr d0, [x16, :lo12:svg_d300]
    adrp x16, svg_d150
    ldr d1, [x16, :lo12:svg_d150]
    b _svg_setup_canvas.dims_ready

_svg_setup_canvas.have_w:
    and w14, w2, #0xff    // both w and h specified
    cbnz w14, _svg_setup_canvas.dims_ready
// Only w specified: derive h from viewBox or square/half
    ldr w14, [x20, #-116]
    cbz w14, _svg_setup_canvas.w_no_vb
    mov v1.16b, v0.16b
    ldr d16, [x20, #-72]
    fmul d1, d1, d16
    ldr d16, [x20, #-80]
    fdiv d1, d1, d16
    b _svg_setup_canvas.dims_ready
_svg_setup_canvas.w_no_vb:
    adrp x16, svg_d150
    ldr d1, [x16, :lo12:svg_d150]
    b _svg_setup_canvas.dims_ready

_svg_setup_canvas.only_h:
// Only h specified: derive w from viewBox or 300
    ldr w14, [x20, #-116]
    cbz w14, _svg_setup_canvas.h_no_vb
    mov v0.16b, v1.16b
    ldr d16, [x20, #-80]
    fmul d0, d0, d16
    ldr d16, [x20, #-72]
    fdiv d0, d0, d16
    b _svg_setup_canvas.dims_ready
_svg_setup_canvas.h_no_vb:
    adrp x16, svg_d300
    ldr d0, [x16, :lo12:svg_d300]

_svg_setup_canvas.dims_ready:
// Clamp final dimensions to SVG_MAX_W x SVG_MAX_H preserving aspect ratio
    adrp x16, svg_d800
    ldr d16, [x16, :lo12:svg_d800]
    fcmp d0, d16
    b.le _svg_setup_canvas.chk_maxh
    adrp x16, svg_d800
    ldr d2, [x16, :lo12:svg_d800]
    fdiv d2, d2, d0
    fmul d0, d0, d2
    fmul d1, d1, d2
_svg_setup_canvas.chk_maxh:
    adrp x16, svg_d600
    ldr d16, [x16, :lo12:svg_d600]
    fcmp d1, d16
    b.le _svg_setup_canvas.dims_int
    adrp x16, svg_d600
    ldr d2, [x16, :lo12:svg_d600]
    fdiv d2, d2, d1
    fmul d0, d0, d2
    fmul d1, d1, d2
_svg_setup_canvas.dims_int:
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fadd d0, d0, d16
    adrp x16, svg_dhalf
    ldr d16, [x16, :lo12:svg_dhalf]
    fadd d1, d1, d16
    fmov x12, d0    // final w
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w21, d0
    tbnz w12, #31, .Lt20
    mov w21, #0x80000000
.Lt20:
    fmov x12, d1    // final h
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w22, d1
    tbnz w12, #31, .Lt21
    mov w22, #0x80000000
.Lt21:
    cmp w21, #1
    b.ge _svg_setup_canvas.wi_ok
    mov w21, #1
_svg_setup_canvas.wi_ok:
    cmp w22, #1
    b.ge _svg_setup_canvas.hi_ok
    mov w22, #1
_svg_setup_canvas.hi_ok:
    cmp w21, #800    // cmp r12d, SVG_MAX_W
    b.le _svg_setup_canvas.wi_ok2
    mov w21, #800    // mov r12d, SVG_MAX_W
_svg_setup_canvas.wi_ok2:
    cmp w22, #600    // cmp r13d, SVG_MAX_H
    b.le _svg_setup_canvas.hi_ok2
    mov w22, #600    // mov r13d, SVG_MAX_H
_svg_setup_canvas.hi_ok2:
    adrp x16, g_svg_w
    str w21, [x16, :lo12:g_svg_w]
    adrp x16, g_svg_h
    str w22, [x16, :lo12:g_svg_h]

// Allocate scratch buffer once if not already allocated
    adrp x16, g_svg_scratch
    ldr x14, [x16, :lo12:g_svg_scratch]
    cbnz x14, _svg_setup_canvas.alloc_pix
    movz w0, #0x5, lsl #16    // mov rdi, SVG_SCRATCH_SIZE
    call mem_alloc_pages
    cbz x8, _svg_setup_canvas.fail
    adrp x16, g_svg_scratch
    str x8, [x16, :lo12:g_svg_scratch]

_svg_setup_canvas.alloc_pix:
    mov w8, w21
    mul x8, x22, x8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    mov x19, x8
    mov x0, x19
    call mem_alloc_pages
    cbz x8, _svg_setup_canvas.fail
    adrp x16, g_svg_pixels
    str x8, [x16, :lo12:g_svg_pixels]

    ldr x4, [x20, #-40]
    str x8, [x4]    // mov [r8 + IMG_PIXELS], rax
    str x19, [x4, #8]    // mov [r8 + IMG_ALLOC_SIZE], rbx
    str w21, [x4, #16]    // mov [r8 + IMG_WIDTH], r12d
    str w22, [x4, #20]    // mov [r8 + IMG_HEIGHT], r13d
    mov w14, #1    // mov dword [r8 + IMG_VALID], 1
    str w14, [x4, #36]

// Initialize root SVG graphics state [0]
    adrp x16, g_svg_sp
    str wzr, [x16, :lo12:g_svg_sp]
    adrp x16, g_svg_skip_dep
    str wzr, [x16, :lo12:g_svg_skip_dep]
    adrp x16, g_svg_use_dep
    str wzr, [x16, :lo12:g_svg_use_dep]
    mov w14, #2048    // mov dword [rel g_svg_elem_budget], SVG_MAX_ELEMS
    adrp x16, g_svg_elem_budget
    str w14, [x16, :lo12:g_svg_elem_budget]
    adrp x5, g_svg_stack
    add x5, x5, :lo12:g_svg_stack

    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v1.2d, #0
    str d0, [x5]    // movsd [r9 + SST_A], xmm0
    str d1, [x5, #8]    // movsd [r9 + SST_B], xmm1
    str d1, [x5, #16]    // movsd [r9 + SST_C], xmm1
    str d0, [x5, #24]    // movsd [r9 + SST_D], xmm0
    str d1, [x5, #32]    // movsd [r9 + SST_E], xmm1
    str d1, [x5, #40]    // movsd [r9 + SST_F], xmm1
    str d0, [x5, #48]    // movsd [r9 + SST_STROKE_W], xmm0
    str d0, [x5, #56]    // movsd [r9 + SST_OPACITY], xmm0
    str d0, [x5, #64]    // movsd [r9 + SST_FILL_OP], xmm0
    str d0, [x5, #72]    // movsd [r9 + SST_STROKE_OP], xmm0
    mov w14, #0xff000000    // mov dword [r9 + SST_FILL_COL], 0xFF000000
    str w14, [x5, #80]
    mov w14, #0xff000000    // mov dword [r9 + SST_STROKE_COL], 0xFF000000
    str w14, [x5, #84]
    adrp x16, g_svg_init_cc
    ldr w8, [x16, :lo12:g_svg_init_cc]
    str w8, [x5, #88]    // mov [r9 + SST_CUR_COLOR], eax
    mov w14, #15    // mov dword [r9 + SST_FONT_SIZE], 15
    str w14, [x5, #92]
    mov w14, #1    // mov byte [r9 + SST_HAS_FILL], 1
    strb w14, [x5, #96]
    strb wzr, [x5, #97]    // mov byte [r9 + SST_HAS_STROKE], 0
    strb wzr, [x5, #98]    // mov byte [r9 + SST_FILL_RULE], 0
    strb wzr, [x5, #99]    // mov byte [r9 + SST_FILL_IS_CC], 0
    strb wzr, [x5, #100]    // mov byte [r9 + SST_STROKE_IS_CC], 0

// Apply viewBox transform if present
    ldr w14, [x20, #-116]
    cbz w14, _svg_setup_canvas.apply_root_attrs
    ldr d0, [x20, #-96]    // vb_x
    ldr d1, [x20, #-88]    // vb_y
    ldr d2, [x20, #-80]    // vb_w
    ldr d3, [x20, #-72]    // vb_h
    scvtf d4, w21    // dst_w
    scvtf d5, w22    // dst_h
    ldr w0, [x20, #-120]    // preserve_ar
    call _svg_apply_viewbox_matrix

_svg_setup_canvas.apply_root_attrs:
    call _svg_apply_common_attrs

    mov w8, #0
    b _svg_setup_canvas.ret
_svg_setup_canvas.fail:
    mov x8, #-1
_svg_setup_canvas.ret:
    add x28, x28, #152
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _svg_dispatch_elem(rdi=tag_ptr, rsi=tag_len, rdx=txt_ptr, ecx=txt_len)
// ============================================================================
_svg_dispatch_elem:
    adrp x16, g_svg_elem_budget
    ldr w14, [x16, :lo12:g_svg_elem_budget]
    cmp w14, #0
    b.le _svg_dispatch_elem.ret_now
    adrp x16, g_svg_elem_budget
    ldr w14, [x16, :lo12:g_svg_elem_budget]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_svg_elem_budget]

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov x23, x2
    mov w24, w3

    call _svg_push_state
    call _svg_apply_common_attrs

    mov x0, x21
    mov x1, x22
    adrp x2, st_path
    add x2, x2, :lo12:st_path
    mov w3, #4
    call str_eq_ci
    cbnz w8, _svg_dispatch_elem.do_path

    mov x0, x21
    mov x1, x22
    adrp x2, st_rect
    add x2, x2, :lo12:st_rect
    mov w3, #4
    call str_eq_ci
    cbnz w8, _svg_dispatch_elem.do_rect

    mov x0, x21
    mov x1, x22
    adrp x2, st_circle
    add x2, x2, :lo12:st_circle
    mov w3, #6
    call str_eq_ci
    cbnz w8, _svg_dispatch_elem.do_circle

    mov x0, x21
    mov x1, x22
    adrp x2, st_ellipse
    add x2, x2, :lo12:st_ellipse
    mov w3, #7
    call str_eq_ci
    cbnz w8, _svg_dispatch_elem.do_ellipse

    mov x0, x21
    mov x1, x22
    adrp x2, st_line
    add x2, x2, :lo12:st_line
    mov w3, #4
    call str_eq_ci
    cbnz w8, _svg_dispatch_elem.do_line

    mov x0, x21
    mov x1, x22
    adrp x2, st_polyline
    add x2, x2, :lo12:st_polyline
    mov w3, #8
    call str_eq_ci
    cbnz w8, _svg_dispatch_elem.do_polyline

    mov x0, x21
    mov x1, x22
    adrp x2, st_polygon
    add x2, x2, :lo12:st_polygon
    mov w3, #7
    call str_eq_ci
    cbnz w8, _svg_dispatch_elem.do_polygon

    mov x0, x21
    mov x1, x22
    adrp x2, st_text
    add x2, x2, :lo12:st_text
    mov w3, #4
    call str_eq_ci
    cbnz w8, _svg_dispatch_elem.do_text

    mov x0, x21
    mov x1, x22
    adrp x2, st_use
    add x2, x2, :lo12:st_use
    mov w3, #3
    call str_eq_ci
    cbnz w8, _svg_dispatch_elem.do_use
    b _svg_dispatch_elem.done

_svg_dispatch_elem.do_rect:
    call _svg_draw_rect
    b _svg_dispatch_elem.done
_svg_dispatch_elem.do_circle:
    call _svg_draw_circle
    b _svg_dispatch_elem.done
_svg_dispatch_elem.do_ellipse:
    call _svg_draw_ellipse
    b _svg_dispatch_elem.done
_svg_dispatch_elem.do_line:
    call _svg_draw_line
    b _svg_dispatch_elem.done
_svg_dispatch_elem.do_polyline:
    mov w0, #0
    call _svg_draw_poly
    b _svg_dispatch_elem.done
_svg_dispatch_elem.do_polygon:
    mov w0, #1
    call _svg_draw_poly
    b _svg_dispatch_elem.done
_svg_dispatch_elem.do_path:
    call _svg_draw_path
    b _svg_dispatch_elem.done
_svg_dispatch_elem.do_text:
    mov x0, x23
    mov w1, w24
    call _svg_draw_text
    b _svg_dispatch_elem.done
_svg_dispatch_elem.do_use:
    call _svg_draw_use

_svg_dispatch_elem.done:
    call _svg_pop_state
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
_svg_dispatch_elem.ret_now:
    return

// ============================================================================
// Internal: _svg_parse_xml_attrs(r12=xml, r13=len, r14=pos_after_tagname)
//   -> returns updated pos in r14, self_close (0/1) in rax.
// Populates g_svg_attrs[] / g_svg_attr_cnt.
// ============================================================================
_svg_parse_xml_attrs:
    adrp x16, g_svg_attr_cnt
    str wzr, [x16, :lo12:g_svg_attr_cnt]
    mov w10, #0    // self_close = 0
_svg_parse_xml_attrs.attr_loop:
    cmp x23, x22
    b.hs _svg_parse_xml_attrs.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_parse_xml_attrs.a_ws
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_parse_xml_attrs.a_gt
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_parse_xml_attrs.a_slash

    mov x24, x23
_svg_parse_xml_attrs.an_scan:
    cmp x23, x22
    b.hs _svg_parse_xml_attrs.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #61
    b.eq _svg_parse_xml_attrs.an_end
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_parse_xml_attrs.an_end
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_parse_xml_attrs.an_end
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_parse_xml_attrs.an_end
    add x23, x23, #1
    b _svg_parse_xml_attrs.an_scan
_svg_parse_xml_attrs.an_end:
    mov x19, x23
    sub x19, x19, x24
_svg_parse_xml_attrs.av_ws1:
    cmp x23, x22
    b.hs _svg_parse_xml_attrs.done
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi _svg_parse_xml_attrs.av_eq
    add x23, x23, #1
    b _svg_parse_xml_attrs.av_ws1
_svg_parse_xml_attrs.av_eq:
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne _svg_parse_xml_attrs.attr_loop
    add x23, x23, #1
_svg_parse_xml_attrs.av_ws2:
    cmp x23, x22
    b.hs _svg_parse_xml_attrs.done
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi _svg_parse_xml_attrs.av_val
    add x23, x23, #1
    b _svg_parse_xml_attrs.av_ws2
_svg_parse_xml_attrs.av_val:
    ldrb w3, [x21, x23]
    and w14, w3, #0xff
    cmp w14, #34
    b.eq _svg_parse_xml_attrs.av_q
    and w14, w3, #0xff
    cmp w14, #39
    b.eq _svg_parse_xml_attrs.av_q
    mov x4, x23
_svg_parse_xml_attrs.av_unq:
    cmp x23, x22
    b.hs _svg_parse_xml_attrs.av_store
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_parse_xml_attrs.av_store
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_parse_xml_attrs.av_store
    add x23, x23, #1
    b _svg_parse_xml_attrs.av_unq
_svg_parse_xml_attrs.av_q:
    add x23, x23, #1
    mov x4, x23
_svg_parse_xml_attrs.av_qscan:
    cmp x23, x22
    b.hs _svg_parse_xml_attrs.av_store
    ldrb w14, [x21, x23]
    and w15, w3, #0xff
    cmp w14, w15
    b.eq _svg_parse_xml_attrs.av_qend
    add x23, x23, #1
    b _svg_parse_xml_attrs.av_qscan
_svg_parse_xml_attrs.av_qend:
    mov x5, x23
    sub x5, x5, x4
    add x23, x23, #1
    b _svg_parse_xml_attrs.av_save
_svg_parse_xml_attrs.av_store:
    mov x5, x23
    sub x5, x5, x4
_svg_parse_xml_attrs.av_save:
    adrp x16, g_svg_attr_cnt
    ldr w8, [x16, :lo12:g_svg_attr_cnt]
    cmp w8, #32    // cmp eax, SVG_MAX_ATTRS
    b.hs _svg_parse_xml_attrs.attr_loop
    mov w3, w8
    add w8, w8, #1
    adrp x16, g_svg_attr_cnt
    str w8, [x16, :lo12:g_svg_attr_cnt]
    lsl x3, x3, #5
    adrp x2, g_svg_attrs
    add x2, x2, :lo12:g_svg_attrs
    add x2, x2, x3
    add x3, x21, x24
    str x3, [x2]    // mov [rdx + XA_NPTR], rcx
    str x19, [x2, #8]    // mov [rdx + XA_NLEN], rbx
    add x3, x21, x4
    str x3, [x2, #16]    // mov [rdx + XA_VPTR], rcx
    str x5, [x2, #24]    // mov [rdx + XA_VLEN], r9
    b _svg_parse_xml_attrs.attr_loop

_svg_parse_xml_attrs.a_ws:
    add x23, x23, #1
    b _svg_parse_xml_attrs.attr_loop
_svg_parse_xml_attrs.a_slash:
    add x23, x23, #1
    cmp x23, x22
    b.hs _svg_parse_xml_attrs.done
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.ne _svg_parse_xml_attrs.attr_loop
    mov w10, #1
    add x23, x23, #1
    b _svg_parse_xml_attrs.done
_svg_parse_xml_attrs.a_gt:
    add x23, x23, #1
_svg_parse_xml_attrs.done:
    mov w8, w10
    return

// ============================================================================
// Internal: _svg_render_xml_fragment(rdi=frag_ptr, rsi=frag_len, xmm0=use_w, xmm1=use_h)
// Renders an XML element slice referenced by <use href="#id">.
// Preserves caller's g_svg_sp and g_svg_skip_dep safely.
// ============================================================================
_svg_render_xml_fragment:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #136    // 6 pushes + ret + 136 = 192 (16-byte aligned)
// [rbp-48]=saved_sp, [rbp-52]=saved_skip, [rbp-56]=first_tag
// [rbp-64]=tag_ptr, [rbp-72]=tag_len, [rbp-80]=self_close
// [rbp-88]=use_w, [rbp-96]=use_h
// [rbp-128..rbp-97]=vb(4 doubles), [rbp-136]=vp, [rbp-144]=vl
    adrp x16, g_svg_sp
    ldr w8, [x16, :lo12:g_svg_sp]
    str w8, [x20, #-48]
    adrp x16, g_svg_skip_dep
    ldr w8, [x16, :lo12:g_svg_skip_dep]
    str w8, [x20, #-52]
    adrp x16, g_svg_skip_dep
    str wzr, [x16, :lo12:g_svg_skip_dep]
    mov w14, #1    // first_tag = 1
    str w14, [x20, #-56]
    str d0, [x20, #-88]
    str d1, [x20, #-96]

    mov x21, x0
    mov x22, x1
    mov w23, #0

_svg_render_xml_fragment.loop:
    cmp x23, x22
    b.hs _svg_render_xml_fragment.done
    adrp x16, g_svg_elem_budget
    ldr w14, [x16, :lo12:g_svg_elem_budget]
    cmp w14, #0
    b.le _svg_render_xml_fragment.done
    ldrb w14, [x21, x23]
    cmp w14, #60
    b.eq _svg_render_xml_fragment.lt
    add x23, x23, #1
    b _svg_render_xml_fragment.loop

_svg_render_xml_fragment.lt:
    add x23, x23, #1
    cmp x23, x22
    b.hs _svg_render_xml_fragment.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #63
    b.eq _svg_render_xml_fragment.sk_gt
    and w14, w8, #0xff
    cmp w14, #33
    b.eq _svg_render_xml_fragment.sk_cmt
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_render_xml_fragment.close

    mov x24, x23
_svg_render_xml_fragment.tn:
    cmp x23, x22
    b.hs _svg_render_xml_fragment.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_render_xml_fragment.tn_e
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_render_xml_fragment.tn_e
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _svg_render_xml_fragment.tn_e
    add x23, x23, #1
    b _svg_render_xml_fragment.tn
_svg_render_xml_fragment.tn_e:
    add x8, x21, x24
    str x8, [x20, #-64]
    mov x8, x23
    sub x8, x8, x24
    str x8, [x20, #-72]

    call _svg_parse_xml_attrs
    str x8, [x20, #-80]    // self_close

    adrp x16, g_svg_skip_dep
    ldr w14, [x16, :lo12:g_svg_skip_dep]
    cbz w14, _svg_render_xml_fragment.not_skip
    ldr x14, [x20, #-80]
    cbnz x14, _svg_render_xml_fragment.loop
    adrp x16, g_svg_skip_dep
    ldr w14, [x16, :lo12:g_svg_skip_dep]
    add w14, w14, #1
    str w14, [x16, :lo12:g_svg_skip_dep]
    b _svg_render_xml_fragment.loop

_svg_render_xml_fragment.not_skip:
// If this is the root target tag and it's <symbol> or <svg>, treat as container!
    ldr w14, [x20, #-56]
    cbz w14, _svg_render_xml_fragment.normal_tag
    str wzr, [x20, #-56]

    ldr x0, [x20, #-64]
    ldr x1, [x20, #-72]
    adrp x2, st_symbol
    add x2, x2, :lo12:st_symbol
    mov w3, #6
    call str_eq_ci
    cbnz w8, _svg_render_xml_fragment.root_sym

    ldr x0, [x20, #-64]
    ldr x1, [x20, #-72]
    adrp x2, st_svg
    add x2, x2, :lo12:st_svg
    mov w3, #3
    call str_eq_ci
    cbz w8, _svg_render_xml_fragment.normal_tag

_svg_render_xml_fragment.root_sym:
    ldr x14, [x20, #-80]
    cbnz x14, _svg_render_xml_fragment.done
    call _svg_push_state
// Optional viewBox mapping when <use width="..." height="..."> given
    ldr d0, [x20, #-88]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_render_xml_fragment.rs_attrs
    ldr d0, [x20, #-96]
    adrp x16, svg_d0
    ldr d16, [x16, :lo12:svg_d0]
    fcmp d0, d16
    b.le _svg_render_xml_fragment.rs_attrs
    adrp x0, sa_viewbox
    add x0, x0, :lo12:sa_viewbox
    mov w1, #7
    sub x2, x20, #136
    sub x3, x20, #144
    call _svg_find_attr
    cbz w8, _svg_render_xml_fragment.rs_attrs
    ldr x0, [x20, #-136]
    ldr x1, [x20, #-144]
    sub x2, x20, #128
    call _svg_parse_viewbox
    cbz w8, _svg_render_xml_fragment.rs_attrs
    ldr d0, [x20, #-128]
    ldr d1, [x20, #-120]
    ldr d2, [x20, #-112]
    ldr d3, [x20, #-104]
    ldr d4, [x20, #-88]
    ldr d5, [x20, #-96]
    mov w0, #1
    call _svg_apply_viewbox_matrix
_svg_render_xml_fragment.rs_attrs:
    call _svg_apply_common_attrs
    b _svg_render_xml_fragment.loop

_svg_render_xml_fragment.normal_tag:
    ldr x0, [x20, #-64]
    ldr x1, [x20, #-72]
    call _svg_is_skip_tag
    cbz w8, _svg_render_xml_fragment.chk_grp
    ldr x14, [x20, #-80]
    cbnz x14, _svg_render_xml_fragment.loop
    mov w14, #1
    adrp x16, g_svg_skip_dep
    str w14, [x16, :lo12:g_svg_skip_dep]
    b _svg_render_xml_fragment.loop

_svg_render_xml_fragment.chk_grp:
    ldr x0, [x20, #-64]
    ldr x1, [x20, #-72]
    adrp x2, st_g
    add x2, x2, :lo12:st_g
    mov w3, #1
    call str_eq_ci
    cbnz w8, _svg_render_xml_fragment.enter_grp
    ldr x0, [x20, #-64]
    ldr x1, [x20, #-72]
    adrp x2, st_a
    add x2, x2, :lo12:st_a
    mov w3, #1
    call str_eq_ci
    cbz w8, _svg_render_xml_fragment.chk_txt
_svg_render_xml_fragment.enter_grp:
    ldr x14, [x20, #-80]
    cbnz x14, _svg_render_xml_fragment.loop
    call _svg_push_state
    call _svg_apply_common_attrs
    b _svg_render_xml_fragment.loop

_svg_render_xml_fragment.chk_txt:
    mov w2, #0
    mov w3, #0
    ldr x0, [x20, #-64]
    ldr x1, [x20, #-72]
    stp x3, x2, [x28, #-16]!
    adrp x2, st_text
    add x2, x2, :lo12:st_text
    mov w3, #4
    call str_eq_ci
    ldp x3, x2, [x28], #16
    cbz w8, _svg_render_xml_fragment.disp
    ldr x14, [x20, #-80]
    cbnz x14, _svg_render_xml_fragment.loop
    add x2, x21, x23
    mov x4, x23
_svg_render_xml_fragment.ts:
    cmp x23, x22
    b.hs _svg_render_xml_fragment.te
    ldrb w14, [x21, x23]
    cmp w14, #60
    b.eq _svg_render_xml_fragment.te
    add x23, x23, #1
    b _svg_render_xml_fragment.ts
_svg_render_xml_fragment.te:
    mov x3, x23
    sub x3, x3, x4
_svg_render_xml_fragment.disp:
    ldr x0, [x20, #-64]
    ldr x1, [x20, #-72]
    call _svg_dispatch_elem
    b _svg_render_xml_fragment.loop

_svg_render_xml_fragment.close:
    add x23, x23, #1
    mov x24, x23
_svg_render_xml_fragment.cs:
    cmp x23, x22
    b.hs _svg_render_xml_fragment.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_render_xml_fragment.ce
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _svg_render_xml_fragment.ce
    add x23, x23, #1
    b _svg_render_xml_fragment.cs
_svg_render_xml_fragment.ce:
    mov x19, x23
    sub x19, x19, x24
_svg_render_xml_fragment.cgt:
    cmp x23, x22
    b.hs _svg_render_xml_fragment.done
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.eq _svg_render_xml_fragment.cgot
    add x23, x23, #1
    b _svg_render_xml_fragment.cgt
_svg_render_xml_fragment.cgot:
    add x23, x23, #1
    adrp x16, g_svg_skip_dep
    ldr w14, [x16, :lo12:g_svg_skip_dep]
    cbz w14, _svg_render_xml_fragment.cpop
    adrp x16, g_svg_skip_dep
    ldr w14, [x16, :lo12:g_svg_skip_dep]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_svg_skip_dep]
    b _svg_render_xml_fragment.loop
_svg_render_xml_fragment.cpop:
    add x0, x21, x24
    mov x1, x19
    adrp x2, st_g
    add x2, x2, :lo12:st_g
    mov w3, #1
    call str_eq_ci
    cbnz w8, _svg_render_xml_fragment.do_pop
    add x0, x21, x24
    mov x1, x19
    adrp x2, st_a
    add x2, x2, :lo12:st_a
    mov w3, #1
    call str_eq_ci
    cbnz w8, _svg_render_xml_fragment.do_pop
    add x0, x21, x24
    mov x1, x19
    adrp x2, st_symbol
    add x2, x2, :lo12:st_symbol
    mov w3, #6
    call str_eq_ci
    cbnz w8, _svg_render_xml_fragment.do_pop
    add x0, x21, x24
    mov x1, x19
    adrp x2, st_svg
    add x2, x2, :lo12:st_svg
    mov w3, #3
    call str_eq_ci
    cbz w8, _svg_render_xml_fragment.loop
_svg_render_xml_fragment.do_pop:
    adrp x16, g_svg_sp
    ldr w8, [x16, :lo12:g_svg_sp]
    ldr w15, [x20, #-48]
    cmp w8, w15
    b.le _svg_render_xml_fragment.loop
    call _svg_pop_state
    b _svg_render_xml_fragment.loop

_svg_render_xml_fragment.sk_cmt:
    add x8, x23, #3
    cmp x8, x22
    b.hs _svg_render_xml_fragment.sk_gt
    add x16, x21, x23
    ldrb w14, [x16, #1]
    cmp w14, #45
    b.ne _svg_render_xml_fragment.sk_gt
    add x16, x21, x23
    ldrb w14, [x16, #2]
    cmp w14, #45
    b.ne _svg_render_xml_fragment.sk_gt
    add x23, x23, #3
_svg_render_xml_fragment.cml:
    add x8, x23, #2
    cmp x8, x22
    b.hs _svg_render_xml_fragment.done
    ldrb w14, [x21, x23]
    cmp w14, #45
    b.ne _svg_render_xml_fragment.cmi
    add x16, x21, x23
    ldrb w14, [x16, #1]
    cmp w14, #45
    b.ne _svg_render_xml_fragment.cmi
    add x16, x21, x23
    ldrb w14, [x16, #2]
    cmp w14, #62
    b.ne _svg_render_xml_fragment.cmi
    add x23, x23, #3
    b _svg_render_xml_fragment.loop
_svg_render_xml_fragment.cmi:
    add x23, x23, #1
    b _svg_render_xml_fragment.cml
_svg_render_xml_fragment.sk_gt:
    cmp x23, x22
    b.hs _svg_render_xml_fragment.done
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _svg_render_xml_fragment.loop
    b _svg_render_xml_fragment.sk_gt

_svg_render_xml_fragment.done:
    ldr w8, [x20, #-48]
    adrp x16, g_svg_sp
    str w8, [x16, :lo12:g_svg_sp]
    ldr w8, [x20, #-52]
    adrp x16, g_svg_skip_dep
    str w8, [x16, :lo12:g_svg_skip_dep]
    add x28, x28, #136
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// svg_decode_xml(rdi=xml_ptr, rsi=xml_len, rdx=img_asset_ptr, ecx=req_w, r8d=req_h)
//   -> rax = 0 ok, -1 err
// Parses standalone SVG XML buffer and renders into img_asset_ptr.
// ============================================================================
svg_decode_xml:
    cbz x0, svg_decode_xml.err_early
    cmp x1, #0
    b.le svg_decode_xml.err_early
    cbz x2, svg_decode_xml.err_early

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // aligned
// [rbp-48]=img_asset, [rbp-52]=req_w, [rbp-56]=req_h, [rbp-60]=inited
// [rbp-72]=tag_ptr, [rbp-80]=tag_len, [rbp-88]=self_close
    str x2, [x20, #-48]
    str w3, [x20, #-52]
    str w4, [x20, #-56]
    str wzr, [x20, #-60]
    adrp x16, g_svg_skip_dep
    str wzr, [x16, :lo12:g_svg_skip_dep]
    adrp x16, g_svg_cur_doc
    str xzr, [x16, :lo12:g_svg_cur_doc]
    adrp x16, g_svg_xml_ptr
    str x0, [x16, :lo12:g_svg_xml_ptr]
    adrp x16, g_svg_xml_len
    str x1, [x16, :lo12:g_svg_xml_len]
    mov w14, #0xff000000
    adrp x16, g_svg_init_cc
    str w14, [x16, :lo12:g_svg_init_cc]
    adrp x16, g_svg_css_w
    str wzr, [x16, :lo12:g_svg_css_w]
    adrp x16, g_svg_css_h
    str wzr, [x16, :lo12:g_svg_css_h]
    adrp x16, g_svg_css_h_auto
    str wzr, [x16, :lo12:g_svg_css_h_auto]
    adrp x16, svg_d16
    ldr d0, [x16, :lo12:svg_d16]
    adrp x16, g_svg_em_px
    str d0, [x16, :lo12:g_svg_em_px]

    mov x21, x0
    mov x22, x1
    mov w23, #0

svg_decode_xml.xml_loop:
    cmp x23, x22
    b.hs svg_decode_xml.xml_done
    ldrb w14, [x21, x23]
    cmp w14, #60
    b.eq svg_decode_xml.got_lt
    add x23, x23, #1
    b svg_decode_xml.xml_loop

svg_decode_xml.got_lt:
    add x23, x23, #1
    cmp x23, x22
    b.hs svg_decode_xml.xml_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #63
    b.eq svg_decode_xml.skip_gt
    and w14, w8, #0xff
    cmp w14, #33
    b.eq svg_decode_xml.skip_comment
    and w14, w8, #0xff
    cmp w14, #47
    b.eq svg_decode_xml.handle_close

    mov x24, x23
svg_decode_xml.tn_scan:
    cmp x23, x22
    b.hs svg_decode_xml.xml_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls svg_decode_xml.tn_end
    and w14, w8, #0xff
    cmp w14, #62
    b.eq svg_decode_xml.tn_end
    and w14, w8, #0xff
    cmp w14, #47
    b.eq svg_decode_xml.tn_end
    add x23, x23, #1
    b svg_decode_xml.tn_scan
svg_decode_xml.tn_end:
    add x8, x21, x24
    str x8, [x20, #-72]
    mov x8, x23
    sub x8, x8, x24
    str x8, [x20, #-80]

    call _svg_parse_xml_attrs
    str x8, [x20, #-88]    // self_close

svg_decode_xml.tag_ready:
    adrp x16, g_svg_skip_dep
    ldr w14, [x16, :lo12:g_svg_skip_dep]
    cbz w14, svg_decode_xml.chk_svg_root
    ldr x14, [x20, #-88]
    cbnz x14, svg_decode_xml.xml_loop
    adrp x16, g_svg_skip_dep
    ldr w14, [x16, :lo12:g_svg_skip_dep]
    add w14, w14, #1
    str w14, [x16, :lo12:g_svg_skip_dep]
    b svg_decode_xml.xml_loop

svg_decode_xml.chk_svg_root:
    ldr w14, [x20, #-60]
    cbnz w14, svg_decode_xml.chk_inner_tags
    ldr x0, [x20, #-72]
    ldr x1, [x20, #-80]
    adrp x2, st_svg
    add x2, x2, :lo12:st_svg
    mov w3, #3
    call str_eq_ci
    cbz w8, svg_decode_xml.xml_loop
    ldr x0, [x20, #-48]
    ldr w1, [x20, #-52]
    ldr w2, [x20, #-56]
    call _svg_setup_canvas
    cmp w8, #0
    b.mi svg_decode_xml.fail
    mov w14, #1
    str w14, [x20, #-60]
    b svg_decode_xml.xml_loop

svg_decode_xml.chk_inner_tags:
    adrp x16, g_svg_elem_budget
    ldr w14, [x16, :lo12:g_svg_elem_budget]
    cmp w14, #0
    b.le svg_decode_xml.xml_done

// Skip non-rendering definitions/metadata containers
    ldr x0, [x20, #-72]
    ldr x1, [x20, #-80]
    call _svg_is_skip_tag
    cbnz w8, svg_decode_xml.enter_skip

// Container elements: <g>, <a>, nested <svg>
    ldr x0, [x20, #-72]
    ldr x1, [x20, #-80]
    adrp x2, st_g
    add x2, x2, :lo12:st_g
    mov w3, #1
    call str_eq_ci
    cbnz w8, svg_decode_xml.enter_grp

    ldr x0, [x20, #-72]
    ldr x1, [x20, #-80]
    adrp x2, st_a
    add x2, x2, :lo12:st_a
    mov w3, #1
    call str_eq_ci
    cbnz w8, svg_decode_xml.enter_grp

    ldr x0, [x20, #-72]
    ldr x1, [x20, #-80]
    adrp x2, st_svg
    add x2, x2, :lo12:st_svg
    mov w3, #3
    call str_eq_ci
    cbz w8, svg_decode_xml.chk_text_tag

// Nested <svg x="..." y="...">
    ldr x14, [x20, #-88]
    cbnz x14, svg_decode_xml.xml_loop
    call _svg_push_state
    adrp x0, sa_x
    add x0, x0, :lo12:sa_x
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28]
    adrp x0, sa_y
    add x0, x0, :lo12:sa_y
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    mov v5.16b, v0.16b
    ldr d4, [x28]
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, svg_d1
    ldr d3, [x16, :lo12:svg_d1]
    call _svg_mul_matrix
    call _svg_apply_common_attrs
    b svg_decode_xml.xml_loop

svg_decode_xml.enter_grp:
    ldr x14, [x20, #-88]
    cbnz x14, svg_decode_xml.xml_loop
    call _svg_push_state
    call _svg_apply_common_attrs
    b svg_decode_xml.xml_loop

svg_decode_xml.enter_skip:
    ldr x14, [x20, #-88]
    cbnz x14, svg_decode_xml.xml_loop
    mov w14, #1
    adrp x16, g_svg_skip_dep
    str w14, [x16, :lo12:g_svg_skip_dep]
    b svg_decode_xml.xml_loop

svg_decode_xml.chk_text_tag:
    mov w2, #0
    mov w3, #0
    ldr x0, [x20, #-72]
    ldr x1, [x20, #-80]
    stp x3, x2, [x28, #-16]!
    adrp x2, st_text
    add x2, x2, :lo12:st_text
    mov w3, #4
    call str_eq_ci
    ldp x3, x2, [x28], #16
    cbz w8, svg_decode_xml.disp_shape
    ldr x14, [x20, #-88]
    cbnz x14, svg_decode_xml.xml_loop
    add x2, x21, x23
    mov x4, x23
svg_decode_xml.txt_scan:
    cmp x23, x22
    b.hs svg_decode_xml.txt_end
    ldrb w14, [x21, x23]
    cmp w14, #60
    b.eq svg_decode_xml.txt_end
    add x23, x23, #1
    b svg_decode_xml.txt_scan
svg_decode_xml.txt_end:
    mov x3, x23
    sub x3, x3, x4

svg_decode_xml.disp_shape:
    ldr x0, [x20, #-72]
    ldr x1, [x20, #-80]
    call _svg_dispatch_elem
    b svg_decode_xml.xml_loop

svg_decode_xml.handle_close:
    add x23, x23, #1
    mov x24, x23
svg_decode_xml.cl_scan:
    cmp x23, x22
    b.hs svg_decode_xml.xml_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #62
    b.eq svg_decode_xml.cl_end
    and w14, w8, #0xff
    cmp w14, #32
    b.ls svg_decode_xml.cl_end
    add x23, x23, #1
    b svg_decode_xml.cl_scan
svg_decode_xml.cl_end:
    mov x19, x23
    sub x19, x19, x24
svg_decode_xml.cl_gt:
    cmp x23, x22
    b.hs svg_decode_xml.xml_done
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.eq svg_decode_xml.cl_got_gt
    add x23, x23, #1
    b svg_decode_xml.cl_gt
svg_decode_xml.cl_got_gt:
    add x23, x23, #1
    adrp x16, g_svg_skip_dep
    ldr w14, [x16, :lo12:g_svg_skip_dep]
    cbz w14, svg_decode_xml.cl_chk_grp
    adrp x16, g_svg_skip_dep
    ldr w14, [x16, :lo12:g_svg_skip_dep]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_svg_skip_dep]
    b svg_decode_xml.xml_loop
svg_decode_xml.cl_chk_grp:
    add x0, x21, x24
    mov x1, x19
    adrp x2, st_g
    add x2, x2, :lo12:st_g
    mov w3, #1
    call str_eq_ci
    cbnz w8, svg_decode_xml.cl_pop
    add x0, x21, x24
    mov x1, x19
    adrp x2, st_a
    add x2, x2, :lo12:st_a
    mov w3, #1
    call str_eq_ci
    cbnz w8, svg_decode_xml.cl_pop
    add x0, x21, x24
    mov x1, x19
    adrp x2, st_svg
    add x2, x2, :lo12:st_svg
    mov w3, #3
    call str_eq_ci
    cbz w8, svg_decode_xml.xml_loop
svg_decode_xml.cl_pop:
    call _svg_pop_state
    b svg_decode_xml.xml_loop

svg_decode_xml.skip_comment:
    add x8, x23, #3
    cmp x8, x22
    b.hs svg_decode_xml.skip_gt
    add x16, x21, x23
    ldrb w14, [x16, #1]
    cmp w14, #45
    b.ne svg_decode_xml.skip_gt
    add x16, x21, x23
    ldrb w14, [x16, #2]
    cmp w14, #45
    b.ne svg_decode_xml.skip_gt
    add x23, x23, #3
svg_decode_xml.cmt_loop:
    add x8, x23, #2
    cmp x8, x22
    b.hs svg_decode_xml.xml_done
    ldrb w14, [x21, x23]
    cmp w14, #45
    b.ne svg_decode_xml.cmt_inc
    add x16, x21, x23
    ldrb w14, [x16, #1]
    cmp w14, #45
    b.ne svg_decode_xml.cmt_inc
    add x16, x21, x23
    ldrb w14, [x16, #2]
    cmp w14, #62
    b.ne svg_decode_xml.cmt_inc
    add x23, x23, #3
    b svg_decode_xml.xml_loop
svg_decode_xml.cmt_inc:
    add x23, x23, #1
    b svg_decode_xml.cmt_loop

svg_decode_xml.skip_gt:
    cmp x23, x22
    b.hs svg_decode_xml.xml_done
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #62
    b.eq svg_decode_xml.xml_loop
    b svg_decode_xml.skip_gt

svg_decode_xml.xml_done:
    ldr w14, [x20, #-60]
    cbz w14, svg_decode_xml.fail
    mov w8, #0
    b svg_decode_xml.ret
svg_decode_xml.fail:
    mov x8, #-1
svg_decode_xml.ret:
    adrp x16, g_svg_xml_ptr
    str xzr, [x16, :lo12:g_svg_xml_ptr]
    adrp x16, g_svg_xml_len
    str xzr, [x16, :lo12:g_svg_xml_len]
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
svg_decode_xml.err_early:
    mov x8, #-1
    return

// ============================================================================
// Internal: _svg_load_dom_attrs(rdi=doc_ptr, esi=node_idx)
// ============================================================================
_svg_load_dom_attrs:
    adrp x16, g_svg_attr_cnt
    str wzr, [x16, :lo12:g_svg_attr_cnt]
    ldr x4, [x0, #24]    // mov r8, [rdi + DOC_NODES_PTR]
    sxtw x3, w1
    lsl x3, x3, #7
    add x16, x4, x3    // mov eax, [r8 + rcx + NODE_FIRST_ATTR]
    ldr w8, [x16, #40]
    ldr x5, [x0, #40]    // mov r9, [rdi + DOC_ATTRS_PTR]
    ldr w9, [x0, #48]    // mov r10d, [rdi + DOC_ATTR_COUNT]
_svg_load_dom_attrs.loop:
    cmp w8, #0
    b.mi _svg_load_dom_attrs.done
    cmp w8, w9
    b.ge _svg_load_dom_attrs.done
    adrp x16, g_svg_attr_cnt
    ldr w2, [x16, :lo12:g_svg_attr_cnt]
    cmp w2, #32    // cmp edx, SVG_MAX_ATTRS
    b.hs _svg_load_dom_attrs.done
    sxtw x3, w8
    lsl x3, x3, #5
    add x10, x5, x3

    mov w3, w2
    add w2, w2, #1
    adrp x16, g_svg_attr_cnt
    str w2, [x16, :lo12:g_svg_attr_cnt]
    lsl x3, x3, #5
    adrp x2, g_svg_attrs
    add x2, x2, :lo12:g_svg_attrs
    add x2, x2, x3
    ldr x8, [x10]    // mov rax, [r11 + ATTR_NAME_PTR]
    str x8, [x2]    // mov [rdx + XA_NPTR], rax
    ldr w8, [x10, #8]    // mov eax, [r11 + ATTR_NAME_LEN]
    str x8, [x2, #8]    // mov [rdx + XA_NLEN], rax
    ldr x8, [x10, #16]    // mov rax, [r11 + ATTR_VAL_PTR]
    str x8, [x2, #16]    // mov [rdx + XA_VPTR], rax
    ldr w8, [x10, #24]    // mov eax, [r11 + ATTR_VAL_LEN]
    str x8, [x2, #24]    // mov [rdx + XA_VLEN], rax

    ldr w8, [x10, #12]    // mov eax, [r11 + ATTR_NEXT]
    b _svg_load_dom_attrs.loop
_svg_load_dom_attrs.done:
    return

// ============================================================================
// Internal: _svg_walk_dom(rdi=doc_ptr, esi=node_idx)
// Recursively renders DOM subtree under an inline <svg> element.
// ============================================================================
_svg_walk_dom:
    adrp x16, g_svg_elem_budget
    ldr w14, [x16, :lo12:g_svg_elem_budget]
    cmp w14, #0
    b.le _svg_walk_dom.ret_now
    cmp w1, #0
    b.mi _svg_walk_dom.ret_now
    ldr w15, [x0, #32]    // cmp esi, [rdi + DOC_NODE_COUNT]
    cmp w1, w15
    b.ge _svg_walk_dom.ret_now

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24
    mov x19, x0
    mov w21, w1

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x22, x8, x3
    ldr w14, [x22]    // cmp dword [r13 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne _svg_walk_dom.done

// Skip non-rendering HTML-known tags inside <svg>
    ldr w8, [x22, #4]    // mov eax, [r13 + NODE_TAG_ID]
    cmp w8, #4    // cmp eax, TAG_STYLE
    b.eq _svg_walk_dom.done
    cmp w8, #3    // cmp eax, TAG_TITLE
    b.eq _svg_walk_dom.done
    cmp w8, #5    // cmp eax, TAG_SCRIPT
    b.eq _svg_walk_dom.done
    cmp w8, #51    // cmp eax, TAG_TEMPLATE
    b.eq _svg_walk_dom.done

// Container HTML-known tags: <a> or nested <svg>
    cmp w8, #21    // cmp eax, TAG_A
    b.eq _svg_walk_dom.known_grp
    cmp w8, #45    // cmp eax, TAG_SVG
    b.eq _svg_walk_dom.nested_svg

    ldr x23, [x22, #24]    // mov r14, [r13 + NODE_TEXT_PTR]
    ldr w24, [x22, #32]    // mov r15d, [r13 + NODE_TEXT_LEN]
    cbz x23, _svg_walk_dom.walk_kids
    cmp w24, #0
    b.le _svg_walk_dom.walk_kids

// Skip <defs>, <clipPath>, <mask>, <symbol>, <title>, <desc>, etc.
    mov x0, x23
    mov x1, x24
    call _svg_is_skip_tag
    cbnz w8, _svg_walk_dom.done

// Load attributes of this DOM node
    mov x0, x19
    mov w1, w21
    call _svg_load_dom_attrs

// Check <g>
    mov x0, x23
    mov x1, x24
    adrp x2, st_g
    add x2, x2, :lo12:st_g
    mov w3, #1
    call str_eq_ci
    cbnz w8, _svg_walk_dom.do_grp

// Leaf shape / <text> / <use>
    mov w2, #0
    mov w3, #0
    ldr w4, [x22, #12]    // mov r8d, [r13 + NODE_FIRST_CHILD]
    cmp w4, #0
    b.mi _svg_walk_dom.disp
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x5, w4
    lsl x5, x5, #7
    ldr w14, [x8, x5]    // cmp dword [rax + r9 + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.ne _svg_walk_dom.disp
    add x16, x8, x5    // mov rdx, [rax + r9 + NODE_TEXT_PTR]
    ldr x2, [x16, #24]
    add x16, x8, x5    // mov ecx, [rax + r9 + NODE_TEXT_LEN]
    ldr w3, [x16, #32]
_svg_walk_dom.disp:
    mov x0, x23
    mov x1, x24
    call _svg_dispatch_elem
    b _svg_walk_dom.done

_svg_walk_dom.known_grp:
    mov x0, x19
    mov w1, w21
    call _svg_load_dom_attrs
_svg_walk_dom.do_grp:
    call _svg_push_state
    call _svg_apply_common_attrs
    b _svg_walk_dom.grp_kids

_svg_walk_dom.nested_svg:
    mov x0, x19
    mov w1, w21
    call _svg_load_dom_attrs
    call _svg_push_state
    adrp x0, sa_x
    add x0, x0, :lo12:sa_x
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    str d0, [x28]
    adrp x0, sa_y
    add x0, x0, :lo12:sa_y
    mov w1, #1
    movi v0.2d, #0
    call _svg_attr_double
    mov v5.16b, v0.16b
    ldr d4, [x28]
    adrp x16, svg_d1
    ldr d0, [x16, :lo12:svg_d1]
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, svg_d1
    ldr d3, [x16, :lo12:svg_d1]
    call _svg_mul_matrix
    call _svg_apply_common_attrs

_svg_walk_dom.grp_kids:
    ldr w21, [x22, #12]    // mov r12d, [r13 + NODE_FIRST_CHILD]
_svg_walk_dom.gk_loop:
    cmp w21, #0
    b.mi _svg_walk_dom.grp_pop
    mov x0, x19
    mov w1, w21
    call _svg_walk_dom
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x8, x3    // mov r12d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w21, [x16, #20]
    b _svg_walk_dom.gk_loop
_svg_walk_dom.grp_pop:
    call _svg_pop_state
    b _svg_walk_dom.done

_svg_walk_dom.walk_kids:
    ldr w21, [x22, #12]    // mov r12d, [r13 + NODE_FIRST_CHILD]
_svg_walk_dom.k_loop:
    cmp w21, #0
    b.mi _svg_walk_dom.done
    mov x0, x19
    mov w1, w21
    call _svg_walk_dom
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x8, x3    // mov r12d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w21, [x16, #20]
    b _svg_walk_dom.k_loop

_svg_walk_dom.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
_svg_walk_dom.ret_now:
    return

// ============================================================================
// svg_render_dom_node(rdi=doc_ptr, esi=svg_node_idx, rdx=img_asset_ptr) -> rax (0 ok, -1 err)
// Renders an inline DOM <svg> subtree directly into img_asset_ptr:
//   1. Inherits real CSS foreground color (currentColor) via NODE_PARENT walk.
//   2. Queries css_get_ext(node_idx) for computed CSS width/height/font-size.
//   3. Falls back cleanly to <svg width/height> -> viewBox [8..640].
// ============================================================================
svg_render_dom_node:
    cbz x0, svg_render_dom_node.err
    cmp w1, #0
    b.mi svg_render_dom_node.err
    ldr w15, [x0, #32]    // cmp esi, [rdi + DOC_NODE_COUNT]
    cmp w1, w15
    b.ge svg_render_dom_node.err
    cbz x2, svg_render_dom_node.err

    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // doc_ptr
    mov w21, w1    // svg_node_idx
    mov x22, x2    // img_asset_ptr

    adrp x16, g_svg_cur_doc
    str x19, [x16, :lo12:g_svg_cur_doc]
    adrp x16, g_svg_xml_ptr
    str xzr, [x16, :lo12:g_svg_xml_ptr]
    adrp x16, g_svg_xml_len
    str xzr, [x16, :lo12:g_svg_xml_len]

// 1. Walk NODE_PARENT chain for real inherited currentColor (default 0xFF1F2328)
    movz w8, #0x2328
    movk w8, #0xff1f, lsl #16
    mov w3, w21
    mov w2, #128    // max parent hops
    ldr x4, [x19, #24]    // mov r8, [rbx + DOC_NODES_PTR]
    ldr w5, [x19, #32]    // mov r9d, [rbx + DOC_NODE_COUNT]
svg_render_dom_node.cc_walk:
    cbz w2, svg_render_dom_node.cc_done
    cmp w3, #0
    b.mi svg_render_dom_node.cc_done
    cmp w3, w5
    b.ge svg_render_dom_node.cc_done
    sxtw x9, w3
    lsl x9, x9, #7
    add x10, x4, x9
    ldrb w14, [x10, #61]    // test byte [r11 + NODE_STYLE_FLAGS], SFLAG_HAS_FG
    tst w14, #0x1
    b.eq svg_render_dom_node.cc_next
    ldr w0, [x10, #48]    // mov edi, [r11 + NODE_STYLE_FG]
    tst w0, #0xff000000
    b.eq svg_render_dom_node.cc_next
    mov w8, w0
    b svg_render_dom_node.cc_done
svg_render_dom_node.cc_next:
    ldr w3, [x10, #8]    // mov ecx, [r11 + NODE_PARENT]
    sub w2, w2, #1
    b svg_render_dom_node.cc_walk
svg_render_dom_node.cc_done:
    adrp x16, g_svg_init_cc
    str w8, [x16, :lo12:g_svg_init_cc]

// 2. Query css_get_ext(node_idx) for computed CSS width/height/font-size
    adrp x16, g_svg_css_w
    str wzr, [x16, :lo12:g_svg_css_w]
    adrp x16, g_svg_css_h
    str wzr, [x16, :lo12:g_svg_css_h]
    adrp x16, g_svg_css_h_auto
    str wzr, [x16, :lo12:g_svg_css_h_auto]
    adrp x16, svg_d16
    ldr d0, [x16, :lo12:svg_d16]
    adrp x16, g_svg_em_px
    str d0, [x16, :lo12:g_svg_em_px]

    mov w0, w21
    call css_get_ext
    cbz x8, svg_render_dom_node.css_done
    ldr w3, [x8]    // mov ecx, [rax + CE_WIDTH]
    cmp w3, #0
    b.gt svg_render_dom_node.css_w_clamp
    b.pl svg_render_dom_node.css_h
// Percentage CSS width (e.g. width: 100%; max-width: 600px) -> honor CE_MAX_W!
    ldr w3, [x8, #88]    // mov ecx, [rax + CE_MAX_W]
    cmp w3, #0
    b.le svg_render_dom_node.css_h
svg_render_dom_node.css_w_clamp:
    ldr w2, [x8, #88]    // mov edx, [rax + CE_MAX_W]
    cmp w2, #0
    b.le svg_render_dom_node.css_w_cap
    cmp w3, w2
    b.le svg_render_dom_node.css_w_cap
    mov w3, w2
svg_render_dom_node.css_w_cap:
    cmp w3, #800    // cmp ecx, SVG_MAX_W
    b.le svg_render_dom_node.css_w_st
    mov w3, #800    // mov ecx, SVG_MAX_W
svg_render_dom_node.css_w_st:
    adrp x16, g_svg_css_w
    str w3, [x16, :lo12:g_svg_css_w]
svg_render_dom_node.css_h:
    ldr w3, [x8, #4]    // mov ecx, [rax + CE_HEIGHT]
    cmp w3, #0
    b.le svg_render_dom_node.css_h_auto_chk
    adrp x16, g_svg_css_h
    str w3, [x16, :lo12:g_svg_css_h]
    b svg_render_dom_node.css_fs
svg_render_dom_node.css_h_auto_chk:
// CSS explicit width (or pct+max-width) with height:auto -> derive height from viewBox
    adrp x16, g_svg_css_w
    ldr w14, [x16, :lo12:g_svg_css_w]
    cmp w14, #0
    b.le svg_render_dom_node.css_fs
    mov w14, #1
    adrp x16, g_svg_css_h_auto
    str w14, [x16, :lo12:g_svg_css_h_auto]
svg_render_dom_node.css_fs:
    ldr w3, [x8, #100]    // mov ecx, [rax + CE_FONT_SIZE]
    cmp w3, #8
    b.lt svg_render_dom_node.css_done
    cmp w3, #128
    b.gt svg_render_dom_node.css_done
    scvtf d0, w3
    adrp x16, g_svg_em_px
    str d0, [x16, :lo12:g_svg_em_px]
svg_render_dom_node.css_done:

// 3. Load <svg> attributes & set up canvas
    mov x0, x19
    mov w1, w21
    call _svg_load_dom_attrs
    mov x0, x22
    mov w1, #0
    mov w2, #0
    call _svg_setup_canvas
    cmp w8, #0
    b.mi svg_render_dom_node.fail

// 4. Render all DOM children
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x8, x3    // mov r12d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w21, [x16, #12]
svg_render_dom_node.child_loop:
    cmp w21, #0
    b.mi svg_render_dom_node.ok
    mov x0, x19
    mov w1, w21
    call _svg_walk_dom
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x8, x3    // mov r12d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w21, [x16, #20]
    b svg_render_dom_node.child_loop

svg_render_dom_node.ok:
    adrp x16, g_svg_cur_doc
    str xzr, [x16, :lo12:g_svg_cur_doc]
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
svg_render_dom_node.fail:
    adrp x16, g_svg_cur_doc
    str xzr, [x16, :lo12:g_svg_cur_doc]
    mov x8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
svg_render_dom_node.err:
    mov x8, #-1
    return
