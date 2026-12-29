// Translated from src/js/modules.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/js/modules.asm - Pure x86-64 ES Modules (<script type="module">) Loader & Resolver
// Zero C, zero libc, zero external libraries.
//
// Supports:
//   - <script type="module"> inline and external src="..."
//   - import x from '...'
//   - import { a, b as c } from '...'
//   - import x, { a, b as c } from '...'
//   - import * as ns from '...'
//   - import './side-effect.js'
//   - export default expr / function / class
//   - export const / let / var / function / class
//   - export { a, b as c } and re-exports export { ... } from '...' / export * from '...'
//   - URL resolution via url_resolve + http_fetch with per-document module cache

// JsVal definitions (must match src/js/vm.asm)

// Module cache entry (320 bytes, max 64 modules)

// Local frame for js_run_module

.section .rodata, "a", %progbits
.balign 4

s_kw_import:
    .ascii "import"
    .byte 0
s_kw_export:
    .ascii "export"
    .byte 0
s_kw_from:
    .ascii "from"
    .byte 0
s_kw_as:
    .ascii "as"
    .byte 0
s_kw_default:
    .ascii "default"
    .byte 0
s_kw_function:
    .ascii "function"
    .byte 0
s_kw_class:
    .ascii "class"
    .byte 0
s_kw_const:
    .ascii "const"
    .byte 0
s_kw_let:
    .ascii "let"
    .byte 0
s_kw_var:
    .ascii "var"
    .byte 0
s_kw_async:
    .ascii "async"
    .byte 0

s_mod_hdr:
    .ascii "(function(__mod_exp){"
    .byte 10
s_mod_ftr:
    .byte 10
    .ascii "})(__mod_cur_exp);"
    .byte 10

s_mod_cur_exp:
    .ascii "__mod_cur_exp"
    .byte 0
s_mod_imp_pfx:
    .ascii "__mod_imp_"
    .byte 0
s_exp_def_pfx:
    .ascii "__mod_exp[\042default\042]=("
    .byte 0
s_exp_def_sfx:
    .ascii ");"
    .byte 10, 0
s_exp_set1:
    .ascii "__mod_exp[\042"
    .byte 0
s_exp_set2:
    .ascii "\042]="
    .byte 0
s_const_pfx:
    .ascii "const "
    .byte 0
s_eq_sp:
    .byte 0x3d, 0
s_lbr_q:
    .ascii "[\042"
    .byte 0
s_q_rbr_sc:
    .ascii "\042];"
    .byte 10, 0
s_obj_ass1:
    .ascii "Object.assign(__mod_exp,"
    .byte 0
s_obj_ass2:
    .ascii ");"
    .byte 10, 0
s_semi_nl:
    .byte 0x3b, 10, 0
s_default_str:
    .ascii "default"
    .byte 0

.section .bss, "aw", %nobits
.balign 16
.balign 16
g_mod_cache:
    .skip 20480
g_mod_imp_counter:
    .skip 4

.section .text, "ax", %progbits
.balign 16

.global js_run_module
.global js_module_reset

// ============================================================================
// js_module_reset(rdi=doc_ptr)
// Clears cached ES modules belonging to doc_ptr (or all if rdi == 0).
// ============================================================================
js_module_reset:
    mov w3, #0
    adrp x8, g_mod_cache
    add x8, x8, :lo12:g_mod_cache
js_module_reset.loop:
    cmp w3, #64    // cmp ecx, MC_MAX
    b.hs js_module_reset.done
    mov x13, #320    // imul rdx, rcx, MC_SIZE
    mul x2, x3, x13
    // cmp dword [rax + rdx + MC_ACTIVE], 0
    ldr w14, [x8, x2]
    cbz w14, js_module_reset.next
    cbz x0, js_module_reset.clr
    add x16, x8, x2    // cmp [rax + rdx + MC_DOC_PTR], rdi
    ldr x14, [x16, #8]
    cmp x14, x0
    b.ne js_module_reset.next
js_module_reset.clr:
    str wzr, [x8, x2]    // mov dword [rax + rdx + MC_ACTIVE], 0
    mov w14, #-1    // mov dword [rax + rdx + MC_OBJ_ID], -1
    add x16, x8, x2
    str w14, [x16, #4]
    add x16, x8, x2    // mov qword [rax + rdx + MC_DOC_PTR], 0
    str xzr, [x16, #8]
js_module_reset.next:
    add w3, w3, #1
    b js_module_reset.loop
js_module_reset.done:
    return

// ============================================================================
// Internal: mod_cache_find(rdi=doc, rsi=url, rdx=url_len) -> eax = exports HOBJ id or -1
// ============================================================================
mod_cache_find:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, #0
mod_cache_find.loop:
    cmp w23, #64    // cmp r14d, MC_MAX
    b.hs mod_cache_find.miss
    adrp x8, g_mod_cache
    add x8, x8, :lo12:g_mod_cache
    mov x13, #320    // imul rcx, r14, MC_SIZE
    mul x3, x23, x13
    add x3, x8, x3
    // cmp dword [rcx + MC_ACTIVE], 0
    ldr w14, [x3]
    cbz w14, mod_cache_find.next
    ldr x14, [x3, #8]    // cmp [rcx + MC_DOC_PTR], rbx
    cmp x14, x19
    b.ne mod_cache_find.next
    ldr w14, [x3, #16]    // cmp [rcx + MC_URL_LEN], r13d
    cmp w14, w22
    b.ne mod_cache_find.next
    str x3, [x28, #-8]!
    add x0, x3, #24    // lea rdi, [rcx + MC_URL]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldr x3, [x28], #8
    cbnz w8, mod_cache_find.hit
mod_cache_find.next:
    add w23, w23, #1
    b mod_cache_find.loop
mod_cache_find.hit:
    ldr w8, [x3, #4]    // mov eax, [rcx + MC_OBJ_ID]
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
mod_cache_find.miss:
    mov w8, #-1
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: mod_cache_put(rdi=doc, rsi=url, rdx=url_len, ecx=obj_id)
// ============================================================================
mod_cache_put:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, w3
    cmp x22, #295
    b.ls mod_cache_put.len_ok
    mov w22, #295
mod_cache_put.len_ok:
    mov w3, #0
    adrp x4, g_mod_cache
    add x4, x4, :lo12:g_mod_cache
mod_cache_put.loop:
    cmp w3, #64    // cmp ecx, MC_MAX
    b.hs mod_cache_put.done
    mov x13, #320    // imul rax, rcx, MC_SIZE
    mul x8, x3, x13
    // cmp dword [r8 + rax + MC_ACTIVE], 0
    ldr w14, [x4, x8]
    cbz w14, mod_cache_put.claim
    add w3, w3, #1
    b mod_cache_put.loop
mod_cache_put.claim:
    add x4, x4, x8
    mov w14, #1    // mov dword [r8 + MC_ACTIVE], 1
    str w14, [x4]
    str w23, [x4, #4]    // mov [r8 + MC_OBJ_ID], r14d
    str x19, [x4, #8]    // mov [r8 + MC_DOC_PTR], rbx
    str w22, [x4, #16]    // mov [r8 + MC_URL_LEN], r13d
    str x4, [x28, #-8]!
    add x0, x4, #24    // lea rdi, [r8 + MC_URL]
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr x4, [x28], #8
    add x16, x4, x22    // mov byte [r8 + MC_URL + r13], 0
    strb wzr, [x16, #24]
mod_cache_put.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal Output Buffer Emitters (r15 = MF frame ptr)
// ============================================================================
// mod_emit_bytes(r15=mf, rdi=ptr, rsi=len)
mod_emit_bytes:
    ldr x3, [x24, #56]    // mov rcx, [r15 + MF_OUT_POS]
    add x8, x3, x1
    mov x13, #0x3fff0    // cmp rax, MOD_OUT_CAP - 16
    cmp x8, x13
    b.hs mod_emit_bytes.skip
    stp x3, x1, [x28, #-16]!
    mov x2, x1
    mov x1, x0
    ldr x0, [x24, #48]    // mov rdi, [r15 + MF_OUT_BUF]
    add x0, x0, x3
    call mem_copy
    ldp x3, x1, [x28], #16
    add x3, x3, x1
    str x3, [x24, #56]    // mov [r15 + MF_OUT_POS], rcx
mod_emit_bytes.skip:
    return

// mod_emit_cstr(r15=mf, rdi=cstr)
mod_emit_cstr:
    str x0, [x28, #-8]!
    call str_len
    ldr x0, [x28], #8
    mov x1, x8
    b mod_emit_bytes

// mod_emit_byte(r15=mf, al=ch)
mod_emit_byte:
    ldr x3, [x24, #56]    // mov rcx, [r15 + MF_OUT_POS]
    mov x13, #0x3fff0    // cmp rcx, MOD_OUT_CAP - 16
    cmp x3, x13
    b.hs mod_emit_byte.skip
    ldr x2, [x24, #48]    // mov rdx, [r15 + MF_OUT_BUF]
    strb w8, [x2, x3]
    add x3, x3, #1
    str x3, [x24, #56]    // mov [r15 + MF_OUT_POS], rcx
mod_emit_byte.skip:
    return

// ============================================================================
// Internal Source Scanning Helpers (r15 = MF frame ptr)
// ============================================================================
mod_is_id_ch:
    and w14, w8, #0xff
    cmp w14, #97
    b.lo mod_is_id_ch.c1
    and w14, w8, #0xff
    cmp w14, #122
    b.ls mod_is_id_ch.yes
mod_is_id_ch.c1:
    and w14, w8, #0xff
    cmp w14, #65
    b.lo mod_is_id_ch.c2
    and w14, w8, #0xff
    cmp w14, #90
    b.ls mod_is_id_ch.yes
mod_is_id_ch.c2:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo mod_is_id_ch.c3
    and w14, w8, #0xff
    cmp w14, #57
    b.ls mod_is_id_ch.yes
mod_is_id_ch.c3:
    and w14, w8, #0xff
    cmp w14, #95
    b.eq mod_is_id_ch.yes
    and w14, w8, #0xff
    cmp w14, #36
    b.eq mod_is_id_ch.yes
    mov w8, #0
    return
mod_is_id_ch.yes:
    mov w8, #1
    return

// mod_skip_ws(r15=mf) - skips spaces, tabs, CR, LF, // and /* comments
mod_skip_ws:
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
mod_skip_ws.l:
    cmp x9, x5
    b.hs mod_skip_ws.d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls mod_skip_ws.inc
    and w14, w8, #0xff
    cmp w14, #47
    b.ne mod_skip_ws.d
    add x3, x9, #1
    cmp x3, x5
    b.hs mod_skip_ws.d
    ldrb w14, [x4, x3]
    cmp w14, #47
    b.eq mod_skip_ws.lcmt
    ldrb w14, [x4, x3]
    cmp w14, #42
    b.eq mod_skip_ws.bcmt
    b mod_skip_ws.d
mod_skip_ws.lcmt:
    add x9, x9, #2
mod_skip_ws.lcl:
    cmp x9, x5
    b.hs mod_skip_ws.d
    ldrb w14, [x4, x9]
    cmp w14, #10
    b.eq mod_skip_ws.inc
    add x9, x9, #1
    b mod_skip_ws.lcl
mod_skip_ws.bcmt:
    add x9, x9, #2
mod_skip_ws.bcl:
    add x3, x9, #1
    cmp x3, x5
    b.hs mod_skip_ws.d
    ldrb w14, [x4, x9]
    cmp w14, #42
    b.ne mod_skip_ws.bci
    ldrb w14, [x4, x3]
    cmp w14, #47
    b.ne mod_skip_ws.bci
    add x9, x9, #2
    b mod_skip_ws.l
mod_skip_ws.bci:
    add x9, x9, #1
    b mod_skip_ws.bcl
mod_skip_ws.inc:
    add x9, x9, #1
    b mod_skip_ws.l
mod_skip_ws.d:
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    return

// mod_match_kw(r15=mf, rdi=kw_ptr, rsi=kw_len) -> eax = 1 if matched (and advances MF_POS), 0 else
mod_match_kw:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    add x8, x9, x21
    cmp x8, x5
    b.hi mod_match_kw.no
// Check boundary after keyword
    cmp x8, x5
    b.eq mod_match_kw.cmp_txt
    ldrb w8, [x4, x8]
    call mod_is_id_ch
    cbnz w8, mod_match_kw.no
mod_match_kw.cmp_txt:
    add x0, x4, x9
    mov x1, x21
    mov x2, x19
    mov x3, x21
    call str_eq
    cbz w8, mod_match_kw.no
    ldr x14, [x24, #72]    // add [r15 + MF_POS], r12
    add x14, x14, x21
    str x14, [x24, #72]
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
mod_match_kw.no:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// mod_read_ident(r15=mf) -> rax=ptr, rdx=len (0 if none)
mod_read_ident:
    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    mov x10, x9
    cmp x9, x5
    b.hs mod_read_ident.empty
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo mod_read_ident.chk
    and w14, w8, #0xff
    cmp w14, #57
    b.ls mod_read_ident.empty
mod_read_ident.chk:
    call mod_is_id_ch
    cbz w8, mod_read_ident.empty
mod_read_ident.l:
    add x9, x9, #1
    cmp x9, x5
    b.hs mod_read_ident.done
    ldrb w8, [x4, x9]
    call mod_is_id_ch
    cbnz w8, mod_read_ident.l
mod_read_ident.done:
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    add x8, x4, x10
    mov x2, x9
    sub x2, x2, x10
    return
mod_read_ident.empty:
    mov w8, #0
    mov w2, #0
    return

// mod_read_string(r15=mf) -> rax=inner_ptr, rdx=inner_len (0 if not quote)
mod_read_string:
    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    cmp x9, x5
    b.hs mod_read_string.none
    ldrb w3, [x4, x9]
    and w14, w3, #0xff
    cmp w14, #34
    b.eq mod_read_string.ok
    and w14, w3, #0xff
    cmp w14, #39
    b.ne mod_read_string.none
mod_read_string.ok:
    add x9, x9, #1
    mov x10, x9
mod_read_string.l:
    cmp x9, x5
    b.hs mod_read_string.none
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne mod_read_string.chk_q
    add x9, x9, #2
    b mod_read_string.l
mod_read_string.chk_q:
    and w14, w8, #0xff
    and w15, w3, #0xff
    cmp w14, w15
    b.eq mod_read_string.end
    add x9, x9, #1
    b mod_read_string.l
mod_read_string.end:
    add x8, x4, x10
    mov x2, x9
    sub x2, x2, x10
    add x9, x9, #1
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    return
mod_read_string.none:
    mov w8, #0
    mov w2, #0
    return

// mod_skip_balanced_brace(r15=mf) - starting on '{', emits everything through matching '}'
mod_emit_balanced_brace:
    str x19, [x28, #-8]!
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    mov w19, #0
mod_emit_balanced_brace.l:
    cmp x9, x5
    b.hs mod_emit_balanced_brace.d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq mod_emit_balanced_brace.q
    and w14, w8, #0xff
    cmp w14, #39
    b.eq mod_emit_balanced_brace.q
    and w14, w8, #0xff
    cmp w14, #96
    b.eq mod_emit_balanced_brace.q
    and w14, w8, #0xff
    cmp w14, #123
    b.ne mod_emit_balanced_brace.rb
    add w19, w19, #1
    b mod_emit_balanced_brace.em
mod_emit_balanced_brace.rb:
    and w14, w8, #0xff
    cmp w14, #125
    b.ne mod_emit_balanced_brace.em
    sub w19, w19, #1
    b mod_emit_balanced_brace.em_end
mod_emit_balanced_brace.q:
    bfi x10, x8, #0, #8
mod_emit_balanced_brace.ql:
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    call mod_emit_byte
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    add x9, x9, #1
    cmp x9, x5
    b.hs mod_emit_balanced_brace.d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne mod_emit_balanced_brace.qchk
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    call mod_emit_byte
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    add x9, x9, #1
    cmp x9, x5
    b.hs mod_emit_balanced_brace.d
    ldrb w8, [x4, x9]
    b mod_emit_balanced_brace.ql
mod_emit_balanced_brace.qchk:
    and w14, w8, #0xff
    and w15, w10, #0xff
    cmp w14, w15
    b.ne mod_emit_balanced_brace.ql
mod_emit_balanced_brace.em:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    b mod_emit_balanced_brace.l
mod_emit_balanced_brace.em_end:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    cbnz w19, mod_emit_balanced_brace.l
mod_emit_balanced_brace.d:
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: mod_load_dep(r15=mf, rdi=spec_ptr, rsi=spec_len) -> eax = exp_obj_id or -1
// Resolves module specifier against base URL, fetches if not cached, runs module.
// ============================================================================
mod_load_dep:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #2464    // sub rsp, RESP_SIZE + URL_SIZE + 32
    mov x21, x0
    mov x22, x1
// Strip leading "./" so url_resolve resolves "./math.js" -> "/math.js"
mod_load_dep.strip_dotslash:
    cmp x22, #2
    b.lo mod_load_dep.after_strip
    ldrh w14, [x21]
    mov w13, #12078
    cmp w14, w13
    b.ne mod_load_dep.after_strip
    add x21, x21, #2
    sub x22, x22, #2
    b mod_load_dep.strip_dotslash
mod_load_dep.after_strip:

// Resolve spec against MF_BASE_URL (parsed into stack Url) or DOC_BASE_URL_PTR (Url*)
    ldr x0, [x24, #32]    // mov rdi, [r15 + MF_BASE_URL]
    ldr x1, [x24, #40]    // mov rsi, [r15 + MF_BASE_LEN]
    cbz x0, mod_load_dep.use_doc_base
    cbz x1, mod_load_dep.use_doc_base
    add x2, x28, #1360    // lea rdx, [rsp + RESP_SIZE + 16]
    call url_parse
    cmp x8, #0
    b.mi mod_load_dep.use_doc_base
    add x0, x28, #1360    // lea rdi, [rsp + RESP_SIZE + 16]
    b mod_load_dep.have_base
mod_load_dep.use_doc_base:
    ldr x8, [x24]    // mov rax, [r15 + MF_DOC]
    ldr x0, [x8, #112]    // mov rdi, [rax + DOC_BASE_URL_PTR]
    cbz x0, mod_load_dep.raw_url
mod_load_dep.have_base:
    mov x1, x21
    mov x2, x22
    add x3, x24, #128    // lea rcx, [r15 + MF_URL_BUF]
    mov w4, #511
    call url_resolve
    cmp x8, #0
    b.le mod_load_dep.raw_url
    mov x23, x8
    b mod_load_dep.chk_cache
mod_load_dep.raw_url:
    mov x23, x22
    cmp x23, #511
    b.ls mod_load_dep.cp_raw
    mov w23, #511
mod_load_dep.cp_raw:
    add x0, x24, #128    // lea rdi, [r15 + MF_URL_BUF]
    mov x1, x21
    mov x2, x23
    call mem_copy
    add x16, x24, x23    // mov byte [r15 + MF_URL_BUF + r14], 0
    strb wzr, [x16, #128]

mod_load_dep.chk_cache:
    ldr x0, [x24]    // mov rdi, [r15 + MF_DOC]
    add x1, x24, #128    // lea rsi, [r15 + MF_URL_BUF]
    mov x2, x23
    call mod_cache_find
    cmp w8, #0
    b.pl mod_load_dep.ret

// Fetch remote/local module source via http_fetch
    mov x0, x28
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero
    add x0, x24, #128    // lea rdi, [r15 + MF_URL_BUF]
    mov x1, x23
    mov w2, #0    // mov edx, HTTP_GET
    mov w3, #0
    mov w4, #0
    mov x5, x28
    call http_fetch
    cmp x8, #0
    b.mi mod_load_dep.fail
    // cmp qword [rsp + RESP_BODY_PTR], 0
    ldr x14, [x28, #8]
    cbz x14, mod_load_dep.fail_free

// Recursively execute imported module!
    ldr x0, [x24]    // mov rdi, [r15 + MF_DOC]
    ldr x1, [x28, #8]    // mov rsi, [rsp + RESP_BODY_PTR]
    ldr x2, [x28, #16]    // mov rdx, [rsp + RESP_BODY_LEN]
    add x3, x24, #128    // lea rcx, [r15 + MF_URL_BUF]
    mov x4, x23
    call js_run_module
    mov w19, w8
    mov x0, x28
    call http_response_free
    mov w8, w19
    b mod_load_dep.ret

mod_load_dep.fail_free:
    mov x0, x28
    call http_response_free
mod_load_dep.fail:
// Return empty exports object so dependent module doesn't crash hard
    ldr x0, [x24, #8]    // mov rdi, [r15 + MF_VM]
    call vm_hobj_new
mod_load_dep.ret:
    add x28, x28, #2464    // add rsp, RESP_SIZE + URL_SIZE + 32
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: mod_bind_dep_tmp(r15=mf, edi=dep_obj_id) -> rax=name_ptr, rdx=name_len
// Stores dep exports HOBJ into VM global __mod_imp_N
// ============================================================================
mod_bind_dep_tmp:
    stp x21, x19, [x28, #-16]!
    mov w19, w0
    adrp x16, g_mod_imp_counter
    ldr w8, [x16, :lo12:g_mod_imp_counter]
    adrp x16, g_mod_imp_counter
    ldr w14, [x16, :lo12:g_mod_imp_counter]
    add w14, w14, #1
    str w14, [x16, :lo12:g_mod_imp_counter]
    add x0, x24, #640    // lea rdi, [r15 + MF_NAME_BUF]
    adrp x1, s_mod_imp_pfx
    add x1, x1, :lo12:s_mod_imp_pfx
    mov w2, #10
    str x8, [x28, #-8]!
    call mem_copy
    ldr x0, [x28], #8
    add x1, x24, #650    // lea rsi, [r15 + MF_NAME_BUF + 10]
    call i64_to_dec
    add x21, x8, #10
    add x16, x24, x21    // mov byte [r15 + MF_NAME_BUF + r12], 0
    strb wzr, [x16, #640]

    mov w14, #8    // mov dword [r15 + MF_VAL_TMP + VAL_TYPE], JVT_HOBJ
    str w14, [x24, #80]
    str wzr, [x24, #84]    // mov dword [r15 + MF_VAL_TMP + VAL_EXTRA], 0
    str x19, [x24, #88]    // mov [r15 + MF_VAL_TMP + VAL_DATA], rbx
    str xzr, [x24, #96]    // mov qword [r15 + MF_VAL_TMP + VAL_LEN], 0

    ldr x0, [x24, #8]    // mov rdi, [r15 + MF_VM]
    add x1, x24, #640    // lea rsi, [r15 + MF_NAME_BUF]
    mov x2, x21
    add x3, x24, #80    // lea rcx, [r15 + MF_VAL_TMP]
    call vm_set_var

    add x8, x24, #640    // lea rax, [r15 + MF_NAME_BUF]
    mov x2, x21
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: mod_handle_import(r15=mf)
// Called right after consuming keyword 'import'.
// ============================================================================
mod_handle_import:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str xzr, [x24, #1280]    // mov qword [r15 + MF_DEF_LEN], 0
    str xzr, [x24, #1352]    // mov qword [r15 + MF_NS_LEN], 0
    mov w23, #0    // named_count (stored in MF_SPEC_LIST as pairs: 2*16 bytes each)

    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    cmp x9, x5
    b.hs mod_handle_import.done
    ldrb w8, [x4, x9]

// Case 1: import './side.js'
    and w14, w8, #0xff
    cmp w14, #34
    b.eq mod_handle_import.bare_str
    and w14, w8, #0xff
    cmp w14, #39
    b.eq mod_handle_import.bare_str

// Case 2: import * as ns from '...'
    and w14, w8, #0xff
    cmp w14, #42
    b.eq mod_handle_import.star_imp

// Case 3: import { a, b as c } from '...'
    and w14, w8, #0xff
    cmp w14, #123
    b.eq mod_handle_import.named_imp

// Case 4: import defName [, { ... } | * as ns] from '...'
    call mod_read_ident
    cbz x2, mod_handle_import.skip_stmt
    cmp x2, #63
    b.ls mod_handle_import.dl_ok
    mov w2, #63
mod_handle_import.dl_ok:
    str x2, [x24, #1280]    // mov [r15 + MF_DEF_LEN], rdx
    add x0, x24, #1216    // lea rdi, [r15 + MF_DEF_NAME]
    mov x1, x8
    call mem_copy
    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    ldr x15, [x24, #24]    // cmp r10, [r15 + MF_SRC_LEN]
    cmp x9, x15
    b.hs mod_handle_import.done
    ldrb w14, [x4, x9]
    cmp w14, #44
    b.ne mod_handle_import.expect_from
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]
    add x14, x14, #1
    str x14, [x24, #72]
    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    ldr x15, [x24, #24]    // cmp r10, [r15 + MF_SRC_LEN]
    cmp x9, x15
    b.hs mod_handle_import.done
    ldrb w14, [x4, x9]
    cmp w14, #42
    b.eq mod_handle_import.star_imp
    ldrb w14, [x4, x9]
    cmp w14, #123
    b.eq mod_handle_import.named_imp
    b mod_handle_import.expect_from

mod_handle_import.star_imp:
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]
    add x14, x14, #1
    str x14, [x24, #72]
    call mod_skip_ws
    adrp x0, s_kw_as
    add x0, x0, :lo12:s_kw_as
    mov w1, #2
    call mod_match_kw
    call mod_read_ident
    cbz x2, mod_handle_import.expect_from
    cmp x2, #63
    b.ls mod_handle_import.nl_ok
    mov w2, #63
mod_handle_import.nl_ok:
    str x2, [x24, #1352]    // mov [r15 + MF_NS_LEN], rdx
    add x0, x24, #1288    // lea rdi, [r15 + MF_NS_NAME]
    mov x1, x8
    call mem_copy
    b mod_handle_import.expect_from

mod_handle_import.named_imp:
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]  ; skip '{'
    add x14, x14, #1
    str x14, [x24, #72]
mod_handle_import.ni_loop:
    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    ldr x15, [x24, #24]    // cmp r10, [r15 + MF_SRC_LEN]
    cmp x9, x15
    b.hs mod_handle_import.expect_from
    ldrb w14, [x4, x9]
    cmp w14, #125
    b.eq mod_handle_import.ni_end
    call mod_read_ident    // exported name
    cbz x2, mod_handle_import.ni_end
    mov x19, x8
    mov x21, x2
    mov x22, x8    // local = exported by default
    str x2, [x28, #-8]!    // local_len
    call mod_skip_ws
    adrp x0, s_kw_as
    add x0, x0, :lo12:s_kw_as
    mov w1, #2
    call mod_match_kw
    cbz w8, mod_handle_import.ni_store
    call mod_read_ident
    cbz x2, mod_handle_import.ni_store
    mov x22, x8
    str x2, [x28]
mod_handle_import.ni_store:
    ldr x8, [x28], #8    // local_len
    cmp w23, #16
    b.hs mod_handle_import.ni_comma
    lsl x3, x23, #5
    add x2, x24, x3    // lea rdx, [r15 + MF_SPEC_LIST + rcx]
    add x2, x2, #704
    str x19, [x2]    // exp_ptr
    str x21, [x2, #8]    // exp_len
    str x22, [x2, #16]    // loc_ptr
    str x8, [x2, #24]    // loc_len
    add w23, w23, #1
mod_handle_import.ni_comma:
    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    ldr x15, [x24, #24]    // cmp r10, [r15 + MF_SRC_LEN]
    cmp x9, x15
    b.hs mod_handle_import.expect_from
    ldrb w14, [x4, x9]
    cmp w14, #44
    b.ne mod_handle_import.ni_loop
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]
    add x14, x14, #1
    str x14, [x24, #72]
    b mod_handle_import.ni_loop
mod_handle_import.ni_end:
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]  ; skip '}'
    add x14, x14, #1
    str x14, [x24, #72]

mod_handle_import.expect_from:
    call mod_skip_ws
    adrp x0, s_kw_from
    add x0, x0, :lo12:s_kw_from
    mov w1, #4
    call mod_match_kw
mod_handle_import.bare_str:
    call mod_read_string
    cbz x2, mod_handle_import.skip_stmt
    str x8, [x24, #104]    // mov [r15 + MF_SPEC_PTR], rax
    str x2, [x24, #112]    // mov [r15 + MF_SPEC_LEN], rdx
// Consume optional trailing ';'
    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    ldr x15, [x24, #24]    // cmp r10, [r15 + MF_SRC_LEN]
    cmp x9, x15
    b.hs mod_handle_import.do_load
    ldrb w14, [x4, x9]
    cmp w14, #59
    b.ne mod_handle_import.do_load
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]
    add x14, x14, #1
    str x14, [x24, #72]

mod_handle_import.do_load:
    ldr x0, [x24, #104]    // mov rdi, [r15 + MF_SPEC_PTR]
    ldr x1, [x24, #112]    // mov rsi, [r15 + MF_SPEC_LEN]
    call mod_load_dep
    mov w0, w8
    call mod_bind_dep_tmp
    mov x19, x8    // __mod_imp_N ptr
    mov x21, x2    // __mod_imp_N len

// Emit default import: const <def> = __mod_imp_N["default"];
    // cmp qword [r15 + MF_DEF_LEN], 0
    ldr x14, [x24, #1280]
    cbz x14, mod_handle_import.emit_ns
    adrp x0, s_const_pfx
    add x0, x0, :lo12:s_const_pfx
    call mod_emit_cstr
    add x0, x24, #1216    // lea rdi, [r15 + MF_DEF_NAME]
    ldr x1, [x24, #1280]    // mov rsi, [r15 + MF_DEF_LEN]
    call mod_emit_bytes
    adrp x0, s_eq_sp
    add x0, x0, :lo12:s_eq_sp
    call mod_emit_cstr
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
    adrp x0, s_lbr_q
    add x0, x0, :lo12:s_lbr_q
    call mod_emit_cstr
    adrp x0, s_default_str
    add x0, x0, :lo12:s_default_str
    call mod_emit_cstr
    adrp x0, s_q_rbr_sc
    add x0, x0, :lo12:s_q_rbr_sc
    call mod_emit_cstr

mod_handle_import.emit_ns:
    // cmp qword [r15 + MF_NS_LEN], 0
    ldr x14, [x24, #1352]
    cbz x14, mod_handle_import.emit_named
    adrp x0, s_const_pfx
    add x0, x0, :lo12:s_const_pfx
    call mod_emit_cstr
    add x0, x24, #1288    // lea rdi, [r15 + MF_NS_NAME]
    ldr x1, [x24, #1352]    // mov rsi, [r15 + MF_NS_LEN]
    call mod_emit_bytes
    adrp x0, s_eq_sp
    add x0, x0, :lo12:s_eq_sp
    call mod_emit_cstr
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
    adrp x0, s_semi_nl
    add x0, x0, :lo12:s_semi_nl
    call mod_emit_cstr

mod_handle_import.emit_named:
    mov w22, #0
mod_handle_import.en_l:
    cmp w22, w23
    b.hs mod_handle_import.done
    lsl x3, x22, #5
    add x8, x24, x3    // lea rax, [r15 + MF_SPEC_LIST + rcx]
    add x8, x8, #704
    str x8, [x28, #-8]!
    adrp x0, s_const_pfx
    add x0, x0, :lo12:s_const_pfx
    call mod_emit_cstr
    ldr x8, [x28], #8
    str x8, [x28, #-8]!
    ldr x0, [x8, #16]    // loc_ptr
    ldr x1, [x8, #24]    // loc_len
    call mod_emit_bytes
    adrp x0, s_eq_sp
    add x0, x0, :lo12:s_eq_sp
    call mod_emit_cstr
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
    adrp x0, s_lbr_q
    add x0, x0, :lo12:s_lbr_q
    call mod_emit_cstr
    ldr x8, [x28], #8
    ldr x0, [x8]    // exp_ptr
    ldr x1, [x8, #8]    // exp_len
    call mod_emit_bytes
    adrp x0, s_q_rbr_sc
    add x0, x0, :lo12:s_q_rbr_sc
    call mod_emit_cstr
    add w22, w22, #1
    b mod_handle_import.en_l

mod_handle_import.skip_stmt:
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
mod_handle_import.ss_l:
    cmp x9, x5
    b.hs mod_handle_import.ss_d
    ldrb w14, [x4, x9]
    bfi x8, x14, #0, #8
    add x9, x9, #1
    and w14, w8, #0xff
    cmp w14, #59
    b.eq mod_handle_import.ss_d
    and w14, w8, #0xff
    cmp w14, #10
    b.eq mod_handle_import.ss_d
    b mod_handle_import.ss_l
mod_handle_import.ss_d:
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
mod_handle_import.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: mod_handle_export(r15=mf)
// Called right after consuming keyword 'export'.
// ============================================================================
mod_handle_export:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    call mod_skip_ws

// 1. export default ...
    adrp x0, s_kw_default
    add x0, x0, :lo12:s_kw_default
    mov w1, #7
    call mod_match_kw
    cbnz w8, mod_handle_export.exp_default

// 2. export * from '...'
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    ldr x15, [x24, #24]    // cmp r10, [r15 + MF_SRC_LEN]
    cmp x9, x15
    b.hs mod_handle_export.done
    ldrb w14, [x4, x9]
    cmp w14, #42
    b.eq mod_handle_export.exp_star

// 3. export { a, b as c } [from '...']
    ldrb w14, [x4, x9]
    cmp w14, #123
    b.eq mod_handle_export.exp_braces

// 4. export async function / export function / export class
    adrp x0, s_kw_async
    add x0, x0, :lo12:s_kw_async
    mov w1, #5
    call mod_match_kw
    cbz w8, mod_handle_export.chk_fn
    adrp x0, s_kw_async
    add x0, x0, :lo12:s_kw_async
    call mod_emit_cstr
    mov w14, #32
    bfi x8, x14, #0, #8
    call mod_emit_byte
    call mod_skip_ws
mod_handle_export.chk_fn:
    adrp x0, s_kw_function
    add x0, x0, :lo12:s_kw_function
    mov w1, #8
    call mod_match_kw
    cbnz w8, mod_handle_export.exp_fn_or_cls_f
    adrp x0, s_kw_class
    add x0, x0, :lo12:s_kw_class
    mov w1, #5
    call mod_match_kw
    cbnz w8, mod_handle_export.exp_fn_or_cls_c

// 5. export const / let / var name = expr;
    adrp x0, s_kw_const
    add x0, x0, :lo12:s_kw_const
    mov w1, #5
    call mod_match_kw
    cbnz w8, mod_handle_export.exp_var_c
    adrp x0, s_kw_let
    add x0, x0, :lo12:s_kw_let
    mov w1, #3
    call mod_match_kw
    cbnz w8, mod_handle_export.exp_var_l
    adrp x0, s_kw_var
    add x0, x0, :lo12:s_kw_var
    mov w1, #3
    call mod_match_kw
    cbnz w8, mod_handle_export.exp_var_v
    b mod_handle_export.done

mod_handle_export.exp_var_c:
    adrp x0, s_kw_const
    add x0, x0, :lo12:s_kw_const
    b mod_handle_export.exp_var_go
mod_handle_export.exp_var_l:
    adrp x0, s_kw_let
    add x0, x0, :lo12:s_kw_let
    b mod_handle_export.exp_var_go
mod_handle_export.exp_var_v:
    adrp x0, s_kw_var
    add x0, x0, :lo12:s_kw_var
mod_handle_export.exp_var_go:
    call mod_emit_cstr
    mov w14, #32
    bfi x8, x14, #0, #8
    call mod_emit_byte
    call mod_read_ident
    cbz x2, mod_handle_export.done
    mov x19, x8    // var name ptr
    mov x21, x2    // var name len
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
// Emit rest of statement until ';' or newline at brace/paren depth 0
    call mod_handle_export.emit_stmt_tail
    adrp x0, s_semi_nl
    add x0, x0, :lo12:s_semi_nl
    call mod_emit_cstr
// Emit __mod_exp["name"] = name;
    adrp x0, s_exp_set1
    add x0, x0, :lo12:s_exp_set1
    call mod_emit_cstr
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
    adrp x0, s_exp_set2
    add x0, x0, :lo12:s_exp_set2
    call mod_emit_cstr
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
    adrp x0, s_semi_nl
    add x0, x0, :lo12:s_semi_nl
    call mod_emit_cstr
    b mod_handle_export.done

mod_handle_export.exp_fn_or_cls_f:
    adrp x0, s_kw_function
    add x0, x0, :lo12:s_kw_function
    b mod_handle_export.exp_fc_go
mod_handle_export.exp_fn_or_cls_c:
    adrp x0, s_kw_class
    add x0, x0, :lo12:s_kw_class
mod_handle_export.exp_fc_go:
    call mod_emit_cstr
    mov w14, #32
    bfi x8, x14, #0, #8
    call mod_emit_byte
    call mod_read_ident
    cbz x2, mod_handle_export.done
    mov x19, x8
    mov x21, x2
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
// Copy until '{', then balanced '{...}'
    call mod_handle_export.emit_until_lbrace
    call mod_emit_balanced_brace
    mov w14, #10
    bfi x8, x14, #0, #8
    call mod_emit_byte
    adrp x0, s_exp_set1
    add x0, x0, :lo12:s_exp_set1
    call mod_emit_cstr
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
    adrp x0, s_exp_set2
    add x0, x0, :lo12:s_exp_set2
    call mod_emit_cstr
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
    adrp x0, s_semi_nl
    add x0, x0, :lo12:s_semi_nl
    call mod_emit_cstr
    b mod_handle_export.done

mod_handle_export.exp_default:
    call mod_skip_ws
    adrp x0, s_exp_def_pfx
    add x0, x0, :lo12:s_exp_def_pfx
    call mod_emit_cstr
// Check if default exports a function or class expression
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    adrp x0, s_kw_function
    add x0, x0, :lo12:s_kw_function
    mov w1, #8
    call mod_match_kw
    cbnz w8, mod_handle_export.ed_fc_f
    adrp x0, s_kw_class
    add x0, x0, :lo12:s_kw_class
    mov w1, #5
    call mod_match_kw
    cbnz w8, mod_handle_export.ed_fc_c
    call mod_handle_export.emit_stmt_tail
    adrp x0, s_exp_def_sfx
    add x0, x0, :lo12:s_exp_def_sfx
    call mod_emit_cstr
    b mod_handle_export.done
mod_handle_export.ed_fc_f:
    adrp x0, s_kw_function
    add x0, x0, :lo12:s_kw_function
    b mod_handle_export.ed_fc_go
mod_handle_export.ed_fc_c:
    adrp x0, s_kw_class
    add x0, x0, :lo12:s_kw_class
mod_handle_export.ed_fc_go:
    call mod_emit_cstr
    call mod_handle_export.emit_until_lbrace
    call mod_emit_balanced_brace
    adrp x0, s_exp_def_sfx
    add x0, x0, :lo12:s_exp_def_sfx
    call mod_emit_cstr
    b mod_handle_export.done

mod_handle_export.exp_star:
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]
    add x14, x14, #1
    str x14, [x24, #72]
    call mod_skip_ws
    adrp x0, s_kw_from
    add x0, x0, :lo12:s_kw_from
    mov w1, #4
    call mod_match_kw
    call mod_read_string
    cbz x2, mod_handle_export.done
    mov x0, x8
    mov x1, x2
    call mod_load_dep
    mov w0, w8
    call mod_bind_dep_tmp
    mov x19, x8
    mov x21, x2
    adrp x0, s_obj_ass1
    add x0, x0, :lo12:s_obj_ass1
    call mod_emit_cstr
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
    adrp x0, s_obj_ass2
    add x0, x0, :lo12:s_obj_ass2
    call mod_emit_cstr
    b mod_handle_export.done

mod_handle_export.exp_braces:
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]  ; skip '{'
    add x14, x14, #1
    str x14, [x24, #72]
    mov w23, #0
mod_handle_export.eb_l:
    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    ldr x15, [x24, #24]    // cmp r10, [r15 + MF_SRC_LEN]
    cmp x9, x15
    b.hs mod_handle_export.eb_after
    ldrb w14, [x4, x9]
    cmp w14, #125
    b.eq mod_handle_export.eb_end
    call mod_read_ident    // local name
    cbz x2, mod_handle_export.eb_end
    mov x19, x8
    mov x21, x2
    mov x22, x8    // export name = local by default
    str x2, [x28, #-8]!
    call mod_skip_ws
    adrp x0, s_kw_as
    add x0, x0, :lo12:s_kw_as
    mov w1, #2
    call mod_match_kw
    cbz w8, mod_handle_export.eb_st
    call mod_read_ident
    cbz x2, mod_handle_export.eb_st
    mov x22, x8
    str x2, [x28]
mod_handle_export.eb_st:
    ldr x8, [x28], #8
    cmp w23, #16
    b.hs mod_handle_export.eb_c
    lsl x3, x23, #5
    add x2, x24, x3    // lea rdx, [r15 + MF_SPEC_LIST + rcx]
    add x2, x2, #704
    str x19, [x2]    // loc_ptr
    str x21, [x2, #8]    // loc_len
    str x22, [x2, #16]    // exp_ptr
    str x8, [x2, #24]    // exp_len
    add w23, w23, #1
mod_handle_export.eb_c:
    call mod_skip_ws
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    ldr x15, [x24, #24]    // cmp r10, [r15 + MF_SRC_LEN]
    cmp x9, x15
    b.hs mod_handle_export.eb_after
    ldrb w14, [x4, x9]
    cmp w14, #44
    b.ne mod_handle_export.eb_l
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]
    add x14, x14, #1
    str x14, [x24, #72]
    b mod_handle_export.eb_l
mod_handle_export.eb_end:
    ldr x14, [x24, #72]    // inc qword [r15 + MF_POS]
    add x14, x14, #1
    str x14, [x24, #72]
mod_handle_export.eb_after:
    call mod_skip_ws
    adrp x0, s_kw_from
    add x0, x0, :lo12:s_kw_from
    mov w1, #4
    call mod_match_kw
    cbnz w8, mod_handle_export.eb_reexport

    mov w22, #0
mod_handle_export.eb_em:
    cmp w22, w23
    b.hs mod_handle_export.done
    lsl x3, x22, #5
    add x8, x24, x3    // lea rax, [r15 + MF_SPEC_LIST + rcx]
    add x8, x8, #704
    str x8, [x28, #-8]!
    adrp x0, s_exp_set1
    add x0, x0, :lo12:s_exp_set1
    call mod_emit_cstr
    ldr x8, [x28], #8
    str x8, [x28, #-8]!
    ldr x0, [x8, #16]
    ldr x1, [x8, #24]
    call mod_emit_bytes
    adrp x0, s_exp_set2
    add x0, x0, :lo12:s_exp_set2
    call mod_emit_cstr
    ldr x8, [x28], #8
    ldr x0, [x8]
    ldr x1, [x8, #8]
    call mod_emit_bytes
    adrp x0, s_semi_nl
    add x0, x0, :lo12:s_semi_nl
    call mod_emit_cstr
    add w22, w22, #1
    b mod_handle_export.eb_em

mod_handle_export.eb_reexport:
    call mod_read_string
    cbz x2, mod_handle_export.done
    mov x0, x8
    mov x1, x2
    call mod_load_dep
    mov w0, w8
    call mod_bind_dep_tmp
    mov x19, x8
    mov x21, x2
    mov w22, #0
mod_handle_export.eb_re_l:
    cmp w22, w23
    b.hs mod_handle_export.done
    lsl x3, x22, #5
    add x8, x24, x3    // lea rax, [r15 + MF_SPEC_LIST + rcx]
    add x8, x8, #704
    str x8, [x28, #-8]!
    adrp x0, s_exp_set1
    add x0, x0, :lo12:s_exp_set1
    call mod_emit_cstr
    ldr x8, [x28], #8
    str x8, [x28, #-8]!
    ldr x0, [x8, #16]
    ldr x1, [x8, #24]
    call mod_emit_bytes
    adrp x0, s_exp_set2
    add x0, x0, :lo12:s_exp_set2
    call mod_emit_cstr
    mov x0, x19
    mov x1, x21
    call mod_emit_bytes
    adrp x0, s_lbr_q
    add x0, x0, :lo12:s_lbr_q
    call mod_emit_cstr
    ldr x8, [x28], #8
    ldr x0, [x8]
    ldr x1, [x8, #8]
    call mod_emit_bytes
    adrp x0, s_q_rbr_sc
    add x0, x0, :lo12:s_q_rbr_sc
    call mod_emit_cstr
    add w22, w22, #1
    b mod_handle_export.eb_re_l

mod_handle_export.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Local helper: emit bytes until '{' (leaves MF_POS on '{')
mod_handle_export.emit_until_lbrace:
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
mod_handle_export.eul_l:
    cmp x9, x5
    b.hs mod_handle_export.eul_d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #123
    b.eq mod_handle_export.eul_d
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    b mod_handle_export.eul_l
mod_handle_export.eul_d:
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    return

// Local helper: emit expression/statement tail up to depth-0 ';' or newline
mod_handle_export.emit_stmt_tail:
    str x19, [x28, #-8]!
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    mov w19, #0
mod_handle_export.est_l:
    cmp x9, x5
    b.hs mod_handle_export.est_d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq mod_handle_export.est_q
    and w14, w8, #0xff
    cmp w14, #39
    b.eq mod_handle_export.est_q
    and w14, w8, #0xff
    cmp w14, #96
    b.eq mod_handle_export.est_q
    and w14, w8, #0xff
    cmp w14, #40
    b.eq mod_handle_export.est_o
    and w14, w8, #0xff
    cmp w14, #91
    b.eq mod_handle_export.est_o
    and w14, w8, #0xff
    cmp w14, #123
    b.eq mod_handle_export.est_o
    and w14, w8, #0xff
    cmp w14, #41
    b.eq mod_handle_export.est_c
    and w14, w8, #0xff
    cmp w14, #93
    b.eq mod_handle_export.est_c
    and w14, w8, #0xff
    cmp w14, #125
    b.eq mod_handle_export.est_c
    cbnz w19, mod_handle_export.est_em
    and w14, w8, #0xff
    cmp w14, #59
    b.eq mod_handle_export.est_semi
    and w14, w8, #0xff
    cmp w14, #10
    b.eq mod_handle_export.est_nl
    b mod_handle_export.est_em
mod_handle_export.est_o:
    add w19, w19, #1
    b mod_handle_export.est_em
mod_handle_export.est_c:
    cbz w19, mod_handle_export.est_d
    sub w19, w19, #1
    b mod_handle_export.est_em
mod_handle_export.est_q:
    bfi x10, x8, #0, #8
mod_handle_export.est_ql:
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    call mod_emit_byte
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    add x9, x9, #1
    cmp x9, x5
    b.hs mod_handle_export.est_d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne mod_handle_export.est_qc
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    call mod_emit_byte
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    add x9, x9, #1
    cmp x9, x5
    b.hs mod_handle_export.est_d
    ldrb w8, [x4, x9]
    b mod_handle_export.est_ql
mod_handle_export.est_qc:
    and w14, w8, #0xff
    and w15, w10, #0xff
    cmp w14, w15
    b.ne mod_handle_export.est_ql
mod_handle_export.est_em:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    b mod_handle_export.est_l
mod_handle_export.est_semi:
    add x9, x9, #1
mod_handle_export.est_nl:
mod_handle_export.est_d:
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    ldr x19, [x28], #8
    return

// ============================================================================
// js_run_module(rdi=doc, rsi=src, rdx=src_len, rcx=base_url_ptr, r8=base_url_len)
//   -> rax = exports HOBJ id (>= 0) on success, -1 on error
// ============================================================================
js_run_module:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1408    // sub rsp, MF_FRAME_SIZE
    mov x24, x28

    str x0, [x24]    // mov [r15 + MF_DOC], rdi
    str x1, [x24, #16]    // mov [r15 + MF_SRC], rsi
    str x2, [x24, #24]    // mov [r15 + MF_SRC_LEN], rdx
    str x3, [x24, #32]    // mov [r15 + MF_BASE_URL], rcx
    str x4, [x24, #40]    // mov [r15 + MF_BASE_LEN], r8
    str xzr, [x24, #72]    // mov qword [r15 + MF_POS], 0
    str xzr, [x24, #56]    // mov qword [r15 + MF_OUT_POS], 0
    str xzr, [x24, #48]    // mov qword [r15 + MF_OUT_BUF], 0

// Ensure VM initialized
    // cmp qword [rdi + DOC_JS_VM_PTR], 0
    ldr x14, [x0, #104]
    cbnz x14, js_run_module.have_vm
    call js_vm_init
    cmp x8, #0
    b.mi js_run_module.fail
    ldr x0, [x24]    // mov rdi, [r15 + MF_DOC]
js_run_module.have_vm:
    ldr x8, [x0, #104]    // mov rax, [rdi + DOC_JS_VM_PTR]
    str x8, [x24, #8]    // mov [r15 + MF_VM], rax

// Check module cache if base_url provided
    // cmp qword [r15 + MF_BASE_URL], 0
    ldr x14, [x24, #32]
    cbz x14, js_run_module.new_exp
    // cmp qword [r15 + MF_BASE_LEN], 0
    ldr x14, [x24, #40]
    cbz x14, js_run_module.new_exp
    ldr x0, [x24]    // mov rdi, [r15 + MF_DOC]
    ldr x1, [x24, #32]    // mov rsi, [r15 + MF_BASE_URL]
    ldr x2, [x24, #40]    // mov rdx, [r15 + MF_BASE_LEN]
    call mod_cache_find
    cmp w8, #0
    b.pl js_run_module.ret_id

js_run_module.new_exp:
    ldr x0, [x24, #8]    // mov rdi, [r15 + MF_VM]
    call vm_hobj_new
    cmp w8, #0
    b.mi js_run_module.fail
    str w8, [x24, #64]    // mov [r15 + MF_EXP_ID], eax

// Register in cache before executing (circular-import safe!)
    // cmp qword [r15 + MF_BASE_URL], 0
    ldr x14, [x24, #32]
    cbz x14, js_run_module.alloc_out
    // cmp qword [r15 + MF_BASE_LEN], 0
    ldr x14, [x24, #40]
    cbz x14, js_run_module.alloc_out
    ldr x0, [x24]    // mov rdi, [r15 + MF_DOC]
    ldr x1, [x24, #32]    // mov rsi, [r15 + MF_BASE_URL]
    ldr x2, [x24, #40]    // mov rdx, [r15 + MF_BASE_LEN]
    ldr w3, [x24, #64]    // mov ecx, [r15 + MF_EXP_ID]
    call mod_cache_put

js_run_module.alloc_out:
    mov w0, #0x40000    // mov rdi, MOD_OUT_CAP
    call mem_alloc_pages
    cbz x8, js_run_module.fail
    str x8, [x24, #48]    // mov [r15 + MF_OUT_BUF], rax

// Emit IIFE header
    adrp x0, s_mod_hdr
    add x0, x0, :lo12:s_mod_hdr
    mov w1, #22
    call mod_emit_bytes

// Scan module source, rewriting top-level import/export statements
    mov w23, #0    // brace depth = 0
js_run_module.scan_loop:
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    cmp x9, x5
    b.hs js_run_module.scan_done

// Only match import/export at top level (brace depth 0)
    cbnz w23, js_run_module.copy_ch

// Check if we are at start of an identifier matching import / export
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #105
    b.ne js_run_module.chk_exp_kw
// Verify preceded by non-ident char (or start of file)
    cbz x9, js_run_module.try_imp
    add x16, x4, x9
    ldrb w8, [x16, #-1]
    call mod_is_id_ch
    cbnz w8, js_run_module.copy_ch
    add x16, x4, x9
    ldrb w14, [x16, #-1]
    cmp w14, #46
    b.eq js_run_module.copy_ch
js_run_module.try_imp:
    adrp x0, s_kw_import
    add x0, x0, :lo12:s_kw_import
    mov w1, #6
    call mod_match_kw
    cbz w8, js_run_module.copy_ch
    call mod_handle_import
    b js_run_module.scan_loop

js_run_module.chk_exp_kw:
    and w14, w8, #0xff
    cmp w14, #101
    b.ne js_run_module.copy_ch
    cbz x9, js_run_module.try_exp
    add x16, x4, x9
    ldrb w8, [x16, #-1]
    call mod_is_id_ch
    cbnz w8, js_run_module.copy_ch
    add x16, x4, x9
    ldrb w14, [x16, #-1]
    cmp w14, #46
    b.eq js_run_module.copy_ch
js_run_module.try_exp:
    adrp x0, s_kw_export
    add x0, x0, :lo12:s_kw_export
    mov w1, #6
    call mod_match_kw
    cbz w8, js_run_module.copy_ch
    call mod_handle_export
    b js_run_module.scan_loop

js_run_module.copy_ch:
    ldr x4, [x24, #16]    // mov r8, [r15 + MF_SRC]
    ldr x5, [x24, #24]    // mov r9, [r15 + MF_SRC_LEN]
    ldr x9, [x24, #72]    // mov r10, [r15 + MF_POS]
    ldrb w8, [x4, x9]

// Preserve string literals intact
    and w14, w8, #0xff
    cmp w14, #34
    b.eq js_run_module.copy_str
    and w14, w8, #0xff
    cmp w14, #39
    b.eq js_run_module.copy_str
    and w14, w8, #0xff
    cmp w14, #96
    b.eq js_run_module.copy_str

// Preserve comments intact
    and w14, w8, #0xff
    cmp w14, #47
    b.ne js_run_module.chk_brace
    add x3, x9, #1
    cmp x3, x5
    b.hs js_run_module.emit_one
    ldrb w14, [x4, x3]
    cmp w14, #47
    b.eq js_run_module.copy_lcmt
    ldrb w14, [x4, x3]
    cmp w14, #42
    b.eq js_run_module.copy_bcmt
    b js_run_module.emit_one

js_run_module.chk_brace:
    and w14, w8, #0xff
    cmp w14, #123
    b.ne js_run_module.chk_rbr
    add w23, w23, #1
    b js_run_module.emit_one
js_run_module.chk_rbr:
    and w14, w8, #0xff
    cmp w14, #125
    b.ne js_run_module.emit_one
    cbz w23, js_run_module.emit_one
    sub w23, w23, #1
js_run_module.emit_one:
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldr x9, [x28], #8
    add x9, x9, #1
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    b js_run_module.scan_loop

js_run_module.copy_str:
    bfi x19, x8, #0, #8
js_run_module.cs_l:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    cmp x9, x5
    b.hs js_run_module.cs_d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne js_run_module.cs_q
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    cmp x9, x5
    b.hs js_run_module.cs_d
    ldrb w8, [x4, x9]
    b js_run_module.cs_l
js_run_module.cs_q:
    and w14, w8, #0xff
    and w15, w19, #0xff
    cmp w14, w15
    b.ne js_run_module.cs_l
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldr x9, [x28], #8
    add x9, x9, #1
js_run_module.cs_d:
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    b js_run_module.scan_loop

js_run_module.copy_lcmt:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    cmp x9, x5
    b.hs js_run_module.cl_d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #10
    b.ne js_run_module.copy_lcmt
js_run_module.cl_d:
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    b js_run_module.scan_loop

js_run_module.copy_bcmt:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call mod_emit_byte
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    cmp x9, x5
    b.hs js_run_module.cb_d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #42
    b.ne js_run_module.copy_bcmt
    add x3, x9, #1
    cmp x3, x5
    b.hs js_run_module.copy_bcmt
    ldrb w14, [x4, x3]
    cmp w14, #47
    b.ne js_run_module.copy_bcmt
    str x9, [x28, #-8]!
    call mod_emit_byte
    mov w14, #47
    bfi x8, x14, #0, #8
    call mod_emit_byte
    ldr x9, [x28], #8
    add x9, x9, #2
js_run_module.cb_d:
    str x9, [x24, #72]    // mov [r15 + MF_POS], r10
    b js_run_module.scan_loop

js_run_module.scan_done:
    adrp x0, s_mod_ftr
    add x0, x0, :lo12:s_mod_ftr
    mov w1, #20
    call mod_emit_bytes

// Bind __mod_cur_exp to this module's exports HOBJ
    ldr w8, [x24, #64]    // mov eax, [r15 + MF_EXP_ID]
    mov w14, #8    // mov dword [r15 + MF_VAL_TMP + VAL_TYPE], JVT_HOBJ
    str w14, [x24, #80]
    str wzr, [x24, #84]    // mov dword [r15 + MF_VAL_TMP + VAL_EXTRA], 0
    str x8, [x24, #88]    // mov [r15 + MF_VAL_TMP + VAL_DATA], rax
    str xzr, [x24, #96]    // mov qword [r15 + MF_VAL_TMP + VAL_LEN], 0
    ldr x0, [x24, #8]    // mov rdi, [r15 + MF_VM]
    adrp x1, s_mod_cur_exp
    add x1, x1, :lo12:s_mod_cur_exp
    mov w2, #13
    add x3, x24, #80    // lea rcx, [r15 + MF_VAL_TMP]
    call vm_set_var

// Execute transpiled module in VM!
    ldr x0, [x24]    // mov rdi, [r15 + MF_DOC]
    ldr x1, [x24, #48]    // mov rsi, [r15 + MF_OUT_BUF]
    ldr x2, [x24, #56]    // mov rdx, [r15 + MF_OUT_POS]
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call js_eval

// Free transpiled buffer
    ldr x0, [x24, #48]    // mov rdi, [r15 + MF_OUT_BUF]
    mov w1, #0x40000    // mov rsi, MOD_OUT_CAP
    call mem_free_pages

    ldr w8, [x24, #64]    // mov eax, [r15 + MF_EXP_ID]
js_run_module.ret_id:
    add x28, x28, #1408    // add rsp, MF_FRAME_SIZE
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

js_run_module.fail:
    ldr x0, [x24, #48]    // mov rdi, [r15 + MF_OUT_BUF]
    cbz x0, js_run_module.fail_ret
    mov w1, #0x40000    // mov rsi, MOD_OUT_CAP
    call mem_free_pages
js_run_module.fail_ret:
    mov x8, #-1
    add x28, x28, #1408    // add rsp, MF_FRAME_SIZE
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
