// Translated from src/js/jit.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/js/jit.asm - Pure x86-64 W^X Baseline JavaScript JIT Compiler
// Zero C, zero libc, zero external libraries.
//
// Strict W^X enforcement:
//   1. Allocate 4096-byte page with PROT_READ | PROT_WRITE (PROT_RW)
//   2. Emit raw x86-64 machine code directly into RW buffer
//   3. Flip permissions via sys_mprotect to PROT_READ | PROT_EXEC (PROT_RX)
//   4. NEVER map any page PROT_READ | PROT_WRITE | PROT_EXEC!

// ============================================================================
// Constants & Struct Layouts
// ============================================================================

// JIT cache entry (80 bytes, 64 slots in .bss)

// External WASM JIT registry entry (72 bytes, 16 slots in .bss)

// FnInfo struct filled by js_vm_get_fn_info (40 bytes)

// JitCtx struct (stack-allocated during compilation, 1440 bytes)

// JIT Lexer Tokens

.section .rodata, "a", %progbits
.balign 4

// JIT Keywords
jkw_let:
    .ascii "let"
    .byte 0
jkw_var:
    .ascii "var"
    .byte 0
jkw_const:
    .ascii "const"
    .byte 0
jkw_if:
    .ascii "if"
    .byte 0
jkw_else:
    .ascii "else"
    .byte 0
jkw_while:
    .ascii "while"
    .byte 0
jkw_for:
    .ascii "for"
    .byte 0
jkw_return:
    .ascii "return"
    .byte 0
jkw_break:
    .ascii "break"
    .byte 0
jkw_true:
    .ascii "true"
    .byte 0
jkw_false:
    .ascii "false"
    .byte 0

// x86-64 machine code templates
// Prologue: push rbp; mov rbp, rsp; sub rsp, 256 (room for 32 qword locals)
mc_prologue:
    .byte 85, 72, 137, 229, 72, 129, 236, 0, 1, 0, 0

// Implicit return 0: xor eax, eax; leave; ret
mc_ret0:
    .byte 49, 192, 201, 195

// mov rcx, rax; pop rax  (sets rax=LHS, rcx=RHS after eval LHS; push rax; eval RHS)
mc_pop_lhs:
    .byte 72, 137, 193, 88

// Unary !: test rax, rax; sete al; movzx eax, al
mc_not_rax:
    .byte 72, 133, 192, 15, 148, 192, 15, 182, 192

// Safe signed divide (rax / rcx, 0 if rcx == 0):
//   test rcx, rcx; jnz +4; xor eax, eax; jmp +5; cqo; idiv rcx
mc_div_safe:
    .byte 72, 133, 201, 117, 4, 49, 192, 235, 5, 72, 153, 72, 247, 249

// Safe signed modulo (rax % rcx, 0 if rcx == 0):
//   test rcx, rcx; jnz +4; xor eax, eax; jmp +8; cqo; idiv rcx; mov rax, rdx
mc_mod_safe:
    .byte 72, 133, 201, 117, 4, 49, 192, 235, 8, 72, 153, 72, 247, 249, 72, 137, 208

// Param store REX & ModRM bytes for [rbp + disp8]:
// rdi(48 7D), rsi(48 75), rdx(48 55), rcx(48 4D), r8(4C 45), r9(4C 4D)
param_rex:
    .byte 72, 72, 72, 72, 76, 76
param_modrm:
    .byte 125, 117, 85, 77, 69, 77
// Pop arg register opcodes in reverse order:
// arg0=rdi(5F), arg1=rsi(5E), arg2=rdx(5A), arg3=rcx(59), arg4=r8(41 58), arg5=r9(41 59)
arg_pop_op:
    .byte 95, 94, 90, 89, 88, 89

// Live benchmark JS scripts (exercises BOTH tight arithmetic loop AND recursion!)
bench_defs_js:
    .ascii "function fib(n){if(n<=1)return n;return fib(n-1)+fib(n-2);}"
    .ascii "function bench(n){let s=0;for(let i=1;i<=n;i++){s+=(i*7)%101;}return s;}"

bench_call_js:
    .ascii "bench(20000)+fib(18)"

.section .bss, "aw", %nobits
.balign 16
.balign 16
jit_cache:
    .skip 5120
.balign 16
wasm_jit_cache:
    .skip 1152

.section .text, "ax", %progbits
.balign 16

.global js_jit_compile_fn
.global js_jit_call_fn
.global js_jit_bench
.global js_jit_free
.global js_jit_get_count
.global js_jit_get_entry
.global js_jit_register_wasm
.global js_jit_reset_wasm
.global js_jit_get_page_stats

// ============================================================================
// Cache Helpers
// ============================================================================

// jit_cache_find(rdi=vm_ptr, esi=fn_idx) -> rax = entry_ptr or 0
jit_cache_find:
    adrp x8, jit_cache
    add x8, x8, :lo12:jit_cache
    mov w3, #0
jit_cache_find.loop:
    cmp w3, #64    // cmp ecx, JCACHE_CAP
    b.hs jit_cache_find.miss
    ldr x14, [x8]    // cmp [rax + JCACHE_VM], rdi
    cmp x14, x0
    b.ne jit_cache_find.next
    ldr w14, [x8, #8]    // cmp [rax + JCACHE_FN_IDX], esi
    cmp w14, w1
    b.eq jit_cache_find.hit
jit_cache_find.next:
    add x8, x8, #80    // add rax, JCACHE_SIZE
    add w3, w3, #1
    b jit_cache_find.loop
jit_cache_find.hit:
    return
jit_cache_find.miss:
    mov w8, #0
    return

// jit_cache_alloc(rdi=vm_ptr, esi=fn_idx) -> rax = entry_ptr or 0
jit_cache_alloc:
    call jit_cache_find
    cbnz x8, jit_cache_alloc.found
    mov x4, x0
    mov w5, w1
    adrp x8, jit_cache
    add x8, x8, :lo12:jit_cache
    mov w3, #0
jit_cache_alloc.loop:
    cmp w3, #64    // cmp ecx, JCACHE_CAP
    b.hs jit_cache_alloc.full
    // cmp qword [rax + JCACHE_VM], 0
    ldr x14, [x8]
    cbz x14, jit_cache_alloc.claim
    add x8, x8, #80    // add rax, JCACHE_SIZE
    add w3, w3, #1
    b jit_cache_alloc.loop
jit_cache_alloc.claim:
    stp x4, x8, [x28, #-16]!
    str x5, [x28, #-8]!
    mov x0, x8
    mov w1, #80    // mov esi, JCACHE_SIZE
    call mem_zero
    ldp x5, x4, [x28], #16
    ldr x8, [x28], #8
    str x4, [x8]    // mov [rax + JCACHE_VM], r8
    str w5, [x8, #8]    // mov [rax + JCACHE_FN_IDX], r9d
jit_cache_alloc.found:
    return
jit_cache_alloc.full:
    mov w8, #0
    return

// ============================================================================
// js_jit_get_count() -> rax = number of live compiled JIT entries (JS + WASM)
// ============================================================================
js_jit_get_count:
    adrp x3, jit_cache
    add x3, x3, :lo12:jit_cache
    mov w8, #0
    mov w2, #0
js_jit_get_count.loop:
    cmp w2, #64    // cmp edx, JCACHE_CAP
    b.hs js_jit_get_count.wasm_init
    // cmp qword [rcx + JCACHE_VM], 0
    ldr x14, [x3]
    cbz x14, js_jit_get_count.next
    ldr w14, [x3, #12]    // cmp dword [rcx + JCACHE_STATE], 1
    cmp w14, #1
    b.ne js_jit_get_count.next
    add w8, w8, #1
js_jit_get_count.next:
    add x3, x3, #80    // add rcx, JCACHE_SIZE
    add w2, w2, #1
    b js_jit_get_count.loop
js_jit_get_count.wasm_init:
    adrp x3, wasm_jit_cache
    add x3, x3, :lo12:wasm_jit_cache
    mov w2, #0
js_jit_get_count.wasm_loop:
    cmp w2, #16    // cmp edx, WJIT_CAP
    b.hs js_jit_get_count.done
    // cmp dword [rcx + WJIT_ACTIVE], 0
    ldr w14, [x3]
    cbz w14, js_jit_get_count.wasm_next
    add w8, w8, #1
js_jit_get_count.wasm_next:
    add x3, x3, #72    // add rcx, WJIT_SIZE
    add w2, w2, #1
    b js_jit_get_count.wasm_loop
js_jit_get_count.done:
    return

// ============================================================================
// js_jit_get_entry(rdi=idx, rsi=out_jitinfo_ptr) -> rax = 0 ok, -1 out of range
// Transparently serves both JS JIT (JITKIND_JS=0) and WASM JIT (JITKIND_WASM=1).
// ============================================================================
js_jit_get_entry:
    cbz x1, js_jit_get_entry.oob
    adrp x3, jit_cache
    add x3, x3, :lo12:jit_cache
    mov w8, #0    // matched count
    mov w2, #0    // slot index
js_jit_get_entry.loop:
    cmp w2, #64    // cmp edx, JCACHE_CAP
    b.hs js_jit_get_entry.wasm_scan
    // cmp qword [rcx + JCACHE_VM], 0
    ldr x14, [x3]
    cbz x14, js_jit_get_entry.next
    ldr w14, [x3, #12]    // cmp dword [rcx + JCACHE_STATE], 1
    cmp w14, #1
    b.ne js_jit_get_entry.next
    cmp x8, x0
    b.eq js_jit_get_entry.found_js
    add w8, w8, #1
js_jit_get_entry.next:
    add x3, x3, #80    // add rcx, JCACHE_SIZE
    add w2, w2, #1
    b js_jit_get_entry.loop
js_jit_get_entry.found_js:
    add x8, x3, #48    // lea rax, [rcx + JCACHE_NAME]
    str x8, [x1]    // mov [rsi + JITINFO_NAME_PTR], rax
    ldr w8, [x3, #28]    // mov eax, [rcx + JCACHE_NAME_LEN]
    str w8, [x1, #8]    // mov [rsi + JITINFO_NAME_LEN], eax
    ldr w8, [x3, #24]    // mov eax, [rcx + JCACHE_CODE_SIZE]
    str w8, [x1, #12]    // mov [rsi + JITINFO_CODE_SIZE], eax
    ldr x8, [x3, #16]    // mov rax, [rcx + JCACHE_CODE]
    str x8, [x1, #16]    // mov [rsi + JITINFO_CODE_PTR], rax
    ldr x8, [x3, #32]    // mov rax, [rcx + JCACHE_CALL_COUNT]
    str x8, [x1, #24]    // mov [rsi + JITINFO_CALL_COUNT], rax
    ldr x8, [x3, #40]    // mov rax, [rcx + JCACHE_LAST_US]
    str x8, [x1, #32]    // mov [rsi + JITINFO_LAST_US], rax
    mov w14, #5    // mov dword [rsi + JITINFO_PROT_FLAGS], PROT_RX
    str w14, [x1, #40]
    str wzr, [x1, #44]    // mov dword [rsi + JITINFO_KIND], JITKIND_JS
    str xzr, [x1, #48]    // mov qword [rsi + JITINFO_INTERP_US], 0
    mov w8, #0
    return
js_jit_get_entry.wasm_scan:
    adrp x3, wasm_jit_cache
    add x3, x3, :lo12:wasm_jit_cache
    mov w2, #0
js_jit_get_entry.wasm_loop:
    cmp w2, #16    // cmp edx, WJIT_CAP
    b.hs js_jit_get_entry.oob
    // cmp dword [rcx + WJIT_ACTIVE], 0
    ldr w14, [x3]
    cbz w14, js_jit_get_entry.wasm_next
    cmp x8, x0
    b.eq js_jit_get_entry.found_wasm
    add w8, w8, #1
js_jit_get_entry.wasm_next:
    add x3, x3, #72    // add rcx, WJIT_SIZE
    add w2, w2, #1
    b js_jit_get_entry.wasm_loop
js_jit_get_entry.found_wasm:
    add x8, x3, #36    // lea rax, [rcx + WJIT_NAME]
    str x8, [x1]    // mov [rsi + JITINFO_NAME_PTR], rax
    ldr w8, [x3, #32]    // mov eax, [rcx + WJIT_NAME_LEN]
    str w8, [x1, #8]    // mov [rsi + JITINFO_NAME_LEN], eax
    ldr w8, [x3, #4]    // mov eax, [rcx + WJIT_CODE_SIZE]
    str w8, [x1, #12]    // mov [rsi + JITINFO_CODE_SIZE], eax
    ldr x8, [x3, #8]    // mov rax, [rcx + WJIT_CODE]
    str x8, [x1, #16]    // mov [rsi + JITINFO_CODE_PTR], rax
    mov w8, #0
    ldr x4, [x3, #16]    // mov r8, [rcx + WJIT_CALL_COUNT_PTR]
    cbz x4, js_jit_get_entry.w_cc_ok
    ldr x8, [x4]
js_jit_get_entry.w_cc_ok:
    str x8, [x1, #24]    // mov [rsi + JITINFO_CALL_COUNT], rax
    mov w8, #0
    ldr x4, [x3, #24]    // mov r8, [rcx + WJIT_LAST_US_PTR]
    cbz x4, js_jit_get_entry.w_us_ok
    ldr x8, [x4]
js_jit_get_entry.w_us_ok:
    str x8, [x1, #32]    // mov [rsi + JITINFO_LAST_US], rax
    mov w14, #5    // mov dword [rsi + JITINFO_PROT_FLAGS], PROT_RX
    str w14, [x1, #40]
    mov w14, #1    // mov dword [rsi + JITINFO_KIND], JITKIND_WASM
    str w14, [x1, #44]
    str xzr, [x1, #48]    // mov qword [rsi + JITINFO_INTERP_US], 0
    mov w8, #0
    return
js_jit_get_entry.oob:
    mov x8, #-1
    return

// ============================================================================
// js_jit_register_wasm(rdi=name_ptr, esi=name_len, rdx=code_ptr, ecx=code_size,
//                      r8=call_count_ptr, r9=last_us_ptr) -> eax=entry_idx (-1 if full)
// Registers a compiled WebAssembly W^X JIT function into the shared inspector table.
// ============================================================================
js_jit_register_wasm:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0    // name_ptr
    mov w22, w1    // name_len
    mov x23, x2    // code_ptr
    mov w24, w3    // code_size
    str x4, [x28, #-8]!    // [rsp + 8] = call_count_ptr
    str x5, [x28, #-8]!    // [rsp]     = last_us_ptr

    adrp x19, wasm_jit_cache
    add x19, x19, :lo12:wasm_jit_cache
    mov w3, #0
js_jit_register_wasm.find_free:
    cmp w3, #16    // cmp ecx, WJIT_CAP
    b.hs js_jit_register_wasm.full
    // cmp dword [rbx + WJIT_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, js_jit_register_wasm.claim
    add x19, x19, #72    // add rbx, WJIT_SIZE
    add w3, w3, #1
    b js_jit_register_wasm.find_free

js_jit_register_wasm.claim:
    str x3, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x19
    mov w1, #72    // mov esi, WJIT_SIZE
    call mem_zero
    add x28, x28, #8
    ldr x3, [x28], #8

    mov w14, #1    // mov dword [rbx + WJIT_ACTIVE], 1
    str w14, [x19]
    str x23, [x19, #8]    // mov [rbx + WJIT_CODE], r14
    str w24, [x19, #4]    // mov [rbx + WJIT_CODE_SIZE], r15d
    ldr x8, [x28, #8]
    str x8, [x19, #16]    // mov [rbx + WJIT_CALL_COUNT_PTR], rax
    ldr x8, [x28]
    str x8, [x19, #24]    // mov [rbx + WJIT_LAST_US_PTR], rax

    cbz x21, js_jit_register_wasm.no_name
    cmp w22, #0
    b.le js_jit_register_wasm.no_name
    cmp w22, #31
    b.ls js_jit_register_wasm.nlen_ok
    mov w22, #31
js_jit_register_wasm.nlen_ok:
    str w22, [x19, #32]    // mov [rbx + WJIT_NAME_LEN], r13d
    str x3, [x28, #-8]!
    sub x28, x28, #8
    add x0, x19, #36    // lea rdi, [rbx + WJIT_NAME]
    mov x1, x21
    mov w2, w22
    call mem_copy
    add x28, x28, #8
    ldr x3, [x28], #8
    add x16, x19, x22    // mov byte [rbx + WJIT_NAME + r13], 0
    strb wzr, [x16, #36]
    b js_jit_register_wasm.calc_idx

js_jit_register_wasm.no_name:
    str wzr, [x19, #32]    // mov dword [rbx + WJIT_NAME_LEN], 0
    strb wzr, [x19, #36]    // mov byte [rbx + WJIT_NAME], 0

js_jit_register_wasm.calc_idx:
    mov w4, w3    // claimed WASM slot index
    adrp x2, jit_cache
    add x2, x2, :lo12:jit_cache
    mov w8, #0
    mov w5, #0
js_jit_register_wasm.cnt_js:
    cmp w5, #64    // cmp r9d, JCACHE_CAP
    b.hs js_jit_register_wasm.cnt_w_init
    // cmp qword [rdx + JCACHE_VM], 0
    ldr x14, [x2]
    cbz x14, js_jit_register_wasm.cnt_js_n
    ldr w14, [x2, #12]    // cmp dword [rdx + JCACHE_STATE], 1
    cmp w14, #1
    b.ne js_jit_register_wasm.cnt_js_n
    add w8, w8, #1
js_jit_register_wasm.cnt_js_n:
    add x2, x2, #80    // add rdx, JCACHE_SIZE
    add w5, w5, #1
    b js_jit_register_wasm.cnt_js
js_jit_register_wasm.cnt_w_init:
    adrp x2, wasm_jit_cache
    add x2, x2, :lo12:wasm_jit_cache
    mov w5, #0
js_jit_register_wasm.cnt_w:
    cmp w5, w4
    b.hs js_jit_register_wasm.done
    // cmp dword [rdx + WJIT_ACTIVE], 0
    ldr w14, [x2]
    cbz w14, js_jit_register_wasm.cnt_w_n
    add w8, w8, #1
js_jit_register_wasm.cnt_w_n:
    add x2, x2, #72    // add rdx, WJIT_SIZE
    add w5, w5, #1
    b js_jit_register_wasm.cnt_w

js_jit_register_wasm.full:
    mov w8, #-1
js_jit_register_wasm.done:
    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// js_jit_reset_wasm()
// Clears all registered WASM JIT entries (called on new page navigation).
// ============================================================================
js_jit_reset_wasm:
    sub x28, x28, #8
    adrp x0, wasm_jit_cache
    add x0, x0, :lo12:wasm_jit_cache
    mov w1, #1152    // mov esi, WJIT_CAP * WJIT_SIZE
    call mem_zero
    add x28, x28, #8
    return

// ============================================================================
// js_jit_get_page_stats(rdi=rx_pages_out, rsi=total_bytes_out) -> rax = rx_pages
// Returns active PROT_READ|PROT_EXEC W^X JIT pages and total emitted code bytes
// across both JS JIT and WASM JIT.
// ============================================================================
js_jit_get_page_stats:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0    // rx_pages_out
    mov x22, x1    // total_bytes_out
    mov w23, #0    // rx_pages
    mov w24, #0    // total_bytes

// 1. Active JS JIT entries (each owns 1 4KB PROT_RX page)
    adrp x3, jit_cache
    add x3, x3, :lo12:jit_cache
    mov w2, #0
js_jit_get_page_stats.js_loop:
    cmp w2, #64    // cmp edx, JCACHE_CAP
    b.hs js_jit_get_page_stats.wasm_init
    // cmp qword [rcx + JCACHE_VM], 0
    ldr x14, [x3]
    cbz x14, js_jit_get_page_stats.js_next
    ldr w14, [x3, #12]    // cmp dword [rcx + JCACHE_STATE], 1
    cmp w14, #1
    b.ne js_jit_get_page_stats.js_next
    add x23, x23, #1
    ldr w8, [x3, #24]    // mov eax, [rcx + JCACHE_CODE_SIZE]
    add x24, x24, x8
js_jit_get_page_stats.js_next:
    add x3, x3, #80    // add rcx, JCACHE_SIZE
    add w2, w2, #1
    b js_jit_get_page_stats.js_loop

// 2. Active WASM JIT entries (deduplicate shared 4KB RX pages)
js_jit_get_page_stats.wasm_init:
    adrp x19, wasm_jit_cache
    add x19, x19, :lo12:wasm_jit_cache
    mov w3, #0
js_jit_get_page_stats.w_loop:
    cmp w3, #16    // cmp ecx, WJIT_CAP
    b.hs js_jit_get_page_stats.write_out
    mov x13, #72    // imul rax, rcx, WJIT_SIZE
    mul x8, x3, x13
    add x4, x19, x8
    // cmp dword [r8 + WJIT_ACTIVE], 0
    ldr w14, [x4]
    cbz w14, js_jit_get_page_stats.w_next
    ldr w8, [x4, #4]    // mov eax, [r8 + WJIT_CODE_SIZE]
    add x24, x24, x8
    ldr x5, [x4, #8]    // mov r9, [r8 + WJIT_CODE]
    cbz x5, js_jit_get_page_stats.w_next
    and x5, x5, #0xfffffffffffff000
    mov w2, #0
js_jit_get_page_stats.w_dup:
    cmp w2, w3
    b.hs js_jit_get_page_stats.w_add_pages
    mov x13, #72    // imul rax, rdx, WJIT_SIZE
    mul x8, x2, x13
    add x9, x19, x8
    // cmp dword [r10 + WJIT_ACTIVE], 0
    ldr w14, [x9]
    cbz w14, js_jit_get_page_stats.w_dup_next
    ldr x10, [x9, #8]    // mov r11, [r10 + WJIT_CODE]
    and x10, x10, #0xfffffffffffff000
    cmp x10, x5
    b.eq js_jit_get_page_stats.w_next
js_jit_get_page_stats.w_dup_next:
    add w2, w2, #1
    b js_jit_get_page_stats.w_dup
js_jit_get_page_stats.w_add_pages:
    ldr w8, [x4, #4]    // mov eax, [r8 + WJIT_CODE_SIZE]
    cbz w8, js_jit_get_page_stats.w_one_pg
    add w8, w8, #4095
    lsr w8, w8, #12
    add x23, x23, x8
    b js_jit_get_page_stats.w_next
js_jit_get_page_stats.w_one_pg:
    add x23, x23, #1
js_jit_get_page_stats.w_next:
    add w3, w3, #1
    b js_jit_get_page_stats.w_loop

js_jit_get_page_stats.write_out:
    cbz x21, js_jit_get_page_stats.skip_pg
    str x23, [x21]
js_jit_get_page_stats.skip_pg:
    cbz x22, js_jit_get_page_stats.skip_by
    str x24, [x22]
js_jit_get_page_stats.skip_by:
    mov x8, x23
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// js_jit_free(rdi=vm_ptr)
// Unmaps all JIT code pages owned by vm_ptr and clears cache slots.
// ============================================================================
js_jit_free:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    cbz x19, js_jit_free.done
    adrp x21, jit_cache
    add x21, x21, :lo12:jit_cache
    mov w22, #0
js_jit_free.loop:
    cmp w22, #64    // cmp r13d, JCACHE_CAP
    b.hs js_jit_free.done
    ldr x14, [x21]    // cmp [r12 + JCACHE_VM], rbx
    cmp x14, x19
    b.ne js_jit_free.next
    ldr x0, [x21, #16]    // mov rdi, [r12 + JCACHE_CODE]
    cbz x0, js_jit_free.clear
    mov w1, #4096    // mov rsi, JIT_PAGE_SIZE
    call sys_munmap
js_jit_free.clear:
    mov x0, x21
    mov w1, #80    // mov esi, JCACHE_SIZE
    call mem_zero
js_jit_free.next:
    add x21, x21, #80    // add r12, JCACHE_SIZE
    add w22, w22, #1
    b js_jit_free.loop
js_jit_free.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Code Emission Helpers (assume rbx = JitCtx*)
// ============================================================================
emit1:
    ldr w3, [x19, #8]    // mov ecx, [rbx + JCTX_LEN]
    cmp w3, #4032    // cmp ecx, JIT_CODE_LIMIT
    b.hs emit1.err
    ldr x2, [x19]    // mov rdx, [rbx + JCTX_CODE]
    strb w8, [x2, x3]
    add w3, w3, #1
    str w3, [x19, #8]    // mov [rbx + JCTX_LEN], ecx
    return
emit1.err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
    return

emit4:
    ldr w3, [x19, #8]    // mov ecx, [rbx + JCTX_LEN]
    cmp w3, #4032    // cmp ecx, JIT_CODE_LIMIT
    b.hs emit4.err
    ldr x2, [x19]    // mov rdx, [rbx + JCTX_CODE]
    str w8, [x2, x3]
    add w3, w3, #4
    str w3, [x19, #8]    // mov [rbx + JCTX_LEN], ecx
    return
emit4.err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
    return

emit8:
    ldr w3, [x19, #8]    // mov ecx, [rbx + JCTX_LEN]
    cmp w3, #4032    // cmp ecx, JIT_CODE_LIMIT
    b.hs emit8.err
    ldr x2, [x19]    // mov rdx, [rbx + JCTX_CODE]
    str x8, [x2, x3]
    add w3, w3, #8
    str w3, [x19, #8]    // mov [rbx + JCTX_LEN], ecx
    return
emit8.err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
    return

// emit_bytes(rsi=src, ecx=count)
emit_bytes:
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    add w8, w2, w3
    cmp w8, #4032    // cmp eax, JIT_CODE_LIMIT
    b.hs emit_bytes.err
    ldr x0, [x19]    // mov rdi, [rbx + JCTX_CODE]
    add x0, x0, x2
    str w8, [x19, #8]    // mov [rbx + JCTX_LEN], eax
// small copy loop
emit_bytes.cp:
    cbz w3, emit_bytes.done
    ldrb w14, [x1]
    bfi x8, x14, #0, #8
    strb w8, [x0]
    add x1, x1, #1
    add x0, x0, #1
    sub w3, w3, #1
    b emit_bytes.cp
emit_bytes.done:
    return
emit_bytes.err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
    return

// emit_imm64(rax=int64) -> emits mov eax, imm32 / mov rax, sign_ext(imm32) / movabs rax, imm64
emit_imm64:
    str x21, [x28, #-8]!
    mov x21, x8
    mov w3, #0x7fffffff
    cmp x21, x3
    b.hi emit_imm64.chk_s32
// Unsigned 0..2^31-1: B8 imm32
    mov w14, #184
    bfi x8, x14, #0, #8
    call emit1
    mov w8, w21
    call emit4
    ldr x21, [x28], #8
    return
emit_imm64.chk_s32:
    sxtw x3, w21
    cmp x21, x3
    b.ne emit_imm64.full64
// Signed 32-bit: 48 C7 C0 imm32
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #199
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call emit1
    mov w8, w21
    call emit4
    ldr x21, [x28], #8
    return
emit_imm64.full64:
// Full 64-bit: 48 B8 imm64
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #184
    bfi x8, x14, #0, #8
    call emit1
    mov x8, x21
    call emit8
    ldr x21, [x28], #8
    return

// emit_load_slot(eax=slot 0..31) -> 48 8B 45 disp8 (0..15) or 48 8B 85 disp32 (16..31)
emit_load_slot:
    str x21, [x28, #-8]!
    add w8, w8, #1
    mov w13, #-8
    mul w8, w8, w13
    mov w21, w8
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #139
    bfi x8, x14, #0, #8
    call emit1
    cmn w21, #128
    b.lt emit_load_slot.d32
    mov w14, #69
    bfi x8, x14, #0, #8
    call emit1
    bfi x8, x21, #0, #8
    call emit1
    ldr x21, [x28], #8
    return
emit_load_slot.d32:
    mov w14, #133
    bfi x8, x14, #0, #8
    call emit1
    mov w8, w21
    call emit4
    ldr x21, [x28], #8
    return

// emit_store_slot(eax=slot 0..31) -> 48 89 45 disp8 (0..15) or 48 89 85 disp32 (16..31)
emit_store_slot:
    str x21, [x28, #-8]!
    add w8, w8, #1
    mov w13, #-8
    mul w8, w8, w13
    mov w21, w8
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call emit1
    cmn w21, #128
    b.lt emit_store_slot.d32
    mov w14, #69
    bfi x8, x14, #0, #8
    call emit1
    bfi x8, x21, #0, #8
    call emit1
    ldr x21, [x28], #8
    return
emit_store_slot.d32:
    mov w14, #133
    bfi x8, x14, #0, #8
    call emit1
    mov w8, w21
    call emit4
    ldr x21, [x28], #8
    return

// emit_jz_ph() -> eax = rel32 patch offset (test rax, rax; jz rel32)
emit_jz_ph:
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #132
    bfi x8, x14, #0, #8
    call emit1
    ldr w8, [x19, #8]    // mov eax, [rbx + JCTX_LEN]
    str x8, [x28, #-8]!
    mov w8, #0
    call emit4
    ldr x8, [x28], #8
    return

// emit_jnz_ph() -> eax = rel32 patch offset (test rax, rax; jnz rel32)
emit_jnz_ph:
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call emit1
    ldr w8, [x19, #8]    // mov eax, [rbx + JCTX_LEN]
    str x8, [x28, #-8]!
    mov w8, #0
    call emit4
    ldr x8, [x28], #8
    return

// emit_jmp_ph() -> eax = rel32 patch offset (jmp rel32)
emit_jmp_ph:
    mov w14, #233
    bfi x8, x14, #0, #8
    call emit1
    ldr w8, [x19, #8]    // mov eax, [rbx + JCTX_LEN]
    str x8, [x28, #-8]!
    mov w8, #0
    call emit4
    ldr x8, [x28], #8
    return

// emit_jmp_to(eax=target_offset) -> jmp rel32
emit_jmp_to:
    str x21, [x28, #-8]!
    mov w21, w8
    mov w14, #233
    bfi x8, x14, #0, #8
    call emit1
    mov w8, w21
    ldr w3, [x19, #8]    // mov ecx, [rbx + JCTX_LEN]
    add w3, w3, #4
    sub w8, w8, w3
    call emit4
    ldr x21, [x28], #8
    return

// patch_rel32(eax=patch_off, edx=target_off)
patch_rel32:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, patch_rel32.done
    add w3, w8, #4
    sub w2, w2, w3
    ldr x4, [x19]    // mov r8, [rbx + JCTX_CODE]
    str w2, [x4, x8]
patch_rel32.done:
    return

// ============================================================================
// Local Variable Table Helpers (rbx = JitCtx*)
// ============================================================================

// jit_find_local(rsi=name, rdx=len) -> eax = slot (0..15) or -1
jit_find_local:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    mov x21, x1
    mov x22, x2
    mov w23, #0
jit_find_local.loop:
    ldr w15, [x19, #44]    // cmp r14d, [rbx + JCTX_LOC_CNT]
    cmp w23, w15
    b.hs jit_find_local.miss
    mov x13, #40    // imul rax, r14, JLOC_SIZE
    mul x8, x23, x13
    add x3, x19, x8    // lea rcx, [rbx + JCTX_LOCALS + rax]
    add x3, x3, #160
    ldr w14, [x3, #32]    // cmp [rcx + JLOC_LEN], r13d
    cmp w14, w22
    b.ne jit_find_local.next
    mov x0, x3    // lea rdi, [rcx + JLOC_NAME]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    cbnz w8, jit_find_local.hit
jit_find_local.next:
    add w23, w23, #1
    b jit_find_local.loop
jit_find_local.hit:
    mov w8, w23
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return
jit_find_local.miss:
    mov w8, #-1
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// jit_add_local(rsi=name, rdx=len) -> eax = slot (0..15) or -1 (sets JCTX_ERR)
jit_add_local:
    stp x22, x21, [x28, #-16]!
    mov x21, x1
    mov x22, x2
    call jit_find_local
    cmp w8, #0
    b.pl jit_add_local.done
    ldr w8, [x19, #44]    // mov eax, [rbx + JCTX_LOC_CNT]
    cmp w8, #32    // cmp eax, JLOC_MAX
    b.hs jit_add_local.full
    cmp x22, #31
    b.hi jit_add_local.full
    ldr w14, [x19, #44]    // inc dword [rbx + JCTX_LOC_CNT]
    add w14, w14, #1
    str w14, [x19, #44]
    str x8, [x28, #-8]!
    mov x13, #40    // imul rcx, rax, JLOC_SIZE
    mul x3, x8, x13
    add x0, x19, x3    // lea rdi, [rbx + JCTX_LOCALS + rcx]
    add x0, x0, #160
    str w22, [x0, #32]    // mov [rdi + JLOC_LEN], r13d
    mov x1, x21
    mov x2, x22
    str x0, [x28, #-8]!
    call mem_copy
    ldr x0, [x28], #8
    strb wzr, [x0, x22]
    ldr x8, [x28], #8
jit_add_local.done:
    ldp x22, x21, [x28], #16
    return
jit_add_local.full:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
    mov w8, #-1
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// Self-Contained JIT Lexer (rbx = JitCtx*)
// ============================================================================
jit_is_id_start:
    and w14, w8, #0xff
    cmp w14, #95
    b.eq jit_is_id_start.y
    and w14, w8, #0xff
    cmp w14, #36
    b.eq jit_is_id_start.y
    and w3, w8, #0xff
    orr w3, w3, #0x20
    and w14, w3, #0xff
    cmp w14, #97
    b.lo jit_is_id_start.n
    and w14, w3, #0xff
    cmp w14, #122
    b.hi jit_is_id_start.n
jit_is_id_start.y:
    mov w8, #1
    return
jit_is_id_start.n:
    mov w8, #0
    return

jit_is_id_char:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo jit_is_id_start
    and w14, w8, #0xff
    cmp w14, #57
    b.ls jit_is_id_char.y
    b jit_is_id_start
jit_is_id_char.y:
    mov w8, #1
    return

jit_lex:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    ldr x21, [x19, #16]    // mov r12, [rbx + JCTX_SRC]
    ldr x22, [x19, #24]    // mov r13, [rbx + JCTX_SRC_LEN]
    ldr x23, [x19, #32]    // mov r14, [rbx + JCTX_POS]

jit_lex.skip:
    cmp x23, x22
    b.hs jit_lex.eof
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls jit_lex.s_inc
    and w14, w8, #0xff
    cmp w14, #47
    b.ne jit_lex.tok
    add x3, x23, #1
    cmp x3, x22
    b.hs jit_lex.tok
    ldrb w2, [x21, x3]
    and w14, w2, #0xff
    cmp w14, #47
    b.eq jit_lex.lcmt
    and w14, w2, #0xff
    cmp w14, #42
    b.eq jit_lex.bcmt
    b jit_lex.tok
jit_lex.s_inc:
    add x23, x23, #1
    b jit_lex.skip
jit_lex.lcmt:
    add x23, x23, #2
jit_lex.lc_l:
    cmp x23, x22
    b.hs jit_lex.eof
    ldrb w14, [x21, x23]
    cmp w14, #10
    b.eq jit_lex.s_inc
    add x23, x23, #1
    b jit_lex.lc_l
jit_lex.bcmt:
    add x23, x23, #2
jit_lex.bc_l:
    add x3, x23, #1
    cmp x3, x22
    b.hs jit_lex.eof
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne jit_lex.bc_i
    ldrb w14, [x21, x3]
    cmp w14, #47
    b.ne jit_lex.bc_i
    add x23, x23, #2
    b jit_lex.skip
jit_lex.bc_i:
    add x23, x23, #1
    b jit_lex.bc_l

jit_lex.eof:
    str x23, [x19, #32]    // mov [rbx + JCTX_POS], r14
    str wzr, [x19, #40]    // mov dword [rbx + JCTX_TOK], JT_EOF
    b jit_lex.ret

jit_lex.tok:
    add x8, x21, x23
    str x8, [x19, #48]    // mov [rbx + JCTX_TOK_PTR], rax
    mov x14, #1    // mov qword [rbx + JCTX_TOK_LEN], 1
    str x14, [x19, #56]
    ldrb w8, [x21, x23]

    and w14, w8, #0xff
    cmp w14, #48
    b.lo jit_lex.chk_id
    and w14, w8, #0xff
    cmp w14, #57
    b.ls jit_lex.num

jit_lex.chk_id:
    call jit_is_id_start
    cbnz w8, jit_lex.ident

    ldrb w8, [x21, x23]
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #40
    b.eq jit_lex.t_lp
    and w14, w8, #0xff
    cmp w14, #41
    b.eq jit_lex.t_rp
    and w14, w8, #0xff
    cmp w14, #123
    b.eq jit_lex.t_lb
    and w14, w8, #0xff
    cmp w14, #125
    b.eq jit_lex.t_rb
    and w14, w8, #0xff
    cmp w14, #59
    b.eq jit_lex.t_semi
    and w14, w8, #0xff
    cmp w14, #44
    b.eq jit_lex.t_comma
    and w14, w8, #0xff
    cmp w14, #63
    b.eq jit_lex.t_qmark
    and w14, w8, #0xff
    cmp w14, #58
    b.eq jit_lex.t_colon
    and w14, w8, #0xff
    cmp w14, #37
    b.eq jit_lex.t_pct
    and w14, w8, #0xff
    cmp w14, #43
    b.eq jit_lex.t_plus
    and w14, w8, #0xff
    cmp w14, #45
    b.eq jit_lex.t_minus
    and w14, w8, #0xff
    cmp w14, #42
    b.eq jit_lex.t_star
    and w14, w8, #0xff
    cmp w14, #47
    b.eq jit_lex.t_slash
    and w14, w8, #0xff
    cmp w14, #33
    b.eq jit_lex.t_bang
    and w14, w8, #0xff
    cmp w14, #61
    b.eq jit_lex.t_eq
    and w14, w8, #0xff
    cmp w14, #60
    b.eq jit_lex.t_lt
    and w14, w8, #0xff
    cmp w14, #62
    b.eq jit_lex.t_gt
    and w14, w8, #0xff
    cmp w14, #38
    b.eq jit_lex.t_amp
    and w14, w8, #0xff
    cmp w14, #124
    b.eq jit_lex.t_pipe
    and w14, w8, #0xff
    cmp w14, #94
    b.eq jit_lex.t_xor
    and w14, w8, #0xff
    cmp w14, #126
    b.eq jit_lex.t_not
// Unsupported (strings, dots, brackets, etc.)
    mov w14, #99    // mov dword [rbx + JCTX_TOK], JT_UNSUP
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_lp:
    mov w14, #3    // .t_lp:      mov dword [rbx + JCTX_TOK], JT_LPAREN
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_rp:
    mov w14, #4    // .t_rp:      mov dword [rbx + JCTX_TOK], JT_RPAREN
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_lb:
    mov w14, #5    // .t_lb:      mov dword [rbx + JCTX_TOK], JT_LBRACE
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_rb:
    mov w14, #6    // .t_rb:      mov dword [rbx + JCTX_TOK], JT_RBRACE
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_semi:
    mov w14, #7    // .t_semi:    mov dword [rbx + JCTX_TOK], JT_SEMI
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_comma:
    mov w14, #8    // .t_comma:   mov dword [rbx + JCTX_TOK], JT_COMMA
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_qmark:
    mov w14, #9    // .t_qmark:   mov dword [rbx + JCTX_TOK], JT_QMARK
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_colon:
    mov w14, #10    // .t_colon:   mov dword [rbx + JCTX_TOK], JT_COLON
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_pct:
    mov w14, #15    // .t_pct:     mov dword [rbx + JCTX_TOK], JT_PERCENT
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_plus:
    cmp x23, x22
    b.hs jit_lex.tp1
    ldrb w14, [x21, x23]
    cmp w14, #43
    b.eq jit_lex.tpp
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.eq jit_lex.tpe
jit_lex.tp1:
    mov w14, #11    // mov dword [rbx + JCTX_TOK], JT_PLUS
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.tpp:
    add x23, x23, #1
    mov w14, #22    // mov dword [rbx + JCTX_TOK], JT_PLUSPLUS
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.tpe:
    add x23, x23, #1
    mov w14, #18    // mov dword [rbx + JCTX_TOK], JT_PLUSEQ
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_minus:
    cmp x23, x22
    b.hs jit_lex.tm1
    ldrb w14, [x21, x23]
    cmp w14, #45
    b.eq jit_lex.tmm
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.eq jit_lex.tme
jit_lex.tm1:
    mov w14, #12    // mov dword [rbx + JCTX_TOK], JT_MINUS
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.tmm:
    add x23, x23, #1
    mov w14, #23    // mov dword [rbx + JCTX_TOK], JT_MINUSMINUS
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.tme:
    add x23, x23, #1
    mov w14, #19    // mov dword [rbx + JCTX_TOK], JT_MINUSEQ
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_star:
    cmp x23, x22
    b.hs jit_lex.ts1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne jit_lex.ts1
    add x23, x23, #1
    mov w14, #20    // mov dword [rbx + JCTX_TOK], JT_STAREQ
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.ts1:
    mov w14, #13    // mov dword [rbx + JCTX_TOK], JT_STAR
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_slash:
    cmp x23, x22
    b.hs jit_lex.tsl1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne jit_lex.tsl1
    add x23, x23, #1
    mov w14, #21    // mov dword [rbx + JCTX_TOK], JT_SLASHEQ
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.tsl1:
    mov w14, #14    // mov dword [rbx + JCTX_TOK], JT_SLASH
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_bang:
    cmp x23, x22
    b.hs jit_lex.tb1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne jit_lex.tb1
    add x23, x23, #1
    cmp x23, x22
    b.hs jit_lex.tb_ne
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne jit_lex.tb_ne
    add x23, x23, #1
jit_lex.tb_ne:
    mov w14, #25    // mov dword [rbx + JCTX_TOK], JT_NEQ
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.tb1:
    mov w14, #16    // mov dword [rbx + JCTX_TOK], JT_BANG
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_eq:
    cmp x23, x22
    b.hs jit_lex.te_ass
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.eq jit_lex.te_bad
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne jit_lex.te_ass
    add x23, x23, #1
    cmp x23, x22
    b.hs jit_lex.te_eq
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne jit_lex.te_eq
    add x23, x23, #1
jit_lex.te_eq:
    mov w14, #24    // mov dword [rbx + JCTX_TOK], JT_EQ
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.te_bad:
    add x23, x23, #1
    mov w14, #99    // mov dword [rbx + JCTX_TOK], JT_UNSUP
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.te_ass:
    mov w14, #17    // mov dword [rbx + JCTX_TOK], JT_ASSIGN
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_lt:
    cmp x23, x22
    b.hs jit_lex.tlt1
    ldrb w14, [x21, x23]
    cmp w14, #60
    b.eq jit_lex.t_shl
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne jit_lex.tlt1
    add x23, x23, #1
    mov w14, #27    // mov dword [rbx + JCTX_TOK], JT_LE
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_shl:
    add x23, x23, #1
    mov w14, #43    // mov dword [rbx + JCTX_TOK], JT_SHL
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.tlt1:
    mov w14, #26    // mov dword [rbx + JCTX_TOK], JT_LT
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_gt:
    cmp x23, x22
    b.hs jit_lex.tgt1
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.eq jit_lex.t_shr_chk
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne jit_lex.tgt1
    add x23, x23, #1
    mov w14, #29    // mov dword [rbx + JCTX_TOK], JT_GE
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_shr_chk:
    add x23, x23, #1
    cmp x23, x22
    b.hs jit_lex.t_sar
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.ne jit_lex.t_sar
    add x23, x23, #1
    mov w14, #45    // mov dword [rbx + JCTX_TOK], JT_SHR
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_sar:
    mov w14, #44    // mov dword [rbx + JCTX_TOK], JT_SAR
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.tgt1:
    mov w14, #28    // mov dword [rbx + JCTX_TOK], JT_GT
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_amp:
    cmp x23, x22
    b.hs jit_lex.t_band
    ldrb w14, [x21, x23]
    cmp w14, #38
    b.ne jit_lex.t_band
    add x23, x23, #1
    mov w14, #30    // mov dword [rbx + JCTX_TOK], JT_AND
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_band:
    mov w14, #39    // mov dword [rbx + JCTX_TOK], JT_BITAND
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_pipe:
    cmp x23, x22
    b.hs jit_lex.t_bor
    ldrb w14, [x21, x23]
    cmp w14, #124
    b.ne jit_lex.t_bor
    add x23, x23, #1
    mov w14, #31    // mov dword [rbx + JCTX_TOK], JT_OR
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.t_bor:
    mov w14, #40    // mov dword [rbx + JCTX_TOK], JT_BITOR
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_xor:
    mov w14, #41    // mov dword [rbx + JCTX_TOK], JT_BITXOR
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_not:
    mov w14, #42    // mov dword [rbx + JCTX_TOK], JT_BITNOT
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.t_unsup:
    mov w14, #99    // mov dword [rbx + JCTX_TOK], JT_UNSUP
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.num:
    mov x24, x23
    ldrb w14, [x21, x23]
    cmp w14, #48
    b.ne jit_lex.dec
    add x3, x23, #1
    cmp x3, x22
    b.hs jit_lex.dec
    ldrb w8, [x21, x3]
    and w14, w8, #0xff
    cmp w14, #120
    b.eq jit_lex.hex
    and w14, w8, #0xff
    cmp w14, #88
    b.eq jit_lex.hex
jit_lex.dec:
    mov w8, #0
jit_lex.dec_l:
    cmp x23, x22
    b.hs jit_lex.num_ok
    ldrb w3, [x21, x23]
    and w14, w3, #0xff
    cmp w14, #46
    b.eq jit_lex.t_unsup    // floats -> fallback to interpreter
    sub w3, w3, #48
    cmp w3, #9
    b.hi jit_lex.num_ok
    mov x13, #10
    mul x8, x8, x13
    add x8, x8, x3
    add x23, x23, #1
    b jit_lex.dec_l
jit_lex.hex:
    add x23, x23, #2
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    add x2, x19, #64    // lea rdx, [rbx + JCTX_TOK_INT]
    call hex_to_u64
    add x23, x23, x8
    mov w14, #1    // mov dword [rbx + JCTX_TOK], JT_INT
    str w14, [x19, #40]
    b jit_lex.save
jit_lex.num_ok:
    str x8, [x19, #64]    // mov [rbx + JCTX_TOK_INT], rax
    mov w14, #1    // mov dword [rbx + JCTX_TOK], JT_INT
    str w14, [x19, #40]
    b jit_lex.save

jit_lex.ident:
    mov x24, x23
    add x23, x23, #1
jit_lex.id_l:
    cmp x23, x22
    b.hs jit_lex.id_end
    ldrb w8, [x21, x23]
    call jit_is_id_char
    cbz w8, jit_lex.id_end
    add x23, x23, #1
    b jit_lex.id_l
jit_lex.id_end:
    str x23, [x19, #32]    // mov [rbx + JCTX_POS], r14
    sub x23, x23, x24    // len
    str x23, [x19, #56]    // mov [rbx + JCTX_TOK_LEN], r14
    add x24, x21, x24    // ptr
    str x24, [x19, #48]    // mov [rbx + JCTX_TOK_PTR], r15

// Check keywords
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_let
    add x2, x2, :lo12:jkw_let
    mov w3, #3
    call str_eq
    cbnz w8, jit_lex.k_let
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_var
    add x2, x2, :lo12:jkw_var
    mov w3, #3
    call str_eq
    cbnz w8, jit_lex.k_let
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_const
    add x2, x2, :lo12:jkw_const
    mov w3, #5
    call str_eq
    cbnz w8, jit_lex.k_let
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_if
    add x2, x2, :lo12:jkw_if
    mov w3, #2
    call str_eq
    cbnz w8, jit_lex.k_if
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_else
    add x2, x2, :lo12:jkw_else
    mov w3, #4
    call str_eq
    cbnz w8, jit_lex.k_else
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_while
    add x2, x2, :lo12:jkw_while
    mov w3, #5
    call str_eq
    cbnz w8, jit_lex.k_while
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_for
    add x2, x2, :lo12:jkw_for
    mov w3, #3
    call str_eq
    cbnz w8, jit_lex.k_for
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_return
    add x2, x2, :lo12:jkw_return
    mov w3, #6
    call str_eq
    cbnz w8, jit_lex.k_ret
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_break
    add x2, x2, :lo12:jkw_break
    mov w3, #5
    call str_eq
    cbnz w8, jit_lex.k_brk
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_true
    add x2, x2, :lo12:jkw_true
    mov w3, #4
    call str_eq
    cbnz w8, jit_lex.k_true
    mov x0, x24
    mov x1, x23
    adrp x2, jkw_false
    add x2, x2, :lo12:jkw_false
    mov w3, #5
    call str_eq
    cbnz w8, jit_lex.k_false

    mov w14, #2    // mov dword [rbx + JCTX_TOK], JT_IDENT
    str w14, [x19, #40]
    b jit_lex.ret

jit_lex.k_let:
    mov w14, #32    // .k_let:     mov dword [rbx + JCTX_TOK], JT_LET
    str w14, [x19, #40]
    b jit_lex.ret
jit_lex.k_if:
    mov w14, #33    // .k_if:      mov dword [rbx + JCTX_TOK], JT_IF
    str w14, [x19, #40]
    b jit_lex.ret
jit_lex.k_else:
    mov w14, #34    // .k_else:    mov dword [rbx + JCTX_TOK], JT_ELSE
    str w14, [x19, #40]
    b jit_lex.ret
jit_lex.k_while:
    mov w14, #35    // .k_while:   mov dword [rbx + JCTX_TOK], JT_WHILE
    str w14, [x19, #40]
    b jit_lex.ret
jit_lex.k_for:
    mov w14, #36    // .k_for:     mov dword [rbx + JCTX_TOK], JT_FOR
    str w14, [x19, #40]
    b jit_lex.ret
jit_lex.k_ret:
    mov w14, #37    // .k_ret:     mov dword [rbx + JCTX_TOK], JT_RETURN
    str w14, [x19, #40]
    b jit_lex.ret
jit_lex.k_brk:
    mov w14, #38    // .k_brk:     mov dword [rbx + JCTX_TOK], JT_BREAK
    str w14, [x19, #40]
    b jit_lex.ret
jit_lex.k_true:
    mov w14, #1    // .k_true:    mov dword [rbx + JCTX_TOK], JT_INT
    str w14, [x19, #40]
    mov x14, #1    // mov qword [rbx + JCTX_TOK_INT], 1
    str x14, [x19, #64]
    b jit_lex.ret
jit_lex.k_false:
    mov w14, #1    // .k_false:   mov dword [rbx + JCTX_TOK], JT_INT
    str w14, [x19, #40]
    str xzr, [x19, #64]    // mov qword [rbx + JCTX_TOK_INT], 0
    b jit_lex.ret

jit_lex.save:
    str x23, [x19, #32]    // mov [rbx + JCTX_POS], r14
jit_lex.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

jit_expect:
// eax = expected token kind
    ldr w14, [x19, #40]    // cmp [rbx + JCTX_TOK], eax
    cmp w14, w8
    b.ne jit_expect.bad
    call jit_lex
    mov w8, #1
    return
jit_expect.bad:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
    mov w8, #0
    return

// ============================================================================
// Expression Compiler (rbx = JitCtx*, leaves int64 result in native RAX)
// ============================================================================

jit_compile_primary:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_primary.done

    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #1    // cmp eax, JT_INT
    b.eq jit_compile_primary.p_int
    cmp w8, #3    // cmp eax, JT_LPAREN
    b.eq jit_compile_primary.p_paren
    cmp w8, #2    // cmp eax, JT_IDENT
    b.eq jit_compile_primary.p_ident
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
    b jit_compile_primary.done

jit_compile_primary.p_int:
    ldr x8, [x19, #64]    // mov rax, [rbx + JCTX_TOK_INT]
    call emit_imm64
    call jit_lex
    b jit_compile_primary.done

jit_compile_primary.p_paren:
    call jit_lex
    call jit_compile_expr
    mov w8, #4    // mov eax, JT_RPAREN
    call jit_expect
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_primary.done

jit_compile_primary.p_ident:
    ldr x21, [x19, #48]    // mov r12, [rbx + JCTX_TOK_PTR]
    ldr x22, [x19, #56]    // mov r13, [rbx + JCTX_TOK_LEN]
    call jit_lex

// Check for direct self-recursive call: fn_name(args...)
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_LPAREN
    cmp w14, #3
    b.eq jit_compile_primary.p_self_call

// Local / parameter variable load
    mov x1, x21
    mov x2, x22
    call jit_find_local
    cmp w8, #0
    b.mi jit_compile_primary.p_err    // undeclared / global -> fallback to interpreter!
    str w8, [x19, #88]    // mov [rbx + JCTX_LAST_SLOT], eax
    call emit_load_slot
    b jit_compile_primary.done

jit_compile_primary.p_self_call:
// Must match current function's own name
    ldr w3, [x19, #80]    // mov ecx, [rbx + JCTX_FN_NLEN]
    cbz w3, jit_compile_primary.p_err
    cmp x3, x22
    b.ne jit_compile_primary.p_err
    mov x0, x21
    mov x1, x22
    ldr x2, [x19, #72]    // mov rdx, [rbx + JCTX_FN_NAME]
    call str_eq
    cbz w8, jit_compile_primary.p_err

    call jit_lex    // consume '('
    mov w23, #0    // argc = 0
jit_compile_primary.arg_loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_primary.done
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_RPAREN
    cmp w14, #4
    b.eq jit_compile_primary.arg_end
    cmp w23, #6
    b.hs jit_compile_primary.p_err    // >6 args -> fallback
    call jit_compile_assign
// push rax (50)
    mov w14, #80
    bfi x8, x14, #0, #8
    call emit1
    add w23, w23, #1
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_COMMA
    cmp w14, #8
    b.ne jit_compile_primary.arg_loop
    call jit_lex
    b jit_compile_primary.arg_loop

jit_compile_primary.arg_end:
    call jit_lex    // consume ')'
// Pad missing arguments up to param_count with 0 (6A 00 = push 0)
jit_compile_primary.pad_args:
    ldr w15, [x19, #84]    // cmp r14d, [rbx + JCTX_FN_PARAMS]
    cmp w23, w15
    b.hs jit_compile_primary.pop_args
    mov w14, #106
    bfi x8, x14, #0, #8
    call emit1
    bfi x8, xzr, #0, #8
    call emit1
    add w23, w23, #1
    b jit_compile_primary.pad_args

jit_compile_primary.pop_args:
// Pop arguments in reverse order into r9(5), r8(4), rcx(3), rdx(2), rsi(1), rdi(0)
    adrp x21, arg_pop_op
    add x21, x21, :lo12:arg_pop_op
jit_compile_primary.pop_l:
    cbz w23, jit_compile_primary.emit_call
    sub w23, w23, #1
    cmp w23, #4
    b.lo jit_compile_primary.pop_no_rex
    mov w14, #65    // REX.B for r8/r9
    bfi x8, x14, #0, #8
    call emit1
jit_compile_primary.pop_no_rex:
    ldrb w14, [x21, x23]
    bfi x8, x14, #0, #8
    call emit1
    b jit_compile_primary.pop_l

jit_compile_primary.emit_call:
// Emit direct native self-call: E8 rel32 (target = offset 0)
    mov w14, #232
    bfi x8, x14, #0, #8
    call emit1
    ldr w8, [x19, #8]    // mov eax, [rbx + JCTX_LEN]
    add w8, w8, #4
    neg w8, w8
    call emit4
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_primary.done

jit_compile_primary.p_err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
jit_compile_primary.done:
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

jit_compile_postfix:
    call jit_compile_primary
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_postfix.done
    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #22    // cmp eax, JT_PLUSPLUS
    b.eq jit_compile_postfix.inc
    cmp w8, #23    // cmp eax, JT_MINUSMINUS
    b.eq jit_compile_postfix.dec
    return
jit_compile_postfix.inc:
    mov w14, #69    // add qword [rbp+disp8], 1 (ModRM /0)
    bfi x4, x14, #0, #8
    b jit_compile_postfix.do_id
jit_compile_postfix.dec:
    mov w14, #109    // sub qword [rbp+disp8], 1 (ModRM /5)
    bfi x4, x14, #0, #8
jit_compile_postfix.do_id:
    ldr w3, [x19, #88]    // mov ecx, [rbx + JCTX_LAST_SLOT]
    cmp w3, #0
    b.mi jit_compile_postfix.err
    stp x3, x4, [x28, #-16]!
    call jit_lex
    ldp x3, x4, [x28], #16
// Old value is already in rax; update [rbp+disp] in place!
    add w3, w3, #1
    mov w13, #-8
    mul w3, w3, w13
    stp x4, x3, [x28, #-16]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #131
    bfi x8, x14, #0, #8
    call emit1
    ldr x8, [x28], #8    // ModRM (0x45 or 0x6D for disp8)
    ldr x3, [x28], #8    // disp
    cmn w3, #128
    b.lt jit_compile_postfix.id_d32
    str x3, [x28, #-8]!
    call emit1
    ldr x8, [x28], #8    // disp8
    call emit1
    b jit_compile_postfix.id_imm
jit_compile_postfix.id_d32:
    add w14, w8, #64    // disp8 ModRM (01) -> disp32 ModRM (10): 45->85, 6D->AD
    bfi x8, x14, #0, #8
    str x3, [x28, #-8]!
    call emit1
    ldr x8, [x28], #8
    call emit4
jit_compile_postfix.id_imm:
    mov w14, #1
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
jit_compile_postfix.done:
    return
jit_compile_postfix.err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
    return

jit_compile_unary:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_unary.done
    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #12    // cmp eax, JT_MINUS
    b.eq jit_compile_unary.u_neg
    cmp w8, #11    // cmp eax, JT_PLUS
    b.eq jit_compile_unary.u_plus
    cmp w8, #16    // cmp eax, JT_BANG
    b.eq jit_compile_unary.u_not
    cmp w8, #42    // cmp eax, JT_BITNOT
    b.eq jit_compile_unary.u_bnot
    cmp w8, #22    // cmp eax, JT_PLUSPLUS
    b.eq jit_compile_unary.u_pinc
    cmp w8, #23    // cmp eax, JT_MINUSMINUS
    b.eq jit_compile_unary.u_pdec
    b jit_compile_postfix

jit_compile_unary.u_bnot:
    call jit_lex
    call jit_compile_unary
// not rax: 48 F7 D0
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #247
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #208
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    return

jit_compile_unary.u_neg:
    call jit_lex
    call jit_compile_unary
// neg rax: 48 F7 D8
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #247
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #216
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    return
jit_compile_unary.u_plus:
    call jit_lex
    call jit_compile_unary
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    return
jit_compile_unary.u_not:
    call jit_lex
    call jit_compile_unary
    adrp x1, mc_not_rax
    add x1, x1, :lo12:mc_not_rax
    mov w3, #9    // mov ecx, MC_NOT_LEN
    call emit_bytes
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    return
jit_compile_unary.u_pinc:
    mov w14, #192    // add rax, 1 (48 83 C0 01)
    bfi x4, x14, #0, #8
    b jit_compile_unary.u_pid
jit_compile_unary.u_pdec:
    mov w14, #232    // sub rax, 1 (48 83 E8 01)
    bfi x4, x14, #0, #8
jit_compile_unary.u_pid:
    str x4, [x28, #-8]!
    call jit_lex
    call jit_compile_unary
    ldr x4, [x28], #8
    ldr w3, [x19, #88]    // mov ecx, [rbx + JCTX_LAST_SLOT]
    cmp w3, #0
    b.mi jit_compile_unary.u_err
    stp x4, x3, [x28, #-16]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #131
    bfi x8, x14, #0, #8
    call emit1
    ldr x8, [x28], #8
    call emit1
    mov w14, #1
    bfi x8, x14, #0, #8
    call emit1
    ldr x8, [x28], #8
    call emit_store_slot
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
jit_compile_unary.done:
    return
jit_compile_unary.u_err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
    return

jit_compile_mul:
    str x21, [x28, #-8]!
    call jit_compile_unary
jit_compile_mul.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_mul.done
    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #13    // cmp eax, JT_STAR
    b.eq jit_compile_mul.op
    cmp w8, #14    // cmp eax, JT_SLASH
    b.eq jit_compile_mul.op
    cmp w8, #15    // cmp eax, JT_PERCENT
    b.eq jit_compile_mul.op
    b jit_compile_mul.done
jit_compile_mul.op:
    mov w21, w8
    mov w14, #80    // push rax
    bfi x8, x14, #0, #8
    call emit1
    call jit_lex
    call jit_compile_unary
    adrp x1, mc_pop_lhs    // mov rcx, rax; pop rax
    add x1, x1, :lo12:mc_pop_lhs
    mov w3, #4    // mov ecx, MC_POP_LHS_LEN
    call emit_bytes
    cmp w21, #13    // cmp r12d, JT_STAR
    b.eq jit_compile_mul.do_mul
    cmp w21, #14    // cmp r12d, JT_SLASH
    b.eq jit_compile_mul.do_div
    adrp x1, mc_mod_safe
    add x1, x1, :lo12:mc_mod_safe
    mov w3, #17    // mov ecx, MC_MOD_LEN
    call emit_bytes
    b jit_compile_mul.clr
jit_compile_mul.do_div:
    adrp x1, mc_div_safe
    add x1, x1, :lo12:mc_div_safe
    mov w3, #14    // mov ecx, MC_DIV_LEN
    call emit_bytes
    b jit_compile_mul.clr
jit_compile_mul.do_mul:
// imul rax, rcx: 48 0F AF C1
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #175
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #193
    bfi x8, x14, #0, #8
    call emit1
jit_compile_mul.clr:
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_mul.loop
jit_compile_mul.done:
    ldr x21, [x28], #8
    return

jit_compile_add:
    str x21, [x28, #-8]!
    call jit_compile_mul
jit_compile_add.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_add.done
    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #11    // cmp eax, JT_PLUS
    b.eq jit_compile_add.op
    cmp w8, #12    // cmp eax, JT_MINUS
    b.eq jit_compile_add.op
    b jit_compile_add.done
jit_compile_add.op:
    mov w21, w8
    mov w14, #80    // push rax
    bfi x8, x14, #0, #8
    call emit1
    call jit_lex
    call jit_compile_mul
    adrp x1, mc_pop_lhs    // mov rcx, rax; pop rax
    add x1, x1, :lo12:mc_pop_lhs
    mov w3, #4    // mov ecx, MC_POP_LHS_LEN
    call emit_bytes
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    cmp w21, #11    // cmp r12d, JT_PLUS
    b.ne jit_compile_add.sub
    mov w14, #1    // add rax, rcx (48 01 C8)
    bfi x8, x14, #0, #8
    b jit_compile_add.fin
jit_compile_add.sub:
    mov w14, #41    // sub rax, rcx (48 29 C8)
    bfi x8, x14, #0, #8
jit_compile_add.fin:
    call emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_add.loop
jit_compile_add.done:
    ldr x21, [x28], #8
    return

jit_compile_shift:
    str x21, [x28, #-8]!
    call jit_compile_add
jit_compile_shift.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_shift.done
    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #43    // cmp eax, JT_SHL
    b.eq jit_compile_shift.op
    cmp w8, #44    // cmp eax, JT_SAR
    b.eq jit_compile_shift.op
    cmp w8, #45    // cmp eax, JT_SHR
    b.eq jit_compile_shift.op
    b jit_compile_shift.done
jit_compile_shift.op:
    mov w21, w8
    mov w14, #80    // push rax
    bfi x8, x14, #0, #8
    call emit1
    call jit_lex
    call jit_compile_add
    adrp x1, mc_pop_lhs    // mov rcx, rax; pop rax
    add x1, x1, :lo12:mc_pop_lhs
    mov w3, #4    // mov ecx, MC_POP_LHS_LEN
    call emit_bytes
    cmp w21, #45    // cmp r12d, JT_SHR
    b.eq jit_compile_shift.do_shr
// 64-bit shl (48 D3 E0) or sar (48 D3 F8)
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #211
    bfi x8, x14, #0, #8
    call emit1
    cmp w21, #43    // cmp r12d, JT_SHL
    b.ne jit_compile_shift.do_sar
    mov w14, #224
    bfi x8, x14, #0, #8
    b jit_compile_shift.emit_end
jit_compile_shift.do_sar:
    mov w14, #248
    bfi x8, x14, #0, #8
    b jit_compile_shift.emit_end
jit_compile_shift.do_shr:
// Unsigned 32-bit shift right: shr eax, cl (D3 E8, zero-extends to rax!)
    mov w14, #211
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #232
    bfi x8, x14, #0, #8
jit_compile_shift.emit_end:
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_shift.loop
jit_compile_shift.done:
    ldr x21, [x28], #8
    return

jit_compile_rel:
    str x21, [x28, #-8]!
    call jit_compile_shift
jit_compile_rel.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_rel.done
    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #26    // cmp eax, JT_LT
    b.eq jit_compile_rel.c_lt
    cmp w8, #27    // cmp eax, JT_LE
    b.eq jit_compile_rel.c_le
    cmp w8, #28    // cmp eax, JT_GT
    b.eq jit_compile_rel.c_gt
    cmp w8, #29    // cmp eax, JT_GE
    b.eq jit_compile_rel.c_ge
    b jit_compile_rel.done
jit_compile_rel.c_lt:
    mov w14, #156
    bfi x21, x14, #0, #8
    b jit_compile_rel.emit_cmp
jit_compile_rel.c_le:
    mov w14, #158
    bfi x21, x14, #0, #8
    b jit_compile_rel.emit_cmp
jit_compile_rel.c_gt:
    mov w14, #159
    bfi x21, x14, #0, #8
    b jit_compile_rel.emit_cmp
jit_compile_rel.c_ge:
    mov w14, #157
    bfi x21, x14, #0, #8
jit_compile_rel.emit_cmp:
    mov w14, #80
    bfi x8, x14, #0, #8
    call emit1
    call jit_lex
    call jit_compile_shift
    adrp x1, mc_pop_lhs
    add x1, x1, :lo12:mc_pop_lhs
    mov w3, #4    // mov ecx, MC_POP_LHS_LEN
    call emit_bytes
// cmp rax, rcx (48 39 C8); setcc al (0F cc C0); movzx eax, al (0F B6 C0)
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #57
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call emit1
    bfi x8, x21, #0, #8
    call emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #182
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_rel.loop
jit_compile_rel.done:
    ldr x21, [x28], #8
    return

jit_compile_eq:
    str x21, [x28, #-8]!
    call jit_compile_rel
jit_compile_eq.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_eq.done
    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #24    // cmp eax, JT_EQ
    b.eq jit_compile_eq.c_eq
    cmp w8, #25    // cmp eax, JT_NEQ
    b.eq jit_compile_eq.c_ne
    b jit_compile_eq.done
jit_compile_eq.c_eq:
    mov w14, #148
    bfi x21, x14, #0, #8
    b jit_compile_eq.emit_eq
jit_compile_eq.c_ne:
    mov w14, #149
    bfi x21, x14, #0, #8
jit_compile_eq.emit_eq:
    mov w14, #80
    bfi x8, x14, #0, #8
    call emit1
    call jit_lex
    call jit_compile_rel
    adrp x1, mc_pop_lhs
    add x1, x1, :lo12:mc_pop_lhs
    mov w3, #4    // mov ecx, MC_POP_LHS_LEN
    call emit_bytes
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #57
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call emit1
    bfi x8, x21, #0, #8
    call emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #182
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_eq.loop
jit_compile_eq.done:
    ldr x21, [x28], #8
    return

jit_compile_bitand:
    call jit_compile_eq
jit_compile_bitand.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_bitand.done
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_BITAND
    cmp w14, #39
    b.ne jit_compile_bitand.done
    mov w14, #80
    bfi x8, x14, #0, #8
    call emit1
    call jit_lex
    call jit_compile_eq
    adrp x1, mc_pop_lhs
    add x1, x1, :lo12:mc_pop_lhs
    mov w3, #4    // mov ecx, MC_POP_LHS_LEN
    call emit_bytes
// and rax, rcx: 48 21 C8
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #33
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_bitand.loop
jit_compile_bitand.done:
    return

jit_compile_bitxor:
    call jit_compile_bitand
jit_compile_bitxor.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_bitxor.done
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_BITXOR
    cmp w14, #41
    b.ne jit_compile_bitxor.done
    mov w14, #80
    bfi x8, x14, #0, #8
    call emit1
    call jit_lex
    call jit_compile_bitand
    adrp x1, mc_pop_lhs
    add x1, x1, :lo12:mc_pop_lhs
    mov w3, #4    // mov ecx, MC_POP_LHS_LEN
    call emit_bytes
// xor rax, rcx: 48 31 C8
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #49
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_bitxor.loop
jit_compile_bitxor.done:
    return

jit_compile_bitor:
    call jit_compile_bitxor
jit_compile_bitor.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_bitor.done
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_BITOR
    cmp w14, #40
    b.ne jit_compile_bitor.done
    mov w14, #80
    bfi x8, x14, #0, #8
    call emit1
    call jit_lex
    call jit_compile_bitxor
    adrp x1, mc_pop_lhs
    add x1, x1, :lo12:mc_pop_lhs
    mov w3, #4    // mov ecx, MC_POP_LHS_LEN
    call emit_bytes
// or rax, rcx: 48 09 C8
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #9
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_bitor.loop
jit_compile_bitor.done:
    return

jit_compile_and:
    str x21, [x28, #-8]!
    call jit_compile_bitor
jit_compile_and.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_and.done
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_AND
    cmp w14, #30
    b.ne jit_compile_and.done
    call jit_lex
    call emit_jz_ph
    mov w21, w8    // short-circuit patch
    call jit_compile_bitor
    mov w8, w21
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_and.loop
jit_compile_and.done:
    ldr x21, [x28], #8
    return

jit_compile_or:
    str x21, [x28, #-8]!
    call jit_compile_and
jit_compile_or.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_or.done
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_OR
    cmp w14, #31
    b.ne jit_compile_or.done
    call jit_lex
    call emit_jnz_ph
    mov w21, w8
    call jit_compile_and
    mov w8, w21
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_or.loop
jit_compile_or.done:
    ldr x21, [x28], #8
    return

jit_compile_ternary:
    stp x22, x21, [x28, #-16]!
    call jit_compile_or
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_ternary.done
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_QMARK
    cmp w14, #9
    b.ne jit_compile_ternary.done
    call jit_lex
    call emit_jz_ph
    mov w21, w8    // else_patch
    call jit_compile_assign
    mov w8, #10    // mov eax, JT_COLON
    call jit_expect
    call emit_jmp_ph
    mov w22, w8    // end_patch
    mov w8, w21
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    call jit_compile_assign
    mov w8, w22
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
jit_compile_ternary.done:
    ldp x22, x21, [x28], #16
    return

jit_compile_assign:
    stp x22, x21, [x28, #-16]!
    call jit_compile_ternary
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_assign.done
    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #17    // cmp eax, JT_ASSIGN
    b.eq jit_compile_assign.is_ass
    cmp w8, #18    // cmp eax, JT_PLUSEQ
    b.eq jit_compile_assign.is_ass
    cmp w8, #19    // cmp eax, JT_MINUSEQ
    b.eq jit_compile_assign.is_ass
    cmp w8, #20    // cmp eax, JT_STAREQ
    b.eq jit_compile_assign.is_ass
    cmp w8, #21    // cmp eax, JT_SLASHEQ
    b.eq jit_compile_assign.is_ass
    b jit_compile_assign.done

jit_compile_assign.is_ass:
    mov w21, w8    // op
    ldr w22, [x19, #88]    // mov r13d, [rbx + JCTX_LAST_SLOT]
    cmp w22, #0
    b.mi jit_compile_assign.ass_err
    call jit_lex

    cmp w21, #17    // cmp r12d, JT_ASSIGN
    b.eq jit_compile_assign.plain
// Compound op: LHS is in rax -> push rax
    mov w14, #80
    bfi x8, x14, #0, #8
    call emit1
    call jit_compile_assign
    adrp x1, mc_pop_lhs
    add x1, x1, :lo12:mc_pop_lhs
    mov w3, #4    // mov ecx, MC_POP_LHS_LEN
    call emit_bytes
    cmp w21, #18    // cmp r12d, JT_PLUSEQ
    b.eq jit_compile_assign.c_add
    cmp w21, #19    // cmp r12d, JT_MINUSEQ
    b.eq jit_compile_assign.c_sub
    cmp w21, #20    // cmp r12d, JT_STAREQ
    b.eq jit_compile_assign.c_mul
    adrp x1, mc_div_safe
    add x1, x1, :lo12:mc_div_safe
    mov w3, #14    // mov ecx, MC_DIV_LEN
    call emit_bytes
    b jit_compile_assign.store
jit_compile_assign.c_add:
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #1
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call emit1
    b jit_compile_assign.store
jit_compile_assign.c_sub:
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #41
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call emit1
    b jit_compile_assign.store
jit_compile_assign.c_mul:
    mov w14, #72
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #175
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #193
    bfi x8, x14, #0, #8
    call emit1
    b jit_compile_assign.store

jit_compile_assign.plain:
    call jit_compile_assign
jit_compile_assign.store:
    mov w8, w22
    call emit_store_slot
    mov w14, #-1    // mov dword [rbx + JCTX_LAST_SLOT], -1
    str w14, [x19, #88]
    b jit_compile_assign.done
jit_compile_assign.ass_err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
jit_compile_assign.done:
    ldp x22, x21, [x28], #16
    return

jit_compile_expr:
    b jit_compile_assign

// ============================================================================
// Statement Compiler (rbx = JitCtx*)
// ============================================================================
jit_compile_vardecl:
    str x21, [x28, #-8]!
    call jit_lex    // consume let/var/const
jit_compile_vardecl.loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_vardecl.done
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_IDENT
    cmp w14, #2
    b.ne jit_compile_vardecl.err
    ldr x1, [x19, #48]    // mov rsi, [rbx + JCTX_TOK_PTR]
    ldr x2, [x19, #56]    // mov rdx, [rbx + JCTX_TOK_LEN]
    call jit_add_local
    cmp w8, #0
    b.mi jit_compile_vardecl.done
    mov w21, w8    // slot
    call jit_lex
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_ASSIGN
    cmp w14, #17
    b.ne jit_compile_vardecl.init0
    call jit_lex
    call jit_compile_assign
    b jit_compile_vardecl.st
jit_compile_vardecl.init0:
    mov w8, #0
    call emit_imm64
jit_compile_vardecl.st:
    mov w8, w21
    call emit_store_slot
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_COMMA
    cmp w14, #8
    b.ne jit_compile_vardecl.opt_semi
    call jit_lex
    b jit_compile_vardecl.loop
jit_compile_vardecl.opt_semi:
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_SEMI
    cmp w14, #7
    b.ne jit_compile_vardecl.done
    call jit_lex
    b jit_compile_vardecl.done
jit_compile_vardecl.err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
jit_compile_vardecl.done:
    ldr x21, [x28], #8
    return

jit_compile_stmt:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_stmt.done

    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    // cmp eax, JT_EOF
    cbz w8, jit_compile_stmt.done
    cmp w8, #7    // cmp eax, JT_SEMI
    b.eq jit_compile_stmt.s_empty
    cmp w8, #5    // cmp eax, JT_LBRACE
    b.eq jit_compile_stmt.s_block
    cmp w8, #32    // cmp eax, JT_LET
    b.eq jit_compile_stmt.s_var
    cmp w8, #33    // cmp eax, JT_IF
    b.eq jit_compile_stmt.s_if
    cmp w8, #35    // cmp eax, JT_WHILE
    b.eq jit_compile_stmt.s_while
    cmp w8, #36    // cmp eax, JT_FOR
    b.eq jit_compile_stmt.s_for
    cmp w8, #37    // cmp eax, JT_RETURN
    b.eq jit_compile_stmt.s_return
    cmp w8, #38    // cmp eax, JT_BREAK
    b.eq jit_compile_stmt.s_break
    cmp w8, #99    // cmp eax, JT_UNSUP
    b.eq jit_compile_stmt.s_err

// Expression statement
    call jit_compile_expr
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_SEMI
    cmp w14, #7
    b.ne jit_compile_stmt.done
    call jit_lex
    b jit_compile_stmt.done

jit_compile_stmt.s_empty:
    call jit_lex
    b jit_compile_stmt.done

jit_compile_stmt.s_var:
    call jit_compile_vardecl
    b jit_compile_stmt.done

jit_compile_stmt.s_block:
    call jit_lex    // consume '{'
jit_compile_stmt.blk_l:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, jit_compile_stmt.done
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_RBRACE
    cmp w14, #6
    b.eq jit_compile_stmt.blk_end
    // cmp dword [rbx + JCTX_TOK], JT_EOF
    ldr w14, [x19, #40]
    cbz w14, jit_compile_stmt.s_err
    call jit_compile_stmt
    b jit_compile_stmt.blk_l
jit_compile_stmt.blk_end:
    call jit_lex    // consume '}'
    b jit_compile_stmt.done

jit_compile_stmt.s_if:
    call jit_lex
    mov w8, #3    // mov eax, JT_LPAREN
    call jit_expect
    call jit_compile_expr
    mov w8, #4    // mov eax, JT_RPAREN
    call jit_expect
    call emit_jz_ph
    mov w21, w8    // else_patch
    call jit_compile_stmt
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_ELSE
    cmp w14, #34
    b.ne jit_compile_stmt.if_no_else
    call jit_lex
    call emit_jmp_ph
    mov w22, w8    // end_patch
    mov w8, w21
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    call jit_compile_stmt
    mov w8, w22
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    b jit_compile_stmt.done
jit_compile_stmt.if_no_else:
    mov w8, w21
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    b jit_compile_stmt.done

jit_compile_stmt.s_while:
    call jit_lex
    mov w8, #3    // mov eax, JT_LPAREN
    call jit_expect
    ldr w21, [x19, #8]    // mov r12d, [rbx + JCTX_LEN]  ; loop_pos
    call jit_compile_expr
    mov w8, #4    // mov eax, JT_RPAREN
    call jit_expect
    call emit_jz_ph
    mov w22, w8    // exit_patch
    ldr w23, [x19, #92]    // mov r14d, [rbx + JCTX_BRK_CNT]  ; save outer break count
    call jit_compile_stmt
    mov w8, w21
    call emit_jmp_to
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    mov w8, w22
    call patch_rel32
jit_compile_stmt.w_brk_patch:
    ldr w3, [x19, #92]    // mov ecx, [rbx + JCTX_BRK_CNT]
    cmp w3, w23
    b.ls jit_compile_stmt.done
    sub w3, w3, #1
    str w3, [x19, #92]    // mov [rbx + JCTX_BRK_CNT], ecx
    add x16, x19, x3, lsl #2    // mov eax, [rbx + JCTX_BRK_ARR + rcx * 4]
    ldr w8, [x16, #96]
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    b jit_compile_stmt.w_brk_patch

jit_compile_stmt.s_for:
// Zero-backtracking single-pass for-loop layout:
//   <init>; cond_pos: <cond> jz exit; jmp body; step_pos: <step> jmp cond;
//   body_pos: <body> jmp step; exit_pos:
    call jit_lex
    mov w8, #3    // mov eax, JT_LPAREN
    call jit_expect
// 1. Init
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_SEMI
    cmp w14, #7
    b.eq jit_compile_stmt.f_init_semi
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_LET
    cmp w14, #32
    b.eq jit_compile_stmt.f_init_var
    call jit_compile_expr
    mov w8, #7    // mov eax, JT_SEMI
    call jit_expect
    b jit_compile_stmt.f_cond
jit_compile_stmt.f_init_var:
    call jit_compile_vardecl
    b jit_compile_stmt.f_cond
jit_compile_stmt.f_init_semi:
    call jit_lex

jit_compile_stmt.f_cond:
    ldr w21, [x19, #8]    // mov r12d, [rbx + JCTX_LEN]  ; cond_pos
    mov w22, #-1    // exit_patch (-1 = none)
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_SEMI
    cmp w14, #7
    b.eq jit_compile_stmt.f_cond_end
    call jit_compile_expr
    call emit_jz_ph
    mov w22, w8
jit_compile_stmt.f_cond_end:
    mov w8, #7    // mov eax, JT_SEMI
    call jit_expect

    call emit_jmp_ph
    mov w23, w8    // body_patch
    ldr w24, [x19, #8]    // mov r15d, [rbx + JCTX_LEN]  ; step_pos
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_RPAREN
    cmp w14, #4
    b.eq jit_compile_stmt.f_step_end
    call jit_compile_expr
jit_compile_stmt.f_step_end:
    mov w8, #4    // mov eax, JT_RPAREN
    call jit_expect
    mov w8, w21
    call emit_jmp_to    // jmp cond_pos

    mov w8, w23
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32    // body_pos
    ldr w8, [x19, #92]    // mov eax, [rbx + JCTX_BRK_CNT]
    str x8, [x28, #-8]!    // save outer break count
    call jit_compile_stmt
    mov w8, w24
    call emit_jmp_to    // jmp step_pos

    cmp w22, #0
    b.mi jit_compile_stmt.f_brk_loop
    mov w8, w22
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32    // exit_pos
jit_compile_stmt.f_brk_loop:
    ldr x23, [x28], #8    // outer break count
jit_compile_stmt.f_brk_patch:
    ldr w3, [x19, #92]    // mov ecx, [rbx + JCTX_BRK_CNT]
    cmp w3, w23
    b.ls jit_compile_stmt.done
    sub w3, w3, #1
    str w3, [x19, #92]    // mov [rbx + JCTX_BRK_CNT], ecx
    add x16, x19, x3, lsl #2    // mov eax, [rbx + JCTX_BRK_ARR + rcx * 4]
    ldr w8, [x16, #96]
    ldr w2, [x19, #8]    // mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    b jit_compile_stmt.f_brk_patch

jit_compile_stmt.s_break:
    call jit_lex
    ldr w3, [x19, #92]    // mov ecx, [rbx + JCTX_BRK_CNT]
    cmp w3, #16
    b.hs jit_compile_stmt.s_err
    call emit_jmp_ph
    ldr w3, [x19, #92]    // mov ecx, [rbx + JCTX_BRK_CNT]
    add x16, x19, x3, lsl #2    // mov [rbx + JCTX_BRK_ARR + rcx * 4], eax
    str w8, [x16, #96]
    add w3, w3, #1
    str w3, [x19, #92]    // mov [rbx + JCTX_BRK_CNT], ecx
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_SEMI
    cmp w14, #7
    b.ne jit_compile_stmt.done
    call jit_lex
    b jit_compile_stmt.done

jit_compile_stmt.s_return:
    call jit_lex
    ldr w8, [x19, #40]    // mov eax, [rbx + JCTX_TOK]
    cmp w8, #7    // cmp eax, JT_SEMI
    b.eq jit_compile_stmt.ret_zero
    cmp w8, #6    // cmp eax, JT_RBRACE
    b.eq jit_compile_stmt.ret_zero
    // cmp eax, JT_EOF
    cbz w8, jit_compile_stmt.ret_zero
    call jit_compile_expr
    b jit_compile_stmt.ret_epilogue
jit_compile_stmt.ret_zero:
    mov w8, #0
    call emit_imm64
jit_compile_stmt.ret_epilogue:
    mov w14, #201    // leave
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #195    // ret
    bfi x8, x14, #0, #8
    call emit1
    ldr w14, [x19, #40]    // cmp dword [rbx + JCTX_TOK], JT_SEMI
    cmp w14, #7
    b.ne jit_compile_stmt.done
    call jit_lex
    b jit_compile_stmt.done

jit_compile_stmt.s_err:
    mov w14, #1    // mov dword [rbx + JCTX_ERR], 1
    str w14, [x19, #12]
jit_compile_stmt.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// js_jit_compile_fn(rdi=vm_ptr, rsi=fn_idx) -> rax = 0 compiled, -1 unsupported
// Strictly enforces W^X: mmap(PROT_RW) -> emit -> mprotect(PROT_RX).
// ============================================================================
js_jit_compile_fn:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1496    // sub rsp, JCTX_SIZE + FINFO_SIZE + 16
    mov x21, x0    // vm_ptr
    mov w22, w1    // fn_idx
    mov x19, x28    // JitCtx*
    add x23, x28, #1440    // lea r14, [rsp + JCTX_SIZE]  ; FnInfo*

// Check cache entry
    mov x0, x21
    mov w1, w22
    call jit_cache_alloc
    cbz x8, js_jit_compile_fn.fail_nocache
    mov x24, x8    // cache entry*
    ldr w14, [x24, #12]    // cmp dword [r15 + JCACHE_STATE], 1
    cmp w14, #1
    b.eq js_jit_compile_fn.already_ok
    ldr w14, [x24, #12]    // cmp dword [r15 + JCACHE_STATE], 2
    cmp w14, #2
    b.eq js_jit_compile_fn.fail_nocache

// Query function metadata from vm.asm
    mov x0, x21
    mov w1, w22
    mov x2, x23
    call js_vm_get_fn_info
    cmp x8, #0
    b.mi js_jit_compile_fn.mark_ineligible

// Require <= 6 integer parameters and non-empty body
    ldr w14, [x23, #12]    // cmp dword [r14 + FINFO_PARAM_CNT], 6
    cmp w14, #6
    b.hi js_jit_compile_fn.mark_ineligible
    // cmp qword [r14 + FINFO_BODY_PTR], 0
    ldr x14, [x23, #16]
    cbz x14, js_jit_compile_fn.mark_ineligible

// Zero JitCtx
    mov x0, x19
    mov w1, #1440    // mov esi, JCTX_SIZE
    call mem_zero

// Step 1 (W^X): mmap 4096 bytes PROT_READ | PROT_WRITE (NEVER RWX!)
    mov w0, #0
    mov w1, #4096    // mov esi, JIT_PAGE_SIZE
    mov w2, #3    // mov edx, PROT_RW
    mov w3, #34    // mov ecx, MAP_PRIV_ANON
    mov x4, #-1
    mov w5, #0
    call sys_mmap
    cmn x8, #4096
    b.hs js_jit_compile_fn.mark_ineligible
    str x8, [x19]    // mov [rbx + JCTX_CODE], rax

// Populate JitCtx from FnInfo
    ldr x8, [x23, #16]    // mov rax, [r14 + FINFO_BODY_PTR]
    str x8, [x19, #16]    // mov [rbx + JCTX_SRC], rax
    ldr x8, [x23, #24]    // mov rax, [r14 + FINFO_BODY_LEN]
    str x8, [x19, #24]    // mov [rbx + JCTX_SRC_LEN], rax
    ldr x8, [x23]    // mov rax, [r14 + FINFO_NAME_PTR]
    str x8, [x19, #72]    // mov [rbx + JCTX_FN_NAME], rax
    ldr w8, [x23, #8]    // mov eax, [r14 + FINFO_NAME_LEN]
    str w8, [x19, #80]    // mov [rbx + JCTX_FN_NLEN], eax
    ldr w8, [x23, #12]    // mov eax, [r14 + FINFO_PARAM_CNT]
    str w8, [x19, #84]    // mov [rbx + JCTX_FN_PARAMS], eax

// Emit function prologue
    adrp x1, mc_prologue
    add x1, x1, :lo12:mc_prologue
    mov w3, #11    // mov ecx, MC_PROLOGUE_LEN
    call emit_bytes

// Register parameters as local slots 0..param_cnt-1 and spill regs to [rbp-8..]
    mov w21, #0    // i = 0
js_jit_compile_fn.param_loop:
    ldr w15, [x23, #12]    // cmp r12d, [r14 + FINFO_PARAM_CNT]
    cmp w21, w15
    b.hs js_jit_compile_fn.compile_body
    lsl x8, x21, #4
    ldr x1, [x23, #32]    // mov rsi, [r14 + FINFO_PARAMS]
    add x1, x1, x8
    str x1, [x28, #-8]!
    mov x0, x1
    call str_len
    ldr x1, [x28], #8
    mov x2, x8
    call jit_add_local
    cmp w8, #0
    b.mi js_jit_compile_fn.abort_unmap
// Emit: <param_rex[i]> 89 <param_modrm[i]> <disp8>
    adrp x3, param_rex
    add x3, x3, :lo12:param_rex
    ldrb w14, [x3, x21]
    bfi x8, x14, #0, #8
    call emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call emit1
    adrp x3, param_modrm
    add x3, x3, :lo12:param_modrm
    ldrb w14, [x3, x21]
    bfi x8, x14, #0, #8
    call emit1
    mov w8, w21
    add w8, w8, #1
    mov w13, #-8
    mul w8, w8, w13
    call emit1
    add w21, w21, #1
    b js_jit_compile_fn.param_loop

js_jit_compile_fn.compile_body:
    call jit_lex
js_jit_compile_fn.stmt_loop:
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, js_jit_compile_fn.abort_unmap
    // cmp dword [rbx + JCTX_TOK], JT_EOF
    ldr w14, [x19, #40]
    cbz w14, js_jit_compile_fn.emit_epilogue
    call jit_compile_stmt
    b js_jit_compile_fn.stmt_loop

js_jit_compile_fn.emit_epilogue:
    adrp x1, mc_ret0
    add x1, x1, :lo12:mc_ret0
    mov w3, #4    // mov ecx, MC_RET0_LEN
    call emit_bytes
    // cmp dword [rbx + JCTX_ERR], 0
    ldr w14, [x19, #12]
    cbnz w14, js_jit_compile_fn.abort_unmap

// Step 2 (W^X): Flip code page from PROT_RW -> PROT_RX (removes PROT_WRITE!)
    ldr x0, [x19]    // mov rdi, [rbx + JCTX_CODE]
    mov w1, #4096    // mov esi, JIT_PAGE_SIZE
    mov w2, #5    // mov edx, PROT_RX
    call sys_mprotect
    cmp x8, #0
    b.mi js_jit_compile_fn.abort_unmap

// Record JIT metadata for live F12 Disassembler introspection
    ldr x8, [x19]    // mov rax, [rbx + JCTX_CODE]
    str x8, [x24, #16]    // mov [r15 + JCACHE_CODE], rax
    ldr w8, [x19, #8]    // mov eax, [rbx + JCTX_LEN]
    str w8, [x24, #24]    // mov [r15 + JCACHE_CODE_SIZE], eax
    str xzr, [x24, #32]    // mov qword [r15 + JCACHE_CALL_COUNT], 0
    str xzr, [x24, #40]    // mov qword [r15 + JCACHE_LAST_US], 0
    ldr w3, [x23, #8]    // mov ecx, [r14 + FINFO_NAME_LEN]
    cmp w3, #31
    b.ls js_jit_compile_fn.nl_ok
    mov w3, #31
js_jit_compile_fn.nl_ok:
    str w3, [x24, #28]    // mov [r15 + JCACHE_NAME_LEN], ecx
    cbz w3, js_jit_compile_fn.no_nm
    add x0, x24, #48    // lea rdi, [r15 + JCACHE_NAME]
    ldr x1, [x23]    // mov rsi, [r14 + FINFO_NAME_PTR]
    mov w2, w3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
js_jit_compile_fn.no_nm:
    add x16, x24, x3    // mov byte [r15 + JCACHE_NAME + rcx], 0
    strb wzr, [x16, #48]
    mov w14, #1    // mov dword [r15 + JCACHE_STATE], 1
    str w14, [x24, #12]
js_jit_compile_fn.already_ok:
    mov w8, #0
    b js_jit_compile_fn.ret

js_jit_compile_fn.abort_unmap:
    ldr x0, [x19]    // mov rdi, [rbx + JCTX_CODE]
    mov w1, #4096    // mov esi, JIT_PAGE_SIZE
    call sys_munmap
js_jit_compile_fn.mark_ineligible:
    mov w14, #2    // mov dword [r15 + JCACHE_STATE], 2
    str w14, [x24, #12]
    str xzr, [x24, #16]    // mov qword [r15 + JCACHE_CODE], 0
js_jit_compile_fn.fail_nocache:
    mov x8, #-1
js_jit_compile_fn.ret:
    add x28, x28, #1496    // add rsp, JCTX_SIZE + FINFO_SIZE + 16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// js_jit_call_fn(rdi=vm_ptr, rsi=fn_idx, rdx=args_i64_ptr, rcx=argc, r8=out_ret_i64_ptr) -> rax
// Returns 0 if executed natively via x86-64 JIT, -1 to fall back to interpreter.
// ============================================================================
js_jit_call_fn:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [rsp]=cache_entry, [rsp+8]=t0, [rsp+16]=ret_val (16-byte aligned)
    mov x19, x0    // vm_ptr
    mov w21, w1    // fn_idx
    mov x22, x2    // args_i64_ptr
    mov w23, w3    // argc
    mov x24, x4    // out_ret_i64_ptr

    cmp w23, #6
    b.hi js_jit_call_fn.fallback

    mov x0, x19
    mov w1, w21
    call jit_cache_find
    cbz x8, js_jit_call_fn.try_compile
    ldr w14, [x8, #12]    // cmp dword [rax + JCACHE_STATE], 1
    cmp w14, #1
    b.eq js_jit_call_fn.run_native
    ldr w14, [x8, #12]    // cmp dword [rax + JCACHE_STATE], 2
    cmp w14, #2
    b.eq js_jit_call_fn.fallback

js_jit_call_fn.try_compile:
    mov x0, x19
    mov w1, w21
    call js_jit_compile_fn
    cmp x8, #0
    b.mi js_jit_call_fn.fallback
    mov x0, x19
    mov w1, w21
    call jit_cache_find
    cbz x8, js_jit_call_fn.fallback
    ldr w14, [x8, #12]    // cmp dword [rax + JCACHE_STATE], 1
    cmp w14, #1
    b.ne js_jit_call_fn.fallback

js_jit_call_fn.run_native:
    str x8, [x28]    // save cache_entry
    call sys_now_us
    str x8, [x28, #8]    // t0

    ldr x8, [x28]
    ldr x9, [x8, #16]    // mov r10, [rax + JCACHE_CODE]
// Marshal up to 6 int64 args into System V AMD64 regs (rdi, rsi, rdx, rcx, r8, r9)
    mov w0, #0
    mov w1, #0
    mov w2, #0
    mov w3, #0
    mov w4, #0
    mov w5, #0
    cmp w23, #1
    b.lo js_jit_call_fn.do_call
    ldr x0, [x22]
    cmp w23, #2
    b.lo js_jit_call_fn.do_call
    ldr x1, [x22, #8]
    cmp w23, #3
    b.lo js_jit_call_fn.do_call
    ldr x2, [x22, #16]
    cmp w23, #4
    b.lo js_jit_call_fn.do_call
    ldr x3, [x22, #24]
    cmp w23, #5
    b.lo js_jit_call_fn.do_call
    ldr x4, [x22, #32]
    cmp w23, #6
    b.lo js_jit_call_fn.do_call
    ldr x5, [x22, #40]

js_jit_call_fn.do_call:
    callr x9
    str x8, [x28, #16]    // save native return value
    call sys_now_us
    ldr x15, [x28, #8]    // elapsed us
    sub x8, x8, x15
    ldr x3, [x28]    // cache_entry
    ldr x14, [x3, #32]    // inc qword [rcx + JCACHE_CALL_COUNT]
    add x14, x14, #1
    str x14, [x3, #32]
    str x8, [x3, #40]    // mov [rcx + JCACHE_LAST_US], rax
    ldr x8, [x28, #16]
    cbz x24, js_jit_call_fn.ok
    str x8, [x24]
js_jit_call_fn.ok:
    mov w8, #0
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

js_jit_call_fn.fallback:
    mov x8, #-1
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// js_jit_bench(rdi=out_interp_us, rsi=out_jit_us, rdx=out_interp_res, rcx=out_jit_res) -> rax=0
// Benchmarks bench(20000)+fib(18) in interpreter vs pure x86-64 JIT, verifying
// bit-identical results and measuring real microsecond speedup.
// ============================================================================
js_jit_bench:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: [rsp..255]=DomDoc, [rsp+256..319]=out_buf, [rsp+320]=out_len,
//        [rsp+328]=tmp_i64, [rsp+336]=saved_jit_en, [rsp+344]=t0
    sub x28, x28, #368
    mov x21, x0    // out_interp_us
    mov x22, x1    // out_jit_us
    mov x23, x2    // out_interp_res
    mov x24, x3    // out_jit_res

// Init minimal DomDoc + JsVm
    mov x0, x28
    mov w1, #256    // mov esi, DOC_SIZE
    call mem_zero
    mov x0, x28
    call js_vm_init
    cmp x8, #0
    b.mi js_jit_bench.fail

// Define benchmark functions once
    mov x0, x28
    adrp x1, bench_defs_js
    add x1, x1, :lo12:bench_defs_js
    mov w2, #131
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call js_eval

    adrp x16, g_js_jit_enabled
    ldr w8, [x16, :lo12:g_js_jit_enabled]
    str w8, [x28, #336]

// 1. Interpreter run (g_js_jit_enabled = 0)
    adrp x16, g_js_jit_enabled
    str wzr, [x16, :lo12:g_js_jit_enabled]
    call sys_now_us
    str x8, [x28, #344]
    mov x0, x28
    adrp x1, bench_call_js
    add x1, x1, :lo12:bench_call_js
    mov w2, #20
    add x3, x28, #256
    mov w4, #64
    add x5, x28, #320
    call js_eval
    call sys_now_us
    ldr x15, [x28, #344]
    sub x8, x8, x15
    cbz x21, js_jit_bench.p_ires
    str x8, [x21]
js_jit_bench.p_ires:
    add x0, x28, #256
    ldr x1, [x28, #320]
    add x2, x28, #328
    call dec_to_i64
    ldr x8, [x28, #328]
    cbz x23, js_jit_bench.jit_run
    str x8, [x23]

js_jit_bench.jit_run:
// 2. Native x86-64 JIT run (g_js_jit_enabled = 1)
    mov w14, #1
    adrp x16, g_js_jit_enabled
    str w14, [x16, :lo12:g_js_jit_enabled]
    call sys_now_us
    str x8, [x28, #344]
    mov x0, x28
    adrp x1, bench_call_js
    add x1, x1, :lo12:bench_call_js
    mov w2, #20
    add x3, x28, #256
    mov w4, #64
    add x5, x28, #320
    call js_eval
    call sys_now_us
    ldr x15, [x28, #344]
    sub x8, x8, x15
    cbz x22, js_jit_bench.p_jres
    str x8, [x22]
js_jit_bench.p_jres:
    add x0, x28, #256
    ldr x1, [x28, #320]
    add x2, x28, #328
    call dec_to_i64
    ldr x8, [x28, #328]
    cbz x24, js_jit_bench.cleanup
    str x8, [x24]

js_jit_bench.cleanup:
    ldr w8, [x28, #336]
    adrp x16, g_js_jit_enabled
    str w8, [x16, :lo12:g_js_jit_enabled]
    mov x0, x28
    call js_vm_free
    mov w8, #0
    b js_jit_bench.ret

js_jit_bench.fail:
    mov x8, #-1
js_jit_bench.ret:
    add x28, x28, #368
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
