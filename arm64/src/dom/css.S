// Translated from src/dom/css.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/dom/css.asm - Pure x86-64 CSS4 Parser, Cascade, Colors & Style Engine (v0.7.0)
// Zero libc, zero external libraries.

// Reserved slot in DomDoc (bytes 152..255, after DOC_SHADOW_MAP_PTR/DOC_SHADOW_HOST_PTR)

// CssRule struct (96 bytes each, stored in DOC_CSS_RULES_PTR, up to DOM_MAX_CSS_RULES=16384)

// Dynamic mmap-backed CssExt arena (CE_* and CE_SIZE=320 come from include/abi.inc!)

// CE_POS_MASK bits (matching src/render/layout.asm)

// Dynamic mmap-backed CSS Custom Properties (--var: val), 4096 entries * 256 bytes = 1 MB virtual

// CSS Cascade 5 @layer table & @import table

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_css_ext_ptr:
    .skip 8
g_css_vars_ptr:
    .skip 8
g_css_var_count:
    .skip 4
g_css_var_inited:
    .skip 4
g_css_var_buckets:
    .skip 4096
g_css_parse_depth:
    .skip 4
g_css_nest_depth:
    .skip 4
g_css_sel_depth:
    .skip 4
g_css_math_depth:
    .skip 4
g_css_sup_depth:
    .skip 4
g_css_mix_depth:
    .skip 4
g_css_has_budget:
    .skip 4
g_css_cur_node:
    .skip 4
g_css_cur_node_ptr:
    .skip 8
g_css_cur_ext:
    .skip 8
g_css_cur_parent:
    .skip 8
g_css_cur_pext:
    .skip 8
g_css_rule_start:
    .skip 4
g_css_shadow_host:
    .skip 4
g_css_vp_width:
    .skip 4
g_css_vp_height:
    .skip 4
g_css_root_font_px:
    .skip 4
g_css_keyframes:
    .skip 4
g_cur_layer:
    .skip 4
g_layer_count:
    .skip 4
g_ext_layer_count:
    .skip 4
g_layer_lens:
    .skip 256
g_layer_names:
    .skip 4096
g_import_count:
    .skip 4
g_ext_import_count:
    .skip 4
g_import_lens:
    .skip 64
g_import_urls:
    .skip 8192
g_fontface_url_len:
    .skip 4
g_fontface_url:
    .skip 512
g_grid_area_cnt:
    .skip 4
.balign 8
g_grid_areas:
    .skip 1536    // (dword node_idx, dword pad, qword ptr, qword len)
g_content_esc_pos:
    .skip 4
g_content_esc_buf:
    .skip 4096    // decoded UTF-8 strings for CSS content:"\xxxx" escapes
g_mask_url_pos:
    .skip 4
g_mask_url_pool:
    .skip 65536    // persistent pool for var()-expanded mask-image URLs

.section .rodata, "a", %progbits
.balign 16

// IEEE-754 double constants for HSL, Oklab, Oklch, color-mix, sRGB gamma
.balign 8
f64_zero:
    .xword 0x0
f64_half:
    .xword 0x3fe0000000000000
f64_one:
    .xword 0x3ff0000000000000
f64_two:
    .xword 0x4000000000000000
f64_three:
    .xword 0x4008000000000000
f64_six:
    .xword 0x4018000000000000
f64_ten:
    .xword 0x4024000000000000
f64_sixty:
    .xword 0x404e000000000000
f64_ninety:
    .xword 0x4056800000000000
f64_hundred:
    .xword 0x4059000000000000
f64_180:
    .xword 0x4066800000000000
f64_255:
    .xword 0x406fe00000000000
f64_360:
    .xword 0x4076800000000000
f64_0_004:
    .xword 0x3f70624dd2f1a9fc
f64_2_55:
    .xword 0x4004666666666666
f64_deg_to_rad:
    .xword 0x3f91df46a2529d39
f64_rad_to_deg:
    .xword 0x404ca5dc1a63c1f8
f64_grad_to_deg:
    .xword 0x3feccccccccccccd
f64_srgb_thresh:
    .xword 0x3f69a5c37387b719
f64_srgb_12_92:
    .xword 0x4029d70a3d70a3d7
f64_srgb_1_055:
    .xword 0x3ff0e147ae147ae1
f64_srgb_0_055:
    .xword 0x3fac28f5c28f5c29
f64_srgb_inv_gam:
    .xword 0x3fdaaaaaaaaaaaab    // 1 / 2.4
f64_srgb_gam:
    .xword 0x4003333333333333
f64_srgb_lin_th:
    .xword 0x3fa4b5dcc63f1412
f64_cbrt_exp:
    .xword 0x3fd5555555555555
// Oklab -> LMS' matrix
f64_ok_la:
    .xword 0x3fd95d9920068c8a
f64_ok_lb:
    .xword 0x3fcb9f751ffa8cc8
f64_ok_ma:
    .xword 0xbfbb06117feec881
f64_ok_mb:
    .xword 0xbfb058bf3fe39e34
f64_ok_sa:
    .xword 0xbfb6e86f5fdf38b5
f64_ok_sb:
    .xword 0xbff4a9ecbffeaa8d
// LMS -> linear sRGB matrix
f64_lms_rl:
    .xword 0x40104e955dc3d73a
f64_lms_rm:
    .xword 0xc00a76317ea9de73
f64_lms_rs:
    .xword 0x3fcd906c3222ffef
f64_lms_gl:
    .xword 0xbff44b85a62c2aff
f64_lms_gm:
    .xword 0x4004e0c87d01bf65
f64_lms_gs:
    .xword 0xbfd5d82d4f5d4f2a
f64_lms_bl:
    .xword 0xbf712fea56e00671
f64_lms_bm:
    .xword 0xbfe68267c131178d
f64_lms_bs:
    .xword 0x3ffb5263caef6bcd
// Linear sRGB -> LMS matrix (for color-mix in oklch/oklab)
f64_rgb_lr:
    .xword 0x3fda61d629f2e197
f64_rgb_lg:
    .xword 0x3fe129a2d9e60e32
f64_rgb_lb:
    .xword 0x3faa572112081026
f64_rgb_mr:
    .xword 0x3fcb1fa76156a7c5
f64_rgb_mg:
    .xword 0x3fe5c84a69936914
f64_rgb_mb:
    .xword 0x3fbb7e5df0497455
f64_rgb_sr:
    .xword 0x3fb69afd7a044c17
f64_rgb_sg:
    .xword 0x3fd207ae728a2f45
f64_rgb_sb:
    .xword 0x3fe428c9177a5edb
// LMS' -> Oklab matrix
f64_lms_Ll:
    .xword 0x3fcaf02a3fe8a4fa
f64_lms_Lm:
    .xword 0x3fe9655120032aad
f64_lms_Ls:
    .xword 0xbf70add9bd572b38
f64_lms_al:
    .xword 0x3fffa5e1bfffde12
f64_lms_am:
    .xword 0xc0036dc1bffe5d3e
f64_lms_as:
    .xword 0x3fdcd686fff371a5
f64_lms_bl2:
    .xword 0x3f9a869680b729e0
f64_lms_bm2:
    .xword 0x3fe90c776001f502
f64_lms_bs2:
    .xword 0xbfe9e0ac0001353d
.balign 16
f64_abs_mask:
    .xword 0x7fffffffffffffff, 0x7fffffffffffffff

// Attribute names
cs_attr_style:
    .ascii "style"
    .byte 0
cs_attr_bgcolor:
    .ascii "bgcolor"
    .byte 0
cs_attr_align:
    .ascii "align"
    .byte 0
cs_attr_type:
    .ascii "type"
    .byte 0
cs_attr_hidden:
    .ascii "hidden"
    .byte 0
cs_attr_open:
    .ascii "open"
    .byte 0
cs_attr_checked:
    .ascii "checked"
    .byte 0
cs_attr_disabled:
    .ascii "disabled"
    .byte 0
cs_attr_id:
    .ascii "id"
    .byte 0
cs_attr_class:
    .ascii "class"
    .byte 0
cs_val_hidden:
    .ascii "hidden"
    .byte 0
cs_val_submit:
    .ascii "submit"
    .byte 0
cs_val_button:
    .ascii "button"
    .byte 0
cs_attr_rel:
    .ascii "rel"
    .byte 0
cs_attr_href:
    .ascii "href"
    .byte 0
cs_stylesheet:
    .ascii "stylesheet"
    .byte 0
cs_data_css:
    .ascii "data:text/css"
    .byte 0

// CSS property names
cp_color:
    .ascii "color"
    .byte 0
cp_bg:
    .ascii "background"
    .byte 0
cp_bg_color:
    .ascii "background-color"
    .byte 0
cp_bg_image:
    .ascii "background-image"
    .byte 0
cp_bg_pos:
    .ascii "background-position"
    .byte 0
cp_bg_repeat:
    .ascii "background-repeat"
    .byte 0
cp_bg_attach:
    .ascii "background-attachment"
    .byte 0
cp_display:
    .ascii "display"
    .byte 0
cp_margin:
    .ascii "margin"
    .byte 0
cp_m_top:
    .ascii "margin-top"
    .byte 0
cp_m_bot:
    .ascii "margin-bottom"
    .byte 0
cp_m_left:
    .ascii "margin-left"
    .byte 0
cp_m_right:
    .ascii "margin-right"
    .byte 0
cp_m_inline:
    .ascii "margin-inline"
    .byte 0
cp_m_inline_s:
    .ascii "margin-inline-start"
    .byte 0
cp_m_inline_e:
    .ascii "margin-inline-end"
    .byte 0
cp_m_block:
    .ascii "margin-block"
    .byte 0
cp_m_block_s:
    .ascii "margin-block-start"
    .byte 0
cp_m_block_e:
    .ascii "margin-block-end"
    .byte 0
cp_padding:
    .ascii "padding"
    .byte 0
cp_p_top:
    .ascii "padding-top"
    .byte 0
cp_p_bot:
    .ascii "padding-bottom"
    .byte 0
cp_p_left:
    .ascii "padding-left"
    .byte 0
cp_p_right:
    .ascii "padding-right"
    .byte 0
cp_p_inline:
    .ascii "padding-inline"
    .byte 0
cp_p_inline_s:
    .ascii "padding-inline-start"
    .byte 0
cp_p_inline_e:
    .ascii "padding-inline-end"
    .byte 0
cp_p_block:
    .ascii "padding-block"
    .byte 0
cp_p_block_s:
    .ascii "padding-block-start"
    .byte 0
cp_p_block_e:
    .ascii "padding-block-end"
    .byte 0
cp_font:
    .ascii "font"
    .byte 0
cp_font_size:
    .ascii "font-size"
    .byte 0
cp_line_height:
    .ascii "line-height"
    .byte 0
cp_font_weight:
    .ascii "font-weight"
    .byte 0
cp_font_style:
    .ascii "font-style"
    .byte 0
cp_font_family:
    .ascii "font-family"
    .byte 0
cp_text_align:
    .ascii "text-align"
    .byte 0
cp_text_dec:
    .ascii "text-decoration"
    .byte 0
cp_text_dec_line:
    .ascii "text-decoration-line"
    .byte 0
cp_text_transform:
    .ascii "text-transform"
    .byte 0
cp_text_overflow:
    .ascii "text-overflow"
    .byte 0
cp_letter_spacing:
    .ascii "letter-spacing"
    .byte 0
cp_border:
    .ascii "border"
    .byte 0
cp_border_top:
    .ascii "border-top"
    .byte 0
cp_border_right:
    .ascii "border-right"
    .byte 0
cp_border_bot:
    .ascii "border-bottom"
    .byte 0
cp_border_left:
    .ascii "border-left"
    .byte 0
cp_border_col:
    .ascii "border-color"
    .byte 0
cp_border_tc:
    .ascii "border-top-color"
    .byte 0
cp_border_rc:
    .ascii "border-right-color"
    .byte 0
cp_border_bc:
    .ascii "border-bottom-color"
    .byte 0
cp_border_lc:
    .ascii "border-left-color"
    .byte 0
cp_border_style:
    .ascii "border-style"
    .byte 0
cp_border_ts:
    .ascii "border-top-style"
    .byte 0
cp_border_rs:
    .ascii "border-right-style"
    .byte 0
cp_border_bs:
    .ascii "border-bottom-style"
    .byte 0
cp_border_ls:
    .ascii "border-left-style"
    .byte 0
cp_border_tw:
    .ascii "border-top-width"
    .byte 0
cp_border_rw:
    .ascii "border-right-width"
    .byte 0
cp_border_bw:
    .ascii "border-bottom-width"
    .byte 0
cp_border_lw:
    .ascii "border-left-width"
    .byte 0
cp_border_rad:
    .ascii "border-radius"
    .byte 0
cp_border_tl_rad:
    .ascii "border-top-left-radius"
    .byte 0
cp_border_tr_rad:
    .ascii "border-top-right-radius"
    .byte 0
cp_border_bl_rad:
    .ascii "border-bottom-left-radius"
    .byte 0
cp_border_br_rad:
    .ascii "border-bottom-right-radius"
    .byte 0
cv_round:
    .ascii "round"
    .byte 0
cp_flex_dir:
    .ascii "flex-direction"
    .byte 0
cp_flex_flow:
    .ascii "flex-flow"
    .byte 0
cp_mask:
    .ascii "mask"
    .byte 0
cp_mask_image:
    .ascii "mask-image"
    .byte 0
cp_webkit_mask:
    .ascii "-webkit-mask"
    .byte 0
cp_webkit_mask_img:
    .ascii "-webkit-mask-image"
    .byte 0
cp_just_cont:
    .ascii "justify-content"
    .byte 0
cp_align_items:
    .ascii "align-items"
    .byte 0
cp_align_self:
    .ascii "align-self"
    .byte 0
cp_flex_wrap:
    .ascii "flex-wrap"
    .byte 0
cp_flex_grow:
    .ascii "flex-grow"
    .byte 0
cp_flex_shrink:
    .ascii "flex-shrink"
    .byte 0
cp_flex_basis:
    .ascii "flex-basis"
    .byte 0
cp_flex:
    .ascii "flex"
    .byte 0
cp_order:
    .ascii "order"
    .byte 0
cp_gap:
    .ascii "gap"
    .byte 0
cp_col_gap:
    .ascii "column-gap"
    .byte 0
cp_row_gap:
    .ascii "row-gap"
    .byte 0
cp_grid_cols:
    .ascii "grid-template-columns"
    .byte 0
cp_grid_template:
    .ascii "grid-template"
    .byte 0
cp_grid_areas:
    .ascii "grid-template-areas"
    .byte 0
cp_grid_area:
    .ascii "grid-area"
    .byte 0
cp_grid_col:
    .ascii "grid-column"
    .byte 0
cp_grid_row:
    .ascii "grid-row"
    .byte 0
cp_position:
    .ascii "position"
    .byte 0
cp_top:
    .ascii "top"
    .byte 0
cp_left:
    .ascii "left"
    .byte 0
cp_right:
    .ascii "right"
    .byte 0
cp_bottom:
    .ascii "bottom"
    .byte 0
cp_inset:
    .ascii "inset"
    .byte 0
cp_inset_inline:
    .ascii "inset-inline"
    .byte 0
cp_inset_block:
    .ascii "inset-block"
    .byte 0
cp_width:
    .ascii "width"
    .byte 0
cp_inline_size:
    .ascii "inline-size"
    .byte 0
cp_min_width:
    .ascii "min-width"
    .byte 0
cp_max_width:
    .ascii "max-width"
    .byte 0
cp_height:
    .ascii "height"
    .byte 0
cp_block_size:
    .ascii "block-size"
    .byte 0
cp_min_height:
    .ascii "min-height"
    .byte 0
cp_max_height:
    .ascii "max-height"
    .byte 0
cp_overflow:
    .ascii "overflow"
    .byte 0
cp_overflow_x:
    .ascii "overflow-x"
    .byte 0
cp_overflow_y:
    .ascii "overflow-y"
    .byte 0
cp_visibility:
    .ascii "visibility"
    .byte 0
cp_white_space:
    .ascii "white-space"
    .byte 0
cp_list_style:
    .ascii "list-style"
    .byte 0
cp_list_style_type:
    .ascii "list-style-type"
    .byte 0
cp_border_w:
    .ascii "border-width"
    .byte 0
cp_z_index:
    .ascii "z-index"
    .byte 0
cp_opacity:
    .ascii "opacity"
    .byte 0
cp_box_shadow:
    .ascii "box-shadow"
    .byte 0
cp_box_sizing:
    .ascii "box-sizing"
    .byte 0
cp_transform:
    .ascii "transform"
    .byte 0
cp_float:
    .ascii "float"
    .byte 0
cp_clear:
    .ascii "clear"
    .byte 0
cp_content:
    .ascii "content"
    .byte 0
cp_clip:
    .ascii "clip"
    .byte 0
cp_clip_path:
    .ascii "clip-path"
    .byte 0

// CSS3/CSS4 keywords, functions & at-rules
cv_border_box:
    .ascii "border-box"
    .byte 0
cv_content_box:
    .ascii "content-box"
    .byte 0
cv_both:
    .ascii "both"
    .byte 0
cv_calc_lp:
    .ascii "calc("
    .byte 0
cv_min_lp:
    .ascii "min("
    .byte 0
cv_max_lp:
    .ascii "max("
    .byte 0
cv_clamp_lp:
    .ascii "clamp("
    .byte 0
cv_mod_lp:
    .ascii "mod("
    .byte 0
cv_minmax_lp:
    .ascii "minmax("
    .byte 0
cv_var_lp:
    .ascii "var("
    .byte 0
cv_translate_lp:
    .ascii "translate("
    .byte 0
cv_translate3d_lp:
    .ascii "translate3d("
    .byte 0
cv_translatex_lp:
    .ascii "translatex("
    .byte 0
cv_translatey_lp:
    .ascii "translatey("
    .byte 0
cv_scale_lp:
    .ascii "scale("
    .byte 0
cv_scalex_lp:
    .ascii "scalex("
    .byte 0
cv_scaley_lp:
    .ascii "scaley("
    .byte 0
cv_rotate_lp:
    .ascii "rotate("
    .byte 0
cv_unset:
    .ascii "unset"
    .byte 0
cv_serif:
    .ascii "serif"
    .byte 0
cv_georgia:
    .ascii "georgia"
    .byte 0
cv_times:
    .ascii "times"
    .byte 0
cv_garamond:
    .ascii "garamond"
    .byte 0
cv_display_font:
    .ascii "display"
    .byte 0
cv_wrap_reverse:
    .ascii "wrap-reverse"
    .byte 0
cv_lin_grad_lp:
    .ascii "linear-gradient("
    .byte 0
cv_rad_grad_lp:
    .ascii "radial-gradient("
    .byte 0
cv_rep_lin_grad_lp:
    .ascii "repeating-linear-gradient("
    .byte 0
cv_rep_rad_grad_lp:
    .ascii "repeating-radial-gradient("
    .byte 0
cv_rect_lp:
    .ascii "rect("
    .byte 0
cv_inset_lp:
    .ascii "inset("
    .byte 0
cv_at_media:
    .ascii "@media"
    .byte 0
cv_at_layer:
    .ascii "@layer"
    .byte 0
cv_at_supports:
    .ascii "@supports"
    .byte 0
cv_at_container:
    .ascii "@container"
    .byte 0
cv_at_scope:
    .ascii "@scope"
    .byte 0
cv_at_import:
    .ascii "@import"
    .byte 0
cv_at_fontface:
    .ascii "@font-face"
    .byte 0
cv_at_keyframes:
    .ascii "@keyframes"
    .byte 0
cv_max_width_c:
    .ascii "max-width"
    .byte 0
cv_min_width_c:
    .ascii "min-width"
    .byte 0
cv_max_height_c:
    .ascii "max-height"
    .byte 0
cv_min_height_c:
    .ascii "min-height"
    .byte 0
cv_prefers_cs:
    .ascii "prefers-color-scheme"
    .byte 0
cv_prefers_rm:
    .ascii "prefers-reduced-motion"
    .byte 0
cv_orientation:
    .ascii "orientation"
    .byte 0
cv_landscape:
    .ascii "landscape"
    .byte 0
cv_portrait:
    .ascii "portrait"
    .byte 0
cv_reduce:
    .ascii "reduce"
    .byte 0
cv_dark:
    .ascii "dark"
    .byte 0
cv_light:
    .ascii "light"
    .byte 0
cv_print:
    .ascii "print"
    .byte 0
cv_speech:
    .ascii "speech"
    .byte 0
cv_screen:
    .ascii "screen"
    .byte 0
cv_all:
    .ascii "all"
    .byte 0
cv_not:
    .ascii "not"
    .byte 0
cv_and:
    .ascii "and"
    .byte 0
cv_or:
    .ascii "or"
    .byte 0
cv_selector_lp:
    .ascii "selector("
    .byte 0
cv_url_lp:
    .ascii "url("
    .byte 0
cv_root:
    .ascii ":root"
    .byte 0
cv_before2:
    .ascii "::before"
    .byte 0
cv_before1:
    .ascii ":before"
    .byte 0
cv_after2:
    .ascii "::after"
    .byte 0
cv_after1:
    .ascii ":after"
    .byte 0

// CSS keyword values
cv_none:
    .ascii "none"
    .byte 0
cv_block:
    .ascii "block"
    .byte 0
cv_inline:
    .ascii "inline"
    .byte 0
cv_inline_block:
    .ascii "inline-block"
    .byte 0
cv_flex:
    .ascii "flex"
    .byte 0
cv_inline_flex:
    .ascii "inline-flex"
    .byte 0
cv_grid:
    .ascii "grid"
    .byte 0
cv_inline_grid:
    .ascii "inline-grid"
    .byte 0
cv_contents:
    .ascii "contents"
    .byte 0
cv_repeat_lp:
    .ascii "repeat("
    .byte 0
cv_auto_fit:
    .ascii "auto-fit"
    .byte 0
cv_auto_fill:
    .ascii "auto-fill"
    .byte 0
cv_span:
    .ascii "span"
    .byte 0
cv_fixed:
    .ascii "fixed"
    .byte 0
cv_sticky:
    .ascii "sticky"
    .byte 0
cv_static:
    .ascii "static"
    .byte 0
cv_relative:
    .ascii "relative"
    .byte 0
cv_absolute:
    .ascii "absolute"
    .byte 0
cv_row:
    .ascii "row"
    .byte 0
cv_column:
    .ascii "column"
    .byte 0
cv_row_reverse:
    .ascii "row-reverse"
    .byte 0
cv_col_reverse:
    .ascii "column-reverse"
    .byte 0
cv_max_content:
    .ascii "max-content"
    .byte 0
cv_min_content:
    .ascii "min-content"
    .byte 0
cv_fit_content:
    .ascii "fit-content"
    .byte 0
cv_flex_start:
    .ascii "flex-start"
    .byte 0
cv_start:
    .ascii "start"
    .byte 0
cv_flex_end:
    .ascii "flex-end"
    .byte 0
cv_end:
    .ascii "end"
    .byte 0
cv_space_between:
    .ascii "space-between"
    .byte 0
cv_space_around:
    .ascii "space-around"
    .byte 0
cv_space_evenly:
    .ascii "space-evenly"
    .byte 0
cv_stretch:
    .ascii "stretch"
    .byte 0
cv_wrap:
    .ascii "wrap"
    .byte 0
cv_nowrap:
    .ascii "nowrap"
    .byte 0
cv_bold:
    .ascii "bold"
    .byte 0
cv_bolder:
    .ascii "bolder"
    .byte 0
cv_lighter:
    .ascii "lighter"
    .byte 0
cv_normal:
    .ascii "normal"
    .byte 0
cv_italic:
    .ascii "italic"
    .byte 0
cv_oblique:
    .ascii "oblique"
    .byte 0
cv_left:
    .ascii "left"
    .byte 0
cv_center:
    .ascii "center"
    .byte 0
cv_right:
    .ascii "right"
    .byte 0
cv_top:
    .ascii "top"
    .byte 0
cv_bottom:
    .ascii "bottom"
    .byte 0
cv_underline:
    .ascii "underline"
    .byte 0
cv_line_through:
    .ascii "line-through"
    .byte 0
cv_uppercase:
    .ascii "uppercase"
    .byte 0
cv_lowercase:
    .ascii "lowercase"
    .byte 0
cv_capitalize:
    .ascii "capitalize"
    .byte 0
cv_ellipsis:
    .ascii "ellipsis"
    .byte 0
cv_clip:
    .ascii "clip"
    .byte 0
cv_mono:
    .ascii "mono"
    .byte 0
cv_consolas:
    .ascii "consolas"
    .byte 0
cv_menlo:
    .ascii "menlo"
    .byte 0
cv_courier:
    .ascii "courier"
    .byte 0
cv_important:
    .ascii "!important"
    .byte 0
cv_rgb:
    .ascii "rgb("
    .byte 0
cv_rgba:
    .ascii "rgba("
    .byte 0
cv_hsl:
    .ascii "hsl("
    .byte 0
cv_hsla:
    .ascii "hsla("
    .byte 0
cv_oklch:
    .ascii "oklch("
    .byte 0
cv_oklab:
    .ascii "oklab("
    .byte 0
cv_color_mix:
    .ascii "color-mix("
    .byte 0
cv_currentcolor:
    .ascii "currentcolor"
    .byte 0
cv_em:
    .ascii "em"
    .byte 0
cv_ex:
    .ascii "ex"
    .byte 0
cv_ch:
    .ascii "ch"
    .byte 0
cv_rem:
    .ascii "rem"
    .byte 0
cv_px:
    .ascii "px"
    .byte 0
cv_pt:
    .ascii "pt"
    .byte 0
cv_mm:
    .ascii "mm"
    .byte 0
cv_cm:
    .ascii "cm"
    .byte 0
cv_in:
    .ascii "in"
    .byte 0
cv_vw:
    .ascii "vw"
    .byte 0
cv_vh:
    .ascii "vh"
    .byte 0
cv_dvh:
    .ascii "dvh"
    .byte 0
cv_svh:
    .ascii "svh"
    .byte 0
cv_lvh:
    .ascii "lvh"
    .byte 0
cv_vmin:
    .ascii "vmin"
    .byte 0
cv_vmax:
    .ascii "vmax"
    .byte 0
cv_deg:
    .ascii "deg"
    .byte 0
cv_rad:
    .ascii "rad"
    .byte 0
cv_grad:
    .ascii "grad"
    .byte 0
cv_turn:
    .ascii "turn"
    .byte 0
cv_table:
    .ascii "table"
    .byte 0
cv_table_row:
    .ascii "table-row"
    .byte 0
cv_table_cell:
    .ascii "table-cell"
    .byte 0
cv_list_item:
    .ascii "list-item"
    .byte 0
cv_auto:
    .ascii "auto"
    .byte 0
cv_initial:
    .ascii "initial"
    .byte 0
cv_inherit:
    .ascii "inherit"
    .byte 0
cv_hidden:
    .ascii "hidden"
    .byte 0
cv_visible:
    .ascii "visible"
    .byte 0
cv_pre:
    .ascii "pre"
    .byte 0
cv_pre_wrap:
    .ascii "pre-wrap"
    .byte 0
cv_solid:
    .ascii "solid"
    .byte 0
cv_dashed:
    .ascii "dashed"
    .byte 0
cv_dotted:
    .ascii "dotted"
    .byte 0
cv_double:
    .ascii "double"
    .byte 0
cv_thin:
    .ascii "thin"
    .byte 0
cv_medium:
    .ascii "medium"
    .byte 0
cv_thick:
    .ascii "thick"
    .byte 0
cv_no_repeat:
    .ascii "no-repeat"
    .byte 0
cv_imp_word:
    .ascii "important"
    .byte 0
cv_inset_kw:
    .ascii "inset"
    .byte 0
cv_to_sp:
    .ascii "to "
    .byte 0
cv_in_sp:
    .ascii "in "
    .byte 0
cv_oklch_kw:
    .ascii "oklch"
    .byte 0
cv_oklab_kw:
    .ascii "oklab"
    .byte 0
cv_odd:
    .ascii "odd"
    .byte 0
cv_even:
    .ascii "even"
    .byte 0
cv_subgrid:
    .ascii "subgrid"
    .byte 0

// Pseudo-class names
cv_ps_link:
    .ascii "link"
    .byte 0
cv_ps_any_link:
    .ascii "any-link"
    .byte 0
cv_ps_fchild:
    .ascii "first-child"
    .byte 0
cv_ps_lchild:
    .ascii "last-child"
    .byte 0
cv_ps_ochild:
    .ascii "only-child"
    .byte 0
cv_ps_nth_child:
    .ascii "nth-child"
    .byte 0
cv_ps_nth_lchild:
    .ascii "nth-last-child"
    .byte 0
cv_ps_ftype:
    .ascii "first-of-type"
    .byte 0
cv_ps_ltype:
    .ascii "last-of-type"
    .byte 0
cv_ps_otype:
    .ascii "only-of-type"
    .byte 0
cv_ps_nth_type:
    .ascii "nth-of-type"
    .byte 0
cv_ps_root:
    .ascii "root"
    .byte 0
cv_ps_host:
    .ascii "host"
    .byte 0
cv_ps_empty:
    .ascii "empty"
    .byte 0
cv_ps_checked:
    .ascii "checked"
    .byte 0
cv_ps_disabled:
    .ascii "disabled"
    .byte 0
cv_ps_enabled:
    .ascii "enabled"
    .byte 0
cv_ps_open:
    .ascii "open"
    .byte 0
cv_ps_is:
    .ascii "is"
    .byte 0
cv_ps_where:
    .ascii "where"
    .byte 0
cv_ps_not:
    .ascii "not"
    .byte 0
cv_ps_has:
    .ascii "has"
    .byte 0
cv_ps_hover:
    .ascii "hover"
    .byte 0
cv_ps_active:
    .ascii "active"
    .byte 0
cv_ps_focus:
    .ascii "focus"
    .byte 0
cv_ps_focus_vis:
    .ascii "focus-visible"
    .byte 0
cv_ps_focus_in:
    .ascii "focus-within"
    .byte 0
cv_ps_visited:
    .ascii "visited"
    .byte 0
cv_ps_target:
    .ascii "target"
    .byte 0
cv_ps_ph_shown:
    .ascii "placeholder-shown"
    .byte 0
cv_ps_invalid:
    .ascii "invalid"
    .byte 0
cv_ps_indet:
    .ascii "indeterminate"
    .byte 0
cv_ps_autofill:
    .ascii "autofill"
    .byte 0

// Named colors (CSS4 standard palette)
cn_black:
    .ascii "black"
    .byte 0
cn_white:
    .ascii "white"
    .byte 0
cn_red:
    .ascii "red"
    .byte 0
cn_green:
    .ascii "green"
    .byte 0
cn_blue:
    .ascii "blue"
    .byte 0
cn_yellow:
    .ascii "yellow"
    .byte 0
cn_cyan:
    .ascii "cyan"
    .byte 0
cn_magenta:
    .ascii "magenta"
    .byte 0
cn_gray:
    .ascii "gray"
    .byte 0
cn_grey:
    .ascii "grey"
    .byte 0
cn_lightgray:
    .ascii "lightgray"
    .byte 0
cn_lightgrey:
    .ascii "lightgrey"
    .byte 0
cn_darkgray:
    .ascii "darkgray"
    .byte 0
cn_darkgrey:
    .ascii "darkgrey"
    .byte 0
cn_dimgray:
    .ascii "dimgray"
    .byte 0
cn_dimgrey:
    .ascii "dimgrey"
    .byte 0
cn_gainsboro:
    .ascii "gainsboro"
    .byte 0
cn_whitesmoke:
    .ascii "whitesmoke"
    .byte 0
cn_orange:
    .ascii "orange"
    .byte 0
cn_darkorange:
    .ascii "darkorange"
    .byte 0
cn_orangered:
    .ascii "orangered"
    .byte 0
cn_tomato:
    .ascii "tomato"
    .byte 0
cn_purple:
    .ascii "purple"
    .byte 0
cn_rebeccapurple:
    .ascii "rebeccapurple"
    .byte 0
cn_violet:
    .ascii "violet"
    .byte 0
cn_plum:
    .ascii "plum"
    .byte 0
cn_orchid:
    .ascii "orchid"
    .byte 0
cn_lavender:
    .ascii "lavender"
    .byte 0
cn_pink:
    .ascii "pink"
    .byte 0
cn_hotpink:
    .ascii "hotpink"
    .byte 0
cn_deeppink:
    .ascii "deeppink"
    .byte 0
cn_brown:
    .ascii "brown"
    .byte 0
cn_saddlebrown:
    .ascii "saddlebrown"
    .byte 0
cn_sienna:
    .ascii "sienna"
    .byte 0
cn_chocolate:
    .ascii "chocolate"
    .byte 0
cn_tan:
    .ascii "tan"
    .byte 0
cn_wheat:
    .ascii "wheat"
    .byte 0
cn_beige:
    .ascii "beige"
    .byte 0
cn_ivory:
    .ascii "ivory"
    .byte 0
cn_linen:
    .ascii "linen"
    .byte 0
cn_snow:
    .ascii "snow"
    .byte 0
cn_navy:
    .ascii "navy"
    .byte 0
cn_darkblue:
    .ascii "darkblue"
    .byte 0
cn_mediumblue:
    .ascii "mediumblue"
    .byte 0
cn_royalblue:
    .ascii "royalblue"
    .byte 0
cn_dodgerblue:
    .ascii "dodgerblue"
    .byte 0
cn_cornflowerblue:
    .ascii "cornflowerblue"
    .byte 0
cn_steelblue:
    .ascii "steelblue"
    .byte 0
cn_skyblue:
    .ascii "skyblue"
    .byte 0
cn_deepskyblue:
    .ascii "deepskyblue"
    .byte 0
cn_lightblue:
    .ascii "lightblue"
    .byte 0
cn_aliceblue:
    .ascii "aliceblue"
    .byte 0
cn_midnightblue:
    .ascii "midnightblue"
    .byte 0
cn_slateblue:
    .ascii "slateblue"
    .byte 0
cn_slategray:
    .ascii "slategray"
    .byte 0
cn_slategrey:
    .ascii "slategrey"
    .byte 0
cn_lightslategray:
    .ascii "lightslategray"
    .byte 0
cn_darkslategray:
    .ascii "darkslategray"
    .byte 0
cn_teal:
    .ascii "teal"
    .byte 0
cn_darkcyan:
    .ascii "darkcyan"
    .byte 0
cn_turquoise:
    .ascii "turquoise"
    .byte 0
cn_aquamarine:
    .ascii "aquamarine"
    .byte 0
cn_olive:
    .ascii "olive"
    .byte 0
cn_darkgreen:
    .ascii "darkgreen"
    .byte 0
cn_forestgreen:
    .ascii "forestgreen"
    .byte 0
cn_seagreen:
    .ascii "seagreen"
    .byte 0
cn_mediumseagreen:
    .ascii "mediumseagreen"
    .byte 0
cn_limegreen:
    .ascii "limegreen"
    .byte 0
cn_lightgreen:
    .ascii "lightgreen"
    .byte 0
cn_springgreen:
    .ascii "springgreen"
    .byte 0
cn_yellowgreen:
    .ascii "yellowgreen"
    .byte 0
cn_maroon:
    .ascii "maroon"
    .byte 0
cn_darkred:
    .ascii "darkred"
    .byte 0
cn_firebrick:
    .ascii "firebrick"
    .byte 0
cn_indianred:
    .ascii "indianred"
    .byte 0
cn_salmon:
    .ascii "salmon"
    .byte 0
cn_silver:
    .ascii "silver"
    .byte 0
cn_gold:
    .ascii "gold"
    .byte 0
cn_goldenrod:
    .ascii "goldenrod"
    .byte 0
cn_khaki:
    .ascii "khaki"
    .byte 0
cn_indigo:
    .ascii "indigo"
    .byte 0
cn_blueviolet:
    .ascii "blueviolet"
    .byte 0
cn_coral:
    .ascii "coral"
    .byte 0
cn_crimson:
    .ascii "crimson"
    .byte 0
cn_aqua:
    .ascii "aqua"
    .byte 0
cn_lime:
    .ascii "lime"
    .byte 0
cn_fuchsia:
    .ascii "fuchsia"
    .byte 0
cn_azure:
    .ascii "azure"
    .byte 0
cn_mintcream:
    .ascii "mintcream"
    .byte 0
cn_ghostwhite:
    .ascii "ghostwhite"
    .byte 0
cn_transparent:
    .ascii "transparent"
    .byte 0

// Color table entry (16 bytes): {qword name_ptr, dword argb, dword name_len}
.balign 8
named_colors:
    .xword cn_black
    .word 0xff000000, 5
    .xword cn_white
    .word 0xffffffff, 5
    .xword cn_red
    .word 0xffff0000, 3
    .xword cn_green
    .word 0xff008000, 5
    .xword cn_blue
    .word 0xff0000ff, 4
    .xword cn_yellow
    .word 0xffffff00, 6
    .xword cn_cyan
    .word 0xff00ffff, 4
    .xword cn_magenta
    .word 0xffff00ff, 7
    .xword cn_gray
    .word 0xff808080, 4
    .xword cn_grey
    .word 0xff808080, 4
    .xword cn_lightgray
    .word 0xffd3d3d3, 9
    .xword cn_lightgrey
    .word 0xffd3d3d3, 9
    .xword cn_darkgray
    .word 0xffa9a9a9, 8
    .xword cn_darkgrey
    .word 0xffa9a9a9, 8
    .xword cn_dimgray
    .word 0xff696969, 7
    .xword cn_dimgrey
    .word 0xff696969, 7
    .xword cn_gainsboro
    .word 0xffdcdcdc, 9
    .xword cn_whitesmoke
    .word 0xfff5f5f5, 10
    .xword cn_orange
    .word 0xffffa500, 6
    .xword cn_darkorange
    .word 0xffff8c00, 10
    .xword cn_orangered
    .word 0xffff4500, 9
    .xword cn_tomato
    .word 0xffff6347, 6
    .xword cn_purple
    .word 0xff800080, 6
    .xword cn_rebeccapurple
    .word 0xff663399, 13
    .xword cn_violet
    .word 0xffee82ee, 6
    .xword cn_plum
    .word 0xffdda0dd, 4
    .xword cn_orchid
    .word 0xffda70d6, 6
    .xword cn_lavender
    .word 0xffe6e6fa, 8
    .xword cn_pink
    .word 0xffffc0cb, 4
    .xword cn_hotpink
    .word 0xffff69b4, 7
    .xword cn_deeppink
    .word 0xffff1493, 8
    .xword cn_brown
    .word 0xffa52a2a, 5
    .xword cn_saddlebrown
    .word 0xff8b4513, 11
    .xword cn_sienna
    .word 0xffa0522d, 6
    .xword cn_chocolate
    .word 0xffd2691e, 9
    .xword cn_tan
    .word 0xffd2b48c, 3
    .xword cn_wheat
    .word 0xfff5deb3, 5
    .xword cn_beige
    .word 0xfff5f5dc, 5
    .xword cn_ivory
    .word 0xfffffff0, 5
    .xword cn_linen
    .word 0xfffaf0e6, 5
    .xword cn_snow
    .word 0xfffffafa, 4
    .xword cn_navy
    .word 0xff000080, 4
    .xword cn_darkblue
    .word 0xff00008b, 8
    .xword cn_mediumblue
    .word 0xff0000cd, 10
    .xword cn_royalblue
    .word 0xff4169e1, 9
    .xword cn_dodgerblue
    .word 0xff1e90ff, 10
    .xword cn_cornflowerblue
    .word 0xff6495ed, 14
    .xword cn_steelblue
    .word 0xff4682b4, 9
    .xword cn_skyblue
    .word 0xff87ceeb, 7
    .xword cn_deepskyblue
    .word 0xff00bfff, 11
    .xword cn_lightblue
    .word 0xffadd8e6, 9
    .xword cn_aliceblue
    .word 0xfff0f8ff, 9
    .xword cn_midnightblue
    .word 0xff191970, 12
    .xword cn_slateblue
    .word 0xff6a5acd, 9
    .xword cn_slategray
    .word 0xff708090, 9
    .xword cn_slategrey
    .word 0xff708090, 9
    .xword cn_lightslategray
    .word 0xff778899, 14
    .xword cn_darkslategray
    .word 0xff2f4f4f, 13
    .xword cn_teal
    .word 0xff008080, 4
    .xword cn_darkcyan
    .word 0xff008b8b, 8
    .xword cn_turquoise
    .word 0xff40e0d0, 9
    .xword cn_aquamarine
    .word 0xff7fffd4, 10
    .xword cn_olive
    .word 0xff808000, 5
    .xword cn_darkgreen
    .word 0xff006400, 9
    .xword cn_forestgreen
    .word 0xff228b22, 11
    .xword cn_seagreen
    .word 0xff2e8b57, 8
    .xword cn_mediumseagreen
    .word 0xff3cb371, 14
    .xword cn_limegreen
    .word 0xff32cd32, 9
    .xword cn_lightgreen
    .word 0xff90ee90, 10
    .xword cn_springgreen
    .word 0xff00ff7f, 11
    .xword cn_yellowgreen
    .word 0xff9acd32, 11
    .xword cn_maroon
    .word 0xff800000, 6
    .xword cn_darkred
    .word 0xff8b0000, 7
    .xword cn_firebrick
    .word 0xffb22222, 9
    .xword cn_indianred
    .word 0xffcd5c5c, 9
    .xword cn_salmon
    .word 0xfffa8072, 6
    .xword cn_silver
    .word 0xffc0c0c0, 6
    .xword cn_gold
    .word 0xffffd700, 4
    .xword cn_goldenrod
    .word 0xffdaa520, 9
    .xword cn_khaki
    .word 0xfff0e68c, 5
    .xword cn_indigo
    .word 0xff4b0082, 6
    .xword cn_blueviolet
    .word 0xff8a2be2, 10
    .xword cn_coral
    .word 0xffff7f50, 5
    .xword cn_crimson
    .word 0xffdc143c, 7
    .xword cn_aqua
    .word 0xff00ffff, 4
    .xword cn_lime
    .word 0xff00ff00, 4
    .xword cn_fuchsia
    .word 0xffff00ff, 7
    .xword cn_azure
    .word 0xfff0ffff, 5
    .xword cn_mintcream
    .word 0xfff5fffa, 9
    .xword cn_ghostwhite
    .word 0xfff8f8ff, 10
    .xword cn_transparent
    .word 0, 11

.section .text, "ax", %progbits
.balign 16

.global css_apply_document
.global css_parse_inline_prop
.global css_parse_color
.global css_parse_external_sheet
.global css_get_ext
.global css_get_fontface_url
.global css_get_import_url
.global css_set_viewport

// ============================================================================
// css_set_viewport(edi=w, esi=h)
// Configures active viewport dimensions for @media / @container / vw / vh.
// ============================================================================
css_set_viewport:
    cmp w0, #0
    b.le css_set_viewport.chk_h
    adrp x16, g_css_vp_width
    str w0, [x16, :lo12:g_css_vp_width]
css_set_viewport.chk_h:
    cmp w1, #0
    b.le css_set_viewport.done
    adrp x16, g_css_vp_height
    str w1, [x16, :lo12:g_css_vp_height]
css_set_viewport.done:
    return

// ============================================================================
// Internal: _css_vp_w() -> eax, _css_vp_h() -> eax
// ============================================================================
_css_vp_w:
    adrp x16, g_css_vp_width
    ldr w8, [x16, :lo12:g_css_vp_width]
    cmp w8, #0
    b.gt _css_vp_w.ret
    mov w8, #1280    // mov eax, ASSEMBLIUM_DEFAULT_W
_css_vp_w.ret:
    return

_css_vp_h:
    adrp x16, g_css_vp_height
    ldr w8, [x16, :lo12:g_css_vp_height]
    cmp w8, #0
    b.gt _css_vp_h.ret
    mov w8, #800    // mov eax, ASSEMBLIUM_DEFAULT_H
_css_vp_h.ret:
    return

// ============================================================================
// Internal: _css_ensure_ext() -> rax = g_css_ext_ptr (or 0 on OOM)
// ============================================================================
_css_ensure_ext:
    adrp x16, g_css_ext_ptr
    ldr x8, [x16, :lo12:g_css_ext_ptr]
    cbnz x8, _css_ensure_ext.ok
    movz w0, #0xb8, lsl #16    // mov rdi, CSS_EXT_BYTES
    call mem_alloc_pages
    adrp x16, g_css_ext_ptr
    str x8, [x16, :lo12:g_css_ext_ptr]
_css_ensure_ext.ok:
    return

// ============================================================================
// Internal: _css_ensure_vars() -> rax = g_css_vars_ptr (or 0 on OOM)
// ============================================================================
_css_ensure_vars:
    adrp x16, g_css_vars_ptr
    ldr x8, [x16, :lo12:g_css_vars_ptr]
    cbnz x8, _css_ensure_vars.chk_init
    mov w0, #0x200000    // mov rdi, CSS_VARS_BYTES
    call mem_alloc_pages
    adrp x16, g_css_vars_ptr
    str x8, [x16, :lo12:g_css_vars_ptr]
    cbz x8, _css_ensure_vars.ret
_css_ensure_vars.chk_init:
    adrp x16, g_css_var_inited
    ldr w14, [x16, :lo12:g_css_var_inited]
    cbnz w14, _css_ensure_vars.ret
    str x8, [x28, #-8]!
    call css_vars_reset
    ldr x8, [x28], #8
_css_ensure_vars.ret:
    return

// ============================================================================
// css_get_ext(edi=node_idx) -> rax = CssExt* (or 0 if unallocated or out of range)
// ============================================================================
css_get_ext:
    cmp w0, #0
    b.mi css_get_ext.null
    cmp w0, #32768    // cmp edi, CSS_EXT_MAX_NODES
    b.hs css_get_ext.null
    adrp x16, g_css_ext_ptr
    ldr x3, [x16, :lo12:g_css_ext_ptr]
    cbz x3, css_get_ext.null
    sxtw x8, w0
    mov x13, #368    // imul rax, rax, CE_SIZE  ; CE_SIZE = 320 (NOT power of 2!)
    mul x8, x8, x13
    add x8, x8, x3
    return
css_get_ext.null:
    mov w8, #0
    return

// ============================================================================
// css_get_fontface_url(rdi=out_ptr, rsi=out_len) -> eax = length (0 if none)
// ============================================================================
css_get_fontface_url:
    adrp x16, g_fontface_url_len
    ldr w8, [x16, :lo12:g_fontface_url_len]
    cmp w8, #0
    b.le css_get_fontface_url.none
    cbz x0, css_get_fontface_url.ret_len
    cmp x1, #2
    b.lo css_get_fontface_url.none
    sub x1, x1, #1
    mov w3, w8
    cmp x3, x1
    b.ls css_get_fontface_url.cp
    mov w3, w1
css_get_fontface_url.cp:
    stp x0, x3, [x28, #-16]!
    adrp x1, g_fontface_url
    add x1, x1, :lo12:g_fontface_url
    mov w2, w3
    call mem_copy
    ldp x0, x3, [x28], #16
    strb wzr, [x0, x3]
    mov w8, w3
    return
css_get_fontface_url.ret_len:
    return
css_get_fontface_url.none:
    mov w8, #0
    return

// ============================================================================
// css_get_import_url(edi=idx, rsi=out_ptr, rdx=out_len) -> eax = 1 ok, 0 none
// ============================================================================
css_get_import_url:
    cmp w0, #0
    b.mi css_get_import_url.none
    adrp x16, g_import_count
    ldr w15, [x16, :lo12:g_import_count]
    cmp w0, w15
    b.hs css_get_import_url.none
    cbz x1, css_get_import_url.none
    cmp x2, #2
    b.lo css_get_import_url.none
    adrp x8, g_import_lens
    add x8, x8, :lo12:g_import_lens
    sxtw x3, w0
    ldr w4, [x8, x3, lsl #2]
    cmp w4, #0
    b.le css_get_import_url.none
    sub x2, x2, #1    // room for NUL
    cmp x4, x2
    b.ls css_get_import_url.cp_ok
    mov x4, x2
css_get_import_url.cp_ok:
    lsl x8, x3, #9    // imul rax, rcx, CSS_IMPORT_STRIDE
    adrp x5, g_import_urls
    add x5, x5, :lo12:g_import_urls
    add x5, x5, x8
    stp x4, x1, [x28, #-16]!
    mov x0, x1
    mov x1, x5
    mov x2, x4
    call mem_copy
    ldp x4, x1, [x28], #16
    strb wzr, [x1, x4]
    mov w8, #1
    return
css_get_import_url.none:
    mov w8, #0
    return

// ============================================================================
// Internal: css_add_import_url(rdi=ptr, rsi=len)
// Stores up to CSS_MAX_IMPORTS=16 unique @import URLs.
// ============================================================================
css_add_import_url:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, css_add_import_url.done
    cmp x22, #511    // cmp r13, CSS_IMPORT_STRIDE - 1
    b.ls css_add_import_url.len_ok
    mov w22, #511    // mov r13, CSS_IMPORT_STRIDE - 1
css_add_import_url.len_ok:
// Deduplicate
    mov w19, #0
css_add_import_url.dup_loop:
    adrp x16, g_import_count
    ldr w15, [x16, :lo12:g_import_count]
    cmp w19, w15
    b.hs css_add_import_url.insert
    adrp x8, g_import_lens
    add x8, x8, :lo12:g_import_lens
    ldr w14, [x8, x19, lsl #2]
    cmp w14, w22
    b.ne css_add_import_url.dup_next
    lsl x8, x19, #9    // imul rax, rbx, CSS_IMPORT_STRIDE
    adrp x2, g_import_urls
    add x2, x2, :lo12:g_import_urls
    add x2, x2, x8
    mov x0, x21
    mov x1, x22
    mov x3, x22
    call str_eq
    cbnz w8, css_add_import_url.done
css_add_import_url.dup_next:
    add w19, w19, #1
    b css_add_import_url.dup_loop
css_add_import_url.insert:
    adrp x16, g_import_count
    ldr w19, [x16, :lo12:g_import_count]
    cmp w19, #16    // cmp ebx, CSS_MAX_IMPORTS
    b.hs css_add_import_url.done
    lsl x8, x19, #9    // imul rax, rbx, CSS_IMPORT_STRIDE
    adrp x0, g_import_urls
    add x0, x0, :lo12:g_import_urls
    add x0, x0, x8
    str x0, [x28, #-8]!
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr x0, [x28], #8
    strb wzr, [x0, x22]
    adrp x8, g_import_lens
    add x8, x8, :lo12:g_import_lens
    str w22, [x8, x19, lsl #2]
    adrp x16, g_import_count
    ldr w14, [x16, :lo12:g_import_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_import_count]
css_add_import_url.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_hash_ci(rdi=ptr, rsi=len) -> eax = FNV-1a 32-bit hash (ASCII CI)
// ============================================================================
_css_hash_ci:
    movz w8, #0x9dc5
    movk w8, #0x811c, lsl #16
    mov w3, #0
_css_hash_ci.loop:
    cmp x3, x1
    b.hs _css_hash_ci.done
    ldrb w2, [x0, x3]
    and w14, w2, #0xff
    cmp w14, #65
    b.lo _css_hash_ci.mix
    and w14, w2, #0xff
    cmp w14, #90
    b.hi _css_hash_ci.mix
    add w14, w2, #32
    bfi x2, x14, #0, #8
_css_hash_ci.mix:
    eor w8, w8, w2
    movz w13, #0x193
    movk w13, #0x100, lsl #16
    mul w8, w8, w13
    add x3, x3, #1
    b _css_hash_ci.loop
_css_hash_ci.done:
    return

// ============================================================================
// Internal: _css_hash_exact(rdi=ptr, rsi=len) -> eax = FNV-1a 32-bit hash (exact)
// ============================================================================
_css_hash_exact:
    movz w8, #0x9dc5
    movk w8, #0x811c, lsl #16
    mov w3, #0
_css_hash_exact.loop:
    cmp x3, x1
    b.hs _css_hash_exact.done
    ldrb w2, [x0, x3]
    eor w8, w8, w2
    movz w13, #0x193
    movk w13, #0x100, lsl #16
    mul w8, w8, w13
    add x3, x3, #1
    b _css_hash_exact.loop
_css_hash_exact.done:
    return

// ============================================================================
// Internal: css_vars_reset()
// Resets scoped CSS custom properties table & 1024 hash buckets to -1.
// ============================================================================
css_vars_reset:
    adrp x16, g_css_var_count
    str wzr, [x16, :lo12:g_css_var_count]
    mov w14, #1
    adrp x16, g_css_var_inited
    str w14, [x16, :lo12:g_css_var_inited]
    adrp x0, g_css_var_buckets
    add x0, x0, :lo12:g_css_var_buckets
    mov w8, #-1
    mov w3, #1024    // mov ecx, CSS_VAR_BUCKETS
    bl __rep_stosd
    return

// ============================================================================
// Internal: css_vars_unwind(edi=target_count)
// Unwinds scoped custom properties added by a subtree back to target_count.
// ============================================================================
css_vars_unwind:
    adrp x16, g_css_vars_ptr
    ldr x4, [x16, :lo12:g_css_vars_ptr]
    cbz x4, css_vars_unwind.done
    adrp x16, g_css_var_count
    ldr w3, [x16, :lo12:g_css_var_count]
    adrp x5, g_css_var_buckets
    add x5, x5, :lo12:g_css_var_buckets
css_vars_unwind.loop:
    cmp w3, w0
    b.ls css_vars_unwind.store
    sub w3, w3, #1
    sxtw x8, w3
    lsl x8, x8, #8    // * CVAR_SIZE (256)
    add x16, x4, x8    // mov edx, [r8 + rax + CVAR_BUCKET]
    ldr w2, [x16, #12]
    and w2, w2, #0x3ff    // and edx, CSS_VAR_BUCKETS - 1
    add x16, x4, x8    // mov r10d, [r8 + rax + CVAR_PREV]
    ldr w9, [x16, #16]
    str w9, [x5, x2, lsl #2]
    b css_vars_unwind.loop
css_vars_unwind.store:
    adrp x16, g_css_var_count
    str w0, [x16, :lo12:g_css_var_count]
css_vars_unwind.done:
    return

// ============================================================================
// Internal: css_set_var(rdi=name, rsi=name_len, rdx=val, rcx=val_len)
// Stores or updates a CSS custom property (--foo: bar) in mmap-backed 4096-entry
// hash-indexed table with current node scope affinity.
// ============================================================================
css_set_var:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #16    // [rsp]=bucket, [rsp+8]=vars_base
    mov x21, x0    // name
    mov x22, x1    // name_len
    mov x23, x2    // val
    mov x24, x3    // val_len
    call _css_ensure_vars
    cbz x8, css_set_var.done
    str x8, [x28, #8]

    cmp x22, #59
    b.ls css_set_var.nl_ok
    mov w22, #59
css_set_var.nl_ok:
    cmp x24, #175
    b.ls css_set_var.vl_ok
    mov w24, #175
css_set_var.vl_ok:
    mov x0, x21
    mov x1, x22
    call _css_hash_ci
    and w8, w8, #0x3ff    // and eax, CSS_VAR_BUCKETS - 1
    str w8, [x28]

// Check if this exact (name, cur_node) already exists in bucket chain -> update in-place
    adrp x4, g_css_var_buckets
    add x4, x4, :lo12:g_css_var_buckets
    ldr w19, [x4, x8, lsl #2]
    adrp x16, g_css_cur_node
    ldr w5, [x16, :lo12:g_css_cur_node]
css_set_var.find_loop:
    cmp w19, #0
    b.mi css_set_var.add_new
    ldr x9, [x28, #8]
    sxtw x8, w19
    lsl x8, x8, #8
    add x9, x9, x8
    ldr w14, [x9, #8]    // cmp [r10 + CVAR_NODE_IDX], r9d
    cmp w14, w5
    b.ne css_set_var.f_next
    ldr w14, [x9]    // cmp [r10 + CVAR_NAME_LEN], r13d
    cmp w14, w22
    b.ne css_set_var.f_next
    stp x9, x5, [x28, #-16]!
    mov x0, x21
    mov x1, x22
    add x2, x9, #20    // lea rdx, [r10 + CVAR_NAME]
    mov x3, x22
    call str_eq_ci
    ldp x9, x5, [x28], #16
    cbnz w8, css_set_var.update_r10
css_set_var.f_next:
    ldr w19, [x9, #16]    // mov ebx, [r10 + CVAR_PREV]
    b css_set_var.find_loop

css_set_var.update_r10:
    str w24, [x9, #4]    // mov [r10 + CVAR_VAL_LEN], r15d
    add x0, x9, #80    // lea rdi, [r10 + CVAR_VAL]
    mov x1, x23
    mov x2, x24
    call mem_copy
    b css_set_var.done

css_set_var.add_new:
    adrp x16, g_css_var_count
    ldr w19, [x16, :lo12:g_css_var_count]
    cmp w19, #8192    // cmp ebx, CSS_MAX_VARS
    b.hs css_set_var.done
    ldr x9, [x28, #8]
    sxtw x8, w19
    lsl x8, x8, #8
    add x9, x9, x8
    ldr w8, [x28]    // bucket
    adrp x4, g_css_var_buckets
    add x4, x4, :lo12:g_css_var_buckets
    ldr w3, [x4, x8, lsl #2]    // old_head
    str w3, [x9, #16]    // mov [r10 + CVAR_PREV], ecx
    str w8, [x9, #12]    // mov [r10 + CVAR_BUCKET], eax
    adrp x16, g_css_cur_node
    ldr w3, [x16, :lo12:g_css_cur_node]
    str w3, [x9, #8]    // mov [r10 + CVAR_NODE_IDX], ecx
    str w22, [x9]    // mov [r10 + CVAR_NAME_LEN], r13d
    str w24, [x9, #4]    // mov [r10 + CVAR_VAL_LEN], r15d
    str w19, [x4, x8, lsl #2]
    adrp x16, g_css_var_count
    ldr w14, [x16, :lo12:g_css_var_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_css_var_count]
    str x9, [x28, #-8]!
    add x0, x9, #20    // lea rdi, [r10 + CVAR_NAME]
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr x9, [x28], #8
    add x0, x9, #80    // lea rdi, [r10 + CVAR_VAL]
    mov x1, x23
    mov x2, x24
    call mem_copy

css_set_var.done:
    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_lookup_var(rdi=name, rsi=name_len, rdx=out_val_ptr) -> eax = val_len (-1 miss)
// O(1) hash bucket lookup returning innermost active scoped definition.
// ============================================================================
css_lookup_var:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov x23, x2
    adrp x16, g_css_vars_ptr
    ldr x24, [x16, :lo12:g_css_vars_ptr]
    cbz x24, css_lookup_var.miss
    adrp x16, g_css_var_inited
    ldr w14, [x16, :lo12:g_css_var_inited]
    cbz w14, css_lookup_var.miss
    adrp x16, g_css_var_count
    ldr w14, [x16, :lo12:g_css_var_count]
    cbz w14, css_lookup_var.miss
    cmp x22, #59
    b.hi css_lookup_var.miss

    mov x0, x21
    mov x1, x22
    call _css_hash_ci
    and w8, w8, #0x3ff    // and eax, CSS_VAR_BUCKETS - 1
    adrp x4, g_css_var_buckets
    add x4, x4, :lo12:g_css_var_buckets
    ldr w19, [x4, x8, lsl #2]
css_lookup_var.loop:
    cmp w19, #0
    b.mi css_lookup_var.miss
    sxtw x8, w19
    lsl x8, x8, #8
    add x5, x24, x8
    ldr w14, [x5]    // cmp [r9 + CVAR_NAME_LEN], r13d
    cmp w14, w22
    b.ne css_lookup_var.next
    str x5, [x28, #-8]!
    mov x0, x21
    mov x1, x22
    add x2, x5, #20    // lea rdx, [r9 + CVAR_NAME]
    mov x3, x22
    call str_eq_ci
    ldr x5, [x28], #8
    cbnz w8, css_lookup_var.hit
css_lookup_var.next:
    ldr w19, [x5, #16]    // mov ebx, [r9 + CVAR_PREV]
    b css_lookup_var.loop
css_lookup_var.hit:
    add x8, x5, #80    // lea rax, [r9 + CVAR_VAL]
    str x8, [x23]
    ldr w8, [x5, #4]    // mov eax, [r9 + CVAR_VAL_LEN]
    b css_lookup_var.ret
css_lookup_var.miss:
    mov w8, #-1
css_lookup_var.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_expand_vars_depth(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap, r8d=depth) -> rax=out_len
// Expands nested var(--a, var(--b, fallback)) recursively up to depth 8!
// Respects balanced parentheses inside fallback expressions (e.g. var(--c, rgb(1 2 3))).
// ============================================================================
css_expand_vars:
    mov w4, #0
css_expand_vars_depth:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [rsp+0]=dst_cap, [rsp+8]=tmp_val_ptr, [rsp+16]=depth
    mov x21, x0    // src
    mov x22, x1    // src_len
    mov x23, x2    // dst
    str x3, [x28]    // dst_cap
    str w4, [x28, #16]    // depth
    mov w24, #0    // out_len = 0
    mov w19, #0    // i = 0

    cmp w4, #12
    b.hs css_expand_vars_depth.raw_copy    // depth cap reached -> copy raw safely

css_expand_vars_depth.loop:
    cmp x19, x22
    b.hs css_expand_vars_depth.done
// Check for "var(" (4 chars remaining)
    add x8, x19, #4
    cmp x8, x22
    b.hi css_expand_vars_depth.copy_byte
    add x0, x21, x19
    adrp x1, cv_var_lp
    add x1, x1, :lo12:cv_var_lp
    mov w2, #4
    call str_casecmp
    cbnz x8, css_expand_vars_depth.copy_byte

// Find matching ')' tracking balanced parens!
    add x4, x19, #4    // inner_start
    mov x5, x4
    mov w3, #1    // paren_depth = 1
    mov x9, #-1    // top-level comma pos (-1 = none)
css_expand_vars_depth.find_rp:
    cmp x5, x22
    b.hs css_expand_vars_depth.copy_byte    // unbalanced -> copy literal 'v'
    ldrb w8, [x21, x5]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_expand_vars_depth.chk_rp
    add w3, w3, #1
    b css_expand_vars_depth.frp_inc
css_expand_vars_depth.chk_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_expand_vars_depth.chk_cm
    subs w3, w3, #1
    b.eq css_expand_vars_depth.got_rp
    b css_expand_vars_depth.frp_inc
css_expand_vars_depth.chk_cm:
    and w14, w8, #0xff
    cmp w14, #44
    b.ne css_expand_vars_depth.frp_inc
    cmp w3, #1
    b.ne css_expand_vars_depth.frp_inc
    cmn x9, #1
    b.ne css_expand_vars_depth.frp_inc
    mov x9, x5    // record FIRST top-level comma
css_expand_vars_depth.frp_inc:
    add x5, x5, #1
    b css_expand_vars_depth.find_rp

css_expand_vars_depth.got_rp:
// var name is [r8 .. (r10 if >=0 else r9))
    mov x2, x5
    cmn x9, #1
    b.eq css_expand_vars_depth.no_fb_len
    mov x2, x9
css_expand_vars_depth.no_fb_len:
    stp x9, x5, [x28, #-16]!
    add x0, x21, x4
    mov x1, x2
    sub x1, x1, x4
    call trim_ws
    mov x0, x8
    mov x1, x2
    add x2, x28, #24
    call css_lookup_var
    ldp x9, x5, [x28], #16
    cmp w8, #0
    b.pl css_expand_vars_depth.emit_recursive    // hit! [rsp+8]=val_ptr, eax=val_len

// Miss -> use fallback if r10 != -1
    cmn x9, #1
    b.eq css_expand_vars_depth.skip_var
    add x0, x21, x9
    add x0, x0, #1
    mov x1, x5
    sub x1, x1, x9
    sub x1, x1, #1
    str x5, [x28, #-8]!
    call trim_ws
    ldr x5, [x28], #8
    str x8, [x28, #8]
    mov w8, w2

css_expand_vars_depth.emit_recursive:
// Recursively expand [rsp+8] (len eax) directly into dst + r15!
    ldr x3, [x28]
    sub x3, x3, x24
    cbz x3, css_expand_vars_depth.skip_var
    str x5, [x28, #-8]!
    ldr x0, [x28, #16]
    mov x1, x8
    add x2, x23, x24
// rcx = remaining cap
    ldr w4, [x28, #24]
    add w4, w4, #1
    call css_expand_vars_depth
    ldr x5, [x28], #8
    add x24, x24, x8
css_expand_vars_depth.skip_var:
    add x19, x5, #1
    b css_expand_vars_depth.loop

css_expand_vars_depth.copy_byte:
    ldr x15, [x28]
    cmp x24, x15
    b.hs css_expand_vars_depth.cb_inc
    ldrb w14, [x21, x19]
    bfi x8, x14, #0, #8
    strb w8, [x23, x24]
    add x24, x24, #1
css_expand_vars_depth.cb_inc:
    add x19, x19, #1
    b css_expand_vars_depth.loop

css_expand_vars_depth.raw_copy:
    mov x8, x22
    ldr x15, [x28]
    cmp x8, x15
    b.ls css_expand_vars_depth.rc_ok
    ldr x8, [x28]
css_expand_vars_depth.rc_ok:
    mov x24, x8
    cbz x8, css_expand_vars_depth.done
    mov x0, x23
    mov x1, x21
    mov x2, x8
    call mem_copy

css_expand_vars_depth.done:
    mov x8, x24
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: trim_ws(rdi=ptr, rsi=len) -> rax=new_ptr, rdx=new_len
// ============================================================================
trim_ws:
trim_ws.l:
    cbz x1, trim_ws.done
    ldrb w14, [x0]
    cmp w14, #32
    b.hi trim_ws.r
    add x0, x0, #1
    sub x1, x1, #1
    b trim_ws.l
trim_ws.r:
    cbz x1, trim_ws.done
    add x16, x0, x1
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi trim_ws.done
    sub x1, x1, #1
    b trim_ws.r
trim_ws.done:
    mov x8, x0
    mov x2, x1
    return

// ============================================================================
// Internal: strip_important_strict(rdi=ptr, rsi=len) -> rax=ptr, rdx=new_len, ecx=status
// status: 0=normal, 1=!important, -1=INVALID (e.g. "! error" -> reject decl!)
// ============================================================================
strip_important_strict:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    call trim_ws
    mov x21, x8
    mov x22, x2
    mov w19, #0
    mov w4, #0    // quote char
    mov w5, #0    // paren depth
strip_important_strict.scan:
    cmp x19, x22
    b.hs strip_important_strict.no_bang
    ldrb w8, [x21, x19]
    cbnz w4, strip_important_strict.in_q
    and w14, w8, #0xff
    cmp w14, #34
    b.eq strip_important_strict.set_q
    and w14, w8, #0xff
    cmp w14, #39
    b.eq strip_important_strict.set_q
    and w14, w8, #0xff
    cmp w14, #40
    b.eq strip_important_strict.inc_p
    and w14, w8, #0xff
    cmp w14, #41
    b.eq strip_important_strict.dec_p
    cbnz w5, strip_important_strict.next
    and w14, w8, #0xff
    cmp w14, #33
    b.eq strip_important_strict.got_bang
    b strip_important_strict.next
strip_important_strict.set_q:
    mov w4, w8
    b strip_important_strict.next
strip_important_strict.in_q:
    cmp w8, w4
    b.ne strip_important_strict.next
    mov w4, #0
    b strip_important_strict.next
strip_important_strict.inc_p:
    add w5, w5, #1
    b strip_important_strict.next
strip_important_strict.dec_p:
    cbz w5, strip_important_strict.next
    sub w5, w5, #1
strip_important_strict.next:
    add x19, x19, #1
    b strip_important_strict.scan

strip_important_strict.got_bang:
    add x0, x21, x19
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x19
    sub x1, x1, #1
    call trim_ws
    mov x0, x8
    mov x1, x2
    adrp x2, cv_imp_word
    add x2, x2, :lo12:cv_imp_word
    mov w3, #9
    call str_eq_ci
    cbz w8, strip_important_strict.invalid
    mov x0, x21
    mov x1, x19
    call trim_ws
    mov w3, #1
    b strip_important_strict.ret

strip_important_strict.no_bang:
    mov x8, x21
    mov x2, x22
    mov w3, #0
    b strip_important_strict.ret

strip_important_strict.invalid:
    mov x8, x21
    mov w2, #0
    mov w3, #-1
strip_important_strict.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

strip_important:
    call strip_important_strict
    return

// ============================================================================
// Internal: hex_nibble(al=ch) -> eax = 0..15 or -1
// ============================================================================
hex_nibble:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo hex_nibble.bad
    and w14, w8, #0xff
    cmp w14, #57
    b.ls hex_nibble.dig
    and w14, w8, #0xff
    cmp w14, #97
    b.lo hex_nibble.up
    and w14, w8, #0xff
    cmp w14, #102
    b.hi hex_nibble.bad
    and w8, w8, #0xff
    sub w8, w8, #87
    return
hex_nibble.up:
    and w14, w8, #0xff
    cmp w14, #65
    b.lo hex_nibble.bad
    and w14, w8, #0xff
    cmp w14, #70
    b.hi hex_nibble.bad
    and w8, w8, #0xff
    sub w8, w8, #55
    return
hex_nibble.dig:
    and w8, w8, #0xff
    sub w8, w8, #48
    return
hex_nibble.bad:
    mov w8, #-1
    return

// ============================================================================
// Internal: _css_parse_f64(rdi=ptr, rsi=len) -> xmm0=val, rax=consumed (0 if fail)
// Parses optional +/-, digits, optional .digits, optional e/E exponent.
// ============================================================================
_css_parse_f64:
    mov w3, #0    // pos = 0
    mov w4, #0    // neg = 0
    mov w5, #0    // has_digit = 0
    movi v0.2d, #0    // val = 0.0
    cbz x1, _css_parse_f64.fail

    ldrb w8, [x0]
    and w14, w8, #0xff
    cmp w14, #45
    b.ne _css_parse_f64.chk_p
    mov w4, #1
    add x3, x3, #1
    b _css_parse_f64.int_loop
_css_parse_f64.chk_p:
    and w14, w8, #0xff
    cmp w14, #43
    b.ne _css_parse_f64.int_loop
    add x3, x3, #1

_css_parse_f64.int_loop:
    cmp x3, x1
    b.hs _css_parse_f64.chk_dot
    ldrb w8, [x0, x3]
    sub w8, w8, #48
    cmp w8, #9
    b.hi _css_parse_f64.chk_dot
    mov w5, #1
    adrp x16, f64_ten
    ldr d16, [x16, :lo12:f64_ten]
    fmul d0, d0, d16
    scvtf d1, w8
    fadd d0, d0, d1
    add x3, x3, #1
    b _css_parse_f64.int_loop

_css_parse_f64.chk_dot:
    cmp x3, x1
    b.hs _css_parse_f64.chk_exp
    ldrb w14, [x0, x3]
    cmp w14, #46
    b.ne _css_parse_f64.chk_exp
    add x3, x3, #1
    adrp x16, f64_one    // scale = 1.0
    ldr d2, [x16, :lo12:f64_one]
_css_parse_f64.frac_loop:
    cmp x3, x1
    b.hs _css_parse_f64.chk_exp
    ldrb w8, [x0, x3]
    sub w8, w8, #48
    cmp w8, #9
    b.hi _css_parse_f64.chk_exp
    mov w5, #1
    adrp x16, f64_ten
    ldr d16, [x16, :lo12:f64_ten]
    fdiv d2, d2, d16
    scvtf d1, w8
    fmul d1, d1, d2
    fadd d0, d0, d1
    add x3, x3, #1
    b _css_parse_f64.frac_loop

_css_parse_f64.chk_exp:
    cbz w5, _css_parse_f64.fail
    cmp x3, x1
    b.hs _css_parse_f64.apply_sign
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #101
    b.eq _css_parse_f64.do_exp
    and w14, w8, #0xff
    cmp w14, #69
    b.ne _css_parse_f64.apply_sign
_css_parse_f64.do_exp:
    add x9, x3, #1
    cmp x9, x1
    b.hs _css_parse_f64.apply_sign
    mov w10, #0    // exp_neg
    ldrb w8, [x0, x9]
    and w14, w8, #0xff
    cmp w14, #45
    b.ne _css_parse_f64.exp_p
    mov w10, #1
    add x9, x9, #1
    b _css_parse_f64.exp_dig
_css_parse_f64.exp_p:
    and w14, w8, #0xff
    cmp w14, #43
    b.ne _css_parse_f64.exp_dig
    add x9, x9, #1
_css_parse_f64.exp_dig:
    mov w2, #0    // exp_val
    mov w8, #0    // exp_has
_css_parse_f64.exp_loop:
    cmp x9, x1
    b.hs _css_parse_f64.exp_end
    ldrb w5, [x0, x9]
    sub w5, w5, #48
    cmp w5, #9
    b.hi _css_parse_f64.exp_end
    mov w8, #1
    cmp w2, #300
    b.hs _css_parse_f64.exp_inc
    mov w13, #10
    mul w2, w2, w13
    add w2, w2, w5
_css_parse_f64.exp_inc:
    add x9, x9, #1
    b _css_parse_f64.exp_loop
_css_parse_f64.exp_end:
    cbz w8, _css_parse_f64.apply_sign
    mov x3, x9
    cmp w2, #300
    b.ls _css_parse_f64.exp_apply
    mov w2, #300
_css_parse_f64.exp_apply:
    cbz w2, _css_parse_f64.apply_sign
    cbnz w10, _css_parse_f64.exp_div
    adrp x16, f64_ten
    ldr d16, [x16, :lo12:f64_ten]
    fmul d0, d0, d16
    sub w2, w2, #1
    b _css_parse_f64.exp_apply
_css_parse_f64.exp_div:
    adrp x16, f64_ten
    ldr d16, [x16, :lo12:f64_ten]
    fdiv d0, d0, d16
    sub w2, w2, #1
    b _css_parse_f64.exp_apply

_css_parse_f64.apply_sign:
    cbz w4, _css_parse_f64.ok
    movi v1.2d, #0
    fsub d1, d1, d0
    mov v0.d[0], v1.d[0]
_css_parse_f64.ok:
    mov x8, x3
    return
_css_parse_f64.fail:
    mov w8, #0
    movi v0.2d, #0
    return

// ============================================================================
// Internal: _css_pow_f64(xmm0=x (>0), xmm1=y) -> xmm0 = x^y
// Uses exact x87 fyl2x + frndint + f2xm1 + fscale.
// ============================================================================
// x^y for x > 0, else 0 (the x86 version uses x87 fyl2x / f2xm1)
_css_pow_f64:
    fcmp d0, #0.0
    b.le 1f
    fmov d16, d0
    fmov d17, d1
    bl __pow
    fmov d0, d16
    return
1:  movi v0.2d, #0
    return

// ============================================================================
// Internal: _css_sincos_deg(xmm0=deg) -> xmm0=sin(deg), xmm1=cos(deg)
// ============================================================================
_css_sincos_deg:
    adrp x16, f64_deg_to_rad
    ldr d16, [x16, :lo12:f64_deg_to_rad]
    fmul d0, d0, d16
    sub x28, x28, #24
    str d0, [x28]
    ldr d20, [x28]
    fmov d16, d20    // st0 = cos, st1 = sin
    bl __sincos
    fmov d20, d16
    fmov d21, d17
    str d21, [x28, #8]    // cos
    str d20, [x28, #16]    // sin
    ldr d0, [x28, #16]    // sin
    ldr d1, [x28, #8]    // cos
    add x28, x28, #24
    return

// ============================================================================
// Internal: _css_lin_to_srgb_byte(xmm0=lin) -> eax = 0..255
// ============================================================================
_css_lin_to_srgb_byte:
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d0, d16
    b.le _css_lin_to_srgb_byte.z
    adrp x16, f64_one
    ldr d16, [x16, :lo12:f64_one]
    fcmp d0, d16
    b.ge _css_lin_to_srgb_byte.ff
    adrp x16, f64_srgb_thresh
    ldr d16, [x16, :lo12:f64_srgb_thresh]
    fcmp d0, d16
    b.gt _css_lin_to_srgb_byte.gamma
    adrp x16, f64_srgb_12_92
    ldr d16, [x16, :lo12:f64_srgb_12_92]
    fmul d0, d0, d16
    b _css_lin_to_srgb_byte.scale
_css_lin_to_srgb_byte.gamma:
    adrp x16, f64_srgb_inv_gam
    ldr d1, [x16, :lo12:f64_srgb_inv_gam]
    call _css_pow_f64
    adrp x16, f64_srgb_1_055
    ldr d16, [x16, :lo12:f64_srgb_1_055]
    fmul d0, d0, d16
    adrp x16, f64_srgb_0_055
    ldr d16, [x16, :lo12:f64_srgb_0_055]
    fsub d0, d0, d16
_css_lin_to_srgb_byte.scale:
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d0, d0, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt1
    mov w8, #0x80000000
.Lt1:
    cmp w8, #0
    b.mi _css_lin_to_srgb_byte.z
    cmp w8, #255
    b.ls _css_lin_to_srgb_byte.ret
_css_lin_to_srgb_byte.ff:
    mov w8, #255
    return
_css_lin_to_srgb_byte.z:
    mov w8, #0
_css_lin_to_srgb_byte.ret:
    return

// ============================================================================
// Internal: _css_srgb_byte_to_lin(edi=byte 0..255) -> xmm0 = linear [0..1]
// ============================================================================
_css_srgb_byte_to_lin:
    scvtf d0, w0
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fdiv d0, d0, d16
    adrp x16, f64_srgb_lin_th
    ldr d16, [x16, :lo12:f64_srgb_lin_th]
    fcmp d0, d16
    b.gt _css_srgb_byte_to_lin.gam
    adrp x16, f64_srgb_12_92
    ldr d16, [x16, :lo12:f64_srgb_12_92]
    fdiv d0, d0, d16
    return
_css_srgb_byte_to_lin.gam:
    adrp x16, f64_srgb_0_055
    ldr d16, [x16, :lo12:f64_srgb_0_055]
    fadd d0, d0, d16
    adrp x16, f64_srgb_1_055
    ldr d16, [x16, :lo12:f64_srgb_1_055]
    fdiv d0, d0, d16
    adrp x16, f64_srgb_gam
    ldr d1, [x16, :lo12:f64_srgb_gam]
    b _css_pow_f64

// ============================================================================
// Internal: _css_oklab_to_argb(xmm0=L, xmm1=a, xmm2=b, xmm3=alpha[0..1]) -> eax=ARGB
// ============================================================================
_css_oklab_to_argb:
    sub x28, x28, #56
// Save alpha byte first
    mov v4.d[0], v3.d[0]
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d4, d16
    b.gt _css_oklab_to_argb.a_lo_ok
    movi v4.2d, #0
_css_oklab_to_argb.a_lo_ok:
    adrp x16, f64_one
    ldr d16, [x16, :lo12:f64_one]
    fcmp d4, d16
    b.lt _css_oklab_to_argb.a_hi_ok
    adrp x16, f64_one
    ldr d4, [x16, :lo12:f64_one]
_css_oklab_to_argb.a_hi_ok:
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d4, d4, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d4, d4, d16
    fmov x12, d4
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d4
    tbnz w12, #31, .Lt2
    mov w8, #0x80000000
.Lt2:
    str w8, [x28, #48]    // alpha byte

// l_ = L + 0.3963377774*a + 0.2158037573*b
    mov v4.d[0], v1.d[0]
    adrp x16, f64_ok_la
    ldr d16, [x16, :lo12:f64_ok_la]
    fmul d4, d4, d16
    fadd d4, d4, d0
    mov v5.d[0], v2.d[0]
    adrp x16, f64_ok_lb
    ldr d16, [x16, :lo12:f64_ok_lb]
    fmul d5, d5, d16
    fadd d4, d4, d5
// m_ = L - 0.1055613458*a - 0.0638541728*b
    mov v5.d[0], v1.d[0]
    adrp x16, f64_ok_ma
    ldr d16, [x16, :lo12:f64_ok_ma]
    fmul d5, d5, d16
    fadd d5, d5, d0
    mov v6.d[0], v2.d[0]
    adrp x16, f64_ok_mb
    ldr d16, [x16, :lo12:f64_ok_mb]
    fmul d6, d6, d16
    fadd d5, d5, d6
// s_ = L - 0.0894841775*a - 1.2914855480*b
    mov v6.d[0], v1.d[0]
    adrp x16, f64_ok_sa
    ldr d16, [x16, :lo12:f64_ok_sa]
    fmul d6, d6, d16
    fadd d6, d6, d0
    mov v7.d[0], v2.d[0]
    adrp x16, f64_ok_sb
    ldr d16, [x16, :lo12:f64_ok_sb]
    fmul d7, d7, d16
    fadd d6, d6, d7

// Cube l, m, s
    mov v0.d[0], v4.d[0]
    fmul d4, d4, d4
    fmul d4, d4, d0    // l = l_^3
    mov v0.d[0], v5.d[0]
    fmul d5, d5, d5
    fmul d5, d5, d0    // m = m_^3
    mov v0.d[0], v6.d[0]
    fmul d6, d6, d6
    fmul d6, d6, d0    // s = s_^3

// Linear sRGB
// r_lin
    mov v0.d[0], v4.d[0]
    adrp x16, f64_lms_rl
    ldr d16, [x16, :lo12:f64_lms_rl]
    fmul d0, d0, d16
    mov v1.d[0], v5.d[0]
    adrp x16, f64_lms_rm
    ldr d16, [x16, :lo12:f64_lms_rm]
    fmul d1, d1, d16
    fadd d0, d0, d1
    mov v1.d[0], v6.d[0]
    adrp x16, f64_lms_rs
    ldr d16, [x16, :lo12:f64_lms_rs]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x28]
// g_lin
    mov v0.d[0], v4.d[0]
    adrp x16, f64_lms_gl
    ldr d16, [x16, :lo12:f64_lms_gl]
    fmul d0, d0, d16
    mov v1.d[0], v5.d[0]
    adrp x16, f64_lms_gm
    ldr d16, [x16, :lo12:f64_lms_gm]
    fmul d1, d1, d16
    fadd d0, d0, d1
    mov v1.d[0], v6.d[0]
    adrp x16, f64_lms_gs
    ldr d16, [x16, :lo12:f64_lms_gs]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x28, #8]
// b_lin
    mov v0.d[0], v4.d[0]
    adrp x16, f64_lms_bl
    ldr d16, [x16, :lo12:f64_lms_bl]
    fmul d0, d0, d16
    mov v1.d[0], v5.d[0]
    adrp x16, f64_lms_bm
    ldr d16, [x16, :lo12:f64_lms_bm]
    fmul d1, d1, d16
    fadd d0, d0, d1
    mov v1.d[0], v6.d[0]
    adrp x16, f64_lms_bs
    ldr d16, [x16, :lo12:f64_lms_bs]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x28, #16]

// Convert each channel to sRGB byte
    ldr d0, [x28]
    call _css_lin_to_srgb_byte
    str w8, [x28, #24]    // R
    ldr d0, [x28, #8]
    call _css_lin_to_srgb_byte
    str w8, [x28, #28]    // G
    ldr d0, [x28, #16]
    call _css_lin_to_srgb_byte
    str w8, [x28, #32]    // B

    ldr w8, [x28, #48]    // A
    lsl w8, w8, #24
    ldr w3, [x28, #24]    // R
    lsl w3, w3, #16
    orr w8, w8, w3
    ldr w3, [x28, #28]    // G
    lsl w3, w3, #8
    orr w8, w8, w3
    ldr w15, [x28, #32]    // B
    orr w8, w8, w15
    add x28, x28, #56
    return

// ============================================================================
// Internal: _css_argb_to_oklab(edi=argb, rsi=out_3_f64)
// Converts sRGB ARGB into Oklab [L, a, b] at rsi[0..23].
// ============================================================================
_css_argb_to_oklab:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #56
    mov w19, w0
    mov x21, x1

    mov w0, w19
    lsr w0, w0, #16
    and w0, w0, #0xff
    call _css_srgb_byte_to_lin
    str d0, [x28]    // r
    mov w0, w19
    lsr w0, w0, #8
    and w0, w0, #0xff
    call _css_srgb_byte_to_lin
    str d0, [x28, #8]    // g
    mov w0, w19
    and w0, w0, #0xff
    call _css_srgb_byte_to_lin
    str d0, [x28, #16]    // b

// l, m, s = M * [r, g, b]
    ldr d0, [x28]
    adrp x16, f64_rgb_lr
    ldr d16, [x16, :lo12:f64_rgb_lr]
    fmul d0, d0, d16
    ldr d1, [x28, #8]
    adrp x16, f64_rgb_lg
    ldr d16, [x16, :lo12:f64_rgb_lg]
    fmul d1, d1, d16
    fadd d0, d0, d1
    ldr d1, [x28, #16]
    adrp x16, f64_rgb_lb
    ldr d16, [x16, :lo12:f64_rgb_lb]
    fmul d1, d1, d16
    fadd d0, d0, d1
    adrp x16, f64_cbrt_exp
    ldr d1, [x16, :lo12:f64_cbrt_exp]
    call _css_pow_f64
    str d0, [x28, #24]    // l_

    ldr d0, [x28]
    adrp x16, f64_rgb_mr
    ldr d16, [x16, :lo12:f64_rgb_mr]
    fmul d0, d0, d16
    ldr d1, [x28, #8]
    adrp x16, f64_rgb_mg
    ldr d16, [x16, :lo12:f64_rgb_mg]
    fmul d1, d1, d16
    fadd d0, d0, d1
    ldr d1, [x28, #16]
    adrp x16, f64_rgb_mb
    ldr d16, [x16, :lo12:f64_rgb_mb]
    fmul d1, d1, d16
    fadd d0, d0, d1
    adrp x16, f64_cbrt_exp
    ldr d1, [x16, :lo12:f64_cbrt_exp]
    call _css_pow_f64
    str d0, [x28, #32]    // m_

    ldr d0, [x28]
    adrp x16, f64_rgb_sr
    ldr d16, [x16, :lo12:f64_rgb_sr]
    fmul d0, d0, d16
    ldr d1, [x28, #8]
    adrp x16, f64_rgb_sg
    ldr d16, [x16, :lo12:f64_rgb_sg]
    fmul d1, d1, d16
    fadd d0, d0, d1
    ldr d1, [x28, #16]
    adrp x16, f64_rgb_sb
    ldr d16, [x16, :lo12:f64_rgb_sb]
    fmul d1, d1, d16
    fadd d0, d0, d1
    adrp x16, f64_cbrt_exp
    ldr d1, [x16, :lo12:f64_cbrt_exp]
    call _css_pow_f64
    str d0, [x28, #40]    // s_

// L, a, b
    ldr d4, [x28, #24]
    ldr d5, [x28, #32]
    ldr d6, [x28, #40]
    mov v0.d[0], v4.d[0]
    adrp x16, f64_lms_Ll
    ldr d16, [x16, :lo12:f64_lms_Ll]
    fmul d0, d0, d16
    mov v1.d[0], v5.d[0]
    adrp x16, f64_lms_Lm
    ldr d16, [x16, :lo12:f64_lms_Lm]
    fmul d1, d1, d16
    fadd d0, d0, d1
    mov v1.d[0], v6.d[0]
    adrp x16, f64_lms_Ls
    ldr d16, [x16, :lo12:f64_lms_Ls]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x21]

    mov v0.d[0], v4.d[0]
    adrp x16, f64_lms_al
    ldr d16, [x16, :lo12:f64_lms_al]
    fmul d0, d0, d16
    mov v1.d[0], v5.d[0]
    adrp x16, f64_lms_am
    ldr d16, [x16, :lo12:f64_lms_am]
    fmul d1, d1, d16
    fadd d0, d0, d1
    mov v1.d[0], v6.d[0]
    adrp x16, f64_lms_as
    ldr d16, [x16, :lo12:f64_lms_as]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x21, #8]

    mov v0.d[0], v4.d[0]
    adrp x16, f64_lms_bl2
    ldr d16, [x16, :lo12:f64_lms_bl2]
    fmul d0, d0, d16
    mov v1.d[0], v5.d[0]
    adrp x16, f64_lms_bm2
    ldr d16, [x16, :lo12:f64_lms_bm2]
    fmul d1, d1, d16
    fadd d0, d0, d1
    mov v1.d[0], v6.d[0]
    adrp x16, f64_lms_bs2
    ldr d16, [x16, :lo12:f64_lms_bs2]
    fmul d1, d1, d16
    fadd d0, d0, d1
    str d0, [x21, #16]

    add x28, x28, #56
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: _css_parse_angle_deg(rdi=ptr, rsi=len) -> xmm0=degrees, rax=consumed (0 fail)
// Parses float + optional deg/rad/grad/turn suffix, returning degrees.
// ============================================================================
_css_parse_angle_deg:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #24
    mov x19, x0
    mov x21, x1
    call _css_parse_f64
    cbz x8, _css_parse_angle_deg.fail
    str d0, [x28]
    str x8, [x28, #8]
    add x4, x19, x8
    mov x5, x21
    sub x5, x5, x8
// Check 4-char units: turn, grad
    cmp x5, #4
    b.lo _css_parse_angle_deg.chk3
    mov x0, x4
    adrp x1, cv_turn
    add x1, x1, :lo12:cv_turn
    mov w2, #4
    call str_casecmp
    cbz x8, _css_parse_angle_deg.is_turn
    mov x0, x4
    adrp x1, cv_grad
    add x1, x1, :lo12:cv_grad
    mov w2, #4
    call str_casecmp
    cbz x8, _css_parse_angle_deg.is_grad
_css_parse_angle_deg.chk3:
    cmp x5, #3
    b.lo _css_parse_angle_deg.bare
    mov x0, x4
    adrp x1, cv_deg
    add x1, x1, :lo12:cv_deg
    mov w2, #3
    call str_casecmp
    cbz x8, _css_parse_angle_deg.is_deg
    mov x0, x4
    adrp x1, cv_rad
    add x1, x1, :lo12:cv_rad
    mov w2, #3
    call str_casecmp
    cbz x8, _css_parse_angle_deg.is_rad
_css_parse_angle_deg.bare:
    ldr d0, [x28]
    ldr x8, [x28, #8]
    b _css_parse_angle_deg.done
_css_parse_angle_deg.is_deg:
    ldr d0, [x28]
    ldr x8, [x28, #8]
    add x8, x8, #3
    b _css_parse_angle_deg.done
_css_parse_angle_deg.is_rad:
    ldr d0, [x28]
    adrp x16, f64_rad_to_deg
    ldr d16, [x16, :lo12:f64_rad_to_deg]
    fmul d0, d0, d16
    ldr x8, [x28, #8]
    add x8, x8, #3
    b _css_parse_angle_deg.done
_css_parse_angle_deg.is_grad:
    ldr d0, [x28]
    adrp x16, f64_grad_to_deg
    ldr d16, [x16, :lo12:f64_grad_to_deg]
    fmul d0, d0, d16
    ldr x8, [x28, #8]
    add x8, x8, #4
    b _css_parse_angle_deg.done
_css_parse_angle_deg.is_turn:
    ldr d0, [x28]
    adrp x16, f64_360
    ldr d16, [x16, :lo12:f64_360]
    fmul d0, d0, d16
    ldr x8, [x28, #8]
    add x8, x8, #4
    b _css_parse_angle_deg.done
_css_parse_angle_deg.fail:
    mov w8, #0
    movi v0.2d, #0
_css_parse_angle_deg.done:
    add x28, x28, #24
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: _css_parse_alpha_tail(rdi=ptr, rsi=len) -> xmm0=alpha[0..1], eax=1 ok/0 fail
// Parses optional ", a" or "/ a" (float or %) up to ')' or end.
// If only whitespace + ')' remains, returns 1.0 and ok=1.
// ============================================================================
_css_parse_alpha_tail:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov w3, #0
_css_parse_alpha_tail.ws1:
    cmp x3, x21
    b.hs _css_parse_alpha_tail.default_one
    ldrb w8, [x19, x3]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _css_parse_alpha_tail.ws1_inc
    and w14, w8, #0xff
    cmp w14, #41
    b.eq _css_parse_alpha_tail.default_one
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _css_parse_alpha_tail.got_sep
    and w14, w8, #0xff
    cmp w14, #44
    b.eq _css_parse_alpha_tail.got_sep
    b _css_parse_alpha_tail.fail
_css_parse_alpha_tail.ws1_inc:
    add x3, x3, #1
    b _css_parse_alpha_tail.ws1
_css_parse_alpha_tail.got_sep:
    add x3, x3, #1
_css_parse_alpha_tail.ws2:
    cmp x3, x21
    b.hs _css_parse_alpha_tail.default_one
    ldrb w8, [x19, x3]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _css_parse_alpha_tail.ws2_inc
    and w14, w8, #0xff
    cmp w14, #41
    b.eq _css_parse_alpha_tail.default_one    // e.g. rgb(64 71 86 / ) after missing var -> default 1.0
    b _css_parse_alpha_tail.parse_num
_css_parse_alpha_tail.ws2_inc:
    add x3, x3, #1
    b _css_parse_alpha_tail.ws2
_css_parse_alpha_tail.parse_num:
    add x0, x19, x3
    mov x1, x21
    sub x1, x1, x3
    str x3, [x28, #-8]!
    call _css_parse_f64
    ldr x3, [x28], #8
    cbz x8, _css_parse_alpha_tail.fail
    add x3, x3, x8
    cmp x3, x21
    b.hs _css_parse_alpha_tail.clamp
    ldrb w14, [x19, x3]
    cmp w14, #37
    b.ne _css_parse_alpha_tail.clamp
    adrp x16, f64_hundred
    ldr d16, [x16, :lo12:f64_hundred]
    fdiv d0, d0, d16
    add x3, x3, #1
_css_parse_alpha_tail.clamp:
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d0, d16
    b.gt _css_parse_alpha_tail.c_hi
    movi v0.2d, #0
_css_parse_alpha_tail.c_hi:
    adrp x16, f64_one
    ldr d16, [x16, :lo12:f64_one]
    fcmp d0, d16
    b.lt _css_parse_alpha_tail.tail_chk
    adrp x16, f64_one
    ldr d0, [x16, :lo12:f64_one]
_css_parse_alpha_tail.tail_chk:
    cmp x3, x21
    b.hs _css_parse_alpha_tail.ok
    ldrb w8, [x19, x3]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _css_parse_alpha_tail.tc_inc
    and w14, w8, #0xff
    cmp w14, #41
    b.eq _css_parse_alpha_tail.ok
    b _css_parse_alpha_tail.fail
_css_parse_alpha_tail.tc_inc:
    add x3, x3, #1
    b _css_parse_alpha_tail.tail_chk
_css_parse_alpha_tail.default_one:
    adrp x16, f64_one
    ldr d0, [x16, :lo12:f64_one]
_css_parse_alpha_tail.ok:
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
_css_parse_alpha_tail.fail:
    mov w8, #0
    movi v0.2d, #0
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// css_parse_color(rdi=str_ptr, rsi=str_len, rdx=out_argb_ptr) -> rax = 1 ok, 0 fail
// Supports #rgb, #rgba, #rrggbb, #rrggbbaa, rgb/rgba (comma & space + / alpha),
// hsl/hsla (comma & space + / alpha), oklch, oklab, color-mix, currentColor,
// transparent, 91 named colors, and inline var(--...) expansion!
// ============================================================================
css_parse_color:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #344    // [rsp+0..63]=scratch f64/dwords, [rsp+64..319]=var_buf[256]
    mov x19, x2    // out_argb_ptr

    call strip_important_strict
    cmn w3, #1
    b.eq css_parse_color.fail
    mov x21, x8    // str_ptr
    mov x22, x2    // str_len
    cbz x22, css_parse_color.fail

// Expand var(...) if present inside direct css_parse_color call
    cmp x22, #5
    b.lo css_parse_color.no_var_exp
    mov x0, x21
    mov x1, x22
    adrp x2, cv_var_lp
    add x2, x2, :lo12:cv_var_lp
    mov w3, #4
    call str_find_substr_ci
    cmp x8, #0
    b.mi css_parse_color.no_var_exp
    mov x0, x21
    mov x1, x22
    add x2, x28, #64
    mov w3, #255
    call css_expand_vars
    add x0, x28, #64
    mov x1, x8
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, css_parse_color.fail
css_parse_color.no_var_exp:

    ldrb w14, [x21]
    cmp w14, #35
    b.eq css_parse_color.hex

// Check currentColor
    cmp x22, #12
    b.ne css_parse_color.chk_fns
    mov x0, x21
    mov x1, x22
    adrp x2, cv_currentcolor
    add x2, x2, :lo12:cv_currentcolor
    mov w3, #12
    call str_eq_ci
    cbz w8, css_parse_color.chk_fns
    adrp x16, g_css_cur_node_ptr
    ldr x3, [x16, :lo12:g_css_cur_node_ptr]
    cbz x3, css_parse_color.cc_def
    ldrb w14, [x3, #61]    // or byte [rcx + NODE_STYLE_FLAGS], SFLAG_CURRENT_COLOR
    orr w14, w14, #0x80
    strb w14, [x3, #61]
    ldr w8, [x3, #48]    // mov eax, [rcx + NODE_STYLE_FG]
    b css_parse_color.ok
css_parse_color.cc_def:
    mov w8, #0xff000000
    b css_parse_color.ok

css_parse_color.chk_fns:
    cmp x22, #6
    b.lo css_parse_color.named
// rgb( / rgba(
    mov x0, x21
    adrp x1, cv_rgb
    add x1, x1, :lo12:cv_rgb
    mov w2, #4
    call str_casecmp
    cbz x8, css_parse_color.parse_rgb
    mov x0, x21
    adrp x1, cv_rgba
    add x1, x1, :lo12:cv_rgba
    mov w2, #5
    call str_casecmp
    cbz x8, css_parse_color.parse_rgba
// hsl( / hsla(
    mov x0, x21
    adrp x1, cv_hsl
    add x1, x1, :lo12:cv_hsl
    mov w2, #4
    call str_casecmp
    cbz x8, css_parse_color.parse_hsl
    mov x0, x21
    adrp x1, cv_hsla
    add x1, x1, :lo12:cv_hsla
    mov w2, #5
    call str_casecmp
    cbz x8, css_parse_color.parse_hsla
// oklch( / oklab(
    cmp x22, #8
    b.lo css_parse_color.named
    mov x0, x21
    adrp x1, cv_oklch
    add x1, x1, :lo12:cv_oklch
    mov w2, #6
    call str_casecmp
    cbz x8, css_parse_color.parse_oklch
    mov x0, x21
    adrp x1, cv_oklab
    add x1, x1, :lo12:cv_oklab
    mov w2, #6
    call str_casecmp
    cbz x8, css_parse_color.parse_oklab
// color-mix(
    cmp x22, #12
    b.lo css_parse_color.named
    mov x0, x21
    adrp x1, cv_color_mix
    add x1, x1, :lo12:cv_color_mix
    mov w2, #10
    call str_casecmp
    cbz x8, css_parse_color.parse_color_mix
    b css_parse_color.named

// --- Hex colors: #rgb, #rgba, #rrggbb, #rrggbbaa ---
css_parse_color.hex:
    cmp x22, #4
    b.eq css_parse_color.hex3
    cmp x22, #5
    b.eq css_parse_color.hex4
    cmp x22, #7
    b.eq css_parse_color.hex6
    cmp x22, #9
    b.eq css_parse_color.hex8
    b css_parse_color.fail

css_parse_color.hex3:
    ldrb w14, [x21, #1]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi css_parse_color.fail
    mov w13, #17
    mul w23, w8, w13
    ldrb w14, [x21, #2]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi css_parse_color.fail
    mov w13, #17
    mul w24, w8, w13
    ldrb w14, [x21, #3]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi css_parse_color.fail
    mov w13, #17
    mul w8, w8, w13
    lsl w23, w23, #16
    lsl w24, w24, #8
    orr w8, w8, w23
    orr w8, w8, w24
    orr w8, w8, #0xff000000
    b css_parse_color.ok

css_parse_color.hex4:
    ldrb w14, [x21, #1]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi css_parse_color.fail
    mov w13, #17
    mul w23, w8, w13
    ldrb w14, [x21, #2]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi css_parse_color.fail
    mov w13, #17
    mul w24, w8, w13
    ldrb w14, [x21, #3]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi css_parse_color.fail
    mov w13, #17
    mul w4, w8, w13
    ldrb w14, [x21, #4]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi css_parse_color.fail
    mov w13, #17
    mul w8, w8, w13
    lsl w8, w8, #24
    lsl w23, w23, #16
    lsl w24, w24, #8
    orr w8, w8, w23
    orr w8, w8, w24
    orr w8, w8, w4
    b css_parse_color.ok

css_parse_color.hex6:
    mov w3, #0
    mov w23, #0
css_parse_color.h6_loop:
    cmp w3, #6
    b.hs css_parse_color.h6_done
    add x16, x21, x3
    ldrb w14, [x16, #1]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi css_parse_color.fail
    lsl w23, w23, #4
    orr w23, w23, w8
    add w3, w3, #1
    b css_parse_color.h6_loop
css_parse_color.h6_done:
    mov w8, w23
    orr w8, w8, #0xff000000
    b css_parse_color.ok

css_parse_color.hex8:
    mov w3, #0
    mov w23, #0
css_parse_color.h8_loop:
    cmp w3, #8
    b.hs css_parse_color.h8_done
    add x16, x21, x3
    ldrb w14, [x16, #1]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi css_parse_color.fail
    lsl w23, w23, #4
    orr w23, w23, w8
    add w3, w3, #1
    b css_parse_color.h8_loop
css_parse_color.h8_done:
    mov w8, w23
    lsl w8, w8, #24
    lsr w23, w23, #8
    orr w8, w8, w23
    b css_parse_color.ok

// --- rgb(...) / rgba(...) (comma & CSS4 space + / alpha) ---
css_parse_color.parse_rgb:
    mov w23, #4
    b css_parse_color.rgb_common
css_parse_color.parse_rgba:
    mov w23, #5
css_parse_color.rgb_common:
    mov w24, #0    // comp 0..2
css_parse_color.rgb_loop:
    cmp w24, #3
    b.hs css_parse_color.rgb_alpha
css_parse_color.rgb_skip:
    cmp x23, x22
    b.hs css_parse_color.fail
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_color.rgb_sinc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_parse_color.rgb_sinc
    b css_parse_color.rgb_num
css_parse_color.rgb_sinc:
    add x23, x23, #1
    b css_parse_color.rgb_skip
css_parse_color.rgb_num:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_f64
    cbz x8, css_parse_color.fail
    add x23, x23, x8
    cmp x23, x22
    b.hs css_parse_color.rgb_clamp
    ldrb w14, [x21, x23]
    cmp w14, #37
    b.ne css_parse_color.rgb_clamp
    adrp x16, f64_2_55
    ldr d16, [x16, :lo12:f64_2_55]
    fmul d0, d0, d16
    add x23, x23, #1
css_parse_color.rgb_clamp:
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt3
    mov w8, #0x80000000
.Lt3:
    cmp w8, #0
    b.pl css_parse_color.rgb_hi
    mov w8, #0
css_parse_color.rgb_hi:
    cmp w8, #255
    b.ls css_parse_color.rgb_st
    mov w8, #255
css_parse_color.rgb_st:
    str w8, [x28, x24, lsl #2]
    add w24, w24, #1
    b css_parse_color.rgb_loop
css_parse_color.rgb_alpha:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_alpha_tail
    cbz w8, css_parse_color.fail
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d0, d0, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt4
    mov w8, #0x80000000
.Lt4:
    lsl w8, w8, #24
    ldr w3, [x28]
    lsl w3, w3, #16
    orr w8, w8, w3
    ldr w3, [x28, #4]
    lsl w3, w3, #8
    orr w8, w8, w3
    ldr w15, [x28, #8]
    orr w8, w8, w15
    b css_parse_color.ok

// --- hsl(...) / hsla(...) (comma & CSS4 space + / alpha) ---
css_parse_color.parse_hsl:
    mov w23, #4
    b css_parse_color.hsl_common
css_parse_color.parse_hsla:
    mov w23, #5
css_parse_color.hsl_common:
// 1. Hue angle
css_parse_color.hsl_ws0:
    cmp x23, x22
    b.hs css_parse_color.fail
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi css_parse_color.hsl_h
    add x23, x23, #1
    b css_parse_color.hsl_ws0
css_parse_color.hsl_h:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_angle_deg
    cbz x8, css_parse_color.fail
    add x23, x23, x8
// Normalize H into [0, 360)
css_parse_color.hsl_h_neg:
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d0, d16
    b.ge css_parse_color.hsl_h_hi
    adrp x16, f64_360
    ldr d16, [x16, :lo12:f64_360]
    fadd d0, d0, d16
    b css_parse_color.hsl_h_neg
css_parse_color.hsl_h_hi:
    adrp x16, f64_360
    ldr d16, [x16, :lo12:f64_360]
    fcmp d0, d16
    b.lt css_parse_color.hsl_h_ok
    adrp x16, f64_360
    ldr d16, [x16, :lo12:f64_360]
    fsub d0, d0, d16
    b css_parse_color.hsl_h_hi
css_parse_color.hsl_h_ok:
    str d0, [x28]    // H in [0, 360)

// 2. S and L (indices 1, 2)
    mov w24, #1
css_parse_color.hsl_sl:
    cmp w24, #3
    b.hs css_parse_color.hsl_alpha
css_parse_color.hsl_skip:
    cmp x23, x22
    b.hs css_parse_color.fail
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_color.hsl_sinc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_parse_color.hsl_sinc
    b css_parse_color.hsl_num
css_parse_color.hsl_sinc:
    add x23, x23, #1
    b css_parse_color.hsl_skip
css_parse_color.hsl_num:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_f64
    cbz x8, css_parse_color.fail
    add x23, x23, x8
    cmp x23, x22
    b.hs css_parse_color.hsl_pct
    ldrb w14, [x21, x23]
    cmp w14, #37
    b.ne css_parse_color.hsl_pct
    add x23, x23, #1
css_parse_color.hsl_pct:
    adrp x16, f64_hundred
    ldr d16, [x16, :lo12:f64_hundred]
    fdiv d0, d0, d16
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d0, d16
    b.gt css_parse_color.hsl_c1
    movi v0.2d, #0
css_parse_color.hsl_c1:
    adrp x16, f64_one
    ldr d16, [x16, :lo12:f64_one]
    fcmp d0, d16
    b.lt css_parse_color.hsl_st
    adrp x16, f64_one
    ldr d0, [x16, :lo12:f64_one]
css_parse_color.hsl_st:
    str d0, [x28, x24, lsl #3]
    add w24, w24, #1
    b css_parse_color.hsl_sl

css_parse_color.hsl_alpha:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_alpha_tail
    cbz w8, css_parse_color.fail
    str d0, [x28, #24]    // alpha [0..1]

// Standard HSL -> sRGB
// C = (1 - |2*L - 1|) * S
    ldr d0, [x28, #16]    // L
    adrp x16, f64_two
    ldr d16, [x16, :lo12:f64_two]
    fmul d0, d0, d16
    adrp x16, f64_one
    ldr d16, [x16, :lo12:f64_one]
    fsub d0, d0, d16
    adrp x16, f64_abs_mask
    ldr d7, [x16, :lo12:f64_abs_mask]
    and v0.16b, v0.16b, v7.16b
    adrp x16, f64_one
    ldr d1, [x16, :lo12:f64_one]
    fsub d1, d1, d0
    ldr d16, [x28, #8]    // xmm1 = C
    fmul d1, d1, d16

// H' = H / 60.0 -> sextant = floor(H'), X = C * (1 - |(H' mod 2) - 1|)
    ldr d2, [x28]
    adrp x16, f64_sixty    // H' in [0, 6)
    ldr d16, [x16, :lo12:f64_sixty]
    fdiv d2, d2, d16
    fmov x12, d2    // sextant 0..5
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d2
    tbnz w12, #31, .Lt5
    mov w3, #0x80000000
.Lt5:
    mov v3.d[0], v2.d[0]
    mov w8, w3
    and w8, w8, #0xfffffffe    // even floor
    scvtf d4, w8
    fsub d3, d3, d4    // H' mod 2 in [0, 2)
    adrp x16, f64_one
    ldr d16, [x16, :lo12:f64_one]
    fsub d3, d3, d16
    adrp x16, f64_abs_mask
    ldr d7, [x16, :lo12:f64_abs_mask]
    and v3.16b, v3.16b, v7.16b
    adrp x16, f64_one
    ldr d4, [x16, :lo12:f64_one]
    fsub d4, d4, d3
    fmul d4, d4, d1    // xmm4 = X

// m = L - C/2
    mov v5.d[0], v1.d[0]
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fmul d5, d5, d16
    ldr d6, [x28, #16]
    fsub d6, d6, d5    // xmm6 = m

// Select (r', g', b') in (xmm0, xmm2, xmm3)
    movi v7.2d, #0
    cbz w3, css_parse_color.hs0
    cmp w3, #1
    b.eq css_parse_color.hs1
    cmp w3, #2
    b.eq css_parse_color.hs2
    cmp w3, #3
    b.eq css_parse_color.hs3
    cmp w3, #4
    b.eq css_parse_color.hs4
// sextant 5: (C, 0, X)
    mov v0.d[0], v1.d[0]
    mov v2.d[0], v7.d[0]
    mov v3.d[0], v4.d[0]
    b css_parse_color.hsl_pack
css_parse_color.hs0:
    mov v0.d[0], v1.d[0]
    mov v2.d[0], v4.d[0]
    mov v3.d[0], v7.d[0]
    b css_parse_color.hsl_pack
css_parse_color.hs1:
    mov v0.d[0], v4.d[0]
    mov v2.d[0], v1.d[0]
    mov v3.d[0], v7.d[0]
    b css_parse_color.hsl_pack
css_parse_color.hs2:
    mov v0.d[0], v7.d[0]
    mov v2.d[0], v1.d[0]
    mov v3.d[0], v4.d[0]
    b css_parse_color.hsl_pack
css_parse_color.hs3:
    mov v0.d[0], v7.d[0]
    mov v2.d[0], v4.d[0]
    mov v3.d[0], v1.d[0]
    b css_parse_color.hsl_pack
css_parse_color.hs4:
    mov v0.d[0], v4.d[0]
    mov v2.d[0], v7.d[0]
    mov v3.d[0], v1.d[0]
css_parse_color.hsl_pack:
    fadd d0, d0, d6
    fadd d2, d2, d6
    fadd d3, d3, d6
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d0, d0, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w4, d0
    tbnz w12, #31, .Lt6
    mov w4, #0x80000000
.Lt6:
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d2, d2, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d2, d2, d16
    fmov x12, d2
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w5, d2
    tbnz w12, #31, .Lt7
    mov w5, #0x80000000
.Lt7:
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d3, d3, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d3, d3, d16
    fmov x12, d3
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w9, d3
    tbnz w12, #31, .Lt8
    mov w9, #0x80000000
.Lt8:
    ldr d0, [x28, #24]
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d0, d0, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt9
    mov w8, #0x80000000
.Lt9:
    lsl w8, w8, #24
    lsl w4, w4, #16
    lsl w5, w5, #8
    orr w8, w8, w4
    orr w8, w8, w5
    orr w8, w8, w9
    b css_parse_color.ok

// --- oklch(L C H [/ a]) ---
css_parse_color.parse_oklch:
    mov w23, #6
// 1. L (0..1 or 0%..100%)
    call css_parse_color.ok_skip_ws
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_f64
    cbz x8, css_parse_color.fail
    add x23, x23, x8
    cmp x23, x22
    b.hs css_parse_color.oklch_L
    ldrb w14, [x21, x23]
    cmp w14, #37
    b.ne css_parse_color.oklch_L
    adrp x16, f64_hundred
    ldr d16, [x16, :lo12:f64_hundred]
    fdiv d0, d0, d16
    add x23, x23, #1
css_parse_color.oklch_L:
    str d0, [x28]    // L
// 2. C (0..0.4 or %)
    call css_parse_color.ok_skip_ws
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_f64
    cbz x8, css_parse_color.fail
    add x23, x23, x8
    cmp x23, x22
    b.hs css_parse_color.oklch_C
    ldrb w14, [x21, x23]
    cmp w14, #37
    b.ne css_parse_color.oklch_C
    adrp x16, f64_0_004
    ldr d16, [x16, :lo12:f64_0_004]
    fmul d0, d0, d16
    add x23, x23, #1
css_parse_color.oklch_C:
    str d0, [x28, #8]    // C
// 3. H (angle or "none")
    call css_parse_color.ok_skip_ws
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    cmp x1, #4
    b.lo css_parse_color.oklch_h_num
    str x0, [x28, #-8]!
    adrp x1, cv_none
    add x1, x1, :lo12:cv_none
    mov w2, #4
    call str_casecmp
    ldr x0, [x28], #8
    cbnz x8, css_parse_color.oklch_h_num
    add x23, x23, #4
    movi v0.2d, #0
    b css_parse_color.oklch_H
css_parse_color.oklch_h_num:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_angle_deg
    cbz x8, css_parse_color.fail
    add x23, x23, x8
css_parse_color.oklch_H:
    str d0, [x28, #16]    // H deg
// 4. Optional / alpha
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_alpha_tail
    cbz w8, css_parse_color.fail
    str d0, [x28, #24]    // alpha

    ldr d0, [x28, #16]
    call _css_sincos_deg    // xmm0=sin(H), xmm1=cos(H)
    mov v2.d[0], v0.d[0]
    ldr d16, [x28, #8]    // b = C * sin(H)
    fmul d2, d2, d16
    ldr d16, [x28, #8]    // a = C * cos(H)
    fmul d1, d1, d16
    ldr d0, [x28]    // L
    ldr d3, [x28, #24]    // alpha
    call _css_oklab_to_argb
    b css_parse_color.ok

// --- oklab(L a b [/ a]) ---
css_parse_color.parse_oklab:
    mov w23, #6
// 1. L
    call css_parse_color.ok_skip_ws
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_f64
    cbz x8, css_parse_color.fail
    add x23, x23, x8
    cmp x23, x22
    b.hs css_parse_color.oklab_L
    ldrb w14, [x21, x23]
    cmp w14, #37
    b.ne css_parse_color.oklab_L
    adrp x16, f64_hundred
    ldr d16, [x16, :lo12:f64_hundred]
    fdiv d0, d0, d16
    add x23, x23, #1
css_parse_color.oklab_L:
    str d0, [x28]
// 2. a
    call css_parse_color.ok_skip_ws
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_f64
    cbz x8, css_parse_color.fail
    add x23, x23, x8
    cmp x23, x22
    b.hs css_parse_color.oklab_a
    ldrb w14, [x21, x23]
    cmp w14, #37
    b.ne css_parse_color.oklab_a
    adrp x16, f64_0_004
    ldr d16, [x16, :lo12:f64_0_004]
    fmul d0, d0, d16
    add x23, x23, #1
css_parse_color.oklab_a:
    str d0, [x28, #8]
// 3. b
    call css_parse_color.ok_skip_ws
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_f64
    cbz x8, css_parse_color.fail
    add x23, x23, x8
    cmp x23, x22
    b.hs css_parse_color.oklab_b
    ldrb w14, [x21, x23]
    cmp w14, #37
    b.ne css_parse_color.oklab_b
    adrp x16, f64_0_004
    ldr d16, [x16, :lo12:f64_0_004]
    fmul d0, d0, d16
    add x23, x23, #1
css_parse_color.oklab_b:
    str d0, [x28, #16]
// 4. Optional / alpha
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call _css_parse_alpha_tail
    cbz w8, css_parse_color.fail
    mov v3.d[0], v0.d[0]
    ldr d0, [x28]
    ldr d1, [x28, #8]
    ldr d2, [x28, #16]
    call _css_oklab_to_argb
    b css_parse_color.ok

css_parse_color.ok_skip_ws:
css_parse_color.okw_l:
    cmp x23, x22
    b.hs css_parse_color.okw_r
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi css_parse_color.okw_r
    add x23, x23, #1
    b css_parse_color.okw_l
css_parse_color.okw_r:
    return

// --- color-mix(in srgb|oklch|oklab, col1 [p1%], col2 [p2%]) ---
css_parse_color.parse_color_mix:
    adrp x16, g_css_mix_depth
    ldr w14, [x16, :lo12:g_css_mix_depth]
    cmp w14, #4
    b.hs css_parse_color.fail
    add x16, x21, x22
    ldrb w14, [x16, #-1]
    cmp w14, #41
    b.ne css_parse_color.fail
    adrp x16, g_css_mix_depth
    ldr w14, [x16, :lo12:g_css_mix_depth]
    add w14, w14, #1
    str w14, [x16, :lo12:g_css_mix_depth]
    add x0, x21, #10    // inside "color-mix(" .. ")"
    sub x1, x22, #11
    mov x2, x28
    call _css_eval_color_mix
    adrp x16, g_css_mix_depth
    ldr w14, [x16, :lo12:g_css_mix_depth]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_css_mix_depth]
    cbz w8, css_parse_color.fail
    ldr w8, [x28]
    b css_parse_color.ok

// --- Named colors ---
css_parse_color.named:
    mov w23, #0
    adrp x24, named_colors
    add x24, x24, :lo12:named_colors
css_parse_color.nloop:
    cmp w23, #91    // cmp r14d, NAMED_COLOR_COUNT
    b.hs css_parse_color.fail
    mov x8, x23
    lsl x8, x8, #4
    add x16, x24, x8
    ldr w3, [x16, #12]
    cmp x3, x22
    b.ne css_parse_color.nnext
    mov x0, x21
    ldr x1, [x24, x8]
    mov x2, x22
    call str_casecmp
    cbz x8, css_parse_color.nhit
css_parse_color.nnext:
    add w23, w23, #1
    b css_parse_color.nloop
css_parse_color.nhit:
    mov x8, x23
    lsl x8, x8, #4
    add x16, x24, x8
    ldr w8, [x16, #8]
    b css_parse_color.ok

css_parse_color.ok:
    cbz x19, css_parse_color.ok_ret
    str w8, [x19]
css_parse_color.ok_ret:
    mov w8, #1
    add x28, x28, #344
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

css_parse_color.fail:
    mov w8, #0
    add x28, x28, #344
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _css_parse_mix_arg(rdi=ptr, rsi=len, rdx=out_argb, rcx=out_pct_f64, r8=out_has_pct) -> eax=1/0
// Parses "<color> [<pct>%]" or "[<pct>%] <color>".
// ============================================================================
_css_parse_mix_arg:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // [rsp+0]=out_argb, [rsp+8]=out_pct, [rsp+16]=out_has
    str x2, [x28]
    str x3, [x28, #8]
    str x4, [x28, #16]
    str wzr, [x4]
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, _css_parse_mix_arg.fail

// Try whole string as color first (no percentage)
    mov x0, x21
    mov x1, x22
    ldr x2, [x28]
    call css_parse_color
    cbnz w8, _css_parse_mix_arg.ok

// Scan tokens at paren depth 0: one should end with '%', the other is color
// Split at last top-level space OR first top-level space
    mov w23, #0
    mov w24, #0    // paren depth
    mov x19, #-1    // split pos
_css_parse_mix_arg.find_sp:
    cmp x23, x22
    b.hs _css_parse_mix_arg.got_sp
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _css_parse_mix_arg.fs_rp
    add w24, w24, #1
    b _css_parse_mix_arg.fs_inc
_css_parse_mix_arg.fs_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne _css_parse_mix_arg.fs_s
    cbz w24, _css_parse_mix_arg.fs_inc
    sub w24, w24, #1
    b _css_parse_mix_arg.fs_inc
_css_parse_mix_arg.fs_s:
    cbnz w24, _css_parse_mix_arg.fs_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.hi _css_parse_mix_arg.fs_inc
    mov x19, x23    // last top-level space
_css_parse_mix_arg.fs_inc:
    add x23, x23, #1
    b _css_parse_mix_arg.find_sp

_css_parse_mix_arg.got_sp:
    cmp x19, #0
    b.mi _css_parse_mix_arg.fail
// Try [0..rbx) as color and [rbx+1..r13) as pct%
    add x0, x21, x19
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x19
    sub x1, x1, #1
    call trim_ws
    cbz x2, _css_parse_mix_arg.try_lead_pct
    add x16, x8, x2
    ldrb w14, [x16, #-1]
    cmp w14, #37
    b.ne _css_parse_mix_arg.try_lead_pct
    mov x0, x8
    sub x1, x2, #1
    call _css_parse_f64
    cbz x8, _css_parse_mix_arg.try_lead_pct
    ldr x3, [x28, #8]
    str d0, [x3]
    mov x0, x21
    mov x1, x19
    ldr x2, [x28]
    call css_parse_color
    cbz w8, _css_parse_mix_arg.fail
    ldr x4, [x28, #16]
    mov w14, #1
    str w14, [x4]
    b _css_parse_mix_arg.ok

_css_parse_mix_arg.try_lead_pct:
// Try first token as pct% and rest as color
    mov w19, #0
_css_parse_mix_arg.lp_sp:
    cmp x19, x22
    b.hs _css_parse_mix_arg.fail
    ldrb w14, [x21, x19]
    cmp w14, #32
    b.ls _css_parse_mix_arg.lp_got
    add x19, x19, #1
    b _css_parse_mix_arg.lp_sp
_css_parse_mix_arg.lp_got:
    cbz x19, _css_parse_mix_arg.fail
    add x16, x21, x19
    ldrb w14, [x16, #-1]
    cmp w14, #37
    b.ne _css_parse_mix_arg.fail
    mov x0, x21
    sub x1, x19, #1
    call _css_parse_f64
    cbz x8, _css_parse_mix_arg.fail
    ldr x3, [x28, #8]
    str d0, [x3]
    add x0, x21, x19
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x19
    sub x1, x1, #1
    ldr x2, [x28]
    call css_parse_color
    cbz w8, _css_parse_mix_arg.fail
    ldr x4, [x28, #16]
    mov w14, #1
    str w14, [x4]
_css_parse_mix_arg.ok:
    mov w8, #1
    b _css_parse_mix_arg.ret
_css_parse_mix_arg.fail:
    mov w8, #0
_css_parse_mix_arg.ret:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_eval_color_mix(rdi=inner_ptr, rsi=inner_len, rdx=out_argb) -> eax=1/0
// Evaluates color-mix(in srgb|oklch|oklab, col1 [p1%], col2 [p2%]).
// ============================================================================
_css_eval_color_mix:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #168    // [rsp+0]=out_argb, [rsp+8]=c1_pos, [rsp+16]=c2_pos,
// [rsp+24]=col1, [rsp+28]=col2, [rsp+32]=has1, [rsp+36]=has2,
// [rsp+40]=p1(f64), [rsp+48]=p2(f64), [rsp+56]=use_oklab,
// [rsp+64..87]=lab1[3], [rsp+96..119]=lab2[3],
// [rsp+128]=w1(f64), [rsp+136]=w2(f64), [rsp+144]=am(f64)
    str x2, [x28]
    mov x21, x0
    mov x22, x1

// Find 2 top-level commas (outside parens)
    mov w23, #0
    mov w24, #0    // paren depth
    mov x14, #-1
    str x14, [x28, #8]
    mov x14, #-1
    str x14, [x28, #16]
_css_eval_color_mix.fc_loop:
    cmp x23, x22
    b.hs _css_eval_color_mix.fc_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _css_eval_color_mix.fc_rp
    add w24, w24, #1
    b _css_eval_color_mix.fc_inc
_css_eval_color_mix.fc_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne _css_eval_color_mix.fc_cm
    cbz w24, _css_eval_color_mix.fc_inc
    sub w24, w24, #1
    b _css_eval_color_mix.fc_inc
_css_eval_color_mix.fc_cm:
    cbnz w24, _css_eval_color_mix.fc_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.ne _css_eval_color_mix.fc_inc
    ldr x14, [x28, #8]
    cmn x14, #1
    b.ne _css_eval_color_mix.fc_2
    str x23, [x28, #8]
    b _css_eval_color_mix.fc_inc
_css_eval_color_mix.fc_2:
    str x23, [x28, #16]
    b _css_eval_color_mix.fc_done
_css_eval_color_mix.fc_inc:
    add x23, x23, #1
    b _css_eval_color_mix.fc_loop
_css_eval_color_mix.fc_done:
    ldr x14, [x28, #8]
    cmn x14, #1
    b.eq _css_eval_color_mix.fail
    ldr x14, [x28, #16]
    cmn x14, #1
    b.eq _css_eval_color_mix.fail

// Check space arg0 starts with "in "
    mov x0, x21
    ldr x1, [x28, #8]
    call trim_ws
    cmp x2, #4
    b.lo _css_eval_color_mix.fail
    stp x2, x8, [x28, #-16]!
    mov x0, x8
    adrp x1, cv_in_sp
    add x1, x1, :lo12:cv_in_sp
    mov w2, #3
    call str_casecmp
    ldp x2, x0, [x28], #16
    cbnz x8, _css_eval_color_mix.fail
    str wzr, [x28, #56]    // default srgb
    stp x2, x0, [x28, #-16]!
    mov x1, x2
    adrp x2, cv_oklch_kw
    add x2, x2, :lo12:cv_oklch_kw
    mov w3, #5
    call str_find_substr_ci
    ldp x2, x0, [x28], #16
    cmp x8, #0
    b.pl _css_eval_color_mix.set_ok
    mov x1, x2
    adrp x2, cv_oklab_kw
    add x2, x2, :lo12:cv_oklab_kw
    mov w3, #5
    call str_find_substr_ci
    cmp x8, #0
    b.mi _css_eval_color_mix.parse_c1
_css_eval_color_mix.set_ok:
    mov w14, #1
    str w14, [x28, #56]

_css_eval_color_mix.parse_c1:
    ldr x8, [x28, #8]
    add x0, x21, x8
    add x0, x0, #1
    ldr x1, [x28, #16]
    sub x1, x1, x8
    sub x1, x1, #1
    add x2, x28, #24
    add x3, x28, #40
    add x4, x28, #32
    call _css_parse_mix_arg
    cbz w8, _css_eval_color_mix.fail

    ldr x8, [x28, #16]
    add x0, x21, x8
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x8
    sub x1, x1, #1
    add x2, x28, #28
    add x3, x28, #48
    add x4, x28, #36
    call _css_parse_mix_arg
    cbz w8, _css_eval_color_mix.fail

// Normalize percentages per CSS Color 5
    ldr w8, [x28, #32]
    ldr w3, [x28, #36]
    cbnz w8, _css_eval_color_mix.h1_set
    cbnz w3, _css_eval_color_mix.only_h2
// Neither set -> 50 / 50
    adrp x16, f64_hundred
    ldr d0, [x16, :lo12:f64_hundred]
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fmul d0, d0, d16
    str d0, [x28, #40]
    str d0, [x28, #48]
    b _css_eval_color_mix.norm_pct
_css_eval_color_mix.only_h2:
    adrp x16, f64_hundred
    ldr d0, [x16, :lo12:f64_hundred]
    ldr d16, [x28, #48]
    fsub d0, d0, d16
    str d0, [x28, #40]
    b _css_eval_color_mix.norm_pct
_css_eval_color_mix.h1_set:
    cbnz w3, _css_eval_color_mix.norm_pct
    adrp x16, f64_hundred
    ldr d0, [x16, :lo12:f64_hundred]
    ldr d16, [x28, #40]
    fsub d0, d0, d16
    str d0, [x28, #48]

_css_eval_color_mix.norm_pct:
    ldr d0, [x28, #40]    // p1
    ldr d1, [x28, #48]    // p2
    mov v2.d[0], v0.d[0]
    fadd d2, d2, d1    // sum = p1 + p2
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d2, d16
    b.le _css_eval_color_mix.fail
    fdiv d0, d0, d2    // w1
    fdiv d1, d1, d2    // w2
    str d0, [x28, #128]
    str d1, [x28, #136]
    adrp x16, f64_hundred
    ldr d16, [x16, :lo12:f64_hundred]
    fdiv d2, d2, d16
    adrp x16, f64_one
    ldr d16, [x16, :lo12:f64_one]
    fcmp d2, d16
    b.lt _css_eval_color_mix.am_ok
    adrp x16, f64_one
    ldr d2, [x16, :lo12:f64_one]
_css_eval_color_mix.am_ok:
    str d2, [x28, #144]    // alpha_mult

    ldr w14, [x28, #56]
    cbnz w14, _css_eval_color_mix.mix_oklab

// sRGB premultiplied mix
    ldr w8, [x28, #24]
    lsr w8, w8, #24
    scvtf d4, w8
    adrp x16, f64_255    // a1
    ldr d16, [x16, :lo12:f64_255]
    fdiv d4, d4, d16
    ldr w8, [x28, #28]
    lsr w8, w8, #24
    scvtf d5, w8
    adrp x16, f64_255    // a2
    ldr d16, [x16, :lo12:f64_255]
    fdiv d5, d5, d16
    ldr d16, [x28, #128]    // a1 * w1
    fmul d4, d4, d16
    ldr d16, [x28, #136]    // a2 * w2
    fmul d5, d5, d16
    mov v6.d[0], v4.d[0]
    fadd d6, d6, d5    // a_sum
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d6, d16
    b.gt _css_eval_color_mix.srgb_ch
    mov w8, #0
    b _css_eval_color_mix.store_res
_css_eval_color_mix.srgb_ch:
// R
    ldr w8, [x28, #24]
    lsr w8, w8, #16
    and w8, w8, #0xff
    scvtf d0, w8
    fmul d0, d0, d4
    ldr w8, [x28, #28]
    lsr w8, w8, #16
    and w8, w8, #0xff
    scvtf d1, w8
    fmul d1, d1, d5
    fadd d0, d0, d1
    fdiv d0, d0, d6
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w4, d0
    tbnz w12, #31, .Lt10
    mov w4, #0x80000000
.Lt10:
// G
    ldr w8, [x28, #24]
    lsr w8, w8, #8
    and w8, w8, #0xff
    scvtf d0, w8
    fmul d0, d0, d4
    ldr w8, [x28, #28]
    lsr w8, w8, #8
    and w8, w8, #0xff
    scvtf d1, w8
    fmul d1, d1, d5
    fadd d0, d0, d1
    fdiv d0, d0, d6
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w5, d0
    tbnz w12, #31, .Lt11
    mov w5, #0x80000000
.Lt11:
// B
    ldr w8, [x28, #24]
    and w8, w8, #0xff
    scvtf d0, w8
    fmul d0, d0, d4
    ldr w8, [x28, #28]
    and w8, w8, #0xff
    scvtf d1, w8
    fmul d1, d1, d5
    fadd d0, d0, d1
    fdiv d0, d0, d6
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w9, d0
    tbnz w12, #31, .Lt12
    mov w9, #0x80000000
.Lt12:
// A
    ldr d16, [x28, #144]
    fmul d6, d6, d16
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d6, d6, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d6, d6, d16
    fmov x12, d6
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d6
    tbnz w12, #31, .Lt13
    mov w8, #0x80000000
.Lt13:
    lsl w8, w8, #24
    lsl w4, w4, #16
    lsl w5, w5, #8
    orr w8, w8, w4
    orr w8, w8, w5
    orr w8, w8, w9
    b _css_eval_color_mix.store_res

_css_eval_color_mix.mix_oklab:
    ldr w0, [x28, #24]
    add x1, x28, #64
    call _css_argb_to_oklab
    ldr w0, [x28, #28]
    add x1, x28, #96
    call _css_argb_to_oklab
    ldr d4, [x28, #128]    // w1
    ldr d5, [x28, #136]    // w2
// L
    ldr d0, [x28, #64]
    fmul d0, d0, d4
    ldr d1, [x28, #96]
    fmul d1, d1, d5
    fadd d0, d0, d1
// a
    ldr d1, [x28, #72]
    fmul d1, d1, d4
    ldr d2, [x28, #104]
    fmul d2, d2, d5
    fadd d1, d1, d2
// b
    ldr d2, [x28, #80]
    fmul d2, d2, d4
    ldr d3, [x28, #112]
    fmul d3, d3, d5
    fadd d2, d2, d3
// alpha
    ldr w8, [x28, #24]
    lsr w8, w8, #24
    scvtf d3, w8
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fdiv d3, d3, d16
    fmul d3, d3, d4
    ldr w8, [x28, #28]
    lsr w8, w8, #24
    scvtf d6, w8
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fdiv d6, d6, d16
    fmul d6, d6, d5
    fadd d3, d3, d6
    ldr d16, [x28, #144]
    fmul d3, d3, d16
    call _css_oklab_to_argb

_css_eval_color_mix.store_res:
    ldr x2, [x28]
    str w8, [x2]
    mov w8, #1
    b _css_eval_color_mix.ret
_css_eval_color_mix.fail:
    mov w8, #0
_css_eval_color_mix.ret:
    add x28, x28, #168
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _css_cur_font_px() -> eax = active element font-size in px (default 16)
// ============================================================================
_css_cur_font_px:
    adrp x16, g_css_cur_ext
    ldr x3, [x16, :lo12:g_css_cur_ext]
    cbz x3, _css_cur_font_px.def
    ldr w8, [x3, #100]    // mov eax, [rcx + CE_FONT_SIZE]
    cmp w8, #0
    b.gt _css_cur_font_px.ret
_css_cur_font_px.def:
    mov w8, #16
_css_cur_font_px.ret:
    return

// ============================================================================
// Internal: css_parse_atom_len_ex(rdi=ptr, rsi=len) -> rax=val, edx=kind
//   kind 0 = invalid
//   kind 1 = valid CSS length in px (signed in rax); unitless allowed ONLY for 0!
//   kind 2 = percentage (signed pct * 100 in rax, e.g. 10.638% -> 1064)
//   kind 3 = unitless non-zero number (signed val * 1000 in rax)
// Supports px, em, ex, ch, rem, vw, vh, dvh, svh, lvh, vmin, vmax, pt, mm, cm, in, %.
// ============================================================================
css_parse_atom_len_ex:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, css_parse_atom_len_ex.inv

    mov w3, #0    // pos = 0
    mov w23, #0    // neg = 0
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #45
    b.ne css_parse_atom_len_ex.chk_plus
    mov w23, #1
    add x3, x3, #1
    b css_parse_atom_len_ex.parse_int
css_parse_atom_len_ex.chk_plus:
    and w14, w8, #0xff
    cmp w14, #43
    b.ne css_parse_atom_len_ex.parse_int
    add x3, x3, #1

css_parse_atom_len_ex.parse_int:
    mov w19, #0
    mov w24, #0
css_parse_atom_len_ex.int_loop:
    cmp x3, x22
    b.hs css_parse_atom_len_ex.chk_dot
    ldrb w8, [x21, x3]
    sub w8, w8, #48
    cmp w8, #9
    b.hi css_parse_atom_len_ex.chk_dot
    mov w24, #1
    movz x13, #0x4240
    movk x13, #0xf, lsl #16
    cmp x19, x13
    b.hs css_parse_atom_len_ex.int_inc
    mov x13, #10
    mul x19, x19, x13
    add x19, x19, x8
css_parse_atom_len_ex.int_inc:
    add x3, x3, #1
    b css_parse_atom_len_ex.int_loop

css_parse_atom_len_ex.chk_dot:
    mov w4, #0
    cmp x3, x22
    b.hs css_parse_atom_len_ex.digits_done
    ldrb w14, [x21, x3]
    cmp w14, #46
    b.ne css_parse_atom_len_ex.digits_done
    add x3, x3, #1
    mov w5, #100
css_parse_atom_len_ex.frac_loop:
    cmp x3, x22
    b.hs css_parse_atom_len_ex.digits_done
    ldrb w8, [x21, x3]
    sub w8, w8, #48
    cmp w8, #9
    b.hi css_parse_atom_len_ex.digits_done
    mov w24, #1
    cbz w5, css_parse_atom_len_ex.frac_inc
    mul w8, w5, w8
    add x4, x4, x8
    mov w8, w5
    mov w2, #0
    mov w9, #10
    mov w15, w9
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w5, w8
css_parse_atom_len_ex.frac_inc:
    add x3, x3, #1
    b css_parse_atom_len_ex.frac_loop

css_parse_atom_len_ex.digits_done:
    cbz w24, css_parse_atom_len_ex.inv
    mov x13, #1000
    mul x19, x19, x13
    add x19, x19, x4    // rbx = abs(val) * 1000

    mov x5, x22
    sub x5, x5, x3
    add x9, x21, x3

    cbz x5, css_parse_atom_len_ex.unitless
    cmp x5, #1
    b.eq css_parse_atom_len_ex.unit1
    cmp x5, #2
    b.eq css_parse_atom_len_ex.unit2
    cmp x5, #3
    b.eq css_parse_atom_len_ex.unit3
    cmp x5, #4
    b.eq css_parse_atom_len_ex.unit4
    b css_parse_atom_len_ex.inv

css_parse_atom_len_ex.unitless:
    cbnz x19, css_parse_atom_len_ex.ret_unitless_nz
    mov w8, #0
    mov w2, #1    // 0 without unit is valid 0px
    b css_parse_atom_len_ex.done
css_parse_atom_len_ex.ret_unitless_nz:
    mov x8, x19
    cbz w23, css_parse_atom_len_ex.ru_pos
    neg x8, x8
css_parse_atom_len_ex.ru_pos:
    mov w2, #3
    b css_parse_atom_len_ex.done

css_parse_atom_len_ex.unit1:
    ldrb w14, [x9]
    cmp w14, #37
    b.ne css_parse_atom_len_ex.inv
    add x8, x19, #5
    mov w2, #0
    mov w3, #10
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    cbz w23, css_parse_atom_len_ex.u1_pos
    neg x8, x8
css_parse_atom_len_ex.u1_pos:
    mov w2, #2
    b css_parse_atom_len_ex.done

css_parse_atom_len_ex.unit2:
    mov x0, x9
    adrp x1, cv_px
    add x1, x1, :lo12:cv_px
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_px
    mov x0, x9
    adrp x1, cv_em
    add x1, x1, :lo12:cv_em
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_em
    mov x0, x9
    adrp x1, cv_ex
    add x1, x1, :lo12:cv_ex
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_ex
    mov x0, x9
    adrp x1, cv_ch
    add x1, x1, :lo12:cv_ch
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_ch
    mov x0, x9
    adrp x1, cv_vw
    add x1, x1, :lo12:cv_vw
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_vw
    mov x0, x9
    adrp x1, cv_vh
    add x1, x1, :lo12:cv_vh
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_vh
    mov x0, x9
    adrp x1, cv_pt
    add x1, x1, :lo12:cv_pt
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_pt
    mov x0, x9
    adrp x1, cv_mm
    add x1, x1, :lo12:cv_mm
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_mm
    mov x0, x9
    adrp x1, cv_cm
    add x1, x1, :lo12:cv_cm
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_cm
    mov x0, x9
    adrp x1, cv_in
    add x1, x1, :lo12:cv_in
    mov w2, #2
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_in
    b css_parse_atom_len_ex.inv

css_parse_atom_len_ex.unit3:
    mov x0, x9
    adrp x1, cv_rem
    add x1, x1, :lo12:cv_rem
    mov w2, #3
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_rem
    mov x0, x9
    adrp x1, cv_dvh
    add x1, x1, :lo12:cv_dvh
    mov w2, #3
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_vh
    mov x0, x9
    adrp x1, cv_svh
    add x1, x1, :lo12:cv_svh
    mov w2, #3
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_vh
    mov x0, x9
    adrp x1, cv_lvh
    add x1, x1, :lo12:cv_lvh
    mov w2, #3
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_vh
    b css_parse_atom_len_ex.inv

css_parse_atom_len_ex.unit4:
    mov x0, x9
    adrp x1, cv_vmin
    add x1, x1, :lo12:cv_vmin
    mov w2, #4
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_vmin
    mov x0, x9
    adrp x1, cv_vmax
    add x1, x1, :lo12:cv_vmax
    mov w2, #4
    call str_casecmp
    cbz x8, css_parse_atom_len_ex.is_vmax
    b css_parse_atom_len_ex.inv

css_parse_atom_len_ex.is_rem:
    adrp x16, g_css_root_font_px
    ldr w8, [x16, :lo12:g_css_root_font_px]
    cmp w8, #0
    b.gt css_parse_atom_len_ex.is_rem_ok
    mov w8, #16
css_parse_atom_len_ex.is_rem_ok:
    mul x8, x19, x8
    b css_parse_atom_len_ex.div1000
css_parse_atom_len_ex.is_px:
    mov x8, x19
    b css_parse_atom_len_ex.div1000
css_parse_atom_len_ex.is_em:
    call _css_cur_font_px
    mul x8, x19, x8
    b css_parse_atom_len_ex.div1000
css_parse_atom_len_ex.is_ex:
    call _css_cur_font_px
    mov x13, #50
    mul x8, x8, x13
    mul x8, x19, x8
    add x8, x8, #49152
    add x8, x8, #848
    mov w2, #0
    movz w3, #0x86a0
    movk w3, #0x1, lsl #16
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    b css_parse_atom_len_ex.apply_sign
css_parse_atom_len_ex.is_ch:
    call _css_cur_font_px
    mov x13, #55
    mul x8, x8, x13
    mul x8, x19, x8
    add x8, x8, #49152
    add x8, x8, #848
    mov w2, #0
    movz w3, #0x86a0
    movk w3, #0x1, lsl #16
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    b css_parse_atom_len_ex.apply_sign
css_parse_atom_len_ex.is_vw:
    call _css_vp_w
    mul x8, x19, x8
    add x8, x8, #49152
    add x8, x8, #848
    mov w2, #0
    movz w3, #0x86a0
    movk w3, #0x1, lsl #16
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    b css_parse_atom_len_ex.apply_sign
css_parse_atom_len_ex.is_vh:
    call _css_vp_h
    mul x8, x19, x8
    add x8, x8, #49152
    add x8, x8, #848
    mov w2, #0
    movz w3, #0x86a0
    movk w3, #0x1, lsl #16
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    b css_parse_atom_len_ex.apply_sign
css_parse_atom_len_ex.is_vmin:
    call _css_vp_w
    mov w4, w8
    call _css_vp_h
    cmp w8, w4
    b.le css_parse_atom_len_ex.vm_ok
    mov w8, w4
css_parse_atom_len_ex.vm_ok:
    mul x8, x19, x8
    add x8, x8, #49152
    add x8, x8, #848
    mov w2, #0
    movz w3, #0x86a0
    movk w3, #0x1, lsl #16
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    b css_parse_atom_len_ex.apply_sign
css_parse_atom_len_ex.is_vmax:
    call _css_vp_w
    mov w4, w8
    call _css_vp_h
    cmp w8, w4
    b.ge css_parse_atom_len_ex.vx_ok
    mov w8, w4
css_parse_atom_len_ex.vx_ok:
    mul x8, x19, x8
    add x8, x8, #49152
    add x8, x8, #848
    mov w2, #0
    movz w3, #0x86a0
    movk w3, #0x1, lsl #16
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    b css_parse_atom_len_ex.apply_sign
css_parse_atom_len_ex.is_pt:
    lsl x8, x19, #2
    add x8, x8, #1500
    mov w2, #0
    mov w3, #3000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    b css_parse_atom_len_ex.apply_sign
css_parse_atom_len_ex.is_mm:
    mov x13, #378
    mul x8, x19, x13
    add x8, x8, #49152
    add x8, x8, #848
    mov w2, #0
    movz w3, #0x86a0
    movk w3, #0x1, lsl #16
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    b css_parse_atom_len_ex.apply_sign
css_parse_atom_len_ex.is_cm:
    mov x13, #378
    mul x8, x19, x13
    add x8, x8, #4096
    add x8, x8, #904
    mov w2, #0
    mov w3, #10000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    b css_parse_atom_len_ex.apply_sign
css_parse_atom_len_ex.is_in:
    mov x13, #96
    mul x8, x19, x13
css_parse_atom_len_ex.div1000:
    add x8, x8, #500
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
css_parse_atom_len_ex.apply_sign:
    cbz w23, css_parse_atom_len_ex.ret_px
    neg x8, x8
css_parse_atom_len_ex.ret_px:
    mov w2, #1
    b css_parse_atom_len_ex.done

css_parse_atom_len_ex.inv:
    mov w8, #0
    mov w2, #0
css_parse_atom_len_ex.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_is_math_fn(rdi=ptr, rsi=len) -> eax = 0(no), 1(calc), 2(min), 3(max), 4(clamp)
// ============================================================================
_css_is_math_fn:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    cmp x21, #5
    b.lo _css_is_math_fn.no
    add x16, x19, x21
    ldrb w14, [x16, #-1]
    cmp w14, #41
    b.ne _css_is_math_fn.no
    mov x0, x19
    adrp x1, cv_mod_lp
    add x1, x1, :lo12:cv_mod_lp
    mov w2, #4
    call str_casecmp
    cbz x8, _css_is_math_fn.is_mod
    mov x0, x19
    adrp x1, cv_min_lp
    add x1, x1, :lo12:cv_min_lp
    mov w2, #4
    call str_casecmp
    cbz x8, _css_is_math_fn.is_min
    mov x0, x19
    adrp x1, cv_max_lp
    add x1, x1, :lo12:cv_max_lp
    mov w2, #4
    call str_casecmp
    cbz x8, _css_is_math_fn.is_max
    cmp x21, #6
    b.lo _css_is_math_fn.no
    mov x0, x19
    adrp x1, cv_calc_lp
    add x1, x1, :lo12:cv_calc_lp
    mov w2, #5
    call str_casecmp
    cbz x8, _css_is_math_fn.is_calc
    cmp x21, #7
    b.lo _css_is_math_fn.no
    mov x0, x19
    adrp x1, cv_clamp_lp
    add x1, x1, :lo12:cv_clamp_lp
    mov w2, #6
    call str_casecmp
    cbz x8, _css_is_math_fn.is_clamp
_css_is_math_fn.no:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return
_css_is_math_fn.is_calc:
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
_css_is_math_fn.is_min:
    mov w8, #2
    ldp x21, x19, [x28], #16
    return
_css_is_math_fn.is_max:
    mov w8, #3
    ldp x21, x19, [x28], #16
    return
_css_is_math_fn.is_clamp:
    mov w8, #4
    ldp x21, x19, [x28], #16
    return
_css_is_math_fn.is_mod:
    mov w8, #5
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: _css_eval_math_add(rdi=ptr, rsi=len) -> xmm0=val, eax=1 ok / 0 fail
// Recursive-descent CSS math evaluator supporting calc/min/max/clamp, (), + - * /.
// ============================================================================
_css_eval_math_add:
    adrp x16, g_css_math_depth
    ldr w14, [x16, :lo12:g_css_math_depth]
    cmp w14, #16
    b.hs _css_eval_math_add.fail_d
    adrp x16, g_css_math_depth
    ldr w14, [x16, :lo12:g_css_math_depth]
    add w14, w14, #1
    str w14, [x16, :lo12:g_css_math_depth]
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, _css_eval_math_add.fail

// Find rightmost binary '+' or '-' at paren depth 0
    mov x23, #-1
    mov w19, #0
    mov w3, #0    // paren depth
_css_eval_math_add.scan:
    cmp x19, x22
    b.hs _css_eval_math_add.scan_done
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _css_eval_math_add.s_rp
    add w3, w3, #1
    b _css_eval_math_add.s_inc
_css_eval_math_add.s_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne _css_eval_math_add.s_op
    cbz w3, _css_eval_math_add.s_inc
    sub w3, w3, #1
    b _css_eval_math_add.s_inc
_css_eval_math_add.s_op:
    cbnz w3, _css_eval_math_add.s_inc
    and w14, w8, #0xff
    cmp w14, #43
    b.eq _css_eval_math_add.chk_bin
    and w14, w8, #0xff
    cmp w14, #45
    b.ne _css_eval_math_add.s_inc
_css_eval_math_add.chk_bin:
// Binary +/- must have rbx > 0 and either whitespace on left or ')'/alnum on left + whitespace on right
    cbz x19, _css_eval_math_add.s_inc
    add x2, x19, #1
    cmp x2, x22
    b.hs _css_eval_math_add.s_inc
    add x16, x21, x19
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi _css_eval_math_add.s_inc
    add x16, x21, x19
    ldrb w14, [x16, #1]
    cmp w14, #32
    b.hi _css_eval_math_add.s_inc
    mov x23, x19
_css_eval_math_add.s_inc:
    add x19, x19, #1
    b _css_eval_math_add.scan

_css_eval_math_add.scan_done:
    cmp x23, #0
    b.mi _css_eval_math_add.mul_only
    ldrb w24, [x21, x23]
    mov x0, x21
    mov x1, x23
    call _css_eval_math_add
    cbz w8, _css_eval_math_add.fail
    str d0, [x28]
    add x0, x21, x23
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x23
    sub x1, x1, #1
    call _css_eval_math_mul
    cbz w8, _css_eval_math_add.fail
    mov v1.d[0], v0.d[0]
    ldr d0, [x28]
    and w14, w24, #0xff
    cmp w14, #43
    b.eq _css_eval_math_add.do_add
    fsub d0, d0, d1
    b _css_eval_math_add.ok
_css_eval_math_add.do_add:
    fadd d0, d0, d1
    b _css_eval_math_add.ok

_css_eval_math_add.mul_only:
    mov x0, x21
    mov x1, x22
    call _css_eval_math_mul
    b _css_eval_math_add.ret

_css_eval_math_add.ok:
    mov w8, #1
    b _css_eval_math_add.ret
_css_eval_math_add.fail:
    mov w8, #0
    movi v0.2d, #0
_css_eval_math_add.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    adrp x16, g_css_math_depth
    ldr w14, [x16, :lo12:g_css_math_depth]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_css_math_depth]
    return
_css_eval_math_add.fail_d:
    mov w8, #0
    movi v0.2d, #0
    return

// ============================================================================
// Internal: _css_eval_math_mul(rdi=ptr, rsi=len) -> xmm0=val, eax=1/0
// ============================================================================
_css_eval_math_mul:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, _css_eval_math_mul.fail

    mov x23, #-1
    mov w19, #0
    mov w3, #0
_css_eval_math_mul.scan:
    cmp x19, x22
    b.hs _css_eval_math_mul.scan_done
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _css_eval_math_mul.s_rp
    add w3, w3, #1
    b _css_eval_math_mul.s_inc
_css_eval_math_mul.s_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne _css_eval_math_mul.s_op
    cbz w3, _css_eval_math_mul.s_inc
    sub w3, w3, #1
    b _css_eval_math_mul.s_inc
_css_eval_math_mul.s_op:
    cbnz w3, _css_eval_math_mul.s_inc
    and w14, w8, #0xff
    cmp w14, #42
    b.eq _css_eval_math_mul.mark
    and w14, w8, #0xff
    cmp w14, #47
    b.ne _css_eval_math_mul.s_inc
_css_eval_math_mul.mark:
    mov x23, x19
_css_eval_math_mul.s_inc:
    add x19, x19, #1
    b _css_eval_math_mul.scan

_css_eval_math_mul.scan_done:
    cmp x23, #0
    b.mi _css_eval_math_mul.prim
    ldrb w24, [x21, x23]
    mov x0, x21
    mov x1, x23
    call _css_eval_math_mul
    cbz w8, _css_eval_math_mul.fail
    str d0, [x28]
    add x0, x21, x23
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x23
    sub x1, x1, #1
    call _css_eval_math_primary
    cbz w8, _css_eval_math_mul.fail
    mov v1.d[0], v0.d[0]
    ldr d0, [x28]
    and w14, w24, #0xff
    cmp w14, #42
    b.eq _css_eval_math_mul.do_mul
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d1, d16
    b.eq _css_eval_math_mul.fail
    b.vs _css_eval_math_mul.fail
    fdiv d0, d0, d1
    b _css_eval_math_mul.ok
_css_eval_math_mul.do_mul:
    fmul d0, d0, d1
    b _css_eval_math_mul.ok

_css_eval_math_mul.prim:
    mov x0, x21
    mov x1, x22
    call _css_eval_math_primary
    b _css_eval_math_mul.ret

_css_eval_math_mul.ok:
    mov w8, #1
    b _css_eval_math_mul.ret
_css_eval_math_mul.fail:
    mov w8, #0
    movi v0.2d, #0
_css_eval_math_mul.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_eval_math_primary(rdi=ptr, rsi=len) -> xmm0=val, eax=1/0
// ============================================================================
_css_eval_math_primary:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, _css_eval_math_primary.fail

// Check parenthesized group "( ... )"
    ldrb w14, [x21]
    cmp w14, #40
    b.ne _css_eval_math_primary.chk_fn
    add x16, x21, x22
    ldrb w14, [x16, #-1]
    cmp w14, #41
    b.ne _css_eval_math_primary.chk_fn
    add x0, x21, #1
    sub x1, x22, #2
    call _css_eval_math_add
    b _css_eval_math_primary.ret

_css_eval_math_primary.chk_fn:
    mov x0, x21
    mov x1, x22
    call _css_is_math_fn
    cbz w8, _css_eval_math_primary.atom
    cmp w8, #1
    b.eq _css_eval_math_primary.fn_calc
    cmp w8, #2
    b.eq _css_eval_math_primary.fn_min
    cmp w8, #3
    b.eq _css_eval_math_primary.fn_max
    cmp w8, #5
    b.eq _css_eval_math_primary.fn_mod
    b _css_eval_math_primary.fn_clamp

_css_eval_math_primary.fn_mod:
// CSS Values 4: mod(a, b) = a - floor(a / b) * b
    add x21, x21, #4
    sub x22, x22, #5
    mov w19, #0
    mov w3, #0
    mov x23, #-1
_css_eval_math_primary.md_scan:
    cmp x19, x22
    b.hs _css_eval_math_primary.md_got
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _css_eval_math_primary.md_rp
    add w3, w3, #1
    b _css_eval_math_primary.md_inc
_css_eval_math_primary.md_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne _css_eval_math_primary.md_cm
    cbz w3, _css_eval_math_primary.md_inc
    sub w3, w3, #1
    b _css_eval_math_primary.md_inc
_css_eval_math_primary.md_cm:
    cbnz w3, _css_eval_math_primary.md_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.ne _css_eval_math_primary.md_inc
    mov x23, x19
    b _css_eval_math_primary.md_got
_css_eval_math_primary.md_inc:
    add x19, x19, #1
    b _css_eval_math_primary.md_scan
_css_eval_math_primary.md_got:
    cmp x23, #0
    b.mi _css_eval_math_primary.fail
    mov x0, x21
    mov x1, x23
    call _css_eval_math_add
    cbz w8, _css_eval_math_primary.fail
    str d0, [x28]    // a
    add x0, x21, x23
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x23
    sub x1, x1, #1
    call _css_eval_math_add
    cbz w8, _css_eval_math_primary.fail
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d0, d16
    b.eq _css_eval_math_primary.fail
    b.vs _css_eval_math_primary.fail
    ldr d1, [x28]    // a
    mov v2.d[0], v1.d[0]
    fdiv d2, d2, d0    // a / b
    fmov x12, d2    // trunc(a / b)
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d2
    tbnz w12, #31, .Lt14
    mov x8, #0x8000000000000000
.Lt14:
    scvtf d3, x8
    fcmp d2, d3
    b.ge _css_eval_math_primary.md_fl_ok
    sub x8, x8, #1
    scvtf d3, x8
_css_eval_math_primary.md_fl_ok:
    fmul d3, d3, d0    // floor(a/b) * b
    fsub d1, d1, d3    // a - floor(a/b) * b
    mov v0.d[0], v1.d[0]
    mov w8, #1
    b _css_eval_math_primary.ret

_css_eval_math_primary.fn_calc:
    add x0, x21, #5
    sub x1, x22, #6
    call _css_eval_math_add
    b _css_eval_math_primary.ret

_css_eval_math_primary.fn_min:
    mov w24, #0    // mode 0 = min
    b _css_eval_math_primary.fn_minmax
_css_eval_math_primary.fn_max:
    mov w24, #1    // mode 1 = max
_css_eval_math_primary.fn_minmax:
    add x21, x21, #4
    sub x22, x22, #5
    mov w19, #0    // pos
    mov w23, #0    // has_best
_css_eval_math_primary.mm_loop:
    cmp x19, x22
    b.hs _css_eval_math_primary.mm_done
    mov x4, x19    // arg_start
    mov w3, #0
_css_eval_math_primary.mm_scan:
    cmp x19, x22
    b.hs _css_eval_math_primary.mm_arg
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _css_eval_math_primary.mm_rp
    add w3, w3, #1
    b _css_eval_math_primary.mm_inc
_css_eval_math_primary.mm_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne _css_eval_math_primary.mm_cm
    cbz w3, _css_eval_math_primary.mm_inc
    sub w3, w3, #1
    b _css_eval_math_primary.mm_inc
_css_eval_math_primary.mm_cm:
    cbnz w3, _css_eval_math_primary.mm_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq _css_eval_math_primary.mm_arg
_css_eval_math_primary.mm_inc:
    add x19, x19, #1
    b _css_eval_math_primary.mm_scan
_css_eval_math_primary.mm_arg:
    str x19, [x28, #-8]!
    add x0, x21, x4
    mov x1, x19
    sub x1, x1, x4
    call _css_eval_math_add
    ldr x19, [x28], #8
    cmp x19, x22
    b.hs _css_eval_math_primary.mm_noinc
    add x19, x19, #1    // skip ','
_css_eval_math_primary.mm_noinc:
    cbz w8, _css_eval_math_primary.fail
    cbnz w23, _css_eval_math_primary.mm_cmp
    str d0, [x28]
    mov w23, #1
    b _css_eval_math_primary.mm_loop
_css_eval_math_primary.mm_cmp:
    ldr d1, [x28]
    cbnz w24, _css_eval_math_primary.mm_do_max
    fcmgt d17, d0, d1
    bsl v17.8b, v1.8b, v0.8b
    fmov d1, d17
    b _css_eval_math_primary.mm_st
_css_eval_math_primary.mm_do_max:
    fcmgt d17, d1, d0
    bsl v17.8b, v1.8b, v0.8b
    fmov d1, d17
_css_eval_math_primary.mm_st:
    str d1, [x28]
    b _css_eval_math_primary.mm_loop
_css_eval_math_primary.mm_done:
    cbz w23, _css_eval_math_primary.fail
    ldr d0, [x28]
    mov w8, #1
    b _css_eval_math_primary.ret

_css_eval_math_primary.fn_clamp:
// clamp(lo, val, hi) -> split into 3 comma args
    add x21, x21, #6
    sub x22, x22, #7
    mov x14, #-1    // c1
    str x14, [x28, #24]
    mov x14, #-1    // c2
    str x14, [x28, #32]
    mov w19, #0
    mov w3, #0
_css_eval_math_primary.cl_scan:
    cmp x19, x22
    b.hs _css_eval_math_primary.cl_got
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _css_eval_math_primary.cl_rp
    add w3, w3, #1
    b _css_eval_math_primary.cl_inc
_css_eval_math_primary.cl_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne _css_eval_math_primary.cl_cm
    cbz w3, _css_eval_math_primary.cl_inc
    sub w3, w3, #1
    b _css_eval_math_primary.cl_inc
_css_eval_math_primary.cl_cm:
    cbnz w3, _css_eval_math_primary.cl_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.ne _css_eval_math_primary.cl_inc
    ldr x14, [x28, #24]
    cmn x14, #1
    b.ne _css_eval_math_primary.cl_c2
    str x19, [x28, #24]
    b _css_eval_math_primary.cl_inc
_css_eval_math_primary.cl_c2:
    str x19, [x28, #32]
    b _css_eval_math_primary.cl_got
_css_eval_math_primary.cl_inc:
    add x19, x19, #1
    b _css_eval_math_primary.cl_scan
_css_eval_math_primary.cl_got:
    ldr x14, [x28, #24]
    cmn x14, #1
    b.eq _css_eval_math_primary.fail
    ldr x14, [x28, #32]
    cmn x14, #1
    b.eq _css_eval_math_primary.fail
    mov x0, x21
    ldr x1, [x28, #24]
    call _css_eval_math_add
    cbz w8, _css_eval_math_primary.fail
    str d0, [x28]    // lo
    ldr x8, [x28, #24]
    add x0, x21, x8
    add x0, x0, #1
    ldr x1, [x28, #32]
    sub x1, x1, x8
    sub x1, x1, #1
    call _css_eval_math_add
    cbz w8, _css_eval_math_primary.fail
    str d0, [x28, #8]    // val
    ldr x8, [x28, #32]
    add x0, x21, x8
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x8
    sub x1, x1, #1
    call _css_eval_math_add
    cbz w8, _css_eval_math_primary.fail
// clamp = max(lo, min(val, hi))
    ldr d1, [x28, #8]    // val
    fcmgt d17, d0, d1    // min(val, hi)
    bsl v17.8b, v1.8b, v0.8b
    fmov d1, d17
    ldr d16, [x28]    // max(lo, ...)
    fcmgt d17, d1, d16
    bsl v17.8b, v1.8b, v16.8b
    fmov d1, d17
    mov v0.d[0], v1.d[0]
    mov w8, #1
    b _css_eval_math_primary.ret

_css_eval_math_primary.atom:
    mov x0, x21
    mov x1, x22
    call css_parse_atom_len_ex
    cmp w2, #1
    b.eq _css_eval_math_primary.at_px
    cmp w2, #3
    b.eq _css_eval_math_primary.at_num
    cmp w2, #2
    b.eq _css_eval_math_primary.at_pct
    b _css_eval_math_primary.fail
_css_eval_math_primary.at_px:
    scvtf d0, x8
    mov w8, #1
    b _css_eval_math_primary.ret
_css_eval_math_primary.at_num:
// val * 1000 -> double
    scvtf d0, x8
    mov w3, #1000
    scvtf d1, w3
    fdiv d0, d0, d1
    mov w8, #1
    b _css_eval_math_primary.ret
_css_eval_math_primary.at_pct:
// pct * 100 -> resolve against viewport width inside math expressions
    str x8, [x28, #-8]!
    call _css_vp_w
    scvtf d1, w8
    ldr x8, [x28], #8
    scvtf d0, x8
    fmul d0, d0, d1
    mov w3, #10000
    scvtf d2, w3
    fdiv d0, d0, d2
    mov w8, #1
    b _css_eval_math_primary.ret

_css_eval_math_primary.fail:
    mov w8, #0
    movi v0.2d, #0
_css_eval_math_primary.ret:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_eval_math_px(rdi=ptr, rsi=len) -> rax=signed px, edx=1 ok / 0 fail
// ============================================================================
css_eval_math_px:
    call _css_eval_math_primary
    cbz w8, css_eval_math_px.fail
// Round to nearest signed integer
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d0, d16
    b.lt css_eval_math_px.neg
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    b css_eval_math_px.cvt
css_eval_math_px.neg:
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fsub d0, d0, d16
css_eval_math_px.cvt:
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt15
    mov x8, #0x8000000000000000
.Lt15:
    mov w2, #1
    return
css_eval_math_px.fail:
    mov w8, #0
    mov w2, #0
    return

// ============================================================================
// Internal: css_parse_atom_len(rdi=ptr, rsi=len) -> rax = signed px (unclamped)
// ============================================================================
css_parse_atom_len:
    call css_parse_atom_len_ex
    cmp w2, #1
    b.eq css_parse_atom_len.ret
    cmp w2, #3
    b.ne css_parse_atom_len.zero
    asr x2, x8, #63
    mov w3, #1000
    mov x15, x3
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
css_parse_atom_len.ret:
    return
css_parse_atom_len.zero:
    mov w8, #0
    return

// ============================================================================
// Internal: css_parse_strict_signed_px(rdi=ptr, rsi=len) -> rax=signed px, edx=1 ok / 0 fail
// Supports calc/min/max/clamp AND strict CSS2.1 lengths (rejects unitless non-zero!).
// ============================================================================
css_parse_strict_signed_px:
    stp x21, x19, [x28, #-16]!
    call trim_ws
    mov x19, x8
    mov x21, x2
    mov x0, x19
    mov x1, x21
    call _css_is_math_fn
    cbz w8, css_parse_strict_signed_px.plain
    mov x0, x19
    mov x1, x21
    call css_eval_math_px
    ldp x21, x19, [x28], #16
    return
css_parse_strict_signed_px.plain:
    mov x0, x19
    mov x1, x21
    call css_parse_atom_len_ex
    cmp w2, #1
    b.eq css_parse_strict_signed_px.ok
    mov w8, #0
    mov w2, #0
    ldp x21, x19, [x28], #16
    return
css_parse_strict_signed_px.ok:
    mov w2, #1
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: css_parse_signed_length(rdi=ptr, rsi=len) -> rax = signed px
// ============================================================================
css_parse_signed_length:
    stp x21, x19, [x28, #-16]!
    call trim_ws
    mov x19, x8
    mov x21, x2
    cbz x21, css_parse_signed_length.zero
    mov x0, x19
    mov x1, x21
    call _css_is_math_fn
    cbz w8, css_parse_signed_length.plain
    mov x0, x19
    mov x1, x21
    call css_eval_math_px
    ldp x21, x19, [x28], #16
    return
css_parse_signed_length.plain:
    mov x0, x19
    mov x1, x21
    call css_parse_atom_len
    ldp x21, x19, [x28], #16
    return
css_parse_signed_length.zero:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: css_parse_length(rdi=ptr, rsi=len) -> eax = px (clamped 0..200)
// ============================================================================
css_parse_length:
    call css_parse_signed_length
    cmp x8, #0
    b.pl css_parse_length.c_max
    mov w8, #0
    return
css_parse_length.c_max:
    cmp x8, #200
    b.ls css_parse_length.ok
    mov w8, #200
css_parse_length.ok:
    return

// ============================================================================
// Internal: css_parse_dim_px(rdi=ptr, rsi=len) -> eax = px (clamped 0..4096)
// ============================================================================
css_parse_dim_px:
    call css_parse_signed_length
    cmp x8, #0
    b.pl css_parse_dim_px.c_max
    mov w8, #0
    return
css_parse_dim_px.c_max:
    cmp x8, #4096
    b.ls css_parse_dim_px.ok
    mov w8, #4096
css_parse_dim_px.ok:
    return

// ============================================================================
// Internal: parse_box_shorthand(rdi=val, rsi=len, rdx=out_4_dwords, ecx=allow_signed)
// Parses 1..4 space-separated lengths (or "auto", respecting parens for calc/clamp!)
// into [top, bot, left, right]. Sets per-side CEEF_ML_AUTO / CEEF_MR_AUTO!
// ============================================================================
parse_box_shorthand:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // [rsp..15]=v0..v3, [rsp+16]=allow_signed, [rsp+20..35]=is_auto[0..3]
    mov x21, x0
    mov x22, x1
    mov x19, x2
    str w3, [x28, #16]
    str wzr, [x28, #20]
    str wzr, [x28, #24]
    str wzr, [x28, #28]
    str wzr, [x28, #32]
    mov w23, #0
    mov w24, #0

parse_box_shorthand.tok_loop:
    cmp w24, #4
    b.hs parse_box_shorthand.assign
parse_box_shorthand.ws:
    cmp x23, x22
    b.hs parse_box_shorthand.assign
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi parse_box_shorthand.tok
    add x23, x23, #1
    b parse_box_shorthand.ws
parse_box_shorthand.tok:
    mov x4, x23
    mov w3, #0    // paren depth
parse_box_shorthand.scan:
    cmp x23, x22
    b.hs parse_box_shorthand.tok_end
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne parse_box_shorthand.sc_rp
    add w3, w3, #1
    b parse_box_shorthand.sc_inc
parse_box_shorthand.sc_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne parse_box_shorthand.sc_sp
    cbz w3, parse_box_shorthand.sc_inc
    sub w3, w3, #1
    b parse_box_shorthand.sc_inc
parse_box_shorthand.sc_sp:
    cbnz w3, parse_box_shorthand.sc_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls parse_box_shorthand.tok_end
parse_box_shorthand.sc_inc:
    add x23, x23, #1
    b parse_box_shorthand.scan
parse_box_shorthand.tok_end:
    str x4, [x28, #-8]!
    add x0, x21, x4
    mov x1, x23
    sub x1, x1, x4
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, parse_box_shorthand.parse_len_tok
    mov w14, #1
    add x16, x28, x24, lsl #2
    str w14, [x16, #20]
    str wzr, [x28, x24, lsl #2]
    add w24, w24, #1
    b parse_box_shorthand.tok_loop

parse_box_shorthand.parse_len_tok:
    add x0, x21, x4
    mov x1, x23
    sub x1, x1, x4
    call css_parse_strict_signed_px
    cbz w2, parse_box_shorthand.done
    ldr w14, [x28, #16]
    cbnz w14, parse_box_shorthand.signed_clamp
    cmp x8, #0
    b.pl parse_box_shorthand.u_hi
    b parse_box_shorthand.done    // negative padding invalid in CSS2.1!
parse_box_shorthand.u_hi:
    cmp x8, #2048
    b.le parse_box_shorthand.tok_store
    mov w8, #2048
    b parse_box_shorthand.tok_store
parse_box_shorthand.signed_clamp:
    cmn x8, #4096
    b.ge parse_box_shorthand.s_hi
    mov w8, #-4096
parse_box_shorthand.s_hi:
    cmp x8, #4096
    b.le parse_box_shorthand.tok_store
    mov w8, #4096
parse_box_shorthand.tok_store:
    str w8, [x28, x24, lsl #2]
    add w24, w24, #1
    b parse_box_shorthand.tok_loop

parse_box_shorthand.assign:
    cbz w24, parse_box_shorthand.done
// Update auto margin flags on current ext when allow_signed == 1 (margin)
    ldr w14, [x28, #16]
    cbz w14, parse_box_shorthand.do_assign
    adrp x16, g_css_cur_ext
    ldr x8, [x16, :lo12:g_css_cur_ext]
    cbz x8, parse_box_shorthand.do_assign
    ldrb w14, [x8, #251]    // and byte [rax + CE_EXTRA_FLAGS], ~(CEEF_ML_AUTO | CEEF_MR_AUTO)
    and w14, w14, #0xfffffffc
    strb w14, [x8, #251]
    cmp w24, #1
    b.eq parse_box_shorthand.au_1
    cmp w24, #4
    b.eq parse_box_shorthand.au_4
// 2 or 3 values: v1 controls both left & right
    ldr w14, [x28, #24]
    cbz w14, parse_box_shorthand.do_assign
    ldrb w14, [x8, #251]    // or byte [rax + CE_EXTRA_FLAGS], (CEEF_ML_AUTO | CEEF_MR_AUTO)
    orr w14, w14, #0x3
    strb w14, [x8, #251]
    ldr w14, [x8, #80]    // or dword [rax + CE_POS_MASK], CEPM_MARGIN_AUTO
    orr w14, w14, #0x10
    str w14, [x8, #80]
    b parse_box_shorthand.do_assign
parse_box_shorthand.au_1:
    ldr w14, [x28, #20]
    cbz w14, parse_box_shorthand.do_assign
    ldrb w14, [x8, #251]    // or byte [rax + CE_EXTRA_FLAGS], (CEEF_ML_AUTO | CEEF_MR_AUTO)
    orr w14, w14, #0x3
    strb w14, [x8, #251]
    ldr w14, [x8, #80]    // or dword [rax + CE_POS_MASK], CEPM_MARGIN_AUTO
    orr w14, w14, #0x10
    str w14, [x8, #80]
    b parse_box_shorthand.do_assign
parse_box_shorthand.au_4:
// v1=right (rsp+24), v3=left (rsp+32)
    ldr w14, [x28, #24]
    cbz w14, parse_box_shorthand.au_4l
    ldrb w14, [x8, #251]    // or byte [rax + CE_EXTRA_FLAGS], CEEF_MR_AUTO
    orr w14, w14, #0x2
    strb w14, [x8, #251]
    ldr w14, [x8, #80]    // or dword [rax + CE_POS_MASK], CEPM_MARGIN_AUTO
    orr w14, w14, #0x10
    str w14, [x8, #80]
parse_box_shorthand.au_4l:
    ldr w14, [x28, #32]
    cbz w14, parse_box_shorthand.do_assign
    ldrb w14, [x8, #251]    // or byte [rax + CE_EXTRA_FLAGS], CEEF_ML_AUTO
    orr w14, w14, #0x1
    strb w14, [x8, #251]
    ldr w14, [x8, #80]    // or dword [rax + CE_POS_MASK], CEPM_MARGIN_AUTO
    orr w14, w14, #0x10
    str w14, [x8, #80]

parse_box_shorthand.do_assign:
    cmp w24, #1
    b.eq parse_box_shorthand.one
    cmp w24, #2
    b.eq parse_box_shorthand.two
    cmp w24, #3
    b.eq parse_box_shorthand.three
    ldr w8, [x28]
    str w8, [x19]
    ldr w8, [x28, #8]
    str w8, [x19, #4]
    ldr w8, [x28, #12]
    str w8, [x19, #8]
    ldr w8, [x28, #4]
    str w8, [x19, #12]
    b parse_box_shorthand.done
parse_box_shorthand.one:
    ldr w8, [x28]
    str w8, [x19]
    str w8, [x19, #4]
    str w8, [x19, #8]
    str w8, [x19, #12]
    b parse_box_shorthand.done
parse_box_shorthand.two:
    ldr w8, [x28]
    str w8, [x19]
    str w8, [x19, #4]
    ldr w8, [x28, #4]
    str w8, [x19, #8]
    str w8, [x19, #12]
    b parse_box_shorthand.done
parse_box_shorthand.three:
    ldr w8, [x28]
    str w8, [x19]
    ldr w8, [x28, #8]
    str w8, [x19, #4]
    ldr w8, [x28, #4]
    str w8, [x19, #8]
    str w8, [x19, #12]
parse_box_shorthand.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: scan_shorthand_color(rdi=val, rsi=len, rdx=out_argb) -> eax=1/0
// ============================================================================
scan_shorthand_color:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov x19, x2

    call css_parse_color
    cbnz w8, scan_shorthand_color.hit

    mov w23, #0
scan_shorthand_color.loop:
    cmp x23, x22
    b.hs scan_shorthand_color.miss
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.ls scan_shorthand_color.inc
    mov x24, x23
    mov w3, #0
scan_shorthand_color.scan:
    cmp x23, x22
    b.hs scan_shorthand_color.tok_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne scan_shorthand_color.chk_rp
    add w3, w3, #1
    b scan_shorthand_color.s_inc
scan_shorthand_color.chk_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne scan_shorthand_color.chk_sp
    cbz w3, scan_shorthand_color.s_inc
    sub w3, w3, #1
    b scan_shorthand_color.s_inc
scan_shorthand_color.chk_sp:
    cbnz w3, scan_shorthand_color.s_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls scan_shorthand_color.tok_done
scan_shorthand_color.s_inc:
    add x23, x23, #1
    b scan_shorthand_color.scan
scan_shorthand_color.tok_done:
    add x0, x21, x24
    mov x1, x23
    sub x1, x1, x24
    mov x2, x19
    call css_parse_color
    cbnz w8, scan_shorthand_color.hit
    b scan_shorthand_color.loop
scan_shorthand_color.inc:
    add x23, x23, #1
    b scan_shorthand_color.loop
scan_shorthand_color.hit:
    mov w8, #1
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
scan_shorthand_color.miss:
    mov w8, #0
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: Border parsers (width, style, color, shorthands, per-side)
// ============================================================================
css_parse_bdr_width_tok:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    adrp x2, cv_thin
    add x2, x2, :lo12:cv_thin
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_bdr_width_tok.is_thin
    mov x0, x19
    mov x1, x21
    adrp x2, cv_medium
    add x2, x2, :lo12:cv_medium
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_bdr_width_tok.is_med
    mov x0, x19
    mov x1, x21
    adrp x2, cv_thick
    add x2, x2, :lo12:cv_thick
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_bdr_width_tok.is_thick
    mov x0, x19
    mov x1, x21
    call css_parse_strict_signed_px
    cbz w2, css_parse_bdr_width_tok.fail
    cmp x8, #0
    b.mi css_parse_bdr_width_tok.fail
    cmp x8, #256
    b.le css_parse_bdr_width_tok.ok
    mov w8, #256
css_parse_bdr_width_tok.ok:
    mov w2, #1
    ldp x21, x19, [x28], #16
    return
css_parse_bdr_width_tok.is_thin:
    mov w8, #1
    b css_parse_bdr_width_tok.ok
css_parse_bdr_width_tok.is_med:
    mov w8, #3
    b css_parse_bdr_width_tok.ok
css_parse_bdr_width_tok.is_thick:
    mov w8, #5
    b css_parse_bdr_width_tok.ok
css_parse_bdr_width_tok.fail:
    mov w8, #0
    mov w2, #0
    ldp x21, x19, [x28], #16
    return

css_parse_bdr_style_tok:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_bdr_style_tok.is_none
    mov x0, x19
    mov x1, x21
    adrp x2, cv_hidden
    add x2, x2, :lo12:cv_hidden
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_bdr_style_tok.is_none
    mov x0, x19
    mov x1, x21
    adrp x2, cv_solid
    add x2, x2, :lo12:cv_solid
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_bdr_style_tok.is_solid
    mov x0, x19
    mov x1, x21
    adrp x2, cv_dashed
    add x2, x2, :lo12:cv_dashed
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_bdr_style_tok.is_solid
    mov x0, x19
    mov x1, x21
    adrp x2, cv_dotted
    add x2, x2, :lo12:cv_dotted
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_bdr_style_tok.is_solid
    mov x0, x19
    mov x1, x21
    adrp x2, cv_double
    add x2, x2, :lo12:cv_double
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_bdr_style_tok.is_solid
    mov w8, #0
    mov w2, #0
    ldp x21, x19, [x28], #16
    return
css_parse_bdr_style_tok.is_none:
    mov w8, #0
    mov w2, #1
    ldp x21, x19, [x28], #16
    return
css_parse_bdr_style_tok.is_solid:
    mov w8, #1
    mov w2, #1
    ldp x21, x19, [x28], #16
    return

css_parse_border_shorthand:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
    str x0, [x28]
    str x1, [x28, #8]
    str w4, [x28, #16]
    str wzr, [x28, #20]
    mov w14, #3
    str w14, [x28, #24]
    str wzr, [x28, #28]
    str wzr, [x28, #32]
    str wzr, [x28, #36]
    str wzr, [x28, #40]
    mov x21, x2
    mov x22, x3
    mov w23, #0

css_parse_border_shorthand.tok_loop:
    cmp x23, x22
    b.hs css_parse_border_shorthand.commit
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.ls css_parse_border_shorthand.ws_inc
    mov x24, x23
    mov w3, #0
css_parse_border_shorthand.scan:
    cmp x23, x22
    b.hs css_parse_border_shorthand.tend
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_border_shorthand.chk_rp
    add w3, w3, #1
    b css_parse_border_shorthand.sinc
css_parse_border_shorthand.chk_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_border_shorthand.chk_sp
    cbz w3, css_parse_border_shorthand.sinc
    sub w3, w3, #1
    b css_parse_border_shorthand.sinc
css_parse_border_shorthand.chk_sp:
    cbnz w3, css_parse_border_shorthand.sinc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_border_shorthand.tend
css_parse_border_shorthand.sinc:
    add x23, x23, #1
    b css_parse_border_shorthand.scan
css_parse_border_shorthand.ws_inc:
    add x23, x23, #1
    b css_parse_border_shorthand.tok_loop

css_parse_border_shorthand.tend:
    mov x19, x23
    sub x19, x19, x24
    add x0, x21, x24
    mov x1, x19
    call css_parse_bdr_style_tok
    cbz w2, css_parse_border_shorthand.try_w
    ldr w14, [x28, #28]
    cbnz w14, css_parse_border_shorthand.done
    mov w14, #1
    str w14, [x28, #28]
    str w8, [x28, #32]
    b css_parse_border_shorthand.tok_loop
css_parse_border_shorthand.try_w:
    add x0, x21, x24
    mov x1, x19
    call css_parse_bdr_width_tok
    cbz w2, css_parse_border_shorthand.try_col
    ldr w14, [x28, #20]
    cbnz w14, css_parse_border_shorthand.done
    mov w14, #1
    str w14, [x28, #20]
    str w8, [x28, #24]
    b css_parse_border_shorthand.tok_loop
css_parse_border_shorthand.try_col:
    add x0, x21, x24
    mov x1, x19
    add x2, x28, #44
    call css_parse_color
    cbz w8, css_parse_border_shorthand.done
    ldr w14, [x28, #36]
    cbnz w14, css_parse_border_shorthand.done
    mov w14, #1
    str w14, [x28, #36]
    ldr w8, [x28, #44]
    str w8, [x28, #40]
    b css_parse_border_shorthand.tok_loop

css_parse_border_shorthand.commit:
    ldr w8, [x28, #20]
    ldr w15, [x28, #28]
    orr w8, w8, w15
    ldr w15, [x28, #36]
    orr w8, w8, w15
    cmp w8, #0
    b.eq css_parse_border_shorthand.done

    ldr w23, [x28, #24]
    ldr w14, [x28, #28]
    cbz w14, css_parse_border_shorthand.st_not_set
    ldr w14, [x28, #32]
    cbnz w14, css_parse_border_shorthand.st_ok
    mov w23, #0
    b css_parse_border_shorthand.st_ok
css_parse_border_shorthand.st_not_set:
    ldr w14, [x28, #20]
    cbz w14, css_parse_border_shorthand.st_ok
    ldr w14, [x28, #24]
    cbz w14, css_parse_border_shorthand.st_ok
css_parse_border_shorthand.st_ok:
    ldr x19, [x28]
    ldr x24, [x28, #8]
    ldr w4, [x28, #16]

    cmp w4, #15
    b.ne css_parse_border_shorthand.apply_sides
    cbz w23, css_parse_border_shorthand.leg_clr
    ldr w14, [x28, #28]
    cbz w14, css_parse_border_shorthand.leg_chk_col
    ldr w14, [x28, #32]
    cbz w14, css_parse_border_shorthand.leg_clr
css_parse_border_shorthand.leg_chk_col:
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    orr w14, w14, #0x8
    strb w14, [x19, #61]
    ldr w14, [x28, #36]
    cbz w14, css_parse_border_shorthand.leg_def_col
    ldr w8, [x28, #40]
    str w8, [x19, #64]    // mov [rbx + NODE_STYLE_BORDER_COL], eax
    b css_parse_border_shorthand.leg_bw
css_parse_border_shorthand.leg_def_col:
    ldr w8, [x19, #48]    // mov eax, [rbx + NODE_STYLE_FG]
    str w8, [x19, #64]    // mov [rbx + NODE_STYLE_BORDER_COL], eax
css_parse_border_shorthand.leg_bw:
    cbz x24, css_parse_border_shorthand.done
    str w23, [x24, #8]    // mov [r15 + CE_BORDER_W], r14d
    b css_parse_border_shorthand.apply_sides
css_parse_border_shorthand.leg_clr:
    ldrb w14, [x19, #61]    // and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_HAS_BORDER
    and w14, w14, #0xfffffff7
    strb w14, [x19, #61]
    cbz x24, css_parse_border_shorthand.done
    str wzr, [x24, #8]    // mov dword [r15 + CE_BORDER_W], 0

css_parse_border_shorthand.apply_sides:
    cbz x24, css_parse_border_shorthand.done
    mov w3, #0
css_parse_border_shorthand.side_loop:
    cmp w3, #4
    b.hs css_parse_border_shorthand.done
    mov w8, #1
    lsl w8, w8, w3
    tst w4, w8
    b.eq css_parse_border_shorthand.side_next
    add x16, x24, x3, lsl #2    // mov [r15 + CE_BT_W + rcx*4], r14d
    str w23, [x16, #108]
    mov w2, #1
    lsl w2, w2, w3
    mov w1, w2
    lsl w1, w1, #4
    ldr w14, [x24, #140]    // or [r15 + CE_BDR_STYLE_MASK], esi
    orr w14, w14, w1
    str w14, [x24, #140]
    ldr w14, [x28, #28]
    cbz w14, css_parse_border_shorthand.s_clr_solid
    ldr w14, [x28, #32]
    cbz w14, css_parse_border_shorthand.s_clr_solid
    ldr w14, [x24, #140]    // or [r15 + CE_BDR_STYLE_MASK], edx
    orr w14, w14, w2
    str w14, [x24, #140]
    cbz w23, css_parse_border_shorthand.s_col
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    orr w14, w14, #0x8
    strb w14, [x19, #61]
    b css_parse_border_shorthand.s_col
css_parse_border_shorthand.s_clr_solid:
    mvn w2, w2
    ldr w14, [x24, #140]    // and [r15 + CE_BDR_STYLE_MASK], edx
    and w14, w14, w2
    str w14, [x24, #140]
css_parse_border_shorthand.s_col:
    mov w2, #1
    lsl w2, w2, w3
    lsl w2, w2, #8
    ldr w14, [x28, #36]
    cbz w14, css_parse_border_shorthand.s_col_def
    ldr w14, [x24, #140]    // or [r15 + CE_BDR_STYLE_MASK], edx
    orr w14, w14, w2
    str w14, [x24, #140]
    ldr w8, [x28, #40]
    add x16, x24, x3, lsl #2    // mov [r15 + CE_BT_COL + rcx*4], eax
    str w8, [x16, #124]
    b css_parse_border_shorthand.side_next
css_parse_border_shorthand.s_col_def:
    mvn w2, w2
    ldr w14, [x24, #140]    // and [r15 + CE_BDR_STYLE_MASK], edx
    and w14, w14, w2
    str w14, [x24, #140]
    ldr w8, [x19, #48]    // mov eax, [rbx + NODE_STYLE_FG]
    add x16, x24, x3, lsl #2    // mov [r15 + CE_BT_COL + rcx*4], eax
    str w8, [x16, #124]
css_parse_border_shorthand.side_next:
    add w3, w3, #1
    b css_parse_border_shorthand.side_loop

css_parse_border_shorthand.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

css_parse_4side_width:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24
    mov x19, x0
    mov x21, x1
    mov x22, x2
    cbz x19, css_parse_4side_width.done
    mov w23, #0
    mov w24, #0
css_parse_4side_width.loop:
    cmp w24, #4
    b.hs css_parse_4side_width.assign
css_parse_4side_width.ws:
    cmp x23, x22
    b.hs css_parse_4side_width.assign
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi css_parse_4side_width.tok
    add x23, x23, #1
    b css_parse_4side_width.ws
css_parse_4side_width.tok:
    mov x4, x23
css_parse_4side_width.scan:
    cmp x23, x22
    b.hs css_parse_4side_width.tend
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.ls css_parse_4side_width.tend
    add x23, x23, #1
    b css_parse_4side_width.scan
css_parse_4side_width.tend:
    add x0, x21, x4
    mov x1, x23
    sub x1, x1, x4
    call css_parse_bdr_width_tok
    cbz w2, css_parse_4side_width.done
    str w8, [x28, x24, lsl #2]
    add w24, w24, #1
    b css_parse_4side_width.loop
css_parse_4side_width.assign:
    cbz w24, css_parse_4side_width.done
    cmp w24, #1
    b.eq css_parse_4side_width.a1
    cmp w24, #2
    b.eq css_parse_4side_width.a2
    cmp w24, #3
    b.eq css_parse_4side_width.a3
    ldr w8, [x28]
    str w8, [x19, #108]    // mov [rbx + CE_BT_W], eax
    ldr w8, [x28, #4]
    str w8, [x19, #112]    // mov [rbx + CE_BR_W], eax
    ldr w8, [x28, #8]
    str w8, [x19, #116]    // mov [rbx + CE_BB_W], eax
    ldr w8, [x28, #12]
    str w8, [x19, #120]    // mov [rbx + CE_BL_W], eax
    b css_parse_4side_width.done
css_parse_4side_width.a1:
    ldr w8, [x28]
    str w8, [x19, #108]    // mov [rbx + CE_BT_W], eax
    str w8, [x19, #112]    // mov [rbx + CE_BR_W], eax
    str w8, [x19, #116]    // mov [rbx + CE_BB_W], eax
    str w8, [x19, #120]    // mov [rbx + CE_BL_W], eax
    str w8, [x19, #8]    // mov [rbx + CE_BORDER_W], eax
    b css_parse_4side_width.done
css_parse_4side_width.a2:
    ldr w8, [x28]
    str w8, [x19, #108]    // mov [rbx + CE_BT_W], eax
    str w8, [x19, #116]    // mov [rbx + CE_BB_W], eax
    ldr w8, [x28, #4]
    str w8, [x19, #112]    // mov [rbx + CE_BR_W], eax
    str w8, [x19, #120]    // mov [rbx + CE_BL_W], eax
    b css_parse_4side_width.done
css_parse_4side_width.a3:
    ldr w8, [x28]
    str w8, [x19, #108]    // mov [rbx + CE_BT_W], eax
    ldr w8, [x28, #4]
    str w8, [x19, #112]    // mov [rbx + CE_BR_W], eax
    str w8, [x19, #120]    // mov [rbx + CE_BL_W], eax
    ldr w8, [x28, #8]
    str w8, [x19, #116]    // mov [rbx + CE_BB_W], eax
css_parse_4side_width.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

css_parse_4side_style:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    str x0, [x28, #16]
    mov x19, x1
    mov x21, x2
    mov x22, x3
    cbz x19, css_parse_4side_style.done
    mov w23, #0
    mov w24, #0
css_parse_4side_style.loop:
    cmp w24, #4
    b.hs css_parse_4side_style.assign
css_parse_4side_style.ws:
    cmp x23, x22
    b.hs css_parse_4side_style.assign
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi css_parse_4side_style.tok
    add x23, x23, #1
    b css_parse_4side_style.ws
css_parse_4side_style.tok:
    mov x4, x23
css_parse_4side_style.scan:
    cmp x23, x22
    b.hs css_parse_4side_style.tend
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.ls css_parse_4side_style.tend
    add x23, x23, #1
    b css_parse_4side_style.scan
css_parse_4side_style.tend:
    add x0, x21, x4
    mov x1, x23
    sub x1, x1, x4
    call css_parse_bdr_style_tok
    cbz w2, css_parse_4side_style.done
    str w8, [x28, x24, lsl #2]
    add w24, w24, #1
    b css_parse_4side_style.loop
css_parse_4side_style.assign:
    cbz w24, css_parse_4side_style.done
    ldr w8, [x28]
    cmp w24, #1
    b.ne css_parse_4side_style.chk2
    mov w3, w8
    mov w2, w8
    mov w1, w8
    b css_parse_4side_style.apply
css_parse_4side_style.chk2:
    cmp w24, #2
    b.ne css_parse_4side_style.chk3
    ldr w3, [x28, #4]
    mov w2, w8
    mov w1, w3
    b css_parse_4side_style.apply
css_parse_4side_style.chk3:
    cmp w24, #3
    b.ne css_parse_4side_style.chk4
    ldr w3, [x28, #4]
    ldr w2, [x28, #8]
    mov w1, w3
    b css_parse_4side_style.apply
css_parse_4side_style.chk4:
    ldr w3, [x28, #4]
    ldr w2, [x28, #8]
    ldr w1, [x28, #12]
css_parse_4side_style.apply:
    ldr w4, [x19, #140]    // mov r8d, [rbx + CE_BDR_STYLE_MASK]
    and w4, w4, #0xfffffff0
    orr w4, w4, #0xf0
    cbz w8, css_parse_4side_style.st1
    orr w4, w4, #0x1
css_parse_4side_style.st1:
    cbz w3, css_parse_4side_style.st2
    orr w4, w4, #0x2
css_parse_4side_style.st2:
    cbz w2, css_parse_4side_style.st3
    orr w4, w4, #0x4
css_parse_4side_style.st3:
    cbz w1, css_parse_4side_style.st_wr
    orr w4, w4, #0x8
css_parse_4side_style.st_wr:
    str w4, [x19, #140]    // mov [rbx + CE_BDR_STYLE_MASK], r8d
    ldr x5, [x28, #16]
    tst w4, #0xf
    b.eq css_parse_4side_style.clr_flag
    ldrb w14, [x5, #61]    // or byte [r9 + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    orr w14, w14, #0x8
    strb w14, [x5, #61]
    b css_parse_4side_style.done
css_parse_4side_style.clr_flag:
    ldrb w14, [x5, #61]    // and byte [r9 + NODE_STYLE_FLAGS], ~SFLAG_HAS_BORDER
    and w14, w14, #0xfffffff7
    strb w14, [x5, #61]
css_parse_4side_style.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

css_parse_4side_color:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    str x0, [x28, #16]
    mov x19, x1
    mov x21, x2
    mov x22, x3
    mov w23, #0
    mov w24, #0
css_parse_4side_color.loop:
    cmp w24, #4
    b.hs css_parse_4side_color.assign
css_parse_4side_color.ws:
    cmp x23, x22
    b.hs css_parse_4side_color.assign
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi css_parse_4side_color.tok
    add x23, x23, #1
    b css_parse_4side_color.ws
css_parse_4side_color.tok:
    mov x4, x23
    mov w3, #0
css_parse_4side_color.scan:
    cmp x23, x22
    b.hs css_parse_4side_color.tend
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_4side_color.s_rp
    add w3, w3, #1
    b css_parse_4side_color.s_inc
css_parse_4side_color.s_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_4side_color.s_sp
    cbz w3, css_parse_4side_color.s_inc
    sub w3, w3, #1
    b css_parse_4side_color.s_inc
css_parse_4side_color.s_sp:
    cbnz w3, css_parse_4side_color.s_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_4side_color.tend
css_parse_4side_color.s_inc:
    add x23, x23, #1
    b css_parse_4side_color.scan
css_parse_4side_color.tend:
    add x0, x21, x4
    mov x1, x23
    sub x1, x1, x4
    add x2, x28, x24, lsl #2
    call css_parse_color
    cbz w8, css_parse_4side_color.done
    add w24, w24, #1
    b css_parse_4side_color.loop
css_parse_4side_color.assign:
    cbz w24, css_parse_4side_color.done
    ldr w8, [x28]
    ldr x5, [x28, #16]
    str w8, [x5, #64]    // mov [r9 + NODE_STYLE_BORDER_COL], eax
    cbz x19, css_parse_4side_color.done
    ldr w14, [x19, #140]    // or dword [rbx + CE_BDR_STYLE_MASK], 0x0F00
    orr w14, w14, #0xf00
    str w14, [x19, #140]
    cmp w24, #1
    b.eq css_parse_4side_color.c1
    cmp w24, #2
    b.eq css_parse_4side_color.c2
    cmp w24, #3
    b.eq css_parse_4side_color.c3
    str w8, [x19, #124]    // mov [rbx + CE_BT_COL], eax
    ldr w8, [x28, #4]
    str w8, [x19, #128]    // mov [rbx + CE_BR_COL], eax
    ldr w8, [x28, #8]
    str w8, [x19, #132]    // mov [rbx + CE_BB_COL], eax
    ldr w8, [x28, #12]
    str w8, [x19, #136]    // mov [rbx + CE_BL_COL], eax
    b css_parse_4side_color.done
css_parse_4side_color.c1:
    str w8, [x19, #124]    // mov [rbx + CE_BT_COL], eax
    str w8, [x19, #128]    // mov [rbx + CE_BR_COL], eax
    str w8, [x19, #132]    // mov [rbx + CE_BB_COL], eax
    str w8, [x19, #136]    // mov [rbx + CE_BL_COL], eax
    b css_parse_4side_color.done
css_parse_4side_color.c2:
    str w8, [x19, #124]    // mov [rbx + CE_BT_COL], eax
    str w8, [x19, #132]    // mov [rbx + CE_BB_COL], eax
    ldr w8, [x28, #4]
    str w8, [x19, #128]    // mov [rbx + CE_BR_COL], eax
    str w8, [x19, #136]    // mov [rbx + CE_BL_COL], eax
    b css_parse_4side_color.done
css_parse_4side_color.c3:
    str w8, [x19, #124]    // mov [rbx + CE_BT_COL], eax
    ldr w8, [x28, #4]
    str w8, [x19, #128]    // mov [rbx + CE_BR_COL], eax
    str w8, [x19, #136]    // mov [rbx + CE_BL_COL], eax
    ldr w8, [x28, #8]
    str w8, [x19, #132]    // mov [rbx + CE_BB_COL], eax
css_parse_4side_color.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_parse_gradient(rdi=tok_ptr, rsi=tok_len, rdx=ext_ptr, rcx=node_ptr) -> eax=1 ok/0 no
// Parses linear-gradient(...) and radial-gradient(...) into CE_GRAD_* & CEEF_GRAD_*.
// ============================================================================
css_parse_gradient:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // [rsp+0]=ext, [rsp+8]=node, [rsp+16]=is_radial,
// [rsp+20]=angle, [rsp+24]=col1, [rsp+28]=col2,
// [rsp+32]=col_cnt, [rsp+36]=tmp_col
    str x2, [x28]
    str x3, [x28, #8]
    mov w14, #180    // default top-to-bottom
    str w14, [x28, #20]
    str wzr, [x28, #32]
    mov x21, x0
    mov x22, x1
    cmp x22, #18
    b.lo css_parse_gradient.no
    add x16, x21, x22
    ldrb w14, [x16, #-1]
    cmp w14, #41
    b.ne css_parse_gradient.no

// Detect function prefix
    mov x0, x21
    adrp x1, cv_lin_grad_lp
    add x1, x1, :lo12:cv_lin_grad_lp
    mov w2, #16
    call str_casecmp
    cbz x8, css_parse_gradient.is_lin16
    mov x0, x21
    adrp x1, cv_rad_grad_lp
    add x1, x1, :lo12:cv_rad_grad_lp
    mov w2, #16
    call str_casecmp
    cbz x8, css_parse_gradient.is_rad16
    cmp x22, #28
    b.lo css_parse_gradient.no
    mov x0, x21
    adrp x1, cv_rep_lin_grad_lp
    add x1, x1, :lo12:cv_rep_lin_grad_lp
    mov w2, #26
    call str_casecmp
    cbz x8, css_parse_gradient.is_lin26
    mov x0, x21
    adrp x1, cv_rep_rad_grad_lp
    add x1, x1, :lo12:cv_rep_rad_grad_lp
    mov w2, #26
    call str_casecmp
    cbz x8, css_parse_gradient.is_rad26
    b css_parse_gradient.no

css_parse_gradient.is_lin16:
    str wzr, [x28, #16]
    add x21, x21, #16
    sub x22, x22, #17
    b css_parse_gradient.parse_args
css_parse_gradient.is_rad16:
    mov w14, #1
    str w14, [x28, #16]
    add x21, x21, #16
    sub x22, x22, #17
    b css_parse_gradient.parse_args
css_parse_gradient.is_lin26:
    str wzr, [x28, #16]
    add x21, x21, #26
    sub x22, x22, #27
    b css_parse_gradient.parse_args
css_parse_gradient.is_rad26:
    mov w14, #1
    str w14, [x28, #16]
    add x21, x21, #26
    sub x22, x22, #27

css_parse_gradient.parse_args:
    mov w23, #0    // pos
    mov w24, #0    // arg_idx
css_parse_gradient.arg_loop:
    cmp x23, x22
    b.hs css_parse_gradient.commit
    mov x19, x23    // arg_start
    mov w3, #0    // paren depth
css_parse_gradient.arg_scan:
    cmp x23, x22
    b.hs css_parse_gradient.arg_end
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_gradient.as_rp
    add w3, w3, #1
    b css_parse_gradient.as_inc
css_parse_gradient.as_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_gradient.as_cm
    cbz w3, css_parse_gradient.as_inc
    sub w3, w3, #1
    b css_parse_gradient.as_inc
css_parse_gradient.as_cm:
    cbnz w3, css_parse_gradient.as_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_parse_gradient.arg_end
css_parse_gradient.as_inc:
    add x23, x23, #1
    b css_parse_gradient.arg_scan

css_parse_gradient.arg_end:
    add x0, x21, x19
    mov x1, x23
    sub x1, x1, x19
    cmp x23, x22
    b.hs css_parse_gradient.no_cinc
    add x23, x23, #1
css_parse_gradient.no_cinc:
    call trim_ws
    mov x4, x8    // aptr
    mov x5, x2    // alen
    cbz x5, css_parse_gradient.arg_next

// If first arg & linear-gradient, check for angle or "to ..."
    cbnz w24, css_parse_gradient.try_stop_col
    ldr w14, [x28, #16]
    cbnz w14, css_parse_gradient.try_stop_col
// Check "to "
    cmp x5, #4
    b.lo css_parse_gradient.chk_ang
    stp x5, x4, [x28, #-16]!
    mov x0, x4
    adrp x1, cv_to_sp
    add x1, x1, :lo12:cv_to_sp
    mov w2, #3
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbnz x8, css_parse_gradient.chk_ang
// Parse "to top/bottom/left/right"
    mov w8, #180
// Check substrings: right/left/top/bottom
    mov w3, #0    // bit0=top, bit1=right, bit2=bottom, bit3=left
    stp x5, x4, [x28, #-16]!
    str x3, [x28, #-8]!
    mov x0, x4
    mov x1, x5
    adrp x2, cv_top
    add x2, x2, :lo12:cv_top
    mov w3, #3
    call str_find_substr_ci
    ldp x3, x5, [x28], #16
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_gradient.to_r
    orr w3, w3, #0x1
css_parse_gradient.to_r:
    stp x5, x4, [x28, #-16]!
    str x3, [x28, #-8]!
    mov x0, x4
    mov x1, x5
    adrp x2, cv_right
    add x2, x2, :lo12:cv_right
    mov w3, #5
    call str_find_substr_ci
    ldp x3, x5, [x28], #16
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_gradient.to_b
    orr w3, w3, #0x2
css_parse_gradient.to_b:
    stp x5, x4, [x28, #-16]!
    str x3, [x28, #-8]!
    mov x0, x4
    mov x1, x5
    adrp x2, cv_bottom
    add x2, x2, :lo12:cv_bottom
    mov w3, #6
    call str_find_substr_ci
    ldp x3, x5, [x28], #16
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_gradient.to_l
    orr w3, w3, #0x4
css_parse_gradient.to_l:
    stp x5, x4, [x28, #-16]!
    str x3, [x28, #-8]!
    mov x0, x4
    mov x1, x5
    adrp x2, cv_left
    add x2, x2, :lo12:cv_left
    mov w3, #4
    call str_find_substr_ci
    ldp x3, x5, [x28], #16
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_gradient.to_map
    orr w3, w3, #0x8
css_parse_gradient.to_map:
    mov w8, #180
    cmp w3, #1
    b.eq css_parse_gradient.ang0
    cmp w3, #2
    b.eq css_parse_gradient.ang90
    cmp w3, #4
    b.eq css_parse_gradient.ang180
    cmp w3, #8
    b.eq css_parse_gradient.ang270
    cmp w3, #3    // top right
    b.eq css_parse_gradient.ang45
    cmp w3, #6    // bottom right
    b.eq css_parse_gradient.ang135
    cmp w3, #12    // bottom left
    b.eq css_parse_gradient.ang225
    cmp w3, #9    // top left
    b.eq css_parse_gradient.ang315
    b css_parse_gradient.store_ang
css_parse_gradient.ang0:
    mov w8, #0
    b css_parse_gradient.store_ang
css_parse_gradient.ang45:
    mov w8, #45
    b css_parse_gradient.store_ang
css_parse_gradient.ang90:
    mov w8, #90
    b css_parse_gradient.store_ang
css_parse_gradient.ang135:
    mov w8, #135
    b css_parse_gradient.store_ang
css_parse_gradient.ang180:
    mov w8, #180
    b css_parse_gradient.store_ang
css_parse_gradient.ang225:
    mov w8, #225
    b css_parse_gradient.store_ang
css_parse_gradient.ang270:
    mov w8, #270
    b css_parse_gradient.store_ang
css_parse_gradient.ang315:
    mov w8, #315
css_parse_gradient.store_ang:
    str w8, [x28, #20]
    b css_parse_gradient.arg_next

css_parse_gradient.chk_ang:
// Try angle (must consume entire arg and have a unit like deg/rad/turn/grad)
    stp x5, x4, [x28, #-16]!
    mov x0, x4
    mov x1, x5
    call _css_parse_angle_deg
    ldp x5, x4, [x28], #16
    cmp x8, x5
    b.ne css_parse_gradient.try_stop_col
// Ensure it ended with letter (not bare color/number)
    add x16, x4, x5
    ldrb w3, [x16, #-1]
    and w14, w3, #0xff
    cmp w14, #65
    b.lo css_parse_gradient.try_stop_col
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt16
    mov w8, #0x80000000
.Lt16:
// Normalize 0..359
    asr w2, w8, #31
    mov w3, #360
    mov w15, w3
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w2, #0
    b.pl css_parse_gradient.ang_pos
    add w2, w2, #360
css_parse_gradient.ang_pos:
    str w2, [x28, #20]
    b css_parse_gradient.arg_next

css_parse_gradient.try_stop_col:
// Extract color from stop (whole arg OR first token before stop position like "50%")
    stp x5, x4, [x28, #-16]!
    mov x0, x4
    mov x1, x5
    add x2, x28, #52
    call css_parse_color
    ldp x5, x4, [x28], #16
    cbnz w8, css_parse_gradient.got_stop_col
// Try first paren-balanced token of arg
    mov w3, #0
    mov w2, #0
css_parse_gradient.sc_tok:
    cmp x3, x5
    b.hs css_parse_gradient.arg_next
    ldrb w8, [x4, x3]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_gradient.sct_rp
    add w2, w2, #1
    b css_parse_gradient.sct_inc
css_parse_gradient.sct_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_gradient.sct_sp
    cbz w2, css_parse_gradient.sct_inc
    sub w2, w2, #1
    b css_parse_gradient.sct_inc
css_parse_gradient.sct_sp:
    cbnz w2, css_parse_gradient.sct_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_gradient.sct_try
css_parse_gradient.sct_inc:
    add x3, x3, #1
    b css_parse_gradient.sc_tok
css_parse_gradient.sct_try:
    mov x0, x4
    mov x1, x3
    add x2, x28, #36
    call css_parse_color
    cbz w8, css_parse_gradient.arg_next

css_parse_gradient.got_stop_col:
    ldr w8, [x28, #36]
    ldr w14, [x28, #32]
    cbnz w14, css_parse_gradient.set_col2
    str w8, [x28, #24]
css_parse_gradient.set_col2:
    str w8, [x28, #28]
    ldr w14, [x28, #32]
    add w14, w14, #1
    str w14, [x28, #32]

css_parse_gradient.arg_next:
    add w24, w24, #1
    b css_parse_gradient.arg_loop

css_parse_gradient.commit:
    ldr w14, [x28, #32]
    cbz w14, css_parse_gradient.no
    ldr x19, [x28]    // ext
    cbz x19, css_parse_gradient.ok_grad
    ldr w8, [x28, #24]
    str w8, [x19, #252]    // mov [rbx + CE_GRAD_COL1], eax
    ldr w8, [x28, #28]
    str w8, [x19, #256]    // mov [rbx + CE_GRAD_COL2], eax
    ldr w8, [x28, #20]
    str w8, [x19, #260]    // mov [rbx + CE_GRAD_ANGLE], eax
    ldrb w14, [x19, #251]    // and byte [rbx + CE_EXTRA_FLAGS], ~(CEEF_GRAD_LINEAR | CEEF_GRAD_RADIAL)
    and w14, w14, #0xffffff9f
    strb w14, [x19, #251]
    ldr w14, [x28, #16]
    cbnz w14, css_parse_gradient.set_rad_f
    ldrb w14, [x19, #251]    // or byte [rbx + CE_EXTRA_FLAGS], CEEF_GRAD_LINEAR
    orr w14, w14, #0x20
    strb w14, [x19, #251]
    b css_parse_gradient.ok_grad
css_parse_gradient.set_rad_f:
    ldrb w14, [x19, #251]    // or byte [rbx + CE_EXTRA_FLAGS], CEEF_GRAD_RADIAL
    orr w14, w14, #0x40
    strb w14, [x19, #251]
css_parse_gradient.ok_grad:
// Also set fallback bg color on node if not already colored
    ldr x3, [x28, #8]
    cbz x3, css_parse_gradient.ret1
    ldr w8, [x28, #24]
    str w8, [x3, #52]    // mov [rcx + NODE_STYLE_BG], eax
    ldrb w14, [x3, #61]    // or byte [rcx + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    orr w14, w14, #0x2
    strb w14, [x3, #61]
css_parse_gradient.ret1:
    mov w8, #1
    b css_parse_gradient.done
css_parse_gradient.no:
    mov w8, #0
css_parse_gradient.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: css_parse_background(rdi=node, rsi=ext, rdx=val, rcx=len, r8d=is_shorthand)
// Preserves strict CSS2.1 Acid2 multi-color rejection ("red pink") + url(data:...)
// AND parses CSS3/CSS4 linear-gradient() / radial-gradient()!
// ============================================================================
css_parse_background:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #216    // [rsp+0]=node, [rsp+8]=ext, [rsp+16]=is_shorthand
// [rsp+20]=col_cnt, [rsp+24]=col_val, [rsp+28]=has_none
// [rsp+32]=url_ptr, [rsp+40]=url_len, [rsp+44]=bg_flags
// [rsp+48]=pos_cnt, [rsp+52]=pos_x, [rsp+56]=pos_y,
// [rsp+60]=tmp, [rsp+64]=has_grad, [rsp+68]=seen_slash
// [rsp+72]=bg_size_w, [rsp+80..207]=sz_buf[128]
    str x0, [x28]
    str x1, [x28, #8]
    str w4, [x28, #16]
    str wzr, [x28, #20]
    str wzr, [x28, #24]
    str wzr, [x28, #28]
    str xzr, [x28, #32]
    str wzr, [x28, #40]
    str wzr, [x28, #44]
    str wzr, [x28, #48]
    str wzr, [x28, #52]
    str wzr, [x28, #56]
    str wzr, [x28, #64]
    str wzr, [x28, #68]
    str wzr, [x28, #72]

    mov x21, x2
    mov x22, x3

    cbnz w4, css_parse_background.shorthand
    mov x0, x21
    mov x1, x22
    add x2, x28, #60
    call css_parse_color
    cbz w8, css_parse_background.done
    ldr x19, [x28]
    ldr w8, [x28, #60]
    str w8, [x19, #52]    // mov [rbx + NODE_STYLE_BG], eax
    tst w8, #0xff000000
    b.eq css_parse_background.bc_trans
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    orr w14, w14, #0x2
    strb w14, [x19, #61]
    b css_parse_background.done
css_parse_background.bc_trans:
    ldrb w14, [x19, #61]    // and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_HAS_BG
    and w14, w14, #0xfffffffd
    strb w14, [x19, #61]
    b css_parse_background.done

css_parse_background.shorthand:
    mov w23, #0
css_parse_background.tok_loop:
    cmp x23, x22
    b.hs css_parse_background.commit
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.ls css_parse_background.ws_inc
    mov x24, x23
    mov w3, #0
css_parse_background.scan:
    cmp x23, x22
    b.hs css_parse_background.tend
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_background.s_rp
    add w3, w3, #1
    b css_parse_background.s_inc
css_parse_background.s_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_background.s_sp
    cbz w3, css_parse_background.s_inc
    sub w3, w3, #1
    b css_parse_background.s_inc
css_parse_background.s_sp:
    cbnz w3, css_parse_background.s_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_background.tend
css_parse_background.s_inc:
    add x23, x23, #1
    b css_parse_background.scan
css_parse_background.ws_inc:
    add x23, x23, #1
    b css_parse_background.tok_loop

css_parse_background.tend:
    mov x19, x23
    sub x19, x19, x24

// Check gradient
    add x0, x21, x24
    mov x1, x19
    ldr x2, [x28, #8]
    ldr x3, [x28]
    call css_parse_gradient
    cbz w8, css_parse_background.chk_url
    mov w14, #1
    str w14, [x28, #64]
    b css_parse_background.tok_loop

css_parse_background.chk_url:
    cmp x19, #5
    b.lo css_parse_background.chk_none
    add x0, x21, x24
    adrp x1, cv_url_lp
    add x1, x1, :lo12:cv_url_lp
    mov w2, #4
    call str_casecmp
    cbnz x8, css_parse_background.chk_none
    add x16, x21, x23
    ldrb w14, [x16, #-1]
    cmp w14, #41
    b.ne css_parse_background.done
    add x0, x21, x24
    add x0, x0, #4
    sub x1, x19, #5
    call trim_ws
    cmp x2, #2
    b.lo css_parse_background.url_st
    ldrb w14, [x8]
    bfi x3, x14, #0, #8
    and w14, w3, #0xff
    cmp w14, #34
    b.eq css_parse_background.url_unq
    and w14, w3, #0xff
    cmp w14, #39
    b.ne css_parse_background.url_st
css_parse_background.url_unq:
    add x16, x8, x2
    ldrb w14, [x16, #-1]
    and w15, w3, #0xff
    cmp w14, w15
    b.ne css_parse_background.url_st
    add x8, x8, #1
    sub x2, x2, #2
css_parse_background.url_st:
    str x8, [x28, #32]
    str w2, [x28, #40]
    b css_parse_background.tok_loop

css_parse_background.chk_none:
    add x0, x21, x24
    mov x1, x19
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    call str_eq_ci
    cbz w8, css_parse_background.chk_fixed
    mov w14, #1
    str w14, [x28, #28]
    b css_parse_background.tok_loop

css_parse_background.chk_fixed:
    add x0, x21, x24
    mov x1, x19
    adrp x2, cv_fixed
    add x2, x2, :lo12:cv_fixed
    mov w3, #5
    call str_eq_ci
    cbz w8, css_parse_background.chk_norep
    ldr w14, [x28, #44]    // or dword [rsp + 44], CEPM_BG_FIXED
    orr w14, w14, #0x100
    str w14, [x28, #44]
    b css_parse_background.tok_loop

css_parse_background.chk_norep:
    add x0, x21, x24
    mov x1, x19
    adrp x2, cv_no_repeat
    add x2, x2, :lo12:cv_no_repeat
    mov w3, #9
    call str_eq_ci
    cbz w8, css_parse_background.chk_col
    ldr w14, [x28, #44]    // or dword [rsp + 44], CEPM_BG_NOREPEAT
    orr w14, w14, #0x200
    str w14, [x28, #44]
    b css_parse_background.tok_loop

css_parse_background.chk_col:
    add x0, x21, x24
    mov x1, x19
    add x2, x28, #60
    call css_parse_color
    cbz w8, css_parse_background.chk_pos_len
// Strict CSS2.1: more than one color invalidates entire declaration!
    ldr w14, [x28, #20]
    cbnz w14, css_parse_background.done
    mov w14, #1
    str w14, [x28, #20]
    ldr w8, [x28, #60]
    str w8, [x28, #24]
    b css_parse_background.tok_loop

css_parse_background.chk_pos_len:
// Handle CSS3 background shorthand "/ <background-size>" (e.g. "0 50% / calc(100% - 20px) auto")
    cmp x19, #1
    b.ne css_parse_background.chk_bg_sz
    ldrb w14, [x21, x24]
    cmp w14, #47
    b.ne css_parse_background.chk_bg_sz
    mov w14, #1
    str w14, [x28, #68]
    b css_parse_background.tok_loop
css_parse_background.chk_bg_sz:
    ldr w14, [x28, #68]
    cmp w14, #1
    b.ne css_parse_background.chk_pos_px
    mov w14, #2
    str w14, [x28, #68]
// Expand var() in short background-size token into [rsp+80..207]
    add x0, x21, x24
    mov x1, x19
    add x2, x28, #80
    mov w3, #127
    call css_expand_vars
    add x0, x28, #80
    mov x1, x8
    call trim_ws
    mov x4, x8    // sz_ptr
    mov x5, x2    // sz_len
// Check "calc(100% - <len>)" -> store -<len_px> in bg_size_w
    cmp x5, #12
    b.lo css_parse_background.bgsz_plain
    mov x0, x4
    adrp x1, cv_calc_lp
    add x1, x1, :lo12:cv_calc_lp
    mov w2, #5
    stp x5, x4, [x28, #-16]!
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbnz x8, css_parse_background.bgsz_plain
// Scan inside calc(...) for '%' followed by '-'
    mov w3, #5
css_parse_background.bgsz_f_pct:
    cmp x3, x5
    b.hs css_parse_background.tok_loop
    ldrb w14, [x4, x3]
    cmp w14, #37
    b.eq css_parse_background.bgsz_f_min
    add x3, x3, #1
    b css_parse_background.bgsz_f_pct
css_parse_background.bgsz_f_min:
    add x3, x3, #1
css_parse_background.bgsz_fm_l:
    cmp x3, x5
    b.hs css_parse_background.tok_loop
    ldrb w8, [x4, x3]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_background.bgsz_fm_i
    and w14, w8, #0xff
    cmp w14, #45
    b.eq css_parse_background.bgsz_got_min
    b css_parse_background.tok_loop
css_parse_background.bgsz_fm_i:
    add x3, x3, #1
    b css_parse_background.bgsz_fm_l
css_parse_background.bgsz_got_min:
    add x3, x3, #1
// Trim trailing ')'
    mov x2, x5
    add x16, x4, x2
    ldrb w14, [x16, #-1]
    cmp w14, #41
    b.ne css_parse_background.bgsz_parse_sub
    sub x2, x2, #1
css_parse_background.bgsz_parse_sub:
    subs x2, x2, x3
    b.le css_parse_background.tok_loop
    add x0, x4, x3
    mov x1, x2
    call css_parse_strict_signed_px
    cbz w2, css_parse_background.tok_loop
    cmp w8, #1
    b.lt css_parse_background.tok_loop
    cmp w8, #512
    b.gt css_parse_background.tok_loop
    neg w8, w8
    str w8, [x28, #72]    // negative = inset from 100% width!
    b css_parse_background.tok_loop
css_parse_background.bgsz_plain:
    mov x0, x4
    mov x1, x5
    call css_parse_strict_signed_px
    cbz w2, css_parse_background.tok_loop
    cmp w8, #1
    b.lt css_parse_background.tok_loop
    cmp w8, #4096
    b.gt css_parse_background.tok_loop
    str w8, [x28, #72]    // positive = explicit bg width px!
    b css_parse_background.tok_loop

css_parse_background.chk_pos_px:
    ldr w14, [x28, #68]    // skip second bg-size token (e.g. "auto")
    cbnz w14, css_parse_background.tok_loop
    add x0, x21, x24
    mov x1, x19
    call css_parse_strict_signed_px
    cbz w2, css_parse_background.tok_loop
    ldr w3, [x28, #48]
    cmp w3, #2
    b.hs css_parse_background.tok_loop
    add x16, x28, x3, lsl #2
    str w8, [x16, #52]
    ldr w14, [x28, #48]
    add w14, w14, #1
    str w14, [x28, #48]
    b css_parse_background.tok_loop

css_parse_background.commit:
    ldr x19, [x28]
    ldr x24, [x28, #8]
// If gradient was parsed and no explicit solid color/none overrides it, preserve gradient
    ldr w14, [x28, #64]
    cbnz w14, css_parse_background.done
// Clear any prior gradient flags when background shorthand sets color/none/url
    cbz x24, css_parse_background.bg_col_chk
    ldr w14, [x28, #20]
    cbnz w14, css_parse_background.clr_grad
    ldr w8, [x28, #28]
    ldr w15, [x28, #40]
    orr w8, w8, w15
    cmp w8, #0
    b.eq css_parse_background.bg_col_chk
css_parse_background.clr_grad:
    ldrb w14, [x24, #251]    // and byte [r15 + CE_EXTRA_FLAGS], ~(CEEF_GRAD_LINEAR | CEEF_GRAD_RADIAL)
    and w14, w14, #0xffffff9f
    strb w14, [x24, #251]
css_parse_background.bg_col_chk:
// Non-shorthand background-image (is_shorthand == 2): preserve bg color & repeat/attach flags!
    ldr w14, [x28, #16]
    cmp w14, #2
    b.eq css_parse_background.bg_img_only
    ldr w14, [x28, #20]
    cbz w14, css_parse_background.bg_no_col
    ldr w8, [x28, #24]
    str w8, [x19, #52]    // mov [rbx + NODE_STYLE_BG], eax
    tst w8, #0xff000000
    b.eq css_parse_background.bg_clr_col
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    orr w14, w14, #0x2
    strb w14, [x19, #61]
    b css_parse_background.bg_img
css_parse_background.bg_no_col:
    ldr w8, [x28, #28]
    ldr w15, [x28, #40]
    orr w8, w8, w15
    cmp w8, #0
    b.eq css_parse_background.done
css_parse_background.bg_clr_col:
    ldrb w14, [x19, #61]    // and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_HAS_BG
    and w14, w14, #0xfffffffd
    strb w14, [x19, #61]
    str wzr, [x19, #52]    // mov dword [rbx + NODE_STYLE_BG], 0

css_parse_background.bg_img:
    cbz x24, css_parse_background.done
    ldr x8, [x28, #32]
    str x8, [x24, #144]    // mov [r15 + CE_BG_URL_PTR], rax
    ldr w8, [x28, #40]
    str w8, [x24, #152]    // mov [r15 + CE_BG_URL_LEN], eax
    ldr w14, [x24, #80]    // and dword [r15 + CE_POS_MASK], ~(CEPM_BG_FIXED | CEPM_BG_NOREPEAT)
    and w14, w14, #0xfffffcff
    str w14, [x24, #80]
    ldr w8, [x28, #44]
    ldr w14, [x24, #80]    // or [r15 + CE_POS_MASK], eax
    orr w14, w14, w8
    str w14, [x24, #80]
    ldr w8, [x28, #52]
    str w8, [x24, #156]    // mov [r15 + CE_BG_POS_X], eax
    ldr w8, [x28, #56]
    str w8, [x24, #160]    // mov [r15 + CE_BG_POS_Y], eax
    ldr w8, [x28, #72]
    str w8, [x24, #356]    // mov [r15 + CE_BG_SIZE_W], eax
    b css_parse_background.done

css_parse_background.bg_img_only:
    cbz x24, css_parse_background.done
    ldr x8, [x28, #32]
    str x8, [x24, #144]    // mov [r15 + CE_BG_URL_PTR], rax
    ldr w8, [x28, #40]
    str w8, [x24, #152]    // mov [r15 + CE_BG_URL_LEN], eax

css_parse_background.done:
    add x28, x28, #216
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _css_check_mono_family(rdi=val, rsi=len) -> eax = 1 if monospace, 0 no
// ============================================================================
_css_check_mono_family:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    adrp x2, cv_mono
    add x2, x2, :lo12:cv_mono
    mov w3, #4
    call str_find_substr_ci
    cmp x8, #0
    b.pl _css_check_mono_family.yes
    mov x0, x19
    mov x1, x21
    adrp x2, cv_consolas
    add x2, x2, :lo12:cv_consolas
    mov w3, #8
    call str_find_substr_ci
    cmp x8, #0
    b.pl _css_check_mono_family.yes
    mov x0, x19
    mov x1, x21
    adrp x2, cv_menlo
    add x2, x2, :lo12:cv_menlo
    mov w3, #5
    call str_find_substr_ci
    cmp x8, #0
    b.pl _css_check_mono_family.yes
    mov x0, x19
    mov x1, x21
    adrp x2, cv_courier
    add x2, x2, :lo12:cv_courier
    mov w3, #7
    call str_find_substr_ci
    cmp x8, #0
    b.pl _css_check_mono_family.yes
    mov w8, #0
    ldp x21, x19, [x28], #16
    return
_css_check_mono_family.yes:
    mov w8, #1
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: _css_check_serif_family(rdi=val, rsi=len) -> eax = 1 if serif, 0 no
// Detects serif font stacks (e.g. "DM Serif Display", Georgia, serif) while
// explicitly excluding "sans-serif" (checks char before "serif" != '-').
// ============================================================================
_css_check_serif_family:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
// Check "georgia"
    adrp x2, cv_georgia
    add x2, x2, :lo12:cv_georgia
    mov w3, #7
    call str_find_substr_ci
    cmp x8, #0
    b.pl _css_check_serif_family.syes
// Check "times"
    mov x0, x19
    mov x1, x21
    adrp x2, cv_times
    add x2, x2, :lo12:cv_times
    mov w3, #5
    call str_find_substr_ci
    cmp x8, #0
    b.pl _css_check_serif_family.syes
// Check "garamond"
    mov x0, x19
    mov x1, x21
    adrp x2, cv_garamond
    add x2, x2, :lo12:cv_garamond
    mov w3, #8
    call str_find_substr_ci
    cmp x8, #0
    b.pl _css_check_serif_family.syes
// Scan all occurrences of "serif" — accept if NOT preceded by '-' (sans-serif)
    mov w22, #0
_css_check_serif_family.sloop:
    cmp x22, x21
    b.hs _css_check_serif_family.sno
    add x0, x19, x22
    mov x1, x21
    sub x1, x1, x22
    adrp x2, cv_serif
    add x2, x2, :lo12:cv_serif
    mov w3, #5
    call str_find_substr_ci
    cmp x8, #0
    b.mi _css_check_serif_family.sno
    add x22, x22, x8    // absolute offset of "serif"
    cbz x22, _css_check_serif_family.syes
    add x16, x19, x22
    ldrb w14, [x16, #-1]
    cmp w14, #45
    b.ne _css_check_serif_family.syes
    add x22, x22, #5
    b _css_check_serif_family.sloop
_css_check_serif_family.sno:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
_css_check_serif_family.syes:
    mov w8, #1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_parse_font_shorthand(rdi=node, rsi=ext, rdx=val, rcx=len)
// ============================================================================
css_parse_font_shorthand:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x24, x1
    mov x21, x2
    mov x22, x3

    mov x0, x21
    mov x1, x22
    adrp x2, cv_inherit
    add x2, x2, :lo12:cv_inherit
    mov w3, #7
    call str_eq_ci
    cbz w8, css_parse_font_shorthand.chk_mono
    adrp x16, g_css_cur_parent
    ldr x8, [x16, :lo12:g_css_cur_parent]
    cbz x8, css_parse_font_shorthand.done
    ldrb w14, [x8, #57]    // mov cl, [rax + NODE_STYLE_WEIGHT]
    bfi x3, x14, #0, #8
    strb w3, [x19, #57]    // mov [rbx + NODE_STYLE_WEIGHT], cl
    ldrb w14, [x8, #58]    // mov cl, [rax + NODE_STYLE_ITALIC]
    bfi x3, x14, #0, #8
    strb w3, [x19, #58]    // mov [rbx + NODE_STYLE_ITALIC], cl
    ldrb w14, [x8, #60]    // mov cl, [rax + NODE_STYLE_SCALE]
    bfi x3, x14, #0, #8
    strb w3, [x19, #60]    // mov [rbx + NODE_STYLE_SCALE], cl
    adrp x16, g_css_cur_pext
    ldr x2, [x16, :lo12:g_css_cur_pext]
    cbz x2, css_parse_font_shorthand.done
    cbz x24, css_parse_font_shorthand.done
    ldr w8, [x2, #100]    // mov eax, [rdx + CE_FONT_SIZE]
    str w8, [x24, #100]    // mov [r15 + CE_FONT_SIZE], eax
    ldr w8, [x2, #104]    // mov eax, [rdx + CE_LINE_HEIGHT]
    str w8, [x24, #104]    // mov [r15 + CE_LINE_HEIGHT], eax
    ldr w8, [x2, #80]    // mov eax, [rdx + CE_POS_MASK]
    and w8, w8, #0x8000000    // and eax, CEPM_SERIF
    ldr w14, [x24, #80]    // and dword [r15 + CE_POS_MASK], ~CEPM_SERIF
    and w14, w14, #0xf7ffffff
    str w14, [x24, #80]
    ldr w14, [x24, #80]    // or [r15 + CE_POS_MASK], eax
    orr w14, w14, w8
    str w14, [x24, #80]
    b css_parse_font_shorthand.done

css_parse_font_shorthand.chk_mono:
    mov x0, x21
    mov x1, x22
    call _css_check_mono_family
    cbz w8, css_parse_font_shorthand.chk_serif_sh
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_MONO
    orr w14, w14, #0x10
    strb w14, [x19, #61]
    cbz x24, css_parse_font_shorthand.scan_init
    ldr w14, [x24, #80]    // and dword [r15 + CE_POS_MASK], ~CEPM_SERIF
    and w14, w14, #0xf7ffffff
    str w14, [x24, #80]
    b css_parse_font_shorthand.scan_init
css_parse_font_shorthand.chk_serif_sh:
    ldrb w14, [x19, #61]    // and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_MONO
    and w14, w14, #0xffffffef
    strb w14, [x19, #61]
    cbz x24, css_parse_font_shorthand.scan_init
    mov x0, x21
    mov x1, x22
    call _css_check_serif_family
    cbz w8, css_parse_font_shorthand.clr_serif_sh
    ldr w14, [x24, #80]    // or dword [r15 + CE_POS_MASK], CEPM_SERIF
    orr w14, w14, #0x8000000
    str w14, [x24, #80]
    b css_parse_font_shorthand.scan_init
css_parse_font_shorthand.clr_serif_sh:
    ldr w14, [x24, #80]    // and dword [r15 + CE_POS_MASK], ~CEPM_SERIF
    and w14, w14, #0xf7ffffff
    str w14, [x24, #80]

css_parse_font_shorthand.scan_init:
    mov w23, #0
css_parse_font_shorthand.tloop:
    cmp x23, x22
    b.hs css_parse_font_shorthand.done
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.ls css_parse_font_shorthand.tinc
    mov x4, x23
    mov w3, #0    // paren depth (keep clamp(...)/1.2 as one token!)
css_parse_font_shorthand.tscan:
    cmp x23, x22
    b.hs css_parse_font_shorthand.tend
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_font_shorthand.ts_rp
    add w3, w3, #1
    b css_parse_font_shorthand.ts_inc
css_parse_font_shorthand.ts_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_font_shorthand.ts_sp
    cbz w3, css_parse_font_shorthand.ts_inc
    sub w3, w3, #1
    b css_parse_font_shorthand.ts_inc
css_parse_font_shorthand.ts_sp:
    cbnz w3, css_parse_font_shorthand.ts_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_font_shorthand.tend
css_parse_font_shorthand.ts_inc:
    add x23, x23, #1
    b css_parse_font_shorthand.tscan
css_parse_font_shorthand.tinc:
    add x23, x23, #1
    b css_parse_font_shorthand.tloop
css_parse_font_shorthand.tend:
    mov x5, x23
    sub x5, x5, x4

    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_bold
    add x2, x2, :lo12:cv_bold
    mov w3, #4
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_parse_font_shorthand.chk_it
    mov w14, #1    // mov byte [rbx + NODE_STYLE_WEIGHT], 1
    strb w14, [x19, #57]
    cbz x24, css_parse_font_shorthand.tloop
    mov w14, #700    // mov dword [r15 + CE_FONT_WEIGHT], 700
    str w14, [x24, #304]
    b css_parse_font_shorthand.tloop
css_parse_font_shorthand.chk_it:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_italic
    add x2, x2, :lo12:cv_italic
    mov w3, #6
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_parse_font_shorthand.chk_num_wt
    mov w14, #1    // mov byte [rbx + NODE_STYLE_ITALIC], 1
    strb w14, [x19, #58]
    b css_parse_font_shorthand.tloop

css_parse_font_shorthand.chk_num_wt:
// Recognize numeric font-weight tokens (100..900) in font shorthand!
    cmp x5, #3
    b.ne css_parse_font_shorthand.chk_sz
    ldrb w8, [x21, x4]
    and w14, w8, #0xff
    cmp w14, #49
    b.lo css_parse_font_shorthand.chk_sz
    and w14, w8, #0xff
    cmp w14, #57
    b.hi css_parse_font_shorthand.chk_sz
    add x16, x21, x4
    ldrb w14, [x16, #1]
    cmp w14, #48
    b.ne css_parse_font_shorthand.chk_sz
    add x16, x21, x4
    ldrb w14, [x16, #2]
    cmp w14, #48
    b.ne css_parse_font_shorthand.chk_sz
    sub w8, w8, #48
    mov w13, #100
    mul w8, w8, w13
    cbz x24, css_parse_font_shorthand.cnw_b
    str w8, [x24, #304]    // mov [r15 + CE_FONT_WEIGHT], eax
css_parse_font_shorthand.cnw_b:
    cmp w8, #600
    b.lt css_parse_font_shorthand.cnw_norm
    mov w14, #1    // mov byte [rbx + NODE_STYLE_WEIGHT], 1
    strb w14, [x19, #57]
    b css_parse_font_shorthand.tloop
css_parse_font_shorthand.cnw_norm:
    strb wzr, [x19, #57]    // mov byte [rbx + NODE_STYLE_WEIGHT], 0
    b css_parse_font_shorthand.tloop

css_parse_font_shorthand.chk_sz:
    ldrb w8, [x21, x4]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq css_parse_font_shorthand.is_sz
    and w14, w8, #0xff
    cmp w14, #48
    b.lo css_parse_font_shorthand.chk_math_sz
    and w14, w8, #0xff
    cmp w14, #57
    b.ls css_parse_font_shorthand.is_sz
css_parse_font_shorthand.chk_math_sz:
// Accept clamp(...)/min(...)/max(...)/calc(...) font sizes!
    orr w14, w8, #0x20
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #99
    b.eq css_parse_font_shorthand.is_sz
    and w14, w8, #0xff
    cmp w14, #109
    b.ne css_parse_font_shorthand.tloop
css_parse_font_shorthand.is_sz:
// Find top-level '/' (outside parentheses!) for font-size/line-height
    add x2, x21, x4
    mov w3, #0
    mov w1, #0    // paren depth
css_parse_font_shorthand.find_sl:
    cmp x3, x5
    b.hs css_parse_font_shorthand.no_sl
    ldrb w8, [x2, x3]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_font_shorthand.fsl_rp
    add w1, w1, #1
    b css_parse_font_shorthand.fsl_n
css_parse_font_shorthand.fsl_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_font_shorthand.fsl_sl
    cbz w1, css_parse_font_shorthand.fsl_n
    sub w1, w1, #1
    b css_parse_font_shorthand.fsl_n
css_parse_font_shorthand.fsl_sl:
    cbnz w1, css_parse_font_shorthand.fsl_n
    and w14, w8, #0xff
    cmp w14, #47
    b.eq css_parse_font_shorthand.has_sl
css_parse_font_shorthand.fsl_n:
    add x3, x3, #1
    b css_parse_font_shorthand.find_sl
css_parse_font_shorthand.no_sl:
    add x0, x21, x4
    mov x1, x5
    call css_parse_strict_signed_px
    cbz w2, css_parse_font_shorthand.tloop
    cmp w8, #1
    b.lt css_parse_font_shorthand.tloop
    cmp w8, #512
    b.le css_parse_font_shorthand.fs_ok1
    mov w8, #512
css_parse_font_shorthand.fs_ok1:
    cbz x24, css_parse_font_shorthand.done
    str w8, [x24, #100]    // mov [r15 + CE_FONT_SIZE], eax
    ldr w14, [x24, #80]    // or dword [r15 + CE_POS_MASK], CEPM_FS_SET
    orr w14, w14, #0x400000
    str w14, [x24, #80]
    cmp w8, #22
    b.ge css_parse_font_shorthand.fs_s2
    mov w14, #1    // mov byte [rbx + NODE_STYLE_SCALE], 1
    strb w14, [x19, #60]
    b css_parse_font_shorthand.chk_sp_slash
css_parse_font_shorthand.fs_s2:
    mov w14, #2    // mov byte [rbx + NODE_STYLE_SCALE], 2
    strb w14, [x19, #60]
css_parse_font_shorthand.chk_sp_slash:
// Handle CSS font shorthand with spaces around '/': e.g. "500 5.4rem / 1.2 Georgia"
    mov x3, x23
css_parse_font_shorthand.cssl_ws1:
    cmp x3, x22
    b.hs css_parse_font_shorthand.done
    ldrb w14, [x21, x3]
    cmp w14, #32
    b.hi css_parse_font_shorthand.cssl_c1
    add x3, x3, #1
    b css_parse_font_shorthand.cssl_ws1
css_parse_font_shorthand.cssl_c1:
    ldrb w14, [x21, x3]
    cmp w14, #47
    b.ne css_parse_font_shorthand.done
    add x3, x3, #1
css_parse_font_shorthand.cssl_ws2:
    cmp x3, x22
    b.hs css_parse_font_shorthand.done
    ldrb w14, [x21, x3]
    cmp w14, #32
    b.hi css_parse_font_shorthand.cssl_t
    add x3, x3, #1
    b css_parse_font_shorthand.cssl_ws2
css_parse_font_shorthand.cssl_t:
    mov x4, x3
    mov w2, #0    // paren depth (keep calc(1.5 * 1.8rem) as one token!)
css_parse_font_shorthand.cssl_te:
    cmp x3, x22
    b.hs css_parse_font_shorthand.cssl_go
    ldrb w8, [x21, x3]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_font_shorthand.cssl_rp
    add w2, w2, #1
    b css_parse_font_shorthand.cssl_ti
css_parse_font_shorthand.cssl_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_font_shorthand.cssl_sp
    cbz w2, css_parse_font_shorthand.cssl_ti
    sub w2, w2, #1
    b css_parse_font_shorthand.cssl_ti
css_parse_font_shorthand.cssl_sp:
    cbnz w2, css_parse_font_shorthand.cssl_ti
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_font_shorthand.cssl_go
css_parse_font_shorthand.cssl_ti:
    add x3, x3, #1
    b css_parse_font_shorthand.cssl_te
css_parse_font_shorthand.cssl_go:
    add x0, x21, x4
    mov x1, x3
    sub x1, x1, x4
    b css_parse_font_shorthand.parse_lh_span

css_parse_font_shorthand.has_sl:
    stp x5, x4, [x28, #-16]!
    str x3, [x28, #-8]!
    add x0, x21, x4
    mov x1, x3
    call css_parse_strict_signed_px
    ldp x3, x5, [x28], #16
    ldr x4, [x28], #8
    cbz w2, css_parse_font_shorthand.tloop
    cmp w8, #1
    b.lt css_parse_font_shorthand.tloop
    cmp w8, #512
    b.le css_parse_font_shorthand.fs_ok2
    mov w8, #512
css_parse_font_shorthand.fs_ok2:
    cbz x24, css_parse_font_shorthand.done
    str w8, [x24, #100]    // mov [r15 + CE_FONT_SIZE], eax
    ldr w14, [x24, #80]    // or dword [r15 + CE_POS_MASK], CEPM_FS_SET
    orr w14, w14, #0x400000
    str w14, [x24, #80]
    cmp w8, #22
    b.ge css_parse_font_shorthand.fs2_s2
    mov w14, #1    // mov byte [rbx + NODE_STYLE_SCALE], 1
    strb w14, [x19, #60]
    b css_parse_font_shorthand.parse_lh
css_parse_font_shorthand.fs2_s2:
    mov w14, #2    // mov byte [rbx + NODE_STYLE_SCALE], 2
    strb w14, [x19, #60]

css_parse_font_shorthand.parse_lh:
    add x0, x21, x4
    add x0, x0, x3
    add x0, x0, #1
    mov x1, x5
    sub x1, x1, x3
    sub x1, x1, #1
css_parse_font_shorthand.parse_lh_span:
// Try strict length / calc(...) first (e.g. "calc(1.5 * 1.8rem)"), then unitless multiplier!
    stp x1, x0, [x28, #-16]!
    call css_parse_strict_signed_px
    ldp x1, x0, [x28], #16
    cbnz w2, css_parse_font_shorthand.lh_px
    call css_parse_atom_len_ex
    cmp w2, #1
    b.eq css_parse_font_shorthand.lh_px
    cmp w2, #3
    b.ne css_parse_font_shorthand.done
    ldr w3, [x24, #100]    // mov ecx, [r15 + CE_FONT_SIZE]
    mul x8, x3, x8
    add x8, x8, #500
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
css_parse_font_shorthand.lh_px:
    cmp w8, #1
    b.lt css_parse_font_shorthand.done
    cmp w8, #512
    b.le css_parse_font_shorthand.lh_st
    mov w8, #512
css_parse_font_shorthand.lh_st:
    str w8, [x24, #104]    // mov [r15 + CE_LINE_HEIGHT], eax
    ldr w14, [x24, #80]    // or dword [r15 + CE_POS_MASK], CEPM_LH_SET
    orr w14, w14, #0x200000
    str w14, [x24, #80]

css_parse_font_shorthand.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// css_parse_inline_prop(rdi=node_ptr, rsi=prop_ptr, rdx=prop_len, rcx=val_ptr, r8=val_len)
// Full CSS2.1/CSS3/CSS4 property dispatcher.
// ============================================================================
css_parse_inline_prop:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #600    // [rsp..23]=tmp, [rsp+24]=saved_node_ptr, [rsp+32..543]=var_buf[512], [rsp+544..599]=scratch
    mov x19, x0    // node_ptr
    adrp x16, g_css_cur_node_ptr
    ldr x8, [x16, :lo12:g_css_cur_node_ptr]
    str x8, [x28, #24]
    adrp x16, g_css_cur_node_ptr
    str x19, [x16, :lo12:g_css_cur_node_ptr]

// Trim prop
    mov x0, x1
    mov x1, x2
    stp x4, x3, [x28, #-16]!
    call trim_ws
    mov x21, x8    // prop_ptr
    mov x22, x2    // prop_len
    ldp x4, x3, [x28], #16

// Trim val & strictly validate !important (reject "! error"!)
    mov x0, x3
    mov x1, x4
    call strip_important_strict
    cmn w3, #1
    b.eq css_parse_inline_prop.done
    mov x23, x8    // val_ptr
    mov x24, x2    // val_len

    cbz x22, css_parse_inline_prop.done
    cbz x24, css_parse_inline_prop.done

// CSS Custom Property definition: "--name: value"
// Store raw unexpanded token value (CSS Custom Properties §2.1) so out-of-order
// @layer / :root / scoped var() chains resolve lazily at usage time!
// Only expand eagerly when value self-references the exact same --name being defined.
    cmp x22, #3
    b.lo css_parse_inline_prop.chk_var_expand
    ldrb w14, [x21]
    cmp w14, #45
    b.ne css_parse_inline_prop.chk_var_expand
    ldrb w14, [x21, #1]
    cmp w14, #45
    b.ne css_parse_inline_prop.chk_var_expand
    cmp x24, #5
    b.lo css_parse_inline_prop.set_var_raw
    mov x0, x23
    mov x1, x24
    mov x2, x21
    mov x3, x22
    call str_find_substr_ci
    cmp x8, #0
    b.mi css_parse_inline_prop.set_var_raw
    mov x0, x23
    mov x1, x24
    add x2, x28, #32
    mov w3, #511
    call css_expand_vars
    cbz x8, css_parse_inline_prop.set_var_raw
    add x23, x28, #32
    mov x24, x8
css_parse_inline_prop.set_var_raw:
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov x3, x24
    call css_set_var
    b css_parse_inline_prop.done

css_parse_inline_prop.chk_var_expand:
    cmp x24, #5
    b.lo css_parse_inline_prop.after_var_expand
// Never truncate large data-URI declarations (>= 512 bytes) into the 512-byte stack var_buf
// (also preserves persistent CSS arena pointer for CE_BG_URL_PTR!)
    cmp x24, #512
    b.hs css_parse_inline_prop.after_var_expand
    mov x0, x23
    mov x1, x24
    adrp x2, cv_var_lp
    add x2, x2, :lo12:cv_var_lp
    mov w3, #4
    call str_find_substr_ci
    cmp x8, #0
    b.mi css_parse_inline_prop.after_var_expand
    mov x0, x23
    mov x1, x24
    add x2, x28, #32
    mov w3, #511
    call css_expand_vars
    add x23, x28, #32
    mov x24, x8
    mov x0, x23
    mov x1, x24
    call trim_ws
    mov x23, x8
    mov x24, x2
    cbz x24, css_parse_inline_prop.done
css_parse_inline_prop.after_var_expand:

// --- color ---
    mov x0, x21
    mov x1, x22
    adrp x2, cp_color
    add x2, x2, :lo12:cp_color
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_color

// --- background-color / background / background-image ---
    mov x0, x21
    mov x1, x22
    adrp x2, cp_bg_color
    add x2, x2, :lo12:cp_bg_color
    mov w3, #16
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_bg_col
    mov x0, x21
    mov x1, x22
    adrp x2, cp_bg
    add x2, x2, :lo12:cp_bg
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_bg
    mov x0, x21
    mov x1, x22
    adrp x2, cp_bg_image
    add x2, x2, :lo12:cp_bg_image
    mov w3, #16
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_bg_image
    mov x0, x21
    mov x1, x22
    adrp x2, cp_bg_repeat
    add x2, x2, :lo12:cp_bg_repeat
    mov w3, #17
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_bg_repeat
    mov x0, x21
    mov x1, x22
    adrp x2, cp_mask_image
    add x2, x2, :lo12:cp_mask_image
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_mask_image
    mov x0, x21
    mov x1, x22
    adrp x2, cp_webkit_mask_img
    add x2, x2, :lo12:cp_webkit_mask_img
    mov w3, #18
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_mask_image
    mov x0, x21
    mov x1, x22
    adrp x2, cp_mask
    add x2, x2, :lo12:cp_mask
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_mask_image
    mov x0, x21
    mov x1, x22
    adrp x2, cp_webkit_mask
    add x2, x2, :lo12:cp_webkit_mask
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_mask_image

// --- display ---
    mov x0, x21
    mov x1, x22
    adrp x2, cp_display
    add x2, x2, :lo12:cp_display
    mov w3, #7
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_display

// --- margin & logical margins ---
    mov x0, x21
    mov x1, x22
    adrp x2, cp_margin
    add x2, x2, :lo12:cp_margin
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_margin
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_top
    add x2, x2, :lo12:cp_m_top
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_top
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_bot
    add x2, x2, :lo12:cp_m_bot
    mov w3, #13
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_bot
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_left
    add x2, x2, :lo12:cp_m_left
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_left
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_right
    add x2, x2, :lo12:cp_m_right
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_right
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_inline
    add x2, x2, :lo12:cp_m_inline
    mov w3, #13
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_inline
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_inline_s
    add x2, x2, :lo12:cp_m_inline_s
    mov w3, #19
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_left
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_inline_e
    add x2, x2, :lo12:cp_m_inline_e
    mov w3, #17
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_right
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_block
    add x2, x2, :lo12:cp_m_block
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_block
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_block_s
    add x2, x2, :lo12:cp_m_block_s
    mov w3, #18
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_top
    mov x0, x21
    mov x1, x22
    adrp x2, cp_m_block_e
    add x2, x2, :lo12:cp_m_block_e
    mov w3, #16
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_m_bot

// --- padding & logical paddings ---
    mov x0, x21
    mov x1, x22
    adrp x2, cp_padding
    add x2, x2, :lo12:cp_padding
    mov w3, #7
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_padding
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_top
    add x2, x2, :lo12:cp_p_top
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_top
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_bot
    add x2, x2, :lo12:cp_p_bot
    mov w3, #14
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_bot
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_left
    add x2, x2, :lo12:cp_p_left
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_left
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_right
    add x2, x2, :lo12:cp_p_right
    mov w3, #13
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_right
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_inline
    add x2, x2, :lo12:cp_p_inline
    mov w3, #14
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_inline
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_inline_s
    add x2, x2, :lo12:cp_p_inline_s
    mov w3, #20
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_left
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_inline_e
    add x2, x2, :lo12:cp_p_inline_e
    mov w3, #18
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_right
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_block
    add x2, x2, :lo12:cp_p_block
    mov w3, #13
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_block
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_block_s
    add x2, x2, :lo12:cp_p_block_s
    mov w3, #19
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_top
    mov x0, x21
    mov x1, x22
    adrp x2, cp_p_block_e
    add x2, x2, :lo12:cp_p_block_e
    mov w3, #17
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_p_bot

// --- Typography ---
    mov x0, x21
    mov x1, x22
    adrp x2, cp_font
    add x2, x2, :lo12:cp_font
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_font
    mov x0, x21
    mov x1, x22
    adrp x2, cp_font_size
    add x2, x2, :lo12:cp_font_size
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_font_size
    mov x0, x21
    mov x1, x22
    adrp x2, cp_line_height
    add x2, x2, :lo12:cp_line_height
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_line_height
    mov x0, x21
    mov x1, x22
    adrp x2, cp_font_weight
    add x2, x2, :lo12:cp_font_weight
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_font_weight
    mov x0, x21
    mov x1, x22
    adrp x2, cp_font_style
    add x2, x2, :lo12:cp_font_style
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_font_style
    mov x0, x21
    mov x1, x22
    adrp x2, cp_font_family
    add x2, x2, :lo12:cp_font_family
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_font_family
    mov x0, x21
    mov x1, x22
    adrp x2, cp_text_align
    add x2, x2, :lo12:cp_text_align
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_text_align
    mov x0, x21
    mov x1, x22
    adrp x2, cp_text_dec
    add x2, x2, :lo12:cp_text_dec
    mov w3, #15
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_text_dec
    mov x0, x21
    mov x1, x22
    adrp x2, cp_text_dec_line
    add x2, x2, :lo12:cp_text_dec_line
    mov w3, #20
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_text_dec
    mov x0, x21
    mov x1, x22
    adrp x2, cp_text_transform
    add x2, x2, :lo12:cp_text_transform
    mov w3, #14
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_text_transform
    mov x0, x21
    mov x1, x22
    adrp x2, cp_text_overflow
    add x2, x2, :lo12:cp_text_overflow
    mov w3, #13
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_text_overflow
    mov x0, x21
    mov x1, x22
    adrp x2, cp_letter_spacing
    add x2, x2, :lo12:cp_letter_spacing
    mov w3, #14
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_letter_spacing

// --- Borders ---
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border
    add x2, x2, :lo12:cp_border
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_top
    add x2, x2, :lo12:cp_border_top
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_top
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_right
    add x2, x2, :lo12:cp_border_right
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_right
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_bot
    add x2, x2, :lo12:cp_border_bot
    mov w3, #13
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_bot
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_left
    add x2, x2, :lo12:cp_border_left
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_left
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_col
    add x2, x2, :lo12:cp_border_col
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_col
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_tc
    add x2, x2, :lo12:cp_border_tc
    mov w3, #16
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_tc
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_rc
    add x2, x2, :lo12:cp_border_rc
    mov w3, #18
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_rc
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_bc
    add x2, x2, :lo12:cp_border_bc
    mov w3, #19
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_bc
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_lc
    add x2, x2, :lo12:cp_border_lc
    mov w3, #17
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_lc
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_style
    add x2, x2, :lo12:cp_border_style
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_style
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_ts
    add x2, x2, :lo12:cp_border_ts
    mov w3, #16
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_ts
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_rs
    add x2, x2, :lo12:cp_border_rs
    mov w3, #18
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_rs
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_bs
    add x2, x2, :lo12:cp_border_bs
    mov w3, #19
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_bs
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_ls
    add x2, x2, :lo12:cp_border_ls
    mov w3, #17
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_ls
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_w
    add x2, x2, :lo12:cp_border_w
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_w
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_tw
    add x2, x2, :lo12:cp_border_tw
    mov w3, #16
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_tw
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_rw
    add x2, x2, :lo12:cp_border_rw
    mov w3, #18
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_rw
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_bw
    add x2, x2, :lo12:cp_border_bw
    mov w3, #19
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_bw
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_lw
    add x2, x2, :lo12:cp_border_lw
    mov w3, #17
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_lw
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_rad
    add x2, x2, :lo12:cp_border_rad
    mov w3, #13
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_rad
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_tl_rad
    add x2, x2, :lo12:cp_border_tl_rad
    mov w3, #22
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_rad_corner
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_tr_rad
    add x2, x2, :lo12:cp_border_tr_rad
    mov w3, #23
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_rad_corner
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_bl_rad
    add x2, x2, :lo12:cp_border_bl_rad
    mov w3, #25
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_rad_corner
    mov x0, x21
    mov x1, x22
    adrp x2, cp_border_br_rad
    add x2, x2, :lo12:cp_border_br_rad
    mov w3, #26
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_border_rad_corner

// --- Flexbox & Grid ---
    mov x0, x21
    mov x1, x22
    adrp x2, cp_flex_dir
    add x2, x2, :lo12:cp_flex_dir
    mov w3, #14
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_flex_dir
    mov x0, x21
    mov x1, x22
    adrp x2, cp_flex_flow
    add x2, x2, :lo12:cp_flex_flow
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_flex_flow
    mov x0, x21
    mov x1, x22
    adrp x2, cp_just_cont
    add x2, x2, :lo12:cp_just_cont
    mov w3, #15
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_just_cont
    mov x0, x21
    mov x1, x22
    adrp x2, cp_align_items
    add x2, x2, :lo12:cp_align_items
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_align_items
    mov x0, x21
    mov x1, x22
    adrp x2, cp_align_self
    add x2, x2, :lo12:cp_align_self
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_align_self
    mov x0, x21
    mov x1, x22
    adrp x2, cp_flex_wrap
    add x2, x2, :lo12:cp_flex_wrap
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_flex_wrap
    mov x0, x21
    mov x1, x22
    adrp x2, cp_flex_grow
    add x2, x2, :lo12:cp_flex_grow
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_flex_grow
    mov x0, x21
    mov x1, x22
    adrp x2, cp_flex_shrink
    add x2, x2, :lo12:cp_flex_shrink
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_flex_shrink
    mov x0, x21
    mov x1, x22
    adrp x2, cp_flex_basis
    add x2, x2, :lo12:cp_flex_basis
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_flex_basis
    mov x0, x21
    mov x1, x22
    adrp x2, cp_flex
    add x2, x2, :lo12:cp_flex
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_flex_short
    mov x0, x21
    mov x1, x22
    adrp x2, cp_order
    add x2, x2, :lo12:cp_order
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_order
    mov x0, x21
    mov x1, x22
    adrp x2, cp_gap
    add x2, x2, :lo12:cp_gap
    mov w3, #3
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_gap
    mov x0, x21
    mov x1, x22
    adrp x2, cp_col_gap
    add x2, x2, :lo12:cp_col_gap
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_col_gap
    mov x0, x21
    mov x1, x22
    adrp x2, cp_row_gap
    add x2, x2, :lo12:cp_row_gap
    mov w3, #7
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_row_gap
    mov x0, x21
    mov x1, x22
    adrp x2, cp_grid_cols
    add x2, x2, :lo12:cp_grid_cols
    mov w3, #21
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_grid_cols
    mov x0, x21
    mov x1, x22
    adrp x2, cp_grid_template
    add x2, x2, :lo12:cp_grid_template
    mov w3, #13
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_grid_template
    mov x0, x21
    mov x1, x22
    adrp x2, cp_grid_areas
    add x2, x2, :lo12:cp_grid_areas
    mov w3, #19
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_grid_areas
    mov x0, x21
    mov x1, x22
    adrp x2, cp_grid_area
    add x2, x2, :lo12:cp_grid_area
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_grid_area
    mov x0, x21
    mov x1, x22
    adrp x2, cp_grid_col
    add x2, x2, :lo12:cp_grid_col
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_grid_col_span
    mov x0, x21
    mov x1, x22
    adrp x2, cp_grid_row
    add x2, x2, :lo12:cp_grid_row
    mov w3, #8
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_grid_row_span

// --- Position, Inset, Clip, Overflow, Box Sizing ---
    mov x0, x21
    mov x1, x22
    adrp x2, cp_position
    add x2, x2, :lo12:cp_position
    mov w3, #8
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_position
    mov x0, x21
    mov x1, x22
    adrp x2, cp_top
    add x2, x2, :lo12:cp_top
    mov w3, #3
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_top
    mov x0, x21
    mov x1, x22
    adrp x2, cp_left
    add x2, x2, :lo12:cp_left
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_left
    mov x0, x21
    mov x1, x22
    adrp x2, cp_right
    add x2, x2, :lo12:cp_right
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_right
    mov x0, x21
    mov x1, x22
    adrp x2, cp_bottom
    add x2, x2, :lo12:cp_bottom
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_bottom
    mov x0, x21
    mov x1, x22
    adrp x2, cp_inset
    add x2, x2, :lo12:cp_inset
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_inset
    mov x0, x21
    mov x1, x22
    adrp x2, cp_inset_inline
    add x2, x2, :lo12:cp_inset_inline
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_inset_inline
    mov x0, x21
    mov x1, x22
    adrp x2, cp_inset_block
    add x2, x2, :lo12:cp_inset_block
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_inset_block
    mov x0, x21
    mov x1, x22
    adrp x2, cp_overflow
    add x2, x2, :lo12:cp_overflow
    mov w3, #8
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_overflow
    mov x0, x21
    mov x1, x22
    adrp x2, cp_overflow_x
    add x2, x2, :lo12:cp_overflow_x
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_overflow
    mov x0, x21
    mov x1, x22
    adrp x2, cp_overflow_y
    add x2, x2, :lo12:cp_overflow_y
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_overflow
    mov x0, x21
    mov x1, x22
    adrp x2, cp_clip
    add x2, x2, :lo12:cp_clip
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_clip
    mov x0, x21
    mov x1, x22
    adrp x2, cp_clip_path
    add x2, x2, :lo12:cp_clip_path
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_clip_path
    mov x0, x21
    mov x1, x22
    adrp x2, cp_visibility
    add x2, x2, :lo12:cp_visibility
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_visibility
    mov x0, x21
    mov x1, x22
    adrp x2, cp_white_space
    add x2, x2, :lo12:cp_white_space
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_white_space
    mov x0, x21
    mov x1, x22
    adrp x2, cp_list_style
    add x2, x2, :lo12:cp_list_style
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_list_style
    mov x0, x21
    mov x1, x22
    adrp x2, cp_list_style_type
    add x2, x2, :lo12:cp_list_style_type
    mov w3, #15
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_list_style
    mov x0, x21
    mov x1, x22
    adrp x2, cp_width
    add x2, x2, :lo12:cp_width
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_width
    mov x0, x21
    mov x1, x22
    adrp x2, cp_inline_size
    add x2, x2, :lo12:cp_inline_size
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_width
    mov x0, x21
    mov x1, x22
    adrp x2, cp_min_width
    add x2, x2, :lo12:cp_min_width
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_min_width
    mov x0, x21
    mov x1, x22
    adrp x2, cp_max_width
    add x2, x2, :lo12:cp_max_width
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_max_width
    mov x0, x21
    mov x1, x22
    adrp x2, cp_height
    add x2, x2, :lo12:cp_height
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_height
    mov x0, x21
    mov x1, x22
    adrp x2, cp_block_size
    add x2, x2, :lo12:cp_block_size
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_height
    mov x0, x21
    mov x1, x22
    adrp x2, cp_min_height
    add x2, x2, :lo12:cp_min_height
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_min_height
    mov x0, x21
    mov x1, x22
    adrp x2, cp_max_height
    add x2, x2, :lo12:cp_max_height
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_max_height
    mov x0, x21
    mov x1, x22
    adrp x2, cp_z_index
    add x2, x2, :lo12:cp_z_index
    mov w3, #7
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_z_index
    mov x0, x21
    mov x1, x22
    adrp x2, cp_opacity
    add x2, x2, :lo12:cp_opacity
    mov w3, #7
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_opacity
    mov x0, x21
    mov x1, x22
    adrp x2, cp_box_shadow
    add x2, x2, :lo12:cp_box_shadow
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_box_shadow
    mov x0, x21
    mov x1, x22
    adrp x2, cp_box_sizing
    add x2, x2, :lo12:cp_box_sizing
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_box_sizing
    mov x0, x21
    mov x1, x22
    adrp x2, cp_transform
    add x2, x2, :lo12:cp_transform
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_transform
    mov x0, x21
    mov x1, x22
    adrp x2, cp_float
    add x2, x2, :lo12:cp_float
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_float
    mov x0, x21
    mov x1, x22
    adrp x2, cp_clear
    add x2, x2, :lo12:cp_clear
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.do_clear
    b css_parse_inline_prop.done

// ---- Property Handlers ----
css_parse_inline_prop.do_color:
// CSS Color 4: color: inherit / unset / currentColor inherits parent's foreground!
    mov x0, x23
    mov x1, x24
    adrp x2, cv_inherit
    add x2, x2, :lo12:cv_inherit
    mov w3, #7
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.col_inherit
    mov x0, x23
    mov x1, x24
    adrp x2, cv_unset
    add x2, x2, :lo12:cv_unset
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.col_inherit
    mov x0, x23
    mov x1, x24
    adrp x2, cv_currentcolor
    add x2, x2, :lo12:cv_currentcolor
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.col_inherit
    mov x0, x23
    mov x1, x24
    mov x2, x28
    call css_parse_color
    cbz w8, css_parse_inline_prop.done
    ldr w8, [x28]
    str w8, [x19, #48]    // mov [rbx + NODE_STYLE_FG], eax
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_FG
    orr w14, w14, #0x1
    strb w14, [x19, #61]
    b css_parse_inline_prop.done
css_parse_inline_prop.col_inherit:
    adrp x16, g_css_cur_parent
    ldr x8, [x16, :lo12:g_css_cur_parent]
    cbz x8, css_parse_inline_prop.col_inh_def
    ldr w8, [x8, #48]    // mov eax, [rax + NODE_STYLE_FG]
    b css_parse_inline_prop.col_inh_set
css_parse_inline_prop.col_inh_def:
    movz w8, #0x2328
    movk w8, #0xff1f, lsl #16
css_parse_inline_prop.col_inh_set:
    str w8, [x19, #48]    // mov [rbx + NODE_STYLE_FG], eax
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_FG
    orr w14, w14, #0x1
    strb w14, [x19, #61]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_mask_image:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
// Check "none"
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.mi_find_url
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_HAS_MASK
    and w14, w14, #0xfbffffff
    str w14, [x4, #80]
    str xzr, [x4, #320]    // mov qword [r8 + CE_MASK_URL_PTR], 0
    str wzr, [x4, #328]    // mov dword [r8 + CE_MASK_URL_LEN], 0
    str wzr, [x4, #332]    // mov dword [r8 + CE_MASK_IMG_IDX], 0
    b css_parse_inline_prop.done
css_parse_inline_prop.mi_find_url:
// Locate "url(" anywhere inside mask / mask-image / -webkit-mask-image value
    str x4, [x28, #-8]!
    mov x0, x23
    mov x1, x24
    adrp x2, cv_url_lp
    add x2, x2, :lo12:cv_url_lp
    mov w3, #4
    call str_find_substr_ci
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_inline_prop.done
    add x5, x23, x8    // start after "url("
    add x5, x5, #4
    mov x9, x24
    sub x9, x9, x8
    sub x9, x9, #4    // remaining length
// Trim leading ws
css_parse_inline_prop.mi_lws:
    cmp x9, #0
    b.le css_parse_inline_prop.done
    ldrb w14, [x5]
    cmp w14, #32
    b.hi css_parse_inline_prop.mi_chk_q
    add x5, x5, #1
    sub x9, x9, #1
    b css_parse_inline_prop.mi_lws
css_parse_inline_prop.mi_chk_q:
    ldrb w3, [x5]
    and w14, w3, #0xff
    cmp w14, #34
    b.eq css_parse_inline_prop.mi_quoted
    and w14, w3, #0xff
    cmp w14, #39
    b.eq css_parse_inline_prop.mi_quoted
// Unquoted URL: scan until ')' (respecting balanced parens just in case)
    mov w10, #0
css_parse_inline_prop.mi_unq:
    cmp x10, x9
    b.hs css_parse_inline_prop.mi_trim_end
    ldrb w14, [x5, x10]
    cmp w14, #41
    b.eq css_parse_inline_prop.mi_trim_end
    add x10, x10, #1
    b css_parse_inline_prop.mi_unq
css_parse_inline_prop.mi_quoted:
    add x5, x5, #1
    sub x9, x9, #1
    mov w10, #0
css_parse_inline_prop.mi_qscan:
    cmp x10, x9
    b.hs css_parse_inline_prop.mi_trim_end
    ldrb w8, [x5, x10]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_parse_inline_prop.mi_qchk
    add x2, x10, #1
    cmp x2, x9
    b.hs css_parse_inline_prop.mi_trim_end
    add x10, x10, #2
    b css_parse_inline_prop.mi_qscan
css_parse_inline_prop.mi_qchk:
    and w14, w8, #0xff
    and w15, w3, #0xff
    cmp w14, w15
    b.eq css_parse_inline_prop.mi_trim_end
    add x10, x10, #1
    b css_parse_inline_prop.mi_qscan
css_parse_inline_prop.mi_trim_end:
// Trim trailing whitespace from [r9 .. r9 + r11)
css_parse_inline_prop.mi_rws:
    cmp x10, #0
    b.le css_parse_inline_prop.done
    add x16, x5, x10
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi css_parse_inline_prop.mi_have_url
    sub x10, x10, #1
    b css_parse_inline_prop.mi_rws
css_parse_inline_prop.mi_have_url:
// If r9 is inside the stack var_buf [rsp .. rsp+1024), copy to persistent g_mask_url_pool!
    mov x8, x5
    sub x8, x8, x28
    cmp x8, #1024
    b.hs css_parse_inline_prop.mi_store_ptr
    adrp x16, g_mask_url_pos
    ldr w8, [x16, :lo12:g_mask_url_pos]
    add x3, x8, x10
    add x3, x3, #1
    cmp x3, #65536
    b.hi css_parse_inline_prop.done
    adrp x0, g_mask_url_pool
    add x0, x0, :lo12:g_mask_url_pool
    add x0, x0, x8
    stp x4, x0, [x28, #-16]!
    str x10, [x28, #-8]!
    mov x1, x5
    mov x2, x10
    call mem_copy
    ldp x10, x4, [x28], #16
    ldr x5, [x28], #8
    strb wzr, [x5, x10]
    adrp x16, g_mask_url_pos
    ldr w8, [x16, :lo12:g_mask_url_pos]
    add w8, w8, w10
    add w8, w8, #1
    adrp x16, g_mask_url_pos
    str w8, [x16, :lo12:g_mask_url_pos]
css_parse_inline_prop.mi_store_ptr:
    str x5, [x4, #320]    // mov [r8 + CE_MASK_URL_PTR], r9
    str w10, [x4, #328]    // mov [r8 + CE_MASK_URL_LEN], r11d
    str wzr, [x4, #332]    // mov dword [r8 + CE_MASK_IMG_IDX], 0
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_HAS_MASK
    orr w14, w14, #0x4000000
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_bg_col:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    mov w4, #0
    call css_parse_background
    b css_parse_inline_prop.done

css_parse_inline_prop.do_bg:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    mov w4, #1
    call css_parse_background
    b css_parse_inline_prop.done

css_parse_inline_prop.do_bg_image:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    mov w4, #2
    call css_parse_background
    b css_parse_inline_prop.done

css_parse_inline_prop.do_bg_repeat:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_no_repeat
    add x2, x2, :lo12:cv_no_repeat
    mov w3, #9
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.dbr_clr
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_BG_NOREPEAT
    orr w14, w14, #0x200
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.dbr_clr:
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BG_NOREPEAT
    and w14, w14, #0xfffffdff
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_display:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    call str_eq_ci
    cbz w8, css_parse_inline_prop.d_blk
    strb wzr, [x19, #56]    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_NONE
    b css_parse_inline_prop.done
css_parse_inline_prop.d_blk:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_block
    add x2, x2, :lo12:cv_block
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_blk
    mov x0, x23
    mov x1, x24
    adrp x2, cv_list_item
    add x2, x2, :lo12:cv_list_item
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_blk
    mov x0, x23
    mov x1, x24
    adrp x2, cv_table
    add x2, x2, :lo12:cv_table
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_table
    mov x0, x23
    mov x1, x24
    adrp x2, cv_table_row
    add x2, x2, :lo12:cv_table_row
    mov w3, #9
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_table_row
    mov x0, x23
    mov x1, x24
    adrp x2, cv_table_cell
    add x2, x2, :lo12:cv_table_cell
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_table_cell
    mov x0, x23
    mov x1, x24
    adrp x2, cv_flex
    add x2, x2, :lo12:cv_flex
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_flex
    mov x0, x23
    mov x1, x24
    adrp x2, cv_inline_flex
    add x2, x2, :lo12:cv_inline_flex
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_inline_flex
    mov x0, x23
    mov x1, x24
    adrp x2, cv_grid
    add x2, x2, :lo12:cv_grid
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_grid
    mov x0, x23
    mov x1, x24
    adrp x2, cv_inline_grid
    add x2, x2, :lo12:cv_inline_grid
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_grid
    mov x0, x23
    mov x1, x24
    adrp x2, cv_contents
    add x2, x2, :lo12:cv_contents
    mov w3, #8
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.set_contents
    mov x0, x23
    mov x1, x24
    adrp x2, cv_inline
    add x2, x2, :lo12:cv_inline
    mov w3, #6
    call str_eq_ci
    cbz w8, css_parse_inline_prop.d_ib
    mov w14, #2    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    strb w14, [x19, #56]
    b css_parse_inline_prop.done
css_parse_inline_prop.d_ib:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_inline_block
    add x2, x2, :lo12:cv_inline_block
    mov w3, #12
    call str_eq_ci
    cbz w8, css_parse_inline_prop.done
    mov w14, #3    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    strb w14, [x19, #56]
    b css_parse_inline_prop.done
css_parse_inline_prop.set_table:
    mov w14, #6    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_TABLE
    strb w14, [x19, #56]
    b css_parse_inline_prop.done
css_parse_inline_prop.set_table_row:
    mov w14, #7    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_TABLE_ROW
    strb w14, [x19, #56]
    b css_parse_inline_prop.done
css_parse_inline_prop.set_table_cell:
    mov w14, #8    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_TABLE_CELL
    strb w14, [x19, #56]
    b css_parse_inline_prop.done
css_parse_inline_prop.set_flex:
    mov w14, #4    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_FLEX
    strb w14, [x19, #56]
    b css_parse_inline_prop.done
css_parse_inline_prop.set_inline_flex:
    mov w14, #9    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_INLINE_FLEX
    strb w14, [x19, #56]
    b css_parse_inline_prop.done
css_parse_inline_prop.set_grid:
    mov w14, #5    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_GRID
    strb w14, [x19, #56]
    b css_parse_inline_prop.done
css_parse_inline_prop.set_contents:
    mov w14, #10    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_CONTENTS
    strb w14, [x19, #56]
    b css_parse_inline_prop.done
css_parse_inline_prop.set_blk:
    mov w14, #1    // mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    strb w14, [x19, #56]
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_LIST_NONE
    orr w14, w14, #0x80
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_margin:
    mov x0, x23
    mov x1, x24
    add x2, x19, #68    // lea rdx, [rbx + NODE_STYLE_M_TOP]
    mov w3, #1
    call parse_box_shorthand
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], (CEPM_MT_SET | CEPM_MB_SET)
    orr w14, w14, #0x18000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_m_top:
    mov x0, x23
    mov x1, x24
    call css_parse_strict_signed_px
    cbz w2, css_parse_inline_prop.done
    str w8, [x19, #68]    // mov [rbx + NODE_STYLE_M_TOP], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_MT_SET
    orr w14, w14, #0x8000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_m_bot:
    mov x0, x23
    mov x1, x24
    call css_parse_strict_signed_px
    cbz w2, css_parse_inline_prop.done
    str w8, [x19, #72]    // mov [rbx + NODE_STYLE_M_BOT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_MB_SET
    orr w14, w14, #0x10000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_m_left:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.ml_auto
    mov x0, x23
    mov x1, x24
    call css_parse_strict_signed_px
    cbz w2, css_parse_inline_prop.done
    str w8, [x19, #76]    // mov [rbx + NODE_STYLE_M_LEFT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldrb w14, [x4, #251]    // and byte [r8 + CE_EXTRA_FLAGS], ~CEEF_ML_AUTO
    and w14, w14, #0xfffffffe
    strb w14, [x4, #251]
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_MARGIN_AUTO
    and w14, w14, #0xffffffef
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.ml_auto:
    str wzr, [x19, #76]    // mov dword [rbx + NODE_STYLE_M_LEFT], 0
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldrb w14, [x4, #251]    // or byte [r8 + CE_EXTRA_FLAGS], CEEF_ML_AUTO
    orr w14, w14, #0x1
    strb w14, [x4, #251]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_m_right:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.mr_auto
    mov x0, x23
    mov x1, x24
    call css_parse_strict_signed_px
    cbz w2, css_parse_inline_prop.done
    str w8, [x19, #80]    // mov [rbx + NODE_STYLE_M_RIGHT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldrb w14, [x4, #251]    // and byte [r8 + CE_EXTRA_FLAGS], ~CEEF_MR_AUTO
    and w14, w14, #0xfffffffd
    strb w14, [x4, #251]
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_MARGIN_AUTO
    and w14, w14, #0xffffffef
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.mr_auto:
    str wzr, [x19, #80]    // mov dword [rbx + NODE_STYLE_M_RIGHT], 0
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldrb w14, [x4, #251]    // or byte [r8 + CE_EXTRA_FLAGS], CEEF_MR_AUTO
    orr w14, w14, #0x2
    strb w14, [x4, #251]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_m_inline:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    call str_eq_ci
    cbz w8, css_parse_inline_prop.mi_len
    str wzr, [x19, #76]    // mov dword [rbx + NODE_STYLE_M_LEFT], 0
    str wzr, [x19, #80]    // mov dword [rbx + NODE_STYLE_M_RIGHT], 0
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_MARGIN_AUTO
    orr w14, w14, #0x10
    str w14, [x4, #80]
    ldrb w14, [x4, #251]    // or byte [r8 + CE_EXTRA_FLAGS], (CEEF_ML_AUTO | CEEF_MR_AUTO)
    orr w14, w14, #0x3
    strb w14, [x4, #251]
    b css_parse_inline_prop.done
css_parse_inline_prop.mi_len:
    mov x0, x23
    mov x1, x24
    call css_parse_strict_signed_px
    cbz w2, css_parse_inline_prop.done
    str w8, [x19, #76]    // mov [rbx + NODE_STYLE_M_LEFT], eax
    str w8, [x19, #80]    // mov [rbx + NODE_STYLE_M_RIGHT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldrb w14, [x4, #251]    // and byte [r8 + CE_EXTRA_FLAGS], ~(CEEF_ML_AUTO | CEEF_MR_AUTO)
    and w14, w14, #0xfffffffc
    strb w14, [x4, #251]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_m_block:
// Supports 1 or 2 values: margin-block: <start> [<end>]
    mov x0, x23
    mov x1, x24
    mov x2, x28
    mov w3, #1
    call parse_box_shorthand
    ldr w8, [x28]
    str w8, [x19, #68]    // mov [rbx + NODE_STYLE_M_TOP], eax
    ldr w8, [x28, #8]
    str w8, [x19, #72]    // mov [rbx + NODE_STYLE_M_BOT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], (CEPM_MT_SET | CEPM_MB_SET)
    orr w14, w14, #0x18000
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_padding:
    mov x0, x23
    mov x1, x24
    add x2, x19, #84    // lea rdx, [rbx + NODE_STYLE_P_TOP]
    mov w3, #0
    call parse_box_shorthand
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], (CEPM_PT_SET | CEPM_PB_SET | CEPM_PL_SET | CEPM_PR_SET)
    orr w14, w14, #0x1e0000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_p_top:
    mov x0, x23
    mov x1, x24
    call css_parse_strict_signed_px
    cbz w2, css_parse_inline_prop.done
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    str w8, [x19, #84]    // mov [rbx + NODE_STYLE_P_TOP], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_PT_SET
    orr w14, w14, #0x20000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_p_bot:
    mov x0, x23
    mov x1, x24
    call css_parse_strict_signed_px
    cbz w2, css_parse_inline_prop.done
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    str w8, [x19, #88]    // mov [rbx + NODE_STYLE_P_BOT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_PB_SET
    orr w14, w14, #0x40000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_p_left:
    mov x0, x23
    mov x1, x24
    call css_parse_strict_signed_px
    cbz w2, css_parse_inline_prop.done
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    str w8, [x19, #92]    // mov [rbx + NODE_STYLE_P_LEFT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_PL_SET
    orr w14, w14, #0x80000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_p_right:
    mov x0, x23
    mov x1, x24
    call css_parse_strict_signed_px
    cbz w2, css_parse_inline_prop.done
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    str w8, [x19, #96]    // mov [rbx + NODE_STYLE_P_RIGHT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_PR_SET
    orr w14, w14, #0x100000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_p_inline:
// Supports 1 or 2 values: padding-inline: <start> [<end>]
    mov x0, x23
    mov x1, x24
    mov x2, x28
    mov w3, #0
    call parse_box_shorthand
    ldr w8, [x28]
    str w8, [x19, #92]    // mov [rbx + NODE_STYLE_P_LEFT], eax
    ldr w8, [x28, #8]
    str w8, [x19, #96]    // mov [rbx + NODE_STYLE_P_RIGHT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], (CEPM_PL_SET | CEPM_PR_SET)
    orr w14, w14, #0x180000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_p_block:
// Supports 1 or 2 values: padding-block: <start> [<end>] (e.g. "padding-block: .5rem 0")
    mov x0, x23
    mov x1, x24
    mov x2, x28
    mov w3, #0
    call parse_box_shorthand
    ldr w8, [x28]
    str w8, [x19, #84]    // mov [rbx + NODE_STYLE_P_TOP], eax
    ldr w8, [x28, #8]
    str w8, [x19, #88]    // mov [rbx + NODE_STYLE_P_BOT], eax
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], (CEPM_PT_SET | CEPM_PB_SET)
    orr w14, w14, #0x60000
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_font:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    call css_parse_font_shorthand
    b css_parse_inline_prop.done

css_parse_inline_prop.do_font_size:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbnz w2, css_parse_inline_prop.dfs_have_px
// Support percentage font-size (e.g. html { font-size: 62.5%; } -> 10px!)
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_atom_len_ex
    ldr x4, [x28], #8
    cmp w2, #2
    b.ne css_parse_inline_prop.done
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    ldr w3, [x4, #100]    // mov ecx, [r8 + CE_FONT_SIZE]
    cmp w3, #0
    b.gt css_parse_inline_prop.dfs_pct_base
    mov w3, #16
css_parse_inline_prop.dfs_pct_base:
    mul x8, x3, x8
    add x8, x8, #4096
    add x8, x8, #904
    mov w2, #0
    mov w3, #10000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    cbnz w8, css_parse_inline_prop.dfs_pos
    mov w8, #1
    b css_parse_inline_prop.dfs_pos
css_parse_inline_prop.dfs_have_px:
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    b.ne css_parse_inline_prop.dfs_pos
// Explicit font-size: 0 -> store sentinel -1 (renders 0px text!)
    mov w14, #-1    // mov dword [r8 + CE_FONT_SIZE], -1
    str w14, [x4, #100]
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_FS_SET
    orr w14, w14, #0x400000
    str w14, [x4, #80]
    mov w14, #1    // mov byte [rbx + NODE_STYLE_SCALE], 1
    strb w14, [x19, #60]
    b css_parse_inline_prop.done
css_parse_inline_prop.dfs_pos:
    cmp w8, #512
    b.le css_parse_inline_prop.dfs_ok
    mov w8, #512
css_parse_inline_prop.dfs_ok:
    str w8, [x4, #100]    // mov [r8 + CE_FONT_SIZE], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_FS_SET
    orr w14, w14, #0x400000
    str w14, [x4, #80]
    cmp w8, #22
    b.ge css_parse_inline_prop.dfs_s2
    mov w14, #1    // mov byte [rbx + NODE_STYLE_SCALE], 1
    strb w14, [x19, #60]
    b css_parse_inline_prop.done
css_parse_inline_prop.dfs_s2:
    mov w14, #2    // mov byte [rbx + NODE_STYLE_SCALE], 2
    strb w14, [x19, #60]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_line_height:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_atom_len_ex
    ldr x4, [x28], #8
    cmp w2, #1
    b.eq css_parse_inline_prop.dlh_px
    cmp w2, #3
    b.ne css_parse_inline_prop.done
    ldr w3, [x4, #100]    // mov ecx, [r8 + CE_FONT_SIZE]
    cmp w3, #0
    b.gt css_parse_inline_prop.dlh_mul
    mov w3, #16
css_parse_inline_prop.dlh_mul:
    mul x8, x3, x8
    add x8, x8, #500
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
css_parse_inline_prop.dlh_px:
    cmp w8, #1
    b.lt css_parse_inline_prop.done
    cmp w8, #512
    b.le css_parse_inline_prop.dlh_st
    mov w8, #512
css_parse_inline_prop.dlh_st:
    str w8, [x4, #104]    // mov [r8 + CE_LINE_HEIGHT], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_LH_SET
    orr w14, w14, #0x200000
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_font_weight:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov x0, x23
    mov x1, x24
    adrp x2, cv_bold
    add x2, x2, :lo12:cv_bold
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.fw_700
    mov x0, x23
    mov x1, x24
    adrp x2, cv_bolder
    add x2, x2, :lo12:cv_bolder
    mov w3, #6
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.fw_700
    mov x0, x23
    mov x1, x24
    adrp x2, cv_normal
    add x2, x2, :lo12:cv_normal
    mov w3, #6
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.fw_400
    mov x0, x23
    mov x1, x24
    adrp x2, cv_lighter
    add x2, x2, :lo12:cv_lighter
    mov w3, #7
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.fw_300
    mov x0, x23
    mov x1, x24
    mov x2, x28
    str x4, [x28, #-8]!
    call dec_to_i64
    ldr x4, [x28], #8
    cbz x8, css_parse_inline_prop.done
    ldr x8, [x28]
    cmp x8, #100
    b.lt css_parse_inline_prop.done
    cmp x8, #900
    b.gt css_parse_inline_prop.done
    cbz x4, css_parse_inline_prop.fw_chk
    str w8, [x4, #304]    // mov [r8 + CE_FONT_WEIGHT], eax
css_parse_inline_prop.fw_chk:
    cmp x8, #600
    b.ge css_parse_inline_prop.fw_bold
    strb wzr, [x19, #57]    // mov byte [rbx + NODE_STYLE_WEIGHT], 0
    b css_parse_inline_prop.done
css_parse_inline_prop.fw_700:
    cbz x4, css_parse_inline_prop.fw_bold
    mov w14, #700    // mov dword [r8 + CE_FONT_WEIGHT], 700
    str w14, [x4, #304]
css_parse_inline_prop.fw_bold:
    mov w14, #1    // mov byte [rbx + NODE_STYLE_WEIGHT], 1
    strb w14, [x19, #57]
    b css_parse_inline_prop.done
css_parse_inline_prop.fw_400:
    cbz x4, css_parse_inline_prop.fw_norm
    mov w14, #400    // mov dword [r8 + CE_FONT_WEIGHT], 400
    str w14, [x4, #304]
css_parse_inline_prop.fw_norm:
    strb wzr, [x19, #57]    // mov byte [rbx + NODE_STYLE_WEIGHT], 0
    b css_parse_inline_prop.done
css_parse_inline_prop.fw_300:
    cbz x4, css_parse_inline_prop.fw_norm
    mov w14, #300    // mov dword [r8 + CE_FONT_WEIGHT], 300
    str w14, [x4, #304]
    b css_parse_inline_prop.fw_norm

css_parse_inline_prop.do_font_style:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_italic
    add x2, x2, :lo12:cv_italic
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.fs_it
    mov x0, x23
    mov x1, x24
    adrp x2, cv_oblique
    add x2, x2, :lo12:cv_oblique
    mov w3, #7
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.fs_it
    mov x0, x23
    mov x1, x24
    adrp x2, cv_normal
    add x2, x2, :lo12:cv_normal
    mov w3, #6
    call str_eq_ci
    cbz w8, css_parse_inline_prop.done
    strb wzr, [x19, #58]    // mov byte [rbx + NODE_STYLE_ITALIC], 0
    b css_parse_inline_prop.done
css_parse_inline_prop.fs_it:
    mov w14, #1    // mov byte [rbx + NODE_STYLE_ITALIC], 1
    strb w14, [x19, #58]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_font_family:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call _css_check_mono_family
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.ff_not_mono
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_MONO
    orr w14, w14, #0x10
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_SERIF
    and w14, w14, #0xf7ffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.ff_not_mono:
    ldrb w14, [x19, #61]    // and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_MONO
    and w14, w14, #0xffffffef
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call _css_check_serif_family
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.ff_not_serif
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_SERIF
    orr w14, w14, #0x8000000
    str w14, [x4, #80]
// Display serif faces (e.g. "DM Serif Display", "Playfair Display") have heavy display strokes
    mov x0, x23
    mov x1, x24
    adrp x2, cv_display_font
    add x2, x2, :lo12:cv_display_font
    mov w3, #7
    str x4, [x28, #-8]!
    call str_find_substr_ci
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_inline_prop.done
    mov w14, #1    // mov byte [rbx + NODE_STYLE_WEIGHT], 1
    strb w14, [x19, #57]
    b css_parse_inline_prop.done
css_parse_inline_prop.ff_not_serif:
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_SERIF
    and w14, w14, #0xf7ffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_text_align:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_center
    add x2, x2, :lo12:cv_center
    mov w3, #6
    call str_eq_ci
    cbz w8, css_parse_inline_prop.ta_r
    mov w14, #1    // mov byte [rbx + NODE_STYLE_ALIGN], ALIGN_CENTER
    strb w14, [x19, #59]
    b css_parse_inline_prop.done
css_parse_inline_prop.ta_r:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_right
    add x2, x2, :lo12:cv_right
    mov w3, #5
    call str_eq_ci
    cbz w8, css_parse_inline_prop.ta_l
    mov w14, #2    // mov byte [rbx + NODE_STYLE_ALIGN], ALIGN_RIGHT
    strb w14, [x19, #59]
    b css_parse_inline_prop.done
css_parse_inline_prop.ta_l:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_left
    add x2, x2, :lo12:cv_left
    mov w3, #4
    call str_eq_ci
    cbz w8, css_parse_inline_prop.done
    strb wzr, [x19, #59]    // mov byte [rbx + NODE_STYLE_ALIGN], ALIGN_LEFT
    b css_parse_inline_prop.done

css_parse_inline_prop.do_text_dec:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.td_set_none
    mov x0, x23
    mov x1, x24
    adrp x2, cv_inherit
    add x2, x2, :lo12:cv_inherit
    mov w3, #7
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.td_scan
// text-decoration: inherit -> copy parent's underline state (clears UA <a> underline!)
    adrp x16, g_css_cur_parent
    ldr x8, [x16, :lo12:g_css_cur_parent]
    cbz x8, css_parse_inline_prop.td_set_none
    ldrb w14, [x8, #61]    // test byte [rax + NODE_STYLE_FLAGS], SFLAG_UNDERLINE
    tst w14, #0x4
    b.ne css_parse_inline_prop.td_inh_ul
    adrp x16, g_css_cur_pext
    ldr x3, [x16, :lo12:g_css_cur_pext]
    cbz x3, css_parse_inline_prop.td_set_none
    ldr w14, [x3, #296]    // test dword [rcx + CE_TEXT_DEC], 2
    tst w14, #0x2
    b.eq css_parse_inline_prop.td_set_none
css_parse_inline_prop.td_inh_ul:
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_UNDERLINE
    orr w14, w14, #0x4
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #296]    // and dword [r8 + CE_TEXT_DEC], ~1
    and w14, w14, #0xfffffffe
    str w14, [x4, #296]
    ldr w14, [x4, #296]    // or dword [r8 + CE_TEXT_DEC], 2
    orr w14, w14, #0x2
    str w14, [x4, #296]
    b css_parse_inline_prop.done
css_parse_inline_prop.td_set_none:
    ldrb w14, [x19, #61]    // and byte [rbx + NODE_STYLE_FLAGS], ~(SFLAG_UNDERLINE | SFLAG_STRIKE)
    mov w13, #-69
    and w14, w14, w13
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #296]    // and dword [r8 + CE_TEXT_DEC], ~7
    and w14, w14, #0xfffffff8
    str w14, [x4, #296]
    ldr w14, [x4, #296]    // or dword [r8 + CE_TEXT_DEC], 1
    orr w14, w14, #0x1
    str w14, [x4, #296]
    b css_parse_inline_prop.done
css_parse_inline_prop.td_scan:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_underline
    add x2, x2, :lo12:cv_underline
    mov w3, #9
    str x4, [x28, #-8]!
    call str_find_substr_ci
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_inline_prop.td_chk_st
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_UNDERLINE
    orr w14, w14, #0x4
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.td_chk_st
    ldr w14, [x4, #296]    // and dword [r8 + CE_TEXT_DEC], ~1
    and w14, w14, #0xfffffffe
    str w14, [x4, #296]
    ldr w14, [x4, #296]    // or dword [r8 + CE_TEXT_DEC], 2
    orr w14, w14, #0x2
    str w14, [x4, #296]
css_parse_inline_prop.td_chk_st:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_line_through
    add x2, x2, :lo12:cv_line_through
    mov w3, #12
    str x4, [x28, #-8]!
    call str_find_substr_ci
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_inline_prop.done
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_STRIKE
    orr w14, w14, #0x40
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #296]    // and dword [r8 + CE_TEXT_DEC], ~1
    and w14, w14, #0xfffffffe
    str w14, [x4, #296]
    ldr w14, [x4, #296]    // or dword [r8 + CE_TEXT_DEC], 4
    orr w14, w14, #0x4
    str w14, [x4, #296]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_text_transform:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov x0, x23
    mov x1, x24
    adrp x2, cv_uppercase
    add x2, x2, :lo12:cv_uppercase
    mov w3, #9
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.tt_up
    mov x0, x23
    mov x1, x24
    adrp x2, cv_lowercase
    add x2, x2, :lo12:cv_lowercase
    mov w3, #9
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.tt_lo
    mov x0, x23
    mov x1, x24
    adrp x2, cv_capitalize
    add x2, x2, :lo12:cv_capitalize
    mov w3, #10
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.tt_cap
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.done
    ldrb w14, [x19, #61]    // and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_UPPERCASE
    and w14, w14, #0xffffffdf
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #296]    // and dword [r8 + CE_TEXT_DEC], ~0x38
    and w14, w14, #0xffffffc7
    str w14, [x4, #296]
    b css_parse_inline_prop.done
css_parse_inline_prop.tt_up:
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_UPPERCASE
    orr w14, w14, #0x20
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #296]    // and dword [r8 + CE_TEXT_DEC], ~0x38
    and w14, w14, #0xffffffc7
    str w14, [x4, #296]
    ldr w14, [x4, #296]    // or dword [r8 + CE_TEXT_DEC], 0x08
    orr w14, w14, #0x8
    str w14, [x4, #296]
    b css_parse_inline_prop.done
css_parse_inline_prop.tt_lo:
    ldrb w14, [x19, #61]    // and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_UPPERCASE
    and w14, w14, #0xffffffdf
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #296]    // and dword [r8 + CE_TEXT_DEC], ~0x38
    and w14, w14, #0xffffffc7
    str w14, [x4, #296]
    ldr w14, [x4, #296]    // or dword [r8 + CE_TEXT_DEC], 0x10
    orr w14, w14, #0x10
    str w14, [x4, #296]
    b css_parse_inline_prop.done
css_parse_inline_prop.tt_cap:
    ldrb w14, [x19, #61]    // and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_UPPERCASE
    and w14, w14, #0xffffffdf
    strb w14, [x19, #61]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #296]    // and dword [r8 + CE_TEXT_DEC], ~0x38
    and w14, w14, #0xffffffc7
    str w14, [x4, #296]
    ldr w14, [x4, #296]    // or dword [r8 + CE_TEXT_DEC], 0x20
    orr w14, w14, #0x20
    str w14, [x4, #296]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_text_overflow:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_ellipsis
    add x2, x2, :lo12:cv_ellipsis
    mov w3, #8
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.to_clr
    ldrb w14, [x4, #251]    // or byte [r8 + CE_EXTRA_FLAGS], CEEF_ELLIPSIS
    orr w14, w14, #0x10
    strb w14, [x4, #251]
    b css_parse_inline_prop.done
css_parse_inline_prop.to_clr:
    ldrb w14, [x4, #251]    // and byte [r8 + CE_EXTRA_FLAGS], ~CEEF_ELLIPSIS
    and w14, w14, #0xffffffef
    strb w14, [x4, #251]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_letter_spacing:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_normal
    add x2, x2, :lo12:cv_normal
    mov w3, #6
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.ls_len
    str wzr, [x4, #300]    // mov dword [r8 + CE_LETTER_SP], 0
    b css_parse_inline_prop.done
css_parse_inline_prop.ls_len:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    str w8, [x4, #300]    // mov [r8 + CE_LETTER_SP], eax
    b css_parse_inline_prop.done

// ---- Border handlers ----
css_parse_inline_prop.do_border:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    mov w4, #15
    call css_parse_border_shorthand
    b css_parse_inline_prop.done
css_parse_inline_prop.do_border_top:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    mov w4, #1
    call css_parse_border_shorthand
    b css_parse_inline_prop.done
css_parse_inline_prop.do_border_right:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    mov w4, #2
    call css_parse_border_shorthand
    b css_parse_inline_prop.done
css_parse_inline_prop.do_border_bot:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    mov w4, #4
    call css_parse_border_shorthand
    b css_parse_inline_prop.done
css_parse_inline_prop.do_border_left:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    mov w4, #8
    call css_parse_border_shorthand
    b css_parse_inline_prop.done
css_parse_inline_prop.do_border_col:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    call css_parse_4side_color
    b css_parse_inline_prop.done
css_parse_inline_prop.do_border_tc:
    mov w4, #0
    b css_parse_inline_prop.do_bdr_1c
css_parse_inline_prop.do_border_rc:
    mov w4, #1
    b css_parse_inline_prop.do_bdr_1c
css_parse_inline_prop.do_border_bc:
    mov w4, #2
    b css_parse_inline_prop.do_bdr_1c
css_parse_inline_prop.do_border_lc:
    mov w4, #3
css_parse_inline_prop.do_bdr_1c:
    adrp x16, g_css_cur_ext
    ldr x5, [x16, :lo12:g_css_cur_ext]
    cbz x5, css_parse_inline_prop.done
    stp x5, x4, [x28, #-16]!
    mov x0, x23
    mov x1, x24
    add x2, x28, #16
    call css_parse_color
    ldp x5, x4, [x28], #16
    cbz w8, css_parse_inline_prop.done
    ldr w8, [x28]
    add x16, x5, x4, lsl #2    // mov [r9 + CE_BT_COL + r8*4], eax
    str w8, [x16, #124]
    mov w3, w4
    mov w2, #256
    lsl w2, w2, w3
    ldr w14, [x5, #140]    // or [r9 + CE_BDR_STYLE_MASK], edx
    orr w14, w14, w2
    str w14, [x5, #140]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_border_style:
    mov x0, x19
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
    mov x2, x23
    mov x3, x24
    call css_parse_4side_style
    b css_parse_inline_prop.done
css_parse_inline_prop.do_border_ts:
    mov w4, #0
    b css_parse_inline_prop.do_bdr_1s
css_parse_inline_prop.do_border_rs:
    mov w4, #1
    b css_parse_inline_prop.do_bdr_1s
css_parse_inline_prop.do_border_bs:
    mov w4, #2
    b css_parse_inline_prop.do_bdr_1s
css_parse_inline_prop.do_border_ls:
    mov w4, #3
css_parse_inline_prop.do_bdr_1s:
    adrp x16, g_css_cur_ext
    ldr x5, [x16, :lo12:g_css_cur_ext]
    cbz x5, css_parse_inline_prop.done
    stp x5, x4, [x28, #-16]!
    mov x0, x23
    mov x1, x24
    call css_parse_bdr_style_tok
    ldp x5, x4, [x28], #16
    cbz w2, css_parse_inline_prop.done
    mov w3, w4
    mov w2, #16
    lsl w2, w2, w3
    ldr w14, [x5, #140]    // or [r9 + CE_BDR_STYLE_MASK], edx
    orr w14, w14, w2
    str w14, [x5, #140]
    mov w2, #1
    lsl w2, w2, w3
    cbz w8, css_parse_inline_prop.b1s_clr
    ldr w14, [x5, #140]    // or [r9 + CE_BDR_STYLE_MASK], edx
    orr w14, w14, w2
    str w14, [x5, #140]
    ldrb w14, [x19, #61]    // or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    orr w14, w14, #0x8
    strb w14, [x19, #61]
    b css_parse_inline_prop.done
css_parse_inline_prop.b1s_clr:
    mvn w2, w2
    ldr w14, [x5, #140]    // and [r9 + CE_BDR_STYLE_MASK], edx
    and w14, w14, w2
    str w14, [x5, #140]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_border_w:
    adrp x16, g_css_cur_ext
    ldr x0, [x16, :lo12:g_css_cur_ext]
    mov x1, x23
    mov x2, x24
    call css_parse_4side_width
    b css_parse_inline_prop.done
css_parse_inline_prop.do_border_tw:
    mov w4, #0
    b css_parse_inline_prop.do_bdr_1w
css_parse_inline_prop.do_border_rw:
    mov w4, #1
    b css_parse_inline_prop.do_bdr_1w
css_parse_inline_prop.do_border_bw:
    mov w4, #2
    b css_parse_inline_prop.do_bdr_1w
css_parse_inline_prop.do_border_lw:
    mov w4, #3
css_parse_inline_prop.do_bdr_1w:
    adrp x16, g_css_cur_ext
    ldr x5, [x16, :lo12:g_css_cur_ext]
    cbz x5, css_parse_inline_prop.done
    stp x5, x4, [x28, #-16]!
    mov x0, x23
    mov x1, x24
    call css_parse_bdr_width_tok
    ldp x5, x4, [x28], #16
    cbz w2, css_parse_inline_prop.done
    add x16, x5, x4, lsl #2    // mov [r9 + CE_BT_W + r8*4], eax
    str w8, [x16, #108]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_border_rad:
    mov w5, #0    // corner_only = 0
    b css_parse_inline_prop.br_parse
css_parse_inline_prop.do_border_rad_corner:
    mov w5, #1    // corner_only = 1 (don't erase existing radius with 0)
css_parse_inline_prop.br_parse:
// Extract first token (respecting parens for calc/min/max)
    mov w3, #0
    mov w4, #0
css_parse_inline_prop.br_tok:
    cmp x3, x24
    b.hs css_parse_inline_prop.br_got_tok
    ldrb w8, [x23, x3]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_inline_prop.br_trp
    add w4, w4, #1
    b css_parse_inline_prop.br_tinc
css_parse_inline_prop.br_trp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_inline_prop.br_tsp
    cbz w4, css_parse_inline_prop.br_tinc
    sub w4, w4, #1
    b css_parse_inline_prop.br_tinc
css_parse_inline_prop.br_tsp:
    cbnz w4, css_parse_inline_prop.br_tinc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_inline_prop.br_got_tok
    and w14, w8, #0xff
    cmp w14, #47
    b.eq css_parse_inline_prop.br_got_tok
css_parse_inline_prop.br_tinc:
    add x3, x3, #1
    b css_parse_inline_prop.br_tok
css_parse_inline_prop.br_got_tok:
    str x5, [x28, #-8]!
    mov x0, x23
    mov x1, x3
    call css_parse_atom_len_ex
    ldr x5, [x28], #8
    cmp w2, #2
    b.eq css_parse_inline_prop.br_pct
    cmp w2, #1
    b.eq css_parse_inline_prop.br_px
    str x5, [x28, #-8]!
    mov x0, x23
    mov x1, x24
    call css_parse_length
    ldr x5, [x28], #8
    b css_parse_inline_prop.br_clamp
css_parse_inline_prop.br_pct:
// Percentage radius: >= 50% -> 127 (full circle/pill, clamped to min(w,h)/2 at paint time)
    mov x13, #5000
    cmp x8, x13
    b.lt css_parse_inline_prop.br_pct_sm
    mov w8, #127
    b css_parse_inline_prop.br_store
css_parse_inline_prop.br_pct_sm:
    cmp x8, #0
    b.le css_parse_inline_prop.br_zero
    mov w2, #0
    mov w3, #100
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    cmp w8, #1
    b.ge css_parse_inline_prop.br_clamp
    mov w8, #1
    b css_parse_inline_prop.br_clamp
css_parse_inline_prop.br_px:
    cmp x8, #0
    b.gt css_parse_inline_prop.br_clamp
css_parse_inline_prop.br_zero:
    mov w8, #0
    b css_parse_inline_prop.br_store
css_parse_inline_prop.br_clamp:
    cmp x8, #127
    b.ls css_parse_inline_prop.br_store
    mov w8, #127
css_parse_inline_prop.br_store:
    cbz w5, css_parse_inline_prop.br_write
    cbz w8, css_parse_inline_prop.done    // corner-specific 0px preserves other rounded corners
css_parse_inline_prop.br_write:
    strb w8, [x19, #62]    // mov [rbx + NODE_STYLE_RADIUS], al
    b css_parse_inline_prop.done

// ---- Flexbox & Grid handlers ----
css_parse_inline_prop.do_flex_dir:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_column
    add x2, x2, :lo12:cv_column
    mov w3, #6
    call str_eq_ci
    cbz w8, css_parse_inline_prop.fd_col_rev
    mov w14, #1    // mov byte [rbx + NODE_STYLE_FLEX_DIR], FLEX_DIR_COL
    strb w14, [x19, #44]
    b css_parse_inline_prop.done
css_parse_inline_prop.fd_col_rev:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_col_reverse
    add x2, x2, :lo12:cv_col_reverse
    mov w3, #14
    call str_eq_ci
    cbz w8, css_parse_inline_prop.fd_row
    mov w14, #129    // mov byte [rbx + NODE_STYLE_FLEX_DIR], (FLEX_DIR_COL | 0x80)
    strb w14, [x19, #44]
    b css_parse_inline_prop.done
css_parse_inline_prop.fd_row:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_row
    add x2, x2, :lo12:cv_row
    mov w3, #3
    call str_eq_ci
    cbz w8, css_parse_inline_prop.fd_row_rev
    strb wzr, [x19, #44]    // mov byte [rbx + NODE_STYLE_FLEX_DIR], FLEX_DIR_ROW
    b css_parse_inline_prop.done
css_parse_inline_prop.fd_row_rev:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_row_reverse
    add x2, x2, :lo12:cv_row_reverse
    mov w3, #11
    call str_eq_ci
    cbz w8, css_parse_inline_prop.done
    mov w14, #128    // mov byte [rbx + NODE_STYLE_FLEX_DIR], (FLEX_DIR_ROW | 0x80)
    strb w14, [x19, #44]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_flex_flow:
// CSS Flexbox: flex-flow: <flex-direction> || <flex-wrap>
    mov w5, #0
css_parse_inline_prop.ffw_loop:
    cmp x5, x24
    b.hs css_parse_inline_prop.done
    ldrb w14, [x23, x5]
    cmp w14, #32
    b.ls css_parse_inline_prop.ffw_ws
    mov x9, x5
css_parse_inline_prop.ffw_sc:
    cmp x5, x24
    b.hs css_parse_inline_prop.ffw_tok
    ldrb w14, [x23, x5]
    cmp w14, #32
    b.ls css_parse_inline_prop.ffw_tok
    add x5, x5, #1
    b css_parse_inline_prop.ffw_sc
css_parse_inline_prop.ffw_ws:
    add x5, x5, #1
    b css_parse_inline_prop.ffw_loop
css_parse_inline_prop.ffw_tok:
    mov x10, x5
    sub x10, x10, x9
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x23, x9
    mov x1, x10
    adrp x2, cv_column
    add x2, x2, :lo12:cv_column
    mov w3, #6
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbz w8, css_parse_inline_prop.ffw_colr
    mov w14, #1    // mov byte [rbx + NODE_STYLE_FLEX_DIR], FLEX_DIR_COL
    strb w14, [x19, #44]
    b css_parse_inline_prop.ffw_loop
css_parse_inline_prop.ffw_colr:
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x23, x9
    mov x1, x10
    adrp x2, cv_col_reverse
    add x2, x2, :lo12:cv_col_reverse
    mov w3, #14
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbz w8, css_parse_inline_prop.ffw_row
    mov w14, #129    // mov byte [rbx + NODE_STYLE_FLEX_DIR], (FLEX_DIR_COL | 0x80)
    strb w14, [x19, #44]
    b css_parse_inline_prop.ffw_loop
css_parse_inline_prop.ffw_row:
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x23, x9
    mov x1, x10
    adrp x2, cv_row
    add x2, x2, :lo12:cv_row
    mov w3, #3
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbz w8, css_parse_inline_prop.ffw_rowr
    strb wzr, [x19, #44]    // mov byte [rbx + NODE_STYLE_FLEX_DIR], FLEX_DIR_ROW
    b css_parse_inline_prop.ffw_loop
css_parse_inline_prop.ffw_rowr:
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x23, x9
    mov x1, x10
    adrp x2, cv_row_reverse
    add x2, x2, :lo12:cv_row_reverse
    mov w3, #11
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbz w8, css_parse_inline_prop.ffw_wrap
    mov w14, #128    // mov byte [rbx + NODE_STYLE_FLEX_DIR], (FLEX_DIR_ROW | 0x80)
    strb w14, [x19, #44]
    b css_parse_inline_prop.ffw_loop
css_parse_inline_prop.ffw_wrap:
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x23, x9
    mov x1, x10
    adrp x2, cv_wrap
    add x2, x2, :lo12:cv_wrap
    mov w3, #4
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbnz w8, css_parse_inline_prop.ffw_set_w
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x23, x9
    mov x1, x10
    adrp x2, cv_wrap_reverse
    add x2, x2, :lo12:cv_wrap_reverse
    mov w3, #12
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbz w8, css_parse_inline_prop.ffw_nowrap
css_parse_inline_prop.ffw_set_w:
    ldrb w14, [x19, #47]    // or byte [rbx + NODE_STYLE_FLEX_GROW], 0x80
    orr w14, w14, #0x80
    strb w14, [x19, #47]
    b css_parse_inline_prop.ffw_loop
css_parse_inline_prop.ffw_nowrap:
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x23, x9
    mov x1, x10
    adrp x2, cv_nowrap
    add x2, x2, :lo12:cv_nowrap
    mov w3, #6
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbz w8, css_parse_inline_prop.ffw_loop
    ldrb w14, [x19, #47]    // and byte [rbx + NODE_STYLE_FLEX_GROW], 0x7F
    and w14, w14, #0xffffff7f
    strb w14, [x19, #47]
    b css_parse_inline_prop.ffw_loop

css_parse_inline_prop.do_just_cont:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_flex_start
    add x2, x2, :lo12:cv_flex_start
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.jc_start
    mov x0, x23
    mov x1, x24
    adrp x2, cv_start
    add x2, x2, :lo12:cv_start
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.jc_start
    mov x0, x23
    mov x1, x24
    adrp x2, cv_center
    add x2, x2, :lo12:cv_center
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.jc_center
    mov x0, x23
    mov x1, x24
    adrp x2, cv_flex_end
    add x2, x2, :lo12:cv_flex_end
    mov w3, #8
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.jc_end
    mov x0, x23
    mov x1, x24
    adrp x2, cv_end
    add x2, x2, :lo12:cv_end
    mov w3, #3
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.jc_end
    mov x0, x23
    mov x1, x24
    adrp x2, cv_space_between
    add x2, x2, :lo12:cv_space_between
    mov w3, #13
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.jc_between
    mov x0, x23
    mov x1, x24
    adrp x2, cv_space_around
    add x2, x2, :lo12:cv_space_around
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.jc_around
    mov x0, x23
    mov x1, x24
    adrp x2, cv_space_evenly
    add x2, x2, :lo12:cv_space_evenly
    mov w3, #12
    call str_eq_ci
    cbz w8, css_parse_inline_prop.done
    mov w14, #5    // mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_EVENLY
    strb w14, [x19, #45]
    b css_parse_inline_prop.done
css_parse_inline_prop.jc_around:
    mov w14, #4    // mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_AROUND
    strb w14, [x19, #45]
    b css_parse_inline_prop.done
css_parse_inline_prop.jc_start:
    strb wzr, [x19, #45]    // mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_START
    b css_parse_inline_prop.done
css_parse_inline_prop.jc_center:
    mov w14, #1    // mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_CENTER
    strb w14, [x19, #45]
    b css_parse_inline_prop.done
css_parse_inline_prop.jc_end:
    mov w14, #2    // mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_END
    strb w14, [x19, #45]
    b css_parse_inline_prop.done
css_parse_inline_prop.jc_between:
    mov w14, #3    // mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_BETWEEN
    strb w14, [x19, #45]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_align_items:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_flex_start
    add x2, x2, :lo12:cv_flex_start
    mov w3, #10
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.ai_start
    mov x0, x23
    mov x1, x24
    adrp x2, cv_start
    add x2, x2, :lo12:cv_start
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.ai_start
    mov x0, x23
    mov x1, x24
    adrp x2, cv_center
    add x2, x2, :lo12:cv_center
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.ai_center
    mov x0, x23
    mov x1, x24
    adrp x2, cv_flex_end
    add x2, x2, :lo12:cv_flex_end
    mov w3, #8
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.ai_end
    mov x0, x23
    mov x1, x24
    adrp x2, cv_end
    add x2, x2, :lo12:cv_end
    mov w3, #3
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.ai_end
    mov x0, x23
    mov x1, x24
    adrp x2, cv_stretch
    add x2, x2, :lo12:cv_stretch
    mov w3, #7
    call str_eq_ci
    cbz w8, css_parse_inline_prop.done
    mov w14, #3    // mov byte [rbx + NODE_STYLE_FLEX_ALIGN], FLEX_ALIGN_STRETCH
    strb w14, [x19, #46]
    b css_parse_inline_prop.done
css_parse_inline_prop.ai_start:
    strb wzr, [x19, #46]    // mov byte [rbx + NODE_STYLE_FLEX_ALIGN], FLEX_ALIGN_START
    b css_parse_inline_prop.done
css_parse_inline_prop.ai_center:
    mov w14, #1    // mov byte [rbx + NODE_STYLE_FLEX_ALIGN], FLEX_ALIGN_CENTER
    strb w14, [x19, #46]
    b css_parse_inline_prop.done
css_parse_inline_prop.ai_end:
    mov w14, #2    // mov byte [rbx + NODE_STYLE_FLEX_ALIGN], FLEX_ALIGN_END
    strb w14, [x19, #46]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_align_self:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.as_0
    mov x0, x23
    mov x1, x24
    adrp x2, cv_flex_start
    add x2, x2, :lo12:cv_flex_start
    mov w3, #10
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.as_1
    mov x0, x23
    mov x1, x24
    adrp x2, cv_start
    add x2, x2, :lo12:cv_start
    mov w3, #5
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.as_1
    mov x0, x23
    mov x1, x24
    adrp x2, cv_center
    add x2, x2, :lo12:cv_center
    mov w3, #6
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.as_2
    mov x0, x23
    mov x1, x24
    adrp x2, cv_flex_end
    add x2, x2, :lo12:cv_flex_end
    mov w3, #8
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.as_3
    mov x0, x23
    mov x1, x24
    adrp x2, cv_end
    add x2, x2, :lo12:cv_end
    mov w3, #3
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.as_3
    mov x0, x23
    mov x1, x24
    adrp x2, cv_stretch
    add x2, x2, :lo12:cv_stretch
    mov w3, #7
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.done
    mov w14, #4    // mov byte [r8 + CE_ALIGN_SELF], 4
    strb w14, [x4, #250]
    b css_parse_inline_prop.done
css_parse_inline_prop.as_0:
    strb wzr, [x4, #250]    // .as_0: mov byte [r8 + CE_ALIGN_SELF], 0
    b css_parse_inline_prop.done
css_parse_inline_prop.as_1:
    mov w14, #1    // .as_1: mov byte [r8 + CE_ALIGN_SELF], 1
    strb w14, [x4, #250]
    b css_parse_inline_prop.done
css_parse_inline_prop.as_2:
    mov w14, #2    // .as_2: mov byte [r8 + CE_ALIGN_SELF], 2
    strb w14, [x4, #250]
    b css_parse_inline_prop.done
css_parse_inline_prop.as_3:
    mov w14, #3    // .as_3: mov byte [r8 + CE_ALIGN_SELF], 3
    strb w14, [x4, #250]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_flex_wrap:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_wrap
    add x2, x2, :lo12:cv_wrap
    mov w3, #4
    call str_eq_ci
    cbz w8, css_parse_inline_prop.fw_nowrap
    ldrb w14, [x19, #47]    // or byte [rbx + NODE_STYLE_FLEX_GROW], 0x80
    orr w14, w14, #0x80
    strb w14, [x19, #47]
    b css_parse_inline_prop.done
css_parse_inline_prop.fw_nowrap:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_nowrap
    add x2, x2, :lo12:cv_nowrap
    mov w3, #6
    call str_eq_ci
    cbz w8, css_parse_inline_prop.done
    ldrb w14, [x19, #47]    // and byte [rbx + NODE_STYLE_FLEX_GROW], 0x7F
    and w14, w14, #0xffffff7f
    strb w14, [x19, #47]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_flex_grow:
    mov x0, x23
    mov x1, x24
    mov x2, x28
    call dec_to_i64
    cbz x8, css_parse_inline_prop.done
    ldr x8, [x28]
    cmp x8, #0
    b.pl css_parse_inline_prop.fg_hi
    mov w8, #0
css_parse_inline_prop.fg_hi:
    cmp x8, #15
    b.ls css_parse_inline_prop.fg_set
    mov w8, #15
css_parse_inline_prop.fg_set:
    ldrb w14, [x19, #47]    // mov cl, [rbx + NODE_STYLE_FLEX_GROW]
    bfi x3, x14, #0, #8
    and w14, w3, #0xffffff80
    bfi x3, x14, #0, #8
    orr w14, w3, w8
    bfi x3, x14, #0, #8
    strb w3, [x19, #47]    // mov [rbx + NODE_STYLE_FLEX_GROW], cl
    b css_parse_inline_prop.done

css_parse_inline_prop.do_flex_shrink:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    mov x2, x28
    str x4, [x28, #-8]!
    call dec_to_i64
    ldr x4, [x28], #8
    cbz x8, css_parse_inline_prop.done
    ldr x8, [x28]
    cmp x8, #0
    b.pl css_parse_inline_prop.fsh_hi
    mov w8, #0
css_parse_inline_prop.fsh_hi:
    cmp x8, #15
    b.ls css_parse_inline_prop.fsh_st
    mov w8, #15
css_parse_inline_prop.fsh_st:
    strb w8, [x4, #248]    // mov [r8 + CE_FLEX_SHRINK], al
    b css_parse_inline_prop.done

css_parse_inline_prop.do_flex_basis:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.fb_len
    str wzr, [x4, #244]    // mov dword [r8 + CE_FLEX_BASIS], 0
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BASIS_ZERO
    and w14, w14, #0xefffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fb_len:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_atom_len_ex
    ldr x4, [x28], #8
    cmp w2, #1
    b.eq css_parse_inline_prop.fb_px
    cmp w2, #2
    b.eq css_parse_inline_prop.fb_pct
    b css_parse_inline_prop.done
css_parse_inline_prop.fb_px:
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    str w8, [x4, #244]    // mov [r8 + CE_FLEX_BASIS], eax
    b.eq css_parse_inline_prop.fb_set_zero
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BASIS_ZERO
    and w14, w14, #0xefffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fb_pct:
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    b.eq css_parse_inline_prop.fb_set_zero
    neg w8, w8
    str w8, [x4, #244]    // mov [r8 + CE_FLEX_BASIS], eax
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BASIS_ZERO
    and w14, w14, #0xefffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fb_set_zero:
    str wzr, [x4, #244]    // mov dword [r8 + CE_FLEX_BASIS], 0
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_BASIS_ZERO
    orr w14, w14, #0x10000000
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_flex_short:
// flex: none | auto | initial | <grow> [<shrink>] [<basis>]
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.fxs_auto
    ldrb w14, [x19, #47]    // and byte [rbx + NODE_STYLE_FLEX_GROW], 0x80
    and w14, w14, #0xffffff80
    strb w14, [x19, #47]
    cbz x4, css_parse_inline_prop.done
    strb wzr, [x4, #248]    // mov byte [r8 + CE_FLEX_SHRINK], 0
    str wzr, [x4, #244]    // mov dword [r8 + CE_FLEX_BASIS], 0
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BASIS_ZERO
    and w14, w14, #0xefffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fxs_auto:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.fxs_init
    ldrb w14, [x19, #47]    // mov cl, [rbx + NODE_STYLE_FLEX_GROW]
    bfi x3, x14, #0, #8
    and w14, w3, #0xffffff80
    bfi x3, x14, #0, #8
    orr w14, w3, #0x1
    bfi x3, x14, #0, #8
    strb w3, [x19, #47]    // mov [rbx + NODE_STYLE_FLEX_GROW], cl
    cbz x4, css_parse_inline_prop.done
    mov w14, #1    // mov byte [r8 + CE_FLEX_SHRINK], 1
    strb w14, [x4, #248]
    str wzr, [x4, #244]    // mov dword [r8 + CE_FLEX_BASIS], 0
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BASIS_ZERO
    and w14, w14, #0xefffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fxs_init:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_initial
    add x2, x2, :lo12:cv_initial
    mov w3, #7
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.fxs_tokens
    ldrb w14, [x19, #47]    // and byte [rbx + NODE_STYLE_FLEX_GROW], 0x80
    and w14, w14, #0xffffff80
    strb w14, [x19, #47]
    cbz x4, css_parse_inline_prop.done
    mov w14, #1    // mov byte [r8 + CE_FLEX_SHRINK], 1
    strb w14, [x4, #248]
    str wzr, [x4, #244]    // mov dword [r8 + CE_FLEX_BASIS], 0
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BASIS_ZERO
    and w14, w14, #0xefffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fxs_tokens:
// Tokenize up to 3 tokens: tok0=grow, tok1=shrink, tok2=basis
    mov w5, #0    // pos
    mov w9, #0    // tok_idx
css_parse_inline_prop.fxs_loop:
    cmp w9, #3
    b.hs css_parse_inline_prop.done
css_parse_inline_prop.fxs_ws:
    cmp x5, x24
    b.hs css_parse_inline_prop.done
    ldrb w14, [x23, x5]
    cmp w14, #32
    b.hi css_parse_inline_prop.fxs_tok
    add x5, x5, #1
    b css_parse_inline_prop.fxs_ws
css_parse_inline_prop.fxs_tok:
    mov x10, x5
css_parse_inline_prop.fxs_sc:
    cmp x5, x24
    b.hs css_parse_inline_prop.fxs_end
    ldrb w14, [x23, x5]
    cmp w14, #32
    b.ls css_parse_inline_prop.fxs_end
    add x5, x5, #1
    b css_parse_inline_prop.fxs_sc
css_parse_inline_prop.fxs_end:
    cbz w9, css_parse_inline_prop.fxs_t0
    cmp w9, #1
    b.eq css_parse_inline_prop.fxs_t1
// tok2 = basis
    cbz x4, css_parse_inline_prop.done
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x23, x10
    mov x1, x5
    sub x1, x1, x10
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    call str_eq_ci
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.fxs_t2_len
    str wzr, [x4, #244]    // mov dword [r8 + CE_FLEX_BASIS], 0
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BASIS_ZERO
    and w14, w14, #0xefffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fxs_t2_len:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x23, x10
    mov x1, x5
    sub x1, x1, x10
    call css_parse_atom_len_ex
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cmp w2, #1
    b.eq css_parse_inline_prop.fxs_t2_px
    cmp w2, #2
    b.ne css_parse_inline_prop.done
    cbz w8, css_parse_inline_prop.fxs_t2_zero
    neg w8, w8
    str w8, [x4, #244]    // mov [r8 + CE_FLEX_BASIS], eax
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BASIS_ZERO
    and w14, w14, #0xefffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fxs_t2_px:
    cbz w8, css_parse_inline_prop.fxs_t2_zero
    str w8, [x4, #244]    // mov [r8 + CE_FLEX_BASIS], eax
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_BASIS_ZERO
    and w14, w14, #0xefffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fxs_t2_zero:
    str wzr, [x4, #244]    // mov dword [r8 + CE_FLEX_BASIS], 0
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_BASIS_ZERO
    orr w14, w14, #0x10000000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.fxs_t0:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x23, x10
    mov x1, x5
    sub x1, x1, x10
    add x2, x28, #24
    call dec_to_i64
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbz x8, css_parse_inline_prop.done
    ldr x8, [x28]
    cmp x8, #0
    b.pl css_parse_inline_prop.fxs0_hi
    mov w8, #0
css_parse_inline_prop.fxs0_hi:
    cmp x8, #15
    b.ls css_parse_inline_prop.fxs0_st
    mov w8, #15
css_parse_inline_prop.fxs0_st:
    ldrb w14, [x19, #47]    // mov cl, [rbx + NODE_STYLE_FLEX_GROW]
    bfi x3, x14, #0, #8
    and w14, w3, #0xffffff80
    bfi x3, x14, #0, #8
    orr w14, w3, w8
    bfi x3, x14, #0, #8
    strb w3, [x19, #47]    // mov [rbx + NODE_STYLE_FLEX_GROW], cl
    cbz x4, css_parse_inline_prop.fxs_next
    mov w14, #1    // mov byte [r8 + CE_FLEX_SHRINK], 1
    strb w14, [x4, #248]
// Per CSS Flexbox §7.1.1: flex: <number> (1-value or 2-value) defaults flex-basis to 0%!
    str wzr, [x4, #244]    // mov dword [r8 + CE_FLEX_BASIS], 0
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_BASIS_ZERO
    orr w14, w14, #0x10000000
    str w14, [x4, #80]
    b css_parse_inline_prop.fxs_next
css_parse_inline_prop.fxs_t1:
    cbz x4, css_parse_inline_prop.fxs_next
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x23, x10
    mov x1, x5
    sub x1, x1, x10
    add x2, x28, #24
    call dec_to_i64
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbz x8, css_parse_inline_prop.fxs_next
    ldr x8, [x28]
    cmp x8, #0
    b.pl css_parse_inline_prop.fxs1_hi
    mov w8, #0
css_parse_inline_prop.fxs1_hi:
    cmp x8, #15
    b.ls css_parse_inline_prop.fxs1_st
    mov w8, #15
css_parse_inline_prop.fxs1_st:
    strb w8, [x4, #248]    // mov [r8 + CE_FLEX_SHRINK], al
css_parse_inline_prop.fxs_next:
    add w9, w9, #1
    b css_parse_inline_prop.fxs_loop

css_parse_inline_prop.do_order:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    mov x2, x28
    str x4, [x28, #-8]!
    call dec_to_i64
    ldr x4, [x28], #8
    cbz x8, css_parse_inline_prop.done
    ldr x8, [x28]
    cmn x8, #128
    b.ge css_parse_inline_prop.ord_hi
    mov x8, #-128
css_parse_inline_prop.ord_hi:
    cmp x8, #127
    b.le css_parse_inline_prop.ord_st
    mov w8, #127
css_parse_inline_prop.ord_st:
    strb w8, [x4, #249]    // mov [r8 + CE_ORDER], al
    b css_parse_inline_prop.done

css_parse_inline_prop.do_gap:
// Parse 1 or 2 lengths: gap: <row> [<col>]
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov w5, #0
    mov w3, #0
css_parse_inline_prop.gap_sp:
    cmp x5, x24
    b.hs css_parse_inline_prop.gap_single
    ldrb w8, [x23, x5]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_inline_prop.g_rp
    add w3, w3, #1
    b css_parse_inline_prop.g_inc
css_parse_inline_prop.g_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_inline_prop.g_ws
    cbz w3, css_parse_inline_prop.g_inc
    sub w3, w3, #1
    b css_parse_inline_prop.g_inc
css_parse_inline_prop.g_ws:
    cbnz w3, css_parse_inline_prop.g_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_inline_prop.gap_pair
css_parse_inline_prop.g_inc:
    add x5, x5, #1
    b css_parse_inline_prop.gap_sp
css_parse_inline_prop.gap_single:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_length
    ldr x4, [x28], #8
    cmp w8, #255
    b.ls css_parse_inline_prop.gs_ok
    mov w8, #255
css_parse_inline_prop.gs_ok:
    strb w8, [x19, #63]    // mov [rbx + NODE_STYLE_FLEX_GAP], al
    cbz x4, css_parse_inline_prop.done
    str w8, [x4, #284]    // mov [r8 + CE_ROW_GAP], eax
    str w8, [x4, #280]    // mov [r8 + CE_COL_GAP], eax
    b css_parse_inline_prop.done
css_parse_inline_prop.gap_pair:
    stp x5, x4, [x28, #-16]!
    mov x0, x23
    mov x1, x5
    call css_parse_length
    ldp x5, x4, [x28], #16
    cbz x4, css_parse_inline_prop.gp_col
    str w8, [x4, #284]    // mov [r8 + CE_ROW_GAP], eax
css_parse_inline_prop.gp_col:
    add x0, x23, x5
    add x0, x0, #1
    mov x1, x24
    sub x1, x1, x5
    sub x1, x1, #1
    str x4, [x28, #-8]!
    call css_parse_length
    ldr x4, [x28], #8
    cmp w8, #255
    b.ls css_parse_inline_prop.gp_ok
    mov w8, #255
css_parse_inline_prop.gp_ok:
    strb w8, [x19, #63]    // mov [rbx + NODE_STYLE_FLEX_GAP], al
    cbz x4, css_parse_inline_prop.done
    str w8, [x4, #280]    // mov [r8 + CE_COL_GAP], eax
    b css_parse_inline_prop.done

css_parse_inline_prop.do_col_gap:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_length
    ldr x4, [x28], #8
    cmp w8, #255
    b.ls css_parse_inline_prop.cg_ok
    mov w8, #255
css_parse_inline_prop.cg_ok:
    strb w8, [x19, #63]    // mov [rbx + NODE_STYLE_FLEX_GAP], al
    cbz x4, css_parse_inline_prop.done
    str w8, [x4, #280]    // mov [r8 + CE_COL_GAP], eax
    b css_parse_inline_prop.done

css_parse_inline_prop.do_row_gap:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_length
    ldr x4, [x28], #8
    cbz x4, css_parse_inline_prop.done
    str w8, [x4, #284]    // mov [r8 + CE_ROW_GAP], eax
    b css_parse_inline_prop.done

css_parse_inline_prop.do_grid_template:
// grid-template: <rows> / <cols> -> slice after '/' and parse as grid-template-columns!
    mov w3, #0
css_parse_inline_prop.gt_slash:
    cmp x3, x24
    b.hs css_parse_inline_prop.done
    ldrb w14, [x23, x3]
    cmp w14, #47
    b.eq css_parse_inline_prop.gt_got_cols
    add x3, x3, #1
    b css_parse_inline_prop.gt_slash
css_parse_inline_prop.gt_got_cols:
    add x3, x3, #1
    add x0, x23, x3
    mov x1, x24
    sub x1, x1, x3
    call trim_ws
    mov x23, x8
    mov x24, x2
    cbz x24, css_parse_inline_prop.done
    b css_parse_inline_prop.do_grid_cols

css_parse_inline_prop.do_grid_areas:
// Record (cur_node_idx, r14, r15) for child grid-area column span resolution
    adrp x16, g_css_cur_node
    ldr w8, [x16, :lo12:g_css_cur_node]
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    adrp x0, g_grid_areas
    add x0, x0, :lo12:g_grid_areas
    adrp x16, g_grid_area_cnt
    ldr w3, [x16, :lo12:g_grid_area_cnt]
    mov w2, #0
css_parse_inline_prop.ga_find:
    cmp w2, w3
    b.hs css_parse_inline_prop.ga_add
    mov x13, #24
    mul x1, x2, x13
    ldr w14, [x0, x1]
    cmp w14, w8
    b.eq css_parse_inline_prop.ga_store_at
    add w2, w2, #1
    b css_parse_inline_prop.ga_find
css_parse_inline_prop.ga_add:
    cmp w3, #64
    b.hs css_parse_inline_prop.done
    mov w2, w3
    adrp x16, g_grid_area_cnt
    ldr w14, [x16, :lo12:g_grid_area_cnt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_grid_area_cnt]
css_parse_inline_prop.ga_store_at:
    mov x13, #24
    mul x1, x2, x13
    str w8, [x0, x1]
    add x16, x0, x1
    str x23, [x16, #8]
    add x16, x0, x1
    str x24, [x16, #16]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_grid_area:
// Look up parent's grid-template-areas and count consecutive repeats of area name in its row!
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    ldr w8, [x19, #8]    // mov eax, [rbx + NODE_PARENT]
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    adrp x0, g_grid_areas
    add x0, x0, :lo12:g_grid_areas
    adrp x16, g_grid_area_cnt
    ldr w3, [x16, :lo12:g_grid_area_cnt]
    mov w2, #0
css_parse_inline_prop.ga_lu:
    cmp w2, w3
    b.hs css_parse_inline_prop.done
    mov x13, #24
    mul x1, x2, x13
    ldr w14, [x0, x1]
    cmp w14, w8
    b.eq css_parse_inline_prop.ga_found
    add w2, w2, #1
    b css_parse_inline_prop.ga_lu
css_parse_inline_prop.ga_found:
    add x16, x0, x1    // areas_ptr
    ldr x5, [x16, #8]
    add x16, x0, x1    // areas_len
    ldr x9, [x16, #16]
    mov w3, #0
// Track multi-row grid-area spans across ALL quoted rows!
// [rsp+544] = best_first_col (-1), [rsp+548] = best_col_span (0)
// [rsp+552] = cur_row_idx (0), [rsp+556] = first_row (-1), [rsp+560] = row_span (0)
    mov w14, #-1
    str w14, [x28, #544]
    str wzr, [x28, #548]
    str wzr, [x28, #552]
    mov w14, #-1
    str w14, [x28, #556]
    str wzr, [x28, #560]
css_parse_inline_prop.ga_row_scan:
    cmp x3, x9
    b.hs css_parse_inline_prop.ga_commit
    ldrb w8, [x5, x3]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_parse_inline_prop.ga_row_open
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_parse_inline_prop.ga_row_open
    add x3, x3, #1
    b css_parse_inline_prop.ga_row_scan
css_parse_inline_prop.ga_row_open:
    bfi x2, x8, #0, #8    // quote char
    add x3, x3, #1
    mov w10, #0    // matches in this row = 0
    mov w0, #0    // cur_col_idx in this row = 0
    mov w14, #-1    // row_first_col = -1
    str w14, [x28, #564]
css_parse_inline_prop.ga_tok_ws:
    cmp x3, x9
    b.hs css_parse_inline_prop.ga_row_end
    ldrb w8, [x5, x3]
    and w14, w8, #0xff
    and w15, w2, #0xff
    cmp w14, w15
    b.eq css_parse_inline_prop.ga_row_close
    and w14, w8, #0xff
    cmp w14, #32
    b.hi css_parse_inline_prop.ga_tok_start
    add x3, x3, #1
    b css_parse_inline_prop.ga_tok_ws
css_parse_inline_prop.ga_tok_start:
    mov x1, x3
css_parse_inline_prop.ga_tok_end:
    cmp x3, x9
    b.hs css_parse_inline_prop.ga_tok_cmp
    ldrb w8, [x5, x3]
    and w14, w8, #0xff
    and w15, w2, #0xff
    cmp w14, w15
    b.eq css_parse_inline_prop.ga_tok_cmp
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_inline_prop.ga_tok_cmp
    add x3, x3, #1
    b css_parse_inline_prop.ga_tok_end
css_parse_inline_prop.ga_tok_cmp:
    mov x8, x3
    sub x8, x8, x1    // tok_len
    cmp x8, x24
    b.ne css_parse_inline_prop.ga_tok_next_col
    stp x2, x3, [x28, #-16]!
    stp x4, x0, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x5, x1
    mov x1, x23
    mov x2, x24
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    ldp x0, x2, [x28], #16
    ldr x3, [x28], #8
    cbnz x8, css_parse_inline_prop.ga_tok_next_col
    ldr w14, [x28, #564]
    cmp w14, #0
    b.ge css_parse_inline_prop.ga_inc_m
    str w0, [x28, #564]    // record 0-based row_first_col!
css_parse_inline_prop.ga_inc_m:
    add w10, w10, #1
css_parse_inline_prop.ga_tok_next_col:
    add w0, w0, #1
    b css_parse_inline_prop.ga_tok_ws
css_parse_inline_prop.ga_row_close:
    add x3, x3, #1
css_parse_inline_prop.ga_row_end:
    cbz w10, css_parse_inline_prop.ga_next_row
    ldr w14, [x28, #556]
    cmp w14, #0
    b.ge css_parse_inline_prop.ga_row_cont
    ldr w8, [x28, #552]
    str w8, [x28, #556]    // first_row = cur_row_idx
    ldr w8, [x28, #564]
    str w8, [x28, #544]    // best_first_col
    str w10, [x28, #548]    // best_col_span
css_parse_inline_prop.ga_row_cont:
    ldr w14, [x28, #560]    // row_span++
    add w14, w14, #1
    str w14, [x28, #560]
css_parse_inline_prop.ga_next_row:
    ldr w14, [x28, #552]    // cur_row_idx++
    add w14, w14, #1
    str w14, [x28, #552]
    b css_parse_inline_prop.ga_row_scan
css_parse_inline_prop.ga_commit:
    ldr w14, [x28, #548]
    cmp w14, #0
    b.le css_parse_inline_prop.done
// Pack ((first_col + 1) << 16) | col_span into CE_GRID_COL_SPAN!
    ldr w8, [x28, #544]
    add w8, w8, #1
    lsl w8, w8, #16
    ldr w15, [x28, #548]
    orr w8, w8, w15
    str w8, [x4, #272]    // mov [r8 + CE_GRID_COL_SPAN], eax
// Pack ((first_row + 1) << 16) | row_span into CE_GRID_ROW_SPAN!
    ldr w8, [x28, #556]
    add w8, w8, #1
    lsl w8, w8, #16
    ldr w15, [x28, #560]
    orr w8, w8, w15
    str w8, [x4, #276]    // mov [r8 + CE_GRID_ROW_SPAN], eax
    b css_parse_inline_prop.done

css_parse_inline_prop.do_grid_cols:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.gc_chk_rep
    str wzr, [x4, #316]    // mov dword [r8 + CE_GRID_COL0_PX], 0
css_parse_inline_prop.gc_chk_rep:
    cmp x24, #8
    b.lo css_parse_inline_prop.gc_tokens
    mov x0, x23
    adrp x1, cv_repeat_lp
    add x1, x1, :lo12:cv_repeat_lp
    mov w2, #7
    str x4, [x28, #-8]!
    call str_casecmp
    ldr x4, [x28], #8
    cbnz x8, css_parse_inline_prop.gc_tokens
// Inside repeat(N|auto-fit|auto-fill, track)
    add x0, x23, #7
    sub x1, x24, #7
    str x4, [x28, #-8]!
    call trim_ws
    ldr x4, [x28], #8
    mov x5, x8
    mov x9, x2
// Check auto-fit / auto-fill -> look for minmax(X, ...)
    cmp x9, #8
    b.lo css_parse_inline_prop.gc_rep_num
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x0, x5
    adrp x1, cv_auto_fit
    add x1, x1, :lo12:cv_auto_fit
    mov w2, #8
    call str_casecmp
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbz x8, css_parse_inline_prop.gc_autofit
    cmp x9, #9
    b.lo css_parse_inline_prop.gc_rep_num
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x0, x5
    adrp x1, cv_auto_fill
    add x1, x1, :lo12:cv_auto_fill
    mov w2, #9
    call str_casecmp
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbnz x8, css_parse_inline_prop.gc_rep_num
css_parse_inline_prop.gc_autofit:
// Find "minmax(" in r14..r15
    str x4, [x28, #-8]!
    mov x0, x23
    mov x1, x24
    adrp x2, cv_minmax_lp
    add x2, x2, :lo12:cv_minmax_lp
    mov w3, #7
    call str_find_substr_ci
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_inline_prop.gc_tokens
    add x8, x8, #7
    add x5, x23, x8
    mov x9, x24
    sub x9, x9, x8
// Scan until ',' or ')'
    mov w3, #0
css_parse_inline_prop.mm_c:
    cmp x3, x9
    b.hs css_parse_inline_prop.mm_parse
    ldrb w14, [x5, x3]
    cmp w14, #44
    b.eq css_parse_inline_prop.mm_parse
    ldrb w14, [x5, x3]
    cmp w14, #41
    b.eq css_parse_inline_prop.mm_parse
    add x3, x3, #1
    b css_parse_inline_prop.mm_c
css_parse_inline_prop.mm_parse:
    str x4, [x28, #-8]!
    mov x0, x5
    mov x1, x3
    call css_parse_dim_px
    ldr x4, [x28], #8
    cmp w8, #0
    b.le css_parse_inline_prop.gc_tokens
    cbz x4, css_parse_inline_prop.gc_af_cols
    str w8, [x4, #312]    // mov [r8 + CE_GRID_MIN_PX], eax
css_parse_inline_prop.gc_af_cols:
    mov w3, w8
    call _css_vp_w
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    b css_parse_inline_prop.gc_store

css_parse_inline_prop.gc_rep_num:
    mov x0, x5
    mov x1, x9
    mov x2, x28
    call dec_to_i64
    cbz x8, css_parse_inline_prop.gc_tokens
    ldr x8, [x28]
    b css_parse_inline_prop.gc_store
css_parse_inline_prop.gc_tokens:
// Count top-level whitespace-separated tracks (skipping (...) and [...] line names)
// and capture first track token to detect fixed-width sidebar tracks (e.g. 15.5rem minmax(0,1fr))!
    mov w8, #0    // track count
    mov w3, #0    // index
    mov w4, #0    // paren depth
    mov w5, #0    // in_tok
    mov w9, #0    // bracket depth
    mov x1, #-1    // tok0_start
    mov w0, #0    // tok0_end
css_parse_inline_prop.gc_loop:
    cmp x3, x24
    b.hs css_parse_inline_prop.gc_chk_col0
    ldrb w2, [x23, x3]
    and w14, w2, #0xff
    cmp w14, #91
    b.ne css_parse_inline_prop.gc_rb
    add w9, w9, #1
    b css_parse_inline_prop.gc_next
css_parse_inline_prop.gc_rb:
    and w14, w2, #0xff
    cmp w14, #93
    b.ne css_parse_inline_prop.gc_in_br
    cbz w9, css_parse_inline_prop.gc_next
    sub w9, w9, #1
    b css_parse_inline_prop.gc_next
css_parse_inline_prop.gc_in_br:
    cbnz w9, css_parse_inline_prop.gc_next
    and w14, w2, #0xff
    cmp w14, #40
    b.ne css_parse_inline_prop.gc_rp
    add w4, w4, #1
    b css_parse_inline_prop.gc_char
css_parse_inline_prop.gc_rp:
    and w14, w2, #0xff
    cmp w14, #41
    b.ne css_parse_inline_prop.gc_ws
    cbz w4, css_parse_inline_prop.gc_char
    sub w4, w4, #1
    b css_parse_inline_prop.gc_char
css_parse_inline_prop.gc_ws:
    cbnz w4, css_parse_inline_prop.gc_char
    and w14, w2, #0xff
    cmp w14, #32
    b.hi css_parse_inline_prop.gc_char
    cbz w5, css_parse_inline_prop.gc_ws_next
    cmp x8, #1
    b.ne css_parse_inline_prop.gc_ws_clr
    mov x0, x3    // tok0_end
css_parse_inline_prop.gc_ws_clr:
    mov w5, #0
css_parse_inline_prop.gc_ws_next:
    add x3, x3, #1
    b css_parse_inline_prop.gc_loop
css_parse_inline_prop.gc_char:
    cbnz w5, css_parse_inline_prop.gc_next
    mov w5, #1
    add x8, x8, #1
    cmp x8, #1
    b.ne css_parse_inline_prop.gc_next
    mov x1, x3    // tok0_start
css_parse_inline_prop.gc_next:
    add x3, x3, #1
    b css_parse_inline_prop.gc_loop
css_parse_inline_prop.gc_chk_col0:
    cmp x8, #2
    b.lo css_parse_inline_prop.gc_store
    cmp x1, #0
    b.mi css_parse_inline_prop.gc_store
    cbnz x0, css_parse_inline_prop.gc_c0_parse
    mov x0, x24
css_parse_inline_prop.gc_c0_parse:
    subs x0, x0, x1    // tok0_len
    b.le css_parse_inline_prop.gc_store
// Check minmax(min, max) as first track (e.g. minmax(0, 59.25rem) min-content)
    cmp x0, #10
    b.lo css_parse_inline_prop.gc_c0_num
    stp x1, x8, [x28, #-16]!
    str x0, [x28, #-8]!
    add x0, x23, x1
    adrp x1, cv_minmax_lp
    add x1, x1, :lo12:cv_minmax_lp
    mov w2, #7
    call str_casecmp
    ldp x0, x1, [x28], #16
    ldr x3, [x28], #8    // track count in rcx
    cmp x8, #0
    mov x8, x3
    b.ne css_parse_inline_prop.gc_c0_num
// Find ',' inside minmax(a, b) and parse b as col0 max track width!
    add x4, x23, x1
    add x4, x4, #7
    sub x5, x0, #7
    mov w9, #0
css_parse_inline_prop.gc_mm_cm:
    cmp x9, x5
    b.hs css_parse_inline_prop.gc_store
    ldrb w14, [x4, x9]
    cmp w14, #44
    b.eq css_parse_inline_prop.gc_mm_arg2
    add x9, x9, #1
    b css_parse_inline_prop.gc_mm_cm
css_parse_inline_prop.gc_mm_arg2:
    add x9, x9, #1
    add x4, x4, x9
    sub x5, x5, x9
// Track paren depth so nested calc(...) inside minmax(0, calc(...)) stays intact!
    mov w9, #0
    mov w10, #0    // nested paren depth
css_parse_inline_prop.gc_mm_rp:
    cmp x9, x5
    b.hs css_parse_inline_prop.gc_mm_parse
    ldrb w3, [x4, x9]
    and w14, w3, #0xff
    cmp w14, #40
    b.ne css_parse_inline_prop.gc_mm_chk_rp
    add w10, w10, #1
    b css_parse_inline_prop.gc_mm_inc
css_parse_inline_prop.gc_mm_chk_rp:
    and w14, w3, #0xff
    cmp w14, #41
    b.ne css_parse_inline_prop.gc_mm_inc
    cbz w10, css_parse_inline_prop.gc_mm_parse
    sub w10, w10, #1
css_parse_inline_prop.gc_mm_inc:
    add x9, x9, #1
    b css_parse_inline_prop.gc_mm_rp
css_parse_inline_prop.gc_mm_parse:
    str x8, [x28, #-8]!
    mov x0, x4
    mov x1, x9
    call trim_ws
    mov x0, x8
    mov x1, x2
    call css_parse_dim_px
    mov w2, w8
    ldr x8, [x28], #8
    cmp w2, #40
    b.lt css_parse_inline_prop.gc_store
    cmp w2, #1024
    b.le css_parse_inline_prop.gc_mm_st
    mov w2, #1024
css_parse_inline_prop.gc_mm_st:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.gc_store
    str w2, [x4, #316]    // mov [r8 + CE_GRID_COL0_PX], edx
    b css_parse_inline_prop.gc_store
css_parse_inline_prop.gc_c0_num:
// Detect intrinsic first track (auto / min-content / max-content) -> sentinel -1!
    stp x1, x8, [x28, #-16]!
    str x0, [x28, #-8]!
    add x0, x23, x1
    ldr x1, [x28]    // tok0_len
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.gc_c0_auto_hit
    ldr x1, [x28, #8]
    add x0, x23, x1
    ldr x1, [x28]
    adrp x2, cv_min_content
    add x2, x2, :lo12:cv_min_content
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.gc_c0_auto_hit
    ldr x1, [x28, #8]
    add x0, x23, x1
    ldr x1, [x28]
    adrp x2, cv_max_content
    add x2, x2, :lo12:cv_max_content
    mov w3, #11
    call str_eq_ci
    cbz w8, css_parse_inline_prop.gc_c0_not_auto
css_parse_inline_prop.gc_c0_auto_hit:
    ldp x0, x1, [x28], #16
    ldr x8, [x28], #8
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.gc_store
    mov w14, #-1    // mov dword [r8 + CE_GRID_COL0_PX], -1
    str w14, [x4, #316]
    b css_parse_inline_prop.gc_store
css_parse_inline_prop.gc_c0_not_auto:
    ldp x0, x1, [x28], #16
    ldr x8, [x28], #8
// Only parse fixed length for col0 if it starts with a digit
    ldrb w2, [x23, x1]
    sub w2, w2, #48
    cmp w2, #9
    b.hi css_parse_inline_prop.gc_store
// Skip if token ends with 'fr'
    cmp x0, #2
    b.lo css_parse_inline_prop.gc_c0_dim
    add x4, x23, x1
    add x16, x4, x0
    ldrb w2, [x16, #-2]
    orr w14, w2, #0x20
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    cmp w14, #102
    b.ne css_parse_inline_prop.gc_c0_dim
    add x16, x4, x0
    ldrb w2, [x16, #-1]
    orr w14, w2, #0x20
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    cmp w14, #114
    b.eq css_parse_inline_prop.gc_store
css_parse_inline_prop.gc_c0_dim:
    str x8, [x28, #-8]!
    add x0, x23, x1
// rdi = ptr, need rsi = len!
    mov x3, x0
    sub x3, x3, x23    // tok0_start
    ldr x8, [x28], #8
    str x8, [x28, #-8]!
// Recompute len cleanly
    mov w2, #0
css_parse_inline_prop.gc_c0_len:
    add x4, x3, x2
    cmp x4, x24
    b.hs css_parse_inline_prop.gc_c0_call
    ldrb w14, [x23, x4]
    cmp w14, #32
    b.ls css_parse_inline_prop.gc_c0_call
    add x2, x2, #1
    b css_parse_inline_prop.gc_c0_len
css_parse_inline_prop.gc_c0_call:
    add x0, x23, x3
    mov x1, x2
    call css_parse_dim_px
    mov w2, w8
    ldr x8, [x28], #8
    cmp w2, #40
    b.lt css_parse_inline_prop.gc_store
    cmp w2, #1024
    b.gt css_parse_inline_prop.gc_store
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.gc_store
    str w2, [x4, #316]    // mov [r8 + CE_GRID_COL0_PX], edx
css_parse_inline_prop.gc_store:
    cmp x8, #1
    b.ge css_parse_inline_prop.gc_hi
    mov w8, #1
css_parse_inline_prop.gc_hi:
    cmp x8, #16
    b.le css_parse_inline_prop.gc_wr
    mov w8, #16
css_parse_inline_prop.gc_wr:
    strb w8, [x19, #37]    // mov [rbx + NODE_GRID_COLS_OFF], al
    b css_parse_inline_prop.done

css_parse_inline_prop.do_grid_col_span:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
// Search for "span" followed by number
    str x4, [x28, #-8]!
    mov x0, x23
    mov x1, x24
    adrp x2, cv_span
    add x2, x2, :lo12:cv_span
    mov w3, #4
    call str_find_substr_ci
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_inline_prop.gcs_slash
    add x8, x8, #4
    add x0, x23, x8
    mov x1, x24
    sub x1, x1, x8
    str x4, [x28, #-8]!
    call trim_ws
    mov x0, x8
    mov x1, x2
    add x2, x28, #8
    call dec_to_i64
    ldr x4, [x28], #8
    cbz x8, css_parse_inline_prop.done
    ldr w8, [x28]
    cmp w8, #1
    b.lt css_parse_inline_prop.done
    str w8, [x4, #272]    // mov [r8 + CE_GRID_COL_SPAN], eax
    b css_parse_inline_prop.done
css_parse_inline_prop.gcs_slash:
// Check "start / end" (e.g. "1 / 3" -> 2, "1 / -1" -> 16)
    mov w3, #0
css_parse_inline_prop.gcs_fsl:
    cmp x3, x24
    b.hs css_parse_inline_prop.done
    ldrb w14, [x23, x3]
    cmp w14, #47
    b.eq css_parse_inline_prop.gcs_got_sl
    add x3, x3, #1
    b css_parse_inline_prop.gcs_fsl
css_parse_inline_prop.gcs_got_sl:
    stp x3, x4, [x28, #-16]!
    mov x0, x23
    mov x1, x3
    call trim_ws
    mov x0, x8
    mov x1, x2
    add x2, x28, #16
    call dec_to_i64
    ldp x3, x4, [x28], #16
    cbz x8, css_parse_inline_prop.done
    ldr x5, [x28]    // start
    stp x5, x4, [x28, #-16]!
    add x0, x23, x3
    add x0, x0, #1
    mov x1, x24
    sub x1, x1, x3
    sub x1, x1, #1
    call trim_ws
    mov x0, x8
    mov x1, x2
    add x2, x28, #16
    call dec_to_i64
    ldp x5, x4, [x28], #16
    cbz x8, css_parse_inline_prop.done
    ldr x8, [x28]    // end
    cmn x8, #1
    b.eq css_parse_inline_prop.gcs_full
    sub x8, x8, x5
    cmp x8, #1
    b.lt css_parse_inline_prop.done
    str w8, [x4, #272]    // mov [r8 + CE_GRID_COL_SPAN], eax
    b css_parse_inline_prop.done
css_parse_inline_prop.gcs_full:
    mov w14, #16    // mov dword [r8 + CE_GRID_COL_SPAN], 16
    str w14, [x4, #272]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_grid_row_span:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    str x4, [x28, #-8]!
    mov x0, x23
    mov x1, x24
    adrp x2, cv_span
    add x2, x2, :lo12:cv_span
    mov w3, #4
    call str_find_substr_ci
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_inline_prop.done
    add x8, x8, #4
    add x0, x23, x8
    mov x1, x24
    sub x1, x1, x8
    str x4, [x28, #-8]!
    call trim_ws
    mov x0, x8
    mov x1, x2
    add x2, x28, #8
    call dec_to_i64
    ldr x4, [x28], #8
    cbz x8, css_parse_inline_prop.done
    ldr w8, [x28]
    cmp w8, #1
    b.lt css_parse_inline_prop.done
    str w8, [x4, #276]    // mov [r8 + CE_GRID_ROW_SPAN], eax
    b css_parse_inline_prop.done

// ---- Position, Inset, Clip, Overflow, Dimensions, Shadow, Transform ----
css_parse_inline_prop.do_position:
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~(NFLAG_POS_FIXED | NFLAG_POS_STICKY | NFLAG_POS_ABS | NFLAG_POS_REL)
    and w14, w14, #0xffe7ffe7
    str w14, [x19, #36]
    mov x0, x23
    mov x1, x24
    adrp x2, cv_fixed
    add x2, x2, :lo12:cv_fixed
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.pos_fixed
    mov x0, x23
    mov x1, x24
    adrp x2, cv_sticky
    add x2, x2, :lo12:cv_sticky
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.pos_sticky
    mov x0, x23
    mov x1, x24
    adrp x2, cv_absolute
    add x2, x2, :lo12:cv_absolute
    mov w3, #8
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.pos_abs
    mov x0, x23
    mov x1, x24
    adrp x2, cv_relative
    add x2, x2, :lo12:cv_relative
    mov w3, #8
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.pos_rel
    b css_parse_inline_prop.done
css_parse_inline_prop.pos_fixed:
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_POS_FIXED
    orr w14, w14, #0x8
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.pos_sticky:
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_POS_STICKY
    orr w14, w14, #0x10
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.pos_abs:
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_POS_ABS
    orr w14, w14, #0x80000
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.pos_rel:
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_POS_REL
    orr w14, w14, #0x100000
    str w14, [x19, #36]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_top:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.do_top_pct
    str w8, [x4, #64]    // mov [r8 + CE_TOP], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_TOP
    orr w14, w14, #0x1
    str w14, [x4, #80]
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_TOP_PCT
    and w14, w14, #0xfeffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_top_pct:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_atom_len_ex
    ldr x4, [x28], #8
    cmp w2, #2
    b.ne css_parse_inline_prop.done
    str w8, [x4, #64]    // mov [r8 + CE_TOP], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], (CEPM_TOP | CEPM_TOP_PCT)
    movz w13, #0x1
    movk w13, #0x100, lsl #16
    orr w14, w14, w13
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_left:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.do_left_pct
    str w8, [x4, #68]    // mov [r8 + CE_LEFT], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_LEFT
    orr w14, w14, #0x2
    str w14, [x4, #80]
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_LEFT_PCT
    and w14, w14, #0xff7fffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.do_left_pct:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_atom_len_ex
    ldr x4, [x28], #8
    cmp w2, #2
    b.ne css_parse_inline_prop.done
    str w8, [x4, #68]    // mov [r8 + CE_LEFT], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], (CEPM_LEFT | CEPM_LEFT_PCT)
    movz w13, #0x2
    movk w13, #0x80, lsl #16
    orr w14, w14, w13
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_right:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    str w8, [x4, #72]    // mov [r8 + CE_RIGHT], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_RIGHT
    orr w14, w14, #0x4
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_bottom:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    str w8, [x4, #76]    // mov [r8 + CE_BOTTOM], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_BOTTOM
    orr w14, w14, #0x8
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_inset:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
// Reuse parse_box_shorthand into temporary 4 dwords [top, bot, left, right] at rsp
    mov x0, x23
    mov x1, x24
    mov x2, x28
    mov w3, #1
    str x4, [x28, #-8]!
    call parse_box_shorthand
    ldr x4, [x28], #8
    ldr w8, [x28]
    str w8, [x4, #64]    // mov [r8 + CE_TOP], eax
    ldr w8, [x28, #4]
    str w8, [x4, #76]    // mov [r8 + CE_BOTTOM], eax
    ldr w8, [x28, #8]
    str w8, [x4, #68]    // mov [r8 + CE_LEFT], eax
    ldr w8, [x28, #12]
    str w8, [x4, #72]    // mov [r8 + CE_RIGHT], eax
// If inset starts with "auto" (e.g. "inset: auto 0px 0px"), do NOT set CEPM_TOP!
    mov w3, #15    // mov ecx, (CEPM_TOP | CEPM_RIGHT | CEPM_BOTTOM | CEPM_LEFT)
    cmp x24, #4
    b.lo css_parse_inline_prop.ins_mask_ok
    stp x3, x4, [x28, #-16]!
    mov x0, x23
    adrp x1, cv_auto
    add x1, x1, :lo12:cv_auto
    mov w2, #4
    call str_casecmp
    ldp x3, x4, [x28], #16
    cbnz x8, css_parse_inline_prop.ins_mask_ok
    cmp x24, #4
    b.eq css_parse_inline_prop.ins_clr_t
    ldrb w14, [x23, #4]
    cmp w14, #32
    b.hi css_parse_inline_prop.ins_mask_ok
css_parse_inline_prop.ins_clr_t:
    and w3, w3, #0xfffffffe    // and ecx, ~CEPM_TOP
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_TOP
    and w14, w14, #0xfffffffe
    str w14, [x4, #80]
css_parse_inline_prop.ins_mask_ok:
    ldr w14, [x4, #80]    // or [r8 + CE_POS_MASK], ecx
    orr w14, w14, w3
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_inset_inline:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    str w8, [x4, #68]    // mov [r8 + CE_LEFT], eax
    str w8, [x4, #72]    // mov [r8 + CE_RIGHT], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], (CEPM_LEFT | CEPM_RIGHT)
    orr w14, w14, #0x6
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_inset_block:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    str w8, [x4, #64]    // mov [r8 + CE_TOP], eax
    str w8, [x4, #76]    // mov [r8 + CE_BOTTOM], eax
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], (CEPM_TOP | CEPM_BOTTOM)
    mov w13, #9
    orr w14, w14, w13
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_overflow:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_hidden
    add x2, x2, :lo12:cv_hidden
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.ov_set
    mov x0, x23
    mov x1, x24
    adrp x2, cv_clip
    add x2, x2, :lo12:cv_clip
    mov w3, #4
    call str_eq_ci
    cbz w8, css_parse_inline_prop.ov_clear
css_parse_inline_prop.ov_set:
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_OVERFLOW_HIDDEN
    orr w14, w14, #0x200000
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.ov_clear:
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_OVERFLOW_HIDDEN
    and w14, w14, #0xffdfffff
    str w14, [x19, #36]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_clip:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov x0, x23
    mov x1, x24
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.clip_rect
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_SR_ONLY
    and w14, w14, #0xff7fffff
    str w14, [x19, #36]
    cbz x4, css_parse_inline_prop.done
    ldrb w14, [x4, #251]    // and byte [r8 + CE_EXTRA_FLAGS], ~CEEF_SR_ONLY
    and w14, w14, #0xfffffff7
    strb w14, [x4, #251]
    b css_parse_inline_prop.done
css_parse_inline_prop.clip_rect:
// Detect rect(0, 0, 0, 0) / rect(0 0 0 0) / rect(0px, 0px, 0px, 0px)
    cmp x24, #7
    b.lo css_parse_inline_prop.done
    mov x0, x23
    adrp x1, cv_rect_lp
    add x1, x1, :lo12:cv_rect_lp
    mov w2, #5
    str x4, [x28, #-8]!
    call str_casecmp
    ldr x4, [x28], #8
    cbnz x8, css_parse_inline_prop.done
// Check all numeric digits inside rect(...) are '0' (and at least one '0')
    mov w3, #5
    mov w2, #0    // has_zero
css_parse_inline_prop.cr_scan:
    cmp x3, x24
    b.hs css_parse_inline_prop.cr_done
    ldrb w8, [x23, x3]
    and w14, w8, #0xff
    cmp w14, #41
    b.eq css_parse_inline_prop.cr_done
    and w14, w8, #0xff
    cmp w14, #48
    b.ne css_parse_inline_prop.cr_nz
    mov w2, #1
    b css_parse_inline_prop.cr_inc
css_parse_inline_prop.cr_nz:
    and w14, w8, #0xff
    cmp w14, #49
    b.lo css_parse_inline_prop.cr_inc
    and w14, w8, #0xff
    cmp w14, #57
    b.ls css_parse_inline_prop.done    // non-zero rect -> not sr-only
css_parse_inline_prop.cr_inc:
    add x3, x3, #1
    b css_parse_inline_prop.cr_scan
css_parse_inline_prop.cr_done:
    cbz w2, css_parse_inline_prop.done
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_SR_ONLY
    orr w14, w14, #0x800000
    str w14, [x19, #36]
    cbz x4, css_parse_inline_prop.done
    ldrb w14, [x4, #251]    // or byte [r8 + CE_EXTRA_FLAGS], CEEF_SR_ONLY
    orr w14, w14, #0x8
    strb w14, [x4, #251]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_clip_path:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.cp_inset
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_SR_ONLY
    and w14, w14, #0xff7fffff
    str w14, [x19, #36]
    cbz x4, css_parse_inline_prop.done
    ldrb w14, [x4, #251]    // and byte [r8 + CE_EXTRA_FLAGS], ~CEEF_SR_ONLY
    and w14, w14, #0xfffffff7
    strb w14, [x4, #251]
    b css_parse_inline_prop.done
css_parse_inline_prop.cp_inset:
// clip-path: inset(50%) -> sr-only; clip-path: inset(Ypx 0 Ypx 0 round Rpx) -> visual inset + radius!
    cmp x24, #8
    b.lo css_parse_inline_prop.done
    mov x0, x23
    adrp x1, cv_inset_lp
    add x1, x1, :lo12:cv_inset_lp
    mov w2, #6
    str x4, [x28, #-8]!
    call str_casecmp
    ldr x4, [x28], #8
    cbnz x8, css_parse_inline_prop.done
// Isolate first token inside inset(...)
    add x5, x23, #6
    sub x9, x24, #6
    cmp x9, #1
    b.lt css_parse_inline_prop.done
    add x16, x5, x9
    ldrb w14, [x16, #-1]
    cmp w14, #41
    b.ne css_parse_inline_prop.cpi_trim
    sub x9, x9, #1
css_parse_inline_prop.cpi_trim:
    str x4, [x28, #-8]!
    mov x0, x5
    mov x1, x9
    call trim_ws
    ldr x4, [x28], #8
    mov x5, x8
    mov x9, x2
    mov w3, #0
css_parse_inline_prop.cpi_tok1:
    cmp x3, x9
    b.hs css_parse_inline_prop.cpi_got1
    ldrb w14, [x5, x3]
    cmp w14, #32
    b.ls css_parse_inline_prop.cpi_got1
    add x3, x3, #1
    b css_parse_inline_prop.cpi_tok1
css_parse_inline_prop.cpi_got1:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x0, x5
    mov x1, x3
    call css_parse_atom_len_ex
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cmp w2, #2
    b.ne css_parse_inline_prop.cpi_px
// Percentage inset >= 50% -> visually hidden (sr-only)
    mov x13, #5000
    cmp x8, x13
    b.lt css_parse_inline_prop.cpi_chk_round
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_SR_ONLY
    orr w14, w14, #0x800000
    str w14, [x19, #36]
    cbz x4, css_parse_inline_prop.done
    ldrb w14, [x4, #251]    // or byte [r8 + CE_EXTRA_FLAGS], CEEF_SR_ONLY
    orr w14, w14, #0x8
    strb w14, [x4, #251]
    b css_parse_inline_prop.done
css_parse_inline_prop.cpi_px:
    cmp w2, #1
    b.ne css_parse_inline_prop.cpi_chk_round
    cmp w8, #1
    b.lt css_parse_inline_prop.cpi_chk_round
    cmp w8, #64
    b.gt css_parse_inline_prop.cpi_chk_round
    cbz x4, css_parse_inline_prop.cpi_chk_round
    str w8, [x4, #352]    // mov [r8 + CE_CLIP_INSET_Y], eax
css_parse_inline_prop.cpi_chk_round:
// Check optional "round <radius>" inside inset(...)
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x0, x5
    mov x1, x9
    adrp x2, cv_round
    add x2, x2, :lo12:cv_round
    mov w3, #5
    call str_find_substr_ci
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi css_parse_inline_prop.done
    add x8, x8, #5
    cmp x8, x9
    b.hs css_parse_inline_prop.done
    add x0, x5, x8
    mov x1, x9
    sub x1, x1, x8
    str x4, [x28, #-8]!
    call trim_ws
    ldr x4, [x28], #8
// First token after "round"
    mov w3, #0
css_parse_inline_prop.cpi_rtok:
    cmp x3, x2
    b.hs css_parse_inline_prop.cpi_rgot
    ldrb w14, [x8, x3]
    cmp w14, #32
    b.ls css_parse_inline_prop.cpi_rgot
    add x3, x3, #1
    b css_parse_inline_prop.cpi_rtok
css_parse_inline_prop.cpi_rgot:
    mov x0, x8
    mov x1, x3
    call css_parse_length
    cmp w8, #127
    b.ls css_parse_inline_prop.cpi_rset
    mov w8, #127
css_parse_inline_prop.cpi_rset:
    strb w8, [x19, #62]    // mov [rbx + NODE_STYLE_RADIUS], al
    b css_parse_inline_prop.done

css_parse_inline_prop.do_visibility:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_hidden
    add x2, x2, :lo12:cv_hidden
    mov w3, #6
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.vis_vis
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_VIS_HIDDEN
    orr w14, w14, #0x40
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.vis_vis:
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_VIS_HIDDEN
    and w14, w14, #0xffffffbf
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_white_space:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_NOWRAP
    and w14, w14, #0xffbfffff
    str w14, [x19, #36]
    cbz x4, css_parse_inline_prop.ws_noext
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~(CEPM_WS_PRE | CEPM_WS_NOWRAP)
    and w14, w14, #0xffffcfff
    str w14, [x4, #80]
    ldrb w14, [x4, #251]    // and byte [r8 + CE_EXTRA_FLAGS], ~CEEF_NOWRAP
    and w14, w14, #0xfffffffb
    strb w14, [x4, #251]
css_parse_inline_prop.ws_noext:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_pre
    add x2, x2, :lo12:cv_pre
    mov w3, #3
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.ws_pre
    mov x0, x23
    mov x1, x24
    adrp x2, cv_pre_wrap
    add x2, x2, :lo12:cv_pre_wrap
    mov w3, #8
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.ws_pre
    mov x0, x23
    mov x1, x24
    adrp x2, cv_nowrap
    add x2, x2, :lo12:cv_nowrap
    mov w3, #6
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.done
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_NOWRAP
    orr w14, w14, #0x400000
    str w14, [x19, #36]
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_WS_NOWRAP
    orr w14, w14, #0x2000
    str w14, [x4, #80]
    ldrb w14, [x4, #251]    // or byte [r8 + CE_EXTRA_FLAGS], CEEF_NOWRAP
    orr w14, w14, #0x4
    strb w14, [x4, #251]
    b css_parse_inline_prop.done
css_parse_inline_prop.ws_pre:
    cbz x4, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_WS_PRE
    orr w14, w14, #0x1000
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_list_style:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.done
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_LIST_NONE
    orr w14, w14, #0x80
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_width:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.dw_set_auto
    mov x0, x23
    mov x1, x24
    adrp x2, cv_initial
    add x2, x2, :lo12:cv_initial
    mov w3, #7
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.dw_set_auto
    mov x0, x23
    mov x1, x24
    adrp x2, cv_unset
    add x2, x2, :lo12:cv_unset
    mov w3, #5
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.dw_math
css_parse_inline_prop.dw_set_auto:
    str wzr, [x4]    // mov dword [r8 + CE_WIDTH], 0
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_WIDTH_ZERO
    and w14, w14, #0xffffbfff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.dw_math:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call _css_is_math_fn
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.dw_parse
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_eval_math_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    b css_parse_inline_prop.dw_px
css_parse_inline_prop.dw_parse:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_atom_len_ex
    ldr x4, [x28], #8
    cmp w2, #1
    b.eq css_parse_inline_prop.dw_px
    cmp w2, #2
    b.eq css_parse_inline_prop.dw_pct
    b css_parse_inline_prop.done
css_parse_inline_prop.dw_px:
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    cmp w8, #4096
    b.le css_parse_inline_prop.dw_px_ok
    mov w8, #4096
css_parse_inline_prop.dw_px_ok:
    str w8, [x4]    // mov [r8 + CE_WIDTH], eax
    cbnz w8, css_parse_inline_prop.dw_nz
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_WIDTH_ZERO
    orr w14, w14, #0x4000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.dw_nz:
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_WIDTH_ZERO
    and w14, w14, #0xffffbfff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.dw_pct:
    cmp w8, #0
    b.le css_parse_inline_prop.done
    neg w8, w8
    str w8, [x4]    // mov [r8 + CE_WIDTH], eax
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_WIDTH_ZERO
    and w14, w14, #0xffffbfff
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_min_width:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
// Support min-width: max-content / fit-content (never shrink below max-content!)
    mov x0, x23
    mov x1, x24
    adrp x2, cv_max_content
    add x2, x2, :lo12:cv_max_content
    mov w3, #11
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.dmw_maxc
    mov x0, x23
    mov x1, x24
    adrp x2, cv_fit_content
    add x2, x2, :lo12:cv_fit_content
    mov w3, #11
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.dmw_px_chk
css_parse_inline_prop.dmw_maxc:
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_NOWRAP
    orr w14, w14, #0x400000
    str w14, [x19, #36]
    ldrb w14, [x4, #251]    // or byte [r8 + CE_EXTRA_FLAGS], CEEF_NOWRAP
    orr w14, w14, #0x4
    strb w14, [x4, #251]
    strb wzr, [x4, #248]    // mov byte [r8 + CE_FLEX_SHRINK], 0
    b css_parse_inline_prop.done
css_parse_inline_prop.dmw_px_chk:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    str w8, [x4, #84]    // mov [r8 + CE_MIN_W], eax
    b css_parse_inline_prop.done

css_parse_inline_prop.do_max_width:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.dmw_len
    str wzr, [x4, #88]    // mov dword [r8 + CE_MAX_W], 0
    b css_parse_inline_prop.done
css_parse_inline_prop.dmw_len:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    str w8, [x4, #88]    // mov [r8 + CE_MAX_W], eax
    b css_parse_inline_prop.done

css_parse_inline_prop.do_height:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_auto
    add x2, x2, :lo12:cv_auto
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.dh_set_auto
    mov x0, x23
    mov x1, x24
    adrp x2, cv_initial
    add x2, x2, :lo12:cv_initial
    mov w3, #7
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, css_parse_inline_prop.dh_set_auto
    mov x0, x23
    mov x1, x24
    adrp x2, cv_unset
    add x2, x2, :lo12:cv_unset
    mov w3, #5
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.dh_math
css_parse_inline_prop.dh_set_auto:
    str wzr, [x4, #4]    // mov dword [r8 + CE_HEIGHT], 0
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_HEIGHT_ZERO
    and w14, w14, #0xffffffdf
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.dh_math:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call _css_is_math_fn
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.dh_parse
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_eval_math_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    b css_parse_inline_prop.dh_px
css_parse_inline_prop.dh_parse:
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_atom_len_ex
    ldr x4, [x28], #8
    cmp w2, #1
    b.eq css_parse_inline_prop.dh_px
    cmp w2, #2
    b.ne css_parse_inline_prop.done
// Percentage height -> negative -(pct*100); layout.asm resolves against definite CB_H or defers LFLAG_ABS_H100!
    cmp w8, #0
    b.le css_parse_inline_prop.done
    neg w8, w8
    str w8, [x4, #4]    // mov [r8 + CE_HEIGHT], eax
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_HEIGHT_ZERO
    and w14, w14, #0xffffffdf
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.dh_px:
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    cmp w8, #4096
    b.le css_parse_inline_prop.dh_ok
    mov w8, #4096
css_parse_inline_prop.dh_ok:
    str w8, [x4, #4]    // mov [r8 + CE_HEIGHT], eax
    cbnz w8, css_parse_inline_prop.dh_nz
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_HEIGHT_ZERO
    orr w14, w14, #0x20
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.dh_nz:
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_HEIGHT_ZERO
    and w14, w14, #0xffffffdf
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_min_height:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    str w8, [x4, #92]    // mov [r8 + CE_MIN_H], eax
    b css_parse_inline_prop.done

css_parse_inline_prop.do_max_height:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    str x4, [x28, #-8]!
    call css_parse_strict_signed_px
    ldr x4, [x28], #8
    cbz w2, css_parse_inline_prop.done
    cmp w8, #0
    b.mi css_parse_inline_prop.done
    str w8, [x4, #96]    // mov [r8 + CE_MAX_H], eax
    b css_parse_inline_prop.done

css_parse_inline_prop.do_z_index:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    mov x2, x28
    str x4, [x28, #-8]!
    call dec_to_i64
    ldr x4, [x28], #8
    cbz x8, css_parse_inline_prop.done
    ldr w8, [x28]
    str w8, [x4, #12]    // mov [r8 + CE_Z_INDEX], eax
    b css_parse_inline_prop.done

css_parse_inline_prop.do_opacity:
    mov x0, x23
    mov x1, x24
    call _css_parse_f64
    cbz x8, css_parse_inline_prop.done
    cmp x8, x24
    b.hs css_parse_inline_prop.op_val
    ldrb w14, [x23, x8]
    cmp w14, #37
    b.ne css_parse_inline_prop.op_val
    adrp x16, f64_hundred
    ldr d16, [x16, :lo12:f64_hundred]
    fdiv d0, d0, d16
css_parse_inline_prop.op_val:
    adrp x16, f64_one
    ldr d16, [x16, :lo12:f64_one]
    fcmp d0, d16
    b.ge css_parse_inline_prop.op_full
    adrp x16, f64_zero
    ldr d16, [x16, :lo12:f64_zero]
    fcmp d0, d16
    b.le css_parse_inline_prop.op_min
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d0, d0, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt17
    mov w8, #0x80000000
.Lt17:
    cmp w8, #1
    b.ge css_parse_inline_prop.op_hi
    mov w8, #1
css_parse_inline_prop.op_hi:
    cmp w8, #254
    b.le css_parse_inline_prop.op_store
    mov w8, #254
css_parse_inline_prop.op_store:
    strb w8, [x19, #39]    // mov [rbx + NODE_OPACITY_OFF], al
    b css_parse_inline_prop.done
css_parse_inline_prop.op_min:
    mov w14, #1    // mov byte [rbx + NODE_OPACITY_OFF], 1
    strb w14, [x19, #39]
    b css_parse_inline_prop.done
css_parse_inline_prop.op_full:
    strb wzr, [x19, #39]    // mov byte [rbx + NODE_OPACITY_OFF], 0
    b css_parse_inline_prop.done

css_parse_inline_prop.do_box_shadow:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.bs_parse
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_HAS_SHADOW
    and w14, w14, #0xffffff7f
    str w14, [x19, #36]
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_SHADOW_INSET
    and w14, w14, #0xfdffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.bs_parse:
// Iterate comma-separated shadow layers (at paren depth 0), picking first VISIBLE layer!
// Skips alpha==0 layers (e.g. Tailwind ring-1: rgba(0,0,0,0) 0 0, ..., rgb(...) 0 0 0 1px inset)
    mov w5, #0    // layer_start = 0
css_parse_inline_prop.bs_layer_loop:
    cmp x5, x24
    b.hs css_parse_inline_prop.bs_no_visible
// Find end of current layer (top-level ',' or end of string)
    mov x9, x5
    mov w3, #0    // paren depth
css_parse_inline_prop.bs_find_comma:
    cmp x9, x24
    b.hs css_parse_inline_prop.bs_got_layer
    ldrb w8, [x23, x9]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_inline_prop.bsfc_rp
    add w3, w3, #1
    b css_parse_inline_prop.bsfc_inc
css_parse_inline_prop.bsfc_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_inline_prop.bsfc_cm
    cbz w3, css_parse_inline_prop.bsfc_inc
    sub w3, w3, #1
    b css_parse_inline_prop.bsfc_inc
css_parse_inline_prop.bsfc_cm:
    cbnz w3, css_parse_inline_prop.bsfc_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_parse_inline_prop.bs_got_layer
css_parse_inline_prop.bsfc_inc:
    add x9, x9, #1
    b css_parse_inline_prop.bs_find_comma

css_parse_inline_prop.bs_got_layer:
// Layer slice is [r14 + r9 .. r14 + r10)
// Scratch vars at [rsp+544..567] (disjoint from var_buf[512] at [rsp+32..543]!):
// [rsp+544]=sx, [rsp+548]=sy, [rsp+552]=blur, [rsp+556]=spread, [rsp+560]=inset, [rsp+564]=col
    str wzr, [x28, #544]
    str wzr, [x28, #548]
    str wzr, [x28, #552]
    str wzr, [x28, #556]
    str wzr, [x28, #560]
    ldr w8, [x19, #48]    // mov eax, [rbx + NODE_STYLE_FG]
    tst w8, #0xff000000
    b.ne css_parse_inline_prop.bs_def_col
    mov w8, #0x40000000
css_parse_inline_prop.bs_def_col:
    str w8, [x28, #564]    // default shadow color = currentColor (CSS Backgrounds 3!)

// Scan tokens in layer [r9 .. r10) for inset keyword & up to 4 px lengths
    stp x9, x5, [x28, #-16]!
    mov x10, x5    // cursor inside layer
    mov w0, #0    // num_idx = 0..3
css_parse_inline_prop.bs_tok_loop:
    cmp x10, x9
    b.hs css_parse_inline_prop.bs_tok_done
    ldrb w14, [x23, x10]
    cmp w14, #32
    b.ls css_parse_inline_prop.bs_tws
    mov x1, x10    // tok_start
    mov w3, #0
css_parse_inline_prop.bs_tscan:
    cmp x10, x9
    b.hs css_parse_inline_prop.bs_tend
    ldrb w8, [x23, x10]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_parse_inline_prop.bst_rp
    add w3, w3, #1
    b css_parse_inline_prop.bst_inc
css_parse_inline_prop.bst_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_parse_inline_prop.bst_sp
    cbz w3, css_parse_inline_prop.bst_inc
    sub w3, w3, #1
    b css_parse_inline_prop.bst_inc
css_parse_inline_prop.bst_sp:
    cbnz w3, css_parse_inline_prop.bst_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_inline_prop.bs_tend
css_parse_inline_prop.bst_inc:
    add x10, x10, #1
    b css_parse_inline_prop.bs_tscan
css_parse_inline_prop.bs_tws:
    add x10, x10, #1
    b css_parse_inline_prop.bs_tok_loop
css_parse_inline_prop.bs_tend:
// Token is [r14 + rsi .. r14 + r11)
    mov x8, x10
    sub x8, x8, x1    // tok_len
// Check "inset"
    cmp x8, #5
    b.ne css_parse_inline_prop.bs_chk_num
    stp x1, x0, [x28, #-16]!
    stp x9, x4, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x23, x1
    mov x1, x8
    adrp x2, cv_inset_kw
    add x2, x2, :lo12:cv_inset_kw
    mov w3, #5
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x4, x1, [x28], #16
    ldr x0, [x28], #8
    cbz w8, css_parse_inline_prop.bs_chk_num
    mov w14, #1
    str w14, [x28, #576]
    b css_parse_inline_prop.bs_tok_loop
css_parse_inline_prop.bs_chk_num:
    cmp w0, #4
    b.hs css_parse_inline_prop.bs_tok_loop
    ldrb w3, [x23, x1]
    and w14, w3, #0xff
    cmp w14, #45
    b.eq css_parse_inline_prop.bs_try_px
    and w14, w3, #0xff
    cmp w14, #46
    b.eq css_parse_inline_prop.bs_try_px
    and w14, w3, #0xff
    cmp w14, #99
    b.eq css_parse_inline_prop.bs_try_px
    and w14, w3, #0xff
    cmp w14, #67
    b.eq css_parse_inline_prop.bs_try_px
    and w14, w3, #0xff
    cmp w14, #48
    b.lo css_parse_inline_prop.bs_tok_loop
    and w14, w3, #0xff
    cmp w14, #57
    b.hi css_parse_inline_prop.bs_tok_loop
css_parse_inline_prop.bs_try_px:
    stp x4, x0, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x23, x1
    mov x3, x10
    sub x3, x3, x1
    mov x1, x3
    call css_parse_strict_signed_px
    ldp x10, x9, [x28], #16
    ldp x4, x0, [x28], #16
    cbz w2, css_parse_inline_prop.bs_tok_loop
    add x16, x28, x0, lsl #2
    str w8, [x16, #560]
    add w0, w0, #1
    b css_parse_inline_prop.bs_tok_loop

css_parse_inline_prop.bs_tok_done:
    ldr x9, [x28], #8    // layer_end
    ldr x5, [x28], #8    // layer_start

// Parse layer color via scan_shorthand_color on [r14 + r9 .. r14 + r10)
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    add x2, x28, #588
    call scan_shorthand_color
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8

// Check if this layer is visible: alpha > 0 AND (sx|sy|blur|spread) != 0!
    ldr w8, [x28, #564]
    tst w8, #0xff000000
    b.eq css_parse_inline_prop.bs_next_layer
    ldr w3, [x28, #544]
    ldr w15, [x28, #548]
    orr w3, w3, w15
    ldr w15, [x28, #552]
    orr w3, w3, w15
    ldr w15, [x28, #556]
    orr w3, w3, w15
    cbz w3, css_parse_inline_prop.bs_next_layer

// Found visible shadow layer — commit it!
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_HAS_SHADOW
    orr w14, w14, #0x80
    str w14, [x19, #36]
    ldr w8, [x28, #544]
    str w8, [x4, #16]    // mov [r8 + CE_SHADOW_X], eax
    ldr w8, [x28, #548]
    str w8, [x4, #20]    // mov [r8 + CE_SHADOW_Y], eax
    ldr w8, [x28, #552]
    str w8, [x4, #24]    // mov [r8 + CE_SHADOW_BLUR], eax
    ldr w8, [x28, #556]
    str w8, [x4, #308]    // mov [r8 + CE_SHADOW_SPREAD], eax
    ldr w8, [x28, #564]
    str w8, [x4, #28]    // mov [r8 + CE_SHADOW_COL], eax
    ldr w14, [x28, #560]
    cbz w14, css_parse_inline_prop.bs_clr_inset
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_SHADOW_INSET
    orr w14, w14, #0x2000000
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.bs_clr_inset:
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_SHADOW_INSET
    and w14, w14, #0xfdffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.bs_next_layer:
    add x5, x9, #1    // advance past ','
    b css_parse_inline_prop.bs_layer_loop

css_parse_inline_prop.bs_no_visible:
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_HAS_SHADOW
    and w14, w14, #0xffffff7f
    str w14, [x19, #36]
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_SHADOW_INSET
    and w14, w14, #0xfdffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_box_sizing:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_border_box
    add x2, x2, :lo12:cv_border_box
    mov w3, #10
    call str_eq_ci
    cbz w8, css_parse_inline_prop.bsz_chk_inh
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_BOX_BORDER
    orr w14, w14, #0x40
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.bsz_chk_inh:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_inherit
    add x2, x2, :lo12:cv_inherit
    mov w3, #7
    call str_eq_ci
    cbz w8, css_parse_inline_prop.bsz_content
    adrp x16, g_css_cur_parent
    ldr x8, [x16, :lo12:g_css_cur_parent]
    cbz x8, css_parse_inline_prop.bsz_content
    ldr w14, [x8, #36]    // test dword [rax + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.eq css_parse_inline_prop.bsz_content
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_BOX_BORDER
    orr w14, w14, #0x40
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.bsz_content:
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_BOX_BORDER
    and w14, w14, #0xffffffbf
    str w14, [x19, #36]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_transform:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_parse_inline_prop.done
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, css_parse_inline_prop.tr_scan_init
    str wzr, [x4, #32]    // mov dword [r8 + CE_TX], 0
    str wzr, [x4, #36]    // mov dword [r8 + CE_TY], 0
    str wzr, [x4, #264]    // mov dword [r8 + CE_TX_PCT], 0
    str wzr, [x4, #268]    // mov dword [r8 + CE_TY_PCT], 0
    str wzr, [x4, #288]    // mov dword [r8 + CE_SCALE_X], 0
    str wzr, [x4, #292]    // mov dword [r8 + CE_SCALE_Y], 0
    ldrb w14, [x4, #251]    // and byte [r8 + CE_EXTRA_FLAGS], ~CEEF_HAS_TX_PCT
    and w14, w14, #0xffffff7f
    strb w14, [x4, #251]
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_ROTATED
    and w14, w14, #0xdfffffff
    str w14, [x4, #80]
    b css_parse_inline_prop.done
css_parse_inline_prop.tr_scan_init:
    ldr w14, [x4, #80]    // and dword [r8 + CE_POS_MASK], ~CEPM_ROTATED
    and w14, w14, #0xdfffffff
    str w14, [x4, #80]
    mov w5, #0
css_parse_inline_prop.tr_scan:
    cmp x5, x24
    b.hs css_parse_inline_prop.done
// translate3d(
    add x8, x5, #12
    cmp x8, x24
    b.hi css_parse_inline_prop.tr_chk_txy
    stp x5, x4, [x28, #-16]!
    add x0, x23, x5
    adrp x1, cv_translate3d_lp
    add x1, x1, :lo12:cv_translate3d_lp
    mov w2, #12
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbz x8, css_parse_inline_prop.tr_3d
css_parse_inline_prop.tr_chk_txy:
// translate(
    add x8, x5, #10
    cmp x8, x24
    b.hi css_parse_inline_prop.tr_chk_sc
    stp x5, x4, [x28, #-16]!
    add x0, x23, x5
    adrp x1, cv_translate_lp
    add x1, x1, :lo12:cv_translate_lp
    mov w2, #10
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbz x8, css_parse_inline_prop.tr_xy
// translateX( / translateY(
    add x8, x5, #11
    cmp x8, x24
    b.hi css_parse_inline_prop.tr_chk_sc
    stp x5, x4, [x28, #-16]!
    add x0, x23, x5
    adrp x1, cv_translatex_lp
    add x1, x1, :lo12:cv_translatex_lp
    mov w2, #11
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbz x8, css_parse_inline_prop.tr_x
    stp x5, x4, [x28, #-16]!
    add x0, x23, x5
    adrp x1, cv_translatey_lp
    add x1, x1, :lo12:cv_translatey_lp
    mov w2, #11
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbz x8, css_parse_inline_prop.tr_y
css_parse_inline_prop.tr_chk_sc:
// rotate( -> mark CEPM_ROTATED (e.g. rotated corner ribbons)
    add x8, x5, #7
    cmp x8, x24
    b.hi css_parse_inline_prop.tr_chk_sc2
    stp x5, x4, [x28, #-16]!
    add x0, x23, x5
    adrp x1, cv_rotate_lp
    add x1, x1, :lo12:cv_rotate_lp
    mov w2, #7
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbnz x8, css_parse_inline_prop.tr_chk_sc2
    ldr w14, [x4, #80]    // or dword [r8 + CE_POS_MASK], CEPM_ROTATED
    orr w14, w14, #0x20000000
    str w14, [x4, #80]
    add x5, x5, #7
    b css_parse_inline_prop.tr_scan
css_parse_inline_prop.tr_chk_sc2:
// scale( / scaleX( / scaleY(
    add x8, x5, #6
    cmp x8, x24
    b.hi css_parse_inline_prop.tr_next
    stp x5, x4, [x28, #-16]!
    add x0, x23, x5
    adrp x1, cv_scale_lp
    add x1, x1, :lo12:cv_scale_lp
    mov w2, #6
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbz x8, css_parse_inline_prop.tr_sc
    add x8, x5, #7
    cmp x8, x24
    b.hi css_parse_inline_prop.tr_next
    stp x5, x4, [x28, #-16]!
    add x0, x23, x5
    adrp x1, cv_scalex_lp
    add x1, x1, :lo12:cv_scalex_lp
    mov w2, #7
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbz x8, css_parse_inline_prop.tr_scx
    stp x5, x4, [x28, #-16]!
    add x0, x23, x5
    adrp x1, cv_scaley_lp
    add x1, x1, :lo12:cv_scaley_lp
    mov w2, #7
    call str_casecmp
    ldp x5, x4, [x28], #16
    cbz x8, css_parse_inline_prop.tr_scy
css_parse_inline_prop.tr_next:
    add x5, x5, #1
    b css_parse_inline_prop.tr_scan

css_parse_inline_prop.tr_3d:
    add x5, x5, #12
    b css_parse_inline_prop.tr_xy_body
css_parse_inline_prop.tr_xy:
    add x5, x5, #10
css_parse_inline_prop.tr_xy_body:
    mov x9, x5
css_parse_inline_prop.tr_fcm:
    cmp x9, x24
    b.hs css_parse_inline_prop.done
    ldrb w14, [x23, x9]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_parse_inline_prop.tr_got_cm
    and w14, w8, #0xff
    cmp w14, #41
    b.eq css_parse_inline_prop.tr_only_x
    add x9, x9, #1
    b css_parse_inline_prop.tr_fcm
css_parse_inline_prop.tr_only_x:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_store_tx
    ldp x9, x4, [x28], #16
    add x5, x9, #1
    b css_parse_inline_prop.tr_scan
css_parse_inline_prop.tr_got_cm:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_store_tx
    ldp x9, x4, [x28], #16
    add x5, x9, #1
    mov x9, x5
css_parse_inline_prop.tr_frp:
    cmp x9, x24
    b.hs css_parse_inline_prop.tr_ev_y
    ldrb w14, [x23, x9]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_parse_inline_prop.tr_ev_y
    and w14, w8, #0xff
    cmp w14, #41
    b.eq css_parse_inline_prop.tr_ev_y
    add x9, x9, #1
    b css_parse_inline_prop.tr_frp
css_parse_inline_prop.tr_ev_y:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_store_ty
    ldp x9, x4, [x28], #16
// Advance past ')'
    mov x5, x9
css_parse_inline_prop.tr_skip_rp:
    cmp x5, x24
    b.hs css_parse_inline_prop.done
    ldrb w14, [x23, x5]
    cmp w14, #41
    b.eq css_parse_inline_prop.tr_next
    add x5, x5, #1
    b css_parse_inline_prop.tr_skip_rp

css_parse_inline_prop.tr_x:
    add x5, x5, #11
    mov x9, x5
css_parse_inline_prop.trx_rp:
    cmp x9, x24
    b.hs css_parse_inline_prop.trx_ev
    ldrb w14, [x23, x9]
    cmp w14, #41
    b.eq css_parse_inline_prop.trx_ev
    add x9, x9, #1
    b css_parse_inline_prop.trx_rp
css_parse_inline_prop.trx_ev:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_store_tx
    ldp x9, x4, [x28], #16
    add x5, x9, #1
    b css_parse_inline_prop.tr_scan

css_parse_inline_prop.tr_y:
    add x5, x5, #11
    mov x9, x5
css_parse_inline_prop.try_rp:
    cmp x9, x24
    b.hs css_parse_inline_prop.try_ev
    ldrb w14, [x23, x9]
    cmp w14, #41
    b.eq css_parse_inline_prop.try_ev
    add x9, x9, #1
    b css_parse_inline_prop.try_rp
css_parse_inline_prop.try_ev:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_store_ty
    ldp x9, x4, [x28], #16
    add x5, x9, #1
    b css_parse_inline_prop.tr_scan

css_parse_inline_prop.tr_sc:
    add x5, x5, #6
    mov x9, x5
css_parse_inline_prop.trsc_end:
    cmp x9, x24
    b.hs css_parse_inline_prop.trsc_ev
    ldrb w14, [x23, x9]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_parse_inline_prop.trsc_2
    and w14, w8, #0xff
    cmp w14, #41
    b.eq css_parse_inline_prop.trsc_ev
    add x9, x9, #1
    b css_parse_inline_prop.trsc_end
css_parse_inline_prop.trsc_ev:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_parse_scale_1000
    ldp x9, x4, [x28], #16
    str w8, [x4, #288]    // mov [r8 + CE_SCALE_X], eax
    str w8, [x4, #292]    // mov [r8 + CE_SCALE_Y], eax
    add x5, x9, #1
    b css_parse_inline_prop.tr_scan
css_parse_inline_prop.trsc_2:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_parse_scale_1000
    ldp x9, x4, [x28], #16
    str w8, [x4, #288]    // mov [r8 + CE_SCALE_X], eax
    add x5, x9, #1
    mov x9, x5
css_parse_inline_prop.trsc2_rp:
    cmp x9, x24
    b.hs css_parse_inline_prop.trsc2_ev
    ldrb w14, [x23, x9]
    cmp w14, #41
    b.eq css_parse_inline_prop.trsc2_ev
    add x9, x9, #1
    b css_parse_inline_prop.trsc2_rp
css_parse_inline_prop.trsc2_ev:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_parse_scale_1000
    ldp x9, x4, [x28], #16
    str w8, [x4, #292]    // mov [r8 + CE_SCALE_Y], eax
    add x5, x9, #1
    b css_parse_inline_prop.tr_scan

css_parse_inline_prop.tr_scx:
    add x5, x5, #7
    mov x9, x5
css_parse_inline_prop.tscx_rp:
    cmp x9, x24
    b.hs css_parse_inline_prop.tscx_ev
    ldrb w14, [x23, x9]
    cmp w14, #41
    b.eq css_parse_inline_prop.tscx_ev
    add x9, x9, #1
    b css_parse_inline_prop.tscx_rp
css_parse_inline_prop.tscx_ev:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_parse_scale_1000
    ldp x9, x4, [x28], #16
    str w8, [x4, #288]    // mov [r8 + CE_SCALE_X], eax
    add x5, x9, #1
    b css_parse_inline_prop.tr_scan

css_parse_inline_prop.tr_scy:
    add x5, x5, #7
    mov x9, x5
css_parse_inline_prop.tscy_rp:
    cmp x9, x24
    b.hs css_parse_inline_prop.tscy_ev
    ldrb w14, [x23, x9]
    cmp w14, #41
    b.eq css_parse_inline_prop.tscy_ev
    add x9, x9, #1
    b css_parse_inline_prop.tscy_rp
css_parse_inline_prop.tscy_ev:
    stp x9, x4, [x28, #-16]!
    add x0, x23, x5
    mov x1, x9
    sub x1, x1, x5
    call _css_parse_scale_1000
    ldp x9, x4, [x28], #16
    str w8, [x4, #292]    // mov [r8 + CE_SCALE_Y], eax
    add x5, x9, #1
    b css_parse_inline_prop.tr_scan

css_parse_inline_prop.do_float:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_left
    add x2, x2, :lo12:cv_left
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.fl_left
    mov x0, x23
    mov x1, x24
    adrp x2, cv_right
    add x2, x2, :lo12:cv_right
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.fl_right
    mov x0, x23
    mov x1, x24
    adrp x2, cv_inherit
    add x2, x2, :lo12:cv_inherit
    mov w3, #7
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.fl_inherit
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~(NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT)
    and w14, w14, #0xfffcffff
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.fl_inherit:
    adrp x16, g_css_cur_parent
    ldr x8, [x16, :lo12:g_css_cur_parent]
    cbz x8, css_parse_inline_prop.done
    ldr w8, [x8, #36]    // mov eax, [rax + NODE_FLAGS]
    and w8, w8, #0x30000    // and eax, (NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT)
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~(NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT)
    and w14, w14, #0xfffcffff
    str w14, [x19, #36]
    ldr w14, [x19, #36]    // or [rbx + NODE_FLAGS], eax
    orr w14, w14, w8
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.fl_left:
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_FLOAT_RIGHT
    and w14, w14, #0xfffdffff
    str w14, [x19, #36]
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_FLOAT_LEFT
    orr w14, w14, #0x10000
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.fl_right:
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_FLOAT_LEFT
    and w14, w14, #0xfffeffff
    str w14, [x19, #36]
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_FLOAT_RIGHT
    orr w14, w14, #0x20000
    str w14, [x19, #36]
    b css_parse_inline_prop.done

css_parse_inline_prop.do_clear:
    mov x0, x23
    mov x1, x24
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_parse_inline_prop.cl_none
    ldr w14, [x19, #36]    // or dword [rbx + NODE_FLAGS], NFLAG_CLEAR_BOTH
    orr w14, w14, #0x40000
    str w14, [x19, #36]
    b css_parse_inline_prop.done
css_parse_inline_prop.cl_none:
    ldr w14, [x19, #36]    // and dword [rbx + NODE_FLAGS], ~NFLAG_CLEAR_BOTH
    and w14, w14, #0xfffbffff
    str w14, [x19, #36]

css_parse_inline_prop.done:
    ldr x8, [x28, #24]
    adrp x16, g_css_cur_node_ptr
    str x8, [x16, :lo12:g_css_cur_node_ptr]
    add x28, x28, #600
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Helpers for transform translate/scale (use g_css_cur_ext)
_css_store_tx:
    str x19, [x28, #-8]!
    adrp x16, g_css_cur_ext
    ldr x19, [x16, :lo12:g_css_cur_ext]
    cbz x19, _css_store_tx.done
    call css_parse_atom_len_ex
    cmp w2, #2
    b.eq _css_store_tx.pct
    cmp w2, #1
    b.ne _css_store_tx.done
    str w8, [x19, #32]    // mov [rbx + CE_TX], eax
    b _css_store_tx.done
_css_store_tx.pct:
// rax = signed pct * 100 -> divide by 100
    asr x2, x8, #63
    mov w3, #100
    mov x15, x3
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    str w8, [x19, #264]    // mov [rbx + CE_TX_PCT], eax
    ldrb w14, [x19, #251]    // or byte [rbx + CE_EXTRA_FLAGS], CEEF_HAS_TX_PCT
    orr w14, w14, #0x80
    strb w14, [x19, #251]
_css_store_tx.done:
    ldr x19, [x28], #8
    return

_css_store_ty:
    str x19, [x28, #-8]!
    adrp x16, g_css_cur_ext
    ldr x19, [x16, :lo12:g_css_cur_ext]
    cbz x19, _css_store_ty.done
    call css_parse_atom_len_ex
    cmp w2, #2
    b.eq _css_store_ty.pct
    cmp w2, #1
    b.ne _css_store_ty.done
    str w8, [x19, #36]    // mov [rbx + CE_TY], eax
    b _css_store_ty.done
_css_store_ty.pct:
    asr x2, x8, #63
    mov w3, #100
    mov x15, x3
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    str w8, [x19, #268]    // mov [rbx + CE_TY_PCT], eax
    ldrb w14, [x19, #251]    // or byte [rbx + CE_EXTRA_FLAGS], CEEF_HAS_TX_PCT
    orr w14, w14, #0x80
    strb w14, [x19, #251]
_css_store_ty.done:
    ldr x19, [x28], #8
    return

_css_parse_scale_1000:
    call trim_ws
    mov x0, x8
    mov x1, x2
    call css_parse_atom_len_ex
    cmp w2, #3
    b.eq _css_parse_scale_1000.ret    // already val * 1000
    cmp w2, #2
    b.eq _css_parse_scale_1000.pct    // pct * 100 -> * 10 = factor * 1000
    cmp w2, #1
    b.eq _css_parse_scale_1000.zero
    mov w8, #1000
    return
_css_parse_scale_1000.pct:
    mov w13, #10
    mul w8, w8, w13
    return
_css_parse_scale_1000.zero:
    mov w8, #0
_css_parse_scale_1000.ret:
    return

// ============================================================================
// Internal: css_strip_val_comments(rdi=src, rsi=len, rdx=dst, rcx=cap) -> rax=out_len
// ============================================================================
css_strip_val_comments:
    mov w4, #0
    mov w5, #0
    mov w9, #0
css_strip_val_comments.loop:
    cmp x4, x1
    b.hs css_strip_val_comments.done
    ldrb w8, [x0, x4]
    cbnz w9, css_strip_val_comments.in_q
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_strip_val_comments.set_q
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_strip_val_comments.set_q
    and w14, w8, #0xff
    cmp w14, #47
    b.ne css_strip_val_comments.emit
    add x10, x4, #1
    cmp x10, x1
    b.hs css_strip_val_comments.emit
    ldrb w14, [x0, x10]
    cmp w14, #42
    b.ne css_strip_val_comments.emit
    add x4, x4, #2
css_strip_val_comments.cmt:
    add x10, x4, #1
    cmp x10, x1
    b.hs css_strip_val_comments.done
    ldrb w14, [x0, x4]
    cmp w14, #42
    b.ne css_strip_val_comments.cmt_inc
    ldrb w14, [x0, x10]
    cmp w14, #47
    b.ne css_strip_val_comments.cmt_inc
    add x4, x4, #2
    cmp x5, x3
    b.hs css_strip_val_comments.loop
    mov w14, #32
    strb w14, [x2, x5]
    add x5, x5, #1
    b css_strip_val_comments.loop
css_strip_val_comments.cmt_inc:
    add x4, x4, #1
    b css_strip_val_comments.cmt
css_strip_val_comments.set_q:
    mov w9, w8
    b css_strip_val_comments.emit
css_strip_val_comments.in_q:
    cmp w8, w9
    b.ne css_strip_val_comments.emit
    mov w9, #0
css_strip_val_comments.emit:
    cmp x5, x3
    b.hs css_strip_val_comments.inc
    strb w8, [x2, x5]
    add x5, x5, #1
css_strip_val_comments.inc:
    add x4, x4, #1
    b css_strip_val_comments.loop
css_strip_val_comments.done:
    mov x8, x5
    return

// ============================================================================
// Internal: css_apply_decls_mode(rdi=node_ptr, rsi=decl_ptr, rdx=decl_len, ecx=imp_mode)
// imp_mode: 0=normal only, 1=!important only, 2=all, 3=custom properties (--*) only!
// Safely skips nested CSS4 { ... } blocks so parent rules only apply own declarations!
// ============================================================================
css_apply_decls:
    mov w3, #2
css_apply_decls_mode:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #4096    // [rsp+0]=imp_mode, [rsp+24..4119]=clean_val_buf[4096]
    sub x28, x28, #24
    str w3, [x28]
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, #0

css_apply_decls_mode.loop:
    cmp x23, x22
    b.hs css_apply_decls_mode.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_apply_decls_mode.inc
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_apply_decls_mode.inc
    and w14, w8, #0xff
    cmp w14, #125
    b.eq css_apply_decls_mode.inc
    and w14, w8, #0xff
    cmp w14, #47
    b.ne css_apply_decls_mode.prop_start
    add x3, x23, #1
    cmp x3, x22
    b.hs css_apply_decls_mode.prop_start
    ldrb w14, [x21, x3]
    cmp w14, #42
    b.ne css_apply_decls_mode.prop_start
    add x23, x23, #2
css_apply_decls_mode.skip_cmt:
    add x3, x23, #1
    cmp x3, x22
    b.hs css_apply_decls_mode.done
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne css_apply_decls_mode.sc_inc
    ldrb w14, [x21, x3]
    cmp w14, #47
    b.ne css_apply_decls_mode.sc_inc
    add x23, x23, #2
    b css_apply_decls_mode.loop
css_apply_decls_mode.sc_inc:
    add x23, x23, #1
    b css_apply_decls_mode.skip_cmt

css_apply_decls_mode.inc:
    add x23, x23, #1
    b css_apply_decls_mode.loop

css_apply_decls_mode.prop_start:
    mov x24, x23
// If starts with '&' or '@' -> nested rule/at-rule! Skip to matching '}' or ';'
    and w14, w8, #0xff
    cmp w14, #38
    b.eq css_apply_decls_mode.skip_nested_stmt
    and w14, w8, #0xff
    cmp w14, #64
    b.eq css_apply_decls_mode.skip_nested_stmt

css_apply_decls_mode.find_colon:
    cmp x23, x22
    b.hs css_apply_decls_mode.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_apply_decls_mode.fc_noesc
    add x23, x23, #2
    b css_apply_decls_mode.find_colon
css_apply_decls_mode.fc_noesc:
    and w14, w8, #0xff
    cmp w14, #123
    b.eq css_apply_decls_mode.skip_nested_block    // nested selector block (e.g. ".child { ... }")!
    and w14, w8, #0xff
    cmp w14, #58
    b.eq css_apply_decls_mode.got_colon
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_apply_decls_mode.inc
    add x23, x23, #1
    b css_apply_decls_mode.find_colon

css_apply_decls_mode.skip_nested_stmt:
// Scan until '{' (then balance braces) or ';'
    mov w2, #0
css_apply_decls_mode.sns_loop:
    cmp x23, x22
    b.hs css_apply_decls_mode.done
    ldrb w8, [x21, x23]
    cbnz w2, css_apply_decls_mode.sns_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_apply_decls_mode.sns_ne
    add x23, x23, #2
    b css_apply_decls_mode.sns_loop
css_apply_decls_mode.sns_ne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_apply_decls_mode.sns_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_apply_decls_mode.sns_sq
    and w14, w8, #0xff
    cmp w14, #123
    b.eq css_apply_decls_mode.skip_nested_block
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_apply_decls_mode.inc
    add x23, x23, #1
    b css_apply_decls_mode.sns_loop
css_apply_decls_mode.sns_sq:
    mov w2, w8
    add x23, x23, #1
    b css_apply_decls_mode.sns_loop
css_apply_decls_mode.sns_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_apply_decls_mode.sns_qe
    add x23, x23, #2
    b css_apply_decls_mode.sns_loop
css_apply_decls_mode.sns_qe:
    cmp w8, w2
    b.ne css_apply_decls_mode.sns_qi
    mov w2, #0
css_apply_decls_mode.sns_qi:
    add x23, x23, #1
    b css_apply_decls_mode.sns_loop

css_apply_decls_mode.skip_nested_block:
    add x23, x23, #1    // past '{'
    mov w3, #1
    mov w2, #0
css_apply_decls_mode.snb_loop:
    cmp x23, x22
    b.hs css_apply_decls_mode.done
    ldrb w8, [x21, x23]
    cbnz w2, css_apply_decls_mode.snb_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_apply_decls_mode.snb_ne
    add x23, x23, #2
    b css_apply_decls_mode.snb_loop
css_apply_decls_mode.snb_ne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_apply_decls_mode.snb_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_apply_decls_mode.snb_sq
    and w14, w8, #0xff
    cmp w14, #123
    b.ne css_apply_decls_mode.snb_rb
    add w3, w3, #1
    add x23, x23, #1
    b css_apply_decls_mode.snb_loop
css_apply_decls_mode.snb_rb:
    and w14, w8, #0xff
    cmp w14, #125
    b.ne css_apply_decls_mode.snb_inc
    sub w3, w3, #1
    adds x23, x23, #1
    b.ne css_apply_decls_mode.snb_loop
    b css_apply_decls_mode.loop
css_apply_decls_mode.snb_sq:
    mov w2, w8
css_apply_decls_mode.snb_inc:
    add x23, x23, #1
    b css_apply_decls_mode.snb_loop
css_apply_decls_mode.snb_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_apply_decls_mode.snb_qe
    add x23, x23, #2
    b css_apply_decls_mode.snb_loop
css_apply_decls_mode.snb_qe:
    cmp w8, w2
    b.ne css_apply_decls_mode.snb_inc
    mov w2, #0
    add x23, x23, #1
    b css_apply_decls_mode.snb_loop

css_apply_decls_mode.got_colon:
    mov x4, x23
    sub x4, x4, x24    // prop_len
    add x23, x23, #1    // skip ':'
    mov x5, x23    // val_start
    mov w3, #0    // paren depth
    mov w2, #0    // quote char
    mov w10, #0    // has_comment
css_apply_decls_mode.find_semi:
    cmp x23, x22
    b.hs css_apply_decls_mode.got_val
    ldrb w8, [x21, x23]
    cbnz w2, css_apply_decls_mode.fs_in_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_apply_decls_mode.fs_no_esc
    add x23, x23, #2    // Acid2: error: \}; skips \} safely!
    b css_apply_decls_mode.find_semi
css_apply_decls_mode.fs_no_esc:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_apply_decls_mode.fs_set_q
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_apply_decls_mode.fs_set_q
    and w14, w8, #0xff
    cmp w14, #47
    b.ne css_apply_decls_mode.fs_no_cmt
    add x9, x23, #1
    cmp x9, x22
    b.hs css_apply_decls_mode.fs_no_cmt
    ldrb w14, [x21, x9]
    cmp w14, #42
    b.ne css_apply_decls_mode.fs_no_cmt
    mov w10, #1
    add x23, x23, #2
css_apply_decls_mode.fs_cmt:
    add x9, x23, #1
    cmp x9, x22
    b.hs css_apply_decls_mode.got_val
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne css_apply_decls_mode.fs_cmt_inc
    ldrb w14, [x21, x9]
    cmp w14, #47
    b.ne css_apply_decls_mode.fs_cmt_inc
    add x23, x23, #2
    b css_apply_decls_mode.find_semi
css_apply_decls_mode.fs_cmt_inc:
    add x23, x23, #1
    b css_apply_decls_mode.fs_cmt
css_apply_decls_mode.fs_no_cmt:
    and w14, w8, #0xff
    cmp w14, #123
    b.eq css_apply_decls_mode.skip_nested_block    // e.g. ":hover { ... }" or "a:hover { ... }" inside parent!
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_apply_decls_mode.fs_chk_rp
    add w3, w3, #1
    b css_apply_decls_mode.fs_inc
css_apply_decls_mode.fs_chk_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_apply_decls_mode.fs_chk_semi
    cbz w3, css_apply_decls_mode.fs_inc
    sub w3, w3, #1
    b css_apply_decls_mode.fs_inc
css_apply_decls_mode.fs_chk_semi:
    cbnz w3, css_apply_decls_mode.fs_inc
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_apply_decls_mode.got_val
    b css_apply_decls_mode.fs_inc
css_apply_decls_mode.fs_set_q:
    mov w2, w8
    b css_apply_decls_mode.fs_inc
css_apply_decls_mode.fs_in_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_apply_decls_mode.fs_qend
    add x23, x23, #2
    b css_apply_decls_mode.find_semi
css_apply_decls_mode.fs_qend:
    cmp w8, w2
    b.ne css_apply_decls_mode.fs_inc
    mov w2, #0
css_apply_decls_mode.fs_inc:
    add x23, x23, #1
    b css_apply_decls_mode.find_semi

css_apply_decls_mode.got_val:
    mov x9, x23
    sub x9, x9, x5
    add x8, x21, x5
    cbz w10, css_apply_decls_mode.val_clean
    str x4, [x28, #-8]!
    mov x0, x8
    mov x1, x9
    add x2, x28, #32
    mov w3, #4095
    call css_strip_val_comments
    ldr x4, [x28], #8
    mov x9, x8
    add x8, x28, #24
css_apply_decls_mode.val_clean:
// Filter by imp_mode (3 = custom props "--*" ONLY!)
    ldr w10, [x28]
    cmp w10, #3
    b.ne css_apply_decls_mode.chk_imp_filter
// Only allow "--*" custom properties in pass 3
    cmp x4, #3
    b.lo css_apply_decls_mode.loop
    ldrb w14, [x21, x24]
    cmp w14, #45
    b.ne css_apply_decls_mode.loop
    add x16, x21, x24
    ldrb w14, [x16, #1]
    cmp w14, #45
    b.ne css_apply_decls_mode.loop
    str x4, [x28, #-8]!
    mov x0, x8
    mov x1, x9
    call strip_important_strict
    ldr x4, [x28], #8
    cmn w3, #1
    b.eq css_apply_decls_mode.loop
    b css_apply_decls_mode.call_prop

css_apply_decls_mode.chk_imp_filter:
// When imp_mode is 0 (normal) or 1 (!important), SKIP "--*" custom properties!
// Pass 3a (imp_mode == 3) ALREADY evaluated all "--*" custom properties in full cascade order,
// so re-running low-specificity "* { --tw-shadow: 0 0 #0000 }" here would clobber higher-specificity vars!
    cmp w10, #2
    b.eq css_apply_decls_mode.chk_imp_go
    cmp x4, #3
    b.lo css_apply_decls_mode.chk_imp_go
    ldrb w14, [x21, x24]
    cmp w14, #45
    b.ne css_apply_decls_mode.chk_imp_go
    add x16, x21, x24
    ldrb w14, [x16, #1]
    cmp w14, #45
    b.eq css_apply_decls_mode.loop
css_apply_decls_mode.chk_imp_go:
    str x4, [x28, #-8]!
    mov x0, x8
    mov x1, x9
    call strip_important_strict
    ldr x4, [x28], #8
    cmn w3, #1
    b.eq css_apply_decls_mode.loop
    ldr w10, [x28]
    cmp w10, #2
    b.eq css_apply_decls_mode.call_prop
    cmp w3, w10
    b.ne css_apply_decls_mode.loop
css_apply_decls_mode.call_prop:
    mov x5, x2
    mov x0, x19
    add x1, x21, x24
    mov x2, x4
    mov x3, x8
    mov x4, x5
    call css_parse_inline_prop
    b css_apply_decls_mode.loop

css_apply_decls_mode.done:
    add x28, x28, #4096
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: css_strip_pseudo(rdi=sel_ptr, rsi=sel_len) -> eax=pseudo(0|1|2), rdx=new_len
// Strips trailing ::before / :before (->1) or ::after / :after (->2).
// ============================================================================
css_strip_pseudo:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    cmp x21, #8
    b.lo css_strip_pseudo.chk_b1
    add x0, x19, x21
    sub x0, x0, #8
    adrp x1, cv_before2
    add x1, x1, :lo12:cv_before2
    mov w2, #8
    call str_casecmp
    cbnz x8, css_strip_pseudo.chk_b1
    sub x21, x21, #8
    mov w8, #1
    b css_strip_pseudo.ret
css_strip_pseudo.chk_b1:
    cmp x21, #7
    b.lo css_strip_pseudo.chk_a1
    add x0, x19, x21
    sub x0, x0, #7
    adrp x1, cv_before1
    add x1, x1, :lo12:cv_before1
    mov w2, #7
    call str_casecmp
    cbnz x8, css_strip_pseudo.chk_a2
    sub x21, x21, #7
    mov w8, #1
    b css_strip_pseudo.ret
css_strip_pseudo.chk_a2:
    add x0, x19, x21
    sub x0, x0, #7
    adrp x1, cv_after2
    add x1, x1, :lo12:cv_after2
    mov w2, #7
    call str_casecmp
    cbnz x8, css_strip_pseudo.chk_a1
    sub x21, x21, #7
    mov w8, #2
    b css_strip_pseudo.ret
css_strip_pseudo.chk_a1:
    cmp x21, #6
    b.lo css_strip_pseudo.none
    add x0, x19, x21
    sub x0, x0, #6
    adrp x1, cv_after1
    add x1, x1, :lo12:cv_after1
    mov w2, #6
    call str_casecmp
    cbnz x8, css_strip_pseudo.none
    sub x21, x21, #6
    mov w8, #2
    b css_strip_pseudo.ret
css_strip_pseudo.none:
    mov w8, #0
css_strip_pseudo.ret:
    mov x2, x21
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: css_extract_content(rdi=decl_ptr, rsi=decl_len, rdx=out_ptr_ptr, rcx=out_len_ptr) -> eax=1/0
// ============================================================================
css_extract_content:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov x23, x2
    mov x24, x3
    mov w19, #0
css_extract_content.scan:
    add x8, x19, #7
    cmp x8, x22
    b.hi css_extract_content.miss
    add x0, x21, x19
    adrp x1, cp_content
    add x1, x1, :lo12:cp_content
    mov w2, #7
    call str_casecmp
    cbz x8, css_extract_content.found_key
    add x19, x19, #1
    b css_extract_content.scan
css_extract_content.found_key:
    add x19, x19, #7
css_extract_content.f_colon:
    cmp x19, x22
    b.hs css_extract_content.miss
    ldrb w14, [x21, x19]
    cmp w14, #58
    b.eq css_extract_content.f_quote
    add x19, x19, #1
    b css_extract_content.f_colon
css_extract_content.f_quote:
    add x19, x19, #1
css_extract_content.fq_ws:
    cmp x19, x22
    b.hs css_extract_content.miss
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_extract_content.fq_ws_inc
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_extract_content.miss
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_extract_content.got_q
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_extract_content.got_q
// Check "content: none" or "content: normal" (returns eax = 2!)
    add x8, x19, #4
    cmp x8, x22
    b.hi css_extract_content.fq_loop
    add x0, x21, x19
    adrp x1, cv_none
    add x1, x1, :lo12:cv_none
    mov w2, #4
    call str_casecmp
    cbz x8, css_extract_content.chk_none_end
    add x8, x19, #6
    cmp x8, x22
    b.hi css_extract_content.fq_loop
    add x0, x21, x19
    adrp x1, cv_normal
    add x1, x1, :lo12:cv_normal
    mov w2, #6
    call str_casecmp
    cbnz x8, css_extract_content.fq_loop
    add x8, x19, #6
    b css_extract_content.chk_kw_end
css_extract_content.chk_none_end:
    add x8, x19, #4
css_extract_content.chk_kw_end:
    cmp x8, x22
    b.hs css_extract_content.ret_none
    ldrb w3, [x21, x8]
    and w14, w3, #0xff
    cmp w14, #32
    b.ls css_extract_content.ret_none
    and w14, w3, #0xff
    cmp w14, #59
    b.eq css_extract_content.ret_none
    and w14, w3, #0xff
    cmp w14, #33
    b.eq css_extract_content.ret_none
    b css_extract_content.fq_loop
css_extract_content.ret_none:
    mov w8, #2
    b css_extract_content.ret
css_extract_content.fq_ws_inc:
    add x19, x19, #1
    b css_extract_content.fq_ws
css_extract_content.fq_loop:
    cmp x19, x22
    b.hs css_extract_content.miss
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_extract_content.miss
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_extract_content.got_q
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_extract_content.got_q
    add x19, x19, #1
    b css_extract_content.fq_loop
css_extract_content.got_q:
    bfi x2, x8, #0, #8
    add x19, x19, #1
    mov x4, x19
css_extract_content.fq_end:
    cmp x19, x22
    b.hs css_extract_content.miss
    ldrb w14, [x21, x19]
    and w15, w2, #0xff
    cmp w14, w15
    b.eq css_extract_content.got_str
    add x19, x19, #1
    b css_extract_content.fq_end
css_extract_content.got_str:
    add x8, x21, x4
    mov x3, x19
    sub x3, x3, x4    // raw_len
// Decode CSS backslash hex escape (e.g. content: "\25b3" -> UTF-8 △) if present!
    cmp x3, #2
    b.lo css_extract_content.gs_raw
    ldrb w14, [x8]
    cmp w14, #92
    b.ne css_extract_content.gs_raw
// Parse 1..6 hex digits after '\'
    stp x22, x21, [x28, #-16]!
    mov x21, x8
    mov x22, x3
    mov w2, #0    // codepoint
    mov w5, #1    // idx = 1
css_extract_content.gh_loop:
    cmp x5, x22
    b.hs css_extract_content.gh_done
    cmp x5, #7
    b.hs css_extract_content.gh_done
    ldrb w8, [x21, x5]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo css_extract_content.gh_done
    and w14, w8, #0xff
    cmp w14, #57
    b.ls css_extract_content.gh_d
    orr w14, w8, #0x20
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #97
    b.lo css_extract_content.gh_done
    and w14, w8, #0xff
    cmp w14, #102
    b.hi css_extract_content.gh_done
    sub w14, w8, #87
    bfi x8, x14, #0, #8
    b css_extract_content.gh_acc
css_extract_content.gh_d:
    sub w14, w8, #48
    bfi x8, x14, #0, #8
css_extract_content.gh_acc:
    lsl w2, w2, #4
    orr w2, w2, w8
    add x5, x5, #1
    b css_extract_content.gh_loop
css_extract_content.gh_done:
    cmp x5, #1
    b.eq css_extract_content.gh_fail
    cmp w2, #32
    b.lo css_extract_content.gh_fail
    movn w13, #0xffef, lsl #16
    cmp w2, w13
    b.hi css_extract_content.gh_fail
// Encode edx as UTF-8 into g_content_esc_buf
    adrp x16, g_content_esc_pos
    ldr w8, [x16, :lo12:g_content_esc_pos]
    cmp w8, #4080
    b.hs css_extract_content.gh_fail
    adrp x9, g_content_esc_buf
    add x9, x9, :lo12:g_content_esc_buf
    add x9, x9, x8
    mov w10, #0
    cmp w2, #128
    b.hs css_extract_content.gh_u2
    strb w2, [x9]
    mov w10, #1
    b css_extract_content.gh_ok
css_extract_content.gh_u2:
    cmp w2, #2048
    b.hs css_extract_content.gh_u3
    mov w8, w2
    lsr w8, w8, #6
    orr w8, w8, #0xc0
    strb w8, [x9]
    mov w8, w2
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    strb w8, [x9, #1]
    mov w10, #2
    b css_extract_content.gh_ok
css_extract_content.gh_u3:
    cmp w2, #65536
    b.hs css_extract_content.gh_fail
    mov w8, w2
    lsr w8, w8, #12
    orr w8, w8, #0xe0
    strb w8, [x9]
    mov w8, w2
    lsr w8, w8, #6
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    strb w8, [x9, #1]
    mov w8, w2
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    strb w8, [x9, #2]
    mov w10, #3
css_extract_content.gh_ok:
    adrp x16, g_content_esc_pos
    ldr w14, [x16, :lo12:g_content_esc_pos]
    add w14, w14, w10
    str w14, [x16, :lo12:g_content_esc_pos]
    str x9, [x23]
    str w10, [x24]
    ldp x22, x21, [x28], #16
    mov w8, #1
    b css_extract_content.ret
css_extract_content.gh_fail:
    mov x8, x21
    mov x3, x22
    ldp x22, x21, [x28], #16
css_extract_content.gs_raw:
    str x8, [x23]
    str w3, [x24]
    mov w8, #1
    b css_extract_content.ret
css_extract_content.miss:
    mov w8, #0
css_extract_content.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_apply_pseudo_decls(rdi=node_ptr, rsi=ext_ptr, edx=pseudo(1|2),
//                                  rcx=decl_ptr, r8=decl_len)
// Supports multi-rule merging, content: none clearing, position: absolute offsets,
// inline-block rotated border separators, and styled empty content: "" boxes!
// ============================================================================
css_apply_pseudo_decls:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #552    // [rsp+0..127]=tmp_node(128), [rsp+128..495]=tmp_ext(368),
// [rsp+496]=host_ext, [rsp+504]=pseudo, [rsp+512]=decl_ptr,
// [rsp+520]=decl_len, [rsp+528]=saved_cur_ext, [rsp+536]=content_res
    str x1, [x28, #496]
    str w2, [x28, #504]
    str x3, [x28, #512]
    str x4, [x28, #520]
    mov x21, x0
    mov x22, x1
    cbz x22, css_apply_pseudo_decls.done

    cmp w2, #1
    b.ne css_apply_pseudo_decls.ex_aft
    add x2, x22, #40    // lea rdx, [r13 + CE_BEFORE_PTR]
    add x3, x22, #48    // lea rcx, [r13 + CE_BEFORE_LEN]
    b css_apply_pseudo_decls.ex_go
css_apply_pseudo_decls.ex_aft:
    add x2, x22, #56    // lea rdx, [r13 + CE_AFTER_PTR]
    add x3, x22, #52    // lea rcx, [r13 + CE_AFTER_LEN]
css_apply_pseudo_decls.ex_go:
    ldr x0, [x28, #512]
    ldr x1, [x28, #520]
    call css_extract_content
    str w8, [x28, #536]
    cmp w8, #2
    b.ne css_apply_pseudo_decls.chk_has_cnt

// content: none / normal -> completely clear this pseudo-element!
    ldr w14, [x28, #504]
    cmp w14, #1
    b.ne css_apply_pseudo_decls.clr_aft
    str xzr, [x22, #40]    // mov qword [r13 + CE_BEFORE_PTR], 0
    str wzr, [x22, #48]    // mov dword [r13 + CE_BEFORE_LEN], 0
    ldr w14, [x22, #80]    // and dword [r13 + CE_POS_MASK], ~CEPM_BEF_BOX
    and w14, w14, #0xfffffbff
    str w14, [x22, #80]
    str wzr, [x22, #336]    // mov dword [r13 + CE_BEF_FLAGS], 0
    str wzr, [x22, #340]    // mov dword [r13 + CE_BEF_OFF_Y], 0
    add x0, x22, #164    // lea rdi, [r13 + CE_BEF_BT_W]
    mov w1, #40
    call mem_zero
    b css_apply_pseudo_decls.done
css_apply_pseudo_decls.clr_aft:
    str xzr, [x22, #56]    // mov qword [r13 + CE_AFTER_PTR], 0
    str wzr, [x22, #52]    // mov dword [r13 + CE_AFTER_LEN], 0
    ldr w14, [x22, #80]    // and dword [r13 + CE_POS_MASK], ~CEPM_AFT_BOX
    and w14, w14, #0xfffff7ff
    str w14, [x22, #80]
    str wzr, [x22, #344]    // mov dword [r13 + CE_AFT_FLAGS], 0
    str wzr, [x22, #348]    // mov dword [r13 + CE_AFT_OFF_Y], 0
    add x0, x22, #204    // lea rdi, [r13 + CE_AFT_BT_W]
    mov w1, #40
    call mem_zero
    b css_apply_pseudo_decls.done

css_apply_pseudo_decls.chk_has_cnt:
    ldr w14, [x28, #504]
    cmp w14, #1
    b.ne css_apply_pseudo_decls.chc_aft
    add x24, x22, #336    // lea r15, [r13 + CE_BEF_FLAGS]
    b css_apply_pseudo_decls.chc_chk
css_apply_pseudo_decls.chc_aft:
    add x24, x22, #344    // lea r15, [r13 + CE_AFT_FLAGS]
css_apply_pseudo_decls.chc_chk:
// Always apply & merge pseudo declarations even if content: "" arrives in a later rule!
// (e.g. Rule 1 sets display: inline-block; Rule 2 sets content: ""; border-right: ...!)
    ldr w14, [x28, #536]
    cmp w14, #1
    b.ne css_apply_pseudo_decls.run_decls
    ldr w14, [x24]    // or dword [r15], CEPF_HAS_CONTENT
    orr w14, w14, #0x20
    str w14, [x24]

css_apply_pseudo_decls.run_decls:
// Zero tmp_node (128) + tmp_ext (368) = 496 bytes (safely below [rsp+496]!)
    mov x0, x28
    mov w1, #496    // mov esi, NODE_SIZE + CE_SIZE
    call mem_zero
    ldr w8, [x21, #48]    // mov eax, [r12 + NODE_STYLE_FG]
    str w8, [x28, #48]    // mov [rsp + NODE_STYLE_FG], eax
    ldr w8, [x22, #100]    // mov eax, [r13 + CE_FONT_SIZE]
    str w8, [x28, #228]    // mov [rsp + NODE_SIZE + CE_FONT_SIZE], eax
    mov w14, #255    // mov byte [rsp + NODE_STYLE_DISPLAY], 0xFF  ; sentinel: display not set by this rule
    strb w14, [x28, #56]

    adrp x16, g_css_cur_ext
    ldr x8, [x16, :lo12:g_css_cur_ext]
    str x8, [x28, #528]
    add x8, x28, #128    // lea rax, [rsp + NODE_SIZE]
    adrp x16, g_css_cur_ext
    str x8, [x16, :lo12:g_css_cur_ext]

    mov x0, x28
    ldr x1, [x28, #512]
    ldr x2, [x28, #520]
    mov w3, #2
    call css_apply_decls_mode

    ldr x8, [x28, #528]
    adrp x16, g_css_cur_ext
    str x8, [x16, :lo12:g_css_cur_ext]

    add x23, x28, #128    // lea r14, [rsp + NODE_SIZE]
    ldr w4, [x23, #140]    // mov r8d, [r14 + CE_BDR_STYLE_MASK]
    mov w3, #0
css_apply_pseudo_decls.ps_zero:
    cmp w3, #4
    b.hs css_apply_pseudo_decls.ps_merge
    mov w8, #16
    lsl w8, w8, w3
    tst w4, w8
    b.eq css_apply_pseudo_decls.ps_znext
    mov w8, #1
    lsl w8, w8, w3
    tst w4, w8
    b.ne css_apply_pseudo_decls.ps_znext
    add x16, x23, x3, lsl #2    // mov dword [r14 + CE_BT_W + rcx*4], 0
    str wzr, [x16, #108]
css_apply_pseudo_decls.ps_znext:
    add w3, w3, #1
    b css_apply_pseudo_decls.ps_zero

css_apply_pseudo_decls.ps_merge:
    ldr w14, [x28, #504]
    cmp w14, #1
    b.ne css_apply_pseudo_decls.dst_aft
    add x24, x22, #164    // lea r15, [r13 + CE_BEF_BT_W]
    add x19, x22, #336    // lea rbx, [r13 + CE_BEF_FLAGS]
    b css_apply_pseudo_decls.do_merge
css_apply_pseudo_decls.dst_aft:
    add x24, x22, #204    // lea r15, [r13 + CE_AFT_BT_W]
    add x19, x22, #344    // lea rbx, [r13 + CE_AFT_FLAGS]

css_apply_pseudo_decls.do_merge:
// Merge per-side borders (only overwrite sides actually set in this rule!)
    mov w3, #0
css_apply_pseudo_decls.pm_bdr:
    cmp w3, #4
    b.hs css_apply_pseudo_decls.pm_bg
    add x16, x23, x3, lsl #2    // mov eax, [r14 + CE_BT_W + rcx*4]
    ldr w8, [x16, #108]
    cbnz w8, css_apply_pseudo_decls.pm_set_bdr
    mov w2, #16
    lsl w2, w2, w3
    ldr w14, [x23, #140]    // test [r14 + CE_BDR_STYLE_MASK], edx
    tst w14, w2
    b.eq css_apply_pseudo_decls.pm_bdr_n
css_apply_pseudo_decls.pm_set_bdr:
    str w8, [x24, x3, lsl #2]
    add x16, x23, x3, lsl #2    // mov eax, [r14 + CE_BT_COL + rcx*4]
    ldr w8, [x16, #124]
    tst w8, #0xff000000
    b.ne css_apply_pseudo_decls.pm_bc_ok
    ldr w8, [x28, #48]    // mov eax, [rsp + NODE_STYLE_FG]
css_apply_pseudo_decls.pm_bc_ok:
    add x16, x24, x3, lsl #2
    str w8, [x16, #16]
css_apply_pseudo_decls.pm_bdr_n:
    add w3, w3, #1
    b css_apply_pseudo_decls.pm_bdr

css_apply_pseudo_decls.pm_bg:
// Merge background-color (if SFLAG_HAS_BG set, update CE_*_BG!)
// Also capture translucent gradient stop (e.g. skeleton shimmer linear-gradient) when no solid bg!
    ldrb w14, [x28, #61]    // test byte [rsp + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq css_apply_pseudo_decls.pm_bg_grad
    ldr w8, [x28, #52]    // mov eax, [rsp + NODE_STYLE_BG]
    str w8, [x24, #32]
    b css_apply_pseudo_decls.pm_h
css_apply_pseudo_decls.pm_bg_grad:
    ldrb w14, [x23, #251]    // test byte [r14 + CE_EXTRA_FLAGS], (CEEF_GRAD_LINEAR | CEEF_GRAD_RADIAL)
    tst w14, #0x60
    b.eq css_apply_pseudo_decls.pm_h
    ldr w8, [x23, #256]    // mov eax, [r14 + CE_GRAD_COL2]
    tst w8, #0xff000000
    b.ne css_apply_pseudo_decls.pm_bg_gs
    ldr w8, [x23, #252]    // mov eax, [r14 + CE_GRAD_COL1]
    tst w8, #0xff000000
    b.eq css_apply_pseudo_decls.pm_h
css_apply_pseudo_decls.pm_bg_gs:
    ldr w14, [x24, #32]
    cbnz w14, css_apply_pseudo_decls.pm_h
    str w8, [x24, #32]

css_apply_pseudo_decls.pm_h:
// Merge height (if > 0)
    ldr w8, [x23, #4]    // mov eax, [r14 + CE_HEIGHT]
    cmp w8, #0
    b.le css_apply_pseudo_decls.pm_flags
    str w8, [x24, #36]

css_apply_pseudo_decls.pm_flags:
// Merge positioning, inline, and rotation flags into [rbx] (CE_BEF_FLAGS / CE_AFT_FLAGS)
// and signed Y offset into [rbx+4] (CE_BEF_OFF_Y / CE_AFT_OFF_Y)!
    ldr w14, [x28, #36]    // test dword [rsp + NODE_FLAGS], NFLAG_POS_ABS
    tst w14, #0x80000
    b.eq css_apply_pseudo_decls.pm_f_disp
    ldr w14, [x19]    // or dword [rbx], CEPF_ABS
    orr w14, w14, #0x1
    str w14, [x19]
css_apply_pseudo_decls.pm_f_disp:
    ldrb w8, [x28, #56]    // movzx eax, byte [rsp + NODE_STYLE_DISPLAY]
    cmp w8, #255
    b.eq css_apply_pseudo_decls.pm_f_rot
    cmp w8, #2    // cmp eax, DISPLAY_INLINE
    b.eq css_apply_pseudo_decls.pm_set_inl
    cmp w8, #3    // cmp eax, DISPLAY_INLINE_BLOCK
    b.eq css_apply_pseudo_decls.pm_set_inl
    cmp w8, #9    // cmp eax, DISPLAY_INLINE_FLEX
    b.ne css_apply_pseudo_decls.pm_clr_inl
css_apply_pseudo_decls.pm_set_inl:
    ldr w14, [x19]    // or dword [rbx], CEPF_INLINE
    orr w14, w14, #0x8
    str w14, [x19]
    b css_apply_pseudo_decls.pm_f_rot
css_apply_pseudo_decls.pm_clr_inl:
    ldr w14, [x19]    // and dword [rbx], ~CEPF_INLINE
    and w14, w14, #0xfffffff7
    str w14, [x19]
css_apply_pseudo_decls.pm_f_rot:
    ldr w14, [x23, #80]    // test dword [r14 + CE_POS_MASK], CEPM_ROTATED
    tst w14, #0x20000000
    b.eq css_apply_pseudo_decls.pm_f_tb
    ldr w14, [x19]    // or dword [rbx], CEPF_ROTATED
    orr w14, w14, #0x10
    str w14, [x19]
css_apply_pseudo_decls.pm_f_tb:
    ldr w8, [x23, #80]    // mov eax, [r14 + CE_POS_MASK]
    tst w8, #0x1    // test eax, CEPM_TOP
    b.eq css_apply_pseudo_decls.pm_f_bot
    ldr w14, [x19]    // or dword [rbx], CEPF_TOP
    orr w14, w14, #0x2
    str w14, [x19]
    ldr w3, [x23, #64]    // mov ecx, [r14 + CE_TOP]
    ldr w15, [x28, #68]    // add ecx, [rsp + NODE_STYLE_M_TOP]
    add w3, w3, w15
    str w3, [x19, #4]
css_apply_pseudo_decls.pm_f_bot:
    tst w8, #0x8    // test eax, CEPM_BOTTOM
    b.eq css_apply_pseudo_decls.pm_f_mb
    ldr w14, [x19]    // or dword [rbx], CEPF_BOT
    orr w14, w14, #0x4
    str w14, [x19]
    ldr w3, [x23, #76]    // mov ecx, [r14 + CE_BOTTOM]
    ldr w15, [x28, #72]    // add ecx, [rsp + NODE_STYLE_M_BOT]
    add w3, w3, w15
    str w3, [x19, #4]
    b css_apply_pseudo_decls.pm_mark_box
css_apply_pseudo_decls.pm_f_mb:
// Standalone margin-bottom (e.g. negative margin-bottom on bottom-anchored pseudo)
    tst w8, #0x10000    // test eax, CEPM_MB_SET
    b.eq css_apply_pseudo_decls.pm_mark_box
    ldr w3, [x28, #72]    // mov ecx, [rsp + NODE_STYLE_M_BOT]
    str w3, [x19, #4]

css_apply_pseudo_decls.pm_mark_box:
// Mark CEPM_BEF_BOX / CEPM_AFT_BOX ONLY when CEPF_HAS_CONTENT is set AND box has border or bg!
    ldr w14, [x19]    // test dword [rbx], CEPF_HAS_CONTENT
    tst w14, #0x20
    b.eq css_apply_pseudo_decls.done
    ldr w8, [x24]
    ldr w15, [x24, #4]
    orr w8, w8, w15
    ldr w15, [x24, #8]
    orr w8, w8, w15
    ldr w15, [x24, #12]
    orr w8, w8, w15
    ldr w15, [x24, #32]
    orr w8, w8, w15
    cmp w8, #0
    b.eq css_apply_pseudo_decls.done
    ldr w14, [x28, #504]
    cmp w14, #1
    b.ne css_apply_pseudo_decls.mk_aft
    ldr w14, [x22, #80]    // or dword [r13 + CE_POS_MASK], CEPM_BEF_BOX
    orr w14, w14, #0x400
    str w14, [x22, #80]
    b css_apply_pseudo_decls.done
css_apply_pseudo_decls.mk_aft:
    ldr w14, [x22, #80]    // or dword [r13 + CE_POS_MASK], CEPM_AFT_BOX
    orr w14, w14, #0x800
    str w14, [x22, #80]

css_apply_pseudo_decls.done:
    add x28, x28, #552
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: css_layer_find_or_add(rdi=name_ptr, rsi=name_len) -> eax = layer_id (1..63)
// Empty name allocates a fresh anonymous layer_id.
// ============================================================================
css_layer_find_or_add:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, css_layer_find_or_add.anon
    cmp x22, #63
    b.ls css_layer_find_or_add.len_ok
    mov w22, #63
css_layer_find_or_add.len_ok:
    mov w19, #0
css_layer_find_or_add.floop:
    adrp x16, g_layer_count
    ldr w15, [x16, :lo12:g_layer_count]
    cmp w19, w15
    b.hs css_layer_find_or_add.add_named
    adrp x8, g_layer_lens
    add x8, x8, :lo12:g_layer_lens
    ldr w14, [x8, x19, lsl #2]
    cmp w14, w22
    b.ne css_layer_find_or_add.fnext
    mov x8, x19
    lsl x8, x8, #6    // * 64
    adrp x2, g_layer_names
    add x2, x2, :lo12:g_layer_names
    add x2, x2, x8
    mov x0, x21
    mov x1, x22
    mov x3, x22
    call str_eq
    cbnz w8, css_layer_find_or_add.found
css_layer_find_or_add.fnext:
    add w19, w19, #1
    b css_layer_find_or_add.floop
css_layer_find_or_add.found:
    add w8, w19, #1    // 1-based priority (1..63)
    b css_layer_find_or_add.ret
css_layer_find_or_add.add_named:
    adrp x16, g_layer_count
    ldr w19, [x16, :lo12:g_layer_count]
    cmp w19, #63    // cmp ebx, CSS_MAX_LAYERS - 1
    b.hs css_layer_find_or_add.cap
    mov x8, x19
    lsl x8, x8, #6
    adrp x0, g_layer_names
    add x0, x0, :lo12:g_layer_names
    add x0, x0, x8
    mov x1, x21
    mov x2, x22
    call mem_copy
    adrp x8, g_layer_lens
    add x8, x8, :lo12:g_layer_lens
    str w22, [x8, x19, lsl #2]
    adrp x16, g_layer_count
    ldr w14, [x16, :lo12:g_layer_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_layer_count]
    add w8, w19, #1
    b css_layer_find_or_add.ret
css_layer_find_or_add.anon:
    adrp x16, g_layer_count
    ldr w19, [x16, :lo12:g_layer_count]
    cmp w19, #63    // cmp ebx, CSS_MAX_LAYERS - 1
    b.hs css_layer_find_or_add.cap
    adrp x8, g_layer_lens
    add x8, x8, :lo12:g_layer_lens
    str wzr, [x8, x19, lsl #2]
    adrp x16, g_layer_count
    ldr w14, [x16, :lo12:g_layer_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_layer_count]
    add w8, w19, #1
    b css_layer_find_or_add.ret
css_layer_find_or_add.cap:
    mov w8, #63    // mov eax, CSS_MAX_LAYERS - 1
css_layer_find_or_add.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_eval_media_feat(rdi=feat_ptr, rsi=feat_len) -> eax = 1/0
// Evaluates a single parenthesized media/container feature:
//  (min-width: X), (max-width: X), (min-height: X), (max-height: X),
//  (width >= X), (width <= X), (width > X), (width < X),
//  (prefers-color-scheme: light|dark), (prefers-reduced-motion: reduce),
//  (orientation: landscape|portrait).
// ============================================================================
_css_eval_media_feat:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, _css_eval_media_feat.yes

// Find ':'
    mov w23, #0
_css_eval_media_feat.fcol:
    cmp x23, x22
    b.hs _css_eval_media_feat.try_range
    ldrb w14, [x21, x23]
    cmp w14, #58
    b.eq _css_eval_media_feat.has_colon
    add x23, x23, #1
    b _css_eval_media_feat.fcol

_css_eval_media_feat.has_colon:
// Key = trim([0..r14)), Val = trim([r14+1..r13))
    mov x0, x21
    mov x1, x23
    call trim_ws
    mov x19, x8    // key_ptr
    mov x24, x2    // key_len
    add x0, x21, x23
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x23
    sub x1, x1, #1
    call trim_ws
    mov x21, x8    // val_ptr
    mov x22, x2    // val_len

// min-width
    mov x0, x19
    mov x1, x24
    adrp x2, cv_min_width_c
    add x2, x2, :lo12:cv_min_width_c
    mov w3, #9
    call str_eq_ci
    cbz w8, _css_eval_media_feat.chk_maxw
    mov x0, x21
    mov x1, x22
    call css_parse_dim_px
    mov w3, w8
    call _css_vp_w
    cmp w8, w3
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done

_css_eval_media_feat.chk_maxw:
    mov x0, x19
    mov x1, x24
    adrp x2, cv_max_width_c
    add x2, x2, :lo12:cv_max_width_c
    mov w3, #9
    call str_eq_ci
    cbz w8, _css_eval_media_feat.chk_minh
    mov x0, x21
    mov x1, x22
    call css_parse_dim_px
    mov w3, w8
    call _css_vp_w
    cmp w8, w3
    cset w12, le
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done

_css_eval_media_feat.chk_minh:
    mov x0, x19
    mov x1, x24
    adrp x2, cv_min_height_c
    add x2, x2, :lo12:cv_min_height_c
    mov w3, #10
    call str_eq_ci
    cbz w8, _css_eval_media_feat.chk_maxh
    mov x0, x21
    mov x1, x22
    call css_parse_dim_px
    mov w3, w8
    call _css_vp_h
    cmp w8, w3
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done

_css_eval_media_feat.chk_maxh:
    mov x0, x19
    mov x1, x24
    adrp x2, cv_max_height_c
    add x2, x2, :lo12:cv_max_height_c
    mov w3, #10
    call str_eq_ci
    cbz w8, _css_eval_media_feat.chk_pcs
    mov x0, x21
    mov x1, x22
    call css_parse_dim_px
    mov w3, w8
    call _css_vp_h
    cmp w8, w3
    cset w12, le
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done

_css_eval_media_feat.chk_pcs:
    mov x0, x19
    mov x1, x24
    adrp x2, cv_prefers_cs
    add x2, x2, :lo12:cv_prefers_cs
    mov w3, #20
    call str_eq_ci
    cbz w8, _css_eval_media_feat.chk_prm
    mov x0, x21
    mov x1, x22
    adrp x2, cv_light
    add x2, x2, :lo12:cv_light
    mov w3, #5
    call str_eq_ci
    b _css_eval_media_feat.done    // light -> 1, dark -> 0!

_css_eval_media_feat.chk_prm:
    mov x0, x19
    mov x1, x24
    adrp x2, cv_prefers_rm
    add x2, x2, :lo12:cv_prefers_rm
    mov w3, #22
    call str_eq_ci
    cbz w8, _css_eval_media_feat.chk_ori
    mov x0, x21
    mov x1, x22
    adrp x2, cv_reduce
    add x2, x2, :lo12:cv_reduce
    mov w3, #6
    call str_eq_ci
    eor w8, w8, #0x1    // reduce -> 0, no-preference -> 1!
    b _css_eval_media_feat.done

_css_eval_media_feat.chk_ori:
    mov x0, x19
    mov x1, x24
    adrp x2, cv_orientation
    add x2, x2, :lo12:cv_orientation
    mov w3, #11
    call str_eq_ci
    cbz w8, _css_eval_media_feat.chk_hover
    call _css_vp_w
    mov w23, w8
    call _css_vp_h
    mov w24, w8
    mov x0, x21
    mov x1, x22
    adrp x2, cv_landscape
    add x2, x2, :lo12:cv_landscape
    mov w3, #9
    call str_eq_ci
    cbz w8, _css_eval_media_feat.ori_port
    cmp w23, w24
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done
_css_eval_media_feat.ori_port:
    cmp w24, w23
    cset w12, gt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done

_css_eval_media_feat.chk_hover:
// (hover: hover) / (any-hover: hover) / (pointer: fine) -> 1; hover:none/pointer:coarse -> 0
    mov x0, x19
    mov x1, x24
    adrp x2, cv_ps_hover
    add x2, x2, :lo12:cv_ps_hover
    mov w3, #5
    call str_find_substr_ci
    cmp x8, #0
    b.mi _css_eval_media_feat.chk_other_feat
    mov x0, x21
    mov x1, x22
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    call str_eq_ci
    eor w8, w8, #0x1
    b _css_eval_media_feat.done

_css_eval_media_feat.chk_other_feat:
// Unknown feature like (forced-colors: active) -> 0 safely
    mov w8, #0
    b _css_eval_media_feat.done

_css_eval_media_feat.try_range:
// Boolean feature (prefers-reduced-motion) without ':' -> FALSE on desktop!
    mov x0, x21
    mov x1, x22
    adrp x2, cv_prefers_rm
    add x2, x2, :lo12:cv_prefers_rm
    mov w3, #22
    call str_eq_ci
    cbnz w8, _css_eval_media_feat.ret_no
// Media Queries Level 4 range syntax: e.g. "width >= 64rem", "width < 768px"
    cmp x22, #8
    b.lo _css_eval_media_feat.yes    // e.g. "(color)" -> 1
    mov x0, x21
    adrp x1, cp_width
    add x1, x1, :lo12:cp_width
    mov w2, #5
    call str_casecmp
    cbnz x8, _css_eval_media_feat.yes
    add x23, x21, #5
    sub x24, x22, #5
    mov x0, x23
    mov x1, x24
    call trim_ws
    mov x23, x8
    mov x24, x2
    cmp x24, #2
    b.lo _css_eval_media_feat.yes
    ldrb w19, [x23]    // '<' or '>'
    and w14, w19, #0xff
    cmp w14, #62
    b.eq _css_eval_media_feat.rng_op
    and w14, w19, #0xff
    cmp w14, #60
    b.ne _css_eval_media_feat.yes
_css_eval_media_feat.rng_op:
    mov w3, #0    // eq_flag
    add x23, x23, #1
    sub x24, x24, #1
    ldrb w14, [x23]
    cmp w14, #61
    b.ne _css_eval_media_feat.rng_val
    mov w3, #1
    add x23, x23, #1
    sub x24, x24, #1
_css_eval_media_feat.rng_val:
    str x3, [x28, #-8]!
    mov x0, x23
    mov x1, x24
    call css_parse_dim_px
    ldr x3, [x28], #8
    mov w2, w8    // threshold
    call _css_vp_w    // eax = vp_w
    and w14, w19, #0xff
    cmp w14, #62
    b.eq _css_eval_media_feat.rng_gt
    cbnz w3, _css_eval_media_feat.rng_le
    cmp w8, w2
    cset w12, lt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done
_css_eval_media_feat.rng_le:
    cmp w8, w2
    cset w12, le
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done
_css_eval_media_feat.rng_gt:
    cbnz w3, _css_eval_media_feat.rng_ge
    cmp w8, w2
    cset w12, gt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done
_css_eval_media_feat.rng_ge:
    cmp w8, w2
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_eval_media_feat.done

_css_eval_media_feat.ret_no:
    mov w8, #0
    b _css_eval_media_feat.done
_css_eval_media_feat.yes:
    mov w8, #1
_css_eval_media_feat.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_eval_media_branch(rdi=ptr, rsi=len) -> eax = 1/0
// Evaluates a single comma-branch (supports leading "not", media types, "and (...)")
// ============================================================================
_css_eval_media_branch:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, _css_eval_media_branch.ret_yes

    mov w24, #0    // negate = 0
    mov w19, #1    // result = 1
    mov w23, #0    // pos = 0

// Check leading "not "
    cmp x22, #4
    b.lo _css_eval_media_branch.scan
    mov x0, x21
    adrp x1, cv_not
    add x1, x1, :lo12:cv_not
    mov w2, #3
    call str_casecmp
    cbnz x8, _css_eval_media_branch.scan
    ldrb w14, [x21, #3]
    cmp w14, #32
    b.hi _css_eval_media_branch.scan
    mov w24, #1
    mov w23, #4

_css_eval_media_branch.scan:
    cmp x23, x22
    b.hs _css_eval_media_branch.finish
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _css_eval_media_branch.s_inc
    and w14, w8, #0xff
    cmp w14, #40
    b.eq _css_eval_media_branch.do_paren

// Word token
    mov x4, x23
_css_eval_media_branch.wscan:
    cmp x23, x22
    b.hs _css_eval_media_branch.wend
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _css_eval_media_branch.wend
    and w14, w8, #0xff
    cmp w14, #40
    b.eq _css_eval_media_branch.wend
    add x23, x23, #1
    b _css_eval_media_branch.wscan
_css_eval_media_branch.wend:
    mov x5, x23
    sub x5, x5, x4
// Check "print" or "speech" -> false
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_print
    add x2, x2, :lo12:cv_print
    mov w3, #5
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbnz w8, _css_eval_media_branch.set_false
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_speech
    add x2, x2, :lo12:cv_speech
    mov w3, #6
    call str_eq_ci
    cbnz w8, _css_eval_media_branch.set_false
    b _css_eval_media_branch.scan

_css_eval_media_branch.do_paren:
    add x23, x23, #1    // past '('
    mov x4, x23
    mov w3, #1
_css_eval_media_branch.pscan:
    cmp x23, x22
    b.hs _css_eval_media_branch.pend
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _css_eval_media_branch.p_rp
    add w3, w3, #1
    b _css_eval_media_branch.p_inc
_css_eval_media_branch.p_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne _css_eval_media_branch.p_inc
    subs w3, w3, #1
    b.eq _css_eval_media_branch.pend
_css_eval_media_branch.p_inc:
    add x23, x23, #1
    b _css_eval_media_branch.pscan
_css_eval_media_branch.pend:
    add x0, x21, x4
    mov x1, x23
    sub x1, x1, x4
    cmp x23, x22
    b.hs _css_eval_media_branch.p_eval
    add x23, x23, #1    // past ')'
_css_eval_media_branch.p_eval:
    call _css_eval_media_feat
    cbnz w8, _css_eval_media_branch.scan
_css_eval_media_branch.set_false:
    mov w19, #0
    b _css_eval_media_branch.finish

_css_eval_media_branch.s_inc:
    add x23, x23, #1
    b _css_eval_media_branch.scan

_css_eval_media_branch.finish:
    mov w8, w19
    eor w8, w8, w24    // apply leading "not"
    b _css_eval_media_branch.done
_css_eval_media_branch.ret_yes:
    mov w8, #1
_css_eval_media_branch.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_eval_media(rdi=cond_ptr, rsi=cond_len) -> eax = 1 match, 0 skip
// Splits media query list by top-level ',' (OR), evaluating each branch.
// ============================================================================
css_eval_media:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, css_eval_media.yes

    mov w23, #0
css_eval_media.cloop:
    cmp x23, x22
    b.hs css_eval_media.no
    mov x19, x23
    mov w3, #0
css_eval_media.fcm:
    cmp x23, x22
    b.hs css_eval_media.eval_b
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_eval_media.f_rp
    add w3, w3, #1
    b css_eval_media.f_inc
css_eval_media.f_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_eval_media.f_c
    cbz w3, css_eval_media.f_inc
    sub w3, w3, #1
    b css_eval_media.f_inc
css_eval_media.f_c:
    cbnz w3, css_eval_media.f_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_eval_media.eval_b
css_eval_media.f_inc:
    add x23, x23, #1
    b css_eval_media.fcm
css_eval_media.eval_b:
    add x0, x21, x19
    mov x1, x23
    sub x1, x1, x19
    cmp x23, x22
    b.hs css_eval_media.no_inc
    add x23, x23, #1
css_eval_media.no_inc:
    call _css_eval_media_branch
    cbnz w8, css_eval_media.yes
    b css_eval_media.cloop
css_eval_media.yes:
    mov w8, #1
    b css_eval_media.done
css_eval_media.no:
    mov w8, #0
css_eval_media.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: css_eval_supports(rdi=cond_ptr, rsi=cond_len) -> eax = 1/0
// Evaluates @supports: not (...), (...) and (...), (...) or (...),
// selector(...), (display: flex|grid), (color: oklch(...)), (--var: ...), etc.
// ============================================================================
css_eval_supports:
    adrp x16, g_css_sup_depth
    ldr w14, [x16, :lo12:g_css_sup_depth]
    cmp w14, #16
    b.hs css_eval_supports.ret0_d
    adrp x16, g_css_sup_depth
    ldr w14, [x16, :lo12:g_css_sup_depth]
    add w14, w14, #1
    str w14, [x16, :lo12:g_css_sup_depth]
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #16
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, css_eval_supports.no

// 1. Check top-level " or " (at paren depth 0)
    mov w23, #0
    mov w3, #0
css_eval_supports.or_scan:
    add x8, x23, #4
    cmp x8, x22
    b.hi css_eval_supports.chk_and
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_eval_supports.or_rp
    add w3, w3, #1
    b css_eval_supports.or_inc
css_eval_supports.or_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_eval_supports.or_sp
    cbz w3, css_eval_supports.or_inc
    sub w3, w3, #1
    b css_eval_supports.or_inc
css_eval_supports.or_sp:
    cbnz w3, css_eval_supports.or_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.hi css_eval_supports.or_inc
// Check "or" followed by ws or '('
    str x3, [x28, #-8]!
    add x0, x21, x23
    add x0, x0, #1
    adrp x1, cv_or
    add x1, x1, :lo12:cv_or
    mov w2, #2
    call str_casecmp
    ldr x3, [x28], #8
    cbnz x8, css_eval_supports.or_inc
    add x16, x21, x23
    ldrb w8, [x16, #3]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_eval_supports.do_or
    and w14, w8, #0xff
    cmp w14, #40
    b.eq css_eval_supports.do_or
css_eval_supports.or_inc:
    add x23, x23, #1
    b css_eval_supports.or_scan
css_eval_supports.do_or:
    mov x0, x21
    mov x1, x23
    call css_eval_supports
    cbnz w8, css_eval_supports.yes
    add x0, x21, x23
    add x0, x0, #3
    mov x1, x22
    sub x1, x1, x23
    sub x1, x1, #3
    call css_eval_supports
    b css_eval_supports.done

css_eval_supports.chk_and:
// 2. Check top-level " and " (at paren depth 0)
    mov w23, #0
    mov w3, #0
css_eval_supports.and_scan:
    add x8, x23, #5
    cmp x8, x22
    b.hi css_eval_supports.chk_not
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_eval_supports.and_rp
    add w3, w3, #1
    b css_eval_supports.and_inc
css_eval_supports.and_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_eval_supports.and_sp
    cbz w3, css_eval_supports.and_inc
    sub w3, w3, #1
    b css_eval_supports.and_inc
css_eval_supports.and_sp:
    cbnz w3, css_eval_supports.and_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.hi css_eval_supports.and_inc
    str x3, [x28, #-8]!
    add x0, x21, x23
    add x0, x0, #1
    adrp x1, cv_and
    add x1, x1, :lo12:cv_and
    mov w2, #3
    call str_casecmp
    ldr x3, [x28], #8
    cbnz x8, css_eval_supports.and_inc
    add x16, x21, x23
    ldrb w8, [x16, #4]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_eval_supports.do_and
    and w14, w8, #0xff
    cmp w14, #40
    b.eq css_eval_supports.do_and
css_eval_supports.and_inc:
    add x23, x23, #1
    b css_eval_supports.and_scan
css_eval_supports.do_and:
    mov x0, x21
    mov x1, x23
    call css_eval_supports
    cbz w8, css_eval_supports.no
    add x0, x21, x23
    add x0, x0, #4
    mov x1, x22
    sub x1, x1, x23
    sub x1, x1, #4
    call css_eval_supports
    b css_eval_supports.done

css_eval_supports.chk_not:
// 3. Leading "not " or "not("
    cmp x22, #4
    b.lo css_eval_supports.chk_sel
    mov x0, x21
    adrp x1, cv_not
    add x1, x1, :lo12:cv_not
    mov w2, #3
    call str_casecmp
    cbnz x8, css_eval_supports.chk_sel
    ldrb w8, [x21, #3]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_eval_supports.do_not
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_eval_supports.chk_sel
css_eval_supports.do_not:
    add x0, x21, #3
    sub x1, x22, #3
    call css_eval_supports
    eor w8, w8, #0x1
    b css_eval_supports.done

css_eval_supports.chk_sel:
// 4. selector(...)
    cmp x22, #10
    b.lo css_eval_supports.chk_paren
    mov x0, x21
    adrp x1, cv_selector_lp
    add x1, x1, :lo12:cv_selector_lp
    mov w2, #9
    call str_casecmp
    cbnz x8, css_eval_supports.chk_paren
    add x16, x21, x22
    ldrb w14, [x16, #-1]
    cmp w14, #41
    b.ne css_eval_supports.no
    add x0, x21, #9
    sub x1, x22, #10
    call css_calc_specificity
    cmp w8, #0
    b.mi css_eval_supports.no
    b css_eval_supports.yes

css_eval_supports.chk_paren:
// 5. Unwrap outer (...) if they match each other
    ldrb w14, [x21]
    cmp w14, #40
    b.ne css_eval_supports.no
    add x16, x21, x22
    ldrb w14, [x16, #-1]
    cmp w14, #41
    b.ne css_eval_supports.no
    add x21, x21, #1
    sub x22, x22, #2
    mov x0, x21
    mov x1, x22
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, css_eval_supports.no

// If inner starts with '(' or 'not' or 'selector(', recurse!
    ldrb w14, [x21]
    cmp w14, #40
    b.eq css_eval_supports.rec_inner
    cmp x22, #4
    b.lo css_eval_supports.prop_val
    mov x0, x21
    adrp x1, cv_not
    add x1, x1, :lo12:cv_not
    mov w2, #3
    call str_casecmp
    cbz x8, css_eval_supports.rec_inner
    cmp x22, #10
    b.lo css_eval_supports.prop_val
    mov x0, x21
    adrp x1, cv_selector_lp
    add x1, x1, :lo12:cv_selector_lp
    mov w2, #9
    call str_casecmp
    cbz x8, css_eval_supports.rec_inner
    b css_eval_supports.prop_val
css_eval_supports.rec_inner:
    mov x0, x21
    mov x1, x22
    call css_eval_supports
    b css_eval_supports.done

css_eval_supports.prop_val:
// Feature query: prop : val
    mov w23, #0
css_eval_supports.pv_col:
    cmp x23, x22
    b.hs css_eval_supports.no
    ldrb w14, [x21, x23]
    cmp w14, #58
    b.eq css_eval_supports.pv_split
    add x23, x23, #1
    b css_eval_supports.pv_col
css_eval_supports.pv_split:
    mov x0, x21
    mov x1, x23
    call trim_ws
    mov x19, x8    // prop
    mov x24, x2    // prop_len
    add x0, x21, x23
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x23
    sub x1, x1, #1
    call trim_ws
    mov x21, x8    // val
    mov x22, x2    // val_len
    cbz x24, css_eval_supports.no
    cbz x22, css_eval_supports.no

// Custom properties --foo: bar -> TRUE
    cmp x24, #3
    b.lo css_eval_supports.chk_vendor
    ldrb w14, [x19]
    cmp w14, #45
    b.ne css_eval_supports.chk_vendor
    ldrb w14, [x19, #1]
    cmp w14, #45
    b.eq css_eval_supports.yes

css_eval_supports.chk_vendor:
// Vendor-prefixed (-webkit-, -moz-, -ms-, -o-) -> FALSE
    ldrb w14, [x19]
    cmp w14, #45
    b.eq css_eval_supports.no

// Check "color" / "background-color" -> validate via css_parse_color!
    mov x0, x19
    mov x1, x24
    adrp x2, cp_color
    add x2, x2, :lo12:cp_color
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_eval_supports.chk_col_val
    mov x0, x19
    mov x1, x24
    adrp x2, cp_bg_color
    add x2, x2, :lo12:cp_bg_color
    mov w3, #16
    call str_eq_ci
    cbz w8, css_eval_supports.chk_disp_val
css_eval_supports.chk_col_val:
    mov x0, x21
    mov x1, x22
    mov x2, x28
    call css_parse_color
    b css_eval_supports.done

css_eval_supports.chk_disp_val:
    mov x0, x19
    mov x1, x24
    adrp x2, cp_display
    add x2, x2, :lo12:cp_display
    mov w3, #7
    call str_eq_ci
    cbz w8, css_eval_supports.chk_subgrid
// Check supported display values (reject unknown/bogus)
    mov x0, x21
    mov x1, x22
    adrp x2, cv_flex
    add x2, x2, :lo12:cv_flex
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_eval_supports.yes
    mov x0, x21
    mov x1, x22
    adrp x2, cv_inline_flex
    add x2, x2, :lo12:cv_inline_flex
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_eval_supports.yes
    mov x0, x21
    mov x1, x22
    adrp x2, cv_grid
    add x2, x2, :lo12:cv_grid
    mov w3, #4
    call str_eq_ci
    cbnz w8, css_eval_supports.yes
    mov x0, x21
    mov x1, x22
    adrp x2, cv_inline_grid
    add x2, x2, :lo12:cv_inline_grid
    mov w3, #11
    call str_eq_ci
    cbnz w8, css_eval_supports.yes
    mov x0, x21
    mov x1, x22
    adrp x2, cv_contents
    add x2, x2, :lo12:cv_contents
    mov w3, #8
    call str_eq_ci
    cbnz w8, css_eval_supports.yes
    mov x0, x21
    mov x1, x22
    adrp x2, cv_block
    add x2, x2, :lo12:cv_block
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_eval_supports.yes
    mov x0, x21
    mov x1, x22
    adrp x2, cv_inline
    add x2, x2, :lo12:cv_inline
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_eval_supports.yes
    mov x0, x21
    mov x1, x22
    adrp x2, cv_inline_block
    add x2, x2, :lo12:cv_inline_block
    mov w3, #12
    call str_eq_ci
    cbnz w8, css_eval_supports.yes
    mov x0, x21
    mov x1, x22
    adrp x2, cv_table
    add x2, x2, :lo12:cv_table
    mov w3, #5
    call str_eq_ci
    cbnz w8, css_eval_supports.yes
    mov x0, x21
    mov x1, x22
    adrp x2, cv_none
    add x2, x2, :lo12:cv_none
    mov w3, #4
    call str_eq_ci
    b css_eval_supports.done

css_eval_supports.chk_subgrid:
    mov x0, x21
    mov x1, x22
    adrp x2, cv_subgrid
    add x2, x2, :lo12:cv_subgrid
    mov w3, #7
    call str_eq_ci
    cbnz w8, css_eval_supports.no
// Standard non-vendor CSS property with non-empty value -> TRUE
css_eval_supports.yes:
    mov w8, #1
    b css_eval_supports.done
css_eval_supports.no:
    mov w8, #0
css_eval_supports.done:
    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    adrp x16, g_css_sup_depth
    ldr w14, [x16, :lo12:g_css_sup_depth]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_css_sup_depth]
    return
css_eval_supports.ret0_d:
    mov w8, #0
    return

// ============================================================================
// Internal: css_parse_fontface_body(rdi=body_ptr, rsi=body_len)
// ============================================================================
css_parse_fontface_body:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov w19, #0
css_parse_fontface_body.scan:
    add x8, x19, #4
    cmp x8, x22
    b.hi css_parse_fontface_body.done
    add x0, x21, x19
    adrp x1, cv_url_lp
    add x1, x1, :lo12:cv_url_lp
    mov w2, #4
    call str_casecmp
    cbz x8, css_parse_fontface_body.found_url
    add x19, x19, #1
    b css_parse_fontface_body.scan
css_parse_fontface_body.found_url:
    add x19, x19, #4
    mov x4, x19
css_parse_fontface_body.find_rp:
    cmp x19, x22
    b.hs css_parse_fontface_body.done
    ldrb w14, [x21, x19]
    cmp w14, #41
    b.eq css_parse_fontface_body.got_rp
    add x19, x19, #1
    b css_parse_fontface_body.find_rp
css_parse_fontface_body.got_rp:
    add x0, x21, x4
    mov x1, x19
    sub x1, x1, x4
    call trim_ws
    mov x4, x8
    mov x5, x2
    cmp x5, #2
    b.lo css_parse_fontface_body.store
    ldrb w14, [x4]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_parse_fontface_body.strip_q
    and w14, w8, #0xff
    cmp w14, #39
    b.ne css_parse_fontface_body.store
css_parse_fontface_body.strip_q:
    add x16, x4, x5
    ldrb w14, [x16, #-1]
    and w15, w8, #0xff
    cmp w14, w15
    b.ne css_parse_fontface_body.store
    add x4, x4, #1
    sub x5, x5, #2
css_parse_fontface_body.store:
    cbz x5, css_parse_fontface_body.done
    cmp x5, #511
    b.ls css_parse_fontface_body.len_ok
    mov w5, #511
css_parse_fontface_body.len_ok:
    adrp x0, g_fontface_url
    add x0, x0, :lo12:g_fontface_url
    mov x1, x4
    mov x2, x5
    str x5, [x28, #-8]!
    call mem_copy
    ldr x5, [x28], #8
    adrp x8, g_fontface_url
    add x8, x8, :lo12:g_fontface_url
    strb wzr, [x8, x5]
    adrp x16, g_fontface_url_len
    str w5, [x16, :lo12:g_fontface_url_len]
css_parse_fontface_body.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_skip_esc(rdi=ptr, rsi=len, rdx=bs_pos) -> rax = pos after escape
// Skips \X OR \HHHHHH[ws] per CSS Syntax §4.3.7. Preserves all regs except rax!
// ============================================================================
_css_skip_esc:
    stp x2, x3, [x28, #-16]!
    add x2, x2, #1    // past '\'
    cmp x2, x1
    b.hs _css_skip_esc.eof
    ldrb w14, [x0, x2]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi _css_skip_esc.non_hex
// Hex escape: consume 1..6 hex digits + optional single trailing ws
    add x2, x2, #1
    mov w3, #1
_css_skip_esc.hloop:
    cmp w3, #6
    b.hs _css_skip_esc.chk_ws
    cmp x2, x1
    b.hs _css_skip_esc.ret_p
    ldrb w14, [x0, x2]
    bfi x8, x14, #0, #8
    call hex_nibble
    cmp w8, #0
    b.mi _css_skip_esc.chk_ws
    add x2, x2, #1
    add w3, w3, #1
    b _css_skip_esc.hloop
_css_skip_esc.chk_ws:
    cmp x2, x1
    b.hs _css_skip_esc.ret_p
    ldrb w8, [x0, x2]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq _css_skip_esc.skip_ws
    and w14, w8, #0xff
    cmp w14, #9
    b.eq _css_skip_esc.skip_ws
    and w14, w8, #0xff
    cmp w14, #10
    b.eq _css_skip_esc.skip_ws
    and w14, w8, #0xff
    cmp w14, #13
    b.eq _css_skip_esc.skip_ws
    and w14, w8, #0xff
    cmp w14, #12
    b.ne _css_skip_esc.ret_p
_css_skip_esc.skip_ws:
    add x2, x2, #1
    b _css_skip_esc.ret_p
_css_skip_esc.non_hex:
    add x2, x2, #1
_css_skip_esc.ret_p:
    mov x8, x2
    ldp x2, x3, [x28], #16
    return
_css_skip_esc.eof:
    mov x8, x1
    ldp x2, x3, [x28], #16
    return

// ============================================================================
// Internal: css_unescape_ident(rdi=src, rsi=len, rdx=dst, rcx=cap) -> rax = out_len
// Unescapes CSS identifier escapes:
//  - \: \/ \[ \] \. \, \( \) \! etc. -> literal char
//  - \32  (1..6 hex digits + optional single trailing ws) -> UTF-8 code point!
// ============================================================================
css_unescape_ident:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0    // src
    mov x22, x1    // len
    mov x23, x2    // dst
    mov x24, x3    // cap
    mov w19, #0    // in_pos
    mov w4, #0    // out_len

css_unescape_ident.loop:
    cmp x19, x22
    b.hs css_unescape_ident.done
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_unescape_ident.emit1
    add x19, x19, #1
    cmp x19, x22
    b.hs css_unescape_ident.done
    ldrb w8, [x21, x19]
    call hex_nibble
    cmp w8, #0
    b.mi css_unescape_ident.esc_lit
// Parse 1..6 hex digits
    mov w2, w8    // codepoint
    add x19, x19, #1
    mov w3, #1    // digit count
css_unescape_ident.hex_loop:
    cmp w3, #6
    b.hs css_unescape_ident.hex_ws
    cmp x19, x22
    b.hs css_unescape_ident.hex_emit
    ldrb w8, [x21, x19]
    call hex_nibble
    cmp w8, #0
    b.mi css_unescape_ident.hex_ws
    lsl w2, w2, #4
    orr w2, w2, w8
    add x19, x19, #1
    add w3, w3, #1
    b css_unescape_ident.hex_loop
css_unescape_ident.hex_ws:
// CSS Syntax §4.3.7: consume ONE optional trailing whitespace after hex escape
    cmp x19, x22
    b.hs css_unescape_ident.hex_emit
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq css_unescape_ident.hw_skip
    and w14, w8, #0xff    // '\t'
    cmp w14, #9
    b.eq css_unescape_ident.hw_skip
    and w14, w8, #0xff    // '\n'
    cmp w14, #10
    b.eq css_unescape_ident.hw_skip
    and w14, w8, #0xff    // '\r'
    cmp w14, #13
    b.eq css_unescape_ident.hw_skip
    and w14, w8, #0xff    // '\f'
    cmp w14, #12
    b.ne css_unescape_ident.hex_emit
css_unescape_ident.hw_skip:
    add x19, x19, #1
css_unescape_ident.hex_emit:
// Emit codepoint edx as UTF-8
    cmp w2, #128
    b.hs css_unescape_ident.utf2
    cmp x4, x24
    b.hs css_unescape_ident.loop
    strb w2, [x23, x4]
    add x4, x4, #1
    b css_unescape_ident.loop
css_unescape_ident.utf2:
    cmp w2, #2048
    b.hs css_unescape_ident.utf3
    add x8, x4, #2
    cmp x8, x24
    b.hi css_unescape_ident.loop
    mov w8, w2
    lsr w8, w8, #6
    orr w8, w8, #0xc0
    strb w8, [x23, x4]
    mov w8, w2
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    add x16, x23, x4
    strb w8, [x16, #1]
    add x4, x4, #2
    b css_unescape_ident.loop
css_unescape_ident.utf3:
    cmp w2, #65536
    b.hs css_unescape_ident.loop
    add x8, x4, #3
    cmp x8, x24
    b.hi css_unescape_ident.loop
    mov w8, w2
    lsr w8, w8, #12
    orr w8, w8, #0xe0
    strb w8, [x23, x4]
    mov w8, w2
    lsr w8, w8, #6
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    add x16, x23, x4
    strb w8, [x16, #1]
    mov w8, w2
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    add x16, x23, x4
    strb w8, [x16, #2]
    add x4, x4, #3
    b css_unescape_ident.loop

css_unescape_ident.esc_lit:
    ldrb w8, [x21, x19]
css_unescape_ident.emit1:
    cmp x4, x24
    b.hs css_unescape_ident.inc_in
    strb w8, [x23, x4]
    add x4, x4, #1
css_unescape_ident.inc_in:
    add x19, x19, #1
    b css_unescape_ident.loop

css_unescape_ident.done:
    mov x8, x4
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_class_list_contains(rdi=cls_attr, rsi=cls_len, rdx=needle, rcx=nlen) -> eax=1/0
// Case-sensitive whitespace-separated token membership test.
// ============================================================================
css_class_list_contains:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov x23, x2
    mov x24, x3
    cbz x24, css_class_list_contains.no
    mov w19, #0
css_class_list_contains.loop:
    cmp x19, x22
    b.hs css_class_list_contains.no
    ldrb w14, [x21, x19]
    cmp w14, #32
    b.ls css_class_list_contains.inc
    mov x4, x19
css_class_list_contains.scan:
    cmp x19, x22
    b.hs css_class_list_contains.cmp
    ldrb w14, [x21, x19]
    cmp w14, #32
    b.ls css_class_list_contains.cmp
    add x19, x19, #1
    b css_class_list_contains.scan
css_class_list_contains.cmp:
    mov x5, x19
    sub x5, x5, x4
    cmp x5, x24
    b.ne css_class_list_contains.loop
    add x0, x21, x4
    mov x1, x5
    mov x2, x23
    mov x3, x24
    call str_eq
    cbnz w8, css_class_list_contains.yes
    b css_class_list_contains.loop
css_class_list_contains.inc:
    add x19, x19, #1
    b css_class_list_contains.loop
css_class_list_contains.yes:
    mov w8, #1
    b css_class_list_contains.ret
css_class_list_contains.no:
    mov w8, #0
css_class_list_contains.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_calc_specificity(rdi=sel_ptr, rsi=sel_len) -> eax = (id<<16)|(cls<<8)|tag, or -1 invalid
// Full CSS4 selector validator & specificity calculator:
//  - Supports tag, *, #id (with \ escapes), .class (with \ escapes),
//    [attr]/[attr=v]/[attr~=v]/[attr|=v]/[attr^=v]/[attr$=v]/[attr*=v] (+ i/s flag),
//    :is() (max), :where() (0), :not() (max), :has() (max), :nth-child(), all modern pseudos.
//  - Preserves 100% Acid2 strict rejections: leading '\' (e.g. \.parser), ';', '{', '}',
//    invalid [class=second two], [class="one" "two"]!
// ============================================================================
css_calc_specificity:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [rsp+0]=id_cnt, [rsp+4]=cls_cnt, [rsp+8]=tag_cnt, [rsp+12]=expect_tag
    mov x21, x0
    mov x22, x1
    str wzr, [x28]
    str wzr, [x28, #4]
    str wzr, [x28, #8]
    mov w14, #1
    str w14, [x28, #12]
    mov w19, #0    // i = 0
    cbz x22, css_calc_specificity.reject

css_calc_specificity.loop:
    cmp x19, x22
    b.hs css_calc_specificity.pack
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_calc_specificity.reject
    and w14, w8, #0xff
    cmp w14, #123
    b.eq css_calc_specificity.reject
    and w14, w8, #0xff
    cmp w14, #125
    b.eq css_calc_specificity.reject
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_calc_specificity.attr_sel
    and w14, w8, #0xff
    cmp w14, #58
    b.eq css_calc_specificity.pseudo_sel
    and w14, w8, #0xff
    cmp w14, #35
    b.eq css_calc_specificity.id_sel
    and w14, w8, #0xff
    cmp w14, #46
    b.eq css_calc_specificity.cls_sel
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_calc_specificity.sep
    and w14, w8, #0xff
    cmp w14, #62
    b.eq css_calc_specificity.sep
    and w14, w8, #0xff
    cmp w14, #43
    b.eq css_calc_specificity.sep
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_calc_specificity.sep
    and w14, w8, #0xff
    cmp w14, #42
    b.eq css_calc_specificity.star
    and w14, w8, #0xff
    cmp w14, #92
    b.eq css_calc_specificity.reject    // Acid2: leading \.parser (tag starting with '\') rejected!
// Tag name
    ldr w14, [x28, #12]
    cbz w14, css_calc_specificity.next
    ldr w14, [x28, #8]
    add w14, w14, #1
    str w14, [x28, #8]
    str wzr, [x28, #12]
    b css_calc_specificity.next

css_calc_specificity.star:
    str wzr, [x28, #12]
    b css_calc_specificity.next
css_calc_specificity.sep:
    mov w14, #1
    str w14, [x28, #12]
css_calc_specificity.next:
    add x19, x19, #1
    b css_calc_specificity.loop

css_calc_specificity.id_sel:
    add x19, x19, #1
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldr w14, [x28]
    add w14, w14, #1
    str w14, [x28]
    str wzr, [x28, #12]
    b css_calc_specificity.scan_ident
css_calc_specificity.cls_sel:
    add x19, x19, #1
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldr w14, [x28, #4]
    add w14, w14, #1
    str w14, [x28, #4]
    str wzr, [x28, #12]
css_calc_specificity.scan_ident:
// Scan class/id identifier allowing CSS backslash escapes (\:, \/, \[, \], \32 )!
    mov x4, x19
css_calc_specificity.si_loop:
    cmp x19, x22
    b.hs css_calc_specificity.si_done
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_calc_specificity.si_delim
    add x8, x19, #1
    cmp x8, x22
    b.hs css_calc_specificity.reject
    mov x0, x21
    mov x1, x22
    mov x2, x19
    call _css_skip_esc
    mov x19, x8
    b css_calc_specificity.si_loop
css_calc_specificity.si_delim:
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_calc_specificity.si_done
    and w14, w8, #0xff
    cmp w14, #46
    b.eq css_calc_specificity.si_done
    and w14, w8, #0xff
    cmp w14, #35
    b.eq css_calc_specificity.si_done
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_calc_specificity.si_done
    and w14, w8, #0xff
    cmp w14, #58
    b.eq css_calc_specificity.si_done
    and w14, w8, #0xff
    cmp w14, #62
    b.eq css_calc_specificity.si_done
    and w14, w8, #0xff
    cmp w14, #43
    b.eq css_calc_specificity.si_done
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_calc_specificity.si_done
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_calc_specificity.reject
    and w14, w8, #0xff
    cmp w14, #123
    b.eq css_calc_specificity.reject
    and w14, w8, #0xff
    cmp w14, #125
    b.eq css_calc_specificity.reject
    add x19, x19, #1
    b css_calc_specificity.si_loop
css_calc_specificity.si_done:
    cmp x19, x4
    b.eq css_calc_specificity.reject
    b css_calc_specificity.loop

css_calc_specificity.attr_sel:
    add x19, x19, #1    // skip '['
    ldr w14, [x28, #4]
    add w14, w14, #1
    str w14, [x28, #4]
    str wzr, [x28, #12]
css_calc_specificity.as_ws1:
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w14, [x21, x19]
    cmp w14, #32
    b.hi css_calc_specificity.as_name
    add x19, x19, #1
    b css_calc_specificity.as_ws1
css_calc_specificity.as_name:
    mov x4, x19
css_calc_specificity.as_nscan:
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_calc_specificity.as_close
    and w14, w8, #0xff
    cmp w14, #61
    b.eq css_calc_specificity.as_op
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #124
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #94
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #36
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #42
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_calc_specificity.as_ws2
    add x19, x19, #1
    b css_calc_specificity.as_nscan
css_calc_specificity.as_ws2:
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_calc_specificity.as_close
    and w14, w8, #0xff
    cmp w14, #61
    b.eq css_calc_specificity.as_op
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #124
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #94
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #36
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #42
    b.eq css_calc_specificity.as_op2
    and w14, w8, #0xff
    cmp w14, #32
    b.hi css_calc_specificity.reject
    add x19, x19, #1
    b css_calc_specificity.as_ws2
css_calc_specificity.as_op2:
    cmp x19, x4
    b.eq css_calc_specificity.reject
    add x19, x19, #1
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w14, [x21, x19]
    cmp w14, #61
    b.ne css_calc_specificity.reject
css_calc_specificity.as_op:
    cmp x19, x4
    b.eq css_calc_specificity.reject
    add x19, x19, #1    // past '='
css_calc_specificity.as_vws:
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w14, [x21, x19]
    cmp w14, #32
    b.hi css_calc_specificity.as_val
    add x19, x19, #1
    b css_calc_specificity.as_vws
css_calc_specificity.as_val:
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_calc_specificity.as_q
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_calc_specificity.as_q
css_calc_specificity.as_unq:
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_calc_specificity.as_close
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_calc_specificity.as_tail
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_calc_specificity.reject
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_calc_specificity.reject
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_calc_specificity.as_uinc
    add x19, x19, #1
    cmp x19, x22
    b.hs css_calc_specificity.reject
css_calc_specificity.as_uinc:
    add x19, x19, #1
    b css_calc_specificity.as_unq
css_calc_specificity.as_q:
    bfi x3, x8, #0, #8
    add x19, x19, #1
css_calc_specificity.as_ql:
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    and w15, w3, #0xff
    cmp w14, w15
    b.eq css_calc_specificity.as_qend
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_calc_specificity.as_qinc
    add x19, x19, #1
    cmp x19, x22
    b.hs css_calc_specificity.reject
css_calc_specificity.as_qinc:
    add x19, x19, #1
    b css_calc_specificity.as_ql
css_calc_specificity.as_qend:
    add x19, x19, #1
css_calc_specificity.as_tail:
// Allow only whitespace + optional single 'i'/'I'/'s'/'S' flag + ']'
// Strictly rejects Acid2 [class=second two] and [class="one" "two"]!
css_calc_specificity.as_tws:
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_calc_specificity.as_close
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_calc_specificity.as_tinc
    and w14, w8, #0xff
    cmp w14, #105
    b.eq css_calc_specificity.as_flag
    and w14, w8, #0xff
    cmp w14, #73
    b.eq css_calc_specificity.as_flag
    and w14, w8, #0xff
    cmp w14, #115
    b.eq css_calc_specificity.as_flag
    and w14, w8, #0xff
    cmp w14, #83
    b.eq css_calc_specificity.as_flag
    b css_calc_specificity.reject
css_calc_specificity.as_flag:
    add x19, x19, #1
css_calc_specificity.as_fws:
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_calc_specificity.as_close
    and w14, w8, #0xff
    cmp w14, #32
    b.hi css_calc_specificity.reject
    add x19, x19, #1
    b css_calc_specificity.as_fws
css_calc_specificity.as_tinc:
    add x19, x19, #1
    b css_calc_specificity.as_tws
css_calc_specificity.as_close:
    add x19, x19, #1
    b css_calc_specificity.loop

css_calc_specificity.pseudo_sel:
    add x19, x19, #1
    str wzr, [x28, #12]
// Double colon "::" (pseudo-element like ::placeholder) -> tag specificity +1 (won't match statically)
    mov w23, #0    // is_dbl = 0
    cmp x19, x22
    b.hs css_calc_specificity.reject
    ldrb w14, [x21, x19]
    cmp w14, #58
    b.ne css_calc_specificity.ps_name
    mov w23, #1
    add x19, x19, #1
css_calc_specificity.ps_name:
    mov x4, x19
css_calc_specificity.ps_scan:
    cmp x19, x22
    b.hs css_calc_specificity.ps_end
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #40
    b.eq css_calc_specificity.ps_fn
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_calc_specificity.ps_end
    and w14, w8, #0xff
    cmp w14, #46
    b.eq css_calc_specificity.ps_end
    and w14, w8, #0xff
    cmp w14, #35
    b.eq css_calc_specificity.ps_end
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_calc_specificity.ps_end
    and w14, w8, #0xff
    cmp w14, #58
    b.eq css_calc_specificity.ps_end
    and w14, w8, #0xff
    cmp w14, #62
    b.eq css_calc_specificity.ps_end
    and w14, w8, #0xff
    cmp w14, #43
    b.eq css_calc_specificity.ps_end
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_calc_specificity.ps_end
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_calc_specificity.reject
    add x19, x19, #1
    b css_calc_specificity.ps_scan

css_calc_specificity.ps_end:
    cmp x19, x4
    b.eq css_calc_specificity.reject
    cbnz w23, css_calc_specificity.ps_add_tag
    ldr w14, [x28, #4]    // pseudo-class +1 class spec
    add w14, w14, #1
    str w14, [x28, #4]
    b css_calc_specificity.loop
css_calc_specificity.ps_add_tag:
    ldr w14, [x28, #8]    // pseudo-element +1 tag spec
    add w14, w14, #1
    str w14, [x28, #8]
    b css_calc_specificity.loop

css_calc_specificity.ps_fn:
// Functional pseudo-class name=[r8..rbx), followed by '(' ... ')'
    mov x5, x19
    sub x5, x5, x4    // fname_len
    add x19, x19, #1    // past '('
    mov x9, x19    // arg_start
    mov w3, #1    // paren depth
    mov w2, #0    // quote char
css_calc_specificity.pf_bal:
    cmp x19, x22
    b.hs css_calc_specificity.reject    // unbalanced '('
    ldrb w8, [x21, x19]
    cbnz w2, css_calc_specificity.pf_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_calc_specificity.pf_ne
    add x19, x19, #2
    b css_calc_specificity.pf_bal
css_calc_specificity.pf_ne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_calc_specificity.pf_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_calc_specificity.pf_sq
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_calc_specificity.pf_rp
    add w3, w3, #1
    b css_calc_specificity.pf_inc
css_calc_specificity.pf_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_calc_specificity.pf_inc
    subs w3, w3, #1
    b.eq css_calc_specificity.pf_got_rp
    b css_calc_specificity.pf_inc
css_calc_specificity.pf_sq:
    mov w2, w8
    b css_calc_specificity.pf_inc
css_calc_specificity.pf_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_calc_specificity.pf_qe
    add x19, x19, #2
    b css_calc_specificity.pf_bal
css_calc_specificity.pf_qe:
    cmp w8, w2
    b.ne css_calc_specificity.pf_inc
    mov w2, #0
css_calc_specificity.pf_inc:
    add x19, x19, #1
    b css_calc_specificity.pf_bal

css_calc_specificity.pf_got_rp:
    mov x10, x19
    sub x10, x10, x9    // arg_len
    add x19, x19, #1    // past ')'

// :where(...) -> 0 specificity!
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_where
    add x2, x2, :lo12:cv_ps_where
    mov w3, #5
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_calc_specificity.loop    // adds 0!

// :is(...), :not(...), :has(...) -> max specificity of comma-separated selector args!
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_is
    add x2, x2, :lo12:cv_ps_is
    mov w3, #2
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_calc_specificity.pf_max_list

    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_not
    add x2, x2, :lo12:cv_ps_not
    mov w3, #3
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_calc_specificity.pf_max_list

    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_has
    add x2, x2, :lo12:cv_ps_has
    mov w3, #3
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_calc_specificity.pf_max_list

// Other functional pseudo (e.g. :nth-child(...), :lang(...)) -> +1 class spec
    ldr w14, [x28, #4]
    add w14, w14, #1
    str w14, [x28, #4]
    b css_calc_specificity.loop

css_calc_specificity.pf_max_list:
// Compute max specificity among comma-separated selectors in [r12+r10 .. +r11)
    adrp x16, g_css_sel_depth
    ldr w14, [x16, :lo12:g_css_sel_depth]
    cmp w14, #16
    b.hs css_calc_specificity.loop
    adrp x16, g_css_sel_depth
    ldr w14, [x16, :lo12:g_css_sel_depth]
    add w14, w14, #1
    str w14, [x16, :lo12:g_css_sel_depth]
    str x19, [x28, #-8]!
    mov x23, x9
    add x24, x9, x10    // arg_end
    mov w19, #0    // best_spec = 0
css_calc_specificity.pml_loop:
    cmp x23, x24
    b.hs css_calc_specificity.pml_done
    mov x4, x23
    mov w3, #0    // paren/bracket depth
css_calc_specificity.pml_scan:
    cmp x23, x24
    b.hs css_calc_specificity.pml_seg
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_calc_specificity.pml_ne
    add x23, x23, #2
    b css_calc_specificity.pml_scan
css_calc_specificity.pml_ne:
    and w14, w8, #0xff
    cmp w14, #40
    b.eq css_calc_specificity.pml_inc_d
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_calc_specificity.pml_inc_d
    and w14, w8, #0xff
    cmp w14, #41
    b.eq css_calc_specificity.pml_dec_d
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_calc_specificity.pml_dec_d
    cbnz w3, css_calc_specificity.pml_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_calc_specificity.pml_seg
    b css_calc_specificity.pml_inc
css_calc_specificity.pml_inc_d:
    add w3, w3, #1
    b css_calc_specificity.pml_inc
css_calc_specificity.pml_dec_d:
    cbz w3, css_calc_specificity.pml_inc
    sub w3, w3, #1
css_calc_specificity.pml_inc:
    add x23, x23, #1
    b css_calc_specificity.pml_scan
css_calc_specificity.pml_seg:
    add x0, x21, x4
    mov x1, x23
    sub x1, x1, x4
    cmp x23, x24
    b.hs css_calc_specificity.pml_trim
    add x23, x23, #1
css_calc_specificity.pml_trim:
    call trim_ws
    cbz x2, css_calc_specificity.pml_loop
// Strip leading combinator (> / + / ~) for :has(> foo)
    ldrb w3, [x8]
    and w14, w3, #0xff
    cmp w14, #62
    b.eq css_calc_specificity.pml_strip_c
    and w14, w3, #0xff
    cmp w14, #43
    b.eq css_calc_specificity.pml_strip_c
    and w14, w3, #0xff
    cmp w14, #126
    b.ne css_calc_specificity.pml_eval
css_calc_specificity.pml_strip_c:
    add x8, x8, #1
    sub x2, x2, #1
    mov x0, x8
    mov x1, x2
    call trim_ws
    cbz x2, css_calc_specificity.pml_loop
css_calc_specificity.pml_eval:
    mov x0, x8
    mov x1, x2
    call css_calc_specificity
    cmp w8, #0
    b.mi css_calc_specificity.pml_loop
    cmp w8, w19
    b.ls css_calc_specificity.pml_loop
    mov w19, w8
    b css_calc_specificity.pml_loop
css_calc_specificity.pml_done:
// Add best_spec's (id, cls, tag) components into [rsp+8], [rsp+12], [rsp+16] (shifted by push rbx!)
    mov w8, w19
    lsr w8, w8, #16
    and w8, w8, #0xff
    ldr w14, [x28, #8]
    add w14, w14, w8
    str w14, [x28, #8]
    mov w8, w19
    lsr w8, w8, #8
    and w8, w8, #0xff
    ldr w14, [x28, #12]
    add w14, w14, w8
    str w14, [x28, #12]
    mov w8, w19
    and w8, w8, #0xff
    ldr w14, [x28, #16]
    add w14, w14, w8
    str w14, [x28, #16]
    ldr x19, [x28], #8
    adrp x16, g_css_sel_depth
    ldr w14, [x16, :lo12:g_css_sel_depth]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_css_sel_depth]
    b css_calc_specificity.loop

css_calc_specificity.pack:
    ldr w8, [x28]    // id
    cmp w8, #255
    b.ls css_calc_specificity.p_id_ok
    mov w8, #255
css_calc_specificity.p_id_ok:
    lsl w8, w8, #16
    ldr w3, [x28, #4]    // cls
    cmp w3, #255
    b.ls css_calc_specificity.p_cls_ok
    mov w3, #255
css_calc_specificity.p_cls_ok:
    lsl w3, w3, #8
    orr w8, w8, w3
    ldr w3, [x28, #8]    // tag
    cmp w3, #255
    b.ls css_calc_specificity.p_tag_ok
    mov w3, #255
css_calc_specificity.p_tag_ok:
    orr w8, w8, w3
    b css_calc_specificity.ret

css_calc_specificity.reject:
    mov w8, #-1
css_calc_specificity.ret:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _css_compute_rule_filter(rdi=sel_ptr, rsi=sel_len, rdx=rule_ptr)
// Populates RULE_CLS_MASK (64-bit bloom), RULE_TAG_REQ, and RFLAG_REQ_ID from
// the rightmost compound selector (only when (RULE_PSEUDO & 4) == 0!).
// Zero false negatives: only records top-level tag/.class/#id outside () and []!
// ============================================================================
_css_compute_rule_filter:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #264    // [rsp..255]=unesc_buf[256]
    mov x19, x2
    str xzr, [x19, #40]    // mov qword [rbx + RULE_CLS_MASK], 0
    str wzr, [x19, #48]    // mov dword [rbx + RULE_TAG_REQ], 0
    ldr w14, [x19, #32]    // test dword [rbx + RULE_PSEUDO], 4
    tst w14, #0x4
    b.ne _css_compute_rule_filter.done    // implied descendant (A :after) -> no rightmost filter

// Find rightmost combinator (' ', '>', '+', '~') outside (), [], quotes, escapes
    mov x21, x0
    mov x22, x1
    mov x23, #-1
    mov w3, #0
    mov w4, #0    // bracket/paren depth
    mov w5, #0    // quote
_css_compute_rule_filter.fsep:
    cmp x3, x22
    b.hs _css_compute_rule_filter.fsep_done
    ldrb w8, [x21, x3]
    cbnz w5, _css_compute_rule_filter.fs_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne _css_compute_rule_filter.fs_ne
    mov x0, x21
    mov x1, x22
    mov x2, x3
    call _css_skip_esc
    mov x3, x8
    b _css_compute_rule_filter.fsep
_css_compute_rule_filter.fs_ne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq _css_compute_rule_filter.fs_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq _css_compute_rule_filter.fs_sq
    and w14, w8, #0xff
    cmp w14, #40
    b.eq _css_compute_rule_filter.fs_id
    and w14, w8, #0xff
    cmp w14, #91
    b.eq _css_compute_rule_filter.fs_id
    and w14, w8, #0xff
    cmp w14, #41
    b.eq _css_compute_rule_filter.fs_dd
    and w14, w8, #0xff
    cmp w14, #93
    b.eq _css_compute_rule_filter.fs_dd
    cbnz w4, _css_compute_rule_filter.fs_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls _css_compute_rule_filter.fs_mk
    and w14, w8, #0xff
    cmp w14, #62
    b.eq _css_compute_rule_filter.fs_mk
    and w14, w8, #0xff
    cmp w14, #43
    b.eq _css_compute_rule_filter.fs_mk
    and w14, w8, #0xff
    cmp w14, #126
    b.eq _css_compute_rule_filter.fs_mk
    b _css_compute_rule_filter.fs_inc
_css_compute_rule_filter.fs_id:
    add w4, w4, #1
    b _css_compute_rule_filter.fs_inc
_css_compute_rule_filter.fs_dd:
    cbz w4, _css_compute_rule_filter.fs_inc
    sub w4, w4, #1
    b _css_compute_rule_filter.fs_inc
_css_compute_rule_filter.fs_mk:
    mov x23, x3
    b _css_compute_rule_filter.fs_inc
_css_compute_rule_filter.fs_sq:
    mov w5, w8
    b _css_compute_rule_filter.fs_inc
_css_compute_rule_filter.fs_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne _css_compute_rule_filter.fs_qe
    add x3, x3, #2
    b _css_compute_rule_filter.fsep
_css_compute_rule_filter.fs_qe:
    cmp w8, w5
    b.ne _css_compute_rule_filter.fs_inc
    mov w5, #0
_css_compute_rule_filter.fs_inc:
    add x3, x3, #1
    b _css_compute_rule_filter.fsep

_css_compute_rule_filter.fsep_done:
    add x24, x23, #1    // compound start (0 if r14 == -1)
    cmp x24, x22
    b.hs _css_compute_rule_filter.done

// Optional leading tag
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #35
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #91
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #58
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #42
    b.eq _css_compute_rule_filter.skip_star
    mov x4, x24
_css_compute_rule_filter.tscan:
    cmp x24, x22
    b.hs _css_compute_rule_filter.tend
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq _css_compute_rule_filter.tend
    and w14, w8, #0xff
    cmp w14, #35
    b.eq _css_compute_rule_filter.tend
    and w14, w8, #0xff
    cmp w14, #91
    b.eq _css_compute_rule_filter.tend
    and w14, w8, #0xff
    cmp w14, #58
    b.eq _css_compute_rule_filter.tend
    add x24, x24, #1
    b _css_compute_rule_filter.tscan
_css_compute_rule_filter.tend:
    add x0, x21, x4
    mov x1, x24
    sub x1, x1, x4
    call dom_tag_from_name
    // cmp eax, TAG_NONE
    cbz w8, _css_compute_rule_filter.scan_parts
    cmp w8, #56    // cmp eax, TAG_UNKNOWN
    b.eq _css_compute_rule_filter.scan_parts
    str w8, [x19, #48]    // mov [rbx + RULE_TAG_REQ], eax
    b _css_compute_rule_filter.scan_parts
_css_compute_rule_filter.skip_star:
    add x24, x24, #1

_css_compute_rule_filter.scan_parts:
    cmp x24, x22
    b.hs _css_compute_rule_filter.done
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq _css_compute_rule_filter.part_cls
    and w14, w8, #0xff
    cmp w14, #35
    b.eq _css_compute_rule_filter.part_id
    and w14, w8, #0xff
    cmp w14, #91
    b.eq _css_compute_rule_filter.skip_br
    and w14, w8, #0xff
    cmp w14, #58
    b.eq _css_compute_rule_filter.skip_ps
    add x24, x24, #1
    b _css_compute_rule_filter.scan_parts

_css_compute_rule_filter.part_cls:
    add x24, x24, #1
    mov x4, x24
_css_compute_rule_filter.pc_sc:
    cmp x24, x22
    b.hs _css_compute_rule_filter.pc_end
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne _css_compute_rule_filter.pc_dl
    mov x0, x21
    mov x1, x22
    mov x2, x24
    call _css_skip_esc
    mov x24, x8
    b _css_compute_rule_filter.pc_sc
_css_compute_rule_filter.pc_dl:
    and w14, w8, #0xff
    cmp w14, #46
    b.eq _css_compute_rule_filter.pc_end
    and w14, w8, #0xff
    cmp w14, #35
    b.eq _css_compute_rule_filter.pc_end
    and w14, w8, #0xff
    cmp w14, #91
    b.eq _css_compute_rule_filter.pc_end
    and w14, w8, #0xff
    cmp w14, #58
    b.eq _css_compute_rule_filter.pc_end
    add x24, x24, #1
    b _css_compute_rule_filter.pc_sc
_css_compute_rule_filter.pc_end:
    mov x1, x24
    cmp x1, x22
    b.ls _css_compute_rule_filter.pc_len
    mov x1, x22
_css_compute_rule_filter.pc_len:
    subs x1, x1, x4
    b.le _css_compute_rule_filter.scan_parts
    add x0, x21, x4
    mov x2, x28
    mov w3, #255
    call css_unescape_ident
    mov x0, x28
    mov x1, x8
    call _css_hash_exact
    mov w3, w8
    and w3, w3, #0x3f
    mov w8, #1
    lsl x8, x8, x3
    ldr x14, [x19, #40]    // or [rbx + RULE_CLS_MASK], rax
    orr x14, x14, x8
    str x14, [x19, #40]
    b _css_compute_rule_filter.scan_parts

_css_compute_rule_filter.part_id:
    ldr w14, [x19, #52]    // or dword [rbx + RULE_FLAGS], RFLAG_REQ_ID
    orr w14, w14, #0x2
    str w14, [x19, #52]
    add x24, x24, #1
_css_compute_rule_filter.pi_sc:
    cmp x24, x22
    b.hs _css_compute_rule_filter.scan_parts
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne _css_compute_rule_filter.pi_dl
    mov x0, x21
    mov x1, x22
    mov x2, x24
    call _css_skip_esc
    mov x24, x8
    b _css_compute_rule_filter.pi_sc
_css_compute_rule_filter.pi_dl:
    and w14, w8, #0xff
    cmp w14, #46
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #35
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #91
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #58
    b.eq _css_compute_rule_filter.scan_parts
    add x24, x24, #1
    b _css_compute_rule_filter.pi_sc

_css_compute_rule_filter.skip_br:
    add x24, x24, #1
    mov w3, #0
_css_compute_rule_filter.sb_l:
    cmp x24, x22
    b.hs _css_compute_rule_filter.done
    ldrb w8, [x21, x24]
    cbnz w3, _css_compute_rule_filter.sb_q
    and w14, w8, #0xff
    cmp w14, #34
    b.eq _css_compute_rule_filter.sb_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq _css_compute_rule_filter.sb_sq
    and w14, w8, #0xff
    cmp w14, #93
    b.eq _css_compute_rule_filter.sb_end
    add x24, x24, #1
    b _css_compute_rule_filter.sb_l
_css_compute_rule_filter.sb_sq:
    mov w3, w8
    add x24, x24, #1
    b _css_compute_rule_filter.sb_l
_css_compute_rule_filter.sb_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne _css_compute_rule_filter.sb_qe
    add x24, x24, #2
    b _css_compute_rule_filter.sb_l
_css_compute_rule_filter.sb_qe:
    cmp w8, w3
    b.ne _css_compute_rule_filter.sb_qi
    mov w3, #0
_css_compute_rule_filter.sb_qi:
    add x24, x24, #1
    b _css_compute_rule_filter.sb_l
_css_compute_rule_filter.sb_end:
    add x24, x24, #1
    b _css_compute_rule_filter.scan_parts

_css_compute_rule_filter.skip_ps:
    add x24, x24, #1
    mov w3, #0
_css_compute_rule_filter.sp_l:
    cmp x24, x22
    b.hs _css_compute_rule_filter.done
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #40
    b.ne _css_compute_rule_filter.sp_rp
    add w3, w3, #1
    add x24, x24, #1
    b _css_compute_rule_filter.sp_l
_css_compute_rule_filter.sp_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne _css_compute_rule_filter.sp_dl
    cbz w3, _css_compute_rule_filter.sp_inc
    sub w3, w3, #1
    add x24, x24, #1
    b _css_compute_rule_filter.sp_l
_css_compute_rule_filter.sp_dl:
    cbnz w3, _css_compute_rule_filter.sp_inc
    and w14, w8, #0xff
    cmp w14, #46
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #35
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #91
    b.eq _css_compute_rule_filter.scan_parts
    and w14, w8, #0xff
    cmp w14, #58
    b.eq _css_compute_rule_filter.scan_parts
_css_compute_rule_filter.sp_inc:
    add x24, x24, #1
    b _css_compute_rule_filter.sp_l

_css_compute_rule_filter.done:
    add x28, x28, #264
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_register_rule(rdi=doc, rsi=sel_ptr, rdx=sel_len, rcx=decl_ptr, r8=decl_len)
// Splits comma-separated selector list (respecting (), [], quotes, escapes),
// strips ::before/::after, computes packed (layer<<24)|(id<<16)|(cls<<8)|tag,
// computes fast filter masks, and appends CssRule entries!
// ============================================================================
css_register_rule:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // [rsp+0]=decl_ptr, [rsp+8]=decl_len, [rsp+16]=has_imp_flag, [rsp+24]=sel_end
    mov x19, x0    // doc
    mov x21, x1    // sel_ptr
    mov x22, x2    // sel_len
    str x3, [x28]    // decl_ptr
    str x4, [x28, #8]    // decl_len
    str x2, [x28, #24]

// Quick scan decl for '!' (RFLAG_HAS_IMP)
    mov w8, #0
    mov w5, #0
css_register_rule.imp_sc:
    cmp x5, x4
    b.hs css_register_rule.imp_done
    ldrb w14, [x3, x5]
    cmp w14, #33
    b.eq css_register_rule.imp_yes
    add x5, x5, #1
    b css_register_rule.imp_sc
css_register_rule.imp_yes:
    mov w8, #1    // mov eax, RFLAG_HAS_IMP
css_register_rule.imp_done:
    str w8, [x28, #16]

    mov w24, #0    // pos in sel_ptr
css_register_rule.comma_loop:
    ldr x15, [x28, #24]
    cmp x24, x15
    b.hs css_register_rule.done
    mov x4, x24
    mov w3, #0    // bracket/paren depth
    mov w2, #0    // quote char
css_register_rule.find_comma:
    ldr x15, [x28, #24]
    cmp x24, x15
    b.hs css_register_rule.seg_done
    ldrb w8, [x21, x24]
    cbnz w2, css_register_rule.fc_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_register_rule.fc_ne
    mov x0, x21
    ldr x1, [x28, #24]
    mov x2, x24
    call _css_skip_esc
    mov x24, x8
    b css_register_rule.find_comma
css_register_rule.fc_ne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_register_rule.fc_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_register_rule.fc_sq
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_register_rule.fc_id
    and w14, w8, #0xff
    cmp w14, #40
    b.eq css_register_rule.fc_id
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_register_rule.fc_dd
    and w14, w8, #0xff
    cmp w14, #41
    b.eq css_register_rule.fc_dd
    cbnz w3, css_register_rule.fc_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_register_rule.seg_done
    b css_register_rule.fc_inc
css_register_rule.fc_id:
    add w3, w3, #1
    b css_register_rule.fc_inc
css_register_rule.fc_dd:
    cbz w3, css_register_rule.fc_inc
    sub w3, w3, #1
    b css_register_rule.fc_inc
css_register_rule.fc_sq:
    mov w2, w8
    b css_register_rule.fc_inc
css_register_rule.fc_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_register_rule.fc_qe
    add x24, x24, #2
    b css_register_rule.find_comma
css_register_rule.fc_qe:
    cmp w8, w2
    b.ne css_register_rule.fc_inc
    mov w2, #0
css_register_rule.fc_inc:
    add x24, x24, #1
    b css_register_rule.find_comma

css_register_rule.seg_done:
    mov x5, x24
    ldr x15, [x28, #24]
    cmp x5, x15
    b.ls css_register_rule.sd_len
    ldr x5, [x28, #24]
css_register_rule.sd_len:
    add x0, x21, x4
    mov x1, x5
    sub x1, x1, x4
    ldr x15, [x28, #24]
    cmp x24, x15
    b.hs css_register_rule.no_cinc
    add x24, x24, #1
css_register_rule.no_cinc:
    call trim_ws
    cbz x2, css_register_rule.comma_loop
    str x8, [x28, #-8]!
    mov x0, x8
    mov x1, x2
    call css_strip_pseudo
    ldr x3, [x28], #8    // sel_ptr
    cbz x2, css_register_rule.comma_loop
    cbz w8, css_register_rule.no_pdesc
    add x16, x3, x2
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi css_register_rule.no_pdesc
    orr w8, w8, #0x4
css_register_rule.no_pdesc:
    str x8, [x28, #-8]!
    mov x0, x3
    mov x1, x2
    call trim_ws
    mov x3, x8
    ldr x8, [x28], #8
    cbz x2, css_register_rule.comma_loop
    str x8, [x28, #-8]!    // pseudo
    str x3, [x28, #-8]!    // sel_ptr
    str x2, [x28, #-8]!    // sel_len
    mov x0, x3
    mov x1, x2
    call css_calc_specificity
    ldp x2, x3, [x28], #16
    ldr x10, [x28], #8    // pseudo
    cmp w8, #0
    b.mi css_register_rule.comma_loop

// Pack layer priority in top byte: (g_cur_layer << 24) | spec
    adrp x16, g_cur_layer
    ldr w5, [x16, :lo12:g_cur_layer]
    cbnz w5, css_register_rule.lyr_ok
    mov w5, #127    // mov r9d, CSS_LAYER_UNLAYERED
css_register_rule.lyr_ok:
    lsl w5, w5, #24
    orr w8, w8, w5

    ldr w4, [x19, #96]    // mov r8d, [rbx + DOC_CSS_RULE_COUNT]
    ldr w15, [x19, #100]    // cmp r8d, [rbx + DOC_CSS_RULE_CAP]
    cmp w4, w15
    b.hs css_register_rule.comma_loop
    ldr x5, [x19, #88]    // mov r9, [rbx + DOC_CSS_RULES_PTR]
    mov x13, #96    // imul r10, r8, RULE_SIZE
    mul x9, x4, x13
    add x5, x5, x9
    str x3, [x5]    // mov [r9 + RULE_SEL_PTR], rcx
    str w2, [x5, #8]    // mov [r9 + RULE_SEL_LEN], edx
    str w8, [x5, #12]    // mov [r9 + RULE_SPEC], eax
    ldr x8, [x28]
    str x8, [x5, #16]    // mov [r9 + RULE_DECL_PTR], rax
    ldr w8, [x28, #8]
    str w8, [x5, #24]    // mov [r9 + RULE_DECL_LEN], eax
    str w4, [x5, #28]    // mov [r9 + RULE_ORDER], r8d
    str w10, [x5, #32]    // mov [r9 + RULE_PSEUDO], r11d
    ldr w8, [x28, #16]
    str w8, [x5, #52]    // mov [r9 + RULE_FLAGS], eax
    add w4, w4, #1
    str w4, [x19, #96]    // mov [rbx + DOC_CSS_RULE_COUNT], r8d

// Compute fast filter (RULE_CLS_MASK, RULE_TAG_REQ, RFLAG_REQ_ID)
    mov x0, x3
    mov x1, x2
    mov x2, x5
    call _css_compute_rule_filter
    b css_register_rule.comma_loop

css_register_rule.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _css_resolve_nested_sel(rdi=doc, rsi=par_ptr, rdx=par_len,
//                                   rcx=child_ptr, r8=child_len, r9=out_len_ptr) -> rax=new_ptr
// Resolves single parent P and single child C into DOC_ARENA:
//  - If C contains '&', replaces every '&' with P (e.g. "&.active" -> ".card.active")
//  - Otherwise emits "P C" (e.g. ".nav" + "> li" -> ".nav > li")
// ============================================================================
_css_resolve_nested_sel:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp+0]=doc, [rsp+8]=out_len_ptr, [rsp+16]=amp_cnt
    str x0, [x28]
    str x5, [x28, #8]
    mov x21, x1    // par_ptr
    mov x22, x2    // par_len
    mov x23, x3    // child_ptr
    mov x24, x4    // child_len

// Count '&' in child
    mov w19, #0
    mov w3, #0
_css_resolve_nested_sel.cnt_amp:
    cmp x3, x24
    b.hs _css_resolve_nested_sel.cnt_done
    ldrb w14, [x23, x3]
    cmp w14, #38
    b.ne _css_resolve_nested_sel.ca_inc
    add w19, w19, #1
_css_resolve_nested_sel.ca_inc:
    add x3, x3, #1
    b _css_resolve_nested_sel.cnt_amp
_css_resolve_nested_sel.cnt_done:
    str w19, [x28, #16]
// Compute output length
    cbz w19, _css_resolve_nested_sel.no_amp_len
    lsl x8, x19, #0
    mul x8, x22, x8
    add x8, x8, x24
    sub x8, x8, x19
    b _css_resolve_nested_sel.alloc_buf
_css_resolve_nested_sel.no_amp_len:
    add x8, x22, x24
    add x8, x8, #1
_css_resolve_nested_sel.alloc_buf:
    cmp x8, #1024
    b.hi _css_resolve_nested_sel.fail
    cbz x8, _css_resolve_nested_sel.fail
    str x8, [x28, #-8]!    // save out_len
    ldr x0, [x28, #8]    // doc
    add x0, x0, #0    // add rdi, DOC_ARENA
    add x1, x8, #1
    call arena_alloc_unaligned
    ldr x2, [x28], #8    // out_len
    cbz x8, _css_resolve_nested_sel.fail
    mov x19, x8    // dst
    ldr x5, [x28, #8]
    str x2, [x5]

    ldr w14, [x28, #16]
    cbz w14, _css_resolve_nested_sel.build_desc

// Replace every '&' in child with par
    mov w4, #0    // out_pos
    mov w5, #0    // in_pos
_css_resolve_nested_sel.rep_loop:
    cmp x5, x24
    b.hs _css_resolve_nested_sel.finish
    ldrb w8, [x23, x5]
    and w14, w8, #0xff
    cmp w14, #38
    b.ne _css_resolve_nested_sel.rep_ch
    stp x5, x4, [x28, #-16]!
    add x0, x19, x4
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldp x5, x4, [x28], #16
    add x4, x4, x22
    add x5, x5, #1
    b _css_resolve_nested_sel.rep_loop
_css_resolve_nested_sel.rep_ch:
    strb w8, [x19, x4]
    add x4, x4, #1
    add x5, x5, #1
    b _css_resolve_nested_sel.rep_loop

_css_resolve_nested_sel.build_desc:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call mem_copy
    mov w14, #32
    strb w14, [x19, x22]
    add x0, x19, x22
    add x0, x0, #1
    mov x1, x23
    mov x2, x24
    call mem_copy
    add x4, x22, x24
    add x4, x4, #1

_css_resolve_nested_sel.finish:
    strb wzr, [x19, x4]
    mov x8, x19
    b _css_resolve_nested_sel.ret
_css_resolve_nested_sel.fail:
    mov w8, #0
_css_resolve_nested_sel.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_process_nested(rdi=doc, rsi=par_sel, rdx=par_len, rcx=body, r8=body_len)
// Scans a rule body for nested selector blocks (&:hover {}, & .child {}, > li {})
// and nested @media/@supports/@layer blocks, resolving and registering them!
// Depth-capped at 16 for fuzz safety.
// ============================================================================
css_process_nested:
    adrp x16, g_css_nest_depth
    ldr w14, [x16, :lo12:g_css_nest_depth]
    cmp w14, #16
    b.hs css_process_nested.ret_cap
    adrp x16, g_css_nest_depth
    ldr w14, [x16, :lo12:g_css_nest_depth]
    add w14, w14, #1
    str w14, [x16, :lo12:g_css_nest_depth]
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // [rsp+0]=doc, [rsp+8]=par_sel, [rsp+16]=par_len,
// [rsp+24]=stmt_start, [rsp+32]=sub_hdr_end,
// [rsp+40]=sub_body_start, [rsp+48]=sub_body_len
    str x0, [x28]
    str x1, [x28, #8]
    str x2, [x28, #16]
    mov x21, x3    // body
    mov x22, x4    // body_len
    mov w23, #0    // pos = 0
    str xzr, [x28, #24]    // stmt_start = 0

css_process_nested.scan:
    cmp x23, x22
    b.hs css_process_nested.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_process_nested.sc_ne
    add x23, x23, #2
    b css_process_nested.scan
css_process_nested.sc_ne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_process_nested.skip_q
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_process_nested.skip_q
    and w14, w8, #0xff
    cmp w14, #47
    b.ne css_process_nested.sc_nc
    add x3, x23, #1
    cmp x3, x22
    b.hs css_process_nested.sc_nc
    ldrb w14, [x21, x3]
    cmp w14, #42
    b.ne css_process_nested.sc_nc
    add x23, x23, #2
css_process_nested.sc_cmt:
    add x3, x23, #1
    cmp x3, x22
    b.hs css_process_nested.done
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne css_process_nested.scc_i
    ldrb w14, [x21, x3]
    cmp w14, #47
    b.ne css_process_nested.scc_i
    add x23, x23, #2
    b css_process_nested.scan
css_process_nested.scc_i:
    add x23, x23, #1
    b css_process_nested.sc_cmt
css_process_nested.sc_nc:
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_process_nested.reset_stmt
    and w14, w8, #0xff
    cmp w14, #123
    b.eq css_process_nested.found_nested
    add x23, x23, #1
    b css_process_nested.scan

css_process_nested.skip_q:
    bfi x2, x8, #0, #8
    add x23, x23, #1
css_process_nested.sq_l:
    cmp x23, x22
    b.hs css_process_nested.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_process_nested.sq_e
    add x23, x23, #2
    b css_process_nested.sq_l
css_process_nested.sq_e:
    add x23, x23, #1
    and w14, w8, #0xff
    and w15, w2, #0xff
    cmp w14, w15
    b.ne css_process_nested.sq_l
    b css_process_nested.scan

css_process_nested.reset_stmt:
    add x23, x23, #1
    str x23, [x28, #24]
    b css_process_nested.scan

css_process_nested.found_nested:
    str x23, [x28, #32]    // sub_hdr_end
    add x23, x23, #1
    str x23, [x28, #40]    // sub_body_start
    mov w3, #1
    mov w2, #0
css_process_nested.bal_rb:
    cmp x23, x22
    b.hs css_process_nested.got_sub
    ldrb w8, [x21, x23]
    cbnz w2, css_process_nested.br_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_process_nested.br_ne
    add x23, x23, #2
    b css_process_nested.bal_rb
css_process_nested.br_ne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_process_nested.br_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_process_nested.br_sq
    and w14, w8, #0xff
    cmp w14, #123
    b.ne css_process_nested.br_rb
    add w3, w3, #1
    add x23, x23, #1
    b css_process_nested.bal_rb
css_process_nested.br_rb:
    and w14, w8, #0xff
    cmp w14, #125
    b.ne css_process_nested.br_inc
    subs w3, w3, #1
    b.eq css_process_nested.got_sub
    add x23, x23, #1
    b css_process_nested.bal_rb
css_process_nested.br_sq:
    mov w2, w8
css_process_nested.br_inc:
    add x23, x23, #1
    b css_process_nested.bal_rb
css_process_nested.br_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_process_nested.br_qe
    add x23, x23, #2
    b css_process_nested.bal_rb
css_process_nested.br_qe:
    cmp w8, w2
    b.ne css_process_nested.br_inc
    mov w2, #0
    add x23, x23, #1
    b css_process_nested.bal_rb

css_process_nested.got_sub:
    mov x8, x23
    ldr x15, [x28, #40]
    sub x8, x8, x15
    str x8, [x28, #48]    // sub_body_len
    cmp x23, x22
    b.hs css_process_nested.proc_sub
    add x23, x23, #1    // past '}'

css_process_nested.proc_sub:
// Trim sub_hdr [stmt_start .. sub_hdr_end)
    ldr x8, [x28, #24]
    add x0, x21, x8
    ldr x1, [x28, #32]
    sub x1, x1, x8
    str x23, [x28, #24]    // next stmt starts after '}'
    call trim_ws
    mov x19, x8    // hdr_ptr
    mov x24, x2    // hdr_len
    cbz x24, css_process_nested.scan

// Check nested @media / @supports / @container / @scope / @layer
    ldrb w14, [x19]
    cmp w14, #64
    b.ne css_process_nested.nested_sel
    cmp x24, #6
    b.lo css_process_nested.scan
    mov x0, x19
    adrp x1, cv_at_media
    add x1, x1, :lo12:cv_at_media
    mov w2, #6
    call str_casecmp
    cbnz x8, css_process_nested.chk_nat_sup
    add x0, x19, #6
    sub x1, x24, #6
    call css_eval_media
    cbz w8, css_process_nested.scan
    b css_process_nested.emit_nat_body
css_process_nested.chk_nat_sup:
    cmp x24, #9
    b.lo css_process_nested.chk_nat_lyr
    mov x0, x19
    adrp x1, cv_at_supports
    add x1, x1, :lo12:cv_at_supports
    mov w2, #9
    call str_casecmp
    cbnz x8, css_process_nested.chk_nat_lyr
    add x0, x19, #9
    sub x1, x24, #9
    call css_eval_supports
    cbz w8, css_process_nested.scan
    b css_process_nested.emit_nat_body
css_process_nested.chk_nat_lyr:
    mov x0, x19
    adrp x1, cv_at_container
    add x1, x1, :lo12:cv_at_container
    mov w2, #10
    call str_casecmp
    cbz x8, css_process_nested.emit_nat_body
    b css_process_nested.scan

css_process_nested.emit_nat_body:
// Register parent selector with sub_body, AND check for deeper nested blocks!
    ldr x8, [x28, #40]
    add x3, x21, x8
    ldr x4, [x28, #48]
    ldr x0, [x28]
    ldr x1, [x28, #8]
    ldr x2, [x28, #16]
    call css_register_rule
    ldr x8, [x28, #40]
    add x3, x21, x8
    ldr x4, [x28, #48]
    ldr x0, [x28]
    ldr x1, [x28, #8]
    ldr x2, [x28, #16]
    call css_process_nested
    b css_process_nested.scan

css_process_nested.nested_sel:
// For each comma-separated P in parent_sel and C in hdr_ptr, resolve & register!
// Split C by top-level ','
    mov w4, #0    // c_pos
css_process_nested.c_loop:
    cmp x4, x24
    b.hs css_process_nested.scan
    mov x5, x4    // c_start
    mov w3, #0
css_process_nested.c_fcm:
    cmp x4, x24
    b.hs css_process_nested.c_got
    ldrb w8, [x19, x4]
    and w14, w8, #0xff
    cmp w14, #40
    b.eq css_process_nested.c_id
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_process_nested.c_id
    and w14, w8, #0xff
    cmp w14, #41
    b.eq css_process_nested.c_dd
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_process_nested.c_dd
    cbnz w3, css_process_nested.c_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_process_nested.c_got
    b css_process_nested.c_inc
css_process_nested.c_id:
    add w3, w3, #1
    b css_process_nested.c_inc
css_process_nested.c_dd:
    cbz w3, css_process_nested.c_inc
    sub w3, w3, #1
css_process_nested.c_inc:
    add x4, x4, #1
    b css_process_nested.c_fcm
css_process_nested.c_got:
    add x0, x19, x5
    mov x1, x4
    sub x1, x1, x5
    cmp x4, x24
    b.hs css_process_nested.c_noinc
    add x4, x4, #1
css_process_nested.c_noinc:
    str x4, [x28, #-8]!
    call trim_ws
    cbz x2, css_process_nested.c_next
// Resolve against each comma-separated P in [rsp+8+8 .. +16]
    mov x9, x8    // C_ptr
    mov x10, x2    // C_len
    stp x10, x9, [x28, #-16]!
    ldr x0, [x28, #32]    // par_sel
    ldr x1, [x28, #40]    // par_len
    mov w4, #0    // p_pos
css_process_nested.p_loop:
    cmp x4, x1
    b.hs css_process_nested.p_done
    mov x5, x4
    mov w3, #0
css_process_nested.p_fcm:
    cmp x4, x1
    b.hs css_process_nested.p_got
    ldrb w8, [x0, x4]
    and w14, w8, #0xff
    cmp w14, #40
    b.eq css_process_nested.p_id
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_process_nested.p_id
    and w14, w8, #0xff
    cmp w14, #41
    b.eq css_process_nested.p_dd
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_process_nested.p_dd
    cbnz w3, css_process_nested.p_inc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq css_process_nested.p_got
    b css_process_nested.p_inc
css_process_nested.p_id:
    add w3, w3, #1
    b css_process_nested.p_inc
css_process_nested.p_dd:
    cbz w3, css_process_nested.p_inc
    sub w3, w3, #1
css_process_nested.p_inc:
    add x4, x4, #1
    b css_process_nested.p_fcm
css_process_nested.p_got:
    stp x1, x0, [x28, #-16]!
    str x4, [x28, #-8]!
    add x0, x0, x5
    mov x1, x4
    sub x1, x1, x5
    call trim_ws
    cbz x2, css_process_nested.p_next
// Call _css_resolve_nested_sel(doc, P, P_len, C, C_len, &new_len)
    sub x28, x28, #16
    ldr x0, [x28, #64]    // doc
    mov x1, x8    // P
// rdx = P_len
    ldr x3, [x28, #48]    // C_ptr
    ldr x4, [x28, #40]    // C_len
    mov x5, x28    // &new_len
    call _css_resolve_nested_sel
    ldr x2, [x28]    // new_len
    add x28, x28, #16
    cbz x8, css_process_nested.p_next
// Register resolved rule AND recurse for deeper nesting!
    stp x2, x8, [x28, #-16]!
    ldr x0, [x28, #64]    // doc
    mov x1, x8
// rdx = new_len
    ldr x9, [x28, #104]    // sub_body_start
    add x3, x21, x9
    ldr x4, [x28, #112]    // sub_body_len
    call css_register_rule
    ldp x2, x1, [x28], #16
    ldr x0, [x28, #48]    // doc
    ldr x9, [x28, #88]    // sub_body_start
    add x3, x21, x9
    ldr x4, [x28, #96]    // sub_body_len
    call css_process_nested
css_process_nested.p_next:
    ldp x4, x1, [x28], #16
    ldr x0, [x28], #8
    cmp x4, x1
    b.hs css_process_nested.p_done
    add x4, x4, #1
    b css_process_nested.p_loop
css_process_nested.p_done:
    ldp x10, x9, [x28], #16
css_process_nested.c_next:
    ldr x4, [x28], #8
    b css_process_nested.c_loop

css_process_nested.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    adrp x16, g_css_nest_depth
    ldr w14, [x16, :lo12:g_css_nest_depth]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_css_nest_depth]
css_process_nested.ret_cap:
    return

// ============================================================================
// Internal: css_parse_stylesheet(rdi=doc, rsi=css_ptr, rdx=css_len)
// Full CSS4 stylesheet parser:
//  - @layer (statement order & block unwrapping), @supports, @container, @scope,
//    @media, @import, @font-face, @keyframes, CSS Nesting (&)
//  - Preserves 100% Acid2 forward-compatible recovery (comments, \}, stray ';')!
// ============================================================================
css_parse_stylesheet:
    adrp x16, g_css_parse_depth
    ldr w14, [x16, :lo12:g_css_parse_depth]
    cmp w14, #32
    b.hs css_parse_stylesheet.depth_ret
    adrp x16, g_css_parse_depth
    ldr w14, [x16, :lo12:g_css_parse_depth]
    add w14, w14, #1
    str w14, [x16, :lo12:g_css_parse_depth]
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // [rsp+0]=sel_start, [rsp+8]=sel_end, [rsp+16]=decl_ptr,
// [rsp+24]=decl_len, [rsp+32]=has_inner_brace
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, #0
    cbz x21, css_parse_stylesheet.done
    cmp x22, #0
    b.le css_parse_stylesheet.done

css_parse_stylesheet.top_loop:
    cmp x23, x22
    b.hs css_parse_stylesheet.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_parse_stylesheet.t_inc
    and w14, w8, #0xff
    cmp w14, #47
    b.ne css_parse_stylesheet.chk_at
    add x3, x23, #1
    cmp x3, x22
    b.hs css_parse_stylesheet.chk_at
    ldrb w14, [x21, x3]
    cmp w14, #42
    b.ne css_parse_stylesheet.chk_at
    add x23, x23, #2
css_parse_stylesheet.t_cmt:
    add x3, x23, #1
    cmp x3, x22
    b.hs css_parse_stylesheet.done
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne css_parse_stylesheet.t_cmt_inc
    ldrb w14, [x21, x3]
    cmp w14, #47
    b.ne css_parse_stylesheet.t_cmt_inc
    add x23, x23, #2
    b css_parse_stylesheet.top_loop
css_parse_stylesheet.t_cmt_inc:
    add x23, x23, #1
    b css_parse_stylesheet.t_cmt

css_parse_stylesheet.t_inc:
    add x23, x23, #1
    b css_parse_stylesheet.top_loop

css_parse_stylesheet.chk_at:
    and w14, w8, #0xff
    cmp w14, #64
    b.ne css_parse_stylesheet.read_rule
    mov x24, x23    // at_start
    mov w2, #0    // quote char
css_parse_stylesheet.at_scan:
    cmp x23, x22
    b.hs css_parse_stylesheet.done
    ldrb w8, [x21, x23]
    cbnz w2, css_parse_stylesheet.at_q
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_parse_stylesheet.at_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_parse_stylesheet.at_sq
    and w14, w8, #0xff
    cmp w14, #47
    b.ne css_parse_stylesheet.at_nc
    add x3, x23, #1
    cmp x3, x22
    b.hs css_parse_stylesheet.at_nc
    ldrb w14, [x21, x3]
    cmp w14, #42
    b.ne css_parse_stylesheet.at_nc
    add x23, x23, #2
css_parse_stylesheet.at_cmt:
    add x3, x23, #1
    cmp x3, x22
    b.hs css_parse_stylesheet.done
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne css_parse_stylesheet.atc_i
    ldrb w14, [x21, x3]
    cmp w14, #47
    b.ne css_parse_stylesheet.atc_i
    add x23, x23, #2
    b css_parse_stylesheet.at_scan
css_parse_stylesheet.atc_i:
    add x23, x23, #1
    b css_parse_stylesheet.at_cmt
css_parse_stylesheet.at_nc:
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_parse_stylesheet.at_stmt
    and w14, w8, #0xff
    cmp w14, #123
    b.eq css_parse_stylesheet.at_block
    b css_parse_stylesheet.at_scan
css_parse_stylesheet.at_sq:
    mov w2, w8
    add x23, x23, #1
    b css_parse_stylesheet.at_scan
css_parse_stylesheet.at_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_parse_stylesheet.at_qe
    add x23, x23, #2
    b css_parse_stylesheet.at_scan
css_parse_stylesheet.at_qe:
    cmp w8, w2
    b.ne css_parse_stylesheet.at_qi
    mov w2, #0
css_parse_stylesheet.at_qi:
    add x23, x23, #1
    b css_parse_stylesheet.at_scan

// --- Statement-form at-rule (@layer a, b, c; or @import url(...);) ---
css_parse_stylesheet.at_stmt:
    sub x4, x23, #1
    sub x4, x4, x24    // stmt_len
    cmp x4, #7
    b.lo css_parse_stylesheet.top_loop
// Check @layer statement
    str x4, [x28, #-8]!
    add x0, x21, x24
    adrp x1, cv_at_layer
    add x1, x1, :lo12:cv_at_layer
    mov w2, #6
    call str_casecmp
    ldr x4, [x28], #8
    cbnz x8, css_parse_stylesheet.chk_at_import
// Split [r15+6 .. r15+r8) by ',' and register each layer name in order!
    add x5, x24, #6
    add x9, x24, x4
css_parse_stylesheet.ls_loop:
    cmp x5, x9
    b.hs css_parse_stylesheet.top_loop
    mov x10, x5
css_parse_stylesheet.ls_cm:
    cmp x5, x9
    b.hs css_parse_stylesheet.ls_reg
    ldrb w14, [x21, x5]
    cmp w14, #44
    b.eq css_parse_stylesheet.ls_reg
    add x5, x5, #1
    b css_parse_stylesheet.ls_cm
css_parse_stylesheet.ls_reg:
    stp x9, x5, [x28, #-16]!
    add x0, x21, x10
    mov x1, x5
    sub x1, x1, x10
    call css_layer_find_or_add
    ldp x9, x5, [x28], #16
    cmp x5, x9
    b.hs css_parse_stylesheet.top_loop
    add x5, x5, #1
    b css_parse_stylesheet.ls_loop

css_parse_stylesheet.chk_at_import:
    cmp x4, #8
    b.lo css_parse_stylesheet.top_loop
    str x4, [x28, #-8]!
    add x0, x21, x24
    adrp x1, cv_at_import
    add x1, x1, :lo12:cv_at_import
    mov w2, #7
    call str_casecmp
    ldr x4, [x28], #8
    cbnz x8, css_parse_stylesheet.top_loop
// Extract URL from @import url("...") [media-query] or @import "..." [media-query]
    str x19, [x28, #-8]!    // preserve rbx = DomDoc* across @import parsing!
    add x0, x21, x24
    add x0, x0, #7
    sub x1, x4, #7
    call trim_ws
    mov x5, x8
    mov x9, x2
    cmp x9, #3
    b.lo css_parse_stylesheet.imp_pop_top
    mov w19, #0    // media_ptr = 0
    mov w10, #0    // media_len = 0
// Check url(
    cmp x9, #6
    b.lo css_parse_stylesheet.imp_quote
    stp x9, x5, [x28, #-16]!
    mov x0, x5
    adrp x1, cv_url_lp
    add x1, x1, :lo12:cv_url_lp
    mov w2, #4
    call str_casecmp
    ldp x9, x5, [x28], #16
    cbnz x8, css_parse_stylesheet.imp_quote
    add x5, x5, #4
    sub x9, x9, #4
    mov w3, #0
css_parse_stylesheet.imp_rp:
    cmp x3, x9
    b.hs css_parse_stylesheet.imp_pop_top
    ldrb w14, [x5, x3]
    cmp w14, #41
    b.eq css_parse_stylesheet.imp_got_u
    add x3, x3, #1
    b css_parse_stylesheet.imp_rp
css_parse_stylesheet.imp_got_u:
// Trailing media query sits at [r9 + rcx + 1 .. r9 + r10)
    add x19, x5, x3
    add x19, x19, #1
    mov x10, x9
    sub x10, x10, x3
    sub x10, x10, #1
    mov x0, x5
    mov x1, x3
    call trim_ws
    mov x5, x8
    mov x9, x2
    cmp x9, #2
    b.lo css_parse_stylesheet.imp_chk_media
    ldrb w14, [x5]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_parse_stylesheet.imp_strip
    and w14, w8, #0xff
    cmp w14, #39
    b.ne css_parse_stylesheet.imp_chk_media
css_parse_stylesheet.imp_strip:
    add x16, x5, x9
    ldrb w14, [x16, #-1]
    and w15, w8, #0xff
    cmp w14, w15
    b.ne css_parse_stylesheet.imp_chk_media
    add x5, x5, #1
    sub x9, x9, #2
    b css_parse_stylesheet.imp_chk_media
css_parse_stylesheet.imp_quote:
    ldrb w14, [x5]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_parse_stylesheet.iq_go
    and w14, w8, #0xff
    cmp w14, #39
    b.ne css_parse_stylesheet.imp_pop_top
css_parse_stylesheet.iq_go:
    add x5, x5, #1
    sub x9, x9, #1
    mov w3, #0
css_parse_stylesheet.iq_end:
    cmp x3, x9
    b.hs css_parse_stylesheet.imp_pop_top
    ldrb w14, [x5, x3]
    and w15, w8, #0xff
    cmp w14, w15
    b.eq css_parse_stylesheet.iq_found
    add x3, x3, #1
    b css_parse_stylesheet.iq_end
css_parse_stylesheet.iq_found:
    add x19, x5, x3
    add x19, x19, #1
    mov x10, x9
    sub x10, x10, x3
    sub x10, x10, #1
    mov x9, x3
css_parse_stylesheet.imp_chk_media:
    cbz x19, css_parse_stylesheet.imp_store
    cmp x10, #0
    b.le css_parse_stylesheet.imp_store
    stp x9, x5, [x28, #-16]!
    mov x0, x19
    mov x1, x10
    call trim_ws
    mov x0, x8
    mov x1, x2
    cbz x1, css_parse_stylesheet.imp_m_ok
    call css_eval_media
    cbnz w8, css_parse_stylesheet.imp_m_ok
    ldp x9, x5, [x28], #16
    ldr x19, [x28], #8
    b css_parse_stylesheet.top_loop
css_parse_stylesheet.imp_m_ok:
    ldp x9, x5, [x28], #16
css_parse_stylesheet.imp_store:
    mov x0, x5
    mov x1, x9
    call css_add_import_url
css_parse_stylesheet.imp_pop_top:
    ldr x19, [x28], #8
    b css_parse_stylesheet.top_loop

// --- Block-form at-rule (@media, @layer, @supports, @container, @scope, @font-face, @keyframes) ---
css_parse_stylesheet.at_block:
    sub x4, x23, #1    // hdr_end
    mov x5, x23    // body_start
    mov w3, #1
    mov w2, #0
css_parse_stylesheet.at_bloop:
    cmp x23, x22
    b.hs css_parse_stylesheet.at_body_eof
    ldrb w8, [x21, x23]
    cbnz w2, css_parse_stylesheet.ab_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_parse_stylesheet.ab_ne
    add x23, x23, #2
    b css_parse_stylesheet.at_bloop
css_parse_stylesheet.ab_ne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_parse_stylesheet.ab_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_parse_stylesheet.ab_sq
    and w14, w8, #0xff
    cmp w14, #47
    b.ne css_parse_stylesheet.ab_nc
    add x9, x23, #1
    cmp x9, x22
    b.hs css_parse_stylesheet.ab_nc
    ldrb w14, [x21, x9]
    cmp w14, #42
    b.ne css_parse_stylesheet.ab_nc
    add x23, x23, #2
css_parse_stylesheet.ab_cmt:
    add x9, x23, #1
    cmp x9, x22
    b.hs css_parse_stylesheet.at_body_eof
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne css_parse_stylesheet.abc_i
    ldrb w14, [x21, x9]
    cmp w14, #47
    b.ne css_parse_stylesheet.abc_i
    add x23, x23, #2
    b css_parse_stylesheet.at_bloop
css_parse_stylesheet.abc_i:
    add x23, x23, #1
    b css_parse_stylesheet.ab_cmt
css_parse_stylesheet.ab_nc:
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #123
    b.ne css_parse_stylesheet.ab_rb
    add w3, w3, #1
    b css_parse_stylesheet.at_bloop
css_parse_stylesheet.ab_rb:
    and w14, w8, #0xff
    cmp w14, #125
    b.ne css_parse_stylesheet.at_bloop
    subs w3, w3, #1
    b.ne css_parse_stylesheet.at_bloop
    sub x9, x23, #1
    b css_parse_stylesheet.at_body_ready
css_parse_stylesheet.ab_sq:
    mov w2, w8
    add x23, x23, #1
    b css_parse_stylesheet.at_bloop
css_parse_stylesheet.ab_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_parse_stylesheet.ab_qe
    add x23, x23, #2
    b css_parse_stylesheet.at_bloop
css_parse_stylesheet.ab_qe:
    cmp w8, w2
    b.ne css_parse_stylesheet.ab_qi
    mov w2, #0
css_parse_stylesheet.ab_qi:
    add x23, x23, #1
    b css_parse_stylesheet.at_bloop
css_parse_stylesheet.at_body_eof:
    mov x9, x23
css_parse_stylesheet.at_body_ready:
    mov x10, x4
    sub x10, x10, x24    // hdr_len

// @media
    cmp x10, #6
    b.lo css_parse_stylesheet.top_loop
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x24
    adrp x1, cv_at_media
    add x1, x1, :lo12:cv_at_media
    mov w2, #6
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz x8, css_parse_stylesheet.chk_at_layer_blk
    stp x9, x5, [x28, #-16]!
    add x0, x21, x24
    add x0, x0, #6
    sub x1, x10, #6
    call css_eval_media
    ldp x9, x5, [x28], #16
    cbz w8, css_parse_stylesheet.top_loop
    cmp x9, x5
    b.ls css_parse_stylesheet.top_loop
    mov x0, x19
    add x1, x21, x5
    mov x2, x9
    sub x2, x2, x5
    call css_parse_stylesheet
    b css_parse_stylesheet.top_loop

css_parse_stylesheet.chk_at_layer_blk:
// @layer [name] { ... }
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x21, x24
    adrp x1, cv_at_layer
    add x1, x1, :lo12:cv_at_layer
    mov w2, #6
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbnz x8, css_parse_stylesheet.chk_at_supports_blk
    cmp x9, x5
    b.ls css_parse_stylesheet.top_loop
    stp x9, x5, [x28, #-16]!
    add x0, x21, x24
    add x0, x0, #6
    sub x1, x10, #6
    call css_layer_find_or_add
    ldp x9, x5, [x28], #16
    adrp x16, g_cur_layer
    ldr w3, [x16, :lo12:g_cur_layer]
    str x3, [x28, #-8]!
    adrp x16, g_cur_layer
    str w8, [x16, :lo12:g_cur_layer]
    mov x0, x19
    add x1, x21, x5
    mov x2, x9
    sub x2, x2, x5
    call css_parse_stylesheet
    ldr x3, [x28], #8
    adrp x16, g_cur_layer
    str w3, [x16, :lo12:g_cur_layer]
    b css_parse_stylesheet.top_loop

css_parse_stylesheet.chk_at_supports_blk:
    cmp x10, #9
    b.lo css_parse_stylesheet.chk_at_scope_blk
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x21, x24
    adrp x1, cv_at_supports
    add x1, x1, :lo12:cv_at_supports
    mov w2, #9
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbnz x8, css_parse_stylesheet.chk_at_container_blk
    stp x9, x5, [x28, #-16]!
    add x0, x21, x24
    add x0, x0, #9
    sub x1, x10, #9
    call css_eval_supports
    ldp x9, x5, [x28], #16
    cbz w8, css_parse_stylesheet.top_loop
    cmp x9, x5
    b.ls css_parse_stylesheet.top_loop
    mov x0, x19
    add x1, x21, x5
    mov x2, x9
    sub x2, x2, x5
    call css_parse_stylesheet
    b css_parse_stylesheet.top_loop

css_parse_stylesheet.chk_at_container_blk:
    cmp x10, #10
    b.lo css_parse_stylesheet.chk_at_scope_blk
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x21, x24
    adrp x1, cv_at_container
    add x1, x1, :lo12:cv_at_container
    mov w2, #10
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbnz x8, css_parse_stylesheet.chk_at_ff
// Evaluate any (min-width)/(max-width) in container query against viewport fallback
    stp x9, x5, [x28, #-16]!
    add x0, x21, x24
    add x0, x0, #10
    sub x1, x10, #10
    call css_eval_media
    ldp x9, x5, [x28], #16
    cbz w8, css_parse_stylesheet.top_loop
    cmp x9, x5
    b.ls css_parse_stylesheet.top_loop
    mov x0, x19
    add x1, x21, x5
    mov x2, x9
    sub x2, x2, x5
    call css_parse_stylesheet
    b css_parse_stylesheet.top_loop

css_parse_stylesheet.chk_at_scope_blk:
    cmp x10, #6
    b.lo css_parse_stylesheet.top_loop
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x21, x24
    adrp x1, cv_at_scope
    add x1, x1, :lo12:cv_at_scope
    mov w2, #6
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbnz x8, css_parse_stylesheet.top_loop
    cmp x9, x5
    b.ls css_parse_stylesheet.top_loop
    mov x0, x19
    add x1, x21, x5
    mov x2, x9
    sub x2, x2, x5
    call css_parse_stylesheet
    b css_parse_stylesheet.top_loop

css_parse_stylesheet.chk_at_ff:
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x0, x21, x24
    adrp x1, cv_at_fontface
    add x1, x1, :lo12:cv_at_fontface
    mov w2, #10
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    cbnz x8, css_parse_stylesheet.chk_at_kf
    cmp x9, x5
    b.ls css_parse_stylesheet.top_loop
    add x0, x21, x5
    mov x1, x9
    sub x1, x1, x5
    call css_parse_fontface_body
    b css_parse_stylesheet.top_loop

css_parse_stylesheet.chk_at_kf:
    add x0, x21, x24
    adrp x1, cv_at_keyframes
    add x1, x1, :lo12:cv_at_keyframes
    mov w2, #10
    call str_casecmp
    cbnz x8, css_parse_stylesheet.chk_at_scope_blk
    adrp x16, g_css_keyframes
    ldr w14, [x16, :lo12:g_css_keyframes]
    add w14, w14, #1
    str w14, [x16, :lo12:g_css_keyframes]
    b css_parse_stylesheet.top_loop

// --- Normal Style Rule: selector { declarations [nested rules] } ---
css_parse_stylesheet.read_rule:
    str x23, [x28]    // sel_start
    mov w2, #0
css_parse_stylesheet.find_lb:
    cmp x23, x22
    b.hs css_parse_stylesheet.done
    ldrb w8, [x21, x23]
    cbnz w2, css_parse_stylesheet.flb_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_parse_stylesheet.flb_noesc
    add x23, x23, #2
    b css_parse_stylesheet.find_lb
css_parse_stylesheet.flb_noesc:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_parse_stylesheet.flb_setq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_parse_stylesheet.flb_setq
    and w14, w8, #0xff
    cmp w14, #47
    b.ne css_parse_stylesheet.flb_nocmt
    add x3, x23, #1
    cmp x3, x22
    b.hs css_parse_stylesheet.flb_nocmt
    ldrb w14, [x21, x3]
    cmp w14, #42
    b.ne css_parse_stylesheet.flb_nocmt
    add x23, x23, #2
css_parse_stylesheet.flb_cmt:
    add x3, x23, #1
    cmp x3, x22
    b.hs css_parse_stylesheet.done
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne css_parse_stylesheet.flb_cinc
    ldrb w14, [x21, x3]
    cmp w14, #47
    b.ne css_parse_stylesheet.flb_cinc
    add x23, x23, #2
    b css_parse_stylesheet.find_lb
css_parse_stylesheet.flb_cinc:
    add x23, x23, #1
    b css_parse_stylesheet.flb_cmt
css_parse_stylesheet.flb_nocmt:
    and w14, w8, #0xff
    cmp w14, #123
    b.eq css_parse_stylesheet.got_lb
    and w14, w8, #0xff
    cmp w14, #125
    b.eq css_parse_stylesheet.t_inc
    add x23, x23, #1
    b css_parse_stylesheet.find_lb
css_parse_stylesheet.flb_setq:
    mov w2, w8
    add x23, x23, #1
    b css_parse_stylesheet.find_lb
css_parse_stylesheet.flb_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_parse_stylesheet.flb_qend
    add x23, x23, #2
    b css_parse_stylesheet.find_lb
css_parse_stylesheet.flb_qend:
    cmp w8, w2
    b.ne css_parse_stylesheet.flb_qinc
    mov w2, #0
css_parse_stylesheet.flb_qinc:
    add x23, x23, #1
    b css_parse_stylesheet.find_lb

css_parse_stylesheet.got_lb:
    str x23, [x28, #8]    // sel_end
    add x23, x23, #1
    add x8, x21, x23
    str x8, [x28, #16]    // decl_ptr
    mov x24, x23    // decl_start
    str wzr, [x28, #32]    // has_inner_brace = 0
    mov w3, #1
    mov w2, #0
css_parse_stylesheet.find_rb:
    cmp x23, x22
    b.hs css_parse_stylesheet.got_rb
    ldrb w8, [x21, x23]
    cbnz w2, css_parse_stylesheet.frb_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_parse_stylesheet.frb_noesc
    add x23, x23, #2    // Acid2: error: \}; does NOT close block!
    b css_parse_stylesheet.find_rb
css_parse_stylesheet.frb_noesc:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_parse_stylesheet.frb_setq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_parse_stylesheet.frb_setq
    and w14, w8, #0xff
    cmp w14, #47
    b.ne css_parse_stylesheet.frb_nocmt
    add x4, x23, #1
    cmp x4, x22
    b.hs css_parse_stylesheet.frb_nocmt
    ldrb w14, [x21, x4]
    cmp w14, #42
    b.ne css_parse_stylesheet.frb_nocmt
    add x23, x23, #2
css_parse_stylesheet.frb_cmt:
    add x4, x23, #1
    cmp x4, x22
    b.hs css_parse_stylesheet.got_rb
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne css_parse_stylesheet.frb_cinc
    ldrb w14, [x21, x4]
    cmp w14, #47
    b.ne css_parse_stylesheet.frb_cinc
    add x23, x23, #2
    b css_parse_stylesheet.find_rb
css_parse_stylesheet.frb_cinc:
    add x23, x23, #1
    b css_parse_stylesheet.frb_cmt
css_parse_stylesheet.frb_nocmt:
    and w14, w8, #0xff
    cmp w14, #123
    b.ne css_parse_stylesheet.frb_chk_rb
    mov w14, #1    // detected CSS Nesting!
    str w14, [x28, #32]
    add w3, w3, #1
    add x23, x23, #1
    b css_parse_stylesheet.find_rb
css_parse_stylesheet.frb_chk_rb:
    and w14, w8, #0xff
    cmp w14, #125
    b.ne css_parse_stylesheet.frb_inc
    subs w3, w3, #1
    b.eq css_parse_stylesheet.got_rb
    add x23, x23, #1
    b css_parse_stylesheet.find_rb
css_parse_stylesheet.frb_setq:
    mov w2, w8
css_parse_stylesheet.frb_inc:
    add x23, x23, #1
    b css_parse_stylesheet.find_rb
css_parse_stylesheet.frb_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_parse_stylesheet.frb_qend
    add x23, x23, #2
    b css_parse_stylesheet.find_rb
css_parse_stylesheet.frb_qend:
    cmp w8, w2
    b.ne css_parse_stylesheet.frb_inc
    mov w2, #0
    add x23, x23, #1
    b css_parse_stylesheet.find_rb

css_parse_stylesheet.got_rb:
    mov x8, x23
    sub x8, x8, x24
    str x8, [x28, #24]
    cmp x23, x22
    b.hs css_parse_stylesheet.reg_rule
    add x23, x23, #1

css_parse_stylesheet.reg_rule:
    ldr x8, [x28]
    add x1, x21, x8
    ldr x2, [x28, #8]
    sub x2, x2, x8
    mov x0, x19
    ldr x3, [x28, #16]
    ldr x4, [x28, #24]
    call css_register_rule

// If nested '{ ... }' was present, resolve and register nested rules!
    ldr w14, [x28, #32]
    cbz w14, css_parse_stylesheet.top_loop
    ldr x8, [x28]
    add x1, x21, x8
    ldr x2, [x28, #8]
    sub x2, x2, x8
    mov x0, x19
    ldr x3, [x28, #16]
    ldr x4, [x28, #24]
    call css_process_nested
    b css_parse_stylesheet.top_loop

css_parse_stylesheet.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    adrp x16, g_css_parse_depth
    ldr w14, [x16, :lo12:g_css_parse_depth]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_css_parse_depth]
css_parse_stylesheet.depth_ret:
    return

// ============================================================================
// Internal: css_prev_elem_sibling(rdi=doc, esi=node_idx) -> eax = prev_elem_idx or -1
// ============================================================================
css_prev_elem_sibling:
    ldr x4, [x0, #24]    // mov r8, [rdi + DOC_NODES_PTR]
    sxtw x3, w1
    lsl x3, x3, #7
    add x16, x4, x3    // mov eax, [r8 + rcx + NODE_PARENT]
    ldr w8, [x16, #8]
    cmp w8, #0
    b.mi css_prev_elem_sibling.none
    lsl x8, x8, #7
    add x16, x4, x8    // mov ecx, [r8 + rax + NODE_FIRST_CHILD]
    ldr w3, [x16, #12]
    mov w2, #-1
css_prev_elem_sibling.walk:
    cmp w3, #0
    b.mi css_prev_elem_sibling.none
    cmp w3, w1
    b.eq css_prev_elem_sibling.found
    sxtw x5, w3
    lsl x5, x5, #7
    ldr w14, [x4, x5]    // cmp dword [r8 + r9 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne css_prev_elem_sibling.next
    mov w2, w3
css_prev_elem_sibling.next:
    add x16, x4, x5    // mov ecx, [r8 + r9 + NODE_NEXT_SIBLING]
    ldr w3, [x16, #20]
    b css_prev_elem_sibling.walk
css_prev_elem_sibling.found:
    mov w8, w2
    return
css_prev_elem_sibling.none:
    mov w8, #-1
    return

// ============================================================================
// Internal: css_next_elem_sibling(rdi=doc, esi=node_idx) -> eax = next_elem_idx or -1
// ============================================================================
css_next_elem_sibling:
    cmp w1, #0
    b.mi css_next_elem_sibling.none
    ldr w15, [x0, #32]    // cmp esi, [rdi + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs css_next_elem_sibling.none
    ldr x4, [x0, #24]    // mov r8, [rdi + DOC_NODES_PTR]
    sxtw x3, w1
    lsl x3, x3, #7
    add x16, x4, x3    // mov ecx, [r8 + rcx + NODE_NEXT_SIBLING]
    ldr w3, [x16, #20]
css_next_elem_sibling.walk:
    cmp w3, #0
    b.mi css_next_elem_sibling.none
    sxtw x5, w3
    lsl x5, x5, #7
    ldr w14, [x4, x5]    // cmp dword [r8 + r9 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.eq css_next_elem_sibling.found
    add x16, x4, x5    // mov ecx, [r8 + r9 + NODE_NEXT_SIBLING]
    ldr w3, [x16, #20]
    b css_next_elem_sibling.walk
css_next_elem_sibling.found:
    mov w8, w3
    return
css_next_elem_sibling.none:
    mov w8, #-1
    return

// ============================================================================
// Internal: css_match_nth(edi=index_1based, rsi=expr_ptr, rdx=expr_len) -> eax=1/0
// Matches odd, even, B, An, An+B, An-B, n+B, -n+B, 2n + 1, etc.
// ============================================================================
css_match_nth:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp+0]=idx, [rsp+8]=tmp_i64
    str w0, [x28]
    mov x0, x1
    mov x1, x2
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, css_match_nth.no

// Check "odd" / "even"
    mov x0, x21
    mov x1, x22
    adrp x2, cv_odd
    add x2, x2, :lo12:cv_odd
    mov w3, #3
    call str_eq_ci
    cbz w8, css_match_nth.chk_even
    ldr w8, [x28]
    and w8, w8, #0x1
    b css_match_nth.ret
css_match_nth.chk_even:
    mov x0, x21
    mov x1, x22
    adrp x2, cv_even
    add x2, x2, :lo12:cv_even
    mov w3, #4
    call str_eq_ci
    cbz w8, css_match_nth.find_n
    ldr w8, [x28]
    and w8, w8, #0x1
    eor w8, w8, #0x1
    b css_match_nth.ret

css_match_nth.find_n:
// Strip optional " of ..." suffix
    mov w3, #0
css_match_nth.f_of:
    add x8, x3, #3
    cmp x8, x22
    b.hs css_match_nth.scan_n
    ldrb w14, [x21, x3]
    cmp w14, #32
    b.hi css_match_nth.f_of_i
    add x16, x21, x3
    ldrb w8, [x16, #1]
    orr w14, w8, #0x20
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #111
    b.ne css_match_nth.f_of_i
    add x16, x21, x3
    ldrb w8, [x16, #2]
    orr w14, w8, #0x20
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #102
    b.ne css_match_nth.f_of_i
    add x16, x21, x3
    ldrb w14, [x16, #3]
    cmp w14, #32
    b.hi css_match_nth.f_of_i
    mov x22, x3
    b css_match_nth.scan_n
css_match_nth.f_of_i:
    add x3, x3, #1
    b css_match_nth.f_of

css_match_nth.scan_n:
    mov x23, #-1    // pos of 'n'/'N'
    mov w3, #0
css_match_nth.sn_l:
    cmp x3, x22
    b.hs css_match_nth.sn_done
    ldrb w8, [x21, x3]
    and w14, w8, #0xff
    cmp w14, #110
    b.eq css_match_nth.sn_hit
    and w14, w8, #0xff
    cmp w14, #78
    b.eq css_match_nth.sn_hit
    add x3, x3, #1
    b css_match_nth.sn_l
css_match_nth.sn_hit:
    mov x23, x3
css_match_nth.sn_done:
    cmp x23, #0
    b.pl css_match_nth.has_n
// Pure integer B
    mov x0, x21
    mov x1, x22
    add x2, x28, #8
    call dec_to_i64
    cbz x8, css_match_nth.no
    ldr w8, [x28, #8]
    ldr w15, [x28]
    cmp w8, w15
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b css_match_nth.ret

css_match_nth.has_n:
// Parse A from [0..r14)
    mov x0, x21
    mov x1, x23
    call trim_ws
    cbz x2, css_match_nth.a_one
    cmp x2, #1
    b.ne css_match_nth.a_num
    ldrb w14, [x8]
    cmp w14, #43
    b.eq css_match_nth.a_one
    ldrb w14, [x8]
    cmp w14, #45
    b.eq css_match_nth.a_neg1
css_match_nth.a_num:
    mov x0, x8
    mov x1, x2
    add x2, x28, #8
    call dec_to_i64
    cbz x8, css_match_nth.no
    ldr x24, [x28, #8]    // A
    b css_match_nth.parse_b
css_match_nth.a_one:
    mov w24, #1
    b css_match_nth.parse_b
css_match_nth.a_neg1:
    mov x24, #-1

css_match_nth.parse_b:
// Parse B from [r14+1..r13), allowing space after '+' or '-' (e.g. "2n + 1")
    add x0, x21, x23
    add x0, x0, #1
    mov x1, x22
    sub x1, x1, x23
    sub x1, x1, #1
    call trim_ws
    mov w19, #0    // B = 0
    cbz x2, css_match_nth.eval_ab
    mov x4, x8
    mov x5, x2
    mov w9, #0    // b_neg
    ldrb w8, [x4]
    and w14, w8, #0xff
    cmp w14, #45
    b.eq css_match_nth.b_set_neg
    and w14, w8, #0xff
    cmp w14, #43
    b.eq css_match_nth.b_skip_s
    b css_match_nth.b_num
css_match_nth.b_set_neg:
    mov w9, #1
css_match_nth.b_skip_s:
    add x4, x4, #1
    sub x5, x5, #1
    mov x0, x4
    mov x1, x5
    call trim_ws
    mov x4, x8
    mov x5, x2
css_match_nth.b_num:
    cbz x5, css_match_nth.no
    mov x0, x4
    mov x1, x5
    add x2, x28, #8
    call dec_to_i64
    cbz x8, css_match_nth.no
    ldr x19, [x28, #8]
    cbz w9, css_match_nth.eval_ab
    neg x19, x19

css_match_nth.eval_ab:
// diff = index - B
    ldrsw x8, [x28]
    sub x8, x8, x19
    cmp x24, #0
    b.eq css_match_nth.a_zero
    b.gt css_match_nth.a_pos
// A < 0: need diff <= 0 and (-diff) % (-A) == 0
    cmp x8, #0
    b.gt css_match_nth.no
    neg x8, x8
    neg x24, x24
    mov w2, #0
    udiv x12, x8, x24
    msub x2, x12, x24, x8
    mov x8, x12
    cmp x2, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b css_match_nth.ret
css_match_nth.a_pos:
    cmp x8, #0
    b.mi css_match_nth.no
    mov w2, #0
    udiv x12, x8, x24
    msub x2, x12, x24, x8
    mov x8, x12
    cmp x2, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b css_match_nth.ret
css_match_nth.a_zero:
    cmp x8, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b css_match_nth.ret
css_match_nth.no:
    mov w8, #0
css_match_nth.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_str_eq_opt(rdi=a, rsi=alen, rdx=b, rcx=blen, r8d=ci) -> eax=1/0
// ============================================================================
_css_str_eq_opt:
    cbnz w4, str_eq_ci
    b str_eq

// ============================================================================
// Internal: _css_attr_match(rdi=aval, rsi=alen, rdx=exp, rcx=elen, r8d=op, r9d=ci) -> eax=1/0
// op: 1='=', 2='~=', 3='|=', 4='^=', 5='$=', 6='*='
// ============================================================================
_css_attr_match:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0    // aval
    mov x22, x1    // alen
    mov x23, x2    // exp
    mov x24, x3    // elen
    mov w19, w5    // ci

    cmp w4, #1
    b.eq _css_attr_match.op_eq
    cmp w4, #2
    b.eq _css_attr_match.op_tilde
    cmp w4, #3
    b.eq _css_attr_match.op_pipe
    cmp w4, #4
    b.eq _css_attr_match.op_caret
    cmp w4, #5
    b.eq _css_attr_match.op_dollar
    cmp w4, #6
    b.eq _css_attr_match.op_star
    b _css_attr_match.no

_css_attr_match.op_eq:
    mov w4, w19
    call _css_str_eq_opt
    b _css_attr_match.ret

_css_attr_match.op_tilde:
    cbz x24, _css_attr_match.no
    cbz w19, _css_attr_match.ot_cs
// Case-insensitive word scan
    mov w4, #0
_css_attr_match.ot_loop:
    cmp x4, x22
    b.hs _css_attr_match.no
    ldrb w14, [x21, x4]
    cmp w14, #32
    b.ls _css_attr_match.ot_inc
    mov x5, x4
_css_attr_match.ot_sc:
    cmp x4, x22
    b.hs _css_attr_match.ot_cmp
    ldrb w14, [x21, x4]
    cmp w14, #32
    b.ls _css_attr_match.ot_cmp
    add x4, x4, #1
    b _css_attr_match.ot_sc
_css_attr_match.ot_cmp:
    mov x8, x4
    sub x8, x8, x5
    cmp x8, x24
    b.ne _css_attr_match.ot_loop
    str x4, [x28, #-8]!
    add x0, x21, x5
    mov x1, x8
    mov x2, x23
    mov x3, x24
    call str_eq_ci
    ldr x4, [x28], #8
    cbnz w8, _css_attr_match.yes
    b _css_attr_match.ot_loop
_css_attr_match.ot_inc:
    add x4, x4, #1
    b _css_attr_match.ot_loop
_css_attr_match.ot_cs:
    call css_class_list_contains
    b _css_attr_match.ret

_css_attr_match.op_pipe:
// Exact match OR prefix followed by '-'
    cmp x22, x24
    b.lo _css_attr_match.no
    mov x0, x21
    mov x1, x24
    mov x2, x23
    mov x3, x24
    mov w4, w19
    call _css_str_eq_opt
    cbz w8, _css_attr_match.no
    cmp x22, x24
    b.eq _css_attr_match.yes
    ldrb w14, [x21, x24]
    cmp w14, #45
    b.eq _css_attr_match.yes
    b _css_attr_match.no

_css_attr_match.op_caret:
    cbz x24, _css_attr_match.no
    cmp x22, x24
    b.lo _css_attr_match.no
    mov x0, x21
    mov x1, x24
    mov x2, x23
    mov x3, x24
    mov w4, w19
    call _css_str_eq_opt
    b _css_attr_match.ret

_css_attr_match.op_dollar:
    cbz x24, _css_attr_match.no
    cmp x22, x24
    b.lo _css_attr_match.no
    mov x8, x22
    sub x8, x8, x24
    add x0, x21, x8
    mov x1, x24
    mov x2, x23
    mov x3, x24
    mov w4, w19
    call _css_str_eq_opt
    b _css_attr_match.ret

_css_attr_match.op_star:
    cbz x24, _css_attr_match.no
    cmp x22, x24
    b.lo _css_attr_match.no
    cbz w19, _css_attr_match.os_cs
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov x3, x24
    call str_find_substr_ci
    cmp x8, #0
    cset w12, pl
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b _css_attr_match.ret
_css_attr_match.os_cs:
    mov w4, #0
    mov x5, x22
    sub x5, x5, x24
_css_attr_match.os_loop:
    cmp x4, x5
    b.hi _css_attr_match.no
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x24
    mov x2, x23
    mov x3, x24
    call str_eq
    ldp x5, x4, [x28], #16
    cbnz w8, _css_attr_match.yes
    add x4, x4, #1
    b _css_attr_match.os_loop

_css_attr_match.yes:
    mov w8, #1
    b _css_attr_match.ret
_css_attr_match.no:
    mov w8, #0
_css_attr_match.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_has_dfs(rdi=doc, esi=cur_node, rdx=sel_ptr, rcx=sel_len, r8d=direct_only) -> eax=1/0
// Searches descendants (or direct children) for a match, capped by g_css_has_budget!
// ============================================================================
_css_has_dfs:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x21, x2
    mov x22, x3
    mov w23, w4

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w1
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w24, [x16, #12]
_css_has_dfs.loop:
    cmp w24, #0
    b.mi _css_has_dfs.no
    adrp x16, g_css_has_budget
    ldr w14, [x16, :lo12:g_css_has_budget]
    cmp w14, #0
    b.le _css_has_dfs.no
    adrp x16, g_css_has_budget
    ldr w14, [x16, :lo12:g_css_has_budget]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_css_has_budget]

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne _css_has_dfs.next

    mov x0, x19
    mov w1, w24
    mov x2, x21
    mov x3, x22
    call css_selector_matches
    cbnz w8, _css_has_dfs.yes

    cbnz w23, _css_has_dfs.next    // direct_only -> don't recurse deeper!
    mov x0, x19
    mov w1, w24
    mov x2, x21
    mov x3, x22
    mov w4, #0
    call _css_has_dfs
    cbnz w8, _css_has_dfs.yes

_css_has_dfs.next:
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w24, [x16, #20]
    b _css_has_dfs.loop

_css_has_dfs.yes:
    mov w8, #1
    b _css_has_dfs.ret
_css_has_dfs.no:
    mov w8, #0
_css_has_dfs.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_match_compound(rdi=doc, rsi=node_idx, rdx=sel_ptr, rcx=sel_len) -> eax=1/0
// Full CSS4 compound selector matcher:
//  - tag / *
//  - #id / .class with full CSS backslash & hex unescaping (\:, \/, \[, \], \32 xl)!
//  - [attr], [attr=v], [attr~=v], [attr|=v], [attr^=v], [attr$=v], [attr*=v] (+ i/s flag)
//  - :is(...), :where(...), :not(...), :has(...)
//  - :root, :empty, :first-child, :last-child, :only-child, :nth-child, :nth-last-child,
//    :first-of-type, :last-of-type, :only-of-type, :nth-of-type
//  - :link, :any-link, :checked, :disabled, :enabled, :open
//  - Dynamic pseudos (:hover, :focus, :active, :focus-within, :visited, etc.) -> FALSE!
// ============================================================================
css_match_compound:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #344    // [rsp+0]=vp, [rsp+8]=vl, [rsp+16]=node_idx, [rsp+24]=op,
// [rsp+32]=aname_ptr, [rsp+40]=aname_len, [rsp+48]=ci_flag,
// [rsp+56..311]=unesc_buf[256]
    mov x19, x0    // doc
    str x1, [x28, #16]    // node_idx
    mov x0, x2
    mov x1, x3
    call trim_ws
    mov x21, x8    // sel_ptr
    mov x22, x2    // sel_len
    cbz x22, css_match_compound.no

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    ldr x3, [x28, #16]
    lsl x3, x3, #7
    add x23, x8, x3    // node_ptr
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne css_match_compound.no

    mov w24, #0    // pos = 0
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq css_match_compound.parts
    and w14, w8, #0xff
    cmp w14, #35
    b.eq css_match_compound.parts
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_match_compound.parts
    and w14, w8, #0xff
    cmp w14, #58
    b.eq css_match_compound.parts
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_match_compound.no
    and w14, w8, #0xff
    cmp w14, #92
    b.eq css_match_compound.no    // Acid2: \.parser rejected!

// Scan tag name
css_match_compound.tag_scan:
    cmp x24, x22
    b.hs css_match_compound.tag_check
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq css_match_compound.tag_check
    and w14, w8, #0xff
    cmp w14, #35
    b.eq css_match_compound.tag_check
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_match_compound.tag_check
    and w14, w8, #0xff
    cmp w14, #58
    b.eq css_match_compound.tag_check
    and w14, w8, #0xff
    cmp w14, #59
    b.eq css_match_compound.no
    and w14, w8, #0xff
    cmp w14, #92
    b.eq css_match_compound.no
    add x24, x24, #1
    b css_match_compound.tag_scan
css_match_compound.tag_check:
    cmp x24, #1
    b.ne css_match_compound.tag_cmp
    ldrb w14, [x21]
    cmp w14, #42
    b.eq css_match_compound.parts
css_match_compound.tag_cmp:
    mov x0, x21
    mov x1, x24
    call dom_tag_from_name
    ldr w15, [x23, #4]    // cmp eax, [r14 + NODE_TAG_ID]
    cmp w8, w15
    b.ne css_match_compound.no
    cmp w8, #56    // cmp eax, TAG_UNKNOWN
    b.ne css_match_compound.parts
    ldr x0, [x23, #24]    // mov rdi, [r14 + NODE_TEXT_PTR]
    ldr w1, [x23, #32]    // mov esi, [r14 + NODE_TEXT_LEN]
    mov x2, x21
    mov x3, x24
    call str_eq_ci
    cbz w8, css_match_compound.no

css_match_compound.parts:
    cmp x24, x22
    b.hs css_match_compound.yes
    ldrb w8, [x21, x24]
    add x24, x24, #1
    and w14, w8, #0xff
    cmp w14, #35
    b.eq css_match_compound.part_id_cls
    and w14, w8, #0xff
    cmp w14, #46
    b.eq css_match_compound.part_id_cls
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_match_compound.part_attr
    and w14, w8, #0xff
    cmp w14, #58
    b.eq css_match_compound.part_pseudo
    b css_match_compound.no

// --- #id and .class with CSS backslash unescaping! ---
css_match_compound.part_id_cls:
    str w8, [x28, #24]    // '#' or '.'
    mov x4, x24    // tok_start
css_match_compound.pic_scan:
    cmp x24, x22
    b.hs css_match_compound.pic_end
    ldrb w3, [x21, x24]
    and w14, w3, #0xff
    cmp w14, #92
    b.ne css_match_compound.pic_dl
    mov x0, x21
    mov x1, x22
    mov x2, x24
    call _css_skip_esc
    mov x24, x8
    b css_match_compound.pic_scan
css_match_compound.pic_dl:
    and w14, w3, #0xff
    cmp w14, #46
    b.eq css_match_compound.pic_end
    and w14, w3, #0xff
    cmp w14, #35
    b.eq css_match_compound.pic_end
    and w14, w3, #0xff
    cmp w14, #91
    b.eq css_match_compound.pic_end
    and w14, w3, #0xff
    cmp w14, #58
    b.eq css_match_compound.pic_end
    and w14, w3, #0xff
    cmp w14, #59
    b.eq css_match_compound.no
    add x24, x24, #1
    b css_match_compound.pic_scan
css_match_compound.pic_end:
    mov x5, x24
    cmp x5, x22
    b.ls css_match_compound.pic_len
    mov x5, x22
css_match_compound.pic_len:
    subs x5, x5, x4
    b.le css_match_compound.no
// Unescape into [rsp + 56 .. 311]
    add x0, x21, x4
    mov x1, x5
    add x2, x28, #56
    mov w3, #255
    call css_unescape_ident
    mov x5, x8    // unesc_len
    cbz x5, css_match_compound.no

    ldr w14, [x28, #24]
    cmp w14, #35
    b.eq css_match_compound.chk_id
// Class match
    str x5, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #24]
    adrp x2, cs_attr_class
    add x2, x2, :lo12:cs_attr_class
    mov w3, #5
    add x4, x28, #8
    add x5, x28, #16
    call dom_get_attr
    ldr x5, [x28], #8
    cbz w8, css_match_compound.no
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x28, #56
    mov x3, x5
    call css_class_list_contains
    cbz w8, css_match_compound.no
    b css_match_compound.parts

css_match_compound.chk_id:
    str x5, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #24]
    adrp x2, cs_attr_id
    add x2, x2, :lo12:cs_attr_id
    mov w3, #2
    add x4, x28, #8
    add x5, x28, #16
    call dom_get_attr
    ldr x5, [x28], #8
    cbz w8, css_match_compound.no
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x28, #56
    mov x3, x5
    call str_eq
    cbz w8, css_match_compound.no
    b css_match_compound.parts

// --- Attribute selectors: [attr], [attr=v], [attr~=v], [attr|=v], [attr^=v], [attr$=v], [attr*=v] (+ i/s) ---
css_match_compound.part_attr:
css_match_compound.pa_ws1:
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w14, [x21, x24]
    cmp w14, #32
    b.hi css_match_compound.pa_name
    add x24, x24, #1
    b css_match_compound.pa_ws1
css_match_compound.pa_name:
    mov x4, x24
css_match_compound.pa_nscan:
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_match_compound.pa_ndone
    and w14, w8, #0xff
    cmp w14, #61
    b.eq css_match_compound.pa_ndone
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_match_compound.pa_ndone
    and w14, w8, #0xff
    cmp w14, #124
    b.eq css_match_compound.pa_ndone
    and w14, w8, #0xff
    cmp w14, #94
    b.eq css_match_compound.pa_ndone
    and w14, w8, #0xff
    cmp w14, #36
    b.eq css_match_compound.pa_ndone
    and w14, w8, #0xff
    cmp w14, #42
    b.eq css_match_compound.pa_ndone
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_match_compound.pa_ndone
    add x24, x24, #1
    b css_match_compound.pa_nscan
css_match_compound.pa_ndone:
    mov x5, x24
    sub x5, x5, x4
    cbz x5, css_match_compound.no
    add x8, x21, x4
    str x8, [x28, #32]
    str x5, [x28, #40]
css_match_compound.pa_ws2:
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w14, [x21, x24]
    cmp w14, #32
    b.hi css_match_compound.pa_op
    add x24, x24, #1
    b css_match_compound.pa_ws2
css_match_compound.pa_op:
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_match_compound.pa_exists
    and w14, w8, #0xff
    cmp w14, #61
    b.eq css_match_compound.pa_op_eq
    mov w3, #2    // ~=
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_match_compound.pa_op2
    mov w3, #3    // |=
    and w14, w8, #0xff
    cmp w14, #124
    b.eq css_match_compound.pa_op2
    mov w3, #4    // ^=
    and w14, w8, #0xff
    cmp w14, #94
    b.eq css_match_compound.pa_op2
    mov w3, #5    // $=
    and w14, w8, #0xff
    cmp w14, #36
    b.eq css_match_compound.pa_op2
    mov w3, #6    // *=
    and w14, w8, #0xff
    cmp w14, #42
    b.ne css_match_compound.no
css_match_compound.pa_op2:
    add x24, x24, #1
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w14, [x21, x24]
    cmp w14, #61
    b.ne css_match_compound.no
    str w3, [x28, #24]
    add x24, x24, #1
    b css_match_compound.pa_val_ws
css_match_compound.pa_op_eq:
    mov w14, #1
    str w14, [x28, #24]
    add x24, x24, #1
    b css_match_compound.pa_val_ws
css_match_compound.pa_exists:
    add x24, x24, #1
    mov x0, x19
    ldr x1, [x28, #16]
    ldr x2, [x28, #32]
    ldr x3, [x28, #40]
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, css_match_compound.no
    b css_match_compound.parts

css_match_compound.pa_val_ws:
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w14, [x21, x24]
    cmp w14, #32
    b.hi css_match_compound.pa_val
    add x24, x24, #1
    b css_match_compound.pa_val_ws
css_match_compound.pa_val:
    str wzr, [x28, #48]    // ci_flag = 0
    mov w5, #0
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_match_compound.pa_quoted
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_match_compound.pa_quoted
// Unquoted IDENT value (allows \x escape!)
css_match_compound.pa_unq:
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_match_compound.pa_val_end
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_match_compound.pa_tail
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_match_compound.no
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_match_compound.no
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_match_compound.pa_uemit
    add x24, x24, #1
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w8, [x21, x24]
css_match_compound.pa_uemit:
    cmp x5, #254
    b.hs css_match_compound.pa_uinc
    add x16, x28, x5
    strb w8, [x16, #56]
    add x5, x5, #1
css_match_compound.pa_uinc:
    add x24, x24, #1
    b css_match_compound.pa_unq
css_match_compound.pa_quoted:
    bfi x2, x8, #0, #8
    add x24, x24, #1
css_match_compound.pa_qloop:
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    and w15, w2, #0xff
    cmp w14, w15
    b.eq css_match_compound.pa_qclose
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_match_compound.pa_qemit
    add x24, x24, #1
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w8, [x21, x24]
css_match_compound.pa_qemit:
    cmp x5, #254
    b.hs css_match_compound.pa_qinc
    add x16, x28, x5
    strb w8, [x16, #56]
    add x5, x5, #1
css_match_compound.pa_qinc:
    add x24, x24, #1
    b css_match_compound.pa_qloop
css_match_compound.pa_qclose:
    add x24, x24, #1
css_match_compound.pa_tail:
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_match_compound.pa_val_end
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_match_compound.pa_tinc
    and w14, w8, #0xff
    cmp w14, #105
    b.eq css_match_compound.pa_set_ci
    and w14, w8, #0xff
    cmp w14, #73
    b.eq css_match_compound.pa_set_ci
    and w14, w8, #0xff
    cmp w14, #115
    b.eq css_match_compound.pa_set_cs
    and w14, w8, #0xff
    cmp w14, #83
    b.eq css_match_compound.pa_set_cs
    b css_match_compound.no    // Acid2: [class=second two] / [class="one" "two"] rejected!
css_match_compound.pa_set_ci:
    mov w14, #1
    str w14, [x28, #48]
css_match_compound.pa_set_cs:
    add x24, x24, #1
css_match_compound.pa_fws:
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_match_compound.pa_val_end
    and w14, w8, #0xff
    cmp w14, #32
    b.hi css_match_compound.no
    add x24, x24, #1
    b css_match_compound.pa_fws
css_match_compound.pa_tinc:
    add x24, x24, #1
    b css_match_compound.pa_tail

css_match_compound.pa_val_end:
    add x24, x24, #1
    str x5, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #24]
    ldr x2, [x28, #40]
    ldr x3, [x28, #48]
    add x4, x28, #8
    add x5, x28, #16
    call dom_get_attr
    ldr x5, [x28], #8
    cbz w8, css_match_compound.no
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x28, #56
    mov x3, x5
    ldr w4, [x28, #24]
    ldr w5, [x28, #48]
    call _css_attr_match
    cbz w8, css_match_compound.no
    b css_match_compound.parts

// --- Modern Pseudo-Classes & Pseudo-Elements ---
css_match_compound.part_pseudo:
    cmp x24, x22
    b.hs css_match_compound.no
// Double-colon pseudo-element (e.g. ::placeholder, ::selection, ::-webkit-*) -> FALSE in static pass!
    ldrb w14, [x21, x24]
    cmp w14, #58
    b.eq css_match_compound.no
    mov x4, x24    // pname_start
css_match_compound.ps_scan:
    cmp x24, x22
    b.hs css_match_compound.ps_nonfn
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #40
    b.eq css_match_compound.ps_fn
    and w14, w8, #0xff
    cmp w14, #46
    b.eq css_match_compound.ps_nonfn
    and w14, w8, #0xff
    cmp w14, #35
    b.eq css_match_compound.ps_nonfn
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_match_compound.ps_nonfn
    and w14, w8, #0xff
    cmp w14, #58
    b.eq css_match_compound.ps_nonfn
    add x24, x24, #1
    b css_match_compound.ps_scan

css_match_compound.ps_nonfn:
    mov x5, x24
    sub x5, x5, x4    // pname_len
// :root
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_root
    add x2, x2, :lo12:cv_ps_root
    mov w3, #4
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_host
    ldr w8, [x23, #8]    // mov eax, [r14 + NODE_PARENT]
    cmp w8, #0
    b.mi css_match_compound.parts
    ldr x3, [x19, #24]    // mov rcx, [rbx + DOC_NODES_PTR]
    lsl x8, x8, #7
    ldr w14, [x3, x8]    // cmp dword [rcx + rax + NODE_TYPE], NODE_DOCUMENT
    cmp w14, #3
    b.eq css_match_compound.parts
    b css_match_compound.no

css_match_compound.ps_chk_host:
// :host matches only the active Shadow DOM host node during shadow style cascade!
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_host
    add x2, x2, :lo12:cv_ps_host
    mov w3, #4
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_empty
    adrp x16, g_css_shadow_host
    ldr w8, [x16, :lo12:g_css_shadow_host]
    cmp w8, #0
    b.mi css_match_compound.no
    ldr w15, [x28, #16]
    cmp w8, w15
    b.eq css_match_compound.parts
    b css_match_compound.no

css_match_compound.ps_chk_empty:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_empty
    add x2, x2, :lo12:cv_ps_empty
    mov w3, #5
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_fc
    ldr w3, [x23, #12]    // mov ecx, [r14 + NODE_FIRST_CHILD]
    ldr x9, [x19, #24]    // mov r10, [rbx + DOC_NODES_PTR]
css_match_compound.emp_l:
    cmp w3, #0
    b.mi css_match_compound.parts    // empty!
    sxtw x8, w3
    lsl x8, x8, #7
    ldr w14, [x9, x8]    // cmp dword [r10 + rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.eq css_match_compound.no
    add x16, x9, x8    // cmp dword [r10 + rax + NODE_TEXT_LEN], 0
    ldr w14, [x16, #32]
    cmp w14, #0
    b.gt css_match_compound.no
    add x16, x9, x8    // mov ecx, [r10 + rax + NODE_NEXT_SIBLING]
    ldr w3, [x16, #20]
    b css_match_compound.emp_l

css_match_compound.ps_chk_fc:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_fchild
    add x2, x2, :lo12:cv_ps_fchild
    mov w3, #11
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_lc
    mov x0, x19
    ldr w1, [x28, #16]
    call css_prev_elem_sibling
    cmp w8, #0
    b.mi css_match_compound.parts
    b css_match_compound.no

css_match_compound.ps_chk_lc:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_lchild
    add x2, x2, :lo12:cv_ps_lchild
    mov w3, #10
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_oc
    mov x0, x19
    ldr w1, [x28, #16]
    call css_next_elem_sibling
    cmp w8, #0
    b.mi css_match_compound.parts
    b css_match_compound.no

css_match_compound.ps_chk_oc:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_ochild
    add x2, x2, :lo12:cv_ps_ochild
    mov w3, #10
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_fot
    mov x0, x19
    ldr w1, [x28, #16]
    call css_prev_elem_sibling
    cmp w8, #0
    b.pl css_match_compound.no
    mov x0, x19
    ldr w1, [x28, #16]
    call css_next_elem_sibling
    cmp w8, #0
    b.mi css_match_compound.parts
    b css_match_compound.no

css_match_compound.ps_chk_fot:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_ftype
    add x2, x2, :lo12:cv_ps_ftype
    mov w3, #13
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_lot
// No preceding element sibling with same TAG_ID
    ldr w3, [x28, #16]
    ldr w9, [x23, #4]    // mov r10d, [r14 + NODE_TAG_ID]
css_match_compound.fot_l:
    str x9, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    call css_prev_elem_sibling
    ldr x9, [x28], #8
    cmp w8, #0
    b.mi css_match_compound.parts
    mov w3, w8
    ldr x2, [x19, #24]    // mov rdx, [rbx + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x2, x8    // cmp [rdx + rax + NODE_TAG_ID], r10d
    ldr w14, [x16, #4]
    cmp w14, w9
    b.eq css_match_compound.no
    b css_match_compound.fot_l

css_match_compound.ps_chk_lot:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_ltype
    add x2, x2, :lo12:cv_ps_ltype
    mov w3, #12
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_oot
    ldr w3, [x28, #16]
    ldr w9, [x23, #4]    // mov r10d, [r14 + NODE_TAG_ID]
css_match_compound.lot_l:
    str x9, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    call css_next_elem_sibling
    ldr x9, [x28], #8
    cmp w8, #0
    b.mi css_match_compound.parts
    mov w3, w8
    ldr x2, [x19, #24]    // mov rdx, [rbx + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x2, x8    // cmp [rdx + rax + NODE_TAG_ID], r10d
    ldr w14, [x16, #4]
    cmp w14, w9
    b.eq css_match_compound.no
    b css_match_compound.lot_l

css_match_compound.ps_chk_oot:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_otype
    add x2, x2, :lo12:cv_ps_otype
    mov w3, #12
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_link
    ldr w3, [x28, #16]
    ldr w9, [x23, #4]    // mov r10d, [r14 + NODE_TAG_ID]
css_match_compound.oot_p:
    str x9, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    call css_prev_elem_sibling
    ldr x9, [x28], #8
    cmp w8, #0
    b.mi css_match_compound.oot_n0
    mov w3, w8
    ldr x2, [x19, #24]    // mov rdx, [rbx + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x2, x8    // cmp [rdx + rax + NODE_TAG_ID], r10d
    ldr w14, [x16, #4]
    cmp w14, w9
    b.eq css_match_compound.no
    b css_match_compound.oot_p
css_match_compound.oot_n0:
    ldr w3, [x28, #16]
css_match_compound.oot_n:
    str x9, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    call css_next_elem_sibling
    ldr x9, [x28], #8
    cmp w8, #0
    b.mi css_match_compound.parts
    mov w3, w8
    ldr x2, [x19, #24]    // mov rdx, [rbx + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x2, x8    // cmp [rdx + rax + NODE_TAG_ID], r10d
    ldr w14, [x16, #4]
    cmp w14, w9
    b.eq css_match_compound.no
    b css_match_compound.oot_n

css_match_compound.ps_chk_link:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_link
    add x2, x2, :lo12:cv_ps_link
    mov w3, #4
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbnz w8, css_match_compound.do_link
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_any_link
    add x2, x2, :lo12:cv_ps_any_link
    mov w3, #8
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_checked
css_match_compound.do_link:
    ldr w14, [x23, #4]    // cmp dword [r14 + NODE_TAG_ID], TAG_A
    cmp w14, #21
    b.ne css_match_compound.no
    mov x0, x19
    ldr x1, [x28, #16]
    adrp x2, cs_attr_href
    add x2, x2, :lo12:cs_attr_href
    mov w3, #4
    mov w4, #0
    mov w5, #0
    call dom_get_attr
    cbz w8, css_match_compound.no
    b css_match_compound.parts

css_match_compound.ps_chk_checked:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_checked
    add x2, x2, :lo12:cv_ps_checked
    mov w3, #7
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_disabled
    mov x0, x19
    ldr x1, [x28, #16]
    adrp x2, cs_attr_checked
    add x2, x2, :lo12:cs_attr_checked
    mov w3, #7
    mov w4, #0
    mov w5, #0
    call dom_get_attr
    cbz w8, css_match_compound.no
    b css_match_compound.parts

css_match_compound.ps_chk_disabled:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_disabled
    add x2, x2, :lo12:cv_ps_disabled
    mov w3, #8
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_enabled
    mov x0, x19
    ldr x1, [x28, #16]
    adrp x2, cs_attr_disabled
    add x2, x2, :lo12:cs_attr_disabled
    mov w3, #8
    mov w4, #0
    mov w5, #0
    call dom_get_attr
    cbz w8, css_match_compound.no
    b css_match_compound.parts

css_match_compound.ps_chk_enabled:
    stp x5, x4, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_enabled
    add x2, x2, :lo12:cv_ps_enabled
    mov w3, #7
    call str_eq_ci
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_chk_open
    ldr w8, [x23, #4]    // mov eax, [r14 + NODE_TAG_ID]
    cmp w8, #39    // cmp eax, TAG_INPUT
    b.eq css_match_compound.en_chk
    cmp w8, #40    // cmp eax, TAG_BUTTON
    b.eq css_match_compound.en_chk
    cmp w8, #52    // cmp eax, TAG_SELECT
    b.eq css_match_compound.en_chk
    cmp w8, #53    // cmp eax, TAG_TEXTAREA
    b.ne css_match_compound.no
css_match_compound.en_chk:
    mov x0, x19
    ldr x1, [x28, #16]
    adrp x2, cs_attr_disabled
    add x2, x2, :lo12:cs_attr_disabled
    mov w3, #8
    mov w4, #0
    mov w5, #0
    call dom_get_attr
    cbnz w8, css_match_compound.no
    b css_match_compound.parts

css_match_compound.ps_chk_open:
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_open
    add x2, x2, :lo12:cv_ps_open
    mov w3, #4
    call str_eq_ci
    cbz w8, css_match_compound.no    // :hover, :focus, :active, :focus-within, :visited, etc. -> FALSE!
    mov x0, x19
    ldr x1, [x28, #16]
    adrp x2, cs_attr_open
    add x2, x2, :lo12:cs_attr_open
    mov w3, #4
    mov w4, #0
    mov w5, #0
    call dom_get_attr
    cbz w8, css_match_compound.no
    b css_match_compound.parts

// --- Functional pseudo-classes: :is(), :where(), :not(), :has(), :nth-child(), :nth-last-child(), :nth-of-type() ---
css_match_compound.ps_fn:
    mov x5, x24
    sub x5, x5, x4    // fname_len
    add x24, x24, #1    // past '('
    mov x9, x24    // arg_start
    mov w3, #1
    mov w2, #0
css_match_compound.pfn_bal:
    cmp x24, x22
    b.hs css_match_compound.no
    ldrb w8, [x21, x24]
    cbnz w2, css_match_compound.pfn_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_match_compound.pfn_ne
    add x24, x24, #2
    b css_match_compound.pfn_bal
css_match_compound.pfn_ne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_match_compound.pfn_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_match_compound.pfn_sq
    and w14, w8, #0xff
    cmp w14, #40
    b.ne css_match_compound.pfn_rp
    add w3, w3, #1
    b css_match_compound.pfn_inc
css_match_compound.pfn_rp:
    and w14, w8, #0xff
    cmp w14, #41
    b.ne css_match_compound.pfn_inc
    subs w3, w3, #1
    b.eq css_match_compound.pfn_got
    b css_match_compound.pfn_inc
css_match_compound.pfn_sq:
    mov w2, w8
    b css_match_compound.pfn_inc
css_match_compound.pfn_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_match_compound.pfn_qe
    add x24, x24, #2
    b css_match_compound.pfn_bal
css_match_compound.pfn_qe:
    cmp w8, w2
    b.ne css_match_compound.pfn_inc
    mov w2, #0
css_match_compound.pfn_inc:
    add x24, x24, #1
    b css_match_compound.pfn_bal

css_match_compound.pfn_got:
    mov x10, x24
    sub x10, x10, x9    // arg_len
    add x24, x24, #1    // past ')'

// :is(...) or :where(...)
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_is
    add x2, x2, :lo12:cv_ps_is
    mov w3, #2
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_match_compound.do_is_where
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_where
    add x2, x2, :lo12:cv_ps_where
    mov w3, #5
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_match_compound.do_is_where

// :host(compound-selector)
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_host
    add x2, x2, :lo12:cv_ps_host
    mov w3, #4
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbz w8, css_match_compound.ps_fn_chk_not
    adrp x16, g_css_shadow_host
    ldr w8, [x16, :lo12:g_css_shadow_host]
    cmp w8, #0
    b.mi css_match_compound.no
    ldr w15, [x28, #16]
    cmp w8, w15
    b.ne css_match_compound.no
    b css_match_compound.do_is_where

css_match_compound.ps_fn_chk_not:
// :not(...)
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_not
    add x2, x2, :lo12:cv_ps_not
    mov w3, #3
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_match_compound.do_not

// :has(...)
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_has
    add x2, x2, :lo12:cv_ps_has
    mov w3, #3
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_match_compound.do_has

// :nth-child(...)
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_nth_child
    add x2, x2, :lo12:cv_ps_nth_child
    mov w3, #9
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_match_compound.do_nth_child

// :nth-last-child(...)
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_nth_lchild
    add x2, x2, :lo12:cv_ps_nth_lchild
    mov w3, #14
    call str_eq_ci
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbnz w8, css_match_compound.do_nth_lchild

// :nth-of-type(...)
    stp x10, x9, [x28, #-16]!
    add x0, x21, x4
    mov x1, x5
    adrp x2, cv_ps_nth_type
    add x2, x2, :lo12:cv_ps_nth_type
    mov w3, #11
    call str_eq_ci
    ldp x10, x9, [x28], #16
    cbnz w8, css_match_compound.do_nth_type
    b css_match_compound.no

css_match_compound.do_is_where:
// Match if ANY comma-separated selector in [r12+r10..+r11) matches node_idx
    mov x0, x19
    ldr x1, [x28, #16]
    add x2, x21, x9
    mov x3, x10
    call _css_match_sel_list
    cbz w8, css_match_compound.no
    b css_match_compound.parts

css_match_compound.do_not:
// Match if NONE of comma-separated selectors in [r12+r10..+r11) match node_idx
    mov x0, x19
    ldr x1, [x28, #16]
    add x2, x21, x9
    mov x3, x10
    call _css_match_sel_list
    cbnz w8, css_match_compound.no
    b css_match_compound.parts

css_match_compound.do_has:
// Evaluate relative selector list inside :has(...)
    mov w14, #256
    adrp x16, g_css_has_budget
    str w14, [x16, :lo12:g_css_has_budget]
    add x0, x21, x9
    mov x1, x10
    call trim_ws
    mov x9, x8
    mov x10, x2
    cbz x10, css_match_compound.no
    ldrb w8, [x9]
    and w14, w8, #0xff
    cmp w14, #62
    b.eq css_match_compound.has_child
    and w14, w8, #0xff
    cmp w14, #43
    b.eq css_match_compound.has_adj
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_match_compound.has_gen
// Descendant :has(sel)
    mov x0, x19
    ldr w1, [x28, #16]
    mov x2, x9
    mov x3, x10
    mov w4, #0
    call _css_has_dfs
    cbz w8, css_match_compound.no
    b css_match_compound.parts
css_match_compound.has_child:
    mov x0, x19
    ldr w1, [x28, #16]
    add x2, x9, #1
    sub x3, x10, #1
    mov w4, #1
    call _css_has_dfs
    cbz w8, css_match_compound.no
    b css_match_compound.parts
css_match_compound.has_adj:
    ldr w1, [x28, #16]
    stp x10, x9, [x28, #-16]!
    mov x0, x19
    call css_next_elem_sibling
    ldp x10, x9, [x28], #16
    cmp w8, #0
    b.mi css_match_compound.no
    mov x0, x19
    mov w1, w8
    add x2, x9, #1
    sub x3, x10, #1
    call css_selector_matches
    cbz w8, css_match_compound.no
    b css_match_compound.parts
css_match_compound.has_gen:
    ldr w3, [x28, #16]
css_match_compound.hg_l:
    stp x10, x9, [x28, #-16]!
    mov x0, x19
    mov w1, w3
    call css_next_elem_sibling
    ldp x10, x9, [x28], #16
    cmp w8, #0
    b.mi css_match_compound.no
    mov w3, w8
    stp x9, x3, [x28, #-16]!
    str x10, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    add x2, x9, #1
    sub x3, x10, #1
    call css_selector_matches
    ldp x10, x9, [x28], #16
    ldr x3, [x28], #8
    cbnz w8, css_match_compound.parts
    b css_match_compound.hg_l

css_match_compound.do_nth_child:
// Compute 1-based element child index
    mov w0, #1
    ldr w3, [x28, #16]
css_match_compound.nc_l:
    stp x9, x0, [x28, #-16]!
    str x10, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    call css_prev_elem_sibling
    ldp x10, x9, [x28], #16
    ldr x0, [x28], #8
    cmp w8, #0
    b.mi css_match_compound.nc_eval
    add w0, w0, #1
    mov w3, w8
    b css_match_compound.nc_l
css_match_compound.nc_eval:
    add x1, x21, x9
    mov x2, x10
    call css_match_nth
    cbz w8, css_match_compound.no
    b css_match_compound.parts

css_match_compound.do_nth_lchild:
    mov w0, #1
    ldr w3, [x28, #16]
css_match_compound.nlc_l:
    stp x9, x0, [x28, #-16]!
    str x10, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    call css_next_elem_sibling
    ldp x10, x9, [x28], #16
    ldr x0, [x28], #8
    cmp w8, #0
    b.mi css_match_compound.nc_eval
    add w0, w0, #1
    mov w3, w8
    b css_match_compound.nlc_l

css_match_compound.do_nth_type:
    mov w0, #1
    ldr w3, [x28, #16]
    ldr w4, [x23, #4]    // mov r8d, [r14 + NODE_TAG_ID]
css_match_compound.nt_l:
    stp x4, x0, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    mov x0, x19
    mov w1, w3
    call css_prev_elem_sibling
    ldp x10, x9, [x28], #16
    ldp x4, x0, [x28], #16
    cmp w8, #0
    b.mi css_match_compound.nc_eval
    mov w3, w8
    ldr x2, [x19, #24]    // mov rdx, [rbx + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x2, x8    // cmp [rdx + rax + NODE_TAG_ID], r8d
    ldr w14, [x16, #4]
    cmp w14, w4
    b.ne css_match_compound.nt_l
    add w0, w0, #1
    b css_match_compound.nt_l

css_match_compound.yes:
    mov w8, #1
    b css_match_compound.ret
css_match_compound.no:
    mov w8, #0
css_match_compound.ret:
    add x28, x28, #344
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: _css_match_sel_list(rdi=doc, rsi=node_idx, rdx=list_ptr, rcx=list_len) -> eax=1/0
// Splits comma-separated selector list (respecting (), [], quotes, escapes) and returns 1
// if ANY selector matches node_idx!
// ============================================================================
_css_match_sel_list:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x23, x1    // node_idx
    mov x21, x2    // list_ptr
    mov x22, x3    // list_len
    mov w24, #0    // pos
_css_match_sel_list.loop:
    cmp x24, x22
    b.hs _css_match_sel_list.no
    mov x4, x24
    mov w3, #0    // ()/[] depth
    mov w2, #0    // quote
_css_match_sel_list.scan:
    cmp x24, x22
    b.hs _css_match_sel_list.seg
    ldrb w8, [x21, x24]
    cbnz w2, _css_match_sel_list.sq
    and w14, w8, #0xff
    cmp w14, #92
    b.ne _css_match_sel_list.sne
    add x24, x24, #2
    b _css_match_sel_list.scan
_css_match_sel_list.sne:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq _css_match_sel_list.ssq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq _css_match_sel_list.ssq
    and w14, w8, #0xff
    cmp w14, #40
    b.eq _css_match_sel_list.sid
    and w14, w8, #0xff
    cmp w14, #91
    b.eq _css_match_sel_list.sid
    and w14, w8, #0xff
    cmp w14, #41
    b.eq _css_match_sel_list.sdd
    and w14, w8, #0xff
    cmp w14, #93
    b.eq _css_match_sel_list.sdd
    cbnz w3, _css_match_sel_list.sinc
    and w14, w8, #0xff
    cmp w14, #44
    b.eq _css_match_sel_list.seg
    b _css_match_sel_list.sinc
_css_match_sel_list.sid:
    add w3, w3, #1
    b _css_match_sel_list.sinc
_css_match_sel_list.sdd:
    cbz w3, _css_match_sel_list.sinc
    sub w3, w3, #1
    b _css_match_sel_list.sinc
_css_match_sel_list.ssq:
    mov w2, w8
    b _css_match_sel_list.sinc
_css_match_sel_list.sq:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne _css_match_sel_list.sqe
    add x24, x24, #2
    b _css_match_sel_list.scan
_css_match_sel_list.sqe:
    cmp w8, w2
    b.ne _css_match_sel_list.sinc
    mov w2, #0
_css_match_sel_list.sinc:
    add x24, x24, #1
    b _css_match_sel_list.scan
_css_match_sel_list.seg:
    mov x5, x24
    cmp x5, x22
    b.ls _css_match_sel_list.slen
    mov x5, x22
_css_match_sel_list.slen:
    add x2, x21, x4
    mov x3, x5
    sub x3, x3, x4
    cmp x24, x22
    b.hs _css_match_sel_list.match
    add x24, x24, #1
_css_match_sel_list.match:
    mov x0, x19
    mov x1, x23
    call css_selector_matches
    cbnz w8, _css_match_sel_list.yes
    b _css_match_sel_list.loop
_css_match_sel_list.yes:
    mov w8, #1
    b _css_match_sel_list.ret
_css_match_sel_list.no:
    mov w8, #0
_css_match_sel_list.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_selector_matches(rdi=doc, rsi=node_idx, rdx=sel_ptr, rcx=sel_len) -> eax=1/0
// Recursive right-to-left CSS4 combinator matcher (' ', '>', '+', '~')
// respecting (), [], quotes, and '\' escapes, with depth cap 16!
// ============================================================================
css_selector_matches:
    adrp x16, g_css_sel_depth
    ldr w14, [x16, :lo12:g_css_sel_depth]
    cmp w14, #16
    b.hs css_selector_matches.no_d
    adrp x16, g_css_sel_depth
    ldr w14, [x16, :lo12:g_css_sel_depth]
    add w14, w14, #1
    str w14, [x16, :lo12:g_css_sel_depth]
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=node_idx, [rsp+8]=comb_kind, [rsp+16]=left_len
    mov x19, x0
    str x1, [x28]
    mov x0, x2
    mov x1, x3
    call trim_ws
    mov x21, x8
    mov x22, x2
    cbz x22, css_selector_matches.no

// Find rightmost combinator (' ', '>', '+', '~') OUTSIDE (), [], quotes, escapes!
    mov x23, #-1
    mov w3, #0
    mov w4, #0    // paren/bracket depth
    mov w5, #0    // quote
css_selector_matches.fsep_loop:
    cmp x3, x22
    b.hs css_selector_matches.fsep_done
    ldrb w8, [x21, x3]
    cbnz w5, css_selector_matches.fsep_q
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_selector_matches.fsep_noesc
    mov x0, x21
    mov x1, x22
    mov x2, x3
    call _css_skip_esc
    mov x3, x8
    b css_selector_matches.fsep_loop
css_selector_matches.fsep_noesc:
    and w14, w8, #0xff
    cmp w14, #34
    b.eq css_selector_matches.fsep_sq
    and w14, w8, #0xff
    cmp w14, #39
    b.eq css_selector_matches.fsep_sq
    and w14, w8, #0xff
    cmp w14, #91
    b.eq css_selector_matches.fsep_id
    and w14, w8, #0xff
    cmp w14, #40
    b.eq css_selector_matches.fsep_id
    and w14, w8, #0xff
    cmp w14, #93
    b.eq css_selector_matches.fsep_dd
    and w14, w8, #0xff
    cmp w14, #41
    b.eq css_selector_matches.fsep_dd
    cbnz w4, css_selector_matches.fsep_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_selector_matches.fsep_mark
    and w14, w8, #0xff
    cmp w14, #62
    b.eq css_selector_matches.fsep_mark
    and w14, w8, #0xff
    cmp w14, #43
    b.eq css_selector_matches.fsep_mark
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_selector_matches.fsep_mark
    b css_selector_matches.fsep_inc
css_selector_matches.fsep_id:
    add w4, w4, #1
    b css_selector_matches.fsep_inc
css_selector_matches.fsep_dd:
    cbz w4, css_selector_matches.fsep_inc
    sub w4, w4, #1
    b css_selector_matches.fsep_inc
css_selector_matches.fsep_mark:
    mov x23, x3
    b css_selector_matches.fsep_inc
css_selector_matches.fsep_sq:
    mov w5, w8
    b css_selector_matches.fsep_inc
css_selector_matches.fsep_q:
    and w14, w8, #0xff
    cmp w14, #92
    b.ne css_selector_matches.fsep_qend
    add x3, x3, #2
    b css_selector_matches.fsep_loop
css_selector_matches.fsep_qend:
    cmp w8, w5
    b.ne css_selector_matches.fsep_inc
    mov w5, #0
css_selector_matches.fsep_inc:
    add x3, x3, #1
    b css_selector_matches.fsep_loop

css_selector_matches.fsep_done:
    cmp x23, #0
    b.mi css_selector_matches.simple_only

    add x2, x21, x23
    add x2, x2, #1
    mov x3, x22
    sub x3, x3, x23
    sub x3, x3, #1
    mov x0, x19
    ldr x1, [x28]
    call css_match_compound
    cbz w8, css_selector_matches.no

    str xzr, [x28, #8]
    mov x24, x23
    add x24, x24, #1
css_selector_matches.trim_comb:
    cbz x24, css_selector_matches.no
    add x16, x21, x24
    ldrb w8, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #62
    b.eq css_selector_matches.set_child
    and w14, w8, #0xff
    cmp w14, #43
    b.eq css_selector_matches.set_adj
    and w14, w8, #0xff
    cmp w14, #126
    b.eq css_selector_matches.set_gen
    and w14, w8, #0xff
    cmp w14, #32
    b.ls css_selector_matches.tc_dec
    b css_selector_matches.comb_ready
css_selector_matches.set_child:
    mov x14, #1
    str x14, [x28, #8]
    sub x24, x24, #1
    b css_selector_matches.trim_comb
css_selector_matches.set_adj:
    mov x14, #2
    str x14, [x28, #8]
    sub x24, x24, #1
    b css_selector_matches.trim_comb
css_selector_matches.set_gen:
    mov x14, #3
    str x14, [x28, #8]
    sub x24, x24, #1
    b css_selector_matches.trim_comb
css_selector_matches.tc_dec:
    sub x24, x24, #1
    b css_selector_matches.trim_comb

css_selector_matches.comb_ready:
    str x24, [x28, #16]
    ldr x8, [x28, #8]
    cmp x8, #2
    b.eq css_selector_matches.match_adj
    cmp x8, #3
    b.eq css_selector_matches.match_gen

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    ldr x3, [x28]
    lsl x3, x3, #7
    add x16, x8, x3    // mov r14d, [rax + rcx + NODE_PARENT]
    ldr w23, [x16, #8]
css_selector_matches.anc_loop:
    cmp w23, #0
    b.mi css_selector_matches.no
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne css_selector_matches.no    // Acid2: "* html" stops at NODE_DOCUMENT!
    mov x0, x19
    mov w1, w23
    mov x2, x21
    ldr x3, [x28, #16]
    call css_selector_matches
    cbnz w8, css_selector_matches.yes
    ldr x14, [x28, #8]
    cmp x14, #1
    b.eq css_selector_matches.no
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x16, x8, x3    // mov r14d, [rax + rcx + NODE_PARENT]
    ldr w23, [x16, #8]
    b css_selector_matches.anc_loop

css_selector_matches.match_adj:
    mov x0, x19
    ldr w1, [x28]
    call css_prev_elem_sibling
    cmp w8, #0
    b.mi css_selector_matches.no
    mov x0, x19
    mov w1, w8
    mov x2, x21
    ldr x3, [x28, #16]
    call css_selector_matches
    b css_selector_matches.ret

css_selector_matches.match_gen:
    ldr w23, [x28]
css_selector_matches.gen_loop:
    mov x0, x19
    mov w1, w23
    call css_prev_elem_sibling
    cmp w8, #0
    b.mi css_selector_matches.no
    mov w23, w8
    mov x0, x19
    mov w1, w23
    mov x2, x21
    ldr x3, [x28, #16]
    call css_selector_matches
    cbnz w8, css_selector_matches.yes
    b css_selector_matches.gen_loop

css_selector_matches.simple_only:
    mov x0, x19
    ldr x1, [x28]
    mov x2, x21
    mov x3, x22
    call css_match_compound
    b css_selector_matches.ret

css_selector_matches.yes:
    mov w8, #1
    b css_selector_matches.ret
css_selector_matches.no:
    mov w8, #0
css_selector_matches.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    adrp x16, g_css_sel_depth
    ldr w14, [x16, :lo12:g_css_sel_depth]
    sub w14, w14, #1
    str w14, [x16, :lo12:g_css_sel_depth]
    return
css_selector_matches.no_d:
    mov w8, #0
    return

// ============================================================================
// Internal: css_apply_ua_defaults(rdi=doc, rsi=node_idx, rdx=node_ptr)
// Applies HTML5 User-Agent default styles BEFORE author CSS!
//  - [hidden] attribute -> DISPLAY_NONE (author CSS can override!)
//  - <template>, <source> -> DISPLAY_NONE
//  - <dialog> without open -> DISPLAY_NONE
//  - <code> / <pre> -> SFLAG_MONO
// ============================================================================
css_apply_ua_defaults:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #24
    mov x19, x0
    mov w21, w1
    mov x22, x2

    ldr w8, [x22, #4]    // mov eax, [r13 + NODE_TAG_ID]

// Hidden metadata / HTML5 template / source elements
    cmp w8, #2    // cmp eax, TAG_HEAD
    b.eq css_apply_ua_defaults.ua_none
    cmp w8, #4    // cmp eax, TAG_STYLE
    b.eq css_apply_ua_defaults.ua_none
    cmp w8, #5    // cmp eax, TAG_SCRIPT
    b.eq css_apply_ua_defaults.ua_none
    cmp w8, #3    // cmp eax, TAG_TITLE
    b.eq css_apply_ua_defaults.ua_none
    cmp w8, #43    // cmp eax, TAG_LINK
    b.eq css_apply_ua_defaults.ua_none
    cmp w8, #51    // cmp eax, TAG_TEMPLATE
    b.eq css_apply_ua_defaults.ua_none
    cmp w8, #55    // cmp eax, TAG_SOURCE
    b.eq css_apply_ua_defaults.ua_none
    cmp w8, #60    // cmp eax, TAG_NOSCRIPT
    b.eq css_apply_ua_defaults.ua_none
    cmp w8, #58    // cmp eax, TAG_SLOT
    b.eq css_apply_ua_defaults.ua_slot

// <dialog> without open attribute -> DISPLAY_NONE
    cmp w8, #50    // cmp eax, TAG_DIALOG
    b.eq css_apply_ua_defaults.ua_dialog

// Inline elements
    cmp w8, #21    // cmp eax, TAG_A
    b.eq css_apply_ua_defaults.ua_a
    cmp w8, #37    // cmp eax, TAG_SPAN
    b.eq css_apply_ua_defaults.ua_inline
    cmp w8, #28    // cmp eax, TAG_B
    b.eq css_apply_ua_defaults.ua_b
    cmp w8, #29    // cmp eax, TAG_I
    b.eq css_apply_ua_defaults.ua_i
    cmp w8, #26    // cmp eax, TAG_CODE
    b.eq css_apply_ua_defaults.ua_code
    cmp w8, #41    // cmp eax, TAG_LABEL
    b.eq css_apply_ua_defaults.ua_inline
    cmp w8, #36    // cmp eax, TAG_IMG
    b.eq css_apply_ua_defaults.ua_inline
    cmp w8, #47    // cmp eax, TAG_OBJECT
    b.eq css_apply_ua_defaults.ua_inline
    cmp w8, #45    // cmp eax, TAG_SVG
    b.eq css_apply_ua_defaults.ua_inline
    cmp w8, #54    // cmp eax, TAG_PICTURE
    b.eq css_apply_ua_defaults.ua_inline
    cmp w8, #46    // cmp eax, TAG_VIDEO
    b.eq css_apply_ua_defaults.ua_video
    cmp w8, #39    // cmp eax, TAG_INPUT
    b.eq css_apply_ua_defaults.ua_input
    cmp w8, #40    // cmp eax, TAG_BUTTON
    b.eq css_apply_ua_defaults.ua_button
    cmp w8, #52    // cmp eax, TAG_SELECT
    b.eq css_apply_ua_defaults.ua_button
    cmp w8, #53    // cmp eax, TAG_TEXTAREA
    b.eq css_apply_ua_defaults.ua_button
    cmp w8, #31    // cmp eax, TAG_BR
    b.eq css_apply_ua_defaults.ua_inline
    cmp w8, #34    // cmp eax, TAG_TH
    b.eq css_apply_ua_defaults.ua_th
    cmp w8, #35    // cmp eax, TAG_TD
    b.eq css_apply_ua_defaults.ua_inline
    cmp w8, #56    // cmp eax, TAG_UNKNOWN
    b.eq css_apply_ua_defaults.ua_unknown_tag

// Block elements default
    mov w14, #1    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    strb w14, [x22, #56]

    cmp w8, #6    // cmp eax, TAG_BODY
    b.eq css_apply_ua_defaults.ua_body
    cmp w8, #7    // cmp eax, TAG_H1
    b.eq css_apply_ua_defaults.ua_h1
    cmp w8, #8    // cmp eax, TAG_H2
    b.eq css_apply_ua_defaults.ua_h2
    cmp w8, #9    // cmp eax, TAG_H3
    b.eq css_apply_ua_defaults.ua_h3
    cmp w8, #10    // cmp eax, TAG_H4
    b.eq css_apply_ua_defaults.ua_h46
    cmp w8, #11    // cmp eax, TAG_H5
    b.eq css_apply_ua_defaults.ua_h46
    cmp w8, #12    // cmp eax, TAG_H6
    b.eq css_apply_ua_defaults.ua_h46
    cmp w8, #13    // cmp eax, TAG_P
    b.eq css_apply_ua_defaults.ua_p
    cmp w8, #42    // cmp eax, TAG_CENTER
    b.eq css_apply_ua_defaults.ua_center
    cmp w8, #22    // cmp eax, TAG_UL
    b.eq css_apply_ua_defaults.ua_list
    cmp w8, #23    // cmp eax, TAG_OL
    b.eq css_apply_ua_defaults.ua_list
    cmp w8, #24    // cmp eax, TAG_LI
    b.eq css_apply_ua_defaults.ua_li
    cmp w8, #25    // cmp eax, TAG_PRE
    b.eq css_apply_ua_defaults.ua_pre
    cmp w8, #27    // cmp eax, TAG_BLOCKQUOTE
    b.eq css_apply_ua_defaults.ua_bq
    cmp w8, #30    // cmp eax, TAG_HR
    b.eq css_apply_ua_defaults.ua_hr
    cmp w8, #32    // cmp eax, TAG_TABLE
    b.eq css_apply_ua_defaults.ua_table
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_dialog:
    mov w14, #1    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    strb w14, [x22, #56]
    mov x0, x19
    mov w1, w21
    adrp x2, cs_attr_open
    add x2, x2, :lo12:cs_attr_open
    mov w3, #4
    mov w4, #0
    mov w5, #0
    call dom_get_attr
    cbnz w8, css_apply_ua_defaults.chk_hidden_attr
    strb wzr, [x22, #56]    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    b css_apply_ua_defaults.done

css_apply_ua_defaults.ua_table:
    strb wzr, [x22, #59]    // mov byte [r13 + NODE_STYLE_ALIGN], ALIGN_LEFT
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_none:
    strb wzr, [x22, #56]    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    b css_apply_ua_defaults.done

css_apply_ua_defaults.ua_slot:
    mov w14, #10    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_CONTENTS
    strb w14, [x22, #56]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_inline:
    mov w14, #2    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    strb w14, [x22, #56]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_unknown_tag:
// HTML5 spec: unknown/phrasing elements (<time>, <abbr>, <small>, <mark>, etc.) default to DISPLAY_INLINE,
// while standard HTML5 block/table-group tags (aside, figure, figcaption, dl, dt, dd, fieldset, address,
// hgroup, search, thead, tbody, tfoot, caption) default to DISPLAY_BLOCK!
    ldr x0, [x22, #24]    // mov rdi, [r13 + NODE_TEXT_PTR]
    ldr x1, [x22, #32]    // mov rsi, [r13 + NODE_TEXT_LEN]
    cbz x0, css_apply_ua_defaults.ua_inline
    cmp x1, #0
    b.le css_apply_ua_defaults.ua_inline
    cmp x1, #2
    b.ne css_apply_ua_defaults.uau_3
    ldrh w14, [x0]
    bfi x8, x14, #0, #16
    mov w13, #8224
    orr w14, w8, w13
    bfi x8, x14, #0, #16
    and w14, w8, #0xffff    // "dl"
    mov w13, #27748
    cmp w14, w13
    b.eq css_apply_ua_defaults.uau_blk
    and w14, w8, #0xffff    // "dt"
    mov w13, #29796
    cmp w14, w13
    b.eq css_apply_ua_defaults.uau_blk
    and w14, w8, #0xffff    // "dd"
    mov w13, #25700
    cmp w14, w13
    b.eq css_apply_ua_defaults.uau_blk
    b css_apply_ua_defaults.ua_inline
css_apply_ua_defaults.uau_3:
    cmp x1, #5
    b.ne css_apply_ua_defaults.uau_6
    ldr w8, [x0]
    orr w8, w8, #0x20202020
    ldrb w14, [x0, #4]
    bfi x3, x14, #0, #8
    orr w14, w3, #0x20
    bfi x3, x14, #0, #8
    movz w13, #0x7361    // "asid" + 'e'
    movk w13, #0x6469, lsl #16
    cmp w8, w13
    b.ne css_apply_ua_defaults.uau_th
    and w14, w3, #0xff
    cmp w14, #101
    b.eq css_apply_ua_defaults.uau_blk
css_apply_ua_defaults.uau_th:
    movz w13, #0x6874    // "thea" + 'd'
    movk w13, #0x6165, lsl #16
    cmp w8, w13
    b.ne css_apply_ua_defaults.uau_tb
    and w14, w3, #0xff
    cmp w14, #100
    b.eq css_apply_ua_defaults.uau_blk
css_apply_ua_defaults.uau_tb:
    movz w13, #0x6274    // "tbod" + 'y'
    movk w13, #0x646f, lsl #16
    cmp w8, w13
    b.ne css_apply_ua_defaults.uau_tf
    and w14, w3, #0xff
    cmp w14, #121
    b.eq css_apply_ua_defaults.uau_blk
css_apply_ua_defaults.uau_tf:
    movz w13, #0x6674    // "tfoo" + 't'
    movk w13, #0x6f6f, lsl #16
    cmp w8, w13
    b.ne css_apply_ua_defaults.ua_inline
    and w14, w3, #0xff
    cmp w14, #116
    b.eq css_apply_ua_defaults.uau_blk
    b css_apply_ua_defaults.ua_inline
css_apply_ua_defaults.uau_6:
    cmp x1, #6
    b.ne css_apply_ua_defaults.uau_7
    ldr w8, [x0]
    orr w8, w8, #0x20202020
    movz w13, #0x6966    // "figu" (figure)
    movk w13, #0x7567, lsl #16
    cmp w8, w13
    b.eq css_apply_ua_defaults.uau_blk
    movz w13, #0x6573    // "sear" (search)
    movk w13, #0x7261, lsl #16
    cmp w8, w13
    b.eq css_apply_ua_defaults.uau_blk
    movz w13, #0x6768    // "hgro" (hgroup)
    movk w13, #0x6f72, lsl #16
    cmp w8, w13
    b.eq css_apply_ua_defaults.uau_blk
    b css_apply_ua_defaults.ua_inline
css_apply_ua_defaults.uau_7:
    cmp x1, #7
    b.ne css_apply_ua_defaults.uau_8
    ldr w8, [x0]
    orr w8, w8, #0x20202020
    movz w13, #0x6461    // "addr" (address)
    movk w13, #0x7264, lsl #16
    cmp w8, w13
    b.eq css_apply_ua_defaults.uau_blk
    movz w13, #0x6163    // "capt" (caption)
    movk w13, #0x7470, lsl #16
    cmp w8, w13
    b.eq css_apply_ua_defaults.uau_blk
    b css_apply_ua_defaults.ua_inline
css_apply_ua_defaults.uau_8:
    cmp x1, #8
    b.ne css_apply_ua_defaults.uau_10
    ldr w8, [x0]
    orr w8, w8, #0x20202020
    movz w13, #0x6966    // "fiel" (fieldset)
    movk w13, #0x6c65, lsl #16
    cmp w8, w13
    b.eq css_apply_ua_defaults.uau_blk
    b css_apply_ua_defaults.ua_inline
css_apply_ua_defaults.uau_10:
    cmp x1, #10
    b.ne css_apply_ua_defaults.ua_inline
    ldr w8, [x0]
    orr w8, w8, #0x20202020
    movz w13, #0x6769    // nope: "figc" = 0x63676966
    movk w13, #0x6163, lsl #16
    cmp w8, w13
    b.eq css_apply_ua_defaults.uau_blk
    movz w13, #0x6966    // "figc" (figcaption)
    movk w13, #0x6367, lsl #16
    cmp w8, w13
    b.eq css_apply_ua_defaults.uau_blk
    b css_apply_ua_defaults.ua_inline
css_apply_ua_defaults.uau_blk:
    mov w14, #1    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    strb w14, [x22, #56]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_video:
    mov w14, #3    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    strb w14, [x22, #56]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_a:
    mov w14, #2    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    strb w14, [x22, #56]
    movz w14, #0x69da    // mov dword [r13 + NODE_STYLE_FG], 0xFF0969DA
    movk w14, #0xff09, lsl #16
    str w14, [x22, #48]
    ldrb w14, [x22, #61]    // or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_FG | SFLAG_UNDERLINE
    mov w13, #5
    orr w14, w14, w13
    strb w14, [x22, #61]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_b:
    mov w14, #2    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    strb w14, [x22, #56]
    mov w14, #1    // mov byte [r13 + NODE_STYLE_WEIGHT], 1
    strb w14, [x22, #57]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_i:
    mov w14, #2    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    strb w14, [x22, #56]
    mov w14, #1    // mov byte [r13 + NODE_STYLE_ITALIC], 1
    strb w14, [x22, #58]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_code:
    mov w14, #2    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    strb w14, [x22, #56]
    movz w14, #0xf2f5    // mov dword [r13 + NODE_STYLE_BG], 0xFFF0F2F5
    movk w14, #0xfff0, lsl #16
    str w14, [x22, #52]
    movz w14, #0x172a    // mov dword [r13 + NODE_STYLE_FG], 0xFF0F172A
    movk w14, #0xff0f, lsl #16
    str w14, [x22, #48]
    ldrb w14, [x22, #61]    // or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG | SFLAG_HAS_FG | SFLAG_MONO
    mov w13, #19
    orr w14, w14, w13
    strb w14, [x22, #61]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_th:
    mov w14, #2    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    strb w14, [x22, #56]
    mov w14, #1    // mov byte [r13 + NODE_STYLE_WEIGHT], 1
    strb w14, [x22, #57]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_input:
    mov w14, #2    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    strb w14, [x22, #56]
    mov x0, x19
    mov w1, w21
    adrp x2, cs_attr_type
    add x2, x2, :lo12:cs_attr_type
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, css_apply_ua_defaults.chk_hidden_attr
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, cs_val_hidden
    add x2, x2, :lo12:cs_val_hidden
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_apply_ua_defaults.ua_none
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, cs_val_submit
    add x2, x2, :lo12:cs_val_submit
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_apply_ua_defaults.ua_button
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, cs_val_button
    add x2, x2, :lo12:cs_val_button
    mov w3, #6
    call str_eq_ci
    cbnz w8, css_apply_ua_defaults.ua_button
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_button:
    mov w14, #3    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    strb w14, [x22, #56]
    mov w14, #6    // mov dword [r13 + NODE_STYLE_P_TOP], 6
    str w14, [x22, #84]
    mov w14, #6    // mov dword [r13 + NODE_STYLE_P_BOT], 6
    str w14, [x22, #88]
    mov w14, #12    // mov dword [r13 + NODE_STYLE_P_LEFT], 12
    str w14, [x22, #92]
    mov w14, #12    // mov dword [r13 + NODE_STYLE_P_RIGHT], 12
    str w14, [x22, #96]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_body:
    mov w14, #-1    // mov dword [r13 + NODE_STYLE_BG], 0xFFFFFFFF
    str w14, [x22, #52]
    movz w14, #0x2328    // mov dword [r13 + NODE_STYLE_FG], 0xFF1F2328
    movk w14, #0xff1f, lsl #16
    str w14, [x22, #48]
    ldrb w14, [x22, #61]    // or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG | SFLAG_HAS_FG
    orr w14, w14, #0x3
    strb w14, [x22, #61]
    mov w14, #12    // mov dword [r13 + NODE_STYLE_M_TOP], 12
    str w14, [x22, #68]
    mov w14, #12    // mov dword [r13 + NODE_STYLE_M_BOT], 12
    str w14, [x22, #72]
    mov w14, #12    // mov dword [r13 + NODE_STYLE_M_LEFT], 12
    str w14, [x22, #76]
    mov w14, #12    // mov dword [r13 + NODE_STYLE_M_RIGHT], 12
    str w14, [x22, #80]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_h1:
    mov w14, #1    // mov byte [r13 + NODE_STYLE_WEIGHT], 1
    strb w14, [x22, #57]
    mov w14, #2    // mov byte [r13 + NODE_STYLE_SCALE], 2
    strb w14, [x22, #60]
    mov w14, #14    // mov dword [r13 + NODE_STYLE_M_TOP], 14
    str w14, [x22, #68]
    mov w14, #10    // mov dword [r13 + NODE_STYLE_M_BOT], 10
    str w14, [x22, #72]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_h2:
    mov w14, #1    // mov byte [r13 + NODE_STYLE_WEIGHT], 1
    strb w14, [x22, #57]
    mov w14, #1    // mov byte [r13 + NODE_STYLE_SCALE], 1
    strb w14, [x22, #60]
    mov w14, #14    // mov dword [r13 + NODE_STYLE_M_TOP], 14
    str w14, [x22, #68]
    mov w14, #8    // mov dword [r13 + NODE_STYLE_M_BOT], 8
    str w14, [x22, #72]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_h3:
    mov w14, #1    // mov byte [r13 + NODE_STYLE_WEIGHT], 1
    strb w14, [x22, #57]
    mov w14, #1    // mov byte [r13 + NODE_STYLE_SCALE], 1
    strb w14, [x22, #60]
    mov w14, #12    // mov dword [r13 + NODE_STYLE_M_TOP], 12
    str w14, [x22, #68]
    mov w14, #6    // mov dword [r13 + NODE_STYLE_M_BOT], 6
    str w14, [x22, #72]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_h46:
    mov w14, #1    // mov byte [r13 + NODE_STYLE_WEIGHT], 1
    strb w14, [x22, #57]
    mov w14, #1    // mov byte [r13 + NODE_STYLE_SCALE], 1
    strb w14, [x22, #60]
    mov w14, #10    // mov dword [r13 + NODE_STYLE_M_TOP], 10
    str w14, [x22, #68]
    mov w14, #4    // mov dword [r13 + NODE_STYLE_M_BOT], 4
    str w14, [x22, #72]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_p:
    mov w14, #6    // mov dword [r13 + NODE_STYLE_M_TOP], 6
    str w14, [x22, #68]
    mov w14, #10    // mov dword [r13 + NODE_STYLE_M_BOT], 10
    str w14, [x22, #72]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_center:
    mov w14, #1    // mov byte [r13 + NODE_STYLE_ALIGN], ALIGN_CENTER
    strb w14, [x22, #59]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_list:
    mov w14, #6    // mov dword [r13 + NODE_STYLE_M_TOP], 6
    str w14, [x22, #68]
    mov w14, #8    // mov dword [r13 + NODE_STYLE_M_BOT], 8
    str w14, [x22, #72]
    mov w14, #24    // mov dword [r13 + NODE_STYLE_P_LEFT], 24
    str w14, [x22, #92]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_li:
    mov w14, #4    // mov dword [r13 + NODE_STYLE_M_BOT], 4
    str w14, [x22, #72]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_pre:
    movz w14, #0xf4f6    // mov dword [r13 + NODE_STYLE_BG], 0xFFF3F4F6
    movk w14, #0xfff3, lsl #16
    str w14, [x22, #52]
    movz w14, #0xd7de    // mov dword [r13 + NODE_STYLE_BORDER_COL], 0xFFD0D7DE
    movk w14, #0xffd0, lsl #16
    str w14, [x22, #64]
    ldrb w14, [x22, #61]    // or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG | SFLAG_HAS_BORDER | SFLAG_MONO
    mov w13, #26
    orr w14, w14, w13
    strb w14, [x22, #61]
    mov w14, #10    // mov dword [r13 + NODE_STYLE_P_TOP], 10
    str w14, [x22, #84]
    mov w14, #10    // mov dword [r13 + NODE_STYLE_P_BOT], 10
    str w14, [x22, #88]
    mov w14, #10    // mov dword [r13 + NODE_STYLE_P_LEFT], 10
    str w14, [x22, #92]
    mov w14, #10    // mov dword [r13 + NODE_STYLE_P_RIGHT], 10
    str w14, [x22, #96]
    mov w14, #8    // mov dword [r13 + NODE_STYLE_M_TOP], 8
    str w14, [x22, #68]
    mov w14, #8    // mov dword [r13 + NODE_STYLE_M_BOT], 8
    str w14, [x22, #72]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_bq:
    movz w14, #0xfafc    // mov dword [r13 + NODE_STYLE_BG], 0xFFF8FAFC
    movk w14, #0xfff8, lsl #16
    str w14, [x22, #52]
    movz w14, #0x5569    // mov dword [r13 + NODE_STYLE_FG], 0xFF475569
    movk w14, #0xff47, lsl #16
    str w14, [x22, #48]
    ldrb w14, [x22, #61]    // or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG | SFLAG_HAS_FG
    orr w14, w14, #0x3
    strb w14, [x22, #61]
    mov w14, #14    // mov dword [r13 + NODE_STYLE_P_LEFT], 14
    str w14, [x22, #92]
    mov w14, #6    // mov dword [r13 + NODE_STYLE_P_TOP], 6
    str w14, [x22, #84]
    mov w14, #6    // mov dword [r13 + NODE_STYLE_P_BOT], 6
    str w14, [x22, #88]
    mov w14, #8    // mov dword [r13 + NODE_STYLE_M_TOP], 8
    str w14, [x22, #68]
    mov w14, #8    // mov dword [r13 + NODE_STYLE_M_BOT], 8
    str w14, [x22, #72]
    b css_apply_ua_defaults.chk_hidden_attr

css_apply_ua_defaults.ua_hr:
    mov w14, #10    // mov dword [r13 + NODE_STYLE_M_TOP], 10
    str w14, [x22, #68]
    mov w14, #10    // mov dword [r13 + NODE_STYLE_M_BOT], 10
    str w14, [x22, #72]

css_apply_ua_defaults.chk_hidden_attr:
// HTML5 [hidden] UA rule: sets DISPLAY_NONE BEFORE author CSS so author CSS can override!
    mov x0, x19
    mov w1, w21
    adrp x2, cs_attr_hidden
    add x2, x2, :lo12:cs_attr_hidden
    mov w3, #6
    mov w4, #0
    mov w5, #0
    call dom_get_attr
    cbz w8, css_apply_ua_defaults.done
    strb wzr, [x22, #56]    // mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_NONE

css_apply_ua_defaults.done:
    add x28, x28, #24
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_build_node_cls_mask(rdi=doc, esi=node_idx) -> rax = 64-bit class bloom mask
// ============================================================================
_css_build_node_cls_mask:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #16
    adrp x2, cs_attr_class
    add x2, x2, :lo12:cs_attr_class
    mov w3, #5
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, _css_build_node_cls_mask.zero
    ldr x21, [x28]
    ldr x22, [x28, #8]
    mov w19, #0    // mask = 0
    mov w4, #0    // pos = 0
_css_build_node_cls_mask.loop:
    cmp x4, x22
    b.hs _css_build_node_cls_mask.ret_mask
    ldrb w14, [x21, x4]
    cmp w14, #32
    b.ls _css_build_node_cls_mask.inc
    mov x5, x4
_css_build_node_cls_mask.scan:
    cmp x4, x22
    b.hs _css_build_node_cls_mask.hash
    ldrb w14, [x21, x4]
    cmp w14, #32
    b.ls _css_build_node_cls_mask.hash
    add x4, x4, #1
    b _css_build_node_cls_mask.scan
_css_build_node_cls_mask.hash:
    str x4, [x28, #-8]!
    add x0, x21, x5
    mov x1, x4
    sub x1, x1, x5
    call _css_hash_exact
    ldr x4, [x28], #8
    mov w3, w8
    and w3, w3, #0x3f
    mov w8, #1
    lsl x8, x8, x3
    orr x19, x19, x8
    b _css_build_node_cls_mask.loop
_css_build_node_cls_mask.inc:
    add x4, x4, #1
    b _css_build_node_cls_mask.loop
_css_build_node_cls_mask.ret_mask:
    mov x8, x19
    b _css_build_node_cls_mask.done
_css_build_node_cls_mask.zero:
    mov w8, #0
_css_build_node_cls_mask.done:
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: css_style_subtree(rdi=doc, rsi=node_idx, edx=parent_idx, ecx=depth)
// Top-down DFS cascade with:
//  - Scoped CSS custom property push/unwind
//  - Closed <details> child hiding (except <summary>)
//  - 64-bit class bloom + tag + id fast rule filtering
//  - Exact (RULE_SPEC, RULE_ORDER) insertion-sorted cascade!
//  - Custom-property pre-pass (--*), normal pass, inline normal, !important pass, inline !important
//  - sr-only (overflow:hidden + 1px x 1px) + Acid2 border/min-max-height finalization!
// ============================================================================

css_style_subtree:
    cmp w3, #256
    b.hs css_style_subtree.depth_ret
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Frame: 1128 bytes (5 saved regs + rbp = 48; 48 + 1128 = 1176? Wait: push rbp -> aligned!
// 5 pushes = 40 -> need sub rsp = 16*k + 8 -> 1128 = 70*16 + 8 -> 16-byte aligned!)
    sub x28, x28, #1128
// Locals:
// [rsp+0]    = vp (inline style ptr / temp attr ptr)
// [rsp+8]    = vl (inline style len / temp attr len)
// [rsp+16]   = parent_hidden (qword)
// [rsp+24]   = has_inline (qword)
// [rsp+32]   = depth (dword)
// [rsp+36]   = saved_var_count (dword)
// [rsp+40]   = matched_count (dword)
// [rsp+44]   = node_has_id (dword)
// [rsp+48]   = node_cls_mask (qword)
// [rsp+56]   = node_tag_id (dword)
// [rsp+60]   = pad
// [rsp+64..1087] = matched_rules[256] (dwords, 1024 bytes)
// [rsp+1088] = saved_cur_node (dword)
// [rsp+1096] = saved_cur_ext (qword)
// [rsp+1104] = saved_cur_parent (qword)
// [rsp+1112] = saved_cur_pext (qword)

    mov x19, x0    // doc
    mov w21, w1    // node_idx
    mov w22, w2    // parent_idx
    str w3, [x28, #32]    // depth
    str xzr, [x28, #16]
    str xzr, [x28, #24]
    str wzr, [x28, #40]
    adrp x16, g_css_var_count
    ldr w8, [x16, :lo12:g_css_var_count]
    str w8, [x28, #36]    // saved_var_count

// Save outer node/ext/parent context for clean recursion
    adrp x16, g_css_cur_node
    ldr w8, [x16, :lo12:g_css_cur_node]
    str w8, [x28, #1088]
    adrp x16, g_css_cur_ext
    ldr x8, [x16, :lo12:g_css_cur_ext]
    str x8, [x28, #1096]
    adrp x16, g_css_cur_parent
    ldr x8, [x16, :lo12:g_css_cur_parent]
    str x8, [x28, #1104]
    adrp x16, g_css_cur_pext
    ldr x8, [x16, :lo12:g_css_cur_pext]
    str x8, [x28, #1112]

    cmp w21, #0
    b.mi css_style_subtree.done
    ldr w15, [x19, #32]    // cmp r12d, [rbx + DOC_NODE_COUNT]
    cmp w21, w15
    b.hs css_style_subtree.done

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x23, x8, x3    // node_ptr

// Reset computed style fields
    movz w14, #0x2328    // mov dword [r14 + NODE_STYLE_FG], 0xFF1F2328
    movk w14, #0xff1f, lsl #16
    str w14, [x23, #48]
    str wzr, [x23, #52]    // mov dword [r14 + NODE_STYLE_BG], 0
    mov w14, #1    // mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    strb w14, [x23, #56]
    strb wzr, [x23, #57]    // mov byte [r14 + NODE_STYLE_WEIGHT], 0
    strb wzr, [x23, #58]    // mov byte [r14 + NODE_STYLE_ITALIC], 0
    strb wzr, [x23, #59]    // mov byte [r14 + NODE_STYLE_ALIGN], ALIGN_LEFT
    mov w14, #1    // mov byte [r14 + NODE_STYLE_SCALE], 1
    strb w14, [x23, #60]
    strb wzr, [x23, #61]    // mov byte [r14 + NODE_STYLE_FLAGS], 0
    strb wzr, [x23, #44]    // mov byte [r14 + NODE_STYLE_FLEX_DIR], 0
    strb wzr, [x23, #45]    // mov byte [r14 + NODE_STYLE_FLEX_JUST], 0
    strb wzr, [x23, #46]    // mov byte [r14 + NODE_STYLE_FLEX_ALIGN], 0
    strb wzr, [x23, #47]    // mov byte [r14 + NODE_STYLE_FLEX_GROW], 0
    strb wzr, [x23, #62]    // mov byte [r14 + NODE_STYLE_RADIUS], 0
    strb wzr, [x23, #63]    // mov byte [r14 + NODE_STYLE_FLEX_GAP], 0
    str wzr, [x23, #64]    // mov dword [r14 + NODE_STYLE_BORDER_COL], 0
    str wzr, [x23, #68]    // mov dword [r14 + NODE_STYLE_M_TOP], 0
    str wzr, [x23, #72]    // mov dword [r14 + NODE_STYLE_M_BOT], 0
    str wzr, [x23, #76]    // mov dword [r14 + NODE_STYLE_M_LEFT], 0
    str wzr, [x23, #80]    // mov dword [r14 + NODE_STYLE_M_RIGHT], 0
    str wzr, [x23, #84]    // mov dword [r14 + NODE_STYLE_P_TOP], 0
    str wzr, [x23, #88]    // mov dword [r14 + NODE_STYLE_P_BOT], 0
    str wzr, [x23, #92]    // mov dword [r14 + NODE_STYLE_P_LEFT], 0
    str wzr, [x23, #96]    // mov dword [r14 + NODE_STYLE_P_RIGHT], 0
    ldr w14, [x23, #36]    // and dword [r14 + NODE_FLAGS], ~(NFLAG_HIDDEN | NFLAG_POS_FIXED | NFLAG_POS_STICKY | NFLAG_POS_ABS | NFLAG_POS_REL | NFLAG_OVERFLOW_HIDDEN | NFLAG_BOX_BORDER | NFLAG_HAS_SHADOW | NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT | NFLAG_CLEAR_BOTH | NFLAG_NOWRAP | NFLAG_SR_ONLY)
    movz w13, #0xff26
    movk w13, #0xff00, lsl #16
    and w14, w14, w13
    str w14, [x23, #36]
    strb wzr, [x23, #37]    // mov byte [r14 + NODE_GRID_COLS_OFF], 0
    strb wzr, [x23, #39]    // mov byte [r14 + NODE_OPACITY_OFF], 0

// Bind active node & CssExt
    adrp x16, g_css_cur_node
    str w21, [x16, :lo12:g_css_cur_node]
    adrp x16, g_css_cur_node_ptr
    str x23, [x16, :lo12:g_css_cur_node_ptr]
    mov w0, w21
    call css_get_ext
    adrp x16, g_css_cur_ext
    str x8, [x16, :lo12:g_css_cur_ext]
    cbz x8, css_style_subtree.no_ext_init
    mov w14, #16    // mov dword [rax + CE_FONT_SIZE], 16
    str w14, [x8, #100]
    mov w14, #255    // mov byte [rax + CE_FLEX_SHRINK], 0xFF  ; default shrink = 1
    strb w14, [x8, #248]
css_style_subtree.no_ext_init:
    adrp x16, g_css_cur_parent
    str xzr, [x16, :lo12:g_css_cur_parent]
    adrp x16, g_css_cur_pext
    str xzr, [x16, :lo12:g_css_cur_pext]
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]

// 1. Inherit from parent
    cmp w22, #0
    b.mi css_style_subtree.after_inherit
    sxtw x3, w22
    lsl x3, x3, #7
    add x24, x8, x3    // parent_ptr
    adrp x16, g_css_cur_parent
    str x24, [x16, :lo12:g_css_cur_parent]
    ldr w3, [x24, #48]    // mov ecx, [r15 + NODE_STYLE_FG]
    str w3, [x23, #48]    // mov [r14 + NODE_STYLE_FG], ecx
    ldrb w14, [x24, #57]    // mov cl, [r15 + NODE_STYLE_WEIGHT]
    bfi x3, x14, #0, #8
    strb w3, [x23, #57]    // mov [r14 + NODE_STYLE_WEIGHT], cl
    ldrb w14, [x24, #58]    // mov cl, [r15 + NODE_STYLE_ITALIC]
    bfi x3, x14, #0, #8
    strb w3, [x23, #58]    // mov [r14 + NODE_STYLE_ITALIC], cl
    ldrb w14, [x24, #59]    // mov cl, [r15 + NODE_STYLE_ALIGN]
    bfi x3, x14, #0, #8
    strb w3, [x23, #59]    // mov [r14 + NODE_STYLE_ALIGN], cl
    ldrb w14, [x24, #60]    // mov cl, [r15 + NODE_STYLE_SCALE]
    bfi x3, x14, #0, #8
    strb w3, [x23, #60]    // mov [r14 + NODE_STYLE_SCALE], cl
    ldrb w14, [x24, #61]    // mov cl, [r15 + NODE_STYLE_FLAGS]
    bfi x3, x14, #0, #8
    mov w13, #-140    // and cl, (SFLAG_UNDERLINE | SFLAG_MONO | SFLAG_UPPERCASE | SFLAG_STRIKE)
    and w14, w3, w13
    bfi x3, x14, #0, #8
    strb w3, [x23, #61]    // mov [r14 + NODE_STYLE_FLAGS], cl
    ldr w3, [x24, #36]    // mov ecx, [r15 + NODE_FLAGS]
    and w3, w3, #0x400000    // and ecx, NFLAG_NOWRAP
    ldr w14, [x23, #36]    // or [r14 + NODE_FLAGS], ecx
    orr w14, w14, w3
    str w14, [x23, #36]

    mov w0, w22
    call css_get_ext
    adrp x16, g_css_cur_pext
    str x8, [x16, :lo12:g_css_cur_pext]
    cbz x8, css_style_subtree.inh_disp
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_style_subtree.inh_disp
    ldr w3, [x8, #100]    // mov ecx, [rax + CE_FONT_SIZE]
    cbz w3, css_style_subtree.inh_lh
    str w3, [x4, #100]    // mov [r8 + CE_FONT_SIZE], ecx
css_style_subtree.inh_lh:
    ldr w3, [x8, #104]    // mov ecx, [rax + CE_LINE_HEIGHT]
    str w3, [x4, #104]    // mov [r8 + CE_LINE_HEIGHT], ecx
    ldr w3, [x8, #300]    // mov ecx, [rax + CE_LETTER_SP]
    str w3, [x4, #300]    // mov [r8 + CE_LETTER_SP], ecx
    ldr w3, [x8, #304]    // mov ecx, [rax + CE_FONT_WEIGHT]
    str w3, [x4, #304]    // mov [r8 + CE_FONT_WEIGHT], ecx
    ldr w3, [x8, #296]    // mov ecx, [rax + CE_TEXT_DEC]
    and w3, w3, #0x38    // text-transform bits
    ldr w14, [x4, #296]    // or [r8 + CE_TEXT_DEC], ecx
    orr w14, w14, w3
    str w14, [x4, #296]
    ldrb w14, [x8, #251]    // mov cl, [rax + CE_EXTRA_FLAGS]
    bfi x3, x14, #0, #8
    mov w13, #-252    // and cl, CEEF_NOWRAP
    and w14, w3, w13
    bfi x3, x14, #0, #8
    ldrb w14, [x4, #251]    // or [r8 + CE_EXTRA_FLAGS], cl
    orr w14, w14, w3
    strb w14, [x4, #251]
    ldr w3, [x8, #80]    // mov ecx, [rax + CE_POS_MASK]
    movz w13, #0x30c0    // and ecx, (CEPM_VIS_HIDDEN | CEPM_LIST_NONE | CEPM_WS_PRE | CEPM_WS_NOWRAP | CEPM_SERIF)
    movk w13, #0x800, lsl #16
    and w3, w3, w13
    ldr w14, [x4, #80]    // or [r8 + CE_POS_MASK], ecx
    orr w14, w14, w3
    str w14, [x4, #80]

css_style_subtree.inh_disp:
    // cmp byte [r15 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x24, #56]
    cbnz w14, css_style_subtree.chk_closed_details
    mov x14, #1
    str x14, [x28, #16]
    b css_style_subtree.after_inherit

css_style_subtree.chk_closed_details:
// HTML5 <details> without open attribute hides all direct children except <summary>!
    ldr w14, [x24]    // cmp dword [r15 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne css_style_subtree.after_inherit
    ldr w14, [x24, #4]    // cmp dword [r15 + NODE_TAG_ID], TAG_DETAILS
    cmp w14, #48
    b.ne css_style_subtree.after_inherit
// If current child IS <summary>, keep visible!
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne css_style_subtree.det_chk_open
    ldr w14, [x23, #4]    // cmp dword [r14 + NODE_TAG_ID], TAG_SUMMARY
    cmp w14, #49
    b.eq css_style_subtree.after_inherit
css_style_subtree.det_chk_open:
    mov x0, x19
    mov w1, w22    // parent <details>
    adrp x2, cs_attr_open
    add x2, x2, :lo12:cs_attr_open
    mov w3, #4
    mov w4, #0
    mov w5, #0
    call dom_get_attr
    cbnz w8, css_style_subtree.after_inherit    // has open -> visible!
    mov x14, #1    // closed <details> -> hide child!
    str x14, [x28, #16]

css_style_subtree.after_inherit:
    ldr w8, [x23]    // mov eax, [r14 + NODE_TYPE]
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.eq css_style_subtree.style_text
    cmp w8, #3    // cmp eax, NODE_DOCUMENT
    b.eq css_style_subtree.recurse

// NODE_ELEMENT
    ldr x14, [x28, #16]
    cmp x14, #1
    b.eq css_style_subtree.force_hidden

// 2. Apply HTML5 UA defaults (includes [hidden], <template>, <dialog>, <code>/<pre> SFLAG_MONO)
    mov x0, x19
    mov w1, w21
    mov x2, x23
    call css_apply_ua_defaults

// 3. Collect ALL matching rules in a single fast-filtered pass!
    ldr w8, [x19, #96]    // mov eax, [rbx + DOC_CSS_RULE_COUNT]
    adrp x16, g_css_rule_start
    ldr w15, [x16, :lo12:g_css_rule_start]
    cmp w8, w15
    b.ls css_style_subtree.after_rules

    ldr w8, [x23, #4]    // mov eax, [r14 + NODE_TAG_ID]
    str w8, [x28, #56]
    mov x0, x19
    mov w1, w21
    call _css_build_node_cls_mask
    str x8, [x28, #48]    // node_cls_mask
    mov x0, x19
    mov w1, w21
    adrp x2, cs_attr_id
    add x2, x2, :lo12:cs_attr_id
    mov w3, #2
    mov w4, #0
    mov w5, #0
    call dom_get_attr
    str w8, [x28, #44]    // node_has_id

    ldr x24, [x19, #88]    // mov r15, [rbx + DOC_CSS_RULES_PTR]
    adrp x16, g_css_rule_start    // rule_idx = g_css_rule_start
    ldr w3, [x16, :lo12:g_css_rule_start]
css_style_subtree.collect_loop:
    ldr w15, [x19, #96]    // cmp ecx, [rbx + DOC_CSS_RULE_COUNT]
    cmp w3, w15
    b.hs css_style_subtree.sort_matched
    mov x13, #96    // imul r8, rcx, RULE_SIZE
    mul x4, x3, x13
    add x4, x4, x24    // rule_ptr

// Fast filter 1: required tag
    ldr w8, [x4, #48]    // mov eax, [r8 + RULE_TAG_REQ]
    cbz w8, css_style_subtree.cf_cls
    ldr w15, [x28, #56]
    cmp w8, w15
    b.ne css_style_subtree.cf_next
css_style_subtree.cf_cls:
// Fast filter 2: 64-bit class bloom mask
    ldr x8, [x4, #40]    // mov rax, [r8 + RULE_CLS_MASK]
    cbz x8, css_style_subtree.cf_id
    mov x2, x8
    ldr x15, [x28, #48]
    and x2, x2, x15
    cmp x2, x8
    b.ne css_style_subtree.cf_next
css_style_subtree.cf_id:
// Fast filter 3: requires id attribute
    ldr w14, [x4, #52]    // test dword [r8 + RULE_FLAGS], RFLAG_REQ_ID
    tst w14, #0x2
    b.eq css_style_subtree.cf_full
    ldr w14, [x28, #44]
    cbz w14, css_style_subtree.cf_next

css_style_subtree.cf_full:
    stp x4, x3, [x28, #-16]!
    ldr w14, [x4, #32]    // test dword [r8 + RULE_PSEUDO], 4
    tst w14, #0x4
    b.ne css_style_subtree.cf_pdesc
    mov x0, x19
    mov w1, w21
    ldr x2, [x4]    // mov rdx, [r8 + RULE_SEL_PTR]
    ldr w3, [x4, #8]    // mov ecx, [r8 + RULE_SEL_LEN]
    call css_selector_matches
    b css_style_subtree.cf_res
css_style_subtree.cf_pdesc:
// Walk strict ancestors for implied universal descendant before ::before/::after (Acid2 "A :after")
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x2, w21
    lsl x2, x2, #7
    add x16, x8, x2    // mov esi, [rax + rdx + NODE_PARENT]
    ldr w1, [x16, #8]
css_style_subtree.cf_pd_l:
    cmp w1, #0
    b.mi css_style_subtree.cf_pd_no
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x2, w1
    lsl x2, x2, #7
    ldr w14, [x8, x2]    // cmp dword [rax + rdx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne css_style_subtree.cf_pd_no
    str x1, [x28, #-8]!
    ldr x4, [x28, #8]    // saved rule_ptr
    mov x0, x19
    ldr x2, [x4]    // mov rdx, [r8 + RULE_SEL_PTR]
    ldr w3, [x4, #8]    // mov ecx, [r8 + RULE_SEL_LEN]
    call css_selector_matches
    ldr x1, [x28], #8
    cbnz w8, css_style_subtree.cf_res
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x2, w1
    lsl x2, x2, #7
    add x16, x8, x2    // mov esi, [rax + rdx + NODE_PARENT]
    ldr w1, [x16, #8]
    b css_style_subtree.cf_pd_l
css_style_subtree.cf_pd_no:
    mov w8, #0
css_style_subtree.cf_res:
    ldp x4, x3, [x28], #16
    cbz w8, css_style_subtree.cf_next
    ldr w8, [x28, #40]
    cmp w8, #256    // cmp eax, CSS_MAX_MATCHED
    b.hs css_style_subtree.cf_next
    add x16, x28, x8, lsl #2
    str w3, [x16, #64]
    ldr w14, [x28, #40]
    add w14, w14, #1
    str w14, [x28, #40]
css_style_subtree.cf_next:
    add w3, w3, #1
    b css_style_subtree.collect_loop

css_style_subtree.sort_matched:
// Insertion-sort matched_rules[0..m_cnt-1] by (RULE_SPEC, RULE_ORDER) ascending!
    ldr w3, [x28, #40]
    cmp w3, #2
    b.lo css_style_subtree.apply_var_pass
    mov w4, #1    // i = 1
css_style_subtree.ins_outer:
    cmp w4, w3
    b.hs css_style_subtree.apply_var_pass
    add x16, x28, x4, lsl #2    // key_idx
    ldr w5, [x16, #64]
    mov x13, #96    // imul rax, r9, RULE_SIZE
    mul x8, x5, x13
    add x16, x24, x8    // mov r10d, [r15 + rax + RULE_SPEC]
    ldr w9, [x16, #12]
    add x16, x24, x8    // mov r11d, [r15 + rax + RULE_ORDER]
    ldr w10, [x16, #28]
    sxtw x8, w4
    sub x8, x8, #1    // j = i - 1 (64-bit signed!)
css_style_subtree.ins_inner:
    cmp x8, #0
    b.mi css_style_subtree.ins_place
    add x16, x28, x8, lsl #2
    ldr w2, [x16, #64]
    mov x13, #96    // imul rsi, rdx, RULE_SIZE
    mul x1, x2, x13
    add x16, x24, x1    // mov edi, [r15 + rsi + RULE_SPEC]
    ldr w0, [x16, #12]
    cmp w0, w9
    b.lo css_style_subtree.ins_place
    b.hi css_style_subtree.ins_shift
    add x16, x24, x1    // cmp [r15 + rsi + RULE_ORDER], r11d
    ldr w14, [x16, #28]
    cmp w14, w10
    b.ls css_style_subtree.ins_place
css_style_subtree.ins_shift:
    add x16, x28, x8, lsl #2
    str w2, [x16, #68]
    sub x8, x8, #1
    b css_style_subtree.ins_inner
css_style_subtree.ins_place:
    add x16, x28, x8, lsl #2
    str w5, [x16, #68]
    add w4, w4, #1
    b css_style_subtree.ins_outer

css_style_subtree.apply_var_pass:
// Pass 3a: Apply custom properties (--*) from all matched rules FIRST so var() works on same node!
    mov w3, #0
css_style_subtree.vp_loop:
    ldr w15, [x28, #40]
    cmp w3, w15
    b.hs css_style_subtree.apply_normal_pass
    add x16, x28, x3, lsl #2
    ldr w8, [x16, #64]
    mov x13, #96    // imul r8, rax, RULE_SIZE
    mul x4, x8, x13
    add x4, x4, x24
    ldr w14, [x4, #32]    // test dword [r8 + RULE_PSEUDO], 3
    tst w14, #0x3
    b.ne css_style_subtree.vp_next
    str x3, [x28, #-8]!
    mov x0, x23
    ldr x1, [x4, #16]    // mov rsi, [r8 + RULE_DECL_PTR]
    ldr w2, [x4, #24]    // mov edx, [r8 + RULE_DECL_LEN]
    mov w3, #3    // imp_mode = 3 (--* custom properties only)
    call css_apply_decls_mode
    ldr x3, [x28], #8
css_style_subtree.vp_next:
    add w3, w3, #1
    b css_style_subtree.vp_loop

css_style_subtree.apply_normal_pass:
// Also pre-apply any inline style="--x: ..." custom props before normal rules?
// First check inline style attribute so we know if inline exists (and apply its --* vars!)
    mov x0, x19
    mov w1, w21
    adrp x2, cs_attr_style
    add x2, x2, :lo12:cs_attr_style
    mov w3, #5
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, css_style_subtree.norm_rules
    mov x14, #1
    str x14, [x28, #24]
    mov x0, x23
    ldr x1, [x28]
    ldr x2, [x28, #8]
    mov w3, #3    // inline --* vars
    call css_apply_decls_mode

css_style_subtree.norm_rules:
// Pass 3b: Apply normal declarations from sorted matched_rules
    mov w3, #0
css_style_subtree.np_loop:
    ldr w15, [x28, #40]
    cmp w3, w15
    b.hs css_style_subtree.after_rules
    add x16, x28, x3, lsl #2
    ldr w8, [x16, #64]
    mov x13, #96    // imul r8, rax, RULE_SIZE
    mul x4, x8, x13
    add x4, x4, x24
    ldr w2, [x4, #32]    // mov edx, [r8 + RULE_PSEUDO]
    and w2, w2, #0x3
    cbnz w2, css_style_subtree.np_pseudo
    str x3, [x28, #-8]!
    mov x0, x23
    ldr x1, [x4, #16]    // mov rsi, [r8 + RULE_DECL_PTR]
    ldr w2, [x4, #24]    // mov edx, [r8 + RULE_DECL_LEN]
    mov w3, #0    // imp_mode = 0 (normal)
    call css_apply_decls_mode
    ldr x3, [x28], #8
    b css_style_subtree.np_next
css_style_subtree.np_pseudo:
    str x3, [x28, #-8]!
    mov x0, x23
    adrp x16, g_css_cur_ext
    ldr x1, [x16, :lo12:g_css_cur_ext]
// edx = pseudo (1 or 2)
    ldr x3, [x4, #16]    // mov rcx, [r8 + RULE_DECL_PTR]
    ldr w4, [x4, #24]    // mov r8d, [r8 + RULE_DECL_LEN]
    call css_apply_pseudo_decls
    ldr x3, [x28], #8
css_style_subtree.np_next:
    add w3, w3, #1
    b css_style_subtree.np_loop

css_style_subtree.after_rules:
// 3c. Legacy HTML bgcolor="..." attribute
    sub x28, x28, #16
    mov x0, x19
    mov w1, w21
    adrp x2, cs_attr_bgcolor
    add x2, x2, :lo12:cs_attr_bgcolor
    mov w3, #7
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, css_style_subtree.chk_align_attr
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x23, #52    // lea rdx, [r14 + NODE_STYLE_BG]
    call css_parse_color
    cbz w8, css_style_subtree.chk_align_attr
    ldrb w14, [x23, #61]    // or byte [r14 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    orr w14, w14, #0x2
    strb w14, [x23, #61]

css_style_subtree.chk_align_attr:
    mov x0, x19
    mov w1, w21
    adrp x2, cs_attr_align
    add x2, x2, :lo12:cs_attr_align
    mov w3, #5
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, css_style_subtree.after_leg_attrs
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, cv_center
    add x2, x2, :lo12:cv_center
    mov w3, #6
    call str_eq_ci
    cbz w8, css_style_subtree.after_leg_attrs
    mov w14, #1    // mov byte [r14 + NODE_STYLE_ALIGN], ALIGN_CENTER
    strb w14, [x23, #59]
css_style_subtree.after_leg_attrs:
    add x28, x28, #16

// 4. Inline style="..." attribute (normal pass)
    ldr x14, [x28, #24]
    cbnz x14, css_style_subtree.apply_inline_norm
// If there were 0 rules, we didn't fetch inline style yet
    mov x0, x19
    mov w1, w21
    adrp x2, cs_attr_style
    add x2, x2, :lo12:cs_attr_style
    mov w3, #5
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, css_style_subtree.important_pass
    mov x14, #1
    str x14, [x28, #24]
    mov x0, x23
    ldr x1, [x28]
    ldr x2, [x28, #8]
    mov w3, #3    // inline --* vars
    call css_apply_decls_mode
css_style_subtree.apply_inline_norm:
    mov x0, x23
    ldr x1, [x28]
    ldr x2, [x28, #8]
    mov w3, #0    // normal inline declarations
    call css_apply_decls_mode

css_style_subtree.important_pass:
// 5. Apply !important stylesheet rules (sorted by exact specificity + order!)
    ldr w14, [x28, #40]
    cbz w14, css_style_subtree.inline_imp
    ldr x24, [x19, #88]    // mov r15, [rbx + DOC_CSS_RULES_PTR]
    mov w3, #0
css_style_subtree.ip_loop:
    ldr w15, [x28, #40]
    cmp w3, w15
    b.hs css_style_subtree.inline_imp
    add x16, x28, x3, lsl #2
    ldr w8, [x16, #64]
    mov x13, #96    // imul r8, rax, RULE_SIZE
    mul x4, x8, x13
    add x4, x4, x24
    ldr w14, [x4, #52]    // test dword [r8 + RULE_FLAGS], RFLAG_HAS_IMP
    tst w14, #0x1
    b.eq css_style_subtree.ip_next
    ldr w14, [x4, #32]    // test dword [r8 + RULE_PSEUDO], 3
    tst w14, #0x3
    b.ne css_style_subtree.ip_next
    str x3, [x28, #-8]!
    mov x0, x23
    ldr x1, [x4, #16]    // mov rsi, [r8 + RULE_DECL_PTR]
    ldr w2, [x4, #24]    // mov edx, [r8 + RULE_DECL_LEN]
    mov w3, #1    // imp_mode = 1 (!important)
    call css_apply_decls_mode
    ldr x3, [x28], #8
css_style_subtree.ip_next:
    add w3, w3, #1
    b css_style_subtree.ip_loop

css_style_subtree.inline_imp:
    ldr x14, [x28, #24]
    cbz x14, css_style_subtree.finalize_elem
    mov x0, x23
    ldr x1, [x28]
    ldr x2, [x28, #8]
    mov w3, #1
    call css_apply_decls_mode

css_style_subtree.finalize_elem:
    adrp x16, g_css_cur_ext
    ldr x4, [x16, :lo12:g_css_cur_ext]
    cbz x4, css_style_subtree.fin_disp

// CSS line-height inheritance: if this element set a larger font-size without an explicit
// line-height, never inherit a smaller ancestor pixel line-height (prevents big heading overlap)!
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_LH_SET
    tst w14, #0x200000
    b.ne css_style_subtree.fin_lh_ok
    ldr w8, [x4, #104]    // mov eax, [r8 + CE_LINE_HEIGHT]
    cmp w8, #0
    b.le css_style_subtree.fin_lh_ok
    ldr w3, [x4, #100]    // mov ecx, [r8 + CE_FONT_SIZE]
    cmp w8, w3
    b.ge css_style_subtree.fin_lh_ok
    str wzr, [x4, #104]    // mov dword [r8 + CE_LINE_HEIGHT], 0
css_style_subtree.fin_lh_ok:

// Finalize CSS2.1 per-side border widths/styles/colors on CssExt
    ldr w5, [x4, #140]    // mov r9d, [r8 + CE_BDR_STYLE_MASK]
    mov w3, #0
    mov w9, #0
css_style_subtree.fin_bdr_loop:
    cmp w3, #4
    b.hs css_style_subtree.fin_bdr_done
    mov w8, #16
    lsl w8, w8, w3
    tst w5, w8
    b.eq css_style_subtree.fin_bdr_next
    mov w8, #1
    lsl w8, w8, w3
    tst w5, w8
    b.ne css_style_subtree.fin_bdr_vis
    add x16, x4, x3, lsl #2    // mov dword [r8 + CE_BT_W + rcx*4], 0
    str wzr, [x16, #108]
    b css_style_subtree.fin_bdr_next
css_style_subtree.fin_bdr_vis:
    mov w8, #256
    lsl w8, w8, w3
    tst w5, w8
    b.ne css_style_subtree.fin_bdr_chk_w
    ldr w8, [x23, #48]    // mov eax, [r14 + NODE_STYLE_FG]
    add x16, x4, x3, lsl #2    // mov [r8 + CE_BT_COL + rcx*4], eax
    str w8, [x16, #124]
css_style_subtree.fin_bdr_chk_w:
    add x16, x4, x3, lsl #2    // cmp dword [r8 + CE_BT_W + rcx*4], 0
    ldr w14, [x16, #108]
    cmp w14, #0
    b.le css_style_subtree.fin_bdr_next
    mov w9, #1
css_style_subtree.fin_bdr_next:
    add w3, w3, #1
    b css_style_subtree.fin_bdr_loop
css_style_subtree.fin_bdr_done:
// CSS2.1 §10.7: min-height overrides max-height
    ldr w8, [x4, #92]    // mov eax, [r8 + CE_MIN_H]
    cmp w8, #0
    b.le css_style_subtree.fin_chk_bw
    ldr w3, [x4, #96]    // mov ecx, [r8 + CE_MAX_H]
    cmp w3, #0
    b.le css_style_subtree.fin_chk_bw
    cmp w8, w3
    b.le css_style_subtree.fin_chk_bw
    str w8, [x4, #96]    // mov [r8 + CE_MAX_H], eax
css_style_subtree.fin_chk_bw:
    cbz w9, css_style_subtree.fin_sr_only
    ldrb w14, [x23, #61]    // or byte [r14 + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    orr w14, w14, #0x8
    strb w14, [x23, #61]

css_style_subtree.fin_sr_only:
// Update root rem unit from <html> computed font-size (CSS Values Level 3)
    ldr w14, [x23, #4]    // cmp dword [r14 + NODE_TAG_ID], TAG_HTML
    cmp w14, #1
    b.ne css_style_subtree.fin_chk_sr
    ldr w8, [x4, #100]    // mov eax, [r8 + CE_FONT_SIZE]
    cmp w8, #6
    b.lt css_style_subtree.fin_chk_sr
    cmp w8, #64
    b.le css_style_subtree.fin_set_rem
    mov w8, #64
css_style_subtree.fin_set_rem:
    adrp x16, g_css_root_font_px
    str w8, [x16, :lo12:g_css_root_font_px]
css_style_subtree.fin_chk_sr:
// Visually-hidden (sr-only) detection: overflow:hidden AND 0 < width <= 1px AND 0 < height <= 1px
    ldr w14, [x23, #36]    // test dword [r14 + NODE_FLAGS], NFLAG_OVERFLOW_HIDDEN
    tst w14, #0x200000
    b.eq css_style_subtree.fin_disp
    ldr w8, [x4]    // mov eax, [r8 + CE_WIDTH]
    cmp w8, #1
    b.ne css_style_subtree.fin_disp
    ldr w8, [x4, #4]    // mov eax, [r8 + CE_HEIGHT]
    cmp w8, #1
    b.ne css_style_subtree.fin_disp
    ldr w14, [x23, #36]    // or dword [r14 + NODE_FLAGS], NFLAG_SR_ONLY
    orr w14, w14, #0x800000
    str w14, [x23, #36]
    ldrb w14, [x4, #251]    // or byte [r8 + CE_EXTRA_FLAGS], CEEF_SR_ONLY
    orr w14, w14, #0x8
    strb w14, [x4, #251]

css_style_subtree.fin_disp:
// CSS2.1 §9.7: floated or abs/fixed inline elements compute to block
// CSS Display Level 3 §2.7: direct children of flex/grid containers (through display:contents)
// blockify inline -> block AND inline-flex -> flex!
    ldrb w8, [x23, #56]    // movzx eax, byte [r14 + NODE_STYLE_DISPLAY]
    cmp w8, #2    // cmp eax, DISPLAY_INLINE
    b.eq css_style_subtree.fin_chk_blk
    cmp w8, #9    // cmp eax, DISPLAY_INLINE_FLEX
    b.ne css_style_subtree.fin_hid
css_style_subtree.fin_chk_blk:
    ldr w8, [x23, #36]    // mov eax, [r14 + NODE_FLAGS]
    movz w13, #0x8    // test eax, (NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT | NFLAG_POS_ABS | NFLAG_POS_FIXED)
    movk w13, #0xb, lsl #16
    tst w8, w13
    b.ne css_style_subtree.fin_blockify
    adrp x16, g_css_cur_parent
    ldr x3, [x16, :lo12:g_css_cur_parent]
    mov w2, #8
css_style_subtree.fin_blk_anc:
    cbz x3, css_style_subtree.fin_hid
    cbz w2, css_style_subtree.fin_hid
    ldrb w8, [x3, #56]    // movzx eax, byte [rcx + NODE_STYLE_DISPLAY]
    cmp w8, #4    // cmp eax, DISPLAY_FLEX
    b.eq css_style_subtree.fin_blockify
    cmp w8, #9    // cmp eax, DISPLAY_INLINE_FLEX
    b.eq css_style_subtree.fin_blockify
    cmp w8, #5    // cmp eax, DISPLAY_GRID
    b.eq css_style_subtree.fin_blockify
    cmp w8, #10    // cmp eax, DISPLAY_CONTENTS
    b.ne css_style_subtree.fin_hid
    ldr w8, [x3, #8]    // mov eax, [rcx + NODE_PARENT]
    cmp w8, #0
    b.mi css_style_subtree.fin_hid
    sxtw x3, w8
    lsl x3, x3, #7
    ldr x15, [x19, #24]    // add rcx, [rbx + DOC_NODES_PTR]
    add x3, x3, x15
    sub w2, w2, #1
    b css_style_subtree.fin_blk_anc
css_style_subtree.fin_blockify:
    ldrb w14, [x23, #56]    // cmp byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_FLEX
    cmp w14, #9
    b.ne css_style_subtree.fin_blk_b
    mov w14, #4    // mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_FLEX
    strb w14, [x23, #56]
    b css_style_subtree.fin_hid
css_style_subtree.fin_blk_b:
    mov w14, #1    // mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    strb w14, [x23, #56]
css_style_subtree.fin_hid:
    // cmp byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x23, #56]
    cbnz w14, css_style_subtree.recurse
    ldr w14, [x23, #36]    // or dword [r14 + NODE_FLAGS], NFLAG_HIDDEN
    orr w14, w14, #0x1
    str w14, [x23, #36]
    b css_style_subtree.recurse

css_style_subtree.force_hidden:
    strb wzr, [x23, #56]    // mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldr w14, [x23, #36]    // or dword [r14 + NODE_FLAGS], NFLAG_HIDDEN
    orr w14, w14, #0x1
    str w14, [x23, #36]
    b css_style_subtree.recurse

css_style_subtree.style_text:
    ldr x14, [x28, #16]
    cmp x14, #1
    b.eq css_style_subtree.force_hidden
    mov w14, #2    // mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    strb w14, [x23, #56]
    b css_style_subtree.done

css_style_subtree.recurse:
// If this element hosts a ShadowRoot, parse its scoped <style> rules, apply :host / :host(...)
// to this host node, and cascade the shadow subtree BEFORE walking light-DOM children!
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne css_style_subtree.rec_children
    mov x0, x19
    mov w1, w21
    call dom_get_shadow_root
    cmp w8, #0
    b.mi css_style_subtree.rec_children
    mov x0, x19
    mov w1, w21
    mov w2, w8
    ldr w3, [x28, #32]
    call _css_style_shadow_root

css_style_subtree.rec_children:
    ldr w24, [x23, #12]    // mov r15d, [r14 + NODE_FIRST_CHILD]
css_style_subtree.cloop:
    cmp w24, #0
    b.mi css_style_subtree.done
    mov x0, x19
    mov w1, w24
    mov w2, w21
    ldr w3, [x28, #32]
    add w3, w3, #1
    call css_style_subtree
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w24, [x16, #20]
    b css_style_subtree.cloop

css_style_subtree.done:
// Unwind scoped custom properties added by this subtree (preserve :root/<html> vars!)
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne css_style_subtree.restore_ctx
    ldr w14, [x23, #4]    // cmp dword [r14 + NODE_TAG_ID], TAG_HTML
    cmp w14, #1
    b.eq css_style_subtree.restore_ctx
    ldr w0, [x28, #36]
    adrp x16, g_css_var_count
    ldr w15, [x16, :lo12:g_css_var_count]
    cmp w0, w15
    b.hs css_style_subtree.restore_ctx
    call css_vars_unwind

css_style_subtree.restore_ctx:
    ldr w8, [x28, #1088]
    adrp x16, g_css_cur_node
    str w8, [x16, :lo12:g_css_cur_node]
    ldr x8, [x28, #1096]
    adrp x16, g_css_cur_ext
    str x8, [x16, :lo12:g_css_cur_ext]
    ldr x8, [x28, #1104]
    adrp x16, g_css_cur_parent
    str x8, [x16, :lo12:g_css_cur_parent]
    ldr x8, [x28, #1112]
    adrp x16, g_css_cur_pext
    str x8, [x16, :lo12:g_css_cur_pext]
    add x28, x28, #1128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
css_style_subtree.depth_ret:
    return

// ============================================================================
// css_parse_external_sheet(rdi=doc_ptr, rsi=css_ptr, rdx=css_len) -> rax=0 ok, -1 err
// ============================================================================
css_parse_external_sheet:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    cbz x21, css_parse_external_sheet.ok
    cbz x22, css_parse_external_sheet.ok

    mov x0, x19    // lea rdi, [rbx + DOC_ARENA]
    mov x1, x21
    mov x2, x22
    call arena_strdup
    cbz x8, css_parse_external_sheet.fail

    ldr w3, [x19, #152]    // mov ecx, [rbx + DOC_EXT_CSS_COUNT]
    cbnz w3, css_parse_external_sheet.ext_keep
    adrp x16, g_layer_count
    str wzr, [x16, :lo12:g_layer_count]
    adrp x16, g_import_count
    str wzr, [x16, :lo12:g_import_count]
css_parse_external_sheet.ext_keep:
    mov w14, #127    // mov dword [rel g_cur_layer], CSS_LAYER_UNLAYERED
    adrp x16, g_cur_layer
    str w14, [x16, :lo12:g_cur_layer]
    mov w14, #16
    adrp x16, g_css_root_font_px
    str w14, [x16, :lo12:g_css_root_font_px]
    str w3, [x19, #96]    // mov [rbx + DOC_CSS_RULE_COUNT], ecx
    mov x0, x19
    mov x1, x8
    mov x2, x22
    call css_parse_stylesheet
    ldr w3, [x19, #96]    // mov ecx, [rbx + DOC_CSS_RULE_COUNT]
    str w3, [x19, #152]    // mov [rbx + DOC_EXT_CSS_COUNT], ecx
    adrp x16, g_layer_count
    ldr w8, [x16, :lo12:g_layer_count]
    adrp x16, g_ext_layer_count
    str w8, [x16, :lo12:g_ext_layer_count]
    adrp x16, g_import_count
    ldr w8, [x16, :lo12:g_import_count]
    adrp x16, g_ext_import_count
    str w8, [x16, :lo12:g_ext_import_count]
css_parse_external_sheet.ok:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
css_parse_external_sheet.fail:
    mov x8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// css_apply_document(rdi=doc_ptr)
// Allocates/zeroes demand-paged CssExt & CVar arenas, parses <style> and
// <link rel="...stylesheet..." href="data:text/css,...">, and cascades styles.
// ============================================================================
css_apply_document:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #24
    mov x19, x0

    call _css_ensure_ext
    cbz x8, css_apply_document.done
    call _css_ensure_vars
    call css_vars_reset

    adrp x16, g_css_keyframes
    str wzr, [x16, :lo12:g_css_keyframes]
    mov w14, #16
    adrp x16, g_css_root_font_px
    str w14, [x16, :lo12:g_css_root_font_px]
    adrp x16, g_fontface_url_len
    str wzr, [x16, :lo12:g_fontface_url_len]
    adrp x16, g_grid_area_cnt
    str wzr, [x16, :lo12:g_grid_area_cnt]
    adrp x16, g_content_esc_pos
    str wzr, [x16, :lo12:g_content_esc_pos]
    adrp x16, g_mask_url_pos
    str wzr, [x16, :lo12:g_mask_url_pos]
    mov w14, #-1
    adrp x16, g_css_cur_node
    str w14, [x16, :lo12:g_css_cur_node]
    adrp x16, g_css_cur_node_ptr
    str xzr, [x16, :lo12:g_css_cur_node_ptr]
    adrp x16, g_css_cur_ext
    str xzr, [x16, :lo12:g_css_cur_ext]
    adrp x16, g_css_rule_start
    str wzr, [x16, :lo12:g_css_rule_start]
    mov w14, #-1
    adrp x16, g_css_shadow_host
    str w14, [x16, :lo12:g_css_shadow_host]
    mov w14, #127    // mov dword [rel g_cur_layer], CSS_LAYER_UNLAYERED
    adrp x16, g_cur_layer
    str w14, [x16, :lo12:g_cur_layer]

// Zero only touched CssExt pages (min(node_count, CSS_EXT_MAX_NODES) * CE_SIZE)
    ldr w8, [x19, #32]    // mov eax, [rbx + DOC_NODE_COUNT]
    cmp w8, #32768    // cmp eax, CSS_EXT_MAX_NODES
    b.ls css_apply_document.ext_clr_cnt
    mov w8, #32768    // mov eax, CSS_EXT_MAX_NODES
css_apply_document.ext_clr_cnt:
    cbz w8, css_apply_document.ext_clr_done
    sxtw x1, w8
    mov x13, #368    // imul rsi, rsi, CE_SIZE
    mul x1, x1, x13
    adrp x16, g_css_ext_ptr
    ldr x0, [x16, :lo12:g_css_ext_ptr]
    call mem_zero
css_apply_document.ext_clr_done:

    ldr w8, [x19, #152]    // mov eax, [rbx + DOC_EXT_CSS_COUNT]
    str w8, [x19, #96]    // mov [rbx + DOC_CSS_RULE_COUNT], eax
    cbnz w8, css_apply_document.keep_ext_meta
    adrp x16, g_layer_count
    str wzr, [x16, :lo12:g_layer_count]
    adrp x16, g_import_count
    str wzr, [x16, :lo12:g_import_count]
    b css_apply_document.scan_start
css_apply_document.keep_ext_meta:
    adrp x16, g_ext_layer_count
    ldr w8, [x16, :lo12:g_ext_layer_count]
    adrp x16, g_layer_count
    str w8, [x16, :lo12:g_layer_count]
    adrp x16, g_ext_import_count
    ldr w8, [x16, :lo12:g_ext_import_count]
    adrp x16, g_import_count
    str w8, [x16, :lo12:g_import_count]

css_apply_document.scan_start:
    ldr w21, [x19, #32]    // mov r12d, [rbx + DOC_NODE_COUNT]
    cbz w21, css_apply_document.done

    mov w22, #0
css_apply_document.style_scan:
    cmp w22, w21
    b.hs css_apply_document.cascade
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    mov x3, x22
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne css_apply_document.style_next
    add x16, x8, x3    // mov edx, [rax + rcx + NODE_TAG_ID]
    ldr w2, [x16, #4]
    cmp w2, #4    // cmp edx, TAG_STYLE
    b.eq css_apply_document.chk_sh_style
    cmp w2, #43    // cmp edx, TAG_LINK
    b.eq css_apply_document.chk_sh_link
    b css_apply_document.style_next

css_apply_document.chk_sh_style:
    mov x0, x19
    mov w1, w22
    call _css_node_in_shadow
    cbnz w8, css_apply_document.style_next
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    mov x3, x22
    lsl x3, x3, #7
    b css_apply_document.do_style_tag

css_apply_document.chk_sh_link:
    mov x0, x19
    mov w1, w22
    call _css_node_in_shadow
    cbnz w8, css_apply_document.style_next
    b css_apply_document.do_link_data_css

css_apply_document.do_link_data_css:
    mov x0, x19
    mov w1, w22
    adrp x2, cs_attr_rel
    add x2, x2, :lo12:cs_attr_rel
    mov w3, #3
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, css_apply_document.style_next
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, cs_stylesheet
    add x2, x2, :lo12:cs_stylesheet
    mov w3, #10
    call str_find_substr_ci
    cmp x8, #0
    b.mi css_apply_document.style_next
    mov x0, x19
    mov w1, w22
    adrp x2, cs_attr_href
    add x2, x2, :lo12:cs_attr_href
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, css_apply_document.style_next
    ldr x14, [x28, #8]
    cmp x14, #14
    b.lo css_apply_document.style_next
    ldr x0, [x28]
    adrp x1, cs_data_css
    add x1, x1, :lo12:cs_data_css
    mov w2, #13
    call str_casecmp
    cbnz x8, css_apply_document.style_next
    ldr x23, [x28, #8]
    add x23, x23, #1
    mov x0, x19    // lea rdi, [rbx + DOC_ARENA]
    mov x1, x23
    call arena_alloc
    cbz x8, css_apply_document.style_next
    str x8, [x28, #-8]!
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    mov x2, x8
    mov x3, x23
    call data_uri_decode
    ldr x0, [x28], #8
    cmp x8, #0
    b.le css_apply_document.style_next
    mov x1, x0
    mov x2, x8
    mov x0, x19
    call css_parse_stylesheet
    b css_apply_document.style_next

css_apply_document.do_style_tag:
    add x16, x8, x3    // mov r14d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w23, [x16, #12]
css_apply_document.st_child:
    cmp w23, #0
    b.mi css_apply_document.style_next
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.ne css_apply_document.st_cnext
    mov x0, x19
    add x16, x8, x3    // mov rsi, [rax + rcx + NODE_TEXT_PTR]
    ldr x1, [x16, #24]
    add x16, x8, x3    // mov edx, [rax + rcx + NODE_TEXT_LEN]
    ldr w2, [x16, #32]
    call css_parse_stylesheet
css_apply_document.st_cnext:
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x16, x8, x3    // mov r14d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w23, [x16, #20]
    b css_apply_document.st_child
css_apply_document.style_next:
    add w22, w22, #1
    b css_apply_document.style_scan

css_apply_document.cascade:
    mov x0, x19
    mov w1, #0
    mov w2, #-1
    mov w3, #0    // depth = 0
    call css_style_subtree

css_apply_document.done:
    add x28, x28, #24
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: _css_node_in_shadow(rdi=doc, esi=node_idx) -> eax=1 if inside ShadowRoot, 0 else
// Fast 1-check exit when page uses no Shadow DOM.
// ============================================================================
_css_node_in_shadow:
    // cmp qword [rdi + DOC_SHADOW_HOST_PTR], 0
    ldr x14, [x0, #144]
    cbz x14, _css_node_in_shadow.no
    ldr x4, [x0, #24]    // mov r8, [rdi + DOC_NODES_PTR]
    mov w3, w1
    mov w2, #128
_css_node_in_shadow.walk:
    cmp w3, #0
    b.mi _css_node_in_shadow.no
    cbz w2, _css_node_in_shadow.no
    stp x3, x0, [x28, #-16]!
    stp x4, x2, [x28, #-16]!
    mov w1, w3
    call dom_get_shadow_host
    ldp x4, x2, [x28], #16
    ldp x3, x0, [x28], #16
    cmp w8, #0
    b.pl _css_node_in_shadow.yes
    sxtw x8, w3
    lsl x8, x8, #7
    add x16, x4, x8    // mov ecx, [r8 + rax + NODE_PARENT]
    ldr w3, [x16, #8]
    sub w2, w2, #1
    b _css_node_in_shadow.walk
_css_node_in_shadow.yes:
    mov w8, #1
    return
_css_node_in_shadow.no:
    mov w8, #0
    return

// ============================================================================
// Internal: _css_parse_shadow_styles(rdi=doc, esi=node_idx)
// Recursively parses all <style> elements inside a ShadowRoot subtree.
// ============================================================================
_css_parse_shadow_styles:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    cmp w21, #0
    b.mi _css_parse_shadow_styles.done
    ldr w15, [x19, #32]    // cmp r12d, [rbx + DOC_NODE_COUNT]
    cmp w21, w15
    b.hs _css_parse_shadow_styles.done

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne _css_parse_shadow_styles.walk_ch
    add x16, x8, x3    // cmp dword [rax + rcx + NODE_TAG_ID], TAG_STYLE
    ldr w14, [x16, #4]
    cmp w14, #4
    b.ne _css_parse_shadow_styles.walk_ch

    add x16, x8, x3    // mov r13d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w22, [x16, #12]
_css_parse_shadow_styles.st_l:
    cmp w22, #0
    b.mi _css_parse_shadow_styles.done
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.ne _css_parse_shadow_styles.st_n
    mov x0, x19
    add x16, x8, x3    // mov rsi, [rax + rcx + NODE_TEXT_PTR]
    ldr x1, [x16, #24]
    add x16, x8, x3    // mov edx, [rax + rcx + NODE_TEXT_LEN]
    ldr w2, [x16, #32]
    call css_parse_stylesheet
_css_parse_shadow_styles.st_n:
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    add x16, x8, x3    // mov r13d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w22, [x16, #20]
    b _css_parse_shadow_styles.st_l

_css_parse_shadow_styles.walk_ch:
    add x16, x8, x3    // mov r13d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w22, [x16, #12]
_css_parse_shadow_styles.ch_l:
    cmp w22, #0
    b.mi _css_parse_shadow_styles.done
    mov x0, x19
    mov w1, w22
    call _css_parse_shadow_styles
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    add x16, x8, x3    // mov r13d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w22, [x16, #20]
    b _css_parse_shadow_styles.ch_l
_css_parse_shadow_styles.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _css_style_shadow_root(rdi=doc, esi=host_idx, edx=sr_idx, ecx=depth)
// Parses shadow-scoped <style> rules, applies :host / :host(...) rules to host,
// cascades shadow root subtree with scoped rules, then restores outer rule set.
// ============================================================================
_css_style_shadow_root:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp+0]=saved_rc, [rsp+4]=saved_rstart, [rsp+8]=saved_shost, [rsp+12]=depth
// [rsp+16]=host_node_ptr, [rsp+24]=new_rc
    sub x28, x28, #40
    mov x19, x0
    mov w21, w1    // host_idx
    mov w22, w2    // sr_idx
    str w3, [x28, #12]

    ldr w8, [x19, #96]    // mov eax, [rbx + DOC_CSS_RULE_COUNT]
    str w8, [x28]    // saved_rc
    adrp x16, g_css_rule_start
    ldr w3, [x16, :lo12:g_css_rule_start]
    str w3, [x28, #4]
    adrp x16, g_css_shadow_host
    ldr w2, [x16, :lo12:g_css_shadow_host]
    str w2, [x28, #8]

    adrp x16, g_css_rule_start
    str w8, [x16, :lo12:g_css_rule_start]
    adrp x16, g_css_shadow_host
    str w21, [x16, :lo12:g_css_shadow_host]

// 1. Parse all <style> elements inside the shadow root
    mov x0, x19
    mov w1, w22
    call _css_parse_shadow_styles

// 2. Apply any matching :host / :host(...) shadow rules to the host element
    ldr w8, [x19, #96]    // mov eax, [rbx + DOC_CSS_RULE_COUNT]
    str w8, [x28, #24]
    ldr w15, [x28]
    cmp w8, w15
    b.ls _css_style_shadow_root.cascade_sr

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x23, x8, x3
    str x23, [x28, #16]
    adrp x16, g_css_cur_node
    str w21, [x16, :lo12:g_css_cur_node]
    adrp x16, g_css_cur_node_ptr
    str x23, [x16, :lo12:g_css_cur_node_ptr]
    mov w0, w21
    call css_get_ext
    adrp x16, g_css_cur_ext
    str x8, [x16, :lo12:g_css_cur_ext]

    ldr w24, [x28]    // rule_idx = saved_rc
_css_style_shadow_root.host_loop:
    ldr w15, [x28, #24]
    cmp w24, w15
    b.hs _css_style_shadow_root.host_fin
    ldr x8, [x19, #88]    // mov rax, [rbx + DOC_CSS_RULES_PTR]
    mov x13, #96    // imul rcx, r15, RULE_SIZE
    mul x3, x24, x13
    add x4, x8, x3
// Quick skip if selector doesn't contain ':' (cannot be :host)
    str x4, [x28, #-8]!
    mov x0, x19
    mov w1, w21
    ldr x2, [x4]    // mov rdx, [r8 + RULE_SEL_PTR]
    ldr w3, [x4, #8]    // mov ecx, [r8 + RULE_SEL_LEN]
    call css_selector_matches
    ldr x4, [x28], #8
    cbz w8, _css_style_shadow_root.host_next
// Apply custom properties (--*), normal declarations, and !important
    str x4, [x28, #-8]!
    mov x0, x23
    ldr x1, [x4, #16]    // mov rsi, [r8 + RULE_DECL_PTR]
    ldr w2, [x4, #24]    // mov edx, [r8 + RULE_DECL_LEN]
    mov w3, #3
    call css_apply_decls_mode
    ldr x4, [x28]
    mov x0, x23
    ldr x1, [x4, #16]    // mov rsi, [r8 + RULE_DECL_PTR]
    ldr w2, [x4, #24]    // mov edx, [r8 + RULE_DECL_LEN]
    mov w3, #0
    call css_apply_decls_mode
    ldr x4, [x28], #8
    ldr w14, [x4, #52]    // test dword [r8 + RULE_FLAGS], RFLAG_HAS_IMP
    tst w14, #0x1
    b.eq _css_style_shadow_root.host_next
    mov x0, x23
    ldr x1, [x4, #16]    // mov rsi, [r8 + RULE_DECL_PTR]
    ldr w2, [x4, #24]    // mov edx, [r8 + RULE_DECL_LEN]
    mov w3, #1
    call css_apply_decls_mode
_css_style_shadow_root.host_next:
    add w24, w24, #1
    b _css_style_shadow_root.host_loop

_css_style_shadow_root.host_fin:
    // cmp byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x23, #56]
    cbnz w14, _css_style_shadow_root.cascade_sr
    ldr w14, [x23, #36]    // or dword [r14 + NODE_FLAGS], NFLAG_HIDDEN
    orr w14, w14, #0x1
    str w14, [x23, #36]

_css_style_shadow_root.cascade_sr:
// 3. Style shadow root subtree with shadow-scoped rules & host inheritance
    mov x0, x19
    mov w1, w22
    mov w2, w21    // inherit from shadow host!
    ldr w3, [x28, #12]
    add w3, w3, #1
    call css_style_subtree

// 4. Restore outer document stylesheet state
    ldr w8, [x28]
    str w8, [x19, #96]    // mov [rbx + DOC_CSS_RULE_COUNT], eax
    ldr w8, [x28, #4]
    adrp x16, g_css_rule_start
    str w8, [x16, :lo12:g_css_rule_start]
    ldr w8, [x28, #8]
    adrp x16, g_css_shadow_host
    str w8, [x16, :lo12:g_css_shadow_host]

    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

