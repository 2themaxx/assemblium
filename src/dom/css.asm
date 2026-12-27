; src/dom/css.asm - Pure x86-64 CSS Parser, Specificity Cascade & Style Engine
; Zero libc, zero external libraries.

%include "syscall.inc"
%include "abi.inc"

extern dom_get_attr, dom_tag_from_name, dom_node_matches_simple
extern arena_strdup
extern str_casecmp, str_eq_ci, dec_to_i64, hex_to_u64

; Reserved slot in DomDoc (bytes 136..255) tracking external stylesheet rules
%define DOC_EXT_CSS_COUNT   136

; CssRule struct (96 bytes each, stored in DOC_CSS_RULES_PTR)
%define RULE_SEL_PTR        0
%define RULE_SEL_LEN        8
%define RULE_SPEC           12
%define RULE_DECL_PTR       16
%define RULE_DECL_LEN       24
%define RULE_ORDER          28
%define RULE_SIZE           96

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

; CSS property names
cp_color:           db "color", 0
cp_bg:              db "background", 0
cp_bg_color:        db "background-color", 0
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
cp_font_weight:     db "font-weight", 0
cp_font_style:      db "font-style", 0
cp_text_align:      db "text-align", 0
cp_border:          db "border", 0
cp_border_col:      db "border-color", 0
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
cv_rem:             db "rem", 0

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
    dq cn_transparent
    dd 0x00000000, 11
%define NAMED_COLOR_COUNT 28

section .text

global css_apply_document, css_parse_inline_prop, css_parse_color, css_parse_external_sheet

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
; Internal: strip_important(rdi=ptr, rsi=len) -> rax=ptr, rdx=new_len
; ============================================================================
strip_important:
    call trim_ws
    mov rdi, rax
    mov rsi, rdx
    cmp rsi, 10
    jb .done
    push rdi
    push rsi
    lea rdi, [rdi + rsi - 10]
    lea rsi, [rel cv_important]
    mov edx, 10
    call str_casecmp
    pop rsi
    pop rdi
    test rax, rax
    jnz .done
    sub rsi, 10
    call trim_ws
    ret
.done:
    mov rax, rdi
    mov rdx, rsi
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
; Internal: css_parse_length(rdi=ptr, rsi=len) -> eax = px (clamped 0..200)
; Supports px, em (*16), rem (*16), fractional like 1.5em, bare numbers, auto (->0).
; ============================================================================
css_parse_length:
    push rbx
    push r12
    push r13
    sub rsp, 16
    call trim_ws
    mov r12, rax
    mov r13, rdx
    test r13, r13
    jz .zero

    ; Parse integer part
    mov rdi, r12
    mov rsi, r13
    mov rdx, rsp
    call dec_to_i64
    test rax, rax
    jz .zero
    mov rbx, [rsp]              ; integer part
    mov rcx, rax                ; consumed

    ; Optional fractional digit (.d)
    xor r8d, r8d                ; tenths (0..9)
    cmp rcx, r13
    jae .chk_unit
    cmp byte [r12 + rcx], '.'
    jne .chk_unit
    inc rcx
    cmp rcx, r13
    jae .chk_unit
    movzx eax, byte [r12 + rcx]
    sub eax, '0'
    cmp eax, 9
    ja .skip_frac
    mov r8d, eax
.skip_frac:
    cmp rcx, r13
    jae .chk_unit
    movzx eax, byte [r12 + rcx]
    sub eax, '0'
    cmp eax, 9
    ja .chk_unit
    inc rcx
    jmp .skip_frac

.chk_unit:
    ; Check unit at r12 + rcx (len = r13 - rcx)
    mov rdx, r13
    sub rdx, rcx
    cmp rdx, 2
    je .chk_em
    cmp rdx, 3
    je .chk_rem
    jmp .clamp

.chk_em:
    lea rdi, [r12 + rcx]
    lea rsi, [rel cv_em]
    mov edx, 2
    push r8
    call str_casecmp
    pop r8
    test rax, rax
    jz .scale_em
    jmp .clamp

.chk_rem:
    lea rdi, [r12 + rcx]
    lea rsi, [rel cv_rem]
    mov edx, 3
    push r8
    call str_casecmp
    pop r8
    test rax, rax
    jnz .clamp

.scale_em:
    imul rbx, 16
    imul r8d, 16
    mov eax, r8d
    xor edx, edx
    mov ecx, 10
    div ecx
    add rbx, rax

.clamp:
    test rbx, rbx
    jns .c_max
    xor ebx, ebx
.c_max:
    cmp rbx, 200
    jbe .ret
    mov ebx, 200
.ret:
    mov eax, ebx
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret
.zero:
    xor eax, eax
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: parse_box_shorthand(rdi=val, rsi=len, rdx=out_4_dwords)
; Parses 1..4 space-separated lengths into [top, bot, left, right] matching NODE_STYLE_M_* order!
; ============================================================================
parse_box_shorthand:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp..rsp+15]: parsed vals v0, v1, v2, v3
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx                ; out_4_dwords (top, bot, left, right)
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
    lea rdi, [r12 + r8]
    mov rsi, r14
    sub rsi, r8
    call css_parse_length
    mov [rsp + r15 * 4], eax
    inc r15d
    jmp .tok_loop

.assign:
    test r15d, r15d
    jz .done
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
    add rsp, 24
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
; css_parse_inline_prop(rdi=node_ptr, rsi=prop_ptr, rdx=prop_len, rcx=val_ptr, r8=val_len)
; ============================================================================
css_parse_inline_prop:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp]=tmp_col/num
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

    ; Trim val & strip !important
    mov rdi, rcx
    mov rsi, r8
    call strip_important
    mov r14, rax                ; val_ptr
    mov r15, rdx                ; val_len

    test r13, r13
    jz .done
    test r15, r15
    jz .done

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
    jnz .do_bg
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_bg]
    mov ecx, 10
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

    ; --- font-weight ---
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

    ; --- border / border-color / border-radius ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .do_border
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel cp_border_col]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .do_border_col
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

.do_bg:
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call scan_shorthand_color
    test eax, eax
    jz .done
    mov eax, [rsp]
    mov [rbx + NODE_STYLE_BG], eax
    test eax, 0xFF000000
    jz .bg_trans
    or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    jmp .done
.bg_trans:
    and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_HAS_BG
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
.set_flex:
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_FLEX
    jmp .done
.set_grid:
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_GRID
    jmp .done
.set_blk:
    mov byte [rbx + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    jmp .done

.do_margin:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rbx + NODE_STYLE_M_TOP]
    call parse_box_shorthand
    jmp .done
.do_m_top:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    mov [rbx + NODE_STYLE_M_TOP], eax
    jmp .done
.do_m_bot:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    mov [rbx + NODE_STYLE_M_BOT], eax
    jmp .done
.do_m_left:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    mov [rbx + NODE_STYLE_M_LEFT], eax
    jmp .done
.do_m_right:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    mov [rbx + NODE_STYLE_M_RIGHT], eax
    jmp .done

.do_padding:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rbx + NODE_STYLE_P_TOP]
    call parse_box_shorthand
    jmp .done
.do_p_top:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    mov [rbx + NODE_STYLE_P_TOP], eax
    jmp .done
.do_p_bot:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    mov [rbx + NODE_STYLE_P_BOT], eax
    jmp .done
.do_p_left:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    mov [rbx + NODE_STYLE_P_LEFT], eax
    jmp .done
.do_p_right:
    mov rdi, r14
    mov rsi, r15
    call css_parse_length
    mov [rbx + NODE_STYLE_P_RIGHT], eax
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
    ; "none", "0", "0px", "0 ..." clears border
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel cv_none]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .border_clear
    cmp r15, 1
    jb .border_set
    cmp byte [r14], '0'
    jne .border_set
    cmp r15, 1
    je .border_clear
    movzx eax, byte [r14 + 1]
    cmp al, ' '
    jbe .border_clear
    cmp al, 'p'
    je .border_clear
    cmp al, 'P'
    je .border_clear
.border_set:
    or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    mov dword [rbx + NODE_STYLE_BORDER_COL], 0xFFCCCCCC
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call scan_shorthand_color
    test eax, eax
    jz .done
    mov eax, [rsp]
    mov [rbx + NODE_STYLE_BORDER_COL], eax
    jmp .done
.border_clear:
    and byte [rbx + NODE_STYLE_FLAGS], ~SFLAG_HAS_BORDER
    jmp .done

.do_border_col:
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call css_parse_color
    test eax, eax
    jz .done
    mov eax, [rsp]
    mov [rbx + NODE_STYLE_BORDER_COL], eax
    or byte [rbx + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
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
    ; static / relative / absolute: clear fixed/sticky flags
    and dword [rbx + NODE_FLAGS], ~(NFLAG_POS_FIXED | NFLAG_POS_STICKY)
    jmp .done
.pos_fixed:
    and dword [rbx + NODE_FLAGS], ~NFLAG_POS_STICKY
    or dword [rbx + NODE_FLAGS], NFLAG_POS_FIXED
    jmp .done
.pos_sticky:
    and dword [rbx + NODE_FLAGS], ~NFLAG_POS_FIXED
    or dword [rbx + NODE_FLAGS], NFLAG_POS_STICKY

.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_apply_decls(rdi=node_ptr, rsi=decl_ptr, rdx=decl_len)
; Parses semicolon-separated "prop: val;" declarations (skipping /*...*/ comments).
; ============================================================================
css_apply_decls:
    push rbx
    push r12
    push r13
    push r14
    push r15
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
.find_semi:
    cmp r14, r13
    jae .got_val
    cmp byte [r12 + r14], ';'
    je .got_val
    inc r14
    jmp .find_semi

.got_val:
    mov r10, r14
    sub r10, r9                 ; val_len
    mov rdi, rbx
    lea rsi, [r12 + r15]
    mov rdx, r8
    lea rcx, [r12 + r9]
    mov r8, r10
    call css_parse_inline_prop
    jmp .loop

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_calc_specificity(rdi=sel_ptr, rsi=sel_len) -> eax = spec (or -1 if unsupported)
; Rejects pseudo-selectors containing ':' so :hover/:before don't apply statically.
; ============================================================================
css_calc_specificity:
    xor eax, eax                ; spec = 0
    xor ecx, ecx                ; i = 0
    mov edx, 1                  ; expect_tag_start = 1
.loop:
    cmp rcx, rsi
    jae .done
    movzx r8d, byte [rdi + rcx]
    cmp r8b, ':'
    je .reject
    cmp r8b, '['
    je .reject
    cmp r8b, '#'
    je .id
    cmp r8b, '.'
    je .cls
    cmp r8b, ' '
    jbe .sep
    cmp r8b, '>'
    je .sep
    cmp r8b, '+'
    je .sep
    cmp r8b, '~'
    je .sep
    cmp r8b, '*'
    je .star
    test edx, edx
    jz .next
    ; Tag start
    add eax, 1
    xor edx, edx
    jmp .next
.id:
    add eax, 100
    xor edx, edx
    jmp .next
.cls:
    add eax, 10
    xor edx, edx
    jmp .next
.star:
    xor edx, edx
    jmp .next
.sep:
    mov edx, 1
.next:
    inc rcx
    jmp .loop
.done:
    ret
.reject:
    mov eax, -1
    ret

; ============================================================================
; Internal: css_parse_stylesheet(rdi=doc, rsi=css_ptr, rdx=css_len)
; Parses rules from a <style> text block into DOC_CSS_RULES_PTR.
; ============================================================================
css_parse_stylesheet:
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

.top_loop:
    cmp r14, r13
    jae .done
    ; Skip whitespace and /*...*/ comments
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
    ; Skip @-rule: scan to ';' or balanced '{ ... }'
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
    mov ecx, 1                  ; brace depth
.at_bloop:
    cmp r14, r13
    jae .done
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
    jmp .top_loop

.read_rule:
    mov [rsp], r14              ; sel_start
.find_lb:
    cmp r14, r13
    jae .done
    movzx eax, byte [r12 + r14]
    cmp al, '{'
    je .got_lb
    cmp al, '}'
    je .t_inc
    inc r14
    jmp .find_lb

.got_lb:
    mov [rsp + 8], r14          ; sel_end
    inc r14                     ; past '{'
    lea rax, [r12 + r14]
    mov [rsp + 16], rax         ; decl_ptr
    mov r15, r14                ; decl_start
.find_rb:
    cmp r14, r13
    jae .got_rb
    cmp byte [r12 + r14], '}'
    je .got_rb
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
    ; Split [rsp]..[rsp+8] by ',' and add a CssRule for each selector
    mov r15, [rsp]
.comma_loop:
    cmp r15, [rsp + 8]
    jae .top_loop
    mov r8, r15                 ; seg_start
.find_comma:
    cmp r15, [rsp + 8]
    jae .seg_done
    cmp byte [r12 + r15], ','
    je .seg_done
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
    push rax
    push rdx
    mov rdi, rax
    mov rsi, rdx
    call css_calc_specificity
    pop rdx
    pop rcx                     ; sel_ptr
    test eax, eax
    js .comma_loop              ; rejected selector (:hover etc.)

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
    ret

; ============================================================================
; Internal: css_selector_matches(rdi=doc, rsi=node_idx, rdx=sel_ptr, rcx=sel_len) -> eax=1/0
; Matches simple selectors and descendant/child selectors (e.g. "body p", ".card > h2").
; ============================================================================
css_selector_matches:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16                 ; [rsp]=node_idx, [rsp+8]=direct_child_flag
    mov rbx, rdi                ; doc
    mov [rsp], rsi              ; node_idx
    mov r12, rdx                ; sel_ptr
    mov r13, rcx                ; sel_len
    mov qword [rsp + 8], 0

    ; Find last separator (' ', '\t', '\n', '\r', '>', '+', '~')
    mov r14, r13
.find_sep:
    test r14, r14
    jz .simple_only
    dec r14
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .got_sep
    cmp al, '>'
    je .got_sep
    cmp al, '+'
    je .got_sep
    cmp al, '~'
    je .got_sep
    jmp .find_sep

.simple_only:
    mov rdi, rbx
    mov rsi, [rsp]
    mov rdx, r12
    mov rcx, r13
    call dom_node_matches_simple
    jmp .ret

.got_sep:
    ; Rightmost simple selector is [r14+1 .. r13)
    lea rdx, [r12 + r14 + 1]
    mov rcx, r13
    sub rcx, r14
    dec rcx
    mov rdi, rbx
    mov rsi, [rsp]
    call dom_node_matches_simple
    test eax, eax
    jz .ret

    ; Trim trailing spaces / combinator from left part [0 .. r14+1)
    mov r15, r14
    inc r15
.trim_comb:
    test r15, r15
    jz .yes
    movzx eax, byte [r12 + r15 - 1]
    cmp al, '>'
    jne .tc_sp
    mov qword [rsp + 8], 1
    dec r15
    jmp .trim_comb
.tc_sp:
    cmp al, ' '
    jbe .tc_dec
    cmp al, '+'
    je .tc_dec
    cmp al, '~'
    je .tc_dec
    jmp .find_anc_tok
.tc_dec:
    dec r15
    jmp .trim_comb

.find_anc_tok:
    ; Extract rightmost simple token of left part [0..r15)
    mov r14, r15
.fat_loop:
    test r14, r14
    jz .anc_walk
    movzx eax, byte [r12 + r14 - 1]
    cmp al, ' '
    jbe .anc_walk
    cmp al, '>'
    je .anc_walk
    cmp al, '+'
    je .anc_walk
    cmp al, '~'
    je .anc_walk
    dec r14
    jmp .fat_loop

.anc_walk:
    ; Ancestor simple selector is [r12 + r14 .. r12 + r15)
    sub r15, r14                ; anc_len
    lea r12, [r12 + r14]        ; anc_ptr
    mov rax, [rbx + DOC_NODES_PTR]
    mov rcx, [rsp]
    shl rcx, 7
    mov r14d, [rax + rcx + NODE_PARENT]
.aw_loop:
    test r14d, r14d
    js .no
    mov rdi, rbx
    mov esi, r14d
    mov rdx, r12
    mov rcx, r15
    call dom_node_matches_simple
    test eax, eax
    jnz .yes
    cmp qword [rsp + 8], 1
    je .no                      ; direct child combinator '>'
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r14d
    shl rcx, 7
    mov r14d, [rax + rcx + NODE_PARENT]
    jmp .aw_loop

.yes:
    mov eax, 1
    jmp .ret
.no:
    xor eax, eax
.ret:
    add rsp, 16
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
    cmp eax, TAG_SVG
    je .ua_inline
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
; Internal: css_apply_rules_tier(rdi=doc, rsi=node_idx, rdx=node_ptr, ecx=min_spec, r8d=max_spec)
; ============================================================================
css_apply_rules_tier:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp]=min_spec, [rsp+4]=max_spec, [rsp+8]=node_idx, [rsp+16]=node_ptr
    mov rbx, rdi
    mov [rsp], ecx
    mov [rsp + 4], r8d
    mov [rsp + 8], rsi
    mov [rsp + 16], rdx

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
    mov rdi, rbx
    mov rsi, [rsp + 8]
    mov rdx, [r15 + RULE_SEL_PTR]
    mov ecx, [r15 + RULE_SEL_LEN]
    call css_selector_matches
    test eax, eax
    jz .next
    mov rdi, [rsp + 16]
    mov rsi, [r15 + RULE_DECL_PTR]
    mov edx, [r15 + RULE_DECL_LEN]
    call css_apply_decls
.next:
    inc r14d
    jmp .loop
.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: css_style_subtree(rdi=doc, rsi=node_idx, edx=parent_idx)
; Top-down DFS cascade: inherit -> UA defaults -> stylesheet rules -> inline style.
; ============================================================================
css_style_subtree:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp]=vp, [rsp+8]=vl, [rsp+16]=parent_hidden
    mov rbx, rdi                ; doc
    mov r12d, esi               ; node_idx
    mov r13d, edx               ; parent_idx
    mov qword [rsp + 16], 0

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
    and dword [r14 + NODE_FLAGS], ~(NFLAG_HIDDEN | NFLAG_POS_FIXED | NFLAG_POS_STICKY)
    mov byte [r14 + NODE_GRID_COLS_OFF], 0

    ; 1. Inherit from parent (fg, weight, italic, align, scale, underline, display:none)
    test r13d, r13d
    js .after_inherit
    movsxd rcx, r13d
    shl rcx, 7
    lea r15, [rax + rcx]        ; parent_ptr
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

    ; 3. Apply stylesheet rules in specificity tiers: 0..9, 10..99, 100..999999
    cmp dword [rbx + DOC_CSS_RULE_COUNT], 0
    je .inline_style
    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    xor ecx, ecx
    mov r8d, 9
    call css_apply_rules_tier

    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    mov ecx, 10
    mov r8d, 99
    call css_apply_rules_tier

    mov rdi, rbx
    mov esi, r12d
    mov rdx, r14
    mov ecx, 100
    mov r8d, 999999
    call css_apply_rules_tier

.inline_style:
    ; 3b. Legacy HTML bgcolor="..." attribute (e.g. Hacker News #ff6600 / #f6f6ef)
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
    ; 3c. Legacy HTML align="center"|"left"|"right" attribute (e.g. Google <td align="center">)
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
    ; 4. Inline style="..." attribute
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel cs_attr_style]
    mov ecx, 5
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .chk_hidden_attr
    mov rdi, r14
    mov rsi, [rsp]
    mov rdx, [rsp + 8]
    call css_apply_decls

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
    add rsp, 24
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
    mov rbx, rdi

    mov eax, [rbx + DOC_EXT_CSS_COUNT]
    mov [rbx + DOC_CSS_RULE_COUNT], eax
    mov r12d, [rbx + DOC_NODE_COUNT]
    test r12d, r12d
    jz .done

    ; Collect and parse all <style> blocks
    xor r13d, r13d
.style_scan:
    cmp r13d, r12d
    jae .cascade
    mov rax, [rbx + DOC_NODES_PTR]
    mov rcx, r13
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    jne .style_next
    cmp dword [rax + rcx + NODE_TAG_ID], TAG_STYLE
    jne .style_next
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
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
