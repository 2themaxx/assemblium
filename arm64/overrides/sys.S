//@ override sys_poll
// arm64 has no poll: ppoll(fds, nfds, timespec or NULL, NULL sigmask)
sys_poll:
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
1:  ldxr x14, [x16]
    add x14, x14, #1
    stxr w13, x14, [x16]
    cbnz w13, 1b
    mov x12, x0
    mov x13, x2
    sub sp, sp, #16
    mov x2, #0
    tbnz w13, #31, 2f               // negative timeout waits for ever
    mov w14, #1000
    udiv w15, w13, w14
    msub w14, w15, w14, w13
    mov w16, #0x4240
    movk w16, #0xf, lsl #16         // 1000000
    mul w14, w14, w16
    stp x15, x14, [sp]
    mov x2, sp
2:  mov x3, #0
    mov x14, x4
    mov x4, #0
    mov x8, #73
    svc #0
    add sp, sp, #16
    mov x8, x0
    mov x0, x12
    mov x2, x13
    mov x4, x14
    return

//@ override sys_stat
// arm64 has no stat: newfstatat(AT_FDCWD, path, buf, 0). st_size is at 48 on both.
sys_stat:
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
1:  ldxr x14, [x16]
    add x14, x14, #1
    stxr w13, x14, [x16]
    cbnz w13, 1b
__stat:
    mov x12, x0
    mov x13, x1
    mov x14, x2
    mov x2, x1
    mov x1, x0
    mov x0, #-100
    mov x3, #0
    mov x8, #79
    svc #0
    mov x8, x0
    mov x0, x12
    mov x1, x13
    mov x2, x14
    return

//@ override sys_fork
// arm64 has no fork: clone(SIGCHLD, 0, 0, 0, 0)
sys_fork:
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
1:  ldxr x14, [x16]
    add x14, x14, #1
    stxr w13, x14, [x16]
    cbnz w13, 1b
    stp x0, x1, [sp, #-32]!
    stp x2, x4, [sp, #16]
    mov x0, #17
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x8, #220
    svc #0
    mov x8, x0
    ldp x2, x4, [sp, #16]
    ldp x0, x1, [sp], #32
    return

//@ override sys_mprotect
// Data and instruction caches are separate on arm64: when a JIT page turns
// executable, clean the D-cache and drop stale I-cache lines first.
sys_mprotect:
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
1:  ldxr x14, [x16]
    add x14, x14, #1
    stxr w13, x14, [x16]
    cbnz w13, 1b
    tbz w2, #2, 4f                  // PROT_EXEC
    mrs x11, ctr_el0
    ubfx w12, w11, #16, #4
    mov w13, #4
    lsl w12, w13, w12               // D-cache line size
    and w11, w11, #15
    lsl w11, w13, w11               // I-cache line size
    add x15, x0, x1
    mov x14, x0
2:  dc cvau, x14
    add x14, x14, x12
    cmp x14, x15
    b.lo 2b
    dsb ish
    mov x14, x0
3:  ic ivau, x14
    add x14, x14, x11
    cmp x14, x15
    b.lo 3b
    dsb ish
    isb
4:  mov x8, #226
    syscall
    return

//@ override sys_get_self_size
sys_get_self_size:
    sub x28, x28, #152
    adrp x0, proc_exe_path
    add x0, x0, :lo12:proc_exe_path
    mov x1, x28
    call __stat
    tbnz x8, #63, 1f
    ldr x8, [x28, #48]
    add x28, x28, #152
    return
1:  mov x8, #0
    add x28, x28, #152
    return
