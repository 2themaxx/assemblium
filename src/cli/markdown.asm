; src/cli/markdown.asm - Pure x86-64 CLI Markdown, Plain Text & Links Renderers
; Zero libc, zero external libraries.

%include "syscall.inc"
%include "abi.inc"

extern sys_write_all, mem_copy, mem_alloc_pages, mem_free_pages
extern url_resolve, str_len, str_find_substr_ci, u64_to_dec
extern dom_get_attr, dom_get_text_content, dom_query_selector_all
extern a11y_build, a11y_format_text

; Buffered output context (4160 bytes on stack)
%define OUT_FD          0       ; qword
%define OUT_POS         8       ; qword
%define OUT_NL_COUNT    16      ; dword (consecutive newlines emitted; init=2)
%define OUT_NEED_SP     20      ; dword (pending collapsed space)
%define OUT_IN_PRE      24      ; dword (preformatted nesting)
%define OUT_ANY         28      ; dword (1 if any output written)
%define OUT_MODE        32      ; dword (0=markdown, 1=text)
%define OUT_MAIN_ONLY   36      ; dword (1=Readability main-content filter)
%define OUT_DST_PTR     40      ; qword (0=write to OUT_FD, non-zero=memory buf)
%define OUT_DST_CAP     48      ; qword
%define OUT_DST_LEN     56      ; qword
%define OUT_BUF         64      ; 4096 bytes
%define OUT_BUF_CAP     4096
%define OUT_CTX_SIZE    4160

section .rodata
md_attr_href:   db "href", 0
md_attr_src:    db "src", 0
md_attr_alt:    db "alt", 0
md_attr_class:  db "class", 0
md_attr_id:     db "id", 0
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
md_hex_lc:      db "0123456789abcdef"

; Length-prefixed boilerplate tokens for --main-only Readability filter (0-terminated)
md_bp_tokens:
    db 6, "cookie"
    db 6, "banner"
    db 7, "sidebar"
    db 6, "advert"
    db 5, "promo"
    db 10, "newsletter"
    db 5, "popup"
    db 5, "modal"
    db 0

; JSON output fragments for cli_render_json
j_url:          db '{"url":"', 0
j_final_url:    db '","final_url":"', 0
j_status:       db '","status":', 0
j_title:        db ',"title":"', 0
j_markdown:     db '","markdown":"', 0
j_links_open:   db '","links":[', 0
j_lnk_t:        db '{"text":"', 0
j_lnk_h:        db '","href":"', 0
j_lnk_end:      db '"}', 0
j_a11y:         db '],"a11y":"', 0
j_timing:       db '","timing_ms":', 0
j_close:        db '}', 0

section .text

global cli_render_markdown, cli_render_text, cli_render_links
global cli_render_markdown_ex, cli_render_select, cli_render_json

; ============================================================================
; Buffered writer helpers (rdi = OutCtx*)
; ============================================================================
out_flush:
    push rbx
    mov rbx, rdi
    mov rdx, [rbx + OUT_POS]
    test rdx, rdx
    jz .done
    mov rax, [rbx + OUT_DST_PTR]
    test rax, rax
    jnz .to_mem
    mov rdi, [rbx + OUT_FD]
    lea rsi, [rbx + OUT_BUF]
    call sys_write_all
    mov qword [rbx + OUT_POS], 0
    jmp .done
.to_mem:
    mov rcx, [rbx + OUT_DST_LEN]
    mov r8, [rbx + OUT_DST_CAP]
    cmp rcx, r8
    jae .mem_reset
    sub r8, rcx                 ; remaining cap
    cmp rdx, r8
    jbe .mem_cp
    mov rdx, r8
.mem_cp:
    push rdx
    lea rdi, [rax + rcx]
    lea rsi, [rbx + OUT_BUF]
    call mem_copy
    pop rdx
    add [rbx + OUT_DST_LEN], rdx
.mem_reset:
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

; out_put_raw_ch(rdi=ctx, sil=ch): DOM text nodes are already valid UTF-8, emit byte directly
out_put_raw_ch:
    jmp out_emit_byte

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
    cmp r15d, TAG_NOSCRIPT
    je .done

    ; Readability --main-only boilerplate filtering
    cmp dword [r13 + OUT_MAIN_ONLY], 0
    je .dispatch_tag
    cmp r15d, TAG_NAV
    je .done
    cmp r15d, TAG_FOOTER
    je .done
    cmp r15d, TAG_ASIDE
    je .done
    cmp r15d, TAG_HEADER
    je .do_header_h1_only
    ; Skip elements whose class or id contains boilerplate tokens
    mov rdi, rbx
    mov esi, r12d
    call md_is_boilerplate
    test eax, eax
    jnz .done

.dispatch_tag:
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

.do_header_h1_only:
    mov rdi, rbx
    mov esi, r12d
    mov rdx, r13
    call walk_header_h1_only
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
    mov dword [r12 + OUT_MAIN_ONLY], 0
    mov qword [r12 + OUT_DST_PTR], 0
    mov qword [r12 + OUT_DST_CAP], 0
    mov qword [r12 + OUT_DST_LEN], 0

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
    mov dword [r12 + OUT_MAIN_ONLY], 0
    mov qword [r12 + OUT_DST_PTR], 0
    mov qword [r12 + OUT_DST_CAP], 0
    mov qword [r12 + OUT_DST_LEN], 0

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

; ============================================================================
; Internal: md_match_bp_str(rdi=str, rsi=len) -> eax=1 if boilerplate token found
; ============================================================================
md_match_bp_str:
    test rdi, rdi
    jz .no
    test rsi, rsi
    jz .no
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    lea r13, [rel md_bp_tokens]
.lp:
    movzx ecx, byte [r13]
    test ecx, ecx
    jz .ret_no
    lea rdx, [r13 + 1]
    push rcx
    mov rdi, rbx
    mov rsi, r12
    call str_find_substr_ci
    pop rcx
    test rax, rax
    jns .ret_yes
    lea r13, [r13 + rcx + 1]
    jmp .lp
.ret_yes:
    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret
.ret_no:
    pop r13
    pop r12
    pop rbx
.no:
    xor eax, eax
    ret

; ============================================================================
; Internal: md_is_boilerplate(rdi=doc, esi=node_idx) -> eax=1 if class/id boilerplate
; ============================================================================
md_is_boilerplate:
    push rbx
    push r12
    sub rsp, 24                 ; [0]=vp, [8]=vl
    mov rbx, rdi
    mov r12d, esi

    ; Check class attribute
    lea rdx, [rel md_attr_class]
    mov ecx, 5
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .chk_id
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    call md_match_bp_str
    test eax, eax
    jnz .yes

.chk_id:
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel md_attr_id]
    mov ecx, 2
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .no
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    call md_match_bp_str
    test eax, eax
    jnz .yes
.no:
    xor eax, eax
    jmp .ret
.yes:
    mov eax, 1
.ret:
    add rsp, 24
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: walk_header_h1_only(rdi=doc, esi=node_idx, rdx=ctx)
; Walks inside a <header> element in --main-only mode, emitting only <h1> subtrees.
; ============================================================================
walk_header_h1_only:
    push rbx
    push r12
    push r13
    mov rbx, rdi                ; doc
    mov r12, rdx                ; ctx
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, esi
    shl rcx, 7
    mov r13d, [rax + rcx + NODE_FIRST_CHILD]
.lp:
    test r13d, r13d
    js .done
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r13d
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    jne .nxt
    test dword [rax + rcx + NODE_FLAGS], NFLAG_HIDDEN
    jnz .nxt
    cmp dword [rax + rcx + NODE_TAG_ID], TAG_H1
    je .emit_h1
    mov rdi, rbx
    mov esi, r13d
    mov rdx, r12
    call walk_header_h1_only
    jmp .nxt
.emit_h1:
    mov rdi, rbx
    mov esi, r13d
    mov rdx, r12
    call walk_node
.nxt:
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r13d
    shl rcx, 7
    mov r13d, [rax + rcx + NODE_NEXT_SIBLING]
    jmp .lp
.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: md_find_main_root(rdi=doc) -> eax=node_idx
; Prefers <main>, then <article> with >=80 chars of text; else DOC_BODY_NODE.
; ============================================================================
md_find_main_root:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 144                ; [0..127]=text probe buf
    mov rbx, rdi                ; doc
    mov r12d, -1                ; best_main
    mov r13d, -1                ; best_article
    mov r14d, [rbx + DOC_NODE_COUNT]
    xor r15d, r15d              ; idx = 0

.lp:
    cmp r15d, r14d
    jae .pick
    mov rax, [rbx + DOC_NODES_PTR]
    mov rcx, r15
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    jne .nxt
    test dword [rax + rcx + NODE_FLAGS], NFLAG_HIDDEN
    jnz .nxt
    mov edx, [rax + rcx + NODE_TAG_ID]
    cmp edx, TAG_MAIN
    je .chk_main
    cmp edx, TAG_ARTICLE
    je .chk_art
    jmp .nxt

.chk_main:
    cmp r12d, 0
    jge .nxt
    mov rdi, rbx
    mov esi, r15d
    mov rdx, rsp
    mov ecx, 128
    call dom_get_text_content
    cmp rax, 80
    jb .nxt
    mov r12d, r15d
    jmp .pick                   ; found substantial <main>!

.chk_art:
    cmp r13d, 0
    jge .nxt
    mov rdi, rbx
    mov esi, r15d
    mov rdx, rsp
    mov ecx, 128
    call dom_get_text_content
    cmp rax, 80
    jb .nxt
    mov r13d, r15d

.nxt:
    inc r15d
    jmp .lp

.pick:
    mov eax, r12d
    test eax, eax
    jns .ret
    mov eax, r13d
    test eax, eax
    jns .ret
    mov eax, [rbx + DOC_BODY_NODE]
    test eax, eax
    jns .ret
    xor eax, eax
.ret:
    add rsp, 144
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; cli_render_markdown_ex(rdi=doc_ptr, rsi=out_buf, rdx=cap, ecx=main_only_flag) -> rax=len
; ============================================================================
cli_render_markdown_ex:
    xor eax, eax
    test rdi, rdi
    jz .ret_fast
    test rsi, rsi
    jz .ret_fast
    test rdx, rdx
    jz .ret_fast

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, OUT_CTX_SIZE + 8   ; 3 pushes + rbp + ret = 40 -> +4168 = 4208 (16B aligned)
    mov rbx, rdi                ; doc
    mov r12, rsp                ; ctx
    mov r13d, ecx               ; main_only_flag

    mov qword [r12 + OUT_FD], -1
    mov qword [r12 + OUT_POS], 0
    mov dword [r12 + OUT_NL_COUNT], 2
    mov dword [r12 + OUT_NEED_SP], 0
    mov dword [r12 + OUT_IN_PRE], 0
    mov dword [r12 + OUT_ANY], 0
    mov dword [r12 + OUT_MODE], 0
    mov [r12 + OUT_MAIN_ONLY], r13d
    mov [r12 + OUT_DST_PTR], rsi
    lea rax, [rdx - 1]          ; reserve NUL byte
    mov [r12 + OUT_DST_CAP], rax
    mov qword [r12 + OUT_DST_LEN], 0

    test r13d, r13d
    jz .use_body
    mov rdi, rbx
    call md_find_main_root
    mov esi, eax
    jmp .do_walk
.use_body:
    mov esi, [rbx + DOC_BODY_NODE]
    test esi, esi
    jns .do_walk
    xor esi, esi
.do_walk:
    mov rdi, rbx
    mov rdx, r12
    call walk_node

    mov rdi, r12
    call out_ensure_nl
    mov rdi, r12
    call out_flush

    mov rax, [r12 + OUT_DST_LEN]
    mov rcx, [r12 + OUT_DST_PTR]
    mov byte [rcx + rax], 0

    add rsp, OUT_CTX_SIZE + 8
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_fast:
    ret

; ============================================================================
; Internal Buffer & JSON Helpers for cli_render_select / cli_render_json
; ============================================================================

; mdb_append(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax=new_pos
mdb_append:
    cmp rsi, rdx
    jae .full
    mov rax, rdx
    sub rax, rsi
    cmp r8, rax
    jbe .cp
    mov r8, rax
.cp:
    test r8, r8
    jz .full
    push rsi
    push r8
    sub rsp, 8
    lea rdi, [rdi + rsi]
    mov rsi, rcx
    mov rdx, r8
    call mem_copy
    add rsp, 8
    pop r8
    pop rsi
    lea rax, [rsi + r8]
    ret
.full:
    mov rax, rsi
    ret

; mdb_cstr(rdi=dst, rsi=pos, rdx=cap, rcx=cstr) -> rax=new_pos
mdb_cstr:
    push rdi
    push rsi
    push rdx
    push rcx
    sub rsp, 8
    mov rdi, rcx
    call str_len
    mov r8, rax
    add rsp, 8
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    jmp mdb_append

; mdb_ch(rdi=dst, rsi=pos, rdx=cap, cl=ch) -> rax=new_pos
mdb_ch:
    cmp rsi, rdx
    jae .full
    mov [rdi + rsi], cl
    lea rax, [rsi + 1]
    ret
.full:
    mov rax, rsi
    ret

; mdb_u64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax=new_pos
mdb_u64:
    push rbx
    push r12
    push r13
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov rdi, rcx
    mov rsi, rsp
    call u64_to_dec
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, rsp
    mov r8, rax
    call mdb_append
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; mdb_json_esc(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax=new_pos
mdb_json_esc:
    test rcx, rcx
    jz .ret_pos
    test r8, r8
    jz .ret_pos
    push rbx
    lea r11, [rel md_hex_lc]
    xor r9, r9
.lp:
    cmp r9, r8
    jae .done
    movzx eax, byte [rcx + r9]
    cmp al, '"'
    je .esc2
    cmp al, '\'
    je .esc2
    cmp al, 10
    je .en
    cmp al, 13
    je .er
    cmp al, 9
    je .et
    cmp al, 8
    je .eb
    cmp al, 12
    je .ef
    cmp al, 0x20
    jb .ectrl
    cmp rsi, rdx
    jae .done
    mov [rdi + rsi], al
    inc rsi
    jmp .nxt
.en:
    mov al, 'n'
    jmp .esc2
.er:
    mov al, 'r'
    jmp .esc2
.et:
    mov al, 't'
    jmp .esc2
.eb:
    mov al, 'b'
    jmp .esc2
.ef:
    mov al, 'f'
.esc2:
    lea r10, [rsi + 2]
    cmp r10, rdx
    ja .done
    mov byte [rdi + rsi], '\'
    mov [rdi + rsi + 1], al
    add rsi, 2
    jmp .nxt
.ectrl:
    lea r10, [rsi + 6]
    cmp r10, rdx
    ja .done
    mov byte [rdi + rsi], '\'
    mov byte [rdi + rsi + 1], 'u'
    mov byte [rdi + rsi + 2], '0'
    mov byte [rdi + rsi + 3], '0'
    mov ebx, eax
    shr ebx, 4
    and ebx, 15
    mov bl, [r11 + rbx]
    mov [rdi + rsi + 4], bl
    and eax, 15
    mov al, [r11 + rax]
    mov [rdi + rsi + 5], al
    add rsi, 6
.nxt:
    inc r9
    jmp .lp
.done:
    pop rbx
.ret_pos:
    mov rax, rsi
    ret

; mdb_collapse(rdi=src, rsi=src_len, rdx=dst, rcx=max_len) -> rax=out_len
mdb_collapse:
    xor rax, rax
    test rdi, rdi
    jz .done
    test rsi, rsi
    jz .done
    test rcx, rcx
    jz .done
    xor r8, r8
    xor r9d, r9d
.lp:
    cmp r8, rsi
    jae .done
    movzx r10d, byte [rdi + r8]
    inc r8
    cmp r10b, ' '
    jbe .ws
    test r9d, r9d
    jz .emit
    cmp rax, rcx
    jae .done
    mov byte [rdx + rax], ' '
    inc rax
    xor r9d, r9d
.emit:
    cmp rax, rcx
    jae .done
    mov [rdx + rax], r10b
    inc rax
    jmp .lp
.ws:
    test rax, rax
    jz .lp
    mov r9d, 1
    jmp .lp
.done:
    ret

; ============================================================================
; cli_render_select(rdi=doc_ptr, rsi=sel_cstr, rdx=out_buf, rcx=cap) -> rax=len
; Runs dom_query_selector_all (up to 4096 matches) and prints each matched
; element's trimmed text (plus " [href]" if <a>), one per line.
; ============================================================================
cli_render_select:
    xor eax, eax
    test rdi, rdi
    jz .ret_fast
    test rsi, rsi
    jz .ret_fast
    test rdx, rdx
    jz .ret_fast
    test rcx, rcx
    jz .ret_fast

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [0..1023]=raw_txt, [1024..2047]=trim_txt, [2048..3071]=url_buf,
    ;        [3072]=href_p, [3080]=href_l, [3088]=match_buf, [3096]=match_cnt,
    ;        [3104]=out_buf, [3112]=out_cap, [3120]=sel_cstr
    sub rsp, 3144               ; 5 pushes + rbp + ret = 56 -> +3144 = 3200 (16B aligned)

    mov rbx, rdi                ; doc
    mov [rsp + 3120], rsi       ; sel_cstr
    mov [rsp + 3104], rdx       ; out_buf
    lea rax, [rcx - 1]
    mov [rsp + 3112], rax       ; out_cap (reserve NUL)
    xor r12, r12                ; out_pos = 0

    ; Allocate 16 KB match array (4096 dwords)
    mov edi, 16384
    call mem_alloc_pages
    test rax, rax
    jz .finish_zero
    mov [rsp + 3088], rax       ; match_buf

    mov rdi, [rsp + 3120]
    call str_len
    mov rdx, rax                ; sel_len
    mov rdi, rbx                ; doc
    mov rsi, [rsp + 3120]       ; sel_ptr
    mov rcx, [rsp + 3088]       ; out_arr
    mov r8d, 4096               ; max_cnt
    call dom_query_selector_all
    mov [rsp + 3096], rax       ; match_cnt

    xor r13, r13                ; i = 0
.lp:
    cmp r13, [rsp + 3096]
    jae .free_buf
    mov rax, [rsp + 3088]
    mov r14d, [rax + r13*4]     ; node_idx

    ; Extract & trim text
    mov rdi, rbx
    mov esi, r14d
    mov rdx, rsp                ; raw_txt (1024)
    mov ecx, 1024
    call dom_get_text_content
    mov rdi, rsp
    mov rsi, rax
    lea rdx, [rsp + 1024]       ; trim_txt (1024)
    mov ecx, 1024
    call mdb_collapse
    mov r15, rax                ; trim_len

    test r15, r15
    jz .chk_a
    mov rdi, [rsp + 3104]
    mov rsi, r12
    mov rdx, [rsp + 3112]
    lea rcx, [rsp + 1024]
    mov r8, r15
    call mdb_append
    mov r12, rax

.chk_a:
    ; If <a> with href, append " [resolved_href]"
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r14d
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TAG_ID], TAG_A
    jne .nl
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel md_attr_href]
    mov ecx, 4
    lea r8, [rsp + 3072]
    lea r9, [rsp + 3080]
    call dom_get_attr
    test eax, eax
    jz .nl
    cmp qword [rsp + 3080], 0
    je .nl

    ; Resolve href if base URL present
    mov rdi, [rbx + DOC_BASE_URL_PTR]
    test rdi, rdi
    jz .raw_h
    mov rsi, [rsp + 3072]
    mov rdx, [rsp + 3080]
    lea rcx, [rsp + 2048]
    mov r8d, 1024
    call url_resolve
    lea rcx, [rsp + 2048]
    mov r8, rax
    jmp .emit_h
.raw_h:
    mov rcx, [rsp + 3072]
    mov r8, [rsp + 3080]
.emit_h:
    push rcx
    push r8
    test r15, r15
    jz .no_sp
    mov rdi, [rsp + 3104 + 16]
    mov rsi, r12
    mov rdx, [rsp + 3112 + 16]
    mov cl, ' '
    call mdb_ch
    mov r12, rax
.no_sp:
    mov rdi, [rsp + 3104 + 16]
    mov rsi, r12
    mov rdx, [rsp + 3112 + 16]
    mov cl, '['
    call mdb_ch
    pop r8
    pop rcx
    mov rdi, [rsp + 3104]
    mov rsi, rax
    mov rdx, [rsp + 3112]
    call mdb_append
    mov rdi, [rsp + 3104]
    mov rsi, rax
    mov rdx, [rsp + 3112]
    mov cl, ']'
    call mdb_ch
    mov r12, rax

.nl:
    mov rdi, [rsp + 3104]
    mov rsi, r12
    mov rdx, [rsp + 3112]
    mov cl, 10
    call mdb_ch
    mov r12, rax

    inc r13
    jmp .lp

.free_buf:
    mov rdi, [rsp + 3088]
    mov esi, 16384
    call mem_free_pages

.finish_zero:
    mov rdi, [rsp + 3104]
    mov byte [rdi + r12], 0
    mov rax, r12
    add rsp, 3144
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_fast:
    ret

; ============================================================================
; cli_render_json(rdi=bs_ptr, rsi=out_buf, rdx=cap) -> rax=len
; Emits JSON: {url, final_url, status, title, markdown, links, a11y, timing_ms}
; ============================================================================
cli_render_json:
    xor eax, eax
    test rdi, rdi
    jz .ret_fast
    test rsi, rsi
    jz .ret_fast
    cmp rdx, 16
    jb .ret_fast

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [0..1023]=url_buf, [1024..1535]=raw_txt, [1536..2047]=trim_txt,
    ;        [2048]=href_p, [2056]=href_l, [2064]=tmp_buf, [2072]=first_link
    sub rsp, 2088               ; 5 pushes + rbp + ret = 56 -> +2088 = 2144 (16B aligned)

    mov rbx, rdi                ; bs_ptr
    mov r12, rsi                ; out_buf
    lea r13, [rdx - 1]          ; out_cap (reserve NUL)
    xor r14, r14                ; out_pos = 0

    ; Allocate 128 KB temporary scratch buffer for markdown & a11y text
    mov edi, 131072
    call mem_alloc_pages
    mov [rsp + 2064], rax

    ; {"url":"<url>","final_url":"<url>","status":<status>,"title":"<title>"
    mov rdi, r12
    xor esi, esi
    mov rdx, r13
    lea rcx, [rel j_url]
    call mdb_cstr
    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rbx + BS_URL_BUF]
    mov r8d, [rbx + BS_URL_LEN]
    call mdb_json_esc
    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rel j_final_url]
    call mdb_cstr
    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rbx + BS_URL_BUF]
    mov r8d, [rbx + BS_URL_LEN]
    call mdb_json_esc
    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rel j_status]
    call mdb_cstr
    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    mov ecx, [rbx + BS_HTTP_STATUS]
    call mdb_u64
    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rel j_title]
    call mdb_cstr
    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    mov rcx, [rbx + BS_DOC + DOC_TITLE_PTR]
    mov r8d, [rbx + BS_DOC + DOC_TITLE_LEN]
    call mdb_json_esc
    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rel j_markdown]
    call mdb_cstr
    mov r14, rax

    ; "markdown":"<escaped markdown>"
    mov rsi, [rsp + 2064]
    test rsi, rsi
    jz .do_links
    lea rdi, [rbx + BS_DOC]
    mov edx, 131072
    mov ecx, [rbx + BS_MAIN_ONLY]
    call cli_render_markdown_ex
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    mov rcx, [rsp + 2064]
    mov r8, rax
    call mdb_json_esc
    mov r14, rax

.do_links:
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    lea rcx, [rel j_links_open]
    call mdb_cstr
    mov r14, rax

    mov qword [rsp + 2072], 0   ; emitted_links = 0
    xor r15d, r15d              ; node_idx = 0
.lnk_lp:
    cmp r15d, [rbx + BS_DOC + DOC_NODE_COUNT]
    jae .do_a11y
    mov rax, [rbx + BS_DOC + DOC_NODES_PTR]
    mov rcx, r15
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    jne .lnk_nxt
    cmp dword [rax + rcx + NODE_TAG_ID], TAG_A
    jne .lnk_nxt
    test dword [rax + rcx + NODE_FLAGS], NFLAG_HIDDEN
    jnz .lnk_nxt

    lea rdi, [rbx + BS_DOC]
    mov esi, r15d
    lea rdx, [rel md_attr_href]
    mov ecx, 4
    lea r8, [rsp + 2048]
    lea r9, [rsp + 2056]
    call dom_get_attr
    test eax, eax
    jz .lnk_nxt
    cmp qword [rsp + 2056], 0
    je .lnk_nxt

    cmp qword [rsp + 2072], 0
    je .lnk_no_c
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    mov cl, ','
    call mdb_ch
    mov r14, rax
.lnk_no_c:
    inc qword [rsp + 2072]

    ; {"text":"<trimmed text>","href":"<resolved href>"}
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    lea rcx, [rel j_lnk_t]
    call mdb_cstr
    mov r14, rax

    lea rdi, [rbx + BS_DOC]
    mov esi, r15d
    lea rdx, [rsp + 1024]
    mov ecx, 512
    call dom_get_text_content
    lea rdi, [rsp + 1024]
    mov rsi, rax
    lea rdx, [rsp + 1536]
    mov ecx, 512
    call mdb_collapse
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    lea rcx, [rsp + 1536]
    mov r8, rax
    call mdb_json_esc

    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rel j_lnk_h]
    call mdb_cstr
    mov r14, rax

    mov rdi, [rbx + BS_DOC + DOC_BASE_URL_PTR]
    test rdi, rdi
    jz .lnk_raw_h
    mov rsi, [rsp + 2048]
    mov rdx, [rsp + 2056]
    mov rcx, rsp
    mov r8d, 1024
    call url_resolve
    mov rcx, rsp
    mov r8, rax
    jmp .lnk_esc_h
.lnk_raw_h:
    mov rcx, [rsp + 2048]
    mov r8, [rsp + 2056]
.lnk_esc_h:
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    call mdb_json_esc
    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rel j_lnk_end]
    call mdb_cstr
    mov r14, rax

.lnk_nxt:
    inc r15d
    jmp .lnk_lp

.do_a11y:
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    lea rcx, [rel j_a11y]
    call mdb_cstr
    mov r14, rax

    mov rdi, [rsp + 2064]
    test rdi, rdi
    jz .do_timing
    lea rdi, [rbx + BS_DOC]
    lea rsi, [rbx + BS_LAYOUT]
    call a11y_build
    mov rdi, [rsp + 2064]
    mov esi, 131072
    call a11y_format_text
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    mov rcx, [rsp + 2064]
    mov r8d, eax
    call mdb_json_esc
    mov r14, rax

.do_timing:
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    lea rcx, [rel j_timing]
    call mdb_cstr
    mov r14, rax

    mov rax, [rbx + BS_LOAD_US]
    xor edx, edx
    mov rcx, 1000
    div rcx
    mov rdi, r12
    mov rsi, r14
    mov rdx, r13
    mov rcx, rax
    call mdb_u64

    mov rdi, r12
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rel j_close]
    call mdb_cstr
    mov r14, rax

    mov rdi, [rsp + 2064]
    test rdi, rdi
    jz .done_json
    mov esi, 131072
    call mem_free_pages

.done_json:
    mov byte [r12 + r14], 0
    mov rax, r14
    add rsp, 2088
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_fast:
    ret

%ifidn __OUTPUT_FORMAT__, elf64
section .note.GNU-stack noalloc noexec nowrite progbits
%endif
