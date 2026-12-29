// Translated from src/net/x509.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/x509.asm - Pure x86-64 NASM X.509 Certificate Verification & Crypto
// Implements:
//   - FIPS 180-4 SHA-384 (native 64-bit, 80 rounds, 128-byte blocks)
//   - Unified multi-limb Big-Integer & CIOS Montgomery engine (up to 4096-bit)
//   - RSA PKCS#1 v1.5 & RSA-PSS (SHA-256 / SHA-384, up to RSA-4096)
//   - ECDSA NIST P-256 (secp256r1) & P-384 (secp384r1) in Jacobian Montgomery coords
//   - ASN.1 DER TLV & X.509v3 parser (UTCTime/GeneralizedTime, SAN/CN, SPKI, BC)
//   - System Trust Store loader (/etc/ssl/certs/ca-certificates.crt, PEM Base64)
//   - RFC 6125 hostname/wildcard verification, chain verification, TLS 1.3 CertVerify
// Zero C, zero libc, zero external libraries. System V AMD64 ABI.

// ============================================================================
// Constants & Internal Struct Layouts
// ============================================================================

// TrustRoot struct (48 bytes)

// ASN.1 TLV struct (32 bytes)

// Signature algorithm IDs (X.509)

// Public key types

// Parsed X509Cert struct (208 bytes)

// Curve parameter struct (each field padded to 6 limbs = 48 bytes)

// ============================================================================
// Read-Only Data
// ============================================================================
.section .rodata, "a", %progbits
.balign 8

// FIPS 180-4 SHA-384 Initial Hash Values H0..H7
.balign 8
sha384_iv:
    .xword 0xcbbb9d5dc1059ed8, 0x629a292a367cd507
    .xword 0x9159015a3070dd17, 0x152fecd8f70e5939
    .xword 0x67332667ffc00b31, 0x8eb44a8768581511
    .xword 0xdb0c2e0d64f98fa7, 0x47b5481dbefa4fa4

// FIPS 180-4 SHA-384/512 Round Constants K[0..79]
.balign 8
sha384_k:
    .xword 0x428a2f98d728ae22, 0x7137449123ef65cd, 0xb5c0fbcfec4d3b2f, 0xe9b5dba58189dbbc
    .xword 0x3956c25bf348b538, 0x59f111f1b605d019, 0x923f82a4af194f9b, 0xab1c5ed5da6d8118
    .xword 0xd807aa98a3030242, 0x12835b0145706fbe, 0x243185be4ee4b28c, 0x550c7dc3d5ffb4e2
    .xword 0x72be5d74f27b896f, 0x80deb1fe3b1696b1, 0x9bdc06a725c71235, 0xc19bf174cf692694
    .xword 0xe49b69c19ef14ad2, 0xefbe4786384f25e3, 0xfc19dc68b8cd5b5, 0x240ca1cc77ac9c65
    .xword 0x2de92c6f592b0275, 0x4a7484aa6ea6e483, 0x5cb0a9dcbd41fbd4, 0x76f988da831153b5
    .xword 0x983e5152ee66dfab, 0xa831c66d2db43210, 0xb00327c898fb213f, 0xbf597fc7beef0ee4
    .xword 0xc6e00bf33da88fc2, 0xd5a79147930aa725, 0x6ca6351e003826f, 0x142929670a0e6e70
    .xword 0x27b70a8546d22ffc, 0x2e1b21385c26c926, 0x4d2c6dfc5ac42aed, 0x53380d139d95b3df
    .xword 0x650a73548baf63de, 0x766a0abb3c77b2a8, 0x81c2c92e47edaee6, 0x92722c851482353b
    .xword 0xa2bfe8a14cf10364, 0xa81a664bbc423001, 0xc24b8b70d0f89791, 0xc76c51a30654be30
    .xword 0xd192e819d6ef5218, 0xd69906245565a910, 0xf40e35855771202a, 0x106aa07032bbd1b8
    .xword 0x19a4c116b8d2d0c8, 0x1e376c085141ab53, 0x2748774cdf8eeb99, 0x34b0bcb5e19b48a8
    .xword 0x391c0cb3c5c95a63, 0x4ed8aa4ae3418acb, 0x5b9cca4f7763e373, 0x682e6ff3d6b2b8a3
    .xword 0x748f82ee5defb2fc, 0x78a5636f43172f60, 0x84c87814a1f0ab72, 0x8cc702081a6439ec
    .xword 0x90befffa23631e28, 0xa4506cebde82bde9, 0xbef9a3f7b2c67915, 0xc67178f2e372532b
    .xword 0xca273eceea26619c, 0xd186b8c721c0c207, 0xeada7dd6cde0eb1e, 0xf57d4f7fee6ed178
    .xword 0x6f067aa72176fba, 0xa637dc5a2c898a6, 0x113f9804bef90dae, 0x1b710b35131c471b
    .xword 0x28db77f523047d84, 0x32caab7b40c72493, 0x3c9ebe0a15c9bebc, 0x431d67c49c100d4c
    .xword 0x4cc5d4becb3e42b6, 0x597f299cfc657e2a, 0x5fcb6fab3ad6faec, 0x6c44198c4a475817

// NIST FIPS 186-4 P-256 (secp256r1) curve parameters (padded to 6 limbs)
.balign 8
curve_p256:
    .xword 4
// p
    .xword 0xffffffffffffffff, 0xffffffff, 0, 0xffffffff00000001, 0, 0
// n
    .xword 0xf3b9cac2fc632551, 0xbce6faada7179e84, 0xffffffffffffffff, 0xffffffff00000000, 0, 0
// b
    .xword 0x3bce3c3e27d2604b, 0x651d06b0cc53b0f6, 0xb3ebbd55769886bc, 0x5ac635d8aa3a93e7, 0, 0
// Gx
    .xword 0xf4a13945d898c296, 0x77037d812deb33a0, 0xf8bce6e563a440f2, 0x6b17d1f2e12c4247, 0, 0
// Gy
    .xword 0xcbb6406837bf51f5, 0x2bce33576b315ece, 0x8ee7eb4a7c0f9e16, 0x4fe342e2fe1a7f9b, 0, 0

// NIST FIPS 186-4 P-384 (secp384r1) curve parameters (6 limbs)
.balign 8
curve_p384:
    .xword 6
// p
    .xword 0xffffffff, 0xffffffff00000000, 0xfffffffffffffffe, 0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff
// n
    .xword 0xecec196accc52973, 0x581a0db248b0a77a, 0xc7634d81f4372ddf, 0xffffffffffffffff, 0xffffffffffffffff, 0xffffffffffffffff
// b
    .xword 0x2a85c8edd3ec2aef, 0xc656398d8a2ed19d, 0x314088f5013875a, 0x181d9c6efe814112, 0x988e056be3f82d19, 0xb3312fa7e23ee7e4
// Gx
    .xword 0x3a545e3872760ab7, 0x5502f25dbf55296c, 0x59f741e082542a38, 0x6e1d3b628ba79b98, 0x8eb1c71ef320ad74, 0xaa87ca22be8b0537
// Gy
    .xword 0x7a431d7c90ea0e5f, 0xa60b1ce1d7e819d, 0xe9da3113b5f0b8c0, 0xf8f41dbd289a147c, 0x5d9e98bf9292dc29, 0x3617de4a96262c6f

// DigestInfo DER prefixes (RFC 8017 Section 9.2)
pkcs1_prefix_sha256:
    .byte 48, 49, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 1, 5, 0, 4, 32
pkcs1_prefix_sha384:
    .byte 48, 65, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 2, 5, 0, 4, 48

// DER-encoded OID value bytes
oid_rsa_sha256:
    .byte 42, 134, 72, 134, 247, 13, 1, 1, 11    // 1.2.840.113549.1.1.11 (9)
oid_rsa_sha384:
    .byte 42, 134, 72, 134, 247, 13, 1, 1, 12    // 1.2.840.113549.1.1.12 (9)
oid_rsa_pss:
    .byte 42, 134, 72, 134, 247, 13, 1, 1, 10    // 1.2.840.113549.1.1.10 (9)
oid_rsa_enc:
    .byte 42, 134, 72, 134, 247, 13, 1, 1, 1    // 1.2.840.113549.1.1.1  (9)
oid_ecdsa_sha256:
    .byte 42, 134, 72, 206, 61, 4, 3, 2    // 1.2.840.10045.4.3.2   (8)
oid_ecdsa_sha384:
    .byte 42, 134, 72, 206, 61, 4, 3, 3    // 1.2.840.10045.4.3.3   (8)
oid_ec_pubkey:
    .byte 42, 134, 72, 206, 61, 2, 1    // 1.2.840.10045.2.1     (7)
oid_prime256v1:
    .byte 42, 134, 72, 206, 61, 3, 1, 7    // 1.2.840.10045.3.1.7   (8)
oid_secp384r1:
    .byte 43, 129, 4, 0, 34    // 1.3.132.0.34          (5)
oid_sha256:
    .byte 96, 134, 72, 1, 101, 3, 4, 2, 1    // 2.16.840.1.101.3.4.2.1 (9)
oid_sha384:
    .byte 96, 134, 72, 1, 101, 3, 4, 2, 2    // 2.16.840.1.101.3.4.2.2 (9)
oid_san:
    .byte 85, 29, 17    // 2.5.29.17             (3)
oid_bc:
    .byte 85, 29, 19    // 2.5.29.19             (3)
oid_cn:
    .byte 85, 4, 3    // 2.5.4.3               (3)

// System trust store path & PEM markers
ca_bundle_path:
    .ascii "/etc/ssl/certs/ca-certificates.crt"
    .byte 0
pem_begin_cert:
    .ascii "-----BEGIN CERTIFICATE-----"
pem_end_cert:
    .ascii "-----END CERTIFICATE-----"

// TLS 1.3 CertificateVerify context string (33 bytes) + NUL (1 byte)
tls13_cv_ctx:
    .ascii "TLS 1.3, server CertificateVerify"
    .byte 0

// ============================================================================
// BSS State (Fail-Closed Default + Cached Trust Store)
// ============================================================================
.section .bss, "aw", %nobits
.balign 8
.balign 8
.global g_tls_insecure
g_tls_insecure:
    .skip 4    // 0 = FAIL CLOSED (default), 1 = --insecure
g_trust_loaded:
    .skip 4    // 0 = not loaded, 1 = loaded
g_trust_count:
    .skip 4    // number of root CAs indexed (0..256)
g_trust_pad:
    .skip 4
g_trust_der_arena:
    .skip 8    // mmap'd DER arena pointer
g_trust_roots:
    .skip 12288

// ============================================================================
// Code Section
// ============================================================================
.section .text, "ax", %progbits
.balign 16

.global sha384_oneshot
.global x509_load_trust_store
.global x509_verify_chain
.global x509_verify_tls_cert_verify

// ============================================================================
// SECTION 1: SHA-384 (FIPS 180-4) - Native 64-bit x86-64
// ============================================================================

// Internal: sha384_compress(rdi=state_q8, rsi=block128)
sha384_compress:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #648    // W[80] (640B) + saved state_ptr (8B); 8+48+648 = 704 (16B aligned)
    str x0, [x28, #640]

// Load W[0..15] big-endian
    mov w3, #0
sha384_compress.load_w:
    ldr x8, [x1, x3, lsl #3]
    rev x8, x8
    str x8, [x28, x3, lsl #3]
    add w3, w3, #1
    cmp w3, #16
    b.lo sha384_compress.load_w

// Expand W[16..79]
sha384_compress.expand_w:
// s0 = ror(W[i-15],1) ^ ror(W[i-15],8) ^ shr(W[i-15],7)
    add x16, x28, x3, lsl #3
    ldr x8, [x16, #-120]
    mov x2, x8
    mov x19, x8
    ror x8, x8, #1
    ror x2, x2, #8
    lsr x19, x19, #7
    eor x8, x8, x2
    eor x8, x8, x19

// s1 = ror(W[i-2],19) ^ ror(W[i-2],61) ^ shr(W[i-2],6)
    add x16, x28, x3, lsl #3
    ldr x2, [x16, #-16]
    mov x19, x2
    mov x20, x2
    ror x2, x2, #19
    ror x19, x19, #61
    lsr x20, x20, #6
    eor x2, x2, x19
    eor x2, x2, x20

    add x16, x28, x3, lsl #3
    ldr x15, [x16, #-128]
    add x8, x8, x15
    add x16, x28, x3, lsl #3
    ldr x15, [x16, #-56]
    add x8, x8, x15
    add x8, x8, x2
    str x8, [x28, x3, lsl #3]
    add w3, w3, #1
    cmp w3, #80
    b.lo sha384_compress.expand_w

// Working registers: r8=a, r9=b, r10=c, r11=d, r12=e, r13=f, r14=g, r15=h
    ldr x4, [x0]
    ldr x5, [x0, #8]
    ldr x9, [x0, #16]
    ldr x10, [x0, #24]
    ldr x21, [x0, #32]
    ldr x22, [x0, #40]
    ldr x23, [x0, #48]
    ldr x24, [x0, #56]

    adrp x20, sha384_k
    add x20, x20, :lo12:sha384_k
    mov w3, #0
sha384_compress.round:
// S1 = ror(e,14) ^ ror(e,18) ^ ror(e,41)
    mov x8, x21
    mov x2, x21
    mov x19, x21
    ror x8, x8, #14
    ror x2, x2, #18
    ror x19, x19, #41
    eor x8, x8, x2
    eor x8, x8, x19

// ch = ((f ^ g) & e) ^ g
    mov x2, x22
    eor x2, x2, x23
    and x2, x2, x21
    eor x2, x2, x23

// temp1 (rbx) = h + S1 + ch + K[i] + W[i]
    add x19, x24, x8
    add x19, x19, x2
    ldr x15, [x20, x3, lsl #3]
    add x19, x19, x15
    ldr x15, [x28, x3, lsl #3]
    add x19, x19, x15

// S0 = ror(a,28) ^ ror(a,34) ^ ror(a,39)
    mov x8, x4
    mov x2, x4
    mov x1, x4
    ror x8, x8, #28
    ror x2, x2, #34
    ror x1, x1, #39
    eor x8, x8, x2
    eor x8, x8, x1

// maj = (a & b) | (c & (a | b))
    mov x2, x4
    orr x2, x2, x5
    and x2, x2, x9
    mov x1, x4
    and x1, x1, x5
    orr x2, x2, x1

// temp2 (rax) = S0 + maj
    add x8, x8, x2

    mov x24, x23    // h = g
    mov x23, x22    // g = f
    mov x22, x21    // f = e
    add x21, x10, x19    // e = d + temp1
    mov x10, x9    // d = c
    mov x9, x5    // c = b
    mov x5, x4    // b = a
    add x4, x19, x8    // a = temp1 + temp2

    add w3, w3, #1
    cmp w3, #80
    b.lo sha384_compress.round

    ldr x0, [x28, #640]
    ldr x14, [x0]
    add x14, x14, x4
    str x14, [x0]
    ldr x14, [x0, #8]
    add x14, x14, x5
    str x14, [x0, #8]
    ldr x14, [x0, #16]
    add x14, x14, x9
    str x14, [x0, #16]
    ldr x14, [x0, #24]
    add x14, x14, x10
    str x14, [x0, #24]
    ldr x14, [x0, #32]
    add x14, x14, x21
    str x14, [x0, #32]
    ldr x14, [x0, #40]
    add x14, x14, x22
    str x14, [x0, #40]
    ldr x14, [x0, #48]
    add x14, x14, x23
    str x14, [x0, #48]
    ldr x14, [x0, #56]
    add x14, x14, x24
    str x14, [x0, #56]

    add x28, x28, #648
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// sha384_oneshot(rdi=data, rsi=len, rdx=out48)
sha384_oneshot:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #208    // [0..63] H[8], [64..191] blk[128], 8+40+208=256 (16B aligned)
    mov x21, x0    // data
    mov x22, x1    // remaining len
    mov x23, x1    // total len
    mov x24, x2    // out48

// Copy IV to H[0..7]
    mov x0, x28
    adrp x1, sha384_iv
    add x1, x1, :lo12:sha384_iv
    mov w2, #64
    call mem_copy

// Process full 128-byte blocks directly
sha384_oneshot.full:
    cmp x22, #128
    b.lo sha384_oneshot.tail
    mov x0, x28
    mov x1, x21
    call sha384_compress
    add x21, x21, #128
    sub x22, x22, #128
    b sha384_oneshot.full

sha384_oneshot.tail:
// Zero 128-byte scratch block and copy remaining bytes
    add x0, x28, #64
    mov w1, #128
    call mem_zero
    cbz x22, sha384_oneshot.put80
    add x0, x28, #64
    mov x1, x21
    mov x2, x22
    call mem_copy
sha384_oneshot.put80:
    mov w14, #128
    add x16, x28, x22
    strb w14, [x16, #64]
    add x22, x22, #1
    cmp x22, #112
    b.ls sha384_oneshot.put_len
// Overflow into second final block
    mov x0, x28
    add x1, x28, #64
    call sha384_compress
    add x0, x28, #64
    mov w1, #128
    call mem_zero
sha384_oneshot.put_len:
// 128-bit big-endian bit length at [blk + 112 .. 127]
    mov x8, x23
    lsr x8, x8, #61
    rev x8, x8
    str x8, [x28, #176]
    mov x8, x23
    lsl x8, x8, #3
    rev x8, x8
    str x8, [x28, #184]

    mov x0, x28
    add x1, x28, #64
    call sha384_compress

// Serialize H[0..5] (48 bytes) big-endian
    mov w3, #0
sha384_oneshot.out_loop:
    ldr x8, [x28, x3, lsl #3]
    rev x8, x8
    str x8, [x24, x3, lsl #3]
    add w3, w3, #1
    cmp w3, #6
    b.lo sha384_oneshot.out_loop

    add x28, x28, #208
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// SECTION 2: Unified Multi-Limb Big-Integer & Montgomery Engine (<= 4096-bit)
// Little-endian array of uint64 limbs (1 <= n <= 64).
// ============================================================================

// bn_from_be(rdi=dst, rsi=src_be, rdx=src_len, rcx=n_limbs) -> rax (0 ok, -1 overflow)
bn_from_be:
// Strip leading zero bytes
bn_from_be.strip:
    cbz x2, bn_from_be.stripped
    ldrb w14, [x1]
    cbnz w14, bn_from_be.stripped
    add x1, x1, #1
    sub x2, x2, #1
    b bn_from_be.strip
bn_from_be.stripped:
    mov x8, x3
    lsl x8, x8, #3    // max_bytes = n_limbs * 8
    cmp x2, x8
    b.hi bn_from_be.overflow
// Zero dst[0..n_limbs-1]
    stp x1, x0, [x28, #-16]!
    str x2, [x28, #-8]!
    mov x4, x3
    mov w8, #0
bn_from_be.zloop:
    str x8, [x0]
    add x0, x0, #8
    subs x4, x4, #1
    b.ne bn_from_be.zloop
    ldp x2, x1, [x28], #16
    ldr x0, [x28], #8
// Copy big-endian bytes right-to-left into little-endian dst
    mov w4, #0    // k = 0
bn_from_be.cloop:
    cmp x4, x2
    b.hs bn_from_be.ok
    mov x8, x2
    sub x8, x8, #1
    sub x8, x8, x4
    ldrb w14, [x1, x8]
    bfi x8, x14, #0, #8
    strb w8, [x0, x4]
    add x4, x4, #1
    b bn_from_be.cloop
bn_from_be.ok:
    mov w8, #0
    return
bn_from_be.overflow:
    mov x8, #-1
    return

// bn_to_be(rdi=dst_be, rsi=dst_len, rdx=src_limbs, rcx=n_limbs)
bn_to_be:
    stp x1, x0, [x28, #-16]!
    stp x3, x2, [x28, #-16]!
// Zero dst_be[0..dst_len-1]
    mov x4, x1
    mov w8, #0
bn_to_be.zloop:
    cbz x4, bn_to_be.zdone
    strb w8, [x0]
    add x0, x0, #1
    sub x4, x4, #1
    b bn_to_be.zloop
bn_to_be.zdone:
    ldp x3, x2, [x28], #16
    ldp x1, x0, [x28], #16
    lsl x3, x3, #3    // max_src_bytes
    mov x4, x1
    cmp x4, x3
    b.ls bn_to_be.cnt_ok
    mov x4, x3
bn_to_be.cnt_ok:
    mov w5, #0    // k = 0
bn_to_be.cloop:
    cmp x5, x4
    b.hs bn_to_be.done
    ldrb w14, [x2, x5]
    bfi x8, x14, #0, #8
    mov x9, x1
    sub x9, x9, #1
    sub x9, x9, x5
    strb w8, [x0, x9]
    add x5, x5, #1
    b bn_to_be.cloop
bn_to_be.done:
    return

// bn_cmp(rdi=a, rsi=b, rdx=n_limbs) -> rax (-1 if a<b, 0 if a==b, 1 if a>b)
bn_cmp:
    mov x3, x2
bn_cmp.loop:
    cbz x3, bn_cmp.eq
    sub x3, x3, #1
    ldr x8, [x0, x3, lsl #3]
    ldr x15, [x1, x3, lsl #3]
    cmp x8, x15
    b.hi bn_cmp.gt
    b.lo bn_cmp.lt
    b bn_cmp.loop
bn_cmp.eq:
    mov w8, #0
    return
bn_cmp.gt:
    mov w8, #1
    return
bn_cmp.lt:
    mov x8, #-1
    return

// bn_is_zero(rdi=a, rsi=n_limbs) -> rax (1 if zero, 0 if nonzero)
bn_is_zero:
    mov w8, #0
    mov w3, #0
bn_is_zero.loop:
    cmp x3, x1
    b.hs bn_is_zero.done
    ldr x15, [x0, x3, lsl #3]
    orr x8, x8, x15
    add x3, x3, #1
    b bn_is_zero.loop
bn_is_zero.done:
    cmp x8, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return

// bn_sub_raw(rdi=out, rsi=a, rdx=b, rcx=n_limbs) -> rax (borrow 0 or 1)
bn_sub_raw:
    mov w4, #0
    cmp wzr, wzr
bn_sub_raw.loop:
    ldr x8, [x1, x4, lsl #3]
    ldr x15, [x2, x4, lsl #3]
    sbcs x8, x8, x15
    str x8, [x0, x4, lsl #3]
    add x4, x4, #1
    cset w15, cs
    subs x3, x3, #1
    mrs x11, nzcv
    bfi x11, x15, #29, #1
    msr nzcv, x11
    b.ne bn_sub_raw.loop
    cset w12, lo
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return

// bn_add_mod(rdi=out, rsi=a, rdx=b, rcx=m, r8=n_limbs)
// Computes out = (a + b) mod m (inputs < m). Alias-safe.
bn_add_mod:
    stp x21, x19, [x28, #-16]!
    mov x19, x3    // m
    mov x21, x4    // n
    mov w5, #0
    cmn wzr, wzr
bn_add_mod.add_loop:
    ldr x8, [x1, x5, lsl #3]
    ldr x15, [x2, x5, lsl #3]
    adcs x8, x8, x15
    str x8, [x0, x5, lsl #3]
    add x5, x5, #1
    cset w15, cs
    subs x4, x4, #1
    mrs x11, nzcv
    bfi x11, x15, #29, #1
    msr nzcv, x11
    b.ne bn_add_mod.add_loop
    cset w12, cs    // carry
    bfi x9, x12, #0, #8
    and w14, w9, #0xff
    cbnz w14, bn_add_mod.do_sub
// Compare out vs m
    mov x5, x21
bn_add_mod.cmp_loop:
    sub x5, x5, #1
    ldr x8, [x0, x5, lsl #3]
    ldr x15, [x19, x5, lsl #3]
    cmp x8, x15
    b.hi bn_add_mod.do_sub
    b.lo bn_add_mod.done
    cbnz x5, bn_add_mod.cmp_loop
bn_add_mod.do_sub:
    mov w5, #0
    mov x4, x21
    cmp wzr, wzr
bn_add_mod.sub_loop:
    ldr x8, [x0, x5, lsl #3]
    ldr x15, [x19, x5, lsl #3]
    sbcs x8, x8, x15
    str x8, [x0, x5, lsl #3]
    add x5, x5, #1
    cset w15, cs
    subs x4, x4, #1
    mrs x11, nzcv
    bfi x11, x15, #29, #1
    msr nzcv, x11
    b.ne bn_add_mod.sub_loop
bn_add_mod.done:
    ldp x21, x19, [x28], #16
    return

// bn_sub_mod(rdi=out, rsi=a, rdx=b, rcx=m, r8=n_limbs)
// Computes out = (a - b) mod m (inputs < m). Alias-safe.
bn_sub_mod:
    stp x21, x19, [x28, #-16]!
    mov x19, x3    // m
    mov x21, x4    // n
    mov w5, #0
    cmp wzr, wzr
bn_sub_mod.sub_loop:
    ldr x8, [x1, x5, lsl #3]
    ldr x15, [x2, x5, lsl #3]
    sbcs x8, x8, x15
    str x8, [x0, x5, lsl #3]
    add x5, x5, #1
    cset w15, cs
    subs x4, x4, #1
    mrs x11, nzcv
    bfi x11, x15, #29, #1
    msr nzcv, x11
    b.ne bn_sub_mod.sub_loop
    b.hs bn_sub_mod.done
    mov w5, #0
    mov x4, x21
    cmn wzr, wzr
bn_sub_mod.add_loop:
    ldr x8, [x0, x5, lsl #3]
    ldr x15, [x19, x5, lsl #3]
    adcs x8, x8, x15
    str x8, [x0, x5, lsl #3]
    add x5, x5, #1
    cset w15, cs
    subs x4, x4, #1
    mrs x11, nzcv
    bfi x11, x15, #29, #1
    msr nzcv, x11
    b.ne bn_sub_mod.add_loop
bn_sub_mod.done:
    ldp x21, x19, [x28], #16
    return

// bn_mont_n0inv(rdi=m0) -> rax = -m0^{-1} mod 2^64 (m0 must be odd)
bn_mont_n0inv:
    mov w8, #1
    mov w3, #6
bn_mont_n0inv.loop:
    mov x2, x0
    mul x2, x8, x2    // m0 * x
    mov w4, #2
    sub x4, x4, x2    // 2 - m0 * x
    mul x8, x4, x8    // x = x * (2 - m0 * x)
    subs w3, w3, #1
    b.ne bn_mont_n0inv.loop
    neg x8, x8
    return

// bn_mont_mul(rdi=out, rsi=a, rdx=b, rcx=m, r8=n_limbs, r9=n0inv)
// CIOS Montgomery multiplication: out = a * b * R^{-1} mod m. Alias-safe.
bn_mont_mul:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack: T[66] = 528 bytes + saved args (48 bytes) = 576 bytes; 8+48+576 = 632 -> 584B (640=16*40)
    sub x28, x28, #584
// [rsp + 0..527]  : T[0..65]
// [rsp + 528]     : out
// [rsp + 536]     : a
// [rsp + 544]     : b
// [rsp + 552]     : m
// [rsp + 560]     : n_limbs
// [rsp + 568]     : n0inv
    str x0, [x28, #528]
    str x1, [x28, #536]
    str x2, [x28, #544]
    str x3, [x28, #552]
    str x4, [x28, #560]
    str x5, [x28, #568]

// Zero T[0 .. n+1]
    add x3, x4, #2
    mov w8, #0
    mov w9, #0
bn_mont_mul.zloop:
    str x8, [x28, x9, lsl #3]
    add x9, x9, #1
    subs x3, x3, #1
    b.ne bn_mont_mul.zloop

    mov w23, #0    // i = 0
    ldr x24, [x28, #560]    // n
bn_mont_mul.outer:
    cmp x23, x24
    b.hs bn_mont_mul.outer_done

// Step 1: T += a[i] * b[0..n-1]
    ldr x8, [x28, #536]
    ldr x21, [x8, x23, lsl #3]    // r12 = a[i]
    ldr x20, [x28, #544]    // rbp = b
    mov w22, #0    // carry = 0
    mov w19, #0    // j = 0
bn_mont_mul.mul_loop:
    mov x8, x21
    ldr x14, [x20, x19, lsl #3]    // rdx:rax = a[i] * b[j]
    umulh x12, x8, x14
    mul x8, x8, x14
    mov x2, x12
    adds x8, x8, x22
    adc x2, x2, xzr
    ldr x15, [x28, x19, lsl #3]
    adds x8, x8, x15
    adc x2, x2, xzr
    str x8, [x28, x19, lsl #3]
    mov x22, x2
    add x19, x19, #1
    cmp x19, x24
    b.lo bn_mont_mul.mul_loop

    ldr x14, [x28, x24, lsl #3]
    adds x14, x14, x22
    str x14, [x28, x24, lsl #3]
    add x16, x28, x24, lsl #3
    ldr x14, [x16, #8]
    adc x14, x14, xzr
    str x14, [x16, #8]

// Step 2: Montgomery reduction: u = T[0] * n0inv mod 2^64
    ldr x21, [x28]
    ldr x14, [x28, #568]    // r12 = u
    mul x21, x14, x21
    ldr x20, [x28, #552]    // rbp = m

// j = 0: (u * m[0] + T[0]) >> 64 -> carry
    mov x8, x21
    ldr x14, [x20]
    umulh x12, x8, x14
    mul x8, x8, x14
    mov x2, x12
    ldr x15, [x28]
    adds x8, x8, x15
    adc x2, x2, xzr
    mov x22, x2    // carry

    mov w19, #1    // j = 1
bn_mont_mul.red_loop:
    cmp x19, x24
    b.hs bn_mont_mul.red_tail
    mov x8, x21
    ldr x14, [x20, x19, lsl #3]
    umulh x12, x8, x14
    mul x8, x8, x14
    mov x2, x12
    adds x8, x8, x22
    adc x2, x2, xzr
    ldr x15, [x28, x19, lsl #3]
    adds x8, x8, x15
    adc x2, x2, xzr
    add x16, x28, x19, lsl #3    // T[j-1] = lo
    str x8, [x16, #-8]
    mov x22, x2
    add x19, x19, #1
    b bn_mont_mul.red_loop

bn_mont_mul.red_tail:
    ldr x8, [x28, x24, lsl #3]
    adds x8, x8, x22
    add x16, x28, x24, lsl #3    // T[n-1] = T[n] + carry
    str x8, [x16, #-8]
    add x16, x28, x24, lsl #3
    ldr x8, [x16, #8]
    adc x8, x8, xzr
    str x8, [x28, x24, lsl #3]    // T[n] = T[n+1] + cf
    add x16, x28, x24, lsl #3
    str xzr, [x16, #8]

    add x23, x23, #1
    b bn_mont_mul.outer

bn_mont_mul.outer_done:
// Conditional subtract m if T[n] != 0 or T[0..n-1] >= m
    ldr x20, [x28, #552]    // m
    ldr x14, [x28, x24, lsl #3]
    cbnz x14, bn_mont_mul.do_sub
    mov x19, x24
bn_mont_mul.cmp_loop:
    sub x19, x19, #1
    ldr x8, [x28, x19, lsl #3]
    ldr x15, [x20, x19, lsl #3]
    cmp x8, x15
    b.hi bn_mont_mul.do_sub
    b.lo bn_mont_mul.copy_out
    cbnz x19, bn_mont_mul.cmp_loop
bn_mont_mul.do_sub:
    mov w19, #0
    mov x3, x24
    cmp wzr, wzr
bn_mont_mul.sub_loop:
    ldr x8, [x28, x19, lsl #3]
    ldr x15, [x20, x19, lsl #3]
    sbcs x8, x8, x15
    str x8, [x28, x19, lsl #3]
    add x19, x19, #1
    cset w15, cs
    subs x3, x3, #1
    mrs x11, nzcv
    bfi x11, x15, #29, #1
    msr nzcv, x11
    b.ne bn_mont_mul.sub_loop

bn_mont_mul.copy_out:
    ldr x0, [x28, #528]
    mov w19, #0
bn_mont_mul.cloop:
    ldr x8, [x28, x19, lsl #3]
    str x8, [x0, x19, lsl #3]
    add x19, x19, #1
    cmp x19, x24
    b.lo bn_mont_mul.cloop

    add x28, x28, #584
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// bn_mont_r2(rdi=out_r2, rsi=m, rdx=n_limbs)
// Computes R^2 mod m = 2^(128*n_limbs) mod m via modular doubling.
bn_mont_r2:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // out
    mov x21, x1    // m
    mov x22, x2    // n

// out = 1
    mov w8, #0
    mov w3, #0
bn_mont_r2.zloop:
    str x8, [x19, x3, lsl #3]
    add x3, x3, #1
    cmp x3, x22
    b.lo bn_mont_r2.zloop
    mov x14, #1
    str x14, [x19]

// Double 128 * n times mod m
    mov x23, x22
    lsl x23, x23, #7    // 128 * n
bn_mont_r2.dbl_loop:
// Shift left 1 bit
    mov w3, #0
    mov x2, x22
    cmn wzr, wzr
bn_mont_r2.shl_loop:
    ldr x14, [x19, x3, lsl #3]
    adcs x14, x14, x14
    str x14, [x19, x3, lsl #3]
    add x3, x3, #1
    cset w15, cs
    subs x2, x2, #1
    mrs x11, nzcv
    bfi x11, x15, #29, #1
    msr nzcv, x11
    b.ne bn_mont_r2.shl_loop
    b.cs bn_mont_r2.sub_m
// Compare out vs m
    mov x3, x22
bn_mont_r2.cmp_loop:
    sub x3, x3, #1
    ldr x8, [x19, x3, lsl #3]
    ldr x15, [x21, x3, lsl #3]
    cmp x8, x15
    b.hi bn_mont_r2.sub_m
    b.lo bn_mont_r2.next
    cbnz x3, bn_mont_r2.cmp_loop
bn_mont_r2.sub_m:
    mov w3, #0
    mov x2, x22
    cmp wzr, wzr
bn_mont_r2.sub_loop:
    ldr x8, [x19, x3, lsl #3]
    ldr x15, [x21, x3, lsl #3]
    sbcs x8, x8, x15
    str x8, [x19, x3, lsl #3]
    add x3, x3, #1
    cset w15, cs
    subs x2, x2, #1
    mrs x11, nzcv
    bfi x11, x15, #29, #1
    msr nzcv, x11
    b.ne bn_mont_r2.sub_loop
bn_mont_r2.next:
    subs x23, x23, #1
    b.ne bn_mont_r2.dbl_loop

    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// bn_mont_exp(rdi=out, rsi=base, rdx=exp, rcx=exp_limbs, r8=m, r9=n_limbs)
// Computes out = base^exp mod m (base < m, m odd). Alias-safe.
bn_mont_exp:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack: r2[512] + base_m[512] + acc[512] + one[512] + locals(56) = 2104B (8+48+2104=2160=16*135)
    sub x28, x28, #2104
// [rsp + 0..511]    : r2
// [rsp + 512..1023] : base_m
// [rsp + 1024..1535]: acc
// [rsp + 1536..2047]: one
// [rsp + 2048]      : out
// [rsp + 2056]      : exp
// [rsp + 2064]      : exp_limbs
// [rsp + 2072]      : m
// [rsp + 2080]      : n_limbs
// [rsp + 2088]      : n0inv
    str x0, [x28, #2048]
    str x2, [x28, #2056]
    str x3, [x28, #2064]
    str x4, [x28, #2072]
    str x5, [x28, #2080]
    mov x21, x1    // base
    mov x22, x4    // m
    mov x23, x5    // n

// n0inv = bn_mont_n0inv(m[0])
    ldr x0, [x22]
    call bn_mont_n0inv
    mov x24, x8
    str x24, [x28, #2088]

// r2 = bn_mont_r2(r2, m, n)
    mov x0, x28
    mov x1, x22
    mov x2, x23
    call bn_mont_r2

// one = {1, 0, ...}
    add x0, x28, #1536
    mov x1, x23
    lsl x1, x1, #3
    call mem_zero
    mov x14, #1
    str x14, [x28, #1536]

// base_m = mont_mul(base, r2)
    add x0, x28, #512
    mov x1, x21
    mov x2, x28
    mov x3, x22
    mov x4, x23
    mov x5, x24
    call bn_mont_mul

// acc = mont_mul(one, r2)
    add x0, x28, #1024
    add x1, x28, #1536
    mov x2, x28
    mov x3, x22
    mov x4, x23
    mov x5, x24
    call bn_mont_mul

// Find highest set bit in exp[0..exp_limbs-1]
    ldr x19, [x28, #2064]    // limb idx
    ldr x20, [x28, #2056]    // exp
bn_mont_exp.find_top_limb:
    cbz x19, bn_mont_exp.exp_zero
    sub x19, x19, #1
    ldr x8, [x20, x19, lsl #3]
    cbz x8, bn_mont_exp.find_top_limb

    clz x21, x8    // highest bit in limb rbx (0..63)
    eor x21, x21, #63
// Binary square-and-multiply from (rbx, r12) down to (0, 0)
bn_mont_exp.bit_loop:
// acc = mont_mul(acc, acc)
    add x0, x28, #1024
    add x1, x28, #1024
    add x2, x28, #1024
    mov x3, x22
    mov x4, x23
    mov x5, x24
    call bn_mont_mul

// Test bit r12 of exp[rbx]
    ldr x8, [x20, x19, lsl #3]
    lsr x15, x8, x21
    and w15, w15, #1
    negs wzr, w15
    b.hs bn_mont_exp.next_bit

// acc = mont_mul(acc, base_m)
    add x0, x28, #1024
    add x1, x28, #1024
    add x2, x28, #512
    mov x3, x22
    mov x4, x23
    mov x5, x24
    call bn_mont_mul

bn_mont_exp.next_bit:
    subs x21, x21, #1
    b.pl bn_mont_exp.bit_loop
    mov w21, #63
    subs x19, x19, #1
    b.pl bn_mont_exp.bit_loop

bn_mont_exp.exp_zero:
// Convert out of Montgomery form: out = mont_mul(acc, one)
    ldr x0, [x28, #2048]
    add x1, x28, #1024
    add x2, x28, #1536
    mov x3, x22
    mov x4, x23
    mov x5, x24
    call bn_mont_mul

    add x28, x28, #2104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 3: Elliptic Curve P-256 & P-384 (Jacobian Montgomery) & ECDSA Verify
// Jacobian point layout: 144 bytes = X[48] || Y[48] || Z[48] (each <= 6 limbs)
// ============================================================================

// Internal: ec_double(rdi=out_pt, rsi=in_pt, rdx=p, rcx=n_limbs, r8=n0inv)
// Computes 2*P in Jacobian Montgomery form for y^2 = x^3 - 3x + b (mod p).
ec_double:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack: 9 temporaries * 48B = 432B + locals (32B) = 464B + 8B align = 472B (8+48+472=528=16*33)
    sub x28, x28, #472
// [rsp + 0]   : delta  (Z^2)
// [rsp + 48]  : gamma  (Y^2)
// [rsp + 96]  : beta   (X * gamma)
// [rsp + 144] : alpha  (3*(X-delta)*(X+delta))
// [rsp + 192] : t1
// [rsp + 240] : t2
// [rsp + 288] : x3
// [rsp + 336] : y3
// [rsp + 384] : z3
// [rsp + 432] : out_pt
    str x0, [x28, #432]
    mov x20, x1    // in_pt (X=+0, Y=+48, Z=+96)
    mov x21, x2    // p
    mov x22, x3    // n_limbs
    mov x23, x4    // n0inv

// If Z == 0 or Y == 0 -> return infinity (0, 0, 0)
    add x0, x20, #96
    mov x1, x22
    call bn_is_zero
    cbnz w8, ec_double.ret_inf
    add x0, x20, #48
    mov x1, x22
    call bn_is_zero
    cbnz w8, ec_double.ret_inf

// delta = Z^2
    mov x0, x28
    add x1, x20, #96
    add x2, x20, #96
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

// gamma = Y^2
    add x0, x28, #48
    add x1, x20, #48
    add x2, x20, #48
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

// beta = X * gamma
    add x0, x28, #96
    mov x1, x20
    add x2, x28, #48
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

// t1 = X - delta; t2 = X + delta; alpha = 3 * t1 * t2
    add x0, x28, #192
    mov x1, x20
    mov x2, x28
    mov x3, x21
    mov x4, x22
    call bn_sub_mod

    add x0, x28, #240
    mov x1, x20
    mov x2, x28
    mov x3, x21
    mov x4, x22
    call bn_add_mod

    add x0, x28, #144
    add x1, x28, #192
    add x2, x28, #240
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul    // alpha = t1 * t2

    add x0, x28, #192
    add x1, x28, #144
    add x2, x28, #144
    mov x3, x21
    mov x4, x22
    call bn_add_mod    // t1 = 2 * alpha

    add x0, x28, #144
    add x1, x28, #192
    add x2, x28, #144
    mov x3, x21
    mov x4, x22
    call bn_add_mod    // alpha = 3 * (X - delta) * (X + delta)

// t1 = 4 * beta, t2 = 8 * beta
    add x0, x28, #192
    add x1, x28, #96
    add x2, x28, #96
    mov x3, x21
    mov x4, x22
    call bn_add_mod    // 2*beta
    add x0, x28, #192
    add x1, x28, #192
    add x2, x28, #192
    mov x3, x21
    mov x4, x22
    call bn_add_mod    // t1 = 4*beta
    add x0, x28, #240
    add x1, x28, #192
    add x2, x28, #192
    mov x3, x21
    mov x4, x22
    call bn_add_mod    // t2 = 8*beta

// x3 = alpha^2 - 8*beta
    add x0, x28, #288
    add x1, x28, #144
    add x2, x28, #144
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul
    add x0, x28, #288
    add x1, x28, #288
    add x2, x28, #240
    mov x3, x21
    mov x4, x22
    call bn_sub_mod

// z3 = 2 * Y * Z
    add x0, x28, #384
    add x1, x20, #48
    add x2, x20, #96
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul
    add x0, x28, #384
    add x1, x28, #384
    add x2, x28, #384
    mov x3, x21
    mov x4, x22
    call bn_add_mod

// y3 = alpha * (4*beta - x3) - 8 * gamma^2
// t1 currently holds 4*beta
    add x0, x28, #192
    add x1, x28, #192
    add x2, x28, #288
    mov x3, x21
    mov x4, x22
    call bn_sub_mod    // t1 = 4*beta - x3

    add x0, x28, #336
    add x1, x28, #144
    add x2, x28, #192
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul    // y3 = alpha * (4*beta - x3)

    add x0, x28, #240
    add x1, x28, #48
    add x2, x28, #48
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul    // t2 = gamma^2
// 8 * gamma^2 (3 doublings)
    mov w19, #3
ec_double.mul8:
    add x0, x28, #240
    add x1, x28, #240
    add x2, x28, #240
    mov x3, x21
    mov x4, x22
    call bn_add_mod
    subs w19, w19, #1
    b.ne ec_double.mul8

    add x0, x28, #336
    add x1, x28, #336
    add x2, x28, #240
    mov x3, x21
    mov x4, x22
    call bn_sub_mod

// Copy (x3, y3, z3) to out_pt
    ldr x0, [x28, #432]
    add x1, x28, #288
    mov w2, #144
    call mem_copy
    b ec_double.done

ec_double.ret_inf:
    ldr x0, [x28, #432]
    mov w1, #144
    call mem_zero
ec_double.done:
    add x28, x28, #472
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: ec_add(rdi=out_pt, rsi=P, rdx=Q, rcx=p, r8=n_limbs, r9=n0inv)
// Computes P + Q in Jacobian Montgomery form. Alias-safe.
ec_add:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack: 15 temporaries * 48B = 720B + 32B locals = 752B -> 760B (8+48+760=816=16*51)
    sub x28, x28, #760
// [0]   Z1Z1    [48]  Z2Z2    [96]  U1     [144] U2
// [192] S1      [240] S2      [288] H      [336] R
// [384] H2      [432] H3      [480] U1H2   [528] t1
// [576] x3      [624] y3      [672] z3
// [720] out_pt  [728] P       [736] Q
    str x0, [x28, #720]
    str x1, [x28, #728]
    str x2, [x28, #736]
    mov x21, x3    // p
    mov x22, x4    // n_limbs
    mov x23, x5    // n0inv

// If P.Z == 0 -> return Q
    add x0, x1, #96
    mov x1, x22
    call bn_is_zero
    cbz w8, ec_add.chk_q_inf
    ldr x0, [x28, #720]
    ldr x1, [x28, #736]
    mov w2, #144
    call mem_copy
    b ec_add.done

ec_add.chk_q_inf:
    ldr x0, [x28, #736]
    add x0, x0, #96
    mov x1, x22
    call bn_is_zero
    cbz w8, ec_add.both_valid
    ldr x0, [x28, #720]
    ldr x1, [x28, #728]
    mov w2, #144
    call mem_copy
    b ec_add.done

ec_add.both_valid:
    ldr x19, [x28, #728]    // P
    ldr x20, [x28, #736]    // Q

// Z1Z1 = Z1^2, Z2Z2 = Z2^2
    mov x0, x28
    add x1, x19, #96
    add x2, x19, #96
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

    add x0, x28, #48
    add x1, x20, #96
    add x2, x20, #96
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

// U1 = X1 * Z2Z2, U2 = X2 * Z1Z1
    add x0, x28, #96
    mov x1, x19
    add x2, x28, #48
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

    add x0, x28, #144
    mov x1, x20
    mov x2, x28
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

// S1 = Y1 * Z2 * Z2Z2, S2 = Y2 * Z1 * Z1Z1
    add x0, x28, #528
    add x1, x20, #96
    add x2, x28, #48
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul    // t1 = Z2^3
    add x0, x28, #192
    add x1, x19, #48
    add x2, x28, #528
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul    // S1

    add x0, x28, #528
    add x1, x19, #96
    mov x2, x28
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul    // t1 = Z1^3
    add x0, x28, #240
    add x1, x20, #48
    add x2, x28, #528
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul    // S2

// H = U2 - U1, R = S2 - S1
    add x0, x28, #288
    add x1, x28, #144
    add x2, x28, #96
    mov x3, x21
    mov x4, x22
    call bn_sub_mod

    add x0, x28, #336
    add x1, x28, #240
    add x2, x28, #192
    mov x3, x21
    mov x4, x22
    call bn_sub_mod

// Check H == 0
    add x0, x28, #288
    mov x1, x22
    call bn_is_zero
    cbz w8, ec_add.general_add
// H == 0: if R == 0 -> double P; else -> infinity
    add x0, x28, #336
    mov x1, x22
    call bn_is_zero
    cbz w8, ec_add.ret_inf
    ldr x0, [x28, #720]
    mov x1, x19
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call ec_double
    b ec_add.done

ec_add.ret_inf:
    ldr x0, [x28, #720]
    mov w1, #144
    call mem_zero
    b ec_add.done

ec_add.general_add:
// H2 = H^2, H3 = H * H2, U1H2 = U1 * H2
    add x0, x28, #384
    add x1, x28, #288
    add x2, x28, #288
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

    add x0, x28, #432
    add x1, x28, #288
    add x2, x28, #384
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

    add x0, x28, #480
    add x1, x28, #96
    add x2, x28, #384
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

// x3 = R^2 - H3 - 2*U1H2
    add x0, x28, #576
    add x1, x28, #336
    add x2, x28, #336
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul
    add x0, x28, #576
    add x1, x28, #576
    add x2, x28, #432
    mov x3, x21
    mov x4, x22
    call bn_sub_mod
    add x0, x28, #528
    add x1, x28, #480
    add x2, x28, #480
    mov x3, x21
    mov x4, x22
    call bn_add_mod    // t1 = 2*U1H2
    add x0, x28, #576
    add x1, x28, #576
    add x2, x28, #528
    mov x3, x21
    mov x4, x22
    call bn_sub_mod

// y3 = R * (U1H2 - x3) - S1 * H3
    add x0, x28, #528
    add x1, x28, #480
    add x2, x28, #576
    mov x3, x21
    mov x4, x22
    call bn_sub_mod
    add x0, x28, #624
    add x1, x28, #336
    add x2, x28, #528
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

    add x0, x28, #528
    add x1, x28, #192
    add x2, x28, #432
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul
    add x0, x28, #624
    add x1, x28, #624
    add x2, x28, #528
    mov x3, x21
    mov x4, x22
    call bn_sub_mod

// z3 = H * Z1 * Z2
    add x0, x28, #528
    add x1, x19, #96
    add x2, x20, #96
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul
    add x0, x28, #672
    add x1, x28, #288
    add x2, x28, #528
    mov x3, x21
    mov x4, x22
    mov x5, x23
    call bn_mont_mul

    ldr x0, [x28, #720]
    add x1, x28, #576
    mov w2, #144
    call mem_copy

ec_add.done:
    add x28, x28, #760
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: ecdsa_verify(rdi=curve, rsi=pub_pt_uncomp, rdx=hash_be, rcx=hash_len, r8=r_be, r9=r_len, [rbp+16]=s_be, [rbp+24]=s_len) -> rax (0 valid, -1 invalid)
ecdsa_verify:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Frame: 1288B (8+48+1288=1344=16*84)
    sub x28, x28, #1288
// [0..47]    : r_bn
// [48..95]   : s_bn
// [96..143]  : z_bn
// [144..191] : w_bn
// [192..239] : u1_bn
// [240..287] : u2_bn
// [288..335] : r2_tmp
// [336..383] : tmp1 (exp / qx / x_aff)
// [384..431] : tmp2 (qy / z_inv)
// [432..479] : tmp3 (one / lhs)
// [480..527] : tmp4 (rhs)
// [528..671] : pt_G  (144B)
// [672..815] : pt_Q  (144B)
// [816..959] : pt_GQ (144B)
// [960..1103]: pt_R  (144B)
// [1104]     : curve
// [1112]     : n_limbs
// [1120]     : pub_pt
// [1128]     : hash_be
// [1136]     : hash_len
// [1144]     : n0inv_p
// [1152]     : n0inv_n
// [1160]     : bit_idx
// [1168]     : limb_idx

    str x0, [x28, #1104]
    ldr x8, [x0]    // mov rax, [rdi + CRV_NLIMBS]
    str x8, [x28, #1112]    // n_limbs (4 or 6)
    str x1, [x28, #1120]    // pub_pt (04 || X || Y)
    str x2, [x28, #1128]    // hash_be
    str x3, [x28, #1136]    // hash_len
    mov x21, x0    // curve
    mov x22, x8    // n_limbs

// 1. Parse r and s, verify 1 <= r < n and 1 <= s < n
    mov x0, x28
    mov x1, x4
    mov x2, x5
    mov x3, x22
    call bn_from_be
    cbnz x8, ecdsa_verify.fail
    add x0, x28, #48
    ldr x1, [x20, #16]    // s_be
    ldr x2, [x20, #24]    // s_len
    mov x3, x22
    call bn_from_be
    cbnz x8, ecdsa_verify.fail

    mov x0, x28
    mov x1, x22
    call bn_is_zero
    cbnz w8, ecdsa_verify.fail
    add x0, x28, #48
    mov x1, x22
    call bn_is_zero
    cbnz w8, ecdsa_verify.fail

    mov x0, x28
    add x1, x21, #56    // lea rsi, [r12 + CRV_N]
    mov x2, x22
    call bn_cmp
    cmp x8, #0
    b.ge ecdsa_verify.fail
    add x0, x28, #48
    add x1, x21, #56    // lea rsi, [r12 + CRV_N]
    mov x2, x22
    call bn_cmp
    cmp x8, #0
    b.ge ecdsa_verify.fail

// 2. Parse Qx, Qy from uncompressed point 04 || X || Y
    ldr x19, [x28, #1120]
    ldrb w14, [x19]
    cmp w14, #4
    b.ne ecdsa_verify.fail
    mov x23, x22
    lsl x23, x23, #3    // coord_len = n_limbs * 8 (32 or 48)

    add x0, x28, #336    // qx
    add x1, x19, #1
    mov x2, x23
    mov x3, x22
    call bn_from_be
    cbnz x8, ecdsa_verify.fail

    add x0, x28, #384    // qy
    add x1, x19, x23
    add x1, x1, #1
    mov x2, x23
    mov x3, x22
    call bn_from_be
    cbnz x8, ecdsa_verify.fail

// Verify Qx < p and Qy < p
    add x0, x28, #336
    add x1, x21, #8    // lea rsi, [r12 + CRV_P]
    mov x2, x22
    call bn_cmp
    cmp x8, #0
    b.ge ecdsa_verify.fail
    add x0, x28, #384
    add x1, x21, #8    // lea rsi, [r12 + CRV_P]
    mov x2, x22
    call bn_cmp
    cmp x8, #0
    b.ge ecdsa_verify.fail

// 3. Compute z from hash_be (take leftmost min(hash_len, coord_len) bytes)
    ldr x2, [x28, #1136]
    cmp x2, x23
    b.ls ecdsa_verify.zlen_ok
    mov x2, x23
ecdsa_verify.zlen_ok:
    add x0, x28, #96
    ldr x1, [x28, #1128]
    mov x3, x22
    call bn_from_be
    cbnz x8, ecdsa_verify.fail
// Reduce z mod n if z >= n
    add x0, x28, #96
    add x1, x21, #56    // lea rsi, [r12 + CRV_N]
    mov x2, x22
    call bn_cmp
    cmp x8, #0
    b.lt ecdsa_verify.z_reduced
    add x0, x28, #96
    add x1, x28, #96
    add x2, x21, #56    // lea rdx, [r12 + CRV_N]
    mov x3, x22
    call bn_sub_raw
ecdsa_verify.z_reduced:

// 4. Compute w = s^{-1} mod n = s^(n-2) mod n
// Copy n to tmp3 ([rsp+432]) and subtract 2
    add x0, x28, #432
    add x1, x21, #56    // lea rsi, [r12 + CRV_N]
    mov w2, #48
    call mem_copy
    ldr x14, [x28, #432]
    sub x14, x14, #2
    str x14, [x28, #432]

    add x0, x28, #144    // w
    add x1, x28, #48    // s
    add x2, x28, #432    // n - 2
    mov x3, x22
    add x4, x21, #56    // lea r8,  [r12 + CRV_N]
    mov x5, x22
    call bn_mont_exp

// 5. u1 = z * w mod n, u2 = r * w mod n
    ldr x0, [x21, #56]    // mov rdi, [r12 + CRV_N]
    call bn_mont_n0inv
    mov x24, x8    // n0inv_n
    add x0, x28, #288    // r2_n
    add x1, x21, #56    // lea rsi, [r12 + CRV_N]
    mov x2, x22
    call bn_mont_r2

// w_m (in tmp3) = mont_mul(w, r2_n)
    add x0, x28, #432
    add x1, x28, #144
    add x2, x28, #288
    add x3, x21, #56    // lea rcx, [r12 + CRV_N]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

// u1 = mont_mul(z, w_m) = z * w mod n
    add x0, x28, #192
    add x1, x28, #96
    add x2, x28, #432
    add x3, x21, #56    // lea rcx, [r12 + CRV_N]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

// u2 = mont_mul(r, w_m) = r * w mod n
    add x0, x28, #240
    mov x1, x28
    add x2, x28, #432
    add x3, x21, #56    // lea rcx, [r12 + CRV_N]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

// 6. Prepare Montgomery constants mod p
    ldr x0, [x21, #8]    // mov rdi, [r12 + CRV_P]
    call bn_mont_n0inv
    mov x24, x8    // n0inv_p
    str x24, [x28, #1144]
    add x0, x28, #288    // r2_p
    add x1, x21, #8    // lea rsi, [r12 + CRV_P]
    mov x2, x22
    call bn_mont_r2

// one = {1, 0...} at tmp3 ([rsp+432])
    add x0, x28, #432
    mov w1, #48
    call mem_zero
    mov x14, #1
    str x14, [x28, #432]

// Convert G = (Gx, Gy, 1) and Q = (Qx, Qy, 1) to Montgomery form mod p
    add x0, x28, #528
    mov w1, #144
    call mem_zero
    add x0, x28, #672
    mov w1, #144
    call mem_zero

// G.X_m, G.Y_m, G.Z_m
    add x0, x28, #528
    add x1, x21, #152    // lea rsi, [r12 + CRV_GX]
    add x2, x28, #288
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

    add x0, x28, #576
    add x1, x21, #200    // lea rsi, [r12 + CRV_GY]
    add x2, x28, #288
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

    add x0, x28, #624
    add x1, x28, #432    // one
    add x2, x28, #288
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

// Q.X_m, Q.Y_m, Q.Z_m (copy G.Z_m to Q.Z_m)
    add x0, x28, #672
    add x1, x28, #336    // qx
    add x2, x28, #288
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

    add x0, x28, #720
    add x1, x28, #384    // qy
    add x2, x28, #288
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

    add x0, x28, #768
    add x1, x28, #624
    mov w2, #48
    call mem_copy

// Verify Q is on curve in Montgomery form: Qy_m^2 == Qx_m^3 - 3*Qx_m + b_m
// tmp3 = Qy_m^2
    add x0, x28, #432
    add x1, x28, #720
    add x2, x28, #720
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul
// tmp4 = Qx_m^2 * Qx_m
    add x0, x28, #480
    add x1, x28, #672
    add x2, x28, #672
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul
    add x0, x28, #480
    add x1, x28, #480
    add x2, x28, #672
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul
// tmp4 -= 3 * Qx_m
    mov w19, #3
ecdsa_verify.sub3x:
    add x0, x28, #480
    add x1, x28, #480
    add x2, x28, #672
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    call bn_sub_mod
    subs w19, w19, #1
    b.ne ecdsa_verify.sub3x
// tmp1 = b_m = mont_mul(b, r2_p)
    add x0, x28, #336
    add x1, x21, #104    // lea rsi, [r12 + CRV_B]
    add x2, x28, #288
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul
// tmp4 += b_m
    add x0, x28, #480
    add x1, x28, #480
    add x2, x28, #336
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    call bn_add_mod
// Compare tmp3 == tmp4
    add x0, x28, #432
    add x1, x28, #480
    mov x2, x22
    call bn_cmp
    cbnz x8, ecdsa_verify.fail

// 7. Precompute pt_GQ = G + Q
    add x0, x28, #816
    add x1, x28, #528
    add x2, x28, #672
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call ec_add

// Initialize pt_R = infinity
    add x0, x28, #960
    mov w1, #144
    call mem_zero

// Shamir's trick: loop limb from n_limbs-1 down to 0, bit 63 down to 0
    sub x8, x22, #1
    str x8, [x28, #1168]    // limb_idx
ecdsa_verify.shamir_limb:
    mov x14, #63    // bit_idx
    str x14, [x28, #1160]
ecdsa_verify.shamir_bit:
// R = 2 * R
    add x0, x28, #960
    add x1, x28, #960
    add x2, x21, #8    // lea rdx, [r12 + CRV_P]
    mov x3, x22
    mov x4, x24
    call ec_double

    ldr x19, [x28, #1168]    // limb_idx
    ldr x3, [x28, #1160]    // bit_idx
    mov w8, #0
    add x16, x28, x19, lsl #3    // u1[limb]
    ldr x2, [x16, #192]
    lsr x15, x2, x3
    and w15, w15, #1
    cmp w15, #1
    adc w8, w8, w8    // bit 0 = b1
    add x16, x28, x19, lsl #3    // u2[limb]
    ldr x2, [x16, #240]
    lsr x15, x2, x3
    and w15, w15, #1
    cmp w15, #1
    adc w8, w8, w8    // eax = (b1 << 1) | b2

    cbz w8, ecdsa_verify.shamir_next
    cmp w8, #2
    b.eq ecdsa_verify.add_g
    cmp w8, #1
    b.eq ecdsa_verify.add_q
    add x2, x28, #816    // GQ
    b ecdsa_verify.do_ec_add
ecdsa_verify.add_g:
    add x2, x28, #528    // G
    b ecdsa_verify.do_ec_add
ecdsa_verify.add_q:
    add x2, x28, #672    // Q
ecdsa_verify.do_ec_add:
    add x0, x28, #960
    add x1, x28, #960
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call ec_add

ecdsa_verify.shamir_next:
    ldr x14, [x28, #1160]
    subs x14, x14, #1
    str x14, [x28, #1160]
    b.pl ecdsa_verify.shamir_bit
    ldr x14, [x28, #1168]
    subs x14, x14, #1
    str x14, [x28, #1168]
    b.pl ecdsa_verify.shamir_limb

// 8. Reject if R == infinity (R.Z == 0)
    add x0, x28, #1056
    mov x1, x22
    call bn_is_zero
    cbnz w8, ecdsa_verify.fail

// 9. Convert R.X to affine x = (R.X_m * Z_a^{-2}) * R^{-1} mod p
// one = {1, 0...} at tmp3 ([rsp+432])
    add x0, x28, #432
    mov w1, #48
    call mem_zero
    mov x14, #1
    str x14, [x28, #432]

// Z_a (tmp1) = mont_mul(R.Z, one)
    add x0, x28, #336
    add x1, x28, #1056
    add x2, x28, #432
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

// p - 2 at tmp4 ([rsp+480])
    add x0, x28, #480
    add x1, x21, #8    // lea rsi, [r12 + CRV_P]
    mov w2, #48
    call mem_copy
    ldr x14, [x28, #480]
    sub x14, x14, #2
    str x14, [x28, #480]

// Z_inv (tmp2) = Z_a^(p-2) mod p
    add x0, x28, #384
    add x1, x28, #336
    add x2, x28, #480
    mov x3, x22
    add x4, x21, #8    // lea r8,  [r12 + CRV_P]
    mov x5, x22
    call bn_mont_exp

// Z_inv_m (tmp3) = mont_mul(Z_inv, r2_p)
    add x0, x28, #432
    add x1, x28, #384
    add x2, x28, #288
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

// Z_inv2 (tmp4) = mont_mul(Z_inv, Z_inv_m) = Z_a^{-2} mod p
    add x0, x28, #480
    add x1, x28, #384
    add x2, x28, #432
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

// x_aff (tmp1) = mont_mul(R.X, Z_inv2) = X_a / Z_a^2 mod p
    add x0, x28, #336
    add x1, x28, #960
    add x2, x28, #480
    add x3, x21, #8    // lea rcx, [r12 + CRV_P]
    mov x4, x22
    mov x5, x24
    call bn_mont_mul

// Reduce x_aff mod n
    add x0, x28, #336
    add x1, x21, #56    // lea rsi, [r12 + CRV_N]
    mov x2, x22
    call bn_cmp
    cmp x8, #0
    b.lt ecdsa_verify.x_reduced
    add x0, x28, #336
    add x1, x28, #336
    add x2, x21, #56    // lea rdx, [r12 + CRV_N]
    mov x3, x22
    call bn_sub_raw
ecdsa_verify.x_reduced:

// Verify x_aff == r
    add x0, x28, #336
    mov x1, x28
    mov x2, x22
    call bn_cmp
    cbnz x8, ecdsa_verify.fail

    mov w8, #0
    b ecdsa_verify.ret
ecdsa_verify.fail:
    mov x8, #-1
ecdsa_verify.ret:
    add x28, x28, #1288
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 4: RSA PKCS#1 v1.5 & RSA-PSS Verification (up to 4096-bit)
// ============================================================================

// Internal: rsa_raw_pub_op(rdi=n_be, rsi=n_len, rdx=e_be, rcx=e_len, r8=sig_be, r9=sig_len, [rbp+16]=em_out, [rbp+24]=out_k_ptr) -> rax (0 ok, -1 err)
// Strips leading zeros from n, checks odd modulus 128..512 bytes, computes em = sig^e mod n as k-byte big-endian.
rsa_raw_pub_op:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: n_bn[512] + e_bn[512] + s_bn[512] + out_bn[512] = 2048B + 8B align = 2056B (8+48+2056=2112=16*132)
    sub x28, x28, #2056
// Strip leading zero bytes from modulus n
rsa_raw_pub_op.strip_n:
    cbz x1, rsa_raw_pub_op.fail
    ldrb w14, [x0]
    cbnz w14, rsa_raw_pub_op.n_stripped
    add x0, x0, #1
    sub x1, x1, #1
    b rsa_raw_pub_op.strip_n
rsa_raw_pub_op.n_stripped:
// Modulus must be 128..512 bytes (1024..4096 bits) and odd
    cmp x1, #128
    b.lo rsa_raw_pub_op.fail
    cmp x1, #512
    b.hi rsa_raw_pub_op.fail
    add x16, x0, x1
    ldrb w14, [x16, #-1]
    tst w14, #0x1
    b.eq rsa_raw_pub_op.fail

    mov x21, x1    // k = n_len (bytes)
    add x22, x21, #7
    lsr x22, x22, #3    // n_limbs = (k + 7) / 8

// Check sig_len == k
    cmp x5, x21
    b.ne rsa_raw_pub_op.fail

// Strip leading zero bytes from e
rsa_raw_pub_op.strip_e:
    cbz x3, rsa_raw_pub_op.fail
    ldrb w14, [x2]
    cbnz w14, rsa_raw_pub_op.e_stripped
    add x2, x2, #1
    sub x3, x3, #1
    b rsa_raw_pub_op.strip_e
rsa_raw_pub_op.e_stripped:
    cmp x3, #512
    b.hi rsa_raw_pub_op.fail
    add x23, x3, #7
    lsr x23, x23, #3    // e_limbs

// Save args across bn_from_be calls
    mov x9, x0    // stripped n_be
    mov x19, x2    // stripped e_be
    mov x24, x3    // stripped e_len
    str x4, [x28, #-8]!    // sig_be
    str x5, [x28, #-8]!    // sig_len

// n_bn at [rsp + 16 + 0]
    add x0, x28, #16
    mov x1, x9
    mov x2, x21
    mov x3, x22
    call bn_from_be
    cbnz x8, rsa_raw_pub_op.fail_pop2

// e_bn at [rsp + 16 + 512]
    add x0, x28, #528
    mov x1, x19
    mov x2, x24
    mov x3, x23
    call bn_from_be
    cbnz x8, rsa_raw_pub_op.fail_pop2

// s_bn at [rsp + 16 + 1024]
    ldr x2, [x28], #8    // sig_len
    ldr x1, [x28], #8    // sig_be
    add x0, x28, #1024
    mov x3, x22
    call bn_from_be
    cbnz x8, rsa_raw_pub_op.fail

// Verify sig < n
    add x0, x28, #1024
    mov x1, x28
    mov x2, x22
    call bn_cmp
    cmp x8, #0
    b.ge rsa_raw_pub_op.fail

// out_bn = s_bn ^ e_bn mod n_bn
    add x0, x28, #1536
    add x1, x28, #1024
    add x2, x28, #512
    mov x3, x23
    mov x4, x28
    mov x5, x22
    call bn_mont_exp

// Convert out_bn to k-byte big-endian in em_out
    ldr x0, [x20, #16]    // em_out
    mov x1, x21    // k
    add x2, x28, #1536
    mov x3, x22
    call bn_to_be

    ldr x8, [x20, #24]    // out_k_ptr
    cbz x8, rsa_raw_pub_op.ok
    str x21, [x8]
rsa_raw_pub_op.ok:
    mov w8, #0
    b rsa_raw_pub_op.ret
rsa_raw_pub_op.fail_pop2:
    add x28, x28, #16
rsa_raw_pub_op.fail:
    mov x8, #-1
rsa_raw_pub_op.ret:
    add x28, x28, #2056
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: rsa_pkcs1_verify(rdi=n, rsi=n_len, rdx=e, rcx=e_len, r8=hash, r9=hash_len, [rbp+16]=sig, [rbp+24]=sig_len) -> rax (0 ok, -1 err)
rsa_pkcs1_verify:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: em[512] + k[8] + saved(16) = 536B (8+48+536=592=16*37)
    sub x28, x28, #536
    mov x21, x4    // hash
    mov x22, x5    // hash_len (32 or 48)

// rsa_raw_pub_op(n, n_len, e, e_len, sig, sig_len, em, &k)
    sub x28, x28, #16
    add x8, x28, #16
    str x8, [x28]    // em_out
    add x8, x28, #528
    str x8, [x28, #8]    // &k
    ldr x4, [x20, #16]    // sig
    ldr x5, [x20, #24]    // sig_len
    call rsa_raw_pub_op
    add x28, x28, #16
    cbnz x8, rsa_pkcs1_verify.fail

    ldr x19, [x28, #512]    // k
// Select DigestInfo prefix (19 bytes)
    adrp x23, pkcs1_prefix_sha256
    add x23, x23, :lo12:pkcs1_prefix_sha256
    cmp x22, #32
    b.eq rsa_pkcs1_verify.pref_ok
    adrp x23, pkcs1_prefix_sha384
    add x23, x23, :lo12:pkcs1_prefix_sha384
    cmp x22, #48
    b.ne rsa_pkcs1_verify.fail
rsa_pkcs1_verify.pref_ok:
// tLen = 19 + hash_len; need k >= tLen + 11 (00 01 FF*8 00)
    add x24, x22, #19    // tLen
    add x8, x24, #11
    cmp x19, x8
    b.lo rsa_pkcs1_verify.fail

// Check em[0] == 0x00, em[1] == 0x01
    ldrb w14, [x28]
    cbnz w14, rsa_pkcs1_verify.fail
    ldrb w14, [x28, #1]
    cmp w14, #1
    b.ne rsa_pkcs1_verify.fail

// psEnd = k - tLen - 1; em[2 .. psEnd-1] == 0xFF, em[psEnd] == 0x00
    mov x3, x19
    sub x3, x3, x24
    sub x3, x3, #1    // psEnd
    mov w4, #2
rsa_pkcs1_verify.ff_loop:
    cmp x4, x3
    b.hs rsa_pkcs1_verify.chk_sep
    ldrb w14, [x28, x4]
    cmp w14, #255
    b.ne rsa_pkcs1_verify.fail
    add x4, x4, #1
    b rsa_pkcs1_verify.ff_loop
rsa_pkcs1_verify.chk_sep:
    ldrb w14, [x28, x3]
    cbnz w14, rsa_pkcs1_verify.fail

// Check 19-byte DigestInfo prefix
    add x0, x28, x3
    add x0, x0, #1
    mov x1, x23
    mov w2, #19
    str x3, [x28, #-8]!
    call mem_cmp
    ldr x3, [x28], #8
    cbnz x8, rsa_pkcs1_verify.fail

// Check hash bytes
    add x0, x28, x3
    add x0, x0, #20
    mov x1, x21
    mov x2, x22
    call mem_cmp
    cbnz x8, rsa_pkcs1_verify.fail

    mov w8, #0
    b rsa_pkcs1_verify.ret
rsa_pkcs1_verify.fail:
    mov x8, #-1
rsa_pkcs1_verify.ret:
    add x28, x28, #536
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: rsa_pss_verify(rdi=n, rsi=n_len, rdx=e, rcx=e_len, r8=hash, r9=hash_len, [rbp+16]=sig, [rbp+24]=sig_len) -> rax (0 ok, -1 err)
// RFC 8017 Section 9.1.2 (MGF1 with same hash, sLen = hLen: 32 or 48).
rsa_pss_verify:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: em[512] + db[512] + mgf_in[64] + mgf_out[64] + mprime[128] + hprime[64] + locals(32) = 1376B -> 1384B (8+48+1384=1440=16*90)
    sub x28, x28, #1384
// [0..511]     : em
// [512..1023]  : db
// [1024..1087] : mgf_in
// [1088..1151] : mgf_out
// [1152..1279] : mprime
// [1280..1343] : hprime
// [1344]       : k (qword)
// [1352]       : top_n_byte (qword)
// [1360]       : db_len
// [1368]       : em_ptr
    mov x21, x4    // mHash
    mov x22, x5    // hLen (32 or 48; sLen = hLen)

// Find first non-zero byte of modulus n to compute exact modBits
    mov x9, x0
    mov x10, x1
rsa_pss_verify.find_top:
    cbz x10, rsa_pss_verify.fail
    ldrb w8, [x9]
    and w14, w8, #0xff
    cbnz w14, rsa_pss_verify.got_top
    add x9, x9, #1
    sub x10, x10, #1
    b rsa_pss_verify.find_top
rsa_pss_verify.got_top:
    str x8, [x28, #1352]    // top non-zero byte of n

// rsa_raw_pub_op(n, n_len, e, e_len, sig, sig_len, em, &k)
    sub x28, x28, #16
    add x8, x28, #16
    str x8, [x28]
    add x8, x28, #1360
    str x8, [x28, #8]
    ldr x4, [x20, #16]
    ldr x5, [x20, #24]
    call rsa_raw_pub_op
    add x28, x28, #16
    cbnz x8, rsa_pss_verify.fail

// Compute emBits = modBits - 1, emLen, em_ptr, zbits
    ldr x19, [x28, #1344]    // k
    ldr x8, [x28, #1352]    // top_n_byte (1..255)
    clz x3, x8    // 0..7
    eor x3, x3, #63
    add x3, x3, #1    // top_bits = 1..8
    sub x8, x19, #1
    lsl x8, x8, #3
    add x8, x8, x3    // modBits
    sub x8, x8, #1    // emBits = modBits - 1
    add x23, x8, #7
    lsr x23, x23, #3    // emLen = (emBits + 7) / 8

    mov x24, x28    // em_ptr
    cmp x23, x19
    b.eq rsa_pss_verify.em_ptr_ok
// modBits % 8 == 1 -> top byte of em[0] must be 0x00, EM starts at em + 1
    ldrb w14, [x28]
    cbnz w14, rsa_pss_verify.fail
    add x24, x24, #1
rsa_pss_verify.em_ptr_ok:
    str x24, [x28, #1368]    // em_ptr

// zbits = 8 * emLen - emBits (0..7)
    mov x3, x23
    lsl x3, x3, #3
    sub x3, x3, x8    // rcx = zbits (0..7)
// Check top zbits of EM[0] are zero
    cbz x3, rsa_pss_verify.zbits_ok
    mov w2, #255
    mov w8, #8
    sub w8, w8, w3
    mov w3, w8    // 8 - zbits
    lsl w2, w2, w3
    and w2, w2, #0xff
    ldrb w8, [x24]
    tst w8, w2
    b.ne rsa_pss_verify.fail
// Recompute zbits = 8 - cl
    mov w8, #8
    sub w8, w8, w3
    mov w3, w8
rsa_pss_verify.zbits_ok:
    str x3, [x28, #1376]    // zbits

// Check emLen >= hLen + sLen + 2 (sLen == hLen)
    lsl x8, x22, #1
    add x8, x8, #2
    cmp x23, x8
    b.lo rsa_pss_verify.fail

// Check EM[emLen - 1] == 0xbc
    add x16, x24, x23
    ldrb w14, [x16, #-1]
    cmp w14, #188
    b.ne rsa_pss_verify.fail

// dbLen = emLen - hLen - 1
    mov x19, x23
    sub x19, x19, x22
    sub x19, x19, #1
    str x19, [x28, #1360]    // dbLen

// Copy maskedDB (EM[0..dbLen-1]) to db ([rsp+512])
    add x0, x28, #512
    mov x1, x24
    mov x2, x19
    call mem_copy

// Copy H (EM[dbLen..dbLen+hLen-1]) to mgf_in ([rsp+1024])
    add x0, x28, #1024
    add x1, x24, x19
    mov x2, x22
    call mem_copy

// MGF1(H, hLen, dbLen) XORed directly into db
    mov w23, #0    // counter = 0
    mov w24, #0    // db offset = 0
rsa_pss_verify.mgf_loop:
    cmp x24, x19
    b.hs rsa_pss_verify.mgf_done
    mov w8, w23
    rev w8, w8
    add x16, x28, x22    // append BE32(counter)
    str w8, [x16, #1024]

    add x0, x28, #1024
    add x1, x22, #4
    add x2, x28, #1088
    cmp x22, #32
    b.eq rsa_pss_verify.mgf_256
    call sha384_oneshot
    b rsa_pss_verify.mgf_xor
rsa_pss_verify.mgf_256:
    call sha256_oneshot
rsa_pss_verify.mgf_xor:
    mov w3, #0
rsa_pss_verify.xor_bytes:
    cmp x3, x22
    b.hs rsa_pss_verify.mgf_next
    add x8, x24, x3
    cmp x8, x19
    b.hs rsa_pss_verify.mgf_done
    add x16, x28, x3
    ldrb w14, [x16, #1088]
    bfi x2, x14, #0, #8
    add x16, x28, x8
    ldrb w14, [x16, #512]
    eor w14, w14, w2
    strb w14, [x16, #512]
    add x3, x3, #1
    b rsa_pss_verify.xor_bytes
rsa_pss_verify.mgf_next:
    add x24, x24, x22
    add w23, w23, #1
    b rsa_pss_verify.mgf_loop

rsa_pss_verify.mgf_done:
// Clear leftmost zbits of DB[0]
    ldr x3, [x28, #1376]    // zbits
    mov w8, #255
    lsr w8, w8, w3
    ldrb w14, [x28, #512]
    and w14, w14, w8
    strb w14, [x28, #512]

// Check DB[0 .. dbLen - sLen - 2] == 0x00 and DB[dbLen - sLen - 1] == 0x01
    mov x3, x19
    sub x3, x3, x22
    sub x3, x3, #1    // ps_end = dbLen - sLen - 1
    mov w4, #0
rsa_pss_verify.chk_ps:
    cmp x4, x3
    b.hs rsa_pss_verify.chk_one
    add x16, x28, x4
    ldrb w14, [x16, #512]
    cbnz w14, rsa_pss_verify.fail
    add x4, x4, #1
    b rsa_pss_verify.chk_ps
rsa_pss_verify.chk_one:
    add x16, x28, x3
    ldrb w14, [x16, #512]
    cmp w14, #1
    b.ne rsa_pss_verify.fail

// Build M' = 0x00*8 || mHash[hLen] || salt[sLen] at [rsp + 1152]
    str xzr, [x28, #1152]
    add x0, x28, #1160
    mov x1, x21
    mov x2, x22
    call mem_copy
    add x0, x28, x22
    add x0, x0, #1160
    add x1, x28, x19
    add x1, x1, #512
    sub x1, x1, x22    // salt = DB + dbLen - sLen
    mov x2, x22
    call mem_copy

// H' = Hash(M', 8 + 2*hLen) -> hprime ([rsp + 1280])
    add x0, x28, #1152
    lsl x1, x22, #1
    add x1, x1, #8
    add x2, x28, #1280
    cmp x22, #32
    b.eq rsa_pss_verify.h_256
    call sha384_oneshot
    b rsa_pss_verify.cmp_h
rsa_pss_verify.h_256:
    call sha256_oneshot
rsa_pss_verify.cmp_h:
// Compare H' vs H (in mgf_in[0..hLen-1])
    add x0, x28, #1280
    add x1, x28, #1024
    mov x2, x22
    call mem_cmp
    cbnz x8, rsa_pss_verify.fail

    mov w8, #0
    b rsa_pss_verify.ret
rsa_pss_verify.fail:
    mov x8, #-1
rsa_pss_verify.ret:
    add x28, x28, #1384
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 5: ASN.1 DER TLV Parser & X.509v3 Certificate Parser
// ============================================================================

// Internal: asn1_read_tlv(rdi=cur, rsi=end, rdx=out_tlv) -> rax = next_ptr or 0 on err
asn1_read_tlv:
    cmp x0, x1
    b.hs asn1_read_tlv.err
    str x0, [x2, #24]    // mov [rdx + TLV_RAW_PTR], rdi
    ldrb w8, [x0]
    str x8, [x2]    // mov [rdx + TLV_TAG], rax
    add x0, x0, #1
    cmp x0, x1
    b.hs asn1_read_tlv.err

    ldrb w3, [x0]
    add x0, x0, #1
    tst w3, #0x80
    b.ne asn1_read_tlv.long_len
    mov x8, x3
    b asn1_read_tlv.have_len

asn1_read_tlv.long_len:
    and w3, w3, #0x7f
    cbz w3, asn1_read_tlv.err    // indefinite length forbidden in DER
    cmp w3, #4
    b.hi asn1_read_tlv.err
    add x4, x0, x3
    cmp x4, x1
    b.hi asn1_read_tlv.err
    mov w8, #0
asn1_read_tlv.lloop:
    lsl x8, x8, #8
    ldrb w5, [x0]
    orr x8, x8, x5
    add x0, x0, #1
    subs w3, w3, #1
    b.ne asn1_read_tlv.lloop

asn1_read_tlv.have_len:
    mov x4, x1
    sub x4, x4, x0    // remaining bytes
    cmp x8, x4
    b.hi asn1_read_tlv.err
    str x0, [x2, #8]    // mov [rdx + TLV_VAL_PTR], rdi
    str x8, [x2, #16]    // mov [rdx + TLV_VAL_LEN], rax
    add x8, x0, x8
    return
asn1_read_tlv.err:
    mov w8, #0
    return

// Internal: oid_eq(rdi=tlv_ptr, rsi=oid_bytes, rdx=oid_len) -> rax (1 match, 0 no)
oid_eq:
    ldr x14, [x0]    // cmp qword [rdi + TLV_TAG], 0x06
    cmp x14, #6
    b.ne oid_eq.no
    ldr x14, [x0, #16]    // cmp [rdi + TLV_VAL_LEN], rdx
    cmp x14, x2
    b.ne oid_eq.no
    ldr x0, [x0, #8]    // mov rdi, [rdi + TLV_VAL_PTR]
    call mem_cmp
    cmp x8, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return
oid_eq.no:
    mov w8, #0
    return

// Internal: parse_2dig(rdi=ptr) -> rax (0..99 or -1)
parse_2dig:
    ldrb w8, [x0]
    sub w8, w8, #48
    cmp w8, #9
    b.hi parse_2dig.err
    ldrb w3, [x0, #1]
    sub w3, w3, #48
    cmp w3, #9
    b.hi parse_2dig.err
    mov w13, #10
    mul w8, w8, w13
    add w8, w8, w3
    return
parse_2dig.err:
    mov x8, #-1
    return

// Internal: asn1_parse_time(rdi=tlv_ptr) -> rax = unix_sec (or -1 on err)
// Supports UTCTime (0x17: YYMMDDHHMMSSZ) and GeneralizedTime (0x18: YYYYMMDDHHMMSSZ).
asn1_parse_time:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!    // 5 pushes + 8 ret = 48 (16B aligned)
    ldr x19, [x0, #8]    // mov rbx, [rdi + TLV_VAL_PTR]
    ldr x3, [x0, #16]    // mov rcx, [rdi + TLV_VAL_LEN]
    ldr x8, [x0]    // mov rax, [rdi + TLV_TAG]
    cmp x8, #23
    b.eq asn1_parse_time.utc_time
    cmp x8, #24
    b.eq asn1_parse_time.gen_time
    b asn1_parse_time.err

asn1_parse_time.utc_time:
    cmp x3, #13
    b.ne asn1_parse_time.err
    ldrb w14, [x19, #12]
    cmp w14, #90
    b.ne asn1_parse_time.err
    mov x0, x19
    call parse_2dig
    cmp x8, #0
    b.mi asn1_parse_time.err
    cmp x8, #50
    b.hs asn1_parse_time.y1900
    add x8, x8, #2000
    b asn1_parse_time.got_year_2
asn1_parse_time.y1900:
    add x8, x8, #1900
asn1_parse_time.got_year_2:
    mov x21, x8    // year
    add x19, x19, #2
    b asn1_parse_time.parse_rest

asn1_parse_time.gen_time:
    cmp x3, #15
    b.ne asn1_parse_time.err
    ldrb w14, [x19, #14]
    cmp w14, #90
    b.ne asn1_parse_time.err
    mov x0, x19
    call parse_2dig
    cmp x8, #0
    b.mi asn1_parse_time.err
    mov x13, #100
    mul x21, x8, x13
    add x0, x19, #2
    call parse_2dig
    cmp x8, #0
    b.mi asn1_parse_time.err
    add x21, x21, x8    // year
    add x19, x19, #4

asn1_parse_time.parse_rest:
// MM, DD, hh, mm, ss at rbx[0..9]
    mov x0, x19
    call parse_2dig
    cmp x8, #1
    b.lt asn1_parse_time.err
    cmp x8, #12
    b.gt asn1_parse_time.err
    mov x22, x8    // month

    add x0, x19, #2
    call parse_2dig
    cmp x8, #1
    b.lt asn1_parse_time.err
    cmp x8, #31
    b.gt asn1_parse_time.err
    mov x23, x8    // day

    add x0, x19, #4
    call parse_2dig
    cmp x8, #0
    b.lt asn1_parse_time.err
    cmp x8, #23
    b.gt asn1_parse_time.err
    mov x13, #3600    // sec_of_day = hh * 3600
    mul x24, x8, x13

    add x0, x19, #6
    call parse_2dig
    cmp x8, #0
    b.lt asn1_parse_time.err
    cmp x8, #59
    b.gt asn1_parse_time.err
    mov x13, #60
    mul x8, x8, x13
    add x24, x24, x8

    add x0, x19, #8
    call parse_2dig
    cmp x8, #0
    b.lt asn1_parse_time.err
    cmp x8, #59
    b.gt asn1_parse_time.err
    add x24, x24, x8    // sec_of_day

// Howard Hinnant Gregorian days-since-1970-01-01
// if month <= 2: year -= 1, m' = month + 9; else m' = month - 3
    cmp x22, #2
    b.gt asn1_parse_time.m_gt2
    sub x21, x21, #1
    add x22, x22, #9
    b asn1_parse_time.calc_days
asn1_parse_time.m_gt2:
    sub x22, x22, #3
asn1_parse_time.calc_days:
// era = year / 400 (year >= 1900 so unsigned div works)
    mov x8, x21
    mov w2, #0
    mov w3, #400
    udiv x12, x8, x3    // rax = era, rdx = yoe (0..399)
    msub x2, x12, x3, x8
    mov x8, x12
    mov x19, x8    // era
    mov x4, x2    // yoe

// doy = (153 * m' + 2) / 5 + day - 1
    mov x13, #153
    mul x8, x22, x13
    add x8, x8, #2
    mov w2, #0
    mov w3, #5
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    add x8, x8, x23
    sub x8, x8, #1    // doy

// doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    mov x13, #365
    mul x5, x4, x13
    mov x9, x4
    lsr x9, x9, #2
    add x5, x5, x9
    str x8, [x28, #-8]!    // save doy
    mov x8, x4
    mov w2, #0
    mov w3, #100
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    sub x5, x5, x8
    ldr x8, [x28], #8    // doy
    add x5, x5, x8    // doe

// days = era * 146097 + doe - 719468
    movz x13, #0x3ab1
    movk x13, #0x2, lsl #16
    mul x8, x19, x13
    add x8, x8, x5
    sub x8, x8, #716800
    sub x8, x8, #2668
    movz x13, #0x5180
    movk x13, #0x1, lsl #16
    mul x8, x8, x13
    add x8, x8, x24
    b asn1_parse_time.ret
asn1_parse_time.err:
    mov x8, #-1
asn1_parse_time.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: x509_parse_spki(rdi=spki_raw, rsi=spki_len, rdx=out_cert) -> rax (0 ok, -1 err)
// Populates XC_PUB_TYPE, XC_KEY_A_PTR/LEN, XC_KEY_B_PTR/LEN from SubjectPublicKeyInfo DER.
x509_parse_spki:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: tlv[32] + tlv2[32] + tlv3[32] = 96B -> 104B? 5 pushes + 8 ret = 48 -> 96B (144=16*9)!
    sub x28, x28, #96
    mov x19, x2    // out_cert
    str wzr, [x19, #20]    // mov dword [rbx + XC_PUB_TYPE], PUB_UNKNOWN

    add x1, x0, x1    // end
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_spki.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_spki.err

    ldr x22, [x28, #8]    // mov r13, [rsp + TLV_VAL_PTR]
    mov x23, x22
    ldr x15, [x28, #16]    // add r14, [rsp + TLV_VAL_LEN]  ; spki_end
    add x23, x23, x15

// 1. algorithm AlgorithmIdentifier (SEQUENCE)
    mov x0, x22
    mov x1, x23
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_spki.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_spki.err
    mov x22, x8    // save pos for subjectPublicKey BIT STRING

    ldr x0, [x28, #8]    // mov rdi, [rsp + TLV_VAL_PTR]
    mov x24, x0
    ldr x15, [x28, #16]    // add r15, [rsp + TLV_VAL_LEN]  ; alg_end
    add x24, x24, x15

// Read algorithm OID -> tlv2 ([rsp+32])
    mov x1, x24
    add x2, x28, #32
    call asn1_read_tlv
    cbz x8, x509_parse_spki.err
    mov x21, x8    // params ptr

// Check rsaEncryption?
    add x0, x28, #32
    adrp x1, oid_rsa_enc
    add x1, x1, :lo12:oid_rsa_enc
    mov w2, #9
    call oid_eq
    cbnz w8, x509_parse_spki.parse_rsa

// Check id-ecPublicKey?
    add x0, x28, #32
    adrp x1, oid_ec_pubkey
    add x1, x1, :lo12:oid_ec_pubkey
    mov w2, #7
    call oid_eq
    cbz w8, x509_parse_spki.done_unknown    // unsupported key type (e.g. Ed25519/DSA root), still valid parse!

// EC key: read curve OID from params -> tlv3 ([rsp+64])
    mov x0, x21
    mov x1, x24
    add x2, x28, #64
    call asn1_read_tlv
    cbz x8, x509_parse_spki.done_unknown

    add x0, x28, #64
    adrp x1, oid_prime256v1
    add x1, x1, :lo12:oid_prime256v1
    mov w2, #8
    call oid_eq
    cbnz w8, x509_parse_spki.ec_p256

    add x0, x28, #64
    adrp x1, oid_secp384r1
    add x1, x1, :lo12:oid_secp384r1
    mov w2, #5
    call oid_eq
    cbz w8, x509_parse_spki.done_unknown

    mov w24, #3    // mov r15d, PUB_EC_P384
    mov w21, #97    // expected uncompressed point len
    b x509_parse_spki.read_ec_bits

x509_parse_spki.ec_p256:
    mov w24, #2    // mov r15d, PUB_EC_P256
    mov w21, #65

x509_parse_spki.read_ec_bits:
// Read subjectPublicKey BIT STRING at r13..r14
    mov x0, x22
    mov x1, x23
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_spki.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x03
    cmp x14, #3
    b.ne x509_parse_spki.err
    ldr x8, [x28, #8]    // mov rax, [rsp + TLV_VAL_PTR]
    ldr x3, [x28, #16]    // mov rcx, [rsp + TLV_VAL_LEN]
    cmp x3, #2
    b.lo x509_parse_spki.err
    // unused bits == 0
    ldrb w14, [x8]
    cbnz w14, x509_parse_spki.err
    add x8, x8, #1
    sub x3, x3, #1
    cmp x3, x21
    b.ne x509_parse_spki.done_unknown    // compressed or wrong length
    ldrb w14, [x8]    // uncompressed point
    cmp w14, #4
    b.ne x509_parse_spki.done_unknown
    str w24, [x19, #20]    // mov [rbx + XC_PUB_TYPE], r15d
    str x8, [x19, #104]    // mov [rbx + XC_KEY_A_PTR], rax
    str x3, [x19, #112]    // mov [rbx + XC_KEY_A_LEN], rcx
    b x509_parse_spki.done_ok

x509_parse_spki.parse_rsa:
// Read subjectPublicKey BIT STRING at r13..r14
    mov x0, x22
    mov x1, x23
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_spki.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x03
    cmp x14, #3
    b.ne x509_parse_spki.err
    ldr x8, [x28, #8]    // mov rax, [rsp + TLV_VAL_PTR]
    ldr x3, [x28, #16]    // mov rcx, [rsp + TLV_VAL_LEN]
    cmp x3, #2
    b.lo x509_parse_spki.err
    ldrb w14, [x8]
    cbnz w14, x509_parse_spki.err
    add x8, x8, #1
    sub x3, x3, #1
// Inside BIT STRING: RSAPublicKey ::= SEQUENCE { modulus INTEGER, publicExponent INTEGER }
    mov x0, x8
    add x1, x8, x3
    add x2, x28, #32
    call asn1_read_tlv
    cbz x8, x509_parse_spki.err
    ldr x14, [x28, #32]    // cmp qword [rsp + 32 + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_spki.err
    ldr x22, [x28, #40]    // mov r13, [rsp + 32 + TLV_VAL_PTR]
    mov x23, x22
    ldr x15, [x28, #48]    // add r14, [rsp + 32 + TLV_VAL_LEN]
    add x23, x23, x15

// modulus INTEGER -> tlv3
    mov x0, x22
    mov x1, x23
    add x2, x28, #64
    call asn1_read_tlv
    cbz x8, x509_parse_spki.err
    ldr x14, [x28, #64]    // cmp qword [rsp + 64 + TLV_TAG], 0x02
    cmp x14, #2
    b.ne x509_parse_spki.err
    ldr x3, [x28, #72]    // mov rcx, [rsp + 64 + TLV_VAL_PTR]
    str x3, [x19, #104]    // mov [rbx + XC_KEY_A_PTR], rcx
    ldr x3, [x28, #80]    // mov rcx, [rsp + 64 + TLV_VAL_LEN]
    str x3, [x19, #112]    // mov [rbx + XC_KEY_A_LEN], rcx

// exponent INTEGER -> tlv3
    mov x0, x8
    mov x1, x23
    add x2, x28, #64
    call asn1_read_tlv
    cbz x8, x509_parse_spki.err
    ldr x14, [x28, #64]    // cmp qword [rsp + 64 + TLV_TAG], 0x02
    cmp x14, #2
    b.ne x509_parse_spki.err
    ldr x3, [x28, #72]    // mov rcx, [rsp + 64 + TLV_VAL_PTR]
    str x3, [x19, #120]    // mov [rbx + XC_KEY_B_PTR], rcx
    ldr x3, [x28, #80]    // mov rcx, [rsp + 64 + TLV_VAL_LEN]
    str x3, [x19, #128]    // mov [rbx + XC_KEY_B_LEN], rcx
    mov w14, #1    // mov dword [rbx + XC_PUB_TYPE], PUB_RSA
    str w14, [x19, #20]

x509_parse_spki.done_unknown:
x509_parse_spki.done_ok:
    mov w8, #0
    b x509_parse_spki.ret
x509_parse_spki.err:
    mov x8, #-1
x509_parse_spki.ret:
    add x28, x28, #96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: x509_parse_sig_alg(rdi=alg_seq_val, rsi=alg_seq_len) -> rax = SIG_*
x509_parse_sig_alg:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #96    // 3 TLVs (8+24+96=128=16*8)
    add x21, x0, x1    // end
    mov x1, x21
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_sig_alg.unknown
    mov x22, x8    // params ptr

    mov x0, x28
    adrp x1, oid_rsa_sha256
    add x1, x1, :lo12:oid_rsa_sha256
    mov w2, #9
    call oid_eq
    cbnz w8, x509_parse_sig_alg.ret_rsa256

    mov x0, x28
    adrp x1, oid_rsa_sha384
    add x1, x1, :lo12:oid_rsa_sha384
    mov w2, #9
    call oid_eq
    cbnz w8, x509_parse_sig_alg.ret_rsa384

    mov x0, x28
    adrp x1, oid_ecdsa_sha256
    add x1, x1, :lo12:oid_ecdsa_sha256
    mov w2, #8
    call oid_eq
    cbnz w8, x509_parse_sig_alg.ret_ec256

    mov x0, x28
    adrp x1, oid_ecdsa_sha384
    add x1, x1, :lo12:oid_ecdsa_sha384
    mov w2, #8
    call oid_eq
    cbnz w8, x509_parse_sig_alg.ret_ec384

    mov x0, x28
    adrp x1, oid_rsa_pss
    add x1, x1, :lo12:oid_rsa_pss
    mov w2, #9
    call oid_eq
    cbz w8, x509_parse_sig_alg.unknown

// Parse RSASSA-PSS-params SEQUENCE -> [0] HashAlgorithm -> SEQUENCE -> OID
    mov x0, x22
    mov x1, x21
    add x2, x28, #32
    call asn1_read_tlv
    cbz x8, x509_parse_sig_alg.unknown
    ldr x14, [x28, #32]    // cmp qword [rsp + 32 + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_sig_alg.unknown
    ldr x0, [x28, #40]    // mov rdi, [rsp + 32 + TLV_VAL_PTR]
    mov x1, x0
    ldr x15, [x28, #48]    // add rsi, [rsp + 32 + TLV_VAL_LEN]
    add x1, x1, x15
    add x2, x28, #64
    call asn1_read_tlv
    cbz x8, x509_parse_sig_alg.unknown
    ldr x14, [x28, #64]    // cmp qword [rsp + 64 + TLV_TAG], 0xA0
    cmp x14, #160
    b.ne x509_parse_sig_alg.unknown
    ldr x0, [x28, #72]    // mov rdi, [rsp + 64 + TLV_VAL_PTR]
    mov x1, x0
    ldr x15, [x28, #80]    // add rsi, [rsp + 64 + TLV_VAL_LEN]
    add x1, x1, x15
    add x2, x28, #32
    call asn1_read_tlv
    cbz x8, x509_parse_sig_alg.unknown
    ldr x14, [x28, #32]    // cmp qword [rsp + 32 + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_sig_alg.unknown
    ldr x0, [x28, #40]    // mov rdi, [rsp + 32 + TLV_VAL_PTR]
    mov x1, x0
    ldr x15, [x28, #48]    // add rsi, [rsp + 32 + TLV_VAL_LEN]
    add x1, x1, x15
    add x2, x28, #64
    call asn1_read_tlv
    cbz x8, x509_parse_sig_alg.unknown

    add x0, x28, #64
    adrp x1, oid_sha256
    add x1, x1, :lo12:oid_sha256
    mov w2, #9
    call oid_eq
    cbnz w8, x509_parse_sig_alg.ret_pss256

    add x0, x28, #64
    adrp x1, oid_sha384
    add x1, x1, :lo12:oid_sha384
    mov w2, #9
    call oid_eq
    cbnz w8, x509_parse_sig_alg.ret_pss384
    b x509_parse_sig_alg.unknown

x509_parse_sig_alg.ret_rsa256:
    mov w8, #1    // mov eax, SIG_RSA_SHA256
    b x509_parse_sig_alg.ret
x509_parse_sig_alg.ret_rsa384:
    mov w8, #2    // mov eax, SIG_RSA_SHA384
    b x509_parse_sig_alg.ret
x509_parse_sig_alg.ret_ec256:
    mov w8, #3    // mov eax, SIG_ECDSA_SHA256
    b x509_parse_sig_alg.ret
x509_parse_sig_alg.ret_ec384:
    mov w8, #4    // mov eax, SIG_ECDSA_SHA384
    b x509_parse_sig_alg.ret
x509_parse_sig_alg.ret_pss256:
    mov w8, #5    // mov eax, SIG_RSA_PSS_256
    b x509_parse_sig_alg.ret
x509_parse_sig_alg.ret_pss384:
    mov w8, #6    // mov eax, SIG_RSA_PSS_384
    b x509_parse_sig_alg.ret
x509_parse_sig_alg.unknown:
    mov w8, #0
x509_parse_sig_alg.ret:
    add x28, x28, #96
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: x509_parse_cert(rdi=der, rsi=der_len, rdx=out_xc) -> rax (0 ok, -1 err)
x509_parse_cert:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack: 4 TLVs (128B) + locals (24B) = 152B (8+48+152=208=16*13)
    sub x28, x28, #152
// [0..31]   tlv1
// [32..63]  tlv2
// [64..95]  tlv3
// [96..127] tlv4
// [128]     cert_end
// [136]     tbs_end
// [144]     ext_cur
    mov x19, x2    // out_xc
    mov x21, x0    // der
    mov x22, x1    // der_len

    mov x0, x19
    mov w1, #176    // mov esi, XC_SIZE
    call mem_zero
    mov w14, #-1    // mov dword [rbx + XC_IS_CA], -1
    str w14, [x19, #168]

// Outer Certificate SEQUENCE
    mov x0, x21
    add x1, x21, x22
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.err

    ldr x23, [x28, #8]    // mov r14, [rsp + TLV_VAL_PTR]
    mov x24, x23
    ldr x15, [x28, #16]    // add r15, [rsp + TLV_VAL_LEN]
    add x24, x24, x15
    str x24, [x28, #128]    // cert_end

// 1. tbsCertificate SEQUENCE
    mov x0, x23
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.err
    mov x23, x8    // next field in Certificate (signatureAlgorithm)
    ldr x3, [x28, #24]    // mov rcx, [rsp + TLV_RAW_PTR]
    str x3, [x19]    // mov [rbx + XC_TBS_PTR], rcx
    sub x8, x8, x3
    str x8, [x19, #8]    // mov [rbx + XC_TBS_LEN], rax

// Save tbs inner bounds in r12 (cur), [rsp+136] (tbs_end)
    ldr x21, [x28, #8]    // mov r12, [rsp + TLV_VAL_PTR]
    mov x8, x21
    ldr x15, [x28, #16]    // add rax, [rsp + TLV_VAL_LEN]
    add x8, x8, x15
    str x8, [x28, #136]

// 2. signatureAlgorithm AlgorithmIdentifier
    mov x0, x23
    ldr x1, [x28, #128]
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.err
    mov x23, x8
    ldr x0, [x28, #8]    // mov rdi, [rsp + TLV_VAL_PTR]
    ldr x1, [x28, #16]    // mov rsi, [rsp + TLV_VAL_LEN]
    call x509_parse_sig_alg
    str w8, [x19, #16]    // mov [rbx + XC_SIG_ALG], eax

// 3. signatureValue BIT STRING
    mov x0, x23
    ldr x1, [x28, #128]
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x03
    cmp x14, #3
    b.ne x509_parse_cert.err
    ldr x8, [x28, #8]    // mov rax, [rsp + TLV_VAL_PTR]
    ldr x3, [x28, #16]    // mov rcx, [rsp + TLV_VAL_LEN]
    cmp x3, #2
    b.lo x509_parse_cert.err
    // unused bits == 0
    ldrb w14, [x8]
    cbnz w14, x509_parse_cert.err
    add x8, x8, #1
    sub x3, x3, #1
    str x8, [x19, #24]    // mov [rbx + XC_SIG_PTR], rax
    str x3, [x19, #32]    // mov [rbx + XC_SIG_LEN], rcx

// --- Now walk TBSCertificate fields (r12 .. [rsp+136]) ---
    ldr x24, [x28, #136]    // tbs_end

// Optional version [0] EXPLICIT (0xA0)
    mov x0, x21
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0xA0
    cmp x14, #160
    b.ne x509_parse_cert.have_serial
// Advance to serialNumber
    mov x0, x8
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
x509_parse_cert.have_serial:
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x02  ; serialNumber INTEGER
    cmp x14, #2
    b.ne x509_parse_cert.err

// signature AlgorithmIdentifier (skip)
    mov x0, x8
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.err

// issuer Name SEQUENCE (save raw DER)
    mov x0, x8
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.err
    ldr x3, [x28, #24]    // mov rcx, [rsp + TLV_RAW_PTR]
    str x3, [x19, #40]    // mov [rbx + XC_ISSUER_PTR], rcx
    mov x2, x8
    sub x2, x2, x3
    str x2, [x19, #48]    // mov [rbx + XC_ISSUER_LEN], rdx

// validity SEQUENCE { notBefore, notAfter }
    mov x0, x8
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.err
    mov x21, x8    // next TBS field (subject)

    ldr x0, [x28, #8]    // mov rdi, [rsp + TLV_VAL_PTR]
    mov x23, x0
    ldr x15, [x28, #16]    // add r14, [rsp + TLV_VAL_LEN]
    add x23, x23, x15
    mov x1, x23
    add x2, x28, #32
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    str x8, [x28, #-8]!
    add x0, x28, #40
    call asn1_parse_time
    ldr x0, [x28], #8
    cmn x8, #1
    b.eq x509_parse_cert.err
    str x8, [x19, #56]    // mov [rbx + XC_NOT_BEFORE], rax

    mov x1, x23
    add x2, x28, #32
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    add x0, x28, #32
    call asn1_parse_time
    cmn x8, #1
    b.eq x509_parse_cert.err
    str x8, [x19, #64]    // mov [rbx + XC_NOT_AFTER], rax

// subject Name SEQUENCE (save raw DER + scan for CN 2.5.4.3)
    mov x0, x21
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.err
    mov x21, x8    // next TBS field (SPKI)
    ldr x3, [x28, #24]    // mov rcx, [rsp + TLV_RAW_PTR]
    str x3, [x19, #72]    // mov [rbx + XC_SUBJ_PTR], rcx
    mov x2, x8
    sub x2, x2, x3
    str x2, [x19, #80]    // mov [rbx + XC_SUBJ_LEN], rdx

// Scan Subject RDNs for CN (2.5.4.3)
    ldr x22, [x28, #8]    // mov r13, [rsp + TLV_VAL_PTR]
    mov x23, x22
    ldr x15, [x28, #16]    // add r14, [rsp + TLV_VAL_LEN]
    add x23, x23, x15
x509_parse_cert.rdn_loop:
    cmp x22, x23
    b.hs x509_parse_cert.rdn_done
    mov x0, x22
    mov x1, x23
    add x2, x28, #32    // SET (0x31)
    call asn1_read_tlv
    cbz x8, x509_parse_cert.rdn_done
    mov x22, x8
    ldr x14, [x28, #32]    // cmp qword [rsp + 32 + TLV_TAG], 0x31
    cmp x14, #49
    b.ne x509_parse_cert.rdn_loop
// Walk AttributeTypeAndValue SEQUENCEs inside SET
    ldr x20, [x28, #40]    // mov rbp, [rsp + 32 + TLV_VAL_PTR]
    mov x8, x20
    ldr x15, [x28, #48]    // add rax, [rsp + 32 + TLV_VAL_LEN]
    add x8, x8, x15
    str x8, [x28, #144]    // set_end
x509_parse_cert.atv_loop:
    ldr x15, [x28, #144]
    cmp x20, x15
    b.hs x509_parse_cert.rdn_loop
    mov x0, x20
    ldr x1, [x28, #144]
    add x2, x28, #64    // SEQUENCE (0x30)
    call asn1_read_tlv
    cbz x8, x509_parse_cert.rdn_loop
    mov x20, x8
    ldr x14, [x28, #64]    // cmp qword [rsp + 64 + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.atv_loop
    ldr x0, [x28, #72]    // mov rdi, [rsp + 64 + TLV_VAL_PTR]
    mov x1, x0
    ldr x15, [x28, #80]    // add rsi, [rsp + 64 + TLV_VAL_LEN]
    add x1, x1, x15
    add x2, x28, #96    // OID
    str x1, [x28, #-8]!
    call asn1_read_tlv
    ldr x1, [x28], #8
    cbz x8, x509_parse_cert.atv_loop
    stp x1, x8, [x28, #-16]!
    add x0, x28, #112
    adrp x1, oid_cn
    add x1, x1, :lo12:oid_cn
    mov w2, #3
    call oid_eq
    ldp x1, x0, [x28], #16
    cbz w8, x509_parse_cert.atv_loop
// Read CN value
    add x2, x28, #96
    call asn1_read_tlv
    cbz x8, x509_parse_cert.atv_loop
    ldr x8, [x28, #104]    // mov rax, [rsp + 96 + TLV_VAL_PTR]
    str x8, [x19, #152]    // mov [rbx + XC_CN_PTR], rax
    ldr x8, [x28, #112]    // mov rax, [rsp + 96 + TLV_VAL_LEN]
    str x8, [x19, #160]    // mov [rbx + XC_CN_LEN], rax
    b x509_parse_cert.atv_loop
x509_parse_cert.rdn_done:

// subjectPublicKeyInfo SEQUENCE
    mov x0, x21
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.err
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.err
    mov x21, x8    // remaining optional TBS fields
    ldr x3, [x28, #24]    // mov rcx, [rsp + TLV_RAW_PTR]
    str x3, [x19, #88]    // mov [rbx + XC_SPKI_PTR], rcx
    mov x2, x8
    sub x2, x2, x3
    str x2, [x19, #96]    // mov [rbx + XC_SPKI_LEN], rdx

    mov x0, x3
    mov x1, x2
    mov x2, x19
    call x509_parse_spki
    cbnz x8, x509_parse_cert.err

// Optional TBS fields: [1] issuerUniqueID, [2] subjectUniqueID, [3] extensions (0xA3)
x509_parse_cert.opt_loop:
    cmp x21, x24
    b.hs x509_parse_cert.ok
    mov x0, x21
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_parse_cert.ok
    mov x21, x8
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0xA3
    cmp x14, #163
    b.ne x509_parse_cert.opt_loop

// Inside [3]: SEQUENCE of Extension
    ldr x0, [x28, #8]    // mov rdi, [rsp + TLV_VAL_PTR]
    mov x1, x0
    ldr x15, [x28, #16]    // add rsi, [rsp + TLV_VAL_LEN]
    add x1, x1, x15
    add x2, x28, #32
    call asn1_read_tlv
    cbz x8, x509_parse_cert.ok
    ldr x14, [x28, #32]    // cmp qword [rsp + 32 + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.ok

    ldr x22, [x28, #40]    // mov r13, [rsp + 32 + TLV_VAL_PTR]
    mov x23, x22
    ldr x15, [x28, #48]    // add r14, [rsp + 32 + TLV_VAL_LEN]  ; exts_end
    add x23, x23, x15
x509_parse_cert.ext_loop:
    cmp x22, x23
    b.hs x509_parse_cert.ok
    mov x0, x22
    mov x1, x23
    add x2, x28, #32    // Extension SEQUENCE
    call asn1_read_tlv
    cbz x8, x509_parse_cert.ok
    mov x22, x8
    ldr x14, [x28, #32]    // cmp qword [rsp + 32 + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.ext_loop

    ldr x0, [x28, #40]    // mov rdi, [rsp + 32 + TLV_VAL_PTR]
    mov x20, x0
    ldr x15, [x28, #48]    // add rbp, [rsp + 32 + TLV_VAL_LEN]  ; ext_end
    add x20, x20, x15
// extnID OID -> tlv3 ([rsp+64])
    mov x1, x20
    add x2, x28, #64
    call asn1_read_tlv
    cbz x8, x509_parse_cert.ext_loop
// Optional critical BOOLEAN (0x01) -> tlv4 ([rsp+96])
    mov x0, x8
    mov x1, x20
    add x2, x28, #96
    call asn1_read_tlv
    cbz x8, x509_parse_cert.ext_loop
    ldr x14, [x28, #96]    // cmp qword [rsp + 96 + TLV_TAG], 0x01
    cmp x14, #1
    b.ne x509_parse_cert.have_ext_val
    mov x0, x8
    mov x1, x20
    add x2, x28, #96
    call asn1_read_tlv
    cbz x8, x509_parse_cert.ext_loop
x509_parse_cert.have_ext_val:
    ldr x14, [x28, #96]    // cmp qword [rsp + 96 + TLV_TAG], 0x04  ; OCTET STRING
    cmp x14, #4
    b.ne x509_parse_cert.ext_loop

// Check SAN OID (2.5.29.17)
    add x0, x28, #64
    adrp x1, oid_san
    add x1, x1, :lo12:oid_san
    mov w2, #3
    call oid_eq
    cbnz w8, x509_parse_cert.parse_san

// Check BasicConstraints OID (2.5.29.19)
    add x0, x28, #64
    adrp x1, oid_bc
    add x1, x1, :lo12:oid_bc
    mov w2, #3
    call oid_eq
    cbz w8, x509_parse_cert.ext_loop

// BasicConstraints: SEQUENCE { cA BOOLEAN DEFAULT FALSE, ... }
    str wzr, [x19, #168]    // mov dword [rbx + XC_IS_CA], 0
    ldr x0, [x28, #104]    // mov rdi, [rsp + 96 + TLV_VAL_PTR]
    mov x1, x0
    ldr x15, [x28, #112]    // add rsi, [rsp + 96 + TLV_VAL_LEN]
    add x1, x1, x15
    add x2, x28, #64
    call asn1_read_tlv
    cbz x8, x509_parse_cert.ext_loop
    ldr x14, [x28, #64]    // cmp qword [rsp + 64 + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.ext_loop
    // cmp qword [rsp + 64 + TLV_VAL_LEN], 0
    ldr x14, [x28, #80]
    cbz x14, x509_parse_cert.ext_loop
    ldr x0, [x28, #72]    // mov rdi, [rsp + 64 + TLV_VAL_PTR]
    mov x1, x0
    ldr x15, [x28, #80]    // add rsi, [rsp + 64 + TLV_VAL_LEN]
    add x1, x1, x15
    add x2, x28, #96
    call asn1_read_tlv
    cbz x8, x509_parse_cert.ext_loop
    ldr x14, [x28, #96]    // cmp qword [rsp + 96 + TLV_TAG], 0x01  ; BOOLEAN
    cmp x14, #1
    b.ne x509_parse_cert.ext_loop
    ldr x14, [x28, #112]    // cmp qword [rsp + 96 + TLV_VAL_LEN], 1
    cmp x14, #1
    b.ne x509_parse_cert.ext_loop
    ldr x8, [x28, #104]    // mov rax, [rsp + 96 + TLV_VAL_PTR]
    ldrb w14, [x8]
    cbz w14, x509_parse_cert.ext_loop
    mov w14, #1    // mov dword [rbx + XC_IS_CA], 1
    str w14, [x19, #168]
    b x509_parse_cert.ext_loop

x509_parse_cert.parse_san:
// SubjectAltName: SEQUENCE of GeneralName
    ldr x0, [x28, #104]    // mov rdi, [rsp + 96 + TLV_VAL_PTR]
    mov x1, x0
    ldr x15, [x28, #112]    // add rsi, [rsp + 96 + TLV_VAL_LEN]
    add x1, x1, x15
    add x2, x28, #64
    call asn1_read_tlv
    cbz x8, x509_parse_cert.ext_loop
    ldr x14, [x28, #64]    // cmp qword [rsp + 64 + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_parse_cert.ext_loop
    ldr x8, [x28, #72]    // mov rax, [rsp + 64 + TLV_VAL_PTR]
    str x8, [x19, #136]    // mov [rbx + XC_SAN_PTR], rax
    ldr x8, [x28, #80]    // mov rax, [rsp + 64 + TLV_VAL_LEN]
    str x8, [x19, #144]    // mov [rbx + XC_SAN_LEN], rax
    b x509_parse_cert.ext_loop

x509_parse_cert.ok:
    mov w8, #0
    b x509_parse_cert.ret
x509_parse_cert.err:
    mov x8, #-1
x509_parse_cert.ret:
    add x28, x28, #152
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 6: X.509 Signature Verification & Hostname Matching
// ============================================================================

// Internal: x509_verify_ecdsa_der(rdi=curve, rsi=pub_pt, rdx=hash, rcx=hash_len, r8=der_sig, r9=der_sig_len) -> rax (0 ok, -1 err)
x509_verify_ecdsa_der:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #104    // 3 TLVs (96B) + 8B align (8+48+104=160=16*10)
    mov x21, x0    // curve
    mov x22, x1    // pub_pt
    mov x23, x2    // hash
    mov x24, x3    // hash_len

// Parse SEQUENCE { INTEGER r, INTEGER s }
    mov x0, x4
    add x1, x4, x5
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_verify_ecdsa_der.fail
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x30
    cmp x14, #48
    b.ne x509_verify_ecdsa_der.fail

    ldr x0, [x28, #8]    // mov rdi, [rsp + TLV_VAL_PTR]
    mov x19, x0
    ldr x15, [x28, #16]    // add rbx, [rsp + TLV_VAL_LEN]  ; seq_end
    add x19, x19, x15

    mov x1, x19
    add x2, x28, #32    // r TLV
    call asn1_read_tlv
    cbz x8, x509_verify_ecdsa_der.fail
    ldr x14, [x28, #32]    // cmp qword [rsp + 32 + TLV_TAG], 0x02
    cmp x14, #2
    b.ne x509_verify_ecdsa_der.fail

    mov x0, x8
    mov x1, x19
    add x2, x28, #64    // s TLV
    call asn1_read_tlv
    cbz x8, x509_verify_ecdsa_der.fail
    ldr x14, [x28, #64]    // cmp qword [rsp + 64 + TLV_TAG], 0x02
    cmp x14, #2
    b.ne x509_verify_ecdsa_der.fail
    cmp x8, x19    // no trailing garbage inside SEQUENCE
    b.ne x509_verify_ecdsa_der.fail

// Reject negative DER integers (MSB set on first byte)
    ldr x8, [x28, #40]    // mov rax, [rsp + 32 + TLV_VAL_PTR]
    // cmp qword [rsp + 32 + TLV_VAL_LEN], 0
    ldr x14, [x28, #48]
    cbz x14, x509_verify_ecdsa_der.fail
    ldrb w14, [x8]
    tst w14, #0x80
    b.ne x509_verify_ecdsa_der.fail
    ldr x3, [x28, #72]    // mov rcx, [rsp + 64 + TLV_VAL_PTR]
    // cmp qword [rsp + 64 + TLV_VAL_LEN], 0
    ldr x14, [x28, #80]
    cbz x14, x509_verify_ecdsa_der.fail
    ldrb w14, [x3]
    tst w14, #0x80
    b.ne x509_verify_ecdsa_der.fail

// Call ecdsa_verify(curve, pub_pt, hash, hash_len, r, r_len, s, s_len)
    sub x28, x28, #16
    str x3, [x28]    // s_be
    ldr x2, [x28, #96]    // mov rdx, [rsp + 16 + 64 + TLV_VAL_LEN]
    str x2, [x28, #8]    // s_len
    mov x0, x21
    mov x1, x22
    mov x2, x23
    mov x3, x24
    mov x4, x8    // r_be
    ldr x5, [x28, #64]    // mov r9,  [rsp + 16 + 32 + TLV_VAL_LEN]
    call ecdsa_verify
    add x28, x28, #16
    b x509_verify_ecdsa_der.ret
x509_verify_ecdsa_der.fail:
    mov x8, #-1
x509_verify_ecdsa_der.ret:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: x509_verify_cert_sig(rdi=subject_xc, rsi=issuer_spki_ptr, rdx=issuer_spki_len) -> rax (0 ok, -1 err)
x509_verify_cert_sig:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
// Stack: issuer_xc[176] + hash[48] + pad[8] = 232B (8+32+232=272=16*17)
    sub x28, x28, #232
    mov x19, x0    // subject_xc

// Parse issuer SPKI into [rsp + 0]
    mov x0, x1
    mov x1, x2
    mov x2, x28
    call x509_parse_spki
    cbnz x8, x509_verify_cert_sig.fail

    ldr w8, [x19, #16]    // mov eax, [rbx + XC_SIG_ALG]
    cmp w8, #1    // cmp eax, SIG_RSA_SHA256
    b.eq x509_verify_cert_sig.rsa_256
    cmp w8, #2    // cmp eax, SIG_RSA_SHA384
    b.eq x509_verify_cert_sig.rsa_384
    cmp w8, #5    // cmp eax, SIG_RSA_PSS_256
    b.eq x509_verify_cert_sig.pss_256
    cmp w8, #6    // cmp eax, SIG_RSA_PSS_384
    b.eq x509_verify_cert_sig.pss_384
    cmp w8, #3    // cmp eax, SIG_ECDSA_SHA256
    b.eq x509_verify_cert_sig.ec_256
    cmp w8, #4    // cmp eax, SIG_ECDSA_SHA384
    b.eq x509_verify_cert_sig.ec_384
    b x509_verify_cert_sig.fail

x509_verify_cert_sig.rsa_256:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    cmp w14, #1
    b.ne x509_verify_cert_sig.fail
    ldr x0, [x19]    // mov rdi, [rbx + XC_TBS_PTR]
    ldr x1, [x19, #8]    // mov rsi, [rbx + XC_TBS_LEN]
    add x2, x28, #176
    call sha256_oneshot
    mov w5, #32
    b x509_verify_cert_sig.do_rsa_pkcs1

x509_verify_cert_sig.rsa_384:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    cmp w14, #1
    b.ne x509_verify_cert_sig.fail
    ldr x0, [x19]    // mov rdi, [rbx + XC_TBS_PTR]
    ldr x1, [x19, #8]    // mov rsi, [rbx + XC_TBS_LEN]
    add x2, x28, #176
    call sha384_oneshot
    mov w5, #48

x509_verify_cert_sig.do_rsa_pkcs1:
    sub x28, x28, #16
    ldr x8, [x19, #24]    // mov rax, [rbx + XC_SIG_PTR]
    str x8, [x28]
    ldr x8, [x19, #32]    // mov rax, [rbx + XC_SIG_LEN]
    str x8, [x28, #8]
    ldr x0, [x28, #120]    // mov rdi, [rsp + 16 + XC_KEY_A_PTR]
    ldr x1, [x28, #128]    // mov rsi, [rsp + 16 + XC_KEY_A_LEN]
    ldr x2, [x28, #136]    // mov rdx, [rsp + 16 + XC_KEY_B_PTR]
    ldr x3, [x28, #144]    // mov rcx, [rsp + 16 + XC_KEY_B_LEN]
    add x4, x28, #192
    call rsa_pkcs1_verify
    add x28, x28, #16
    b x509_verify_cert_sig.ret

x509_verify_cert_sig.pss_256:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    cmp w14, #1
    b.ne x509_verify_cert_sig.fail
    ldr x0, [x19]    // mov rdi, [rbx + XC_TBS_PTR]
    ldr x1, [x19, #8]    // mov rsi, [rbx + XC_TBS_LEN]
    add x2, x28, #176
    call sha256_oneshot
    mov w5, #32
    b x509_verify_cert_sig.do_rsa_pss

x509_verify_cert_sig.pss_384:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    cmp w14, #1
    b.ne x509_verify_cert_sig.fail
    ldr x0, [x19]    // mov rdi, [rbx + XC_TBS_PTR]
    ldr x1, [x19, #8]    // mov rsi, [rbx + XC_TBS_LEN]
    add x2, x28, #176
    call sha384_oneshot
    mov w5, #48

x509_verify_cert_sig.do_rsa_pss:
    sub x28, x28, #16
    ldr x8, [x19, #24]    // mov rax, [rbx + XC_SIG_PTR]
    str x8, [x28]
    ldr x8, [x19, #32]    // mov rax, [rbx + XC_SIG_LEN]
    str x8, [x28, #8]
    ldr x0, [x28, #120]    // mov rdi, [rsp + 16 + XC_KEY_A_PTR]
    ldr x1, [x28, #128]    // mov rsi, [rsp + 16 + XC_KEY_A_LEN]
    ldr x2, [x28, #136]    // mov rdx, [rsp + 16 + XC_KEY_B_PTR]
    ldr x3, [x28, #144]    // mov rcx, [rsp + 16 + XC_KEY_B_LEN]
    add x4, x28, #192
    call rsa_pss_verify
    add x28, x28, #16
    b x509_verify_cert_sig.ret

x509_verify_cert_sig.ec_256:
    ldr x0, [x19]    // mov rdi, [rbx + XC_TBS_PTR]
    ldr x1, [x19, #8]    // mov rsi, [rbx + XC_TBS_LEN]
    add x2, x28, #176
    call sha256_oneshot
    mov w3, #32
    b x509_verify_cert_sig.do_ec

x509_verify_cert_sig.ec_384:
    ldr x0, [x19]    // mov rdi, [rbx + XC_TBS_PTR]
    ldr x1, [x19, #8]    // mov rsi, [rbx + XC_TBS_LEN]
    add x2, x28, #176
    call sha384_oneshot
    mov w3, #48

x509_verify_cert_sig.do_ec:
    adrp x0, curve_p256
    add x0, x0, :lo12:curve_p256
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_EC_P256
    cmp w14, #2
    b.eq x509_verify_cert_sig.ec_crv_ok
    adrp x0, curve_p384
    add x0, x0, :lo12:curve_p384
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_EC_P384
    cmp w14, #3
    b.ne x509_verify_cert_sig.fail
x509_verify_cert_sig.ec_crv_ok:
    ldr x1, [x28, #104]    // mov rsi, [rsp + XC_KEY_A_PTR]
    add x2, x28, #176
    ldr x4, [x19, #24]    // mov r8,  [rbx + XC_SIG_PTR]
    ldr x5, [x19, #32]    // mov r9,  [rbx + XC_SIG_LEN]
    call x509_verify_ecdsa_der
    b x509_verify_cert_sig.ret

x509_verify_cert_sig.fail:
    mov x8, #-1
x509_verify_cert_sig.ret:
    add x28, x28, #232
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: x509_match_pattern(rdi=pat, rsi=pat_len, rdx=host, rcx=host_len) -> rax (1 match, 0 no)
// Exact ASCII CI match OR RFC 6125 single-label wildcard "*.foo.bar" matching "a.foo.bar".
x509_match_pattern:
    cbz x1, x509_match_pattern.no
    cbz x3, x509_match_pattern.no
// Check for "*." prefix
    cmp x1, #3
    b.lo x509_match_pattern.exact
    ldrb w14, [x0]
    cmp w14, #42
    b.ne x509_match_pattern.exact
    ldrb w14, [x0, #1]
    cmp w14, #46
    b.ne x509_match_pattern.exact

// Wildcard: ensure pat[2..] contains at least one '.' and no '*'
    add x4, x0, #2    // pat_rest
    sub x5, x1, #2    // pat_rest_len
    mov w9, #0    // dot_count
    mov w10, #0
x509_match_pattern.chk_pat:
    cmp x10, x5
    b.hs x509_match_pattern.pat_checked
    ldrb w14, [x4, x10]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #42
    b.eq x509_match_pattern.no
    and w14, w8, #0xff
    cmp w14, #46
    b.ne x509_match_pattern.pat_next
    add w9, w9, #1
x509_match_pattern.pat_next:
    add x10, x10, #1
    b x509_match_pattern.chk_pat
x509_match_pattern.pat_checked:
    cbz w9, x509_match_pattern.no    // reject "*.tld"

// Find first '.' in host
    mov w10, #0
x509_match_pattern.find_dot:
    cmp x10, x3
    b.hs x509_match_pattern.no    // no dot in host -> cannot match *.foo.bar
    ldrb w14, [x2, x10]
    cmp w14, #46
    b.eq x509_match_pattern.got_dot
    add x10, x10, #1
    b x509_match_pattern.find_dot
x509_match_pattern.got_dot:
    cbz x10, x509_match_pattern.no    // empty leftmost label
// Host remainder after first dot must match pat_rest exactly (ASCII CI)
    add x9, x2, x10    // host_rest
    add x9, x9, #1
    mov x8, x3
    sub x8, x8, x10
    sub x8, x8, #1    // host_rest_len
    cmp x8, x5
    b.ne x509_match_pattern.no
    mov x0, x4
    mov x1, x9
    mov x2, x5
    call str_casecmp
    cmp x8, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return

x509_match_pattern.exact:
    cmp x1, x3
    b.ne x509_match_pattern.no
    mov x4, x1
    mov x1, x2
    mov x2, x4
    call str_casecmp
    cmp x8, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return
x509_match_pattern.no:
    mov w8, #0
    return

// Internal: x509_check_hostname(rdi=leaf_xc, rsi=host, rdx=host_len) -> rax (0 ok, -2 mismatch)
x509_check_hostname:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48    // tlv[32] + found_dns[8] + align (8+40+48=96=16*6)
    mov x19, x0    // leaf_xc
    mov x21, x1    // host
    mov x22, x2    // host_len
    str xzr, [x28, #32]    // found_dns_san = 0

    ldr x23, [x19, #136]    // mov r14, [rbx + XC_SAN_PTR]
    cbz x23, x509_check_hostname.try_cn
    mov x24, x23
    ldr x15, [x19, #144]    // add r15, [rbx + XC_SAN_LEN]
    add x24, x24, x15

x509_check_hostname.san_loop:
    cmp x23, x24
    b.hs x509_check_hostname.san_done
    mov x0, x23
    mov x1, x24
    mov x2, x28
    call asn1_read_tlv
    cbz x8, x509_check_hostname.san_done
    mov x23, x8
    ldr x14, [x28]    // cmp qword [rsp + TLV_TAG], 0x82  ; dNSName
    cmp x14, #130
    b.ne x509_check_hostname.san_loop
    mov x14, #1
    str x14, [x28, #32]
    ldr x0, [x28, #8]    // mov rdi, [rsp + TLV_VAL_PTR]
    ldr x1, [x28, #16]    // mov rsi, [rsp + TLV_VAL_LEN]
    mov x2, x21
    mov x3, x22
    call x509_match_pattern
    cbnz w8, x509_check_hostname.match
    b x509_check_hostname.san_loop

x509_check_hostname.san_done:
    ldr x14, [x28, #32]    // RFC 6125: SAN dNSName present -> do NOT fall back to CN
    cbnz x14, x509_check_hostname.mismatch

x509_check_hostname.try_cn:
    ldr x0, [x19, #152]    // mov rdi, [rbx + XC_CN_PTR]
    cbz x0, x509_check_hostname.mismatch
    ldr x1, [x19, #160]    // mov rsi, [rbx + XC_CN_LEN]
    mov x2, x21
    mov x3, x22
    call x509_match_pattern
    cbnz w8, x509_check_hostname.match

x509_check_hostname.mismatch:
    mov x8, #-2
    b x509_check_hostname.ret
x509_check_hostname.match:
    mov w8, #0
x509_check_hostname.ret:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// SECTION 7: Trust Store Loader (/etc/ssl/certs/ca-certificates.crt)
// ============================================================================

// Internal: b64_val(dil=ch) -> eax (0..63, -1 whitespace/ignore, -2 '=' or invalid)
b64_val:
    and w8, w0, #0xff
    and w14, w8, #0xff
    cmp w14, #65
    b.lo b64_val.chk_dig
    and w14, w8, #0xff
    cmp w14, #90
    b.ls b64_val.upper
    and w14, w8, #0xff
    cmp w14, #97
    b.lo b64_val.inv
    and w14, w8, #0xff
    cmp w14, #122
    b.ls b64_val.lower
    b b64_val.inv
b64_val.upper:
    sub w8, w8, #65
    return
b64_val.lower:
    sub w8, w8, #71
    return
b64_val.chk_dig:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo b64_val.chk_sym
    and w14, w8, #0xff
    cmp w14, #57
    b.hi b64_val.inv
    add w8, w8, #4
    return
b64_val.chk_sym:
    and w14, w8, #0xff
    cmp w14, #43
    b.eq b64_val.plus
    and w14, w8, #0xff
    cmp w14, #47
    b.eq b64_val.slash
    and w14, w8, #0xff
    cmp w14, #32
    b.eq b64_val.ws
    and w14, w8, #0xff
    cmp w14, #10
    b.eq b64_val.ws
    and w14, w8, #0xff
    cmp w14, #13
    b.eq b64_val.ws
    and w14, w8, #0xff
    cmp w14, #9
    b.eq b64_val.ws
    b b64_val.inv
b64_val.plus:
    mov w8, #62
    return
b64_val.slash:
    mov w8, #63
    return
b64_val.ws:
    mov w8, #-1
    return
b64_val.inv:
    mov w8, #-2
    return

// x509_load_trust_store() -> rax = root count (>=0) or -1 on error
x509_load_trust_store:
    adrp x16, g_trust_loaded
    ldr w14, [x16, :lo12:g_trust_loaded]
    cbz w14, x509_load_trust_store.do_load
    adrp x16, g_trust_count
    ldr w8, [x16, :lo12:g_trust_count]
    return

x509_load_trust_store.do_load:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack: stat_buf[144] + tmp_xc[176] + locals[40] = 360B (8+48+360=416=16*26)
    sub x28, x28, #360
// [0..143]   : stat_buf
// [144..319] : tmp_xc
// [320]      : pem_buf
// [328]      : pem_size
// [336]      : der_arena
// [344]      : der_used
// [352]      : root_count

// Open /etc/ssl/certs/ca-certificates.crt
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, ca_bundle_path
    add x1, x1, :lo12:ca_bundle_path
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.pl x509_load_trust_store.have_bundle
    add x0, x28, #328
    call android_load_cas    // Android keeps one file per root
    cbz x8, x509_load_trust_store.fail
    str x8, [x28, #320]
    ldr x21, [x28, #328]
    b x509_load_trust_store.have_pem
x509_load_trust_store.have_bundle:
    cmp x8, #0
    b.mi x509_load_trust_store.fail
    mov x19, x8    // fd

    mov x0, x19
    mov x1, x28
    call sys_fstat
    cmp x8, #0
    b.mi x509_load_trust_store.fail_close
    ldr x21, [x28, #48]    // mov r12, [rsp + STAT_ST_SIZE]
    cmp x21, #0
    b.le x509_load_trust_store.fail_close
    cmp x21, #4194304
    b.hi x509_load_trust_store.fail_close
    str x21, [x28, #328]

    mov x0, x21
    call mem_alloc_pages
    cbz x8, x509_load_trust_store.fail_close
    str x8, [x28, #320]    // pem_buf

    mov x0, x19
    mov x1, x8
    mov x2, x21
    call sys_read_full
    str x8, [x28, #-8]!
    mov x0, x19
    call sys_close
    ldr x8, [x28], #8
    cmp x8, x21
    b.ne x509_load_trust_store.fail_pem

x509_load_trust_store.have_pem:
// Allocate persistent DER arena (pem_size bytes is always >= decoded DER total)
    mov x0, x21
    call mem_alloc_pages
    cbz x8, x509_load_trust_store.fail_pem
    str x8, [x28, #336]    // der_arena
    str xzr, [x28, #344]    // der_used
    str xzr, [x28, #352]    // root_count

    ldr x22, [x28, #320]    // cur = pem_buf
    add x23, x22, x21    // end = pem_buf + pem_size

x509_load_trust_store.scan_begin:
    mov x8, x23
    sub x8, x8, x22
    cmp x8, #27    // cmp rax, PEM_BEGIN_LEN
    b.lo x509_load_trust_store.scan_done

// Quick first-char check '-'
    ldrb w14, [x22]
    cmp w14, #45
    b.ne x509_load_trust_store.adv_scan
    mov x0, x22
    adrp x1, pem_begin_cert
    add x1, x1, :lo12:pem_begin_cert
    mov w2, #27    // mov edx, PEM_BEGIN_LEN
    call mem_cmp
    cbnz x8, x509_load_trust_store.adv_scan

    add x22, x22, #27    // add r13, PEM_BEGIN_LEN
// Skip to next line
x509_load_trust_store.skip_eol:
    cmp x22, x23
    b.hs x509_load_trust_store.scan_done
    ldrb w14, [x22]
    bfi x8, x14, #0, #8
    add x22, x22, #1
    and w14, w8, #0xff
    cmp w14, #10
    b.ne x509_load_trust_store.skip_eol

// Decode Base64 into der_arena + der_used until "-----END CERTIFICATE-----"
    ldr x20, [x28, #336]
    ldr x15, [x28, #344]    // cert_der_start
    add x20, x20, x15
    mov x24, x20    // write_ptr
    mov w19, #0    // bit accumulator
    mov w21, #0    // bits count

x509_load_trust_store.b64_loop:
    cmp x22, x23
    b.hs x509_load_trust_store.scan_done
    ldrb w0, [x22]
    and w14, w0, #0xff
    cmp w14, #45
    b.eq x509_load_trust_store.check_end
    add x22, x22, #1
    and w14, w0, #0xff
    cmp w14, #61
    b.eq x509_load_trust_store.b64_loop
    call b64_val
    cmn w8, #1
    b.eq x509_load_trust_store.b64_loop
    cmn w8, #2
    b.eq x509_load_trust_store.b64_loop
    lsl w19, w19, #6
    orr w19, w19, w8
    add w21, w21, #6
    cmp w21, #8
    b.lo x509_load_trust_store.b64_loop
    sub w21, w21, #8
    mov w8, w19
    mov w3, w21
    lsr w8, w8, w3
    strb w8, [x24]
    add x24, x24, #1
    b x509_load_trust_store.b64_loop

x509_load_trust_store.check_end:
    mov x8, x23
    sub x8, x8, x22
    cmp x8, #25    // cmp rax, PEM_END_LEN
    b.lo x509_load_trust_store.scan_done
    mov x0, x22
    adrp x1, pem_end_cert
    add x1, x1, :lo12:pem_end_cert
    mov w2, #25    // mov edx, PEM_END_LEN
    call mem_cmp
    cbnz x8, x509_load_trust_store.scan_done
    add x22, x22, #25    // add r13, PEM_END_LEN

// Parse decoded DER cert
    mov x21, x24
    sub x21, x21, x20    // der_len
    cbz x21, x509_load_trust_store.scan_begin
    mov x0, x20
    mov x1, x21
    add x2, x28, #144    // tmp_xc
    call x509_parse_cert
    cbnz x8, x509_load_trust_store.scan_begin

    ldr x8, [x28, #352]    // count
    cmp x8, #256    // cmp rax, MAX_TRUST_ROOTS
    b.hs x509_load_trust_store.scan_done
    mov x13, #48    // imul rcx, rax, TR_SIZE
    mul x3, x8, x13
    adrp x2, g_trust_roots
    add x2, x2, :lo12:g_trust_roots
    add x2, x2, x3
    str x20, [x2]    // mov [rdx + TR_DER_PTR], rbp
    str x21, [x2, #8]    // mov [rdx + TR_DER_LEN], r12
    ldr x4, [x28, #216]    // mov r8, [rsp + 144 + XC_SUBJ_PTR]
    str x4, [x2, #16]    // mov [rdx + TR_SUBJ_PTR], r8
    ldr x4, [x28, #224]    // mov r8, [rsp + 144 + XC_SUBJ_LEN]
    str x4, [x2, #24]    // mov [rdx + TR_SUBJ_LEN], r8
    ldr x4, [x28, #232]    // mov r8, [rsp + 144 + XC_SPKI_PTR]
    str x4, [x2, #32]    // mov [rdx + TR_SPKI_PTR], r8
    ldr x4, [x28, #240]    // mov r8, [rsp + 144 + XC_SPKI_LEN]
    str x4, [x2, #40]    // mov [rdx + TR_SPKI_LEN], r8

    ldr x14, [x28, #352]
    add x14, x14, #1
    str x14, [x28, #352]
// Advance der_used aligned to 8 bytes
    add x8, x21, #7
    and x8, x8, #0xfffffffffffffff8
    ldr x14, [x28, #344]
    add x14, x14, x8
    str x14, [x28, #344]
    b x509_load_trust_store.scan_begin

x509_load_trust_store.adv_scan:
    add x22, x22, #1
    b x509_load_trust_store.scan_begin

x509_load_trust_store.scan_done:
// Free temporary PEM buffer
    ldr x0, [x28, #320]
    ldr x1, [x28, #328]
    call mem_free_pages

    ldr x8, [x28, #336]
    adrp x16, g_trust_der_arena
    str x8, [x16, :lo12:g_trust_der_arena]
    ldr w8, [x28, #352]
    adrp x16, g_trust_count
    str w8, [x16, :lo12:g_trust_count]
    mov w14, #1
    adrp x16, g_trust_loaded
    str w14, [x16, :lo12:g_trust_loaded]
    b x509_load_trust_store.ret

x509_load_trust_store.fail_pem:
    ldr x0, [x28, #320]
    ldr x1, [x28, #328]
    call mem_free_pages
    b x509_load_trust_store.fail
x509_load_trust_store.fail_close:
    mov x0, x19
    call sys_close
x509_load_trust_store.fail:
    mov x8, #-1
x509_load_trust_store.ret:
    add x28, x28, #360
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 8: Public Chain Verification & TLS 1.3 CertificateVerify
// ============================================================================

// x509_verify_chain(rdi=cert_ptrs, rsi=cert_lens_u32, rdx=cert_count, rcx=host, r8=host_len) -> rax
// Returns:
//   0  = full cryptographic verification success
//  -1  = malformed ASN.1 / empty chain
//  -2  = hostname mismatch
//  -3  = expired or not-yet-valid
//  -4  = cryptographic signature verification failure
//  -5  = untrusted issuer / self-signed not in trust store
x509_verify_chain:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack: cur_xc[176] + next_xc[176] + locals[64] = 416B -> 424B (8+48+424=480=16*30)
    sub x28, x28, #424
// [0..175]   : cur_xc
// [176..351] : next_xc
// [352]      : cert_ptrs
// [360]      : cert_lens_u32
// [368]      : cert_count
// [376]      : host
// [384]      : host_len
// [392]      : now_unix
// [400]      : had_root_sig_fail
    str x0, [x28, #352]
    str x1, [x28, #360]
    str x2, [x28, #368]
    str x3, [x28, #376]
    str x4, [x28, #384]
    str xzr, [x28, #400]

    cbz x0, x509_verify_chain.err_asn1
    cbz x1, x509_verify_chain.err_asn1
    cbz x2, x509_verify_chain.err_asn1
    cmp x2, #16
    b.hi x509_verify_chain.err_asn1

// Ensure trust store is loaded
    call x509_load_trust_store
    cmp x8, #0
    b.le x509_verify_chain.err_untrusted

// Get current Unix time
    call sys_now_unix_sec
    str x8, [x28, #392]

// Parse leaf cert (cert[0]) into cur_xc
    ldr x8, [x28, #352]
    ldr x0, [x8]
    ldr x3, [x28, #360]
    ldr w1, [x3]
    mov x2, x28
    call x509_parse_cert
    cbnz x8, x509_verify_chain.err_asn1

// Check leaf validity window
    ldr x8, [x28, #392]
    ldr x15, [x28, #56]    // cmp rax, [rsp + XC_NOT_BEFORE]
    cmp x8, x15
    b.lt x509_verify_chain.err_time
    ldr x15, [x28, #64]    // cmp rax, [rsp + XC_NOT_AFTER]
    cmp x8, x15
    b.gt x509_verify_chain.err_time

// Check leaf hostname (if host provided)
    ldr x1, [x28, #376]
    ldr x2, [x28, #384]
    cbz x1, x509_verify_chain.chain_start
    cbz x2, x509_verify_chain.chain_start
    mov x0, x28
    call x509_check_hostname
    cbnz x8, x509_verify_chain.ret    // -2 hostname mismatch

x509_verify_chain.chain_start:
    mov w21, #0    // i = 0
x509_verify_chain.chain_loop:
// Step A: Check cur_xc against all trusted root CAs
    adrp x16, g_trust_count
    ldr w22, [x16, :lo12:g_trust_count]
    adrp x23, g_trust_roots
    add x23, x23, :lo12:g_trust_roots
    mov w24, #0    // r = 0
x509_verify_chain.root_loop:
    cmp x24, x22
    b.hs x509_verify_chain.try_next_cert

// A1: Exact DER match against trusted root?
    ldr x8, [x28, #360]
    ldr w8, [x8, x21, lsl #2]    // cert_lens[i]
    ldr x15, [x23, #8]    // cmp rax, [r14 + TR_DER_LEN]
    cmp x8, x15
    b.ne x509_verify_chain.chk_root_issuer
    ldr x0, [x28, #352]
    ldr x0, [x0, x21, lsl #3]
    ldr x1, [x23]    // mov rsi, [r14 + TR_DER_PTR]
    mov x2, x8
    call mem_cmp
    cbz x8, x509_verify_chain.trusted_ok

x509_verify_chain.chk_root_issuer:
// A2: cur_xc.issuer == root.subject?
    ldr x8, [x28, #48]    // mov rax, [rsp + XC_ISSUER_LEN]
    ldr x15, [x23, #24]    // cmp rax, [r14 + TR_SUBJ_LEN]
    cmp x8, x15
    b.ne x509_verify_chain.root_next
    ldr x0, [x28, #40]    // mov rdi, [rsp + XC_ISSUER_PTR]
    ldr x1, [x23, #16]    // mov rsi, [r14 + TR_SUBJ_PTR]
    mov x2, x8
    call mem_cmp
    cbnz x8, x509_verify_chain.root_next

// Verify cur_xc signature using root.spki
    mov x0, x28
    ldr x1, [x23, #32]    // mov rsi, [r14 + TR_SPKI_PTR]
    ldr x2, [x23, #40]    // mov rdx, [r14 + TR_SPKI_LEN]
    call x509_verify_cert_sig
    cbz x8, x509_verify_chain.trusted_ok
    mov x14, #1    // issuer DN matched a root, but signature failed
    str x14, [x28, #400]

x509_verify_chain.root_next:
    add x23, x23, #48    // add r14, TR_SIZE
    add x24, x24, #1
    b x509_verify_chain.root_loop

x509_verify_chain.try_next_cert:
// Step B: Verify cur_xc with cert[i+1]
    add x19, x21, #1
    ldr x15, [x28, #368]
    cmp x19, x15
    b.hs x509_verify_chain.chain_end_fail

// Parse cert[i+1] into next_xc ([rsp + 176])
    ldr x8, [x28, #352]
    ldr x0, [x8, x19, lsl #3]
    ldr x3, [x28, #360]
    ldr w1, [x3, x19, lsl #2]
    add x2, x28, #176
    call x509_parse_cert
    cbnz x8, x509_verify_chain.err_asn1

// Check intermediate validity window
    ldr x8, [x28, #392]
    ldr x15, [x28, #232]    // cmp rax, [rsp + 176 + XC_NOT_BEFORE]
    cmp x8, x15
    b.lt x509_verify_chain.err_time
    ldr x15, [x28, #240]    // cmp rax, [rsp + 176 + XC_NOT_AFTER]
    cmp x8, x15
    b.gt x509_verify_chain.err_time

// Reject if intermediate explicitly has basicConstraints cA=FALSE
    // cmp dword [rsp + 176 + XC_IS_CA], 0
    ldr w14, [x28, #344]
    cbz w14, x509_verify_chain.err_untrusted

// Check cur_xc.issuer == next_xc.subject
    ldr x8, [x28, #48]    // mov rax, [rsp + XC_ISSUER_LEN]
    ldr x15, [x28, #256]    // cmp rax, [rsp + 176 + XC_SUBJ_LEN]
    cmp x8, x15
    b.ne x509_verify_chain.err_untrusted
    ldr x0, [x28, #40]    // mov rdi, [rsp + XC_ISSUER_PTR]
    ldr x1, [x28, #248]    // mov rsi, [rsp + 176 + XC_SUBJ_PTR]
    mov x2, x8
    call mem_cmp
    cbnz x8, x509_verify_chain.err_untrusted

// Verify cur_xc signature using next_xc.spki
    mov x0, x28
    ldr x1, [x28, #264]    // mov rsi, [rsp + 176 + XC_SPKI_PTR]
    ldr x2, [x28, #272]    // mov rdx, [rsp + 176 + XC_SPKI_LEN]
    call x509_verify_cert_sig
    cbnz x8, x509_verify_chain.err_sig

// Advance: cur_xc = next_xc, i++
    mov x0, x28
    add x1, x28, #176
    mov w2, #176    // mov edx, XC_SIZE
    call mem_copy
    mov x21, x19
    b x509_verify_chain.chain_loop

x509_verify_chain.chain_end_fail:
    ldr x14, [x28, #400]
    cbnz x14, x509_verify_chain.err_sig
    b x509_verify_chain.err_untrusted

x509_verify_chain.trusted_ok:
    mov w8, #0
    b x509_verify_chain.ret
x509_verify_chain.err_asn1:
    mov x8, #-1
    b x509_verify_chain.ret
x509_verify_chain.err_time:
    mov x8, #-3
    b x509_verify_chain.ret
x509_verify_chain.err_sig:
    mov x8, #-4
    b x509_verify_chain.ret
x509_verify_chain.err_untrusted:
    mov x8, #-5
x509_verify_chain.ret:
    add x28, x28, #424
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// x509_verify_tls_cert_verify(rdi=leaf_der, rsi=leaf_len, rdx=sig_alg_u16, rcx=sig_ptr, r8=sig_len, r9=th32) -> rax (0 ok, -1 err)
// Verifies RFC 8446 Section 4.4.3 server CertificateVerify signature.
x509_verify_tls_cert_verify:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack: leaf_xc[176] + msg130[136] + hash[48] + pad[8] = 368B -> 376B (8+48+376=432=16*27)
    sub x28, x28, #376
// [0..175]   : leaf_xc
// [176..311] : msg130 (130 bytes used)
// [312..359] : hash (32 or 48 bytes)
    mov x21, x2    // sig_alg
    mov x22, x3    // sig_ptr
    mov x23, x4    // sig_len
    mov x24, x5    // th32

// Parse leaf DER
    mov x2, x28
    call x509_parse_cert
    cbnz x8, x509_verify_tls_cert_verify.fail

// Build 130-byte RFC 8446 Section 4.4.3 content:
//   64 * 0x20 || "TLS 1.3, server CertificateVerify" || 0x00 || th32[32]
    add x0, x28, #176
    mov w14, #32
    bfi x8, x14, #0, #8
    mov w3, #64
    bl __rep_stosb
    add x0, x28, #240
    adrp x1, tls13_cv_ctx
    add x1, x1, :lo12:tls13_cv_ctx
    mov w2, #34    // 33 chars + NUL
    call mem_copy
    add x0, x28, #274
    mov x1, x24
    mov w2, #32
    call mem_copy

// Dispatch on TLS SignatureScheme (uint16)
    cmp w21, #1027    // ecdsa_secp256r1_sha256
    b.eq x509_verify_tls_cert_verify.ec_256
    cmp w21, #1283    // ecdsa_secp384r1_sha384
    b.eq x509_verify_tls_cert_verify.ec_384
    cmp w21, #2052    // rsa_pss_rsae_sha256
    b.eq x509_verify_tls_cert_verify.pss_256
    cmp w21, #2053    // rsa_pss_rsae_sha384
    b.eq x509_verify_tls_cert_verify.pss_384
    cmp w21, #1025    // rsa_pkcs1_sha256
    b.eq x509_verify_tls_cert_verify.pkcs1_256
    cmp w21, #1281    // rsa_pkcs1_sha384
    b.eq x509_verify_tls_cert_verify.pkcs1_384
    b x509_verify_tls_cert_verify.fail

x509_verify_tls_cert_verify.ec_256:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_EC_P256
    cmp w14, #2
    b.ne x509_verify_tls_cert_verify.fail
    add x0, x28, #176
    mov w1, #130
    add x2, x28, #312
    call sha256_oneshot
    adrp x0, curve_p256
    add x0, x0, :lo12:curve_p256
    ldr x1, [x28, #104]    // mov rsi, [rsp + XC_KEY_A_PTR]
    add x2, x28, #312
    mov w3, #32
    mov x4, x22
    mov x5, x23
    call x509_verify_ecdsa_der
    b x509_verify_tls_cert_verify.ret

x509_verify_tls_cert_verify.ec_384:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_EC_P384
    cmp w14, #3
    b.ne x509_verify_tls_cert_verify.fail
    add x0, x28, #176
    mov w1, #130
    add x2, x28, #312
    call sha384_oneshot
    adrp x0, curve_p384
    add x0, x0, :lo12:curve_p384
    ldr x1, [x28, #104]    // mov rsi, [rsp + XC_KEY_A_PTR]
    add x2, x28, #312
    mov w3, #48
    mov x4, x22
    mov x5, x23
    call x509_verify_ecdsa_der
    b x509_verify_tls_cert_verify.ret

x509_verify_tls_cert_verify.pss_256:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    cmp w14, #1
    b.ne x509_verify_tls_cert_verify.fail
    add x0, x28, #176
    mov w1, #130
    add x2, x28, #312
    call sha256_oneshot
    mov w5, #32
    b x509_verify_tls_cert_verify.do_pss

x509_verify_tls_cert_verify.pss_384:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    cmp w14, #1
    b.ne x509_verify_tls_cert_verify.fail
    add x0, x28, #176
    mov w1, #130
    add x2, x28, #312
    call sha384_oneshot
    mov w5, #48

x509_verify_tls_cert_verify.do_pss:
    sub x28, x28, #16
    str x22, [x28]
    str x23, [x28, #8]
    ldr x0, [x28, #120]    // mov rdi, [rsp + 16 + XC_KEY_A_PTR]
    ldr x1, [x28, #128]    // mov rsi, [rsp + 16 + XC_KEY_A_LEN]
    ldr x2, [x28, #136]    // mov rdx, [rsp + 16 + XC_KEY_B_PTR]
    ldr x3, [x28, #144]    // mov rcx, [rsp + 16 + XC_KEY_B_LEN]
    add x4, x28, #328
    call rsa_pss_verify
    add x28, x28, #16
    b x509_verify_tls_cert_verify.ret

x509_verify_tls_cert_verify.pkcs1_256:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    cmp w14, #1
    b.ne x509_verify_tls_cert_verify.fail
    add x0, x28, #176
    mov w1, #130
    add x2, x28, #312
    call sha256_oneshot
    mov w5, #32
    b x509_verify_tls_cert_verify.do_pkcs1

x509_verify_tls_cert_verify.pkcs1_384:
    ldr w14, [x28, #20]    // cmp dword [rsp + XC_PUB_TYPE], PUB_RSA
    cmp w14, #1
    b.ne x509_verify_tls_cert_verify.fail
    add x0, x28, #176
    mov w1, #130
    add x2, x28, #312
    call sha384_oneshot
    mov w5, #48

x509_verify_tls_cert_verify.do_pkcs1:
    sub x28, x28, #16
    str x22, [x28]
    str x23, [x28, #8]
    ldr x0, [x28, #120]    // mov rdi, [rsp + 16 + XC_KEY_A_PTR]
    ldr x1, [x28, #128]    // mov rsi, [rsp + 16 + XC_KEY_A_LEN]
    ldr x2, [x28, #136]    // mov rdx, [rsp + 16 + XC_KEY_B_PTR]
    ldr x3, [x28, #144]    // mov rcx, [rsp + 16 + XC_KEY_B_LEN]
    add x4, x28, #328
    call rsa_pkcs1_verify
    add x28, x28, #16
    b x509_verify_tls_cert_verify.ret

x509_verify_tls_cert_verify.fail:
    mov x8, #-1
x509_verify_tls_cert_verify.ret:
    add x28, x28, #376
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

