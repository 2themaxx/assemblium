; src/dom/css.asm - Pure x86-64 CSS Parser, Specificity Cascade & Style Engine
; Zero libc, zero external libraries.

%include "syscall.inc"
%include "abi.inc"

extern dom_get_attr, dom_tag_from_name, dom_node_matches_simple, data_uri_decode
extern arena_strdup, arena_alloc, mem_copy, mem_zero
extern str_casecmp, str_eq_ci, str_find_substr_ci, dec_to_i64, hex_to_u64

; Reserved slot in DomDoc (bytes 136..255) tracking external stylesheet rules
%define DOC_EXT_CSS_COUNT   136

; CssRule struct (96 bytes each, stored in DOC_CSS_RULES_PTR)
%define RULE_SEL_PTR        0
%define RULE_SEL_LEN        8
%define RULE_SPEC           12
%define RULE_DECL_PTR       16
%define RULE_DECL_LEN       24
%define RULE_ORDER          28
%define RULE_PSEUDO         32      ; dword: 0=none, 1=::before, 2=::after
%define RULE_SIZE           96

; CSS2.1/CSS3 Extended per-node properties (256 bytes each in .bss, shift by 8)
%define CSS_EXT_MAX_NODES   4096
%define CE_WIDTH            0       ; dword (>0 = px, 0 = auto, <0 = -(pct*100))
%define CE_HEIGHT           4       ; dword (>0 = px, 0 = auto)
%define CE_BORDER_W         8       ; dword (uniform border width legacy)
%define CE_Z_INDEX          12      ; dword (signed)
%define CE_SHADOW_X         16      ; dword (signed)
%define CE_SHADOW_Y         20      ; dword (signed)
%define CE_SHADOW_BLUR      24      ; dword
%define CE_SHADOW_COL       28      ; dword (ARGB)
%define CE_TX               32      ; dword (signed)
%define CE_TY               36      ; dword (signed)
%define CE_BEFORE_PTR       40      ; qword
%define CE_BEFORE_LEN       48      ; dword
%define CE_AFTER_LEN        52      ; dword
%define CE_AFTER_PTR        56      ; qword
; CSS2.1 extensions (64..255)
%define CE_TOP              64      ; dword (signed px)
%define CE_LEFT             68      ; dword (signed px)
%define CE_RIGHT            72      ; dword (signed px)
%define CE_BOTTOM           76      ; dword (signed px)
%define CE_POS_MASK         80      ; dword (CEPM_* flags)
%define CE_MIN_W            84      ; dword (px)
%define CE_MAX_W            88      ; dword (px, 0=none)
%define CE_MIN_H            92      ; dword (px)
%define CE_MAX_H            96      ; dword (px, 0=none)
%define CE_FONT_SIZE        100     ; dword (px, default 16, inherited)
%define CE_LINE_HEIGHT      104     ; dword (px, 0=auto, inherited)
%define CE_BT_W             108     ; dword (border-top-width px)
%define CE_BR_W             112     ; dword (border-right-width px)
%define CE_BB_W             116     ; dword (border-bottom-width px)
%define CE_BL_W             120     ; dword (border-left-width px)
%define CE_BT_COL           124     ; dword (border-top-color ARGB)
%define CE_BR_COL           128     ; dword (border-right-color ARGB)
%define CE_BB_COL           132     ; dword (border-bottom-color ARGB)
%define CE_BL_COL           136     ; dword (border-left-color ARGB)
%define CE_BDR_STYLE_MASK   140     ; dword (bits 0..3=T/R/B/L solid, 4..7=T/R/B/L style set, 8..11=T/R/B/L col set)
%define CE_BG_URL_PTR       144     ; qword (url(...) string)
%define CE_BG_URL_LEN       152     ; dword
%define CE_BG_POS_X         156     ; dword (signed px)
%define CE_BG_POS_Y         160     ; dword (signed px)
; Styled ::before / ::after mini-boxes
%define CE_BEF_BT_W         164     ; dword
%define CE_BEF_BR_W         168     ; dword
%define CE_BEF_BB_W         172     ; dword
%define CE_BEF_BL_W         176     ; dword
%define CE_BEF_BT_COL       180     ; dword
%define CE_BEF_BR_COL       184     ; dword
%define CE_BEF_BB_COL       188     ; dword
%define CE_BEF_BL_COL       192     ; dword
%define CE_BEF_BG           196     ; dword
%define CE_BEF_H            200     ; dword
%define CE_AFT_BT_W         204     ; dword
%define CE_AFT_BR_W         208     ; dword
%define CE_AFT_BB_W         212     ; dword
%define CE_AFT_BL_W         216     ; dword
%define CE_AFT_BT_COL       220     ; dword
%define CE_AFT_BR_COL       224     ; dword
%define CE_AFT_BB_COL       228     ; dword
%define CE_AFT_BL_COL       232     ; dword
%define CE_AFT_BG           236     ; dword
%define CE_AFT_H            240     ; dword
%define CE_SIZE             256

; CE_POS_MASK bits
%define CEPM_TOP            0x00000001
%define CEPM_LEFT           0x00000002
%define CEPM_RIGHT          0x00000004
%define CEPM_BOTTOM         0x00000008
%define CEPM_MARGIN_AUTO    0x00000010
%define CEPM_HEIGHT_ZERO    0x00000020
%define CEPM_VIS_HIDDEN     0x00000040
%define CEPM_LIST_NONE      0x00000080
%define CEPM_BG_FIXED       0x00000100
%define CEPM_BG_NOREPEAT    0x00000200
%define CEPM_BEF_BOX        0x00000400
%define CEPM_AFT_BOX        0x00000800
%define CEPM_WS_PRE         0x00001000
%define CEPM_WS_NOWRAP      0x00002000
%define CEPM_WIDTH_ZERO     0x00004000
%define CEPM_MT_SET         0x00008000
%define CEPM_MB_SET         0x00010000
%define CEPM_PT_SET         0x00020000
%define CEPM_PB_SET         0x00040000
%define CEPM_PL_SET         0x00080000
%define CEPM_PR_SET         0x00100000
%define CEPM_LH_SET         0x00200000
%define CEPM_FS_SET         0x00400000

; CSS Custom Properties (--var: val), up to 32 entries * 128 bytes
%define CSS_MAX_VARS        32
%define CVAR_NAME_LEN       0       ; dword
%define CVAR_VAL_LEN        4       ; dword
%define CVAR_NAME           8       ; 32 bytes
%define CVAR_VAL            40      ; 88 bytes
%define CVAR_SIZE           128

section .bss
align 8
g_css_ext:          resb (CSS_EXT_MAX_NODES * CE_SIZE)
g_css_vars:         resb (CSS_MAX_VARS * CVAR_SIZE)
g_css_var_count:    resd 1
g_css_parse_depth:  resd 1
g_css_cur_node:     resd 1
g_css_cur_ext:      resq 1
g_css_cur_parent:   resq 1
g_css_cur_pext:     resq 1
g_css_vp_width:     resd 1
g_css_keyframes:    resd 1
g_fontface_url_len: resd 1
g_fontface_url:     resb 512

section .rodata

; Attribute names
cs_attr_style:      db "style", 0
cs_attr_bgcolor:    db "bgcolor", 0
cs_attr_align:      db "align", 0
cs_attr_type:       db "type", 0
cs_attr_hidden:     db "hidden", 0
cs_val_hidden:      db "hidden", 0
cs_val_submit:      db "submit", 0
cs_val_button:      db "button", 0
cs_attr_rel:        db "rel", 0
cs_attr_href:       db "href", 0
cs_stylesheet:      db "stylesheet", 0
cs_data_css:        db "data:text/css", 0

; CSS property names
cp_color:           db "color", 0
cp_bg:              db "background", 0
cp_bg_color:        db "background-color", 0
cp_bg_image:        db "background-image", 0
cp_bg_pos:          db "background-position", 0
cp_bg_repeat:       db "background-repeat", 0
cp_bg_attach:       db "background-attachment", 0
cp_display:         db "display", 0
cp_margin:          db "margin", 0
cp_m_top:           db "margin-top", 0
cp_m_bot:           db "margin-bottom", 0
cp_m_left:          db "margin-left", 0
cp_m_right:         db "margin-right", 0
cp_padding:         db "padding", 0
cp_p_top:           db "padding-top", 0
cp_p_bot:           db "padding-bottom", 0
cp_p_left:          db "padding-left", 0
cp_p_right:         db "padding-right", 0
cp_font:            db "font", 0
cp_font_size:       db "font-size", 0
cp_line_height:     db "line-height", 0
cp_font_weight:     db "font-weight", 0
cp_font_style:      db "font-style", 0
cp_text_align:      db "text-align", 0
cp_border:          db "border", 0
cp_border_top:      db "border-top", 0
cp_border_right:    db "border-right", 0
cp_border_bot:      db "border-bottom", 0
cp_border_left:     db "border-left", 0
cp_border_col:      db "border-color", 0
cp_border_tc:       db "border-top-color", 0
cp_border_rc:       db "border-right-color", 0
cp_border_bc:       db "border-bottom-color", 0
cp_border_lc:       db "border-left-color", 0
cp_border_style:    db "border-style", 0
cp_border_ts:       db "border-top-style", 0
cp_border_rs:       db "border-right-style", 0
cp_border_bs:       db "border-bottom-style", 0
cp_border_ls:       db "border-left-style", 0
cp_border_tw:       db "border-top-width", 0
cp_border_rw:       db "border-right-width", 0
cp_border_bw:       db "border-bottom-width", 0
cp_border_lw:       db "border-left-width", 0
cp_border_rad:      db "border-radius", 0
cp_text_dec:        db "text-decoration", 0
cp_flex_dir:        db "flex-direction", 0
cp_just_cont:       db "justify-content", 0
cp_align_items:     db "align-items", 0
cp_flex_wrap:       db "flex-wrap", 0
cp_flex_grow:       db "flex-grow", 0
cp_flex:            db "flex", 0
cp_gap:             db "gap", 0
cp_col_gap:         db "column-gap", 0
cp_row_gap:         db "row-gap", 0
cp_grid_cols:       db "grid-template-columns", 0
cp_position:        db "position", 0
cp_top:             db "top", 0
cp_left:            db "left", 0
cp_right:           db "right", 0
cp_bottom:          db "bottom", 0
cp_width:           db "width", 0
cp_min_width:       db "min-width", 0
cp_max_width:       db "max-width", 0
cp_height:          db "height", 0
cp_min_height:      db "min-height", 0
cp_max_height:      db "max-height", 0
cp_overflow:        db "overflow", 0
cp_visibility:      db "visibility", 0
cp_white_space:     db "white-space", 0
cp_list_style:      db "list-style", 0
cp_list_style_type: db "list-style-type", 0
cp_border_w:        db "border-width", 0
cp_z_index:         db "z-index", 0
cp_opacity:         db "opacity", 0
cp_box_shadow:      db "box-shadow", 0
cp_box_sizing:      db "box-sizing", 0
cp_transform:       db "transform", 0
cp_float:           db "float", 0
cp_clear:           db "clear", 0
cp_content:         db "content", 0

; CSS3 keywords & at-rules
cv_border_box:      db "border-box", 0
cv_content_box:     db "content-box", 0
cv_both:            db "both", 0
cv_calc_lp:         db "calc(", 0
cv_var_lp:          db "var(", 0
cv_translate_lp:    db "translate(", 0
cv_translatex_lp:   db "translatex(", 0
cv_translatey_lp:   db "translatey(", 0
cv_at_media:        db "@media", 0
cv_at_fontface:     db "@font-face", 0
cv_at_keyframes:    db "@keyframes", 0
cv_max_width_c:     db "max-width", 0
cv_min_width_c:     db "min-width", 0
cv_prefers_cs:      db "prefers-color-scheme", 0
cv_dark:            db "dark", 0
cv_light:           db "light", 0
cv_print:           db "print", 0
cv_url_lp:          db "url(", 0
cv_root:            db ":root", 0
cv_before2:         db "::before", 0
cv_before1:         db ":before", 0
cv_after2:          db "::after", 0
cv_after1:          db ":after", 0

; CSS keyword values
cv_none:            db "none", 0
cv_block:           db "block", 0
cv_inline:          db "inline", 0
cv_inline_block:    db "inline-block", 0
cv_flex:            db "flex", 0
cv_inline_flex:     db "inline-flex", 0
cv_grid:            db "grid", 0
cv_inline_grid:     db "inline-grid", 0
cv_repeat_lp:       db "repeat(", 0
cv_fixed:           db "fixed", 0
cv_sticky:          db "sticky", 0
cv_static:          db "static", 0
cv_relative:        db "relative", 0
cv_absolute:        db "absolute", 0
cv_row:             db "row", 0
cv_column:          db "column", 0
cv_flex_start:      db "flex-start", 0
cv_start:           db "start", 0
cv_flex_end:        db "flex-end", 0
cv_end:             db "end", 0
cv_space_between:   db "space-between", 0
cv_space_around:    db "space-around", 0
cv_space_evenly:    db "space-evenly", 0
cv_stretch:         db "stretch", 0
cv_wrap:            db "wrap", 0
cv_nowrap:          db "nowrap", 0
cv_bold:            db "bold", 0
cv_bolder:          db "bolder", 0
cv_normal:          db "normal", 0
cv_italic:          db "italic", 0
cv_oblique:         db "oblique", 0
cv_left:            db "left", 0
cv_center:          db "center", 0
cv_right:           db "right", 0
cv_underline:       db "underline", 0
cv_important:       db "!important", 0
cv_rgb:             db "rgb(", 0
cv_rgba:            db "rgba(", 0
cv_em:              db "em", 0
cv_ex:              db "ex", 0
cv_rem:             db "rem", 0
cv_px:              db "px", 0
cv_pt:              db "pt", 0
cv_mm:              db "mm", 0
cv_cm:              db "cm", 0
cv_in:              db "in", 0
cv_table:           db "table", 0
cv_table_row:       db "table-row", 0
cv_table_cell:      db "table-cell", 0
cv_list_item:       db "list-item", 0
cv_auto:            db "auto", 0
cv_inherit:         db "inherit", 0
cv_hidden:          db "hidden", 0
cv_visible:         db "visible", 0
cv_pre:             db "pre", 0
cv_solid:           db "solid", 0
cv_dashed:          db "dashed", 0
cv_dotted:          db "dotted", 0
cv_double:          db "double", 0
cv_thin:            db "thin", 0
cv_medium:          db "medium", 0
cv_thick:           db "thick", 0
cv_no_repeat:       db "no-repeat", 0
cv_imp_word:        db "important", 0
cv_ps_link:         db "link", 0
cv_ps_fchild:       db "first-child", 0
cv_ps_root:         db "root", 0

; Named colors
cn_black:           db "black", 0
cn_white:           db "white", 0
cn_red:             db "red", 0
cn_green:           db "green", 0
cn_blue:            db "blue", 0
cn_yellow:          db "yellow", 0
cn_cyan:            db "cyan", 0
cn_magenta:         db "magenta", 0
cn_gray:            db "gray", 0
cn_grey:            db "grey", 0
cn_lightgray:       db "lightgray", 0
cn_lightgrey:       db "lightgrey", 0
cn_darkgray:        db "darkgray", 0
cn_darkgrey:        db "darkgrey", 0
cn_orange:          db "orange", 0
cn_purple:          db "purple", 0
cn_pink:            db "pink", 0
cn_brown:           db "brown", 0
cn_navy:            db "navy", 0
cn_teal:            db "teal", 0
cn_olive:           db "olive", 0
cn_maroon:          db "maroon", 0
cn_silver:          db "silver", 0
cn_gold:            db "gold", 0
cn_indigo:          db "indigo", 0
cn_coral:           db "coral", 0
cn_crimson:         db "crimson", 0
cn_aqua:            db "aqua", 0
cn_lime:            db "lime", 0
cn_fuchsia:         db "fuchsia", 0
cn_transparent:     db "transparent", 0

; Color table entry (16 bytes): {qword name_ptr, dword argb, dword name_len}
align 8
named_colors:
    dq cn_black
    dd 0xFF000000, 5
    dq cn_white
    dd 0xFFFFFFFF, 5
    dq cn_red
    dd 0xFFFF0000, 3
    dq cn_green
    dd 0xFF008000, 5
    dq cn_blue
    dd 0xFF0000FF, 4
    dq cn_yellow
    dd 0xFFFFFF00, 6
    dq cn_cyan
    dd 0xFF00FFFF, 4
    dq cn_magenta
    dd 0xFFFF00FF, 7
    dq cn_gray
    dd 0xFF808080, 4
    dq cn_grey
    dd 0xFF808080, 4
    dq cn_lightgray
    dd 0xFFD3D3D3, 9
    dq cn_lightgrey
    dd 0xFFD3D3D3, 9
    dq cn_darkgray
    dd 0xFFA9A9A9, 8
    dq cn_darkgrey
    dd 0xFFA9A9A9, 8
    dq cn_orange
    dd 0xFFFFA500, 6
    dq cn_purple
    dd 0xFF800080, 6
    dq cn_pink
    dd 0xFFFFC0CB, 4
    dq cn_brown
    dd 0xFFA52A2A, 5
    dq cn_navy
    dd 0xFF000080, 4
    dq cn_teal
    dd 0xFF008080, 4
    dq cn_olive
    dd 0xFF808000, 5
    dq cn_maroon
    dd 0xFF800000, 6
    dq cn_silver
    dd 0xFFC0C0C0, 6
    dq cn_gold
    dd 0xFFFFD700, 4
    dq cn_indigo
    dd 0xFF4B0082, 6
    dq cn_coral
    dd 0xFFFF7F50, 5
    dq cn_crimson
    dd 0xFFDC143C, 7
    dq cn_aqua
    dd 0xFF00FFFF, 4
    dq cn_lime
    dd 0xFF00FF00, 4
    dq cn_fuchsia
    dd 0xFFFF00FF, 7
    dq cn_transparent
    dd 0x00000000, 11
%define NAMED_COLOR_COUNT 31

section .text

global css_apply_document, css_parse_inline_prop, css_parse_color, css_parse_external_sheet
global css_get_ext, css_get_fontface_url

; ============================================================================
; css_get_ext(edi=node_idx) -> rax = CssExt* (or 0 if out of range)
; ============================================================================
css_get_ext:
    test edi, edi
    js .null
    cmp edi, CSS_EXT_MAX_NODES
    jae .null
    movsxd rax, edi
    shl rax, 8                  ; * CE_SIZE (256)
    lea rcx, [rel g_css_ext]
    add rax, rcx
    ret
.null:
    xor eax, eax
    ret

; ============================================================================
; css_get_fontface_url(rdi=out_ptr, rsi=out_len) -> eax = length (0 if none)
; ============================================================================
css_get_fontface_url:
    mov eax, [rel g_fontface_url_len]
    test eax, eax
    jle .none
    test rdi, rdi
    jz .ret_len
    cmp rsi, 2
    jb .none
    dec rsi                     ; leave room for NUL
    mov ecx, eax
    cmp rcx, rsi
    jbe .cp
    mov ecx, esi
.cp:
    push rcx
    push rdi
    lea rsi, [rel g_fontface_url]
    mov edx, ecx
    call mem_copy
    pop rdi
    pop rcx
    mov byte [rdi + rcx], 0
    mov eax, ecx
    ret
.ret_len:
    ret
.none:
    xor eax, eax
    ret

; ============================================================================
; Internal: css_set_var(rdi=name, rsi=name_len, rdx=val, rcx=val_len)
; Stores or updates a CSS custom property (--foo: bar) in g_css_vars[32].
; ============================================================================
css_set_var:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi                ; name
    mov r13, rsi                ; name_len
    mov r14, rdx                ; val
    mov r15, rcx                ; val_len
    cmp r13, 31
    jbe .nl_ok
    mov r13, 31
.nl_ok:
    cmp r15, 87
    jbe .vl_ok
    mov r15, 87
.vl_ok:
    ; Search existing vars for update
    xor ebx, ebx
    mov r8d, [rel g_css_var_count]
.find_loop:
    cmp ebx, r8d
    jae .add_new
    imul rax, rbx, CVAR_SIZE
    lea r9, [rel g_css_vars]
    add r9, rax
    cmp [r9 + CVAR_NAME_LEN], r13d
    jne .f_next
    push r8
    push r9
    mov rdi, r12
    mov rsi, r13
    lea rdx, [r9 + CVAR_NAME]
    mov rcx, r13
    call str_eq_ci
    pop r9
    pop r8
    test eax, eax
    jnz .store_at_r9
.f_next:
    inc ebx
    jmp .find_loop
.add_new:
    cmp r8d, CSS_MAX_VARS
    jae .done
    imul rax, r8, CVAR_SIZE
    lea r9, [rel g_css_vars]
    add r9, rax
    inc dword [rel g_css_var_count]
.store_at_r9:
    mov [r9 + CVAR_NAME_LEN], r13d
    mov [r9 + CVAR_VAL_LEN], r15d
    push r9
    lea rdi, [r9 + CVAR_NAME]
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    pop r9
    lea rdi, [r9 + CVAR_VAL]
    mov rsi, r14
    mov rdx, r15
    call mem_copy
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_lookup_var(rdi=name, rsi=name_len, rdx=out_val_ptr) -> eax = val_len (-1 miss)
; ============================================================================
css_lookup_var:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    xor ebx, ebx
.loop:
    cmp ebx, [rel g_css_var_count]
    jae .miss
    imul rax, rbx, CVAR_SIZE
    lea r9, [rel g_css_vars]
    add r9, rax
    cmp [r9 + CVAR_NAME_LEN], r13d
    jne .next
    push r9
    mov rdi, r12
    mov rsi, r13
    lea rdx, [r9 + CVAR_NAME]
    mov rcx, r13
    call str_eq_ci
    pop r9
    test eax, eax
    jnz .hit
.next:
    inc ebx
    jmp .loop
.hit:
    lea rax, [r9 + CVAR_VAL]
    mov [r14], rax
    mov eax, [r9 + CVAR_VAL_LEN]
    jmp .ret
.miss:
    mov eax, -1
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_expand_vars(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax = out_len
; Expands any var(--name[, fallback]) occurrences into dst.
; ============================================================================
css_expand_vars:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp]=dst_cap, [rsp+8]=tmp_val_ptr
    mov r12, rdi                ; src
    mov r13, rsi                ; src_len
    mov r14, rdx                ; dst
    mov [rsp + 0], rcx          ; dst_cap
    xor r15, r15                ; out_len = 0
    xor rbx, rbx                ; i = 0

.loop:
    cmp rbx, r13
    jae .done
    ; Check for "var(" (4 chars remaining)
    lea rax, [rbx + 4]
    cmp rax, r13
    ja .copy_byte
    lea rdi, [r12 + rbx]
    lea rsi, [rel cv_var_lp]
    mov edx, 4
    call str_casecmp
    test rax, rax
    jnz .copy_byte

    ; Find matching ')'
    lea r8, [rbx + 4]           ; inner_start
    mov r9, r8
.find_rp:
    cmp r9, r13
    jae .copy_byte
    cmp byte [r12 + r9], ')'
    je .got_rp
    inc r9
    jmp .find_rp
.got_rp:
    ; Split inner [r8..r9) on optional ',' for fallback
    mov r10, r8
.find_cm:
    cmp r10, r9
    jae .no_fb
    cmp byte [r12 + r10], ','
    je .has_fb
    inc r10
    jmp .find_cm
.has_fb:
    ; var name = trim([r8..r10)), fallback = trim([r10+1..r9))
    push r9
    push r10
    lea rdi, [r12 + r8]
    mov rsi, r10
    sub rsi, r8
    call trim_ws
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 8 + 16]
    call css_lookup_var
    pop r10
    pop r9
    test eax, eax
    jns .emit_var
    ; Use fallback
    lea rdi, [r12 + r10 + 1]
    mov rsi, r9
    sub rsi, r10
    dec rsi
    push r9
    call trim_ws
    pop r9
    mov [rsp + 8], rax
    mov eax, edx
    jmp .emit_var
.no_fb:
    push r9
    lea rdi, [r12 + r8]
    mov rsi, r9
    sub rsi, r8
    call trim_ws
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 8 + 8]
    call css_lookup_var
    pop r9
    test eax, eax
    js .skip_var

.emit_var:
    ; Copy eax bytes from [rsp+8] into dst + r15
    mov rcx, [rsp + 0]
    sub rcx, r15
    cmp rax, rcx
    jbe .ev_ok
    mov rax, rcx
.ev_ok:
    test rax, rax
    jz .skip_var
    push r9
    push rax
    lea rdi, [r14 + r15]
    mov rsi, [rsp + 8 + 16]
    mov rdx, rax
    call mem_copy
    pop rax
    pop r9
    add r15, rax
.skip_var:
    lea rbx, [r9 + 1]
    jmp .loop

.copy_byte:
    cmp r15, [rsp + 0]
    jae .cb_inc
    mov al, [r12 + rbx]
    mov [r14 + r15], al
    inc r15
.cb_inc:
    inc rbx
    jmp .loop

.done:
    mov rax, r15
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: trim_ws(rdi=ptr, rsi=len) -> rax=new_ptr, rdx=new_len
; ============================================================================
trim_ws:
.l:
    test rsi, rsi
    jz .done
    cmp byte [rdi], ' '
    ja .r
    inc rdi
    dec rsi
    jmp .l
.r:
    test rsi, rsi
    jz .done
    cmp byte [rdi + rsi - 1], ' '
    ja .done
    dec rsi
    jmp .r
.done:
    mov rax, rdi
    mov rdx, rsi
    ret

; ============================================================================
; Internal: strip_important_strict(rdi=ptr, rsi=len) -> rax=ptr, rdx=new_len, ecx=status
; status: 0=normal, 1=!important, -1=INVALID (e.g. "! error" -> reject decl!)
; ============================================================================
strip_important_strict:
    push rbx
    push r12
    push r13
    call trim_ws
    mov r12, rax
    mov r13, rdx
    xor rbx, rbx                ; scan for '!' outside quotes/parens
    xor r8d, r8d                ; quote char (0=none)
    xor r9d, r9d                ; paren depth
.scan:
    cmp rbx, r13
    jae .no_bang
    movzx eax, byte [r12 + rbx]
    test r8d, r8d
    jnz .in_q
    cmp al, '"'
    je .set_q
    cmp al, "'"
    je .set_q
    cmp al, '('
    je .inc_p
    cmp al, ')'
    je .dec_p
    test r9d, r9d
    jnz .next
    cmp al, '!'
    je .got_bang
    jmp .next
.set_q:
    mov r8d, eax
    jmp .next
.in_q:
    cmp eax, r8d
    jne .next
    xor r8d, r8d
    jmp .next
.inc_p:
    inc r9d
    jmp .next
.dec_p:
    test r9d, r9d
    jz .next
    dec r9d
.next:
    inc rbx
    jmp .scan

.got_bang:
    ; Remainder after '!' must trim to exact "important" (CI), else INVALID!
    lea rdi, [r12 + rbx + 1]
    mov rsi, r13
    sub rsi, rbx
    dec rsi
    call trim_ws
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rel cv_imp_word]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jz .invalid
    ; Trim prefix [0..rbx)
    mov rdi, r12
    mov rsi, rbx
    call trim_ws
    mov ecx, 1
    jmp .ret

.no_bang:
    mov rax, r12
    mov rdx, r13
    xor ecx, ecx
    jmp .ret

.invalid:
    mov rax, r12
    xor edx, edx
    mov ecx, -1
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: strip_important(rdi=ptr, rsi=len) -> rax=ptr, rdx=new_len
; ============================================================================
strip_important:
    call strip_important_strict
    ret

; ============================================================================
; Internal: hex_nibble(al=ch) -> eax = 0..15 or -1
; ============================================================================
hex_nibble:
    cmp al, '0'
    jb .bad
    cmp al, '9'
    jbe .dig
    cmp al, 'a'
    jb .up
    cmp al, 'f'
    ja .bad
    movzx eax, al
    sub eax, 'a' - 10
    ret
.up:
    cmp al, 'A'
    jb .bad
    cmp al, 'F'
    ja .bad
    movzx eax, al
    sub eax, 'A' - 10
    ret
.dig:
    movzx eax, al
    sub eax, '0'
    ret
.bad:
    mov eax, -1
    ret

; ============================================================================
; css_parse_color(rdi=str_ptr, rsi=str_len, rdx=out_argb_ptr) -> rax = 1 ok, 0 fail
; Supports #rgb, #rrggbb, #rrggbbaa, rgb(r,g,b), rgba(r,g,b,a), named colors.
; ============================================================================
css_parse_color:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov rbx, rdx                ; out_argb_ptr

    call strip_important
    mov r12, rax                ; str_ptr
    mov r13, rdx                ; str_len
    test r13, r13
    jz .fail

    cmp byte [r12], '#'
    je .hex

    ; Check rgb( or rgba(
    cmp r13, 6
    jb .named
    mov rdi, r12
    lea rsi, [rel cv_rgb]
    mov edx, 4
    call str_casecmp
    test rax, rax
    jz .parse_rgb
    mov rdi, r12
    lea rsi, [rel cv_rgba]
    mov edx, 5
    call str_casecmp
    test rax, rax
    jz .parse_rgba
    jmp .named

.hex:
    cmp r13, 4
    je .hex3
    cmp r13, 7
    je .hex6
    cmp r13, 9
    je .hex8
    jmp .fail

.hex3:
    mov al, [r12 + 1]
    call hex_nibble
    test eax, eax
    js .fail
    imul r14d, eax, 17          ; R
    mov al, [r12 + 2]
    call hex_nibble
    test eax, eax
    js .fail
    imul r15d, eax, 17          ; G
    mov al, [r12 + 3]
    call hex_nibble
    test eax, eax
    js .fail
    imul eax, 17                ; B
    shl r14d, 16
    shl r15d, 8
    or eax, r14d
    or eax, r15d
    or eax, 0xFF000000
    jmp .ok

.hex6:
    ; Validate all 6 hex digits
    xor ecx, ecx
    xor r14d, r14d
.h6_loop:
    cmp ecx, 6
    jae .h6_done
    mov al, [r12 + rcx + 1]
    call hex_nibble
    test eax, eax
    js .fail
    shl r14d, 4
    or r14d, eax
    inc ecx
    jmp .h6_loop
.h6_done:
    mov eax, r14d
    or eax, 0xFF000000
    jmp .ok

.hex8:
    xor ecx, ecx
    xor r14d, r14d
.h8_loop:
    cmp ecx, 8
    jae .h8_done
    mov al, [r12 + rcx + 1]
    call hex_nibble
    test eax, eax
    js .fail
    shl r14d, 4
    or r14d, eax
    inc ecx
    jmp .h8_loop
.h8_done:
    ; Convert RRGGBBAA -> AARRGGBB
    mov eax, r14d
    shl eax, 24
    shr r14d, 8
    or eax, r14d
    jmp .ok

.parse_rgb:
    mov r14, 4                  ; offset after "rgb("
    jmp .rgb_common
.parse_rgba:
    mov r14, 5                  ; offset after "rgba("
.rgb_common:
    ; Parse 3 components into [rsp], [rsp+8], [rsp+16]
    xor r15d, r15d              ; comp idx 0..2
.rgb_loop:
    cmp r15d, 3
    jae .rgb_pack
.rgb_skip:
    cmp r14, r13
    jae .fail
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .rgb_s_inc
    cmp al, ','
    je .rgb_s_inc
    jmp .rgb_num
.rgb_s_inc:
    inc r14
    jmp .rgb_skip
.rgb_num:
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    lea rdx, [rsp + r15 * 8]
    call dec_to_i64
    test rax, rax
    jz .fail
    add r14, rax
    ; Clamp 0..255
    mov rax, [rsp + r15 * 8]
    test rax, rax
    jns .c_hi
    xor eax, eax
.c_hi:
    cmp rax, 255
    jbe .c_store
    mov eax, 255
.c_store:
    mov [rsp + r15 * 8], rax
    inc r15d
    jmp .rgb_loop
.rgb_pack:
    mov eax, [rsp]
    shl eax, 16
    mov ecx, [rsp + 8]
    shl ecx, 8
    or eax, ecx
    or eax, [rsp + 16]
    or eax, 0xFF000000
    jmp .ok

.named:
    xor r14d, r14d
    lea r15, [rel named_colors]
.nloop:
    cmp r14d, NAMED_COLOR_COUNT
    jae .fail
    mov rax, r14
    shl rax, 4                  ; * 16
    mov ecx, [r15 + rax + 12]   ; name_len
    cmp rcx, r13
    jne .nnext
    mov rdi, r12
    mov rsi, [r15 + rax]
    mov rdx, r13
    call str_casecmp
    test rax, rax
    jz .nhit
.nnext:
    inc r14d
    jmp .nloop
.nhit:
    mov rax, r14
    shl rax, 4
    mov eax, [r15 + rax + 8]
    jmp .ok

.ok:
    test rbx, rbx
    jz .ok_ret
    mov [rbx], eax
.ok_ret:
    mov eax, 1
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.fail:
    xor eax, eax
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: _css_cur_font_px() -> eax = active element font-size in px (default 16)
; ============================================================================
_css_cur_font_px:
    mov rcx, [rel g_css_cur_ext]
    test rcx, rcx
    jz .def
    mov eax, [rcx + CE_FONT_SIZE]
    test eax, eax
    jg .ret
.def:
    mov eax, 16
.ret:
    ret

; ============================================================================
; Internal: css_parse_atom_len_ex(rdi=ptr, rsi=len) -> rax=val, edx=kind
;   kind 0 = invalid (not a valid CSS length)
;   kind 1 = valid CSS length in px (signed in rax); unitless allowed ONLY for 0!
;   kind 2 = percentage (signed pct * 100 in rax, e.g. 10.638% -> 1064)
;   kind 3 = unitless non-zero number (signed val * 1000 in rax)
; Supports leading dot (.5em, -.5em), multi-digit decimals (6.25em, 10.638%),
; px, em, ex, rem, pt, mm, cm, in, %.
; ============================================================================
css_parse_atom_len_ex:
    push rbx
    push r12
    push r13
    push r14
    push r15
    call trim_ws
    mov r12, rax
    mov r13, rdx
    test r13, r13
    jz .inv

    xor rcx, rcx                ; pos = 0
    xor r14d, r14d              ; neg = 0
    movzx eax, byte [r12]
    cmp al, '-'
    jne .chk_plus
    mov r14d, 1
    inc rcx
    jmp .parse_int
.chk_plus:
    cmp al, '+'
    jne .parse_int
    inc rcx

.parse_int:
    xor rbx, rbx                ; int_part = 0
    xor r15d, r15d              ; has_digit = 0
.int_loop:
    cmp rcx, r13
    jae .chk_dot
    movzx eax, byte [r12 + rcx]
    sub eax, '0'
    cmp eax, 9
    ja .chk_dot
    mov r15d, 1
    cmp rbx, 1000000
    jae .int_inc
    imul rbx, 10
    add rbx, rax
.int_inc:
    inc rcx
    jmp .int_loop

.chk_dot:
    xor r8, r8                  ; frac_1000 (0..999)
    cmp rcx, r13
    jae .digits_done
    cmp byte [r12 + rcx], '.'
    jne .digits_done
    inc rcx
    mov r9d, 100                ; weight: 100, 10, 1
.frac_loop:
    cmp rcx, r13
    jae .digits_done
    movzx eax, byte [r12 + rcx]
    sub eax, '0'
    cmp eax, 9
    ja .digits_done
    mov r15d, 1
    test r9d, r9d
    jz .frac_inc
    imul eax, r9d
    add r8, rax
    ; r9d /= 10 (100 -> 10 -> 1 -> 0)
    mov eax, r9d
    xor edx, edx
    mov r10d, 10
    div r10d
    mov r9d, eax
.frac_inc:
    inc rcx
    jmp .frac_loop

.digits_done:
    test r15d, r15d
    jz .inv
    ; Combine scaled_1000 = int_part * 1000 + frac_1000
    imul rbx, 1000
    add rbx, r8                 ; rbx = abs(val) * 1000

    ; Inspect unit [rcx .. r13)
    mov r9, r13
    sub r9, rcx                 ; unit_len
    lea r10, [r12 + rcx]        ; unit_ptr

    test r9, r9
    jz .unitless
    cmp r9, 1
    je .unit1
    cmp r9, 2
    je .unit2
    cmp r9, 3
    je .unit3
    jmp .inv

.unitless:
    test rbx, rbx
    jnz .ret_unitless_nz
    xor eax, eax
    mov edx, 1                  ; 0 without unit is valid 0px!
    jmp .done
.ret_unitless_nz:
    mov rax, rbx
    test r14d, r14d
    jz .ru_pos
    neg rax
.ru_pos:
    mov edx, 3
    jmp .done

.unit1:
    cmp byte [r10], '%'
    jne .inv
    ; pct_x100 = (rbx + 5) / 10
    lea rax, [rbx + 5]
    xor edx, edx
    mov rcx, 10
    div rcx
    test r14d, r14d
    jz .u1_pos
    neg rax
.u1_pos:
    mov edx, 2
    jmp .done

.unit2:
    mov rdi, r10
    lea rsi, [rel cv_px]
    mov edx, 2
    call str_casecmp
    test rax, rax
    jz .is_px
    mov rdi, r10
    lea rsi, [rel cv_em]
    mov edx, 2
    call str_casecmp
    test rax, rax
    jz .is_em
    mov rdi, r10
    lea rsi, [rel cv_ex]
    mov edx, 2
    call str_casecmp
    test rax, rax
    jz .is_ex
    mov rdi, r10
    lea rsi, [rel cv_pt]
    mov edx, 2
    call str_casecmp
    test rax, rax
    jz .is_pt
    mov rdi, r10
    lea rsi, [rel cv_mm]
    mov edx, 2
    call str_casecmp
    test rax, rax
    jz .is_mm
    mov rdi, r10
    lea rsi, [rel cv_cm]
    mov edx, 2
    call str_casecmp
    test rax, rax
    jz .is_cm
    mov rdi, r10
    lea rsi, [rel cv_in]
    mov edx, 2
    call str_casecmp
    test rax, rax
    jz .is_in
    jmp .inv

.unit3:
    mov rdi, r10
    lea rsi, [rel cv_rem]
    mov edx, 3
    call str_casecmp
    test rax, rax
    jnz .inv
    ; rem = 16px
    imul rax, rbx, 16
    jmp .div1000

.is_px:
    mov rax, rbx
    jmp .div1000
.is_em:
    call _css_cur_font_px
    imul rax, rbx
    jmp .div1000
.is_ex:
    call _css_cur_font_px
    shr eax, 1
    test eax, eax
    jnz .ex_ok
    mov eax, 1
.ex_ok:
    imul rax, rbx
    jmp .div1000
.is_pt:
    ; 1pt = 4/3 px -> * 4 / 3000
    imul rax, rbx, 4
    add rax, 1500
    xor edx, edx
    mov rcx, 3000
    div rcx
    jmp .apply_sign
.is_mm:
    ; 1mm = 96/25.4 ~= 3.78 px -> * 378 / 100000
    imul rax, rbx, 378
    add rax, 50000
    xor edx, edx
    mov rcx, 100000
    div rcx
    jmp .apply_sign
.is_cm:
    ; 1cm = 37.8 px -> * 378 / 10000
    imul rax, rbx, 378
    add rax, 5000
    xor edx, edx
    mov rcx, 10000
    div rcx
    jmp .apply_sign
.is_in:
    imul rax, rbx, 96
.div1000:
    add rax, 500
    xor edx, edx
    mov rcx, 1000
    div rcx
.apply_sign:
    test r14d, r14d
    jz .ret_px
    neg rax
.ret_px:
    mov edx, 1
    jmp .done

.inv:
    xor eax, eax
    xor edx, edx
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_atom_len(rdi=ptr, rsi=len) -> rax = signed px (unclamped)
; ============================================================================
css_parse_atom_len:
    call css_parse_atom_len_ex
    cmp edx, 1
    je .ret
    cmp edx, 3
    jne .zero
    ; Unitless inside calc() -> integer value
    cqo
    mov rcx, 1000
    idiv rcx
.ret:
    ret
.zero:
    xor eax, eax
    ret

; ============================================================================
; Internal: css_parse_strict_signed_px(rdi=ptr, rsi=len) -> rax = signed px, edx = 1 ok / 0 fail
; Supports calc(...) and strict CSS2.1 lengths (rejects unitless non-zero!).
; ============================================================================
css_parse_strict_signed_px:
    push rbx
    push r12
    call trim_ws
    mov rbx, rax
    mov r12, rdx
    cmp r12, 6
    jb .plain
    mov rdi, rbx
    lea rsi, [rel cv_calc_lp]
    mov edx, 5
    call str_casecmp
    test rax, rax
    jnz .plain
    mov rdi, rbx
    mov rsi, r12
    call css_parse_signed_length
    mov edx, 1
    pop r12
    pop rbx
    ret
.plain:
    mov rdi, rbx
    mov rsi, r12
    call css_parse_atom_len_ex
    cmp edx, 1
    je .ok
    xor eax, eax
    xor edx, edx
    pop r12
    pop rbx
    ret
.ok:
    mov edx, 1
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_signed_length(rdi=ptr, rsi=len) -> rax = signed px
; Supports calc(a + b), calc(a - b), calc(a * b), calc(a / b) and plain lengths!
; ============================================================================
css_parse_signed_length:
    push rbx
    push r12
    push r13
    push r14
    push r15
    call trim_ws
    mov r12, rax
    mov r13, rdx
    test r13, r13
    jz .zero

    cmp r13, 6
    jb .plain
    mov rdi, r12
    lea rsi, [rel cv_calc_lp]
    mov edx, 5
    call str_casecmp
    test rax, rax
    jnz .plain

    ; Inside calc(...): strip "calc(" and trailing ')'
    add r12, 5
    sub r13, 5
    cmp r13, 0
    jle .zero
    cmp byte [r12 + r13 - 1], ')'
    jne .calc_go
    dec r13
.calc_go:
    ; Parse first operand up to operator (+, -, *, /) preceded by whitespace or after digit/unit
    xor r14, r14                ; pos = 0
.c_ws1:
    cmp r14, r13
    jae .zero
    cmp byte [r12 + r14], ' '
    ja .c_op1
    inc r14
    jmp .c_ws1
.c_op1:
    mov r15, r14                ; tok1 start
    ; Skip optional leading sign
    cmp byte [r12 + r14], '-'
    je .c_op1_inc
    cmp byte [r12 + r14], '+'
    jne .c_op1_scan
.c_op1_inc:
    inc r14
.c_op1_scan:
    cmp r14, r13
    jae .c_eval1
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .c_eval1
    cmp al, '+'
    je .c_eval1
    cmp al, '*'
    je .c_eval1
    cmp al, '/'
    je .c_eval1
    inc r14
    jmp .c_op1_scan
.c_eval1:
    lea rdi, [r12 + r15]
    mov rsi, r14
    sub rsi, r15
    call css_parse_atom_len
    mov rbx, rax                ; acc = lhs

.c_next_op:
    ; Skip whitespace to find operator
    cmp r14, r13
    jae .ret_acc
    cmp byte [r12 + r14], ' '
    ja .c_got_op
    inc r14
    jmp .c_next_op
.c_got_op:
    movzx r8d, byte [r12 + r14] ; op char
    cmp r8b, '+'
    je .c_op_ok
    cmp r8b, '-'
    je .c_op_ok
    cmp r8b, '*'
    je .c_op_ok
    cmp r8b, '/'
    jne .ret_acc
.c_op_ok:
    inc r14
.c_ws2:
    cmp r14, r13
    jae .ret_acc
    cmp byte [r12 + r14], ' '
    ja .c_op2
    inc r14
    jmp .c_ws2
.c_op2:
    mov r15, r14
    cmp byte [r12 + r14], '-'
    jne .c_op2_scan
    inc r14
.c_op2_scan:
    cmp r14, r13
    jae .c_eval2
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .c_eval2
    cmp al, '+'
    je .c_eval2
    cmp al, '*'
    je .c_eval2
    cmp al, '/'
    je .c_eval2
    inc r14
    jmp .c_op2_scan
.c_eval2:
    push r8
    lea rdi, [r12 + r15]
    mov rsi, r14
    sub rsi, r15
    call css_parse_atom_len
    pop r8
    cmp r8b, '+'
    je .do_add
    cmp r8b, '-'
    je .do_sub
    cmp r8b, '*'
    je .do_mul
    test rax, rax
    jz .c_next_op
    mov rcx, rax
    mov rax, rbx
    cqo
    idiv rcx
    mov rbx, rax
    jmp .c_next_op
.do_add:
    add rbx, rax
    jmp .c_next_op
.do_sub:
    sub rbx, rax
    jmp .c_next_op
.do_mul:
    imul rbx, rax
    jmp .c_next_op

.ret_acc:
    mov rax, rbx
    jmp .done
.plain:
    mov rdi, r12
    mov rsi, r13
    call css_parse_atom_len
    jmp .done
.zero:
    xor eax, eax
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_length(rdi=ptr, rsi=len) -> eax = px (clamped 0..200)
; ============================================================================
css_parse_length:
    call css_parse_signed_length
    test rax, rax
    jns .c_max
    xor eax, eax
    ret
.c_max:
    cmp rax, 200
    jbe .ok
    mov eax, 200
.ok:
    ret

; ============================================================================
; Internal: css_parse_dim_px(rdi=ptr, rsi=len) -> eax = px (clamped 0..2048)
; ============================================================================
css_parse_dim_px:
    call css_parse_signed_length
    test rax, rax
    jns .c_max
    xor eax, eax
    ret
.c_max:
    cmp rax, 2048
    jbe .ok
    mov eax, 2048
.ok:
    ret

; ============================================================================
; Internal: parse_box_shorthand(rdi=val, rsi=len, rdx=out_4_dwords, ecx=allow_signed)
; Parses 1..4 space-separated lengths (or "auto") into [top, bot, left, right]
; matching NODE_STYLE_M_* / P_* order! Rejects invalid tokens.
; ============================================================================
parse_box_shorthand:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; [rsp..15]=v0..v3, [rsp+16]=allow_signed, [rsp+20]=has_auto
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx                ; out_4_dwords (top, bot, left, right)
    mov [rsp + 16], ecx
    mov dword [rsp + 20], 0
    xor r14, r14                ; pos
    xor r15d, r15d              ; count (0..4)

.tok_loop:
    cmp r15d, 4
    jae .assign
.ws:
    cmp r14, r13
    jae .assign
    cmp byte [r12 + r14], ' '
    ja .tok
    inc r14
    jmp .ws
.tok:
    mov r8, r14
.scan:
    cmp r14, r13
    jae .tok_end
    cmp byte [r12 + r14], ' '
    jbe .tok_end
    inc r14
    jmp .scan
.tok_end:
    ; Check "auto"
    push r8
    lea rdi, [r12 + r8]
    mov rsi, r14
    sub rsi, r8
    lea rdx, [rel cv_auto]
    mov ecx, 4
    call str_eq_ci
    pop r8
    test eax, eax
    jz .parse_len_tok
    mov dword [rsp + 20], 1
    mov dword [rsp + r15 * 4], 0
    inc r15d
    jmp .tok_loop

.parse_len_tok:
    lea rdi, [r12 + r8]
    mov rsi, r14
    sub rsi, r8
    call css_parse_strict_signed_px
    test edx, edx
    jz .done                    ; invalid length token -> abort shorthand!
    cmp dword [rsp + 16], 0
    jne .signed_clamp
    ; Unsigned padding clamp [0..2048]
    test rax, rax
    jns .u_hi
    jmp .done                   ; negative padding is invalid in CSS2.1!
.u_hi:
    cmp rax, 2048
    jle .tok_store
    mov eax, 2048
    jmp .tok_store
.signed_clamp:
    ; Signed margin clamp [-4096..4096]
    cmp rax, -4096
    jge .s_hi
    mov eax, -4096
.s_hi:
    cmp rax, 4096
    jle .tok_store
    mov eax, 4096
.tok_store:
    mov [rsp + r15 * 4], eax
    inc r15d
    jmp .tok_loop

.assign:
    test r15d, r15d
    jz .done
    ; If margin shorthand had "auto", mark CEPM_MARGIN_AUTO on current ext
    cmp dword [rsp + 20], 0
    je .do_assign
    cmp dword [rsp + 16], 0
    je .do_assign
    mov rax, [rel g_css_cur_ext]
    test rax, rax
    jz .do_assign
    or dword [rax + CE_POS_MASK], CEPM_MARGIN_AUTO
.do_assign:
    cmp r15d, 1
    je .one
    cmp r15d, 2
    je .two
    cmp r15d, 3
    je .three
    ; 4 values: v0=top, v1=right, v2=bot, v3=left -> store [top, bot, left, right]
    mov eax, [rsp]
    mov [rbx], eax
    mov eax, [rsp + 8]
    mov [rbx + 4], eax
    mov eax, [rsp + 12]
    mov [rbx + 8], eax
    mov eax, [rsp + 4]
    mov [rbx + 12], eax
    jmp .done
.one:
    mov eax, [rsp]
    mov [rbx], eax
    mov [rbx + 4], eax
    mov [rbx + 8], eax
    mov [rbx + 12], eax
    jmp .done
.two:
    ; v0=top/bot, v1=left/right
    mov eax, [rsp]
    mov [rbx], eax
    mov [rbx + 4], eax
    mov eax, [rsp + 4]
    mov [rbx + 8], eax
    mov [rbx + 12], eax
    jmp .done
.three:
    ; v0=top, v1=left/right, v2=bot
    mov eax, [rsp]
    mov [rbx], eax
    mov eax, [rsp + 8]
    mov [rbx + 4], eax
    mov eax, [rsp + 4]
    mov [rbx + 8], eax
    mov [rbx + 12], eax
.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: scan_shorthand_color(rdi=val, rsi=len, rdx=out_argb) -> eax=1/0
; Tries whole value first, then scans space-separated tokens for a color.
; ============================================================================
scan_shorthand_color:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx

    call css_parse_color
    test eax, eax
    jnz .hit

    xor r14, r14                ; pos
.loop:
    cmp r14, r13
    jae .miss
    cmp byte [r12 + r14], ' '
    jbe .inc
    mov r15, r14
    xor ecx, ecx                ; paren depth (for rgb(r, g, b))
.scan:
    cmp r14, r13
    jae .tok_done
    movzx eax, byte [r12 + r14]
    cmp al, '('
    jne .chk_rp
    inc ecx
    jmp .s_inc
.chk_rp:
    cmp al, ')'
    jne .chk_sp
    test ecx, ecx
    jz .s_inc
    dec ecx
    jmp .s_inc
.chk_sp:
    test ecx, ecx
    jnz .s_inc
    cmp al, ' '
    jbe .tok_done
.s_inc:
    inc r14
    jmp .scan
.tok_done:
    lea rdi, [r12 + r15]
    mov rsi, r14
    sub rsi, r15
    mov rdx, rbx
    call css_parse_color
    test eax, eax
    jnz .hit
    jmp .loop
.inc:
    inc r14
    jmp .loop
.hit:
    mov eax, 1
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.miss:
    xor eax, eax
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_bdr_width_tok(rdi=tok, rsi=len) -> eax=px, edx=1 ok / 0 fail
; ============================================================================
css_parse_bdr_width_tok:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    lea rdx, [rel cv_thin]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .is_thin
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel cv_medium]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .is_med
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel cv_thick]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .is_thick
    mov rdi, rbx
    mov rsi, r12
    call css_parse_strict_signed_px
    test edx, edx
    jz .fail
    test rax, rax
    js .fail
    cmp rax, 256
    jle .ok
    mov eax, 256
.ok:
    mov edx, 1
    pop r12
    pop rbx
    ret
.is_thin:
    mov eax, 1
    jmp .ok
.is_med:
    mov eax, 3
    jmp .ok
.is_thick:
    mov eax, 5
    jmp .ok
.fail:
    xor eax, eax
    xor edx, edx
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_bdr_style_tok(rdi=tok, rsi=len) -> eax=0(none)|1(solid), edx=1/0
; ============================================================================
css_parse_bdr_style_tok:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    lea rdx, [rel cv_none]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .is_none
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel cv_hidden]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .is_none
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel cv_solid]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .is_solid
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel cv_dashed]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .is_solid
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel cv_dotted]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .is_solid
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel cv_double]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .is_solid
    xor eax, eax
    xor edx, edx
    pop r12
    pop rbx
    ret
.is_none:
    xor eax, eax
    mov edx, 1
    pop r12
    pop rbx
    ret
.is_solid:
    mov eax, 1
    mov edx, 1
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_border_shorthand(rdi=node, rsi=ext, rdx=val, rcx=len, r8d=side_mask)
; side_mask: bit0=top, bit1=right, bit2=bottom, bit3=left (0x0F=all)
; Parses border[: width || style || color] cleanly with CSS2.1 per-side storage!
; ============================================================================
css_parse_border_shorthand:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56                 ; [rsp+0]=node, [rsp+8]=ext, [rsp+16]=side_mask
                                ; [rsp+20]=has_w, [rsp+24]=w_val, [rsp+28]=has_st, [rsp+32]=st_val
                                ; [rsp+36]=has_col, [rsp+40]=col_val, [rsp+44]=tmp_col
    mov [rsp + 0], rdi
    mov [rsp + 8], rsi
    mov [rsp + 16], r8d
    mov dword [rsp + 20], 0
    mov dword [rsp + 24], 3     ; CSS2.1 default medium=3px
    mov dword [rsp + 28], 0
    mov dword [rsp + 32], 0     ; CSS2.1 default style=none
    mov dword [rsp + 36], 0
    mov dword [rsp + 40], 0
    mov r12, rdx                ; val
    mov r13, rcx                ; len
    xor r14, r14                ; pos

.tok_loop:
    cmp r14, r13
    jae .commit
    cmp byte [r12 + r14], ' '
    jbe .ws_inc
    mov r15, r14
    xor ecx, ecx                ; paren depth
.scan:
    cmp r14, r13
    jae .tend
    movzx eax, byte [r12 + r14]
    cmp al, '('
    jne .chk_rp
    inc ecx
    jmp .sinc
.chk_rp:
    cmp al, ')'
    jne .chk_sp
    test ecx, ecx
    jz .sinc
    dec ecx
    jmp .sinc
.chk_sp:
    test ecx, ecx
    jnz .sinc
    cmp al, ' '
    jbe .tend
.sinc:
    inc r14
    jmp .scan
.ws_inc:
    inc r14
    jmp .tok_loop

.tend:
    mov rbx, r14
    sub rbx, r15                ; tok_len
    ; Try border-style
    lea rdi, [r12 + r15]
    mov rsi, rbx
    call css_parse_bdr_style_tok
    test edx, edx
    jz .try_w
    cmp dword [rsp + 28], 0
    jne .done                   ; duplicate style -> invalid!
    mov dword [rsp + 28], 1
    mov [rsp + 32], eax
    jmp .tok_loop
.try_w:
    lea rdi, [r12 + r15]
    mov rsi, rbx
    call css_parse_bdr_width_tok
    test edx, edx
    jz .try_col
    cmp dword [rsp + 20], 0
    jne .done                   ; duplicate width -> invalid!
    mov dword [rsp + 20], 1
    mov [rsp + 24], eax
    jmp .tok_loop
.try_col:
    lea rdi, [r12 + r15]
    mov rsi, rbx
    lea rdx, [rsp + 44]
    call css_parse_color
    test eax, eax
    jz .done                    ; unrecognized token -> invalid declaration!
    cmp dword [rsp + 36], 0
    jne .done                   ; duplicate color -> invalid!
    mov dword [rsp + 36], 1
    mov eax, [rsp + 44]
    mov [rsp + 40], eax
    jmp .tok_loop

.commit:
    mov eax, [rsp + 20]
    or eax, [rsp + 28]
    or eax, [rsp + 36]
    jz .done

    ; Effective width = w_val (default 3px if style=solid & no width, 0 if width==0 or style==none)
    mov r14d, [rsp + 24]
    cmp dword [rsp + 28], 0
    je .st_not_set
    cmp dword [rsp + 32], 0
    jne .st_ok
    xor r14d, r14d              ; explicit none -> width 0
    jmp .st_ok
.st_not_set:
    ; If only "0" was given (border: 0), width is 0 and style is none
    cmp dword [rsp + 20], 0
    je .st_ok
    cmp dword [rsp + 24], 0
    je .st_ok
.st_ok:
    mov rbx, [rsp + 0]          ; node_ptr
    mov r15, [rsp + 8]          ; ext_ptr
    mov r8d, [rsp + 16]         ; side_mask

    ; Update legacy node fields when all 4 sides set
    cmp r8d, 0x0F
    jne .apply_sides
    test r14d, r14d
    jz .leg_clr
    cmp dword [rsp + 28], 0
    je .leg_chk_col
    cmp dword [rsp + 32], 0
    je .leg_clr
.leg_chk_col:
    or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    cmp dword [rsp + 36], 0
    je .leg_def_col
    mov eax, [rsp + 40]
    mov [rbx + NODE_STYLE_BORDER_COL], eax
    jmp .leg_bw
.leg_def_col:
    mov eax, [rbx + NODE_STYLE_FG]
    mov [rbx + NODE_STYLE_BORDER_COL], eax
.leg_bw:
    test r15, r15
    jz .done
    mov [r15 + CE_BORDER_W], r14d
    jmp .apply_sides
.leg_clr:
    and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_HAS_BORDER
    test r15, r15
    jz .done
    mov dword [r15 + CE_BORDER_W], 0

.apply_sides:
    test r15, r15
    jz .done
    xor ecx, ecx                ; side = 0(T), 1(R), 2(B), 3(L)
.side_loop:
    cmp ecx, 4
    jae .done
    mov eax, 1
    shl eax, cl
    test r8d, eax
    jz .side_next
    ; Store width
    mov [r15 + CE_BT_W + rcx*4], r14d
    ; Update style mask: set style-set bit (1 << (4+side)) and solid bit (1 << side)
    mov edx, 1
    shl edx, cl
    mov esi, edx
    shl esi, 4
    or [r15 + CE_BDR_STYLE_MASK], esi
    cmp dword [rsp + 28], 0
    je .s_nostyle
    cmp dword [rsp + 32], 0
    je .s_clr_solid
    or [r15 + CE_BDR_STYLE_MASK], edx
    test r14d, r14d
    jz .s_col
    or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    jmp .s_col
.s_nostyle:
    ; No style keyword in shorthand (e.g. "border: 0" or "border: black 2em"): clear solid bit
    ; (subsequent border-style: none solid will enable the solid sides!)
.s_clr_solid:
    not edx
    and [r15 + CE_BDR_STYLE_MASK], edx
    jmp .s_col
.s_col:
    mov edx, 1
    shl edx, cl
    shl edx, 8                  ; color-explicit bit
    cmp dword [rsp + 36], 0
    je .s_col_def
    or [r15 + CE_BDR_STYLE_MASK], edx
    mov eax, [rsp + 40]
    mov [r15 + CE_BT_COL + rcx*4], eax
    jmp .side_next
.s_col_def:
    not edx
    and [r15 + CE_BDR_STYLE_MASK], edx
    mov eax, [rbx + NODE_STYLE_FG]
    mov [r15 + CE_BT_COL + rcx*4], eax
.side_next:
    inc ecx
    jmp .side_loop

.done:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: css_parse_4side_width(rdi=ext, rsi=val, rdx=len)
; Parses 1..4 border-width values (T, R, B, L) into CE_BT_W..CE_BL_W.
; ============================================================================
css_parse_4side_width:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    test rbx, rbx
    jz .done
    xor r14, r14
    xor r15d, r15d
.loop:
    cmp r15d, 4
    jae .assign
.ws:
    cmp r14, r13
    jae .assign
    cmp byte [r12 + r14], ' '
    ja .tok
    inc r14
    jmp .ws
.tok:
    mov r8, r14
.scan:
    cmp r14, r13
    jae .tend
    cmp byte [r12 + r14], ' '
    jbe .tend
    inc r14
    jmp .scan
.tend:
    lea rdi, [r12 + r8]
    mov rsi, r14
    sub rsi, r8
    call css_parse_bdr_width_tok
    test edx, edx
    jz .done
    mov [rsp + r15*4], eax
    inc r15d
    jmp .loop
.assign:
    test r15d, r15d
    jz .done
    cmp r15d, 1
    je .a1
    cmp r15d, 2
    je .a2
    cmp r15d, 3
    je .a3
    mov eax, [rsp]
    mov [rbx + CE_BT_W], eax
    mov eax, [rsp + 4]
    mov [rbx + CE_BR_W], eax
    mov eax, [rsp + 8]
    mov [rbx + CE_BB_W], eax
    mov eax, [rsp + 12]
    mov [rbx + CE_BL_W], eax
    jmp .done
.a1:
    mov eax, [rsp]
    mov [rbx + CE_BT_W], eax
    mov [rbx + CE_BR_W], eax
    mov [rbx + CE_BB_W], eax
    mov [rbx + CE_BL_W], eax
    mov [rbx + CE_BORDER_W], eax
    jmp .done
.a2:
    mov eax, [rsp]
    mov [rbx + CE_BT_W], eax
    mov [rbx + CE_BB_W], eax
    mov eax, [rsp + 4]
    mov [rbx + CE_BR_W], eax
    mov [rbx + CE_BL_W], eax
    jmp .done
.a3:
    mov eax, [rsp]
    mov [rbx + CE_BT_W], eax
    mov eax, [rsp + 4]
    mov [rbx + CE_BR_W], eax
    mov [rbx + CE_BL_W], eax
    mov eax, [rsp + 8]
    mov [rbx + CE_BB_W], eax
.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_4side_style(rdi=node, rsi=ext, rdx=val, rcx=len)
; Parses 1..4 border-style values (T, R, B, L) into CE_BDR_STYLE_MASK.
; ============================================================================
css_parse_4side_style:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp..15]=st[0..3], [rsp+16]=node
    mov [rsp + 16], rdi
    mov rbx, rsi                ; ext
    mov r12, rdx                ; val
    mov r13, rcx                ; len
    test rbx, rbx
    jz .done
    xor r14, r14
    xor r15d, r15d
.loop:
    cmp r15d, 4
    jae .assign
.ws:
    cmp r14, r13
    jae .assign
    cmp byte [r12 + r14], ' '
    ja .tok
    inc r14
    jmp .ws
.tok:
    mov r8, r14
.scan:
    cmp r14, r13
    jae .tend
    cmp byte [r12 + r14], ' '
    jbe .tend
    inc r14
    jmp .scan
.tend:
    lea rdi, [r12 + r8]
    mov rsi, r14
    sub rsi, r8
    call css_parse_bdr_style_tok
    test edx, edx
    jz .done
    mov [rsp + r15*4], eax
    inc r15d
    jmp .loop
.assign:
    test r15d, r15d
    jz .done
    ; Expand 1..4 values into [T, R, B, L] in eax, ecx, edx, esi
    mov eax, [rsp]
    cmp r15d, 1
    jne .chk2
    mov ecx, eax
    mov edx, eax
    mov esi, eax
    jmp .apply
.chk2:
    cmp r15d, 2
    jne .chk3
    mov ecx, [rsp + 4]
    mov edx, eax
    mov esi, ecx
    jmp .apply
.chk3:
    cmp r15d, 3
    jne .chk4
    mov ecx, [rsp + 4]
    mov edx, [rsp + 8]
    mov esi, ecx
    jmp .apply
.chk4:
    mov ecx, [rsp + 4]
    mov edx, [rsp + 8]
    mov esi, [rsp + 12]
.apply:
    mov r8d, [rbx + CE_BDR_STYLE_MASK]
    and r8d, ~0x0F
    or r8d, 0xF0                ; mark all 4 side styles set
    test eax, eax
    jz .st1
    or r8d, 1
.st1:
    test ecx, ecx
    jz .st2
    or r8d, 2
.st2:
    test edx, edx
    jz .st3
    or r8d, 4
.st3:
    test esi, esi
    jz .st_wr
    or r8d, 8
.st_wr:
    mov [rbx + CE_BDR_STYLE_MASK], r8d
    mov r9, [rsp + 16]
    test r8d, 0x0F
    jz .clr_flag
    or byte [r9 + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    jmp .done
.clr_flag:
    and byte [r9 + NODE_STYLE_FLAGS], ~SFLAG_HAS_BORDER
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_4side_color(rdi=node, rsi=ext, rdx=val, rcx=len)
; Parses 1..4 border-color values (T, R, B, L) into CE_BT_COL..CE_BL_COL.
; ============================================================================
css_parse_4side_color:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp..15]=col[0..3], [rsp+16]=node
    mov [rsp + 16], rdi
    mov rbx, rsi                ; ext
    mov r12, rdx                ; val
    mov r13, rcx                ; len
    xor r14, r14
    xor r15d, r15d
.loop:
    cmp r15d, 4
    jae .assign
.ws:
    cmp r14, r13
    jae .assign
    cmp byte [r12 + r14], ' '
    ja .tok
    inc r14
    jmp .ws
.tok:
    mov r8, r14
    xor ecx, ecx
.scan:
    cmp r14, r13
    jae .tend
    movzx eax, byte [r12 + r14]
    cmp al, '('
    jne .s_rp
    inc ecx
    jmp .s_inc
.s_rp:
    cmp al, ')'
    jne .s_sp
    test ecx, ecx
    jz .s_inc
    dec ecx
    jmp .s_inc
.s_sp:
    test ecx, ecx
    jnz .s_inc
    cmp al, ' '
    jbe .tend
.s_inc:
    inc r14
    jmp .scan
.tend:
    lea rdi, [r12 + r8]
    mov rsi, r14
    sub rsi, r8
    lea rdx, [rsp + r15*4]
    call css_parse_color
    test eax, eax
    jz .done
    inc r15d
    jmp .loop
.assign:
    test r15d, r15d
    jz .done
    mov eax, [rsp]
    mov r9, [rsp + 16]
    mov [r9 + NODE_STYLE_BORDER_COL], eax
    test rbx, rbx
    jz .done
    or dword [rbx + CE_BDR_STYLE_MASK], 0x0F00
    cmp r15d, 1
    je .c1
    cmp r15d, 2
    je .c2
    cmp r15d, 3
    je .c3
    mov [rbx + CE_BT_COL], eax
    mov eax, [rsp + 4]
    mov [rbx + CE_BR_COL], eax
    mov eax, [rsp + 8]
    mov [rbx + CE_BB_COL], eax
    mov eax, [rsp + 12]
    mov [rbx + CE_BL_COL], eax
    jmp .done
.c1:
    mov [rbx + CE_BT_COL], eax
    mov [rbx + CE_BR_COL], eax
    mov [rbx + CE_BB_COL], eax
    mov [rbx + CE_BL_COL], eax
    jmp .done
.c2:
    mov [rbx + CE_BT_COL], eax
    mov [rbx + CE_BB_COL], eax
    mov eax, [rsp + 4]
    mov [rbx + CE_BR_COL], eax
    mov [rbx + CE_BL_COL], eax
    jmp .done
.c3:
    mov [rbx + CE_BT_COL], eax
    mov eax, [rsp + 4]
    mov [rbx + CE_BR_COL], eax
    mov [rbx + CE_BL_COL], eax
    mov eax, [rsp + 8]
    mov [rbx + CE_BB_COL], eax
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_background(rdi=node, rsi=ext, rdx=val, rcx=len, r8d=is_shorthand)
; Strict CSS2.1 background / background-color parser:
;  - Rejects invalid multi-color values (e.g. "red pink")!
;  - Handles "none" / "transparent" (clears SFLAG_HAS_BG & bg image)!
;  - Extracts url(...) (data:image/png;base64,...), fixed, no-repeat, pos x/y!
; ============================================================================
css_parse_background:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; [rsp+0]=node, [rsp+8]=ext, [rsp+16]=is_shorthand
                                ; [rsp+20]=col_cnt, [rsp+24]=col_val, [rsp+28]=has_none
                                ; [rsp+32]=url_ptr, [rsp+40]=url_len, [rsp+44]=bg_flags
                                ; [rsp+48]=pos_cnt, [rsp+52]=pos_x, [rsp+56]=pos_y, [rsp+60]=tmp
    mov [rsp + 0], rdi
    mov [rsp + 8], rsi
    mov [rsp + 16], r8d
    mov dword [rsp + 20], 0
    mov dword [rsp + 24], 0
    mov dword [rsp + 28], 0
    mov qword [rsp + 32], 0
    mov dword [rsp + 40], 0
    mov dword [rsp + 44], 0
    mov dword [rsp + 48], 0
    mov dword [rsp + 52], 0
    mov dword [rsp + 56], 0

    mov r12, rdx                ; val
    mov r13, rcx                ; len

    ; If background-color only, must be a single valid color!
    test r8d, r8d
    jnz .shorthand
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rsp + 60]
    call css_parse_color
    test eax, eax
    jz .done
    mov rbx, [rsp + 0]
    mov eax, [rsp + 60]
    mov [rbx + NODE_STYLE_BG], eax
    test eax, 0xFF000000
    jz .bc_trans
    or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    jmp .done
.bc_trans:
    and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_HAS_BG
    jmp .done

.shorthand:
    xor r14, r14                ; pos
.tok_loop:
    cmp r14, r13
    jae .commit
    cmp byte [r12 + r14], ' '
    jbe .ws_inc
    mov r15, r14
    xor ecx, ecx                ; paren depth
.scan:
    cmp r14, r13
    jae .tend
    movzx eax, byte [r12 + r14]
    cmp al, '('
    jne .s_rp
    inc ecx
    jmp .s_inc
.s_rp:
    cmp al, ')'
    jne .s_sp
    test ecx, ecx
    jz .s_inc
    dec ecx
    jmp .s_inc
.s_sp:
    test ecx, ecx
    jnz .s_inc
    cmp al, ' '
    jbe .tend
.s_inc:
    inc r14
    jmp .scan
.ws_inc:
    inc r14
    jmp .tok_loop

.tend:
    mov rbx, r14
    sub rbx, r15                ; tok_len

    ; Check "url(...)"
    cmp rbx, 5
    jb .chk_none
    lea rdi, [r12 + r15]
    lea rsi, [rel cv_url_lp]
    mov edx, 4
    call str_casecmp
    test rax, rax
    jnz .chk_none
    cmp byte [r12 + r14 - 1], ')'
    jne .done
    ; Extract inner URL [r15+4 .. r14-1), trim ws & optional quotes
    lea rdi, [r12 + r15 + 4]
    lea rsi, [rbx - 5]
    call trim_ws
    cmp rdx, 2
    jb .url_st
    mov cl, [rax]
    cmp cl, '"'
    je .url_unq
    cmp cl, "'"
    jne .url_st
.url_unq:
    cmp [rax + rdx - 1], cl
    jne .url_st
    inc rax
    sub rdx, 2
.url_st:
    mov [rsp + 32], rax
    mov [rsp + 40], edx
    jmp .tok_loop

.chk_none:
    lea rdi, [r12 + r15]
    mov rsi, rbx
    lea rdx, [rel cv_none]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jz .chk_fixed
    mov dword [rsp + 28], 1
    jmp .tok_loop

.chk_fixed:
    lea rdi, [r12 + r15]
    mov rsi, rbx
    lea rdx, [rel cv_fixed]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jz .chk_norep
    or dword [rsp + 44], CEPM_BG_FIXED
    jmp .tok_loop

.chk_norep:
    lea rdi, [r12 + r15]
    mov rsi, rbx
    lea rdx, [rel cv_no_repeat]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jz .chk_col
    or dword [rsp + 44], CEPM_BG_NOREPEAT
    jmp .tok_loop

.chk_col:
    lea rdi, [r12 + r15]
    mov rsi, rbx
    lea rdx, [rsp + 60]
    call css_parse_color
    test eax, eax
    jz .chk_pos_len
    ; Strict CSS2.1: more than one color (e.g. "red pink") invalidates entire declaration!
    cmp dword [rsp + 20], 0
    jne .done
    mov dword [rsp + 20], 1
    mov eax, [rsp + 60]
    mov [rsp + 24], eax
    jmp .tok_loop

.chk_pos_len:
    lea rdi, [r12 + r15]
    mov rsi, rbx
    call css_parse_strict_signed_px
    test edx, edx
    jz .tok_loop                ; skip benign keywords like scroll/repeat/top/left/center
    mov ecx, [rsp + 48]
    cmp ecx, 2
    jae .tok_loop
    mov [rsp + 52 + rcx*4], eax
    inc dword [rsp + 48]
    jmp .tok_loop

.commit:
    mov rbx, [rsp + 0]          ; node
    mov r15, [rsp + 8]          ; ext
    ; CSS2.1 shorthand resets unspecified sub-properties!
    ; Color:
    cmp dword [rsp + 20], 0
    je .bg_no_col
    mov eax, [rsp + 24]
    mov [rbx + NODE_STYLE_BG], eax
    test eax, 0xFF000000
    jz .bg_clr_col
    or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    jmp .bg_img
.bg_no_col:
    ; If background: none or background: url(...) without color, clear solid bg color
    mov eax, [rsp + 28]
    or eax, [rsp + 40]
    jz .done
.bg_clr_col:
    and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_HAS_BG
    mov dword [rbx + NODE_STYLE_BG], 0

.bg_img:
    test r15, r15
    jz .done
    mov rax, [rsp + 32]
    mov [r15 + CE_BG_URL_PTR], rax
    mov eax, [rsp + 40]
    mov [r15 + CE_BG_URL_LEN], eax
    and dword [r15 + CE_POS_MASK], ~(CEPM_BG_FIXED | CEPM_BG_NOREPEAT)
    mov eax, [rsp + 44]
    or [r15 + CE_POS_MASK], eax
    mov eax, [rsp + 52]
    mov [r15 + CE_BG_POS_X], eax
    mov eax, [rsp + 56]
    mov [r15 + CE_BG_POS_Y], eax

.done:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: css_parse_font_shorthand(rdi=node, rsi=ext, rdx=val, rcx=len)
; Handles "font: inherit", "font: 12px sans-serif", "font: 10px/1 Verdana",
; "font: 2em/24px sans-serif", "font: 20em serif", "font: bold 14px ...".
; ============================================================================
css_parse_font_shorthand:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; node
    mov r15, rsi                ; ext
    mov r12, rdx                ; val
    mov r13, rcx                ; len

    ; Check "inherit"
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cv_inherit]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jz .scan_init
    ; Inherit font-size & line-height & weight & scale from parent
    mov rax, [rel g_css_cur_parent]
    test rax, rax
    jz .done
    mov cl, [rax + NODE_STYLE_WEIGHT]
    mov [rbx + NODE_STYLE_WEIGHT], cl
    mov cl, [rax + NODE_STYLE_ITALIC]
    mov [rbx + NODE_STYLE_ITALIC], cl
    mov cl, [rax + NODE_STYLE_SCALE]
    mov [rbx + NODE_STYLE_SCALE], cl
    mov rdx, [rel g_css_cur_pext]
    test rdx, rdx
    jz .done
    test r15, r15
    jz .done
    mov eax, [rdx + CE_FONT_SIZE]
    mov [r15 + CE_FONT_SIZE], eax
    mov eax, [rdx + CE_LINE_HEIGHT]
    mov [r15 + CE_LINE_HEIGHT], eax
    jmp .done

.scan_init:
    xor r14, r14
.tloop:
    cmp r14, r13
    jae .done
    cmp byte [r12 + r14], ' '
    jbe .tinc
    mov r8, r14
.tscan:
    cmp r14, r13
    jae .tend
    cmp byte [r12 + r14], ' '
    jbe .tend
    inc r14
    jmp .tscan
.tinc:
    inc r14
    jmp .tloop
.tend:
    mov r9, r14
    sub r9, r8                  ; tok_len

    ; Check bold / italic / normal
    push r8
    push r9
    lea rdi, [r12 + r8]
    mov rsi, r9
    lea rdx, [rel cv_bold]
    mov ecx, 4
    call str_eq_ci
    pop r9
    pop r8
    test eax, eax
    jz .chk_it
    mov byte [rbx + NODE_STYLE_WEIGHT], 1
    jmp .tloop
.chk_it:
    push r8
    push r9
    lea rdi, [r12 + r8]
    mov rsi, r9
    lea rdx, [rel cv_italic]
    mov ecx, 6
    call str_eq_ci
    pop r9
    pop r8
    test eax, eax
    jz .chk_sz
    mov byte [rbx + NODE_STYLE_ITALIC], 1
    jmp .tloop

.chk_sz:
    ; Check if token starts with digit or '.' -> font-size[/line-height]
    movzx eax, byte [r12 + r8]
    cmp al, '.'
    je .is_sz
    cmp al, '0'
    jb .tloop
    cmp al, '9'
    ja .tloop
.is_sz:
    ; Check for '/' separating font-size and line-height
    lea rdx, [r12 + r8]
    xor rcx, rcx
.find_sl:
    cmp rcx, r9
    jae .no_sl
    cmp byte [rdx + rcx], '/'
    je .has_sl
    inc rcx
    jmp .find_sl
.no_sl:
    lea rdi, [r12 + r8]
    mov rsi, r9
    call css_parse_strict_signed_px
    test edx, edx
    jz .tloop
    cmp eax, 1
    jl .tloop
    cmp eax, 512
    jle .fs_ok1
    mov eax, 512
.fs_ok1:
    test r15, r15
    jz .done
    mov [r15 + CE_FONT_SIZE], eax
    or dword [r15 + CE_POS_MASK], CEPM_FS_SET
    cmp eax, 22
    jge .fs_s2
    mov byte [rbx + NODE_STYLE_SCALE], 1
    jmp .done
.fs_s2:
    mov byte [rbx + NODE_STYLE_SCALE], 2
    jmp .done

.has_sl:
    ; Parse font-size [r8 .. r8+rcx) first
    push r8
    push r9
    push rcx
    lea rdi, [r12 + r8]
    mov rsi, rcx
    call css_parse_strict_signed_px
    pop rcx
    pop r9
    pop r8
    test edx, edx
    jz .tloop
    cmp eax, 1
    jl .tloop
    cmp eax, 512
    jle .fs_ok2
    mov eax, 512
.fs_ok2:
    test r15, r15
    jz .done
    mov [r15 + CE_FONT_SIZE], eax
    or dword [r15 + CE_POS_MASK], CEPM_FS_SET
    cmp eax, 22
    jge .fs2_s2
    mov byte [rbx + NODE_STYLE_SCALE], 1
    jmp .parse_lh
.fs2_s2:
    mov byte [rbx + NODE_STYLE_SCALE], 2

.parse_lh:
    ; Parse line-height [r8+rcx+1 .. r8+r9) (unitless multiplier OR length!)
    lea rdi, [r12 + r8]
    lea rdi, [rdi + rcx + 1]
    mov rsi, r9
    sub rsi, rcx
    dec rsi
    call css_parse_atom_len_ex
    cmp edx, 1
    je .lh_px
    cmp edx, 3
    jne .done
    ; Unitless multiplier (rax = factor * 1000): lh_px = (font_size * rax + 500) / 1000
    mov ecx, [r15 + CE_FONT_SIZE]
    imul rax, rcx
    add rax, 500
    xor edx, edx
    mov rcx, 1000
    div rcx
.lh_px:
    cmp eax, 1
    jl .done
    cmp eax, 512
    jle .lh_st
    mov eax, 512
.lh_st:
    mov [r15 + CE_LINE_HEIGHT], eax
    or dword [r15 + CE_POS_MASK], CEPM_LH_SET

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; css_parse_inline_prop(rdi=node_ptr, rsi=prop_ptr, rdx=prop_len, rcx=val_ptr, r8=val_len)
; ============================================================================
css_parse_inline_prop:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 280                ; [rsp..23]=tmp, [rsp+24..279]=var_expand_buf[256]
    mov rbx, rdi                ; node_ptr

    ; Trim prop
    mov rdi, rsi
    mov rsi, rdx
    push rcx
    push r8
    call trim_ws
    mov r12, rax                ; prop_ptr
    mov r13, rdx                ; prop_len
    pop r8
    pop rcx

    ; Trim val & strictly validate !important (reject "! error"!)
    mov rdi, rcx
    mov rsi, r8
    call strip_important_strict
    cmp ecx, -1
    je .done                    ; invalid ! token -> reject entire declaration!
    mov r14, rax                ; val_ptr
    mov r15, rdx                ; val_len

    test r13, r13
    jz .done
    test r15, r15
    jz .done

    ; CSS Custom Property definition: "--name: value"
    cmp r13, 3
    jb .chk_var_expand
    cmp byte [r12], '-'
    jne .chk_var_expand
    cmp byte [r12 + 1], '-'
    jne .chk_var_expand
    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    mov rcx, r15
    call css_set_var
    jmp .done

.chk_var_expand:
    ; ONLY expand var(--...) if "var(" actually appears (preserves long data: URIs!)
    cmp r15, 5
    jb .after_var_expand
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_var_lp]
    mov ecx, 4
    call str_find_substr_ci
    test rax, rax
    js .after_var_expand
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rsp + 24]
    mov ecx, 255
    call css_expand_vars
    lea r14, [rsp + 24]
    mov r15, rax
    mov rdi, r14
    mov rsi, r15
    call trim_ws
    mov r14, rax
    mov r15, rdx
    test r15, r15
    jz .done
.after_var_expand:

    ; --- color ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_color]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .do_color

    ; --- background-color / background ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_bg_color]
    mov ecx, 16
    call str_eq_ci
    test eax, eax
    jnz .do_bg_col
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_bg]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_bg
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_bg_image]
    mov ecx, 16
    call str_eq_ci
    test eax, eax
    jnz .do_bg

    ; --- display ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_display]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .do_display

    ; --- margin & margin-* ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_margin]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .do_margin
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_m_top]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_m_top
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_m_bot]
    mov ecx, 13
    call str_eq_ci
    test eax, eax
    jnz .do_m_bot
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_m_left]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .do_m_left
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_m_right]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .do_m_right

    ; --- padding & padding-* ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_padding]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .do_padding
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_p_top]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .do_p_top
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_p_bot]
    mov ecx, 14
    call str_eq_ci
    test eax, eax
    jnz .do_p_bot
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_p_left]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .do_p_left
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_p_right]
    mov ecx, 13
    call str_eq_ci
    test eax, eax
    jnz .do_p_right

    ; --- font / font-size / line-height / font-weight ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_font]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .do_font
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_font_size]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jnz .do_font_size
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_line_height]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .do_line_height
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_font_weight]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .do_font_weight

    ; --- font-style ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_font_style]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_font_style

    ; --- text-align ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_text_align]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_text_align

    ; --- border / per-side border / border-color / border-style / border-width / border-radius ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .do_border
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border_top]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_border_top
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border_right]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .do_border_right
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border_bot]
    mov ecx, 13
    call str_eq_ci
    test eax, eax
    jnz .do_border_bot
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border_left]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .do_border_left
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border_col]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .do_border_col
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border_style]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .do_border_style
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border_rad]
    mov ecx, 13
    call str_eq_ci
    test eax, eax
    jnz .do_border_rad

    ; --- text-decoration ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_text_dec]
    mov ecx, 15
    call str_eq_ci
    test eax, eax
    jnz .do_text_dec

    ; --- Flexbox properties ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_flex_dir]
    mov ecx, 14
    call str_eq_ci
    test eax, eax
    jnz .do_flex_dir
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_just_cont]
    mov ecx, 15
    call str_eq_ci
    test eax, eax
    jnz .do_just_cont
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_align_items]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .do_align_items
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_flex_wrap]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jnz .do_flex_wrap
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_flex_grow]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jnz .do_flex_grow
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_flex]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .do_flex_grow
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_gap]
    mov ecx, 3
    call str_eq_ci
    test eax, eax
    jnz .do_gap
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_col_gap]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_gap
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_row_gap]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .do_gap

    ; --- CSS Grid & Position properties ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_grid_cols]
    mov ecx, 21
    call str_eq_ci
    test eax, eax
    jnz .do_grid_cols
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_position]
    mov ecx, 8
    call str_eq_ci
    test eax, eax
    jnz .do_position
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_top]
    mov ecx, 3
    call str_eq_ci
    test eax, eax
    jnz .do_top
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_left]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .do_left
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_right]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .do_right
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_bottom]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .do_bottom
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_overflow]
    mov ecx, 8
    call str_eq_ci
    test eax, eax
    jnz .do_overflow
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_visibility]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_visibility
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_white_space]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .do_white_space
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_list_style]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_list_style
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_list_style_type]
    mov ecx, 15
    call str_eq_ci
    test eax, eax
    jnz .do_list_style

    ; --- CSS2.1/CSS3 box sizing & layout properties ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_width]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .do_width
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_min_width]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jnz .do_min_width
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_max_width]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jnz .do_max_width
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_height]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .do_height
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_min_height]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_min_height
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_max_height]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_max_height
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border_w]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .do_border_w
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_z_index]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .do_z_index
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_opacity]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .do_opacity
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_box_shadow]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_box_shadow
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_box_sizing]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .do_box_sizing
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_transform]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jnz .do_transform
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_float]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .do_float
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_clear]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .do_clear
    jmp .done

.do_color:
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call css_parse_color
    test eax, eax
    jz .done
    mov eax, [rsp]
    mov [rbx + NODE_STYLE_FG], eax
    or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_FG
    jmp .done

.do_bg_col:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    xor r8d, r8d                ; background-color (single color only)
    call css_parse_background
    jmp .done

.do_bg:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    mov r8d, 1                  ; full background shorthand
    call css_parse_background
    jmp .done

.do_display:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_none]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jz .d_blk
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_NONE
    jmp .done
.d_blk:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_block]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .set_blk
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_list_item]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jnz .set_blk
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_table]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .set_table
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_table_row]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jnz .set_table_row
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_table_cell]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .set_table_cell
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_flex]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .set_flex
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_inline_flex]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .set_flex
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_grid]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .set_grid
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_inline_grid]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .set_grid
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_inline]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jz .d_ib
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    jmp .done
.d_ib:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_inline_block]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jz .done
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    jmp .done
.set_table:
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_TABLE
    jmp .done
.set_table_row:
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_TABLE_ROW
    jmp .done
.set_table_cell:
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_TABLE_CELL
    jmp .done
.set_flex:
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_FLEX
    jmp .done
.set_grid:
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_GRID
    jmp .done
.set_blk:
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    ; Explicit display: block on <li> suppresses list bullet marker per CSS2.1!
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_LIST_NONE
    jmp .done

.do_margin:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rbx + NODE_STYLE_M_TOP]
    mov ecx, 1                  ; allow_signed = 1 (negative margins!)
    call parse_box_shorthand
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], (CEPM_MT_SET | CEPM_MB_SET)
    jmp .done
.do_m_top:
    mov rdi, r14
    mov rsi, r15
    call css_parse_strict_signed_px
    test edx, edx
    jz .done
    mov [rbx + NODE_STYLE_M_TOP], eax
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_MT_SET
    jmp .done
.do_m_bot:
    mov rdi, r14
    mov rsi, r15
    call css_parse_strict_signed_px
    test edx, edx
    jz .done
    mov [rbx + NODE_STYLE_M_BOT], eax
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_MB_SET
    jmp .done
.do_m_left:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_auto]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .ml_auto
    mov rdi, r14
    mov rsi, r15
    call css_parse_strict_signed_px
    test edx, edx
    jz .done
    mov [rbx + NODE_STYLE_M_LEFT], eax
    jmp .done
.ml_auto:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_MARGIN_AUTO
    jmp .done
.do_m_right:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_auto]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .ml_auto
    mov rdi, r14
    mov rsi, r15
    call css_parse_strict_signed_px
    test edx, edx
    jz .done
    mov [rbx + NODE_STYLE_M_RIGHT], eax
    jmp .done

.do_padding:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rbx + NODE_STYLE_P_TOP]
    xor ecx, ecx                ; allow_signed = 0
    call parse_box_shorthand
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], (CEPM_PT_SET | CEPM_PB_SET | CEPM_PL_SET | CEPM_PR_SET)
    jmp .done
.do_p_top:
    mov rdi, r14
    mov rsi, r15
    call css_parse_strict_signed_px
    test edx, edx
    jz .done
    test eax, eax
    js .done
    mov [rbx + NODE_STYLE_P_TOP], eax
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_PT_SET
    jmp .done
.do_p_bot:
    mov rdi, r14
    mov rsi, r15
    call css_parse_strict_signed_px
    test edx, edx
    jz .done
    test eax, eax
    js .done
    mov [rbx + NODE_STYLE_P_BOT], eax
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_PB_SET
    jmp .done
.do_p_left:
    mov rdi, r14
    mov rsi, r15
    call css_parse_strict_signed_px
    test edx, edx
    jz .done
    test eax, eax
    js .done
    mov [rbx + NODE_STYLE_P_LEFT], eax
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_PL_SET
    jmp .done
.do_p_right:
    mov rdi, r14
    mov rsi, r15
    call css_parse_strict_signed_px
    test edx, edx
    jz .done
    test eax, eax
    js .done
    mov [rbx + NODE_STYLE_P_RIGHT], eax
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_PR_SET
    jmp .done

.do_font:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    call css_parse_font_shorthand
    jmp .done

.do_font_size:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_strict_signed_px
    pop r8
    test edx, edx
    jz .done
    cmp eax, 1
    jl .done
    cmp eax, 512
    jle .dfs_ok
    mov eax, 512
.dfs_ok:
    mov [r8 + CE_FONT_SIZE], eax
    or dword [r8 + CE_POS_MASK], CEPM_FS_SET
    cmp eax, 22
    jge .dfs_s2
    mov byte [rbx + NODE_STYLE_SCALE], 1
    jmp .done
.dfs_s2:
    mov byte [rbx + NODE_STYLE_SCALE], 2
    jmp .done

.do_line_height:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_atom_len_ex
    pop r8
    cmp edx, 1
    je .dlh_px
    cmp edx, 3
    jne .done
    mov ecx, [r8 + CE_FONT_SIZE]
    test ecx, ecx
    jg .dlh_mul
    mov ecx, 16
.dlh_mul:
    imul rax, rcx
    add rax, 500
    xor edx, edx
    mov rcx, 1000
    div rcx
.dlh_px:
    cmp eax, 1
    jl .done
    cmp eax, 512
    jle .dlh_st
    mov eax, 512
.dlh_st:
    mov [r8 + CE_LINE_HEIGHT], eax
    or dword [r8 + CE_POS_MASK], CEPM_LH_SET
    jmp .done

.do_font_weight:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_bold]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .fw_bold
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_bolder]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .fw_bold
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_normal]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .fw_norm
    ; Numeric weight
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call dec_to_i64
    test rax, rax
    jz .done
    cmp qword [rsp], 600
    jge .fw_bold
.fw_norm:
    mov byte [rbx + NODE_STYLE_WEIGHT], 0
    jmp .done
.fw_bold:
    mov byte [rbx + NODE_STYLE_WEIGHT], 1
    jmp .done

.do_font_style:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_italic]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .fs_it
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_oblique]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .fs_it
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_normal]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jz .done
    mov byte [rbx + NODE_STYLE_ITALIC], 0
    jmp .done
.fs_it:
    mov byte [rbx + NODE_STYLE_ITALIC], 1
    jmp .done

.do_text_align:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_center]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jz .ta_r
    mov byte [rbx + NODE_STYLE_ALIGN], ALIGN_CENTER
    jmp .done
.ta_r:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_right]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jz .ta_l
    mov byte [rbx + NODE_STYLE_ALIGN], ALIGN_RIGHT
    jmp .done
.ta_l:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_left]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jz .done
    mov byte [rbx + NODE_STYLE_ALIGN], ALIGN_LEFT
    jmp .done

.do_border:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    mov r8d, 0x0F
    call css_parse_border_shorthand
    jmp .done
.do_border_top:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    mov r8d, 0x01
    call css_parse_border_shorthand
    jmp .done
.do_border_right:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    mov r8d, 0x02
    call css_parse_border_shorthand
    jmp .done
.do_border_bot:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    mov r8d, 0x04
    call css_parse_border_shorthand
    jmp .done
.do_border_left:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    mov r8d, 0x08
    call css_parse_border_shorthand
    jmp .done

.do_border_col:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    call css_parse_4side_color
    jmp .done

.do_border_style:
    mov rdi, rbx
    mov rsi, [rel g_css_cur_ext]
    mov rdx, r14
    mov rcx, r15
    call css_parse_4side_style
    jmp .done

.do_text_dec:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_underline]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jz .td_none
    or byte [rbx + NODE_STYLE_FLAGS], SFLAG_UNDERLINE
    jmp .done
.td_none:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_none]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jz .done
    and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_UNDERLINE
    jmp .done

.do_border_rad:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    cmp eax, 64
    jbe .br_ok
    mov eax, 64
.br_ok:
    mov [rbx + NODE_STYLE_RADIUS], al
    jmp .done

.do_flex_dir:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_column]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jz .fd_row
    mov byte [rbx + NODE_STYLE_FLEX_DIR], FLEX_DIR_COL
    jmp .done
.fd_row:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_row]
    mov ecx, 3
    call str_eq_ci
    test eax, eax
    jz .done
    mov byte [rbx + NODE_STYLE_FLEX_DIR], FLEX_DIR_ROW
    jmp .done

.do_just_cont:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_flex_start]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .jc_start
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_start]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .jc_start
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_center]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .jc_center
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_flex_end]
    mov ecx, 8
    call str_eq_ci
    test eax, eax
    jnz .jc_end
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_end]
    mov ecx, 3
    call str_eq_ci
    test eax, eax
    jnz .jc_end
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_space_between]
    mov ecx, 13
    call str_eq_ci
    test eax, eax
    jnz .jc_between
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_space_around]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .jc_around
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_space_evenly]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jz .done
.jc_around:
    mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_AROUND
    jmp .done
.jc_start:
    mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_START
    jmp .done
.jc_center:
    mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_CENTER
    jmp .done
.jc_end:
    mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_END
    jmp .done
.jc_between:
    mov byte [rbx + NODE_STYLE_FLEX_JUST], FLEX_JUST_BETWEEN
    jmp .done

.do_align_items:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_flex_start]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jnz .ai_start
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_start]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .ai_start
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_center]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .ai_center
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_flex_end]
    mov ecx, 8
    call str_eq_ci
    test eax, eax
    jnz .ai_end
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_end]
    mov ecx, 3
    call str_eq_ci
    test eax, eax
    jnz .ai_end
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_stretch]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jz .done
    mov byte [rbx + NODE_STYLE_FLEX_ALIGN], FLEX_ALIGN_STRETCH
    jmp .done
.ai_start:
    mov byte [rbx + NODE_STYLE_FLEX_ALIGN], FLEX_ALIGN_START
    jmp .done
.ai_center:
    mov byte [rbx + NODE_STYLE_FLEX_ALIGN], FLEX_ALIGN_CENTER
    jmp .done
.ai_end:
    mov byte [rbx + NODE_STYLE_FLEX_ALIGN], FLEX_ALIGN_END
    jmp .done

.do_flex_wrap:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_wrap]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jz .fw_nowrap
    or byte [rbx + NODE_STYLE_FLEX_GROW], 0x80
    jmp .done
.fw_nowrap:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_nowrap]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jz .done
    and byte [rbx + NODE_STYLE_FLEX_GROW], 0x7F
    jmp .done

.do_flex_grow:
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call dec_to_i64
    test rax, rax
    jz .done
    mov rax, [rsp]
    test rax, rax
    jns .fg_hi
    xor eax, eax
.fg_hi:
    cmp rax, 15
    jbe .fg_set
    mov eax, 15
.fg_set:
    mov cl, [rbx + NODE_STYLE_FLEX_GROW]
    and cl, 0x80
    or cl, al
    mov [rbx + NODE_STYLE_FLEX_GROW], cl
    jmp .done

.do_gap:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    cmp eax, 255
    jbe .gap_ok
    mov eax, 255
.gap_ok:
    mov [rbx + NODE_STYLE_FLEX_GAP], al
    jmp .done

.do_grid_cols:
    ; Parse repeat(N, ...) or count space-separated track tokens (respecting parens)
    cmp r15, 8
    jb .gc_tokens
    mov rdi, r14
    lea rsi, [rel cv_repeat_lp]
    mov edx, 7
    call str_casecmp
    test rax, rax
    jnz .gc_tokens
    ; Parse N after "repeat("
    lea rdi, [r14 + 7]
    lea rsi, [r15 - 7]
    call trim_ws
    mov rdi, rax
    mov rsi, rdx
    mov rdx, rsp
    call dec_to_i64
    test rax, rax
    jz .gc_tokens
    mov rax, [rsp]
    jmp .gc_store
.gc_tokens:
    xor rax, rax                ; count = 0
    xor rcx, rcx                ; pos = 0
    xor r8d, r8d                ; paren_depth = 0
    xor r9d, r9d                ; in_tok = 0
.gc_loop:
    cmp rcx, r15
    jae .gc_store
    movzx edx, byte [r14 + rcx]
    cmp dl, '('
    jne .gc_rp
    inc r8d
    jmp .gc_char
.gc_rp:
    cmp dl, ')'
    jne .gc_ws
    test r8d, r8d
    jz .gc_char
    dec r8d
    jmp .gc_char
.gc_ws:
    test r8d, r8d
    jnz .gc_char
    cmp dl, ' '
    ja .gc_char
    xor r9d, r9d
    inc rcx
    jmp .gc_loop
.gc_char:
    test r9d, r9d
    jnz .gc_next
    mov r9d, 1
    inc rax
.gc_next:
    inc rcx
    jmp .gc_loop
.gc_store:
    cmp rax, 1
    jge .gc_hi
    mov eax, 1
.gc_hi:
    cmp rax, 16
    jle .gc_wr
    mov eax, 16
.gc_wr:
    mov [rbx + NODE_GRID_COLS_OFF], al
    jmp .done

.do_position:
    and dword [rbx + NODE_FLAGS], ~(NFLAG_POS_FIXED | NFLAG_POS_STICKY | NFLAG_POS_ABS | NFLAG_POS_REL)
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_fixed]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .pos_fixed
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_sticky]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .pos_sticky
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_absolute]
    mov ecx, 8
    call str_eq_ci
    test eax, eax
    jnz .pos_abs
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_relative]
    mov ecx, 8
    call str_eq_ci
    test eax, eax
    jnz .pos_rel
    jmp .done
.pos_fixed:
    or dword [rbx + NODE_FLAGS], NFLAG_POS_FIXED
    jmp .done
.pos_sticky:
    or dword [rbx + NODE_FLAGS], NFLAG_POS_STICKY
    jmp .done
.pos_abs:
    or dword [rbx + NODE_FLAGS], NFLAG_POS_ABS
    jmp .done
.pos_rel:
    or dword [rbx + NODE_FLAGS], NFLAG_POS_REL
    jmp .done

.do_top:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_strict_signed_px
    pop r8
    test edx, edx
    jz .done
    mov [r8 + CE_TOP], eax
    or dword [r8 + CE_POS_MASK], CEPM_TOP
    jmp .done

.do_left:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_strict_signed_px
    pop r8
    test edx, edx
    jz .done
    mov [r8 + CE_LEFT], eax
    or dword [r8 + CE_POS_MASK], CEPM_LEFT
    jmp .done

.do_right:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_strict_signed_px
    pop r8
    test edx, edx
    jz .done
    mov [r8 + CE_RIGHT], eax
    or dword [r8 + CE_POS_MASK], CEPM_RIGHT
    jmp .done

.do_bottom:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_strict_signed_px
    pop r8
    test edx, edx
    jz .done
    mov [r8 + CE_BOTTOM], eax
    or dword [r8 + CE_POS_MASK], CEPM_BOTTOM
    jmp .done

.do_overflow:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_hidden]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jz .ov_clear
    or dword [rbx + NODE_FLAGS], NFLAG_OVERFLOW_HIDDEN
    jmp .done
.ov_clear:
    and dword [rbx + NODE_FLAGS], ~NFLAG_OVERFLOW_HIDDEN
    jmp .done

.do_visibility:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_hidden]
    mov ecx, 6
    push r8
    call str_eq_ci
    pop r8
    test eax, eax
    jz .vis_vis
    or dword [r8 + CE_POS_MASK], CEPM_VIS_HIDDEN
    jmp .done
.vis_vis:
    and dword [r8 + CE_POS_MASK], ~CEPM_VIS_HIDDEN
    jmp .done

.do_white_space:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    and dword [r8 + CE_POS_MASK], ~(CEPM_WS_PRE | CEPM_WS_NOWRAP)
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_pre]
    mov ecx, 3
    push r8
    call str_eq_ci
    pop r8
    test eax, eax
    jnz .ws_pre
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_nowrap]
    mov ecx, 6
    push r8
    call str_eq_ci
    pop r8
    test eax, eax
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_WS_NOWRAP
    jmp .done
.ws_pre:
    or dword [r8 + CE_POS_MASK], CEPM_WS_PRE
    jmp .done

.do_list_style:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_none]
    mov ecx, 4
    push r8
    call str_eq_ci
    pop r8
    test eax, eax
    jz .done
    or dword [r8 + CE_POS_MASK], CEPM_LIST_NONE
    jmp .done

.do_width:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_auto]
    mov ecx, 4
    push r8
    call str_eq_ci
    pop r8
    test eax, eax
    jz .dw_parse
    mov dword [r8 + CE_WIDTH], 0
    and dword [r8 + CE_POS_MASK], ~CEPM_WIDTH_ZERO
    jmp .done
.dw_parse:
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_atom_len_ex
    pop r8
    cmp edx, 1
    je .dw_px
    cmp edx, 2
    je .dw_pct
    jmp .done                   ; reject unitless non-zero (e.g. width: 200)!
.dw_px:
    test eax, eax
    js .done
    cmp eax, 4096
    jle .dw_px_ok
    mov eax, 4096
.dw_px_ok:
    mov [r8 + CE_WIDTH], eax
    test eax, eax
    jnz .dw_nz
    or dword [r8 + CE_POS_MASK], CEPM_WIDTH_ZERO
    jmp .done
.dw_nz:
    and dword [r8 + CE_POS_MASK], ~CEPM_WIDTH_ZERO
    jmp .done
.dw_pct:
    test eax, eax
    jle .done
    neg eax                     ; negative CE_WIDTH encodes -(pct * 100)
    mov [r8 + CE_WIDTH], eax
    and dword [r8 + CE_POS_MASK], ~CEPM_WIDTH_ZERO
    jmp .done

.do_min_width:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_strict_signed_px
    pop r8
    test edx, edx
    jz .done
    test eax, eax
    js .done
    mov [r8 + CE_MIN_W], eax
    jmp .done

.do_max_width:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_strict_signed_px
    pop r8
    test edx, edx
    jz .done
    test eax, eax
    js .done
    mov [r8 + CE_MAX_W], eax
    jmp .done

.do_height:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_auto]
    mov ecx, 4
    push r8
    call str_eq_ci
    pop r8
    test eax, eax
    jz .dh_parse
    mov dword [r8 + CE_HEIGHT], 0
    and dword [r8 + CE_POS_MASK], ~CEPM_HEIGHT_ZERO
    jmp .done
.dh_parse:
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_atom_len_ex
    pop r8
    cmp edx, 1
    jne .done                   ; percentage height on auto parent computes to auto (CSS2.1 10.5)!
    test eax, eax
    js .done
    cmp eax, 4096
    jle .dh_ok
    mov eax, 4096
.dh_ok:
    mov [r8 + CE_HEIGHT], eax
    test eax, eax
    jnz .dh_nz
    or dword [r8 + CE_POS_MASK], CEPM_HEIGHT_ZERO
    jmp .done
.dh_nz:
    and dword [r8 + CE_POS_MASK], ~CEPM_HEIGHT_ZERO
    jmp .done

.do_min_height:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_atom_len_ex
    pop r8
    cmp edx, 1
    jne .done                   ; percentage min-height on auto parent becomes 0 (CSS2.1 10.7)
    test eax, eax
    js .done
    mov [r8 + CE_MIN_H], eax
    jmp .done

.do_max_height:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    push r8
    call css_parse_atom_len_ex
    pop r8
    cmp edx, 1
    jne .done
    test eax, eax
    js .done
    mov [r8 + CE_MAX_H], eax
    jmp .done

.do_border_w:
    mov rdi, [rel g_css_cur_ext]
    mov rsi, r14
    mov rdx, r15
    call css_parse_4side_width
    jmp .done

.do_z_index:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    push r8
    call dec_to_i64
    pop r8
    test rax, rax
    jz .done
    mov eax, [rsp]
    mov [r8 + CE_Z_INDEX], eax
    jmp .done

.do_opacity:
    ; Parse 0..1 float -> store 0 for 1.0 (full opacity), 1..254 for translucent
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call dec_to_i64
    test rax, rax
    jz .done
    mov r8, [rsp]               ; integer part
    cmp r8, 1
    jge .op_full
    test r8, r8
    js .op_min
    ; Integer part == 0: check decimal point for tenths/hundredths
    xor r9d, r9d                ; hundredths (0..99)
    cmp rax, r15
    jae .op_min
    cmp byte [r14 + rax], '.'
    jne .op_min
    inc rax
    cmp rax, r15
    jae .op_min
    movzx ecx, byte [r14 + rax]
    sub ecx, '0'
    cmp ecx, 9
    ja .op_min
    imul r9d, ecx, 10
    inc rax
    cmp rax, r15
    jae .op_scale
    movzx ecx, byte [r14 + rax]
    sub ecx, '0'
    cmp ecx, 9
    ja .op_scale
    add r9d, ecx
.op_scale:
    ; alpha = (hundredths * 255) / 100
    imul eax, r9d, 255
    xor edx, edx
    mov ecx, 100
    div ecx
    cmp eax, 1
    jge .op_hi
    mov eax, 1
.op_hi:
    cmp eax, 254
    jle .op_store
    mov eax, 254
.op_store:
    mov [rbx + NODE_OPACITY_OFF], al
    jmp .done
.op_min:
    mov byte [rbx + NODE_OPACITY_OFF], 1
    jmp .done
.op_full:
    mov byte [rbx + NODE_OPACITY_OFF], 0
    jmp .done

.do_box_shadow:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_none]
    mov ecx, 4
    push r8
    call str_eq_ci
    pop r8
    test eax, eax
    jz .bs_parse
    and dword [rbx + NODE_FLAGS], ~NFLAG_HAS_SHADOW
    jmp .done
.bs_parse:
    or dword [rbx + NODE_FLAGS], NFLAG_HAS_SHADOW
    mov dword [r8 + CE_SHADOW_X], 3
    mov dword [r8 + CE_SHADOW_Y], 4
    mov dword [r8 + CE_SHADOW_BLUR], 6
    mov dword [r8 + CE_SHADOW_COL], 0x40000000
    ; Extract dx, dy, optional blur from leading numeric tokens
    xor r9, r9                  ; pos
    xor r10d, r10d              ; num_idx (0=dx, 1=dy, 2=blur)
.bs_loop:
    cmp r10d, 3
    jae .bs_color
.bs_ws:
    cmp r9, r15
    jae .bs_color
    cmp byte [r14 + r9], ' '
    ja .bs_tok
    inc r9
    jmp .bs_ws
.bs_tok:
    mov r11, r9
.bs_scan:
    cmp r9, r15
    jae .bs_tend
    cmp byte [r14 + r9], ' '
    jbe .bs_tend
    inc r9
    jmp .bs_scan
.bs_tend:
    movzx eax, byte [r14 + r11]
    cmp al, '-'
    je .bs_num
    cmp al, '0'
    jb .bs_color
    cmp al, '9'
    ja .bs_color
.bs_num:
    push r8
    push r9
    push r10
    lea rdi, [r14 + r11]
    mov rsi, r9
    sub rsi, r11
    call css_parse_signed_length
    pop r10
    pop r9
    pop r8
    mov [r8 + CE_SHADOW_X + r10*4], eax
    inc r10d
    jmp .bs_loop
.bs_color:
    push r8
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    add rdx, 8
    call scan_shorthand_color
    pop r8
    test eax, eax
    jz .done
    mov eax, [rsp]
    mov [r8 + CE_SHADOW_COL], eax
    jmp .done

.do_box_sizing:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_border_box]
    mov ecx, 10
    call str_eq_ci
    test eax, eax
    jz .bsz_content
    or dword [rbx + NODE_FLAGS], NFLAG_BOX_BORDER
    jmp .done
.bsz_content:
    and dword [rbx + NODE_FLAGS], ~NFLAG_BOX_BORDER
    jmp .done

.do_transform:
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .done
    ; Scan for translate(x,y), translateX(x), translateY(y)
    xor r9, r9
.tr_scan:
    lea rax, [r9 + 10]
    cmp rax, r15
    ja .done
    push r8
    push r9
    lea rdi, [r14 + r9]
    lea rsi, [rel cv_translate_lp]
    mov edx, 10
    call str_casecmp
    pop r9
    pop r8
    test rax, rax
    jz .tr_xy
    lea rax, [r9 + 11]
    cmp rax, r15
    ja .tr_next
    push r8
    push r9
    lea rdi, [r14 + r9]
    lea rsi, [rel cv_translatex_lp]
    mov edx, 11
    call str_casecmp
    pop r9
    pop r8
    test rax, rax
    jz .tr_x
    push r8
    push r9
    lea rdi, [r14 + r9]
    lea rsi, [rel cv_translatey_lp]
    mov edx, 11
    call str_casecmp
    pop r9
    pop r8
    test rax, rax
    jz .tr_y
.tr_next:
    inc r9
    jmp .tr_scan

.tr_xy:
    add r9, 10
    mov r10, r9
.tr_fcm:
    cmp r10, r15
    jae .done
    mov al, [r14 + r10]
    cmp al, ','
    je .tr_got_cm
    cmp al, ')'
    je .tr_only_x
    inc r10
    jmp .tr_fcm
.tr_only_x:
    push r8
    lea rdi, [r14 + r9]
    mov rsi, r10
    sub rsi, r9
    call css_parse_signed_length
    pop r8
    mov [r8 + CE_TX], eax
    jmp .done
.tr_got_cm:
    push r8
    push r10
    lea rdi, [r14 + r9]
    mov rsi, r10
    sub rsi, r9
    call css_parse_signed_length
    pop r10
    pop r8
    mov [r8 + CE_TX], eax
    lea r9, [r10 + 1]
    mov r10, r9
.tr_frp:
    cmp r10, r15
    jae .tr_eval_y
    cmp byte [r14 + r10], ')'
    je .tr_eval_y
    inc r10
    jmp .tr_frp
.tr_eval_y:
    push r8
    lea rdi, [r14 + r9]
    mov rsi, r10
    sub rsi, r9
    call css_parse_signed_length
    pop r8
    mov [r8 + CE_TY], eax
    jmp .done

.tr_x:
    add r9, 11
    mov r10, r9
.trx_rp:
    cmp r10, r15
    jae .trx_ev
    cmp byte [r14 + r10], ')'
    je .trx_ev
    inc r10
    jmp .trx_rp
.trx_ev:
    push r8
    lea rdi, [r14 + r9]
    mov rsi, r10
    sub rsi, r9
    call css_parse_signed_length
    pop r8
    mov [r8 + CE_TX], eax
    jmp .done

.tr_y:
    add r9, 11
    mov r10, r9
.try_rp:
    cmp r10, r15
    jae .try_ev
    cmp byte [r14 + r10], ')'
    je .try_ev
    inc r10
    jmp .try_rp
.try_ev:
    push r8
    lea rdi, [r14 + r9]
    mov rsi, r10
    sub rsi, r9
    call css_parse_signed_length
    pop r8
    mov [r8 + CE_TY], eax
    jmp .done

.do_float:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_left]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .fl_left
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_right]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .fl_right
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_inherit]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .fl_inherit
    and dword [rbx + NODE_FLAGS], ~(NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT)
    jmp .done
.fl_inherit:
    mov rax, [rel g_css_cur_parent]
    test rax, rax
    jz .done
    mov eax, [rax + NODE_FLAGS]
    and eax, (NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT)
    and dword [rbx + NODE_FLAGS], ~(NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT)
    or [rbx + NODE_FLAGS], eax
    jmp .done
.fl_left:
    and dword [rbx + NODE_FLAGS], ~NFLAG_FLOAT_RIGHT
    or dword [rbx + NODE_FLAGS], NFLAG_FLOAT_LEFT
    jmp .done
.fl_right:
    and dword [rbx + NODE_FLAGS], ~NFLAG_FLOAT_LEFT
    or dword [rbx + NODE_FLAGS], NFLAG_FLOAT_RIGHT
    jmp .done

.do_clear:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_none]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .cl_none
    or dword [rbx + NODE_FLAGS], NFLAG_CLEAR_BOTH
    jmp .done
.cl_none:
    and dword [rbx + NODE_FLAGS], ~NFLAG_CLEAR_BOTH

.done:
    add rsp, 280
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_strip_val_comments(rdi=src, rsi=len, rdx=dst, rcx=cap) -> rax=out_len
; Copies declaration value to dst replacing /*...*/ comments with a single space.
; If no "/*" exists, caller can skip copying (preserves long data: URIs!).
; ============================================================================
css_strip_val_comments:
    xor r8, r8                  ; in
    xor r9, r9                  ; out
    xor r10d, r10d              ; quote char
.loop:
    cmp r8, rsi
    jae .done
    movzx eax, byte [rdi + r8]
    test r10d, r10d
    jnz .in_q
    cmp al, '"'
    je .set_q
    cmp al, "'"
    je .set_q
    cmp al, '/'
    jne .emit
    lea r11, [r8 + 1]
    cmp r11, rsi
    jae .emit
    cmp byte [rdi + r11], '*'
    jne .emit
    ; Skip /* ... */ (backslash does NOT escape */ in CSS2.1!)
    add r8, 2
.cmt:
    lea r11, [r8 + 1]
    cmp r11, rsi
    jae .done
    cmp byte [rdi + r8], '*'
    jne .cmt_inc
    cmp byte [rdi + r11], '/'
    jne .cmt_inc
    add r8, 2
    ; Emit single separating space
    cmp r9, rcx
    jae .loop
    mov byte [rdx + r9], ' '
    inc r9
    jmp .loop
.cmt_inc:
    inc r8
    jmp .cmt
.set_q:
    mov r10d, eax
    jmp .emit
.in_q:
    cmp eax, r10d
    jne .emit
    xor r10d, r10d
.emit:
    cmp r9, rcx
    jae .inc
    mov [rdx + r9], al
    inc r9
.inc:
    inc r8
    jmp .loop
.done:
    mov rax, r9
    ret

; ============================================================================
; Internal: css_apply_decls_mode(rdi=node_ptr, rsi=decl_ptr, rdx=decl_len, ecx=imp_mode)
; imp_mode: 0=normal only, 1=!important only, 2=all declarations.
; Handles CSS2.1 /*...*/ comments everywhere, strings, parens, and backslash escapes!
; ============================================================================
css_apply_decls:
    mov ecx, 2
css_apply_decls_mode:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 4120               ; [rsp+0]=imp_mode, [rsp+8]=val_ptr, [rsp+16]=val_len,
                                ; [rsp+24..4119]=clean_val_buf[4096]
    mov [rsp + 0], ecx
    mov rbx, rdi                ; node_ptr
    mov r12, rsi                ; decl_ptr
    mov r13, rdx                ; decl_len
    xor r14, r14                ; pos = 0

.loop:
    cmp r14, r13
    jae .done
    ; Skip whitespace, semicolons, and /*...*/ comments
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .inc
    cmp al, ';'
    je .inc
    cmp al, '/'
    jne .prop_start
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .prop_start
    cmp byte [r12 + rcx], '*'
    jne .prop_start
    add r14, 2
.skip_cmt:
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .done
    cmp byte [r12 + r14], '*'
    jne .sc_inc
    cmp byte [r12 + rcx], '/'
    jne .sc_inc
    add r14, 2
    jmp .loop
.sc_inc:
    inc r14
    jmp .skip_cmt

.inc:
    inc r14
    jmp .loop

.prop_start:
    mov r15, r14                ; prop_start
.find_colon:
    cmp r14, r13
    jae .done
    movzx eax, byte [r12 + r14]
    cmp al, ':'
    je .got_colon
    cmp al, ';'
    je .inc
    inc r14
    jmp .find_colon

.got_colon:
    mov r8, r14
    sub r8, r15                 ; prop_len
    inc r14                     ; skip ':'
    mov r9, r14                 ; val_start
    xor ecx, ecx                ; paren depth
    xor edx, edx                ; quote char
    xor r11d, r11d              ; has_comment = 0
.find_semi:
    cmp r14, r13
    jae .got_val
    movzx eax, byte [r12 + r14]
    test edx, edx
    jnz .fs_in_q
    cmp al, '\'
    jne .fs_no_esc
    ; Backslash escape: skip next byte safely (handles error: \};)
    add r14, 2
    jmp .find_semi
.fs_no_esc:
    cmp al, '"'
    je .fs_set_q
    cmp al, "'"
    je .fs_set_q
    cmp al, '/'
    jne .fs_no_cmt
    lea r10, [r14 + 1]
    cmp r10, r13
    jae .fs_no_cmt
    cmp byte [r12 + r10], '*'
    jne .fs_no_cmt
    mov r11d, 1
    add r14, 2
.fs_cmt:
    lea r10, [r14 + 1]
    cmp r10, r13
    jae .got_val
    cmp byte [r12 + r14], '*'
    jne .fs_cmt_inc
    cmp byte [r12 + r10], '/'
    jne .fs_cmt_inc
    add r14, 2
    jmp .find_semi
.fs_cmt_inc:
    inc r14
    jmp .fs_cmt
.fs_no_cmt:
    cmp al, '('
    jne .fs_chk_rp
    inc ecx
    jmp .fs_inc
.fs_chk_rp:
    cmp al, ')'
    jne .fs_chk_semi
    test ecx, ecx
    jz .fs_inc
    dec ecx
    jmp .fs_inc
.fs_chk_semi:
    test ecx, ecx
    jnz .fs_inc
    cmp al, ';'
    je .got_val
    jmp .fs_inc
.fs_set_q:
    mov edx, eax
    jmp .fs_inc
.fs_in_q:
    cmp al, '\'
    jne .fs_qend
    add r14, 2
    jmp .find_semi
.fs_qend:
    cmp eax, edx
    jne .fs_inc
    xor edx, edx
.fs_inc:
    inc r14
    jmp .find_semi

.got_val:
    mov r10, r14
    sub r10, r9                 ; raw val_len
    lea rax, [r12 + r9]         ; raw val_ptr
    test r11d, r11d
    jz .val_clean
    ; Strip inline /*...*/ comments into stack buffer [rsp+24..4119]
    push r8
    mov rdi, rax
    mov rsi, r10
    lea rdx, [rsp + 24 + 8]
    mov ecx, 4095
    call css_strip_val_comments
    pop r8
    mov r10, rax
    lea rax, [rsp + 24]
.val_clean:
    ; Check !important status & filter by imp_mode
    push r8
    mov rdi, rax
    mov rsi, r10
    call strip_important_strict
    pop r8
    cmp ecx, -1
    je .loop                    ; invalid ! token -> drop declaration!
    mov r11d, [rsp + 0]         ; imp_mode
    cmp r11d, 2
    je .call_prop
    cmp ecx, r11d
    jne .loop                   ; wrong pass (normal vs !important)
.call_prop:
    mov r9, rdx                 ; val_len from strip_important_strict!
    mov rdi, rbx
    lea rsi, [r12 + r15]
    mov rdx, r8                 ; prop_len
    mov rcx, rax                ; val_ptr
    mov r8, r9                  ; val_len
    call css_parse_inline_prop
    jmp .loop

.done:
    add rsp, 4120
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: css_strip_pseudo(rdi=sel_ptr, rsi=sel_len) -> eax=pseudo(0|1|2), rdx=new_len
; Strips trailing ::before / :before (->1) or ::after / :after (->2).
; ============================================================================
css_strip_pseudo:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    cmp r12, 8
    jb .chk_b1
    lea rdi, [rbx + r12 - 8]
    lea rsi, [rel cv_before2]
    mov edx, 8
    call str_casecmp
    test rax, rax
    jnz .chk_b1
    sub r12, 8
    mov eax, 1
    jmp .ret
.chk_b1:
    cmp r12, 7
    jb .chk_a1
    lea rdi, [rbx + r12 - 7]
    lea rsi, [rel cv_before1]
    mov edx, 7
    call str_casecmp
    test rax, rax
    jnz .chk_a2
    sub r12, 7
    mov eax, 1
    jmp .ret
.chk_a2:
    lea rdi, [rbx + r12 - 7]
    lea rsi, [rel cv_after2]
    mov edx, 7
    call str_casecmp
    test rax, rax
    jnz .chk_a1
    sub r12, 7
    mov eax, 2
    jmp .ret
.chk_a1:
    cmp r12, 6
    jb .none
    lea rdi, [rbx + r12 - 6]
    lea rsi, [rel cv_after1]
    mov edx, 6
    call str_casecmp
    test rax, rax
    jnz .none
    sub r12, 6
    mov eax, 2
    jmp .ret
.none:
    xor eax, eax
.ret:
    mov rdx, r12
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_eval_media(rdi=cond_ptr, rsi=cond_len) -> eax = 1 match, 0 skip
; Evaluates @media (max-width: Npx), (min-width: Npx), (prefers-color-scheme: light|dark), print.
; ============================================================================
css_eval_media:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    mov ebx, [rel g_css_vp_width]
    test ebx, ebx
    jnz .vp_ok
    mov ebx, ASSEMBLIUM_DEFAULT_W
.vp_ok:
    xor r14, r14
.scan:
    cmp r14, r13
    jae .match
    ; Check "print"
    lea rax, [r14 + 5]
    cmp rax, r13
    ja .chk_mw
    lea rdi, [r12 + r14]
    lea rsi, [rel cv_print]
    mov edx, 5
    call str_casecmp
    test rax, rax
    jz .no_match
.chk_mw:
    ; Check "max-width"
    lea rax, [r14 + 9]
    cmp rax, r13
    ja .chk_pcs
    lea rdi, [r12 + r14]
    lea rsi, [rel cv_max_width_c]
    mov edx, 9
    call str_casecmp
    test rax, rax
    jz .eval_maxw
    lea rdi, [r12 + r14]
    lea rsi, [rel cv_min_width_c]
    mov edx, 9
    call str_casecmp
    test rax, rax
    jz .eval_minw
.chk_pcs:
    ; Check "prefers-color-scheme"
    lea rax, [r14 + 20]
    cmp rax, r13
    ja .next
    lea rdi, [r12 + r14]
    lea rsi, [rel cv_prefers_cs]
    mov edx, 20
    call str_casecmp
    test rax, rax
    jz .eval_pcs
.next:
    inc r14
    jmp .scan

.eval_maxw:
    add r14, 9
    call .find_colon_val
    cmp ebx, eax
    jg .no_match                ; viewport > max-width -> skip!
    jmp .scan

.eval_minw:
    add r14, 9
    call .find_colon_val
    cmp ebx, eax
    jl .no_match                ; viewport < min-width -> skip!
    jmp .scan

.eval_pcs:
    ; Default color scheme is light; "dark" skips, "light" matches
    add r14, 20
.pcs_loop:
    cmp r14, r13
    jae .match
    cmp byte [r12 + r14], ')'
    je .next
    lea rax, [r14 + 4]
    cmp rax, r13
    ja .pcs_inc
    lea rdi, [r12 + r14]
    lea rsi, [rel cv_dark]
    mov edx, 4
    call str_casecmp
    test rax, rax
    jz .no_match
.pcs_inc:
    inc r14
    jmp .pcs_loop

; Local helper: scan after r14 for ':' then parse length up to ')'
.find_colon_val:
.fc_c:
    cmp r14, r13
    jae .fc_zero
    cmp byte [r12 + r14], ':'
    je .fc_val
    inc r14
    jmp .fc_c
.fc_val:
    inc r14
    mov r8, r14
.fc_rp:
    cmp r14, r13
    jae .fc_parse
    cmp byte [r12 + r14], ')'
    je .fc_parse
    inc r14
    jmp .fc_rp
.fc_parse:
    lea rdi, [r12 + r8]
    mov rsi, r14
    sub rsi, r8
    call css_parse_dim_px
    ret
.fc_zero:
    xor eax, eax
    ret

.match:
    mov eax, 1
    jmp .done
.no_match:
    xor eax, eax
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_fontface_body(rdi=body_ptr, rsi=body_len)
; Extracts first url(...) from @font-face { src: url(...); } into g_fontface_url.
; ============================================================================
css_parse_fontface_body:
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    xor rbx, rbx
.scan:
    lea rax, [rbx + 4]
    cmp rax, r13
    ja .done
    lea rdi, [r12 + rbx]
    lea rsi, [rel cv_url_lp]
    mov edx, 4
    call str_casecmp
    test rax, rax
    jz .found_url
    inc rbx
    jmp .scan
.found_url:
    add rbx, 4
    mov r8, rbx
.find_rp:
    cmp rbx, r13
    jae .done
    cmp byte [r12 + rbx], ')'
    je .got_rp
    inc rbx
    jmp .find_rp
.got_rp:
    lea rdi, [r12 + r8]
    mov rsi, rbx
    sub rsi, r8
    call trim_ws
    mov r8, rax
    mov r9, rdx
    ; Strip optional matching quotes ('...' or "...")
    cmp r9, 2
    jb .store
    mov al, [r8]
    cmp al, '"'
    je .strip_q
    cmp al, "'"
    jne .store
.strip_q:
    cmp [r8 + r9 - 1], al
    jne .store
    inc r8
    sub r9, 2
.store:
    test r9, r9
    jz .done
    cmp r9, 511
    jbe .len_ok
    mov r9, 511
.len_ok:
    lea rdi, [rel g_fontface_url]
    mov rsi, r8
    mov rdx, r9
    push r9
    call mem_copy
    pop r9
    lea rax, [rel g_fontface_url]
    mov byte [rax + r9], 0
    mov [rel g_fontface_url_len], r9d
.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_extract_content(rdi=decl_ptr, rsi=decl_len, rdx=out_ptr_ptr, rcx=out_len_ptr) -> eax=1/0
; Extracts quoted string from content: "..." or content: '...' for ::before/::after.
; ============================================================================
css_extract_content:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    xor rbx, rbx
.scan:
    lea rax, [rbx + 7]
    cmp rax, r13
    ja .miss
    lea rdi, [r12 + rbx]
    lea rsi, [rel cp_content]
    mov edx, 7
    call str_casecmp
    test rax, rax
    jz .found_key
    inc rbx
    jmp .scan
.found_key:
    add rbx, 7
.f_colon:
    cmp rbx, r13
    jae .miss
    cmp byte [r12 + rbx], ':'
    je .f_quote
    inc rbx
    jmp .f_colon
.f_quote:
    inc rbx
.fq_loop:
    cmp rbx, r13
    jae .miss
    movzx eax, byte [r12 + rbx]
    cmp al, ';'
    je .miss
    cmp al, '"'
    je .got_q
    cmp al, "'"
    je .got_q
    inc rbx
    jmp .fq_loop
.got_q:
    mov dl, al                  ; quote char
    inc rbx
    mov r8, rbx                 ; str_start
.fq_end:
    cmp rbx, r13
    jae .miss
    cmp [r12 + rbx], dl
    je .got_str
    inc rbx
    jmp .fq_end
.got_str:
    lea rax, [r12 + r8]
    mov [r14], rax
    mov rax, rbx
    sub rax, r8
    mov [r15], eax
    mov eax, 1
    jmp .ret
.miss:
    xor eax, eax
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_apply_pseudo_decls(rdi=node_ptr, rsi=ext_ptr, edx=pseudo(1|2),
;                                  rcx=decl_ptr, r8=decl_len)
; Evaluates ::before / ::after declarations into CE_BEFORE_*/CE_BEF_* or
; CE_AFTER_*/CE_AFT_* using a temporary DomNode+CssExt on the stack!
; ============================================================================
css_apply_pseudo_decls:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 440                ; [rsp+0..127]=tmp_node(128), [rsp+128..383]=tmp_ext(256),
                                ; [rsp+384]=host_ext, [rsp+392]=pseudo, [rsp+400]=decl_ptr,
                                ; [rsp+408]=decl_len, [rsp+416]=saved_cur_ext
    mov [rsp + 384], rsi        ; host_ext
    mov [rsp + 392], edx        ; pseudo (1=before, 2=after)
    mov [rsp + 400], rcx        ; decl_ptr
    mov [rsp + 408], r8         ; decl_len
    mov r12, rdi                ; host_node
    mov r13, rsi                ; host_ext
    test r13, r13
    jz .done

    ; Extract text content if present (content: "..." or content: '')
    cmp edx, 1
    jne .ex_aft
    lea rdx, [r13 + CE_BEFORE_PTR]
    lea rcx, [r13 + CE_BEFORE_LEN]
    jmp .ex_go
.ex_aft:
    lea rdx, [r13 + CE_AFTER_PTR]
    lea rcx, [r13 + CE_AFTER_LEN]
.ex_go:
    mov rdi, [rsp + 400]
    mov rsi, [rsp + 408]
    call css_extract_content
    test eax, eax
    jz .done                    ; CSS2.1: ::before/::after without content generates no box!

    ; Zero temporary DomNode(128) + CssExt(256) and inherit host font-size + fg color
    mov rdi, rsp
    mov esi, 384
    call mem_zero
    mov eax, [r12 + NODE_STYLE_FG]
    mov [rsp + NODE_STYLE_FG], eax
    mov eax, [r13 + CE_FONT_SIZE]
    mov [rsp + 128 + CE_FONT_SIZE], eax

    ; Temporarily bind g_css_cur_ext = &tmp_ext and run css_apply_decls on tmp_node
    mov rax, [rel g_css_cur_ext]
    mov [rsp + 416], rax
    lea rax, [rsp + 128]
    mov [rel g_css_cur_ext], rax

    mov rdi, rsp
    mov rsi, [rsp + 400]
    mov rdx, [rsp + 408]
    mov ecx, 2
    call css_apply_decls_mode

    mov rax, [rsp + 416]
    mov [rel g_css_cur_ext], rax

    ; Copy effective per-side borders + bg + height into CE_BEF_* or CE_AFT_*
    lea r14, [rsp + 128]        ; tmp_ext
    ; Zero widths for any side whose explicit style was none
    mov r8d, [r14 + CE_BDR_STYLE_MASK]
    xor ecx, ecx
.ps_zero:
    cmp ecx, 4
    jae .ps_copy
    mov eax, 16
    shl eax, cl
    test r8d, eax
    jz .ps_znext
    mov eax, 1
    shl eax, cl
    test r8d, eax
    jnz .ps_znext
    mov dword [r14 + CE_BT_W + rcx*4], 0
.ps_znext:
    inc ecx
    jmp .ps_zero

.ps_copy:
    ; Check if pseudo-box has any border or background
    mov eax, [r14 + CE_BT_W]
    or eax, [r14 + CE_BR_W]
    or eax, [r14 + CE_BB_W]
    or eax, [r14 + CE_BL_W]
    movzx ecx, byte [rsp + NODE_STYLE_FLAGS]
    and ecx, SFLAG_HAS_BG
    or eax, ecx
    jz .done

    cmp dword [rsp + 392], 1
    jne .dst_aft
    or dword [r13 + CE_POS_MASK], CEPM_BEF_BOX
    lea r15, [r13 + CE_BEF_BT_W]
    jmp .do_copy
.dst_aft:
    or dword [r13 + CE_POS_MASK], CEPM_AFT_BOX
    lea r15, [r13 + CE_AFT_BT_W]
.do_copy:
    mov eax, [r14 + CE_BT_W]
    mov [r15 + 0], eax
    mov eax, [r14 + CE_BR_W]
    mov [r15 + 4], eax
    mov eax, [r14 + CE_BB_W]
    mov [r15 + 8], eax
    mov eax, [r14 + CE_BL_W]
    mov [r15 + 12], eax
    mov eax, [r14 + CE_BT_COL]
    mov [r15 + 16], eax
    mov eax, [r14 + CE_BR_COL]
    mov [r15 + 20], eax
    mov eax, [r14 + CE_BB_COL]
    mov [r15 + 24], eax
    mov eax, [r14 + CE_BL_COL]
    mov [r15 + 28], eax
    mov eax, [rsp + NODE_STYLE_BG]
    test byte [rsp + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    jnz .st_bg
    xor eax, eax
.st_bg:
    mov [r15 + 32], eax
    mov eax, [r14 + CE_HEIGHT]
    mov [r15 + 36], eax

.done:
    add rsp, 440
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: css_calc_specificity(rdi=sel_ptr, rsi=sel_len) -> eax = spec (or -1 if invalid)
; Full CSS2.1 selector validator & specificity calculator:
;  - Supports tag (+1), .class (+10), #id (+100), [attr]/[attr=v]/[attr~=v] (+10),
;    :link/:root/:first-child (+10), *, >, +, ~.
;  - Strictly rejects invalid selectors: stray ';', '{', '}', '\' outside [...],
;    unbalanced '[', invalid '[attr=a b]' or '[attr="a" "b"]', :hover/:visited/:focus!
; ============================================================================
css_calc_specificity:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi                ; sel_ptr
    mov r13, rsi                ; sel_len
    xor r14d, r14d              ; spec = 0
    xor rbx, rbx                ; i = 0
    mov edx, 1                  ; expect_tag_start = 1

.loop:
    cmp rbx, r13
    jae .done
    movzx eax, byte [r12 + rbx]
    cmp al, ';'
    je .reject
    cmp al, '{'
    je .reject
    cmp al, '}'
    je .reject
    cmp al, '\'
    je .reject                  ; escaped leading/ident char (e.g. \.parser) rejected
    cmp al, '['
    je .attr_sel
    cmp al, ':'
    je .pseudo_sel
    cmp al, '#'
    je .id
    cmp al, '.'
    je .cls
    cmp al, ' '
    jbe .sep
    cmp al, '>'
    je .sep
    cmp al, '+'
    je .sep
    cmp al, '~'
    je .sep
    cmp al, '*'
    je .star
    test edx, edx
    jz .next
    add r14d, 1
    xor edx, edx
    jmp .next

.id:
    add r14d, 100
    xor edx, edx
    jmp .next
.cls:
    add r14d, 10
    xor edx, edx
    jmp .next
.star:
    xor edx, edx
    jmp .next
.sep:
    mov edx, 1
.next:
    inc rbx
    jmp .loop

    ; Validate [...] attribute selector strictly
.attr_sel:
    inc rbx                     ; skip '['
    add r14d, 10
    xor edx, edx
    ; Skip leading ws & attr name
.as_ws1:
    cmp rbx, r13
    jae .reject
    cmp byte [r12 + rbx], ' '
    ja .as_name
    inc rbx
    jmp .as_ws1
.as_name:
    mov r8, rbx
.as_nscan:
    cmp rbx, r13
    jae .reject
    movzx eax, byte [r12 + rbx]
    cmp al, ']'
    je .as_close
    cmp al, '='
    je .as_op
    cmp al, '~'
    je .as_op
    cmp al, ' '
    jbe .as_ws2
    inc rbx
    jmp .as_nscan
.as_ws2:
    cmp rbx, r13
    jae .reject
    movzx eax, byte [r12 + rbx]
    cmp al, ']'
    je .as_close
    cmp al, '='
    je .as_op
    cmp al, '~'
    je .as_op
    cmp al, ' '
    ja .reject
    inc rbx
    jmp .as_ws2
.as_op:
    cmp rbx, r8
    je .reject
    cmp byte [r12 + rbx], '~'
    jne .as_eq
    inc rbx
    cmp rbx, r13
    jae .reject
    cmp byte [r12 + rbx], '='
    jne .reject
.as_eq:
    inc rbx
.as_vws:
    cmp rbx, r13
    jae .reject
    cmp byte [r12 + rbx], ' '
    ja .as_val
    inc rbx
    jmp .as_vws
.as_val:
    movzx eax, byte [r12 + rbx]
    cmp al, '"'
    je .as_q
    cmp al, "'"
    je .as_q
    ; Unquoted IDENT value (allows \x escape; rejects unescaped space + extra token!)
.as_unq:
    cmp rbx, r13
    jae .reject
    movzx eax, byte [r12 + rbx]
    cmp al, ']'
    je .as_close
    cmp al, ' '
    jbe .as_tail
    cmp al, '"'
    je .reject
    cmp al, "'"
    je .reject
    cmp al, '\'
    jne .as_uinc
    inc rbx
    cmp rbx, r13
    jae .reject
.as_uinc:
    inc rbx
    jmp .as_unq
.as_q:
    mov cl, al
    inc rbx
.as_ql:
    cmp rbx, r13
    jae .reject
    movzx eax, byte [r12 + rbx]
    cmp al, cl
    je .as_qend
    cmp al, '\'
    jne .as_qinc
    inc rbx
    cmp rbx, r13
    jae .reject
.as_qinc:
    inc rbx
    jmp .as_ql
.as_qend:
    inc rbx
.as_tail:
    cmp rbx, r13
    jae .reject
    movzx eax, byte [r12 + rbx]
    cmp al, ']'
    je .as_close
    cmp al, ' '
    ja .reject                  ; e.g. [class=second two] or [class="one" "two"] -> REJECT!
    inc rbx
    jmp .as_tail
.as_close:
    inc rbx
    xor edx, edx
    jmp .loop

    ; Validate :pseudo-class (allow ONLY :link, :root, :first-child; reject :hover etc.)
.pseudo_sel:
    inc rbx
    mov r8, rbx
.ps_scan:
    cmp rbx, r13
    jae .ps_chk
    movzx eax, byte [r12 + rbx]
    cmp al, ' '
    jbe .ps_chk
    cmp al, '.'
    je .ps_chk
    cmp al, '#'
    je .ps_chk
    cmp al, '['
    je .ps_chk
    cmp al, ':'
    je .ps_chk
    cmp al, '>'
    je .ps_chk
    cmp al, '+'
    je .ps_chk
    cmp al, '~'
    je .ps_chk
    inc rbx
    jmp .ps_scan
.ps_chk:
    mov r9, rbx
    sub r9, r8
    push r8
    push r9
    lea rdi, [r12 + r8]
    mov rsi, r9
    lea rdx, [rel cv_ps_link]
    mov ecx, 4
    call str_eq_ci
    pop r9
    pop r8
    test eax, eax
    jnz .ps_ok
    push r8
    push r9
    lea rdi, [r12 + r8]
    mov rsi, r9
    lea rdx, [rel cv_ps_root]
    mov ecx, 4
    call str_eq_ci
    pop r9
    pop r8
    test eax, eax
    jnz .ps_ok
    lea rdi, [r12 + r8]
    mov rsi, r9
    lea rdx, [rel cv_ps_fchild]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jz .reject
.ps_ok:
    add r14d, 10
    xor edx, edx
    jmp .loop

.done:
    mov eax, r14d
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.reject:
    mov eax, -1
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_parse_stylesheet(rdi=doc, rsi=css_ptr, rdx=css_len)
; Strict CSS2.1 forward-compatible rule parser:
;  - Handles /*...*/ comments everywhere (backslash does NOT escape */)
;  - Tracks quotes, balanced {}, (), [], and backslash escapes (\} inside blocks!)
;  - Preserves stray top-level ';' as part of next selector so invalid rules are dropped!
; ============================================================================
css_parse_stylesheet:
    cmp dword [rel g_css_parse_depth], 32
    jae .depth_ret
    inc dword [rel g_css_parse_depth]
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp]=sel_start, [rsp+8]=sel_end, [rsp+16]=decl_ptr, [rsp+24]=decl_len
    mov rbx, rdi                ; doc
    mov r12, rsi                ; css_ptr
    mov r13, rdx                ; css_len
    xor r14, r14                ; pos = 0
    test r12, r12
    jz .done
    test r13, r13
    jle .done

.top_loop:
    cmp r14, r13
    jae .done
    ; Skip whitespace and /*...*/ comments ONLY (do NOT skip stray ';'!)
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .t_inc
    cmp al, '/'
    jne .chk_at
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .chk_at
    cmp byte [r12 + rcx], '*'
    jne .chk_at
    add r14, 2
.t_cmt:
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .done
    cmp byte [r12 + r14], '*'
    jne .t_cmt_inc
    cmp byte [r12 + rcx], '/'
    jne .t_cmt_inc
    add r14, 2
    jmp .top_loop
.t_cmt_inc:
    inc r14
    jmp .t_cmt

.t_inc:
    inc r14
    jmp .top_loop

.chk_at:
    cmp al, '@'
    jne .read_rule
    mov r15, r14                ; at_start
.at_scan:
    cmp r14, r13
    jae .done
    movzx eax, byte [r12 + r14]
    inc r14
    cmp al, ';'
    je .top_loop
    cmp al, '{'
    je .at_block
    jmp .at_scan
.at_block:
    lea r8, [r14 - 1]           ; hdr_end
    mov r9, r14                 ; body_start
    mov ecx, 1                  ; brace depth
.at_bloop:
    cmp r14, r13
    jae .at_body_eof
    movzx eax, byte [r12 + r14]
    inc r14
    cmp al, '{'
    jne .at_chk_rb
    inc ecx
    jmp .at_bloop
.at_chk_rb:
    cmp al, '}'
    jne .at_bloop
    dec ecx
    jnz .at_bloop
    lea r10, [r14 - 1]
    jmp .at_body_ready
.at_body_eof:
    mov r10, r14
.at_body_ready:
    mov r11, r8
    sub r11, r15

    cmp r11, 6
    jb .top_loop
    push r8
    push r9
    push r10
    push r11
    lea rdi, [r12 + r15]
    lea rsi, [rel cv_at_media]
    mov edx, 6
    call str_casecmp
    pop r11
    pop r10
    pop r9
    pop r8
    test rax, rax
    jnz .chk_at_ff
    push r9
    push r10
    lea rdi, [r12 + r15 + 6]
    lea rsi, [r11 - 6]
    call css_eval_media
    pop r10
    pop r9
    test eax, eax
    jz .top_loop
    cmp r10, r9
    jbe .top_loop
    mov rdi, rbx
    lea rsi, [r12 + r9]
    mov rdx, r10
    sub rdx, r9
    call css_parse_stylesheet
    jmp .top_loop

.chk_at_ff:
    cmp r11, 10
    jb .top_loop
    push r9
    push r10
    push r11
    lea rdi, [r12 + r15]
    lea rsi, [rel cv_at_fontface]
    mov edx, 10
    call str_casecmp
    pop r11
    pop r10
    pop r9
    test rax, rax
    jnz .chk_at_kf
    cmp r10, r9
    jbe .top_loop
    lea rdi, [r12 + r9]
    mov rsi, r10
    sub rsi, r9
    call css_parse_fontface_body
    jmp .top_loop

.chk_at_kf:
    lea rdi, [r12 + r15]
    lea rsi, [rel cv_at_keyframes]
    mov edx, 10
    call str_casecmp
    test rax, rax
    jnz .top_loop
    inc dword [rel g_css_keyframes]
    jmp .top_loop

.read_rule:
    mov [rsp], r14              ; sel_start
    xor edx, edx                ; quote char
.find_lb:
    cmp r14, r13
    jae .done
    movzx eax, byte [r12 + r14]
    test edx, edx
    jnz .flb_q
    cmp al, '\'
    jne .flb_noesc
    add r14, 2
    jmp .find_lb
.flb_noesc:
    cmp al, '"'
    je .flb_setq
    cmp al, "'"
    je .flb_setq
    cmp al, '/'
    jne .flb_nocmt
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .flb_nocmt
    cmp byte [r12 + rcx], '*'
    jne .flb_nocmt
    add r14, 2
.flb_cmt:
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .done
    cmp byte [r12 + r14], '*'
    jne .flb_cinc
    cmp byte [r12 + rcx], '/'
    jne .flb_cinc
    add r14, 2
    jmp .find_lb
.flb_cinc:
    inc r14
    jmp .flb_cmt
.flb_nocmt:
    cmp al, '{'
    je .got_lb
    cmp al, '}'
    je .t_inc
    inc r14
    jmp .find_lb
.flb_setq:
    mov edx, eax
    inc r14
    jmp .find_lb
.flb_q:
    cmp al, '\'
    jne .flb_qend
    add r14, 2
    jmp .find_lb
.flb_qend:
    cmp eax, edx
    jne .flb_qinc
    xor edx, edx
.flb_qinc:
    inc r14
    jmp .find_lb

.got_lb:
    mov [rsp + 8], r14          ; sel_end
    inc r14                     ; past '{'
    lea rax, [r12 + r14]
    mov [rsp + 16], rax         ; decl_ptr
    mov r15, r14                ; decl_start
    ; Scan matching '}' respecting /*...*/ comments, quotes, nested {}, and \ escapes!
    mov ecx, 1                  ; brace depth
    xor edx, edx                ; quote char
.find_rb:
    cmp r14, r13
    jae .got_rb
    movzx eax, byte [r12 + r14]
    test edx, edx
    jnz .frb_q
    cmp al, '\'
    jne .frb_noesc
    add r14, 2                  ; skip escaped char (so error: \}; does NOT end block!)
    jmp .find_rb
.frb_noesc:
    cmp al, '"'
    je .frb_setq
    cmp al, "'"
    je .frb_setq
    cmp al, '/'
    jne .frb_nocmt
    lea r8, [r14 + 1]
    cmp r8, r13
    jae .frb_nocmt
    cmp byte [r12 + r8], '*'
    jne .frb_nocmt
    add r14, 2
.frb_cmt:
    lea r8, [r14 + 1]
    cmp r8, r13
    jae .got_rb
    cmp byte [r12 + r14], '*'
    jne .frb_cinc
    cmp byte [r12 + r8], '/'
    jne .frb_cinc
    add r14, 2
    jmp .find_rb
.frb_cinc:
    inc r14
    jmp .frb_cmt
.frb_nocmt:
    cmp al, '{'
    jne .frb_chk_rb
    inc ecx
    inc r14
    jmp .find_rb
.frb_chk_rb:
    cmp al, '}'
    jne .frb_inc
    dec ecx
    jz .got_rb
    inc r14
    jmp .find_rb
.frb_setq:
    mov edx, eax
.frb_inc:
    inc r14
    jmp .find_rb
.frb_q:
    cmp al, '\'
    jne .frb_qend
    add r14, 2
    jmp .find_rb
.frb_qend:
    cmp eax, edx
    jne .frb_inc
    xor edx, edx
    inc r14
    jmp .find_rb

.got_rb:
    mov rax, r14
    sub rax, r15
    mov [rsp + 24], rax         ; decl_len
    cmp r14, r13
    jae .split_sels
    inc r14                     ; past '}'

.split_sels:
    ; Split [rsp]..[rsp+8] by ',' (outside [...] and quotes!)
    mov r15, [rsp]
.comma_loop:
    cmp r15, [rsp + 8]
    jae .top_loop
    mov r8, r15                 ; seg_start
    xor ecx, ecx                ; bracket depth
    xor edx, edx                ; quote char
.find_comma:
    cmp r15, [rsp + 8]
    jae .seg_done
    movzx eax, byte [r12 + r15]
    test edx, edx
    jnz .fc_q
    cmp al, '"'
    je .fc_sq
    cmp al, "'"
    je .fc_sq
    cmp al, '['
    jne .fc_rb
    inc ecx
    jmp .fc_inc
.fc_rb:
    cmp al, ']'
    jne .fc_cm
    test ecx, ecx
    jz .fc_inc
    dec ecx
    jmp .fc_inc
.fc_cm:
    test ecx, ecx
    jnz .fc_inc
    cmp al, ','
    je .seg_done
    jmp .fc_inc
.fc_sq:
    mov edx, eax
    jmp .fc_inc
.fc_q:
    cmp eax, edx
    jne .fc_inc
    xor edx, edx
.fc_inc:
    inc r15
    jmp .find_comma
.seg_done:
    lea rdi, [r12 + r8]
    mov rsi, r15
    sub rsi, r8
    cmp r15, [rsp + 8]
    jae .no_c_inc
    inc r15                     ; skip ','
.no_c_inc:
    call trim_ws
    test rdx, rdx
    jz .comma_loop
    ; Strip optional ::before / ::after pseudo-element suffix
    push rax
    mov rdi, rax
    mov rsi, rdx
    call css_strip_pseudo       ; eax=pseudo(0|1|2), rdx=stripped_len
    pop rcx                     ; sel_ptr
    test rdx, rdx
    jz .comma_loop
    ; CSS2.1 §5.3: if whitespace preceded ":before"/":after" (e.g. "A :after" == "A *:after"),
    ; mark bit 2 (4) in RULE_PSEUDO so matching requires an ancestor to match A!
    test eax, eax
    jz .no_pseudo_desc
    cmp byte [rcx + rdx - 1], ' '
    ja .no_pseudo_desc
    or eax, 4
.no_pseudo_desc:
    push rax
    mov rdi, rcx
    mov rsi, rdx
    call trim_ws
    mov rcx, rax
    pop rax
    test rdx, rdx
    jz .comma_loop
    push rax                    ; save pseudo
    push rcx                    ; save sel_ptr
    push rdx                    ; save sel_len
    mov rdi, rcx
    mov rsi, rdx
    call css_calc_specificity
    pop rdx
    pop rcx                     ; sel_ptr
    pop r11                     ; pseudo
    test eax, eax
    js .comma_loop              ; rejected selector (invalid or :hover etc.)

    ; Append CssRule if room
    mov r8d, [rbx + DOC_CSS_RULE_COUNT]
    cmp r8d, [rbx + DOC_CSS_RULE_CAP]
    jae .comma_loop
    mov r9, [rbx + DOC_CSS_RULES_PTR]
    imul r10, r8, RULE_SIZE
    add r9, r10
    mov [r9 + RULE_SEL_PTR], rcx
    mov [r9 + RULE_SEL_LEN], edx
    mov [r9 + RULE_SPEC], eax
    mov rax, [rsp + 16]
    mov [r9 + RULE_DECL_PTR], rax
    mov eax, [rsp + 24]
    mov [r9 + RULE_DECL_LEN], eax
    mov [r9 + RULE_ORDER], r8d
    mov [r9 + RULE_PSEUDO], r11d
    inc r8d
    mov [rbx + DOC_CSS_RULE_COUNT], r8d
    jmp .comma_loop

.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    dec dword [rel g_css_parse_depth]
.depth_ret:
    ret

; ============================================================================
; Internal: css_prev_elem_sibling(rdi=doc, esi=node_idx) -> eax = prev_elem_idx or -1
; Finds the immediately preceding NODE_ELEMENT sibling of node_idx (skipping text).
; ============================================================================
css_prev_elem_sibling:
    mov r8, [rdi + DOC_NODES_PTR]
    movsxd rcx, esi
    shl rcx, 7
    mov eax, [r8 + rcx + NODE_PARENT]
    test eax, eax
    js .none
    shl rax, 7
    mov ecx, [r8 + rax + NODE_FIRST_CHILD]
    mov edx, -1                 ; last_elem = -1
.walk:
    test ecx, ecx
    js .none
    cmp ecx, esi
    je .found
    movsxd r9, ecx
    shl r9, 7
    cmp dword [r8 + r9 + NODE_TYPE], NODE_ELEMENT
    jne .next
    mov edx, ecx
.next:
    mov ecx, [r8 + r9 + NODE_NEXT_SIBLING]
    jmp .walk
.found:
    mov eax, edx
    ret
.none:
    mov eax, -1
    ret

; ============================================================================
; Internal: css_selector_matches(rdi=doc, rsi=node_idx, rdx=sel_ptr, rcx=sel_len) -> eax=1/0
; Full recursive right-to-left CSS2.1 combinator matcher:
;  - Supports ' ' (descendant), '>' (child), '+' (adjacent sibling), '~' (general sibling)
;  - Respects [...] brackets & quotes so spaces inside [class="second two"] don't split!
;  - Evaluates ALL segments (e.g. "* html .parser", ".picture p + table + p")!
; ============================================================================
css_selector_matches:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp]=node_idx, [rsp+8]=comb_kind(0=' ',1='>',2='+',3='~'), [rsp+16]=left_len
    mov rbx, rdi                ; doc
    mov [rsp], rsi              ; node_idx
    ; Trim outer whitespace
    mov rdi, rdx
    mov rsi, rcx
    call trim_ws
    mov r12, rax                ; sel_ptr
    mov r13, rdx                ; sel_len
    test r13, r13
    jz .no

    ; Find rightmost combinator (' ', '>', '+', '~') OUTSIDE [...] and quotes!
    ; Scan forward tracking bracket depth & quote so we know exact rightmost separator pos!
    mov r14, -1                 ; last_sep_pos = -1
    xor rcx, rcx                ; i = 0
    xor r8d, r8d                ; bracket depth
    xor r9d, r9d                ; quote char
.fsep_loop:
    cmp rcx, r13
    jae .fsep_done
    movzx eax, byte [r12 + rcx]
    test r9d, r9d
    jnz .fsep_q
    cmp al, '\'
    jne .fsep_noesc
    add rcx, 2
    jmp .fsep_loop
.fsep_noesc:
    cmp al, '"'
    je .fsep_sq
    cmp al, "'"
    je .fsep_sq
    cmp al, '['
    jne .fsep_rb
    inc r8d
    jmp .fsep_inc
.fsep_rb:
    cmp al, ']'
    jne .fsep_chk
    test r8d, r8d
    jz .fsep_inc
    dec r8d
    jmp .fsep_inc
.fsep_chk:
    test r8d, r8d
    jnz .fsep_inc
    cmp al, ' '
    jbe .fsep_mark
    cmp al, '>'
    je .fsep_mark
    cmp al, '+'
    je .fsep_mark
    cmp al, '~'
    je .fsep_mark
    jmp .fsep_inc
.fsep_mark:
    mov r14, rcx
    jmp .fsep_inc
.fsep_sq:
    mov r9d, eax
    jmp .fsep_inc
.fsep_q:
    cmp al, '\'
    jne .fsep_qend
    add rcx, 2
    jmp .fsep_loop
.fsep_qend:
    cmp eax, r9d
    jne .fsep_inc
    xor r9d, r9d
.fsep_inc:
    inc rcx
    jmp .fsep_loop

.fsep_done:
    test r14, r14
    js .simple_only

    ; Match rightmost simple selector [r14+1 .. r13) against node_idx
    lea rdx, [r12 + r14 + 1]
    mov rcx, r13
    sub rcx, r14
    dec rcx
    mov rdi, rbx
    mov rsi, [rsp]
    call dom_node_matches_simple
    test eax, eax
    jz .no

    ; Determine combinator kind scanning backward from r14 over spaces and '>', '+', '~'
    mov qword [rsp + 8], 0      ; default descendant (' ')
    mov r15, r14
    inc r15
.trim_comb:
    test r15, r15
    jz .no
    movzx eax, byte [r12 + r15 - 1]
    cmp al, '>'
    je .set_child
    cmp al, '+'
    je .set_adj
    cmp al, '~'
    je .set_gen
    cmp al, ' '
    jbe .tc_dec
    jmp .comb_ready
.set_child:
    mov qword [rsp + 8], 1
    dec r15
    jmp .trim_comb
.set_adj:
    mov qword [rsp + 8], 2
    dec r15
    jmp .trim_comb
.set_gen:
    mov qword [rsp + 8], 3
    dec r15
    jmp .trim_comb
.tc_dec:
    dec r15
    jmp .trim_comb

.comb_ready:
    mov [rsp + 16], r15         ; left_len (selector prefix is [r12 .. r12+r15))
    mov rax, [rsp + 8]
    cmp rax, 2
    je .match_adj
    cmp rax, 3
    je .match_gen

    ; Descendant (0) or Direct Child (1): walk parent chain (NODE_ELEMENT only!)
    mov rax, [rbx + DOC_NODES_PTR]
    mov rcx, [rsp]
    shl rcx, 7
    mov r14d, [rax + rcx + NODE_PARENT]
.anc_loop:
    test r14d, r14d
    js .no
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r14d
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    jne .no                     ; stop at NODE_DOCUMENT (so "* html" properly fails!)
    mov rdi, rbx
    mov esi, r14d
    mov rdx, r12
    mov rcx, [rsp + 16]
    call css_selector_matches
    test eax, eax
    jnz .yes
    cmp qword [rsp + 8], 1
    je .no                      ; '>' only checks direct parent!
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r14d
    shl rcx, 7
    mov r14d, [rax + rcx + NODE_PARENT]
    jmp .anc_loop

.match_adj:
    ; '+' adjacent preceding element sibling
    mov rdi, rbx
    mov esi, [rsp]
    call css_prev_elem_sibling
    test eax, eax
    js .no
    mov rdi, rbx
    mov esi, eax
    mov rdx, r12
    mov rcx, [rsp + 16]
    call css_selector_matches
    jmp .ret

.match_gen:
    ; '~' any preceding element sibling
    mov r14d, [rsp]
.gen_loop:
    mov rdi, rbx
    mov esi, r14d
    call css_prev_elem_sibling
    test eax, eax
    js .no
    mov r14d, eax
    mov rdi, rbx
    mov esi, r14d
    mov rdx, r12
    mov rcx, [rsp + 16]
    call css_selector_matches
    test eax, eax
    jnz .yes
    jmp .gen_loop

.simple_only:
    mov rdi, rbx
    mov rsi, [rsp]
    mov rdx, r12
    mov rcx, r13
    call dom_node_matches_simple
    jmp .ret

.yes:
    mov eax, 1
    jmp .ret
.no:
    xor eax, eax
.ret:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_apply_ua_defaults(rdi=doc, rsi=node_idx, rdx=node_ptr)
; Applies User-Agent default styles for element tags before author CSS.
; ============================================================================
css_apply_ua_defaults:
    push rbx
    push r12
    push r13
    sub rsp, 24                 ; [rsp]=vp, [rsp+8]=vl
    mov rbx, rdi                ; doc
    mov r12d, esi               ; node_idx
    mov r13, rdx                ; node_ptr

    mov eax, [r13 + NODE_TAG_ID]

    ; Hidden metadata elements
    cmp eax, TAG_HEAD
    je .ua_none
    cmp eax, TAG_STYLE
    je .ua_none
    cmp eax, TAG_SCRIPT
    je .ua_none
    cmp eax, TAG_TITLE
    je .ua_none
    cmp eax, TAG_LINK
    je .ua_none

    ; Inline elements
    cmp eax, TAG_A
    je .ua_a
    cmp eax, TAG_SPAN
    je .ua_inline
    cmp eax, TAG_B
    je .ua_b
    cmp eax, TAG_I
    je .ua_i
    cmp eax, TAG_CODE
    je .ua_code
    cmp eax, TAG_LABEL
    je .ua_inline
    cmp eax, TAG_IMG
    je .ua_inline
    cmp eax, TAG_OBJECT
    je .ua_inline
    cmp eax, TAG_SVG
    je .ua_inline
    cmp eax, TAG_VIDEO
    je .ua_video
    cmp eax, TAG_INPUT
    je .ua_input
    cmp eax, TAG_BUTTON
    je .ua_button
    cmp eax, TAG_BR
    je .ua_inline
    cmp eax, TAG_TH
    je .ua_th
    cmp eax, TAG_TD
    je .ua_inline

    ; Block elements default
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK

    cmp eax, TAG_BODY
    je .ua_body
    cmp eax, TAG_H1
    je .ua_h1
    cmp eax, TAG_H2
    je .ua_h2
    cmp eax, TAG_H3
    je .ua_h3
    cmp eax, TAG_H4
    je .ua_h46
    cmp eax, TAG_H5
    je .ua_h46
    cmp eax, TAG_H6
    je .ua_h46
    cmp eax, TAG_P
    je .ua_p
    cmp eax, TAG_CENTER
    je .ua_center
    cmp eax, TAG_UL
    je .ua_list
    cmp eax, TAG_OL
    je .ua_list
    cmp eax, TAG_LI
    je .ua_li
    cmp eax, TAG_PRE
    je .ua_pre
    cmp eax, TAG_BLOCKQUOTE
    je .ua_bq
    cmp eax, TAG_HR
    je .ua_hr
    cmp eax, TAG_TABLE
    je .ua_table
    jmp .done

.ua_table:
    mov byte [r13 + NODE_STYLE_ALIGN], ALIGN_LEFT
    jmp .done

.ua_none:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    or dword [r13 + NODE_FLAGS], NFLAG_HIDDEN
    jmp .done

.ua_inline:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    jmp .done

.ua_video:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    jmp .done

.ua_a:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    mov dword [r13 + NODE_STYLE_FG], 0xFF0969DA
    or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_FG | SFLAG_UNDERLINE
    jmp .done

.ua_b:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    mov byte [r13 + NODE_STYLE_WEIGHT], 1
    jmp .done

.ua_i:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    mov byte [r13 + NODE_STYLE_ITALIC], 1
    jmp .done

.ua_code:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    mov dword [r13 + NODE_STYLE_BG], 0xFFF0F2F5
    mov dword [r13 + NODE_STYLE_FG], 0xFF0F172A
    or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG | SFLAG_HAS_FG
    jmp .done

.ua_th:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    mov byte [r13 + NODE_STYLE_WEIGHT], 1
    jmp .done

.ua_input:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    ; Check type="hidden" / "submit" / "button"
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel cs_attr_type]
    mov ecx, 4
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .done
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    lea rdx, [rel cs_val_hidden]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .ua_none
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    lea rdx, [rel cs_val_submit]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .ua_button
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    lea rdx, [rel cs_val_button]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .ua_button
    jmp .done

.ua_button:
    mov byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    mov dword [r13 + NODE_STYLE_P_TOP], 6
    mov dword [r13 + NODE_STYLE_P_BOT], 6
    mov dword [r13 + NODE_STYLE_P_LEFT], 12
    mov dword [r13 + NODE_STYLE_P_RIGHT], 12
    jmp .done

.ua_body:
    mov dword [r13 + NODE_STYLE_BG], 0xFFFFFFFF
    mov dword [r13 + NODE_STYLE_FG], 0xFF1F2328
    or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG | SFLAG_HAS_FG
    mov dword [r13 + NODE_STYLE_M_TOP], 12
    mov dword [r13 + NODE_STYLE_M_BOT], 12
    mov dword [r13 + NODE_STYLE_M_LEFT], 12
    mov dword [r13 + NODE_STYLE_M_RIGHT], 12
    jmp .done

.ua_h1:
    mov byte [r13 + NODE_STYLE_WEIGHT], 1
    mov byte [r13 + NODE_STYLE_SCALE], 2
    mov dword [r13 + NODE_STYLE_M_TOP], 14
    mov dword [r13 + NODE_STYLE_M_BOT], 10
    jmp .done

.ua_h2:
    mov byte [r13 + NODE_STYLE_WEIGHT], 1
    mov byte [r13 + NODE_STYLE_SCALE], 1
    mov dword [r13 + NODE_STYLE_M_TOP], 14
    mov dword [r13 + NODE_STYLE_M_BOT], 8
    jmp .done

.ua_h3:
    mov byte [r13 + NODE_STYLE_WEIGHT], 1
    mov byte [r13 + NODE_STYLE_SCALE], 1
    mov dword [r13 + NODE_STYLE_M_TOP], 12
    mov dword [r13 + NODE_STYLE_M_BOT], 6
    jmp .done

.ua_h46:
    mov byte [r13 + NODE_STYLE_WEIGHT], 1
    mov byte [r13 + NODE_STYLE_SCALE], 1
    mov dword [r13 + NODE_STYLE_M_TOP], 10
    mov dword [r13 + NODE_STYLE_M_BOT], 4
    jmp .done

.ua_p:
    mov dword [r13 + NODE_STYLE_M_TOP], 6
    mov dword [r13 + NODE_STYLE_M_BOT], 10
    jmp .done

.ua_center:
    mov byte [r13 + NODE_STYLE_ALIGN], ALIGN_CENTER
    jmp .done

.ua_list:
    mov dword [r13 + NODE_STYLE_M_TOP], 6
    mov dword [r13 + NODE_STYLE_M_BOT], 8
    mov dword [r13 + NODE_STYLE_P_LEFT], 24
    jmp .done

.ua_li:
    mov dword [r13 + NODE_STYLE_M_BOT], 4
    jmp .done

.ua_pre:
    mov dword [r13 + NODE_STYLE_BG], 0xFFF3F4F6
    mov dword [r13 + NODE_STYLE_BORDER_COL], 0xFFD0D7DE
    or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG | SFLAG_HAS_BORDER
    mov dword [r13 + NODE_STYLE_P_TOP], 10
    mov dword [r13 + NODE_STYLE_P_BOT], 10
    mov dword [r13 + NODE_STYLE_P_LEFT], 10
    mov dword [r13 + NODE_STYLE_P_RIGHT], 10
    mov dword [r13 + NODE_STYLE_M_TOP], 8
    mov dword [r13 + NODE_STYLE_M_BOT], 8
    jmp .done

.ua_bq:
    mov dword [r13 + NODE_STYLE_BG], 0xFFF8FAFC
    mov dword [r13 + NODE_STYLE_FG], 0xFF475569
    or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG | SFLAG_HAS_FG
    mov dword [r13 + NODE_STYLE_P_LEFT], 14
    mov dword [r13 + NODE_STYLE_P_TOP], 6
    mov dword [r13 + NODE_STYLE_P_BOT], 6
    mov dword [r13 + NODE_STYLE_M_TOP], 8
    mov dword [r13 + NODE_STYLE_M_BOT], 8
    jmp .done

.ua_hr:
    mov dword [r13 + NODE_STYLE_M_TOP], 10
    mov dword [r13 + NODE_STYLE_M_BOT], 10

.done:
    add rsp, 24
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_apply_rules_tier(rdi=doc, rsi=node_idx, rdx=node_ptr, ecx=min_spec, r8d=max_spec, r9d=imp_mode)
; ============================================================================
css_apply_rules_tier:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp]=min_spec, [rsp+4]=max_spec, [rsp+8]=node_idx, [rsp+16]=node_ptr, [rsp+24]=imp_mode
    mov rbx, rdi
    mov [rsp], ecx
    mov [rsp + 4], r8d
    mov [rsp + 8], rsi
    mov [rsp + 16], rdx
    mov [rsp + 24], r9d

    mov r12, [rbx + DOC_CSS_RULES_PTR]
    mov r13d, [rbx + DOC_CSS_RULE_COUNT]
    xor r14d, r14d
.loop:
    cmp r14d, r13d
    jae .done
    imul r15, r14, RULE_SIZE
    add r15, r12
    mov eax, [r15 + RULE_SPEC]
    cmp eax, [rsp]
    jb .next
    cmp eax, [rsp + 4]
    ja .next
    ; Check if selector had implied universal descendant before pseudo-element (e.g. "A :after")
    test dword [r15 + RULE_PSEUDO], 4
    jnz .match_pseudo_desc
    mov rdi, rbx
    mov rsi, [rsp + 8]
    mov rdx, [r15 + RULE_SEL_PTR]
    mov ecx, [r15 + RULE_SEL_LEN]
    call css_selector_matches
    test eax, eax
    jz .next
    jmp .matched
.match_pseudo_desc:
    ; Walk strict ancestors (parent, grandparent, ...) for "A *:before" / "A *:after"
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, dword [rsp + 8]
    shl rcx, 7
    mov esi, [rax + rcx + NODE_PARENT]
.mpd_loop:
    test esi, esi
    js .next
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, esi
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    jne .next
    push rsi
    mov rdi, rbx
    mov rdx, [r15 + RULE_SEL_PTR]
    mov ecx, [r15 + RULE_SEL_LEN]
    call css_selector_matches
    pop rsi
    test eax, eax
    jnz .matched
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, esi
    shl rcx, 7
    mov esi, [rax + rcx + NODE_PARENT]
    jmp .mpd_loop
.matched:
    ; Handle ::before / ::after pseudo-element rules (only during normal pass imp_mode==0)
    mov eax, [r15 + RULE_PSEUDO]
    and eax, 3
    test eax, eax
    jnz .pseudo_rule
    mov rdi, [rsp + 16]
    mov rsi, [r15 + RULE_DECL_PTR]
    mov edx, [r15 + RULE_DECL_LEN]
    mov ecx, [rsp + 24]
    call css_apply_decls_mode
    jmp .next
.pseudo_rule:
    cmp dword [rsp + 24], 0
    jne .next
    mov rdi, [rsp + 16]
    mov rsi, [rel g_css_cur_ext]
    mov edx, eax
    mov rcx, [r15 + RULE_DECL_PTR]
    mov r8d, [r15 + RULE_DECL_LEN]
    call css_apply_pseudo_decls
.next:
    inc r14d
    jmp .loop
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_style_subtree(rdi=doc, rsi=node_idx, edx=parent_idx)
; Top-down DFS cascade: inherit -> UA defaults -> normal rules/inline -> !important rules/inline.
; ============================================================================
css_style_subtree:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; [rsp]=vp, [rsp+8]=vl, [rsp+16]=parent_hidden, [rsp+24]=has_inline, [rsp+32]=inline_ptr/len
    mov rbx, rdi                ; doc
    mov r12d, esi               ; node_idx
    mov r13d, edx               ; parent_idx
    mov qword [rsp + 16], 0
    mov qword [rsp + 24], 0

    test r12d, r12d
    js .done
    cmp r12d, [rbx + DOC_NODE_COUNT]
    jae .done

    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r12d
    shl rcx, 7
    lea r14, [rax + rcx]        ; node_ptr

    ; Reset computed style fields
    mov dword [r14 + NODE_STYLE_FG], 0xFF1F2328
    mov dword [r14 + NODE_STYLE_BG], 0
    mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    mov byte [r14 + NODE_STYLE_WEIGHT], 0
    mov byte [r14 + NODE_STYLE_ITALIC], 0
    mov byte [r14 + NODE_STYLE_ALIGN], ALIGN_LEFT
    mov byte [r14 + NODE_STYLE_SCALE], 1
    mov byte [r14 + NODE_STYLE_FLAGS], 0
    mov byte [r14 + NODE_STYLE_FLEX_DIR], 0
    mov byte [r14 + NODE_STYLE_FLEX_JUST], 0
    mov byte [r14 + NODE_STYLE_FLEX_ALIGN], 0
    mov byte [r14 + NODE_STYLE_FLEX_GROW], 0
    mov byte [r14 + NODE_STYLE_RADIUS], 0
    mov byte [r14 + NODE_STYLE_FLEX_GAP], 0
    mov dword [r14 + NODE_STYLE_BORDER_COL], 0
    mov dword [r14 + NODE_STYLE_M_TOP], 0
    mov dword [r14 + NODE_STYLE_M_BOT], 0
    mov dword [r14 + NODE_STYLE_M_LEFT], 0
    mov dword [r14 + NODE_STYLE_M_RIGHT], 0
    mov dword [r14 + NODE_STYLE_P_TOP], 0
    mov dword [r14 + NODE_STYLE_P_BOT], 0
    mov dword [r14 + NODE_STYLE_P_LEFT], 0
    mov dword [r14 + NODE_STYLE_P_RIGHT], 0
    and dword [r14 + NODE_FLAGS], ~(NFLAG_HIDDEN | NFLAG_POS_FIXED | NFLAG_POS_STICKY | NFLAG_POS_ABS | NFLAG_POS_REL | NFLAG_OVERFLOW_HIDDEN | NFLAG_BOX_BORDER | NFLAG_HAS_SHADOW | NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT | NFLAG_CLEAR_BOTH)
    mov byte [r14 + NODE_GRID_COLS_OFF], 0
    mov byte [r14 + NODE_OPACITY_OFF], 0

    ; Set active CssExt pointer & parent pointers for this node
    mov [rel g_css_cur_node], r12d
    mov edi, r12d
    call css_get_ext
    mov [rel g_css_cur_ext], rax
    test rax, rax
    jz .no_ext_init
    mov dword [rax + CE_FONT_SIZE], 16
.no_ext_init:
    mov qword [rel g_css_cur_parent], 0
    mov qword [rel g_css_cur_pext], 0
    mov rax, [rbx + DOC_NODES_PTR]

    ; 1. Inherit from parent (fg, weight, italic, align, scale, underline, font-size, line-height, list-style, visibility, white-space, display:none)
    test r13d, r13d
    js .after_inherit
    movsxd rcx, r13d
    shl rcx, 7
    lea r15, [rax + rcx]        ; parent_ptr
    mov [rel g_css_cur_parent], r15
    mov ecx, [r15 + NODE_STYLE_FG]
    mov [r14 + NODE_STYLE_FG], ecx
    mov cl, [r15 + NODE_STYLE_WEIGHT]
    mov [r14 + NODE_STYLE_WEIGHT], cl
    mov cl, [r15 + NODE_STYLE_ITALIC]
    mov [r14 + NODE_STYLE_ITALIC], cl
    mov cl, [r15 + NODE_STYLE_ALIGN]
    mov [r14 + NODE_STYLE_ALIGN], cl
    mov cl, [r15 + NODE_STYLE_SCALE]
    mov [r14 + NODE_STYLE_SCALE], cl
    mov cl, [r15 + NODE_STYLE_FLAGS]
    and cl, SFLAG_UNDERLINE
    mov [r14 + NODE_STYLE_FLAGS], cl
    ; Inherit CssExt inheritable properties (font-size, line-height, visibility, list-style, white-space)
    mov edi, r13d
    call css_get_ext
    mov [rel g_css_cur_pext], rax
    test rax, rax
    jz .inh_disp
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .inh_disp
    mov ecx, [rax + CE_FONT_SIZE]
    test ecx, ecx
    jle .inh_lh
    mov [r8 + CE_FONT_SIZE], ecx
.inh_lh:
    mov ecx, [rax + CE_LINE_HEIGHT]
    mov [r8 + CE_LINE_HEIGHT], ecx
    mov ecx, [rax + CE_POS_MASK]
    and ecx, (CEPM_VIS_HIDDEN | CEPM_LIST_NONE | CEPM_WS_PRE | CEPM_WS_NOWRAP)
    or [r8 + CE_POS_MASK], ecx
.inh_disp:
    cmp byte [r15 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    jne .after_inherit
    mov qword [rsp + 16], 1     ; parent is hidden

.after_inherit:
    mov eax, [r14 + NODE_TYPE]
    cmp eax, NODE_TEXT
    je .style_text
    cmp eax, NODE_DOCUMENT
    je .recurse

    ; NODE_ELEMENT
    cmp qword [rsp + 16], 1
    je .force_hidden

    ; 2. Apply UA defaults
    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    call css_apply_ua_defaults

    ; 3. Apply normal stylesheet rules in specificity tiers: 0..9, 10..99, 100..999999
    cmp dword [rbx + DOC_CSS_RULE_COUNT], 0
    je .inline_style
    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    xor ecx, ecx
    mov r8d, 9
    xor r9d, r9d                ; imp_mode = 0 (normal)
    call css_apply_rules_tier

    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    mov ecx, 10
    mov r8d, 99
    xor r9d, r9d
    call css_apply_rules_tier

    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    mov ecx, 100
    mov r8d, 999999
    xor r9d, r9d
    call css_apply_rules_tier

.inline_style:
    ; 3b. Legacy HTML bgcolor="..." attribute
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel cs_attr_bgcolor]
    mov ecx, 7
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .chk_align_attr
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    lea rdx, [r14 + NODE_STYLE_BG]
    call css_parse_color
    test eax, eax
    jz .chk_align_attr
    or byte [r14 + NODE_STYLE_FLAGS], SFLAG_HAS_BG

.chk_align_attr:
    ; 3c. Legacy HTML align="center"|"left"|"right" attribute
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel cs_attr_align]
    mov ecx, 5
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .chk_style_attr
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    lea rdx, [rel cv_center]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jz .chk_style_attr
    mov byte [r14 + NODE_STYLE_ALIGN], ALIGN_CENTER

.chk_style_attr:
    ; 4. Inline style="..." attribute (normal pass)
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel cs_attr_style]
    mov ecx, 5
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .important_pass
    mov qword [rsp + 24], 1
    mov rdi, r14
    mov rsi, [rsp]
    mov rdx, [rsp + 8]
    xor ecx, ecx                ; normal inline declarations
    call css_apply_decls_mode

.important_pass:
    ; 5. Apply !important stylesheet rules (override normal rules & normal inline!)
    cmp dword [rbx + DOC_CSS_RULE_COUNT], 0
    je .inline_imp
    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    xor ecx, ecx
    mov r8d, 9
    mov r9d, 1                  ; imp_mode = 1 (!important)
    call css_apply_rules_tier

    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    mov ecx, 10
    mov r8d, 99
    mov r9d, 1
    call css_apply_rules_tier

    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    mov ecx, 100
    mov r8d, 999999
    mov r9d, 1
    call css_apply_rules_tier

.inline_imp:
    cmp qword [rsp + 24], 0
    je .chk_hidden_attr
    mov rdi, r14
    mov rsi, [rsp]
    mov rdx, [rsp + 8]
    mov ecx, 1                  ; !important inline declarations
    call css_apply_decls_mode

.chk_hidden_attr:
    ; HTML boolean "hidden" attribute
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel cs_attr_hidden]
    mov ecx, 6
    xor r8d, r8d
    xor r9d, r9d
    call dom_get_attr
    test eax, eax
    jz .finalize_elem
    mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_NONE

.finalize_elem:
    ; Finalize CSS2.1 per-side border widths/styles/colors on CssExt
    mov r8, [rel g_css_cur_ext]
    test r8, r8
    jz .fin_disp
    mov r9d, [r8 + CE_BDR_STYLE_MASK]
    xor ecx, ecx
    xor r10d, r10d              ; any_visible_border
.fin_bdr_loop:
    cmp ecx, 4
    jae .fin_bdr_done
    mov eax, 16
    shl eax, cl                 ; style-set bit
    test r9d, eax
    jz .fin_bdr_next
    mov eax, 1
    shl eax, cl                 ; solid bit
    test r9d, eax
    jnz .fin_bdr_vis
    mov dword [r8 + CE_BT_W + rcx*4], 0
    jmp .fin_bdr_next
.fin_bdr_vis:
    ; If width==0 with solid style and border-width wasn't explicitly 0, keep width as is
    ; If color wasn't explicitly set (bit 8+cl == 0), default to element's computed color!
    mov eax, 256
    shl eax, cl
    test r9d, eax
    jnz .fin_bdr_chk_w
    mov eax, [r14 + NODE_STYLE_FG]
    mov [r8 + CE_BT_COL + rcx*4], eax
.fin_bdr_chk_w:
    cmp dword [r8 + CE_BT_W + rcx*4], 0
    jle .fin_bdr_next
    mov r10d, 1
.fin_bdr_next:
    inc ecx
    jmp .fin_bdr_loop
.fin_bdr_done:
    ; Also resolve CSS2.1 §10.7 min-height / max-height conflict: min-height wins!
    mov eax, [r8 + CE_MIN_H]
    test eax, eax
    jle .fin_chk_bw
    mov ecx, [r8 + CE_MAX_H]
    test ecx, ecx
    jle .fin_chk_bw
    cmp eax, ecx
    jle .fin_chk_bw
    mov [r8 + CE_MAX_H], eax
.fin_chk_bw:
    test r10d, r10d
    jz .fin_disp
    or byte [r14 + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER

.fin_disp:
    ; CSS2.1 §9.7: floated or abs/fixed positioned inline elements compute to block!
    mov eax, [r14 + NODE_FLAGS]
    test eax, (NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT | NFLAG_POS_ABS | NFLAG_POS_FIXED)
    jz .fin_hid
    cmp byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    jne .fin_hid
    mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
.fin_hid:
    cmp byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    jne .recurse
    or dword [r14 + NODE_FLAGS], NFLAG_HIDDEN
    jmp .recurse

.force_hidden:
    mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    or dword [r14 + NODE_FLAGS], NFLAG_HIDDEN
    jmp .recurse

.style_text:
    cmp qword [rsp + 16], 1
    je .force_hidden
    mov byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    jmp .done

.recurse:
    mov r15d, [r14 + NODE_FIRST_CHILD]
.cloop:
    test r15d, r15d
    js .done
    mov rdi, rbx
    mov esi, r15d
    mov edx, r12d
    call css_style_subtree
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r15d
    shl rcx, 7
    mov r15d, [rax + rcx + NODE_NEXT_SIBLING]
    jmp .cloop

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; css_parse_external_sheet(rdi=doc_ptr, rsi=css_ptr, rdx=css_len) -> rax=0 ok, -1 err
; Copies external CSS into DOC_ARENA (so rule pointers outlive HTTP response)
; and appends parsed rules, preserving them across subsequent css_apply_document calls.
; ============================================================================
css_parse_external_sheet:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    test r12, r12
    jz .ok
    test r13, r13
    jz .ok

    lea rdi, [rbx + DOC_ARENA]
    mov rsi, r12
    mov rdx, r13
    call arena_strdup
    test rax, rax
    jz .fail

    mov ecx, [rbx + DOC_EXT_CSS_COUNT]
    mov [rbx + DOC_CSS_RULE_COUNT], ecx
    mov rdi, rbx
    mov rsi, rax
    mov rdx, r13
    call css_parse_stylesheet
    mov ecx, [rbx + DOC_CSS_RULE_COUNT]
    mov [rbx + DOC_EXT_CSS_COUNT], ecx
.ok:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; css_apply_document(rdi=doc_ptr)
; Extracts all <style> elements into DOC_CSS_RULES_PTR (preserving external CSS
; rules up to DOC_EXT_CSS_COUNT), then cascades styles.
; ============================================================================
css_apply_document:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 24                 ; [rsp]=vp, [rsp+8]=vl (16-byte aligned!)
    mov rbx, rdi

    mov dword [rel g_css_var_count], 0
    mov dword [rel g_css_keyframes], 0
    mov dword [rel g_fontface_url_len], 0
    mov qword [rel g_css_cur_ext], 0
    mov eax, [rbx + DOC_NODE_COUNT]
    cmp eax, CSS_EXT_MAX_NODES
    jbe .ext_clr_cnt
    mov eax, CSS_EXT_MAX_NODES
.ext_clr_cnt:
    shl eax, 8                  ; * CE_SIZE (256)
    test eax, eax
    jz .ext_clr_done
    lea rdi, [rel g_css_ext]
    mov esi, eax
    call mem_zero
.ext_clr_done:

    mov eax, [rbx + DOC_EXT_CSS_COUNT]
    mov [rbx + DOC_CSS_RULE_COUNT], eax
    mov r12d, [rbx + DOC_NODE_COUNT]
    test r12d, r12d
    jz .done

    ; Collect and parse all <style> blocks AND <link rel="...stylesheet..." href="data:text/css,..."> in document order!
    xor r13d, r13d
.style_scan:
    cmp r13d, r12d
    jae .cascade
    mov rax, [rbx + DOC_NODES_PTR]
    mov rcx, r13
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    jne .style_next
    mov edx, [rax + rcx + NODE_TAG_ID]
    cmp edx, TAG_STYLE
    je .do_style_tag
    cmp edx, TAG_LINK
    je .do_link_data_css
    jmp .style_next

.do_link_data_css:
    ; Check rel contains "stylesheet" (CI)
    mov rdi, rbx
    mov esi, r13d
    lea rdx, [rel cs_attr_rel]
    mov ecx, 3
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .style_next
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    lea rdx, [rel cs_stylesheet]
    mov ecx, 10
    call str_find_substr_ci
    test rax, rax
    js .style_next
    ; Check href starts with "data:text/css" (CI)
    mov rdi, rbx
    mov esi, r13d
    lea rdx, [rel cs_attr_href]
    mov ecx, 4
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .style_next
    cmp qword [rsp + 8], 14
    jb .style_next
    mov rdi, [rsp]
    lea rsi, [rel cs_data_css]
    mov edx, 13
    call str_casecmp
    test rax, rax
    jnz .style_next
    ; Decode data:text/css URI into DOC_ARENA & parse stylesheet!
    mov r14, [rsp + 8]          ; cap = href_len + 1
    inc r14
    lea rdi, [rbx + DOC_ARENA]
    mov rsi, r14
    call arena_alloc
    test rax, rax
    jz .style_next
    push rax
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    mov rdx, rax
    mov rcx, r14
    call data_uri_decode
    pop rdi                     ; decoded_ptr
    test rax, rax
    jle .style_next
    mov rsi, rdi
    mov rdx, rax
    mov rdi, rbx
    call css_parse_stylesheet
    jmp .style_next

.do_style_tag:
    mov r14d, [rax + rcx + NODE_FIRST_CHILD]
.st_child:
    test r14d, r14d
    js .style_next
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r14d
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_TEXT
    jne .st_cnext
    mov rdi, rbx
    mov rsi, [rax + rcx + NODE_TEXT_PTR]
    mov edx, [rax + rcx + NODE_TEXT_LEN]
    call css_parse_stylesheet
.st_cnext:
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r14d
    shl rcx, 7
    mov r14d, [rax + rcx + NODE_NEXT_SIBLING]
    jmp .st_child
.style_next:
    inc r13d
    jmp .style_scan

.cascade:
    mov rdi, rbx
    xor esi, esi                ; start at root node 0
    mov edx, -1                 ; parent = -1
    call css_style_subtree

.done:
    add rsp, 24
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
