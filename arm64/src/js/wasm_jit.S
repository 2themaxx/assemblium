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

wj_patch32:
    add w3, w8, #4
    sub w2, w2, w3
    ldr x4, [x19, #8]    // mov r8, [rbx + WC_CODE]
    str w2, [x4, x8]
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
wj_emit_call_abs:
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #184
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit8
    mov w14, #255
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #208
    bfi x8, x14, #0, #8
    call wj_emit1
    return

// wj_emit_unary_helper(rax=helper_addr): mov rdi, [rsp]; call helper; mov [rsp], rax
wj_emit_unary_helper:
    str x8, [x28, #-8]!
// mov rdi, [rsp] = 48 8B 3C 24
    movz w8, #0x8b48
    movk w8, #0x243c, lsl #16
    call wj_emit4
    ldr x8, [x28], #8
    call wj_emit_call_abs
// mov [rsp], rax = 48 89 04 24
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    return

// wj_emit_unary_trap_helper(rax=helper_addr): mov rdi, [rsp]; call helper; test edx, edx; jnz trap; mov [rsp], rax
wj_emit_unary_trap_helper:
    str x8, [x28, #-8]!
    movz w8, #0x8b48
    movk w8, #0x243c, lsl #16
    call wj_emit4
    ldr x8, [x28], #8
    call wj_emit_call_abs
// test edx, edx; jnz trap = 85 D2 0F 85 <rel32>
    movz w8, #0xd285
    movk w8, #0x850f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    return

// wj_emit_bin_helper(rax=helper_addr): pop rsi; mov rdi, [rsp]; call helper; mov [rsp], rax
wj_emit_bin_helper:
    str x8, [x28, #-8]!
    mov w14, #94    // pop rsi
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8b48    // mov rdi, [rsp]
    movk w8, #0x243c, lsl #16
    call wj_emit4
    ldr x8, [x28], #8
    call wj_emit_call_abs
    movz w8, #0x8948    // mov [rsp], rax
    movk w8, #0x2404, lsl #16
    call wj_emit4
    return

// wj_emit_bin_trap_helper(rax=helper_addr): pop rsi; mov rdi, [rsp]; call helper; test edx, edx; jnz trap; mov [rsp], rax
wj_emit_bin_trap_helper:
    str x8, [x28, #-8]!
    mov w14, #94
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8b48
    movk w8, #0x243c, lsl #16
    call wj_emit4
    ldr x8, [x28], #8
    call wj_emit_call_abs
    movz w8, #0xd285
    movk w8, #0x850f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    return

wj_emit_add_rsp:
    cbz w8, wj_emit_add_rsp.done
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    cmp w8, #127
    b.hi wj_emit_add_rsp.d32
    str x8, [x28, #-8]!
    mov w14, #131
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #196
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit1
    return
wj_emit_add_rsp.d32:
    str x8, [x28, #-8]!
    mov w14, #129
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #196
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
wj_emit_add_rsp.done:
    return

wj_emit_local_get:
    add w8, w8, #1
    mov w13, #-8
    mul w8, w8, w13
    str x8, [x28, #-8]!
    mov w14, #255
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    cmn w8, #128
    b.lt wj_emit_local_get.d32
    str x8, [x28, #-8]!
    mov w14, #117
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit1
    return
wj_emit_local_get.d32:
    str x8, [x28, #-8]!
    mov w14, #181
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    return

wj_emit_local_set:
    add w8, w8, #1
    mov w13, #-8
    mul w8, w8, w13
    str x8, [x28, #-8]!
    mov w14, #143
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    cmn w8, #128
    b.lt wj_emit_local_set.d32
    str x8, [x28, #-8]!
    mov w14, #69
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit1
    return
wj_emit_local_set.d32:
    str x8, [x28, #-8]!
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    return

wj_emit_local_tee:
    add w8, w8, #1
    mov w13, #-8
    mul w8, w8, w13
    str x8, [x28, #-8]!
    movz w8, #0x8b48
    movk w8, #0x2404, lsl #16
    call wj_emit4
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    cmn w8, #128
    b.lt wj_emit_local_tee.d32
    str x8, [x28, #-8]!
    mov w14, #69
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit1
    return
wj_emit_local_tee.d32:
    str x8, [x28, #-8]!
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    return

wj_emit_i32_cmp:
    str x8, [x28, #-8]!
    movz w8, #0x8b59
    movk w8, #0x2414, lsl #16
    call wj_emit4
    movz w8, #0xc031
    movk w8, #0xca39, lsl #16
    call wj_emit4
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    return

wj_emit_i64_cmp:
    str x8, [x28, #-8]!
    mov w14, #89
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8b48
    movk w8, #0x2414, lsl #16
    call wj_emit4
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #57
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #202
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    return

wj_emit_f32_bin:
    str x8, [x28, #-8]!
    movz w8, #0xff3
    movk w8, #0x4410, lsl #16
    call wj_emit4
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #8
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #243
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8348
    movk w8, #0x8c4, lsl #16
    call wj_emit4
    movz w8, #0xf66
    movk w8, #0xc07e, lsl #16
    call wj_emit4
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    return

wj_emit_f64_bin:
    str x8, [x28, #-8]!
    movz w8, #0xff2
    movk w8, #0x4410, lsl #16
    call wj_emit4
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #8
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #242
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8348
    movk w8, #0x8c4, lsl #16
    call wj_emit4
    movz w8, #0xff2
    movk w8, #0x411, lsl #16
    call wj_emit4
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    return

wj_emit_mem_bounds:
    str x3, [x28, #-8]!
    cbz w8, wj_emit_mem_bounds.no_off
    str x8, [x28, #-8]!
    mov w14, #185
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #1
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call wj_emit1
wj_emit_mem_bounds.no_off:
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #141
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x3, [x28], #8
    bfi x8, x3, #0, #8
    call wj_emit1
    mov w14, #76
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #57
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #233
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #135
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
    return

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
    mov w14, #144
    strb w14, [x2, x3]
    add w3, w3, #1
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

// push rbp; mov rbp, rsp
    mov w14, #85
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #229
    bfi x8, x14, #0, #8
    call wj_emit1

// Reserve stack space for args[param_cnt] (16-byte aligned, min 16 bytes)
    mov w8, w22
    lsl w8, w8, #3
    add w8, w8, #15
    and w8, w8, #0xfffffff0
    cbnz w8, wj_emit_import_trampoline.sub_ok
    mov w8, #16
wj_emit_import_trampoline.sub_ok:
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #129
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #236    // sub rsp, imm32
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4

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
    add w8, w8, #16
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133    // mov rax, [rbp + disp32]
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    mov w8, w3
    lsl w8, w8, #3
    str x8, [x28, #-8]!
// mov [rsp + disp32], rax = 48 89 84 24 <disp32>
    movz w8, #0x8948
    movk w8, #0x2484, lsl #16
    call wj_emit4
    ldr x8, [x28], #8
    call wj_emit4
    ldr x3, [x28], #8
    add w3, w3, #1
    b wj_emit_import_trampoline.cp_p

wj_emit_import_trampoline.call_rt:
// mov rdi, r14 = 4C 89 F7
    mov w14, #76
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #247
    bfi x8, x14, #0, #8
    call wj_emit1
// mov esi, imp_idx = BE <imm32>
    mov w14, #190
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, w24
    call wj_emit4
// mov rdx, rsp = 48 89 E2
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #226
    bfi x8, x14, #0, #8
    call wj_emit1
// mov ecx, param_cnt = B9 <imm32>
    mov w14, #185
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, w22
    call wj_emit4
// call wj_rt_import_call
    adrp x8, wj_rt_import_call
    add x8, x8, :lo12:wj_rt_import_call
    call wj_emit_call_abs
// mov rsp, rbp; pop rbp; ret = 48 89 EC 5D C3
    movz w8, #0x8948
    movk w8, #0x5dec, lsl #16
    call wj_emit4
    mov w14, #195
    bfi x8, x14, #0, #8
    call wj_emit1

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
    mov w14, #144
    strb w14, [x2, x3]
    add w3, w3, #1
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

// Function Prologue
    mov w14, #85
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #229
    bfi x8, x14, #0, #8
    call wj_emit1

    ldr w8, [x19, #44]    // mov eax, [rbx + WC_FN_TOTAL_LOC]
    lsl w8, w8, #3
    add w8, w8, #15
    and w8, w8, #0xfffffff0
    cbz w8, wj_compile_func.no_sub_rsp
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #129
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #236
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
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
    add w8, w8, #16
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    mov w8, w21
    add w8, w8, #1
    mov w13, #-8
    mul w8, w8, w13
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    add w21, w21, #1
    b wj_compile_func.cp_param

wj_compile_func.zero_extra:
    ldr w22, [x19, #44]    // mov r13d, [rbx + WC_FN_TOTAL_LOC]
    cmp w21, w22
    b.hs wj_compile_func.push_fn_ctrl
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
wj_compile_func.z_loop:
    cmp w21, w22
    b.hs wj_compile_func.push_fn_ctrl
    mov w8, w21
    add w8, w8, #1
    mov w13, #-8
    mul w8, w8, w13
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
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
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #132
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    str w8, [x20, #16]    // mov [rbp + WCF_ELSE_PATCH], eax
    mov w8, #0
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
    mov w14, #233
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    str w8, [x20, #20]    // mov [rbp + WCF_END_PATCH], eax
    mov w8, #0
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
    mov w14, #233
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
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
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
    b wj_compile_func.ret_ep
wj_compile_func.ret_void:
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
wj_compile_func.ret_ep:
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #210
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #233
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
    mov w8, #0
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
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #132
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w10, [x19, #16]    // mov r11d, [rbx + WC_LEN]
    mov w8, #0
    call wj_emit4
    // cmp dword [rbx + WC_FN_RES_ARITY], 0
    ldr w14, [x19, #40]
    cbz w14, wj_compile_func.brf_void
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
    b wj_compile_func.brf_go
wj_compile_func.brf_void:
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
wj_compile_func.brf_go:
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #210
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #233
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
    mov w8, #0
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
    mov w14, #233
    bfi x8, x14, #0, #8
    call wj_emit1
    b wj_compile_func.br_emit_target

wj_compile_func.br_fast_cond:
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    b wj_compile_func.br_emit_target

wj_compile_func.br_unwind:
    mov w10, #-1
    cbz w9, wj_compile_func.bru_do
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #132
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w10, [x19, #16]    // mov r11d, [rbx + WC_LEN]
    mov w8, #0
    call wj_emit4
wj_compile_func.bru_do:
    cbz w4, wj_compile_func.bru_nores
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
wj_compile_func.bru_nores:
    mov w8, w5
    lsl w8, w8, #3
    call wj_emit_add_rsp
    cbz w4, wj_compile_func.bru_jmp
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
wj_compile_func.bru_jmp:
    mov w14, #233
    bfi x8, x14, #0, #8
    call wj_emit1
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
    mov w8, #0
    call wj_emit4
    return
wj_compile_func.bwr_loop:
    ldr w8, [x20, #12]    // mov eax, [rbp + WCF_START_OFF]
    ldr w3, [x19, #16]    // mov ecx, [rbx + WC_LEN]
    add w3, w3, #4
    sub w8, w8, w3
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
// pop rax (index in eax)
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
// cmp eax, count = 3D <imm32>
    mov w14, #61
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, w9
    call wj_emit4
// jb +5 = 72 05
    mov w14, #114
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #5
    bfi x8, x14, #0, #8
    call wj_emit1
// mov eax, count = B8 <imm32>
    mov w14, #184
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, w9
    call wj_emit4
// lea rcx, [rip + 9] = 48 8D 0D 09 00 00 00
    movz w8, #0x8d48
    movk w8, #0x90d, lsl #16
    call wj_emit4
    mov w8, #0
    call wj_emit1
    mov w8, #0
    call wj_emit1
    mov w8, #0
    call wj_emit1
// movsxd rax, dword [rcx + rax*4] = 48 63 04 81 (4B)
    movz w8, #0x6348
    movk w8, #0x8104, lsl #16
    call wj_emit4
// add rax, rcx = 48 01 C8 (3B)
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #1
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #200
    bfi x8, x14, #0, #8
    call wj_emit1
// jmp rax = FF E0 (2B)  --> 4 + 3 + 2 = 9 bytes after lea!
    mov w14, #255
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #224
    bfi x8, x14, #0, #8
    call wj_emit1

// Reserve (count + 1) * 4 bytes for relative offset table
    ldr w4, [x19, #16]    // mov r8d, [rbx + WC_LEN]  ; table_base
    mov w10, #0
wj_compile_func.brt_res:
    cmp w10, w9
    b.hi wj_compile_func.brt_stubs
    mov w8, #0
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
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
    b wj_compile_func.brt_rf_ep
wj_compile_func.brt_rf_void:
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
wj_compile_func.brt_rf_ep:
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #210
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #233
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
    mov w8, #0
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
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
wj_compile_func.brt_u_nores:
    str x2, [x28, #-8]!
    mov w8, w5
    lsl w8, w8, #3
    call wj_emit_add_rsp
    ldr x2, [x28], #8
    cbz w2, wj_compile_func.brt_jmp_only
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
wj_compile_func.brt_jmp_only:
    mov w14, #233
    bfi x8, x14, #0, #8
    call wj_emit1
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
    mov w14, #232
    bfi x8, x14, #0, #8
    call wj_emit1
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
    mov w8, #0
    call wj_emit4

    cbz w5, wj_compile_func.call_chk_trap
    mov w8, w5
    lsl w8, w8, #3
    call wj_emit_add_rsp

wj_compile_func.call_chk_trap:
    movz w8, #0xd285    // test edx, edx; jnz trap
    movk w8, #0x850f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4

    cbz w10, wj_compile_func.call_sp
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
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

// pop rsi (elem_idx); mov rdi, r14; mov edx, type_idx; call wj_rt_check_indirect
    mov w14, #94    // pop rsi
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #76
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #247    // mov rdi, r14
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #186    // mov edx, expected_type_idx
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, w9
    call wj_emit4
    adrp x8, wj_rt_check_indirect
    add x8, x8, :lo12:wj_rt_check_indirect
    call wj_emit_call_abs
// test rax, rax; jz trap = 48 85 C0 0F 84 <rel32>
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #133
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #132
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
// call rax = FF D0
    mov w14, #255
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #208
    bfi x8, x14, #0, #8
    call wj_emit1

    cbz w5, wj_compile_func.ci_chk_trap
    mov w8, w5
    lsl w8, w8, #3
    call wj_emit_add_rsp
wj_compile_func.ci_chk_trap:
    movz w8, #0xd285
    movk w8, #0x850f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4

    cbz w10, wj_compile_func.ci_sp
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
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
    adrp x1, wj_drop
    add x1, x1, :lo12:wj_drop
    mov w3, #4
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
    adrp x1, wj_select
    add x1, x1, :lo12:wj_select
    mov w3, #10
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
    str x8, [x28, #-8]!
    mov w14, #73
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #134
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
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
    str x8, [x28, #-8]!
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #73
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #134
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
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
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    mov w3, #4
    call wj_emit_mem_bounds
    movz w8, #0x8b41
    movk w8, #0x404, lsl #16
    call wj_emit4
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_load:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    mov w3, #8
    call wj_emit_mem_bounds
    movz w8, #0x8b49
    movk w8, #0x404, lsl #16
    call wj_emit4
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_load8_u:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    mov w3, #1
    call wj_emit_mem_bounds
    movz w8, #0xf41
    movk w8, #0x4b6, lsl #16
    call wj_emit4
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_load8_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    mov w3, #1
    call wj_emit_mem_bounds
    movz w8, #0xf41
    movk w8, #0x4be, lsl #16
    call wj_emit4
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_load16_u:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    mov w3, #2
    call wj_emit_mem_bounds
    movz w8, #0xf41
    movk w8, #0x4b7, lsl #16
    call wj_emit4
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_load16_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    mov w3, #2
    call wj_emit_mem_bounds
    movz w8, #0xf41
    movk w8, #0x4bf, lsl #16
    call wj_emit4
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_load8_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    mov w3, #1
    call wj_emit_mem_bounds
    movz w8, #0xf49
    movk w8, #0x4be, lsl #16
    call wj_emit4
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_load16_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    mov w3, #2
    call wj_emit_mem_bounds
    movz w8, #0xf49
    movk w8, #0x4bf, lsl #16
    call wj_emit4
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_load32_s:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #4
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    mov w3, #4
    call wj_emit_mem_bounds
    movz w8, #0x6349
    movk w8, #0x404, lsl #16
    call wj_emit4
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.emit_store_head:
    movz w8, #0x585a
    movk w8, #0xc089, lsl #16
    call wj_emit4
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
    movz w8, #0x8941
    movk w8, #0x414, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i64_store:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    call wj_compile_func.emit_store_head
    ldr x8, [x28], #8
    mov w3, #8
    call wj_emit_mem_bounds
    movz w8, #0x8949
    movk w8, #0x414, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_store8:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    call wj_compile_func.emit_store_head
    ldr x8, [x28], #8
    mov w3, #1
    call wj_emit_mem_bounds
    movz w8, #0x8841
    movk w8, #0x414, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_store16:
    call wj_compile_func.parse_memarg
    str x8, [x28, #-8]!
    call wj_compile_func.emit_store_head
    ldr x8, [x28], #8
    mov w3, #2
    call wj_emit_mem_bounds
    mov w14, #102
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8941
    movk w8, #0x414, lsl #16
    call wj_emit4
    b wj_compile_func.bc_loop

wj_compile_func.op_mem_size:
    cmp x21, x22
    b.hs wj_compile_func.fail
    add x21, x21, #1
    movz w8, #0x8b41    // mov eax, [r14 + WI_MEM_PAGES]
    movk w8, #0x3046, lsl #16
    call wj_emit4
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_mem_grow:
    cmp x21, x22
    b.hs wj_compile_func.fail
    add x21, x21, #1
// mov esi, [rsp]; mov rdi, r14; call wj_rt_mem_grow; mov [rsp], rax
    mov w14, #139
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #52
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #36
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #76
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #247
    bfi x8, x14, #0, #8
    call wj_emit1
    adrp x8, wj_rt_mem_grow
    add x8, x8, :lo12:wj_rt_mem_grow
    call wj_emit_call_abs
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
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
// pop rcx (n); pop rdx (src); pop rsi (dst); mov rdi, r14; call wj_rt_mem_copy
    mov w14, #89
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #90
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #94
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #76
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #247
    bfi x8, x14, #0, #8
    call wj_emit1
    adrp x8, wj_rt_mem_copy
    add x8, x8, :lo12:wj_rt_mem_copy
    call wj_emit_call_abs
// test eax, eax; jnz trap = 85 C0 0F 85 <rel32>
    movz w8, #0xc085
    movk w8, #0x850f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
    ldr w14, [x19, #24]    // sub dword [rbx + WC_SP_DEPTH], 3
    sub w14, w14, #3
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.fc_mem_fill:
    cmp x21, x22
    b.hs wj_compile_func.fail
    add x21, x21, #1
// pop rcx (n); pop rdx (val); pop rsi (dst); mov rdi, r14; call wj_rt_mem_fill
    mov w14, #89
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #90
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #94
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #76
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #247
    bfi x8, x14, #0, #8
    call wj_emit1
    adrp x8, wj_rt_mem_fill
    add x8, x8, :lo12:wj_rt_mem_fill
    call wj_emit_call_abs
    movz w8, #0xc085
    movk w8, #0x850f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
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
// pop r8 (n); pop rcx (src); pop rdx (dst); mov rdi, r14; mov esi, data_idx; call wj_rt_mem_init
    mov w14, #65
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #88    // pop r8
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #89    // pop rcx
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #90    // pop rdx
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #76
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #247    // mov rdi, r14
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #190    // mov esi, data_idx
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, w9
    call wj_emit4
    adrp x8, wj_rt_mem_init
    add x8, x8, :lo12:wj_rt_mem_init
    call wj_emit_call_abs
    movz w8, #0xc085
    movk w8, #0x850f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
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
    mov w14, #76
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #247
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #190
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, w9
    call wj_emit4
    adrp x8, wj_rt_data_drop
    add x8, x8, :lo12:wj_rt_data_drop
    call wj_emit_call_abs
    movz w8, #0xc085
    movk w8, #0x850f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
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
    str x8, [x28, #-8]!
    mov w14, #184
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.c_zero:
    mov w14, #106
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, #0
    call wj_emit1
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
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #184
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit8
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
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
    str x8, [x28, #-8]!
    mov w14, #184
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit4
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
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
    str x8, [x28, #-8]!
    mov w14, #72
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #184
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr x8, [x28], #8
    call wj_emit8
    mov w14, #80
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w14, [x19, #24]    // inc dword [rbx + WC_SP_DEPTH]
    add w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- Comparisons ----
wj_compile_func.op_i32_eqz:
    adrp x1, wj_i32_eqz
    add x1, x1, :lo12:wj_i32_eqz
    mov w3, #13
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
    adrp x1, wj_i64_eqz
    add x1, x1, :lo12:wj_i64_eqz
    mov w3, #14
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
    adrp x1, wj_f32_eq
    add x1, x1, :lo12:wj_f32_eq
    mov w3, #29
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_ne:
    adrp x1, wj_f32_ne
    add x1, x1, :lo12:wj_f32_ne
    mov w3, #29
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_lt:
    adrp x1, wj_f32_lt
    add x1, x1, :lo12:wj_f32_lt
    mov w3, #24
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_gt:
    adrp x1, wj_f32_gt
    add x1, x1, :lo12:wj_f32_gt
    mov w3, #24
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_le:
    adrp x1, wj_f32_le
    add x1, x1, :lo12:wj_f32_le
    mov w3, #24
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_ge:
    adrp x1, wj_f32_ge
    add x1, x1, :lo12:wj_f32_ge
    mov w3, #24
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_f64_eq:
    adrp x1, wj_f64_eq
    add x1, x1, :lo12:wj_f64_eq
    mov w3, #30
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_ne:
    adrp x1, wj_f64_ne
    add x1, x1, :lo12:wj_f64_ne
    mov w3, #30
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_lt:
    adrp x1, wj_f64_lt
    add x1, x1, :lo12:wj_f64_lt
    mov w3, #25
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_gt:
    adrp x1, wj_f64_gt
    add x1, x1, :lo12:wj_f64_gt
    mov w3, #25
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_le:
    adrp x1, wj_f64_le
    add x1, x1, :lo12:wj_f64_le
    mov w3, #25
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_ge:
    adrp x1, wj_f64_ge
    add x1, x1, :lo12:wj_f64_ge
    mov w3, #25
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
    adrp x1, wj_i32_add
    add x1, x1, :lo12:wj_i32_add
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_sub:
    adrp x1, wj_i32_sub
    add x1, x1, :lo12:wj_i32_sub
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_mul:
    adrp x1, wj_i32_mul
    add x1, x1, :lo12:wj_i32_mul
    mov w3, #11
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_and:
    adrp x1, wj_i32_and
    add x1, x1, :lo12:wj_i32_and
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_or:
    adrp x1, wj_i32_or
    add x1, x1, :lo12:wj_i32_or
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_xor:
    adrp x1, wj_i32_xor
    add x1, x1, :lo12:wj_i32_xor
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_shl:
    adrp x1, wj_i32_shl
    add x1, x1, :lo12:wj_i32_shl
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_shr_s:
    adrp x1, wj_i32_shr_s
    add x1, x1, :lo12:wj_i32_shr_s
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_shr_u:
    adrp x1, wj_i32_shr_u
    add x1, x1, :lo12:wj_i32_shr_u
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_rotl:
    adrp x1, wj_i32_rotl
    add x1, x1, :lo12:wj_i32_rotl
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_rotr:
    adrp x1, wj_i32_rotr
    add x1, x1, :lo12:wj_i32_rotr
    mov w3, #10
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_div_s:
    movz w8, #0x8b59
    movk w8, #0x2404, lsl #16
    call wj_emit4
    movz w8, #0xc985
    movk w8, #0x840f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
    mov w14, #61
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, #0x80000000
    call wj_emit4
    movz w8, #0x975
    movk w8, #0xf983, lsl #16
    call wj_emit4
    movz w8, #0xfff
    movk w8, #0x84, lsl #16
    call wj_emit1
    mov w14, #15
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #132
    bfi x8, x14, #0, #8
    call wj_emit1
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
    movz w8, #0xf799
    movk w8, #0x89f9, lsl #16
    call wj_emit4
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_div_u:
    movz w8, #0x8b59
    movk w8, #0x2404, lsl #16
    call wj_emit4
    movz w8, #0xc985
    movk w8, #0x840f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
    movz w8, #0xd231
    movk w8, #0xf1f7, lsl #16
    call wj_emit4
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2404, lsl #16
    call wj_emit4
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_rem_s:
    movz w8, #0x8b59
    movk w8, #0x2404, lsl #16
    call wj_emit4
    movz w8, #0xc985
    movk w8, #0x840f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
    mov w14, #61
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, #0x80000000
    call wj_emit4
    movz w8, #0x975
    movk w8, #0xf983, lsl #16
    call wj_emit4
    movz w8, #0x75ff
    movk w8, #0x3104, lsl #16
    call wj_emit4
    movz w8, #0xebd2
    movk w8, #0x5, lsl #16
    call wj_emit1
    mov w14, #235
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #5
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0xf799
    movk w8, #0x89f9, lsl #16
    call wj_emit4
    mov w14, #210
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2414, lsl #16
    call wj_emit4
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

wj_compile_func.op_i32_rem_u:
    movz w8, #0x8b59
    movk w8, #0x2404, lsl #16
    call wj_emit4
    movz w8, #0xc985
    movk w8, #0x840f, lsl #16
    call wj_emit4
    ldr w8, [x19, #16]    // mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov w8, #0
    call wj_emit4
    movz w8, #0xd231
    movk w8, #0xf1f7, lsl #16
    call wj_emit4
    mov w14, #137
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #210
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x2414, lsl #16
    call wj_emit4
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
    adrp x1, wj_i64_add
    add x1, x1, :lo12:wj_i64_add
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_sub:
    adrp x1, wj_i64_sub
    add x1, x1, :lo12:wj_i64_sub
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_mul:
    adrp x1, wj_i64_mul
    add x1, x1, :lo12:wj_i64_mul
    mov w3, #13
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
    adrp x1, wj_i64_and
    add x1, x1, :lo12:wj_i64_and
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_or:
    adrp x1, wj_i64_or
    add x1, x1, :lo12:wj_i64_or
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_xor:
    adrp x1, wj_i64_xor
    add x1, x1, :lo12:wj_i64_xor
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_shl:
    adrp x1, wj_i64_shl
    add x1, x1, :lo12:wj_i64_shl
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_shr_s:
    adrp x1, wj_i64_shr_s
    add x1, x1, :lo12:wj_i64_shr_s
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_shr_u:
    adrp x1, wj_i64_shr_u
    add x1, x1, :lo12:wj_i64_shr_u
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_rotl:
    adrp x1, wj_i64_rotl
    add x1, x1, :lo12:wj_i64_rotl
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_rotr:
    adrp x1, wj_i64_rotr
    add x1, x1, :lo12:wj_i64_rotr
    mov w3, #5
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- f32 Arithmetic ----
wj_compile_func.op_f32_abs:
    adrp x1, wj_f32_abs
    add x1, x1, :lo12:wj_f32_abs
    mov w3, #14
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_f32_neg:
    adrp x1, wj_f32_neg
    add x1, x1, :lo12:wj_f32_neg
    mov w3, #14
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
    adrp x1, wj_f32_sqrt
    add x1, x1, :lo12:wj_f32_sqrt
    mov w3, #10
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
    adrp x1, wj_f32_copysign
    add x1, x1, :lo12:wj_f32_copysign
    mov w3, #21
    call wj_emit_bytes
    ldr w14, [x19, #24]    // dec dword [rbx + WC_SP_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #24]
    b wj_compile_func.bc_loop

// ---- f64 Arithmetic & Conversions ----
wj_compile_func.op_f64_abs:
    adrp x1, wj_f64_abs
    add x1, x1, :lo12:wj_f64_abs
    mov w3, #14
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_f64_neg:
    adrp x1, wj_f64_neg
    add x1, x1, :lo12:wj_f64_neg
    mov w3, #14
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
    adrp x1, wj_f64_sqrt
    add x1, x1, :lo12:wj_f64_sqrt
    mov w3, #10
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
    adrp x1, wj_wrap32
    add x1, x1, :lo12:wj_wrap32
    mov w3, #7
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_sext32:
    adrp x1, wj_sext32
    add x1, x1, :lo12:wj_sext32
    mov w3, #8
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
    adrp x1, wj_cvtsi32_f32
    add x1, x1, :lo12:wj_cvtsi32_f32
    mov w3, #10
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtu32_f32:
    adrp x1, wj_cvtu32_f32
    add x1, x1, :lo12:wj_cvtu32_f32
    mov w3, #13
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtsi64_f32:
    adrp x1, wj_cvtsi64_f32
    add x1, x1, :lo12:wj_cvtsi64_f32
    mov w3, #11
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtu64_f32:
    adrp x8, wj_rt_f32_cvt_u64
    add x8, x8, :lo12:wj_rt_f32_cvt_u64
    call wj_emit_unary_helper
    b wj_compile_func.bc_loop
wj_compile_func.op_demote_f64:
    adrp x1, wj_demote_f64
    add x1, x1, :lo12:wj_demote_f64
    mov w3, #10
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_promote_f32:
    adrp x1, wj_promote_f32
    add x1, x1, :lo12:wj_promote_f32
    mov w3, #10
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_ext8_s:
    adrp x1, wj_i32_ext8_s
    add x1, x1, :lo12:wj_i32_ext8_s
    mov w3, #10
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_i32_ext16_s:
    adrp x1, wj_i32_ext16_s
    add x1, x1, :lo12:wj_i32_ext16_s
    mov w3, #10
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_ext8_s:
    adrp x1, wj_i64_ext8_s
    add x1, x1, :lo12:wj_i64_ext8_s
    mov w3, #9
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_i64_ext16_s:
    adrp x1, wj_i64_ext16_s
    add x1, x1, :lo12:wj_i64_ext16_s
    mov w3, #9
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtsi32_f64:
    adrp x1, wj_cvtsi32_f64
    add x1, x1, :lo12:wj_cvtsi32_f64
    mov w3, #10
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtu32_f64:
    adrp x1, wj_cvtu32_f64
    add x1, x1, :lo12:wj_cvtu32_f64
    mov w3, #13
    call wj_emit_bytes
    b wj_compile_func.bc_loop
wj_compile_func.op_cvtsi64_f64:
    adrp x1, wj_cvtsi64_f64
    add x1, x1, :lo12:wj_cvtsi64_f64
    mov w3, #11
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
    mov w14, #88
    bfi x8, x14, #0, #8
    call wj_emit1
    b wj_compile_func.ft_ok
wj_compile_func.ft_void:
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
wj_compile_func.ft_ok:
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #210
    bfi x8, x14, #0, #8
    call wj_emit1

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
    movz w8, #0x8948
    movk w8, #0x5dec, lsl #16
    call wj_emit4
    mov w14, #195
    bfi x8, x14, #0, #8
    call wj_emit1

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
    mov w14, #186
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w8, #1
    call wj_emit4
    mov w14, #49
    bfi x8, x14, #0, #8
    call wj_emit1
    mov w14, #192
    bfi x8, x14, #0, #8
    call wj_emit1
    movz w8, #0x8948
    movk w8, #0x5dec, lsl #16
    call wj_emit4
    mov w14, #195
    bfi x8, x14, #0, #8
    call wj_emit1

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
