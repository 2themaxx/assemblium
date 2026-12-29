// Translated from src/js/wasm.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/js/wasm.asm - Pure x86-64 WebAssembly (wasm32 + Bulk Memory + Sign-Ext + Sat-FP) Runtime
// Binary decoder + multi-MB PROT_NONE guard-paged linear memory + WASI import dispatch +
// stack-machine interpreter + direct wasm_run_file runner.
// Zero libc, zero external libraries.

// ============================================================================
// Constants & WasmInstance Layout (483328 bytes = 118 pages, demand-paged)
// Must match src/js/wasm_jit.asm and src/js/wasi.asm exactly!
// ============================================================================

// WasmType (32 bytes, shift 5)

// WasmFunc (32 bytes, shift 5)

// WasmGlobal (16 bytes, shift 4)

// WasmExport (32 bytes, shift 5)

// WasmImport (32 bytes, shift 5)

// WasmDataSeg (24 bytes)

// CtrlFrame (32 bytes, shift 5)

// CallFrame (32 bytes, shift 5)

// WasmInstance Header Offsets (0..255)

// WasmInstance Array Offsets

// ============================================================================
// Value-Stack Helper Macros (r14 = vsp_ptr, rbx = WasmInstance*)
// ============================================================================

.section .rodata, "a", %progbits
.balign 8
s_exp_start:
    .ascii "_start"
s_exp_main:
    .ascii "main"

.balign 8
c_f32_i32_min:
    .word 0xcf000000    // -2147483648.0f (-2^31)
c_f32_i32_max:
    .word 0x4f000000    // 2147483648.0f ( 2^31)
c_f32_u32_max:
    .word 0x4f800000    // 4294967296.0f ( 2^32)
c_f32_i64_min:
    .word 0xdf000000    // -9223372036854775808.0f (-2^63)
c_f32_i64_max:
    .word 0x5f000000    // 9223372036854775808.0f ( 2^63)
c_f32_u64_max:
    .word 0x5f800000    // 18446744073709551616.0f ( 2^64)
c_f32_zero:
    .word 0
c_f32_neg1:
    .word 0xbf800000    // -1.0f

.balign 8
c_f64_i32_min:
    .xword 0xc1e0000000000000    // -2147483648.0 (-2^31)
c_f64_i32_minm:
    .xword 0xc1e0000000200000    // -2147483649.0
c_f64_i32_max:
    .xword 0x41e0000000000000    // 2147483648.0 ( 2^31)
c_f64_u32_max:
    .xword 0x41f0000000000000    // 4294967296.0 ( 2^32)
c_f64_i64_min:
    .xword 0xc3e0000000000000    // -2^63
c_f64_i64_max:
    .xword 0x43e0000000000000    // 2^63
c_f64_u64_max:
    .xword 0x43f0000000000000    // 2^64
c_f64_zero:
    .xword 0
c_f64_neg1:
    .xword 0xbff0000000000000    // -1.0
c_f64_2p52:
    .xword 0x4330000000000000    // 2^52

.section .text, "ax", %progbits
.balign 16

.global wasm_instantiate
.global wasm_call_export
.global wasm_get_memory
.global wasm_free
.global wasm_run_file
.global wasm_mem_grow_helper
.global wasm_get_instance_stats

// ============================================================================
// LEB128 Decoders
// Calling convention: rdi = cur_ptr, rsi = end_ptr
// Returns: rax = decoded value, rdx = new_ptr (0 on error/EOF)
// ============================================================================
read_u32_leb:
    mov w8, #0
    mov w3, #0
read_u32_leb.loop:
    cmp x0, x1
    b.hs read_u32_leb.err
    ldrb w4, [x0]
    add x0, x0, #1
    mov w5, w4
    and w5, w5, #0x7f
    lsl w5, w5, w3
    orr w8, w8, w5
    tst w4, #0x80
    b.eq read_u32_leb.ok
    add w3, w3, #7
    cmp w3, #35
    b.hs read_u32_leb.err
    b read_u32_leb.loop
read_u32_leb.ok:
    mov x2, x0
    return
read_u32_leb.err:
    mov w2, #0
    return

read_i32_leb:
    mov w8, #0
    mov w3, #0
read_i32_leb.loop:
    cmp x0, x1
    b.hs read_i32_leb.err
    ldrb w4, [x0]
    add x0, x0, #1
    mov w5, w4
    and w5, w5, #0x7f
    lsl w5, w5, w3
    orr w8, w8, w5
    add w3, w3, #7
    tst w4, #0x80
    b.eq read_i32_leb.done
    cmp w3, #35
    b.hs read_i32_leb.err
    b read_i32_leb.loop
read_i32_leb.done:
    cmp w3, #32
    b.hs read_i32_leb.sext64
    tst w4, #0x40
    b.eq read_i32_leb.sext64
    mov w5, #-1
    lsl w5, w5, w3
    orr w8, w8, w5
read_i32_leb.sext64:
    sxtw x8, w8
    mov x2, x0
    return
read_i32_leb.err:
    mov w2, #0
    return

read_i64_leb:
    mov w8, #0
    mov w3, #0
read_i64_leb.loop:
    cmp x0, x1
    b.hs read_i64_leb.err
    ldrb w4, [x0]
    add x0, x0, #1
    mov w5, w4
    and w5, w5, #0x7f
    lsl x5, x5, x3
    orr x8, x8, x5
    add w3, w3, #7
    tst w4, #0x80
    b.eq read_i64_leb.done
    cmp w3, #70
    b.hs read_i64_leb.err
    b read_i64_leb.loop
read_i64_leb.done:
    cmp w3, #64
    b.hs read_i64_leb.ok
    tst w4, #0x40
    b.eq read_i64_leb.ok
    mov x5, #-1
    lsl x5, x5, x3
    orr x8, x8, x5
read_i64_leb.ok:
    mov x2, x0
    return
read_i64_leb.err:
    mov w2, #0
    return

// ============================================================================
// Internal: wasm_alloc_guard_memory(rbx=WasmInstance*, edi=min_pages, esi=max_pages) -> eax (1=ok, 0=fail)
// Reserves 68 MB PROT_NONE guard region via sys_mmap, then commits [0..min_pages*64KB)
// to PROT_RW via sys_mprotect so out-of-bounds accesses hit real PROT_NONE guard pages!
// ============================================================================
wasm_alloc_guard_memory:
    stp x22, x21, [x28, #-16]!
    mov w21, w0    // min_pages
    mov w22, w1    // max_pages

    cmp w21, #1024    // cmp r12d, WASM_MAX_PAGES
    b.hi wasm_alloc_guard_memory.fail
    cmp w22, #1024    // cmp r13d, WASM_MAX_PAGES
    b.ls wasm_alloc_guard_memory.max_ok
    mov w22, #1024    // mov r13d, WASM_MAX_PAGES
wasm_alloc_guard_memory.max_ok:
    cmp w22, w21
    b.lo wasm_alloc_guard_memory.fail

// Reserve 68 MB virtual space with PROT_NONE (real guard pages!)
    mov w0, #0
    movz w1, #0x440, lsl #16    // mov rsi, WASM_MEM_GUARD_CAP
    mov w2, #0    // mov edx, PROT_NONE
    mov w3, #34    // mov ecx, MAP_PRIV_ANON
    mov x4, #-1
    mov w5, #0
    call sys_mmap
    cmn x8, #4096
    b.hs wasm_alloc_guard_memory.fail

    str x8, [x19, #24]    // mov [rbx + WI_MEM_PTR], rax
    movz x14, #0x440, lsl #16    // mov qword [rbx + WI_MEM_CAP], WASM_MEM_GUARD_CAP
    str x14, [x19, #40]
    movz x14, #0x440, lsl #16    // mov qword [rbx + WI_MEM_GUARD_CAP], WASM_MEM_GUARD_CAP
    str x14, [x19, #160]
    str w21, [x19, #48]    // mov [rbx + WI_MEM_PAGES], r12d
    str w22, [x19, #52]    // mov [rbx + WI_MEM_MAX_PAGES], r13d
    mov w3, w21
    lsl x3, x3, #16
    str x3, [x19, #32]    // mov [rbx + WI_MEM_LEN], rcx
    mov w14, #1    // mov dword [rbx + WI_HAS_MEM], 1
    str w14, [x19, #56]

// Commit active initial pages [0 .. min_pages * 65536) to PROT_RW
    cbz x3, wasm_alloc_guard_memory.ok
    mov x0, x8
    mov x1, x3
    mov w2, #3    // mov edx, PROT_RW
    call sys_mprotect
    cmp x8, #0
    b.mi wasm_alloc_guard_memory.fail
wasm_alloc_guard_memory.ok:
    mov w8, #1
    ldp x22, x21, [x28], #16
    return
wasm_alloc_guard_memory.fail:
    mov w8, #0
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// wasm_mem_grow_helper(rdi=inst, esi=delta_pages) -> rax (old_pages or -1)
// Commits newly grown pages from PROT_NONE -> PROT_RW via sys_mprotect!
// Called by both interpreter and W^X JIT.
// ============================================================================
wasm_mem_grow_helper:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1    // delta_pages (u32)
    // cmp dword [rbx + WI_HAS_MEM], 0
    ldr w14, [x19, #56]
    cbz w14, wasm_mem_grow_helper.fail

    ldr w8, [x19, #48]    // mov eax, [rbx + WI_MEM_PAGES]  ; old_pages
    mov w22, w8
    mov w3, w21
    add x2, x8, x3    // new_pages (64-bit safe against u32 overflow)
    ldr w4, [x19, #52]    // mov r8d, [rbx + WI_MEM_MAX_PAGES]
    cmp x2, x4
    b.hi wasm_mem_grow_helper.fail

    cbz w21, wasm_mem_grow_helper.ret_old

// mprotect(mem_ptr + old_pages*65536, delta_pages*65536, PROT_RW)
    ldr x0, [x19, #24]    // mov rdi, [rbx + WI_MEM_PTR]
    mov x4, x22
    lsl x4, x4, #16
    add x0, x0, x4
    mov x1, x21
    lsl x1, x1, #16
    mov w2, #3    // mov edx, PROT_RW
    str x2, [x28, #-8]!
    call sys_mprotect
    ldr x2, [x28], #8
    cmp x8, #0
    b.mi wasm_mem_grow_helper.fail

    mov w8, w22
    add w8, w8, w21
    str w8, [x19, #48]    // mov [rbx + WI_MEM_PAGES], eax
    lsl x8, x8, #16
    str x8, [x19, #32]    // mov [rbx + WI_MEM_LEN], rax

wasm_mem_grow_helper.ret_old:
    mov w8, w22    // old page count (zero-extended)
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
wasm_mem_grow_helper.fail:
    mov x8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// wasm_get_instance_stats(rdi=inst, rsi=out_funcs, rdx=out_jit_compiled, rcx=out_jit_bytes)
// ============================================================================
wasm_get_instance_stats:
    cbz x0, wasm_get_instance_stats.done
    cbz x1, wasm_get_instance_stats.s1
    ldr w8, [x0, #64]    // mov eax, [rdi + WI_FUNC_CNT]
    str w8, [x1]
wasm_get_instance_stats.s1:
    cbz x2, wasm_get_instance_stats.s2
    ldr w8, [x0, #124]    // mov eax, [rdi + WI_JIT_COMPILED]
    str w8, [x2]
wasm_get_instance_stats.s2:
    cbz x3, wasm_get_instance_stats.done
    ldr w8, [x0, #120]    // mov eax, [rdi + WI_JIT_CODE_LEN]
    str w8, [x3]
wasm_get_instance_stats.done:
    return

// ============================================================================
// Internal: parse_const_expr_i32(r12=ptr, [rsp+8]=sec_end, rbx=inst) -> eax=val, r12 updated
// Supports i32.const (0x41) and global.get (0x23) followed by end (0x0B).
// ============================================================================
parse_const_expr_i32:
// rdi=cur_ptr, rsi=end_ptr, rbx=inst -> rax=val, rdx=new_ptr (0 on err)
    cmp x0, x1
    b.hs parse_const_expr_i32.err
    ldrb w3, [x0]
    add x0, x0, #1
    and w14, w3, #0xff    // i32.const
    cmp w14, #65
    b.eq parse_const_expr_i32.c_i32
    and w14, w3, #0xff    // global.get
    cmp w14, #35
    b.eq parse_const_expr_i32.c_glob
    b parse_const_expr_i32.err
parse_const_expr_i32.c_i32:
    call read_i32_leb
    cbz x2, parse_const_expr_i32.err
    mov x0, x2
    b parse_const_expr_i32.c_end
parse_const_expr_i32.c_glob:
    call read_u32_leb
    cbz x2, parse_const_expr_i32.err
    mov x0, x2
    ldr w15, [x19, #68]    // cmp eax, [rbx + WI_GLOBAL_CNT]
    cmp w8, w15
    b.hs parse_const_expr_i32.err
    lsl w8, w8, #4
    add x16, x19, x8    // mov rax, [rbx + WI_GLOBALS + rax + WG_VAL]
    add x16, x16, #139264
    ldr x8, [x16, #256]
parse_const_expr_i32.c_end:
    cmp x0, x1
    b.hs parse_const_expr_i32.err
    ldrb w14, [x0]
    cmp w14, #11
    b.ne parse_const_expr_i32.err
    add x0, x0, #1
    mov x2, x0
    return
parse_const_expr_i32.err:
    mov w2, #0
    return

// ============================================================================
// wasm_instantiate(rdi=bytes_ptr, rsi=bytes_len) -> rax = WasmInstance* or 0
// ============================================================================
wasm_instantiate:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #40    // [rsp]=sec_end, [rsp+8]=tmp1, [rsp+16]=tmp2, [rsp+24]=tmp3, [rsp+32]=tmp4

    cbz x0, wasm_instantiate.fail_early
    cmp x1, #8
    b.lo wasm_instantiate.fail_early

// Verify magic "\0asm" (0x6D736100) and version 1
    ldr w14, [x0]
    movz w13, #0x6100
    movk w13, #0x6d73, lsl #16
    cmp w14, w13
    b.ne wasm_instantiate.fail_early
    ldr w14, [x0, #4]
    cmp w14, #1
    b.ne wasm_instantiate.fail_early

    mov x23, x0    // src bytes_ptr
    mov x24, x1    // src bytes_len

// Allocate WasmInstance struct (zero-initialized, demand-paged anonymous mmap)
    movz w0, #0x6000    // mov rdi, WI_TOTAL_SIZE
    movk w0, #0x7, lsl #16
    call mem_alloc_pages
    cbz x8, wasm_instantiate.fail_early
    mov x19, x8
    movz x14, #0x6000    // mov qword [rbx + WI_ALLOC_SIZE], WI_TOTAL_SIZE
    movk x14, #0x7, lsl #16
    str x14, [x19, #80]
    mov w14, #-1    // mov dword [rbx + WI_START_FUNC], -1
    str w14, [x19, #144]

// Copy raw binary into owned pages so caller may free input buffer
    mov x0, x24
    call mem_alloc_pages
    cbz x8, wasm_instantiate.fail
    str x8, [x19]    // mov [rbx + WI_RAW_PTR], rax
    str x24, [x19, #8]    // mov [rbx + WI_RAW_LEN], r15
    add x3, x24, #4095
    and x3, x3, #0xfffffffffffff000
    str x3, [x19, #16]    // mov [rbx + WI_RAW_CAP], rcx

    mov x0, x8
    mov x1, x23
    mov x2, x24
    call mem_copy

    ldr x21, [x19]    // mov r12, [rbx + WI_RAW_PTR]
    add x22, x21, x24    // raw_end
    add x21, x21, #8    // skip 8-byte header

// --------------------------------------------------------------------
// Section Loop
// --------------------------------------------------------------------
wasm_instantiate.sec_loop:
    cmp x21, x22
    b.hs wasm_instantiate.parse_done

    ldrb w20, [x21]    // sec_id
    add x21, x21, #1
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2    // start of section payload
    add x3, x21, x8
    cmp x3, x22
    b.hi wasm_instantiate.fail
    str x3, [x28]    // [rsp] = sec_end

    cmp w20, #1
    b.eq wasm_instantiate.sec_type
    cmp w20, #2
    b.eq wasm_instantiate.sec_import
    cmp w20, #3
    b.eq wasm_instantiate.sec_func
    cmp w20, #4
    b.eq wasm_instantiate.sec_table
    cmp w20, #5
    b.eq wasm_instantiate.sec_mem
    cmp w20, #6
    b.eq wasm_instantiate.sec_global
    cmp w20, #7
    b.eq wasm_instantiate.sec_export
    cmp w20, #8
    b.eq wasm_instantiate.sec_start
    cmp w20, #9
    b.eq wasm_instantiate.sec_elem
    cmp w20, #10
    b.eq wasm_instantiate.sec_code
    cmp w20, #11
    b.eq wasm_instantiate.sec_data
// Section 0 (Custom) and Section 12 (DataCount): advance cleanly
    b wasm_instantiate.sec_next

// ---- Section 1: Type ----
wasm_instantiate.sec_type:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cmp w8, #256    // cmp eax, WASM_MAX_TYPES
    b.hi wasm_instantiate.fail
    str w8, [x19, #60]    // mov [rbx + WI_TYPE_CNT], eax
    mov w23, #0
wasm_instantiate.type_loop:
    ldr w15, [x19, #60]    // cmp r14d, [rbx + WI_TYPE_CNT]
    cmp w23, w15
    b.hs wasm_instantiate.sec_next
    ldr x15, [x28]
    cmp x21, x15
    b.hs wasm_instantiate.fail
    ldrb w14, [x21]    // functype tag
    cmp w14, #96
    b.ne wasm_instantiate.fail
    add x21, x21, #1

    mov w8, w23
    lsl w8, w8, #5
    add x24, x19, x8    // lea r15, [rbx + WI_TYPES + rax]
    add x24, x24, #256

// Params
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cmp w8, #1024    // cmp eax, WASM_MAX_PARAMS
    b.hi wasm_instantiate.fail
    str w8, [x24]    // mov [r15 + WT_PARAM_CNT], eax
    str x21, [x24, #8]    // mov [r15 + WT_PARAMS_PTR], r12
    add x3, x21, x8
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail
    add x21, x21, x8

// Results
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cmp w8, #256    // cmp eax, WASM_MAX_RESULTS
    b.hi wasm_instantiate.fail
    str w8, [x24, #4]    // mov [r15 + WT_RES_CNT], eax
    str x21, [x24, #16]    // mov [r15 + WT_RESULTS_PTR], r12
    add x3, x21, x8
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail
    strb wzr, [x24, #24]    // mov byte [r15 + WT_FIRST_RESULT], 0
    cbz w8, wasm_instantiate.tr_done
    ldrb w14, [x21]
    bfi x2, x14, #0, #8
    strb w2, [x24, #24]    // mov [r15 + WT_FIRST_RESULT], dl
wasm_instantiate.tr_done:
    add x21, x21, x8

    add w23, w23, #1
    b wasm_instantiate.type_loop

// ---- Section 2: Import ----
wasm_instantiate.sec_import:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    str x8, [x28, #8]    // import_total_cnt
    mov w23, #0    // loop counter
wasm_instantiate.imp_loop:
    ldr x15, [x28, #8]
    cmp x23, x15
    b.hs wasm_instantiate.sec_next

// Module name
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    str x21, [x28, #16]    // mod_ptr
    str x8, [x28, #24]    // mod_len
    add x21, x21, x8
    ldr x15, [x28]
    cmp x21, x15
    b.hi wasm_instantiate.fail

// Field name
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    str x21, [x28, #32]    // name_ptr
    mov x24, x8    // name_len
    add x21, x21, x8
    ldr x15, [x28]
    cmp x21, x15
    b.hi wasm_instantiate.fail

// Import kind byte
    ldr x15, [x28]
    cmp x21, x15
    b.hs wasm_instantiate.fail
    ldrb w8, [x21]
    add x21, x21, #1
    // func import
    and w14, w8, #0xff
    cbz w14, wasm_instantiate.imp_func
    and w14, w8, #0xff    // table import
    cmp w14, #1
    b.eq wasm_instantiate.imp_table
    and w14, w8, #0xff    // memory import
    cmp w14, #2
    b.eq wasm_instantiate.imp_mem
    and w14, w8, #0xff    // global import
    cmp w14, #3
    b.eq wasm_instantiate.imp_glob
    b wasm_instantiate.fail

wasm_instantiate.imp_func:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb    // type_idx
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    ldr w15, [x19, #60]    // cmp eax, [rbx + WI_TYPE_CNT]
    cmp w8, w15
    b.hs wasm_instantiate.fail

    ldr w3, [x19, #140]    // mov ecx, [rbx + WI_IMPORT_FUNC_CNT]
    cmp w3, #128    // cmp ecx, WASM_MAX_IMPORTS
    b.hs wasm_instantiate.fail
    ldr w2, [x19, #64]    // mov edx, [rbx + WI_FUNC_CNT]
    cmp w2, #4096    // cmp edx, WASM_MAX_FUNCS
    b.hs wasm_instantiate.fail

// Fill WasmImport entry
    mov w4, w3
    lsl w4, w4, #5
    add x5, x19, x4    // lea r9, [rbx + WI_IMPORTS + r8]
    add x5, x5, #282624
    add x5, x5, #256
    ldr x9, [x28, #16]
    str x9, [x5]    // mov [r9 + WIMP_MOD_PTR], r10
    ldr w9, [x28, #24]
    str w9, [x5, #8]    // mov [r9 + WIMP_MOD_LEN], r10d
    ldr x9, [x28, #32]
    str x9, [x5, #16]    // mov [r9 + WIMP_NAME_PTR], r10
    str w24, [x5, #12]    // mov [r9 + WIMP_NAME_LEN], r15d
    str w2, [x5, #24]    // mov [r9 + WIMP_FUNC_IDX], edx

// Lookup WasmType
    mov w9, w8
    lsl w9, w9, #5
    add x16, x19, x9    // mov r11d, [rbx + WI_TYPES + r10 + WT_PARAM_CNT]
    ldr w10, [x16, #256]
    str w10, [x5, #28]    // mov [r9 + WIMP_PARAM_CNT], r11d
    add x16, x19, x9    // mov r8d, [rbx + WI_TYPES + r10 + WT_RES_CNT]
    ldr w4, [x16, #260]

// Fill WasmFunc entry (WF_CODE_PTR = 0 marks imported function)
    mov w9, w2
    lsl w9, w9, #5
    add x5, x19, x9    // lea r9, [rbx + WI_FUNCS + r10]
    add x5, x5, #8192
    add x5, x5, #256
    str w8, [x5]    // mov [r9 + WF_TYPE_IDX], eax
    str w3, [x5, #4]    // mov [r9 + WF_LOCAL_CNT], ecx  ; import_idx
    str xzr, [x5, #8]    // mov qword [r9 + WF_CODE_PTR], 0
    str xzr, [x5, #16]    // mov qword [r9 + WF_CODE_END], 0
    str w10, [x5, #24]    // mov [r9 + WF_TOTAL_LOCALS], r11d
    str w4, [x5, #28]    // mov [r9 + WF_RES_ARITY], r8d

    ldr w14, [x19, #140]    // inc dword [rbx + WI_IMPORT_FUNC_CNT]
    add w14, w14, #1
    str w14, [x19, #140]
    ldr w14, [x19, #64]    // inc dword [rbx + WI_FUNC_CNT]
    add w14, w14, #1
    str w14, [x19, #64]
    add w23, w23, #1
    b wasm_instantiate.imp_loop

wasm_instantiate.imp_table:
    ldr x15, [x28]
    cmp x21, x15
    b.hs wasm_instantiate.fail
    add x21, x21, #1    // skip elemtype (0x70)
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb    // flags
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w24, w8
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb    // min
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w4, w8
    mov w5, #2048    // mov r9d, WASM_MAX_TABLE
    tst w24, #0x1
    b.eq wasm_instantiate.it_init
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb    // max
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w5, w8
wasm_instantiate.it_init:
    cmp w4, #2048    // cmp r8d, WASM_MAX_TABLE
    b.hi wasm_instantiate.fail
    str w4, [x19, #128]    // mov [rbx + WI_TABLE_LEN], r8d
    str w5, [x19, #132]    // mov [rbx + WI_TABLE_MAX], r9d
    mov w14, #1    // mov dword [rbx + WI_HAS_TABLE], 1
    str w14, [x19, #136]
    mov w3, #0
wasm_instantiate.it_fill:
    cmp w3, #2048    // cmp ecx, WASM_MAX_TABLE
    b.hs wasm_instantiate.it_done
    mov w14, #-1    // mov dword [rbx + WI_TABLE + rcx * 4], -1
    add x16, x19, x3, lsl #2
    add x16, x16, #286720
    str w14, [x16, #256]
    add w3, w3, #1
    b wasm_instantiate.it_fill
wasm_instantiate.it_done:
    add w23, w23, #1
    b wasm_instantiate.imp_loop

wasm_instantiate.imp_mem:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb    // flags
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w24, w8
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb    // min_pages
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w4, w8
    mov w5, #1024    // mov r9d, WASM_MAX_PAGES
    tst w24, #0x1
    b.eq wasm_instantiate.im_alloc
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb    // max_pages
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w5, w8
wasm_instantiate.im_alloc:
    mov w0, w4
    mov w1, w5
    call wasm_alloc_guard_memory
    cbz w8, wasm_instantiate.fail
    add w23, w23, #1
    b wasm_instantiate.imp_loop

wasm_instantiate.imp_glob:
    add x3, x21, #2
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail
    ldr w3, [x19, #68]    // mov ecx, [rbx + WI_GLOBAL_CNT]
    cmp w3, #256    // cmp ecx, WASM_MAX_GLOBALS
    b.hs wasm_instantiate.fail
    lsl w3, w3, #4
    add x5, x19, x3    // lea r9, [rbx + WI_GLOBALS + rcx]
    add x5, x5, #139264
    add x5, x5, #256
    ldrb w14, [x21]
    bfi x8, x14, #0, #8
    strb w8, [x5, #8]    // mov [r9 + WG_TYPE], al
    ldrb w14, [x21, #1]
    bfi x8, x14, #0, #8
    strb w8, [x5, #9]    // mov [r9 + WG_MUT], al
    str xzr, [x5]    // mov qword [r9 + WG_VAL], 0
    add x21, x21, #2
    ldr w14, [x19, #68]    // inc dword [rbx + WI_GLOBAL_CNT]
    add w14, w14, #1
    str w14, [x19, #68]
    add w23, w23, #1
    b wasm_instantiate.imp_loop

// ---- Section 3: Function (defined functions appended after imports) ----
wasm_instantiate.sec_func:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    str x8, [x28, #8]    // defined_func_cnt
    ldr w3, [x19, #140]    // mov ecx, [rbx + WI_IMPORT_FUNC_CNT]
    add w8, w8, w3
    cmp w8, #4096    // cmp eax, WASM_MAX_FUNCS
    b.hi wasm_instantiate.fail
    str w8, [x19, #64]    // mov [rbx + WI_FUNC_CNT], eax
    mov w23, w3    // start idx = import_func_cnt
wasm_instantiate.func_loop:
    ldr w15, [x19, #64]    // cmp r14d, [rbx + WI_FUNC_CNT]
    cmp w23, w15
    b.hs wasm_instantiate.sec_next
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    ldr w15, [x19, #60]    // cmp eax, [rbx + WI_TYPE_CNT]
    cmp w8, w15
    b.hs wasm_instantiate.fail
    mov w3, w23
    lsl w3, w3, #5
    add x16, x19, x3    // mov [rbx + WI_FUNCS + rcx + WF_TYPE_IDX], eax
    str w8, [x16, #8448]
    mov w2, w8
    lsl w2, w2, #5
    add x16, x19, x2    // mov r8d, [rbx + WI_TYPES + rdx + WT_RES_CNT]
    ldr w4, [x16, #260]
    add x16, x19, x3    // mov [rbx + WI_FUNCS + rcx + WF_RES_ARITY], r8d
    str w4, [x16, #8476]
    add w23, w23, #1
    b wasm_instantiate.func_loop

// ---- Section 4: Table (funcref) ----
wasm_instantiate.sec_table:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cbz w8, wasm_instantiate.sec_next
    ldr x15, [x28]
    cmp x21, x15
    b.hs wasm_instantiate.fail
    ldrb w14, [x21]
    cmp w14, #112
    b.ne wasm_instantiate.fail
    add x21, x21, #1
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w23, w8    // flags
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w24, w8    // min
    cmp w24, #2048    // cmp r15d, WASM_MAX_TABLE
    b.hi wasm_instantiate.fail
    mov w8, #2048    // mov eax, WASM_MAX_TABLE
    tst w23, #0x1
    b.eq wasm_instantiate.tbl_init
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cmp w8, w24
    b.lo wasm_instantiate.fail
    cmp w8, #2048    // cmp eax, WASM_MAX_TABLE
    b.ls wasm_instantiate.tbl_init
    mov w8, #2048    // mov eax, WASM_MAX_TABLE
wasm_instantiate.tbl_init:
    str w24, [x19, #128]    // mov [rbx + WI_TABLE_LEN], r15d
    str w8, [x19, #132]    // mov [rbx + WI_TABLE_MAX], eax
    mov w14, #1    // mov dword [rbx + WI_HAS_TABLE], 1
    str w14, [x19, #136]
    mov w3, #0
wasm_instantiate.tbl_fill:
    cmp w3, #2048    // cmp ecx, WASM_MAX_TABLE
    b.hs wasm_instantiate.sec_next
    mov w14, #-1    // mov dword [rbx + WI_TABLE + rcx * 4], -1
    add x16, x19, x3, lsl #2
    add x16, x16, #286720
    str w14, [x16, #256]
    add w3, w3, #1
    b wasm_instantiate.tbl_fill

// ---- Section 5: Memory (Guard-Paged 64 MB Virtual Reservation) ----
wasm_instantiate.sec_mem:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cbz w8, wasm_instantiate.sec_next
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w23, w8    // flags
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w24, w8    // min_pages
    mov w8, #1024    // mov eax, WASM_MAX_PAGES
    tst w23, #0x1
    b.eq wasm_instantiate.mem_alloc
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cmp w8, w24
    b.lo wasm_instantiate.fail
wasm_instantiate.mem_alloc:
    mov w0, w24
    mov w1, w8
    call wasm_alloc_guard_memory
    cbz w8, wasm_instantiate.fail
    b wasm_instantiate.sec_next

// ---- Section 6: Global ----
wasm_instantiate.sec_global:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    ldr w23, [x19, #68]    // mov r14d, [rbx + WI_GLOBAL_CNT]
    add w8, w8, w23
    cmp w8, #256    // cmp eax, WASM_MAX_GLOBALS
    b.hi wasm_instantiate.fail
    str w8, [x19, #68]    // mov [rbx + WI_GLOBAL_CNT], eax
wasm_instantiate.glob_loop:
    ldr w15, [x19, #68]    // cmp r14d, [rbx + WI_GLOBAL_CNT]
    cmp w23, w15
    b.hs wasm_instantiate.sec_next
    add x3, x21, #3
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail
    mov w8, w23
    lsl w8, w8, #4
    add x24, x19, x8    // lea r15, [rbx + WI_GLOBALS + rax]
    add x24, x24, #139264
    add x24, x24, #256
    ldrb w14, [x21]
    bfi x3, x14, #0, #8
    strb w3, [x24, #8]    // mov [r15 + WG_TYPE], cl
    ldrb w14, [x21, #1]
    bfi x3, x14, #0, #8
    strb w3, [x24, #9]    // mov [r15 + WG_MUT], cl
    add x21, x21, #2
    ldrb w8, [x21]
    add x21, x21, #1
    and w14, w8, #0xff    // i32.const
    cmp w14, #65
    b.eq wasm_instantiate.g_i32
    and w14, w8, #0xff    // i64.const
    cmp w14, #66
    b.eq wasm_instantiate.g_i64
    and w14, w8, #0xff    // f32.const
    cmp w14, #67
    b.eq wasm_instantiate.g_f32
    and w14, w8, #0xff    // f64.const
    cmp w14, #68
    b.eq wasm_instantiate.g_f64
    and w14, w8, #0xff    // global.get
    cmp w14, #35
    b.eq wasm_instantiate.g_glob
    b wasm_instantiate.fail
wasm_instantiate.g_i32:
    mov x0, x21
    ldr x1, [x28]
    call read_i32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    str x8, [x24]    // mov [r15 + WG_VAL], rax
    b wasm_instantiate.g_end
wasm_instantiate.g_i64:
    mov x0, x21
    ldr x1, [x28]
    call read_i64_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    str x8, [x24]    // mov [r15 + WG_VAL], rax
    b wasm_instantiate.g_end
wasm_instantiate.g_f32:
    add x3, x21, #4
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail
    ldr w8, [x21]
    str x8, [x24]    // mov [r15 + WG_VAL], rax
    add x21, x21, #4
    b wasm_instantiate.g_end
wasm_instantiate.g_f64:
    add x3, x21, #8
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail
    ldr x8, [x21]
    str x8, [x24]    // mov [r15 + WG_VAL], rax
    add x21, x21, #8
    b wasm_instantiate.g_end
wasm_instantiate.g_glob:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cmp w8, w23
    b.hs wasm_instantiate.fail
    lsl w8, w8, #4
    add x16, x19, x8    // mov rax, [rbx + WI_GLOBALS + rax + WG_VAL]
    add x16, x16, #139264
    ldr x8, [x16, #256]
    str x8, [x24]    // mov [r15 + WG_VAL], rax
wasm_instantiate.g_end:
    ldr x15, [x28]
    cmp x21, x15
    b.hs wasm_instantiate.fail
    ldrb w14, [x21]
    cmp w14, #11
    b.ne wasm_instantiate.fail
    add x21, x21, #1
    add w23, w23, #1
    b wasm_instantiate.glob_loop

// ---- Section 7: Export ----
wasm_instantiate.sec_export:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cmp w8, #256    // cmp eax, WASM_MAX_EXPORTS
    b.hi wasm_instantiate.fail
    str w8, [x19, #72]    // mov [rbx + WI_EXPORT_CNT], eax
    mov w23, #0
wasm_instantiate.exp_loop:
    ldr w15, [x19, #72]    // cmp r14d, [rbx + WI_EXPORT_CNT]
    cmp w23, w15
    b.hs wasm_instantiate.sec_next
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    add x3, x21, x8
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail

    mov w2, w23
    lsl w2, w2, #5
    add x24, x19, x2    // lea r15, [rbx + WI_EXPORTS + rdx]
    add x24, x24, #143360
    add x24, x24, #256
    str x21, [x24]    // mov [r15 + WE_NAME_PTR], r12
    str w8, [x24, #8]    // mov [r15 + WE_NAME_LEN], eax
    add x21, x21, x8

    ldr x15, [x28]
    cmp x21, x15
    b.hs wasm_instantiate.fail
    ldrb w8, [x21]
    str w8, [x24, #12]    // mov [r15 + WE_KIND], eax
    add x21, x21, #1

    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    str w8, [x24, #16]    // mov [r15 + WE_IDX], eax
    add w23, w23, #1
    b wasm_instantiate.exp_loop

// ---- Section 8: Start ----
wasm_instantiate.sec_start:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    ldr w15, [x19, #64]    // cmp eax, [rbx + WI_FUNC_CNT]
    cmp w8, w15
    b.hs wasm_instantiate.fail
    str w8, [x19, #144]    // mov [rbx + WI_START_FUNC], eax
    b wasm_instantiate.sec_next

// ---- Section 9: Element ----
wasm_instantiate.sec_elem:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w23, w8    // seg_cnt
wasm_instantiate.elem_loop:
    cbz w23, wasm_instantiate.sec_next
    sub w23, w23, #1
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    // flags == 0 -> active table 0
    cbnz w8, wasm_instantiate.sec_next    // skip non-MVP elem segments gracefully

    mov x0, x21
    ldr x1, [x28]
    call parse_const_expr_i32
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w24, w8    // table offset

    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    str x8, [x28, #8]    // vec_len
    // cmp dword [rbx + WI_HAS_TABLE], 0
    ldr w14, [x19, #136]
    cbz w14, wasm_instantiate.fail
wasm_instantiate.elem_vec:
    ldr x14, [x28, #8]
    cbz x14, wasm_instantiate.elem_loop
    ldr x14, [x28, #8]
    sub x14, x14, #1
    str x14, [x28, #8]
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    ldr w15, [x19, #64]    // cmp eax, [rbx + WI_FUNC_CNT]
    cmp w8, w15
    b.hs wasm_instantiate.fail
    ldr w15, [x19, #128]    // cmp r15d, [rbx + WI_TABLE_LEN]
    cmp w24, w15
    b.hs wasm_instantiate.fail
    add x16, x19, x24, lsl #2    // mov [rbx + WI_TABLE + r15 * 4], eax
    add x16, x16, #286720
    str w8, [x16, #256]
    add w24, w24, #1
    b wasm_instantiate.elem_vec

// ---- Section 10: Code (maps to WI_FUNCS[import_cnt + i]) ----
wasm_instantiate.sec_code:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    ldr w3, [x19, #64]    // mov ecx, [rbx + WI_FUNC_CNT]
    ldr w15, [x19, #140]    // sub ecx, [rbx + WI_IMPORT_FUNC_CNT]
    sub w3, w3, w15
    cmp w8, w3
    b.ne wasm_instantiate.fail
    str w8, [x19, #76]    // mov [rbx + WI_CODE_CNT], eax
    mov w23, #0
wasm_instantiate.code_loop:
    ldr w15, [x19, #76]    // cmp r14d, [rbx + WI_CODE_CNT]
    cmp w23, w15
    b.hs wasm_instantiate.sec_next
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    add x3, x21, x8
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail
    str x3, [x28, #8]    // body_end

    mov x0, x21
    mov x1, x3
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    str x8, [x28, #16]    // decl_group_cnt
    mov w24, #0    // total_extra_locals
wasm_instantiate.loc_loop:
    ldr x14, [x28, #16]
    cbz x14, wasm_instantiate.loc_done
    ldr x14, [x28, #16]
    sub x14, x14, #1
    str x14, [x28, #16]
    mov x0, x21
    ldr x1, [x28, #8]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    ldr x15, [x28, #8]
    cmp x21, x15
    b.hs wasm_instantiate.fail
    add x21, x21, #1    // skip valtype byte
    add w24, w24, w8
    cmp w24, #1024
    b.hi wasm_instantiate.fail
    b wasm_instantiate.loc_loop
wasm_instantiate.loc_done:
    mov w8, w23
    ldr w15, [x19, #140]    // add eax, [rbx + WI_IMPORT_FUNC_CNT]
    add w8, w8, w15
    lsl w8, w8, #5
    add x2, x19, x8    // lea rdx, [rbx + WI_FUNCS + rax]
    add x2, x2, #8192
    add x2, x2, #256
    str w24, [x2, #4]    // mov [rdx + WF_LOCAL_CNT], r15d
    str x21, [x2, #8]    // mov [rdx + WF_CODE_PTR], r12
    ldr x3, [x28, #8]
    str x3, [x2, #16]    // mov [rdx + WF_CODE_END], rcx
    ldr w8, [x2]    // mov eax, [rdx + WF_TYPE_IDX]
    lsl w8, w8, #5
    add x16, x19, x8    // mov eax, [rbx + WI_TYPES + rax + WT_PARAM_CNT]
    ldr w8, [x16, #256]
    add w8, w8, w24
    str w8, [x2, #24]    // mov [rdx + WF_TOTAL_LOCALS], eax

    mov x21, x3
    add w23, w23, #1
    b wasm_instantiate.code_loop

// ---- Section 11: Data (active + passive segments for memory.init/data.drop) ----
wasm_instantiate.sec_data:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w23, w8    // seg_cnt
wasm_instantiate.data_loop:
    cbz w23, wasm_instantiate.sec_next
    sub w23, w23, #1
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    cbz w8, wasm_instantiate.data_active
    cmp w8, #1
    b.eq wasm_instantiate.data_passive
    cmp w8, #2
    b.ne wasm_instantiate.fail
// flags == 2: explicit memidx (must be 0) then offset expr
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    cbnz w8, wasm_instantiate.fail
    mov x21, x2

wasm_instantiate.data_active:
    mov x0, x21
    ldr x1, [x28]
    call parse_const_expr_i32
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    mov w24, w8    // dst_offset (u32)

    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    add x3, x21, x8
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail

// Record in WI_DATASEGS (marked dropped since active segments are dropped after init)
    ldr w3, [x19, #148]    // mov ecx, [rbx + WI_DATASEG_CNT]
    cmp w3, #64    // cmp ecx, WASM_MAX_DATASEGS
    b.hs wasm_instantiate.da_norec
    mov w13, #24    // imul r8d, ecx, WDS_SIZE
    mul w4, w3, w13
    add x16, x19, x4    // mov [rbx + WI_DATASEGS + r8 + WDS_PTR], r12
    add x16, x16, #294912
    str x21, [x16, #256]
    add x16, x19, x4    // mov [rbx + WI_DATASEGS + r8 + WDS_LEN], eax
    add x16, x16, #294912
    str w8, [x16, #264]
    mov w14, #1    // mov dword [rbx + WI_DATASEGS + r8 + WDS_DROPPED], 1
    add x16, x19, x4
    add x16, x16, #294912
    str w14, [x16, #268]
    add x16, x19, x4    // mov dword [rbx + WI_DATASEGS + r8 + WDS_PASSIVE], 0
    add x16, x16, #294912
    str wzr, [x16, #272]
    ldr w14, [x19, #148]    // inc dword [rbx + WI_DATASEG_CNT]
    add w14, w14, #1
    str w14, [x19, #148]
wasm_instantiate.da_norec:
    // cmp dword [rbx + WI_HAS_MEM], 0
    ldr w14, [x19, #56]
    cbz w14, wasm_instantiate.fail
    mov w2, w24
    add x4, x2, x8
    ldr x15, [x19, #32]    // cmp r8, [rbx + WI_MEM_LEN]
    cmp x4, x15
    b.hi wasm_instantiate.fail
    ldr x0, [x19, #24]    // mov rdi, [rbx + WI_MEM_PTR]
    add x0, x0, x2
    mov x1, x21
    mov x2, x8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    add x21, x21, x8
    b wasm_instantiate.data_loop

wasm_instantiate.data_passive:
    mov x0, x21
    ldr x1, [x28]
    call read_u32_leb
    cbz x2, wasm_instantiate.fail
    mov x21, x2
    add x3, x21, x8
    ldr x15, [x28]
    cmp x3, x15
    b.hi wasm_instantiate.fail
    ldr w3, [x19, #148]    // mov ecx, [rbx + WI_DATASEG_CNT]
    cmp w3, #64    // cmp ecx, WASM_MAX_DATASEGS
    b.hs wasm_instantiate.dp_norec
    mov w13, #24    // imul r8d, ecx, WDS_SIZE
    mul w4, w3, w13
    add x16, x19, x4    // mov [rbx + WI_DATASEGS + r8 + WDS_PTR], r12
    add x16, x16, #294912
    str x21, [x16, #256]
    add x16, x19, x4    // mov [rbx + WI_DATASEGS + r8 + WDS_LEN], eax
    add x16, x16, #294912
    str w8, [x16, #264]
    add x16, x19, x4    // mov dword [rbx + WI_DATASEGS + r8 + WDS_DROPPED], 0
    add x16, x16, #294912
    str wzr, [x16, #268]
    mov w14, #1    // mov dword [rbx + WI_DATASEGS + r8 + WDS_PASSIVE], 1
    add x16, x19, x4
    add x16, x16, #294912
    str w14, [x16, #272]
    ldr w14, [x19, #148]    // inc dword [rbx + WI_DATASEG_CNT]
    add w14, w14, #1
    str w14, [x19, #148]
wasm_instantiate.dp_norec:
    add x21, x21, x8
    b wasm_instantiate.data_loop

wasm_instantiate.sec_next:
    ldr x21, [x28]
    b wasm_instantiate.sec_loop

wasm_instantiate.parse_done:
    ldr w8, [x19, #64]    // mov eax, [rbx + WI_FUNC_CNT]
    ldr w15, [x19, #140]    // sub eax, [rbx + WI_IMPORT_FUNC_CNT]
    sub w8, w8, w15
    ldr w15, [x19, #76]    // cmp eax, [rbx + WI_CODE_CNT]
    cmp w8, w15
    b.ne wasm_instantiate.fail

// Compile all module functions + import trampolines to native x86-64 W^X RX code
    mov x0, x19
    call wasm_jit_compile_module

// Execute Section 8 start function if present
    ldr w1, [x19, #144]    // mov esi, [rbx + WI_START_FUNC]
    cmn w1, #1
    b.eq wasm_instantiate.ret_inst
    mov x0, x19
    mov w2, #0
    mov w3, #0
    mov w4, #0
    call wasm_call_func_idx
    cbnz x8, wasm_instantiate.fail

wasm_instantiate.ret_inst:
    mov x8, x19
    b wasm_instantiate.ret

wasm_instantiate.fail:
    mov x0, x19
    call wasm_free
wasm_instantiate.fail_early:
    mov w8, #0
wasm_instantiate.ret:
    add x28, x28, #40
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// wasm_get_memory(rdi=inst, rsi=out_len_ptr) -> rax = mem_base or 0
// ============================================================================
wasm_get_memory:
    cbz x0, wasm_get_memory.null
    cbz x1, wasm_get_memory.no_len
    ldr x8, [x0, #32]    // mov rax, [rdi + WI_MEM_LEN]
    str x8, [x1]
wasm_get_memory.no_len:
    ldr x8, [x0, #24]    // mov rax, [rdi + WI_MEM_PTR]
    return
wasm_get_memory.null:
    cbz x1, wasm_get_memory.ret0
    str xzr, [x1]
wasm_get_memory.ret0:
    mov w8, #0
    return

// ============================================================================
// wasm_free(rdi=inst)
// ============================================================================
wasm_free:
    cbz x0, wasm_free.done
    str x19, [x28, #-8]!
    mov x19, x0
    mov x0, x19
    call wasm_jit_free_module
    ldr x0, [x19, #24]    // mov rdi, [rbx + WI_MEM_PTR]
    ldr x1, [x19, #40]    // mov rsi, [rbx + WI_MEM_CAP]
    cbz x0, wasm_free.no_mem
    call mem_free_pages
wasm_free.no_mem:
    ldr x0, [x19]    // mov rdi, [rbx + WI_RAW_PTR]
    ldr x1, [x19, #16]    // mov rsi, [rbx + WI_RAW_CAP]
    cbz x0, wasm_free.no_raw
    call mem_free_pages
wasm_free.no_raw:
    mov x0, x19
    ldr x1, [x19, #80]    // mov rsi, [rbx + WI_ALLOC_SIZE]
    call mem_free_pages
    ldr x19, [x28], #8
wasm_free.done:
    return

// ============================================================================
// wasm_run_file(rdi=wasm_path, rsi=wad_or_arg, rdx=fb_out_ptr, ecx=w, r8d=h) -> rax (0=ok, -1=err)
// Loads a standalone .wasm file from disk, initializes WASI + optional WAD/FB target,
// compiles via W^X JIT, invokes _start (or main), and cleans up.
// ============================================================================
wasm_run_file:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #176    // sub rsp, STAT_SIZE + 32
// [rsp + STAT_SIZE + 0]  = wasm_path
// [rsp + STAT_SIZE + 8]  = wad_or_arg
// [rsp + STAT_SIZE + 16] = file_buf
// [rsp + STAT_SIZE + 24] = file_len
    str x0, [x28, #144]    // mov [rsp + STAT_SIZE + 0], rdi
    str x1, [x28, #152]    // mov [rsp + STAT_SIZE + 8], rsi
    mov x23, x2    // fb_out_ptr
    mov w24, w3    // w
    mov w19, w4    // h

    cbz x0, wasm_run_file.err_early

// Open .wasm file
    mov w1, #0
    mov x1, x0
    mov w0, #-100    // mov edi, AT_FDCWD
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi wasm_run_file.err_early
    mov w21, w8    // fd

    mov w0, w21
    mov x1, x28
    call sys_fstat
    cmp x8, #0
    b.mi wasm_run_file.err_close
    ldr x22, [x28, #48]    // mov r13, [rsp + STAT_ST_SIZE]
    cmp x22, #8
    b.lo wasm_run_file.err_close
    str x22, [x28, #168]    // mov [rsp + STAT_SIZE + 24], r13

    mov x0, x22
    call mem_alloc_pages
    cbz x8, wasm_run_file.err_close
    str x8, [x28, #160]    // mov [rsp + STAT_SIZE + 16], rax

    mov w0, w21
    mov x1, x8
    mov x2, x22
    call sys_read_full
    mov w0, w21
    str x8, [x28, #-8]!
    call sys_close
    ldr x8, [x28], #8
    cmp x8, x22
    b.ne wasm_run_file.err_free_buf

// Initialize WASI environment & optional framebuffer target
    mov w0, #0
    mov w1, #0
    ldr x2, [x28, #152]    // mov rdx, [rsp + STAT_SIZE + 8]
    call wasi_init_env
    mov x0, x23
    mov w1, w24
    mov w2, w19
    call wasi_set_fb_target

// Instantiate module (automatically compiles via W^X JIT!)
    ldr x0, [x28, #160]    // mov rdi, [rsp + STAT_SIZE + 16]
    mov x1, x22
    call wasm_instantiate
    cbz x8, wasm_run_file.err_free_buf
    mov x21, x8    // WasmInstance*

// Invoke "_start" (standard WASI entrypoint) or fallback to "main"
    mov x0, x21
    adrp x1, s_exp_start
    add x1, x1, :lo12:s_exp_start
    mov w2, #6
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call wasm_call_export
    cbz x8, wasm_run_file.run_ok

    mov x0, x21
    adrp x1, s_exp_main
    add x1, x1, :lo12:s_exp_main
    mov w2, #4
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call wasm_call_export
    cbnz x8, wasm_run_file.err_free_inst

wasm_run_file.run_ok:
    mov x0, x21
    call wasm_free
    ldr x0, [x28, #160]    // mov rdi, [rsp + STAT_SIZE + 16]
    mov x1, x22
    call mem_free_pages
    mov w8, #0
    b wasm_run_file.ret

wasm_run_file.err_free_inst:
    mov x0, x21
    call wasm_free
wasm_run_file.err_free_buf:
    ldr x0, [x28, #160]    // mov rdi, [rsp + STAT_SIZE + 16]
    mov x1, x22
    call mem_free_pages
    b wasm_run_file.err_early
wasm_run_file.err_close:
    mov w0, w21
    call sys_close
wasm_run_file.err_early:
    mov x8, #-1
wasm_run_file.ret:
    add x28, x28, #176    // add rsp, STAT_SIZE + 32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: wasm_skip_block(rdi=pc, rsi=code_end, rdx=init_nesting, rcx=stop_at_else)
// Scans structured WASM bytecode skipping all instruction immediates (including 0xFC).
// ============================================================================
wasm_skip_block:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov x23, x2
    mov x24, x3

wasm_skip_block.loop:
    cmp x21, x22
    b.hs wasm_skip_block.err
    ldrb w8, [x21]
    add x21, x21, #1

    and w14, w8, #0xff
    cmp w14, #2
    b.eq wasm_skip_block.open_blk
    and w14, w8, #0xff
    cmp w14, #3
    b.eq wasm_skip_block.open_blk
    and w14, w8, #0xff
    cmp w14, #4
    b.eq wasm_skip_block.open_blk
    and w14, w8, #0xff
    cmp w14, #5
    b.eq wasm_skip_block.hit_else
    and w14, w8, #0xff
    cmp w14, #11
    b.eq wasm_skip_block.hit_end

    and w14, w8, #0xff
    cmp w14, #12
    b.eq wasm_skip_block.skip_u32
    and w14, w8, #0xff
    cmp w14, #13
    b.eq wasm_skip_block.skip_u32
    and w14, w8, #0xff
    cmp w14, #14
    b.eq wasm_skip_block.skip_br_table
    and w14, w8, #0xff
    cmp w14, #16
    b.eq wasm_skip_block.skip_u32
    and w14, w8, #0xff
    cmp w14, #17
    b.eq wasm_skip_block.skip_2u32
    and w14, w8, #0xff    // typed select (valtype vec)
    cmp w14, #28
    b.eq wasm_skip_block.skip_select_t
    and w14, w8, #0xff
    cmp w14, #32
    b.lo wasm_skip_block.loop
    and w14, w8, #0xff
    cmp w14, #36
    b.ls wasm_skip_block.skip_u32
    and w14, w8, #0xff
    cmp w14, #40
    b.lo wasm_skip_block.loop
    and w14, w8, #0xff
    cmp w14, #62
    b.ls wasm_skip_block.skip_2u32
    and w14, w8, #0xff
    cmp w14, #64
    b.ls wasm_skip_block.skip_1b
    and w14, w8, #0xff
    cmp w14, #65
    b.eq wasm_skip_block.skip_i32
    and w14, w8, #0xff
    cmp w14, #66
    b.eq wasm_skip_block.skip_i64
    and w14, w8, #0xff
    cmp w14, #67
    b.eq wasm_skip_block.skip_4b
    and w14, w8, #0xff
    cmp w14, #68
    b.eq wasm_skip_block.skip_8b
    and w14, w8, #0xff
    cmp w14, #252
    b.eq wasm_skip_block.skip_fc
    b wasm_skip_block.loop

wasm_skip_block.skip_fc:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_skip_block.err
    mov x21, x2
    cmp w8, #8    // memory.init (dataidx, memidx)
    b.eq wasm_skip_block.skip_2u32
    cmp w8, #9    // data.drop (dataidx)
    b.eq wasm_skip_block.skip_u32
    cmp w8, #10    // memory.copy (dst_mem, src_mem)
    b.eq wasm_skip_block.skip_2b
    cmp w8, #11    // memory.fill (memidx)
    b.eq wasm_skip_block.skip_1b
// 0..7 trunc_sat have no further immediates
    b wasm_skip_block.loop

wasm_skip_block.skip_select_t:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_skip_block.err
    add x21, x2, x8
    cmp x21, x22
    b.hi wasm_skip_block.err
    b wasm_skip_block.loop

wasm_skip_block.open_blk:
    cmp x21, x22
    b.hs wasm_skip_block.err
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #64
    b.eq wasm_skip_block.ob_1
    and w14, w8, #0xff
    cmp w14, #124
    b.lo wasm_skip_block.ob_leb
    and w14, w8, #0xff
    cmp w14, #127
    b.ls wasm_skip_block.ob_1
wasm_skip_block.ob_leb:
    mov x0, x21
    mov x1, x22
    call read_i32_leb
    cbz x2, wasm_skip_block.err
    mov x21, x2
    add x23, x23, #1
    b wasm_skip_block.loop
wasm_skip_block.ob_1:
    add x21, x21, #1
    add x23, x23, #1
    b wasm_skip_block.loop

wasm_skip_block.hit_else:
    cbnz x23, wasm_skip_block.loop
    cbz x24, wasm_skip_block.loop
    mov x8, x21
    mov w2, #1
    b wasm_skip_block.ret

wasm_skip_block.hit_end:
    cbz x23, wasm_skip_block.end_match
    sub x23, x23, #1
    b wasm_skip_block.loop
wasm_skip_block.end_match:
    mov x8, x21
    mov w2, #0
    b wasm_skip_block.ret

wasm_skip_block.skip_1b:
    add x21, x21, #1
    cmp x21, x22
    b.hi wasm_skip_block.err
    b wasm_skip_block.loop

wasm_skip_block.skip_2b:
    add x21, x21, #2
    cmp x21, x22
    b.hi wasm_skip_block.err
    b wasm_skip_block.loop

wasm_skip_block.skip_4b:
    add x21, x21, #4
    cmp x21, x22
    b.hi wasm_skip_block.err
    b wasm_skip_block.loop

wasm_skip_block.skip_8b:
    add x21, x21, #8
    cmp x21, x22
    b.hi wasm_skip_block.err
    b wasm_skip_block.loop

wasm_skip_block.skip_u32:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_skip_block.err
    mov x21, x2
    b wasm_skip_block.loop

wasm_skip_block.skip_2u32:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_skip_block.err
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_skip_block.err
    mov x21, x2
    b wasm_skip_block.loop

wasm_skip_block.skip_i32:
    mov x0, x21
    mov x1, x22
    call read_i32_leb
    cbz x2, wasm_skip_block.err
    mov x21, x2
    b wasm_skip_block.loop

wasm_skip_block.skip_i64:
    mov x0, x21
    mov x1, x22
    call read_i64_leb
    cbz x2, wasm_skip_block.err
    mov x21, x2
    b wasm_skip_block.loop

wasm_skip_block.skip_br_table:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_skip_block.err
    mov x21, x2
    add x19, x8, #1
wasm_skip_block.sbt_loop:
    cbz x19, wasm_skip_block.loop
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_skip_block.err
    mov x21, x2
    sub x19, x19, #1
    b wasm_skip_block.sbt_loop

wasm_skip_block.err:
    mov w8, #0
    mov w2, #0
wasm_skip_block.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// wasm_call_export(rdi=inst, rsi=name_ptr, rdx=name_len, rcx=args_i64_arr,
//                  r8=argc, r9=out_ret_i64_ptr) -> rax (0 ok, -1 err/trap)
// ============================================================================
wasm_call_export:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    str x3, [x28]
    str x4, [x28, #8]
    str x5, [x28, #16]

    cbz x0, wasm_call_export.not_found
    mov x19, x0
    mov x21, x1
    mov x22, x2

    mov w23, #0
wasm_call_export.find_exp:
    ldr w15, [x19, #72]    // cmp r14d, [rbx + WI_EXPORT_CNT]
    cmp w23, w15
    b.hs wasm_call_export.not_found
    mov w8, w23
    lsl w8, w8, #5
    add x24, x19, x8    // lea r15, [rbx + WI_EXPORTS + rax]
    add x24, x24, #143360
    add x24, x24, #256
    // cmp dword [r15 + WE_KIND], 0
    ldr w14, [x24, #12]
    cbnz w14, wasm_call_export.next_exp
    ldr x0, [x24]    // mov rdi, [r15 + WE_NAME_PTR]
    ldr w1, [x24, #8]    // mov esi, [r15 + WE_NAME_LEN]
    mov x2, x21
    mov x3, x22
    call str_eq
    cbnz w8, wasm_call_export.found_exp
wasm_call_export.next_exp:
    add w23, w23, #1
    b wasm_call_export.find_exp

wasm_call_export.found_exp:
    ldr w1, [x24, #16]    // mov esi, [r15 + WE_IDX]
    mov x0, x19
    ldr x2, [x28]
    ldr x3, [x28, #8]
    ldr x4, [x28, #16]
    call wasm_call_func_idx
    b wasm_call_export.done

wasm_call_export.not_found:
    mov x8, #-1
wasm_call_export.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: wasm_call_func_idx(rdi=inst, esi=func_idx, rdx=args_i64_arr,
//                              rcx=argc, r8=out_ret_i64_ptr) -> rax (0 ok, -1 err/trap)
// ============================================================================
wasm_call_func_idx:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #40
//   [rsp+0]  = args_i64_arr
//   [rsp+8]  = argc
//   [rsp+16] = out_ret_i64_ptr
//   [rsp+24] = func_idx
//   [rsp+32] = type_ptr

    mov x19, x0
    str x2, [x28]
    str x3, [x28, #8]
    str x4, [x28, #16]
    mov w8, w1
    ldr w15, [x19, #64]    // cmp eax, [rbx + WI_FUNC_CNT]
    cmp w8, w15
    b.hs wasm_call_func_idx.ret_err
    str x8, [x28, #24]

// Clear previous proc_exit flag
    str wzr, [x19, #152]    // mov dword [rbx + WI_EXIT_FLAG], 0

    lsl w8, w8, #5
    add x24, x19, x8    // lea r15, [rbx + WI_FUNCS + rax]  ; WasmFunc*
    add x24, x24, #8192
    add x24, x24, #256
    ldr w3, [x24]    // mov ecx, [r15 + WF_TYPE_IDX]
    lsl w3, w3, #5
    add x23, x19, x3    // lea r14, [rbx + WI_TYPES + rcx]  ; WasmType*
    add x23, x23, #256
    str x23, [x28, #32]

    ldr w8, [x23]    // mov eax, [r14 + WT_PARAM_CNT]
    ldr x15, [x28, #8]
    cmp x8, x15
    b.ne wasm_call_func_idx.ret_err
    cbz w8, wasm_call_func_idx.chk_import_entry
    ldr x14, [x28]
    cbz x14, wasm_call_func_idx.ret_err

wasm_call_func_idx.chk_import_entry:
// Direct call to an imported function?
    // cmp qword [r15 + WF_CODE_PTR], 0
    ldr x14, [x24, #8]
    cbnz x14, wasm_call_func_idx.try_jit
    ldr w3, [x24, #4]    // mov ecx, [r15 + WF_LOCAL_CNT]
    lsl w3, w3, #5
    add x1, x19, x3    // lea rsi, [rbx + WI_IMPORTS + rcx]
    add x1, x1, #282624
    add x1, x1, #256
    mov x0, x19
    ldr x2, [x28]
    mov w3, w8
    ldr x4, [x28, #16]
    call wasi_dispatch_import
    cmp x8, #0
    b.mi wasm_call_func_idx.ret_err
    b wasm_call_func_idx.ret_ok

wasm_call_func_idx.try_jit:
// Fast path: native x86-64 W^X WASM JIT
    mov x0, x19
    ldr w1, [x28, #24]
    ldr x2, [x28]
    mov w3, w8
    ldr x4, [x28, #16]
    call wasm_jit_call
    cbnz w8, wasm_call_func_idx.ret_ok

// Fallback: stack-machine interpreter
    ldr w8, [x23]    // mov eax, [r14 + WT_PARAM_CNT]
    ldr w3, [x24, #24]    // mov ecx, [r15 + WF_TOTAL_LOCALS]
    cmp w3, #8192    // cmp ecx, WASM_LOCALS_CAP
    b.hi wasm_call_func_idx.ret_err

    add x21, x19, #368640    // lea r12, [rbx + WI_LOCALS]
    ldr x2, [x28]
    mov w4, #0
wasm_call_func_idx.copy_args:
    cmp w4, w8
    b.hs wasm_call_func_idx.zero_locs
    ldr x5, [x2, x4, lsl #3]
    str x5, [x21, x4, lsl #3]
    add w4, w4, #1
    b wasm_call_func_idx.copy_args
wasm_call_func_idx.zero_locs:
    cmp w4, w3
    b.hs wasm_call_func_idx.setup_vm
    str xzr, [x21, x4, lsl #3]
    add w4, w4, #1
    b wasm_call_func_idx.zero_locs

wasm_call_func_idx.setup_vm:
    mov w8, w3
    lsl x8, x8, #3
    add x8, x8, x21
    str x8, [x19, #96]    // mov [rbx + WI_LOCALS_TOP], rax

    ldr w8, [x28, #24]
    add x16, x19, #466944    // mov dword [rbx + WI_FRAMES + CF_FUNC_IDX], eax
    str w8, [x16, #0]
    add x16, x19, #466944    // mov dword [rbx + WI_FRAMES + CF_CTRL_BASE], 0
    str wzr, [x16, #4]
    add x16, x19, #466944    // mov qword [rbx + WI_FRAMES + CF_RET_PC], 0
    str xzr, [x16, #8]
    add x16, x19, #466944    // mov qword [rbx + WI_FRAMES + CF_CODE_END], 0
    str xzr, [x16, #16]
    add x16, x19, #466944    // mov qword [rbx + WI_FRAMES + CF_LOCALS_PTR], 0
    str xzr, [x16, #24]
    mov w14, #1    // mov dword [rbx + WI_FSP], 1
    str w14, [x19, #92]

    add x23, x19, #303104    // lea r14, [rbx + WI_VSTACK]
    add x16, x19, #434176    // mov dword [rbx + WI_CSTACK + CL_KIND], 0
    str wzr, [x16, #0]
    ldr w8, [x24, #28]    // mov eax, [r15 + WF_RES_ARITY]
    add x16, x19, #434176    // mov dword [rbx + WI_CSTACK + CL_RES_ARITY], eax
    str w8, [x16, #4]
    ldr x8, [x24, #8]    // mov rax, [r15 + WF_CODE_PTR]
    add x16, x19, #434176    // mov [rbx + WI_CSTACK + CL_START_PC], rax
    str x8, [x16, #8]
    add x16, x19, #434176    // mov [rbx + WI_CSTACK + CL_STACK_PTR], r14
    str x23, [x16, #16]
    add x16, x19, #434176    // mov dword [rbx + WI_CSTACK + CL_FRAME_IDX], 0
    str wzr, [x16, #24]
    mov w14, #1    // mov dword [rbx + WI_CSP], 1
    str w14, [x19, #88]

    ldr x22, [x24, #16]    // mov r13, [r15 + WF_CODE_END]
    ldr x21, [x24, #8]    // mov r12, [r15 + WF_CODE_PTR]
    add x24, x19, #368640    // lea r15, [rbx + WI_LOCALS]
    movz w20, #0x9400    // mov ebp, WASM_STEP_BUDGET
    movk w20, #0x7735, lsl #16

// ====================================================================
// Main Opcode Dispatch Loop
// ====================================================================
wasm_call_func_idx.dispatch:
    subs x20, x20, #1
    b.eq wasm_call_func_idx.trap
    cmp x21, x22
    b.hs wasm_call_func_idx.trap
    ldrb w8, [x21]
    add x21, x21, #1
    adrp x3, wasm_call_func_idx.wasm_op_table
    add x3, x3, :lo12:wasm_call_func_idx.wasm_op_table
    ldrsw x8, [x3, x8, lsl #2]
    add x8, x8, x3
    br x8

// ====================================================================
// Control Flow Opcodes
// ====================================================================
wasm_call_func_idx.op_trap:
    b wasm_call_func_idx.trap

wasm_call_func_idx.op_nop:
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_block:
    mov w9, #1
    b wasm_call_func_idx.enter_blk_or_loop
wasm_call_func_idx.op_loop:
    mov w9, #2
wasm_call_func_idx.enter_blk_or_loop:
    cmp x21, x22
    b.hs wasm_call_func_idx.trap
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #64
    b.eq wasm_call_func_idx.bl_arity0
    and w14, w8, #0xff
    cmp w14, #124
    b.lo wasm_call_func_idx.bl_typeidx
    and w14, w8, #0xff
    cmp w14, #127
    b.ls wasm_call_func_idx.bl_arity1
wasm_call_func_idx.bl_typeidx:
    mov x0, x21
    mov x1, x22
    call read_i32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w15, [x19, #60]    // cmp eax, [rbx + WI_TYPE_CNT]
    cmp w8, w15
    b.hs wasm_call_func_idx.trap
    lsl w8, w8, #5
    add x16, x19, x8    // mov r11d, [rbx + WI_TYPES + rax + WT_RES_CNT]
    ldr w10, [x16, #260]
// Multi-value block with params: adjust entry stack_ptr down by param_cnt
    add x16, x19, x8    // mov r8d, [rbx + WI_TYPES + rax + WT_PARAM_CNT]
    ldr w4, [x16, #256]
    b wasm_call_func_idx.bl_push_p
wasm_call_func_idx.bl_arity0:
    add x21, x21, #1
    mov w10, #0
    mov w4, #0
    b wasm_call_func_idx.bl_push_p
wasm_call_func_idx.bl_arity1:
    add x21, x21, #1
    mov w10, #1
    mov w4, #0
wasm_call_func_idx.bl_push_p:
    ldr w8, [x19, #88]    // mov eax, [rbx + WI_CSP]
    cmp w8, #1024    // cmp eax, WASM_CSTACK_CAP
    b.hs wasm_call_func_idx.trap
    mov w3, w8
    lsl w3, w3, #5
    add x2, x19, x3    // lea rdx, [rbx + WI_CSTACK + rcx]
    add x2, x2, #434176
    str w9, [x2]    // mov [rdx + CL_KIND], r10d
    str w10, [x2, #4]    // mov [rdx + CL_RES_ARITY], r11d
    str x21, [x2, #8]    // mov [rdx + CL_START_PC], r12
    lsl x4, x4, #3
    mov x5, x23
    sub x5, x5, x4
    str x5, [x2, #16]    // mov [rdx + CL_STACK_PTR], r9
    ldr w4, [x19, #92]    // mov r8d, [rbx + WI_FSP]
    sub w4, w4, #1
    str w4, [x2, #24]    // mov [rdx + CL_FRAME_IDX], r8d
    add w8, w8, #1
    str w8, [x19, #88]    // mov [rbx + WI_CSP], eax
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_if:
    cmp x21, x22
    b.hs wasm_call_func_idx.trap
    ldrb w8, [x21]
    and w14, w8, #0xff
    cmp w14, #64
    b.eq wasm_call_func_idx.if_arity0
    and w14, w8, #0xff
    cmp w14, #124
    b.lo wasm_call_func_idx.if_typeidx
    and w14, w8, #0xff
    cmp w14, #127
    b.ls wasm_call_func_idx.if_arity1
wasm_call_func_idx.if_typeidx:
    mov x0, x21
    mov x1, x22
    call read_i32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w15, [x19, #60]    // cmp eax, [rbx + WI_TYPE_CNT]
    cmp w8, w15
    b.hs wasm_call_func_idx.trap
    lsl w8, w8, #5
    add x16, x19, x8    // mov r11d, [rbx + WI_TYPES + rax + WT_RES_CNT]
    ldr w10, [x16, #260]
    add x16, x19, x8    // mov r8d, [rbx + WI_TYPES + rax + WT_PARAM_CNT]
    ldr w4, [x16, #256]
    b wasm_call_func_idx.if_pop
wasm_call_func_idx.if_arity0:
    add x21, x21, #1
    mov w10, #0
    mov w4, #0
    b wasm_call_func_idx.if_pop
wasm_call_func_idx.if_arity1:
    add x21, x21, #1
    mov w10, #1
    mov w4, #0
wasm_call_func_idx.if_pop:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    sub x23, x23, #8
    ldr x8, [x23]
    cbz w8, wasm_call_func_idx.if_false
    mov w9, #3
    b wasm_call_func_idx.bl_push_p
wasm_call_func_idx.if_false:
    mov x0, x21
    mov x1, x22
    mov w2, #0
    mov w3, #1
    stp x4, x10, [x28, #-16]!
    call wasm_skip_block
    ldp x4, x10, [x28], #16
    cbz x8, wasm_call_func_idx.trap
    mov x21, x8
    cbz w2, wasm_call_func_idx.dispatch
    mov w9, #3
    b wasm_call_func_idx.bl_push_p

wasm_call_func_idx.op_else:
    ldr w8, [x19, #88]    // mov eax, [rbx + WI_CSP]
    cbz w8, wasm_call_func_idx.trap
    sub w8, w8, #1
    str w8, [x19, #88]    // mov [rbx + WI_CSP], eax
    mov x0, x21
    mov x1, x22
    mov w2, #0
    mov w3, #0
    call wasm_skip_block
    cbz x8, wasm_call_func_idx.trap
    mov x21, x8
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_end:
    ldr w8, [x19, #88]    // mov eax, [rbx + WI_CSP]
    cbz w8, wasm_call_func_idx.trap
    sub w8, w8, #1
    str w8, [x19, #88]    // mov [rbx + WI_CSP], eax
    mov w3, w8
    lsl w3, w3, #5
    add x2, x19, x3    // lea rdx, [rbx + WI_CSTACK + rcx]
    add x2, x2, #434176
    // cmp dword [rdx + CL_KIND], 0
    ldr w14, [x2]
    cbz w14, wasm_call_func_idx.do_func_return
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_br_if:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    mov w9, w8
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    sub x23, x23, #8
    ldr x8, [x23]
    cbz w8, wasm_call_func_idx.dispatch
    mov w8, w9
    b wasm_call_func_idx.do_branch

wasm_call_func_idx.op_br:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    b wasm_call_func_idx.do_branch

wasm_call_func_idx.op_br_table:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    sub x23, x23, #8
    ldr x10, [x23]
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    mov w9, w8
    stp x9, x10, [x28, #-16]!
    str xzr, [x28, #-8]!
    mov w10, #0
wasm_call_func_idx.brt_loop:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.brt_err
    mov x21, x2
    ldr w3, [x28, #16]
    ldr w15, [x28, #8]
    cmp w10, w15
    b.eq wasm_call_func_idx.brt_def
    cmp w10, w3
    b.ne wasm_call_func_idx.brt_next
    str x8, [x28]
wasm_call_func_idx.brt_next:
    add w10, w10, #1
    b wasm_call_func_idx.brt_loop
wasm_call_func_idx.brt_def:
    ldr w15, [x28, #8]
    cmp w3, w15
    b.lo wasm_call_func_idx.brt_done
    str x8, [x28]
wasm_call_func_idx.brt_done:
    ldr x8, [x28], #8
    add x28, x28, #16
    b wasm_call_func_idx.do_branch
wasm_call_func_idx.brt_err:
    add x28, x28, #24
    b wasm_call_func_idx.trap

wasm_call_func_idx.do_branch:
    ldr w3, [x19, #92]    // mov ecx, [rbx + WI_FSP]
    sub w3, w3, #1
    lsl w3, w3, #5
    add x16, x19, x3    // mov r8d, [rbx + WI_FRAMES + rcx + CF_CTRL_BASE]
    add x16, x16, #466944
    ldr w4, [x16, #4]
    ldr w2, [x19, #88]    // mov edx, [rbx + WI_CSP]
    sub w2, w2, #1
    sub w2, w2, w8
    cmp w2, w4
    b.lt wasm_call_func_idx.trap
    mov w3, w2
    lsl w3, w3, #5
    add x5, x19, x3    // lea r9, [rbx + WI_CSTACK + rcx]
    add x5, x5, #434176

    ldr w9, [x5]    // mov r10d, [r9 + CL_KIND]
    cmp w9, #2
    b.eq wasm_call_func_idx.br_loop
    cbz w9, wasm_call_func_idx.do_func_return

// Multi-value block/if branch: preserve CL_RES_ARITY (0..4) values!
    ldr w3, [x5, #4]    // mov ecx, [r9 + CL_RES_ARITY]
    cbz w3, wasm_call_func_idx.br_blk_nores
    mov x4, x3
    lsl x4, x4, #3
    mov x9, x23
    sub x9, x9, x4    // src = r14 - arity*8
    ldr x10, [x5, #16]    // mov r11, [r9 + CL_STACK_PTR]  ; dst = target entry sp
    cmp x9, x10
    b.eq wasm_call_func_idx.br_blk_sp_done
    mov w4, #0
wasm_call_func_idx.br_mv_l:
    cmp w4, w3
    b.hs wasm_call_func_idx.br_blk_sp_done
    ldr x0, [x9, x4, lsl #3]
    str x0, [x10, x4, lsl #3]
    add w4, w4, #1
    b wasm_call_func_idx.br_mv_l
wasm_call_func_idx.br_blk_sp_done:
    lsl x3, x3, #3
    add x23, x10, x3
    b wasm_call_func_idx.br_blk_skip
wasm_call_func_idx.br_blk_nores:
    ldr x23, [x5, #16]    // mov r14, [r9 + CL_STACK_PTR]
wasm_call_func_idx.br_blk_skip:
    str w2, [x19, #88]    // mov [rbx + WI_CSP], edx
    mov x0, x21
    mov x1, x22
    mov w2, w8
    mov w3, #0
    call wasm_skip_block
    cbz x8, wasm_call_func_idx.trap
    mov x21, x8
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.br_loop:
    add w2, w2, #1
    str w2, [x19, #88]    // mov [rbx + WI_CSP], edx
    ldr x23, [x5, #16]    // mov r14, [r9 + CL_STACK_PTR]
    ldr x21, [x5, #8]    // mov r12, [r9 + CL_START_PC]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_return:
wasm_call_func_idx.do_func_return:
    ldr w8, [x19, #92]    // mov eax, [rbx + WI_FSP]
    cbz w8, wasm_call_func_idx.trap
    sub w8, w8, #1
    str w8, [x19, #92]    // mov [rbx + WI_FSP], eax
    mov w3, w8
    lsl w3, w3, #5
    add x4, x19, x3    // lea r8, [rbx + WI_FRAMES + rcx]
    add x4, x4, #466944

    ldr w2, [x4, #4]    // mov edx, [r8 + CF_CTRL_BASE]
    str w2, [x19, #88]    // mov [rbx + WI_CSP], edx
    lsl w2, w2, #5
    add x5, x19, x2    // lea r9, [rbx + WI_CSTACK + rdx]
    add x5, x5, #434176

    ldr w3, [x5, #4]    // mov ecx, [r9 + CL_RES_ARITY]
    cbz w3, wasm_call_func_idx.ret_void
    mov x9, x3
    lsl x9, x9, #3
    mov x1, x23
    sub x1, x1, x9
    ldr x0, [x5, #16]    // mov rdi, [r9 + CL_STACK_PTR]
    mov w10, #0
wasm_call_func_idx.ret_mv_l:
    cmp w10, w3
    b.hs wasm_call_func_idx.ret_mv_done
    ldr x9, [x1, x10, lsl #3]
    str x9, [x0, x10, lsl #3]
    add w10, w10, #1
    b wasm_call_func_idx.ret_mv_l
wasm_call_func_idx.ret_mv_done:
    lsl x3, x3, #3
    add x23, x0, x3
    b wasm_call_func_idx.ret_pop_frame
wasm_call_func_idx.ret_void:
    ldr x23, [x5, #16]    // mov r14, [r9 + CL_STACK_PTR]

wasm_call_func_idx.ret_pop_frame:
    str x24, [x19, #96]    // mov [rbx + WI_LOCALS_TOP], r15
    cbz w8, wasm_call_func_idx.exec_ok
    ldr x21, [x4, #8]    // mov r12, [r8 + CF_RET_PC]
    ldr x22, [x4, #16]    // mov r13, [r8 + CF_CODE_END]
    ldr x24, [x4, #24]    // mov r15, [r8 + CF_LOCALS_PTR]
    b wasm_call_func_idx.dispatch

// ---- call (0x10) & call_indirect (0x11) ----
wasm_call_func_idx.op_call:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w15, [x19, #64]    // cmp eax, [rbx + WI_FUNC_CNT]
    cmp w8, w15
    b.hs wasm_call_func_idx.trap
    mov w9, w8
    b wasm_call_func_idx.op_call_invoke

wasm_call_func_idx.op_call_indirect:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov w9, w8    // expected type_idx
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    cbnz w8, wasm_call_func_idx.trap
    mov x21, x2
    ldr w15, [x19, #60]    // cmp r10d, [rbx + WI_TYPE_CNT]
    cmp w9, w15
    b.hs wasm_call_func_idx.trap
    // cmp dword [rbx + WI_HAS_TABLE], 0
    ldr w14, [x19, #136]
    cbz w14, wasm_call_func_idx.trap
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    sub x23, x23, #8
    ldr x8, [x23]
    ldr w15, [x19, #128]    // cmp eax, [rbx + WI_TABLE_LEN]
    cmp w8, w15
    b.hs wasm_call_func_idx.trap
    add x16, x19, x8, lsl #2    // mov edx, [rbx + WI_TABLE + rax * 4]
    add x16, x16, #286720
    ldr w2, [x16, #256]
    ldr w15, [x19, #64]    // cmp edx, [rbx + WI_FUNC_CNT]
    cmp w2, w15
    b.hs wasm_call_func_idx.trap
    mov w8, w2
    lsl w8, w8, #5
    add x16, x19, x8    // mov ecx, [rbx + WI_FUNCS + rax + WF_TYPE_IDX]
    ldr w3, [x16, #8448]
    cmp w3, w9
    b.eq wasm_call_func_idx.ci_type_ok
    lsl w3, w3, #5
    add x4, x19, x3    // lea r8, [rbx + WI_TYPES + rcx]
    add x4, x4, #256
    mov w8, w9
    lsl w8, w8, #5
    add x5, x19, x8    // lea r9, [rbx + WI_TYPES + rax]
    add x5, x5, #256
    ldr w8, [x4]    // mov eax, [r8 + WT_PARAM_CNT]
    ldr w15, [x5]    // cmp eax, [r9 + WT_PARAM_CNT]
    cmp w8, w15
    b.ne wasm_call_func_idx.trap
    ldr w3, [x4, #4]    // mov ecx, [r8 + WT_RES_CNT]
    ldr w15, [x5, #4]    // cmp ecx, [r9 + WT_RES_CNT]
    cmp w3, w15
    b.ne wasm_call_func_idx.trap
    ldr x0, [x4, #8]    // mov rdi, [r8 + WT_PARAMS_PTR]
    ldr x1, [x5, #8]    // mov rsi, [r9 + WT_PARAMS_PTR]
    mov w10, #0
wasm_call_func_idx.ci_pchk:
    cmp w10, w8
    b.hs wasm_call_func_idx.ci_rchk
    ldrb w14, [x0, x10]
    bfi x3, x14, #0, #8
    and w14, w3, #0xff
    ldrb w15, [x1, x10]
    cmp w14, w15
    b.ne wasm_call_func_idx.trap
    add w10, w10, #1
    b wasm_call_func_idx.ci_pchk
wasm_call_func_idx.ci_rchk:
    ldr w8, [x4, #4]    // mov eax, [r8 + WT_RES_CNT]
    ldr x0, [x4, #16]    // mov rdi, [r8 + WT_RESULTS_PTR]
    ldr x1, [x5, #16]    // mov rsi, [r9 + WT_RESULTS_PTR]
    mov w10, #0
wasm_call_func_idx.ci_rchk_l:
    cmp w10, w8
    b.hs wasm_call_func_idx.ci_type_ok
    ldrb w14, [x0, x10]
    bfi x3, x14, #0, #8
    and w14, w3, #0xff
    ldrb w15, [x1, x10]
    cmp w14, w15
    b.ne wasm_call_func_idx.trap
    add w10, w10, #1
    b wasm_call_func_idx.ci_rchk_l
wasm_call_func_idx.ci_type_ok:
    mov w9, w2

wasm_call_func_idx.op_call_invoke:
    mov w8, w9
    lsl w8, w8, #5
    add x4, x19, x8    // lea r8, [rbx + WI_FUNCS + rax]
    add x4, x4, #8192
    add x4, x4, #256
    ldr w3, [x4]    // mov ecx, [r8 + WF_TYPE_IDX]
    lsl w3, w3, #5
    add x16, x19, x3    // mov r9d, [rbx + WI_TYPES + rcx + WT_PARAM_CNT]
    ldr w5, [x16, #256]

// Check value stack has param_cnt values
    mov w3, w5
    lsl x3, x3, #3
    add x0, x19, #303104    // lea rdi, [rbx + WI_VSTACK]
    add x0, x0, x3
    cmp x23, x0
    b.lo wasm_call_func_idx.trap
    sub x23, x23, x3    // r14 now points to popped args[0..param_cnt-1]!

// Is callee an imported host function (WF_CODE_PTR == 0)?
    // cmp qword [r8 + WF_CODE_PTR], 0
    ldr x14, [x4, #8]
    cbz x14, wasm_call_func_idx.call_import_host

    ldr w8, [x19, #92]    // mov eax, [rbx + WI_FSP]
    cmp w8, #512    // cmp eax, WASM_FRAMES_CAP
    b.hs wasm_call_func_idx.trap
    ldr w2, [x19, #88]    // mov edx, [rbx + WI_CSP]
    cmp w2, #1024    // cmp edx, WASM_CSTACK_CAP
    b.hs wasm_call_func_idx.trap

    ldr x0, [x19, #96]    // mov rdi, [rbx + WI_LOCALS_TOP]
    ldr w1, [x4, #24]    // mov esi, [r8 + WF_TOTAL_LOCALS]
    mov x3, x1
    lsl x3, x3, #3
    add x10, x0, x3
    add x3, x19, #434176    // lea rcx, [rbx + WI_LOCALS_END]
    cmp x10, x3
    b.hi wasm_call_func_idx.trap
    str x10, [x19, #96]    // mov [rbx + WI_LOCALS_TOP], r11

    mov w3, #0
wasm_call_func_idx.call_cp_args:
    cmp w3, w5
    b.hs wasm_call_func_idx.call_zero_loc
    ldr x10, [x23, x3, lsl #3]
    str x10, [x0, x3, lsl #3]
    add w3, w3, #1
    b wasm_call_func_idx.call_cp_args
wasm_call_func_idx.call_zero_loc:
    cmp w3, w1
    b.hs wasm_call_func_idx.call_push_frames
    str xzr, [x0, x3, lsl #3]
    add w3, w3, #1
    b wasm_call_func_idx.call_zero_loc

wasm_call_func_idx.call_push_frames:
    mov w3, w8
    lsl w3, w3, #5
    add x10, x19, x3    // lea r11, [rbx + WI_FRAMES + rcx]
    add x10, x10, #466944
    str w9, [x10]    // mov [r11 + CF_FUNC_IDX], r10d
    str w2, [x10, #4]    // mov [r11 + CF_CTRL_BASE], edx
    str x21, [x10, #8]    // mov [r11 + CF_RET_PC], r12
    str x22, [x10, #16]    // mov [r11 + CF_CODE_END], r13
    str x24, [x10, #24]    // mov [r11 + CF_LOCALS_PTR], r15
    add w8, w8, #1
    str w8, [x19, #92]    // mov [rbx + WI_FSP], eax

    mov w3, w2
    lsl w3, w3, #5
    add x10, x19, x3    // lea r11, [rbx + WI_CSTACK + rcx]
    add x10, x10, #434176
    str wzr, [x10]    // mov dword [r11 + CL_KIND], 0
    ldr w3, [x4, #28]    // mov ecx, [r8 + WF_RES_ARITY]
    str w3, [x10, #4]    // mov [r11 + CL_RES_ARITY], ecx
    ldr x3, [x4, #8]    // mov rcx, [r8 + WF_CODE_PTR]
    str x3, [x10, #8]    // mov [r11 + CL_START_PC], rcx
    str x23, [x10, #16]    // mov [r11 + CL_STACK_PTR], r14
    sub w8, w8, #1
    str w8, [x10, #24]    // mov [r11 + CL_FRAME_IDX], eax
    add w2, w2, #1
    str w2, [x19, #88]    // mov [rbx + WI_CSP], edx

    mov x24, x0
    ldr x21, [x4, #8]    // mov r12, [r8 + WF_CODE_PTR]
    ldr x22, [x4, #16]    // mov r13, [r8 + WF_CODE_END]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.call_import_host:
// r8 = WasmFunc*, r9d = param_cnt, r14 = args_ptr on VSTACK
    ldr w8, [x4, #4]    // mov eax, [r8 + WF_LOCAL_CNT]  ; imp_idx
    lsl w8, w8, #5
    add x1, x19, x8    // lea rsi, [rbx + WI_IMPORTS + rax]
    add x1, x1, #282624
    add x1, x1, #256
    ldr w8, [x4, #28]    // mov eax, [r8 + WF_RES_ARITY]
    sub x28, x28, #16
    str x8, [x28, #8]    // save res_arity
    str xzr, [x28]    // ret_val
    mov x0, x19
    mov x2, x23    // args_ptr
    mov w3, w5    // argc
    mov x4, x28    // ret_out_ptr
    call wasi_dispatch_import
    ldr x3, [x28]    // ret_val
    ldr x2, [x28, #8]    // res_arity
    add x28, x28, #16
    cmp x8, #1    // proc_exit -> clean top-level exit!
    b.eq wasm_call_func_idx.exec_ok_exit
    cmp x8, #0
    b.mi wasm_call_func_idx.trap
    cbz w2, wasm_call_func_idx.dispatch
    add x3, x19, #368640
    cmp x23, x3
    b.hs wasm_call_func_idx.trap
    str x3, [x23]
    add x23, x23, #8
    b wasm_call_func_idx.dispatch

// ---- drop (0x1A), select (0x1B), typed select (0x1C) ----
wasm_call_func_idx.op_drop:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    sub x23, x23, #8
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_select_t:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    add x21, x2, x8
    cmp x21, x22
    b.hi wasm_call_func_idx.trap
wasm_call_func_idx.op_select:
    add x3, x19, #303104    // lea rcx, [rbx + WI_VSTACK + 24]
    add x3, x3, #24
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    ldr x2, [x23, #-16]
    sub x23, x23, #16
    cbnz w8, wasm_call_func_idx.dispatch
    str x2, [x23, #-8]
    b wasm_call_func_idx.dispatch

// ====================================================================
// Variable Opcodes
// ====================================================================
wasm_call_func_idx.op_local_get:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    cmp w8, #8192    // cmp eax, WASM_LOCALS_CAP
    b.hs wasm_call_func_idx.trap
    add x3, x24, x8, lsl #3
    add x3, x3, #8
    ldr x15, [x19, #96]    // cmp rcx, [rbx + WI_LOCALS_TOP]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x8, [x24, x8, lsl #3]
    add x3, x19, #368640
    cmp x23, x3
    b.hs wasm_call_func_idx.trap
    str x8, [x23]
    add x23, x23, #8
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_local_set:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    cmp w8, #8192    // cmp eax, WASM_LOCALS_CAP
    b.hs wasm_call_func_idx.trap
    add x3, x24, x8, lsl #3
    add x3, x3, #8
    ldr x15, [x19, #96]    // cmp rcx, [rbx + WI_LOCALS_TOP]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    sub x23, x23, #8
    ldr x3, [x23]
    str x3, [x24, x8, lsl #3]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_local_tee:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    cmp w8, #8192    // cmp eax, WASM_LOCALS_CAP
    b.hs wasm_call_func_idx.trap
    add x3, x24, x8, lsl #3
    add x3, x3, #8
    ldr x15, [x19, #96]    // cmp rcx, [rbx + WI_LOCALS_TOP]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x3, [x23, #-8]
    str x3, [x24, x8, lsl #3]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_global_get:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w15, [x19, #68]    // cmp eax, [rbx + WI_GLOBAL_CNT]
    cmp w8, w15
    b.hs wasm_call_func_idx.trap
    lsl w8, w8, #4
    add x16, x19, x8    // mov rax, [rbx + WI_GLOBALS + rax + WG_VAL]
    add x16, x16, #139264
    ldr x8, [x16, #256]
    add x3, x19, #368640
    cmp x23, x3
    b.hs wasm_call_func_idx.trap
    str x8, [x23]
    add x23, x23, #8
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_global_set:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w15, [x19, #68]    // cmp eax, [rbx + WI_GLOBAL_CNT]
    cmp w8, w15
    b.hs wasm_call_func_idx.trap
    lsl w8, w8, #4
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    sub x23, x23, #8
    ldr x3, [x23]
    add x16, x19, x8    // mov [rbx + WI_GLOBALS + rax + WG_VAL], rcx
    add x16, x16, #139264
    str x3, [x16, #256]
    b wasm_call_func_idx.dispatch

// ====================================================================
// Linear Memory Load / Store Opcodes
// ====================================================================

wasm_call_func_idx.op_i32_load:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    add x8, x8, x2
    add x3, x8, #4
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    ldr w8, [x8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_load:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    add x8, x8, x2
    add x3, x8, #8
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    ldr x8, [x8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_load8_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    add x8, x8, x2
    add x3, x8, #1
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    ldrsb w8, [x8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_load8_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    add x8, x8, x2
    add x3, x8, #1
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    ldrb w8, [x8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_load16_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    add x8, x8, x2
    add x3, x8, #2
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    ldrsh w8, [x8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_load16_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    add x8, x8, x2
    add x3, x8, #2
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    ldrh w8, [x8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_load8_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    add x8, x8, x2
    add x3, x8, #1
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    ldrsb x8, [x8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_load16_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    add x8, x8, x2
    add x3, x8, #2
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    ldrsh x8, [x8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_load32_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    add x8, x8, x2
    add x3, x8, #4
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    ldrsw x8, [x8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_store:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr x9, [x23, #-8]
    ldr w2, [x23, #-16]
    sub x23, x23, #16
    add x8, x8, x2
    add x3, x8, #4
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    str w9, [x8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_store:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr x9, [x23, #-8]
    ldr w2, [x23, #-16]
    sub x23, x23, #16
    add x8, x8, x2
    add x3, x8, #8
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    str x9, [x8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_store8:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr x9, [x23, #-8]
    ldr w2, [x23, #-16]
    sub x23, x23, #16
    add x8, x8, x2
    add x3, x8, #1
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    strb w9, [x8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_store16:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x0, x2
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w14, [x19, #56]
    cbz w14, wasm_call_func_idx.trap
    ldr x9, [x23, #-8]
    ldr w2, [x23, #-16]
    sub x23, x23, #16
    add x8, x8, x2
    add x3, x8, #2
    ldr x15, [x19, #32]
    cmp x3, x15
    b.hi wasm_call_func_idx.trap
    ldr x15, [x19, #24]
    add x8, x8, x15
    strh w9, [x8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_mem_size:
    cmp x21, x22
    b.hs wasm_call_func_idx.trap
    add x21, x21, #1
    ldr w8, [x19, #48]    // mov eax, [rbx + WI_MEM_PAGES]
    add x3, x19, #368640
    cmp x23, x3
    b.hs wasm_call_func_idx.trap
    str x8, [x23]
    add x23, x23, #8
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_mem_grow:
    cmp x21, x22
    b.hs wasm_call_func_idx.trap
    add x21, x21, #1
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w1, [x23, #-8]
    mov x0, x19
    call wasm_mem_grow_helper
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

// ====================================================================
// 0xFC Prefix: Saturating Float-to-Int (0..7) + Bulk Memory (8..11)
// ====================================================================
wasm_call_func_idx.op_fc_prefix:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    cbz w8, wasm_call_func_idx.fc_i32_trunc_sat_f32_s
    cmp w8, #1
    b.eq wasm_call_func_idx.fc_i32_trunc_sat_f32_u
    cmp w8, #2
    b.eq wasm_call_func_idx.fc_i32_trunc_sat_f64_s
    cmp w8, #3
    b.eq wasm_call_func_idx.fc_i32_trunc_sat_f64_u
    cmp w8, #4
    b.eq wasm_call_func_idx.fc_i64_trunc_sat_f32_s
    cmp w8, #5
    b.eq wasm_call_func_idx.fc_i64_trunc_sat_f32_u
    cmp w8, #6
    b.eq wasm_call_func_idx.fc_i64_trunc_sat_f64_s
    cmp w8, #7
    b.eq wasm_call_func_idx.fc_i64_trunc_sat_f64_u
    cmp w8, #8
    b.eq wasm_call_func_idx.fc_mem_init
    cmp w8, #9
    b.eq wasm_call_func_idx.fc_data_drop
    cmp w8, #10
    b.eq wasm_call_func_idx.fc_mem_copy
    cmp w8, #11
    b.eq wasm_call_func_idx.fc_mem_fill
    b wasm_call_func_idx.trap

wasm_call_func_idx.fc_i32_trunc_sat_f32_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fcmp s0, s0
    b.vs wasm_call_func_idx.fcs_zero
    adrp x16, c_f32_i32_max
    ldr s16, [x16, :lo12:c_f32_i32_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.fcs_i32_max
    adrp x16, c_f32_i32_min
    ldr s16, [x16, :lo12:c_f32_i32_min]
    fcmp s0, s16
    b.le wasm_call_func_idx.fcs_i32_min
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s0
    tbnz w12, #31, .Lt1
    mov w8, #0x80000000
.Lt1:
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.fcs_i32_max:
    mov x14, #0x7fffffff
    str x14, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.fcs_i32_min:
    mov w8, #0x80000000
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.fcs_zero:
    str xzr, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_i32_trunc_sat_f32_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fcmp s0, s0
    b.vs wasm_call_func_idx.fcs_zero
    adrp x16, c_f32_zero
    ldr s16, [x16, :lo12:c_f32_zero]
    fcmp s0, s16
    b.le wasm_call_func_idx.fcs_zero
    adrp x16, c_f32_u32_max
    ldr s16, [x16, :lo12:c_f32_u32_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.fcs_u32_max
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt2
    mov x8, #0x8000000000000000
.Lt2:
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.fcs_u32_max:
    mov w8, #-1
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_i32_trunc_sat_f64_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fcmp d0, d0
    b.vs wasm_call_func_idx.fcs_zero
    adrp x16, c_f64_i32_max
    ldr d16, [x16, :lo12:c_f64_i32_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.fcs_i32_max
    adrp x16, c_f64_i32_min
    ldr d16, [x16, :lo12:c_f64_i32_min]
    fcmp d0, d16
    b.le wasm_call_func_idx.fcs_i32_min
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt3
    mov w8, #0x80000000
.Lt3:
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_i32_trunc_sat_f64_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fcmp d0, d0
    b.vs wasm_call_func_idx.fcs_zero
    adrp x16, c_f64_zero
    ldr d16, [x16, :lo12:c_f64_zero]
    fcmp d0, d16
    b.le wasm_call_func_idx.fcs_zero
    adrp x16, c_f64_u32_max
    ldr d16, [x16, :lo12:c_f64_u32_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.fcs_u32_max
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt4
    mov x8, #0x8000000000000000
.Lt4:
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_i64_trunc_sat_f32_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fcmp s0, s0
    b.vs wasm_call_func_idx.fcs_zero
    adrp x16, c_f32_i64_max
    ldr s16, [x16, :lo12:c_f32_i64_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.fcs_i64_max
    adrp x16, c_f32_i64_min
    ldr s16, [x16, :lo12:c_f32_i64_min]
    fcmp s0, s16
    b.le wasm_call_func_idx.fcs_i64_min
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt5
    mov x8, #0x8000000000000000
.Lt5:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.fcs_i64_max:
    mov x8, #0x7fffffffffffffff
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.fcs_i64_min:
    mov x8, #0x8000000000000000
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_i64_trunc_sat_f32_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fcmp s0, s0
    b.vs wasm_call_func_idx.fcs_zero
    adrp x16, c_f32_zero
    ldr s16, [x16, :lo12:c_f32_zero]
    fcmp s0, s16
    b.le wasm_call_func_idx.fcs_zero
    adrp x16, c_f32_u64_max
    ldr s16, [x16, :lo12:c_f32_u64_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.fcs_u64_max
    adrp x16, c_f32_i64_max
    ldr s16, [x16, :lo12:c_f32_i64_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.fcs_f32_u64_hi
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt6
    mov x8, #0x8000000000000000
.Lt6:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.fcs_f32_u64_hi:
    adrp x16, c_f32_i64_max
    ldr s16, [x16, :lo12:c_f32_i64_max]
    fsub s0, s0, s16
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt7
    mov x8, #0x8000000000000000
.Lt7:
    mov x2, #0x8000000000000000
    orr x8, x8, x2
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.fcs_u64_max:
    mov x8, #-1
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_i64_trunc_sat_f64_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fcmp d0, d0
    b.vs wasm_call_func_idx.fcs_zero
    adrp x16, c_f64_i64_max
    ldr d16, [x16, :lo12:c_f64_i64_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.fcs_i64_max
    adrp x16, c_f64_i64_min
    ldr d16, [x16, :lo12:c_f64_i64_min]
    fcmp d0, d16
    b.le wasm_call_func_idx.fcs_i64_min
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt8
    mov x8, #0x8000000000000000
.Lt8:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_i64_trunc_sat_f64_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fcmp d0, d0
    b.vs wasm_call_func_idx.fcs_zero
    adrp x16, c_f64_zero
    ldr d16, [x16, :lo12:c_f64_zero]
    fcmp d0, d16
    b.le wasm_call_func_idx.fcs_zero
    adrp x16, c_f64_u64_max
    ldr d16, [x16, :lo12:c_f64_u64_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.fcs_u64_max
    adrp x16, c_f64_i64_max
    ldr d16, [x16, :lo12:c_f64_i64_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.fcs_f64_u64_hi
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt9
    mov x8, #0x8000000000000000
.Lt9:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.fcs_f64_u64_hi:
    adrp x16, c_f64_i64_max
    ldr d16, [x16, :lo12:c_f64_i64_max]
    fsub d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt10
    mov x8, #0x8000000000000000
.Lt10:
    mov x2, #0x8000000000000000
    orr x8, x8, x2
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_mem_init:
    mov x0, x21
    mov x1, x22
    call read_u32_leb    // data_idx
    cbz x2, wasm_call_func_idx.trap
    mov w9, w8
    mov x0, x2
    mov x1, x22
    call read_u32_leb    // mem_idx (0)
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    add x3, x19, #303104    // lea rcx, [rbx + WI_VSTACK + 24]
    add x3, x3, #24
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w4, [x23, #-8]    // n
    ldr w5, [x23, #-16]    // src_off
    ldr w8, [x23, #-24]    // dst_off
    sub x23, x23, #24
    ldr w15, [x19, #148]    // cmp r10d, [rbx + WI_DATASEG_CNT]
    cmp w9, w15
    b.hs wasm_call_func_idx.trap
    mov w13, #24    // imul r11d, r10d, WDS_SIZE
    mul w10, w9, w13
    add x10, x19, x10    // lea r11, [rbx + WI_DATASEGS + r11]
    add x10, x10, #294912
    add x10, x10, #256
    // cmp dword [r11 + WDS_DROPPED], 0
    ldr w14, [x10, #12]
    cbnz w14, wasm_call_func_idx.mi_dropped
    ldr w3, [x10, #8]    // mov ecx, [r11 + WDS_LEN]
    add x2, x5, x4
    cmp x2, x3
    b.hi wasm_call_func_idx.trap
    add x2, x8, x4
    ldr x15, [x19, #32]    // cmp rdx, [rbx + WI_MEM_LEN]
    cmp x2, x15
    b.hi wasm_call_func_idx.trap
    cbz w4, wasm_call_func_idx.dispatch
    ldr x0, [x19, #24]    // mov rdi, [rbx + WI_MEM_PTR]
    add x0, x0, x8
    ldr x1, [x10]    // mov rsi, [r11 + WDS_PTR]
    add x1, x1, x5
    mov x2, x4
    call mem_copy
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.mi_dropped:
// Spec: memory.init on dropped segment traps if n > 0 or src > 0 or dst > mem_len
    cbnz w4, wasm_call_func_idx.trap
    cbnz w5, wasm_call_func_idx.trap
    ldr x15, [x19, #32]    // cmp rax, [rbx + WI_MEM_LEN]
    cmp x8, x15
    b.hi wasm_call_func_idx.trap
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_data_drop:
    mov x0, x21
    mov x1, x22
    call read_u32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    ldr w15, [x19, #148]    // cmp eax, [rbx + WI_DATASEG_CNT]
    cmp w8, w15
    b.hs wasm_call_func_idx.trap
    mov w13, #24    // imul eax, WDS_SIZE
    mul w8, w8, w13
    mov w14, #1    // mov dword [rbx + WI_DATASEGS + rax + WDS_DROPPED], 1
    add x16, x19, x8
    add x16, x16, #294912
    str w14, [x16, #268]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_mem_copy:
    add x3, x21, #2
    cmp x3, x22
    b.hi wasm_call_func_idx.trap
    add x21, x21, #2    // skip dst_mem, src_mem (0x00, 0x00)
    add x3, x19, #303104    // lea rcx, [rbx + WI_VSTACK + 24]
    add x3, x3, #24
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w4, [x23, #-8]    // n
    ldr w5, [x23, #-16]    // src
    ldr w8, [x23, #-24]    // dst
    sub x23, x23, #24
    add x2, x5, x4
    ldr x15, [x19, #32]    // cmp rdx, [rbx + WI_MEM_LEN]
    cmp x2, x15
    b.hi wasm_call_func_idx.trap
    add x2, x8, x4
    ldr x15, [x19, #32]    // cmp rdx, [rbx + WI_MEM_LEN]
    cmp x2, x15
    b.hi wasm_call_func_idx.trap
    cbz w4, wasm_call_func_idx.dispatch
    ldr x0, [x19, #24]    // mov rdi, [rbx + WI_MEM_PTR]
    mov x1, x0
    add x0, x0, x8
    add x1, x1, x5
    mov x3, x4
    cmp x0, x1
    b.ls wasm_call_func_idx.mc_fwd
// Backward copy for overlapping dst > src
    add x0, x0, x3
    sub x0, x0, #1
    add x1, x1, x3
    sub x1, x1, #1
    bl __rep_movsb_down
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.mc_fwd:
    bl __rep_movsb
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.fc_mem_fill:
    cmp x21, x22
    b.hs wasm_call_func_idx.trap
    add x21, x21, #1    // skip mem_idx (0x00)
    add x3, x19, #303104    // lea rcx, [rbx + WI_VSTACK + 24]
    add x3, x3, #24
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w4, [x23, #-8]    // n
    ldr w5, [x23, #-16]    // val
    ldr w8, [x23, #-24]    // dst
    sub x23, x23, #24
    add x2, x8, x4
    ldr x15, [x19, #32]    // cmp rdx, [rbx + WI_MEM_LEN]
    cmp x2, x15
    b.hi wasm_call_func_idx.trap
    cbz w4, wasm_call_func_idx.dispatch
    ldr x0, [x19, #24]    // mov rdi, [rbx + WI_MEM_PTR]
    add x0, x0, x8
    mov w1, w5
    mov x2, x4
    call mem_set
    b wasm_call_func_idx.dispatch

// ====================================================================
// Constant Opcodes
// ====================================================================
wasm_call_func_idx.op_i32_const:
    mov x0, x21
    mov x1, x22
    call read_i32_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    mov w8, w8
    add x3, x19, #368640
    cmp x23, x3
    b.hs wasm_call_func_idx.trap
    str x8, [x23]
    add x23, x23, #8
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_const:
    mov x0, x21
    mov x1, x22
    call read_i64_leb
    cbz x2, wasm_call_func_idx.trap
    mov x21, x2
    add x3, x19, #368640
    cmp x23, x3
    b.hs wasm_call_func_idx.trap
    str x8, [x23]
    add x23, x23, #8
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_const:
    add x3, x21, #4
    cmp x3, x22
    b.hi wasm_call_func_idx.trap
    ldr w8, [x21]
    mov x21, x3
    add x3, x19, #368640
    cmp x23, x3
    b.hs wasm_call_func_idx.trap
    str x8, [x23]
    add x23, x23, #8
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_const:
    add x3, x21, #8
    cmp x3, x22
    b.hi wasm_call_func_idx.trap
    ldr x8, [x21]
    mov x21, x3
    add x3, x19, #368640
    cmp x23, x3
    b.hs wasm_call_func_idx.trap
    str x8, [x23]
    add x23, x23, #8
    b wasm_call_func_idx.dispatch

// ====================================================================
// i32 / i64 / f32 / f64 Comparisons (0x45..0x66)
// ====================================================================
wasm_call_func_idx.op_i32_eqz:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov w8, #0
    ldr w14, [x23, #-8]
    cmp w14, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_eq:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i32_ne:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i32_lt_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, lt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i32_lt_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, lo
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i32_gt_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, gt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i32_gt_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, hi
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i32_le_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, le
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i32_le_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, ls
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i32_ge_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i32_ge_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-16]
    ldr w15, [x23, #-8]
    cmp w2, w15
    cset w12, hs
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_eqz:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov w8, #0
    ldr x14, [x23, #-8]
    cmp x14, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_eq:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i64_ne:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i64_lt_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, lt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i64_lt_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, lo
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i64_gt_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, gt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i64_gt_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, hi
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i64_le_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, le
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i64_le_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, ls
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i64_ge_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_i64_ge_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-16]
    ldr x15, [x23, #-8]
    cmp x2, x15
    cset w12, hs
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_eq:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fcmp s0, s1
    cset w12, eq
    csinc w12, w12, wzr, vc
    bfi x8, x12, #0, #8
    cset w12, vc
    bfi x2, x12, #0, #8
    and w14, w8, w2
    bfi x8, x14, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_ne:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fcmp s0, s1
    cset w12, ne
    csel w12, w12, wzr, vc
    bfi x8, x12, #0, #8
    cset w12, vs
    bfi x2, x12, #0, #8
    orr w14, w8, w2
    bfi x8, x14, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_lt:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fcmp s1, s0
    cset w12, gt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_gt:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fcmp s0, s1
    cset w12, gt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_le:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fcmp s1, s0
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_ge:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fcmp s0, s1
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_eq:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fcmp d0, d1
    cset w12, eq
    csinc w12, w12, wzr, vc
    bfi x8, x12, #0, #8
    cset w12, vc
    bfi x2, x12, #0, #8
    and w14, w8, w2
    bfi x8, x14, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_ne:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fcmp d0, d1
    cset w12, ne
    csel w12, w12, wzr, vc
    bfi x8, x12, #0, #8
    cset w12, vs
    bfi x2, x12, #0, #8
    orr w14, w8, w2
    bfi x8, x14, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_lt:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fcmp d1, d0
    cset w12, gt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_gt:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fcmp d0, d1
    cset w12, gt
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_le:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fcmp d1, d0
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_ge:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fcmp d0, d1
    cset w12, ge
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

// ====================================================================
// i32 Unary & Binary Arithmetic (0x67..0x78)
// ====================================================================
wasm_call_func_idx.op_i32_clz:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    cbz w2, wasm_call_func_idx.clz32_z
    clz w3, w2
    eor w3, w3, #31
    mov w8, #31
    sub w8, w8, w3
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.clz32_z:
    mov x14, #32
    str x14, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_ctz:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    cbz w2, wasm_call_func_idx.ctz32_z
    rbit w8, w2
    clz w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.ctz32_z:
    mov x14, #32
    str x14, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_popcnt:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w2, [x23, #-8]
    mov w8, #0
wasm_call_func_idx.pop32_l:
    cbz w2, wasm_call_func_idx.pop32_d
    sub w3, w2, #1
    and w2, w2, w3
    add w8, w8, #1
    b wasm_call_func_idx.pop32_l
wasm_call_func_idx.pop32_d:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_add:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w15, [x23, #-8]
    add w8, w8, w15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_sub:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w15, [x23, #-8]
    sub w8, w8, w15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_mul:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w14, [x23, #-8]
    mul w8, w14, w8
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_div_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w3, [x23, #-8]
    cbz w3, wasm_call_func_idx.trap
    mov w13, #0x80000000
    cmp w8, w13
    b.ne wasm_call_func_idx.div32s_go
    cmn w3, #1
    b.eq wasm_call_func_idx.trap
wasm_call_func_idx.div32s_go:
    asr w2, w8, #31
    mov w15, w3
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w8, w8
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_div_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w3, [x23, #-8]
    cbz w3, wasm_call_func_idx.trap
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w8, w8
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_rem_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w3, [x23, #-8]
    cbz w3, wasm_call_func_idx.trap
    mov w13, #0x80000000
    cmp w8, w13
    b.ne wasm_call_func_idx.rem32s_go
    cmn w3, #1
    b.ne wasm_call_func_idx.rem32s_go
    mov w8, #0
    b wasm_call_func_idx.rem32s_store
wasm_call_func_idx.rem32s_go:
    asr w2, w8, #31
    mov w15, w3
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w8, w2
wasm_call_func_idx.rem32s_store:
    mov w8, w8
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_rem_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w3, [x23, #-8]
    cbz w3, wasm_call_func_idx.trap
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w8, w2
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_and:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w15, [x23, #-8]
    and w8, w8, w15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_or:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w15, [x23, #-8]
    orr w8, w8, w15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_xor:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w15, [x23, #-8]
    eor w8, w8, w15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_shl:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w3, [x23, #-8]
    lsl w8, w8, w3
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_shr_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w3, [x23, #-8]
    asr w8, w8, w3
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_shr_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w3, [x23, #-8]
    lsr w8, w8, w3
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_rotl:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w3, [x23, #-8]
    neg w12, w3
    ror w8, w8, w12
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_rotr:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w3, [x23, #-8]
    ror w8, w8, w3
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

// ====================================================================
// i64 Unary & Binary Arithmetic (0x79..0x8A)
// ====================================================================
wasm_call_func_idx.op_i64_clz:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-8]
    cbz x2, wasm_call_func_idx.clz64_z
    clz x3, x2
    eor x3, x3, #63
    mov w8, #63
    sub w8, w8, w3
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.clz64_z:
    mov x14, #64
    str x14, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_ctz:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-8]
    cbz x2, wasm_call_func_idx.ctz64_z
    rbit x8, x2
    clz x8, x8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.ctz64_z:
    mov x14, #64
    str x14, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_popcnt:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x2, [x23, #-8]
    mov w8, #0
wasm_call_func_idx.pop64_l:
    cbz x2, wasm_call_func_idx.pop64_d
    sub x3, x2, #1
    and x2, x2, x3
    add w8, w8, #1
    b wasm_call_func_idx.pop64_l
wasm_call_func_idx.pop64_d:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_add:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x15, [x23, #-8]
    add x8, x8, x15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_sub:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x15, [x23, #-8]
    sub x8, x8, x15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_mul:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x14, [x23, #-8]
    mul x8, x14, x8
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_div_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x3, [x23, #-8]
    cbz x3, wasm_call_func_idx.trap
    mov x2, #0x8000000000000000
    cmp x8, x2
    b.ne wasm_call_func_idx.div64s_go
    cmn x3, #1
    b.eq wasm_call_func_idx.trap
wasm_call_func_idx.div64s_go:
    asr x2, x8, #63
    mov x15, x3
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_div_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x3, [x23, #-8]
    cbz x3, wasm_call_func_idx.trap
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_rem_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x3, [x23, #-8]
    cbz x3, wasm_call_func_idx.trap
    mov x2, #0x8000000000000000
    cmp x8, x2
    b.ne wasm_call_func_idx.rem64s_go
    cmn x3, #1
    b.ne wasm_call_func_idx.rem64s_go
    mov w8, #0
    b wasm_call_func_idx.rem64s_store
wasm_call_func_idx.rem64s_go:
    asr x2, x8, #63
    mov x15, x3
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    mov x8, x2
wasm_call_func_idx.rem64s_store:
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_rem_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x3, [x23, #-8]
    cbz x3, wasm_call_func_idx.trap
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    sub x23, x23, #8
    str x2, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_and:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x15, [x23, #-8]
    and x8, x8, x15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_or:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x15, [x23, #-8]
    orr x8, x8, x15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_xor:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x15, [x23, #-8]
    eor x8, x8, x15
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_shl:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr w3, [x23, #-8]
    lsl x8, x8, x3
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_shr_s:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr w3, [x23, #-8]
    asr x8, x8, x3
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_shr_u:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr w3, [x23, #-8]
    lsr x8, x8, x3
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_rotl:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr w3, [x23, #-8]
    neg w12, w3
    ror x8, x8, x12
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_rotr:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr w3, [x23, #-8]
    ror x8, x8, x3
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

// ====================================================================
// f32 Arithmetic (SSE scalar)
// ====================================================================
wasm_call_func_idx.op_f32_abs:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w14, [x23, #-8]
    and w14, w14, #0x7fffffff
    str w14, [x23, #-8]
    ldr w8, [x23, #-8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_neg:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w14, [x23, #-8]
    eor w14, w14, #0x80000000
    str w14, [x23, #-8]
    ldr w8, [x23, #-8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_trunc:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    mov w2, w8
    and w2, w2, #0x7fffffff
    movz w13, #0x4b00, lsl #16
    cmp w2, w13
    b.hs wasm_call_func_idx.dispatch
    fmov s0, w8
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w3, s0
    tbnz w12, #31, .Lt11
    mov w3, #0x80000000
.Lt11:
    scvtf s0, w3
    fmov w3, s0
    and w8, w8, #0x80000000    // preserve -0.0 sign!
    orr w3, w3, w8
    str x3, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_floor:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    mov w2, w8
    and w2, w2, #0x7fffffff
    movz w13, #0x4b00, lsl #16
    cmp w2, w13
    b.hs wasm_call_func_idx.dispatch
    fmov s0, w8
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w3, s0
    tbnz w12, #31, .Lt12
    mov w3, #0x80000000
.Lt12:
    scvtf s1, w3
    fcmp s1, s0
    b.le wasm_call_func_idx.f32fl_ok
    sub w3, w3, #1
    scvtf s1, w3
wasm_call_func_idx.f32fl_ok:
    fmov w3, s1
    tst w3, #0x7fffffff
    b.ne wasm_call_func_idx.f32fl_st
    and w8, w8, #0x80000000
    orr w3, w3, w8
wasm_call_func_idx.f32fl_st:
    str x3, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_ceil:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    mov w2, w8
    and w2, w2, #0x7fffffff
    movz w13, #0x4b00, lsl #16
    cmp w2, w13
    b.hs wasm_call_func_idx.dispatch
    fmov s0, w8
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w3, s0
    tbnz w12, #31, .Lt13
    mov w3, #0x80000000
.Lt13:
    scvtf s1, w3
    fcmp s0, s1
    b.le wasm_call_func_idx.f32ce_ok
    add w3, w3, #1
    scvtf s1, w3
wasm_call_func_idx.f32ce_ok:
    fmov w3, s1
    tst w3, #0x7fffffff
    b.ne wasm_call_func_idx.f32ce_st
    and w8, w8, #0x80000000
    orr w3, w3, w8
wasm_call_func_idx.f32ce_st:
    str x3, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_nearest:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    mov w2, w8
    and w2, w2, #0x7fffffff
    movz w13, #0x4b00, lsl #16
    cmp w2, w13
    b.hs wasm_call_func_idx.dispatch
    fmov s0, w8
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtns w3, s0
    tbnz w12, #31, .Lt14
    mov w3, #0x80000000
.Lt14:
    scvtf s1, w3
    fmov w3, s1
    tst w3, #0x7fffffff
    b.ne wasm_call_func_idx.f32ne_st
    and w8, w8, #0x80000000
    orr w3, w3, w8
wasm_call_func_idx.f32ne_st:
    str x3, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_sqrt:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fsqrt s0, s0
    fmov w8, s0
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_add:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fadd s0, s0, s1
    fmov w8, s0
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_f32_sub:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fsub s0, s0, s1
    fmov w8, s0
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_f32_mul:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fmul s0, s0, s1
    fmov w8, s0
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_f32_div:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-16]
    ldr s1, [x23, #-8]
    fdiv s0, s0, s1
    fmov w8, s0
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_min:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w2, [x23, #-8]
    fmov s0, w8
    fmov s1, w2
    fcmp s0, s1
    b.vs wasm_call_func_idx.f32_nan
    b.lt wasm_call_func_idx.f32_ret_a
    b.gt wasm_call_func_idx.f32_ret_b
    orr w8, w8, w2    // min(+0.0, -0.0) == -0.0
    b wasm_call_func_idx.f32_ret_a
wasm_call_func_idx.f32_nan:
    mov w8, #0x7fc00000
    b wasm_call_func_idx.f32_ret_a
wasm_call_func_idx.f32_ret_b:
    mov w8, w2
wasm_call_func_idx.f32_ret_a:
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_max:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w2, [x23, #-8]
    fmov s0, w8
    fmov s1, w2
    fcmp s0, s1
    b.vs wasm_call_func_idx.f32_nan
    b.gt wasm_call_func_idx.f32_ret_a
    b.lt wasm_call_func_idx.f32_ret_b
    and w8, w8, w2    // max(+0.0, -0.0) == +0.0
    b wasm_call_func_idx.f32_ret_a

wasm_call_func_idx.op_f32_copysign:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-16]
    ldr w2, [x23, #-8]
    and w8, w8, #0x7fffffff
    and w2, w2, #0x80000000
    orr w8, w8, w2
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

// ====================================================================
// f64 Arithmetic (SSE2 xmm0/xmm1)
// ====================================================================
wasm_call_func_idx.op_f64_abs:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x8, #0x7fffffffffffffff
    ldr x14, [x23, #-8]
    and x14, x14, x8
    str x14, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_neg:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    mov x8, #0x8000000000000000
    ldr x14, [x23, #-8]
    eor x14, x14, x8
    str x14, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_trunc:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-8]
    mov x2, x8
    mov x3, #0x7fffffffffffffff
    and x2, x2, x3
    adrp x16, c_f64_2p52
    ldr x15, [x16, :lo12:c_f64_2p52]
    cmp x2, x15
    b.hs wasm_call_func_idx.dispatch
    fmov d0, x8
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x3, d0
    tbnz w12, #31, .Lt15
    mov x3, #0x8000000000000000
.Lt15:
    scvtf d0, x3
    fmov x3, d0
    mov x2, #0x8000000000000000
    and x8, x8, x2
    orr x3, x3, x8
    str x3, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_floor:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-8]
    mov x2, x8
    mov x3, #0x7fffffffffffffff
    and x2, x2, x3
    adrp x16, c_f64_2p52
    ldr x15, [x16, :lo12:c_f64_2p52]
    cmp x2, x15
    b.hs wasm_call_func_idx.dispatch
    fmov d0, x8
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x3, d0
    tbnz w12, #31, .Lt16
    mov x3, #0x8000000000000000
.Lt16:
    scvtf d1, x3
    fcmp d1, d0
    b.le wasm_call_func_idx.f64fl_ok
    sub x3, x3, #1
    scvtf d1, x3
wasm_call_func_idx.f64fl_ok:
    fmov x3, d1
    mov x2, #0x7fffffffffffffff
    tst x3, x2
    b.ne wasm_call_func_idx.f64fl_st
    mvn x2, x2
    and x8, x8, x2
    orr x3, x3, x8
wasm_call_func_idx.f64fl_st:
    str x3, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_ceil:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-8]
    mov x2, x8
    mov x3, #0x7fffffffffffffff
    and x2, x2, x3
    adrp x16, c_f64_2p52
    ldr x15, [x16, :lo12:c_f64_2p52]
    cmp x2, x15
    b.hs wasm_call_func_idx.dispatch
    fmov d0, x8
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x3, d0
    tbnz w12, #31, .Lt17
    mov x3, #0x8000000000000000
.Lt17:
    scvtf d1, x3
    fcmp d0, d1
    b.le wasm_call_func_idx.f64ce_ok
    add x3, x3, #1
    scvtf d1, x3
wasm_call_func_idx.f64ce_ok:
    fmov x3, d1
    mov x2, #0x7fffffffffffffff
    tst x3, x2
    b.ne wasm_call_func_idx.f64ce_st
    mvn x2, x2
    and x8, x8, x2
    orr x3, x3, x8
wasm_call_func_idx.f64ce_st:
    str x3, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_nearest:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-8]
    mov x2, x8
    mov x3, #0x7fffffffffffffff
    and x2, x2, x3
    adrp x16, c_f64_2p52
    ldr x15, [x16, :lo12:c_f64_2p52]
    cmp x2, x15
    b.hs wasm_call_func_idx.dispatch
    fmov d0, x8
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtns x3, d0
    tbnz w12, #31, .Lt18
    mov x3, #0x8000000000000000
.Lt18:
    scvtf d1, x3
    fmov x3, d1
    mov x2, #0x7fffffffffffffff
    tst x3, x2
    b.ne wasm_call_func_idx.f64ne_st
    mvn x2, x2
    and x8, x8, x2
    orr x3, x3, x8
wasm_call_func_idx.f64ne_st:
    str x3, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_sqrt:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fsqrt d0, d0
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_add:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fadd d0, d0, d1
    sub x23, x23, #8
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_f64_sub:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fsub d0, d0, d1
    sub x23, x23, #8
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_f64_mul:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fmul d0, d0, d1
    sub x23, x23, #8
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.op_f64_div:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-16]
    ldr d1, [x23, #-8]
    fdiv d0, d0, d1
    sub x23, x23, #8
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_min:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x2, [x23, #-8]
    fmov d0, x8
    fmov d1, x2
    fcmp d0, d1
    b.vs wasm_call_func_idx.f64_nan
    b.lt wasm_call_func_idx.f64_ret_a
    b.gt wasm_call_func_idx.f64_ret_b
    orr x8, x8, x2
    b wasm_call_func_idx.f64_ret_a
wasm_call_func_idx.f64_nan:
    mov x8, #0x7ff8000000000000
    b wasm_call_func_idx.f64_ret_a
wasm_call_func_idx.f64_ret_b:
    mov x8, x2
wasm_call_func_idx.f64_ret_a:
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_max:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x2, [x23, #-8]
    fmov d0, x8
    fmov d1, x2
    fcmp d0, d1
    b.vs wasm_call_func_idx.f64_nan
    b.gt wasm_call_func_idx.f64_ret_a
    b.lt wasm_call_func_idx.f64_ret_b
    and x8, x8, x2
    b wasm_call_func_idx.f64_ret_a

wasm_call_func_idx.op_f64_copysign:
    add x3, x19, #303104
    add x3, x3, #16
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-16]
    ldr x2, [x23, #-8]
    mov x3, #0x7fffffffffffffff
    and x8, x8, x3
    mvn x3, x3
    and x2, x2, x3
    orr x8, x8, x2
    sub x23, x23, #8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

// ====================================================================
// Numeric Conversions (0xA7..0xC4) with Spec-Compliant Trapping Truncs
// ====================================================================
wasm_call_func_idx.op_i32_wrap_i64:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_trunc_f32_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fcmp s0, s0
    b.vs wasm_call_func_idx.trap
    adrp x16, c_f32_i32_max
    ldr s16, [x16, :lo12:c_f32_i32_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.trap
    adrp x16, c_f32_i32_min
    ldr s16, [x16, :lo12:c_f32_i32_min]
    fcmp s0, s16
    b.lt wasm_call_func_idx.trap
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s0
    tbnz w12, #31, .Lt19
    mov w8, #0x80000000
.Lt19:
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_trunc_f32_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fcmp s0, s0
    b.vs wasm_call_func_idx.trap
    adrp x16, c_f32_neg1
    ldr s16, [x16, :lo12:c_f32_neg1]
    fcmp s0, s16
    b.le wasm_call_func_idx.trap
    adrp x16, c_f32_u32_max
    ldr s16, [x16, :lo12:c_f32_u32_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.trap
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt20
    mov x8, #0x8000000000000000
.Lt20:
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_trunc_f64_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fcmp d0, d0
    b.vs wasm_call_func_idx.trap
    adrp x16, c_f64_i32_max
    ldr d16, [x16, :lo12:c_f64_i32_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.trap
    adrp x16, c_f64_i32_minm
    ldr d16, [x16, :lo12:c_f64_i32_minm]
    fcmp d0, d16
    b.le wasm_call_func_idx.trap
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt21
    mov w8, #0x80000000
.Lt21:
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_trunc_f64_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fcmp d0, d0
    b.vs wasm_call_func_idx.trap
    adrp x16, c_f64_neg1
    ldr d16, [x16, :lo12:c_f64_neg1]
    fcmp d0, d16
    b.le wasm_call_func_idx.trap
    adrp x16, c_f64_u32_max
    ldr d16, [x16, :lo12:c_f64_u32_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.trap
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt22
    mov x8, #0x8000000000000000
.Lt22:
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_extend_i32_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldrsw x8, [x23, #-8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_extend_i32_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_trunc_f32_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fcmp s0, s0
    b.vs wasm_call_func_idx.trap
    adrp x16, c_f32_i64_max
    ldr s16, [x16, :lo12:c_f32_i64_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.trap
    adrp x16, c_f32_i64_min
    ldr s16, [x16, :lo12:c_f32_i64_min]
    fcmp s0, s16
    b.lt wasm_call_func_idx.trap
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt23
    mov x8, #0x8000000000000000
.Lt23:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_trunc_f32_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fcmp s0, s0
    b.vs wasm_call_func_idx.trap
    adrp x16, c_f32_neg1
    ldr s16, [x16, :lo12:c_f32_neg1]
    fcmp s0, s16
    b.le wasm_call_func_idx.trap
    adrp x16, c_f32_u64_max
    ldr s16, [x16, :lo12:c_f32_u64_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.trap
    adrp x16, c_f32_i64_max
    ldr s16, [x16, :lo12:c_f32_i64_max]
    fcmp s0, s16
    b.ge wasm_call_func_idx.tf32_u64_hi
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt24
    mov x8, #0x8000000000000000
.Lt24:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.tf32_u64_hi:
    adrp x16, c_f32_i64_max
    ldr s16, [x16, :lo12:c_f32_i64_max]
    fsub s0, s0, s16
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #190
    fcvtzs x8, s0
    tbnz w12, #31, .Lt25
    mov x8, #0x8000000000000000
.Lt25:
    mov x2, #0x8000000000000000
    orr x8, x8, x2
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_trunc_f64_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fcmp d0, d0
    b.vs wasm_call_func_idx.trap
    adrp x16, c_f64_i64_max
    ldr d16, [x16, :lo12:c_f64_i64_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.trap
    adrp x16, c_f64_i64_min
    ldr d16, [x16, :lo12:c_f64_i64_min]
    fcmp d0, d16
    b.lt wasm_call_func_idx.trap
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt26
    mov x8, #0x8000000000000000
.Lt26:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_trunc_f64_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fcmp d0, d0
    b.vs wasm_call_func_idx.trap
    adrp x16, c_f64_neg1
    ldr d16, [x16, :lo12:c_f64_neg1]
    fcmp d0, d16
    b.le wasm_call_func_idx.trap
    adrp x16, c_f64_u64_max
    ldr d16, [x16, :lo12:c_f64_u64_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.trap
    adrp x16, c_f64_i64_max
    ldr d16, [x16, :lo12:c_f64_i64_max]
    fcmp d0, d16
    b.ge wasm_call_func_idx.tf64_u64_hi
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt27
    mov x8, #0x8000000000000000
.Lt27:
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.tf64_u64_hi:
    adrp x16, c_f64_i64_max
    ldr d16, [x16, :lo12:c_f64_i64_max]
    fsub d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt28
    mov x8, #0x8000000000000000
.Lt28:
    mov x2, #0x8000000000000000
    orr x8, x8, x2
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_convert_i32_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    scvtf s0, w8
    fmov w8, s0
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_convert_i32_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    scvtf s0, x8
    fmov w8, s0
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_convert_i64_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-8]
    scvtf s0, x8
    fmov w8, s0
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_convert_i64_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-8]
    cmp x8, #0
    b.mi wasm_call_func_idx.f32_u64_hi
    scvtf s0, x8
    fmov w8, s0
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.f32_u64_hi:
    mov x2, x8
    lsr x8, x8, #1
    and w2, w2, #0x1
    orr x8, x8, x2
    scvtf s0, x8
    fadd s0, s0, s0
    fmov w8, s0
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f32_demote_f64:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr d0, [x23, #-8]
    fcvt s0, d0
    fmov w8, s0
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_promote_f32:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr s0, [x23, #-8]
    fcvt d0, s0
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_extend8_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldrsb w8, [x23, #-8]
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i32_extend16_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldrsh w8, [x23, #-8]
    mov w8, w8
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_extend8_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldrsb x8, [x23, #-8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_extend16_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldrsh x8, [x23, #-8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_i64_extend32_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldrsw x8, [x23, #-8]
    str x8, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_convert_i32_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    scvtf d0, w8
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_convert_i32_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr w8, [x23, #-8]
    scvtf d0, x8
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_convert_i64_s:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-8]
    scvtf d0, x8
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch

wasm_call_func_idx.op_f64_convert_i64_u:
    add x3, x19, #303104
    add x3, x3, #8
    cmp x23, x3
    b.lo wasm_call_func_idx.trap
    ldr x8, [x23, #-8]
    cmp x8, #0
    b.mi wasm_call_func_idx.f64_u64_hi
    scvtf d0, x8
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch
wasm_call_func_idx.f64_u64_hi:
    mov x2, x8
    lsr x8, x8, #1
    and w2, w2, #0x1
    orr x8, x8, x2
    scvtf d0, x8
    fadd d0, d0, d0
    str d0, [x23, #-8]
    b wasm_call_func_idx.dispatch

// ====================================================================
// Execution Exit Paths
// ====================================================================
wasm_call_func_idx.exec_ok_exit:
    ldr x5, [x28, #16]
    cbz x5, wasm_call_func_idx.ret_ok
    ldr w8, [x19, #156]    // mov eax, [rbx + WI_EXIT_CODE]
    sxtw x8, w8
    str x8, [x5]
    b wasm_call_func_idx.ret_ok

wasm_call_func_idx.exec_ok:
    ldr x5, [x28, #16]
    cbz x5, wasm_call_func_idx.ret_ok
    ldr x9, [x28, #32]
    ldr w3, [x9, #4]    // mov ecx, [r10 + WT_RES_CNT]
    cbz w3, wasm_call_func_idx.ret_zero_out
// Write primary return value (and any multi-value slots if caller passed an array)
    mov x4, x3
    lsl x4, x4, #3
    mov x10, x23
    sub x10, x10, x4
    ldr x8, [x10]
    ldrb w14, [x9, #24]    // cmp byte [r10 + WT_FIRST_RESULT], 0x7F
    cmp w14, #127
    b.ne wasm_call_func_idx.store_out
    sxtw x8, w8
wasm_call_func_idx.store_out:
    str x8, [x5]
    b wasm_call_func_idx.ret_ok
wasm_call_func_idx.ret_zero_out:
    str xzr, [x5]
wasm_call_func_idx.ret_ok:
    mov w8, #0
    b wasm_call_func_idx.ret_fin

wasm_call_func_idx.trap:
wasm_call_func_idx.ret_err:
    mov x8, #-1
wasm_call_func_idx.ret_fin:
    add x28, x28, #40
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ====================================================================
// 256-Entry Relative Jump Table (0x00..0xFF)
// ====================================================================
.balign 4
wasm_call_func_idx.wasm_op_table:
// 0x00..0x0F
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table    // 0x00 unreachable
    .word wasm_call_func_idx.op_nop-wasm_call_func_idx.wasm_op_table    // 0x01 nop
    .word wasm_call_func_idx.op_block-wasm_call_func_idx.wasm_op_table    // 0x02 block
    .word wasm_call_func_idx.op_loop-wasm_call_func_idx.wasm_op_table    // 0x03 loop
    .word wasm_call_func_idx.op_if-wasm_call_func_idx.wasm_op_table    // 0x04 if
    .word wasm_call_func_idx.op_else-wasm_call_func_idx.wasm_op_table    // 0x05 else
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table    // 0x06
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table    // 0x07
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table    // 0x08
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table    // 0x09
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table    // 0x0A
    .word wasm_call_func_idx.op_end-wasm_call_func_idx.wasm_op_table    // 0x0B end
    .word wasm_call_func_idx.op_br-wasm_call_func_idx.wasm_op_table    // 0x0C br
    .word wasm_call_func_idx.op_br_if-wasm_call_func_idx.wasm_op_table    // 0x0D br_if
    .word wasm_call_func_idx.op_br_table-wasm_call_func_idx.wasm_op_table    // 0x0E br_table
    .word wasm_call_func_idx.op_return-wasm_call_func_idx.wasm_op_table    // 0x0F return

// 0x10..0x1F
    .word wasm_call_func_idx.op_call-wasm_call_func_idx.wasm_op_table    // 0x10 call
    .word wasm_call_func_idx.op_call_indirect-wasm_call_func_idx.wasm_op_table    // 0x11 call_indirect
    .rept 8
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table
    .endr    // 0x12..0x19
    .word wasm_call_func_idx.op_drop-wasm_call_func_idx.wasm_op_table    // 0x1A drop
    .word wasm_call_func_idx.op_select-wasm_call_func_idx.wasm_op_table    // 0x1B select
    .word wasm_call_func_idx.op_select_t-wasm_call_func_idx.wasm_op_table    // 0x1C select (typed)
    .rept 3
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table
    .endr    // 0x1D..0x1F

// 0x20..0x2F
    .word wasm_call_func_idx.op_local_get-wasm_call_func_idx.wasm_op_table    // 0x20 local.get
    .word wasm_call_func_idx.op_local_set-wasm_call_func_idx.wasm_op_table    // 0x21 local.set
    .word wasm_call_func_idx.op_local_tee-wasm_call_func_idx.wasm_op_table    // 0x22 local.tee
    .word wasm_call_func_idx.op_global_get-wasm_call_func_idx.wasm_op_table    // 0x23 global.get
    .word wasm_call_func_idx.op_global_set-wasm_call_func_idx.wasm_op_table    // 0x24 global.set
    .rept 3
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table
    .endr    // 0x25..0x27
    .word wasm_call_func_idx.op_i32_load-wasm_call_func_idx.wasm_op_table    // 0x28 i32.load
    .word wasm_call_func_idx.op_i64_load-wasm_call_func_idx.wasm_op_table    // 0x29 i64.load
    .word wasm_call_func_idx.op_i32_load-wasm_call_func_idx.wasm_op_table    // 0x2A f32.load
    .word wasm_call_func_idx.op_i64_load-wasm_call_func_idx.wasm_op_table    // 0x2B f64.load
    .word wasm_call_func_idx.op_i32_load8_s-wasm_call_func_idx.wasm_op_table    // 0x2C i32.load8_s
    .word wasm_call_func_idx.op_i32_load8_u-wasm_call_func_idx.wasm_op_table    // 0x2D i32.load8_u
    .word wasm_call_func_idx.op_i32_load16_s-wasm_call_func_idx.wasm_op_table    // 0x2E i32.load16_s
    .word wasm_call_func_idx.op_i32_load16_u-wasm_call_func_idx.wasm_op_table    // 0x2F i32.load16_u

// 0x30..0x3F
    .word wasm_call_func_idx.op_i64_load8_s-wasm_call_func_idx.wasm_op_table    // 0x30 i64.load8_s
    .word wasm_call_func_idx.op_i32_load8_u-wasm_call_func_idx.wasm_op_table    // 0x31 i64.load8_u
    .word wasm_call_func_idx.op_i64_load16_s-wasm_call_func_idx.wasm_op_table    // 0x32 i64.load16_s
    .word wasm_call_func_idx.op_i32_load16_u-wasm_call_func_idx.wasm_op_table    // 0x33 i64.load16_u
    .word wasm_call_func_idx.op_i64_load32_s-wasm_call_func_idx.wasm_op_table    // 0x34 i64.load32_s
    .word wasm_call_func_idx.op_i32_load-wasm_call_func_idx.wasm_op_table    // 0x35 i64.load32_u
    .word wasm_call_func_idx.op_i32_store-wasm_call_func_idx.wasm_op_table    // 0x36 i32.store
    .word wasm_call_func_idx.op_i64_store-wasm_call_func_idx.wasm_op_table    // 0x37 i64.store
    .word wasm_call_func_idx.op_i32_store-wasm_call_func_idx.wasm_op_table    // 0x38 f32.store
    .word wasm_call_func_idx.op_i64_store-wasm_call_func_idx.wasm_op_table    // 0x39 f64.store
    .word wasm_call_func_idx.op_i32_store8-wasm_call_func_idx.wasm_op_table    // 0x3A i32.store8
    .word wasm_call_func_idx.op_i32_store16-wasm_call_func_idx.wasm_op_table    // 0x3B i32.store16
    .word wasm_call_func_idx.op_i32_store8-wasm_call_func_idx.wasm_op_table    // 0x3C i64.store8
    .word wasm_call_func_idx.op_i32_store16-wasm_call_func_idx.wasm_op_table    // 0x3D i64.store16
    .word wasm_call_func_idx.op_i32_store-wasm_call_func_idx.wasm_op_table    // 0x3E i64.store32
    .word wasm_call_func_idx.op_mem_size-wasm_call_func_idx.wasm_op_table    // 0x3F memory.size

// 0x40..0x4F
    .word wasm_call_func_idx.op_mem_grow-wasm_call_func_idx.wasm_op_table    // 0x40 memory.grow
    .word wasm_call_func_idx.op_i32_const-wasm_call_func_idx.wasm_op_table    // 0x41 i32.const
    .word wasm_call_func_idx.op_i64_const-wasm_call_func_idx.wasm_op_table    // 0x42 i64.const
    .word wasm_call_func_idx.op_f32_const-wasm_call_func_idx.wasm_op_table    // 0x43 f32.const
    .word wasm_call_func_idx.op_f64_const-wasm_call_func_idx.wasm_op_table    // 0x44 f64.const
    .word wasm_call_func_idx.op_i32_eqz-wasm_call_func_idx.wasm_op_table    // 0x45 i32.eqz
    .word wasm_call_func_idx.op_i32_eq-wasm_call_func_idx.wasm_op_table    // 0x46 i32.eq
    .word wasm_call_func_idx.op_i32_ne-wasm_call_func_idx.wasm_op_table    // 0x47 i32.ne
    .word wasm_call_func_idx.op_i32_lt_s-wasm_call_func_idx.wasm_op_table    // 0x48 i32.lt_s
    .word wasm_call_func_idx.op_i32_lt_u-wasm_call_func_idx.wasm_op_table    // 0x49 i32.lt_u
    .word wasm_call_func_idx.op_i32_gt_s-wasm_call_func_idx.wasm_op_table    // 0x4A i32.gt_s
    .word wasm_call_func_idx.op_i32_gt_u-wasm_call_func_idx.wasm_op_table    // 0x4B i32.gt_u
    .word wasm_call_func_idx.op_i32_le_s-wasm_call_func_idx.wasm_op_table    // 0x4C i32.le_s
    .word wasm_call_func_idx.op_i32_le_u-wasm_call_func_idx.wasm_op_table    // 0x4D i32.le_u
    .word wasm_call_func_idx.op_i32_ge_s-wasm_call_func_idx.wasm_op_table    // 0x4E i32.ge_s
    .word wasm_call_func_idx.op_i32_ge_u-wasm_call_func_idx.wasm_op_table    // 0x4F i32.ge_u

// 0x50..0x5F
    .word wasm_call_func_idx.op_i64_eqz-wasm_call_func_idx.wasm_op_table    // 0x50 i64.eqz
    .word wasm_call_func_idx.op_i64_eq-wasm_call_func_idx.wasm_op_table    // 0x51 i64.eq
    .word wasm_call_func_idx.op_i64_ne-wasm_call_func_idx.wasm_op_table    // 0x52 i64.ne
    .word wasm_call_func_idx.op_i64_lt_s-wasm_call_func_idx.wasm_op_table    // 0x53 i64.lt_s
    .word wasm_call_func_idx.op_i64_lt_u-wasm_call_func_idx.wasm_op_table    // 0x54 i64.lt_u
    .word wasm_call_func_idx.op_i64_gt_s-wasm_call_func_idx.wasm_op_table    // 0x55 i64.gt_s
    .word wasm_call_func_idx.op_i64_gt_u-wasm_call_func_idx.wasm_op_table    // 0x56 i64.gt_u
    .word wasm_call_func_idx.op_i64_le_s-wasm_call_func_idx.wasm_op_table    // 0x57 i64.le_s
    .word wasm_call_func_idx.op_i64_le_u-wasm_call_func_idx.wasm_op_table    // 0x58 i64.le_u
    .word wasm_call_func_idx.op_i64_ge_s-wasm_call_func_idx.wasm_op_table    // 0x59 i64.ge_s
    .word wasm_call_func_idx.op_i64_ge_u-wasm_call_func_idx.wasm_op_table    // 0x5A i64.ge_u
    .word wasm_call_func_idx.op_f32_eq-wasm_call_func_idx.wasm_op_table    // 0x5B f32.eq
    .word wasm_call_func_idx.op_f32_ne-wasm_call_func_idx.wasm_op_table    // 0x5C f32.ne
    .word wasm_call_func_idx.op_f32_lt-wasm_call_func_idx.wasm_op_table    // 0x5D f32.lt
    .word wasm_call_func_idx.op_f32_gt-wasm_call_func_idx.wasm_op_table    // 0x5E f32.gt
    .word wasm_call_func_idx.op_f32_le-wasm_call_func_idx.wasm_op_table    // 0x5F f32.le

// 0x60..0x6F
    .word wasm_call_func_idx.op_f32_ge-wasm_call_func_idx.wasm_op_table    // 0x60 f32.ge
    .word wasm_call_func_idx.op_f64_eq-wasm_call_func_idx.wasm_op_table    // 0x61 f64.eq
    .word wasm_call_func_idx.op_f64_ne-wasm_call_func_idx.wasm_op_table    // 0x62 f64.ne
    .word wasm_call_func_idx.op_f64_lt-wasm_call_func_idx.wasm_op_table    // 0x63 f64.lt
    .word wasm_call_func_idx.op_f64_gt-wasm_call_func_idx.wasm_op_table    // 0x64 f64.gt
    .word wasm_call_func_idx.op_f64_le-wasm_call_func_idx.wasm_op_table    // 0x65 f64.le
    .word wasm_call_func_idx.op_f64_ge-wasm_call_func_idx.wasm_op_table    // 0x66 f64.ge
    .word wasm_call_func_idx.op_i32_clz-wasm_call_func_idx.wasm_op_table    // 0x67 i32.clz
    .word wasm_call_func_idx.op_i32_ctz-wasm_call_func_idx.wasm_op_table    // 0x68 i32.ctz
    .word wasm_call_func_idx.op_i32_popcnt-wasm_call_func_idx.wasm_op_table    // 0x69 i32.popcnt
    .word wasm_call_func_idx.op_i32_add-wasm_call_func_idx.wasm_op_table    // 0x6A i32.add
    .word wasm_call_func_idx.op_i32_sub-wasm_call_func_idx.wasm_op_table    // 0x6B i32.sub
    .word wasm_call_func_idx.op_i32_mul-wasm_call_func_idx.wasm_op_table    // 0x6C i32.mul
    .word wasm_call_func_idx.op_i32_div_s-wasm_call_func_idx.wasm_op_table    // 0x6D i32.div_s
    .word wasm_call_func_idx.op_i32_div_u-wasm_call_func_idx.wasm_op_table    // 0x6E i32.div_u
    .word wasm_call_func_idx.op_i32_rem_s-wasm_call_func_idx.wasm_op_table    // 0x6F i32.rem_s

// 0x70..0x7F
    .word wasm_call_func_idx.op_i32_rem_u-wasm_call_func_idx.wasm_op_table    // 0x70 i32.rem_u
    .word wasm_call_func_idx.op_i32_and-wasm_call_func_idx.wasm_op_table    // 0x71 i32.and
    .word wasm_call_func_idx.op_i32_or-wasm_call_func_idx.wasm_op_table    // 0x72 i32.or
    .word wasm_call_func_idx.op_i32_xor-wasm_call_func_idx.wasm_op_table    // 0x73 i32.xor
    .word wasm_call_func_idx.op_i32_shl-wasm_call_func_idx.wasm_op_table    // 0x74 i32.shl
    .word wasm_call_func_idx.op_i32_shr_s-wasm_call_func_idx.wasm_op_table    // 0x75 i32.shr_s
    .word wasm_call_func_idx.op_i32_shr_u-wasm_call_func_idx.wasm_op_table    // 0x76 i32.shr_u
    .word wasm_call_func_idx.op_i32_rotl-wasm_call_func_idx.wasm_op_table    // 0x77 i32.rotl
    .word wasm_call_func_idx.op_i32_rotr-wasm_call_func_idx.wasm_op_table    // 0x78 i32.rotr
    .word wasm_call_func_idx.op_i64_clz-wasm_call_func_idx.wasm_op_table    // 0x79 i64.clz
    .word wasm_call_func_idx.op_i64_ctz-wasm_call_func_idx.wasm_op_table    // 0x7A i64.ctz
    .word wasm_call_func_idx.op_i64_popcnt-wasm_call_func_idx.wasm_op_table    // 0x7B i64.popcnt
    .word wasm_call_func_idx.op_i64_add-wasm_call_func_idx.wasm_op_table    // 0x7C i64.add
    .word wasm_call_func_idx.op_i64_sub-wasm_call_func_idx.wasm_op_table    // 0x7D i64.sub
    .word wasm_call_func_idx.op_i64_mul-wasm_call_func_idx.wasm_op_table    // 0x7E i64.mul
    .word wasm_call_func_idx.op_i64_div_s-wasm_call_func_idx.wasm_op_table    // 0x7F i64.div_s

// 0x80..0x8F
    .word wasm_call_func_idx.op_i64_div_u-wasm_call_func_idx.wasm_op_table    // 0x80 i64.div_u
    .word wasm_call_func_idx.op_i64_rem_s-wasm_call_func_idx.wasm_op_table    // 0x81 i64.rem_s
    .word wasm_call_func_idx.op_i64_rem_u-wasm_call_func_idx.wasm_op_table    // 0x82 i64.rem_u
    .word wasm_call_func_idx.op_i64_and-wasm_call_func_idx.wasm_op_table    // 0x83 i64.and
    .word wasm_call_func_idx.op_i64_or-wasm_call_func_idx.wasm_op_table    // 0x84 i64.or
    .word wasm_call_func_idx.op_i64_xor-wasm_call_func_idx.wasm_op_table    // 0x85 i64.xor
    .word wasm_call_func_idx.op_i64_shl-wasm_call_func_idx.wasm_op_table    // 0x86 i64.shl
    .word wasm_call_func_idx.op_i64_shr_s-wasm_call_func_idx.wasm_op_table    // 0x87 i64.shr_s
    .word wasm_call_func_idx.op_i64_shr_u-wasm_call_func_idx.wasm_op_table    // 0x88 i64.shr_u
    .word wasm_call_func_idx.op_i64_rotl-wasm_call_func_idx.wasm_op_table    // 0x89 i64.rotl
    .word wasm_call_func_idx.op_i64_rotr-wasm_call_func_idx.wasm_op_table    // 0x8A i64.rotr
    .word wasm_call_func_idx.op_f32_abs-wasm_call_func_idx.wasm_op_table    // 0x8B f32.abs
    .word wasm_call_func_idx.op_f32_neg-wasm_call_func_idx.wasm_op_table    // 0x8C f32.neg
    .word wasm_call_func_idx.op_f32_ceil-wasm_call_func_idx.wasm_op_table    // 0x8D f32.ceil
    .word wasm_call_func_idx.op_f32_floor-wasm_call_func_idx.wasm_op_table    // 0x8E f32.floor
    .word wasm_call_func_idx.op_f32_trunc-wasm_call_func_idx.wasm_op_table    // 0x8F f32.trunc

// 0x90..0x9F
    .word wasm_call_func_idx.op_f32_nearest-wasm_call_func_idx.wasm_op_table    // 0x90 f32.nearest
    .word wasm_call_func_idx.op_f32_sqrt-wasm_call_func_idx.wasm_op_table    // 0x91 f32.sqrt
    .word wasm_call_func_idx.op_f32_add-wasm_call_func_idx.wasm_op_table    // 0x92 f32.add
    .word wasm_call_func_idx.op_f32_sub-wasm_call_func_idx.wasm_op_table    // 0x93 f32.sub
    .word wasm_call_func_idx.op_f32_mul-wasm_call_func_idx.wasm_op_table    // 0x94 f32.mul
    .word wasm_call_func_idx.op_f32_div-wasm_call_func_idx.wasm_op_table    // 0x95 f32.div
    .word wasm_call_func_idx.op_f32_min-wasm_call_func_idx.wasm_op_table    // 0x96 f32.min
    .word wasm_call_func_idx.op_f32_max-wasm_call_func_idx.wasm_op_table    // 0x97 f32.max
    .word wasm_call_func_idx.op_f32_copysign-wasm_call_func_idx.wasm_op_table    // 0x98 f32.copysign
    .word wasm_call_func_idx.op_f64_abs-wasm_call_func_idx.wasm_op_table    // 0x99 f64.abs
    .word wasm_call_func_idx.op_f64_neg-wasm_call_func_idx.wasm_op_table    // 0x9A f64.neg
    .word wasm_call_func_idx.op_f64_ceil-wasm_call_func_idx.wasm_op_table    // 0x9B f64.ceil
    .word wasm_call_func_idx.op_f64_floor-wasm_call_func_idx.wasm_op_table    // 0x9C f64.floor
    .word wasm_call_func_idx.op_f64_trunc-wasm_call_func_idx.wasm_op_table    // 0x9D f64.trunc
    .word wasm_call_func_idx.op_f64_nearest-wasm_call_func_idx.wasm_op_table    // 0x9E f64.nearest
    .word wasm_call_func_idx.op_f64_sqrt-wasm_call_func_idx.wasm_op_table    // 0x9F f64.sqrt

// 0xA0..0xAF
    .word wasm_call_func_idx.op_f64_add-wasm_call_func_idx.wasm_op_table    // 0xA0 f64.add
    .word wasm_call_func_idx.op_f64_sub-wasm_call_func_idx.wasm_op_table    // 0xA1 f64.sub
    .word wasm_call_func_idx.op_f64_mul-wasm_call_func_idx.wasm_op_table    // 0xA2 f64.mul
    .word wasm_call_func_idx.op_f64_div-wasm_call_func_idx.wasm_op_table    // 0xA3 f64.div
    .word wasm_call_func_idx.op_f64_min-wasm_call_func_idx.wasm_op_table    // 0xA4 f64.min
    .word wasm_call_func_idx.op_f64_max-wasm_call_func_idx.wasm_op_table    // 0xA5 f64.max
    .word wasm_call_func_idx.op_f64_copysign-wasm_call_func_idx.wasm_op_table    // 0xA6 f64.copysign
    .word wasm_call_func_idx.op_i32_wrap_i64-wasm_call_func_idx.wasm_op_table    // 0xA7 i32.wrap_i64
    .word wasm_call_func_idx.op_i32_trunc_f32_s-wasm_call_func_idx.wasm_op_table    // 0xA8 i32.trunc_f32_s
    .word wasm_call_func_idx.op_i32_trunc_f32_u-wasm_call_func_idx.wasm_op_table    // 0xA9 i32.trunc_f32_u
    .word wasm_call_func_idx.op_i32_trunc_f64_s-wasm_call_func_idx.wasm_op_table    // 0xAA i32.trunc_f64_s
    .word wasm_call_func_idx.op_i32_trunc_f64_u-wasm_call_func_idx.wasm_op_table    // 0xAB i32.trunc_f64_u
    .word wasm_call_func_idx.op_i64_extend_i32_s-wasm_call_func_idx.wasm_op_table    // 0xAC i64.extend_i32_s
    .word wasm_call_func_idx.op_i64_extend_i32_u-wasm_call_func_idx.wasm_op_table    // 0xAD i64.extend_i32_u
    .word wasm_call_func_idx.op_i64_trunc_f32_s-wasm_call_func_idx.wasm_op_table    // 0xAE i64.trunc_f32_s
    .word wasm_call_func_idx.op_i64_trunc_f32_u-wasm_call_func_idx.wasm_op_table    // 0xAF i64.trunc_f32_u

// 0xB0..0xBF
    .word wasm_call_func_idx.op_i64_trunc_f64_s-wasm_call_func_idx.wasm_op_table    // 0xB0 i64.trunc_f64_s
    .word wasm_call_func_idx.op_i64_trunc_f64_u-wasm_call_func_idx.wasm_op_table    // 0xB1 i64.trunc_f64_u
    .word wasm_call_func_idx.op_f32_convert_i32_s-wasm_call_func_idx.wasm_op_table    // 0xB2 f32.convert_i32_s
    .word wasm_call_func_idx.op_f32_convert_i32_u-wasm_call_func_idx.wasm_op_table    // 0xB3 f32.convert_i32_u
    .word wasm_call_func_idx.op_f32_convert_i64_s-wasm_call_func_idx.wasm_op_table    // 0xB4 f32.convert_i64_s
    .word wasm_call_func_idx.op_f32_convert_i64_u-wasm_call_func_idx.wasm_op_table    // 0xB5 f32.convert_i64_u
    .word wasm_call_func_idx.op_f32_demote_f64-wasm_call_func_idx.wasm_op_table    // 0xB6 f32.demote_f64
    .word wasm_call_func_idx.op_f64_convert_i32_s-wasm_call_func_idx.wasm_op_table    // 0xB7 f64.convert_i32_s
    .word wasm_call_func_idx.op_f64_convert_i32_u-wasm_call_func_idx.wasm_op_table    // 0xB8 f64.convert_i32_u
    .word wasm_call_func_idx.op_f64_convert_i64_s-wasm_call_func_idx.wasm_op_table    // 0xB9 f64.convert_i64_s
    .word wasm_call_func_idx.op_f64_convert_i64_u-wasm_call_func_idx.wasm_op_table    // 0xBA f64.convert_i64_u
    .word wasm_call_func_idx.op_f64_promote_f32-wasm_call_func_idx.wasm_op_table    // 0xBB f64.promote_f32
    .word wasm_call_func_idx.op_nop-wasm_call_func_idx.wasm_op_table    // 0xBC i32.reinterpret_f32
    .word wasm_call_func_idx.op_nop-wasm_call_func_idx.wasm_op_table    // 0xBD i64.reinterpret_f64
    .word wasm_call_func_idx.op_nop-wasm_call_func_idx.wasm_op_table    // 0xBE f32.reinterpret_i32
    .word wasm_call_func_idx.op_nop-wasm_call_func_idx.wasm_op_table    // 0xBF f64.reinterpret_i64

// 0xC0..0xFF (Sign-extension + 0xFC prefix)
    .word wasm_call_func_idx.op_i32_extend8_s-wasm_call_func_idx.wasm_op_table    // 0xC0 i32.extend8_s
    .word wasm_call_func_idx.op_i32_extend16_s-wasm_call_func_idx.wasm_op_table    // 0xC1 i32.extend16_s
    .word wasm_call_func_idx.op_i64_extend8_s-wasm_call_func_idx.wasm_op_table    // 0xC2 i64.extend8_s
    .word wasm_call_func_idx.op_i64_extend16_s-wasm_call_func_idx.wasm_op_table    // 0xC3 i64.extend16_s
    .word wasm_call_func_idx.op_i64_extend32_s-wasm_call_func_idx.wasm_op_table    // 0xC4 i64.extend32_s
    .rept 55
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table
    .endr    // 0xC5..0xFB
    .word wasm_call_func_idx.op_fc_prefix-wasm_call_func_idx.wasm_op_table    // 0xFC bulk memory & saturating trunc
    .rept 3
    .word wasm_call_func_idx.op_trap-wasm_call_func_idx.wasm_op_table
    .endr    // 0xFD..0xFF
