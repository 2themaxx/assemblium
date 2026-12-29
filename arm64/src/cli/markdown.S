// Translated from src/cli/markdown.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/cli/markdown.asm - Pure x86-64 CLI Markdown, Plain Text & Links Renderers
// Zero libc, zero external libraries.

// Buffered output context (4160 bytes on stack)

.section .rodata, "a", %progbits
.balign 4
md_attr_href:
    .ascii "href"
    .byte 0
md_attr_src:
    .ascii "src"
    .byte 0
md_attr_alt:
    .ascii "alt"
    .byte 0
md_attr_class:
    .ascii "class"
    .byte 0
md_attr_id:
    .ascii "id"
    .byte 0
md_hashes:
    .ascii "###### "
md_fence_open:
    .ascii "```"
    .byte 10
md_fence_close:
    .ascii "```"
    .byte 10, 10
md_hr:
    .ascii "---"
    .byte 10, 10
md_bq:
    .ascii "> "
md_li:
    .ascii "- "
md_bold:
    .ascii "**"
md_td_sep:
    .ascii " | "
md_tr_open:
    .ascii "| "
md_link_mid:
    .ascii "]("
md_img_open:
    .ascii "!["
txt_td_sep:
    .ascii "  "
md_hex_lc:
    .ascii "0123456789abcdef"

// Length-prefixed boilerplate tokens for --main-only Readability filter (0-terminated)
md_bp_tokens:
    .byte 6
    .ascii "cookie"
    .byte 6
    .ascii "banner"
    .byte 7
    .ascii "sidebar"
    .byte 6
    .ascii "advert"
    .byte 5
    .ascii "promo"
    .byte 10
    .ascii "newsletter"
    .byte 5
    .ascii "popup"
    .byte 5
    .ascii "modal"
    .byte 0

// JSON output fragments for cli_render_json
j_url:
    .ascii "{\042url\042:\042"
    .byte 0
j_final_url:
    .ascii "\042,\042final_url\042:\042"
    .byte 0
j_status:
    .ascii "\042,\042status\042:"
    .byte 0
j_title:
    .ascii ",\042title\042:\042"
    .byte 0
j_markdown:
    .ascii "\042,\042markdown\042:\042"
    .byte 0
j_links_open:
    .ascii "\042,\042links\042:["
    .byte 0
j_lnk_t:
    .ascii "{\042text\042:\042"
    .byte 0
j_lnk_h:
    .ascii "\042,\042href\042:\042"
    .byte 0
j_lnk_end:
    .ascii "\042}"
    .byte 0
j_a11y:
    .ascii "],\042a11y\042:\042"
    .byte 0
j_timing:
    .ascii "\042,\042timing_ms\042:"
    .byte 0
j_close:
    .byte 0x7d, 0

.section .text, "ax", %progbits
.balign 16

.global cli_render_markdown
.global cli_render_text
.global cli_render_links
.global cli_render_markdown_ex
.global cli_render_select
.global cli_render_json

// ============================================================================
// Buffered writer helpers (rdi = OutCtx*)
// ============================================================================
out_flush:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x2, [x19, #8]    // mov rdx, [rbx + OUT_POS]
    cbz x2, out_flush.done
    ldr x8, [x19, #40]    // mov rax, [rbx + OUT_DST_PTR]
    cbnz x8, out_flush.to_mem
    ldr x0, [x19]    // mov rdi, [rbx + OUT_FD]
    add x1, x19, #64    // lea rsi, [rbx + OUT_BUF]
    call sys_write_all
    str xzr, [x19, #8]    // mov qword [rbx + OUT_POS], 0
    b out_flush.done
out_flush.to_mem:
    ldr x3, [x19, #56]    // mov rcx, [rbx + OUT_DST_LEN]
    ldr x4, [x19, #48]    // mov r8, [rbx + OUT_DST_CAP]
    cmp x3, x4
    b.hs out_flush.mem_reset
    sub x4, x4, x3    // remaining cap
    cmp x2, x4
    b.ls out_flush.mem_cp
    mov x2, x4
out_flush.mem_cp:
    str x2, [x28, #-8]!
    add x0, x8, x3
    add x1, x19, #64    // lea rsi, [rbx + OUT_BUF]
    call mem_copy
    ldr x2, [x28], #8
    ldr x14, [x19, #56]    // add [rbx + OUT_DST_LEN], rdx
    add x14, x14, x2
    str x14, [x19, #56]
out_flush.mem_reset:
    str xzr, [x19, #8]    // mov qword [rbx + OUT_POS], 0
out_flush.done:
    ldr x19, [x28], #8
    return

// out_emit_byte(rdi=ctx, sil=raw_byte): appends single raw byte without UTF-8 recoding
out_emit_byte:
    ldr x8, [x0, #8]    // mov rax, [rdi + OUT_POS]
    cmp x8, #4096    // cmp rax, OUT_BUF_CAP
    b.lo out_emit_byte.store
    stp x1, x0, [x28, #-16]!
    call out_flush
    ldp x1, x0, [x28], #16
    mov w8, #0
out_emit_byte.store:
    add x16, x0, x8    // mov [rdi + OUT_BUF + rax], sil
    strb w1, [x16, #64]
    add x8, x8, #1
    str x8, [x0, #8]    // mov [rdi + OUT_POS], rax
    mov w14, #1    // mov dword [rdi + OUT_ANY], 1
    str w14, [x0, #28]
    and w14, w1, #0xff
    cmp w14, #10
    b.eq out_emit_byte.is_nl
    str wzr, [x0, #16]    // mov dword [rdi + OUT_NL_COUNT], 0
    return
out_emit_byte.is_nl:
    ldr w14, [x0, #16]    // inc dword [rdi + OUT_NL_COUNT]
    add w14, w14, #1
    str w14, [x0, #16]
    str wzr, [x0, #20]    // mov dword [rdi + OUT_NEED_SP], 0
    return

// out_put_raw_ch(rdi=ctx, sil=ch): DOM text nodes are already valid UTF-8, emit byte directly
out_put_raw_ch:
    b out_emit_byte

// out_put_raw(rdi=ctx, rsi=ptr, rdx=len)
out_put_raw:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
out_put_raw.loop:
    cbz x22, out_put_raw.done
    ldrb w1, [x21]
    mov x0, x19
    call out_put_raw_ch
    add x21, x21, #1
    sub x22, x22, #1
    b out_put_raw.loop
out_put_raw.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// out_flush_space(rdi=ctx): emits pending collapsed space if not at start of line
out_flush_space:
    // cmp dword [rdi + OUT_NEED_SP], 0
    ldr w14, [x0, #20]
    cbz w14, out_flush_space.done
    str wzr, [x0, #20]    // mov dword [rdi + OUT_NEED_SP], 0
    // cmp dword [rdi + OUT_NL_COUNT], 0
    ldr w14, [x0, #16]
    cbnz w14, out_flush_space.done
    mov w14, #32
    bfi x1, x14, #0, #8
    b out_put_raw_ch
out_flush_space.done:
    return

// out_ensure_nl(rdi=ctx): ensures at least 1 newline (if any output has been written)
out_ensure_nl:
    // cmp dword [rdi + OUT_ANY], 0
    ldr w14, [x0, #28]
    cbz w14, out_ensure_nl.done
    str wzr, [x0, #20]    // mov dword [rdi + OUT_NEED_SP], 0
    ldr w14, [x0, #16]    // cmp dword [rdi + OUT_NL_COUNT], 1
    cmp w14, #1
    b.hs out_ensure_nl.done
    mov w14, #10
    bfi x1, x14, #0, #8
    b out_put_raw_ch
out_ensure_nl.done:
    return

// out_ensure_blank(rdi=ctx): ensures blank line (\n\n) if any output has been written
out_ensure_blank:
    str x19, [x28, #-8]!
    mov x19, x0
    // cmp dword [rbx + OUT_ANY], 0
    ldr w14, [x19, #28]
    cbz w14, out_ensure_blank.done
    str wzr, [x19, #20]    // mov dword [rbx + OUT_NEED_SP], 0
out_ensure_blank.loop:
    ldr w14, [x19, #16]    // cmp dword [rbx + OUT_NL_COUNT], 2
    cmp w14, #2
    b.hs out_ensure_blank.done
    mov x0, x19
    mov w14, #10
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    b out_ensure_blank.loop
out_ensure_blank.done:
    ldr x19, [x28], #8
    return

// out_emit_text(rdi=ctx, rsi=ptr, rdx=len): collapses whitespace unless OUT_IN_PRE > 0
out_emit_text:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2

    // cmp dword [rbx + OUT_IN_PRE], 0
    ldr w14, [x19, #24]
    cbnz w14, out_emit_text.pre_raw

out_emit_text.loop:
    cbz x22, out_emit_text.done
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls out_emit_text.ws
// Non-whitespace: emit pending space if needed
    str x8, [x28, #-8]!
    mov x0, x19
    call out_flush_space
    ldr x8, [x28], #8
    mov x0, x19
    mov w1, w8
    call out_put_raw_ch
    b out_emit_text.next
out_emit_text.ws:
// Mark space needed only if mid-line
    // cmp dword [rbx + OUT_NL_COUNT], 0
    ldr w14, [x19, #16]
    cbnz w14, out_emit_text.next
    mov w14, #1    // mov dword [rbx + OUT_NEED_SP], 1
    str w14, [x19, #20]
out_emit_text.next:
    add x21, x21, #1
    sub x22, x22, #1
    b out_emit_text.loop

out_emit_text.pre_raw:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call out_put_raw

out_emit_text.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: walk_children(rdi=doc, rsi=node_ptr, rdx=ctx)
// ============================================================================
walk_children:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x2
    ldr w22, [x1, #12]    // mov r13d, [rsi + NODE_FIRST_CHILD]
walk_children.loop:
    cmp w22, #0
    b.mi walk_children.done
    mov x0, x19
    mov w1, w22
    mov x2, x21
    call walk_node
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    add x16, x8, x3    // mov r13d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w22, [x16, #20]
    b walk_children.loop
walk_children.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: walk_node(rdi=doc, rsi=node_idx, rdx=ctx)
// Handles both Markdown (OUT_MODE=0) and Plain Text (OUT_MODE=1).
// ============================================================================
walk_node:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [rsp]=vp1, [rsp+8]=vl1, [rsp+16]=vp2, [rsp+24]=vl2
    mov x19, x0    // doc
    mov w21, w1    // node_idx
    mov x22, x2    // ctx

    cmp w21, #0
    b.mi walk_node.done
    ldr w15, [x19, #32]    // cmp r12d, [rbx + DOC_NODE_COUNT]
    cmp w21, w15
    b.hs walk_node.done

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x23, x8, x3    // node_ptr

// Skip hidden nodes
    ldr w14, [x23, #36]    // test dword [r14 + NODE_FLAGS], NFLAG_HIDDEN
    tst w14, #0x1
    b.ne walk_node.done

    ldr w8, [x23]    // mov eax, [r14 + NODE_TYPE]
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.eq walk_node.do_text
    cmp w8, #3    // cmp eax, NODE_DOCUMENT
    b.eq walk_node.do_children

// Element node: skip metadata tags
    ldr w24, [x23, #4]    // mov r15d, [r14 + NODE_TAG_ID]
    cmp w24, #2    // cmp r15d, TAG_HEAD
    b.eq walk_node.done
    cmp w24, #4    // cmp r15d, TAG_STYLE
    b.eq walk_node.done
    cmp w24, #5    // cmp r15d, TAG_SCRIPT
    b.eq walk_node.done
    cmp w24, #3    // cmp r15d, TAG_TITLE
    b.eq walk_node.done
    cmp w24, #60    // cmp r15d, TAG_NOSCRIPT
    b.eq walk_node.done

// Readability --main-only boilerplate filtering
    // cmp dword [r13 + OUT_MAIN_ONLY], 0
    ldr w14, [x22, #36]
    cbz w14, walk_node.dispatch_tag
    cmp w24, #19    // cmp r15d, TAG_NAV
    b.eq walk_node.done
    cmp w24, #20    // cmp r15d, TAG_FOOTER
    b.eq walk_node.done
    cmp w24, #59    // cmp r15d, TAG_ASIDE
    b.eq walk_node.done
    cmp w24, #18    // cmp r15d, TAG_HEADER
    b.eq walk_node.do_header_h1_only
// Skip elements whose class or id contains boilerplate tokens
    mov x0, x19
    mov w1, w21
    call md_is_boilerplate
    cbnz w8, walk_node.done

walk_node.dispatch_tag:
// Dispatch by tag
    cmp w24, #7    // cmp r15d, TAG_H1
    b.lo walk_node.chk_p
    cmp w24, #12    // cmp r15d, TAG_H6
    b.ls walk_node.do_heading

walk_node.chk_p:
    cmp w24, #13    // cmp r15d, TAG_P
    b.eq walk_node.do_para
    cmp w24, #21    // cmp r15d, TAG_A
    b.eq walk_node.do_a
    cmp w24, #28    // cmp r15d, TAG_B
    b.eq walk_node.do_b
    cmp w24, #29    // cmp r15d, TAG_I
    b.eq walk_node.do_i
    cmp w24, #26    // cmp r15d, TAG_CODE
    b.eq walk_node.do_code
    cmp w24, #25    // cmp r15d, TAG_PRE
    b.eq walk_node.do_pre
    cmp w24, #27    // cmp r15d, TAG_BLOCKQUOTE
    b.eq walk_node.do_bq
    cmp w24, #24    // cmp r15d, TAG_LI
    b.eq walk_node.do_li
    cmp w24, #30    // cmp r15d, TAG_HR
    b.eq walk_node.do_hr
    cmp w24, #31    // cmp r15d, TAG_BR
    b.eq walk_node.do_br
    cmp w24, #36    // cmp r15d, TAG_IMG
    b.eq walk_node.do_img
    cmp w24, #33    // cmp r15d, TAG_TR
    b.eq walk_node.do_tr
    cmp w24, #35    // cmp r15d, TAG_TD
    b.eq walk_node.do_cell
    cmp w24, #34    // cmp r15d, TAG_TH
    b.eq walk_node.do_cell

// Block containers -> newline separation
    cmp w24, #14    // cmp r15d, TAG_DIV
    b.eq walk_node.do_block
    cmp w24, #15    // cmp r15d, TAG_SECTION
    b.eq walk_node.do_block
    cmp w24, #16    // cmp r15d, TAG_ARTICLE
    b.eq walk_node.do_block
    cmp w24, #17    // cmp r15d, TAG_MAIN
    b.eq walk_node.do_block
    cmp w24, #18    // cmp r15d, TAG_HEADER
    b.eq walk_node.do_block
    cmp w24, #19    // cmp r15d, TAG_NAV
    b.eq walk_node.do_block
    cmp w24, #20    // cmp r15d, TAG_FOOTER
    b.eq walk_node.do_block
    cmp w24, #22    // cmp r15d, TAG_UL
    b.eq walk_node.do_block
    cmp w24, #23    // cmp r15d, TAG_OL
    b.eq walk_node.do_block
    cmp w24, #32    // cmp r15d, TAG_TABLE
    b.eq walk_node.do_block
    cmp w24, #38    // cmp r15d, TAG_FORM
    b.eq walk_node.do_block
    cmp w24, #42    // cmp r15d, TAG_CENTER
    b.eq walk_node.do_block
    b walk_node.do_children

walk_node.do_text:
    mov x0, x22
    ldr x1, [x23, #24]    // mov rsi, [r14 + NODE_TEXT_PTR]
    ldr w2, [x23, #32]    // mov edx, [r14 + NODE_TEXT_LEN]
    call out_emit_text
    b walk_node.done

walk_node.do_heading:
    mov x0, x22
    call out_ensure_blank
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.h_body
// Emit (r15d - TAG_H1 + 1) '#' chars + ' '
    mov w3, w24
    sub w3, w3, #6    // sub ecx, TAG_H1 - 1  ; 1..6
    mov x0, x22
    adrp x1, md_hashes
    add x1, x1, :lo12:md_hashes
    mov x2, x3
    call out_put_raw
    mov x0, x22
    mov w14, #32
    bfi x1, x14, #0, #8
    call out_put_raw_ch
walk_node.h_body:
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    mov x0, x22
    call out_ensure_blank
    b walk_node.done

walk_node.do_para:
    mov x0, x22
    call out_ensure_blank
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    mov x0, x22
    call out_ensure_blank
    b walk_node.done

walk_node.do_block:
    mov x0, x22
    call out_ensure_nl
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    mov x0, x22
    call out_ensure_nl
    b walk_node.done

walk_node.do_a:
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.do_children
    mov x0, x19
    mov w1, w21
    adrp x2, md_attr_href
    add x2, x2, :lo12:md_attr_href
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, walk_node.do_children
    ldr x14, [x28, #8]
    cbz x14, walk_node.do_children

    mov x0, x22
    call out_flush_space
    mov x0, x22
    mov w14, #91
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    str wzr, [x22, #20]    // mov dword [r13 + OUT_NEED_SP], 0
    mov x0, x22
    adrp x1, md_link_mid
    add x1, x1, :lo12:md_link_mid
    mov w2, #2
    call out_put_raw
    mov x0, x22
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call out_put_raw
    mov x0, x22
    mov w14, #41
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    b walk_node.done

walk_node.do_b:
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.do_children
    mov x0, x22
    call out_flush_space
    mov x0, x22
    adrp x1, md_bold
    add x1, x1, :lo12:md_bold
    mov w2, #2
    call out_put_raw
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    str wzr, [x22, #20]    // mov dword [r13 + OUT_NEED_SP], 0
    mov x0, x22
    adrp x1, md_bold
    add x1, x1, :lo12:md_bold
    mov w2, #2
    call out_put_raw
    b walk_node.done

walk_node.do_i:
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.do_children
    mov x0, x22
    call out_flush_space
    mov x0, x22
    mov w14, #42
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    str wzr, [x22, #20]    // mov dword [r13 + OUT_NEED_SP], 0
    mov x0, x22
    mov w14, #42
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    b walk_node.done

walk_node.do_code:
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.do_children
    // cmp dword [r13 + OUT_IN_PRE], 0
    ldr w14, [x22, #24]
    cbnz w14, walk_node.do_children
    mov x0, x22
    call out_flush_space
    mov x0, x22
    mov w14, #96
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    str wzr, [x22, #20]    // mov dword [r13 + OUT_NEED_SP], 0
    mov x0, x22
    mov w14, #96
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    b walk_node.done

walk_node.do_pre:
    mov x0, x22
    call out_ensure_blank
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.pre_body
    mov x0, x22
    adrp x1, md_fence_open
    add x1, x1, :lo12:md_fence_open
    mov w2, #4
    call out_put_raw
walk_node.pre_body:
    ldr w14, [x22, #24]    // inc dword [r13 + OUT_IN_PRE]
    add w14, w14, #1
    str w14, [x22, #24]
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    ldr w14, [x22, #24]    // dec dword [r13 + OUT_IN_PRE]
    sub w14, w14, #1
    str w14, [x22, #24]
    mov x0, x22
    call out_ensure_nl
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.pre_end_txt
    mov x0, x22
    adrp x1, md_fence_close
    add x1, x1, :lo12:md_fence_close
    mov w2, #5
    call out_put_raw
    b walk_node.done
walk_node.pre_end_txt:
    mov x0, x22
    call out_ensure_blank
    b walk_node.done

walk_node.do_bq:
    mov x0, x22
    call out_ensure_blank
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.bq_body
    mov x0, x22
    adrp x1, md_bq
    add x1, x1, :lo12:md_bq
    mov w2, #2
    call out_put_raw
walk_node.bq_body:
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    mov x0, x22
    call out_ensure_blank
    b walk_node.done

walk_node.do_li:
    mov x0, x22
    call out_ensure_nl
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.li_txt
    mov x0, x22
    adrp x1, md_li
    add x1, x1, :lo12:md_li
    mov w2, #2
    call out_put_raw
    b walk_node.li_body
walk_node.li_txt:
    mov x0, x22
    adrp x1, md_li
    add x1, x1, :lo12:md_li
    mov w2, #2
    call out_put_raw
walk_node.li_body:
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    mov x0, x22
    call out_ensure_nl
    b walk_node.done

walk_node.do_hr:
    mov x0, x22
    call out_ensure_blank
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.hr_txt
    mov x0, x22
    adrp x1, md_hr
    add x1, x1, :lo12:md_hr
    mov w2, #5
    call out_put_raw
    b walk_node.done
walk_node.hr_txt:
    b walk_node.done

walk_node.do_br:
    mov x0, x22
    mov w14, #10
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    b walk_node.done

walk_node.do_img:
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.done
    str xzr, [x28]
    str xzr, [x28, #8]
    str xzr, [x28, #16]
    str xzr, [x28, #24]
    mov x0, x19
    mov w1, w21
    adrp x2, md_attr_alt
    add x2, x2, :lo12:md_attr_alt
    mov w3, #3
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    mov x0, x19
    mov w1, w21
    adrp x2, md_attr_src
    add x2, x2, :lo12:md_attr_src
    mov w3, #3
    add x4, x28, #16
    add x5, x28, #24
    call dom_get_attr
    ldr x8, [x28, #8]
    ldr x15, [x28, #24]
    orr x8, x8, x15
    cmp x8, #0
    b.eq walk_node.done
    mov x0, x22
    call out_flush_space
    mov x0, x22
    adrp x1, md_img_open
    add x1, x1, :lo12:md_img_open
    mov w2, #2
    call out_put_raw
    ldr x14, [x28, #8]
    cbz x14, walk_node.img_mid
    mov x0, x22
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call out_put_raw
walk_node.img_mid:
    mov x0, x22
    adrp x1, md_link_mid
    add x1, x1, :lo12:md_link_mid
    mov w2, #2
    call out_put_raw
    ldr x14, [x28, #24]
    cbz x14, walk_node.img_end
    mov x0, x22
    ldr x1, [x28, #16]
    ldr x2, [x28, #24]
    call out_put_raw
walk_node.img_end:
    mov x0, x22
    mov w14, #41
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    b walk_node.done

walk_node.do_tr:
    mov x0, x22
    call out_ensure_nl
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.tr_body
    mov x0, x22
    adrp x1, md_tr_open
    add x1, x1, :lo12:md_tr_open
    mov w2, #2
    call out_put_raw
walk_node.tr_body:
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    mov x0, x22
    call out_ensure_nl
    b walk_node.done

walk_node.do_cell:
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children
    str wzr, [x22, #20]    // mov dword [r13 + OUT_NEED_SP], 0
    // cmp dword [r13 + OUT_MODE], 0
    ldr w14, [x22, #32]
    cbnz w14, walk_node.cell_txt
    mov x0, x22
    adrp x1, md_td_sep
    add x1, x1, :lo12:md_td_sep
    mov w2, #3
    call out_put_raw
    b walk_node.done
walk_node.cell_txt:
    mov x0, x22
    adrp x1, txt_td_sep
    add x1, x1, :lo12:txt_td_sep
    mov w2, #2
    call out_put_raw
    b walk_node.done

walk_node.do_header_h1_only:
    mov x0, x19
    mov w1, w21
    mov x2, x22
    call walk_header_h1_only
    b walk_node.done

walk_node.do_children:
    mov x0, x19
    mov x1, x23
    mov x2, x22
    call walk_children

walk_node.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: cli_render_common(rdi=doc_ptr, rsi=fd, edx=mode)
// ============================================================================
cli_render_common:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #4096    // sub rsp, OUT_CTX_SIZE
    sub x28, x28, #64
    mov x19, x0    // doc
    mov x21, x28    // ctx

    str x1, [x21]    // mov [r12 + OUT_FD], rsi
    str xzr, [x21, #8]    // mov qword [r12 + OUT_POS], 0
    mov w14, #2    // mov dword [r12 + OUT_NL_COUNT], 2
    str w14, [x21, #16]
    str wzr, [x21, #20]    // mov dword [r12 + OUT_NEED_SP], 0
    str wzr, [x21, #24]    // mov dword [r12 + OUT_IN_PRE], 0
    str wzr, [x21, #28]    // mov dword [r12 + OUT_ANY], 0
    str w2, [x21, #32]    // mov [r12 + OUT_MODE], edx
    str wzr, [x21, #36]    // mov dword [r12 + OUT_MAIN_ONLY], 0
    str xzr, [x21, #40]    // mov qword [r12 + OUT_DST_PTR], 0
    str xzr, [x21, #48]    // mov qword [r12 + OUT_DST_CAP], 0
    str xzr, [x21, #56]    // mov qword [r12 + OUT_DST_LEN], 0

    ldr w1, [x19, #68]    // mov esi, [rbx + DOC_BODY_NODE]
    cmp w1, #0
    b.pl cli_render_common.have_root
    mov w1, #0
cli_render_common.have_root:
    mov x0, x19
    mov x2, x21
    call walk_node

    mov x0, x21
    call out_ensure_nl
    mov x0, x21
    call out_flush

    add x28, x28, #4096    // add rsp, OUT_CTX_SIZE
    add x28, x28, #64
    ldp x21, x19, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// cli_render_markdown(rdi=doc_ptr, rsi=fd)
// ============================================================================
cli_render_markdown:
    mov w2, #0    // mode = 0 (markdown)
    b cli_render_common

// ============================================================================
// cli_render_text(rdi=doc_ptr, rsi=fd)
// ============================================================================
cli_render_text:
    mov w2, #1    // mode = 1 (plain text)
    b cli_render_common

// ============================================================================
// cli_render_links(rdi=doc_ptr, rsi=fd)
// Outputs "<resolved_url>\t<link_text>\n" for each visible <a href="...">.
// ============================================================================
// Stack layout:
//   [rsp .. rsp+4159]: OutCtx (4160)
//   [rsp+4160 .. rsp+5183]: url_buf (1024)
//   [rsp+5184 .. rsp+5695]: text_buf (512)
//   [rsp+5696 .. rsp+5711]: href_ptr, href_len (16)

cli_render_links:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #4096    // sub rsp, LNK_FRAME
    sub x28, x28, #1616

    mov x19, x0    // doc
    mov x21, x28    // ctx
    str x1, [x21]    // mov [r12 + OUT_FD], rsi
    str xzr, [x21, #8]    // mov qword [r12 + OUT_POS], 0
    mov w14, #2    // mov dword [r12 + OUT_NL_COUNT], 2
    str w14, [x21, #16]
    str wzr, [x21, #20]    // mov dword [r12 + OUT_NEED_SP], 0
    str wzr, [x21, #24]    // mov dword [r12 + OUT_IN_PRE], 0
    str wzr, [x21, #28]    // mov dword [r12 + OUT_ANY], 0
    str wzr, [x21, #36]    // mov dword [r12 + OUT_MAIN_ONLY], 0
    str xzr, [x21, #40]    // mov qword [r12 + OUT_DST_PTR], 0
    str xzr, [x21, #48]    // mov qword [r12 + OUT_DST_CAP], 0
    str xzr, [x21, #56]    // mov qword [r12 + OUT_DST_LEN], 0

    ldr w22, [x19, #32]    // mov r13d, [rbx + DOC_NODE_COUNT]
    mov w23, #0
cli_render_links.loop:
    cmp w23, w22
    b.hs cli_render_links.done
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    mov x3, x23
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne cli_render_links.next
    add x16, x8, x3    // cmp dword [rax + rcx + NODE_TAG_ID], TAG_A
    ldr w14, [x16, #4]
    cmp w14, #21
    b.ne cli_render_links.next
    add x16, x8, x3    // test dword [rax + rcx + NODE_FLAGS], NFLAG_HIDDEN
    ldr w14, [x16, #36]
    tst w14, #0x1
    b.ne cli_render_links.next

    mov x0, x19
    mov w1, w23
    adrp x2, md_attr_href
    add x2, x2, :lo12:md_attr_href
    mov w3, #4
    add x4, x28, #4096    // lea r8, [rsp + LNK_HREF_P]
    add x4, x4, #1600
    add x5, x28, #4096    // lea r9, [rsp + LNK_HREF_L]
    add x5, x5, #1608
    call dom_get_attr
    cbz w8, cli_render_links.next
    // cmp qword [rsp + LNK_HREF_L], 0
    ldr x14, [x28, #5704]
    cbz x14, cli_render_links.next

// Resolve href against DOC_BASE_URL_PTR if present
    ldr x0, [x19, #112]    // mov rdi, [rbx + DOC_BASE_URL_PTR]
    cbz x0, cli_render_links.raw_href
    ldr x1, [x28, #5696]    // mov rsi, [rsp + LNK_HREF_P]
    ldr x2, [x28, #5704]    // mov rdx, [rsp + LNK_HREF_L]
    add x3, x28, #4096    // lea rcx, [rsp + LNK_URL]
    add x3, x3, #64
    mov w4, #1024
    call url_resolve
    mov x0, x21
    add x1, x28, #4096    // lea rsi, [rsp + LNK_URL]
    add x1, x1, #64
    mov x2, x8
    call out_put_raw
    b cli_render_links.emit_tab
cli_render_links.raw_href:
    mov x0, x21
    ldr x1, [x28, #5696]    // mov rsi, [rsp + LNK_HREF_P]
    ldr x2, [x28, #5704]    // mov rdx, [rsp + LNK_HREF_L]
    call out_put_raw

cli_render_links.emit_tab:
    mov x0, x21
    mov w14, #9    // '\t'
    bfi x1, x14, #0, #8
    call out_put_raw_ch

// Extract link text, collapse whitespace to single spaces
    mov x0, x19
    mov w1, w23
    add x2, x28, #4096    // lea rdx, [rsp + LNK_TXT]
    add x2, x2, #1088
    mov w3, #512
    call dom_get_text_content
    mov x24, x8    // text_len
    add x1, x28, #4096    // lea rsi, [rsp + LNK_TXT]
    add x1, x1, #1088
    mov w3, #0    // idx
    mov w2, #0    // emitted_any_char
    mov w4, #0    // pending_space
cli_render_links.tloop:
    cmp x3, x24
    b.hs cli_render_links.t_end
    ldrb w8, [x1, x3]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls cli_render_links.t_ws
    cbz w4, cli_render_links.t_ch
    stp x3, x1, [x28, #-16]!
    stp x8, x2, [x28, #-16]!
    mov x0, x21
    mov w14, #32
    bfi x1, x14, #0, #8
    call out_put_raw_ch
    ldp x8, x2, [x28], #16
    ldp x3, x1, [x28], #16
    mov w4, #0
cli_render_links.t_ch:
    stp x3, x1, [x28, #-16]!
    stp x4, x2, [x28, #-16]!
    mov x0, x21
    mov w1, w8
    call out_put_raw_ch
    ldp x4, x2, [x28], #16
    ldp x3, x1, [x28], #16
    mov w2, #1
    b cli_render_links.t_next
cli_render_links.t_ws:
    cbz w2, cli_render_links.t_next
    mov w4, #1
cli_render_links.t_next:
    add x3, x3, #1
    b cli_render_links.tloop
cli_render_links.t_end:
    mov x0, x21
    mov w14, #10    // '\n'
    bfi x1, x14, #0, #8
    call out_put_raw_ch

cli_render_links.next:
    add w23, w23, #1
    b cli_render_links.loop

cli_render_links.done:
    mov x0, x21
    call out_flush
    add x28, x28, #4096    // add rsp, LNK_FRAME
    add x28, x28, #1616
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: md_match_bp_str(rdi=str, rsi=len) -> eax=1 if boilerplate token found
// ============================================================================
md_match_bp_str:
    cbz x0, md_match_bp_str.no
    cbz x1, md_match_bp_str.no
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    adrp x22, md_bp_tokens
    add x22, x22, :lo12:md_bp_tokens
md_match_bp_str.lp:
    ldrb w3, [x22]
    cbz w3, md_match_bp_str.ret_no
    add x2, x22, #1
    str x3, [x28, #-8]!
    mov x0, x19
    mov x1, x21
    call str_find_substr_ci
    ldr x3, [x28], #8
    cmp x8, #0
    b.pl md_match_bp_str.ret_yes
    add x22, x22, x3
    add x22, x22, #1
    b md_match_bp_str.lp
md_match_bp_str.ret_yes:
    mov w8, #1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
md_match_bp_str.ret_no:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
md_match_bp_str.no:
    mov w8, #0
    return

// ============================================================================
// Internal: md_is_boilerplate(rdi=doc, esi=node_idx) -> eax=1 if class/id boilerplate
// ============================================================================
md_is_boilerplate:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #24    // [0]=vp, [8]=vl
    mov x19, x0
    mov w21, w1

// Check class attribute
    adrp x2, md_attr_class
    add x2, x2, :lo12:md_attr_class
    mov w3, #5
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, md_is_boilerplate.chk_id
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call md_match_bp_str
    cbnz w8, md_is_boilerplate.yes

md_is_boilerplate.chk_id:
    mov x0, x19
    mov w1, w21
    adrp x2, md_attr_id
    add x2, x2, :lo12:md_attr_id
    mov w3, #2
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, md_is_boilerplate.no
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call md_match_bp_str
    cbnz w8, md_is_boilerplate.yes
md_is_boilerplate.no:
    mov w8, #0
    b md_is_boilerplate.ret
md_is_boilerplate.yes:
    mov w8, #1
md_is_boilerplate.ret:
    add x28, x28, #24
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: walk_header_h1_only(rdi=doc, esi=node_idx, rdx=ctx)
// Walks inside a <header> element in --main-only mode, emitting only <h1> subtrees.
// ============================================================================
walk_header_h1_only:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // doc
    mov x21, x2    // ctx
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w1
    lsl x3, x3, #7
    add x16, x8, x3    // mov r13d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w22, [x16, #12]
walk_header_h1_only.lp:
    cmp w22, #0
    b.mi walk_header_h1_only.done
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne walk_header_h1_only.nxt
    add x16, x8, x3    // test dword [rax + rcx + NODE_FLAGS], NFLAG_HIDDEN
    ldr w14, [x16, #36]
    tst w14, #0x1
    b.ne walk_header_h1_only.nxt
    add x16, x8, x3    // cmp dword [rax + rcx + NODE_TAG_ID], TAG_H1
    ldr w14, [x16, #4]
    cmp w14, #7
    b.eq walk_header_h1_only.emit_h1
    mov x0, x19
    mov w1, w22
    mov x2, x21
    call walk_header_h1_only
    b walk_header_h1_only.nxt
walk_header_h1_only.emit_h1:
    mov x0, x19
    mov w1, w22
    mov x2, x21
    call walk_node
walk_header_h1_only.nxt:
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    add x16, x8, x3    // mov r13d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w22, [x16, #20]
    b walk_header_h1_only.lp
walk_header_h1_only.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: md_find_main_root(rdi=doc) -> eax=node_idx
// Prefers <main>, then <article> with >=80 chars of text; else DOC_BODY_NODE.
// ============================================================================
md_find_main_root:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #144    // [0..127]=text probe buf
    mov x19, x0    // doc
    mov w21, #-1    // best_main
    mov w22, #-1    // best_article
    ldr w23, [x19, #32]    // mov r14d, [rbx + DOC_NODE_COUNT]
    mov w24, #0    // idx = 0

md_find_main_root.lp:
    cmp w24, w23
    b.hs md_find_main_root.pick
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    mov x3, x24
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne md_find_main_root.nxt
    add x16, x8, x3    // test dword [rax + rcx + NODE_FLAGS], NFLAG_HIDDEN
    ldr w14, [x16, #36]
    tst w14, #0x1
    b.ne md_find_main_root.nxt
    add x16, x8, x3    // mov edx, [rax + rcx + NODE_TAG_ID]
    ldr w2, [x16, #4]
    cmp w2, #17    // cmp edx, TAG_MAIN
    b.eq md_find_main_root.chk_main
    cmp w2, #16    // cmp edx, TAG_ARTICLE
    b.eq md_find_main_root.chk_art
    b md_find_main_root.nxt

md_find_main_root.chk_main:
    cmp w21, #0
    b.ge md_find_main_root.nxt
    mov x0, x19
    mov w1, w24
    mov x2, x28
    mov w3, #128
    call dom_get_text_content
    cmp x8, #80
    b.lo md_find_main_root.nxt
    mov w21, w24
    b md_find_main_root.pick    // found substantial <main>!

md_find_main_root.chk_art:
    cmp w22, #0
    b.ge md_find_main_root.nxt
    mov x0, x19
    mov w1, w24
    mov x2, x28
    mov w3, #128
    call dom_get_text_content
    cmp x8, #80
    b.lo md_find_main_root.nxt
    mov w22, w24

md_find_main_root.nxt:
    add w24, w24, #1
    b md_find_main_root.lp

md_find_main_root.pick:
    mov w8, w21
    cmp w8, #0
    b.pl md_find_main_root.ret
    mov w8, w22
    cmp w8, #0
    b.pl md_find_main_root.ret
    ldr w8, [x19, #68]    // mov eax, [rbx + DOC_BODY_NODE]
    cmp w8, #0
    b.pl md_find_main_root.ret
    mov w8, #0
md_find_main_root.ret:
    add x28, x28, #144
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// cli_render_markdown_ex(rdi=doc_ptr, rsi=out_buf, rdx=cap, ecx=main_only_flag) -> rax=len
// ============================================================================
cli_render_markdown_ex:
    mov w8, #0
    cbz x0, cli_render_markdown_ex.ret_fast
    cbz x1, cli_render_markdown_ex.ret_fast
    cbz x2, cli_render_markdown_ex.ret_fast

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #4096    // sub rsp, OUT_CTX_SIZE + 8  ; 3 pushes + rbp + ret = 40 -> +4168 = 4208 (16B aligned)
    sub x28, x28, #72
    mov x19, x0    // doc
    mov x21, x28    // ctx
    mov w22, w3    // main_only_flag

    mov x14, #-1    // mov qword [r12 + OUT_FD], -1
    str x14, [x21]
    str xzr, [x21, #8]    // mov qword [r12 + OUT_POS], 0
    mov w14, #2    // mov dword [r12 + OUT_NL_COUNT], 2
    str w14, [x21, #16]
    str wzr, [x21, #20]    // mov dword [r12 + OUT_NEED_SP], 0
    str wzr, [x21, #24]    // mov dword [r12 + OUT_IN_PRE], 0
    str wzr, [x21, #28]    // mov dword [r12 + OUT_ANY], 0
    str wzr, [x21, #32]    // mov dword [r12 + OUT_MODE], 0
    str w22, [x21, #36]    // mov [r12 + OUT_MAIN_ONLY], r13d
    str x1, [x21, #40]    // mov [r12 + OUT_DST_PTR], rsi
    sub x8, x2, #1    // reserve NUL byte
    str x8, [x21, #48]    // mov [r12 + OUT_DST_CAP], rax
    str xzr, [x21, #56]    // mov qword [r12 + OUT_DST_LEN], 0

    cbz w22, cli_render_markdown_ex.use_body
    mov x0, x19
    call md_find_main_root
    mov w1, w8
    b cli_render_markdown_ex.do_walk
cli_render_markdown_ex.use_body:
    ldr w1, [x19, #68]    // mov esi, [rbx + DOC_BODY_NODE]
    cmp w1, #0
    b.pl cli_render_markdown_ex.do_walk
    mov w1, #0
cli_render_markdown_ex.do_walk:
    mov x0, x19
    mov x2, x21
    call walk_node

    mov x0, x21
    call out_ensure_nl
    mov x0, x21
    call out_flush

    ldr x8, [x21, #56]    // mov rax, [r12 + OUT_DST_LEN]
    ldr x3, [x21, #40]    // mov rcx, [r12 + OUT_DST_PTR]
    strb wzr, [x3, x8]

    add x28, x28, #4096    // add rsp, OUT_CTX_SIZE + 8
    add x28, x28, #72
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
cli_render_markdown_ex.ret_fast:
    return

// ============================================================================
// Internal Buffer & JSON Helpers for cli_render_select / cli_render_json
// ============================================================================

// mdb_append(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax=new_pos
mdb_append:
    cmp x1, x2
    b.hs mdb_append.full
    mov x8, x2
    sub x8, x8, x1
    cmp x4, x8
    b.ls mdb_append.cp
    mov x4, x8
mdb_append.cp:
    cbz x4, mdb_append.full
    stp x4, x1, [x28, #-16]!
    sub x28, x28, #8
    add x0, x0, x1
    mov x1, x3
    mov x2, x4
    call mem_copy
    add x28, x28, #8
    ldp x4, x1, [x28], #16
    add x8, x1, x4
    return
mdb_append.full:
    mov x8, x1
    return

// mdb_cstr(rdi=dst, rsi=pos, rdx=cap, rcx=cstr) -> rax=new_pos
mdb_cstr:
    stp x1, x0, [x28, #-16]!
    stp x3, x2, [x28, #-16]!
    sub x28, x28, #8
    mov x0, x3
    call str_len
    mov x4, x8
    add x28, x28, #8
    ldp x3, x2, [x28], #16
    ldp x1, x0, [x28], #16
    b mdb_append

// mdb_ch(rdi=dst, rsi=pos, rdx=cap, cl=ch) -> rax=new_pos
mdb_ch:
    cmp x1, x2
    b.hs mdb_ch.full
    strb w3, [x0, x1]
    add x8, x1, #1
    return
mdb_ch.full:
    mov x8, x1
    return

// mdb_u64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax=new_pos
mdb_u64:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x0, x3
    mov x1, x28
    call u64_to_dec
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x28
    mov x4, x8
    call mdb_append
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// mdb_json_esc(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax=new_pos
mdb_json_esc:
    cbz x3, mdb_json_esc.ret_pos
    cbz x4, mdb_json_esc.ret_pos
    str x19, [x28, #-8]!
    adrp x10, md_hex_lc
    add x10, x10, :lo12:md_hex_lc
    mov w5, #0
mdb_json_esc.lp:
    cmp x5, x4
    b.hs mdb_json_esc.done
    ldrb w8, [x3, x5]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq mdb_json_esc.esc2
    and w14, w8, #0xff
    cmp w14, #92
    b.eq mdb_json_esc.esc2
    and w14, w8, #0xff
    cmp w14, #10
    b.eq mdb_json_esc.en
    and w14, w8, #0xff
    cmp w14, #13
    b.eq mdb_json_esc.er
    and w14, w8, #0xff
    cmp w14, #9
    b.eq mdb_json_esc.et
    and w14, w8, #0xff
    cmp w14, #8
    b.eq mdb_json_esc.eb
    and w14, w8, #0xff
    cmp w14, #12
    b.eq mdb_json_esc.ef
    and w14, w8, #0xff
    cmp w14, #32
    b.lo mdb_json_esc.ectrl
    cmp x1, x2
    b.hs mdb_json_esc.done
    strb w8, [x0, x1]
    add x1, x1, #1
    b mdb_json_esc.nxt
mdb_json_esc.en:
    mov w14, #110
    bfi x8, x14, #0, #8
    b mdb_json_esc.esc2
mdb_json_esc.er:
    mov w14, #114
    bfi x8, x14, #0, #8
    b mdb_json_esc.esc2
mdb_json_esc.et:
    mov w14, #116
    bfi x8, x14, #0, #8
    b mdb_json_esc.esc2
mdb_json_esc.eb:
    mov w14, #98
    bfi x8, x14, #0, #8
    b mdb_json_esc.esc2
mdb_json_esc.ef:
    mov w14, #102
    bfi x8, x14, #0, #8
mdb_json_esc.esc2:
    add x9, x1, #2
    cmp x9, x2
    b.hi mdb_json_esc.done
    mov w14, #92
    strb w14, [x0, x1]
    add x16, x0, x1
    strb w8, [x16, #1]
    add x1, x1, #2
    b mdb_json_esc.nxt
mdb_json_esc.ectrl:
    add x9, x1, #6
    cmp x9, x2
    b.hi mdb_json_esc.done
    mov w14, #92
    strb w14, [x0, x1]
    mov w14, #117
    add x16, x0, x1
    strb w14, [x16, #1]
    mov w14, #48
    add x16, x0, x1
    strb w14, [x16, #2]
    mov w14, #48
    add x16, x0, x1
    strb w14, [x16, #3]
    mov w19, w8
    lsr w19, w19, #4
    and w19, w19, #0xf
    ldrb w14, [x10, x19]
    bfi x19, x14, #0, #8
    add x16, x0, x1
    strb w19, [x16, #4]
    and w8, w8, #0xf
    ldrb w14, [x10, x8]
    bfi x8, x14, #0, #8
    add x16, x0, x1
    strb w8, [x16, #5]
    add x1, x1, #6
mdb_json_esc.nxt:
    add x5, x5, #1
    b mdb_json_esc.lp
mdb_json_esc.done:
    ldr x19, [x28], #8
mdb_json_esc.ret_pos:
    mov x8, x1
    return

// mdb_collapse(rdi=src, rsi=src_len, rdx=dst, rcx=max_len) -> rax=out_len
mdb_collapse:
    mov w8, #0
    cbz x0, mdb_collapse.done
    cbz x1, mdb_collapse.done
    cbz x3, mdb_collapse.done
    mov w4, #0
    mov w5, #0
mdb_collapse.lp:
    cmp x4, x1
    b.hs mdb_collapse.done
    ldrb w9, [x0, x4]
    add x4, x4, #1
    and w14, w9, #0xff
    cmp w14, #32
    b.ls mdb_collapse.ws
    cbz w5, mdb_collapse.emit
    cmp x8, x3
    b.hs mdb_collapse.done
    mov w14, #32
    strb w14, [x2, x8]
    add x8, x8, #1
    mov w5, #0
mdb_collapse.emit:
    cmp x8, x3
    b.hs mdb_collapse.done
    strb w9, [x2, x8]
    add x8, x8, #1
    b mdb_collapse.lp
mdb_collapse.ws:
    cbz x8, mdb_collapse.lp
    mov w5, #1
    b mdb_collapse.lp
mdb_collapse.done:
    return

// ============================================================================
// cli_render_select(rdi=doc_ptr, rsi=sel_cstr, rdx=out_buf, rcx=cap) -> rax=len
// Runs dom_query_selector_all (up to 4096 matches) and prints each matched
// element's trimmed text (plus " [href]" if <a>), one per line.
// ============================================================================
cli_render_select:
    mov w8, #0
    cbz x0, cli_render_select.ret_fast
    cbz x1, cli_render_select.ret_fast
    cbz x2, cli_render_select.ret_fast
    cbz x3, cli_render_select.ret_fast

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: [0..1023]=raw_txt, [1024..2047]=trim_txt, [2048..3071]=url_buf,
//        [3072]=href_p, [3080]=href_l, [3088]=match_buf, [3096]=match_cnt,
//        [3104]=out_buf, [3112]=out_cap, [3120]=sel_cstr
    sub x28, x28, #3144    // 5 pushes + rbp + ret = 56 -> +3144 = 3200 (16B aligned)

    mov x19, x0    // doc
    str x1, [x28, #3120]    // sel_cstr
    str x2, [x28, #3104]    // out_buf
    sub x8, x3, #1
    str x8, [x28, #3112]    // out_cap (reserve NUL)
    mov w21, #0    // out_pos = 0

// Allocate 16 KB match array (4096 dwords)
    mov w0, #16384
    call mem_alloc_pages
    cbz x8, cli_render_select.finish_zero
    str x8, [x28, #3088]    // match_buf

    ldr x0, [x28, #3120]
    call str_len
    mov x2, x8    // sel_len
    mov x0, x19    // doc
    ldr x1, [x28, #3120]    // sel_ptr
    ldr x3, [x28, #3088]    // out_arr
    mov w4, #4096    // max_cnt
    call dom_query_selector_all
    str x8, [x28, #3096]    // match_cnt

    mov w22, #0    // i = 0
cli_render_select.lp:
    ldr x15, [x28, #3096]
    cmp x22, x15
    b.hs cli_render_select.free_buf
    ldr x8, [x28, #3088]
    ldr w23, [x8, x22, lsl #2]    // node_idx

// Extract & trim text
    mov x0, x19
    mov w1, w23
    mov x2, x28    // raw_txt (1024)
    mov w3, #1024
    call dom_get_text_content
    mov x0, x28
    mov x1, x8
    add x2, x28, #1024    // trim_txt (1024)
    mov w3, #1024
    call mdb_collapse
    mov x24, x8    // trim_len

    cbz x24, cli_render_select.chk_a
    ldr x0, [x28, #3104]
    mov x1, x21
    ldr x2, [x28, #3112]
    add x3, x28, #1024
    mov x4, x24
    call mdb_append
    mov x21, x8

cli_render_select.chk_a:
// If <a> with href, append " [resolved_href]"
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x16, x8, x3    // cmp dword [rax + rcx + NODE_TAG_ID], TAG_A
    ldr w14, [x16, #4]
    cmp w14, #21
    b.ne cli_render_select.nl
    mov x0, x19
    mov w1, w23
    adrp x2, md_attr_href
    add x2, x2, :lo12:md_attr_href
    mov w3, #4
    add x4, x28, #3072
    add x5, x28, #3080
    call dom_get_attr
    cbz w8, cli_render_select.nl
    ldr x14, [x28, #3080]
    cbz x14, cli_render_select.nl

// Resolve href if base URL present
    ldr x0, [x19, #112]    // mov rdi, [rbx + DOC_BASE_URL_PTR]
    cbz x0, cli_render_select.raw_h
    ldr x1, [x28, #3072]
    ldr x2, [x28, #3080]
    add x3, x28, #2048
    mov w4, #1024
    call url_resolve
    add x3, x28, #2048
    mov x4, x8
    b cli_render_select.emit_h
cli_render_select.raw_h:
    ldr x3, [x28, #3072]
    ldr x4, [x28, #3080]
cli_render_select.emit_h:
    stp x4, x3, [x28, #-16]!
    cbz x24, cli_render_select.no_sp
    ldr x0, [x28, #3120]
    mov x1, x21
    ldr x2, [x28, #3128]
    mov w14, #32
    bfi x3, x14, #0, #8
    call mdb_ch
    mov x21, x8
cli_render_select.no_sp:
    ldr x0, [x28, #3120]
    mov x1, x21
    ldr x2, [x28, #3128]
    mov w14, #91
    bfi x3, x14, #0, #8
    call mdb_ch
    ldp x4, x3, [x28], #16
    ldr x0, [x28, #3104]
    mov x1, x8
    ldr x2, [x28, #3112]
    call mdb_append
    ldr x0, [x28, #3104]
    mov x1, x8
    ldr x2, [x28, #3112]
    mov w14, #93
    bfi x3, x14, #0, #8
    call mdb_ch
    mov x21, x8

cli_render_select.nl:
    ldr x0, [x28, #3104]
    mov x1, x21
    ldr x2, [x28, #3112]
    mov w14, #10
    bfi x3, x14, #0, #8
    call mdb_ch
    mov x21, x8

    add x22, x22, #1
    b cli_render_select.lp

cli_render_select.free_buf:
    ldr x0, [x28, #3088]
    mov w1, #16384
    call mem_free_pages

cli_render_select.finish_zero:
    ldr x0, [x28, #3104]
    strb wzr, [x0, x21]
    mov x8, x21
    add x28, x28, #3144
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
cli_render_select.ret_fast:
    return

// ============================================================================
// cli_render_json(rdi=bs_ptr, rsi=out_buf, rdx=cap) -> rax=len
// Emits JSON: {url, final_url, status, title, markdown, links, a11y, timing_ms}
// ============================================================================
cli_render_json:
    mov w8, #0
    cbz x0, cli_render_json.ret_fast
    cbz x1, cli_render_json.ret_fast
    cmp x2, #16
    b.lo cli_render_json.ret_fast

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: [0..1023]=url_buf, [1024..1535]=raw_txt, [1536..2047]=trim_txt,
//        [2048]=href_p, [2056]=href_l, [2064]=tmp_buf, [2072]=first_link
    sub x28, x28, #2088    // 5 pushes + rbp + ret = 56 -> +2088 = 2144 (16B aligned)

    mov x19, x0    // bs_ptr
    mov x21, x1    // out_buf
    sub x22, x2, #1    // out_cap (reserve NUL)
    mov w23, #0    // out_pos = 0

// Allocate 128 KB temporary scratch buffer for markdown & a11y text
    mov w0, #0x20000
    call mem_alloc_pages
    str x8, [x28, #2064]

// {"url":"<url>","final_url":"<url>","status":<status>,"title":"<title>"
    mov x0, x21
    mov w1, #0
    mov x2, x22
    adrp x3, j_url
    add x3, x3, :lo12:j_url
    call mdb_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x22
    add x3, x19, #1672    // lea rcx, [rbx + BS_URL_BUF]
    ldr w4, [x19, #1596]    // mov r8d, [rbx + BS_URL_LEN]
    call mdb_json_esc
    mov x0, x21
    mov x1, x8
    mov x2, x22
    adrp x3, j_final_url
    add x3, x3, :lo12:j_final_url
    call mdb_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x22
    add x3, x19, #1672    // lea rcx, [rbx + BS_URL_BUF]
    ldr w4, [x19, #1596]    // mov r8d, [rbx + BS_URL_LEN]
    call mdb_json_esc
    mov x0, x21
    mov x1, x8
    mov x2, x22
    adrp x3, j_status
    add x3, x3, :lo12:j_status
    call mdb_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x22
    ldr w3, [x19, #1612]    // mov ecx, [rbx + BS_HTTP_STATUS]
    call mdb_u64
    mov x0, x21
    mov x1, x8
    mov x2, x22
    adrp x3, j_title
    add x3, x3, :lo12:j_title
    call mdb_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x22
    ldr x3, [x19, #56]    // mov rcx, [rbx + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x19, #64]    // mov r8d, [rbx + BS_DOC + DOC_TITLE_LEN]
    call mdb_json_esc
    mov x0, x21
    mov x1, x8
    mov x2, x22
    adrp x3, j_markdown
    add x3, x3, :lo12:j_markdown
    call mdb_cstr
    mov x23, x8

// "markdown":"<escaped markdown>"
    ldr x1, [x28, #2064]
    cbz x1, cli_render_json.do_links
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w2, #0x20000
    ldr w3, [x19, #4396]    // mov ecx, [rbx + BS_MAIN_ONLY]
    call cli_render_markdown_ex
    mov x0, x21
    mov x1, x23
    mov x2, x22
    ldr x3, [x28, #2064]
    mov x4, x8
    call mdb_json_esc
    mov x23, x8

cli_render_json.do_links:
    mov x0, x21
    mov x1, x23
    mov x2, x22
    adrp x3, j_links_open
    add x3, x3, :lo12:j_links_open
    call mdb_cstr
    mov x23, x8

    str xzr, [x28, #2072]    // emitted_links = 0
    mov w24, #0    // node_idx = 0
cli_render_json.lnk_lp:
    ldr w15, [x19, #32]    // cmp r15d, [rbx + BS_DOC + DOC_NODE_COUNT]
    cmp w24, w15
    b.hs cli_render_json.do_a11y
    ldr x8, [x19, #24]    // mov rax, [rbx + BS_DOC + DOC_NODES_PTR]
    mov x3, x24
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne cli_render_json.lnk_nxt
    add x16, x8, x3    // cmp dword [rax + rcx + NODE_TAG_ID], TAG_A
    ldr w14, [x16, #4]
    cmp w14, #21
    b.ne cli_render_json.lnk_nxt
    add x16, x8, x3    // test dword [rax + rcx + NODE_FLAGS], NFLAG_HIDDEN
    ldr w14, [x16, #36]
    tst w14, #0x1
    b.ne cli_render_json.lnk_nxt

    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w24
    adrp x2, md_attr_href
    add x2, x2, :lo12:md_attr_href
    mov w3, #4
    add x4, x28, #2048
    add x5, x28, #2056
    call dom_get_attr
    cbz w8, cli_render_json.lnk_nxt
    ldr x14, [x28, #2056]
    cbz x14, cli_render_json.lnk_nxt

    ldr x14, [x28, #2072]
    cbz x14, cli_render_json.lnk_no_c
    mov x0, x21
    mov x1, x23
    mov x2, x22
    mov w14, #44
    bfi x3, x14, #0, #8
    call mdb_ch
    mov x23, x8
cli_render_json.lnk_no_c:
    ldr x14, [x28, #2072]
    add x14, x14, #1
    str x14, [x28, #2072]

// {"text":"<trimmed text>","href":"<resolved href>"}
    mov x0, x21
    mov x1, x23
    mov x2, x22
    adrp x3, j_lnk_t
    add x3, x3, :lo12:j_lnk_t
    call mdb_cstr
    mov x23, x8

    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w24
    add x2, x28, #1024
    mov w3, #512
    call dom_get_text_content
    add x0, x28, #1024
    mov x1, x8
    add x2, x28, #1536
    mov w3, #512
    call mdb_collapse
    mov x0, x21
    mov x1, x23
    mov x2, x22
    add x3, x28, #1536
    mov x4, x8
    call mdb_json_esc

    mov x0, x21
    mov x1, x8
    mov x2, x22
    adrp x3, j_lnk_h
    add x3, x3, :lo12:j_lnk_h
    call mdb_cstr
    mov x23, x8

    ldr x0, [x19, #112]    // mov rdi, [rbx + BS_DOC + DOC_BASE_URL_PTR]
    cbz x0, cli_render_json.lnk_raw_h
    ldr x1, [x28, #2048]
    ldr x2, [x28, #2056]
    mov x3, x28
    mov w4, #1024
    call url_resolve
    mov x3, x28
    mov x4, x8
    b cli_render_json.lnk_esc_h
cli_render_json.lnk_raw_h:
    ldr x3, [x28, #2048]
    ldr x4, [x28, #2056]
cli_render_json.lnk_esc_h:
    mov x0, x21
    mov x1, x23
    mov x2, x22
    call mdb_json_esc
    mov x0, x21
    mov x1, x8
    mov x2, x22
    adrp x3, j_lnk_end
    add x3, x3, :lo12:j_lnk_end
    call mdb_cstr
    mov x23, x8

cli_render_json.lnk_nxt:
    add w24, w24, #1
    b cli_render_json.lnk_lp

cli_render_json.do_a11y:
    mov x0, x21
    mov x1, x23
    mov x2, x22
    adrp x3, j_a11y
    add x3, x3, :lo12:j_a11y
    call mdb_cstr
    mov x23, x8

    ldr x0, [x28, #2064]
    cbz x0, cli_render_json.do_timing
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    add x1, x19, #288    // lea rsi, [rbx + BS_LAYOUT]
    call a11y_build
    ldr x0, [x28, #2064]
    mov w1, #0x20000
    call a11y_format_text
    mov x0, x21
    mov x1, x23
    mov x2, x22
    ldr x3, [x28, #2064]
    mov w4, w8
    call mdb_json_esc
    mov x23, x8

cli_render_json.do_timing:
    mov x0, x21
    mov x1, x23
    mov x2, x22
    adrp x3, j_timing
    add x3, x3, :lo12:j_timing
    call mdb_cstr
    mov x23, x8

    ldr x8, [x19, #1632]    // mov rax, [rbx + BS_LOAD_US]
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    mov x0, x21
    mov x1, x23
    mov x2, x22
    mov x3, x8
    call mdb_u64

    mov x0, x21
    mov x1, x8
    mov x2, x22
    adrp x3, j_close
    add x3, x3, :lo12:j_close
    call mdb_cstr
    mov x23, x8

    ldr x0, [x28, #2064]
    cbz x0, cli_render_json.done_json
    mov w1, #0x20000
    call mem_free_pages

cli_render_json.done_json:
    strb wzr, [x21, x23]
    mov x8, x23
    add x28, x28, #2088
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
cli_render_json.ret_fast:
    return

