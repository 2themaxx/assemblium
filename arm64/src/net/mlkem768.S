// Translated from src/net/mlkem768.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/mlkem768.asm - Pure x86-64 Assembly Keccak-f[1600] (FIPS 202) & ML-KEM-768 (FIPS 203)
// Implements:
//   - Keccak-f[1600] (24 rounds)
//   - SHA3-256, SHA3-512, SHAKE128, SHAKE256
//   - Exact NIST FIPS 203 ML-KEM-768 (k=3, n=256, q=3329, eta1=2, eta2=2, du=10, dv=4)
//     * KeyGen (ek=1184B, dk=2400B, G(d || 0x03) domain separation)
//     * Encaps (ct=1088B, ss=32B)
//     * Decaps (constant-time ciphertext verification + implicit rejection J(z || ct))
// Zero libc, zero external libraries. System V AMD64 ABI.

// Constant-time canonical reduction: eax = eax mod 3329 in [0, 3328]
// Requires unsigned eax < 44,329,064 (zero-extended in rax). Clobbers rdx.

.section .rodata, "a", %progbits
.balign 8

// Keccak-f[1600] 24 round constants
.balign 8
keccak_rc:
    .xword 1, 0x8082, 0x800000000000808a, 0x8000000080008000
    .xword 0x808b, 0x80000001, 0x8000000080008081, 0x8000000000008009
    .xword 138, 136, 0x80008009, 0x8000000a
    .xword 0x8000808b, 0x800000000000008b, 0x8000000000008089, 0x8000000000008003
    .xword 0x8000000000008002, 0x8000000000000080, 0x800a, 0x800000008000000a
    .xword 0x8000000080008081, 0x8000000000008080, 0x80000001, 0x8000000080008008

keccak_pi_lane:
    .byte 10, 7, 11, 17, 18, 3, 5, 16, 8, 21, 24, 4
    .byte 15, 23, 19, 13, 12, 2, 20, 14, 22, 9, 6, 1

keccak_rho_rot:
    .byte 1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 2, 14
    .byte 27, 41, 56, 8, 25, 43, 62, 18, 39, 61, 20, 44

// FIPS 203 NTT zetas: 17^BitRev7(i) mod 3329 for i = 0..127
.balign 2
mlkem_zetas:
    .hword 1, 0x6c1, 0xa14, 0xcd9, 0xa52, 630, 0x769, 848
    .hword 0x426, 0x77f, 193, 797, 0xae2, 0xcbc, 569, 0x6d2
    .hword 296, 0x98f, 0x53b, 0x5c4, 0xbe6, 56, 0x8c0, 0x535
    .hword 0x592, 0x82e, 535, 0xb42, 0x959, 0xb3f, 0x7b6, 821
    .hword 289, 331, 0xcb5, 0x6dc, 0x4ad, 0x900, 0x8e5, 0x807
    .hword 650, 0x7b9, 0x9d1, 632, 0xb31, 33, 0x528, 0x77b
    .hword 0x90f, 0x59b, 807, 452, 0x59e, 0xb34, 0x5fe, 0x962
    .hword 0xa57, 0xa39, 0x5c9, 648, 0x9aa, 0xc26, 0x4cb, 910
    .hword 17, 0xac9, 583, 0xa59, 0x665, 723, 0x8f0, 0x44c
    .hword 0x581, 0xa66, 0xcd1, 233, 756, 0x86c, 0xbc7, 0xbea
    .hword 0x6a7, 0x673, 0xae5, 0x6fd, 0x737, 952, 0x5b5, 0xa7f
    .hword 939, 0x904, 0x985, 0x954, 733, 0x921, 268, 641
    .hword 0x630, 0x8fa, 0x7f5, 0xc94, 375, 0x9f5, 0x82a, 0x66d
    .hword 0x427, 319, 0xad5, 757, 0x833, 561, 0x9a2, 0xa22
    .hword 0xaf4, 0x444, 403, 0x402, 0x477, 0x866, 0xad7, 886
    .hword 0x6ba, 0x4bc, 0x752, 0x405, 0x83e, 0xb77, 885, 0x86a

// FIPS 203 BaseCaseMultiply gammas: 17^(2*BitRev7(i) + 1) mod 3329 for i = 0..127
.balign 2
mlkem_gammas:
    .hword 17, 0xcf0, 0xac9, 568, 583, 0xaba, 0xa59, 680
    .hword 0x665, 0x69c, 723, 0xa2e, 0x8f0, 0x411, 0x44c, 0x8b5
    .hword 0x581, 0x780, 0xa66, 667, 0xcd1, 48, 233, 0xc18
    .hword 756, 0xa0d, 0x86c, 0x495, 0xbc7, 314, 0xbea, 279
    .hword 0x6a7, 0x65a, 0x673, 0x68e, 0xae5, 540, 0x6fd, 0x604
    .hword 0x737, 0x5ca, 952, 0x949, 0x5b5, 0x74c, 0xa7f, 642
    .hword 939, 0x956, 0x904, 1021, 0x985, 892, 0x954, 941
    .hword 733, 0xa24, 0x921, 992, 268, 0xbf5, 641, 0xa80
    .hword 0x630, 0x6d1, 0x8fa, 0x407, 0x7f5, 0x50c, 0xc94, 109
    .hword 375, 0xb8a, 0x9f5, 780, 0x82a, 0x4d7, 0x66d, 0x694
    .hword 0x427, 0x8da, 319, 0xbc2, 0xad5, 556, 757, 0xa0c
    .hword 0x833, 0x4ce, 561, 0xad0, 0x9a2, 863, 0xa22, 735
    .hword 0xaf4, 525, 0x444, 0x8bd, 403, 0xb6e, 0x402, 0x8ff
    .hword 0x477, 0x88a, 0x866, 0x49b, 0xad7, 554, 886, 0x98b
    .hword 0x6ba, 0x647, 0x4bc, 0x845, 0x752, 0x5af, 0x405, 0x8fc
    .hword 0x83e, 0x4c3, 0xb77, 394, 885, 0x98c, 0x86a, 0x497

.section .text, "ax", %progbits
.balign 16

.global keccak_f1600
.global sha3_256
.global sha3_512
.global shake128
.global shake256
.global mlkem768_keygen
.global mlkem768_encaps
.global mlkem768_decaps

// ============================================================================
// SECTION 1: Keccak-f[1600] & FIPS 202 Sponge (SHA3-256/512, SHAKE128/256)
// ============================================================================

// keccak_f1600(rdi=state200)
keccak_f1600:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #56    // [0..39] D[5], 16B aligned (48+8+56=112)

    adrp x20, keccak_rc
    add x20, x20, :lo12:keccak_rc
    adrp x22, keccak_pi_lane
    add x22, x22, :lo12:keccak_pi_lane
    adrp x23, keccak_rho_rot
    add x23, x23, :lo12:keccak_rho_rot
    mov w24, #0    // round = 0..23

keccak_f1600.round_lp:
// --- Step 1: Theta ---
// C[0..4] in r8..r12
    ldr x4, [x0]
    ldr x15, [x0, #40]
    eor x4, x4, x15
    ldr x15, [x0, #80]
    eor x4, x4, x15
    ldr x15, [x0, #120]
    eor x4, x4, x15
    ldr x15, [x0, #160]
    eor x4, x4, x15

    ldr x5, [x0, #8]
    ldr x15, [x0, #48]
    eor x5, x5, x15
    ldr x15, [x0, #88]
    eor x5, x5, x15
    ldr x15, [x0, #128]
    eor x5, x5, x15
    ldr x15, [x0, #168]
    eor x5, x5, x15

    ldr x9, [x0, #16]
    ldr x15, [x0, #56]
    eor x9, x9, x15
    ldr x15, [x0, #96]
    eor x9, x9, x15
    ldr x15, [x0, #136]
    eor x9, x9, x15
    ldr x15, [x0, #176]
    eor x9, x9, x15

    ldr x10, [x0, #24]
    ldr x15, [x0, #64]
    eor x10, x10, x15
    ldr x15, [x0, #104]
    eor x10, x10, x15
    ldr x15, [x0, #144]
    eor x10, x10, x15
    ldr x15, [x0, #184]
    eor x10, x10, x15

    ldr x21, [x0, #32]
    ldr x15, [x0, #72]
    eor x21, x21, x15
    ldr x15, [x0, #112]
    eor x21, x21, x15
    ldr x15, [x0, #152]
    eor x21, x21, x15
    ldr x15, [x0, #192]
    eor x21, x21, x15

// D[x] = C[(x+4)%5] ^ rol64(C[(x+1)%5], 1)
    mov x8, x5
    ror x8, x8, #63
    eor x8, x8, x21
    str x8, [x28]

    mov x8, x9
    ror x8, x8, #63
    eor x8, x8, x4
    str x8, [x28, #8]

    mov x8, x10
    ror x8, x8, #63
    eor x8, x8, x5
    str x8, [x28, #16]

    mov x8, x21
    ror x8, x8, #63
    eor x8, x8, x9
    str x8, [x28, #24]

    mov x8, x4
    ror x8, x8, #63
    eor x8, x8, x10
    str x8, [x28, #32]

// Apply D[0..4] across all 5 rows
    ldr x4, [x28]
    ldr x5, [x28, #8]
    ldr x9, [x28, #16]
    ldr x10, [x28, #24]
    ldr x21, [x28, #32]
    mov w3, #0
keccak_f1600.theta_apply:
    ldr x14, [x0, x3]
    eor x14, x14, x4
    str x14, [x0, x3]
    add x16, x0, x3
    ldr x14, [x16, #8]
    eor x14, x14, x5
    str x14, [x16, #8]
    add x16, x0, x3
    ldr x14, [x16, #16]
    eor x14, x14, x9
    str x14, [x16, #16]
    add x16, x0, x3
    ldr x14, [x16, #24]
    eor x14, x14, x10
    str x14, [x16, #24]
    add x16, x0, x3
    ldr x14, [x16, #32]
    eor x14, x14, x21
    str x14, [x16, #32]
    add w3, w3, #40
    cmp w3, #200
    b.lo keccak_f1600.theta_apply

// --- Step 2: Rho & Pi (24-step cycle starting at lane 1) ---
    ldr x8, [x0, #8]    // current = A[1]
    mov w4, #0    // t = 0..23
keccak_f1600.rhopi_lp:
    ldrb w2, [x22, x4]    // dest lane j
    ldr x19, [x0, x2, lsl #3]    // tmp = A[j]
    ldrb w14, [x23, x4]    // rotation
    bfi x3, x14, #0, #8
    neg w12, w3
    ror x8, x8, x12
    str x8, [x0, x2, lsl #3]    // A[j] = rol(current, r)
    mov x8, x19    // current = tmp
    add w4, w4, #1
    cmp w4, #24
    b.lo keccak_f1600.rhopi_lp

// --- Step 3: Chi ---
    mov w3, #0
keccak_f1600.chi_lp:
    ldr x4, [x0, x3]
    add x16, x0, x3
    ldr x5, [x16, #8]
    add x16, x0, x3
    ldr x9, [x16, #16]
    add x16, x0, x3
    ldr x10, [x16, #24]
    add x16, x0, x3
    ldr x21, [x16, #32]

    mov x8, x5
    mvn x8, x8
    and x8, x8, x9
    eor x8, x8, x4
    str x8, [x0, x3]

    mov x8, x9
    mvn x8, x8
    and x8, x8, x10
    eor x8, x8, x5
    add x16, x0, x3
    str x8, [x16, #8]

    mov x8, x10
    mvn x8, x8
    and x8, x8, x21
    eor x8, x8, x9
    add x16, x0, x3
    str x8, [x16, #16]

    mov x8, x21
    mvn x8, x8
    and x8, x8, x4
    eor x8, x8, x10
    add x16, x0, x3
    str x8, [x16, #24]

    mov x8, x4
    mvn x8, x8
    and x8, x8, x5
    eor x8, x8, x21
    add x16, x0, x3
    str x8, [x16, #32]

    add w3, w3, #40
    cmp w3, #200
    b.lo keccak_f1600.chi_lp

// --- Step 4: Iota ---
    ldr x8, [x20, x24, lsl #3]
    ldr x14, [x0]
    eor x14, x14, x8
    str x14, [x0]

    add w24, w24, #1
    cmp w24, #24
    b.lo keccak_f1600.round_lp

    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// Internal: keccak_absorb(rdi=state200, esi=pos, edx=rate, rcx=data, r8=len) -> eax=new_pos
keccak_absorb:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // state
    mov w21, w1    // pos
    mov w22, w2    // rate
    mov x23, x3    // data
    mov x24, x4    // len

keccak_absorb.lp:
    cbz x24, keccak_absorb.done
    ldrb w14, [x23]
    bfi x8, x14, #0, #8
    ldrb w14, [x19, x21]
    eor w14, w14, w8
    strb w14, [x19, x21]
    add x23, x23, #1
    add w21, w21, #1
    sub x24, x24, #1
    cmp w21, w22
    b.lo keccak_absorb.lp
    mov x0, x19
    call keccak_f1600
    mov w21, #0
    b keccak_absorb.lp

keccak_absorb.done:
    mov w8, w21
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: keccak_finalize_squeeze(rdi=state200, esi=pos, edx=rate, cl=dom, r8=out, r9=out_len)
keccak_finalize_squeeze:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // state
    mov w21, w2    // rate
    mov x22, x4    // out
    mov x23, x5    // out_len

    ldrb w14, [x19, x1]    // domain separator
    eor w14, w14, w3
    strb w14, [x19, x1]
    sub w8, w21, #1
    ldrb w14, [x19, x8]    // pad10*1 final bit
    eor w14, w14, #0x80
    strb w14, [x19, x8]

    mov x0, x19
    call keccak_f1600

keccak_finalize_squeeze.sq_lp:
    cbz x23, keccak_finalize_squeeze.done
    mov x24, x23
    cmp x24, x21
    b.ls keccak_finalize_squeeze.cp
    mov x24, x21
keccak_finalize_squeeze.cp:
    mov x0, x22
    mov x1, x19
    mov x2, x24
    call mem_copy
    add x22, x22, x24
    subs x23, x23, x24
    b.eq keccak_finalize_squeeze.done
    mov x0, x19
    call keccak_f1600
    b keccak_finalize_squeeze.sq_lp

keccak_finalize_squeeze.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: keccak_oneshot(rdi=in, rsi=in_len, rdx=out, rcx=out_len, r8d=rate, r9b=dom)
keccak_oneshot:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #208    // [0..199] state200, [200] dom (40+8+208=256, 16B aligned)
    mov x21, x0    // in
    mov x22, x1    // in_len
    mov x23, x2    // out
    mov x24, x3    // out_len
    mov w19, w4    // rate
    strb w5, [x28, #200]    // dom

    mov x0, x28
    mov w1, #200
    call mem_zero

    mov x0, x28
    mov w1, #0
    mov w2, w19
    mov x3, x21
    mov x4, x22
    call keccak_absorb

    mov x0, x28
    mov w1, w8
    mov w2, w19
    ldrb w14, [x28, #200]
    bfi x3, x14, #0, #8
    mov x4, x23
    mov x5, x24
    call keccak_finalize_squeeze

    add x28, x28, #208
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// sha3_256(rdi=in, rsi=len, rdx=out32)
sha3_256:
    mov w3, #32
    mov w4, #136
    mov w5, #6
    b keccak_oneshot

// sha3_512(rdi=in, rsi=len, rdx=out64)
sha3_512:
    mov w3, #64
    mov w4, #72
    mov w5, #6
    b keccak_oneshot

// shake128(rdi=in, rsi=len, rdx=out, rcx=out_len)
shake128:
    mov w4, #168
    mov w5, #31
    b keccak_oneshot

// shake256(rdi=in, rsi=len, rdx=out, rcx=out_len)
shake256:
    mov w4, #136
    mov w5, #31
    b keccak_oneshot

// Internal: keccak_2part(rdi=in1, rsi=len1, rdx=in2, rcx=len2, r8=out, r9=out_len,
//                        [rsp+8]=rate, [rsp+16]=dom)
keccak_2part:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #216    // 48+8+216=272 (16B aligned). [0..199]=state, [200]=in2, [208]=len2

    mov x21, x0    // in1
    mov x22, x1    // len1
    str x2, [x28, #200]    // in2
    str x3, [x28, #208]    // len2
    mov x23, x4    // out
    mov x24, x5    // out_len
    ldr w19, [x20, #16]    // rate

    mov x0, x28
    mov w1, #200
    call mem_zero

    mov x0, x28
    mov w1, #0
    mov w2, w19
    mov x3, x21
    mov x4, x22
    call keccak_absorb

    mov x0, x28
    mov w1, w8
    mov w2, w19
    ldr x3, [x28, #200]
    ldr x4, [x28, #208]
    call keccak_absorb

    mov x0, x28
    mov w1, w8
    mov w2, w19
    ldrb w14, [x20, #24]    // dom
    bfi x3, x14, #0, #8
    mov x4, x23
    mov x5, x24
    call keccak_finalize_squeeze

    add x28, x28, #216
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 2: FIPS 203 ML-KEM-768 Polynomial & NTT Primitives
// Polynomial representation: uint16[256] in canonical range [0, 3328].
// ============================================================================

// Internal: mlkem_ntt(rdi=poly) - FIPS 203 Algorithm 9 (in-place)
mlkem_ntt:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    adrp x4, mlkem_zetas
    add x4, x4, :lo12:mlkem_zetas
    mov w5, #1    // i = 1
    mov w9, #128    // len = 128
mlkem_ntt.len_lp:
    mov w10, #0    // start = 0
mlkem_ntt.start_lp:
    ldrh w21, [x4, x5, lsl #1]    // zeta = zetas[i]
    add w5, w5, #1
    mov w22, w10    // j = start
    add w23, w10, w9    // end = start + len
mlkem_ntt.j_lp:
    add w24, w22, w9    // j + len
    ldrh w8, [x0, x24, lsl #1]
    mul w8, w21, w8    // zeta * f[j + len]
    mov w2, w8
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36
    mov w13, #3329
    mul w8, w8, w13
    sub w2, w2, w8
    sub w8, w2, #3329
    cmp w8, #0
    csel w8, w2, w8, mi
    mov w3, w8    // t

    ldrh w19, [x0, x22, lsl #1]    // f[j]
// f[j + len] = (f[j] - t) mod q
    mov w8, w19
    sub w8, w8, w3
    add w2, w8, #3329    // lea edx, [eax + MLKEM_Q]
    cmp w8, #0
    csel w8, w2, w8, mi
    strh w8, [x0, x24, lsl #1]

// f[j] = (f[j] + t) mod q
    add w8, w19, w3
    sub w2, w8, #3329    // lea edx, [eax - MLKEM_Q]
    cmp w2, #0
    csel w8, w2, w8, pl
    strh w8, [x0, x22, lsl #1]

    add w22, w22, #1
    cmp w22, w23
    b.lo mlkem_ntt.j_lp

    add w10, w10, w9, lsl #1
    cmp w10, #256
    b.lo mlkem_ntt.start_lp

    lsr w9, w9, #1
    cmp w9, #2
    b.hs mlkem_ntt.len_lp

    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: mlkem_inv_ntt(rdi=poly) - FIPS 203 Algorithm 10 (in-place)
mlkem_inv_ntt:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    adrp x4, mlkem_zetas
    add x4, x4, :lo12:mlkem_zetas
    mov w5, #127    // i = 127
    mov w9, #2    // len = 2
mlkem_inv_ntt.len_lp:
    mov w10, #0    // start = 0
mlkem_inv_ntt.start_lp:
    ldrh w21, [x4, x5, lsl #1]    // zeta = zetas[i]
    sub w5, w5, #1
    mov w22, w10    // j = start
    add w23, w10, w9    // end = start + len
mlkem_inv_ntt.j_lp:
    add w24, w22, w9    // j + len
    ldrh w19, [x0, x22, lsl #1]    // t = f[j]
    ldrh w3, [x0, x24, lsl #1]    // u = f[j + len]

// f[j] = (t + u) mod q
    add w8, w19, w3
    sub w2, w8, #3329    // lea edx, [eax - MLKEM_Q]
    cmp w2, #0
    csel w8, w2, w8, pl
    strh w8, [x0, x22, lsl #1]

// f[j + len] = (zeta * ((u - t) mod q)) mod q
    mov w8, w3
    sub w8, w8, w19
    add w2, w8, #3329    // lea edx, [eax + MLKEM_Q]
    cmp w8, #0
    csel w8, w2, w8, mi
    mul w8, w21, w8
    mov w2, w8
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36
    mov w13, #3329
    mul w8, w8, w13
    sub w2, w2, w8
    sub w8, w2, #3329
    cmp w8, #0
    csel w8, w2, w8, mi
    strh w8, [x0, x24, lsl #1]

    add w22, w22, #1
    cmp w22, w23
    b.lo mlkem_inv_ntt.j_lp

    add w10, w10, w9, lsl #1
    cmp w10, #256
    b.lo mlkem_inv_ntt.start_lp

    lsl w9, w9, #1
    cmp w9, #128
    b.ls mlkem_inv_ntt.len_lp

// Final scale by 3303 = 128^(-1) mod 3329
    mov w3, #0
mlkem_inv_ntt.scale_lp:
    ldrh w8, [x0, x3, lsl #1]
    mov w13, #3303
    mul w8, w8, w13
    mov w2, w8
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36
    mov w13, #3329
    mul w8, w8, w13
    sub w2, w2, w8
    sub w8, w2, #3329
    cmp w8, #0
    csel w8, w2, w8, mi
    strh w8, [x0, x3, lsl #1]
    add w3, w3, #1
    cmp w3, #256
    b.lo mlkem_inv_ntt.scale_lp

    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: mlkem_mul_ntts_acc(rdi=acc, rsi=f_hat, rdx=g_hat)
// Computes acc += MultiplyNTTs(f_hat, g_hat) mod q (FIPS 203 Algorithms 11 & 12)
mlkem_mul_ntts_acc:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov x4, x2    // g_hat
    adrp x5, mlkem_gammas
    add x5, x5, :lo12:mlkem_gammas
    mov w3, #0    // i = 0..127
mlkem_mul_ntts_acc.lp:
    add x16, x1, x3, lsl #2    // a0
    ldrh w9, [x16]
    add x16, x1, x3, lsl #2    // a1
    ldrh w10, [x16, #2]
    add x16, x4, x3, lsl #2    // b0
    ldrh w21, [x16]
    add x16, x4, x3, lsl #2    // b1
    ldrh w22, [x16, #2]
    ldrh w23, [x5, x3, lsl #1]    // gamma

// c0 = (a0*b0 + ((a1*b1) mod q)*gamma) mod q
    mov w8, w10
    mul w8, w22, w8
    mov w2, w8
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36
    mov w13, #3329
    mul w8, w8, w13
    sub w2, w2, w8
    sub w8, w2, #3329
    cmp w8, #0
    csel w8, w2, w8, mi
    mul w8, w23, w8    // * gamma (< 3329^2)
    mov w19, w9
    mul w19, w21, w19    // a0*b0 (< 3329^2)
    add w8, w8, w19    // < 2 * 3329^2
    add x16, x0, x3, lsl #2
    ldrh w19, [x16]
    add w8, w8, w19
    mov w2, w8
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36
    mov w13, #3329
    mul w8, w8, w13
    sub w2, w2, w8
    sub w8, w2, #3329
    cmp w8, #0
    csel w8, w2, w8, mi
    add x16, x0, x3, lsl #2
    strh w8, [x16]

// c1 = (a0*b1 + a1*b0) mod q
    mov w8, w9
    mul w8, w22, w8
    mov w19, w10
    mul w19, w21, w19
    add w8, w8, w19
    add x16, x0, x3, lsl #2
    ldrh w19, [x16, #2]
    add w8, w8, w19
    mov w2, w8
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36
    mov w13, #3329
    mul w8, w8, w13
    sub w2, w2, w8
    sub w8, w2, #3329
    cmp w8, #0
    csel w8, w2, w8, mi
    add x16, x0, x3, lsl #2
    strh w8, [x16, #2]

    add w3, w3, #1
    cmp w3, #128
    b.lo mlkem_mul_ntts_acc.lp

    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: mlkem_poly_add(rdi=dst, rsi=a, rdx=b) - dst = (a + b) mod q
mlkem_poly_add:
    mov w3, #0
mlkem_poly_add.lp:
    ldrh w8, [x1, x3, lsl #1]
    ldrh w4, [x2, x3, lsl #1]
    add w8, w8, w4
    sub w5, w8, #3329    // lea r9d, [eax - MLKEM_Q]
    cmp w5, #0
    csel w8, w5, w8, pl
    strh w8, [x0, x3, lsl #1]
    add w3, w3, #1
    cmp w3, #256
    b.lo mlkem_poly_add.lp
    return

// Internal: mlkem_poly_sub(rdi=dst, rsi=a, rdx=b) - dst = (a - b) mod q
mlkem_poly_sub:
    mov w3, #0
mlkem_poly_sub.lp:
    ldrh w8, [x1, x3, lsl #1]
    ldrh w4, [x2, x3, lsl #1]
    sub w8, w8, w4
    add w5, w8, #3329    // lea r9d, [eax + MLKEM_Q]
    cmp w8, #0
    csel w8, w5, w8, mi
    strh w8, [x0, x3, lsl #1]
    add w3, w3, #1
    cmp w3, #256
    b.lo mlkem_poly_sub.lp
    return

// Internal: mlkem_sample_ntt_xof(rdi=rho32, esi=b1, edx=b2, rcx=out_poly)
// FIPS 203 Algorithm 7: SampleNTT(SHAKE128(rho || b1 || b2))
mlkem_sample_ntt_xof:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #240    // [0..199]=st200, [200..233]=seed34 (48+240=288, 16B aligned)

    mov x21, x0    // rho32
    bfi x22, x1, #0, #8    // b1
    bfi x23, x2, #0, #8    // b2
    mov x24, x3    // out_poly

// Copy seed34
    add x0, x28, #200
    mov x1, x21
    mov w2, #32
    call mem_copy
    strb w22, [x28, #232]
    strb w23, [x28, #233]

// Initialize SHAKE128 sponge (rate 168, dom 0x1F)
    mov x0, x28
    mov w1, #200
    call mem_zero

    mov x0, x28
    mov w1, #0
    mov w2, #168
    add x3, x28, #200
    mov w4, #34
    call keccak_absorb

    ldrb w14, [x28, x8]
    eor w14, w14, #0x1f
    strb w14, [x28, x8]
    ldrb w14, [x28, #167]
    eor w14, w14, #0x80
    strb w14, [x28, #167]

    mov w19, #0    // j = 0 (count of accepted coefficients)
mlkem_sample_ntt_xof.blk_lp:
    mov x0, x28
    call keccak_f1600
    mov w3, #0    // pos = 0..165 step 3 (168 = 56 * 3!)
mlkem_sample_ntt_xof.trio_lp:
    ldrb w8, [x28, x3]
    add x16, x28, x3
    ldrb w2, [x16, #1]
    add x16, x28, x3
    ldrb w4, [x16, #2]

// d1 = b0 | ((b1 & 0x0F) << 8)
    mov w5, w2
    and w5, w5, #0xf
    lsl w5, w5, #8
    orr w5, w5, w8
    cmp w5, #3329    // cmp r9d, MLKEM_Q
    b.hs mlkem_sample_ntt_xof.try_d2
    strh w5, [x24, x19, lsl #1]
    add w19, w19, #1
    cmp w19, #256
    b.hs mlkem_sample_ntt_xof.done

mlkem_sample_ntt_xof.try_d2:
// d2 = (b1 >> 4) | (b2 << 4)
    lsr w2, w2, #4
    lsl w4, w4, #4
    orr w2, w2, w4
    cmp w2, #3329    // cmp edx, MLKEM_Q
    b.hs mlkem_sample_ntt_xof.next_trio
    strh w2, [x24, x19, lsl #1]
    add w19, w19, #1
    cmp w19, #256
    b.hs mlkem_sample_ntt_xof.done

mlkem_sample_ntt_xof.next_trio:
    add w3, w3, #3
    cmp w3, #168
    b.lo mlkem_sample_ntt_xof.trio_lp
    b mlkem_sample_ntt_xof.blk_lp

mlkem_sample_ntt_xof.done:
    add x28, x28, #240
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: mlkem_sample_cbd2(rdi=seed32, sil=nonce_byte, rdx=out_poly)
// Computes SamplePolyCBD_2(SHAKE256(seed32 || nonce_byte, 128)) (FIPS 203 Alg 8)
mlkem_sample_cbd2:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #176    // [0..127]=prf_buf, [128..160]=in33 (24+8+176=208, 16B aligned)

    mov x19, x0    // seed32
    bfi x22, x1, #0, #8    // nonce
    mov x21, x2    // out_poly

    add x0, x28, #128
    mov x1, x19
    mov w2, #32
    call mem_copy
    strb w22, [x28, #160]

    add x0, x28, #128
    mov w1, #33
    mov x2, x28
    mov w3, #128
    call shake256

// Decode 128 bytes -> 256 nibbles -> 256 coeffs in {-2,-1,0,1,2} mod 3329
    mov w3, #0    // byte idx 0..127
mlkem_sample_cbd2.lp:
    ldrb w8, [x28, x3]

// Low nibble -> poly[2*ecx]
    mov w2, w8
    and w2, w2, #0x1
    mov w4, w8
    lsr w4, w4, #1
    and w4, w4, #0x1
    add w2, w2, w4    // x = bit0 + bit1

    mov w4, w8
    lsr w4, w4, #2
    and w4, w4, #0x1
    mov w5, w8
    lsr w5, w5, #3
    and w5, w5, #0x1
    add w4, w4, w5    // y = bit2 + bit3

    sub w2, w2, w4
    add w5, w2, #3329    // lea r9d, [edx + MLKEM_Q]
    cmp w2, #0
    csel w2, w5, w2, mi
    add x16, x21, x3, lsl #2
    strh w2, [x16]

// High nibble -> poly[2*ecx + 1]
    lsr w8, w8, #4
    mov w2, w8
    and w2, w2, #0x1
    mov w4, w8
    lsr w4, w4, #1
    and w4, w4, #0x1
    add w2, w2, w4

    mov w4, w8
    lsr w4, w4, #2
    and w4, w4, #0x1
    mov w5, w8
    lsr w5, w5, #3
    and w5, w5, #0x1
    add w4, w4, w5

    sub w2, w2, w4
    add w5, w2, #3329    // lea r9d, [edx + MLKEM_Q]
    cmp w2, #0
    csel w2, w5, w2, mi
    add x16, x21, x3, lsl #2
    strh w2, [x16, #2]

    add w3, w3, #1
    cmp w3, #128
    b.lo mlkem_sample_cbd2.lp

    add x28, x28, #176
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// SECTION 3: ByteEncode / ByteDecode & Compress / Decompress (FIPS 203)
// ============================================================================

// Internal: mlkem_encode12(rdi=poly, rsi=out384)
mlkem_encode12:
    mov w3, #0    // pair idx 0..127
mlkem_encode12.lp:
    add x16, x0, x3, lsl #2
    ldrh w8, [x16]
    add x16, x0, x3, lsl #2
    ldrh w2, [x16, #2]
    add x4, x3, x3, lsl #1    // 3*i
    strb w8, [x1, x4]
    lsr w8, w8, #8
    mov w5, w2
    lsl w5, w5, #4
    orr w8, w8, w5
    add x16, x1, x4
    strb w8, [x16, #1]
    lsr w2, w2, #4
    add x16, x1, x4
    strb w2, [x16, #2]
    add w3, w3, #1
    cmp w3, #128
    b.lo mlkem_encode12.lp
    return

// Internal: mlkem_decode12(rdi=in384, rsi=poly)
mlkem_decode12:
    mov w3, #0    // pair idx 0..127
mlkem_decode12.lp:
    add x4, x3, x3, lsl #1
    ldrb w8, [x0, x4]
    add x16, x0, x4
    ldrb w2, [x16, #1]
    add x16, x0, x4
    ldrb w5, [x16, #2]

    mov w9, w2
    and w9, w9, #0xf
    lsl w9, w9, #8
    orr w8, w8, w9
    sub w9, w8, #3329    // lea r10d, [eax - MLKEM_Q]
    cmp w9, #0
    csel w8, w9, w8, pl
    add x16, x1, x3, lsl #2
    strh w8, [x16]

    lsr w2, w2, #4
    lsl w5, w5, #4
    orr w2, w2, w5
    sub w9, w2, #3329    // lea r10d, [edx - MLKEM_Q]
    cmp w9, #0
    csel w2, w9, w2, pl
    add x16, x1, x3, lsl #2
    strh w2, [x16, #2]

    add w3, w3, #1
    cmp w3, #128
    b.lo mlkem_decode12.lp
    return

// Internal: mlkem_compress_val(eax=x in [0,3328], cl=d in {1,4,10}, r10d=mask) -> eax
// Computes floor(((x << d) + 1664) / 3329) & mask in constant time. Clobbers rdx, r11.

// Internal: mlkem_encode10_compress(rdi=poly, rsi=out320)
mlkem_encode10_compress:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov w3, #0    // group of 4 coeffs: 0..63
mlkem_encode10_compress.lp:
// Compress 4 coeffs into r8d, r9d, r12d, r13d
    add x16, x0, x3, lsl #3
    ldrh w8, [x16]
    lsl w8, w8, #10
    add w8, w8, #1664
    mov w10, w8    // v
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36    // q_est
    mov w13, #3329
    mul w2, w8, w13
    sub w10, w10, w2    // rem = v - q_est * q
    cmp w10, #3329
    // CF = 1 iff rem >= 3329
    adc w8, w8, wzr
    and w8, w8, #0x3ff
    mov w4, w8

    add x16, x0, x3, lsl #3
    ldrh w8, [x16, #2]
    lsl w8, w8, #10
    add w8, w8, #1664
    mov w10, w8    // v
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36    // q_est
    mov w13, #3329
    mul w2, w8, w13
    sub w10, w10, w2    // rem = v - q_est * q
    cmp w10, #3329
    // CF = 1 iff rem >= 3329
    adc w8, w8, wzr
    and w8, w8, #0x3ff
    mov w5, w8

    add x16, x0, x3, lsl #3
    ldrh w8, [x16, #4]
    lsl w8, w8, #10
    add w8, w8, #1664
    mov w10, w8    // v
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36    // q_est
    mov w13, #3329
    mul w2, w8, w13
    sub w10, w10, w2    // rem = v - q_est * q
    cmp w10, #3329
    // CF = 1 iff rem >= 3329
    adc w8, w8, wzr
    and w8, w8, #0x3ff
    mov w21, w8

    add x16, x0, x3, lsl #3
    ldrh w8, [x16, #6]
    lsl w8, w8, #10
    add w8, w8, #1664
    mov w10, w8    // v
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36    // q_est
    mov w13, #3329
    mul w2, w8, w13
    sub w10, w10, w2    // rem = v - q_est * q
    cmp w10, #3329
    // CF = 1 iff rem >= 3329
    adc w8, w8, wzr
    and w8, w8, #0x3ff
    mov w22, w8

// Pack 4 x 10-bit -> 5 bytes at rsi + 5*rcx
    add x19, x3, x3, lsl #2
    strb w4, [x1, x19]
    lsr w4, w4, #8
    mov w8, w5
    lsl w8, w8, #2
    orr w8, w8, w4
    add x16, x1, x19
    strb w8, [x16, #1]
    lsr w5, w5, #6
    mov w8, w21
    lsl w8, w8, #4
    orr w8, w8, w5
    add x16, x1, x19
    strb w8, [x16, #2]
    lsr w21, w21, #4
    mov w8, w22
    lsl w8, w8, #6
    orr w8, w8, w21
    add x16, x1, x19
    strb w8, [x16, #3]
    lsr w22, w22, #2
    add x16, x1, x19
    strb w22, [x16, #4]

    add w3, w3, #1
    cmp w3, #64
    b.lo mlkem_encode10_compress.lp

    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: mlkem_decode10_decompress(rdi=in320, rsi=poly)
mlkem_decode10_decompress:
    str x19, [x28, #-8]!
    mov w3, #0    // group of 4: 0..63
mlkem_decode10_decompress.lp:
    add x19, x3, x3, lsl #2    // 5*i
    ldrb w4, [x0, x19]
    add x16, x0, x19
    ldrb w5, [x16, #1]
    add x16, x0, x19
    ldrb w9, [x16, #2]
    add x16, x0, x19
    ldrb w10, [x16, #3]
    add x16, x0, x19
    ldrb w2, [x16, #4]

// t0 = (b0 | (b1 << 8)) & 0x3FF -> Decompress_10 = (t*3329 + 512) >> 10
    mov w8, w5
    lsl w8, w8, #8
    orr w8, w8, w4
    and w8, w8, #0x3ff
    mov w13, #3329    // imul eax, MLKEM_Q
    mul w8, w8, w13
    add w8, w8, #512
    lsr w8, w8, #10
    add x16, x1, x3, lsl #3
    strh w8, [x16]

// t1 = ((b1 >> 2) | (b2 << 6)) & 0x3FF
    mov w8, w5
    lsr w8, w8, #2
    mov w4, w9
    lsl w4, w4, #6
    orr w8, w8, w4
    and w8, w8, #0x3ff
    mov w13, #3329    // imul eax, MLKEM_Q
    mul w8, w8, w13
    add w8, w8, #512
    lsr w8, w8, #10
    add x16, x1, x3, lsl #3
    strh w8, [x16, #2]

// t2 = ((b2 >> 4) | (b3 << 4)) & 0x3FF
    mov w8, w9
    lsr w8, w8, #4
    mov w4, w10
    lsl w4, w4, #4
    orr w8, w8, w4
    and w8, w8, #0x3ff
    mov w13, #3329    // imul eax, MLKEM_Q
    mul w8, w8, w13
    add w8, w8, #512
    lsr w8, w8, #10
    add x16, x1, x3, lsl #3
    strh w8, [x16, #4]

// t3 = ((b3 >> 6) | (b4 << 2)) & 0x3FF
    mov w8, w10
    lsr w8, w8, #6
    lsl w2, w2, #2
    orr w8, w8, w2
    and w8, w8, #0x3ff
    mov w13, #3329    // imul eax, MLKEM_Q
    mul w8, w8, w13
    add w8, w8, #512
    lsr w8, w8, #10
    add x16, x1, x3, lsl #3
    strh w8, [x16, #6]

    add w3, w3, #1
    cmp w3, #64
    b.lo mlkem_decode10_decompress.lp
    ldr x19, [x28], #8
    return

// Internal: mlkem_encode4_compress(rdi=poly, rsi=out128)
mlkem_encode4_compress:
    mov w3, #0    // pair 0..127
mlkem_encode4_compress.lp:
    add x16, x0, x3, lsl #2
    ldrh w8, [x16]
    lsl w8, w8, #4
    add w8, w8, #1664
    mov w10, w8    // v
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36    // q_est
    mov w13, #3329
    mul w2, w8, w13
    sub w10, w10, w2    // rem = v - q_est * q
    cmp w10, #3329
    // CF = 1 iff rem >= 3329
    adc w8, w8, wzr
    and w8, w8, #0xf
    mov w4, w8
    add x16, x0, x3, lsl #2
    ldrh w8, [x16, #2]
    lsl w8, w8, #4
    add w8, w8, #1664
    mov w10, w8    // v
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36    // q_est
    mov w13, #3329
    mul w2, w8, w13
    sub w10, w10, w2    // rem = v - q_est * q
    cmp w10, #3329
    // CF = 1 iff rem >= 3329
    adc w8, w8, wzr
    and w8, w8, #0xf
    lsl w8, w8, #4
    orr w8, w8, w4
    strb w8, [x1, x3]
    add w3, w3, #1
    cmp w3, #128
    b.lo mlkem_encode4_compress.lp
    return

// Internal: mlkem_decode4_decompress(rdi=in128, rsi=poly)
mlkem_decode4_decompress:
    mov w3, #0    // byte 0..127
mlkem_decode4_decompress.lp:
    ldrb w2, [x0, x3]
    mov w8, w2
    and w8, w8, #0xf
    mov w13, #3329    // imul eax, MLKEM_Q
    mul w8, w8, w13
    add w8, w8, #8
    lsr w8, w8, #4
    add x16, x1, x3, lsl #2
    strh w8, [x16]

    lsr w2, w2, #4
    mov w13, #3329    // imul edx, MLKEM_Q
    mul w2, w2, w13
    add w2, w2, #8
    lsr w2, w2, #4
    add x16, x1, x3, lsl #2
    strh w2, [x16, #2]

    add w3, w3, #1
    cmp w3, #128
    b.lo mlkem_decode4_decompress.lp
    return

// Internal: mlkem_encode1_compress(rdi=poly, rsi=out32)
mlkem_encode1_compress:
    str x19, [x28, #-8]!
    mov w3, #0    // byte 0..31
mlkem_encode1_compress.byte_lp:
    mov w4, #0    // accum byte
    mov w19, #0    // bit 0..7
mlkem_encode1_compress.bit_lp:
    add w2, w19, w3, lsl #3
    ldrh w8, [x0, x2, lsl #1]
    lsl w8, w8, #1
    add w8, w8, #1664
    mov w10, w8    // v
    movz x13, #0xfb76
    movk x13, #0x13a, lsl #16
    mul x8, x8, x13
    lsr x8, x8, #36    // q_est
    mov w13, #3329
    mul w2, w8, w13
    sub w10, w10, w2    // rem = v - q_est * q
    cmp w10, #3329
    // CF = 1 iff rem >= 3329
    adc w8, w8, wzr
    and w8, w8, #0x1
    str x3, [x28, #-8]!
    mov w3, w19
    lsl w8, w8, w3
    ldr x3, [x28], #8
    orr w4, w4, w8
    add w19, w19, #1
    cmp w19, #8
    b.lo mlkem_encode1_compress.bit_lp
    strb w4, [x1, x3]
    add w3, w3, #1
    cmp w3, #32
    b.lo mlkem_encode1_compress.byte_lp
    ldr x19, [x28], #8
    return

// Internal: mlkem_decode1_decompress(rdi=in32, rsi=poly)
mlkem_decode1_decompress:
    mov w3, #0    // byte 0..31
mlkem_decode1_decompress.byte_lp:
    ldrb w4, [x0, x3]
    mov w2, #0    // bit 0..7
mlkem_decode1_decompress.bit_lp:
    mov w8, w4
    and w8, w8, #0x1
    mov w13, #1665    // Decompress_1(1) = 1665, Decompress_1(0) = 0
    mul w8, w8, w13
    add w5, w2, w3, lsl #3
    strh w8, [x1, x5, lsl #1]
    lsr w4, w4, #1
    add w2, w2, #1
    cmp w2, #8
    b.lo mlkem_decode1_decompress.bit_lp
    add w3, w3, #1
    cmp w3, #32
    b.lo mlkem_decode1_decompress.byte_lp
    return

// ============================================================================
// SECTION 4: K-PKE & ML-KEM-768 Algorithms (FIPS 203 Algorithms 13-18)
// ============================================================================

// Internal: kpke_encrypt(rdi=ek1184, rsi=m32, rdx=r32, rcx=ct1088_out)
// FIPS 203 Algorithm 14
kpke_encrypt:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack layout (5192 bytes: 48+8+5192 = 5248 = 16*328):
//   [rsp + 0..1535]    : t_hat[3] (1536B)
//   [rsp + 1536..3071] : y_hat[3] (1536B)
//   [rsp + 3072..3583] : acc (512B)
//   [rsp + 3584..4095] : a_hat (512B)
//   [rsp + 4096..4607] : e_poly (512B)
//   [rsp + 4608..5119] : mu_poly (512B)
//   [rsp + 5120]       : ek1184
//   [rsp + 5128]       : m32
//   [rsp + 5136]       : r32
//   [rsp + 5144]       : ct1088_out
//   [rsp + 5152]       : rho_ptr (ek + 1152)
    sub x28, x28, #4096
    sub x28, x28, #1096

    str x0, [x28, #5120]
    str x1, [x28, #5128]
    str x2, [x28, #5136]
    str x3, [x28, #5144]
    add x8, x0, #1152
    str x8, [x28, #5152]    // rho

// 1. Decode t_hat[0..2] from ek[0..1151]
    mov w21, #0
kpke_encrypt.dec_t:
    mov w13, #384
    mul w8, w21, w13
    ldr x0, [x28, #5120]
    add x0, x0, x8
    lsl w8, w21, #9    // imul eax, r12d, MLKEM_POLY_SZ
    add x1, x28, x8
    call mlkem_decode12
    add w21, w21, #1
    cmp w21, #3
    b.lo kpke_encrypt.dec_t

// 2. Sample y_hat[0..2] = NTT(SamplePolyCBD_2(PRF(r, 0..2)))
    mov w21, #0
kpke_encrypt.samp_y:
    ldr x0, [x28, #5136]
    mov w1, w21
    lsl w8, w21, #9    // imul eax, r12d, MLKEM_POLY_SZ
    add x2, x28, x8
    add x2, x2, #1536
    call mlkem_sample_cbd2
    lsl w8, w21, #9    // imul eax, r12d, MLKEM_POLY_SZ
    add x0, x28, x8
    add x0, x0, #1536
    call mlkem_ntt
    add w21, w21, #1
    cmp w21, #3
    b.lo kpke_encrypt.samp_y

// 3. For i = 0..2: u[i] = InvNTT(sum_j A_hat[j,i] * y_hat[j]) + e1[i], encode c1[i]
    mov w21, #0    // i = 0..2
kpke_encrypt.u_i_lp:
    add x0, x28, #3072    // acc = 0
    mov w1, #512    // mov esi, MLKEM_POLY_SZ
    call mem_zero

    mov w22, #0    // j = 0..2
kpke_encrypt.u_j_lp:
// A_hat^T[i,j] = A_hat[j,i] = SampleNTT(rho || i || j)
    ldr x0, [x28, #5152]    // rho
    mov w1, w21    // i (first byte!)
    mov w2, w22    // j (second byte!)
    add x3, x28, #3584    // a_hat
    call mlkem_sample_ntt_xof

    add x0, x28, #3072    // acc
    add x1, x28, #3584    // a_hat
    lsl w8, w22, #9    // imul eax, r13d, MLKEM_POLY_SZ
    add x2, x28, x8    // y_hat[j]
    add x2, x2, #1536
    call mlkem_mul_ntts_acc

    add w22, w22, #1
    cmp w22, #3
    b.lo kpke_encrypt.u_j_lp

// InvNTT(acc)
    add x0, x28, #3072
    call mlkem_inv_ntt

// Sample e1[i] with nonce 3 + i
    ldr x0, [x28, #5136]
    add w1, w21, #3
    add x2, x28, #4096
    call mlkem_sample_cbd2

// u[i] = acc + e1[i]
    add x0, x28, #3072
    add x1, x28, #3072
    add x2, x28, #4096
    call mlkem_poly_add

// c1[i] = ByteEncode_10(Compress_10(u[i])) -> ct + i*320
    add x0, x28, #3072
    mov w13, #320
    mul w8, w21, w13
    ldr x1, [x28, #5144]
    add x1, x1, x8
    call mlkem_encode10_compress

    add w21, w21, #1
    cmp w21, #3
    b.lo kpke_encrypt.u_i_lp

// 4. v = InvNTT(sum_j t_hat[j] * y_hat[j]) + e2 + Decompress_1(ByteDecode_1(m))
    add x0, x28, #3072
    mov w1, #512    // mov esi, MLKEM_POLY_SZ
    call mem_zero

    mov w22, #0
kpke_encrypt.v_lp:
    add x0, x28, #3072
    lsl w8, w22, #9    // imul eax, r13d, MLKEM_POLY_SZ
    add x1, x28, x8    // t_hat[j]
    add x2, x28, x8    // y_hat[j]
    add x2, x2, #1536
    call mlkem_mul_ntts_acc
    add w22, w22, #1
    cmp w22, #3
    b.lo kpke_encrypt.v_lp

    add x0, x28, #3072
    call mlkem_inv_ntt

// e2 = SamplePolyCBD_2(PRF(r, 6))
    ldr x0, [x28, #5136]
    mov w1, #6
    add x2, x28, #4096
    call mlkem_sample_cbd2

    add x0, x28, #3072
    add x1, x28, #3072
    add x2, x28, #4096
    call mlkem_poly_add

// mu = Decompress_1(ByteDecode_1(m32))
    ldr x0, [x28, #5128]
    add x1, x28, #4096
    add x1, x1, #512
    call mlkem_decode1_decompress

    add x0, x28, #3072
    add x1, x28, #3072
    add x2, x28, #4096
    add x2, x2, #512
    call mlkem_poly_add

// c2 = ByteEncode_4(Compress_4(v)) -> ct + 960
    add x0, x28, #3072
    ldr x1, [x28, #5144]
    add x1, x1, #960
    call mlkem_encode4_compress

// Wipe ephemeral polynomials
    mov x0, x28
    mov w1, #5120
    call mem_zero

    add x28, x28, #4096
    add x28, x28, #1096
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: kpke_decrypt(rdi=dk_pke1152, rsi=ct1088, rdx=m32_out)
// FIPS 203 Algorithm 15
kpke_decrypt:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack layout (2088 bytes: 48+8+2088 = 2144 = 16*134):
//   [rsp + 0..511]     : acc (512B)
//   [rsp + 512..1023]  : u_poly (512B)
//   [rsp + 1024..1535] : s_poly (512B)
//   [rsp + 1536..2047] : v_poly (512B)
//   [rsp + 2048]       : dk_pke
//   [rsp + 2056]       : ct
//   [rsp + 2064]       : m32_out
    sub x28, x28, #2088

    str x0, [x28, #2048]
    str x1, [x28, #2056]
    str x2, [x28, #2064]

// acc = 0
    mov x0, x28
    mov w1, #512    // mov esi, MLKEM_POLY_SZ
    call mem_zero

// For j = 0..2: acc += MultiplyNTTs(s_hat[j], NTT(Decompress_10(ByteDecode_10(c1[j]))))
    mov w21, #0
kpke_decrypt.lp:
    mov w13, #320
    mul w8, w21, w13
    ldr x0, [x28, #2056]
    add x0, x0, x8
    add x1, x28, #512    // u_poly
    call mlkem_decode10_decompress

    add x0, x28, #512
    call mlkem_ntt

    mov w13, #384
    mul w8, w21, w13
    ldr x0, [x28, #2048]
    add x0, x0, x8
    add x1, x28, #1024    // s_poly
    call mlkem_decode12

    mov x0, x28    // acc
    add x1, x28, #1024    // s_hat[j]
    add x2, x28, #512    // NTT(u[j])
    call mlkem_mul_ntts_acc

    add w21, w21, #1
    cmp w21, #3
    b.lo kpke_decrypt.lp

// InvNTT(acc)
    mov x0, x28
    call mlkem_inv_ntt

// v = Decompress_4(ByteDecode_4(ct + 960))
    ldr x0, [x28, #2056]
    add x0, x0, #960
    add x1, x28, #1536
    call mlkem_decode4_decompress

// w = v - InvNTT(acc)
    add x0, x28, #1536
    add x1, x28, #1536
    mov x2, x28
    call mlkem_poly_sub

// m = ByteEncode_1(Compress_1(w))
    add x0, x28, #1536
    ldr x1, [x28, #2064]
    call mlkem_encode1_compress

// Wipe secret polynomials
    mov x0, x28
    mov w1, #2048
    call mem_zero

    add x28, x28, #2088
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// mlkem768_keygen(rdi=seed64, rsi=ek1184_out, rdx=dk2400_out)
// FIPS 203 Algorithms 13 & 16: seed64 = d[0..31] || z[32..63], G(d || 0x03)
// ----------------------------------------------------------------------------
mlkem768_keygen:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack layout (3224 bytes: 48+8+3224 = 3280 = 16*205):
//   [rsp + 0..1535]    : s_hat[3] (1536B)
//   [rsp + 1536..2047] : acc_poly (512B)
//   [rsp + 2048..2559] : a_hat (512B)
//   [rsp + 2560..3071] : e_poly (512B)
//   [rsp + 3072..3135] : rho[32] || sigma[32]
//   [rsp + 3136..3168] : d_k[33] = d[32] || 0x03
//   [rsp + 3176]       : seed64
//   [rsp + 3184]       : ek1184_out
//   [rsp + 3192]       : dk2400_out
    sub x28, x28, #3224

    str x0, [x28, #3176]
    str x1, [x28, #3184]
    str x2, [x28, #3192]

// 1. (rho, sigma) = G(d || 0x03) = SHA3-512(d[0..31] || 0x03)
    add x0, x28, #3136
    ldr x1, [x28, #3176]
    mov w2, #32
    call mem_copy
    mov w14, #3    // mov byte [rsp + 3168], MLKEM_K  ; domain separator k = 3 (FIPS 203 Alg 13!)
    strb w14, [x28, #3168]

    add x0, x28, #3136
    mov w1, #33
    add x2, x28, #3072    // rho[32] || sigma[32]
    call sha3_512

// 2. Sample s_hat[0..2] = NTT(SamplePolyCBD_2(PRF(sigma, 0..2)))
//    and write dk_pke = ByteEncode_12(s_hat[0..2]) directly into dk[0..1151]
    mov w21, #0
mlkem768_keygen.samp_s:
    add x0, x28, #3104    // sigma
    mov w1, w21
    lsl w8, w21, #9    // imul eax, r12d, MLKEM_POLY_SZ
    add x2, x28, x8
    call mlkem_sample_cbd2

    lsl w8, w21, #9    // imul eax, r12d, MLKEM_POLY_SZ
    add x0, x28, x8
    call mlkem_ntt

    lsl w8, w21, #9    // imul eax, r12d, MLKEM_POLY_SZ
    add x0, x28, x8
    mov w13, #384
    mul w2, w21, w13
    ldr x1, [x28, #3192]    // dk_out + i*384
    add x1, x1, x2
    call mlkem_encode12

    add w21, w21, #1
    cmp w21, #3
    b.lo mlkem768_keygen.samp_s

// 3. For i = 0..2: t_hat[i] = NTT(e[i]) + sum_j A_hat[i,j] * s_hat[j]
//    and write ByteEncode_12(t_hat[i]) directly into ek[i*384]
    mov w21, #0    // i = 0..2
mlkem768_keygen.t_i_lp:
// e_hat[i] = NTT(SamplePolyCBD_2(PRF(sigma, 3 + i))) -> acc_poly
    add x0, x28, #3104    // sigma
    add w1, w21, #3
    add x2, x28, #1536    // acc_poly
    call mlkem_sample_cbd2
    add x0, x28, #1536
    call mlkem_ntt

    mov w22, #0    // j = 0..2
mlkem768_keygen.t_j_lp:
// A_hat[i,j] = SampleNTT(rho || j || i)
    add x0, x28, #3072    // rho
    mov w1, w22    // j (first byte!)
    mov w2, w21    // i (second byte!)
    add x3, x28, #2048    // a_hat
    call mlkem_sample_ntt_xof

    add x0, x28, #1536    // acc_poly
    add x1, x28, #2048    // a_hat
    lsl w8, w22, #9    // imul eax, r13d, MLKEM_POLY_SZ
    add x2, x28, x8    // s_hat[j]
    call mlkem_mul_ntts_acc

    add w22, w22, #1
    cmp w22, #3
    b.lo mlkem768_keygen.t_j_lp

// Encode t_hat[i] into ek + i*384
    add x0, x28, #1536
    mov w13, #384
    mul w8, w21, w13
    ldr x1, [x28, #3184]
    add x1, x1, x8
    call mlkem_encode12

    add w21, w21, #1
    cmp w21, #3
    b.lo mlkem768_keygen.t_i_lp

// 4. Append rho to ek[1152..1183]
    ldr x0, [x28, #3184]
    add x0, x0, #1152
    add x1, x28, #3072
    mov w2, #32
    call mem_copy

// 5. Build remainder of dk:
//    dk[1152..2335] = ek (1184B)
//    dk[2336..2367] = H(ek) = SHA3-256(ek) (32B)
//    dk[2368..2399] = z = seed64[32..63] (32B)
    ldr x0, [x28, #3192]
    add x0, x0, #1152
    ldr x1, [x28, #3184]
    mov w2, #1184
    call mem_copy

    ldr x0, [x28, #3184]
    mov w1, #1184
    ldr x2, [x28, #3192]
    add x2, x2, #2336
    call sha3_256

    ldr x0, [x28, #3192]
    add x0, x0, #2368
    ldr x1, [x28, #3176]
    add x1, x1, #32
    mov w2, #32
    call mem_copy

// Wipe secret stack material
    mov x0, x28
    mov w1, #3176
    call mem_zero

    add x28, x28, #3224
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// mlkem768_encaps(rdi=ek1184, rsi=m32, rdx=ct1088_out, rcx=ss32_out)
// FIPS 203 Algorithm 17
// ----------------------------------------------------------------------------
mlkem768_encaps:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack layout (168 bytes: 48+8+168 = 224 = 16*14):
//   [rsp + 0..63]   : m[32] || H(ek)[32]
//   [rsp + 64..127] : K[32] || r[32]
//   [rsp + 128]     : ek1184
//   [rsp + 136]     : m32
//   [rsp + 144]     : ct1088_out
//   [rsp + 152]     : ss32_out
    sub x28, x28, #168

    str x0, [x28, #128]
    str x1, [x28, #136]
    str x2, [x28, #144]
    str x3, [x28, #152]

// 1. Build m || H(ek)
    mov x0, x28
// rsi = m32
    mov w2, #32
    call mem_copy

    ldr x0, [x28, #128]
    mov w1, #1184
    add x2, x28, #32
    call sha3_256

// 2. (K, r) = G(m || H(ek)) = SHA3-512(64B)
    mov x0, x28
    mov w1, #64
    add x2, x28, #64
    call sha3_512

// 3. ct = K-PKE.Encrypt(ek, m, r)
    ldr x0, [x28, #128]
    ldr x1, [x28, #136]
    add x2, x28, #96    // r
    ldr x3, [x28, #144]    // ct_out
    call kpke_encrypt

// 4. ss = K
    ldr x0, [x28, #152]
    add x1, x28, #64
    mov w2, #32
    call mem_copy

// Wipe stack
    mov x0, x28
    mov w1, #128
    call mem_zero

    add x28, x28, #168
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// mlkem768_decaps(rdi=dk2400, rsi=ct1088, rdx=ss32_out)
// FIPS 203 Algorithm 18 (constant-time comparison + implicit rejection J(z||ct))
// ----------------------------------------------------------------------------
mlkem768_decaps:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack layout (1288 bytes: 48+8+1288 = 1344 = 16*84):
//   [rsp + 0..15]      : stack arg slots for keccak_2part
//   [rsp + 16..1103]   : ct_prime[1088]
//   [rsp + 1104..1167] : m_prime[32] || h[32]
//   [rsp + 1168..1231] : K_prime[32] || r_prime[32]
//   [rsp + 1232..1263] : K_bar[32]
//   [rsp + 1264]       : dk2400
//   [rsp + 1272]       : ct1088
//   [rsp + 1280]       : ss32_out
    sub x28, x28, #1288

    str x0, [x28, #1264]
    str x1, [x28, #1272]
    str x2, [x28, #1280]

// 1. m' = K-PKE.Decrypt(dk[0..1151], ct)
// rdi = dk, rsi = ct
    add x2, x28, #1104    // m_prime
    call kpke_decrypt

// 2. (K', r') = G(m' || h) where h = dk[2336..2367]
    add x0, x28, #1136
    ldr x1, [x28, #1264]
    add x1, x1, #2336
    mov w2, #32
    call mem_copy

    add x0, x28, #1104
    mov w1, #64
    add x2, x28, #1168    // K'[32] || r'[32]
    call sha3_512

// 3. K_bar = J(z || ct) = SHAKE256(dk[2368..2399] || ct[0..1087], 32)
    mov x14, #136    // rate = 136
    str x14, [x28]
    mov x14, #31    // dom = 0x1F
    str x14, [x28, #8]
    ldr x0, [x28, #1264]
    add x0, x0, #2368    // z (32B)
    mov w1, #32
    ldr x2, [x28, #1272]    // ct (1088B)
    mov w3, #1088
    add x4, x28, #1232    // K_bar (32B)
    mov w5, #32
    call keccak_2part

// 4. ct' = K-PKE.Encrypt(ek = dk[1152..2335], m', r')
    ldr x0, [x28, #1264]
    add x0, x0, #1152    // ek
    add x1, x28, #1104    // m'
    add x2, x28, #1200    // r'
    add x3, x28, #16    // ct'
    call kpke_encrypt

// 5. Constant-time compare ct[0..1087] vs ct'[0..1087] (136 qwords = 1088 bytes)
    ldr x1, [x28, #1272]    // ct
    add x0, x28, #16    // ct'
    mov w8, #0    // diff accumulator
    mov w3, #0
mlkem768_decaps.cmp_lp:
    ldr x2, [x1, x3, lsl #3]
    ldr x15, [x0, x3, lsl #3]
    eor x2, x2, x15
    orr x8, x8, x2
    add w3, w3, #1
    cmp w3, #136
    b.lo mlkem768_decaps.cmp_lp

// Constant-time mask: 0 if ct == ct', -1 if ct != ct'
    negs x8, x8    // CF = 1 iff rax != 0
    sbc x8, x8, x8    // rax = 0 (equal) or -1 (mismatch)

// ss[i] = K'[i] ^ (mask & (K'[i] ^ K_bar[i]))
    ldr x0, [x28, #1280]    // ss32_out
    mov w3, #0
mlkem768_decaps.sel_lp:
    add x16, x28, x3, lsl #3    // K'[i]
    ldr x4, [x16, #1168]
    add x16, x28, x3, lsl #3    // K_bar[i]
    ldr x5, [x16, #1232]
    eor x5, x5, x4
    and x5, x5, x8
    eor x4, x4, x5
    str x4, [x0, x3, lsl #3]
    add w3, w3, #1
    cmp w3, #4
    b.lo mlkem768_decaps.sel_lp

// Wipe sensitive stack buffers
    add x0, x28, #16
    mov w1, #1248
    call mem_zero

    add x28, x28, #1288
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

