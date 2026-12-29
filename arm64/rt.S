// rt.S - AArch64 runtime helpers behind the translated x86-64 sources.
//
// Contract: a helper may change x11-x17, x30 and v16-v31 (v20-v27 hold x87 stack
// values, so the maths helpers leave those alone) plus its documented results.
// None of them touches NZCV unless noted, and none uses the x28 stack.

.include "macros.inc"

.section .bss, "aw", %nobits
.balign 16
.global __hwcap, __rt_stack_top
__hwcap:        .skip 16
                .skip 16384
__rt_stack_top:

.section .text, "ax", %progbits

// ---------------------------------------------------------------- startup
// First call in _start, with SP as the kernel left it (argc, argv, envp, auxv).
.global __rt_start
__rt_start:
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
    ret

// ---------------------------------------------------------------- threads
// x28 = top of a fresh 64 KB worker stack. The lowest 4 KB belong to SP.
.global rt_thread_start
rt_thread_start:
    sub x11, x28, #15, lsl #12
    and sp, x11, #0xfffffffffffffff0
    return

// ---------------------------------------------------------------- string ops
// rep movsb / stosb / stosd: x0 = rdi, x1 = rsi, x3 = rcx, x8 = rax
.global __rep_movsb, __rep_movsb_down, __rep_stosb, __rep_stosd
__rep_movsb:
    cbz x3, 9f
    // Overlapping forward copies must replicate bytes one at a time, like x86
    sub x11, x0, x1
    lsr x12, x11, #4
    cbz x12, 3f
1:  lsr x12, x3, #4
    cbz x12, 3f
2:  ldr q16, [x1], #16
    str q16, [x0], #16
    sub x12, x12, #1
    cbnz x12, 2b
    and x3, x3, #15
    cbz x3, 9f
3:  ldrb w11, [x1], #1
    strb w11, [x0], #1
    sub x3, x3, #1
    cbnz x3, 3b
9:  ret
__rep_movsb_down:
    cbz x3, 9f
1:  ldrb w11, [x1], #-1
    strb w11, [x0], #-1
    sub x3, x3, #1
    cbnz x3, 1b
9:  ret
__rep_stosb:
    cbz x3, 9f
    dup v16.16b, w8
    lsr x12, x3, #4
    cbz x12, 2f
1:  str q16, [x0], #16
    sub x12, x12, #1
    cbnz x12, 1b
    and x3, x3, #15
    cbz x3, 9f
2:  strb w8, [x0], #1
    sub x3, x3, #1
    cbnz x3, 2b
9:  ret
__rep_stosd:
    cbz x3, 9f
    dup v16.4s, w8
    lsr x12, x3, #2
    cbz x12, 2f
1:  str q16, [x0], #16
    sub x12, x12, #1
    cbnz x12, 1b
    and x3, x3, #3
    cbz x3, 9f
2:  str w8, [x0], #4
    sub x3, x3, #1
    cbnz x3, 2b
9:  ret

// ---------------------------------------------------------------- 128 / 64 divide
// x2:x8 / x15 -> x8 = quotient, x2 = remainder (Knuth D with 32-bit digits).
// A zero divisor or a quotient over 64 bits traps, as on x86.
// Changes NZCV.
.global __udiv128
__udiv128:
    cmp x2, x15
    b.hs 9f
    stp x0, x1, [sp, #-48]!
    stp x3, x4, [sp, #16]
    str x5, [sp, #32]
    clz x14, x15                    // normalise
    lsl x15, x15, x14
    neg x11, x14
    lsr x12, x8, x11
    cmp x14, #0
    csel x12, x12, xzr, ne
    lsl x2, x2, x14
    orr x2, x2, x12                 // un32
    lsl x8, x8, x14                 // un10
    lsr x16, x15, #32               // vn1
    mov w17, w15                    // vn0
    lsr x0, x8, #32                 // un1
    mov w1, w8                      // un0
    udiv x3, x2, x16                // q1
    msub x4, x3, x16, x2            // rhat
1:  lsr x5, x3, #32
    cbnz x5, 2f
    mul x11, x3, x17
    orr x12, x0, x4, lsl #32
    cmp x11, x12
    b.ls 3f
2:  sub x3, x3, #1
    add x4, x4, x16
    lsr x5, x4, #32
    cbz x5, 1b
3:  orr x12, x0, x2, lsl #32
    msub x2, x3, x15, x12           // un21
    udiv x13, x2, x16               // q0
    msub x4, x13, x16, x2
4:  lsr x5, x13, #32
    cbnz x5, 5f
    mul x11, x13, x17
    orr x12, x1, x4, lsl #32
    cmp x11, x12
    b.ls 6f
5:  sub x13, x13, #1
    add x4, x4, x16
    lsr x5, x4, #32
    cbz x5, 4b
6:  orr x12, x1, x2, lsl #32
    msub x2, x13, x15, x12
    lsr x2, x2, x14                 // remainder
    add x8, x13, x3, lsl #32
    ldr x5, [sp, #32]
    ldp x3, x4, [sp, #16]
    ldp x0, x1, [sp], #48
    ret
9:  udf #1

// ---------------------------------------------------------------- cpuid
// Reports the features the arm64 build really has, in x86 terms:
// leaf 1 ECX bit 25/1 = AES + PMULL, EDX bit 26 = SIMD.
.global __cpuid
__cpuid:
    mov w12, w8
    mov w19, #0
    mov w3, #0
    mov w2, #0
    mov w8, #7
    cbz w12, 9f
    sub w12, w12, #1
    cbnz w12, 9f
    mov w2, #0x04000000
    adrp x11, __hwcap
    ldr x11, [x11, :lo12:__hwcap]
    tbz w11, #3, 9f                 // HWCAP_AES
    tbz w11, #4, 9f                 // HWCAP_PMULL
    mov w3, #0x02000000
    orr w3, w3, #2
9:  ret

// ---------------------------------------------------------------- maths
.macro ldc reg, sym
    adrp x11, \sym
    ldr \reg, [x11, :lo12:\sym]
.endm

// Exact reduction for large angles (Payne and Hanek). x = m * 2^e with a 53-bit m; bits of
// 2/pi above weight 2^(2-e) only add whole turns. Multiply m by the next 192 bits, modulo
// 2^192: the top two bits are the quadrant and the rest is the fraction of a quarter turn.
.Lbig_angle:
    fmov x11, d16
    ubfx x13, x11, #52, #11
    sub x13, x13, #2047
    cbz x13, .Lsmall_angle          // NaN and infinity
    stp x0, x1, [sp, #-64]!
    stp x2, x3, [sp, #16]
    stp x4, x5, [sp, #32]
    mrs x5, nzcv
    asr x4, x11, #63
    stp x5, x4, [sp, #48]
    add x13, x13, #2047 - 1075 - 2 + 64 // e - 2, plus 64 for the zero word before the table
    and x12, x11, #0xfffffffffffff
    orr x12, x12, #0x10000000000000 // m
    adrp x14, two_over_pi
    add x14, x14, :lo12:two_over_pi
    lsr x15, x13, #6
    add x14, x14, x15, lsl #3
    and x13, x13, #63
    ldp x0, x1, [x14]
    ldp x2, x3, [x14, #16]
    lsl x0, x0, x13                 // shift the four words left by x13 bits
    lsr x16, x1, #1
    mvn x17, x13
    lsr x16, x16, x17
    orr x0, x0, x16
    lsl x1, x1, x13
    lsr x16, x2, #1
    lsr x16, x16, x17
    orr x1, x1, x16
    lsl x2, x2, x13
    lsr x16, x3, #1
    lsr x16, x16, x17
    orr x2, x2, x16
    umulh x4, x12, x2
    mul x3, x12, x1
    umulh x5, x12, x1
    mul x0, x12, x0
    adds x3, x3, x4
    adc x0, x0, x5                  // x0:x3 = top 128 bits
    lsr x12, x0, #62
    extr x0, x0, x3, #62
    lsl x3, x3, #2
    add x12, x12, x0, lsr #63       // round to the nearest quarter turn
    asr x4, x0, #63                 // sign of what is left, then its size
    eor x0, x0, x4
    eor x3, x3, x4
    subs x3, x3, x4
    sbc x0, x0, x4
    cbnz x0, 1f
    mov x0, x3                      // 64 leading zeros
    mov x3, #0
    mov x15, #64
    b 2f
1:  mov x15, #0
2:  clz x16, x0
    add x15, x15, x16
    lsl x0, x0, x16
    lsr x17, x3, #1
    mvn x16, x16
    lsr x17, x17, x16
    orr x0, x0, x17
    ucvtf d16, x0
    mov x16, #1023 - 64
    sub x16, x16, x15
    lsl x16, x16, #52
    fmov d18, x16
    fmul d16, d16, d18
    ldc d18, c_pio2
    fmul d16, d16, d18
    fmov x14, d16
    eor x14, x14, x4, lsl #63
    ldr x16, [sp, #56]              // x negative: negate both
    eor x14, x14, x16, lsl #63
    eor x12, x12, x16
    sub x12, x12, x16
    ldr x5, [sp, #48]
    msr nzcv, x5
    ldp x4, x5, [sp, #32]
    ldp x2, x3, [sp, #16]
    ldp x0, x1, [sp], #64
    fmov d16, x14
    b .Lreduced

// d16 = angle -> d16 = sin, d17 = cos. NaN and infinity give NaN.
.global __sincos
__sincos:
    fmov x12, d16
    ubfx x12, x12, #52, #11
    sub x12, x12, #1023 + 19
    tbz x12, #63, .Lbig_angle       // |x| >= 2^19: the three-part pi/2 is too short
.Lsmall_angle:
    ldc d18, c_2opi
    fmul d18, d16, d18
    frintn d18, d18                 // n = round(x * 2/pi)
    fcvtzs x12, d18
    ldc d19, c_pio2_1
    fmsub d16, d18, d19, d16        // r = x - n*pi/2 in three parts
    ldc d19, c_pio2_2
    fmsub d16, d18, d19, d16
    ldc d19, c_pio2_3
    fmsub d16, d18, d19, d16
.Lreduced:                          // d16 = r, x12 = n (only its low two bits matter)
    fmul d28, d16, d16              // z = r*r
    adrp x11, c_sin
    add x11, x11, :lo12:c_sin
    ldp d29, d30, [x11]
    fmadd d29, d28, d29, d30
    .irp o, 16, 24, 32, 40
    ldr d30, [x11, #\o]
    fmadd d29, d28, d29, d30
    .endr
    fmul d30, d28, d16
    fmadd d18, d30, d29, d16        // sin r
    adrp x11, c_cos
    add x11, x11, :lo12:c_cos
    ldp d29, d30, [x11]
    fmadd d29, d28, d29, d30
    .irp o, 16, 24, 32, 40
    ldr d30, [x11, #\o]
    fmadd d29, d28, d29, d30
    .endr
    fmul d29, d29, d28
    fmul d29, d29, d28              // z^2 * poly
    fmov d30, #0.5
    fmul d30, d30, d28              // hz
    fmov d31, #1.0
    fsub d17, d31, d30              // w = 1 - hz
    fsub d31, d31, d17
    fsub d31, d31, d30
    fadd d31, d31, d29
    fadd d17, d17, d31              // cos r
    tbnz w12, #0, 1f
    fmov d16, d18
    b 2f
1:  fmov d16, d17
    fneg d17, d18
2:  tbz w12, #1, 3f
    fneg d16, d16
    fneg d17, d17
3:  ret

// atan2(d16 = y, d17 = x) -> d16. Changes NZCV.
.global __atan2
__atan2:
    fmov x13, d16
    fmov x14, d17                   // signs
    fabs d16, d16
    fabs d17, d17
    fcmp d16, d17
    b.vs 8f
    cset w12, gt                    // |y| > |x|: use pi/2 - atan(x/y)
    fmaxnm d18, d16, d17
    fminnm d19, d16, d17
    fcmp d18, #0.0
    b.eq 4f
    fcmp d18, d19
    b.eq 5f                         // also inf/inf
    fdiv d18, d19, d18              // t in [0,1)
    b 6f
4:  fmov d18, xzr
    b 6f
5:  fmov d18, #1.0
6:  // reduce: t > 7/16 -> atan(1/2) + atan((2t-1)/(2+t)); t > 11/16 -> pi/4 + atan((t-1)/(t+1))
    fmov d31, #1.0
    fmov d30, xzr                   // hi
    fmov d29, xzr                   // lo
    fmov d28, #0.4375
    fcmp d18, d28
    b.lt 7f
    fmov d28, #0.6875
    fcmp d18, d28
    b.ge 61f
    fmov d28, #2.0
    fnmsub d19, d18, d28, d31       // 2t - 1
    fadd d28, d28, d18
    fdiv d18, d19, d28
    ldc d30, c_atan_half_hi
    ldc d29, c_atan_half_lo
    b 7f
61: fsub d19, d18, d31
    fadd d28, d18, d31
    fdiv d18, d19, d28
    ldc d30, c_pio4_hi
    ldc d29, c_pio4_lo
7:  fmul d28, d18, d18
    adrp x11, c_atan
    add x11, x11, :lo12:c_atan
    ldp d19, d31, [x11]
    fmadd d19, d28, d19, d31
    .irp o, 16, 24, 32, 40, 48, 56, 64, 72, 80
    ldr d31, [x11, #\o]
    fmadd d19, d28, d19, d31
    .endr
    fmul d19, d19, d28
    fmul d19, d19, d18              // t * z * poly
    fsub d19, d19, d29
    fsub d19, d19, d18
    fsub d18, d30, d19              // hi - ((t*s - lo) - t)
    cbz w12, 71f
    ldc d30, c_pio2_hi
    ldc d29, c_pio2_lo
    fsub d18, d18, d29
    fsub d18, d30, d18
71: tbz x14, #63, 72f               // x < 0: pi - a
    ldc d30, c_pi_hi
    ldc d29, c_pi_lo
    fsub d18, d18, d29
    fsub d18, d30, d18
72: fmov x11, d18
    and x13, x13, #0x8000000000000000
    orr x11, x11, x13
    fmov d16, x11
    ret
8:  fadd d16, d16, d17              // NaN
    ret

// pow(d16 = x > 0, d17 = y) -> d16 = 2^(y * log2 x), about 1e-15 relative error
.global __pow
__pow:
    fmov x12, d16
    ldr x13, =0x3fe6a09e667f3bcd    // sqrt(1/2)
    sub x14, x12, x13
    asr x14, x14, #52               // exponent
    sub x12, x12, x14, lsl #52
    fmov d18, x12                   // m in [sqrt 1/2, sqrt 2)
    scvtf d19, x14
    fmov d31, #1.0
    fsub d28, d18, d31
    fadd d29, d18, d31
    fdiv d30, d28, d29              // s = (m-1)/(m+1)
    fmul d28, d30, d30              // z
    adrp x11, c_log
    add x11, x11, :lo12:c_log
    ldp d18, d31, [x11]
    fmadd d18, d28, d18, d31
    .irp o, 16, 24, 32, 40, 48, 56
    ldr d31, [x11, #\o]
    fmadd d18, d28, d18, d31
    .endr
    fmul d18, d18, d28
    fmadd d18, d18, d30, d30        // atanh(s)
    ldc d31, c_2oln2
    fmadd d18, d18, d31, d19        // log2 x
    fmul d18, d18, d17              // y * log2 x
    fmov d31, #31.0
    fadd d31, d31, d31
    fmov x13, d31
    frintn d19, d18
    fsub d28, d18, d19              // f in [-1/2, 1/2]
    ldc d31, c_ln2
    fmul d28, d28, d31
    adrp x11, c_exp
    add x11, x11, :lo12:c_exp
    ldp d18, d31, [x11]
    fmadd d18, d28, d18, d31
    .irp o, 16, 24, 32, 40, 48, 56, 64, 72, 80, 88
    ldr d31, [x11, #\o]
    fmadd d18, d28, d18, d31
    .endr
    fcvtzs x12, d19                 // scale by 2^n, clamped to the normal range
    mov x13, #1023
    cmp x12, x13
    csel x12, x12, x13, lt
    mov x13, #-1022
    cmp x12, x13
    csel x12, x12, x13, gt
    add x12, x12, #1023
    lsl x12, x12, #52
    fmov d19, x12
    fmul d16, d18, d19
    ret
.ltorg

.section .rodata, "a", %progbits
.balign 8
c_2opi:         .double 0.63661977236758134308
.balign 8
two_over_pi:                        // after one zero word, 1344 bits
    .quad 0
    .quad 0xa2f9836e4e441529, 0xfc2757d1f534ddc0, 0xdb6295993c439041
    .quad 0xfe5163abdebbc561, 0xb7246e3a424dd2e0, 0x06492eea09d1921c
    .quad 0xfe1deb1cb129a73e, 0xe88235f52ebb4484, 0xe99c7026b45f7e41
    .quad 0x3991d639835339f4, 0x9c845f8bbdf9283b, 0x1ff897ffde05980f
    .quad 0xef2f118b5a0a6d1f, 0x6d367ecf27cb09b7, 0x4f463f669e5fea2d
    .quad 0x7527bac7ebe5f17b, 0x3d0739f78a5292ea, 0x6bfb5fb11f8d5d08
    .quad 0x56033046fc7b6bab, 0xf0cfbc209af4361d, 0xa9e391615ee61b08
c_pio2: .double 1.5707963267948966
c_pio2_1:       .xword 0x3ff921fb54442d18   // pi/2 as three doubles
c_pio2_2:       .xword 0x3c91a62633145c07
c_pio2_3:       .xword 0xb91f1976b7ed8fbc
c_sin:          .double 1.58969099521155010221e-10, -2.50507602534068634195e-08, 2.75573137070700676789e-06
                .double -1.98412698298579493134e-04, 8.33333333332248946124e-03, -1.66666666666666324348e-01
c_cos:          .double -1.13596475577881948265e-11, 2.08757232129817482790e-09, -2.75573143513906633035e-07
                .double 2.48015872894767294178e-05, -1.38888888888741095749e-03, 4.16666666666666019037e-02
c_atan:         .double 1.62858201153657823623e-02, -3.65315727442169155270e-02, 4.97687799461593236017e-02
                .double -5.83357013379057348645e-02, 6.66107313738753120669e-02, -7.69187620504482999495e-02
                .double 9.09088713343650656196e-02, -1.11111104054623557880e-01, 1.42857142725034663711e-01
                .double -1.99999999998764832476e-01, 3.33333333333329318027e-01
c_atan_half_hi: .xword 0x3fddac670561bb4f
c_atan_half_lo: .xword 0x3c7a2b7f222f65e2
c_pio4_hi:      .xword 0x3fe921fb54442d18
c_pio4_lo:      .xword 0x3c81a62633145c07
c_pio2_hi:      .xword 0x3ff921fb54442d18
c_pio2_lo:      .xword 0x3c91a62633145c07
c_pi_hi:        .xword 0x400921fb54442d18
c_pi_lo:        .xword 0x3ca1a62633145c07
c_log:          .double 0.058823529411764705, 0.066666666666666667, 0.076923076923076923, 0.090909090909090909
                .double 0.11111111111111111, 0.14285714285714285, 0.2, 0.33333333333333333
c_2oln2:        .double 2.8853900817779268147
c_ln2:          .double 0.69314718055994530942
c_exp:          .double 2.50521083854417188e-08, 2.75573192239858907e-07, 2.75573192239858907e-06, 2.48015873015873016e-05
                .double 1.98412698412698413e-04, 1.38888888888888889e-03, 8.33333333333333333e-03, 4.16666666666666667e-02
                .double 1.66666666666666667e-01, 0.5, 1.0, 1.0
