// Translated from src/dom/html.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/dom/html.asm - Pure x86-64 HTML5 Tokenizer, Tree Builder & DOM API
// Zero libc, zero external libraries.

.section .rodata, "a", %progbits
.balign 16

// Static NUL-terminated tag names indexed by TAG_* (0..43)
.balign 16
vec_amp16:
    .rept 16
    .byte 0x26
    .endr

tname_none:
    .ascii ""
    .byte 0
tname_html:
    .ascii "html"
    .byte 0
tname_head:
    .ascii "head"
    .byte 0
tname_title:
    .ascii "title"
    .byte 0
tname_style:
    .ascii "style"
    .byte 0
tname_script:
    .ascii "script"
    .byte 0
tname_body:
    .ascii "body"
    .byte 0
tname_h1:
    .ascii "h1"
    .byte 0
tname_h2:
    .ascii "h2"
    .byte 0
tname_h3:
    .ascii "h3"
    .byte 0
tname_h4:
    .ascii "h4"
    .byte 0
tname_h5:
    .ascii "h5"
    .byte 0
tname_h6:
    .ascii "h6"
    .byte 0
tname_p:
    .byte 0x70, 0
tname_div:
    .ascii "div"
    .byte 0
tname_section:
    .ascii "section"
    .byte 0
tname_article:
    .ascii "article"
    .byte 0
tname_main:
    .ascii "main"
    .byte 0
tname_header:
    .ascii "header"
    .byte 0
tname_nav:
    .ascii "nav"
    .byte 0
tname_footer:
    .ascii "footer"
    .byte 0
tname_a:
    .byte 0x61, 0
tname_ul:
    .ascii "ul"
    .byte 0
tname_ol:
    .ascii "ol"
    .byte 0
tname_li:
    .ascii "li"
    .byte 0
tname_pre:
    .ascii "pre"
    .byte 0
tname_code:
    .ascii "code"
    .byte 0
tname_blockquote:
    .ascii "blockquote"
    .byte 0
tname_b:
    .byte 0x62, 0
tname_i:
    .byte 0x69, 0
tname_hr:
    .ascii "hr"
    .byte 0
tname_br:
    .ascii "br"
    .byte 0
tname_table:
    .ascii "table"
    .byte 0
tname_tr:
    .ascii "tr"
    .byte 0
tname_th:
    .ascii "th"
    .byte 0
tname_td:
    .ascii "td"
    .byte 0
tname_img:
    .ascii "img"
    .byte 0
tname_span:
    .ascii "span"
    .byte 0
tname_form:
    .ascii "form"
    .byte 0
tname_input:
    .ascii "input"
    .byte 0
tname_button:
    .ascii "button"
    .byte 0
tname_label:
    .ascii "label"
    .byte 0
tname_center:
    .ascii "center"
    .byte 0
tname_link:
    .ascii "link"
    .byte 0
tname_canvas:
    .ascii "canvas"
    .byte 0
tname_svg:
    .ascii "svg"
    .byte 0
tname_video:
    .ascii "video"
    .byte 0
tname_object:
    .ascii "object"
    .byte 0
tname_details:
    .ascii "details"
    .byte 0
tname_summary:
    .ascii "summary"
    .byte 0
tname_dialog:
    .ascii "dialog"
    .byte 0
tname_template:
    .ascii "template"
    .byte 0
tname_select:
    .ascii "select"
    .byte 0
tname_textarea:
    .ascii "textarea"
    .byte 0
tname_picture:
    .ascii "picture"
    .byte 0
tname_source:
    .ascii "source"
    .byte 0
tname_unknown:
    .ascii "unknown"
    .byte 0
tname_audio:
    .ascii "audio"
    .byte 0
tname_slot:
    .ascii "slot"
    .byte 0
tname_aside:
    .ascii "aside"
    .byte 0
tname_noscript:
    .ascii "noscript"
    .byte 0

// Tag aliases
tname_strong:
    .ascii "strong"
    .byte 0
tname_em:
    .ascii "em"
    .byte 0

// Void tag extra names (br, hr, img, input handled by TAG_*)
vname_meta:
    .ascii "meta"
    .byte 0
vname_link:
    .ascii "link"
    .byte 0
vname_area:
    .ascii "area"
    .byte 0
vname_base:
    .ascii "base"
    .byte 0
vname_col:
    .ascii "col"
    .byte 0
vname_embed:
    .ascii "embed"
    .byte 0
vname_param:
    .ascii "param"
    .byte 0
vname_source:
    .ascii "source"
    .byte 0
vname_track:
    .ascii "track"
    .byte 0
vname_wbr:
    .ascii "wbr"
    .byte 0

// Special skipped subtrees and raw-text closing patterns
s_noscript:
    .ascii "noscript"
    .byte 0
s_end_noscript:
    .ascii "</noscript"
s_svg:
    .ascii "svg"
    .byte 0
s_end_svg:
    .ascii "</svg"
s_end_script:
    .ascii "</script"
s_end_style:
    .ascii "</style"

// Common attribute names
s_attr_id:
    .ascii "id"
    .byte 0
s_attr_class:
    .ascii "class"
    .byte 0
s_attr_value:
    .ascii "value"
    .byte 0
s_attr_onclick:
    .ascii "onclick"
    .byte 0
s_attr_href:
    .ascii "href"
    .byte 0
s_pseudo_link:
    .ascii "link"
    .byte 0
s_pseudo_root:
    .ascii "root"
    .byte 0
s_pseudo_fchild:
    .ascii "first-child"
    .byte 0
s_data_pfx:
    .ascii "data:"
    .byte 0
s_b64_marker:
    .ascii ";base64"
    .byte 0
s_tag_dl:
    .ascii "dl"
    .byte 0
s_tag_dt:
    .ascii "dt"
    .byte 0
s_tag_dd:
    .ascii "dd"
    .byte 0
s_tag_address:
    .ascii "address"
    .byte 0

// Named HTML entities
ent_amp:
    .ascii "amp"
    .byte 0
ent_lt:
    .ascii "lt"
    .byte 0
ent_gt:
    .ascii "gt"
    .byte 0
ent_quot:
    .ascii "quot"
    .byte 0
ent_apos:
    .ascii "apos"
    .byte 0
ent_nbsp:
    .ascii "nbsp"
    .byte 0
ent_mdash:
    .ascii "mdash"
    .byte 0
ent_ndash:
    .ascii "ndash"
    .byte 0
ent_copy:
    .ascii "copy"
    .byte 0
ent_raquo:
    .ascii "raquo"
    .byte 0
ent_laquo:
    .ascii "laquo"
    .byte 0
ent_bull:
    .ascii "bull"
    .byte 0
ent_middot:
    .ascii "middot"
    .byte 0
ent_hellip:
    .ascii "hellip"
    .byte 0
ent_lsquo:
    .ascii "lsquo"
    .byte 0
ent_rsquo:
    .ascii "rsquo"
    .byte 0
ent_ldquo:
    .ascii "ldquo"
    .byte 0
ent_rdquo:
    .ascii "rdquo"
    .byte 0
ent_rarr:
    .ascii "rarr"
    .byte 0
ent_larr:
    .ascii "larr"
    .byte 0
ent_uarr:
    .ascii "uarr"
    .byte 0
ent_darr:
    .ascii "darr"
    .byte 0
ent_trade:
    .ascii "trade"
    .byte 0
ent_euro:
    .ascii "euro"
    .byte 0

rep_amp:
    .byte 0x26, 0
rep_lt:
    .byte 0x3c, 0
rep_gt:
    .byte 0x3e, 0
rep_quot:
    .byte 0x22, 0
rep_apos:
    .byte 0x27, 0
rep_nbsp:
    .byte 194, 160, 0
rep_mdash:
    .byte 226, 128, 148, 0
rep_ndash:
    .byte 226, 128, 147, 0
rep_copy:
    .byte 194, 169, 0
rep_raquo:
    .byte 194, 187, 0
rep_laquo:
    .byte 194, 171, 0
rep_bull:
    .byte 226, 128, 162, 0
rep_middot:
    .byte 194, 183, 0
rep_hellip:
    .byte 226, 128, 166, 0
rep_lsquo:
    .byte 226, 128, 152, 0
rep_rsquo:
    .byte 226, 128, 153, 0
rep_ldquo:
    .byte 226, 128, 156, 0
rep_rdquo:
    .byte 226, 128, 157, 0
rep_rarr:
    .byte 226, 134, 146, 0
rep_larr:
    .byte 226, 134, 144, 0
rep_uarr:
    .byte 226, 134, 145, 0
rep_darr:
    .byte 226, 134, 147, 0
rep_trade:
    .byte 226, 132, 162, 0
rep_euro:
    .byte 226, 130, 172, 0

.balign 8
tag_name_table:
    .xword tname_none, tname_html, tname_head, tname_title, tname_style, tname_script
    .xword tname_body, tname_h1, tname_h2, tname_h3, tname_h4, tname_h5, tname_h6
    .xword tname_p, tname_div, tname_section, tname_article, tname_main, tname_header
    .xword tname_nav, tname_footer, tname_a, tname_ul, tname_ol, tname_li, tname_pre
    .xword tname_code, tname_blockquote, tname_b, tname_i, tname_hr, tname_br
    .xword tname_table, tname_tr, tname_th, tname_td, tname_img, tname_span
    .xword tname_form, tname_input, tname_button, tname_label, tname_center, tname_link
    .xword tname_canvas, tname_svg, tname_video, tname_object
    .xword tname_details, tname_summary, tname_dialog, tname_template
    .xword tname_select, tname_textarea, tname_picture, tname_source, tname_unknown
    .xword tname_audio, tname_slot, tname_aside, tname_noscript

tag_name_lens:
    .byte 0, 4, 4, 5, 5, 6
    .byte 4, 2, 2, 2, 2, 2, 2
    .byte 1, 3, 7, 7, 4, 6
    .byte 3, 6, 1, 2, 2, 2, 3
    .byte 4, 10, 1, 1, 2, 2
    .byte 5, 2, 2, 2, 3, 4
    .byte 4, 5, 6, 5, 6, 4
    .byte 6, 3, 5, 6
    .byte 7, 7, 6, 8
    .byte 6, 8, 7, 6, 7
    .byte 5, 4, 5, 8

.balign 8
void_extra_ptrs:
    .xword vname_meta, vname_link, vname_area, vname_base, vname_col
    .xword vname_embed, vname_param, vname_source, vname_track, vname_wbr
void_extra_lens:
    .byte 4, 4, 4, 4, 3, 5, 5, 6, 5, 3

// Entity table: {name_ptr, rep_ptr, name_len(byte), rep_len(byte), pad(6)} = 24 bytes
.balign 8
entity_table:
    .xword ent_amp, rep_amp
    .byte 3, 1, 0, 0, 0, 0, 0, 0
    .xword ent_lt, rep_lt
    .byte 2, 1, 0, 0, 0, 0, 0, 0
    .xword ent_gt, rep_gt
    .byte 2, 1, 0, 0, 0, 0, 0, 0
    .xword ent_quot, rep_quot
    .byte 4, 1, 0, 0, 0, 0, 0, 0
    .xword ent_apos, rep_apos
    .byte 4, 1, 0, 0, 0, 0, 0, 0
    .xword ent_nbsp, rep_nbsp
    .byte 4, 2, 0, 0, 0, 0, 0, 0
    .xword ent_mdash, rep_mdash
    .byte 5, 3, 0, 0, 0, 0, 0, 0
    .xword ent_ndash, rep_ndash
    .byte 5, 3, 0, 0, 0, 0, 0, 0
    .xword ent_copy, rep_copy
    .byte 4, 2, 0, 0, 0, 0, 0, 0
    .xword ent_raquo, rep_raquo
    .byte 5, 2, 0, 0, 0, 0, 0, 0
    .xword ent_laquo, rep_laquo
    .byte 5, 2, 0, 0, 0, 0, 0, 0
    .xword ent_bull, rep_bull
    .byte 4, 3, 0, 0, 0, 0, 0, 0
    .xword ent_middot, rep_middot
    .byte 6, 2, 0, 0, 0, 0, 0, 0
    .xword ent_hellip, rep_hellip
    .byte 6, 3, 0, 0, 0, 0, 0, 0
    .xword ent_lsquo, rep_lsquo
    .byte 5, 3, 0, 0, 0, 0, 0, 0
    .xword ent_rsquo, rep_rsquo
    .byte 5, 3, 0, 0, 0, 0, 0, 0
    .xword ent_ldquo, rep_ldquo
    .byte 5, 3, 0, 0, 0, 0, 0, 0
    .xword ent_rdquo, rep_rdquo
    .byte 5, 3, 0, 0, 0, 0, 0, 0
    .xword ent_rarr, rep_rarr
    .byte 4, 3, 0, 0, 0, 0, 0, 0
    .xword ent_larr, rep_larr
    .byte 4, 3, 0, 0, 0, 0, 0, 0
    .xword ent_uarr, rep_uarr
    .byte 4, 3, 0, 0, 0, 0, 0, 0
    .xword ent_darr, rep_darr
    .byte 4, 3, 0, 0, 0, 0, 0, 0
    .xword ent_trade, rep_trade
    .byte 5, 3, 0, 0, 0, 0, 0, 0
    .xword ent_euro, rep_euro
    .byte 4, 3, 0, 0, 0, 0, 0, 0

// Compact case-sensitive Latin-1 named entity tables
l1_suf_grave:
    .ascii "grave"
l1_suf_acute:
    .ascii "acute"
l1_suf_circ:
    .ascii "circ"
l1_suf_tilde:
    .ascii "tilde"
l1_suf_uml:
    .ascii "uml"
l1_suf_ring:
    .ascii "ring"
l1_suf_cedil:
    .ascii "cedil"
l1_suf_slash:
    .ascii "slash"

// Packed special Latin-1 entities: db len, name_bytes..., out_byte (0 = end)
l1_special_ents:
    .byte 5
    .ascii "szlig"
    .byte 223
    .byte 5
    .ascii "AElig"
    .byte 198
    .byte 5
    .ascii "aelig"
    .byte 230
    .byte 3
    .ascii "reg"
    .byte 174
    .byte 3
    .ascii "deg"
    .byte 176
    .byte 6
    .ascii "plusmn"
    .byte 177
    .byte 5
    .ascii "times"
    .byte 215
    .byte 6
    .ascii "divide"
    .byte 247
    .byte 4
    .ascii "euro"
    .byte 128
    .byte 5
    .ascii "pound"
    .byte 163
    .byte 3
    .ascii "yen"
    .byte 165
    .byte 4
    .ascii "sect"
    .byte 167
    .byte 5
    .ascii "micro"
    .byte 181
    .byte 4
    .ascii "cent"
    .byte 162
    .byte 4
    .ascii "para"
    .byte 182
    .byte 5
    .ascii "iexcl"
    .byte 161
    .byte 6
    .ascii "iquest"
    .byte 191
    .byte 3
    .ascii "shy"
    .byte 1    // consume without emitting
    .byte 0

.section .text, "ax", %progbits
.balign 16

.global dom_init
.global dom_reset
.global dom_free
.global html_parse
.global html_parse_fragment
.global dom_get_attr
.global dom_set_attr
.global dom_get_by_id
.global dom_query_selector
.global dom_query_selector_all
.global dom_node_matches_simple
.global dom_get_text_content
.global dom_set_text_content
.global dom_set_inner_html
.global dom_get_outer_html
.global dom_tag_name
.global dom_tag_from_name
.global dom_create_node
.global dom_create_element
.global dom_append_child
.global dom_remove_child
.global dom_attach_shadow
.global dom_get_shadow_root
.global dom_get_shadow_host
.global base64_decode
.global data_uri_decode

// ============================================================================
// dom_init(rdi=doc_ptr) -> rax = 0 ok, -1 err
// ============================================================================
dom_init:
    str x19, [x28, #-8]!
    mov x19, x0
    mov w1, #256    // mov rsi, DOC_SIZE
    call mem_zero

    mov x0, x19    // lea rdi, [rbx + DOC_ARENA]
    mov w1, #0x800000    // mov rsi, DOM_ARENA_CAP
    call arena_init
    cmp x8, #0
    b.mi dom_init.fail

    mov w0, #0x1000000    // mov rdi, DOM_MAX_NODES * NODE_SIZE
    call mem_alloc_pages
    cbz x8, dom_init.fail
    str x8, [x19, #24]    // mov [rbx + DOC_NODES_PTR], rax
    mov w14, #0x20000    // mov dword [rbx + DOC_NODE_CAP], DOM_MAX_NODES
    str w14, [x19, #36]

    mov w0, #0x400000    // mov rdi, DOM_MAX_ATTRS * ATTR_SIZE
    call mem_alloc_pages
    cbz x8, dom_init.fail
    str x8, [x19, #40]    // mov [rbx + DOC_ATTRS_PTR], rax
    mov w14, #0x20000    // mov dword [rbx + DOC_ATTR_CAP], DOM_MAX_ATTRS
    str w14, [x19, #52]

    mov w0, #6144    // mov rdi, DOM_MAX_IMAGES * IMG_SIZE
    call mem_alloc_pages
    cbz x8, dom_init.fail
    str x8, [x19, #72]    // mov [rbx + DOC_IMAGES_PTR], rax
    mov w14, #128    // mov dword [rbx + DOC_IMAGE_CAP], DOM_MAX_IMAGES
    str w14, [x19, #84]

    mov w0, #0x600000    // mov rdi, DOM_MAX_CSS_RULES * 96
    call mem_alloc_pages
    cbz x8, dom_init.fail
    str x8, [x19, #88]    // mov [rbx + DOC_CSS_RULES_PTR], rax
    mov w14, #0x10000    // mov dword [rbx + DOC_CSS_RULE_CAP], DOM_MAX_CSS_RULES
    str w14, [x19, #100]

    mov w14, #-1    // mov dword [rbx + DOC_BODY_NODE], -1
    str w14, [x19, #68]
    mov w8, #0
    ldr x19, [x28], #8
    return
dom_init.fail:
    mov x0, x19
    call dom_free
    mov x8, #-1
    ldr x19, [x28], #8
    return

// ============================================================================
// dom_reset(rdi=doc_ptr)
// ============================================================================
dom_reset:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0

// Free any loaded image pixel buffers
    ldr x21, [x19, #72]    // mov r12, [rbx + DOC_IMAGES_PTR]
    cbz x21, dom_reset.imgs_done
    ldr w22, [x19, #80]    // mov r13d, [rbx + DOC_IMAGE_COUNT]
    mov w3, #0
dom_reset.img_loop:
    cmp w3, w22
    b.hs dom_reset.imgs_done
    str x3, [x28, #-8]!
    mov x13, #48    // imul rax, rcx, IMG_SIZE
    mul x8, x3, x13
    add x3, x21, x8
    ldr x0, [x3]    // mov rdi, [rcx + IMG_PIXELS]
    ldr x1, [x3, #8]    // mov rsi, [rcx + IMG_ALLOC_SIZE]
    cbz x0, dom_reset.img_next
    str x3, [x28, #-8]!
    call mem_free_pages
    ldr x3, [x28], #8
    str xzr, [x3]    // mov qword [rcx + IMG_PIXELS], 0
    str xzr, [x3, #8]    // mov qword [rcx + IMG_ALLOC_SIZE], 0
    str wzr, [x3, #36]    // mov dword [rcx + IMG_VALID], 0
dom_reset.img_next:
    ldr x3, [x28], #8
    add w3, w3, #1
    b dom_reset.img_loop
dom_reset.imgs_done:
    str wzr, [x19, #32]    // mov dword [rbx + DOC_NODE_COUNT], 0
    str wzr, [x19, #48]    // mov dword [rbx + DOC_ATTR_COUNT], 0
    str wzr, [x19, #80]    // mov dword [rbx + DOC_IMAGE_COUNT], 0
    str wzr, [x19, #96]    // mov dword [rbx + DOC_CSS_RULE_COUNT], 0
    str wzr, [x19, #152]    // DOC_EXT_CSS_COUNT (reserved slot after shadow ptrs)
    str xzr, [x19, #56]    // mov qword [rbx + DOC_TITLE_PTR], 0
    str wzr, [x19, #64]    // mov dword [rbx + DOC_TITLE_LEN], 0
    mov w14, #-1    // mov dword [rbx + DOC_BODY_NODE], -1
    str w14, [x19, #68]
    str wzr, [x19, #132]    // mov dword [rbx + DOC_DIRTY], 0
    str xzr, [x19, #120]    // mov qword [rbx + DOC_RAW_HTML_PTR], 0
    str wzr, [x19, #128]    // mov dword [rbx + DOC_RAW_HTML_LEN], 0

    ldr x0, [x19, #136]    // mov rdi, [rbx + DOC_SHADOW_MAP_PTR]
    cbz x0, dom_reset.no_smap
    mov w1, #0x80000    // mov rsi, DOM_MAX_NODES * 4
    call mem_free_pages
    str xzr, [x19, #136]    // mov qword [rbx + DOC_SHADOW_MAP_PTR], 0
dom_reset.no_smap:
    ldr x0, [x19, #144]    // mov rdi, [rbx + DOC_SHADOW_HOST_PTR]
    cbz x0, dom_reset.no_shost
    mov w1, #0x80000    // mov rsi, DOM_MAX_NODES * 4
    call mem_free_pages
    str xzr, [x19, #144]    // mov qword [rbx + DOC_SHADOW_HOST_PTR], 0
dom_reset.no_shost:

    mov x0, x19    // lea rdi, [rbx + DOC_ARENA]
    call arena_reset

    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// dom_free(rdi=doc_ptr)
// ============================================================================
dom_free:
    str x19, [x28, #-8]!
    mov x19, x0
    call dom_reset

    mov x0, x19    // lea rdi, [rbx + DOC_ARENA]
    call arena_free

    ldr x0, [x19, #24]    // mov rdi, [rbx + DOC_NODES_PTR]
    mov w1, #0x1000000    // mov rsi, DOM_MAX_NODES * NODE_SIZE
    call mem_free_pages
    str xzr, [x19, #24]    // mov qword [rbx + DOC_NODES_PTR], 0

    ldr x0, [x19, #40]    // mov rdi, [rbx + DOC_ATTRS_PTR]
    mov w1, #0x400000    // mov rsi, DOM_MAX_ATTRS * ATTR_SIZE
    call mem_free_pages
    str xzr, [x19, #40]    // mov qword [rbx + DOC_ATTRS_PTR], 0

    ldr x0, [x19, #72]    // mov rdi, [rbx + DOC_IMAGES_PTR]
    mov w1, #6144    // mov rsi, DOM_MAX_IMAGES * IMG_SIZE
    call mem_free_pages
    str xzr, [x19, #72]    // mov qword [rbx + DOC_IMAGES_PTR], 0

    ldr x0, [x19, #88]    // mov rdi, [rbx + DOC_CSS_RULES_PTR]
    mov w1, #0x600000    // mov rsi, DOM_MAX_CSS_RULES * 96
    call mem_free_pages
    str xzr, [x19, #88]    // mov qword [rbx + DOC_CSS_RULES_PTR], 0

    ldr x19, [x28], #8
    return

// ============================================================================
// dom_tag_name(rdi=tag_id) -> rax = static NUL-terminated lowercase string
// ============================================================================
dom_tag_name:
    cmp x0, #60    // cmp rdi, TAG_NOSCRIPT
    b.ls dom_tag_name.ok
    mov w0, #56    // mov edi, TAG_UNKNOWN
dom_tag_name.ok:
    adrp x8, tag_name_table
    add x8, x8, :lo12:tag_name_table
    ldr x8, [x8, x0, lsl #3]
    return

// ============================================================================
// dom_tag_from_name(rdi=name_ptr, rsi=name_len) -> rax = TAG_*
// ============================================================================
dom_tag_from_name:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x21, x0
    mov x22, x1

// Loop TAG_HTML (1) .. TAG_NOSCRIPT (60), skipping TAG_UNKNOWN (56)
    mov w19, #1
    adrp x23, tag_name_table
    add x23, x23, :lo12:tag_name_table
dom_tag_from_name.loop:
    cmp w19, #60    // cmp ebx, TAG_NOSCRIPT
    b.hi dom_tag_from_name.check_aliases
    cmp w19, #56    // cmp ebx, TAG_UNKNOWN
    b.eq dom_tag_from_name.next
    adrp x8, tag_name_lens
    add x8, x8, :lo12:tag_name_lens
    ldrb w3, [x8, x19]
    cmp x3, x22
    b.ne dom_tag_from_name.next
    mov x0, x21
    ldr x1, [x23, x19, lsl #3]
    mov x2, x22
    call str_casecmp
    cbz x8, dom_tag_from_name.found
dom_tag_from_name.next:
    add w19, w19, #1
    b dom_tag_from_name.loop
dom_tag_from_name.found:
    mov w8, w19
    b dom_tag_from_name.ret

dom_tag_from_name.check_aliases:
// strong -> TAG_B
    cmp x22, #6
    b.ne dom_tag_from_name.chk_em
    mov x0, x21
    adrp x1, tname_strong
    add x1, x1, :lo12:tname_strong
    mov w2, #6
    call str_casecmp
    cbnz x8, dom_tag_from_name.unknown
    mov w8, #28    // mov eax, TAG_B
    b dom_tag_from_name.ret
dom_tag_from_name.chk_em:
    cmp x22, #2
    b.ne dom_tag_from_name.unknown
    mov x0, x21
    adrp x1, tname_em
    add x1, x1, :lo12:tname_em
    mov w2, #2
    call str_casecmp
    cbnz x8, dom_tag_from_name.unknown
    mov w8, #29    // mov eax, TAG_I
    b dom_tag_from_name.ret
dom_tag_from_name.unknown:
    mov w8, #56    // mov eax, TAG_UNKNOWN
dom_tag_from_name.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: is_void_tag(rdi=name_ptr, rsi=name_len, rdx=tag_id) -> eax = 1/0
// ============================================================================
is_void_tag:
    cmp w2, #31    // cmp edx, TAG_BR
    b.eq is_void_tag.yes
    cmp w2, #30    // cmp edx, TAG_HR
    b.eq is_void_tag.yes
    cmp w2, #36    // cmp edx, TAG_IMG
    b.eq is_void_tag.yes
    cmp w2, #39    // cmp edx, TAG_INPUT
    b.eq is_void_tag.yes
    cmp w2, #43    // cmp edx, TAG_LINK
    b.eq is_void_tag.yes
    cmp w2, #55    // cmp edx, TAG_SOURCE
    b.eq is_void_tag.yes
    b.eq is_void_tag.yes
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov w19, #0
is_void_tag.loop:
    cmp w19, #10    // cmp ebx, VOID_EXTRA_COUNT
    b.hs is_void_tag.no
    adrp x8, void_extra_lens
    add x8, x8, :lo12:void_extra_lens
    ldrb w3, [x8, x19]
    cmp x3, x22
    b.ne is_void_tag.next
    adrp x8, void_extra_ptrs
    add x8, x8, :lo12:void_extra_ptrs
    mov x0, x21
    ldr x1, [x8, x19, lsl #3]
    mov x2, x22
    call str_casecmp
    cbz x8, is_void_tag.yes_pop
is_void_tag.next:
    add w19, w19, #1
    b is_void_tag.loop
is_void_tag.yes_pop:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
is_void_tag.yes:
    mov w8, #1
    return
is_void_tag.no:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    mov w8, #0
    return

// ============================================================================
// Internal: dom_alloc_node(rdi=doc, rsi=type, rdx=tag_id, rcx=parent_idx) -> rax=idx or -1
// ============================================================================
dom_alloc_node:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // doc
    mov w21, w1    // type
    mov w22, w2    // tag_id
    mov w23, w3    // parent_idx

    ldr w8, [x19, #32]    // mov eax, [rbx + DOC_NODE_COUNT]
    ldr w15, [x19, #36]    // cmp eax, [rbx + DOC_NODE_CAP]
    cmp w8, w15
    b.hs dom_alloc_node.full
    mov w24, w8    // new idx
    add w8, w8, #1
    str w8, [x19, #32]    // mov [rbx + DOC_NODE_COUNT], eax

    ldr x0, [x19, #24]    // mov rdi, [rbx + DOC_NODES_PTR]
    mov w8, w24
    lsl x8, x8, #7    // * NODE_SIZE (128)
    add x0, x0, x8
    str x0, [x28, #-8]!
    mov w1, #128    // mov rsi, NODE_SIZE
    call mem_zero
    ldr x0, [x28], #8

    str w21, [x0]    // mov [rdi + NODE_TYPE], r12d
    str w22, [x0, #4]    // mov [rdi + NODE_TAG_ID], r13d
    str w23, [x0, #8]    // mov [rdi + NODE_PARENT], r14d
    mov w14, #-1    // mov dword [rdi + NODE_FIRST_CHILD], -1
    str w14, [x0, #12]
    mov w14, #-1    // mov dword [rdi + NODE_LAST_CHILD], -1
    str w14, [x0, #16]
    mov w14, #-1    // mov dword [rdi + NODE_NEXT_SIBLING], -1
    str w14, [x0, #20]
    mov w14, #-1    // mov dword [rdi + NODE_FIRST_ATTR], -1
    str w14, [x0, #40]
    mov w14, #-1    // mov dword [rdi + NODE_IMG_INDEX], -1
    str w14, [x0, #100]
    mov w14, #-1    // mov dword [rdi + NODE_JS_CLICK_FN], -1
    str w14, [x0, #104]
    mov w14, #1    // mov byte [rdi + NODE_STYLE_SCALE], 1
    strb w14, [x0, #60]

// Link into parent if parent_idx >= 0
    cmp w23, #0
    b.mi dom_alloc_node.done
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x3, x8, x3    // parent node ptr
    ldr w2, [x3, #16]    // mov edx, [rcx + NODE_LAST_CHILD]
    cmp w2, #0
    b.mi dom_alloc_node.first_child
    sxtw x2, w2
    lsl x2, x2, #7
    add x16, x8, x2    // mov [rax + rdx + NODE_NEXT_SIBLING], r15d
    str w24, [x16, #20]
    str w24, [x3, #16]    // mov [rcx + NODE_LAST_CHILD], r15d
    b dom_alloc_node.done
dom_alloc_node.first_child:
    str w24, [x3, #12]    // mov [rcx + NODE_FIRST_CHILD], r15d
    str w24, [x3, #16]    // mov [rcx + NODE_LAST_CHILD], r15d
dom_alloc_node.done:
    mov w8, w24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
dom_alloc_node.full:
    mov x8, #-1
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: emit_codepoint(eax=cp, rdi=dst, rcx=out_pos, r8=out_cap) -> rcx=new_pos
// Encodes full Unicode codepoints (U+0000..U+10FFFF) as proper UTF-8 bytes!
// ============================================================================
emit_codepoint:
    cmp w8, #128
    b.hs emit_codepoint.utf8_mb
    cmp w8, #32
    b.hs emit_codepoint.emit1
    cmp w8, #9
    b.eq emit_codepoint.emit1
    cmp w8, #10
    b.eq emit_codepoint.emit1
    cmp w8, #13
    b.eq emit_codepoint.emit1
    return
emit_codepoint.emit1:
    cmp x3, x4
    b.hs emit_codepoint.ret
    strb w8, [x0, x3]
    add x3, x3, #1
    return
emit_codepoint.utf8_mb:
    cmp w8, #173    // soft hyphen: skip cleanly
    b.eq emit_codepoint.ret
    cmp w8, #2047
    b.hi emit_codepoint.utf8_3
// 2-byte UTF-8: 110xxxxx 10xxxxxx
    add x2, x3, #2
    cmp x2, x4
    b.hi emit_codepoint.ret
    mov w2, w8
    lsr w2, w2, #6
    orr w2, w2, #0xc0
    strb w2, [x0, x3]
    mov w2, w8
    and w2, w2, #0x3f
    orr w2, w2, #0x80
    add x16, x0, x3
    strb w2, [x16, #1]
    add x3, x3, #2
    return
emit_codepoint.utf8_3:
    mov w13, #65535
    cmp w8, w13
    b.hi emit_codepoint.utf8_4
// Reject UTF-16 surrogates (0xD800..0xDFFF)
    mov w13, #55296
    cmp w8, w13
    b.lo emit_codepoint.u3_ok
    mov w13, #57343
    cmp w8, w13
    b.ls emit_codepoint.ret
emit_codepoint.u3_ok:
// 3-byte UTF-8: 1110xxxx 10xxxxxx 10xxxxxx
    add x2, x3, #3
    cmp x2, x4
    b.hi emit_codepoint.ret
    mov w2, w8
    lsr w2, w2, #12
    orr w2, w2, #0xe0
    strb w2, [x0, x3]
    mov w2, w8
    lsr w2, w2, #6
    and w2, w2, #0x3f
    orr w2, w2, #0x80
    add x16, x0, x3
    strb w2, [x16, #1]
    mov w2, w8
    and w2, w2, #0x3f
    orr w2, w2, #0x80
    add x16, x0, x3
    strb w2, [x16, #2]
    add x3, x3, #3
    return
emit_codepoint.utf8_4:
    movn w13, #0xffef, lsl #16
    cmp w8, w13
    b.hi emit_codepoint.ret
// 4-byte UTF-8: 11110xxx 10xxxxxx 10xxxxxx 10xxxxxx
    add x2, x3, #4
    cmp x2, x4
    b.hi emit_codepoint.ret
    mov w2, w8
    lsr w2, w2, #18
    orr w2, w2, #0xf0
    strb w2, [x0, x3]
    mov w2, w8
    lsr w2, w2, #12
    and w2, w2, #0x3f
    orr w2, w2, #0x80
    add x16, x0, x3
    strb w2, [x16, #1]
    mov w2, w8
    lsr w2, w2, #6
    and w2, w2, #0x3f
    orr w2, w2, #0x80
    add x16, x0, x3
    strb w2, [x16, #2]
    mov w2, w8
    and w2, w2, #0x3f
    orr w2, w2, #0x80
    add x16, x0, x3
    strb w2, [x16, #3]
    add x3, x3, #4
emit_codepoint.ret:
    return

// ============================================================================
// Internal: decode_latin1_entity(rdi=body_ptr, rsi=body_len) -> eax = byte or 0
// Case-sensitive lookup for Latin-1 named HTML entities (&aacute;..&uuml;,
// &Aacute;..&Uuml;, &ntilde;, &ccedil;, &szlig;, &deg;, &euro;, etc.).
// Returns 0x01 for &shy; (consume silently), 0 if unrecognized.
// ============================================================================
decode_latin1_entity:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x0
    mov x22, x1

// 1) Check compact special entity table
    adrp x19, l1_special_ents
    add x19, x19, :lo12:l1_special_ents
decode_latin1_entity.sp_loop:
    ldrb w8, [x19]
    cbz w8, decode_latin1_entity.chk_accented
    cmp x8, x22
    b.ne decode_latin1_entity.sp_next
    mov x0, x21
    mov x1, x22
    add x2, x19, #1
    mov x3, x8
    call str_eq
    cbz w8, decode_latin1_entity.sp_next
    ldrb w3, [x19]
    add x16, x19, x3
    ldrb w8, [x16, #1]
    b decode_latin1_entity.done
decode_latin1_entity.sp_next:
    ldrb w8, [x19]
    add x19, x19, x8
    add x19, x19, #2
    b decode_latin1_entity.sp_loop

decode_latin1_entity.chk_accented:
// Accented letters have length 4..6: [letter] + suffix
    cmp x22, #4
    b.lo decode_latin1_entity.none
    cmp x22, #6
    b.hi decode_latin1_entity.none
    ldrb w19, [x21]    // first char (case-sensitive!)
    mov w2, #0    // upper_sub = 0 for lowercase, 0x20 for uppercase
    and w14, w19, #0xff
    cmp w14, #65
    b.lo decode_latin1_entity.none
    and w14, w19, #0xff
    cmp w14, #90
    b.hi decode_latin1_entity.chk_lower
    orr w14, w19, #0x20    // normalize to lowercase letter
    bfi x19, x14, #0, #8
    mov w2, #32
    b decode_latin1_entity.match_suf
decode_latin1_entity.chk_lower:
    and w14, w19, #0xff
    cmp w14, #97
    b.lo decode_latin1_entity.none
    and w14, w19, #0xff
    cmp w14, #122
    b.hi decode_latin1_entity.none

decode_latin1_entity.match_suf:
    str x2, [x28, #-8]!    // save upper_sub
    add x0, x21, #1
    sub x1, x22, #1

    cmp x1, #5
    b.eq decode_latin1_entity.len5
    cmp x1, #4
    b.eq decode_latin1_entity.len4
// len == 3: "uml"
    adrp x2, l1_suf_uml
    add x2, x2, :lo12:l1_suf_uml
    mov w3, #3
    call str_eq
    ldr x2, [x28], #8
    cbz w8, decode_latin1_entity.none
    and w14, w19, #0xff
    cmp w14, #97
    b.eq decode_latin1_entity.u_a
    and w14, w19, #0xff
    cmp w14, #101
    b.eq decode_latin1_entity.u_e
    and w14, w19, #0xff
    cmp w14, #105
    b.eq decode_latin1_entity.u_i
    and w14, w19, #0xff
    cmp w14, #111
    b.eq decode_latin1_entity.u_o
    and w14, w19, #0xff
    cmp w14, #117
    b.eq decode_latin1_entity.u_u
    and w14, w19, #0xff
    cmp w14, #121
    b.ne decode_latin1_entity.none
    cbnz w2, decode_latin1_entity.none    // no uppercase Y-umlaut in Latin-1
    mov w8, #255
    b decode_latin1_entity.done
decode_latin1_entity.u_a:
    mov w8, #228
    b decode_latin1_entity.apply_case
decode_latin1_entity.u_e:
    mov w8, #235
    b decode_latin1_entity.apply_case
decode_latin1_entity.u_i:
    mov w8, #239
    b decode_latin1_entity.apply_case
decode_latin1_entity.u_o:
    mov w8, #246
    b decode_latin1_entity.apply_case
decode_latin1_entity.u_u:
    mov w8, #252
    b decode_latin1_entity.apply_case

decode_latin1_entity.len4:
// "circ" or "ring"
    str x0, [x28, #-8]!
    adrp x2, l1_suf_circ
    add x2, x2, :lo12:l1_suf_circ
    mov w3, #4
    call str_eq
    ldr x0, [x28], #8
    cbnz w8, decode_latin1_entity.is_circ
    adrp x2, l1_suf_ring
    add x2, x2, :lo12:l1_suf_ring
    mov w1, #4
    mov w3, #4
    call str_eq
    ldr x2, [x28], #8
    cbz w8, decode_latin1_entity.none
    and w14, w19, #0xff
    cmp w14, #97
    b.ne decode_latin1_entity.none
    mov w8, #229
    b decode_latin1_entity.apply_case
decode_latin1_entity.is_circ:
    ldr x2, [x28], #8
    and w14, w19, #0xff
    cmp w14, #97
    b.eq decode_latin1_entity.c_a
    and w14, w19, #0xff
    cmp w14, #101
    b.eq decode_latin1_entity.c_e
    and w14, w19, #0xff
    cmp w14, #105
    b.eq decode_latin1_entity.c_i
    and w14, w19, #0xff
    cmp w14, #111
    b.eq decode_latin1_entity.c_o
    and w14, w19, #0xff
    cmp w14, #117
    b.eq decode_latin1_entity.c_u
    b decode_latin1_entity.none
decode_latin1_entity.c_a:
    mov w8, #226
    b decode_latin1_entity.apply_case
decode_latin1_entity.c_e:
    mov w8, #234
    b decode_latin1_entity.apply_case
decode_latin1_entity.c_i:
    mov w8, #238
    b decode_latin1_entity.apply_case
decode_latin1_entity.c_o:
    mov w8, #244
    b decode_latin1_entity.apply_case
decode_latin1_entity.c_u:
    mov w8, #251
    b decode_latin1_entity.apply_case

decode_latin1_entity.len5:
// "grave", "acute", "tilde", "cedil", "slash"
    str x0, [x28, #-8]!
    adrp x2, l1_suf_acute
    add x2, x2, :lo12:l1_suf_acute
    mov w3, #5
    call str_eq
    ldr x0, [x28], #8
    cbnz w8, decode_latin1_entity.is_acute
    str x0, [x28, #-8]!
    mov w1, #5
    adrp x2, l1_suf_grave
    add x2, x2, :lo12:l1_suf_grave
    mov w3, #5
    call str_eq
    ldr x0, [x28], #8
    cbnz w8, decode_latin1_entity.is_grave
    str x0, [x28, #-8]!
    mov w1, #5
    adrp x2, l1_suf_tilde
    add x2, x2, :lo12:l1_suf_tilde
    mov w3, #5
    call str_eq
    ldr x0, [x28], #8
    cbnz w8, decode_latin1_entity.is_tilde
    str x0, [x28, #-8]!
    mov w1, #5
    adrp x2, l1_suf_cedil
    add x2, x2, :lo12:l1_suf_cedil
    mov w3, #5
    call str_eq
    ldr x0, [x28], #8
    cbnz w8, decode_latin1_entity.is_cedil
    mov w1, #5
    adrp x2, l1_suf_slash
    add x2, x2, :lo12:l1_suf_slash
    mov w3, #5
    call str_eq
    ldr x2, [x28], #8
    cbz w8, decode_latin1_entity.none
    and w14, w19, #0xff
    cmp w14, #111
    b.ne decode_latin1_entity.none
    mov w8, #248
    b decode_latin1_entity.apply_case

decode_latin1_entity.is_cedil:
    ldr x2, [x28], #8
    and w14, w19, #0xff
    cmp w14, #99
    b.ne decode_latin1_entity.none
    mov w8, #231
    b decode_latin1_entity.apply_case

decode_latin1_entity.is_tilde:
    ldr x2, [x28], #8
    and w14, w19, #0xff
    cmp w14, #97
    b.eq decode_latin1_entity.t_a
    and w14, w19, #0xff
    cmp w14, #110
    b.eq decode_latin1_entity.t_n
    and w14, w19, #0xff
    cmp w14, #111
    b.eq decode_latin1_entity.t_o
    b decode_latin1_entity.none
decode_latin1_entity.t_a:
    mov w8, #227
    b decode_latin1_entity.apply_case
decode_latin1_entity.t_n:
    mov w8, #241
    b decode_latin1_entity.apply_case
decode_latin1_entity.t_o:
    mov w8, #245
    b decode_latin1_entity.apply_case

decode_latin1_entity.is_grave:
    ldr x2, [x28], #8
    and w14, w19, #0xff
    cmp w14, #97
    b.eq decode_latin1_entity.g_a
    and w14, w19, #0xff
    cmp w14, #101
    b.eq decode_latin1_entity.g_e
    and w14, w19, #0xff
    cmp w14, #105
    b.eq decode_latin1_entity.g_i
    and w14, w19, #0xff
    cmp w14, #111
    b.eq decode_latin1_entity.g_o
    and w14, w19, #0xff
    cmp w14, #117
    b.eq decode_latin1_entity.g_u
    b decode_latin1_entity.none
decode_latin1_entity.g_a:
    mov w8, #224
    b decode_latin1_entity.apply_case
decode_latin1_entity.g_e:
    mov w8, #232
    b decode_latin1_entity.apply_case
decode_latin1_entity.g_i:
    mov w8, #236
    b decode_latin1_entity.apply_case
decode_latin1_entity.g_o:
    mov w8, #242
    b decode_latin1_entity.apply_case
decode_latin1_entity.g_u:
    mov w8, #249
    b decode_latin1_entity.apply_case

decode_latin1_entity.is_acute:
    ldr x2, [x28], #8
    and w14, w19, #0xff
    cmp w14, #97
    b.eq decode_latin1_entity.a_a
    and w14, w19, #0xff
    cmp w14, #101
    b.eq decode_latin1_entity.a_e
    and w14, w19, #0xff
    cmp w14, #105
    b.eq decode_latin1_entity.a_i
    and w14, w19, #0xff
    cmp w14, #111
    b.eq decode_latin1_entity.a_o
    and w14, w19, #0xff
    cmp w14, #117
    b.eq decode_latin1_entity.a_u
    and w14, w19, #0xff
    cmp w14, #121
    b.eq decode_latin1_entity.a_y
    b decode_latin1_entity.none
decode_latin1_entity.a_a:
    mov w8, #225
    b decode_latin1_entity.apply_case
decode_latin1_entity.a_e:
    mov w8, #233
    b decode_latin1_entity.apply_case
decode_latin1_entity.a_i:
    mov w8, #237
    b decode_latin1_entity.apply_case
decode_latin1_entity.a_o:
    mov w8, #243
    b decode_latin1_entity.apply_case
decode_latin1_entity.a_u:
    mov w8, #250
    b decode_latin1_entity.apply_case
decode_latin1_entity.a_y:
    mov w8, #253

decode_latin1_entity.apply_case:
    sub w8, w8, w2
    b decode_latin1_entity.done
decode_latin1_entity.none:
    mov w8, #0
decode_latin1_entity.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: html_scan_lt(rdi=buf, rsi=pos, rdx=len) -> rax=new_pos
// Internal: html_scan_byte(rdi=buf, rsi=pos, rdx=len, cl=target) -> rax=new_pos
// SSE2 fast delimiter scanner: skips 16 bytes/iter, safe scalar tail at EOF.
// Preserves rdi, rsi, rdx, rcx, r10, r11, and all callee-saved registers.
// ============================================================================
html_scan_lt:
    mov w14, #60
    bfi x3, x14, #0, #8
html_scan_byte:
    mov x8, x1
    and w5, w3, #0xff
    mov w13, #0x1010101
    mul w5, w5, w13
    fmov s1, w5
    dup v1.4s, v1.s[0]

    cmp x2, #16
    b.lo html_scan_byte.scalar
    sub x4, x2, #16
html_scan_byte.vec_loop:
    cmp x8, x4
    b.hi html_scan_byte.scalar
    ldr q0, [x0, x8]
    cmeq v0.16b, v0.16b, v1.16b
    ushr v17.16b, v0.16b, #7
    usra v17.8h, v17.8h, #7
    usra v17.4s, v17.4s, #14
    usra v17.2d, v17.2d, #28
    umov w5, v17.b[0]
    umov w12, v17.b[8]
    orr w5, w5, w12, lsl #8
    cbnz w5, html_scan_byte.found
    add x8, x8, #16
    b html_scan_byte.vec_loop
html_scan_byte.found:
    rbit w5, w5
    clz w5, w5
    add x8, x8, x5
    return

html_scan_byte.scalar:
    cmp x8, x2
    b.hs html_scan_byte.done
    ldrb w14, [x0, x8]
    and w15, w3, #0xff
    cmp w14, w15
    b.eq html_scan_byte.done
    add x8, x8, #1
    b html_scan_byte.scalar
html_scan_byte.done:
    return

// ============================================================================
// Internal: html_decode_arena(rdi=doc, rsi=src, rdx=src_len, rcx=out_len_ptr) -> rax=dst_ptr
// Decodes HTML entities and UTF-8 punctuation directly into DOC_ARENA (NUL-terminated).
// SSE2 fast-path copies 16-byte chunks directly when free of '&' and bytes >= 0x80.
// ============================================================================
html_decode_arena:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=out_len_ptr, [rsp+8]=tmp_num
    str x3, [x28]
    mov x19, x0    // doc
    mov x21, x1    // src
    mov x22, x2    // src_len

    ldr x23, [x19]    // mov r14, [rbx + DOC_ARENA + ARENA_BASE]
    ldr x8, [x19, #8]    // mov rax, [rbx + DOC_ARENA + ARENA_USED]
    ldr x4, [x19, #16]    // mov r8, [rbx + DOC_ARENA + ARENA_CAP]
    sub x4, x4, x8
    cmp x4, #16
    b.lo html_decode_arena.oom
    sub x4, x4, #1    // leave room for NUL
    add x23, x23, x8    // dst = arena_base + used
    mov w24, #0    // in_idx
    mov w3, #0    // out_idx

html_decode_arena.reload_vec:
    adrp x16, vec_amp16
    ldr q1, [x16, :lo12:vec_amp16]
html_decode_arena.loop:
    add x8, x24, #16
    cmp x8, x22
    b.hi html_decode_arena.scalar_tail
    add x8, x3, #16
    cmp x8, x4
    b.hi html_decode_arena.scalar_tail
    ldr q0, [x21, x24]
    ushr v17.16b, v0.16b, #7    // bit i = 1 iff byte >= 0x80 (UTF-8)
    usra v17.8h, v17.8h, #7
    usra v17.4s, v17.4s, #14
    usra v17.2d, v17.2d, #28
    umov w8, v17.b[0]
    umov w12, v17.b[8]
    orr w8, w8, w12, lsl #8
    mov v2.16b, v0.16b
    cmeq v2.16b, v2.16b, v1.16b    // 0xFF where byte == '&'
    ushr v17.16b, v2.16b, #7
    usra v17.8h, v17.8h, #7
    usra v17.4s, v17.4s, #14
    usra v17.2d, v17.2d, #28
    umov w2, v17.b[0]
    umov w12, v17.b[8]
    orr w2, w2, w12, lsl #8
    orr w8, w8, w2
    cmp w8, #0
    b.ne html_decode_arena.vec_hit
    str q0, [x23, x3]
    add x24, x24, #16
    add x3, x3, #16
    b html_decode_arena.loop

html_decode_arena.vec_hit:
    str q0, [x23, x3]    // safe: rcx + 16 <= r8
    rbit w8, w8
    clz w8, w8
    add x24, x24, x8
    add x3, x3, x8
    b html_decode_arena.scalar_one

html_decode_arena.scalar_tail:
    cmp x24, x22
    b.hs html_decode_arena.done
html_decode_arena.scalar_one:
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #38
    b.eq html_decode_arena.try_entity
    and w14, w8, #0xff
    cmp w14, #128
    b.hs html_decode_arena.utf8
// Plain ASCII
    cmp x3, x4
    b.hs html_decode_arena.st_adv
    strb w8, [x23, x3]
    add x3, x3, #1
html_decode_arena.st_adv:
    add x24, x24, #1
    b html_decode_arena.scalar_tail

html_decode_arena.adv1:
    add x24, x24, #1
    b html_decode_arena.reload_vec

html_decode_arena.utf8:
// Preserve full UTF-8 multi-byte sequences (1/2/3/4-byte) + graceful ISO-8859-1 fallback!
    and w14, w8, #0xff
    cmp w14, #194
    b.lo html_decode_arena.iso_fallback
    and w14, w8, #0xff
    cmp w14, #223
    b.ls html_decode_arena.u2
    and w14, w8, #0xff
    cmp w14, #239
    b.ls html_decode_arena.u3
    and w14, w8, #0xff
    cmp w14, #244
    b.ls html_decode_arena.u4
    b html_decode_arena.iso_fallback
html_decode_arena.u2:
    add x2, x24, #1
    cmp x2, x22
    b.hs html_decode_arena.iso_fallback
    add x16, x21, x24
    ldrb w2, [x16, #1]
    mov w5, w2
    and w5, w5, #0xc0
    cmp w5, #128
    b.ne html_decode_arena.iso_fallback
    and w8, w8, #0x1f
    lsl w8, w8, #6
    and w2, w2, #0x3f
    orr w8, w8, w2
    add x24, x24, #2
    mov x0, x23
    call emit_codepoint
    b html_decode_arena.reload_vec
html_decode_arena.u3:
    add x2, x24, #2
    cmp x2, x22
    b.hs html_decode_arena.iso_fallback
    add x16, x21, x24
    ldrb w2, [x16, #1]
    mov w5, w2
    and w5, w5, #0xc0
    cmp w5, #128
    b.ne html_decode_arena.iso_fallback
    add x16, x21, x24
    ldrb w9, [x16, #2]
    mov w5, w9
    and w5, w5, #0xc0
    cmp w5, #128
    b.ne html_decode_arena.iso_fallback
    and w8, w8, #0xf
    lsl w8, w8, #12
    and w2, w2, #0x3f
    lsl w2, w2, #6
    and w9, w9, #0x3f
    orr w8, w8, w2
    orr w8, w8, w9
    cmp w8, #2048
    b.lo html_decode_arena.iso_fallback
    add x24, x24, #3
    mov x0, x23
    call emit_codepoint
    b html_decode_arena.reload_vec
html_decode_arena.u4:
    add x2, x24, #3
    cmp x2, x22
    b.hs html_decode_arena.iso_fallback
    add x16, x21, x24
    ldrb w2, [x16, #1]
    mov w5, w2
    and w5, w5, #0xc0
    cmp w5, #128
    b.ne html_decode_arena.iso_fallback
    add x16, x21, x24
    ldrb w9, [x16, #2]
    mov w5, w9
    and w5, w5, #0xc0
    cmp w5, #128
    b.ne html_decode_arena.iso_fallback
    add x16, x21, x24
    ldrb w10, [x16, #3]
    mov w5, w10
    and w5, w5, #0xc0
    cmp w5, #128
    b.ne html_decode_arena.iso_fallback
    and w8, w8, #0x7
    lsl w8, w8, #18
    and w2, w2, #0x3f
    lsl w2, w2, #12
    and w9, w9, #0x3f
    lsl w9, w9, #6
    and w10, w10, #0x3f
    orr w8, w8, w2
    orr w8, w8, w9
    orr w8, w8, w10
    cmp w8, #65536
    b.lo html_decode_arena.iso_fallback
    movn w13, #0xffef, lsl #16
    cmp w8, w13
    b.hi html_decode_arena.iso_fallback
    add x24, x24, #4
    mov x0, x23
    call emit_codepoint
    b html_decode_arena.reload_vec

html_decode_arena.iso_fallback:
// Legacy ISO-8859-1 / CP1252 raw byte -> convert cleanly to UTF-8!
    ldrb w8, [x21, x24]
    add x24, x24, #1
    cmp w8, #160
    b.hs html_decode_arena.iso_emit
    cmp w8, #128
    b.eq html_decode_arena.iso_euro
    cmp w8, #149
    b.eq html_decode_arena.iso_bull
    cmp w8, #150
    b.eq html_decode_arena.iso_ndash
    cmp w8, #151
    b.eq html_decode_arena.iso_mdash
    b html_decode_arena.reload_vec
html_decode_arena.iso_euro:
    mov w8, #8364
    b html_decode_arena.iso_emit
html_decode_arena.iso_bull:
    mov w8, #8226
    b html_decode_arena.iso_emit
html_decode_arena.iso_ndash:
    mov w8, #8211
    b html_decode_arena.iso_emit
html_decode_arena.iso_mdash:
    mov w8, #8212
html_decode_arena.iso_emit:
    mov x0, x23
    call emit_codepoint
    b html_decode_arena.reload_vec

html_decode_arena.try_entity:
// Find ';' within 10 bytes after '&'
    add x5, x24, #1
    add x9, x24, #12
    cmp x9, x22
    csel x9, x22, x9, hi
html_decode_arena.find_semi:
    cmp x5, x9
    b.hs html_decode_arena.lit_amp
    ldrb w14, [x21, x5]
    cmp w14, #59
    b.eq html_decode_arena.got_semi
    ldrb w14, [x21, x5]
    cmp w14, #38
    b.eq html_decode_arena.lit_amp
    add x5, x5, #1
    b html_decode_arena.find_semi

html_decode_arena.got_semi:
// Entity body is r12[r15+1 .. r9)
    mov x9, x5
    sub x9, x9, x24
    sub x9, x9, #1    // body_len
    cbz x9, html_decode_arena.lit_amp
    add x10, x21, x24    // body_ptr
    add x10, x10, #1
    ldrb w14, [x10]
    cmp w14, #35
    b.eq html_decode_arena.num_entity

// Named entity lookup
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    mov w2, #0    // i = 0
html_decode_arena.ent_loop:
    cmp w2, #24    // cmp edx, ENTITY_COUNT
    b.hs html_decode_arena.ent_miss
    mov x13, #24
    mul x8, x2, x13
    adrp x0, entity_table
    add x0, x0, :lo12:entity_table
    add x0, x0, x8
    ldrb w8, [x0, #16]    // name_len
    cmp x8, x9
    b.ne html_decode_arena.ent_next
    stp x0, x2, [x28, #-16]!
    ldr x0, [x0]    // entity name ptr
    mov x1, x10    // body ptr
    mov x2, x9
    call str_casecmp
    ldp x0, x2, [x28], #16
    cbz x8, html_decode_arena.ent_hit
html_decode_arena.ent_next:
    add w2, w2, #1
    b html_decode_arena.ent_loop

html_decode_arena.ent_hit:
    ldr x1, [x0, #8]    // rep_ptr
    ldrb w2, [x0, #17]    // rep_len
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
// Copy rep_len bytes
    mov w8, #0
html_decode_arena.ent_copy:
    cmp w8, w2
    b.hs html_decode_arena.ent_done
    cmp x3, x4
    b.hs html_decode_arena.ent_done
    ldrb w14, [x1, x8]
    bfi x10, x14, #0, #8
    strb w10, [x23, x3]
    add x3, x3, #1
    add w8, w8, #1
    b html_decode_arena.ent_copy
html_decode_arena.ent_done:
    add x24, x5, #1    // past ';'
    b html_decode_arena.reload_vec

html_decode_arena.ent_miss:
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
// Try case-sensitive Latin-1 named entity decoder
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    mov x0, x10
    mov x1, x9
    call decode_latin1_entity
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    cbz w8, html_decode_arena.lit_amp
    and w14, w8, #0xff    // &shy;: consume without emitting
    cmp w14, #1
    b.eq html_decode_arena.ent_done
// Map CP1252 euro 0x80 -> U+20AC, Latin-1 0xA0..0xFF -> UTF-8 via emit_codepoint
    cmp w8, #128
    b.ne html_decode_arena.l1_emit
    mov w8, #8364
html_decode_arena.l1_emit:
    mov x0, x23
    call emit_codepoint
    b html_decode_arena.ent_done

html_decode_arena.num_entity:
    cmp x9, #2
    b.lo html_decode_arena.lit_amp
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    ldrb w8, [x10, #1]
    and w14, w8, #0xff
    cmp w14, #120
    b.eq html_decode_arena.hex_ent
    and w14, w8, #0xff
    cmp w14, #88
    b.eq html_decode_arena.hex_ent
// Decimal
    add x0, x10, #1
    sub x1, x9, #1
    add x2, x28, #32    // tmp_num (3 pushes = 24)
    call dec_to_i64
    b html_decode_arena.num_done
html_decode_arena.hex_ent:
    cmp x9, #3
    b.lo html_decode_arena.num_bad
    add x0, x10, #2
    sub x1, x9, #2
    add x2, x28, #32
    call hex_to_u64
html_decode_arena.num_done:
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    cbz x8, html_decode_arena.lit_amp
    ldr x8, [x28, #8]    // codepoint
    mov x0, x23
    call emit_codepoint
    add x24, x5, #1
    b html_decode_arena.reload_vec
html_decode_arena.num_bad:
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8

html_decode_arena.lit_amp:
    cmp x3, x4
    b.hs html_decode_arena.adv1
    mov w14, #38
    strb w14, [x23, x3]
    add x3, x3, #1
    b html_decode_arena.adv1

html_decode_arena.done:
    strb wzr, [x23, x3]
    add x8, x3, #1
    ldr x14, [x19, #8]    // add [rbx + DOC_ARENA + ARENA_USED], rax
    add x14, x14, x8
    str x14, [x19, #8]
    ldr x2, [x28]
    cbz x2, html_decode_arena.ret_ok
    str x3, [x2]
html_decode_arena.ret_ok:
    mov x8, x23
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
html_decode_arena.oom:
    ldr x2, [x28]
    cbz x2, html_decode_arena.oom2
    str xzr, [x2]
html_decode_arena.oom2:
    mov w8, #0
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// dom_get_attr(rdi=doc, rsi=node_idx, rdx=name, rcx=name_len, r8=out_vp, r9=out_vl) -> rax=1/0
// ============================================================================
dom_get_attr:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // doc
    mov x21, x2    // name_ptr
    mov x22, x3    // name_len
    mov x23, x4    // out_val_ptr_ptr
    mov x24, x5    // out_val_len_ptr

    cmp w1, #0
    b.mi dom_get_attr.not_found
    ldr w15, [x19, #32]    // cmp esi, [rbx + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs dom_get_attr.not_found

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x1, w1
    lsl x1, x1, #7
    add x16, x8, x1    // mov eax, [rax + rsi + NODE_FIRST_ATTR]
    ldr w8, [x16, #40]
dom_get_attr.loop:
    cmp w8, #0
    b.mi dom_get_attr.not_found
    ldr x3, [x19, #40]    // mov rcx, [rbx + DOC_ATTRS_PTR]
    sxtw x2, w8
    lsl x2, x2, #5    // * ATTR_SIZE (32)
    add x3, x3, x2
    str x3, [x28, #-8]!
    ldr x0, [x3]    // mov rdi, [rcx + ATTR_NAME_PTR]
    ldr w1, [x3, #8]    // mov esi, [rcx + ATTR_NAME_LEN]
    mov x2, x21
    mov x3, x22
    call str_eq_ci
    ldr x3, [x28], #8
    cbnz w8, dom_get_attr.found
    ldr w8, [x3, #12]    // mov eax, [rcx + ATTR_NEXT]
    b dom_get_attr.loop

dom_get_attr.found:
    cbz x23, dom_get_attr.no_vp
    ldr x8, [x3, #16]    // mov rax, [rcx + ATTR_VAL_PTR]
    str x8, [x23]
dom_get_attr.no_vp:
    cbz x24, dom_get_attr.no_vl
    ldr w8, [x3, #24]    // mov eax, [rcx + ATTR_VAL_LEN]
    str x8, [x24]
dom_get_attr.no_vl:
    mov w8, #1
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
dom_get_attr.not_found:
    mov w8, #0
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// dom_set_attr(rdi=doc, rsi=node_idx, rdx=name, rcx=name_len, r8=val, r9=val_len) -> rax=0/-1
// ============================================================================
dom_set_attr:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=node_idx, [rsp+8]=val_copy, [rsp+16]=val_len
    mov x19, x0    // doc
    str x1, [x28]    // node_idx
    mov x21, x2    // name_ptr
    mov x22, x3    // name_len
    mov x23, x4    // val_ptr
    mov x24, x5    // val_len
    str x24, [x28, #16]

    cmp w1, #0
    b.mi dom_set_attr.err
    ldr w15, [x19, #32]    // cmp esi, [rbx + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs dom_set_attr.err

// Duplicate value into arena
    mov x0, x19    // lea rdi, [rbx + DOC_ARENA]
    mov x1, x23
    mov x2, x24
    call arena_strdup
    cbz x8, dom_set_attr.err
    str x8, [x28, #8]

// Search existing attributes for CI match
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    ldr x1, [x28]
    lsl x1, x1, #7
    add x23, x8, x1    // node_ptr
    ldr w8, [x23, #40]    // mov eax, [r14 + NODE_FIRST_ATTR]
dom_set_attr.search:
    cmp w8, #0
    b.mi dom_set_attr.alloc_new
    ldr x3, [x19, #40]    // mov rcx, [rbx + DOC_ATTRS_PTR]
    sxtw x2, w8
    lsl x2, x2, #5
    add x3, x3, x2
    str x3, [x28, #-8]!
    ldr x0, [x3]    // mov rdi, [rcx + ATTR_NAME_PTR]
    ldr w1, [x3, #8]    // mov esi, [rcx + ATTR_NAME_LEN]
    mov x2, x21
    mov x3, x22
    call str_eq_ci
    ldr x3, [x28], #8
    cbnz w8, dom_set_attr.update
    ldr w8, [x3, #12]    // mov eax, [rcx + ATTR_NEXT]
    b dom_set_attr.search

dom_set_attr.update:
    ldr x8, [x28, #8]
    str x8, [x3, #16]    // mov [rcx + ATTR_VAL_PTR], rax
    ldr w8, [x28, #16]
    str w8, [x3, #24]    // mov [rcx + ATTR_VAL_LEN], eax
    mov w8, #0
    b dom_set_attr.ret

dom_set_attr.alloc_new:
    ldr w8, [x19, #48]    // mov eax, [rbx + DOC_ATTR_COUNT]
    ldr w15, [x19, #52]    // cmp eax, [rbx + DOC_ATTR_CAP]
    cmp w8, w15
    b.hs dom_set_attr.err
    mov w24, w8    // new attr idx
    add w8, w8, #1
    str w8, [x19, #48]    // mov [rbx + DOC_ATTR_COUNT], eax

    mov x0, x19    // lea rdi, [rbx + DOC_ARENA]
    mov x1, x21
    mov x2, x22
    call arena_strdup
    cbz x8, dom_set_attr.err

    ldr x3, [x19, #40]    // mov rcx, [rbx + DOC_ATTRS_PTR]
    sxtw x2, w24
    lsl x2, x2, #5
    add x3, x3, x2
    str x8, [x3]    // mov [rcx + ATTR_NAME_PTR], rax
    str w22, [x3, #8]    // mov [rcx + ATTR_NAME_LEN], r13d
    ldr x8, [x28, #8]
    str x8, [x3, #16]    // mov [rcx + ATTR_VAL_PTR], rax
    ldr w8, [x28, #16]
    str w8, [x3, #24]    // mov [rcx + ATTR_VAL_LEN], eax
    ldr w8, [x23, #40]    // mov eax, [r14 + NODE_FIRST_ATTR]
    str w8, [x3, #12]    // mov [rcx + ATTR_NEXT], eax
    str w24, [x23, #40]    // mov [r14 + NODE_FIRST_ATTR], r15d
    mov w8, #0
    b dom_set_attr.ret

dom_set_attr.err:
    mov x8, #-1
dom_set_attr.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: html_parse_into(rdi=doc, rsi=root_idx, rdx=html_ptr, rcx=html_len) -> rax=0
// Core HTML5 tokenizer + tree builder.
// ============================================================================
// Stack frame layout:
//   [rbp - 1024 .. rbp - 1]: open element stack (256 dwords)
//   [rbp - 1032]: doc_ptr
//   [rbp - 1040]: html_ptr
//   [rbp - 1048]: html_len
//   [rbp - 1056]: stack_depth (sp)
//   [rbp - 1064]: tmp1 / attr_name_ptr
//   [rbp - 1072]: tmp2 / attr_name_len
//   [rbp - 1080]: tmp3 / tag_name_ptr
//   [rbp - 1088]: tmp4 / tag_name_len
//   [rbp - 1096]: cur_node_idx
//   [rbp - 1104]: self_closing
//   [rbp - 1112]: decoded_len
//   [rbp - 1120]: tmp_val_ptr
//   [rbp - 1128]: tmp_val_len

html_parse_into:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1136    // sub rsp, HP_FRAME

    sub x16, x20, #1032    // mov [rbp - HP_DOC], rdi
    str x0, [x16]
    sub x16, x20, #1040    // mov [rbp - HP_HTML], rdx
    str x2, [x16]
    sub x16, x20, #1048    // mov [rbp - HP_LEN], rcx
    str x3, [x16]
    sub x16, x20, #1024    // mov [rbp - HP_STACK_OFF], esi  ; stack[0] = root_idx
    str w1, [x16]
    mov x14, #1    // mov qword [rbp - HP_SP], 1
    sub x16, x20, #1056
    str x14, [x16]

    mov x21, x2    // html_ptr
    mov x22, x3    // html_len
    mov w23, #0    // pos = 0

html_parse_into.main_loop:
    cmp x23, x22
    b.hs html_parse_into.done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #60
    b.eq html_parse_into.handle_lt

// Scan text until next '<' or EOF (SSE2 fast-path)
    mov x24, x23    // text_start
    add x23, x23, #1
    mov x0, x21
    mov x1, x23
    mov x2, x22
    call html_scan_lt
    mov x23, x8

html_parse_into.emit_text:
    mov x2, x23
    sub x2, x2, x24    // text_len
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    add x1, x21, x24
    sub x3, x20, #1112    // lea rcx, [rbp - HP_DEC_LEN]
    call html_decode_arena
    cbz x8, html_parse_into.main_loop
    sub x16, x20, #1112    // mov rcx, [rbp - HP_DEC_LEN]
    ldr x3, [x16]
    cbz x3, html_parse_into.main_loop
    mov x19, x8    // decoded_ptr

// Get current parent = stack[sp - 1]
    sub x16, x20, #1056    // mov rax, [rbp - HP_SP]
    ldr x8, [x16]
    sub x8, x8, #1
    add x16, x20, x8, lsl #2    // mov ecx, [rbp - HP_STACK_OFF + rax * 4]
    sub x16, x16, #1024
    ldr w3, [x16]
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    mov w1, #2    // mov esi, NODE_TEXT
    mov w2, #0
    call dom_alloc_node
    cmp x8, #0
    b.mi html_parse_into.main_loop

// Store decoded text ptr & len in new text node
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    ldr x2, [x0, #24]    // mov rdx, [rdi + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x2, x8    // mov [rdx + rax + NODE_TEXT_PTR], rbx
    str x19, [x16, #24]
    sub x16, x20, #1112    // mov ecx, [rbp - HP_DEC_LEN]
    ldr w3, [x16]
    add x16, x2, x8    // mov [rdx + rax + NODE_TEXT_LEN], ecx
    str w3, [x16, #32]

// If current parent is TAG_TITLE and DOC_TITLE_LEN == 0, capture title
    sub x16, x20, #1056    // mov rax, [rbp - HP_SP]
    ldr x8, [x16]
    sub x8, x8, #1
    add x16, x20, x8, lsl #2    // mov eax, [rbp - HP_STACK_OFF + rax * 4]
    sub x16, x16, #1024
    ldr w8, [x16]
    lsl x8, x8, #7
    add x16, x2, x8    // cmp dword [rdx + rax + NODE_TAG_ID], TAG_TITLE
    ldr w14, [x16, #4]
    cmp w14, #3
    b.ne html_parse_into.main_loop
    // cmp dword [rdi + DOC_TITLE_LEN], 0
    ldr w14, [x0, #64]
    cbnz w14, html_parse_into.main_loop
// Trim leading/trailing whitespace on title
    mov x1, x19
    sub x16, x20, #1112    // mov ecx, [rbp - HP_DEC_LEN]
    ldr w3, [x16]
html_parse_into.t_ltrim:
    cbz w3, html_parse_into.main_loop
    ldrb w8, [x1]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls html_parse_into.t_linc
    b html_parse_into.t_rtrim
html_parse_into.t_linc:
    add x1, x1, #1
    sub w3, w3, #1
    b html_parse_into.t_ltrim
html_parse_into.t_rtrim:
    cbz w3, html_parse_into.main_loop
    add x16, x1, x3
    ldrb w8, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls html_parse_into.t_rdec
    b html_parse_into.t_set
html_parse_into.t_rdec:
    sub w3, w3, #1
    b html_parse_into.t_rtrim
html_parse_into.t_set:
    str x1, [x0, #56]    // mov [rdi + DOC_TITLE_PTR], rsi
    str w3, [x0, #64]    // mov [rdi + DOC_TITLE_LEN], ecx
    b html_parse_into.main_loop

html_parse_into.handle_lt:
    add x8, x23, #1
    cmp x8, x22
    b.hs html_parse_into.done
    add x16, x21, x23
    ldrb w8, [x16, #1]

// Comment or declaration: <! ...>
    and w14, w8, #0xff
    cmp w14, #33
    b.eq html_parse_into.handle_bang
// Processing instruction: <? ...>
    and w14, w8, #0xff
    cmp w14, #63
    b.eq html_parse_into.skip_to_gt
// Closing tag: </ ...>
    and w14, w8, #0xff
    cmp w14, #47
    b.eq html_parse_into.handle_close

// Opening tag must start with ASCII letter
    mov w3, w8
    orr w3, w3, #0x20
    and w14, w3, #0xff
    cmp w14, #97
    b.lo html_parse_into.literal_lt
    and w14, w3, #0xff
    cmp w14, #122
    b.hi html_parse_into.literal_lt
    b html_parse_into.handle_open

html_parse_into.literal_lt:
// Treat stray '<' as 1-char text
    mov x24, x23
    add x23, x23, #1
    b html_parse_into.emit_text

html_parse_into.handle_bang:
// Check "<!--"
    add x8, x23, #4
    cmp x8, x22
    b.hi html_parse_into.skip_to_gt
    add x16, x21, x23
    ldrb w14, [x16, #2]
    cmp w14, #45
    b.ne html_parse_into.skip_to_gt
    add x16, x21, x23
    ldrb w14, [x16, #3]
    cmp w14, #45
    b.ne html_parse_into.skip_to_gt
// Scan until "-->" using SSE2 scan for '-'
    add x23, x23, #4
html_parse_into.scan_comment:
    add x8, x23, #2
    cmp x8, x22
    b.hs html_parse_into.eof_comment
    mov x0, x21
    mov x1, x23
    mov x2, x22
    mov w14, #45
    bfi x3, x14, #0, #8
    call html_scan_byte
    mov x23, x8
    add x8, x23, #2
    cmp x8, x22
    b.hs html_parse_into.eof_comment
    add x16, x21, x23
    ldrb w14, [x16, #1]
    cmp w14, #45
    b.ne html_parse_into.sc_inc
    add x16, x21, x23
    ldrb w14, [x16, #2]
    cmp w14, #62
    b.ne html_parse_into.sc_inc
    add x23, x23, #3
    b html_parse_into.main_loop
html_parse_into.sc_inc:
    add x23, x23, #1
    b html_parse_into.scan_comment
html_parse_into.eof_comment:
    mov x23, x22
    b html_parse_into.done

html_parse_into.skip_to_gt:
    add x23, x23, #1
    mov x0, x21
    mov x1, x23
    mov x2, x22
    mov w14, #62
    bfi x3, x14, #0, #8
    call html_scan_byte
    mov x23, x8
    cmp x23, x22
    b.hs html_parse_into.done
    add x23, x23, #1
    b html_parse_into.main_loop

html_parse_into.handle_close:
    add x23, x23, #2    // skip "</"
html_parse_into.cl_ws:
    cmp x23, x22
    b.hs html_parse_into.done
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.ls html_parse_into.cl_ws_inc
    b html_parse_into.cl_name
html_parse_into.cl_ws_inc:
    add x23, x23, #1
    b html_parse_into.cl_ws
html_parse_into.cl_name:
    mov x24, x23
html_parse_into.cl_scan:
    cmp x23, x22
    b.hs html_parse_into.cl_name_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #62
    b.eq html_parse_into.cl_name_done
    and w14, w8, #0xff
    cmp w14, #32
    b.ls html_parse_into.cl_name_done
    and w14, w8, #0xff
    cmp w14, #47
    b.eq html_parse_into.cl_name_done
    add x23, x23, #1
    b html_parse_into.cl_scan
html_parse_into.cl_name_done:
    mov x19, x23
    sub x19, x19, x24    // close tag name len
// Advance past '>' (SSE2 fast-path)
    mov x0, x21
    mov x1, x23
    mov x2, x22
    mov w14, #62
    bfi x3, x14, #0, #8
    call html_scan_byte
    mov x23, x8
    cmp x23, x22
    b.hs html_parse_into.cl_match
    add x23, x23, #1
html_parse_into.cl_match:
    cbz x19, html_parse_into.main_loop
    add x0, x21, x24
    mov x1, x19
    call dom_tag_from_name
    mov w4, w8    // closing tag_id

// Search stack from sp-1 down to 1 (never pop root at 0)
    sub x16, x20, #1056    // mov r9, [rbp - HP_SP]
    ldr x5, [x16]
    sub x5, x5, #1
    sub x16, x20, #1032    // mov r10, [rbp - HP_DOC]
    ldr x9, [x16]
    ldr x9, [x9, #24]    // mov r10, [r10 + DOC_NODES_PTR]
html_parse_into.pop_search:
    cmp x5, #1
    b.lt html_parse_into.main_loop
    add x16, x20, x5, lsl #2    // mov eax, [rbp - HP_STACK_OFF + r9 * 4]
    sub x16, x16, #1024
    ldr w8, [x16]
    lsl x8, x8, #7
    add x16, x9, x8    // mov ecx, [r10 + rax + NODE_TAG_ID]
    ldr w3, [x16, #4]
    cmp w3, w4
    b.ne html_parse_into.pop_next
    cmp w4, #56    // cmp r8d, TAG_UNKNOWN
    b.ne html_parse_into.pop_found
// For TAG_UNKNOWN, compare stored tag name CI
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x16, x9, x8    // mov rdi, [r10 + rax + NODE_TEXT_PTR]
    ldr x0, [x16, #24]
    add x16, x9, x8    // mov esi, [r10 + rax + NODE_TEXT_LEN]
    ldr w1, [x16, #32]
    add x2, x21, x24
    mov x3, x19
    call str_eq_ci
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbnz w8, html_parse_into.pop_found
html_parse_into.pop_next:
    sub x5, x5, #1
    b html_parse_into.pop_search
html_parse_into.pop_found:
    sub x16, x20, #1056    // mov [rbp - HP_SP], r9
    str x5, [x16]
    b html_parse_into.main_loop

html_parse_into.handle_open:
    add x23, x23, #1    // skip '<'
    mov x24, x23    // tag_name_start
html_parse_into.op_name:
    cmp x23, x22
    b.hs html_parse_into.op_name_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #62
    b.eq html_parse_into.op_name_done
    and w14, w8, #0xff
    cmp w14, #47
    b.eq html_parse_into.op_name_done
    and w14, w8, #0xff
    cmp w14, #32
    b.ls html_parse_into.op_name_done
    add x23, x23, #1
    b html_parse_into.op_name
html_parse_into.op_name_done:
    add x8, x21, x24
    sub x16, x20, #1080    // mov [rbp - HP_TNAME_PTR], rax
    str x8, [x16]
    mov x19, x23
    sub x19, x19, x24
    sub x16, x20, #1088    // mov [rbp - HP_TNAME_LEN], rbx
    str x19, [x16]

html_parse_into.create_elem:
    sub x16, x20, #1080    // mov rdi, [rbp - HP_TNAME_PTR]
    ldr x0, [x16]
    sub x16, x20, #1088    // mov rsi, [rbp - HP_TNAME_LEN]
    ldr x1, [x16]
    call dom_tag_from_name
    mov x19, x8    // tag_id

// HTML4/HTML5 standard implicit tag auto-closing rules:
// 1) Block start tags close an open <p> at top of stack
// 2) <li> closes an open <li>
// 3) <td>/<th> closes an open <td>/<th>; <tr> closes open <td>/<th>/<tr>
    sub x16, x20, #1056    // mov r8, [rbp - HP_SP]
    ldr x4, [x16]
    cmp x4, #2
    b.lo html_parse_into.after_auto_close
    sub x16, x20, #1032    // mov r9, [rbp - HP_DOC]
    ldr x5, [x16]
    ldr x5, [x5, #24]    // mov r9, [r9 + DOC_NODES_PTR]
    add x16, x20, x4, lsl #2    // mov eax, [rbp - HP_STACK_OFF + (r8 - 1) * 4]
    sub x16, x16, #1028
    ldr w8, [x16]
    lsl x8, x8, #7
    add x16, x5, x8    // mov ecx, [r9 + rax + NODE_TAG_ID]  ; top_tag_id
    ldr w3, [x16, #4]

    cmp w3, #13    // cmp ecx, TAG_P
    b.ne html_parse_into.ac_chk_li
// Does opening tag rbx close <p>?
    cmp w19, #13    // cmp ebx, TAG_P
    b.eq html_parse_into.ac_pop1
    cmp w19, #32    // cmp ebx, TAG_TABLE
    b.eq html_parse_into.ac_pop1
    cmp w19, #14    // cmp ebx, TAG_DIV
    b.eq html_parse_into.ac_pop1
    cmp w19, #27    // cmp ebx, TAG_BLOCKQUOTE
    b.eq html_parse_into.ac_pop1
    cmp w19, #22    // cmp ebx, TAG_UL
    b.eq html_parse_into.ac_pop1
    cmp w19, #23    // cmp ebx, TAG_OL
    b.eq html_parse_into.ac_pop1
    cmp w19, #30    // cmp ebx, TAG_HR
    b.eq html_parse_into.ac_pop1
    cmp w19, #25    // cmp ebx, TAG_PRE
    b.eq html_parse_into.ac_pop1
    cmp w19, #38    // cmp ebx, TAG_FORM
    b.eq html_parse_into.ac_pop1
    cmp w19, #15    // cmp ebx, TAG_SECTION
    b.eq html_parse_into.ac_pop1
    cmp w19, #16    // cmp ebx, TAG_ARTICLE
    b.eq html_parse_into.ac_pop1
    cmp w19, #17    // cmp ebx, TAG_MAIN
    b.eq html_parse_into.ac_pop1
    cmp w19, #18    // cmp ebx, TAG_HEADER
    b.eq html_parse_into.ac_pop1
    cmp w19, #19    // cmp ebx, TAG_NAV
    b.eq html_parse_into.ac_pop1
    cmp w19, #20    // cmp ebx, TAG_FOOTER
    b.eq html_parse_into.ac_pop1
    cmp w19, #59    // cmp ebx, TAG_ASIDE
    b.eq html_parse_into.ac_pop1
    cmp w19, #42    // cmp ebx, TAG_CENTER
    b.eq html_parse_into.ac_pop1
    cmp w19, #7    // cmp ebx, TAG_H1
    b.lo html_parse_into.ac_p_unk
    cmp w19, #12    // cmp ebx, TAG_H6
    b.ls html_parse_into.ac_pop1
html_parse_into.ac_p_unk:
    cmp w19, #56    // cmp ebx, TAG_UNKNOWN
    b.ne html_parse_into.after_auto_close
// Also close <p> on <dl>, <dt>, <dd>, <address>
    sub x16, x20, #1080    // mov rdi, [rbp - HP_TNAME_PTR]
    ldr x0, [x16]
    sub x16, x20, #1088    // mov rsi, [rbp - HP_TNAME_LEN]
    ldr x1, [x16]
    adrp x2, s_tag_dl
    add x2, x2, :lo12:s_tag_dl
    mov w3, #2
    call str_eq_ci
    cbnz w8, html_parse_into.ac_pop1
    sub x16, x20, #1080    // mov rdi, [rbp - HP_TNAME_PTR]
    ldr x0, [x16]
    sub x16, x20, #1088    // mov rsi, [rbp - HP_TNAME_LEN]
    ldr x1, [x16]
    adrp x2, s_tag_dt
    add x2, x2, :lo12:s_tag_dt
    mov w3, #2
    call str_eq_ci
    cbnz w8, html_parse_into.ac_pop1
    sub x16, x20, #1080    // mov rdi, [rbp - HP_TNAME_PTR]
    ldr x0, [x16]
    sub x16, x20, #1088    // mov rsi, [rbp - HP_TNAME_LEN]
    ldr x1, [x16]
    adrp x2, s_tag_dd
    add x2, x2, :lo12:s_tag_dd
    mov w3, #2
    call str_eq_ci
    cbnz w8, html_parse_into.ac_pop1
    sub x16, x20, #1080    // mov rdi, [rbp - HP_TNAME_PTR]
    ldr x0, [x16]
    sub x16, x20, #1088    // mov rsi, [rbp - HP_TNAME_LEN]
    ldr x1, [x16]
    adrp x2, s_tag_address
    add x2, x2, :lo12:s_tag_address
    mov w3, #7
    call str_eq_ci
    cbnz w8, html_parse_into.ac_pop1
    b html_parse_into.after_auto_close

html_parse_into.ac_chk_li:
    cmp w19, #24    // cmp ebx, TAG_LI
    b.ne html_parse_into.ac_chk_cell
    cmp w3, #24    // cmp ecx, TAG_LI
    b.eq html_parse_into.ac_pop1
    b html_parse_into.after_auto_close

html_parse_into.ac_chk_cell:
    cmp w19, #35    // cmp ebx, TAG_TD
    b.eq html_parse_into.ac_is_cell
    cmp w19, #34    // cmp ebx, TAG_TH
    b.eq html_parse_into.ac_is_cell
    cmp w19, #33    // cmp ebx, TAG_TR
    b.eq html_parse_into.ac_is_tr
    b html_parse_into.after_auto_close
html_parse_into.ac_is_cell:
    cmp w3, #35    // cmp ecx, TAG_TD
    b.eq html_parse_into.ac_pop1
    cmp w3, #34    // cmp ecx, TAG_TH
    b.eq html_parse_into.ac_pop1
    b html_parse_into.after_auto_close
html_parse_into.ac_is_tr:
    cmp w3, #35    // cmp ecx, TAG_TD
    b.eq html_parse_into.ac_pop_tr
    cmp w3, #34    // cmp ecx, TAG_TH
    b.eq html_parse_into.ac_pop_tr
    cmp w3, #33    // cmp ecx, TAG_TR
    b.eq html_parse_into.ac_pop1
    b html_parse_into.after_auto_close
html_parse_into.ac_pop_tr:
    sub x16, x20, #1056    // dec qword [rbp - HP_SP]
    ldr x14, [x16]
    sub x14, x14, #1
    str x14, [x16]
    sub x16, x20, #1056    // mov r8, [rbp - HP_SP]
    ldr x4, [x16]
    cmp x4, #2
    b.lo html_parse_into.after_auto_close
    add x16, x20, x4, lsl #2    // mov eax, [rbp - HP_STACK_OFF + (r8 - 1) * 4]
    sub x16, x16, #1028
    ldr w8, [x16]
    lsl x8, x8, #7
    add x16, x5, x8    // mov ecx, [r9 + rax + NODE_TAG_ID]
    ldr w3, [x16, #4]
    cmp w3, #33    // cmp ecx, TAG_TR
    b.eq html_parse_into.ac_pop1
    b html_parse_into.after_auto_close
html_parse_into.ac_pop1:
    sub x16, x20, #1056    // dec qword [rbp - HP_SP]
    ldr x14, [x16]
    sub x14, x14, #1
    str x14, [x16]

html_parse_into.after_auto_close:
// Allocate NODE_ELEMENT under cur parent
    sub x16, x20, #1056    // mov rax, [rbp - HP_SP]
    ldr x8, [x16]
    sub x8, x8, #1
    add x16, x20, x8, lsl #2    // mov ecx, [rbp - HP_STACK_OFF + rax * 4]
    sub x16, x16, #1024
    ldr w3, [x16]
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    mov w1, #1    // mov esi, NODE_ELEMENT
    mov w2, w19
    call dom_alloc_node
    sub x16, x20, #1096    // mov [rbp - HP_NEW_NODE], rax
    str x8, [x16]
    cmp x8, #0
    b.mi html_parse_into.skip_to_gt

// If TAG_UNKNOWN, store lowercase tag name in NODE_TEXT_PTR/LEN
    cmp w19, #56    // cmp ebx, TAG_UNKNOWN
    b.ne html_parse_into.chk_body
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    // lea rdi, [rdi + DOC_ARENA]
    sub x16, x20, #1080    // mov rsi, [rbp - HP_TNAME_PTR]
    ldr x1, [x16]
    sub x16, x20, #1088    // mov rdx, [rbp - HP_TNAME_LEN]
    ldr x2, [x16]
    call arena_strdup
    cbz x8, html_parse_into.unk_stored
    sub x16, x20, #1088    // mov rcx, [rbp - HP_TNAME_LEN]
    ldr x3, [x16]
    mov w4, #0
html_parse_into.unk_lc:
    cmp x4, x3
    b.hs html_parse_into.unk_stored
    ldrb w2, [x8, x4]
    and w14, w2, #0xff
    cmp w14, #65
    b.lo html_parse_into.unk_lc_n
    and w14, w2, #0xff
    cmp w14, #90
    b.hi html_parse_into.unk_lc_n
    orr w14, w2, #0x20
    bfi x2, x14, #0, #8
    strb w2, [x8, x4]
html_parse_into.unk_lc_n:
    add x4, x4, #1
    b html_parse_into.unk_lc
html_parse_into.unk_stored:
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    ldr x2, [x0, #24]    // mov rdx, [rdi + DOC_NODES_PTR]
    sub x16, x20, #1096    // mov rcx, [rbp - HP_NEW_NODE]
    ldr x3, [x16]
    lsl x3, x3, #7
    add x16, x2, x3    // mov [rdx + rcx + NODE_TEXT_PTR], rax
    str x8, [x16, #24]
    sub x16, x20, #1088    // mov eax, [rbp - HP_TNAME_LEN]
    ldr w8, [x16]
    add x16, x2, x3    // mov [rdx + rcx + NODE_TEXT_LEN], eax
    str w8, [x16, #32]
    b html_parse_into.parse_attrs

html_parse_into.chk_body:
    cmp w19, #45    // cmp ebx, TAG_SVG
    b.ne html_parse_into.chk_body2
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    ldr x2, [x0, #24]    // mov rdx, [rdi + DOC_NODES_PTR]
    sub x16, x20, #1096    // mov rcx, [rbp - HP_NEW_NODE]
    ldr x3, [x16]
    lsl x3, x3, #7
    add x16, x2, x3    // or dword [rdx + rcx + NODE_FLAGS], NFLAG_IS_SVG
    ldr w14, [x16, #36]
    orr w14, w14, #0x20
    str w14, [x16, #36]
    b html_parse_into.parse_attrs
html_parse_into.chk_body2:
    cmp w19, #6    // cmp ebx, TAG_BODY
    b.ne html_parse_into.parse_attrs
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    ldr w14, [x0, #68]    // cmp dword [rdi + DOC_BODY_NODE], -1
    cmn w14, #1
    b.ne html_parse_into.parse_attrs
    sub x16, x20, #1096    // mov eax, [rbp - HP_NEW_NODE]
    ldr w8, [x16]
    str w8, [x0, #68]    // mov [rdi + DOC_BODY_NODE], eax

html_parse_into.parse_attrs:
    sub x16, x20, #1104    // mov qword [rbp - HP_SELF_CLOSE], 0
    str xzr, [x16]
html_parse_into.attr_loop:
    cmp x23, x22
    b.hs html_parse_into.attrs_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls html_parse_into.attr_ws
    and w14, w8, #0xff
    cmp w14, #62
    b.eq html_parse_into.attr_gt
    and w14, w8, #0xff
    cmp w14, #47
    b.eq html_parse_into.attr_slash

// Read attribute name
    mov x24, x23
html_parse_into.an_scan:
    cmp x23, x22
    b.hs html_parse_into.an_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls html_parse_into.an_done
    and w14, w8, #0xff
    cmp w14, #61
    b.eq html_parse_into.an_done
    and w14, w8, #0xff
    cmp w14, #62
    b.eq html_parse_into.an_done
    and w14, w8, #0xff
    cmp w14, #47
    b.eq html_parse_into.an_done
    add x23, x23, #1
    b html_parse_into.an_scan
html_parse_into.an_done:
    add x8, x21, x24
    sub x16, x20, #1064    // mov [rbp - HP_ANAME_PTR], rax
    str x8, [x16]
    mov x8, x23
    sub x8, x8, x24
    sub x16, x20, #1072    // mov [rbp - HP_ANAME_LEN], rax
    str x8, [x16]
    cbz x8, html_parse_into.attr_ws    // avoid stall

// Skip whitespace before possible '='
html_parse_into.av_ws1:
    cmp x23, x22
    b.hs html_parse_into.attr_bool
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi html_parse_into.av_chk_eq
    add x23, x23, #1
    b html_parse_into.av_ws1
html_parse_into.av_chk_eq:
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne html_parse_into.attr_bool
    add x23, x23, #1    // skip '='
html_parse_into.av_ws2:
    cmp x23, x22
    b.hs html_parse_into.attr_bool
    ldrb w14, [x21, x23]
    cmp w14, #32
    b.hi html_parse_into.av_read
    add x23, x23, #1
    b html_parse_into.av_ws2

html_parse_into.av_read:
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq html_parse_into.av_quoted
    and w14, w8, #0xff
    cmp w14, #39
    b.eq html_parse_into.av_quoted
// Unquoted value
    mov x24, x23
html_parse_into.av_unq:
    cmp x23, x22
    b.hs html_parse_into.av_unq_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls html_parse_into.av_unq_done
    and w14, w8, #0xff
    cmp w14, #62
    b.eq html_parse_into.av_unq_done
    and w14, w8, #0xff
    cmp w14, #47
    b.ne html_parse_into.av_unq_inc
    add x3, x23, #1
    cmp x3, x22
    b.hs html_parse_into.av_unq_inc
    ldrb w14, [x21, x3]
    cmp w14, #62
    b.eq html_parse_into.av_unq_done
html_parse_into.av_unq_inc:
    add x23, x23, #1
    b html_parse_into.av_unq
html_parse_into.av_unq_done:
    add x1, x21, x24
    mov x2, x23
    sub x2, x2, x24
    b html_parse_into.av_decode

html_parse_into.av_quoted:
    bfi x3, x8, #0, #8    // quote char
    add x23, x23, #1
    mov x24, x23
    mov x0, x21
    mov x1, x23
    mov x2, x22
    call html_scan_byte
    mov x23, x8
    mov x2, x23
    sub x2, x2, x24
    cmp x23, x22
    b.hs html_parse_into.av_qdone
    add x23, x23, #1    // skip closing quote
html_parse_into.av_qdone:
    add x1, x21, x24

html_parse_into.av_decode:
// Decode entities in attribute value into arena
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    sub x3, x20, #1112    // lea rcx, [rbp - HP_DEC_LEN]
    call html_decode_arena
    mov x4, x8
    sub x16, x20, #1112    // mov r9, [rbp - HP_DEC_LEN]
    ldr x5, [x16]
    b html_parse_into.attr_store

html_parse_into.attr_bool:
    adrp x4, tname_none
    add x4, x4, :lo12:tname_none
    mov w5, #0

html_parse_into.attr_store:
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    sub x16, x20, #1096    // mov rsi, [rbp - HP_NEW_NODE]
    ldr x1, [x16]
    sub x16, x20, #1064    // mov rdx, [rbp - HP_ANAME_PTR]
    ldr x2, [x16]
    sub x16, x20, #1072    // mov rcx, [rbp - HP_ANAME_LEN]
    ldr x3, [x16]
    call dom_set_attr

// If onclick attr, set NFLAG_HAS_CLICK
    sub x16, x20, #1072    // cmp qword [rbp - HP_ANAME_LEN], 7
    ldr x14, [x16]
    cmp x14, #7
    b.ne html_parse_into.attr_loop
    sub x16, x20, #1064    // mov rdi, [rbp - HP_ANAME_PTR]
    ldr x0, [x16]
    adrp x1, s_attr_onclick
    add x1, x1, :lo12:s_attr_onclick
    mov w2, #7
    call str_casecmp
    cbnz x8, html_parse_into.attr_loop
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    ldr x2, [x0, #24]    // mov rdx, [rdi + DOC_NODES_PTR]
    sub x16, x20, #1096    // mov rcx, [rbp - HP_NEW_NODE]
    ldr x3, [x16]
    lsl x3, x3, #7
    add x16, x2, x3    // or dword [rdx + rcx + NODE_FLAGS], NFLAG_HAS_CLICK
    ldr w14, [x16, #36]
    orr w14, w14, #0x4
    str w14, [x16, #36]
    b html_parse_into.attr_loop

html_parse_into.attr_ws:
    add x23, x23, #1
    b html_parse_into.attr_loop
html_parse_into.attr_slash:
    add x8, x23, #1
    cmp x8, x22
    b.hs html_parse_into.attr_ws
    ldrb w14, [x21, x8]
    cmp w14, #62
    b.ne html_parse_into.attr_ws
    mov x14, #1    // mov qword [rbp - HP_SELF_CLOSE], 1
    sub x16, x20, #1104
    str x14, [x16]
    add x23, x23, #2
    b html_parse_into.attrs_done
html_parse_into.attr_gt:
    add x23, x23, #1

html_parse_into.attrs_done:
// Handle <input>: allocate 256-byte editable buffer and copy initial value
    cmp w19, #39    // cmp ebx, TAG_INPUT
    b.ne html_parse_into.chk_raw
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    // lea rdi, [rdi + DOC_ARENA]
    mov w1, #256
    call arena_alloc
    cbz x8, html_parse_into.chk_raw
    str x8, [x28, #-8]!
    mov x0, x8
    mov w1, #256
    call mem_zero
    ldr x8, [x28], #8
    mov x24, x8    // input_buf
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    ldr x2, [x0, #24]    // mov rdx, [rdi + DOC_NODES_PTR]
    sub x16, x20, #1096    // mov rcx, [rbp - HP_NEW_NODE]
    ldr x3, [x16]
    lsl x3, x3, #7
    add x16, x2, x3    // mov [rdx + rcx + NODE_INPUT_BUF], r15
    str x24, [x16, #108]

// Copy initial 'value' attribute if present
    sub x16, x20, #1096    // mov rsi, [rbp - HP_NEW_NODE]
    ldr x1, [x16]
    adrp x2, s_attr_value
    add x2, x2, :lo12:s_attr_value
    mov w3, #5
    sub x4, x20, #1120    // lea r8, [rbp - HP_TMP_VP]
    sub x5, x20, #1128    // lea r9, [rbp - HP_TMP_VL]
    call dom_get_attr
    cbz w8, html_parse_into.chk_raw
    sub x16, x20, #1128    // mov rcx, [rbp - HP_TMP_VL]
    ldr x3, [x16]
    cmp x3, #255
    b.ls html_parse_into.inp_len_ok
    mov w3, #255
html_parse_into.inp_len_ok:
    str x3, [x28, #-8]!
    mov x0, x24
    sub x16, x20, #1120    // mov rsi, [rbp - HP_TMP_VP]
    ldr x1, [x16]
    mov x2, x3
    call mem_copy
    ldr x3, [x28], #8
    strb wzr, [x24, x3]
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    ldr x2, [x0, #24]    // mov rdx, [rdi + DOC_NODES_PTR]
    sub x16, x20, #1096    // mov rax, [rbp - HP_NEW_NODE]
    ldr x8, [x16]
    lsl x8, x8, #7
    add x16, x2, x8    // mov [rdx + rax + NODE_INPUT_LEN], ecx
    str w3, [x16, #116]

html_parse_into.chk_raw:
    sub x16, x20, #1104    // cmp qword [rbp - HP_SELF_CLOSE], 1
    ldr x14, [x16]
    cmp x14, #1
    b.eq html_parse_into.main_loop

// Raw text elements: <script>, <style>, and <noscript> (scripting-enabled HTML5)
    cmp w19, #5    // cmp ebx, TAG_SCRIPT
    b.eq html_parse_into.raw_script
    cmp w19, #4    // cmp ebx, TAG_STYLE
    b.eq html_parse_into.raw_style
    cmp w19, #60    // cmp ebx, TAG_NOSCRIPT
    b.eq html_parse_into.raw_noscript

// Void elements: never push onto stack
    sub x16, x20, #1080    // mov rdi, [rbp - HP_TNAME_PTR]
    ldr x0, [x16]
    sub x16, x20, #1088    // mov rsi, [rbp - HP_TNAME_LEN]
    ldr x1, [x16]
    mov w2, w19
    call is_void_tag
    cbnz w8, html_parse_into.main_loop

// Push element onto open-tag stack
    sub x16, x20, #1056    // mov rax, [rbp - HP_SP]
    ldr x8, [x16]
    cmp x8, #255
    b.hs html_parse_into.main_loop
    sub x16, x20, #1096    // mov ecx, [rbp - HP_NEW_NODE]
    ldr w3, [x16]
    add x16, x20, x8, lsl #2    // mov [rbp - HP_STACK_OFF + rax * 4], ecx
    sub x16, x16, #1024
    str w3, [x16]
    add x8, x8, #1
    sub x16, x20, #1056    // mov [rbp - HP_SP], rax
    str x8, [x16]
    b html_parse_into.main_loop

html_parse_into.raw_script:
    adrp x2, s_end_script
    add x2, x2, :lo12:s_end_script
    mov w3, #8
    b html_parse_into.raw_scan
html_parse_into.raw_style:
    adrp x2, s_end_style
    add x2, x2, :lo12:s_end_style
    mov w3, #7
    b html_parse_into.raw_scan
html_parse_into.raw_noscript:
    adrp x2, s_end_noscript
    add x2, x2, :lo12:s_end_noscript
    mov w3, #10
html_parse_into.raw_scan:
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    call str_find_substr_ci
    cmp x8, #0
    b.mi html_parse_into.raw_to_eof
    mov x24, x8    // raw text len
    b html_parse_into.raw_store
html_parse_into.raw_to_eof:
    mov x24, x22
    sub x24, x24, x23
html_parse_into.raw_store:
    cbz x24, html_parse_into.raw_advance
// Copy raw text into arena without entity decoding
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    // lea rdi, [rdi + DOC_ARENA]
    add x1, x21, x23
    mov x2, x24
    call arena_strdup
    cbz x8, html_parse_into.raw_advance
    mov x19, x8
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    mov w1, #2    // mov esi, NODE_TEXT
    mov w2, #0
    sub x16, x20, #1096    // mov ecx, [rbp - HP_NEW_NODE]
    ldr w3, [x16]
    call dom_alloc_node
    cmp x8, #0
    b.mi html_parse_into.raw_advance
    sub x16, x20, #1032    // mov rdi, [rbp - HP_DOC]
    ldr x0, [x16]
    ldr x2, [x0, #24]    // mov rdx, [rdi + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x2, x8    // mov [rdx + rax + NODE_TEXT_PTR], rbx
    str x19, [x16, #24]
    add x16, x2, x8    // mov [rdx + rax + NODE_TEXT_LEN], r15d
    str w24, [x16, #32]
html_parse_into.raw_advance:
    add x23, x23, x24
// Skip past closing </script...> / </style...>
    b html_parse_into.skip_to_gt

html_parse_into.done:
    mov w8, #0
    add x28, x28, #1136    // add rsp, HP_FRAME
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// html_parse(rdi=doc_ptr, rsi=html_ptr, rdx=html_len) -> rax = 0 ok
// ============================================================================
html_parse:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2

    call dom_reset
    str x21, [x19, #120]    // mov [rbx + DOC_RAW_HTML_PTR], r12
    str w22, [x19, #128]    // mov [rbx + DOC_RAW_HTML_LEN], r13d

// Allocate root NODE_DOCUMENT (node 0)
    mov x0, x19
    mov w1, #3    // mov esi, NODE_DOCUMENT
    mov w2, #0
    mov w3, #-1
    call dom_alloc_node
    cmp x8, #0
    b.mi html_parse.err

    mov x0, x19
    mov w1, #0    // root = 0
    mov x2, x21
    mov x3, x22
    call html_parse_into

// Fallback DOC_BODY_NODE to 0 if no <body> was encountered
    ldr w14, [x19, #68]    // cmp dword [rbx + DOC_BODY_NODE], -1
    cmn w14, #1
    b.ne html_parse.ok
    str wzr, [x19, #68]    // mov dword [rbx + DOC_BODY_NODE], 0
html_parse.ok:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
html_parse.err:
    mov x8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// html_parse_fragment(rdi=doc_ptr, rsi=parent_node_idx, rdx=html_ptr, rcx=html_len) -> rax
// ============================================================================
html_parse_fragment:
    cmp w1, #0
    b.mi html_parse_fragment.err
    ldr w15, [x0, #32]    // cmp esi, [rdi + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs html_parse_fragment.err
    b html_parse_into
html_parse_fragment.err:
    mov x8, #-1
    return

// ============================================================================
// dom_get_by_id(rdi=doc_ptr, rsi=id_ptr, rdx=id_len) -> rax = node_idx or -1
// ============================================================================
dom_get_by_id:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=vp, [rsp+8]=vl
    mov x19, x0    // doc
    mov x21, x1    // id_ptr
    mov x22, x2    // id_len
    ldr w23, [x19, #32]    // mov r14d, [rbx + DOC_NODE_COUNT]
    mov w24, #0    // i = 0
dom_get_by_id.loop:
    cmp w24, w23
    b.hs dom_get_by_id.not_found
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    mov x3, x24
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne dom_get_by_id.next
    mov x0, x19
    mov w1, w24
    adrp x2, s_attr_id
    add x2, x2, :lo12:s_attr_id
    mov w3, #2
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, dom_get_by_id.next
    ldr x0, [x28]
    ldr x1, [x28, #8]
    mov x2, x21
    mov x3, x22
    call str_eq
    cbnz w8, dom_get_by_id.found
dom_get_by_id.next:
    add w24, w24, #1
    b dom_get_by_id.loop
dom_get_by_id.found:
    mov w8, w24
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
dom_get_by_id.not_found:
    mov x8, #-1
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: class_list_contains(rdi=cls_str, rsi=cls_len, rdx=want, rcx=want_len) -> eax=1/0
// ============================================================================
class_list_contains:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov x23, x2
    mov x24, x3
    mov w19, #0    // pos = 0
class_list_contains.loop:
    cmp x19, x22
    b.hs class_list_contains.no
// Skip spaces
    ldrb w14, [x21, x19]
    cmp w14, #32
    b.ls class_list_contains.inc_ws
    mov x4, x19    // tok_start
class_list_contains.tok:
    cmp x19, x22
    b.hs class_list_contains.tok_end
    ldrb w14, [x21, x19]
    cmp w14, #32
    b.ls class_list_contains.tok_end
    add x19, x19, #1
    b class_list_contains.tok
class_list_contains.tok_end:
    mov x1, x19
    sub x1, x1, x4
    add x0, x21, x4
    mov x2, x23
    mov x3, x24
    call str_eq
    cbnz w8, class_list_contains.yes
    b class_list_contains.loop
class_list_contains.inc_ws:
    add x19, x19, #1
    b class_list_contains.loop
class_list_contains.yes:
    mov w8, #1
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
class_list_contains.no:
    mov w8, #0
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: dom_node_matches_simple(rdi=doc, rsi=node_idx, rdx=sel_ptr, rcx=sel_len) -> eax=1/0
// Supports *, tag, #id, .class, [attr], [attr=val], [attr~=val] (with quotes &
// backslash escapes), :link, :first-child, :root, and arbitrary chaining (.a.b[c=d]).
// Strictly rejects invalid syntax (e.g. unquoted spaces in [attr=a b], leading \., ;).
// ============================================================================
dom_node_matches_simple:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #168    // [rsp]=vp, [rsp+8]=vl, [rsp+16]=node_idx, [rsp+24]=op(0/1/2),
// [rsp+32]=aname_ptr, [rsp+40]=aname_len, [rsp+48..167]=val_buf[120]
    mov x19, x0    // doc
    str x1, [x28, #16]    // node_idx
    mov x21, x2    // sel_ptr
    mov x22, x3    // sel_len

// Trim whitespace
dom_node_matches_simple.tl:
    cbz x22, dom_node_matches_simple.no
    ldrb w14, [x21]
    cmp w14, #32
    b.hi dom_node_matches_simple.tr
    add x21, x21, #1
    sub x22, x22, #1
    b dom_node_matches_simple.tl
dom_node_matches_simple.tr:
    cbz x22, dom_node_matches_simple.no
    add x16, x21, x22
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi dom_node_matches_simple.chk_elem
    sub x22, x22, #1
    b dom_node_matches_simple.tr

dom_node_matches_simple.chk_elem:
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    ldr x3, [x28, #16]
    lsl x3, x3, #7
    add x23, x8, x3    // node_ptr
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne dom_node_matches_simple.no

    mov w24, #0    // pos = 0
// Optional leading tag (if first char is not '.', '#', '[', ':')
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq dom_node_matches_simple.parts
    and w14, w8, #0xff
    cmp w14, #35
    b.eq dom_node_matches_simple.parts
    and w14, w8, #0xff
    cmp w14, #91
    b.eq dom_node_matches_simple.parts
    and w14, w8, #0xff
    cmp w14, #58
    b.eq dom_node_matches_simple.parts
    and w14, w8, #0xff
    cmp w14, #59
    b.eq dom_node_matches_simple.no
    and w14, w8, #0xff
    cmp w14, #92
    b.eq dom_node_matches_simple.no    // escaped leading char (e.g. \.parser) is not a valid HTML tag
// Scan tag name until '.', '#', '[', ':', or end
dom_node_matches_simple.tag_scan:
    cmp x24, x22
    b.hs dom_node_matches_simple.tag_check
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq dom_node_matches_simple.tag_check
    and w14, w8, #0xff
    cmp w14, #35
    b.eq dom_node_matches_simple.tag_check
    and w14, w8, #0xff
    cmp w14, #91
    b.eq dom_node_matches_simple.tag_check
    and w14, w8, #0xff
    cmp w14, #58
    b.eq dom_node_matches_simple.tag_check
    and w14, w8, #0xff
    cmp w14, #59
    b.eq dom_node_matches_simple.no
    and w14, w8, #0xff
    cmp w14, #92
    b.eq dom_node_matches_simple.no
    add x24, x24, #1
    b dom_node_matches_simple.tag_scan
dom_node_matches_simple.tag_check:
    cmp x24, #1
    b.ne dom_node_matches_simple.tag_cmp
    ldrb w14, [x21]
    cmp w14, #42
    b.eq dom_node_matches_simple.parts
dom_node_matches_simple.tag_cmp:
    mov x0, x21
    mov x1, x24
    call dom_tag_from_name
    ldr w15, [x23, #4]    // cmp eax, [r14 + NODE_TAG_ID]
    cmp w8, w15
    b.ne dom_node_matches_simple.no
    cmp w8, #56    // cmp eax, TAG_UNKNOWN
    b.ne dom_node_matches_simple.parts
    ldr x0, [x23, #24]    // mov rdi, [r14 + NODE_TEXT_PTR]
    ldr w1, [x23, #32]    // mov esi, [r14 + NODE_TEXT_LEN]
    mov x2, x21
    mov x3, x24
    call str_eq_ci
    cbz w8, dom_node_matches_simple.no

dom_node_matches_simple.parts:
    cmp x24, x22
    b.hs dom_node_matches_simple.yes
    ldrb w8, [x21, x24]
    add x24, x24, #1
    and w14, w8, #0xff
    cmp w14, #35
    b.eq dom_node_matches_simple.part_id_cls
    and w14, w8, #0xff
    cmp w14, #46
    b.eq dom_node_matches_simple.part_id_cls
    and w14, w8, #0xff
    cmp w14, #91
    b.eq dom_node_matches_simple.part_attr
    and w14, w8, #0xff
    cmp w14, #58
    b.eq dom_node_matches_simple.part_pseudo
    b dom_node_matches_simple.no

dom_node_matches_simple.part_id_cls:
    mov x4, x24    // part_start
dom_node_matches_simple.part_scan:
    cmp x24, x22
    b.hs dom_node_matches_simple.part_end
    ldrb w3, [x21, x24]
    and w14, w3, #0xff
    cmp w14, #46
    b.eq dom_node_matches_simple.part_end
    and w14, w3, #0xff
    cmp w14, #35
    b.eq dom_node_matches_simple.part_end
    and w14, w3, #0xff
    cmp w14, #91
    b.eq dom_node_matches_simple.part_end
    and w14, w3, #0xff
    cmp w14, #58
    b.eq dom_node_matches_simple.part_end
    and w14, w3, #0xff
    cmp w14, #59
    b.eq dom_node_matches_simple.no
    and w14, w3, #0xff
    cmp w14, #92
    b.eq dom_node_matches_simple.no
    add x24, x24, #1
    b dom_node_matches_simple.part_scan
dom_node_matches_simple.part_end:
    mov x5, x24
    sub x5, x5, x4    // part_len
    cbz x5, dom_node_matches_simple.no
    and w14, w8, #0xff
    cmp w14, #35
    b.eq dom_node_matches_simple.chk_id
    b dom_node_matches_simple.chk_cls

dom_node_matches_simple.chk_id:
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    ldr x1, [x28, #32]
    adrp x2, s_attr_id
    add x2, x2, :lo12:s_attr_id
    mov w3, #2
    add x4, x28, #16
    add x5, x28, #24
    call dom_get_attr
    ldp x5, x4, [x28], #16
    cbz w8, dom_node_matches_simple.no
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x21, x4
    mov x3, x5
    call str_eq
    cbz w8, dom_node_matches_simple.no
    b dom_node_matches_simple.parts

dom_node_matches_simple.chk_cls:
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    ldr x1, [x28, #32]
    adrp x2, s_attr_class
    add x2, x2, :lo12:s_attr_class
    mov w3, #5
    add x4, x28, #16
    add x5, x28, #24
    call dom_get_attr
    ldp x5, x4, [x28], #16
    cbz w8, dom_node_matches_simple.no
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x21, x4
    mov x3, x5
    call class_list_contains
    cbz w8, dom_node_matches_simple.no
    b dom_node_matches_simple.parts

// --- Attribute selector: [attr], [attr=val], [attr~=val] ---
dom_node_matches_simple.part_attr:
// Skip leading ws inside '['
dom_node_matches_simple.pa_ws1:
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w14, [x21, x24]
    cmp w14, #32
    b.hi dom_node_matches_simple.pa_name
    add x24, x24, #1
    b dom_node_matches_simple.pa_ws1
dom_node_matches_simple.pa_name:
    mov x4, x24    // aname_start
dom_node_matches_simple.pa_nscan:
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq dom_node_matches_simple.pa_ndone
    and w14, w8, #0xff
    cmp w14, #61
    b.eq dom_node_matches_simple.pa_ndone
    and w14, w8, #0xff
    cmp w14, #126
    b.eq dom_node_matches_simple.pa_ndone
    and w14, w8, #0xff
    cmp w14, #32
    b.ls dom_node_matches_simple.pa_ndone
    add x24, x24, #1
    b dom_node_matches_simple.pa_nscan
dom_node_matches_simple.pa_ndone:
    mov x5, x24
    sub x5, x5, x4
    cbz x5, dom_node_matches_simple.no
    add x8, x21, x4
    str x8, [x28, #32]    // aname_ptr
    str x5, [x28, #40]    // aname_len

// Skip ws after attr name
dom_node_matches_simple.pa_ws2:
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w14, [x21, x24]
    cmp w14, #32
    b.hi dom_node_matches_simple.pa_op
    add x24, x24, #1
    b dom_node_matches_simple.pa_ws2
dom_node_matches_simple.pa_op:
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq dom_node_matches_simple.pa_exists
    and w14, w8, #0xff
    cmp w14, #61
    b.eq dom_node_matches_simple.pa_eq
    and w14, w8, #0xff
    cmp w14, #126
    b.ne dom_node_matches_simple.no
    add x24, x24, #1
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w14, [x21, x24]
    cmp w14, #61
    b.ne dom_node_matches_simple.no
    mov x14, #2    // op = ~=
    str x14, [x28, #24]
    add x24, x24, #1
    b dom_node_matches_simple.pa_val_ws
dom_node_matches_simple.pa_eq:
    mov x14, #1    // op = =
    str x14, [x28, #24]
    add x24, x24, #1
    b dom_node_matches_simple.pa_val_ws
dom_node_matches_simple.pa_exists:
    add x24, x24, #1    // past ']'
    mov x0, x19
    ldr x1, [x28, #16]
    ldr x2, [x28, #32]
    ldr x3, [x28, #40]
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, dom_node_matches_simple.no
    b dom_node_matches_simple.parts

dom_node_matches_simple.pa_val_ws:
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w14, [x21, x24]
    cmp w14, #32
    b.hi dom_node_matches_simple.pa_val
    add x24, x24, #1
    b dom_node_matches_simple.pa_val_ws
dom_node_matches_simple.pa_val:
// Decode expected value into [rsp + 48 .. rsp + 167] (r9 = out_len)
    mov w5, #0
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq dom_node_matches_simple.pa_quoted
    and w14, w8, #0xff
    cmp w14, #39
    b.eq dom_node_matches_simple.pa_quoted

// Unquoted IDENT value (allows \x escape, rejects unescaped whitespace + extra token!)
dom_node_matches_simple.pa_unq:
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq dom_node_matches_simple.pa_val_end
    and w14, w8, #0xff
    cmp w14, #32
    b.ls dom_node_matches_simple.pa_unq_tail_ws
    and w14, w8, #0xff
    cmp w14, #34
    b.eq dom_node_matches_simple.no
    and w14, w8, #0xff
    cmp w14, #39
    b.eq dom_node_matches_simple.no
    and w14, w8, #0xff
    cmp w14, #92
    b.ne dom_node_matches_simple.pa_unq_emit
    add x24, x24, #1
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w8, [x21, x24]
dom_node_matches_simple.pa_unq_emit:
    cmp x5, #118
    b.hs dom_node_matches_simple.pa_unq_inc
    add x16, x28, x5
    strb w8, [x16, #48]
    add x5, x5, #1
dom_node_matches_simple.pa_unq_inc:
    add x24, x24, #1
    b dom_node_matches_simple.pa_unq

dom_node_matches_simple.pa_unq_tail_ws:
// After unquoted value, ONLY whitespace followed by ']' is valid!
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq dom_node_matches_simple.pa_val_end
    and w14, w8, #0xff
    cmp w14, #32
    b.hi dom_node_matches_simple.no    // e.g. [class=second two] -> INVALID!
    add x24, x24, #1
    b dom_node_matches_simple.pa_unq_tail_ws

dom_node_matches_simple.pa_quoted:
    bfi x2, x8, #0, #8    // quote char
    add x24, x24, #1
dom_node_matches_simple.pa_qloop:
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    and w15, w2, #0xff
    cmp w14, w15
    b.eq dom_node_matches_simple.pa_qclose
    and w14, w8, #0xff
    cmp w14, #92
    b.ne dom_node_matches_simple.pa_qemit
    add x24, x24, #1
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w8, [x21, x24]
dom_node_matches_simple.pa_qemit:
    cmp x5, #118
    b.hs dom_node_matches_simple.pa_qinc
    add x16, x28, x5
    strb w8, [x16, #48]
    add x5, x5, #1
dom_node_matches_simple.pa_qinc:
    add x24, x24, #1
    b dom_node_matches_simple.pa_qloop
dom_node_matches_simple.pa_qclose:
    add x24, x24, #1    // past closing quote
dom_node_matches_simple.pa_qtail:
    cmp x24, x22
    b.hs dom_node_matches_simple.no
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq dom_node_matches_simple.pa_val_end
    and w14, w8, #0xff
    cmp w14, #32
    b.hi dom_node_matches_simple.no    // e.g. [class="one" "two"] -> INVALID!
    add x24, x24, #1
    b dom_node_matches_simple.pa_qtail

dom_node_matches_simple.pa_val_end:
    add x24, x24, #1    // past ']'
    str x5, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #24]
    ldr x2, [x28, #40]
    ldr x3, [x28, #48]
    add x4, x28, #8
    add x5, x28, #16
    call dom_get_attr
    ldr x5, [x28], #8
    cbz w8, dom_node_matches_simple.no
    ldr x14, [x28, #24]
    cmp x14, #2
    b.eq dom_node_matches_simple.pa_cmp_tilde
// op == '=': exact match
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x28, #48
    mov x3, x5
    call str_eq
    cbz w8, dom_node_matches_simple.no
    b dom_node_matches_simple.parts
dom_node_matches_simple.pa_cmp_tilde:
// op == '~=': whitespace-separated word match (empty value never matches)
    cbz x5, dom_node_matches_simple.no
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x28, #48
    mov x3, x5
    call class_list_contains
    cbz w8, dom_node_matches_simple.no
    b dom_node_matches_simple.parts

// --- Pseudo-class selector (:link, :root, :first-child) ---
dom_node_matches_simple.part_pseudo:
    mov x4, x24
dom_node_matches_simple.pp_scan:
    cmp x24, x22
    b.hs dom_node_matches_simple.pp_end
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq dom_node_matches_simple.pp_end
    and w14, w8, #0xff
    cmp w14, #35
    b.eq dom_node_matches_simple.pp_end
    and w14, w8, #0xff
    cmp w14, #91
    b.eq dom_node_matches_simple.pp_end
    and w14, w8, #0xff
    cmp w14, #58
    b.eq dom_node_matches_simple.pp_end
    add x24, x24, #1
    b dom_node_matches_simple.pp_scan
dom_node_matches_simple.pp_end:
    mov x5, x24
    sub x5, x5, x4
// :link -> TAG_A with href
    add x0, x21, x4
    mov x1, x5
    adrp x2, s_pseudo_link
    add x2, x2, :lo12:s_pseudo_link
    mov w3, #4
    call str_eq_ci
    cbnz w8, dom_node_matches_simple.pp_link
// :root -> TAG_HTML
    add x0, x21, x4
    mov x1, x5
    adrp x2, s_pseudo_root
    add x2, x2, :lo12:s_pseudo_root
    mov w3, #4
    call str_eq_ci
    cbnz w8, dom_node_matches_simple.pp_root
// :first-child -> first NODE_ELEMENT child of parent
    add x0, x21, x4
    mov x1, x5
    adrp x2, s_pseudo_fchild
    add x2, x2, :lo12:s_pseudo_fchild
    mov w3, #11
    call str_eq_ci
    cbnz w8, dom_node_matches_simple.pp_fchild
    b dom_node_matches_simple.no    // :hover, :visited, :focus, etc. -> no match at rest

dom_node_matches_simple.pp_link:
    ldr w14, [x23, #4]    // cmp dword [r14 + NODE_TAG_ID], TAG_A
    cmp w14, #21
    b.ne dom_node_matches_simple.no
    mov x0, x19
    ldr x1, [x28, #16]
    adrp x2, s_attr_href
    add x2, x2, :lo12:s_attr_href
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, dom_node_matches_simple.no
    b dom_node_matches_simple.parts

dom_node_matches_simple.pp_root:
    ldr w14, [x23, #4]    // cmp dword [r14 + NODE_TAG_ID], TAG_HTML
    cmp w14, #1
    b.ne dom_node_matches_simple.no
    b dom_node_matches_simple.parts

dom_node_matches_simple.pp_fchild:
    ldr w8, [x23, #8]    // mov eax, [r14 + NODE_PARENT]
    cmp w8, #0
    b.mi dom_node_matches_simple.no
    ldr x4, [x19, #24]    // mov r8, [rbx + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x4, x8    // mov ecx, [r8 + rax + NODE_FIRST_CHILD]
    ldr w3, [x16, #12]
dom_node_matches_simple.fc_loop:
    cmp w3, #0
    b.mi dom_node_matches_simple.no
    sxtw x2, w3
    lsl x2, x2, #7
    ldr w14, [x4, x2]    // cmp dword [r8 + rdx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.eq dom_node_matches_simple.fc_chk
    add x16, x4, x2    // mov ecx, [r8 + rdx + NODE_NEXT_SIBLING]
    ldr w3, [x16, #20]
    b dom_node_matches_simple.fc_loop
dom_node_matches_simple.fc_chk:
    ldr w15, [x28, #16]
    cmp w3, w15
    b.ne dom_node_matches_simple.no
    b dom_node_matches_simple.parts

dom_node_matches_simple.yes:
    mov w8, #1
    add x28, x28, #168
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
dom_node_matches_simple.no:
    mov w8, #0
    add x28, x28, #168
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// dom_query_selector(rdi=doc, rsi=sel_ptr, rdx=sel_len) -> rax = node_idx or -1
// ============================================================================
dom_query_selector:
    sub x28, x28, #16
    mov x3, x28    // out_arr (1 dword)
    mov w4, #1    // max_count = 1
    call dom_query_selector_all
    cbz x8, dom_query_selector.none
    ldr w8, [x28]
    add x28, x28, #16
    return
dom_query_selector.none:
    mov x8, #-1
    add x28, x28, #16
    return

// ============================================================================
// dom_query_selector_all(rdi=doc, rsi=sel_ptr, rdx=sel_len, rcx=out_arr, r8=max_cnt) -> rax=cnt
// ============================================================================
dom_query_selector_all:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=out_arr, [rsp+8]=max_cnt, [rsp+16]=found_cnt
    mov x19, x0
    mov x21, x1
    mov x22, x2
    str x3, [x28]
    str x4, [x28, #8]
    str xzr, [x28, #16]

    cbz x4, dom_query_selector_all.done
    ldr w23, [x19, #32]    // mov r14d, [rbx + DOC_NODE_COUNT]
    mov w24, #0
dom_query_selector_all.loop:
    cmp w24, w23
    b.hs dom_query_selector_all.done
    mov x0, x19
    mov w1, w24
    mov x2, x21
    mov x3, x22
    call dom_node_matches_simple
    cbz w8, dom_query_selector_all.next
    ldr x8, [x28, #16]
    ldr x3, [x28]
    str w24, [x3, x8, lsl #2]
    add x8, x8, #1
    str x8, [x28, #16]
    ldr x15, [x28, #8]
    cmp x8, x15
    b.hs dom_query_selector_all.done
dom_query_selector_all.next:
    add w24, w24, #1
    b dom_query_selector_all.loop
dom_query_selector_all.done:
    ldr x8, [x28, #16]
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal recursive helper: text_walk(rdi=doc, rsi=node_idx, rdx=buf, rcx=cap, r8=pos_ptr)
// ============================================================================
text_walk:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // doc
    mov x21, x2    // buf
    mov x22, x3    // cap (usable, excl NUL)
    mov x23, x4    // pos_ptr

    cmp w1, #0
    b.mi text_walk.done
    ldr w15, [x19, #32]    // cmp esi, [rbx + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs text_walk.done

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x1, w1
    lsl x1, x1, #7
    add x24, x8, x1    // node_ptr

    ldr w14, [x24]    // cmp dword [r15 + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.ne text_walk.children
// Append text content
    ldr x8, [x23]    // cur_pos
    mov x3, x22
    subs x3, x3, x8    // rem
    b.ls text_walk.done
    ldr w2, [x24, #32]    // mov edx, [r15 + NODE_TEXT_LEN]
    cmp x2, x3
    csel x2, x3, x2, hi
    cbz x2, text_walk.done
    add x0, x21, x8
    ldr x1, [x24, #24]    // mov rsi, [r15 + NODE_TEXT_PTR]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    ldr x14, [x23]
    add x14, x14, x2
    str x14, [x23]
    b text_walk.done

text_walk.children:
    ldr w1, [x24, #12]    // mov esi, [r15 + NODE_FIRST_CHILD]
text_walk.cloop:
    cmp w1, #0
    b.mi text_walk.done
    str x1, [x28, #-8]!
    mov x0, x19
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call text_walk
    ldr x1, [x28], #8
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    lsl x1, x1, #7
    add x16, x8, x1    // mov esi, [rax + rsi + NODE_NEXT_SIBLING]
    ldr w1, [x16, #20]
    b text_walk.cloop
text_walk.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// dom_get_text_content(rdi=doc, rsi=node_idx, rdx=out_buf, rcx=out_cap) -> rax = len
// ============================================================================
dom_get_text_content:
    cbz x3, dom_get_text_content.zero
    str x2, [x28, #-8]!
    sub x28, x28, #16
    str xzr, [x28]
    sub x3, x3, #1    // reserve NUL
    mov x4, x28
    call text_walk
    ldr x8, [x28]
    add x28, x28, #16
    ldr x2, [x28], #8
    strb wzr, [x2, x8]
    return
dom_get_text_content.zero:
    mov w8, #0
    return

// ============================================================================
// dom_set_text_content(rdi=doc, rsi=node_idx, rdx=text_ptr, rcx=text_len) -> rax = 0/-1
// ============================================================================
dom_set_text_content:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov x23, x3

    cmp w21, #0
    b.mi dom_set_text_content.err
    ldr w15, [x19, #32]    // cmp r12d, [rbx + DOC_NODE_COUNT]
    cmp w21, w15
    b.hs dom_set_text_content.err

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    mov w14, #-1    // mov dword [rax + rcx + NODE_FIRST_CHILD], -1
    add x16, x8, x3
    str w14, [x16, #12]
    mov w14, #-1    // mov dword [rax + rcx + NODE_LAST_CHILD], -1
    add x16, x8, x3
    str w14, [x16, #16]

    cbz x23, dom_set_text_content.dirty

    mov x0, x19    // lea rdi, [rbx + DOC_ARENA]
    mov x1, x22
    mov x2, x23
    call arena_strdup
    cbz x8, dom_set_text_content.err
    mov x22, x8

    mov x0, x19
    mov w1, #2    // mov esi, NODE_TEXT
    mov w2, #0
    mov w3, w21
    call dom_alloc_node
    cmp x8, #0
    b.mi dom_set_text_content.err
    ldr x3, [x19, #24]    // mov rcx, [rbx + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x3, x8    // mov [rcx + rax + NODE_TEXT_PTR], r13
    str x22, [x16, #24]
    add x16, x3, x8    // mov [rcx + rax + NODE_TEXT_LEN], r14d
    str w23, [x16, #32]

dom_set_text_content.dirty:
    mov w14, #1    // mov dword [rbx + DOC_DIRTY], 1
    str w14, [x19, #132]
    mov w8, #0
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
dom_set_text_content.err:
    mov x8, #-1
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// dom_set_inner_html(rdi=doc, rsi=node_idx, rdx=html_ptr, rcx=html_len) -> rax = 0/-1
// ============================================================================
dom_set_inner_html:
    str x19, [x28, #-8]!
    mov x19, x0
    cmp w1, #0
    b.mi dom_set_inner_html.err
    ldr w15, [x19, #32]    // cmp esi, [rbx + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs dom_set_inner_html.err

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x4, w1
    lsl x4, x4, #7
    mov w14, #-1    // mov dword [rax + r8 + NODE_FIRST_CHILD], -1
    add x16, x8, x4
    str w14, [x16, #12]
    mov w14, #-1    // mov dword [rax + r8 + NODE_LAST_CHILD], -1
    add x16, x8, x4
    str w14, [x16, #16]

    call html_parse_fragment
    mov w14, #1    // mov dword [rbx + DOC_DIRTY], 1
    str w14, [x19, #132]
    ldr x19, [x28], #8
    return
dom_set_inner_html.err:
    mov x8, #-1
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: buf_append(rdi=buf, rsi=cap, rdx=pos_ptr, rcx=src, r8=src_len)
// ============================================================================
buf_append:
    ldr x8, [x2]
    mov x5, x1
    subs x5, x5, x8
    b.ls buf_append.done
    cmp x4, x5
    csel x4, x5, x4, hi
    cbz x4, buf_append.done
    stp x4, x2, [x28, #-16]!
    add x0, x0, x8
    mov x1, x3
    mov x2, x4
    call mem_copy
    ldp x4, x2, [x28], #16
    ldr x14, [x2]
    add x14, x14, x4
    str x14, [x2]
buf_append.done:
    return

buf_append_ch:
// rdi=buf, rsi=cap, rdx=pos_ptr, cl=ch
    ldr x8, [x2]
    cmp x8, x1
    b.hs buf_append_ch.done
    strb w3, [x0, x8]
    ldr x14, [x2]
    add x14, x14, #1
    str x14, [x2]
buf_append_ch.done:
    return

// ============================================================================
// Internal: outer_walk(rdi=doc, rsi=node_idx, rdx=buf, rcx=cap, r8=pos_ptr)
// ============================================================================
outer_walk:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=tname_ptr, [rsp+8]=tname_len
    mov x19, x0
    mov x21, x2
    mov x22, x3
    mov x23, x4

    cmp w1, #0
    b.mi outer_walk.done
    ldr w15, [x19, #32]    // cmp esi, [rbx + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs outer_walk.done

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x1, w1
    lsl x1, x1, #7
    add x24, x8, x1

    ldr w8, [x24]    // mov eax, [r15 + NODE_TYPE]
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.eq outer_walk.ser_text
    cmp w8, #3    // cmp eax, NODE_DOCUMENT
    b.eq outer_walk.ser_children_only

// Element: resolve tag name
    ldr w0, [x24, #4]    // mov edi, [r15 + NODE_TAG_ID]
    cmp w0, #56    // cmp edi, TAG_UNKNOWN
    b.ne outer_walk.known_tag
    ldr x8, [x24, #24]    // mov rax, [r15 + NODE_TEXT_PTR]
    ldr w3, [x24, #32]    // mov ecx, [r15 + NODE_TEXT_LEN]
    cbnz x8, outer_walk.got_tag
outer_walk.known_tag:
    call dom_tag_name
    str x8, [x28, #-8]!
    mov x0, x8
    call str_len
    mov x3, x8
    ldr x8, [x28], #8
outer_walk.got_tag:
    str x8, [x28]
    str x3, [x28, #8]

// Emit '<' + tag_name
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov w14, #60
    bfi x3, x14, #0, #8
    call buf_append_ch
    mov x0, x21
    mov x1, x22
    mov x2, x23
    ldr x3, [x28]
    ldr x4, [x28, #8]
    call buf_append

// Emit attributes
    ldr w8, [x24, #40]    // mov eax, [r15 + NODE_FIRST_ATTR]
outer_walk.aloop:
    cmp w8, #0
    b.mi outer_walk.ad_done
    ldr x3, [x19, #40]    // mov rcx, [rbx + DOC_ATTRS_PTR]
    sxtw x2, w8
    lsl x2, x2, #5
    add x3, x3, x2
    str x3, [x28, #-8]!
// ' ' + name + '="' + val + '"'
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov w14, #32
    bfi x3, x14, #0, #8
    call buf_append_ch
    ldr x5, [x28]
    mov x0, x21
    mov x1, x22
    mov x2, x23
    ldr x3, [x5]    // mov rcx, [r9 + ATTR_NAME_PTR]
    ldr w4, [x5, #8]    // mov r8d, [r9 + ATTR_NAME_LEN]
    call buf_append
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov w14, #61
    bfi x3, x14, #0, #8
    call buf_append_ch
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov w14, #34
    bfi x3, x14, #0, #8
    call buf_append_ch
    ldr x5, [x28]
    mov x0, x21
    mov x1, x22
    mov x2, x23
    ldr x3, [x5, #16]    // mov rcx, [r9 + ATTR_VAL_PTR]
    ldr w4, [x5, #24]    // mov r8d, [r9 + ATTR_VAL_LEN]
    call buf_append
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov w14, #34
    bfi x3, x14, #0, #8
    call buf_append_ch
    ldr x3, [x28], #8
    ldr w8, [x3, #12]    // mov eax, [rcx + ATTR_NEXT]
    b outer_walk.aloop

outer_walk.ad_done:
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov w14, #62
    bfi x3, x14, #0, #8
    call buf_append_ch

// Void tags have no children or closing tag
    ldr x0, [x28]
    ldr x1, [x28, #8]
    ldr w2, [x24, #4]    // mov edx, [r15 + NODE_TAG_ID]
    call is_void_tag
    cbnz w8, outer_walk.done

// Serialize children
    ldr w1, [x24, #12]    // mov esi, [r15 + NODE_FIRST_CHILD]
outer_walk.ecloop:
    cmp w1, #0
    b.mi outer_walk.close_tag
    str x1, [x28, #-8]!
    mov x0, x19
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call outer_walk
    ldr x1, [x28], #8
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    lsl x1, x1, #7
    add x16, x8, x1    // mov esi, [rax + rsi + NODE_NEXT_SIBLING]
    ldr w1, [x16, #20]
    b outer_walk.ecloop

outer_walk.close_tag:
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov w14, #60
    bfi x3, x14, #0, #8
    call buf_append_ch
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov w14, #47
    bfi x3, x14, #0, #8
    call buf_append_ch
    mov x0, x21
    mov x1, x22
    mov x2, x23
    ldr x3, [x28]
    ldr x4, [x28, #8]
    call buf_append
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov w14, #62
    bfi x3, x14, #0, #8
    call buf_append_ch
    b outer_walk.done

outer_walk.ser_text:
    mov x0, x21
    mov x1, x22
    mov x2, x23
    ldr x3, [x24, #24]    // mov rcx, [r15 + NODE_TEXT_PTR]
    ldr w4, [x24, #32]    // mov r8d, [r15 + NODE_TEXT_LEN]
    call buf_append
    b outer_walk.done

outer_walk.ser_children_only:
    ldr w1, [x24, #12]    // mov esi, [r15 + NODE_FIRST_CHILD]
outer_walk.dcloop:
    cmp w1, #0
    b.mi outer_walk.done
    str x1, [x28, #-8]!
    mov x0, x19
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call outer_walk
    ldr x1, [x28], #8
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    lsl x1, x1, #7
    add x16, x8, x1    // mov esi, [rax + rsi + NODE_NEXT_SIBLING]
    ldr w1, [x16, #20]
    b outer_walk.dcloop

outer_walk.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// dom_get_outer_html(rdi=doc, rsi=node_idx, rdx=out_buf, rcx=out_cap) -> rax = len
// ============================================================================
dom_get_outer_html:
    cbz x3, dom_get_outer_html.zero
    str x2, [x28, #-8]!
    sub x28, x28, #16
    str xzr, [x28]
    sub x3, x3, #1
    mov x4, x28
    call outer_walk
    ldr x8, [x28]
    add x28, x28, #16
    ldr x2, [x28], #8
    strb wzr, [x2, x8]
    return
dom_get_outer_html.zero:
    mov w8, #0
    return

// ============================================================================
// dom_create_node(rdi=doc, esi=type, edx=tag_id) -> rax = node_idx or -1
// Allocates a detached DOM node (parent = -1).
// ============================================================================
dom_create_node:
    mov w3, #-1
    b dom_alloc_node

// ============================================================================
// dom_create_element(rdi=doc, esi=tag_id) -> rax = node_idx or -1
// Allocates a detached NODE_ELEMENT with the given tag_id.
// ============================================================================
dom_create_element:
    mov w2, w1
    mov w1, #1    // mov esi, NODE_ELEMENT
    mov w3, #-1
    b dom_alloc_node

// ============================================================================
// dom_remove_child(rdi=doc, esi=parent_idx, edx=child_idx) -> rax = child_idx or -1
// Unlinks child_idx from parent_idx's child list and marks DOC_DIRTY = 1.
// ============================================================================
dom_remove_child:
    cmp w1, #0
    b.mi dom_remove_child.err
    cmp w2, #0
    b.mi dom_remove_child.err
    ldr w8, [x0, #32]    // mov eax, [rdi + DOC_NODE_COUNT]
    cmp w1, w8
    b.hs dom_remove_child.err
    cmp w2, w8
    b.hs dom_remove_child.err

    ldr x4, [x0, #24]    // mov r8, [rdi + DOC_NODES_PTR]
    sxtw x5, w1
    lsl x5, x5, #7
    add x5, x4, x5    // parent DomNode*

    mov w9, #-1    // prev = -1
    ldr w3, [x5, #12]    // mov ecx, [r9 + NODE_FIRST_CHILD]
dom_remove_child.walk:
    cmp w3, #0
    b.mi dom_remove_child.err
    cmp w3, w2
    b.eq dom_remove_child.found
    mov w9, w3
    sxtw x8, w3
    lsl x8, x8, #7
    add x16, x4, x8    // mov ecx, [r8 + rax + NODE_NEXT_SIBLING]
    ldr w3, [x16, #20]
    b dom_remove_child.walk

dom_remove_child.found:
    sxtw x10, w2
    lsl x10, x10, #7
    add x10, x4, x10    // child DomNode*
    ldr w8, [x10, #20]    // mov eax, [r11 + NODE_NEXT_SIBLING]

    cmp w9, #0
    b.mi dom_remove_child.was_first
    sxtw x3, w9
    lsl x3, x3, #7
    add x16, x4, x3    // mov [r8 + rcx + NODE_NEXT_SIBLING], eax
    str w8, [x16, #20]
    b dom_remove_child.chk_last
dom_remove_child.was_first:
    str w8, [x5, #12]    // mov [r9 + NODE_FIRST_CHILD], eax
dom_remove_child.chk_last:
    ldr w14, [x5, #16]    // cmp [r9 + NODE_LAST_CHILD], edx
    cmp w14, w2
    b.ne dom_remove_child.detach
    str w9, [x5, #16]    // mov [r9 + NODE_LAST_CHILD], r10d
dom_remove_child.detach:
    mov w14, #-1    // mov dword [r11 + NODE_PARENT], -1
    str w14, [x10, #8]
    mov w14, #-1    // mov dword [r11 + NODE_NEXT_SIBLING], -1
    str w14, [x10, #20]
    mov w14, #1    // mov dword [rdi + DOC_DIRTY], 1
    str w14, [x0, #132]
    mov w8, w2
    return
dom_remove_child.err:
    mov x8, #-1
    return

// ============================================================================
// dom_append_child(rdi=doc, esi=parent_idx, edx=child_idx) -> rax = child_idx or -1
// Appends child_idx to parent_idx (detaching from any previous parent first).
// Marks DOC_DIRTY = 1.
// ============================================================================
dom_append_child:
    cmp w1, #0
    b.mi dom_append_child.err
    cmp w2, #0
    b.mi dom_append_child.err
    cmp w1, w2
    b.eq dom_append_child.err
    ldr w8, [x0, #32]    // mov eax, [rdi + DOC_NODE_COUNT]
    cmp w1, w8
    b.hs dom_append_child.err
    cmp w2, w8
    b.hs dom_append_child.err

    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // doc
    mov w21, w1    // parent_idx
    mov w22, w2    // child_idx

// If child already has a parent, detach from old parent first
    ldr x4, [x19, #24]    // mov r8, [rbx + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    add x16, x4, x3    // mov esi, [r8 + rcx + NODE_PARENT]
    ldr w1, [x16, #8]
    cmp w1, #0
    b.mi dom_append_child.link
    mov x0, x19
    mov w2, w22
    call dom_remove_child

dom_append_child.link:
    ldr x4, [x19, #24]    // mov r8, [rbx + DOC_NODES_PTR]
    sxtw x5, w21
    lsl x5, x5, #7
    add x5, x4, x5    // parent DomNode*
    sxtw x9, w22
    lsl x9, x9, #7
    add x9, x4, x9    // child DomNode*

    str w21, [x9, #8]    // mov [r10 + NODE_PARENT], r12d
    mov w14, #-1    // mov dword [r10 + NODE_NEXT_SIBLING], -1
    str w14, [x9, #20]

    ldr w8, [x5, #16]    // mov eax, [r9 + NODE_LAST_CHILD]
    cmp w8, #0
    b.mi dom_append_child.first
    sxtw x3, w8
    lsl x3, x3, #7
    add x16, x4, x3    // mov [r8 + rcx + NODE_NEXT_SIBLING], r13d
    str w22, [x16, #20]
    str w22, [x5, #16]    // mov [r9 + NODE_LAST_CHILD], r13d
    b dom_append_child.done
dom_append_child.first:
    str w22, [x5, #12]    // mov [r9 + NODE_FIRST_CHILD], r13d
    str w22, [x5, #16]    // mov [r9 + NODE_LAST_CHILD], r13d
dom_append_child.done:
    mov w14, #1    // mov dword [rbx + DOC_DIRTY], 1
    str w14, [x19, #132]
    mov w8, w22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
dom_append_child.err:
    mov x8, #-1
    return

// ============================================================================
// Internal: _b64_val(al=ch) -> eax = 0..63, -2 for '=', -1 for skip/invalid
// ============================================================================
_b64_val:
    and w14, w8, #0xff
    cmp w14, #65
    b.lo _b64_val.chk_dig
    and w14, w8, #0xff
    cmp w14, #90
    b.ls _b64_val.upper
    and w14, w8, #0xff
    cmp w14, #97
    b.lo _b64_val.chk_us
    and w14, w8, #0xff
    cmp w14, #122
    b.ls _b64_val.lower
    mov w8, #-1
    return
_b64_val.upper:
    and w8, w8, #0xff
    sub w8, w8, #65
    return
_b64_val.lower:
    and w8, w8, #0xff
    sub w8, w8, #71
    return
_b64_val.chk_us:
    and w14, w8, #0xff
    cmp w14, #95
    b.ne _b64_val.inv
    mov w8, #63
    return
_b64_val.chk_dig:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo _b64_val.chk_sym
    and w14, w8, #0xff
    cmp w14, #57
    b.ls _b64_val.dig
    and w14, w8, #0xff
    cmp w14, #61
    b.eq _b64_val.pad
    mov w8, #-1
    return
_b64_val.dig:
    and w8, w8, #0xff
    add w8, w8, #4
    return
_b64_val.chk_sym:
    and w14, w8, #0xff
    cmp w14, #43
    b.eq _b64_val.v62
    and w14, w8, #0xff
    cmp w14, #45
    b.eq _b64_val.v62
    and w14, w8, #0xff
    cmp w14, #47
    b.eq _b64_val.v63
_b64_val.inv:
    mov w8, #-1
    return
_b64_val.v62:
    mov w8, #62
    return
_b64_val.v63:
    mov w8, #63
    return
_b64_val.pad:
    mov w8, #-2
    return

// ============================================================================
// base64_decode(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax = decoded_len
// Supports standard and URL-safe Base64, skips whitespace, safe for in-place (src==dst).
// ============================================================================
base64_decode:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x4, x0    // src
    mov x5, x1    // src_len
    mov x9, x2    // dst
    mov x10, x3    // dst_cap
    mov w21, #0    // in_pos
    mov w22, #0    // out_pos
    mov w19, #0    // bit_buf
    mov w3, #0    // bit_cnt

base64_decode.loop:
    cmp x21, x5
    b.hs base64_decode.done
    ldrb w14, [x4, x21]
    bfi x8, x14, #0, #8
    add x21, x21, #1
    call _b64_val
    cmn w8, #2
    b.eq base64_decode.done    // '=' padding terminates stream
    cmp w8, #0
    b.mi base64_decode.loop    // skip whitespace/unknown
    lsl w19, w19, #6
    orr w19, w19, w8
    add w3, w3, #6
    cmp w3, #8
    b.lo base64_decode.loop
    sub w3, w3, #8
    mov w8, w19
    lsr w8, w8, w3
    cmp x22, x10
    b.hs base64_decode.loop
    strb w8, [x9, x22]
    add x22, x22, #1
    b base64_decode.loop

base64_decode.done:
    mov x8, x22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: _hex_nib(al=ch) -> eax = 0..15 or -1
// ============================================================================
_hex_nib:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo _hex_nib.bad
    and w14, w8, #0xff
    cmp w14, #57
    b.ls _hex_nib.d
    and w14, w8, #0xff
    cmp w14, #97
    b.lo _hex_nib.u
    and w14, w8, #0xff
    cmp w14, #102
    b.hi _hex_nib.bad
    and w8, w8, #0xff
    sub w8, w8, #87
    return
_hex_nib.u:
    and w14, w8, #0xff
    cmp w14, #65
    b.lo _hex_nib.bad
    and w14, w8, #0xff
    cmp w14, #70
    b.hi _hex_nib.bad
    and w8, w8, #0xff
    sub w8, w8, #55
    return
_hex_nib.d:
    and w8, w8, #0xff
    sub w8, w8, #48
    return
_hex_nib.bad:
    mov w8, #-1
    return

// ============================================================================
// data_uri_decode(rdi=uri_ptr, rsi=uri_len, rdx=dst, rcx=dst_cap) -> rax = decoded_len (-1 err)
// Decodes RFC 2397 data:[<mediatype>][;base64],<data> (including %XX URL-encoded
// base64 or text payloads, such as W3C Acid2's data:image/png;base64,...%2F...
// and data:text/css,.picture%20%7B...%7D!).
// ============================================================================
data_uri_decode:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0    // uri_ptr
    mov x22, x1    // uri_len
    mov x23, x2    // dst
    mov x24, x3    // dst_cap

    cmp x22, #6
    b.lo data_uri_decode.err
    mov x0, x21
    adrp x1, s_data_pfx
    add x1, x1, :lo12:s_data_pfx
    mov w2, #5
    call str_casecmp
    cbnz x8, data_uri_decode.err

// Scan header [5..comma) to locate ','
    mov w19, #5
data_uri_decode.find_comma:
    cmp x19, x22
    b.hs data_uri_decode.err
    ldrb w14, [x21, x19]
    cmp w14, #44
    b.eq data_uri_decode.got_comma
    add x19, x19, #1
    b data_uri_decode.find_comma

data_uri_decode.got_comma:
// Check if header [5..rbx) ends with ";base64" (CI)
    mov w4, #0    // is_b64 = 0
    mov x8, x19
    sub x8, x8, #5
    cmp x8, #7
    b.lo data_uri_decode.pct_decode
    str x4, [x28, #-8]!
    add x0, x21, x19
    sub x0, x0, #7
    adrp x1, s_b64_marker
    add x1, x1, :lo12:s_b64_marker
    mov w2, #7
    call str_casecmp
    ldr x4, [x28], #8
    cbnz x8, data_uri_decode.pct_decode
    mov w4, #1    // is_b64 = 1

data_uri_decode.pct_decode:
// Percent-decode payload [rbx+1 .. r13) into dst (r14, cap r15)
    add x19, x19, #1
    mov w5, #0    // out_len = 0
data_uri_decode.ploop:
    cmp x19, x22
    b.hs data_uri_decode.pct_done
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #37
    b.ne data_uri_decode.pemit
    add x2, x19, #2
    cmp x2, x22
    b.hs data_uri_decode.pemit
    add x16, x21, x19
    ldrb w14, [x16, #1]
    bfi x8, x14, #0, #8
    call _hex_nib
    cmp w8, #0
    b.mi data_uri_decode.p_lit_pct
    mov w3, w8
    lsl w3, w3, #4
    add x16, x21, x19
    ldrb w14, [x16, #2]
    bfi x8, x14, #0, #8
    call _hex_nib
    cmp w8, #0
    b.mi data_uri_decode.p_lit_pct
    orr w8, w8, w3
    add x19, x19, #3
    b data_uri_decode.pstore
data_uri_decode.p_lit_pct:
    mov w8, #37
data_uri_decode.pemit:
    add x19, x19, #1
data_uri_decode.pstore:
    cmp x5, x24
    b.hs data_uri_decode.ploop
    strb w8, [x23, x5]
    add x5, x5, #1
    b data_uri_decode.ploop

data_uri_decode.pct_done:
    cbz w4, data_uri_decode.ret_pct
// Base64-decode in-place (dst -> dst, guaranteed decoded_len <= r9)
    mov x0, x23
    mov x1, x5
    mov x2, x23
    mov x3, x24
    call base64_decode
    b data_uri_decode.ret_ok

data_uri_decode.ret_pct:
    mov x8, x5
data_uri_decode.ret_ok:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
data_uri_decode.err:
    mov x8, #-1
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Shadow DOM v1 API (Lazy-allocated int32[DOM_MAX_NODES] maps: 0 KB if unused!)
// ============================================================================

// dom_attach_shadow(rdi=doc_ptr, esi=host_node_idx, edx=mode) -> eax=shadow_root_idx or -1
// mode: 0 = "open", 1 = "closed"
dom_attach_shadow:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov w22, w2

    cbz x19, dom_attach_shadow.fail
    cmp w21, #0
    b.mi dom_attach_shadow.fail
    ldr w15, [x19, #32]    // cmp r12d, [rbx + DOC_NODE_COUNT]
    cmp w21, w15
    b.hs dom_attach_shadow.fail

// Lazily allocate shadow maps on first attachShadow call
    // cmp qword [rbx + DOC_SHADOW_MAP_PTR], 0
    ldr x14, [x19, #136]
    cbnz x14, dom_attach_shadow.maps_ready
    mov w0, #0x80000    // mov rdi, DOM_MAX_NODES * 4
    call mem_alloc_pages
    cbz x8, dom_attach_shadow.fail
    str x8, [x19, #136]    // mov [rbx + DOC_SHADOW_MAP_PTR], rax
    mov x0, x8
    mov w8, #-1
    mov w3, #0x20000    // mov ecx, DOM_MAX_NODES
    bl __rep_stosd

    mov w0, #0x80000    // mov rdi, DOM_MAX_NODES * 4
    call mem_alloc_pages
    cbz x8, dom_attach_shadow.fail
    str x8, [x19, #144]    // mov [rbx + DOC_SHADOW_HOST_PTR], rax
    mov x0, x8
    mov w8, #-1
    mov w3, #0x20000    // mov ecx, DOM_MAX_NODES
    bl __rep_stosd

dom_attach_shadow.maps_ready:
    ldr x4, [x19, #136]    // mov r8, [rbx + DOC_SHADOW_MAP_PTR]
    sxtw x3, w21
    ldr w14, [x4, x3, lsl #2]
    cmn w14, #1
    b.ne dom_attach_shadow.fail    // shadow root already attached to this host

// Allocate detached NODE_DOCUMENT container node for the shadow root
    mov x0, x19
    mov w1, #3    // mov esi, NODE_DOCUMENT
    mov w2, #0
    mov w3, #-1
    call dom_alloc_node
    cmp w8, #0
    b.mi dom_attach_shadow.fail

// Record host <-> shadow_root mapping
    ldr x4, [x19, #136]    // mov r8, [rbx + DOC_SHADOW_MAP_PTR]
    ldr x5, [x19, #144]    // mov r9, [rbx + DOC_SHADOW_HOST_PTR]
    sxtw x3, w21
    str w8, [x4, x3, lsl #2]
    sxtw x2, w8
    str w21, [x5, x2, lsl #2]

// Store mode bit (0x100 = closed) on shadow root node & NFLAG_HAS_SHADOW on host
    ldr x4, [x19, #24]    // mov r8, [rbx + DOC_NODES_PTR]
    lsl x2, x2, #7
    cbz w22, dom_attach_shadow.sr_open
    add x16, x4, x2    // or dword [r8 + rdx + NODE_FLAGS], 0x100
    ldr w14, [x16, #36]
    orr w14, w14, #0x100
    str w14, [x16, #36]
dom_attach_shadow.sr_open:
    lsl x3, x3, #7
    add x16, x4, x3    // or dword [r8 + rcx + NODE_FLAGS], NFLAG_HAS_SHADOW
    ldr w14, [x16, #36]
    orr w14, w14, #0x80
    str w14, [x16, #36]
    mov w14, #1    // mov dword [rbx + DOC_DIRTY], 1
    str w14, [x19, #132]
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
dom_attach_shadow.fail:
    mov w8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// dom_get_shadow_root(rdi=doc_ptr, esi=host_node_idx) -> eax=shadow_root_idx or -1
dom_get_shadow_root:
    cbz x0, dom_get_shadow_root.none
    cmp w1, #0
    b.mi dom_get_shadow_root.none
    ldr w15, [x0, #32]    // cmp esi, [rdi + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs dom_get_shadow_root.none
    ldr x4, [x0, #136]    // mov r8, [rdi + DOC_SHADOW_MAP_PTR]
    cbz x4, dom_get_shadow_root.none
    sxtw x8, w1
    ldr w8, [x4, x8, lsl #2]
    return
dom_get_shadow_root.none:
    mov w8, #-1
    return

// dom_get_shadow_host(rdi=doc_ptr, esi=shadow_root_idx) -> eax=host_node_idx or -1
dom_get_shadow_host:
    cbz x0, dom_get_shadow_host.none
    cmp w1, #0
    b.mi dom_get_shadow_host.none
    ldr w15, [x0, #32]    // cmp esi, [rdi + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs dom_get_shadow_host.none
    ldr x4, [x0, #144]    // mov r8, [rdi + DOC_SHADOW_HOST_PTR]
    cbz x4, dom_get_shadow_host.none
    sxtw x8, w1
    ldr w8, [x4, x8, lsl #2]
    return
dom_get_shadow_host.none:
    mov w8, #-1
    return

