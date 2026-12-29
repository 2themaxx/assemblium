// macros.inc - x86 stack-machine idioms on AArch64. See arm64/README.md.
.ifndef MACROS_INC
.set MACROS_INC, 1
.arch armv8-a+crypto

// The return address goes on the x28 stack, where the callee (and every
// [rsp + n] offset that was translated) expects it. bl sets x30 to the same
// value, so the CPU's return predictor still works.
.macro call target
    adr x30, .+12
    str x30, [x28, #-8]!
    bl \target
.endm
.macro callr reg
    adr x30, .+12
    str x30, [x28, #-8]!
    blr \reg
.endm
.macro return
    ldr x30, [x28], #8
    ret
.endm
// number in x8, arguments in x0 x1 x2 x9 x4 x5, result in x8, x0 is kept
.macro syscall
    mov x11, x0
    mov x3, x9
    svc #0
    mov x8, x0
    mov x0, x11
.endm
.endif
