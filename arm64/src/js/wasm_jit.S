// Translated from src/js/wasm_jit.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/js/wasm_jit.asm - Pure x86-64 WebAssembly (wasm32 + Bulk Memory + Sign-Ext + Sat-FP) W^X JIT
// Zero C, zero libc, zero external libraries.
//
// Strict W^X enforcement:
//   1. Allocate demand-paged code buffer via mmap(PROT_READ | PROT_WRITE) (NEVER W+X!)
//   2. Emit native x86-64 trampolines for imported WASI/DOOM host functions
//   3. Compile all defined wasm32 functions directly to native x86-64 + SSE2 machine code
//   4. Resolve all internal call/branch/br_table/trap patches
//   5. Flip buffer permissions via mprotect(PROT_READ | PROT_EXEC) (strict RX!)
//
// Exports:
//   wasm_jit_compile_module(rdi=wasm_mod_ptr) -> rax=num_compiled
//   wasm_jit_call(rdi=wasm_mod_ptr, esi=func_idx, rdx=args_qword_ptr, ecx=argc, r8=ret_out_ptr) -> rax
//   wasm_jit_free_module(rdi=wasm_mod_ptr)
//   wasm_jit_set_enabled(edi=flag)
//   wasm_jit_get_stats(rdi=compiled_cnt_out, rsi=total_bytes_out, rdx=last_us_out)
//   wasm_jit_parallel_rows(rdi=wasm_mod_ptr, esi=func_idx, edx=y_start, ecx=y_end, r8=extra_args_ptr, r9d=extra_argc)

// ============================================================================
// WasmInstance Offsets (must match src/js/wasm.asm & src/js/wasi.asm)
// ============================================================================

// Code buffer limits (16 MB demand-paged W^X RX buffer: handles DOOM + SQLite + large modules)
// arm64 code: operand stack on x28 (rsp), x20 = caller frame (rbp), x24 = locals,
// x23 = instance (r14), x21/x22 = memory base/length (r12/r13), x8 = result,
// x2 = trap flag. Every patched site is a 26-bit b or bl; a conditional branch
// is the inverted condition skipping over the b.

// Compile-time Control Frame (4132 bytes, max 128 nested blocks, 1024 pending brs each)

// Call patch entry (8 bytes, max 65536 per module)

// Trap/Return patch limits per function

// Heap-allocated Compiler Context (allocated via mem_alloc_pages, freed right after compile)

.section .data, "aw", %progbits
.balign 4
.global g_wasm_jit_enabled
g_wasm_jit_enabled:
    .word 1

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_wasm_jit_compiled_cnt:
    .skip 8
g_wasm_jit_total_bytes:
    .skip 8
g_wasm_jit_last_us:
    .skip 8

.section .rodata, "a", %progbits
.balign 8
.balign 8
wj_c_f32_i32_min:
    .word 0xcf000000
wj_c_f32_i32_max:
    .word 0x4f000000
wj_c_f32_u32_max:
    .word 0x4f800000
wj_c_f32_i64_min:
    .word 0xdf000000
wj_c_f32_i64_max:
    .word 0x5f000000
wj_c_f32_u64_max:
    .word 0x5f800000
wj_c_f32_zero:
    .word 0
wj_c_f32_neg1:
    .word 0xbf800000

.balign 8
wj_c_f64_i32_min:
    .xword 0xc1e0000000000000
wj_c_f64_i32_minm:
    .xword 0xc1e0000000200000
wj_c_f64_i32_max:
    .xword 0x41e0000000000000
wj_c_f64_u32_max:
    .xword 0x41f0000000000000
wj_c_f64_i64_min:
    .xword 0xc3e0000000000000
wj_c_f64_i64_max:
    .xword 0x43e0000000000000
wj_c_f64_u64_max:
    .xword 0x43f0000000000000
wj_c_f64_zero:
    .xword 0
wj_c_f64_neg1:
    .xword 0xbff0000000000000
wj_c_f64_2p52:
    .xword 0x4330000000000000

// Compact x86-64 instruction templates
wj_i32_add:
    .byte 89, 139, 4, 36, 1, 200, 72, 137, 4, 36
wj_i32_sub:
    .byte 89, 139, 4, 36, 41, 200, 72, 137, 4, 36
wj_i32_mul:
    .byte 89, 139, 4, 36, 15, 175, 193, 72, 137, 4, 36
wj_i32_and:
    .byte 89, 139, 4, 36, 33, 200, 72, 137, 4, 36
wj_i32_or:
    .byte 89, 139, 4, 36, 9, 200, 72, 137, 4, 36
wj_i32_xor:
    .byte 89, 139, 4, 36, 49, 200, 72, 137, 4, 36
wj_i32_shl:
    .byte 89, 139, 4, 36, 211, 224, 72, 137, 4, 36
wj_i32_shr_s:
    .byte 89, 139, 4, 36, 211, 248, 72, 137, 4, 36
wj_i32_shr_u:
    .byte 89, 139, 4, 36, 211, 232, 72, 137, 4, 36
wj_i32_rotl:
    .byte 89, 139, 4, 36, 211, 192, 72, 137, 4, 36
wj_i32_rotr:
    .byte 89, 139, 4, 36, 211, 200, 72, 137, 4, 36

wj_i32_eqz:
    .byte 49, 192, 131, 60, 36, 0, 15, 148, 192, 72, 137, 4, 36
wj_i64_eqz:
    .byte 49, 192, 72, 131, 60, 36, 0, 15, 148, 192, 72, 137, 4, 36

wj_i64_add:
    .byte 89, 72, 1, 12, 36
wj_i64_sub:
    .byte 89, 72, 41, 12, 36
wj_i64_mul:
    .byte 89, 72, 139, 4, 36, 72, 15, 175, 193, 72, 137, 4, 36
wj_i64_and:
    .byte 89, 72, 33, 12, 36
wj_i64_or:
    .byte 89, 72, 9, 12, 36
wj_i64_xor:
    .byte 89, 72, 49, 12, 36
wj_i64_shl:
    .byte 89, 72, 211, 36, 36
wj_i64_shr_s:
    .byte 89, 72, 211, 60, 36
wj_i64_shr_u:
    .byte 89, 72, 211, 44, 36
wj_i64_rotl:
    .byte 89, 72, 211, 4, 36
wj_i64_rotr:
    .byte 89, 72, 211, 12, 36

wj_f32_abs:
    .byte 129, 36, 36, 255, 255, 255, 127, 139, 4, 36, 72, 137, 4, 36
wj_f32_neg:
    .byte 129, 52, 36, 0, 0, 0, 128, 139, 4, 36, 72, 137, 4, 36
wj_f32_sqrt:
    .byte 243, 15, 81, 4, 36, 243, 15, 17, 4, 36
wj_f32_eq:
    .byte 243, 15, 16, 68, 36, 8, 15, 46, 4, 36
    .byte 15, 148, 192, 15, 155, 194, 32, 208, 15, 182, 192
    .byte 72, 131, 196, 8, 72, 137, 4, 36
wj_f32_ne:
    .byte 243, 15, 16, 68, 36, 8, 15, 46, 4, 36
    .byte 15, 149, 192, 15, 154, 194, 8, 208, 15, 182, 192
    .byte 72, 131, 196, 8, 72, 137, 4, 36
wj_f32_lt:
    .byte 243, 15, 16, 4, 36, 15, 46, 68, 36, 8
    .byte 15, 151, 192, 15, 182, 192, 72, 131, 196, 8, 72, 137, 4, 36
wj_f32_gt:
    .byte 243, 15, 16, 68, 36, 8, 15, 46, 4, 36
    .byte 15, 151, 192, 15, 182, 192, 72, 131, 196, 8, 72, 137, 4, 36
wj_f32_le:
    .byte 243, 15, 16, 4, 36, 15, 46, 68, 36, 8
    .byte 15, 147, 192, 15, 182, 192, 72, 131, 196, 8, 72, 137, 4, 36
wj_f32_ge:
    .byte 243, 15, 16, 68, 36, 8, 15, 46, 4, 36
    .byte 15, 147, 192, 15, 182, 192, 72, 131, 196, 8, 72, 137, 4, 36
wj_f32_copysign:
    .byte 90, 139, 4, 36, 37, 255, 255, 255, 127
    .byte 129, 226, 0, 0, 0, 128, 9, 208, 72, 137, 4, 36

wj_cvtsi32_f32:
    .byte 243, 15, 42, 4, 36, 243, 15, 17, 4, 36
wj_cvtu32_f32:
    .byte 139, 4, 36, 243, 72, 15, 42, 192, 243, 15, 17, 4, 36
wj_cvtsi64_f32:
    .byte 243, 72, 15, 42, 4, 36, 243, 15, 17, 4, 36
wj_demote_f64:
    .byte 242, 15, 90, 4, 36, 243, 15, 17, 4, 36
wj_promote_f32:
    .byte 243, 15, 90, 4, 36, 242, 15, 17, 4, 36
wj_i32_ext8_s:
    .byte 15, 190, 4, 36, 137, 192, 72, 137, 4, 36
wj_i32_ext16_s:
    .byte 15, 191, 4, 36, 137, 192, 72, 137, 4, 36
wj_i64_ext8_s:
    .byte 72, 15, 190, 4, 36, 72, 137, 4, 36
wj_i64_ext16_s:
    .byte 72, 15, 191, 4, 36, 72, 137, 4, 36

wj_f64_abs:
    .byte 72, 184, 255, 255, 255, 255, 255, 255, 255, 127, 72, 33, 4, 36
wj_f64_neg:
    .byte 72, 184, 0, 0, 0, 0, 0, 0, 0, 128, 72, 49, 4, 36
wj_f64_sqrt:
    .byte 242, 15, 81, 4, 36, 242, 15, 17, 4, 36

wj_f64_eq:
    .byte 242, 15, 16, 68, 36, 8, 102, 15, 46, 4, 36
    .byte 15, 148, 192, 15, 155, 194, 32, 208, 15, 182, 192
    .byte 72, 131, 196, 8, 72, 137, 4, 36
wj_f64_ne:
    .byte 242, 15, 16, 68, 36, 8, 102, 15, 46, 4, 36
    .byte 15, 149, 192, 15, 154, 194, 8, 208, 15, 182, 192
    .byte 72, 131, 196, 8, 72, 137, 4, 36
wj_f64_lt:
    .byte 242, 15, 16, 4, 36, 102, 15, 46, 68, 36, 8
    .byte 15, 151, 192, 15, 182, 192, 72, 131, 196, 8, 72, 137, 4, 36
wj_f64_gt:
    .byte 242, 15, 16, 68, 36, 8, 102, 15, 46, 4, 36
    .byte 15, 151, 192, 15, 182, 192, 72, 131, 196, 8, 72, 137, 4, 36
wj_f64_le:
    .byte 242, 15, 16, 4, 36, 102, 15, 46, 68, 36, 8
    .byte 15, 147, 192, 15, 182, 192, 72, 131, 196, 8, 72, 137, 4, 36
wj_f64_ge:
    .byte 242, 15, 16, 68, 36, 8, 102, 15, 46, 4, 36
    .byte 15, 147, 192, 15, 182, 192, 72, 131, 196, 8, 72, 137, 4, 36

wj_cvtsi32_f64:
    .byte 242, 15, 42, 4, 36, 242, 15, 17, 4, 36
wj_cvtu32_f64:
    .byte 139, 4, 36, 242, 72, 15, 42, 192, 242, 15, 17, 4, 36
wj_cvtsi64_f64:
    .byte 242, 72, 15, 42, 4, 36, 242, 15, 17, 4, 36
wj_wrap32:
    .byte 139, 4, 36, 72, 137, 4, 36
wj_sext32:
    .byte 72, 99, 4, 36, 72, 137, 4, 36
wj_select:
    .byte 88, 90, 133, 192, 117, 4, 72, 137, 20, 36
wj_drop:
    .byte 72, 131, 196, 8

// Minimum operand stack depth required by each 1-byte wasm32 opcode (0x00..0xFF)
wj_op_min_sp:
// 0x00..0x0F: unreach, nop, block, loop, if(1), else, 6..A, end, br, br_if(1), br_table(1), return
    .byte 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0
// 0x10..0x1F: call, call_indirect(1), 12..19, drop(1), select(3), select_t(3), 1D..1F
    .byte 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1, 3, 3, 0, 0, 0
// 0x20..0x2F: local.get, local.set(1), local.tee(1), global.get, global.set(1), 25..27, loads(1)
    .byte 0, 1, 1, 0, 1, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1
// 0x30..0x3F: loads(1), stores(2), memory.size(0)
    .byte 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 0
// 0x40..0x4F: memory.grow(1), consts(0), i32.eqz(1), i32.cmp(2)
    .byte 1, 0, 0, 0, 0, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2
// 0x50..0x5F: i64.eqz(1), i64.cmp(2), f32.cmp(2)
    .byte 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2
// 0x60..0x6F: f32.ge(2), f64.cmp(2), i32.un(1), i32.bin(2)
    .byte 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 2, 2, 2, 2, 2, 2
// 0x70..0x7F: i32.bin(2), i64.un(1), i64.bin(2)
    .byte 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 2, 2, 2, 2
// 0x80..0x8F: i64.bin(2), f32.un(1)
    .byte 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1
// 0x90..0x9F: f32.un(1), f32.bin(2), f64.un(1)
    .byte 1, 1, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1
// 0xA0..0xAF: f64.bin(2), conv(1)
    .byte 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1
// 0xB0..0xBF: conv(1)
    .byte 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
// 0xC0..0xCF: sign-ext(1), C5..CF(0)
    .byte 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
// 0xD0..0xFF: ref/misc/0xFC (checked per sub-op)
    .rept 48
    .byte 0
    .endr

.section .text, "ax", %progbits
.balign 16

.global wasm_jit_compile_module
.global wasm_jit_call
.global wasm_jit_free_module
.global wasm_jit_set_enabled
.global wasm_jit_get_stats
.global wasm_jit_parallel_rows

// ============================================================================
// Control / Stats API
// ============================================================================
wasm_jit_set_enabled:
    adrp x16, g_wasm_jit_enabled
    str w0, [x16, :lo12:g_wasm_jit_enabled]
    return

wasm_jit_get_stats:
    cbz x0, wasm_jit_get_stats.no_cnt
    adrp x16, g_wasm_jit_compiled_cnt
    ldr x8, [x16, :lo12:g_wasm_jit_compiled_cnt]
    str x8, [x0]
wasm_jit_get_stats.no_cnt:
    cbz x1, wasm_jit_get_stats.no_bytes
    adrp x16, g_wasm_jit_total_bytes
    ldr x8, [x16, :lo12:g_wasm_jit_total_bytes]
    str x8, [x1]
wasm_jit_get_stats.no_bytes:
    cbz x2, wasm_jit_get_stats.done
    adrp x16, g_wasm_jit_last_us
    ldr x8, [x16, :lo12:g_wasm_jit_last_us]
    str x8, [x2]
wasm_jit_get_stats.done:
    return

wasm_jit_free_module:
    cbz x0, wasm_jit_free_module.done
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x0, [x19, #104]    // mov rdi, [rbx + WI_JIT_CODE_PTR]
    cbz x0, wasm_jit_free_module.clear
    ldr x1, [x19, #112]    // mov rsi, [rbx + WI_JIT_CODE_CAP]
    cbz x1, wasm_jit_free_module.clear
    call sys_munmap
wasm_jit_free_module.clear:
    str xzr, [x19, #104]    // mov qword [rbx + WI_JIT_CODE_PTR], 0
    str xzr, [x19, #112]    // mov qword [rbx + WI_JIT_CODE_CAP], 0
    str wzr, [x19, #120]    // mov dword [rbx + WI_JIT_CODE_LEN], 0
    str wzr, [x19, #124]    // mov dword [rbx + WI_JIT_COMPILED], 0
    add x0, x19, #151552    // lea rdi, [rbx + WI_JIT_FUNCS]
    add x0, x0, #256
    mov w1, #0x20000    // mov esi, WASM_MAX_FUNCS * WJF_SIZE
    call mem_zero
    ldr x19, [x28], #8
wasm_jit_free_module.done:
    return

// ============================================================================
// Runtime Helpers Invoked Directly by Native JIT Code
// All preserve rbx, rbp, r12, r13, r14, r15 (System V ABI)!
// ============================================================================

// wj_rt_import_call(rdi=inst, esi=imp_idx, rdx=args_ptr, ecx=argc) -> rax=ret_val, edx=trap_flag
wj_rt_import_call:
    str x20, [x28, #-8]!
    mov x20, x28
    and x28, x28, #0xfffffffffffffff0    // guarantee 16-byte stack alignment for host calls
    sub x28, x28, #32
    str x0, [x28, #16]    // save inst
    str xzr, [x28]    // ret_val

    mov w8, w1
    lsl w8, w8, #5
    add x1, x0, x8    // lea rsi, [rdi + WI_IMPORTS + rax]
    add x1, x1, #282624
    add x1, x1, #256
    mov x4, x28
    call wasi_dispatch_import

// Refresh r12/r13 in case memory grew during host import
    ldr x3, [x28, #16]
    ldr x21, [x3, #24]    // mov r12, [rcx + WI_MEM_PTR]
    ldr x22, [x3, #32]    // mov r13, [rcx + WI_MEM_LEN]

    ldr x3, [x28]    // ret_val
    mov w2, #0    // trap = 0
    cbz x8, wj_rt_import_call.ok
    mov w2, #1    // unwind stack on proc_exit (WI_EXIT_FLAG=1) or trap
wj_rt_import_call.ok:
    mov x8, x3
    mov x28, x20
    ldr x20, [x28], #8
    return

// wj_rt_mem_grow(rdi=inst, esi=delta) -> rax=old_pages_or_neg1 (also updates r13!)
wj_rt_mem_grow:
    str x20, [x28, #-8]!
    mov x20, x28
    and x28, x28, #0xfffffffffffffff0
    str x0, [x28, #-8]!
    sub x28, x28, #8
    call wasm_mem_grow_helper
    ldr x3, [x28, #8]
    ldr x21, [x3, #24]    // mov r12, [rcx + WI_MEM_PTR]
    ldr x22, [x3, #32]    // mov r13, [rcx + WI_MEM_LEN]
    mov x28, x20
    ldr x20, [x28], #8
    return

// wj_rt_mem_copy(rdi=inst, esi=dst, edx=src, ecx=n) -> eax (0=ok, 1=trap)
wj_rt_mem_copy:
    mov w1, w1
    mov w2, w2
    mov w3, w3
    add x4, x1, x3
    ldr x15, [x0, #32]    // cmp r8, [rdi + WI_MEM_LEN]
    cmp x4, x15
    b.hi wj_rt_mem_copy.trap
    add x4, x2, x3
    ldr x15, [x0, #32]    // cmp r8, [rdi + WI_MEM_LEN]
    cmp x4, x15
    b.hi wj_rt_mem_copy.trap
    cbz x3, wj_rt_mem_copy.ok
    ldr x4, [x0, #24]    // mov r8, [rdi + WI_MEM_PTR]
    add x0, x4, x1
    add x1, x4, x2
    cmp x0, x1
    b.ls wj_rt_mem_copy.fwd
    add x0, x0, x3
    sub x0, x0, #1
    add x1, x1, x3
    sub x1, x1, #1
    bl __rep_movsb_down
    b wj_rt_mem_copy.ok
wj_rt_mem_copy.fwd:
    bl __rep_movsb
wj_rt_mem_copy.ok:
    mov w8, #0
    return
wj_rt_mem_copy.trap:
    mov w8, #1
    return

// wj_rt_mem_fill(rdi=inst, esi=dst, edx=val, ecx=n) -> eax (0=ok, 1=trap)
wj_rt_mem_fill:
    mov w1, w1
    mov w3, w3
    add x4, x1, x3
    ldr x15, [x0, #32]    // cmp r8, [rdi + WI_MEM_LEN]
    cmp x4, x15
    b.hi wj_rt_mem_fill.trap
    cbz x3, wj_rt_mem_fill.ok
    ldr x4, [x0, #24]    // mov r8, [rdi + WI_MEM_PTR]
    add x0, x4, x1
    mov w8, w2
    bl __rep_stosb
wj_rt_mem_fill.ok:
    mov w8, #0
    return
wj_rt_mem_fill.trap:
    mov w8, #1
    return

// wj_rt_mem_init(rdi=inst, esi=data_idx, edx=dst, ecx=src, r8d=n) -> eax (0=ok, 1=trap)
wj_rt_mem_init:
    mov w2, w2
    mov w3, w3
    mov w4, w4
    ldr w15, [x0, #148]    // cmp esi, [rdi + WI_DATASEG_CNT]
    cmp w1, w15
    b.hs wj_rt_mem_init.trap
    mov w13, #24    // imul eax, esi, WDS_SIZE
    mul w8, w1, w13
    add x5, x0, x8    // lea r9, [rdi + WI_DATASEGS + rax]
    add x5, x5, #294912
    add x5, x5, #256
    // cmp dword [r9 + WDS_DROPPED], 0
    ldr w14, [x5, #12]
    cbnz w14, wj_rt_mem_init.dropped
    ldr w8, [x5, #8]    // mov eax, [r9 + WDS_LEN]
    add x9, x3, x4
    cmp x9, x8
    b.hi wj_rt_mem_init.trap
    add x9, x2, x4
    ldr x15, [x0, #32]    // cmp r10, [rdi + WI_MEM_LEN]
    cmp x9, x15
    b.hi wj_rt_mem_init.trap
    cbz x4, wj_rt_mem_init.ok
    ldr x9, [x0, #24]    // mov r10, [rdi + WI_MEM_PTR]
    add x0, x9, x2
    ldr x1, [x5]    // mov rsi, [r9 + WDS_PTR]
    add x1, x1, x3
    mov x3, x4
    bl __rep_movsb
wj_rt_mem_init.ok:
    mov w8, #0
    return
wj_rt_mem_init.dropped:
    cbnz x4, wj_rt_mem_init.trap
    cbnz x3, wj_rt_mem_init.trap
    ldr x15, [x0, #32]    // cmp rdx, [rdi + WI_MEM_LEN]
    cmp x2, x15
    b.hi wj_rt_mem_init.trap
    mov w8, #0
    return
wj_rt_mem_init.trap:
    mov w8, #1
    return

// wj_rt_data_drop(rdi=inst, esi=data_idx) -> eax (0=ok, 1=trap)
wj_rt_data_drop:
    ldr w15, [x0, #148]    // cmp esi, [rdi + WI_DATASEG_CNT]
    cmp w1, w15
    b.hs wj_rt_data_drop.trap
    mov w13, #24    // imul eax, esi, WDS_SIZE
    mul w8, w1, w13
    mov w14, #1    // mov dword [rdi + WI_DATASEGS + rax + WDS_DROPPED], 1
    add x16, x0, x8
    add x16, x16, #294912
    str w14, [x16, #268]
    mov w8, #0
    return
wj_rt_data_drop.trap:
    mov w8, #1
    return

// wj_rt_check_indirect(rdi=inst, esi=elem_idx, edx=expected_type_idx) -> rax=entry_ptr (0=trap)
wj_rt_check_indirect:
    mov w1, w1
    ldr w15, [x0, #128]    // cmp esi, [rdi + WI_TABLE_LEN]
    cmp w1, w15
    b.hs wj_rt_check_indirect.fail
    add x16, x0, x1, lsl #2    // mov eax, [rdi + WI_TABLE + rsi * 4]  ; callee func_idx
    add x16, x16, #286720
    ldr w8, [x16, #256]
    ldr w15, [x0, #64]    // cmp eax, [rdi + WI_FUNC_CNT]
    cmp w8, w15
    b.hs wj_rt_check_indirect.fail
    mov w3, w8
    lsl w3, w3, #5
    add x16, x0, x3    // mov r8d, [rdi + WI_FUNCS + rcx + WF_TYPE_IDX]
    ldr w4, [x16, #8448]
    cmp w4, w2
    b.eq wj_rt_check_indirect.type_ok
// Structural signature comparison
    lsl w4, w4, #5
    add x5, x0, x4    // lea r9, [rdi + WI_TYPES + r8]
    add x5, x5, #256
    mov w4, w2
    lsl w4, w4, #5
    add x9, x0, x4    // lea r10, [rdi + WI_TYPES + r8]
    add x9, x9, #256
    ldr w4, [x5]    // mov r8d, [r9 + WT_PARAM_CNT]
    ldr w15, [x9]    // cmp r8d, [r10 + WT_PARAM_CNT]
    cmp w4, w15
    b.ne wj_rt_check_indirect.fail
    ldr w10, [x5, #4]    // mov r11d, [r9 + WT_RES_CNT]
    ldr w15, [x9, #4]    // cmp r11d, [r10 + WT_RES_CNT]
    cmp w10, w15
    b.ne wj_rt_check_indirect.fail
    str x3, [x28, #-8]!
    ldr x3, [x5, #8]    // mov rcx, [r9 + WT_PARAMS_PTR]
    ldr x1, [x9, #8]    // mov rsi, [r10 + WT_PARAMS_PTR]
    mov w2, #0
wj_rt_check_indirect.p_l:
    cmp w2, w4
    b.hs wj_rt_check_indirect.r_c
    ldrb w14, [x3, x2]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x1, x2]
    cmp w14, w15
    b.ne wj_rt_check_indirect.fail_pop
    add w2, w2, #1
    b wj_rt_check_indirect.p_l
wj_rt_check_indirect.r_c:
    ldr x3, [x5, #16]    // mov rcx, [r9 + WT_RESULTS_PTR]
    ldr x1, [x9, #16]    // mov rsi, [r10 + WT_RESULTS_PTR]
    mov w2, #0
wj_rt_check_indirect.r_l:
    cmp w2, w10
    b.hs wj_rt_check_indirect.type_ok_pop
    ldrb w14, [x3, x2]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x1, x2]
    cmp w14, w15
    b.ne wj_rt_check_indirect.fail_pop
    add w2, w2, #1
    b wj_rt_check_indirect.r_l
wj_rt_check_indirect.type_ok_pop:
    ldr x3, [x28], #8
    b wj_rt_check_indirect.type_ok
wj_rt_check_indirect.fail_pop:
    ldr x3, [x28], #8
    b wj_rt_check_indirect.fail
wj_rt_check_indirect.type_ok:
    add x16, x0, x3    // mov rax, [rdi + WI_JIT_FUNCS + rcx + WJF_ENTRY_PTR]
    add x16, x16, #151552
    ldr x8, [x16, #256]
    return
wj_rt_check_indirect.fail:
    mov w8, #0
    return

// Bit-count helpers (rdi=val -> rax=res)
wj_rt_i32_clz:
    cbz w0, wj_rt_i32_clz.z32
    clz w3, w0
    eor w3, w3, #31
    mov w8, #31
    sub w8, w8, w3
    return
wj_rt_i32_clz.z32:
    mov w8, #32
    return

wj_rt_i32_ctz:
    cbz w0, wj_rt_i32_ctz.z32
    rbit w8, w0
    clz w8, w8
    return
wj_rt_i32_ctz.z32:
    mov w8, #32
    return

wj_rt_i32_popcnt:
    mov w8, #0
wj_rt_i32_popcnt.l:
    cbz w0, wj_rt_i32_popcnt.d
    sub w3, w0, #1
    and w0, w0, w3
    add w8, w8, #1
    b wj_rt_i32_popcnt.l
wj_rt_i32_popcnt.d:
    return

wj_rt_i64_clz:
    cbz x0, wj_rt_i64_clz.z64
    clz x3, x0
    eor x3, x3, #63
    mov w8, #63
    sub w8, w8, w3
    return
wj_rt_i64_clz.z64:
    mov w8, #64
    return

wj_rt_i64_ctz:
    cbz x0, wj_rt_i64_ctz.z64
    rbit x8, x0
    clz x8, x8
    return
wj_rt_i64_ctz.z64:
    mov w8, #64
    return

wj_rt_i64_popcnt:
    mov w8, #0
wj_rt_i64_popcnt.l:
    cbz x0, wj_rt_i64_popcnt.d
    sub x3, x0, #1
    and x0, x0, x3
    add w8, w8, #1
    b wj_rt_i64_popcnt.l
wj_rt_i64_popcnt.d:
    return

// i64 div/rem helpers (rdi=a, rsi=b -> rax=res, edx=trap)
wj_rt_i64_div_s:
    cbz x1, wj_rt_i64_div_s.trap
    mov x8, #0x8000000000000000
    cmp x0, x8
    b.ne wj_rt_i64_div_s.go
    cmn x1, #1
    b.eq wj_rt_i64_div_s.trap
wj_rt_i64_div_s.go:
    mov x8, x0
    asr x2, x8, #63
    mov x15, x1
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    mov w2, #0
    return
wj_rt_i64_div_s.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_i64_div_u:
    cbz x1, wj_rt_i64_div_u.trap
    mov x8, x0
    mov w2, #0
    udiv x12, x8, x1
    msub x2, x12, x1, x8
    mov x8, x12
    mov w2, #0
    return
wj_rt_i64_div_u.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_i64_rem_s:
    cbz x1, wj_rt_i64_rem_s.trap
    mov x8, #0x8000000000000000
    cmp x0, x8
    b.ne wj_rt_i64_rem_s.go
    cmn x1, #1
    b.ne wj_rt_i64_rem_s.go
    mov w8, #0
    mov w2, #0
    return
wj_rt_i64_rem_s.go:
    mov x8, x0
    asr x2, x8, #63
    mov x15, x1
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    mov x8, x2
    mov w2, #0
    return
wj_rt_i64_rem_s.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_i64_rem_u:
    cbz x1, wj_rt_i64_rem_u.trap
    mov x8, x0
    mov w2, #0
    udiv x12, x8, x1
    msub x2, x12, x1, x8
    mov x8, x12
    mov x8, x2
    mov w2, #0
    return
wj_rt_i64_rem_u.trap:
    mov w8, #0
    mov w2, #1
    return

// f32/f64 rounding, min/max, copysign, unsigned-i64 conversions, trunc, trunc_sat helpers
wj_rt_f32_trunc:
    mov w8, w0
    mov w2, w8
    and w2, w2, #0x7fffffff
    movz w13, #0x4b00, lsl #16
    cmp w2, w13
    b.hs wj_rt_f32_trunc.done
    fmov s0, w8
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w3, s0
    tbnz w12, #31, .Lt1
    mov w3, #0x80000000
.Lt1:
    scvtf s0, w3
    fmov w3, s0
    and w8, w8, #0x80000000
    orr w3, w3, w8
    mov w8, w3
wj_rt_f32_trunc.done:
    return

wj_rt_f32_floor:
    mov w8, w0
    mov w2, w8
    and w2, w2, #0x7fffffff
    movz w13, #0x4b00, lsl #16
    cmp w2, w13
    b.hs wj_rt_f32_floor.done
    fmov s0, w8
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w3, s0
    tbnz w12, #31, .Lt2
    mov w3, #0x80000000
.Lt2:
    scvtf s1, w3
    fcmp s1, s0
    b.le wj_rt_f32_floor.ok
    sub w3, w3, #1
    scvtf s1, w3
wj_rt_f32_floor.ok:
    fmov w3, s1
    tst w3, #0x7fffffff
    b.ne wj_rt_f32_floor.st
    and w8, w8, #0x80000000
    orr w3, w3, w8
wj_rt_f32_floor.st:
    mov w8, w3
wj_rt_f32_floor.done:
    return

wj_rt_f32_ceil:
    mov w8, w0
    mov w2, w8
    and w2, w2, #0x7fffffff
    movz w13, #0x4b00, lsl #16
    cmp w2, w13
    b.hs wj_rt_f32_ceil.done
    fmov s0, w8
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w3, s0
    tbnz w12, #31, .Lt3
    mov w3, #0x80000000
.Lt3:
    scvtf s1, w3
    fcmp s0, s1
    b.le wj_rt_f32_ceil.ok
    add w3, w3, #1
    scvtf s1, w3
wj_rt_f32_ceil.ok:
    fmov w3, s1
    tst w3, #0x7fffffff
    b.ne wj_rt_f32_ceil.st
    and w8, w8, #0x80000000
    orr w3, w3, w8
wj_rt_f32_ceil.st:
    mov w8, w3
wj_rt_f32_ceil.done:
    return

wj_rt_f32_nearest:
    mov w8, w0
    mov w2, w8
    and w2, w2, #0x7fffffff
    movz w13, #0x4b00, lsl #16
    cmp w2, w13
    b.hs wj_rt_f32_nearest.done
    fmov s0, w8
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtns w3, s0
    tbnz w12, #31, .Lt4
    mov w3, #0x80000000
.Lt4:
    scvtf s1, w3
    fmov w3, s1
    tst w3, #0x7fffffff
    b.ne wj_rt_f32_nearest.st
    and w8, w8, #0x80000000
    orr w3, w3, w8
wj_rt_f32_nearest.st:
    mov w8, w3
wj_rt_f32_nearest.done:
    return

wj_rt_f64_trunc:
    mov x8, x0
    mov x2, x8
    mov x3, #0x7fffffffffffffff
    and x2, x2, x3
    adrp x16, wj_c_f64_2p52
    ldr x15, [x16, :lo12:wj_c_f64_2p52]
    cmp x2, x15
    b.hs wj_rt_f64_trunc.done
    fmov d0, x8
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x3, d0
    tbnz w12, #31, .Lt5
    mov x3, #0x8000000000000000
.Lt5:
    scvtf d0, x3
    fmov x3, d0
    mov x2, #0x8000000000000000
    and x8, x8, x2
    orr x3, x3, x8
    mov x8, x3
wj_rt_f64_trunc.done:
    return

wj_rt_f64_floor:
    mov x8, x0
    mov x2, x8
    mov x3, #0x7fffffffffffffff
    and x2, x2, x3
    adrp x16, wj_c_f64_2p52
    ldr x15, [x16, :lo12:wj_c_f64_2p52]
    cmp x2, x15
    b.hs wj_rt_f64_floor.done
    fmov d0, x8
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x3, d0
    tbnz w12, #31, .Lt6
    mov x3, #0x8000000000000000
.Lt6:
    scvtf d1, x3
    fcmp d1, d0
    b.le wj_rt_f64_floor.ok
    sub x3, x3, #1
    scvtf d1, x3
wj_rt_f64_floor.ok:
    fmov x3, d1
    mov x2, #0x7fffffffffffffff
    tst x3, x2
    b.ne wj_rt_f64_floor.st
    mvn x2, x2
    and x8, x8, x2
    orr x3, x3, x8
wj_rt_f64_floor.st:
    mov x8, x3
wj_rt_f64_floor.done:
    return

wj_rt_f64_ceil:
    mov x8, x0
    mov x2, x8
    mov x3, #0x7fffffffffffffff
    and x2, x2, x3
    adrp x16, wj_c_f64_2p52
    ldr x15, [x16, :lo12:wj_c_f64_2p52]
    cmp x2, x15
    b.hs wj_rt_f64_ceil.done
    fmov d0, x8
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x3, d0
    tbnz w12, #31, .Lt7
    mov x3, #0x8000000000000000
.Lt7:
    scvtf d1, x3
    fcmp d0, d1
    b.le wj_rt_f64_ceil.ok
    add x3, x3, #1
    scvtf d1, x3
wj_rt_f64_ceil.ok:
    fmov x3, d1
    mov x2, #0x7fffffffffffffff
    tst x3, x2
    b.ne wj_rt_f64_ceil.st
    mvn x2, x2
    and x8, x8, x2
    orr x3, x3, x8
wj_rt_f64_ceil.st:
    mov x8, x3
wj_rt_f64_ceil.done:
    return

wj_rt_f64_nearest:
    mov x8, x0
    mov x2, x8
    mov x3, #0x7fffffffffffffff
    and x2, x2, x3
    adrp x16, wj_c_f64_2p52
    ldr x15, [x16, :lo12:wj_c_f64_2p52]
    cmp x2, x15
    b.hs wj_rt_f64_nearest.done
    fmov d0, x8
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtns x3, d0
    tbnz w12, #31, .Lt8
    mov x3, #0x8000000000000000
.Lt8:
    scvtf d1, x3
    fmov x3, d1
    mov x2, #0x7fffffffffffffff
    tst x3, x2
    b.ne wj_rt_f64_nearest.st
    mvn x2, x2
    and x8, x8, x2
    orr x3, x3, x8
wj_rt_f64_nearest.st:
    mov x8, x3
wj_rt_f64_nearest.done:
    return

wj_rt_f32_min:
    mov w8, w0
    mov w2, w1
    fmov s0, w8
    fmov s1, w2
    fcmp s0, s1
    b.vs wj_rt_f32_min.nan
    b.lt wj_rt_f32_min.ret_a
    b.gt wj_rt_f32_min.ret_b
    orr w8, w8, w2
    return
wj_rt_f32_min.nan:
    mov w8, #0x7fc00000
    return
wj_rt_f32_min.ret_b:
    mov w8, w2
wj_rt_f32_min.ret_a:
    return

wj_rt_f32_max:
    mov w8, w0
    mov w2, w1
    fmov s0, w8
    fmov s1, w2
    fcmp s0, s1
    b.vs wj_rt_f32_max.nan
    b.gt wj_rt_f32_max.ret_a
    b.lt wj_rt_f32_max.ret_b
    and w8, w8, w2
    return
wj_rt_f32_max.nan:
    mov w8, #0x7fc00000
    return
wj_rt_f32_max.ret_b:
    mov w8, w2
wj_rt_f32_max.ret_a:
    return

wj_rt_f64_min:
    mov x8, x0
    mov x2, x1
    fmov d0, x8
    fmov d1, x2
    fcmp d0, d1
    b.vs wj_rt_f64_min.nan
    b.lt wj_rt_f64_min.ret_a
    b.gt wj_rt_f64_min.ret_b
    orr x8, x8, x2
    return
wj_rt_f64_min.nan:
    mov x8, #0x7ff8000000000000
    return
wj_rt_f64_min.ret_b:
    mov x8, x2
wj_rt_f64_min.ret_a:
    return

wj_rt_f64_max:
    mov x8, x0
    mov x2, x1
    fmov d0, x8
    fmov d1, x2
    fcmp d0, d1
    b.vs wj_rt_f64_max.nan
    b.gt wj_rt_f64_max.ret_a
    b.lt wj_rt_f64_max.ret_b
    and x8, x8, x2
    return
wj_rt_f64_max.nan:
    mov x8, #0x7ff8000000000000
    return
wj_rt_f64_max.ret_b:
    mov x8, x2
wj_rt_f64_max.ret_a:
    return

wj_rt_f64_copysign:
    mov x8, #0x7fffffffffffffff
    and x0, x0, x8
    mvn x8, x8
    and x1, x1, x8
    orr x0, x0, x1
    mov x8, x0
    return

wj_rt_f32_cvt_u64:
    cmp x0, #0
    b.mi wj_rt_f32_cvt_u64.hi
    scvtf s0, x0
    fmov w8, s0
    return
wj_rt_f32_cvt_u64.hi:
    mov x2, x0
    lsr x0, x0, #1
    and w2, w2, #0x1
    orr x0, x0, x2
    scvtf s0, x0
    fadd s0, s0, s0
    fmov w8, s0
    return

wj_rt_f64_cvt_u64:
    cmp x0, #0
    b.mi wj_rt_f64_cvt_u64.hi
    scvtf d0, x0
    fmov x8, d0
    return
wj_rt_f64_cvt_u64.hi:
    mov x2, x0
    lsr x0, x0, #1
    and w2, w2, #0x1
    orr x0, x0, x2
    scvtf d0, x0
    fadd d0, d0, d0
    fmov x8, d0
    return

// Trapping truncations (rdi=val -> rax=res, edx=trap)
wj_rt_trunc_f32_s32:
    fmov s0, w0
    fcmp s0, s0
    b.vs wj_rt_trunc_f32_s32.trap
    adrp x16, wj_c_f32_i32_max
    ldr s16, [x16, :lo12:wj_c_f32_i32_max]
    fcmp s0, s16
    b.ge wj_rt_trunc_f32_s32.trap
    adrp x16, wj_c_f32_i32_min
    ldr s16, [x16, :lo12:wj_c_f32_i32_min]
    fcmp s0, s16
    b.lt wj_rt_trunc_f32_s32.trap
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s0
    tbnz w12, #31, .Lt9
    mov w8, #0x80000000
.Lt9:
    mov w8, w8
    mov w2, #0
    return
wj_rt_trunc_f32_s32.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_trunc_f32_u32:
    fmov s0, w0
    fcmp s0, s0
    b.vs wj_rt_trunc_f32_u32.trap
    adrp x16, wj_c_f32_neg1
    ldr s16, [x16, :lo12:wj_c_f32_neg1]
    fcmp s0, s16
    b.le wj_rt_trunc_f32_u32.trap
    adrp x16, wj_c_f32_u32_max
    ldr s16, [x16, :lo12:wj_c_f32_u32_max]
    fcmp s0, s16
    b.ge wj_rt_trunc_f32_u32.trap
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt10
    mov x8, #0x8000000000000000
.Lt10:
    mov w8, w8
    mov w2, #0
    return
wj_rt_trunc_f32_u32.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_trunc_f64_s32:
    fmov d0, x0
    fcmp d0, d0
    b.vs wj_rt_trunc_f64_s32.trap
    adrp x16, wj_c_f64_i32_max
    ldr d16, [x16, :lo12:wj_c_f64_i32_max]
    fcmp d0, d16
    b.ge wj_rt_trunc_f64_s32.trap
    adrp x16, wj_c_f64_i32_minm
    ldr d16, [x16, :lo12:wj_c_f64_i32_minm]
    fcmp d0, d16
    b.le wj_rt_trunc_f64_s32.trap
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt11
    mov w8, #0x80000000
.Lt11:
    mov w8, w8
    mov w2, #0
    return
wj_rt_trunc_f64_s32.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_trunc_f64_u32:
    fmov d0, x0
    fcmp d0, d0
    b.vs wj_rt_trunc_f64_u32.trap
    adrp x16, wj_c_f64_neg1
    ldr d16, [x16, :lo12:wj_c_f64_neg1]
    fcmp d0, d16
    b.le wj_rt_trunc_f64_u32.trap
    adrp x16, wj_c_f64_u32_max
    ldr d16, [x16, :lo12:wj_c_f64_u32_max]
    fcmp d0, d16
    b.ge wj_rt_trunc_f64_u32.trap
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt12
    mov x8, #0x8000000000000000
.Lt12:
    mov w8, w8
    mov w2, #0
    return
wj_rt_trunc_f64_u32.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_trunc_f32_s64:
    fmov s0, w0
    fcmp s0, s0
    b.vs wj_rt_trunc_f32_s64.trap
    adrp x16, wj_c_f32_i64_max
    ldr s16, [x16, :lo12:wj_c_f32_i64_max]
    fcmp s0, s16
    b.ge wj_rt_trunc_f32_s64.trap
    adrp x16, wj_c_f32_i64_min
    ldr s16, [x16, :lo12:wj_c_f32_i64_min]
    fcmp s0, s16
    b.lt wj_rt_trunc_f32_s64.trap
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt13
    mov x8, #0x8000000000000000
.Lt13:
    mov w2, #0
    return
wj_rt_trunc_f32_s64.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_trunc_f32_u64:
    fmov s0, w0
    fcmp s0, s0
    b.vs wj_rt_trunc_f32_u64.trap
    adrp x16, wj_c_f32_neg1
    ldr s16, [x16, :lo12:wj_c_f32_neg1]
    fcmp s0, s16
    b.le wj_rt_trunc_f32_u64.trap
    adrp x16, wj_c_f32_u64_max
    ldr s16, [x16, :lo12:wj_c_f32_u64_max]
    fcmp s0, s16
    b.ge wj_rt_trunc_f32_u64.trap
    adrp x16, wj_c_f32_i64_max
    ldr s16, [x16, :lo12:wj_c_f32_i64_max]
    fcmp s0, s16
    b.ge wj_rt_trunc_f32_u64.hi
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt14
    mov x8, #0x8000000000000000
.Lt14:
    mov w2, #0
    return
wj_rt_trunc_f32_u64.hi:
    adrp x16, wj_c_f32_i64_max
    ldr s16, [x16, :lo12:wj_c_f32_i64_max]
    fsub s0, s0, s16
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt15
    mov x8, #0x8000000000000000
.Lt15:
    mov x3, #0x8000000000000000
    orr x8, x8, x3
    mov w2, #0
    return
wj_rt_trunc_f32_u64.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_trunc_f64_s64:
    fmov d0, x0
    fcmp d0, d0
    b.vs wj_rt_trunc_f64_s64.trap
    adrp x16, wj_c_f64_i64_max
    ldr d16, [x16, :lo12:wj_c_f64_i64_max]
    fcmp d0, d16
    b.ge wj_rt_trunc_f64_s64.trap
    adrp x16, wj_c_f64_i64_min
    ldr d16, [x16, :lo12:wj_c_f64_i64_min]
    fcmp d0, d16
    b.lt wj_rt_trunc_f64_s64.trap
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt16
    mov x8, #0x8000000000000000
.Lt16:
    mov w2, #0
    return
wj_rt_trunc_f64_s64.trap:
    mov w8, #0
    mov w2, #1
    return

wj_rt_trunc_f64_u64:
    fmov d0, x0
    fcmp d0, d0
    b.vs wj_rt_trunc_f64_u64.trap
    adrp x16, wj_c_f64_neg1
    ldr d16, [x16, :lo12:wj_c_f64_neg1]
    fcmp d0, d16
    b.le wj_rt_trunc_f64_u64.trap
    adrp x16, wj_c_f64_u64_max
    ldr d16, [x16, :lo12:wj_c_f64_u64_max]
    fcmp d0, d16
    b.ge wj_rt_trunc_f64_u64.trap
    adrp x16, wj_c_f64_i64_max
    ldr d16, [x16, :lo12:wj_c_f64_i64_max]
    fcmp d0, d16
    b.ge wj_rt_trunc_f64_u64.hi
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt17
    mov x8, #0x8000000000000000
.Lt17:
    mov w2, #0
    return
wj_rt_trunc_f64_u64.hi:
    adrp x16, wj_c_f64_i64_max
    ldr d16, [x16, :lo12:wj_c_f64_i64_max]
    fsub d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt18
    mov x8, #0x8000000000000000
.Lt18:
    mov x3, #0x8000000000000000
    orr x8, x8, x3
    mov w2, #0
    return
wj_rt_trunc_f64_u64.trap:
    mov w8, #0
    mov w2, #1
    return

// Saturating truncations (0xFC 0..7, never trap: rdi=val -> rax=res)
wj_rt_tsat_f32_s32:
    fmov s0, w0
    fcmp s0, s0
    b.vs wj_rt_tsat_f32_s32.z
    adrp x16, wj_c_f32_i32_max
    ldr s16, [x16, :lo12:wj_c_f32_i32_max]
    fcmp s0, s16
    b.ge wj_rt_tsat_f32_s32.hi
    adrp x16, wj_c_f32_i32_min
    ldr s16, [x16, :lo12:wj_c_f32_i32_min]
    fcmp s0, s16
    b.le wj_rt_tsat_f32_s32.lo
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s0
    tbnz w12, #31, .Lt19
    mov w8, #0x80000000
.Lt19:
    mov w8, w8
    return
wj_rt_tsat_f32_s32.hi:
    mov w8, #0x7fffffff
    return
wj_rt_tsat_f32_s32.lo:
    mov w8, #0x80000000
    return
wj_rt_tsat_f32_s32.z:
    mov w8, #0
    return

wj_rt_tsat_f32_u32:
    fmov s0, w0
    fcmp s0, s0
    b.vs wj_rt_tsat_f32_u32.z
    adrp x16, wj_c_f32_zero
    ldr s16, [x16, :lo12:wj_c_f32_zero]
    fcmp s0, s16
    b.le wj_rt_tsat_f32_u32.z
    adrp x16, wj_c_f32_u32_max
    ldr s16, [x16, :lo12:wj_c_f32_u32_max]
    fcmp s0, s16
    b.ge wj_rt_tsat_f32_u32.hi
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt20
    mov x8, #0x8000000000000000
.Lt20:
    mov w8, w8
    return
wj_rt_tsat_f32_u32.hi:
    mov w8, #-1
    return
wj_rt_tsat_f32_u32.z:
    mov w8, #0
    return

wj_rt_tsat_f64_s32:
    fmov d0, x0
    fcmp d0, d0
    b.vs wj_rt_tsat_f64_s32.z
    adrp x16, wj_c_f64_i32_max
    ldr d16, [x16, :lo12:wj_c_f64_i32_max]
    fcmp d0, d16
    b.ge wj_rt_tsat_f64_s32.hi
    adrp x16, wj_c_f64_i32_min
    ldr d16, [x16, :lo12:wj_c_f64_i32_min]
    fcmp d0, d16
    b.le wj_rt_tsat_f64_s32.lo
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt21
    mov w8, #0x80000000
.Lt21:
    mov w8, w8
    return
wj_rt_tsat_f64_s32.hi:
    mov w8, #0x7fffffff
    return
wj_rt_tsat_f64_s32.lo:
    mov w8, #0x80000000
    return
wj_rt_tsat_f64_s32.z:
    mov w8, #0
    return

wj_rt_tsat_f64_u32:
    fmov d0, x0
    fcmp d0, d0
    b.vs wj_rt_tsat_f64_u32.z
    adrp x16, wj_c_f64_zero
    ldr d16, [x16, :lo12:wj_c_f64_zero]
    fcmp d0, d16
    b.le wj_rt_tsat_f64_u32.z
    adrp x16, wj_c_f64_u32_max
    ldr d16, [x16, :lo12:wj_c_f64_u32_max]
    fcmp d0, d16
    b.ge wj_rt_tsat_f64_u32.hi
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt22
    mov x8, #0x8000000000000000
.Lt22:
    mov w8, w8
    return
wj_rt_tsat_f64_u32.hi:
    mov w8, #-1
    return
wj_rt_tsat_f64_u32.z:
    mov w8, #0
    return

wj_rt_tsat_f32_s64:
    fmov s0, w0
    fcmp s0, s0
    b.vs wj_rt_tsat_f32_s64.z
    adrp x16, wj_c_f32_i64_max
    ldr s16, [x16, :lo12:wj_c_f32_i64_max]
    fcmp s0, s16
    b.ge wj_rt_tsat_f32_s64.hi
    adrp x16, wj_c_f32_i64_min
    ldr s16, [x16, :lo12:wj_c_f32_i64_min]
    fcmp s0, s16
    b.le wj_rt_tsat_f32_s64.lo
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt23
    mov x8, #0x8000000000000000
.Lt23:
    return
wj_rt_tsat_f32_s64.hi:
    mov x8, #0x7fffffffffffffff
    return
wj_rt_tsat_f32_s64.lo:
    mov x8, #0x8000000000000000
    return
wj_rt_tsat_f32_s64.z:
    mov w8, #0
    return

wj_rt_tsat_f32_u64:
    fmov s0, w0
    fcmp s0, s0
    b.vs wj_rt_tsat_f32_u64.z
    adrp x16, wj_c_f32_zero
    ldr s16, [x16, :lo12:wj_c_f32_zero]
    fcmp s0, s16
    b.le wj_rt_tsat_f32_u64.z
    adrp x16, wj_c_f32_u64_max
    ldr s16, [x16, :lo12:wj_c_f32_u64_max]
    fcmp s0, s16
    b.ge wj_rt_tsat_f32_u64.hi
    adrp x16, wj_c_f32_i64_max
    ldr s16, [x16, :lo12:wj_c_f32_i64_max]
    fcmp s0, s16
    b.ge wj_rt_tsat_f32_u64.mid
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt24
    mov x8, #0x8000000000000000
.Lt24:
    return
wj_rt_tsat_f32_u64.mid:
    adrp x16, wj_c_f32_i64_max
    ldr s16, [x16, :lo12:wj_c_f32_i64_max]
    fsub s0, s0, s16
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt25
    mov x8, #0x8000000000000000
.Lt25:
    mov x3, #0x8000000000000000
    orr x8, x8, x3
    return
wj_rt_tsat_f32_u64.hi:
    mov x8, #-1
    return
wj_rt_tsat_f32_u64.z:
    mov w8, #0
    return

wj_rt_tsat_f64_s64:
    fmov d0, x0
    fcmp d0, d0
    b.vs wj_rt_tsat_f64_s64.z
    adrp x16, wj_c_f64_i64_max
    ldr d16, [x16, :lo12:wj_c_f64_i64_max]
    fcmp d0, d16
    b.ge wj_rt_tsat_f64_s64.hi
    adrp x16, wj_c_f64_i64_min
    ldr d16, [x16, :lo12:wj_c_f64_i64_min]
    fcmp d0, d16
    b.le wj_rt_tsat_f64_s64.lo
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt26
    mov x8, #0x8000000000000000
.Lt26:
    return
wj_rt_tsat_f64_s64.hi:
    mov x8, #0x7fffffffffffffff
    return
wj_rt_tsat_f64_s64.lo:
    mov x8, #0x8000000000000000
    return
wj_rt_tsat_f64_s64.z:
    mov w8, #0
    return

wj_rt_tsat_f64_u64:
    fmov d0, x0
    fcmp d0, d0
    b.vs wj_rt_tsat_f64_u64.z
    adrp x16, wj_c_f64_zero
    ldr d16, [x16, :lo12:wj_c_f64_zero]
    fcmp d0, d16
    b.le wj_rt_tsat_f64_u64.z
    adrp x16, wj_c_f64_u64_max
    ldr d16, [x16, :lo12:wj_c_f64_u64_max]
    fcmp d0, d16
    b.ge wj_rt_tsat_f64_u64.hi
    adrp x16, wj_c_f64_i64_max
    ldr d16, [x16, :lo12:wj_c_f64_i64_max]
    fcmp d0, d16
    b.ge wj_rt_tsat_f64_u64.mid
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt27
    mov x8, #0x8000000000000000
.Lt27:
    return
wj_rt_tsat_f64_u64.mid:
    adrp x16, wj_c_f64_i64_max
    ldr d16, [x16, :lo12:wj_c_f64_i64_max]
    fsub d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt28
    mov x8, #0x8000000000000000
.Lt28:
    mov x3, #0x8000000000000000
    orr x8, x8, x3
    return
wj_rt_tsat_f64_u64.hi:
    mov x8, #-1
    return
wj_rt_tsat_f64_u64.z:
    mov w8, #0
    return

// ============================================================================
// Local LEB128 Decoders
// ============================================================================
wj_read_u32:
    mov w8, #0
    mov w3, #0
wj_read_u32.l:
    cmp x0, x1
    b.hs wj_read_u32.err
    ldrb w4, [x0]
    add x0, x0, #1
    mov w5, w4
    and w5, w5, #0x7f
    lsl w5, w5, w3
    orr w8, w8, w5
    tst w4, #0x80
    b.eq wj_read_u32.ok
    add w3, w3, #7
    cmp w3, #35
    b.hs wj_read_u32.err
    b wj_read_u32.l
wj_read_u32.ok:
    mov x2, x0
    return
wj_read_u32.err:
    mov w2, #0
    return

wj_read_i32:
    mov w8, #0
    mov w3, #0
wj_read_i32.l:
    cmp x0, x1
    b.hs wj_read_i32.err
    ldrb w4, [x0]
    add x0, x0, #1
    mov w5, w4
    and w5, w5, #0x7f
    lsl w5, w5, w3
    orr w8, w8, w5
    add w3, w3, #7
    tst w4, #0x80
    b.eq wj_read_i32.done
    cmp w3, #35
    b.hs wj_read_i32.err
    b wj_read_i32.l
wj_read_i32.done:
    cmp w3, #32
    b.hs wj_read_i32.sext
    tst w4, #0x40
    b.eq wj_read_i32.sext
    mov w5, #-1
    lsl w5, w5, w3
    orr w8, w8, w5
wj_read_i32.sext:
    sxtw x8, w8
    mov x2, x0
    return
wj_read_i32.err:
    mov w2, #0
    return

wj_read_i64:
    mov w8, #0
    mov w3, #0
wj_read_i64.l:
    cmp x0, x1
    b.hs wj_read_i64.err
    ldrb w4, [x0]
    add x0, x0, #1
    mov w5, w4
    and w5, w5, #0x7f
    lsl x5, x5, x3
    orr x8, x8, x5
    add w3, w3, #7
    tst w4, #0x80
    b.eq wj_read_i64.done
    cmp w3, #70
    b.hs wj_read_i64.err
    b wj_read_i64.l
wj_read_i64.done:
    cmp w3, #64
    b.hs wj_read_i64.ok
    tst w4, #0x40
    b.eq wj_read_i64.ok
    mov x5, #-1
    lsl x5, x5, x3
    orr x8, x8, x5
wj_read_i64.ok:
    mov x2, x0
    return
wj_read_i64.err:
    mov w2, #0
    return

// ============================================================================
// Emission Helpers (rbx = CompilerCtx*)
// ============================================================================
wj_emit1:
    ldr w3, [x19, #16]    // mov ecx, [rbx + WC_LEN]
    cmp w3, #16711680    // cmp ecx, WJIT_CODE_LIMIT
    b.hs wj_emit1.err
    ldr x2, [x19, #8]    // mov rdx, [rbx + WC_CODE]
    strb w8, [x2, x3]
    add w3, w3, #1
    str w3, [x19, #16]    // mov [rbx + WC_LEN], ecx
    return
wj_emit1.err:
    mov w14, #1    // mov dword [rbx + WC_ERR], 1
    str w14, [x19, #20]
    return

wj_emit4:
    ldr w3, [x19, #16]    // mov ecx, [rbx + WC_LEN]
    cmp w3, #16711680    // cmp ecx, WJIT_CODE_LIMIT
    b.hs wj_emit4.err
    ldr x2, [x19, #8]    // mov rdx, [rbx + WC_CODE]
    str w8, [x2, x3]
    add w3, w3, #4
    str w3, [x19, #16]    // mov [rbx + WC_LEN], ecx
    return
wj_emit4.err:
    mov w14, #1    // mov dword [rbx + WC_ERR], 1
    str w14, [x19, #20]
    return

wj_emit8:
    ldr w3, [x19, #16]    // mov ecx, [rbx + WC_LEN]
    cmp w3, #16711680    // cmp ecx, WJIT_CODE_LIMIT
    b.hs wj_emit8.err
    ldr x2, [x19, #8]    // mov rdx, [rbx + WC_CODE]
    str x8, [x2, x3]
    add w3, w3, #8
    str w3, [x19, #16]    // mov [rbx + WC_LEN], ecx
    return
wj_emit8.err:
    mov w14, #1    // mov dword [rbx + WC_ERR], 1
    str w14, [x19, #20]
    return

wj_emit_bytes:
    ldr w2, [x19, #16]    // mov edx, [rbx + WC_LEN]
    add w8, w2, w3
    cmp w8, #16711680    // cmp eax, WJIT_CODE_LIMIT
    b.hs wj_emit_bytes.err
    ldr x0, [x19, #8]    // mov rdi, [rbx + WC_CODE]
    add x0, x0, x2
    str w8, [x19, #16]    // mov [rbx + WC_LEN], eax
wj_emit_bytes.cp:
    cbz w3, wj_emit_bytes.ok
    ldrb w14, [x1]
    bfi x8, x14, #0, #8
    strb w8, [x0]
    add x1, x1, #1
    add x0, x0, #1
    sub w3, w3, #1
    b wj_emit_bytes.cp
wj_emit_bytes.ok:
    return
wj_emit_bytes.err:
    mov w14, #1    // mov dword [rbx + WC_ERR], 1
    str w14, [x19, #20]
    return

// Point the b/bl at patch_off (eax) to target_off (edx)
wj_patch32:
    sub w2, w2, w8
    asr w2, w2, #2
    and w2, w2, #0x3ffffff
    ldr x4, [x19, #8]    // mov r8, [rbx + WC_CODE]
    ldr w3, [x4, x8]
    and w3, w3, #0xfc000000
    orr w3, w3, w2
    str w3, [x4, x8]
    return

// wj_emit_imm(rax=value, ecx=register): movz/movk, skipping zero half-words
wj_emit_imm:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    mov x21, x8
    mov w22, w3
    and w8, w8, #0xffff
    lsl w8, w8, #5
    orr w8, w8, w22
    movz w13, #0xd280, lsl #16    // movz xN, #imm16
    orr w8, w8, w13
    call wj_emit4
    movz w23, #0xf2a0, lsl #16    // movk xN, #imm16, lsl #16
wj_emit_imm.next:
    lsr x21, x21, #16
    cmp x21, #0
    b.eq wj_emit_imm.done
    and w8, w21, #0xffff
    cbz w8, wj_emit_imm.skip
    lsl w8, w8, #5
    orr w8, w8, w22
    orr w8, w8, w23
    call wj_emit4
wj_emit_imm.skip:
    add w23, w23, #2097152    // next shift
    b wj_emit_imm.next
wj_emit_imm.done:
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// wj_emit_ldst(eax=byte offset, ecx=opcode with registers): 64-bit [xN, #offset]
wj_emit_ldst:
    lsl w8, w8, #7
    orr w8, w8, w3
    b wj_emit4

// wj_emit_spadj(eax=bytes, ecx=add/sub x28, x28, #0): 24-bit adjustment
wj_emit_spadj:
    stp x3, x8, [x28, #-16]!
    lsr w8, w8, #12
    cmp w8, #0
    b.eq wj_emit_spadj.low
    lsl w8, w8, #10
    orr w8, w8, w3
    orr w8, w8, #0x400000    // lsl #12
    call wj_emit4
wj_emit_spadj.low:
    ldp x3, x8, [x28], #16
    ands w8, w8, #0xfff
    b.eq wj_emit_spadj.done
    lsl w8, w8, #10
    orr w8, w8, w3
    call wj_emit4
wj_emit_spadj.done:
    return

// wj_local_ofs(eax=index) -> eax = offset of the local from x24
wj_local_ofs:
    ldr w3, [x19, #44]    // mov ecx, [rbx + WC_FN_TOTAL_LOC]
    add w3, w3, #1
    and w3, w3, #0xfffffffe    // the frame is 16-byte aligned
    sub w3, w3, w8
    lsl w8, w3, #3
    sub w8, w8, #8
    return

// Inverted arm64 condition for each x86 condition code (cset encodes the inverse)
wj_cset_inv:
    .byte 7, 6, 2, 3, 1, 0, 8, 9, 5, 4, 0, 0, 10, 11, 12, 13
.balign 4

// wj_emit_global_base(eax=offset in the instance): add x16, x23, #(high part);
// returns the low 12 bits in eax
wj_emit_global_base:
    str x8, [x28, #-8]!
    lsr w8, w8, #12
    lsl w8, w8, #10
    movz w13, #0x2f0    // add x16, x23, #0, lsl #12
    movk w13, #0x9140, lsl #16
    orr w8, w8, w13
    call wj_emit4
    ldr x8, [x28], #8
    and w8, w8, #0xfff
    return

wj_add_trap_patch:
    ldr w3, [x19, #56]    // mov ecx, [rbx + WC_TRAP_CNT]
    cmp w3, #32768    // cmp ecx, WJIT_MAX_TRAP_P
    b.hs wj_add_trap_patch.err
    add x16, x19, x3, lsl #2    // mov [rbx + WC_TRAP_ARR + rcx * 4], eax
    str w8, [x16, #8264]
    add w3, w3, #1
    str w3, [x19, #56]    // mov [rbx + WC_TRAP_CNT], ecx
    return
wj_add_trap_patch.err:
    mov w14, #1    // mov dword [rbx + WC_ERR], 1
    str w14, [x19, #20]
    return

wj_add_ret_patch:
    ldr w3, [x19, #52]    // mov ecx, [rbx + WC_RET_CNT]
    cmp w3, #2048    // cmp ecx, WJIT_MAX_RET_P
    b.hs wj_add_ret_patch.err
    add x16, x19, x3, lsl #2    // mov [rbx + WC_RET_ARR + rcx * 4], eax
    str w8, [x16, #72]
    add w3, w3, #1
    str w3, [x19, #52]    // mov [rbx + WC_RET_CNT], ecx
    return
wj_add_ret_patch.err:
    mov w14, #1    // mov dword [rbx + WC_ERR], 1
    str w14, [x19, #20]
    return

// wj_emit_call_abs(rax=target_fn_addr): emits mov rax, imm64; call rax
// blr to a runtime helper, with the return address on the x28 stack
wj_emit_call_abs:
    mov w3, #16
    call wj_emit_imm
    .pushsection .rodata
    .balign 4
    .word .La64_1_end - .La64_1
.La64_1:
      adr x30, .+12
      str x30, [x28, #-8]!
      blr x16
.La64_1_end:
    .popsection
    adrp x1, .La64_1
    add x1, x1, :lo12:.La64_1
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return

// wj_emit_unary_helper(rax=helper_addr): mov rdi, [rsp]; call helper; mov [rsp], rax
wj_emit_unary_helper:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_2_end - .La64_2
.La64_2:
      ldr x0, [x28]
.La64_2_end:
    .popsection
    adrp x1, .La64_2
    add x1, x1, :lo12:.La64_2
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_3_end - .La64_3
.La64_3:
      str x8, [x28]
.La64_3_end:
    .popsection
    adrp x1, .La64_3
    add x1, x1, :lo12:.La64_3
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return
// mov rdi, [rsp] = 48 8B 3C 24
// mov [rsp], rax = 48 89 04 24

// wj_emit_unary_trap_helper(rax=helper_addr): mov rdi, [rsp]; call helper; test edx, edx; jnz trap; mov [rsp], rax
wj_emit_unary_trap_helper:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_4_end - .La64_4
.La64_4:
      ldr x0, [x28]
.La64_4_end:
    .popsection
    adrp x1, .La64_4
    add x1, x1, :lo12:.La64_4
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_5_end - .La64_5
.La64_5:
      cbz w2, .+8
.La64_5_end:
    .popsection
    adrp x1, .La64_5
    add x1, x1, :lo12:.La64_5
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_6_end - .La64_6
.La64_6:
      str x8, [x28]
.La64_6_end:
    .popsection
    adrp x1, .La64_6
    add x1, x1, :lo12:.La64_6
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return
// test edx, edx; jnz trap = 85 D2 0F 85 <rel32>

// wj_emit_bin_helper(rax=helper_addr): pop rsi; mov rdi, [rsp]; call helper; mov [rsp], rax
wj_emit_bin_helper:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_7_end - .La64_7
.La64_7:
      ldr x1, [x28], #8
      ldr x0, [x28]
.La64_7_end:
    .popsection
    adrp x1, .La64_7
    add x1, x1, :lo12:.La64_7
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_8_end - .La64_8
.La64_8:
      str x8, [x28]
.La64_8_end:
    .popsection
    adrp x1, .La64_8
    add x1, x1, :lo12:.La64_8
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return

// wj_emit_bin_trap_helper(rax=helper_addr): pop rsi; mov rdi, [rsp]; call helper; test edx, edx; jnz trap; mov [rsp], rax
wj_emit_bin_trap_helper:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_9_end - .La64_9
.La64_9:
      ldr x1, [x28], #8
      ldr x0, [x28]
.La64_9_end:
    .popsection
    adrp x1, .La64_9
    add x1, x1, :lo12:.La64_9
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_10_end - .La64_10
.La64_10:
      cbz w2, .+8
.La64_10_end:
    .popsection
    adrp x1, .La64_10
    add x1, x1, :lo12:.La64_10
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_11_end - .La64_11
.La64_11:
      str x8, [x28]
.La64_11_end:
    .popsection
    adrp x1, .La64_11
    add x1, x1, :lo12:.La64_11
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return

wj_emit_add_rsp:
    movz w3, #0x39c    // add x28, x28, #0
    movk w3, #0x9100, lsl #16
    b wj_emit_spadj

wj_emit_local_get:
    call wj_local_ofs
    movz w3, #0x308    // ldr x8, [x24, #0]
    movk w3, #0xf940, lsl #16
    call wj_emit_ldst
    .pushsection .rodata
    .balign 4
    .word .La64_12_end - .La64_12
.La64_12:
      str x8, [x28, #-8]!
.La64_12_end:
    .popsection
    adrp x1, .La64_12
    add x1, x1, :lo12:.La64_12
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return

wj_emit_local_set:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_13_end - .La64_13
.La64_13:
      ldr x8, [x28], #8
.La64_13_end:
    .popsection
    adrp x1, .La64_13
    add x1, x1, :lo12:.La64_13
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    call wj_local_ofs
    movz w3, #0x308    // str x8, [x24, #0]
    movk w3, #0xf900, lsl #16
    b wj_emit_ldst

wj_emit_local_tee:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_14_end - .La64_14
.La64_14:
      ldr x8, [x28]
.La64_14_end:
    .popsection
    adrp x1, .La64_14
    add x1, x1, :lo12:.La64_14
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    call wj_local_ofs
    movz w3, #0x308    // str x8, [x24, #0]
    movk w3, #0xf900, lsl #16
    b wj_emit_ldst

// al = x86 setcc opcode byte
wj_emit_i32_cmp:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_15_end - .La64_15
.La64_15:
      ldr x3, [x28], #8
      ldr w2, [x28]
      cmp w2, w3
.La64_15_end:
    .popsection
    adrp x1, .La64_15
    add x1, x1, :lo12:.La64_15
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    adrp x3, wj_cset_inv
    add x3, x3, :lo12:wj_cset_inv
    and w8, w8, #0xf
    ldrb w8, [x3, x8]
    lsl w8, w8, #12
    movz w13, #0x7e8    // cset x8, <condition>
    movk w13, #0x9a9f, lsl #16
    orr w8, w8, w13
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_16_end - .La64_16
.La64_16:
      str x8, [x28]
.La64_16_end:
    .popsection
    adrp x1, .La64_16
    add x1, x1, :lo12:.La64_16
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return

// al = x86 setcc opcode byte
wj_emit_i64_cmp:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_17_end - .La64_17
.La64_17:
      ldr x3, [x28], #8
      ldr x2, [x28]
      cmp x2, x3
.La64_17_end:
    .popsection
    adrp x1, .La64_17
    add x1, x1, :lo12:.La64_17
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    adrp x3, wj_cset_inv
    add x3, x3, :lo12:wj_cset_inv
    and w8, w8, #0xf
    ldrb w8, [x3, x8]
    lsl w8, w8, #12
    movz w13, #0x7e8    // cset x8, <condition>
    movk w13, #0x9a9f, lsl #16
    orr w8, w8, w13
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_18_end - .La64_18
.La64_18:
      str x8, [x28]
.La64_18_end:
    .popsection
    adrp x1, .La64_18
    add x1, x1, :lo12:.La64_18
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return

// al = SSE opcode byte: 58 add, 59 mul, 5C sub, 5E div
wj_emit_f32_bin:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_19_end - .La64_19
.La64_19:
      ldr s1, [x28], #8
      ldr s0, [x28]
.La64_19_end:
    .popsection
    adrp x1, .La64_19
    add x1, x1, :lo12:.La64_19
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    movz w3, #0x2800    // fadd s0, s0, s1
    movk w3, #0x1e21, lsl #16
    and w14, w8, #0xff
    cmp w14, #88
    b.eq wj_emit_f32_bin.op
    movz w3, #0x800    // fmul
    movk w3, #0x1e21, lsl #16
    and w14, w8, #0xff
    cmp w14, #89
    b.eq wj_emit_f32_bin.op
    movz w3, #0x3800    // fsub
    movk w3, #0x1e21, lsl #16
    and w14, w8, #0xff
    cmp w14, #92
    b.eq wj_emit_f32_bin.op
    movz w3, #0x1800    // fdiv
    movk w3, #0x1e21, lsl #16
wj_emit_f32_bin.op:
    mov w8, w3
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_20_end - .La64_20
.La64_20:
      str d0, [x28]
.La64_20_end:
    .popsection
    adrp x1, .La64_20
    add x1, x1, :lo12:.La64_20
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return

// al = SSE opcode byte: 58 add, 59 mul, 5C sub, 5E div
wj_emit_f64_bin:
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_21_end - .La64_21
.La64_21:
      ldr d1, [x28], #8
      ldr d0, [x28]
.La64_21_end:
    .popsection
    adrp x1, .La64_21
    add x1, x1, :lo12:.La64_21
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    movz w3, #0x2800    // fadd d0, d0, d1
    movk w3, #0x1e61, lsl #16
    and w14, w8, #0xff
    cmp w14, #88
    b.eq wj_emit_f64_bin.op
    movz w3, #0x800    // fmul
    movk w3, #0x1e61, lsl #16
    and w14, w8, #0xff
    cmp w14, #89
    b.eq wj_emit_f64_bin.op
    movz w3, #0x3800    // fsub
    movk w3, #0x1e61, lsl #16
    and w14, w8, #0xff
    cmp w14, #92
    b.eq wj_emit_f64_bin.op
    movz w3, #0x1800    // fdiv
    movk w3, #0x1e61, lsl #16
wj_emit_f64_bin.op:
    mov w8, w3
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_22_end - .La64_22
.La64_22:
      str d0, [x28]
.La64_22_end:
    .popsection
    adrp x1, .La64_22
    add x1, x1, :lo12:.La64_22
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    return

// address in w8 (zero-extended); eax = static offset, cl = access size
wj_emit_mem_bounds:
    str x3, [x28, #-8]!
    cbz w8, wj_emit_mem_bounds.no_off
    cmp w8, #4096
    b.hs wj_emit_mem_bounds.big_off
    lsl w8, w8, #10
    movz w13, #0x108    // add x8, x8, #offset
    movk w13, #0x9100, lsl #16
    orr w8, w8, w13
    call wj_emit4
    b wj_emit_mem_bounds.no_off
wj_emit_mem_bounds.big_off:
    mov w3, #3
    call wj_emit_imm
    .pushsection .rodata
    .balign 4
    .word .La64_23_end - .La64_23
.La64_23:
      add x8, x8, x3
.La64_23_end:
    .popsection
    adrp x1, .La64_23
    add x1, x1, :lo12:.La64_23
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_emit_mem_bounds.no_off:
    ldr x8, [x28], #8
    and w8, w8, #0xff
    lsl w8, w8, #10
    movz w13, #0x103    // add x3, x8, #size
    movk w13, #0x9100, lsl #16
    orr w8, w8, w13
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_24_end - .La64_24
.La64_24:
      cmp x3, x22
      b.ls .+8
.La64_24_end:
    .popsection
    adrp x1, .La64_24
    add x1, x1, :lo12:.La64_24
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    b wj_emit4

// ============================================================================
// Internal: wj_emit_import_trampoline(rbx=CompilerCtx*, edi=func_idx) -> eax (1=ok)
// Emits a native x86-64 trampoline for imported function `func_idx` so JIT code
// calls WASI / DOOM host imports at full native speed without interpreter fallback!
// ============================================================================
wj_emit_import_trampoline:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!

    ldr x23, [x19]    // mov r14, [rbx + WC_MOD]
    mov w24, w0    // func_idx (== imp_idx for function imports)

// Align to 16 bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    add w8, w8, #15
    and w8, w8, #0xfffffff0
    cmp w8, #16711680    // cmp eax, WJIT_CODE_LIMIT
    b.hs wj_emit_import_trampoline.fail
    ldr x2, [x19, #8]    // mov rdx, [rbx + WC_CODE]
    ldr w3, [x19, #16]    // mov ecx, [rbx + WC_LEN]
wj_emit_import_trampoline.pad:
    cmp w3, w8
    b.hs wj_emit_import_trampoline.pad_ok
    movz w14, #0x201f    // mov dword [rdx + rcx], A64_NOP
    movk w14, #0xd503, lsl #16
    str w14, [x2, x3]
    add w3, w3, #4
    b wj_emit_import_trampoline.pad
wj_emit_import_trampoline.pad_ok:
    str w8, [x19, #16]    // mov [rbx + WC_LEN], eax
    mov w21, w8    // start_off

// param_cnt
    mov w8, w24
    lsl w8, w8, #5
    add x16, x23, x8    // mov ecx, [r14 + WI_FUNCS + rax + WF_TYPE_IDX]
    ldr w3, [x16, #8448]
    lsl w3, w3, #5
    add x16, x23, x3    // mov r13d, [r14 + WI_TYPES + rcx + WT_PARAM_CNT]
    ldr w22, [x16, #256]
    .pushsection .rodata
    .balign 4
    .word .La64_25_end - .La64_25
.La64_25:
      stp x24, x20, [x28, #-16]!
      mov x20, x28
.La64_25_end:
    .popsection
    adrp x1, .La64_25
    add x1, x1, :lo12:.La64_25
    ldr w3, [x1, #-4]
    call wj_emit_bytes

// push rbp; mov rbp, rsp

// Reserve stack space for args[param_cnt] (16-byte aligned, min 16 bytes)
    mov w8, w22
    lsl w8, w8, #3
    add w8, w8, #15
    and w8, w8, #0xfffffff0
    cbnz w8, wj_emit_import_trampoline.sub_ok
    mov w8, #16
wj_emit_import_trampoline.sub_ok:
    movz w3, #0x39c    // sub x28, x28, #0
    movk w3, #0xd100, lsl #16
    call wj_emit_spadj

// Copy params from [rbp + 16 + 8*(param_cnt - 1 - i)] -> [rsp + i*8]
    mov w3, #0
wj_emit_import_trampoline.cp_p:
    cmp w3, w22
    b.hs wj_emit_import_trampoline.call_rt
    str x3, [x28, #-8]!
    mov w8, w22
    sub w8, w8, #1
    sub w8, w8, w3
    lsl w8, w8, #3
    add w8, w8, #24
    movz w3, #0x288    // ldr x8, [x20, #0]
    movk w3, #0xf940, lsl #16
    call wj_emit_ldst
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    mov w8, w3
    lsl w8, w8, #3
    movz w3, #0x388    // str x8, [x28, #0]
    movk w3, #0xf900, lsl #16
    call wj_emit_ldst
// mov [rsp + disp32], rax = 48 89 84 24 <disp32>
    ldr x3, [x28], #8
    add w3, w3, #1
    b wj_emit_import_trampoline.cp_p

wj_emit_import_trampoline.call_rt:
    .pushsection .rodata
    .balign 4
    .word .La64_26_end - .La64_26
.La64_26:
      mov x0, x23
.La64_26_end:
    .popsection
    adrp x1, .La64_26
    add x1, x1, :lo12:.La64_26
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    mov w8, w24
    mov w3, #1
    call wj_emit_imm
    .pushsection .rodata
    .balign 4
    .word .La64_27_end - .La64_27
.La64_27:
      mov x2, x28
.La64_27_end:
    .popsection
    adrp x1, .La64_27
    add x1, x1, :lo12:.La64_27
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    mov w8, w22
    mov w3, #3
    call wj_emit_imm
// mov rdi, r14 = 4C 89 F7
// mov esi, imp_idx = BE <imm32>
// mov rdx, rsp = 48 89 E2
// mov ecx, param_cnt = B9 <imm32>
// call wj_rt_import_call
    adrp x8, wj_rt_import_call
    add x8, x8, :lo12:wj_rt_import_call
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_28_end - .La64_28
.La64_28:
      mov x28, x20
      ldp x24, x20, [x28], #16
      ldr x30, [x28], #8
      ret
.La64_28_end:
    .popsection
    adrp x1, .La64_28
    add x1, x1, :lo12:.La64_28
    ldr w3, [x1, #-4]
    call wj_emit_bytes
// mov rsp, rbp; pop rbp; ret = 48 89 EC 5D C3

    // cmp dword [rbx + WC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, wj_emit_import_trampoline.fail

// Record WJF entry for imported func
    mov w8, w24
    lsl w8, w8, #5
    add x2, x23, x8    // lea rdx, [r14 + WI_JIT_FUNCS + rax]
    add x2, x2, #151552
    add x2, x2, #256
    ldr x3, [x19, #8]    // mov rcx, [rbx + WC_CODE]
    add x4, x3, x21
    str x4, [x2]    // mov [rdx + WJF_ENTRY_PTR], r8
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    sub w8, w8, w21
    str w8, [x2, #8]    // mov [rdx + WJF_CODE_SIZE], eax
    mov w14, #1    // mov dword [rdx + WJF_FLAGS], 1
    str w14, [x2, #12]
    mov w8, #1
    b wj_emit_import_trampoline.ret
wj_emit_import_trampoline.fail:
    mov w8, #0
wj_emit_import_trampoline.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// Internal: wj_compile_func(rbx=CompilerCtx*, edi=func_idx) -> eax (1=ok, 0=fail)
// ============================================================================
wj_compile_func:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    str x20, [x28, #-8]!

    ldr x23, [x19]    // mov r14, [rbx + WC_MOD]
    str w0, [x19, #36]    // mov [rbx + WC_FN_IDX], edi
    str wzr, [x19, #20]    // mov dword [rbx + WC_ERR], 0
    str wzr, [x19, #24]    // mov dword [rbx + WC_SP_DEPTH], 0
    str wzr, [x19, #28]    // mov dword [rbx + WC_CSP], 0
    str wzr, [x19, #32]    // mov dword [rbx + WC_UNREACH], 0
    str wzr, [x19, #52]    // mov dword [rbx + WC_RET_CNT], 0
    str wzr, [x19, #56]    // mov dword [rbx + WC_TRAP_CNT], 0

    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    add w8, w8, #15
    and w8, w8, #0xfffffff0
    cmp w8, #16711680    // cmp eax, WJIT_CODE_LIMIT
    b.hs wj_compile_func.fail
    ldr x2, [x19, #8]    // mov rdx, [rbx + WC_CODE]
    ldr w3, [x19, #16]    // mov ecx, [rbx + WC_LEN]
wj_compile_func.pad_l:
    cmp w3, w8
    b.hs wj_compile_func.pad_done
    movz w14, #0x201f    // mov dword [rdx + rcx], A64_NOP
    movk w14, #0xd503, lsl #16
    str w14, [x2, x3]
    add w3, w3, #4
    b wj_compile_func.pad_l
wj_compile_func.pad_done:
    str w8, [x19, #16]    // mov [rbx + WC_LEN], eax
    str w8, [x19, #68]    // mov [rbx + WC_FN_START_OFF], eax
    ldr w8, [x19, #60]    // mov eax, [rbx + WC_CALL_CNT]
    str w8, [x19, #64]    // mov [rbx + WC_FN_CALL_START], eax

    mov w8, w0
    lsl w8, w8, #5
    add x24, x23, x8    // lea r15, [r14 + WI_FUNCS + rax]
    add x24, x24, #8192
    add x24, x24, #256
    ldr w3, [x24]    // mov ecx, [r15 + WF_TYPE_IDX]
    lsl w3, w3, #5
    add x20, x23, x3    // lea rbp, [r14 + WI_TYPES + rcx]
    add x20, x20, #256

    ldr w8, [x24, #24]    // mov eax, [r15 + WF_TOTAL_LOCALS]
    cmp w8, #1024
    b.hi wj_compile_func.fail
    str w8, [x19, #44]    // mov [rbx + WC_FN_TOTAL_LOC], eax
    ldr w8, [x20]    // mov eax, [rbp + WT_PARAM_CNT]
    str w8, [x19, #48]    // mov [rbx + WC_FN_PARAM_CNT], eax
    ldr w8, [x24, #28]    // mov eax, [r15 + WF_RES_ARITY]
    cmp w8, #1
    b.hi wj_compile_func.fail    // multi-value funcs handled by interpreter fallback cleanly
    str w8, [x19, #40]    // mov [rbx + WC_FN_RES_ARITY], eax
    .pushsection .rodata
    .balign 4
    .word .La64_29_end - .La64_29
.La64_29:
      stp x24, x20, [x28, #-16]!
      mov x20, x28
.La64_29_end:
    .popsection
    adrp x1, .La64_29
    add x1, x1, :lo12:.La64_29
    ldr w3, [x1, #-4]
    call wj_emit_bytes

// Function Prologue

    ldr w8, [x19, #44]    // mov eax, [rbx + WC_FN_TOTAL_LOC]
    lsl w8, w8, #3
    add w8, w8, #15
    and w8, w8, #0xfffffff0
    cbz w8, wj_compile_func.no_sub_rsp
    movz w3, #0x39c    // sub x28, x28, #0
    movk w3, #0xd100, lsl #16
    call wj_emit_spadj
    .pushsection .rodata
    .balign 4
    .word .La64_30_end - .La64_30
.La64_30:
      mov x24, x28
.La64_30_end:
    .popsection
    adrp x1, .La64_30
    add x1, x1, :lo12:.La64_30
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.no_sub_rsp:

// Copy params
    mov w21, #0
    ldr w22, [x19, #48]    // mov r13d, [rbx + WC_FN_PARAM_CNT]
wj_compile_func.cp_param:
    cmp w21, w22
    b.hs wj_compile_func.zero_extra
    mov w8, w22
    sub w8, w8, #1
    sub w8, w8, w21
    lsl w8, w8, #3
    add w8, w8, #24
    movz w3, #0x288    // ldr x8, [x20, #0]
    movk w3, #0xf940, lsl #16
    call wj_emit_ldst
    mov w8, w21
    call wj_local_ofs
    movz w3, #0x308    // str x8, [x24, #0]
    movk w3, #0xf900, lsl #16
    call wj_emit_ldst
    add w21, w21, #1
    b wj_compile_func.cp_param

wj_compile_func.zero_extra:
    ldr w22, [x19, #44]    // mov r13d, [rbx + WC_FN_TOTAL_LOC]
    cmp w21, w22
    b.hs wj_compile_func.push_fn_ctrl
// locals are cleared from xzr
wj_compile_func.z_loop:
    cmp w21, w22
    b.hs wj_compile_func.push_fn_ctrl
    mov w8, w21
    call wj_local_ofs
    movz w3, #0x31f    // str xzr, [x24, #0]
    movk w3, #0xf900, lsl #16
    call wj_emit_ldst
    add w21, w21, #1
    b wj_compile_func.z_loop

wj_compile_func.push_fn_ctrl:
    add x0, x19, #143360    // lea rdi, [rbx + WC_CSTACK]
    add x0, x0, #72
    mov w1, #40    // zero header fields of frame 0
    call mem_zero
    add x16, x19, #143360    // mov dword [rbx + WC_CSTACK + WCF_KIND], 0
    str wzr, [x16, #72]
    ldr w8, [x19, #40]    // mov eax, [rbx + WC_FN_RES_ARITY]
    add x16, x19, #143360    // mov [rbx + WC_CSTACK + WCF_RES_ARITY], eax
    str w8, [x16, #76]
    add x16, x19, #143360    // mov dword [rbx + WC_CSTACK + WCF_ENTRY_SP], 0
    str wzr, [x16, #80]
    mov w14, #1    // mov dword [rbx + WC_CSP], 1
    str w14, [x19, #28]

    ldr x21, [x24, #8]    // mov r12, [r15 + WF_CODE_PTR]
    ldr x22, [x24, #16]    // mov r13, [r15 + WF_CODE_END]

wj_compile_func.bc_loop:
    // cmp dword [rbx + WC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, wj_compile_func.fail
    // cmp dword [rbx + WC_CSP], 0
    ldr w14, [x19, #28]
    cbz w14, wj_compile_func.fn_done
    cmp x21, x22
    b.hs wj_compile_func.fail

    ldrb w8, [x21]
    add x21, x21, #1

// Strict compile-time operand stack bounds validation (prevents x86-64 RSP underflow/overflow!)
    // cmp dword [rbx + WC_UNREACH], 0
    ldr w14, [x19, #32]
    cbnz w14, wj_compile_func.bc_sp_ok
    ldr w2, [x19, #24]    // mov edx, [rbx + WC_SP_DEPTH]
    cmp w2, #0
    b.mi wj_compile_func.fail
    cmp w2, #512
    b.hi wj_compile_func.fail
// Compute stack depth relative to current enclosing control block
    ldr w3, [x19, #28]    // mov ecx, [rbx + WC_CSP]
    sub w3, w3, #1
    mov x13, #4136    // imul rcx, WCF_SIZE
    mul x3, x3, x13
    add x16, x19, x3    // sub edx, [rbx + WC_CSTACK + rcx + WCF_ENTRY_SP]
    add x16, x16, #143360
    ldr w15, [x16, #80]
    subs w2, w2, w15
    b.mi wj_compile_func.fail
    adrp x3, wj_op_min_sp
    add x3, x3, :lo12:wj_op_min_sp
    ldrb w3, [x3, x8]
    cmp w2, w3
    b.lt wj_compile_func.fail
wj_compile_func.bc_sp_ok:

    and w14, w8, #0xff
    cmp w14, #2
    b.eq wj_compile_func.op_block
    and w14, w8, #0xff
    cmp w14, #3
    b.eq wj_compile_func.op_loop
    and w14, w8, #0xff
    cmp w14, #4
    b.eq wj_compile_func.op_if
    and w14, w8, #0xff
    cmp w14, #5
    b.eq wj_compile_func.op_else
    and w14, w8, #0xff
    cmp w14, #11
    b.eq wj_compile_func.op_end

    // cmp dword [rbx + WC_UNREACH], 0
    ldr w14, [x19, #32]
    cbnz w14, wj_compile_func.skip_unreach

    and w14, w8, #0xff
    cbz w14, wj_compile_func.op_unreachable
    and w14, w8, #0xff
    cmp w14, #1
    b.eq wj_compile_func.bc_loop
    and w14, w8, #0xff
    cmp w14, #12
    b.eq wj_compile_func.op_br
    and w14, w8, #0xff
    cmp w14, #13
    b.eq wj_compile_func.op_br_if
    and w14, w8, #0xff
    cmp w14, #14
    b.eq wj_compile_func.op_br_table
    and w14, w8, #0xff
    cmp w14, #15
    b.eq wj_compile_func.op_return
    and w14, w8, #0xff
    cmp w14, #16
    b.eq wj_compile_func.op_call
    and w14, w8, #0xff
    cmp w14, #17
    b.eq wj_compile_func.op_call_indirect
    and w14, w8, #0xff
    cmp w14, #26
    b.eq wj_compile_func.op_drop
    and w14, w8, #0xff
    cmp w14, #27
    b.eq wj_compile_func.op_select
    and w14, w8, #0xff
    cmp w14, #28
    b.eq wj_compile_func.op_select_t

    and w14, w8, #0xff
    cmp w14, #32
    b.eq wj_compile_func.op_local_get
    and w14, w8, #0xff
    cmp w14, #33
    b.eq wj_compile_func.op_local_set
    and w14, w8, #0xff
    cmp w14, #34
    b.eq wj_compile_func.op_local_tee
    and w14, w8, #0xff
    cmp w14, #35
    b.eq wj_compile_func.op_global_get
    and w14, w8, #0xff
    cmp w14, #36
    b.eq wj_compile_func.op_global_set

// Memory loads/stores (0x28..0x40)
    and w14, w8, #0xff
    cmp w14, #40
    b.eq wj_compile_func.op_i32_load
    and w14, w8, #0xff
    cmp w14, #41
    b.eq wj_compile_func.op_i64_load
    and w14, w8, #0xff
    cmp w14, #42
    b.eq wj_compile_func.op_i32_load
    and w14, w8, #0xff
    cmp w14, #43
    b.eq wj_compile_func.op_i64_load
    and w14, w8, #0xff
    cmp w14, #44
    b.eq wj_compile_func.op_i32_load8_s
    and w14, w8, #0xff
    cmp w14, #45
    b.eq wj_compile_func.op_i32_load8_u
    and w14, w8, #0xff
    cmp w14, #46
    b.eq wj_compile_func.op_i32_load16_s
    and w14, w8, #0xff
    cmp w14, #47
    b.eq wj_compile_func.op_i32_load16_u
    and w14, w8, #0xff
    cmp w14, #48
    b.eq wj_compile_func.op_i64_load8_s
    and w14, w8, #0xff
    cmp w14, #49
    b.eq wj_compile_func.op_i32_load8_u
    and w14, w8, #0xff
    cmp w14, #50
    b.eq wj_compile_func.op_i64_load16_s
    and w14, w8, #0xff
    cmp w14, #51
    b.eq wj_compile_func.op_i32_load16_u
    and w14, w8, #0xff
    cmp w14, #52
    b.eq wj_compile_func.op_i64_load32_s
    and w14, w8, #0xff
    cmp w14, #53
    b.eq wj_compile_func.op_i32_load
    and w14, w8, #0xff
    cmp w14, #54
    b.eq wj_compile_func.op_i32_store
    and w14, w8, #0xff
    cmp w14, #55
    b.eq wj_compile_func.op_i64_store
    and w14, w8, #0xff
    cmp w14, #56
    b.eq wj_compile_func.op_i32_store
    and w14, w8, #0xff
    cmp w14, #57
    b.eq wj_compile_func.op_i64_store
    and w14, w8, #0xff
    cmp w14, #58
    b.eq wj_compile_func.op_i32_store8
    and w14, w8, #0xff
    cmp w14, #59
    b.eq wj_compile_func.op_i32_store16
    and w14, w8, #0xff
    cmp w14, #60
    b.eq wj_compile_func.op_i32_store8
    and w14, w8, #0xff
    cmp w14, #61
    b.eq wj_compile_func.op_i32_store16
    and w14, w8, #0xff
    cmp w14, #62
    b.eq wj_compile_func.op_i32_store
    and w14, w8, #0xff
    cmp w14, #63
    b.eq wj_compile_func.op_mem_size
    and w14, w8, #0xff
    cmp w14, #64
    b.eq wj_compile_func.op_mem_grow

// Constants
    and w14, w8, #0xff
    cmp w14, #65
    b.eq wj_compile_func.op_i32_const
    and w14, w8, #0xff
    cmp w14, #66
    b.eq wj_compile_func.op_i64_const
    and w14, w8, #0xff
    cmp w14, #67
    b.eq wj_compile_func.op_f32_const
    and w14, w8, #0xff
    cmp w14, #68
    b.eq wj_compile_func.op_f64_const

// Comparisons
    and w14, w8, #0xff
    cmp w14, #69
    b.eq wj_compile_func.op_i32_eqz
    and w14, w8, #0xff
    cmp w14, #70
    b.lo wj_compile_func.fail
    and w14, w8, #0xff
    cmp w14, #79
    b.ls wj_compile_func.op_i32_cmp_range

    and w14, w8, #0xff
    cmp w14, #80
    b.eq wj_compile_func.op_i64_eqz
    and w14, w8, #0xff
    cmp w14, #81
    b.lo wj_compile_func.fail
    and w14, w8, #0xff
    cmp w14, #90
    b.ls wj_compile_func.op_i64_cmp_range

    and w14, w8, #0xff
    cmp w14, #91
    b.eq wj_compile_func.op_f32_eq
    and w14, w8, #0xff
    cmp w14, #92
    b.eq wj_compile_func.op_f32_ne
    and w14, w8, #0xff
    cmp w14, #93
    b.eq wj_compile_func.op_f32_lt
    and w14, w8, #0xff
    cmp w14, #94
    b.eq wj_compile_func.op_f32_gt
    and w14, w8, #0xff
    cmp w14, #95
    b.eq wj_compile_func.op_f32_le
    and w14, w8, #0xff
    cmp w14, #96
    b.eq wj_compile_func.op_f32_ge

    and w14, w8, #0xff
    cmp w14, #97
    b.eq wj_compile_func.op_f64_eq
    and w14, w8, #0xff
    cmp w14, #98
    b.eq wj_compile_func.op_f64_ne
    and w14, w8, #0xff
    cmp w14, #99
    b.eq wj_compile_func.op_f64_lt
    and w14, w8, #0xff
    cmp w14, #100
    b.eq wj_compile_func.op_f64_gt
    and w14, w8, #0xff
    cmp w14, #101
    b.eq wj_compile_func.op_f64_le
    and w14, w8, #0xff
    cmp w14, #102
    b.eq wj_compile_func.op_f64_ge

// i32 arithmetic (0x67..0x78)
    and w14, w8, #0xff
    cmp w14, #103
    b.eq wj_compile_func.op_i32_clz
    and w14, w8, #0xff
    cmp w14, #104
    b.eq wj_compile_func.op_i32_ctz
    and w14, w8, #0xff
    cmp w14, #105
    b.eq wj_compile_func.op_i32_popcnt
    and w14, w8, #0xff
    cmp w14, #106
    b.eq wj_compile_func.op_i32_add
    and w14, w8, #0xff
    cmp w14, #107
    b.eq wj_compile_func.op_i32_sub
    and w14, w8, #0xff
    cmp w14, #108
    b.eq wj_compile_func.op_i32_mul
    and w14, w8, #0xff
    cmp w14, #109
    b.eq wj_compile_func.op_i32_div_s
    and w14, w8, #0xff
    cmp w14, #110
    b.eq wj_compile_func.op_i32_div_u
    and w14, w8, #0xff
    cmp w14, #111
    b.eq wj_compile_func.op_i32_rem_s
    and w14, w8, #0xff
    cmp w14, #112
    b.eq wj_compile_func.op_i32_rem_u
    and w14, w8, #0xff
    cmp w14, #113
    b.eq wj_compile_func.op_i32_and
    and w14, w8, #0xff
    cmp w14, #114
    b.eq wj_compile_func.op_i32_or
    and w14, w8, #0xff
    cmp w14, #115
    b.eq wj_compile_func.op_i32_xor
    and w14, w8, #0xff
    cmp w14, #116
    b.eq wj_compile_func.op_i32_shl
    and w14, w8, #0xff
    cmp w14, #117
    b.eq wj_compile_func.op_i32_shr_s
    and w14, w8, #0xff
    cmp w14, #118
    b.eq wj_compile_func.op_i32_shr_u
    and w14, w8, #0xff
    cmp w14, #119
    b.eq wj_compile_func.op_i32_rotl
    and w14, w8, #0xff
    cmp w14, #120
    b.eq wj_compile_func.op_i32_rotr

// i64 arithmetic (0x79..0x8A)
    and w14, w8, #0xff
    cmp w14, #121
    b.eq wj_compile_func.op_i64_clz
    and w14, w8, #0xff
    cmp w14, #122
    b.eq wj_compile_func.op_i64_ctz
    and w14, w8, #0xff
    cmp w14, #123
    b.eq wj_compile_func.op_i64_popcnt
    and w14, w8, #0xff
    cmp w14, #124
    b.eq wj_compile_func.op_i64_add
    and w14, w8, #0xff
    cmp w14, #125
    b.eq wj_compile_func.op_i64_sub
    and w14, w8, #0xff
    cmp w14, #126
    b.eq wj_compile_func.op_i64_mul
    and w14, w8, #0xff
    cmp w14, #127
    b.eq wj_compile_func.op_i64_div_s
    and w14, w8, #0xff
    cmp w14, #128
    b.eq wj_compile_func.op_i64_div_u
    and w14, w8, #0xff
    cmp w14, #129
    b.eq wj_compile_func.op_i64_rem_s
    and w14, w8, #0xff
    cmp w14, #130
    b.eq wj_compile_func.op_i64_rem_u
    and w14, w8, #0xff
    cmp w14, #131
    b.eq wj_compile_func.op_i64_and
    and w14, w8, #0xff
    cmp w14, #132
    b.eq wj_compile_func.op_i64_or
    and w14, w8, #0xff
    cmp w14, #133
    b.eq wj_compile_func.op_i64_xor
    and w14, w8, #0xff
    cmp w14, #134
    b.eq wj_compile_func.op_i64_shl
    and w14, w8, #0xff
    cmp w14, #135
    b.eq wj_compile_func.op_i64_shr_s
    and w14, w8, #0xff
    cmp w14, #136
    b.eq wj_compile_func.op_i64_shr_u
    and w14, w8, #0xff
    cmp w14, #137
    b.eq wj_compile_func.op_i64_rotl
    and w14, w8, #0xff
    cmp w14, #138
    b.eq wj_compile_func.op_i64_rotr

// f32 ops (0x8B..0x98)
    and w14, w8, #0xff
    cmp w14, #139
    b.eq wj_compile_func.op_f32_abs
    and w14, w8, #0xff
    cmp w14, #140
    b.eq wj_compile_func.op_f32_neg
    and w14, w8, #0xff
    cmp w14, #141
    b.eq wj_compile_func.op_f32_ceil
    and w14, w8, #0xff
    cmp w14, #142
    b.eq wj_compile_func.op_f32_floor
    and w14, w8, #0xff
    cmp w14, #143
    b.eq wj_compile_func.op_f32_trunc
    and w14, w8, #0xff
    cmp w14, #144
    b.eq wj_compile_func.op_f32_nearest
    and w14, w8, #0xff
    cmp w14, #145
    b.eq wj_compile_func.op_f32_sqrt
    and w14, w8, #0xff
    cmp w14, #146
    b.eq wj_compile_func.op_f32_add
    and w14, w8, #0xff
    cmp w14, #147
    b.eq wj_compile_func.op_f32_sub
    and w14, w8, #0xff
    cmp w14, #148
    b.eq wj_compile_func.op_f32_mul
    and w14, w8, #0xff
    cmp w14, #149
    b.eq wj_compile_func.op_f32_div
    and w14, w8, #0xff
    cmp w14, #150
    b.eq wj_compile_func.op_f32_min
    and w14, w8, #0xff
    cmp w14, #151
    b.eq wj_compile_func.op_f32_max
    and w14, w8, #0xff
    cmp w14, #152
    b.eq wj_compile_func.op_f32_copysign

// f64 ops (0x99..0xA6)
    and w14, w8, #0xff
    cmp w14, #153
    b.eq wj_compile_func.op_f64_abs
    and w14, w8, #0xff
    cmp w14, #154
    b.eq wj_compile_func.op_f64_neg
    and w14, w8, #0xff
    cmp w14, #155
    b.eq wj_compile_func.op_f64_ceil
    and w14, w8, #0xff
    cmp w14, #156
    b.eq wj_compile_func.op_f64_floor
    and w14, w8, #0xff
    cmp w14, #157
    b.eq wj_compile_func.op_f64_trunc
    and w14, w8, #0xff
    cmp w14, #158
    b.eq wj_compile_func.op_f64_nearest
    and w14, w8, #0xff
    cmp w14, #159
    b.eq wj_compile_func.op_f64_sqrt
    and w14, w8, #0xff
    cmp w14, #160
    b.eq wj_compile_func.op_f64_add
    and w14, w8, #0xff
    cmp w14, #161
    b.eq wj_compile_func.op_f64_sub
    and w14, w8, #0xff
    cmp w14, #162
    b.eq wj_compile_func.op_f64_mul
    and w14, w8, #0xff
    cmp w14, #163
    b.eq wj_compile_func.op_f64_div
    and w14, w8, #0xff
    cmp w14, #164
    b.eq wj_compile_func.op_f64_min
    and w14, w8, #0xff
    cmp w14, #165
    b.eq wj_compile_func.op_f64_max
    and w14, w8, #0xff
    cmp w14, #166
    b.eq wj_compile_func.op_f64_copysign

// Conversions (0xA7..0xC4)
    and w14, w8, #0xff
    cmp w14, #167
    b.eq wj_compile_func.op_wrap32
    and w14, w8, #0xff
    cmp w14, #168
    b.eq wj_compile_func.op_trunc_f32_s32
    and w14, w8, #0xff
    cmp w14, #169
    b.eq wj_compile_func.op_trunc_f32_u32
    and w14, w8, #0xff
    cmp w14, #170
    b.eq wj_compile_func.op_trunc_s32
    and w14, w8, #0xff
    cmp w14, #171
    b.eq wj_compile_func.op_trunc_u32
    and w14, w8, #0xff
    cmp w14, #172
    b.eq wj_compile_func.op_sext32
    and w14, w8, #0xff
    cmp w14, #173
    b.eq wj_compile_func.op_wrap32
    and w14, w8, #0xff
    cmp w14, #174
    b.eq wj_compile_func.op_trunc_f32_s64
    and w14, w8, #0xff
    cmp w14, #175
    b.eq wj_compile_func.op_trunc_f32_u64
    and w14, w8, #0xff
    cmp w14, #176
    b.eq wj_compile_func.op_trunc_s64
    and w14, w8, #0xff
    cmp w14, #177
    b.eq wj_compile_func.op_trunc_u64
    and w14, w8, #0xff
    cmp w14, #178
    b.eq wj_compile_func.op_cvtsi32_f32
    and w14, w8, #0xff
    cmp w14, #179
    b.eq wj_compile_func.op_cvtu32_f32
    and w14, w8, #0xff
    cmp w14, #180
    b.eq wj_compile_func.op_cvtsi64_f32
    and w14, w8, #0xff
    cmp w14, #181
    b.eq wj_compile_func.op_cvtu64_f32
    and w14, w8, #0xff
    cmp w14, #182
    b.eq wj_compile_func.op_demote_f64
    and w14, w8, #0xff
    cmp w14, #183
    b.eq wj_compile_func.op_cvtsi32_f64
    and w14, w8, #0xff
    cmp w14, #184
    b.eq wj_compile_func.op_cvtu32_f64
    and w14, w8, #0xff
    cmp w14, #185
    b.eq wj_compile_func.op_cvtsi64_f64
    and w14, w8, #0xff
    cmp w14, #186
    b.eq wj_compile_func.op_cvtu64_f64
    and w14, w8, #0xff
    cmp w14, #187
    b.eq wj_compile_func.op_promote_f32
    and w14, w8, #0xff
    cmp w14, #188
    b.lo wj_compile_func.fail
    and w14, w8, #0xff
    cmp w14, #191
    b.ls wj_compile_func.bc_loop
    and w14, w8, #0xff
    cmp w14, #192
    b.eq wj_compile_func.op_i32_ext8_s
    and w14, w8, #0xff
    cmp w14, #193
    b.eq wj_compile_func.op_i32_ext16_s
    and w14, w8, #0xff
    cmp w14, #194
    b.eq wj_compile_func.op_i64_ext8_s
    and w14, w8, #0xff
    cmp w14, #195
    b.eq wj_compile_func.op_i64_ext16_s
    and w14, w8, #0xff
    cmp w14, #196
    b.eq wj_compile_func.op_sext32

// 0xFC prefix (saturating trunc + bulk memory)
    and w14, w8, #0xff
    cmp w14, #252
    b.eq wj_compile_func.op_fc_prefix

    b wj_compile_func.fail

// ---- Skip immediates while in unreachable code ----
wj_compile_func.skip_unreach:
    and w14, w8, #0xff
    cmp w14, #12
    b.eq wj_compile_func.su_u32
    and w14, w8, #0xff
    cmp w14, #13
    b.eq wj_compile_func.su_u32
    and w14, w8, #0xff
    cmp w14, #14
    b.eq wj_compile_func.su_br_table
    and w14, w8, #0xff
    cmp w14, #16
    b.eq wj_compile_func.su_u32
    and w14, w8, #0xff
    cmp w14, #17
    b.eq wj_compile_func.su_2u32
    and w14, w8, #0xff
    cmp w14, #28
    b.eq wj_compile_func.su_select_t
    and w14, w8, #0xff
    cmp w14, #32
    b.lo wj_compile_func.bc_loop
    and w14, w8, #0xff
    cmp w14, #36
    b.ls wj_compile_func.su_u32
    and w14, w8, #0xff
    cmp w14, #40
    b.lo wj_compile_func.bc_loop
    and w14, w8, #0xff
    cmp w14, #62
    b.ls wj_compile_func.su_2u32
    and w14, w8, #0xff
    cmp w14, #64
    b.ls wj_compile_func.su_1b
    and w14, w8, #0xff
    cmp w14, #65
    b.eq wj_compile_func.su_i32
    and w14, w8, #0xff
    cmp w14, #66
    b.eq wj_compile_func.su_i64
    and w14, w8, #0xff
    cmp w14, #67
    b.eq wj_compile_func.su_4b
    and w14, w8, #0xff
    cmp w14, #68
    b.eq wj_compile_func.su_8b
    and w14, w8, #0xff
    cmp w14, #252
    b.eq wj_compile_func.su_fc
    b wj_compile_func.bc_loop
wj_compile_func.su_fc:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    cmp w8, #8
    b.eq wj_compile_func.su_2u32
    cmp w8, #9
    b.eq wj_compile_func.su_u32
    cmp w8, #10
    b.eq wj_compile_func.su_2b
    cmp w8, #11
    b.eq wj_compile_func.su_1b
    b wj_compile_func.bc_loop
wj_compile_func.su_select_t:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    add x21, x2, x8
    b wj_compile_func.bc_loop
wj_compile_func.su_br_table:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    add x9, x8, #1
wj_compile_func.su_brt_l:
    cbz x9, wj_compile_func.bc_loop
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    sub x9, x9, #1
    b wj_compile_func.su_brt_l
wj_compile_func.su_1b:
    add x21, x21, #1
    b wj_compile_func.bc_loop
wj_compile_func.su_2b:
    add x21, x21, #2
    b wj_compile_func.bc_loop
wj_compile_func.su_4b:
    add x21, x21, #4
    b wj_compile_func.bc_loop
wj_compile_func.su_8b:
    add x21, x21, #8
    b wj_compile_func.bc_loop
wj_compile_func.su_u32:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    b wj_compile_func.bc_loop
wj_compile_func.su_2u32:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x0, x2
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    b wj_compile_func.bc_loop
wj_compile_func.su_i32:
    mov x0, x21
    mov x1, x22
    call wj_read_i32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    b wj_compile_func.bc_loop
wj_compile_func.su_i64:
    mov x0, x21
    mov x1, x22
    call wj_read_i64
    cbz x2, wj_compile_func.fail
    mov x21, x2
    b wj_compile_func.bc_loop

// ---- Structured Control Flow ----
wj_compile_func.parse_blocktype:
    cmp x21, x22
    b.hs wj_compile_func.pbt_err
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #64
    b.eq wj_compile_func.pbt_0
    and w14, w8, #0xff
    cmp w14, #124
    b.lo wj_compile_func.pbt_idx
    and w14, w8, #0xff
    cmp w14, #127
    b.ls wj_compile_func.pbt_1
wj_compile_func.pbt_idx:
    mov x0, x21
    mov x1, x22
    call wj_read_i32
    cbz x2, wj_compile_func.pbt_err
    mov x21, x2
    ldr w15, [x23, #60]    // cmp eax, [r14 + WI_TYPE_CNT]
    cmp w8, w15
    b.hs wj_compile_func.pbt_err
    lsl w8, w8, #5
    // cmp dword [r14 + WI_TYPES + rax + WT_PARAM_CNT], 0
    add x16, x23, x8
    ldr w14, [x16, #256]
    cbnz w14, wj_compile_func.pbt_err
    add x16, x23, x8    // mov r11d, [r14 + WI_TYPES + rax + WT_RES_CNT]
    ldr w10, [x16, #260]
    cmp w10, #1
    b.hi wj_compile_func.pbt_err
    return
wj_compile_func.pbt_0:
    add x21, x21, #1
    mov w10, #0
    return
wj_compile_func.pbt_1:
    add x21, x21, #1
    mov w10, #1
    return
wj_compile_func.pbt_err:
    mov w14, #1    // mov dword [rbx + WC_ERR], 1
    str w14, [x19, #20]
    mov w10, #0
    return

wj_compile_func.op_block:
    mov w9, #1
    b wj_compile_func.open_ctrl
wj_compile_func.op_loop:
    mov w9, #2
    b wj_compile_func.open_ctrl
wj_compile_func.op_if:
    mov w9, #3
wj_compile_func.open_ctrl:
    call wj_compile_func.parse_blocktype
    // cmp dword [rbx + WC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, wj_compile_func.fail
    ldr w8, [x19, #28]    // mov eax, [rbx + WC_CSP]
    cmp w8, #512    // cmp eax, WCF_MAX
    b.hs wj_compile_func.fail
    mov x13, #4136    // imul rcx, rax, WCF_SIZE
    mul x3, x8, x13
    add x20, x19, x3    // lea rbp, [rbx + WC_CSTACK + rcx]
    add x20, x20, #143360
    add x20, x20, #72
    stp x10, x9, [x28, #-16]!
    mov x0, x20
    mov w1, #40    // zero header + WCF_BR_CNT
    call mem_zero
    ldp x10, x9, [x28], #16

    str w9, [x20]    // mov [rbp + WCF_KIND], r10d
    str w10, [x20, #4]    // mov [rbp + WCF_RES_ARITY], r11d
    ldr w8, [x19, #32]    // mov eax, [rbx + WC_UNREACH]
    str w8, [x20, #28]    // mov [rbp + WCF_OUTER_UNREACH], eax

    cmp w9, #3
    b.ne wj_compile_func.oc_not_if
    // cmp dword [rbx + WC_UNREACH], 0
    ldr w14, [x19, #32]
    cbnz w14, wj_compile_func.oc_not_if
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    .pushsection .rodata
    .balign 4
    .word .La64_31_end - .La64_31
.La64_31:
      ldr x8, [x28], #8
      cbnz w8, .+8
.La64_31_end:
    .popsection
    adrp x1, .La64_31
    add x1, x1, :lo12:.La64_31
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    str w8, [x20, #16]    // mov [rbp + WCF_ELSE_PATCH], eax
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
wj_compile_func.oc_not_if:
    ldr w8, [x19, #24]    // mov eax, [rbx + WC_SP_DEPTH]
    str w8, [x20, #8]    // mov [rbp + WCF_ENTRY_SP], eax
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    str w8, [x20, #12]    // mov [rbp + WCF_START_OFF], eax
    ldr w14, [x19, #28]    // inc dword [rbx + WC_CSP]
    add w14, w14, #1
    str w14, [x19, #28]
    b wj_compile_func.bc_loop

wj_compile_func.op_else:
    ldr w8, [x19, #28]    // mov eax, [rbx + WC_CSP]
    cbz w8, wj_compile_func.fail
    sub w8, w8, #1
    mov x13, #4136    // imul rcx, rax, WCF_SIZE
    mul x3, x8, x13
    add x20, x19, x3    // lea rbp, [rbx + WC_CSTACK + rcx]
    add x20, x20, #143360
    add x20, x20, #72
    ldr w14, [x20]    // cmp dword [rbp + WCF_KIND], 3
    cmp w14, #3
    b.ne wj_compile_func.fail
    // cmp dword [rbp + WCF_HAS_ELSE], 0
    ldr w14, [x20, #24]
    cbnz w14, wj_compile_func.fail
    mov w14, #1    // mov dword [rbp + WCF_HAS_ELSE], 1
    str w14, [x20, #24]

    // cmp dword [rbp + WCF_OUTER_UNREACH], 0
    ldr w14, [x20, #28]
    cbnz w14, wj_compile_func.bc_loop

    // cmp dword [rbx + WC_UNREACH], 0
    ldr w14, [x19, #32]
    cbnz w14, wj_compile_func.else_no_jmp
// Verify then-branch left exact expected result count on operand stack
    ldr w8, [x20, #8]    // mov eax, [rbp + WCF_ENTRY_SP]
    ldr w15, [x20, #4]    // add eax, [rbp + WCF_RES_ARITY]
    add w8, w8, w15
    ldr w14, [x19, #24]    // cmp [rbx + WC_SP_DEPTH], eax
    cmp w14, w8
    b.ne wj_compile_func.fail
// the b is emitted with its target below
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    str w8, [x20, #20]    // mov [rbp + WCF_END_PATCH], eax
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    b wj_compile_func.else_patch
wj_compile_func.else_no_jmp:
    mov w14, #-1    // mov dword [rbp + WCF_END_PATCH], -1
    str w14, [x20, #20]
wj_compile_func.else_patch:
    ldr w8, [x20, #16]    // mov eax, [rbp + WCF_ELSE_PATCH]
    ldr w2, [x19, #16]    // mov edx, [rbx + WC_LEN]
    call wj_patch32
    ldr w8, [x20, #8]    // mov eax, [rbp + WCF_ENTRY_SP]
    str w8, [x19, #24]    // mov [rbx + WC_SP_DEPTH], eax
    str wzr, [x19, #32]    // mov dword [rbx + WC_UNREACH], 0
    b wj_compile_func.bc_loop

wj_compile_func.op_end:
    ldr w8, [x19, #28]    // mov eax, [rbx + WC_CSP]
    cbz w8, wj_compile_func.fail
    sub w8, w8, #1
    str w8, [x19, #28]    // mov [rbx + WC_CSP], eax
    mov x13, #4136    // imul rcx, rax, WCF_SIZE
    mul x3, x8, x13
    add x20, x19, x3    // lea rbp, [rbx + WC_CSTACK + rcx]
    add x20, x20, #143360
    add x20, x20, #72

    // cmp dword [rbp + WCF_OUTER_UNREACH], 0
    ldr w14, [x20, #28]
    cbnz w14, wj_compile_func.end_chk_fn

// Verify reachable block end leaves exact expected operand stack depth
    // cmp dword [rbx + WC_UNREACH], 0
    ldr w14, [x19, #32]
    cbnz w14, wj_compile_func.end_sp_ok
    ldr w8, [x20, #8]    // mov eax, [rbp + WCF_ENTRY_SP]
    ldr w15, [x20, #4]    // add eax, [rbp + WCF_RES_ARITY]
    add w8, w8, w15
    ldr w14, [x19, #24]    // cmp [rbx + WC_SP_DEPTH], eax
    cmp w14, w8
    b.ne wj_compile_func.fail
wj_compile_func.end_sp_ok:

    ldr w14, [x20]    // cmp dword [rbp + WCF_KIND], 3
    cmp w14, #3
    b.ne wj_compile_func.end_patch_brs
    // cmp dword [rbp + WCF_HAS_ELSE], 0
    ldr w14, [x20, #24]
    cbnz w14, wj_compile_func.end_has_else
    // cmp dword [rbp + WCF_RES_ARITY], 0
    ldr w14, [x20, #4]    // if-without-else cannot have non-void result
    cbnz w14, wj_compile_func.fail
    ldr w8, [x20, #16]    // mov eax, [rbp + WCF_ELSE_PATCH]
    ldr w2, [x19, #16]    // mov edx, [rbx + WC_LEN]
    call wj_patch32
    b wj_compile_func.end_patch_brs
wj_compile_func.end_has_else:
    ldr w8, [x20, #20]    // mov eax, [rbp + WCF_END_PATCH]
    cmn w8, #1
    b.eq wj_compile_func.end_patch_brs
    ldr w2, [x19, #16]    // mov edx, [rbx + WC_LEN]
    call wj_patch32

wj_compile_func.end_patch_brs:
    mov w9, #0
wj_compile_func.epb_l:
    ldr w15, [x20, #32]    // cmp r10d, [rbp + WCF_BR_CNT]
    cmp w9, w15
    b.hs wj_compile_func.epb_done
    add x16, x20, x9, lsl #2    // mov eax, [rbp + WCF_BR_ARR + r10 * 4]
    ldr w8, [x16, #36]
    ldr w2, [x19, #16]    // mov edx, [rbx + WC_LEN]
    call wj_patch32
    add w9, w9, #1
    b wj_compile_func.epb_l
wj_compile_func.epb_done:
    ldr w8, [x20, #8]    // mov eax, [rbp + WCF_ENTRY_SP]
    ldr w15, [x20, #4]    // add eax, [rbp + WCF_RES_ARITY]
    add w8, w8, w15
    str w8, [x19, #24]    // mov [rbx + WC_SP_DEPTH], eax
    str wzr, [x19, #32]    // mov dword [rbx + WC_UNREACH], 0

wj_compile_func.end_chk_fn:
    // cmp dword [rbp + WCF_KIND], 0
    ldr w14, [x20]
    cbz w14, wj_compile_func.fn_done
    b wj_compile_func.bc_loop

wj_compile_func.op_unreachable:
// the b is emitted with its target below
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    mov w14, #1    // mov dword [rbx + WC_UNREACH], 1
    str w14, [x19, #32]
    b wj_compile_func.bc_loop

wj_compile_func.op_return:
    ldr w8, [x19, #40]    // mov eax, [rbx + WC_FN_RES_ARITY]
    ldr w14, [x19, #24]    // cmp [rbx + WC_SP_DEPTH], eax
    cmp w14, w8
    b.lt wj_compile_func.fail
    cbz w8, wj_compile_func.ret_void
    .pushsection .rodata
    .balign 4
    .word .La64_32_end - .La64_32
.La64_32:
      ldr x8, [x28], #8
.La64_32_end:
    .popsection
    adrp x1, .La64_32
    add x1, x1, :lo12:.La64_32
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.ret_ep
wj_compile_func.ret_void:
    .pushsection .rodata
    .balign 4
    .word .La64_33_end - .La64_33
.La64_33:
      mov x8, #0
.La64_33_end:
    .popsection
    adrp x1, .La64_33
    add x1, x1, :lo12:.La64_33
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.ret_ep:
    .pushsection .rodata
    .balign 4
    .word .La64_34_end - .La64_34
.La64_34:
      mov w2, #0
.La64_34_end:
    .popsection
    adrp x1, .La64_34
    add x1, x1, :lo12:.La64_34
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    mov w14, #1    // mov dword [rbx + WC_UNREACH], 1
    str w14, [x19, #32]
    b wj_compile_func.bc_loop

// ---- br (0x0C) & br_if (0x0D) ----
wj_compile_func.op_br:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    mov w9, #0
    b wj_compile_func.emit_branch

wj_compile_func.op_br_if:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    mov w9, #1

wj_compile_func.emit_branch:
    ldr w3, [x19, #28]    // mov ecx, [rbx + WC_CSP]
    sub w3, w3, #1
    subs w3, w3, w8
    b.mi wj_compile_func.fail
    mov x13, #4136    // imul rcx, WCF_SIZE
    mul x3, x3, x13
    add x20, x19, x3    // lea rbp, [rbx + WC_CSTACK + rcx]
    add x20, x20, #143360
    add x20, x20, #72

    // cmp dword [rbp + WCF_KIND], 0
    ldr w14, [x20]
    cbnz w14, wj_compile_func.br_not_fn
    cbz w9, wj_compile_func.op_return
    ldr w8, [x19, #40]    // mov eax, [rbx + WC_FN_RES_ARITY]
    ldr w14, [x19, #24]    // cmp [rbx + WC_SP_DEPTH], eax
    cmp w14, w8
    b.lt wj_compile_func.fail
    .pushsection .rodata
    .balign 4
    .word .La64_35_end - .La64_35
.La64_35:
      ldr x8, [x28], #8
      cbnz w8, .+8
.La64_35_end:
    .popsection
    adrp x1, .La64_35
    add x1, x1, :lo12:.La64_35
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w10, [x19, #16]    // mov r11d, [rbx + WC_LEN]
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    // cmp dword [rbx + WC_FN_RES_ARITY], 0
    ldr w14, [x19, #40]
    cbz w14, wj_compile_func.brf_void
    .pushsection .rodata
    .balign 4
    .word .La64_36_end - .La64_36
.La64_36:
      ldr x8, [x28], #8
.La64_36_end:
    .popsection
    adrp x1, .La64_36
    add x1, x1, :lo12:.La64_36
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.brf_go
wj_compile_func.brf_void:
    .pushsection .rodata
    .balign 4
    .word .La64_37_end - .La64_37
.La64_37:
      mov x8, #0
.La64_37_end:
    .popsection
    adrp x1, .La64_37
    add x1, x1, :lo12:.La64_37
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.brf_go:
    .pushsection .rodata
    .balign 4
    .word .La64_38_end - .La64_38
.La64_38:
      mov w2, #0
.La64_38_end:
    .popsection
    adrp x1, .La64_38
    add x1, x1, :lo12:.La64_38
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    mov w8, w10
    ldr w2, [x19, #16]    // mov edx, [rbx + WC_LEN]
    call wj_patch32
    b wj_compile_func.bc_loop

wj_compile_func.br_not_fn:
    mov w4, #0
    ldr w14, [x20]    // cmp dword [rbp + WCF_KIND], 2
    cmp w14, #2
    b.eq wj_compile_func.br_arity_ok
    ldr w4, [x20, #4]    // mov r8d, [rbp + WCF_RES_ARITY]
wj_compile_func.br_arity_ok:
    ldr w5, [x19, #24]    // mov r9d, [rbx + WC_SP_DEPTH]
    ldr w15, [x20, #8]    // sub r9d, [rbp + WCF_ENTRY_SP]
    sub w5, w5, w15
    subs w5, w5, w4
    b.mi wj_compile_func.fail

    cbnz w5, wj_compile_func.br_unwind

    cbnz w9, wj_compile_func.br_fast_cond
// the b is emitted with its target below
    b wj_compile_func.br_emit_target

wj_compile_func.br_fast_cond:
    .pushsection .rodata
    .balign 4
    .word .La64_39_end - .La64_39
.La64_39:
      ldr x8, [x28], #8
      cbz w8, .+8
.La64_39_end:
    .popsection
    adrp x1, .La64_39
    add x1, x1, :lo12:.La64_39
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.br_emit_target

wj_compile_func.br_unwind:
    mov w10, #-1
    cbz w9, wj_compile_func.bru_do
    .pushsection .rodata
    .balign 4
    .word .La64_40_end - .La64_40
.La64_40:
      ldr x8, [x28], #8
      cbnz w8, .+8
.La64_40_end:
    .popsection
    adrp x1, .La64_40
    add x1, x1, :lo12:.La64_40
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w10, [x19, #16]    // mov r11d, [rbx + WC_LEN]
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
wj_compile_func.bru_do:
    cbz w4, wj_compile_func.bru_nores
    .pushsection .rodata
    .balign 4
    .word .La64_41_end - .La64_41
.La64_41:
      ldr x8, [x28], #8
.La64_41_end:
    .popsection
    adrp x1, .La64_41
    add x1, x1, :lo12:.La64_41
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.bru_nores:
    mov w8, w5
    lsl w8, w8, #3
    call wj_emit_add_rsp
    cbz w4, wj_compile_func.bru_jmp
    .pushsection .rodata
    .balign 4
    .word .La64_42_end - .La64_42
.La64_42:
      str x8, [x28, #-8]!
.La64_42_end:
    .popsection
    adrp x1, .La64_42
    add x1, x1, :lo12:.La64_42
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.bru_jmp:
// the b is emitted with its target below
    str x10, [x28, #-8]!
    call wj_compile_func.br_write_rel32
    ldr x10, [x28], #8
    cmn w10, #1
    b.eq wj_compile_func.br_set_unreach
    mov w8, w10
    ldr w2, [x19, #16]    // mov edx, [rbx + WC_LEN]
    call wj_patch32
    b wj_compile_func.bc_loop

wj_compile_func.br_emit_target:
    call wj_compile_func.br_write_rel32
    cbnz w9, wj_compile_func.bc_loop
wj_compile_func.br_set_unreach:
    mov w14, #1    // mov dword [rbx + WC_UNREACH], 1
    str w14, [x19, #32]
    b wj_compile_func.bc_loop

wj_compile_func.br_write_rel32:
    ldr w14, [x20]    // cmp dword [rbp + WCF_KIND], 2
    cmp w14, #2
    b.eq wj_compile_func.bwr_loop
    ldr w3, [x20, #32]    // mov ecx, [rbp + WCF_BR_CNT]
    cmp w3, #1024    // cmp ecx, WCF_BR_MAX
    b.hs wj_compile_func.bwr_err
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    add x16, x20, x3, lsl #2    // mov [rbp + WCF_BR_ARR + rcx * 4], eax
    str w8, [x16, #36]
    add w3, w3, #1
    str w3, [x20, #32]    // mov [rbp + WCF_BR_CNT], ecx
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    return
wj_compile_func.bwr_loop:
    ldr w8, [x20, #12]    // mov eax, [rbp + WCF_START_OFF]
    ldr w15, [x19, #16]    // sub eax, [rbx + WC_LEN]
    sub w8, w8, w15
    asr w8, w8, #2
    and w8, w8, #0x3ffffff
    movz w13, #0x1400, lsl #16    // or eax, A64_B
    orr w8, w8, w13
    call wj_emit4
    return
wj_compile_func.bwr_err:
    mov w14, #1    // mov dword [rbx + WC_ERR], 1
    str w14, [x19, #20]
    return

// ---- br_table (0x0E) — O(1) Native Relative Jump Table! ----
wj_compile_func.op_br_table:
    mov x0, x21
    mov x1, x22
    call wj_read_u32    // count
    cbz x2, wj_compile_func.fail
    mov x21, x2
    cmp w8, #1023    // cmp eax, (WJIT_MAX_BRT_TMP - 1)
    b.hs wj_compile_func.fail
    mov w9, w8    // count (table has count + 1 entries)
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]

// Read all (count + 1) target depths into WC_BRT_ARR
    mov w10, #0
wj_compile_func.brt_rd:
    cmp w10, w9
    b.hi wj_compile_func.brt_emit
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    add x16, x19, x10, lsl #2    // mov [rbx + WC_BRT_ARR + r11 * 4], eax
    add x16, x16, #139264
    str w8, [x16, #72]
    add w10, w10, #1
    b wj_compile_func.brt_rd

wj_compile_func.brt_emit:
    .pushsection .rodata
    .balign 4
    .word .La64_43_end - .La64_43
.La64_43:
      ldr x8, [x28], #8
.La64_43_end:
    .popsection
    adrp x1, .La64_43
    add x1, x1, :lo12:.La64_43
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    mov w8, w9
    mov w3, #3
    call wj_emit_imm
    .pushsection .rodata
    .balign 4
    .word .La64_44_end - .La64_44
.La64_44:
      cmp w8, w3
      csel w8, w8, w3, lo
      adr x3, .+16
      ldrsw x8, [x3, x8, lsl #2]
      add x8, x8, x3
      br x8
.La64_44_end:
    .popsection
    adrp x1, .La64_44
    add x1, x1, :lo12:.La64_44
    ldr w3, [x1, #-4]
    call wj_emit_bytes
// pop rax (index in eax)
// cmp eax, count = 3D <imm32>
// jb +5 = 72 05
// mov eax, count = B8 <imm32>
// lea rcx, [rip + 9] = 48 8D 0D 09 00 00 00
// movsxd rax, dword [rcx + rax*4] = 48 63 04 81 (4B)
// add rax, rcx = 48 01 C8 (3B)
// jmp rax = FF E0 (2B)  --> 4 + 3 + 2 = 9 bytes after lea!

// Reserve (count + 1) * 4 bytes for relative offset table
    ldr w4, [x19, #16]    // mov r8d, [rbx + WC_LEN]  ; table_base
    mov w10, #0
wj_compile_func.brt_res:
    cmp w10, w9
    b.hi wj_compile_func.brt_stubs
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    add w10, w10, #1
    b wj_compile_func.brt_res

wj_compile_func.brt_stubs:
    mov w10, #0
wj_compile_func.brt_st_l:
    cmp w10, w9
    b.hi wj_compile_func.brt_done
// Patch table[r11] = cur_len - table_base
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    sub w8, w8, w4
    ldr x2, [x19, #8]    // mov rdx, [rbx + WC_CODE]
    add w3, w4, w10, lsl #2
    str w8, [x2, x3]

// Emit branch stub for depth = WC_BRT_ARR[r11]
    add x16, x19, x10, lsl #2    // mov eax, [rbx + WC_BRT_ARR + r11 * 4]
    add x16, x16, #139264
    ldr w8, [x16, #72]
    ldr w3, [x19, #28]    // mov ecx, [rbx + WC_CSP]
    sub w3, w3, #1
    subs w3, w3, w8
    b.mi wj_compile_func.fail
    mov x13, #4136    // imul rcx, WCF_SIZE
    mul x3, x3, x13
    add x20, x19, x3    // lea rbp, [rbx + WC_CSTACK + rcx]
    add x20, x20, #143360
    add x20, x20, #72

    // cmp dword [rbp + WCF_KIND], 0
    ldr w14, [x20]
    cbnz w14, wj_compile_func.brt_not_fn
// Branch to function -> return epilogue
    // cmp dword [rbx + WC_FN_RES_ARITY], 0
    ldr w14, [x19, #40]
    cbz w14, wj_compile_func.brt_rf_void
    .pushsection .rodata
    .balign 4
    .word .La64_45_end - .La64_45
.La64_45:
      ldr x8, [x28], #8
.La64_45_end:
    .popsection
    adrp x1, .La64_45
    add x1, x1, :lo12:.La64_45
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.brt_rf_ep
wj_compile_func.brt_rf_void:
    .pushsection .rodata
    .balign 4
    .word .La64_46_end - .La64_46
.La64_46:
      mov x8, #0
.La64_46_end:
    .popsection
    adrp x1, .La64_46
    add x1, x1, :lo12:.La64_46
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.brt_rf_ep:
    .pushsection .rodata
    .balign 4
    .word .La64_47_end - .La64_47
.La64_47:
      mov w2, #0
.La64_47_end:
    .popsection
    adrp x1, .La64_47
    add x1, x1, :lo12:.La64_47
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    b wj_compile_func.brt_st_next

wj_compile_func.brt_not_fn:
    mov w2, #0    // target arity
    ldr w14, [x20]    // cmp dword [rbp + WCF_KIND], 2
    cmp w14, #2
    b.eq wj_compile_func.brt_ar_ok
    ldr w2, [x20, #4]    // mov edx, [rbp + WCF_RES_ARITY]
wj_compile_func.brt_ar_ok:
    ldr w5, [x19, #24]    // mov r9d, [rbx + WC_SP_DEPTH]
    ldr w15, [x20, #8]    // sub r9d, [rbp + WCF_ENTRY_SP]
    sub w5, w5, w15
    subs w5, w5, w2
    b.mi wj_compile_func.fail
    cbz w5, wj_compile_func.brt_jmp_only
    cbz w2, wj_compile_func.brt_u_nores
    .pushsection .rodata
    .balign 4
    .word .La64_48_end - .La64_48
.La64_48:
      ldr x8, [x28], #8
.La64_48_end:
    .popsection
    adrp x1, .La64_48
    add x1, x1, :lo12:.La64_48
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.brt_u_nores:
    str x2, [x28, #-8]!
    mov w8, w5
    lsl w8, w8, #3
    call wj_emit_add_rsp
    ldr x2, [x28], #8
    cbz w2, wj_compile_func.brt_jmp_only
    .pushsection .rodata
    .balign 4
    .word .La64_49_end - .La64_49
.La64_49:
      str x8, [x28, #-8]!
.La64_49_end:
    .popsection
    adrp x1, .La64_49
    add x1, x1, :lo12:.La64_49
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.brt_jmp_only:
// the b is emitted with its target below
    stp x9, x4, [x28, #-16]!
    str x10, [x28, #-8]!
    call wj_compile_func.br_write_rel32
    ldp x10, x9, [x28], #16
    ldr x4, [x28], #8
wj_compile_func.brt_st_next:
    add w10, w10, #1
    b wj_compile_func.brt_st_l

wj_compile_func.brt_done:
    mov w14, #1    // mov dword [rbx + WC_UNREACH], 1
    str w14, [x19, #32]
    b wj_compile_func.bc_loop

// ---- call (0x10) ----
wj_compile_func.op_call:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    ldr w15, [x23, #64]    // cmp eax, [r14 + WI_FUNC_CNT]
    cmp w8, w15
    b.hs wj_compile_func.fail
    mov w9, w8

    lsl w8, w8, #5
    add x4, x23, x8    // lea r8, [r14 + WI_FUNCS + rax]
    add x4, x4, #8192
    add x4, x4, #256
    ldr w3, [x4]    // mov ecx, [r8 + WF_TYPE_IDX]
    lsl w3, w3, #5
    add x16, x23, x3    // mov r9d, [r14 + WI_TYPES + rcx + WT_PARAM_CNT]
    ldr w5, [x16, #256]
    ldr w10, [x4, #28]    // mov r11d, [r8 + WF_RES_ARITY]
    cmp w10, #1
    b.hi wj_compile_func.fail
    ldr w14, [x19, #24]    // cmp [rbx + WC_SP_DEPTH], r9d
    cmp w14, w5
    b.lt wj_compile_func.fail

    ldr w3, [x19, #60]    // mov ecx, [rbx + WC_CALL_CNT]
    cmp w3, #65536    // cmp ecx, WCP_MAX
    b.hs wj_compile_func.fail
    .pushsection .rodata
    .balign 4
    .word .La64_50_end - .La64_50
.La64_50:
      adr x30, .+12
      str x30, [x28, #-8]!
.La64_50_end:
    .popsection
    adrp x1, .La64_50
    add x1, x1, :lo12:.La64_50
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w3, [x19, #60]    // mov ecx, [rbx + WC_CALL_CNT]
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    add x16, x19, x3, lsl #3    // mov [rbx + WC_CALLS + rcx * 8 + WCP_PATCH_OFF], eax
    add x16, x16, #2260992
    str w8, [x16, #72]
    add x16, x19, x3, lsl #3    // mov [rbx + WC_CALLS + rcx * 8 + WCP_CALLEE_IDX], r10d
    add x16, x16, #2260992
    str w9, [x16, #76]
    ldr w2, [x19, #36]    // mov edx, [rbx + WC_FN_IDX]
    add x16, x19, x3, lsl #2    // mov [rbx + WC_FN_CALLER + rcx * 4], edx
    add x16, x16, #2785280
    str w2, [x16, #72]
    ldr w14, [x19, #60]    // inc dword [rbx + WC_CALL_CNT]
    add w14, w14, #1
    str w14, [x19, #60]
    movz w8, #0x9400, lsl #16    // mov eax, A64_BL
    call wj_emit4

    cbz w5, wj_compile_func.call_chk_trap
    mov w8, w5
    lsl w8, w8, #3
    call wj_emit_add_rsp

wj_compile_func.call_chk_trap:
    .pushsection .rodata
    .balign 4
    .word .La64_51_end - .La64_51
.La64_51:
      cbz w2, .+8
.La64_51_end:
    .popsection
    adrp x1, .La64_51
    add x1, x1, :lo12:.La64_51
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4

    cbz w10, wj_compile_func.call_sp
    .pushsection .rodata
    .balign 4
    .word .La64_52_end - .La64_52
.La64_52:
      str x8, [x28, #-8]!
.La64_52_end:
    .popsection
    adrp x1, .La64_52
    add x1, x1, :lo12:.La64_52
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.call_sp:
    ldr w14, [x19, #24]    // sub [rbx + WC_SP_DEPTH], r9d
    sub w14, w14, w5
    str w14, [x19, #24]
    ldr w14, [x19, #24]    // add [rbx + WC_SP_DEPTH], r11d
    add w14, w14, w10
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- call_indirect (0x11) — Structural Type Check via wj_rt_check_indirect ----
wj_compile_func.op_call_indirect:
    mov x0, x21
    mov x1, x22
    call wj_read_u32    // expected type_idx
    cbz x2, wj_compile_func.fail
    mov w9, w8
    mov x0, x2
    mov x1, x22
    call wj_read_u32    // table_idx
    cbz x2, wj_compile_func.fail
    cbnz w8, wj_compile_func.fail
    mov x21, x2
    ldr w15, [x23, #60]    // cmp r10d, [r14 + WI_TYPE_CNT]
    cmp w9, w15
    b.hs wj_compile_func.fail
    // cmp dword [r14 + WI_HAS_TABLE], 0
    ldr w14, [x23, #136]
    cbz w14, wj_compile_func.fail

    mov w8, w9
    lsl w8, w8, #5
    add x16, x23, x8    // mov r9d, [r14 + WI_TYPES + rax + WT_PARAM_CNT]
    ldr w5, [x16, #256]
    add x16, x23, x8    // mov r11d, [r14 + WI_TYPES + rax + WT_RES_CNT]
    ldr w10, [x16, #260]
    cmp w10, #1
    b.hi wj_compile_func.fail
    add w2, w5, #1
    ldr w14, [x19, #24]    // cmp [rbx + WC_SP_DEPTH], edx
    cmp w14, w2
    b.lt wj_compile_func.fail
    .pushsection .rodata
    .balign 4
    .word .La64_53_end - .La64_53
.La64_53:
      ldr x1, [x28], #8
      mov x0, x23
.La64_53_end:
    .popsection
    adrp x1, .La64_53
    add x1, x1, :lo12:.La64_53
    ldr w3, [x1, #-4]
    call wj_emit_bytes

    mov w8, w9
    mov w3, #2
    call wj_emit_imm
// pop rsi (elem_idx); mov rdi, r14; mov edx, type_idx; call wj_rt_check_indirect
    adrp x8, wj_rt_check_indirect
    add x8, x8, :lo12:wj_rt_check_indirect
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_54_end - .La64_54
.La64_54:
      cbnz x8, .+8
.La64_54_end:
    .popsection
    adrp x1, .La64_54
    add x1, x1, :lo12:.La64_54
    ldr w3, [x1, #-4]
    call wj_emit_bytes
// test rax, rax; jz trap = 48 85 C0 0F 84 <rel32>
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_55_end - .La64_55
.La64_55:
      adr x30, .+12
      str x30, [x28, #-8]!
      blr x8
.La64_55_end:
    .popsection
    adrp x1, .La64_55
    add x1, x1, :lo12:.La64_55
    ldr w3, [x1, #-4]
    call wj_emit_bytes
// call rax = FF D0

    cbz w5, wj_compile_func.ci_chk_trap
    mov w8, w5
    lsl w8, w8, #3
    call wj_emit_add_rsp
wj_compile_func.ci_chk_trap:
    .pushsection .rodata
    .balign 4
    .word .La64_56_end - .La64_56
.La64_56:
      cbz w2, .+8
.La64_56_end:
    .popsection
    adrp x1, .La64_56
    add x1, x1, :lo12:.La64_56
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4

    cbz w10, wj_compile_func.ci_sp
    .pushsection .rodata
    .balign 4
    .word .La64_57_end - .La64_57
.La64_57:
      str x8, [x28, #-8]!
.La64_57_end:
    .popsection
    adrp x1, .La64_57
    add x1, x1, :lo12:.La64_57
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.ci_sp:
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    ldr w14, [x19, #24]    // sub [rbx + WC_SP_DEPTH], r9d
    sub w14, w14, w5
    str w14, [x19, #24]
    ldr w14, [x19, #24]    // add [rbx + WC_SP_DEPTH], r11d
    add w14, w14, w10
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- drop / select / typed select ----
wj_compile_func.op_drop:
    .pushsection .rodata
    .balign 4
    .word .La64_58_end - .La64_58
.La64_58:
      add x28, x28, #8
.La64_58_end:
    .popsection
    adrp x1, .La64_58
    add x1, x1, :lo12:.La64_58
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_select_t:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    add x21, x2, x8
wj_compile_func.op_select:
    .pushsection .rodata
    .balign 4
    .word .La64_59_end - .La64_59
.La64_59:
      ldr x8, [x28], #8
      ldr x2, [x28], #8
      cbnz w8, .+8
      str x2, [x28]
.La64_59_end:
    .popsection
    adrp x1, .La64_59
    add x1, x1, :lo12:.La64_59
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // sub dword [rbx + WC_SP_DEPTH], 2
    sub w14, w14, #2
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- Locals & Globals ----
wj_compile_func.op_local_get:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    ldr w15, [x19, #44]    // cmp eax, [rbx + WC_FN_TOTAL_LOC]
    cmp w8, w15
    b.hs wj_compile_func.fail
    call wj_emit_local_get
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_local_set:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    ldr w15, [x19, #44]    // cmp eax, [rbx + WC_FN_TOTAL_LOC]
    cmp w8, w15
    b.hs wj_compile_func.fail
    call wj_emit_local_set
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_local_tee:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    ldr w15, [x19, #44]    // cmp eax, [rbx + WC_FN_TOTAL_LOC]
    cmp w8, w15
    b.hs wj_compile_func.fail
    call wj_emit_local_tee
    b wj_compile_func.bc_loop

wj_compile_func.op_global_get:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    ldr w15, [x23, #68]    // cmp eax, [r14 + WI_GLOBAL_CNT]
    cmp w8, w15
    b.hs wj_compile_func.fail
    lsl w8, w8, #4
    add w8, w8, #139264    // add eax, WI_GLOBALS
    add w8, w8, #256
    call wj_emit_global_base
    movz w3, #0x208    // ldr x8, [x16, #0]
    movk w3, #0xf940, lsl #16
    call wj_emit_ldst
    .pushsection .rodata
    .balign 4
    .word .La64_60_end - .La64_60
.La64_60:
      str x8, [x28, #-8]!
.La64_60_end:
    .popsection
    adrp x1, .La64_60
    add x1, x1, :lo12:.La64_60
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_global_set:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    ldr w15, [x23, #68]    // cmp eax, [r14 + WI_GLOBAL_CNT]
    cmp w8, w15
    b.hs wj_compile_func.fail
    lsl w8, w8, #4
    add w8, w8, #139264    // add eax, WI_GLOBALS
    add w8, w8, #256
    call wj_emit_global_base
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_61_end - .La64_61
.La64_61:
      ldr x8, [x28], #8
.La64_61_end:
    .popsection
    adrp x1, .La64_61
    add x1, x1, :lo12:.La64_61
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    movz w3, #0x208    // str x8, [x16, #0]
    movk w3, #0xf900, lsl #16
    call wj_emit_ldst
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- Memory Loads & Stores ----
wj_compile_func.parse_memarg:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.pm_err
    mov x0, x2
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.pm_err
    mov x21, x2
    return
wj_compile_func.pm_err:
    mov w14, #1    // mov dword [rbx + WC_ERR], 1
    str w14, [x19, #20]
    mov w8, #0
    return

wj_compile_func.op_i32_load:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_62_end - .La64_62
.La64_62:
      ldr w8, [x28]
.La64_62_end:
    .popsection
    adrp x1, .La64_62
    add x1, x1, :lo12:.La64_62
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    mov w3, #4
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_63_end - .La64_63
.La64_63:
      ldr w8, [x21, x8]
      str x8, [x28]
.La64_63_end:
    .popsection
    adrp x1, .La64_63
    add x1, x1, :lo12:.La64_63
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_load:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_64_end - .La64_64
.La64_64:
      ldr w8, [x28]
.La64_64_end:
    .popsection
    adrp x1, .La64_64
    add x1, x1, :lo12:.La64_64
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    mov w3, #8
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_65_end - .La64_65
.La64_65:
      ldr x8, [x21, x8]
      str x8, [x28]
.La64_65_end:
    .popsection
    adrp x1, .La64_65
    add x1, x1, :lo12:.La64_65
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_load8_u:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_66_end - .La64_66
.La64_66:
      ldr w8, [x28]
.La64_66_end:
    .popsection
    adrp x1, .La64_66
    add x1, x1, :lo12:.La64_66
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    mov w3, #1
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_67_end - .La64_67
.La64_67:
      ldrb w8, [x21, x8]
      str x8, [x28]
.La64_67_end:
    .popsection
    adrp x1, .La64_67
    add x1, x1, :lo12:.La64_67
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_load8_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_68_end - .La64_68
.La64_68:
      ldr w8, [x28]
.La64_68_end:
    .popsection
    adrp x1, .La64_68
    add x1, x1, :lo12:.La64_68
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    mov w3, #1
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_69_end - .La64_69
.La64_69:
      ldrsb w8, [x21, x8]
      str x8, [x28]
.La64_69_end:
    .popsection
    adrp x1, .La64_69
    add x1, x1, :lo12:.La64_69
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_load16_u:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_70_end - .La64_70
.La64_70:
      ldr w8, [x28]
.La64_70_end:
    .popsection
    adrp x1, .La64_70
    add x1, x1, :lo12:.La64_70
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    mov w3, #2
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_71_end - .La64_71
.La64_71:
      ldrh w8, [x21, x8]
      str x8, [x28]
.La64_71_end:
    .popsection
    adrp x1, .La64_71
    add x1, x1, :lo12:.La64_71
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_load16_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_72_end - .La64_72
.La64_72:
      ldr w8, [x28]
.La64_72_end:
    .popsection
    adrp x1, .La64_72
    add x1, x1, :lo12:.La64_72
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    mov w3, #2
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_73_end - .La64_73
.La64_73:
      ldrsh w8, [x21, x8]
      str x8, [x28]
.La64_73_end:
    .popsection
    adrp x1, .La64_73
    add x1, x1, :lo12:.La64_73
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_load8_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_74_end - .La64_74
.La64_74:
      ldr w8, [x28]
.La64_74_end:
    .popsection
    adrp x1, .La64_74
    add x1, x1, :lo12:.La64_74
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    mov w3, #1
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_75_end - .La64_75
.La64_75:
      ldrsb x8, [x21, x8]
      str x8, [x28]
.La64_75_end:
    .popsection
    adrp x1, .La64_75
    add x1, x1, :lo12:.La64_75
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_load16_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_76_end - .La64_76
.La64_76:
      ldr w8, [x28]
.La64_76_end:
    .popsection
    adrp x1, .La64_76
    add x1, x1, :lo12:.La64_76
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    mov w3, #2
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_77_end - .La64_77
.La64_77:
      ldrsh x8, [x21, x8]
      str x8, [x28]
.La64_77_end:
    .popsection
    adrp x1, .La64_77
    add x1, x1, :lo12:.La64_77
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_load32_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_78_end - .La64_78
.La64_78:
      ldr w8, [x28]
.La64_78_end:
    .popsection
    adrp x1, .La64_78
    add x1, x1, :lo12:.La64_78
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr x8, [x28], #8
    mov w3, #4
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_79_end - .La64_79
.La64_79:
      ldrsw x8, [x21, x8]
      str x8, [x28]
.La64_79_end:
    .popsection
    adrp x1, .La64_79
    add x1, x1, :lo12:.La64_79
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.emit_store_head:
    .pushsection .rodata
    .balign 4
    .word .La64_80_end - .La64_80
.La64_80:
      ldp x2, x8, [x28], #16
      mov w8, w8
.La64_80_end:
    .popsection
    adrp x1, .La64_80
    add x1, x1, :lo12:.La64_80
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // sub dword [rbx + WC_SP_DEPTH], 2
    sub w14, w14, #2
    str w14, [x19, #24]
    return

wj_compile_func.op_i32_store:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    call wj_compile_func.emit_store_head
    ldr x8, [x28], #8
    mov w3, #4
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_81_end - .La64_81
.La64_81:
      str w2, [x21, x8]
.La64_81_end:
    .popsection
    adrp x1, .La64_81
    add x1, x1, :lo12:.La64_81
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_store:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    call wj_compile_func.emit_store_head
    ldr x8, [x28], #8
    mov w3, #8
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_82_end - .La64_82
.La64_82:
      str x2, [x21, x8]
.La64_82_end:
    .popsection
    adrp x1, .La64_82
    add x1, x1, :lo12:.La64_82
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_store8:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    call wj_compile_func.emit_store_head
    ldr x8, [x28], #8
    mov w3, #1
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_83_end - .La64_83
.La64_83:
      strb w2, [x21, x8]
.La64_83_end:
    .popsection
    adrp x1, .La64_83
    add x1, x1, :lo12:.La64_83
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_store16:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    call wj_compile_func.emit_store_head
    ldr x8, [x28], #8
    mov w3, #2
    call wj_emit_mem_bounds
    .pushsection .rodata
    .balign 4
    .word .La64_84_end - .La64_84
.La64_84:
      strh w2, [x21, x8]
.La64_84_end:
    .popsection
    adrp x1, .La64_84
    add x1, x1, :lo12:.La64_84
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_mem_size:
    cmp x21, x22
    b.hs wj_compile_func.fail
    add x21, x21, #1
    .pushsection .rodata
    .balign 4
    .word .La64_85_end - .La64_85
.La64_85:
      ldr w8, [x23, #48]
      str x8, [x28, #-8]!
.La64_85_end:
    .popsection
    adrp x1, .La64_85
    add x1, x1, :lo12:.La64_85
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_mem_grow:
    cmp x21, x22
    b.hs wj_compile_func.fail
    add x21, x21, #1
    .pushsection .rodata
    .balign 4
    .word .La64_86_end - .La64_86
.La64_86:
      ldr w1, [x28]
      mov x0, x23
.La64_86_end:
    .popsection
    adrp x1, .La64_86
    add x1, x1, :lo12:.La64_86
    ldr w3, [x1, #-4]
    call wj_emit_bytes
// mov esi, [rsp]; mov rdi, r14; call wj_rt_mem_grow; mov [rsp], rax
    adrp x8, wj_rt_mem_grow
    add x8, x8, :lo12:wj_rt_mem_grow
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_87_end - .La64_87
.La64_87:
      str x8, [x28]
.La64_87_end:
    .popsection
    adrp x1, .La64_87
    add x1, x1, :lo12:.La64_87
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

// ---- 0xFC Prefix (Saturating Truncations 0..7 + Bulk Memory 8..11) ----
wj_compile_func.op_fc_prefix:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    cmp w8, #8
    b.lo wj_compile_func.fc_chk_un
    cmp w8, #9
    b.eq wj_compile_func.fc_data_drop
    cmp w8, #11
    b.hi wj_compile_func.fail
    ldr w14, [x19, #24]    // cmp dword [rbx + WC_SP_DEPTH], 3
    cmp w14, #3
    b.lt wj_compile_func.fail
    cmp w8, #8
    b.eq wj_compile_func.fc_mem_init
    cmp w8, #10
    b.eq wj_compile_func.fc_mem_copy
    b wj_compile_func.fc_mem_fill
wj_compile_func.fc_chk_un:
    ldr w14, [x19, #24]    // cmp dword [rbx + WC_SP_DEPTH], 1
    cmp w14, #1
    b.lt wj_compile_func.fail
    cbz w8, wj_compile_func.fc_tsat_f32_s32
    cmp w8, #1
    b.eq wj_compile_func.fc_tsat_f32_u32
    cmp w8, #2
    b.eq wj_compile_func.fc_tsat_f64_s32
    cmp w8, #3
    b.eq wj_compile_func.fc_tsat_f64_u32
    cmp w8, #4
    b.eq wj_compile_func.fc_tsat_f32_s64
    cmp w8, #5
    b.eq wj_compile_func.fc_tsat_f32_u64
    cmp w8, #6
    b.eq wj_compile_func.fc_tsat_f64_s64
    b wj_compile_func.fc_tsat_f64_u64

wj_compile_func.fc_tsat_f32_s32:
    adrp x8, wj_rt_tsat_f32_s32
    add x8, x8, :lo12:wj_rt_tsat_f32_s32
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.fc_tsat_f32_u32:
    adrp x8, wj_rt_tsat_f32_u32
    add x8, x8, :lo12:wj_rt_tsat_f32_u32
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.fc_tsat_f64_s32:
    adrp x8, wj_rt_tsat_f64_s32
    add x8, x8, :lo12:wj_rt_tsat_f64_s32
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.fc_tsat_f64_u32:
    adrp x8, wj_rt_tsat_f64_u32
    add x8, x8, :lo12:wj_rt_tsat_f64_u32
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.fc_tsat_f32_s64:
    adrp x8, wj_rt_tsat_f32_s64
    add x8, x8, :lo12:wj_rt_tsat_f32_s64
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.fc_tsat_f32_u64:
    adrp x8, wj_rt_tsat_f32_u64
    add x8, x8, :lo12:wj_rt_tsat_f32_u64
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.fc_tsat_f64_s64:
    adrp x8, wj_rt_tsat_f64_s64
    add x8, x8, :lo12:wj_rt_tsat_f64_s64
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.fc_tsat_f64_u64:
    adrp x8, wj_rt_tsat_f64_u64
    add x8, x8, :lo12:wj_rt_tsat_f64_u64
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop

wj_compile_func.fc_mem_copy:
    add x3, x21, #2
    cmp x3, x22
    b.hi wj_compile_func.fail
    add x21, x21, #2
    .pushsection .rodata
    .balign 4
    .word .La64_88_end - .La64_88
.La64_88:
      ldp x3, x2, [x28], #16
      ldr x1, [x28], #8
      mov x0, x23
.La64_88_end:
    .popsection
    adrp x1, .La64_88
    add x1, x1, :lo12:.La64_88
    ldr w3, [x1, #-4]
    call wj_emit_bytes
// pop rcx (n); pop rdx (src); pop rsi (dst); mov rdi, r14; call wj_rt_mem_copy
    adrp x8, wj_rt_mem_copy
    add x8, x8, :lo12:wj_rt_mem_copy
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_89_end - .La64_89
.La64_89:
      cbz w8, .+8
.La64_89_end:
    .popsection
    adrp x1, .La64_89
    add x1, x1, :lo12:.La64_89
    ldr w3, [x1, #-4]
    call wj_emit_bytes
// test eax, eax; jnz trap = 85 C0 0F 85 <rel32>
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    ldr w14, [x19, #24]    // sub dword [rbx + WC_SP_DEPTH], 3
    sub w14, w14, #3
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.fc_mem_fill:
    cmp x21, x22
    b.hs wj_compile_func.fail
    add x21, x21, #1
    .pushsection .rodata
    .balign 4
    .word .La64_90_end - .La64_90
.La64_90:
      ldp x3, x2, [x28], #16
      ldr x1, [x28], #8
      mov x0, x23
.La64_90_end:
    .popsection
    adrp x1, .La64_90
    add x1, x1, :lo12:.La64_90
    ldr w3, [x1, #-4]
    call wj_emit_bytes
// pop rcx (n); pop rdx (val); pop rsi (dst); mov rdi, r14; call wj_rt_mem_fill
    adrp x8, wj_rt_mem_fill
    add x8, x8, :lo12:wj_rt_mem_fill
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_91_end - .La64_91
.La64_91:
      cbz w8, .+8
.La64_91_end:
    .popsection
    adrp x1, .La64_91
    add x1, x1, :lo12:.La64_91
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    ldr w14, [x19, #24]    // sub dword [rbx + WC_SP_DEPTH], 3
    sub w14, w14, #3
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.fc_mem_init:
    mov x0, x21
    mov x1, x22
    call wj_read_u32    // data_idx
    cbz x2, wj_compile_func.fail
    mov w9, w8
    mov x0, x2
    mov x1, x22
    call wj_read_u32    // mem_idx
    cbz x2, wj_compile_func.fail
    mov x21, x2
    .pushsection .rodata
    .balign 4
    .word .La64_92_end - .La64_92
.La64_92:
      ldp x4, x3, [x28], #16
      ldr x2, [x28], #8
      mov x0, x23
.La64_92_end:
    .popsection
    adrp x1, .La64_92
    add x1, x1, :lo12:.La64_92
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    mov w8, w9
    mov w3, #1
    call wj_emit_imm
// pop r8 (n); pop rcx (src); pop rdx (dst); mov rdi, r14; mov esi, data_idx; call wj_rt_mem_init
    adrp x8, wj_rt_mem_init
    add x8, x8, :lo12:wj_rt_mem_init
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_93_end - .La64_93
.La64_93:
      cbz w8, .+8
.La64_93_end:
    .popsection
    adrp x1, .La64_93
    add x1, x1, :lo12:.La64_93
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    ldr w14, [x19, #24]    // sub dword [rbx + WC_SP_DEPTH], 3
    sub w14, w14, #3
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.fc_data_drop:
    mov x0, x21
    mov x1, x22
    call wj_read_u32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    mov w9, w8
    .pushsection .rodata
    .balign 4
    .word .La64_94_end - .La64_94
.La64_94:
      mov x0, x23
.La64_94_end:
    .popsection
    adrp x1, .La64_94
    add x1, x1, :lo12:.La64_94
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    mov w8, w9
    mov w3, #1
    call wj_emit_imm
    adrp x8, wj_rt_data_drop
    add x8, x8, :lo12:wj_rt_data_drop
    call wj_emit_call_abs
    .pushsection .rodata
    .balign 4
    .word .La64_95_end - .La64_95
.La64_95:
      cbz w8, .+8
.La64_95_end:
    .popsection
    adrp x1, .La64_95
    add x1, x1, :lo12:.La64_95
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    b wj_compile_func.bc_loop

// ---- Constants ----
wj_compile_func.op_i32_const:
    mov x0, x21
    mov x1, x22
    call wj_read_i32
    cbz x2, wj_compile_func.fail
    mov x21, x2
    cbz w8, wj_compile_func.c_zero
    mov w8, w8
    mov w3, #8
    call wj_emit_imm
    .pushsection .rodata
    .balign 4
    .word .La64_96_end - .La64_96
.La64_96:
      str x8, [x28, #-8]!
.La64_96_end:
    .popsection
    adrp x1, .La64_96
    add x1, x1, :lo12:.La64_96
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.c_zero:
    .pushsection .rodata
    .balign 4
    .word .La64_97_end - .La64_97
.La64_97:
      str xzr, [x28, #-8]!
.La64_97_end:
    .popsection
    adrp x1, .La64_97
    add x1, x1, :lo12:.La64_97
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_const:
    mov x0, x21
    mov x1, x22
    call wj_read_i64
    cbz x2, wj_compile_func.fail
    mov x21, x2
    mov w3, #8
    call wj_emit_imm
    .pushsection .rodata
    .balign 4
    .word .La64_98_end - .La64_98
.La64_98:
      str x8, [x28, #-8]!
.La64_98_end:
    .popsection
    adrp x1, .La64_98
    add x1, x1, :lo12:.La64_98
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_f32_const:
    add x3, x21, #4
    cmp x3, x22
    b.hi wj_compile_func.fail
    ldr w8, [x21]
    mov x21, x3
    mov w8, w8
    mov w3, #8
    call wj_emit_imm
    .pushsection .rodata
    .balign 4
    .word .La64_99_end - .La64_99
.La64_99:
      str x8, [x28, #-8]!
.La64_99_end:
    .popsection
    adrp x1, .La64_99
    add x1, x1, :lo12:.La64_99
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_f64_const:
    add x3, x21, #8
    cmp x3, x22
    b.hi wj_compile_func.fail
    ldr x8, [x21]
    mov x21, x3
    mov w3, #8
    call wj_emit_imm
    .pushsection .rodata
    .balign 4
    .word .La64_100_end - .La64_100
.La64_100:
      str x8, [x28, #-8]!
.La64_100_end:
    .popsection
    adrp x1, .La64_100
    add x1, x1, :lo12:.La64_100
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- Comparisons ----
wj_compile_func.op_i32_eqz:
    .pushsection .rodata
    .balign 4
    .word .La64_101_end - .La64_101
.La64_101:
      ldr w8, [x28]
      cmp w8, #0
      cset x8, eq
      str x8, [x28]
.La64_101_end:
    .popsection
    adrp x1, .La64_101
    add x1, x1, :lo12:.La64_101
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_cmp_range:
    sub w14, w8, #70
    bfi x8, x14, #0, #8
    adrp x1, wj_compile_func.setcc_tbl
    add x1, x1, :lo12:wj_compile_func.setcc_tbl
    ldrb w8, [x1, x8]
    call wj_emit_i32_cmp
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_eqz:
    .pushsection .rodata
    .balign 4
    .word .La64_102_end - .La64_102
.La64_102:
      ldr x8, [x28]
      cmp x8, #0
      cset x8, eq
      str x8, [x28]
.La64_102_end:
    .popsection
    adrp x1, .La64_102
    add x1, x1, :lo12:.La64_102
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_cmp_range:
    sub w14, w8, #81
    bfi x8, x14, #0, #8
    adrp x1, wj_compile_func.setcc_tbl
    add x1, x1, :lo12:wj_compile_func.setcc_tbl
    ldrb w8, [x1, x8]
    call wj_emit_i64_cmp
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.setcc_tbl:
    .byte 148, 149, 156, 146, 159, 151, 158, 150, 157, 147
.balign 4

wj_compile_func.op_f32_eq:
    .pushsection .rodata
    .balign 4
    .word .La64_103_end - .La64_103
.La64_103:
      ldr s1, [x28], #8
      ldr s0, [x28]
      fcmp s0, s1
      cset x8, eq
      str x8, [x28]
.La64_103_end:
    .popsection
    adrp x1, .La64_103
    add x1, x1, :lo12:.La64_103
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_ne:
    .pushsection .rodata
    .balign 4
    .word .La64_104_end - .La64_104
.La64_104:
      ldr s1, [x28], #8
      ldr s0, [x28]
      fcmp s0, s1
      cset x8, ne
      str x8, [x28]
.La64_104_end:
    .popsection
    adrp x1, .La64_104
    add x1, x1, :lo12:.La64_104
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_lt:
    .pushsection .rodata
    .balign 4
    .word .La64_105_end - .La64_105
.La64_105:
      ldr s1, [x28], #8
      ldr s0, [x28]
      fcmp s0, s1
      cset x8, mi
      str x8, [x28]
.La64_105_end:
    .popsection
    adrp x1, .La64_105
    add x1, x1, :lo12:.La64_105
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_gt:
    .pushsection .rodata
    .balign 4
    .word .La64_106_end - .La64_106
.La64_106:
      ldr s1, [x28], #8
      ldr s0, [x28]
      fcmp s0, s1
      cset x8, gt
      str x8, [x28]
.La64_106_end:
    .popsection
    adrp x1, .La64_106
    add x1, x1, :lo12:.La64_106
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_le:
    .pushsection .rodata
    .balign 4
    .word .La64_107_end - .La64_107
.La64_107:
      ldr s1, [x28], #8
      ldr s0, [x28]
      fcmp s0, s1
      cset x8, ls
      str x8, [x28]
.La64_107_end:
    .popsection
    adrp x1, .La64_107
    add x1, x1, :lo12:.La64_107
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_ge:
    .pushsection .rodata
    .balign 4
    .word .La64_108_end - .La64_108
.La64_108:
      ldr s1, [x28], #8
      ldr s0, [x28]
      fcmp s0, s1
      cset x8, ge
      str x8, [x28]
.La64_108_end:
    .popsection
    adrp x1, .La64_108
    add x1, x1, :lo12:.La64_108
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_f64_eq:
    .pushsection .rodata
    .balign 4
    .word .La64_109_end - .La64_109
.La64_109:
      ldr d1, [x28], #8
      ldr d0, [x28]
      fcmp d0, d1
      cset x8, eq
      str x8, [x28]
.La64_109_end:
    .popsection
    adrp x1, .La64_109
    add x1, x1, :lo12:.La64_109
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_ne:
    .pushsection .rodata
    .balign 4
    .word .La64_110_end - .La64_110
.La64_110:
      ldr d1, [x28], #8
      ldr d0, [x28]
      fcmp d0, d1
      cset x8, ne
      str x8, [x28]
.La64_110_end:
    .popsection
    adrp x1, .La64_110
    add x1, x1, :lo12:.La64_110
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_lt:
    .pushsection .rodata
    .balign 4
    .word .La64_111_end - .La64_111
.La64_111:
      ldr d1, [x28], #8
      ldr d0, [x28]
      fcmp d0, d1
      cset x8, mi
      str x8, [x28]
.La64_111_end:
    .popsection
    adrp x1, .La64_111
    add x1, x1, :lo12:.La64_111
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_gt:
    .pushsection .rodata
    .balign 4
    .word .La64_112_end - .La64_112
.La64_112:
      ldr d1, [x28], #8
      ldr d0, [x28]
      fcmp d0, d1
      cset x8, gt
      str x8, [x28]
.La64_112_end:
    .popsection
    adrp x1, .La64_112
    add x1, x1, :lo12:.La64_112
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_le:
    .pushsection .rodata
    .balign 4
    .word .La64_113_end - .La64_113
.La64_113:
      ldr d1, [x28], #8
      ldr d0, [x28]
      fcmp d0, d1
      cset x8, ls
      str x8, [x28]
.La64_113_end:
    .popsection
    adrp x1, .La64_113
    add x1, x1, :lo12:.La64_113
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_ge:
    .pushsection .rodata
    .balign 4
    .word .La64_114_end - .La64_114
.La64_114:
      ldr d1, [x28], #8
      ldr d0, [x28]
      fcmp d0, d1
      cset x8, ge
      str x8, [x28]
.La64_114_end:
    .popsection
    adrp x1, .La64_114
    add x1, x1, :lo12:.La64_114
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- i32 Arithmetic ----
wj_compile_func.op_i32_clz:
    adrp x8, wj_rt_i32_clz
    add x8, x8, :lo12:wj_rt_i32_clz
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_ctz:
    adrp x8, wj_rt_i32_ctz
    add x8, x8, :lo12:wj_rt_i32_ctz
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_popcnt:
    adrp x8, wj_rt_i32_popcnt
    add x8, x8, :lo12:wj_rt_i32_popcnt
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_add:
    .pushsection .rodata
    .balign 4
    .word .La64_115_end - .La64_115
.La64_115:
      ldr x3, [x28], #8
      ldr w8, [x28]
      add w8, w8, w3
      str x8, [x28]
.La64_115_end:
    .popsection
    adrp x1, .La64_115
    add x1, x1, :lo12:.La64_115
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_sub:
    .pushsection .rodata
    .balign 4
    .word .La64_116_end - .La64_116
.La64_116:
      ldr x3, [x28], #8
      ldr w8, [x28]
      sub w8, w8, w3
      str x8, [x28]
.La64_116_end:
    .popsection
    adrp x1, .La64_116
    add x1, x1, :lo12:.La64_116
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_mul:
    .pushsection .rodata
    .balign 4
    .word .La64_117_end - .La64_117
.La64_117:
      ldr x3, [x28], #8
      ldr w8, [x28]
      mul w8, w8, w3
      str x8, [x28]
.La64_117_end:
    .popsection
    adrp x1, .La64_117
    add x1, x1, :lo12:.La64_117
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_and:
    .pushsection .rodata
    .balign 4
    .word .La64_118_end - .La64_118
.La64_118:
      ldr x3, [x28], #8
      ldr w8, [x28]
      and w8, w8, w3
      str x8, [x28]
.La64_118_end:
    .popsection
    adrp x1, .La64_118
    add x1, x1, :lo12:.La64_118
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_or:
    .pushsection .rodata
    .balign 4
    .word .La64_119_end - .La64_119
.La64_119:
      ldr x3, [x28], #8
      ldr w8, [x28]
      orr w8, w8, w3
      str x8, [x28]
.La64_119_end:
    .popsection
    adrp x1, .La64_119
    add x1, x1, :lo12:.La64_119
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_xor:
    .pushsection .rodata
    .balign 4
    .word .La64_120_end - .La64_120
.La64_120:
      ldr x3, [x28], #8
      ldr w8, [x28]
      eor w8, w8, w3
      str x8, [x28]
.La64_120_end:
    .popsection
    adrp x1, .La64_120
    add x1, x1, :lo12:.La64_120
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_shl:
    .pushsection .rodata
    .balign 4
    .word .La64_121_end - .La64_121
.La64_121:
      ldr x3, [x28], #8
      ldr w8, [x28]
      lsl w8, w8, w3
      str x8, [x28]
.La64_121_end:
    .popsection
    adrp x1, .La64_121
    add x1, x1, :lo12:.La64_121
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_shr_s:
    .pushsection .rodata
    .balign 4
    .word .La64_122_end - .La64_122
.La64_122:
      ldr x3, [x28], #8
      ldr w8, [x28]
      asr w8, w8, w3
      str x8, [x28]
.La64_122_end:
    .popsection
    adrp x1, .La64_122
    add x1, x1, :lo12:.La64_122
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_shr_u:
    .pushsection .rodata
    .balign 4
    .word .La64_123_end - .La64_123
.La64_123:
      ldr x3, [x28], #8
      ldr w8, [x28]
      lsr w8, w8, w3
      str x8, [x28]
.La64_123_end:
    .popsection
    adrp x1, .La64_123
    add x1, x1, :lo12:.La64_123
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_rotl:
    .pushsection .rodata
    .balign 4
    .word .La64_124_end - .La64_124
.La64_124:
      ldr x3, [x28], #8
      ldr w8, [x28]
      neg w3, w3
      ror w8, w8, w3
      str x8, [x28]
.La64_124_end:
    .popsection
    adrp x1, .La64_124
    add x1, x1, :lo12:.La64_124
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_rotr:
    .pushsection .rodata
    .balign 4
    .word .La64_125_end - .La64_125
.La64_125:
      ldr x3, [x28], #8
      ldr w8, [x28]
      ror w8, w8, w3
      str x8, [x28]
.La64_125_end:
    .popsection
    adrp x1, .La64_125
    add x1, x1, :lo12:.La64_125
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_div_s:
    .pushsection .rodata
    .balign 4
    .word .La64_126_end - .La64_126
.La64_126:
      ldr x3, [x28], #8
      ldr w8, [x28]
      cbnz w3, .+8
.La64_126_end:
    .popsection
    adrp x1, .La64_126
    add x1, x1, :lo12:.La64_126
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_127_end - .La64_127
.La64_127:
      mov w2, #0x80000000
      cmp w8, w2
      ccmn w3, #1, #0, eq
      b.ne .+8
.La64_127_end:
    .popsection
    adrp x1, .La64_127
    add x1, x1, :lo12:.La64_127
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_128_end - .La64_128
.La64_128:
      sdiv w8, w8, w3
      str x8, [x28]
.La64_128_end:
    .popsection
    adrp x1, .La64_128
    add x1, x1, :lo12:.La64_128
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_div_u:
    .pushsection .rodata
    .balign 4
    .word .La64_129_end - .La64_129
.La64_129:
      ldr x3, [x28], #8
      ldr w8, [x28]
      cbnz w3, .+8
.La64_129_end:
    .popsection
    adrp x1, .La64_129
    add x1, x1, :lo12:.La64_129
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_130_end - .La64_130
.La64_130:
      udiv w8, w8, w3
      str x8, [x28]
.La64_130_end:
    .popsection
    adrp x1, .La64_130
    add x1, x1, :lo12:.La64_130
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_rem_s:
    .pushsection .rodata
    .balign 4
    .word .La64_131_end - .La64_131
.La64_131:
      ldr x3, [x28], #8
      ldr w8, [x28]
      cbnz w3, .+8
.La64_131_end:
    .popsection
    adrp x1, .La64_131
    add x1, x1, :lo12:.La64_131
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_132_end - .La64_132
.La64_132:
      sdiv w2, w8, w3
      msub w8, w2, w3, w8
      str x8, [x28]
.La64_132_end:
    .popsection
    adrp x1, .La64_132
    add x1, x1, :lo12:.La64_132
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_rem_u:
    .pushsection .rodata
    .balign 4
    .word .La64_133_end - .La64_133
.La64_133:
      ldr x3, [x28], #8
      ldr w8, [x28]
      cbnz w3, .+8
.La64_133_end:
    .popsection
    adrp x1, .La64_133
    add x1, x1, :lo12:.La64_133
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    movz w8, #0x1400, lsl #16    // mov eax, A64_B
    call wj_emit4
    .pushsection .rodata
    .balign 4
    .word .La64_134_end - .La64_134
.La64_134:
      udiv w2, w8, w3
      msub w8, w2, w3, w8
      str x8, [x28]
.La64_134_end:
    .popsection
    adrp x1, .La64_134
    add x1, x1, :lo12:.La64_134
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- i64 Arithmetic ----
wj_compile_func.op_i64_clz:
    adrp x8, wj_rt_i64_clz
    add x8, x8, :lo12:wj_rt_i64_clz
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_ctz:
    adrp x8, wj_rt_i64_ctz
    add x8, x8, :lo12:wj_rt_i64_ctz
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_popcnt:
    adrp x8, wj_rt_i64_popcnt
    add x8, x8, :lo12:wj_rt_i64_popcnt
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_add:
    .pushsection .rodata
    .balign 4
    .word .La64_135_end - .La64_135
.La64_135:
      ldr x3, [x28], #8
      ldr x8, [x28]
      add x8, x8, x3
      str x8, [x28]
.La64_135_end:
    .popsection
    adrp x1, .La64_135
    add x1, x1, :lo12:.La64_135
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_sub:
    .pushsection .rodata
    .balign 4
    .word .La64_136_end - .La64_136
.La64_136:
      ldr x3, [x28], #8
      ldr x8, [x28]
      sub x8, x8, x3
      str x8, [x28]
.La64_136_end:
    .popsection
    adrp x1, .La64_136
    add x1, x1, :lo12:.La64_136
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_mul:
    .pushsection .rodata
    .balign 4
    .word .La64_137_end - .La64_137
.La64_137:
      ldr x3, [x28], #8
      ldr x8, [x28]
      mul x8, x8, x3
      str x8, [x28]
.La64_137_end:
    .popsection
    adrp x1, .La64_137
    add x1, x1, :lo12:.La64_137
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_div_s:
    adrp x8, wj_rt_i64_div_s
    add x8, x8, :lo12:wj_rt_i64_div_s
    call wj_emit_bin_trap_helper
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_div_u:
    adrp x8, wj_rt_i64_div_u
    add x8, x8, :lo12:wj_rt_i64_div_u
    call wj_emit_bin_trap_helper
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_rem_s:
    adrp x8, wj_rt_i64_rem_s
    add x8, x8, :lo12:wj_rt_i64_rem_s
    call wj_emit_bin_trap_helper
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_rem_u:
    adrp x8, wj_rt_i64_rem_u
    add x8, x8, :lo12:wj_rt_i64_rem_u
    call wj_emit_bin_trap_helper
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_and:
    .pushsection .rodata
    .balign 4
    .word .La64_138_end - .La64_138
.La64_138:
      ldr x3, [x28], #8
      ldr x8, [x28]
      and x8, x8, x3
      str x8, [x28]
.La64_138_end:
    .popsection
    adrp x1, .La64_138
    add x1, x1, :lo12:.La64_138
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_or:
    .pushsection .rodata
    .balign 4
    .word .La64_139_end - .La64_139
.La64_139:
      ldr x3, [x28], #8
      ldr x8, [x28]
      orr x8, x8, x3
      str x8, [x28]
.La64_139_end:
    .popsection
    adrp x1, .La64_139
    add x1, x1, :lo12:.La64_139
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_xor:
    .pushsection .rodata
    .balign 4
    .word .La64_140_end - .La64_140
.La64_140:
      ldr x3, [x28], #8
      ldr x8, [x28]
      eor x8, x8, x3
      str x8, [x28]
.La64_140_end:
    .popsection
    adrp x1, .La64_140
    add x1, x1, :lo12:.La64_140
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_shl:
    .pushsection .rodata
    .balign 4
    .word .La64_141_end - .La64_141
.La64_141:
      ldr x3, [x28], #8
      ldr x8, [x28]
      lsl x8, x8, x3
      str x8, [x28]
.La64_141_end:
    .popsection
    adrp x1, .La64_141
    add x1, x1, :lo12:.La64_141
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_shr_s:
    .pushsection .rodata
    .balign 4
    .word .La64_142_end - .La64_142
.La64_142:
      ldr x3, [x28], #8
      ldr x8, [x28]
      asr x8, x8, x3
      str x8, [x28]
.La64_142_end:
    .popsection
    adrp x1, .La64_142
    add x1, x1, :lo12:.La64_142
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_shr_u:
    .pushsection .rodata
    .balign 4
    .word .La64_143_end - .La64_143
.La64_143:
      ldr x3, [x28], #8
      ldr x8, [x28]
      lsr x8, x8, x3
      str x8, [x28]
.La64_143_end:
    .popsection
    adrp x1, .La64_143
    add x1, x1, :lo12:.La64_143
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_rotl:
    .pushsection .rodata
    .balign 4
    .word .La64_144_end - .La64_144
.La64_144:
      ldr x3, [x28], #8
      ldr x8, [x28]
      neg x3, x3
      ror x8, x8, x3
      str x8, [x28]
.La64_144_end:
    .popsection
    adrp x1, .La64_144
    add x1, x1, :lo12:.La64_144
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_rotr:
    .pushsection .rodata
    .balign 4
    .word .La64_145_end - .La64_145
.La64_145:
      ldr x3, [x28], #8
      ldr x8, [x28]
      ror x8, x8, x3
      str x8, [x28]
.La64_145_end:
    .popsection
    adrp x1, .La64_145
    add x1, x1, :lo12:.La64_145
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- f32 Arithmetic ----
wj_compile_func.op_f32_abs:
    .pushsection .rodata
    .balign 4
    .word .La64_146_end - .La64_146
.La64_146:
      ldr w8, [x28]
      and w8, w8, #0x7fffffff
      str x8, [x28]
.La64_146_end:
    .popsection
    adrp x1, .La64_146
    add x1, x1, :lo12:.La64_146
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_neg:
    .pushsection .rodata
    .balign 4
    .word .La64_147_end - .La64_147
.La64_147:
      ldr w8, [x28]
      eor w8, w8, #0x80000000
      str x8, [x28]
.La64_147_end:
    .popsection
    adrp x1, .La64_147
    add x1, x1, :lo12:.La64_147
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_ceil:
    adrp x8, wj_rt_f32_ceil
    add x8, x8, :lo12:wj_rt_f32_ceil
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_floor:
    adrp x8, wj_rt_f32_floor
    add x8, x8, :lo12:wj_rt_f32_floor
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_trunc:
    adrp x8, wj_rt_f32_trunc
    add x8, x8, :lo12:wj_rt_f32_trunc
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_nearest:
    adrp x8, wj_rt_f32_nearest
    add x8, x8, :lo12:wj_rt_f32_nearest
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_sqrt:
    .pushsection .rodata
    .balign 4
    .word .La64_148_end - .La64_148
.La64_148:
      ldr s0, [x28]
      fsqrt s0, s0
      str d0, [x28]
.La64_148_end:
    .popsection
    adrp x1, .La64_148
    add x1, x1, :lo12:.La64_148
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_add:
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit_f32_bin
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_sub:
    mov w14, #92
    bfi x8, x14, #0, #8
    call wj_emit_f32_bin
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_mul:
    mov w14, #89
    bfi x8, x14, #0, #8
    call wj_emit_f32_bin
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_div:
    mov w14, #94
    bfi x8, x14, #0, #8
    call wj_emit_f32_bin
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_min:
    adrp x8, wj_rt_f32_min
    add x8, x8, :lo12:wj_rt_f32_min
    call wj_emit_bin_helper
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_max:
    adrp x8, wj_rt_f32_max
    add x8, x8, :lo12:wj_rt_f32_max
    call wj_emit_bin_helper
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_copysign:
    .pushsection .rodata
    .balign 4
    .word .La64_149_end - .La64_149
.La64_149:
      ldr x2, [x28], #8
      ldr w8, [x28]
      and w8, w8, #0x7fffffff
      and w2, w2, #0x80000000
      orr w8, w8, w2
      str x8, [x28]
.La64_149_end:
    .popsection
    adrp x1, .La64_149
    add x1, x1, :lo12:.La64_149
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- f64 Arithmetic & Conversions ----
wj_compile_func.op_f64_abs:
    .pushsection .rodata
    .balign 4
    .word .La64_150_end - .La64_150
.La64_150:
      ldr x8, [x28]
      and x8, x8, #0x7fffffffffffffff
      str x8, [x28]
.La64_150_end:
    .popsection
    adrp x1, .La64_150
    add x1, x1, :lo12:.La64_150
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_neg:
    .pushsection .rodata
    .balign 4
    .word .La64_151_end - .La64_151
.La64_151:
      ldr x8, [x28]
      eor x8, x8, #0x8000000000000000
      str x8, [x28]
.La64_151_end:
    .popsection
    adrp x1, .La64_151
    add x1, x1, :lo12:.La64_151
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_ceil:
    adrp x8, wj_rt_f64_ceil
    add x8, x8, :lo12:wj_rt_f64_ceil
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_floor:
    adrp x8, wj_rt_f64_floor
    add x8, x8, :lo12:wj_rt_f64_floor
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_trunc:
    adrp x8, wj_rt_f64_trunc
    add x8, x8, :lo12:wj_rt_f64_trunc
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_nearest:
    adrp x8, wj_rt_f64_nearest
    add x8, x8, :lo12:wj_rt_f64_nearest
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_sqrt:
    .pushsection .rodata
    .balign 4
    .word .La64_152_end - .La64_152
.La64_152:
      ldr d0, [x28]
      fsqrt d0, d0
      str d0, [x28]
.La64_152_end:
    .popsection
    adrp x1, .La64_152
    add x1, x1, :lo12:.La64_152
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_add:
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit_f64_bin
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_sub:
    mov w14, #92
    bfi x8, x14, #0, #8
    call wj_emit_f64_bin
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_mul:
    mov w14, #89
    bfi x8, x14, #0, #8
    call wj_emit_f64_bin
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_div:
    mov w14, #94
    bfi x8, x14, #0, #8
    call wj_emit_f64_bin
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_min:
    adrp x8, wj_rt_f64_min
    add x8, x8, :lo12:wj_rt_f64_min
    call wj_emit_bin_helper
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_max:
    adrp x8, wj_rt_f64_max
    add x8, x8, :lo12:wj_rt_f64_max
    call wj_emit_bin_helper
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_copysign:
    adrp x8, wj_rt_f64_copysign
    add x8, x8, :lo12:wj_rt_f64_copysign
    call wj_emit_bin_helper
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_wrap32:
    .pushsection .rodata
    .balign 4
    .word .La64_153_end - .La64_153
.La64_153:
      ldr w8, [x28]
      str x8, [x28]
.La64_153_end:
    .popsection
    adrp x1, .La64_153
    add x1, x1, :lo12:.La64_153
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_sext32:
    .pushsection .rodata
    .balign 4
    .word .La64_154_end - .La64_154
.La64_154:
      ldrsw x8, [x28]
      str x8, [x28]
.La64_154_end:
    .popsection
    adrp x1, .La64_154
    add x1, x1, :lo12:.La64_154
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_trunc_f32_s32:
    adrp x8, wj_rt_trunc_f32_s32
    add x8, x8, :lo12:wj_rt_trunc_f32_s32
    call wj_emit_unary_trap_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_trunc_f32_u32:
    adrp x8, wj_rt_trunc_f32_u32
    add x8, x8, :lo12:wj_rt_trunc_f32_u32
    call wj_emit_unary_trap_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_trunc_s32:
    adrp x8, wj_rt_trunc_f64_s32
    add x8, x8, :lo12:wj_rt_trunc_f64_s32
    call wj_emit_unary_trap_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_trunc_u32:
    adrp x8, wj_rt_trunc_f64_u32
    add x8, x8, :lo12:wj_rt_trunc_f64_u32
    call wj_emit_unary_trap_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_trunc_f32_s64:
    adrp x8, wj_rt_trunc_f32_s64
    add x8, x8, :lo12:wj_rt_trunc_f32_s64
    call wj_emit_unary_trap_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_trunc_f32_u64:
    adrp x8, wj_rt_trunc_f32_u64
    add x8, x8, :lo12:wj_rt_trunc_f32_u64
    call wj_emit_unary_trap_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_trunc_s64:
    adrp x8, wj_rt_trunc_f64_s64
    add x8, x8, :lo12:wj_rt_trunc_f64_s64
    call wj_emit_unary_trap_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_trunc_u64:
    adrp x8, wj_rt_trunc_f64_u64
    add x8, x8, :lo12:wj_rt_trunc_f64_u64
    call wj_emit_unary_trap_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtsi32_f32:
    .pushsection .rodata
    .balign 4
    .word .La64_155_end - .La64_155
.La64_155:
      ldr w8, [x28]
      scvtf s0, w8
      str d0, [x28]
.La64_155_end:
    .popsection
    adrp x1, .La64_155
    add x1, x1, :lo12:.La64_155
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtu32_f32:
    .pushsection .rodata
    .balign 4
    .word .La64_156_end - .La64_156
.La64_156:
      ldr w8, [x28]
      ucvtf s0, w8
      str d0, [x28]
.La64_156_end:
    .popsection
    adrp x1, .La64_156
    add x1, x1, :lo12:.La64_156
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtsi64_f32:
    .pushsection .rodata
    .balign 4
    .word .La64_157_end - .La64_157
.La64_157:
      ldr x8, [x28]
      scvtf s0, x8
      str d0, [x28]
.La64_157_end:
    .popsection
    adrp x1, .La64_157
    add x1, x1, :lo12:.La64_157
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtu64_f32:
    adrp x8, wj_rt_f32_cvt_u64
    add x8, x8, :lo12:wj_rt_f32_cvt_u64
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_demote_f64:
    .pushsection .rodata
    .balign 4
    .word .La64_158_end - .La64_158
.La64_158:
      ldr d0, [x28]
      fcvt s0, d0
      str d0, [x28]
.La64_158_end:
    .popsection
    adrp x1, .La64_158
    add x1, x1, :lo12:.La64_158
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_promote_f32:
    .pushsection .rodata
    .balign 4
    .word .La64_159_end - .La64_159
.La64_159:
      ldr s0, [x28]
      fcvt d0, s0
      str d0, [x28]
.La64_159_end:
    .popsection
    adrp x1, .La64_159
    add x1, x1, :lo12:.La64_159
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_ext8_s:
    .pushsection .rodata
    .balign 4
    .word .La64_160_end - .La64_160
.La64_160:
      ldrsb w8, [x28]
      str x8, [x28]
.La64_160_end:
    .popsection
    adrp x1, .La64_160
    add x1, x1, :lo12:.La64_160
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_ext16_s:
    .pushsection .rodata
    .balign 4
    .word .La64_161_end - .La64_161
.La64_161:
      ldrsh w8, [x28]
      str x8, [x28]
.La64_161_end:
    .popsection
    adrp x1, .La64_161
    add x1, x1, :lo12:.La64_161
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_ext8_s:
    .pushsection .rodata
    .balign 4
    .word .La64_162_end - .La64_162
.La64_162:
      ldrsb x8, [x28]
      str x8, [x28]
.La64_162_end:
    .popsection
    adrp x1, .La64_162
    add x1, x1, :lo12:.La64_162
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_ext16_s:
    .pushsection .rodata
    .balign 4
    .word .La64_163_end - .La64_163
.La64_163:
      ldrsh x8, [x28]
      str x8, [x28]
.La64_163_end:
    .popsection
    adrp x1, .La64_163
    add x1, x1, :lo12:.La64_163
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtsi32_f64:
    .pushsection .rodata
    .balign 4
    .word .La64_164_end - .La64_164
.La64_164:
      ldr w8, [x28]
      scvtf d0, w8
      str d0, [x28]
.La64_164_end:
    .popsection
    adrp x1, .La64_164
    add x1, x1, :lo12:.La64_164
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtu32_f64:
    .pushsection .rodata
    .balign 4
    .word .La64_165_end - .La64_165
.La64_165:
      ldr w8, [x28]
      ucvtf d0, w8
      str d0, [x28]
.La64_165_end:
    .popsection
    adrp x1, .La64_165
    add x1, x1, :lo12:.La64_165
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtsi64_f64:
    .pushsection .rodata
    .balign 4
    .word .La64_166_end - .La64_166
.La64_166:
      ldr x8, [x28]
      scvtf d0, x8
      str d0, [x28]
.La64_166_end:
    .popsection
    adrp x1, .La64_166
    add x1, x1, :lo12:.La64_166
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtu64_f64:
    adrp x8, wj_rt_f64_cvt_u64
    add x8, x8, :lo12:wj_rt_f64_cvt_u64
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop

// --------------------------------------------------------------------
// Function Epilogue & Trap Epilogue
// --------------------------------------------------------------------
wj_compile_func.fn_done:
    // cmp dword [rbx + WC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, wj_compile_func.fail
    // cmp dword [rbx + WC_UNREACH], 0
    ldr w14, [x19, #32]
    cbnz w14, wj_compile_func.emit_epilogue
    // cmp dword [rbx + WC_FN_RES_ARITY], 0
    ldr w14, [x19, #40]
    cbz w14, wj_compile_func.ft_void
    .pushsection .rodata
    .balign 4
    .word .La64_167_end - .La64_167
.La64_167:
      ldr x8, [x28], #8
.La64_167_end:
    .popsection
    adrp x1, .La64_167
    add x1, x1, :lo12:.La64_167
    ldr w3, [x1, #-4]
    call wj_emit_bytes
    b wj_compile_func.ft_ok
wj_compile_func.ft_void:
    .pushsection .rodata
    .balign 4
    .word .La64_168_end - .La64_168
.La64_168:
      mov x8, #0
.La64_168_end:
    .popsection
    adrp x1, .La64_168
    add x1, x1, :lo12:.La64_168
    ldr w3, [x1, #-4]
    call wj_emit_bytes
wj_compile_func.ft_ok:
    .pushsection .rodata
    .balign 4
    .word .La64_169_end - .La64_169
.La64_169:
      mov w2, #0
.La64_169_end:
    .popsection
    adrp x1, .La64_169
    add x1, x1, :lo12:.La64_169
    ldr w3, [x1, #-4]
    call wj_emit_bytes

wj_compile_func.emit_epilogue:
    ldr w9, [x19, #16]    // mov r10d, [rbx + WC_LEN]
    mov w10, #0
wj_compile_func.pr_l:
    ldr w15, [x19, #52]    // cmp r11d, [rbx + WC_RET_CNT]
    cmp w10, w15
    b.hs wj_compile_func.pr_done
    add x16, x19, x10, lsl #2    // mov eax, [rbx + WC_RET_ARR + r11 * 4]
    ldr w8, [x16, #72]
    mov w2, w9
    call wj_patch32
    add w10, w10, #1
    b wj_compile_func.pr_l
wj_compile_func.pr_done:
    .pushsection .rodata
    .balign 4
    .word .La64_170_end - .La64_170
.La64_170:
      mov x28, x20
      ldp x24, x20, [x28], #16
      ldr x30, [x28], #8
      ret
.La64_170_end:
    .popsection
    adrp x1, .La64_170
    add x1, x1, :lo12:.La64_170
    ldr w3, [x1, #-4]
    call wj_emit_bytes

    // cmp dword [rbx + WC_TRAP_CNT], 0
    ldr w14, [x19, #56]
    cbz w14, wj_compile_func.fin_ok
    ldr w9, [x19, #16]    // mov r10d, [rbx + WC_LEN]
    mov w10, #0
wj_compile_func.pt_l:
    ldr w15, [x19, #56]    // cmp r11d, [rbx + WC_TRAP_CNT]
    cmp w10, w15
    b.hs wj_compile_func.pt_done
    add x16, x19, x10, lsl #2    // mov eax, [rbx + WC_TRAP_ARR + r11 * 4]
    ldr w8, [x16, #8264]
    mov w2, w9
    call wj_patch32
    add w10, w10, #1
    b wj_compile_func.pt_l
wj_compile_func.pt_done:
    .pushsection .rodata
    .balign 4
    .word .La64_171_end - .La64_171
.La64_171:
      mov w2, #1
      mov x8, #0
      mov x28, x20
      ldp x24, x20, [x28], #16
      ldr x30, [x28], #8
      ret
.La64_171_end:
    .popsection
    adrp x1, .La64_171
    add x1, x1, :lo12:.La64_171
    ldr w3, [x1, #-4]
    call wj_emit_bytes

wj_compile_func.fin_ok:
    // cmp dword [rbx + WC_ERR], 0
    ldr w14, [x19, #20]
    cbnz w14, wj_compile_func.fail
    ldr w8, [x19, #36]    // mov eax, [rbx + WC_FN_IDX]
    lsl w8, w8, #5
    add x2, x23, x8    // lea rdx, [r14 + WI_JIT_FUNCS + rax]
    add x2, x2, #151552
    add x2, x2, #256
    ldr x3, [x19, #8]    // mov rcx, [rbx + WC_CODE]
    ldr w4, [x19, #68]    // mov r8d, [rbx + WC_FN_START_OFF]
    add x5, x3, x4
    str x5, [x2]    // mov [rdx + WJF_ENTRY_PTR], r9
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    sub w8, w8, w4
    str w8, [x2, #8]    // mov [rdx + WJF_CODE_SIZE], eax
    mov w14, #1    // mov dword [rdx + WJF_FLAGS], 1
    str w14, [x2, #12]
    mov w8, #1
    b wj_compile_func.ret

wj_compile_func.fail:
    ldr w8, [x19, #68]    // mov eax, [rbx + WC_FN_START_OFF]
    str w8, [x19, #16]    // mov [rbx + WC_LEN], eax
    ldr w8, [x19, #64]    // mov eax, [rbx + WC_FN_CALL_START]
    str w8, [x19, #60]    // mov [rbx + WC_CALL_CNT], eax
    mov w8, #0
wj_compile_func.ret:
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// ============================================================================
// wasm_jit_compile_module(rdi=wasm_mod_ptr) -> rax = num_compiled
// Strict W^X: maps RW -> emits trampolines + x86-64+SSE2 -> patches calls -> mprotect RX.
// ============================================================================
wasm_jit_compile_module:
    cbz x0, wasm_jit_compile_module.ret0
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov x23, x0

// Allocate CompilerCtx on heap (demand-paged anonymous mmap)
    movz w0, #0x9000    // mov rdi, WC_SIZE
    movk w0, #0x2e, lsl #16
    call mem_alloc_pages
    cbz x8, wasm_jit_compile_module.fail_no_ctx
    mov x19, x8

// Free any prior JIT code on this module
    // cmp qword [r14 + WI_JIT_CODE_PTR], 0
    ldr x14, [x23, #104]
    cbz x14, wasm_jit_compile_module.alloc_buf
    mov x0, x23
    call wasm_jit_free_module

wasm_jit_compile_module.alloc_buf:
// Step 1: Allocate demand-paged code buffer strictly PROT_READ | PROT_WRITE (NEVER W+X!)
    mov w0, #0
    mov w1, #0x1000000    // mov rsi, WJIT_BUF_CAP
    mov w2, #3    // mov edx, PROT_RW
    mov w3, #34    // mov ecx, MAP_PRIV_ANON
    mov x4, #-1
    mov w5, #0
    call sys_mmap
    cmn x8, #4096
    b.hs wasm_jit_compile_module.fail_early

    mov x24, x8
    str x24, [x23, #104]    // mov [r14 + WI_JIT_CODE_PTR], r15
    mov x14, #0x1000000    // mov qword [r14 + WI_JIT_CODE_CAP], WJIT_BUF_CAP
    str x14, [x23, #112]
    add x0, x23, #151552    // lea rdi, [r14 + WI_JIT_FUNCS]
    add x0, x0, #256
    mov w1, #0x20000    // mov esi, WASM_MAX_FUNCS * WJF_SIZE
    call mem_zero

    str x23, [x19]    // mov [rbx + WC_MOD], r14
    str x24, [x19, #8]    // mov [rbx + WC_CODE], r15
    str wzr, [x19, #16]    // mov dword [rbx + WC_LEN], 0
    str wzr, [x19, #60]    // mov dword [rbx + WC_CALL_CNT], 0

// Step 2a: Emit native trampolines for all imported functions (0 .. WI_IMPORT_FUNC_CNT - 1)
    mov w21, #0
wasm_jit_compile_module.imp_loop:
    ldr w15, [x23, #140]    // cmp r12d, [r14 + WI_IMPORT_FUNC_CNT]
    cmp w21, w15
    b.hs wasm_jit_compile_module.def_loop
    mov w0, w21
    call wj_emit_import_trampoline
    add w21, w21, #1
    b wasm_jit_compile_module.imp_loop

// Step 2b: Compile every defined function (WI_IMPORT_FUNC_CNT .. WI_FUNC_CNT - 1)
wasm_jit_compile_module.def_loop:
    ldr w15, [x23, #64]    // cmp r12d, [r14 + WI_FUNC_CNT]
    cmp w21, w15
    b.hs wasm_jit_compile_module.resolve_calls
    mov w0, w21
    call wj_compile_func
    add w21, w21, #1
    b wasm_jit_compile_module.def_loop

// Step 3: Resolve internal `call rel32` patches (including calls to import trampolines!)
wasm_jit_compile_module.resolve_calls:
    mov w21, #0
wasm_jit_compile_module.rc_loop:
    ldr w15, [x19, #60]    // cmp r12d, [rbx + WC_CALL_CNT]
    cmp w21, w15
    b.hs wasm_jit_compile_module.count_compiled
    add x16, x19, x21, lsl #3    // mov eax, [rbx + WC_CALLS + r12 * 8 + WCP_CALLEE_IDX]
    add x16, x16, #2260992
    ldr w8, [x16, #76]
    lsl w8, w8, #5
    add x16, x23, x8    // mov rdx, [r14 + WI_JIT_FUNCS + rax + WJF_ENTRY_PTR]
    add x16, x16, #151552
    ldr x2, [x16, #256]
    cbz x2, wasm_jit_compile_module.rc_invalidate
    sub x2, x2, x24
    add x16, x19, x21, lsl #3    // mov eax, [rbx + WC_CALLS + r12 * 8 + WCP_PATCH_OFF]
    add x16, x16, #2260992
    ldr w8, [x16, #72]
    call wj_patch32
    b wasm_jit_compile_module.rc_next
wasm_jit_compile_module.rc_invalidate:
    add x16, x19, x21, lsl #2    // mov eax, [rbx + WC_FN_CALLER + r12 * 4]
    add x16, x16, #2785280
    ldr w8, [x16, #72]
    lsl w8, w8, #5
    add x16, x23, x8    // mov qword [r14 + WI_JIT_FUNCS + rax + WJF_ENTRY_PTR], 0
    add x16, x16, #151552
    str xzr, [x16, #256]
    add x16, x23, x8    // mov dword [r14 + WI_JIT_FUNCS + rax + WJF_FLAGS], 0
    add x16, x16, #151552
    str wzr, [x16, #268]
wasm_jit_compile_module.rc_next:
    add w21, w21, #1
    b wasm_jit_compile_module.rc_loop

wasm_jit_compile_module.count_compiled:
    mov w22, #0
    mov w21, #0
wasm_jit_compile_module.cc_loop:
    ldr w15, [x23, #64]    // cmp r12d, [r14 + WI_FUNC_CNT]
    cmp w21, w15
    b.hs wasm_jit_compile_module.flip_rx
    mov w8, w21
    lsl w8, w8, #5
    // cmp qword [r14 + WI_JIT_FUNCS + rax + WJF_ENTRY_PTR], 0
    add x16, x23, x8
    add x16, x16, #151552
    ldr x14, [x16, #256]
    cbz x14, wasm_jit_compile_module.cc_next
    add w22, w22, #1
wasm_jit_compile_module.cc_next:
    add w21, w21, #1
    b wasm_jit_compile_module.cc_loop

wasm_jit_compile_module.flip_rx:
    cbz w22, wasm_jit_compile_module.none_compiled

// Step 4: Strict W^X flip to PROT_READ | PROT_EXEC (ZERO RWX!)
    mov x0, x24
    mov w1, #0x1000000    // mov rsi, WJIT_BUF_CAP
    mov w2, #5    // mov edx, PROT_RX
    call sys_mprotect
    cmp x8, #0
    b.mi wasm_jit_compile_module.none_compiled

    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    str w8, [x23, #120]    // mov [r14 + WI_JIT_CODE_LEN], eax
    str w22, [x23, #124]    // mov [r14 + WI_JIT_COMPILED], r13d

    mov w8, w22
    adrp x16, g_wasm_jit_compiled_cnt
    ldr x14, [x16, :lo12:g_wasm_jit_compiled_cnt]
    add x14, x14, x8
    str x14, [x16, :lo12:g_wasm_jit_compiled_cnt]
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    adrp x16, g_wasm_jit_total_bytes
    ldr x14, [x16, :lo12:g_wasm_jit_total_bytes]
    add x14, x14, x8
    str x14, [x16, :lo12:g_wasm_jit_total_bytes]

// Step 5: Register compiled exported functions with DevTools F12 JIT tab
    mov w21, #0
wasm_jit_compile_module.reg_exp:
    ldr w15, [x23, #72]    // cmp r12d, [r14 + WI_EXPORT_CNT]
    cmp w21, w15
    b.hs wasm_jit_compile_module.done_ok
    mov w8, w21
    lsl w8, w8, #5
    add x9, x23, x8    // lea r10, [r14 + WI_EXPORTS + rax]
    add x9, x9, #143360
    add x9, x9, #256
    // cmp dword [r10 + WE_KIND], 0
    ldr w14, [x9, #12]
    cbnz w14, wasm_jit_compile_module.reg_next
    ldr w3, [x9, #16]    // mov ecx, [r10 + WE_IDX]
    ldr w15, [x23, #64]    // cmp ecx, [r14 + WI_FUNC_CNT]
    cmp w3, w15
    b.hs wasm_jit_compile_module.reg_next
    lsl w3, w3, #5
    add x10, x23, x3    // lea r11, [r14 + WI_JIT_FUNCS + rcx]
    add x10, x10, #151552
    add x10, x10, #256
    // cmp qword [r11 + WJF_ENTRY_PTR], 0
    ldr x14, [x10]
    cbz x14, wasm_jit_compile_module.reg_next

    ldr x0, [x9]    // mov rdi, [r10 + WE_NAME_PTR]
    ldr w1, [x9, #8]    // mov esi, [r10 + WE_NAME_LEN]
    ldr x2, [x10]    // mov rdx, [r11 + WJF_ENTRY_PTR]
    ldr w3, [x10, #8]    // mov ecx, [r11 + WJF_CODE_SIZE]
    add x4, x10, #16    // lea r8, [r11 + WJF_CALL_COUNT]
    add x5, x10, #24    // lea r9, [r11 + WJF_LAST_US]
    call js_jit_register_wasm
wasm_jit_compile_module.reg_next:
    add w21, w21, #1
    b wasm_jit_compile_module.reg_exp

wasm_jit_compile_module.done_ok:
    mov x0, x19
    movz w1, #0x9000    // mov rsi, WC_SIZE
    movk w1, #0x2e, lsl #16
    call mem_free_pages
    mov w8, w22
    b wasm_jit_compile_module.epilogue

wasm_jit_compile_module.none_compiled:
    mov x0, x23
    call wasm_jit_free_module
wasm_jit_compile_module.fail_early:
    mov x0, x19
    movz w1, #0x9000    // mov rsi, WC_SIZE
    movk w1, #0x2e, lsl #16
    call mem_free_pages
wasm_jit_compile_module.fail_no_ctx:
    mov w8, #0
wasm_jit_compile_module.epilogue:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
wasm_jit_compile_module.ret0:
    mov w8, #0
    return

// ============================================================================
// wasm_jit_call(rdi=wasm_mod_ptr, esi=func_idx, rdx=args_qword_ptr,
//               ecx=argc, r8=ret_out_ptr) -> rax (1=ran via JIT, 0=fallback)
// ============================================================================
wasm_jit_call:
    adrp x16, g_wasm_jit_enabled
    ldr w14, [x16, :lo12:g_wasm_jit_enabled]
    cbz w14, wasm_jit_call.fallback_fast
    cbz x0, wasm_jit_call.fallback_fast
    ldr w15, [x0, #64]    // cmp esi, [rdi + WI_FUNC_CNT]
    cmp w1, w15
    b.hs wasm_jit_call.fallback_fast

    mov w8, w1
    lsl w8, w8, #5
    add x5, x0, x8    // lea r9, [rdi + WI_JIT_FUNCS + rax]
    add x5, x5, #151552
    add x5, x5, #256
    ldr x9, [x5]    // mov r10, [r9 + WJF_ENTRY_PTR]
    cbz x9, wasm_jit_call.fallback_fast

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
    str x5, [x20, #-48]
    str x4, [x20, #-56]
    str x1, [x20, #-64]
    str x2, [x20, #-80]
    str x3, [x20, #-88]
    str x9, [x20, #-96]

    mov x23, x0
    str wzr, [x23, #152]    // mov dword [r14 + WI_EXIT_FLAG], 0
    call sys_now_us
    str x8, [x20, #-72]

    mov x19, x28

    ldr x2, [x20, #-80]
    ldr x3, [x20, #-88]
    mov w8, #0
wasm_jit_call.push_args:
    cmp w8, w3
    b.hs wasm_jit_call.invoke
    ldr x14, [x2, x8, lsl #3]
    str x14, [x28, #-8]!
    add w8, w8, #1
    b wasm_jit_call.push_args

wasm_jit_call.invoke:
    ldr x21, [x23, #24]    // mov r12, [r14 + WI_MEM_PTR]
    ldr x22, [x23, #32]    // mov r13, [r14 + WI_MEM_LEN]
    ldr x8, [x20, #-96]
    callr x8

    mov x28, x19
    mov x21, x8
    mov w22, w2

    call sys_now_us
    ldr x15, [x20, #-72]
    sub x8, x8, x15
    ldr x5, [x20, #-48]
    mov x12, #1    // lock inc qword [r9 + WJF_CALL_COUNT]
    add x16, x5, #16
.Lt29:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt29
    dmb ish
    str x8, [x5, #24]    // mov [r9 + WJF_LAST_US], rax
    adrp x16, g_wasm_jit_last_us
    str x8, [x16, :lo12:g_wasm_jit_last_us]

// Check clean WASI proc_exit first!
    // cmp dword [r14 + WI_EXIT_FLAG], 0
    ldr w14, [x23, #152]
    cbz w14, wasm_jit_call.chk_trap
    ldr x4, [x20, #-56]
    cbz x4, wasm_jit_call.ret_ok
    ldr w8, [x23, #156]    // mov eax, [r14 + WI_EXIT_CODE]
    sxtw x8, w8
    str x8, [x4]
    b wasm_jit_call.ret_ok

wasm_jit_call.chk_trap:
    cbnz w22, wasm_jit_call.fallback

    ldr x4, [x20, #-56]
    cbz x4, wasm_jit_call.ret_ok
    ldr x8, [x20, #-64]
    lsl w8, w8, #5
    add x16, x23, x8    // mov ecx, [r14 + WI_FUNCS + rax + WF_TYPE_IDX]
    ldr w3, [x16, #8448]
    lsl w3, w3, #5
    add x9, x23, x3    // lea r10, [r14 + WI_TYPES + rcx]
    add x9, x9, #256
    // cmp dword [r10 + WT_RES_CNT], 0
    ldr w14, [x9, #4]
    cbz w14, wasm_jit_call.ret_zero
    ldrb w14, [x9, #24]    // cmp byte [r10 + WT_FIRST_RESULT], 0x7F
    cmp w14, #127
    b.ne wasm_jit_call.store_raw
    sxtw x21, w21
wasm_jit_call.store_raw:
    str x21, [x4]
    b wasm_jit_call.ret_ok
wasm_jit_call.ret_zero:
    str xzr, [x4]
wasm_jit_call.ret_ok:
    mov w8, #1
    b wasm_jit_call.done

wasm_jit_call.fallback:
    mov w8, #0
wasm_jit_call.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

wasm_jit_call.fallback_fast:
    mov w8, #0
    return

// ============================================================================
// Multi-Threaded Scanline Helper (Safe with threads_parallel_for + WASM JIT)
// ============================================================================

wasm_jit_parallel_rows:
    str x20, [x28, #-8]!
    mov x20, x28
    sub x28, x28, #32    // sub rsp, WPR_SIZE
    str x0, [x28]    // mov [rsp + WPR_MOD], rdi
    str w1, [x28, #8]    // mov [rsp + WPR_FN_IDX], esi
    str x4, [x28, #16]    // mov [rsp + WPR_EXTRA_PTR], r8
    str w5, [x28, #24]    // mov [rsp + WPR_EXTRA_CNT], r9d

    mov w0, w2
    mov w1, w3
    adrp x2, wasm_jit_parallel_rows.row_worker
    add x2, x2, :lo12:wasm_jit_parallel_rows.row_worker
    mov x3, x28
    call threads_parallel_for

    add x28, x28, #32    // add rsp, WPR_SIZE
    ldr x20, [x28], #8
    return

wasm_jit_parallel_rows.row_worker:
    str x19, [x28, #-8]!
    sub x28, x28, #80
    mov x19, x2
    sxtw x8, w0
    str x8, [x28]
    sxtw x8, w1
    str x8, [x28, #8]
    ldr w3, [x19, #24]    // mov ecx, [rbx + WPR_EXTRA_CNT]
    cmp w3, #6
    b.ls wasm_jit_parallel_rows.rw_cp
    mov w3, #6
wasm_jit_parallel_rows.rw_cp:
    ldr x4, [x19, #16]    // mov r8, [rbx + WPR_EXTRA_PTR]
    mov w8, #0
wasm_jit_parallel_rows.rw_l:
    cmp w8, w3
    b.hs wasm_jit_parallel_rows.rw_go
    ldr x5, [x4, x8, lsl #3]
    add x16, x28, x8, lsl #3
    str x5, [x16, #16]
    add w8, w8, #1
    b wasm_jit_parallel_rows.rw_l
wasm_jit_parallel_rows.rw_go:
    add w3, w3, #2
    ldr x0, [x19]    // mov rdi, [rbx + WPR_MOD]
    ldr w1, [x19, #8]    // mov esi, [rbx + WPR_FN_IDX]
    mov x2, x28
    add x4, x28, #64
    call wasm_jit_call
    add x28, x28, #80
    ldr x19, [x28], #8
    return
