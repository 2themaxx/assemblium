// Translated from src/render/a11y.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/a11y.asm - Compact Accessibility Ref Tree & Set-of-Mark Visual Grounding
// Assemblium v0.10.1 - 100% Pure x86-64 NASM Assembly (Zero C, Zero libc)

// A11yRef entry (32 bytes exact, shift by 5)

.section .rodata, "a", %progbits
.balign 4

// Fixed 12-byte-stride role names (zero relocations across ELF64/Win64/Mach-O64)
a11y_role_names:
    .ascii "link"
    .byte 0, 0, 0, 0, 0, 0, 0, 0    // 0: AROLE_LINK
    .ascii "button"
    .byte 0, 0, 0, 0, 0, 0    // 1: AROLE_BUTTON
    .ascii "textbox"
    .byte 0, 0, 0, 0, 0    // 2: AROLE_TEXTBOX
    .ascii "checkbox"
    .byte 0, 0, 0, 0    // 3: AROLE_CHECKBOX
    .ascii "radio"
    .byte 0, 0, 0, 0, 0, 0, 0    // 4: AROLE_RADIO
    .ascii "combobox"
    .byte 0, 0, 0, 0    // 5: AROLE_COMBOBOX
    .ascii "tab"
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0    // 6: AROLE_TAB
    .ascii "menuitem"
    .byte 0, 0, 0, 0    // 7: AROLE_MENUITEM

a11y_hex_lc:
    .ascii "0123456789abcdef"

// Attribute names
k_href:
    .ascii "href"
k_type:
    .ascii "type"
k_role:
    .ascii "role"
k_tabindex:
    .ascii "tabindex"
k_checked:
    .ascii "checked"
k_disabled:
    .ascii "disabled"
// Packed length-prefixed accessible-name attribute priority table
a11y_name_attrs:
    .byte 10
    .ascii "aria-label"
    .byte 11
    .ascii "placeholder"
    .byte 5
    .ascii "title"
    .byte 3
    .ascii "alt"
    .byte 0
k_value:
    .ascii "value"

// Packed length-prefixed ARIA role table: (len, role_id, bytes...) terminated by 0
a11y_aria_tbl:
    .byte 6, 1
    .ascii "button"
    .byte 4, 0
    .ascii "link"
    .byte 7, 2
    .ascii "textbox"
    .byte 9, 2
    .ascii "searchbox"
    .byte 8, 3
    .ascii "checkbox"
    .byte 5, 4
    .ascii "radio"
    .byte 8, 5
    .ascii "combobox"
    .byte 3, 6
    .ascii "tab"
    .byte 8, 7
    .ascii "menuitem"
    .byte 0

// Packed length-prefixed <input type=...> table: (len, role_id_or_FF_skip, bytes...)
a11y_itype_tbl:
    .byte 6, 255
    .ascii "hidden"
    .byte 8, 3
    .ascii "checkbox"
    .byte 5, 4
    .ascii "radio"
    .byte 6, 1
    .ascii "submit"
    .byte 6, 1
    .ascii "button"
    .byte 5, 1
    .ascii "reset"
    .byte 0
v_neg1:
    .ascii "-1"

// Text format fragments
t_val_pre:
    .ascii " value=\042"
t_checked:
    .ascii " checked"
t_disabled:
    .ascii " disabled"

// CDP JSON fragments
j_ax_open:
    .ascii "{\042nodes\042:["
    .byte 0
j_ax_n1:
    .ascii "{\042nodeId\042:\042"
    .byte 0
j_ax_n2:
    .ascii "\042,\042backendDOMNodeId\042:"
    .byte 0
j_ax_n3:
    .ascii ",\042role\042:{\042type\042:\042role\042,\042value\042:\042"
    .byte 0
j_ax_n4:
    .ascii "\042},\042name\042:{\042type\042:\042computedString\042,\042value\042:\042"
    .byte 0
j_ax_n5:
    .ascii "\042}}"
    .byte 0
j_ax_close:
    .ascii "]}"
    .byte 0

.section .bss, "aw", %nobits
.balign 16
.balign 8
g_a11y_doc:
    .skip 8
g_a11y_count:
    .skip 4
g_som_placed_cnt:
    .skip 4
.balign 16
g_a11y_refs:
    .skip 16384
g_som_placed:
    .skip 8192    // placed pill rects (x,y,w,h) for collision avoidance

.section .text, "ax", %progbits
.balign 16

.global a11y_build
.global a11y_format_text
.global a11y_format_cdp_json
.global a11y_lookup_ref
.global a11y_paint_som

// ============================================================================
// Internal Buffer Append Helpers
// ============================================================================

// a11y_put_bytes(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax=new_pos
a11y_put_bytes:
    cmp x1, x2
    b.hs a11y_put_bytes.done
    mov x8, x2
    sub x8, x8, x1
    cmp x4, x8
    b.ls a11y_put_bytes.cp
    mov x4, x8
a11y_put_bytes.cp:
    add x9, x0, x1
    mov w5, #0
a11y_put_bytes.lp:
    cmp x5, x4
    b.hs a11y_put_bytes.fin
    ldrb w14, [x3, x5]
    bfi x8, x14, #0, #8
    strb w8, [x9, x5]
    add x5, x5, #1
    b a11y_put_bytes.lp
a11y_put_bytes.fin:
    add x8, x1, x4
    return
a11y_put_bytes.done:
    mov x8, x1
    return

// a11y_put_cstr(rdi=dst, rsi=pos, rdx=cap, rcx=cstr) -> rax=new_pos
a11y_put_cstr:
    stp x1, x0, [x28, #-16]!
    stp x3, x2, [x28, #-16]!
    sub x28, x28, #8
    mov x0, x3
    call str_len
    mov x4, x8
    add x28, x28, #8
    ldp x3, x2, [x28], #16
    ldp x1, x0, [x28], #16
    b a11y_put_bytes

// a11y_put_ch(rdi=dst, rsi=pos, rdx=cap, cl=ch) -> rax=new_pos
a11y_put_ch:
    cmp x1, x2
    b.hs a11y_put_ch.full
    strb w3, [x0, x1]
    add x8, x1, #1
    return
a11y_put_ch.full:
    mov x8, x1
    return

// a11y_put_i64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax=new_pos
a11y_put_i64:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x0, x3
    mov x1, x28
    call i64_to_dec
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x28
    mov x4, x8
    call a11y_put_bytes
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// a11y_put_json_esc(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax=new_pos
a11y_put_json_esc:
    cbz x3, a11y_put_json_esc.ret_pos
    cbz x4, a11y_put_json_esc.ret_pos
    str x19, [x28, #-8]!
    adrp x10, a11y_hex_lc
    add x10, x10, :lo12:a11y_hex_lc
    mov w5, #0
a11y_put_json_esc.lp:
    cmp x5, x4
    b.hs a11y_put_json_esc.done
    ldrb w8, [x3, x5]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq a11y_put_json_esc.esc2
    and w14, w8, #0xff
    cmp w14, #92
    b.eq a11y_put_json_esc.esc2
    and w14, w8, #0xff
    cmp w14, #10
    b.eq a11y_put_json_esc.en
    and w14, w8, #0xff
    cmp w14, #13
    b.eq a11y_put_json_esc.er
    and w14, w8, #0xff
    cmp w14, #9
    b.eq a11y_put_json_esc.et
    and w14, w8, #0xff
    cmp w14, #32
    b.lo a11y_put_json_esc.ectrl
    cmp x1, x2
    b.hs a11y_put_json_esc.done
    strb w8, [x0, x1]
    add x1, x1, #1
    b a11y_put_json_esc.nxt
a11y_put_json_esc.en:
    mov w14, #110
    bfi x8, x14, #0, #8
    b a11y_put_json_esc.esc2
a11y_put_json_esc.er:
    mov w14, #114
    bfi x8, x14, #0, #8
    b a11y_put_json_esc.esc2
a11y_put_json_esc.et:
    mov w14, #116
    bfi x8, x14, #0, #8
a11y_put_json_esc.esc2:
    add x9, x1, #2
    cmp x9, x2
    b.hi a11y_put_json_esc.done
    mov w14, #92
    strb w14, [x0, x1]
    add x16, x0, x1
    strb w8, [x16, #1]
    add x1, x1, #2
    b a11y_put_json_esc.nxt
a11y_put_json_esc.ectrl:
    add x9, x1, #6
    cmp x9, x2
    b.hi a11y_put_json_esc.done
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
a11y_put_json_esc.nxt:
    add x5, x5, #1
    b a11y_put_json_esc.lp
a11y_put_json_esc.done:
    ldr x19, [x28], #8
a11y_put_json_esc.ret_pos:
    mov x8, x1
    return

// ============================================================================
// Internal: a11y_find_rect(rdi=layout_ptr, esi=node_idx, rdx=out_rect4)
// Finds bounding box (x,y,w,h) from LAY_HITS_PTR first, falling back to
// union of matching items in LAY_ITEMS_PTR. Writes 4 dwords to [rdx].
// ============================================================================
a11y_find_rect:
    str wzr, [x2]
    str wzr, [x2, #4]
    str wzr, [x2, #8]
    str wzr, [x2, #12]
    cbz x0, a11y_find_rect.ret_early

// 1. Scan LAY_HITS_PTR for matching HIT_NODE_IDX with w>0 && h>0
    ldr x4, [x0, #16]    // mov r8, [rdi + LAY_HITS_PTR]
    ldr w5, [x0, #24]    // mov r9d, [rdi + LAY_HIT_COUNT]
    cbz x4, a11y_find_rect.scan_items
    mov w3, #0
a11y_find_rect.hit_lp:
    cmp w3, w5
    b.hs a11y_find_rect.scan_items
    mov x8, x3
    lsl x8, x8, #5    // * HIT_SIZE (32)
    add x16, x4, x8    // cmp [r8 + rax + HIT_NODE_IDX], esi
    ldr w14, [x16, #20]
    cmp w14, w1
    b.ne a11y_find_rect.hit_nxt
    add x16, x4, x8    // mov r10d, [r8 + rax + HIT_W]
    ldr w9, [x16, #12]
    cmp w9, #0
    b.le a11y_find_rect.hit_nxt
    add x16, x4, x8    // mov r11d, [r8 + rax + HIT_H]
    ldr w10, [x16, #16]
    cmp w10, #0
    b.le a11y_find_rect.hit_nxt
    add x16, x4, x8    // mov eax, [r8 + rax + HIT_X]
    ldr w8, [x16, #4]
    str w8, [x2]
    mov x8, x3
    lsl x8, x8, #5
    add x16, x4, x8    // mov eax, [r8 + rax + HIT_Y]
    ldr w8, [x16, #8]
    str w8, [x2, #4]
    str w9, [x2, #8]
    str w10, [x2, #12]
    return
a11y_find_rect.hit_nxt:
    add w3, w3, #1
    b a11y_find_rect.hit_lp

a11y_find_rect.scan_items:
// 2. Fallback: scan LAY_ITEMS_PTR for LITEM_NODE_IDX == node_idx (union rect)
    ldr x4, [x0]    // mov r8, [rdi + LAY_ITEMS_PTR]
    ldr w5, [x0, #8]    // mov r9d, [rdi + LAY_ITEM_COUNT]
    cbz x4, a11y_find_rect.ret_early
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov w19, #0    // found = 0
    mov w3, #0    // idx = 0
// r12d=min_x, r13d=min_y, r14d=max_x2, r15d=max_y2
a11y_find_rect.it_lp:
    cmp w3, w5
    b.hs a11y_find_rect.it_done
    mov x8, x3
    lsl x8, x8, #6    // * LITEM_SIZE (64)
    add x16, x4, x8    // cmp [r8 + rax + LITEM_NODE_IDX], esi
    ldr w14, [x16, #48]
    cmp w14, w1
    b.ne a11y_find_rect.it_nxt
    add x16, x4, x8    // mov r10d, [r8 + rax + LITEM_W]
    ldr w9, [x16, #12]
    cmp w9, #0
    b.le a11y_find_rect.it_nxt
    add x16, x4, x8    // mov r11d, [r8 + rax + LITEM_H]
    ldr w10, [x16, #16]
    cmp w10, #0
    b.le a11y_find_rect.it_nxt
    str x3, [x28, #-8]!
    add x16, x4, x8    // mov ecx, [r8 + rax + LITEM_X]
    ldr w3, [x16, #4]
    add x16, x4, x8    // mov eax, [r8 + rax + LITEM_Y]
    ldr w8, [x16, #8]
    add w9, w9, w3    // x2
    add w10, w10, w8    // y2
    cbnz w19, a11y_find_rect.it_merge
    mov w21, w3
    mov w22, w8
    mov w23, w9
    mov w24, w10
    mov w19, #1
    ldr x3, [x28], #8
    b a11y_find_rect.it_nxt
a11y_find_rect.it_merge:
    cmp w3, w21
    csel w21, w3, w21, lt
    cmp w8, w22
    csel w22, w8, w22, lt
    cmp w9, w23
    csel w23, w9, w23, gt
    cmp w10, w24
    csel w24, w10, w24, gt
    ldr x3, [x28], #8
a11y_find_rect.it_nxt:
    add w3, w3, #1
    b a11y_find_rect.it_lp

a11y_find_rect.it_done:
    cbz w19, a11y_find_rect.it_pop
    str w21, [x2]
    str w22, [x2, #4]
    sub w23, w23, w21
    sub w24, w24, w22
    str w23, [x2, #8]
    str w24, [x2, #12]
a11y_find_rect.it_pop:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
a11y_find_rect.ret_early:
    return

// ============================================================================
// Internal: a11y_classify_node(rdi=doc, esi=node_idx, rdx=out_flags_ptr) -> eax=role_id or -1
// ============================================================================
a11y_classify_node:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [0]=vp, [8]=vl, [16]=flags_ptr
    mov x19, x0    // doc
    mov w21, w1    // node_idx
    str x2, [x28, #16]    // out_flags_ptr
    str wzr, [x2]
    mov w24, #0    // flags = 0

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x22, x8, x3    // node_ptr

    ldr w14, [x22]    // cmp dword [r13 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne a11y_classify_node.not_interactive

    ldr w23, [x22, #4]    // mov r14d, [r13 + NODE_TAG_ID]

// Check explicit ARIA role attribute first (if matches known interactive role)
    mov x0, x19
    mov w1, w21
    adrp x2, k_role
    add x2, x2, :lo12:k_role
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, a11y_classify_node.chk_tag
    ldr x14, [x28, #8]
    cbz x14, a11y_classify_node.chk_tag

// Match ARIA role string via packed table
    adrp x0, a11y_aria_tbl
    add x0, x0, :lo12:a11y_aria_tbl
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call a11y_match_tbl
    cmn w8, #2
    b.eq a11y_classify_node.chk_tag
    b a11y_classify_node.got_role

a11y_classify_node.chk_tag:
    cmp w23, #21    // cmp r14d, TAG_A
    b.eq a11y_classify_node.tag_a
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.eq a11y_classify_node.role_button
    cmp w23, #49    // cmp r14d, TAG_SUMMARY
    b.eq a11y_classify_node.role_button
    cmp w23, #53    // cmp r14d, TAG_TEXTAREA
    b.eq a11y_classify_node.role_textbox
    cmp w23, #52    // cmp r14d, TAG_SELECT
    b.eq a11y_classify_node.role_combobox
    cmp w23, #39    // cmp r14d, TAG_INPUT
    b.eq a11y_classify_node.tag_input
    b a11y_classify_node.chk_misc

a11y_classify_node.tag_a:
    mov x0, x19
    mov w1, w21
    adrp x2, k_href
    add x2, x2, :lo12:k_href
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, a11y_classify_node.chk_misc
    ldr x14, [x28, #8]
    cbz x14, a11y_classify_node.chk_misc
    mov w8, #0    // mov eax, AROLE_LINK
    b a11y_classify_node.got_role

a11y_classify_node.tag_input:
    mov x0, x19
    mov w1, w21
    adrp x2, k_type
    add x2, x2, :lo12:k_type
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, a11y_classify_node.role_textbox
    ldr x14, [x28, #8]
    cbz x14, a11y_classify_node.role_textbox
    adrp x0, a11y_itype_tbl
    add x0, x0, :lo12:a11y_itype_tbl
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call a11y_match_tbl
    cmn w8, #1
    b.eq a11y_classify_node.not_interactive
    cmn w8, #2
    b.eq a11y_classify_node.role_textbox
    b a11y_classify_node.got_role

a11y_classify_node.chk_misc:
// onclick / JS click handler
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_HAS_CLICK
    tst w14, #0x4
    b.ne a11y_classify_node.role_button

// tabindex attribute (not "-1")
    mov x0, x19
    mov w1, w21
    adrp x2, k_tabindex
    add x2, x2, :lo12:k_tabindex
    mov w3, #8
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, a11y_classify_node.not_interactive
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, v_neg1
    add x2, x2, :lo12:v_neg1
    mov w3, #2
    call str_eq_ci
    cbnz w8, a11y_classify_node.not_interactive
    b a11y_classify_node.role_button

a11y_classify_node.role_button:
    mov w8, #1    // mov eax, AROLE_BUTTON
    b a11y_classify_node.got_role
a11y_classify_node.role_textbox:
    mov w8, #2    // mov eax, AROLE_TEXTBOX
    b a11y_classify_node.got_role
a11y_classify_node.role_combobox:
    mov w8, #5    // mov eax, AROLE_COMBOBOX

a11y_classify_node.got_role:
    cmp w8, #2    // cmp eax, AROLE_TEXTBOX
    b.ne a11y_classify_node.collect_flags
    orr w24, w24, #0x8    // or r15d, AFLAG_HAS_VAL

a11y_classify_node.collect_flags:
    str x8, [x28, #-8]!    // save role_id
    sub x28, x28, #8
// checked attr
    mov x0, x19
    mov w1, w21
    adrp x2, k_checked
    add x2, x2, :lo12:k_checked
    mov w3, #7
    add x4, x28, #16
    add x5, x28, #24
    call dom_get_attr
    cbz w8, a11y_classify_node.chk_dis
    orr w24, w24, #0x1    // or r15d, AFLAG_CHECKED
a11y_classify_node.chk_dis:
    mov x0, x19
    mov w1, w21
    adrp x2, k_disabled
    add x2, x2, :lo12:k_disabled
    mov w3, #8
    add x4, x28, #16
    add x5, x28, #24
    call dom_get_attr
    cbz w8, a11y_classify_node.flags_done
    orr w24, w24, #0x2    // or r15d, AFLAG_DISABLED
a11y_classify_node.flags_done:
    add x28, x28, #8
    ldr x8, [x28], #8
    ldr x2, [x28, #16]
    str w24, [x2]
    b a11y_classify_node.ret

a11y_classify_node.not_interactive:
    mov w8, #-1
a11y_classify_node.ret:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// a11y_match_tbl(rdi=tbl, rsi=str, rdx=len) -> eax = role_id, -1 if 0xFF, -2 if no match
a11y_match_tbl:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
a11y_match_tbl.lp:
    ldrb w3, [x19]
    cbz w3, a11y_match_tbl.none
    str x3, [x28, #-8]!
    mov x0, x21
    mov x1, x22
    add x2, x19, #2
    call str_eq_ci
    ldr x3, [x28], #8
    cbnz w8, a11y_match_tbl.hit
    add x19, x19, x3
    add x19, x19, #2
    b a11y_match_tbl.lp
a11y_match_tbl.hit:
    ldrsb w8, [x19, #1]
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
a11y_match_tbl.none:
    mov w8, #-2
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: a11y_walk(rdi=doc, rsi=layout, edx=node_idx, ecx=depth)
// Walks DOM in document order, populating g_a11y_refs[0..A11Y_MAX_REFS-1].
// ============================================================================
a11y_walk:
    cmp w3, #256
    b.hs a11y_walk.ret_fast
    adrp x16, g_a11y_count    // cmp dword [rel g_a11y_count], A11Y_MAX_REFS
    ldr w14, [x16, :lo12:g_a11y_count]
    cmp w14, #512
    b.hs a11y_walk.ret_fast
    cmp w2, #0
    b.mi a11y_walk.ret_fast
    ldr w15, [x0, #32]    // cmp edx, [rdi + DOC_NODE_COUNT]
    cmp w2, w15
    b.hs a11y_walk.ret_fast

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [0..15]=rect4, [16]=flags, [24]=depth
    mov x19, x0    // doc
    mov x21, x1    // layout
    mov w22, w2    // node_idx
    str x3, [x28, #24]    // depth

    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    add x23, x8, x3    // node_ptr

// Skip hidden / display:none / non-visual metadata subtrees
    ldr w14, [x23, #36]    // test dword [r14 + NODE_FLAGS], NFLAG_HIDDEN
    tst w14, #0x1
    b.ne a11y_walk.done
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne a11y_walk.chk_doc
    // cmp byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x23, #56]
    cbz w14, a11y_walk.done
    ldr w8, [x23, #4]    // mov eax, [r14 + NODE_TAG_ID]
    cmp w8, #2    // cmp eax, TAG_HEAD
    b.eq a11y_walk.done
    cmp w8, #4    // cmp eax, TAG_STYLE
    b.eq a11y_walk.done
    cmp w8, #5    // cmp eax, TAG_SCRIPT
    b.eq a11y_walk.done
    cmp w8, #3    // cmp eax, TAG_TITLE
    b.eq a11y_walk.done
    cmp w8, #60    // cmp eax, TAG_NOSCRIPT
    b.eq a11y_walk.done
    cmp w8, #51    // cmp eax, TAG_TEMPLATE
    b.eq a11y_walk.done

// Classify element
    mov x0, x19
    mov w1, w22
    add x2, x28, #16
    call a11y_classify_node
    cmp w8, #0
    b.mi a11y_walk.walk_kids
    mov w24, w8    // role_id

// Lookup bounding rect
    mov x0, x21
    mov w1, w22
    mov x2, x28    // rect4
    call a11y_find_rect

// When a rendered layout exists, filter hidden/zero-area/tiny/off-screen/duplicate boxes
// BEFORE assigning [eN] IDs so visible refs and Set-of-Mark labels are clean & sequential!
    cbz x21, a11y_walk.keep_ref
    ldr w14, [x21, #8]    // cmp dword [r12 + LAY_ITEM_COUNT], 0
    cmp w14, #0
    b.le a11y_walk.keep_ref
    ldr w8, [x28, #8]    // w
    cmp w8, #8
    b.lt a11y_walk.walk_kids
    ldr w3, [x28, #12]    // h
    cmp w3, #8
    b.lt a11y_walk.walk_kids
    ldr w2, [x28]    // x
    add w4, w2, w8    // x + w
    cmp w4, #0
    b.le a11y_walk.walk_kids
    ldr w5, [x21, #36]    // mov r9d, [r12 + LAY_VIEWPORT_W]
    cmp w5, #0
    b.le a11y_walk.chk_y_vis
    cmp w2, w5
    b.ge a11y_walk.walk_kids
a11y_walk.chk_y_vis:
    ldr w4, [x28, #4]    // y
    add w4, w4, w3    // y + h
    cmp w4, #0
    b.le a11y_walk.walk_kids
// Deduplicate overlapping boxes (same x,y,w,h within 4px)
    adrp x16, g_a11y_count
    ldr w5, [x16, :lo12:g_a11y_count]
    mov w9, #0
    adrp x10, g_a11y_refs
    add x10, x10, :lo12:g_a11y_refs
a11y_walk.dup_lp:
    cmp w9, w5
    b.hs a11y_walk.keep_ref
    mov x8, x9
    lsl x8, x8, #5
    ldr w2, [x28]
    add x16, x10, x8    // sub edx, [r11 + rax + AREF_X]
    ldr w15, [x16, #12]
    sub w2, w2, w15
    cmn w2, #4
    b.lt a11y_walk.dup_nxt
    cmp w2, #4
    b.gt a11y_walk.dup_nxt
    ldr w2, [x28, #4]
    add x16, x10, x8    // sub edx, [r11 + rax + AREF_Y]
    ldr w15, [x16, #16]
    sub w2, w2, w15
    cmn w2, #4
    b.lt a11y_walk.dup_nxt
    cmp w2, #4
    b.gt a11y_walk.dup_nxt
    ldr w2, [x28, #8]
    add x16, x10, x8    // sub edx, [r11 + rax + AREF_W]
    ldr w15, [x16, #20]
    sub w2, w2, w15
    cmn w2, #4
    b.lt a11y_walk.dup_nxt
    cmp w2, #4
    b.gt a11y_walk.dup_nxt
    ldr w2, [x28, #12]
    add x16, x10, x8    // sub edx, [r11 + rax + AREF_H]
    ldr w15, [x16, #24]
    sub w2, w2, w15
    cmn w2, #4
    b.lt a11y_walk.dup_nxt
    cmp w2, #4
    b.gt a11y_walk.dup_nxt
    b a11y_walk.walk_kids    // duplicate overlapping rect
a11y_walk.dup_nxt:
    add w9, w9, #1
    b a11y_walk.dup_lp

a11y_walk.keep_ref:
// Append to g_a11y_refs
    adrp x16, g_a11y_count
    ldr w3, [x16, :lo12:g_a11y_count]
    cmp w3, #512    // cmp ecx, A11Y_MAX_REFS
    b.hs a11y_walk.walk_kids
    adrp x2, g_a11y_refs
    add x2, x2, :lo12:g_a11y_refs
    mov x8, x3
    lsl x8, x8, #5    // * AREF_SIZE (32)
    add x2, x2, x8
    add w8, w3, #1
    str w8, [x2]    // mov [rdx + AREF_ID], eax
    str w22, [x2, #4]    // mov [rdx + AREF_NODE_IDX], r13d
    str w24, [x2, #8]    // mov [rdx + AREF_ROLE_ID], r15d
    ldr w8, [x28]
    str w8, [x2, #12]    // mov [rdx + AREF_X], eax
    ldr w8, [x28, #4]
    str w8, [x2, #16]    // mov [rdx + AREF_Y], eax
    ldr w8, [x28, #8]
    str w8, [x2, #20]    // mov [rdx + AREF_W], eax
    ldr w8, [x28, #12]
    str w8, [x2, #24]    // mov [rdx + AREF_H], eax
    ldr w8, [x28, #16]
    str w8, [x2, #28]    // mov [rdx + AREF_FLAGS], eax
    adrp x16, g_a11y_count
    ldr w14, [x16, :lo12:g_a11y_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_a11y_count]
    b a11y_walk.walk_kids

a11y_walk.chk_doc:
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_DOCUMENT
    cmp w14, #3
    b.ne a11y_walk.done

a11y_walk.walk_kids:
    ldr w24, [x23, #12]    // mov r15d, [r14 + NODE_FIRST_CHILD]
a11y_walk.kid_lp:
    cmp w24, #0
    b.mi a11y_walk.done
    adrp x16, g_a11y_count    // cmp dword [rel g_a11y_count], A11Y_MAX_REFS
    ldr w14, [x16, :lo12:g_a11y_count]
    cmp w14, #512
    b.hs a11y_walk.done
    mov x0, x19
    mov x1, x21
    mov w2, w24
    ldr x3, [x28, #24]
    add w3, w3, #1
    call a11y_walk
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w24, [x16, #20]
    b a11y_walk.kid_lp

a11y_walk.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
a11y_walk.ret_fast:
    return

// ============================================================================
// a11y_build(rdi=doc_ptr, rsi=layout_ptr) -> eax=ref_count
// ============================================================================
a11y_build:
    adrp x16, g_a11y_count
    str wzr, [x16, :lo12:g_a11y_count]
    adrp x16, g_a11y_doc
    str x0, [x16, :lo12:g_a11y_doc]
    cbz x0, a11y_build.zero
    // cmp qword [rdi + DOC_NODES_PTR], 0
    ldr x14, [x0, #24]
    cbz x14, a11y_build.zero
    // cmp dword [rdi + DOC_NODE_COUNT], 0
    ldr w14, [x0, #32]
    cbz w14, a11y_build.zero

    ldr w2, [x0, #68]    // mov edx, [rdi + DOC_BODY_NODE]
    cmp w2, #0
    b.pl a11y_build.have_root
    mov w2, #0
a11y_build.have_root:
    mov w3, #0
    call a11y_walk
    adrp x16, g_a11y_count
    ldr w8, [x16, :lo12:g_a11y_count]
    return
a11y_build.zero:
    mov w8, #0
    return

// ============================================================================
// Internal: a11y_collapse_str(rdi=src, rsi=src_len, rdx=dst, ecx=max_len) -> eax=out_len
// Collapses runs of ASCII whitespace into single spaces, trims ends, truncates cleanly.
// ============================================================================
a11y_collapse_str:
    mov w8, #0    // out_len = 0
    cbz x0, a11y_collapse_str.done
    cbz x1, a11y_collapse_str.done
    cmp w3, #0
    b.le a11y_collapse_str.done
    mov w4, #0    // i = 0
    mov w5, #0    // pending_space = 0
a11y_collapse_str.lp:
    cmp x4, x1
    b.hs a11y_collapse_str.done
    ldrb w9, [x0, x4]
    add x4, x4, #1
    and w14, w9, #0xff
    cmp w14, #32
    b.ls a11y_collapse_str.ws
    cbz w5, a11y_collapse_str.emit
    cmp w8, w3
    b.hs a11y_collapse_str.done
    mov w14, #32
    strb w14, [x2, x8]
    add w8, w8, #1
    mov w5, #0
a11y_collapse_str.emit:
    cmp w8, w3
    b.hs a11y_collapse_str.done
    strb w9, [x2, x8]
    add w8, w8, #1
    b a11y_collapse_str.lp
a11y_collapse_str.ws:
    cbz w8, a11y_collapse_str.lp
    mov w5, #1
    b a11y_collapse_str.lp
a11y_collapse_str.done:
    return

// ============================================================================
// Internal: a11y_get_name(rdi=doc, esi=node_idx, rdx=out_buf, ecx=cap) -> eax=len
// Priority: aria-label -> placeholder -> title -> alt -> inner text -> value (buttons)
// ============================================================================
a11y_get_name:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #288    // [0]=vp, [8]=vl, [16..271]=raw_text_buf(256)
    mov x19, x0    // doc
    mov w21, w1    // node_idx
    mov x22, x2    // out_buf
    mov w23, w3    // cap
    cmp w23, #80
    b.ls a11y_get_name.cap_ok
    mov w23, #80
a11y_get_name.cap_ok:
    cbz x19, a11y_get_name.empty

// 1..4. Check aria-label, placeholder, title, alt via packed table
    adrp x24, a11y_name_attrs
    add x24, x24, :lo12:a11y_name_attrs
a11y_get_name.attr_lp:
    ldrb w3, [x24]
    cbz w3, a11y_get_name.try_text
    str x3, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x19
    mov w1, w21
    add x2, x24, #1
    add x4, x28, #16
    add x5, x28, #24
    call dom_get_attr
    add x28, x28, #8
    ldr x3, [x28], #8
    cbz w8, a11y_get_name.attr_nxt
    ldr x14, [x28, #8]
    cbnz x14, a11y_get_name.from_attr
a11y_get_name.attr_nxt:
    add x24, x24, x3
    add x24, x24, #1
    b a11y_get_name.attr_lp

a11y_get_name.try_text:
    mov x0, x19
    mov w1, w21
    add x2, x28, #16
    mov w3, #255
    call dom_get_text_content
    cbz x8, a11y_get_name.try_val
    add x0, x28, #16
    mov x1, x8
    mov x2, x22
    mov w3, w23
    call a11y_collapse_str
    cbnz w8, a11y_get_name.ret

a11y_get_name.try_val:
// Fallback to value attr for <input type="submit" value="Go"> etc.
    mov x0, x19
    mov w1, w21
    adrp x2, k_value
    add x2, x2, :lo12:k_value
    mov w3, #5
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, a11y_get_name.empty
    ldr x14, [x28, #8]
    cbz x14, a11y_get_name.empty

a11y_get_name.from_attr:
    ldr x0, [x28]
    ldr x1, [x28, #8]
    mov x2, x22
    mov w3, w23
    call a11y_collapse_str
    b a11y_get_name.ret

a11y_get_name.empty:
    mov w8, #0
a11y_get_name.ret:
    add x28, x28, #288
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: a11y_get_value(rdi=doc, esi=node_idx, rdx=out_ptr_ptr, rcx=out_len_ptr) -> eax=1/0
// ============================================================================
a11y_get_value:
    stp x21, x19, [x28, #-16]!
    mov x19, x2
    mov x21, x3
    str xzr, [x19]
    str xzr, [x21]
    cbz x0, a11y_get_value.no
    ldr x8, [x0, #24]    // mov rax, [rdi + DOC_NODES_PTR]
    sxtw x4, w1
    lsl x4, x4, #7
    add x16, x8, x4    // mov r9, [rax + r8 + NODE_INPUT_BUF]
    ldr x5, [x16, #108]
    cbz x5, a11y_get_value.from_attr
    add x16, x8, x4    // mov r10d, [rax + r8 + NODE_INPUT_LEN]
    ldr w9, [x16, #116]
    cmp w9, #0
    b.le a11y_get_value.from_attr
    str x5, [x19]
    str x9, [x21]
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
a11y_get_value.from_attr:
    adrp x2, k_value
    add x2, x2, :lo12:k_value
    mov w3, #5
    mov x4, x19
    mov x5, x21
    call dom_get_attr
    cbz w8, a11y_get_value.no
    ldr x14, [x21]
    cbz x14, a11y_get_value.no
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
a11y_get_value.no:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// a11y_format_text(rdi=out_buf, esi=cap) -> eax=bytes_written
// Emits lines: [e1] link "Sign in" (1120,18,74,32)\n
// ============================================================================
a11y_format_text:
    cbz x0, a11y_format_text.zero
    cmp w1, #0
    b.le a11y_format_text.zero
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #128    // [0..95]=name_buf, [96]=val_ptr, [104]=val_len, [112]=ref_ptr
    mov x19, x0    // out_buf
    sxtw x21, w1    // cap
    sub x21, x21, #1    // reserve NUL byte
    mov w22, #0    // pos = 0
    mov w23, #0    // idx = 0
    adrp x16, g_a11y_count
    ldr w24, [x16, :lo12:g_a11y_count]

a11y_format_text.lp:
    cmp w23, w24
    b.hs a11y_format_text.done
    add x8, x22, #32
    cmp x8, x21
    b.hs a11y_format_text.done

    adrp x20, g_a11y_refs
    add x20, x20, :lo12:g_a11y_refs
    mov x8, x23
    lsl x8, x8, #5
    add x20, x20, x8    // ref_ptr
    str x20, [x28, #112]

// "[e" + ref_id + "] "
    mov x0, x19
    mov x1, x22
    mov x2, x21
    mov w14, #91
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov w14, #101
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x0, x19
    mov x1, x8
    mov x2, x21
    ldr w3, [x20]    // mov ecx, [rbp + AREF_ID]
    call a11y_put_i64
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov w14, #93
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov w14, #32
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x22, x8

// Role name
    ldr w8, [x20, #8]    // mov eax, [rbp + AREF_ROLE_ID]
    cmp w8, #8    // cmp eax, AROLE_COUNT
    b.lo a11y_format_text.role_ok
    mov w8, #1    // mov eax, AROLE_BUTTON
a11y_format_text.role_ok:
    mov w13, #12
    mul w8, w8, w13
    adrp x3, a11y_role_names
    add x3, x3, :lo12:a11y_role_names
    add x3, x3, x8
    mov x0, x19
    mov x1, x22
    mov x2, x21
    call a11y_put_cstr
    mov x22, x8

// Accessible name: ' "' + name + '"'
    adrp x16, g_a11y_doc
    ldr x0, [x16, :lo12:g_a11y_doc]
    ldr w1, [x20, #4]    // mov esi, [rbp + AREF_NODE_IDX]
    mov x2, x28    // name_buf
    mov w3, #80
    call a11y_get_name
    mov w4, w8    // name_len
// Replace embedded double quotes with single quotes for clean output
    mov w3, #0
a11y_format_text.san_lp:
    cmp w3, w4
    b.hs a11y_format_text.san_done
    ldrb w14, [x28, x3]
    cmp w14, #34
    b.ne a11y_format_text.san_nxt
    mov w14, #39
    strb w14, [x28, x3]
a11y_format_text.san_nxt:
    add w3, w3, #1
    b a11y_format_text.san_lp
a11y_format_text.san_done:
    str x4, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x19
    mov x1, x22
    mov x2, x21
    mov w14, #32
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov w14, #34
    bfi x3, x14, #0, #8
    call a11y_put_ch
    add x28, x28, #8
    ldr x4, [x28], #8
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov x3, x28
    call a11y_put_bytes
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov w14, #34
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x22, x8

// Optional value="..." for textboxes
    ldr w14, [x20, #28]    // test dword [rbp + AREF_FLAGS], AFLAG_HAS_VAL
    tst w14, #0x8
    b.eq a11y_format_text.chk_checked
    adrp x16, g_a11y_doc
    ldr x0, [x16, :lo12:g_a11y_doc]
    ldr w1, [x20, #4]    // mov esi, [rbp + AREF_NODE_IDX]
    add x2, x28, #96
    add x3, x28, #104
    call a11y_get_value
    cbz w8, a11y_format_text.chk_checked
    mov x0, x19
    mov x1, x22
    mov x2, x21
    adrp x3, t_val_pre
    add x3, x3, :lo12:t_val_pre
    mov w4, #8
    call a11y_put_bytes
    ldr x4, [x28, #104]
    cmp x4, #64
    b.ls a11y_format_text.vlen_ok
    mov w4, #64
a11y_format_text.vlen_ok:
    mov x0, x19
    mov x1, x8
    mov x2, x21
    ldr x3, [x28, #96]
    call a11y_put_bytes
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov w14, #34
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x22, x8

a11y_format_text.chk_checked:
    ldr w14, [x20, #28]    // test dword [rbp + AREF_FLAGS], AFLAG_CHECKED
    tst w14, #0x1
    b.eq a11y_format_text.chk_disabled
    mov x0, x19
    mov x1, x22
    mov x2, x21
    adrp x3, t_checked
    add x3, x3, :lo12:t_checked
    mov w4, #8
    call a11y_put_bytes
    mov x22, x8

a11y_format_text.chk_disabled:
    ldr w14, [x20, #28]    // test dword [rbp + AREF_FLAGS], AFLAG_DISABLED
    tst w14, #0x2
    b.eq a11y_format_text.emit_rect
    mov x0, x19
    mov x1, x22
    mov x2, x21
    adrp x3, t_disabled
    add x3, x3, :lo12:t_disabled
    mov w4, #9
    call a11y_put_bytes
    mov x22, x8

a11y_format_text.emit_rect:
// " (x,y,w,h)\n" via 4-iteration loop
    mov x0, x19
    mov x1, x22
    mov x2, x21
    mov w14, #32
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov w14, #40
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x22, x8
    mov w3, #0
a11y_format_text.rect_lp:
    str x3, [x28, #-8]!
    sub x28, x28, #8
    cbz w3, a11y_format_text.rect_num
    mov x0, x19
    mov x1, x22
    mov x2, x21
    mov w14, #44
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x22, x8
    ldr x3, [x28, #8]
a11y_format_text.rect_num:
    add x16, x20, x3, lsl #2    // movsxd rcx, dword [rbp + AREF_X + rcx*4]
    ldrsw x3, [x16, #12]
    mov x0, x19
    mov x1, x22
    mov x2, x21
    call a11y_put_i64
    mov x22, x8
    add x28, x28, #8
    ldr x3, [x28], #8
    add w3, w3, #1
    cmp w3, #4
    b.lo a11y_format_text.rect_lp
    mov x0, x19
    mov x1, x22
    mov x2, x21
    mov w14, #41
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov w14, #10
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x22, x8

    add w23, w23, #1
    b a11y_format_text.lp

a11y_format_text.done:
    strb wzr, [x19, x22]
    mov w8, w22
    add x28, x28, #128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
a11y_format_text.zero:
    mov w8, #0
    return

// ============================================================================
// a11y_format_cdp_json(rdi=out_buf, esi=cap) -> eax=bytes_written
// Formats CDP Accessibility.getFullAXTree result JSON object: {"nodes":[...]}
// ============================================================================
a11y_format_cdp_json:
    cbz x0, a11y_format_cdp_json.zero
    cmp w1, #16
    b.lt a11y_format_cdp_json.zero
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #96    // [0..87]=name_buf
    mov x19, x0    // out_buf
    sxtw x21, w1
    sub x21, x21, #4    // reserve "]}\0"
    mov w22, #0    // pos = 0

    mov x0, x19
    mov w1, #0
    mov x2, x21
    adrp x3, j_ax_open
    add x3, x3, :lo12:j_ax_open
    call a11y_put_cstr
    mov x22, x8

    mov w23, #0
    adrp x16, g_a11y_count
    ldr w24, [x16, :lo12:g_a11y_count]
a11y_format_cdp_json.lp:
    cmp w23, w24
    b.hs a11y_format_cdp_json.close
    add x8, x22, #128
    cmp x8, x21
    b.hs a11y_format_cdp_json.close

    cbz w23, a11y_format_cdp_json.no_comma
    mov x0, x19
    mov x1, x22
    mov x2, x21
    mov w14, #44
    bfi x3, x14, #0, #8
    call a11y_put_ch
    mov x22, x8
a11y_format_cdp_json.no_comma:
    adrp x20, g_a11y_refs
    add x20, x20, :lo12:g_a11y_refs
    mov x8, x23
    lsl x8, x8, #5
    add x20, x20, x8

// {"nodeId":"<id>"
    mov x0, x19
    mov x1, x22
    mov x2, x21
    adrp x3, j_ax_n1
    add x3, x3, :lo12:j_ax_n1
    call a11y_put_cstr
    mov x0, x19
    mov x1, x8
    mov x2, x21
    ldr w3, [x20]    // mov ecx, [rbp + AREF_ID]
    call a11y_put_i64

// ","backendDOMNodeId":<node_idx+1>
    mov x0, x19
    mov x1, x8
    mov x2, x21
    adrp x3, j_ax_n2
    add x3, x3, :lo12:j_ax_n2
    call a11y_put_cstr
    ldr w3, [x20, #4]    // mov ecx, [rbp + AREF_NODE_IDX]
    add w3, w3, #1
    mov x0, x19
    mov x1, x8
    mov x2, x21
    call a11y_put_i64

// ,"role":{"type":"role","value":"<role>"
    mov x0, x19
    mov x1, x8
    mov x2, x21
    adrp x3, j_ax_n3
    add x3, x3, :lo12:j_ax_n3
    call a11y_put_cstr
    mov x22, x8

    ldr w8, [x20, #8]    // mov eax, [rbp + AREF_ROLE_ID]
    cmp w8, #8    // cmp eax, AROLE_COUNT
    b.lo a11y_format_cdp_json.r_ok
    mov w8, #1    // mov eax, AROLE_BUTTON
a11y_format_cdp_json.r_ok:
    mov w13, #12
    mul w8, w8, w13
    adrp x3, a11y_role_names
    add x3, x3, :lo12:a11y_role_names
    add x3, x3, x8
    mov x0, x19
    mov x1, x22
    mov x2, x21
    call a11y_put_cstr

// "},"name":{"type":"computedString","value":"<escaped_name>"}}
    mov x0, x19
    mov x1, x8
    mov x2, x21
    adrp x3, j_ax_n4
    add x3, x3, :lo12:j_ax_n4
    call a11y_put_cstr
    mov x22, x8

    adrp x16, g_a11y_doc
    ldr x0, [x16, :lo12:g_a11y_doc]
    ldr w1, [x20, #4]    // mov esi, [rbp + AREF_NODE_IDX]
    mov x2, x28
    mov w3, #80
    call a11y_get_name
    mov w4, w8
    mov x0, x19
    mov x1, x22
    mov x2, x21
    mov x3, x28
    call a11y_put_json_esc
    mov x0, x19
    mov x1, x8
    mov x2, x21
    adrp x3, j_ax_n5
    add x3, x3, :lo12:j_ax_n5
    call a11y_put_cstr
    mov x22, x8

    add w23, w23, #1
    b a11y_format_cdp_json.lp

a11y_format_cdp_json.close:
    add x21, x21, #3    // allow "]}"
    mov x0, x19
    mov x1, x22
    mov x2, x21
    adrp x3, j_ax_close
    add x3, x3, :lo12:j_ax_close
    call a11y_put_cstr
    mov x22, x8
    strb wzr, [x19, x22]
    mov w8, w22
    add x28, x28, #96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
a11y_format_cdp_json.zero:
    mov w8, #0
    return

// ============================================================================
// a11y_lookup_ref(edi=ref_num, rsi=out_node_idx_ptr, rdx=out_rect4_ptr) -> eax=1/0
// ============================================================================
a11y_lookup_ref:
    cmp w0, #1
    b.lt a11y_lookup_ref.not_found
    adrp x16, g_a11y_count
    ldr w15, [x16, :lo12:g_a11y_count]
    cmp w0, w15
    b.gt a11y_lookup_ref.not_found
    sub w0, w0, #1
    mov w8, w0
    lsl x8, x8, #5
    adrp x3, g_a11y_refs
    add x3, x3, :lo12:g_a11y_refs
    add x3, x3, x8

    cbz x1, a11y_lookup_ref.chk_rect
    ldr w8, [x3, #4]    // mov eax, [rcx + AREF_NODE_IDX]
    str w8, [x1]
a11y_lookup_ref.chk_rect:
    cbz x2, a11y_lookup_ref.ok
    ldr w8, [x3, #12]    // mov eax, [rcx + AREF_X]
    str w8, [x2]
    ldr w8, [x3, #16]    // mov eax, [rcx + AREF_Y]
    str w8, [x2, #4]
    ldr w8, [x3, #20]    // mov eax, [rcx + AREF_W]
    str w8, [x2, #8]
    ldr w8, [x3, #24]    // mov eax, [rcx + AREF_H]
    str w8, [x2, #12]
a11y_lookup_ref.ok:
    mov w8, #1
    return
a11y_lookup_ref.not_found:
    mov w8, #0
    return

// ============================================================================
// Internal: som_rect_overlaps(edi=ax, esi=ay, edx=aw, ecx=ah, r8d=bx, r9d=by, [rsp+8]=bw, [rsp+16]=bh)
// Helper: som_collides_placed(edi=px, esi=py, edx=pw, ecx=ph) -> eax=1 if collides with g_som_placed
// ============================================================================
som_collides_placed:
    str x19, [x28, #-8]!
    adrp x16, g_som_placed_cnt
    ldr w9, [x16, :lo12:g_som_placed_cnt]
    adrp x10, g_som_placed
    add x10, x10, :lo12:g_som_placed
    mov w19, #0
som_collides_placed.lp:
    cmp w19, w9
    b.hs som_collides_placed.no
    mov x8, x19
    lsl x8, x8, #4
// Check AABB overlap with 2px padding:
// ax + aw + 2 <= bx || bx + bw + 2 <= ax || ay + ah + 2 <= by || by + bh + 2 <= ay
    ldr w4, [x10, x8]    // bx
    add w5, w0, w2
    add w5, w5, #2
    cmp w5, w4
    b.le som_collides_placed.nxt
    add x16, x10, x8    // bx + bw
    ldr w15, [x16, #8]
    add w4, w4, w15
    add w4, w4, #2
    cmp w4, w0
    b.le som_collides_placed.nxt
    add x16, x10, x8    // by
    ldr w4, [x16, #4]
    add w5, w1, w3
    add w5, w5, #2
    cmp w5, w4
    b.le som_collides_placed.nxt
    add x16, x10, x8    // by + bh
    ldr w15, [x16, #12]
    add w4, w4, w15
    add w4, w4, #2
    cmp w4, w1
    b.le som_collides_placed.nxt
    mov w8, #1
    ldr x19, [x28], #8
    return
som_collides_placed.nxt:
    add w19, w19, #1
    b som_collides_placed.lp
som_collides_placed.no:
    mov w8, #0
    ldr x19, [x28], #8
    return

// som_collides_elems(edi=px, esi=py, edx=pw, ecx=ph, r8d=scroll_y) -> eax=1 if overlaps any visible ref interior
som_collides_elems:
    stp x21, x19, [x28, #-16]!
    adrp x16, g_a11y_count
    ldr w9, [x16, :lo12:g_a11y_count]
    adrp x10, g_a11y_refs
    add x10, x10, :lo12:g_a11y_refs
    mov w19, #0
som_collides_elems.lp:
    cmp w19, w9
    b.hs som_collides_elems.no
    mov x8, x19
    lsl x8, x8, #5
    add x16, x10, x8    // mov r9d, [r11 + rax + AREF_W]
    ldr w5, [x16, #20]
    cmp w5, #8
    b.lt som_collides_elems.nxt
    add x16, x10, x8    // mov r12d, [r11 + rax + AREF_H]
    ldr w21, [x16, #24]
    cmp w21, #8
    b.lt som_collides_elems.nxt
// Element screen box (ex, ey, ew, eh)
    add x16, x10, x8    // mov eax, [r11 + rax + AREF_X]
    ldr w8, [x16, #12]
// ax + aw <= ex || ex + ew <= ax
    add w5, w0, w2
    cmp w5, w8
    b.le som_collides_elems.nxt
    mov x5, x19
    lsl x5, x5, #5
    add x16, x10, x5    // add eax, [r11 + r9 + AREF_W]
    ldr w15, [x16, #20]
    add w8, w8, w15
    cmp w8, w0
    b.le som_collides_elems.nxt
    add x16, x10, x5    // mov eax, [r11 + r9 + AREF_Y]
    ldr w8, [x16, #16]
    sub w8, w8, w4    // ey = doc_y - scroll_y
    add w5, w1, w3
    cmp w5, w8
    b.le som_collides_elems.nxt
    add w8, w8, w21    // ey + eh
    cmp w8, w1
    b.le som_collides_elems.nxt
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
som_collides_elems.nxt:
    add w19, w19, #1
    b som_collides_elems.lp
som_collides_elems.no:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// a11y_paint_som(rdi=fb_ptr, esi=scroll_y)
// Paints clean, non-overlapping Set-of-Mark numbered badges ([1], [2], ...)
// anchored outside element text (above-left / left / above-right / below / right)
// with viewport clamping and full badge/text collision avoidance.
// ============================================================================
a11y_paint_som:
    cbz x0, a11y_paint_som.ret_fast
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, a11y_paint_som.ret_fast
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Frame: 120 bytes (6 pushes + ret = 56; 56 + 120 = 176 -> 16-byte aligned)
// [0..23]=badge_str, [20]=badge_len, [24]=fb_w, [28]=fb_h, [32]=scroll_y
// [36]=elem_x, [40]=elem_y, [44]=elem_w, [48]=elem_h, [52]=pill_w, [56]=pill_h
// [64..111]=6 candidate (px, py) pairs (6 * 8 = 48 bytes)
    sub x28, x28, #120
    mov x19, x0    // fb_ptr
    str w1, [x28, #32]    // scroll_y
    ldr w8, [x19, #16]    // mov eax, [rbx + FB_WIDTH]
    str w8, [x28, #24]
    ldr w8, [x19, #20]    // mov eax, [rbx + FB_HEIGHT]
    str w8, [x28, #28]
    adrp x16, g_som_placed_cnt
    str wzr, [x16, :lo12:g_som_placed_cnt]

    mov w23, #0    // idx = 0
    adrp x16, g_a11y_count
    ldr w24, [x16, :lo12:g_a11y_count]
a11y_paint_som.lp:
    cmp w23, w24
    b.hs a11y_paint_som.done
    adrp x20, g_a11y_refs
    add x20, x20, :lo12:g_a11y_refs
    mov x8, x23
    lsl x8, x8, #5
    add x20, x20, x8

    ldr w21, [x20, #12]    // mov r12d, [rbp + AREF_X]  ; x
    ldr w22, [x20, #16]    // mov r13d, [rbp + AREF_Y]
    ldr w15, [x28, #32]    // y = doc_y - scroll_y
    sub w22, w22, w15
    ldr w3, [x20, #20]    // mov ecx, [rbp + AREF_W]  ; w
    ldr w4, [x20, #24]    // mov r8d, [rbp + AREF_H]  ; h
    cmp w3, #8
    b.lt a11y_paint_som.nxt
    cmp w4, #8
    b.lt a11y_paint_som.nxt

// Visibility check against framebuffer viewport
    add w8, w21, w3
    cmp w8, #0
    b.le a11y_paint_som.nxt
    ldr w15, [x28, #24]
    cmp w21, w15
    b.ge a11y_paint_som.nxt
    add w8, w22, w4
    cmp w8, #0
    b.le a11y_paint_som.nxt
    ldr w15, [x28, #28]
    cmp w22, w15
    b.ge a11y_paint_som.nxt

    str w21, [x28, #36]    // elem_x
    str w22, [x28, #40]    // elem_y
    str w3, [x28, #44]    // elem_w
    str w4, [x28, #48]    // elem_h

// 1. Draw crisp outline box around the interactive element
    mov x0, x19
    mov w1, w21
    mov w2, w22
// ecx = w, r8d = h
    movz w5, #0x2626
    movk w5, #0xffdc, lsl #16
    call fb_draw_rect_outline

// 2. Format "[N]" badge text into [rsp]
    mov w14, #91
    strb w14, [x28]
    ldr w0, [x20]    // mov edi, [rbp + AREF_ID]
    add x1, x28, #1
    call u64_to_dec
    mov w14, #93
    add x16, x28, x8
    strb w14, [x16, #1]
    add w4, w8, #2    // badge_len = digits + 2
    str w4, [x28, #20]

// Compact pill dimensions: pill_w = badge_len * 8 + 6, pill_h = 18
    mov w3, w4
    lsl w3, w3, #3
    add w3, w3, #6
    str w3, [x28, #52]    // pill_w
    mov w14, #18    // pill_h
    str w14, [x28, #56]

// Build 6 outside-text anchor candidates (px, py) at [rsp + 64..111]:
// Priority: Above-left -> Below-left -> Above-right -> Below-right -> Left-outside -> Right-outside
// (Vertical anchors first so horizontally adjacent navbar links never get touched!)
    ldr w21, [x28, #36]    // ex
    ldr w22, [x28, #40]    // ey
    ldr w2, [x28, #44]    // ew
    ldr w4, [x28, #48]    // eh
    ldr w5, [x28, #52]    // pw

// Cand 0: Above-left (ex, ey - 19)
    str w21, [x28, #64]
    sub w8, w22, #19
    str w8, [x28, #68]

// Cand 1: Below-left (ex, ey + eh + 2)
    str w21, [x28, #72]
    add w8, w22, w4
    add w8, w8, #2
    str w8, [x28, #76]

// Cand 2: Above-right (ex + ew - pw, ey - 19)
    add w8, w21, w2
    sub w8, w8, w5
    str w8, [x28, #80]
    sub w8, w22, #19
    str w8, [x28, #84]

// Cand 3: Below-right (ex + ew - pw, ey + eh + 2)
    add w8, w21, w2
    sub w8, w8, w5
    str w8, [x28, #88]
    add w8, w22, w4
    add w8, w8, #2
    str w8, [x28, #92]

// Cand 4: Left-outside (ex - pw - 2, ey + (eh - 18)/2)
    mov w8, w21
    sub w8, w8, w5
    sub w8, w8, #2
    str w8, [x28, #96]
    mov w8, w4
    sub w8, w8, #18
    asr w8, w8, #1
    add w8, w8, w22
    str w8, [x28, #100]

// Cand 5: Right-outside (ex + ew + 2, ey + (eh - 18)/2)
    add w8, w21, w2
    add w8, w8, #2
    str w8, [x28, #104]
    mov w8, w4
    sub w8, w8, #18
    asr w8, w8, #1
    add w8, w8, w22
    str w8, [x28, #108]

// Pass 0 (strict): inside viewport AND no pill overlap AND no element-text overlap
// Pass 1 (relaxed): inside viewport AND no pill overlap (still outside own element text!)
    mov w20, #0    // pass = 0
a11y_paint_som.pass_lp:
    mov w3, #0    // ci = 0..5
a11y_paint_som.cand_lp:
    cmp w3, #6
    b.hs a11y_paint_som.next_pass
    add x16, x28, x3, lsl #3    // px
    ldr w0, [x16, #64]
    add x16, x28, x3, lsl #3    // py
    ldr w1, [x16, #68]
// Check viewport bounds [1 .. fb_w - pw - 1], [1 .. fb_h - 19]
    cmp w0, #1
    b.lt a11y_paint_som.cand_nxt
    cmp w1, #1
    b.lt a11y_paint_som.cand_nxt
    mov w8, w0
    ldr w15, [x28, #52]
    add w8, w8, w15
    ldr w15, [x28, #24]
    cmp w8, w15
    b.ge a11y_paint_som.cand_nxt
    add w8, w1, #18
    ldr w15, [x28, #28]
    cmp w8, w15
    b.ge a11y_paint_som.cand_nxt

    stp x0, x3, [x28, #-16]!
    str x1, [x28, #-8]!
    sub x28, x28, #8
    ldr w2, [x28, #84]    // pw
    mov w3, #18    // ph
    call som_collides_placed
    cbnz w8, a11y_paint_som.cand_fail
    cbnz w20, a11y_paint_som.cand_ok
    ldr w0, [x28, #16]    // px
    ldr w1, [x28, #8]    // py
    ldr w2, [x28, #84]    // pw
    mov w3, #18    // ph
    ldr w4, [x28, #64]    // scroll_y
    call som_collides_elems
    cbnz w8, a11y_paint_som.cand_fail
a11y_paint_som.cand_ok:
    add x28, x28, #8
    ldr x22, [x28], #8    // py
    ldr x21, [x28], #8    // px
    ldr x3, [x28], #8
    b a11y_paint_som.place_pill
a11y_paint_som.cand_fail:
    add x28, x28, #8
    ldp x1, x0, [x28], #16
    ldr x3, [x28], #8
a11y_paint_som.cand_nxt:
    add w3, w3, #1
    b a11y_paint_som.cand_lp

a11y_paint_som.next_pass:
    add w20, w20, #1
    cmp w20, #2
    b.lo a11y_paint_som.pass_lp
// All outside positions collide with existing pills — skip stamping overlapping badge
    b a11y_paint_som.nxt

a11y_paint_som.place_pill:
// Record placed badge rect into g_som_placed
    adrp x16, g_som_placed_cnt
    ldr w8, [x16, :lo12:g_som_placed_cnt]
    cmp w8, #512    // cmp eax, A11Y_MAX_REFS
    b.hs a11y_paint_som.draw_pill
    mov w3, w8
    adrp x16, g_som_placed_cnt
    ldr w14, [x16, :lo12:g_som_placed_cnt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_som_placed_cnt]
    lsl x3, x3, #4
    adrp x2, g_som_placed
    add x2, x2, :lo12:g_som_placed
    str w21, [x2, x3]
    add x16, x2, x3
    str w22, [x16, #4]
    ldr w8, [x28, #52]
    add x16, x2, x3
    str w8, [x16, #8]
    mov w14, #18
    add x16, x2, x3
    str w14, [x16, #12]

a11y_paint_som.draw_pill:
// 3. Draw high-contrast red pill (#FFDC2626) + crisp 1px white border
    mov x0, x19
    mov w1, w21
    mov w2, w22
    ldr w3, [x28, #52]    // pill_w
    mov w4, #18    // pill_h
    movz w5, #0x2626
    movk w5, #0xffdc, lsl #16
    call fb_fill_rect

    mov x0, x19
    mov w1, w21
    mov w2, w22
    ldr w3, [x28, #52]    // pill_w
    mov w4, #18    // pill_h
    mov w5, #-1
    call fb_draw_rect_outline

// 4. Draw crisp bold white label centered inside pill
    mov x0, x19
    add w1, w21, #3
    add w2, w22, #1
    mov x3, x28    // badge_str
    ldr w4, [x28, #20]    // badge_len
    mov w5, #-1
    call fb_draw_text_bold

a11y_paint_som.nxt:
    add w23, w23, #1
    b a11y_paint_som.lp

a11y_paint_som.done:
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
a11y_paint_som.ret_fast:
    return

