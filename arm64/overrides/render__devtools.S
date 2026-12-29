//@ override disasm_x64_one
// arm64 build: decodes the instructions that the three JITs emit (x0 = code base,
// x1 = offset, x2 = length, x3 = text buffer) -> x8 = 4, or 0 past the end.
// Branch targets are printed as offsets in the function. Anything else is ".inst".
disasm_x64_one:
    strb wzr, [x3]
    mov x8, #0
    sub x11, x2, x1
    cmp x11, #4
    b.lo 9f
    ldr w4, [x0, x1]                // w4 = instruction
    mov x5, x1                      // x5 = its offset
    adrp x9, .Ldis_tab
    add x9, x9, :lo12:.Ldis_tab
1:  ldp w10, w11, [x9]              // mask, value (the last row matches everything)
    and w10, w4, w10
    cmp w10, w11
    b.eq 2f
    add x9, x9, #12
    b 1b
2:  ldrsw x10, [x9, #8]
    add x9, x9, x10                 // x9 = format
.Ldis_next:
    ldrb w10, [x9], #1
    cmp w10, #'%'
    b.eq 3f
    strb w10, [x3], #1
    cbnz w10, .Ldis_next
    mov x8, #4
9:  return
3:  ldrb w10, [x9], #1
    adr x11, .Ldis_ops
4:  ldr w12, [x11], #4              // letter in the low byte, handler offset above
    and w13, w12, #0xff
    cmp w13, w10
    b.ne 4b
    asr w12, w12, #8
    adr x13, .Ldis_ops
    add x13, x13, w12, sxtw
    br x13

.Ldis_field:                        // register fields
.Ldis_d: and w12, w4, #31
    b .Ldis_gz
.Ldis_n: ubfx w12, w4, #5, #5
    b .Ldis_gz
.Ldis_m: ubfx w12, w4, #16, #5
    b .Ldis_gz
.Ldis_a: ubfx w12, w4, #10, #5
.Ldis_gz: lsr w13, w4, #31           // sized by bit 31, 31 = zero register
.Ldis_g0: mov w14, #'w'
    mov w15, #'x'
    cmp w13, #0
    csel w14, w14, w15, eq
    strb w14, [x3], #1
    cmp w12, #31
    b.ne .Ldis_dec
    mov w14, #('z' | 'r' << 8)
    strh w14, [x3], #2
    b .Ldis_next
.Ldis_w: and w12, w4, #31
    mov w13, #0
    b .Ldis_g0
.Ldis_t: and w12, w4, #31
    mov w13, #1
    b .Ldis_g0
.Ldis_u: ubfx w12, w4, #10, #5
    mov w13, #1
    b .Ldis_g0
.Ldis_M: ubfx w12, w4, #16, #5
    mov w13, #1
    b .Ldis_g0
.Ldis_R: ubfx w12, w4, #5, #5
    mov w13, #1
    b .Ldis_g0
.Ldis_D: and w12, w4, #31
    lsr w13, w4, #31
    b .Ldis_sp
.Ldis_N: ubfx w12, w4, #5, #5
    lsr w13, w4, #31
    b .Ldis_sp
.Ldis_b: ubfx w12, w4, #5, #5
    mov w13, #1
.Ldis_sp:                           // 31 = stack pointer
    cmp w12, #31
    b.ne .Ldis_g0
    cbnz w13, 5f
    mov w14, #'w'
    strb w14, [x3], #1
5:  mov w14, #('s' | 'p' << 8)
    strh w14, [x3], #2
    b .Ldis_next
.Ldis_f: and w12, w4, #31
    b 6f
.Ldis_g: ubfx w12, w4, #5, #5
    b 6f
.Ldis_h: ubfx w12, w4, #16, #5
6:  mov w14, #'s'                   // FP register sized by bit 22
    mov w15, #'d'
    tst w4, #0x400000
    csel w14, w14, w15, eq
    strb w14, [x3], #1
    b .Ldis_dec
.Ldis_r: and w12, w4, #31
    b .Ldis_dec
.Ldis_s: ubfx w12, w4, #5, #5
    b .Ldis_dec
.Ldis_z: ubfx w12, w4, #16, #5
    b .Ldis_dec
.Ldis_H: ubfx w12, w4, #16, #5
    b .Ldis_dec
.Ldis_l: sbfx x12, x4, #12, #9
    b .Ldis_dec
.Ldis_P: sbfx x12, x4, #15, #7
    lsl x12, x12, #3
.Ldis_dec:                          // signed decimal x12
    sxtw x12, w12
    tbz x12, #63, 7f
    neg x12, x12
    mov w14, #'-'
    strb w14, [x3], #1
7:  mov x13, #1                     // divisor
    mov x15, #10
8:  mul x14, x13, x15
    cmp x14, x12
    csel x13, x14, x13, ls
    b.ls 8b
10: udiv x14, x12, x13
    msub x12, x14, x13, x12
    add w14, w14, #'0'
    strb w14, [x3], #1
    udiv x13, x13, x15
    cbnz x13, 10b
    b .Ldis_next

.Ldis_0: mov w13, #0
    b 11f
.Ldis_1: mov w13, #1
    b 11f
.Ldis_2: mov w13, #2
    b 11f
.Ldis_3: mov w13, #3
    b 11f
.Ldis_4: mov w13, #4
11: ubfx w12, w4, #10, #12          // scaled offset, left out when 0
    cbz w12, .Ldis_next
    lsl w12, w12, w13
    mov w14, #(',' | ' ' << 8)
    strh w14, [x3], #2
    mov w14, #'#'
    strb w14, [x3], #1
    b .Ldis_dec

.Ldis_j: sbfx x12, x4, #0, #26
    b 12f
.Ldis_c: sbfx x12, x4, #5, #19
12: add x12, x5, x12, lsl #2
    b .Ldis_0x
.Ldis_A: sbfx x12, x4, #5, #19
    ubfx x13, x4, #29, #2
    add x12, x13, x12, lsl #2
    add x12, x5, x12
    b .Ldis_0x
.Ldis_x: mov w12, w4
.Ldis_0x: mov w14, #('0' | 'x' << 8)
    strh w14, [x3], #2
.Ldis_hex:                          // x12, no leading zeros
    clz x13, x12
    lsr x13, x13, #2
    mov x14, #15
    subs x13, x14, x13
    csel x13, xzr, x13, lo          // number of the first nibble
13: lsl x14, x13, #2
    lsr x14, x12, x14
    and w14, w14, #15
    cmp w14, #10
    mov w15, #('a' - 10)
    mov w16, #'0'
    csel w15, w16, w15, lo
    add w14, w14, w15
    strb w14, [x3], #1
    subs x13, x13, #1
    b.hs 13b
    b .Ldis_next
.Ldis_E: ubfx w12, w4, #16, #5
    b .Ldis_hex
.Ldis_F: and w12, w4, #15
    b .Ldis_hex
.Ldis_i: ubfx w12, w4, #10, #12     // add/sub immediate, lsl #12 folded in
    tbz w4, #22, 14f
    lsl w12, w12, #12
14: mov w14, #'#'
    strb w14, [x3], #1
    b .Ldis_0x
.Ldis_I: ubfx x12, x4, #5, #16      // movz/movk: value shifted into place
    ubfx w13, w4, #21, #2
    lsl w13, w13, #4
    lsl x12, x12, x13
    b 14b
.Ldis_k:                            // logical immediate
    ubfx w13, w4, #10, #6           // imms
    ubfx w14, w4, #16, #6           // immr
    mvn w12, w13
    and w12, w12, #63
    ubfx w15, w4, #22, #1
    orr w12, w12, w15, lsl #6
    clz w12, w12
    mov w15, #31
    sub w12, w15, w12               // log2(element size)
    mov w15, #1
    lsl w15, w15, w12               // element size
    sub w16, w15, #1
    and w13, w13, w16
    and w14, w14, w16
    add w13, w13, #1                // run of ones
    mov x16, #1
    lsl x12, x16, x13
    sub x12, x12, #1
    sub w13, w15, w14               // rotate right by immr inside the element
    lsr x16, x12, x14
    lsl x12, x12, x13
    orr x12, x12, x16
    cmp w15, #64
    b.eq 14b
    mov x16, #1
    lsl x16, x16, x15
    sub x16, x16, #1
    and x12, x12, x16
15: cmp w15, #32                    // replicate up to 32 bits, then 64
    b.hs 16f
    lsl x16, x12, x15
    orr x12, x12, x16
    lsl w15, w15, #1
    b 15b
16: tbz w4, #31, 14b
    orr x12, x12, x12, lsl #32
    b 14b
.Ldis_B: and w12, w4, #15
    b 17f
.Ldis_C: ubfx w12, w4, #12, #4
17: adr x13, .Ldis_cc
    ldrh w14, [x13, x12, lsl #1]
    strh w14, [x3], #2
    b .Ldis_next
.Ldis_cc: .ascii "eqnecsccmiplvsvchilsgeltgtlealnv"
.balign 4
.Ldis_ops:
    .word (.Ldis_R - .Ldis_ops) << 8 | 'R'
    .word (.Ldis_d - .Ldis_ops) << 8 | 'd'
    .word (.Ldis_n - .Ldis_ops) << 8 | 'n'
    .word (.Ldis_m - .Ldis_ops) << 8 | 'm'
    .word (.Ldis_a - .Ldis_ops) << 8 | 'a'
    .word (.Ldis_w - .Ldis_ops) << 8 | 'w'
    .word (.Ldis_t - .Ldis_ops) << 8 | 't'
    .word (.Ldis_u - .Ldis_ops) << 8 | 'u'
    .word (.Ldis_M - .Ldis_ops) << 8 | 'M'
    .word (.Ldis_D - .Ldis_ops) << 8 | 'D'
    .word (.Ldis_N - .Ldis_ops) << 8 | 'N'
    .word (.Ldis_b - .Ldis_ops) << 8 | 'b'
    .word (.Ldis_f - .Ldis_ops) << 8 | 'f'
    .word (.Ldis_g - .Ldis_ops) << 8 | 'g'
    .word (.Ldis_h - .Ldis_ops) << 8 | 'h'
    .word (.Ldis_r - .Ldis_ops) << 8 | 'r'
    .word (.Ldis_s - .Ldis_ops) << 8 | 's'
    .word (.Ldis_z - .Ldis_ops) << 8 | 'z'
    .word (.Ldis_H - .Ldis_ops) << 8 | 'H'
    .word (.Ldis_l - .Ldis_ops) << 8 | 'l'
    .word (.Ldis_P - .Ldis_ops) << 8 | 'P'
    .word (.Ldis_0 - .Ldis_ops) << 8 | '0'
    .word (.Ldis_1 - .Ldis_ops) << 8 | '1'
    .word (.Ldis_2 - .Ldis_ops) << 8 | '2'
    .word (.Ldis_3 - .Ldis_ops) << 8 | '3'
    .word (.Ldis_4 - .Ldis_ops) << 8 | '4'
    .word (.Ldis_j - .Ldis_ops) << 8 | 'j'
    .word (.Ldis_c - .Ldis_ops) << 8 | 'c'
    .word (.Ldis_A - .Ldis_ops) << 8 | 'A'
    .word (.Ldis_x - .Ldis_ops) << 8 | 'x'
    .word (.Ldis_E - .Ldis_ops) << 8 | 'E'
    .word (.Ldis_F - .Ldis_ops) << 8 | 'F'
    .word (.Ldis_i - .Ldis_ops) << 8 | 'i'
    .word (.Ldis_I - .Ldis_ops) << 8 | 'I'
    .word (.Ldis_k - .Ldis_ops) << 8 | 'k'
    .word (.Ldis_B - .Ldis_ops) << 8 | 'B'
    .word (.Ldis_C - .Ldis_ops) << 8 | 'C'
.pushsection .rodata
.balign 4
.Ldis_tab:
    .word 0xfc000000, 0x14000000, .Ldis_f0 - .Ldis_tab - 0
    .word 0xfc000000, 0x94000000, .Ldis_f1 - .Ldis_tab - 12
    .word 0x7f000000, 0x34000000, .Ldis_f2 - .Ldis_tab - 24
    .word 0x7f000000, 0x35000000, .Ldis_f3 - .Ldis_tab - 36
    .word 0xff000010, 0x54000000, .Ldis_f4 - .Ldis_tab - 48
    .word 0xffffffff, 0xd65f03c0, .Ldis_f5 - .Ldis_tab - 60
    .word 0xfffffc1f, 0xd61f0000, .Ldis_f6 - .Ldis_tab - 72
    .word 0xfffffc1f, 0xd63f0000, .Ldis_f7 - .Ldis_tab - 84
    .word 0xffffffff, 0xd503201f, .Ldis_f8 - .Ldis_tab - 96
    .word 0x7f800000, 0x52800000, .Ldis_f9 - .Ldis_tab - 108
    .word 0x7f800000, 0x72800000, .Ldis_f10 - .Ldis_tab - 120
    .word 0x7f800000, 0x12800000, .Ldis_f11 - .Ldis_tab - 132
    .word 0x7f800000, 0x11000000, .Ldis_f12 - .Ldis_tab - 144
    .word 0x7f800000, 0x51000000, .Ldis_f13 - .Ldis_tab - 156
    .word 0x7f800000, 0x31000000, .Ldis_f14 - .Ldis_tab - 168
    .word 0x7f800000, 0x71000000, .Ldis_f15 - .Ldis_tab - 180
    .word 0x7fe0fc00, 0x0b000000, .Ldis_f16 - .Ldis_tab - 192
    .word 0x7fe0fc00, 0x4b000000, .Ldis_f17 - .Ldis_tab - 204
    .word 0x7fe0fc00, 0x6b000000, .Ldis_f18 - .Ldis_tab - 216
    .word 0x7fe0fc00, 0x2b000000, .Ldis_f19 - .Ldis_tab - 228
    .word 0x7fe0fc00, 0x0a000000, .Ldis_f20 - .Ldis_tab - 240
    .word 0x7fe0fc00, 0x2a000000, .Ldis_f21 - .Ldis_tab - 252
    .word 0x7fe0fc00, 0x4a000000, .Ldis_f22 - .Ldis_tab - 264
    .word 0x7fe0fc00, 0x6a000000, .Ldis_f23 - .Ldis_tab - 276
    .word 0x7fe0fc00, 0x2a200000, .Ldis_f24 - .Ldis_tab - 288
    .word 0x7f800000, 0x12000000, .Ldis_f25 - .Ldis_tab - 300
    .word 0x7f800000, 0x32000000, .Ldis_f26 - .Ldis_tab - 312
    .word 0x7f800000, 0x52000000, .Ldis_f27 - .Ldis_tab - 324
    .word 0x7fe08000, 0x1b000000, .Ldis_f28 - .Ldis_tab - 336
    .word 0x7fe08000, 0x1b008000, .Ldis_f29 - .Ldis_tab - 348
    .word 0x7fe0fc00, 0x1ac00c00, .Ldis_f30 - .Ldis_tab - 360
    .word 0x7fe0fc00, 0x1ac00800, .Ldis_f31 - .Ldis_tab - 372
    .word 0x7fe0fc00, 0x1ac02000, .Ldis_f32 - .Ldis_tab - 384
    .word 0x7fe0fc00, 0x1ac02400, .Ldis_f33 - .Ldis_tab - 396
    .word 0x7fe0fc00, 0x1ac02800, .Ldis_f34 - .Ldis_tab - 408
    .word 0x7fe0fc00, 0x1ac02c00, .Ldis_f35 - .Ldis_tab - 420
    .word 0x7fe00c00, 0x1a800000, .Ldis_f36 - .Ldis_tab - 432
    .word 0x7fe00c00, 0x1a800400, .Ldis_f37 - .Ldis_tab - 444
    .word 0x7fe00c10, 0x3a400800, .Ldis_f38 - .Ldis_tab - 456
    .word 0xffc00000, 0xf9400000, .Ldis_f39 - .Ldis_tab - 468
    .word 0xffc00000, 0xf9000000, .Ldis_f40 - .Ldis_tab - 480
    .word 0xffc00000, 0xb9400000, .Ldis_f41 - .Ldis_tab - 492
    .word 0xffc00000, 0xb9000000, .Ldis_f42 - .Ldis_tab - 504
    .word 0xffc00000, 0xb9800000, .Ldis_f43 - .Ldis_tab - 516
    .word 0xffc00000, 0x39400000, .Ldis_f44 - .Ldis_tab - 528
    .word 0xffc00000, 0x39c00000, .Ldis_f45 - .Ldis_tab - 540
    .word 0xffc00000, 0x39800000, .Ldis_f46 - .Ldis_tab - 552
    .word 0xffc00000, 0x79c00000, .Ldis_f47 - .Ldis_tab - 564
    .word 0xffc00000, 0x79800000, .Ldis_f48 - .Ldis_tab - 576
    .word 0xffc00000, 0xbd400000, .Ldis_f49 - .Ldis_tab - 588
    .word 0xffc00000, 0xbd000000, .Ldis_f50 - .Ldis_tab - 600
    .word 0xffc00000, 0xfd400000, .Ldis_f51 - .Ldis_tab - 612
    .word 0xffc00000, 0xfd000000, .Ldis_f52 - .Ldis_tab - 624
    .word 0xffc00000, 0x3dc00000, .Ldis_f53 - .Ldis_tab - 636
    .word 0xffc00000, 0x3d800000, .Ldis_f54 - .Ldis_tab - 648
    .word 0xffe00c00, 0xf8400000, .Ldis_f55 - .Ldis_tab - 660
    .word 0xffe00c00, 0xf8000000, .Ldis_f56 - .Ldis_tab - 672
    .word 0xffe00c00, 0xf8000c00, .Ldis_f57 - .Ldis_tab - 684
    .word 0xffe00c00, 0xf8400400, .Ldis_f58 - .Ldis_tab - 696
    .word 0xffc00000, 0xa9800000, .Ldis_f59 - .Ldis_tab - 708
    .word 0xffc00000, 0xa8c00000, .Ldis_f60 - .Ldis_tab - 720
    .word 0xffe0fc00, 0xf8606800, .Ldis_f61 - .Ldis_tab - 732
    .word 0xffe0fc00, 0xb8606800, .Ldis_f62 - .Ldis_tab - 744
    .word 0xffe0fc00, 0x38606800, .Ldis_f63 - .Ldis_tab - 756
    .word 0xffe0fc00, 0x38a06800, .Ldis_f64 - .Ldis_tab - 768
    .word 0xffe0fc00, 0x38e06800, .Ldis_f65 - .Ldis_tab - 780
    .word 0xffe0fc00, 0x78606800, .Ldis_f66 - .Ldis_tab - 792
    .word 0xffe0fc00, 0x78a06800, .Ldis_f67 - .Ldis_tab - 804
    .word 0xffe0fc00, 0x78e06800, .Ldis_f68 - .Ldis_tab - 816
    .word 0xffe0fc00, 0xb8a06800, .Ldis_f69 - .Ldis_tab - 828
    .word 0xffe0fc00, 0xf8206800, .Ldis_f70 - .Ldis_tab - 840
    .word 0xffe0fc00, 0xb8206800, .Ldis_f71 - .Ldis_tab - 852
    .word 0xffe0fc00, 0x38206800, .Ldis_f72 - .Ldis_tab - 864
    .word 0xffe0fc00, 0x78206800, .Ldis_f73 - .Ldis_tab - 876
    .word 0xffe0fc00, 0xb8a07800, .Ldis_f74 - .Ldis_tab - 888
    .word 0x9f000000, 0x10000000, .Ldis_f75 - .Ldis_tab - 900
    .word 0xffa0fc00, 0x1e202800, .Ldis_f76 - .Ldis_tab - 912
    .word 0xffa0fc00, 0x1e203800, .Ldis_f77 - .Ldis_tab - 924
    .word 0xffa0fc00, 0x1e200800, .Ldis_f78 - .Ldis_tab - 936
    .word 0xffa0fc00, 0x1e201800, .Ldis_f79 - .Ldis_tab - 948
    .word 0xffbffc00, 0x1e21c000, .Ldis_f80 - .Ldis_tab - 960
    .word 0xffa0fc1f, 0x1e202000, .Ldis_f81 - .Ldis_tab - 972
    .word 0x7fbffc00, 0x1e220000, .Ldis_f82 - .Ldis_tab - 984
    .word 0x7fbffc00, 0x1e230000, .Ldis_f83 - .Ldis_tab - 996
    .word 0xfffffc00, 0x1e624000, .Ldis_f84 - .Ldis_tab - 1008
    .word 0xfffffc00, 0x1e22c000, .Ldis_f85 - .Ldis_tab - 1020
    .word 0xfffffc00, 0x1e260000, .Ldis_f86 - .Ldis_tab - 1032
    .word 0xffe0fc00, 0x4e20d400, .Ldis_f87 - .Ldis_tab - 1044
    .word 0xffe0fc00, 0x4ea0d400, .Ldis_f88 - .Ldis_tab - 1056
    .word 0xffe0fc00, 0x6e20dc00, .Ldis_f89 - .Ldis_tab - 1068
    .word 0xffe0fc00, 0x6e20fc00, .Ldis_f90 - .Ldis_tab - 1080
    .word 0xffe0fc00, 0x4e20cc00, .Ldis_f91 - .Ldis_tab - 1092
    .word 0xffe0fc00, 0x4e20e400, .Ldis_f92 - .Ldis_tab - 1104
    .word 0xffe0fc00, 0x6e20e400, .Ldis_f93 - .Ldis_tab - 1116
    .word 0xffe0fc00, 0x6ea0e400, .Ldis_f94 - .Ldis_tab - 1128
    .word 0xffe0fc00, 0x4e201c00, .Ldis_f95 - .Ldis_tab - 1140
    .word 0xffe0fc00, 0x4e601c00, .Ldis_f96 - .Ldis_tab - 1152
    .word 0xffe0fc00, 0x4ea01c00, .Ldis_f97 - .Ldis_tab - 1164
    .word 0xffe0fc00, 0x6e201c00, .Ldis_f98 - .Ldis_tab - 1176
    .word 0xffe0fc00, 0x6ea01c00, .Ldis_f99 - .Ldis_tab - 1188
    .word 0xffe0fc00, 0x6ee01c00, .Ldis_f100 - .Ldis_tab - 1200
    .word 0xfffffc00, 0x6ea1f800, .Ldis_f101 - .Ldis_tab - 1212
    .word 0xfffffc00, 0x4ea0f800, .Ldis_f102 - .Ldis_tab - 1224
    .word 0xfffffc00, 0x6ea0f800, .Ldis_f103 - .Ldis_tab - 1236
    .word 0xfffffc00, 0x4e219800, .Ldis_f104 - .Ldis_tab - 1248
    .word 0xfffffc00, 0x4ea1b800, .Ldis_f105 - .Ldis_tab - 1260
    .word 0xfffffc00, 0x4e21d800, .Ldis_f106 - .Ldis_tab - 1272
    .word 0xfffffc00, 0x4ea0a800, .Ldis_f107 - .Ldis_tab - 1284
    .word 0xfffffc00, 0x6eb0a800, .Ldis_f108 - .Ldis_tab - 1296
    .word 0xfffffc00, 0x6e205800, .Ldis_f109 - .Ldis_tab - 1308
    .word 0xfffffc00, 0x4e040400, .Ldis_f110 - .Ldis_tab - 1320
    .word 0xffffffe0, 0x6f00e400, .Ldis_f111 - .Ldis_tab - 1332
    .word 0xffffffe0, 0x4f07e7e0, .Ldis_f112 - .Ldis_tab - 1344
    .word 0xffe0fc00, 0x4f205400, .Ldis_f113 - .Ldis_tab - 1356
    .word 0x00000000, 0x00000000, .Ldis_f114 - .Ldis_tab - 1368
.Ldis_f0: .asciz "b %j"
.Ldis_f1: .asciz "bl %j"
.Ldis_f2: .asciz "cbz %d, %c"
.Ldis_f3: .asciz "cbnz %d, %c"
.Ldis_f4: .asciz "b.%B %c"
.Ldis_f5: .asciz "ret"
.Ldis_f6: .asciz "br %R"
.Ldis_f7: .asciz "blr %R"
.Ldis_f8: .asciz "nop"
.Ldis_f9: .asciz "movz %d, %I"
.Ldis_f10: .asciz "movk %d, %I"
.Ldis_f11: .asciz "movn %d, %I"
.Ldis_f12: .asciz "add %D, %N, %i"
.Ldis_f13: .asciz "sub %D, %N, %i"
.Ldis_f14: .asciz "adds %d, %N, %i"
.Ldis_f15: .asciz "subs %d, %N, %i"
.Ldis_f16: .asciz "add %d, %n, %m"
.Ldis_f17: .asciz "sub %d, %n, %m"
.Ldis_f18: .asciz "subs %d, %n, %m"
.Ldis_f19: .asciz "adds %d, %n, %m"
.Ldis_f20: .asciz "and %d, %n, %m"
.Ldis_f21: .asciz "orr %d, %n, %m"
.Ldis_f22: .asciz "eor %d, %n, %m"
.Ldis_f23: .asciz "ands %d, %n, %m"
.Ldis_f24: .asciz "orn %d, %n, %m"
.Ldis_f25: .asciz "and %D, %n, %k"
.Ldis_f26: .asciz "orr %D, %n, %k"
.Ldis_f27: .asciz "eor %D, %n, %k"
.Ldis_f28: .asciz "madd %d, %n, %m, %a"
.Ldis_f29: .asciz "msub %d, %n, %m, %a"
.Ldis_f30: .asciz "sdiv %d, %n, %m"
.Ldis_f31: .asciz "udiv %d, %n, %m"
.Ldis_f32: .asciz "lslv %d, %n, %m"
.Ldis_f33: .asciz "lsrv %d, %n, %m"
.Ldis_f34: .asciz "asrv %d, %n, %m"
.Ldis_f35: .asciz "rorv %d, %n, %m"
.Ldis_f36: .asciz "csel %d, %n, %m, %C"
.Ldis_f37: .asciz "csinc %d, %n, %m, %C"
.Ldis_f38: .asciz "ccmn %n, #0x%E, #0x%F, %C"
.Ldis_f39: .asciz "ldr %t, [%b%3]"
.Ldis_f40: .asciz "str %t, [%b%3]"
.Ldis_f41: .asciz "ldr %w, [%b%2]"
.Ldis_f42: .asciz "str %w, [%b%2]"
.Ldis_f43: .asciz "ldrsw %t, [%b%2]"
.Ldis_f44: .asciz "ldrb %w, [%b%0]"
.Ldis_f45: .asciz "ldrsb %w, [%b%0]"
.Ldis_f46: .asciz "ldrsb %t, [%b%0]"
.Ldis_f47: .asciz "ldrsh %w, [%b%1]"
.Ldis_f48: .asciz "ldrsh %t, [%b%1]"
.Ldis_f49: .asciz "ldr s%r, [%b%2]"
.Ldis_f50: .asciz "str s%r, [%b%2]"
.Ldis_f51: .asciz "ldr d%r, [%b%3]"
.Ldis_f52: .asciz "str d%r, [%b%3]"
.Ldis_f53: .asciz "ldr q%r, [%b%4]"
.Ldis_f54: .asciz "str q%r, [%b%4]"
.Ldis_f55: .asciz "ldur %t, [%b, #%l]"
.Ldis_f56: .asciz "stur %t, [%b, #%l]"
.Ldis_f57: .asciz "str %t, [%b, #%l]!"
.Ldis_f58: .asciz "ldr %t, [%b], #%l"
.Ldis_f59: .asciz "stp %t, %u, [%b, #%P]!"
.Ldis_f60: .asciz "ldp %t, %u, [%b], #%P"
.Ldis_f61: .asciz "ldr %t, [%b, %M]"
.Ldis_f62: .asciz "ldr %w, [%b, %M]"
.Ldis_f63: .asciz "ldrb %w, [%b, %M]"
.Ldis_f64: .asciz "ldrsb %t, [%b, %M]"
.Ldis_f65: .asciz "ldrsb %w, [%b, %M]"
.Ldis_f66: .asciz "ldrh %w, [%b, %M]"
.Ldis_f67: .asciz "ldrsh %t, [%b, %M]"
.Ldis_f68: .asciz "ldrsh %w, [%b, %M]"
.Ldis_f69: .asciz "ldrsw %t, [%b, %M]"
.Ldis_f70: .asciz "str %t, [%b, %M]"
.Ldis_f71: .asciz "str %w, [%b, %M]"
.Ldis_f72: .asciz "strb %w, [%b, %M]"
.Ldis_f73: .asciz "strh %w, [%b, %M]"
.Ldis_f74: .asciz "ldrsw %t, [%b, %M, lsl #2]"
.Ldis_f75: .asciz "adr %t, %A"
.Ldis_f76: .asciz "fadd %f, %g, %h"
.Ldis_f77: .asciz "fsub %f, %g, %h"
.Ldis_f78: .asciz "fmul %f, %g, %h"
.Ldis_f79: .asciz "fdiv %f, %g, %h"
.Ldis_f80: .asciz "fsqrt %f, %g"
.Ldis_f81: .asciz "fcmp %g, %h"
.Ldis_f82: .asciz "scvtf %f, %n"
.Ldis_f83: .asciz "ucvtf %f, %n"
.Ldis_f84: .asciz "fcvt s%r, %g"
.Ldis_f85: .asciz "fcvt d%r, %g"
.Ldis_f86: .asciz "fmov %d, %g"
.Ldis_f87: .asciz "fadd v%r.4s, v%s.4s, v%z.4s"
.Ldis_f88: .asciz "fsub v%r.4s, v%s.4s, v%z.4s"
.Ldis_f89: .asciz "fmul v%r.4s, v%s.4s, v%z.4s"
.Ldis_f90: .asciz "fdiv v%r.4s, v%s.4s, v%z.4s"
.Ldis_f91: .asciz "fmla v%r.4s, v%s.4s, v%z.4s"
.Ldis_f92: .asciz "fcmeq v%r.4s, v%s.4s, v%z.4s"
.Ldis_f93: .asciz "fcmge v%r.4s, v%s.4s, v%z.4s"
.Ldis_f94: .asciz "fcmgt v%r.4s, v%s.4s, v%z.4s"
.Ldis_f95: .asciz "and v%r.16b, v%s.16b, v%z.16b"
.Ldis_f96: .asciz "bic v%r.16b, v%s.16b, v%z.16b"
.Ldis_f97: .asciz "orr v%r.16b, v%s.16b, v%z.16b"
.Ldis_f98: .asciz "eor v%r.16b, v%s.16b, v%z.16b"
.Ldis_f99: .asciz "bit v%r.16b, v%s.16b, v%z.16b"
.Ldis_f100: .asciz "bif v%r.16b, v%s.16b, v%z.16b"
.Ldis_f101: .asciz "fsqrt v%r.4s, v%s.4s"
.Ldis_f102: .asciz "fabs v%r.4s, v%s.4s"
.Ldis_f103: .asciz "fneg v%r.4s, v%s.4s"
.Ldis_f104: .asciz "frintm v%r.4s, v%s.4s"
.Ldis_f105: .asciz "fcvtzs v%r.4s, v%s.4s"
.Ldis_f106: .asciz "scvtf v%r.4s, v%s.4s"
.Ldis_f107: .asciz "cmlt v%r.4s, v%s.4s, #0"
.Ldis_f108: .asciz "umaxv s%r, v%s.4s"
.Ldis_f109: .asciz "not v%r.16b, v%s.16b"
.Ldis_f110: .asciz "dup v%r.4s, v%s.s[0]"
.Ldis_f111: .asciz "movi v%r.2d, #0x0"
.Ldis_f112: .asciz "movi v%r.16b, #0xff"
.Ldis_f113: .asciz "shl v%r.4s, v%s.4s, #%H"
.Ldis_f114: .asciz ".inst %x"
.balign 4
.popsection
