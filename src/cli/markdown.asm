; src/cli/markdown.asm - Pure x86-64 CLI Markdown, Plain Text & Links Renderers
; Zero libc, zero external libraries.

%include "syscall.inc"
%include "abi.inc"

extern sys_write_all, mem_copy, url_resolve
extern dom_get_attr, dom_get_text_content

; Buffered output context (4160 bytes on stack)
%define OUT_FD          0       ; qword
%define OUT_POS         8       ; qword
%define OUT_NL_COUNT    16      ; dword (consecutive newlines emitted; init=2)
%define OUT_NEED_SP     20      ; dword (pending collapsed space)
%define OUT_IN_PRE      24      ; dword (preformatted nesting)
%define OUT_ANY         28      ; dword (1 if any output written)
%define OUT_MODE        32      ; dword (0=markdown, 1=text)
%define OUT_BUF         40      ; 4096 bytes
%define OUT_BUF_CAP     4096
%define OUT_CTX_SIZE    4160

section .rodata
md_attr_href:   db "href", 0
md_attr_src:    db "src", 0
md_attr_alt:    db "alt", 0
md_hashes:      db "###### "
md_fence_open:  db "```", 10
md_fence_close: db "```", 10, 10
md_hr:          db "---", 10, 10
md_bq:          db "> "
md_li:          db "- "
md_bold:        db "**"
md_td_sep:      db " | "
md_tr_open:     db "| "
md_link_mid:    db "]("
md_img_open:    db "!["
txt_td_sep:     db "  "

section .text

global cli_render_markdown, cli_render_text, cli_render_links

; ============================================================================
; Buffered writer helpers (rdi = OutCtx*)
; ============================================================================
out_flush:
    push rbx
    mov rbx, rdi
    mov rdx, [rbx + OUT_POS]
    test rdx, rdx
    jz .done
    mov rdi, [rbx + OUT_FD]
    lea rsi, [rbx + OUT_BUF]
    call sys_write_all
    mov qword [rbx + OUT_POS], 0
.done:
    pop rbx
    ret

; out_emit_byte(rdi=ctx, sil=raw_byte): appends single raw byte without UTF-8 recoding
out_emit_byte:
    mov rax, [rdi + OUT_POS]
    cmp rax, OUT_BUF_CAP
    jb .store
    push rdi
    push rsi
    call out_flush
    pop rsi
    pop rdi
    xor eax, eax
.store:
    mov [rdi + OUT_BUF + rax], sil
    inc rax
    mov [rdi + OUT_POS], rax
    mov dword [rdi + OUT_ANY], 1
    cmp sil, 10
    je .is_nl
    mov dword [rdi + OUT_NL_COUNT], 0
    ret
.is_nl:
    inc dword [rdi + OUT_NL_COUNT]
    mov dword [rdi + OUT_NEED_SP], 0
    ret

; out_put_raw_ch(rdi=ctx, sil=ch): encodes internal Latin-1/CP1252 bytes >= 0x80 to valid UTF-8
out_put_raw_ch:
    movzx eax, sil
    cmp eax, 0x80
    jb out_emit_byte
    cmp eax, 0xA0
    jae .utf8_latin1
    ; Special CP1252 punctuation emitted by html.asm
    cmp eax, 0x97               ; em-dash U+2014 -> E2 80 94
    je .u_mdash
    cmp eax, 0x96               ; en-dash U+2013 -> E2 80 93
    je .u_ndash
    cmp eax, 0x95               ; bullet  U+2022 -> E2 80 A2
    je .u_bull
    cmp eax, 0x80               ; euro    U+20AC -> E2 82 AC
    je .u_euro
    mov sil, ' '
    jmp out_emit_byte
.u_mdash:
    mov edx, 0x9480E2
    jmp .emit3
.u_ndash:
    mov edx, 0x9380E2
    jmp .emit3
.u_bull:
    mov edx, 0xA280E2
    jmp .emit3
.u_euro:
    mov edx, 0xAC82E2
.emit3:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, edx
    mov sil, r12b
    call out_emit_byte
    mov rdi, rbx
    mov eax, r12d
    shr eax, 8
    mov sil, al
    call out_emit_byte
    mov rdi, rbx
    mov eax, r12d
    shr eax, 16
    mov sil, al
    call out_emit_byte
    pop r12
    pop rbx
    ret
.utf8_latin1:
    ; U+00A0..U+00FF -> 2-byte UTF-8: [0xC0 | (b>>6), 0x80 | (b&0x3F)]
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, eax
    shr eax, 6
    or eax, 0xC0
    mov sil, al
    call out_emit_byte
    mov rdi, rbx
    mov eax, r12d
    and eax, 0x3F
    or eax, 0x80
    mov sil, al
    call out_emit_byte
    pop r12
    pop rbx
    ret

; out_put_raw(rdi=ctx, rsi=ptr, rdx=len)
out_put_raw:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
.loop:
    test r13, r13
    jz .done
    movzx esi, byte [r12]
    mov rdi, rbx
    call out_put_raw_ch
    inc r12
    dec r13
    jmp .loop
.done:
    pop r13
    pop r12
    pop rbx
    ret

; out_flush_space(rdi=ctx): emits pending collapsed space if not at start of line
out_flush_space:
    cmp dword [rdi + OUT_NEED_SP], 0
    je .done
    mov dword [rdi + OUT_NEED_SP], 0
    cmp dword [rdi + OUT_NL_COUNT], 0
    jne .done
    mov sil, ' '
    jmp out_put_raw_ch
.done:
    ret

; out_ensure_nl(rdi=ctx): ensures at least 1 newline (if any output has been written)
out_ensure_nl:
    cmp dword [rdi + OUT_ANY], 0
    je .done
    mov dword [rdi + OUT_NEED_SP], 0
    cmp dword [rdi + OUT_NL_COUNT], 1
    jae .done
    mov sil, 10
    jmp out_put_raw_ch
.done:
    ret

; out_ensure_blank(rdi=ctx): ensures blank line (\n\n) if any output has been written
out_ensure_blank:
    push rbx
    mov rbx, rdi
    cmp dword [rbx + OUT_ANY], 0
    je .done
    mov dword [rbx + OUT_NEED_SP], 0
.loop:
    cmp dword [rbx + OUT_NL_COUNT], 2
    jae .done
    mov rdi, rbx
    mov sil, 10
    call out_put_raw_ch
    jmp .loop
.done:
    pop rbx
    ret

; out_emit_text(rdi=ctx, rsi=ptr, rdx=len): collapses whitespace unless OUT_IN_PRE > 0
out_emit_text:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    cmp dword [rbx + OUT_IN_PRE], 0
    jne .pre_raw

.loop:
    test r13, r13
    jz .done
    movzx eax, byte [r12]
    cmp al, ' '
    jbe .ws
    ; Non-whitespace: emit pending space if needed
    push rax
    mov rdi, rbx
    call out_flush_space
    pop rax
    mov rdi, rbx
    mov esi, eax
    call out_put_raw_ch
    jmp .next
.ws:
    ; Mark space needed only if mid-line
    cmp dword [rbx + OUT_NL_COUNT], 0
    jne .next
    mov dword [rbx + OUT_NEED_SP], 1
.next:
    inc r12
    dec r13
    jmp .loop

.pre_raw:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call out_put_raw

.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: walk_children(rdi=doc, rsi=node_ptr, rdx=ctx)
; ============================================================================
walk_children:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rdx
    mov r13d, [rsi + NODE_FIRST_CHILD]
.loop:
    test r13d, r13d
    js .done
    mov rdi, rbx
    mov esi, r13d
    mov rdx, r12
    call walk_node
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r13d
    shl rcx, 7
    mov r13d, [rax + rcx + NODE_NEXT_SIBLING]
    jmp .loop
.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: walk_node(rdi=doc, rsi=node_idx, rdx=ctx)
; Handles both Markdown (OUT_MODE=0) and Plain Text (OUT_MODE=1).
; ============================================================================
walk_node:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp]=vp1, [rsp+8]=vl1, [rsp+16]=vp2, [rsp+24]=vl2
    mov rbx, rdi                ; doc
    mov r12d, esi               ; node_idx
    mov r13, rdx                ; ctx

    test r12d, r12d
    js .done
    cmp r12d, [rbx + DOC_NODE_COUNT]
    jae .done

    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r12d
    shl rcx, 7
    lea r14, [rax + rcx]        ; node_ptr

    ; Skip hidden nodes
    test dword [r14 + NODE_FLAGS], NFLAG_HIDDEN
    jnz .done

    mov eax, [r14 + NODE_TYPE]
    cmp eax, NODE_TEXT
    je .do_text
    cmp eax, NODE_DOCUMENT
    je .do_children

    ; Element node: skip metadata tags
    mov r15d, [r14 + NODE_TAG_ID]
    cmp r15d, TAG_HEAD
    je .done
    cmp r15d, TAG_STYLE
    je .done
    cmp r15d, TAG_SCRIPT
    je .done
    cmp r15d, TAG_TITLE
    je .done

    ; Dispatch by tag
    cmp r15d, TAG_H1
    jb .chk_p
    cmp r15d, TAG_H6
    jbe .do_heading

.chk_p:
    cmp r15d, TAG_P
    je .do_para
    cmp r15d, TAG_A
    je .do_a
    cmp r15d, TAG_B
    je .do_b
    cmp r15d, TAG_I
    je .do_i
    cmp r15d, TAG_CODE
    je .do_code
    cmp r15d, TAG_PRE
    je .do_pre
    cmp r15d, TAG_BLOCKQUOTE
    je .do_bq
    cmp r15d, TAG_LI
    je .do_li
    cmp r15d, TAG_HR
    je .do_hr
    cmp r15d, TAG_BR
    je .do_br
    cmp r15d, TAG_IMG
    je .do_img
    cmp r15d, TAG_TR
    je .do_tr
    cmp r15d, TAG_TD
    je .do_cell
    cmp r15d, TAG_TH
    je .do_cell

    ; Block containers -> newline separation
    cmp r15d, TAG_DIV
    je .do_block
    cmp r15d, TAG_SECTION
    je .do_block
    cmp r15d, TAG_ARTICLE
    je .do_block
    cmp r15d, TAG_MAIN
    je .do_block
    cmp r15d, TAG_HEADER
    je .do_block
    cmp r15d, TAG_NAV
    je .do_block
    cmp r15d, TAG_FOOTER
    je .do_block
    cmp r15d, TAG_UL
    je .do_block
    cmp r15d, TAG_OL
    je .do_block
    cmp r15d, TAG_TABLE
    je .do_block
    cmp r15d, TAG_FORM
    je .do_block
    cmp r15d, TAG_CENTER
    je .do_block
    jmp .do_children

.do_text:
    mov rdi, r13
    mov rsi, [r14 + NODE_TEXT_PTR]
    mov edx, [r14 + NODE_TEXT_LEN]
    call out_emit_text
    jmp .done

.do_heading:
    mov rdi, r13
    call out_ensure_blank
    cmp dword [r13 + OUT_MODE], 0
    jne .h_body
    ; Emit (r15d - TAG_H1 + 1) '#' chars + ' '
    mov ecx, r15d
    sub ecx, TAG_H1 - 1         ; 1..6
    mov rdi, r13
    lea rsi, [rel md_hashes]
    mov rdx, rcx
    call out_put_raw
    mov rdi, r13
    mov sil, ' '
    call out_put_raw_ch
.h_body:
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov rdi, r13
    call out_ensure_blank
    jmp .done

.do_para:
    mov rdi, r13
    call out_ensure_blank
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov rdi, r13
    call out_ensure_blank
    jmp .done

.do_block:
    mov rdi, r13
    call out_ensure_nl
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov rdi, r13
    call out_ensure_nl
    jmp .done

.do_a:
    cmp dword [r13 + OUT_MODE], 0
    jne .do_children
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel md_attr_href]
    mov ecx, 4
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .do_children
    cmp qword [rsp + 8], 0
    je .do_children

    mov rdi, r13
    call out_flush_space
    mov rdi, r13
    mov sil, '['
    call out_put_raw_ch
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov dword [r13 + OUT_NEED_SP], 0
    mov rdi, r13
    lea rsi, [rel md_link_mid]
    mov edx, 2
    call out_put_raw
    mov rdi, r13
    mov rsi, [rsp]
    mov rdx, [rsp + 8]
    call out_put_raw
    mov rdi, r13
    mov sil, ')'
    call out_put_raw_ch
    jmp .done

.do_b:
    cmp dword [r13 + OUT_MODE], 0
    jne .do_children
    mov rdi, r13
    call out_flush_space
    mov rdi, r13
    lea rsi, [rel md_bold]
    mov edx, 2
    call out_put_raw
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov dword [r13 + OUT_NEED_SP], 0
    mov rdi, r13
    lea rsi, [rel md_bold]
    mov edx, 2
    call out_put_raw
    jmp .done

.do_i:
    cmp dword [r13 + OUT_MODE], 0
    jne .do_children
    mov rdi, r13
    call out_flush_space
    mov rdi, r13
    mov sil, '*'
    call out_put_raw_ch
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov dword [r13 + OUT_NEED_SP], 0
    mov rdi, r13
    mov sil, '*'
    call out_put_raw_ch
    jmp .done

.do_code:
    cmp dword [r13 + OUT_MODE], 0
    jne .do_children
    cmp dword [r13 + OUT_IN_PRE], 0
    jne .do_children
    mov rdi, r13
    call out_flush_space
    mov rdi, r13
    mov sil, '`'
    call out_put_raw_ch
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov dword [r13 + OUT_NEED_SP], 0
    mov rdi, r13
    mov sil, '`'
    call out_put_raw_ch
    jmp .done

.do_pre:
    mov rdi, r13
    call out_ensure_blank
    cmp dword [r13 + OUT_MODE], 0
    jne .pre_body
    mov rdi, r13
    lea rsi, [rel md_fence_open]
    mov edx, 4
    call out_put_raw
.pre_body:
    inc dword [r13 + OUT_IN_PRE]
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    dec dword [r13 + OUT_IN_PRE]
    mov rdi, r13
    call out_ensure_nl
    cmp dword [r13 + OUT_MODE], 0
    jne .pre_end_txt
    mov rdi, r13
    lea rsi, [rel md_fence_close]
    mov edx, 5
    call out_put_raw
    jmp .done
.pre_end_txt:
    mov rdi, r13
    call out_ensure_blank
    jmp .done

.do_bq:
    mov rdi, r13
    call out_ensure_blank
    cmp dword [r13 + OUT_MODE], 0
    jne .bq_body
    mov rdi, r13
    lea rsi, [rel md_bq]
    mov edx, 2
    call out_put_raw
.bq_body:
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov rdi, r13
    call out_ensure_blank
    jmp .done

.do_li:
    mov rdi, r13
    call out_ensure_nl
    cmp dword [r13 + OUT_MODE], 0
    jne .li_txt
    mov rdi, r13
    lea rsi, [rel md_li]
    mov edx, 2
    call out_put_raw
    jmp .li_body
.li_txt:
    mov rdi, r13
    lea rsi, [rel md_li]
    mov edx, 2
    call out_put_raw
.li_body:
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov rdi, r13
    call out_ensure_nl
    jmp .done

.do_hr:
    mov rdi, r13
    call out_ensure_blank
    cmp dword [r13 + OUT_MODE], 0
    jne .hr_txt
    mov rdi, r13
    lea rsi, [rel md_hr]
    mov edx, 5
    call out_put_raw
    jmp .done
.hr_txt:
    jmp .done

.do_br:
    mov rdi, r13
    mov sil, 10
    call out_put_raw_ch
    jmp .done

.do_img:
    cmp dword [r13 + OUT_MODE], 0
    jne .done
    mov qword [rsp], 0
    mov qword [rsp + 8], 0
    mov qword [rsp + 16], 0
    mov qword [rsp + 24], 0
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel md_attr_alt]
    mov ecx, 3
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel md_attr_src]
    mov ecx, 3
    lea r8, [rsp + 16]
    lea r9, [rsp + 24]
    call dom_get_attr
    mov rax, [rsp + 8]
    or rax, [rsp + 24]
    jz .done
    mov rdi, r13
    call out_flush_space
    mov rdi, r13
    lea rsi, [rel md_img_open]
    mov edx, 2
    call out_put_raw
    cmp qword [rsp + 8], 0
    je .img_mid
    mov rdi, r13
    mov rsi, [rsp]
    mov rdx, [rsp + 8]
    call out_put_raw
.img_mid:
    mov rdi, r13
    lea rsi, [rel md_link_mid]
    mov edx, 2
    call out_put_raw
    cmp qword [rsp + 24], 0
    je .img_end
    mov rdi, r13
    mov rsi, [rsp + 16]
    mov rdx, [rsp + 24]
    call out_put_raw
.img_end:
    mov rdi, r13
    mov sil, ')'
    call out_put_raw_ch
    jmp .done

.do_tr:
    mov rdi, r13
    call out_ensure_nl
    cmp dword [r13 + OUT_MODE], 0
    jne .tr_body
    mov rdi, r13
    lea rsi, [rel md_tr_open]
    mov edx, 2
    call out_put_raw
.tr_body:
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov rdi, r13
    call out_ensure_nl
    jmp .done

.do_cell:
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children
    mov dword [r13 + OUT_NEED_SP], 0
    cmp dword [r13 + OUT_MODE], 0
    jne .cell_txt
    mov rdi, r13
    lea rsi, [rel md_td_sep]
    mov edx, 3
    call out_put_raw
    jmp .done
.cell_txt:
    mov rdi, r13
    lea rsi, [rel txt_td_sep]
    mov edx, 2
    call out_put_raw
    jmp .done

.do_children:
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r13
    call walk_children

.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: cli_render_common(rdi=doc_ptr, rsi=fd, edx=mode)
; ============================================================================
cli_render_common:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, OUT_CTX_SIZE
    mov rbx, rdi                ; doc
    mov r12, rsp                ; ctx

    mov [r12 + OUT_FD], rsi
    mov qword [r12 + OUT_POS], 0
    mov dword [r12 + OUT_NL_COUNT], 2
    mov dword [r12 + OUT_NEED_SP], 0
    mov dword [r12 + OUT_IN_PRE], 0
    mov dword [r12 + OUT_ANY], 0
    mov [r12 + OUT_MODE], edx

    mov esi, [rbx + DOC_BODY_NODE]
    test esi, esi
    jns .have_root
    xor esi, esi
.have_root:
    mov rdi, rbx
    mov rdx, r12
    call walk_node

    mov rdi, r12
    call out_ensure_nl
    mov rdi, r12
    call out_flush

    add rsp, OUT_CTX_SIZE
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; cli_render_markdown(rdi=doc_ptr, rsi=fd)
; ============================================================================
cli_render_markdown:
    xor edx, edx                ; mode = 0 (markdown)
    jmp cli_render_common

; ============================================================================
; cli_render_text(rdi=doc_ptr, rsi=fd)
; ============================================================================
cli_render_text:
    mov edx, 1                  ; mode = 1 (plain text)
    jmp cli_render_common

; ============================================================================
; cli_render_links(rdi=doc_ptr, rsi=fd)
; Outputs "<resolved_url>\t<link_text>\n" for each visible <a href="...">.
; ============================================================================
; Stack layout:
;   [rsp .. rsp+4159]: OutCtx (4160)
;   [rsp+4160 .. rsp+5183]: url_buf (1024)
;   [rsp+5184 .. rsp+5695]: text_buf (512)
;   [rsp+5696 .. rsp+5711]: href_ptr, href_len (16)
%define LNK_CTX     0
%define LNK_URL     4160
%define LNK_TXT     5184
%define LNK_HREF_P  5696
%define LNK_HREF_L  5704
%define LNK_FRAME   5712

cli_render_links:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, LNK_FRAME

    mov rbx, rdi                ; doc
    mov r12, rsp                ; ctx
    mov [r12 + OUT_FD], rsi
    mov qword [r12 + OUT_POS], 0
    mov dword [r12 + OUT_NL_COUNT], 2
    mov dword [r12 + OUT_NEED_SP], 0
    mov dword [r12 + OUT_IN_PRE], 0
    mov dword [r12 + OUT_ANY], 0

    mov r13d, [rbx + DOC_NODE_COUNT]
    xor r14d, r14d
.loop:
    cmp r14d, r13d
    jae .done
    mov rax, [rbx + DOC_NODES_PTR]
    mov rcx, r14
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    jne .next
    cmp dword [rax + rcx + NODE_TAG_ID], TAG_A
    jne .next
    test dword [rax + rcx + NODE_FLAGS], NFLAG_HIDDEN
    jnz .next

    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel md_attr_href]
    mov ecx, 4
    lea r8, [rsp + LNK_HREF_P]
    lea r9, [rsp + LNK_HREF_L]
    call dom_get_attr
    test eax, eax
    jz .next
    cmp qword [rsp + LNK_HREF_L], 0
    je .next

    ; Resolve href against DOC_BASE_URL_PTR if present
    mov rdi, [rbx + DOC_BASE_URL_PTR]
    test rdi, rdi
    jz .raw_href
    mov rsi, [rsp + LNK_HREF_P]
    mov rdx, [rsp + LNK_HREF_L]
    lea rcx, [rsp + LNK_URL]
    mov r8d, 1024
    call url_resolve
    mov rdi, r12
    lea rsi, [rsp + LNK_URL]
    mov rdx, rax
    call out_put_raw
    jmp .emit_tab
.raw_href:
    mov rdi, r12
    mov rsi, [rsp + LNK_HREF_P]
    mov rdx, [rsp + LNK_HREF_L]
    call out_put_raw

.emit_tab:
    mov rdi, r12
    mov sil, 9                  ; '\t'
    call out_put_raw_ch

    ; Extract link text, collapse whitespace to single spaces
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rsp + LNK_TXT]
    mov ecx, 512
    call dom_get_text_content
    mov r15, rax                ; text_len
    lea rsi, [rsp + LNK_TXT]
    xor rcx, rcx                ; idx
    xor edx, edx                ; emitted_any_char
    xor r8d, r8d                ; pending_space
.tloop:
    cmp rcx, r15
    jae .t_end
    movzx eax, byte [rsi + rcx]
    cmp al, ' '
    jbe .t_ws
    test r8d, r8d
    jz .t_ch
    push rsi
    push rcx
    push rdx
    push rax
    mov rdi, r12
    mov sil, ' '
    call out_put_raw_ch
    pop rax
    pop rdx
    pop rcx
    pop rsi
    xor r8d, r8d
.t_ch:
    push rsi
    push rcx
    push rdx
    push r8
    mov rdi, r12
    mov esi, eax
    call out_put_raw_ch
    pop r8
    pop rdx
    pop rcx
    pop rsi
    mov edx, 1
    jmp .t_next
.t_ws:
    test edx, edx
    jz .t_next
    mov r8d, 1
.t_next:
    inc rcx
    jmp .tloop
.t_end:
    mov rdi, r12
    mov sil, 10                 ; '\n'
    call out_put_raw_ch

.next:
    inc r14d
    jmp .loop

.done:
    mov rdi, r12
    call out_flush
    add rsp, LNK_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
