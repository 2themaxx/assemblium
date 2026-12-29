; src/js/wasm_jit.asm - Pure x86-64 WebAssembly (wasm32 + Bulk Memory + Sign-Ext + Sat-FP) W^X JIT
; Zero C, zero libc, zero external libraries.
;
; Strict W^X enforcement:
;   1. Allocate demand-paged code buffer via mmap(PROT_READ | PROT_WRITE) (NEVER W+X!)
;   2. Emit native x86-64 trampolines for imported WASI/DOOM host functions
;   3. Compile all defined wasm32 functions directly to native x86-64 + SSE2 machine code
;   4. Resolve all internal call/branch/br_table/trap patches
;   5. Flip buffer permissions via mprotect(PROT_READ | PROT_EXEC) (strict RX!)
;
; Exports:
;   wasm_jit_compile_module(rdi=wasm_mod_ptr) -> rax=num_compiled
;   wasm_jit_call(rdi=wasm_mod_ptr, esi=func_idx, rdx=args_qword_ptr, ecx=argc, r8=ret_out_ptr) -> rax
;   wasm_jit_free_module(rdi=wasm_mod_ptr)
;   wasm_jit_set_enabled(edi=flag)
;   wasm_jit_get_stats(rdi=compiled_cnt_out, rsi=total_bytes_out, rdx=last_us_out)
;   wasm_jit_parallel_rows(rdi=wasm_mod_ptr, esi=func_idx, edx=y_start, ecx=y_end, r8=extra_args_ptr, r9d=extra_argc)

%include "syscall.inc"
%include "abi.inc"

extern sys_mmap, sys_mprotect, sys_munmap, sys_now_us
extern mem_alloc_pages, mem_free_pages, mem_zero, mem_copy, mem_set
extern js_jit_register_wasm
extern threads_parallel_for
extern wasi_dispatch_import, wasm_mem_grow_helper

; ============================================================================
; WasmInstance Offsets (must match src/js/wasm.asm & src/js/wasi.asm)
; ============================================================================
%define WASM_MAX_TYPES      256
%define WASM_MAX_FUNCS      4096
%define WASM_MAX_GLOBALS    256
%define WASM_MAX_EXPORTS    256
%define WASM_MAX_IMPORTS    128
%define WASM_MAX_TABLE      2048
%define WASM_MAX_DATASEGS   64

%define WT_PARAM_CNT        0
%define WT_RES_CNT          4
%define WT_PARAMS_PTR       8
%define WT_RESULTS_PTR      16
%define WT_FIRST_RESULT     24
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

%define WDS_PTR             0
%define WDS_LEN             8
%define WDS_DROPPED         12
%define WDS_PASSIVE         16
%define WDS_SIZE            24

%define WI_MEM_PTR          24
%define WI_MEM_LEN          32
%define WI_MEM_PAGES        48
%define WI_MEM_MAX_PAGES    52
%define WI_HAS_MEM          56
%define WI_TYPE_CNT         60
%define WI_FUNC_CNT         64
%define WI_GLOBAL_CNT       68
%define WI_EXPORT_CNT       72
%define WI_JIT_CODE_PTR     104
%define WI_JIT_CODE_CAP     112
%define WI_JIT_CODE_LEN     120
%define WI_JIT_COMPILED     124
%define WI_TABLE_LEN        128
%define WI_TABLE_MAX        132
%define WI_HAS_TABLE        136
%define WI_IMPORT_FUNC_CNT  140
%define WI_DATASEG_CNT      148
%define WI_EXIT_FLAG        152
%define WI_EXIT_CODE        156

%define WI_TYPES            256
%define WI_FUNCS            8448
%define WI_GLOBALS          139520
%define WI_EXPORTS          143616
%define WI_JIT_FUNCS        151808
%define WI_IMPORTS          282880
%define WI_TABLE            286976
%define WI_DATASEGS         295168

%define WJF_ENTRY_PTR       0
%define WJF_CODE_SIZE       8
%define WJF_FLAGS           12
%define WJF_CALL_COUNT      16
%define WJF_LAST_US         24
%define WJF_SIZE            32

; Code buffer limits (16 MB demand-paged W^X RX buffer: handles DOOM + SQLite + large modules)
%define WJIT_BUF_CAP        (16 * 1024 * 1024)
%define WJIT_CODE_LIMIT     (WJIT_BUF_CAP - 65536)
%ifdef AARCH64
; arm64 code: operand stack on x28 (rsp), x20 = caller frame (rbp), x24 = locals,
; x23 = instance (r14), x21/x22 = memory base/length (r12/r13), x8 = result,
; x2 = trap flag. Every patched site is a 26-bit b or bl; a conditional branch
; is the inverted condition skipping over the b.
%define A64_EMIT            wj_emit_bytes
%define A64_B               0x14000000
%define A64_BL              0x94000000
%define A64_NOP             0xD503201F
%endif

; Compile-time Control Frame (4132 bytes, max 128 nested blocks, 1024 pending brs each)
%define WCF_KIND            0
%define WCF_RES_ARITY       4
%define WCF_ENTRY_SP        8
%define WCF_START_OFF       12
%define WCF_ELSE_PATCH      16
%define WCF_END_PATCH       20
%define WCF_HAS_ELSE        24
%define WCF_OUTER_UNREACH   28
%define WCF_BR_CNT          32
%define WCF_BR_ARR          36
%define WCF_BR_MAX          1024
%define WCF_SIZE            4136
%define WCF_MAX             512

; Call patch entry (8 bytes, max 65536 per module)
%define WCP_PATCH_OFF       0
%define WCP_CALLEE_IDX      4
%define WCP_SIZE            8
%define WCP_MAX             65536

; Trap/Return patch limits per function
%define WJIT_MAX_RET_P      2048
%define WJIT_MAX_TRAP_P     32768
%define WJIT_MAX_BRT_TMP    1024

; Heap-allocated Compiler Context (allocated via mem_alloc_pages, freed right after compile)
%define WC_MOD              0
%define WC_CODE             8
%define WC_LEN              16
%define WC_ERR              20
%define WC_SP_DEPTH         24
%define WC_CSP              28
%define WC_UNREACH          32
%define WC_FN_IDX           36
%define WC_FN_RES_ARITY     40
%define WC_FN_TOTAL_LOC     44
%define WC_FN_PARAM_CNT     48
%define WC_RET_CNT          52
%define WC_TRAP_CNT         56
%define WC_CALL_CNT         60
%define WC_FN_CALL_START    64
%define WC_FN_START_OFF     68
%define WC_RET_ARR          72                          ; 2048 * 4 = 8192        (72..8263)
%define WC_TRAP_ARR         8264                        ; 32768 * 4 = 131072     (8264..139335)
%define WC_BRT_ARR          139336                      ; 1024 * 4 = 4096        (139336..143431)
%define WC_CSTACK           143432                      ; 512 * 4136 = 2117632   (143432..2261063)
%define WC_CALLS            2261064                     ; 65536 * 8 = 524288     (2261064..2785351)
%define WC_FN_CALLER        2785352                     ; 65536 * 4 = 262144     (2785352..3047495)
%define WC_SIZE             3047424 + 4096              ; rounded up to 4096

section .data
global g_wasm_jit_enabled
g_wasm_jit_enabled:     dd 1

section .bss
align 8
g_wasm_jit_compiled_cnt: resq 1
g_wasm_jit_total_bytes:  resq 1
g_wasm_jit_last_us:      resq 1

section .rodata
align 8
wj_c_f32_i32_min:   dd 0xCF000000
wj_c_f32_i32_max:   dd 0x4F000000
wj_c_f32_u32_max:   dd 0x4F800000
wj_c_f32_i64_min:   dd 0xDF000000
wj_c_f32_i64_max:   dd 0x5F000000
wj_c_f32_u64_max:   dd 0x5F800000
wj_c_f32_zero:      dd 0x00000000
wj_c_f32_neg1:      dd 0xBF800000

align 8
wj_c_f64_i32_min:   dq 0xC1E0000000000000
wj_c_f64_i32_minm:  dq 0xC1E0000000200000
wj_c_f64_i32_max:   dq 0x41E0000000000000
wj_c_f64_u32_max:   dq 0x41F0000000000000
wj_c_f64_i64_min:   dq 0xC3E0000000000000
wj_c_f64_i64_max:   dq 0x43E0000000000000
wj_c_f64_u64_max:   dq 0x43F0000000000000
wj_c_f64_zero:      dq 0x0000000000000000
wj_c_f64_neg1:      dq 0xBFF0000000000000
wj_c_f64_2p52:      dq 0x4330000000000000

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
wj_demote_f64:  db 0xF2, 0x0F, 0x5A, 0x04, 0x24, 0xF3, 0x0F, 0x11, 0x04, 0x24
wj_promote_f32: db 0xF3, 0x0F, 0x5A, 0x04, 0x24, 0xF2, 0x0F, 0x11, 0x04, 0x24
wj_i32_ext8_s:  db 0x0F, 0xBE, 0x04, 0x24, 0x89, 0xC0, 0x48, 0x89, 0x04, 0x24
wj_i32_ext16_s: db 0x0F, 0xBF, 0x04, 0x24, 0x89, 0xC0, 0x48, 0x89, 0x04, 0x24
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
wj_wrap32:      db 0x8B, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_sext32:      db 0x48, 0x63, 0x04, 0x24, 0x48, 0x89, 0x04, 0x24
wj_select:      db 0x58, 0x5A, 0x85, 0xC0, 0x75, 0x04, 0x48, 0x89, 0x14, 0x24
wj_drop:        db 0x48, 0x83, 0xC4, 0x08

; Minimum operand stack depth required by each 1-byte wasm32 opcode (0x00..0xFF)
wj_op_min_sp:
    ; 0x00..0x0F: unreach, nop, block, loop, if(1), else, 6..A, end, br, br_if(1), br_table(1), return
    db 0,0,0,0,1,0,0,0, 0,0,0,0,0,1,1,0
    ; 0x10..0x1F: call, call_indirect(1), 12..19, drop(1), select(3), select_t(3), 1D..1F
    db 0,1,0,0,0,0,0,0, 0,0,1,3,3,0,0,0
    ; 0x20..0x2F: local.get, local.set(1), local.tee(1), global.get, global.set(1), 25..27, loads(1)
    db 0,1,1,0,1,0,0,0, 1,1,1,1,1,1,1,1
    ; 0x30..0x3F: loads(1), stores(2), memory.size(0)
    db 1,1,1,1,1,1,2,2, 2,2,2,2,2,2,2,0
    ; 0x40..0x4F: memory.grow(1), consts(0), i32.eqz(1), i32.cmp(2)
    db 1,0,0,0,0,1,2,2, 2,2,2,2,2,2,2,2
    ; 0x50..0x5F: i64.eqz(1), i64.cmp(2), f32.cmp(2)
    db 1,2,2,2,2,2,2,2, 2,2,2,2,2,2,2,2
    ; 0x60..0x6F: f32.ge(2), f64.cmp(2), i32.un(1), i32.bin(2)
    db 2,2,2,2,2,2,2,1, 1,1,2,2,2,2,2,2
    ; 0x70..0x7F: i32.bin(2), i64.un(1), i64.bin(2)
    db 2,2,2,2,2,2,2,2, 2,1,1,1,2,2,2,2
    ; 0x80..0x8F: i64.bin(2), f32.un(1)
    db 2,2,2,2,2,2,2,2, 2,2,2,1,1,1,1,1
    ; 0x90..0x9F: f32.un(1), f32.bin(2), f64.un(1)
    db 1,1,2,2,2,2,2,2, 2,1,1,1,1,1,1,1
    ; 0xA0..0xAF: f64.bin(2), conv(1)
    db 2,2,2,2,2,2,2,1, 1,1,1,1,1,1,1,1
    ; 0xB0..0xBF: conv(1)
    db 1,1,1,1,1,1,1,1, 1,1,1,1,1,1,1,1
    ; 0xC0..0xCF: sign-ext(1), C5..CF(0)
    db 1,1,1,1,1,0,0,0, 0,0,0,0,0,0,0,0
    ; 0xD0..0xFF: ref/misc/0xFC (checked per sub-op)
    times 48 db 0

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
; Runtime Helpers Invoked Directly by Native JIT Code
; All preserve rbx, rbp, r12, r13, r14, r15 (System V ABI)!
; ============================================================================

; wj_rt_import_call(rdi=inst, esi=imp_idx, rdx=args_ptr, ecx=argc) -> rax=ret_val, edx=trap_flag
wj_rt_import_call:
    push rbp
    mov rbp, rsp
    and rsp, -16                ; guarantee 16-byte stack alignment for host calls
    sub rsp, 32
    mov [rsp + 16], rdi         ; save inst
    mov qword [rsp + 0], 0      ; ret_val

    mov eax, esi
    shl eax, 5
    lea rsi, [rdi + WI_IMPORTS + rax]
    lea r8, [rsp + 0]
    call wasi_dispatch_import

    ; Refresh r12/r13 in case memory grew during host import
    mov rcx, [rsp + 16]
    mov r12, [rcx + WI_MEM_PTR]
    mov r13, [rcx + WI_MEM_LEN]

    mov rcx, [rsp + 0]          ; ret_val
    xor edx, edx                ; trap = 0
    test rax, rax
    jz .ok
    mov edx, 1                  ; unwind stack on proc_exit (WI_EXIT_FLAG=1) or trap
.ok:
    mov rax, rcx
    mov rsp, rbp
    pop rbp
    ret

; wj_rt_mem_grow(rdi=inst, esi=delta) -> rax=old_pages_or_neg1 (also updates r13!)
wj_rt_mem_grow:
    push rbp
    mov rbp, rsp
    and rsp, -16
    push rdi
    sub rsp, 8
    call wasm_mem_grow_helper
    mov rcx, [rsp + 8]
    mov r12, [rcx + WI_MEM_PTR]
    mov r13, [rcx + WI_MEM_LEN]
    mov rsp, rbp
    pop rbp
    ret

; wj_rt_mem_copy(rdi=inst, esi=dst, edx=src, ecx=n) -> eax (0=ok, 1=trap)
wj_rt_mem_copy:
    mov esi, esi
    mov edx, edx
    mov ecx, ecx
    lea r8, [rsi + rcx]
    cmp r8, [rdi + WI_MEM_LEN]
    ja .trap
    lea r8, [rdx + rcx]
    cmp r8, [rdi + WI_MEM_LEN]
    ja .trap
    test rcx, rcx
    jz .ok
    mov r8, [rdi + WI_MEM_PTR]
    lea rdi, [r8 + rsi]
    lea rsi, [r8 + rdx]
    cmp rdi, rsi
    jbe .fwd
    lea rdi, [rdi + rcx - 1]
    lea rsi, [rsi + rcx - 1]
    std
    rep movsb
    cld
    jmp .ok
.fwd:
    cld
    rep movsb
.ok:
    xor eax, eax
    ret
.trap:
    mov eax, 1
    ret

; wj_rt_mem_fill(rdi=inst, esi=dst, edx=val, ecx=n) -> eax (0=ok, 1=trap)
wj_rt_mem_fill:
    mov esi, esi
    mov ecx, ecx
    lea r8, [rsi + rcx]
    cmp r8, [rdi + WI_MEM_LEN]
    ja .trap
    test rcx, rcx
    jz .ok
    mov r8, [rdi + WI_MEM_PTR]
    lea rdi, [r8 + rsi]
    mov eax, edx
    cld
    rep stosb
.ok:
    xor eax, eax
    ret
.trap:
    mov eax, 1
    ret

; wj_rt_mem_init(rdi=inst, esi=data_idx, edx=dst, ecx=src, r8d=n) -> eax (0=ok, 1=trap)
wj_rt_mem_init:
    mov edx, edx
    mov ecx, ecx
    mov r8d, r8d
    cmp esi, [rdi + WI_DATASEG_CNT]
    jae .trap
    imul eax, esi, WDS_SIZE
    lea r9, [rdi + WI_DATASEGS + rax]
    cmp dword [r9 + WDS_DROPPED], 0
    jne .dropped
    mov eax, [r9 + WDS_LEN]
    lea r10, [rcx + r8]
    cmp r10, rax
    ja .trap
    lea r10, [rdx + r8]
    cmp r10, [rdi + WI_MEM_LEN]
    ja .trap
    test r8, r8
    jz .ok
    mov r10, [rdi + WI_MEM_PTR]
    lea rdi, [r10 + rdx]
    mov rsi, [r9 + WDS_PTR]
    add rsi, rcx
    mov rcx, r8
    cld
    rep movsb
.ok:
    xor eax, eax
    ret
.dropped:
    test r8, r8
    jnz .trap
    test rcx, rcx
    jnz .trap
    cmp rdx, [rdi + WI_MEM_LEN]
    ja .trap
    xor eax, eax
    ret
.trap:
    mov eax, 1
    ret

; wj_rt_data_drop(rdi=inst, esi=data_idx) -> eax (0=ok, 1=trap)
wj_rt_data_drop:
    cmp esi, [rdi + WI_DATASEG_CNT]
    jae .trap
    imul eax, esi, WDS_SIZE
    mov dword [rdi + WI_DATASEGS + rax + WDS_DROPPED], 1
    xor eax, eax
    ret
.trap:
    mov eax, 1
    ret

; wj_rt_check_indirect(rdi=inst, esi=elem_idx, edx=expected_type_idx) -> rax=entry_ptr (0=trap)
wj_rt_check_indirect:
    mov esi, esi
    cmp esi, [rdi + WI_TABLE_LEN]
    jae .fail
    mov eax, [rdi + WI_TABLE + rsi * 4] ; callee func_idx
    cmp eax, [rdi + WI_FUNC_CNT]
    jae .fail
    mov ecx, eax
    shl ecx, 5
    mov r8d, [rdi + WI_FUNCS + rcx + WF_TYPE_IDX]
    cmp r8d, edx
    je .type_ok
    ; Structural signature comparison
    shl r8d, 5
    lea r9, [rdi + WI_TYPES + r8]
    mov r8d, edx
    shl r8d, 5
    lea r10, [rdi + WI_TYPES + r8]
    mov r8d, [r9 + WT_PARAM_CNT]
    cmp r8d, [r10 + WT_PARAM_CNT]
    jne .fail
    mov r11d, [r9 + WT_RES_CNT]
    cmp r11d, [r10 + WT_RES_CNT]
    jne .fail
    push rcx
    mov rcx, [r9 + WT_PARAMS_PTR]
    mov rsi, [r10 + WT_PARAMS_PTR]
    xor edx, edx
.p_l:
    cmp edx, r8d
    jae .r_c
    mov al, [rcx + rdx]
    cmp al, [rsi + rdx]
    jne .fail_pop
    inc edx
    jmp .p_l
.r_c:
    mov rcx, [r9 + WT_RESULTS_PTR]
    mov rsi, [r10 + WT_RESULTS_PTR]
    xor edx, edx
.r_l:
    cmp edx, r11d
    jae .type_ok_pop
    mov al, [rcx + rdx]
    cmp al, [rsi + rdx]
    jne .fail_pop
    inc edx
    jmp .r_l
.type_ok_pop:
    pop rcx
    jmp .type_ok
.fail_pop:
    pop rcx
    jmp .fail
.type_ok:
    mov rax, [rdi + WI_JIT_FUNCS + rcx + WJF_ENTRY_PTR]
    ret
.fail:
    xor eax, eax
    ret

; Bit-count helpers (rdi=val -> rax=res)
wj_rt_i32_clz:
    test edi, edi
    jz .z32
    bsr ecx, edi
    mov eax, 31
    sub eax, ecx
    ret
.z32:
    mov eax, 32
    ret

wj_rt_i32_ctz:
    test edi, edi
    jz .z32
    bsf eax, edi
    ret
.z32:
    mov eax, 32
    ret

wj_rt_i32_popcnt:
    xor eax, eax
.l:
    test edi, edi
    jz .d
    lea ecx, [edi - 1]
    and edi, ecx
    inc eax
    jmp .l
.d:
    ret

wj_rt_i64_clz:
    test rdi, rdi
    jz .z64
    bsr rcx, rdi
    mov eax, 63
    sub eax, ecx
    ret
.z64:
    mov eax, 64
    ret

wj_rt_i64_ctz:
    test rdi, rdi
    jz .z64
    bsf rax, rdi
    ret
.z64:
    mov eax, 64
    ret

wj_rt_i64_popcnt:
    xor eax, eax
.l:
    test rdi, rdi
    jz .d
    lea rcx, [rdi - 1]
    and rdi, rcx
    inc eax
    jmp .l
.d:
    ret

; i64 div/rem helpers (rdi=a, rsi=b -> rax=res, edx=trap)
wj_rt_i64_div_s:
    test rsi, rsi
    jz .trap
    mov rax, 0x8000000000000000
    cmp rdi, rax
    jne .go
    cmp rsi, -1
    je .trap
.go:
    mov rax, rdi
    cqo
    idiv rsi
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_i64_div_u:
    test rsi, rsi
    jz .trap
    mov rax, rdi
    xor edx, edx
    div rsi
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_i64_rem_s:
    test rsi, rsi
    jz .trap
    mov rax, 0x8000000000000000
    cmp rdi, rax
    jne .go
    cmp rsi, -1
    jne .go
    xor eax, eax
    xor edx, edx
    ret
.go:
    mov rax, rdi
    cqo
    idiv rsi
    mov rax, rdx
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_i64_rem_u:
    test rsi, rsi
    jz .trap
    mov rax, rdi
    xor edx, edx
    div rsi
    mov rax, rdx
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

; f32/f64 rounding, min/max, copysign, unsigned-i64 conversions, trunc, trunc_sat helpers
wj_rt_f32_trunc:
    mov eax, edi
    mov edx, eax
    and edx, 0x7FFFFFFF
    cmp edx, 0x4B000000
    jae .done
    movd xmm0, eax
    cvttss2si ecx, xmm0
    cvtsi2ss xmm0, ecx
    movd ecx, xmm0
    and eax, 0x80000000
    or ecx, eax
    mov eax, ecx
.done:
    ret

wj_rt_f32_floor:
    mov eax, edi
    mov edx, eax
    and edx, 0x7FFFFFFF
    cmp edx, 0x4B000000
    jae .done
    movd xmm0, eax
    cvttss2si ecx, xmm0
    cvtsi2ss xmm1, ecx
    ucomiss xmm1, xmm0
    jbe .ok
    dec ecx
    cvtsi2ss xmm1, ecx
.ok:
    movd ecx, xmm1
    test ecx, 0x7FFFFFFF
    jnz .st
    and eax, 0x80000000
    or ecx, eax
.st:
    mov eax, ecx
.done:
    ret

wj_rt_f32_ceil:
    mov eax, edi
    mov edx, eax
    and edx, 0x7FFFFFFF
    cmp edx, 0x4B000000
    jae .done
    movd xmm0, eax
    cvttss2si ecx, xmm0
    cvtsi2ss xmm1, ecx
    ucomiss xmm0, xmm1
    jbe .ok
    inc ecx
    cvtsi2ss xmm1, ecx
.ok:
    movd ecx, xmm1
    test ecx, 0x7FFFFFFF
    jnz .st
    and eax, 0x80000000
    or ecx, eax
.st:
    mov eax, ecx
.done:
    ret

wj_rt_f32_nearest:
    mov eax, edi
    mov edx, eax
    and edx, 0x7FFFFFFF
    cmp edx, 0x4B000000
    jae .done
    movd xmm0, eax
    cvtss2si ecx, xmm0
    cvtsi2ss xmm1, ecx
    movd ecx, xmm1
    test ecx, 0x7FFFFFFF
    jnz .st
    and eax, 0x80000000
    or ecx, eax
.st:
    mov eax, ecx
.done:
    ret

wj_rt_f64_trunc:
    mov rax, rdi
    mov rdx, rax
    mov rcx, 0x7FFFFFFFFFFFFFFF
    and rdx, rcx
    cmp rdx, [rel wj_c_f64_2p52]
    jae .done
    movq xmm0, rax
    cvttsd2si rcx, xmm0
    cvtsi2sd xmm0, rcx
    movq rcx, xmm0
    mov rdx, 0x8000000000000000
    and rax, rdx
    or rcx, rax
    mov rax, rcx
.done:
    ret

wj_rt_f64_floor:
    mov rax, rdi
    mov rdx, rax
    mov rcx, 0x7FFFFFFFFFFFFFFF
    and rdx, rcx
    cmp rdx, [rel wj_c_f64_2p52]
    jae .done
    movq xmm0, rax
    cvttsd2si rcx, xmm0
    cvtsi2sd xmm1, rcx
    ucomisd xmm1, xmm0
    jbe .ok
    dec rcx
    cvtsi2sd xmm1, rcx
.ok:
    movq rcx, xmm1
    mov rdx, 0x7FFFFFFFFFFFFFFF
    test rcx, rdx
    jnz .st
    not rdx
    and rax, rdx
    or rcx, rax
.st:
    mov rax, rcx
.done:
    ret

wj_rt_f64_ceil:
    mov rax, rdi
    mov rdx, rax
    mov rcx, 0x7FFFFFFFFFFFFFFF
    and rdx, rcx
    cmp rdx, [rel wj_c_f64_2p52]
    jae .done
    movq xmm0, rax
    cvttsd2si rcx, xmm0
    cvtsi2sd xmm1, rcx
    ucomisd xmm0, xmm1
    jbe .ok
    inc rcx
    cvtsi2sd xmm1, rcx
.ok:
    movq rcx, xmm1
    mov rdx, 0x7FFFFFFFFFFFFFFF
    test rcx, rdx
    jnz .st
    not rdx
    and rax, rdx
    or rcx, rax
.st:
    mov rax, rcx
.done:
    ret

wj_rt_f64_nearest:
    mov rax, rdi
    mov rdx, rax
    mov rcx, 0x7FFFFFFFFFFFFFFF
    and rdx, rcx
    cmp rdx, [rel wj_c_f64_2p52]
    jae .done
    movq xmm0, rax
    cvtsd2si rcx, xmm0
    cvtsi2sd xmm1, rcx
    movq rcx, xmm1
    mov rdx, 0x7FFFFFFFFFFFFFFF
    test rcx, rdx
    jnz .st
    not rdx
    and rax, rdx
    or rcx, rax
.st:
    mov rax, rcx
.done:
    ret

wj_rt_f32_min:
    mov eax, edi
    mov edx, esi
    movd xmm0, eax
    movd xmm1, edx
    ucomiss xmm0, xmm1
    jp .nan
    jb .ret_a
    ja .ret_b
    or eax, edx
    ret
.nan:
    mov eax, 0x7FC00000
    ret
.ret_b:
    mov eax, edx
.ret_a:
    ret

wj_rt_f32_max:
    mov eax, edi
    mov edx, esi
    movd xmm0, eax
    movd xmm1, edx
    ucomiss xmm0, xmm1
    jp .nan
    ja .ret_a
    jb .ret_b
    and eax, edx
    ret
.nan:
    mov eax, 0x7FC00000
    ret
.ret_b:
    mov eax, edx
.ret_a:
    ret

wj_rt_f64_min:
    mov rax, rdi
    mov rdx, rsi
    movq xmm0, rax
    movq xmm1, rdx
    ucomisd xmm0, xmm1
    jp .nan
    jb .ret_a
    ja .ret_b
    or rax, rdx
    ret
.nan:
    mov rax, 0x7FF8000000000000
    ret
.ret_b:
    mov rax, rdx
.ret_a:
    ret

wj_rt_f64_max:
    mov rax, rdi
    mov rdx, rsi
    movq xmm0, rax
    movq xmm1, rdx
    ucomisd xmm0, xmm1
    jp .nan
    ja .ret_a
    jb .ret_b
    and rax, rdx
    ret
.nan:
    mov rax, 0x7FF8000000000000
    ret
.ret_b:
    mov rax, rdx
.ret_a:
    ret

wj_rt_f64_copysign:
    mov rax, 0x7FFFFFFFFFFFFFFF
    and rdi, rax
    not rax
    and rsi, rax
    or rdi, rsi
    mov rax, rdi
    ret

wj_rt_f32_cvt_u64:
    test rdi, rdi
    js .hi
    cvtsi2ss xmm0, rdi
    movd eax, xmm0
    ret
.hi:
    mov rdx, rdi
    shr rdi, 1
    and edx, 1
    or rdi, rdx
    cvtsi2ss xmm0, rdi
    addss xmm0, xmm0
    movd eax, xmm0
    ret

wj_rt_f64_cvt_u64:
    test rdi, rdi
    js .hi
    cvtsi2sd xmm0, rdi
    movq rax, xmm0
    ret
.hi:
    mov rdx, rdi
    shr rdi, 1
    and edx, 1
    or rdi, rdx
    cvtsi2sd xmm0, rdi
    addsd xmm0, xmm0
    movq rax, xmm0
    ret

; Trapping truncations (rdi=val -> rax=res, edx=trap)
wj_rt_trunc_f32_s32:
    movd xmm0, edi
    ucomiss xmm0, xmm0
    jp .trap
    ucomiss xmm0, [rel wj_c_f32_i32_max]
    jae .trap
    ucomiss xmm0, [rel wj_c_f32_i32_min]
    jb .trap
    cvttss2si eax, xmm0
    mov eax, eax
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_trunc_f32_u32:
    movd xmm0, edi
    ucomiss xmm0, xmm0
    jp .trap
    ucomiss xmm0, [rel wj_c_f32_neg1]
    jbe .trap
    ucomiss xmm0, [rel wj_c_f32_u32_max]
    jae .trap
    cvttss2si rax, xmm0
    mov eax, eax
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_trunc_f64_s32:
    movq xmm0, rdi
    ucomisd xmm0, xmm0
    jp .trap
    ucomisd xmm0, [rel wj_c_f64_i32_max]
    jae .trap
    ucomisd xmm0, [rel wj_c_f64_i32_minm]
    jbe .trap
    cvttsd2si eax, xmm0
    mov eax, eax
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_trunc_f64_u32:
    movq xmm0, rdi
    ucomisd xmm0, xmm0
    jp .trap
    ucomisd xmm0, [rel wj_c_f64_neg1]
    jbe .trap
    ucomisd xmm0, [rel wj_c_f64_u32_max]
    jae .trap
    cvttsd2si rax, xmm0
    mov eax, eax
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_trunc_f32_s64:
    movd xmm0, edi
    ucomiss xmm0, xmm0
    jp .trap
    ucomiss xmm0, [rel wj_c_f32_i64_max]
    jae .trap
    ucomiss xmm0, [rel wj_c_f32_i64_min]
    jb .trap
    cvttss2si rax, xmm0
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_trunc_f32_u64:
    movd xmm0, edi
    ucomiss xmm0, xmm0
    jp .trap
    ucomiss xmm0, [rel wj_c_f32_neg1]
    jbe .trap
    ucomiss xmm0, [rel wj_c_f32_u64_max]
    jae .trap
    ucomiss xmm0, [rel wj_c_f32_i64_max]
    jae .hi
    cvttss2si rax, xmm0
    xor edx, edx
    ret
.hi:
    subss xmm0, [rel wj_c_f32_i64_max]
    cvttss2si rax, xmm0
    mov rcx, 0x8000000000000000
    or rax, rcx
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_trunc_f64_s64:
    movq xmm0, rdi
    ucomisd xmm0, xmm0
    jp .trap
    ucomisd xmm0, [rel wj_c_f64_i64_max]
    jae .trap
    ucomisd xmm0, [rel wj_c_f64_i64_min]
    jb .trap
    cvttsd2si rax, xmm0
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

wj_rt_trunc_f64_u64:
    movq xmm0, rdi
    ucomisd xmm0, xmm0
    jp .trap
    ucomisd xmm0, [rel wj_c_f64_neg1]
    jbe .trap
    ucomisd xmm0, [rel wj_c_f64_u64_max]
    jae .trap
    ucomisd xmm0, [rel wj_c_f64_i64_max]
    jae .hi
    cvttsd2si rax, xmm0
    xor edx, edx
    ret
.hi:
    subsd xmm0, [rel wj_c_f64_i64_max]
    cvttsd2si rax, xmm0
    mov rcx, 0x8000000000000000
    or rax, rcx
    xor edx, edx
    ret
.trap:
    xor eax, eax
    mov edx, 1
    ret

; Saturating truncations (0xFC 0..7, never trap: rdi=val -> rax=res)
wj_rt_tsat_f32_s32:
    movd xmm0, edi
    ucomiss xmm0, xmm0
    jp .z
    ucomiss xmm0, [rel wj_c_f32_i32_max]
    jae .hi
    ucomiss xmm0, [rel wj_c_f32_i32_min]
    jbe .lo
    cvttss2si eax, xmm0
    mov eax, eax
    ret
.hi:
    mov eax, 0x7FFFFFFF
    ret
.lo:
    mov eax, 0x80000000
    ret
.z:
    xor eax, eax
    ret

wj_rt_tsat_f32_u32:
    movd xmm0, edi
    ucomiss xmm0, xmm0
    jp .z
    ucomiss xmm0, [rel wj_c_f32_zero]
    jbe .z
    ucomiss xmm0, [rel wj_c_f32_u32_max]
    jae .hi
    cvttss2si rax, xmm0
    mov eax, eax
    ret
.hi:
    mov eax, 0xFFFFFFFF
    ret
.z:
    xor eax, eax
    ret

wj_rt_tsat_f64_s32:
    movq xmm0, rdi
    ucomisd xmm0, xmm0
    jp .z
    ucomisd xmm0, [rel wj_c_f64_i32_max]
    jae .hi
    ucomisd xmm0, [rel wj_c_f64_i32_min]
    jbe .lo
    cvttsd2si eax, xmm0
    mov eax, eax
    ret
.hi:
    mov eax, 0x7FFFFFFF
    ret
.lo:
    mov eax, 0x80000000
    ret
.z:
    xor eax, eax
    ret

wj_rt_tsat_f64_u32:
    movq xmm0, rdi
    ucomisd xmm0, xmm0
    jp .z
    ucomisd xmm0, [rel wj_c_f64_zero]
    jbe .z
    ucomisd xmm0, [rel wj_c_f64_u32_max]
    jae .hi
    cvttsd2si rax, xmm0
    mov eax, eax
    ret
.hi:
    mov eax, 0xFFFFFFFF
    ret
.z:
    xor eax, eax
    ret

wj_rt_tsat_f32_s64:
    movd xmm0, edi
    ucomiss xmm0, xmm0
    jp .z
    ucomiss xmm0, [rel wj_c_f32_i64_max]
    jae .hi
    ucomiss xmm0, [rel wj_c_f32_i64_min]
    jbe .lo
    cvttss2si rax, xmm0
    ret
.hi:
    mov rax, 0x7FFFFFFFFFFFFFFF
    ret
.lo:
    mov rax, 0x8000000000000000
    ret
.z:
    xor eax, eax
    ret

wj_rt_tsat_f32_u64:
    movd xmm0, edi
    ucomiss xmm0, xmm0
    jp .z
    ucomiss xmm0, [rel wj_c_f32_zero]
    jbe .z
    ucomiss xmm0, [rel wj_c_f32_u64_max]
    jae .hi
    ucomiss xmm0, [rel wj_c_f32_i64_max]
    jae .mid
    cvttss2si rax, xmm0
    ret
.mid:
    subss xmm0, [rel wj_c_f32_i64_max]
    cvttss2si rax, xmm0
    mov rcx, 0x8000000000000000
    or rax, rcx
    ret
.hi:
    mov rax, -1
    ret
.z:
    xor eax, eax
    ret

wj_rt_tsat_f64_s64:
    movq xmm0, rdi
    ucomisd xmm0, xmm0
    jp .z
    ucomisd xmm0, [rel wj_c_f64_i64_max]
    jae .hi
    ucomisd xmm0, [rel wj_c_f64_i64_min]
    jbe .lo
    cvttsd2si rax, xmm0
    ret
.hi:
    mov rax, 0x7FFFFFFFFFFFFFFF
    ret
.lo:
    mov rax, 0x8000000000000000
    ret
.z:
    xor eax, eax
    ret

wj_rt_tsat_f64_u64:
    movq xmm0, rdi
    ucomisd xmm0, xmm0
    jp .z
    ucomisd xmm0, [rel wj_c_f64_zero]
    jbe .z
    ucomisd xmm0, [rel wj_c_f64_u64_max]
    jae .hi
    ucomisd xmm0, [rel wj_c_f64_i64_max]
    jae .mid
    cvttsd2si rax, xmm0
    ret
.mid:
    subsd xmm0, [rel wj_c_f64_i64_max]
    cvttsd2si rax, xmm0
    mov rcx, 0x8000000000000000
    or rax, rcx
    ret
.hi:
    mov rax, -1
    ret
.z:
    xor eax, eax
    ret

; ============================================================================
; Local LEB128 Decoders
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

%ifdef AARCH64
; Point the b/bl at patch_off (eax) to target_off (edx)
wj_patch32:
    sub edx, eax
    sar edx, 2
    and edx, 0x03FFFFFF
    mov r8, [rbx + WC_CODE]
    mov ecx, [r8 + rax]
    and ecx, 0xFC000000
    or ecx, edx
    mov [r8 + rax], ecx
    ret

; wj_emit_imm(rax=value, ecx=register): movz/movk, skipping zero half-words
wj_emit_imm:
    push r12
    push r13
    push r14
    mov r12, rax
    mov r13d, ecx
    movzx eax, ax
    shl eax, 5
    or eax, r13d
    or eax, 0xD2800000          ; movz xN, #imm16
    call wj_emit4
    mov r14d, 0xF2A00000        ; movk xN, #imm16, lsl #16
.next:
    shr r12, 16
    jz .done
    movzx eax, r12w
    test eax, eax
    jz .skip
    shl eax, 5
    or eax, r13d
    or eax, r14d
    call wj_emit4
.skip:
    add r14d, 0x00200000        ; next shift
    jmp .next
.done:
    pop r14
    pop r13
    pop r12
    ret

; wj_emit_ldst(eax=byte offset, ecx=opcode with registers): 64-bit [xN, #offset]
wj_emit_ldst:
    shl eax, 7
    or eax, ecx
    jmp wj_emit4

; wj_emit_spadj(eax=bytes, ecx=add/sub x28, x28, #0): 24-bit adjustment
wj_emit_spadj:
    push rax
    push rcx
    shr eax, 12
    jz .low
    shl eax, 10
    or eax, ecx
    or eax, 0x00400000          ; lsl #12
    call wj_emit4
.low:
    pop rcx
    pop rax
    and eax, 0xFFF
    jz .done
    shl eax, 10
    or eax, ecx
    call wj_emit4
.done:
    ret

; wj_local_ofs(eax=index) -> eax = offset of the local from x24
wj_local_ofs:
    mov ecx, [rbx + WC_FN_TOTAL_LOC]
    inc ecx
    and ecx, ~1                 ; the frame is 16-byte aligned
    sub ecx, eax
    lea eax, [ecx * 8 - 8]
    ret
%else
wj_patch32:
    lea ecx, [eax + 4]
    sub edx, ecx
    mov r8, [rbx + WC_CODE]
    mov [r8 + rax], edx
    ret
%endif

%ifdef AARCH64
; Inverted arm64 condition for each x86 condition code (cset encodes the inverse)
wj_cset_inv:
    db 7, 6, 2, 3, 1, 0, 8, 9, 5, 4, 0, 0, 10, 11, 12, 13

; wj_emit_global_base(eax=offset in the instance): add x16, x23, #(high part);
; returns the low 12 bits in eax
wj_emit_global_base:
    push rax
    shr eax, 12
    shl eax, 10
    or eax, 0x914002F0          ; add x16, x23, #0, lsl #12
    call wj_emit4
    pop rax
    and eax, 0xFFF
    ret
%endif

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

; wj_emit_call_abs(rax=target_fn_addr): emits mov rax, imm64; call rax
%ifdef AARCH64
; blr to a runtime helper, with the return address on the x28 stack
wj_emit_call_abs:
    mov ecx, 16
    call wj_emit_imm
    A64 "adr x30, .+12", "str x30, [x28, #-8]!", "blr x16"
    ret
%else
wj_emit_call_abs:
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0xB8
    call wj_emit1
    pop rax
    call wj_emit8
    mov al, 0xFF
    call wj_emit1
    mov al, 0xD0
    call wj_emit1
    ret
%endif

; wj_emit_unary_helper(rax=helper_addr): mov rdi, [rsp]; call helper; mov [rsp], rax
%ifdef AARCH64
wj_emit_unary_helper:
    push rax
    A64 "ldr x0, [x28]"
    pop rax
    call wj_emit_call_abs
    A64 "str x8, [x28]"
    ret
%else
wj_emit_unary_helper:
    push rax
    ; mov rdi, [rsp] = 48 8B 3C 24
    mov eax, 0x243C8B48
    call wj_emit4
    pop rax
    call wj_emit_call_abs
    ; mov [rsp], rax = 48 89 04 24
    mov eax, 0x24048948
    call wj_emit4
    ret
%endif

; wj_emit_unary_trap_helper(rax=helper_addr): mov rdi, [rsp]; call helper; test edx, edx; jnz trap; mov [rsp], rax
%ifdef AARCH64
wj_emit_unary_trap_helper:
    push rax
    A64 "ldr x0, [x28]"
    pop rax
    call wj_emit_call_abs
    A64 "cbz w2, .+8"
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov eax, A64_B
    call wj_emit4
    A64 "str x8, [x28]"
    ret
%else
wj_emit_unary_trap_helper:
    push rax
    mov eax, 0x243C8B48
    call wj_emit4
    pop rax
    call wj_emit_call_abs
    ; test edx, edx; jnz trap = 85 D2 0F 85 <rel32>
    mov eax, 0x850FD285
    call wj_emit4
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
    ret
%endif

; wj_emit_bin_helper(rax=helper_addr): pop rsi; mov rdi, [rsp]; call helper; mov [rsp], rax
%ifdef AARCH64
wj_emit_bin_helper:
    push rax
    A64 "ldr x1, [x28], #8", "ldr x0, [x28]"
    pop rax
    call wj_emit_call_abs
    A64 "str x8, [x28]"
    ret
%else
wj_emit_bin_helper:
    push rax
    mov al, 0x5E                ; pop rsi
    call wj_emit1
    mov eax, 0x243C8B48         ; mov rdi, [rsp]
    call wj_emit4
    pop rax
    call wj_emit_call_abs
    mov eax, 0x24048948         ; mov [rsp], rax
    call wj_emit4
    ret
%endif

; wj_emit_bin_trap_helper(rax=helper_addr): pop rsi; mov rdi, [rsp]; call helper; test edx, edx; jnz trap; mov [rsp], rax
%ifdef AARCH64
wj_emit_bin_trap_helper:
    push rax
    A64 "ldr x1, [x28], #8", "ldr x0, [x28]"
    pop rax
    call wj_emit_call_abs
    A64 "cbz w2, .+8"
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov eax, A64_B
    call wj_emit4
    A64 "str x8, [x28]"
    ret
%else
wj_emit_bin_trap_helper:
    push rax
    mov al, 0x5E
    call wj_emit1
    mov eax, 0x243C8B48
    call wj_emit4
    pop rax
    call wj_emit_call_abs
    mov eax, 0x850FD285
    call wj_emit4
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
    ret
%endif

%ifdef AARCH64
wj_emit_add_rsp:
    mov ecx, 0x9100039C         ; add x28, x28, #0
    jmp wj_emit_spadj
%else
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
%endif

%ifdef AARCH64
wj_emit_local_get:
    call wj_local_ofs
    mov ecx, 0xF9400308         ; ldr x8, [x24, #0]
    call wj_emit_ldst
    A64 "str x8, [x28, #-8]!"
    ret
%else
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
%endif

%ifdef AARCH64
wj_emit_local_set:
    push rax
    A64 "ldr x8, [x28], #8"
    pop rax
    call wj_local_ofs
    mov ecx, 0xF9000308         ; str x8, [x24, #0]
    jmp wj_emit_ldst
%else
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
%endif

%ifdef AARCH64
wj_emit_local_tee:
    push rax
    A64 "ldr x8, [x28]"
    pop rax
    call wj_local_ofs
    mov ecx, 0xF9000308         ; str x8, [x24, #0]
    jmp wj_emit_ldst
%else
wj_emit_local_tee:
    inc eax
    imul eax, -8
    push rax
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
%endif

%ifdef AARCH64
; al = x86 setcc opcode byte
wj_emit_i32_cmp:
    push rax
    A64 "ldr x3, [x28], #8", "ldr w2, [x28]", "cmp w2, w3"
    pop rax
    lea rcx, [rel wj_cset_inv]
    and eax, 15
    movzx eax, byte [rcx + rax]
    shl eax, 12
    or eax, 0x9A9F07E8          ; cset x8, <condition>
    call wj_emit4
    A64 "str x8, [x28]"
    ret
%else
wj_emit_i32_cmp:
    push rax
    mov eax, 0x24148B59
    call wj_emit4
    mov eax, 0xCA39C031
    call wj_emit4
    mov al, 0x0F
    call wj_emit1
    pop rax
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
    ret
%endif

%ifdef AARCH64
; al = x86 setcc opcode byte
wj_emit_i64_cmp:
    push rax
    A64 "ldr x3, [x28], #8", "ldr x2, [x28]", "cmp x2, x3"
    pop rax
    lea rcx, [rel wj_cset_inv]
    and eax, 15
    movzx eax, byte [rcx + rax]
    shl eax, 12
    or eax, 0x9A9F07E8          ; cset x8, <condition>
    call wj_emit4
    A64 "str x8, [x28]"
    ret
%else
wj_emit_i64_cmp:
    push rax
    mov al, 0x59
    call wj_emit1
    mov eax, 0x24148B48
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
    mov eax, 0x24048948
    call wj_emit4
    ret
%endif

%ifdef AARCH64
; al = SSE opcode byte: 58 add, 59 mul, 5C sub, 5E div
wj_emit_f32_bin:
    push rax
    A64 "ldr s1, [x28], #8", "ldr s0, [x28]"
    pop rax
    mov ecx, 0x1e212800         ; fadd s0, s0, s1
    cmp al, 0x58
    je .op
    mov ecx, 0x1e210800         ; fmul
    cmp al, 0x59
    je .op
    mov ecx, 0x1e213800         ; fsub
    cmp al, 0x5C
    je .op
    mov ecx, 0x1e211800         ; fdiv
.op:
    mov eax, ecx
    call wj_emit4
    A64 "str d0, [x28]"
    ret
%else
wj_emit_f32_bin:
    push rax
    mov eax, 0x44100FF3
    call wj_emit4
    mov al, 0x24
    call wj_emit1
    mov al, 0x08
    call wj_emit1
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
    mov eax, 0x08C48348
    call wj_emit4
    mov eax, 0xC07E0F66
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
    ret
%endif

%ifdef AARCH64
; al = SSE opcode byte: 58 add, 59 mul, 5C sub, 5E div
wj_emit_f64_bin:
    push rax
    A64 "ldr d1, [x28], #8", "ldr d0, [x28]"
    pop rax
    mov ecx, 0x1e612800         ; fadd d0, d0, d1
    cmp al, 0x58
    je .op
    mov ecx, 0x1e610800         ; fmul
    cmp al, 0x59
    je .op
    mov ecx, 0x1e613800         ; fsub
    cmp al, 0x5C
    je .op
    mov ecx, 0x1e611800         ; fdiv
.op:
    mov eax, ecx
    call wj_emit4
    A64 "str d0, [x28]"
    ret
%else
wj_emit_f64_bin:
    push rax
    mov eax, 0x44100FF2
    call wj_emit4
    mov al, 0x24
    call wj_emit1
    mov al, 0x08
    call wj_emit1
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
    mov eax, 0x08C48348
    call wj_emit4
    mov eax, 0x04110FF2
    call wj_emit4
    mov al, 0x24
    call wj_emit1
    ret
%endif

%ifdef AARCH64
; address in w8 (zero-extended); eax = static offset, cl = access size
wj_emit_mem_bounds:
    push rcx
    test eax, eax
    jz .no_off
    cmp eax, 4096
    jae .big_off
    shl eax, 10
    or eax, 0x91000108          ; add x8, x8, #offset
    call wj_emit4
    jmp .no_off
.big_off:
    mov ecx, 3
    call wj_emit_imm
    A64 "add x8, x8, x3"
.no_off:
    pop rax
    movzx eax, al
    shl eax, 10
    or eax, 0x91000103          ; add x3, x8, #size
    call wj_emit4
    A64 "cmp x3, x22", "b.ls .+8"
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    mov eax, A64_B
    jmp wj_emit4
%else
wj_emit_mem_bounds:
    push rcx
    test eax, eax
    jz .no_off
    push rax
    mov al, 0xB9
    call wj_emit1
    pop rax
    call wj_emit4
    mov al, 0x48
    call wj_emit1
    mov al, 0x01
    call wj_emit1
    mov al, 0xC8
    call wj_emit1
.no_off:
    mov al, 0x48
    call wj_emit1
    mov al, 0x8D
    call wj_emit1
    mov al, 0x48
    call wj_emit1
    pop rcx
    mov al, cl
    call wj_emit1
    mov al, 0x4C
    call wj_emit1
    mov al, 0x39
    call wj_emit1
    mov al, 0xE9
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x87
    call wj_emit1
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
    xor eax, eax
    call wj_emit4
    ret
%endif

; ============================================================================
; Internal: wj_emit_import_trampoline(rbx=CompilerCtx*, edi=func_idx) -> eax (1=ok)
; Emits a native x86-64 trampoline for imported function `func_idx` so JIT code
; calls WASI / DOOM host imports at full native speed without interpreter fallback!
; ============================================================================
wj_emit_import_trampoline:
    push r12
    push r13
    push r14
    push r15

    mov r14, [rbx + WC_MOD]
    mov r15d, edi               ; func_idx (== imp_idx for function imports)

    ; Align to 16 bytes
    mov eax, [rbx + WC_LEN]
    add eax, 15
    and eax, ~15
    cmp eax, WJIT_CODE_LIMIT
    jae .fail
    mov rdx, [rbx + WC_CODE]
    mov ecx, [rbx + WC_LEN]
.pad:
    cmp ecx, eax
    jae .pad_ok
%ifdef AARCH64
    mov dword [rdx + rcx], A64_NOP
    add ecx, 4
%else
    mov byte [rdx + rcx], 0x90
    inc ecx
%endif
    jmp .pad
.pad_ok:
    mov [rbx + WC_LEN], eax
    mov r12d, eax               ; start_off

    ; param_cnt
    mov eax, r15d
    shl eax, 5
    mov ecx, [r14 + WI_FUNCS + rax + WF_TYPE_IDX]
    shl ecx, 5
    mov r13d, [r14 + WI_TYPES + rcx + WT_PARAM_CNT]

    ; push rbp; mov rbp, rsp
%ifdef AARCH64
    A64 "stp x24, x20, [x28, #-16]!", "mov x20, x28"
%else
    mov al, 0x55
    call wj_emit1
    mov al, 0x48
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xE5
    call wj_emit1
%endif

    ; Reserve stack space for args[param_cnt] (16-byte aligned, min 16 bytes)
    mov eax, r13d
    shl eax, 3
    add eax, 15
    and eax, ~15
    test eax, eax
    jnz .sub_ok
    mov eax, 16
.sub_ok:
%ifdef AARCH64
    mov ecx, 0xD100039C         ; sub x28, x28, #0
    call wj_emit_spadj
%else
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0x81
    call wj_emit1
    mov al, 0xEC                ; sub rsp, imm32
    call wj_emit1
    pop rax
    call wj_emit4
%endif

    ; Copy params from [rbp + 16 + 8*(param_cnt - 1 - i)] -> [rsp + i*8]
    xor ecx, ecx
.cp_p:
    cmp ecx, r13d
    jae .call_rt
    push rcx
    mov eax, r13d
    dec eax
    sub eax, ecx
    shl eax, 3
%ifdef AARCH64
    add eax, 24
    mov ecx, 0xF9400288         ; ldr x8, [x20, #0]
    call wj_emit_ldst
%else
    add eax, 16
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0x8B
    call wj_emit1
    mov al, 0x85                ; mov rax, [rbp + disp32]
    call wj_emit1
    pop rax
    call wj_emit4
%endif
    pop rcx
    push rcx
    mov eax, ecx
    shl eax, 3
%ifdef AARCH64
    mov ecx, 0xF9000388         ; str x8, [x28, #0]
    call wj_emit_ldst
%else
    push rax
    ; mov [rsp + disp32], rax = 48 89 84 24 <disp32>
    mov eax, 0x24848948
    call wj_emit4
    pop rax
    call wj_emit4
%endif
    pop rcx
    inc ecx
    jmp .cp_p

.call_rt:
%ifdef AARCH64
    A64 "mov x0, x23"
    mov eax, r15d
    mov ecx, 1
    call wj_emit_imm
    A64 "mov x2, x28"
    mov eax, r13d
    mov ecx, 3
    call wj_emit_imm
%else
    ; mov rdi, r14 = 4C 89 F7
    mov al, 0x4C
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xF7
    call wj_emit1
    ; mov esi, imp_idx = BE <imm32>
    mov al, 0xBE
    call wj_emit1
    mov eax, r15d
    call wj_emit4
    ; mov rdx, rsp = 48 89 E2
    mov al, 0x48
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xE2
    call wj_emit1
    ; mov ecx, param_cnt = B9 <imm32>
    mov al, 0xB9
    call wj_emit1
    mov eax, r13d
    call wj_emit4
%endif
    ; call wj_rt_import_call
    lea rax, [rel wj_rt_import_call]
    call wj_emit_call_abs
    ; mov rsp, rbp; pop rbp; ret = 48 89 EC 5D C3
%ifdef AARCH64
    A64 "mov x28, x20", "ldp x24, x20, [x28], #16", "ldr x30, [x28], #8", "ret"
%else
    mov eax, 0x5DEC8948
    call wj_emit4
    mov al, 0xC3
    call wj_emit1
%endif

    cmp dword [rbx + WC_ERR], 0
    jne .fail

    ; Record WJF entry for imported func
    mov eax, r15d
    shl eax, 5
    lea rdx, [r14 + WI_JIT_FUNCS + rax]
    mov rcx, [rbx + WC_CODE]
    lea r8, [rcx + r12]
    mov [rdx + WJF_ENTRY_PTR], r8
    mov eax, [rbx + WC_LEN]
    sub eax, r12d
    mov [rdx + WJF_CODE_SIZE], eax
    mov dword [rdx + WJF_FLAGS], 1
    mov eax, 1
    jmp .ret
.fail:
    xor eax, eax
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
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

    mov r14, [rbx + WC_MOD]
    mov [rbx + WC_FN_IDX], edi
    mov dword [rbx + WC_ERR], 0
    mov dword [rbx + WC_SP_DEPTH], 0
    mov dword [rbx + WC_CSP], 0
    mov dword [rbx + WC_UNREACH], 0
    mov dword [rbx + WC_RET_CNT], 0
    mov dword [rbx + WC_TRAP_CNT], 0

    mov eax, [rbx + WC_LEN]
    add eax, 15
    and eax, ~15
    cmp eax, WJIT_CODE_LIMIT
    jae .fail
    mov rdx, [rbx + WC_CODE]
    mov ecx, [rbx + WC_LEN]
.pad_l:
    cmp ecx, eax
    jae .pad_done
%ifdef AARCH64
    mov dword [rdx + rcx], A64_NOP
    add ecx, 4
%else
    mov byte [rdx + rcx], 0x90
    inc ecx
%endif
    jmp .pad_l
.pad_done:
    mov [rbx + WC_LEN], eax
    mov [rbx + WC_FN_START_OFF], eax
    mov eax, [rbx + WC_CALL_CNT]
    mov [rbx + WC_FN_CALL_START], eax

    mov eax, edi
    shl eax, 5
    lea r15, [r14 + WI_FUNCS + rax]
    mov ecx, [r15 + WF_TYPE_IDX]
    shl ecx, 5
    lea rbp, [r14 + WI_TYPES + rcx]

    mov eax, [r15 + WF_TOTAL_LOCALS]
    cmp eax, 1024
    ja .fail
    mov [rbx + WC_FN_TOTAL_LOC], eax
    mov eax, [rbp + WT_PARAM_CNT]
    mov [rbx + WC_FN_PARAM_CNT], eax
    mov eax, [r15 + WF_RES_ARITY]
    cmp eax, 1
    ja .fail                    ; multi-value funcs handled by interpreter fallback cleanly
    mov [rbx + WC_FN_RES_ARITY], eax

    ; Function Prologue
%ifdef AARCH64
    A64 "stp x24, x20, [x28, #-16]!", "mov x20, x28"
%else
    mov al, 0x55
    call wj_emit1
    mov al, 0x48
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xE5
    call wj_emit1
%endif

    mov eax, [rbx + WC_FN_TOTAL_LOC]
    shl eax, 3
    add eax, 15
    and eax, ~15
    test eax, eax
    jz .no_sub_rsp
%ifdef AARCH64
    mov ecx, 0xD100039C         ; sub x28, x28, #0
    call wj_emit_spadj
%else
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0x81
    call wj_emit1
    mov al, 0xEC
    call wj_emit1
    pop rax
    call wj_emit4
%endif
%ifdef AARCH64
    A64 "mov x24, x28"
%endif
.no_sub_rsp:

    ; Copy params
    xor r12d, r12d
    mov r13d, [rbx + WC_FN_PARAM_CNT]
.cp_param:
    cmp r12d, r13d
    jae .zero_extra
    mov eax, r13d
    dec eax
    sub eax, r12d
    shl eax, 3
%ifdef AARCH64
    add eax, 24
    mov ecx, 0xF9400288         ; ldr x8, [x20, #0]
    call wj_emit_ldst
    mov eax, r12d
    call wj_local_ofs
    mov ecx, 0xF9000308         ; str x8, [x24, #0]
    call wj_emit_ldst
%else
    add eax, 16
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0x8B
    call wj_emit1
    mov al, 0x85
    call wj_emit1
    pop rax
    call wj_emit4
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
%endif
    inc r12d
    jmp .cp_param

.zero_extra:
    mov r13d, [rbx + WC_FN_TOTAL_LOC]
    cmp r12d, r13d
    jae .push_fn_ctrl
%ifdef AARCH64
    ; locals are cleared from xzr
%else
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
%endif
.z_loop:
    cmp r12d, r13d
    jae .push_fn_ctrl
%ifdef AARCH64
    mov eax, r12d
    call wj_local_ofs
    mov ecx, 0xF900031F         ; str xzr, [x24, #0]
    call wj_emit_ldst
%else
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
%endif
    inc r12d
    jmp .z_loop

.push_fn_ctrl:
    lea rdi, [rbx + WC_CSTACK]
    mov esi, 40                 ; zero header fields of frame 0
    call mem_zero
    mov dword [rbx + WC_CSTACK + WCF_KIND], 0
    mov eax, [rbx + WC_FN_RES_ARITY]
    mov [rbx + WC_CSTACK + WCF_RES_ARITY], eax
    mov dword [rbx + WC_CSTACK + WCF_ENTRY_SP], 0
    mov dword [rbx + WC_CSP], 1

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

    ; Strict compile-time operand stack bounds validation (prevents x86-64 RSP underflow/overflow!)
    cmp dword [rbx + WC_UNREACH], 0
    jne .bc_sp_ok
    mov edx, [rbx + WC_SP_DEPTH]
    test edx, edx
    js .fail
    cmp edx, 512
    ja .fail
    ; Compute stack depth relative to current enclosing control block
    mov ecx, [rbx + WC_CSP]
    dec ecx
    imul rcx, WCF_SIZE
    sub edx, [rbx + WC_CSTACK + rcx + WCF_ENTRY_SP]
    js .fail
    lea rcx, [rel wj_op_min_sp]
    movzx ecx, byte [rcx + rax]
    cmp edx, ecx
    jl .fail
.bc_sp_ok:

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

    cmp dword [rbx + WC_UNREACH], 0
    jne .skip_unreach

    cmp al, 0x00
    je .op_unreachable
    cmp al, 0x01
    je .bc_loop
    cmp al, 0x0C
    je .op_br
    cmp al, 0x0D
    je .op_br_if
    cmp al, 0x0E
    je .op_br_table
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
    cmp al, 0x1C
    je .op_select_t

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

    ; Memory loads/stores (0x28..0x40)
    cmp al, 0x28
    je .op_i32_load
    cmp al, 0x29
    je .op_i64_load
    cmp al, 0x2A
    je .op_i32_load
    cmp al, 0x2B
    je .op_i64_load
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
    je .op_i32_store
    cmp al, 0x39
    je .op_i64_store
    cmp al, 0x3A
    je .op_i32_store8
    cmp al, 0x3B
    je .op_i32_store16
    cmp al, 0x3C
    je .op_i32_store8
    cmp al, 0x3D
    je .op_i32_store16
    cmp al, 0x3E
    je .op_i32_store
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

    ; Comparisons
    cmp al, 0x45
    je .op_i32_eqz
    cmp al, 0x46
    jb .fail
    cmp al, 0x4F
    jbe .op_i32_cmp_range

    cmp al, 0x50
    je .op_i64_eqz
    cmp al, 0x51
    jb .fail
    cmp al, 0x5A
    jbe .op_i64_cmp_range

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

    ; i32 arithmetic (0x67..0x78)
    cmp al, 0x67
    je .op_i32_clz
    cmp al, 0x68
    je .op_i32_ctz
    cmp al, 0x69
    je .op_i32_popcnt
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

    ; i64 arithmetic (0x79..0x8A)
    cmp al, 0x79
    je .op_i64_clz
    cmp al, 0x7A
    je .op_i64_ctz
    cmp al, 0x7B
    je .op_i64_popcnt
    cmp al, 0x7C
    je .op_i64_add
    cmp al, 0x7D
    je .op_i64_sub
    cmp al, 0x7E
    je .op_i64_mul
    cmp al, 0x7F
    je .op_i64_div_s
    cmp al, 0x80
    je .op_i64_div_u
    cmp al, 0x81
    je .op_i64_rem_s
    cmp al, 0x82
    je .op_i64_rem_u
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
    cmp al, 0x8D
    je .op_f32_ceil
    cmp al, 0x8E
    je .op_f32_floor
    cmp al, 0x8F
    je .op_f32_trunc
    cmp al, 0x90
    je .op_f32_nearest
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

    ; f64 ops (0x99..0xA6)
    cmp al, 0x99
    je .op_f64_abs
    cmp al, 0x9A
    je .op_f64_neg
    cmp al, 0x9B
    je .op_f64_ceil
    cmp al, 0x9C
    je .op_f64_floor
    cmp al, 0x9D
    je .op_f64_trunc
    cmp al, 0x9E
    je .op_f64_nearest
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
    cmp al, 0xA6
    je .op_f64_copysign

    ; Conversions (0xA7..0xC4)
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
    je .op_wrap32
    cmp al, 0xAE
    je .op_trunc_f32_s64
    cmp al, 0xAF
    je .op_trunc_f32_u64
    cmp al, 0xB0
    je .op_trunc_s64
    cmp al, 0xB1
    je .op_trunc_u64
    cmp al, 0xB2
    je .op_cvtsi32_f32
    cmp al, 0xB3
    je .op_cvtu32_f32
    cmp al, 0xB4
    je .op_cvtsi64_f32
    cmp al, 0xB5
    je .op_cvtu64_f32
    cmp al, 0xB6
    je .op_demote_f64
    cmp al, 0xB7
    je .op_cvtsi32_f64
    cmp al, 0xB8
    je .op_cvtu32_f64
    cmp al, 0xB9
    je .op_cvtsi64_f64
    cmp al, 0xBA
    je .op_cvtu64_f64
    cmp al, 0xBB
    je .op_promote_f32
    cmp al, 0xBC
    jb .fail
    cmp al, 0xBF
    jbe .bc_loop
    cmp al, 0xC0
    je .op_i32_ext8_s
    cmp al, 0xC1
    je .op_i32_ext16_s
    cmp al, 0xC2
    je .op_i64_ext8_s
    cmp al, 0xC3
    je .op_i64_ext16_s
    cmp al, 0xC4
    je .op_sext32

    ; 0xFC prefix (saturating trunc + bulk memory)
    cmp al, 0xFC
    je .op_fc_prefix

    jmp .fail

; ---- Skip immediates while in unreachable code ----
.skip_unreach:
    cmp al, 0x0C
    je .su_u32
    cmp al, 0x0D
    je .su_u32
    cmp al, 0x0E
    je .su_br_table
    cmp al, 0x10
    je .su_u32
    cmp al, 0x11
    je .su_2u32
    cmp al, 0x1C
    je .su_select_t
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
    cmp al, 0xFC
    je .su_fc
    jmp .bc_loop
.su_fc:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, 8
    je .su_2u32
    cmp eax, 9
    je .su_u32
    cmp eax, 10
    je .su_2b
    cmp eax, 11
    je .su_1b
    jmp .bc_loop
.su_select_t:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    lea r12, [rdx + rax]
    jmp .bc_loop
.su_br_table:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    lea r10, [rax + 1]
.su_brt_l:
    test r10, r10
    jz .bc_loop
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    dec r10
    jmp .su_brt_l
.su_1b:
    inc r12
    jmp .bc_loop
.su_2b:
    add r12, 2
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
.parse_blocktype:
    cmp r12, r13
    jae .pbt_err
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
    jz .pbt_err
    mov r12, rdx
    cmp eax, [r14 + WI_TYPE_CNT]
    jae .pbt_err
    shl eax, 5
    cmp dword [r14 + WI_TYPES + rax + WT_PARAM_CNT], 0
    jne .pbt_err
    mov r11d, [r14 + WI_TYPES + rax + WT_RES_CNT]
    cmp r11d, 1
    ja .pbt_err
    ret
.pbt_0:
    inc r12
    xor r11d, r11d
    ret
.pbt_1:
    inc r12
    mov r11d, 1
    ret
.pbt_err:
    mov dword [rbx + WC_ERR], 1
    xor r11d, r11d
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
    call .parse_blocktype
    cmp dword [rbx + WC_ERR], 0
    jne .fail
    mov eax, [rbx + WC_CSP]
    cmp eax, WCF_MAX
    jae .fail
    imul rcx, rax, WCF_SIZE
    lea rbp, [rbx + WC_CSTACK + rcx]
    push r10
    push r11
    mov rdi, rbp
    mov esi, 40                 ; zero header + WCF_BR_CNT
    call mem_zero
    pop r11
    pop r10

    mov [rbp + WCF_KIND], r10d
    mov [rbp + WCF_RES_ARITY], r11d
    mov eax, [rbx + WC_UNREACH]
    mov [rbp + WCF_OUTER_UNREACH], eax

    cmp r10d, 3
    jne .oc_not_if
    cmp dword [rbx + WC_UNREACH], 0
    jne .oc_not_if
    dec dword [rbx + WC_SP_DEPTH]
%ifdef AARCH64
    A64 "ldr x8, [x28], #8", "cbnz w8, .+8"
%else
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
%endif
    mov eax, [rbx + WC_LEN]
    mov [rbp + WCF_ELSE_PATCH], eax
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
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

    cmp dword [rbx + WC_UNREACH], 0
    jne .else_no_jmp
    ; Verify then-branch left exact expected result count on operand stack
    mov eax, [rbp + WCF_ENTRY_SP]
    add eax, [rbp + WCF_RES_ARITY]
    cmp [rbx + WC_SP_DEPTH], eax
    jne .fail
%ifdef AARCH64
        ; the b is emitted with its target below
%else
    mov al, 0xE9
    call wj_emit1
%endif
    mov eax, [rbx + WC_LEN]
    mov [rbp + WCF_END_PATCH], eax
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    jmp .else_patch
.else_no_jmp:
    mov dword [rbp + WCF_END_PATCH], -1
.else_patch:
    mov eax, [rbp + WCF_ELSE_PATCH]
    mov edx, [rbx + WC_LEN]
    call wj_patch32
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

    ; Verify reachable block end leaves exact expected operand stack depth
    cmp dword [rbx + WC_UNREACH], 0
    jne .end_sp_ok
    mov eax, [rbp + WCF_ENTRY_SP]
    add eax, [rbp + WCF_RES_ARITY]
    cmp [rbx + WC_SP_DEPTH], eax
    jne .fail
.end_sp_ok:

    cmp dword [rbp + WCF_KIND], 3
    jne .end_patch_brs
    cmp dword [rbp + WCF_HAS_ELSE], 0
    jne .end_has_else
    cmp dword [rbp + WCF_RES_ARITY], 0
    jne .fail                   ; if-without-else cannot have non-void result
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
    mov eax, [rbp + WCF_ENTRY_SP]
    add eax, [rbp + WCF_RES_ARITY]
    mov [rbx + WC_SP_DEPTH], eax
    mov dword [rbx + WC_UNREACH], 0

.end_chk_fn:
    cmp dword [rbp + WCF_KIND], 0
    je .fn_done
    jmp .bc_loop

.op_unreachable:
%ifdef AARCH64
        ; the b is emitted with its target below
%else
    mov al, 0xE9
    call wj_emit1
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    mov dword [rbx + WC_UNREACH], 1
    jmp .bc_loop

.op_return:
    mov eax, [rbx + WC_FN_RES_ARITY]
    cmp [rbx + WC_SP_DEPTH], eax
    jl .fail
    test eax, eax
    je .ret_void
%ifdef AARCH64
    A64 "ldr x8, [x28], #8"
%else
    mov al, 0x58
    call wj_emit1
%endif
    jmp .ret_ep
.ret_void:
%ifdef AARCH64
    A64 "mov x8, #0"
%else
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
%endif
.ret_ep:
%ifdef AARCH64
    A64 "mov w2, #0"
%else
    mov al, 0x31
    call wj_emit1
    mov al, 0xD2
    call wj_emit1
    mov al, 0xE9
    call wj_emit1
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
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
    mov r10d, 0
    jmp .emit_branch

.op_br_if:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    dec dword [rbx + WC_SP_DEPTH]
    mov r10d, 1

.emit_branch:
    mov ecx, [rbx + WC_CSP]
    dec ecx
    sub ecx, eax
    js .fail
    imul rcx, WCF_SIZE
    lea rbp, [rbx + WC_CSTACK + rcx]

    cmp dword [rbp + WCF_KIND], 0
    jne .br_not_fn
    test r10d, r10d
    jz .op_return
    mov eax, [rbx + WC_FN_RES_ARITY]
    cmp [rbx + WC_SP_DEPTH], eax
    jl .fail
%ifdef AARCH64
    A64 "ldr x8, [x28], #8", "cbnz w8, .+8"
%else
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
%endif
    mov r11d, [rbx + WC_LEN]
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    cmp dword [rbx + WC_FN_RES_ARITY], 0
    je .brf_void
%ifdef AARCH64
    A64 "ldr x8, [x28], #8"
%else
    mov al, 0x58
    call wj_emit1
%endif
    jmp .brf_go
.brf_void:
%ifdef AARCH64
    A64 "mov x8, #0"
%else
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
%endif
.brf_go:
%ifdef AARCH64
    A64 "mov w2, #0"
%else
    mov al, 0x31
    call wj_emit1
    mov al, 0xD2
    call wj_emit1
    mov al, 0xE9
    call wj_emit1
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    mov eax, r11d
    mov edx, [rbx + WC_LEN]
    call wj_patch32
    jmp .bc_loop

.br_not_fn:
    xor r8d, r8d
    cmp dword [rbp + WCF_KIND], 2
    je .br_arity_ok
    mov r8d, [rbp + WCF_RES_ARITY]
.br_arity_ok:
    mov r9d, [rbx + WC_SP_DEPTH]
    sub r9d, [rbp + WCF_ENTRY_SP]
    sub r9d, r8d
    js .fail

    test r9d, r9d
    jnz .br_unwind

    test r10d, r10d
    jnz .br_fast_cond
%ifdef AARCH64
        ; the b is emitted with its target below
%else
    mov al, 0xE9
    call wj_emit1
%endif
    jmp .br_emit_target

.br_fast_cond:
%ifdef AARCH64
    A64 "ldr x8, [x28], #8", "cbz w8, .+8"
%else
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
%endif
    jmp .br_emit_target

.br_unwind:
    mov r11d, -1
    test r10d, r10d
    jz .bru_do
%ifdef AARCH64
    A64 "ldr x8, [x28], #8", "cbnz w8, .+8"
%else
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
%endif
    mov r11d, [rbx + WC_LEN]
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
.bru_do:
    test r8d, r8d
    jz .bru_nores
%ifdef AARCH64
    A64 "ldr x8, [x28], #8"
%else
    mov al, 0x58
    call wj_emit1
%endif
.bru_nores:
    mov eax, r9d
    shl eax, 3
    call wj_emit_add_rsp
    test r8d, r8d
    jz .bru_jmp
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call wj_emit1
%endif
.bru_jmp:
%ifdef AARCH64
        ; the b is emitted with its target below
%else
    mov al, 0xE9
    call wj_emit1
%endif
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

.br_write_rel32:
    cmp dword [rbp + WCF_KIND], 2
    je .bwr_loop
    mov ecx, [rbp + WCF_BR_CNT]
    cmp ecx, WCF_BR_MAX
    jae .bwr_err
    mov eax, [rbx + WC_LEN]
    mov [rbp + WCF_BR_ARR + rcx * 4], eax
    inc ecx
    mov [rbp + WCF_BR_CNT], ecx
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    ret
.bwr_loop:
%ifdef AARCH64
    mov eax, [rbp + WCF_START_OFF]
    sub eax, [rbx + WC_LEN]
    sar eax, 2
    and eax, 0x03FFFFFF
    or eax, A64_B
    call wj_emit4
%else
    mov eax, [rbp + WCF_START_OFF]
    mov ecx, [rbx + WC_LEN]
    add ecx, 4
    sub eax, ecx
    call wj_emit4
%endif
    ret
.bwr_err:
    mov dword [rbx + WC_ERR], 1
    ret

; ---- br_table (0x0E) — O(1) Native Relative Jump Table! ----
.op_br_table:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32            ; count
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, (WJIT_MAX_BRT_TMP - 1)
    jae .fail
    mov r10d, eax               ; count (table has count + 1 entries)
    dec dword [rbx + WC_SP_DEPTH]

    ; Read all (count + 1) target depths into WC_BRT_ARR
    xor r11d, r11d
.brt_rd:
    cmp r11d, r10d
    ja .brt_emit
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [rbx + WC_BRT_ARR + r11 * 4], eax
    inc r11d
    jmp .brt_rd

.brt_emit:
%ifdef AARCH64
    A64 "ldr x8, [x28], #8"
    mov eax, r10d
    mov ecx, 3
    call wj_emit_imm
    A64 "cmp w8, w3", "csel w8, w8, w3, lo", "adr x3, .+16", "ldrsw x8, [x3, x8, lsl #2]", "add x8, x8, x3", "br x8"
%else
    ; pop rax (index in eax)
    mov al, 0x58
    call wj_emit1
    ; cmp eax, count = 3D <imm32>
    mov al, 0x3D
    call wj_emit1
    mov eax, r10d
    call wj_emit4
    ; jb +5 = 72 05
    mov al, 0x72
    call wj_emit1
    mov al, 0x05
    call wj_emit1
    ; mov eax, count = B8 <imm32>
    mov al, 0xB8
    call wj_emit1
    mov eax, r10d
    call wj_emit4
    ; lea rcx, [rip + 9] = 48 8D 0D 09 00 00 00
    mov eax, 0x090D8D48
    call wj_emit4
    xor eax, eax
    call wj_emit1
    xor eax, eax
    call wj_emit1
    xor eax, eax
    call wj_emit1
    ; movsxd rax, dword [rcx + rax*4] = 48 63 04 81 (4B)
    mov eax, 0x81046348
    call wj_emit4
    ; add rax, rcx = 48 01 C8 (3B)
    mov al, 0x48
    call wj_emit1
    mov al, 0x01
    call wj_emit1
    mov al, 0xC8
    call wj_emit1
    ; jmp rax = FF E0 (2B)  --> 4 + 3 + 2 = 9 bytes after lea!
    mov al, 0xFF
    call wj_emit1
    mov al, 0xE0
    call wj_emit1

%endif

    ; Reserve (count + 1) * 4 bytes for relative offset table
    mov r8d, [rbx + WC_LEN]     ; table_base
    xor r11d, r11d
.brt_res:
    cmp r11d, r10d
    ja .brt_stubs
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    inc r11d
    jmp .brt_res

.brt_stubs:
    xor r11d, r11d
.brt_st_l:
    cmp r11d, r10d
    ja .brt_done
    ; Patch table[r11] = cur_len - table_base
    mov eax, [rbx + WC_LEN]
    sub eax, r8d
    mov rdx, [rbx + WC_CODE]
    lea ecx, [r8d + r11d * 4]
    mov [rdx + rcx], eax

    ; Emit branch stub for depth = WC_BRT_ARR[r11]
    mov eax, [rbx + WC_BRT_ARR + r11 * 4]
    mov ecx, [rbx + WC_CSP]
    dec ecx
    sub ecx, eax
    js .fail
    imul rcx, WCF_SIZE
    lea rbp, [rbx + WC_CSTACK + rcx]

    cmp dword [rbp + WCF_KIND], 0
    jne .brt_not_fn
    ; Branch to function -> return epilogue
    cmp dword [rbx + WC_FN_RES_ARITY], 0
    je .brt_rf_void
%ifdef AARCH64
    A64 "ldr x8, [x28], #8"
%else
    mov al, 0x58
    call wj_emit1
%endif
    jmp .brt_rf_ep
.brt_rf_void:
%ifdef AARCH64
    A64 "mov x8, #0"
%else
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
%endif
.brt_rf_ep:
%ifdef AARCH64
    A64 "mov w2, #0"
%else
    mov al, 0x31
    call wj_emit1
    mov al, 0xD2
    call wj_emit1
    mov al, 0xE9
    call wj_emit1
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_ret_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    jmp .brt_st_next

.brt_not_fn:
    xor edx, edx                ; target arity
    cmp dword [rbp + WCF_KIND], 2
    je .brt_ar_ok
    mov edx, [rbp + WCF_RES_ARITY]
.brt_ar_ok:
    mov r9d, [rbx + WC_SP_DEPTH]
    sub r9d, [rbp + WCF_ENTRY_SP]
    sub r9d, edx
    js .fail
    test r9d, r9d
    jz .brt_jmp_only
    test edx, edx
    jz .brt_u_nores
%ifdef AARCH64
    A64 "ldr x8, [x28], #8"
%else
    mov al, 0x58
    call wj_emit1
%endif
.brt_u_nores:
    push rdx
    mov eax, r9d
    shl eax, 3
    call wj_emit_add_rsp
    pop rdx
    test edx, edx
    jz .brt_jmp_only
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call wj_emit1
%endif
.brt_jmp_only:
%ifdef AARCH64
        ; the b is emitted with its target below
%else
    mov al, 0xE9
    call wj_emit1
%endif
    push r8
    push r10
    push r11
    call .br_write_rel32
    pop r11
    pop r10
    pop r8
.brt_st_next:
    inc r11d
    jmp .brt_st_l

.brt_done:
    mov dword [rbx + WC_UNREACH], 1
    jmp .bc_loop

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
    mov r10d, eax

    shl eax, 5
    lea r8, [r14 + WI_FUNCS + rax]
    mov ecx, [r8 + WF_TYPE_IDX]
    shl ecx, 5
    mov r9d, [r14 + WI_TYPES + rcx + WT_PARAM_CNT]
    mov r11d, [r8 + WF_RES_ARITY]
    cmp r11d, 1
    ja .fail
    cmp [rbx + WC_SP_DEPTH], r9d
    jl .fail

    mov ecx, [rbx + WC_CALL_CNT]
    cmp ecx, WCP_MAX
    jae .fail
%ifdef AARCH64
    A64 "adr x30, .+12", "str x30, [x28, #-8]!"
%else
    mov al, 0xE8
    call wj_emit1
%endif
    mov ecx, [rbx + WC_CALL_CNT]
    mov eax, [rbx + WC_LEN]
    mov [rbx + WC_CALLS + rcx * 8 + WCP_PATCH_OFF], eax
    mov [rbx + WC_CALLS + rcx * 8 + WCP_CALLEE_IDX], r10d
    mov edx, [rbx + WC_FN_IDX]
    mov [rbx + WC_FN_CALLER + rcx * 4], edx
    inc dword [rbx + WC_CALL_CNT]
%ifdef AARCH64
    mov eax, A64_BL
    call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif

    test r9d, r9d
    jz .call_chk_trap
    mov eax, r9d
    shl eax, 3
    call wj_emit_add_rsp

.call_chk_trap:
%ifdef AARCH64
    A64 "cbz w2, .+8"
%else
    mov eax, 0x850FD285         ; test edx, edx; jnz trap
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif

    test r11d, r11d
    jz .call_sp
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call wj_emit1
%endif
.call_sp:
    sub [rbx + WC_SP_DEPTH], r9d
    add [rbx + WC_SP_DEPTH], r11d
    jmp .bc_loop

; ---- call_indirect (0x11) — Structural Type Check via wj_rt_check_indirect ----
.op_call_indirect:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32            ; expected type_idx
    test rdx, rdx
    jz .fail
    mov r10d, eax
    mov rdi, rdx
    mov rsi, r13
    call wj_read_u32            ; table_idx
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
    lea edx, [r9d + 1]
    cmp [rbx + WC_SP_DEPTH], edx
    jl .fail

%ifdef AARCH64
    A64 "ldr x1, [x28], #8", "mov x0, x23"
    mov eax, r10d
    mov ecx, 2
    call wj_emit_imm
%else
    ; pop rsi (elem_idx); mov rdi, r14; mov edx, type_idx; call wj_rt_check_indirect
    mov al, 0x5E                ; pop rsi
    call wj_emit1
    mov al, 0x4C
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xF7                ; mov rdi, r14
    call wj_emit1
    mov al, 0xBA                ; mov edx, expected_type_idx
    call wj_emit1
    mov eax, r10d
    call wj_emit4
%endif
    lea rax, [rel wj_rt_check_indirect]
    call wj_emit_call_abs
    ; test rax, rax; jz trap = 48 85 C0 0F 84 <rel32>
%ifdef AARCH64
    A64 "cbnz x8, .+8"
%else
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
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
        A64 "adr x30, .+12", "str x30, [x28, #-8]!", "blr x8"
%else
    xor eax, eax
    call wj_emit4
    ; call rax = FF D0
    mov al, 0xFF
    call wj_emit1
    mov al, 0xD0
    call wj_emit1
%endif

    test r9d, r9d
    jz .ci_chk_trap
    mov eax, r9d
    shl eax, 3
    call wj_emit_add_rsp
.ci_chk_trap:
%ifdef AARCH64
    A64 "cbz w2, .+8"
%else
    mov eax, 0x850FD285
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif

    test r11d, r11d
    jz .ci_sp
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call wj_emit1
%endif
.ci_sp:
    dec dword [rbx + WC_SP_DEPTH]
    sub [rbx + WC_SP_DEPTH], r9d
    add [rbx + WC_SP_DEPTH], r11d
    jmp .bc_loop

; ---- drop / select / typed select ----
.op_drop:
%ifdef AARCH64
    A64 "add x28, x28, #8"
%else
    lea rsi, [rel wj_drop]
    mov ecx, 4
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_select_t:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    lea r12, [rdx + rax]
.op_select:
%ifdef AARCH64
    A64 "ldr x8, [x28], #8", "ldr x2, [x28], #8", "cbnz w8, .+8", "str x2, [x28]"
%else
    lea rsi, [rel wj_select]
    mov ecx, 10
    call wj_emit_bytes
%endif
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
%ifdef AARCH64
    call wj_emit_global_base
    mov ecx, 0xF9400208         ; ldr x8, [x16, #0]
    call wj_emit_ldst
    A64 "str x8, [x28, #-8]!"
%else
    push rax
    mov al, 0x49
    call wj_emit1
    mov al, 0x8B
    call wj_emit1
    mov al, 0x86
    call wj_emit1
    pop rax
    call wj_emit4
    mov al, 0x50
    call wj_emit1
%endif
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
%ifdef AARCH64
    call wj_emit_global_base
    push rax
    A64 "ldr x8, [x28], #8"
    pop rax
    mov ecx, 0xF9000208         ; str x8, [x16, #0]
    call wj_emit_ldst
%else
    push rax
    mov al, 0x58
    call wj_emit1
    mov al, 0x49
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0x86
    call wj_emit1
    pop rax
    call wj_emit4
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- Memory Loads & Stores ----
.parse_memarg:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .pm_err
    mov rdi, rdx
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .pm_err
    mov r12, rdx
    ret
.pm_err:
    mov dword [rbx + WC_ERR], 1
    xor eax, eax
    ret

.op_i32_load:
    call .parse_memarg
    push rax
%ifdef AARCH64
    A64 "ldr w8, [x28]"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
%endif
    pop rax
    mov ecx, 4
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "ldr w8, [x21, x8]", "str x8, [x28]"
%else
    mov eax, 0x04048B41
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

.op_i64_load:
    call .parse_memarg
    push rax
%ifdef AARCH64
    A64 "ldr w8, [x28]"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
%endif
    pop rax
    mov ecx, 8
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "ldr x8, [x21, x8]", "str x8, [x28]"
%else
    mov eax, 0x04048B49
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

.op_i32_load8_u:
    call .parse_memarg
    push rax
%ifdef AARCH64
    A64 "ldr w8, [x28]"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
%endif
    pop rax
    mov ecx, 1
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "ldrb w8, [x21, x8]", "str x8, [x28]"
%else
    mov eax, 0x04B60F41
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

.op_i32_load8_s:
    call .parse_memarg
    push rax
%ifdef AARCH64
    A64 "ldr w8, [x28]"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
%endif
    pop rax
    mov ecx, 1
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "ldrsb w8, [x21, x8]", "str x8, [x28]"
%else
    mov eax, 0x04BE0F41
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

.op_i32_load16_u:
    call .parse_memarg
    push rax
%ifdef AARCH64
    A64 "ldr w8, [x28]"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
%endif
    pop rax
    mov ecx, 2
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "ldrh w8, [x21, x8]", "str x8, [x28]"
%else
    mov eax, 0x04B70F41
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

.op_i32_load16_s:
    call .parse_memarg
    push rax
%ifdef AARCH64
    A64 "ldr w8, [x28]"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
%endif
    pop rax
    mov ecx, 2
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "ldrsh w8, [x21, x8]", "str x8, [x28]"
%else
    mov eax, 0x04BF0F41
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

.op_i64_load8_s:
    call .parse_memarg
    push rax
%ifdef AARCH64
    A64 "ldr w8, [x28]"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
%endif
    pop rax
    mov ecx, 1
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "ldrsb x8, [x21, x8]", "str x8, [x28]"
%else
    mov eax, 0x04BE0F49
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

.op_i64_load16_s:
    call .parse_memarg
    push rax
%ifdef AARCH64
    A64 "ldr w8, [x28]"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
%endif
    pop rax
    mov ecx, 2
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "ldrsh x8, [x21, x8]", "str x8, [x28]"
%else
    mov eax, 0x04BF0F49
    call wj_emit4
    mov al, 0x04
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

.op_i64_load32_s:
    call .parse_memarg
    push rax
%ifdef AARCH64
    A64 "ldr w8, [x28]"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x04
    call wj_emit1
    mov al, 0x24
    call wj_emit1
%endif
    pop rax
    mov ecx, 4
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "ldrsw x8, [x21, x8]", "str x8, [x28]"
%else
    mov eax, 0x04046349
    call wj_emit4
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

.emit_store_head:
%ifdef AARCH64
    A64 "ldp x2, x8, [x28], #16", "mov w8, w8"
%else
    mov eax, 0xC089585A
    call wj_emit4
%endif
    sub dword [rbx + WC_SP_DEPTH], 2
    ret

.op_i32_store:
    call .parse_memarg
    push rax
    call .emit_store_head
    pop rax
    mov ecx, 4
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "str w2, [x21, x8]"
%else
    mov eax, 0x04148941
    call wj_emit4
%endif
    jmp .bc_loop

.op_i64_store:
    call .parse_memarg
    push rax
    call .emit_store_head
    pop rax
    mov ecx, 8
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "str x2, [x21, x8]"
%else
    mov eax, 0x04148949
    call wj_emit4
%endif
    jmp .bc_loop

.op_i32_store8:
    call .parse_memarg
    push rax
    call .emit_store_head
    pop rax
    mov ecx, 1
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "strb w2, [x21, x8]"
%else
    mov eax, 0x04148841
    call wj_emit4
%endif
    jmp .bc_loop

.op_i32_store16:
    call .parse_memarg
    push rax
    call .emit_store_head
    pop rax
    mov ecx, 2
    call wj_emit_mem_bounds
%ifdef AARCH64
    A64 "strh w2, [x21, x8]"
%else
    mov al, 0x66
    call wj_emit1
    mov eax, 0x04148941
    call wj_emit4
%endif
    jmp .bc_loop

.op_mem_size:
    cmp r12, r13
    jae .fail
    inc r12
%ifdef AARCH64
    A64 "ldr w8, [x23, #48]", "str x8, [x28, #-8]!"
%else
    mov eax, 0x30468B41         ; mov eax, [r14 + WI_MEM_PAGES]
    call wj_emit4
    mov al, 0x50
    call wj_emit1
%endif
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_mem_grow:
    cmp r12, r13
    jae .fail
    inc r12
    ; mov esi, [rsp]; mov rdi, r14; call wj_rt_mem_grow; mov [rsp], rax
%ifdef AARCH64
    A64 "ldr w1, [x28]", "mov x0, x23"
%else
    mov al, 0x8B
    call wj_emit1
    mov al, 0x34
    call wj_emit1
    mov al, 0x24
    call wj_emit1
    mov al, 0x4C
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xF7
    call wj_emit1
%endif
    lea rax, [rel wj_rt_mem_grow]
    call wj_emit_call_abs
%ifdef AARCH64
    A64 "str x8, [x28]"
%else
    mov eax, 0x24048948
    call wj_emit4
%endif
    jmp .bc_loop

; ---- 0xFC Prefix (Saturating Truncations 0..7 + Bulk Memory 8..11) ----
.op_fc_prefix:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, 8
    jb .fc_chk_un
    cmp eax, 9
    je .fc_data_drop
    cmp eax, 11
    ja .fail
    cmp dword [rbx + WC_SP_DEPTH], 3
    jl .fail
    cmp eax, 8
    je .fc_mem_init
    cmp eax, 10
    je .fc_mem_copy
    jmp .fc_mem_fill
.fc_chk_un:
    cmp dword [rbx + WC_SP_DEPTH], 1
    jl .fail
    cmp eax, 0
    je .fc_tsat_f32_s32
    cmp eax, 1
    je .fc_tsat_f32_u32
    cmp eax, 2
    je .fc_tsat_f64_s32
    cmp eax, 3
    je .fc_tsat_f64_u32
    cmp eax, 4
    je .fc_tsat_f32_s64
    cmp eax, 5
    je .fc_tsat_f32_u64
    cmp eax, 6
    je .fc_tsat_f64_s64
    jmp .fc_tsat_f64_u64

.fc_tsat_f32_s32:
    lea rax, [rel wj_rt_tsat_f32_s32]
    call wj_emit_unary_helper
    jmp .bc_loop
.fc_tsat_f32_u32:
    lea rax, [rel wj_rt_tsat_f32_u32]
    call wj_emit_unary_helper
    jmp .bc_loop
.fc_tsat_f64_s32:
    lea rax, [rel wj_rt_tsat_f64_s32]
    call wj_emit_unary_helper
    jmp .bc_loop
.fc_tsat_f64_u32:
    lea rax, [rel wj_rt_tsat_f64_u32]
    call wj_emit_unary_helper
    jmp .bc_loop
.fc_tsat_f32_s64:
    lea rax, [rel wj_rt_tsat_f32_s64]
    call wj_emit_unary_helper
    jmp .bc_loop
.fc_tsat_f32_u64:
    lea rax, [rel wj_rt_tsat_f32_u64]
    call wj_emit_unary_helper
    jmp .bc_loop
.fc_tsat_f64_s64:
    lea rax, [rel wj_rt_tsat_f64_s64]
    call wj_emit_unary_helper
    jmp .bc_loop
.fc_tsat_f64_u64:
    lea rax, [rel wj_rt_tsat_f64_u64]
    call wj_emit_unary_helper
    jmp .bc_loop

.fc_mem_copy:
    lea rcx, [r12 + 2]
    cmp rcx, r13
    ja .fail
    add r12, 2
    ; pop rcx (n); pop rdx (src); pop rsi (dst); mov rdi, r14; call wj_rt_mem_copy
%ifdef AARCH64
    A64 "ldp x3, x2, [x28], #16", "ldr x1, [x28], #8", "mov x0, x23"
%else
    mov al, 0x59
    call wj_emit1
    mov al, 0x5A
    call wj_emit1
    mov al, 0x5E
    call wj_emit1
    mov al, 0x4C
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xF7
    call wj_emit1
%endif
    lea rax, [rel wj_rt_mem_copy]
    call wj_emit_call_abs
    ; test eax, eax; jnz trap = 85 C0 0F 85 <rel32>
%ifdef AARCH64
    A64 "cbz w8, .+8"
%else
    mov eax, 0x850FC085
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    sub dword [rbx + WC_SP_DEPTH], 3
    jmp .bc_loop

.fc_mem_fill:
    cmp r12, r13
    jae .fail
    inc r12
    ; pop rcx (n); pop rdx (val); pop rsi (dst); mov rdi, r14; call wj_rt_mem_fill
%ifdef AARCH64
    A64 "ldp x3, x2, [x28], #16", "ldr x1, [x28], #8", "mov x0, x23"
%else
    mov al, 0x59
    call wj_emit1
    mov al, 0x5A
    call wj_emit1
    mov al, 0x5E
    call wj_emit1
    mov al, 0x4C
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xF7
    call wj_emit1
%endif
    lea rax, [rel wj_rt_mem_fill]
    call wj_emit_call_abs
%ifdef AARCH64
    A64 "cbz w8, .+8"
%else
    mov eax, 0x850FC085
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    sub dword [rbx + WC_SP_DEPTH], 3
    jmp .bc_loop

.fc_mem_init:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32            ; data_idx
    test rdx, rdx
    jz .fail
    mov r10d, eax
    mov rdi, rdx
    mov rsi, r13
    call wj_read_u32            ; mem_idx
    test rdx, rdx
    jz .fail
    mov r12, rdx
%ifdef AARCH64
    A64 "ldp x4, x3, [x28], #16", "ldr x2, [x28], #8", "mov x0, x23"
    mov eax, r10d
    mov ecx, 1
    call wj_emit_imm
%else
    ; pop r8 (n); pop rcx (src); pop rdx (dst); mov rdi, r14; mov esi, data_idx; call wj_rt_mem_init
    mov al, 0x41
    call wj_emit1
    mov al, 0x58                ; pop r8
    call wj_emit1
    mov al, 0x59                ; pop rcx
    call wj_emit1
    mov al, 0x5A                ; pop rdx
    call wj_emit1
    mov al, 0x4C
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xF7                ; mov rdi, r14
    call wj_emit1
    mov al, 0xBE                ; mov esi, data_idx
    call wj_emit1
    mov eax, r10d
    call wj_emit4
%endif
    lea rax, [rel wj_rt_mem_init]
    call wj_emit_call_abs
%ifdef AARCH64
    A64 "cbz w8, .+8"
%else
    mov eax, 0x850FC085
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
    sub dword [rbx + WC_SP_DEPTH], 3
    jmp .bc_loop

.fc_data_drop:
    mov rdi, r12
    mov rsi, r13
    call wj_read_u32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r10d, eax
%ifdef AARCH64
    A64 "mov x0, x23"
    mov eax, r10d
    mov ecx, 1
    call wj_emit_imm
%else
    mov al, 0x4C
    call wj_emit1
    mov al, 0x89
    call wj_emit1
    mov al, 0xF7
    call wj_emit1
    mov al, 0xBE
    call wj_emit1
    mov eax, r10d
    call wj_emit4
%endif
    lea rax, [rel wj_rt_data_drop]
    call wj_emit_call_abs
%ifdef AARCH64
    A64 "cbz w8, .+8"
%else
    mov eax, 0x850FC085
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
%else
    xor eax, eax
    call wj_emit4
%endif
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
%ifdef AARCH64
    mov eax, eax
    mov ecx, 8
    call wj_emit_imm
    A64 "str x8, [x28, #-8]!"
%else
    push rax
    mov al, 0xB8
    call wj_emit1
    pop rax
    call wj_emit4
    mov al, 0x50
    call wj_emit1
%endif
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.c_zero:
%ifdef AARCH64
    A64 "str xzr, [x28, #-8]!"
%else
    mov al, 0x6A
    call wj_emit1
    xor eax, eax
    call wj_emit1
%endif
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i64_const:
    mov rdi, r12
    mov rsi, r13
    call wj_read_i64
    test rdx, rdx
    jz .fail
    mov r12, rdx
%ifdef AARCH64
    mov ecx, 8
    call wj_emit_imm
    A64 "str x8, [x28, #-8]!"
%else
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0xB8
    call wj_emit1
    pop rax
    call wj_emit8
    mov al, 0x50
    call wj_emit1
%endif
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_f32_const:
    lea rcx, [r12 + 4]
    cmp rcx, r13
    ja .fail
    mov eax, [r12]
    mov r12, rcx
%ifdef AARCH64
    mov eax, eax
    mov ecx, 8
    call wj_emit_imm
    A64 "str x8, [x28, #-8]!"
%else
    push rax
    mov al, 0xB8
    call wj_emit1
    pop rax
    call wj_emit4
    mov al, 0x50
    call wj_emit1
%endif
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_f64_const:
    lea rcx, [r12 + 8]
    cmp rcx, r13
    ja .fail
    mov rax, [r12]
    mov r12, rcx
%ifdef AARCH64
    mov ecx, 8
    call wj_emit_imm
    A64 "str x8, [x28, #-8]!"
%else
    push rax
    mov al, 0x48
    call wj_emit1
    mov al, 0xB8
    call wj_emit1
    pop rax
    call wj_emit8
    mov al, 0x50
    call wj_emit1
%endif
    inc dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- Comparisons ----
.op_i32_eqz:
%ifdef AARCH64
    A64 "ldr w8, [x28]", "cmp w8, #0", "cset x8, eq", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_eqz]
    mov ecx, 13
    call wj_emit_bytes
%endif
    jmp .bc_loop

.op_i32_cmp_range:
    sub al, 0x46
    lea rsi, [rel .setcc_tbl]
    movzx eax, byte [rsi + rax]
    call wj_emit_i32_cmp
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i64_eqz:
%ifdef AARCH64
    A64 "ldr x8, [x28]", "cmp x8, #0", "cset x8, eq", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_eqz]
    mov ecx, 14
    call wj_emit_bytes
%endif
    jmp .bc_loop

.op_i64_cmp_range:
    sub al, 0x51
    lea rsi, [rel .setcc_tbl]
    movzx eax, byte [rsi + rax]
    call wj_emit_i64_cmp
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.setcc_tbl:
    db 0x94, 0x95, 0x9C, 0x92, 0x9F, 0x97, 0x9E, 0x96, 0x9D, 0x93

.op_f32_eq:
%ifdef AARCH64
    A64 "ldr s1, [x28], #8", "ldr s0, [x28]", "fcmp s0, s1", "cset x8, eq", "str x8, [x28]"
%else
    lea rsi, [rel wj_f32_eq]
    mov ecx, 29
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_ne:
%ifdef AARCH64
    A64 "ldr s1, [x28], #8", "ldr s0, [x28]", "fcmp s0, s1", "cset x8, ne", "str x8, [x28]"
%else
    lea rsi, [rel wj_f32_ne]
    mov ecx, 29
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_lt:
%ifdef AARCH64
    A64 "ldr s1, [x28], #8", "ldr s0, [x28]", "fcmp s0, s1", "cset x8, mi", "str x8, [x28]"
%else
    lea rsi, [rel wj_f32_lt]
    mov ecx, 24
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_gt:
%ifdef AARCH64
    A64 "ldr s1, [x28], #8", "ldr s0, [x28]", "fcmp s0, s1", "cset x8, gt", "str x8, [x28]"
%else
    lea rsi, [rel wj_f32_gt]
    mov ecx, 24
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_le:
%ifdef AARCH64
    A64 "ldr s1, [x28], #8", "ldr s0, [x28]", "fcmp s0, s1", "cset x8, ls", "str x8, [x28]"
%else
    lea rsi, [rel wj_f32_le]
    mov ecx, 24
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_ge:
%ifdef AARCH64
    A64 "ldr s1, [x28], #8", "ldr s0, [x28]", "fcmp s0, s1", "cset x8, ge", "str x8, [x28]"
%else
    lea rsi, [rel wj_f32_ge]
    mov ecx, 24
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_f64_eq:
%ifdef AARCH64
    A64 "ldr d1, [x28], #8", "ldr d0, [x28]", "fcmp d0, d1", "cset x8, eq", "str x8, [x28]"
%else
    lea rsi, [rel wj_f64_eq]
    mov ecx, 30
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_ne:
%ifdef AARCH64
    A64 "ldr d1, [x28], #8", "ldr d0, [x28]", "fcmp d0, d1", "cset x8, ne", "str x8, [x28]"
%else
    lea rsi, [rel wj_f64_ne]
    mov ecx, 30
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_lt:
%ifdef AARCH64
    A64 "ldr d1, [x28], #8", "ldr d0, [x28]", "fcmp d0, d1", "cset x8, mi", "str x8, [x28]"
%else
    lea rsi, [rel wj_f64_lt]
    mov ecx, 25
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_gt:
%ifdef AARCH64
    A64 "ldr d1, [x28], #8", "ldr d0, [x28]", "fcmp d0, d1", "cset x8, gt", "str x8, [x28]"
%else
    lea rsi, [rel wj_f64_gt]
    mov ecx, 25
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_le:
%ifdef AARCH64
    A64 "ldr d1, [x28], #8", "ldr d0, [x28]", "fcmp d0, d1", "cset x8, ls", "str x8, [x28]"
%else
    lea rsi, [rel wj_f64_le]
    mov ecx, 25
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_ge:
%ifdef AARCH64
    A64 "ldr d1, [x28], #8", "ldr d0, [x28]", "fcmp d0, d1", "cset x8, ge", "str x8, [x28]"
%else
    lea rsi, [rel wj_f64_ge]
    mov ecx, 25
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- i32 Arithmetic ----
.op_i32_clz:
    lea rax, [rel wj_rt_i32_clz]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_i32_ctz:
    lea rax, [rel wj_rt_i32_ctz]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_i32_popcnt:
    lea rax, [rel wj_rt_i32_popcnt]
    call wj_emit_unary_helper
    jmp .bc_loop

.op_i32_add:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "add w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_add]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_sub:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "sub w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_sub]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_mul:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "mul w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_mul]
    mov ecx, 11
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_and:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "and w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_and]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_or:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "orr w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_or]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_xor:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "eor w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_xor]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_shl:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "lsl w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_shl]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_shr_s:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "asr w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_shr_s]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_shr_u:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "lsr w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_shr_u]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_rotl:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "neg w3, w3", "ror w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_rotl]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i32_rotr:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "ror w8, w8, w3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_rotr]
    mov ecx, 10
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i32_div_s:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "cbnz w3, .+8"
%else
    mov eax, 0x24048B59
    call wj_emit4
    mov eax, 0x840FC985
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
        A64 "mov w2, #0x80000000", "cmp w8, w2", "ccmn w3, #1, #0, eq", "b.ne .+8"
%else
    xor eax, eax
    call wj_emit4
    mov al, 0x3D
    call wj_emit1
    mov eax, 0x80000000
    call wj_emit4
    mov eax, 0xF9830975
    call wj_emit4
    mov eax, 0x840FFF
    call wj_emit1
    mov al, 0x0F
    call wj_emit1
    mov al, 0x84
    call wj_emit1
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
        A64 "sdiv w8, w8, w3", "str x8, [x28]"
%else
    xor eax, eax
    call wj_emit4
    mov eax, 0x89F9F799
    call wj_emit4
    mov al, 0xC0
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i32_div_u:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "cbnz w3, .+8"
%else
    mov eax, 0x24048B59
    call wj_emit4
    mov eax, 0x840FC985
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
        A64 "udiv w8, w8, w3", "str x8, [x28]"
%else
    xor eax, eax
    call wj_emit4
    mov eax, 0xF1F7D231
    call wj_emit4
    mov al, 0x89
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
    mov eax, 0x24048948
    call wj_emit4
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i32_rem_s:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "cbnz w3, .+8"
%else
    mov eax, 0x24048B59
    call wj_emit4
    mov eax, 0x840FC985
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
        A64 "sdiv w2, w8, w3", "msub w8, w2, w3, w8", "str x8, [x28]"
%else
    xor eax, eax
    call wj_emit4
    mov al, 0x3D
    call wj_emit1
    mov eax, 0x80000000
    call wj_emit4
    mov eax, 0xF9830975
    call wj_emit4
    mov eax, 0x310475FF
    call wj_emit4
    mov eax, 0x05EBD2
    call wj_emit1
    mov al, 0xEB
    call wj_emit1
    mov al, 0x05
    call wj_emit1
    mov eax, 0x89F9F799
    call wj_emit4
    mov al, 0xD2
    call wj_emit1
    mov eax, 0x24148948
    call wj_emit4
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_i32_rem_u:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr w8, [x28]", "cbnz w3, .+8"
%else
    mov eax, 0x24048B59
    call wj_emit4
    mov eax, 0x840FC985
    call wj_emit4
%endif
    mov eax, [rbx + WC_LEN]
    call wj_add_trap_patch
%ifdef AARCH64
        mov eax, A64_B
        call wj_emit4
        A64 "udiv w2, w8, w3", "msub w8, w2, w3, w8", "str x8, [x28]"
%else
    xor eax, eax
    call wj_emit4
    mov eax, 0xF1F7D231
    call wj_emit4
    mov al, 0x89
    call wj_emit1
    mov al, 0xD2
    call wj_emit1
    mov eax, 0x24148948
    call wj_emit4
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- i64 Arithmetic ----
.op_i64_clz:
    lea rax, [rel wj_rt_i64_clz]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_i64_ctz:
    lea rax, [rel wj_rt_i64_ctz]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_i64_popcnt:
    lea rax, [rel wj_rt_i64_popcnt]
    call wj_emit_unary_helper
    jmp .bc_loop

.op_i64_add:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "add x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_add]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_sub:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "sub x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_sub]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_mul:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "mul x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_mul]
    mov ecx, 13
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_div_s:
    lea rax, [rel wj_rt_i64_div_s]
    call wj_emit_bin_trap_helper
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_div_u:
    lea rax, [rel wj_rt_i64_div_u]
    call wj_emit_bin_trap_helper
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_rem_s:
    lea rax, [rel wj_rt_i64_rem_s]
    call wj_emit_bin_trap_helper
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_rem_u:
    lea rax, [rel wj_rt_i64_rem_u]
    call wj_emit_bin_trap_helper
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_and:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "and x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_and]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_or:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "orr x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_or]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_xor:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "eor x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_xor]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_shl:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "lsl x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_shl]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_shr_s:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "asr x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_shr_s]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_shr_u:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "lsr x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_shr_u]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_rotl:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "neg x3, x3", "ror x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_rotl]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_i64_rotr:
%ifdef AARCH64
    A64 "ldr x3, [x28], #8", "ldr x8, [x28]", "ror x8, x8, x3", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_rotr]
    mov ecx, 5
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- f32 Arithmetic ----
.op_f32_abs:
%ifdef AARCH64
    A64 "ldr w8, [x28]", "and w8, w8, #0x7fffffff", "str x8, [x28]"
%else
    lea rsi, [rel wj_f32_abs]
    mov ecx, 14
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_f32_neg:
%ifdef AARCH64
    A64 "ldr w8, [x28]", "eor w8, w8, #0x80000000", "str x8, [x28]"
%else
    lea rsi, [rel wj_f32_neg]
    mov ecx, 14
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_f32_ceil:
    lea rax, [rel wj_rt_f32_ceil]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_f32_floor:
    lea rax, [rel wj_rt_f32_floor]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_f32_trunc:
    lea rax, [rel wj_rt_f32_trunc]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_f32_nearest:
    lea rax, [rel wj_rt_f32_nearest]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_f32_sqrt:
%ifdef AARCH64
    A64 "ldr s0, [x28]", "fsqrt s0, s0", "str d0, [x28]"
%else
    lea rsi, [rel wj_f32_sqrt]
    mov ecx, 10
    call wj_emit_bytes
%endif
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
    lea rax, [rel wj_rt_f32_min]
    call wj_emit_bin_helper
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_max:
    lea rax, [rel wj_rt_f32_max]
    call wj_emit_bin_helper
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f32_copysign:
%ifdef AARCH64
    A64 "ldr x2, [x28], #8", "ldr w8, [x28]", "and w8, w8, #0x7fffffff", "and w2, w2, #0x80000000", "orr w8, w8, w2", "str x8, [x28]"
%else
    lea rsi, [rel wj_f32_copysign]
    mov ecx, 21
    call wj_emit_bytes
%endif
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

; ---- f64 Arithmetic & Conversions ----
.op_f64_abs:
%ifdef AARCH64
    A64 "ldr x8, [x28]", "and x8, x8, #0x7fffffffffffffff", "str x8, [x28]"
%else
    lea rsi, [rel wj_f64_abs]
    mov ecx, 14
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_f64_neg:
%ifdef AARCH64
    A64 "ldr x8, [x28]", "eor x8, x8, #0x8000000000000000", "str x8, [x28]"
%else
    lea rsi, [rel wj_f64_neg]
    mov ecx, 14
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_f64_ceil:
    lea rax, [rel wj_rt_f64_ceil]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_f64_floor:
    lea rax, [rel wj_rt_f64_floor]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_f64_trunc:
    lea rax, [rel wj_rt_f64_trunc]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_f64_nearest:
    lea rax, [rel wj_rt_f64_nearest]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_f64_sqrt:
%ifdef AARCH64
    A64 "ldr d0, [x28]", "fsqrt d0, d0", "str d0, [x28]"
%else
    lea rsi, [rel wj_f64_sqrt]
    mov ecx, 10
    call wj_emit_bytes
%endif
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
    lea rax, [rel wj_rt_f64_min]
    call wj_emit_bin_helper
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_max:
    lea rax, [rel wj_rt_f64_max]
    call wj_emit_bin_helper
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop
.op_f64_copysign:
    lea rax, [rel wj_rt_f64_copysign]
    call wj_emit_bin_helper
    dec dword [rbx + WC_SP_DEPTH]
    jmp .bc_loop

.op_wrap32:
%ifdef AARCH64
    A64 "ldr w8, [x28]", "str x8, [x28]"
%else
    lea rsi, [rel wj_wrap32]
    mov ecx, 7
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_sext32:
%ifdef AARCH64
    A64 "ldrsw x8, [x28]", "str x8, [x28]"
%else
    lea rsi, [rel wj_sext32]
    mov ecx, 8
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_trunc_f32_s32:
    lea rax, [rel wj_rt_trunc_f32_s32]
    call wj_emit_unary_trap_helper
    jmp .bc_loop
.op_trunc_f32_u32:
    lea rax, [rel wj_rt_trunc_f32_u32]
    call wj_emit_unary_trap_helper
    jmp .bc_loop
.op_trunc_s32:
    lea rax, [rel wj_rt_trunc_f64_s32]
    call wj_emit_unary_trap_helper
    jmp .bc_loop
.op_trunc_u32:
    lea rax, [rel wj_rt_trunc_f64_u32]
    call wj_emit_unary_trap_helper
    jmp .bc_loop
.op_trunc_f32_s64:
    lea rax, [rel wj_rt_trunc_f32_s64]
    call wj_emit_unary_trap_helper
    jmp .bc_loop
.op_trunc_f32_u64:
    lea rax, [rel wj_rt_trunc_f32_u64]
    call wj_emit_unary_trap_helper
    jmp .bc_loop
.op_trunc_s64:
    lea rax, [rel wj_rt_trunc_f64_s64]
    call wj_emit_unary_trap_helper
    jmp .bc_loop
.op_trunc_u64:
    lea rax, [rel wj_rt_trunc_f64_u64]
    call wj_emit_unary_trap_helper
    jmp .bc_loop
.op_cvtsi32_f32:
%ifdef AARCH64
    A64 "ldr w8, [x28]", "scvtf s0, w8", "str d0, [x28]"
%else
    lea rsi, [rel wj_cvtsi32_f32]
    mov ecx, 10
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_cvtu32_f32:
%ifdef AARCH64
    A64 "ldr w8, [x28]", "ucvtf s0, w8", "str d0, [x28]"
%else
    lea rsi, [rel wj_cvtu32_f32]
    mov ecx, 13
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_cvtsi64_f32:
%ifdef AARCH64
    A64 "ldr x8, [x28]", "scvtf s0, x8", "str d0, [x28]"
%else
    lea rsi, [rel wj_cvtsi64_f32]
    mov ecx, 11
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_cvtu64_f32:
    lea rax, [rel wj_rt_f32_cvt_u64]
    call wj_emit_unary_helper
    jmp .bc_loop
.op_demote_f64:
%ifdef AARCH64
    A64 "ldr d0, [x28]", "fcvt s0, d0", "str d0, [x28]"
%else
    lea rsi, [rel wj_demote_f64]
    mov ecx, 10
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_promote_f32:
%ifdef AARCH64
    A64 "ldr s0, [x28]", "fcvt d0, s0", "str d0, [x28]"
%else
    lea rsi, [rel wj_promote_f32]
    mov ecx, 10
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_i32_ext8_s:
%ifdef AARCH64
    A64 "ldrsb w8, [x28]", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_ext8_s]
    mov ecx, 10
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_i32_ext16_s:
%ifdef AARCH64
    A64 "ldrsh w8, [x28]", "str x8, [x28]"
%else
    lea rsi, [rel wj_i32_ext16_s]
    mov ecx, 10
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_i64_ext8_s:
%ifdef AARCH64
    A64 "ldrsb x8, [x28]", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_ext8_s]
    mov ecx, 9
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_i64_ext16_s:
%ifdef AARCH64
    A64 "ldrsh x8, [x28]", "str x8, [x28]"
%else
    lea rsi, [rel wj_i64_ext16_s]
    mov ecx, 9
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_cvtsi32_f64:
%ifdef AARCH64
    A64 "ldr w8, [x28]", "scvtf d0, w8", "str d0, [x28]"
%else
    lea rsi, [rel wj_cvtsi32_f64]
    mov ecx, 10
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_cvtu32_f64:
%ifdef AARCH64
    A64 "ldr w8, [x28]", "ucvtf d0, w8", "str d0, [x28]"
%else
    lea rsi, [rel wj_cvtu32_f64]
    mov ecx, 13
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_cvtsi64_f64:
%ifdef AARCH64
    A64 "ldr x8, [x28]", "scvtf d0, x8", "str d0, [x28]"
%else
    lea rsi, [rel wj_cvtsi64_f64]
    mov ecx, 11
    call wj_emit_bytes
%endif
    jmp .bc_loop
.op_cvtu64_f64:
    lea rax, [rel wj_rt_f64_cvt_u64]
    call wj_emit_unary_helper
    jmp .bc_loop

; --------------------------------------------------------------------
; Function Epilogue & Trap Epilogue
; --------------------------------------------------------------------
.fn_done:
    cmp dword [rbx + WC_ERR], 0
    jne .fail
    cmp dword [rbx + WC_UNREACH], 0
    jne .emit_epilogue
    cmp dword [rbx + WC_FN_RES_ARITY], 0
    je .ft_void
%ifdef AARCH64
    A64 "ldr x8, [x28], #8"
%else
    mov al, 0x58
    call wj_emit1
%endif
    jmp .ft_ok
.ft_void:
%ifdef AARCH64
    A64 "mov x8, #0"
%else
    mov al, 0x31
    call wj_emit1
    mov al, 0xC0
    call wj_emit1
%endif
.ft_ok:
%ifdef AARCH64
    A64 "mov w2, #0"
%else
    mov al, 0x31
    call wj_emit1
    mov al, 0xD2
    call wj_emit1
%endif

.emit_epilogue:
    mov r10d, [rbx + WC_LEN]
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
%ifdef AARCH64
    A64 "mov x28, x20", "ldp x24, x20, [x28], #16", "ldr x30, [x28], #8", "ret"
%else
    mov eax, 0x5DEC8948
    call wj_emit4
    mov al, 0xC3
    call wj_emit1
%endif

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
%ifdef AARCH64
    A64 "mov w2, #1", "mov x8, #0", "mov x28, x20", "ldp x24, x20, [x28], #16", "ldr x30, [x28], #8", "ret"
%else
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
%endif

.fin_ok:
    cmp dword [rbx + WC_ERR], 0
    jne .fail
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
; Strict W^X: maps RW -> emits trampolines + x86-64+SSE2 -> patches calls -> mprotect RX.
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

    mov r14, rdi

    ; Allocate CompilerCtx on heap (demand-paged anonymous mmap)
    mov rdi, WC_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail_no_ctx
    mov rbx, rax

    ; Free any prior JIT code on this module
    cmp qword [r14 + WI_JIT_CODE_PTR], 0
    je .alloc_buf
    mov rdi, r14
    call wasm_jit_free_module

.alloc_buf:
    ; Step 1: Allocate demand-paged code buffer strictly PROT_READ | PROT_WRITE (NEVER W+X!)
    xor edi, edi
    mov rsi, WJIT_BUF_CAP
    mov edx, PROT_RW
    mov ecx, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .fail_early

    mov r15, rax
    mov [r14 + WI_JIT_CODE_PTR], r15
    mov qword [r14 + WI_JIT_CODE_CAP], WJIT_BUF_CAP
    lea rdi, [r14 + WI_JIT_FUNCS]
    mov esi, WASM_MAX_FUNCS * WJF_SIZE
    call mem_zero

    mov [rbx + WC_MOD], r14
    mov [rbx + WC_CODE], r15
    mov dword [rbx + WC_LEN], 0
    mov dword [rbx + WC_CALL_CNT], 0

    ; Step 2a: Emit native trampolines for all imported functions (0 .. WI_IMPORT_FUNC_CNT - 1)
    xor r12d, r12d
.imp_loop:
    cmp r12d, [r14 + WI_IMPORT_FUNC_CNT]
    jae .def_loop
    mov edi, r12d
    call wj_emit_import_trampoline
    inc r12d
    jmp .imp_loop

    ; Step 2b: Compile every defined function (WI_IMPORT_FUNC_CNT .. WI_FUNC_CNT - 1)
.def_loop:
    cmp r12d, [r14 + WI_FUNC_CNT]
    jae .resolve_calls
    mov edi, r12d
    call wj_compile_func
    inc r12d
    jmp .def_loop

    ; Step 3: Resolve internal `call rel32` patches (including calls to import trampolines!)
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
    xor r13d, r13d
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

    ; Step 4: Strict W^X flip to PROT_READ | PROT_EXEC (ZERO RWX!)
    mov rdi, r15
    mov rsi, WJIT_BUF_CAP
    mov edx, PROT_RX
    call sys_mprotect
    test rax, rax
    js .none_compiled

    mov eax, [rbx + WC_LEN]
    mov [r14 + WI_JIT_CODE_LEN], eax
    mov [r14 + WI_JIT_COMPILED], r13d

    mov eax, r13d
    add [rel g_wasm_jit_compiled_cnt], rax
    mov eax, [rbx + WC_LEN]
    add [rel g_wasm_jit_total_bytes], rax

    ; Step 5: Register compiled exported functions with DevTools F12 JIT tab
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
    mov rdi, rbx
    mov rsi, WC_SIZE
    call mem_free_pages
    mov eax, r13d
    jmp .epilogue

.none_compiled:
    mov rdi, r14
    call wasm_jit_free_module
.fail_early:
    mov rdi, rbx
    mov rsi, WC_SIZE
    call mem_free_pages
.fail_no_ctx:
    xor eax, eax
.epilogue:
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
    sub rsp, 56
    mov [rbp - 48], r9
    mov [rbp - 56], r8
    mov [rbp - 64], rsi
    mov [rbp - 80], rdx
    mov [rbp - 88], rcx
    mov [rbp - 96], r10

    mov r14, rdi
    mov dword [r14 + WI_EXIT_FLAG], 0
    call sys_now_us
    mov [rbp - 72], rax

    mov rbx, rsp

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
    mov r12, [r14 + WI_MEM_PTR]
    mov r13, [r14 + WI_MEM_LEN]
    mov rax, [rbp - 96]
    call rax

    mov rsp, rbx
    mov r12, rax
    mov r13d, edx

    call sys_now_us
    sub rax, [rbp - 72]
    mov r9, [rbp - 48]
    lock inc qword [r9 + WJF_CALL_COUNT]
    mov [r9 + WJF_LAST_US], rax
    mov [rel g_wasm_jit_last_us], rax

    ; Check clean WASI proc_exit first!
    cmp dword [r14 + WI_EXIT_FLAG], 0
    je .chk_trap
    mov r8, [rbp - 56]
    test r8, r8
    jz .ret_ok
    mov eax, [r14 + WI_EXIT_CODE]
    movsxd rax, eax
    mov [r8], rax
    jmp .ret_ok

.chk_trap:
    test r13d, r13d
    jnz .fallback

    mov r8, [rbp - 56]
    test r8, r8
    jz .ret_ok
    mov rax, [rbp - 64]
    shl eax, 5
    mov ecx, [r14 + WI_FUNCS + rax + WF_TYPE_IDX]
    shl ecx, 5
    lea r10, [r14 + WI_TYPES + rcx]
    cmp dword [r10 + WT_RES_CNT], 0
    je .ret_zero
    cmp byte [r10 + WT_FIRST_RESULT], 0x7F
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

    mov edi, edx
    mov esi, ecx
    lea rdx, [rel .row_worker]
    mov rcx, rsp
    call threads_parallel_for

    add rsp, WPR_SIZE
    pop rbp
    ret

.row_worker:
    push rbx
    sub rsp, 80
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
    add ecx, 2
    mov rdi, [rbx + WPR_MOD]
    mov esi, [rbx + WPR_FN_IDX]
    mov rdx, rsp
    lea r8, [rsp + 64]
    call wasm_jit_call
    add rsp, 80
    pop rbx
    ret
