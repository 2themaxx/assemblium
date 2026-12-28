; src/render/pdf_view.asm - Pure x86-64 NASM Native Built-In PDF Viewer (v0.8.0)
; Opens PDF 1.4-1.7 documents directly inside a browser tab with zero pdf.js/Poppler.
; Features:
;   - Classic xref tables, PDF 1.5+ compressed /XRef streams (FlateDecode + PNG
;     predictors), /ObjStm object streams, and linear N G obj fallback scan
;   - Recursive /Pages -> /Kids page tree (up to 256 pages) with /MediaBox, /CropBox,
;     and /Resources inheritance
;   - Full graphics state stack (q/Q, 2D affine CTM cm, RGB/Gray/CMYK colors)
;   - Vector path builder & software rasterizer (m/l/c/v/y/h/re, cubic Bezier
;     flattening, nonzero & even-odd scanline fill, stroked paths, clipping W/W*)
;   - Text engine (BT/ET, Tf bold/mono/italic detection, Td/TD/T*/Tm/TL, Tj/'/"/TJ,
;     literal escapes & octal & hex strings via fb_draw_text_styled)
;   - Embedded Image XObjects (Do): DCTDecode JPEG, FlateDecode & raw RGB/Gray/CMYK,
;     plus Form XObjects
;   - Dark PDF viewer toolbar (36px) with Prev/Next navigation and 50%-200% zoom

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern inflate_zlib, inflate_raw
extern jpeg_decode
extern u64_to_dec
extern fb_set_clip, fb_clear_clip
extern fb_fill_rect, fb_draw_rect_outline, fb_fill_rounded_rect
extern fb_draw_box_shadow, fb_blit_image_scaled
extern fb_draw_text_styled, fb_measure_text_styled

; ============================================================================
; Constants & Limits
; ============================================================================
%define PDFV_MAX_OBJS       8192
%define PDFV_XREF_ALLOC     (PDFV_MAX_OBJS * 16)    ; 128 KB
%define PDFV_MAX_PAGES      256
%define PDFV_SCRATCH_SIZE   (512 * 1024)            ; 512 KB
%define PDFV_TOOLBAR_H      36
%define PDFV_PAGE_TOP_PAD   20
%define PDFV_PAGE_BOT_PAD   28
%define PDFV_MAX_GSTACK     16
%define PDFV_MAX_OPS        64
%define PDFV_MAX_SEGS       4096
%define PDFV_MAX_ISECTS     256
%define PDFV_BEZIER_STEPS   12

; XrefEntry (16 bytes)
%define XE_OFFSET           0       ; qword (file offset or objstm num)
%define XE_GEN              8       ; dword (gen or index in objstm)
%define XE_TYPE             12      ; byte (0=none, 1=normal, 2=objstm)
%define XE_SIZE             16

; PageEntry (64 bytes, shift by 6)
%define PG_OBJ_NUM          0       ; dword
%define PG_RES_OBJ          4       ; dword (0 if inline)
%define PG_RES_PTR          8       ; qword
%define PG_RES_LEN          16      ; qword
%define PG_MB_X0            24      ; f64
%define PG_MB_Y0            32      ; f64
%define PG_MB_X1            40      ; f64
%define PG_MB_Y1            48      ; f64
%define PG_SIZE             64

; Graphics State Stack Entry (96 bytes)
%define GS_A                0       ; f64
%define GS_B                8       ; f64
%define GS_C                16      ; f64
%define GS_D                24      ; f64
%define GS_E                32      ; f64
%define GS_F                40      ; f64
%define GS_FILL_COL         48      ; dword (0xAARRGGBB)
%define GS_STROKE_COL       52      ; dword (0xAARRGGBB)
%define GS_LINE_W           56      ; f64
%define GS_FONT_SIZE        64      ; f64
%define GS_FONT_STYLE       72      ; dword (bit0=bold, bit1=mono, bit2=italic)
%define GS_CLIP_X0          76      ; dword
%define GS_CLIP_Y0          80      ; dword
%define GS_CLIP_X1          84      ; dword
%define GS_CLIP_Y1          88      ; dword
%define GS_SIZE             96

; Operand Stack Entry (24 bytes)
%define OP_KIND             0       ; dword (1=num, 2=name, 3=litstr, 4=hexstr, 5=array)
%define OP_VAL              8       ; f64 or ptr
%define OP_LEN              16      ; qword
%define OP_SIZE             24

%define OPK_NUM             1
%define OPK_NAME            2
%define OPK_STR             3
%define OPK_HEX             4
%define OPK_ARR             5

; Scratch Buffer Offsets (512 KB total)
%define PVS_SEGS            0               ; 4096 * 32 = 131072 B (x0,y0,x1,y1 f64)
%define PVS_ISECT_X         131072          ; 256 * 8   = 2048 B
%define PVS_ISECT_DIR       133120          ; 256 * 4   = 1024 B
%define PVS_TEXT_BUF        135168          ; 8192 B (UTF-8 decoded text)
%define PVS_GSTACK          143360          ; 16 * 96   = 1536 B
%define PVS_OPSTACK         145408          ; 64 * 24   = 1536 B

; ============================================================================
; Read-Only Data
; ============================================================================
section .rodata
align 8
pv_d0:              dq 0.0
pv_d1:              dq 1.0
pv_dneg1:           dq -1.0
pv_dhalf:           dq 0.5
pv_d255:            dq 255.0
pv_d10:             dq 10.0
pv_d100:            dq 100.0
pv_d1000:           dq 1000.0
pv_d612:            dq 612.0
pv_d792:            dq 792.0
pv_d12:             dq 12.0
pv_d96_72:          dq 1.3333333333333333   ; 96.0 / 72.0
pv_dinv12:          dq 0.08333333333333333  ; 1.0 / 12.0
pv_d3:              dq 3.0
pv_dascent:         dq 0.80
pv_deps:            dq 0.000001
pv_dneg1000:        dq -1000.0

s_pdf_sig:          db "%PDF-"
s_startxref:        db "startxref"
s_xref:             db "xref"
s_trailer:          db "trailer"
s_stream:           db "stream"
s_endstream:        db "endstream"
s_endobj:           db "endobj"
s_def_title:        db "Document.pdf", 0

; PDF Dictionary Keys
k_Root:             db "Root", 0
k_Prev:             db "Prev", 0
k_Size:             db "Size", 0
k_Type:             db "Type", 0
k_Subtype:          db "Subtype", 0
k_Pages:            db "Pages", 0
k_Page:             db "Page", 0
k_Kids:             db "Kids", 0
k_MediaBox:         db "MediaBox", 0
k_CropBox:          db "CropBox", 0
k_Resources:        db "Resources", 0
k_Contents:         db "Contents", 0
k_Length:           db "Length", 0
k_Filter:           db "Filter", 0
k_DecodeParms:      db "DecodeParms", 0
k_Predictor:        db "Predictor", 0
k_Columns:          db "Columns", 0
k_Colors:           db "Colors", 0
k_BPC:              db "BitsPerComponent", 0
k_W:                db "W", 0
k_Index:            db "Index", 0
k_XRef:             db "XRef", 0
k_XRefStm:          db "XRefStm", 0
k_First:            db "First", 0
k_N:                db "N", 0
k_Font:             db "Font", 0
k_BaseFont:         db "BaseFont", 0
k_XObject:          db "XObject", 0
k_Image:            db "Image", 0
k_Form:             db "Form", 0
k_Width:            db "Width", 0
k_Height:           db "Height", 0
k_ColorSpace:       db "ColorSpace", 0
k_Matrix:           db "Matrix", 0
k_Catalog:          db "Catalog", 0

; Filter / ColorSpace / Style substrings
k_FlateDecode:      db "FlateDecode", 0
k_Fl:               db "Fl", 0
k_DCTDecode:        db "DCTDecode", 0
k_DCT:              db "DCT", 0
k_DeviceGray:       db "DeviceGray", 0
k_DeviceCMYK:       db "DeviceCMYK", 0
k_G_short:          db "G", 0
k_CMYK_short:       db "CMYK", 0
k_Bold:             db "bold", 0
k_Black:            db "black", 0
k_Heavy:            db "heavy", 0
k_Courier:          db "courier", 0
k_Mono:             db "mono", 0
k_Italic:           db "italic", 0
k_Oblique:          db "oblique", 0

; Toolbar UI strings
s_tb_pdf:           db "PDF", 0
s_tb_prev:          db "< Prev", 0
s_tb_next:          db "Next >", 0
s_tb_page:          db "Page ", 0
s_tb_slash:         db " / ", 0
s_tb_minus:         db "-", 0
s_tb_plus:          db "+", 0

; ============================================================================
; BSS (Zero-Initialized State, 0 Bytes on Disk)
; ============================================================================
section .bss
align 8
g_pv_active:        resd 1
g_pv_cur_page:      resd 1
g_pv_page_count:    resd 1
g_pv_zoom_pct:      resd 1
g_pv_drawn_ops:     resd 1
g_pv_drawn_imgs:    resd 1
g_pv_title_len:     resd 1
g_pv_pad0:          resd 1

g_pv_pdf_ptr:       resq 1
g_pv_pdf_len:       resq 1
g_pv_pdf_cap:       resq 1
g_pv_xref_ptr:      resq 1
g_pv_xref_cap:      resq 1
g_pv_scratch:       resq 1
g_pv_scratch_cap:   resq 1

; Cached decompressed ObjStm (for PDF 1.5+ Type 2 compressed objects)
g_pv_ostm_num:      resd 1
g_pv_ostm_first:    resd 1
g_pv_ostm_n:        resd 1
g_pv_ostm_pad:      resd 1
g_pv_ostm_ptr:      resq 1
g_pv_ostm_len:      resq 1
g_pv_ostm_cap:      resq 1

; Active Render Context (valid during pdf_view_render_page)
g_pv_fb:            resq 1
g_pv_res_ptr:       resq 1      ; current page /Resources dict ptr
g_pv_res_end:       resq 1      ; current page /Resources dict end
g_pv_vp_x0:         resd 1
g_pv_vp_y0:         resd 1
g_pv_vp_x1:         resd 1
g_pv_vp_y1:         resd 1
g_pv_gdepth:        resd 1      ; current graphics state index (0..15)
g_pv_seg_cnt:       resd 1      ; current path segment count
g_pv_has_cur:       resd 1      ; 1 if path current point valid
g_pv_pending_clip:  resd 1      ; 1 if W/W* pending
g_pv_in_text:       resd 1      ; 1 if inside BT..ET
g_pv_form_depth:    resd 1      ; Form XObject recursion guard

align 8
g_pv_cur_x:         resq 1      ; f64 path current point (user space)
g_pv_cur_y:         resq 1
g_pv_sub_x:         resq 1      ; f64 subpath start (user space)
g_pv_sub_y:         resq 1
g_pv_tm:            resq 6      ; Text Matrix [a b c d e f]
g_pv_tlm:           resq 6      ; Text Line Matrix [a b c d e f]
g_pv_tl:            resq 1      ; Text Leading (f64)

g_pv_title:         resb 128
align 8
g_pv_pages:         resb (PDFV_MAX_PAGES * PG_SIZE)     ; 16 KB

; ============================================================================
; Code Section
; ============================================================================
section .text

global pdf_view_is_pdf
global pdf_view_load
global pdf_view_paint_toolbar
global pdf_view_render_page
global pdf_view_handle_click
global pdf_view_handle_key
global pdf_view_get_info
global pdf_view_close

; ============================================================================
; Section 1: Low-Level PDF Lexer & Parser Primitives
; ============================================================================

; _pv_is_ws(dil=byte) -> eax (1 if PDF whitespace else 0)
_pv_is_ws:
    cmp dil, ' '
    je .y
    cmp dil, 10
    je .y
    cmp dil, 13
    je .y
    cmp dil, 9
    je .y
    cmp dil, 12
    je .y
    test dil, dil
    jz .y
    xor eax, eax
    ret
.y:
    mov eax, 1
    ret

; _pv_is_delim(dil=byte) -> eax (1 if PDF delimiter or whitespace else 0)
_pv_is_delim:
    call _pv_is_ws
    test eax, eax
    jnz .y
    cmp dil, '('
    je .y
    cmp dil, ')'
    je .y
    cmp dil, '<'
    je .y
    cmp dil, '>'
    je .y
    cmp dil, '['
    je .y
    cmp dil, ']'
    je .y
    cmp dil, '{'
    je .y
    cmp dil, '}'
    je .y
    cmp dil, '/'
    je .y
    cmp dil, '%'
    je .y
    xor eax, eax
    ret
.y:
    mov eax, 1
    ret

; _pv_skip_ws(rdi=ptr, rsi=end) -> rax=new_ptr
; Skips PDF whitespace and %...EOL comments.
_pv_skip_ws:
    mov rax, rdi
.lp:
    cmp rax, rsi
    jae .done
    movzx edx, byte [rax]
    cmp dl, ' '
    je .adv
    cmp dl, 10
    je .adv
    cmp dl, 13
    je .adv
    cmp dl, 9
    je .adv
    cmp dl, 12
    je .adv
    test dl, dl
    jz .adv
    cmp dl, '%'
    jne .done
    ; Skip comment until CR or LF
.cmt:
    inc rax
    cmp rax, rsi
    jae .done
    movzx edx, byte [rax]
    cmp dl, 10
    je .adv
    cmp dl, 13
    je .adv
    jmp .cmt
.adv:
    inc rax
    jmp .lp
.done:
    ret

; _pv_parse_int(rdi=ptr, rsi=end, rdx=out_end_ptr) -> rax=i64, ecx=1 ok / 0 fail
_pv_parse_int:
    push rbx
    push r12
    mov r12, rdx                ; out_end_ptr
    call _pv_skip_ws
    mov rbx, rax
    xor eax, eax
    xor ecx, ecx
    xor r8d, r8d                ; neg
    cmp rbx, rsi
    jae .fail
    movzx edx, byte [rbx]
    cmp dl, '-'
    jne .chk_plus
    mov r8d, 1
    inc rbx
    jmp .digits
.chk_plus:
    cmp dl, '+'
    jne .digits
    inc rbx
.digits:
    cmp rbx, rsi
    jae .chk_ok
    movzx edx, byte [rbx]
    sub edx, '0'
    cmp edx, 9
    ja .chk_ok
    imul rax, rax, 10
    add rax, rdx
    inc ecx
    inc rbx
    jmp .digits
.chk_ok:
    test ecx, ecx
    jz .fail
    test r8d, r8d
    jz .pos
    neg rax
.pos:
    test r12, r12
    jz .ok
    mov [r12], rbx
.ok:
    mov ecx, 1
    pop r12
    pop rbx
    ret
.fail:
    test r12, r12
    jz .f2
    mov [r12], rbx
.f2:
    xor eax, eax
    xor ecx, ecx
    pop r12
    pop rbx
    ret

; _pv_parse_num(rdi=ptr, rsi=end, rdx=out_end_ptr) -> xmm0=f64, eax=1 ok / 0 fail
_pv_parse_num:
    push rbx
    push r12
    mov r12, rdx
    call _pv_skip_ws
    mov rbx, rax
    pxor xmm0, xmm0
    xor ecx, ecx                ; digit count
    xor r8d, r8d                ; neg
    cmp rbx, rsi
    jae .fail
    movzx edx, byte [rbx]
    cmp dl, '-'
    jne .chk_p
    mov r8d, 1
    inc rbx
    jmp .int_lp
.chk_p:
    cmp dl, '+'
    jne .int_lp
    inc rbx
.int_lp:
    cmp rbx, rsi
    jae .done_num
    movzx edx, byte [rbx]
    cmp dl, '.'
    je .frac
    sub edx, '0'
    cmp edx, 9
    ja .done_num
    mulsd xmm0, [rel pv_d10]
    cvtsi2sd xmm1, edx
    addsd xmm0, xmm1
    inc ecx
    inc rbx
    jmp .int_lp
.frac:
    inc rbx
    movsd xmm2, [rel pv_d1]     ; div = 1.0
.frac_lp:
    cmp rbx, rsi
    jae .done_num
    movzx edx, byte [rbx]
    sub edx, '0'
    cmp edx, 9
    ja .done_num
    mulsd xmm2, [rel pv_d10]
    cvtsi2sd xmm1, edx
    divsd xmm1, xmm2
    addsd xmm0, xmm1
    inc ecx
    inc rbx
    jmp .frac_lp
.done_num:
    test ecx, ecx
    jz .fail
    test r8d, r8d
    jz .pos
    mulsd xmm0, [rel pv_dneg1]
.pos:
    test r12, r12
    jz .ok
    mov [r12], rbx
.ok:
    mov eax, 1
    pop r12
    pop rbx
    ret
.fail:
    test r12, r12
    jz .f2
    mov [r12], rbx
.f2:
    pxor xmm0, xmm0
    xor eax, eax
    pop r12
    pop rbx
    ret

; _pv_name_eq(rdi=tok_ptr, rsi=tok_len, rdx=cstr) -> eax (1 if equal else 0)
_pv_name_eq:
    xor ecx, ecx
.lp:
    movzx eax, byte [rdx + rcx]
    cmp rcx, rsi
    jae .end_tok
    test al, al
    jz .no
    cmp al, [rdi + rcx]
    jne .no
    inc rcx
    jmp .lp
.end_tok:
    test al, al
    jnz .no
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; _pv_substr_ci(rdi=hay, rsi=hlen, rdx=needle_lower_cstr) -> eax (1 if found)
_pv_substr_ci:
    push rbx
    push r12
    xor r8, r8
.nlen:
    cmp byte [rdx + r8], 0
    je .got_nlen
    inc r8
    jmp .nlen
.got_nlen:
    test r8, r8
    jz .yes
    cmp r8, rsi
    ja .no
    sub rsi, r8
    xor r9, r9
.outer:
    cmp r9, rsi
    ja .no
    xor r10, r10
.inner:
    cmp r10, r8
    jae .yes
    lea r11, [r9 + r10]
    movzx eax, byte [rdi + r11]
    cmp al, 'A'
    jb .lc_ok
    cmp al, 'Z'
    ja .lc_ok
    add al, 32
.lc_ok:
    cmp al, [rdx + r10]
    jne .next_o
    inc r10
    jmp .inner
.next_o:
    inc r9
    jmp .outer
.yes:
    mov eax, 1
    pop r12
    pop rbx
    ret
.no:
    xor eax, eax
    pop r12
    pop rbx
    ret

; _pv_skip_lit_str(rdi=ptr_at_lparen, rsi=end) -> rax=after_rparen
_pv_skip_lit_str:
    mov rax, rdi
    cmp rax, rsi
    jae .done
    cmp byte [rax], '('
    jne .done
    inc rax
    mov ecx, 1                  ; paren depth
.lp:
    cmp rax, rsi
    jae .done
    movzx edx, byte [rax]
    inc rax
    cmp dl, '\'
    jne .chk_p
    cmp rax, rsi
    jae .done
    inc rax
    jmp .lp
.chk_p:
    cmp dl, '('
    jne .chk_c
    inc ecx
    jmp .lp
.chk_c:
    cmp dl, ')'
    jne .lp
    dec ecx
    jnz .lp
.done:
    ret

; _pv_skip_value(rdi=ptr, rsi=end) -> rax=after_val
; Skips one complete PDF value (including N G R indirect reference).
_pv_skip_value:
    push rbx
    push r12
    push r13
    mov r12, rsi                ; end
    call _pv_skip_ws
    mov rbx, rax
    mov r13, rax                ; start ptr to guarantee strict forward progress!
    cmp rbx, r12
    jae .ret_rbx

    movzx eax, byte [rbx]
    ; Literal string (...)
    cmp al, '('
    jne .chk_lt
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_lit_str
    mov rbx, rax
    jmp .ret_rbx

.chk_lt:
    cmp al, '<'
    jne .chk_arr
    lea rcx, [rbx + 1]
    cmp rcx, r12
    jae .adv1
    cmp byte [rcx], '<'
    je .dict
    ; Hex string <...>
    inc rbx
.hex_lp:
    cmp rbx, r12
    jae .ret_rbx
    movzx eax, byte [rbx]
    inc rbx
    cmp al, '>'
    jne .hex_lp
    jmp .ret_rbx

.dict:
    add rbx, 2
    mov r13d, 1                 ; dict depth
.dict_lp:
    cmp rbx, r12
    jae .ret_rbx
    movzx eax, byte [rbx]
    cmp al, '('
    jne .d_cmt
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_lit_str
    mov rbx, rax
    jmp .dict_lp
.d_cmt:
    cmp al, '%'
    jne .d_lt
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_ws
    mov rbx, rax
    jmp .dict_lp
.d_lt:
    cmp al, '<'
    jne .d_gt
    lea rcx, [rbx + 1]
    cmp rcx, r12
    jae .d_adv
    cmp byte [rcx], '<'
    jne .d_adv
    inc r13d
    add rbx, 2
    jmp .dict_lp
.d_gt:
    cmp al, '>'
    jne .d_adv
    lea rcx, [rbx + 1]
    cmp rcx, r12
    jae .d_adv
    cmp byte [rcx], '>'
    jne .d_adv
    add rbx, 2
    dec r13d
    jnz .dict_lp
    jmp .ret_rbx
.d_adv:
    inc rbx
    jmp .dict_lp

.chk_arr:
    cmp al, '['
    jne .chk_name
    inc rbx
    mov r13d, 1                 ; array depth
.arr_lp:
    cmp rbx, r12
    jae .ret_rbx
    movzx eax, byte [rbx]
    cmp al, '('
    jne .a_cmt
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_lit_str
    mov rbx, rax
    jmp .arr_lp
.a_cmt:
    cmp al, '%'
    jne .a_lb
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_ws
    mov rbx, rax
    jmp .arr_lp
.a_lb:
    cmp al, '['
    jne .a_rb
    inc r13d
    inc rbx
    jmp .arr_lp
.a_rb:
    cmp al, ']'
    jne .a_adv
    inc rbx
    dec r13d
    jnz .arr_lp
    jmp .ret_rbx
.a_adv:
    inc rbx
    jmp .arr_lp

.chk_name:
    cmp al, '/'
    jne .atom
    inc rbx
.name_lp:
    cmp rbx, r12
    jae .ret_rbx
    movzx edi, byte [rbx]
    call _pv_is_delim
    test eax, eax
    jnz .ret_rbx
    inc rbx
    jmp .name_lp

.atom:
    ; Check if this is "N G R" indirect reference
    mov rdi, rbx
    mov rsi, r12
    sub rsp, 16
    lea rdx, [rsp]
    call _pv_parse_int
    test ecx, ecx
    jz .plain_atom
    mov rdi, [rsp]
    mov rsi, r12
    lea rdx, [rsp + 8]
    call _pv_parse_int
    test ecx, ecx
    jz .atom_one_num
    mov rdi, [rsp + 8]
    mov rsi, r12
    call _pv_skip_ws
    cmp rax, r12
    jae .atom_one_num
    cmp byte [rax], 'R'
    jne .atom_one_num
    inc rax
    cmp rax, r12
    jae .is_ref
    movzx edi, byte [rax]
    push rax
    call _pv_is_delim
    mov ecx, eax
    pop rax
    test ecx, ecx
    jz .atom_one_num
.is_ref:
    mov rbx, rax
    add rsp, 16
    jmp .ret_rbx
.atom_one_num:
    ; Fall through to consume full token (in case it was float like 12.34)
.plain_atom:
    add rsp, 16
.tok_lp:
    cmp rbx, r12
    jae .ret_rbx
    movzx edi, byte [rbx]
    call _pv_is_delim
    test eax, eax
    jnz .tok_chk
    inc rbx
    jmp .tok_lp
.tok_chk:
    cmp rbx, r13
    jne .ret_rbx
.adv1:
    inc rbx
.ret_rbx:
    mov rax, rbx
    pop r13
    pop r12
    pop rbx
    ret

; _pv_check_ref(rdi=ptr, rsi=end) -> eax = obj_num (>0 if "N G R", else 0)
_pv_check_ref:
    push rbx
    sub rsp, 16
    mov rbx, rsi
    lea rdx, [rsp]
    call _pv_parse_int
    test ecx, ecx
    jz .no
    cmp rax, 1
    jl .no
    cmp rax, PDFV_MAX_OBJS
    jge .no
    mov [rsp + 8], rax          ; obj_num
    mov rdi, [rsp]
    mov rsi, rbx
    lea rdx, [rsp]
    call _pv_parse_int
    test ecx, ecx
    jz .no
    mov rdi, [rsp]
    mov rsi, rbx
    call _pv_skip_ws
    cmp rax, rbx
    jae .no
    cmp byte [rax], 'R'
    jne .no
    inc rax
    cmp rax, rbx
    jae .yes
    movzx edi, byte [rax]
    call _pv_is_delim
    test eax, eax
    jz .no
.yes:
    mov eax, [rsp + 8]
    add rsp, 16
    pop rbx
    ret
.no:
    xor eax, eax
    add rsp, 16
    pop rbx
    ret

; _pv_dict_find(rdi=dict_ptr, rsi=dict_end, rdx=key_cstr) -> rax=val_ptr (or 0), rdx=val_end
_pv_dict_find:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rsi                ; dict_end
    mov r13, rdx                ; key_cstr

    call _pv_skip_ws
    mov rbx, rax
    lea rcx, [rbx + 2]
    cmp rcx, r12
    ja .not_found
    cmp byte [rbx], '<'
    jne .not_found
    cmp byte [rbx + 1], '<'
    jne .not_found
    add rbx, 2

.pair_lp:
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_ws
    mov rbx, rax
    lea rcx, [rbx + 2]
    cmp rcx, r12
    ja .not_found
    cmp byte [rbx], '>'
    jne .chk_key
    cmp byte [rbx + 1], '>'
    je .not_found
.chk_key:
    cmp byte [rbx], '/'
    jne .not_found
    inc rbx
    mov r14, rbx                ; key_start
.kscan:
    cmp rbx, r12
    jae .not_found
    movzx edi, byte [rbx]
    call _pv_is_delim
    test eax, eax
    jnz .kdone
    inc rbx
    jmp .kscan
.kdone:
    mov r15, rbx
    sub r15, r14                ; key_len

    ; Skip whitespace to value start
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_ws
    mov rbx, rax                ; val_start

    ; Find end of value
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_value
    push rax                    ; save val_end

    ; Compare key name
    mov rdi, r14
    mov rsi, r15
    mov rdx, r13
    call _pv_name_eq
    pop rdx                     ; val_end
    test eax, eax
    jnz .found

    mov rbx, rdx
    jmp .pair_lp

.found:
    mov rax, rbx                ; val_start, rdx = val_end
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.not_found:
    xor eax, eax
    xor edx, edx
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Section 2: Object Resolver, XRef Tables, /XRef Streams & /ObjStm
; ============================================================================

; _pv_find_substr(rdi=hay, rsi=hay_end, rdx=needle, rcx=nlen) -> rax=ptr or 0
_pv_find_substr:
    push rbx
    push r12
    mov r8, rsi
    sub r8, rdi
    cmp r8, rcx
    jb .no
    sub rsi, rcx                ; max start ptr
.lp:
    cmp rdi, rsi
    ja .no
    xor r9, r9
.cmp_lp:
    cmp r9, rcx
    jae .yes
    mov al, [rdi + r9]
    cmp al, [rdx + r9]
    jne .next
    inc r9
    jmp .cmp_lp
.next:
    inc rdi
    jmp .lp
.yes:
    mov rax, rdi
    pop r12
    pop rbx
    ret
.no:
    xor eax, eax
    pop r12
    pop rbx
    ret

; _pv_find_endobj(rdi=start, rsi=limit) -> rax=end_ptr (at endobj or limit)
_pv_find_endobj:
    lea rdx, [rel s_endobj]
    mov ecx, 6
    push rsi
    call _pv_find_substr
    pop rsi
    test rax, rax
    jnz .ret
    mov rax, rsi
.ret:
    ret

; _pv_load_objstm_real(edi=objstm_num) -> eax (0 ok, -1 err)
; Decompresses /ObjStm into g_pv_ostm_* cache.
_pv_load_objstm_real:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40

    mov r12d, edi               ; objstm_num
    cmp r12d, [rel g_pv_ostm_num]
    jne .do_load
    cmp qword [rel g_pv_ostm_ptr], 0
    jne .ok_ret

.do_load:
    ; Free previous cached ObjStm
    mov rdi, [rel g_pv_ostm_ptr]
    mov rsi, [rel g_pv_ostm_cap]
    test rdi, rdi
    jz .cleared
    call mem_free_pages
    mov qword [rel g_pv_ostm_ptr], 0
    mov qword [rel g_pv_ostm_len], 0
    mov qword [rel g_pv_ostm_cap], 0
    mov dword [rel g_pv_ostm_num], 0
.cleared:
    ; Look up objstm_num in xref (must be Type 1)
    cmp r12d, 1
    jl .fail
    cmp r12d, PDFV_MAX_OBJS
    jge .fail
    mov rbx, [rel g_pv_xref_ptr]
    mov eax, r12d
    shl rax, 4
    cmp byte [rbx + rax + XE_TYPE], 1
    jne .fail
    mov r13, [rbx + rax + XE_OFFSET]
    add r13, [rel g_pv_pdf_ptr]
    mov r14, [rel g_pv_pdf_ptr]
    add r14, [rel g_pv_pdf_len]
    cmp r13, r14
    jae .fail

    ; Skip "N G obj"
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rsp]
    call _pv_parse_int
    mov rdi, [rsp]
    mov rsi, r14
    lea rdx, [rsp]
    call _pv_parse_int
    mov rdi, [rsp]
    mov rsi, r14
    call _pv_skip_ws
    add rax, 3                  ; skip "obj"
    mov rdi, rax
    mov rsi, r14
    call _pv_skip_ws
    mov r13, rax                ; dict_start

    mov rdi, r13
    mov rsi, r14
    call _pv_skip_value
    mov r15, rax                ; dict_end

    ; Read /First and /N
    mov rdi, r13
    mov rsi, r15
    lea rdx, [rel k_First]
    call _pv_dict_find
    test rax, rax
    jz .fail
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    test ecx, ecx
    jz .fail
    mov [rsp + 8], eax          ; first

    mov rdi, r13
    mov rsi, r15
    lea rdx, [rel k_N]
    call _pv_dict_find
    test rax, rax
    jz .fail
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    test ecx, ecx
    jz .fail
    mov [rsp + 12], eax         ; N

    ; Decode stream
    mov rdi, r13
    mov rsi, r15
    mov rdx, r14
    lea rcx, [rsp + 16]         ; out_len
    lea r8, [rsp + 24]          ; out_cap (0 if borrowed)
    call _pv_decode_stream
    test rax, rax
    jz .fail

    ; If borrowed (cap == 0), copy into owned buffer
    mov rcx, [rsp + 24]
    test rcx, rcx
    jnz .store_cache
    mov rbx, rax                ; src
    mov r15, [rsp + 16]         ; len
    lea rdi, [r15 + 4096]
    and rdi, ~4095
    mov [rsp + 24], rdi
    call mem_alloc_pages
    test rax, rax
    jz .fail
    push rax
    mov rdi, rax
    mov rsi, rbx
    mov rdx, r15
    call mem_copy
    pop rax

.store_cache:
    mov [rel g_pv_ostm_ptr], rax
    mov rcx, [rsp + 16]
    mov [rel g_pv_ostm_len], rcx
    mov rcx, [rsp + 24]
    mov [rel g_pv_ostm_cap], rcx
    mov [rel g_pv_ostm_num], r12d
    mov eax, [rsp + 8]
    mov [rel g_pv_ostm_first], eax
    mov eax, [rsp + 12]
    mov [rel g_pv_ostm_n], eax

.ok_ret:
    xor eax, eax
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.fail:
    mov eax, -1
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; _pv_resolve_obj(edi=obj_num, rsi=out_end_ptr) -> rax=body_ptr (or 0)
_pv_resolve_obj:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24

    mov r12d, edi               ; obj_num
    mov r13, rsi                ; out_end_ptr
    cmp r12d, 1
    jl .fail
    cmp r12d, PDFV_MAX_OBJS
    jge .fail

    mov rbx, [rel g_pv_xref_ptr]
    test rbx, rbx
    jz .fail
    mov eax, r12d
    shl rax, 4
    movzx ecx, byte [rbx + rax + XE_TYPE]
    cmp ecx, 1
    je .type1
    cmp ecx, 2
    je .type2
    jmp .fail

.type1:
    mov r14, [rbx + rax + XE_OFFSET]
    mov r15, [rel g_pv_pdf_ptr]
    mov rdx, r15
    add rdx, [rel g_pv_pdf_len] ; pdf_end
    add r14, r15                ; obj_ptr
    cmp r14, rdx
    jae .fail

    ; Parse "N G obj"
    mov rdi, r14
    mov rsi, rdx
    lea rdx, [rsp]
    push rsi
    call _pv_parse_int
    pop rsi
    test ecx, ecx
    jz .fail
    mov rdi, [rsp]
    lea rdx, [rsp]
    push rsi
    call _pv_parse_int
    pop rsi
    test ecx, ecx
    jz .fail
    mov rdi, [rsp]
    push rsi
    call _pv_skip_ws
    pop rsi
    lea rcx, [rax + 3]
    cmp rcx, rsi
    ja .fail
    cmp byte [rax], 'o'
    jne .fail
    cmp byte [rax + 1], 'b'
    jne .fail
    cmp byte [rax + 2], 'j'
    jne .fail
    add rax, 3
    mov rdi, rax
    push rsi
    call _pv_skip_ws
    pop rsi
    mov r14, rax                ; body_start

    ; Compute end of object (endobj or pdf_end)
    test r13, r13
    jz .ret_t1
    mov rdi, r14
    ; limit scan to 256 KB or pdf_end if stream isn't huge, actually use pdf_end
    call _pv_find_endobj
    mov [r13], rax
.ret_t1:
    mov rax, r14
    jmp .done

.type2:
    mov edi, [rbx + rax + XE_OFFSET]    ; objstm_num
    mov r15d, [rbx + rax + XE_GEN]      ; idx_in_objstm
    call _pv_load_objstm_real
    test eax, eax
    jnz .fail

    mov r14, [rel g_pv_ostm_ptr]
    mov eax, [rel g_pv_ostm_first]
    lea rbx, [r14 + rax]        ; header_end = data_start
    mov rcx, [rel g_pv_ostm_len]
    lea rdx, [r14 + rcx]        ; ostm_end
    cmp rbx, rdx
    ja .fail

    ; Walk pairs (obj_num, rel_off) until index == r15d
    sub rsp, 32
    mov [rsp + 0], rbx          ; data_start
    mov [rsp + 8], rdx          ; ostm_end
    mov dword [rsp + 16], 0     ; cur_idx
    mov [rsp + 24], r14         ; cur_ptr
.ostm_lp:
    mov ecx, [rsp + 16]
    cmp ecx, [rel g_pv_ostm_n]
    jge .ostm_fail
    mov rdi, [rsp + 24]
    mov rsi, [rsp + 0]
    lea rdx, [rsp + 24]
    call _pv_parse_int          ; obj_num
    mov rdi, [rsp + 24]
    mov rsi, [rsp + 0]
    lea rdx, [rsp + 24]
    call _pv_parse_int          ; rel_off
    mov ecx, [rsp + 16]
    cmp ecx, r15d
    je .ostm_found
    inc dword [rsp + 16]
    jmp .ostm_lp

.ostm_found:
    mov rbx, [rsp + 0]
    mov rdx, [rsp + 8]
    add rsp, 32
    add rax, rbx                ; obj_ptr = data_start + rel_off
    cmp rax, rdx
    jae .fail
    test r13, r13
    jz .done
    mov [r13], rdx
    jmp .done
.ostm_fail:
    add rsp, 32
    jmp .fail

.fail:
    xor eax, eax
.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; _pv_resolve_val(rdi=val_ptr, rsi=val_end, rdx=out_end_ptr) -> rax=resolved_ptr
_pv_resolve_val:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov ecx, 4                  ; max ref hops
.lp:
    push rcx
    mov rdi, rbx
    mov rsi, r12
    call _pv_check_ref
    pop rcx
    test eax, eax
    jz .done
    push rcx
    mov edi, eax
    lea rsi, [rsp + 0]          ; temp slot
    sub rsp, 8
    mov rsi, rsp
    call _pv_resolve_obj
    mov rdx, [rsp]
    add rsp, 8
    pop rcx
    test rax, rax
    jz .fail
    mov rbx, rax
    mov r12, rdx
    dec ecx
    jnz .lp
.done:
    test r13, r13
    jz .ret
    mov [r13], r12
.ret:
    mov rax, rbx
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Section 3: Stream Extraction, FlateDecode & PNG Predictor Unfiltering
; ============================================================================

; _pv_paeth(edi=a, esi=b, edx=c) -> eax
_pv_paeth:
    mov eax, edi
    add eax, esi
    sub eax, edx                ; p = a + b - c
    mov ecx, eax
    sub ecx, edi
    jns .pa
    neg ecx
.pa:
    mov r8d, eax
    sub r8d, esi
    jns .pb
    neg r8d
.pb:
    mov r9d, eax
    sub r9d, edx
    jns .pc
    neg r9d
.pc:
    cmp ecx, r8d
    jg .chk_bc
    cmp ecx, r9d
    jg .ret_c
    mov eax, edi
    ret
.chk_bc:
    cmp r8d, r9d
    jg .ret_c
    mov eax, esi
    ret
.ret_c:
    mov eax, edx
    ret

; _pv_unfilter_png(rdi=buf, rsi=in_len, edx=row_bytes, ecx=bpp) -> rax=out_len
; In-place PNG predictor unfilter (filters 0..4) for FlateDecode /DecodeParms.
_pv_unfilter_png:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi                ; buf
    mov r13, rsi                ; in_len
    mov r14d, edx               ; row_bytes
    mov r15d, ecx               ; bpp
    test r14d, r14d
    jle .ret_same
    test r15d, r15d
    jg .bpp_ok
    mov r15d, 1
.bpp_ok:
    lea ebx, [r14d + 1]         ; in_stride = row_bytes + 1
    xor r8, r8                  ; in_pos = 0
    xor r9, r9                  ; out_pos = 0

.row_lp:
    lea rax, [r8 + rbx]
    cmp rax, r13
    ja .done

    movzx ebp, byte [r12 + r8]  ; filter_type (0..4)
    inc r8                      ; skip filter byte
    lea rbx, [r12 + r8]         ; in_row_ptr
    lea r11, [r12 + r9]         ; out_row_ptr
    xor r10d, r10d              ; col = 0
.col_lp:
    cmp r10d, r14d
    jge .next_row
    movzx eax, byte [rbx + r10]

    cmp ebp, 0
    je .store
    cmp ebp, 1
    je .f_sub
    cmp ebp, 2
    je .f_up
    cmp ebp, 3
    je .f_avg
    cmp ebp, 4
    je .f_paeth
    jmp .store

.f_sub:
    cmp r10d, r15d
    jl .store
    mov ecx, r10d
    sub ecx, r15d
    add al, [r11 + rcx]
    jmp .store

.f_up:
    test r9, r9
    jz .store
    mov rdx, r11
    sub rdx, r14
    add al, [rdx + r10]
    jmp .store

.f_avg:
    xor edx, edx                ; left
    cmp r10d, r15d
    jl .avg_up
    mov ecx, r10d
    sub ecx, r15d
    movzx edx, byte [r11 + rcx]
.avg_up:
    xor ecx, ecx                ; up
    test r9, r9
    jz .avg_do
    mov rdi, r11
    sub rdi, r14
    movzx ecx, byte [rdi + r10]
.avg_do:
    add edx, ecx
    shr edx, 1
    add al, dl
    jmp .store

.f_paeth:
    push rax
    xor edi, edi                ; a (left)
    xor esi, esi                ; b (up)
    xor edx, edx                ; c (up-left)
    cmp r10d, r15d
    jl .p_b
    mov ecx, r10d
    sub ecx, r15d
    movzx edi, byte [r11 + rcx]
.p_b:
    test r9, r9
    jz .p_do
    mov rax, r11
    sub rax, r14
    movzx esi, byte [rax + r10]
    cmp r10d, r15d
    jl .p_do
    mov ecx, r10d
    sub ecx, r15d
    movzx edx, byte [rax + rcx]
.p_do:
    push r8
    push r9
    push r10
    push r11
    call _pv_paeth
    pop r11
    pop r10
    pop r9
    pop r8
    mov edx, eax
    pop rax
    add al, dl

.store:
    mov [r11 + r10], al
    inc r10d
    jmp .col_lp

.next_row:
    add r8, r14
    add r9, r14
    lea rbx, [r14 + 1]          ; restore in_stride = row_bytes + 1
    jmp .row_lp

.done:
    mov rax, r9
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.ret_same:
    mov rax, r13
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; _pv_dict_has_filter(rdi=dict_start, rsi=dict_end, rdx=name1_cstr, rcx=name2_cstr) -> eax (1/0)
_pv_dict_has_filter:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdx                ; name1
    mov r13, rcx                ; name2
    lea rdx, [rel k_Filter]
    call _pv_dict_find
    test rax, rax
    jz .no
    sub rsp, 16
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp]
    call _pv_resolve_val
    mov rbx, rax
    mov r14, [rsp]
    add rsp, 16
    test rbx, rbx
    jz .no
    mov rdi, rbx
    mov rsi, r14
    call _pv_skip_ws
    mov rbx, rax
    cmp rbx, r14
    jae .no
    cmp byte [rbx], '['
    jne .chk_name
    inc rbx
    mov rdi, rbx
    mov rsi, r14
    call _pv_skip_ws
    mov rbx, rax
.chk_name:
    cmp rbx, r14
    jae .no
    cmp byte [rbx], '/'
    jne .no
    inc rbx
    mov rdi, rbx
.scan:
    cmp rbx, r14
    jae .done_s
    push rdi
    movzx edi, byte [rbx]
    call _pv_is_delim
    pop rdi
    test eax, eax
    jnz .done_s
    inc rbx
    jmp .scan
.done_s:
    mov rsi, rbx
    sub rsi, rdi
    push rdi
    push rsi
    mov rdx, r12
    call _pv_name_eq
    pop rsi
    pop rdi
    test eax, eax
    jnz .yes
    test r13, r13
    jz .no
    mov rdx, r13
    call _pv_name_eq
    test eax, eax
    jnz .yes
.no:
    xor eax, eax
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.yes:
    mov eax, 1
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; _pv_get_raw_stream(rdi=dict_start, rsi=dict_end, rdx=limit_end, rcx=out_len_ptr) -> rax=raw_ptr or 0
_pv_get_raw_stream:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24

    mov r12, rdi                ; dict_start
    mov r13, rsi                ; dict_end
    mov r14, rdx                ; limit_end
    mov r15, rcx                ; out_len_ptr

    ; Find "stream" right after dict_end
    mov rdi, r13
    mov rsi, r14
    call _pv_skip_ws
    lea rcx, [rax + 6]
    cmp rcx, r14
    ja .fail
    cmp dword [rax], 'stre'
    jne .fail
    cmp word [rax + 4], 'am'
    jne .fail
    add rax, 6
    ; Skip CR+LF or LF
    cmp rax, r14
    jae .fail
    cmp byte [rax], 13
    jne .chk_lf
    inc rax
    cmp rax, r14
    jae .fail
.chk_lf:
    cmp byte [rax], 10
    jne .got_start
    inc rax
.got_start:
    mov rbx, rax                ; raw_start

    ; Try /Length from dict
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Length]
    call _pv_dict_find
    test rax, rax
    jz .scan_end
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp]
    call _pv_resolve_val
    test rax, rax
    jz .scan_end
    mov rdi, rax
    mov rsi, [rsp]
    xor edx, edx
    call _pv_parse_int
    test ecx, ecx
    jz .scan_end
    test rax, rax
    js .scan_end
    lea rcx, [rbx + rax]
    cmp rcx, r14
    ja .scan_end
    mov [r15], rax
    mov rax, rbx
    jmp .ret

.scan_end:
    mov rdi, rbx
    mov rsi, r14
    lea rdx, [rel s_endstream]
    mov ecx, 9
    call _pv_find_substr
    test rax, rax
    jz .fail
    ; Trim trailing LF/CR before endstream
    cmp rax, rbx
    jbe .len_z
    cmp byte [rax - 1], 10
    jne .no_lf
    dec rax
.no_lf:
    cmp rax, rbx
    jbe .len_z
    cmp byte [rax - 1], 13
    jne .len_z
    dec rax
.len_z:
    sub rax, rbx
    mov [r15], rax
    mov rax, rbx
    jmp .ret

.fail:
    xor eax, eax
.ret:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; _pv_decode_stream(rdi=dict_start, rsi=dict_end, rdx=limit_end,
;                   rcx=out_len_ptr, r8=out_cap_ptr) -> rax=data_ptr or 0
; If *out_cap_ptr > 0, caller must call mem_free_pages(rax, *out_cap_ptr).
_pv_decode_stream:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56

    mov r12, rdi                ; dict_start
    mov r13, rsi                ; dict_end
    mov r14, rcx                ; out_len_ptr
    mov r15, r8                 ; out_cap_ptr
    mov qword [r15], 0

    lea rcx, [rsp]              ; raw_len
    call _pv_get_raw_stream
    test rax, rax
    jz .fail
    mov rbx, rax                ; raw_ptr
    mov [rsp + 8], rax

    ; Check if /Filter is FlateDecode
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_FlateDecode]
    lea rcx, [rel k_Fl]
    call _pv_dict_has_filter
    test eax, eax
    jnz .do_flate

    ; Uncompressed stream: zero-copy return!
    mov rax, [rsp]
    mov [r14], rax
    mov rax, rbx
    jmp .done

.do_flate:
    ; Start output cap = max(raw_len * 8, 256 KB)
    mov rax, [rsp]
    shl rax, 3
    cmp rax, 262144
    jae .cap_ok
    mov rax, 262144
.cap_ok:
    add rax, 4095
    and rax, ~4095
    mov [rsp + 16], rax         ; dst_cap

.retry_flate:
    mov rdi, [rsp + 16]
    cmp rdi, (32 * 1024 * 1024)
    ja .fail
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rsp + 24], rax         ; dst_ptr

    mov rdi, [rsp + 8]          ; raw_ptr
    mov rsi, [rsp]              ; raw_len
    mov rdx, rax                ; dst_ptr
    mov rcx, [rsp + 16]         ; dst_cap
    lea r8, [rsp + 32]          ; out_len
    call inflate_zlib
    test rax, rax
    jz .flate_ok

    ; Fallback: try inflate_raw if zlib header absent
    mov rdi, [rsp + 8]
    mov rsi, [rsp]
    mov rdx, [rsp + 24]
    mov rcx, [rsp + 16]
    lea r8, [rsp + 32]
    call inflate_raw
    test rax, rax
    jz .flate_ok

    ; Failed: free & grow buffer 4x and retry
    mov rdi, [rsp + 24]
    mov rsi, [rsp + 16]
    call mem_free_pages
    shl qword [rsp + 16], 2
    jmp .retry_flate

.flate_ok:
    ; Check /DecodeParms for PNG predictor (10..15)
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_DecodeParms]
    call _pv_dict_find
    test rax, rax
    jz .flate_ret
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 40]
    call _pv_resolve_val
    test rax, rax
    jz .flate_ret
    mov r12, rax                ; dp_start
    mov r13, [rsp + 40]         ; dp_end

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Predictor]
    call _pv_dict_find
    test rax, rax
    jz .flate_ret
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    test ecx, ecx
    jz .flate_ret
    cmp rax, 10
    jl .flate_ret
    cmp rax, 15
    jg .flate_ret

    ; Read /Columns (default 1), /Colors (default 1), /BitsPerComponent (default 8)
    mov dword [rsp + 40], 1     ; columns
    mov dword [rsp + 44], 1     ; colors
    mov dword [rsp + 48], 8     ; bpc

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Columns]
    call _pv_dict_find
    test rax, rax
    jz .dp_cols_ok
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    test ecx, ecx
    jz .dp_cols_ok
    mov [rsp + 40], eax
.dp_cols_ok:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Colors]
    call _pv_dict_find
    test rax, rax
    jz .dp_col_ok
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    test ecx, ecx
    jz .dp_col_ok
    mov [rsp + 44], eax
.dp_col_ok:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_BPC]
    call _pv_dict_find
    test rax, rax
    jz .dp_bpc_ok
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    test ecx, ecx
    jz .dp_bpc_ok
    mov [rsp + 48], eax
.dp_bpc_ok:
    ; bpp = (colors * bpc + 7) >> 3
    mov ecx, [rsp + 44]
    imul ecx, [rsp + 48]
    add ecx, 7
    shr ecx, 3
    ; row_bytes = (columns * colors * bpc + 7) >> 3
    mov edx, [rsp + 40]
    imul edx, [rsp + 44]
    imul edx, [rsp + 48]
    add edx, 7
    shr edx, 3

    mov rdi, [rsp + 24]
    mov rsi, [rsp + 32]
    call _pv_unfilter_png
    mov [rsp + 32], rax

.flate_ret:
    mov rax, [rsp + 32]
    mov [r14], rax
    mov rax, [rsp + 16]
    mov [r15], rax
    mov rax, [rsp + 24]
    jmp .done

.fail:
    xor eax, eax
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
; Section 4: XRef Parser (Classic, PDF 1.5+ /XRef Stream, Linear Fallback)
; ============================================================================

; _pv_read_be(rdi=ptr, esi=nbytes) -> rax=u64
_pv_read_be:
    xor eax, eax
    test esi, esi
    jle .done
.lp:
    shl rax, 8
    movzx edx, byte [rdi]
    or rax, rdx
    inc rdi
    dec esi
    jnz .lp
.done:
    ret

; _pv_parse_xref_at(rdi=xref_off, rsi=root_obj_out_ptr, rdx=prev_off_out_ptr) -> eax (0 ok, -1 err)
_pv_parse_xref_at:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104

    mov [rsp + 0], rsi          ; root_obj_out_ptr
    mov [rsp + 8], rdx          ; prev_off_out_ptr
    mov qword [rdx], -1         ; *prev_off = -1

    mov r12, [rel g_pv_pdf_ptr]
    mov r13, r12
    add r13, [rel g_pv_pdf_len] ; pdf_end
    lea rbx, [r12 + rdi]
    cmp rbx, r13
    jae .fail

    mov rdi, rbx
    mov rsi, r13
    call _pv_skip_ws
    mov rbx, rax
    lea rcx, [rbx + 4]
    cmp rcx, r13
    ja .fail

    ; Check if classic "xref"
    cmp dword [rbx], 'xref'
    jne .try_xref_stream

    ; --- Classic xref table ---
    add rbx, 4
.subsec_lp:
    mov rdi, rbx
    mov rsi, r13
    call _pv_skip_ws
    mov rbx, rax
    lea rcx, [rbx + 7]
    cmp rcx, r13
    ja .fail
    cmp dword [rbx], 'trai'
    je .classic_trailer

    ; Parse first_obj and count
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 16]
    call _pv_parse_int
    test ecx, ecx
    jz .classic_trailer
    mov r14, rax                ; first_obj
    mov rdi, [rsp + 16]
    mov rsi, r13
    lea rdx, [rsp + 16]
    call _pv_parse_int
    test ecx, ecx
    jz .fail
    mov r15, rax                ; count
    mov rbx, [rsp + 16]

.entry_lp:
    test r15, r15
    jle .subsec_lp
    ; Parse offset, gen, flag ('n' or 'f')
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 16]
    call _pv_parse_int
    test ecx, ecx
    jz .subsec_lp
    mov [rsp + 24], rax         ; off
    mov rdi, [rsp + 16]
    mov rsi, r13
    lea rdx, [rsp + 16]
    call _pv_parse_int
    test ecx, ecx
    jz .subsec_lp
    mov [rsp + 32], eax         ; gen
    mov rdi, [rsp + 16]
    mov rsi, r13
    call _pv_skip_ws
    cmp rax, r13
    jae .fail
    movzx edx, byte [rax]
    lea rbx, [rax + 1]
    cmp dl, 'n'
    jne .next_entry
    cmp r14, 1
    jl .next_entry
    cmp r14, PDFV_MAX_OBJS
    jge .next_entry
    mov rcx, [rel g_pv_xref_ptr]
    mov rax, r14
    shl rax, 4
    cmp byte [rcx + rax + XE_TYPE], 0
    jne .next_entry             ; newer incremental update already stored
    mov rdx, [rsp + 24]
    mov [rcx + rax + XE_OFFSET], rdx
    mov edx, [rsp + 32]
    mov [rcx + rax + XE_GEN], edx
    mov byte [rcx + rax + XE_TYPE], 1
.next_entry:
    inc r14
    dec r15
    jmp .entry_lp

.classic_trailer:
    ; Find "<<" after "trailer"
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rel s_trailer]
    mov ecx, 7
    call _pv_find_substr
    test rax, rax
    jz .ok_ret
    add rax, 7
    mov rdi, rax
    mov rsi, r13
    call _pv_skip_ws
    mov r14, rax                ; dict_start
    mov rdi, r14
    mov rsi, r13
    call _pv_skip_value
    mov r15, rax                ; dict_end
    jmp .read_trailer_keys

    ; --- PDF 1.5+ Cross-Reference Stream ---
.try_xref_stream:
    ; Parse "N G obj"
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 16]
    call _pv_parse_int
    test ecx, ecx
    jz .fail
    mov rdi, [rsp + 16]
    mov rsi, r13
    lea rdx, [rsp + 16]
    call _pv_parse_int
    test ecx, ecx
    jz .fail
    mov rdi, [rsp + 16]
    mov rsi, r13
    call _pv_skip_ws
    lea rcx, [rax + 3]
    cmp rcx, r13
    ja .fail
    cmp byte [rax], 'o'
    jne .fail
    add rax, 3
    mov rdi, rax
    mov rsi, r13
    call _pv_skip_ws
    mov r14, rax                ; dict_start
    mov rdi, r14
    mov rsi, r13
    call _pv_skip_value
    mov r15, rax                ; dict_end

    ; Parse /W [w1 w2 w3]
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel k_W]
    call _pv_dict_find
    test rax, rax
    jz .fail
    mov rdi, rax
    mov rsi, rdx
    call _pv_skip_ws
    cmp byte [rax], '['
    jne .fail
    inc rax
    mov rdi, rax
    ; rsi still holds val_end (preserved by _pv_skip_ws)
    lea rdx, [rsp + 16]
    push rsi
    call _pv_parse_int
    pop rsi
    mov [rsp + 40], eax         ; w1
    mov rdi, [rsp + 16]
    lea rdx, [rsp + 16]
    push rsi
    call _pv_parse_int
    pop rsi
    mov [rsp + 44], eax         ; w2
    mov rdi, [rsp + 16]
    lea rdx, [rsp + 16]
    push rsi
    call _pv_parse_int
    pop rsi
    mov [rsp + 48], eax         ; w3

    ; row_w = w1 + w2 + w3
    mov eax, [rsp + 40]
    add eax, [rsp + 44]
    add eax, [rsp + 48]
    test eax, eax
    jle .fail
    cmp eax, 24
    jg .fail
    mov [rsp + 52], eax         ; row_w

    ; Decode stream
    mov rdi, r14
    mov rsi, r15
    mov rdx, r13
    lea rcx, [rsp + 56]         ; data_len
    lea r8, [rsp + 64]          ; data_cap
    call _pv_decode_stream
    test rax, rax
    jz .fail
    mov [rsp + 72], rax         ; data_ptr

    ; Parse /Index [first count ...] or default [0 /Size]
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel k_Index]
    call _pv_dict_find
    test rax, rax
    jnz .have_index

    ; Default: first=0, count=/Size
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel k_Size]
    call _pv_dict_find
    test rax, rax
    jz .xstm_free
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    mov qword [rsp + 80], 0     ; cur_data_off
    mov rbx, 0                  ; first = 0
    mov rcx, rax                ; count = Size
    call .process_xstm_range
    jmp .xstm_free

.have_index:
    mov qword [rsp + 80], 0     ; cur_data_off
    mov [rsp + 88], rdx         ; idx_end
    mov rdi, rax
    mov rsi, rdx
    call _pv_skip_ws
    cmp byte [rax], '['
    jne .xstm_free
    inc rax
    mov [rsp + 96], rax         ; idx_cur
.idx_lp:
    mov rdi, [rsp + 96]
    mov rsi, [rsp + 88]
    lea rdx, [rsp + 96]
    call _pv_parse_int
    test ecx, ecx
    jz .xstm_free
    mov rbx, rax                ; first
    mov rdi, [rsp + 96]
    mov rsi, [rsp + 88]
    lea rdx, [rsp + 96]
    call _pv_parse_int
    test ecx, ecx
    jz .xstm_free
    mov rcx, rax                ; count
    call .process_xstm_range
    jmp .idx_lp

.xstm_free:
    mov rdi, [rsp + 72]
    mov rsi, [rsp + 64]
    test rsi, rsi
    jz .read_trailer_keys
    call mem_free_pages

.read_trailer_keys:
    ; Extract /Root if not yet found
    mov rax, [rsp + 0]
    cmp dword [rax], 0
    jne .chk_prev
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel k_Root]
    call _pv_dict_find
    test rax, rax
    jz .chk_prev
    mov rdi, rax
    mov rsi, rdx
    call _pv_check_ref
    test eax, eax
    jz .chk_prev
    mov rcx, [rsp + 0]
    mov [rcx], eax

.chk_prev:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel k_Prev]
    call _pv_dict_find
    test rax, rax
    jz .ok_ret
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    test ecx, ecx
    jz .ok_ret
    mov rcx, [rsp + 8]
    mov [rcx], rax

.ok_ret:
    xor eax, eax
    jmp .ret
.fail:
    mov eax, -1
.ret:
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Local helper (shares _pv_parse_xref_at stack frame, rsp+8 adjusted by call):
; rbx = first_obj, rcx = count
.process_xstm_range:
    push r12
    push r13
    mov r12, rbx                ; obj_num
    mov r13, rcx                ; rem
.xr_lp:
    test r13, r13
    jle .xr_done
    mov rax, [rsp + 24 + 80]    ; cur_data_off
    movsxd rdx, dword [rsp + 24 + 52] ; row_w
    lea r8, [rax + rdx]
    cmp r8, [rsp + 24 + 56]     ; data_len
    ja .xr_done
    mov [rsp + 24 + 80], r8

    mov r9, [rsp + 24 + 72]
    add r9, rax                 ; row_ptr
    ; field 1 (type, defaults to 1 if w1==0)
    mov esi, [rsp + 24 + 40]    ; w1
    test esi, esi
    jnz .rd_f1
    mov r10d, 1
    jmp .rd_f2
.rd_f1:
    mov rdi, r9
    call _pv_read_be
    mov r10d, eax               ; type
    mov eax, [rsp + 24 + 40]
    add r9, rax
.rd_f2:
    mov rdi, r9
    mov esi, [rsp + 24 + 44]    ; w2
    call _pv_read_be
    mov r11, rax                ; f2
    mov eax, [rsp + 24 + 44]
    add r9, rax
    mov rdi, r9
    mov esi, [rsp + 24 + 48]    ; w3
    call _pv_read_be            ; f3 in rax

    cmp r12, 1
    jl .xr_next
    cmp r12, PDFV_MAX_OBJS
    jge .xr_next
    cmp r10d, 1
    je .xr_store
    cmp r10d, 2
    jne .xr_next
.xr_store:
    mov rdx, [rel g_pv_xref_ptr]
    mov r8, r12
    shl r8, 4
    cmp byte [rdx + r8 + XE_TYPE], 0
    jne .xr_next
    mov [rdx + r8 + XE_OFFSET], r11
    mov [rdx + r8 + XE_GEN], eax
    mov [rdx + r8 + XE_TYPE], r10b
.xr_next:
    inc r12
    dec r13
    jmp .xr_lp
.xr_done:
    pop r13
    pop r12
    ret

; _pv_linear_scan(rdi=root_obj_out_ptr)
; Graceful fallback: scans whole PDF for "N G obj" and finds /Type /Catalog if root==0.
_pv_linear_scan:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24

    mov [rsp + 16], rdi         ; root_obj_out_ptr
    mov r12, [rel g_pv_pdf_ptr]
    mov r13, r12
    add r13, [rel g_pv_pdf_len] ; pdf_end
    mov rbx, r12                ; cur

.scan_lp:
    cmp rbx, r13
    jae .done
    ; Must be at start of file or right after CR/LF
    cmp rbx, r12
    je .try_obj
    mov al, [rbx - 1]
    cmp al, 10
    je .try_obj
    cmp al, 13
    jne .adv

.try_obj:
    movzx eax, byte [rbx]
    sub eax, '0'
    cmp eax, 9
    ja .adv

    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp]
    call _pv_parse_int
    test ecx, ecx
    jz .adv
    cmp rax, 1
    jl .adv
    cmp rax, PDFV_MAX_OBJS
    jge .adv
    mov r14, rax                ; obj_num

    mov rdi, [rsp]
    mov rsi, r13
    lea rdx, [rsp + 8]
    call _pv_parse_int
    test ecx, ecx
    jz .adv
    mov r15, rax                ; gen

    mov rdi, [rsp + 8]
    mov rsi, r13
    call _pv_skip_ws
    lea rcx, [rax + 3]
    cmp rcx, r13
    ja .adv
    cmp byte [rax], 'o'
    jne .adv
    cmp byte [rax + 1], 'b'
    jne .adv
    cmp byte [rax + 2], 'j'
    jne .adv
    add rax, 3
    cmp rax, r13
    jae .record
    movzx edi, byte [rax]
    push rax
    call _pv_is_delim
    mov ecx, eax
    pop rax
    test ecx, ecx
    jz .adv

.record:
    mov rdx, [rel g_pv_xref_ptr]
    mov rcx, r14
    shl rcx, 4
    cmp byte [rdx + rcx + XE_TYPE], 0
    jne .chk_cat
    mov r8, rbx
    sub r8, r12
    mov [rdx + rcx + XE_OFFSET], r8
    mov [rdx + rcx + XE_GEN], r15d
    mov byte [rdx + rcx + XE_TYPE], 1

.chk_cat:
    mov rdx, [rsp + 16]
    cmp dword [rdx], 0
    jne .skip_body
    ; Check if this object's dict has /Type /Catalog
    mov rdi, rax
    mov rsi, r13
    call _pv_skip_ws
    lea rcx, [rax + 2]
    cmp rcx, r13
    ja .skip_body
    cmp word [rax], '<<'
    jne .skip_body
    push rax
    mov rdi, rax
    mov rsi, r13
    call _pv_skip_value
    mov rsi, rax
    pop rdi
    lea rdx, [rel k_Type]
    call _pv_dict_find
    test rax, rax
    jz .skip_body
    cmp byte [rax], '/'
    jne .skip_body
    inc rax
    sub rdx, rax
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rel k_Catalog]
    call _pv_name_eq
    test eax, eax
    jz .skip_body
    mov rdx, [rsp + 16]
    mov [rdx], r14d

.skip_body:
    add rbx, 4
    jmp .scan_lp
.adv:
    inc rbx
    jmp .scan_lp
.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Section 5: Page Tree Traversal
; ============================================================================

; _pv_parse_rect4(rdi=arr_ptr, rsi=arr_end, rdx=out_4_f64_ptr) -> eax (1 ok, 0 fail)
_pv_parse_rect4:
    push rbx
    push r12
    push r13
    sub rsp, 16
    mov r12, rsi
    mov r13, rdx
    call _pv_skip_ws
    cmp rax, r12
    jae .fail
    cmp byte [rax], '['
    jne .fail
    inc rax
    mov rbx, rax
    xor ecx, ecx
.lp:
    cmp ecx, 4
    jge .ok
    push rcx
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rsp + 8]
    call _pv_parse_num
    pop rcx
    test eax, eax
    jz .fail
    movsd [r13 + rcx * 8], xmm0
    mov rbx, [rsp]
    inc ecx
    jmp .lp
.ok:
    mov eax, 1
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    xor eax, eax
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; _pv_collect_pages(edi=obj_num, rsi=inh_mb_ptr, rdx=inh_res_ptr, rcx=inh_res_len,
;                   r8d=inh_res_obj, r9d=depth)
_pv_collect_pages:
    cmp r9d, 16
    jge .ret_early
    cmp dword [rel g_pv_page_count], PDFV_MAX_PAGES
    jge .ret_early

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104

    ; Locals:
    ; [rsp+0..31]  = cur_mb[4] (f64)
    ; [rsp+32]     = cur_res_ptr
    ; [rsp+40]     = cur_res_len
    ; [rsp+48]     = cur_res_obj (u32)
    ; [rsp+52]     = depth (u32)
    ; [rsp+56]     = obj_num (u32)
    ; [rsp+64]     = dict_end
    ; [rsp+72]     = kids_cur
    ; [rsp+80]     = kids_end
    mov [rsp + 56], edi
    mov [rsp + 32], rdx
    mov [rsp + 40], rcx
    mov [rsp + 48], r8d
    mov [rsp + 52], r9d

    ; Copy inherited MediaBox
    movsd xmm0, [rsi + 0]
    movsd [rsp + 0], xmm0
    movsd xmm0, [rsi + 8]
    movsd [rsp + 8], xmm0
    movsd xmm0, [rsi + 16]
    movsd [rsp + 16], xmm0
    movsd xmm0, [rsi + 24]
    movsd [rsp + 24], xmm0

    ; Resolve object
    lea rsi, [rsp + 64]
    call _pv_resolve_obj
    test rax, rax
    jz .done
    mov r12, rax                ; dict_start
    mov r13, [rsp + 64]         ; obj_end
    mov rdi, r12
    mov rsi, r13
    call _pv_skip_value
    mov r13, rax                ; dict_end

    ; Override MediaBox if present
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_MediaBox]
    call _pv_dict_find
    test rax, rax
    jz .chk_crop
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 88]
    call _pv_resolve_val
    test rax, rax
    jz .chk_crop
    mov rdi, rax
    mov rsi, [rsp + 88]
    lea rdx, [rsp + 0]
    call _pv_parse_rect4

.chk_crop:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_CropBox]
    call _pv_dict_find
    test rax, rax
    jz .chk_res
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 88]
    call _pv_resolve_val
    test rax, rax
    jz .chk_res
    mov rdi, rax
    mov rsi, [rsp + 88]
    lea rdx, [rsp + 0]
    call _pv_parse_rect4

.chk_res:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Resources]
    call _pv_dict_find
    test rax, rax
    jz .chk_kids
    mov r14, rax
    mov r15, rdx
    mov rdi, r14
    mov rsi, r15
    call _pv_check_ref
    test eax, eax
    jz .res_inline
    mov [rsp + 48], eax
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], 0
    jmp .chk_kids
.res_inline:
    mov dword [rsp + 48], 0
    mov [rsp + 32], r14
    sub r15, r14
    mov [rsp + 40], r15

.chk_kids:
    ; Check if /Kids present (intermediate /Pages node)
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Kids]
    call _pv_dict_find
    test rax, rax
    jz .leaf_page

    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 80]
    call _pv_resolve_val
    test rax, rax
    jz .done
    mov rdi, rax
    mov rsi, [rsp + 80]
    call _pv_skip_ws
    cmp rax, [rsp + 80]
    jae .done
    cmp byte [rax], '['
    jne .done
    inc rax
    mov [rsp + 72], rax

.kids_lp:
    cmp dword [rel g_pv_page_count], PDFV_MAX_PAGES
    jge .done
    mov rdi, [rsp + 72]
    mov rsi, [rsp + 80]
    call _pv_skip_ws
    mov [rsp + 72], rax
    cmp rax, [rsp + 80]
    jae .done
    cmp byte [rax], ']'
    je .done

    ; Parse child ref N G R
    mov rdi, rax
    mov rsi, [rsp + 80]
    call _pv_skip_value
    mov r14, rax                ; after_val
    mov rdi, [rsp + 72]
    mov rsi, r14
    call _pv_check_ref
    mov [rsp + 72], r14
    test eax, eax
    jz .kids_lp

    mov edi, eax
    lea rsi, [rsp + 0]
    mov rdx, [rsp + 32]
    mov rcx, [rsp + 40]
    mov r8d, [rsp + 48]
    mov r9d, [rsp + 52]
    inc r9d
    call _pv_collect_pages
    jmp .kids_lp

.leaf_page:
    mov eax, [rel g_pv_page_count]
    cmp eax, PDFV_MAX_PAGES
    jge .done
    mov ecx, eax
    inc eax
    mov [rel g_pv_page_count], eax
    shl rcx, 6                  ; * PG_SIZE (64)
    lea rbx, [rel g_pv_pages]
    add rbx, rcx

    mov eax, [rsp + 56]
    mov [rbx + PG_OBJ_NUM], eax
    mov eax, [rsp + 48]
    mov [rbx + PG_RES_OBJ], eax
    mov rax, [rsp + 32]
    mov [rbx + PG_RES_PTR], rax
    mov rax, [rsp + 40]
    mov [rbx + PG_RES_LEN], rax
    movsd xmm0, [rsp + 0]
    movsd [rbx + PG_MB_X0], xmm0
    movsd xmm0, [rsp + 8]
    movsd [rbx + PG_MB_Y0], xmm0
    movsd xmm0, [rsp + 16]
    movsd [rbx + PG_MB_X1], xmm0
    movsd xmm0, [rsp + 24]
    movsd [rbx + PG_MB_Y1], xmm0

.done:
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_early:
    ret

; ============================================================================
; Section 6: Matrix Math, Path Builder & Software Rasterizer
; ============================================================================

; _pv_cur_gs() -> rax = GState* (clobbers ONLY rax!)
_pv_cur_gs:
    mov eax, [rel g_pv_gdepth]
    imul eax, GS_SIZE
    add rax, PVS_GSTACK
    add rax, [rel g_pv_scratch]
    ret

; _pv_mat_mul(rdi=A, rsi=B, rdx=OUT) -> OUT = A * B (all 6-double [a b c d e f])
; Safe if OUT aliases A or B.
_pv_mat_mul:
    sub rsp, 48
    ; a' = A.a*B.a + A.b*B.c
    movsd xmm0, [rdi + 0]
    mulsd xmm0, [rsi + 0]
    movsd xmm1, [rdi + 8]
    mulsd xmm1, [rsi + 16]
    addsd xmm0, xmm1
    movsd [rsp + 0], xmm0
    ; b' = A.a*B.b + A.b*B.d
    movsd xmm0, [rdi + 0]
    mulsd xmm0, [rsi + 8]
    movsd xmm1, [rdi + 8]
    mulsd xmm1, [rsi + 24]
    addsd xmm0, xmm1
    movsd [rsp + 8], xmm0
    ; c' = A.c*B.a + A.d*B.c
    movsd xmm0, [rdi + 16]
    mulsd xmm0, [rsi + 0]
    movsd xmm1, [rdi + 24]
    mulsd xmm1, [rsi + 16]
    addsd xmm0, xmm1
    movsd [rsp + 16], xmm0
    ; d' = A.c*B.b + A.d*B.d
    movsd xmm0, [rdi + 16]
    mulsd xmm0, [rsi + 8]
    movsd xmm1, [rdi + 24]
    mulsd xmm1, [rsi + 24]
    addsd xmm0, xmm1
    movsd [rsp + 24], xmm0
    ; e' = A.e*B.a + A.f*B.c + B.e
    movsd xmm0, [rdi + 32]
    mulsd xmm0, [rsi + 0]
    movsd xmm1, [rdi + 40]
    mulsd xmm1, [rsi + 16]
    addsd xmm0, xmm1
    addsd xmm0, [rsi + 32]
    movsd [rsp + 32], xmm0
    ; f' = A.e*B.b + A.f*B.d + B.f
    movsd xmm0, [rdi + 32]
    mulsd xmm0, [rsi + 8]
    movsd xmm1, [rdi + 40]
    mulsd xmm1, [rsi + 24]
    addsd xmm0, xmm1
    addsd xmm0, [rsi + 40]
    movsd [rsp + 40], xmm0

    mov rax, [rsp + 0]
    mov [rdx + 0], rax
    mov rax, [rsp + 8]
    mov [rdx + 8], rax
    mov rax, [rsp + 16]
    mov [rdx + 16], rax
    mov rax, [rsp + 24]
    mov [rdx + 24], rax
    mov rax, [rsp + 32]
    mov [rdx + 32], rax
    mov rax, [rsp + 40]
    mov [rdx + 40], rax
    add rsp, 48
    ret

; _pv_xf_pt(xmm0=x, xmm1=y) -> xmm0=px, xmm1=py (transforms by current CTM)
_pv_xf_pt:
    call _pv_cur_gs             ; rax = gs
    movsd xmm2, xmm0
    mulsd xmm2, [rax + GS_A]
    movsd xmm3, xmm1
    mulsd xmm3, [rax + GS_C]
    addsd xmm2, xmm3
    addsd xmm2, [rax + GS_E]

    mulsd xmm0, [rax + GS_B]
    mulsd xmm1, [rax + GS_D]
    addsd xmm0, xmm1
    addsd xmm0, [rax + GS_F]
    movsd xmm1, xmm0
    movsd xmm0, xmm2
    ret

; _pv_add_seg_user(xmm0=x0, xmm1=y0, xmm2=x1, xmm3=y1)
; Transforms endpoints through current CTM and appends to PVS_SEGS.
_pv_add_seg_user:
    mov eax, [rel g_pv_seg_cnt]
    cmp eax, PDFV_MAX_SEGS
    jge .full
    sub rsp, 40
    movsd [rsp + 16], xmm2
    movsd [rsp + 24], xmm3
    call _pv_xf_pt
    movsd [rsp + 0], xmm0
    movsd [rsp + 8], xmm1
    movsd xmm0, [rsp + 16]
    movsd xmm1, [rsp + 24]
    call _pv_xf_pt

    mov ecx, [rel g_pv_seg_cnt]
    inc dword [rel g_pv_seg_cnt]
    shl rcx, 5                  ; * 32
    mov rdx, [rel g_pv_scratch]
    lea rdx, [rdx + PVS_SEGS + rcx]
    movsd xmm2, [rsp + 0]
    movsd [rdx + 0], xmm2
    movsd xmm2, [rsp + 8]
    movsd [rdx + 8], xmm2
    movsd [rdx + 16], xmm0
    movsd [rdx + 24], xmm1
    add rsp, 40
.full:
    ret

; _pv_cubic_flatten(xmm0=x1, xmm1=y1, xmm2=x2, xmm3=y2, xmm4=x3, xmm5=y3)
; Flattens cubic Bezier from (g_pv_cur_x, g_pv_cur_y) into PDFV_BEZIER_STEPS segments.
_pv_cubic_flatten:
    push rbx
    sub rsp, 80
    ; Save control points P0..P3
    mov rax, [rel g_pv_cur_x]
    mov [rsp + 0], rax          ; x0
    mov rax, [rel g_pv_cur_y]
    mov [rsp + 8], rax          ; y0
    movsd [rsp + 16], xmm0      ; x1
    movsd [rsp + 24], xmm1      ; y1
    movsd [rsp + 32], xmm2      ; x2
    movsd [rsp + 40], xmm3      ; y2
    movsd [rsp + 48], xmm4      ; x3
    movsd [rsp + 56], xmm5      ; y3
    mov rax, [rsp + 0]
    mov [rsp + 64], rax         ; prev_x
    mov rax, [rsp + 8]
    mov [rsp + 72], rax         ; prev_y

    mov ebx, 1
.lp:
    cmp ebx, PDFV_BEZIER_STEPS
    jg .done
    cvtsi2sd xmm6, ebx
    mulsd xmm6, [rel pv_dinv12] ; t
    movsd xmm7, [rel pv_d1]
    subsd xmm7, xmm6            ; u = 1 - t

    ; B0 = u^3, B1 = 3*u^2*t, B2 = 3*u*t^2, B3 = t^3
    movsd xmm8, xmm7
    mulsd xmm8, xmm7            ; u^2
    movsd xmm9, xmm6
    mulsd xmm9, xmm6            ; t^2

    movsd xmm10, xmm8
    mulsd xmm10, xmm7           ; B0 = u^3
    movsd xmm11, xmm8
    mulsd xmm11, xmm6
    mulsd xmm11, [rel pv_d3]    ; B1 = 3*u^2*t
    movsd xmm12, xmm7
    mulsd xmm12, xmm9
    mulsd xmm12, [rel pv_d3]    ; B2 = 3*u*t^2
    movsd xmm13, xmm9
    mulsd xmm13, xmm6           ; B3 = t^3

    ; nx = B0*x0 + B1*x1 + B2*x2 + B3*x3
    movsd xmm2, xmm10
    mulsd xmm2, [rsp + 0]
    movsd xmm0, xmm11
    mulsd xmm0, [rsp + 16]
    addsd xmm2, xmm0
    movsd xmm0, xmm12
    mulsd xmm0, [rsp + 32]
    addsd xmm2, xmm0
    movsd xmm0, xmm13
    mulsd xmm0, [rsp + 48]
    addsd xmm2, xmm0

    ; ny = B0*y0 + B1*y1 + B2*y2 + B3*y3
    movsd xmm3, xmm10
    mulsd xmm3, [rsp + 8]
    movsd xmm0, xmm11
    mulsd xmm0, [rsp + 24]
    addsd xmm3, xmm0
    movsd xmm0, xmm12
    mulsd xmm0, [rsp + 40]
    addsd xmm3, xmm0
    movsd xmm0, xmm13
    mulsd xmm0, [rsp + 56]
    addsd xmm3, xmm0

    movsd xmm0, [rsp + 64]
    movsd xmm1, [rsp + 72]
    movsd [rsp + 64], xmm2
    movsd [rsp + 72], xmm3
    call _pv_add_seg_user
    inc ebx
    jmp .lp

.done:
    mov rax, [rsp + 48]
    mov [rel g_pv_cur_x], rax
    mov rax, [rsp + 56]
    mov [rel g_pv_cur_y], rax
    add rsp, 80
    pop rbx
    ret

; _pv_close_subpath()
_pv_close_subpath:
    cmp dword [rel g_pv_has_cur], 0
    je .ret
    movsd xmm0, [rel g_pv_cur_x]
    movsd xmm1, [rel g_pv_cur_y]
    movsd xmm2, [rel g_pv_sub_x]
    movsd xmm3, [rel g_pv_sub_y]
    ucomisd xmm0, xmm2
    jne .emit
    ucomisd xmm1, xmm3
    je .ret
.emit:
    movsd [rel g_pv_cur_x], xmm2
    movsd [rel g_pv_cur_y], xmm3
    jmp _pv_add_seg_user
.ret:
    ret

; _pv_apply_pending_clip()
; If W/W* was set, intersects current GState clip rect with current path bbox.
_pv_apply_pending_clip:
    cmp dword [rel g_pv_pending_clip], 0
    je .ret
    mov dword [rel g_pv_pending_clip], 0
    mov ecx, [rel g_pv_seg_cnt]
    test ecx, ecx
    jle .ret

    push rbx
    mov rdx, [rel g_pv_scratch]
    lea rdx, [rdx + PVS_SEGS]
    movsd xmm0, [rdx + 0]       ; min_x
    movsd xmm1, [rdx + 8]       ; min_y
    movsd xmm2, xmm0            ; max_x
    movsd xmm3, xmm1            ; max_y
    xor eax, eax
.bb_lp:
    cmp eax, ecx
    jge .bb_done
    mov r8, rax
    shl r8, 5
    minsd xmm0, [rdx + r8 + 0]
    minsd xmm0, [rdx + r8 + 16]
    maxsd xmm2, [rdx + r8 + 0]
    maxsd xmm2, [rdx + r8 + 16]
    minsd xmm1, [rdx + r8 + 8]
    minsd xmm1, [rdx + r8 + 24]
    maxsd xmm3, [rdx + r8 + 8]
    maxsd xmm3, [rdx + r8 + 24]
    inc eax
    jmp .bb_lp
.bb_done:
    cvttsd2si esi, xmm0         ; x0
    cvttsd2si edx, xmm1         ; y0
    addsd xmm2, [rel pv_dhalf]
    cvttsd2si r8d, xmm2         ; x1
    addsd xmm3, [rel pv_dhalf]
    cvttsd2si r9d, xmm3         ; y1

    call _pv_cur_gs
    mov rbx, rax
    mov eax, esi                ; x0
    cmp eax, [rbx + GS_CLIP_X0]
    cmovl eax, [rbx + GS_CLIP_X0]
    cmp edx, [rbx + GS_CLIP_Y0]
    cmovl edx, [rbx + GS_CLIP_Y0]
    cmp r8d, [rbx + GS_CLIP_X1]
    cmovg r8d, [rbx + GS_CLIP_X1]
    cmp r9d, [rbx + GS_CLIP_Y1]
    cmovg r9d, [rbx + GS_CLIP_Y1]
    mov [rbx + GS_CLIP_X0], eax
    mov [rbx + GS_CLIP_Y0], edx
    mov [rbx + GS_CLIP_X1], r8d
    mov [rbx + GS_CLIP_Y1], r9d

    mov rdi, [rel g_pv_fb]
    mov esi, eax
    ; edx = y0
    mov ecx, r8d
    sub ecx, eax
    sub r9d, edx
    mov r8d, r9d
    call fb_set_clip
    pop rbx
.ret:
    ret

; _pv_fill_path(edi=rule: 0=nonzero, 1=evenodd)
; Scanline polygon rasterizer for current PVS_SEGS using GS_FILL_COL.
_pv_fill_path:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40

    mov [rsp + 0], edi          ; rule
    call _pv_close_subpath

    mov ecx, [rel g_pv_seg_cnt]
    test ecx, ecx
    jle .done

    call _pv_cur_gs
    mov rbx, rax                ; gs
    mov eax, [rbx + GS_FILL_COL]
    mov [rsp + 4], eax          ; col
    mov eax, [rbx + GS_CLIP_X0]
    mov [rsp + 8], eax
    mov eax, [rbx + GS_CLIP_Y0]
    mov [rsp + 12], eax
    mov eax, [rbx + GS_CLIP_X1]
    mov [rsp + 16], eax
    mov eax, [rbx + GS_CLIP_Y1]
    mov [rsp + 20], eax

    ; Compute path Y bounds
    mov r12, [rel g_pv_scratch]
    lea r12, [r12 + PVS_SEGS]
    movsd xmm0, [r12 + 8]       ; min_y
    movsd xmm1, xmm0            ; max_y
    xor eax, eax
.yb_lp:
    cmp eax, ecx
    jge .yb_done
    mov rdx, rax
    shl rdx, 5
    minsd xmm0, [r12 + rdx + 8]
    minsd xmm0, [r12 + rdx + 24]
    maxsd xmm1, [r12 + rdx + 8]
    maxsd xmm1, [r12 + rdx + 24]
    inc eax
    jmp .yb_lp
.yb_done:
    cvttsd2si r14d, xmm0        ; y_start
    addsd xmm1, [rel pv_d1]
    cvttsd2si r15d, xmm1        ; y_end
    cmp r14d, [rsp + 12]
    cmovl r14d, [rsp + 12]
    cmp r15d, [rsp + 20]
    cmovg r15d, [rsp + 20]
    cmp r14d, r15d
    jge .done

    inc dword [rel g_pv_drawn_ops]

    mov rbx, [rel g_pv_fb]
    mov [rsp + 24], rcx         ; seg_cnt

.scan_y:
    cmp r14d, r15d
    jge .done

    cvtsi2sd xmm6, r14d
    addsd xmm6, [rel pv_dhalf]  ; sy = py + 0.5

    ; Collect intersections
    mov r8, [rel g_pv_scratch]
    lea r9, [r8 + PVS_ISECT_X]
    lea r10, [r8 + PVS_ISECT_DIR]
    xor r11d, r11d              ; nisect = 0
    xor ecx, ecx                ; i = 0
    mov edx, [rsp + 24]
.seg_lp:
    cmp ecx, edx
    jge .sort_isects
    mov rax, rcx
    shl rax, 5
    movsd xmm0, [r12 + rax + 8]     ; y0
    movsd xmm1, [r12 + rax + 24]    ; y1

    ; Check crossing: (y0 <= sy && y1 > sy) -> dir=+1; (y1 <= sy && y0 > sy) -> dir=-1
    xor edi, edi
    ucomisd xmm0, xmm6
    ja .chk_down
    ucomisd xmm1, xmm6
    jbe .next_seg
    mov edi, 1
    jmp .do_isect
.chk_down:
    ucomisd xmm1, xmm6
    ja .next_seg
    mov edi, -1
.do_isect:
    cmp r11d, PDFV_MAX_ISECTS
    jge .next_seg
    ; ix = x0 + (sy - y0) * (x1 - x0) / (y1 - y0)
    movsd xmm2, [r12 + rax + 0]     ; x0
    movsd xmm3, [r12 + rax + 16]    ; x1
    subsd xmm3, xmm2
    movsd xmm4, xmm6
    subsd xmm4, xmm0
    mulsd xmm3, xmm4
    subsd xmm1, xmm0
    divsd xmm3, xmm1
    addsd xmm2, xmm3
    movsd [r9 + r11 * 8], xmm2
    mov [r10 + r11 * 4], edi
    inc r11d
.next_seg:
    inc ecx
    jmp .seg_lp

.sort_isects:
    cmp r11d, 2
    jl .next_y
    ; Insertion sort by X
    mov rcx, 1
.ins_o:
    cmp ecx, r11d
    jge .fill_spans
    movsd xmm0, [r9 + rcx * 8]
    mov esi, [r10 + rcx * 4]
    lea rdx, [rcx - 1]
.ins_i:
    test rdx, rdx
    js .ins_put
    ucomisd xmm0, [r9 + rdx * 8]
    jae .ins_put
    movsd xmm1, [r9 + rdx * 8]
    movsd [r9 + rdx * 8 + 8], xmm1
    mov eax, [r10 + rdx * 4]
    mov [r10 + rdx * 4 + 4], eax
    dec rdx
    jmp .ins_i
.ins_put:
    movsd [r9 + rdx * 8 + 8], xmm0
    mov [r10 + rdx * 4 + 4], esi
    inc rcx
    jmp .ins_o

.fill_spans:
    ; Compute dst_row = fb->pixels + py * stride
    movsxd rdi, dword [rbx + FB_STRIDE]
    movsxd rax, r14d
    imul rdi, rax
    add rdi, [rbx + FB_PIXELS]

    xor ecx, ecx                ; i = 0
    xor edx, edx                ; winding / parity
    mov r8d, [rsp + 4]          ; fill_col
.span_lp:
    lea eax, [ecx + 1]
    cmp eax, r11d
    jge .next_y

    cmp dword [rsp + 0], 0
    jne .eo_rule
    add edx, [r10 + rcx * 4]
    test edx, edx
    jz .span_next
    jmp .draw_span
.eo_rule:
    xor edx, 1
    test edx, edx
    jz .span_next

.draw_span:
    movsd xmm0, [r9 + rcx * 8]
    addsd xmm0, [rel pv_dhalf]
    cvttsd2si esi, xmm0         ; x0
    movsd xmm1, [r9 + rcx * 8 + 8]
    addsd xmm1, [rel pv_dhalf]
    cvttsd2si eax, xmm1         ; x1
    cmp esi, [rsp + 8]
    cmovl esi, [rsp + 8]
    cmp eax, [rsp + 16]
    cmovg eax, [rsp + 16]
    cmp esi, eax
    jge .span_next
.px_lp:
    mov [rdi + rsi * 4], r8d
    inc esi
    cmp esi, eax
    jl .px_lp

.span_next:
    inc ecx
    jmp .span_lp

.next_y:
    inc r14d
    jmp .scan_y

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; _pv_stroke_path()
; Strokes current PVS_SEGS with GS_STROKE_COL and scaled GS_LINE_W.
_pv_stroke_path:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40

    mov eax, [rel g_pv_seg_cnt]
    test eax, eax
    jle .done
    inc dword [rel g_pv_drawn_ops]

    call _pv_cur_gs
    mov rbx, rax
    mov eax, [rbx + GS_STROKE_COL]
    mov [rsp + 0], eax          ; stroke_col

    ; Compute pixel stroke width = max(1, round(line_w * hypot(a, b)))
    movsd xmm0, [rbx + GS_A]
    mulsd xmm0, xmm0
    movsd xmm1, [rbx + GS_B]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    sqrtsd xmm0, xmm0
    mulsd xmm0, [rbx + GS_LINE_W]
    addsd xmm0, [rel pv_dhalf]
    cvttsd2si eax, xmm0
    cmp eax, 1
    jge .sw_min
    mov eax, 1
.sw_min:
    cmp eax, 24
    jle .sw_max
    mov eax, 24
.sw_max:
    mov [rsp + 4], eax          ; sw
    mov edx, eax
    shr edx, 1
    mov [rsp + 8], edx          ; half_sw

    mov r12, [rel g_pv_scratch]
    lea r12, [r12 + PVS_SEGS]
    mov r13d, [rel g_pv_seg_cnt]
    xor r14d, r14d              ; seg idx

.seg_lp:
    cmp r14d, r13d
    jge .done
    mov rax, r14
    shl rax, 5
    movsd xmm0, [r12 + rax + 0]     ; x0
    movsd xmm1, [r12 + rax + 8]     ; y0
    movsd xmm2, [r12 + rax + 16]    ; x1
    movsd xmm3, [r12 + rax + 24]    ; y1

    movsd xmm4, xmm2
    subsd xmm4, xmm0                ; dx
    movsd xmm5, xmm3
    subsd xmm5, xmm1                ; dy

    ; |dx| and |dy|
    cvttsd2si eax, xmm4
    test eax, eax
    jns .adx
    neg eax
.adx:
    cvttsd2si ecx, xmm5
    test ecx, ecx
    jns .ady
    neg ecx
.ady:
    ; Fast path for axis-aligned horizontal/vertical lines
    test ecx, ecx
    jnz .chk_vert
    ; Horizontal line
    minsd xmm0, xmm2
    cvttsd2si esi, xmm0
    cvttsd2si edx, xmm1
    sub edx, [rsp + 8]
    lea ecx, [eax + 1]
    mov r8d, [rsp + 4]
    mov rdi, [rel g_pv_fb]
    mov r9d, [rsp + 0]
    call fb_fill_rect
    jmp .next_seg

.chk_vert:
    test eax, eax
    jnz .diag
    ; Vertical line
    minsd xmm1, xmm3
    cvttsd2si esi, xmm0
    sub esi, [rsp + 8]
    cvttsd2si edx, xmm1
    mov r8d, ecx
    inc r8d
    mov ecx, [rsp + 4]
    mov rdi, [rel g_pv_fb]
    mov r9d, [rsp + 0]
    call fb_fill_rect
    jmp .next_seg

.diag:
    ; DDA steps = max(|dx|, |dy|), capped at 4096
    cmp eax, ecx
    cmovl eax, ecx
    cmp eax, 4096
    jle .st_ok
    mov eax, 4096
.st_ok:
    mov r15d, eax               ; steps
    cvtsi2sd xmm6, eax
    divsd xmm4, xmm6            ; step_x
    divsd xmm5, xmm6            ; step_y
    movsd [rsp + 16], xmm0      ; cur_x
    movsd [rsp + 24], xmm1      ; cur_y
    movsd [rsp + 32], xmm4
    ; save step_y in xmm7? Wait, fb_fill_rect clobbers xmm0..xmm6! Save on stack!
    sub rsp, 16
    movsd [rsp + 0], xmm5       ; step_y
    xor ebx, ebx
.dda_lp:
    cmp ebx, r15d
    jg .dda_done
    movsd xmm0, [rsp + 16 + 16]
    cvttsd2si esi, xmm0
    sub esi, [rsp + 16 + 8]
    movsd xmm1, [rsp + 16 + 24]
    cvttsd2si edx, xmm1
    sub edx, [rsp + 16 + 8]
    mov ecx, [rsp + 16 + 4]
    mov r8d, ecx
    mov r9d, [rsp + 16 + 0]
    mov rdi, [rel g_pv_fb]
    call fb_fill_rect

    movsd xmm0, [rsp + 16 + 16]
    addsd xmm0, [rsp + 16 + 32]
    movsd [rsp + 16 + 16], xmm0
    movsd xmm1, [rsp + 16 + 24]
    addsd xmm1, [rsp + 0]
    movsd [rsp + 16 + 24], xmm1
    inc ebx
    jmp .dda_lp
.dda_done:
    add rsp, 16

.next_seg:
    inc r14d
    jmp .seg_lp

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Section 7: PDF String Decoding, Font Style & Text Rendering
; ============================================================================

; _pv_hex_val(dil=ascii) -> eax (0..15 or -1)
_pv_hex_val:
    movzx eax, dil
    cmp al, '0'
    jb .no
    cmp al, '9'
    jbe .dig
    cmp al, 'A'
    jb .no
    cmp al, 'F'
    jbe .up
    cmp al, 'a'
    jb .no
    cmp al, 'f'
    ja .no
    sub eax, ('a' - 10)
    ret
.up:
    sub eax, ('A' - 10)
    ret
.dig:
    sub eax, '0'
    ret
.no:
    mov eax, -1
    ret

; _pv_emit_latin1_utf8(rdi=dst, rsi=dst_pos, rdx=dst_cap, cl=byte) -> rax=new_pos
_pv_emit_latin1_utf8:
    mov rax, rsi
    cmp cl, 0x20
    jae .chk_hi
    ; Keep tab as space, skip other control chars
    cmp cl, 9
    jne .ret
    mov cl, ' '
.chk_hi:
    cmp cl, 0x80
    jae .utf2
    cmp rax, rdx
    jae .ret
    mov [rdi + rax], cl
    inc rax
    ret
.utf2:
    lea r8, [rax + 2]
    cmp r8, rdx
    ja .ret
    movzx r9d, cl
    mov r10d, r9d
    shr r10d, 6
    or r10d, 0xC0
    mov [rdi + rax], r10b
    and r9d, 0x3F
    or r9d, 0x80
    mov [rdi + rax + 1], r9b
    add rax, 2
.ret:
    ret

; _pv_decode_pdf_str(rdi=src, rsi=len, edx=is_hex, rcx=dst, r8=dst_cap) -> rax=out_len
; Unescapes literal (...) strings (incl. \n/\r/\t/\(/\)/\\/\ooo octal) and <hex> strings,
; outputting clean UTF-8.
_pv_decode_pdf_str:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi                ; src
    mov r13, rsi                ; len
    mov r14, rcx                ; dst
    mov r15, r8                 ; dst_cap
    xor rbx, rbx                ; out_pos = 0
    xor r9, r9                  ; i = 0

    test edx, edx
    jnz .hex_mode

    ; --- Literal string mode ---
.lit_lp:
    cmp r9, r13
    jae .done
    movzx ecx, byte [r12 + r9]
    inc r9
    cmp cl, '\'
    jne .emit_c
    cmp r9, r13
    jae .done
    movzx ecx, byte [r12 + r9]
    inc r9
    cmp cl, 'n'
    je .esc_n
    cmp cl, 'r'
    je .esc_r
    cmp cl, 't'
    je .esc_t
    cmp cl, 'b'
    je .lit_lp
    cmp cl, 'f'
    je .lit_lp
    cmp cl, 10                  ; \<LF> line continuation
    je .lit_lp
    cmp cl, 13                  ; \<CR>[<LF>] line continuation
    jne .chk_oct
    cmp r9, r13
    jae .lit_lp
    cmp byte [r12 + r9], 10
    jne .lit_lp
    inc r9
    jmp .lit_lp
.esc_n:
    mov cl, ' '
    jmp .emit_c
.esc_r:
    mov cl, ' '
    jmp .emit_c
.esc_t:
    mov cl, ' '
    jmp .emit_c
.chk_oct:
    cmp cl, '0'
    jb .emit_c
    cmp cl, '7'
    ja .emit_c
    sub ecx, '0'                ; first octal digit
    ; Up to 2 more octal digits
    mov edx, 2
.oct_lp:
    cmp r9, r13
    jae .emit_c
    movzx eax, byte [r12 + r9]
    cmp al, '0'
    jb .emit_c
    cmp al, '7'
    ja .emit_c
    shl ecx, 3
    sub eax, '0'
    or ecx, eax
    inc r9
    dec edx
    jnz .oct_lp
.emit_c:
    mov rdi, r14
    mov rsi, rbx
    mov rdx, r15
    call _pv_emit_latin1_utf8
    mov rbx, rax
    jmp .lit_lp

    ; --- Hex string mode ---
.hex_mode:
    mov r10d, -1                ; pending high nibble
.hex_lp:
    cmp r9, r13
    jae .hex_tail
    movzx edi, byte [r12 + r9]
    inc r9
    call _pv_hex_val
    test eax, eax
    js .hex_lp
    test r10d, r10d
    jns .hex_lo
    mov r10d, eax
    jmp .hex_lp
.hex_lo:
    shl r10d, 4
    or eax, r10d
    mov r10d, -1
    mov ecx, eax
    mov rdi, r14
    mov rsi, rbx
    mov rdx, r15
    call _pv_emit_latin1_utf8
    mov rbx, rax
    jmp .hex_lp
.hex_tail:
    test r10d, r10d
    js .done
    shl r10d, 4
    mov ecx, r10d
    mov rdi, r14
    mov rsi, rbx
    mov rdx, r15
    call _pv_emit_latin1_utf8
    mov rbx, rax

.done:
    mov rax, rbx
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; _pv_resolve_font_style(rdi=font_name_ptr, rsi=font_name_len) -> eax=style_flags
; Looks up /Resources -> /Font -> /name -> /BaseFont to detect Bold / Mono / Italic.
_pv_resolve_font_style:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88

    mov r12, rdi                ; font_name
    mov r13, rsi                ; font_name_len
    xor r14d, r14d              ; style = 0

    ; Copy font_name to NUL-terminated buffer [rsp..rsp+63]
    mov rcx, r13
    cmp rcx, 62
    jbe .n_ok
    mov ecx, 62
.n_ok:
    mov rdi, rsp
    mov rsi, r12
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    mov byte [rsp + rcx], 0

    ; Check page /Resources -> /Font -> /name -> /BaseFont
    mov rdi, [rel g_pv_res_ptr]
    mov rsi, [rel g_pv_res_end]
    test rdi, rdi
    jz .check_str
    lea rdx, [rel k_Font]
    call _pv_dict_find
    test rax, rax
    jz .check_str
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 64]
    call _pv_resolve_val
    test rax, rax
    jz .check_str
    mov rdi, rax
    mov rsi, [rsp + 64]
    mov rdx, rsp                ; font_name cstr
    call _pv_dict_find
    test rax, rax
    jz .check_str
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 64]
    call _pv_resolve_val
    test rax, rax
    jz .check_str
    mov rdi, rax
    mov rsi, [rsp + 64]
    lea rdx, [rel k_BaseFont]
    call _pv_dict_find
    test rax, rax
    jz .check_str
    ; Use BaseFont name for style detection!
    mov r12, rax
    mov r13, rdx
    sub r13, rax

.check_str:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Bold]
    call _pv_substr_ci
    test eax, eax
    jnz .set_bold
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Black]
    call _pv_substr_ci
    test eax, eax
    jnz .set_bold
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Heavy]
    call _pv_substr_ci
    test eax, eax
    jz .chk_mono
.set_bold:
    or r14d, 1

.chk_mono:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Courier]
    call _pv_substr_ci
    test eax, eax
    jnz .set_mono
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Mono]
    call _pv_substr_ci
    test eax, eax
    jz .chk_ital
.set_mono:
    or r14d, 2

.chk_ital:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Italic]
    call _pv_substr_ci
    test eax, eax
    jnz .set_ital
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Oblique]
    call _pv_substr_ci
    test eax, eax
    jz .done
.set_ital:
    or r14d, 4

.done:
    mov eax, r14d
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; _pv_render_text_str(rdi=raw_str, rsi=raw_len, edx=is_hex)
; Decodes PDF string and renders at TM * CTM via fb_draw_text_styled, advancing TM.
_pv_render_text_str:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 72

    ; Decode into PVS_TEXT_BUF
    mov rcx, [rel g_pv_scratch]
    add rcx, PVS_TEXT_BUF
    mov r8d, 8190
    call _pv_decode_pdf_str
    test rax, rax
    jle .done
    mov r12, rax                ; utf8_len
    mov r13, [rel g_pv_scratch]
    add r13, PVS_TEXT_BUF       ; utf8_ptr

    ; Compute combined matrix T = TM * CTM at [rsp+0..47]
    call _pv_cur_gs
    mov rbx, rax                ; gs
    lea rdi, [rel g_pv_tm]
    mov rsi, rbx
    mov rdx, rsp
    call _pv_mat_mul

    ; Effective pixel height = fabs(GS_FONT_SIZE) * hypot(T.c, T.d)
    movsd xmm0, [rsp + 16]      ; T.c
    mulsd xmm0, xmm0
    movsd xmm1, [rsp + 24]      ; T.d
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    sqrtsd xmm0, xmm0           ; scale_y
    movsd xmm2, [rbx + GS_FONT_SIZE]
    ucomisd xmm2, [rel pv_d0]
    jae .fs_pos
    mulsd xmm2, [rel pv_dneg1]
.fs_pos:
    ucomisd xmm2, [rel pv_deps]
    ja .fs_nz
    movsd xmm2, [rel pv_d1]
.fs_nz:
    mulsd xmm0, xmm2
    addsd xmm0, [rel pv_dhalf]
    cvttsd2si r14d, xmm0        ; px_size
    cmp r14d, 6
    jge .px_min
    mov r14d, 6
.px_min:
    cmp r14d, 120
    jle .px_max
    mov r14d, 120
.px_max:

    ; Baseline origin in fb: (T.e, T.f); draw top y = round(T.f - px_size * 0.80)
    movsd xmm0, [rsp + 32]      ; T.e
    addsd xmm0, [rel pv_dhalf]
    cvttsd2si esi, xmm0         ; draw_x

    cvtsi2sd xmm1, r14d
    mulsd xmm1, [rel pv_dascent]
    movsd xmm2, [rsp + 40]      ; T.f
    subsd xmm2, xmm1
    addsd xmm2, [rel pv_dhalf]
    cvttsd2si edx, xmm2         ; draw_y

    ; Render text via fb_draw_text_styled
    mov rdi, [rel g_pv_fb]
    mov rcx, r13
    mov r8, r12
    mov r9d, [rbx + GS_FILL_COL]
    mov eax, [rbx + GS_FONT_STYLE]
    sub rsp, 16
    mov [rsp + 0], r14d         ; px_size
    mov [rsp + 8], eax          ; style_flags
    call fb_draw_text_styled
    add rsp, 16

    inc dword [rel g_pv_drawn_ops]

    ; Advance TM.e by adv_px / hypot(CTM.a, CTM.b)
    test eax, eax
    jle .done
    cvtsi2sd xmm0, eax          ; adv_px
    movsd xmm1, [rbx + GS_A]
    mulsd xmm1, xmm1
    movsd xmm2, [rbx + GS_B]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    sqrtsd xmm1, xmm1
    ucomisd xmm1, [rel pv_deps]
    jbe .done
    divsd xmm0, xmm1
    addsd xmm0, [rel g_pv_tm + 32]
    movsd [rel g_pv_tm + 32], xmm0

.done:
    add rsp, 72
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Section 8: Image & Form XObject Rendering (Do)
; ============================================================================

; _pv_render_xobject(rdi=name_ptr, rsi=name_len)
_pv_render_xobject:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 168

    ; Copy name to NUL-terminated buffer [rsp..rsp+63]
    mov rcx, rsi
    cmp rcx, 62
    jbe .n_ok
    mov ecx, 62
.n_ok:
    mov r12, rdi
    mov rdi, rsp
    mov rsi, r12
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    mov byte [rsp + rcx], 0

    ; Look up /Resources -> /XObject -> /name
    mov rdi, [rel g_pv_res_ptr]
    mov rsi, [rel g_pv_res_end]
    test rdi, rdi
    jz .done
    lea rdx, [rel k_XObject]
    call _pv_dict_find
    test rax, rax
    jz .done
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 64]
    call _pv_resolve_val
    test rax, rax
    jz .done
    mov rdi, rax
    mov rsi, [rsp + 64]
    mov rdx, rsp
    call _pv_dict_find
    test rax, rax
    jz .done
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rsp + 64]         ; obj_end
    call _pv_resolve_val
    test rax, rax
    jz .done

    mov r12, rax                ; xobj dict_start
    mov r14, [rsp + 64]         ; obj_end
    mov rdi, r12
    mov rsi, r14
    call _pv_skip_value
    mov r13, rax                ; xobj dict_end

    ; Check /Subtype
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Subtype]
    call _pv_dict_find
    test rax, rax
    jz .done
    cmp byte [rax], '/'
    jne .done
    inc rax
    sub rdx, rax
    mov [rsp + 72], rax
    mov [rsp + 80], rdx

    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rel k_Image]
    call _pv_name_eq
    test eax, eax
    jnz .do_image

    mov rdi, [rsp + 72]
    mov rsi, [rsp + 80]
    lea rdx, [rel k_Form]
    call _pv_name_eq
    test eax, eax
    jz .done

    ; --- Form XObject ---
    cmp dword [rel g_pv_form_depth], 4
    jge .done
    inc dword [rel g_pv_form_depth]
    ; Save GState (push q)
    call _pv_op_q
    ; Decode form stream
    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    lea rcx, [rsp + 88]         ; flen
    lea r8, [rsp + 96]          ; fcap
    call _pv_decode_stream
    test rax, rax
    jz .form_pop
    mov [rsp + 104], rax
    ; Apply optional /Matrix
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Matrix]
    call _pv_dict_find
    test rax, rax
    jz .form_run
    ; Parse 6 numbers into [rsp+112..159]
    mov rdi, rax
    mov rsi, rdx
    call _pv_skip_ws
    cmp byte [rax], '['
    jne .form_run
    inc rax
    mov rbx, rax
    xor ecx, ecx
.fm_lp:
    cmp ecx, 6
    jge .fm_mul
    push rcx
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 80]
    call _pv_parse_num
    pop rcx
    test eax, eax
    jz .form_run
    movsd [rsp + 112 + rcx * 8], xmm0
    mov rbx, [rsp + 72]
    inc ecx
    jmp .fm_lp
.fm_mul:
    call _pv_cur_gs
    lea rdi, [rsp + 112]
    mov rsi, rax
    mov rdx, rax
    call _pv_mat_mul
.form_run:
    mov rdi, [rsp + 104]
    mov rsi, [rsp + 88]
    call _pv_exec_stream
    mov rdi, [rsp + 104]
    mov rsi, [rsp + 96]
    test rsi, rsi
    jz .form_pop
    call mem_free_pages
.form_pop:
    call _pv_op_Q
    dec dword [rel g_pv_form_depth]
    jmp .done

    ; --- Image XObject ---
.do_image:
    ; Compute destination box by transforming unit square corners (0,0),(1,0),(0,1),(1,1)
    pxor xmm0, xmm0
    pxor xmm1, xmm1
    call _pv_xf_pt
    movsd [rsp + 112], xmm0     ; min_x
    movsd [rsp + 120], xmm1     ; min_y
    movsd [rsp + 128], xmm0     ; max_x
    movsd [rsp + 136], xmm1     ; max_y

    movsd xmm0, [rel pv_d1]
    pxor xmm1, xmm1
    call _pv_xf_pt
    minsd xmm0, [rsp + 112]
    movsd [rsp + 112], xmm0
    minsd xmm1, [rsp + 120]
    movsd [rsp + 120], xmm1
    movsd xmm0, [rel pv_d1]
    pxor xmm1, xmm1
    call _pv_xf_pt
    maxsd xmm0, [rsp + 128]
    movsd [rsp + 128], xmm0
    maxsd xmm1, [rsp + 136]
    movsd [rsp + 136], xmm1

    pxor xmm0, xmm0
    movsd xmm1, [rel pv_d1]
    call _pv_xf_pt
    minsd xmm0, [rsp + 112]
    movsd [rsp + 112], xmm0
    minsd xmm1, [rsp + 120]
    movsd [rsp + 120], xmm1
    pxor xmm0, xmm0
    movsd xmm1, [rel pv_d1]
    call _pv_xf_pt
    maxsd xmm0, [rsp + 128]
    movsd [rsp + 128], xmm0
    maxsd xmm1, [rsp + 136]
    movsd [rsp + 136], xmm1

    movsd xmm0, [rel pv_d1]
    movsd xmm1, [rel pv_d1]
    call _pv_xf_pt
    minsd xmm0, [rsp + 112]
    movsd [rsp + 112], xmm0
    minsd xmm1, [rsp + 120]
    movsd [rsp + 120], xmm1
    movsd xmm0, [rel pv_d1]
    movsd xmm1, [rel pv_d1]
    call _pv_xf_pt
    maxsd xmm0, [rsp + 128]
    movsd [rsp + 128], xmm0
    maxsd xmm1, [rsp + 136]
    movsd [rsp + 136], xmm1

    movsd xmm0, [rsp + 112]
    addsd xmm0, [rel pv_dhalf]
    cvttsd2si eax, xmm0
    mov [rsp + 144], eax        ; dst_x
    movsd xmm1, [rsp + 120]
    addsd xmm1, [rel pv_dhalf]
    cvttsd2si edx, xmm1
    mov [rsp + 148], edx        ; dst_y
    movsd xmm2, [rsp + 128]
    addsd xmm2, [rel pv_dhalf]
    cvttsd2si ecx, xmm2
    sub ecx, eax
    mov [rsp + 152], ecx        ; dst_w
    movsd xmm3, [rsp + 136]
    addsd xmm3, [rel pv_dhalf]
    cvttsd2si r8d, xmm3
    sub r8d, edx
    mov [rsp + 156], r8d        ; dst_h
    test ecx, ecx
    jle .done
    test r8d, r8d
    jle .done

    ; Check if /Filter is DCTDecode (JPEG)
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_DCTDecode]
    lea rcx, [rel k_DCT]
    call _pv_dict_has_filter
    test eax, eax
    jnz .img_jpeg

    ; --- FlateDecode or Uncompressed RGB / Gray / CMYK Image ---
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Width]
    call _pv_dict_find
    test rax, rax
    jz .done
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    mov [rsp + 72], eax         ; iw
    cmp eax, 1
    jl .done
    cmp eax, 4096
    jg .done

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Height]
    call _pv_dict_find
    test rax, rax
    jz .done
    mov rdi, rax
    mov rsi, rdx
    xor edx, edx
    call _pv_parse_int
    mov [rsp + 76], eax         ; ih
    cmp eax, 1
    jl .done
    cmp eax, 4096
    jg .done

    ; Determine channels from /ColorSpace (default 3=RGB; 1=Gray; 4=CMYK)
    mov dword [rsp + 80], 3
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_ColorSpace]
    call _pv_dict_find
    test rax, rax
    jz .cs_ok
    mov rbx, rax
    mov r15, rdx
    sub r15, rbx
    mov rdi, rbx
    mov rsi, r15
    lea rdx, [rel k_DeviceGray]
    call _pv_substr_ci
    test eax, eax
    jnz .cs_gray
    mov rdi, rbx
    mov rsi, r15
    lea rdx, [rel k_DeviceCMYK]
    call _pv_substr_ci
    test eax, eax
    jnz .cs_cmyk
    jmp .cs_ok
.cs_gray:
    mov dword [rsp + 80], 1
    jmp .cs_ok
.cs_cmyk:
    mov dword [rsp + 80], 4
.cs_ok:

    ; Decode stream
    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    lea rcx, [rsp + 88]         ; slen
    lea r8, [rsp + 96]          ; scap
    call _pv_decode_stream
    test rax, rax
    jz .done
    mov [rsp + 104], rax        ; sptr

    ; Allocate BGRA buffer iw * ih * 4
    mov ecx, [rsp + 76]
    mov eax, [rsp + 72]
    imul rax, rcx
    mov r15, rax                ; npixels
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    mov [rsp + 64], rax         ; bgra_cap
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .raw_free_s
    mov rbx, rax                ; bgra_ptr

    ; Convert raw pixels -> BGRA
    mov rsi, [rsp + 104]        ; src
    mov r8, [rsp + 88]          ; slen
    mov edx, [rsp + 80]         ; nch
    xor rcx, rcx                ; px_idx
    xor r9, r9                  ; src_off
.conv_lp:
    cmp rcx, r15
    jae .conv_done
    lea r10, [r9 + rdx]
    cmp r10, r8
    ja .conv_done
    cmp edx, 1
    je .c_gray
    cmp edx, 4
    je .c_cmyk
    ; RGB (3 bytes)
    movzx eax, byte [rsi + r9 + 0]  ; R
    shl eax, 16
    movzx r11d, byte [rsi + r9 + 1] ; G
    shl r11d, 8
    or eax, r11d
    movzx r11d, byte [rsi + r9 + 2] ; B
    or eax, r11d
    or eax, 0xFF000000
    jmp .c_put
.c_gray:
    movzx eax, byte [rsi + r9]
    mov r11d, eax
    shl r11d, 8
    or eax, r11d
    shl r11d, 8
    or eax, r11d
    or eax, 0xFF000000
    jmp .c_put
.c_cmyk:
    ; R = (255-C)*(255-K)/255, etc.
    movzx eax, byte [rsi + r9 + 3]
    mov r11d, 255
    sub r11d, eax               ; 255 - K
    movzx eax, byte [rsi + r9 + 0]
    mov edi, 255
    sub edi, eax
    imul edi, r11d
    shr edi, 8                  ; R
    shl edi, 16
    movzx eax, byte [rsi + r9 + 1]
    mov r10d, 255
    sub r10d, eax
    imul r10d, r11d
    shr r10d, 8                 ; G
    shl r10d, 8
    or edi, r10d
    movzx eax, byte [rsi + r9 + 2]
    mov r10d, 255
    sub r10d, eax
    imul r10d, r11d
    shr r10d, 8                 ; B
    or edi, r10d
    or edi, 0xFF000000
    mov eax, edi
.c_put:
    mov [rbx + rcx * 4], eax
    add r9, rdx
    inc rcx
    jmp .conv_lp

.conv_done:
    ; Blit BGRA image into destination rectangle
    mov rdi, [rel g_pv_fb]
    mov esi, [rsp + 144]
    mov edx, [rsp + 148]
    mov ecx, [rsp + 152]
    mov r8d, [rsp + 156]
    mov r9, rbx
    mov eax, [rsp + 72]
    mov r10d, [rsp + 76]
    sub rsp, 16
    mov [rsp + 0], eax
    mov [rsp + 8], r10d
    call fb_blit_image_scaled
    add rsp, 16

    inc dword [rel g_pv_drawn_imgs]
    inc dword [rel g_pv_drawn_ops]

    mov rdi, rbx
    mov rsi, [rsp + 64]
    call mem_free_pages

.raw_free_s:
    mov rdi, [rsp + 104]
    mov rsi, [rsp + 96]
    test rsi, rsi
    jz .done
    call mem_free_pages
    jmp .done

.img_jpeg:
    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    lea rcx, [rsp + 88]         ; raw_len
    call _pv_get_raw_stream
    test rax, rax
    jz .done
    mov rdi, rax                ; jpeg_data
    mov rsi, [rsp + 88]         ; jpeg_len
    lea rdx, [rsp + 96]         ; &pixels
    lea rcx, [rsp + 72]         ; &iw
    lea r8, [rsp + 76]          ; &ih
    lea r9, [rsp + 104]         ; &alloc_sz
    call jpeg_decode
    test rax, rax
    jnz .done

    mov rdi, [rel g_pv_fb]
    mov esi, [rsp + 144]
    mov edx, [rsp + 148]
    mov ecx, [rsp + 152]
    mov r8d, [rsp + 156]
    mov r9, [rsp + 96]
    mov eax, [rsp + 72]
    mov r10d, [rsp + 76]
    sub rsp, 16
    mov [rsp + 0], eax
    mov [rsp + 8], r10d
    call fb_blit_image_scaled
    add rsp, 16

    inc dword [rel g_pv_drawn_imgs]
    inc dword [rel g_pv_drawn_ops]

    mov rdi, [rsp + 96]
    mov rsi, [rsp + 104]
    call mem_free_pages

.done:
    add rsp, 168
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Section 9: PDF Content Stream Interpreter
; ============================================================================

; _pv_clamp255(xmm0=f64 in 0..1) -> eax (0..255)
_pv_clamp255:
    mulsd xmm0, [rel pv_d255]
    addsd xmm0, [rel pv_dhalf]
    cvttsd2si eax, xmm0
    test eax, eax
    jns .hi
    xor eax, eax
    ret
.hi:
    cmp eax, 255
    jle .ok
    mov eax, 255
.ok:
    ret

; _pv_op_q(): push graphics state
_pv_op_q:
    mov eax, [rel g_pv_gdepth]
    cmp eax, PDFV_MAX_GSTACK - 1
    jge .ret
    mov rcx, [rel g_pv_scratch]
    imul edx, eax, GS_SIZE
    lea rsi, [rcx + PVS_GSTACK + rdx]
    lea rdi, [rsi + GS_SIZE]
    mov edx, GS_SIZE
    call mem_copy
    inc dword [rel g_pv_gdepth]
.ret:
    ret

; _pv_op_Q(): pop graphics state and restore clip rect
_pv_op_Q:
    mov eax, [rel g_pv_gdepth]
    test eax, eax
    jle .ret
    dec dword [rel g_pv_gdepth]
    call _pv_cur_gs
    mov rdi, [rel g_pv_fb]
    mov esi, [rax + GS_CLIP_X0]
    mov edx, [rax + GS_CLIP_Y0]
    mov ecx, [rax + GS_CLIP_X1]
    sub ecx, esi
    mov r8d, [rax + GS_CLIP_Y1]
    sub r8d, edx
    call fb_set_clip
.ret:
    ret

; _pv_op_num(rdi=op_base, esi=idx) -> xmm0=f64 (0.0 if not numeric)
_pv_op_num:
    imul eax, esi, OP_SIZE
    cmp dword [rdi + rax + OP_KIND], OPK_NUM
    jne .zero
    movsd xmm0, [rdi + rax + OP_VAL]
    ret
.zero:
    pxor xmm0, xmm0
    ret

; _pv_exec_op(rdi=op_ptr, rsi=op_len, edx=op_cnt)
; Dispatches a PDF content stream operator with operands in PVS_OPSTACK[0..op_cnt-1].
_pv_exec_op:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72

    mov r12, rdi                ; op_ptr
    mov r13, rsi                ; op_len
    mov r14d, edx               ; op_cnt
    mov r15, [rel g_pv_scratch]
    add r15, PVS_OPSTACK        ; op_base

    cmp r13, 1
    je .len1
    cmp r13, 2
    je .len2
    cmp r13, 3
    je .len3
    jmp .done

    ; --- 1-character operators ---
.len1:
    movzx eax, byte [r12]
    cmp al, 'q'
    je .do_q
    cmp al, 'Q'
    je .do_Q
    cmp al, 'm'
    je .do_m
    cmp al, 'l'
    je .do_l
    cmp al, 'c'
    je .do_c
    cmp al, 'v'
    je .do_v
    cmp al, 'y'
    je .do_y
    cmp al, 'h'
    je .do_h
    cmp al, 'w'
    je .do_w
    cmp al, 'S'
    je .do_S
    cmp al, 's'
    je .do_s
    cmp al, 'f'
    je .do_f
    cmp al, 'F'
    je .do_f
    cmp al, 'B'
    je .do_B
    cmp al, 'b'
    je .do_b
    cmp al, 'W'
    je .do_W
    cmp al, 'n'
    je .do_n
    cmp al, 'g'
    je .do_g
    cmp al, 'G'
    je .do_G
    cmp al, 'k'
    je .do_k
    cmp al, 'K'
    je .do_K
    cmp al, 39                  ; '\''
    je .do_quote
    cmp al, '"'
    je .do_dquote
    jmp .done

    ; --- 2-character operators ---
.len2:
    movzx eax, word [r12]
    cmp ax, 'cm'
    je .do_cm
    cmp ax, 're'
    je .do_re
    cmp ax, 'rg'
    je .do_rg
    cmp ax, 'RG'
    je .do_RG
    cmp ax, 'sc'
    je .do_sc
    cmp ax, 'SC'
    je .do_SC
    cmp ax, 'f*'
    je .do_fstar
    cmp ax, 'B*'
    je .do_Bstar
    cmp ax, 'b*'
    je .do_bstar
    cmp ax, 'W*'
    je .do_W
    cmp ax, 'BT'
    je .do_BT
    cmp ax, 'ET'
    je .do_ET
    cmp ax, 'Tf'
    je .do_Tf
    cmp ax, 'Td'
    je .do_Td
    cmp ax, 'TD'
    je .do_TD
    cmp ax, 'T*'
    je .do_Tstar
    cmp ax, 'Tm'
    je .do_Tm
    cmp ax, 'TL'
    je .do_TL
    cmp ax, 'Tj'
    je .do_Tj
    cmp ax, 'TJ'
    je .do_TJ
    cmp ax, 'Do'
    je .do_Do
    jmp .done

    ; --- 3-character operators ---
.len3:
    movzx eax, word [r12]
    movzx ecx, byte [r12 + 2]
    cmp ax, 'sc'
    jne .chk_SCN
    cmp cl, 'n'
    je .do_sc
    jmp .done
.chk_SCN:
    cmp ax, 'SC'
    jne .done
    cmp cl, 'N'
    je .do_SC
    jmp .done

; --- Graphics State Ops ---
.do_q:
    call _pv_op_q
    jmp .done
.do_Q:
    call _pv_op_Q
    jmp .done

.do_cm:
    cmp r14d, 6
    jl .done
    sub r14d, 6
    xor ebx, ebx
.cm_ld:
    mov rdi, r15
    lea esi, [r14d + ebx]
    call _pv_op_num
    movsd [rsp + rbx * 8], xmm0
    inc ebx
    cmp ebx, 6
    jl .cm_ld
    call _pv_cur_gs
    mov rdi, rsp
    mov rsi, rax
    mov rdx, rax
    call _pv_mat_mul
    jmp .done

.do_w:
    cmp r14d, 1
    jl .done
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    call _pv_cur_gs
    movsd [rax + GS_LINE_W], xmm0
    jmp .done

; --- Color Ops ---
.do_g:
    cmp r14d, 1
    jl .done
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    call _pv_clamp255
    mov edx, eax
    shl edx, 8
    or eax, edx
    shl edx, 8
    or eax, edx
    or eax, 0xFF000000
    mov ecx, eax
    call _pv_cur_gs
    mov [rax + GS_FILL_COL], ecx
    jmp .done

.do_G:
    cmp r14d, 1
    jl .done
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    call _pv_clamp255
    mov edx, eax
    shl edx, 8
    or eax, edx
    shl edx, 8
    or eax, edx
    or eax, 0xFF000000
    mov ecx, eax
    call _pv_cur_gs
    mov [rax + GS_STROKE_COL], ecx
    jmp .done

.do_rg:
    cmp r14d, 3
    jl .done
    call .pack_rgb3
    mov ecx, eax
    call _pv_cur_gs
    mov [rax + GS_FILL_COL], ecx
    jmp .done

.do_RG:
    cmp r14d, 3
    jl .done
    call .pack_rgb3
    mov ecx, eax
    call _pv_cur_gs
    mov [rax + GS_STROKE_COL], ecx
    jmp .done

.do_k:
    cmp r14d, 4
    jl .done
    call .pack_cmyk4
    mov ecx, eax
    call _pv_cur_gs
    mov [rax + GS_FILL_COL], ecx
    jmp .done

.do_K:
    cmp r14d, 4
    jl .done
    call .pack_cmyk4
    mov ecx, eax
    call _pv_cur_gs
    mov [rax + GS_STROKE_COL], ecx
    jmp .done

.do_sc:
    ; Dispatch by number of numeric operands (1=gray, 3=RGB, 4=CMYK)
    cmp r14d, 4
    jge .do_k
    cmp r14d, 3
    je .do_rg
    cmp r14d, 1
    jge .do_g
    jmp .done

.do_SC:
    cmp r14d, 4
    jge .do_K
    cmp r14d, 3
    je .do_RG
    cmp r14d, 1
    jge .do_G
    jmp .done

; --- Path Construction Ops ---
.do_m:
    cmp r14d, 2
    jl .done
    mov rdi, r15
    lea esi, [r14d - 2]
    call _pv_op_num
    movsd [rel g_pv_cur_x], xmm0
    movsd [rel g_pv_sub_x], xmm0
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    movsd [rel g_pv_cur_y], xmm0
    movsd [rel g_pv_sub_y], xmm0
    mov dword [rel g_pv_has_cur], 1
    jmp .done

.do_l:
    cmp r14d, 2
    jl .done
    mov rdi, r15
    lea esi, [r14d - 2]
    call _pv_op_num
    movsd [rsp + 0], xmm0
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    movsd [rsp + 8], xmm0
    movsd xmm0, [rel g_pv_cur_x]
    movsd xmm1, [rel g_pv_cur_y]
    movsd xmm2, [rsp + 0]
    movsd xmm3, [rsp + 8]
    movsd [rel g_pv_cur_x], xmm2
    movsd [rel g_pv_cur_y], xmm3
    call _pv_add_seg_user
    jmp .done

.do_c:
    cmp r14d, 6
    jl .done
    sub r14d, 6
    xor ebx, ebx
.c_ld:
    mov rdi, r15
    lea esi, [r14d + ebx]
    call _pv_op_num
    movsd [rsp + rbx * 8], xmm0
    inc ebx
    cmp ebx, 6
    jl .c_ld
    movsd xmm0, [rsp + 0]
    movsd xmm1, [rsp + 8]
    movsd xmm2, [rsp + 16]
    movsd xmm3, [rsp + 24]
    movsd xmm4, [rsp + 32]
    movsd xmm5, [rsp + 40]
    call _pv_cubic_flatten
    jmp .done

.do_v:
    cmp r14d, 4
    jl .done
    sub r14d, 4
    xor ebx, ebx
.v_ld:
    mov rdi, r15
    lea esi, [r14d + ebx]
    call _pv_op_num
    movsd [rsp + rbx * 8], xmm0
    inc ebx
    cmp ebx, 4
    jl .v_ld
    movsd xmm0, [rel g_pv_cur_x]
    movsd xmm1, [rel g_pv_cur_y]
    movsd xmm2, [rsp + 0]
    movsd xmm3, [rsp + 8]
    movsd xmm4, [rsp + 16]
    movsd xmm5, [rsp + 24]
    call _pv_cubic_flatten
    jmp .done

.do_y:
    cmp r14d, 4
    jl .done
    sub r14d, 4
    xor ebx, ebx
.y_ld:
    mov rdi, r15
    lea esi, [r14d + ebx]
    call _pv_op_num
    movsd [rsp + rbx * 8], xmm0
    inc ebx
    cmp ebx, 4
    jl .y_ld
    movsd xmm0, [rsp + 0]
    movsd xmm1, [rsp + 8]
    movsd xmm2, [rsp + 16]
    movsd xmm3, [rsp + 24]
    movsd xmm4, xmm2
    movsd xmm5, xmm3
    call _pv_cubic_flatten
    jmp .done

.do_h:
    call _pv_close_subpath
    jmp .done

.do_re:
    cmp r14d, 4
    jl .done
    sub r14d, 4
    mov rdi, r15
    mov esi, r14d
    call _pv_op_num
    movsd [rsp + 0], xmm0       ; x
    mov rdi, r15
    lea esi, [r14d + 1]
    call _pv_op_num
    movsd [rsp + 8], xmm0       ; y
    mov rdi, r15
    lea esi, [r14d + 2]
    call _pv_op_num
    addsd xmm0, [rsp + 0]
    movsd [rsp + 16], xmm0      ; x + w
    mov rdi, r15
    lea esi, [r14d + 3]
    call _pv_op_num
    addsd xmm0, [rsp + 8]
    movsd [rsp + 24], xmm0      ; y + h

    ; 4 closed edges
    movsd xmm0, [rsp + 0]
    movsd xmm1, [rsp + 8]
    movsd xmm2, [rsp + 16]
    movsd xmm3, [rsp + 8]
    call _pv_add_seg_user
    movsd xmm0, [rsp + 16]
    movsd xmm1, [rsp + 8]
    movsd xmm2, [rsp + 16]
    movsd xmm3, [rsp + 24]
    call _pv_add_seg_user
    movsd xmm0, [rsp + 16]
    movsd xmm1, [rsp + 24]
    movsd xmm2, [rsp + 0]
    movsd xmm3, [rsp + 24]
    call _pv_add_seg_user
    movsd xmm0, [rsp + 0]
    movsd xmm1, [rsp + 24]
    movsd xmm2, [rsp + 0]
    movsd xmm3, [rsp + 8]
    call _pv_add_seg_user

    mov rax, [rsp + 0]
    mov [rel g_pv_cur_x], rax
    mov [rel g_pv_sub_x], rax
    mov rax, [rsp + 8]
    mov [rel g_pv_cur_y], rax
    mov [rel g_pv_sub_y], rax
    mov dword [rel g_pv_has_cur], 1
    jmp .done

; --- Path Painting & Clipping Ops ---
.do_W:
    mov dword [rel g_pv_pending_clip], 1
    jmp .done

.do_n:
    call _pv_apply_pending_clip
    jmp .clear_path

.do_S:
    call _pv_stroke_path
    call _pv_apply_pending_clip
    jmp .clear_path

.do_s:
    call _pv_close_subpath
    call _pv_stroke_path
    call _pv_apply_pending_clip
    jmp .clear_path

.do_f:
    xor edi, edi
    call _pv_fill_path
    call _pv_apply_pending_clip
    jmp .clear_path

.do_fstar:
    mov edi, 1
    call _pv_fill_path
    call _pv_apply_pending_clip
    jmp .clear_path

.do_B:
    xor edi, edi
    call _pv_fill_path
    call _pv_stroke_path
    call _pv_apply_pending_clip
    jmp .clear_path

.do_Bstar:
    mov edi, 1
    call _pv_fill_path
    call _pv_stroke_path
    call _pv_apply_pending_clip
    jmp .clear_path

.do_b:
    call _pv_close_subpath
    xor edi, edi
    call _pv_fill_path
    call _pv_stroke_path
    call _pv_apply_pending_clip
    jmp .clear_path

.do_bstar:
    call _pv_close_subpath
    mov edi, 1
    call _pv_fill_path
    call _pv_stroke_path
    call _pv_apply_pending_clip
.clear_path:
    mov dword [rel g_pv_seg_cnt], 0
    mov dword [rel g_pv_has_cur], 0
    jmp .done

; --- Text Ops ---
.do_BT:
    mov dword [rel g_pv_in_text], 1
    ; Reset TM and TLM to identity [1 0 0 1 0 0]
    movsd xmm0, [rel pv_d1]
    pxor xmm1, xmm1
    movsd [rel g_pv_tm + 0], xmm0
    movsd [rel g_pv_tm + 8], xmm1
    movsd [rel g_pv_tm + 16], xmm1
    movsd [rel g_pv_tm + 24], xmm0
    movsd [rel g_pv_tm + 32], xmm1
    movsd [rel g_pv_tm + 40], xmm1
    movsd [rel g_pv_tlm + 0], xmm0
    movsd [rel g_pv_tlm + 8], xmm1
    movsd [rel g_pv_tlm + 16], xmm1
    movsd [rel g_pv_tlm + 24], xmm0
    movsd [rel g_pv_tlm + 32], xmm1
    movsd [rel g_pv_tlm + 40], xmm1
    jmp .done

.do_ET:
    mov dword [rel g_pv_in_text], 0
    jmp .done

.do_Tf:
    cmp r14d, 2
    jl .done
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    call _pv_cur_gs
    movsd [rax + GS_FONT_SIZE], xmm0
    ; Font name operand is at r14d - 2
    lea ecx, [r14d - 2]
    imul ecx, OP_SIZE
    cmp dword [r15 + rcx + OP_KIND], OPK_NAME
    jne .done
    mov rdi, [r15 + rcx + OP_VAL]
    mov rsi, [r15 + rcx + OP_LEN]
    call _pv_resolve_font_style
    mov ecx, eax
    call _pv_cur_gs
    mov [rax + GS_FONT_STYLE], ecx
    jmp .done

.do_TL:
    cmp r14d, 1
    jl .done
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    movsd [rel g_pv_tl], xmm0
    jmp .done

.do_TD:
    cmp r14d, 2
    jl .done
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    mulsd xmm0, [rel pv_dneg1]
    movsd [rel g_pv_tl], xmm0
    ; Fall through to Td!
.do_Td:
    cmp r14d, 2
    jl .done
    mov rdi, r15
    lea esi, [r14d - 2]
    call _pv_op_num
    movsd [rsp + 32], xmm0      ; tx
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    movsd [rsp + 40], xmm0      ; ty
    call .apply_td
    jmp .done

.do_Tstar:
    pxor xmm0, xmm0
    movsd [rsp + 32], xmm0
    movsd xmm0, [rel g_pv_tl]
    mulsd xmm0, [rel pv_dneg1]
    movsd [rsp + 40], xmm0
    call .apply_td
    jmp .done

.do_Tm:
    cmp r14d, 6
    jl .done
    sub r14d, 6
    xor ebx, ebx
.tm_ld:
    mov rdi, r15
    lea esi, [r14d + ebx]
    call _pv_op_num
    lea rax, [rel g_pv_tm]
    movsd [rax + rbx * 8], xmm0
    lea rax, [rel g_pv_tlm]
    movsd [rax + rbx * 8], xmm0
    inc ebx
    cmp ebx, 6
    jl .tm_ld
    jmp .done

.do_quote:
.do_dquote:
    pxor xmm0, xmm0
    movsd [rsp + 32], xmm0
    movsd xmm0, [rel g_pv_tl]
    mulsd xmm0, [rel pv_dneg1]
    movsd [rsp + 40], xmm0
    call .apply_td
    ; Fall through to Tj!
.do_Tj:
    cmp r14d, 1
    jl .done
    lea ecx, [r14d - 1]
    imul ecx, OP_SIZE
    mov eax, [r15 + rcx + OP_KIND]
    cmp eax, OPK_STR
    je .tj_lit
    cmp eax, OPK_HEX
    jne .done
    mov edx, 1
    jmp .tj_go
.tj_lit:
    xor edx, edx
.tj_go:
    mov rdi, [r15 + rcx + OP_VAL]
    mov rsi, [r15 + rcx + OP_LEN]
    call _pv_render_text_str
    jmp .done

.do_TJ:
    cmp r14d, 1
    jl .done
    lea ecx, [r14d - 1]
    imul ecx, OP_SIZE
    cmp dword [r15 + rcx + OP_KIND], OPK_ARR
    jne .done
    mov rbx, [r15 + rcx + OP_VAL]   ; arr_start (after '[')
    mov r13, rbx
    add r13, [r15 + rcx + OP_LEN]   ; arr_end (before ']')
.tj_arr_lp:
    mov rdi, rbx
    mov rsi, r13
    call _pv_skip_ws
    mov rbx, rax
    cmp rbx, r13
    jae .done
    movzx eax, byte [rbx]
    cmp al, '('
    je .tja_lit
    cmp al, '<'
    je .tja_hex
    ; Numeric kerning adjustment (in thousandths of text space unit)
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 56]
    call _pv_parse_num
    test eax, eax
    jz .tja_skip
    mov rbx, [rsp + 56]
    ; dx = (-adj / 1000.0) * font_size
    divsd xmm0, [rel pv_dneg1000]
    call _pv_cur_gs
    mulsd xmm0, [rax + GS_FONT_SIZE]
    addsd xmm0, [rel g_pv_tm + 32]
    movsd [rel g_pv_tm + 32], xmm0
    jmp .tj_arr_lp
.tja_lit:
    mov rdi, rbx
    mov rsi, r13
    call _pv_skip_lit_str
    mov [rsp + 64], rax         ; after ')'
    lea rdi, [rbx + 1]
    mov rsi, rax
    sub rsi, rdi
    test rsi, rsi
    jle .tja_adv
    dec rsi
    xor edx, edx
    call _pv_render_text_str
.tja_adv:
    mov rbx, [rsp + 64]
    jmp .tj_arr_lp
.tja_hex:
    inc rbx
    mov rdi, rbx
.tja_hscan:
    cmp rbx, r13
    jae .done
    cmp byte [rbx], '>'
    je .tja_hgo
    inc rbx
    jmp .tja_hscan
.tja_hgo:
    mov rsi, rbx
    sub rsi, rdi
    inc rbx
    mov [rsp + 64], rbx
    mov edx, 1
    call _pv_render_text_str
    mov rbx, [rsp + 64]
    jmp .tj_arr_lp
.tja_skip:
    inc rbx
    jmp .tj_arr_lp

.do_Do:
    cmp r14d, 1
    jl .done
    lea ecx, [r14d - 1]
    imul ecx, OP_SIZE
    cmp dword [r15 + rcx + OP_KIND], OPK_NAME
    jne .done
    mov rdi, [r15 + rcx + OP_VAL]
    mov rsi, [r15 + rcx + OP_LEN]
    call _pv_render_xobject
    jmp .done

.done:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Local helper: pack top 3 numeric operands -> eax = 0xFFRRGGBB
.pack_rgb3:
    mov rdi, r15
    lea esi, [r14d - 3]
    call _pv_op_num
    call _pv_clamp255
    shl eax, 16
    or eax, 0xFF000000
    push rax
    mov rdi, r15
    lea esi, [r14d - 2]
    call _pv_op_num
    call _pv_clamp255
    shl eax, 8
    or [rsp], rax
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num
    call _pv_clamp255
    pop rcx
    or eax, ecx
    ret

; Local helper: pack top 4 numeric operands CMYK -> eax = 0xFFRRGGBB
.pack_cmyk4:
    sub rsp, 16
    mov rdi, r15
    lea esi, [r14d - 1]
    call _pv_op_num             ; K
    movsd xmm1, [rel pv_d1]
    subsd xmm1, xmm0            ; 1 - K
    movsd [rsp], xmm1

    mov rdi, r15
    lea esi, [r14d - 4]
    call _pv_op_num             ; C
    movsd xmm1, [rel pv_d1]
    subsd xmm1, xmm0
    mulsd xmm1, [rsp]
    movsd xmm0, xmm1
    call _pv_clamp255
    shl eax, 16
    or eax, 0xFF000000
    mov [rsp + 8], eax

    mov rdi, r15
    lea esi, [r14d - 3]
    call _pv_op_num             ; M
    movsd xmm1, [rel pv_d1]
    subsd xmm1, xmm0
    mulsd xmm1, [rsp]
    movsd xmm0, xmm1
    call _pv_clamp255
    shl eax, 8
    or [rsp + 8], eax

    mov rdi, r15
    lea esi, [r14d - 2]
    call _pv_op_num             ; Y
    movsd xmm1, [rel pv_d1]
    subsd xmm1, xmm0
    mulsd xmm1, [rsp]
    movsd xmm0, xmm1
    call _pv_clamp255
    or eax, [rsp + 8]
    add rsp, 16
    ret

; Local helper: apply Td with tx=[rsp+8+32], ty=[rsp+8+40]
.apply_td:
    movsd xmm0, [rel pv_d1]
    pxor xmm1, xmm1
    movsd [rsp + 8 + 0], xmm0
    movsd [rsp + 8 + 8], xmm1
    movsd [rsp + 8 + 16], xmm1
    movsd [rsp + 8 + 24], xmm0
    lea rdi, [rsp + 8]
    lea rsi, [rel g_pv_tlm]
    lea rdx, [rel g_pv_tlm]
    call _pv_mat_mul
    lea rdi, [rel g_pv_tm]
    lea rsi, [rel g_pv_tlm]
    mov edx, 48
    jmp mem_copy

; _pv_exec_stream(rdi=stream_ptr, rsi=stream_len)
; Tokenizes a PDF content stream and dispatches operators.
_pv_exec_stream:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24

    mov rbx, rdi                ; cur
    lea r12, [rdi + rsi]        ; end
    mov r13, [rel g_pv_scratch]
    add r13, PVS_OPSTACK        ; op_base
    xor r14d, r14d              ; op_cnt = 0

.tok_lp:
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_ws
    mov rbx, rax
    cmp rbx, r12
    jae .done

    movzx eax, byte [rbx]

    ; Literal string (...)
    cmp al, '('
    jne .chk_lt
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_lit_str
    mov r15, rax                ; after ')'
    cmp r14d, PDFV_MAX_OPS
    jge .adv_lit
    imul ecx, r14d, OP_SIZE
    mov dword [r13 + rcx + OP_KIND], OPK_STR
    lea rdx, [rbx + 1]
    mov [r13 + rcx + OP_VAL], rdx
    mov rax, r15
    sub rax, rdx
    test rax, rax
    jle .lit_z
    dec rax
.lit_z:
    mov [r13 + rcx + OP_LEN], rax
    inc r14d
.adv_lit:
    mov rbx, r15
    jmp .tok_lp

.chk_lt:
    cmp al, '<'
    jne .chk_arr
    lea rcx, [rbx + 1]
    cmp rcx, r12
    jae .done
    cmp byte [rcx], '<'
    jne .hex_str
    ; Inline dictionary << ... >>: skip
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_value
    mov rbx, rax
    jmp .tok_lp
.hex_str:
    inc rbx
    mov r15, rbx
.hs_lp:
    cmp rbx, r12
    jae .done
    cmp byte [rbx], '>'
    je .hs_done
    inc rbx
    jmp .hs_lp
.hs_done:
    cmp r14d, PDFV_MAX_OPS
    jge .hs_adv
    imul ecx, r14d, OP_SIZE
    mov dword [r13 + rcx + OP_KIND], OPK_HEX
    mov [r13 + rcx + OP_VAL], r15
    mov rax, rbx
    sub rax, r15
    mov [r13 + rcx + OP_LEN], rax
    inc r14d
.hs_adv:
    inc rbx
    jmp .tok_lp

.chk_arr:
    cmp al, '['
    jne .chk_name
    mov rdi, rbx
    mov rsi, r12
    call _pv_skip_value
    mov r15, rax                ; after ']'
    cmp r14d, PDFV_MAX_OPS
    jge .arr_adv
    imul ecx, r14d, OP_SIZE
    mov dword [r13 + rcx + OP_KIND], OPK_ARR
    lea rdx, [rbx + 1]
    mov [r13 + rcx + OP_VAL], rdx
    mov rax, r15
    sub rax, rdx
    test rax, rax
    jle .arr_z
    dec rax
.arr_z:
    mov [r13 + rcx + OP_LEN], rax
    inc r14d
.arr_adv:
    mov rbx, r15
    jmp .tok_lp

.chk_name:
    cmp al, '/'
    jne .chk_num
    inc rbx
    mov r15, rbx
.nm_lp:
    cmp rbx, r12
    jae .nm_done
    movzx edi, byte [rbx]
    call _pv_is_delim
    test eax, eax
    jnz .nm_done
    inc rbx
    jmp .nm_lp
.nm_done:
    cmp r14d, PDFV_MAX_OPS
    jge .tok_lp
    imul ecx, r14d, OP_SIZE
    mov dword [r13 + rcx + OP_KIND], OPK_NAME
    mov [r13 + rcx + OP_VAL], r15
    mov rax, rbx
    sub rax, r15
    mov [r13 + rcx + OP_LEN], rax
    inc r14d
    jmp .tok_lp

.chk_num:
    ; Number starts with digit, '+', '-', or '.'
    cmp al, '-'
    je .is_num
    cmp al, '+'
    je .is_num
    cmp al, '.'
    je .is_num
    cmp al, '0'
    jb .is_op
    cmp al, '9'
    ja .is_op
.is_num:
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rsp]
    call _pv_parse_num
    test eax, eax
    jz .is_op
    cmp r14d, PDFV_MAX_OPS
    jge .num_adv
    imul ecx, r14d, OP_SIZE
    mov dword [r13 + rcx + OP_KIND], OPK_NUM
    movsd [r13 + rcx + OP_VAL], xmm0
    mov qword [r13 + rcx + OP_LEN], 0
    inc r14d
.num_adv:
    mov rbx, [rsp]
    jmp .tok_lp

.is_op:
    ; Operator token (or stray delimiter)
    mov r15, rbx
    movzx edi, byte [rbx]
    call _pv_is_delim
    test eax, eax
    jz .op_lp
    inc rbx
    jmp .tok_lp
.op_lp:
    cmp rbx, r12
    jae .op_done
    movzx edi, byte [rbx]
    call _pv_is_delim
    test eax, eax
    jnz .op_done
    inc rbx
    jmp .op_lp
.op_done:
    mov rdi, r15
    mov rsi, rbx
    sub rsi, r15
    mov edx, r14d
    call _pv_exec_op
    xor r14d, r14d              ; clear operand stack after operator
    jmp .tok_lp

.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; _pv_exec_content_obj(edi=obj_num)
_pv_exec_content_obj:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 32

    lea rsi, [rsp + 0]          ; obj_end
    call _pv_resolve_obj
    test rax, rax
    jz .done
    mov r12, rax                ; dict_start
    mov rdi, r12
    mov rsi, [rsp + 0]
    call _pv_skip_value
    mov rbx, rax                ; dict_end

    mov rdi, r12
    mov rsi, rbx
    mov rdx, [rsp + 0]
    lea rcx, [rsp + 8]          ; slen
    lea r8, [rsp + 16]          ; scap
    call _pv_decode_stream
    test rax, rax
    jz .done
    mov [rsp + 24], rax

    mov rdi, rax
    mov rsi, [rsp + 8]
    call _pv_exec_stream

    mov rdi, [rsp + 24]
    mov rsi, [rsp + 16]
    test rsi, rsi
    jz .done
    call mem_free_pages

.done:
    add rsp, 32
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Section 10: Sleek Dark PDF Viewer Toolbar & Public C-ABI API
; ============================================================================

; ----------------------------------------------------------------------------
; pdf_view_is_pdf(rdi=data_ptr, rsi=data_len) -> eax (1 if %PDF- in first 1024B)
; ----------------------------------------------------------------------------
pdf_view_is_pdf:
    test rdi, rdi
    jz .no
    cmp rsi, 5
    jb .no
    cmp rsi, 1024
    jbe .len_ok
    mov rsi, 1024
.len_ok:
    sub rsi, 5
    xor rcx, rcx
.lp:
    cmp rcx, rsi
    ja .no
    cmp dword [rdi + rcx], '%PDF'
    jne .next
    cmp byte [rdi + rcx + 4], '-'
    je .yes
.next:
    inc rcx
    jmp .lp
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; pdf_view_close() -> void
; Frees all PDF viewer mmap buffers cleanly.
; ----------------------------------------------------------------------------
pdf_view_close:
    push rbx
    mov rdi, [rel g_pv_pdf_ptr]
    mov rsi, [rel g_pv_pdf_cap]
    test rdi, rdi
    jz .f_xref
    call mem_free_pages
    mov qword [rel g_pv_pdf_ptr], 0
    mov qword [rel g_pv_pdf_len], 0
    mov qword [rel g_pv_pdf_cap], 0
.f_xref:
    mov rdi, [rel g_pv_xref_ptr]
    mov rsi, [rel g_pv_xref_cap]
    test rdi, rdi
    jz .f_scr
    call mem_free_pages
    mov qword [rel g_pv_xref_ptr], 0
    mov qword [rel g_pv_xref_cap], 0
.f_scr:
    mov rdi, [rel g_pv_scratch]
    mov rsi, [rel g_pv_scratch_cap]
    test rdi, rdi
    jz .f_ostm
    call mem_free_pages
    mov qword [rel g_pv_scratch], 0
    mov qword [rel g_pv_scratch_cap], 0
.f_ostm:
    mov rdi, [rel g_pv_ostm_ptr]
    mov rsi, [rel g_pv_ostm_cap]
    test rdi, rdi
    jz .reset
    call mem_free_pages
    mov qword [rel g_pv_ostm_ptr], 0
    mov qword [rel g_pv_ostm_len], 0
    mov qword [rel g_pv_ostm_cap], 0
.reset:
    xor eax, eax
    mov [rel g_pv_active], eax
    mov [rel g_pv_cur_page], eax
    mov [rel g_pv_page_count], eax
    mov [rel g_pv_drawn_ops], eax
    mov [rel g_pv_drawn_imgs], eax
    mov [rel g_pv_ostm_num], eax
    mov dword [rel g_pv_zoom_pct], 100
    pop rbx
    ret

; ----------------------------------------------------------------------------
; pdf_view_load(rdi=data_ptr, rsi=data_len, rdx=title_ptr, ecx=title_len) -> eax
; Returns 0 ok, -1 err. Parses PDF & prepares page 0 at 100% zoom.
; ----------------------------------------------------------------------------
pdf_view_load:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88

    mov r12, rdi                ; data_ptr
    mov r13, rsi                ; data_len
    mov r14, rdx                ; title_ptr
    mov r15d, ecx               ; title_len

    call pdf_view_close

    mov rdi, r12
    mov rsi, r13
    call pdf_view_is_pdf
    test eax, eax
    jz .fail

    ; Copy title (or default "Document.pdf")
    test r14, r14
    jz .def_title
    test r15d, r15d
    jle .def_title
    cmp r15d, 120
    jle .tlen_ok
    mov r15d, 120
.tlen_ok:
    lea rdi, [rel g_pv_title]
    mov rsi, r14
    mov edx, r15d
    call mem_copy
    lea rdi, [rel g_pv_title]
    mov byte [rdi + r15], 0
    mov [rel g_pv_title_len], r15d
    jmp .alloc_bufs
.def_title:
    lea rdi, [rel g_pv_title]
    lea rsi, [rel s_def_title]
    mov edx, 13
    call mem_copy
    mov dword [rel g_pv_title_len], 12

.alloc_bufs:
    ; Allocate owned copy of PDF bytes
    lea rdi, [r13 + 4096]
    and rdi, ~4095
    mov [rel g_pv_pdf_cap], rdi
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rel g_pv_pdf_ptr], rax
    mov [rel g_pv_pdf_len], r13
    mov rdi, rax
    mov rsi, r12
    mov rdx, r13
    call mem_copy

    ; Allocate xref table (128 KB, zeroed by mmap)
    mov rdi, PDFV_XREF_ALLOC
    mov [rel g_pv_xref_cap], rdi
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rel g_pv_xref_ptr], rax

    ; Allocate scratch buffer (512 KB)
    mov rdi, PDFV_SCRATCH_SIZE
    mov [rel g_pv_scratch_cap], rdi
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rel g_pv_scratch], rax

    ; --- Parse startxref -> xref chain ---
    mov dword [rsp + 0], 0      ; root_obj = 0
    mov r12, [rel g_pv_pdf_ptr]
    mov r13, r12
    add r13, [rel g_pv_pdf_len] ; pdf_end

    ; Search backwards in last 2048 bytes for "startxref"
    mov rbx, r13
    sub rbx, 2048
    cmp rbx, r12
    jae .sxref_go
    mov rbx, r12
.sxref_go:
    ; Find LAST occurrence of "startxref"
    xor r14, r14                ; last_found = 0
.sxref_lp:
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rel s_startxref]
    mov ecx, 9
    call _pv_find_substr
    test rax, rax
    jz .sxref_done
    mov r14, rax
    lea rbx, [rax + 9]
    jmp .sxref_lp
.sxref_done:
    test r14, r14
    jz .do_linear

    lea rdi, [r14 + 9]
    mov rsi, r13
    xor edx, edx
    call _pv_parse_int
    test ecx, ecx
    jz .do_linear

    ; Follow xref -> /Prev chain (up to 16 hops)
    mov r15d, 16
.xref_chain:
    test rax, rax
    js .after_xref
    cmp rax, [rel g_pv_pdf_len]
    jae .after_xref
    mov rdi, rax
    lea rsi, [rsp + 0]          ; &root_obj
    lea rdx, [rsp + 8]          ; &prev_off
    call _pv_parse_xref_at
    test eax, eax
    jnz .after_xref
    mov rax, [rsp + 8]
    dec r15d
    jnz .xref_chain

.after_xref:
    cmp dword [rsp + 0], 0
    jne .have_root
.do_linear:
    lea rdi, [rsp + 0]
    call _pv_linear_scan
    cmp dword [rsp + 0], 0
    je .fail

.have_root:
    ; Ensure catalog object is resolvable; if not, run linear scan to fill gaps
    mov edi, [rsp + 0]
    lea rsi, [rsp + 16]
    call _pv_resolve_obj
    test rax, rax
    jnz .got_cat
    lea rdi, [rsp + 0]
    call _pv_linear_scan
    mov edi, [rsp + 0]
    lea rsi, [rsp + 16]
    call _pv_resolve_obj
    test rax, rax
    jz .fail

.got_cat:
    mov r12, rax                ; catalog dict_start
    mov r13, [rsp + 16]         ; catalog obj_end
    mov rdi, r12
    mov rsi, r13
    call _pv_skip_value
    mov r13, rax                ; catalog dict_end

    ; Find /Pages in Catalog
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel k_Pages]
    call _pv_dict_find
    test rax, rax
    jz .fail
    mov rdi, rax
    mov rsi, rdx
    call _pv_check_ref
    test eax, eax
    jz .fail

    ; Default MediaBox [0, 0, 612, 792] at [rsp+24..55]
    pxor xmm0, xmm0
    movsd [rsp + 24], xmm0
    movsd [rsp + 32], xmm0
    movsd xmm0, [rel pv_d612]
    movsd [rsp + 40], xmm0
    movsd xmm0, [rel pv_d792]
    movsd [rsp + 48], xmm0

    ; Collect pages recursively!
    mov edi, eax                ; pages_obj_num
    lea rsi, [rsp + 24]         ; default MediaBox
    xor edx, edx                ; inh_res_ptr
    xor ecx, ecx                ; inh_res_len
    xor r8d, r8d                ; inh_res_obj
    xor r9d, r9d                ; depth = 0
    call _pv_collect_pages

    ; If 0 pages found (e.g. broken xref for pages), try linear scan + retry once!
    cmp dword [rel g_pv_page_count], 0
    jg .loaded_ok
    lea rdi, [rsp + 0]
    call _pv_linear_scan
    ; Re-find /Pages
    mov edi, [rsp + 0]
    lea rsi, [rsp + 16]
    call _pv_resolve_obj
    test rax, rax
    jz .fail
    mov r12, rax
    mov rdi, r12
    mov rsi, [rsp + 16]
    call _pv_skip_value
    mov rdi, r12
    mov rsi, rax
    lea rdx, [rel k_Pages]
    call _pv_dict_find
    test rax, rax
    jz .fail
    mov rdi, rax
    mov rsi, rdx
    call _pv_check_ref
    test eax, eax
    jz .fail
    mov edi, eax
    lea rsi, [rsp + 24]
    xor edx, edx
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call _pv_collect_pages
    cmp dword [rel g_pv_page_count], 0
    jle .fail

.loaded_ok:
    mov dword [rel g_pv_active], 1
    mov dword [rel g_pv_cur_page], 0
    mov dword [rel g_pv_zoom_pct], 100
    mov dword [rel g_pv_drawn_ops], 0
    mov dword [rel g_pv_drawn_imgs], 0
    xor eax, eax
    jmp .ret

.fail:
    call pdf_view_close
    mov eax, -1
.ret:
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; pdf_view_paint_toolbar(rdi=fb_ptr, esi=vp_y0) -> void
; Paints sleek 36px dark PDF viewer toolbar (#161b22 bg, #30363d bottom border):
;   Left:   [PDF] badge + filename/title
;   Center: [< Prev] [Page X / N] [Next >]
;   Right:  [-] [100%] [+]
; ----------------------------------------------------------------------------
pdf_view_paint_toolbar:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88

    mov rbx, rdi                ; fb
    mov r12d, esi               ; vp_y0
    mov r13d, [rbx + FB_WIDTH]  ; win_w
    mov r14d, r13d
    shr r14d, 1                 ; cx = win_w / 2

    ; Clip to toolbar band
    mov rdi, rbx
    xor esi, esi
    mov edx, r12d
    mov ecx, r13d
    mov r8d, PDFV_TOOLBAR_H
    call fb_set_clip

    ; Toolbar background #161b22
    mov rdi, rbx
    xor esi, esi
    mov edx, r12d
    mov ecx, r13d
    mov r8d, PDFV_TOOLBAR_H
    mov r9d, 0xFF161B22
    call fb_fill_rect

    ; Bottom 1px border #30363d
    mov rdi, rbx
    xor esi, esi
    lea edx, [r12d + PDFV_TOOLBAR_H - 1]
    mov ecx, r13d
    mov r8d, 1
    mov r9d, 0xFF30363D
    call fb_fill_rect

    ; --- Left: red [PDF] pill + title ---
    mov rdi, rbx
    mov esi, 12
    lea edx, [r12d + 8]
    mov ecx, 36
    mov r8d, 20
    mov r9d, 0xFFDA3633
    call fb_fill_rounded_rect

    mov rdi, rbx
    mov esi, 18
    lea edx, [r12d + 11]
    lea rcx, [rel s_tb_pdf]
    mov r8d, 3
    mov r9d, 0xFFFFFFFF
    sub rsp, 16
    mov qword [rsp + 0], 11
    mov qword [rsp + 8], 1      ; bold
    call fb_draw_text_styled
    add rsp, 16

    mov rdi, rbx
    mov esi, 56
    lea edx, [r12d + 10]
    lea rcx, [rel g_pv_title]
    mov r8d, [rel g_pv_title_len]
    mov r9d, 0xFFE6EDF3
    sub rsp, 16
    mov qword [rsp + 0], 13
    mov qword [rsp + 8], 0
    call fb_draw_text_styled
    add rsp, 16

    ; --- Center: [< Prev] [Page X / N] [Next >] ---
    ; < Prev button: x = cx - 122, w = 68, h = 24, y = vp_y0 + 6
    mov rdi, rbx
    lea esi, [r14d - 122]
    lea edx, [r12d + 6]
    mov ecx, 68
    mov r8d, 24
    mov r9d, 0xFF21262D
    call fb_fill_rounded_rect
    mov rdi, rbx
    lea esi, [r14d - 122]
    lea edx, [r12d + 6]
    mov ecx, 68
    mov r8d, 24
    mov r9d, 0xFF30363D
    call fb_draw_rect_outline
    mov r9d, 0xFFE6EDF3
    cmp dword [rel g_pv_cur_page], 0
    jg .prev_col_ok
    mov r9d, 0xFF6E7681
.prev_col_ok:
    mov rdi, rbx
    lea esi, [r14d - 110]
    lea edx, [r12d + 11]
    lea rcx, [rel s_tb_prev]
    mov r8d, 6
    sub rsp, 16
    mov qword [rsp + 0], 12
    mov qword [rsp + 8], 1
    call fb_draw_text_styled
    add rsp, 16

    ; Page X / N badge: x = cx - 50, w = 100, h = 24, y = vp_y0 + 6
    mov rdi, rbx
    lea esi, [r14d - 50]
    lea edx, [r12d + 6]
    mov ecx, 100
    mov r8d, 24
    mov r9d, 0xFF0D1117
    call fb_fill_rounded_rect
    mov rdi, rbx
    lea esi, [r14d - 50]
    lea edx, [r12d + 6]
    mov ecx, 100
    mov r8d, 24
    mov r9d, 0xFF30363D
    call fb_draw_rect_outline

    ; Format "Page X / N" into [rsp..rsp+63]
    mov rdi, rsp
    lea rsi, [rel s_tb_page]
    mov edx, 5
    call mem_copy
    mov r15d, 5
    mov edi, [rel g_pv_cur_page]
    inc edi
    lea rsi, [rsp + r15]
    call u64_to_dec
    add r15d, eax
    lea rdi, [rsp + r15]
    lea rsi, [rel s_tb_slash]
    mov edx, 3
    call mem_copy
    add r15d, 3
    mov edi, [rel g_pv_page_count]
    lea rsi, [rsp + r15]
    call u64_to_dec
    add r15d, eax

    ; Center text inside 100px badge
    mov rdi, rsp
    mov esi, r15d
    mov edx, 12
    xor ecx, ecx
    call fb_measure_text_styled
    mov ecx, 100
    sub ecx, eax
    sar ecx, 1
    lea esi, [r14d - 50]
    add esi, ecx
    mov rdi, rbx
    lea edx, [r12d + 11]
    mov rcx, rsp
    mov r8d, r15d
    mov r9d, 0xFFC9D1D9
    sub rsp, 16
    mov qword [rsp + 0], 12
    mov qword [rsp + 8], 0
    call fb_draw_text_styled
    add rsp, 16

    ; Next > button: x = cx + 54, w = 68, h = 24, y = vp_y0 + 6
    mov rdi, rbx
    lea esi, [r14d + 54]
    lea edx, [r12d + 6]
    mov ecx, 68
    mov r8d, 24
    mov r9d, 0xFF21262D
    call fb_fill_rounded_rect
    mov rdi, rbx
    lea esi, [r14d + 54]
    lea edx, [r12d + 6]
    mov ecx, 68
    mov r8d, 24
    mov r9d, 0xFF30363D
    call fb_draw_rect_outline
    mov r9d, 0xFFE6EDF3
    mov eax, [rel g_pv_cur_page]
    inc eax
    cmp eax, [rel g_pv_page_count]
    jl .next_col_ok
    mov r9d, 0xFF6E7681
.next_col_ok:
    mov rdi, rbx
    lea esi, [r14d + 66]
    lea edx, [r12d + 11]
    lea rcx, [rel s_tb_next]
    mov r8d, 6
    sub rsp, 16
    mov qword [rsp + 0], 12
    mov qword [rsp + 8], 1
    call fb_draw_text_styled
    add rsp, 16

    ; --- Right: [-] [100%] [+] ---
    ; '-' button: x = win_w - 126, w = 28, h = 24
    mov rdi, rbx
    lea esi, [r13d - 126]
    lea edx, [r12d + 6]
    mov ecx, 28
    mov r8d, 24
    mov r9d, 0xFF21262D
    call fb_fill_rounded_rect
    mov rdi, rbx
    lea esi, [r13d - 126]
    lea edx, [r12d + 6]
    mov ecx, 28
    mov r8d, 24
    mov r9d, 0xFF30363D
    call fb_draw_rect_outline
    mov rdi, rbx
    lea esi, [r13d - 115]
    lea edx, [r12d + 10]
    lea rcx, [rel s_tb_minus]
    mov r8d, 1
    mov r9d, 0xFFE6EDF3
    sub rsp, 16
    mov qword [rsp + 0], 14
    mov qword [rsp + 8], 1
    call fb_draw_text_styled
    add rsp, 16

    ; Zoom % badge: x = win_w - 94, w = 54, h = 24
    mov rdi, rbx
    lea esi, [r13d - 94]
    lea edx, [r12d + 6]
    mov ecx, 54
    mov r8d, 24
    mov r9d, 0xFF0D1117
    call fb_fill_rounded_rect
    mov rdi, rbx
    lea esi, [r13d - 94]
    lea edx, [r12d + 6]
    mov ecx, 54
    mov r8d, 24
    mov r9d, 0xFF30363D
    call fb_draw_rect_outline

    mov edi, [rel g_pv_zoom_pct]
    mov rsi, rsp
    call u64_to_dec
    mov r15d, eax
    mov byte [rsp + r15], '%'
    inc r15d
    mov rdi, rsp
    mov esi, r15d
    mov edx, 12
    xor ecx, ecx
    call fb_measure_text_styled
    mov ecx, 54
    sub ecx, eax
    sar ecx, 1
    lea esi, [r13d - 94]
    add esi, ecx
    mov rdi, rbx
    lea edx, [r12d + 11]
    mov rcx, rsp
    mov r8d, r15d
    mov r9d, 0xFF58A6FF
    sub rsp, 16
    mov qword [rsp + 0], 12
    mov qword [rsp + 8], 1
    call fb_draw_text_styled
    add rsp, 16

    ; '+' button: x = win_w - 36, w = 28, h = 24
    mov rdi, rbx
    lea esi, [r13d - 36]
    lea edx, [r12d + 6]
    mov ecx, 28
    mov r8d, 24
    mov r9d, 0xFF21262D
    call fb_fill_rounded_rect
    mov rdi, rbx
    lea esi, [r13d - 36]
    lea edx, [r12d + 6]
    mov ecx, 28
    mov r8d, 24
    mov r9d, 0xFF30363D
    call fb_draw_rect_outline
    mov rdi, rbx
    lea esi, [r13d - 26]
    lea edx, [r12d + 10]
    lea rcx, [rel s_tb_plus]
    mov r8d, 1
    mov r9d, 0xFFE6EDF3
    sub rsp, 16
    mov qword [rsp + 0], 14
    mov qword [rsp + 8], 1
    call fb_draw_text_styled
    add rsp, 16

    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; pdf_view_render_page(rdi=fb_ptr, esi=vp_y0, edx=vp_h, ecx=scroll_y) -> eax
; Paints dark desk (#21262d) + shadowed white PDF page + rendered content + toolbar.
; Returns total scrollable content height in px.
; ----------------------------------------------------------------------------
pdf_view_render_page:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104

    test rdi, rdi
    jz .ret_zero
    cmp dword [rel g_pv_active], 0
    je .ret_zero
    cmp dword [rel g_pv_page_count], 0
    jle .ret_zero

    mov rbx, rdi                ; fb
    mov [rel g_pv_fb], rbx
    mov r12d, esi               ; vp_y0
    mov r13d, edx               ; vp_h
    mov r14d, ecx               ; scroll_y
    mov [rsp + 0], r12d
    mov [rsp + 4], r13d
    mov [rsp + 8], r14d

    ; Clip to viewport and paint dark desk background #21262d
    mov rdi, rbx
    xor esi, esi
    mov edx, r12d
    mov ecx, [rbx + FB_WIDTH]
    mov r8d, r13d
    call fb_set_clip

    mov rdi, rbx
    xor esi, esi
    mov edx, r12d
    mov ecx, [rbx + FB_WIDTH]
    mov r8d, r13d
    mov r9d, 0xFF21262D
    call fb_fill_rect

    ; Look up current PageEntry
    mov eax, [rel g_pv_cur_page]
    cmp eax, [rel g_pv_page_count]
    jl .pg_idx_ok
    xor eax, eax
    mov [rel g_pv_cur_page], eax
.pg_idx_ok:
    shl rax, 6                  ; * PG_SIZE (64)
    lea r15, [rel g_pv_pages]
    add r15, rax                ; r15 = PageEntry*
    mov [rsp + 16], r15

    ; Compute scale = (zoom_pct / 100.0) * (96.0 / 72.0)
    cvtsi2sd xmm0, dword [rel g_pv_zoom_pct]
    divsd xmm0, [rel pv_d100]
    mulsd xmm0, [rel pv_d96_72]
    movsd [rsp + 24], xmm0      ; scale

    ; page_w_pt = mb_x1 - mb_x0, page_h_pt = mb_y1 - mb_y0
    movsd xmm1, [r15 + PG_MB_X1]
    subsd xmm1, [r15 + PG_MB_X0]
    ucomisd xmm1, [rel pv_d1]
    jae .pw_ok
    movsd xmm1, [rel pv_d612]
.pw_ok:
    movsd xmm2, [r15 + PG_MB_Y1]
    subsd xmm2, [r15 + PG_MB_Y0]
    ucomisd xmm2, [rel pv_d1]
    jae .ph_ok
    movsd xmm2, [rel pv_d792]
.ph_ok:
    mulsd xmm1, xmm0
    addsd xmm1, [rel pv_dhalf]
    cvttsd2si eax, xmm1         ; page_w_px
    cmp eax, 16
    jge .pwx_min
    mov eax, 16
.pwx_min:
    cmp eax, 8192
    jle .pwx_max
    mov eax, 8192
.pwx_max:
    mov [rsp + 32], eax         ; page_w_px

    mulsd xmm2, xmm0
    addsd xmm2, [rel pv_dhalf]
    cvttsd2si ecx, xmm2         ; page_h_px
    cmp ecx, 16
    jge .phx_min
    mov ecx, 16
.phx_min:
    cmp ecx, 8192
    jle .phx_max
    mov ecx, 8192
.phx_max:
    mov [rsp + 36], ecx         ; page_h_px

    ; Center page horizontally in framebuffer
    mov edx, [rbx + FB_WIDTH]
    sub edx, eax
    sar edx, 1
    cmp edx, 16
    jge .px_ok
    mov edx, 16
.px_ok:
    mov [rsp + 40], edx         ; page_x

    ; page_y = vp_y0 + PDFV_TOOLBAR_H + PDFV_PAGE_TOP_PAD - scroll_y
    mov eax, r12d
    add eax, PDFV_TOOLBAR_H + PDFV_PAGE_TOP_PAD
    sub eax, r14d
    mov [rsp + 44], eax         ; page_y

    ; Total scrollable content height
    mov eax, [rsp + 36]
    add eax, PDFV_TOOLBAR_H + PDFV_PAGE_TOP_PAD + PDFV_PAGE_BOT_PAD
    mov [rsp + 48], eax         ; total_content_h

    ; Clip to content area below toolbar
    mov edx, r12d
    add edx, PDFV_TOOLBAR_H
    mov r8d, r13d
    sub r8d, PDFV_TOOLBAR_H
    test r8d, r8d
    jle .paint_tb

    mov rdi, rbx
    xor esi, esi
    mov ecx, [rbx + FB_WIDTH]
    call fb_set_clip

    ; Soft drop shadow behind white PDF page sheet
    mov rdi, rbx
    mov esi, [rsp + 40]
    mov edx, [rsp + 44]
    mov ecx, [rsp + 32]
    mov r8d, [rsp + 36]
    xor r9d, r9d                ; sx = 0
    sub rsp, 48
    mov qword [rsp + 0], 4      ; sy = 4
    mov qword [rsp + 8], 14     ; blur = 14
    mov qword [rsp + 16], 0     ; spread = 0
    mov qword [rsp + 24], 0x55000000 ; col
    mov qword [rsp + 32], 2     ; radius = 2
    call fb_draw_box_shadow
    add rsp, 48

    ; White page sheet + subtle border
    mov rdi, rbx
    mov esi, [rsp + 40]
    mov edx, [rsp + 44]
    mov ecx, [rsp + 32]
    mov r8d, [rsp + 36]
    mov r9d, 0xFFFFFFFF
    call fb_fill_rect

    mov rdi, rbx
    mov esi, [rsp + 40]
    mov edx, [rsp + 44]
    mov ecx, [rsp + 32]
    mov r8d, [rsp + 36]
    mov r9d, 0xFF30363D
    call fb_draw_rect_outline

    ; Compute page clip rect intersected with viewport content area
    mov eax, [rsp + 40]         ; cx0 = max(0, page_x)
    test eax, eax
    jns .cx0_ok
    xor eax, eax
.cx0_ok:
    mov ecx, [rsp + 40]
    add ecx, [rsp + 32]         ; cx1 = min(fb_w, page_x + page_w_px)
    cmp ecx, [rbx + FB_WIDTH]
    jle .cx1_ok
    mov ecx, [rbx + FB_WIDTH]
.cx1_ok:
    mov edx, [rsp + 44]         ; cy0 = max(vp_y0 + 36, page_y)
    mov esi, r12d
    add esi, PDFV_TOOLBAR_H
    cmp edx, esi
    cmovl edx, esi
    mov r8d, [rsp + 44]
    add r8d, [rsp + 36]         ; cy1 = min(vp_y0 + vp_h, page_y + page_h_px)
    mov esi, r12d
    add esi, r13d
    cmp r8d, esi
    cmovg r8d, esi
    cmp r8d, [rbx + FB_HEIGHT]
    cmovg r8d, [rbx + FB_HEIGHT]

    mov [rel g_pv_vp_x0], eax
    mov [rel g_pv_vp_y0], edx
    mov [rel g_pv_vp_x1], ecx
    mov [rel g_pv_vp_y1], r8d

    cmp eax, ecx
    jge .paint_tb
    cmp edx, r8d
    jge .paint_tb

    mov rdi, rbx
    mov esi, eax
    ; edx = cy0
    sub ecx, eax
    sub r8d, edx
    call fb_set_clip

    ; Initialize Graphics State #0
    mov dword [rel g_pv_gdepth], 0
    mov dword [rel g_pv_seg_cnt], 0
    mov dword [rel g_pv_has_cur], 0
    mov dword [rel g_pv_pending_clip], 0
    mov dword [rel g_pv_in_text], 0
    mov dword [rel g_pv_form_depth], 0
    mov dword [rel g_pv_drawn_ops], 0
    mov dword [rel g_pv_drawn_imgs], 0
    pxor xmm0, xmm0
    movsd [rel g_pv_tl], xmm0

    call _pv_cur_gs             ; rax = gs0
    movsd xmm0, [rsp + 24]      ; scale
    movsd [rax + GS_A], xmm0
    pxor xmm1, xmm1
    movsd [rax + GS_B], xmm1
    movsd [rax + GS_C], xmm1
    movsd xmm2, xmm0
    mulsd xmm2, [rel pv_dneg1]
    movsd [rax + GS_D], xmm2    ; -scale
    ; e = page_x - mb_x0 * scale
    cvtsi2sd xmm3, dword [rsp + 40]
    movsd xmm4, [r15 + PG_MB_X0]
    mulsd xmm4, xmm0
    subsd xmm3, xmm4
    movsd [rax + GS_E], xmm3
    ; f = page_y + mb_y1 * scale
    cvtsi2sd xmm3, dword [rsp + 44]
    movsd xmm4, [r15 + PG_MB_Y1]
    mulsd xmm4, xmm0
    addsd xmm3, xmm4
    movsd [rax + GS_F], xmm3

    mov dword [rax + GS_FILL_COL], 0xFF000000
    mov dword [rax + GS_STROKE_COL], 0xFF000000
    movsd xmm0, [rel pv_d1]
    movsd [rax + GS_LINE_W], xmm0
    movsd xmm0, [rel pv_d12]
    movsd [rax + GS_FONT_SIZE], xmm0
    mov dword [rax + GS_FONT_STYLE], 0
    mov ecx, [rel g_pv_vp_x0]
    mov [rax + GS_CLIP_X0], ecx
    mov ecx, [rel g_pv_vp_y0]
    mov [rax + GS_CLIP_Y0], ecx
    mov ecx, [rel g_pv_vp_x1]
    mov [rax + GS_CLIP_X1], ecx
    mov ecx, [rel g_pv_vp_y1]
    mov [rax + GS_CLIP_Y1], ecx

    ; Resolve page /Resources dict
    mov qword [rel g_pv_res_ptr], 0
    mov qword [rel g_pv_res_end], 0
    mov edi, [r15 + PG_RES_OBJ]
    test edi, edi
    jz .res_from_ptr
    lea rsi, [rsp + 56]
    call _pv_resolve_obj
    test rax, rax
    jz .open_page
    mov [rel g_pv_res_ptr], rax
    mov rdi, rax
    mov rsi, [rsp + 56]
    call _pv_skip_value
    mov [rel g_pv_res_end], rax
    jmp .open_page
.res_from_ptr:
    mov rax, [r15 + PG_RES_PTR]
    test rax, rax
    jz .open_page
    mov [rel g_pv_res_ptr], rax
    add rax, [r15 + PG_RES_LEN]
    mov [rel g_pv_res_end], rax

.open_page:
    ; Resolve page dictionary and execute /Contents
    mov edi, [r15 + PG_OBJ_NUM]
    lea rsi, [rsp + 56]
    call _pv_resolve_obj
    test rax, rax
    jz .paint_tb
    mov r14, rax                ; page dict_start
    mov rdi, r14
    mov rsi, [rsp + 56]
    call _pv_skip_value
    mov rsi, rax                ; page dict_end
    mov rdi, r14
    lea rdx, [rel k_Contents]
    call _pv_dict_find
    test rax, rax
    jz .paint_tb

    mov r14, rax                ; cont_val
    mov r15, rdx                ; cont_end

    ; Case 1: /Contents N G R (could resolve to stream OR array of stream refs!)
    mov rdi, r14
    mov rsi, r15
    call _pv_check_ref
    test eax, eax
    jz .chk_cont_arr
    mov [rsp + 64], eax         ; obj_num
    mov edi, eax
    lea rsi, [rsp + 56]
    call _pv_resolve_obj
    test rax, rax
    jz .paint_tb
    cmp byte [rax], '['
    je .cont_is_arr_resolved
    ; Single content stream object!
    mov edi, [rsp + 64]
    call _pv_exec_content_obj
    jmp .paint_tb

.cont_is_arr_resolved:
    mov r14, rax
    mov r15, [rsp + 56]

.chk_cont_arr:
    mov rdi, r14
    mov rsi, r15
    call _pv_skip_ws
    cmp rax, r15
    jae .paint_tb
    cmp byte [rax], '['
    jne .paint_tb
    inc rax
    mov [rsp + 72], rax         ; arr_cur
    mov [rsp + 80], r15         ; arr_end

.cont_arr_lp:
    mov rdi, [rsp + 72]
    mov rsi, [rsp + 80]
    call _pv_skip_ws
    mov [rsp + 72], rax
    cmp rax, [rsp + 80]
    jae .paint_tb
    cmp byte [rax], ']'
    je .paint_tb

    mov rdi, rax
    mov rsi, [rsp + 80]
    call _pv_skip_value
    mov [rsp + 88], rax         ; next_cur
    mov rdi, [rsp + 72]
    mov rsi, rax
    call _pv_check_ref
    mov rcx, [rsp + 88]
    mov [rsp + 72], rcx
    test eax, eax
    jz .cont_arr_lp
    mov edi, eax
    call _pv_exec_content_obj
    jmp .cont_arr_lp

.paint_tb:
    mov rdi, rbx
    mov esi, [rsp + 0]
    call pdf_view_paint_toolbar

    mov rdi, rbx
    call fb_clear_clip

    mov eax, [rsp + 48]         ; total_content_h
    jmp .ret

.ret_zero:
    xor eax, eax
.ret:
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; pdf_view_handle_click(edi=win_x, esi=win_y, edx=vp_y0, ecx=win_w) -> eax
; Returns 1 if handled & needs repaint, 0 otherwise.
; ----------------------------------------------------------------------------
pdf_view_handle_click:
    cmp dword [rel g_pv_active], 0
    je .not_handled

    ; Check toolbar Y range [vp_y0 .. vp_y0 + 36)
    mov eax, esi
    sub eax, edx
    js .not_handled
    cmp eax, PDFV_TOOLBAR_H
    jge .not_handled

    mov r8d, ecx
    shr r8d, 1                  ; cx = win_w / 2

    ; < Prev button: [cx - 122 .. cx - 54)
    lea eax, [r8d - 122]
    cmp edi, eax
    jl .chk_next
    lea eax, [r8d - 54]
    cmp edi, eax
    jge .chk_next
    cmp dword [rel g_pv_cur_page], 0
    jle .not_handled
    dec dword [rel g_pv_cur_page]
    mov eax, 1
    ret

.chk_next:
    ; Next > button: [cx + 54 .. cx + 122)
    lea eax, [r8d + 54]
    cmp edi, eax
    jl .chk_zout
    lea eax, [r8d + 122]
    cmp edi, eax
    jge .chk_zout
    mov eax, [rel g_pv_cur_page]
    inc eax
    cmp eax, [rel g_pv_page_count]
    jge .not_handled
    mov [rel g_pv_cur_page], eax
    mov eax, 1
    ret

.chk_zout:
    ; Zoom '-' button: [win_w - 126 .. win_w - 98)
    lea eax, [ecx - 126]
    cmp edi, eax
    jl .chk_zreset
    lea eax, [ecx - 98]
    cmp edi, eax
    jge .chk_zreset
    mov eax, [rel g_pv_zoom_pct]
    cmp eax, 50
    jle .not_handled
    sub eax, 25
    cmp eax, 50
    jge .zo_ok
    mov eax, 50
.zo_ok:
    mov [rel g_pv_zoom_pct], eax
    mov eax, 1
    ret

.chk_zreset:
    ; Zoom % badge: [win_w - 94 .. win_w - 40) -> reset to 100%
    lea eax, [ecx - 94]
    cmp edi, eax
    jl .chk_zin
    lea eax, [ecx - 40]
    cmp edi, eax
    jge .chk_zin
    cmp dword [rel g_pv_zoom_pct], 100
    je .not_handled
    mov dword [rel g_pv_zoom_pct], 100
    mov eax, 1
    ret

.chk_zin:
    ; Zoom '+' button: [win_w - 36 .. win_w - 8)
    lea eax, [ecx - 36]
    cmp edi, eax
    jl .not_handled
    lea eax, [ecx - 8]
    cmp edi, eax
    jge .not_handled
    mov eax, [rel g_pv_zoom_pct]
    cmp eax, 200
    jge .not_handled
    add eax, 25
    cmp eax, 200
    jle .zi_ok
    mov eax, 200
.zi_ok:
    mov [rel g_pv_zoom_pct], eax
    mov eax, 1
    ret

.not_handled:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; pdf_view_handle_key(edi=key) -> eax (1 if handled & needs repaint, 0 else)
; Handles Left/Right/PgUp/PgDn/Home/End (page nav) and +/-/0 (zoom).
; ----------------------------------------------------------------------------
pdf_view_handle_key:
    cmp dword [rel g_pv_active], 0
    je .no

    cmp edi, UIKEY_LEFT
    je .prev
    cmp edi, UIKEY_PGUP
    je .prev
    cmp edi, UIKEY_RIGHT
    je .next
    cmp edi, UIKEY_PGDN
    je .next
    cmp edi, UIKEY_HOME
    je .first
    cmp edi, UIKEY_END
    je .last
    cmp edi, '+'
    je .zin
    cmp edi, '='
    je .zin
    cmp edi, '-'
    je .zout
    cmp edi, '_'
    je .zout
    cmp edi, '0'
    je .zreset
    jmp .no

.prev:
    cmp dword [rel g_pv_cur_page], 0
    jle .no
    dec dword [rel g_pv_cur_page]
    mov eax, 1
    ret

.next:
    mov eax, [rel g_pv_cur_page]
    inc eax
    cmp eax, [rel g_pv_page_count]
    jge .no
    mov [rel g_pv_cur_page], eax
    mov eax, 1
    ret

.first:
    cmp dword [rel g_pv_cur_page], 0
    je .no
    mov dword [rel g_pv_cur_page], 0
    mov eax, 1
    ret

.last:
    mov eax, [rel g_pv_page_count]
    dec eax
    js .no
    cmp eax, [rel g_pv_cur_page]
    je .no
    mov [rel g_pv_cur_page], eax
    mov eax, 1
    ret

.zin:
    mov eax, [rel g_pv_zoom_pct]
    cmp eax, 200
    jge .no
    add eax, 25
    cmp eax, 200
    jle .zi_s
    mov eax, 200
.zi_s:
    mov [rel g_pv_zoom_pct], eax
    mov eax, 1
    ret

.zout:
    mov eax, [rel g_pv_zoom_pct]
    cmp eax, 50
    jle .no
    sub eax, 25
    cmp eax, 50
    jge .zo_s
    mov eax, 50
.zo_s:
    mov [rel g_pv_zoom_pct], eax
    mov eax, 1
    ret

.zreset:
    cmp dword [rel g_pv_zoom_pct], 100
    je .no
    mov dword [rel g_pv_zoom_pct], 100
    mov eax, 1
    ret

.no:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; pdf_view_get_info(rdi=out_info_32b) -> eax (active)
; [0]=active, [4]=cur_page, [8]=page_count, [12]=zoom_pct,
; [16]=page_w_pt, [20]=page_h_pt, [24]=drawn_ops, [28]=drawn_imgs
; ----------------------------------------------------------------------------
pdf_view_get_info:
    test rdi, rdi
    jz .ret_act
    mov eax, [rel g_pv_active]
    mov [rdi + 0], eax
    mov eax, [rel g_pv_cur_page]
    mov [rdi + 4], eax
    mov eax, [rel g_pv_page_count]
    mov [rdi + 8], eax
    mov eax, [rel g_pv_zoom_pct]
    mov [rdi + 12], eax
    mov eax, [rel g_pv_drawn_ops]
    mov [rdi + 24], eax
    mov eax, [rel g_pv_drawn_imgs]
    mov [rdi + 28], eax

    ; Page width & height in points
    xor ecx, ecx
    xor edx, edx
    cmp dword [rel g_pv_page_count], 0
    jle .put_wh
    mov eax, [rel g_pv_cur_page]
    cmp eax, [rel g_pv_page_count]
    jge .put_wh
    shl rax, 6
    lea r8, [rel g_pv_pages]
    add r8, rax
    movsd xmm0, [r8 + PG_MB_X1]
    subsd xmm0, [r8 + PG_MB_X0]
    addsd xmm0, [rel pv_dhalf]
    cvttsd2si ecx, xmm0
    movsd xmm1, [r8 + PG_MB_Y1]
    subsd xmm1, [r8 + PG_MB_Y0]
    addsd xmm1, [rel pv_dhalf]
    cvttsd2si edx, xmm1
.put_wh:
    mov [rdi + 16], ecx
    mov [rdi + 20], edx

.ret_act:
    mov eax, [rel g_pv_active]
    ret
