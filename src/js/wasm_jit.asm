; src/js/wasm_jit.asm - Pure x86-64 WebAssembly (wasm32) W^X Baseline JIT Compiler
; Zero C, zero libc, zero external libraries.
;
; Strict W^X enforcement:
;   1. Allocate 64 KB code buffer via mmap(PROT_READ | PROT_WRITE)
;   2. Compile wasm32 bytecode functions directly to native x86-64 + SSE2 machine code
;   3. Resolve internal call/branch/trap patches
;   4. Flip buffer permissions via mprotect(PROT_READ | PROT_EXEC) (NEVER W+X!)
;
; Exports:
;   wasm_jit_compile_module(rdi=wasm_mod_ptr) -> rax=num_compiled
;   wasm_jit_call(rdi=wasm_mod_ptr, esi=func_idx, rdx=args_qword_ptr, ecx=argc, r8=ret_out_ptr) -> rax (1=JIT, 0=fallback)
;   wasm_jit_free_module(rdi=wasm_mod_ptr)
;   wasm_jit_set_enabled(edi=flag)
;   wasm_jit_get_stats(rdi=compiled_cnt_out, rsi=total_bytes_out, rdx=last_us_out)
;   wasm_jit_parallel_rows(rdi=wasm_mod_ptr, esi=func_idx, edx=y_start, ecx=y_end, r8=extra_args_ptr, r9d=extra_argc)

%include "syscall.inc"
%include "abi.inc"

extern sys_mmap, sys_mprotect, sys_munmap, sys_now_us
extern mem_zero
extern js_jit_register_wasm
extern threads_parallel_for

; ============================================================================
; WasmInstance Offsets (must match src/js/wasm.asm)
; ============================================================================
%define WASM_MAX_TYPES      32
%define WASM_MAX_FUNCS      64
%define WASM_MAX_GLOBALS    32
%define WASM_MAX_EXPORTS    32

%define WT_PARAM_CNT        0
%define WT_RES_CNT          4
%define WT_PARAMS           8
%define WT_RESULTS          24
%define WT_SIZE             32

%define WF_TYPE_IDX         0
%define WF_LOCAL_CNT        4
%define WF_CODE_PTR         8
%define WF_CODE_END         16
%define WF_TOTAL_LOCALS     24
%define WF_RES_ARITY        28
%define WF_SIZE             32

%define WE_NAME_PTR         0
%define WE_NAME_LEN         8
%define WE_KIND             12
%define WE_IDX              16
%define WE_SIZE             32

%define WI_MEM_PTR          24
%define WI_MEM_LEN          32
%define WI_MEM_PAGES        48
%define WI_MEM_MAX_PAGES    52
%define WI_HAS_MEM          56
%define WI_TYPE_CNT         60
%define WI_FUNC_CNT         64
%define WI_GLOBAL_CNT       68
%define WI_EXPORT_CNT       72

; JIT metadata stored in reserved header & gap inside WasmInstance
%define WI_JIT_CODE_PTR     104     ; qword: mmap'd RX code buffer
%define WI_JIT_CODE_CAP     112     ; qword: mmap size (131072)
%define WI_JIT_CODE_LEN     120     ; dword: emitted bytes
%define WI_JIT_COMPILED     124     ; dword: number of compiled funcs
%define WI_TABLE_LEN        128     ; dword
%define WI_TABLE_MAX        132     ; dword
%define WI_HAS_TABLE        136     ; dword

%define WI_TYPES            256
%define WI_FUNCS            1280
%define WI_GLOBALS          3328
%define WI_EXPORTS          3840

; Per-function JIT table in WasmInstance gap (4864..6911, 64 * 32 = 2048 bytes)
%define WI_JIT_FUNCS        4864
%define WI_TABLE            6912    ; 256 * 4 = 1024 bytes (6912..7935)
%define WJF_ENTRY_PTR       0       ; qword: native entry address (0 if uncompiled)
%define WJF_CODE_SIZE       8       ; dword: emitted byte count
%define WJF_FLAGS           12      ; dword: bit0 = compiled
%define WJF_CALL_COUNT      16      ; qword: invocation counter
%define WJF_LAST_US         24      ; qword: last execution duration in us
%define WJF_SIZE            32

; Code buffer limits (128 KB for full DOOM + complex wasm32 modules)
%define WJIT_BUF_CAP        131072
%define WJIT_CODE_LIMIT     130048

; Compile-time Control Frame (160 bytes, max 64 nested blocks)
%define WCF_KIND            0       ; dword: 0=func, 1=block, 2=loop, 3=if
%define WCF_RES_ARITY       4       ; dword: 0 or 1
%define WCF_ENTRY_SP        8       ; dword: stack depth on entry
%define WCF_START_OFF       12      ; dword: code offset of loop header
%define WCF_ELSE_PATCH      16      ; dword: rel32 patch off for if-false jz
%define WCF_END_PATCH       20      ; dword: rel32 patch off for else-skip jmp
%define WCF_HAS_ELSE        24      ; dword: 0 or 1
%define WCF_OUTER_UNREACH   28      ; dword: 1 if entered while unreachable
%define WCF_BR_CNT          32      ; dword: pending br/br_if patches
%define WCF_BR_ARR          36      ; 31 * 4 = 124 bytes
%define WCF_BR_MAX          31
%define WCF_SIZE            160
%define WCF_MAX             64

; Call patch entry (8 bytes, max 512 per module)
%define WCP_PATCH_OFF       0       ; dword: offset of rel32 inside code buf
%define WCP_CALLEE_IDX      4       ; dword: target func_idx
%define WCP_SIZE            8
%define WCP_MAX             512

; Trap/Return patch limits per function
%define WJIT_MAX_RET_P      128
%define WJIT_MAX_TRAP_P     1024

; Compiler Context (stack-allocated during wasm_jit_compile_module)
%define WC_MOD              0       ; qword: WasmInstance*
%define WC_CODE             8       ; qword: RW code buffer base
%define WC_LEN              16      ; dword: current write cursor
%define WC_ERR              20      ; dword: 1 if current function failed
%define WC_SP_DEPTH         24      ; dword: current compile-time value stack depth
%define WC_CSP              28      ; dword: compile-time control stack depth
%define WC_UNREACH          32      ; dword: 1 if current point is unreachable
%define WC_FN_IDX           36      ; dword: current func_idx
%define WC_FN_RES_ARITY     40      ; dword: 0 or 1
%define WC_FN_TOTAL_LOC     44      ; dword: total locals in current func
%define WC_FN_PARAM_CNT     48      ; dword: param count in current func
%define WC_RET_CNT          52      ; dword: pending return jumps in current func
%define WC_TRAP_CNT         56      ; dword: pending trap jumps in current func
%define WC_CALL_CNT         60      ; dword: total call patches in module
%define WC_FN_CALL_START    64      ; dword: WC_CALL_CNT at start of current func
%define WC_FN_START_OFF     68      ; dword: WC_LEN at start of current func
%define WC_RET_ARR          72      ; 128 * 4 = 512 bytes (72..583)
%define WC_TRAP_ARR         584     ; 1024 * 4 = 4096 bytes (584..4679)
%define WC_CSTACK           4680    ; 64 * 160 = 10240 bytes (4680..14919)
%define WC_CALLS            14920   ; 512 * 8 = 4096 bytes (14920..19015)
%define WC_FN_CALLER        19016   ; 512 * 4 = 2048 bytes (19016..21063)
%define WC_SIZE             21072

section .data
global g_wasm_jit_enabled
g_wasm_jit_enabled:     dd 1

section .bss
align 8
g_wasm_jit_compiled_cnt: resq 1
g_wasm_jit_total_bytes:  resq 1
g_wasm_jit_last_us:      resq 1

section .rodata
; Compact x86-64 instruction templates
wj_i32_add:     db 0x59, 0x8B, 0x04, 0x24, 0x01, 0xC8, 0x48, 0x89, 0x04, 0x24
wj_i32_sub:     db 0x59, 0x8B, 0x04, 0x24, 0x29, 0xC8, 0x48, 0x89, 0x04, 0x24
wj_i32_mul:     db 0x59, 0x8B, 0x04, 0x24, 0x0F, 0xAF, 0xC1, 0x48, 0x89, 0x04, 0x24
wj_i32_and:     db 0x59, 0x8B, 0x04, 0x24, 0x21, 0xC8, 0x48, 0x89, 0x04, 0x24
wj_i32_or:      db 0x59, 0x8B, 0x04, 0x24, 0x09, 0xC8, 0x48, 0x89, 0x04, 0x24
wj_i32_xor:     db 0x59, 0x8B, 0x04, 0x24, 0x31, 0xC8, 0x48, 0x89, 0x04, 0x24
wj_i32_shl:     db 0x59, 0x8B, 0x04, 0x24, 0xD3, 0xE0, 0x48, 0x89, 0x04, 0x24
wj_i32_shr_s:   db 0x59, 0x8B, 0x04, 0x24, 0xD3, 0xF8, 0x48, 0x89, 0x04, 0x24
wj_i32_shr_u:   db 0x59, 0x8B, 0x04, 0x24, 0xD3, 0xE8, 0x48, 0x89, 0x04, 0x24
wj_i32_rotl:    db 0x59, 0x8B, 0x04, 0x24, 0xD3, 0xC0, 0x48, 0x89, 0x04, 0x24
wj_i32_rotr:    db 0x59, 0x8B, 0x04, 0x24, 0xD3, 0xC8, 0x48, 0x89, 0x04, 0x24

wj_i32_eqz:     db 0x31, 0xC0, 0x83, 0x3C, 0x24, 0x00, 0x0F, 0x94, 0xC0, 0x48, 0x89, 0x04, 0x24
wj_i64_eqz:     db 0x31, 0xC0, 0x48, 0x83, 0x3C, 0x24, 0x00, 0x0F, 0x94, 0xC0, 0x48, 0x89, 0x04, 0x24

wj_i64_add:     db 0x59, 0x48, 0x01, 0x0C, 0x24
wj_i64_sub:     db 0x59, 0x48, 0x29, 0x0C, 0x24
wj_i64_mul:     db 0x59, 0x48, 0x8B, 0x04, 0x24, 0x48, 0x0F, 0xAF, 0xC1, 0x48, 0x89, 0x04, 0x24
wj_i64_and:     db 0x59, 0x48, 0x21, 0x0C, 0x24
wj_i64_or:      db 0x59, 0x48, 0x09, 0x0C, 0x24
wj_i64_xor:     db 0x59, 0x48, 0x31, 0x0C, 0x24
wj_i64_shl:     db 0x59, 0x48, 0xD3, 0x24, 0x24
wj_i64_shr_s:   db 0x59, 0x48, 0xD3, 0x3C, 0x24
wj_i64_shr_u:   db 0x59, 0x48, 0xD3, 0x2C, 0x24
wj_i64_rotl:    db 0x59, 0x48, 0xD3, 0x04, 0x24
wj_i64_rotr:    db 0x59, 0x48, 0xD3, 0x0C, 0x24

wj_f32_abs:     db 0x81, 0x24, 0x24, 0xFF, 0xFF, 0xFF, 0x7F, 0x8B, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_f32_neg:     db 0x81, 0x34, 0x24, 0x00, 0x00, 0x00, 0x80, 0x8B, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_f32_sqrt:    db 0xF3, 0x0F, 0x51, 0x04, 0x24, 0xF3, 0x0F, 0x11, 0x04, 0x24
wj_f32_eq:      db 0xF3, 0x0F, 0x10, 0x44, 0x24, 0x08, 0x0F, 0x2E, 0x04, 0x24
                db 0x0F, 0x94, 0xC0, 0x0F, 0x9B, 0xC2, 0x20, 0xD0, 0x0F, 0xB6, 0xC0
                db 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f32_ne:      db 0xF3, 0x0F, 0x10, 0x44, 0x24, 0x08, 0x0F, 0x2E, 0x04, 0x24
                db 0x0F, 0x95, 0xC0, 0x0F, 0x9A, 0xC2, 0x08, 0xD0, 0x0F, 0xB6, 0xC0
                db 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f32_lt:      db 0xF3, 0x0F, 0x10, 0x04, 0x24, 0x0F, 0x2E, 0x44, 0x24, 0x08
                db 0x0F, 0x97, 0xC0, 0x0F, 0xB6, 0xC0, 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f32_gt:      db 0xF3, 0x0F, 0x10, 0x44, 0x24, 0x08, 0x0F, 0x2E, 0x04, 0x24
                db 0x0F, 0x97, 0xC0, 0x0F, 0xB6, 0xC0, 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f32_le:      db 0xF3, 0x0F, 0x10, 0x04, 0x24, 0x0F, 0x2E, 0x44, 0x24, 0x08
                db 0x0F, 0x93, 0xC0, 0x0F, 0xB6, 0xC0, 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f32_ge:      db 0xF3, 0x0F, 0x10, 0x44, 0x24, 0x08, 0x0F, 0x2E, 0x04, 0x24
                db 0x0F, 0x93, 0xC0, 0x0F, 0xB6, 0xC0, 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f32_copysign: db 0x5A, 0x8B, 0x04, 0x24, 0x25, 0xFF, 0xFF, 0xFF, 0x7F
                 db 0x81, 0xE2, 0x00, 0x00, 0x00, 0x80, 0x09, 0xD0, 0x48, 0x89, 0x04, 0x24

wj_cvtsi32_f32: db 0xF3, 0x0F, 0x2A, 0x04, 0x24, 0xF3, 0x0F, 0x11, 0x04, 0x24
wj_cvtu32_f32:  db 0x8B, 0x04, 0x24, 0xF3, 0x48, 0x0F, 0x2A, 0xC0, 0xF3, 0x0F, 0x11, 0x04, 0x24
wj_cvtsi64_f32: db 0xF3, 0x48, 0x0F, 0x2A, 0x04, 0x24, 0xF3, 0x0F, 0x11, 0x04, 0x24
wj_trunc_f32_s32: db 0xF3, 0x0F, 0x2C, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_trunc_f32_u32: db 0xF3, 0x48, 0x0F, 0x2C, 0x04, 0x24, 0x89, 0xC0, 0x48, 0x89, 0x04, 0x24
wj_trunc_f32_s64: db 0xF3, 0x48, 0x0F, 0x2C, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_demote_f64:  db 0xF2, 0x0F, 0x5A, 0x04, 0x24, 0xF3, 0x0F, 0x11, 0x04, 0x24
wj_promote_f32: db 0xF3, 0x0F, 0x5A, 0x04, 0x24, 0xF2, 0x0F, 0x11, 0x04, 0x24
wj_i32_ext8_s:  db 0x0F, 0xBE, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_i32_ext16_s: db 0x0F, 0xBF, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_i64_ext8_s:  db 0x48, 0x0F, 0xBE, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_i64_ext16_s: db 0x48, 0x0F, 0xBF, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24

wj_f64_abs:     db 0x48, 0xB8, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x7F, 0x48, 0x21, 0x04, 0x24
wj_f64_neg:     db 0x48, 0xB8, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80, 0x48, 0x31, 0x04, 0x24
wj_f64_sqrt:    db 0xF2, 0x0F, 0x51, 0x04, 0x24, 0xF2, 0x0F, 0x11, 0x04, 0x24

wj_f64_eq:      db 0xF2, 0x0F, 0x10, 0x44, 0x24, 0x08, 0x66, 0x0F, 0x2E, 0x04, 0x24
                db 0x0F, 0x94, 0xC0, 0x0F, 0x9B, 0xC2, 0x20, 0xD0, 0x0F, 0xB6, 0xC0
                db 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f64_ne:      db 0xF2, 0x0F, 0x10, 0x44, 0x24, 0x08, 0x66, 0x0F, 0x2E, 0x04, 0x24
                db 0x0F, 0x95, 0xC0, 0x0F, 0x9A, 0xC2, 0x08, 0xD0, 0x0F, 0xB6, 0xC0
                db 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f64_lt:      db 0xF2, 0x0F, 0x10, 0x04, 0x24, 0x66, 0x0F, 0x2E, 0x44, 0x24, 0x08
                db 0x0F, 0x97, 0xC0, 0x0F, 0xB6, 0xC0, 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f64_gt:      db 0xF2, 0x0F, 0x10, 0x44, 0x24, 0x08, 0x66, 0x0F, 0x2E, 0x04, 0x24
                db 0x0F, 0x97, 0xC0, 0x0F, 0xB6, 0xC0, 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f64_le:      db 0xF2, 0x0F, 0x10, 0x04, 0x24, 0x66, 0x0F, 0x2E, 0x44, 0x24, 0x08
                db 0x0F, 0x93, 0xC0, 0x0F, 0xB6, 0xC0, 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24
wj_f64_ge:      db 0xF2, 0x0F, 0x10, 0x44, 0x24, 0x08, 0x66, 0x0F, 0x2E, 0x04, 0x24
                db 0x0F, 0x93, 0xC0, 0x0F, 0xB6, 0xC0, 0x48, 0x83, 0xC4, 0x08, 0x48, 0x89, 0x04, 0x24

wj_cvtsi32_f64: db 0xF2, 0x0F, 0x2A, 0x04, 0x24, 0xF2, 0x0F, 0x11, 0x04, 0x24
wj_cvtu32_f64:  db 0x8B, 0x04, 0x24, 0xF2, 0x48, 0x0F, 0x2A, 0xC0, 0xF2, 0x0F, 0x11, 0x04, 0x24
wj_cvtsi64_f64: db 0xF2, 0x48, 0x0F, 0x2A, 0x04, 0x24, 0xF2, 0x0F, 0x11, 0x04, 0x24
wj_trunc_s32:   db 0xF2, 0x0F, 0x2C, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_trunc_u32:   db 0xF2, 0x48, 0x0F, 0x2C, 0x04, 0x24, 0x89, 0xC0, 0x48, 0x89, 0x04, 0x24
wj_trunc_s64:   db 0xF2, 0x48, 0x0F, 0x2C, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_wrap32:      db 0x8B, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_sext32:      db 0x48, 0x63, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_select:      db 0x58, 0x5A, 0x85, 0xC0, 0x75, 0x04, 0x48, 0x89, 0x14, 0x24
wj_drop:        db 0x48, 0x83, 0xC4, 0x08

section .text

global wasm_jit_compile_module, wasm_jit_call, wasm_jit_free_module
global wasm_jit_set_enabled, wasm_jit_get_stats, wasm_jit_parallel_rows

; ============================================================================
; Control / Stats API
; ============================================================================
wasm_jit_set_enabled:
    mov [rel g_wasm_jit_enabled], edi
    ret

wasm_jit_get_stats:
    test rdi, rdi
    jz .no_cnt
    mov rax, [rel g_wasm_jit_compiled_cnt]
    mov [rdi], rax
.no_cnt:
    test rsi, rsi
    jz .no_bytes
    mov rax, [rel g_wasm_jit_total_bytes]
    mov [rsi], rax
.no_bytes:
    test rdx, rdx
    jz .done
    mov rax, [rel g_wasm_jit_last_us]
    mov [rdx], rax
.done:
    ret

; ============================================================================
; wasm_jit_free_module(rdi=wasm_mod_ptr)
; Unmaps RX code buffer owned by WasmInstance.
; ============================================================================
wasm_jit_free_module:
    test rdi, rdi
    jz .done
    push rbx
    mov rbx, rdi
    mov rdi, [rbx + WI_JIT_CODE_PTR]
    test rdi, rdi
    jz .clear
    mov rsi, [rbx + WI_JIT_CODE_CAP]
    test rsi, rsi
    jz .clear
    call sys_munmap
.clear:
    mov qword [rbx + WI_JIT_CODE_PTR], 0
    mov qword [rbx + WI_JIT_CODE_CAP], 0
    mov dword [rbx + WI_JIT_CODE_LEN], 0
    mov dword [rbx + WI_JIT_COMPILED], 0
    lea rdi, [rbx + WI_JIT_FUNCS]
    mov esi, WASM_MAX_FUNCS * WJF_SIZE
    call mem_zero
    pop rbx
.done:
    ret

; ============================================================================
; Local LEB128 Decoders (rdi=ptr, rsi=end -> rax=val, rdx=new_ptr or 0)
; ============================================================================
wj_read_u32:
    xor eax, eax
    xor ecx, ecx
.l:
    cmp rdi, rsi
    jae .err
    movzx r8d, byte [rdi]
    inc rdi
    mov r9d, r8d
    and r9d, 0x7F
    shl r9d, cl
    or eax, r9d
    test r8d, 0x80
    jz .ok
    add ecx, 7
    cmp ecx, 35
    jae .err
    jmp .l
.ok:
    mov rdx, rdi
    ret
.err:
    xor edx, edx
    ret

wj_read_i32:
    xor eax, eax
    xor ecx, ecx
.l:
    cmp rdi, rsi
    jae .err
    movzx r8d, byte [rdi]
    inc rdi
    mov r9d, r8d
    and r9d, 0x7F
    shl r9d, cl
    or eax, r9d
    add ecx, 7
    test r8d, 0x80
    jz .done
    cmp ecx, 35
    jae .err
    jmp .l
.done:
    cmp ecx, 32
    jae .sext
    test r8d, 0x40
    jz .sext
    mov r9d, -1
    shl r9d, cl
    or eax, r9d
.sext:
    movsxd rax, eax
    mov rdx, rdi
    ret
.err:
    xor edx, edx
    ret

wj_read_i64:
    xor eax, eax
    xor ecx, ecx
.l:
    cmp rdi, rsi
    jae .err
    movzx r8d, byte [rdi]
    inc rdi
    mov r9d, r8d
    and r9d, 0x7F
    shl r9, cl
    or rax, r9
    add ecx, 7
    test r8d, 0x80
    jz .done
    cmp ecx, 70
    jae .err
    jmp .l
.done:
    cmp ecx, 64
    jae .ok
    test r8d, 0x40
    jz .ok
    mov r9, -1
    shl r9, cl
    or rax, r9
.ok:
    mov rdx, rdi
    ret
.err:
    xor edx, edx
    ret

; ============================================================================
; Emission Helpers (rbx = CompilerCtx*)
; ============================================================================
wj_emit1:
    mov ecx, [rbx + WC_LEN]
    cmp ecx, WJIT_CODE_LIMIT
    jae .err
    mov rdx, [rbx + WC_CODE]
    mov [rdx + rcx], al
    inc ecx
    mov [rbx + WC_LEN], ecx
    ret
.err:
    mov dword [rbx + WC_ERR], 1
    ret

wj_emit4:
    mov ecx, [rbx + WC_LEN]
    cmp ecx, WJIT_CODE_LIMIT
    jae .err
    mov rdx, [rbx + WC_CODE]
    mov [rdx + rcx], eax
    add ecx, 4
    mov [rbx + WC_LEN], ecx
    ret
.err:
    mov dword [rbx + WC_ERR], 1
    ret

wj_emit8:
    mov ecx, [rbx + WC_LEN]
    cmp ecx, WJIT_CODE_LIMIT
    jae .err
    mov rdx, [rbx + WC_CODE]
    mov [rdx + rcx], rax
    add ecx, 8
    mov [rbx + WC_LEN], ecx
    ret
.err:
    mov dword [rbx + WC_ERR], 1
    ret

; wj_emit_bytes(rsi=src, ecx=count)
wj_emit_bytes:
    mov edx, [rbx + WC_LEN]
    lea eax, [edx + ecx]
    cmp eax, WJIT_CODE_LIMIT
    jae .err
    mov rdi, [rbx + WC_CODE]
    add rdi, rdx
    mov [rbx + WC_LEN], eax
.cp:
    test ecx, ecx
    jz .ok
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec ecx
    jmp .cp
.ok:
    ret
.err:
    mov dword [rbx + WC_ERR], 1
    ret

; wj_patch32(eax=patch_off, edx=target_off)
wj_patch32:
    lea ecx, [eax + 4]
    sub edx, ecx
    mov r8, [rbx + WC_CODE]
    mov [r8 + rax], edx
    ret

; wj_add_trap_patch(eax=patch_off)
wj_add_trap_patch:
    mov ecx, [rbx + WC_TRAP_CNT]
    cmp ecx, WJIT_MAX_TRAP_P
    jae .err
    mov [rbx + WC_TRAP_ARR + rcx * 4], eax
    inc ecx
    mov [rbx + WC_TRAP_CNT], ecx
    ret
.err:
    mov dword [rbx + WC_ERR], 1
    ret

; wj_add_ret_patch(eax=patch_off)
wj_add_ret_patch:
    mov ecx, [rbx + WC_RET_CNT]
    cmp ecx, WJIT_MAX_RET_P
    jae .err
    mov [rbx + WC_RET_ARR + rcx * 4], eax
    inc ecx
    mov [rbx + WC_RET_CNT], ecx
    ret
.err:
    mov dword [rbx + WC_ERR], 1
    ret

; wj_emit_add_rsp(eax=delta_bytes)
wj_emit_add_rsp:
    test eax, eax
    jz .done
    push rax
    mov al, 0x48
    call wj_emit1
    pop rax
    cmp eax, 127
    ja .d32
    push rax
    mov al, 0x83
    call wj_emit1
    mov al, 0xC4
    call wj_emit1
    pop rax
    call wj_emit1
    ret
.d32:
    push rax
    mov al, 0x81
    call wj_emit1
    mov al, 0xC4
    call wj_emit1
    pop rax
    call wj_emit4
.done:
    ret

; wj_emit_local_disp(eax=local_idx) -> edx = -8*(local_idx + 1)
; Emits push qword [rbp + disp] (local.get)
wj_emit_local_get:
    inc eax
    imul eax, -8
    push rax
    mov al, 0xFF
    call wj_emit1
    pop rax
    cmp eax, -128
    jl .d32
    push rax
    mov al, 0x75
    call wj_emit1
    pop rax
    call wj_emit1
    ret
.d32:
    push rax
    mov al, 0xB5
    call wj_emit1
    pop rax
    call wj_emit4
    ret

; Emits pop qword [rbp + disp] (local.set)
wj_emit_local_set:
    inc eax
    imul eax, -8
    push rax
    mov al, 0x8F
    call wj_emit1
    pop rax
    cmp eax, -128
    jl .d32
    push rax
    mov al, 0x45
    call wj_emit1
    pop rax
    call wj_emit1
    ret
.d32:
    push rax
    mov al, 0x85
    call wj_emit1
    pop rax
    call wj_emit4
    ret

; Emits mov rax, [rsp]; mov [rbp + disp], rax (local.tee)
wj_emit_local_tee:
    inc eax
    imul eax, -8
    push rax
    ; mov rax, [rsp] = 48 8B 04 24
    mov eax, 0x24048B48
    call wj_emit4
    mov al, 0x48
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    pop rax
    cmp eax, -128
    jl .d32
    push rax
    mov al, 0x45
    call wj_emit1
    pop rax
    call wj_emit1
    ret
.d32:
    push rax
    mov al, 0x85
    call wj_emit1
    pop rax
    call wj_emit4
    ret

; wj_emit_i32_cmp(al=setcc_opcode_byte)
; pop rcx; mov edx, [rsp]; xor eax, eax; cmp edx, ecx; setCC al; mov [rsp], rax
wj_emit_i32_cmp:
    push rax
    mov eax, 0x24148B59         ; 59 8B 14 24
    call wj_emit4
    mov eax, 0xCA39C031         ; 31 C0 39 CA
    call wj_emit4
    mov al, 0x0F
    call wj_emit1
    pop rax
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov eax, 0x24048948         ; 48 89 04 24
    call wj_emit4
    ret

; wj_emit_i64_cmp(al=setcc_opcode_byte)
; pop rcx; mov rdx, [rsp]; xor eax, eax; cmp rdx, rcx; setCC al; mov [rsp], rax
wj_emit_i64_cmp:
    push rax
    mov al, 0x59
    call wj_emit1
    mov eax, 0x24148B48         ; 48 8B 14 24
    call wj_emit4
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov al, 0x48
    call wj_emit1
    mov al, 0x39
    call wj_emit1
    mov al, 0xCA
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    pop rax
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov eax, 0x24048948         ; 48 89 04 24
    call wj_emit4
    ret

; wj_emit_f32_bin(al=sse_op: 0x58=add, 0x5C=sub, 0x59=mul, 0x5E=div, 0x5D=min, 0x5F=max)
wj_emit_f32_bin:
    push rax
    ; movss xmm0, [rsp + 8] = F3 0F 10 44 24 08
    mov eax, 0x44100FF3
    call wj_emit4
    mov al, 0x24
    call wj_emit1
    mov al, 0x08
    call wj_emit1
    ; <op>ss xmm0, [rsp] = F3 0F <op> 04 24
    mov al, 0xF3
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    pop rax
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    ; add rsp, 8 = 48 83 C4 08
    mov eax, 0x08C48348
    call wj_emit4
    ; movd eax, xmm0; mov [rsp], rax = 66 0F 7E C0 48 89 04 24
    mov eax, 0xC07E0F66
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
    ret

; wj_emit_f64_bin(al=sse2_op: 0x58=add, 0x5C=sub, 0x59=mul, 0x5E=div)
wj_emit_f64_bin:
    push rax
    ; movsd xmm0, [rsp + 8] = F2 0F 10 44 24 08
    mov eax, 0x44100FF2
    call wj_emit4
    mov al, 0x24
    call wj_emit1
    mov al, 0x08
    call wj_emit1
    ; <op>sd xmm0, [rsp] = F2 0F <op> 04 24
    mov al, 0xF2
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    pop rax
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    ; add rsp, 8 = 48 83 C4 08
    mov eax, 0x08C48348
    call wj_emit4
    ; movsd [rsp], xmm0 = F2 0F 11 04 24
    mov eax, 0x04110FF2
    call wj_emit4
    mov al, 0x24
    call wj_emit1
    ret

; wj_emit_mem_ea(eax=offset, ecx=access_size)
; Assumes base_addr (u32 zero-extended in rax) is already in rax!
; Emits offset add + bounds check against r13 (mem_len) -> ja trap_epilogue.
wj_emit_mem_bounds:
    push rcx
    test eax, eax
    jz .no_off
    ; mov ecx, offset; add rax, rcx
    push rax
    mov al, 0xB9
    call wj_emit1
    pop rax
    call wj_emit4
    ; add rax, rcx = 48 01 C8
    mov al, 0x48
    call wj_emit1
    mov al, 0x01
    call wj_emit1
    mov al, 0xC8
    call wj_emit1
.no_off:
    ; lea rcx, [rax + access_size] = 48 8D 48 <size>
    mov al, 0x48
    call wj_emit1
    mov al, 0x8D
    call wj_emit1
    mov al, 0x48
    call wj_emit1
    pop rcx
    mov al, cl
    call wj_emit1
    ; cmp rcx, r13 = 4C 39 E9
    mov al, 0x4C
    call wj_emit1
    mov al, 0x39
    call wj_emit1
    mov al, 0xE9
    call wj_emit1
    ; ja trap_epilogue = 0F 87 <rel32>
    mov al, 0x0F
    call wj_emit1
    mov al, 0x87
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    ret

; ============================================================================
; Internal: wj_compile_func(rbx=CompilerCtx*, edi=func_idx) -> eax (1=ok, 0=fail)
; ============================================================================
wj_compile_func:
    push r12
    push r13
    push r14
    push r15
    push rbp

    mov r14, [rbx + WC_MOD]     ; WasmInstance*
    mov [rbx + WC_FN_IDX], edi
    mov dword [rbx + WC_ERR], 0
    mov dword [rbx + WC_SP_DEPTH], 0
    mov dword [rbx + WC_CSP], 0
    mov dword [rbx + WC_UNREACH], 0
    mov dword [rbx + WC_RET_CNT], 0
    mov dword [rbx + WC_TRAP_CNT], 0

    mov eax, [rbx + WC_LEN]
    ; Align function start to 16 bytes with NOPs (0x90)
    add eax, 15
    and eax, ~15
    cmp eax, WJIT_CODE_LIMIT
    jae .fail
    mov rdx, [rbx + WC_CODE]
    mov ecx, [rbx + WC_LEN]
.pad_l:
    cmp ecx, eax
    jae .pad_done
    mov byte [rdx + rcx], 0x90
    inc ecx
    jmp .pad_l
.pad_done:
    mov [rbx + WC_LEN], eax
    mov [rbx + WC_FN_START_OFF], eax
    mov eax, [rbx + WC_CALL_CNT]
    mov [rbx + WC_FN_CALL_START], eax

    ; Fetch WasmFunc* & WasmType*
    mov eax, edi
    shl eax, 5
    lea r15, [r14 + WI_FUNCS + rax] ; WasmFunc*
    mov ecx, [r15 + WF_TYPE_IDX]
    shl ecx, 5
    lea rbp, [r14 + WI_TYPES + rcx] ; WasmType*

    mov eax, [r15 + WF_TOTAL_LOCALS]
    cmp eax, 256
    ja .fail
    mov [rbx + WC_FN_TOTAL_LOC], eax
    mov eax, [rbp + WT_PARAM_CNT]
    mov [rbx + WC_FN_PARAM_CNT], eax
    mov eax, [r15 + WF_RES_ARITY]
    cmp eax, 1
    ja .fail
    mov [rbx + WC_FN_RES_ARITY], eax

    ; --------------------------------------------------------------------
    ; Emit Function Prologue
    ;   push rbp; mov rbp, rsp
    ;   sub rsp, locals_bytes (16-byte aligned)
    ;   copy params from [rbp + 16 + 8*(param_cnt-1-i)] -> [rbp - 8*(i+1)]
    ;   zero extra locals [rbp - 8*(param_cnt+1) .. -8*total_locals]
    ; --------------------------------------------------------------------
    mov al, 0x55                ; push rbp
    call wj_emit1
    mov al, 0x48
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xE5                ; mov rbp, rsp
    call wj_emit1

    mov eax, [rbx + WC_FN_TOTAL_LOC]
    shl eax, 3                  ; * 8
    add eax, 15
    and eax, ~15                ; 16-byte aligned frame
    test eax, eax
    jz .no_sub_rsp
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0x81
    call wj_emit1
    mov al, 0xEC                ; sub rsp, imm32
    call wj_emit1
    pop rax
    call wj_emit4
.no_sub_rsp:

    ; Copy params: for i = 0 .. param_cnt - 1:
    ;   src = [rbp + 16 + 8*(param_cnt - 1 - i)]
    ;   dst = [rbp - 8*(i + 1)]
    xor r12d, r12d
    mov r13d, [rbx + WC_FN_PARAM_CNT]
.cp_param:
    cmp r12d, r13d
    jae .zero_extra
    mov eax, r13d
    dec eax
    sub eax, r12d
    shl eax, 3
    add eax, 16                 ; src disp (>0)
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0x8B
    call wj_emit1
    mov al, 0x85                ; mov rax, [rbp + disp32]
    call wj_emit1
    pop rax
    call wj_emit4
    ; Store to [rbp - 8*(i+1)]
    mov eax, r12d
    inc eax
    imul eax, -8
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0x85                ; mov [rbp + disp32], rax
    call wj_emit1
    pop rax
    call wj_emit4
    inc r12d
    jmp .cp_param

.zero_extra:
    mov r13d, [rbx + WC_FN_TOTAL_LOC]
    cmp r12d, r13d
    jae .push_fn_ctrl
    ; xor eax, eax
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
.z_loop:
    cmp r12d, r13d
    jae .push_fn_ctrl
    mov eax, r12d
    inc eax
    imul eax, -8
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    pop rax
    call wj_emit4
    inc r12d
    jmp .z_loop

.push_fn_ctrl:
    ; Push function control frame (kind = 0)
    lea rdi, [rbx + WC_CSTACK]
    mov esi, WCF_SIZE
    call mem_zero
    mov dword [rbx + WC_CSTACK + WCF_KIND], 0
    mov eax, [rbx + WC_FN_RES_ARITY]
    mov [rbx + WC_CSTACK + WCF_RES_ARITY], eax
    mov dword [rbx + WC_CSTACK + WCF_ENTRY_SP], 0
    mov dword [rbx + WC_CSP], 1

    ; --------------------------------------------------------------------
    ; Main Bytecode Compilation Loop
    ;   r12 = pc, r13 = code_end
    ; --------------------------------------------------------------------
    mov r12, [r15 + WF_CODE_PTR]
    mov r13, [r15 + WF_CODE_END]

.bc_loop:
    cmp dword [rbx + WC_ERR], 0
    jne .fail
    cmp dword [rbx + WC_CSP], 0
    je .fn_done
    cmp r12, r13
    jae .fail

    movzx eax, byte [r12]
    inc r12

    ; Control delimiters always handled even when unreachable!
    cmp al, 0x02
    je .op_block
    cmp al, 0x03
    je .op_loop
    cmp al, 0x04
    je .op_if
    cmp al, 0x05
    je .op_else
    cmp al, 0x0B
    je .op_end

    ; If unreachable, skip instruction immediates without emitting code
    cmp dword [rbx + WC_UNREACH], 0
    jne .skip_unreach

    ; Dispatch reachable opcodes
    cmp al, 0x00
    je .op_unreachable
    cmp al, 0x01
    je .bc_loop                 ; nop
    cmp al, 0x0C
    je .op_br
    cmp al, 0x0D
    je .op_br_if
    cmp al, 0x0F
    je .op_return
    cmp al, 0x10
    je .op_call
    cmp al, 0x11
    je .op_call_indirect
    cmp al, 0x1A
    je .op_drop
    cmp al, 0x1B
    je .op_select

    cmp al, 0x20
    je .op_local_get
    cmp al, 0x21
    je .op_local_set
    cmp al, 0x22
    je .op_local_tee
    cmp al, 0x23
    je .op_global_get
    cmp al, 0x24
    je .op_global_set

    ; Memory loads/stores (0x28..0x3E)
    cmp al, 0x28
    je .op_i32_load
    cmp al, 0x29
    je .op_i64_load
    cmp al, 0x2A
    je .op_i32_load             ; f32.load
    cmp al, 0x2B
    je .op_i64_load             ; f64.load
    cmp al, 0x2C
    je .op_i32_load8_s
    cmp al, 0x2D
    je .op_i32_load8_u
    cmp al, 0x2E
    je .op_i32_load16_s
    cmp al, 0x2F
    je .op_i32_load16_u
    cmp al, 0x30
    je .op_i64_load8_s
    cmp al, 0x31
    je .op_i32_load8_u
    cmp al, 0x32
    je .op_i64_load16_s
    cmp al, 0x33
    je .op_i32_load16_u
    cmp al, 0x34
    je .op_i64_load32_s
    cmp al, 0x35
    je .op_i32_load
    cmp al, 0x36
    je .op_i32_store
    cmp al, 0x37
    je .op_i64_store
    cmp al, 0x38
    je .op_i32_store            ; f32.store
    cmp al, 0x39
    je .op_i64_store            ; f64.store
    cmp al, 0x3A
    je .op_i32_store8
    cmp al, 0x3B
    je .op_i32_store16
    cmp al, 0x3C
    je .op_i32_store8           ; i64.store8
    cmp al, 0x3D
    je .op_i32_store16          ; i64.store16
    cmp al, 0x3E
    je .op_i32_store            ; i64.store32
    cmp al, 0x3F
    je .op_mem_size
    cmp al, 0x40
    je .op_mem_grow

    ; Constants
    cmp al, 0x41
    je .op_i32_const
    cmp al, 0x42
    je .op_i64_const
    cmp al, 0x43
    je .op_f32_const
    cmp al, 0x44
    je .op_f64_const

    ; i32 comparisons (0x45..0x4F)
    cmp al, 0x45
    je .op_i32_eqz
    cmp al, 0x46
    jb .fail
    cmp al, 0x4F
    jbe .op_i32_cmp_range

    ; i64 comparisons (0x50..0x5A)
    cmp al, 0x50
    je .op_i64_eqz
    cmp al, 0x51
    jb .fail
    cmp al, 0x5A
    jbe .op_i64_cmp_range

    ; f32 comparisons (0x5B..0x60)
    cmp al, 0x5B
    je .op_f32_eq
    cmp al, 0x5C
    je .op_f32_ne
    cmp al, 0x5D
    je .op_f32_lt
    cmp al, 0x5E
    je .op_f32_gt
    cmp al, 0x5F
    je .op_f32_le
    cmp al, 0x60
    je .op_f32_ge

    ; f64 comparisons (0x61..0x66)
    cmp al, 0x61
    je .op_f64_eq
    cmp al, 0x62
    je .op_f64_ne
    cmp al, 0x63
    je .op_f64_lt
    cmp al, 0x64
    je .op_f64_gt
    cmp al, 0x65
    je .op_f64_le
    cmp al, 0x66
    je .op_f64_ge

    ; i32 arithmetic (0x6A..0x78)
    cmp al, 0x6A
    je .op_i32_add
    cmp al, 0x6B
    je .op_i32_sub
    cmp al, 0x6C
    je .op_i32_mul
    cmp al, 0x6D
    je .op_i32_div_s
    cmp al, 0x6E
    je .op_i32_div_u
    cmp al, 0x6F
    je .op_i32_rem_s
    cmp al, 0x70
    je .op_i32_rem_u
    cmp al, 0x71
    je .op_i32_and
    cmp al, 0x72
    je .op_i32_or
    cmp al, 0x73
    je .op_i32_xor
    cmp al, 0x74
    je .op_i32_shl
    cmp al, 0x75
    je .op_i32_shr_s
    cmp al, 0x76
    je .op_i32_shr_u
    cmp al, 0x77
    je .op_i32_rotl
    cmp al, 0x78
    je .op_i32_rotr

    ; i64 arithmetic (0x7C..0x88)
    cmp al, 0x7C
    je .op_i64_add
    cmp al, 0x7D
    je .op_i64_sub
    cmp al, 0x7E
    je .op_i64_mul
    cmp al, 0x83
    je .op_i64_and
    cmp al, 0x84
    je .op_i64_or
    cmp al, 0x85
    je .op_i64_xor
    cmp al, 0x86
    je .op_i64_shl
    cmp al, 0x87
    je .op_i64_shr_s
    cmp al, 0x88
    je .op_i64_shr_u
    cmp al, 0x89
    je .op_i64_rotl
    cmp al, 0x8A
    je .op_i64_rotr

    ; f32 ops (0x8B..0x98)
    cmp al, 0x8B
    je .op_f32_abs
    cmp al, 0x8C
    je .op_f32_neg
    cmp al, 0x91
    je .op_f32_sqrt
    cmp al, 0x92
    je .op_f32_add
    cmp al, 0x93
    je .op_f32_sub
    cmp al, 0x94
    je .op_f32_mul
    cmp al, 0x95
    je .op_f32_div
    cmp al, 0x96
    je .op_f32_min
    cmp al, 0x97
    je .op_f32_max
    cmp al, 0x98
    je .op_f32_copysign

    ; f64 ops (0x99..0xA5)
    cmp al, 0x99
    je .op_f64_abs
    cmp al, 0x9A
    je .op_f64_neg
    cmp al, 0x9F
    je .op_f64_sqrt
    cmp al, 0xA0
    je .op_f64_add
    cmp al, 0xA1
    je .op_f64_sub
    cmp al, 0xA2
    je .op_f64_mul
    cmp al, 0xA3
    je .op_f64_div
    cmp al, 0xA4
    je .op_f64_min
    cmp al, 0xA5
    je .op_f64_max

    ; Conversions
    cmp al, 0xA7
    je .op_wrap32
    cmp al, 0xA8
    je .op_trunc_f32_s32
    cmp al, 0xA9
    je .op_trunc_f32_u32
    cmp al, 0xAA
    je .op_trunc_s32
    cmp al, 0xAB
    je .op_trunc_u32
    cmp al, 0xAC
    je .op_sext32
    cmp al, 0xAD
    je .op_wrap32               ; i64.extend_i32_u
    cmp al, 0xAE
    je .op_trunc_f32_s64
    cmp al, 0xB0
    je .op_trunc_s64
    cmp al, 0xB2
    je .op_cvtsi32_f32
    cmp al, 0xB3
    je .op_cvtu32_f32
    cmp al, 0xB4
    je .op_cvtsi64_f32
    cmp al, 0xB6
    je .op_demote_f64
    cmp al, 0xB7
    je .op_cvtsi32_f64
    cmp al, 0xB8
    je .op_cvtu32_f64
    cmp al, 0xB9
    je .op_cvtsi64_f64
    cmp al, 0xBB
    je .op_promote_f32
    cmp al, 0xBC
    jb .fail
    cmp al, 0xBF
    jbe .bc_loop                ; reinterpret_* = no-op on untyped 64-bit slots
    cmp al, 0xC0
    je .op_i32_ext8_s
    cmp al, 0xC1
    je .op_i32_ext16_s
    cmp al, 0xC2
    je .op_i64_ext8_s
    cmp al, 0xC3
    je .op_i64_ext16_s
    cmp al, 0xC4
    je .op_sext32               ; i64.extend32_s

    jmp .fail                   ; unsupported opcode -> fallback cleanly to interpreter!

; ---- Skip immediates while in unreachable code ----
.skip_unreach:
    cmp al, 0x0C
    je .su_u32
    cmp al, 0x0D
    je .su_u32
    cmp al, 0x0E
    je .fail                    ; br_table unsupported in JIT
    cmp al, 0x10
    je .su_u32
    cmp al, 0x11
    je .su_2u32
    cmp al, 0x20
    jb .bc_loop
    cmp al, 0x24
    jbe .su_u32
    cmp al, 0x28
    jb .bc_loop
    cmp al, 0x3E
    jbe .su_2u32
    cmp al, 0x40
    jbe .su_1b
    cmp al, 0x41
    je .su_i32
    cmp al, 0x42
    je .su_i64
    cmp al, 0x43
    je .su_4b
    cmp al, 0x44
    je .su_8b
    jmp .bc_loop
.su_1b:
    inc r12
    jmp .bc_loop
.su_4b:
    add r12, 4
    jmp .bc_loop
.su_8b:
    add r12, 8
    jmp .bc_loop
.su_u32:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    jmp .bc_loop
.su_2u32:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov rdi, rdx
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    jmp .bc_loop
.su_i32:
    mov rdi, r12
    mov rsi, r13
    call wj_read_i32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    jmp .bc_loop
.su_i64:
    mov rdi, r12
    mov rsi, r13
    call wj_read_i64
    test rdx, rdx
    jz .fail
    mov r12, rdx
    jmp .bc_loop

; ---- Structured Control Flow ----
; Parse blocktype -> r11d = res_arity (0 or 1), advances r12
.parse_blocktype:
    cmp r12, r13
    jae .fail
    movzx eax, byte [r12]
    cmp al, 0x40
    je .pbt_0
    cmp al, 0x7C
    jb .pbt_idx
    cmp al, 0x7F
    jbe .pbt_1
.pbt_idx:
    mov rdi, r12
    mov rsi, r13
    call wj_read_i32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [r14 + WI_TYPE_CNT]
    jae .fail
    shl eax, 5
    mov r11d, [r14 + WI_TYPES + rax + WT_RES_CNT]
    cmp r11d, 1
    ja .fail
    ret
.pbt_0:
    inc r12
    xor r11d, r11d
    ret
.pbt_1:
    inc r12
    mov r11d, 1
    ret

.op_block:
    mov r10d, 1
    jmp .open_ctrl
.op_loop:
    mov r10d, 2
    jmp .open_ctrl
.op_if:
    mov r10d, 3
.open_ctrl:
    call .parse_blocktype       ; r11d = res_arity
    mov eax, [rbx + WC_CSP]
    cmp eax, WCF_MAX
    jae .fail
    imul rcx, rax, WCF_SIZE
    lea rbp, [rbx + WC_CSTACK + rcx]
    push r10
    push r11
    mov rdi, rbp
    mov esi, WCF_SIZE
    call mem_zero
    pop r11
    pop r10

    mov [rbp + WCF_KIND], r10d
    mov [rbp + WCF_RES_ARITY], r11d
    mov eax, [rbx + WC_UNREACH]
    mov [rbp + WCF_OUTER_UNREACH], eax

    ; For reachable `if`, pop condition and emit jz rel32
    cmp r10d, 3
    jne .oc_not_if
    cmp dword [rbx + WC_UNREACH], 0
    jne .oc_not_if
    dec dword [rbx + WC_SP_DEPTH]
    ; pop rax; test eax, eax; jz rel32 = 58 85 C0 0F 84 <rel32>
    mov al, 0x58
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    mov [rbp + WCF_ELSE_PATCH], eax
    xor eax, eax
    call wj_emit4
.oc_not_if:
    mov eax, [rbx + WC_SP_DEPTH]
    mov [rbp + WCF_ENTRY_SP], eax
    mov eax, [rbx + WC_LEN]
    mov [rbp + WCF_START_OFF], eax
    inc dword [rbx + WC_CSP]
    jmp .bc_loop

.op_else:
    mov eax, [rbx + WC_CSP]
    test eax, eax
    jz .fail
    dec eax
    imul rcx, rax, WCF_SIZE
    lea rbp, [rbx + WC_CSTACK + rcx]
    cmp dword [rbp + WCF_KIND], 3
    jne .fail
    cmp dword [rbp + WCF_HAS_ELSE], 0
    jne .fail
    mov dword [rbp + WCF_HAS_ELSE], 1

    cmp dword [rbp + WCF_OUTER_UNREACH], 0
    jne .bc_loop

    ; Emit jmp rel32 over else-body (only if end of then-branch was reachable)
    cmp dword [rbx + WC_UNREACH], 0
    jne .else_no_jmp
    mov al, 0xE9
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    mov [rbp + WCF_END_PATCH], eax
    xor eax, eax
    call wj_emit4
    jmp .else_patch
.else_no_jmp:
    mov dword [rbp + WCF_END_PATCH], -1
.else_patch:
    mov eax, [rbp + WCF_ELSE_PATCH]
    mov edx, [rbx + WC_LEN]
    call wj_patch32
    ; Reset stack height & reachability for else branch
    mov eax, [rbp + WCF_ENTRY_SP]
    mov [rbx + WC_SP_DEPTH], eax
    mov dword [rbx + WC_UNREACH], 0
    jmp .bc_loop

.op_end:
    mov eax, [rbx + WC_CSP]
    test eax, eax
    jz .fail
    dec eax
    mov [rbx + WC_CSP], eax
    imul rcx, rax, WCF_SIZE
    lea rbp, [rbx + WC_CSTACK + rcx]

    cmp dword [rbp + WCF_OUTER_UNREACH], 0
    jne .end_chk_fn

    ; Patch if-false / else-end jumps
    cmp dword [rbp + WCF_KIND], 3
    jne .end_patch_brs
    cmp dword [rbp + WCF_HAS_ELSE], 0
    jne .end_has_else
    mov eax, [rbp + WCF_ELSE_PATCH]
    mov edx, [rbx + WC_LEN]
    call wj_patch32
    jmp .end_patch_brs
.end_has_else:
    mov eax, [rbp + WCF_END_PATCH]
    cmp eax, -1
    je .end_patch_brs
    mov edx, [rbx + WC_LEN]
    call wj_patch32

.end_patch_brs:
    ; Patch all forward br/br_if targeting this frame
    xor r10d, r10d
.epb_l:
    cmp r10d, [rbp + WCF_BR_CNT]
    jae .epb_done
    mov eax, [rbp + WCF_BR_ARR + r10 * 4]
    mov edx, [rbx + WC_LEN]
    call wj_patch32
    inc r10d
    jmp .epb_l
.epb_done:
    ; Restore post-block stack depth & reachability
    mov eax, [rbp + WCF_ENTRY_SP]
    add eax, [rbp + WCF_RES_ARITY]
    mov [rbx + WC_SP_DEPTH], eax
    mov dword [rbx + WC_UNREACH], 0

.end_chk_fn:
    cmp dword [rbp + WCF_KIND], 0
    je .fn_done
    jmp .bc_loop

; ---- unreachable (0x00) ----
.op_unreachable:
    mov al, 0xE9
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    mov dword [rbx + WC_UNREACH], 1
    jmp .bc_loop

; ---- return (0x0F) ----
.op_return:
    cmp dword [rbx + WC_FN_RES_ARITY], 0
    je .ret_void
    mov al, 0x58                ; pop rax
    call wj_emit1
    jmp .ret_ep
.ret_void:
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0                ; xor eax, eax
    call wj_emit1
.ret_ep:
    mov al, 0x31
    call wj_emit1
    mov al, 0xD2                ; xor edx, edx (trap = 0)
    call wj_emit1
    mov al, 0xE9                ; jmp func_epilogue
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
    xor eax, eax
    call wj_emit4
    mov dword [rbx + WC_UNREACH], 1
    jmp .bc_loop

; ---- br (0x0C) & br_if (0x0D) ----
.op_br:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r10d, 0                 ; is_cond = 0
    jmp .emit_branch

.op_br_if:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    dec dword [rbx + WC_SP_DEPTH]
    mov r10d, 1                 ; is_cond = 1

.emit_branch:
    ; Target frame = csp - 1 - depth
    mov ecx, [rbx + WC_CSP]
    dec ecx
    sub ecx, eax
    js .fail
    imul rcx, WCF_SIZE
    lea rbp, [rbx + WC_CSTACK + rcx]

    ; Branch to function frame (kind == 0)?
    cmp dword [rbp + WCF_KIND], 0
    jne .br_not_fn
    test r10d, r10d
    jz .op_return               ; unconditional br to func = return!
    ; Conditional br_if to func: pop rax; test eax, eax; jz .skip; ...ret...; .skip:
    mov al, 0x58
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84                ; jz .skip
    call wj_emit1
    mov r11d, [rbx + WC_LEN]
    xor eax, eax
    call wj_emit4
    cmp dword [rbx + WC_FN_RES_ARITY], 0
    je .brf_void
    mov al, 0x58                ; pop rax
    call wj_emit1
    jmp .brf_go
.brf_void:
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
.brf_go:
    mov al, 0x31
    call wj_emit1
    mov al, 0xD2
    call wj_emit1
    mov al, 0xE9
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
    xor eax, eax
    call wj_emit4
    mov eax, r11d
    mov edx, [rbx + WC_LEN]
    call wj_patch32
    jmp .bc_loop

.br_not_fn:
    ; Determine target arity (0 for loop, res_arity for block/if)
    xor r8d, r8d
    cmp dword [rbp + WCF_KIND], 2
    je .br_arity_ok
    mov r8d, [rbp + WCF_RES_ARITY]
.br_arity_ok:
    ; Compute unwind count: extra = cur_sp - (entry_sp + arity)
    mov r9d, [rbx + WC_SP_DEPTH]
    sub r9d, [rbp + WCF_ENTRY_SP]
    sub r9d, r8d
    js .fail

    ; Fast path when extra == 0 (no stack unwind needed!)
    test r9d, r9d
    jnz .br_unwind

    test r10d, r10d
    jnz .br_fast_cond
    ; Unconditional jmp
    mov al, 0xE9
    call wj_emit1
    jmp .br_emit_target

.br_fast_cond:
    ; pop rax; test eax, eax; jnz rel32
    mov al, 0x58
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    jmp .br_emit_target

.br_unwind:
    ; Unwind extra slots: if cond, jump over unwind when cond==0
    mov r11d, -1
    test r10d, r10d
    jz .bru_do
    mov al, 0x58
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84                ; jz .skip
    call wj_emit1
    mov r11d, [rbx + WC_LEN]
    xor eax, eax
    call wj_emit4
.bru_do:
    test r8d, r8d
    jz .bru_nores
    mov al, 0x58                ; pop rax (preserve result)
    call wj_emit1
.bru_nores:
    mov eax, r9d
    shl eax, 3
    call wj_emit_add_rsp
    test r8d, r8d
    jz .bru_jmp
    mov al, 0x50                ; push rax
    call wj_emit1
.bru_jmp:
    mov al, 0xE9
    call wj_emit1
    push r11
    call .br_write_rel32
    pop r11
    cmp r11d, -1
    je .br_set_unreach
    mov eax, r11d
    mov edx, [rbx + WC_LEN]
    call wj_patch32
    jmp .bc_loop

.br_emit_target:
    call .br_write_rel32
    test r10d, r10d
    jnz .bc_loop
.br_set_unreach:
    mov dword [rbx + WC_UNREACH], 1
    jmp .bc_loop

; Helper: writes rel32 for loop backward jump OR registers forward patch in rbp
.br_write_rel32:
    cmp dword [rbp + WCF_KIND], 2
    je .bwr_loop
    ; Forward jump to block/if end
    mov ecx, [rbp + WCF_BR_CNT]
    cmp ecx, WCF_BR_MAX
    jae .bwr_err
    mov eax, [rbx + WC_LEN]
    mov [rbp + WCF_BR_ARR + rcx * 4], eax
    inc ecx
    mov [rbp + WCF_BR_CNT], ecx
    xor eax, eax
    call wj_emit4
    ret
.bwr_loop:
    mov eax, [rbp + WCF_START_OFF]
    mov ecx, [rbx + WC_LEN]
    add ecx, 4
    sub eax, ecx
    call wj_emit4
    ret
.bwr_err:
    mov dword [rbx + WC_ERR], 1
    ret

; ---- call (0x10) ----
.op_call:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [r14 + WI_FUNC_CNT]
    jae .fail
    mov r10d, eax               ; callee_idx

    ; Lookup callee param_cnt and res_arity
    shl eax, 5
    lea r8, [r14 + WI_FUNCS + rax]
    mov ecx, [r8 + WF_TYPE_IDX]
    shl ecx, 5
    mov r9d, [r14 + WI_TYPES + rcx + WT_PARAM_CNT] ; param_cnt
    mov r11d, [r8 + WF_RES_ARITY]                  ; res_arity

    ; Emit call rel32 (patched after all functions compile)
    mov ecx, [rbx + WC_CALL_CNT]
    cmp ecx, WCP_MAX
    jae .fail
    mov al, 0xE8
    call wj_emit1
    mov ecx, [rbx + WC_CALL_CNT]
    mov eax, [rbx + WC_LEN]
    mov [rbx + WC_CALLS + rcx * 8 + WCP_PATCH_OFF], eax
    mov [rbx + WC_CALLS + rcx * 8 + WCP_CALLEE_IDX], r10d
    mov edx, [rbx + WC_FN_IDX]
    mov [rbx + WC_FN_CALLER + rcx * 4], edx
    inc dword [rbx + WC_CALL_CNT]
    xor eax, eax
    call wj_emit4

    ; Clean caller args off stack
    test r9d, r9d
    jz .call_chk_trap
    mov eax, r9d
    shl eax, 3
    call wj_emit_add_rsp

.call_chk_trap:
    ; test edx, edx; jnz trap_epilogue = 85 D2 0F 85 <rel32>
    mov al, 0x85
    call wj_emit1
    mov al, 0xD2
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4

    ; Push return value if res_arity == 1
    test r11d, r11d
    jz .call_sp
    mov al, 0x50                ; push rax
    call wj_emit1
.call_sp:
    sub [rbx + WC_SP_DEPTH], r9d
    add [rbx + WC_SP_DEPTH], r11d
    jmp .bc_loop

; ---- call_indirect (0x11) ----
.op_call_indirect:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32            ; expected type_idx
    test rdx, rdx
    jz .fail
    mov r10d, eax               ; expected type_idx
    mov rdi, rdx
    mov rsi, r13
    call wj_read_u32            ; table_idx (must be 0)
    test rdx, rdx
    jz .fail
    test eax, eax
    jnz .fail
    mov r12, rdx
    cmp r10d, [r14 + WI_TYPE_CNT]
    jae .fail
    cmp dword [r14 + WI_HAS_TABLE], 0
    je .fail

    mov eax, r10d
    shl eax, 5
    mov r9d, [r14 + WI_TYPES + rax + WT_PARAM_CNT]
    mov r11d, [r14 + WI_TYPES + rax + WT_RES_CNT]
    cmp r11d, 1
    ja .fail

    ; pop rax; mov eax, eax (elem_idx) = 58 89 C0
    mov al, 0x58
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    ; cmp eax, [r14 + WI_TABLE_LEN] = 41 3B 86 <128>
    mov al, 0x41
    call wj_emit1
    mov al, 0x3B
    call wj_emit1
    mov al, 0x86
    call wj_emit1
    mov eax, WI_TABLE_LEN
    call wj_emit4
    ; jae trap = 0F 83 <rel32>
    mov al, 0x0F
    call wj_emit1
    mov al, 0x83
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4

    ; mov eax, [r14 + rax*4 + WI_TABLE] = 41 8B 84 86 <6912>
    mov eax, 0x86848B41
    call wj_emit4
    mov eax, WI_TABLE
    call wj_emit4
    ; cmp eax, [r14 + WI_FUNC_CNT] = 41 3B 46 40
    mov eax, 0x40463B41
    call wj_emit4
    ; jae trap = 0F 83 <rel32>
    mov al, 0x0F
    call wj_emit1
    mov al, 0x83
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4

    ; shl eax, 5 = C1 E0 05
    mov al, 0xC1
    call wj_emit1
    mov al, 0xE0
    call wj_emit1
    mov al, 0x05
    call wj_emit1
    ; cmp dword [r14 + rax + WI_FUNCS + WF_TYPE_IDX], type_idx = 41 81 BC 06 <1280> <type_idx>
    mov eax, 0x06BC8141
    call wj_emit4
    mov eax, WI_FUNCS + WF_TYPE_IDX
    call wj_emit4
    mov eax, r10d
    call wj_emit4
    ; jne trap = 0F 85 <rel32>
    mov al, 0x0F
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4

    ; mov rax, [r14 + rax + WI_JIT_FUNCS + WJF_ENTRY_PTR] = 49 8B 84 06 <4864>
    mov eax, 0x06848B49
    call wj_emit4
    mov eax, WI_JIT_FUNCS + WJF_ENTRY_PTR
    call wj_emit4
    ; test rax, rax; jz trap = 48 85 C0 0F 84 <rel32>
    mov al, 0x48
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4

    ; call rax = FF D0
    mov al, 0xFF
    call wj_emit1
    mov al, 0xD0
    call wj_emit1

    ; Clean param_cnt * 8 off stack
    test r9d, r9d
    jz .ci_chk_trap
    mov eax, r9d
    shl eax, 3
    call wj_emit_add_rsp
.ci_chk_trap:
    mov al, 0x85
    call wj_emit1
    mov al, 0xD2
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4

    test r11d, r11d
    jz .ci_sp
    mov al, 0x50
    call wj_emit1
.ci_sp:
    dec dword [rbx + WC_SP_DEPTH]
    sub [rbx + WC_SP_DEPTH], r9d
    add [rbx + WC_SP_DEPTH], r11d
    jmp .bc_loop

; ---- drop / select ----
.op_drop:
    lea rsi, [rel wj_drop]
    mov ecx, 4
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_select:
    lea rsi, [rel wj_select]
    mov ecx, 10
    call wj_emit_bytes
    sub dword [rbx + WC_SP_DEPTH], 2
    jmp .bc_loop

; ---- Locals & Globals ----
.op_local_get:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [rbx + WC_FN_TOTAL_LOC]
    jae .fail
    call wj_emit_local_get
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_local_set:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [rbx + WC_FN_TOTAL_LOC]
    jae .fail
    call wj_emit_local_set
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_local_tee:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [rbx + WC_FN_TOTAL_LOC]
    jae .fail
    call wj_emit_local_tee
    jmp .bc_loop

.op_global_get:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [r14 + WI_GLOBAL_CNT]
    jae .fail
    shl eax, 4
    add eax, WI_GLOBALS
    push rax
    ; mov rax, [r14 + disp32] = 49 8B 86 <disp32>
    mov al, 0x49
    call wj_emit1
    mov al, 0x8B
    call wj_emit1
    mov al, 0x86
    call wj_emit1
    pop rax
    call wj_emit4
    mov al, 0x50                ; push rax
    call wj_emit1
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_global_set:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [r14 + WI_GLOBAL_CNT]
    jae .fail
    shl eax, 4
    add eax, WI_GLOBALS
    push rax
    mov al, 0x58                ; pop rax
    call wj_emit1
    ; mov [r14 + disp32], rax = 49 89 86 <disp32>
    mov al, 0x49
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0x86
    call wj_emit1
    pop rax
    call wj_emit4
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- Memory Loads (Bounds-Checked!) ----
.parse_memarg:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32            ; align
    test rdx, rdx
    jz .fail
    mov rdi, rdx
    mov rsi, r13
    call wj_read_u32            ; offset -> eax
    test rdx, rdx
    jz .fail
    mov r12, rdx
    ret

.op_i32_load:
    call .parse_memarg
    push rax
    ; mov eax, [rsp] = 8B 04 24
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    pop rax
    mov ecx, 4
    call wj_emit_mem_bounds
    ; mov eax, [r12 + rax] = 41 8B 04 04
    mov eax, 0x04048B41
    call wj_emit4
    mov eax, 0x24048948         ; mov [rsp], rax
    call wj_emit4
    jmp .bc_loop

.op_i64_load:
    call .parse_memarg
    push rax
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    pop rax
    mov ecx, 8
    call wj_emit_mem_bounds
    ; mov rax, [r12 + rax] = 49 8B 04 04
    mov eax, 0x04048B49
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
    jmp .bc_loop

.op_i32_load8_u:
    call .parse_memarg
    push rax
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    pop rax
    mov ecx, 1
    call wj_emit_mem_bounds
    ; movzx eax, byte [r12 + rax] = 41 0F B6 04 04
    mov eax, 0x04B60F41
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    jmp .bc_loop

.op_i32_load8_s:
    call .parse_memarg
    push rax
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    pop rax
    mov ecx, 1
    call wj_emit_mem_bounds
    ; movsx eax, byte [r12 + rax] = 41 0F BE 04 04
    mov eax, 0x04BE0F41
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    jmp .bc_loop

.op_i32_load16_u:
    call .parse_memarg
    push rax
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    pop rax
    mov ecx, 2
    call wj_emit_mem_bounds
    ; movzx eax, word [r12 + rax] = 41 0F B7 04 04
    mov eax, 0x04B70F41
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    jmp .bc_loop

.op_i32_load16_s:
    call .parse_memarg
    push rax
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    pop rax
    mov ecx, 2
    call wj_emit_mem_bounds
    ; movsx eax, word [r12 + rax] = 41 0F BF 04 04
    mov eax, 0x04BF0F41
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    jmp .bc_loop

.op_i64_load8_s:
    call .parse_memarg
    push rax
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    pop rax
    mov ecx, 1
    call wj_emit_mem_bounds
    ; movsx rax, byte [r12 + rax] = 49 0F BE 04 04
    mov eax, 0x04BE0F49
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    jmp .bc_loop

.op_i64_load16_s:
    call .parse_memarg
    push rax
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    pop rax
    mov ecx, 2
    call wj_emit_mem_bounds
    ; movsx rax, word [r12 + rax] = 49 0F BF 04 04
    mov eax, 0x04BF0F49
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    jmp .bc_loop

.op_i64_load32_s:
    call .parse_memarg
    push rax
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    pop rax
    mov ecx, 4
    call wj_emit_mem_bounds
    ; movsxd rax, dword [r12 + rax] = 49 63 04 04
    mov eax, 0x04046349
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
    jmp .bc_loop

; ---- Memory Stores (Bounds-Checked!) ----
.emit_store_head:
    ; pop rdx (val); pop rax (addr); mov eax, eax (zero-ext u32)
    mov eax, 0xC089585A         ; 5A 58 89 C0
    call wj_emit4
    sub dword [rbx + WC_SP_DEPTH], 2
    ret

.op_i32_store:
    call .parse_memarg
    push rax
    call .emit_store_head
    pop rax
    mov ecx, 4
    call wj_emit_mem_bounds
    ; mov [r12 + rax], edx = 41 89 14 04
    mov eax, 0x04148941
    call wj_emit4
    jmp .bc_loop

.op_i64_store:
    call .parse_memarg
    push rax
    call .emit_store_head
    pop rax
    mov ecx, 8
    call wj_emit_mem_bounds
    ; mov [r12 + rax], rdx = 49 89 14 04
    mov eax, 0x04148949
    call wj_emit4
    jmp .bc_loop

.op_i32_store8:
    call .parse_memarg
    push rax
    call .emit_store_head
    pop rax
    mov ecx, 1
    call wj_emit_mem_bounds
    ; mov [r12 + rax], dl = 41 88 14 04
    mov eax, 0x04148841
    call wj_emit4
    jmp .bc_loop

.op_i32_store16:
    call .parse_memarg
    push rax
    call .emit_store_head
    pop rax
    mov ecx, 2
    call wj_emit_mem_bounds
    ; mov [r12 + rax], dx = 66 41 89 14 04
    mov al, 0x66
    call wj_emit1
    mov eax, 0x04148941
    call wj_emit4
    jmp .bc_loop

; ---- memory.size (0x3F) & memory.grow (0x40) ----
.op_mem_size:
    cmp r12, r13
    jae .fail
    inc r12                     ; skip memidx 0x00
    ; mov eax, [r14 + WI_MEM_PAGES]; push rax = 41 8B 46 30 50
    mov eax, 0x30468B41
    call wj_emit4
    mov al, 0x50
    call wj_emit1
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_mem_grow:
    cmp r12, r13
    jae .fail
    inc r12                     ; skip memidx 0x00
    ; mov ecx, [rsp] = 8B 0C 24
    mov al, 0x8B
    call wj_emit1
    mov al, 0x0C
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    ; mov eax, [r14 + WI_MEM_PAGES] = 41 8B 46 30
    mov eax, 0x30468B41
    call wj_emit4
    ; lea rdx, [rax + rcx] = 48 8D 14 08
    mov eax, 0x08148D48
    call wj_emit4
    ; mov r8d, [r14 + WI_MEM_MAX_PAGES] = 45 8B 46 34
    mov eax, 0x34468B45
    call wj_emit4
    ; cmp rdx, r8; ja +21 = 4C 39 C2 77 15
    mov eax, 0x77C2394C
    call wj_emit4
    mov al, 0x15
    call wj_emit1
    ; mov [r14 + WI_MEM_PAGES], edx (4B) = 41 89 56 30
    mov eax, 0x30568941
    call wj_emit4
    ; shl rdx, 16 (4B) = 48 C1 E2 10
    mov eax, 0x10E2C148
    call wj_emit4
    ; mov [r14 + WI_MEM_LEN], rdx (4B) = 49 89 56 20
    mov eax, 0x20568949
    call wj_emit4
    ; mov r13, rdx (3B) = 49 89 D5
    mov al, 0x49
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xD5
    call wj_emit1
    ; mov [rsp], rax (4B) = 48 89 04 24
    mov eax, 0x24048948
    call wj_emit4
    ; jmp +8 (2B) = EB 08
    mov al, 0xEB
    call wj_emit1
    mov al, 0x08
    call wj_emit1
    ; mov qword [rsp], -1 (8B) = 48 C7 04 24 FF FF FF FF
    mov eax, 0x2404C748
    call wj_emit4
    mov eax, 0xFFFFFFFF
    call wj_emit4
    jmp .bc_loop

; ---- Constants ----
.op_i32_const:
    mov rdi, r12
    mov rsi, r13
    call wj_read_i32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    test eax, eax
    jz .c_zero
    push rax
    mov al, 0xB8                ; mov eax, imm32 (zero-extends to rax)
    call wj_emit1
    pop rax
    call wj_emit4
    mov al, 0x50                ; push rax
    call wj_emit1
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.c_zero:
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov al, 0x50
    call wj_emit1
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i64_const:
    mov rdi, r12
    mov rsi, r13
    call wj_read_i64
    test rdx, rdx
    jz .fail
    mov r12, rdx
.emit_push_imm64:
    test rax, rax
    jz .c_zero
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0xB8                ; movabs rax, imm64
    call wj_emit1
    pop rax
    call wj_emit8
    mov al, 0x50                ; push rax
    call wj_emit1
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_f32_const:
    lea rcx, [r12 + 4]
    cmp rcx, r13
    ja .fail
    mov eax, [r12]
    mov r12, rcx
    push rax
    mov al, 0xB8
    call wj_emit1
    pop rax
    call wj_emit4
    mov al, 0x50
    call wj_emit1
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_f64_const:
    lea rcx, [r12 + 8]
    cmp rcx, r13
    ja .fail
    mov rax, [r12]
    mov r12, rcx
    jmp .emit_push_imm64

; ---- Comparisons ----
.op_i32_eqz:
    lea rsi, [rel wj_i32_eqz]
    mov ecx, 13
    call wj_emit_bytes
    jmp .bc_loop

.op_i32_cmp_range:
    ; Map 0x46..0x4F -> setcc byte
    sub eax, 0x46
    lea rcx, [rel .cmp_cc_tbl]
    mov al, [rcx + rax]
    call wj_emit_i32_cmp
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i64_eqz:
    lea rsi, [rel wj_i64_eqz]
    mov ecx, 14
    call wj_emit_bytes
    jmp .bc_loop

.op_i64_cmp_range:
    sub eax, 0x51
    lea rcx, [rel .cmp_cc_tbl]
    mov al, [rcx + rax]
    call wj_emit_i64_cmp
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.cmp_cc_tbl:
    db 0x94, 0x95, 0x9C, 0x92, 0x9F, 0x97, 0x9E, 0x96, 0x9D, 0x93

.op_f32_eq:
    lea rsi, [rel wj_f32_eq]
    mov ecx, 29
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_ne:
    lea rsi, [rel wj_f32_ne]
    mov ecx, 29
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_lt:
    lea rsi, [rel wj_f32_lt]
    mov ecx, 24
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_gt:
    lea rsi, [rel wj_f32_gt]
    mov ecx, 24
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_le:
    lea rsi, [rel wj_f32_le]
    mov ecx, 24
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_ge:
    lea rsi, [rel wj_f32_ge]
    mov ecx, 24
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_f64_eq:
    lea rsi, [rel wj_f64_eq]
    mov ecx, 30
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_ne:
    lea rsi, [rel wj_f64_ne]
    mov ecx, 30
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_lt:
    lea rsi, [rel wj_f64_lt]
    mov ecx, 25
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_gt:
    lea rsi, [rel wj_f64_gt]
    mov ecx, 25
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_le:
    lea rsi, [rel wj_f64_le]
    mov ecx, 25
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_ge:
    lea rsi, [rel wj_f64_ge]
    mov ecx, 25
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- i32 Arithmetic ----
.op_i32_add:
    lea rsi, [rel wj_i32_add]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_sub:
    lea rsi, [rel wj_i32_sub]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_mul:
    lea rsi, [rel wj_i32_mul]
    mov ecx, 11
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_and:
    lea rsi, [rel wj_i32_and]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_or:
    lea rsi, [rel wj_i32_or]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_xor:
    lea rsi, [rel wj_i32_xor]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_shl:
    lea rsi, [rel wj_i32_shl]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_shr_s:
    lea rsi, [rel wj_i32_shr_s]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_shr_u:
    lea rsi, [rel wj_i32_shr_u]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_rotl:
    lea rsi, [rel wj_i32_rotl]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_rotr:
    lea rsi, [rel wj_i32_rotr]
    mov ecx, 10
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i32_div_s:
    ; pop rcx; mov eax, [rsp]; test ecx, ecx; jz trap;
    ; cmp eax, 0x80000000; jne +9; cmp ecx, -1; je trap;
    ; cdq; idiv ecx; mov [rsp], rax
    mov eax, 0x24048B59         ; 59 8B 04 24
    call wj_emit4
    mov al, 0x85
    call wj_emit1
    mov al, 0xC9                ; test ecx, ecx
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84                ; jz trap
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    ; cmp eax, 0x80000000 = 3D 00 00 00 80
    mov al, 0x3D
    call wj_emit1
    mov eax, 0x80000000
    call wj_emit4
    ; jne +9 (3 + 6 bytes) = 75 09
    mov al, 0x75
    call wj_emit1
    mov al, 0x09
    call wj_emit1
    ; cmp ecx, -1 = 83 F9 FF
    mov al, 0x83
    call wj_emit1
    mov al, 0xF9
    call wj_emit1
    mov al, 0xFF
    call wj_emit1
    ; je trap = 0F 84 <rel32>
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    ; cdq; idiv ecx; mov [rsp], rax = 99 F7 F9 48 89 04 24
    mov al, 0x99
    call wj_emit1
    mov al, 0xF7
    call wj_emit1
    mov al, 0xF9
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i32_div_u:
    mov eax, 0x24048B59
    call wj_emit4
    mov al, 0x85
    call wj_emit1
    mov al, 0xC9
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    ; xor edx, edx; div ecx; mov [rsp], rax = 31 D2 F7 F1 48 89 04 24
    mov eax, 0xF1F7D231
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i32_rem_s:
    mov eax, 0x24048B59
    call wj_emit4
    mov al, 0x85
    call wj_emit1
    mov al, 0xC9
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    ; cmp eax, 0x80000000; jne +9; cmp ecx, -1; jne +4; xor eax, eax; jmp +5; cdq; idiv ecx; mov eax, edx
    mov al, 0x3D
    call wj_emit1
    mov eax, 0x80000000
    call wj_emit4
    mov al, 0x75
    call wj_emit1
    mov al, 0x09                ; skip 3(cmp)+2(jne)+2(xor)+2(jmp) = 9
    call wj_emit1
    mov al, 0x83
    call wj_emit1
    mov al, 0xF9
    call wj_emit1
    mov al, 0xFF
    call wj_emit1
    mov al, 0x75
    call wj_emit1
    mov al, 0x04                ; skip 2(xor)+2(jmp) = 4
    call wj_emit1
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov al, 0xEB
    call wj_emit1
    mov al, 0x05                ; skip 1(cdq)+2(idiv)+2(mov eax,edx) = 5
    call wj_emit1
    mov al, 0x99
    call wj_emit1
    mov al, 0xF7
    call wj_emit1
    mov al, 0xF9
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xD0                ; mov eax, edx
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i32_rem_u:
    mov eax, 0x24048B59
    call wj_emit4
    mov al, 0x85
    call wj_emit1
    mov al, 0xC9
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    mov eax, 0xF1F7D231         ; xor edx, edx; div ecx
    call wj_emit4
    mov al, 0x89
    call wj_emit1
    mov al, 0xD0                ; mov eax, edx
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- i64 Arithmetic ----
.op_i64_add:
    lea rsi, [rel wj_i64_add]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_sub:
    lea rsi, [rel wj_i64_sub]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_mul:
    lea rsi, [rel wj_i64_mul]
    mov ecx, 13
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_and:
    lea rsi, [rel wj_i64_and]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_or:
    lea rsi, [rel wj_i64_or]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_xor:
    lea rsi, [rel wj_i64_xor]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_shl:
    lea rsi, [rel wj_i64_shl]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_shr_s:
    lea rsi, [rel wj_i64_shr_s]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_shr_u:
    lea rsi, [rel wj_i64_shr_u]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_rotl:
    lea rsi, [rel wj_i64_rotl]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_rotr:
    lea rsi, [rel wj_i64_rotr]
    mov ecx, 5
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- f32 Arithmetic ----
.op_f32_abs:
    lea rsi, [rel wj_f32_abs]
    mov ecx, 14
    call wj_emit_bytes
    jmp .bc_loop
.op_f32_neg:
    lea rsi, [rel wj_f32_neg]
    mov ecx, 14
    call wj_emit_bytes
    jmp .bc_loop
.op_f32_sqrt:
    lea rsi, [rel wj_f32_sqrt]
    mov ecx, 10
    call wj_emit_bytes
    jmp .bc_loop
.op_f32_add:
    mov al, 0x58
    call wj_emit_f32_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_sub:
    mov al, 0x5C
    call wj_emit_f32_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_mul:
    mov al, 0x59
    call wj_emit_f32_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_div:
    mov al, 0x5E
    call wj_emit_f32_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_min:
    mov al, 0x5D
    call wj_emit_f32_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_max:
    mov al, 0x5F
    call wj_emit_f32_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_copysign:
    lea rsi, [rel wj_f32_copysign]
    mov ecx, 21
    call wj_emit_bytes
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- f64 Arithmetic & Conversions ----
.op_f64_abs:
    lea rsi, [rel wj_f64_abs]
    mov ecx, 14
    call wj_emit_bytes
    jmp .bc_loop
.op_f64_neg:
    lea rsi, [rel wj_f64_neg]
    mov ecx, 14
    call wj_emit_bytes
    jmp .bc_loop
.op_f64_sqrt:
    lea rsi, [rel wj_f64_sqrt]
    mov ecx, 10
    call wj_emit_bytes
    jmp .bc_loop
.op_f64_add:
    mov al, 0x58
    call wj_emit_f64_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_sub:
    mov al, 0x5C
    call wj_emit_f64_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_mul:
    mov al, 0x59
    call wj_emit_f64_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_div:
    mov al, 0x5E
    call wj_emit_f64_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_min:
    mov al, 0x5D
    call wj_emit_f64_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_max:
    mov al, 0x5F
    call wj_emit_f64_bin
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_wrap32:
    lea rsi, [rel wj_wrap32]
    mov ecx, 7
    call wj_emit_bytes
    jmp .bc_loop
.op_sext32:
    lea rsi, [rel wj_sext32]
    mov ecx, 8
    call wj_emit_bytes
    jmp .bc_loop
.op_trunc_f32_s32:
    lea rsi, [rel wj_trunc_f32_s32]
    mov ecx, 9
    call wj_emit_bytes
    jmp .bc_loop
.op_trunc_f32_u32:
    lea rsi, [rel wj_trunc_f32_u32]
    mov ecx, 12
    call wj_emit_bytes
    jmp .bc_loop
.op_trunc_f32_s64:
    lea rsi, [rel wj_trunc_f32_s64]
    mov ecx, 10
    call wj_emit_bytes
    jmp .bc_loop
.op_trunc_s32:
    lea rsi, [rel wj_trunc_s32]
    mov ecx, 9
    call wj_emit_bytes
    jmp .bc_loop
.op_trunc_u32:
    lea rsi, [rel wj_trunc_u32]
    mov ecx, 12
    call wj_emit_bytes
    jmp .bc_loop
.op_trunc_s64:
    lea rsi, [rel wj_trunc_s64]
    mov ecx, 10
    call wj_emit_bytes
    jmp .bc_loop
.op_cvtsi32_f32:
    lea rsi, [rel wj_cvtsi32_f32]
    mov ecx, 10
    call wj_emit_bytes
    jmp .bc_loop
.op_cvtu32_f32:
    lea rsi, [rel wj_cvtu32_f32]
    mov ecx, 13
    call wj_emit_bytes
    jmp .bc_loop
.op_cvtsi64_f32:
    lea rsi, [rel wj_cvtsi64_f32]
    mov ecx, 11
    call wj_emit_bytes
    jmp .bc_loop
.op_demote_f64:
    lea rsi, [rel wj_demote_f64]
    mov ecx, 10
    call wj_emit_bytes
    jmp .bc_loop
.op_promote_f32:
    lea rsi, [rel wj_promote_f32]
    mov ecx, 10
    call wj_emit_bytes
    jmp .bc_loop
.op_i32_ext8_s:
    lea rsi, [rel wj_i32_ext8_s]
    mov ecx, 8
    call wj_emit_bytes
    jmp .bc_loop
.op_i32_ext16_s:
    lea rsi, [rel wj_i32_ext16_s]
    mov ecx, 8
    call wj_emit_bytes
    jmp .bc_loop
.op_i64_ext8_s:
    lea rsi, [rel wj_i64_ext8_s]
    mov ecx, 9
    call wj_emit_bytes
    jmp .bc_loop
.op_i64_ext16_s:
    lea rsi, [rel wj_i64_ext16_s]
    mov ecx, 9
    call wj_emit_bytes
    jmp .bc_loop
.op_cvtsi32_f64:
    lea rsi, [rel wj_cvtsi32_f64]
    mov ecx, 10
    call wj_emit_bytes
    jmp .bc_loop
.op_cvtu32_f64:
    lea rsi, [rel wj_cvtu32_f64]
    mov ecx, 13
    call wj_emit_bytes
    jmp .bc_loop
.op_cvtsi64_f64:
    lea rsi, [rel wj_cvtsi64_f64]
    mov ecx, 11
    call wj_emit_bytes
    jmp .bc_loop

; --------------------------------------------------------------------
; Function Epilogue & Trap Epilogue
; --------------------------------------------------------------------
.fn_done:
    cmp dword [rbx + WC_ERR], 0
    jne .fail
    ; Fallthrough return value
    cmp dword [rbx + WC_UNREACH], 0
    jne .emit_epilogue
    cmp dword [rbx + WC_FN_RES_ARITY], 0
    je .ft_void
    mov al, 0x58                ; pop rax
    call wj_emit1
    jmp .ft_ok
.ft_void:
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
.ft_ok:
    mov al, 0x31
    call wj_emit1
    mov al, 0xD2                ; xor edx, edx (trap = 0)
    call wj_emit1

.emit_epilogue:
    mov r10d, [rbx + WC_LEN]    ; epilogue offset
    ; Patch all explicit `return` jumps to here
    xor r11d, r11d
.pr_l:
    cmp r11d, [rbx + WC_RET_CNT]
    jae .pr_done
    mov eax, [rbx + WC_RET_ARR + r11 * 4]
    mov edx, r10d
    call wj_patch32
    inc r11d
    jmp .pr_l
.pr_done:
    ; mov rsp, rbp; pop rbp; ret = 48 89 EC 5D C3
    mov eax, 0x5DEC8948
    call wj_emit4
    mov al, 0xC3
    call wj_emit1

    ; Emit trap epilogue if any trap patches exist
    cmp dword [rbx + WC_TRAP_CNT], 0
    je .fin_ok
    mov r10d, [rbx + WC_LEN]
    xor r11d, r11d
.pt_l:
    cmp r11d, [rbx + WC_TRAP_CNT]
    jae .pt_done
    mov eax, [rbx + WC_TRAP_ARR + r11 * 4]
    mov edx, r10d
    call wj_patch32
    inc r11d
    jmp .pt_l
.pt_done:
    ; mov edx, 1; xor eax, eax; mov rsp, rbp; pop rbp; ret
    mov al, 0xBA
    call wj_emit1
    mov eax, 1
    call wj_emit4
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov eax, 0x5DEC8948
    call wj_emit4
    mov al, 0xC3
    call wj_emit1

.fin_ok:
    cmp dword [rbx + WC_ERR], 0
    jne .fail
    ; Record WJF entry in WasmInstance
    mov eax, [rbx + WC_FN_IDX]
    shl eax, 5
    lea rdx, [r14 + WI_JIT_FUNCS + rax]
    mov rcx, [rbx + WC_CODE]
    mov r8d, [rbx + WC_FN_START_OFF]
    lea r9, [rcx + r8]
    mov [rdx + WJF_ENTRY_PTR], r9
    mov eax, [rbx + WC_LEN]
    sub eax, r8d
    mov [rdx + WJF_CODE_SIZE], eax
    mov dword [rdx + WJF_FLAGS], 1
    mov eax, 1
    jmp .ret

.fail:
    ; Roll back code cursor and call patches for this function
    mov eax, [rbx + WC_FN_START_OFF]
    mov [rbx + WC_LEN], eax
    mov eax, [rbx + WC_FN_CALL_START]
    mov [rbx + WC_CALL_CNT], eax
    xor eax, eax
.ret:
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; wasm_jit_compile_module(rdi=wasm_mod_ptr) -> rax = num_compiled
; Strict W^X: maps RW -> emits x86-64+SSE2 -> patches calls -> mprotect RX.
; Registers every compiled exported function with DevTools via js_jit_register_wasm.
; ============================================================================
wasm_jit_compile_module:
    test rdi, rdi
    jz .ret0
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, WC_SIZE

    mov r14, rdi                ; WasmInstance*
    mov rbx, rsp                ; CompilerCtx*

    ; Free any prior JIT code on this module
    cmp qword [r14 + WI_JIT_CODE_PTR], 0
    je .alloc_buf
    mov rdi, r14
    call wasm_jit_free_module

.alloc_buf:
    ; Step 1: Allocate 64 KB strictly PROT_READ | PROT_WRITE (NEVER W+X!)
    xor edi, edi
    mov esi, WJIT_BUF_CAP
    mov edx, PROT_RW
    mov ecx, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .fail_early

    mov r15, rax                ; RW code buffer
    mov [r14 + WI_JIT_CODE_PTR], r15
    mov qword [r14 + WI_JIT_CODE_CAP], WJIT_BUF_CAP
    lea rdi, [r14 + WI_JIT_FUNCS]
    mov esi, WASM_MAX_FUNCS * WJF_SIZE
    call mem_zero

    mov [rbx + WC_MOD], r14
    mov [rbx + WC_CODE], r15
    mov dword [rbx + WC_LEN], 0
    mov dword [rbx + WC_CALL_CNT], 0

    ; Step 2: Compile every function 0 .. WI_FUNC_CNT - 1
    xor r12d, r12d
.fn_loop:
    cmp r12d, [r14 + WI_FUNC_CNT]
    jae .resolve_calls
    mov edi, r12d
    call wj_compile_func
    inc r12d
    jmp .fn_loop

    ; Step 3: Resolve internal `call rel32` patches.
    ; If a caller called an uncompiled callee, invalidate the caller cleanly.
.resolve_calls:
    xor r12d, r12d
.rc_loop:
    cmp r12d, [rbx + WC_CALL_CNT]
    jae .count_compiled
    mov eax, [rbx + WC_CALLS + r12 * 8 + WCP_CALLEE_IDX]
    shl eax, 5
    mov rdx, [r14 + WI_JIT_FUNCS + rax + WJF_ENTRY_PTR]
    test rdx, rdx
    jz .rc_invalidate
    ; target_off = callee_entry_ptr - code_base
    sub rdx, r15
    mov eax, [rbx + WC_CALLS + r12 * 8 + WCP_PATCH_OFF]
    call wj_patch32
    jmp .rc_next
.rc_invalidate:
    mov eax, [rbx + WC_FN_CALLER + r12 * 4]
    shl eax, 5
    mov qword [r14 + WI_JIT_FUNCS + rax + WJF_ENTRY_PTR], 0
    mov dword [r14 + WI_JIT_FUNCS + rax + WJF_FLAGS], 0
.rc_next:
    inc r12d
    jmp .rc_loop

.count_compiled:
    xor r13d, r13d              ; compiled count
    xor r12d, r12d
.cc_loop:
    cmp r12d, [r14 + WI_FUNC_CNT]
    jae .flip_rx
    mov eax, r12d
    shl eax, 5
    cmp qword [r14 + WI_JIT_FUNCS + rax + WJF_ENTRY_PTR], 0
    je .cc_next
    inc r13d
.cc_next:
    inc r12d
    jmp .cc_loop

.flip_rx:
    test r13d, r13d
    jz .none_compiled

    ; Step 4: Strict W^X flip to PROT_READ | PROT_EXEC!
    mov rdi, r15
    mov rsi, WJIT_BUF_CAP
    mov edx, PROT_RX
    call sys_mprotect
    test rax, rax
    js .none_compiled

    mov eax, [rbx + WC_LEN]
    mov [r14 + WI_JIT_CODE_LEN], eax
    mov [r14 + WI_JIT_COMPILED], r13d

    ; Update global stats
    mov eax, r13d
    add [rel g_wasm_jit_compiled_cnt], rax
    mov eax, [rbx + WC_LEN]
    add [rel g_wasm_jit_total_bytes], rax

    ; Step 5: Register every compiled exported function with DevTools F12 JIT tab
    xor r12d, r12d
.reg_exp:
    cmp r12d, [r14 + WI_EXPORT_CNT]
    jae .done_ok
    mov eax, r12d
    shl eax, 5
    lea r10, [r14 + WI_EXPORTS + rax]
    cmp dword [r10 + WE_KIND], 0
    jne .reg_next
    mov ecx, [r10 + WE_IDX]
    cmp ecx, [r14 + WI_FUNC_CNT]
    jae .reg_next
    shl ecx, 5
    lea r11, [r14 + WI_JIT_FUNCS + rcx]
    cmp qword [r11 + WJF_ENTRY_PTR], 0
    je .reg_next

    mov rdi, [r10 + WE_NAME_PTR]
    mov esi, [r10 + WE_NAME_LEN]
    mov rdx, [r11 + WJF_ENTRY_PTR]
    mov ecx, [r11 + WJF_CODE_SIZE]
    lea r8, [r11 + WJF_CALL_COUNT]
    lea r9, [r11 + WJF_LAST_US]
    call js_jit_register_wasm
.reg_next:
    inc r12d
    jmp .reg_exp

.done_ok:
    mov eax, r13d
    jmp .epilogue

.none_compiled:
    mov rdi, r14
    call wasm_jit_free_module
.fail_early:
    xor eax, eax
.epilogue:
    add rsp, WC_SIZE
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.ret0:
    xor eax, eax
    ret

; ============================================================================
; wasm_jit_call(rdi=wasm_mod_ptr, esi=func_idx, rdx=args_qword_ptr,
;               ecx=argc, r8=ret_out_ptr) -> rax (1=ran via JIT, 0=fallback)
; 100% thread-safe and re-entrant: uses calling thread's native stack only!
; ============================================================================
wasm_jit_call:
    cmp dword [rel g_wasm_jit_enabled], 0
    je .fallback_fast
    test rdi, rdi
    jz .fallback_fast
    cmp esi, [rdi + WI_FUNC_CNT]
    jae .fallback_fast

    mov eax, esi
    shl eax, 5
    lea r9, [rdi + WI_JIT_FUNCS + rax]
    mov r10, [r9 + WJF_ENTRY_PTR]
    test r10, r10
    jz .fallback_fast

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack locals saved below callee-saved regs:
    ;   [rbp-48]=wjf_ptr, [rbp-56]=ret_out_ptr, [rbp-64]=func_idx, [rbp-72]=t0_us,
    ;   [rbp-80]=args_ptr, [rbp-88]=argc, [rbp-96]=entry_ptr
    sub rsp, 56
    mov [rbp - 48], r9
    mov [rbp - 56], r8
    mov [rbp - 64], rsi
    mov [rbp - 80], rdx
    mov [rbp - 88], rcx
    mov [rbp - 96], r10

    mov r14, rdi                ; WasmInstance*
    call sys_now_us
    mov [rbp - 72], rax         ; t0_us

    ; Save rsp in rbx before pushing WASM args
    mov rbx, rsp

    ; Push args[0 .. argc-1] in order 0..argc-1 (WASM stack order)
    mov rdx, [rbp - 80]
    mov rcx, [rbp - 88]
    xor eax, eax
.push_args:
    cmp eax, ecx
    jae .invoke
    push qword [rdx + rax * 8]
    inc eax
    jmp .push_args

.invoke:
    ; Setup fixed native JIT registers
    mov r12, [r14 + WI_MEM_PTR]
    mov r13, [r14 + WI_MEM_LEN]
    ; r14 = WasmInstance*
    mov rax, [rbp - 96]
    call rax

    ; Restore stack cleanly
    mov rsp, rbx
    mov r12, rax                ; raw 64-bit return value
    mov r13d, edx               ; trap flag (0=ok, 1=trapped)

    call sys_now_us
    sub rax, [rbp - 72]         ; elapsed_us
    mov r9, [rbp - 48]          ; WJF*
    lock inc qword [r9 + WJF_CALL_COUNT]
    mov [r9 + WJF_LAST_US], rax
    mov [rel g_wasm_jit_last_us], rax

    ; If JIT trapped (OOB or div-by-zero), let interpreter handle trap cleanly
    test r13d, r13d
    jnz .fallback

    ; Write return value (sign-extending i32 to match wasm_call_export ABI)
    mov r8, [rbp - 56]
    test r8, r8
    jz .ret_ok
    mov rax, [rbp - 64]         ; func_idx
    shl eax, 5
    mov ecx, [r14 + WI_FUNCS + rax + WF_TYPE_IDX]
    shl ecx, 5
    lea r10, [r14 + WI_TYPES + rcx]
    cmp dword [r10 + WT_RES_CNT], 0
    je .ret_zero
    cmp byte [r10 + WT_RESULTS], 0x7F
    jne .store_raw
    movsxd r12, r12d
.store_raw:
    mov [r8], r12
    jmp .ret_ok
.ret_zero:
    mov qword [r8], 0
.ret_ok:
    mov eax, 1
    jmp .done

.fallback:
    xor eax, eax
.done:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.fallback_fast:
    xor eax, eax
    ret

; ============================================================================
; Multi-Threaded Scanline Helper (Safe with threads_parallel_for + WASM JIT)
; wasm_jit_parallel_rows(rdi=wasm_mod_ptr, esi=func_idx, edx=y_start, ecx=y_end,
;                        r8=extra_args_ptr, r9d=extra_argc)
; Invokes func_idx(stripe_y0, stripe_y1, extra_args[0..extra_argc-1]) across
; clone+futex worker threads simultaneously!
; ============================================================================
%define WPR_MOD         0
%define WPR_FN_IDX      8
%define WPR_EXTRA_PTR   16
%define WPR_EXTRA_CNT   24
%define WPR_SIZE        32

wasm_jit_parallel_rows:
    push rbp
    mov rbp, rsp
    sub rsp, WPR_SIZE
    mov [rsp + WPR_MOD], rdi
    mov [rsp + WPR_FN_IDX], esi
    mov [rsp + WPR_EXTRA_PTR], r8
    mov [rsp + WPR_EXTRA_CNT], r9d

    mov edi, edx                ; y_start
    mov esi, ecx                ; y_end
    lea rdx, [rel .row_worker]
    mov rcx, rsp                ; user_ctx
    call threads_parallel_for

    add rsp, WPR_SIZE
    pop rbp
    ret

; .row_worker(edi=y0, esi=y1, rdx=WPR*)
.row_worker:
    push rbx
    sub rsp, 80                 ; args[8] (64B) + ret_out (8B) + pad (8B)
    mov rbx, rdx
    movsxd rax, edi
    mov [rsp + 0], rax
    movsxd rax, esi
    mov [rsp + 8], rax
    mov ecx, [rbx + WPR_EXTRA_CNT]
    cmp ecx, 6
    jbe .rw_cp
    mov ecx, 6
.rw_cp:
    mov r8, [rbx + WPR_EXTRA_PTR]
    xor eax, eax
.rw_l:
    cmp eax, ecx
    jae .rw_go
    mov r9, [r8 + rax * 8]
    mov [rsp + 16 + rax * 8], r9
    inc eax
    jmp .rw_l
.rw_go:
    add ecx, 2                  ; total argc = 2 + extra_argc
    mov rdi, [rbx + WPR_MOD]
    mov esi, [rbx + WPR_FN_IDX]
    mov rdx, rsp
    lea r8, [rsp + 64]
    call wasm_jit_call
    add rsp, 80
    pop rbx
    ret
