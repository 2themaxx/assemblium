; src/js/wasm.asm - Pure x86-64 WebAssembly (wasm32 + Bulk Memory + Sign-Ext + Sat-FP) Runtime
; Binary decoder + multi-MB PROT_NONE guard-paged linear memory + WASI import dispatch +
; stack-machine interpreter + direct wasm_run_file runner.
; Zero libc, zero external libraries.

%include "syscall.inc"
%include "abi.inc"

extern sys_mmap, sys_mprotect, sys_munmap, sys_openat, sys_fstat, sys_close, sys_read_full
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero, mem_set
extern str_eq
extern wasm_jit_compile_module, wasm_jit_call, wasm_jit_free_module
extern wasi_init_env, wasi_set_fb_target, wasi_dispatch_import

; ============================================================================
; Constants & WasmInstance Layout (483328 bytes = 118 pages, demand-paged)
; Must match src/js/wasm_jit.asm and src/js/wasi.asm exactly!
; ============================================================================
%define WASM_PAGE_SIZE      65536
%define WASM_MAX_PAGES      1024                    ; 64 MB max linear memory
%define WASM_MEM_MMAP_CAP   (WASM_MAX_PAGES * WASM_PAGE_SIZE)
%define WASM_MEM_GUARD_CAP  (WASM_MEM_MMAP_CAP + 4 * 1024 * 1024) ; 64 MB + 4 MB PROT_NONE guard

%define WASM_MAX_TYPES      256
%define WASM_MAX_PARAMS     1024
%define WASM_MAX_RESULTS    256
%define WASM_MAX_FUNCS      4096
%define WASM_MAX_GLOBALS    256
%define WASM_MAX_EXPORTS    256
%define WASM_MAX_IMPORTS    128
%define WASM_MAX_TABLE      2048
%define WASM_MAX_DATASEGS   64
%define WASM_VSTACK_CAP     8192
%define WASM_LOCALS_CAP     8192
%define WASM_CSTACK_CAP     1024
%define WASM_FRAMES_CAP     512
%define WASM_STEP_BUDGET    2000000000

; WasmType (32 bytes, shift 5)
%define WT_PARAM_CNT        0
%define WT_RES_CNT          4
%define WT_PARAMS_PTR       8           ; qword: pointer into WI_RAW_PTR
%define WT_RESULTS_PTR      16          ; qword: pointer into WI_RAW_PTR
%define WT_FIRST_RESULT     24          ; byte: results[0] valtype (or 0 if void)
%define WT_SIZE             32

; WasmFunc (32 bytes, shift 5)
%define WF_TYPE_IDX         0           ; dword
%define WF_LOCAL_CNT        4           ; dword (extra non-param locals; or imp_idx for imports)
%define WF_CODE_PTR         8           ; qword (0 for imported functions)
%define WF_CODE_END         16          ; qword
%define WF_TOTAL_LOCALS     24          ; dword (param_cnt + local_cnt)
%define WF_RES_ARITY        28          ; dword (0..4)
%define WF_SIZE             32

; WasmGlobal (16 bytes, shift 4)
%define WG_VAL              0           ; qword
%define WG_TYPE             8           ; byte
%define WG_MUT              9           ; byte
%define WG_SIZE             16

; WasmExport (32 bytes, shift 5)
%define WE_NAME_PTR         0           ; qword
%define WE_NAME_LEN         8           ; dword
%define WE_KIND             12          ; dword (0=func, 1=table, 2=mem, 3=global)
%define WE_IDX              16          ; dword
%define WE_SIZE             32

; WasmImport (32 bytes, shift 5)
%define WIMP_MOD_PTR        0           ; qword
%define WIMP_MOD_LEN        8           ; dword
%define WIMP_NAME_LEN       12          ; dword
%define WIMP_NAME_PTR       16          ; qword
%define WIMP_FUNC_IDX       24          ; dword
%define WIMP_PARAM_CNT      28          ; dword
%define WIMP_SIZE           32

; WasmDataSeg (24 bytes)
%define WDS_PTR             0           ; qword
%define WDS_LEN             8           ; dword
%define WDS_DROPPED         12          ; dword (1 if dropped or active-initialized)
%define WDS_PASSIVE         16          ; dword
%define WDS_SIZE            24

; CtrlFrame (32 bytes, shift 5)
%define CL_KIND             0           ; dword: 0=func, 1=block, 2=loop, 3=if
%define CL_RES_ARITY        4           ; dword: 0..4
%define CL_START_PC         8           ; qword
%define CL_STACK_PTR        16          ; qword (vsp_ptr on entry)
%define CL_FRAME_IDX        24          ; dword
%define CL_SIZE             32

; CallFrame (32 bytes, shift 5)
%define CF_FUNC_IDX         0           ; dword
%define CF_CTRL_BASE        4           ; dword
%define CF_RET_PC           8           ; qword
%define CF_CODE_END         16          ; qword
%define CF_LOCALS_PTR       24          ; qword (caller's locals_ptr)
%define CF_SIZE             32

; WasmInstance Header Offsets (0..255)
%define WI_RAW_PTR          0           ; qword
%define WI_RAW_LEN          8           ; qword
%define WI_RAW_CAP          16          ; qword
%define WI_MEM_PTR          24          ; qword
%define WI_MEM_LEN          32          ; qword
%define WI_MEM_CAP          40          ; qword (reserved guard mmap bytes)
%define WI_MEM_PAGES        48          ; dword
%define WI_MEM_MAX_PAGES    52          ; dword
%define WI_HAS_MEM          56          ; dword
%define WI_TYPE_CNT         60          ; dword
%define WI_FUNC_CNT         64          ; dword (imports + defined)
%define WI_GLOBAL_CNT       68          ; dword
%define WI_EXPORT_CNT       72          ; dword
%define WI_CODE_CNT         76          ; dword (defined code bodies)
%define WI_ALLOC_SIZE       80          ; qword
%define WI_CSP              88          ; dword
%define WI_FSP              92          ; dword
%define WI_LOCALS_TOP       96          ; qword
%define WI_JIT_CODE_PTR     104         ; qword
%define WI_JIT_CODE_CAP     112         ; qword
%define WI_JIT_CODE_LEN     120         ; dword
%define WI_JIT_COMPILED     124         ; dword
%define WI_TABLE_LEN        128         ; dword
%define WI_TABLE_MAX        132         ; dword
%define WI_HAS_TABLE        136         ; dword
%define WI_IMPORT_FUNC_CNT  140         ; dword
%define WI_START_FUNC       144         ; dword (-1 if none)
%define WI_DATASEG_CNT      148         ; dword
%define WI_EXIT_FLAG        152         ; dword
%define WI_EXIT_CODE        156         ; dword
%define WI_MEM_GUARD_CAP    160         ; qword

; WasmInstance Array Offsets
%define WI_TYPES            256         ; 256 * 32   = 8192   (256..8447)
%define WI_FUNCS            8448        ; 4096 * 32  = 131072 (8448..139519)
%define WI_GLOBALS          139520      ; 256 * 16   = 4096   (139520..143615)
%define WI_EXPORTS          143616      ; 256 * 32   = 8192   (143616..151807)
%define WI_JIT_FUNCS        151808      ; 4096 * 32  = 131072 (151808..282879)
%define WI_IMPORTS          282880      ; 128 * 32   = 4096   (282880..286975)
%define WI_TABLE            286976      ; 2048 * 4   = 8192   (286976..295167)
%define WI_DATASEGS         295168      ; 64 * 24    = 1536   (295168..296703)
%define WI_VSTACK           303104      ; 8192 * 8   = 65536  (303104..368639)
%define WI_VSTACK_END       368640
%define WI_LOCALS           368640      ; 8192 * 8   = 65536  (368640..434175)
%define WI_LOCALS_END       434176
%define WI_CSTACK           434176      ; 1024 * 32  = 32768  (434176..466943)
%define WI_FRAMES           466944      ; 512 * 32   = 16384  (466944..483327)
%define WI_TOTAL_SIZE       483328      ; 118 * 4096

; ============================================================================
; Value-Stack Helper Macros (r14 = vsp_ptr, rbx = WasmInstance*)
; ============================================================================
%macro VPUSH 1
    lea rcx, [rbx + WI_VSTACK_END]
    cmp r14, rcx
    jae .trap
    mov [r14], %1
    add r14, 8
%endmacro

%macro VPOP1 1
    lea rcx, [rbx + WI_VSTACK + 8]
    cmp r14, rcx
    jb .trap
    sub r14, 8
    mov %1, [r14]
%endmacro

%macro VCHECK1 0
    lea rcx, [rbx + WI_VSTACK + 8]
    cmp r14, rcx
    jb .trap
%endmacro

%macro VCHECK2 0
    lea rcx, [rbx + WI_VSTACK + 16]
    cmp r14, rcx
    jb .trap
%endmacro

section .rodata
s_exp_start:    db "_start"
s_exp_main:     db "main"

align 8
c_f32_i32_min:  dd 0xCF000000           ; -2147483648.0f (-2^31)
c_f32_i32_max:  dd 0x4F000000           ;  2147483648.0f ( 2^31)
c_f32_u32_max:  dd 0x4F800000           ;  4294967296.0f ( 2^32)
c_f32_i64_min:  dd 0xDF000000           ; -9223372036854775808.0f (-2^63)
c_f32_i64_max:  dd 0x5F000000           ;  9223372036854775808.0f ( 2^63)
c_f32_u64_max:  dd 0x5F800000           ;  18446744073709551616.0f ( 2^64)
c_f32_zero:     dd 0x00000000
c_f32_neg1:     dd 0xBF800000           ; -1.0f

align 8
c_f64_i32_min:  dq 0xC1E0000000000000   ; -2147483648.0 (-2^31)
c_f64_i32_minm: dq 0xC1E0000000200000   ; -2147483649.0
c_f64_i32_max:  dq 0x41E0000000000000   ;  2147483648.0 ( 2^31)
c_f64_u32_max:  dq 0x41F0000000000000   ;  4294967296.0 ( 2^32)
c_f64_i64_min:  dq 0xC3E0000000000000   ; -2^63
c_f64_i64_max:  dq 0x43E0000000000000   ;  2^63
c_f64_u64_max:  dq 0x43F0000000000000   ;  2^64
c_f64_zero:     dq 0x0000000000000000
c_f64_neg1:     dq 0xBFF0000000000000   ; -1.0
c_f64_2p52:     dq 0x4330000000000000   ;  2^52

section .text

global wasm_instantiate, wasm_call_export, wasm_get_memory, wasm_free
global wasm_run_file, wasm_mem_grow_helper, wasm_get_instance_stats

; ============================================================================
; LEB128 Decoders
; Calling convention: rdi = cur_ptr, rsi = end_ptr
; Returns: rax = decoded value, rdx = new_ptr (0 on error/EOF)
; ============================================================================
read_u32_leb:
    xor eax, eax
    xor ecx, ecx
.loop:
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
    jmp .loop
.ok:
    mov rdx, rdi
    ret
.err:
    xor edx, edx
    ret

read_i32_leb:
    xor eax, eax
    xor ecx, ecx
.loop:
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
    jmp .loop
.done:
    cmp ecx, 32
    jae .sext64
    test r8d, 0x40
    jz .sext64
    mov r9d, -1
    shl r9d, cl
    or eax, r9d
.sext64:
    movsxd rax, eax
    mov rdx, rdi
    ret
.err:
    xor edx, edx
    ret

read_i64_leb:
    xor eax, eax
    xor ecx, ecx
.loop:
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
    jmp .loop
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
; Internal: wasm_alloc_guard_memory(rbx=WasmInstance*, edi=min_pages, esi=max_pages) -> eax (1=ok, 0=fail)
; Reserves 68 MB PROT_NONE guard region via sys_mmap, then commits [0..min_pages*64KB)
; to PROT_RW via sys_mprotect so out-of-bounds accesses hit real PROT_NONE guard pages!
; ============================================================================
wasm_alloc_guard_memory:
    push r12
    push r13
    mov r12d, edi               ; min_pages
    mov r13d, esi               ; max_pages

    cmp r12d, WASM_MAX_PAGES
    ja .fail
    cmp r13d, WASM_MAX_PAGES
    jbe .max_ok
    mov r13d, WASM_MAX_PAGES
.max_ok:
    cmp r13d, r12d
    jb .fail

    ; Reserve 68 MB virtual space with PROT_NONE (real guard pages!)
    xor edi, edi
    mov rsi, WASM_MEM_GUARD_CAP
    mov edx, PROT_NONE
    mov ecx, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .fail

    mov [rbx + WI_MEM_PTR], rax
    mov qword [rbx + WI_MEM_CAP], WASM_MEM_GUARD_CAP
    mov qword [rbx + WI_MEM_GUARD_CAP], WASM_MEM_GUARD_CAP
    mov [rbx + WI_MEM_PAGES], r12d
    mov [rbx + WI_MEM_MAX_PAGES], r13d
    mov ecx, r12d
    shl rcx, 16
    mov [rbx + WI_MEM_LEN], rcx
    mov dword [rbx + WI_HAS_MEM], 1

    ; Commit active initial pages [0 .. min_pages * 65536) to PROT_RW
    test rcx, rcx
    jz .ok
    mov rdi, rax
    mov rsi, rcx
    mov edx, PROT_RW
    call sys_mprotect
    test rax, rax
    js .fail
.ok:
    mov eax, 1
    pop r13
    pop r12
    ret
.fail:
    xor eax, eax
    pop r13
    pop r12
    ret

; ============================================================================
; wasm_mem_grow_helper(rdi=inst, esi=delta_pages) -> rax (old_pages or -1)
; Commits newly grown pages from PROT_NONE -> PROT_RW via sys_mprotect!
; Called by both interpreter and W^X JIT.
; ============================================================================
wasm_mem_grow_helper:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi               ; delta_pages (u32)
    cmp dword [rbx + WI_HAS_MEM], 0
    je .fail

    mov eax, [rbx + WI_MEM_PAGES] ; old_pages
    mov r13d, eax
    mov ecx, r12d
    lea rdx, [rax + rcx]        ; new_pages (64-bit safe against u32 overflow)
    mov r8d, [rbx + WI_MEM_MAX_PAGES]
    cmp rdx, r8
    ja .fail

    test r12d, r12d
    jz .ret_old

    ; mprotect(mem_ptr + old_pages*65536, delta_pages*65536, PROT_RW)
    mov rdi, [rbx + WI_MEM_PTR]
    mov r8, r13
    shl r8, 16
    add rdi, r8
    mov rsi, r12
    shl rsi, 16
    mov edx, PROT_RW
    push rdx
    call sys_mprotect
    pop rdx
    test rax, rax
    js .fail

    mov eax, r13d
    add eax, r12d
    mov [rbx + WI_MEM_PAGES], eax
    shl rax, 16
    mov [rbx + WI_MEM_LEN], rax

.ret_old:
    mov eax, r13d               ; old page count (zero-extended)
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; wasm_get_instance_stats(rdi=inst, rsi=out_funcs, rdx=out_jit_compiled, rcx=out_jit_bytes)
; ============================================================================
wasm_get_instance_stats:
    test rdi, rdi
    jz .done
    test rsi, rsi
    jz .s1
    mov eax, [rdi + WI_FUNC_CNT]
    mov [rsi], eax
.s1:
    test rdx, rdx
    jz .s2
    mov eax, [rdi + WI_JIT_COMPILED]
    mov [rdx], eax
.s2:
    test rcx, rcx
    jz .done
    mov eax, [rdi + WI_JIT_CODE_LEN]
    mov [rcx], eax
.done:
    ret

; ============================================================================
; Internal: parse_const_expr_i32(r12=ptr, [rsp+8]=sec_end, rbx=inst) -> eax=val, r12 updated
; Supports i32.const (0x41) and global.get (0x23) followed by end (0x0B).
; ============================================================================
parse_const_expr_i32:
    ; rdi=cur_ptr, rsi=end_ptr, rbx=inst -> rax=val, rdx=new_ptr (0 on err)
    cmp rdi, rsi
    jae .err
    movzx ecx, byte [rdi]
    inc rdi
    cmp cl, 0x41                ; i32.const
    je .c_i32
    cmp cl, 0x23                ; global.get
    je .c_glob
    jmp .err
.c_i32:
    call read_i32_leb
    test rdx, rdx
    jz .err
    mov rdi, rdx
    jmp .c_end
.c_glob:
    call read_u32_leb
    test rdx, rdx
    jz .err
    mov rdi, rdx
    cmp eax, [rbx + WI_GLOBAL_CNT]
    jae .err
    shl eax, 4
    mov rax, [rbx + WI_GLOBALS + rax + WG_VAL]
.c_end:
    cmp rdi, rsi
    jae .err
    cmp byte [rdi], 0x0B
    jne .err
    inc rdi
    mov rdx, rdi
    ret
.err:
    xor edx, edx
    ret

; ============================================================================
; wasm_instantiate(rdi=bytes_ptr, rsi=bytes_len) -> rax = WasmInstance* or 0
; ============================================================================
wasm_instantiate:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    sub rsp, 40                 ; [rsp]=sec_end, [rsp+8]=tmp1, [rsp+16]=tmp2, [rsp+24]=tmp3, [rsp+32]=tmp4

    test rdi, rdi
    jz .fail_early
    cmp rsi, 8
    jb .fail_early

    ; Verify magic "\0asm" (0x6D736100) and version 1
    cmp dword [rdi], 0x6D736100
    jne .fail_early
    cmp dword [rdi + 4], 1
    jne .fail_early

    mov r14, rdi                ; src bytes_ptr
    mov r15, rsi                ; src bytes_len

    ; Allocate WasmInstance struct (zero-initialized, demand-paged anonymous mmap)
    mov rdi, WI_TOTAL_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail_early
    mov rbx, rax
    mov qword [rbx + WI_ALLOC_SIZE], WI_TOTAL_SIZE
    mov dword [rbx + WI_START_FUNC], -1

    ; Copy raw binary into owned pages so caller may free input buffer
    mov rdi, r15
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbx + WI_RAW_PTR], rax
    mov [rbx + WI_RAW_LEN], r15
    lea rcx, [r15 + 4095]
    and rcx, ~4095
    mov [rbx + WI_RAW_CAP], rcx

    mov rdi, rax
    mov rsi, r14
    mov rdx, r15
    call mem_copy

    mov r12, [rbx + WI_RAW_PTR]
    lea r13, [r12 + r15]        ; raw_end
    add r12, 8                  ; skip 8-byte header

    ; --------------------------------------------------------------------
    ; Section Loop
    ; --------------------------------------------------------------------
.sec_loop:
    cmp r12, r13
    jae .parse_done

    movzx ebp, byte [r12]       ; sec_id
    inc r12
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx                ; start of section payload
    lea rcx, [r12 + rax]
    cmp rcx, r13
    ja .fail
    mov [rsp], rcx              ; [rsp] = sec_end

    cmp ebp, 1
    je .sec_type
    cmp ebp, 2
    je .sec_import
    cmp ebp, 3
    je .sec_func
    cmp ebp, 4
    je .sec_table
    cmp ebp, 5
    je .sec_mem
    cmp ebp, 6
    je .sec_global
    cmp ebp, 7
    je .sec_export
    cmp ebp, 8
    je .sec_start
    cmp ebp, 9
    je .sec_elem
    cmp ebp, 10
    je .sec_code
    cmp ebp, 11
    je .sec_data
    ; Section 0 (Custom) and Section 12 (DataCount): advance cleanly
    jmp .sec_next

    ; ---- Section 1: Type ----
.sec_type:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, WASM_MAX_TYPES
    ja .fail
    mov [rbx + WI_TYPE_CNT], eax
    xor r14d, r14d
.type_loop:
    cmp r14d, [rbx + WI_TYPE_CNT]
    jae .sec_next
    cmp r12, [rsp]
    jae .fail
    cmp byte [r12], 0x60        ; functype tag
    jne .fail
    inc r12

    mov eax, r14d
    shl eax, 5
    lea r15, [rbx + WI_TYPES + rax]

    ; Params
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, WASM_MAX_PARAMS
    ja .fail
    mov [r15 + WT_PARAM_CNT], eax
    mov [r15 + WT_PARAMS_PTR], r12
    lea rcx, [r12 + rax]
    cmp rcx, [rsp]
    ja .fail
    add r12, rax

    ; Results
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, WASM_MAX_RESULTS
    ja .fail
    mov [r15 + WT_RES_CNT], eax
    mov [r15 + WT_RESULTS_PTR], r12
    lea rcx, [r12 + rax]
    cmp rcx, [rsp]
    ja .fail
    mov byte [r15 + WT_FIRST_RESULT], 0
    test eax, eax
    jz .tr_done
    mov dl, [r12]
    mov [r15 + WT_FIRST_RESULT], dl
.tr_done:
    add r12, rax

    inc r14d
    jmp .type_loop

    ; ---- Section 2: Import ----
.sec_import:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [rsp + 8], rax          ; import_total_cnt
    xor r14d, r14d              ; loop counter
.imp_loop:
    cmp r14, [rsp + 8]
    jae .sec_next

    ; Module name
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [rsp + 16], r12         ; mod_ptr
    mov [rsp + 24], rax         ; mod_len
    add r12, rax
    cmp r12, [rsp]
    ja .fail

    ; Field name
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [rsp + 32], r12         ; name_ptr
    mov r15, rax                ; name_len
    add r12, rax
    cmp r12, [rsp]
    ja .fail

    ; Import kind byte
    cmp r12, [rsp]
    jae .fail
    movzx eax, byte [r12]
    inc r12
    cmp al, 0                   ; func import
    je .imp_func
    cmp al, 1                   ; table import
    je .imp_table
    cmp al, 2                   ; memory import
    je .imp_mem
    cmp al, 3                   ; global import
    je .imp_glob
    jmp .fail

.imp_func:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb           ; type_idx
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [rbx + WI_TYPE_CNT]
    jae .fail

    mov ecx, [rbx + WI_IMPORT_FUNC_CNT]
    cmp ecx, WASM_MAX_IMPORTS
    jae .fail
    mov edx, [rbx + WI_FUNC_CNT]
    cmp edx, WASM_MAX_FUNCS
    jae .fail

    ; Fill WasmImport entry
    mov r8d, ecx
    shl r8d, 5
    lea r9, [rbx + WI_IMPORTS + r8]
    mov r10, [rsp + 16]
    mov [r9 + WIMP_MOD_PTR], r10
    mov r10d, [rsp + 24]
    mov [r9 + WIMP_MOD_LEN], r10d
    mov r10, [rsp + 32]
    mov [r9 + WIMP_NAME_PTR], r10
    mov [r9 + WIMP_NAME_LEN], r15d
    mov [r9 + WIMP_FUNC_IDX], edx

    ; Lookup WasmType
    mov r10d, eax
    shl r10d, 5
    mov r11d, [rbx + WI_TYPES + r10 + WT_PARAM_CNT]
    mov [r9 + WIMP_PARAM_CNT], r11d
    mov r8d, [rbx + WI_TYPES + r10 + WT_RES_CNT]

    ; Fill WasmFunc entry (WF_CODE_PTR = 0 marks imported function)
    mov r10d, edx
    shl r10d, 5
    lea r9, [rbx + WI_FUNCS + r10]
    mov [r9 + WF_TYPE_IDX], eax
    mov [r9 + WF_LOCAL_CNT], ecx        ; import_idx
    mov qword [r9 + WF_CODE_PTR], 0
    mov qword [r9 + WF_CODE_END], 0
    mov [r9 + WF_TOTAL_LOCALS], r11d
    mov [r9 + WF_RES_ARITY], r8d

    inc dword [rbx + WI_IMPORT_FUNC_CNT]
    inc dword [rbx + WI_FUNC_CNT]
    inc r14d
    jmp .imp_loop

.imp_table:
    cmp r12, [rsp]
    jae .fail
    inc r12                     ; skip elemtype (0x70)
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb           ; flags
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r15d, eax
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb           ; min
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r8d, eax
    mov r9d, WASM_MAX_TABLE
    test r15d, 1
    jz .it_init
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb           ; max
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r9d, eax
.it_init:
    cmp r8d, WASM_MAX_TABLE
    ja .fail
    mov [rbx + WI_TABLE_LEN], r8d
    mov [rbx + WI_TABLE_MAX], r9d
    mov dword [rbx + WI_HAS_TABLE], 1
    xor ecx, ecx
.it_fill:
    cmp ecx, WASM_MAX_TABLE
    jae .it_done
    mov dword [rbx + WI_TABLE + rcx * 4], -1
    inc ecx
    jmp .it_fill
.it_done:
    inc r14d
    jmp .imp_loop

.imp_mem:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb           ; flags
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r15d, eax
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb           ; min_pages
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r8d, eax
    mov r9d, WASM_MAX_PAGES
    test r15d, 1
    jz .im_alloc
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb           ; max_pages
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r9d, eax
.im_alloc:
    mov edi, r8d
    mov esi, r9d
    call wasm_alloc_guard_memory
    test eax, eax
    jz .fail
    inc r14d
    jmp .imp_loop

.imp_glob:
    lea rcx, [r12 + 2]
    cmp rcx, [rsp]
    ja .fail
    mov ecx, [rbx + WI_GLOBAL_CNT]
    cmp ecx, WASM_MAX_GLOBALS
    jae .fail
    shl ecx, 4
    lea r9, [rbx + WI_GLOBALS + rcx]
    mov al, [r12]
    mov [r9 + WG_TYPE], al
    mov al, [r12 + 1]
    mov [r9 + WG_MUT], al
    mov qword [r9 + WG_VAL], 0
    add r12, 2
    inc dword [rbx + WI_GLOBAL_CNT]
    inc r14d
    jmp .imp_loop

    ; ---- Section 3: Function (defined functions appended after imports) ----
.sec_func:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [rsp + 8], rax          ; defined_func_cnt
    mov ecx, [rbx + WI_IMPORT_FUNC_CNT]
    add eax, ecx
    cmp eax, WASM_MAX_FUNCS
    ja .fail
    mov [rbx + WI_FUNC_CNT], eax
    mov r14d, ecx               ; start idx = import_func_cnt
.func_loop:
    cmp r14d, [rbx + WI_FUNC_CNT]
    jae .sec_next
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [rbx + WI_TYPE_CNT]
    jae .fail
    mov ecx, r14d
    shl ecx, 5
    mov [rbx + WI_FUNCS + rcx + WF_TYPE_IDX], eax
    mov edx, eax
    shl edx, 5
    mov r8d, [rbx + WI_TYPES + rdx + WT_RES_CNT]
    mov [rbx + WI_FUNCS + rcx + WF_RES_ARITY], r8d
    inc r14d
    jmp .func_loop

    ; ---- Section 4: Table (funcref) ----
.sec_table:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    test eax, eax
    jz .sec_next
    cmp r12, [rsp]
    jae .fail
    cmp byte [r12], 0x70
    jne .fail
    inc r12
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r14d, eax               ; flags
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r15d, eax               ; min
    cmp r15d, WASM_MAX_TABLE
    ja .fail
    mov eax, WASM_MAX_TABLE
    test r14d, 1
    jz .tbl_init
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, r15d
    jb .fail
    cmp eax, WASM_MAX_TABLE
    jbe .tbl_init
    mov eax, WASM_MAX_TABLE
.tbl_init:
    mov [rbx + WI_TABLE_LEN], r15d
    mov [rbx + WI_TABLE_MAX], eax
    mov dword [rbx + WI_HAS_TABLE], 1
    xor ecx, ecx
.tbl_fill:
    cmp ecx, WASM_MAX_TABLE
    jae .sec_next
    mov dword [rbx + WI_TABLE + rcx * 4], -1
    inc ecx
    jmp .tbl_fill

    ; ---- Section 5: Memory (Guard-Paged 64 MB Virtual Reservation) ----
.sec_mem:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    test eax, eax
    jz .sec_next
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r14d, eax               ; flags
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r15d, eax               ; min_pages
    mov eax, WASM_MAX_PAGES
    test r14d, 1
    jz .mem_alloc
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, r15d
    jb .fail
.mem_alloc:
    mov edi, r15d
    mov esi, eax
    call wasm_alloc_guard_memory
    test eax, eax
    jz .fail
    jmp .sec_next

    ; ---- Section 6: Global ----
.sec_global:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r14d, [rbx + WI_GLOBAL_CNT]
    add eax, r14d
    cmp eax, WASM_MAX_GLOBALS
    ja .fail
    mov [rbx + WI_GLOBAL_CNT], eax
.glob_loop:
    cmp r14d, [rbx + WI_GLOBAL_CNT]
    jae .sec_next
    lea rcx, [r12 + 3]
    cmp rcx, [rsp]
    ja .fail
    mov eax, r14d
    shl eax, 4
    lea r15, [rbx + WI_GLOBALS + rax]
    mov cl, [r12]
    mov [r15 + WG_TYPE], cl
    mov cl, [r12 + 1]
    mov [r15 + WG_MUT], cl
    add r12, 2
    movzx eax, byte [r12]
    inc r12
    cmp al, 0x41                ; i32.const
    je .g_i32
    cmp al, 0x42                ; i64.const
    je .g_i64
    cmp al, 0x43                ; f32.const
    je .g_f32
    cmp al, 0x44                ; f64.const
    je .g_f64
    cmp al, 0x23                ; global.get
    je .g_glob
    jmp .fail
.g_i32:
    mov rdi, r12
    mov rsi, [rsp]
    call read_i32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [r15 + WG_VAL], rax
    jmp .g_end
.g_i64:
    mov rdi, r12
    mov rsi, [rsp]
    call read_i64_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [r15 + WG_VAL], rax
    jmp .g_end
.g_f32:
    lea rcx, [r12 + 4]
    cmp rcx, [rsp]
    ja .fail
    mov eax, [r12]
    mov [r15 + WG_VAL], rax
    add r12, 4
    jmp .g_end
.g_f64:
    lea rcx, [r12 + 8]
    cmp rcx, [rsp]
    ja .fail
    mov rax, [r12]
    mov [r15 + WG_VAL], rax
    add r12, 8
    jmp .g_end
.g_glob:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, r14d
    jae .fail
    shl eax, 4
    mov rax, [rbx + WI_GLOBALS + rax + WG_VAL]
    mov [r15 + WG_VAL], rax
.g_end:
    cmp r12, [rsp]
    jae .fail
    cmp byte [r12], 0x0B
    jne .fail
    inc r12
    inc r14d
    jmp .glob_loop

    ; ---- Section 7: Export ----
.sec_export:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, WASM_MAX_EXPORTS
    ja .fail
    mov [rbx + WI_EXPORT_CNT], eax
    xor r14d, r14d
.exp_loop:
    cmp r14d, [rbx + WI_EXPORT_CNT]
    jae .sec_next
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    lea rcx, [r12 + rax]
    cmp rcx, [rsp]
    ja .fail

    mov edx, r14d
    shl edx, 5
    lea r15, [rbx + WI_EXPORTS + rdx]
    mov [r15 + WE_NAME_PTR], r12
    mov [r15 + WE_NAME_LEN], eax
    add r12, rax

    cmp r12, [rsp]
    jae .fail
    movzx eax, byte [r12]
    mov [r15 + WE_KIND], eax
    inc r12

    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [r15 + WE_IDX], eax
    inc r14d
    jmp .exp_loop

    ; ---- Section 8: Start ----
.sec_start:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    cmp eax, [rbx + WI_FUNC_CNT]
    jae .fail
    mov [rbx + WI_START_FUNC], eax
    jmp .sec_next

    ; ---- Section 9: Element ----
.sec_elem:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r14d, eax               ; seg_cnt
.elem_loop:
    test r14d, r14d
    jz .sec_next
    dec r14d
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    test eax, eax               ; flags == 0 -> active table 0
    jnz .sec_next               ; skip non-MVP elem segments gracefully

    mov rdi, r12
    mov rsi, [rsp]
    call parse_const_expr_i32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r15d, eax               ; table offset

    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [rsp + 8], rax          ; vec_len
    cmp dword [rbx + WI_HAS_TABLE], 0
    je .fail
.elem_vec:
    cmp qword [rsp + 8], 0
    je .elem_loop
    dec qword [rsp + 8]
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, [rbx + WI_FUNC_CNT]
    jae .fail
    cmp r15d, [rbx + WI_TABLE_LEN]
    jae .fail
    mov [rbx + WI_TABLE + r15 * 4], eax
    inc r15d
    jmp .elem_vec

    ; ---- Section 10: Code (maps to WI_FUNCS[import_cnt + i]) ----
.sec_code:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov ecx, [rbx + WI_FUNC_CNT]
    sub ecx, [rbx + WI_IMPORT_FUNC_CNT]
    cmp eax, ecx
    jne .fail
    mov [rbx + WI_CODE_CNT], eax
    xor r14d, r14d
.code_loop:
    cmp r14d, [rbx + WI_CODE_CNT]
    jae .sec_next
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    lea rcx, [r12 + rax]
    cmp rcx, [rsp]
    ja .fail
    mov [rsp + 8], rcx          ; body_end

    mov rdi, r12
    mov rsi, rcx
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov [rsp + 16], rax         ; decl_group_cnt
    xor r15d, r15d              ; total_extra_locals
.loc_loop:
    cmp qword [rsp + 16], 0
    je .loc_done
    dec qword [rsp + 16]
    mov rdi, r12
    mov rsi, [rsp + 8]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp r12, [rsp + 8]
    jae .fail
    inc r12                     ; skip valtype byte
    add r15d, eax
    cmp r15d, 1024
    ja .fail
    jmp .loc_loop
.loc_done:
    mov eax, r14d
    add eax, [rbx + WI_IMPORT_FUNC_CNT]
    shl eax, 5
    lea rdx, [rbx + WI_FUNCS + rax]
    mov [rdx + WF_LOCAL_CNT], r15d
    mov [rdx + WF_CODE_PTR], r12
    mov rcx, [rsp + 8]
    mov [rdx + WF_CODE_END], rcx
    mov eax, [rdx + WF_TYPE_IDX]
    shl eax, 5
    mov eax, [rbx + WI_TYPES + rax + WT_PARAM_CNT]
    add eax, r15d
    mov [rdx + WF_TOTAL_LOCALS], eax

    mov r12, rcx
    inc r14d
    jmp .code_loop

    ; ---- Section 11: Data (active + passive segments for memory.init/data.drop) ----
.sec_data:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r14d, eax               ; seg_cnt
.data_loop:
    test r14d, r14d
    jz .sec_next
    dec r14d
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    cmp eax, 0
    je .data_active
    cmp eax, 1
    je .data_passive
    cmp eax, 2
    jne .fail
    ; flags == 2: explicit memidx (must be 0) then offset expr
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    test eax, eax
    jnz .fail
    mov r12, rdx

.data_active:
    mov rdi, r12
    mov rsi, [rsp]
    call parse_const_expr_i32
    test rdx, rdx
    jz .fail
    mov r12, rdx
    mov r15d, eax               ; dst_offset (u32)

    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    lea rcx, [r12 + rax]
    cmp rcx, [rsp]
    ja .fail

    ; Record in WI_DATASEGS (marked dropped since active segments are dropped after init)
    mov ecx, [rbx + WI_DATASEG_CNT]
    cmp ecx, WASM_MAX_DATASEGS
    jae .da_norec
    imul r8d, ecx, WDS_SIZE
    mov [rbx + WI_DATASEGS + r8 + WDS_PTR], r12
    mov [rbx + WI_DATASEGS + r8 + WDS_LEN], eax
    mov dword [rbx + WI_DATASEGS + r8 + WDS_DROPPED], 1
    mov dword [rbx + WI_DATASEGS + r8 + WDS_PASSIVE], 0
    inc dword [rbx + WI_DATASEG_CNT]
.da_norec:
    cmp dword [rbx + WI_HAS_MEM], 0
    je .fail
    mov edx, r15d
    lea r8, [rdx + rax]
    cmp r8, [rbx + WI_MEM_LEN]
    ja .fail
    mov rdi, [rbx + WI_MEM_PTR]
    add rdi, rdx
    mov rsi, r12
    mov rdx, rax
    push rax
    call mem_copy
    pop rax
    add r12, rax
    jmp .data_loop

.data_passive:
    mov rdi, r12
    mov rsi, [rsp]
    call read_u32_leb
    test rdx, rdx
    jz .fail
    mov r12, rdx
    lea rcx, [r12 + rax]
    cmp rcx, [rsp]
    ja .fail
    mov ecx, [rbx + WI_DATASEG_CNT]
    cmp ecx, WASM_MAX_DATASEGS
    jae .dp_norec
    imul r8d, ecx, WDS_SIZE
    mov [rbx + WI_DATASEGS + r8 + WDS_PTR], r12
    mov [rbx + WI_DATASEGS + r8 + WDS_LEN], eax
    mov dword [rbx + WI_DATASEGS + r8 + WDS_DROPPED], 0
    mov dword [rbx + WI_DATASEGS + r8 + WDS_PASSIVE], 1
    inc dword [rbx + WI_DATASEG_CNT]
.dp_norec:
    add r12, rax
    jmp .data_loop

.sec_next:
    mov r12, [rsp]
    jmp .sec_loop

.parse_done:
    mov eax, [rbx + WI_FUNC_CNT]
    sub eax, [rbx + WI_IMPORT_FUNC_CNT]
    cmp eax, [rbx + WI_CODE_CNT]
    jne .fail

    ; Compile all module functions + import trampolines to native x86-64 W^X RX code
    mov rdi, rbx
    call wasm_jit_compile_module

    ; Execute Section 8 start function if present
    mov esi, [rbx + WI_START_FUNC]
    cmp esi, -1
    je .ret_inst
    mov rdi, rbx
    xor edx, edx
    xor ecx, ecx
    xor r8d, r8d
    call wasm_call_func_idx
    test rax, rax
    jnz .fail

.ret_inst:
    mov rax, rbx
    jmp .ret

.fail:
    mov rdi, rbx
    call wasm_free
.fail_early:
    xor eax, eax
.ret:
    add rsp, 40
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; wasm_get_memory(rdi=inst, rsi=out_len_ptr) -> rax = mem_base or 0
; ============================================================================
wasm_get_memory:
    test rdi, rdi
    jz .null
    test rsi, rsi
    jz .no_len
    mov rax, [rdi + WI_MEM_LEN]
    mov [rsi], rax
.no_len:
    mov rax, [rdi + WI_MEM_PTR]
    ret
.null:
    test rsi, rsi
    jz .ret0
    mov qword [rsi], 0
.ret0:
    xor eax, eax
    ret

; ============================================================================
; wasm_free(rdi=inst)
; ============================================================================
wasm_free:
    test rdi, rdi
    jz .done
    push rbx
    mov rbx, rdi
    mov rdi, rbx
    call wasm_jit_free_module
    mov rdi, [rbx + WI_MEM_PTR]
    mov rsi, [rbx + WI_MEM_CAP]
    test rdi, rdi
    jz .no_mem
    call mem_free_pages
.no_mem:
    mov rdi, [rbx + WI_RAW_PTR]
    mov rsi, [rbx + WI_RAW_CAP]
    test rdi, rdi
    jz .no_raw
    call mem_free_pages
.no_raw:
    mov rdi, rbx
    mov rsi, [rbx + WI_ALLOC_SIZE]
    call mem_free_pages
    pop rbx
.done:
    ret

; ============================================================================
; wasm_run_file(rdi=wasm_path, rsi=wad_or_arg, rdx=fb_out_ptr, ecx=w, r8d=h) -> rax (0=ok, -1=err)
; Loads a standalone .wasm file from disk, initializes WASI + optional WAD/FB target,
; compiles via W^X JIT, invokes _start (or main), and cleans up.
; ============================================================================
wasm_run_file:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, STAT_SIZE + 32
    ; [rsp + STAT_SIZE + 0]  = wasm_path
    ; [rsp + STAT_SIZE + 8]  = wad_or_arg
    ; [rsp + STAT_SIZE + 16] = file_buf
    ; [rsp + STAT_SIZE + 24] = file_len
    mov [rsp + STAT_SIZE + 0], rdi
    mov [rsp + STAT_SIZE + 8], rsi
    mov r14, rdx                ; fb_out_ptr
    mov r15d, ecx               ; w
    mov ebx, r8d                ; h

    test rdi, rdi
    jz .err_early

    ; Open .wasm file
    mov esi, 0
    mov rsi, rdi
    mov edi, AT_FDCWD
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .err_early
    mov r12d, eax               ; fd

    mov edi, r12d
    mov rsi, rsp
    call sys_fstat
    test rax, rax
    js .err_close
    mov r13, [rsp + STAT_ST_SIZE]
    cmp r13, 8
    jb .err_close
    mov [rsp + STAT_SIZE + 24], r13

    mov rdi, r13
    call mem_alloc_pages
    test rax, rax
    jz .err_close
    mov [rsp + STAT_SIZE + 16], rax

    mov edi, r12d
    mov rsi, rax
    mov rdx, r13
    call sys_read_full
    mov edi, r12d
    push rax
    call sys_close
    pop rax
    cmp rax, r13
    jne .err_free_buf

    ; Initialize WASI environment & optional framebuffer target
    xor edi, edi
    xor esi, esi
    mov rdx, [rsp + STAT_SIZE + 8]
    call wasi_init_env
    mov rdi, r14
    mov esi, r15d
    mov edx, ebx
    call wasi_set_fb_target

    ; Instantiate module (automatically compiles via W^X JIT!)
    mov rdi, [rsp + STAT_SIZE + 16]
    mov rsi, r13
    call wasm_instantiate
    test rax, rax
    jz .err_free_buf
    mov r12, rax                ; WasmInstance*

    ; Invoke "_start" (standard WASI entrypoint) or fallback to "main"
    mov rdi, r12
    lea rsi, [rel s_exp_start]
    mov edx, 6
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call wasm_call_export
    test rax, rax
    jz .run_ok

    mov rdi, r12
    lea rsi, [rel s_exp_main]
    mov edx, 4
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call wasm_call_export
    test rax, rax
    jnz .err_free_inst

.run_ok:
    mov rdi, r12
    call wasm_free
    mov rdi, [rsp + STAT_SIZE + 16]
    mov rsi, r13
    call mem_free_pages
    xor eax, eax
    jmp .ret

.err_free_inst:
    mov rdi, r12
    call wasm_free
.err_free_buf:
    mov rdi, [rsp + STAT_SIZE + 16]
    mov rsi, r13
    call mem_free_pages
    jmp .err_early
.err_close:
    mov edi, r12d
    call sys_close
.err_early:
    mov rax, -1
.ret:
    add rsp, STAT_SIZE + 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: wasm_skip_block(rdi=pc, rsi=code_end, rdx=init_nesting, rcx=stop_at_else)
; Scans structured WASM bytecode skipping all instruction immediates (including 0xFC).
; ============================================================================
wasm_skip_block:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx

.loop:
    cmp r12, r13
    jae .err
    movzx eax, byte [r12]
    inc r12

    cmp al, 0x02
    je .open_blk
    cmp al, 0x03
    je .open_blk
    cmp al, 0x04
    je .open_blk
    cmp al, 0x05
    je .hit_else
    cmp al, 0x0B
    je .hit_end

    cmp al, 0x0C
    je .skip_u32
    cmp al, 0x0D
    je .skip_u32
    cmp al, 0x0E
    je .skip_br_table
    cmp al, 0x10
    je .skip_u32
    cmp al, 0x11
    je .skip_2u32
    cmp al, 0x1C                ; typed select (valtype vec)
    je .skip_select_t
    cmp al, 0x20
    jb .loop
    cmp al, 0x24
    jbe .skip_u32
    cmp al, 0x28
    jb .loop
    cmp al, 0x3E
    jbe .skip_2u32
    cmp al, 0x40
    jbe .skip_1b
    cmp al, 0x41
    je .skip_i32
    cmp al, 0x42
    je .skip_i64
    cmp al, 0x43
    je .skip_4b
    cmp al, 0x44
    je .skip_8b
    cmp al, 0xFC
    je .skip_fc
    jmp .loop

.skip_fc:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .err
    mov r12, rdx
    cmp eax, 8                  ; memory.init (dataidx, memidx)
    je .skip_2u32
    cmp eax, 9                  ; data.drop (dataidx)
    je .skip_u32
    cmp eax, 10                 ; memory.copy (dst_mem, src_mem)
    je .skip_2b
    cmp eax, 11                 ; memory.fill (memidx)
    je .skip_1b
    ; 0..7 trunc_sat have no further immediates
    jmp .loop

.skip_select_t:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .err
    lea r12, [rdx + rax]
    cmp r12, r13
    ja .err
    jmp .loop

.open_blk:
    cmp r12, r13
    jae .err
    movzx eax, byte [r12]
    cmp al, 0x40
    je .ob_1
    cmp al, 0x7C
    jb .ob_leb
    cmp al, 0x7F
    jbe .ob_1
.ob_leb:
    mov rdi, r12
    mov rsi, r13
    call read_i32_leb
    test rdx, rdx
    jz .err
    mov r12, rdx
    inc r14
    jmp .loop
.ob_1:
    inc r12
    inc r14
    jmp .loop

.hit_else:
    test r14, r14
    jnz .loop
    test r15, r15
    jz .loop
    mov rax, r12
    mov edx, 1
    jmp .ret

.hit_end:
    test r14, r14
    jz .end_match
    dec r14
    jmp .loop
.end_match:
    mov rax, r12
    xor edx, edx
    jmp .ret

.skip_1b:
    inc r12
    cmp r12, r13
    ja .err
    jmp .loop

.skip_2b:
    add r12, 2
    cmp r12, r13
    ja .err
    jmp .loop

.skip_4b:
    add r12, 4
    cmp r12, r13
    ja .err
    jmp .loop

.skip_8b:
    add r12, 8
    cmp r12, r13
    ja .err
    jmp .loop

.skip_u32:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .err
    mov r12, rdx
    jmp .loop

.skip_2u32:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .err
    mov rdi, rdx
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .err
    mov r12, rdx
    jmp .loop

.skip_i32:
    mov rdi, r12
    mov rsi, r13
    call read_i32_leb
    test rdx, rdx
    jz .err
    mov r12, rdx
    jmp .loop

.skip_i64:
    mov rdi, r12
    mov rsi, r13
    call read_i64_leb
    test rdx, rdx
    jz .err
    mov r12, rdx
    jmp .loop

.skip_br_table:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .err
    mov r12, rdx
    lea rbx, [rax + 1]
.sbt_loop:
    test rbx, rbx
    jz .loop
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .err
    mov r12, rdx
    dec rbx
    jmp .sbt_loop

.err:
    xor eax, eax
    xor edx, edx
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; wasm_call_export(rdi=inst, rsi=name_ptr, rdx=name_len, rcx=args_i64_arr,
;                  r8=argc, r9=out_ret_i64_ptr) -> rax (0 ok, -1 err/trap)
; ============================================================================
wasm_call_export:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov [rsp + 0], rcx
    mov [rsp + 8], r8
    mov [rsp + 16], r9

    test rdi, rdi
    jz .not_found
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    xor r14d, r14d
.find_exp:
    cmp r14d, [rbx + WI_EXPORT_CNT]
    jae .not_found
    mov eax, r14d
    shl eax, 5
    lea r15, [rbx + WI_EXPORTS + rax]
    cmp dword [r15 + WE_KIND], 0
    jne .next_exp
    mov rdi, [r15 + WE_NAME_PTR]
    mov esi, [r15 + WE_NAME_LEN]
    mov rdx, r12
    mov rcx, r13
    call str_eq
    test eax, eax
    jnz .found_exp
.next_exp:
    inc r14d
    jmp .find_exp

.found_exp:
    mov esi, [r15 + WE_IDX]
    mov rdi, rbx
    mov rdx, [rsp + 0]
    mov rcx, [rsp + 8]
    mov r8, [rsp + 16]
    call wasm_call_func_idx
    jmp .done

.not_found:
    mov rax, -1
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: wasm_call_func_idx(rdi=inst, esi=func_idx, rdx=args_i64_arr,
;                              rcx=argc, r8=out_ret_i64_ptr) -> rax (0 ok, -1 err/trap)
; ============================================================================
wasm_call_func_idx:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    sub rsp, 40
    ;   [rsp+0]  = args_i64_arr
    ;   [rsp+8]  = argc
    ;   [rsp+16] = out_ret_i64_ptr
    ;   [rsp+24] = func_idx
    ;   [rsp+32] = type_ptr

    mov rbx, rdi
    mov [rsp + 0], rdx
    mov [rsp + 8], rcx
    mov [rsp + 16], r8
    mov eax, esi
    cmp eax, [rbx + WI_FUNC_CNT]
    jae .ret_err
    mov [rsp + 24], rax

    ; Clear previous proc_exit flag
    mov dword [rbx + WI_EXIT_FLAG], 0

    shl eax, 5
    lea r15, [rbx + WI_FUNCS + rax] ; WasmFunc*
    mov ecx, [r15 + WF_TYPE_IDX]
    shl ecx, 5
    lea r14, [rbx + WI_TYPES + rcx] ; WasmType*
    mov [rsp + 32], r14

    mov eax, [r14 + WT_PARAM_CNT]
    cmp rax, [rsp + 8]
    jne .ret_err
    test eax, eax
    jz .chk_import_entry
    cmp qword [rsp + 0], 0
    je .ret_err

.chk_import_entry:
    ; Direct call to an imported function?
    cmp qword [r15 + WF_CODE_PTR], 0
    jne .try_jit
    mov ecx, [r15 + WF_LOCAL_CNT]
    shl ecx, 5
    lea rsi, [rbx + WI_IMPORTS + rcx]
    mov rdi, rbx
    mov rdx, [rsp + 0]
    mov ecx, eax
    mov r8, [rsp + 16]
    call wasi_dispatch_import
    test rax, rax
    js .ret_err
    jmp .ret_ok

.try_jit:
    ; Fast path: native x86-64 W^X WASM JIT
    mov rdi, rbx
    mov esi, [rsp + 24]
    mov rdx, [rsp + 0]
    mov ecx, eax
    mov r8, [rsp + 16]
    call wasm_jit_call
    test eax, eax
    jnz .ret_ok

    ; Fallback: stack-machine interpreter
    mov eax, [r14 + WT_PARAM_CNT]
    mov ecx, [r15 + WF_TOTAL_LOCALS]
    cmp ecx, WASM_LOCALS_CAP
    ja .ret_err

    lea r12, [rbx + WI_LOCALS]
    mov rdx, [rsp + 0]
    xor r8d, r8d
.copy_args:
    cmp r8d, eax
    jae .zero_locs
    mov r9, [rdx + r8 * 8]
    mov [r12 + r8 * 8], r9
    inc r8d
    jmp .copy_args
.zero_locs:
    cmp r8d, ecx
    jae .setup_vm
    mov qword [r12 + r8 * 8], 0
    inc r8d
    jmp .zero_locs

.setup_vm:
    mov eax, ecx
    shl rax, 3
    add rax, r12
    mov [rbx + WI_LOCALS_TOP], rax

    mov eax, [rsp + 24]
    mov dword [rbx + WI_FRAMES + CF_FUNC_IDX], eax
    mov dword [rbx + WI_FRAMES + CF_CTRL_BASE], 0
    mov qword [rbx + WI_FRAMES + CF_RET_PC], 0
    mov qword [rbx + WI_FRAMES + CF_CODE_END], 0
    mov qword [rbx + WI_FRAMES + CF_LOCALS_PTR], 0
    mov dword [rbx + WI_FSP], 1

    lea r14, [rbx + WI_VSTACK]
    mov dword [rbx + WI_CSTACK + CL_KIND], 0
    mov eax, [r15 + WF_RES_ARITY]
    mov dword [rbx + WI_CSTACK + CL_RES_ARITY], eax
    mov rax, [r15 + WF_CODE_PTR]
    mov [rbx + WI_CSTACK + CL_START_PC], rax
    mov [rbx + WI_CSTACK + CL_STACK_PTR], r14
    mov dword [rbx + WI_CSTACK + CL_FRAME_IDX], 0
    mov dword [rbx + WI_CSP], 1

    mov r13, [r15 + WF_CODE_END]
    mov r12, [r15 + WF_CODE_PTR]
    lea r15, [rbx + WI_LOCALS]
    mov ebp, WASM_STEP_BUDGET

    ; ====================================================================
    ; Main Opcode Dispatch Loop
    ; ====================================================================
.dispatch:
    dec rbp
    jz .trap
    cmp r12, r13
    jae .trap
    movzx eax, byte [r12]
    inc r12
    lea rcx, [rel .wasm_op_table]
    movsxd rax, dword [rcx + rax * 4]
    add rax, rcx
    jmp rax

    ; ====================================================================
    ; Control Flow Opcodes
    ; ====================================================================
.op_trap:
    jmp .trap

.op_nop:
    jmp .dispatch

.op_block:
    mov r10d, 1
    jmp .enter_blk_or_loop
.op_loop:
    mov r10d, 2
.enter_blk_or_loop:
    cmp r12, r13
    jae .trap
    movzx eax, byte [r12]
    cmp al, 0x40
    je .bl_arity0
    cmp al, 0x7C
    jb .bl_typeidx
    cmp al, 0x7F
    jbe .bl_arity1
.bl_typeidx:
    mov rdi, r12
    mov rsi, r13
    call read_i32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, [rbx + WI_TYPE_CNT]
    jae .trap
    shl eax, 5
    mov r11d, [rbx + WI_TYPES + rax + WT_RES_CNT]
    ; Multi-value block with params: adjust entry stack_ptr down by param_cnt
    mov r8d, [rbx + WI_TYPES + rax + WT_PARAM_CNT]
    jmp .bl_push_p
.bl_arity0:
    inc r12
    xor r11d, r11d
    xor r8d, r8d
    jmp .bl_push_p
.bl_arity1:
    inc r12
    mov r11d, 1
    xor r8d, r8d
.bl_push_p:
    mov eax, [rbx + WI_CSP]
    cmp eax, WASM_CSTACK_CAP
    jae .trap
    mov ecx, eax
    shl ecx, 5
    lea rdx, [rbx + WI_CSTACK + rcx]
    mov [rdx + CL_KIND], r10d
    mov [rdx + CL_RES_ARITY], r11d
    mov [rdx + CL_START_PC], r12
    shl r8, 3
    mov r9, r14
    sub r9, r8
    mov [rdx + CL_STACK_PTR], r9
    mov r8d, [rbx + WI_FSP]
    dec r8d
    mov [rdx + CL_FRAME_IDX], r8d
    inc eax
    mov [rbx + WI_CSP], eax
    jmp .dispatch

.op_if:
    cmp r12, r13
    jae .trap
    movzx eax, byte [r12]
    cmp al, 0x40
    je .if_arity0
    cmp al, 0x7C
    jb .if_typeidx
    cmp al, 0x7F
    jbe .if_arity1
.if_typeidx:
    mov rdi, r12
    mov rsi, r13
    call read_i32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, [rbx + WI_TYPE_CNT]
    jae .trap
    shl eax, 5
    mov r11d, [rbx + WI_TYPES + rax + WT_RES_CNT]
    mov r8d, [rbx + WI_TYPES + rax + WT_PARAM_CNT]
    jmp .if_pop
.if_arity0:
    inc r12
    xor r11d, r11d
    xor r8d, r8d
    jmp .if_pop
.if_arity1:
    inc r12
    mov r11d, 1
    xor r8d, r8d
.if_pop:
    VPOP1 rax
    test eax, eax
    jz .if_false
    mov r10d, 3
    jmp .bl_push_p
.if_false:
    mov rdi, r12
    mov rsi, r13
    xor edx, edx
    mov ecx, 1
    push r11
    push r8
    call wasm_skip_block
    pop r8
    pop r11
    test rax, rax
    jz .trap
    mov r12, rax
    test edx, edx
    jz .dispatch
    mov r10d, 3
    jmp .bl_push_p

.op_else:
    mov eax, [rbx + WI_CSP]
    test eax, eax
    jz .trap
    dec eax
    mov [rbx + WI_CSP], eax
    mov rdi, r12
    mov rsi, r13
    xor edx, edx
    xor ecx, ecx
    call wasm_skip_block
    test rax, rax
    jz .trap
    mov r12, rax
    jmp .dispatch

.op_end:
    mov eax, [rbx + WI_CSP]
    test eax, eax
    jz .trap
    dec eax
    mov [rbx + WI_CSP], eax
    mov ecx, eax
    shl ecx, 5
    lea rdx, [rbx + WI_CSTACK + rcx]
    cmp dword [rdx + CL_KIND], 0
    je .do_func_return
    jmp .dispatch

.op_br_if:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    mov r10d, eax
    VPOP1 rax
    test eax, eax
    jz .dispatch
    mov eax, r10d
    jmp .do_branch

.op_br:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    jmp .do_branch

.op_br_table:
    VPOP1 r11
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    mov r10d, eax
    push r11
    push r10
    push 0
    xor r11d, r11d
.brt_loop:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .brt_err
    mov r12, rdx
    mov ecx, [rsp + 16]
    cmp r11d, [rsp + 8]
    je .brt_def
    cmp r11d, ecx
    jne .brt_next
    mov [rsp + 0], rax
.brt_next:
    inc r11d
    jmp .brt_loop
.brt_def:
    cmp ecx, [rsp + 8]
    jb .brt_done
    mov [rsp + 0], rax
.brt_done:
    pop rax
    add rsp, 16
    jmp .do_branch
.brt_err:
    add rsp, 24
    jmp .trap

.do_branch:
    mov ecx, [rbx + WI_FSP]
    dec ecx
    shl ecx, 5
    mov r8d, [rbx + WI_FRAMES + rcx + CF_CTRL_BASE]
    mov edx, [rbx + WI_CSP]
    sub edx, 1
    sub edx, eax
    cmp edx, r8d
    jl .trap
    mov ecx, edx
    shl ecx, 5
    lea r9, [rbx + WI_CSTACK + rcx]

    mov r10d, [r9 + CL_KIND]
    cmp r10d, 2
    je .br_loop
    cmp r10d, 0
    je .do_func_return

    ; Multi-value block/if branch: preserve CL_RES_ARITY (0..4) values!
    mov ecx, [r9 + CL_RES_ARITY]
    test ecx, ecx
    jz .br_blk_nores
    mov r8, rcx
    shl r8, 3
    mov r10, r14
    sub r10, r8                 ; src = r14 - arity*8
    mov r11, [r9 + CL_STACK_PTR] ; dst = target entry sp
    cmp r10, r11
    je .br_blk_sp_done
    xor r8d, r8d
.br_mv_l:
    cmp r8d, ecx
    jae .br_blk_sp_done
    mov rdi, [r10 + r8 * 8]
    mov [r11 + r8 * 8], rdi
    inc r8d
    jmp .br_mv_l
.br_blk_sp_done:
    shl rcx, 3
    lea r14, [r11 + rcx]
    jmp .br_blk_skip
.br_blk_nores:
    mov r14, [r9 + CL_STACK_PTR]
.br_blk_skip:
    mov [rbx + WI_CSP], edx
    mov rdi, r12
    mov rsi, r13
    mov edx, eax
    xor ecx, ecx
    call wasm_skip_block
    test rax, rax
    jz .trap
    mov r12, rax
    jmp .dispatch

.br_loop:
    inc edx
    mov [rbx + WI_CSP], edx
    mov r14, [r9 + CL_STACK_PTR]
    mov r12, [r9 + CL_START_PC]
    jmp .dispatch

.op_return:
.do_func_return:
    mov eax, [rbx + WI_FSP]
    test eax, eax
    jz .trap
    dec eax
    mov [rbx + WI_FSP], eax
    mov ecx, eax
    shl ecx, 5
    lea r8, [rbx + WI_FRAMES + rcx]

    mov edx, [r8 + CF_CTRL_BASE]
    mov [rbx + WI_CSP], edx
    shl edx, 5
    lea r9, [rbx + WI_CSTACK + rdx]

    mov ecx, [r9 + CL_RES_ARITY]
    test ecx, ecx
    jz .ret_void
    mov r10, rcx
    shl r10, 3
    mov rsi, r14
    sub rsi, r10
    mov rdi, [r9 + CL_STACK_PTR]
    xor r11d, r11d
.ret_mv_l:
    cmp r11d, ecx
    jae .ret_mv_done
    mov r10, [rsi + r11 * 8]
    mov [rdi + r11 * 8], r10
    inc r11d
    jmp .ret_mv_l
.ret_mv_done:
    shl rcx, 3
    lea r14, [rdi + rcx]
    jmp .ret_pop_frame
.ret_void:
    mov r14, [r9 + CL_STACK_PTR]

.ret_pop_frame:
    mov [rbx + WI_LOCALS_TOP], r15
    test eax, eax
    jz .exec_ok
    mov r12, [r8 + CF_RET_PC]
    mov r13, [r8 + CF_CODE_END]
    mov r15, [r8 + CF_LOCALS_PTR]
    jmp .dispatch

    ; ---- call (0x10) & call_indirect (0x11) ----
.op_call:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, [rbx + WI_FUNC_CNT]
    jae .trap
    mov r10d, eax
    jmp .op_call_invoke

.op_call_indirect:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r10d, eax               ; expected type_idx
    mov rdi, rdx
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    test eax, eax
    jnz .trap
    mov r12, rdx
    cmp r10d, [rbx + WI_TYPE_CNT]
    jae .trap
    cmp dword [rbx + WI_HAS_TABLE], 0
    je .trap
    VPOP1 rax
    cmp eax, [rbx + WI_TABLE_LEN]
    jae .trap
    mov edx, [rbx + WI_TABLE + rax * 4]
    cmp edx, [rbx + WI_FUNC_CNT]
    jae .trap
    mov eax, edx
    shl eax, 5
    mov ecx, [rbx + WI_FUNCS + rax + WF_TYPE_IDX]
    cmp ecx, r10d
    je .ci_type_ok
    shl ecx, 5
    lea r8, [rbx + WI_TYPES + rcx]
    mov eax, r10d
    shl eax, 5
    lea r9, [rbx + WI_TYPES + rax]
    mov eax, [r8 + WT_PARAM_CNT]
    cmp eax, [r9 + WT_PARAM_CNT]
    jne .trap
    mov ecx, [r8 + WT_RES_CNT]
    cmp ecx, [r9 + WT_RES_CNT]
    jne .trap
    mov rdi, [r8 + WT_PARAMS_PTR]
    mov rsi, [r9 + WT_PARAMS_PTR]
    xor r11d, r11d
.ci_pchk:
    cmp r11d, eax
    jae .ci_rchk
    mov cl, [rdi + r11]
    cmp cl, [rsi + r11]
    jne .trap
    inc r11d
    jmp .ci_pchk
.ci_rchk:
    mov eax, [r8 + WT_RES_CNT]
    mov rdi, [r8 + WT_RESULTS_PTR]
    mov rsi, [r9 + WT_RESULTS_PTR]
    xor r11d, r11d
.ci_rchk_l:
    cmp r11d, eax
    jae .ci_type_ok
    mov cl, [rdi + r11]
    cmp cl, [rsi + r11]
    jne .trap
    inc r11d
    jmp .ci_rchk_l
.ci_type_ok:
    mov r10d, edx

.op_call_invoke:
    mov eax, r10d
    shl eax, 5
    lea r8, [rbx + WI_FUNCS + rax]
    mov ecx, [r8 + WF_TYPE_IDX]
    shl ecx, 5
    mov r9d, [rbx + WI_TYPES + rcx + WT_PARAM_CNT]

    ; Check value stack has param_cnt values
    mov ecx, r9d
    shl rcx, 3
    lea rdi, [rbx + WI_VSTACK]
    add rdi, rcx
    cmp r14, rdi
    jb .trap
    sub r14, rcx                ; r14 now points to popped args[0..param_cnt-1]!

    ; Is callee an imported host function (WF_CODE_PTR == 0)?
    cmp qword [r8 + WF_CODE_PTR], 0
    je .call_import_host

    mov eax, [rbx + WI_FSP]
    cmp eax, WASM_FRAMES_CAP
    jae .trap
    mov edx, [rbx + WI_CSP]
    cmp edx, WASM_CSTACK_CAP
    jae .trap

    mov rdi, [rbx + WI_LOCALS_TOP]
    mov esi, [r8 + WF_TOTAL_LOCALS]
    mov rcx, rsi
    shl rcx, 3
    lea r11, [rdi + rcx]
    lea rcx, [rbx + WI_LOCALS_END]
    cmp r11, rcx
    ja .trap
    mov [rbx + WI_LOCALS_TOP], r11

    xor ecx, ecx
.call_cp_args:
    cmp ecx, r9d
    jae .call_zero_loc
    mov r11, [r14 + rcx * 8]
    mov [rdi + rcx * 8], r11
    inc ecx
    jmp .call_cp_args
.call_zero_loc:
    cmp ecx, esi
    jae .call_push_frames
    mov qword [rdi + rcx * 8], 0
    inc ecx
    jmp .call_zero_loc

.call_push_frames:
    mov ecx, eax
    shl ecx, 5
    lea r11, [rbx + WI_FRAMES + rcx]
    mov [r11 + CF_FUNC_IDX], r10d
    mov [r11 + CF_CTRL_BASE], edx
    mov [r11 + CF_RET_PC], r12
    mov [r11 + CF_CODE_END], r13
    mov [r11 + CF_LOCALS_PTR], r15
    inc eax
    mov [rbx + WI_FSP], eax

    mov ecx, edx
    shl ecx, 5
    lea r11, [rbx + WI_CSTACK + rcx]
    mov dword [r11 + CL_KIND], 0
    mov ecx, [r8 + WF_RES_ARITY]
    mov [r11 + CL_RES_ARITY], ecx
    mov rcx, [r8 + WF_CODE_PTR]
    mov [r11 + CL_START_PC], rcx
    mov [r11 + CL_STACK_PTR], r14
    dec eax
    mov [r11 + CL_FRAME_IDX], eax
    inc edx
    mov [rbx + WI_CSP], edx

    mov r15, rdi
    mov r12, [r8 + WF_CODE_PTR]
    mov r13, [r8 + WF_CODE_END]
    jmp .dispatch

.call_import_host:
    ; r8 = WasmFunc*, r9d = param_cnt, r14 = args_ptr on VSTACK
    mov eax, [r8 + WF_LOCAL_CNT] ; imp_idx
    shl eax, 5
    lea rsi, [rbx + WI_IMPORTS + rax]
    mov eax, [r8 + WF_RES_ARITY]
    sub rsp, 16
    mov [rsp + 8], rax          ; save res_arity
    mov qword [rsp + 0], 0      ; ret_val
    mov rdi, rbx
    mov rdx, r14                ; args_ptr
    mov ecx, r9d                ; argc
    lea r8, [rsp + 0]           ; ret_out_ptr
    call wasi_dispatch_import
    mov rcx, [rsp + 0]          ; ret_val
    mov rdx, [rsp + 8]          ; res_arity
    add rsp, 16
    cmp rax, 1                  ; proc_exit -> clean top-level exit!
    je .exec_ok_exit
    test rax, rax
    js .trap
    test edx, edx
    jz .dispatch
    VPUSH rcx
    jmp .dispatch

    ; ---- drop (0x1A), select (0x1B), typed select (0x1C) ----
.op_drop:
    VCHECK1
    sub r14, 8
    jmp .dispatch

.op_select_t:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    lea r12, [rdx + rax]
    cmp r12, r13
    ja .trap
.op_select:
    lea rcx, [rbx + WI_VSTACK + 24]
    cmp r14, rcx
    jb .trap
    mov eax, [r14 - 8]
    mov rdx, [r14 - 16]
    sub r14, 16
    test eax, eax
    jnz .dispatch
    mov [r14 - 8], rdx
    jmp .dispatch

    ; ====================================================================
    ; Variable Opcodes
    ; ====================================================================
.op_local_get:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, WASM_LOCALS_CAP
    jae .trap
    lea rcx, [r15 + rax * 8 + 8]
    cmp rcx, [rbx + WI_LOCALS_TOP]
    ja .trap
    mov rax, [r15 + rax * 8]
    VPUSH rax
    jmp .dispatch

.op_local_set:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, WASM_LOCALS_CAP
    jae .trap
    lea rcx, [r15 + rax * 8 + 8]
    cmp rcx, [rbx + WI_LOCALS_TOP]
    ja .trap
    VPOP1 rcx
    mov [r15 + rax * 8], rcx
    jmp .dispatch

.op_local_tee:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, WASM_LOCALS_CAP
    jae .trap
    lea rcx, [r15 + rax * 8 + 8]
    cmp rcx, [rbx + WI_LOCALS_TOP]
    ja .trap
    VCHECK1
    mov rcx, [r14 - 8]
    mov [r15 + rax * 8], rcx
    jmp .dispatch

.op_global_get:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, [rbx + WI_GLOBAL_CNT]
    jae .trap
    shl eax, 4
    mov rax, [rbx + WI_GLOBALS + rax + WG_VAL]
    VPUSH rax
    jmp .dispatch

.op_global_set:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, [rbx + WI_GLOBAL_CNT]
    jae .trap
    shl eax, 4
    VPOP1 rcx
    mov [rbx + WI_GLOBALS + rax + WG_VAL], rcx
    jmp .dispatch

    ; ====================================================================
    ; Linear Memory Load / Store Opcodes
    ; ====================================================================
%macro MEM_PREP_LOAD 1
    VCHECK1
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov rdi, rdx
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp dword [rbx + WI_HAS_MEM], 0
    je .trap
    mov edx, [r14 - 8]
    add rax, rdx
    lea rcx, [rax + %1]
    cmp rcx, [rbx + WI_MEM_LEN]
    ja .trap
    add rax, [rbx + WI_MEM_PTR]
%endmacro

%macro MEM_PREP_STORE 1
    VCHECK2
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov rdi, rdx
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp dword [rbx + WI_HAS_MEM], 0
    je .trap
    mov r10, [r14 - 8]
    mov edx, [r14 - 16]
    sub r14, 16
    add rax, rdx
    lea rcx, [rax + %1]
    cmp rcx, [rbx + WI_MEM_LEN]
    ja .trap
    add rax, [rbx + WI_MEM_PTR]
%endmacro

.op_i32_load:
    MEM_PREP_LOAD 4
    mov eax, [rax]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_load:
    MEM_PREP_LOAD 8
    mov rax, [rax]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_load8_s:
    MEM_PREP_LOAD 1
    movsx eax, byte [rax]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_load8_u:
    MEM_PREP_LOAD 1
    movzx eax, byte [rax]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_load16_s:
    MEM_PREP_LOAD 2
    movsx eax, word [rax]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_load16_u:
    MEM_PREP_LOAD 2
    movzx eax, word [rax]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_load8_s:
    MEM_PREP_LOAD 1
    movsx rax, byte [rax]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_load16_s:
    MEM_PREP_LOAD 2
    movsx rax, word [rax]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_load32_s:
    MEM_PREP_LOAD 4
    movsxd rax, dword [rax]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_store:
    MEM_PREP_STORE 4
    mov [rax], r10d
    jmp .dispatch

.op_i64_store:
    MEM_PREP_STORE 8
    mov [rax], r10
    jmp .dispatch

.op_i32_store8:
    MEM_PREP_STORE 1
    mov [rax], r10b
    jmp .dispatch

.op_i32_store16:
    MEM_PREP_STORE 2
    mov [rax], r10w
    jmp .dispatch

.op_mem_size:
    cmp r12, r13
    jae .trap
    inc r12
    mov eax, [rbx + WI_MEM_PAGES]
    VPUSH rax
    jmp .dispatch

.op_mem_grow:
    cmp r12, r13
    jae .trap
    inc r12
    VCHECK1
    mov esi, [r14 - 8]
    mov rdi, rbx
    call wasm_mem_grow_helper
    mov [r14 - 8], rax
    jmp .dispatch

    ; ====================================================================
    ; 0xFC Prefix: Saturating Float-to-Int (0..7) + Bulk Memory (8..11)
    ; ====================================================================
.op_fc_prefix:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, 0
    je .fc_i32_trunc_sat_f32_s
    cmp eax, 1
    je .fc_i32_trunc_sat_f32_u
    cmp eax, 2
    je .fc_i32_trunc_sat_f64_s
    cmp eax, 3
    je .fc_i32_trunc_sat_f64_u
    cmp eax, 4
    je .fc_i64_trunc_sat_f32_s
    cmp eax, 5
    je .fc_i64_trunc_sat_f32_u
    cmp eax, 6
    je .fc_i64_trunc_sat_f64_s
    cmp eax, 7
    je .fc_i64_trunc_sat_f64_u
    cmp eax, 8
    je .fc_mem_init
    cmp eax, 9
    je .fc_data_drop
    cmp eax, 10
    je .fc_mem_copy
    cmp eax, 11
    je .fc_mem_fill
    jmp .trap

.fc_i32_trunc_sat_f32_s:
    VCHECK1
    movd xmm0, [r14 - 8]
    ucomiss xmm0, xmm0
    jp .fcs_zero
    ucomiss xmm0, [rel c_f32_i32_max]
    jae .fcs_i32_max
    ucomiss xmm0, [rel c_f32_i32_min]
    jbe .fcs_i32_min
    cvttss2si eax, xmm0
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch
.fcs_i32_max:
    mov qword [r14 - 8], 0x7FFFFFFF
    jmp .dispatch
.fcs_i32_min:
    mov eax, 0x80000000
    mov [r14 - 8], rax
    jmp .dispatch
.fcs_zero:
    mov qword [r14 - 8], 0
    jmp .dispatch

.fc_i32_trunc_sat_f32_u:
    VCHECK1
    movd xmm0, [r14 - 8]
    ucomiss xmm0, xmm0
    jp .fcs_zero
    ucomiss xmm0, [rel c_f32_zero]
    jbe .fcs_zero
    ucomiss xmm0, [rel c_f32_u32_max]
    jae .fcs_u32_max
    cvttss2si rax, xmm0
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch
.fcs_u32_max:
    mov eax, 0xFFFFFFFF
    mov [r14 - 8], rax
    jmp .dispatch

.fc_i32_trunc_sat_f64_s:
    VCHECK1
    movq xmm0, [r14 - 8]
    ucomisd xmm0, xmm0
    jp .fcs_zero
    ucomisd xmm0, [rel c_f64_i32_max]
    jae .fcs_i32_max
    ucomisd xmm0, [rel c_f64_i32_min]
    jbe .fcs_i32_min
    cvttsd2si eax, xmm0
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch

.fc_i32_trunc_sat_f64_u:
    VCHECK1
    movq xmm0, [r14 - 8]
    ucomisd xmm0, xmm0
    jp .fcs_zero
    ucomisd xmm0, [rel c_f64_zero]
    jbe .fcs_zero
    ucomisd xmm0, [rel c_f64_u32_max]
    jae .fcs_u32_max
    cvttsd2si rax, xmm0
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch

.fc_i64_trunc_sat_f32_s:
    VCHECK1
    movd xmm0, [r14 - 8]
    ucomiss xmm0, xmm0
    jp .fcs_zero
    ucomiss xmm0, [rel c_f32_i64_max]
    jae .fcs_i64_max
    ucomiss xmm0, [rel c_f32_i64_min]
    jbe .fcs_i64_min
    cvttss2si rax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch
.fcs_i64_max:
    mov rax, 0x7FFFFFFFFFFFFFFF
    mov [r14 - 8], rax
    jmp .dispatch
.fcs_i64_min:
    mov rax, 0x8000000000000000
    mov [r14 - 8], rax
    jmp .dispatch

.fc_i64_trunc_sat_f32_u:
    VCHECK1
    movd xmm0, [r14 - 8]
    ucomiss xmm0, xmm0
    jp .fcs_zero
    ucomiss xmm0, [rel c_f32_zero]
    jbe .fcs_zero
    ucomiss xmm0, [rel c_f32_u64_max]
    jae .fcs_u64_max
    ucomiss xmm0, [rel c_f32_i64_max]
    jae .fcs_f32_u64_hi
    cvttss2si rax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch
.fcs_f32_u64_hi:
    subss xmm0, [rel c_f32_i64_max]
    cvttss2si rax, xmm0
    mov rdx, 0x8000000000000000
    or rax, rdx
    mov [r14 - 8], rax
    jmp .dispatch
.fcs_u64_max:
    mov rax, -1
    mov [r14 - 8], rax
    jmp .dispatch

.fc_i64_trunc_sat_f64_s:
    VCHECK1
    movq xmm0, [r14 - 8]
    ucomisd xmm0, xmm0
    jp .fcs_zero
    ucomisd xmm0, [rel c_f64_i64_max]
    jae .fcs_i64_max
    ucomisd xmm0, [rel c_f64_i64_min]
    jbe .fcs_i64_min
    cvttsd2si rax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch

.fc_i64_trunc_sat_f64_u:
    VCHECK1
    movq xmm0, [r14 - 8]
    ucomisd xmm0, xmm0
    jp .fcs_zero
    ucomisd xmm0, [rel c_f64_zero]
    jbe .fcs_zero
    ucomisd xmm0, [rel c_f64_u64_max]
    jae .fcs_u64_max
    ucomisd xmm0, [rel c_f64_i64_max]
    jae .fcs_f64_u64_hi
    cvttsd2si rax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch
.fcs_f64_u64_hi:
    subsd xmm0, [rel c_f64_i64_max]
    cvttsd2si rax, xmm0
    mov rdx, 0x8000000000000000
    or rax, rdx
    mov [r14 - 8], rax
    jmp .dispatch

.fc_mem_init:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb           ; data_idx
    test rdx, rdx
    jz .trap
    mov r10d, eax
    mov rdi, rdx
    mov rsi, r13
    call read_u32_leb           ; mem_idx (0)
    test rdx, rdx
    jz .trap
    mov r12, rdx
    lea rcx, [rbx + WI_VSTACK + 24]
    cmp r14, rcx
    jb .trap
    mov r8d, [r14 - 8]          ; n
    mov r9d, [r14 - 16]         ; src_off
    mov eax, [r14 - 24]         ; dst_off
    sub r14, 24
    cmp r10d, [rbx + WI_DATASEG_CNT]
    jae .trap
    imul r11d, r10d, WDS_SIZE
    lea r11, [rbx + WI_DATASEGS + r11]
    cmp dword [r11 + WDS_DROPPED], 0
    jne .mi_dropped
    mov ecx, [r11 + WDS_LEN]
    lea rdx, [r9 + r8]
    cmp rdx, rcx
    ja .trap
    lea rdx, [rax + r8]
    cmp rdx, [rbx + WI_MEM_LEN]
    ja .trap
    test r8d, r8d
    jz .dispatch
    mov rdi, [rbx + WI_MEM_PTR]
    add rdi, rax
    mov rsi, [r11 + WDS_PTR]
    add rsi, r9
    mov rdx, r8
    call mem_copy
    jmp .dispatch
.mi_dropped:
    ; Spec: memory.init on dropped segment traps if n > 0 or src > 0 or dst > mem_len
    test r8d, r8d
    jnz .trap
    test r9d, r9d
    jnz .trap
    cmp rax, [rbx + WI_MEM_LEN]
    ja .trap
    jmp .dispatch

.fc_data_drop:
    mov rdi, r12
    mov rsi, r13
    call read_u32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    cmp eax, [rbx + WI_DATASEG_CNT]
    jae .trap
    imul eax, WDS_SIZE
    mov dword [rbx + WI_DATASEGS + rax + WDS_DROPPED], 1
    jmp .dispatch

.fc_mem_copy:
    lea rcx, [r12 + 2]
    cmp rcx, r13
    ja .trap
    add r12, 2                  ; skip dst_mem, src_mem (0x00, 0x00)
    lea rcx, [rbx + WI_VSTACK + 24]
    cmp r14, rcx
    jb .trap
    mov r8d, [r14 - 8]          ; n
    mov r9d, [r14 - 16]         ; src
    mov eax, [r14 - 24]         ; dst
    sub r14, 24
    lea rdx, [r9 + r8]
    cmp rdx, [rbx + WI_MEM_LEN]
    ja .trap
    lea rdx, [rax + r8]
    cmp rdx, [rbx + WI_MEM_LEN]
    ja .trap
    test r8d, r8d
    jz .dispatch
    mov rdi, [rbx + WI_MEM_PTR]
    mov rsi, rdi
    add rdi, rax
    add rsi, r9
    mov rcx, r8
    cmp rdi, rsi
    jbe .mc_fwd
    ; Backward copy for overlapping dst > src
    lea rdi, [rdi + rcx - 1]
    lea rsi, [rsi + rcx - 1]
    std
    rep movsb
    cld
    jmp .dispatch
.mc_fwd:
    cld
    rep movsb
    jmp .dispatch

.fc_mem_fill:
    cmp r12, r13
    jae .trap
    inc r12                     ; skip mem_idx (0x00)
    lea rcx, [rbx + WI_VSTACK + 24]
    cmp r14, rcx
    jb .trap
    mov r8d, [r14 - 8]          ; n
    mov r9d, [r14 - 16]         ; val
    mov eax, [r14 - 24]         ; dst
    sub r14, 24
    lea rdx, [rax + r8]
    cmp rdx, [rbx + WI_MEM_LEN]
    ja .trap
    test r8d, r8d
    jz .dispatch
    mov rdi, [rbx + WI_MEM_PTR]
    add rdi, rax
    mov esi, r9d
    mov rdx, r8
    call mem_set
    jmp .dispatch

    ; ====================================================================
    ; Constant Opcodes
    ; ====================================================================
.op_i32_const:
    mov rdi, r12
    mov rsi, r13
    call read_i32_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    mov eax, eax
    VPUSH rax
    jmp .dispatch

.op_i64_const:
    mov rdi, r12
    mov rsi, r13
    call read_i64_leb
    test rdx, rdx
    jz .trap
    mov r12, rdx
    VPUSH rax
    jmp .dispatch

.op_f32_const:
    lea rcx, [r12 + 4]
    cmp rcx, r13
    ja .trap
    mov eax, [r12]
    mov r12, rcx
    VPUSH rax
    jmp .dispatch

.op_f64_const:
    lea rcx, [r12 + 8]
    cmp rcx, r13
    ja .trap
    mov rax, [r12]
    mov r12, rcx
    VPUSH rax
    jmp .dispatch

    ; ====================================================================
    ; i32 / i64 / f32 / f64 Comparisons (0x45..0x66)
    ; ====================================================================
.op_i32_eqz:
    VCHECK1
    xor eax, eax
    cmp dword [r14 - 8], 0
    sete al
    mov [r14 - 8], rax
    jmp .dispatch

%macro I32_CMP 2
.op_i32_%1:
    VCHECK2
    mov edx, [r14 - 16]
    cmp edx, [r14 - 8]
    %2 al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch
%endmacro

I32_CMP eq,   sete
I32_CMP ne,   setne
I32_CMP lt_s, setl
I32_CMP lt_u, setb
I32_CMP gt_s, setg
I32_CMP gt_u, seta
I32_CMP le_s, setle
I32_CMP le_u, setbe
I32_CMP ge_s, setge
I32_CMP ge_u, setae

.op_i64_eqz:
    VCHECK1
    xor eax, eax
    cmp qword [r14 - 8], 0
    sete al
    mov [r14 - 8], rax
    jmp .dispatch

%macro I64_CMP 2
.op_i64_%1:
    VCHECK2
    mov rdx, [r14 - 16]
    cmp rdx, [r14 - 8]
    %2 al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch
%endmacro

I64_CMP eq,   sete
I64_CMP ne,   setne
I64_CMP lt_s, setl
I64_CMP lt_u, setb
I64_CMP gt_s, setg
I64_CMP gt_u, seta
I64_CMP le_s, setle
I64_CMP le_u, setbe
I64_CMP ge_s, setge
I64_CMP ge_u, setae

.op_f32_eq:
    VCHECK2
    movd xmm0, [r14 - 16]
    movd xmm1, [r14 - 8]
    ucomiss xmm0, xmm1
    sete al
    setnp dl
    and al, dl
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_ne:
    VCHECK2
    movd xmm0, [r14 - 16]
    movd xmm1, [r14 - 8]
    ucomiss xmm0, xmm1
    setne al
    setp dl
    or al, dl
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_lt:
    VCHECK2
    movd xmm0, [r14 - 16]
    movd xmm1, [r14 - 8]
    ucomiss xmm1, xmm0
    seta al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_gt:
    VCHECK2
    movd xmm0, [r14 - 16]
    movd xmm1, [r14 - 8]
    ucomiss xmm0, xmm1
    seta al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_le:
    VCHECK2
    movd xmm0, [r14 - 16]
    movd xmm1, [r14 - 8]
    ucomiss xmm1, xmm0
    setae al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_ge:
    VCHECK2
    movd xmm0, [r14 - 16]
    movd xmm1, [r14 - 8]
    ucomiss xmm0, xmm1
    setae al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f64_eq:
    VCHECK2
    movq xmm0, [r14 - 16]
    movq xmm1, [r14 - 8]
    ucomisd xmm0, xmm1
    sete al
    setnp dl
    and al, dl
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f64_ne:
    VCHECK2
    movq xmm0, [r14 - 16]
    movq xmm1, [r14 - 8]
    ucomisd xmm0, xmm1
    setne al
    setp dl
    or al, dl
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f64_lt:
    VCHECK2
    movq xmm0, [r14 - 16]
    movq xmm1, [r14 - 8]
    ucomisd xmm1, xmm0
    seta al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f64_gt:
    VCHECK2
    movq xmm0, [r14 - 16]
    movq xmm1, [r14 - 8]
    ucomisd xmm0, xmm1
    seta al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f64_le:
    VCHECK2
    movq xmm0, [r14 - 16]
    movq xmm1, [r14 - 8]
    ucomisd xmm1, xmm0
    setae al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f64_ge:
    VCHECK2
    movq xmm0, [r14 - 16]
    movq xmm1, [r14 - 8]
    ucomisd xmm0, xmm1
    setae al
    movzx eax, al
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

    ; ====================================================================
    ; i32 Unary & Binary Arithmetic (0x67..0x78)
    ; ====================================================================
.op_i32_clz:
    VCHECK1
    mov edx, [r14 - 8]
    test edx, edx
    jz .clz32_z
    bsr ecx, edx
    mov eax, 31
    sub eax, ecx
    mov [r14 - 8], rax
    jmp .dispatch
.clz32_z:
    mov qword [r14 - 8], 32
    jmp .dispatch

.op_i32_ctz:
    VCHECK1
    mov edx, [r14 - 8]
    test edx, edx
    jz .ctz32_z
    bsf eax, edx
    mov [r14 - 8], rax
    jmp .dispatch
.ctz32_z:
    mov qword [r14 - 8], 32
    jmp .dispatch

.op_i32_popcnt:
    VCHECK1
    mov edx, [r14 - 8]
    xor eax, eax
.pop32_l:
    test edx, edx
    jz .pop32_d
    lea ecx, [edx - 1]
    and edx, ecx
    inc eax
    jmp .pop32_l
.pop32_d:
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_add:
    VCHECK2
    mov eax, [r14 - 16]
    add eax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_sub:
    VCHECK2
    mov eax, [r14 - 16]
    sub eax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_mul:
    VCHECK2
    mov eax, [r14 - 16]
    imul eax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_div_s:
    VCHECK2
    mov eax, [r14 - 16]
    mov ecx, [r14 - 8]
    test ecx, ecx
    jz .trap
    cmp eax, 0x80000000
    jne .div32s_go
    cmp ecx, -1
    je .trap
.div32s_go:
    cdq
    idiv ecx
    mov eax, eax
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_div_u:
    VCHECK2
    mov eax, [r14 - 16]
    mov ecx, [r14 - 8]
    test ecx, ecx
    jz .trap
    xor edx, edx
    div ecx
    mov eax, eax
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_rem_s:
    VCHECK2
    mov eax, [r14 - 16]
    mov ecx, [r14 - 8]
    test ecx, ecx
    jz .trap
    cmp eax, 0x80000000
    jne .rem32s_go
    cmp ecx, -1
    jne .rem32s_go
    xor eax, eax
    jmp .rem32s_store
.rem32s_go:
    cdq
    idiv ecx
    mov eax, edx
.rem32s_store:
    mov eax, eax
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_rem_u:
    VCHECK2
    mov eax, [r14 - 16]
    mov ecx, [r14 - 8]
    test ecx, ecx
    jz .trap
    xor edx, edx
    div ecx
    mov eax, edx
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_and:
    VCHECK2
    mov eax, [r14 - 16]
    and eax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_or:
    VCHECK2
    mov eax, [r14 - 16]
    or eax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_xor:
    VCHECK2
    mov eax, [r14 - 16]
    xor eax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_shl:
    VCHECK2
    mov eax, [r14 - 16]
    mov ecx, [r14 - 8]
    shl eax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_shr_s:
    VCHECK2
    mov eax, [r14 - 16]
    mov ecx, [r14 - 8]
    sar eax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_shr_u:
    VCHECK2
    mov eax, [r14 - 16]
    mov ecx, [r14 - 8]
    shr eax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_rotl:
    VCHECK2
    mov eax, [r14 - 16]
    mov ecx, [r14 - 8]
    rol eax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_rotr:
    VCHECK2
    mov eax, [r14 - 16]
    mov ecx, [r14 - 8]
    ror eax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

    ; ====================================================================
    ; i64 Unary & Binary Arithmetic (0x79..0x8A)
    ; ====================================================================
.op_i64_clz:
    VCHECK1
    mov rdx, [r14 - 8]
    test rdx, rdx
    jz .clz64_z
    bsr rcx, rdx
    mov eax, 63
    sub eax, ecx
    mov [r14 - 8], rax
    jmp .dispatch
.clz64_z:
    mov qword [r14 - 8], 64
    jmp .dispatch

.op_i64_ctz:
    VCHECK1
    mov rdx, [r14 - 8]
    test rdx, rdx
    jz .ctz64_z
    bsf rax, rdx
    mov [r14 - 8], rax
    jmp .dispatch
.ctz64_z:
    mov qword [r14 - 8], 64
    jmp .dispatch

.op_i64_popcnt:
    VCHECK1
    mov rdx, [r14 - 8]
    xor eax, eax
.pop64_l:
    test rdx, rdx
    jz .pop64_d
    lea rcx, [rdx - 1]
    and rdx, rcx
    inc eax
    jmp .pop64_l
.pop64_d:
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_add:
    VCHECK2
    mov rax, [r14 - 16]
    add rax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_sub:
    VCHECK2
    mov rax, [r14 - 16]
    sub rax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_mul:
    VCHECK2
    mov rax, [r14 - 16]
    imul rax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_div_s:
    VCHECK2
    mov rax, [r14 - 16]
    mov rcx, [r14 - 8]
    test rcx, rcx
    jz .trap
    mov rdx, 0x8000000000000000
    cmp rax, rdx
    jne .div64s_go
    cmp rcx, -1
    je .trap
.div64s_go:
    cqo
    idiv rcx
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_div_u:
    VCHECK2
    mov rax, [r14 - 16]
    mov rcx, [r14 - 8]
    test rcx, rcx
    jz .trap
    xor edx, edx
    div rcx
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_rem_s:
    VCHECK2
    mov rax, [r14 - 16]
    mov rcx, [r14 - 8]
    test rcx, rcx
    jz .trap
    mov rdx, 0x8000000000000000
    cmp rax, rdx
    jne .rem64s_go
    cmp rcx, -1
    jne .rem64s_go
    xor eax, eax
    jmp .rem64s_store
.rem64s_go:
    cqo
    idiv rcx
    mov rax, rdx
.rem64s_store:
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_rem_u:
    VCHECK2
    mov rax, [r14 - 16]
    mov rcx, [r14 - 8]
    test rcx, rcx
    jz .trap
    xor edx, edx
    div rcx
    sub r14, 8
    mov [r14 - 8], rdx
    jmp .dispatch

.op_i64_and:
    VCHECK2
    mov rax, [r14 - 16]
    and rax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_or:
    VCHECK2
    mov rax, [r14 - 16]
    or rax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_xor:
    VCHECK2
    mov rax, [r14 - 16]
    xor rax, [r14 - 8]
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_shl:
    VCHECK2
    mov rax, [r14 - 16]
    mov ecx, [r14 - 8]
    shl rax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_shr_s:
    VCHECK2
    mov rax, [r14 - 16]
    mov ecx, [r14 - 8]
    sar rax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_shr_u:
    VCHECK2
    mov rax, [r14 - 16]
    mov ecx, [r14 - 8]
    shr rax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_rotl:
    VCHECK2
    mov rax, [r14 - 16]
    mov ecx, [r14 - 8]
    rol rax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_rotr:
    VCHECK2
    mov rax, [r14 - 16]
    mov ecx, [r14 - 8]
    ror rax, cl
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

    ; ====================================================================
    ; f32 Arithmetic (SSE scalar)
    ; ====================================================================
.op_f32_abs:
    VCHECK1
    and dword [r14 - 8], 0x7FFFFFFF
    mov eax, [r14 - 8]
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_neg:
    VCHECK1
    xor dword [r14 - 8], 0x80000000
    mov eax, [r14 - 8]
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_trunc:
    VCHECK1
    mov eax, [r14 - 8]
    mov edx, eax
    and edx, 0x7FFFFFFF
    cmp edx, 0x4B000000
    jae .dispatch
    movd xmm0, eax
    cvttss2si ecx, xmm0
    cvtsi2ss xmm0, ecx
    movd ecx, xmm0
    and eax, 0x80000000         ; preserve -0.0 sign!
    or ecx, eax
    mov [r14 - 8], rcx
    jmp .dispatch

.op_f32_floor:
    VCHECK1
    mov eax, [r14 - 8]
    mov edx, eax
    and edx, 0x7FFFFFFF
    cmp edx, 0x4B000000
    jae .dispatch
    movd xmm0, eax
    cvttss2si ecx, xmm0
    cvtsi2ss xmm1, ecx
    ucomiss xmm1, xmm0
    jbe .f32fl_ok
    dec ecx
    cvtsi2ss xmm1, ecx
.f32fl_ok:
    movd ecx, xmm1
    test ecx, 0x7FFFFFFF
    jnz .f32fl_st
    and eax, 0x80000000
    or ecx, eax
.f32fl_st:
    mov [r14 - 8], rcx
    jmp .dispatch

.op_f32_ceil:
    VCHECK1
    mov eax, [r14 - 8]
    mov edx, eax
    and edx, 0x7FFFFFFF
    cmp edx, 0x4B000000
    jae .dispatch
    movd xmm0, eax
    cvttss2si ecx, xmm0
    cvtsi2ss xmm1, ecx
    ucomiss xmm0, xmm1
    jbe .f32ce_ok
    inc ecx
    cvtsi2ss xmm1, ecx
.f32ce_ok:
    movd ecx, xmm1
    test ecx, 0x7FFFFFFF
    jnz .f32ce_st
    and eax, 0x80000000
    or ecx, eax
.f32ce_st:
    mov [r14 - 8], rcx
    jmp .dispatch

.op_f32_nearest:
    VCHECK1
    mov eax, [r14 - 8]
    mov edx, eax
    and edx, 0x7FFFFFFF
    cmp edx, 0x4B000000
    jae .dispatch
    movd xmm0, eax
    cvtss2si ecx, xmm0
    cvtsi2ss xmm1, ecx
    movd ecx, xmm1
    test ecx, 0x7FFFFFFF
    jnz .f32ne_st
    and eax, 0x80000000
    or ecx, eax
.f32ne_st:
    mov [r14 - 8], rcx
    jmp .dispatch

.op_f32_sqrt:
    VCHECK1
    movd xmm0, [r14 - 8]
    sqrtss xmm0, xmm0
    movd eax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch

%macro F32_BIN 2
.op_f32_%1:
    VCHECK2
    movd xmm0, [r14 - 16]
    movd xmm1, [r14 - 8]
    %2 xmm0, xmm1
    movd eax, xmm0
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch
%endmacro

F32_BIN add, addss
F32_BIN sub, subss
F32_BIN mul, mulss
F32_BIN div, divss

.op_f32_min:
    VCHECK2
    mov eax, [r14 - 16]
    mov edx, [r14 - 8]
    movd xmm0, eax
    movd xmm1, edx
    ucomiss xmm0, xmm1
    jp .f32_nan
    jb .f32_ret_a
    ja .f32_ret_b
    or eax, edx                 ; min(+0.0, -0.0) == -0.0
    jmp .f32_ret_a
.f32_nan:
    mov eax, 0x7FC00000
    jmp .f32_ret_a
.f32_ret_b:
    mov eax, edx
.f32_ret_a:
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_max:
    VCHECK2
    mov eax, [r14 - 16]
    mov edx, [r14 - 8]
    movd xmm0, eax
    movd xmm1, edx
    ucomiss xmm0, xmm1
    jp .f32_nan
    ja .f32_ret_a
    jb .f32_ret_b
    and eax, edx                ; max(+0.0, -0.0) == +0.0
    jmp .f32_ret_a

.op_f32_copysign:
    VCHECK2
    mov eax, [r14 - 16]
    mov edx, [r14 - 8]
    and eax, 0x7FFFFFFF
    and edx, 0x80000000
    or eax, edx
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

    ; ====================================================================
    ; f64 Arithmetic (SSE2 xmm0/xmm1)
    ; ====================================================================
.op_f64_abs:
    VCHECK1
    mov rax, 0x7FFFFFFFFFFFFFFF
    and [r14 - 8], rax
    jmp .dispatch

.op_f64_neg:
    VCHECK1
    mov rax, 0x8000000000000000
    xor [r14 - 8], rax
    jmp .dispatch

.op_f64_trunc:
    VCHECK1
    mov rax, [r14 - 8]
    mov rdx, rax
    mov rcx, 0x7FFFFFFFFFFFFFFF
    and rdx, rcx
    cmp rdx, [rel c_f64_2p52]
    jae .dispatch
    movq xmm0, rax
    cvttsd2si rcx, xmm0
    cvtsi2sd xmm0, rcx
    movq rcx, xmm0
    mov rdx, 0x8000000000000000
    and rax, rdx
    or rcx, rax
    mov [r14 - 8], rcx
    jmp .dispatch

.op_f64_floor:
    VCHECK1
    mov rax, [r14 - 8]
    mov rdx, rax
    mov rcx, 0x7FFFFFFFFFFFFFFF
    and rdx, rcx
    cmp rdx, [rel c_f64_2p52]
    jae .dispatch
    movq xmm0, rax
    cvttsd2si rcx, xmm0
    cvtsi2sd xmm1, rcx
    ucomisd xmm1, xmm0
    jbe .f64fl_ok
    dec rcx
    cvtsi2sd xmm1, rcx
.f64fl_ok:
    movq rcx, xmm1
    mov rdx, 0x7FFFFFFFFFFFFFFF
    test rcx, rdx
    jnz .f64fl_st
    not rdx
    and rax, rdx
    or rcx, rax
.f64fl_st:
    mov [r14 - 8], rcx
    jmp .dispatch

.op_f64_ceil:
    VCHECK1
    mov rax, [r14 - 8]
    mov rdx, rax
    mov rcx, 0x7FFFFFFFFFFFFFFF
    and rdx, rcx
    cmp rdx, [rel c_f64_2p52]
    jae .dispatch
    movq xmm0, rax
    cvttsd2si rcx, xmm0
    cvtsi2sd xmm1, rcx
    ucomisd xmm0, xmm1
    jbe .f64ce_ok
    inc rcx
    cvtsi2sd xmm1, rcx
.f64ce_ok:
    movq rcx, xmm1
    mov rdx, 0x7FFFFFFFFFFFFFFF
    test rcx, rdx
    jnz .f64ce_st
    not rdx
    and rax, rdx
    or rcx, rax
.f64ce_st:
    mov [r14 - 8], rcx
    jmp .dispatch

.op_f64_nearest:
    VCHECK1
    mov rax, [r14 - 8]
    mov rdx, rax
    mov rcx, 0x7FFFFFFFFFFFFFFF
    and rdx, rcx
    cmp rdx, [rel c_f64_2p52]
    jae .dispatch
    movq xmm0, rax
    cvtsd2si rcx, xmm0
    cvtsi2sd xmm1, rcx
    movq rcx, xmm1
    mov rdx, 0x7FFFFFFFFFFFFFFF
    test rcx, rdx
    jnz .f64ne_st
    not rdx
    and rax, rdx
    or rcx, rax
.f64ne_st:
    mov [r14 - 8], rcx
    jmp .dispatch

.op_f64_sqrt:
    VCHECK1
    movq xmm0, [r14 - 8]
    sqrtsd xmm0, xmm0
    movq [r14 - 8], xmm0
    jmp .dispatch

%macro F64_BIN 2
.op_f64_%1:
    VCHECK2
    movq xmm0, [r14 - 16]
    movq xmm1, [r14 - 8]
    %2 xmm0, xmm1
    sub r14, 8
    movq [r14 - 8], xmm0
    jmp .dispatch
%endmacro

F64_BIN add, addsd
F64_BIN sub, subsd
F64_BIN mul, mulsd
F64_BIN div, divsd

.op_f64_min:
    VCHECK2
    mov rax, [r14 - 16]
    mov rdx, [r14 - 8]
    movq xmm0, rax
    movq xmm1, rdx
    ucomisd xmm0, xmm1
    jp .f64_nan
    jb .f64_ret_a
    ja .f64_ret_b
    or rax, rdx
    jmp .f64_ret_a
.f64_nan:
    mov rax, 0x7FF8000000000000
    jmp .f64_ret_a
.f64_ret_b:
    mov rax, rdx
.f64_ret_a:
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

.op_f64_max:
    VCHECK2
    mov rax, [r14 - 16]
    mov rdx, [r14 - 8]
    movq xmm0, rax
    movq xmm1, rdx
    ucomisd xmm0, xmm1
    jp .f64_nan
    ja .f64_ret_a
    jb .f64_ret_b
    and rax, rdx
    jmp .f64_ret_a

.op_f64_copysign:
    VCHECK2
    mov rax, [r14 - 16]
    mov rdx, [r14 - 8]
    mov rcx, 0x7FFFFFFFFFFFFFFF
    and rax, rcx
    not rcx
    and rdx, rcx
    or rax, rdx
    sub r14, 8
    mov [r14 - 8], rax
    jmp .dispatch

    ; ====================================================================
    ; Numeric Conversions (0xA7..0xC4) with Spec-Compliant Trapping Truncs
    ; ====================================================================
.op_i32_wrap_i64:
    VCHECK1
    mov eax, [r14 - 8]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_trunc_f32_s:
    VCHECK1
    movd xmm0, [r14 - 8]
    ucomiss xmm0, xmm0
    jp .trap
    ucomiss xmm0, [rel c_f32_i32_max]
    jae .trap
    ucomiss xmm0, [rel c_f32_i32_min]
    jb .trap
    cvttss2si eax, xmm0
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_trunc_f32_u:
    VCHECK1
    movd xmm0, [r14 - 8]
    ucomiss xmm0, xmm0
    jp .trap
    ucomiss xmm0, [rel c_f32_neg1]
    jbe .trap
    ucomiss xmm0, [rel c_f32_u32_max]
    jae .trap
    cvttss2si rax, xmm0
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_trunc_f64_s:
    VCHECK1
    movq xmm0, [r14 - 8]
    ucomisd xmm0, xmm0
    jp .trap
    ucomisd xmm0, [rel c_f64_i32_max]
    jae .trap
    ucomisd xmm0, [rel c_f64_i32_minm]
    jbe .trap
    cvttsd2si eax, xmm0
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_trunc_f64_u:
    VCHECK1
    movq xmm0, [r14 - 8]
    ucomisd xmm0, xmm0
    jp .trap
    ucomisd xmm0, [rel c_f64_neg1]
    jbe .trap
    ucomisd xmm0, [rel c_f64_u32_max]
    jae .trap
    cvttsd2si rax, xmm0
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_extend_i32_s:
    VCHECK1
    movsxd rax, dword [r14 - 8]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_extend_i32_u:
    VCHECK1
    mov eax, [r14 - 8]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_trunc_f32_s:
    VCHECK1
    movd xmm0, [r14 - 8]
    ucomiss xmm0, xmm0
    jp .trap
    ucomiss xmm0, [rel c_f32_i64_max]
    jae .trap
    ucomiss xmm0, [rel c_f32_i64_min]
    jb .trap
    cvttss2si rax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_trunc_f32_u:
    VCHECK1
    movd xmm0, [r14 - 8]
    ucomiss xmm0, xmm0
    jp .trap
    ucomiss xmm0, [rel c_f32_neg1]
    jbe .trap
    ucomiss xmm0, [rel c_f32_u64_max]
    jae .trap
    ucomiss xmm0, [rel c_f32_i64_max]
    jae .tf32_u64_hi
    cvttss2si rax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch
.tf32_u64_hi:
    subss xmm0, [rel c_f32_i64_max]
    cvttss2si rax, xmm0
    mov rdx, 0x8000000000000000
    or rax, rdx
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_trunc_f64_s:
    VCHECK1
    movq xmm0, [r14 - 8]
    ucomisd xmm0, xmm0
    jp .trap
    ucomisd xmm0, [rel c_f64_i64_max]
    jae .trap
    ucomisd xmm0, [rel c_f64_i64_min]
    jb .trap
    cvttsd2si rax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_trunc_f64_u:
    VCHECK1
    movq xmm0, [r14 - 8]
    ucomisd xmm0, xmm0
    jp .trap
    ucomisd xmm0, [rel c_f64_neg1]
    jbe .trap
    ucomisd xmm0, [rel c_f64_u64_max]
    jae .trap
    ucomisd xmm0, [rel c_f64_i64_max]
    jae .tf64_u64_hi
    cvttsd2si rax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch
.tf64_u64_hi:
    subsd xmm0, [rel c_f64_i64_max]
    cvttsd2si rax, xmm0
    mov rdx, 0x8000000000000000
    or rax, rdx
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_convert_i32_s:
    VCHECK1
    mov eax, [r14 - 8]
    cvtsi2ss xmm0, eax
    movd eax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_convert_i32_u:
    VCHECK1
    mov eax, [r14 - 8]
    cvtsi2ss xmm0, rax
    movd eax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_convert_i64_s:
    VCHECK1
    mov rax, [r14 - 8]
    cvtsi2ss xmm0, rax
    movd eax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_convert_i64_u:
    VCHECK1
    mov rax, [r14 - 8]
    test rax, rax
    js .f32_u64_hi
    cvtsi2ss xmm0, rax
    movd eax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch
.f32_u64_hi:
    mov rdx, rax
    shr rax, 1
    and edx, 1
    or rax, rdx
    cvtsi2ss xmm0, rax
    addss xmm0, xmm0
    movd eax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch

.op_f32_demote_f64:
    VCHECK1
    movq xmm0, [r14 - 8]
    cvtsd2ss xmm0, xmm0
    movd eax, xmm0
    mov [r14 - 8], rax
    jmp .dispatch

.op_f64_promote_f32:
    VCHECK1
    movd xmm0, [r14 - 8]
    cvtss2sd xmm0, xmm0
    movq [r14 - 8], xmm0
    jmp .dispatch

.op_i32_extend8_s:
    VCHECK1
    movsx eax, byte [r14 - 8]
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch

.op_i32_extend16_s:
    VCHECK1
    movsx eax, word [r14 - 8]
    mov eax, eax
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_extend8_s:
    VCHECK1
    movsx rax, byte [r14 - 8]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_extend16_s:
    VCHECK1
    movsx rax, word [r14 - 8]
    mov [r14 - 8], rax
    jmp .dispatch

.op_i64_extend32_s:
    VCHECK1
    movsxd rax, dword [r14 - 8]
    mov [r14 - 8], rax
    jmp .dispatch

.op_f64_convert_i32_s:
    VCHECK1
    mov eax, [r14 - 8]
    cvtsi2sd xmm0, eax
    movq [r14 - 8], xmm0
    jmp .dispatch

.op_f64_convert_i32_u:
    VCHECK1
    mov eax, [r14 - 8]
    cvtsi2sd xmm0, rax
    movq [r14 - 8], xmm0
    jmp .dispatch

.op_f64_convert_i64_s:
    VCHECK1
    mov rax, [r14 - 8]
    cvtsi2sd xmm0, rax
    movq [r14 - 8], xmm0
    jmp .dispatch

.op_f64_convert_i64_u:
    VCHECK1
    mov rax, [r14 - 8]
    test rax, rax
    js .f64_u64_hi
    cvtsi2sd xmm0, rax
    movq [r14 - 8], xmm0
    jmp .dispatch
.f64_u64_hi:
    mov rdx, rax
    shr rax, 1
    and edx, 1
    or rax, rdx
    cvtsi2sd xmm0, rax
    addsd xmm0, xmm0
    movq [r14 - 8], xmm0
    jmp .dispatch

    ; ====================================================================
    ; Execution Exit Paths
    ; ====================================================================
.exec_ok_exit:
    mov r9, [rsp + 16]
    test r9, r9
    jz .ret_ok
    mov eax, [rbx + WI_EXIT_CODE]
    movsxd rax, eax
    mov [r9], rax
    jmp .ret_ok

.exec_ok:
    mov r9, [rsp + 16]
    test r9, r9
    jz .ret_ok
    mov r10, [rsp + 32]
    mov ecx, [r10 + WT_RES_CNT]
    test ecx, ecx
    je .ret_zero_out
    ; Write primary return value (and any multi-value slots if caller passed an array)
    mov r8, rcx
    shl r8, 3
    mov r11, r14
    sub r11, r8
    mov rax, [r11]
    cmp byte [r10 + WT_FIRST_RESULT], 0x7F
    jne .store_out
    movsxd rax, eax
.store_out:
    mov [r9], rax
    jmp .ret_ok
.ret_zero_out:
    mov qword [r9], 0
.ret_ok:
    xor eax, eax
    jmp .ret_fin

.trap:
.ret_err:
    mov rax, -1
.ret_fin:
    add rsp, 40
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    ; ====================================================================
    ; 256-Entry Relative Jump Table (0x00..0xFF)
    ; ====================================================================
    align 4
.wasm_op_table:
    ; 0x00..0x0F
    dd .op_trap         - .wasm_op_table     ; 0x00 unreachable
    dd .op_nop          - .wasm_op_table     ; 0x01 nop
    dd .op_block        - .wasm_op_table     ; 0x02 block
    dd .op_loop         - .wasm_op_table     ; 0x03 loop
    dd .op_if           - .wasm_op_table     ; 0x04 if
    dd .op_else         - .wasm_op_table     ; 0x05 else
    dd .op_trap         - .wasm_op_table     ; 0x06
    dd .op_trap         - .wasm_op_table     ; 0x07
    dd .op_trap         - .wasm_op_table     ; 0x08
    dd .op_trap         - .wasm_op_table     ; 0x09
    dd .op_trap         - .wasm_op_table     ; 0x0A
    dd .op_end          - .wasm_op_table     ; 0x0B end
    dd .op_br           - .wasm_op_table     ; 0x0C br
    dd .op_br_if        - .wasm_op_table     ; 0x0D br_if
    dd .op_br_table     - .wasm_op_table     ; 0x0E br_table
    dd .op_return       - .wasm_op_table     ; 0x0F return

    ; 0x10..0x1F
    dd .op_call         - .wasm_op_table     ; 0x10 call
    dd .op_call_indirect - .wasm_op_table    ; 0x11 call_indirect
    times 8 dd .op_trap - .wasm_op_table     ; 0x12..0x19
    dd .op_drop         - .wasm_op_table     ; 0x1A drop
    dd .op_select       - .wasm_op_table     ; 0x1B select
    dd .op_select_t     - .wasm_op_table     ; 0x1C select (typed)
    times 3 dd .op_trap - .wasm_op_table     ; 0x1D..0x1F

    ; 0x20..0x2F
    dd .op_local_get    - .wasm_op_table     ; 0x20 local.get
    dd .op_local_set    - .wasm_op_table     ; 0x21 local.set
    dd .op_local_tee    - .wasm_op_table     ; 0x22 local.tee
    dd .op_global_get   - .wasm_op_table     ; 0x23 global.get
    dd .op_global_set   - .wasm_op_table     ; 0x24 global.set
    times 3 dd .op_trap - .wasm_op_table     ; 0x25..0x27
    dd .op_i32_load     - .wasm_op_table     ; 0x28 i32.load
    dd .op_i64_load     - .wasm_op_table     ; 0x29 i64.load
    dd .op_i32_load     - .wasm_op_table     ; 0x2A f32.load
    dd .op_i64_load     - .wasm_op_table     ; 0x2B f64.load
    dd .op_i32_load8_s  - .wasm_op_table     ; 0x2C i32.load8_s
    dd .op_i32_load8_u  - .wasm_op_table     ; 0x2D i32.load8_u
    dd .op_i32_load16_s - .wasm_op_table     ; 0x2E i32.load16_s
    dd .op_i32_load16_u - .wasm_op_table     ; 0x2F i32.load16_u

    ; 0x30..0x3F
    dd .op_i64_load8_s  - .wasm_op_table     ; 0x30 i64.load8_s
    dd .op_i32_load8_u  - .wasm_op_table     ; 0x31 i64.load8_u
    dd .op_i64_load16_s - .wasm_op_table     ; 0x32 i64.load16_s
    dd .op_i32_load16_u - .wasm_op_table     ; 0x33 i64.load16_u
    dd .op_i64_load32_s - .wasm_op_table     ; 0x34 i64.load32_s
    dd .op_i32_load     - .wasm_op_table     ; 0x35 i64.load32_u
    dd .op_i32_store    - .wasm_op_table     ; 0x36 i32.store
    dd .op_i64_store    - .wasm_op_table     ; 0x37 i64.store
    dd .op_i32_store    - .wasm_op_table     ; 0x38 f32.store
    dd .op_i64_store    - .wasm_op_table     ; 0x39 f64.store
    dd .op_i32_store8   - .wasm_op_table     ; 0x3A i32.store8
    dd .op_i32_store16  - .wasm_op_table     ; 0x3B i32.store16
    dd .op_i32_store8   - .wasm_op_table     ; 0x3C i64.store8
    dd .op_i32_store16  - .wasm_op_table     ; 0x3D i64.store16
    dd .op_i32_store    - .wasm_op_table     ; 0x3E i64.store32
    dd .op_mem_size     - .wasm_op_table     ; 0x3F memory.size

    ; 0x40..0x4F
    dd .op_mem_grow     - .wasm_op_table     ; 0x40 memory.grow
    dd .op_i32_const    - .wasm_op_table     ; 0x41 i32.const
    dd .op_i64_const    - .wasm_op_table     ; 0x42 i64.const
    dd .op_f32_const    - .wasm_op_table     ; 0x43 f32.const
    dd .op_f64_const    - .wasm_op_table     ; 0x44 f64.const
    dd .op_i32_eqz      - .wasm_op_table     ; 0x45 i32.eqz
    dd .op_i32_eq       - .wasm_op_table     ; 0x46 i32.eq
    dd .op_i32_ne       - .wasm_op_table     ; 0x47 i32.ne
    dd .op_i32_lt_s     - .wasm_op_table     ; 0x48 i32.lt_s
    dd .op_i32_lt_u     - .wasm_op_table     ; 0x49 i32.lt_u
    dd .op_i32_gt_s     - .wasm_op_table     ; 0x4A i32.gt_s
    dd .op_i32_gt_u     - .wasm_op_table     ; 0x4B i32.gt_u
    dd .op_i32_le_s     - .wasm_op_table     ; 0x4C i32.le_s
    dd .op_i32_le_u     - .wasm_op_table     ; 0x4D i32.le_u
    dd .op_i32_ge_s     - .wasm_op_table     ; 0x4E i32.ge_s
    dd .op_i32_ge_u     - .wasm_op_table     ; 0x4F i32.ge_u

    ; 0x50..0x5F
    dd .op_i64_eqz      - .wasm_op_table     ; 0x50 i64.eqz
    dd .op_i64_eq       - .wasm_op_table     ; 0x51 i64.eq
    dd .op_i64_ne       - .wasm_op_table     ; 0x52 i64.ne
    dd .op_i64_lt_s     - .wasm_op_table     ; 0x53 i64.lt_s
    dd .op_i64_lt_u     - .wasm_op_table     ; 0x54 i64.lt_u
    dd .op_i64_gt_s     - .wasm_op_table     ; 0x55 i64.gt_s
    dd .op_i64_gt_u     - .wasm_op_table     ; 0x56 i64.gt_u
    dd .op_i64_le_s     - .wasm_op_table     ; 0x57 i64.le_s
    dd .op_i64_le_u     - .wasm_op_table     ; 0x58 i64.le_u
    dd .op_i64_ge_s     - .wasm_op_table     ; 0x59 i64.ge_s
    dd .op_i64_ge_u     - .wasm_op_table     ; 0x5A i64.ge_u
    dd .op_f32_eq       - .wasm_op_table     ; 0x5B f32.eq
    dd .op_f32_ne       - .wasm_op_table     ; 0x5C f32.ne
    dd .op_f32_lt       - .wasm_op_table     ; 0x5D f32.lt
    dd .op_f32_gt       - .wasm_op_table     ; 0x5E f32.gt
    dd .op_f32_le       - .wasm_op_table     ; 0x5F f32.le

    ; 0x60..0x6F
    dd .op_f32_ge       - .wasm_op_table     ; 0x60 f32.ge
    dd .op_f64_eq       - .wasm_op_table     ; 0x61 f64.eq
    dd .op_f64_ne       - .wasm_op_table     ; 0x62 f64.ne
    dd .op_f64_lt       - .wasm_op_table     ; 0x63 f64.lt
    dd .op_f64_gt       - .wasm_op_table     ; 0x64 f64.gt
    dd .op_f64_le       - .wasm_op_table     ; 0x65 f64.le
    dd .op_f64_ge       - .wasm_op_table     ; 0x66 f64.ge
    dd .op_i32_clz      - .wasm_op_table     ; 0x67 i32.clz
    dd .op_i32_ctz      - .wasm_op_table     ; 0x68 i32.ctz
    dd .op_i32_popcnt   - .wasm_op_table     ; 0x69 i32.popcnt
    dd .op_i32_add      - .wasm_op_table     ; 0x6A i32.add
    dd .op_i32_sub      - .wasm_op_table     ; 0x6B i32.sub
    dd .op_i32_mul      - .wasm_op_table     ; 0x6C i32.mul
    dd .op_i32_div_s    - .wasm_op_table     ; 0x6D i32.div_s
    dd .op_i32_div_u    - .wasm_op_table     ; 0x6E i32.div_u
    dd .op_i32_rem_s    - .wasm_op_table     ; 0x6F i32.rem_s

    ; 0x70..0x7F
    dd .op_i32_rem_u    - .wasm_op_table     ; 0x70 i32.rem_u
    dd .op_i32_and      - .wasm_op_table     ; 0x71 i32.and
    dd .op_i32_or       - .wasm_op_table     ; 0x72 i32.or
    dd .op_i32_xor      - .wasm_op_table     ; 0x73 i32.xor
    dd .op_i32_shl      - .wasm_op_table     ; 0x74 i32.shl
    dd .op_i32_shr_s    - .wasm_op_table     ; 0x75 i32.shr_s
    dd .op_i32_shr_u    - .wasm_op_table     ; 0x76 i32.shr_u
    dd .op_i32_rotl     - .wasm_op_table     ; 0x77 i32.rotl
    dd .op_i32_rotr     - .wasm_op_table     ; 0x78 i32.rotr
    dd .op_i64_clz      - .wasm_op_table     ; 0x79 i64.clz
    dd .op_i64_ctz      - .wasm_op_table     ; 0x7A i64.ctz
    dd .op_i64_popcnt   - .wasm_op_table     ; 0x7B i64.popcnt
    dd .op_i64_add      - .wasm_op_table     ; 0x7C i64.add
    dd .op_i64_sub      - .wasm_op_table     ; 0x7D i64.sub
    dd .op_i64_mul      - .wasm_op_table     ; 0x7E i64.mul
    dd .op_i64_div_s    - .wasm_op_table     ; 0x7F i64.div_s

    ; 0x80..0x8F
    dd .op_i64_div_u    - .wasm_op_table     ; 0x80 i64.div_u
    dd .op_i64_rem_s    - .wasm_op_table     ; 0x81 i64.rem_s
    dd .op_i64_rem_u    - .wasm_op_table     ; 0x82 i64.rem_u
    dd .op_i64_and      - .wasm_op_table     ; 0x83 i64.and
    dd .op_i64_or       - .wasm_op_table     ; 0x84 i64.or
    dd .op_i64_xor      - .wasm_op_table     ; 0x85 i64.xor
    dd .op_i64_shl      - .wasm_op_table     ; 0x86 i64.shl
    dd .op_i64_shr_s    - .wasm_op_table     ; 0x87 i64.shr_s
    dd .op_i64_shr_u    - .wasm_op_table     ; 0x88 i64.shr_u
    dd .op_i64_rotl     - .wasm_op_table     ; 0x89 i64.rotl
    dd .op_i64_rotr     - .wasm_op_table     ; 0x8A i64.rotr
    dd .op_f32_abs      - .wasm_op_table     ; 0x8B f32.abs
    dd .op_f32_neg      - .wasm_op_table     ; 0x8C f32.neg
    dd .op_f32_ceil     - .wasm_op_table     ; 0x8D f32.ceil
    dd .op_f32_floor    - .wasm_op_table     ; 0x8E f32.floor
    dd .op_f32_trunc    - .wasm_op_table     ; 0x8F f32.trunc

    ; 0x90..0x9F
    dd .op_f32_nearest  - .wasm_op_table     ; 0x90 f32.nearest
    dd .op_f32_sqrt     - .wasm_op_table     ; 0x91 f32.sqrt
    dd .op_f32_add      - .wasm_op_table     ; 0x92 f32.add
    dd .op_f32_sub      - .wasm_op_table     ; 0x93 f32.sub
    dd .op_f32_mul      - .wasm_op_table     ; 0x94 f32.mul
    dd .op_f32_div      - .wasm_op_table     ; 0x95 f32.div
    dd .op_f32_min      - .wasm_op_table     ; 0x96 f32.min
    dd .op_f32_max      - .wasm_op_table     ; 0x97 f32.max
    dd .op_f32_copysign - .wasm_op_table     ; 0x98 f32.copysign
    dd .op_f64_abs      - .wasm_op_table     ; 0x99 f64.abs
    dd .op_f64_neg      - .wasm_op_table     ; 0x9A f64.neg
    dd .op_f64_ceil     - .wasm_op_table     ; 0x9B f64.ceil
    dd .op_f64_floor    - .wasm_op_table     ; 0x9C f64.floor
    dd .op_f64_trunc    - .wasm_op_table     ; 0x9D f64.trunc
    dd .op_f64_nearest  - .wasm_op_table     ; 0x9E f64.nearest
    dd .op_f64_sqrt     - .wasm_op_table     ; 0x9F f64.sqrt

    ; 0xA0..0xAF
    dd .op_f64_add      - .wasm_op_table     ; 0xA0 f64.add
    dd .op_f64_sub      - .wasm_op_table     ; 0xA1 f64.sub
    dd .op_f64_mul      - .wasm_op_table     ; 0xA2 f64.mul
    dd .op_f64_div      - .wasm_op_table     ; 0xA3 f64.div
    dd .op_f64_min      - .wasm_op_table     ; 0xA4 f64.min
    dd .op_f64_max      - .wasm_op_table     ; 0xA5 f64.max
    dd .op_f64_copysign - .wasm_op_table     ; 0xA6 f64.copysign
    dd .op_i32_wrap_i64 - .wasm_op_table     ; 0xA7 i32.wrap_i64
    dd .op_i32_trunc_f32_s - .wasm_op_table  ; 0xA8 i32.trunc_f32_s
    dd .op_i32_trunc_f32_u - .wasm_op_table  ; 0xA9 i32.trunc_f32_u
    dd .op_i32_trunc_f64_s - .wasm_op_table  ; 0xAA i32.trunc_f64_s
    dd .op_i32_trunc_f64_u - .wasm_op_table  ; 0xAB i32.trunc_f64_u
    dd .op_i64_extend_i32_s - .wasm_op_table ; 0xAC i64.extend_i32_s
    dd .op_i64_extend_i32_u - .wasm_op_table ; 0xAD i64.extend_i32_u
    dd .op_i64_trunc_f32_s - .wasm_op_table  ; 0xAE i64.trunc_f32_s
    dd .op_i64_trunc_f32_u - .wasm_op_table  ; 0xAF i64.trunc_f32_u

    ; 0xB0..0xBF
    dd .op_i64_trunc_f64_s - .wasm_op_table  ; 0xB0 i64.trunc_f64_s
    dd .op_i64_trunc_f64_u - .wasm_op_table  ; 0xB1 i64.trunc_f64_u
    dd .op_f32_convert_i32_s - .wasm_op_table ; 0xB2 f32.convert_i32_s
    dd .op_f32_convert_i32_u - .wasm_op_table ; 0xB3 f32.convert_i32_u
    dd .op_f32_convert_i64_s - .wasm_op_table ; 0xB4 f32.convert_i64_s
    dd .op_f32_convert_i64_u - .wasm_op_table ; 0xB5 f32.convert_i64_u
    dd .op_f32_demote_f64 - .wasm_op_table    ; 0xB6 f32.demote_f64
    dd .op_f64_convert_i32_s - .wasm_op_table ; 0xB7 f64.convert_i32_s
    dd .op_f64_convert_i32_u - .wasm_op_table ; 0xB8 f64.convert_i32_u
    dd .op_f64_convert_i64_s - .wasm_op_table ; 0xB9 f64.convert_i64_s
    dd .op_f64_convert_i64_u - .wasm_op_table ; 0xBA f64.convert_i64_u
    dd .op_f64_promote_f32 - .wasm_op_table   ; 0xBB f64.promote_f32
    dd .op_nop          - .wasm_op_table     ; 0xBC i32.reinterpret_f32
    dd .op_nop          - .wasm_op_table     ; 0xBD i64.reinterpret_f64
    dd .op_nop          - .wasm_op_table     ; 0xBE f32.reinterpret_i32
    dd .op_nop          - .wasm_op_table     ; 0xBF f64.reinterpret_i64

    ; 0xC0..0xFF (Sign-extension + 0xFC prefix)
    dd .op_i32_extend8_s  - .wasm_op_table   ; 0xC0 i32.extend8_s
    dd .op_i32_extend16_s - .wasm_op_table   ; 0xC1 i32.extend16_s
    dd .op_i64_extend8_s  - .wasm_op_table   ; 0xC2 i64.extend8_s
    dd .op_i64_extend16_s - .wasm_op_table   ; 0xC3 i64.extend16_s
    dd .op_i64_extend32_s - .wasm_op_table   ; 0xC4 i64.extend32_s
    times 55 dd .op_trap  - .wasm_op_table   ; 0xC5..0xFB
    dd .op_fc_prefix      - .wasm_op_table   ; 0xFC bulk memory & saturating trunc
    times 3 dd .op_trap   - .wasm_op_table   ; 0xFD..0xFF
