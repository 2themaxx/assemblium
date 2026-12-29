// Translated from src/render/webgpu.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/webgpu.asm - Pure x86-64 WebGPU Runtime + WGSL-to-AVX2/FMA W^X SIMD JIT Compiler
// Zero C, zero libc, zero Vulkan/Mesa/LLVM. Strict W^X (mmap PROT_RW -> emit -> mprotect PROT_RX).
//
// Architecture:
//   - Runtime CPUID + OSXSAVE + XGETBV gating:
//       * AVX2 + FMA active -> 8-wide 256-bit YMM SOA SIMD JIT (vfmadd231ps, vmulps, vaddps,
//         vsubps, vdivps, vsqrtps, vmaxps, vminps, vcmpps, vblendvps, vbroadcastss, vzeroupper)
//       * Fallback          -> 4-wide 128-bit XMM SSE2 SOA SIMD JIT
//   - Full WGSL lexer, parser, struct/binding resolver, helper fn inliner, SIMT lane masking
//     (if/else/for/while/break/return), vector swizzles, constructors, and 20+ builtins.

// ============================================================================
// Constants & Resource Limits
// ============================================================================

// Buffer table entry (32 bytes)

// Shader table entry (128 bytes)

// Pipeline table entry (16 bytes)

// Runtime execution context passed in rdi (saved in r12) to JIT shader (192 bytes, 32B aligned)

// Helper table indices

// CompileCtx layout (in 64 KB temporary mmap workspace, pointer in rbx)

// Struct table (8 structs * 576B = 4608B at offset 384)

// Global binding table (16 * 64B = 1024B at offset 5056)

// Function table (16 * 320B = 5120B at offset 6144)

// Local symbol table (96 * 48B = 4608B at offset 11264)

// Inlined helper call stack (8 * 160B = 1280B at offset 16384)

// Lexer Tokens

// ============================================================================
// Read-Only Data
// ============================================================================
.section .rodata, "a", %progbits
.balign 32
.balign 32
lane_offs_compute:
    .word 0x0, 0x3f800000, 0x40000000, 0x40400000, 0x40800000, 0x40a00000, 0x40c00000, 0x40e00000
lane_offs_frag:
    .word 0x3f000000, 0x3fc00000, 0x40200000, 0x40600000, 0x40900000, 0x40b00000, 0x40d00000, 0x40f00000
vec_abs_mask:
    .word 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff
    .word 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff
vec_sign_mask:
    .word 0x80000000, 0x80000000, 0x80000000, 0x80000000
    .word 0x80000000, 0x80000000, 0x80000000, 0x80000000

// Math constants for SIMD sin/cos/pow/floor
.balign 32
m_inv_2pi:
    .rept 8
    .word 0x3e22f983
    .endr
m_2pi:
    .rept 8
    .word 0x40c90fdb
    .endr
m_pi:
    .rept 8
    .word 0x40490fdb
    .endr
m_half_pi:
    .rept 8
    .word 0x3fc90fdb
    .endr
m_sin_c3:
    .rept 8
    .word 0xbe2aaaab
    .endr
m_sin_c5:
    .rept 8
    .word 0x3c088889
    .endr
m_sin_c7:
    .rept 8
    .word 0xb9500d01
    .endr
m_sin_c9:
    .rept 8
    .word 0x3638ef15
    .endr
m_one:
    .rept 8
    .word 0x3f800000
    .endr
m_half:
    .rept 8
    .word 0x3f000000
    .endr
m_zero:
    .rept 8
    .word 0x0
    .endr
m_eps_pow:
    .rept 8
    .word 0x2edbe6ff
    .endr
m_exp_lo:
    .rept 8
    .word 0xc2f00000
    .endr
m_exp_hi:
    .rept 8
    .word 0x42f00000
    .endr
m_log_c0:
    .rept 8
    .word 0x4038aa39
    .endr
m_log_c1:
    .rept 8
    .word 0x3f76411d
    .endr
m_log_c2:
    .rept 8
    .word 0x3f1237cb
    .endr
m_log_c3:
    .rept 8
    .word 0x3efcc99c
    .endr
m_exp2_c1:
    .rept 8
    .word 0x3f317295
    .endr
m_exp2_c2:
    .rept 8
    .word 0x3e75e776
    .endr
m_exp2_c3:
    .rept 8
    .word 0x3d64d0e6
    .endr
m_exp2_c4:
    .rept 8
    .word 0x3c129325
    .endr
m_exp2_c5:
    .rept 8
    .word 0x3af86540
    .endr
m_mant_mask:
    .rept 8
    .word 0x7fffff
    .endr
m_exp_127:
    .rept 8
    .word 0x3f800000
    .endr
m_i127:
    .rept 8
    .word 127
    .endr

.balign 8
d_ten:
    .xword 0x4024000000000000
d_tenth:
    .xword 0x3fb999999999999a

.balign 4
f32_zero:
    .word 0x0
f32_one:
    .word 0x3f800000
f32_neg_one:
    .word 0xbf800000
f32_two:
    .word 0x40000000
f32_three:
    .word 0x40400000
f32_half:
    .word 0x3f000000
f32_255:
    .word 0x437f0000
f32_eps:
    .word 0x358637bd

// Helper dispatch tables (AVX2 8-wide and SSE2 4-wide)
.balign 8
g_helper_tbl_avx2:
    .xword wgpu_sin_v8
    .xword wgpu_cos_v8
    .xword wgpu_pow_v8
    .xword wgpu_floor_v8
    .xword wgpu_storage_load_v8
    .xword wgpu_storage_store_v8

g_helper_tbl_sse2:
    .xword wgpu_sin_v4
    .xword wgpu_cos_v4
    .xword wgpu_pow_v4
    .xword wgpu_floor_v4
    .xword wgpu_storage_load_v4
    .xword wgpu_storage_store_v4

// Default shader name
def_sh_name:
    .ascii "wgsl_shader"
    .byte 0

// WGSL keywords & builtin strings
kw_struct:
    .ascii "struct"
kw_var:
    .ascii "var"
kw_let:
    .ascii "let"
kw_const:
    .ascii "const"
kw_fn:
    .ascii "fn"
kw_if:
    .ascii "if"
kw_else:
    .ascii "else"
kw_for:
    .ascii "for"
kw_while:
    .ascii "while"
kw_break:
    .ascii "break"
kw_return:
    .ascii "return"
kw_true:
    .ascii "true"
kw_false:
    .ascii "false"
kw_uniform:
    .ascii "uniform"
kw_storage:
    .ascii "storage"
kw_read:
    .ascii "read"
kw_read_write:
    .ascii "read_write"
kw_compute:
    .ascii "compute"
kw_fragment:
    .ascii "fragment"
kw_vertex:
    .ascii "vertex"
kw_workgroup_size:
    .ascii "workgroup_size"
kw_builtin:
    .ascii "builtin"
kw_location:
    .ascii "location"
kw_gid:
    .ascii "global_invocation_id"
kw_position:
    .ascii "position"
kw_lid:
    .ascii "local_invocation_id"
kw_wid:
    .ascii "workgroup_id"
kw_array:
    .ascii "array"
kw_f32:
    .ascii "f32"
kw_u32:
    .ascii "u32"
kw_i32:
    .ascii "i32"
kw_bool:
    .ascii "bool"
kw_vec2f:
    .ascii "vec2f"
kw_vec3f:
    .ascii "vec3f"
kw_vec4f:
    .ascii "vec4f"
kw_vec2:
    .ascii "vec2"
kw_vec3:
    .ascii "vec3"
kw_vec4:
    .ascii "vec4"

// Builtin function names
bi_length:
    .ascii "length"
bi_dot:
    .ascii "dot"
bi_normalize:
    .ascii "normalize"
bi_max:
    .ascii "max"
bi_min:
    .ascii "min"
bi_clamp:
    .ascii "clamp"
bi_abs:
    .ascii "abs"
bi_sqrt:
    .ascii "sqrt"
bi_sin:
    .ascii "sin"
bi_cos:
    .ascii "cos"
bi_mix:
    .ascii "mix"
bi_smoothstep:
    .ascii "smoothstep"
bi_select:
    .ascii "select"
bi_fract:
    .ascii "fract"
bi_floor:
    .ascii "floor"
bi_ceil:
    .ascii "ceil"
bi_reflect:
    .ascii "reflect"
bi_pow:
    .ascii "pow"
bi_cross:
    .ascii "cross"
bi_step:
    .ascii "step"
bi_fma:
    .ascii "fma"
bi_sign:
    .ascii "sign"
bi_distance:
    .ascii "distance"
bi_saturate:
    .ascii "saturate"

// ============================================================================
// Uninitialized State (.bss)
// ============================================================================
.section .bss, "aw", %nobits
.balign 32
.balign 16
g_cpu_checked:
    .skip 4
g_has_avx2:
    .skip 4
g_adapter_active:
    .skip 4
g_device_active:
    .skip 4

.balign 16
g_buffers:
    .skip 1024
.balign 16
g_shaders:
    .skip 2048
.balign 16
g_pipes:
    .skip 256
.balign 32
g_dummy_uniform:
    .skip 512    // zero-filled fallback uniform buffer

// ============================================================================
// Code (.text)
// ============================================================================
.section .text, "ax", %progbits
.balign 16

.global webgpu_reset
.global webgpu_has_avx2
.global webgpu_request_adapter
.global webgpu_request_device
.global webgpu_create_shader
.global webgpu_create_pipeline
.global webgpu_create_buffer
.global webgpu_write_buffer
.global webgpu_read_buffer
.global webgpu_dispatch
.global webgpu_present_canvas
.global webgpu_get_jit_count
.global webgpu_get_jit_entry

// ============================================================================
// 1. Runtime CPUID + OSXSAVE + XGETBV Detection
// ============================================================================
webgpu_has_avx2:
    adrp x16, g_cpu_checked
    ldr w14, [x16, :lo12:g_cpu_checked]
    cbnz w14, webgpu_has_avx2.cached
    str x19, [x28, #-8]!

// Check max basic CPUID leaf >= 7
    mov w8, #0
    bl __cpuid
    cmp w8, #7
    b.lo webgpu_has_avx2.no_avx2

// Leaf 1: require FMA (bit 12) + OSXSAVE (bit 27) + AVX (bit 28)
    mov w8, #1
    bl __cpuid
    movz w13, #0x1000
    movk w13, #0x1800, lsl #16
    and w3, w3, w13
    movz w13, #0x1000
    movk w13, #0x1800, lsl #16
    cmp w3, w13
    b.ne webgpu_has_avx2.no_avx2

// XGETBV(0): verify OS enabled XMM (bit 1) and YMM (bit 2) state
    mov w3, #0
    mov w8, #0
    mov w2, #0
    and w8, w8, #0x6
    cmp w8, #6
    b.ne webgpu_has_avx2.no_avx2

// Leaf 7, subleaf 0: require AVX2 (EBX bit 5)
    mov w8, #7
    mov w3, #0
    bl __cpuid
    tst w19, #0x20
    b.eq webgpu_has_avx2.no_avx2

    mov w14, #1
    adrp x16, g_has_avx2
    str w14, [x16, :lo12:g_has_avx2]
    mov w14, #1
    adrp x16, g_cpu_checked
    str w14, [x16, :lo12:g_cpu_checked]
    ldr x19, [x28], #8
    mov w8, #1
    return

webgpu_has_avx2.no_avx2:
    adrp x16, g_has_avx2
    str wzr, [x16, :lo12:g_has_avx2]
    mov w14, #1
    adrp x16, g_cpu_checked
    str w14, [x16, :lo12:g_cpu_checked]
    ldr x19, [x28], #8
    mov w8, #0
    return

webgpu_has_avx2.cached:
    adrp x16, g_has_avx2
    ldr w8, [x16, :lo12:g_has_avx2]
    return

// ============================================================================
// 2. Lifecycle, Adapter, Device, Buffers, Pipelines, JIT Inspection
// ============================================================================

webgpu_reset:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8

// Unmap all buffers
    adrp x19, g_buffers
    add x19, x19, :lo12:g_buffers
    mov w21, #0
webgpu_reset.free_bufs:
    cmp w21, #32    // cmp r12d, WGPU_MAX_BUFS
    b.hs webgpu_reset.free_shaders_init
    // cmp dword [rbx + WBUF_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, webgpu_reset.next_buf
    ldr x0, [x19, #8]    // mov rdi, [rbx + WBUF_PTR]
    ldr x1, [x19, #24]    // mov rsi, [rbx + WBUF_ALLOC]
    call mem_free_pages
webgpu_reset.next_buf:
    add x19, x19, #32    // add rbx, WBUF_SIZE
    add w21, w21, #1
    b webgpu_reset.free_bufs

webgpu_reset.free_shaders_init:
    adrp x19, g_shaders
    add x19, x19, :lo12:g_shaders
    mov w21, #0
webgpu_reset.free_shaders:
    cmp w21, #16    // cmp r12d, WGPU_MAX_SHADERS
    b.hs webgpu_reset.zero_all
    // cmp dword [rbx + WSH_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, webgpu_reset.next_sh
    ldr x0, [x19, #8]    // mov rdi, [rbx + WSH_CODE_PTR]
    cbz x0, webgpu_reset.free_sh_c
    mov w1, #0x10000    // mov rsi, WGPU_JIT_BYTES
    call sys_munmap
webgpu_reset.free_sh_c:
    ldr x0, [x19, #32]    // mov rdi, [rbx + WSH_CONST_PTR]
    cbz x0, webgpu_reset.next_sh
    mov w1, #4096    // mov rsi, WGPU_CONST_BYTES
    call mem_free_pages
webgpu_reset.next_sh:
    add x19, x19, #128    // add rbx, WSH_SIZE
    add w21, w21, #1
    b webgpu_reset.free_shaders

webgpu_reset.zero_all:
    adrp x0, g_buffers
    add x0, x0, :lo12:g_buffers
    mov w1, #1024    // mov esi, WGPU_MAX_BUFS * WBUF_SIZE
    call mem_zero
    adrp x0, g_shaders
    add x0, x0, :lo12:g_shaders
    mov w1, #2048    // mov esi, WGPU_MAX_SHADERS * WSH_SIZE
    call mem_zero
    adrp x0, g_pipes
    add x0, x0, :lo12:g_pipes
    mov w1, #256    // mov esi, WGPU_MAX_PIPES * WPIPE_SIZE
    call mem_zero
    adrp x16, g_adapter_active
    str wzr, [x16, :lo12:g_adapter_active]
    adrp x16, g_device_active
    str wzr, [x16, :lo12:g_device_active]

    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

webgpu_request_adapter:
    sub x28, x28, #8
    call webgpu_has_avx2
    mov w14, #1
    adrp x16, g_adapter_active
    str w14, [x16, :lo12:g_adapter_active]
    mov w8, #1
    add x28, x28, #8
    return

webgpu_request_device:
    cmp w0, #1
    b.ne webgpu_request_device.err
    adrp x16, g_adapter_active
    ldr w14, [x16, :lo12:g_adapter_active]
    cbz w14, webgpu_request_device.err
    mov w14, #1
    adrp x16, g_device_active
    str w14, [x16, :lo12:g_device_active]
    mov w8, #1
    return
webgpu_request_device.err:
    mov w8, #-1
    return

// webgpu_create_buffer(rdi=byte_size, esi=usage_flags) -> eax (0..31 or -1)
webgpu_create_buffer:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    cbz x0, webgpu_create_buffer.fail
    mov x13, #0x4000000    // cmp rdi, WGPU_MAX_BUF_BYTES
    cmp x0, x13
    b.hi webgpu_create_buffer.fail
    mov x21, x0
    mov w22, w1

    adrp x19, g_buffers
    add x19, x19, :lo12:g_buffers
    mov w3, #0
webgpu_create_buffer.find:
    cmp w3, #32    // cmp ecx, WGPU_MAX_BUFS
    b.hs webgpu_create_buffer.fail
    // cmp dword [rbx + WBUF_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, webgpu_create_buffer.got
    add x19, x19, #32    // add rbx, WBUF_SIZE
    add w3, w3, #1
    b webgpu_create_buffer.find
webgpu_create_buffer.got:
    str x3, [x28, #-8]!
// Allocate page-aligned size + 64B guard padding
    add x0, x21, #4096
    add x0, x0, #63
    and x0, x0, #0xfffffffffffff000
    str x0, [x28, #-8]!
    call mem_alloc_pages
    ldr x2, [x28], #8    // alloc_size
    ldr x3, [x28], #8    // slot_id
    cbz x8, webgpu_create_buffer.fail

    mov w14, #1    // mov dword [rbx + WBUF_ACTIVE], 1
    str w14, [x19]
    str w22, [x19, #4]    // mov [rbx + WBUF_USAGE], r13d
    str x8, [x19, #8]    // mov [rbx + WBUF_PTR], rax
    str x21, [x19, #16]    // mov [rbx + WBUF_SIZE_B], r12
    str x2, [x19, #24]    // mov [rbx + WBUF_ALLOC], rdx
    mov w8, w3
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
webgpu_create_buffer.fail:
    mov w8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// webgpu_write_buffer(edi=buf_id, rsi=offset, rdx=data_ptr, rcx=data_len) -> eax
webgpu_write_buffer:
    cmp w0, #32    // cmp edi, WGPU_MAX_BUFS
    b.hs webgpu_write_buffer.err
    cbz x2, webgpu_write_buffer.err
    mov w8, w0
    lsl x8, x8, #5
    adrp x4, g_buffers
    add x4, x4, :lo12:g_buffers
    add x4, x4, x8
    // cmp dword [r8 + WBUF_ACTIVE], 0
    ldr w14, [x4]
    cbz w14, webgpu_write_buffer.err
    mov x8, x1
    adds x8, x8, x3
    b.cs webgpu_write_buffer.err
    ldr x15, [x4, #16]    // cmp rax, [r8 + WBUF_SIZE_B]
    cmp x8, x15
    b.hi webgpu_write_buffer.err
    ldr x0, [x4, #8]    // mov rdi, [r8 + WBUF_PTR]
    add x0, x0, x1
    mov x1, x2
    mov x2, x3
    sub x28, x28, #8
    call mem_copy
    add x28, x28, #8
    mov w8, #0
    return
webgpu_write_buffer.err:
    mov w8, #-1
    return

// webgpu_read_buffer(edi=buf_id, rsi=offset, rdx=out_ptr, rcx=out_len) -> eax
webgpu_read_buffer:
    cmp w0, #32    // cmp edi, WGPU_MAX_BUFS
    b.hs webgpu_read_buffer.err
    cbz x2, webgpu_read_buffer.err
    mov w8, w0
    lsl x8, x8, #5
    adrp x4, g_buffers
    add x4, x4, :lo12:g_buffers
    add x4, x4, x8
    // cmp dword [r8 + WBUF_ACTIVE], 0
    ldr w14, [x4]
    cbz w14, webgpu_read_buffer.err
    mov x8, x1
    adds x8, x8, x3
    b.cs webgpu_read_buffer.err
    ldr x15, [x4, #16]    // cmp rax, [r8 + WBUF_SIZE_B]
    cmp x8, x15
    b.hi webgpu_read_buffer.err
    mov x0, x2
    ldr x8, [x4, #8]    // mov rax, [r8 + WBUF_PTR]
    add x8, x8, x1
    mov x1, x8
    mov x2, x3
    sub x28, x28, #8
    call mem_copy
    add x28, x28, #8
    mov w8, #0
    return
webgpu_read_buffer.err:
    mov w8, #-1
    return

// webgpu_create_pipeline(edi=shader_id, esi=kind) -> eax (0..15 or -1)
webgpu_create_pipeline:
    cmp w0, #16    // cmp edi, WGPU_MAX_SHADERS
    b.hs webgpu_create_pipeline.err
    mov w8, w0
    lsl x8, x8, #7
    adrp x4, g_shaders
    add x4, x4, :lo12:g_shaders
    add x4, x4, x8
    // cmp dword [r8 + WSH_ACTIVE], 0
    ldr w14, [x4]
    cbz w14, webgpu_create_pipeline.err
    adrp x5, g_pipes
    add x5, x5, :lo12:g_pipes
    mov w3, #0
webgpu_create_pipeline.find:
    cmp w3, #16    // cmp ecx, WGPU_MAX_PIPES
    b.hs webgpu_create_pipeline.err
    // cmp dword [r9 + WPIPE_ACTIVE], 0
    ldr w14, [x5]
    cbz w14, webgpu_create_pipeline.claim
    add x5, x5, #16    // add r9, WPIPE_SIZE
    add w3, w3, #1
    b webgpu_create_pipeline.find
webgpu_create_pipeline.claim:
    mov w14, #1    // mov dword [r9 + WPIPE_ACTIVE], 1
    str w14, [x5]
    str w0, [x5, #4]    // mov [r9 + WPIPE_SHADER_ID], edi
    str w1, [x5, #8]    // mov [r9 + WPIPE_KIND], esi
    mov w8, w3
    return
webgpu_create_pipeline.err:
    mov w8, #-1
    return

// webgpu_get_jit_count() -> eax
webgpu_get_jit_count:
    adrp x3, g_shaders
    add x3, x3, :lo12:g_shaders
    mov w8, #0
    mov w2, #0
webgpu_get_jit_count.loop:
    cmp w2, #16    // cmp edx, WGPU_MAX_SHADERS
    b.hs webgpu_get_jit_count.done
    // cmp dword [rcx + WSH_ACTIVE], 0
    ldr w14, [x3]
    cbz w14, webgpu_get_jit_count.next
    // cmp qword [rcx + WSH_CODE_PTR], 0
    ldr x14, [x3, #8]
    cbz x14, webgpu_get_jit_count.next
    add w8, w8, #1
webgpu_get_jit_count.next:
    add x3, x3, #128    // add rcx, WSH_SIZE
    add w2, w2, #1
    b webgpu_get_jit_count.loop
webgpu_get_jit_count.done:
    return

// webgpu_get_jit_entry(edi=index, rsi=out_jitinfo_64b) -> eax (1 valid, 0 invalid)
webgpu_get_jit_entry:
    cbz x1, webgpu_get_jit_entry.invalid
    cmp w0, #0
    b.mi webgpu_get_jit_entry.invalid
    adrp x3, g_shaders
    add x3, x3, :lo12:g_shaders
    mov w8, #0
    mov w2, #0
webgpu_get_jit_entry.loop:
    cmp w2, #16    // cmp edx, WGPU_MAX_SHADERS
    b.hs webgpu_get_jit_entry.invalid
    // cmp dword [rcx + WSH_ACTIVE], 0
    ldr w14, [x3]
    cbz w14, webgpu_get_jit_entry.next
    // cmp qword [rcx + WSH_CODE_PTR], 0
    ldr x14, [x3, #8]
    cbz x14, webgpu_get_jit_entry.next
    cmp w8, w0
    b.eq webgpu_get_jit_entry.found
    add w8, w8, #1
webgpu_get_jit_entry.next:
    add x3, x3, #128    // add rcx, WSH_SIZE
    add w2, w2, #1
    b webgpu_get_jit_entry.loop
webgpu_get_jit_entry.found:
    add x8, x3, #64    // lea rax, [rcx + WSH_NAME]
    str x8, [x1]    // mov [rsi + JITINFO_NAME_PTR], rax
    ldr w8, [x3, #56]    // mov eax, [rcx + WSH_NAME_LEN]
    str w8, [x1, #8]    // mov [rsi + JITINFO_NAME_LEN], eax
    ldr w8, [x3, #16]    // mov eax, [rcx + WSH_CODE_SIZE]
    str w8, [x1, #12]    // mov [rsi + JITINFO_CODE_SIZE], eax
    ldr x8, [x3, #8]    // mov rax, [rcx + WSH_CODE_PTR]
    str x8, [x1, #16]    // mov [rsi + JITINFO_CODE_PTR], rax
    ldr x8, [x3, #40]    // mov rax, [rcx + WSH_CALL_COUNT]
    str x8, [x1, #24]    // mov [rsi + JITINFO_CALL_COUNT], rax
    ldr x8, [x3, #48]    // mov rax, [rcx + WSH_LAST_US]
    str x8, [x1, #32]    // mov [rsi + JITINFO_LAST_US], rax
    mov w14, #5    // mov dword [rsi + JITINFO_PROT_FLAGS], PROT_RX
    str w14, [x1, #40]
    mov w14, #2    // mov dword [rsi + JITINFO_KIND], JITKIND_WGSL
    str w14, [x1, #44]
    str xzr, [x1, #48]    // mov qword [rsi + JITINFO_INTERP_US], 0
    mov w8, #1
    return
webgpu_get_jit_entry.invalid:
    mov w8, #0
    return

// ============================================================================
// 3. Pure-ASM SIMD Math & Buffer Runtime Helpers (AVX2 8-wide & SSE2 4-wide)
// ============================================================================

// wgpu_cos_v8(ymm0) -> ymm0
wgpu_cos_v8:
    brk #0x256
// fall through to wgpu_sin_v8

// wgpu_sin_v8(ymm0) -> ymm0  (accuracy < 1e-6 over all floats, AVX2/FMA 8-wide)
wgpu_sin_v8:
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256    // t in [-pi, pi]
    brk #0x256    // sign(t)
    brk #0x256    // |t|
    brk #0x256
    brk #0x256    // pi - |t|
    brk #0x256    // min(|t|, pi - |t|) in [0, pi/2]
    brk #0x256    // folded t in [-pi/2, pi/2]
    brk #0x256    // t^2
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256
    return

// wgpu_floor_v8(ymm0) -> ymm0
wgpu_floor_v8:
    brk #0x256
    return

// wgpu_pow_v8(ymm0=base, ymm1=exp) -> ymm0  (exp2(exp * log2(base)))
wgpu_pow_v8:
// Clamp base >= 1e-10
    brk #0x256
// Extract exponent e = (bits >> 23) - 127
    brk #0x256
    brk #0x256
    brk #0x256    // float(e)
// Extract mantissa m in [1.0, 2.0), u = (m - 1) / (m + 1)
    brk #0x256
    brk #0x256    // m
    brk #0x256    // m - 1
    brk #0x256    // m + 1
    brk #0x256    // u
    brk #0x256    // u^2
// log2(m) = u * (c0 + u^2*(c1 + u^2*(c2 + u^2*c3)))  (err < 1.7e-7)
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256    // log2(base) = e + u * poly
// z = clamp(exp * log2(base), -120, 120)
    brk #0x256
    brk #0x256
    brk #0x256
// k = floor(z), f = z - k in [0, 1)
    brk #0x256
    brk #0x256    // f
// 2^f polynomial
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256
// scale by 2^k = ((int(k) + 127) << 23)
    brk #0x256
    brk #0x256
    brk #0x256
    brk #0x256
    return

// wgpu_storage_load_v8(rdi=base_ptr, rsi=byte_size, ymm0=idx_f32) -> ymm0=vals
wgpu_storage_load_v8:
    sub x28, x28, #72
    brk #0x256    // indices
    cbz x0, wgpu_storage_load_v8.zero_out
    mov w3, #0
wgpu_storage_load_v8.loop:
    cmp w3, #8
    b.hs wgpu_storage_load_v8.done
    ldr s16, [x28, x3, lsl #2]
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s16
    tbnz w12, #31, .Lt1
    mov w8, #0x80000000
.Lt1:
    cmp w8, #0
    b.mi wgpu_storage_load_v8.oob
    sxtw x2, w8
    lsl x2, x2, #2
    add x4, x2, #4
    cmp x4, x1
    b.hi wgpu_storage_load_v8.oob
    ldr w8, [x0, x2]
    add x16, x28, x3, lsl #2
    str w8, [x16, #32]
    b wgpu_storage_load_v8.next
wgpu_storage_load_v8.oob:
    add x16, x28, x3, lsl #2
    str wzr, [x16, #32]
wgpu_storage_load_v8.next:
    add w3, w3, #1
    b wgpu_storage_load_v8.loop
wgpu_storage_load_v8.done:
    brk #0x256
    add x28, x28, #72
    return
wgpu_storage_load_v8.zero_out:
    brk #0x256
    add x28, x28, #72
    return

// wgpu_storage_store_v8(rdi=base_ptr, rsi=byte_size, ymm0=idx_f32, ymm1=vals, ymm2=mask)
wgpu_storage_store_v8:
    cbz x0, wgpu_storage_store_v8.ret_now
    sub x28, x28, #104
    brk #0x256    // indices
    brk #0x256    // values
    brk #0x256    // masks
    mov w3, #0
wgpu_storage_store_v8.loop:
    cmp w3, #8
    b.hs wgpu_storage_store_v8.done
    add x16, x28, x3, lsl #2
    ldr w8, [x16, #64]
    cmp w8, #0
    b.pl wgpu_storage_store_v8.next    // skip inactive lane
    ldr s16, [x28, x3, lsl #2]
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s16
    tbnz w12, #31, .Lt2
    mov w8, #0x80000000
.Lt2:
    cmp w8, #0
    b.mi wgpu_storage_store_v8.next
    sxtw x2, w8
    lsl x2, x2, #2
    add x4, x2, #4
    cmp x4, x1
    b.hi wgpu_storage_store_v8.next
    add x16, x28, x3, lsl #2
    ldr w8, [x16, #32]
    str w8, [x0, x2]
wgpu_storage_store_v8.next:
    add w3, w3, #1
    b wgpu_storage_store_v8.loop
wgpu_storage_store_v8.done:
    add x28, x28, #104
wgpu_storage_store_v8.ret_now:
    return

// --- SSE2 4-wide fallback helpers ---

wgpu_floor_v4:
    movi v17.4s, #0x4f, lsl #24
    fcmge v18.4s, v0.4s, v17.4s
    fcmeq v19.4s, v0.4s, v0.4s
    fcvtzs v1.4s, v0.4s
    orn v18.16b, v18.16b, v19.16b
    movi v17.4s, #0x80, lsl #24
    bit v1.16b, v17.16b, v18.16b
    scvtf v1.4s, v1.4s
    mov v2.16b, v0.16b
    fcmgt v2.4s, v1.4s, v2.4s    // mask where x < trunc(x)
    adrp x16, m_one
    ldr q16, [x16, :lo12:m_one]
    and v2.16b, v2.16b, v16.16b
    fsub v1.4s, v1.4s, v2.4s
    mov v0.16b, v1.16b
    return

wgpu_cos_v4:
    adrp x16, m_half_pi
    ldr q16, [x16, :lo12:m_half_pi]
    fadd v0.4s, v0.4s, v16.4s
// fall through to wgpu_sin_v4

wgpu_sin_v4:
    adrp x16, m_inv_2pi
    ldr q16, [x16, :lo12:m_inv_2pi]
    fmul v0.4s, v0.4s, v16.4s
// round to nearest: floor(x + 0.5)
    mov v1.16b, v0.16b
    adrp x16, m_half
    ldr q16, [x16, :lo12:m_half]
    fadd v1.4s, v1.4s, v16.4s
    movi v17.4s, #0x4f, lsl #24
    fcmge v18.4s, v1.4s, v17.4s
    fcmeq v19.4s, v1.4s, v1.4s
    fcvtzs v2.4s, v1.4s
    orn v18.16b, v18.16b, v19.16b
    movi v17.4s, #0x80, lsl #24
    bit v2.16b, v17.16b, v18.16b
    scvtf v2.4s, v2.4s
    mov v3.16b, v1.16b
    fcmgt v3.4s, v2.4s, v3.4s
    adrp x16, m_one
    ldr q16, [x16, :lo12:m_one]
    and v3.16b, v3.16b, v16.16b
    fsub v2.4s, v2.4s, v3.4s
    fsub v0.4s, v0.4s, v2.4s
    adrp x16, m_2pi
    ldr q16, [x16, :lo12:m_2pi]
    fmul v0.4s, v0.4s, v16.4s
    mov v3.16b, v0.16b
    adrp x16, vec_sign_mask
    ldr q16, [x16, :lo12:vec_sign_mask]
    and v3.16b, v3.16b, v16.16b
    adrp x16, vec_abs_mask
    ldr q16, [x16, :lo12:vec_abs_mask]
    and v0.16b, v0.16b, v16.16b
    adrp x16, m_pi
    ldr q1, [x16, :lo12:m_pi]
    fsub v1.4s, v1.4s, v0.4s
    fcmgt v17.4s, v1.4s, v0.4s
    bsl v17.16b, v0.16b, v1.16b
    mov v0.16b, v17.16b
    orr v0.16b, v0.16b, v3.16b
    mov v1.16b, v0.16b
    fmul v1.4s, v1.4s, v1.4s    // t^2
    adrp x16, m_sin_c9
    ldr q2, [x16, :lo12:m_sin_c9]
    fmul v2.4s, v2.4s, v1.4s
    adrp x16, m_sin_c7
    ldr q16, [x16, :lo12:m_sin_c7]
    fadd v2.4s, v2.4s, v16.4s
    fmul v2.4s, v2.4s, v1.4s
    adrp x16, m_sin_c5
    ldr q16, [x16, :lo12:m_sin_c5]
    fadd v2.4s, v2.4s, v16.4s
    fmul v2.4s, v2.4s, v1.4s
    adrp x16, m_sin_c3
    ldr q16, [x16, :lo12:m_sin_c3]
    fadd v2.4s, v2.4s, v16.4s
    fmul v2.4s, v2.4s, v1.4s
    adrp x16, m_one
    ldr q16, [x16, :lo12:m_one]
    fadd v2.4s, v2.4s, v16.4s
    fmul v0.4s, v0.4s, v2.4s
    return

wgpu_pow_v4:
    adrp x16, m_eps_pow
    ldr q16, [x16, :lo12:m_eps_pow]
    fcmgt v17.4s, v0.4s, v16.4s
    bsl v17.16b, v0.16b, v16.16b
    mov v0.16b, v17.16b
    mov v2.16b, v0.16b
    ushr v2.4s, v2.4s, #23
    adrp x16, m_i127
    ldr q16, [x16, :lo12:m_i127]
    sub v2.4s, v2.4s, v16.4s
    scvtf v2.4s, v2.4s
    mov v3.16b, v0.16b
    adrp x16, m_mant_mask
    ldr q16, [x16, :lo12:m_mant_mask]
    and v3.16b, v3.16b, v16.16b
    adrp x16, m_exp_127
    ldr q16, [x16, :lo12:m_exp_127]
    orr v3.16b, v3.16b, v16.16b
    mov v4.16b, v3.16b
    adrp x16, m_one
    ldr q16, [x16, :lo12:m_one]
    fsub v4.4s, v4.4s, v16.4s
    adrp x16, m_one
    ldr q16, [x16, :lo12:m_one]
    fadd v3.4s, v3.4s, v16.4s
    fdiv v4.4s, v4.4s, v3.4s    // u
    mov v5.16b, v4.16b
    fmul v5.4s, v5.4s, v5.4s    // u^2
    adrp x16, m_log_c3
    ldr q3, [x16, :lo12:m_log_c3]
    fmul v3.4s, v3.4s, v5.4s
    adrp x16, m_log_c2
    ldr q16, [x16, :lo12:m_log_c2]
    fadd v3.4s, v3.4s, v16.4s
    fmul v3.4s, v3.4s, v5.4s
    adrp x16, m_log_c1
    ldr q16, [x16, :lo12:m_log_c1]
    fadd v3.4s, v3.4s, v16.4s
    fmul v3.4s, v3.4s, v5.4s
    adrp x16, m_log_c0
    ldr q16, [x16, :lo12:m_log_c0]
    fadd v3.4s, v3.4s, v16.4s
    fmul v3.4s, v3.4s, v4.4s
    fadd v2.4s, v2.4s, v3.4s
    fmul v2.4s, v2.4s, v1.4s
    adrp x16, m_exp_lo
    ldr q16, [x16, :lo12:m_exp_lo]
    fcmgt v17.4s, v2.4s, v16.4s
    bsl v17.16b, v2.16b, v16.16b
    mov v2.16b, v17.16b
    adrp x16, m_exp_hi
    ldr q16, [x16, :lo12:m_exp_hi]
    fcmgt v17.4s, v16.4s, v2.4s
    bsl v17.16b, v2.16b, v16.16b
    mov v2.16b, v17.16b
    mov v5.16b, v2.16b    // preserve z across wgpu_floor_v4
    mov v0.16b, v2.16b
    call wgpu_floor_v4    // xmm0 = k
    mov v3.16b, v0.16b
    mov v4.16b, v5.16b
    fsub v4.4s, v4.4s, v3.4s    // f
    adrp x16, m_exp2_c5
    ldr q0, [x16, :lo12:m_exp2_c5]
    fmul v0.4s, v0.4s, v4.4s
    adrp x16, m_exp2_c4
    ldr q16, [x16, :lo12:m_exp2_c4]
    fadd v0.4s, v0.4s, v16.4s
    fmul v0.4s, v0.4s, v4.4s
    adrp x16, m_exp2_c3
    ldr q16, [x16, :lo12:m_exp2_c3]
    fadd v0.4s, v0.4s, v16.4s
    fmul v0.4s, v0.4s, v4.4s
    adrp x16, m_exp2_c2
    ldr q16, [x16, :lo12:m_exp2_c2]
    fadd v0.4s, v0.4s, v16.4s
    fmul v0.4s, v0.4s, v4.4s
    adrp x16, m_exp2_c1
    ldr q16, [x16, :lo12:m_exp2_c1]
    fadd v0.4s, v0.4s, v16.4s
    fmul v0.4s, v0.4s, v4.4s
    adrp x16, m_one
    ldr q16, [x16, :lo12:m_one]
    fadd v0.4s, v0.4s, v16.4s
    movi v17.4s, #0x4f, lsl #24
    fcmge v18.4s, v3.4s, v17.4s
    fcmeq v19.4s, v3.4s, v3.4s
    fcvtzs v3.4s, v3.4s
    orn v18.16b, v18.16b, v19.16b
    movi v17.4s, #0x80, lsl #24
    bit v3.16b, v17.16b, v18.16b
    adrp x16, m_i127
    ldr q16, [x16, :lo12:m_i127]
    add v3.4s, v3.4s, v16.4s
    shl v3.4s, v3.4s, #23
    fmul v0.4s, v0.4s, v3.4s
    return

wgpu_storage_load_v4:
    sub x28, x28, #40
    str q0, [x28]
    cbz x0, wgpu_storage_load_v4.zero_out
    mov w3, #0
wgpu_storage_load_v4.loop:
    cmp w3, #4
    b.hs wgpu_storage_load_v4.done
    ldr s16, [x28, x3, lsl #2]
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s16
    tbnz w12, #31, .Lt3
    mov w8, #0x80000000
.Lt3:
    cmp w8, #0
    b.mi wgpu_storage_load_v4.oob
    sxtw x2, w8
    lsl x2, x2, #2
    add x4, x2, #4
    cmp x4, x1
    b.hi wgpu_storage_load_v4.oob
    ldr w8, [x0, x2]
    add x16, x28, x3, lsl #2
    str w8, [x16, #16]
    b wgpu_storage_load_v4.next
wgpu_storage_load_v4.oob:
    add x16, x28, x3, lsl #2
    str wzr, [x16, #16]
wgpu_storage_load_v4.next:
    add w3, w3, #1
    b wgpu_storage_load_v4.loop
wgpu_storage_load_v4.done:
    ldr q0, [x28, #16]
    add x28, x28, #40
    return
wgpu_storage_load_v4.zero_out:
    movi v0.2d, #0
    add x28, x28, #40
    return

wgpu_storage_store_v4:
    cbz x0, wgpu_storage_store_v4.ret_now
    sub x28, x28, #56
    str q0, [x28]
    str q1, [x28, #16]
    str q2, [x28, #32]
    mov w3, #0
wgpu_storage_store_v4.loop:
    cmp w3, #4
    b.hs wgpu_storage_store_v4.done
    add x16, x28, x3, lsl #2
    ldr w8, [x16, #32]
    cmp w8, #0
    b.pl wgpu_storage_store_v4.next
    ldr s16, [x28, x3, lsl #2]
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s16
    tbnz w12, #31, .Lt4
    mov w8, #0x80000000
.Lt4:
    cmp w8, #0
    b.mi wgpu_storage_store_v4.next
    sxtw x2, w8
    lsl x2, x2, #2
    add x4, x2, #4
    cmp x4, x1
    b.hi wgpu_storage_store_v4.next
    add x16, x28, x3, lsl #2
    ldr w8, [x16, #16]
    str w8, [x0, x2]
wgpu_storage_store_v4.next:
    add w3, w3, #1
    b wgpu_storage_store_v4.loop
wgpu_storage_store_v4.done:
    add x28, x28, #56
wgpu_storage_store_v4.ret_now:
    return

// ============================================================================
// 4. Dispatch & Canvas Presentation Execution Drivers
// ============================================================================

// Helper: _init_run_ctx(rdi=rctx, rsi=shader_ptr, edx=uniform_buf_id, ecx=storage_buf_id, r8d=is_frag)
_init_run_ctx:
    stp x21, x19, [x28, #-16]!
    mov x19, x0    // rctx
    mov x21, x1    // shader*

// Uniform buffer (or dummy zero buffer)
    adrp x8, g_dummy_uniform
    add x8, x8, :lo12:g_dummy_uniform
    str x8, [x19]    // mov [rbx + RCTX_UNIFORM_PTR], rax
    mov x14, #512    // mov qword [rbx + RCTX_UNIFORM_SIZE], 512
    str x14, [x19, #8]
    cmp w2, #32    // cmp edx, WGPU_MAX_BUFS
    b.hs _init_run_ctx.u_done
    mov w8, w2
    lsl x8, x8, #5
    adrp x5, g_buffers
    add x5, x5, :lo12:g_buffers
    add x5, x5, x8
    // cmp dword [r9 + WBUF_ACTIVE], 0
    ldr w14, [x5]
    cbz w14, _init_run_ctx.u_done
    ldr x8, [x5, #8]    // mov rax, [r9 + WBUF_PTR]
    str x8, [x19]    // mov [rbx + RCTX_UNIFORM_PTR], rax
    ldr x8, [x5, #16]    // mov rax, [r9 + WBUF_SIZE_B]
    str x8, [x19, #8]    // mov [rbx + RCTX_UNIFORM_SIZE], rax
_init_run_ctx.u_done:

// Storage buffer
    str xzr, [x19, #16]    // mov qword [rbx + RCTX_STORAGE_PTR], 0
    str xzr, [x19, #24]    // mov qword [rbx + RCTX_STORAGE_SIZE], 0
    cmp w3, #32    // cmp ecx, WGPU_MAX_BUFS
    b.hs _init_run_ctx.s_done
    mov w8, w3
    lsl x8, x8, #5
    adrp x5, g_buffers
    add x5, x5, :lo12:g_buffers
    add x5, x5, x8
    // cmp dword [r9 + WBUF_ACTIVE], 0
    ldr w14, [x5]
    cbz w14, _init_run_ctx.s_done
    ldr x8, [x5, #8]    // mov rax, [r9 + WBUF_PTR]
    str x8, [x19, #16]    // mov [rbx + RCTX_STORAGE_PTR], rax
    ldr x8, [x5, #16]    // mov rax, [r9 + WBUF_SIZE_B]
    str x8, [x19, #24]    // mov [rbx + RCTX_STORAGE_SIZE], rax
_init_run_ctx.s_done:

// Helper table & const pool
    // cmp dword [r12 + WSH_AVX2], 0
    ldr w14, [x21, #60]
    cbz w14, _init_run_ctx.use_sse2_tbl
    adrp x8, g_helper_tbl_avx2
    add x8, x8, :lo12:g_helper_tbl_avx2
    b _init_run_ctx.tbl_ok
_init_run_ctx.use_sse2_tbl:
    adrp x8, g_helper_tbl_sse2
    add x8, x8, :lo12:g_helper_tbl_sse2
_init_run_ctx.tbl_ok:
    str x8, [x19, #64]    // mov [rbx + RCTX_HELPER_TBL], rax
    ldr x8, [x21, #32]    // mov rax, [r12 + WSH_CONST_PTR]
    str x8, [x19, #72]    // mov [rbx + RCTX_CONST_POOL], rax

// Copy lane offsets, abs mask, sign mask (32 bytes each using SSE2 2x16B)
    cbnz w4, _init_run_ctx.frag_lanes
    adrp x1, lane_offs_compute
    add x1, x1, :lo12:lane_offs_compute
    b _init_run_ctx.cp_lanes
_init_run_ctx.frag_lanes:
    adrp x1, lane_offs_frag
    add x1, x1, :lo12:lane_offs_frag
_init_run_ctx.cp_lanes:
    ldr q0, [x1]
    ldr q1, [x1, #16]
    str q0, [x19, #96]    // movups [rbx + RCTX_LANE_OFFS], xmm0
    str q1, [x19, #112]    // movups [rbx + RCTX_LANE_OFFS + 16], xmm1

    adrp x16, vec_abs_mask
    ldr q0, [x16, :lo12:vec_abs_mask]
    str q0, [x19, #128]    // movups [rbx + RCTX_ABS_MASK], xmm0
    str q0, [x19, #144]    // movups [rbx + RCTX_ABS_MASK + 16], xmm0

    adrp x16, vec_sign_mask
    ldr q0, [x16, :lo12:vec_sign_mask]
    str q0, [x19, #160]    // movups [rbx + RCTX_SIGN_MASK], xmm0
    str q0, [x19, #176]    // movups [rbx + RCTX_SIGN_MASK + 16], xmm0

    ldp x21, x19, [x28], #16
    return

// webgpu_dispatch(edi=pipeline_id, esi=wx, edx=wy, ecx=wz, r8d=uniform_buf_id, r9d=storage_buf_id) -> eax
webgpu_dispatch:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    and x28, x28, #0xffffffffffffffe0
    sub x28, x28, #256    // [rsp] = RunCtx (192B), [rsp+192..255] = locals

    cmp w0, #16    // cmp edi, WGPU_MAX_PIPES
    b.hs webgpu_dispatch.err
    mov w8, w0
    lsl x8, x8, #4
    adrp x9, g_pipes
    add x9, x9, :lo12:g_pipes
    add x9, x9, x8
    // cmp dword [r10 + WPIPE_ACTIVE], 0
    ldr w14, [x9]
    cbz w14, webgpu_dispatch.err
    ldr w8, [x9, #4]    // mov eax, [r10 + WPIPE_SHADER_ID]
    cmp w8, #16    // cmp eax, WGPU_MAX_SHADERS
    b.hs webgpu_dispatch.err
    lsl x8, x8, #7
    adrp x19, g_shaders
    add x19, x19, :lo12:g_shaders
    add x19, x19, x8
    // cmp dword [rbx + WSH_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, webgpu_dispatch.err
    // cmp qword [rbx + WSH_CODE_PTR], 0
    ldr x14, [x19, #8]
    cbz x14, webgpu_dispatch.err

// Clamp wx, wy, wz >= 1 and multiply by workgroup_size
    cmp w1, #0
    b.gt webgpu_dispatch.wx_ok
    mov w1, #1
webgpu_dispatch.wx_ok:
    cmp w2, #0
    b.gt webgpu_dispatch.wy_ok
    mov w2, #1
webgpu_dispatch.wy_ok:
    cmp w3, #0
    b.gt webgpu_dispatch.wz_ok
    mov w3, #1
webgpu_dispatch.wz_ok:
    ldr w14, [x19, #20]    // imul esi, [rbx + WSH_WG_X]
    mul w1, w14, w1
    ldr w14, [x19, #24]    // imul edx, [rbx + WSH_WG_Y]
    mul w2, w14, w2
    ldr w14, [x19, #28]    // imul ecx, [rbx + WSH_WG_Z]
    mul w3, w14, w3
    str w1, [x28, #40]    // mov [rsp + RCTX_WIDTH], esi
    str w2, [x28, #44]    // mov [rsp + RCTX_HEIGHT], edx
    str w3, [x28, #48]    // mov [rsp + RCTX_DEPTH], ecx

// Init RunCtx
    mov x0, x28
    mov x1, x19
    mov w2, w4
    mov w3, w5
    mov w4, #0    // compute mode
    call _init_run_ctx

    call sys_now_us
    str x8, [x28, #192]    // t0_us

    ldr x21, [x19, #8]    // mov r12, [rbx + WSH_CODE_PTR]
    mov w22, #4
    // cmp dword [rbx + WSH_AVX2], 0
    ldr w14, [x19, #60]
    cbz w14, webgpu_dispatch.lw_ok
    mov w22, #8
webgpu_dispatch.lw_ok:

    mov w23, #0    // z = 0
webgpu_dispatch.z_loop:
    ldr w15, [x28, #48]    // cmp r14d, [rsp + RCTX_DEPTH]
    cmp w23, w15
    b.hs webgpu_dispatch.done_exec
    str w23, [x28, #60]    // mov [rsp + RCTX_Z], r14d
    mov w24, #0    // y = 0
webgpu_dispatch.y_loop:
    ldr w15, [x28, #44]    // cmp r15d, [rsp + RCTX_HEIGHT]
    cmp w24, w15
    b.hs webgpu_dispatch.next_z
    str w24, [x28, #52]    // mov [rsp + RCTX_Y], r15d
    mov w8, #0
    str w8, [x28, #200]    // x = 0
webgpu_dispatch.x_loop:
    ldr w8, [x28, #200]
    ldr w15, [x28, #40]    // cmp eax, [rsp + RCTX_WIDTH]
    cmp w8, w15
    b.hs webgpu_dispatch.next_y
    str w8, [x28, #56]    // mov [rsp + RCTX_X_START], eax
    mov x0, x28
    callr x21
    ldr w14, [x28, #200]
    add w14, w14, w22
    str w14, [x28, #200]
    b webgpu_dispatch.x_loop
webgpu_dispatch.next_y:
    add w24, w24, #1
    b webgpu_dispatch.y_loop
webgpu_dispatch.next_z:
    add w23, w23, #1
    b webgpu_dispatch.z_loop

webgpu_dispatch.done_exec:
    call sys_now_us
    ldr x15, [x28, #192]
    sub x8, x8, x15
    str x8, [x19, #48]    // mov [rbx + WSH_LAST_US], rax
    ldr x14, [x19, #40]    // inc qword [rbx + WSH_CALL_COUNT]
    add x14, x14, #1
    str x14, [x19, #40]
    mov w8, #0
    b webgpu_dispatch.ret_out

webgpu_dispatch.err:
    mov w8, #-1
webgpu_dispatch.ret_out:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// webgpu_present_canvas(edi=pipeline_id, esi=canvas_id, edx=uniform_buf_id) -> eax
webgpu_present_canvas:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    and x28, x28, #0xffffffffffffffe0
    sub x28, x28, #320    // [rsp]=RunCtx(192B), [rsp+192]=tail_buf(32B), [rsp+224..]=locals

    cmp w0, #16    // cmp edi, WGPU_MAX_PIPES
    b.hs webgpu_present_canvas.err
    mov w8, w0
    lsl x8, x8, #4
    adrp x9, g_pipes
    add x9, x9, :lo12:g_pipes
    add x9, x9, x8
    // cmp dword [r10 + WPIPE_ACTIVE], 0
    ldr w14, [x9]
    cbz w14, webgpu_present_canvas.err
    ldr w8, [x9, #4]    // mov eax, [r10 + WPIPE_SHADER_ID]
    cmp w8, #16    // cmp eax, WGPU_MAX_SHADERS
    b.hs webgpu_present_canvas.err
    lsl x8, x8, #7
    adrp x19, g_shaders
    add x19, x19, :lo12:g_shaders
    add x19, x19, x8
    // cmp dword [rbx + WSH_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, webgpu_present_canvas.err
    // cmp qword [rbx + WSH_CODE_PTR], 0
    ldr x14, [x19, #8]
    cbz x14, webgpu_present_canvas.err

    str w2, [x28, #224]    // save uniform_buf_id

// Query canvas info: canvas_get_info(canvas_id, &pixels, &w, &h)
    mov w0, w1
    add x1, x28, #232    // pixels_ptr
    add x2, x28, #240    // width
    add x3, x28, #244    // height
    call canvas_get_info
    cbz w8, webgpu_present_canvas.err

    ldr w8, [x28, #240]    // w
    ldr w3, [x28, #244]    // h
    cmp w8, #0
    b.le webgpu_present_canvas.err
    cmp w3, #0
    b.le webgpu_present_canvas.err
    str w8, [x28, #40]    // mov [rsp + RCTX_WIDTH], eax
    str w3, [x28, #44]    // mov [rsp + RCTX_HEIGHT], ecx
    mov w14, #1    // mov dword [rsp + RCTX_DEPTH], 1
    str w14, [x28, #48]
    str wzr, [x28, #60]    // mov dword [rsp + RCTX_Z], 0

// Init RunCtx (fragment mode)
    mov x0, x28
    mov x1, x19
    ldr w2, [x28, #224]    // uniform_buf_id
    mov w3, #-1    // no storage buf
    mov w4, #1    // fragment mode
    call _init_run_ctx

    call sys_now_us
    str x8, [x28, #248]    // t0_us

    ldr x21, [x19, #8]    // mov r12, [rbx + WSH_CODE_PTR]
    mov w22, #4
    // cmp dword [rbx + WSH_AVX2], 0
    ldr w14, [x19, #60]
    cbz w14, webgpu_present_canvas.lw_ok
    mov w22, #8
webgpu_present_canvas.lw_ok:

    ldr x23, [x28, #232]    // row_ptr = pixels
    mov w24, #0    // y = 0
webgpu_present_canvas.row_loop:
    ldr w15, [x28, #44]    // cmp r15d, [rsp + RCTX_HEIGHT]
    cmp w24, w15
    b.hs webgpu_present_canvas.done_render
    str w24, [x28, #52]    // mov [rsp + RCTX_Y], r15d

    mov w8, #0
    str w8, [x28, #256]    // x = 0
webgpu_present_canvas.col_loop:
    ldr w8, [x28, #256]
    ldr w3, [x28, #40]    // mov ecx, [rsp + RCTX_WIDTH]
    cmp w8, w3
    b.hs webgpu_present_canvas.next_row
    str w8, [x28, #56]    // mov [rsp + RCTX_X_START], eax

    sub w3, w3, w8    // remaining pixels in row
    cmp w3, w22
    b.lo webgpu_present_canvas.tail_chunk

// Fast direct 8-px (or 4-px) write straight into canvas BGRA row
    add x2, x23, x8, lsl #2
    str x2, [x28, #32]    // mov [rsp + RCTX_DST_PTR], rdx
    mov x0, x28
    callr x21
    ldr w14, [x28, #256]
    add w14, w14, w22
    str w14, [x28, #256]
    b webgpu_present_canvas.col_loop

webgpu_present_canvas.tail_chunk:
// Safe right-edge bounce buffer for width % lane_w != 0
    str w3, [x28, #260]    // rem
    add x2, x28, #192
    str x2, [x28, #32]    // mov [rsp + RCTX_DST_PTR], rdx
    mov x0, x28
    callr x21
    ldr w8, [x28, #256]
    add x0, x23, x8, lsl #2
    add x1, x28, #192
    ldr w3, [x28, #260]
    lsl w3, w3, #2
    mov w2, w3
    call mem_copy
// End of row reached

webgpu_present_canvas.next_row:
    ldr w8, [x28, #40]    // mov eax, [rsp + RCTX_WIDTH]
    lsl x8, x8, #2
    add x23, x23, x8
    add w24, w24, #1
    b webgpu_present_canvas.row_loop

webgpu_present_canvas.done_render:
    call sys_now_us
    ldr x15, [x28, #248]
    sub x8, x8, x15
    str x8, [x19, #48]    // mov [rbx + WSH_LAST_US], rax
    ldr x14, [x19, #40]    // inc qword [rbx + WSH_CALL_COUNT]
    add x14, x14, #1
    str x14, [x19, #40]
    mov w8, #0
    b webgpu_present_canvas.ret_out

webgpu_present_canvas.err:
    mov w8, #-1
webgpu_present_canvas.ret_out:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// 5. Machine-Code Emission Primitives (AVX2/FMA 8-wide & SSE2 4-wide)
//    All emitters expect rbx = CompileCtx*.
// ============================================================================

ce_b1:
    ldr w3, [x19, #64]    // mov ecx, [rbx + CTX_CODE_LEN]
    mov w13, #64512    // cmp ecx, WGPU_JIT_LIMIT
    cmp w3, w13
    b.hs ce_b1.err
    ldr x2, [x19, #56]    // mov rdx, [rbx + CTX_CODE_PTR]
    strb w8, [x2, x3]
    add w3, w3, #1
    str w3, [x19, #64]    // mov [rbx + CTX_CODE_LEN], ecx
    return
ce_b1.err:
    mov w14, #1    // mov dword [rbx + CTX_ERR], 1
    str w14, [x19, #28]
    return

ce_b2:
    ldr w3, [x19, #64]    // mov ecx, [rbx + CTX_CODE_LEN]
    mov w13, #64512    // cmp ecx, WGPU_JIT_LIMIT
    cmp w3, w13
    b.hs ce_b2.err
    ldr x2, [x19, #56]    // mov rdx, [rbx + CTX_CODE_PTR]
    strh w8, [x2, x3]
    add w3, w3, #2
    str w3, [x19, #64]    // mov [rbx + CTX_CODE_LEN], ecx
    return
ce_b2.err:
    mov w14, #1    // mov dword [rbx + CTX_ERR], 1
    str w14, [x19, #28]
    return

ce_b4:
    ldr w3, [x19, #64]    // mov ecx, [rbx + CTX_CODE_LEN]
    mov w13, #64512    // cmp ecx, WGPU_JIT_LIMIT
    cmp w3, w13
    b.hs ce_b4.err
    ldr x2, [x19, #56]    // mov rdx, [rbx + CTX_CODE_PTR]
    str w8, [x2, x3]
    add w3, w3, #4
    str w3, [x19, #64]    // mov [rbx + CTX_CODE_LEN], ecx
    return
ce_b4.err:
    mov w14, #1    // mov dword [rbx + CTX_ERR], 1
    str w14, [x19, #28]
    return

// arm64 shader code: 4 lanes in v0-v3 (r0-r3), v16 is scratch, slots at
// [x28 + slot*16], x21 = RunCtx, x22 = uniforms, x23 = storage, x24 = constants.

// ce_words(rsi=code, ecx=bytes): append whole instructions
ce_words:
    lsr w3, w3, #2
    mov w0, w3
ce_words.next:
    ldr w8, [x1]
    add x1, x1, #4
    call ce_b4
    subs w0, w0, #1
    b.ne ce_words.next
    return

// alloc_slots(edi=count) -> eax=base_slot
alloc_slots:
    ldr w8, [x19, #92]    // mov eax, [rbx + CTX_NEXT_SLOT]
    add w3, w8, w0
    cmp w3, #2000
    b.hs alloc_slots.err
    str w3, [x19, #92]    // mov [rbx + CTX_NEXT_SLOT], ecx
    ldr w15, [x19, #96]    // cmp ecx, [rbx + CTX_MAX_SLOT]
    cmp w3, w15
    b.ls alloc_slots.ok
    str w3, [x19, #96]    // mov [rbx + CTX_MAX_SLOT], ecx
alloc_slots.ok:
    return
alloc_slots.err:
    mov w14, #1    // mov dword [rbx + CTX_ERR], 1
    str w14, [x19, #28]
    mov w8, #0
    return

// add_const_f32(edi=f32_bits) -> eax=byte_offset in const_pool
add_const_f32:
    ldr x4, [x19, #80]    // mov r8, [rbx + CTX_CONST_PTR]
    ldr w3, [x19, #88]    // mov ecx, [rbx + CTX_CONST_CNT]
    mov w8, #0
add_const_f32.scan:
    cmp w8, w3
    b.hs add_const_f32.append
    ldr w14, [x4, x8, lsl #2]
    cmp w14, w0
    b.eq add_const_f32.hit
    add w8, w8, #1
    b add_const_f32.scan
add_const_f32.append:
    cmp w3, #1020    // cmp ecx, WGPU_MAX_CONSTS
    b.hs add_const_f32.full
    str w0, [x4, x3, lsl #2]
    mov w8, w3
    add w3, w3, #1
    str w3, [x19, #88]    // mov [rbx + CTX_CONST_CNT], ecx
add_const_f32.hit:
    lsl w8, w8, #2
    return
add_const_f32.full:
    mov w14, #1    // mov dword [rbx + CTX_ERR], 1
    str w14, [x19, #28]
    mov w8, #0
    return

// emit_load_slot(edi=slot, esi=reg 0..3): vmovups ymm_reg, [rsp + slot*stride]
// ldr qR, [x28, #slot*16]
emit_load_slot:
    lsl w0, w0, #10
    add w8, w0, w1
    movz w13, #0x380
    movk w13, #0x3dc0, lsl #16
    orr w8, w8, w13
    b ce_b4

// emit_store_slot(edi=slot, esi=reg 0..3): vmovups [rsp + slot*stride], ymm_reg
// str qR, [x28, #slot*16]
emit_store_slot:
    lsl w0, w0, #10
    add w8, w0, w1
    movz w13, #0x380
    movk w13, #0x3d80, lsl #16
    orr w8, w8, w13
    b ce_b4

// emit_bcast_const(edi=f32_bits, esi=dst_slot): broadcast float constant into dst_slot
emit_bcast_const:
    str x1, [x28, #-8]!
    call add_const_f32
    lsl w8, w8, #8    // offset/4 in bits 10-21
    movz w13, #0x300    // ldr s0, [x24, #offset]
    movk w13, #0xbd40, lsl #16
    orr w8, w8, w13
    call ce_b4
    .pushsection .rodata
    .balign 4
    .word .La64_1_end - .La64_1
.La64_1:
      dup v0.4s, v0.s[0]
.La64_1_end:
    .popsection
    adrp x1, .La64_1
    add x1, x1, :lo12:.La64_1
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    ldr x0, [x28], #8
    mov w1, #0
    b emit_store_slot
// vbroadcastss ymm0, [r15 + disp32]: C4 C2 7D 18 87 <disp32>
// movss xmm0, [r15 + disp32]: F3 41 0F 10 87 <disp32>; shufps xmm0, xmm0, 0: 0F C6 C0 00

// emit_bcast_uniform(edi=byte_off, esi=dst_slot): broadcast float [r13 + off] -> dst_slot
emit_bcast_uniform:
    str x1, [x28, #-8]!
    mov w8, w0
    lsl w8, w8, #8    // offset/4 in bits 10-21
    movz w13, #0x2c0    // ldr s0, [x22, #offset]
    movk w13, #0xbd40, lsl #16
    orr w8, w8, w13
    call ce_b4
    .pushsection .rodata
    .balign 4
    .word .La64_2_end - .La64_2
.La64_2:
      dup v0.4s, v0.s[0]
.La64_2_end:
    .popsection
    adrp x1, .La64_2
    add x1, x1, :lo12:.La64_2
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    ldr x0, [x28], #8
    mov w1, #0
    b emit_store_slot
// vbroadcastss ymm0, [r13 + disp32]: C4 C2 7D 18 85 <disp32>
// movss xmm0, [r13 + disp32]: F3 41 0F 10 85 <disp32>; shufps xmm0, xmm0, 0

// emit_alu_r0_r1(dil=opcode): 0x58=add, 0x5C=sub, 0x59=mul, 0x5E=div,
//   0x5F=max, 0x5D=min, 0x54=and, 0x55=andn, 0x56=or, 0x57=xor
// r1 when either lane is NaN, like maxps/minps
emit_alu_r0_r1:
    and w14, w0, #0xff
    cmp w14, #95
    b.eq emit_alu_r0_r1.max
    and w14, w0, #0xff
    cmp w14, #93
    b.eq emit_alu_r0_r1.min
    movz w8, #0xd400    // fadd v0.4s, v0.4s, v1.4s
    movk w8, #0x4e21, lsl #16
    and w14, w0, #0xff
    cmp w14, #88
    b.eq emit_alu_r0_r1.op
    movz w8, #0xd400    // fsub v0.4s, v0.4s, v1.4s
    movk w8, #0x4ea1, lsl #16
    and w14, w0, #0xff
    cmp w14, #92
    b.eq emit_alu_r0_r1.op
    movz w8, #0xdc00    // fmul v0.4s, v0.4s, v1.4s
    movk w8, #0x6e21, lsl #16
    and w14, w0, #0xff
    cmp w14, #89
    b.eq emit_alu_r0_r1.op
    movz w8, #0xfc00    // fdiv v0.4s, v0.4s, v1.4s
    movk w8, #0x6e21, lsl #16
    and w14, w0, #0xff
    cmp w14, #94
    b.eq emit_alu_r0_r1.op
    movz w8, #0x1c00    // and v0.16b, v0.16b, v1.16b
    movk w8, #0x4e21, lsl #16
    and w14, w0, #0xff
    cmp w14, #84
    b.eq emit_alu_r0_r1.op
    movz w8, #0x1c20    // bic v0.16b, v1.16b, v0.16b
    movk w8, #0x4e60, lsl #16
    and w14, w0, #0xff
    cmp w14, #85
    b.eq emit_alu_r0_r1.op
    movz w8, #0x1c00    // orr v0.16b, v0.16b, v1.16b
    movk w8, #0x4ea1, lsl #16
    and w14, w0, #0xff
    cmp w14, #86
    b.eq emit_alu_r0_r1.op
    movz w8, #0x1c00    // eor v0.16b, v0.16b, v1.16b
    movk w8, #0x6e21, lsl #16
emit_alu_r0_r1.op:
    b ce_b4
emit_alu_r0_r1.max:
    .pushsection .rodata
    .balign 4
    .word .La64_3_end - .La64_3
.La64_3:
      fcmgt v16.4s, v0.4s, v1.4s
      bif v0.16b, v1.16b, v16.16b
.La64_3_end:
    .popsection
    adrp x1, .La64_3
    add x1, x1, :lo12:.La64_3
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
emit_alu_r0_r1.min:
    .pushsection .rodata
    .balign 4
    .word .La64_4_end - .La64_4
.La64_4:
      fcmgt v16.4s, v1.4s, v0.4s
      bif v0.16b, v1.16b, v16.16b
.La64_4_end:
    .popsection
    adrp x1, .La64_4
    add x1, x1, :lo12:.La64_4
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return

// emit_sqrt_r0(): vsqrtps ymm0, ymm0 / sqrtps xmm0, xmm0
emit_sqrt_r0:
    .pushsection .rodata
    .balign 4
    .word .La64_5_end - .La64_5
.La64_5:
      fsqrt v0.4s, v0.4s
.La64_5_end:
    .popsection
    adrp x1, .La64_5
    add x1, x1, :lo12:.La64_5
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return

// emit_fma_r0_r1_r2(): r0 = r1 * r2 + r0
emit_fma_r0_r1_r2:
    .pushsection .rodata
    .balign 4
    .word .La64_6_end - .La64_6
.La64_6:
      fmla v0.4s, v1.4s, v2.4s
.La64_6_end:
    .popsection
    adrp x1, .La64_6
    add x1, x1, :lo12:.La64_6
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
// vfmadd231ps ymm0, ymm1, ymm2: C4 E2 75 B8 C2
// mulps xmm1, xmm2 (0F 59 CA); addps xmm0, xmm1 (0F 58 C1)

// emit_cmp_r0_r1(dil=imm8): 0=EQ, 1=LT, 2=LE, 4=NEQ
emit_cmp_r0_r1:
    and w14, w0, #0xff
    cmp w14, #1
    b.eq emit_cmp_r0_r1.lt
    and w14, w0, #0xff
    cmp w14, #2
    b.eq emit_cmp_r0_r1.le
    and w14, w0, #0xff
    cmp w14, #4
    b.eq emit_cmp_r0_r1.ne
    .pushsection .rodata
    .balign 4
    .word .La64_7_end - .La64_7
.La64_7:
      fcmeq v0.4s, v0.4s, v1.4s
.La64_7_end:
    .popsection
    adrp x1, .La64_7
    add x1, x1, :lo12:.La64_7
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
emit_cmp_r0_r1.lt:
    .pushsection .rodata
    .balign 4
    .word .La64_8_end - .La64_8
.La64_8:
      fcmgt v0.4s, v1.4s, v0.4s
.La64_8_end:
    .popsection
    adrp x1, .La64_8
    add x1, x1, :lo12:.La64_8
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
emit_cmp_r0_r1.le:
    .pushsection .rodata
    .balign 4
    .word .La64_9_end - .La64_9
.La64_9:
      fcmge v0.4s, v1.4s, v0.4s
.La64_9_end:
    .popsection
    adrp x1, .La64_9
    add x1, x1, :lo12:.La64_9
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
emit_cmp_r0_r1.ne:
    .pushsection .rodata
    .balign 4
    .word .La64_10_end - .La64_10
.La64_10:
      fcmeq v0.4s, v0.4s, v1.4s
      mvn v0.16b, v0.16b
.La64_10_end:
    .popsection
    adrp x1, .La64_10
    add x1, x1, :lo12:.La64_10
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return

// emit_blend_r0_r1_r2(): r0 = r2 ? r1 : r0
emit_blend_r0_r1_r2:
    .pushsection .rodata
    .balign 4
    .word .La64_11_end - .La64_11
.La64_11:
      bit v0.16b, v1.16b, v2.16b
.La64_11_end:
    .popsection
    adrp x1, .La64_11
    add x1, x1, :lo12:.La64_11
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
// vblendvps ymm0, ymm0, ymm1, ymm2: C4 E3 7D 4A C1 20
// andps xmm1, xmm2 (0F 54 CA); andnps xmm2, xmm0 (0F 55 D0);
// movaps xmm0, xmm1 (0F 28 C1); orps xmm0, xmm2 (0F 56 C2)

// emit_floor_r0(): vroundps ymm0, ymm0, 1 (AVX2) or call helper H_FLOOR (SSE2)
emit_floor_r0:
    .pushsection .rodata
    .balign 4
    .word .La64_12_end - .La64_12
.La64_12:
      frintm v0.4s, v0.4s
.La64_12_end:
    .popsection
    adrp x1, .La64_12
    add x1, x1, :lo12:.La64_12
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return

// emit_movmsk_r0_eax(): vmovmskps eax, ymm0 / movmskps eax, xmm0
// w8 != 0 when any lane has its sign bit set (only tested against zero)
emit_movmsk_r0_eax:
    .pushsection .rodata
    .balign 4
    .word .La64_13_end - .La64_13
.La64_13:
      cmlt v16.4s, v0.4s, #0
      umaxv s16, v16.4s
      fmov w8, s16
.La64_13_end:
    .popsection
    adrp x1, .La64_13
    add x1, x1, :lo12:.La64_13
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return

// emit_all_ones_slot(edi=dst_slot)
emit_all_ones_slot:
    str x0, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_14_end - .La64_14
.La64_14:
      movi v0.16b, #255
.La64_14_end:
    .popsection
    adrp x1, .La64_14
    add x1, x1, :lo12:.La64_14
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    ldr x0, [x28], #8
    mov w1, #0
    b emit_store_slot
// vpcmpeqd ymm0, ymm0, ymm0: C5 FD 76 C0
// pcmpeqd xmm0, xmm0: 66 0F 76 C0

// emit_zero_slot(edi=dst_slot)
emit_zero_slot:
    str x0, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_15_end - .La64_15
.La64_15:
      movi v0.2d, #0
.La64_15_end:
    .popsection
    adrp x1, .La64_15
    add x1, x1, :lo12:.La64_15
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    ldr x0, [x28], #8
    mov w1, #0
    b emit_store_slot

// emit_call_helper(edi=helper_idx): mov rax, [r12 + RCTX_HELPER_TBL]; call [rax + idx*8]
emit_call_helper:
    str x0, [x28, #-8]!
    .pushsection .rodata
    .balign 4
    .word .La64_16_end - .La64_16
.La64_16:
      ldr x16, [x21, #64]
.La64_16_end:
    .popsection
    adrp x1, .La64_16
    add x1, x1, :lo12:.La64_16
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    ldr x8, [x28], #8
    lsl w8, w8, #10
    movz w13, #0x210    // ldr x16, [x16, #idx*8]
    movk w13, #0xf940, lsl #16
    orr w8, w8, w13
    call ce_b4
    .pushsection .rodata
    .balign 4
    .word .La64_17_end - .La64_17
.La64_17:
      adr x30, .+12
      str x30, [x28, #-8]!
      blr x16
.La64_17_end:
    .popsection
    adrp x1, .La64_17
    add x1, x1, :lo12:.La64_17
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
// mov rax, [r12 + 64]: 49 8B 44 24 40
// call [rax + idx*8]: FF 50 <idx*8>

// emit_abs_r0(): vandps ymm0, ymm0, [r12 + RCTX_ABS_MASK]
emit_abs_r0:
    .pushsection .rodata
    .balign 4
    .word .La64_18_end - .La64_18
.La64_18:
      fabs v0.4s, v0.4s
.La64_18_end:
    .popsection
    adrp x1, .La64_18
    add x1, x1, :lo12:.La64_18
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return

// emit_neg_r0(): vxorps ymm0, ymm0, [r12 + RCTX_SIGN_MASK]
emit_neg_r0:
    .pushsection .rodata
    .balign 4
    .word .La64_19_end - .La64_19
.La64_19:
      fneg v0.4s, v0.4s
.La64_19_end:
    .popsection
    adrp x1, .La64_19
    add x1, x1, :lo12:.La64_19
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return

// emit_load_rctx_i32_bcast(edi=rctx_off, esi=dst_slot): load dword [r12 + off], cvtsi2ss, bcast
emit_load_rctx_i32_bcast:
    str x1, [x28, #-8]!
    mov w8, w0
    lsl w8, w8, #8
    movz w13, #0x2a0    // ldr s0, [x21, #off]
    movk w13, #0xbd40, lsl #16
    orr w8, w8, w13
    call ce_b4
    .pushsection .rodata
    .balign 4
    .word .La64_20_end - .La64_20
.La64_20:
      dup v0.4s, v0.s[0]
      scvtf v0.4s, v0.4s
.La64_20_end:
    .popsection
    adrp x1, .La64_20
    add x1, x1, :lo12:.La64_20
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    ldr x0, [x28], #8
    mov w1, #0
    b emit_store_slot
// mov eax, [r12 + off]: 41 8B 44 24 <off>
// vcvtsi2ss xmm0, xmm0, eax: C5 FA 2A C0
// vbroadcastss ymm0, xmm0: C4 E2 7D 18 C0
// cvtsi2ss xmm0, eax: F3 0F 2A C0; shufps xmm0, xmm0, 0: 0F C6 C0 00

// emit_add_lane_offs(edi=slot): slot += [r12 + RCTX_LANE_OFFS]
emit_add_lane_offs:
    str x0, [x28, #-8]!
    mov w1, #0
    call emit_load_slot
    .pushsection .rodata
    .balign 4
    .word .La64_21_end - .La64_21
.La64_21:
      ldr q16, [x21, #96]
      fadd v0.4s, v0.4s, v16.4s
.La64_21_end:
    .popsection
    adrp x1, .La64_21
    add x1, x1, :lo12:.La64_21
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    ldr x0, [x28], #8
    mov w1, #0
    b emit_store_slot
// vaddps ymm0, ymm0, [r12 + RCTX_LANE_OFFS]: C4 C1 7C 58 44 24 60
// addps xmm0, [r12 + RCTX_LANE_OFFS]: 41 0F 58 44 24 60

// emit_jz_placeholder() -> eax = patch_offset (of rel32)
// cbz w8, 0, patched later; returns the offset of the instruction
emit_jz_placeholder:
    ldr w8, [x19, #64]    // mov eax, [rbx + CTX_CODE_LEN]
    str x8, [x28, #-8]!
    movz w8, #0x8
    movk w8, #0x3400, lsl #16
    call ce_b4
    ldr x8, [x28], #8
    return
// test eax, eax (85 C0); jz rel32 (0F 84 00 00 00 00)

// emit_jmp_placeholder() -> eax = patch_offset (of rel32)
// b 0, patched later; returns the offset of the instruction
emit_jmp_placeholder:
    ldr w8, [x19, #64]    // mov eax, [rbx + CTX_CODE_LEN]
    str x8, [x28, #-8]!
    movz w8, #0x1400, lsl #16
    call ce_b4
    ldr x8, [x28], #8
    return

// patch_rel32(edi=patch_offset, esi=target_offset)
// Fill in the distance of the b (imm26) or cbz (imm19) at patch_offset
patch_rel32:
    mov w8, w1
    sub w8, w8, w0
    asr w8, w8, #2
    ldr x2, [x19, #56]    // mov rdx, [rbx + CTX_CODE_PTR]
    ldr w3, [x2, x0]
    movz w13, #0x1400, lsl #16
    cmp w3, w13
    b.ne patch_rel32.cond
    and w8, w8, #0x3ffffff
    orr w8, w8, w3
    str w8, [x2, x0]
    return
patch_rel32.cond:
    and w8, w8, #0x7ffff
    lsl w8, w8, #5
    orr w8, w8, w3
    str w8, [x2, x0]
    return

// emit_assign_slot(edi=dst_slot, esi=src_slot): respects CTX_MASK_DEPTH & CTX_CUR_MASK
emit_assign_slot:
    stp x22, x21, [x28, #-16]!
    mov w21, w0
    mov w22, w1
    // cmp dword [rbx + CTX_MASK_DEPTH], 0
    ldr w14, [x19, #100]
    cbz w14, emit_assign_slot.unmasked
// Masked: dst = cur_mask ? src : dst
    mov w0, w21
    mov w1, #0
    call emit_load_slot    // r0 = old dst
    mov w0, w22
    mov w1, #1
    call emit_load_slot    // r1 = new src
    ldr w0, [x19, #104]    // mov edi, [rbx + CTX_CUR_MASK]
    mov w1, #2
    call emit_load_slot    // r2 = cur_mask
    call emit_blend_r0_r1_r2
    mov w0, w21
    mov w1, #0
    call emit_store_slot
    ldp x22, x21, [x28], #16
    return
emit_assign_slot.unmasked:
    mov w0, w22
    mov w1, #0
    call emit_load_slot
    mov w0, w21
    mov w1, #0
    call emit_store_slot
    ldp x22, x21, [x28], #16
    return

// emit_binop_vec(edi=a_slot, esi=a_comps, edx=b_slot, ecx=b_comps, r8b=alu_op) -> eax=res_slot, edx=res_comps
emit_binop_vec:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40
    str w0, [x28]    // a_slot
    str w1, [x28, #4]    // a_comps
    str w2, [x28, #8]    // b_slot
    str w3, [x28, #12]    // b_comps
    strb w4, [x28, #16]    // alu_op

    mov w21, w1
    cmp w3, w21
    csel w21, w3, w21, gt    // r12d = out_comps = max(a_comps, b_comps)
    mov w0, w21
    call alloc_slots
    mov w22, w8    // r13d = out_slot

    mov w23, #0    // k = 0
emit_binop_vec.loop:
    cmp w23, w21
    b.hs emit_binop_vec.done
// a_k = a_slot + (k if a_comps > 1 else 0)
    ldr w0, [x28]
    ldr w14, [x28, #4]
    cmp w14, #1
    b.le emit_binop_vec.ak_ok
    add w0, w0, w23
emit_binop_vec.ak_ok:
    mov w1, #0
    call emit_load_slot

    ldr w0, [x28, #8]
    ldr w14, [x28, #12]
    cmp w14, #1
    b.le emit_binop_vec.bk_ok
    add w0, w0, w23
emit_binop_vec.bk_ok:
    mov w1, #1
    call emit_load_slot

    ldrb w14, [x28, #16]
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1

    add w0, w22, w23
    mov w1, #0
    call emit_store_slot

    add w23, w23, #1
    b emit_binop_vec.loop
emit_binop_vec.done:
    mov w8, w22
    mov w2, w21
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// emit_fma_vec(edi=a_slot, esi=a_comps, edx=b_slot, ecx=b_comps, r8d=c_slot, r9d=c_comps) -> eax=res_slot, edx=res_comps
emit_fma_vec:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    sub x28, x28, #32
    str w0, [x28]
    str w1, [x28, #4]
    str w2, [x28, #8]
    str w3, [x28, #12]
    str w4, [x28, #16]
    str w5, [x28, #20]

    mov w21, w1
    cmp w3, w21
    csel w21, w3, w21, gt
    cmp w5, w21
    csel w21, w5, w21, gt    // out_comps = max(a, b, c)

    mov w0, w21
    call alloc_slots
    mov w22, w8

    mov w23, #0
emit_fma_vec.loop:
    cmp w23, w21
    b.hs emit_fma_vec.done
// r0 = c_k
    ldr w0, [x28, #16]
    ldr w14, [x28, #20]
    cmp w14, #1
    b.le emit_fma_vec.ck_ok
    add w0, w0, w23
emit_fma_vec.ck_ok:
    mov w1, #0
    call emit_load_slot
// r1 = a_k
    ldr w0, [x28]
    ldr w14, [x28, #4]
    cmp w14, #1
    b.le emit_fma_vec.ak_ok
    add w0, w0, w23
emit_fma_vec.ak_ok:
    mov w1, #1
    call emit_load_slot
// r2 = b_k
    ldr w0, [x28, #8]
    ldr w14, [x28, #12]
    cmp w14, #1
    b.le emit_fma_vec.bk_ok
    add w0, w0, w23
emit_fma_vec.bk_ok:
    mov w1, #2
    call emit_load_slot

    call emit_fma_r0_r1_r2

    add w0, w22, w23
    mov w1, #0
    call emit_store_slot
    add w23, w23, #1
    b emit_fma_vec.loop
emit_fma_vec.done:
    mov w8, w22
    mov w2, w21
    add x28, x28, #32
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// emit_prologue(): pushes callee-saved regs, aligns rsp to 32, sub rsp, imm32 (patched later),
//   r12=rdi (RunCtx*), r13=uniform_ptr, r14=storage_ptr, r15=const_pool
emit_prologue:
    .pushsection .rodata
    .balign 4
    .word .La64_22_end - .La64_22
.La64_22:
      stp x20, x19, [x28, #-16]!
      stp x22, x21, [x28, #-16]!
      stp x24, x23, [x28, #-16]!
      mov x20, x28
      and x28, x28, #0xffffffffffffffe0
.La64_22_end:
    .popsection
    adrp x1, .La64_22
    add x1, x1, :lo12:.La64_22
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    ldr w8, [x19, #64]    // mov eax, [rbx + CTX_CODE_LEN]
    str w8, [x19, #196]    // mov [rbx + CTX_FRAME_PATCH], eax
    .pushsection .rodata
    .balign 4
    .word .La64_23_end - .La64_23
.La64_23:
      sub x28, x28, #0
      sub x28, x28, #0, lsl #12
      mov x21, x0
      ldr x22, [x21]
      ldr x23, [x21, #16]
      ldr x24, [x21, #72]
.La64_23_end:
    .popsection
    adrp x1, .La64_23
    add x1, x1, :lo12:.La64_23
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
// push rbp(55); mov rbp,rsp(48 89 E5); push rbx(53); push r12..r15(41 54 41 55 41 56 41 57)
// and rsp, -32 (48 83 E4 E0)
// sub rsp, imm32 (48 81 EC <imm32>)
// mov r12, rdi (49 89 FC)
// mov r13, [r12 + 0] (4D 8B 2C 24)
// mov r14, [r12 + 16] (4D 8B 74 24 10)
// mov r15, [r12 + 72] (4D 8B 7C 24 48)

// emit_epilogue(): vzeroupper (if AVX2), restore rsp/regs, ret
emit_epilogue:
    .pushsection .rodata
    .balign 4
    .word .La64_24_end - .La64_24
.La64_24:
      mov x28, x20
      ldp x24, x23, [x28], #16
      ldp x22, x21, [x28], #16
      ldp x20, x19, [x28], #16
      ldr x30, [x28], #8
      ret
.La64_24_end:
    .popsection
    adrp x1, .La64_24
    add x1, x1, :lo12:.La64_24
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
// vzeroupper: C5 F8 77
// lea rsp, [rbp - 40] (48 8D 65 D8)
// pop r15..r12, pop rbx, pop rbp, ret

// emit_frag_pack_bgra(edi=ret_slot): clamps RGBA[0..3] to [0,1], *255, packs BGRA32, writes [r12->RCTX_DST_PTR]
emit_frag_pack_bgra:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    mov w21, w0    // ret_slot (R, G, B, A at r12+0..3)

// Allocate 3 temp constant slots: 0.0, 1.0, 255.0
    mov w0, #4
    call alloc_slots
    mov w22, w8    // r13+0=0.0, r13+1=1.0, r13+2=255.0, r13+3=accum_bgra
    adrp x16, f32_zero
    ldr w0, [x16, :lo12:f32_zero]
    mov w1, w22
    call emit_bcast_const
    adrp x16, f32_one
    ldr w0, [x16, :lo12:f32_one]
    add w1, w22, #1
    call emit_bcast_const
    adrp x16, f32_255
    ldr w0, [x16, :lo12:f32_255]
    add w1, w22, #2
    call emit_bcast_const

// Convert & pack B(comp 2, shift 0), G(comp 1, shift 8), R(comp 0, shift 16), A(comp 3, shift 24)
// Store converted int32 components back into r12+0..3 temporarily, then combine
    mov w23, #0    // comp = 0..3
emit_frag_pack_bgra.conv_loop:
    cmp w23, #4
    b.hs emit_frag_pack_bgra.combine
    add w0, w21, w23
    mov w1, #0
    call emit_load_slot    // r0 = chan
    mov w0, w22
    mov w1, #1
    call emit_load_slot    // r1 = 0.0
    mov w14, #95    // max
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    add w0, w22, #1
    mov w1, #1
    call emit_load_slot    // r1 = 1.0
    mov w14, #93    // min
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    add w0, w22, #2
    mov w1, #1
    call emit_load_slot    // r1 = 255.0
    mov w14, #89    // mul
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    .pushsection .rodata
    .balign 4
    .word .La64_25_end - .La64_25
.La64_25:
      fcvtzs v0.4s, v0.4s
.La64_25_end:
    .popsection
    adrp x1, .La64_25
    add x1, x1, :lo12:.La64_25
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
// Convert float -> int32
    add w0, w21, w23
    mov w1, #0
    call emit_store_slot
    add w23, w23, #1
    b emit_frag_pack_bgra.conv_loop

emit_frag_pack_bgra.combine:
// r0 = B (r12 + 2)
    add w0, w21, #2
    mov w1, #0
    call emit_load_slot

// OR (G << 8)
    add w0, w21, #1
    mov w1, #1
    call emit_load_slot
    mov w14, #8
    bfi x0, x14, #0, #8
    call _emit_pslld_r1_or_r0

// OR (R << 16)
    mov w0, w21
    mov w1, #1
    call emit_load_slot
    mov w14, #16
    bfi x0, x14, #0, #8
    call _emit_pslld_r1_or_r0

// OR (A << 24)
    add w0, w21, #3
    mov w1, #1
    call emit_load_slot
    mov w14, #24
    bfi x0, x14, #0, #8
    call _emit_pslld_r1_or_r0
    .pushsection .rodata
    .balign 4
    .word .La64_26_end - .La64_26
.La64_26:
      ldr x0, [x21, #32]
      str q0, [x0]
.La64_26_end:
    .popsection
    adrp x1, .La64_26
    add x1, x1, :lo12:.La64_26
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword

// mov rdi, [r12 + RCTX_DST_PTR]: 49 8B 7C 24 20

// vmovdqu [rdi], ymm0: C5 FE 7F 07
// movdqu [rdi], xmm0: F3 0F 7F 07
emit_frag_pack_bgra.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// _emit_pslld_r1_or_r0(dil=shift_imm8): r1 <<= shift; r0 |= r1
_emit_pslld_r1_or_r0:
    and w8, w0, #0xff
    lsl w8, w8, #16
    movz w13, #0x5421    // shl v1.4s, v1.4s, #shift
    movk w13, #0x4f20, lsl #16
    orr w8, w8, w13
    call ce_b4
    .pushsection .rodata
    .balign 4
    .word .La64_27_end - .La64_27
.La64_27:
      orr v0.16b, v0.16b, v1.16b
.La64_27_end:
    .popsection
    adrp x1, .La64_27
    add x1, x1, :lo12:.La64_27
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    return
// vpslld ymm1, ymm1, imm8: C5 F5 72 F1 <imm8>
// vpor ymm0, ymm0, ymm1: C5 FD EB C1
// pslld xmm1, imm8: 66 0F 72 F1 <imm8>
// por xmm0, xmm1: 66 0F EB C1

// ============================================================================
// 6. WGSL Lexer
// ============================================================================

// wgsl_next_tok() -> updates CTX_TOK, CTX_TOK_PTR, CTX_TOK_LEN, CTX_TOK_F32, CTX_TOK_I32
wgsl_next_tok:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    ldr x21, [x19]    // mov r12, [rbx + CTX_SRC_PTR]
    ldr x22, [x19, #8]    // mov r13, [rbx + CTX_SRC_LEN]
    ldr x23, [x19, #16]    // mov r14, [rbx + CTX_POS]

wgsl_next_tok.skip_ws:
    cmp x23, x22
    b.hs wgsl_next_tok.eof
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq wgsl_next_tok.ws_inc
    and w14, w8, #0xff
    cmp w14, #9
    b.eq wgsl_next_tok.ws_inc
    and w14, w8, #0xff
    cmp w14, #10
    b.eq wgsl_next_tok.ws_inc
    and w14, w8, #0xff
    cmp w14, #13
    b.eq wgsl_next_tok.ws_inc
// Comments // and /* */
    and w14, w8, #0xff
    cmp w14, #47
    b.ne wgsl_next_tok.tok_start
    add x3, x23, #1
    cmp x3, x22
    b.hs wgsl_next_tok.tok_start
    ldrb w2, [x21, x3]
    and w14, w2, #0xff
    cmp w14, #47
    b.eq wgsl_next_tok.line_cmt
    and w14, w2, #0xff
    cmp w14, #42
    b.eq wgsl_next_tok.blk_cmt
    b wgsl_next_tok.tok_start
wgsl_next_tok.ws_inc:
    add x23, x23, #1
    b wgsl_next_tok.skip_ws
wgsl_next_tok.line_cmt:
    add x23, x23, #2
wgsl_next_tok.lc_loop:
    cmp x23, x22
    b.hs wgsl_next_tok.eof
    ldrb w14, [x21, x23]
    cmp w14, #10
    b.eq wgsl_next_tok.ws_inc
    add x23, x23, #1
    b wgsl_next_tok.lc_loop
wgsl_next_tok.blk_cmt:
    add x23, x23, #2
wgsl_next_tok.bc_loop:
    add x3, x23, #1
    cmp x3, x22
    b.hs wgsl_next_tok.eof
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne wgsl_next_tok.bc_inc
    ldrb w14, [x21, x3]
    cmp w14, #47
    b.ne wgsl_next_tok.bc_inc
    add x23, x23, #2
    b wgsl_next_tok.skip_ws
wgsl_next_tok.bc_inc:
    add x23, x23, #1
    b wgsl_next_tok.bc_loop

wgsl_next_tok.eof:
    str x23, [x19, #16]    // mov [rbx + CTX_POS], r14
    str x23, [x19, #336]    // mov [rbx + CTX_CUR_TOK_START], r14
    str wzr, [x19, #24]    // mov dword [rbx + CTX_TOK], T_EOF
    str xzr, [x19, #40]    // mov qword [rbx + CTX_TOK_LEN], 0
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

wgsl_next_tok.tok_start:
    str x23, [x19, #336]    // mov [rbx + CTX_CUR_TOK_START], r14
    add x3, x21, x23
    str x3, [x19, #32]    // mov [rbx + CTX_TOK_PTR], rcx
    ldrb w8, [x21, x23]

// Number: digit or '.' followed by digit
    and w14, w8, #0xff
    cmp w14, #48
    b.lo wgsl_next_tok.chk_dot_num
    and w14, w8, #0xff
    cmp w14, #57
    b.ls wgsl_next_tok.parse_num
wgsl_next_tok.chk_dot_num:
    and w14, w8, #0xff
    cmp w14, #46
    b.ne wgsl_next_tok.chk_ident
    add x3, x23, #1
    cmp x3, x22
    b.hs wgsl_next_tok.chk_ident
    ldrb w2, [x21, x3]
    and w14, w2, #0xff
    cmp w14, #48
    b.lo wgsl_next_tok.chk_ident
    and w14, w2, #0xff
    cmp w14, #57
    b.ls wgsl_next_tok.parse_num

wgsl_next_tok.chk_ident:
    and w14, w8, #0xff
    cmp w14, #95
    b.eq wgsl_next_tok.parse_ident
    and w14, w8, #0xff
    cmp w14, #65
    b.lo wgsl_next_tok.punct
    and w14, w8, #0xff
    cmp w14, #90
    b.ls wgsl_next_tok.parse_ident
    and w14, w8, #0xff
    cmp w14, #97
    b.lo wgsl_next_tok.punct
    and w14, w8, #0xff
    cmp w14, #122
    b.ls wgsl_next_tok.parse_ident
    b wgsl_next_tok.punct

wgsl_next_tok.parse_ident:
    mov x3, x23
wgsl_next_tok.id_loop:
    add x23, x23, #1
    cmp x23, x22
    b.hs wgsl_next_tok.id_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #95
    b.eq wgsl_next_tok.id_loop
    and w14, w8, #0xff
    cmp w14, #48
    b.lo wgsl_next_tok.id_done
    and w14, w8, #0xff
    cmp w14, #57
    b.ls wgsl_next_tok.id_loop
    and w14, w8, #0xff
    cmp w14, #65
    b.lo wgsl_next_tok.id_done
    and w14, w8, #0xff
    cmp w14, #90
    b.ls wgsl_next_tok.id_loop
    and w14, w8, #0xff
    cmp w14, #97
    b.lo wgsl_next_tok.id_done
    and w14, w8, #0xff
    cmp w14, #122
    b.ls wgsl_next_tok.id_loop
wgsl_next_tok.id_done:
    mov x8, x23
    sub x8, x8, x3
    str x8, [x19, #40]    // mov [rbx + CTX_TOK_LEN], rax
    str x23, [x19, #16]    // mov [rbx + CTX_POS], r14
    mov w14, #2    // mov dword [rbx + CTX_TOK], T_IDENT
    str w14, [x19, #24]
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

wgsl_next_tok.parse_num:
// Parse decimal float/int in f64 (xmm0), convert to f32 + i32
    mov x3, x23
    movi v0.2d, #0
    mov w4, #0    // int_val
wgsl_next_tok.int_loop:
    cmp x23, x22
    b.hs wgsl_next_tok.chk_frac
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo wgsl_next_tok.chk_frac
    and w14, w8, #0xff
    cmp w14, #57
    b.hi wgsl_next_tok.chk_frac
    sub w8, w8, #48
    mov w13, #10
    mul w4, w4, w13
    add w4, w4, w8
    adrp x16, d_ten
    ldr d16, [x16, :lo12:d_ten]
    fmul d0, d0, d16
    scvtf d1, w8
    fadd d0, d0, d1
    add x23, x23, #1
    b wgsl_next_tok.int_loop

wgsl_next_tok.chk_frac:
    cmp x23, x22
    b.hs wgsl_next_tok.chk_exp
    ldrb w14, [x21, x23]
    cmp w14, #46
    b.ne wgsl_next_tok.chk_exp
    add x23, x23, #1
    adrp x16, d_tenth
    ldr d2, [x16, :lo12:d_tenth]
wgsl_next_tok.frac_loop:
    cmp x23, x22
    b.hs wgsl_next_tok.chk_exp
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo wgsl_next_tok.chk_exp
    and w14, w8, #0xff
    cmp w14, #57
    b.hi wgsl_next_tok.chk_exp
    sub w8, w8, #48
    scvtf d1, w8
    fmul d1, d1, d2
    fadd d0, d0, d1
    adrp x16, d_tenth
    ldr d16, [x16, :lo12:d_tenth]
    fmul d2, d2, d16
    add x23, x23, #1
    b wgsl_next_tok.frac_loop

wgsl_next_tok.chk_exp:
    cmp x23, x22
    b.hs wgsl_next_tok.num_suffix
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #101
    b.eq wgsl_next_tok.do_exp
    and w14, w8, #0xff
    cmp w14, #69
    b.ne wgsl_next_tok.num_suffix
wgsl_next_tok.do_exp:
    add x23, x23, #1
    mov w5, #0    // exp_neg
    cmp x23, x22
    b.hs wgsl_next_tok.num_suffix
    ldrb w14, [x21, x23]
    cmp w14, #45
    b.ne wgsl_next_tok.chk_eplus
    mov w5, #1
    add x23, x23, #1
    b wgsl_next_tok.exp_digs
wgsl_next_tok.chk_eplus:
    ldrb w14, [x21, x23]
    cmp w14, #43
    b.ne wgsl_next_tok.exp_digs
    add x23, x23, #1
wgsl_next_tok.exp_digs:
    mov w2, #0
wgsl_next_tok.ed_loop:
    cmp x23, x22
    b.hs wgsl_next_tok.apply_exp
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo wgsl_next_tok.apply_exp
    and w14, w8, #0xff
    cmp w14, #57
    b.hi wgsl_next_tok.apply_exp
    sub w8, w8, #48
    mov w13, #10
    mul w2, w2, w13
    add w2, w2, w8
    add x23, x23, #1
    b wgsl_next_tok.ed_loop
wgsl_next_tok.apply_exp:
    cmp w2, #38
    b.ls wgsl_next_tok.exp_cnt_ok
    mov w2, #38
wgsl_next_tok.exp_cnt_ok:
    cbz w2, wgsl_next_tok.num_suffix
    cbnz w5, wgsl_next_tok.exp_div
wgsl_next_tok.exp_mul:
    adrp x16, d_ten
    ldr d16, [x16, :lo12:d_ten]
    fmul d0, d0, d16
    subs w2, w2, #1
    b.ne wgsl_next_tok.exp_mul
    b wgsl_next_tok.num_suffix
wgsl_next_tok.exp_div:
    adrp x16, d_tenth
    ldr d16, [x16, :lo12:d_tenth]
    fmul d0, d0, d16
    subs w2, w2, #1
    b.ne wgsl_next_tok.exp_div

wgsl_next_tok.num_suffix:
    cmp x23, x22
    b.hs wgsl_next_tok.num_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #102
    b.eq wgsl_next_tok.skip_suf
    and w14, w8, #0xff
    cmp w14, #117
    b.eq wgsl_next_tok.skip_suf
    and w14, w8, #0xff
    cmp w14, #105
    b.ne wgsl_next_tok.num_done
wgsl_next_tok.skip_suf:
    add x23, x23, #1
wgsl_next_tok.num_done:
    fcvt s0, d0
    fmov w8, s0
    str w8, [x19, #48]    // mov [rbx + CTX_TOK_F32], eax
    str w4, [x19, #52]    // mov [rbx + CTX_TOK_I32], r8d
    mov x8, x23
    sub x8, x8, x3
    str x8, [x19, #40]    // mov [rbx + CTX_TOK_LEN], rax
    str x23, [x19, #16]    // mov [rbx + CTX_POS], r14
    mov w14, #1    // mov dword [rbx + CTX_TOK], T_NUM
    str w14, [x19, #24]
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

wgsl_next_tok.punct:
// Peek next char in dl (0 if EOF)
    mov w2, #0
    add x3, x23, #1
    cmp x3, x22
    b.hs wgsl_next_tok.p_dispatch
    ldrb w2, [x21, x3]
wgsl_next_tok.p_dispatch:
    add x23, x23, #1
    mov x14, #1    // mov qword [rbx + CTX_TOK_LEN], 1
    str x14, [x19, #40]

    and w14, w8, #0xff
    cmp w14, #40
    b.eq wgsl_next_tok.p_lp
    and w14, w8, #0xff
    cmp w14, #41
    b.eq wgsl_next_tok.p_rp
    and w14, w8, #0xff
    cmp w14, #123
    b.eq wgsl_next_tok.p_lb
    and w14, w8, #0xff
    cmp w14, #125
    b.eq wgsl_next_tok.p_rb
    and w14, w8, #0xff
    cmp w14, #91
    b.eq wgsl_next_tok.p_lbr
    and w14, w8, #0xff
    cmp w14, #93
    b.eq wgsl_next_tok.p_rbr
    and w14, w8, #0xff
    cmp w14, #59
    b.eq wgsl_next_tok.p_semi
    and w14, w8, #0xff
    cmp w14, #44
    b.eq wgsl_next_tok.p_comma
    and w14, w8, #0xff
    cmp w14, #58
    b.eq wgsl_next_tok.p_colon
    and w14, w8, #0xff
    cmp w14, #46
    b.eq wgsl_next_tok.p_dot
    and w14, w8, #0xff
    cmp w14, #64
    b.eq wgsl_next_tok.p_at
    and w14, w8, #0xff
    cmp w14, #37
    b.eq wgsl_next_tok.p_pct
    and w14, w8, #0xff
    cmp w14, #43
    b.eq wgsl_next_tok.p_plus
    and w14, w8, #0xff
    cmp w14, #45
    b.eq wgsl_next_tok.p_minus
    and w14, w8, #0xff
    cmp w14, #42
    b.eq wgsl_next_tok.p_star
    and w14, w8, #0xff
    cmp w14, #47
    b.eq wgsl_next_tok.p_slash
    and w14, w8, #0xff
    cmp w14, #33
    b.eq wgsl_next_tok.p_bang
    and w14, w8, #0xff
    cmp w14, #61
    b.eq wgsl_next_tok.p_eq
    and w14, w8, #0xff
    cmp w14, #60
    b.eq wgsl_next_tok.p_lt
    and w14, w8, #0xff
    cmp w14, #62
    b.eq wgsl_next_tok.p_gt
    and w14, w8, #0xff
    cmp w14, #38
    b.eq wgsl_next_tok.p_and
    and w14, w8, #0xff
    cmp w14, #124
    b.eq wgsl_next_tok.p_or
// Unknown char: skip & re-lex
    b wgsl_next_tok.skip_ws

wgsl_next_tok.p_lp:
    mov w8, #3    // .p_lp:    mov eax, T_LPAREN
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_rp:
    mov w8, #4    // .p_rp:    mov eax, T_RPAREN
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_lb:
    mov w8, #5    // .p_lb:    mov eax, T_LBRACE
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_rb:
    mov w8, #6    // .p_rb:    mov eax, T_RBRACE
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_lbr:
    mov w8, #7    // .p_lbr:   mov eax, T_LBRACK
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_rbr:
    mov w8, #8    // .p_rbr:   mov eax, T_RBRACK
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_semi:
    mov w8, #9    // .p_semi:  mov eax, T_SEMI
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_comma:
    mov w8, #10    // .p_comma: mov eax, T_COMMA
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_colon:
    mov w8, #11    // .p_colon: mov eax, T_COLON
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_dot:
    mov w8, #12    // .p_dot:   mov eax, T_DOT
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_at:
    mov w8, #13    // .p_at:    mov eax, T_AT
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_pct:
    mov w8, #19    // .p_pct:   mov eax, T_PERCENT
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_plus:
    and w14, w2, #0xff
    cmp w14, #43
    b.eq wgsl_next_tok.p_pp
    and w14, w2, #0xff
    cmp w14, #61
    b.eq wgsl_next_tok.p_peq
    mov w8, #15    // mov eax, T_PLUS
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_pp:
    add x23, x23, #1
    mov w8, #26    // mov eax, T_PLUSPLUS
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_peq:
    add x23, x23, #1
    mov w8, #22    // mov eax, T_PLUSEQ
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_minus:
    and w14, w2, #0xff
    cmp w14, #62
    b.eq wgsl_next_tok.p_arr
    and w14, w2, #0xff
    cmp w14, #45
    b.eq wgsl_next_tok.p_mm
    and w14, w2, #0xff
    cmp w14, #61
    b.eq wgsl_next_tok.p_meq
    mov w8, #16    // mov eax, T_MINUS
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_arr:
    add x23, x23, #1
    mov w8, #14    // mov eax, T_ARROW
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_mm:
    add x23, x23, #1
    mov w8, #27    // mov eax, T_MINUSMINUS
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_meq:
    add x23, x23, #1
    mov w8, #23    // mov eax, T_MINUSEQ
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_star:
    and w14, w2, #0xff
    cmp w14, #61
    b.eq wgsl_next_tok.p_seq
    mov w8, #17    // mov eax, T_STAR
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_seq:
    add x23, x23, #1
    mov w8, #24    // mov eax, T_STAREQ
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_slash:
    and w14, w2, #0xff
    cmp w14, #61
    b.eq wgsl_next_tok.p_deq
    mov w8, #18    // mov eax, T_SLASH
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_deq:
    add x23, x23, #1
    mov w8, #25    // mov eax, T_SLASHEQ
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_bang:
    and w14, w2, #0xff
    cmp w14, #61
    b.eq wgsl_next_tok.p_neq
    mov w8, #20    // mov eax, T_BANG
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_neq:
    add x23, x23, #1
    mov w8, #29    // mov eax, T_NEQ
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_eq:
    and w14, w2, #0xff
    cmp w14, #61
    b.eq wgsl_next_tok.p_eqeq
    mov w8, #21    // mov eax, T_ASSIGN
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_eqeq:
    add x23, x23, #1
    mov w8, #28    // mov eax, T_EQ
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_lt:
    and w14, w2, #0xff
    cmp w14, #61
    b.eq wgsl_next_tok.p_le
    mov w8, #30    // mov eax, T_LT
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_le:
    add x23, x23, #1
    mov w8, #31    // mov eax, T_LE
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_gt:
    and w14, w2, #0xff
    cmp w14, #61
    b.eq wgsl_next_tok.p_ge
    mov w8, #32    // mov eax, T_GT
    b wgsl_next_tok.p_fin
wgsl_next_tok.p_ge:
    add x23, x23, #1
    mov w8, #33    // mov eax, T_GE
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_and:
    and w14, w2, #0xff
    cmp w14, #38
    b.ne wgsl_next_tok.skip_ws
    add x23, x23, #1
    mov w8, #34    // mov eax, T_AND
    b wgsl_next_tok.p_fin2
wgsl_next_tok.p_or:
    and w14, w2, #0xff
    cmp w14, #124
    b.ne wgsl_next_tok.skip_ws
    add x23, x23, #1
    mov w8, #35    // mov eax, T_OR
wgsl_next_tok.p_fin2:
    mov x14, #2    // mov qword [rbx + CTX_TOK_LEN], 2
    str x14, [x19, #40]
wgsl_next_tok.p_fin:
    str x23, [x19, #16]    // mov [rbx + CTX_POS], r14
    str w8, [x19, #24]    // mov [rbx + CTX_TOK], eax
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// tok_is_kw(rdi=kw_ptr, rsi=kw_len) -> eax = 1 if T_IDENT matches kw
tok_is_kw:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_IDENT
    cmp w14, #2
    b.ne tok_is_kw.no
    ldr x2, [x19, #32]    // mov rdx, [rbx + CTX_TOK_PTR]
    ldr x3, [x19, #40]    // mov rcx, [rbx + CTX_TOK_LEN]
    b str_eq
tok_is_kw.no:
    mov w8, #0
    return

// copy_tok_name(rdi=dst, esi=max_len) -> eax = copied len
copy_tok_name:
    stp x22, x21, [x28, #-16]!
    mov x21, x0
    ldr x3, [x19, #40]    // mov rcx, [rbx + CTX_TOK_LEN]
    sxtw x2, w1
    sub x2, x2, #1
    cmp x3, x2
    b.ls copy_tok_name.ok
    mov x3, x2
copy_tok_name.ok:
    mov w22, w3
    ldr x1, [x19, #32]    // mov rsi, [rbx + CTX_TOK_PTR]
    mov x2, x3
    call mem_copy
    strb wzr, [x21, x22]
    mov w8, w22
    ldp x22, x21, [x28], #16
    return

// parse_wgsl_type() -> eax = comps (1..4), edx = struct_idx (-1 if builtin), ecx = is_array (0/1)
parse_wgsl_type:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    mov w21, #0    // comps = 0
    mov w22, #-1    // struct_idx
    mov w23, #0    // is_array

    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_IDENT
    cmp w14, #2
    b.ne parse_wgsl_type.fail

    adrp x0, kw_f32
    add x0, x0, :lo12:kw_f32
    mov w1, #3
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t1
    adrp x0, kw_u32
    add x0, x0, :lo12:kw_u32
    mov w1, #3
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t1
    adrp x0, kw_i32
    add x0, x0, :lo12:kw_i32
    mov w1, #3
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t1
    adrp x0, kw_bool
    add x0, x0, :lo12:kw_bool
    mov w1, #4
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t1
    adrp x0, kw_vec2f
    add x0, x0, :lo12:kw_vec2f
    mov w1, #5
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t2
    adrp x0, kw_vec3f
    add x0, x0, :lo12:kw_vec3f
    mov w1, #5
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t3
    adrp x0, kw_vec4f
    add x0, x0, :lo12:kw_vec4f
    mov w1, #5
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t4
    adrp x0, kw_vec2
    add x0, x0, :lo12:kw_vec2
    mov w1, #4
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t2_gen
    adrp x0, kw_vec3
    add x0, x0, :lo12:kw_vec3
    mov w1, #4
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t3_gen
    adrp x0, kw_vec4
    add x0, x0, :lo12:kw_vec4
    mov w1, #4
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t4_gen
    adrp x0, kw_array
    add x0, x0, :lo12:kw_array
    mov w1, #5
    call tok_is_kw
    cbnz w8, parse_wgsl_type.t_arr

// Check declared structs
    mov w3, #0
parse_wgsl_type.find_st:
    ldr w15, [x19, #152]    // cmp ecx, [rbx + CTX_STRUCT_CNT]
    cmp w3, w15
    b.hs parse_wgsl_type.unknown_t
    str x3, [x28, #-8]!
    mov x13, #576    // imul rax, rcx, WS_SIZE
    mul x8, x3, x13
    add x0, x19, x8    // lea rdi, [rbx + CTX_STRUCTS + rax + WS_NAME]
    add x0, x0, #384
    add x16, x19, x8    // mov esi, [rbx + CTX_STRUCTS + rax + WS_NLEN]
    ldr w1, [x16, #416]
    ldr x2, [x19, #32]    // mov rdx, [rbx + CTX_TOK_PTR]
    ldr x3, [x19, #40]    // mov rcx, [rbx + CTX_TOK_LEN]
    call str_eq
    ldr x3, [x28], #8
    cbnz w8, parse_wgsl_type.found_st
    add w3, w3, #1
    b parse_wgsl_type.find_st
parse_wgsl_type.found_st:
    mov w22, w3
    mov w21, #1
    call wgsl_next_tok
    b parse_wgsl_type.done
parse_wgsl_type.unknown_t:
// Treat unknown type token as 1-comp fallback
    mov w21, #1
    call wgsl_next_tok
    b parse_wgsl_type.done

parse_wgsl_type.t1:
    mov w21, #1
    call wgsl_next_tok
    b parse_wgsl_type.done
parse_wgsl_type.t2:
    mov w21, #2
    call wgsl_next_tok
    b parse_wgsl_type.done
parse_wgsl_type.t3:
    mov w21, #3
    call wgsl_next_tok
    b parse_wgsl_type.done
parse_wgsl_type.t4:
    mov w21, #4
    call wgsl_next_tok
    b parse_wgsl_type.done
parse_wgsl_type.t2_gen:
    mov w21, #2
    b parse_wgsl_type.skip_angle
parse_wgsl_type.t3_gen:
    mov w21, #3
    b parse_wgsl_type.skip_angle
parse_wgsl_type.t4_gen:
    mov w21, #4
parse_wgsl_type.skip_angle:
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LT
    cmp w14, #30
    b.ne parse_wgsl_type.done
    call _skip_angle_brackets
    b parse_wgsl_type.done

parse_wgsl_type.t_arr:
    mov w23, #1
    mov w21, #1
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LT
    cmp w14, #30
    b.ne parse_wgsl_type.done
    call wgsl_next_tok    // inside <elem_type>
    call parse_wgsl_type
    mov w21, w8    // element comps
// Skip optional ', N' and closing '>'
parse_wgsl_type.arr_end:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_GT
    cmp w14, #32
    b.eq parse_wgsl_type.arr_gt
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, parse_wgsl_type.done
    call wgsl_next_tok
    b parse_wgsl_type.arr_end
parse_wgsl_type.arr_gt:
    call wgsl_next_tok
    b parse_wgsl_type.done

parse_wgsl_type.fail:
    mov w21, #0
parse_wgsl_type.done:
    mov w8, w21
    mov w2, w22
    mov w3, w23
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

_skip_angle_brackets:
    str x21, [x28, #-8]!
    mov w21, #0    // depth
_skip_angle_brackets.loop:
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, _skip_angle_brackets.done
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LT
    cmp w14, #30
    b.ne _skip_angle_brackets.chk_gt
    add w21, w21, #1
    call wgsl_next_tok
    b _skip_angle_brackets.loop
_skip_angle_brackets.chk_gt:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_GT
    cmp w14, #32
    b.ne _skip_angle_brackets.next
    call wgsl_next_tok
    subs w21, w21, #1
    b.le _skip_angle_brackets.done
    b _skip_angle_brackets.loop
_skip_angle_brackets.next:
    call wgsl_next_tok
    b _skip_angle_brackets.loop
_skip_angle_brackets.done:
    ldr x21, [x28], #8
    return

// Skip balanced { ... } block (starting when CTX_TOK == T_LBRACE)
_skip_brace_block:
    str x21, [x28, #-8]!
    mov w21, #0
_skip_brace_block.loop:
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, _skip_brace_block.done
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LBRACE
    cmp w14, #5
    b.ne _skip_brace_block.chk_rb
    add w21, w21, #1
    call wgsl_next_tok
    b _skip_brace_block.loop
_skip_brace_block.chk_rb:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RBRACE
    cmp w14, #6
    b.ne _skip_brace_block.next
    call wgsl_next_tok
    subs w21, w21, #1
    b.le _skip_brace_block.done
    b _skip_brace_block.loop
_skip_brace_block.next:
    call wgsl_next_tok
    b _skip_brace_block.loop
_skip_brace_block.done:
    ldr x21, [x28], #8
    return

// ============================================================================
// 7. WGSL Top-Level Module Scanner (struct, var<uniform/storage>, const, fn)
// ============================================================================
wgsl_scan_module:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #32

    mov w14, #1    // mov dword [rbx + CTX_WG_X], 1
    str w14, [x19, #140]
    mov w14, #1    // mov dword [rbx + CTX_WG_Y], 1
    str w14, [x19, #144]
    mov w14, #1    // mov dword [rbx + CTX_WG_Z], 1
    str w14, [x19, #148]
    call wgsl_next_tok

wgsl_scan_module.top_loop:
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
    // cmp dword [rbx + CTX_ERR], 0
    ldr w14, [x19, #28]
    cbnz w14, wgsl_scan_module.done

// Parse zero or more @attributes before declaration
    mov w21, #0    // pending stage (0=helper, 1=compute, 2=frag, 3=vert)
wgsl_scan_module.attr_loop:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_AT
    cmp w14, #13
    b.ne wgsl_scan_module.after_attrs
    call wgsl_next_tok
    adrp x0, kw_compute
    add x0, x0, :lo12:kw_compute
    mov w1, #7
    call tok_is_kw
    cbz w8, wgsl_scan_module.a_frag
    mov w21, #1    // mov r12d, STAGE_COMPUTE
    call wgsl_next_tok
    b wgsl_scan_module.attr_loop
wgsl_scan_module.a_frag:
    adrp x0, kw_fragment
    add x0, x0, :lo12:kw_fragment
    mov w1, #8
    call tok_is_kw
    cbz w8, wgsl_scan_module.a_vert
    mov w21, #2    // mov r12d, STAGE_FRAGMENT
    call wgsl_next_tok
    b wgsl_scan_module.attr_loop
wgsl_scan_module.a_vert:
    adrp x0, kw_vertex
    add x0, x0, :lo12:kw_vertex
    mov w1, #6
    call tok_is_kw
    cbz w8, wgsl_scan_module.a_wg
    mov w21, #3    // mov r12d, STAGE_VERTEX
    call wgsl_next_tok
    b wgsl_scan_module.attr_loop
wgsl_scan_module.a_wg:
    adrp x0, kw_workgroup_size
    add x0, x0, :lo12:kw_workgroup_size
    mov w1, #14
    call tok_is_kw
    cbz w8, wgsl_scan_module.a_other
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.ne wgsl_scan_module.attr_loop
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_NUM
    cmp w14, #1
    b.ne wgsl_scan_module.wg_skip
    ldr w8, [x19, #52]    // mov eax, [rbx + CTX_TOK_I32]
    cmp w8, #0
    b.le wgsl_scan_module.wg_x1
    str w8, [x19, #140]    // mov [rbx + CTX_WG_X], eax
wgsl_scan_module.wg_x1:
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COMMA
    cmp w14, #10
    b.ne wgsl_scan_module.wg_skip
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_NUM
    cmp w14, #1
    b.ne wgsl_scan_module.wg_skip
    ldr w8, [x19, #52]    // mov eax, [rbx + CTX_TOK_I32]
    cmp w8, #0
    b.le wgsl_scan_module.wg_y1
    str w8, [x19, #144]    // mov [rbx + CTX_WG_Y], eax
wgsl_scan_module.wg_y1:
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COMMA
    cmp w14, #10
    b.ne wgsl_scan_module.wg_skip
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_NUM
    cmp w14, #1
    b.ne wgsl_scan_module.wg_skip
    ldr w8, [x19, #52]    // mov eax, [rbx + CTX_TOK_I32]
    cmp w8, #0
    b.le wgsl_scan_module.wg_z1
    str w8, [x19, #148]    // mov [rbx + CTX_WG_Z], eax
wgsl_scan_module.wg_z1:
    call wgsl_next_tok
wgsl_scan_module.wg_skip:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.ne wgsl_scan_module.attr_loop
    call wgsl_next_tok
    b wgsl_scan_module.attr_loop
wgsl_scan_module.a_other:
// Skip unknown @attr(...) such as @group(0), @binding(0)
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.ne wgsl_scan_module.attr_loop
    call wgsl_next_tok
wgsl_scan_module.a_par:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.eq wgsl_scan_module.a_par_end
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
    call wgsl_next_tok
    b wgsl_scan_module.a_par
wgsl_scan_module.a_par_end:
    call wgsl_next_tok
    b wgsl_scan_module.attr_loop

wgsl_scan_module.after_attrs:
// Check struct / var / const / fn
    adrp x0, kw_struct
    add x0, x0, :lo12:kw_struct
    mov w1, #6
    call tok_is_kw
    cbnz w8, wgsl_scan_module.do_struct

    adrp x0, kw_var
    add x0, x0, :lo12:kw_var
    mov w1, #3
    call tok_is_kw
    cbnz w8, wgsl_scan_module.do_var

    adrp x0, kw_const
    add x0, x0, :lo12:kw_const
    mov w1, #5
    call tok_is_kw
    cbnz w8, wgsl_scan_module.do_const

    adrp x0, kw_fn
    add x0, x0, :lo12:kw_fn
    mov w1, #2
    call tok_is_kw
    cbnz w8, wgsl_scan_module.do_fn

// Skip stray token (e.g. ';' after struct)
    call wgsl_next_tok
    b wgsl_scan_module.top_loop

// --- struct Name { field: type, ... } ---
wgsl_scan_module.do_struct:
    call wgsl_next_tok
    ldr w8, [x19, #152]    // mov eax, [rbx + CTX_STRUCT_CNT]
    cmp w8, #8    // cmp eax, MAX_STRUCTS
    b.hs wgsl_scan_module.skip_struct
    mov x13, #576    // imul r13, rax, WS_SIZE
    mul x22, x8, x13
    add x22, x19, x22    // lea r13, [rbx + CTX_STRUCTS + r13]
    add x22, x22, #384
    mov x0, x22    // lea rdi, [r13 + WS_NAME]
    mov w1, #32
    call copy_tok_name
    str w8, [x22, #32]    // mov [r13 + WS_NLEN], eax
    str wzr, [x22, #36]    // mov dword [r13 + WS_FCNT], 0
    ldr w14, [x19, #152]    // inc dword [rbx + CTX_STRUCT_CNT]
    add w14, w14, #1
    str w14, [x19, #152]
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LBRACE
    cmp w14, #5
    b.ne wgsl_scan_module.top_loop
    call wgsl_next_tok
    mov w23, #0    // cur byte offset
wgsl_scan_module.sf_loop:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RBRACE
    cmp w14, #6
    b.eq wgsl_scan_module.sf_end
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
// Skip optional @attributes on struct fields
wgsl_scan_module.sf_attr:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_AT
    cmp w14, #13
    b.ne wgsl_scan_module.sf_name
    call wgsl_next_tok
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.ne wgsl_scan_module.sf_attr
wgsl_scan_module.sf_ap:
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.eq wgsl_scan_module.sf_ap_e
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
    b wgsl_scan_module.sf_ap
wgsl_scan_module.sf_ap_e:
    call wgsl_next_tok
    b wgsl_scan_module.sf_attr
wgsl_scan_module.sf_name:
    ldr w8, [x22, #36]    // mov eax, [r13 + WS_FCNT]
    cmp w8, #16    // cmp eax, MAX_FIELDS
    b.hs wgsl_scan_module.sf_skip_field
    lsl x24, x8, #5    // imul r15, rax, WF_SIZE
    add x24, x22, x24    // lea r15, [r13 + WS_FIELDS + r15]
    add x24, x24, #64
    mov x0, x24    // lea rdi, [r15 + WF_NAME]
    mov w1, #20
    call copy_tok_name
    str w8, [x24, #20]    // mov [r15 + WF_NLEN], eax
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COLON
    cmp w14, #11
    b.ne wgsl_scan_module.sf_skip_field
    call wgsl_next_tok
    call parse_wgsl_type    // eax=comps, edx=st, ecx=is_arr
// WGSL alignment: 1->4, 2->8, 3/4->16
    mov w0, #4
    cmp w8, #2
    b.ne wgsl_scan_module.al_chk3
    mov w0, #8
    b wgsl_scan_module.do_al
wgsl_scan_module.al_chk3:
    cmp w8, #3
    b.lo wgsl_scan_module.do_al
    mov w0, #16
wgsl_scan_module.do_al:
    sub w0, w0, #1
    add w23, w23, w0
    mvn w0, w0
    and w23, w23, w0
    str w23, [x24, #24]    // mov [r15 + WF_OFF], r14d
    strh w8, [x24, #28]    // mov [r15 + WF_COMPS], ax
    strh w3, [x24, #30]    // mov [r15 + WF_IS_ARR], cx
    ldr w14, [x22, #36]    // inc dword [r13 + WS_FCNT]
    add w14, w14, #1
    str w14, [x22, #36]
    lsl w8, w8, #2
    add w23, w23, w8
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COMMA
    cmp w14, #10
    b.ne wgsl_scan_module.sf_loop
    call wgsl_next_tok
    b wgsl_scan_module.sf_loop
wgsl_scan_module.sf_skip_field:
    call wgsl_next_tok
    b wgsl_scan_module.sf_loop
wgsl_scan_module.sf_end:
    str w23, [x22, #40]    // mov [r13 + WS_SIZE_B], r14d
    call wgsl_next_tok
    b wgsl_scan_module.top_loop
wgsl_scan_module.skip_struct:
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LBRACE
    cmp w14, #5
    b.ne wgsl_scan_module.top_loop
    call _skip_brace_block
    b wgsl_scan_module.top_loop

// --- var<uniform|storage[, read|read_write]> name: type; ---
wgsl_scan_module.do_var:
    call wgsl_next_tok
    mov w23, #3    // mov r14d, GB_STORAGE_RW  ; default kind
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LT
    cmp w14, #30
    b.ne wgsl_scan_module.var_name
    call wgsl_next_tok
    adrp x0, kw_uniform
    add x0, x0, :lo12:kw_uniform
    mov w1, #7
    call tok_is_kw
    cbz w8, wgsl_scan_module.var_chk_st
    mov w23, #1    // mov r14d, GB_UNIFORM
    mov w14, #1    // mov dword [rbx + CTX_HAS_UNIFORM], 1
    str w14, [x19, #168]
    b wgsl_scan_module.var_skip_ang
wgsl_scan_module.var_chk_st:
    adrp x0, kw_storage
    add x0, x0, :lo12:kw_storage
    mov w1, #7
    call tok_is_kw
    cbz w8, wgsl_scan_module.var_skip_ang
    mov w23, #2    // mov r14d, GB_STORAGE_R  ; default storage read unless read_write
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COMMA
    cmp w14, #10
    b.ne wgsl_scan_module.var_skip_ang
    call wgsl_next_tok
    adrp x0, kw_read_write
    add x0, x0, :lo12:kw_read_write
    mov w1, #10
    call tok_is_kw
    cbz w8, wgsl_scan_module.var_skip_ang
    mov w23, #3    // mov r14d, GB_STORAGE_RW
wgsl_scan_module.var_skip_ang:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_GT
    cmp w14, #32
    b.eq wgsl_scan_module.var_gt
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
    call wgsl_next_tok
    b wgsl_scan_module.var_skip_ang
wgsl_scan_module.var_gt:
    call wgsl_next_tok

wgsl_scan_module.var_name:
    ldr w8, [x19, #156]    // mov eax, [rbx + CTX_GLOBAL_CNT]
    cmp w8, #16    // cmp eax, MAX_GLOBALS
    b.hs wgsl_scan_module.skip_to_semi
    lsl x22, x8, #6    // imul r13, rax, WG_SIZE
    add x22, x19, x22    // lea r13, [rbx + CTX_GLOBALS + r13]
    add x22, x22, #4096
    add x22, x22, #960
    mov x0, x22    // lea rdi, [r13 + WG_NAME]
    mov w1, #32
    call copy_tok_name
    str w8, [x22, #32]    // mov [r13 + WG_NLEN], eax
    str w23, [x22, #36]    // mov [r13 + WG_KIND], r14d
    mov w14, #-1    // mov dword [r13 + WG_STRUCT], -1
    str w14, [x22, #40]
    mov w14, #1    // mov dword [r13 + WG_COMPS], 1
    str w14, [x22, #44]
    ldr w14, [x19, #156]    // inc dword [rbx + CTX_GLOBAL_CNT]
    add w14, w14, #1
    str w14, [x19, #156]
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COLON
    cmp w14, #11
    b.ne wgsl_scan_module.skip_to_semi
    call wgsl_next_tok
    call parse_wgsl_type
    str w8, [x22, #44]    // mov [r13 + WG_COMPS], eax
    str w2, [x22, #40]    // mov [r13 + WG_STRUCT], edx
    b wgsl_scan_module.skip_to_semi

// --- const NAME [: f32] = literal; ---
wgsl_scan_module.do_const:
    call wgsl_next_tok
    ldr w8, [x19, #156]    // mov eax, [rbx + CTX_GLOBAL_CNT]
    cmp w8, #16    // cmp eax, MAX_GLOBALS
    b.hs wgsl_scan_module.skip_to_semi
    lsl x22, x8, #6    // imul r13, rax, WG_SIZE
    add x22, x19, x22    // lea r13, [rbx + CTX_GLOBALS + r13]
    add x22, x22, #4096
    add x22, x22, #960
    mov x0, x22    // lea rdi, [r13 + WG_NAME]
    mov w1, #32
    call copy_tok_name
    str w8, [x22, #32]    // mov [r13 + WG_NLEN], eax
    mov w14, #4    // mov dword [r13 + WG_KIND], GB_CONST
    str w14, [x22, #36]
    mov w14, #-1    // mov dword [r13 + WG_STRUCT], -1
    str w14, [x22, #40]
    mov w14, #1    // mov dword [r13 + WG_COMPS], 1
    str w14, [x22, #44]
    ldr w14, [x19, #156]    // inc dword [rbx + CTX_GLOBAL_CNT]
    add w14, w14, #1
    str w14, [x19, #156]
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COLON
    cmp w14, #11
    b.ne wgsl_scan_module.c_eq
    call wgsl_next_tok
    call parse_wgsl_type
    str w8, [x22, #44]    // mov [r13 + WG_COMPS], eax
wgsl_scan_module.c_eq:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_ASSIGN
    cmp w14, #21
    b.ne wgsl_scan_module.skip_to_semi
    call wgsl_next_tok
    mov w23, #0    // neg flag
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_MINUS
    cmp w14, #16
    b.ne wgsl_scan_module.c_val
    mov w23, #1
    call wgsl_next_tok
wgsl_scan_module.c_val:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_NUM
    cmp w14, #1
    b.ne wgsl_scan_module.skip_to_semi
    ldr w8, [x19, #48]    // mov eax, [rbx + CTX_TOK_F32]
    cbz w23, wgsl_scan_module.c_st
    eor w8, w8, #0x80000000
wgsl_scan_module.c_st:
    str w8, [x22, #48]    // mov [r13 + WG_CONST], eax
    b wgsl_scan_module.skip_to_semi

wgsl_scan_module.skip_to_semi:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.eq wgsl_scan_module.semi_ok
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
    call wgsl_next_tok
    b wgsl_scan_module.skip_to_semi
wgsl_scan_module.semi_ok:
    call wgsl_next_tok
    b wgsl_scan_module.top_loop

// --- fn name(params) [-> ret_type] { body } ---
wgsl_scan_module.do_fn:
    call wgsl_next_tok
    ldr w8, [x19, #160]    // mov eax, [rbx + CTX_FUNC_CNT]
    cmp w8, #16    // cmp eax, MAX_FUNCS
    b.hs wgsl_scan_module.fn_skip
    mov x13, #320    // imul r13, rax, WFN_SIZE
    mul x22, x8, x13
    add x22, x19, x22    // lea r13, [rbx + CTX_FUNCS + r13]
    add x22, x22, #4096
    add x22, x22, #2048
    mov x0, x22    // lea rdi, [r13 + WFN_NAME]
    mov w1, #32
    call copy_tok_name
    str w8, [x22, #32]    // mov [r13 + WFN_NLEN], eax
    str w21, [x22, #36]    // mov [r13 + WFN_STAGE], r12d
    str wzr, [x22, #48]    // mov dword [r13 + WFN_RET_COMPS], 0
    str wzr, [x22, #52]    // mov dword [r13 + WFN_PCNT], 0
    ldr w14, [x19, #160]    // inc dword [rbx + CTX_FUNC_CNT]
    add w14, w14, #1
    str w14, [x19, #160]
    call wgsl_next_tok

    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.ne wgsl_scan_module.fn_skip
    call wgsl_next_tok

wgsl_scan_module.param_loop:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.eq wgsl_scan_module.param_end
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
    mov w23, #0    // builtin kind
wgsl_scan_module.pa_loop:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_AT
    cmp w14, #13
    b.ne wgsl_scan_module.pa_name
    call wgsl_next_tok
    adrp x0, kw_builtin
    add x0, x0, :lo12:kw_builtin
    mov w1, #7
    call tok_is_kw
    cbz w8, wgsl_scan_module.pa_chk_loc
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.ne wgsl_scan_module.pa_loop
    call wgsl_next_tok
    adrp x0, kw_gid
    add x0, x0, :lo12:kw_gid
    mov w1, #20
    call tok_is_kw
    cbz w8, wgsl_scan_module.pb_pos
    mov w23, #1    // mov r14d, BI_GID
    b wgsl_scan_module.pa_close
wgsl_scan_module.pb_pos:
    adrp x0, kw_position
    add x0, x0, :lo12:kw_position
    mov w1, #8
    call tok_is_kw
    cbz w8, wgsl_scan_module.pb_lid
    mov w23, #2    // mov r14d, BI_POS
    b wgsl_scan_module.pa_close
wgsl_scan_module.pb_lid:
    adrp x0, kw_lid
    add x0, x0, :lo12:kw_lid
    mov w1, #19
    call tok_is_kw
    cbz w8, wgsl_scan_module.pb_wid
    mov w23, #3    // mov r14d, BI_LID
    b wgsl_scan_module.pa_close
wgsl_scan_module.pb_wid:
    adrp x0, kw_wid
    add x0, x0, :lo12:kw_wid
    mov w1, #12
    call tok_is_kw
    cbz w8, wgsl_scan_module.pa_close
    mov w23, #4    // mov r14d, BI_WID
    b wgsl_scan_module.pa_close
wgsl_scan_module.pa_chk_loc:
    adrp x0, kw_location
    add x0, x0, :lo12:kw_location
    mov w1, #8
    call tok_is_kw
    cbz w8, wgsl_scan_module.pa_unk
    mov w23, #5    // mov r14d, BI_UV
wgsl_scan_module.pa_unk:
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.ne wgsl_scan_module.pa_loop
wgsl_scan_module.pa_close:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.eq wgsl_scan_module.pa_cl_ok
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
    call wgsl_next_tok
    b wgsl_scan_module.pa_close
wgsl_scan_module.pa_cl_ok:
    call wgsl_next_tok
    b wgsl_scan_module.pa_loop

wgsl_scan_module.pa_name:
    ldr w8, [x22, #52]    // mov eax, [r13 + WFN_PCNT]
    cmp w8, #8    // cmp eax, MAX_PARAMS
    b.hs wgsl_scan_module.pa_skip
    lsl x24, x8, #5    // imul r15, rax, WP_SIZE
    add x24, x22, x24    // lea r15, [r13 + WFN_PARAMS + r15]
    add x24, x24, #64
    mov x0, x24    // lea rdi, [r15 + WP_NAME]
    mov w1, #20
    call copy_tok_name
    str w8, [x24, #20]    // mov [r15 + WP_NLEN], eax
    str w23, [x24, #28]    // mov [r15 + WP_BUILTIN], r14d
    mov w14, #1    // mov dword [r15 + WP_COMPS], 1
    str w14, [x24, #24]
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COLON
    cmp w14, #11
    b.ne wgsl_scan_module.pa_comma
    call wgsl_next_tok
    call parse_wgsl_type
    str w8, [x24, #24]    // mov [r15 + WP_COMPS], eax
    ldr w14, [x22, #52]    // inc dword [r13 + WFN_PCNT]
    add w14, w14, #1
    str w14, [x22, #52]
wgsl_scan_module.pa_comma:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COMMA
    cmp w14, #10
    b.ne wgsl_scan_module.param_loop
    call wgsl_next_tok
    b wgsl_scan_module.param_loop
wgsl_scan_module.pa_skip:
    call wgsl_next_tok
    b wgsl_scan_module.param_loop

wgsl_scan_module.param_end:
    call wgsl_next_tok    // skip ')'
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_ARROW
    cmp w14, #14
    b.ne wgsl_scan_module.fn_body
    call wgsl_next_tok
// Skip optional return @location(0) / @builtin(...)
wgsl_scan_module.ret_attr:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_AT
    cmp w14, #13
    b.ne wgsl_scan_module.ret_type
    call wgsl_next_tok
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.ne wgsl_scan_module.ret_attr
wgsl_scan_module.ra_cl:
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.eq wgsl_scan_module.ra_ok
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
    b wgsl_scan_module.ra_cl
wgsl_scan_module.ra_ok:
    call wgsl_next_tok
    b wgsl_scan_module.ret_attr
wgsl_scan_module.ret_type:
    call parse_wgsl_type
    str w8, [x22, #48]    // mov [r13 + WFN_RET_COMPS], eax

wgsl_scan_module.fn_body:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LBRACE
    cmp w14, #5
    b.ne wgsl_scan_module.top_loop
    ldr x8, [x19, #336]    // mov rax, [rbx + CTX_CUR_TOK_START]
    str x8, [x22, #40]    // mov [r13 + WFN_BODY_POS], rax
    call _skip_brace_block
    b wgsl_scan_module.top_loop

wgsl_scan_module.fn_skip:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LBRACE
    cmp w14, #5
    b.eq wgsl_scan_module.fn_sk_blk
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, wgsl_scan_module.done
    call wgsl_next_tok
    b wgsl_scan_module.fn_skip
wgsl_scan_module.fn_sk_blk:
    call _skip_brace_block
    b wgsl_scan_module.top_loop

wgsl_scan_module.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// 8. Symbol Lookup Helpers
// ============================================================================

// find_local(rdi=name, rsi=len) -> rax = WgLocal* or 0 (searches newest-first for shadowing!)
find_local:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    ldr w23, [x19, #164]    // mov r14d, [rbx + CTX_LOCAL_CNT]
find_local.loop:
    subs w23, w23, #1
    b.mi find_local.miss
    mov x13, #48    // imul rax, r14, WL_SIZE
    mul x8, x23, x13
    add x0, x19, x8    // lea rdi, [rbx + CTX_LOCALS + rax + WL_NAME]
    add x0, x0, #8192
    add x0, x0, #3072
    add x16, x19, x8    // mov esi, [rbx + CTX_LOCALS + rax + WL_NLEN]
    ldr w1, [x16, #11296]
    mov x2, x21
    mov x3, x22
    call str_eq
    cbnz w8, find_local.hit
    b find_local.loop
find_local.hit:
    mov x13, #48    // imul rax, r14, WL_SIZE
    mul x8, x23, x13
    add x8, x19, x8    // lea rax, [rbx + CTX_LOCALS + rax]
    add x8, x8, #8192
    add x8, x8, #3072
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return
find_local.miss:
    mov w8, #0
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// add_local(rdi=name, rsi=len, edx=slot, ecx=comps) -> rax = WgLocal*
add_local:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    ldr w8, [x19, #164]    // mov eax, [rbx + CTX_LOCAL_CNT]
    cmp w8, #96    // cmp eax, MAX_LOCALS
    b.hs add_local.full
    mov x13, #48    // imul r12, rax, WL_SIZE
    mul x21, x8, x13
    add x21, x19, x21    // lea r12, [rbx + CTX_LOCALS + r12]
    add x21, x21, #8192
    add x21, x21, #3072
    mov w22, w2
    mov w23, w3
    cmp x1, #31
    b.ls add_local.l_ok
    mov w1, #31
add_local.l_ok:
    str w1, [x21, #32]    // mov [r12 + WL_NLEN], esi
    str x1, [x28, #-8]!
    mov x2, x1
    mov x1, x0
    mov x0, x21    // lea rdi, [r12 + WL_NAME]
    call mem_copy
    ldr x1, [x28], #8
    strb wzr, [x21, x1]    // mov byte [r12 + WL_NAME + rsi], 0
    str w22, [x21, #36]    // mov [r12 + WL_SLOT], r13d
    str w23, [x21, #40]    // mov [r12 + WL_COMPS], r14d
    ldr w14, [x19, #164]    // inc dword [rbx + CTX_LOCAL_CNT]
    add w14, w14, #1
    str w14, [x19, #164]
    mov x8, x21
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return
add_local.full:
    mov w14, #1    // mov dword [rbx + CTX_ERR], 1
    str w14, [x19, #28]
    mov w8, #0
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// find_global(rdi=name, rsi=len) -> rax = WgGlobal* or 0
find_global:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov w23, #0
find_global.loop:
    ldr w15, [x19, #156]    // cmp r14d, [rbx + CTX_GLOBAL_CNT]
    cmp w23, w15
    b.hs find_global.miss
    lsl x8, x23, #6    // imul rax, r14, WG_SIZE
    add x0, x19, x8    // lea rdi, [rbx + CTX_GLOBALS + rax + WG_NAME]
    add x0, x0, #4096
    add x0, x0, #960
    add x16, x19, x8    // mov esi, [rbx + CTX_GLOBALS + rax + WG_NLEN]
    ldr w1, [x16, #5088]
    mov x2, x21
    mov x3, x22
    call str_eq
    cbnz w8, find_global.hit
    add w23, w23, #1
    b find_global.loop
find_global.hit:
    lsl x8, x23, #6    // imul rax, r14, WG_SIZE
    add x8, x19, x8    // lea rax, [rbx + CTX_GLOBALS + rax]
    add x8, x8, #4096
    add x8, x8, #960
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return
find_global.miss:
    mov w8, #0
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// find_func(rdi=name, rsi=len) -> rax = WgFunc* or 0
find_func:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov w23, #0
find_func.loop:
    ldr w15, [x19, #160]    // cmp r14d, [rbx + CTX_FUNC_CNT]
    cmp w23, w15
    b.hs find_func.miss
    mov x13, #320    // imul rax, r14, WFN_SIZE
    mul x8, x23, x13
    add x0, x19, x8    // lea rdi, [rbx + CTX_FUNCS + rax + WFN_NAME]
    add x0, x0, #4096
    add x0, x0, #2048
    add x16, x19, x8    // mov esi, [rbx + CTX_FUNCS + rax + WFN_NLEN]
    ldr w1, [x16, #6176]
    mov x2, x21
    mov x3, x22
    call str_eq
    cbnz w8, find_func.hit
    add w23, w23, #1
    b find_func.loop
find_func.hit:
    mov x13, #320    // imul rax, r14, WFN_SIZE
    mul x8, x23, x13
    add x8, x19, x8    // lea rax, [rbx + CTX_FUNCS + rax]
    add x8, x8, #4096
    add x8, x8, #2048
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return
find_func.miss:
    mov w8, #0
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// find_struct_field(edi=struct_idx, rsi=fname, rdx=flen) -> rax = WgField* or 0
find_struct_field:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    ldr w15, [x19, #152]    // cmp edi, [rbx + CTX_STRUCT_CNT]
    cmp w0, w15
    b.hs find_struct_field.miss
    mov x13, #576    // imul rax, rdi, WS_SIZE
    mul x8, x0, x13
    add x21, x19, x8    // lea r12, [rbx + CTX_STRUCTS + rax]
    add x21, x21, #384
    mov x22, x1
    mov x23, x2
    mov w24, #0
find_struct_field.loop:
    ldr w15, [x21, #36]    // cmp r15d, [r12 + WS_FCNT]
    cmp w24, w15
    b.hs find_struct_field.miss
    lsl x8, x24, #5    // imul rax, r15, WF_SIZE
    add x0, x21, x8    // lea rdi, [r12 + WS_FIELDS + rax + WF_NAME]
    add x0, x0, #64
    add x16, x21, x8    // mov esi, [r12 + WS_FIELDS + rax + WF_NLEN]
    ldr w1, [x16, #84]
    mov x2, x22
    mov x3, x23
    call str_eq
    cbnz w8, find_struct_field.hit
    add w24, w24, #1
    b find_struct_field.loop
find_struct_field.hit:
    lsl x8, x24, #5    // imul rax, r15, WF_SIZE
    add x8, x21, x8    // lea rax, [r12 + WS_FIELDS + rax]
    add x8, x8, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return
find_struct_field.miss:
    mov w8, #0
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// 9. WGSL Expression & Builtin Compiler
//    Returns (eax = slot, edx = comps)
// ============================================================================

// Materialize pending FMA (a * b) if CTX_FMA_PEND == 1
_flush_fma_pending:
    // cmp dword [rbx + CTX_FMA_PEND], 0
    ldr w14, [x19, #172]
    cbz w14, _flush_fma_pending.done
    str wzr, [x19, #172]    // mov dword [rbx + CTX_FMA_PEND], 0
    ldr w0, [x19, #176]    // mov edi, [rbx + CTX_FMA_A_SLOT]
    ldr w1, [x19, #180]    // mov esi, [rbx + CTX_FMA_A_COMPS]
    ldr w2, [x19, #184]    // mov edx, [rbx + CTX_FMA_B_SLOT]
    ldr w3, [x19, #188]    // mov ecx, [rbx + CTX_FMA_B_COMPS]
    mov w14, #89    // mul
    bfi x4, x14, #0, #8
    b emit_binop_vec
_flush_fma_pending.done:
    return

parse_expr:
    b parse_or

// parse_or(): parse_and ('||' parse_and)*
parse_or:
    stp x22, x21, [x28, #-16]!
    call parse_and
    mov w21, w8
    mov w22, w2
parse_or.loop:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_OR
    cmp w14, #35
    b.ne parse_or.done
    call wgsl_next_tok
    call parse_and
    mov w0, w21
    mov w1, w22
    mov w3, w2
    mov w2, w8
    mov w14, #86    // or
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w21, w8
    mov w22, w2
    b parse_or.loop
parse_or.done:
    mov w8, w21
    mov w2, w22
    ldp x22, x21, [x28], #16
    return

// parse_and(): parse_cmp ('&&' parse_cmp)*
parse_and:
    stp x22, x21, [x28, #-16]!
    call parse_cmp
    mov w21, w8
    mov w22, w2
parse_and.loop:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_AND
    cmp w14, #34
    b.ne parse_and.done
    call wgsl_next_tok
    call parse_cmp
    mov w0, w21
    mov w1, w22
    mov w3, w2
    mov w2, w8
    mov w14, #84    // and
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w21, w8
    mov w22, w2
    b parse_and.loop
parse_and.done:
    mov w8, w21
    mov w2, w22
    ldp x22, x21, [x28], #16
    return

// parse_cmp(): parse_add (('=='|'!='|'<'|'<='|'>'|'>=') parse_add)?
parse_cmp:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    call parse_add
    mov w21, w8    // lhs_slot
    mov w22, w2    // lhs_comps
    ldr w8, [x19, #24]    // mov eax, [rbx + CTX_TOK]
    cmp w8, #28    // cmp eax, T_EQ
    b.lo parse_cmp.done
    cmp w8, #33    // cmp eax, T_GE
    b.hi parse_cmp.done
    mov w23, w8
    call wgsl_next_tok
    call parse_add    // eax=rhs_slot, edx=rhs_comps
    mov w24, w8

// Compare component 0 (or component-wise)
    mov w0, #1
    call alloc_slots
    str x8, [x28, #-8]!    // out_slot

// For '>' and '>=', swap operands and use LT(1) / LE(2)
    cmp w23, #32    // cmp r14d, T_GT
    b.eq parse_cmp.swap_lt
    cmp w23, #33    // cmp r14d, T_GE
    b.eq parse_cmp.swap_le

    mov w0, w21
    mov w1, #0
    call emit_load_slot
    mov w0, w24
    mov w1, #1
    call emit_load_slot
    mov w0, #0    // EQ=0
    cmp w23, #28    // cmp r14d, T_EQ
    b.eq parse_cmp.do_cmp
    mov w0, #4    // NEQ=4
    cmp w23, #29    // cmp r14d, T_NEQ
    b.eq parse_cmp.do_cmp
    mov w0, #1    // LT=1
    cmp w23, #30    // cmp r14d, T_LT
    b.eq parse_cmp.do_cmp
    mov w0, #2    // LE=2
    b parse_cmp.do_cmp

parse_cmp.swap_lt:
    mov w0, w24
    mov w1, #0
    call emit_load_slot
    mov w0, w21
    mov w1, #1
    call emit_load_slot
    mov w0, #1
    b parse_cmp.do_cmp

parse_cmp.swap_le:
    mov w0, w24
    mov w1, #0
    call emit_load_slot
    mov w0, w21
    mov w1, #1
    call emit_load_slot
    mov w0, #2

parse_cmp.do_cmp:
    call emit_cmp_r0_r1
    ldr x21, [x28], #8    // out_slot
    mov w0, w21
    mov w1, #0
    call emit_store_slot
    mov w22, #1

parse_cmp.done:
    mov w8, w21
    mov w2, w22
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// parse_add(): fuses (a * b + c) AND (c + a * b) directly into vfmadd231ps!
parse_add:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #32

    str wzr, [x19, #328]    // mov dword [rbx + CTX_RHS_PLUS], 0
    call parse_mul
    mov w21, w8
    mov w22, w2

parse_add.loop:
    ldr w8, [x19, #24]    // mov eax, [rbx + CTX_TOK]
    cmp w8, #15    // cmp eax, T_PLUS
    b.eq parse_add.is_plus
    cmp w8, #16    // cmp eax, T_MINUS
    b.eq parse_add.is_minus
// If a pending FMA remains and no '+', materialize the mul now
    // cmp dword [rbx + CTX_FMA_PEND], 0
    ldr w14, [x19, #172]
    cbz w14, parse_add.done
    call _flush_fma_pending
    mov w21, w8
    mov w22, w2
    b parse_add.done

parse_add.is_plus:
    // cmp dword [rbx + CTX_FMA_PEND], 0
    ldr w14, [x19, #172]
    cbz w14, parse_add.plus_normal
// Fuse LHS (a * b) + RHS (c) -> vfmadd231ps!
    ldr w8, [x19, #176]    // mov eax, [rbx + CTX_FMA_A_SLOT]
    str w8, [x28]
    ldr w8, [x19, #180]    // mov eax, [rbx + CTX_FMA_A_COMPS]
    str w8, [x28, #4]
    ldr w8, [x19, #184]    // mov eax, [rbx + CTX_FMA_B_SLOT]
    str w8, [x28, #8]
    ldr w8, [x19, #188]    // mov eax, [rbx + CTX_FMA_B_COMPS]
    str w8, [x28, #12]
    str wzr, [x19, #172]    // mov dword [rbx + CTX_FMA_PEND], 0
    call wgsl_next_tok
    str wzr, [x19, #328]    // mov dword [rbx + CTX_RHS_PLUS], 0
    call parse_mul
    // cmp dword [rbx + CTX_FMA_PEND], 0
    ldr w14, [x19, #172]
    cbz w14, parse_add.lhs_fma_rhs_ok
    call _flush_fma_pending
parse_add.lhs_fma_rhs_ok:
    mov w4, w8
    mov w5, w2
    ldr w0, [x28]
    ldr w1, [x28, #4]
    ldr w2, [x28, #8]
    ldr w3, [x28, #12]
    call emit_fma_vec
    mov w21, w8
    mov w22, w2
    b parse_add.loop

parse_add.plus_normal:
    call wgsl_next_tok
    mov w14, #1    // mov dword [rbx + CTX_RHS_PLUS], 1
    str w14, [x19, #328]
    call parse_mul
    str wzr, [x19, #328]    // mov dword [rbx + CTX_RHS_PLUS], 0
    // cmp dword [rbx + CTX_FMA_PEND], 0
    ldr w14, [x19, #172]
    cbz w14, parse_add.do_add
// Fuse LHS (c) + RHS (a * b) -> vfmadd231ps!
    str wzr, [x19, #172]    // mov dword [rbx + CTX_FMA_PEND], 0
    ldr w0, [x19, #176]    // mov edi, [rbx + CTX_FMA_A_SLOT]
    ldr w1, [x19, #180]    // mov esi, [rbx + CTX_FMA_A_COMPS]
    ldr w2, [x19, #184]    // mov edx, [rbx + CTX_FMA_B_SLOT]
    ldr w3, [x19, #188]    // mov ecx, [rbx + CTX_FMA_B_COMPS]
    mov w4, w21
    mov w5, w22
    call emit_fma_vec
    mov w21, w8
    mov w22, w2
    b parse_add.loop

parse_add.do_add:
    mov w0, w21
    mov w1, w22
    mov w3, w2
    mov w2, w8
    mov w14, #88    // add
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w21, w8
    mov w22, w2
    b parse_add.loop

parse_add.is_minus:
    // cmp dword [rbx + CTX_FMA_PEND], 0
    ldr w14, [x19, #172]
    cbz w14, parse_add.min_ok
    call _flush_fma_pending
    mov w21, w8
    mov w22, w2
parse_add.min_ok:
    call wgsl_next_tok
    str wzr, [x19, #328]    // mov dword [rbx + CTX_RHS_PLUS], 0
    call parse_mul
    // cmp dword [rbx + CTX_FMA_PEND], 0
    ldr w14, [x19, #172]
    cbz w14, parse_add.min_rhs_ok
    call _flush_fma_pending
parse_add.min_rhs_ok:
    mov w0, w21
    mov w1, w22
    mov w3, w2
    mov w2, w8
    mov w14, #92    // sub
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w21, w8
    mov w22, w2
    b parse_add.loop

parse_add.done:
    mov w8, w21
    mov w2, w22
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// parse_mul(): defers a * b when followed by '+' or when CTX_RHS_PLUS==1
parse_mul:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    ldr w24, [x19, #328]    // mov r15d, [rbx + CTX_RHS_PLUS]
    str wzr, [x19, #328]    // mov dword [rbx + CTX_RHS_PLUS], 0
    call parse_unary
    mov w21, w8
    mov w22, w2
parse_mul.loop:
    ldr w8, [x19, #24]    // mov eax, [rbx + CTX_TOK]
    cmp w8, #17    // cmp eax, T_STAR
    b.eq parse_mul.do_star
    cmp w8, #18    // cmp eax, T_SLASH
    b.eq parse_mul.do_slash
    cmp w8, #19    // cmp eax, T_PERCENT
    b.eq parse_mul.do_mod
    b parse_mul.done

parse_mul.do_star:
    call wgsl_next_tok
    call parse_unary    // eax=b_slot, edx=b_comps
// Check if we can defer for FMA: next token is NOT *, /, % AND (next is '+' OR r15d==1)
    ldr w3, [x19, #24]    // mov ecx, [rbx + CTX_TOK]
    cmp w3, #17    // cmp ecx, T_STAR
    b.eq parse_mul.emit_mul_now
    cmp w3, #18    // cmp ecx, T_SLASH
    b.eq parse_mul.emit_mul_now
    cmp w3, #19    // cmp ecx, T_PERCENT
    b.eq parse_mul.emit_mul_now
    cmp w3, #15    // cmp ecx, T_PLUS
    b.eq parse_mul.defer_fma
    cbnz w24, parse_mul.defer_fma
parse_mul.emit_mul_now:
    mov w0, w21
    mov w1, w22
    mov w3, w2
    mov w2, w8
    mov w14, #89    // mul
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w21, w8
    mov w22, w2
    b parse_mul.loop

parse_mul.defer_fma:
    mov w14, #1    // mov dword [rbx + CTX_FMA_PEND], 1
    str w14, [x19, #172]
    str w21, [x19, #176]    // mov [rbx + CTX_FMA_A_SLOT], r12d
    str w22, [x19, #180]    // mov [rbx + CTX_FMA_A_COMPS], r13d
    str w8, [x19, #184]    // mov [rbx + CTX_FMA_B_SLOT], eax
    str w2, [x19, #188]    // mov [rbx + CTX_FMA_B_COMPS], edx
    b parse_mul.done

parse_mul.do_slash:
    call wgsl_next_tok
    call parse_unary
    mov w0, w21
    mov w1, w22
    mov w3, w2
    mov w2, w8
    mov w14, #94    // div
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w21, w8
    mov w22, w2
    b parse_mul.loop

parse_mul.do_mod:
// a % b = a - b * floor(a / b)
    call wgsl_next_tok
    call parse_unary
    str x8, [x28, #-8]!    // b_slot
    str x2, [x28, #-8]!    // b_comps
    mov w0, w21
    mov w1, w22
    mov w3, w2
    mov w2, w8
    mov w14, #94    // a / b
    bfi x4, x14, #0, #8
    call emit_binop_vec
// floor(a / b) in-place
    mov w23, w8
    str x2, [x28, #-8]!
    mov w3, #0
parse_mul.mf_loop:
    cmp w3, w2
    b.hs parse_mul.mf_done
    stp x2, x3, [x28, #-16]!
    add w0, w23, w3
    mov w1, #0
    call emit_load_slot
    call emit_floor_r0
    ldp x2, x3, [x28], #16
    stp x2, x3, [x28, #-16]!
    add w0, w23, w3
    mov w1, #0
    call emit_store_slot
    ldp x2, x3, [x28], #16
    add w3, w3, #1
    b parse_mul.mf_loop
parse_mul.mf_done:
    ldr x2, [x28], #8    // q_comps
    ldr x3, [x28], #8    // b_comps
    ldr x8, [x28], #8    // b_slot
    mov w0, w23
    mov w1, w2
    mov w2, w8
    mov w14, #89    // floor(a/b) * b
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w0, w21
    mov w1, w22
    mov w3, w2
    mov w2, w8
    mov w14, #92    // a - b*floor(a/b)
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w21, w8
    mov w22, w2
    b parse_mul.loop

parse_mul.done:
    mov w8, w21
    mov w2, w22
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// parse_unary(): ('-'|'!'|'+') parse_unary | parse_postfix
parse_unary:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_MINUS
    cmp w14, #16
    b.eq parse_unary.neg
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_BANG
    cmp w14, #20
    b.eq parse_unary.not
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_PLUS
    cmp w14, #15
    b.eq parse_unary.plus
    call parse_postfix
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return
parse_unary.plus:
    call wgsl_next_tok
    call parse_unary
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return
parse_unary.neg:
    call wgsl_next_tok
    call parse_unary
    mov w21, w8
    mov w22, w2
    mov w0, w22
    call alloc_slots
    mov w23, w8
    mov w3, #0
parse_unary.neg_l:
    cmp w3, w22
    b.hs parse_unary.neg_d
    str x3, [x28, #-8]!
    add w0, w21, w3
    mov w1, #0
    call emit_load_slot
    call emit_neg_r0
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    add w0, w23, w3
    mov w1, #0
    call emit_store_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b parse_unary.neg_l
parse_unary.neg_d:
    mov w8, w23
    mov w2, w22
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return
parse_unary.not:
    call wgsl_next_tok
    call parse_unary
    mov w21, w8
    mov w0, #1
    call alloc_slots
    mov w23, w8
// ~mask = vandnps(mask, all_ones)
    mov w0, w21
    mov w1, #0
    call emit_load_slot
    mov w0, #0    // slot 0 = all_ones
    mov w1, #1
    call emit_load_slot
    mov w14, #85    // andn (~r0 & r1)
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    mov w0, w23
    mov w1, #0
    call emit_store_slot
    mov w8, w23
    mov w2, #1
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// swizzle_char_idx(al=ch) -> eax = 0..3 or -1
swizzle_char_idx:
    and w14, w8, #0xff
    cmp w14, #120
    b.eq swizzle_char_idx.c0
    and w14, w8, #0xff
    cmp w14, #114
    b.eq swizzle_char_idx.c0
    and w14, w8, #0xff
    cmp w14, #121
    b.eq swizzle_char_idx.c1
    and w14, w8, #0xff
    cmp w14, #103
    b.eq swizzle_char_idx.c1
    and w14, w8, #0xff
    cmp w14, #122
    b.eq swizzle_char_idx.c2
    and w14, w8, #0xff
    cmp w14, #98
    b.eq swizzle_char_idx.c2
    and w14, w8, #0xff
    cmp w14, #119
    b.eq swizzle_char_idx.c3
    and w14, w8, #0xff
    cmp w14, #97
    b.eq swizzle_char_idx.c3
    mov w8, #-1
    return
swizzle_char_idx.c0:
    mov w8, #0
    return
swizzle_char_idx.c1:
    mov w8, #1
    return
swizzle_char_idx.c2:
    mov w8, #2
    return
swizzle_char_idx.c3:
    mov w8, #3
    return

// parse_postfix(): parse_primary ('.' swizzle)*
parse_postfix:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    call parse_primary
    mov w21, w8    // slot
    mov w22, w2    // comps
parse_postfix.sw_loop:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_DOT
    cmp w14, #12
    b.ne parse_postfix.done
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_IDENT
    cmp w14, #2
    b.ne parse_postfix.done
    ldr x23, [x19, #32]    // mov r14, [rbx + CTX_TOK_PTR]
    ldr x24, [x19, #40]    // mov r15, [rbx + CTX_TOK_LEN]
    cmp x24, #1
    b.lo parse_postfix.sw_next
    cmp x24, #4
    b.hi parse_postfix.sw_next
// Fast path: single-component swizzle -> just offset slot!
    cmp x24, #1
    b.ne parse_postfix.sw_multi
    ldrb w14, [x23]
    bfi x8, x14, #0, #8
    call swizzle_char_idx
    cmp w8, #0
    b.mi parse_postfix.sw_next
    cmp w8, w22
    b.lt parse_postfix.sw1_ok
    mov w8, #0
parse_postfix.sw1_ok:
    add w21, w21, w8
    mov w22, #1
    b parse_postfix.sw_next

parse_postfix.sw_multi:
    mov w0, w24
    call alloc_slots
    str x8, [x28, #-8]!    // out_slot
    mov w3, #0
parse_postfix.sm_l:
    cmp x3, x24
    b.hs parse_postfix.sm_d
    ldrb w14, [x23, x3]
    bfi x8, x14, #0, #8
    call swizzle_char_idx
    cmp w8, #0
    b.pl parse_postfix.sm_iok
    mov w8, #0
parse_postfix.sm_iok:
    cmp w8, w22
    b.lt parse_postfix.sm_rok
    mov w8, #0
parse_postfix.sm_rok:
    str x3, [x28, #-8]!
    add w0, w21, w8
    mov w1, #0
    call emit_load_slot
    ldr x3, [x28], #8
    ldr x8, [x28]
    str x3, [x28, #-8]!
    add w0, w8, w3
    mov w1, #0
    call emit_store_slot
    ldr x3, [x28], #8
    add x3, x3, #1
    b parse_postfix.sm_l
parse_postfix.sm_d:
    ldr x21, [x28], #8
    mov w22, w24
parse_postfix.sw_next:
    call wgsl_next_tok
    b parse_postfix.sw_loop
parse_postfix.done:
    mov w8, w21
    mov w2, w22
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// parse_primary(): literals, (expr), vec constructors, builtins, locals, globals, user fns
parse_primary:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #72

    ldr w8, [x19, #24]    // mov eax, [rbx + CTX_TOK]
    cmp w8, #1    // cmp eax, T_NUM
    b.eq parse_primary.lit_num
    cmp w8, #3    // cmp eax, T_LPAREN
    b.eq parse_primary.paren
    cmp w8, #2    // cmp eax, T_IDENT
    b.eq parse_primary.ident
// Fallback: 0.0
    mov w0, #1
    call alloc_slots
    mov w21, w8
    mov w0, w21
    call emit_zero_slot
    mov w8, w21
    mov w2, #1
    b parse_primary.ret_out

parse_primary.lit_num:
    ldr w21, [x19, #48]    // mov r12d, [rbx + CTX_TOK_F32]
    call wgsl_next_tok
    mov w0, #1
    call alloc_slots
    mov w22, w8
    mov w0, w21
    mov w1, w22
    call emit_bcast_const
    mov w8, w22
    mov w2, #1
    b parse_primary.ret_out

parse_primary.paren:
    call wgsl_next_tok
    call parse_expr
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.ne parse_primary.ret_out
    stp x2, x8, [x28, #-16]!
    call wgsl_next_tok
    ldp x2, x8, [x28], #16
    b parse_primary.ret_out

parse_primary.ident:
// Check true / false
    adrp x0, kw_true
    add x0, x0, :lo12:kw_true
    mov w1, #4
    call tok_is_kw
    cbnz w8, parse_primary.lit_true
    adrp x0, kw_false
    add x0, x0, :lo12:kw_false
    mov w1, #5
    call tok_is_kw
    cbnz w8, parse_primary.lit_false

// Save identifier token ptr & len
    ldr x21, [x19, #32]    // mov r12, [rbx + CTX_TOK_PTR]
    ldr x22, [x19, #40]    // mov r13, [rbx + CTX_TOK_LEN]
    call wgsl_next_tok

// Check generic vec constructor ONLY for vec2<...>, vec3<...>, vec4<...> (not k < 4!)
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LT
    cmp w14, #30
    b.ne parse_primary.chk_call
    cmp x22, #4
    b.ne parse_primary.chk_call
    ldrh w14, [x21]
    mov w13, #25974
    cmp w14, w13
    b.ne parse_primary.chk_call
    ldrb w14, [x21, #2]
    cmp w14, #99
    b.ne parse_primary.chk_call
    call _skip_angle_brackets

parse_primary.chk_call:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.eq parse_primary.is_call

// Variable reference: check locals first
    mov x0, x21
    mov x1, x22
    call find_local
    cbz x8, parse_primary.chk_global
    ldr w2, [x8, #40]    // mov edx, [rax + WL_COMPS]
    ldr w8, [x8, #36]    // mov eax, [rax + WL_SLOT]
    b parse_primary.ret_out

parse_primary.chk_global:
    mov x0, x21
    mov x1, x22
    call find_global
    cbz x8, parse_primary.unk_ident
    mov x23, x8    // WgGlobal*
    ldr w8, [x23, #36]    // mov eax, [r14 + WG_KIND]
    cmp w8, #4    // cmp eax, GB_CONST
    b.eq parse_primary.g_const
    cmp w8, #1    // cmp eax, GB_UNIFORM
    b.eq parse_primary.g_uniform
    b parse_primary.g_storage

parse_primary.g_const:
    mov w0, #1
    call alloc_slots
    mov w24, w8
    ldr w0, [x23, #48]    // mov edi, [r14 + WG_CONST]
    mov w1, w24
    call emit_bcast_const
    mov w8, w24
    mov w2, #1
    b parse_primary.ret_out

parse_primary.g_uniform:
// If struct uniform and next token is '.', resolve struct field!
    ldr w8, [x23, #40]    // mov eax, [r14 + WG_STRUCT]
    cmp w8, #0
    b.mi parse_primary.g_uni_direct
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_DOT
    cmp w14, #12
    b.ne parse_primary.g_uni_direct
    call wgsl_next_tok
    ldr w0, [x23, #40]    // mov edi, [r14 + WG_STRUCT]
    ldr x1, [x19, #32]    // mov rsi, [rbx + CTX_TOK_PTR]
    ldr x2, [x19, #40]    // mov rdx, [rbx + CTX_TOK_LEN]
    call find_struct_field
    cbz x8, parse_primary.g_uni_miss
    mov x24, x8    // WgField*
    call wgsl_next_tok
    ldrh w21, [x24, #28]    // movzx r12d, word [r15 + WF_COMPS]
    ldr w22, [x24, #24]    // mov r13d, [r15 + WF_OFF]
    mov w0, w21
    call alloc_slots
    mov w23, w8
    mov w3, #0
parse_primary.gu_f_l:
    cmp w3, w21
    b.hs parse_primary.gu_f_d
    str x3, [x28, #-8]!
    add w0, w22, w3, lsl #2
    add w1, w23, w3
    call emit_bcast_uniform
    ldr x3, [x28], #8
    add w3, w3, #1
    b parse_primary.gu_f_l
parse_primary.gu_f_d:
    mov w8, w23
    mov w2, w21
    b parse_primary.ret_out
parse_primary.g_uni_miss:
    call wgsl_next_tok
    b parse_primary.unk_ident

parse_primary.g_uni_direct:
    ldr w21, [x23, #44]    // mov r12d, [r14 + WG_COMPS]
    mov w0, w21
    call alloc_slots
    mov w24, w8
    mov w3, #0
parse_primary.gu_d_l:
    cmp w3, w21
    b.hs parse_primary.gu_d_d
    str x3, [x28, #-8]!
    lsl w0, w3, #2
    add w1, w24, w3
    call emit_bcast_uniform
    ldr x3, [x28], #8
    add w3, w3, #1
    b parse_primary.gu_d_l
parse_primary.gu_d_d:
    mov w8, w24
    mov w2, w21
    b parse_primary.ret_out

parse_primary.g_storage:
// Storage buffer read: buf[idx] or buf.field[idx]
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_DOT
    cmp w14, #12
    b.ne parse_primary.gs_chk_br
    call wgsl_next_tok    // skip '.'
    call wgsl_next_tok    // skip field name
parse_primary.gs_chk_br:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LBRACK
    cmp w14, #7
    b.ne parse_primary.unk_ident
    call wgsl_next_tok
    call parse_expr    // eax=idx_slot
    mov w24, w8
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RBRACK
    cmp w14, #8
    b.ne parse_primary.gs_load
    call wgsl_next_tok
parse_primary.gs_load:
// Determine if GB_STORAGE_R should read from uniform_buf (when no var<uniform> exists)
    mov w21, #0    // 0=storage_buf, 1=uniform_buf
    ldr w14, [x23, #36]    // cmp dword [r14 + WG_KIND], GB_STORAGE_R
    cmp w14, #2
    b.ne parse_primary.gs_ptr_ok
    // cmp dword [rbx + CTX_HAS_UNIFORM], 0
    ldr w14, [x19, #168]
    cbnz w14, parse_primary.gs_ptr_ok
    mov w21, #1
parse_primary.gs_ptr_ok:
    mov w0, #1
    call alloc_slots
    mov w22, w8    // out_slot
    mov w0, w24
    mov w1, #0
    call emit_load_slot    // r0 = idx_f32
    cbnz w21, parse_primary.gs_from_uni
    .pushsection .rodata
    .balign 4
    .word .La64_28_end - .La64_28
.La64_28:
      ldr x0, [x21, #16]
      ldr x1, [x21, #24]
.La64_28_end:
    .popsection
    adrp x1, .La64_28
    add x1, x1, :lo12:.La64_28
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
// mov rdi, [r12 + RCTX_STORAGE_PTR] (49 8B 7C 24 10); mov rsi, [r12 + RCTX_STORAGE_SIZE] (49 8B 74 24 18)
    b parse_primary.gs_call
parse_primary.gs_from_uni:
    .pushsection .rodata
    .balign 4
    .word .La64_29_end - .La64_29
.La64_29:
      ldr x0, [x21]
      ldr x1, [x21, #8]
.La64_29_end:
    .popsection
    adrp x1, .La64_29
    add x1, x1, :lo12:.La64_29
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
// mov rdi, [r12 + RCTX_UNIFORM_PTR] (49 8B 3C 24); mov rsi, [r12 + RCTX_UNIFORM_SIZE] (49 8B 74 24 08)
parse_primary.gs_call:
    mov w0, #4    // mov edi, H_STORAGE_LOAD
    call emit_call_helper
    mov w0, w22
    mov w1, #0
    call emit_store_slot
    mov w8, w22
    mov w2, #1
    b parse_primary.ret_out

parse_primary.lit_true:
    call wgsl_next_tok
    mov w0, #1
    call alloc_slots
    mov w21, w8
    mov w0, w21
    call emit_all_ones_slot
    mov w8, w21
    mov w2, #1
    b parse_primary.ret_out

parse_primary.lit_false:
    call wgsl_next_tok
    mov w0, #1
    call alloc_slots
    mov w21, w8
    mov w0, w21
    call emit_zero_slot
    mov w8, w21
    mov w2, #1
    b parse_primary.ret_out

parse_primary.unk_ident:
    mov w0, #1
    call alloc_slots
    mov w21, w8
    mov w0, w21
    call emit_zero_slot
    mov w8, w21
    mov w2, #1
    b parse_primary.ret_out

// --- Function / Constructor / Builtin Call: name(arg0, arg1, ...) ---
parse_primary.is_call:
    call wgsl_next_tok    // skip '('
// Parse up to 6 arguments into [rsp + 0..47]: (slot_i, comps_i)
    mov w23, #0    // argc = 0
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.eq parse_primary.args_done
parse_primary.arg_loop:
    cmp w23, #6
    b.hs parse_primary.arg_skip
    call parse_expr
    add x16, x28, x23, lsl #3
    str w8, [x16]
    add x16, x28, x23, lsl #3
    str w2, [x16, #4]
    add w23, w23, #1
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COMMA
    cmp w14, #10
    b.ne parse_primary.args_done
    call wgsl_next_tok
    b parse_primary.arg_loop
parse_primary.arg_skip:
    call parse_expr
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COMMA
    cmp w14, #10
    b.ne parse_primary.args_done
    call wgsl_next_tok
    b parse_primary.arg_skip
parse_primary.args_done:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.ne parse_primary.dispatch_call
    call wgsl_next_tok

parse_primary.dispatch_call:
// r12=name, r13=nlen, r14d=argc, [rsp + i*8]={slot, comps}
    mov x0, x21
    mov x1, x22
    mov w2, w23
    mov x3, x28
    call compile_call_expr

parse_primary.ret_out:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// Helper macro-style check for compile_call_expr

// compile_call_expr(rdi=name, rsi=nlen, edx=argc, rcx=args_arr) -> eax=slot, edx=comps
compile_call_expr:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40
    mov x21, x0
    mov x22, x1
    mov w23, w2
    mov x24, x3    // args[i] = {slot: dd, comps: dd}
    mov x0, x21
    mov x1, x22
    adrp x2, kw_f32
    add x2, x2, :lo12:kw_f32
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_cast1
    mov x0, x21
    mov x1, x22
    adrp x2, kw_u32
    add x2, x2, :lo12:kw_u32
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_cast1
    mov x0, x21
    mov x1, x22
    adrp x2, kw_i32
    add x2, x2, :lo12:kw_i32
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_cast1
    mov x0, x21
    mov x1, x22
    adrp x2, kw_vec2f
    add x2, x2, :lo12:kw_vec2f
    mov w3, #5
    call str_eq
    cbnz w8, compile_call_expr.bi_vec2
    mov x0, x21
    mov x1, x22
    adrp x2, kw_vec2
    add x2, x2, :lo12:kw_vec2
    mov w3, #4
    call str_eq
    cbnz w8, compile_call_expr.bi_vec2
    mov x0, x21
    mov x1, x22
    adrp x2, kw_vec3f
    add x2, x2, :lo12:kw_vec3f
    mov w3, #5
    call str_eq
    cbnz w8, compile_call_expr.bi_vec3
    mov x0, x21
    mov x1, x22
    adrp x2, kw_vec3
    add x2, x2, :lo12:kw_vec3
    mov w3, #4
    call str_eq
    cbnz w8, compile_call_expr.bi_vec3
    mov x0, x21
    mov x1, x22
    adrp x2, kw_vec4f
    add x2, x2, :lo12:kw_vec4f
    mov w3, #5
    call str_eq
    cbnz w8, compile_call_expr.bi_vec4
    mov x0, x21
    mov x1, x22
    adrp x2, kw_vec4
    add x2, x2, :lo12:kw_vec4
    mov w3, #4
    call str_eq
    cbnz w8, compile_call_expr.bi_vec4
    mov x0, x21
    mov x1, x22
    adrp x2, bi_length
    add x2, x2, :lo12:bi_length
    mov w3, #6
    call str_eq
    cbnz w8, compile_call_expr.bi_length
    mov x0, x21
    mov x1, x22
    adrp x2, bi_dot
    add x2, x2, :lo12:bi_dot
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_dot
    mov x0, x21
    mov x1, x22
    adrp x2, bi_normalize
    add x2, x2, :lo12:bi_normalize
    mov w3, #9
    call str_eq
    cbnz w8, compile_call_expr.bi_normalize
    mov x0, x21
    mov x1, x22
    adrp x2, bi_max
    add x2, x2, :lo12:bi_max
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_max
    mov x0, x21
    mov x1, x22
    adrp x2, bi_min
    add x2, x2, :lo12:bi_min
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_min
    mov x0, x21
    mov x1, x22
    adrp x2, bi_clamp
    add x2, x2, :lo12:bi_clamp
    mov w3, #5
    call str_eq
    cbnz w8, compile_call_expr.bi_clamp
    mov x0, x21
    mov x1, x22
    adrp x2, bi_abs
    add x2, x2, :lo12:bi_abs
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_abs
    mov x0, x21
    mov x1, x22
    adrp x2, bi_sqrt
    add x2, x2, :lo12:bi_sqrt
    mov w3, #4
    call str_eq
    cbnz w8, compile_call_expr.bi_sqrt
    mov x0, x21
    mov x1, x22
    adrp x2, bi_sin
    add x2, x2, :lo12:bi_sin
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_sin
    mov x0, x21
    mov x1, x22
    adrp x2, bi_cos
    add x2, x2, :lo12:bi_cos
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_cos
    mov x0, x21
    mov x1, x22
    adrp x2, bi_mix
    add x2, x2, :lo12:bi_mix
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_mix
    mov x0, x21
    mov x1, x22
    adrp x2, bi_smoothstep
    add x2, x2, :lo12:bi_smoothstep
    mov w3, #10
    call str_eq
    cbnz w8, compile_call_expr.bi_smoothstep
    mov x0, x21
    mov x1, x22
    adrp x2, bi_select
    add x2, x2, :lo12:bi_select
    mov w3, #6
    call str_eq
    cbnz w8, compile_call_expr.bi_select
    mov x0, x21
    mov x1, x22
    adrp x2, bi_fract
    add x2, x2, :lo12:bi_fract
    mov w3, #5
    call str_eq
    cbnz w8, compile_call_expr.bi_fract
    mov x0, x21
    mov x1, x22
    adrp x2, bi_floor
    add x2, x2, :lo12:bi_floor
    mov w3, #5
    call str_eq
    cbnz w8, compile_call_expr.bi_floor
    mov x0, x21
    mov x1, x22
    adrp x2, bi_ceil
    add x2, x2, :lo12:bi_ceil
    mov w3, #4
    call str_eq
    cbnz w8, compile_call_expr.bi_ceil
    mov x0, x21
    mov x1, x22
    adrp x2, bi_reflect
    add x2, x2, :lo12:bi_reflect
    mov w3, #7
    call str_eq
    cbnz w8, compile_call_expr.bi_reflect
    mov x0, x21
    mov x1, x22
    adrp x2, bi_pow
    add x2, x2, :lo12:bi_pow
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_pow
    mov x0, x21
    mov x1, x22
    adrp x2, bi_cross
    add x2, x2, :lo12:bi_cross
    mov w3, #5
    call str_eq
    cbnz w8, compile_call_expr.bi_cross
    mov x0, x21
    mov x1, x22
    adrp x2, bi_step
    add x2, x2, :lo12:bi_step
    mov w3, #4
    call str_eq
    cbnz w8, compile_call_expr.bi_step
    mov x0, x21
    mov x1, x22
    adrp x2, bi_fma
    add x2, x2, :lo12:bi_fma
    mov w3, #3
    call str_eq
    cbnz w8, compile_call_expr.bi_fma
    mov x0, x21
    mov x1, x22
    adrp x2, bi_sign
    add x2, x2, :lo12:bi_sign
    mov w3, #4
    call str_eq
    cbnz w8, compile_call_expr.bi_sign
    mov x0, x21
    mov x1, x22
    adrp x2, bi_distance
    add x2, x2, :lo12:bi_distance
    mov w3, #8
    call str_eq
    cbnz w8, compile_call_expr.bi_distance
    mov x0, x21
    mov x1, x22
    adrp x2, bi_saturate
    add x2, x2, :lo12:bi_saturate
    mov w3, #8
    call str_eq
    cbnz w8, compile_call_expr.bi_saturate

// --- Scalar casts: f32(x), u32(x), i32(x) ---

// --- Vector constructors: vec2f/vec2, vec3f/vec3, vec4f/vec4 ---

// --- Math Builtins ---

// --- User-defined helper function inline call ---
    mov x0, x21
    mov x1, x22
    call find_func
    cbz x8, compile_call_expr.ret_zero
    mov x0, x8
    mov w1, w23
    mov x2, x24
    call inline_call_func
    b compile_call_expr.done

compile_call_expr.bi_cast1:
    cbz w23, compile_call_expr.ret_zero
    ldr w8, [x24]
    mov w2, #1
    b compile_call_expr.done

compile_call_expr.bi_vec2:
    mov w0, #2
    b compile_call_expr.do_veccon
compile_call_expr.bi_vec3:
    mov w0, #3
    b compile_call_expr.do_veccon
compile_call_expr.bi_vec4:
    mov w0, #4
compile_call_expr.do_veccon:
// Pack argc arguments into N-component vector (splat if argc==1 && arg0.comps==1)
    str w0, [x28]    // N
    call alloc_slots
    str w8, [x28, #4]    // out_slot
    mov w3, #0    // out_k
    cbz w23, compile_call_expr.vc_zero
    cmp w23, #1
    b.ne compile_call_expr.vc_flatten
    ldr w14, [x24, #4]
    cmp w14, #1
    b.ne compile_call_expr.vc_flatten
// Splat scalar arg0 into all N components
    ldr w0, [x24]
    mov w1, #0
    call emit_load_slot
    mov w3, #0
compile_call_expr.vc_splat:
    ldr w15, [x28]
    cmp w3, w15
    b.hs compile_call_expr.vc_done
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]    // out_slot
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b compile_call_expr.vc_splat

compile_call_expr.vc_flatten:
    mov w4, #0    // arg index
compile_call_expr.vf_arg:
    cmp w4, w23
    b.hs compile_call_expr.vc_zero
    add x16, x24, x4, lsl #3    // arg_slot
    ldr w5, [x16]
    add x16, x24, x4, lsl #3    // arg_comps
    ldr w9, [x16, #4]
    mov w10, #0    // sub_k
compile_call_expr.vf_sub:
    cmp w10, w9
    b.hs compile_call_expr.vf_next
    ldr w15, [x28]
    cmp w3, w15
    b.hs compile_call_expr.vc_done
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add w0, w5, w10
    mov w1, #0
    call emit_load_slot
    ldr x3, [x28, #32]
    ldr w0, [x28, #44]    // out_slot (rsp + 40 + 4)
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    add w3, w3, #1
    add w10, w10, #1
    b compile_call_expr.vf_sub
compile_call_expr.vf_next:
    add w4, w4, #1
    b compile_call_expr.vf_arg

compile_call_expr.vc_zero:
    ldr w15, [x28]
    cmp w3, w15
    b.hs compile_call_expr.vc_done
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]
    add w0, w0, w3
    call emit_zero_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b compile_call_expr.vc_zero
compile_call_expr.vc_done:
    ldr w8, [x28, #4]
    ldr w2, [x28]
    b compile_call_expr.done

// --- dot(a, b) -> uses vmulps + vfmadd231ps! ---
compile_call_expr.bi_dot:
    cmp w23, #2
    b.lo compile_call_expr.ret_zero
    ldr w0, [x24]    // a_slot
    ldr w1, [x24, #4]    // a_comps
    ldr w2, [x24, #8]    // b_slot
    ldr w3, [x24, #12]    // b_comps
    call _emit_dot_helper
    b compile_call_expr.done

// --- length(v) -> sqrt(dot(v, v)) ---
compile_call_expr.bi_length:
    cmp w23, #1
    b.lo compile_call_expr.ret_zero
    ldr w0, [x24]
    ldr w1, [x24, #4]
    mov w2, w0
    mov w3, w1
    call _emit_dot_helper    // eax=dot_slot
    str w8, [x28]
    mov w0, w8
    mov w1, #0
    call emit_load_slot
    call emit_sqrt_r0
    ldr w0, [x28]
    mov w1, #0
    call emit_store_slot
    ldr w8, [x28]
    mov w2, #1
    b compile_call_expr.done

// --- distance(a, b) -> length(a - b) ---
compile_call_expr.bi_distance:
    cmp w23, #2
    b.lo compile_call_expr.ret_zero
    ldr w0, [x24]
    ldr w1, [x24, #4]
    ldr w2, [x24, #8]
    ldr w3, [x24, #12]
    mov w14, #92
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w0, w8
    mov w1, w2
    mov w2, w8
    mov w3, w1
    call _emit_dot_helper
    str w8, [x28]
    mov w0, w8
    mov w1, #0
    call emit_load_slot
    call emit_sqrt_r0
    ldr w0, [x28]
    mov w1, #0
    call emit_store_slot
    ldr w8, [x28]
    mov w2, #1
    b compile_call_expr.done

// --- normalize(v) -> v / max(length(v), 1e-6) ---
compile_call_expr.bi_normalize:
    cmp w23, #1
    b.lo compile_call_expr.ret_zero
    ldr w0, [x24]
    ldr w1, [x24, #4]
    mov w2, w0
    mov w3, w1
    call _emit_dot_helper
    str w8, [x28]    // len_slot
    mov w0, w8
    mov w1, #0
    call emit_load_slot
    call emit_sqrt_r0
    ldr w0, [x28]
    mov w1, #0
    call emit_store_slot
// max(len, 1e-6)
    mov w0, #1
    call alloc_slots
    str w8, [x28, #4]
    adrp x16, f32_eps
    ldr w0, [x16, :lo12:f32_eps]
    mov w1, w8
    call emit_bcast_const
    ldr w0, [x28]
    mov w1, #1
    ldr w2, [x28, #4]
    mov w3, #1
    mov w14, #95    // max
    bfi x4, x14, #0, #8
    call emit_binop_vec
// inv = 1.0 / len
    str w8, [x28]
    adrp x16, f32_one
    ldr w0, [x16, :lo12:f32_one]
    ldr w1, [x28, #4]
    call emit_bcast_const
    ldr w0, [x28, #4]
    mov w1, #1
    ldr w2, [x28]
    mov w3, #1
    mov w14, #94    // div
    bfi x4, x14, #0, #8
    call emit_binop_vec
// v * inv
    ldr w0, [x24]
    ldr w1, [x24, #4]
    mov w2, w8
    mov w3, #1
    mov w14, #89    // mul
    bfi x4, x14, #0, #8
    call emit_binop_vec
    b compile_call_expr.done

// --- max(a, b) / min(a, b) ---
compile_call_expr.bi_max:
    cmp w23, #2
    b.lo compile_call_expr.ret_zero
    mov w14, #95
    bfi x4, x14, #0, #8
    b compile_call_expr.bi_mm
compile_call_expr.bi_min:
    cmp w23, #2
    b.lo compile_call_expr.ret_zero
    mov w14, #93
    bfi x4, x14, #0, #8
compile_call_expr.bi_mm:
    ldr w0, [x24]
    ldr w1, [x24, #4]
    ldr w2, [x24, #8]
    ldr w3, [x24, #12]
    call emit_binop_vec
    b compile_call_expr.done

// --- clamp(x, lo, hi) -> min(max(x, lo), hi) ---
compile_call_expr.bi_clamp:
    cmp w23, #3
    b.lo compile_call_expr.ret_zero
    ldr w0, [x24]
    ldr w1, [x24, #4]
    ldr w2, [x24, #8]
    ldr w3, [x24, #12]
    mov w14, #95    // max
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w0, w8
    mov w1, w2
    ldr w2, [x24, #16]
    ldr w3, [x24, #20]
    mov w14, #93    // min
    bfi x4, x14, #0, #8
    call emit_binop_vec
    b compile_call_expr.done

// --- saturate(x) -> clamp(x, 0.0, 1.0) ---
compile_call_expr.bi_saturate:
    cmp w23, #1
    b.lo compile_call_expr.ret_zero
    mov w0, #2
    call alloc_slots
    str w8, [x28]
    adrp x16, f32_zero
    ldr w0, [x16, :lo12:f32_zero]
    mov w1, w8
    call emit_bcast_const
    adrp x16, f32_one
    ldr w0, [x16, :lo12:f32_one]
    ldr w1, [x28]
    add w1, w1, #1
    call emit_bcast_const
    ldr w0, [x24]
    ldr w1, [x24, #4]
    ldr w2, [x28]
    mov w3, #1
    mov w14, #95
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w0, w8
    mov w1, w2
    ldr w2, [x28]
    add w2, w2, #1
    mov w3, #1
    mov w14, #93
    bfi x4, x14, #0, #8
    call emit_binop_vec
    b compile_call_expr.done

// --- Unary component-wise builtins: abs, sqrt, sin, cos, floor, ceil, fract ---
compile_call_expr.bi_abs:
    str wzr, [x28, #8]
    b compile_call_expr.bi_unary_vec
compile_call_expr.bi_sqrt:
    mov w14, #1
    str w14, [x28, #8]
    b compile_call_expr.bi_unary_vec
compile_call_expr.bi_sin:
    mov w14, #2
    str w14, [x28, #8]
    b compile_call_expr.bi_unary_vec
compile_call_expr.bi_cos:
    mov w14, #3
    str w14, [x28, #8]
    b compile_call_expr.bi_unary_vec
compile_call_expr.bi_floor:
    mov w14, #4
    str w14, [x28, #8]
    b compile_call_expr.bi_unary_vec
compile_call_expr.bi_ceil:
    mov w14, #5
    str w14, [x28, #8]
    b compile_call_expr.bi_unary_vec
compile_call_expr.bi_fract:
    mov w14, #6
    str w14, [x28, #8]

compile_call_expr.bi_unary_vec:
    cmp w23, #1
    b.lo compile_call_expr.ret_zero
    ldr w8, [x24, #4]    // comps
    str w8, [x28]
    mov w0, w8
    call alloc_slots
    str w8, [x28, #4]    // out_slot
    mov w3, #0
compile_call_expr.uv_loop:
    ldr w15, [x28]
    cmp w3, w15
    b.hs compile_call_expr.uv_done
    str x3, [x28, #-8]!
    ldr w0, [x24]
    add w0, w0, w3
    mov w1, #0
    call emit_load_slot
    ldr w8, [x28, #16]    // op kind (rsp + 8 + 8)
    cbz w8, compile_call_expr.uv_abs
    cmp w8, #1
    b.eq compile_call_expr.uv_sqrt
    cmp w8, #2
    b.eq compile_call_expr.uv_sin
    cmp w8, #3
    b.eq compile_call_expr.uv_cos
    cmp w8, #4
    b.eq compile_call_expr.uv_floor
    cmp w8, #5
    b.eq compile_call_expr.uv_ceil
// fract: r0 = x - floor(x)
    call emit_floor_r0
    ldr w0, [x28, #12]    // store floor temp at out_slot+k? Wait: load x into r1, sub!
    ldr w3, [x28]
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot    // out+k = floor(x)
    ldr w3, [x28]
    ldr w0, [x24]
    add w0, w0, w3
    mov w1, #0
    call emit_load_slot    // r0 = x
    ldr w3, [x28]
    ldr w0, [x28, #12]
    add w0, w0, w3
    mov w1, #1
    call emit_load_slot    // r1 = floor(x)
    mov w14, #92    // sub
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    b compile_call_expr.uv_st
compile_call_expr.uv_abs:
    call emit_abs_r0
    b compile_call_expr.uv_st
compile_call_expr.uv_sqrt:
    call emit_sqrt_r0
    b compile_call_expr.uv_st
compile_call_expr.uv_sin:
    mov w0, #0    // mov edi, H_SIN
    call emit_call_helper
    b compile_call_expr.uv_st
compile_call_expr.uv_cos:
    mov w0, #1    // mov edi, H_COS
    call emit_call_helper
    b compile_call_expr.uv_st
compile_call_expr.uv_floor:
    call emit_floor_r0
    b compile_call_expr.uv_st
compile_call_expr.uv_ceil:
    call emit_neg_r0
    call emit_floor_r0
    call emit_neg_r0
compile_call_expr.uv_st:
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b compile_call_expr.uv_loop
compile_call_expr.uv_done:
    ldr w8, [x28, #4]
    ldr w2, [x28]
    b compile_call_expr.done

// --- mix(a, b, t) -> a + (b - a) * t using vfmadd231ps! ---
compile_call_expr.bi_mix:
    cmp w23, #3
    b.lo compile_call_expr.ret_zero
    ldr w0, [x24, #8]    // b
    ldr w1, [x24, #12]
    ldr w2, [x24]    // a
    ldr w3, [x24, #4]
    mov w14, #92    // b - a
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w0, w8    // (b - a)
    mov w1, w2
    ldr w2, [x24, #16]    // t
    ldr w3, [x24, #20]
    ldr w4, [x24]    // a
    ldr w5, [x24, #4]
    call emit_fma_vec    // (b - a) * t + a
    b compile_call_expr.done

// --- fma(a, b, c) -> a * b + c ---
compile_call_expr.bi_fma:
    cmp w23, #3
    b.lo compile_call_expr.ret_zero
    ldr w0, [x24]
    ldr w1, [x24, #4]
    ldr w2, [x24, #8]
    ldr w3, [x24, #12]
    ldr w4, [x24, #16]
    ldr w5, [x24, #20]
    call emit_fma_vec
    b compile_call_expr.done

// --- smoothstep(e0, e1, x) -> t = clamp((x-e0)/(e1-e0), 0, 1); t*t*(3 - 2*t) ---
compile_call_expr.bi_smoothstep:
    cmp w23, #3
    b.lo compile_call_expr.ret_zero
// num = x - e0
    ldr w0, [x24, #16]
    ldr w1, [x24, #20]
    ldr w2, [x24]
    ldr w3, [x24, #4]
    mov w14, #92
    bfi x4, x14, #0, #8
    call emit_binop_vec
    str w8, [x28]
    str w2, [x28, #4]
// den = e1 - e0
    ldr w0, [x24, #8]
    ldr w1, [x24, #12]
    ldr w2, [x24]
    ldr w3, [x24, #4]
    mov w14, #92
    bfi x4, x14, #0, #8
    call emit_binop_vec
// t = num / den
    ldr w0, [x28]
    ldr w1, [x28, #4]
    mov w3, w2
    mov w2, w8
    mov w14, #94
    bfi x4, x14, #0, #8
    call emit_binop_vec
    str w8, [x28]
    str w2, [x28, #4]
// constants 0.0, 1.0, 2.0, 3.0
    mov w0, #4
    call alloc_slots
    str w8, [x28, #8]
    adrp x16, f32_zero
    ldr w0, [x16, :lo12:f32_zero]
    mov w1, w8
    call emit_bcast_const
    adrp x16, f32_one
    ldr w0, [x16, :lo12:f32_one]
    ldr w1, [x28, #8]
    add w1, w1, #1
    call emit_bcast_const
    adrp x16, f32_two
    ldr w0, [x16, :lo12:f32_two]
    ldr w1, [x28, #8]
    add w1, w1, #2
    call emit_bcast_const
    adrp x16, f32_three
    ldr w0, [x16, :lo12:f32_three]
    ldr w1, [x28, #8]
    add w1, w1, #3
    call emit_bcast_const
// clamp(t, 0, 1)
    ldr w0, [x28]
    ldr w1, [x28, #4]
    ldr w2, [x28, #8]
    mov w3, #1
    mov w14, #95
    bfi x4, x14, #0, #8
    call emit_binop_vec
    mov w0, w8
    mov w1, w2
    ldr w2, [x28, #8]
    add w2, w2, #1
    mov w3, #1
    mov w14, #93
    bfi x4, x14, #0, #8
    call emit_binop_vec
    str w8, [x28]    // clamped t
    str w2, [x28, #4]
// 2*t
    mov w0, w8
    mov w1, w2
    ldr w2, [x28, #8]
    add w2, w2, #2
    mov w3, #1
    mov w14, #89
    bfi x4, x14, #0, #8
    call emit_binop_vec
// 3 - 2*t
    ldr w0, [x28, #8]
    add w0, w0, #3
    mov w1, #1
    mov w3, w2
    mov w2, w8
    mov w14, #92
    bfi x4, x14, #0, #8
    call emit_binop_vec
    str w8, [x28, #12]    // 3 - 2*t
// t * t
    ldr w0, [x28]
    ldr w1, [x28, #4]
    mov w2, w0
    mov w3, w1
    mov w14, #89
    bfi x4, x14, #0, #8
    call emit_binop_vec
// t*t * (3 - 2*t)
    mov w0, w8
    mov w1, w2
    ldr w2, [x28, #12]
    ldr w3, [x28, #4]
    mov w14, #89
    bfi x4, x14, #0, #8
    call emit_binop_vec
    b compile_call_expr.done

// --- select(f_val, t_val, cond) -> vblendvps(f, t, cond) ---
compile_call_expr.bi_select:
    cmp w23, #3
    b.lo compile_call_expr.ret_zero
    ldr w8, [x24, #4]
    ldr w15, [x24, #12]
    cmp w8, w15
    ldr w14, [x24, #12]
    csel w8, w14, w8, lt
    str w8, [x28]    // out_comps
    mov w0, w8
    call alloc_slots
    str w8, [x28, #4]    // out_slot
    mov w3, #0
compile_call_expr.sel_l:
    ldr w15, [x28]
    cmp w3, w15
    b.hs compile_call_expr.sel_d
    str x3, [x28, #-8]!
    ldr w0, [x24]
    ldr w14, [x24, #4]
    cmp w14, #1
    b.le compile_call_expr.sf_ok
    add w0, w0, w3
compile_call_expr.sf_ok:
    mov w1, #0
    call emit_load_slot    // r0 = f_val
    ldr w3, [x28]
    ldr w0, [x24, #8]
    ldr w14, [x24, #12]
    cmp w14, #1
    b.le compile_call_expr.st_ok
    add w0, w0, w3
compile_call_expr.st_ok:
    mov w1, #1
    call emit_load_slot    // r1 = t_val
    ldr w0, [x24, #16]
    mov w1, #2
    call emit_load_slot    // r2 = cond mask
    call emit_blend_r0_r1_r2
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b compile_call_expr.sel_l
compile_call_expr.sel_d:
    ldr w8, [x28, #4]
    ldr w2, [x28]
    b compile_call_expr.done

// --- step(edge, x) -> (edge <= x) ? 1.0 : 0.0 ---
compile_call_expr.bi_step:
    cmp w23, #2
    b.lo compile_call_expr.ret_zero
    ldr w8, [x24, #4]
    ldr w15, [x24, #12]
    cmp w8, w15
    ldr w14, [x24, #12]
    csel w8, w14, w8, lt
    str w8, [x28]
    mov w0, w8
    call alloc_slots
    str w8, [x28, #4]
    mov w0, #1
    call alloc_slots
    str w8, [x28, #8]
    adrp x16, f32_one
    ldr w0, [x16, :lo12:f32_one]
    mov w1, w8
    call emit_bcast_const
    mov w3, #0
compile_call_expr.stp_l:
    ldr w15, [x28]
    cmp w3, w15
    b.hs compile_call_expr.stp_d
    str x3, [x28, #-8]!
    ldr w0, [x24]
    ldr w14, [x24, #4]
    cmp w14, #1
    b.le compile_call_expr.se_ok
    add w0, w0, w3
compile_call_expr.se_ok:
    mov w1, #0
    call emit_load_slot    // edge
    ldr w3, [x28]
    ldr w0, [x24, #8]
    ldr w14, [x24, #12]
    cmp w14, #1
    b.le compile_call_expr.sx_ok
    add w0, w0, w3
compile_call_expr.sx_ok:
    mov w1, #1
    call emit_load_slot    // x
    mov w14, #2    // LE: edge <= x
    bfi x0, x14, #0, #8
    call emit_cmp_r0_r1
    ldr w0, [x28, #16]    // 1.0 slot
    mov w1, #1
    call emit_load_slot
    mov w14, #84    // mask & 1.0
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b compile_call_expr.stp_l
compile_call_expr.stp_d:
    ldr w8, [x28, #4]
    ldr w2, [x28]
    b compile_call_expr.done

// --- sign(x) -> (x >= 0) ? 1.0 : -1.0 ---
compile_call_expr.bi_sign:
    cmp w23, #1
    b.lo compile_call_expr.ret_zero
    ldr w8, [x24, #4]
    str w8, [x28]
    mov w0, #3
    call alloc_slots
    str w8, [x28, #8]    // +0=0.0, +1=-1.0, +2=+1.0
    adrp x16, f32_zero
    ldr w0, [x16, :lo12:f32_zero]
    mov w1, w8
    call emit_bcast_const
    adrp x16, f32_neg_one
    ldr w0, [x16, :lo12:f32_neg_one]
    ldr w1, [x28, #8]
    add w1, w1, #1
    call emit_bcast_const
    adrp x16, f32_one
    ldr w0, [x16, :lo12:f32_one]
    ldr w1, [x28, #8]
    add w1, w1, #2
    call emit_bcast_const
    ldr w0, [x28]
    call alloc_slots
    str w8, [x28, #4]
    mov w3, #0
compile_call_expr.sg_l:
    ldr w15, [x28]
    cmp w3, w15
    b.hs compile_call_expr.sg_d
    str x3, [x28, #-8]!
    ldr w0, [x28, #16]    // 0.0
    mov w1, #0
    call emit_load_slot
    ldr w3, [x28]
    ldr w0, [x24]
    add w0, w0, w3
    mov w1, #1
    call emit_load_slot
    mov w14, #2    // 0.0 <= x
    bfi x0, x14, #0, #8
    call emit_cmp_r0_r1
// r2 = mask
    ldr w0, [x28, #12]
    ldr w3, [x28]
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot
    ldr w0, [x28, #16]
    add w0, w0, #1    // -1.0
    mov w1, #0
    call emit_load_slot
    ldr w0, [x28, #16]
    add w0, w0, #2    // +1.0
    mov w1, #1
    call emit_load_slot
    ldr w3, [x28]
    ldr w0, [x28, #12]
    add w0, w0, w3
    mov w1, #2
    call emit_load_slot
    call emit_blend_r0_r1_r2
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b compile_call_expr.sg_l
compile_call_expr.sg_d:
    ldr w8, [x28, #4]
    ldr w2, [x28]
    b compile_call_expr.done

// --- reflect(I, N) -> I - 2.0 * dot(N, I) * N ---
compile_call_expr.bi_reflect:
    cmp w23, #2
    b.lo compile_call_expr.ret_zero
    ldr w0, [x24, #8]    // N
    ldr w1, [x24, #12]
    ldr w2, [x24]    // I
    ldr w3, [x24, #4]
    call _emit_dot_helper
    str w8, [x28]
    mov w0, #1
    call alloc_slots
    str w8, [x28, #4]
    adrp x16, f32_two
    ldr w0, [x16, :lo12:f32_two]
    mov w1, w8
    call emit_bcast_const
    ldr w0, [x28]
    mov w1, #1
    ldr w2, [x28, #4]
    mov w3, #1
    mov w14, #89    // 2.0 * dot(N, I)
    bfi x4, x14, #0, #8
    call emit_binop_vec
    ldr w0, [x24, #8]
    ldr w1, [x24, #12]
    mov w2, w8
    mov w3, #1
    mov w14, #89    // (2*dot) * N
    bfi x4, x14, #0, #8
    call emit_binop_vec
    ldr w0, [x24]
    ldr w1, [x24, #4]
    mov w3, w2
    mov w2, w8
    mov w14, #92    // I - ...
    bfi x4, x14, #0, #8
    call emit_binop_vec
    b compile_call_expr.done

// --- pow(base, exp) ---
compile_call_expr.bi_pow:
    cmp w23, #2
    b.lo compile_call_expr.ret_zero
    ldr w8, [x24, #4]
    ldr w15, [x24, #12]
    cmp w8, w15
    ldr w14, [x24, #12]
    csel w8, w14, w8, lt
    str w8, [x28]
    mov w0, w8
    call alloc_slots
    str w8, [x28, #4]
    mov w3, #0
compile_call_expr.pw_l:
    ldr w15, [x28]
    cmp w3, w15
    b.hs compile_call_expr.pw_d
    str x3, [x28, #-8]!
    ldr w0, [x24]
    ldr w14, [x24, #4]
    cmp w14, #1
    b.le compile_call_expr.pba_ok
    add w0, w0, w3
compile_call_expr.pba_ok:
    mov w1, #0
    call emit_load_slot    // r0 = base
    ldr w3, [x28]
    ldr w0, [x24, #8]
    ldr w14, [x24, #12]
    cmp w14, #1
    b.le compile_call_expr.pex_ok
    add w0, w0, w3
compile_call_expr.pex_ok:
    mov w1, #1
    call emit_load_slot    // r1 = exp
    mov w0, #2    // mov edi, H_POW
    call emit_call_helper
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b compile_call_expr.pw_l
compile_call_expr.pw_d:
    ldr w8, [x28, #4]
    ldr w2, [x28]
    b compile_call_expr.done

// --- cross(a, b) -> vec3(a.y*b.z - a.z*b.y, a.z*b.x - a.x*b.z, a.x*b.y - a.y*b.x) ---
compile_call_expr.bi_cross:
    cmp w23, #2
    b.lo compile_call_expr.ret_zero
    mov w0, #3
    call alloc_slots
    str w8, [x28]    // out_slot
    ldr w0, [x24]    // a
    ldr w1, [x24, #8]    // b
// out.x = a.y*b.z - a.z*b.y
    add w2, w0, #1
    add w3, w1, #2
    add w4, w0, #2
    add w5, w1, #1
    ldr w8, [x28]
    call _emit_cross_comp
// out.y = a.z*b.x - a.x*b.z
    ldr w0, [x24]
    ldr w1, [x24, #8]
    add w2, w0, #2
    mov w3, w1
    mov w4, w0
    add w5, w1, #2
    ldr w8, [x28]
    add w8, w8, #1
    call _emit_cross_comp
// out.z = a.x*b.y - a.y*b.x
    ldr w0, [x24]
    ldr w1, [x24, #8]
    mov w2, w0
    add w3, w1, #1
    add w4, w0, #1
    mov w5, w1
    ldr w8, [x28]
    add w8, w8, #2
    call _emit_cross_comp
    ldr w8, [x28]
    mov w2, #3
    b compile_call_expr.done

compile_call_expr.ret_zero:
    mov w0, #1
    call alloc_slots
    str w8, [x28]
    mov w0, w8
    call emit_zero_slot
    ldr w8, [x28]
    mov w2, #1

compile_call_expr.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// _emit_dot_helper(edi=a_slot, esi=a_comps, edx=b_slot, ecx=b_comps) -> eax=out_slot, edx=1
_emit_dot_helper:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    mov w21, w0
    mov w22, w2
    mov w23, w1
    cmp w3, w23
    csel w23, w3, w23, lt    // n = min(a_comps, b_comps)
    mov w0, #1
    call alloc_slots
    mov w24, w8    // out_slot

// comp 0: r0 = a0 * b0
    mov w0, w21
    mov w1, #0
    call emit_load_slot
    mov w0, w22
    mov w1, #1
    call emit_load_slot
    mov w14, #89    // mul
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1

// comps 1..n-1: vfmadd231ps r0, a_k, b_k!
    mov w3, #1
_emit_dot_helper.d_loop:
    cmp w3, w23
    b.hs _emit_dot_helper.d_done
    str x3, [x28, #-8]!
    add w0, w21, w3
    mov w1, #1
    call emit_load_slot
    ldr x3, [x28]
    add w0, w22, w3
    mov w1, #2
    call emit_load_slot
    call emit_fma_r0_r1_r2
    ldr x3, [x28], #8
    add w3, w3, #1
    b _emit_dot_helper.d_loop
_emit_dot_helper.d_done:
    mov w0, w24
    mov w1, #0
    call emit_store_slot
    mov w8, w24
    mov w2, #1
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// _emit_cross_comp(edx=s1, ecx=s2, r8d=s3, r9d=s4, eax=out_slot): out = s1*s2 - s3*s4
_emit_cross_comp:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    mov w21, w8    // out
    mov w24, w3    // s2
    mov w22, w4    // s3
    mov w23, w5    // s4
// r0 = s1 * s2 -> store temporarily at out
    mov w0, w2
    mov w1, #0
    call emit_load_slot
    mov w0, w24
    mov w1, #1
    call emit_load_slot
    mov w14, #89
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    mov w0, w21
    mov w1, #0
    call emit_store_slot
// r0 = s3 * s4 -> temp, then r0 = out - temp
    mov w0, w22
    mov w1, #0
    call emit_load_slot
    mov w0, w23
    mov w1, #1
    call emit_load_slot
    mov w14, #89
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    mov w0, #1
    call alloc_slots
    str x8, [x28, #-8]!
    mov w0, w8
    mov w1, #0
    call emit_store_slot
    mov w0, w21
    mov w1, #0
    call emit_load_slot
    ldr x0, [x28], #8
    mov w1, #1
    call emit_load_slot
    mov w14, #92    // sub
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    mov w0, w21
    mov w1, #0
    call emit_store_slot
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// 10. Compile-Time Helper Function Inliner
// ============================================================================

// inline_call_func(rdi=WgFunc*, esi=argc, rdx=args_arr) -> eax=ret_slot, edx=ret_comps
inline_call_func:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #24

    mov x21, x0    // WgFunc*
    mov w22, w1    // argc
    mov x23, x2    // args_arr

    ldr w8, [x19, #192]    // mov eax, [rbx + CTX_INLINE_DEPTH]
    cmp w8, #6    // cmp eax, MAX_INLINE_DEPTH
    b.hs inline_call_func.fail_zero

// Pointer to callstack frame (160 bytes)
    mov x13, #160    // imul r15, rax, CF_SIZE
    mul x24, x8, x13
    add x24, x19, x24    // lea r15, [rbx + CTX_CALLSTACK + r15]
    add x24, x24, #16384
    ldr w14, [x19, #192]    // inc dword [rbx + CTX_INLINE_DEPTH]
    add w14, w14, #1
    str w14, [x19, #192]

// Save compiler & lexer state
    ldr x8, [x19, #16]    // mov rax, [rbx + CTX_POS]
    str x8, [x24]
    ldr x8, [x19, #336]    // mov rax, [rbx + CTX_CUR_TOK_START]
    str x8, [x24, #8]
    ldr w8, [x19, #24]    // mov eax, [rbx + CTX_TOK]
    str w8, [x24, #16]
    ldr x8, [x19, #32]    // mov rax, [rbx + CTX_TOK_PTR]
    str x8, [x24, #24]
    ldr x8, [x19, #40]    // mov rax, [rbx + CTX_TOK_LEN]
    str x8, [x24, #32]
    ldr w8, [x19, #48]    // mov eax, [rbx + CTX_TOK_F32]
    str w8, [x24, #40]
    ldr w8, [x19, #164]    // mov eax, [rbx + CTX_LOCAL_CNT]
    str w8, [x24, #44]
    ldr w8, [x19, #104]    // mov eax, [rbx + CTX_CUR_MASK]
    str w8, [x24, #48]
    ldr w8, [x19, #108]    // mov eax, [rbx + CTX_FN_MASK]
    str w8, [x24, #52]
    ldr w8, [x19, #112]    // mov eax, [rbx + CTX_SCOPE_MASK]
    str w8, [x24, #56]
    ldr w8, [x19, #100]    // mov eax, [rbx + CTX_MASK_DEPTH]
    str w8, [x24, #60]
    ldr w8, [x19, #116]    // mov eax, [rbx + CTX_IN_LOOP]
    str w8, [x24, #64]
    ldr w8, [x19, #124]    // mov eax, [rbx + CTX_RET_SLOT]
    str w8, [x24, #68]
    ldr w8, [x19, #128]    // mov eax, [rbx + CTX_RET_COMPS]
    str w8, [x24, #72]
    ldr w8, [x19, #132]    // mov eax, [rbx + CTX_RET_PCNT]
    str w8, [x24, #76]
// Save CTX_RET_PATCHES (64 bytes at r15 + 80)
    add x0, x24, #80
    add x1, x19, #264    // lea rsi, [rbx + CTX_RET_PATCHES]
    mov w2, #64
    call mem_copy

// Allocate return slot (min 1)
    ldr w8, [x21, #48]    // mov eax, [r12 + WFN_RET_COMPS]
    cmp w8, #0
    b.gt inline_call_func.rc_ok
    mov w8, #1
inline_call_func.rc_ok:
    str w8, [x28]    // ret_comps
    mov w0, w8
    call alloc_slots
    str w8, [x28, #4]    // ret_slot
    str w8, [x19, #124]    // mov [rbx + CTX_RET_SLOT], eax
    ldr w3, [x28]
    str w3, [x19, #128]    // mov [rbx + CTX_RET_COMPS], ecx
    str wzr, [x19, #132]    // mov dword [rbx + CTX_RET_PCNT], 0
    str wzr, [x19, #116]    // mov dword [rbx + CTX_IN_LOOP], 0
    ldr w8, [x19, #92]    // mov eax, [rbx + CTX_NEXT_SLOT]
    str w8, [x28, #16]    // reclaim helper temp/local slots on exit!

// Zero-init return slot
    mov w3, #0
inline_call_func.z_ret:
    ldr w15, [x28]
    cmp w3, w15
    b.hs inline_call_func.z_ret_d
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]
    add w0, w0, w3
    call emit_zero_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b inline_call_func.z_ret
inline_call_func.z_ret_d:

// Create fresh fn_mask = cur_mask for this inlined call
    mov w0, #2
    call alloc_slots
    str w8, [x28, #8]    // new_fn_mask = eax, new_cur_mask = eax+1
    ldr w0, [x19, #104]    // mov edi, [rbx + CTX_CUR_MASK]
    mov w1, #0
    call emit_load_slot
    ldr w0, [x28, #8]
    mov w1, #0
    call emit_store_slot
    ldr w0, [x28, #8]
    add w0, w0, #1
    mov w1, #0
    call emit_store_slot
    ldr w8, [x28, #8]
    str w8, [x19, #108]    // mov [rbx + CTX_FN_MASK], eax
    str w8, [x19, #112]    // mov [rbx + CTX_SCOPE_MASK], eax
    add w8, w8, #1
    str w8, [x19, #104]    // mov [rbx + CTX_CUR_MASK], eax

// Bind helper parameters to new local slots (copied from caller's arg slots)
    mov w3, #0
inline_call_func.bind_p:
    ldr w15, [x21, #52]    // cmp ecx, [r12 + WFN_PCNT]
    cmp w3, w15
    b.hs inline_call_func.bind_done
    cmp w3, w22
    b.hs inline_call_func.bind_done
    str x3, [x28, #-8]!
    lsl x8, x3, #5    // imul rax, rcx, WP_SIZE
    add x4, x21, x8    // lea r8, [r12 + WFN_PARAMS + rax]
    add x4, x4, #64
    add x16, x23, x3, lsl #3    // arg_slot
    ldr w8, [x16]
    add x16, x23, x3, lsl #3    // arg_comps
    ldr w2, [x16, #4]
// Allocate fresh copy so parameter mutations inside helper don't clobber caller
    stp x8, x4, [x28, #-16]!
    str x2, [x28, #-8]!
    mov w0, w2
    call alloc_slots
    mov w5, w8    // p_slot
    ldr x2, [x28], #8    // comps
    ldr x9, [x28], #8    // arg_slot
    stp x2, x5, [x28, #-16]!
    mov w10, #0
inline_call_func.cp_p:
    cmp w10, w2
    b.hs inline_call_func.cp_pd
    stp x10, x9, [x28, #-16]!
    stp x5, x2, [x28, #-16]!
    add w0, w9, w10
    mov w1, #0
    call emit_load_slot
    ldp x5, x2, [x28], #16
    ldp x10, x9, [x28], #16
    stp x10, x9, [x28, #-16]!
    stp x5, x2, [x28, #-16]!
    add w0, w5, w10
    mov w1, #0
    call emit_store_slot
    ldp x5, x2, [x28], #16
    ldp x10, x9, [x28], #16
    add w10, w10, #1
    b inline_call_func.cp_p
inline_call_func.cp_pd:
    ldr x2, [x28], #8    // comps
    ldr x5, [x28], #8    // p_slot
    ldr x4, [x28], #8    // WgParam*
    mov x0, x4    // lea rdi, [r8 + WP_NAME]
    ldr w1, [x4, #20]    // mov esi, [r8 + WP_NLEN]
    mov w3, w2
    mov w2, w5
    call add_local
    ldr x3, [x28], #8
    add w3, w3, #1
    b inline_call_func.bind_p
inline_call_func.bind_done:

// Position lexer at helper function body '{' and compile block
    ldr x8, [x21, #40]    // mov rax, [r12 + WFN_BODY_POS]
    str x8, [x19, #16]    // mov [rbx + CTX_POS], rax
    call wgsl_next_tok
    call parse_block

// Patch all return jumps in this helper to here
    ldr w1, [x19, #64]    // mov esi, [rbx + CTX_CODE_LEN]
    mov w3, #0
inline_call_func.p_ret:
    ldr w15, [x19, #132]    // cmp ecx, [rbx + CTX_RET_PCNT]
    cmp w3, w15
    b.hs inline_call_func.p_ret_d
    add x16, x19, x3, lsl #2    // mov edi, [rbx + CTX_RET_PATCHES + rcx*4]
    ldr w0, [x16, #264]
    stp x1, x3, [x28, #-16]!
    call patch_rel32
    ldp x1, x3, [x28], #16
    add w3, w3, #1
    b inline_call_func.p_ret
inline_call_func.p_ret_d:

// Restore saved compiler & lexer state
    ldr w14, [x19, #192]    // dec dword [rbx + CTX_INLINE_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #192]
    ldr x8, [x24]
    str x8, [x19, #16]    // mov [rbx + CTX_POS], rax
    ldr x8, [x24, #8]
    str x8, [x19, #336]    // mov [rbx + CTX_CUR_TOK_START], rax
    ldr w8, [x24, #16]
    str w8, [x19, #24]    // mov [rbx + CTX_TOK], eax
    ldr x8, [x24, #24]
    str x8, [x19, #32]    // mov [rbx + CTX_TOK_PTR], rax
    ldr x8, [x24, #32]
    str x8, [x19, #40]    // mov [rbx + CTX_TOK_LEN], rax
    ldr w8, [x24, #40]
    str w8, [x19, #48]    // mov [rbx + CTX_TOK_F32], eax
    ldr w8, [x24, #44]
    str w8, [x19, #164]    // mov [rbx + CTX_LOCAL_CNT], eax
    ldr w8, [x24, #48]
    str w8, [x19, #104]    // mov [rbx + CTX_CUR_MASK], eax
    ldr w8, [x24, #52]
    str w8, [x19, #108]    // mov [rbx + CTX_FN_MASK], eax
    ldr w8, [x24, #56]
    str w8, [x19, #112]    // mov [rbx + CTX_SCOPE_MASK], eax
    ldr w8, [x24, #60]
    str w8, [x19, #100]    // mov [rbx + CTX_MASK_DEPTH], eax
    ldr w8, [x24, #64]
    str w8, [x19, #116]    // mov [rbx + CTX_IN_LOOP], eax
    ldr w8, [x24, #68]
    str w8, [x19, #124]    // mov [rbx + CTX_RET_SLOT], eax
    ldr w8, [x24, #72]
    str w8, [x19, #128]    // mov [rbx + CTX_RET_COMPS], eax
    ldr w8, [x24, #76]
    str w8, [x19, #132]    // mov [rbx + CTX_RET_PCNT], eax
    add x0, x19, #264    // lea rdi, [rbx + CTX_RET_PATCHES]
    add x1, x24, #80
    mov w2, #64
    call mem_copy
    ldr w8, [x28, #16]
    str w8, [x19, #92]    // mov [rbx + CTX_NEXT_SLOT], eax

    ldr w8, [x28, #4]
    ldr w2, [x28]
    b inline_call_func.done

inline_call_func.fail_zero:
    mov w0, #1
    call alloc_slots
    str x8, [x28, #-8]!
    mov w0, w8
    call emit_zero_slot
    ldr x8, [x28], #8
    mov w2, #1
inline_call_func.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// 11. WGSL Statement & Control-Flow Compiler (SIMT Masked Execution)
// ============================================================================

parse_block:
    stp x22, x21, [x28, #-16]!
    ldr w21, [x19, #164]    // mov r12d, [rbx + CTX_LOCAL_CNT]
    ldr w22, [x19, #92]    // mov r13d, [rbx + CTX_NEXT_SLOT]
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LBRACE
    cmp w14, #5
    b.ne parse_block.done
    call wgsl_next_tok
parse_block.loop:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RBRACE
    cmp w14, #6
    b.eq parse_block.close
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, parse_block.done
    // cmp dword [rbx + CTX_ERR], 0
    ldr w14, [x19, #28]
    cbnz w14, parse_block.done
    call parse_stmt
    b parse_block.loop
parse_block.close:
    call wgsl_next_tok
parse_block.done:
    str w21, [x19, #164]    // mov [rbx + CTX_LOCAL_CNT], r12d
    str w22, [x19, #92]    // mov [rbx + CTX_NEXT_SLOT], r13d
    ldp x22, x21, [x28], #16
    return

parse_stmt:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40

    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.eq parse_stmt.empty_semi
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LBRACE
    cmp w14, #5
    b.eq parse_stmt.nested_blk

    adrp x0, kw_let
    add x0, x0, :lo12:kw_let
    mov w1, #3
    call tok_is_kw
    cbnz w8, parse_stmt.st_var

    adrp x0, kw_var
    add x0, x0, :lo12:kw_var
    mov w1, #3
    call tok_is_kw
    cbnz w8, parse_stmt.st_var

    adrp x0, kw_const
    add x0, x0, :lo12:kw_const
    mov w1, #5
    call tok_is_kw
    cbnz w8, parse_stmt.st_var

    adrp x0, kw_if
    add x0, x0, :lo12:kw_if
    mov w1, #2
    call tok_is_kw
    cbnz w8, parse_stmt.st_if

    adrp x0, kw_for
    add x0, x0, :lo12:kw_for
    mov w1, #3
    call tok_is_kw
    cbnz w8, parse_stmt.st_for

    adrp x0, kw_while
    add x0, x0, :lo12:kw_while
    mov w1, #5
    call tok_is_kw
    cbnz w8, parse_stmt.st_while

    adrp x0, kw_break
    add x0, x0, :lo12:kw_break
    mov w1, #5
    call tok_is_kw
    cbnz w8, parse_stmt.st_break

    adrp x0, kw_return
    add x0, x0, :lo12:kw_return
    mov w1, #6
    call tok_is_kw
    cbnz w8, parse_stmt.st_return

// Assignment or expression statement
    call parse_assign_or_expr
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.ne parse_stmt.done
    call wgsl_next_tok
    b parse_stmt.done

parse_stmt.empty_semi:
    call wgsl_next_tok
    b parse_stmt.done

parse_stmt.nested_blk:
    call parse_block
    b parse_stmt.done

// --- let/var/const name [: type] [= expr]; ---
parse_stmt.st_var:
    call wgsl_next_tok
    ldr x21, [x19, #32]    // mov r12, [rbx + CTX_TOK_PTR]
    ldr x22, [x19, #40]    // mov r13, [rbx + CTX_TOK_LEN]
    call wgsl_next_tok
    mov w23, #0    // explicit type comps (0=infer)
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_COLON
    cmp w14, #11
    b.ne parse_stmt.sv_eq
    call wgsl_next_tok
    call parse_wgsl_type
    mov w23, w8
parse_stmt.sv_eq:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_ASSIGN
    cmp w14, #21
    b.ne parse_stmt.sv_uninit
    call wgsl_next_tok
    call parse_expr    // eax=val_slot, edx=val_comps
    mov w24, w8
    cbnz w23, parse_stmt.sv_comps_ok
    mov w23, w2
parse_stmt.sv_comps_ok:
    str w2, [x28]    // val_comps
    mov w0, w23
    call alloc_slots
    str w8, [x28, #4]    // var_slot
// Copy val into fresh var_slot (unmasked init so variable owns its slot)
    mov w3, #0
parse_stmt.sv_cp:
    cmp w3, w23
    b.hs parse_stmt.sv_add
    str x3, [x28, #-8]!
    mov w0, w24
    ldr w14, [x28, #8]
    cmp w14, #1
    b.le parse_stmt.sv_s0
    add w0, w0, w3
parse_stmt.sv_s0:
    mov w1, #0
    call emit_load_slot
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]
    add w0, w0, w3
    mov w1, #0
    call emit_store_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b parse_stmt.sv_cp
parse_stmt.sv_uninit:
    cbnz w23, parse_stmt.sv_uok
    mov w23, #1
parse_stmt.sv_uok:
    mov w0, w23
    call alloc_slots
    str w8, [x28, #4]
    mov w3, #0
parse_stmt.sv_z:
    cmp w3, w23
    b.hs parse_stmt.sv_add
    str x3, [x28, #-8]!
    ldr w0, [x28, #12]
    add w0, w0, w3
    call emit_zero_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b parse_stmt.sv_z
parse_stmt.sv_add:
    mov x0, x21
    mov x1, x22
    ldr w2, [x28, #4]
    mov w3, w23
    call add_local
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.ne parse_stmt.done
    call wgsl_next_tok
    b parse_stmt.done

// --- if cond { then } [else (if ... | { else })] ---
parse_stmt.st_if:
    call wgsl_next_tok
    call parse_expr    // eax = cond_slot (mask in all lanes)
    mov w21, w8

// Save old_cur_mask and allocate 2 slots: [old_mask_copy, cond_copy]
    ldr w22, [x19, #104]    // mov r13d, [rbx + CTX_CUR_MASK]
    mov w0, #2
    call alloc_slots
    mov w23, w8    // r14+0 = then_mask, r14+1 = else_mask

// then_mask = old_cur_mask & cond
    mov w0, w22
    mov w1, #0
    call emit_load_slot
    mov w0, w21
    mov w1, #1
    call emit_load_slot
    mov w14, #84    // and
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    mov w0, w23
    mov w1, #0
    call emit_store_slot

// Early-skip then if all lanes false
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    str w8, [x28]    // jz_skip_then_patch

// Compile then-block with cur_mask = then_mask, mask_depth++
    str w23, [x19, #104]    // mov [rbx + CTX_CUR_MASK], r14d
    ldr w14, [x19, #100]    // inc dword [rbx + CTX_MASK_DEPTH]
    add w14, w14, #1
    str w14, [x19, #100]
    call parse_block
    ldr w14, [x19, #100]    // dec dword [rbx + CTX_MASK_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #100]

// Patch jz_skip_then to here
    ldr w0, [x28]
    ldr w1, [x19, #64]    // mov esi, [rbx + CTX_CODE_LEN]
    call patch_rel32

// Check for 'else'
    adrp x0, kw_else
    add x0, x0, :lo12:kw_else
    mov w1, #4
    call tok_is_kw
    cbz w8, parse_stmt.if_restore

// else_mask = (~cond) & old_cur_mask
    mov w0, w21
    mov w1, #0
    call emit_load_slot
    mov w0, w22
    mov w1, #1
    call emit_load_slot
    mov w14, #85    // andn (~r0 & r1)
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    add w0, w23, #1
    mov w1, #0
    call emit_store_slot

// Early-skip else if all lanes false
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    str w8, [x28, #4]    // jz_skip_else_patch

    call wgsl_next_tok    // skip 'else'
    add w8, w23, #1
    str w8, [x19, #104]    // mov [rbx + CTX_CUR_MASK], eax
    ldr w14, [x19, #100]    // inc dword [rbx + CTX_MASK_DEPTH]
    add w14, w14, #1
    str w14, [x19, #100]
// Handle 'else if' or 'else { ... }'
    adrp x0, kw_if
    add x0, x0, :lo12:kw_if
    mov w1, #2
    call tok_is_kw
    cbz w8, parse_stmt.else_blk
    call parse_stmt
    b parse_stmt.else_end
parse_stmt.else_blk:
    call parse_block
parse_stmt.else_end:
    ldr w14, [x19, #100]    // dec dword [rbx + CTX_MASK_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #100]
    ldr w0, [x28, #4]
    ldr w1, [x19, #64]    // mov esi, [rbx + CTX_CODE_LEN]
    call patch_rel32

parse_stmt.if_restore:
// Restore cur_mask = old_cur_mask & scope_mask (handles break/return inside if!)
    mov w0, w22
    mov w1, #0
    call emit_load_slot
    ldr w0, [x19, #112]    // mov edi, [rbx + CTX_SCOPE_MASK]
    mov w1, #1
    call emit_load_slot
    mov w14, #84
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    mov w0, w22
    mov w1, #0
    call emit_store_slot
    str w22, [x19, #104]    // mov [rbx + CTX_CUR_MASK], r13d
    b parse_stmt.done

// --- for (init; cond; step) { body } ---
parse_stmt.st_for:
    call wgsl_next_tok
    ldr w8, [x19, #164]    // mov eax, [rbx + CTX_LOCAL_CNT]
    str w8, [x28, #24]    // save local scope for loop var
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.ne parse_stmt.done
    call wgsl_next_tok

// 1. Compile init
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.eq parse_stmt.for_no_init
    call parse_stmt    // consumes trailing ';'
    b parse_stmt.for_init_done
parse_stmt.for_no_init:
    call wgsl_next_tok
parse_stmt.for_init_done:

// 2. Save outer loop/mask state and allocate loop_mask + body_mask
    ldr w21, [x19, #104]    // mov r12d, [rbx + CTX_CUR_MASK]
    ldr w22, [x19, #112]    // mov r13d, [rbx + CTX_SCOPE_MASK]
    ldr w8, [x19, #116]    // mov eax, [rbx + CTX_IN_LOOP]
    str w8, [x28, #28]
    ldr w8, [x19, #120]    // mov eax, [rbx + CTX_BRK_CNT]
    str w8, [x28, #32]
    mov w0, #2
    call alloc_slots
    mov w23, w8    // r14+0 = loop_mask, r14+1 = body_mask

// loop_mask = cur_mask
    mov w0, w21
    mov w1, #0
    call emit_load_slot
    mov w0, w23
    mov w1, #0
    call emit_store_slot

// L_loop_head:
    ldr w8, [x19, #64]    // mov eax, [rbx + CTX_CODE_LEN]
    str w8, [x28]    // loop_head_off

// Test loop_mask != 0
    mov w0, w23
    mov w1, #0
    call emit_load_slot
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    str w8, [x28, #4]    // jz_loop_mask_patch

// 3. Compile condition (optional)
    mov w14, #-1    // jz_cond_patch
    str w14, [x28, #8]
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.eq parse_stmt.for_no_cond
    call parse_expr    // eax = cond_slot
    str x8, [x28, #-8]!
// body_mask = loop_mask & cond
    mov w0, w23
    mov w1, #0
    call emit_load_slot
    ldr x0, [x28], #8
    mov w1, #1
    call emit_load_slot
    mov w14, #84
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    add w0, w23, #1
    mov w1, #0
    call emit_store_slot
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    str w8, [x28, #8]
    b parse_stmt.for_cond_semi
parse_stmt.for_no_cond:
    mov w0, w23
    mov w1, #0
    call emit_load_slot
    add w0, w23, #1
    mov w1, #0
    call emit_store_slot
parse_stmt.for_cond_semi:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.ne parse_stmt.for_step_save
    call wgsl_next_tok

parse_stmt.for_step_save:
// Save lexer position of step expression, skip to matching ')'
    ldr x8, [x19, #336]    // mov rax, [rbx + CTX_CUR_TOK_START]
    str x8, [x28, #16]    // step_src_pos
    mov w24, #0    // paren depth
parse_stmt.skip_step:
    // cmp dword [rbx + CTX_TOK], T_EOF
    ldr w14, [x19, #24]
    cbz w14, parse_stmt.for_body
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LPAREN
    cmp w14, #3
    b.ne parse_stmt.ss_rp
    add w24, w24, #1
    call wgsl_next_tok
    b parse_stmt.skip_step
parse_stmt.ss_rp:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.ne parse_stmt.ss_next
    cbz w24, parse_stmt.ss_end
    sub w24, w24, #1
parse_stmt.ss_next:
    call wgsl_next_tok
    b parse_stmt.skip_step
parse_stmt.ss_end:
    call wgsl_next_tok    // skip ')'

parse_stmt.for_body:
// Set active loop state
    str w23, [x19, #112]    // mov [rbx + CTX_SCOPE_MASK], r14d
    add w8, w23, #1
    str w8, [x19, #104]    // mov [rbx + CTX_CUR_MASK], eax
    mov w14, #1    // mov dword [rbx + CTX_IN_LOOP], 1
    str w14, [x19, #116]
    str wzr, [x19, #120]    // mov dword [rbx + CTX_BRK_CNT], 0
    ldr w14, [x19, #100]    // inc dword [rbx + CTX_MASK_DEPTH]
    add w14, w14, #1
    str w14, [x19, #100]
    call parse_block
    ldr w14, [x19, #100]    // dec dword [rbx + CTX_MASK_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #100]

// Save after-body lexer position
    ldr x24, [x19, #336]    // mov r15, [rbx + CTX_CUR_TOK_START]

// Compile step under outer mask so loop counter advances cleanly
    str w21, [x19, #104]    // mov [rbx + CTX_CUR_MASK], r12d
    ldr x8, [x28, #16]
    str x8, [x19, #16]    // mov [rbx + CTX_POS], rax
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RPAREN
    cmp w14, #4
    b.eq parse_stmt.for_backedge
    call parse_assign_or_expr

parse_stmt.for_backedge:
// Emit jmp L_loop_head
    call emit_jmp_placeholder
    mov w0, w8
    ldr w1, [x28]
    call patch_rel32

// L_loop_end: patch loop_mask jz, cond jz, and all break jumps
    ldr w10, [x19, #64]    // mov r11d, [rbx + CTX_CODE_LEN]
    ldr w0, [x28, #4]
    mov w1, w10
    call patch_rel32
    ldr w0, [x28, #8]
    cmp w0, #0
    b.mi parse_stmt.p_brks
    mov w1, w10
    call patch_rel32
parse_stmt.p_brks:
    mov w3, #0
parse_stmt.pb_l:
    ldr w15, [x19, #120]    // cmp ecx, [rbx + CTX_BRK_CNT]
    cmp w3, w15
    b.hs parse_stmt.pb_d
    add x16, x19, x3, lsl #2    // mov edi, [rbx + CTX_BRK_PATCHES + rcx*4]
    ldr w0, [x16, #200]
    mov w1, w10
    stp x10, x3, [x28, #-16]!
    call patch_rel32
    ldp x10, x3, [x28], #16
    add w3, w3, #1
    b parse_stmt.pb_l
parse_stmt.pb_d:

// Restore lexer to after-body position
    str x24, [x19, #16]    // mov [rbx + CTX_POS], r15
    call wgsl_next_tok

// Restore outer scope_mask &= fn_mask, cur_mask = old_cur_mask & scope_mask
    str w22, [x19, #112]    // mov [rbx + CTX_SCOPE_MASK], r13d
    mov w0, w22
    mov w1, #0
    call emit_load_slot
    ldr w0, [x19, #108]    // mov edi, [rbx + CTX_FN_MASK]
    mov w1, #1
    call emit_load_slot
    mov w14, #84
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    mov w0, w22
    mov w1, #0
    call emit_store_slot

    mov w0, w21
    mov w1, #0
    call emit_load_slot
    mov w0, w22
    mov w1, #1
    call emit_load_slot
    mov w14, #84
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    mov w0, w21
    mov w1, #0
    call emit_store_slot

    str w21, [x19, #104]    // mov [rbx + CTX_CUR_MASK], r12d
    ldr w8, [x28, #28]
    str w8, [x19, #116]    // mov [rbx + CTX_IN_LOOP], eax
    ldr w8, [x28, #32]
    str w8, [x19, #120]    // mov [rbx + CTX_BRK_CNT], eax
    ldr w8, [x28, #24]
    str w8, [x19, #164]    // mov [rbx + CTX_LOCAL_CNT], eax
    b parse_stmt.done

// --- while cond { body } ---
parse_stmt.st_while:
    call wgsl_next_tok
    ldr w21, [x19, #104]    // mov r12d, [rbx + CTX_CUR_MASK]
    ldr w22, [x19, #112]    // mov r13d, [rbx + CTX_SCOPE_MASK]
    ldr w8, [x19, #116]    // mov eax, [rbx + CTX_IN_LOOP]
    str w8, [x28, #28]
    ldr w8, [x19, #120]    // mov eax, [rbx + CTX_BRK_CNT]
    str w8, [x28, #32]
    mov w0, #2
    call alloc_slots
    mov w23, w8
    mov w0, w21
    mov w1, #0
    call emit_load_slot
    mov w0, w23
    mov w1, #0
    call emit_store_slot

    ldr w8, [x19, #64]    // mov eax, [rbx + CTX_CODE_LEN]
    str w8, [x28]
    mov w0, w23
    mov w1, #0
    call emit_load_slot
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    str w8, [x28, #4]

    call parse_expr
    str x8, [x28, #-8]!
    mov w0, w23
    mov w1, #0
    call emit_load_slot
    ldr x0, [x28], #8
    mov w1, #1
    call emit_load_slot
    mov w14, #84
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    add w0, w23, #1
    mov w1, #0
    call emit_store_slot
    call emit_movmsk_r0_eax
    call emit_jz_placeholder
    str w8, [x28, #8]

    str w23, [x19, #112]    // mov [rbx + CTX_SCOPE_MASK], r14d
    add w8, w23, #1
    str w8, [x19, #104]    // mov [rbx + CTX_CUR_MASK], eax
    mov w14, #1    // mov dword [rbx + CTX_IN_LOOP], 1
    str w14, [x19, #116]
    str wzr, [x19, #120]    // mov dword [rbx + CTX_BRK_CNT], 0
    ldr w14, [x19, #100]    // inc dword [rbx + CTX_MASK_DEPTH]
    add w14, w14, #1
    str w14, [x19, #100]
    call parse_block
    ldr w14, [x19, #100]    // dec dword [rbx + CTX_MASK_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #100]

    call emit_jmp_placeholder
    mov w0, w8
    ldr w1, [x28]
    call patch_rel32

    ldr w10, [x19, #64]    // mov r11d, [rbx + CTX_CODE_LEN]
    ldr w0, [x28, #4]
    mov w1, w10
    call patch_rel32
    ldr w0, [x28, #8]
    mov w1, w10
    call patch_rel32
    mov w3, #0
parse_stmt.wb_l:
    ldr w15, [x19, #120]    // cmp ecx, [rbx + CTX_BRK_CNT]
    cmp w3, w15
    b.hs parse_stmt.wb_d
    add x16, x19, x3, lsl #2    // mov edi, [rbx + CTX_BRK_PATCHES + rcx*4]
    ldr w0, [x16, #200]
    mov w1, w10
    stp x10, x3, [x28, #-16]!
    call patch_rel32
    ldp x10, x3, [x28], #16
    add w3, w3, #1
    b parse_stmt.wb_l
parse_stmt.wb_d:
    str w22, [x19, #112]    // mov [rbx + CTX_SCOPE_MASK], r13d
    str w21, [x19, #104]    // mov [rbx + CTX_CUR_MASK], r12d
    ldr w8, [x28, #28]
    str w8, [x19, #116]    // mov [rbx + CTX_IN_LOOP], eax
    ldr w8, [x28, #32]
    str w8, [x19, #120]    // mov [rbx + CTX_BRK_CNT], eax
    b parse_stmt.done

// --- break; ---
parse_stmt.st_break:
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.ne parse_stmt.brk_emit
    call wgsl_next_tok
parse_stmt.brk_emit:
    // cmp dword [rbx + CTX_IN_LOOP], 0
    ldr w14, [x19, #116]
    cbz w14, parse_stmt.done
// scope_mask = (~cur_mask) & scope_mask
    ldr w0, [x19, #104]    // mov edi, [rbx + CTX_CUR_MASK]
    mov w1, #0
    call emit_load_slot
    ldr w0, [x19, #112]    // mov edi, [rbx + CTX_SCOPE_MASK]
    mov w1, #1
    call emit_load_slot
    mov w14, #85    // andn
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    ldr w0, [x19, #112]    // mov edi, [rbx + CTX_SCOPE_MASK]
    mov w1, #0
    call emit_store_slot
// Zero cur_mask for rest of current block
    ldr w0, [x19, #104]    // mov edi, [rbx + CTX_CUR_MASK]
    call emit_zero_slot
// Early-out: if scope_mask == 0, jump straight to L_loop_end
    ldr w0, [x19, #112]    // mov edi, [rbx + CTX_SCOPE_MASK]
    mov w1, #0
    call emit_load_slot
    call emit_movmsk_r0_eax
    ldr w3, [x19, #120]    // mov ecx, [rbx + CTX_BRK_CNT]
    cmp w3, #16
    b.hs parse_stmt.done
    call emit_jz_placeholder
    ldr w3, [x19, #120]    // mov ecx, [rbx + CTX_BRK_CNT]
    add x16, x19, x3, lsl #2    // mov [rbx + CTX_BRK_PATCHES + rcx*4], eax
    str w8, [x16, #200]
    ldr w14, [x19, #120]    // inc dword [rbx + CTX_BRK_CNT]
    add w14, w14, #1
    str w14, [x19, #120]
    b parse_stmt.done

// --- return [expr]; ---
parse_stmt.st_return:
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.eq parse_stmt.ret_void
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RBRACE
    cmp w14, #6
    b.eq parse_stmt.ret_void
    call parse_expr    // eax=val_slot, edx=val_comps
    mov w21, w8
    mov w22, w2
    ldr w23, [x19, #124]    // mov r14d, [rbx + CTX_RET_SLOT]
    ldr w24, [x19, #128]    // mov r15d, [rbx + CTX_RET_COMPS]
    mov w3, #0
parse_stmt.ret_cp:
    cmp w3, w24
    b.hs parse_stmt.ret_void
    str x3, [x28, #-8]!
    add w0, w23, w3
    mov w1, w21
    cmp w22, #1
    b.le parse_stmt.rs_ok
    add w1, w1, w3
parse_stmt.rs_ok:
    call emit_assign_slot
    ldr x3, [x28], #8
    add w3, w3, #1
    b parse_stmt.ret_cp
parse_stmt.ret_void:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_SEMI
    cmp w14, #9
    b.ne parse_stmt.ret_mask
    call wgsl_next_tok
parse_stmt.ret_mask:
// If top-level unmasked, emit unconditional jump to L_fn_end
    // cmp dword [rbx + CTX_MASK_DEPTH], 0
    ldr w14, [x19, #100]
    cbnz w14, parse_stmt.ret_masked
    ldr w3, [x19, #132]    // mov ecx, [rbx + CTX_RET_PCNT]
    cmp w3, #16
    b.hs parse_stmt.done
    call emit_jmp_placeholder
    ldr w3, [x19, #132]    // mov ecx, [rbx + CTX_RET_PCNT]
    add x16, x19, x3, lsl #2    // mov [rbx + CTX_RET_PATCHES + rcx*4], eax
    str w8, [x16, #264]
    ldr w14, [x19, #132]    // inc dword [rbx + CTX_RET_PCNT]
    add w14, w14, #1
    str w14, [x19, #132]
    b parse_stmt.done
parse_stmt.ret_masked:
// Clear cur_mask from fn_mask and scope_mask, zero cur_mask, jz L_fn_end if fn_mask==0
    ldr w0, [x19, #104]    // mov edi, [rbx + CTX_CUR_MASK]
    mov w1, #0
    call emit_load_slot
    ldr w0, [x19, #108]    // mov edi, [rbx + CTX_FN_MASK]
    mov w1, #1
    call emit_load_slot
    mov w14, #85
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    ldr w0, [x19, #108]    // mov edi, [rbx + CTX_FN_MASK]
    mov w1, #0
    call emit_store_slot
    ldr w0, [x19, #104]    // mov edi, [rbx + CTX_CUR_MASK]
    mov w1, #0
    call emit_load_slot
    ldr w0, [x19, #112]    // mov edi, [rbx + CTX_SCOPE_MASK]
    mov w1, #1
    call emit_load_slot
    mov w14, #85
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    ldr w0, [x19, #112]    // mov edi, [rbx + CTX_SCOPE_MASK]
    mov w1, #0
    call emit_store_slot
    ldr w0, [x19, #104]    // mov edi, [rbx + CTX_CUR_MASK]
    call emit_zero_slot
    ldr w0, [x19, #108]    // mov edi, [rbx + CTX_FN_MASK]
    mov w1, #0
    call emit_load_slot
    call emit_movmsk_r0_eax
    ldr w3, [x19, #132]    // mov ecx, [rbx + CTX_RET_PCNT]
    cmp w3, #16
    b.hs parse_stmt.done
    call emit_jz_placeholder
    ldr w3, [x19, #132]    // mov ecx, [rbx + CTX_RET_PCNT]
    add x16, x19, x3, lsl #2    // mov [rbx + CTX_RET_PATCHES + rcx*4], eax
    str w8, [x16, #264]
    ldr w14, [x19, #132]    // inc dword [rbx + CTX_RET_PCNT]
    add w14, w14, #1
    str w14, [x19, #132]

parse_stmt.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// 12. Assignment Statements (local, local.swiz, storage[idx], ++/--, +=/-=/*=//=)
// ============================================================================
parse_assign_or_expr:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #48

    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_IDENT
    cmp w14, #2
    b.ne parse_assign_or_expr.fallback_expr

// Save lexer position in case this is a plain expression
    ldr x8, [x19, #336]    // mov rax, [rbx + CTX_CUR_TOK_START]
    str x8, [x28]
    ldr x21, [x19, #32]    // mov r12, [rbx + CTX_TOK_PTR]
    ldr x22, [x19, #40]    // mov r13, [rbx + CTX_TOK_LEN]

// Check local first
    mov x0, x21
    mov x1, x22
    call find_local
    cbnz x8, parse_assign_or_expr.loc_lhs

// Check storage global
    mov x0, x21
    mov x1, x22
    call find_global
    cbz x8, parse_assign_or_expr.fallback_expr
    ldr w14, [x8, #36]    // cmp dword [rax + WG_KIND], GB_STORAGE_RW
    cmp w14, #3
    b.eq parse_assign_or_expr.st_lhs
    ldr w14, [x8, #36]    // cmp dword [rax + WG_KIND], GB_STORAGE_R
    cmp w14, #2
    b.eq parse_assign_or_expr.st_lhs
    b parse_assign_or_expr.fallback_expr

// --- Local variable assignment: x [= | += | -= | *= | /= | ++ | --] or x.swiz = ... ---
parse_assign_or_expr.loc_lhs:
    mov x23, x8    // WgLocal*
    call wgsl_next_tok
// Optional swizzle mask: [rsp+8..11] = swiz_idx[0..3], [rsp+12] = swiz_len (0=whole var)
    str wzr, [x28, #12]
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_DOT
    cmp w14, #12
    b.ne parse_assign_or_expr.loc_op
    call wgsl_next_tok
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_IDENT
    cmp w14, #2
    b.ne parse_assign_or_expr.rewind_expr
    ldr x4, [x19, #32]    // mov r8, [rbx + CTX_TOK_PTR]
    ldr x5, [x19, #40]    // mov r9, [rbx + CTX_TOK_LEN]
    cmp x5, #1
    b.lo parse_assign_or_expr.rewind_expr
    cmp x5, #4
    b.hi parse_assign_or_expr.rewind_expr
    str w5, [x28, #12]
    mov w3, #0
parse_assign_or_expr.ls_l:
    cmp x3, x5
    b.hs parse_assign_or_expr.ls_d
    ldrb w14, [x4, x3]
    bfi x8, x14, #0, #8
    call swizzle_char_idx
    cmp w8, #0
    b.mi parse_assign_or_expr.rewind_expr
    add x16, x28, x3
    strb w8, [x16, #8]
    add x3, x3, #1
    b parse_assign_or_expr.ls_l
parse_assign_or_expr.ls_d:
    call wgsl_next_tok

parse_assign_or_expr.loc_op:
    ldr w8, [x19, #24]    // mov eax, [rbx + CTX_TOK]
    cmp w8, #26    // cmp eax, T_PLUSPLUS
    b.eq parse_assign_or_expr.loc_inc
    cmp w8, #27    // cmp eax, T_MINUSMINUS
    b.eq parse_assign_or_expr.loc_dec
    cmp w8, #21    // cmp eax, T_ASSIGN
    b.lo parse_assign_or_expr.rewind_expr
    cmp w8, #25    // cmp eax, T_SLASHEQ
    b.hi parse_assign_or_expr.rewind_expr
    mov w24, w8    // op token
    call wgsl_next_tok
    call parse_expr    // eax=rhs_slot, edx=rhs_comps
    str w8, [x28, #16]
    str w2, [x28, #20]

// Determine destination component count
    ldr w3, [x28, #12]
    cbnz w3, parse_assign_or_expr.ld_cnt_ok
    ldr w3, [x23, #40]    // mov ecx, [r14 + WL_COMPS]
parse_assign_or_expr.ld_cnt_ok:
    str w3, [x28, #24]

// Assign each component k = 0..cnt-1
    mov w4, #0
parse_assign_or_expr.la_loop:
    ldr w15, [x28, #24]
    cmp w4, w15
    b.hs parse_assign_or_expr.done
// dst_slot = WL_SLOT + (swiz[k] if swiz_len else k)
    ldr w5, [x23, #36]    // mov r9d, [r14 + WL_SLOT]
    ldr w14, [x28, #12]
    cbz w14, parse_assign_or_expr.la_nosw
    add x16, x28, x4
    ldrb w8, [x16, #8]
    add w5, w5, w8
    b parse_assign_or_expr.la_got_dst
parse_assign_or_expr.la_nosw:
    add w5, w5, w4
parse_assign_or_expr.la_got_dst:
// rhs_slot_k = rhs_slot + (k if rhs_comps > 1 else 0)
    ldr w9, [x28, #16]
    ldr w14, [x28, #20]
    cmp w14, #1
    b.le parse_assign_or_expr.la_got_rhs
    add w9, w9, w4
parse_assign_or_expr.la_got_rhs:
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    cmp w24, #21    // cmp r15d, T_ASSIGN
    b.eq parse_assign_or_expr.la_direct
// Compound op (+=, -=, *=, /=)
    mov w0, w5
    mov w1, #0
    call emit_load_slot
    ldr x9, [x28]
    mov w0, w9
    mov w1, #1
    call emit_load_slot
    mov w14, #88
    bfi x0, x14, #0, #8
    cmp w24, #22    // cmp r15d, T_PLUSEQ
    b.eq parse_assign_or_expr.la_alu
    mov w14, #92
    bfi x0, x14, #0, #8
    cmp w24, #23    // cmp r15d, T_MINUSEQ
    b.eq parse_assign_or_expr.la_alu
    mov w14, #89
    bfi x0, x14, #0, #8
    cmp w24, #24    // cmp r15d, T_STAREQ
    b.eq parse_assign_or_expr.la_alu
    mov w14, #94
    bfi x0, x14, #0, #8
parse_assign_or_expr.la_alu:
    call emit_alu_r0_r1
    mov w0, #1
    call alloc_slots
    mov w9, w8
    str x9, [x28]
    mov w0, w9
    mov w1, #0
    call emit_store_slot
parse_assign_or_expr.la_direct:
    ldr x1, [x28], #8    // src_slot
    ldr x0, [x28], #8    // dst_slot
    call emit_assign_slot
    ldr x4, [x28], #8
    add w4, w4, #1
    b parse_assign_or_expr.la_loop

parse_assign_or_expr.loc_inc:
    adrp x16, f32_one
    ldr w24, [x16, :lo12:f32_one]
    b parse_assign_or_expr.loc_incdec
parse_assign_or_expr.loc_dec:
    adrp x16, f32_neg_one
    ldr w24, [x16, :lo12:f32_neg_one]
parse_assign_or_expr.loc_incdec:
    call wgsl_next_tok
    mov w0, #1
    call alloc_slots
    mov w21, w8
    mov w0, w24
    mov w1, w21
    call emit_bcast_const
    ldr w0, [x23, #36]    // mov edi, [r14 + WL_SLOT]
    mov w1, #0
    call emit_load_slot
    mov w0, w21
    mov w1, #1
    call emit_load_slot
    mov w14, #88
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    mov w0, w21
    mov w1, #0
    call emit_store_slot
    ldr w0, [x23, #36]    // mov edi, [r14 + WL_SLOT]
    mov w1, w21
    call emit_assign_slot
    b parse_assign_or_expr.done

// --- Storage buffer assignment: out[idx] [= | += | -= | *= | /=] expr ---
parse_assign_or_expr.st_lhs:
    call wgsl_next_tok
// Optional .field before [idx]
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_DOT
    cmp w14, #12
    b.ne parse_assign_or_expr.st_br
    call wgsl_next_tok
    call wgsl_next_tok
parse_assign_or_expr.st_br:
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_LBRACK
    cmp w14, #7
    b.ne parse_assign_or_expr.rewind_expr
    call wgsl_next_tok
    call parse_expr    // eax = idx_slot
    mov w23, w8
    ldr w14, [x19, #24]    // cmp dword [rbx + CTX_TOK], T_RBRACK
    cmp w14, #8
    b.ne parse_assign_or_expr.rewind_expr
    call wgsl_next_tok
    ldr w8, [x19, #24]    // mov eax, [rbx + CTX_TOK]
    cmp w8, #21    // cmp eax, T_ASSIGN
    b.lo parse_assign_or_expr.rewind_expr
    cmp w8, #25    // cmp eax, T_SLASHEQ
    b.hi parse_assign_or_expr.rewind_expr
    mov w24, w8
    call wgsl_next_tok
    call parse_expr    // eax = val_slot
    mov w21, w8

    cmp w24, #21    // cmp r15d, T_ASSIGN
    b.eq parse_assign_or_expr.st_write
// Compound storage write: load old value first
    mov w0, w23
    mov w1, #0
    call emit_load_slot
    .pushsection .rodata
    .balign 4
    .word .La64_30_end - .La64_30
.La64_30:
      ldr x0, [x21, #16]
      ldr x1, [x21, #24]
.La64_30_end:
    .popsection
    adrp x1, .La64_30
    add x1, x1, :lo12:.La64_30
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    mov w0, #4    // mov edi, H_STORAGE_LOAD
    call emit_call_helper
    mov w0, w21
    mov w1, #1
    call emit_load_slot
    mov w14, #88
    bfi x0, x14, #0, #8
    cmp w24, #22    // cmp r15d, T_PLUSEQ
    b.eq parse_assign_or_expr.st_alu
    mov w14, #92
    bfi x0, x14, #0, #8
    cmp w24, #23    // cmp r15d, T_MINUSEQ
    b.eq parse_assign_or_expr.st_alu
    mov w14, #89
    bfi x0, x14, #0, #8
    cmp w24, #24    // cmp r15d, T_STAREQ
    b.eq parse_assign_or_expr.st_alu
    mov w14, #94
    bfi x0, x14, #0, #8
parse_assign_or_expr.st_alu:
    call emit_alu_r0_r1
    mov w0, #1
    call alloc_slots
    mov w21, w8
    mov w0, w21
    mov w1, #0
    call emit_store_slot

parse_assign_or_expr.st_write:
// Call H_STORAGE_STORE(rdi=storage_ptr, rsi=storage_size, r0=idx, r1=val, r2=cur_mask)
    mov w0, w23
    mov w1, #0
    call emit_load_slot
    mov w0, w21
    mov w1, #1
    call emit_load_slot
    ldr w0, [x19, #104]    // mov edi, [rbx + CTX_CUR_MASK]
    mov w1, #2
    call emit_load_slot
    .pushsection .rodata
    .balign 4
    .word .La64_31_end - .La64_31
.La64_31:
      ldr x0, [x21, #16]
      ldr x1, [x21, #24]
.La64_31_end:
    .popsection
    adrp x1, .La64_31
    add x1, x1, :lo12:.La64_31
    ldr w3, [x1, #-4]
    call ce_words    // %define WP_BUILTIN              28  ; dword
    mov w0, #5    // mov edi, H_STORAGE_STORE
    call emit_call_helper
    b parse_assign_or_expr.done

parse_assign_or_expr.rewind_expr:
    ldr x8, [x28]
    str x8, [x19, #16]    // mov [rbx + CTX_POS], rax
    call wgsl_next_tok
parse_assign_or_expr.fallback_expr:
    call parse_expr
parse_assign_or_expr.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// 13. webgpu_create_shader: Full WGSL Compilation & Strict W^X Finalization
// ============================================================================

// webgpu_create_shader(rdi=wgsl_ptr, esi=wgsl_len, rdx=name_ptr, ecx=name_len) -> eax (0..15 or -1)
webgpu_create_shader:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // 16-byte aligned

    cbz x0, webgpu_create_shader.err_early
    cmp w1, #0
    b.le webgpu_create_shader.err_early

    str x0, [x28]    // wgsl_ptr
    str w1, [x28, #8]    // wgsl_len
    str x2, [x28, #16]    // name_ptr
    str w3, [x28, #24]    // name_len

    call webgpu_has_avx2
    str w8, [x28, #28]    // use_avx2

// Find free shader slot (0..15)
    adrp x21, g_shaders
    add x21, x21, :lo12:g_shaders
    mov w22, #0
webgpu_create_shader.find_slot:
    cmp w22, #16    // cmp r13d, WGPU_MAX_SHADERS
    b.hs webgpu_create_shader.err_early
    // cmp dword [r12 + WSH_ACTIVE], 0
    ldr w14, [x21]
    cbz w14, webgpu_create_shader.got_slot
    add x21, x21, #128    // add r12, WSH_SIZE
    add w22, w22, #1
    b webgpu_create_shader.find_slot
webgpu_create_shader.got_slot:
    str w22, [x28, #32]    // shader_id

// 1. Allocate temporary CompileCtx (64KB RW)
    mov w0, #0x10000    // mov rdi, WGPU_CTX_BYTES
    call mem_alloc_pages
    cbz x8, webgpu_create_shader.err_early
    mov x19, x8

// 2. Allocate JIT code buffer via strict W^X: mmap(PROT_READ | PROT_WRITE) ONLY!
    mov w0, #0
    mov w1, #0x10000    // mov rsi, WGPU_JIT_BYTES
    mov w2, #3    // mov edx, PROT_RW
    mov w3, #34    // mov ecx, MAP_PRIV_ANON
    mov x4, #-1
    mov w5, #0
    call sys_mmap
    cmn x8, #4096
    b.hs webgpu_create_shader.fail_free_ctx
    mov x23, x8    // code_ptr (RW)

// 3. Allocate 4KB float32 constant pool
    mov w0, #4096    // mov rdi, WGPU_CONST_BYTES
    call mem_alloc_pages
    cbz x8, webgpu_create_shader.fail_free_code
    mov x24, x8    // const_pool_ptr

// Init CompileCtx
    ldr x8, [x28]
    str x8, [x19]    // mov [rbx + CTX_SRC_PTR], rax
    ldr w8, [x28, #8]
    str x8, [x19, #8]    // mov [rbx + CTX_SRC_LEN], rax
    str x23, [x19, #56]    // mov [rbx + CTX_CODE_PTR], r14
    str x24, [x19, #80]    // mov [rbx + CTX_CONST_PTR], r15
    ldr w8, [x28, #28]
    str w8, [x19, #68]    // mov [rbx + CTX_USE_AVX2], eax
    mov w3, #4
    mov w2, #16
    cbz w8, webgpu_create_shader.lane_ok
    mov w3, #8
    mov w2, #32
webgpu_create_shader.lane_ok:
    str w3, [x19, #72]    // mov [rbx + CTX_LANE_W], ecx
    str w2, [x19, #76]    // mov [rbx + CTX_STRIDE], edx

// 4. Scan top-level WGSL declarations
    call wgsl_scan_module

// Locate entry function: prefer @compute or @fragment
    mov w3, #0
    mov w4, #0    // entry WgFunc*
webgpu_create_shader.find_entry:
    ldr w15, [x19, #160]    // cmp ecx, [rbx + CTX_FUNC_CNT]
    cmp w3, w15
    b.hs webgpu_create_shader.entry_checked
    mov x13, #320    // imul rax, rcx, WFN_SIZE
    mul x8, x3, x13
    add x5, x19, x8    // lea r9, [rbx + CTX_FUNCS + rax]
    add x5, x5, #4096
    add x5, x5, #2048
    ldr w2, [x5, #36]    // mov edx, [r9 + WFN_STAGE]
    cmp w2, #1    // cmp edx, STAGE_COMPUTE
    b.eq webgpu_create_shader.got_entry
    cmp w2, #2    // cmp edx, STAGE_FRAGMENT
    b.eq webgpu_create_shader.got_entry
    add w3, w3, #1
    b webgpu_create_shader.find_entry
webgpu_create_shader.got_entry:
    mov x4, x5
webgpu_create_shader.entry_checked:
    cbz x4, webgpu_create_shader.fail_free_all
    str x4, [x28, #40]    // entry WgFunc*

// Set shader kind (0=compute, 1=fragment)
    mov w8, #0
    ldr w14, [x4, #36]    // cmp dword [r8 + WFN_STAGE], STAGE_FRAGMENT
    cmp w14, #2
    cset w12, eq
    bfi x8, x12, #0, #8
    str w8, [x19, #136]    // mov [rbx + CTX_SH_KIND], eax

// 5. Emit function prologue & initialize fixed mask slots 0..3
//   slot 0 = all_ones_mask
//   slot 1 = cur_mask
//   slot 2 = fn_mask
//   slot 3 = scope_mask
    mov w14, #4    // mov dword [rbx + CTX_NEXT_SLOT], 4
    str w14, [x19, #92]
    mov w14, #4    // mov dword [rbx + CTX_MAX_SLOT], 4
    str w14, [x19, #96]
    mov w14, #1    // mov dword [rbx + CTX_CUR_MASK], 1
    str w14, [x19, #104]
    mov w14, #2    // mov dword [rbx + CTX_FN_MASK], 2
    str w14, [x19, #108]
    mov w14, #3    // mov dword [rbx + CTX_SCOPE_MASK], 3
    str w14, [x19, #112]

    call emit_prologue
    mov w0, #0
    call emit_all_ones_slot    // slot 0 = all ones

// Initialize active lane mask: compute masks gid.x < RCTX_WIDTH; fragment = all ones
    // cmp dword [rbx + CTX_SH_KIND], 0
    ldr w14, [x19, #136]
    cbnz w14, webgpu_create_shader.init_frag_mask
// Compute active mask: (x_start + lane_offs) < width
    mov w0, #2
    call alloc_slots
    mov w3, w8    // ecx=x_vec, ecx+1=w_vec
    str x3, [x28, #-8]!
    mov w0, #56    // mov edi, RCTX_X_START
    mov w1, w3
    call emit_load_rctx_i32_bcast
    ldr x3, [x28]
    mov w0, w3
    call emit_add_lane_offs
    ldr x3, [x28]
    mov w0, #40    // mov edi, RCTX_WIDTH
    add w1, w3, #1
    call emit_load_rctx_i32_bcast
    ldr x3, [x28]
    mov w0, w3
    mov w1, #0
    call emit_load_slot
    ldr x3, [x28], #8
    add w0, w3, #1
    mov w1, #1
    call emit_load_slot
    mov w14, #1    // LT
    bfi x0, x14, #0, #8
    call emit_cmp_r0_r1
    b webgpu_create_shader.store_init_masks

webgpu_create_shader.init_frag_mask:
    mov w0, #0
    mov w1, #0
    call emit_load_slot    // r0 = all_ones

webgpu_create_shader.store_init_masks:
    mov w0, #1
    mov w1, #0
    call emit_store_slot    // cur_mask
    mov w0, #2
    mov w1, #0
    call emit_store_slot    // fn_mask
    mov w0, #3
    mov w1, #0
    call emit_store_slot    // scope_mask

// Allocate entry return slot (4 comps for fragment RGBA)
    ldr x4, [x28, #40]
    ldr w8, [x4, #48]    // mov eax, [r8 + WFN_RET_COMPS]
    ldr w14, [x19, #136]    // cmp dword [rbx + CTX_SH_KIND], 1
    cmp w14, #1
    b.ne webgpu_create_shader.ret_c_ok
    mov w8, #4
webgpu_create_shader.ret_c_ok:
    str w8, [x19, #128]    // mov [rbx + CTX_RET_COMPS], eax
    cbz w8, webgpu_create_shader.bind_entry_params
    mov w0, w8
    call alloc_slots
    str w8, [x19, #124]    // mov [rbx + CTX_RET_SLOT], eax
// Default RGBA = (0, 0, 0, 1)
    mov w3, w8
    str x3, [x28, #-8]!
    mov w0, w3
    call emit_zero_slot
    ldr x3, [x28]
    add w0, w3, #1
    call emit_zero_slot
    ldr x3, [x28]
    add w0, w3, #2
    call emit_zero_slot
    ldr x3, [x28], #8
    ldr w14, [x19, #128]    // cmp dword [rbx + CTX_RET_COMPS], 4
    cmp w14, #4
    b.lo webgpu_create_shader.bind_entry_params
    adrp x16, f32_one
    ldr w0, [x16, :lo12:f32_one]
    add w1, w3, #3
    call emit_bcast_const

// 6. Bind entry function @builtin / @location parameters
webgpu_create_shader.bind_entry_params:
    ldr x4, [x28, #40]    // entry WgFunc*
    mov w3, #0
webgpu_create_shader.ep_loop:
    ldr w15, [x4, #52]    // cmp ecx, [r8 + WFN_PCNT]
    cmp w3, w15
    b.hs webgpu_create_shader.compile_entry_body
    stp x4, x3, [x28, #-16]!
    lsl x8, x3, #5    // imul rax, rcx, WP_SIZE
    add x5, x4, x8    // lea r9, [r8 + WFN_PARAMS + rax]
    add x5, x5, #64
    ldr w8, [x5, #28]    // mov eax, [r9 + WP_BUILTIN]
    cmp w8, #1    // cmp eax, BI_GID
    b.eq webgpu_create_shader.bp_gid
    cmp w8, #3    // cmp eax, BI_LID
    b.eq webgpu_create_shader.bp_gid
    cmp w8, #4    // cmp eax, BI_WID
    b.eq webgpu_create_shader.bp_gid
    cmp w8, #2    // cmp eax, BI_POS
    b.eq webgpu_create_shader.bp_pos
    cmp w8, #5    // cmp eax, BI_UV
    b.eq webgpu_create_shader.bp_uv
// Default: treat fragment param as fragCoord if 4 comps or uv if 2 comps
    ldr w14, [x19, #136]    // cmp dword [rbx + CTX_SH_KIND], 1
    cmp w14, #1
    b.ne webgpu_create_shader.bp_gid
    ldr w14, [x5, #24]    // cmp dword [r9 + WP_COMPS], 2
    cmp w14, #2
    b.eq webgpu_create_shader.bp_uv
    b webgpu_create_shader.bp_pos

webgpu_create_shader.bp_gid:
    str x5, [x28, #-8]!
    mov w0, #3
    call alloc_slots
    mov w9, w8
    str x9, [x28, #-8]!
    mov w0, #56    // mov edi, RCTX_X_START
    mov w1, w9
    call emit_load_rctx_i32_bcast
    ldr x9, [x28]
    mov w0, w9
    call emit_add_lane_offs
    ldr x9, [x28]
    mov w0, #52    // mov edi, RCTX_Y
    add w1, w9, #1
    call emit_load_rctx_i32_bcast
    ldr x9, [x28]
    mov w0, #60    // mov edi, RCTX_Z
    add w1, w9, #2
    call emit_load_rctx_i32_bcast
    ldp x9, x5, [x28], #16
    mov x0, x5    // lea rdi, [r9 + WP_NAME]
    ldr w1, [x5, #20]    // mov esi, [r9 + WP_NLEN]
    mov w2, w9
    mov w3, #3
    call add_local
    b webgpu_create_shader.ep_next

webgpu_create_shader.bp_pos:
    str x5, [x28, #-8]!
    mov w0, #4
    call alloc_slots
    mov w9, w8
    str x9, [x28, #-8]!
// fragCoord.x = x_start + {0.5..7.5}
    mov w0, #56    // mov edi, RCTX_X_START
    mov w1, w9
    call emit_load_rctx_i32_bcast
    ldr x9, [x28]
    mov w0, w9
    call emit_add_lane_offs
// fragCoord.y = y + 0.5
    ldr x9, [x28]
    mov w0, #52    // mov edi, RCTX_Y
    add w1, w9, #1
    call emit_load_rctx_i32_bcast
    mov w0, #1
    call alloc_slots
    str x8, [x28, #-8]!
    adrp x16, f32_half
    ldr w0, [x16, :lo12:f32_half]
    mov w1, w8
    call emit_bcast_const
    ldr x9, [x28, #8]
    add w0, w9, #1
    mov w1, #0
    call emit_load_slot
    ldr x0, [x28], #8
    mov w1, #1
    call emit_load_slot
    mov w14, #88
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    ldr x9, [x28]
    add w0, w9, #1
    mov w1, #0
    call emit_store_slot
// fragCoord.z = 0.0, fragCoord.w = 1.0
    ldr x9, [x28]
    add w0, w9, #2
    call emit_zero_slot
    ldr x9, [x28]
    adrp x16, f32_one
    ldr w0, [x16, :lo12:f32_one]
    add w1, w9, #3
    call emit_bcast_const
    ldp x9, x5, [x28], #16
    mov x0, x5    // lea rdi, [r9 + WP_NAME]
    ldr w1, [x5, #20]    // mov esi, [r9 + WP_NLEN]
    mov w2, w9
    mov w3, #4
    call add_local
    b webgpu_create_shader.ep_next

webgpu_create_shader.bp_uv:
    str x5, [x28, #-8]!
    mov w0, #4
    call alloc_slots
    mov w9, w8    // +0=u, +1=v, +2=w_tmp, +3=h_tmp
    str x9, [x28, #-8]!
    mov w0, #56    // mov edi, RCTX_X_START
    mov w1, w9
    call emit_load_rctx_i32_bcast
    ldr x9, [x28]
    mov w0, w9
    call emit_add_lane_offs
    ldr x9, [x28]
    mov w0, #40    // mov edi, RCTX_WIDTH
    add w1, w9, #2
    call emit_load_rctx_i32_bcast
    ldr x9, [x28]
    mov w0, w9
    mov w1, #0
    call emit_load_slot
    ldr x9, [x28]
    add w0, w9, #2
    mov w1, #1
    call emit_load_slot
    mov w14, #94    // x / width
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    ldr x9, [x28]
    mov w0, w9
    mov w1, #0
    call emit_store_slot
    ldr x9, [x28]
    mov w0, #52    // mov edi, RCTX_Y
    add w1, w9, #1
    call emit_load_rctx_i32_bcast
    ldr x9, [x28]
    mov w0, #44    // mov edi, RCTX_HEIGHT
    add w1, w9, #3
    call emit_load_rctx_i32_bcast
    ldr x9, [x28]
    add w0, w9, #1
    mov w1, #0
    call emit_load_slot
    ldr x9, [x28]
    add w0, w9, #3
    mov w1, #1
    call emit_load_slot
    mov w14, #94    // y / height
    bfi x0, x14, #0, #8
    call emit_alu_r0_r1
    ldr x9, [x28]
    add w0, w9, #1
    mov w1, #0
    call emit_store_slot
    ldp x9, x5, [x28], #16
    mov x0, x5    // lea rdi, [r9 + WP_NAME]
    ldr w1, [x5, #20]    // mov esi, [r9 + WP_NLEN]
    mov w2, w9
    mov w3, #2
    call add_local

webgpu_create_shader.ep_next:
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b webgpu_create_shader.ep_loop

// 7. Compile entry function body!
webgpu_create_shader.compile_entry_body:
    ldr x4, [x28, #40]
    ldr x8, [x4, #40]    // mov rax, [r8 + WFN_BODY_POS]
    str x8, [x19, #16]    // mov [rbx + CTX_POS], rax
    call wgsl_next_tok
    call parse_block

// Patch all entry return jumps to L_entry_end
    ldr w1, [x19, #64]    // mov esi, [rbx + CTX_CODE_LEN]
    mov w3, #0
webgpu_create_shader.pe_ret:
    ldr w15, [x19, #132]    // cmp ecx, [rbx + CTX_RET_PCNT]
    cmp w3, w15
    b.hs webgpu_create_shader.pe_ret_d
    add x16, x19, x3, lsl #2    // mov edi, [rbx + CTX_RET_PATCHES + rcx*4]
    ldr w0, [x16, #264]
    stp x1, x3, [x28, #-16]!
    call patch_rel32
    ldp x1, x3, [x28], #16
    add w3, w3, #1
    b webgpu_create_shader.pe_ret
webgpu_create_shader.pe_ret_d:

// For fragment shaders, emit SIMD RGBA -> BGRA32 packer + store
    ldr w14, [x19, #136]    // cmp dword [rbx + CTX_SH_KIND], 1
    cmp w14, #1
    b.ne webgpu_create_shader.emit_end
    ldr w0, [x19, #124]    // mov edi, [rbx + CTX_RET_SLOT]
    call emit_frag_pack_bgra

webgpu_create_shader.emit_end:
    call emit_epilogue

// Patch exact 32-byte aligned frame size in prologue
    ldr w8, [x19, #96]    // mov eax, [rbx + CTX_MAX_SLOT]
    ldr w14, [x19, #76]    // imul eax, [rbx + CTX_STRIDE]
    mul w8, w14, w8
    add w8, w8, #63
    and w8, w8, #0xffffffe0
    ldr w3, [x19, #196]    // mov ecx, [rbx + CTX_FRAME_PATCH]
    mov w2, w8
    and w2, w2, #0xfff
    lsl w2, w2, #10
    ldr w14, [x23, x3]    // low 12 bits
    orr w14, w14, w2
    str w14, [x23, x3]
    lsr w8, w8, #12
    lsl w8, w8, #10
    add x16, x23, x3    // high 12 bits
    ldr w14, [x16, #4]
    orr w14, w14, w8
    str w14, [x16, #4]

// Check for compile error
    // cmp dword [rbx + CTX_ERR], 0
    ldr w14, [x19, #28]
    cbnz w14, webgpu_create_shader.fail_free_all
    ldr w8, [x19, #64]    // mov eax, [rbx + CTX_CODE_LEN]
    cmp w8, #0
    b.le webgpu_create_shader.fail_free_all

// 8. STRICT W^X: mprotect(code_ptr, WGPU_JIT_BYTES, PROT_READ | PROT_EXEC)!
    mov x0, x23
    mov w1, #0x10000    // mov rsi, WGPU_JIT_BYTES
    mov w2, #5    // mov edx, PROT_RX
    call sys_mprotect
    cmp x8, #0
    b.mi webgpu_create_shader.fail_free_all

// 9. Populate shader table entry (r12 = WShader*)
    mov x0, x21
    mov w1, #128    // mov esi, WSH_SIZE
    call mem_zero

    mov w14, #1    // mov dword [r12 + WSH_ACTIVE], 1
    str w14, [x21]
    ldr w8, [x19, #136]    // mov eax, [rbx + CTX_SH_KIND]
    str w8, [x21, #4]    // mov [r12 + WSH_KIND], eax
    str x23, [x21, #8]    // mov [r12 + WSH_CODE_PTR], r14
    ldr w8, [x19, #64]    // mov eax, [rbx + CTX_CODE_LEN]
    str w8, [x21, #16]    // mov [r12 + WSH_CODE_SIZE], eax
    ldr w8, [x19, #140]    // mov eax, [rbx + CTX_WG_X]
    str w8, [x21, #20]    // mov [r12 + WSH_WG_X], eax
    ldr w8, [x19, #144]    // mov eax, [rbx + CTX_WG_Y]
    str w8, [x21, #24]    // mov [r12 + WSH_WG_Y], eax
    ldr w8, [x19, #148]    // mov eax, [rbx + CTX_WG_Z]
    str w8, [x21, #28]    // mov [r12 + WSH_WG_Z], eax
    str x24, [x21, #32]    // mov [r12 + WSH_CONST_PTR], r15
    ldr w8, [x19, #68]    // mov eax, [rbx + CTX_USE_AVX2]
    str w8, [x21, #60]    // mov [r12 + WSH_AVX2], eax

// Copy shader name (fallback to entry fn name or "wgsl_shader")
    ldr x1, [x28, #16]    // name_ptr
    ldr w3, [x28, #24]    // name_len
    cbz x1, webgpu_create_shader.use_def_name
    cmp w3, #0
    b.le webgpu_create_shader.use_def_name
    b webgpu_create_shader.cp_sh_name
webgpu_create_shader.use_def_name:
    adrp x1, def_sh_name
    add x1, x1, :lo12:def_sh_name
    mov w3, #11    // mov ecx, DEF_SH_NAME_LEN
webgpu_create_shader.cp_sh_name:
    cmp w3, #63
    b.ls webgpu_create_shader.sn_ok
    mov w3, #63
webgpu_create_shader.sn_ok:
    str w3, [x21, #56]    // mov [r12 + WSH_NAME_LEN], ecx
    str x3, [x28, #-8]!
    add x0, x21, #64    // lea rdi, [r12 + WSH_NAME]
    mov w2, w3
    call mem_copy
    ldr x3, [x28], #8
    add x16, x21, x3    // mov byte [r12 + WSH_NAME + rcx], 0
    strb wzr, [x16, #64]

// Free temporary CompileCtx
    mov x0, x19
    mov w1, #0x10000    // mov rsi, WGPU_CTX_BYTES
    call mem_free_pages

    ldr w8, [x28, #32]    // return shader_id
    b webgpu_create_shader.ret_out

webgpu_create_shader.fail_free_all:
    mov x0, x24
    mov w1, #4096    // mov rsi, WGPU_CONST_BYTES
    call mem_free_pages
webgpu_create_shader.fail_free_code:
    mov x0, x23
    mov w1, #0x10000    // mov rsi, WGPU_JIT_BYTES
    call sys_munmap
webgpu_create_shader.fail_free_ctx:
    mov x0, x19
    mov w1, #0x10000    // mov rsi, WGPU_CTX_BYTES
    call mem_free_pages
webgpu_create_shader.err_early:
    mov w8, #-1
webgpu_create_shader.ret_out:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
