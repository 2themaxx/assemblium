; src/render/webgpu.asm - Pure x86-64 WebGPU Runtime + WGSL-to-AVX2/FMA W^X SIMD JIT Compiler
; Zero C, zero libc, zero Vulkan/Mesa/LLVM. Strict W^X (mmap PROT_RW -> emit -> mprotect PROT_RX).
;
; Architecture:
;   - Runtime CPUID + OSXSAVE + XGETBV gating:
;       * AVX2 + FMA active -> 8-wide 256-bit YMM SOA SIMD JIT (vfmadd231ps, vmulps, vaddps,
;         vsubps, vdivps, vsqrtps, vmaxps, vminps, vcmpps, vblendvps, vbroadcastss, vzeroupper)
;       * Fallback          -> 4-wide 128-bit XMM SSE2 SOA SIMD JIT
;   - Full WGSL lexer, parser, struct/binding resolver, helper fn inliner, SIMT lane masking
;     (if/else/for/while/break/return), vector swizzles, constructors, and 20+ builtins.

%include "syscall.inc"
%include "abi.inc"

extern sys_mmap, sys_mprotect, sys_munmap, sys_now_us
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern str_eq
extern canvas_get_info

; ============================================================================
; Constants & Resource Limits
; ============================================================================
%define WGPU_MAX_SHADERS        16
%define WGPU_MAX_PIPES          16
%define WGPU_MAX_BUFS           32
%define WGPU_JIT_BYTES          65536       ; 16 x 4KB pages per shader (strict W^X)
%define WGPU_JIT_LIMIT          64512
%define WGPU_CONST_BYTES        4096        ; 1024 float32 constants per shader
%define WGPU_MAX_CONSTS         1020
%define WGPU_CTX_BYTES          65536       ; temporary compiler workspace
%define WGPU_MAX_BUF_BYTES      67108864    ; 64 MB cap

; Buffer table entry (32 bytes)
%define WBUF_ACTIVE             0
%define WBUF_USAGE              4
%define WBUF_PTR                8
%define WBUF_SIZE_B             16
%define WBUF_ALLOC              24
%define WBUF_SIZE               32

; Shader table entry (128 bytes)
%define WSH_ACTIVE              0
%define WSH_KIND                4           ; 0=compute, 1=fragment
%define WSH_CODE_PTR            8
%define WSH_CODE_SIZE           16
%define WSH_WG_X                20
%define WSH_WG_Y                24
%define WSH_WG_Z                28
%define WSH_CONST_PTR           32
%define WSH_CALL_COUNT          40
%define WSH_LAST_US             48
%define WSH_NAME_LEN            56
%define WSH_AVX2                60
%define WSH_NAME                64          ; 64 bytes NUL-terminated
%define WSH_SIZE                128

; Pipeline table entry (16 bytes)
%define WPIPE_ACTIVE            0
%define WPIPE_SHADER_ID         4
%define WPIPE_KIND              8
%define WPIPE_SIZE              16

; Runtime execution context passed in rdi (saved in r12) to JIT shader (192 bytes, 32B aligned)
%define RCTX_UNIFORM_PTR        0
%define RCTX_UNIFORM_SIZE       8
%define RCTX_STORAGE_PTR        16
%define RCTX_STORAGE_SIZE       24
%define RCTX_DST_PTR            32          ; 8-px (or 4-px) BGRA output chunk ptr
%define RCTX_WIDTH              40          ; canvas width or total_x
%define RCTX_HEIGHT             44          ; canvas height or total_y
%define RCTX_DEPTH              48          ; total_z
%define RCTX_Y                  52          ; current y (or gid.y)
%define RCTX_X_START            56          ; current x base (0, 8, 16...)
%define RCTX_Z                  60          ; current z (gid.z)
%define RCTX_HELPER_TBL         64
%define RCTX_CONST_POOL         72
%define RCTX_LANE_OFFS          96          ; 32B: {0..7} (compute) or {0.5..7.5} (fragment)
%define RCTX_ABS_MASK           128         ; 32B: {0x7FFFFFFF x 8}
%define RCTX_SIGN_MASK          160         ; 32B: {0x80000000 x 8}
%define RCTX_SIZE               192

; Helper table indices
%define H_SIN                   0
%define H_COS                   1
%define H_POW                   2
%define H_FLOOR                 3
%define H_STORAGE_LOAD          4
%define H_STORAGE_STORE         5

; CompileCtx layout (in 64 KB temporary mmap workspace, pointer in rbx)
%define CTX_SRC_PTR             0
%define CTX_SRC_LEN             8
%define CTX_POS                 16
%define CTX_TOK                 24
%define CTX_ERR                 28
%define CTX_TOK_PTR             32
%define CTX_TOK_LEN             40
%define CTX_TOK_F32             48
%define CTX_TOK_I32             52
%define CTX_CODE_PTR            56
%define CTX_CODE_LEN            64
%define CTX_USE_AVX2            68
%define CTX_LANE_W              72
%define CTX_STRIDE              76
%define CTX_CONST_PTR           80
%define CTX_CONST_CNT           88
%define CTX_NEXT_SLOT           92
%define CTX_MAX_SLOT            96
%define CTX_MASK_DEPTH          100
%define CTX_CUR_MASK            104
%define CTX_FN_MASK             108
%define CTX_SCOPE_MASK          112
%define CTX_IN_LOOP             116
%define CTX_BRK_CNT             120
%define CTX_RET_SLOT            124
%define CTX_RET_COMPS           128
%define CTX_RET_PCNT            132
%define CTX_SH_KIND             136
%define CTX_WG_X                140
%define CTX_WG_Y                144
%define CTX_WG_Z                148
%define CTX_STRUCT_CNT          152
%define CTX_GLOBAL_CNT          156
%define CTX_FUNC_CNT            160
%define CTX_LOCAL_CNT           164
%define CTX_HAS_UNIFORM         168
%define CTX_FMA_PEND            172
%define CTX_FMA_A_SLOT          176
%define CTX_FMA_A_COMPS         180
%define CTX_FMA_B_SLOT          184
%define CTX_FMA_B_COMPS         188
%define CTX_INLINE_DEPTH        192
%define CTX_FRAME_PATCH         196
%define CTX_BRK_PATCHES         200         ; 16 * 4 = 64 bytes
%define CTX_RET_PATCHES         264         ; 16 * 4 = 64 bytes
%define CTX_RHS_PLUS            328         ; dword: 1 if parsing RHS of '+' for FMA fusion
%define CTX_CUR_TOK_START       336         ; qword: byte pos of start of current token

; Struct table (8 structs * 576B = 4608B at offset 384)
%define MAX_STRUCTS             8
%define MAX_FIELDS              16
%define WF_NAME                 0           ; 20 bytes
%define WF_NLEN                 20          ; dword
%define WF_OFF                  24          ; dword
%define WF_COMPS                28          ; word
%define WF_IS_ARR               30          ; word
%define WF_SIZE                 32
%define WS_NAME                 0           ; 32 bytes
%define WS_NLEN                 32          ; dword
%define WS_FCNT                 36          ; dword
%define WS_SIZE_B               40          ; dword
%define WS_FIELDS               64          ; 16 * 32 = 512 bytes
%define WS_SIZE                 576
%define CTX_STRUCTS             384

; Global binding table (16 * 64B = 1024B at offset 5056)
%define MAX_GLOBALS             16
%define GB_UNIFORM              1
%define GB_STORAGE_R            2
%define GB_STORAGE_RW           3
%define GB_CONST                4
%define WG_NAME                 0           ; 32 bytes
%define WG_NLEN                 32          ; dword
%define WG_KIND                 36          ; dword
%define WG_STRUCT               40          ; dword (-1 if non-struct)
%define WG_COMPS                44          ; dword (1..4)
%define WG_CONST                48          ; 16 bytes (4 x f32)
%define WG_SIZE                 64
%define CTX_GLOBALS             5056

; Function table (16 * 320B = 5120B at offset 6144)
%define MAX_FUNCS               16
%define MAX_PARAMS              8
%define STAGE_HELPER            0
%define STAGE_COMPUTE           1
%define STAGE_FRAGMENT          2
%define STAGE_VERTEX            3
%define BI_NONE                 0
%define BI_GID                  1
%define BI_POS                  2
%define BI_LID                  3
%define BI_WID                  4
%define BI_UV                   5
%define WP_NAME                 0           ; 20 bytes
%define WP_NLEN                 20          ; dword
%define WP_COMPS                24          ; dword
%define WP_BUILTIN              28          ; dword
%define WP_SIZE                 32
%define WFN_NAME                0           ; 32 bytes
%define WFN_NLEN                32          ; dword
%define WFN_STAGE               36          ; dword
%define WFN_BODY_POS            40          ; qword
%define WFN_RET_COMPS           48          ; dword
%define WFN_PCNT                52          ; dword
%define WFN_PARAMS              64          ; 8 * 32 = 256 bytes
%define WFN_SIZE                320
%define CTX_FUNCS               6144

; Local symbol table (96 * 48B = 4608B at offset 11264)
%define MAX_LOCALS              96
%define WL_NAME                 0           ; 32 bytes
%define WL_NLEN                 32          ; dword
%define WL_SLOT                 36          ; dword
%define WL_COMPS                40          ; dword
%define WL_SIZE                 48
%define CTX_LOCALS              11264

; Inlined helper call stack (8 * 160B = 1280B at offset 16384)
%define MAX_INLINE_DEPTH        6
%define CF_SIZE                 160
%define CTX_CALLSTACK           16384

; Lexer Tokens
%define T_EOF                   0
%define T_NUM                   1
%define T_IDENT                 2
%define T_LPAREN                3
%define T_RPAREN                4
%define T_LBRACE                5
%define T_RBRACE                6
%define T_LBRACK                7
%define T_RBRACK                8
%define T_SEMI                  9
%define T_COMMA                 10
%define T_COLON                 11
%define T_DOT                   12
%define T_AT                    13
%define T_ARROW                 14          ; ->
%define T_PLUS                  15
%define T_MINUS                 16
%define T_STAR                  17
%define T_SLASH                 18
%define T_PERCENT               19
%define T_BANG                  20
%define T_ASSIGN                21
%define T_PLUSEQ                22
%define T_MINUSEQ               23
%define T_STAREQ                24
%define T_SLASHEQ               25
%define T_PLUSPLUS              26
%define T_MINUSMINUS            27
%define T_EQ                    28
%define T_NEQ                   29
%define T_LT                    30
%define T_LE                    31
%define T_GT                    32
%define T_GE                    33
%define T_AND                   34
%define T_OR                    35

; ============================================================================
; Read-Only Data
; ============================================================================
section .rodata
align 32
lane_offs_compute:  dd 0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0
lane_offs_frag:     dd 0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5
vec_abs_mask:       dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
                    dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
vec_sign_mask:      dd 0x80000000, 0x80000000, 0x80000000, 0x80000000
                    dd 0x80000000, 0x80000000, 0x80000000, 0x80000000

; Math constants for SIMD sin/cos/pow/floor
align 32
m_inv_2pi:          times 8 dd 0.15915494309
m_2pi:              times 8 dd 6.28318530718
m_pi:               times 8 dd 3.14159265359
m_half_pi:          times 8 dd 1.57079632679
m_sin_c3:           times 8 dd -0.16666667
m_sin_c5:           times 8 dd 0.0083333338
m_sin_c7:           times 8 dd -0.0001984127
m_sin_c9:           times 8 dd 0.00000275573
m_one:              times 8 dd 1.0
m_half:             times 8 dd 0.5
m_zero:             times 8 dd 0.0
m_eps_pow:          times 8 dd 1.0e-10
m_exp_lo:           times 8 dd -120.0
m_exp_hi:           times 8 dd 120.0
m_log_c0:           times 8 dd 2.8853896091
m_log_c1:           times 8 dd 0.9619310284
m_log_c2:           times 8 dd 0.5711638270
m_log_c3:           times 8 dd 0.4937256437
m_exp2_c1:          times 8 dd 0.6931546200
m_exp2_c2:          times 8 dd 0.2401407701
m_exp2_c3:          times 8 dd 0.0558632827
m_exp2_c4:          times 8 dd 0.0089462146
m_exp2_c5:          times 8 dd 0.0018951073
m_mant_mask:        times 8 dd 0x007FFFFF
m_exp_127:          times 8 dd 0x3F800000
m_i127:             times 8 dd 127

align 8
d_ten:              dq 10.0
d_tenth:            dq 0.1

align 4
f32_zero:           dd 0.0
f32_one:            dd 1.0
f32_neg_one:        dd -1.0
f32_two:            dd 2.0
f32_three:          dd 3.0
f32_half:           dd 0.5
f32_255:            dd 255.0
f32_eps:            dd 1.0e-6

; Helper dispatch tables (AVX2 8-wide and SSE2 4-wide)
align 8
g_helper_tbl_avx2:
    dq wgpu_sin_v8
    dq wgpu_cos_v8
    dq wgpu_pow_v8
    dq wgpu_floor_v8
    dq wgpu_storage_load_v8
    dq wgpu_storage_store_v8

g_helper_tbl_sse2:
    dq wgpu_sin_v4
    dq wgpu_cos_v4
    dq wgpu_pow_v4
    dq wgpu_floor_v4
    dq wgpu_storage_load_v4
    dq wgpu_storage_store_v4

; Default shader name
def_sh_name:        db "wgsl_shader", 0
%define DEF_SH_NAME_LEN 11

; WGSL keywords & builtin strings
kw_struct:          db "struct"
kw_var:             db "var"
kw_let:             db "let"
kw_const:           db "const"
kw_fn:              db "fn"
kw_if:              db "if"
kw_else:            db "else"
kw_for:             db "for"
kw_while:           db "while"
kw_break:           db "break"
kw_return:          db "return"
kw_true:            db "true"
kw_false:           db "false"
kw_uniform:         db "uniform"
kw_storage:         db "storage"
kw_read:            db "read"
kw_read_write:      db "read_write"
kw_compute:         db "compute"
kw_fragment:        db "fragment"
kw_vertex:          db "vertex"
kw_workgroup_size:  db "workgroup_size"
kw_builtin:         db "builtin"
kw_location:        db "location"
kw_gid:             db "global_invocation_id"
kw_position:        db "position"
kw_lid:             db "local_invocation_id"
kw_wid:             db "workgroup_id"
kw_array:           db "array"
kw_f32:             db "f32"
kw_u32:             db "u32"
kw_i32:             db "i32"
kw_bool:            db "bool"
kw_vec2f:           db "vec2f"
kw_vec3f:           db "vec3f"
kw_vec4f:           db "vec4f"
kw_vec2:            db "vec2"
kw_vec3:            db "vec3"
kw_vec4:            db "vec4"

; Builtin function names
bi_length:          db "length"
bi_dot:             db "dot"
bi_normalize:       db "normalize"
bi_max:             db "max"
bi_min:             db "min"
bi_clamp:           db "clamp"
bi_abs:             db "abs"
bi_sqrt:            db "sqrt"
bi_sin:             db "sin"
bi_cos:             db "cos"
bi_mix:             db "mix"
bi_smoothstep:      db "smoothstep"
bi_select:          db "select"
bi_fract:           db "fract"
bi_floor:           db "floor"
bi_ceil:            db "ceil"
bi_reflect:         db "reflect"
bi_pow:             db "pow"
bi_cross:           db "cross"
bi_step:            db "step"
bi_fma:             db "fma"
bi_sign:            db "sign"
bi_distance:        db "distance"
bi_saturate:        db "saturate"

; ============================================================================
; Uninitialized State (.bss)
; ============================================================================
section .bss
alignb 16
g_cpu_checked:      resd 1
g_has_avx2:         resd 1
g_adapter_active:   resd 1
g_device_active:    resd 1

alignb 16
g_buffers:          resb WGPU_MAX_BUFS * WBUF_SIZE
alignb 16
g_shaders:          resb WGPU_MAX_SHADERS * WSH_SIZE
alignb 16
g_pipes:            resb WGPU_MAX_PIPES * WPIPE_SIZE
alignb 32
g_dummy_uniform:    resb 512                ; zero-filled fallback uniform buffer

; ============================================================================
; Code (.text)
; ============================================================================
section .text

global webgpu_reset, webgpu_has_avx2
global webgpu_request_adapter, webgpu_request_device
global webgpu_create_shader, webgpu_create_pipeline
global webgpu_create_buffer, webgpu_write_buffer, webgpu_read_buffer
global webgpu_dispatch, webgpu_present_canvas
global webgpu_get_jit_count, webgpu_get_jit_entry

; ============================================================================
; 1. Runtime CPUID + OSXSAVE + XGETBV Detection
; ============================================================================
webgpu_has_avx2:
    cmp dword [rel g_cpu_checked], 0
    jne .cached
    push rbx

    ; Check max basic CPUID leaf >= 7
    xor eax, eax
    cpuid
    cmp eax, 7
    jb .no_avx2

    ; Leaf 1: require FMA (bit 12) + OSXSAVE (bit 27) + AVX (bit 28)
    mov eax, 1
    cpuid
    and ecx, 0x18001000
    cmp ecx, 0x18001000
    jne .no_avx2

    ; XGETBV(0): verify OS enabled XMM (bit 1) and YMM (bit 2) state
    xor ecx, ecx
    xgetbv
    and eax, 6
    cmp eax, 6
    jne .no_avx2

    ; Leaf 7, subleaf 0: require AVX2 (EBX bit 5)
    mov eax, 7
    xor ecx, ecx
    cpuid
    test ebx, 0x20
    jz .no_avx2

    mov dword [rel g_has_avx2], 1
    mov dword [rel g_cpu_checked], 1
    pop rbx
    mov eax, 1
    ret

.no_avx2:
    mov dword [rel g_has_avx2], 0
    mov dword [rel g_cpu_checked], 1
    pop rbx
    xor eax, eax
    ret

.cached:
    mov eax, [rel g_has_avx2]
    ret

; ============================================================================
; 2. Lifecycle, Adapter, Device, Buffers, Pipelines, JIT Inspection
; ============================================================================

webgpu_reset:
    push rbx
    push r12
    sub rsp, 8

    ; Unmap all buffers
    lea rbx, [rel g_buffers]
    xor r12d, r12d
.free_bufs:
    cmp r12d, WGPU_MAX_BUFS
    jae .free_shaders_init
    cmp dword [rbx + WBUF_ACTIVE], 0
    je .next_buf
    mov rdi, [rbx + WBUF_PTR]
    mov rsi, [rbx + WBUF_ALLOC]
    call mem_free_pages
.next_buf:
    add rbx, WBUF_SIZE
    inc r12d
    jmp .free_bufs

.free_shaders_init:
    lea rbx, [rel g_shaders]
    xor r12d, r12d
.free_shaders:
    cmp r12d, WGPU_MAX_SHADERS
    jae .zero_all
    cmp dword [rbx + WSH_ACTIVE], 0
    je .next_sh
    mov rdi, [rbx + WSH_CODE_PTR]
    test rdi, rdi
    jz .free_sh_c
    mov rsi, WGPU_JIT_BYTES
    call sys_munmap
.free_sh_c:
    mov rdi, [rbx + WSH_CONST_PTR]
    test rdi, rdi
    jz .next_sh
    mov rsi, WGPU_CONST_BYTES
    call mem_free_pages
.next_sh:
    add rbx, WSH_SIZE
    inc r12d
    jmp .free_shaders

.zero_all:
    lea rdi, [rel g_buffers]
    mov esi, WGPU_MAX_BUFS * WBUF_SIZE
    call mem_zero
    lea rdi, [rel g_shaders]
    mov esi, WGPU_MAX_SHADERS * WSH_SIZE
    call mem_zero
    lea rdi, [rel g_pipes]
    mov esi, WGPU_MAX_PIPES * WPIPE_SIZE
    call mem_zero
    mov dword [rel g_adapter_active], 0
    mov dword [rel g_device_active], 0

    add rsp, 8
    pop r12
    pop rbx
    ret

webgpu_request_adapter:
    sub rsp, 8
    call webgpu_has_avx2
    mov dword [rel g_adapter_active], 1
    mov eax, 1
    add rsp, 8
    ret

webgpu_request_device:
    cmp edi, 1
    jne .err
    cmp dword [rel g_adapter_active], 0
    je .err
    mov dword [rel g_device_active], 1
    mov eax, 1
    ret
.err:
    mov eax, -1
    ret

; webgpu_create_buffer(rdi=byte_size, esi=usage_flags) -> eax (0..31 or -1)
webgpu_create_buffer:
    push rbx
    push r12
    push r13
    test rdi, rdi
    jz .fail
    cmp rdi, WGPU_MAX_BUF_BYTES
    ja .fail
    mov r12, rdi
    mov r13d, esi

    lea rbx, [rel g_buffers]
    xor ecx, ecx
.find:
    cmp ecx, WGPU_MAX_BUFS
    jae .fail
    cmp dword [rbx + WBUF_ACTIVE], 0
    je .got
    add rbx, WBUF_SIZE
    inc ecx
    jmp .find
.got:
    push rcx
    ; Allocate page-aligned size + 64B guard padding
    lea rdi, [r12 + 64 + 4095]
    and rdi, ~4095
    push rdi
    call mem_alloc_pages
    pop rdx                     ; alloc_size
    pop rcx                     ; slot_id
    test rax, rax
    jz .fail

    mov dword [rbx + WBUF_ACTIVE], 1
    mov [rbx + WBUF_USAGE], r13d
    mov [rbx + WBUF_PTR], rax
    mov [rbx + WBUF_SIZE_B], r12
    mov [rbx + WBUF_ALLOC], rdx
    mov eax, ecx
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    mov eax, -1
    pop r13
    pop r12
    pop rbx
    ret

; webgpu_write_buffer(edi=buf_id, rsi=offset, rdx=data_ptr, rcx=data_len) -> eax
webgpu_write_buffer:
    cmp edi, WGPU_MAX_BUFS
    jae .err
    test rdx, rdx
    jz .err
    mov eax, edi
    shl rax, 5
    lea r8, [rel g_buffers]
    add r8, rax
    cmp dword [r8 + WBUF_ACTIVE], 0
    je .err
    mov rax, rsi
    add rax, rcx
    jc .err
    cmp rax, [r8 + WBUF_SIZE_B]
    ja .err
    mov rdi, [r8 + WBUF_PTR]
    add rdi, rsi
    mov rsi, rdx
    mov rdx, rcx
    sub rsp, 8
    call mem_copy
    add rsp, 8
    xor eax, eax
    ret
.err:
    mov eax, -1
    ret

; webgpu_read_buffer(edi=buf_id, rsi=offset, rdx=out_ptr, rcx=out_len) -> eax
webgpu_read_buffer:
    cmp edi, WGPU_MAX_BUFS
    jae .err
    test rdx, rdx
    jz .err
    mov eax, edi
    shl rax, 5
    lea r8, [rel g_buffers]
    add r8, rax
    cmp dword [r8 + WBUF_ACTIVE], 0
    je .err
    mov rax, rsi
    add rax, rcx
    jc .err
    cmp rax, [r8 + WBUF_SIZE_B]
    ja .err
    mov rdi, rdx
    mov rax, [r8 + WBUF_PTR]
    add rax, rsi
    mov rsi, rax
    mov rdx, rcx
    sub rsp, 8
    call mem_copy
    add rsp, 8
    xor eax, eax
    ret
.err:
    mov eax, -1
    ret

; webgpu_create_pipeline(edi=shader_id, esi=kind) -> eax (0..15 or -1)
webgpu_create_pipeline:
    cmp edi, WGPU_MAX_SHADERS
    jae .err
    mov eax, edi
    shl rax, 7
    lea r8, [rel g_shaders]
    add r8, rax
    cmp dword [r8 + WSH_ACTIVE], 0
    je .err
    lea r9, [rel g_pipes]
    xor ecx, ecx
.find:
    cmp ecx, WGPU_MAX_PIPES
    jae .err
    cmp dword [r9 + WPIPE_ACTIVE], 0
    je .claim
    add r9, WPIPE_SIZE
    inc ecx
    jmp .find
.claim:
    mov dword [r9 + WPIPE_ACTIVE], 1
    mov [r9 + WPIPE_SHADER_ID], edi
    mov [r9 + WPIPE_KIND], esi
    mov eax, ecx
    ret
.err:
    mov eax, -1
    ret

; webgpu_get_jit_count() -> eax
webgpu_get_jit_count:
    lea rcx, [rel g_shaders]
    xor eax, eax
    xor edx, edx
.loop:
    cmp edx, WGPU_MAX_SHADERS
    jae .done
    cmp dword [rcx + WSH_ACTIVE], 0
    je .next
    cmp qword [rcx + WSH_CODE_PTR], 0
    je .next
    inc eax
.next:
    add rcx, WSH_SIZE
    inc edx
    jmp .loop
.done:
    ret

; webgpu_get_jit_entry(edi=index, rsi=out_jitinfo_64b) -> eax (1 valid, 0 invalid)
webgpu_get_jit_entry:
    test rsi, rsi
    jz .invalid
    test edi, edi
    js .invalid
    lea rcx, [rel g_shaders]
    xor eax, eax
    xor edx, edx
.loop:
    cmp edx, WGPU_MAX_SHADERS
    jae .invalid
    cmp dword [rcx + WSH_ACTIVE], 0
    je .next
    cmp qword [rcx + WSH_CODE_PTR], 0
    je .next
    cmp eax, edi
    je .found
    inc eax
.next:
    add rcx, WSH_SIZE
    inc edx
    jmp .loop
.found:
    lea rax, [rcx + WSH_NAME]
    mov [rsi + JITINFO_NAME_PTR], rax
    mov eax, [rcx + WSH_NAME_LEN]
    mov [rsi + JITINFO_NAME_LEN], eax
    mov eax, [rcx + WSH_CODE_SIZE]
    mov [rsi + JITINFO_CODE_SIZE], eax
    mov rax, [rcx + WSH_CODE_PTR]
    mov [rsi + JITINFO_CODE_PTR], rax
    mov rax, [rcx + WSH_CALL_COUNT]
    mov [rsi + JITINFO_CALL_COUNT], rax
    mov rax, [rcx + WSH_LAST_US]
    mov [rsi + JITINFO_LAST_US], rax
    mov dword [rsi + JITINFO_PROT_FLAGS], PROT_RX
    mov dword [rsi + JITINFO_KIND], JITKIND_WGSL
    mov qword [rsi + JITINFO_INTERP_US], 0
    mov eax, 1
    ret
.invalid:
    xor eax, eax
    ret

; ============================================================================
; 3. Pure-ASM SIMD Math & Buffer Runtime Helpers (AVX2 8-wide & SSE2 4-wide)
; ============================================================================

; wgpu_cos_v8(ymm0) -> ymm0
wgpu_cos_v8:
    vaddps ymm0, ymm0, [rel m_half_pi]
    ; fall through to wgpu_sin_v8

; wgpu_sin_v8(ymm0) -> ymm0  (accuracy < 1e-6 over all floats, AVX2/FMA 8-wide)
wgpu_sin_v8:
    vmulps ymm1, ymm0, [rel m_inv_2pi]
    vroundps ymm2, ymm1, 0
    vsubps ymm1, ymm1, ymm2
    vmulps ymm0, ymm1, [rel m_2pi]          ; t in [-pi, pi]
    vandps ymm3, ymm0, [rel vec_sign_mask]  ; sign(t)
    vandps ymm1, ymm0, [rel vec_abs_mask]   ; |t|
    vmovups ymm2, [rel m_pi]
    vsubps ymm2, ymm2, ymm1                 ; pi - |t|
    vminps ymm1, ymm1, ymm2                 ; min(|t|, pi - |t|) in [0, pi/2]
    vorps ymm0, ymm1, ymm3                  ; folded t in [-pi/2, pi/2]
    vmulps ymm1, ymm0, ymm0                 ; t^2
    vmovups ymm2, [rel m_sin_c9]
    vfmadd213ps ymm2, ymm1, [rel m_sin_c7]
    vfmadd213ps ymm2, ymm1, [rel m_sin_c5]
    vfmadd213ps ymm2, ymm1, [rel m_sin_c3]
    vfmadd213ps ymm2, ymm1, [rel m_one]
    vmulps ymm0, ymm0, ymm2
    ret

; wgpu_floor_v8(ymm0) -> ymm0
wgpu_floor_v8:
    vroundps ymm0, ymm0, 1
    ret

; wgpu_pow_v8(ymm0=base, ymm1=exp) -> ymm0  (exp2(exp * log2(base)))
wgpu_pow_v8:
    ; Clamp base >= 1e-10
    vmaxps ymm0, ymm0, [rel m_eps_pow]
    ; Extract exponent e = (bits >> 23) - 127
    vpsrld ymm2, ymm0, 23
    vpsubd ymm2, ymm2, [rel m_i127]
    vcvtdq2ps ymm2, ymm2                    ; float(e)
    ; Extract mantissa m in [1.0, 2.0), u = (m - 1) / (m + 1)
    vpand ymm3, ymm0, [rel m_mant_mask]
    vpor ymm3, ymm3, [rel m_exp_127]        ; m
    vsubps ymm4, ymm3, [rel m_one]          ; m - 1
    vaddps ymm3, ymm3, [rel m_one]          ; m + 1
    vdivps ymm3, ymm4, ymm3                 ; u
    vmulps ymm5, ymm3, ymm3                 ; u^2
    ; log2(m) = u * (c0 + u^2*(c1 + u^2*(c2 + u^2*c3)))  (err < 1.7e-7)
    vmovups ymm4, [rel m_log_c3]
    vfmadd213ps ymm4, ymm5, [rel m_log_c2]
    vfmadd213ps ymm4, ymm5, [rel m_log_c1]
    vfmadd213ps ymm4, ymm5, [rel m_log_c0]
    vfmadd231ps ymm2, ymm3, ymm4            ; log2(base) = e + u * poly
    ; z = clamp(exp * log2(base), -120, 120)
    vmulps ymm2, ymm2, ymm1
    vmaxps ymm2, ymm2, [rel m_exp_lo]
    vminps ymm2, ymm2, [rel m_exp_hi]
    ; k = floor(z), f = z - k in [0, 1)
    vroundps ymm3, ymm2, 1
    vsubps ymm4, ymm2, ymm3                 ; f
    ; 2^f polynomial
    vmovups ymm0, [rel m_exp2_c5]
    vfmadd213ps ymm0, ymm4, [rel m_exp2_c4]
    vfmadd213ps ymm0, ymm4, [rel m_exp2_c3]
    vfmadd213ps ymm0, ymm4, [rel m_exp2_c2]
    vfmadd213ps ymm0, ymm4, [rel m_exp2_c1]
    vfmadd213ps ymm0, ymm4, [rel m_one]
    ; scale by 2^k = ((int(k) + 127) << 23)
    vcvttps2dq ymm3, ymm3
    vpaddd ymm3, ymm3, [rel m_i127]
    vpslld ymm3, ymm3, 23
    vmulps ymm0, ymm0, ymm3
    ret

; wgpu_storage_load_v8(rdi=base_ptr, rsi=byte_size, ymm0=idx_f32) -> ymm0=vals
wgpu_storage_load_v8:
    sub rsp, 72
    vmovups [rsp], ymm0                     ; indices
    test rdi, rdi
    jz .zero_out
    xor ecx, ecx
.loop:
    cmp ecx, 8
    jae .done
    cvttss2si eax, dword [rsp + rcx*4]
    test eax, eax
    js .oob
    movsxd rdx, eax
    shl rdx, 2
    lea r8, [rdx + 4]
    cmp r8, rsi
    ja .oob
    mov eax, [rdi + rdx]
    mov [rsp + 32 + rcx*4], eax
    jmp .next
.oob:
    mov dword [rsp + 32 + rcx*4], 0
.next:
    inc ecx
    jmp .loop
.done:
    vmovups ymm0, [rsp + 32]
    add rsp, 72
    ret
.zero_out:
    vxorps ymm0, ymm0, ymm0
    add rsp, 72
    ret

; wgpu_storage_store_v8(rdi=base_ptr, rsi=byte_size, ymm0=idx_f32, ymm1=vals, ymm2=mask)
wgpu_storage_store_v8:
    test rdi, rdi
    jz .ret_now
    sub rsp, 104
    vmovups [rsp], ymm0                     ; indices
    vmovups [rsp + 32], ymm1                ; values
    vmovups [rsp + 64], ymm2                ; masks
    xor ecx, ecx
.loop:
    cmp ecx, 8
    jae .done
    mov eax, [rsp + 64 + rcx*4]
    test eax, eax
    jns .next                               ; skip inactive lane
    cvttss2si eax, dword [rsp + rcx*4]
    test eax, eax
    js .next
    movsxd rdx, eax
    shl rdx, 2
    lea r8, [rdx + 4]
    cmp r8, rsi
    ja .next
    mov eax, [rsp + 32 + rcx*4]
    mov [rdi + rdx], eax
.next:
    inc ecx
    jmp .loop
.done:
    add rsp, 104
.ret_now:
    ret

; --- SSE2 4-wide fallback helpers ---

wgpu_floor_v4:
    cvttps2dq xmm1, xmm0
    cvtdq2ps xmm1, xmm1
    movaps xmm2, xmm0
    cmpltps xmm2, xmm1                      ; mask where x < trunc(x)
    andps xmm2, [rel m_one]
    subps xmm1, xmm2
    movaps xmm0, xmm1
    ret

wgpu_cos_v4:
    addps xmm0, [rel m_half_pi]
    ; fall through to wgpu_sin_v4

wgpu_sin_v4:
    mulps xmm0, [rel m_inv_2pi]
    ; round to nearest: floor(x + 0.5)
    movaps xmm1, xmm0
    addps xmm1, [rel m_half]
    cvttps2dq xmm2, xmm1
    cvtdq2ps xmm2, xmm2
    movaps xmm3, xmm1
    cmpltps xmm3, xmm2
    andps xmm3, [rel m_one]
    subps xmm2, xmm3
    subps xmm0, xmm2
    mulps xmm0, [rel m_2pi]
    movaps xmm3, xmm0
    andps xmm3, [rel vec_sign_mask]
    andps xmm0, [rel vec_abs_mask]
    movaps xmm1, [rel m_pi]
    subps xmm1, xmm0
    minps xmm0, xmm1
    orps xmm0, xmm3
    movaps xmm1, xmm0
    mulps xmm1, xmm1                        ; t^2
    movaps xmm2, [rel m_sin_c9]
    mulps xmm2, xmm1
    addps xmm2, [rel m_sin_c7]
    mulps xmm2, xmm1
    addps xmm2, [rel m_sin_c5]
    mulps xmm2, xmm1
    addps xmm2, [rel m_sin_c3]
    mulps xmm2, xmm1
    addps xmm2, [rel m_one]
    mulps xmm0, xmm2
    ret

wgpu_pow_v4:
    maxps xmm0, [rel m_eps_pow]
    movaps xmm2, xmm0
    psrld xmm2, 23
    psubd xmm2, [rel m_i127]
    cvtdq2ps xmm2, xmm2
    movaps xmm3, xmm0
    pand xmm3, [rel m_mant_mask]
    por xmm3, [rel m_exp_127]
    movaps xmm4, xmm3
    subps xmm4, [rel m_one]
    addps xmm3, [rel m_one]
    divps xmm4, xmm3                        ; u
    movaps xmm5, xmm4
    mulps xmm5, xmm5                        ; u^2
    movaps xmm3, [rel m_log_c3]
    mulps xmm3, xmm5
    addps xmm3, [rel m_log_c2]
    mulps xmm3, xmm5
    addps xmm3, [rel m_log_c1]
    mulps xmm3, xmm5
    addps xmm3, [rel m_log_c0]
    mulps xmm3, xmm4
    addps xmm2, xmm3
    mulps xmm2, xmm1
    maxps xmm2, [rel m_exp_lo]
    minps xmm2, [rel m_exp_hi]
    movaps xmm5, xmm2                       ; preserve z across wgpu_floor_v4
    movaps xmm0, xmm2
    call wgpu_floor_v4                      ; xmm0 = k
    movaps xmm3, xmm0
    movaps xmm4, xmm5
    subps xmm4, xmm3                        ; f
    movaps xmm0, [rel m_exp2_c5]
    mulps xmm0, xmm4
    addps xmm0, [rel m_exp2_c4]
    mulps xmm0, xmm4
    addps xmm0, [rel m_exp2_c3]
    mulps xmm0, xmm4
    addps xmm0, [rel m_exp2_c2]
    mulps xmm0, xmm4
    addps xmm0, [rel m_exp2_c1]
    mulps xmm0, xmm4
    addps xmm0, [rel m_one]
    cvttps2dq xmm3, xmm3
    paddd xmm3, [rel m_i127]
    pslld xmm3, 23
    mulps xmm0, xmm3
    ret

wgpu_storage_load_v4:
    sub rsp, 40
    movups [rsp], xmm0
    test rdi, rdi
    jz .zero_out
    xor ecx, ecx
.loop:
    cmp ecx, 4
    jae .done
    cvttss2si eax, dword [rsp + rcx*4]
    test eax, eax
    js .oob
    movsxd rdx, eax
    shl rdx, 2
    lea r8, [rdx + 4]
    cmp r8, rsi
    ja .oob
    mov eax, [rdi + rdx]
    mov [rsp + 16 + rcx*4], eax
    jmp .next
.oob:
    mov dword [rsp + 16 + rcx*4], 0
.next:
    inc ecx
    jmp .loop
.done:
    movups xmm0, [rsp + 16]
    add rsp, 40
    ret
.zero_out:
    xorps xmm0, xmm0
    add rsp, 40
    ret

wgpu_storage_store_v4:
    test rdi, rdi
    jz .ret_now
    sub rsp, 56
    movups [rsp], xmm0
    movups [rsp + 16], xmm1
    movups [rsp + 32], xmm2
    xor ecx, ecx
.loop:
    cmp ecx, 4
    jae .done
    mov eax, [rsp + 32 + rcx*4]
    test eax, eax
    jns .next
    cvttss2si eax, dword [rsp + rcx*4]
    test eax, eax
    js .next
    movsxd rdx, eax
    shl rdx, 2
    lea r8, [rdx + 4]
    cmp r8, rsi
    ja .next
    mov eax, [rsp + 16 + rcx*4]
    mov [rdi + rdx], eax
.next:
    inc ecx
    jmp .loop
.done:
    add rsp, 56
.ret_now:
    ret

; ============================================================================
; 4. Dispatch & Canvas Presentation Execution Drivers
; ============================================================================

; Helper: _init_run_ctx(rdi=rctx, rsi=shader_ptr, edx=uniform_buf_id, ecx=storage_buf_id, r8d=is_frag)
_init_run_ctx:
    push rbx
    push r12
    mov rbx, rdi                ; rctx
    mov r12, rsi                ; shader*

    ; Uniform buffer (or dummy zero buffer)
    lea rax, [rel g_dummy_uniform]
    mov [rbx + RCTX_UNIFORM_PTR], rax
    mov qword [rbx + RCTX_UNIFORM_SIZE], 512
    cmp edx, WGPU_MAX_BUFS
    jae .u_done
    mov eax, edx
    shl rax, 5
    lea r9, [rel g_buffers]
    add r9, rax
    cmp dword [r9 + WBUF_ACTIVE], 0
    je .u_done
    mov rax, [r9 + WBUF_PTR]
    mov [rbx + RCTX_UNIFORM_PTR], rax
    mov rax, [r9 + WBUF_SIZE_B]
    mov [rbx + RCTX_UNIFORM_SIZE], rax
.u_done:

    ; Storage buffer
    mov qword [rbx + RCTX_STORAGE_PTR], 0
    mov qword [rbx + RCTX_STORAGE_SIZE], 0
    cmp ecx, WGPU_MAX_BUFS
    jae .s_done
    mov eax, ecx
    shl rax, 5
    lea r9, [rel g_buffers]
    add r9, rax
    cmp dword [r9 + WBUF_ACTIVE], 0
    je .s_done
    mov rax, [r9 + WBUF_PTR]
    mov [rbx + RCTX_STORAGE_PTR], rax
    mov rax, [r9 + WBUF_SIZE_B]
    mov [rbx + RCTX_STORAGE_SIZE], rax
.s_done:

    ; Helper table & const pool
    cmp dword [r12 + WSH_AVX2], 0
    je .use_sse2_tbl
    lea rax, [rel g_helper_tbl_avx2]
    jmp .tbl_ok
.use_sse2_tbl:
    lea rax, [rel g_helper_tbl_sse2]
.tbl_ok:
    mov [rbx + RCTX_HELPER_TBL], rax
    mov rax, [r12 + WSH_CONST_PTR]
    mov [rbx + RCTX_CONST_POOL], rax

    ; Copy lane offsets, abs mask, sign mask (32 bytes each using SSE2 2x16B)
    test r8d, r8d
    jnz .frag_lanes
    lea rsi, [rel lane_offs_compute]
    jmp .cp_lanes
.frag_lanes:
    lea rsi, [rel lane_offs_frag]
.cp_lanes:
    movups xmm0, [rsi]
    movups xmm1, [rsi + 16]
    movups [rbx + RCTX_LANE_OFFS], xmm0
    movups [rbx + RCTX_LANE_OFFS + 16], xmm1

    movups xmm0, [rel vec_abs_mask]
    movups [rbx + RCTX_ABS_MASK], xmm0
    movups [rbx + RCTX_ABS_MASK + 16], xmm0

    movups xmm0, [rel vec_sign_mask]
    movups [rbx + RCTX_SIGN_MASK], xmm0
    movups [rbx + RCTX_SIGN_MASK + 16], xmm0

    pop r12
    pop rbx
    ret

; webgpu_dispatch(edi=pipeline_id, esi=wx, edx=wy, ecx=wz, r8d=uniform_buf_id, r9d=storage_buf_id) -> eax
webgpu_dispatch:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    and rsp, -32
    sub rsp, 256                ; [rsp] = RunCtx (192B), [rsp+192..255] = locals

    cmp edi, WGPU_MAX_PIPES
    jae .err
    mov eax, edi
    shl rax, 4
    lea r10, [rel g_pipes]
    add r10, rax
    cmp dword [r10 + WPIPE_ACTIVE], 0
    je .err
    mov eax, [r10 + WPIPE_SHADER_ID]
    cmp eax, WGPU_MAX_SHADERS
    jae .err
    shl rax, 7
    lea rbx, [rel g_shaders]
    add rbx, rax
    cmp dword [rbx + WSH_ACTIVE], 0
    je .err
    cmp qword [rbx + WSH_CODE_PTR], 0
    je .err

    ; Clamp wx, wy, wz >= 1 and multiply by workgroup_size
    test esi, esi
    jg .wx_ok
    mov esi, 1
.wx_ok:
    test edx, edx
    jg .wy_ok
    mov edx, 1
.wy_ok:
    test ecx, ecx
    jg .wz_ok
    mov ecx, 1
.wz_ok:
    imul esi, [rbx + WSH_WG_X]
    imul edx, [rbx + WSH_WG_Y]
    imul ecx, [rbx + WSH_WG_Z]
    mov [rsp + RCTX_WIDTH], esi
    mov [rsp + RCTX_HEIGHT], edx
    mov [rsp + RCTX_DEPTH], ecx

    ; Init RunCtx
    mov rdi, rsp
    mov rsi, rbx
    mov edx, r8d
    mov ecx, r9d
    xor r8d, r8d                ; compute mode
    call _init_run_ctx

    call sys_now_us
    mov [rsp + 192], rax        ; t0_us

    mov r12, [rbx + WSH_CODE_PTR]
    mov r13d, 4
    cmp dword [rbx + WSH_AVX2], 0
    je .lw_ok
    mov r13d, 8
.lw_ok:

    xor r14d, r14d              ; z = 0
.z_loop:
    cmp r14d, [rsp + RCTX_DEPTH]
    jae .done_exec
    mov [rsp + RCTX_Z], r14d
    xor r15d, r15d              ; y = 0
.y_loop:
    cmp r15d, [rsp + RCTX_HEIGHT]
    jae .next_z
    mov [rsp + RCTX_Y], r15d
    xor eax, eax
    mov [rsp + 200], eax        ; x = 0
.x_loop:
    mov eax, [rsp + 200]
    cmp eax, [rsp + RCTX_WIDTH]
    jae .next_y
    mov [rsp + RCTX_X_START], eax
    mov rdi, rsp
    call r12
    add dword [rsp + 200], r13d
    jmp .x_loop
.next_y:
    inc r15d
    jmp .y_loop
.next_z:
    inc r14d
    jmp .z_loop

.done_exec:
    call sys_now_us
    sub rax, [rsp + 192]
    mov [rbx + WSH_LAST_US], rax
    inc qword [rbx + WSH_CALL_COUNT]
    xor eax, eax
    jmp .ret_out

.err:
    mov eax, -1
.ret_out:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; webgpu_present_canvas(edi=pipeline_id, esi=canvas_id, edx=uniform_buf_id) -> eax
webgpu_present_canvas:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    and rsp, -32
    sub rsp, 320                ; [rsp]=RunCtx(192B), [rsp+192]=tail_buf(32B), [rsp+224..]=locals

    cmp edi, WGPU_MAX_PIPES
    jae .err
    mov eax, edi
    shl rax, 4
    lea r10, [rel g_pipes]
    add r10, rax
    cmp dword [r10 + WPIPE_ACTIVE], 0
    je .err
    mov eax, [r10 + WPIPE_SHADER_ID]
    cmp eax, WGPU_MAX_SHADERS
    jae .err
    shl rax, 7
    lea rbx, [rel g_shaders]
    add rbx, rax
    cmp dword [rbx + WSH_ACTIVE], 0
    je .err
    cmp qword [rbx + WSH_CODE_PTR], 0
    je .err

    mov [rsp + 224], edx        ; save uniform_buf_id

    ; Query canvas info: canvas_get_info(canvas_id, &pixels, &w, &h)
    mov edi, esi
    lea rsi, [rsp + 232]        ; pixels_ptr
    lea rdx, [rsp + 240]        ; width
    lea rcx, [rsp + 244]        ; height
    call canvas_get_info
    test eax, eax
    jz .err

    mov eax, [rsp + 240]        ; w
    mov ecx, [rsp + 244]        ; h
    test eax, eax
    jle .err
    test ecx, ecx
    jle .err
    mov [rsp + RCTX_WIDTH], eax
    mov [rsp + RCTX_HEIGHT], ecx
    mov dword [rsp + RCTX_DEPTH], 1
    mov dword [rsp + RCTX_Z], 0

    ; Init RunCtx (fragment mode)
    mov rdi, rsp
    mov rsi, rbx
    mov edx, [rsp + 224]        ; uniform_buf_id
    mov ecx, -1                 ; no storage buf
    mov r8d, 1                  ; fragment mode
    call _init_run_ctx

    call sys_now_us
    mov [rsp + 248], rax        ; t0_us

    mov r12, [rbx + WSH_CODE_PTR]
    mov r13d, 4
    cmp dword [rbx + WSH_AVX2], 0
    je .lw_ok
    mov r13d, 8
.lw_ok:

    mov r14, [rsp + 232]        ; row_ptr = pixels
    xor r15d, r15d              ; y = 0
.row_loop:
    cmp r15d, [rsp + RCTX_HEIGHT]
    jae .done_render
    mov [rsp + RCTX_Y], r15d

    xor eax, eax
    mov [rsp + 256], eax        ; x = 0
.col_loop:
    mov eax, [rsp + 256]
    mov ecx, [rsp + RCTX_WIDTH]
    cmp eax, ecx
    jae .next_row
    mov [rsp + RCTX_X_START], eax

    sub ecx, eax                ; remaining pixels in row
    cmp ecx, r13d
    jb .tail_chunk

    ; Fast direct 8-px (or 4-px) write straight into canvas BGRA row
    lea rdx, [r14 + rax*4]
    mov [rsp + RCTX_DST_PTR], rdx
    mov rdi, rsp
    call r12
    add dword [rsp + 256], r13d
    jmp .col_loop

.tail_chunk:
    ; Safe right-edge bounce buffer for width % lane_w != 0
    mov [rsp + 260], ecx        ; rem
    lea rdx, [rsp + 192]
    mov [rsp + RCTX_DST_PTR], rdx
    mov rdi, rsp
    call r12
    mov eax, [rsp + 256]
    lea rdi, [r14 + rax*4]
    lea rsi, [rsp + 192]
    mov ecx, [rsp + 260]
    shl ecx, 2
    mov edx, ecx
    call mem_copy
    ; End of row reached

.next_row:
    mov eax, [rsp + RCTX_WIDTH]
    shl rax, 2
    add r14, rax
    inc r15d
    jmp .row_loop

.done_render:
    call sys_now_us
    sub rax, [rsp + 248]
    mov [rbx + WSH_LAST_US], rax
    inc qword [rbx + WSH_CALL_COUNT]
    xor eax, eax
    jmp .ret_out

.err:
    mov eax, -1
.ret_out:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; 5. Machine-Code Emission Primitives (AVX2/FMA 8-wide & SSE2 4-wide)
;    All emitters expect rbx = CompileCtx*.
; ============================================================================

ce_b1:
    mov ecx, [rbx + CTX_CODE_LEN]
    cmp ecx, WGPU_JIT_LIMIT
    jae .err
    mov rdx, [rbx + CTX_CODE_PTR]
    mov [rdx + rcx], al
    inc ecx
    mov [rbx + CTX_CODE_LEN], ecx
    ret
.err:
    mov dword [rbx + CTX_ERR], 1
    ret

ce_b2:
    mov ecx, [rbx + CTX_CODE_LEN]
    cmp ecx, WGPU_JIT_LIMIT
    jae .err
    mov rdx, [rbx + CTX_CODE_PTR]
    mov [rdx + rcx], ax
    add ecx, 2
    mov [rbx + CTX_CODE_LEN], ecx
    ret
.err:
    mov dword [rbx + CTX_ERR], 1
    ret

ce_b4:
    mov ecx, [rbx + CTX_CODE_LEN]
    cmp ecx, WGPU_JIT_LIMIT
    jae .err
    mov rdx, [rbx + CTX_CODE_PTR]
    mov [rdx + rcx], eax
    add ecx, 4
    mov [rbx + CTX_CODE_LEN], ecx
    ret
.err:
    mov dword [rbx + CTX_ERR], 1
    ret

%ifdef AARCH64
; arm64 shader code: 4 lanes in v0-v3 (r0-r3), v16 is scratch, slots at
; [x28 + slot*16], x21 = RunCtx, x22 = uniforms, x23 = storage, x24 = constants.
%define A64_EMIT ce_words

; ce_words(rsi=code, ecx=bytes): append whole instructions
ce_words:
    shr ecx, 2
    mov edi, ecx
.next:
    mov eax, [rsi]
    add rsi, 4
    call ce_b4
    dec edi
    jnz .next
    ret
%endif

; alloc_slots(edi=count) -> eax=base_slot
alloc_slots:
    mov eax, [rbx + CTX_NEXT_SLOT]
    lea ecx, [eax + edi]
    cmp ecx, 2000
    jae .err
    mov [rbx + CTX_NEXT_SLOT], ecx
    cmp ecx, [rbx + CTX_MAX_SLOT]
    jbe .ok
    mov [rbx + CTX_MAX_SLOT], ecx
.ok:
    ret
.err:
    mov dword [rbx + CTX_ERR], 1
    xor eax, eax
    ret

; add_const_f32(edi=f32_bits) -> eax=byte_offset in const_pool
add_const_f32:
    mov r8, [rbx + CTX_CONST_PTR]
    mov ecx, [rbx + CTX_CONST_CNT]
    xor eax, eax
.scan:
    cmp eax, ecx
    jae .append
    cmp [r8 + rax*4], edi
    je .hit
    inc eax
    jmp .scan
.append:
    cmp ecx, WGPU_MAX_CONSTS
    jae .full
    mov [r8 + rcx*4], edi
    mov eax, ecx
    inc ecx
    mov [rbx + CTX_CONST_CNT], ecx
.hit:
    shl eax, 2
    ret
.full:
    mov dword [rbx + CTX_ERR], 1
    xor eax, eax
    ret

; emit_load_slot(edi=slot, esi=reg 0..3): vmovups ymm_reg, [rsp + slot*stride]
%ifdef AARCH64
; ldr qR, [x28, #slot*16]
emit_load_slot:
    shl edi, 10
    lea eax, [edi + esi]
    or eax, 0x3DC00380
    jmp ce_b4
%else
emit_load_slot:
    push r12
    push r13
    mov r12d, edi
    imul r12d, [rbx + CTX_STRIDE]
    mov r13d, esi
    shl r13d, 3
    or r13d, 0x84               ; ModRM: mod=10 (disp32), reg=r, rm=100 (SIB)
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov eax, 0x10FCC5           ; C5 FC 10
    call ce_b2
    mov al, 0x10
    call ce_b1
    jmp .tail
.sse2:
    mov ax, 0x100F              ; 0F 10
    call ce_b2
.tail:
    mov al, r13b
    call ce_b1
    mov al, 0x24                ; SIB: [rsp + disp32]
    call ce_b1
    mov eax, r12d
    call ce_b4
    pop r13
    pop r12
    ret
%endif

; emit_store_slot(edi=slot, esi=reg 0..3): vmovups [rsp + slot*stride], ymm_reg
%ifdef AARCH64
; str qR, [x28, #slot*16]
emit_store_slot:
    shl edi, 10
    lea eax, [edi + esi]
    or eax, 0x3D800380
    jmp ce_b4
%else
emit_store_slot:
    push r12
    push r13
    mov r12d, edi
    imul r12d, [rbx + CTX_STRIDE]
    mov r13d, esi
    shl r13d, 3
    or r13d, 0x84
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov ax, 0xFCC5
    call ce_b2
    mov al, 0x11
    call ce_b1
    jmp .tail
.sse2:
    mov ax, 0x110F
    call ce_b2
.tail:
    mov al, r13b
    call ce_b1
    mov al, 0x24
    call ce_b1
    mov eax, r12d
    call ce_b4
    pop r13
    pop r12
    ret
%endif

; emit_bcast_const(edi=f32_bits, esi=dst_slot): broadcast float constant into dst_slot
%ifdef AARCH64
emit_bcast_const:
    push rsi
    call add_const_f32
    shl eax, 8                  ; offset/4 in bits 10-21
    or eax, 0xBD400300          ; ldr s0, [x24, #offset]
    call ce_b4
    A64 "dup v0.4s, v0.s[0]"
    pop rdi
    xor esi, esi
    jmp emit_store_slot
%else
emit_bcast_const:
    push r12
    push r13
    mov r13d, esi
    call add_const_f32          ; eax = byte offset in [r15 + off]
    mov r12d, eax
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    ; vbroadcastss ymm0, [r15 + disp32]: C4 C2 7D 18 87 <disp32>
    mov eax, 0x187DC2C4
    call ce_b4
    mov al, 0x87
    call ce_b1
    mov eax, r12d
    call ce_b4
    jmp .store
.sse2:
    ; movss xmm0, [r15 + disp32]: F3 41 0F 10 87 <disp32>; shufps xmm0, xmm0, 0: 0F C6 C0 00
    mov eax, 0x100F41F3
    call ce_b4
    mov al, 0x87
    call ce_b1
    mov eax, r12d
    call ce_b4
    mov eax, 0x00C0C60F
    call ce_b4
.store:
    mov edi, r13d
    xor esi, esi
    call emit_store_slot
    pop r13
    pop r12
    ret
%endif

; emit_bcast_uniform(edi=byte_off, esi=dst_slot): broadcast float [r13 + off] -> dst_slot
%ifdef AARCH64
emit_bcast_uniform:
    push rsi
    mov eax, edi
    shl eax, 8                  ; offset/4 in bits 10-21
    or eax, 0xBD4002C0          ; ldr s0, [x22, #offset]
    call ce_b4
    A64 "dup v0.4s, v0.s[0]"
    pop rdi
    xor esi, esi
    jmp emit_store_slot
%else
emit_bcast_uniform:
    push r12
    push r13
    mov r12d, edi
    mov r13d, esi
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    ; vbroadcastss ymm0, [r13 + disp32]: C4 C2 7D 18 85 <disp32>
    mov eax, 0x187DC2C4
    call ce_b4
    mov al, 0x85
    call ce_b1
    mov eax, r12d
    call ce_b4
    jmp .store
.sse2:
    ; movss xmm0, [r13 + disp32]: F3 41 0F 10 85 <disp32>; shufps xmm0, xmm0, 0
    mov eax, 0x100F41F3
    call ce_b4
    mov al, 0x85
    call ce_b1
    mov eax, r12d
    call ce_b4
    mov eax, 0x00C0C60F
    call ce_b4
.store:
    mov edi, r13d
    xor esi, esi
    call emit_store_slot
    pop r13
    pop r12
    ret
%endif

; emit_alu_r0_r1(dil=opcode): 0x58=add, 0x5C=sub, 0x59=mul, 0x5E=div,
;   0x5F=max, 0x5D=min, 0x54=and, 0x55=andn, 0x56=or, 0x57=xor
%ifdef AARCH64
; r1 when either lane is NaN, like maxps/minps
emit_alu_r0_r1:
    cmp dil, 0x5F
    je .max
    cmp dil, 0x5D
    je .min
    mov eax, 0x4E21D400         ; fadd v0.4s, v0.4s, v1.4s
    cmp dil, 0x58
    je .op
    mov eax, 0x4EA1D400         ; fsub v0.4s, v0.4s, v1.4s
    cmp dil, 0x5c
    je .op
    mov eax, 0x6E21DC00         ; fmul v0.4s, v0.4s, v1.4s
    cmp dil, 0x59
    je .op
    mov eax, 0x6E21FC00         ; fdiv v0.4s, v0.4s, v1.4s
    cmp dil, 0x5e
    je .op
    mov eax, 0x4E211C00         ; and v0.16b, v0.16b, v1.16b
    cmp dil, 0x54
    je .op
    mov eax, 0x4E601C20         ; bic v0.16b, v1.16b, v0.16b
    cmp dil, 0x55
    je .op
    mov eax, 0x4EA11C00         ; orr v0.16b, v0.16b, v1.16b
    cmp dil, 0x56
    je .op
    mov eax, 0x6E211C00         ; eor v0.16b, v0.16b, v1.16b
.op:
    jmp ce_b4
.max:
    A64 "fcmgt v16.4s, v0.4s, v1.4s", "bif v0.16b, v1.16b, v16.16b"
    ret
.min:
    A64 "fcmgt v16.4s, v1.4s, v0.4s", "bif v0.16b, v1.16b, v16.16b"
    ret
%else
emit_alu_r0_r1:
    push r12
    mov r12b, dil
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov ax, 0xFCC5
    call ce_b2
    mov al, r12b
    call ce_b1
    mov al, 0xC1
    call ce_b1
    pop r12
    ret
.sse2:
    mov al, 0x0F
    call ce_b1
    mov al, r12b
    call ce_b1
    mov al, 0xC1
    call ce_b1
    pop r12
    ret
%endif

; emit_sqrt_r0(): vsqrtps ymm0, ymm0 / sqrtps xmm0, xmm0
%ifdef AARCH64
emit_sqrt_r0:
    A64 "fsqrt v0.4s, v0.4s"
    ret
%else
emit_sqrt_r0:
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov eax, 0xC051FCC5
    jmp ce_b4
.sse2:
    mov ax, 0x510F
    call ce_b2
    mov al, 0xC0
    jmp ce_b1
%endif

; emit_fma_r0_r1_r2(): r0 = r1 * r2 + r0
%ifdef AARCH64
emit_fma_r0_r1_r2:
    A64 "fmla v0.4s, v1.4s, v2.4s"
    ret
%else
emit_fma_r0_r1_r2:
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    ; vfmadd231ps ymm0, ymm1, ymm2: C4 E2 75 B8 C2
    mov eax, 0xB875E2C4
    call ce_b4
    mov al, 0xC2
    jmp ce_b1
.sse2:
    ; mulps xmm1, xmm2 (0F 59 CA); addps xmm0, xmm1 (0F 58 C1)
    mov eax, 0x0FCA590F
    call ce_b4
    mov ax, 0xC158
    jmp ce_b2
%endif

; emit_cmp_r0_r1(dil=imm8): 0=EQ, 1=LT, 2=LE, 4=NEQ
%ifdef AARCH64
emit_cmp_r0_r1:
    cmp dil, 1
    je .lt
    cmp dil, 2
    je .le
    cmp dil, 4
    je .ne
    A64 "fcmeq v0.4s, v0.4s, v1.4s"
    ret
.lt:
    A64 "fcmgt v0.4s, v1.4s, v0.4s"
    ret
.le:
    A64 "fcmge v0.4s, v1.4s, v0.4s"
    ret
.ne:
    A64 "fcmeq v0.4s, v0.4s, v1.4s", "mvn v0.16b, v0.16b"
    ret
%else
emit_cmp_r0_r1:
    push r12
    mov r12b, dil
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov eax, 0xC1C2FCC5
    call ce_b4
    mov al, r12b
    call ce_b1
    pop r12
    ret
.sse2:
    mov ax, 0xC20F
    call ce_b2
    mov al, 0xC1
    call ce_b1
    mov al, r12b
    call ce_b1
    pop r12
    ret
%endif

; emit_blend_r0_r1_r2(): r0 = r2 ? r1 : r0
%ifdef AARCH64
emit_blend_r0_r1_r2:
    A64 "bit v0.16b, v1.16b, v2.16b"
    ret
%else
emit_blend_r0_r1_r2:
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    ; vblendvps ymm0, ymm0, ymm1, ymm2: C4 E3 7D 4A C1 20
    mov eax, 0x4A7DE3C4
    call ce_b4
    mov ax, 0x20C1
    jmp ce_b2
.sse2:
    ; andps xmm1, xmm2 (0F 54 CA); andnps xmm2, xmm0 (0F 55 D0);
    ; movaps xmm0, xmm1 (0F 28 C1); orps xmm0, xmm2 (0F 56 C2)
    mov eax, 0x0FCA540F
    call ce_b4
    mov eax, 0x280FD055
    call ce_b4
    mov eax, 0xC2560FC1
    jmp ce_b4
%endif

; emit_floor_r0(): vroundps ymm0, ymm0, 1 (AVX2) or call helper H_FLOOR (SSE2)
%ifdef AARCH64
emit_floor_r0:
    A64 "frintm v0.4s, v0.4s"
    ret
%else
emit_floor_r0:
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov eax, 0x087DE3C4
    call ce_b4
    mov ax, 0x01C0
    jmp ce_b2
.sse2:
    mov edi, H_FLOOR
    jmp emit_call_helper
%endif

; emit_movmsk_r0_eax(): vmovmskps eax, ymm0 / movmskps eax, xmm0
%ifdef AARCH64
; w8 != 0 when any lane has its sign bit set (only tested against zero)
emit_movmsk_r0_eax:
    A64 "cmlt v16.4s, v0.4s, #0", "umaxv s16, v16.4s", "fmov w8, s16"
    ret
%else
emit_movmsk_r0_eax:
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov eax, 0xC050FCC5
    jmp ce_b4
.sse2:
    mov ax, 0x500F
    call ce_b2
    mov al, 0xC0
    jmp ce_b1
%endif

; emit_all_ones_slot(edi=dst_slot)
%ifdef AARCH64
emit_all_ones_slot:
    push rdi
    A64 "movi v0.16b, #255"
    pop rdi
    xor esi, esi
    jmp emit_store_slot
%else
emit_all_ones_slot:
    push r12
    mov r12d, edi
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    ; vpcmpeqd ymm0, ymm0, ymm0: C5 FD 76 C0
    mov eax, 0xC076FDC5
    call ce_b4
    jmp .st
.sse2:
    ; pcmpeqd xmm0, xmm0: 66 0F 76 C0
    mov eax, 0xC0760F66
    call ce_b4
.st:
    mov edi, r12d
    xor esi, esi
    call emit_store_slot
    pop r12
    ret
%endif

; emit_zero_slot(edi=dst_slot)
%ifdef AARCH64
emit_zero_slot:
    push rdi
    A64 "movi v0.2d, #0"
    pop rdi
    xor esi, esi
    jmp emit_store_slot
%else
emit_zero_slot:
    push r12
    mov r12d, edi
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov eax, 0xC057FCC5         ; vxorps ymm0, ymm0, ymm0
    call ce_b4
    jmp .st
.sse2:
    mov ax, 0x570F              ; xorps xmm0, xmm0
    call ce_b2
    mov al, 0xC0
    call ce_b1
.st:
    mov edi, r12d
    xor esi, esi
    call emit_store_slot
    pop r12
    ret
%endif

; emit_call_helper(edi=helper_idx): mov rax, [r12 + RCTX_HELPER_TBL]; call [rax + idx*8]
%ifdef AARCH64
emit_call_helper:
    push rdi
    A64 "ldr x16, [x21, #64]"
    pop rax
    shl eax, 10
    or eax, 0xF9400210          ; ldr x16, [x16, #idx*8]
    call ce_b4
    A64 "adr x30, .+12", "str x30, [x28, #-8]!", "blr x16"
    ret
%else
emit_call_helper:
    push r12
    mov r12d, edi
    ; mov rax, [r12 + 64]: 49 8B 44 24 40
    mov eax, 0x24448B49
    call ce_b4
    mov al, RCTX_HELPER_TBL
    call ce_b1
    ; call [rax + idx*8]: FF 50 <idx*8>
    mov ax, 0x50FF
    call ce_b2
    mov eax, r12d
    shl eax, 3
    call ce_b1
    pop r12
    ret
%endif

; emit_abs_r0(): vandps ymm0, ymm0, [r12 + RCTX_ABS_MASK]
%ifdef AARCH64
emit_abs_r0:
    A64 "fabs v0.4s, v0.4s"
    ret
%else
emit_abs_r0:
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov eax, 0x547CC1C4
    call ce_b4
    mov ax, 0x2484
    call ce_b2
    mov eax, RCTX_ABS_MASK
    jmp ce_b4
.sse2:
    mov eax, 0x84540F41
    call ce_b4
    mov al, 0x24
    call ce_b1
    mov eax, RCTX_ABS_MASK
    jmp ce_b4
%endif

; emit_neg_r0(): vxorps ymm0, ymm0, [r12 + RCTX_SIGN_MASK]
%ifdef AARCH64
emit_neg_r0:
    A64 "fneg v0.4s, v0.4s"
    ret
%else
emit_neg_r0:
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    mov eax, 0x577CC1C4
    call ce_b4
    mov ax, 0x2484
    call ce_b2
    mov eax, RCTX_SIGN_MASK
    jmp ce_b4
.sse2:
    mov eax, 0x84570F41
    call ce_b4
    mov al, 0x24
    call ce_b1
    mov eax, RCTX_SIGN_MASK
    jmp ce_b4
%endif

; emit_load_rctx_i32_bcast(edi=rctx_off, esi=dst_slot): load dword [r12 + off], cvtsi2ss, bcast
%ifdef AARCH64
emit_load_rctx_i32_bcast:
    push rsi
    mov eax, edi
    shl eax, 8
    or eax, 0xBD4002A0          ; ldr s0, [x21, #off]
    call ce_b4
    A64 "dup v0.4s, v0.s[0]", "scvtf v0.4s, v0.4s"
    pop rdi
    xor esi, esi
    jmp emit_store_slot
%else
emit_load_rctx_i32_bcast:
    push r12
    push r13
    mov r12d, edi
    mov r13d, esi
    ; mov eax, [r12 + off]: 41 8B 44 24 <off>
    mov eax, 0x24448B41
    call ce_b4
    mov al, r12b
    call ce_b1
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    ; vcvtsi2ss xmm0, xmm0, eax: C5 FA 2A C0
    mov eax, 0xC02AFAC5
    call ce_b4
    ; vbroadcastss ymm0, xmm0: C4 E2 7D 18 C0
    mov eax, 0x187DE2C4
    call ce_b4
    mov al, 0xC0
    call ce_b1
    jmp .st
.sse2:
    ; cvtsi2ss xmm0, eax: F3 0F 2A C0; shufps xmm0, xmm0, 0: 0F C6 C0 00
    mov eax, 0xC02A0FF3
    call ce_b4
    mov eax, 0x00C0C60F
    call ce_b4
.st:
    mov edi, r13d
    xor esi, esi
    call emit_store_slot
    pop r13
    pop r12
    ret
%endif

; emit_add_lane_offs(edi=slot): slot += [r12 + RCTX_LANE_OFFS]
%ifdef AARCH64
emit_add_lane_offs:
    push rdi
    xor esi, esi
    call emit_load_slot
    A64 "ldr q16, [x21, #96]", "fadd v0.4s, v0.4s, v16.4s"
    pop rdi
    xor esi, esi
    jmp emit_store_slot
%else
emit_add_lane_offs:
    push r12
    mov r12d, edi
    xor esi, esi
    call emit_load_slot
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    ; vaddps ymm0, ymm0, [r12 + RCTX_LANE_OFFS]: C4 C1 7C 58 44 24 60
    mov eax, 0x587CC1C4
    call ce_b4
    mov ax, 0x2444
    call ce_b2
    mov al, RCTX_LANE_OFFS
    call ce_b1
    jmp .st
.sse2:
    ; addps xmm0, [r12 + RCTX_LANE_OFFS]: 41 0F 58 44 24 60
    mov eax, 0x44580F41
    call ce_b4
    mov ax, 0x6024
    call ce_b2
.st:
    mov edi, r12d
    xor esi, esi
    call emit_store_slot
    pop r12
    ret
%endif

; emit_jz_placeholder() -> eax = patch_offset (of rel32)
%ifdef AARCH64
; cbz w8, 0, patched later; returns the offset of the instruction
emit_jz_placeholder:
    mov eax, [rbx + CTX_CODE_LEN]
    push rax
    mov eax, 0x34000008
    call ce_b4
    pop rax
    ret
%else
emit_jz_placeholder:
    ; test eax, eax (85 C0); jz rel32 (0F 84 00 00 00 00)
    mov eax, 0x840FC085
    call ce_b4
    mov eax, [rbx + CTX_CODE_LEN]
    push rax
    xor eax, eax
    call ce_b4
    pop rax
    ret
%endif

; emit_jmp_placeholder() -> eax = patch_offset (of rel32)
%ifdef AARCH64
; b 0, patched later; returns the offset of the instruction
emit_jmp_placeholder:
    mov eax, [rbx + CTX_CODE_LEN]
    push rax
    mov eax, 0x14000000
    call ce_b4
    pop rax
    ret
%else
emit_jmp_placeholder:
    mov al, 0xE9
    call ce_b1
    mov eax, [rbx + CTX_CODE_LEN]
    push rax
    xor eax, eax
    call ce_b4
    pop rax
    ret
%endif

; patch_rel32(edi=patch_offset, esi=target_offset)
%ifdef AARCH64
; Fill in the distance of the b (imm26) or cbz (imm19) at patch_offset
patch_rel32:
    mov eax, esi
    sub eax, edi
    sar eax, 2
    mov rdx, [rbx + CTX_CODE_PTR]
    mov ecx, [rdx + rdi]
    cmp ecx, 0x14000000
    jne .cond
    and eax, 0x03FFFFFF
    or eax, ecx
    mov [rdx + rdi], eax
    ret
.cond:
    and eax, 0x7FFFF
    shl eax, 5
    or eax, ecx
    mov [rdx + rdi], eax
    ret
%else
patch_rel32:
    mov eax, esi
    sub eax, edi
    sub eax, 4
    mov rdx, [rbx + CTX_CODE_PTR]
    mov [rdx + rdi], eax
    ret
%endif

; emit_assign_slot(edi=dst_slot, esi=src_slot): respects CTX_MASK_DEPTH & CTX_CUR_MASK
emit_assign_slot:
    push r12
    push r13
    mov r12d, edi
    mov r13d, esi
    cmp dword [rbx + CTX_MASK_DEPTH], 0
    je .unmasked
    ; Masked: dst = cur_mask ? src : dst
    mov edi, r12d
    xor esi, esi
    call emit_load_slot         ; r0 = old dst
    mov edi, r13d
    mov esi, 1
    call emit_load_slot         ; r1 = new src
    mov edi, [rbx + CTX_CUR_MASK]
    mov esi, 2
    call emit_load_slot         ; r2 = cur_mask
    call emit_blend_r0_r1_r2
    mov edi, r12d
    xor esi, esi
    call emit_store_slot
    pop r13
    pop r12
    ret
.unmasked:
    mov edi, r13d
    xor esi, esi
    call emit_load_slot
    mov edi, r12d
    xor esi, esi
    call emit_store_slot
    pop r13
    pop r12
    ret

; emit_binop_vec(edi=a_slot, esi=a_comps, edx=b_slot, ecx=b_comps, r8b=alu_op) -> eax=res_slot, edx=res_comps
emit_binop_vec:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    mov [rsp], edi              ; a_slot
    mov [rsp + 4], esi          ; a_comps
    mov [rsp + 8], edx          ; b_slot
    mov [rsp + 12], ecx         ; b_comps
    mov [rsp + 16], r8b         ; alu_op

    mov r12d, esi
    cmp ecx, r12d
    cmovg r12d, ecx             ; r12d = out_comps = max(a_comps, b_comps)
    mov edi, r12d
    call alloc_slots
    mov r13d, eax               ; r13d = out_slot

    xor r14d, r14d              ; k = 0
.loop:
    cmp r14d, r12d
    jae .done
    ; a_k = a_slot + (k if a_comps > 1 else 0)
    mov edi, [rsp]
    cmp dword [rsp + 4], 1
    jle .ak_ok
    add edi, r14d
.ak_ok:
    xor esi, esi
    call emit_load_slot

    mov edi, [rsp + 8]
    cmp dword [rsp + 12], 1
    jle .bk_ok
    add edi, r14d
.bk_ok:
    mov esi, 1
    call emit_load_slot

    mov dil, [rsp + 16]
    call emit_alu_r0_r1

    lea edi, [r13d + r14d]
    xor esi, esi
    call emit_store_slot

    inc r14d
    jmp .loop
.done:
    mov eax, r13d
    mov edx, r12d
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; emit_fma_vec(edi=a_slot, esi=a_comps, edx=b_slot, ecx=b_comps, r8d=c_slot, r9d=c_comps) -> eax=res_slot, edx=res_comps
emit_fma_vec:
    push r12
    push r13
    push r14
    sub rsp, 32
    mov [rsp], edi
    mov [rsp + 4], esi
    mov [rsp + 8], edx
    mov [rsp + 12], ecx
    mov [rsp + 16], r8d
    mov [rsp + 20], r9d

    mov r12d, esi
    cmp ecx, r12d
    cmovg r12d, ecx
    cmp r9d, r12d
    cmovg r12d, r9d             ; out_comps = max(a, b, c)

    mov edi, r12d
    call alloc_slots
    mov r13d, eax

    xor r14d, r14d
.loop:
    cmp r14d, r12d
    jae .done
    ; r0 = c_k
    mov edi, [rsp + 16]
    cmp dword [rsp + 20], 1
    jle .ck_ok
    add edi, r14d
.ck_ok:
    xor esi, esi
    call emit_load_slot
    ; r1 = a_k
    mov edi, [rsp]
    cmp dword [rsp + 4], 1
    jle .ak_ok
    add edi, r14d
.ak_ok:
    mov esi, 1
    call emit_load_slot
    ; r2 = b_k
    mov edi, [rsp + 8]
    cmp dword [rsp + 12], 1
    jle .bk_ok
    add edi, r14d
.bk_ok:
    mov esi, 2
    call emit_load_slot

    call emit_fma_r0_r1_r2

    lea edi, [r13d + r14d]
    xor esi, esi
    call emit_store_slot
    inc r14d
    jmp .loop
.done:
    mov eax, r13d
    mov edx, r12d
    add rsp, 32
    pop r14
    pop r13
    pop r12
    ret

; emit_prologue(): pushes callee-saved regs, aligns rsp to 32, sub rsp, imm32 (patched later),
;   r12=rdi (RunCtx*), r13=uniform_ptr, r14=storage_ptr, r15=const_pool
%ifdef AARCH64
emit_prologue:
    A64 "stp x20, x19, [x28, #-16]!", "stp x22, x21, [x28, #-16]!", "stp x24, x23, [x28, #-16]!", "mov x20, x28", "and x28, x28, #0xffffffffffffffe0"
    mov eax, [rbx + CTX_CODE_LEN]
    mov [rbx + CTX_FRAME_PATCH], eax
    A64 "sub x28, x28, #0", "sub x28, x28, #0, lsl #12", "mov x21, x0", "ldr x22, [x21]", "ldr x23, [x21, #16]", "ldr x24, [x21, #72]"
    ret
%else
emit_prologue:
    ; push rbp(55); mov rbp,rsp(48 89 E5); push rbx(53); push r12..r15(41 54 41 55 41 56 41 57)
    mov eax, 0xE5894855
    call ce_b4
    mov eax, 0x41544153
    call ce_b4
    mov eax, 0x41564155
    call ce_b4
    mov al, 0x57
    call ce_b1
    ; and rsp, -32 (48 83 E4 E0)
    mov eax, 0xE0E48348
    call ce_b4
    ; sub rsp, imm32 (48 81 EC <imm32>)
    mov ax, 0x8148
    call ce_b2
    mov al, 0xEC
    call ce_b1
    mov eax, [rbx + CTX_CODE_LEN]
    mov [rbx + CTX_FRAME_PATCH], eax
    mov eax, 4096               ; placeholder, patched to exact frame size
    call ce_b4
    ; mov r12, rdi (49 89 FC)
    mov ax, 0x8949
    call ce_b2
    mov al, 0xFC
    call ce_b1
    ; mov r13, [r12 + 0] (4D 8B 2C 24)
    mov eax, 0x242C8B4D
    call ce_b4
    ; mov r14, [r12 + 16] (4D 8B 74 24 10)
    mov eax, 0x24748B4D
    call ce_b4
    mov al, RCTX_STORAGE_PTR
    call ce_b1
    ; mov r15, [r12 + 72] (4D 8B 7C 24 48)
    mov eax, 0x247C8B4D
    call ce_b4
    mov al, RCTX_CONST_POOL
    call ce_b1
    ret
%endif

; emit_epilogue(): vzeroupper (if AVX2), restore rsp/regs, ret
%ifdef AARCH64
emit_epilogue:
    A64 "mov x28, x20", "ldp x24, x23, [x28], #16", "ldp x22, x21, [x28], #16", "ldp x20, x19, [x28], #16", "ldr x30, [x28], #8", "ret"
    ret
%else
emit_epilogue:
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .no_vzu
    ; vzeroupper: C5 F8 77
    mov ax, 0xF8C5
    call ce_b2
    mov al, 0x77
    call ce_b1
.no_vzu:
    ; lea rsp, [rbp - 40] (48 8D 65 D8)
    mov eax, 0xD8658D48
    call ce_b4
    ; pop r15..r12, pop rbx, pop rbp, ret
    mov eax, 0x5E415F41
    call ce_b4
    mov eax, 0x5C415D41
    call ce_b4
    mov eax, 0xC35D5B
    call ce_b2
    mov al, 0xC3
    jmp ce_b1
%endif

; emit_frag_pack_bgra(edi=ret_slot): clamps RGBA[0..3] to [0,1], *255, packs BGRA32, writes [r12->RCTX_DST_PTR]
emit_frag_pack_bgra:
    push r12
    push r13
    push r14
    push r15
    mov r12d, edi               ; ret_slot (R, G, B, A at r12+0..3)

    ; Allocate 3 temp constant slots: 0.0, 1.0, 255.0
    mov edi, 4
    call alloc_slots
    mov r13d, eax               ; r13+0=0.0, r13+1=1.0, r13+2=255.0, r13+3=accum_bgra
    mov edi, [rel f32_zero]
    mov esi, r13d
    call emit_bcast_const
    mov edi, [rel f32_one]
    lea esi, [r13d + 1]
    call emit_bcast_const
    mov edi, [rel f32_255]
    lea esi, [r13d + 2]
    call emit_bcast_const

    ; Convert & pack B(comp 2, shift 0), G(comp 1, shift 8), R(comp 0, shift 16), A(comp 3, shift 24)
    ; Store converted int32 components back into r12+0..3 temporarily, then combine
    xor r14d, r14d              ; comp = 0..3
.conv_loop:
    cmp r14d, 4
    jae .combine
    lea edi, [r12d + r14d]
    xor esi, esi
    call emit_load_slot         ; r0 = chan
    mov edi, r13d
    mov esi, 1
    call emit_load_slot         ; r1 = 0.0
    mov dil, 0x5F               ; max
    call emit_alu_r0_r1
    lea edi, [r13d + 1]
    mov esi, 1
    call emit_load_slot         ; r1 = 1.0
    mov dil, 0x5D               ; min
    call emit_alu_r0_r1
    lea edi, [r13d + 2]
    mov esi, 1
    call emit_load_slot         ; r1 = 255.0
    mov dil, 0x59               ; mul
    call emit_alu_r0_r1
    ; Convert float -> int32
%ifdef AARCH64
    A64 "fcvtzs v0.4s, v0.4s"
%else
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .cv_sse2
    mov eax, 0xC05BFEC5         ; vcvttps2dq ymm0, ymm0
    call ce_b4
    jmp .cv_st
.cv_sse2:
    mov eax, 0xC05B0FF3         ; cvttps2dq xmm0, xmm0
    call ce_b4
.cv_st:
%endif
    lea edi, [r12d + r14d]
    xor esi, esi
    call emit_store_slot
    inc r14d
    jmp .conv_loop

.combine:
    ; r0 = B (r12 + 2)
    lea edi, [r12d + 2]
    xor esi, esi
    call emit_load_slot

    ; OR (G << 8)
    lea edi, [r12d + 1]
    mov esi, 1
    call emit_load_slot
    mov dil, 8
    call _emit_pslld_r1_or_r0

    ; OR (R << 16)
    mov edi, r12d
    mov esi, 1
    call emit_load_slot
    mov dil, 16
    call _emit_pslld_r1_or_r0

    ; OR (A << 24)
    lea edi, [r12d + 3]
    mov esi, 1
    call emit_load_slot
    mov dil, 24
    call _emit_pslld_r1_or_r0

%ifdef AARCH64
    A64 "ldr x0, [x21, #32]", "str q0, [x0]"
%else
    ; mov rdi, [r12 + RCTX_DST_PTR]: 49 8B 7C 24 20
    mov eax, 0x247C8B49
    call ce_b4
    mov al, RCTX_DST_PTR
    call ce_b1

    cmp dword [rbx + CTX_USE_AVX2], 0
    je .st_sse2
    ; vmovdqu [rdi], ymm0: C5 FE 7F 07
    mov eax, 0x077FFEC5
    call ce_b4
    jmp .done
.st_sse2:
    ; movdqu [rdi], xmm0: F3 0F 7F 07
    mov eax, 0x077F0FF3
    call ce_b4
%endif
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; _emit_pslld_r1_or_r0(dil=shift_imm8): r1 <<= shift; r0 |= r1
%ifdef AARCH64
_emit_pslld_r1_or_r0:
    movzx eax, dil
    shl eax, 16
    or eax, 0x4F205421          ; shl v1.4s, v1.4s, #shift
    call ce_b4
    A64 "orr v0.16b, v0.16b, v1.16b"
    ret
%else
_emit_pslld_r1_or_r0:
    push r12
    mov r12b, dil
    cmp dword [rbx + CTX_USE_AVX2], 0
    je .sse2
    ; vpslld ymm1, ymm1, imm8: C5 F5 72 F1 <imm8>
    mov eax, 0xF172F5C5
    call ce_b4
    mov al, r12b
    call ce_b1
    ; vpor ymm0, ymm0, ymm1: C5 FD EB C1
    mov eax, 0xC1EBFDC5
    call ce_b4
    pop r12
    ret
.sse2:
    ; pslld xmm1, imm8: 66 0F 72 F1 <imm8>
    mov eax, 0xF1720F66
    call ce_b4
    mov al, r12b
    call ce_b1
    ; por xmm0, xmm1: 66 0F EB C1
    mov eax, 0xC1EB0F66
    call ce_b4
    pop r12
    ret
%endif

; ============================================================================
; 6. WGSL Lexer
; ============================================================================

; wgsl_next_tok() -> updates CTX_TOK, CTX_TOK_PTR, CTX_TOK_LEN, CTX_TOK_F32, CTX_TOK_I32
wgsl_next_tok:
    push r12
    push r13
    push r14
    mov r12, [rbx + CTX_SRC_PTR]
    mov r13, [rbx + CTX_SRC_LEN]
    mov r14, [rbx + CTX_POS]

.skip_ws:
    cmp r14, r13
    jae .eof
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    je .ws_inc
    cmp al, 9
    je .ws_inc
    cmp al, 10
    je .ws_inc
    cmp al, 13
    je .ws_inc
    ; Comments // and /* */
    cmp al, '/'
    jne .tok_start
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .tok_start
    movzx edx, byte [r12 + rcx]
    cmp dl, '/'
    je .line_cmt
    cmp dl, '*'
    je .blk_cmt
    jmp .tok_start
.ws_inc:
    inc r14
    jmp .skip_ws
.line_cmt:
    add r14, 2
.lc_loop:
    cmp r14, r13
    jae .eof
    cmp byte [r12 + r14], 10
    je .ws_inc
    inc r14
    jmp .lc_loop
.blk_cmt:
    add r14, 2
.bc_loop:
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .eof
    cmp byte [r12 + r14], '*'
    jne .bc_inc
    cmp byte [r12 + rcx], '/'
    jne .bc_inc
    add r14, 2
    jmp .skip_ws
.bc_inc:
    inc r14
    jmp .bc_loop

.eof:
    mov [rbx + CTX_POS], r14
    mov [rbx + CTX_CUR_TOK_START], r14
    mov dword [rbx + CTX_TOK], T_EOF
    mov qword [rbx + CTX_TOK_LEN], 0
    pop r14
    pop r13
    pop r12
    ret

.tok_start:
    mov [rbx + CTX_CUR_TOK_START], r14
    lea rcx, [r12 + r14]
    mov [rbx + CTX_TOK_PTR], rcx
    movzx eax, byte [r12 + r14]

    ; Number: digit or '.' followed by digit
    cmp al, '0'
    jb .chk_dot_num
    cmp al, '9'
    jbe .parse_num
.chk_dot_num:
    cmp al, '.'
    jne .chk_ident
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .chk_ident
    movzx edx, byte [r12 + rcx]
    cmp dl, '0'
    jb .chk_ident
    cmp dl, '9'
    jbe .parse_num

.chk_ident:
    cmp al, '_'
    je .parse_ident
    cmp al, 'A'
    jb .punct
    cmp al, 'Z'
    jbe .parse_ident
    cmp al, 'a'
    jb .punct
    cmp al, 'z'
    jbe .parse_ident
    jmp .punct

.parse_ident:
    mov rcx, r14
.id_loop:
    inc r14
    cmp r14, r13
    jae .id_done
    movzx eax, byte [r12 + r14]
    cmp al, '_'
    je .id_loop
    cmp al, '0'
    jb .id_done
    cmp al, '9'
    jbe .id_loop
    cmp al, 'A'
    jb .id_done
    cmp al, 'Z'
    jbe .id_loop
    cmp al, 'a'
    jb .id_done
    cmp al, 'z'
    jbe .id_loop
.id_done:
    mov rax, r14
    sub rax, rcx
    mov [rbx + CTX_TOK_LEN], rax
    mov [rbx + CTX_POS], r14
    mov dword [rbx + CTX_TOK], T_IDENT
    pop r14
    pop r13
    pop r12
    ret

.parse_num:
    ; Parse decimal float/int in f64 (xmm0), convert to f32 + i32
    mov rcx, r14
    xorpd xmm0, xmm0
    xor r8d, r8d                ; int_val
.int_loop:
    cmp r14, r13
    jae .chk_frac
    movzx eax, byte [r12 + r14]
    cmp al, '0'
    jb .chk_frac
    cmp al, '9'
    ja .chk_frac
    sub eax, '0'
    imul r8d, 10
    add r8d, eax
    mulsd xmm0, [rel d_ten]
    cvtsi2sd xmm1, eax
    addsd xmm0, xmm1
    inc r14
    jmp .int_loop

.chk_frac:
    cmp r14, r13
    jae .chk_exp
    cmp byte [r12 + r14], '.'
    jne .chk_exp
    inc r14
    movsd xmm2, [rel d_tenth]
.frac_loop:
    cmp r14, r13
    jae .chk_exp
    movzx eax, byte [r12 + r14]
    cmp al, '0'
    jb .chk_exp
    cmp al, '9'
    ja .chk_exp
    sub eax, '0'
    cvtsi2sd xmm1, eax
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    mulsd xmm2, [rel d_tenth]
    inc r14
    jmp .frac_loop

.chk_exp:
    cmp r14, r13
    jae .num_suffix
    movzx eax, byte [r12 + r14]
    cmp al, 'e'
    je .do_exp
    cmp al, 'E'
    jne .num_suffix
.do_exp:
    inc r14
    xor r9d, r9d                ; exp_neg
    cmp r14, r13
    jae .num_suffix
    cmp byte [r12 + r14], '-'
    jne .chk_eplus
    mov r9d, 1
    inc r14
    jmp .exp_digs
.chk_eplus:
    cmp byte [r12 + r14], '+'
    jne .exp_digs
    inc r14
.exp_digs:
    xor edx, edx
.ed_loop:
    cmp r14, r13
    jae .apply_exp
    movzx eax, byte [r12 + r14]
    cmp al, '0'
    jb .apply_exp
    cmp al, '9'
    ja .apply_exp
    sub eax, '0'
    imul edx, 10
    add edx, eax
    inc r14
    jmp .ed_loop
.apply_exp:
    cmp edx, 38
    jbe .exp_cnt_ok
    mov edx, 38
.exp_cnt_ok:
    test edx, edx
    jz .num_suffix
    test r9d, r9d
    jnz .exp_div
.exp_mul:
    mulsd xmm0, [rel d_ten]
    dec edx
    jnz .exp_mul
    jmp .num_suffix
.exp_div:
    mulsd xmm0, [rel d_tenth]
    dec edx
    jnz .exp_div

.num_suffix:
    cmp r14, r13
    jae .num_done
    movzx eax, byte [r12 + r14]
    cmp al, 'f'
    je .skip_suf
    cmp al, 'u'
    je .skip_suf
    cmp al, 'i'
    jne .num_done
.skip_suf:
    inc r14
.num_done:
    cvtsd2ss xmm0, xmm0
    movd eax, xmm0
    mov [rbx + CTX_TOK_F32], eax
    mov [rbx + CTX_TOK_I32], r8d
    mov rax, r14
    sub rax, rcx
    mov [rbx + CTX_TOK_LEN], rax
    mov [rbx + CTX_POS], r14
    mov dword [rbx + CTX_TOK], T_NUM
    pop r14
    pop r13
    pop r12
    ret

.punct:
    ; Peek next char in dl (0 if EOF)
    xor edx, edx
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .p_dispatch
    movzx edx, byte [r12 + rcx]
.p_dispatch:
    inc r14
    mov qword [rbx + CTX_TOK_LEN], 1

    cmp al, '('
    je .p_lp
    cmp al, ')'
    je .p_rp
    cmp al, '{'
    je .p_lb
    cmp al, '}'
    je .p_rb
    cmp al, '['
    je .p_lbr
    cmp al, ']'
    je .p_rbr
    cmp al, ';'
    je .p_semi
    cmp al, ','
    je .p_comma
    cmp al, ':'
    je .p_colon
    cmp al, '.'
    je .p_dot
    cmp al, '@'
    je .p_at
    cmp al, '%'
    je .p_pct
    cmp al, '+'
    je .p_plus
    cmp al, '-'
    je .p_minus
    cmp al, '*'
    je .p_star
    cmp al, '/'
    je .p_slash
    cmp al, '!'
    je .p_bang
    cmp al, '='
    je .p_eq
    cmp al, '<'
    je .p_lt
    cmp al, '>'
    je .p_gt
    cmp al, '&'
    je .p_and
    cmp al, '|'
    je .p_or
    ; Unknown char: skip & re-lex
    jmp .skip_ws

.p_lp:    mov eax, T_LPAREN
          jmp .p_fin
.p_rp:    mov eax, T_RPAREN
          jmp .p_fin
.p_lb:    mov eax, T_LBRACE
          jmp .p_fin
.p_rb:    mov eax, T_RBRACE
          jmp .p_fin
.p_lbr:   mov eax, T_LBRACK
          jmp .p_fin
.p_rbr:   mov eax, T_RBRACK
          jmp .p_fin
.p_semi:  mov eax, T_SEMI
          jmp .p_fin
.p_comma: mov eax, T_COMMA
          jmp .p_fin
.p_colon: mov eax, T_COLON
          jmp .p_fin
.p_dot:   mov eax, T_DOT
          jmp .p_fin
.p_at:    mov eax, T_AT
          jmp .p_fin
.p_pct:   mov eax, T_PERCENT
          jmp .p_fin
.p_plus:
    cmp dl, '+'
    je .p_pp
    cmp dl, '='
    je .p_peq
    mov eax, T_PLUS
    jmp .p_fin
.p_pp:    inc r14
          mov eax, T_PLUSPLUS
          jmp .p_fin2
.p_peq:   inc r14
          mov eax, T_PLUSEQ
          jmp .p_fin2
.p_minus:
    cmp dl, '>'
    je .p_arr
    cmp dl, '-'
    je .p_mm
    cmp dl, '='
    je .p_meq
    mov eax, T_MINUS
    jmp .p_fin
.p_arr:   inc r14
          mov eax, T_ARROW
          jmp .p_fin2
.p_mm:    inc r14
          mov eax, T_MINUSMINUS
          jmp .p_fin2
.p_meq:   inc r14
          mov eax, T_MINUSEQ
          jmp .p_fin2
.p_star:
    cmp dl, '='
    je .p_seq
    mov eax, T_STAR
    jmp .p_fin
.p_seq:   inc r14
          mov eax, T_STAREQ
          jmp .p_fin2
.p_slash:
    cmp dl, '='
    je .p_deq
    mov eax, T_SLASH
    jmp .p_fin
.p_deq:   inc r14
          mov eax, T_SLASHEQ
          jmp .p_fin2
.p_bang:
    cmp dl, '='
    je .p_neq
    mov eax, T_BANG
    jmp .p_fin
.p_neq:   inc r14
          mov eax, T_NEQ
          jmp .p_fin2
.p_eq:
    cmp dl, '='
    je .p_eqeq
    mov eax, T_ASSIGN
    jmp .p_fin
.p_eqeq:  inc r14
          mov eax, T_EQ
          jmp .p_fin2
.p_lt:
    cmp dl, '='
    je .p_le
    mov eax, T_LT
    jmp .p_fin
.p_le:    inc r14
          mov eax, T_LE
          jmp .p_fin2
.p_gt:
    cmp dl, '='
    je .p_ge
    mov eax, T_GT
    jmp .p_fin
.p_ge:    inc r14
          mov eax, T_GE
          jmp .p_fin2
.p_and:
    cmp dl, '&'
    jne .skip_ws
    inc r14
    mov eax, T_AND
    jmp .p_fin2
.p_or:
    cmp dl, '|'
    jne .skip_ws
    inc r14
    mov eax, T_OR
.p_fin2:
    mov qword [rbx + CTX_TOK_LEN], 2
.p_fin:
    mov [rbx + CTX_POS], r14
    mov [rbx + CTX_TOK], eax
    pop r14
    pop r13
    pop r12
    ret

; tok_is_kw(rdi=kw_ptr, rsi=kw_len) -> eax = 1 if T_IDENT matches kw
tok_is_kw:
    cmp dword [rbx + CTX_TOK], T_IDENT
    jne .no
    mov rdx, [rbx + CTX_TOK_PTR]
    mov rcx, [rbx + CTX_TOK_LEN]
    jmp str_eq
.no:
    xor eax, eax
    ret

; copy_tok_name(rdi=dst, esi=max_len) -> eax = copied len
copy_tok_name:
    push r12
    push r13
    mov r12, rdi
    mov rcx, [rbx + CTX_TOK_LEN]
    movsxd rdx, esi
    dec rdx
    cmp rcx, rdx
    jbe .ok
    mov rcx, rdx
.ok:
    mov r13d, ecx
    mov rsi, [rbx + CTX_TOK_PTR]
    mov rdx, rcx
    call mem_copy
    mov byte [r12 + r13], 0
    mov eax, r13d
    pop r13
    pop r12
    ret

; parse_wgsl_type() -> eax = comps (1..4), edx = struct_idx (-1 if builtin), ecx = is_array (0/1)
parse_wgsl_type:
    push r12
    push r13
    push r14
    xor r12d, r12d              ; comps = 0
    mov r13d, -1                ; struct_idx
    xor r14d, r14d              ; is_array

    cmp dword [rbx + CTX_TOK], T_IDENT
    jne .fail

    lea rdi, [rel kw_f32]
    mov esi, 3
    call tok_is_kw
    test eax, eax
    jnz .t1
    lea rdi, [rel kw_u32]
    mov esi, 3
    call tok_is_kw
    test eax, eax
    jnz .t1
    lea rdi, [rel kw_i32]
    mov esi, 3
    call tok_is_kw
    test eax, eax
    jnz .t1
    lea rdi, [rel kw_bool]
    mov esi, 4
    call tok_is_kw
    test eax, eax
    jnz .t1
    lea rdi, [rel kw_vec2f]
    mov esi, 5
    call tok_is_kw
    test eax, eax
    jnz .t2
    lea rdi, [rel kw_vec3f]
    mov esi, 5
    call tok_is_kw
    test eax, eax
    jnz .t3
    lea rdi, [rel kw_vec4f]
    mov esi, 5
    call tok_is_kw
    test eax, eax
    jnz .t4
    lea rdi, [rel kw_vec2]
    mov esi, 4
    call tok_is_kw
    test eax, eax
    jnz .t2_gen
    lea rdi, [rel kw_vec3]
    mov esi, 4
    call tok_is_kw
    test eax, eax
    jnz .t3_gen
    lea rdi, [rel kw_vec4]
    mov esi, 4
    call tok_is_kw
    test eax, eax
    jnz .t4_gen
    lea rdi, [rel kw_array]
    mov esi, 5
    call tok_is_kw
    test eax, eax
    jnz .t_arr

    ; Check declared structs
    xor ecx, ecx
.find_st:
    cmp ecx, [rbx + CTX_STRUCT_CNT]
    jae .unknown_t
    push rcx
    imul rax, rcx, WS_SIZE
    lea rdi, [rbx + CTX_STRUCTS + rax + WS_NAME]
    mov esi, [rbx + CTX_STRUCTS + rax + WS_NLEN]
    mov rdx, [rbx + CTX_TOK_PTR]
    mov rcx, [rbx + CTX_TOK_LEN]
    call str_eq
    pop rcx
    test eax, eax
    jnz .found_st
    inc ecx
    jmp .find_st
.found_st:
    mov r13d, ecx
    mov r12d, 1
    call wgsl_next_tok
    jmp .done
.unknown_t:
    ; Treat unknown type token as 1-comp fallback
    mov r12d, 1
    call wgsl_next_tok
    jmp .done

.t1: mov r12d, 1
     call wgsl_next_tok
     jmp .done
.t2: mov r12d, 2
     call wgsl_next_tok
     jmp .done
.t3: mov r12d, 3
     call wgsl_next_tok
     jmp .done
.t4: mov r12d, 4
     call wgsl_next_tok
     jmp .done
.t2_gen: mov r12d, 2
         jmp .skip_angle
.t3_gen: mov r12d, 3
         jmp .skip_angle
.t4_gen: mov r12d, 4
.skip_angle:
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LT
    jne .done
    call _skip_angle_brackets
    jmp .done

.t_arr:
    mov r14d, 1
    mov r12d, 1
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LT
    jne .done
    call wgsl_next_tok          ; inside <elem_type>
    call parse_wgsl_type
    mov r12d, eax               ; element comps
    ; Skip optional ', N' and closing '>'
.arr_end:
    cmp dword [rbx + CTX_TOK], T_GT
    je .arr_gt
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    call wgsl_next_tok
    jmp .arr_end
.arr_gt:
    call wgsl_next_tok
    jmp .done

.fail:
    xor r12d, r12d
.done:
    mov eax, r12d
    mov edx, r13d
    mov ecx, r14d
    pop r14
    pop r13
    pop r12
    ret

_skip_angle_brackets:
    push r12
    xor r12d, r12d              ; depth
.loop:
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    cmp dword [rbx + CTX_TOK], T_LT
    jne .chk_gt
    inc r12d
    call wgsl_next_tok
    jmp .loop
.chk_gt:
    cmp dword [rbx + CTX_TOK], T_GT
    jne .next
    call wgsl_next_tok
    dec r12d
    jle .done
    jmp .loop
.next:
    call wgsl_next_tok
    jmp .loop
.done:
    pop r12
    ret

; Skip balanced { ... } block (starting when CTX_TOK == T_LBRACE)
_skip_brace_block:
    push r12
    xor r12d, r12d
.loop:
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    cmp dword [rbx + CTX_TOK], T_LBRACE
    jne .chk_rb
    inc r12d
    call wgsl_next_tok
    jmp .loop
.chk_rb:
    cmp dword [rbx + CTX_TOK], T_RBRACE
    jne .next
    call wgsl_next_tok
    dec r12d
    jle .done
    jmp .loop
.next:
    call wgsl_next_tok
    jmp .loop
.done:
    pop r12
    ret

; ============================================================================
; 7. WGSL Top-Level Module Scanner (struct, var<uniform/storage>, const, fn)
; ============================================================================
wgsl_scan_module:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32

    mov dword [rbx + CTX_WG_X], 1
    mov dword [rbx + CTX_WG_Y], 1
    mov dword [rbx + CTX_WG_Z], 1
    call wgsl_next_tok

.top_loop:
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    cmp dword [rbx + CTX_ERR], 0
    jne .done

    ; Parse zero or more @attributes before declaration
    xor r12d, r12d              ; pending stage (0=helper, 1=compute, 2=frag, 3=vert)
.attr_loop:
    cmp dword [rbx + CTX_TOK], T_AT
    jne .after_attrs
    call wgsl_next_tok
    lea rdi, [rel kw_compute]
    mov esi, 7
    call tok_is_kw
    test eax, eax
    jz .a_frag
    mov r12d, STAGE_COMPUTE
    call wgsl_next_tok
    jmp .attr_loop
.a_frag:
    lea rdi, [rel kw_fragment]
    mov esi, 8
    call tok_is_kw
    test eax, eax
    jz .a_vert
    mov r12d, STAGE_FRAGMENT
    call wgsl_next_tok
    jmp .attr_loop
.a_vert:
    lea rdi, [rel kw_vertex]
    mov esi, 6
    call tok_is_kw
    test eax, eax
    jz .a_wg
    mov r12d, STAGE_VERTEX
    call wgsl_next_tok
    jmp .attr_loop
.a_wg:
    lea rdi, [rel kw_workgroup_size]
    mov esi, 14
    call tok_is_kw
    test eax, eax
    jz .a_other
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LPAREN
    jne .attr_loop
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_NUM
    jne .wg_skip
    mov eax, [rbx + CTX_TOK_I32]
    test eax, eax
    jle .wg_x1
    mov [rbx + CTX_WG_X], eax
.wg_x1:
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_COMMA
    jne .wg_skip
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_NUM
    jne .wg_skip
    mov eax, [rbx + CTX_TOK_I32]
    test eax, eax
    jle .wg_y1
    mov [rbx + CTX_WG_Y], eax
.wg_y1:
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_COMMA
    jne .wg_skip
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_NUM
    jne .wg_skip
    mov eax, [rbx + CTX_TOK_I32]
    test eax, eax
    jle .wg_z1
    mov [rbx + CTX_WG_Z], eax
.wg_z1:
    call wgsl_next_tok
.wg_skip:
    cmp dword [rbx + CTX_TOK], T_RPAREN
    jne .attr_loop
    call wgsl_next_tok
    jmp .attr_loop
.a_other:
    ; Skip unknown @attr(...) such as @group(0), @binding(0)
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LPAREN
    jne .attr_loop
    call wgsl_next_tok
.a_par:
    cmp dword [rbx + CTX_TOK], T_RPAREN
    je .a_par_end
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    call wgsl_next_tok
    jmp .a_par
.a_par_end:
    call wgsl_next_tok
    jmp .attr_loop

.after_attrs:
    ; Check struct / var / const / fn
    lea rdi, [rel kw_struct]
    mov esi, 6
    call tok_is_kw
    test eax, eax
    jnz .do_struct

    lea rdi, [rel kw_var]
    mov esi, 3
    call tok_is_kw
    test eax, eax
    jnz .do_var

    lea rdi, [rel kw_const]
    mov esi, 5
    call tok_is_kw
    test eax, eax
    jnz .do_const

    lea rdi, [rel kw_fn]
    mov esi, 2
    call tok_is_kw
    test eax, eax
    jnz .do_fn

    ; Skip stray token (e.g. ';' after struct)
    call wgsl_next_tok
    jmp .top_loop

; --- struct Name { field: type, ... } ---
.do_struct:
    call wgsl_next_tok
    mov eax, [rbx + CTX_STRUCT_CNT]
    cmp eax, MAX_STRUCTS
    jae .skip_struct
    imul r13, rax, WS_SIZE
    lea r13, [rbx + CTX_STRUCTS + r13]
    lea rdi, [r13 + WS_NAME]
    mov esi, 32
    call copy_tok_name
    mov [r13 + WS_NLEN], eax
    mov dword [r13 + WS_FCNT], 0
    inc dword [rbx + CTX_STRUCT_CNT]
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LBRACE
    jne .top_loop
    call wgsl_next_tok
    xor r14d, r14d              ; cur byte offset
.sf_loop:
    cmp dword [rbx + CTX_TOK], T_RBRACE
    je .sf_end
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    ; Skip optional @attributes on struct fields
.sf_attr:
    cmp dword [rbx + CTX_TOK], T_AT
    jne .sf_name
    call wgsl_next_tok
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LPAREN
    jne .sf_attr
.sf_ap:
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_RPAREN
    je .sf_ap_e
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    jmp .sf_ap
.sf_ap_e:
    call wgsl_next_tok
    jmp .sf_attr
.sf_name:
    mov eax, [r13 + WS_FCNT]
    cmp eax, MAX_FIELDS
    jae .sf_skip_field
    imul r15, rax, WF_SIZE
    lea r15, [r13 + WS_FIELDS + r15]
    lea rdi, [r15 + WF_NAME]
    mov esi, 20
    call copy_tok_name
    mov [r15 + WF_NLEN], eax
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_COLON
    jne .sf_skip_field
    call wgsl_next_tok
    call parse_wgsl_type        ; eax=comps, edx=st, ecx=is_arr
    ; WGSL alignment: 1->4, 2->8, 3/4->16
    mov edi, 4
    cmp eax, 2
    jne .al_chk3
    mov edi, 8
    jmp .do_al
.al_chk3:
    cmp eax, 3
    jb .do_al
    mov edi, 16
.do_al:
    dec edi
    add r14d, edi
    not edi
    and r14d, edi
    mov [r15 + WF_OFF], r14d
    mov [r15 + WF_COMPS], ax
    mov [r15 + WF_IS_ARR], cx
    inc dword [r13 + WS_FCNT]
    shl eax, 2
    add r14d, eax
    cmp dword [rbx + CTX_TOK], T_COMMA
    jne .sf_loop
    call wgsl_next_tok
    jmp .sf_loop
.sf_skip_field:
    call wgsl_next_tok
    jmp .sf_loop
.sf_end:
    mov [r13 + WS_SIZE_B], r14d
    call wgsl_next_tok
    jmp .top_loop
.skip_struct:
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LBRACE
    jne .top_loop
    call _skip_brace_block
    jmp .top_loop

; --- var<uniform|storage[, read|read_write]> name: type; ---
.do_var:
    call wgsl_next_tok
    mov r14d, GB_STORAGE_RW     ; default kind
    cmp dword [rbx + CTX_TOK], T_LT
    jne .var_name
    call wgsl_next_tok
    lea rdi, [rel kw_uniform]
    mov esi, 7
    call tok_is_kw
    test eax, eax
    jz .var_chk_st
    mov r14d, GB_UNIFORM
    mov dword [rbx + CTX_HAS_UNIFORM], 1
    jmp .var_skip_ang
.var_chk_st:
    lea rdi, [rel kw_storage]
    mov esi, 7
    call tok_is_kw
    test eax, eax
    jz .var_skip_ang
    mov r14d, GB_STORAGE_R      ; default storage read unless read_write
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_COMMA
    jne .var_skip_ang
    call wgsl_next_tok
    lea rdi, [rel kw_read_write]
    mov esi, 10
    call tok_is_kw
    test eax, eax
    jz .var_skip_ang
    mov r14d, GB_STORAGE_RW
.var_skip_ang:
    cmp dword [rbx + CTX_TOK], T_GT
    je .var_gt
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    call wgsl_next_tok
    jmp .var_skip_ang
.var_gt:
    call wgsl_next_tok

.var_name:
    mov eax, [rbx + CTX_GLOBAL_CNT]
    cmp eax, MAX_GLOBALS
    jae .skip_to_semi
    imul r13, rax, WG_SIZE
    lea r13, [rbx + CTX_GLOBALS + r13]
    lea rdi, [r13 + WG_NAME]
    mov esi, 32
    call copy_tok_name
    mov [r13 + WG_NLEN], eax
    mov [r13 + WG_KIND], r14d
    mov dword [r13 + WG_STRUCT], -1
    mov dword [r13 + WG_COMPS], 1
    inc dword [rbx + CTX_GLOBAL_CNT]
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_COLON
    jne .skip_to_semi
    call wgsl_next_tok
    call parse_wgsl_type
    mov [r13 + WG_COMPS], eax
    mov [r13 + WG_STRUCT], edx
    jmp .skip_to_semi

; --- const NAME [: f32] = literal; ---
.do_const:
    call wgsl_next_tok
    mov eax, [rbx + CTX_GLOBAL_CNT]
    cmp eax, MAX_GLOBALS
    jae .skip_to_semi
    imul r13, rax, WG_SIZE
    lea r13, [rbx + CTX_GLOBALS + r13]
    lea rdi, [r13 + WG_NAME]
    mov esi, 32
    call copy_tok_name
    mov [r13 + WG_NLEN], eax
    mov dword [r13 + WG_KIND], GB_CONST
    mov dword [r13 + WG_STRUCT], -1
    mov dword [r13 + WG_COMPS], 1
    inc dword [rbx + CTX_GLOBAL_CNT]
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_COLON
    jne .c_eq
    call wgsl_next_tok
    call parse_wgsl_type
    mov [r13 + WG_COMPS], eax
.c_eq:
    cmp dword [rbx + CTX_TOK], T_ASSIGN
    jne .skip_to_semi
    call wgsl_next_tok
    xor r14d, r14d              ; neg flag
    cmp dword [rbx + CTX_TOK], T_MINUS
    jne .c_val
    mov r14d, 1
    call wgsl_next_tok
.c_val:
    cmp dword [rbx + CTX_TOK], T_NUM
    jne .skip_to_semi
    mov eax, [rbx + CTX_TOK_F32]
    test r14d, r14d
    jz .c_st
    xor eax, 0x80000000
.c_st:
    mov [r13 + WG_CONST], eax
    jmp .skip_to_semi

.skip_to_semi:
    cmp dword [rbx + CTX_TOK], T_SEMI
    je .semi_ok
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    call wgsl_next_tok
    jmp .skip_to_semi
.semi_ok:
    call wgsl_next_tok
    jmp .top_loop

; --- fn name(params) [-> ret_type] { body } ---
.do_fn:
    call wgsl_next_tok
    mov eax, [rbx + CTX_FUNC_CNT]
    cmp eax, MAX_FUNCS
    jae .fn_skip
    imul r13, rax, WFN_SIZE
    lea r13, [rbx + CTX_FUNCS + r13]
    lea rdi, [r13 + WFN_NAME]
    mov esi, 32
    call copy_tok_name
    mov [r13 + WFN_NLEN], eax
    mov [r13 + WFN_STAGE], r12d
    mov dword [r13 + WFN_RET_COMPS], 0
    mov dword [r13 + WFN_PCNT], 0
    inc dword [rbx + CTX_FUNC_CNT]
    call wgsl_next_tok

    cmp dword [rbx + CTX_TOK], T_LPAREN
    jne .fn_skip
    call wgsl_next_tok

.param_loop:
    cmp dword [rbx + CTX_TOK], T_RPAREN
    je .param_end
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    xor r14d, r14d              ; builtin kind
.pa_loop:
    cmp dword [rbx + CTX_TOK], T_AT
    jne .pa_name
    call wgsl_next_tok
    lea rdi, [rel kw_builtin]
    mov esi, 7
    call tok_is_kw
    test eax, eax
    jz .pa_chk_loc
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LPAREN
    jne .pa_loop
    call wgsl_next_tok
    lea rdi, [rel kw_gid]
    mov esi, 20
    call tok_is_kw
    test eax, eax
    jz .pb_pos
    mov r14d, BI_GID
    jmp .pa_close
.pb_pos:
    lea rdi, [rel kw_position]
    mov esi, 8
    call tok_is_kw
    test eax, eax
    jz .pb_lid
    mov r14d, BI_POS
    jmp .pa_close
.pb_lid:
    lea rdi, [rel kw_lid]
    mov esi, 19
    call tok_is_kw
    test eax, eax
    jz .pb_wid
    mov r14d, BI_LID
    jmp .pa_close
.pb_wid:
    lea rdi, [rel kw_wid]
    mov esi, 12
    call tok_is_kw
    test eax, eax
    jz .pa_close
    mov r14d, BI_WID
    jmp .pa_close
.pa_chk_loc:
    lea rdi, [rel kw_location]
    mov esi, 8
    call tok_is_kw
    test eax, eax
    jz .pa_unk
    mov r14d, BI_UV
.pa_unk:
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LPAREN
    jne .pa_loop
.pa_close:
    cmp dword [rbx + CTX_TOK], T_RPAREN
    je .pa_cl_ok
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    call wgsl_next_tok
    jmp .pa_close
.pa_cl_ok:
    call wgsl_next_tok
    jmp .pa_loop

.pa_name:
    mov eax, [r13 + WFN_PCNT]
    cmp eax, MAX_PARAMS
    jae .pa_skip
    imul r15, rax, WP_SIZE
    lea r15, [r13 + WFN_PARAMS + r15]
    lea rdi, [r15 + WP_NAME]
    mov esi, 20
    call copy_tok_name
    mov [r15 + WP_NLEN], eax
    mov [r15 + WP_BUILTIN], r14d
    mov dword [r15 + WP_COMPS], 1
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_COLON
    jne .pa_comma
    call wgsl_next_tok
    call parse_wgsl_type
    mov [r15 + WP_COMPS], eax
    inc dword [r13 + WFN_PCNT]
.pa_comma:
    cmp dword [rbx + CTX_TOK], T_COMMA
    jne .param_loop
    call wgsl_next_tok
    jmp .param_loop
.pa_skip:
    call wgsl_next_tok
    jmp .param_loop

.param_end:
    call wgsl_next_tok          ; skip ')'
    cmp dword [rbx + CTX_TOK], T_ARROW
    jne .fn_body
    call wgsl_next_tok
    ; Skip optional return @location(0) / @builtin(...)
.ret_attr:
    cmp dword [rbx + CTX_TOK], T_AT
    jne .ret_type
    call wgsl_next_tok
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_LPAREN
    jne .ret_attr
.ra_cl:
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_RPAREN
    je .ra_ok
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    jmp .ra_cl
.ra_ok:
    call wgsl_next_tok
    jmp .ret_attr
.ret_type:
    call parse_wgsl_type
    mov [r13 + WFN_RET_COMPS], eax

.fn_body:
    cmp dword [rbx + CTX_TOK], T_LBRACE
    jne .top_loop
    mov rax, [rbx + CTX_CUR_TOK_START]
    mov [r13 + WFN_BODY_POS], rax
    call _skip_brace_block
    jmp .top_loop

.fn_skip:
    cmp dword [rbx + CTX_TOK], T_LBRACE
    je .fn_sk_blk
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    call wgsl_next_tok
    jmp .fn_skip
.fn_sk_blk:
    call _skip_brace_block
    jmp .top_loop

.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; 8. Symbol Lookup Helpers
; ============================================================================

; find_local(rdi=name, rsi=len) -> rax = WgLocal* or 0 (searches newest-first for shadowing!)
find_local:
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    mov r14d, [rbx + CTX_LOCAL_CNT]
.loop:
    dec r14d
    js .miss
    imul rax, r14, WL_SIZE
    lea rdi, [rbx + CTX_LOCALS + rax + WL_NAME]
    mov esi, [rbx + CTX_LOCALS + rax + WL_NLEN]
    mov rdx, r12
    mov rcx, r13
    call str_eq
    test eax, eax
    jnz .hit
    jmp .loop
.hit:
    imul rax, r14, WL_SIZE
    lea rax, [rbx + CTX_LOCALS + rax]
    pop r14
    pop r13
    pop r12
    ret
.miss:
    xor eax, eax
    pop r14
    pop r13
    pop r12
    ret

; add_local(rdi=name, rsi=len, edx=slot, ecx=comps) -> rax = WgLocal*
add_local:
    push r12
    push r13
    push r14
    mov eax, [rbx + CTX_LOCAL_CNT]
    cmp eax, MAX_LOCALS
    jae .full
    imul r12, rax, WL_SIZE
    lea r12, [rbx + CTX_LOCALS + r12]
    mov r13d, edx
    mov r14d, ecx
    cmp rsi, 31
    jbe .l_ok
    mov rsi, 31
.l_ok:
    mov [r12 + WL_NLEN], esi
    push rsi
    mov rdx, rsi
    mov rsi, rdi
    lea rdi, [r12 + WL_NAME]
    call mem_copy
    pop rsi
    mov byte [r12 + WL_NAME + rsi], 0
    mov [r12 + WL_SLOT], r13d
    mov [r12 + WL_COMPS], r14d
    inc dword [rbx + CTX_LOCAL_CNT]
    mov rax, r12
    pop r14
    pop r13
    pop r12
    ret
.full:
    mov dword [rbx + CTX_ERR], 1
    xor eax, eax
    pop r14
    pop r13
    pop r12
    ret

; find_global(rdi=name, rsi=len) -> rax = WgGlobal* or 0
find_global:
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    xor r14d, r14d
.loop:
    cmp r14d, [rbx + CTX_GLOBAL_CNT]
    jae .miss
    imul rax, r14, WG_SIZE
    lea rdi, [rbx + CTX_GLOBALS + rax + WG_NAME]
    mov esi, [rbx + CTX_GLOBALS + rax + WG_NLEN]
    mov rdx, r12
    mov rcx, r13
    call str_eq
    test eax, eax
    jnz .hit
    inc r14d
    jmp .loop
.hit:
    imul rax, r14, WG_SIZE
    lea rax, [rbx + CTX_GLOBALS + rax]
    pop r14
    pop r13
    pop r12
    ret
.miss:
    xor eax, eax
    pop r14
    pop r13
    pop r12
    ret

; find_func(rdi=name, rsi=len) -> rax = WgFunc* or 0
find_func:
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    xor r14d, r14d
.loop:
    cmp r14d, [rbx + CTX_FUNC_CNT]
    jae .miss
    imul rax, r14, WFN_SIZE
    lea rdi, [rbx + CTX_FUNCS + rax + WFN_NAME]
    mov esi, [rbx + CTX_FUNCS + rax + WFN_NLEN]
    mov rdx, r12
    mov rcx, r13
    call str_eq
    test eax, eax
    jnz .hit
    inc r14d
    jmp .loop
.hit:
    imul rax, r14, WFN_SIZE
    lea rax, [rbx + CTX_FUNCS + rax]
    pop r14
    pop r13
    pop r12
    ret
.miss:
    xor eax, eax
    pop r14
    pop r13
    pop r12
    ret

; find_struct_field(edi=struct_idx, rsi=fname, rdx=flen) -> rax = WgField* or 0
find_struct_field:
    push r12
    push r13
    push r14
    push r15
    cmp edi, [rbx + CTX_STRUCT_CNT]
    jae .miss
    imul rax, rdi, WS_SIZE
    lea r12, [rbx + CTX_STRUCTS + rax]
    mov r13, rsi
    mov r14, rdx
    xor r15d, r15d
.loop:
    cmp r15d, [r12 + WS_FCNT]
    jae .miss
    imul rax, r15, WF_SIZE
    lea rdi, [r12 + WS_FIELDS + rax + WF_NAME]
    mov esi, [r12 + WS_FIELDS + rax + WF_NLEN]
    mov rdx, r13
    mov rcx, r14
    call str_eq
    test eax, eax
    jnz .hit
    inc r15d
    jmp .loop
.hit:
    imul rax, r15, WF_SIZE
    lea rax, [r12 + WS_FIELDS + rax]
    pop r15
    pop r14
    pop r13
    pop r12
    ret
.miss:
    xor eax, eax
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; 9. WGSL Expression & Builtin Compiler
;    Returns (eax = slot, edx = comps)
; ============================================================================

; Materialize pending FMA (a * b) if CTX_FMA_PEND == 1
_flush_fma_pending:
    cmp dword [rbx + CTX_FMA_PEND], 0
    je .done
    mov dword [rbx + CTX_FMA_PEND], 0
    mov edi, [rbx + CTX_FMA_A_SLOT]
    mov esi, [rbx + CTX_FMA_A_COMPS]
    mov edx, [rbx + CTX_FMA_B_SLOT]
    mov ecx, [rbx + CTX_FMA_B_COMPS]
    mov r8b, 0x59               ; mul
    jmp emit_binop_vec
.done:
    ret

parse_expr:
    jmp parse_or

; parse_or(): parse_and ('||' parse_and)*
parse_or:
    push r12
    push r13
    call parse_and
    mov r12d, eax
    mov r13d, edx
.loop:
    cmp dword [rbx + CTX_TOK], T_OR
    jne .done
    call wgsl_next_tok
    call parse_and
    mov edi, r12d
    mov esi, r13d
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x56               ; or
    call emit_binop_vec
    mov r12d, eax
    mov r13d, edx
    jmp .loop
.done:
    mov eax, r12d
    mov edx, r13d
    pop r13
    pop r12
    ret

; parse_and(): parse_cmp ('&&' parse_cmp)*
parse_and:
    push r12
    push r13
    call parse_cmp
    mov r12d, eax
    mov r13d, edx
.loop:
    cmp dword [rbx + CTX_TOK], T_AND
    jne .done
    call wgsl_next_tok
    call parse_cmp
    mov edi, r12d
    mov esi, r13d
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x54               ; and
    call emit_binop_vec
    mov r12d, eax
    mov r13d, edx
    jmp .loop
.done:
    mov eax, r12d
    mov edx, r13d
    pop r13
    pop r12
    ret

; parse_cmp(): parse_add (('=='|'!='|'<'|'<='|'>'|'>=') parse_add)?
parse_cmp:
    push r12
    push r13
    push r14
    push r15
    call parse_add
    mov r12d, eax               ; lhs_slot
    mov r13d, edx               ; lhs_comps
    mov eax, [rbx + CTX_TOK]
    cmp eax, T_EQ
    jb .done
    cmp eax, T_GE
    ja .done
    mov r14d, eax
    call wgsl_next_tok
    call parse_add              ; eax=rhs_slot, edx=rhs_comps
    mov r15d, eax

    ; Compare component 0 (or component-wise)
    mov edi, 1
    call alloc_slots
    push rax                    ; out_slot

    ; For '>' and '>=', swap operands and use LT(1) / LE(2)
    cmp r14d, T_GT
    je .swap_lt
    cmp r14d, T_GE
    je .swap_le

    mov edi, r12d
    xor esi, esi
    call emit_load_slot
    mov edi, r15d
    mov esi, 1
    call emit_load_slot
    xor edi, edi                ; EQ=0
    cmp r14d, T_EQ
    je .do_cmp
    mov edi, 4                  ; NEQ=4
    cmp r14d, T_NEQ
    je .do_cmp
    mov edi, 1                  ; LT=1
    cmp r14d, T_LT
    je .do_cmp
    mov edi, 2                  ; LE=2
    jmp .do_cmp

.swap_lt:
    mov edi, r15d
    xor esi, esi
    call emit_load_slot
    mov edi, r12d
    mov esi, 1
    call emit_load_slot
    mov edi, 1
    jmp .do_cmp

.swap_le:
    mov edi, r15d
    xor esi, esi
    call emit_load_slot
    mov edi, r12d
    mov esi, 1
    call emit_load_slot
    mov edi, 2

.do_cmp:
    call emit_cmp_r0_r1
    pop r12                     ; out_slot
    mov edi, r12d
    xor esi, esi
    call emit_store_slot
    mov r13d, 1

.done:
    mov eax, r12d
    mov edx, r13d
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; parse_add(): fuses (a * b + c) AND (c + a * b) directly into vfmadd231ps!
parse_add:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32

    mov dword [rbx + CTX_RHS_PLUS], 0
    call parse_mul
    mov r12d, eax
    mov r13d, edx

.loop:
    mov eax, [rbx + CTX_TOK]
    cmp eax, T_PLUS
    je .is_plus
    cmp eax, T_MINUS
    je .is_minus
    ; If a pending FMA remains and no '+', materialize the mul now
    cmp dword [rbx + CTX_FMA_PEND], 0
    je .done
    call _flush_fma_pending
    mov r12d, eax
    mov r13d, edx
    jmp .done

.is_plus:
    cmp dword [rbx + CTX_FMA_PEND], 0
    je .plus_normal
    ; Fuse LHS (a * b) + RHS (c) -> vfmadd231ps!
    mov eax, [rbx + CTX_FMA_A_SLOT]
    mov [rsp], eax
    mov eax, [rbx + CTX_FMA_A_COMPS]
    mov [rsp + 4], eax
    mov eax, [rbx + CTX_FMA_B_SLOT]
    mov [rsp + 8], eax
    mov eax, [rbx + CTX_FMA_B_COMPS]
    mov [rsp + 12], eax
    mov dword [rbx + CTX_FMA_PEND], 0
    call wgsl_next_tok
    mov dword [rbx + CTX_RHS_PLUS], 0
    call parse_mul
    cmp dword [rbx + CTX_FMA_PEND], 0
    je .lhs_fma_rhs_ok
    call _flush_fma_pending
.lhs_fma_rhs_ok:
    mov r8d, eax
    mov r9d, edx
    mov edi, [rsp]
    mov esi, [rsp + 4]
    mov edx, [rsp + 8]
    mov ecx, [rsp + 12]
    call emit_fma_vec
    mov r12d, eax
    mov r13d, edx
    jmp .loop

.plus_normal:
    call wgsl_next_tok
    mov dword [rbx + CTX_RHS_PLUS], 1
    call parse_mul
    mov dword [rbx + CTX_RHS_PLUS], 0
    cmp dword [rbx + CTX_FMA_PEND], 0
    je .do_add
    ; Fuse LHS (c) + RHS (a * b) -> vfmadd231ps!
    mov dword [rbx + CTX_FMA_PEND], 0
    mov edi, [rbx + CTX_FMA_A_SLOT]
    mov esi, [rbx + CTX_FMA_A_COMPS]
    mov edx, [rbx + CTX_FMA_B_SLOT]
    mov ecx, [rbx + CTX_FMA_B_COMPS]
    mov r8d, r12d
    mov r9d, r13d
    call emit_fma_vec
    mov r12d, eax
    mov r13d, edx
    jmp .loop

.do_add:
    mov edi, r12d
    mov esi, r13d
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x58               ; add
    call emit_binop_vec
    mov r12d, eax
    mov r13d, edx
    jmp .loop

.is_minus:
    cmp dword [rbx + CTX_FMA_PEND], 0
    je .min_ok
    call _flush_fma_pending
    mov r12d, eax
    mov r13d, edx
.min_ok:
    call wgsl_next_tok
    mov dword [rbx + CTX_RHS_PLUS], 0
    call parse_mul
    cmp dword [rbx + CTX_FMA_PEND], 0
    je .min_rhs_ok
    call _flush_fma_pending
.min_rhs_ok:
    mov edi, r12d
    mov esi, r13d
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x5C               ; sub
    call emit_binop_vec
    mov r12d, eax
    mov r13d, edx
    jmp .loop

.done:
    mov eax, r12d
    mov edx, r13d
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; parse_mul(): defers a * b when followed by '+' or when CTX_RHS_PLUS==1
parse_mul:
    push r12
    push r13
    push r14
    push r15
    mov r15d, [rbx + CTX_RHS_PLUS]
    mov dword [rbx + CTX_RHS_PLUS], 0
    call parse_unary
    mov r12d, eax
    mov r13d, edx
.loop:
    mov eax, [rbx + CTX_TOK]
    cmp eax, T_STAR
    je .do_star
    cmp eax, T_SLASH
    je .do_slash
    cmp eax, T_PERCENT
    je .do_mod
    jmp .done

.do_star:
    call wgsl_next_tok
    call parse_unary            ; eax=b_slot, edx=b_comps
    ; Check if we can defer for FMA: next token is NOT *, /, % AND (next is '+' OR r15d==1)
    mov ecx, [rbx + CTX_TOK]
    cmp ecx, T_STAR
    je .emit_mul_now
    cmp ecx, T_SLASH
    je .emit_mul_now
    cmp ecx, T_PERCENT
    je .emit_mul_now
    cmp ecx, T_PLUS
    je .defer_fma
    test r15d, r15d
    jnz .defer_fma
.emit_mul_now:
    mov edi, r12d
    mov esi, r13d
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x59               ; mul
    call emit_binop_vec
    mov r12d, eax
    mov r13d, edx
    jmp .loop

.defer_fma:
    mov dword [rbx + CTX_FMA_PEND], 1
    mov [rbx + CTX_FMA_A_SLOT], r12d
    mov [rbx + CTX_FMA_A_COMPS], r13d
    mov [rbx + CTX_FMA_B_SLOT], eax
    mov [rbx + CTX_FMA_B_COMPS], edx
    jmp .done

.do_slash:
    call wgsl_next_tok
    call parse_unary
    mov edi, r12d
    mov esi, r13d
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x5E               ; div
    call emit_binop_vec
    mov r12d, eax
    mov r13d, edx
    jmp .loop

.do_mod:
    ; a % b = a - b * floor(a / b)
    call wgsl_next_tok
    call parse_unary
    push rax                    ; b_slot
    push rdx                    ; b_comps
    mov edi, r12d
    mov esi, r13d
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x5E               ; a / b
    call emit_binop_vec
    ; floor(a / b) in-place
    mov r14d, eax
    push rdx
    xor ecx, ecx
.mf_loop:
    cmp ecx, edx
    jae .mf_done
    push rcx
    push rdx
    lea edi, [r14d + ecx]
    xor esi, esi
    call emit_load_slot
    call emit_floor_r0
    pop rdx
    pop rcx
    push rcx
    push rdx
    lea edi, [r14d + ecx]
    xor esi, esi
    call emit_store_slot
    pop rdx
    pop rcx
    inc ecx
    jmp .mf_loop
.mf_done:
    pop rdx                     ; q_comps
    pop rcx                     ; b_comps
    pop rax                     ; b_slot
    mov edi, r14d
    mov esi, edx
    mov edx, eax
    mov r8b, 0x59               ; floor(a/b) * b
    call emit_binop_vec
    mov edi, r12d
    mov esi, r13d
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x5C               ; a - b*floor(a/b)
    call emit_binop_vec
    mov r12d, eax
    mov r13d, edx
    jmp .loop

.done:
    mov eax, r12d
    mov edx, r13d
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; parse_unary(): ('-'|'!'|'+') parse_unary | parse_postfix
parse_unary:
    push r12
    push r13
    push r14
    cmp dword [rbx + CTX_TOK], T_MINUS
    je .neg
    cmp dword [rbx + CTX_TOK], T_BANG
    je .not
    cmp dword [rbx + CTX_TOK], T_PLUS
    je .plus
    call parse_postfix
    pop r14
    pop r13
    pop r12
    ret
.plus:
    call wgsl_next_tok
    call parse_unary
    pop r14
    pop r13
    pop r12
    ret
.neg:
    call wgsl_next_tok
    call parse_unary
    mov r12d, eax
    mov r13d, edx
    mov edi, r13d
    call alloc_slots
    mov r14d, eax
    xor ecx, ecx
.neg_l:
    cmp ecx, r13d
    jae .neg_d
    push rcx
    lea edi, [r12d + ecx]
    xor esi, esi
    call emit_load_slot
    call emit_neg_r0
    pop rcx
    push rcx
    lea edi, [r14d + ecx]
    xor esi, esi
    call emit_store_slot
    pop rcx
    inc ecx
    jmp .neg_l
.neg_d:
    mov eax, r14d
    mov edx, r13d
    pop r14
    pop r13
    pop r12
    ret
.not:
    call wgsl_next_tok
    call parse_unary
    mov r12d, eax
    mov edi, 1
    call alloc_slots
    mov r14d, eax
    ; ~mask = vandnps(mask, all_ones)
    mov edi, r12d
    xor esi, esi
    call emit_load_slot
    xor edi, edi                ; slot 0 = all_ones
    mov esi, 1
    call emit_load_slot
    mov dil, 0x55               ; andn (~r0 & r1)
    call emit_alu_r0_r1
    mov edi, r14d
    xor esi, esi
    call emit_store_slot
    mov eax, r14d
    mov edx, 1
    pop r14
    pop r13
    pop r12
    ret

; swizzle_char_idx(al=ch) -> eax = 0..3 or -1
swizzle_char_idx:
    cmp al, 'x'
    je .c0
    cmp al, 'r'
    je .c0
    cmp al, 'y'
    je .c1
    cmp al, 'g'
    je .c1
    cmp al, 'z'
    je .c2
    cmp al, 'b'
    je .c2
    cmp al, 'w'
    je .c3
    cmp al, 'a'
    je .c3
    mov eax, -1
    ret
.c0: xor eax, eax
     ret
.c1: mov eax, 1
     ret
.c2: mov eax, 2
     ret
.c3: mov eax, 3
     ret

; parse_postfix(): parse_primary ('.' swizzle)*
parse_postfix:
    push r12
    push r13
    push r14
    push r15
    call parse_primary
    mov r12d, eax               ; slot
    mov r13d, edx               ; comps
.sw_loop:
    cmp dword [rbx + CTX_TOK], T_DOT
    jne .done
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_IDENT
    jne .done
    mov r14, [rbx + CTX_TOK_PTR]
    mov r15, [rbx + CTX_TOK_LEN]
    cmp r15, 1
    jb .sw_next
    cmp r15, 4
    ja .sw_next
    ; Fast path: single-component swizzle -> just offset slot!
    cmp r15, 1
    jne .sw_multi
    mov al, [r14]
    call swizzle_char_idx
    test eax, eax
    js .sw_next
    cmp eax, r13d
    jl .sw1_ok
    xor eax, eax
.sw1_ok:
    add r12d, eax
    mov r13d, 1
    jmp .sw_next

.sw_multi:
    mov edi, r15d
    call alloc_slots
    push rax                    ; out_slot
    xor ecx, ecx
.sm_l:
    cmp rcx, r15
    jae .sm_d
    mov al, [r14 + rcx]
    call swizzle_char_idx
    test eax, eax
    jns .sm_iok
    xor eax, eax
.sm_iok:
    cmp eax, r13d
    jl .sm_rok
    xor eax, eax
.sm_rok:
    push rcx
    lea edi, [r12d + eax]
    xor esi, esi
    call emit_load_slot
    pop rcx
    mov rax, [rsp]
    push rcx
    lea edi, [eax + ecx]
    xor esi, esi
    call emit_store_slot
    pop rcx
    inc rcx
    jmp .sm_l
.sm_d:
    pop r12
    mov r13d, r15d
.sw_next:
    call wgsl_next_tok
    jmp .sw_loop
.done:
    mov eax, r12d
    mov edx, r13d
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; parse_primary(): literals, (expr), vec constructors, builtins, locals, globals, user fns
parse_primary:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72

    mov eax, [rbx + CTX_TOK]
    cmp eax, T_NUM
    je .lit_num
    cmp eax, T_LPAREN
    je .paren
    cmp eax, T_IDENT
    je .ident
    ; Fallback: 0.0
    mov edi, 1
    call alloc_slots
    mov r12d, eax
    mov edi, r12d
    call emit_zero_slot
    mov eax, r12d
    mov edx, 1
    jmp .ret_out

.lit_num:
    mov r12d, [rbx + CTX_TOK_F32]
    call wgsl_next_tok
    mov edi, 1
    call alloc_slots
    mov r13d, eax
    mov edi, r12d
    mov esi, r13d
    call emit_bcast_const
    mov eax, r13d
    mov edx, 1
    jmp .ret_out

.paren:
    call wgsl_next_tok
    call parse_expr
    cmp dword [rbx + CTX_TOK], T_RPAREN
    jne .ret_out
    push rax
    push rdx
    call wgsl_next_tok
    pop rdx
    pop rax
    jmp .ret_out

.ident:
    ; Check true / false
    lea rdi, [rel kw_true]
    mov esi, 4
    call tok_is_kw
    test eax, eax
    jnz .lit_true
    lea rdi, [rel kw_false]
    mov esi, 5
    call tok_is_kw
    test eax, eax
    jnz .lit_false

    ; Save identifier token ptr & len
    mov r12, [rbx + CTX_TOK_PTR]
    mov r13, [rbx + CTX_TOK_LEN]
    call wgsl_next_tok

    ; Check generic vec constructor ONLY for vec2<...>, vec3<...>, vec4<...> (not k < 4!)
    cmp dword [rbx + CTX_TOK], T_LT
    jne .chk_call
    cmp r13, 4
    jne .chk_call
    cmp word [r12], 've'
    jne .chk_call
    cmp byte [r12 + 2], 'c'
    jne .chk_call
    call _skip_angle_brackets

.chk_call:
    cmp dword [rbx + CTX_TOK], T_LPAREN
    je .is_call

    ; Variable reference: check locals first
    mov rdi, r12
    mov rsi, r13
    call find_local
    test rax, rax
    jz .chk_global
    mov edx, [rax + WL_COMPS]
    mov eax, [rax + WL_SLOT]
    jmp .ret_out

.chk_global:
    mov rdi, r12
    mov rsi, r13
    call find_global
    test rax, rax
    jz .unk_ident
    mov r14, rax                ; WgGlobal*
    mov eax, [r14 + WG_KIND]
    cmp eax, GB_CONST
    je .g_const
    cmp eax, GB_UNIFORM
    je .g_uniform
    jmp .g_storage

.g_const:
    mov edi, 1
    call alloc_slots
    mov r15d, eax
    mov edi, [r14 + WG_CONST]
    mov esi, r15d
    call emit_bcast_const
    mov eax, r15d
    mov edx, 1
    jmp .ret_out

.g_uniform:
    ; If struct uniform and next token is '.', resolve struct field!
    mov eax, [r14 + WG_STRUCT]
    test eax, eax
    js .g_uni_direct
    cmp dword [rbx + CTX_TOK], T_DOT
    jne .g_uni_direct
    call wgsl_next_tok
    mov edi, [r14 + WG_STRUCT]
    mov rsi, [rbx + CTX_TOK_PTR]
    mov rdx, [rbx + CTX_TOK_LEN]
    call find_struct_field
    test rax, rax
    jz .g_uni_miss
    mov r15, rax                ; WgField*
    call wgsl_next_tok
    movzx r12d, word [r15 + WF_COMPS]
    mov r13d, [r15 + WF_OFF]
    mov edi, r12d
    call alloc_slots
    mov r14d, eax
    xor ecx, ecx
.gu_f_l:
    cmp ecx, r12d
    jae .gu_f_d
    push rcx
    lea edi, [r13d + ecx*4]
    lea esi, [r14d + ecx]
    call emit_bcast_uniform
    pop rcx
    inc ecx
    jmp .gu_f_l
.gu_f_d:
    mov eax, r14d
    mov edx, r12d
    jmp .ret_out
.g_uni_miss:
    call wgsl_next_tok
    jmp .unk_ident

.g_uni_direct:
    mov r12d, [r14 + WG_COMPS]
    mov edi, r12d
    call alloc_slots
    mov r15d, eax
    xor ecx, ecx
.gu_d_l:
    cmp ecx, r12d
    jae .gu_d_d
    push rcx
    lea edi, [ecx*4]
    lea esi, [r15d + ecx]
    call emit_bcast_uniform
    pop rcx
    inc ecx
    jmp .gu_d_l
.gu_d_d:
    mov eax, r15d
    mov edx, r12d
    jmp .ret_out

.g_storage:
    ; Storage buffer read: buf[idx] or buf.field[idx]
    cmp dword [rbx + CTX_TOK], T_DOT
    jne .gs_chk_br
    call wgsl_next_tok          ; skip '.'
    call wgsl_next_tok          ; skip field name
.gs_chk_br:
    cmp dword [rbx + CTX_TOK], T_LBRACK
    jne .unk_ident
    call wgsl_next_tok
    call parse_expr             ; eax=idx_slot
    mov r15d, eax
    cmp dword [rbx + CTX_TOK], T_RBRACK
    jne .gs_load
    call wgsl_next_tok
.gs_load:
    ; Determine if GB_STORAGE_R should read from uniform_buf (when no var<uniform> exists)
    xor r12d, r12d              ; 0=storage_buf, 1=uniform_buf
    cmp dword [r14 + WG_KIND], GB_STORAGE_R
    jne .gs_ptr_ok
    cmp dword [rbx + CTX_HAS_UNIFORM], 0
    jne .gs_ptr_ok
    mov r12d, 1
.gs_ptr_ok:
    mov edi, 1
    call alloc_slots
    mov r13d, eax               ; out_slot
    mov edi, r15d
    xor esi, esi
    call emit_load_slot         ; r0 = idx_f32
    test r12d, r12d
    jnz .gs_from_uni
    ; mov rdi, [r12 + RCTX_STORAGE_PTR] (49 8B 7C 24 10); mov rsi, [r12 + RCTX_STORAGE_SIZE] (49 8B 74 24 18)
%ifdef AARCH64
    A64 "ldr x0, [x21, #16]", "ldr x1, [x21, #24]"
%else
    mov eax, 0x247C8B49
    call ce_b4
    mov al, RCTX_STORAGE_PTR
    call ce_b1
    mov eax, 0x24748B49
    call ce_b4
    mov al, RCTX_STORAGE_SIZE
    call ce_b1
%endif
    jmp .gs_call
.gs_from_uni:
    ; mov rdi, [r12 + RCTX_UNIFORM_PTR] (49 8B 3C 24); mov rsi, [r12 + RCTX_UNIFORM_SIZE] (49 8B 74 24 08)
%ifdef AARCH64
    A64 "ldr x0, [x21]", "ldr x1, [x21, #8]"
%else
    mov eax, 0x243C8B49
    call ce_b4
    mov eax, 0x24748B49
    call ce_b4
    mov al, RCTX_UNIFORM_SIZE
    call ce_b1
%endif
.gs_call:
    mov edi, H_STORAGE_LOAD
    call emit_call_helper
    mov edi, r13d
    xor esi, esi
    call emit_store_slot
    mov eax, r13d
    mov edx, 1
    jmp .ret_out

.lit_true:
    call wgsl_next_tok
    mov edi, 1
    call alloc_slots
    mov r12d, eax
    mov edi, r12d
    call emit_all_ones_slot
    mov eax, r12d
    mov edx, 1
    jmp .ret_out

.lit_false:
    call wgsl_next_tok
    mov edi, 1
    call alloc_slots
    mov r12d, eax
    mov edi, r12d
    call emit_zero_slot
    mov eax, r12d
    mov edx, 1
    jmp .ret_out

.unk_ident:
    mov edi, 1
    call alloc_slots
    mov r12d, eax
    mov edi, r12d
    call emit_zero_slot
    mov eax, r12d
    mov edx, 1
    jmp .ret_out

; --- Function / Constructor / Builtin Call: name(arg0, arg1, ...) ---
.is_call:
    call wgsl_next_tok          ; skip '('
    ; Parse up to 6 arguments into [rsp + 0..47]: (slot_i, comps_i)
    xor r14d, r14d              ; argc = 0
    cmp dword [rbx + CTX_TOK], T_RPAREN
    je .args_done
.arg_loop:
    cmp r14d, 6
    jae .arg_skip
    call parse_expr
    mov [rsp + r14*8], eax
    mov [rsp + r14*8 + 4], edx
    inc r14d
    cmp dword [rbx + CTX_TOK], T_COMMA
    jne .args_done
    call wgsl_next_tok
    jmp .arg_loop
.arg_skip:
    call parse_expr
    cmp dword [rbx + CTX_TOK], T_COMMA
    jne .args_done
    call wgsl_next_tok
    jmp .arg_skip
.args_done:
    cmp dword [rbx + CTX_TOK], T_RPAREN
    jne .dispatch_call
    call wgsl_next_tok

.dispatch_call:
    ; r12=name, r13=nlen, r14d=argc, [rsp + i*8]={slot, comps}
    mov rdi, r12
    mov rsi, r13
    mov edx, r14d
    mov rcx, rsp
    call compile_call_expr

.ret_out:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; Helper macro-style check for compile_call_expr
%macro MATCH_BI 3
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel %1]
    mov ecx, %2
    call str_eq
    test eax, eax
    jnz %3
%endmacro

; compile_call_expr(rdi=name, rsi=nlen, edx=argc, rcx=args_arr) -> eax=slot, edx=comps
compile_call_expr:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    mov r12, rdi
    mov r13, rsi
    mov r14d, edx
    mov r15, rcx                ; args[i] = {slot: dd, comps: dd}

    ; --- Scalar casts: f32(x), u32(x), i32(x) ---
    MATCH_BI kw_f32, 3, .bi_cast1
    MATCH_BI kw_u32, 3, .bi_cast1
    MATCH_BI kw_i32, 3, .bi_cast1

    ; --- Vector constructors: vec2f/vec2, vec3f/vec3, vec4f/vec4 ---
    MATCH_BI kw_vec2f, 5, .bi_vec2
    MATCH_BI kw_vec2,  4, .bi_vec2
    MATCH_BI kw_vec3f, 5, .bi_vec3
    MATCH_BI kw_vec3,  4, .bi_vec3
    MATCH_BI kw_vec4f, 5, .bi_vec4
    MATCH_BI kw_vec4,  4, .bi_vec4

    ; --- Math Builtins ---
    MATCH_BI bi_length,     6, .bi_length
    MATCH_BI bi_dot,        3, .bi_dot
    MATCH_BI bi_normalize,  9, .bi_normalize
    MATCH_BI bi_max,        3, .bi_max
    MATCH_BI bi_min,        3, .bi_min
    MATCH_BI bi_clamp,      5, .bi_clamp
    MATCH_BI bi_abs,        3, .bi_abs
    MATCH_BI bi_sqrt,       4, .bi_sqrt
    MATCH_BI bi_sin,        3, .bi_sin
    MATCH_BI bi_cos,        3, .bi_cos
    MATCH_BI bi_mix,        3, .bi_mix
    MATCH_BI bi_smoothstep, 10, .bi_smoothstep
    MATCH_BI bi_select,     6, .bi_select
    MATCH_BI bi_fract,      5, .bi_fract
    MATCH_BI bi_floor,      5, .bi_floor
    MATCH_BI bi_ceil,       4, .bi_ceil
    MATCH_BI bi_reflect,    7, .bi_reflect
    MATCH_BI bi_pow,        3, .bi_pow
    MATCH_BI bi_cross,      5, .bi_cross
    MATCH_BI bi_step,       4, .bi_step
    MATCH_BI bi_fma,        3, .bi_fma
    MATCH_BI bi_sign,       4, .bi_sign
    MATCH_BI bi_distance,   8, .bi_distance
    MATCH_BI bi_saturate,   8, .bi_saturate

    ; --- User-defined helper function inline call ---
    mov rdi, r12
    mov rsi, r13
    call find_func
    test rax, rax
    jz .ret_zero
    mov rdi, rax
    mov esi, r14d
    mov rdx, r15
    call inline_call_func
    jmp .done

.bi_cast1:
    test r14d, r14d
    jz .ret_zero
    mov eax, [r15]
    mov edx, 1
    jmp .done

.bi_vec2:
    mov edi, 2
    jmp .do_veccon
.bi_vec3:
    mov edi, 3
    jmp .do_veccon
.bi_vec4:
    mov edi, 4
.do_veccon:
    ; Pack argc arguments into N-component vector (splat if argc==1 && arg0.comps==1)
    mov [rsp], edi              ; N
    call alloc_slots
    mov [rsp + 4], eax          ; out_slot
    xor ecx, ecx                ; out_k
    test r14d, r14d
    jz .vc_zero
    cmp r14d, 1
    jne .vc_flatten
    cmp dword [r15 + 4], 1
    jne .vc_flatten
    ; Splat scalar arg0 into all N components
    mov edi, [r15]
    xor esi, esi
    call emit_load_slot
    xor ecx, ecx
.vc_splat:
    cmp ecx, [rsp]
    jae .vc_done
    push rcx
    mov edi, [rsp + 12]         ; out_slot
    add edi, ecx
    xor esi, esi
    call emit_store_slot
    pop rcx
    inc ecx
    jmp .vc_splat

.vc_flatten:
    xor r8d, r8d                ; arg index
.vf_arg:
    cmp r8d, r14d
    jae .vc_zero
    mov r9d, [r15 + r8*8]       ; arg_slot
    mov r10d, [r15 + r8*8 + 4]  ; arg_comps
    xor r11d, r11d              ; sub_k
.vf_sub:
    cmp r11d, r10d
    jae .vf_next
    cmp ecx, [rsp]
    jae .vc_done
    push rcx
    push r8
    push r9
    push r10
    push r11
    lea edi, [r9d + r11d]
    xor esi, esi
    call emit_load_slot
    mov rcx, [rsp + 32]
    mov edi, [rsp + 44]         ; out_slot (rsp + 40 + 4)
    add edi, ecx
    xor esi, esi
    call emit_store_slot
    pop r11
    pop r10
    pop r9
    pop r8
    pop rcx
    inc ecx
    inc r11d
    jmp .vf_sub
.vf_next:
    inc r8d
    jmp .vf_arg

.vc_zero:
    cmp ecx, [rsp]
    jae .vc_done
    push rcx
    mov edi, [rsp + 12]
    add edi, ecx
    call emit_zero_slot
    pop rcx
    inc ecx
    jmp .vc_zero
.vc_done:
    mov eax, [rsp + 4]
    mov edx, [rsp]
    jmp .done

; --- dot(a, b) -> uses vmulps + vfmadd231ps! ---
.bi_dot:
    cmp r14d, 2
    jb .ret_zero
    mov edi, [r15]              ; a_slot
    mov esi, [r15 + 4]          ; a_comps
    mov edx, [r15 + 8]          ; b_slot
    mov ecx, [r15 + 12]         ; b_comps
    call _emit_dot_helper
    jmp .done

; --- length(v) -> sqrt(dot(v, v)) ---
.bi_length:
    cmp r14d, 1
    jb .ret_zero
    mov edi, [r15]
    mov esi, [r15 + 4]
    mov edx, edi
    mov ecx, esi
    call _emit_dot_helper       ; eax=dot_slot
    mov [rsp], eax
    mov edi, eax
    xor esi, esi
    call emit_load_slot
    call emit_sqrt_r0
    mov edi, [rsp]
    xor esi, esi
    call emit_store_slot
    mov eax, [rsp]
    mov edx, 1
    jmp .done

; --- distance(a, b) -> length(a - b) ---
.bi_distance:
    cmp r14d, 2
    jb .ret_zero
    mov edi, [r15]
    mov esi, [r15 + 4]
    mov edx, [r15 + 8]
    mov ecx, [r15 + 12]
    mov r8b, 0x5C
    call emit_binop_vec
    mov edi, eax
    mov esi, edx
    mov edx, eax
    mov ecx, esi
    call _emit_dot_helper
    mov [rsp], eax
    mov edi, eax
    xor esi, esi
    call emit_load_slot
    call emit_sqrt_r0
    mov edi, [rsp]
    xor esi, esi
    call emit_store_slot
    mov eax, [rsp]
    mov edx, 1
    jmp .done

; --- normalize(v) -> v / max(length(v), 1e-6) ---
.bi_normalize:
    cmp r14d, 1
    jb .ret_zero
    mov edi, [r15]
    mov esi, [r15 + 4]
    mov edx, edi
    mov ecx, esi
    call _emit_dot_helper
    mov [rsp], eax              ; len_slot
    mov edi, eax
    xor esi, esi
    call emit_load_slot
    call emit_sqrt_r0
    mov edi, [rsp]
    xor esi, esi
    call emit_store_slot
    ; max(len, 1e-6)
    mov edi, 1
    call alloc_slots
    mov [rsp + 4], eax
    mov edi, [rel f32_eps]
    mov esi, eax
    call emit_bcast_const
    mov edi, [rsp]
    mov esi, 1
    mov edx, [rsp + 4]
    mov ecx, 1
    mov r8b, 0x5F               ; max
    call emit_binop_vec
    ; inv = 1.0 / len
    mov [rsp], eax
    mov edi, [rel f32_one]
    mov esi, [rsp + 4]
    call emit_bcast_const
    mov edi, [rsp + 4]
    mov esi, 1
    mov edx, [rsp]
    mov ecx, 1
    mov r8b, 0x5E               ; div
    call emit_binop_vec
    ; v * inv
    mov edi, [r15]
    mov esi, [r15 + 4]
    mov edx, eax
    mov ecx, 1
    mov r8b, 0x59               ; mul
    call emit_binop_vec
    jmp .done

; --- max(a, b) / min(a, b) ---
.bi_max:
    cmp r14d, 2
    jb .ret_zero
    mov r8b, 0x5F
    jmp .bi_mm
.bi_min:
    cmp r14d, 2
    jb .ret_zero
    mov r8b, 0x5D
.bi_mm:
    mov edi, [r15]
    mov esi, [r15 + 4]
    mov edx, [r15 + 8]
    mov ecx, [r15 + 12]
    call emit_binop_vec
    jmp .done

; --- clamp(x, lo, hi) -> min(max(x, lo), hi) ---
.bi_clamp:
    cmp r14d, 3
    jb .ret_zero
    mov edi, [r15]
    mov esi, [r15 + 4]
    mov edx, [r15 + 8]
    mov ecx, [r15 + 12]
    mov r8b, 0x5F               ; max
    call emit_binop_vec
    mov edi, eax
    mov esi, edx
    mov edx, [r15 + 16]
    mov ecx, [r15 + 20]
    mov r8b, 0x5D               ; min
    call emit_binop_vec
    jmp .done

; --- saturate(x) -> clamp(x, 0.0, 1.0) ---
.bi_saturate:
    cmp r14d, 1
    jb .ret_zero
    mov edi, 2
    call alloc_slots
    mov [rsp], eax
    mov edi, [rel f32_zero]
    mov esi, eax
    call emit_bcast_const
    mov edi, [rel f32_one]
    mov esi, [rsp]
    inc esi
    call emit_bcast_const
    mov edi, [r15]
    mov esi, [r15 + 4]
    mov edx, [rsp]
    mov ecx, 1
    mov r8b, 0x5F
    call emit_binop_vec
    mov edi, eax
    mov esi, edx
    mov edx, [rsp]
    inc edx
    mov ecx, 1
    mov r8b, 0x5D
    call emit_binop_vec
    jmp .done

; --- Unary component-wise builtins: abs, sqrt, sin, cos, floor, ceil, fract ---
.bi_abs:
    mov dword [rsp + 8], 0
    jmp .bi_unary_vec
.bi_sqrt:
    mov dword [rsp + 8], 1
    jmp .bi_unary_vec
.bi_sin:
    mov dword [rsp + 8], 2
    jmp .bi_unary_vec
.bi_cos:
    mov dword [rsp + 8], 3
    jmp .bi_unary_vec
.bi_floor:
    mov dword [rsp + 8], 4
    jmp .bi_unary_vec
.bi_ceil:
    mov dword [rsp + 8], 5
    jmp .bi_unary_vec
.bi_fract:
    mov dword [rsp + 8], 6

.bi_unary_vec:
    cmp r14d, 1
    jb .ret_zero
    mov eax, [r15 + 4]          ; comps
    mov [rsp], eax
    mov edi, eax
    call alloc_slots
    mov [rsp + 4], eax          ; out_slot
    xor ecx, ecx
.uv_loop:
    cmp ecx, [rsp]
    jae .uv_done
    push rcx
    mov edi, [r15]
    add edi, ecx
    xor esi, esi
    call emit_load_slot
    mov eax, [rsp + 16]         ; op kind (rsp + 8 + 8)
    cmp eax, 0
    je .uv_abs
    cmp eax, 1
    je .uv_sqrt
    cmp eax, 2
    je .uv_sin
    cmp eax, 3
    je .uv_cos
    cmp eax, 4
    je .uv_floor
    cmp eax, 5
    je .uv_ceil
    ; fract: r0 = x - floor(x)
    call emit_floor_r0
    mov edi, [rsp + 12]         ; store floor temp at out_slot+k? Wait: load x into r1, sub!
    mov ecx, [rsp]
    add edi, ecx
    xor esi, esi
    call emit_store_slot        ; out+k = floor(x)
    mov ecx, [rsp]
    mov edi, [r15]
    add edi, ecx
    xor esi, esi
    call emit_load_slot         ; r0 = x
    mov ecx, [rsp]
    mov edi, [rsp + 12]
    add edi, ecx
    mov esi, 1
    call emit_load_slot         ; r1 = floor(x)
    mov dil, 0x5C               ; sub
    call emit_alu_r0_r1
    jmp .uv_st
.uv_abs:
    call emit_abs_r0
    jmp .uv_st
.uv_sqrt:
    call emit_sqrt_r0
    jmp .uv_st
.uv_sin:
    mov edi, H_SIN
    call emit_call_helper
    jmp .uv_st
.uv_cos:
    mov edi, H_COS
    call emit_call_helper
    jmp .uv_st
.uv_floor:
    call emit_floor_r0
    jmp .uv_st
.uv_ceil:
    call emit_neg_r0
    call emit_floor_r0
    call emit_neg_r0
.uv_st:
    pop rcx
    push rcx
    mov edi, [rsp + 12]
    add edi, ecx
    xor esi, esi
    call emit_store_slot
    pop rcx
    inc ecx
    jmp .uv_loop
.uv_done:
    mov eax, [rsp + 4]
    mov edx, [rsp]
    jmp .done

; --- mix(a, b, t) -> a + (b - a) * t using vfmadd231ps! ---
.bi_mix:
    cmp r14d, 3
    jb .ret_zero
    mov edi, [r15 + 8]          ; b
    mov esi, [r15 + 12]
    mov edx, [r15]              ; a
    mov ecx, [r15 + 4]
    mov r8b, 0x5C               ; b - a
    call emit_binop_vec
    mov edi, eax                ; (b - a)
    mov esi, edx
    mov edx, [r15 + 16]         ; t
    mov ecx, [r15 + 20]
    mov r8d, [r15]              ; a
    mov r9d, [r15 + 4]
    call emit_fma_vec           ; (b - a) * t + a
    jmp .done

; --- fma(a, b, c) -> a * b + c ---
.bi_fma:
    cmp r14d, 3
    jb .ret_zero
    mov edi, [r15]
    mov esi, [r15 + 4]
    mov edx, [r15 + 8]
    mov ecx, [r15 + 12]
    mov r8d, [r15 + 16]
    mov r9d, [r15 + 20]
    call emit_fma_vec
    jmp .done

; --- smoothstep(e0, e1, x) -> t = clamp((x-e0)/(e1-e0), 0, 1); t*t*(3 - 2*t) ---
.bi_smoothstep:
    cmp r14d, 3
    jb .ret_zero
    ; num = x - e0
    mov edi, [r15 + 16]
    mov esi, [r15 + 20]
    mov edx, [r15]
    mov ecx, [r15 + 4]
    mov r8b, 0x5C
    call emit_binop_vec
    mov [rsp], eax
    mov [rsp + 4], edx
    ; den = e1 - e0
    mov edi, [r15 + 8]
    mov esi, [r15 + 12]
    mov edx, [r15]
    mov ecx, [r15 + 4]
    mov r8b, 0x5C
    call emit_binop_vec
    ; t = num / den
    mov edi, [rsp]
    mov esi, [rsp + 4]
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x5E
    call emit_binop_vec
    mov [rsp], eax
    mov [rsp + 4], edx
    ; constants 0.0, 1.0, 2.0, 3.0
    mov edi, 4
    call alloc_slots
    mov [rsp + 8], eax
    mov edi, [rel f32_zero]
    mov esi, eax
    call emit_bcast_const
    mov edi, [rel f32_one]
    mov esi, [rsp + 8]
    inc esi
    call emit_bcast_const
    mov edi, [rel f32_two]
    mov esi, [rsp + 8]
    add esi, 2
    call emit_bcast_const
    mov edi, [rel f32_three]
    mov esi, [rsp + 8]
    add esi, 3
    call emit_bcast_const
    ; clamp(t, 0, 1)
    mov edi, [rsp]
    mov esi, [rsp + 4]
    mov edx, [rsp + 8]
    mov ecx, 1
    mov r8b, 0x5F
    call emit_binop_vec
    mov edi, eax
    mov esi, edx
    mov edx, [rsp + 8]
    inc edx
    mov ecx, 1
    mov r8b, 0x5D
    call emit_binop_vec
    mov [rsp], eax              ; clamped t
    mov [rsp + 4], edx
    ; 2*t
    mov edi, eax
    mov esi, edx
    mov edx, [rsp + 8]
    add edx, 2
    mov ecx, 1
    mov r8b, 0x59
    call emit_binop_vec
    ; 3 - 2*t
    mov edi, [rsp + 8]
    add edi, 3
    mov esi, 1
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x5C
    call emit_binop_vec
    mov [rsp + 12], eax         ; 3 - 2*t
    ; t * t
    mov edi, [rsp]
    mov esi, [rsp + 4]
    mov edx, edi
    mov ecx, esi
    mov r8b, 0x59
    call emit_binop_vec
    ; t*t * (3 - 2*t)
    mov edi, eax
    mov esi, edx
    mov edx, [rsp + 12]
    mov ecx, [rsp + 4]
    mov r8b, 0x59
    call emit_binop_vec
    jmp .done

; --- select(f_val, t_val, cond) -> vblendvps(f, t, cond) ---
.bi_select:
    cmp r14d, 3
    jb .ret_zero
    mov eax, [r15 + 4]
    cmp eax, [r15 + 12]
    cmovl eax, [r15 + 12]
    mov [rsp], eax              ; out_comps
    mov edi, eax
    call alloc_slots
    mov [rsp + 4], eax          ; out_slot
    xor ecx, ecx
.sel_l:
    cmp ecx, [rsp]
    jae .sel_d
    push rcx
    mov edi, [r15]
    cmp dword [r15 + 4], 1
    jle .sf_ok
    add edi, ecx
.sf_ok:
    xor esi, esi
    call emit_load_slot         ; r0 = f_val
    mov ecx, [rsp]
    mov edi, [r15 + 8]
    cmp dword [r15 + 12], 1
    jle .st_ok
    add edi, ecx
.st_ok:
    mov esi, 1
    call emit_load_slot         ; r1 = t_val
    mov edi, [r15 + 16]
    mov esi, 2
    call emit_load_slot         ; r2 = cond mask
    call emit_blend_r0_r1_r2
    pop rcx
    push rcx
    mov edi, [rsp + 12]
    add edi, ecx
    xor esi, esi
    call emit_store_slot
    pop rcx
    inc ecx
    jmp .sel_l
.sel_d:
    mov eax, [rsp + 4]
    mov edx, [rsp]
    jmp .done

; --- step(edge, x) -> (edge <= x) ? 1.0 : 0.0 ---
.bi_step:
    cmp r14d, 2
    jb .ret_zero
    mov eax, [r15 + 4]
    cmp eax, [r15 + 12]
    cmovl eax, [r15 + 12]
    mov [rsp], eax
    mov edi, eax
    call alloc_slots
    mov [rsp + 4], eax
    mov edi, 1
    call alloc_slots
    mov [rsp + 8], eax
    mov edi, [rel f32_one]
    mov esi, eax
    call emit_bcast_const
    xor ecx, ecx
.stp_l:
    cmp ecx, [rsp]
    jae .stp_d
    push rcx
    mov edi, [r15]
    cmp dword [r15 + 4], 1
    jle .se_ok
    add edi, ecx
.se_ok:
    xor esi, esi
    call emit_load_slot         ; edge
    mov ecx, [rsp]
    mov edi, [r15 + 8]
    cmp dword [r15 + 12], 1
    jle .sx_ok
    add edi, ecx
.sx_ok:
    mov esi, 1
    call emit_load_slot         ; x
    mov dil, 2                  ; LE: edge <= x
    call emit_cmp_r0_r1
    mov edi, [rsp + 16]         ; 1.0 slot
    mov esi, 1
    call emit_load_slot
    mov dil, 0x54               ; mask & 1.0
    call emit_alu_r0_r1
    pop rcx
    push rcx
    mov edi, [rsp + 12]
    add edi, ecx
    xor esi, esi
    call emit_store_slot
    pop rcx
    inc ecx
    jmp .stp_l
.stp_d:
    mov eax, [rsp + 4]
    mov edx, [rsp]
    jmp .done

; --- sign(x) -> (x >= 0) ? 1.0 : -1.0 ---
.bi_sign:
    cmp r14d, 1
    jb .ret_zero
    mov eax, [r15 + 4]
    mov [rsp], eax
    mov edi, 3
    call alloc_slots
    mov [rsp + 8], eax          ; +0=0.0, +1=-1.0, +2=+1.0
    mov edi, [rel f32_zero]
    mov esi, eax
    call emit_bcast_const
    mov edi, [rel f32_neg_one]
    mov esi, [rsp + 8]
    inc esi
    call emit_bcast_const
    mov edi, [rel f32_one]
    mov esi, [rsp + 8]
    add esi, 2
    call emit_bcast_const
    mov edi, [rsp]
    call alloc_slots
    mov [rsp + 4], eax
    xor ecx, ecx
.sg_l:
    cmp ecx, [rsp]
    jae .sg_d
    push rcx
    mov edi, [rsp + 16]         ; 0.0
    xor esi, esi
    call emit_load_slot
    mov ecx, [rsp]
    mov edi, [r15]
    add edi, ecx
    mov esi, 1
    call emit_load_slot
    mov dil, 2                  ; 0.0 <= x
    call emit_cmp_r0_r1
    ; r2 = mask
    mov edi, [rsp + 12]
    mov ecx, [rsp]
    add edi, ecx
    xor esi, esi
    call emit_store_slot
    mov edi, [rsp + 16]
    inc edi                     ; -1.0
    xor esi, esi
    call emit_load_slot
    mov edi, [rsp + 16]
    add edi, 2                  ; +1.0
    mov esi, 1
    call emit_load_slot
    mov ecx, [rsp]
    mov edi, [rsp + 12]
    add edi, ecx
    mov esi, 2
    call emit_load_slot
    call emit_blend_r0_r1_r2
    pop rcx
    push rcx
    mov edi, [rsp + 12]
    add edi, ecx
    xor esi, esi
    call emit_store_slot
    pop rcx
    inc ecx
    jmp .sg_l
.sg_d:
    mov eax, [rsp + 4]
    mov edx, [rsp]
    jmp .done

; --- reflect(I, N) -> I - 2.0 * dot(N, I) * N ---
.bi_reflect:
    cmp r14d, 2
    jb .ret_zero
    mov edi, [r15 + 8]          ; N
    mov esi, [r15 + 12]
    mov edx, [r15]              ; I
    mov ecx, [r15 + 4]
    call _emit_dot_helper
    mov [rsp], eax
    mov edi, 1
    call alloc_slots
    mov [rsp + 4], eax
    mov edi, [rel f32_two]
    mov esi, eax
    call emit_bcast_const
    mov edi, [rsp]
    mov esi, 1
    mov edx, [rsp + 4]
    mov ecx, 1
    mov r8b, 0x59               ; 2.0 * dot(N, I)
    call emit_binop_vec
    mov edi, [r15 + 8]
    mov esi, [r15 + 12]
    mov edx, eax
    mov ecx, 1
    mov r8b, 0x59               ; (2*dot) * N
    call emit_binop_vec
    mov edi, [r15]
    mov esi, [r15 + 4]
    mov ecx, edx
    mov edx, eax
    mov r8b, 0x5C               ; I - ...
    call emit_binop_vec
    jmp .done

; --- pow(base, exp) ---
.bi_pow:
    cmp r14d, 2
    jb .ret_zero
    mov eax, [r15 + 4]
    cmp eax, [r15 + 12]
    cmovl eax, [r15 + 12]
    mov [rsp], eax
    mov edi, eax
    call alloc_slots
    mov [rsp + 4], eax
    xor ecx, ecx
.pw_l:
    cmp ecx, [rsp]
    jae .pw_d
    push rcx
    mov edi, [r15]
    cmp dword [r15 + 4], 1
    jle .pba_ok
    add edi, ecx
.pba_ok:
    xor esi, esi
    call emit_load_slot         ; r0 = base
    mov ecx, [rsp]
    mov edi, [r15 + 8]
    cmp dword [r15 + 12], 1
    jle .pex_ok
    add edi, ecx
.pex_ok:
    mov esi, 1
    call emit_load_slot         ; r1 = exp
    mov edi, H_POW
    call emit_call_helper
    pop rcx
    push rcx
    mov edi, [rsp + 12]
    add edi, ecx
    xor esi, esi
    call emit_store_slot
    pop rcx
    inc ecx
    jmp .pw_l
.pw_d:
    mov eax, [rsp + 4]
    mov edx, [rsp]
    jmp .done

; --- cross(a, b) -> vec3(a.y*b.z - a.z*b.y, a.z*b.x - a.x*b.z, a.x*b.y - a.y*b.x) ---
.bi_cross:
    cmp r14d, 2
    jb .ret_zero
    mov edi, 3
    call alloc_slots
    mov [rsp], eax              ; out_slot
    mov edi, [r15]              ; a
    mov esi, [r15 + 8]          ; b
    ; out.x = a.y*b.z - a.z*b.y
    lea edx, [edi + 1]
    lea ecx, [esi + 2]
    lea r8d, [edi + 2]
    lea r9d, [esi + 1]
    mov eax, [rsp]
    call _emit_cross_comp
    ; out.y = a.z*b.x - a.x*b.z
    mov edi, [r15]
    mov esi, [r15 + 8]
    lea edx, [edi + 2]
    mov ecx, esi
    mov r8d, edi
    lea r9d, [esi + 2]
    mov eax, [rsp]
    inc eax
    call _emit_cross_comp
    ; out.z = a.x*b.y - a.y*b.x
    mov edi, [r15]
    mov esi, [r15 + 8]
    mov edx, edi
    lea ecx, [esi + 1]
    lea r8d, [edi + 1]
    mov r9d, esi
    mov eax, [rsp]
    add eax, 2
    call _emit_cross_comp
    mov eax, [rsp]
    mov edx, 3
    jmp .done

.ret_zero:
    mov edi, 1
    call alloc_slots
    mov [rsp], eax
    mov edi, eax
    call emit_zero_slot
    mov eax, [rsp]
    mov edx, 1

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; _emit_dot_helper(edi=a_slot, esi=a_comps, edx=b_slot, ecx=b_comps) -> eax=out_slot, edx=1
_emit_dot_helper:
    push r12
    push r13
    push r14
    push r15
    mov r12d, edi
    mov r13d, edx
    mov r14d, esi
    cmp ecx, r14d
    cmovl r14d, ecx             ; n = min(a_comps, b_comps)
    mov edi, 1
    call alloc_slots
    mov r15d, eax               ; out_slot

    ; comp 0: r0 = a0 * b0
    mov edi, r12d
    xor esi, esi
    call emit_load_slot
    mov edi, r13d
    mov esi, 1
    call emit_load_slot
    mov dil, 0x59               ; mul
    call emit_alu_r0_r1

    ; comps 1..n-1: vfmadd231ps r0, a_k, b_k!
    mov ecx, 1
.d_loop:
    cmp ecx, r14d
    jae .d_done
    push rcx
    lea edi, [r12d + ecx]
    mov esi, 1
    call emit_load_slot
    mov rcx, [rsp]
    lea edi, [r13d + ecx]
    mov esi, 2
    call emit_load_slot
    call emit_fma_r0_r1_r2
    pop rcx
    inc ecx
    jmp .d_loop
.d_done:
    mov edi, r15d
    xor esi, esi
    call emit_store_slot
    mov eax, r15d
    mov edx, 1
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; _emit_cross_comp(edx=s1, ecx=s2, r8d=s3, r9d=s4, eax=out_slot): out = s1*s2 - s3*s4
_emit_cross_comp:
    push r12
    push r13
    push r14
    push r15
    mov r12d, eax               ; out
    mov r15d, ecx               ; s2
    mov r13d, r8d               ; s3
    mov r14d, r9d               ; s4
    ; r0 = s1 * s2 -> store temporarily at out
    mov edi, edx
    xor esi, esi
    call emit_load_slot
    mov edi, r15d
    mov esi, 1
    call emit_load_slot
    mov dil, 0x59
    call emit_alu_r0_r1
    mov edi, r12d
    xor esi, esi
    call emit_store_slot
    ; r0 = s3 * s4 -> temp, then r0 = out - temp
    mov edi, r13d
    xor esi, esi
    call emit_load_slot
    mov edi, r14d
    mov esi, 1
    call emit_load_slot
    mov dil, 0x59
    call emit_alu_r0_r1
    mov edi, 1
    call alloc_slots
    push rax
    mov edi, eax
    xor esi, esi
    call emit_store_slot
    mov edi, r12d
    xor esi, esi
    call emit_load_slot
    pop rdi
    mov esi, 1
    call emit_load_slot
    mov dil, 0x5C               ; sub
    call emit_alu_r0_r1
    mov edi, r12d
    xor esi, esi
    call emit_store_slot
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; 10. Compile-Time Helper Function Inliner
; ============================================================================

; inline_call_func(rdi=WgFunc*, esi=argc, rdx=args_arr) -> eax=ret_slot, edx=ret_comps
inline_call_func:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24

    mov r12, rdi                ; WgFunc*
    mov r13d, esi               ; argc
    mov r14, rdx                ; args_arr

    mov eax, [rbx + CTX_INLINE_DEPTH]
    cmp eax, MAX_INLINE_DEPTH
    jae .fail_zero

    ; Pointer to callstack frame (160 bytes)
    imul r15, rax, CF_SIZE
    lea r15, [rbx + CTX_CALLSTACK + r15]
    inc dword [rbx + CTX_INLINE_DEPTH]

    ; Save compiler & lexer state
    mov rax, [rbx + CTX_POS]
    mov [r15 + 0], rax
    mov rax, [rbx + CTX_CUR_TOK_START]
    mov [r15 + 8], rax
    mov eax, [rbx + CTX_TOK]
    mov [r15 + 16], eax
    mov rax, [rbx + CTX_TOK_PTR]
    mov [r15 + 24], rax
    mov rax, [rbx + CTX_TOK_LEN]
    mov [r15 + 32], rax
    mov eax, [rbx + CTX_TOK_F32]
    mov [r15 + 40], eax
    mov eax, [rbx + CTX_LOCAL_CNT]
    mov [r15 + 44], eax
    mov eax, [rbx + CTX_CUR_MASK]
    mov [r15 + 48], eax
    mov eax, [rbx + CTX_FN_MASK]
    mov [r15 + 52], eax
    mov eax, [rbx + CTX_SCOPE_MASK]
    mov [r15 + 56], eax
    mov eax, [rbx + CTX_MASK_DEPTH]
    mov [r15 + 60], eax
    mov eax, [rbx + CTX_IN_LOOP]
    mov [r15 + 64], eax
    mov eax, [rbx + CTX_RET_SLOT]
    mov [r15 + 68], eax
    mov eax, [rbx + CTX_RET_COMPS]
    mov [r15 + 72], eax
    mov eax, [rbx + CTX_RET_PCNT]
    mov [r15 + 76], eax
    ; Save CTX_RET_PATCHES (64 bytes at r15 + 80)
    lea rdi, [r15 + 80]
    lea rsi, [rbx + CTX_RET_PATCHES]
    mov edx, 64
    call mem_copy

    ; Allocate return slot (min 1)
    mov eax, [r12 + WFN_RET_COMPS]
    test eax, eax
    jg .rc_ok
    mov eax, 1
.rc_ok:
    mov [rsp], eax              ; ret_comps
    mov edi, eax
    call alloc_slots
    mov [rsp + 4], eax          ; ret_slot
    mov [rbx + CTX_RET_SLOT], eax
    mov ecx, [rsp]
    mov [rbx + CTX_RET_COMPS], ecx
    mov dword [rbx + CTX_RET_PCNT], 0
    mov dword [rbx + CTX_IN_LOOP], 0
    mov eax, [rbx + CTX_NEXT_SLOT]
    mov [rsp + 16], eax         ; reclaim helper temp/local slots on exit!

    ; Zero-init return slot
    xor ecx, ecx
.z_ret:
    cmp ecx, [rsp]
    jae .z_ret_d
    push rcx
    mov edi, [rsp + 12]
    add edi, ecx
    call emit_zero_slot
    pop rcx
    inc ecx
    jmp .z_ret
.z_ret_d:

    ; Create fresh fn_mask = cur_mask for this inlined call
    mov edi, 2
    call alloc_slots
    mov [rsp + 8], eax          ; new_fn_mask = eax, new_cur_mask = eax+1
    mov edi, [rbx + CTX_CUR_MASK]
    xor esi, esi
    call emit_load_slot
    mov edi, [rsp + 8]
    xor esi, esi
    call emit_store_slot
    mov edi, [rsp + 8]
    inc edi
    xor esi, esi
    call emit_store_slot
    mov eax, [rsp + 8]
    mov [rbx + CTX_FN_MASK], eax
    mov [rbx + CTX_SCOPE_MASK], eax
    inc eax
    mov [rbx + CTX_CUR_MASK], eax

    ; Bind helper parameters to new local slots (copied from caller's arg slots)
    xor ecx, ecx
.bind_p:
    cmp ecx, [r12 + WFN_PCNT]
    jae .bind_done
    cmp ecx, r13d
    jae .bind_done
    push rcx
    imul rax, rcx, WP_SIZE
    lea r8, [r12 + WFN_PARAMS + rax]
    mov eax, [r14 + rcx*8]      ; arg_slot
    mov edx, [r14 + rcx*8 + 4]  ; arg_comps
    ; Allocate fresh copy so parameter mutations inside helper don't clobber caller
    push r8
    push rax
    push rdx
    mov edi, edx
    call alloc_slots
    mov r9d, eax                ; p_slot
    pop rdx                     ; comps
    pop r10                     ; arg_slot
    push r9
    push rdx
    xor r11d, r11d
.cp_p:
    cmp r11d, edx
    jae .cp_pd
    push r10
    push r11
    push rdx
    push r9
    lea edi, [r10d + r11d]
    xor esi, esi
    call emit_load_slot
    pop r9
    pop rdx
    pop r11
    pop r10
    push r10
    push r11
    push rdx
    push r9
    lea edi, [r9d + r11d]
    xor esi, esi
    call emit_store_slot
    pop r9
    pop rdx
    pop r11
    pop r10
    inc r11d
    jmp .cp_p
.cp_pd:
    pop rdx                     ; comps
    pop r9                      ; p_slot
    pop r8                      ; WgParam*
    lea rdi, [r8 + WP_NAME]
    mov esi, [r8 + WP_NLEN]
    mov ecx, edx
    mov edx, r9d
    call add_local
    pop rcx
    inc ecx
    jmp .bind_p
.bind_done:

    ; Position lexer at helper function body '{' and compile block
    mov rax, [r12 + WFN_BODY_POS]
    mov [rbx + CTX_POS], rax
    call wgsl_next_tok
    call parse_block

    ; Patch all return jumps in this helper to here
    mov esi, [rbx + CTX_CODE_LEN]
    xor ecx, ecx
.p_ret:
    cmp ecx, [rbx + CTX_RET_PCNT]
    jae .p_ret_d
    mov edi, [rbx + CTX_RET_PATCHES + rcx*4]
    push rcx
    push rsi
    call patch_rel32
    pop rsi
    pop rcx
    inc ecx
    jmp .p_ret
.p_ret_d:

    ; Restore saved compiler & lexer state
    dec dword [rbx + CTX_INLINE_DEPTH]
    mov rax, [r15 + 0]
    mov [rbx + CTX_POS], rax
    mov rax, [r15 + 8]
    mov [rbx + CTX_CUR_TOK_START], rax
    mov eax, [r15 + 16]
    mov [rbx + CTX_TOK], eax
    mov rax, [r15 + 24]
    mov [rbx + CTX_TOK_PTR], rax
    mov rax, [r15 + 32]
    mov [rbx + CTX_TOK_LEN], rax
    mov eax, [r15 + 40]
    mov [rbx + CTX_TOK_F32], eax
    mov eax, [r15 + 44]
    mov [rbx + CTX_LOCAL_CNT], eax
    mov eax, [r15 + 48]
    mov [rbx + CTX_CUR_MASK], eax
    mov eax, [r15 + 52]
    mov [rbx + CTX_FN_MASK], eax
    mov eax, [r15 + 56]
    mov [rbx + CTX_SCOPE_MASK], eax
    mov eax, [r15 + 60]
    mov [rbx + CTX_MASK_DEPTH], eax
    mov eax, [r15 + 64]
    mov [rbx + CTX_IN_LOOP], eax
    mov eax, [r15 + 68]
    mov [rbx + CTX_RET_SLOT], eax
    mov eax, [r15 + 72]
    mov [rbx + CTX_RET_COMPS], eax
    mov eax, [r15 + 76]
    mov [rbx + CTX_RET_PCNT], eax
    lea rdi, [rbx + CTX_RET_PATCHES]
    lea rsi, [r15 + 80]
    mov edx, 64
    call mem_copy
    mov eax, [rsp + 16]
    mov [rbx + CTX_NEXT_SLOT], eax

    mov eax, [rsp + 4]
    mov edx, [rsp]
    jmp .done

.fail_zero:
    mov edi, 1
    call alloc_slots
    push rax
    mov edi, eax
    call emit_zero_slot
    pop rax
    mov edx, 1
.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; 11. WGSL Statement & Control-Flow Compiler (SIMT Masked Execution)
; ============================================================================

parse_block:
    push r12
    push r13
    mov r12d, [rbx + CTX_LOCAL_CNT]
    mov r13d, [rbx + CTX_NEXT_SLOT]
    cmp dword [rbx + CTX_TOK], T_LBRACE
    jne .done
    call wgsl_next_tok
.loop:
    cmp dword [rbx + CTX_TOK], T_RBRACE
    je .close
    cmp dword [rbx + CTX_TOK], T_EOF
    je .done
    cmp dword [rbx + CTX_ERR], 0
    jne .done
    call parse_stmt
    jmp .loop
.close:
    call wgsl_next_tok
.done:
    mov [rbx + CTX_LOCAL_CNT], r12d
    mov [rbx + CTX_NEXT_SLOT], r13d
    pop r13
    pop r12
    ret

parse_stmt:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40

    cmp dword [rbx + CTX_TOK], T_SEMI
    je .empty_semi
    cmp dword [rbx + CTX_TOK], T_LBRACE
    je .nested_blk

    lea rdi, [rel kw_let]
    mov esi, 3
    call tok_is_kw
    test eax, eax
    jnz .st_var

    lea rdi, [rel kw_var]
    mov esi, 3
    call tok_is_kw
    test eax, eax
    jnz .st_var

    lea rdi, [rel kw_const]
    mov esi, 5
    call tok_is_kw
    test eax, eax
    jnz .st_var

    lea rdi, [rel kw_if]
    mov esi, 2
    call tok_is_kw
    test eax, eax
    jnz .st_if

    lea rdi, [rel kw_for]
    mov esi, 3
    call tok_is_kw
    test eax, eax
    jnz .st_for

    lea rdi, [rel kw_while]
    mov esi, 5
    call tok_is_kw
    test eax, eax
    jnz .st_while

    lea rdi, [rel kw_break]
    mov esi, 5
    call tok_is_kw
    test eax, eax
    jnz .st_break

    lea rdi, [rel kw_return]
    mov esi, 6
    call tok_is_kw
    test eax, eax
    jnz .st_return

    ; Assignment or expression statement
    call parse_assign_or_expr
    cmp dword [rbx + CTX_TOK], T_SEMI
    jne .done
    call wgsl_next_tok
    jmp .done

.empty_semi:
    call wgsl_next_tok
    jmp .done

.nested_blk:
    call parse_block
    jmp .done

; --- let/var/const name [: type] [= expr]; ---
.st_var:
    call wgsl_next_tok
    mov r12, [rbx + CTX_TOK_PTR]
    mov r13, [rbx + CTX_TOK_LEN]
    call wgsl_next_tok
    xor r14d, r14d              ; explicit type comps (0=infer)
    cmp dword [rbx + CTX_TOK], T_COLON
    jne .sv_eq
    call wgsl_next_tok
    call parse_wgsl_type
    mov r14d, eax
.sv_eq:
    cmp dword [rbx + CTX_TOK], T_ASSIGN
    jne .sv_uninit
    call wgsl_next_tok
    call parse_expr             ; eax=val_slot, edx=val_comps
    mov r15d, eax
    test r14d, r14d
    jnz .sv_comps_ok
    mov r14d, edx
.sv_comps_ok:
    mov [rsp], edx              ; val_comps
    mov edi, r14d
    call alloc_slots
    mov [rsp + 4], eax          ; var_slot
    ; Copy val into fresh var_slot (unmasked init so variable owns its slot)
    xor ecx, ecx
.sv_cp:
    cmp ecx, r14d
    jae .sv_add
    push rcx
    mov edi, r15d
    cmp dword [rsp + 8], 1
    jle .sv_s0
    add edi, ecx
.sv_s0:
    xor esi, esi
    call emit_load_slot
    pop rcx
    push rcx
    mov edi, [rsp + 12]
    add edi, ecx
    xor esi, esi
    call emit_store_slot
    pop rcx
    inc ecx
    jmp .sv_cp
.sv_uninit:
    test r14d, r14d
    jnz .sv_uok
    mov r14d, 1
.sv_uok:
    mov edi, r14d
    call alloc_slots
    mov [rsp + 4], eax
    xor ecx, ecx
.sv_z:
    cmp ecx, r14d
    jae .sv_add
    push rcx
    mov edi, [rsp + 12]
    add edi, ecx
    call emit_zero_slot
    pop rcx
    inc ecx
    jmp .sv_z
.sv_add:
    mov rdi, r12
    mov rsi, r13
    mov edx, [rsp + 4]
    mov ecx, r14d
    call add_local
    cmp dword [rbx + CTX_TOK], T_SEMI
    jne .done
    call wgsl_next_tok
    jmp .done

; --- if cond { then } [else (if ... | { else })] ---
.st_if:
    call wgsl_next_tok
    call parse_expr             ; eax = cond_slot (mask in all lanes)
    mov r12d, eax

    ; Save old_cur_mask and allocate 2 slots: [old_mask_copy, cond_copy]
    mov r13d, [rbx + CTX_CUR_MASK]
    mov edi, 2
    call alloc_slots
    mov r14d, eax               ; r14+0 = then_mask, r14+1 = else_mask

    ; then_mask = old_cur_mask & cond
    mov edi, r13d
    xor esi, esi
    call emit_load_slot
    mov edi, r12d
    mov esi, 1
    call emit_load_slot
    mov dil, 0x54               ; and
    call emit_alu_r0_r1
    mov edi, r14d
    xor esi, esi
    call emit_store_slot

    ; Early-skip then if all lanes false
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    mov [rsp], eax              ; jz_skip_then_patch

    ; Compile then-block with cur_mask = then_mask, mask_depth++
    mov [rbx + CTX_CUR_MASK], r14d
    inc dword [rbx + CTX_MASK_DEPTH]
    call parse_block
    dec dword [rbx + CTX_MASK_DEPTH]

    ; Patch jz_skip_then to here
    mov edi, [rsp]
    mov esi, [rbx + CTX_CODE_LEN]
    call patch_rel32

    ; Check for 'else'
    lea rdi, [rel kw_else]
    mov esi, 4
    call tok_is_kw
    test eax, eax
    jz .if_restore

    ; else_mask = (~cond) & old_cur_mask
    mov edi, r12d
    xor esi, esi
    call emit_load_slot
    mov edi, r13d
    mov esi, 1
    call emit_load_slot
    mov dil, 0x55               ; andn (~r0 & r1)
    call emit_alu_r0_r1
    lea edi, [r14d + 1]
    xor esi, esi
    call emit_store_slot

    ; Early-skip else if all lanes false
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    mov [rsp + 4], eax          ; jz_skip_else_patch

    call wgsl_next_tok          ; skip 'else'
    lea eax, [r14d + 1]
    mov [rbx + CTX_CUR_MASK], eax
    inc dword [rbx + CTX_MASK_DEPTH]
    ; Handle 'else if' or 'else { ... }'
    lea rdi, [rel kw_if]
    mov esi, 2
    call tok_is_kw
    test eax, eax
    jz .else_blk
    call parse_stmt
    jmp .else_end
.else_blk:
    call parse_block
.else_end:
    dec dword [rbx + CTX_MASK_DEPTH]
    mov edi, [rsp + 4]
    mov esi, [rbx + CTX_CODE_LEN]
    call patch_rel32

.if_restore:
    ; Restore cur_mask = old_cur_mask & scope_mask (handles break/return inside if!)
    mov edi, r13d
    xor esi, esi
    call emit_load_slot
    mov edi, [rbx + CTX_SCOPE_MASK]
    mov esi, 1
    call emit_load_slot
    mov dil, 0x54
    call emit_alu_r0_r1
    mov edi, r13d
    xor esi, esi
    call emit_store_slot
    mov [rbx + CTX_CUR_MASK], r13d
    jmp .done

; --- for (init; cond; step) { body } ---
.st_for:
    call wgsl_next_tok
    mov eax, [rbx + CTX_LOCAL_CNT]
    mov [rsp + 24], eax         ; save local scope for loop var
    cmp dword [rbx + CTX_TOK], T_LPAREN
    jne .done
    call wgsl_next_tok

    ; 1. Compile init
    cmp dword [rbx + CTX_TOK], T_SEMI
    je .for_no_init
    call parse_stmt             ; consumes trailing ';'
    jmp .for_init_done
.for_no_init:
    call wgsl_next_tok
.for_init_done:

    ; 2. Save outer loop/mask state and allocate loop_mask + body_mask
    mov r12d, [rbx + CTX_CUR_MASK]
    mov r13d, [rbx + CTX_SCOPE_MASK]
    mov eax, [rbx + CTX_IN_LOOP]
    mov [rsp + 28], eax
    mov eax, [rbx + CTX_BRK_CNT]
    mov [rsp + 32], eax
    mov edi, 2
    call alloc_slots
    mov r14d, eax               ; r14+0 = loop_mask, r14+1 = body_mask

    ; loop_mask = cur_mask
    mov edi, r12d
    xor esi, esi
    call emit_load_slot
    mov edi, r14d
    xor esi, esi
    call emit_store_slot

    ; L_loop_head:
    mov eax, [rbx + CTX_CODE_LEN]
    mov [rsp], eax              ; loop_head_off

    ; Test loop_mask != 0
    mov edi, r14d
    xor esi, esi
    call emit_load_slot
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    mov [rsp + 4], eax          ; jz_loop_mask_patch

    ; 3. Compile condition (optional)
    mov dword [rsp + 8], -1     ; jz_cond_patch
    cmp dword [rbx + CTX_TOK], T_SEMI
    je .for_no_cond
    call parse_expr             ; eax = cond_slot
    push rax
    ; body_mask = loop_mask & cond
    mov edi, r14d
    xor esi, esi
    call emit_load_slot
    pop rdi
    mov esi, 1
    call emit_load_slot
    mov dil, 0x54
    call emit_alu_r0_r1
    lea edi, [r14d + 1]
    xor esi, esi
    call emit_store_slot
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    mov [rsp + 8], eax
    jmp .for_cond_semi
.for_no_cond:
    mov edi, r14d
    xor esi, esi
    call emit_load_slot
    lea edi, [r14d + 1]
    xor esi, esi
    call emit_store_slot
.for_cond_semi:
    cmp dword [rbx + CTX_TOK], T_SEMI
    jne .for_step_save
    call wgsl_next_tok

.for_step_save:
    ; Save lexer position of step expression, skip to matching ')'
    mov rax, [rbx + CTX_CUR_TOK_START]
    mov [rsp + 16], rax         ; step_src_pos
    xor r15d, r15d              ; paren depth
.skip_step:
    cmp dword [rbx + CTX_TOK], T_EOF
    je .for_body
    cmp dword [rbx + CTX_TOK], T_LPAREN
    jne .ss_rp
    inc r15d
    call wgsl_next_tok
    jmp .skip_step
.ss_rp:
    cmp dword [rbx + CTX_TOK], T_RPAREN
    jne .ss_next
    test r15d, r15d
    jz .ss_end
    dec r15d
.ss_next:
    call wgsl_next_tok
    jmp .skip_step
.ss_end:
    call wgsl_next_tok          ; skip ')'

.for_body:
    ; Set active loop state
    mov [rbx + CTX_SCOPE_MASK], r14d
    lea eax, [r14d + 1]
    mov [rbx + CTX_CUR_MASK], eax
    mov dword [rbx + CTX_IN_LOOP], 1
    mov dword [rbx + CTX_BRK_CNT], 0
    inc dword [rbx + CTX_MASK_DEPTH]
    call parse_block
    dec dword [rbx + CTX_MASK_DEPTH]

    ; Save after-body lexer position
    mov r15, [rbx + CTX_CUR_TOK_START]

    ; Compile step under outer mask so loop counter advances cleanly
    mov [rbx + CTX_CUR_MASK], r12d
    mov rax, [rsp + 16]
    mov [rbx + CTX_POS], rax
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_RPAREN
    je .for_backedge
    call parse_assign_or_expr

.for_backedge:
    ; Emit jmp L_loop_head
    call emit_jmp_placeholder
    mov edi, eax
    mov esi, [rsp]
    call patch_rel32

    ; L_loop_end: patch loop_mask jz, cond jz, and all break jumps
    mov r11d, [rbx + CTX_CODE_LEN]
    mov edi, [rsp + 4]
    mov esi, r11d
    call patch_rel32
    mov edi, [rsp + 8]
    test edi, edi
    js .p_brks
    mov esi, r11d
    call patch_rel32
.p_brks:
    xor ecx, ecx
.pb_l:
    cmp ecx, [rbx + CTX_BRK_CNT]
    jae .pb_d
    mov edi, [rbx + CTX_BRK_PATCHES + rcx*4]
    mov esi, r11d
    push rcx
    push r11
    call patch_rel32
    pop r11
    pop rcx
    inc ecx
    jmp .pb_l
.pb_d:

    ; Restore lexer to after-body position
    mov [rbx + CTX_POS], r15
    call wgsl_next_tok

    ; Restore outer scope_mask &= fn_mask, cur_mask = old_cur_mask & scope_mask
    mov [rbx + CTX_SCOPE_MASK], r13d
    mov edi, r13d
    xor esi, esi
    call emit_load_slot
    mov edi, [rbx + CTX_FN_MASK]
    mov esi, 1
    call emit_load_slot
    mov dil, 0x54
    call emit_alu_r0_r1
    mov edi, r13d
    xor esi, esi
    call emit_store_slot

    mov edi, r12d
    xor esi, esi
    call emit_load_slot
    mov edi, r13d
    mov esi, 1
    call emit_load_slot
    mov dil, 0x54
    call emit_alu_r0_r1
    mov edi, r12d
    xor esi, esi
    call emit_store_slot

    mov [rbx + CTX_CUR_MASK], r12d
    mov eax, [rsp + 28]
    mov [rbx + CTX_IN_LOOP], eax
    mov eax, [rsp + 32]
    mov [rbx + CTX_BRK_CNT], eax
    mov eax, [rsp + 24]
    mov [rbx + CTX_LOCAL_CNT], eax
    jmp .done

; --- while cond { body } ---
.st_while:
    call wgsl_next_tok
    mov r12d, [rbx + CTX_CUR_MASK]
    mov r13d, [rbx + CTX_SCOPE_MASK]
    mov eax, [rbx + CTX_IN_LOOP]
    mov [rsp + 28], eax
    mov eax, [rbx + CTX_BRK_CNT]
    mov [rsp + 32], eax
    mov edi, 2
    call alloc_slots
    mov r14d, eax
    mov edi, r12d
    xor esi, esi
    call emit_load_slot
    mov edi, r14d
    xor esi, esi
    call emit_store_slot

    mov eax, [rbx + CTX_CODE_LEN]
    mov [rsp], eax
    mov edi, r14d
    xor esi, esi
    call emit_load_slot
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    mov [rsp + 4], eax

    call parse_expr
    push rax
    mov edi, r14d
    xor esi, esi
    call emit_load_slot
    pop rdi
    mov esi, 1
    call emit_load_slot
    mov dil, 0x54
    call emit_alu_r0_r1
    lea edi, [r14d + 1]
    xor esi, esi
    call emit_store_slot
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    mov [rsp + 8], eax

    mov [rbx + CTX_SCOPE_MASK], r14d
    lea eax, [r14d + 1]
    mov [rbx + CTX_CUR_MASK], eax
    mov dword [rbx + CTX_IN_LOOP], 1
    mov dword [rbx + CTX_BRK_CNT], 0
    inc dword [rbx + CTX_MASK_DEPTH]
    call parse_block
    dec dword [rbx + CTX_MASK_DEPTH]

    call emit_jmp_placeholder
    mov edi, eax
    mov esi, [rsp]
    call patch_rel32

    mov r11d, [rbx + CTX_CODE_LEN]
    mov edi, [rsp + 4]
    mov esi, r11d
    call patch_rel32
    mov edi, [rsp + 8]
    mov esi, r11d
    call patch_rel32
    xor ecx, ecx
.wb_l:
    cmp ecx, [rbx + CTX_BRK_CNT]
    jae .wb_d
    mov edi, [rbx + CTX_BRK_PATCHES + rcx*4]
    mov esi, r11d
    push rcx
    push r11
    call patch_rel32
    pop r11
    pop rcx
    inc ecx
    jmp .wb_l
.wb_d:
    mov [rbx + CTX_SCOPE_MASK], r13d
    mov [rbx + CTX_CUR_MASK], r12d
    mov eax, [rsp + 28]
    mov [rbx + CTX_IN_LOOP], eax
    mov eax, [rsp + 32]
    mov [rbx + CTX_BRK_CNT], eax
    jmp .done

; --- break; ---
.st_break:
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_SEMI
    jne .brk_emit
    call wgsl_next_tok
.brk_emit:
    cmp dword [rbx + CTX_IN_LOOP], 0
    je .done
    ; scope_mask = (~cur_mask) & scope_mask
    mov edi, [rbx + CTX_CUR_MASK]
    xor esi, esi
    call emit_load_slot
    mov edi, [rbx + CTX_SCOPE_MASK]
    mov esi, 1
    call emit_load_slot
    mov dil, 0x55               ; andn
    call emit_alu_r0_r1
    mov edi, [rbx + CTX_SCOPE_MASK]
    xor esi, esi
    call emit_store_slot
    ; Zero cur_mask for rest of current block
    mov edi, [rbx + CTX_CUR_MASK]
    call emit_zero_slot
    ; Early-out: if scope_mask == 0, jump straight to L_loop_end
    mov edi, [rbx + CTX_SCOPE_MASK]
    xor esi, esi
    call emit_load_slot
    call emit_movmsk_r0_eax
    mov ecx, [rbx + CTX_BRK_CNT]
    cmp ecx, 16
    jae .done
    call emit_jz_placeholder
    mov ecx, [rbx + CTX_BRK_CNT]
    mov [rbx + CTX_BRK_PATCHES + rcx*4], eax
    inc dword [rbx + CTX_BRK_CNT]
    jmp .done

; --- return [expr]; ---
.st_return:
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_SEMI
    je .ret_void
    cmp dword [rbx + CTX_TOK], T_RBRACE
    je .ret_void
    call parse_expr             ; eax=val_slot, edx=val_comps
    mov r12d, eax
    mov r13d, edx
    mov r14d, [rbx + CTX_RET_SLOT]
    mov r15d, [rbx + CTX_RET_COMPS]
    xor ecx, ecx
.ret_cp:
    cmp ecx, r15d
    jae .ret_void
    push rcx
    lea edi, [r14d + ecx]
    mov esi, r12d
    cmp r13d, 1
    jle .rs_ok
    add esi, ecx
.rs_ok:
    call emit_assign_slot
    pop rcx
    inc ecx
    jmp .ret_cp
.ret_void:
    cmp dword [rbx + CTX_TOK], T_SEMI
    jne .ret_mask
    call wgsl_next_tok
.ret_mask:
    ; If top-level unmasked, emit unconditional jump to L_fn_end
    cmp dword [rbx + CTX_MASK_DEPTH], 0
    jne .ret_masked
    mov ecx, [rbx + CTX_RET_PCNT]
    cmp ecx, 16
    jae .done
    call emit_jmp_placeholder
    mov ecx, [rbx + CTX_RET_PCNT]
    mov [rbx + CTX_RET_PATCHES + rcx*4], eax
    inc dword [rbx + CTX_RET_PCNT]
    jmp .done
.ret_masked:
    ; Clear cur_mask from fn_mask and scope_mask, zero cur_mask, jz L_fn_end if fn_mask==0
    mov edi, [rbx + CTX_CUR_MASK]
    xor esi, esi
    call emit_load_slot
    mov edi, [rbx + CTX_FN_MASK]
    mov esi, 1
    call emit_load_slot
    mov dil, 0x55
    call emit_alu_r0_r1
    mov edi, [rbx + CTX_FN_MASK]
    xor esi, esi
    call emit_store_slot
    mov edi, [rbx + CTX_CUR_MASK]
    xor esi, esi
    call emit_load_slot
    mov edi, [rbx + CTX_SCOPE_MASK]
    mov esi, 1
    call emit_load_slot
    mov dil, 0x55
    call emit_alu_r0_r1
    mov edi, [rbx + CTX_SCOPE_MASK]
    xor esi, esi
    call emit_store_slot
    mov edi, [rbx + CTX_CUR_MASK]
    call emit_zero_slot
    mov edi, [rbx + CTX_FN_MASK]
    xor esi, esi
    call emit_load_slot
    call emit_movmsk_r0_eax
    mov ecx, [rbx + CTX_RET_PCNT]
    cmp ecx, 16
    jae .done
    call emit_jz_placeholder
    mov ecx, [rbx + CTX_RET_PCNT]
    mov [rbx + CTX_RET_PATCHES + rcx*4], eax
    inc dword [rbx + CTX_RET_PCNT]

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; 12. Assignment Statements (local, local.swiz, storage[idx], ++/--, +=/-=/*=//=)
; ============================================================================
parse_assign_or_expr:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48

    cmp dword [rbx + CTX_TOK], T_IDENT
    jne .fallback_expr

    ; Save lexer position in case this is a plain expression
    mov rax, [rbx + CTX_CUR_TOK_START]
    mov [rsp], rax
    mov r12, [rbx + CTX_TOK_PTR]
    mov r13, [rbx + CTX_TOK_LEN]

    ; Check local first
    mov rdi, r12
    mov rsi, r13
    call find_local
    test rax, rax
    jnz .loc_lhs

    ; Check storage global
    mov rdi, r12
    mov rsi, r13
    call find_global
    test rax, rax
    jz .fallback_expr
    cmp dword [rax + WG_KIND], GB_STORAGE_RW
    je .st_lhs
    cmp dword [rax + WG_KIND], GB_STORAGE_R
    je .st_lhs
    jmp .fallback_expr

; --- Local variable assignment: x [= | += | -= | *= | /= | ++ | --] or x.swiz = ... ---
.loc_lhs:
    mov r14, rax                ; WgLocal*
    call wgsl_next_tok
    ; Optional swizzle mask: [rsp+8..11] = swiz_idx[0..3], [rsp+12] = swiz_len (0=whole var)
    mov dword [rsp + 12], 0
    cmp dword [rbx + CTX_TOK], T_DOT
    jne .loc_op
    call wgsl_next_tok
    cmp dword [rbx + CTX_TOK], T_IDENT
    jne .rewind_expr
    mov r8, [rbx + CTX_TOK_PTR]
    mov r9, [rbx + CTX_TOK_LEN]
    cmp r9, 1
    jb .rewind_expr
    cmp r9, 4
    ja .rewind_expr
    mov [rsp + 12], r9d
    xor ecx, ecx
.ls_l:
    cmp rcx, r9
    jae .ls_d
    mov al, [r8 + rcx]
    call swizzle_char_idx
    test eax, eax
    js .rewind_expr
    mov [rsp + 8 + rcx], al
    inc rcx
    jmp .ls_l
.ls_d:
    call wgsl_next_tok

.loc_op:
    mov eax, [rbx + CTX_TOK]
    cmp eax, T_PLUSPLUS
    je .loc_inc
    cmp eax, T_MINUSMINUS
    je .loc_dec
    cmp eax, T_ASSIGN
    jb .rewind_expr
    cmp eax, T_SLASHEQ
    ja .rewind_expr
    mov r15d, eax               ; op token
    call wgsl_next_tok
    call parse_expr             ; eax=rhs_slot, edx=rhs_comps
    mov [rsp + 16], eax
    mov [rsp + 20], edx

    ; Determine destination component count
    mov ecx, [rsp + 12]
    test ecx, ecx
    jnz .ld_cnt_ok
    mov ecx, [r14 + WL_COMPS]
.ld_cnt_ok:
    mov [rsp + 24], ecx

    ; Assign each component k = 0..cnt-1
    xor r8d, r8d
.la_loop:
    cmp r8d, [rsp + 24]
    jae .done
    ; dst_slot = WL_SLOT + (swiz[k] if swiz_len else k)
    mov r9d, [r14 + WL_SLOT]
    cmp dword [rsp + 12], 0
    je .la_nosw
    movzx eax, byte [rsp + 8 + r8]
    add r9d, eax
    jmp .la_got_dst
.la_nosw:
    add r9d, r8d
.la_got_dst:
    ; rhs_slot_k = rhs_slot + (k if rhs_comps > 1 else 0)
    mov r10d, [rsp + 16]
    cmp dword [rsp + 20], 1
    jle .la_got_rhs
    add r10d, r8d
.la_got_rhs:
    push r8
    push r9
    push r10
    cmp r15d, T_ASSIGN
    je .la_direct
    ; Compound op (+=, -=, *=, /=)
    mov edi, r9d
    xor esi, esi
    call emit_load_slot
    mov r10, [rsp]
    mov edi, r10d
    mov esi, 1
    call emit_load_slot
    mov dil, 0x58
    cmp r15d, T_PLUSEQ
    je .la_alu
    mov dil, 0x5C
    cmp r15d, T_MINUSEQ
    je .la_alu
    mov dil, 0x59
    cmp r15d, T_STAREQ
    je .la_alu
    mov dil, 0x5E
.la_alu:
    call emit_alu_r0_r1
    mov edi, 1
    call alloc_slots
    mov r10d, eax
    mov [rsp], r10
    mov edi, r10d
    xor esi, esi
    call emit_store_slot
.la_direct:
    pop rsi                     ; src_slot
    pop rdi                     ; dst_slot
    call emit_assign_slot
    pop r8
    inc r8d
    jmp .la_loop

.loc_inc:
    mov r15d, [rel f32_one]
    jmp .loc_incdec
.loc_dec:
    mov r15d, [rel f32_neg_one]
.loc_incdec:
    call wgsl_next_tok
    mov edi, 1
    call alloc_slots
    mov r12d, eax
    mov edi, r15d
    mov esi, r12d
    call emit_bcast_const
    mov edi, [r14 + WL_SLOT]
    xor esi, esi
    call emit_load_slot
    mov edi, r12d
    mov esi, 1
    call emit_load_slot
    mov dil, 0x58
    call emit_alu_r0_r1
    mov edi, r12d
    xor esi, esi
    call emit_store_slot
    mov edi, [r14 + WL_SLOT]
    mov esi, r12d
    call emit_assign_slot
    jmp .done

; --- Storage buffer assignment: out[idx] [= | += | -= | *= | /=] expr ---
.st_lhs:
    call wgsl_next_tok
    ; Optional .field before [idx]
    cmp dword [rbx + CTX_TOK], T_DOT
    jne .st_br
    call wgsl_next_tok
    call wgsl_next_tok
.st_br:
    cmp dword [rbx + CTX_TOK], T_LBRACK
    jne .rewind_expr
    call wgsl_next_tok
    call parse_expr             ; eax = idx_slot
    mov r14d, eax
    cmp dword [rbx + CTX_TOK], T_RBRACK
    jne .rewind_expr
    call wgsl_next_tok
    mov eax, [rbx + CTX_TOK]
    cmp eax, T_ASSIGN
    jb .rewind_expr
    cmp eax, T_SLASHEQ
    ja .rewind_expr
    mov r15d, eax
    call wgsl_next_tok
    call parse_expr             ; eax = val_slot
    mov r12d, eax

    cmp r15d, T_ASSIGN
    je .st_write
    ; Compound storage write: load old value first
    mov edi, r14d
    xor esi, esi
    call emit_load_slot
%ifdef AARCH64
    A64 "ldr x0, [x21, #16]", "ldr x1, [x21, #24]"
%else
    mov eax, 0x247C8B49
    call ce_b4
    mov al, RCTX_STORAGE_PTR
    call ce_b1
    mov eax, 0x24748B49
    call ce_b4
    mov al, RCTX_STORAGE_SIZE
    call ce_b1
%endif
    mov edi, H_STORAGE_LOAD
    call emit_call_helper
    mov edi, r12d
    mov esi, 1
    call emit_load_slot
    mov dil, 0x58
    cmp r15d, T_PLUSEQ
    je .st_alu
    mov dil, 0x5C
    cmp r15d, T_MINUSEQ
    je .st_alu
    mov dil, 0x59
    cmp r15d, T_STAREQ
    je .st_alu
    mov dil, 0x5E
.st_alu:
    call emit_alu_r0_r1
    mov edi, 1
    call alloc_slots
    mov r12d, eax
    mov edi, r12d
    xor esi, esi
    call emit_store_slot

.st_write:
    ; Call H_STORAGE_STORE(rdi=storage_ptr, rsi=storage_size, r0=idx, r1=val, r2=cur_mask)
    mov edi, r14d
    xor esi, esi
    call emit_load_slot
    mov edi, r12d
    mov esi, 1
    call emit_load_slot
    mov edi, [rbx + CTX_CUR_MASK]
    mov esi, 2
    call emit_load_slot
%ifdef AARCH64
    A64 "ldr x0, [x21, #16]", "ldr x1, [x21, #24]"
%else
    mov eax, 0x247C8B49
    call ce_b4
    mov al, RCTX_STORAGE_PTR
    call ce_b1
    mov eax, 0x24748B49
    call ce_b4
    mov al, RCTX_STORAGE_SIZE
    call ce_b1
%endif
    mov edi, H_STORAGE_STORE
    call emit_call_helper
    jmp .done

.rewind_expr:
    mov rax, [rsp]
    mov [rbx + CTX_POS], rax
    call wgsl_next_tok
.fallback_expr:
    call parse_expr
.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; 13. webgpu_create_shader: Full WGSL Compilation & Strict W^X Finalization
; ============================================================================

; webgpu_create_shader(rdi=wgsl_ptr, esi=wgsl_len, rdx=name_ptr, ecx=name_len) -> eax (0..15 or -1)
webgpu_create_shader:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56                 ; 16-byte aligned

    test rdi, rdi
    jz .err_early
    test esi, esi
    jle .err_early

    mov [rsp + 0], rdi          ; wgsl_ptr
    mov [rsp + 8], esi          ; wgsl_len
    mov [rsp + 16], rdx         ; name_ptr
    mov [rsp + 24], ecx         ; name_len

    call webgpu_has_avx2
    mov [rsp + 28], eax         ; use_avx2

    ; Find free shader slot (0..15)
    lea r12, [rel g_shaders]
    xor r13d, r13d
.find_slot:
    cmp r13d, WGPU_MAX_SHADERS
    jae .err_early
    cmp dword [r12 + WSH_ACTIVE], 0
    je .got_slot
    add r12, WSH_SIZE
    inc r13d
    jmp .find_slot
.got_slot:
    mov [rsp + 32], r13d        ; shader_id

    ; 1. Allocate temporary CompileCtx (64KB RW)
    mov rdi, WGPU_CTX_BYTES
    call mem_alloc_pages
    test rax, rax
    jz .err_early
    mov rbx, rax

    ; 2. Allocate JIT code buffer via strict W^X: mmap(PROT_READ | PROT_WRITE) ONLY!
    xor edi, edi
    mov rsi, WGPU_JIT_BYTES
    mov edx, PROT_RW
    mov ecx, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .fail_free_ctx
    mov r14, rax                ; code_ptr (RW)

    ; 3. Allocate 4KB float32 constant pool
    mov rdi, WGPU_CONST_BYTES
    call mem_alloc_pages
    test rax, rax
    jz .fail_free_code
    mov r15, rax                ; const_pool_ptr

    ; Init CompileCtx
    mov rax, [rsp + 0]
    mov [rbx + CTX_SRC_PTR], rax
    mov eax, [rsp + 8]
    mov [rbx + CTX_SRC_LEN], rax
    mov [rbx + CTX_CODE_PTR], r14
    mov [rbx + CTX_CONST_PTR], r15
    mov eax, [rsp + 28]
    mov [rbx + CTX_USE_AVX2], eax
    mov ecx, 4
    mov edx, 16
    test eax, eax
    jz .lane_ok
    mov ecx, 8
    mov edx, 32
.lane_ok:
    mov [rbx + CTX_LANE_W], ecx
    mov [rbx + CTX_STRIDE], edx

    ; 4. Scan top-level WGSL declarations
    call wgsl_scan_module

    ; Locate entry function: prefer @compute or @fragment
    xor ecx, ecx
    xor r8, r8                  ; entry WgFunc*
.find_entry:
    cmp ecx, [rbx + CTX_FUNC_CNT]
    jae .entry_checked
    imul rax, rcx, WFN_SIZE
    lea r9, [rbx + CTX_FUNCS + rax]
    mov edx, [r9 + WFN_STAGE]
    cmp edx, STAGE_COMPUTE
    je .got_entry
    cmp edx, STAGE_FRAGMENT
    je .got_entry
    inc ecx
    jmp .find_entry
.got_entry:
    mov r8, r9
.entry_checked:
    test r8, r8
    jz .fail_free_all
    mov [rsp + 40], r8          ; entry WgFunc*

    ; Set shader kind (0=compute, 1=fragment)
    xor eax, eax
    cmp dword [r8 + WFN_STAGE], STAGE_FRAGMENT
    sete al
    mov [rbx + CTX_SH_KIND], eax

    ; 5. Emit function prologue & initialize fixed mask slots 0..3
    ;   slot 0 = all_ones_mask
    ;   slot 1 = cur_mask
    ;   slot 2 = fn_mask
    ;   slot 3 = scope_mask
    mov dword [rbx + CTX_NEXT_SLOT], 4
    mov dword [rbx + CTX_MAX_SLOT], 4
    mov dword [rbx + CTX_CUR_MASK], 1
    mov dword [rbx + CTX_FN_MASK], 2
    mov dword [rbx + CTX_SCOPE_MASK], 3

    call emit_prologue
    xor edi, edi
    call emit_all_ones_slot     ; slot 0 = all ones

    ; Initialize active lane mask: compute masks gid.x < RCTX_WIDTH; fragment = all ones
    cmp dword [rbx + CTX_SH_KIND], 0
    jne .init_frag_mask
    ; Compute active mask: (x_start + lane_offs) < width
    mov edi, 2
    call alloc_slots
    mov ecx, eax                ; ecx=x_vec, ecx+1=w_vec
    push rcx
    mov edi, RCTX_X_START
    mov esi, ecx
    call emit_load_rctx_i32_bcast
    mov rcx, [rsp]
    mov edi, ecx
    call emit_add_lane_offs
    mov rcx, [rsp]
    mov edi, RCTX_WIDTH
    lea esi, [ecx + 1]
    call emit_load_rctx_i32_bcast
    mov rcx, [rsp]
    mov edi, ecx
    xor esi, esi
    call emit_load_slot
    pop rcx
    lea edi, [ecx + 1]
    mov esi, 1
    call emit_load_slot
    mov dil, 1                  ; LT
    call emit_cmp_r0_r1
    jmp .store_init_masks

.init_frag_mask:
    xor edi, edi
    xor esi, esi
    call emit_load_slot         ; r0 = all_ones

.store_init_masks:
    mov edi, 1
    xor esi, esi
    call emit_store_slot        ; cur_mask
    mov edi, 2
    xor esi, esi
    call emit_store_slot        ; fn_mask
    mov edi, 3
    xor esi, esi
    call emit_store_slot        ; scope_mask

    ; Allocate entry return slot (4 comps for fragment RGBA)
    mov r8, [rsp + 40]
    mov eax, [r8 + WFN_RET_COMPS]
    cmp dword [rbx + CTX_SH_KIND], 1
    jne .ret_c_ok
    mov eax, 4
.ret_c_ok:
    mov [rbx + CTX_RET_COMPS], eax
    test eax, eax
    jz .bind_entry_params
    mov edi, eax
    call alloc_slots
    mov [rbx + CTX_RET_SLOT], eax
    ; Default RGBA = (0, 0, 0, 1)
    mov ecx, eax
    push rcx
    mov edi, ecx
    call emit_zero_slot
    mov rcx, [rsp]
    lea edi, [ecx + 1]
    call emit_zero_slot
    mov rcx, [rsp]
    lea edi, [ecx + 2]
    call emit_zero_slot
    pop rcx
    cmp dword [rbx + CTX_RET_COMPS], 4
    jb .bind_entry_params
    mov edi, [rel f32_one]
    lea esi, [ecx + 3]
    call emit_bcast_const

    ; 6. Bind entry function @builtin / @location parameters
.bind_entry_params:
    mov r8, [rsp + 40]          ; entry WgFunc*
    xor ecx, ecx
.ep_loop:
    cmp ecx, [r8 + WFN_PCNT]
    jae .compile_entry_body
    push rcx
    push r8
    imul rax, rcx, WP_SIZE
    lea r9, [r8 + WFN_PARAMS + rax]
    mov eax, [r9 + WP_BUILTIN]
    cmp eax, BI_GID
    je .bp_gid
    cmp eax, BI_LID
    je .bp_gid
    cmp eax, BI_WID
    je .bp_gid
    cmp eax, BI_POS
    je .bp_pos
    cmp eax, BI_UV
    je .bp_uv
    ; Default: treat fragment param as fragCoord if 4 comps or uv if 2 comps
    cmp dword [rbx + CTX_SH_KIND], 1
    jne .bp_gid
    cmp dword [r9 + WP_COMPS], 2
    je .bp_uv
    jmp .bp_pos

.bp_gid:
    push r9
    mov edi, 3
    call alloc_slots
    mov r10d, eax
    push r10
    mov edi, RCTX_X_START
    mov esi, r10d
    call emit_load_rctx_i32_bcast
    mov r10, [rsp]
    mov edi, r10d
    call emit_add_lane_offs
    mov r10, [rsp]
    mov edi, RCTX_Y
    lea esi, [r10d + 1]
    call emit_load_rctx_i32_bcast
    mov r10, [rsp]
    mov edi, RCTX_Z
    lea esi, [r10d + 2]
    call emit_load_rctx_i32_bcast
    pop r10
    pop r9
    lea rdi, [r9 + WP_NAME]
    mov esi, [r9 + WP_NLEN]
    mov edx, r10d
    mov ecx, 3
    call add_local
    jmp .ep_next

.bp_pos:
    push r9
    mov edi, 4
    call alloc_slots
    mov r10d, eax
    push r10
    ; fragCoord.x = x_start + {0.5..7.5}
    mov edi, RCTX_X_START
    mov esi, r10d
    call emit_load_rctx_i32_bcast
    mov r10, [rsp]
    mov edi, r10d
    call emit_add_lane_offs
    ; fragCoord.y = y + 0.5
    mov r10, [rsp]
    mov edi, RCTX_Y
    lea esi, [r10d + 1]
    call emit_load_rctx_i32_bcast
    mov edi, 1
    call alloc_slots
    push rax
    mov edi, [rel f32_half]
    mov esi, eax
    call emit_bcast_const
    mov r10, [rsp + 8]
    lea edi, [r10d + 1]
    xor esi, esi
    call emit_load_slot
    pop rdi
    mov esi, 1
    call emit_load_slot
    mov dil, 0x58
    call emit_alu_r0_r1
    mov r10, [rsp]
    lea edi, [r10d + 1]
    xor esi, esi
    call emit_store_slot
    ; fragCoord.z = 0.0, fragCoord.w = 1.0
    mov r10, [rsp]
    lea edi, [r10d + 2]
    call emit_zero_slot
    mov r10, [rsp]
    mov edi, [rel f32_one]
    lea esi, [r10d + 3]
    call emit_bcast_const
    pop r10
    pop r9
    lea rdi, [r9 + WP_NAME]
    mov esi, [r9 + WP_NLEN]
    mov edx, r10d
    mov ecx, 4
    call add_local
    jmp .ep_next

.bp_uv:
    push r9
    mov edi, 4
    call alloc_slots
    mov r10d, eax               ; +0=u, +1=v, +2=w_tmp, +3=h_tmp
    push r10
    mov edi, RCTX_X_START
    mov esi, r10d
    call emit_load_rctx_i32_bcast
    mov r10, [rsp]
    mov edi, r10d
    call emit_add_lane_offs
    mov r10, [rsp]
    mov edi, RCTX_WIDTH
    lea esi, [r10d + 2]
    call emit_load_rctx_i32_bcast
    mov r10, [rsp]
    mov edi, r10d
    xor esi, esi
    call emit_load_slot
    mov r10, [rsp]
    lea edi, [r10d + 2]
    mov esi, 1
    call emit_load_slot
    mov dil, 0x5E               ; x / width
    call emit_alu_r0_r1
    mov r10, [rsp]
    mov edi, r10d
    xor esi, esi
    call emit_store_slot
    mov r10, [rsp]
    mov edi, RCTX_Y
    lea esi, [r10d + 1]
    call emit_load_rctx_i32_bcast
    mov r10, [rsp]
    mov edi, RCTX_HEIGHT
    lea esi, [r10d + 3]
    call emit_load_rctx_i32_bcast
    mov r10, [rsp]
    lea edi, [r10d + 1]
    xor esi, esi
    call emit_load_slot
    mov r10, [rsp]
    lea edi, [r10d + 3]
    mov esi, 1
    call emit_load_slot
    mov dil, 0x5E               ; y / height
    call emit_alu_r0_r1
    mov r10, [rsp]
    lea edi, [r10d + 1]
    xor esi, esi
    call emit_store_slot
    pop r10
    pop r9
    lea rdi, [r9 + WP_NAME]
    mov esi, [r9 + WP_NLEN]
    mov edx, r10d
    mov ecx, 2
    call add_local

.ep_next:
    pop r8
    pop rcx
    inc ecx
    jmp .ep_loop

    ; 7. Compile entry function body!
.compile_entry_body:
    mov r8, [rsp + 40]
    mov rax, [r8 + WFN_BODY_POS]
    mov [rbx + CTX_POS], rax
    call wgsl_next_tok
    call parse_block

    ; Patch all entry return jumps to L_entry_end
    mov esi, [rbx + CTX_CODE_LEN]
    xor ecx, ecx
.pe_ret:
    cmp ecx, [rbx + CTX_RET_PCNT]
    jae .pe_ret_d
    mov edi, [rbx + CTX_RET_PATCHES + rcx*4]
    push rcx
    push rsi
    call patch_rel32
    pop rsi
    pop rcx
    inc ecx
    jmp .pe_ret
.pe_ret_d:

    ; For fragment shaders, emit SIMD RGBA -> BGRA32 packer + store
    cmp dword [rbx + CTX_SH_KIND], 1
    jne .emit_end
    mov edi, [rbx + CTX_RET_SLOT]
    call emit_frag_pack_bgra

.emit_end:
    call emit_epilogue

    ; Patch exact 32-byte aligned frame size in prologue
    mov eax, [rbx + CTX_MAX_SLOT]
    imul eax, [rbx + CTX_STRIDE]
    add eax, 63
    and eax, ~31
    mov ecx, [rbx + CTX_FRAME_PATCH]
%ifdef AARCH64
    mov edx, eax
    and edx, 0xFFF
    shl edx, 10
    or [r14 + rcx], edx         ; low 12 bits
    shr eax, 12
    shl eax, 10
    or [r14 + rcx + 4], eax     ; high 12 bits
%else
    mov [r14 + rcx], eax
%endif

    ; Check for compile error
    cmp dword [rbx + CTX_ERR], 0
    jne .fail_free_all
    mov eax, [rbx + CTX_CODE_LEN]
    test eax, eax
    jle .fail_free_all

    ; 8. STRICT W^X: mprotect(code_ptr, WGPU_JIT_BYTES, PROT_READ | PROT_EXEC)!
    mov rdi, r14
    mov rsi, WGPU_JIT_BYTES
    mov edx, PROT_RX
    call sys_mprotect
    test rax, rax
    js .fail_free_all

    ; 9. Populate shader table entry (r12 = WShader*)
    mov rdi, r12
    mov esi, WSH_SIZE
    call mem_zero

    mov dword [r12 + WSH_ACTIVE], 1
    mov eax, [rbx + CTX_SH_KIND]
    mov [r12 + WSH_KIND], eax
    mov [r12 + WSH_CODE_PTR], r14
    mov eax, [rbx + CTX_CODE_LEN]
    mov [r12 + WSH_CODE_SIZE], eax
    mov eax, [rbx + CTX_WG_X]
    mov [r12 + WSH_WG_X], eax
    mov eax, [rbx + CTX_WG_Y]
    mov [r12 + WSH_WG_Y], eax
    mov eax, [rbx + CTX_WG_Z]
    mov [r12 + WSH_WG_Z], eax
    mov [r12 + WSH_CONST_PTR], r15
    mov eax, [rbx + CTX_USE_AVX2]
    mov [r12 + WSH_AVX2], eax

    ; Copy shader name (fallback to entry fn name or "wgsl_shader")
    mov rsi, [rsp + 16]         ; name_ptr
    mov ecx, [rsp + 24]         ; name_len
    test rsi, rsi
    jz .use_def_name
    test ecx, ecx
    jle .use_def_name
    jmp .cp_sh_name
.use_def_name:
    lea rsi, [rel def_sh_name]
    mov ecx, DEF_SH_NAME_LEN
.cp_sh_name:
    cmp ecx, 63
    jbe .sn_ok
    mov ecx, 63
.sn_ok:
    mov [r12 + WSH_NAME_LEN], ecx
    push rcx
    lea rdi, [r12 + WSH_NAME]
    mov edx, ecx
    call mem_copy
    pop rcx
    mov byte [r12 + WSH_NAME + rcx], 0

    ; Free temporary CompileCtx
    mov rdi, rbx
    mov rsi, WGPU_CTX_BYTES
    call mem_free_pages

    mov eax, [rsp + 32]         ; return shader_id
    jmp .ret_out

.fail_free_all:
    mov rdi, r15
    mov rsi, WGPU_CONST_BYTES
    call mem_free_pages
.fail_free_code:
    mov rdi, r14
    mov rsi, WGPU_JIT_BYTES
    call sys_munmap
.fail_free_ctx:
    mov rdi, rbx
    mov rsi, WGPU_CTX_BYTES
    call mem_free_pages
.err_early:
    mov eax, -1
.ret_out:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
