//@ override _start
// Linux and Android entry: the kernel leaves argc, argv, envp and auxv at SP.
_start:
    mov x28, sp                     // the translated code keeps its stack in x28
    adrp x9, __rt_stack_top         // SP only serves the runtime helpers
    add x9, x9, :lo12:__rt_stack_top
    mov sp, x9
    mov x20, #0
    ldr x0, [x28]                   // argc
    add x1, x28, #8                 // argv
    add x2, x1, x0, lsl #3
    add x2, x2, #8                  // envp
    mov x9, x2
1:  ldr x10, [x9], #8               // skip envp to reach auxv
    cbnz x10, 1b
2:  ldp x10, x11, [x9], #16
    cbz x10, 3f
    cmp x10, #16                    // AT_HWCAP
    b.ne 2b
    adrp x12, __hwcap
    str x11, [x12, :lo12:__hwcap]
3:  and x28, x28, #0xfffffffffffffff0
    b assemblium_main
