// Translated from src/js/regex.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/js/regex.asm - Pure x86-64 NFA/Backtracking RegExp Engine
// Zero C, zero libc, zero external libraries.
//
// Supports:
//   - Literals, '.' (any non-newline), '^', '$'
//   - Escapes: \d, \D, \w, \W, \s, \S, \n, \r, \t, \., \\, etc.
//   - Character classes [...] and negated [^...] with ranges & escapes
//   - Quantifiers *, +, ? (greedy and lazy *?, +?, ??)
//   - Alternation a|b and grouping (...) / (?:...) with up to 8 capture groups
//   - Flags: 'i' (case-insensitive, bit 0), 'g' (global, bit 1)
//
// Exports:
//   regex_test(rdi=pat, esi=pat_len, rdx=flags, rcx=str, r8d=str_len) -> eax (1/0)
//   regex_find(rdi=pat, esi=pat_len, rdx=flags, rcx=str, r8d=str_len,
//              r9=match_start_out, [rsp+8]=match_end_out) -> eax (1/0)
//   regex_replace(rdi=pat, esi=pat_len, rdx=flags, rcx=str, r8d=str_len,
//                 r9=repl_ptr, [rsp+8]=repl_len, [rsp+16]=out_buf, [rsp+24]=out_cap) -> rax=out_len
//   regex_get_captures(rdi=starts_8d, rsi=ends_8d) -> eax (group_count)

// ============================================================================
// Constants & NFA Bytecode Definitions
// ============================================================================

// Backtrack stack entry (72 bytes)

// Stack-allocated RegexCtx layout (~12608 bytes)

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_regex_last_grp_cnt:
    .skip 4
g_regex_last_caps:
    .skip 64

.section .text, "ax", %progbits
.balign 16

.global regex_test
.global regex_find
.global regex_replace
.global regex_get_captures

// ============================================================================
// Internal: re_parse_flags(rdi=flags_arg) -> eax = bitmask (bit0=i, bit1=g)
// Accepts either a numeric bitmask (< 4096) or a NUL-terminated flags string.
// ============================================================================
re_parse_flags:
    mov w8, #0
    cbz x0, re_parse_flags.done
    cmp x0, #4096
    b.hs re_parse_flags.str_flags
    mov w8, w0
    and w8, w8, #0x3
    return
re_parse_flags.str_flags:
    mov w3, #0
re_parse_flags.loop:
    cmp w3, #8
    b.hs re_parse_flags.done
    ldrb w2, [x0, x3]
    and w14, w2, #0xff
    cbz w14, re_parse_flags.done
    and w14, w2, #0xff
    cmp w14, #105
    b.eq re_parse_flags.set_i
    and w14, w2, #0xff
    cmp w14, #73
    b.eq re_parse_flags.set_i
    and w14, w2, #0xff
    cmp w14, #103
    b.eq re_parse_flags.set_g
    and w14, w2, #0xff
    cmp w14, #71
    b.eq re_parse_flags.set_g
    b re_parse_flags.next
re_parse_flags.set_i:
    orr w8, w8, #0x1    // or eax, REGEX_FLAG_I
    b re_parse_flags.next
re_parse_flags.set_g:
    orr w8, w8, #0x2    // or eax, REGEX_FLAG_G
re_parse_flags.next:
    add w3, w3, #1
    b re_parse_flags.loop
re_parse_flags.done:
    return

// ============================================================================
// Internal: re_emit(rbx=ctx, al=op, dx=arg1, cx=arg2) -> eax = insn_idx or -1
// ============================================================================
re_emit:
    ldr w4, [x19, #24]    // mov r8d, [rbx + RC_INSN_CNT]
    cmp w4, #256    // cmp r8d, RE_MAX_INSNS
    b.hs re_emit.full
    add x16, x19, x4, lsl #3    // mov byte [rbx + RC_INSNS + r8*8 + 0], al
    strb w8, [x16, #128]
    add x16, x19, x4, lsl #3    // mov byte [rbx + RC_INSNS + r8*8 + 1], 0
    strb wzr, [x16, #129]
    add x16, x19, x4, lsl #3    // mov word [rbx + RC_INSNS + r8*8 + 2], dx
    strh w2, [x16, #130]
    add x16, x19, x4, lsl #3    // mov word [rbx + RC_INSNS + r8*8 + 4], cx
    strh w3, [x16, #132]
    add x16, x19, x4, lsl #3    // mov word [rbx + RC_INSNS + r8*8 + 6], 0
    strh wzr, [x16, #134]
    mov w8, w4
    add w4, w4, #1
    str w4, [x19, #24]    // mov [rbx + RC_INSN_CNT], r8d
    return
re_emit.full:
    mov w14, #1    // mov dword [rbx + RC_ERR], 1
    str w14, [x19, #20]
    mov w8, #-1
    return

// ============================================================================
// Internal: re_shift_insns(rbx=ctx, edi=start_idx)
// Shifts instructions [start_idx .. insn_cnt-1] right by 1 slot and adjusts
// any JMP/SPLIT targets >= start_idx by +1. Leaves slot start_idx free.
// ============================================================================
re_shift_insns:
    ldr w3, [x19, #24]    // mov ecx, [rbx + RC_INSN_CNT]
    cmp w3, #256    // cmp ecx, RE_MAX_INSNS
    b.hs re_shift_insns.full
    ldr w14, [x19, #24]    // inc dword [rbx + RC_INSN_CNT]
    add w14, w14, #1
    str w14, [x19, #24]
re_shift_insns.sh_loop:
    cmp w3, w0
    b.ls re_shift_insns.sh_done
    sub w3, w3, #1
    add x16, x19, x3, lsl #3    // mov rax, [rbx + RC_INSNS + rcx*8]
    ldr x8, [x16, #128]
// Adjust targets inside shifted instruction if JMP or SPLIT
    and w14, w8, #0xff    // cmp al, ROP_JMP
    cmp w14, #6
    b.eq re_shift_insns.adj1
    and w14, w8, #0xff    // cmp al, ROP_SPLIT
    cmp w14, #7
    b.ne re_shift_insns.store
    add x16, x19, x3, lsl #3    // movzx edx, word [rbx + RC_INSNS + rcx*8 + 4]
    ldrh w2, [x16, #132]
    cmp w2, w0
    b.lo re_shift_insns.adj1
    add w2, w2, #1
    add x16, x19, x3, lsl #3    // mov [rbx + RC_INSNS + rcx*8 + 4], dx
    strh w2, [x16, #132]
re_shift_insns.adj1:
    add x16, x19, x3, lsl #3    // movzx edx, word [rbx + RC_INSNS + rcx*8 + 2]
    ldrh w2, [x16, #130]
    cmp w2, w0
    b.lo re_shift_insns.reload
    add w2, w2, #1
    add x16, x19, x3, lsl #3    // mov [rbx + RC_INSNS + rcx*8 + 2], dx
    strh w2, [x16, #130]
re_shift_insns.reload:
    add x16, x19, x3, lsl #3    // mov rax, [rbx + RC_INSNS + rcx*8]
    ldr x8, [x16, #128]
re_shift_insns.store:
    add x16, x19, x3, lsl #3    // mov [rbx + RC_INSNS + rcx*8 + 8], rax
    str x8, [x16, #136]
    b re_shift_insns.sh_loop
re_shift_insns.sh_done:
    return
re_shift_insns.full:
    mov w14, #1    // mov dword [rbx + RC_ERR], 1
    str w14, [x19, #20]
    return

// ============================================================================
// Internal: re_alloc_class(rbx=ctx) -> eax = class_idx (0..31) or -1
// Zeroes the 32-byte bitmap for the allocated class.
// ============================================================================
re_alloc_class:
    ldr w8, [x19, #28]    // mov eax, [rbx + RC_CLS_CNT]
    cmp w8, #32    // cmp eax, RE_MAX_CLASSES
    b.hs re_alloc_class.full
    ldr w14, [x19, #28]    // inc dword [rbx + RC_CLS_CNT]
    add w14, w14, #1
    str w14, [x19, #28]
    mov w3, w8
    lsl w3, w3, #5
    add x2, x19, x3    // lea rdx, [rbx + RC_CLASSES + rcx]
    add x2, x2, #2176
    str xzr, [x2]
    str xzr, [x2, #8]
    str xzr, [x2, #16]
    str xzr, [x2, #24]
    return
re_alloc_class.full:
    mov w14, #1    // mov dword [rbx + RC_ERR], 1
    str w14, [x19, #20]
    mov w8, #-1
    return

// ============================================================================
// Internal: re_cls_set_bit(rdi=bitmap_ptr, esi=ch_byte)
// ============================================================================
re_cls_set_bit:
    and w1, w1, #0xff
    mov w8, w1
    lsr w8, w8, #3
    mov w3, w1
    and w3, w3, #0x7
    mov w2, #1
    lsl w2, w2, w3
    ldrb w14, [x0, x8]
    orr w14, w14, w2
    strb w14, [x0, x8]
    return

// ============================================================================
// Internal: re_cls_set_range(rdi=bitmap_ptr, esi=lo, edx=hi)
// ============================================================================
re_cls_set_range:
    str x19, [x28, #-8]!
    mov w19, w1
    and w19, w19, #0xff
    and w2, w2, #0xff
re_cls_set_range.loop:
    cmp w19, w2
    b.hi re_cls_set_range.done
    mov w8, w19
    lsr w8, w8, #3
    mov w3, w19
    and w3, w3, #0x7
    mov w4, #1
    lsl w4, w4, w3
    ldrb w14, [x0, x8]
    orr w14, w14, w4
    strb w14, [x0, x8]
    add w19, w19, #1
    b re_cls_set_range.loop
re_cls_set_range.done:
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: re_cls_add_shorthand(rdi=bitmap_ptr, sil=esc_char) -> eax (1 if shorthand, 0 if literal)
// Handles \d, \D, \w, \W, \s, \S
// ============================================================================
re_cls_add_shorthand:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #32
    mov x21, x0
    and w19, w1, #0xff

    and w14, w19, #0xff
    cmp w14, #100
    b.eq re_cls_add_shorthand.is_d
    and w14, w19, #0xff
    cmp w14, #68
    b.eq re_cls_add_shorthand.is_D
    and w14, w19, #0xff
    cmp w14, #119
    b.eq re_cls_add_shorthand.is_w
    and w14, w19, #0xff
    cmp w14, #87
    b.eq re_cls_add_shorthand.is_W
    and w14, w19, #0xff
    cmp w14, #115
    b.eq re_cls_add_shorthand.is_s
    and w14, w19, #0xff
    cmp w14, #83
    b.eq re_cls_add_shorthand.is_S
    mov w8, #0
    b re_cls_add_shorthand.ret

re_cls_add_shorthand.is_d:
    mov x0, x21
    mov w1, #48
    mov w2, #57
    call re_cls_set_range
    mov w8, #1
    b re_cls_add_shorthand.ret

re_cls_add_shorthand.is_D:
    str xzr, [x28]
    str xzr, [x28, #8]
    str xzr, [x28, #16]
    str xzr, [x28, #24]
    mov x0, x28
    mov w1, #48
    mov w2, #57
    call re_cls_set_range
    b re_cls_add_shorthand.or_not

re_cls_add_shorthand.is_w:
    mov x0, x21
    mov w1, #48
    mov w2, #57
    call re_cls_set_range
    mov x0, x21
    mov w1, #65
    mov w2, #90
    call re_cls_set_range
    mov x0, x21
    mov w1, #97
    mov w2, #122
    call re_cls_set_range
    mov x0, x21
    mov w1, #95
    call re_cls_set_bit
    mov w8, #1
    b re_cls_add_shorthand.ret

re_cls_add_shorthand.is_W:
    str xzr, [x28]
    str xzr, [x28, #8]
    str xzr, [x28, #16]
    str xzr, [x28, #24]
    mov x0, x28
    mov w1, #48
    mov w2, #57
    call re_cls_set_range
    mov x0, x28
    mov w1, #65
    mov w2, #90
    call re_cls_set_range
    mov x0, x28
    mov w1, #97
    mov w2, #122
    call re_cls_set_range
    mov x0, x28
    mov w1, #95
    call re_cls_set_bit
    b re_cls_add_shorthand.or_not

re_cls_add_shorthand.is_s:
    mov x0, x21
    mov w1, #32
    call re_cls_set_bit
    mov x0, x21
    mov w1, #9    // \t
    call re_cls_set_bit
    mov x0, x21
    mov w1, #10    // \n
    call re_cls_set_bit
    mov x0, x21
    mov w1, #11    // \v
    call re_cls_set_bit
    mov x0, x21
    mov w1, #12    // \f
    call re_cls_set_bit
    mov x0, x21
    mov w1, #13    // \r
    call re_cls_set_bit
    mov w8, #1
    b re_cls_add_shorthand.ret

re_cls_add_shorthand.is_S:
    str xzr, [x28]
    str xzr, [x28, #8]
    str xzr, [x28, #16]
    str xzr, [x28, #24]
    mov x0, x28
    mov w1, #32
    call re_cls_set_bit
    mov x0, x28
    mov w1, #9
    call re_cls_set_bit
    mov x0, x28
    mov w1, #10
    call re_cls_set_bit
    mov x0, x28
    mov w1, #11
    call re_cls_set_bit
    mov x0, x28
    mov w1, #12
    call re_cls_set_bit
    mov x0, x28
    mov w1, #13
    call re_cls_set_bit

re_cls_add_shorthand.or_not:
    mov w3, #0
re_cls_add_shorthand.on_l:
    cmp w3, #4
    b.hs re_cls_add_shorthand.on_d
    ldr x8, [x28, x3, lsl #3]
    mvn x8, x8
    ldr x14, [x21, x3, lsl #3]
    orr x14, x14, x8
    str x14, [x21, x3, lsl #3]
    add w3, w3, #1
    b re_cls_add_shorthand.on_l
re_cls_add_shorthand.on_d:
    mov w8, #1

re_cls_add_shorthand.ret:
    add x28, x28, #32
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: re_decode_esc_char(al=ch) -> al=decoded char
// ============================================================================
re_decode_esc_char:
    and w14, w8, #0xff
    cmp w14, #110
    b.eq re_decode_esc_char.nl
    and w14, w8, #0xff
    cmp w14, #114
    b.eq re_decode_esc_char.cr
    and w14, w8, #0xff
    cmp w14, #116
    b.eq re_decode_esc_char.tab
    and w14, w8, #0xff
    cmp w14, #102
    b.eq re_decode_esc_char.ff
    and w14, w8, #0xff
    cmp w14, #118
    b.eq re_decode_esc_char.vt
    return
re_decode_esc_char.nl:
    mov w14, #10
    bfi x8, x14, #0, #8
    return
re_decode_esc_char.cr:
    mov w14, #13
    bfi x8, x14, #0, #8
    return
re_decode_esc_char.tab:
    mov w14, #9
    bfi x8, x14, #0, #8
    return
re_decode_esc_char.ff:
    mov w14, #12
    bfi x8, x14, #0, #8
    return
re_decode_esc_char.vt:
    mov w14, #11
    bfi x8, x14, #0, #8
    return

// ============================================================================
// Recursive-Descent Compiler:
//   re_parse_alt(rbx=ctx)
//   re_parse_concat(rbx=ctx)
//   re_parse_atom(rbx=ctx)
// ============================================================================
re_parse_alt:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!

// Parse first branch
    ldr w21, [x19, #24]    // mov r12d, [rbx + RC_INSN_CNT]
    call re_parse_concat
    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_parse_alt.done

re_parse_alt.alt_loop:
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_alt.done
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w14, [x2, x8]
    cmp w14, #124
    b.ne re_parse_alt.done
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]  ; consume '|'
    add w14, w14, #1
    str w14, [x19, #12]

// Insert SPLIT (r12+1), L_rhs at r12
    mov w0, w21
    call re_shift_insns
    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_parse_alt.done
// Emit JMP placeholder after LHS
    mov w14, #6    // mov al, ROP_JMP
    bfi x8, x14, #0, #8
    mov w2, #0
    mov w3, #0
    call re_emit
    cmp w8, #0
    b.mi re_parse_alt.done
    mov w22, w8    // jmp_idx
    ldr w23, [x19, #24]    // mov r14d, [rbx + RC_INSN_CNT]  ; rhs_start

// Patch SPLIT at r12
    mov w14, #7    // mov byte [rbx + RC_INSNS + r12*8 + 0], ROP_SPLIT
    add x16, x19, x21, lsl #3
    strb w14, [x16, #128]
    add w8, w21, #1
    add x16, x19, x21, lsl #3    // mov word [rbx + RC_INSNS + r12*8 + 2], ax
    strh w8, [x16, #130]
    add x16, x19, x21, lsl #3    // mov word [rbx + RC_INSNS + r12*8 + 4], r14w
    strh w23, [x16, #132]

// Parse RHS branch (as concat; loop handles additional '|')
    call re_parse_concat
    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_parse_alt.done

// Patch JMP at r13 to end of RHS
    ldr w8, [x19, #24]    // mov eax, [rbx + RC_INSN_CNT]
    add x16, x19, x22, lsl #3    // mov word [rbx + RC_INSNS + r13*8 + 2], ax
    strh w8, [x16, #130]
    b re_parse_alt.alt_loop

re_parse_alt.done:
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

re_parse_concat:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!

re_parse_concat.loop:
    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_parse_concat.done
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_concat.done
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w3, [x2, x8]
    and w14, w3, #0xff
    cmp w14, #124
    b.eq re_parse_concat.done
    and w14, w3, #0xff
    cmp w14, #41
    b.eq re_parse_concat.done

    ldr w21, [x19, #24]    // mov r12d, [rbx + RC_INSN_CNT]  ; atom_start
    call re_parse_atom
    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_parse_concat.done

// Check quantifier (*, +, ?) with optional lazy modifier (?)
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_concat.loop
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w3, [x2, x8]
    and w14, w3, #0xff
    cmp w14, #42
    b.eq re_parse_concat.q_star
    and w14, w3, #0xff
    cmp w14, #43
    b.eq re_parse_concat.q_plus
    and w14, w3, #0xff
    cmp w14, #63
    b.eq re_parse_concat.q_quest
    b re_parse_concat.loop

re_parse_concat.q_star:
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
    mov w23, #0    // lazy = 0
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_concat.qs_emit
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w14, [x2, x8]
    cmp w14, #63
    b.ne re_parse_concat.qs_emit
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
    mov w23, #1
re_parse_concat.qs_emit:
// Shift atom right by 1 -> SPLIT at r12, body at r12+1..end, trailing SPLIT at end
    mov w0, w21
    call re_shift_insns
    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_parse_concat.done
    ldr w22, [x19, #24]    // mov r13d, [rbx + RC_INSN_CNT]
    add w22, w22, #1    // L_after = trailing_split_idx + 1
    add w2, w21, #1    // L_body
    mov w3, w22    // L_after
    cbz w23, re_parse_concat.qs_greedy
    mov w12, w2
    mov w2, w3
    mov w3, w12
re_parse_concat.qs_greedy:
    mov w14, #7    // mov byte [rbx + RC_INSNS + r12*8 + 0], ROP_SPLIT
    add x16, x19, x21, lsl #3
    strb w14, [x16, #128]
    add x16, x19, x21, lsl #3    // mov word [rbx + RC_INSNS + r12*8 + 2], dx
    strh w2, [x16, #130]
    add x16, x19, x21, lsl #3    // mov word [rbx + RC_INSNS + r12*8 + 4], cx
    strh w3, [x16, #132]
    mov w14, #7    // mov al, ROP_SPLIT
    bfi x8, x14, #0, #8
    call re_emit
    b re_parse_concat.loop

re_parse_concat.q_plus:
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
    mov w23, #0
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_concat.qp_emit
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w14, [x2, x8]
    cmp w14, #63
    b.ne re_parse_concat.qp_emit
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
    mov w23, #1
re_parse_concat.qp_emit:
    mov w2, w21    // L_body
    ldr w3, [x19, #24]    // mov ecx, [rbx + RC_INSN_CNT]
    add w3, w3, #1    // L_after
    cbz w23, re_parse_concat.qp_greedy
    mov w12, w2
    mov w2, w3
    mov w3, w12
re_parse_concat.qp_greedy:
    mov w14, #7    // mov al, ROP_SPLIT
    bfi x8, x14, #0, #8
    call re_emit
    b re_parse_concat.loop

re_parse_concat.q_quest:
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
    mov w23, #0
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_concat.qq_emit
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w14, [x2, x8]
    cmp w14, #63
    b.ne re_parse_concat.qq_emit
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
    mov w23, #1
re_parse_concat.qq_emit:
    mov w0, w21
    call re_shift_insns
    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_parse_concat.done
    add w2, w21, #1    // L_body
    ldr w3, [x19, #24]    // mov ecx, [rbx + RC_INSN_CNT]  ; L_after
    cbz w23, re_parse_concat.qq_greedy
    mov w12, w2
    mov w2, w3
    mov w3, w12
re_parse_concat.qq_greedy:
    mov w14, #7    // mov byte [rbx + RC_INSNS + r12*8 + 0], ROP_SPLIT
    add x16, x19, x21, lsl #3
    strb w14, [x16, #128]
    add x16, x19, x21, lsl #3    // mov word [rbx + RC_INSNS + r12*8 + 2], dx
    strh w2, [x16, #130]
    add x16, x19, x21, lsl #3    // mov word [rbx + RC_INSNS + r12*8 + 4], cx
    strh w3, [x16, #132]
    b re_parse_concat.loop

re_parse_concat.done:
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

re_parse_atom:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!

    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_atom.done
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w3, [x2, x8]
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]

    and w14, w3, #0xff
    cmp w14, #94
    b.eq re_parse_atom.a_bol
    and w14, w3, #0xff
    cmp w14, #36
    b.eq re_parse_atom.a_eol
    and w14, w3, #0xff
    cmp w14, #46
    b.eq re_parse_atom.a_any
    and w14, w3, #0xff
    cmp w14, #40
    b.eq re_parse_atom.a_group
    and w14, w3, #0xff
    cmp w14, #91
    b.eq re_parse_atom.a_class
    and w14, w3, #0xff
    cmp w14, #92
    b.eq re_parse_atom.a_escape

// Literal char
    mov w14, #1    // mov al, ROP_CHAR
    bfi x8, x14, #0, #8
    bfi x2, x3, #0, #16
    mov w3, #0
    call re_emit
    b re_parse_atom.done

re_parse_atom.a_bol:
    mov w14, #4    // mov al, ROP_BOL
    bfi x8, x14, #0, #8
    mov w2, #0
    mov w3, #0
    call re_emit
    b re_parse_atom.done

re_parse_atom.a_eol:
    mov w14, #5    // mov al, ROP_EOL
    bfi x8, x14, #0, #8
    mov w2, #0
    mov w3, #0
    call re_emit
    b re_parse_atom.done

re_parse_atom.a_any:
    mov w14, #2    // mov al, ROP_ANY
    bfi x8, x14, #0, #8
    mov w2, #0
    mov w3, #0
    call re_emit
    b re_parse_atom.done

re_parse_atom.a_escape:
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_atom.esc_lit_bs
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w21, [x2, x8]
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]

// Check shorthand classes \d \D \w \W \s \S
    and w14, w21, #0xff
    cmp w14, #100
    b.eq re_parse_atom.esc_cls
    and w14, w21, #0xff
    cmp w14, #68
    b.eq re_parse_atom.esc_cls
    and w14, w21, #0xff
    cmp w14, #119
    b.eq re_parse_atom.esc_cls
    and w14, w21, #0xff
    cmp w14, #87
    b.eq re_parse_atom.esc_cls
    and w14, w21, #0xff
    cmp w14, #115
    b.eq re_parse_atom.esc_cls
    and w14, w21, #0xff
    cmp w14, #83
    b.eq re_parse_atom.esc_cls

    bfi x8, x21, #0, #8
    call re_decode_esc_char
    and w2, w8, #0xff
    mov w14, #1    // mov al, ROP_CHAR
    bfi x8, x14, #0, #8
    mov w3, #0
    call re_emit
    b re_parse_atom.done

re_parse_atom.esc_lit_bs:
    mov w14, #1    // mov al, ROP_CHAR
    bfi x8, x14, #0, #8
    mov w14, #92
    bfi x2, x14, #0, #16
    mov w3, #0
    call re_emit
    b re_parse_atom.done

re_parse_atom.esc_cls:
    call re_alloc_class
    cmp w8, #0
    b.mi re_parse_atom.done
    mov w22, w8
    mov w3, w8
    lsl w3, w3, #5
    add x0, x19, x3    // lea rdi, [rbx + RC_CLASSES + rcx]
    add x0, x0, #2176
    bfi x1, x21, #0, #8
    call re_cls_add_shorthand
    mov w14, #3    // mov al, ROP_CLASS
    bfi x8, x14, #0, #8
    bfi x2, x22, #0, #16
    mov w3, #0
    call re_emit
    b re_parse_atom.done

re_parse_atom.a_group:
// Check non-capturing (?:...)
    mov w21, #-1    // group_idx (-1 = non-capturing)
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    add w3, w8, #1
    ldr w15, [x19, #8]    // cmp ecx, [rbx + RC_PAT_LEN]
    cmp w3, w15
    b.hs re_parse_atom.grp_cap
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w14, [x2, x8]
    cmp w14, #63
    b.ne re_parse_atom.grp_cap
    add x16, x2, x8
    ldrb w14, [x16, #1]
    cmp w14, #58
    b.ne re_parse_atom.grp_cap
    ldr w14, [x19, #12]    // add dword [rbx + RC_POS], 2
    add w14, w14, #2
    str w14, [x19, #12]
    b re_parse_atom.grp_body
re_parse_atom.grp_cap:
    ldr w8, [x19, #32]    // mov eax, [rbx + RC_GRP_CNT]
    cmp w8, #8    // cmp eax, RE_MAX_GROUPS
    b.hs re_parse_atom.grp_body
    mov w21, w8
    ldr w14, [x19, #32]    // inc dword [rbx + RC_GRP_CNT]
    add w14, w14, #1
    str w14, [x19, #32]
    mov w14, #8    // mov al, ROP_SAVE
    bfi x8, x14, #0, #8
    mov w2, w21
    lsl w2, w2, #1    // start slot = 2*g
    mov w3, #0
    call re_emit
re_parse_atom.grp_body:
    call re_parse_alt
    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_parse_atom.done
// Consume matching ')'
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_atom.grp_end_save
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w14, [x2, x8]
    cmp w14, #41
    b.ne re_parse_atom.grp_end_save
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
re_parse_atom.grp_end_save:
    cmp w21, #0
    b.mi re_parse_atom.done
    mov w14, #8    // mov al, ROP_SAVE
    bfi x8, x14, #0, #8
    mov w2, w21
    lsl w2, w2, #1
    add w2, w2, #1    // end slot = 2*g + 1
    mov w3, #0
    call re_emit
    b re_parse_atom.done

re_parse_atom.a_class:
    call re_alloc_class
    cmp w8, #0
    b.mi re_parse_atom.done
    mov w21, w8    // cls_idx
    lsl w8, w8, #5
    add x22, x19, x8    // lea r13, [rbx + RC_CLASSES + rax]  ; bitmap ptr
    add x22, x22, #2176
    mov w23, #0    // negated = 0

    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_atom.cls_err
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w14, [x2, x8]
    cmp w14, #94
    b.ne re_parse_atom.cls_first
    mov w23, #1
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]

re_parse_atom.cls_first:
// Allow literal ']' as first char inside class
    mov w24, #1    // is_first = 1
re_parse_atom.cls_loop:
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_atom.cls_err
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w3, [x2, x8]
    cbnz w24, re_parse_atom.cls_not_end
    and w14, w3, #0xff
    cmp w14, #93
    b.eq re_parse_atom.cls_close
re_parse_atom.cls_not_end:
    mov w24, #0
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]

// Escape inside class?
    and w14, w3, #0xff
    cmp w14, #92
    b.ne re_parse_atom.cls_chk_range
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_atom.cls_err
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w3, [x2, x8]
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
    str x3, [x28, #-8]!
    mov x0, x22
    bfi x1, x3, #0, #8
    call re_cls_add_shorthand
    ldr x3, [x28], #8
    cbnz w8, re_parse_atom.cls_loop
    bfi x8, x3, #0, #8
    call re_decode_esc_char
    and w3, w8, #0xff

re_parse_atom.cls_chk_range:
// Check if followed by '-' and non-']'
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    add w4, w8, #1
    ldr w15, [x19, #8]    // cmp r8d, [rbx + RC_PAT_LEN]
    cmp w4, w15
    b.hs re_parse_atom.cls_single
    ldr x2, [x19]    // mov rdx, [rbx + RC_PAT]
    ldrb w14, [x2, x8]
    cmp w14, #45
    b.ne re_parse_atom.cls_single
    add x16, x2, x8
    ldrb w14, [x16, #1]
    cmp w14, #93
    b.eq re_parse_atom.cls_single
// Range lo=cl .. hi
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]  ; skip '-'
    add w14, w14, #1
    str w14, [x19, #12]
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldrb w4, [x2, x8]
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
    and w14, w4, #0xff
    cmp w14, #92
    b.ne re_parse_atom.cls_do_range
    ldr w8, [x19, #12]    // mov eax, [rbx + RC_POS]
    ldr w15, [x19, #8]    // cmp eax, [rbx + RC_PAT_LEN]
    cmp w8, w15
    b.hs re_parse_atom.cls_err
    ldrb w8, [x2, x8]
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]
    add w14, w14, #1
    str w14, [x19, #12]
    call re_decode_esc_char
    and w4, w8, #0xff
re_parse_atom.cls_do_range:
    mov x0, x22
    mov w1, w3
    mov w2, w4
    cmp w1, w2
    b.ls re_parse_atom.cdr_ok
    mov w12, w1
    mov w1, w2
    mov w2, w12
re_parse_atom.cdr_ok:
    call re_cls_set_range
    b re_parse_atom.cls_loop

re_parse_atom.cls_single:
    mov x0, x22
    mov w1, w3
    call re_cls_set_bit
    b re_parse_atom.cls_loop

re_parse_atom.cls_close:
    ldr w14, [x19, #12]    // inc dword [rbx + RC_POS]  ; consume ']'
    add w14, w14, #1
    str w14, [x19, #12]
// Apply case-insensitive mirroring if REGEX_FLAG_I is set
    ldr w14, [x19, #16]    // test dword [rbx + RC_FLAGS], REGEX_FLAG_I
    tst w14, #0x1
    b.eq re_parse_atom.cls_chk_neg
    mov w3, #65
re_parse_atom.ci_l:
    cmp w3, #90
    b.hi re_parse_atom.cls_chk_neg
// Mirror uppercase (ecx) and lowercase (ecx+32) bits in bitmap
    str x3, [x28, #-8]!
    mov w2, w3
    lsr w2, w2, #3
    mov w4, w3
    and w4, w4, #0x7
    mov w5, #1
    str x3, [x28, #-8]!
    mov w3, w4
    lsl w5, w5, w3
    ldr x3, [x28], #8
    ldrb w14, [x22, x2]
    and w12, w14, w5
    tst w12, #0xff
    cset w12, ne
    bfi x9, x12, #0, #8
    add w8, w3, #32
    mov w2, w8
    lsr w2, w2, #3
    mov w4, w8
    and w4, w4, #0x7
    mov w10, #1
    str x3, [x28, #-8]!
    mov w3, w4
    lsl w10, w10, w3
    ldr x3, [x28], #8
    ldrb w14, [x22, x2]
    and w12, w14, w10
    tst w12, #0xff
    cset w12, ne
    bfi x4, x12, #0, #8
    orr w14, w9, w4
    bfi x9, x14, #0, #8
    tst w14, #0xff
    b.eq re_parse_atom.ci_n
// Set both upper and lower
    mov w0, w3
    lsr w0, w0, #3
    ldrb w14, [x22, x0]
    orr w14, w14, w5
    strb w14, [x22, x0]
    ldrb w14, [x22, x2]
    orr w14, w14, w10
    strb w14, [x22, x2]
re_parse_atom.ci_n:
    ldr x3, [x28], #8
    add w3, w3, #1
    b re_parse_atom.ci_l

re_parse_atom.cls_chk_neg:
    cbz w23, re_parse_atom.cls_emit
    ldr x14, [x22]
    mvn x14, x14
    str x14, [x22]
    ldr x14, [x22, #8]
    mvn x14, x14
    str x14, [x22, #8]
    ldr x14, [x22, #16]
    mvn x14, x14
    str x14, [x22, #16]
    ldr x14, [x22, #24]
    mvn x14, x14
    str x14, [x22, #24]
re_parse_atom.cls_emit:
    mov w14, #3    // mov al, ROP_CLASS
    bfi x8, x14, #0, #8
    bfi x2, x21, #0, #16
    mov w3, #0
    call re_emit
    b re_parse_atom.done

re_parse_atom.cls_err:
    mov w14, #1    // mov dword [rbx + RC_ERR], 1
    str w14, [x19, #20]

re_parse_atom.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// Internal: re_compile(rbx=ctx, rdi=pat, esi=pat_len, edx=flags_mask) -> eax (1 ok, 0 err)
// ============================================================================
re_compile:
    str x0, [x19]    // mov [rbx + RC_PAT], rdi
    str w1, [x19, #8]    // mov [rbx + RC_PAT_LEN], esi
    str wzr, [x19, #12]    // mov dword [rbx + RC_POS], 0
    str w2, [x19, #16]    // mov [rbx + RC_FLAGS], edx
    str wzr, [x19, #20]    // mov dword [rbx + RC_ERR], 0
    str wzr, [x19, #24]    // mov dword [rbx + RC_INSN_CNT], 0
    str wzr, [x19, #28]    // mov dword [rbx + RC_CLS_CNT], 0
    mov w14, #1    // mov dword [rbx + RC_GRP_CNT], 1
    str w14, [x19, #32]

// Group 0 start
    mov w14, #8    // mov al, ROP_SAVE
    bfi x8, x14, #0, #8
    mov w2, #0
    mov w3, #0
    call re_emit

    call re_parse_alt
    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_compile.fail

// Group 0 end + MATCH
    mov w14, #8    // mov al, ROP_SAVE
    bfi x8, x14, #0, #8
    mov w14, #1
    bfi x2, x14, #0, #16
    mov w3, #0
    call re_emit
    mov w14, #9    // mov al, ROP_MATCH
    bfi x8, x14, #0, #8
    mov w2, #0
    mov w3, #0
    call re_emit

    // cmp dword [rbx + RC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, re_compile.fail
    mov w8, #1
    return
re_compile.fail:
    mov w8, #0
    return

// ============================================================================
// Internal: re_exec_at(rbx=ctx, edi=start_sp) -> eax (1 match, 0 no match)
// Runs compiled NFA bytecode with explicit backtracking stack & step budget.
// ============================================================================
re_exec_at:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!

// Initialize captures to -1
    mov w3, #0
re_exec_at.init_c:
    cmp w3, #16    // cmp ecx, RE_CAP_SLOTS
    b.hs re_exec_at.start
    mov w14, #-1    // mov dword [rbx + RC_CAPS + rcx*4], -1
    add x16, x19, x3, lsl #2
    str w14, [x16, #64]
    add w3, w3, #1
    b re_exec_at.init_c

re_exec_at.start:
    mov w21, #0    // pc = 0
    mov w22, w0    // sp = start_sp
    ldr x23, [x19, #40]    // mov r14, [rbx + RC_STR]  ; str_ptr
    ldr w24, [x19, #48]    // mov r15d, [rbx + RC_STR_LEN]  ; str_len
    str wzr, [x19, #52]    // mov dword [rbx + RC_BT_SP], 0
    movz w20, #0x86a0    // mov ebp, RE_STEP_BUDGET  ; wait: don't clobber rbp! Use stack local or r11d?
    movk w20, #0x1, lsl #16
// Wait: keep rbp untouched! We can store steps in [rsp-8] or push/pop a local.
// Let's save rbp and use ebp as step counter!
    str x20, [x28, #-8]!
    movz w20, #0x86a0    // mov ebp, RE_STEP_BUDGET
    movk w20, #0x1, lsl #16

re_exec_at.step:
    subs w20, w20, #1
    b.eq re_exec_at.no_match
    ldr w15, [x19, #24]    // cmp r12d, [rbx + RC_INSN_CNT]
    cmp w21, w15
    b.hs re_exec_at.backtrack

    add x16, x19, x21, lsl #3    // movzx eax, byte [rbx + RC_INSNS + r12*8 + 0]
    ldrb w8, [x16, #128]
    and w14, w8, #0xff    // cmp al, ROP_CHAR
    cmp w14, #1
    b.eq re_exec_at.op_char
    and w14, w8, #0xff    // cmp al, ROP_ANY
    cmp w14, #2
    b.eq re_exec_at.op_any
    and w14, w8, #0xff    // cmp al, ROP_CLASS
    cmp w14, #3
    b.eq re_exec_at.op_class
    and w14, w8, #0xff    // cmp al, ROP_BOL
    cmp w14, #4
    b.eq re_exec_at.op_bol
    and w14, w8, #0xff    // cmp al, ROP_EOL
    cmp w14, #5
    b.eq re_exec_at.op_eol
    and w14, w8, #0xff    // cmp al, ROP_JMP
    cmp w14, #6
    b.eq re_exec_at.op_jmp
    and w14, w8, #0xff    // cmp al, ROP_SPLIT
    cmp w14, #7
    b.eq re_exec_at.op_split
    and w14, w8, #0xff    // cmp al, ROP_SAVE
    cmp w14, #8
    b.eq re_exec_at.op_save
    and w14, w8, #0xff    // cmp al, ROP_MATCH
    cmp w14, #9
    b.eq re_exec_at.matched
    b re_exec_at.backtrack

re_exec_at.op_char:
    cmp w22, w24
    b.hs re_exec_at.backtrack
    ldrb w3, [x23, x22]
    add x16, x19, x21, lsl #3    // movzx edx, word [rbx + RC_INSNS + r12*8 + 2]
    ldrh w2, [x16, #130]
    and w14, w3, #0xff
    and w15, w2, #0xff
    cmp w14, w15
    b.eq re_exec_at.char_ok
    ldr w14, [x19, #16]    // test dword [rbx + RC_FLAGS], REGEX_FLAG_I
    tst w14, #0x1
    b.eq re_exec_at.backtrack
// Case-insensitive ASCII compare
    mov w8, w3
    and w14, w8, #0xff
    cmp w14, #65
    b.lo re_exec_at.ci_c2
    and w14, w8, #0xff
    cmp w14, #90
    b.hi re_exec_at.ci_c2
    add w14, w8, #32
    bfi x8, x14, #0, #8
re_exec_at.ci_c2:
    mov w4, w2
    and w14, w4, #0xff
    cmp w14, #65
    b.lo re_exec_at.ci_cmp
    and w14, w4, #0xff
    cmp w14, #90
    b.hi re_exec_at.ci_cmp
    add w14, w4, #32
    bfi x4, x14, #0, #8
re_exec_at.ci_cmp:
    and w14, w8, #0xff
    and w15, w4, #0xff
    cmp w14, w15
    b.ne re_exec_at.backtrack
re_exec_at.char_ok:
    add w22, w22, #1
    add w21, w21, #1
    b re_exec_at.step

re_exec_at.op_any:
    cmp w22, w24
    b.hs re_exec_at.backtrack
    ldrb w3, [x23, x22]
    and w14, w3, #0xff
    cmp w14, #10
    b.eq re_exec_at.backtrack
    and w14, w3, #0xff
    cmp w14, #13
    b.eq re_exec_at.backtrack
    add w22, w22, #1
    add w21, w21, #1
    b re_exec_at.step

re_exec_at.op_class:
    cmp w22, w24
    b.hs re_exec_at.backtrack
    ldrb w3, [x23, x22]
    add x16, x19, x21, lsl #3    // movzx edx, word [rbx + RC_INSNS + r12*8 + 2]
    ldrh w2, [x16, #130]
    lsl w2, w2, #5
    add x4, x19, x2    // lea r8, [rbx + RC_CLASSES + rdx]
    add x4, x4, #2176
    mov w8, w3
    lsr w8, w8, #3
    and w3, w3, #0x7
    mov w5, #1
    lsl w5, w5, w3
    ldrb w14, [x4, x8]
    and w12, w14, w5
    tst w12, #0xff
    b.eq re_exec_at.backtrack
    add w22, w22, #1
    add w21, w21, #1
    b re_exec_at.step

re_exec_at.op_bol:
    cbnz w22, re_exec_at.backtrack
    add w21, w21, #1
    b re_exec_at.step

re_exec_at.op_eol:
    cmp w22, w24
    b.ne re_exec_at.backtrack
    add w21, w21, #1
    b re_exec_at.step

re_exec_at.op_jmp:
    add x16, x19, x21, lsl #3    // movzx r12d, word [rbx + RC_INSNS + r12*8 + 2]
    ldrh w21, [x16, #130]
    b re_exec_at.step

re_exec_at.op_save:
    add x16, x19, x21, lsl #3    // movzx eax, word [rbx + RC_INSNS + r12*8 + 2]
    ldrh w8, [x16, #130]
    cmp w8, #16    // cmp eax, RE_CAP_SLOTS
    b.hs re_exec_at.save_skip
    add x16, x19, x8, lsl #2    // mov [rbx + RC_CAPS + rax*4], r13d
    str w22, [x16, #64]
re_exec_at.save_skip:
    add w21, w21, #1
    b re_exec_at.step

re_exec_at.op_split:
    add x16, x19, x21, lsl #3    // movzx eax, word [rbx + RC_INSNS + r12*8 + 2]  ; primary pc
    ldrh w8, [x16, #130]
    add x16, x19, x21, lsl #3    // movzx edx, word [rbx + RC_INSNS + r12*8 + 4]  ; fallback pc
    ldrh w2, [x16, #132]

// Zero-width backward loop guard: if jumping backwards and top BT entry already
// has (fallback pc == edx && sp == r13d), avoid infinite 0-width repetition.
    cmp w8, w21
    b.hs re_exec_at.push_bt
    ldr w3, [x19, #52]    // mov ecx, [rbx + RC_BT_SP]
    cbz w3, re_exec_at.push_bt
    sub w3, w3, #1
    mov x13, #72    // imul r8, rcx, BT_SIZE
    mul x4, x3, x13
    add x16, x19, x4    // cmp [rbx + RC_BT + r8 + BT_PC], edx
    ldr w14, [x16, #3200]
    cmp w14, w2
    b.ne re_exec_at.push_bt
    add x16, x19, x4    // cmp [rbx + RC_BT + r8 + BT_SP], r13d
    ldr w14, [x16, #3204]
    cmp w14, w22
    b.ne re_exec_at.push_bt
// Zero-width cycle detected -> take exit branch directly
    mov w21, w2
    b re_exec_at.step

re_exec_at.push_bt:
    ldr w3, [x19, #52]    // mov ecx, [rbx + RC_BT_SP]
    cmp w3, #128    // cmp ecx, RE_BT_MAX
    b.hs re_exec_at.take_primary
    ldr w14, [x19, #52]    // inc dword [rbx + RC_BT_SP]
    add w14, w14, #1
    str w14, [x19, #52]
    mov x13, #72    // imul r8, rcx, BT_SIZE
    mul x4, x3, x13
    add x5, x19, x4    // lea r9, [rbx + RC_BT + r8]
    add x5, x5, #3200
    str w2, [x5]    // mov [r9 + BT_PC], edx
    str w22, [x5, #4]    // mov [r9 + BT_SP], r13d
// Snapshot 64 bytes of capture slots
    mov w9, #0
re_exec_at.snap_c:
    cmp w9, #8
    b.hs re_exec_at.take_primary
    add x16, x19, x9, lsl #3    // mov r11, [rbx + RC_CAPS + r10*8]
    ldr x10, [x16, #64]
    add x16, x5, x9, lsl #3    // mov [r9 + BT_CAPS + r10*8], r11
    str x10, [x16, #8]
    add w9, w9, #1
    b re_exec_at.snap_c
re_exec_at.take_primary:
    mov w21, w8
    b re_exec_at.step

re_exec_at.backtrack:
    ldr w3, [x19, #52]    // mov ecx, [rbx + RC_BT_SP]
    cbz w3, re_exec_at.no_match
    sub w3, w3, #1
    str w3, [x19, #52]    // mov [rbx + RC_BT_SP], ecx
    mov x13, #72    // imul r8, rcx, BT_SIZE
    mul x4, x3, x13
    add x5, x19, x4    // lea r9, [rbx + RC_BT + r8]
    add x5, x5, #3200
    ldr w21, [x5]    // mov r12d, [r9 + BT_PC]
    ldr w22, [x5, #4]    // mov r13d, [r9 + BT_SP]
    mov w9, #0
re_exec_at.rest_c:
    cmp w9, #8
    b.hs re_exec_at.step
    add x16, x5, x9, lsl #3    // mov r11, [r9 + BT_CAPS + r10*8]
    ldr x10, [x16, #8]
    add x16, x19, x9, lsl #3    // mov [rbx + RC_CAPS + r10*8], r11
    str x10, [x16, #64]
    add w9, w9, #1
    b re_exec_at.rest_c

re_exec_at.matched:
    mov w8, #1
    b re_exec_at.ret
re_exec_at.no_match:
    mov w8, #0
re_exec_at.ret:
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// ============================================================================
// Internal: re_search_from(rbx=ctx, edi=from_pos) -> eax (1 found, 0 not found)
// Scans start positions from_pos .. str_len.
// ============================================================================
re_search_from:
    str x21, [x28, #-8]!
    mov w21, w0
re_search_from.loop:
    ldr w15, [x19, #48]    // cmp r12d, [rbx + RC_STR_LEN]
    cmp w21, w15
    b.hi re_search_from.miss
    mov w0, w21
    call re_exec_at
    cbnz w8, re_search_from.hit
    add w21, w21, #1
    b re_search_from.loop
re_search_from.hit:
    mov w8, #1
    ldr x21, [x28], #8
    return
re_search_from.miss:
    mov w8, #0
    ldr x21, [x28], #8
    return

// ============================================================================
// Internal: re_save_last_captures(rbx=ctx)
// ============================================================================
re_save_last_captures:
    ldr w8, [x19, #32]    // mov eax, [rbx + RC_GRP_CNT]
    adrp x16, g_regex_last_grp_cnt
    str w8, [x16, :lo12:g_regex_last_grp_cnt]
    adrp x2, g_regex_last_caps
    add x2, x2, :lo12:g_regex_last_caps
    mov w3, #0
re_save_last_captures.loop:
    cmp w3, #8
    b.hs re_save_last_captures.done
    add x16, x19, x3, lsl #3    // mov rax, [rbx + RC_CAPS + rcx*8]
    ldr x8, [x16, #64]
    str x8, [x2, x3, lsl #3]
    add w3, w3, #1
    b re_save_last_captures.loop
re_save_last_captures.done:
    return

// ============================================================================
// regex_get_captures(rdi=starts_8d, rsi=ends_8d) -> eax (group_count)
// ============================================================================
regex_get_captures:
    adrp x16, g_regex_last_grp_cnt
    ldr w8, [x16, :lo12:g_regex_last_grp_cnt]
    adrp x2, g_regex_last_caps
    add x2, x2, :lo12:g_regex_last_caps
    mov w3, #0
regex_get_captures.loop:
    cmp w3, #8    // cmp ecx, RE_MAX_GROUPS
    b.hs regex_get_captures.done
    add x16, x2, x3, lsl #3
    ldr w4, [x16]
    add x16, x2, x3, lsl #3
    ldr w5, [x16, #4]
    cbz x0, regex_get_captures.no_s
    str w4, [x0, x3, lsl #2]
regex_get_captures.no_s:
    cbz x1, regex_get_captures.no_e
    str w5, [x1, x3, lsl #2]
regex_get_captures.no_e:
    add w3, w3, #1
    b regex_get_captures.loop
regex_get_captures.done:
    return

// ============================================================================
// regex_test(rdi=pat, esi=pat_len, rdx=flags, rcx=str, r8d=str_len) -> eax (1/0)
// ============================================================================
regex_test:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #12288    // sub rsp, RC_SIZE + 8
    sub x28, x28, #136
    mov x19, x28

    mov x21, x0    // pat
    mov w22, w1    // pat_len
    mov x23, x3    // str
    mov w24, w4    // str_len

    cbz x21, regex_test.ret0
    cbz x23, regex_test.ret0

    mov x0, x2
    call re_parse_flags
    mov w2, w8

    mov x0, x21
    mov w1, w22
    call re_compile
    cbz w8, regex_test.ret0

    str x23, [x19, #40]    // mov [rbx + RC_STR], r14
    str w24, [x19, #48]    // mov [rbx + RC_STR_LEN], r15d
    mov w0, #0
    call re_search_from
    cbz w8, regex_test.ret0
    call re_save_last_captures
    mov w8, #1
    b regex_test.done
regex_test.ret0:
    mov w8, #0
regex_test.done:
    add x28, x28, #12288    // add rsp, RC_SIZE + 8
    add x28, x28, #136
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// regex_find(rdi=pat, esi=pat_len, rdx=flags, rcx=str, r8d=str_len,
//            r9=match_start_out, [rsp+8]=match_end_out) -> eax (1 if found)
// ============================================================================
regex_find:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #12288    // sub rsp, RC_SIZE + 24
    sub x28, x28, #152
    mov x19, x28
    str x5, [x19, #12416]    // mov [rbx + RC_SIZE + 0], r9  ; match_start_out
    ldr x8, [x20, #16]    // caller [rsp+8] = match_end_out
    str x8, [x19, #12424]    // mov [rbx + RC_SIZE + 8], rax

    mov x21, x0
    mov w22, w1
    mov x23, x3
    mov w24, w4

    cbz x21, regex_find.ret0
    cbz x23, regex_find.ret0

    mov x0, x2
    call re_parse_flags
    mov w2, w8

    mov x0, x21
    mov w1, w22
    call re_compile
    cbz w8, regex_find.ret0

    str x23, [x19, #40]    // mov [rbx + RC_STR], r14
    str w24, [x19, #48]    // mov [rbx + RC_STR_LEN], r15d
    mov w0, #0
    call re_search_from
    cbz w8, regex_find.ret0

    call re_save_last_captures
    ldr x4, [x19, #12416]    // mov r8, [rbx + RC_SIZE + 0]
    cbz x4, regex_find.no_st
    ldr w8, [x19, #64]    // mov eax, [rbx + RC_CAPS + 0]
    str w8, [x4]
regex_find.no_st:
    ldr x4, [x19, #12424]    // mov r8, [rbx + RC_SIZE + 8]
    cbz x4, regex_find.ret1
    ldr w8, [x19, #68]    // mov eax, [rbx + RC_CAPS + 4]
    str w8, [x4]
regex_find.ret1:
    mov w8, #1
    b regex_find.done
regex_find.ret0:
    mov w8, #0
regex_find.done:
    add x28, x28, #12288    // add rsp, RC_SIZE + 24
    add x28, x28, #152
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// regex_replace(rdi=pat, esi=pat_len, rdx=flags, rcx=str, r8d=str_len,
//               r9=repl_ptr, [rsp+8]=repl_len, [rsp+16]=out_buf, [rsp+24]=out_cap) -> rax=out_len
// Supports $& (full match), $1..$7 (capture groups), $$ (literal '$'), and 'g' flag.
// ============================================================================
regex_replace:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Locals above RC_SIZE:
//   +0: repl_ptr, +8: repl_len, +16: out_buf, +24: out_cap, +32: out_pos
//   +40: copy_pos (dword), +44: search_pos (dword)
    sub x28, x28, #12288    // sub rsp, RC_SIZE + 56
    sub x28, x28, #184
    mov x19, x28

    str x5, [x19, #12416]    // mov [rbx + RC_SIZE + 0], r9  ; repl_ptr
    ldr x8, [x20, #16]    // repl_len
    str x8, [x19, #12424]    // mov [rbx + RC_SIZE + 8], rax
    ldr x8, [x20, #24]    // out_buf
    str x8, [x19, #12432]    // mov [rbx + RC_SIZE + 16], rax
    ldr x8, [x20, #32]    // out_cap
    str x8, [x19, #12440]    // mov [rbx + RC_SIZE + 24], rax
    str xzr, [x19, #12448]    // mov qword [rbx + RC_SIZE + 32], 0  ; out_pos = 0
    str wzr, [x19, #12456]    // mov dword [rbx + RC_SIZE + 40], 0  ; copy_pos = 0
    str wzr, [x19, #12460]    // mov dword [rbx + RC_SIZE + 44], 0  ; search_pos = 0

    mov x21, x0    // pat
    mov w22, w1    // pat_len
    mov x23, x3    // str
    mov w24, w4    // str_len

    cbz x23, regex_replace.ret_zero
    // cmp qword [rbx + RC_SIZE + 16], 0
    ldr x14, [x19, #12432]
    cbz x14, regex_replace.ret_zero
    // cmp qword [rbx + RC_SIZE + 24], 0
    ldr x14, [x19, #12440]
    cbz x14, regex_replace.ret_zero

    cbz x21, regex_replace.copy_tail

    mov x0, x2
    call re_parse_flags
    mov w2, w8

    mov x0, x21
    mov w1, w22
    call re_compile
    cbz w8, regex_replace.copy_tail

    str x23, [x19, #40]    // mov [rbx + RC_STR], r14
    str w24, [x19, #48]    // mov [rbx + RC_STR_LEN], r15d

regex_replace.rep_loop:
    ldr w0, [x19, #12460]    // mov edi, [rbx + RC_SIZE + 44]  ; search_pos
    call re_search_from
    cbz w8, regex_replace.copy_tail

    ldr w21, [x19, #64]    // mov r12d, [rbx + RC_CAPS + 0]  ; match_start
    ldr w22, [x19, #68]    // mov r13d, [rbx + RC_CAPS + 4]  ; match_end

// Copy unmatched prefix str[copy_pos .. match_start]
    ldr w8, [x19, #12456]    // mov eax, [rbx + RC_SIZE + 40]
    cmp w21, w8
    b.ls regex_replace.emit_repl
    mov w3, w21
    sub w3, w3, w8
    add x1, x23, x8
    call regex_replace.append_slice

regex_replace.emit_repl:
// Copy replacement string, expanding $&, $1..$7, $$
    ldr x1, [x19, #12416]    // mov rsi, [rbx + RC_SIZE + 0]
    ldr x3, [x19, #12424]    // mov rcx, [rbx + RC_SIZE + 8]
    cbz x1, regex_replace.after_repl
    mov w4, #0
regex_replace.rl_loop:
    cmp x4, x3
    b.hs regex_replace.after_repl
    ldrb w8, [x1, x4]
    and w14, w8, #0xff
    cmp w14, #36
    b.ne regex_replace.rl_lit
    add x5, x4, #1
    cmp x5, x3
    b.hs regex_replace.rl_lit
    ldrb w2, [x1, x5]
    and w14, w2, #0xff
    cmp w14, #36
    b.eq regex_replace.rl_dollar
    and w14, w2, #0xff
    cmp w14, #38
    b.eq regex_replace.rl_grp0
    and w14, w2, #0xff
    cmp w14, #49
    b.lo regex_replace.rl_lit
    and w14, w2, #0xff
    cmp w14, #55
    b.hi regex_replace.rl_lit
    sub w2, w2, #48
    b regex_replace.rl_grp
regex_replace.rl_grp0:
    mov w2, #0
regex_replace.rl_grp:
    ldr w15, [x19, #32]    // cmp edx, [rbx + RC_GRP_CNT]
    cmp w2, w15
    b.hs regex_replace.rl_skip2
    add x16, x19, x2, lsl #3    // mov r10d, [rbx + RC_CAPS + rdx*8 + 0]
    ldr w9, [x16, #64]
    add x16, x19, x2, lsl #3    // mov r11d, [rbx + RC_CAPS + rdx*8 + 4]
    ldr w10, [x16, #68]
    cmp w9, #0
    b.mi regex_replace.rl_skip2
    cmp w10, w9
    b.ls regex_replace.rl_skip2
    stp x3, x1, [x28, #-16]!
    str x4, [x28, #-8]!
    add x1, x23, x9
    mov w3, w10
    sub w3, w3, w9
    call regex_replace.append_slice
    ldp x4, x3, [x28], #16
    ldr x1, [x28], #8
regex_replace.rl_skip2:
    add x4, x4, #2
    b regex_replace.rl_loop
regex_replace.rl_dollar:
    mov w14, #36
    bfi x8, x14, #0, #8
    call regex_replace.append_byte
    add x4, x4, #2
    b regex_replace.rl_loop
regex_replace.rl_lit:
    call regex_replace.append_byte
    add x4, x4, #1
    b regex_replace.rl_loop

regex_replace.after_repl:
    str w22, [x19, #12456]    // mov [rbx + RC_SIZE + 40], r13d  ; copy_pos = match_end

// If not global ('g'), stop after first replacement
    ldr w14, [x19, #16]    // test dword [rbx + RC_FLAGS], REGEX_FLAG_G
    tst w14, #0x2
    b.eq regex_replace.copy_tail

// Advance search_pos (handle empty match without infinite loop)
    cmp w22, w21
    b.hi regex_replace.adv_normal
    cmp w22, w24
    b.hs regex_replace.copy_tail
    ldrb w8, [x23, x22]
    call regex_replace.append_byte
    add w22, w22, #1
    str w22, [x19, #12456]    // mov [rbx + RC_SIZE + 40], r13d
regex_replace.adv_normal:
    str w22, [x19, #12460]    // mov [rbx + RC_SIZE + 44], r13d
    b regex_replace.rep_loop

regex_replace.copy_tail:
    ldr w8, [x19, #12456]    // mov eax, [rbx + RC_SIZE + 40]
    cmp w8, w24
    b.hs regex_replace.finish
    mov w3, w24
    sub w3, w3, w8
    add x1, x23, x8
    call regex_replace.append_slice

regex_replace.finish:
    ldr x8, [x19, #12448]    // mov rax, [rbx + RC_SIZE + 32]  ; out_pos
    ldr x0, [x19, #12432]    // mov rdi, [rbx + RC_SIZE + 16]
    ldr x3, [x19, #12440]    // mov rcx, [rbx + RC_SIZE + 24]
    cmp x8, x3
    b.hs regex_replace.done
    strb wzr, [x0, x8]
    b regex_replace.done

regex_replace.ret_zero:
    mov w8, #0
regex_replace.done:
    add x28, x28, #12288    // add rsp, RC_SIZE + 56
    add x28, x28, #184
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Local helper: .append_byte(al=byte, rbx=ctx)
regex_replace.append_byte:
    ldr x2, [x19, #12448]    // mov rdx, [rbx + RC_SIZE + 32]
    ldr x5, [x19, #12440]    // mov r9, [rbx + RC_SIZE + 24]
    sub x5, x5, #1    // reserve 1 byte for NUL terminator if cap > 0
    cmp x2, x5
    b.hs regex_replace.ab_done
    ldr x0, [x19, #12432]    // mov rdi, [rbx + RC_SIZE + 16]
    strb w8, [x0, x2]
    add x2, x2, #1
    str x2, [x19, #12448]    // mov [rbx + RC_SIZE + 32], rdx
regex_replace.ab_done:
    return

// Local helper: .append_slice(rsi=src, ecx=len, rbx=ctx)
regex_replace.append_slice:
    ldr x2, [x19, #12448]    // mov rdx, [rbx + RC_SIZE + 32]
    ldr x5, [x19, #12440]    // mov r9, [rbx + RC_SIZE + 24]
    cbz x5, regex_replace.as_done
    sub x5, x5, #1    // leave space for NUL
    ldr x0, [x19, #12432]    // mov rdi, [rbx + RC_SIZE + 16]
regex_replace.as_l:
    cbz w3, regex_replace.as_st
    cmp x2, x5
    b.hs regex_replace.as_st
    ldrb w14, [x1]
    bfi x8, x14, #0, #8
    strb w8, [x0, x2]
    add x1, x1, #1
    add x2, x2, #1
    sub w3, w3, #1
    b regex_replace.as_l
regex_replace.as_st:
    str x2, [x19, #12448]    // mov [rbx + RC_SIZE + 32], rdx
regex_replace.as_done:
    return
