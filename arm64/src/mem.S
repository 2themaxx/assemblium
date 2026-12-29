// Translated from src/mem.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/mem.asm - mmap-backed page & bump-arena allocators + memory primitives

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_mem_mmap_count:
    .skip 8
g_mem_mmap_bytes:
    .skip 8

.section .text, "ax", %progbits
.balign 16

.global mem_alloc_pages
.global mem_free_pages
.global g_mem_mmap_count
.global g_mem_mmap_bytes
.global arena_init
.global arena_alloc
.global arena_alloc_unaligned
.global arena_strdup
.global arena_reset
.global arena_free
.global mem_copy
.global mem_zero
.global mem_set
.global mem_cmp

// ----------------------------------------------------------------------------
// mem_alloc_pages(rdi=size) -> rax = ptr (or 0 on failure)
// Rounds size up to 4096-byte page boundary, maps anonymous RW memory.
// ----------------------------------------------------------------------------
mem_alloc_pages:
    cbz x0, mem_alloc_pages.fail
    add x0, x0, #4095
    and x0, x0, #0xfffffffffffff000
    str x0, [x28, #-8]!    // save rounded size
    mov x1, x0    // length
    mov w0, #0    // addr = NULL
    mov w2, #3    // mov edx, PROT_RW
    mov w3, #34    // mov ecx, MAP_PRIV_ANON
    mov x4, #-1    // fd = -1
    mov w5, #0    // offset = 0
    call sys_mmap
    ldr x0, [x28], #8
// Linux mmap returns -4095..-1 on error
    cmn x8, #4096
    b.hs mem_alloc_pages.fail
    mov x12, #1
    adrp x16, g_mem_mmap_count
    add x16, x16, :lo12:g_mem_mmap_count
.Lt1:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt1
    dmb ish
    adrp x16, g_mem_mmap_bytes
    add x16, x16, :lo12:g_mem_mmap_bytes
.Lt2:
    ldaxr x14, [x16]
    add x15, x14, x0
    stlxr w13, x15, [x16]
    cbnz w13, .Lt2
    dmb ish
    return
mem_alloc_pages.fail:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// mem_free_pages(rdi=ptr, rsi=size) -> rax
// ----------------------------------------------------------------------------
mem_free_pages:
    cbz x0, mem_free_pages.done
    cbz x1, mem_free_pages.done
    add x1, x1, #4095
    and x1, x1, #0xfffffffffffff000
    b sys_munmap
mem_free_pages.done:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// arena_init(rdi=arena_ptr, rsi=capacity) -> rax = 0 ok, -1 err
// ----------------------------------------------------------------------------
arena_init:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    add x1, x1, #4095
    and x1, x1, #0xfffffffffffff000
    mov x21, x1
    mov x0, x21
    call mem_alloc_pages
    cbz x8, arena_init.fail
    str x8, [x19]    // mov [rbx + ARENA_BASE], rax
    str xzr, [x19, #8]    // mov qword [rbx + ARENA_USED], 0
    str x21, [x19, #16]    // mov [rbx + ARENA_CAP], r12
    mov w8, #0
    ldp x21, x19, [x28], #16
    return
arena_init.fail:
    str xzr, [x19]    // mov qword [rbx + ARENA_BASE], 0
    str xzr, [x19, #8]    // mov qword [rbx + ARENA_USED], 0
    str xzr, [x19, #16]    // mov qword [rbx + ARENA_CAP], 0
    mov x8, #-1
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// arena_alloc(rdi=arena_ptr, rsi=size) -> rax = 8-byte aligned ptr (or 0)
// ----------------------------------------------------------------------------
arena_alloc:
    ldr x3, [x0, #8]    // mov rcx, [rdi + ARENA_USED]
    add x3, x3, #7
    and x3, x3, #0xfffffffffffffff8    // align offset to 8
    mov x2, x3
    add x2, x2, x1
    ldr x15, [x0, #16]    // cmp rdx, [rdi + ARENA_CAP]
    cmp x2, x15
    b.hi arena_alloc.oom
    str x2, [x0, #8]    // mov [rdi + ARENA_USED], rdx
    ldr x8, [x0]    // mov rax, [rdi + ARENA_BASE]
    add x8, x8, x3
    return
arena_alloc.oom:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// arena_alloc_unaligned(rdi=arena_ptr, rsi=size) -> rax = ptr (or 0)
// ----------------------------------------------------------------------------
arena_alloc_unaligned:
    ldr x3, [x0, #8]    // mov rcx, [rdi + ARENA_USED]
    mov x2, x3
    add x2, x2, x1
    ldr x15, [x0, #16]    // cmp rdx, [rdi + ARENA_CAP]
    cmp x2, x15
    b.hi arena_alloc_unaligned.oom
    str x2, [x0, #8]    // mov [rdi + ARENA_USED], rdx
    ldr x8, [x0]    // mov rax, [rdi + ARENA_BASE]
    add x8, x8, x3
    return
arena_alloc_unaligned.oom:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// arena_strdup(rdi=arena_ptr, rsi=src, rdx=len) -> rax = NUL-terminated copy (or 0)
// ----------------------------------------------------------------------------
arena_strdup:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1    // src
    mov x22, x2    // len
    add x1, x2, #1
    call arena_alloc_unaligned
    cbz x8, arena_strdup.fail
    mov x19, x8
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call mem_copy
    strb wzr, [x19, x22]
    mov x8, x19
arena_strdup.fail:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// arena_reset(rdi=arena_ptr)
// ----------------------------------------------------------------------------
arena_reset:
    str xzr, [x0, #8]    // mov qword [rdi + ARENA_USED], 0
    return

// ----------------------------------------------------------------------------
// arena_free(rdi=arena_ptr)
// ----------------------------------------------------------------------------
arena_free:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x0, [x19]    // mov rdi, [rbx + ARENA_BASE]
    ldr x1, [x19, #16]    // mov rsi, [rbx + ARENA_CAP]
    call mem_free_pages
    str xzr, [x19]    // mov qword [rbx + ARENA_BASE], 0
    str xzr, [x19, #8]    // mov qword [rbx + ARENA_USED], 0
    str xzr, [x19, #16]    // mov qword [rbx + ARENA_CAP], 0
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// mem_copy(rdi=dst, rsi=src, rdx=len) -> rax = dst
// ----------------------------------------------------------------------------
mem_copy:
    mov x8, x0
    mov x3, x2
    bl __rep_movsb
    return

// ----------------------------------------------------------------------------
// mem_zero(rdi=dst, rsi=len) -> rax = dst
// ----------------------------------------------------------------------------
mem_zero:
    mov x8, x0
    mov x3, x1
    mov w2, #0
    mov x12, x8    // al = 0, rdx = original dst
    mov x8, x2
    mov x2, x12
    bl __rep_stosb
    mov x8, x2
    return

// ----------------------------------------------------------------------------
// mem_set(rdi=dst, rsi=byte_val, rdx=len) -> rax = dst
// ----------------------------------------------------------------------------
mem_set:
    mov x4, x0
    mov w8, w1
    mov x3, x2
    bl __rep_stosb
    mov x8, x4
    return

// ----------------------------------------------------------------------------
// mem_cmp(rdi=a, rsi=b, rdx=len) -> rax = 0 if equal, <0 or >0
// ----------------------------------------------------------------------------
mem_cmp:
    mov w8, #0
    cbz x2, mem_cmp.done
mem_cmp.loop:
    ldrb w3, [x0]
    ldrb w4, [x1]
    cmp w3, w4
    b.ne mem_cmp.diff
    add x0, x0, #1
    add x1, x1, #1
    subs x2, x2, #1
    b.ne mem_cmp.loop
    return
mem_cmp.diff:
    sub w3, w3, w4
    sxtw x8, w3
mem_cmp.done:
    return
