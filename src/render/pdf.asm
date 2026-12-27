; src/render/pdf.asm - Pure x86-64 Assembly Standards-Compliant PDF 1.4 Generator
; Zero C, zero libc, zero Cairo/Poppler.
; Exports BS_LAYOUT & BS_DOC directly to PDF 1.4 with vector geometry, Type1 fonts
; (/Helvetica + /Courier), embedded DeviceRGB Image/Canvas XObjects, clickable URI
; Link annotations, and exact ISO 32000-1 20-byte xref table entries.

%include "syscall.inc"
%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern sys_openat, sys_write_all, sys_close
extern dom_get_attr, canvas_get_info

%define PDF_MAX_IMGS    8
%define PDF_MAX_LINKS   64
%define PDF_MAX_OBJS    96
%define PDF_STREAM_CAP  (2 * 1024 * 1024)       ; 2 MB demand-paged page stream
%define PDF_FILE_CAP    (16 * 1024 * 1024)      ; 16 MB demand-paged output file

; PdfBuf descriptor (24 bytes)
%define PBUF_PTR        0
%define PBUF_LEN        8
%define PBUF_CAP        16
%define PBUF_SIZE       24

; Registered Image XObject entry (32 bytes)
%define PIMG_PIXELS     0
%define PIMG_W          8
%define PIMG_H          12
%define PIMG_STEP       16
%define PIMG_OUT_W      20
%define PIMG_OUT_H      24
%define PIMG_SIZE       32

; Registered Link Annotation entry (32 bytes)
%define PLNK_URI_PTR    0
%define PLNK_URI_LEN    8
%define PLNK_X0         16      ; f32
%define PLNK_Y0         20      ; f32
%define PLNK_X1         24      ; f32
%define PLNK_Y1         28      ; f32
%define PLNK_SIZE       32

section .rodata
align 4
pf_margin_x:    dd 28.0
pf_page_w_in:   dd 556.0        ; 612 - 2*28
pf_top_y:       dd 764.0        ; 792 - 28
pf_min_y:       dd 16.0
pf_max_y:       dd 788.0
pf_min_vpw:     dd 600.0
pf_100:         dd 100.0
pf_inv255:      dd 0.0039215686 ; 1.0 / 255.0
pf_text_sz1:    dd 12.0
pf_text_sz2:    dd 22.0
pf_ascent1:     dd 13.0
pf_ascent2:     dd 24.0
pf_min_font:    dd 6.5
pf_max_font:    dd 28.0
pf_hline_h:     dd 0.75
pf_pad_btn:     dd 6.0

s_pdf_hdr:      db "%PDF-1.4", 10, "%", 0xE2, 0xE3, 0xCF, 0xD3, 10, 0
s_obj1:         db "1 0 obj", 10, "<< /Type /Catalog /Pages 2 0 R >>", 10, "endobj", 10, 0
s_obj2:         db "2 0 obj", 10, "<< /Type /Pages /Kids [3 0 R] /Count 1 >>", 10, "endobj", 10, 0
s_obj3_a:       db "3 0 obj", 10, "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R /F2 5 0 R >>", 0
s_obj3_xobj:    db " /XObject <<", 0
s_obj3_xend:    db " >>", 0
s_obj3_cont:    db " >> /Contents 6 0 R", 0
s_obj3_ann:     db " /Annots [", 0
s_obj3_aend:    db "]", 0
s_obj3_end:     db " >>", 10, "endobj", 10, 0
s_obj4:         db "4 0 obj", 10, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>", 10, "endobj", 10, 0
s_obj5:         db "5 0 obj", 10, "<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>", 10, "endobj", 10, 0
s_obj6_a:       db "6 0 obj", 10, "<< /Length ", 0
s_stream_st:    db " >>", 10, "stream", 10, 0
s_stream_en:    db 10, "endstream", 10, "endobj", 10, 0
s_im_prefix:    db " /Im", 0
s_ref_tail:     db " 0 R", 0
s_obj_hdr_t:    db " 0 obj", 10, 0
s_img_a:        db "<< /Type /XObject /Subtype /Image /Width ", 0
s_img_b:        db " /Height ", 0
s_img_c:        db " /ColorSpace /DeviceRGB /BitsPerComponent 8 /Length ", 0
s_lnk_a:        db "<< /Type /Annot /Subtype /Link /Rect [", 0
s_lnk_b:        db "] /Border [0 0 0] /A << /S /URI /URI ", 0
s_lnk_c:        db " >> >>", 10, "endobj", 10, 0
s_xref_a:       db "xref", 10, "0 ", 0
s_xref_free:    db "0000000000 65535 f ", 10, 0
s_xref_used:    db " 00000 n ", 10, 0
s_trailer_a:    db "trailer", 10, "<< /Size ", 0
s_trailer_b:    db " /Root 1 0 R >>", 10, "startxref", 10, 0
s_eof:          db 10, "%%EOF", 10, 0

s_attr_href:    db "href", 0
s_rg_fill:      db " rg", 10, 0
s_rg_stroke:    db " RG", 10, 0
s_re_f:         db " re f", 10, 0
s_re_s:         db " 0.75 w ", 0
s_re_s_end:     db " re S", 10, 0
s_bt_f1:        db "BT /F1 ", 0
s_bt_f2:        db "BT /F2 ", 0
s_tf:           db " Tf ", 0
s_td:           db " Td ", 0
s_tj_et:        db " Tj ET", 10, 0
s_q_cm_a:       db "q ", 0
s_q_cm_b:       db " 0 0 ", 0
s_q_cm_c:       db " cm /Im", 0
s_q_cm_d:       db " Do Q", 10, 0
s_white_bg:     db "1 1 1 rg 0 0 612 792 re f", 10, 0
s_input_bg:     db "0.99 0.99 1 rg ", 0
s_input_bd:     db "0.75 0.78 0.82 RG 0.75 w ", 0

section .text

global pdf_export_file

; ============================================================================
; Buffer Append Helpers (all take rdi = PdfBuf*)
; ============================================================================

_pb_byte:
    mov rax, [rdi + PBUF_LEN]
    cmp rax, [rdi + PBUF_CAP]
    jae .full
    mov rcx, [rdi + PBUF_PTR]
    mov [rcx + rax], sil
    inc rax
    mov [rdi + PBUF_LEN], rax
.full:
    ret

_pb_bytes:
    ; rdi=buf, rsi=src, rdx=len
    test rdx, rdx
    jz .done
    mov rax, [rdi + PBUF_LEN]
    lea rcx, [rax + rdx]
    cmp rcx, [rdi + PBUF_CAP]
    ja .done
    push rdi
    push rdx
    mov rdi, [rdi + PBUF_PTR]
    add rdi, rax
    call mem_copy
    pop rdx
    pop rdi
    add [rdi + PBUF_LEN], rdx
.done:
    ret

_pb_cstr:
    ; rdi=buf, rsi=cstr
    xor edx, edx
.len_lp:
    cmp byte [rsi + rdx], 0
    je .copy
    inc rdx
    jmp .len_lp
.copy:
    jmp _pb_bytes

_pb_u64:
    ; rdi=buf, rsi=val
    push rbx
    sub rsp, 32
    mov rbx, rdi
    mov rax, rsi
    lea r8, [rsp + 24]
    xor ecx, ecx
    mov r9, 10
    test rax, rax
    jnz .div_lp
    dec r8
    mov byte [r8], '0'
    mov ecx, 1
    jmp .emit
.div_lp:
    xor edx, edx
    div r9
    add dl, '0'
    dec r8
    mov [r8], dl
    inc ecx
    test rax, rax
    jnz .div_lp
.emit:
    mov rdi, rbx
    mov rsi, r8
    mov rdx, rcx
    call _pb_bytes
    add rsp, 32
    pop rbx
    ret

_pb_u64_pad10:
    ; rdi=buf, rsi=val -> always emits exactly 10 ASCII digits (zero-padded)
    push rbx
    sub rsp, 16
    mov rbx, rdi
    mov rax, rsi
    mov ecx, 10
    mov r9, 10
.lp:
    dec ecx
    xor edx, edx
    div r9
    add dl, '0'
    mov [rsp + rcx], dl
    test ecx, ecx
    jnz .lp
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 10
    call _pb_bytes
    add rsp, 16
    pop rbx
    ret

_pb_fixed2:
    ; rdi=buf, xmm0=val_f32 -> emits decimal with up to 2 fractional digits
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rdi

    mulss xmm0, [rel pf_100]
    cvtss2si r12, xmm0          ; signed hundredths
    test r12, r12
    jns .pos
    neg r12
    mov rdi, rbx
    mov sil, '-'
    call _pb_byte
.pos:
    mov rax, r12
    xor edx, edx
    mov rcx, 100
    div rcx                     ; rax = whole, rdx = frac (0..99)
    mov r12, rdx
    mov rdi, rbx
    mov rsi, rax
    call _pb_u64

    test r12, r12
    jz .done
    mov rdi, rbx
    mov sil, '.'
    call _pb_byte
    mov rax, r12
    xor edx, edx
    mov rcx, 10
    div rcx                     ; al = tenths, dl = hundredths
    push rdx
    mov rdi, rbx
    lea esi, [eax + '0']
    call _pb_byte
    pop rdx
    mov rdi, rbx
    lea esi, [edx + '0']
    call _pb_byte
.done:
    add rsp, 8
    pop r12
    pop rbx
    ret

_pb_rgb_triplet:
    ; rdi=buf, esi=0xAARRGGBB -> emits "R G B"
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rdi
    mov r12d, esi

    ; R = (col >> 16) & 0xFF
    mov eax, r12d
    shr eax, 16
    and eax, 0xFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [rel pf_inv255]
    mov rdi, rbx
    call _pb_fixed2

    mov rdi, rbx
    mov sil, ' '
    call _pb_byte

    ; G = (col >> 8) & 0xFF
    mov eax, r12d
    shr eax, 8
    and eax, 0xFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [rel pf_inv255]
    mov rdi, rbx
    call _pb_fixed2

    mov rdi, rbx
    mov sil, ' '
    call _pb_byte

    ; B = col & 0xFF
    mov eax, r12d
    and eax, 0xFF
    cvtsi2ss xmm0, eax
    mulss xmm0, [rel pf_inv255]
    mov rdi, rbx
    call _pb_fixed2

    add rsp, 8
    pop r12
    pop rbx
    ret

_pb_rgb_fill:
    push rbx
    mov rbx, rdi
    call _pb_rgb_triplet
    mov rdi, rbx
    lea rsi, [rel s_rg_fill]
    call _pb_cstr
    pop rbx
    ret

_pb_rgb_stroke:
    push rbx
    mov rbx, rdi
    call _pb_rgb_triplet
    mov rdi, rbx
    lea rsi, [rel s_rg_stroke]
    call _pb_cstr
    pop rbx
    ret

; _pb_pdf_str(rdi=buf, rsi=ptr, rdx=len)
; Emits PDF literal string "(...)" escaping '(', ')', '\' and mapping UTF-8 Latin-1.
_pb_pdf_str:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    mov rdi, rbx
    mov sil, '('
    call _pb_byte

    xor r14, r14
.lp:
    cmp r14, r13
    jae .end_str
    movzx eax, byte [r12 + r14]
    inc r14

    ; Decode 2-byte UTF-8 Latin-1 (0xC2..0xC3 followed by 0x80..0xBF)
    cmp al, 0xC2
    je .utf2
    cmp al, 0xC3
    je .utf2
    cmp al, 0x80
    jb .ascii
    ; Other UTF-8 multibyte (e.g. em-dash 0xE2 0x80 0x94 -> '-')
    cmp al, 0xE2
    jne .skip_hi
    cmp r14, r13
    jae .skip_hi
    movzx ecx, byte [r12 + r14]
    cmp cl, 0x80
    jne .skip_hi
    add r14, 2
    mov al, '-'
    jmp .ascii
.skip_hi:
    ; Skip continuation or non-Latin-1 bytes cleanly
    cmp al, 0xE0
    jb .lp
    cmp al, 0xF0
    jb .skip2
    add r14, 3
    jmp .lp
.skip2:
    add r14, 2
    jmp .lp

.utf2:
    cmp r14, r13
    jae .end_str
    movzx ecx, byte [r12 + r14]
    inc r14
    sub al, 0xC0
    shl al, 6
    and cl, 0x3F
    or al, cl                   ; WinAnsi Latin-1 byte (0x80..0xFF)
    jmp .emit_ch

.ascii:
    cmp al, 0x20
    jae .chk_esc
    mov al, ' '
.chk_esc:
    cmp al, '('
    je .need_esc
    cmp al, ')'
    je .need_esc
    cmp al, '\'
    je .need_esc
    jmp .emit_ch
.need_esc:
    push rax
    mov rdi, rbx
    mov sil, '\'
    call _pb_byte
    pop rax
.emit_ch:
    mov rdi, rbx
    mov sil, al
    call _pb_byte
    jmp .lp

.end_str:
    mov rdi, rbx
    mov sil, ')'
    call _pb_byte

    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; pdf_export_file(rdi=bs_ptr, rsi=out_path_cstr) -> rax = 0 ok, -1 err
; ============================================================================
; Stack frame layout (rbp-relative, callee-saved at rbp-8..rbp-40):
;   [rbp - 48]   = bs_ptr
;   [rbp - 56]   = out_path_cstr
;   [rbp - 80]   = PdfBuf stream_buf (24 bytes)
;   [rbp - 104]  = PdfBuf file_buf   (24 bytes)
;   [rbp - 108]  = scale_f32
;   [rbp - 112]  = num_imgs (u32)
;   [rbp - 116]  = num_links (u32)
;   [rbp - 120]  = cur_item_idx (u32)
;   [rbp - 128]  = xref_offset (u64)
;   [rbp - 144]  = canvas info scratch (pixels[8], cw[4], ch[4])
;   [rbp - 160]  = href scratch (ptr[8], len[8])
;   [rbp - 416]  = img_table[8]   (8 * 32 = 256 bytes)
;   [rbp - 2464] = link_table[64] (64 * 32 = 2048 bytes)
;   [rbp - 3232] = obj_offsets[96] (96 * 8 = 768 bytes)
pdf_export_file:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 3208               ; rbp - 3248 (16-byte aligned!)

    test rdi, rdi
    jz .ret_err
    test rsi, rsi
    jz .ret_err

    mov [rbp - 48], rdi         ; bs_ptr
    mov [rbp - 56], rsi         ; out_path_cstr
    mov qword [rbp - 80 + PBUF_PTR], 0
    mov qword [rbp - 80 + PBUF_LEN], 0
    mov qword [rbp - 104 + PBUF_PTR], 0
    mov qword [rbp - 104 + PBUF_LEN], 0
    mov dword [rbp - 112], 0    ; num_imgs = 0
    mov dword [rbp - 116], 0    ; num_links = 0

    ; Allocate demand-paged buffers for content stream & final PDF file
    mov rdi, PDF_STREAM_CAP
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 80 + PBUF_PTR], rax
    mov qword [rbp - 80 + PBUF_LEN], 0
    mov qword [rbp - 80 + PBUF_CAP], PDF_STREAM_CAP

    mov rdi, PDF_FILE_CAP
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 104 + PBUF_PTR], rax
    mov qword [rbp - 104 + PBUF_LEN], 0
    mov qword [rbp - 104 + PBUF_CAP], PDF_FILE_CAP

    ; Compute scale = 556.0 / max(LAY_VIEWPORT_W, 600)
    mov rbx, [rbp - 48]
    mov eax, [rbx + BS_LAYOUT + LAY_VIEWPORT_W]
    cmp eax, 600
    jge .vpw_ok
    mov eax, 1000
.vpw_ok:
    cvtsi2ss xmm1, eax
    movss xmm0, [rel pf_page_w_in]
    divss xmm0, xmm1
    movss [rbp - 108], xmm0     ; scale_f32

    ; Start page stream with crisp white page backdrop
    lea rdi, [rbp - 80]
    lea rsi, [rel s_white_bg]
    call _pb_cstr

    ; ------------------------------------------------------------------------
    ; Pass 1: Translate all LayoutItems in BS_LAYOUT into PDF content stream
    ; ------------------------------------------------------------------------
    mov rbx, [rbp - 48]
    mov r12, [rbx + BS_LAYOUT + LAY_ITEMS_PTR]
    mov r13d, [rbx + BS_LAYOUT + LAY_ITEM_COUNT]
    test r12, r12
    jz .collect_links
    xor r14d, r14d              ; item index

.item_lp:
    cmp r14d, r13d
    jge .collect_links
    mov [rbp - 120], r14d

    mov r15, r14
    shl r15, 6                  ; * LITEM_SIZE (64)
    add r15, r12                ; r15 = LayoutItem*

    ; Map layout box to PDF coordinates:
    ;   px = 28 + x * scale
    ;   pw = w * scale
    ;   ph = h * scale
    ;   py_bot = 764 - (y + h) * scale
    movss xmm15, [rbp - 108]    ; scale
    cvtsi2ss xmm0, dword [r15 + LITEM_X]
    mulss xmm0, xmm15
    addss xmm0, [rel pf_margin_x] ; xmm0 = px
    cvtsi2ss xmm1, dword [r15 + LITEM_W]
    mulss xmm1, xmm15           ; xmm1 = pw
    cvtsi2ss xmm2, dword [r15 + LITEM_H]
    mulss xmm2, xmm15           ; xmm2 = ph
    mov eax, [r15 + LITEM_Y]
    add eax, [r15 + LITEM_H]
    cvtsi2ss xmm3, eax
    mulss xmm3, xmm15
    movss xmm4, [rel pf_top_y]
    subss xmm4, xmm3            ; xmm4 = py_bot

    ; Skip items completely below printable page 1 bottom margin
    movss xmm5, xmm4
    addss xmm5, xmm2            ; py_top
    ucomiss xmm5, [rel pf_min_y]
    jb .next_item
    ucomiss xmm4, [rel pf_max_y]
    ja .next_item

    ; Save px, py_bot, pw, ph on stack across helper calls
    sub rsp, 16
    movss [rsp + 0], xmm0       ; px
    movss [rsp + 4], xmm4       ; py_bot
    movss [rsp + 8], xmm1       ; pw
    movss [rsp + 12], xmm2      ; ph

    mov eax, [r15 + LITEM_KIND]
    cmp eax, LKIND_RECT
    je .emit_rect
    cmp eax, LKIND_RECT_OUTLINE
    je .emit_outline
    cmp eax, LKIND_HLINE
    je .emit_hline
    cmp eax, LKIND_TEXT
    je .emit_text
    cmp eax, LKIND_INPUT
    je .emit_input
    cmp eax, LKIND_BUTTON
    je .emit_button
    cmp eax, LKIND_IMAGE
    je .emit_image
    cmp eax, LKIND_CANVAS
    je .emit_canvas
    jmp .item_pop

.emit_rect:
    ; r g b rg x y w h re f
    lea rdi, [rbp - 80]
    mov esi, [r15 + LITEM_BG]
    call _pb_rgb_fill
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 0]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 4]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 8]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 12]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_re_f]
    call _pb_cstr
    jmp .item_pop

.emit_outline:
    lea rdi, [rbp - 80]
    mov esi, [r15 + LITEM_FG]
    call _pb_rgb_stroke
    lea rdi, [rbp - 80]
    lea rsi, [rel s_re_s]
    call _pb_cstr
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 0]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 4]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 8]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 12]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_re_s_end]
    call _pb_cstr
    jmp .item_pop

.emit_hline:
    lea rdi, [rbp - 80]
    mov esi, [r15 + LITEM_FG]
    call _pb_rgb_fill
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 0]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 4]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 8]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rel pf_hline_h]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_re_f]
    call _pb_cstr
    jmp .item_pop

.emit_input:
    ; Fill light box + stroke border
    lea rdi, [rbp - 80]
    lea rsi, [rel s_input_bg]
    call _pb_cstr
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 0]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 4]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 8]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 12]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_re_f]
    call _pb_cstr

    lea rdi, [rbp - 80]
    lea rsi, [rel s_input_bd]
    call _pb_cstr
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 0]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 4]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 8]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 12]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_re_s_end]
    call _pb_cstr
    jmp .emit_ctrl_label

.emit_button:
    lea rdi, [rbp - 80]
    mov esi, [r15 + LITEM_BG]
    call _pb_rgb_fill
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 0]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 4]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 8]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 12]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_re_f]
    call _pb_cstr

.emit_ctrl_label:
    cmp qword [r15 + LITEM_PTR], 0
    je .item_pop
    cmp dword [r15 + LITEM_LEN], 0
    jle .item_pop
    ; Draw button/input label inset by 4pt
    lea rdi, [rbp - 80]
    mov esi, [r15 + LITEM_FG]
    call _pb_rgb_fill
    lea rdi, [rbp - 80]
    lea rsi, [rel s_bt_f1]
    call _pb_cstr
    movss xmm0, [rel pf_text_sz1]
    mulss xmm0, [rbp - 108]
    maxss xmm0, [rel pf_min_font]
    lea rdi, [rbp - 80]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_tf]
    call _pb_cstr
    movss xmm0, [rsp + 0]
    addss xmm0, [rel pf_pad_btn]
    lea rdi, [rbp - 80]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    movss xmm0, [rsp + 4]
    addss xmm0, [rel pf_pad_btn]
    lea rdi, [rbp - 80]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_td]
    call _pb_cstr
    lea rdi, [rbp - 80]
    mov rsi, [r15 + LITEM_PTR]
    mov edx, [r15 + LITEM_LEN]
    call _pb_pdf_str
    lea rdi, [rbp - 80]
    lea rsi, [rel s_tj_et]
    call _pb_cstr
    jmp .item_pop

.emit_text:
    cmp qword [r15 + LITEM_PTR], 0
    je .item_pop
    cmp dword [r15 + LITEM_LEN], 0
    jle .item_pop

    lea rdi, [rbp - 80]
    mov esi, [r15 + LITEM_FG]
    call _pb_rgb_fill

    lea rdi, [rbp - 80]
    test dword [r15 + LITEM_FLAGS], LFLAG_MONO
    jnz .et_mono
    lea rsi, [rel s_bt_f1]
    jmp .et_font
.et_mono:
    lea rsi, [rel s_bt_f2]
.et_font:
    call _pb_cstr

    ; Font size = (LFLAG_SCALE2 ? 22 : 12) * scale, clamped to [6.5, 28.0]
    test dword [r15 + LITEM_FLAGS], LFLAG_SCALE2
    jnz .et_sz2
    movss xmm0, [rel pf_text_sz1]
    movss xmm1, [rel pf_ascent1]
    jmp .et_sz_go
.et_sz2:
    movss xmm0, [rel pf_text_sz2]
    movss xmm1, [rel pf_ascent2]
.et_sz_go:
    mulss xmm0, [rbp - 108]
    maxss xmm0, [rel pf_min_font]
    minss xmm0, [rel pf_max_font]
    ; Baseline y = 764 - (item.y + ascent) * scale
    cvtsi2ss xmm2, dword [r15 + LITEM_Y]
    addss xmm2, xmm1
    mulss xmm2, [rbp - 108]
    movss xmm3, [rel pf_top_y]
    subss xmm3, xmm2            ; baseline_y
    movss [rsp + 4], xmm3       ; overwrite saved py_bot with baseline_y

    lea rdi, [rbp - 80]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_tf]
    call _pb_cstr
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 0]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 4]
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_td]
    call _pb_cstr
    lea rdi, [rbp - 80]
    mov rsi, [r15 + LITEM_PTR]
    mov edx, [r15 + LITEM_LEN]
    call _pb_pdf_str
    lea rdi, [rbp - 80]
    lea rsi, [rel s_tj_et]
    call _pb_cstr
    jmp .item_pop

.emit_image:
    ; Look up decoded ImageAsset in BS_DOC
    mov eax, [r15 + LITEM_LEN]
    test eax, eax
    js .item_pop
    mov rbx, [rbp - 48]
    cmp eax, [rbx + BS_DOC + DOC_IMAGE_COUNT]
    jge .item_pop
    mov rcx, [rbx + BS_DOC + DOC_IMAGES_PTR]
    test rcx, rcx
    jz .item_pop
    imul rax, IMG_SIZE
    add rcx, rax
    cmp dword [rcx + IMG_VALID], 0
    je .item_pop
    mov rax, [rcx + IMG_PIXELS]
    mov edx, [rcx + IMG_WIDTH]
    mov ecx, [rcx + IMG_HEIGHT]
    jmp .register_raster

.emit_canvas:
    mov qword [rbp - 144], 0
    mov dword [rbp - 136], 0
    mov dword [rbp - 132], 0
    movsxd rdi, dword [r15 + LITEM_LEN]
    lea rsi, [rbp - 144]
    lea rdx, [rbp - 136]
    lea rcx, [rbp - 132]
    call canvas_get_info
    test eax, eax
    jz .item_pop
    mov rax, [rbp - 144]
    mov edx, [rbp - 136]
    mov ecx, [rbp - 132]

.register_raster:
    ; rax=pixels, edx=w, ecx=h
    test rax, rax
    jz .item_pop
    test edx, edx
    jle .item_pop
    test ecx, ecx
    jle .item_pop

    mov r8d, [rbp - 112]        ; num_imgs
    cmp r8d, PDF_MAX_IMGS
    jae .item_pop

    ; Register into img_table[r8d]
    mov r9, r8
    shl r9, 5                   ; * PIMG_SIZE (32)
    lea r10, [rbp - 416]
    add r10, r9
    mov [r10 + PIMG_PIXELS], rax
    mov [r10 + PIMG_W], edx
    mov [r10 + PIMG_H], ecx
    ; Downsample 2x if >512px to keep raw RGB PDF snappy & compact
    mov r11d, 1
    cmp edx, 512
    jg .img_ds2
    cmp ecx, 512
    jle .img_step_ok
.img_ds2:
    mov r11d, 2
.img_step_ok:
    mov [r10 + PIMG_STEP], r11d
    mov eax, edx
    cmp r11d, 2
    jne .iw_ok
    shr eax, 1
.iw_ok:
    mov [r10 + PIMG_OUT_W], eax
    mov eax, ecx
    cmp r11d, 2
    jne .ih_ok
    shr eax, 1
.ih_ok:
    mov [r10 + PIMG_OUT_H], eax
    inc dword [rbp - 112]

    ; Emit: q pw 0 0 ph px py_bot cm /Im{r8d} Do Q
    sub rsp, 16                 ; keep 16-byte stack alignment
    mov [rsp + 0], r8
    lea rdi, [rbp - 80]
    lea rsi, [rel s_q_cm_a]
    call _pb_cstr
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 24]      ; pw (+16 for sub rsp, 16)
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_q_cm_b]
    call _pb_cstr
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 28]      ; ph
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 16]      ; px
    call _pb_fixed2
    lea rdi, [rbp - 80]
    mov sil, ' '
    call _pb_byte
    lea rdi, [rbp - 80]
    movss xmm0, [rsp + 20]      ; py_bot
    call _pb_fixed2
    lea rdi, [rbp - 80]
    lea rsi, [rel s_q_cm_c]
    call _pb_cstr
    mov r8, [rsp + 0]
    add rsp, 16
    lea rdi, [rbp - 80]
    mov rsi, r8
    call _pb_u64
    lea rdi, [rbp - 80]
    lea rsi, [rel s_q_cm_d]
    call _pb_cstr

.item_pop:
    add rsp, 16
.next_item:
    mov r14d, [rbp - 120]
    inc r14d
    jmp .item_lp

    ; ------------------------------------------------------------------------
    ; Pass 2: Collect clickable HKIND_LINK annotations from LAY_HITS_PTR
    ; ------------------------------------------------------------------------
.collect_links:
    mov rbx, [rbp - 48]
    mov r12, [rbx + BS_LAYOUT + LAY_HITS_PTR]
    mov r13d, [rbx + BS_LAYOUT + LAY_HIT_COUNT]
    test r12, r12
    jz .assemble_pdf
    xor r14d, r14d

.hit_lp:
    cmp r14d, r13d
    jge .assemble_pdf
    cmp dword [rbp - 116], PDF_MAX_LINKS
    jae .assemble_pdf

    mov r15, r14
    shl r15, 5                  ; * HIT_SIZE (32)
    add r15, r12
    cmp dword [r15 + HIT_KIND], HKIND_LINK
    jne .hit_next

    ; Resolve href attribute on HIT_NODE_IDX
    mov qword [rbp - 160], 0
    mov qword [rbp - 152], 0
    lea rdi, [rbx + BS_DOC]
    mov esi, [r15 + HIT_NODE_IDX]
    lea rdx, [rel s_attr_href]
    mov ecx, 4
    lea r8, [rbp - 160]
    lea r9, [rbp - 152]
    call dom_get_attr
    test eax, eax
    jz .hit_next
    cmp qword [rbp - 152], 0
    jle .hit_next

    ; Convert hit box to PDF rect [x0, y0, x1, y1]
    movss xmm15, [rbp - 108]
    cvtsi2ss xmm0, dword [r15 + HIT_X]
    mulss xmm0, xmm15
    addss xmm0, [rel pf_margin_x] ; x0
    cvtsi2ss xmm1, dword [r15 + HIT_W]
    mulss xmm1, xmm15
    addss xmm1, xmm0            ; x1
    mov eax, [r15 + HIT_Y]
    cvtsi2ss xmm3, eax
    mulss xmm3, xmm15
    movss xmm4, [rel pf_top_y]
    subss xmm4, xmm3            ; y1 (top)
    add eax, [r15 + HIT_H]
    cvtsi2ss xmm2, eax
    mulss xmm2, xmm15
    movss xmm3, [rel pf_top_y]
    subss xmm3, xmm2            ; y0 (bottom)

    ucomiss xmm4, [rel pf_min_y]
    jb .hit_next
    ucomiss xmm3, [rel pf_max_y]
    ja .hit_next

    mov eax, [rbp - 116]
    shl rax, 5                  ; * PLNK_SIZE (32)
    lea rdi, [rbp - 2464]
    add rdi, rax
    mov rax, [rbp - 160]
    mov [rdi + PLNK_URI_PTR], rax
    mov rax, [rbp - 152]
    mov [rdi + PLNK_URI_LEN], rax
    movss [rdi + PLNK_X0], xmm0
    movss [rdi + PLNK_Y0], xmm3
    movss [rdi + PLNK_X1], xmm1
    movss [rdi + PLNK_Y1], xmm4
    inc dword [rbp - 116]

.hit_next:
    inc r14d
    jmp .hit_lp

    ; ------------------------------------------------------------------------
    ; Pass 3: Assemble Complete PDF 1.4 File with Exact Object Offsets & xref
    ; ------------------------------------------------------------------------
.assemble_pdf:
    lea r12, [rbp - 104]        ; file_buf*
    lea r13, [rbp - 3232]       ; obj_offsets* (qword[96])

    ; Header
    mov rdi, r12
    lea rsi, [rel s_pdf_hdr]
    call _pb_cstr

    ; Obj 1: Catalog
    mov rax, [r12 + PBUF_LEN]
    mov [r13 + 1 * 8], rax
    mov rdi, r12
    lea rsi, [rel s_obj1]
    call _pb_cstr

    ; Obj 2: Pages
    mov rax, [r12 + PBUF_LEN]
    mov [r13 + 2 * 8], rax
    mov rdi, r12
    lea rsi, [rel s_obj2]
    call _pb_cstr

    ; Obj 3: Page (with dynamic /XObject and /Annots dictionaries)
    mov rax, [r12 + PBUF_LEN]
    mov [r13 + 3 * 8], rax
    mov rdi, r12
    lea rsi, [rel s_obj3_a]
    call _pb_cstr

    cmp dword [rbp - 112], 0
    je .p3_no_xobj
    mov rdi, r12
    lea rsi, [rel s_obj3_xobj]
    call _pb_cstr
    xor r14d, r14d
.p3_im_lp:
    cmp r14d, [rbp - 112]
    jae .p3_im_done
    mov rdi, r12
    lea rsi, [rel s_im_prefix]
    call _pb_cstr
    mov rdi, r12
    mov rsi, r14
    call _pb_u64
    mov rdi, r12
    mov sil, ' '
    call _pb_byte
    mov rdi, r12
    lea rsi, [r14 + 7]          ; Image XObject ID = 7 + i
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_ref_tail]
    call _pb_cstr
    inc r14d
    jmp .p3_im_lp
.p3_im_done:
    mov rdi, r12
    lea rsi, [rel s_obj3_xend]
    call _pb_cstr
.p3_no_xobj:
    mov rdi, r12
    lea rsi, [rel s_obj3_cont]
    call _pb_cstr

    cmp dword [rbp - 116], 0
    je .p3_end
    mov rdi, r12
    lea rsi, [rel s_obj3_ann]
    call _pb_cstr
    mov r15d, 7
    add r15d, [rbp - 112]       ; first annot obj_id = 7 + num_imgs
    xor r14d, r14d
.p3_an_lp:
    cmp r14d, [rbp - 116]
    jae .p3_an_done
    mov rdi, r12
    mov sil, ' '
    call _pb_byte
    mov rdi, r12
    lea rsi, [r15 + r14]
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_ref_tail]
    call _pb_cstr
    inc r14d
    jmp .p3_an_lp
.p3_an_done:
    mov rdi, r12
    lea rsi, [rel s_obj3_aend]
    call _pb_cstr
.p3_end:
    mov rdi, r12
    lea rsi, [rel s_obj3_end]
    call _pb_cstr

    ; Obj 4: Helvetica
    mov rax, [r12 + PBUF_LEN]
    mov [r13 + 4 * 8], rax
    mov rdi, r12
    lea rsi, [rel s_obj4]
    call _pb_cstr

    ; Obj 5: Courier
    mov rax, [r12 + PBUF_LEN]
    mov [r13 + 5 * 8], rax
    mov rdi, r12
    lea rsi, [rel s_obj5]
    call _pb_cstr

    ; Obj 6: Page Content Stream
    mov rax, [r12 + PBUF_LEN]
    mov [r13 + 6 * 8], rax
    mov rdi, r12
    lea rsi, [rel s_obj6_a]
    call _pb_cstr
    mov rdi, r12
    mov rsi, [rbp - 80 + PBUF_LEN]
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_stream_st]
    call _pb_cstr
    mov rdi, r12
    mov rsi, [rbp - 80 + PBUF_PTR]
    mov rdx, [rbp - 80 + PBUF_LEN]
    call _pb_bytes
    mov rdi, r12
    lea rsi, [rel s_stream_en]
    call _pb_cstr

    ; Obj 7 .. 7+num_imgs-1: Image XObjects (DeviceRGB 8-bit)
    xor r14d, r14d
.emit_img_objs:
    cmp r14d, [rbp - 112]
    jae .emit_link_objs

    lea r15d, [r14d + 7]
    mov rax, [r12 + PBUF_LEN]
    mov [r13 + r15 * 8], rax

    mov rdi, r12
    mov rsi, r15
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_obj_hdr_t]
    call _pb_cstr

    mov rax, r14
    shl rax, 5
    lea rbx, [rbp - 416]
    add rbx, rax                ; PdfImgEntry*

    mov rdi, r12
    lea rsi, [rel s_img_a]
    call _pb_cstr
    mov rdi, r12
    mov esi, [rbx + PIMG_OUT_W]
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_img_b]
    call _pb_cstr
    mov rdi, r12
    mov esi, [rbx + PIMG_OUT_H]
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_img_c]
    call _pb_cstr

    ; RGB byte length = out_w * out_h * 3
    mov eax, [rbx + PIMG_OUT_W]
    imul eax, [rbx + PIMG_OUT_H]
    lea rsi, [rax + rax * 2]
    mov rdi, r12
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_stream_st]
    call _pb_cstr

    ; Emit raw RGB bytes (BGRA -> RGB alpha-composited over white)
    mov r8d, [rbx + PIMG_OUT_H]
    mov r9d, [rbx + PIMG_OUT_W]
    mov r10d, [rbx + PIMG_STEP]
    mov r11d, [rbx + PIMG_W]    ; src stride in pixels
    xor ecx, ecx                ; oy = 0..out_h-1
.im_y:
    cmp ecx, r8d
    jae .im_rgb_done
    mov eax, ecx
    imul eax, r10d
    imul eax, r11d
    shl rax, 2
    add rax, [rbx + PIMG_PIXELS] ; src row ptr
    xor edx, edx                ; ox = 0..out_w-1
.im_x:
    cmp edx, r9d
    jae .im_next_y
    ; Check capacity for 3 bytes
    mov rsi, [r12 + PBUF_LEN]
    lea rdi, [rsi + 3]
    cmp rdi, [r12 + PBUF_CAP]
    ja .im_rgb_done
    mov rdi, [r12 + PBUF_PTR]
    add rdi, rsi

    push rdx
    imul edx, r10d
    mov esi, [rax + rdx * 4]    ; BGRA pixel: [B, G, R, A]
    pop rdx

    mov r15d, esi
    shr r15d, 24                ; alpha (0..255)
    cmp r15d, 255
    je .im_opaque
    ; Alpha blend over white: c_out = (c * a + 255 * (255 - a)) >> 8
    push r14
    push rax
    mov r14d, 255
    sub r14d, r15d
    imul r14d, 255              ; bg_term = 255 * (255 - a)
    ; R
    mov eax, esi
    shr eax, 16
    and eax, 0xFF
    imul eax, r15d
    add eax, r14d
    shr eax, 8
    mov [rdi + 0], al
    ; G
    mov eax, esi
    shr eax, 8
    and eax, 0xFF
    imul eax, r15d
    add eax, r14d
    shr eax, 8
    mov [rdi + 1], al
    ; B
    mov eax, esi
    and eax, 0xFF
    imul eax, r15d
    add eax, r14d
    shr eax, 8
    mov [rdi + 2], al
    pop rax
    pop r14
    jmp .im_px_adv

.im_opaque:
    mov byte [rdi + 2], sil     ; B
    shr esi, 8
    mov byte [rdi + 1], sil     ; G
    shr esi, 8
    mov byte [rdi + 0], sil     ; R
.im_px_adv:
    add qword [r12 + PBUF_LEN], 3
    inc edx
    jmp .im_x
.im_next_y:
    inc ecx
    jmp .im_y
.im_rgb_done:
    mov rdi, r12
    lea rsi, [rel s_stream_en]
    call _pb_cstr

    inc r14d
    jmp .emit_img_objs

    ; Emit Link Annotation Objects
.emit_link_objs:
    xor r14d, r14d
.lnk_obj_lp:
    cmp r14d, [rbp - 116]
    jae .emit_xref

    mov r15d, 7
    add r15d, [rbp - 112]
    add r15d, r14d              ; obj_id

    mov rax, [r12 + PBUF_LEN]
    mov [r13 + r15 * 8], rax

    mov rdi, r12
    mov rsi, r15
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_obj_hdr_t]
    call _pb_cstr
    mov rdi, r12
    lea rsi, [rel s_lnk_a]
    call _pb_cstr

    mov rax, r14
    shl rax, 5
    lea rbx, [rbp - 2464]
    add rbx, rax                ; PdfLinkEntry*

    mov rdi, r12
    movss xmm0, [rbx + PLNK_X0]
    call _pb_fixed2
    mov rdi, r12
    mov sil, ' '
    call _pb_byte
    mov rdi, r12
    movss xmm0, [rbx + PLNK_Y0]
    call _pb_fixed2
    mov rdi, r12
    mov sil, ' '
    call _pb_byte
    mov rdi, r12
    movss xmm0, [rbx + PLNK_X1]
    call _pb_fixed2
    mov rdi, r12
    mov sil, ' '
    call _pb_byte
    mov rdi, r12
    movss xmm0, [rbx + PLNK_Y1]
    call _pb_fixed2

    mov rdi, r12
    lea rsi, [rel s_lnk_b]
    call _pb_cstr
    mov rdi, r12
    mov rsi, [rbx + PLNK_URI_PTR]
    mov rdx, [rbx + PLNK_URI_LEN]
    call _pb_pdf_str
    mov rdi, r12
    lea rsi, [rel s_lnk_c]
    call _pb_cstr

    inc r14d
    jmp .lnk_obj_lp

    ; Emit xref table, trailer, startxref, %%EOF
.emit_xref:
    mov r15d, 7
    add r15d, [rbp - 112]
    add r15d, [rbp - 116]       ; total_objs

    mov rax, [r12 + PBUF_LEN]
    mov [rbp - 128], rax        ; xref_offset

    mov rdi, r12
    lea rsi, [rel s_xref_a]
    call _pb_cstr
    mov rdi, r12
    mov rsi, r15
    call _pb_u64
    mov rdi, r12
    mov sil, 10
    call _pb_byte
    mov rdi, r12
    lea rsi, [rel s_xref_free]
    call _pb_cstr

    mov r14d, 1
.xref_lp:
    cmp r14d, r15d
    jae .emit_trailer
    mov rdi, r12
    mov rsi, [r13 + r14 * 8]
    call _pb_u64_pad10
    mov rdi, r12
    lea rsi, [rel s_xref_used]
    call _pb_cstr
    inc r14d
    jmp .xref_lp

.emit_trailer:
    mov rdi, r12
    lea rsi, [rel s_trailer_a]
    call _pb_cstr
    mov rdi, r12
    mov rsi, r15
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_trailer_b]
    call _pb_cstr
    mov rdi, r12
    mov rsi, [rbp - 128]
    call _pb_u64
    mov rdi, r12
    lea rsi, [rel s_eof]
    call _pb_cstr

    ; Write PDF file to disk via raw Linux syscalls
    mov edi, AT_FDCWD
    mov rsi, [rbp - 56]
    mov edx, O_WRONLY | O_CREAT | O_TRUNC
    mov ecx, 0o644
    call sys_openat
    test rax, rax
    js .fail
    mov rbx, rax                ; fd

    mov rdi, rbx
    mov rsi, [r12 + PBUF_PTR]
    mov rdx, [r12 + PBUF_LEN]
    call sys_write_all
    mov r14, rax

    mov rdi, rbx
    call sys_close

    cmp r14, [r12 + PBUF_LEN]
    jne .fail
    xor ebx, ebx                ; success = 0
    jmp .cleanup

.fail:
    mov rbx, -1
.cleanup:
    mov rdi, [rbp - 80 + PBUF_PTR]
    test rdi, rdi
    jz .c_file
    mov rsi, PDF_STREAM_CAP
    call mem_free_pages
.c_file:
    mov rdi, [rbp - 104 + PBUF_PTR]
    test rdi, rdi
    jz .done
    mov rsi, PDF_FILE_CAP
    call mem_free_pages
.done:
    mov rax, rbx
    jmp .out
.ret_err:
    mov rax, -1
.out:
    add rsp, 3208
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
