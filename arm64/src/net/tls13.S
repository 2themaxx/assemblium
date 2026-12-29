// Translated from src/net/tls13.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/tls13.asm - Pure x86-64 NASM TLS 1.3 (RFC 8446) & Cryptography Engine
// Implements:
//   - SHA-256 (FIPS 180-4)
//   - HMAC-SHA256 (RFC 2104) & HKDF (RFC 5869, RFC 8446 HKDF-Expand-Label)
//   - X25519 (RFC 7748) using 4x64-bit limbs mod 2^255 - 19
//   - ChaCha20, Poly1305, AEAD_CHACHA20_POLY1305 (RFC 8439)
//   - TLS 1.3 Client (RFC 8446, TLS_CHACHA20_POLY1305_SHA256 + X25519)
// Zero libc, zero external libraries. System V AMD64 ABI.

.section .rodata, "a", %progbits
.balign 16

// SHA-256 initial hash values H0..H7
.balign 4
sha256_iv:
    .word 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
    .word 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19

// SHA-256 round constants K[0..63]
.balign 4
sha256_k:
    .word 0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5
    .word 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5
    .word 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3
    .word 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174
    .word 0xe49b69c1, 0xefbe4786, 0xfc19dc6, 0x240ca1cc
    .word 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da
    .word 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7
    .word 0xc6e00bf3, 0xd5a79147, 0x6ca6351, 0x14292967
    .word 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13
    .word 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85
    .word 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3
    .word 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070
    .word 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5
    .word 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3
    .word 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208
    .word 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2

// ChaCha20 constant "expand 32-byte k"
.balign 16
chacha20_sigma:
    .word 0x61707865, 0x3320646e, 0x79622d32, 0x6b206574

// X25519 basepoint u = 9 and curve constant a24 = 121665
.balign 8
x25519_basepoint:
    .xword 9, 0, 0, 0
fe_a24:
    .xword 0x1db41, 0, 0, 0

// SHA-256("") = e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
sha256_empty:
    .byte 227, 176, 196, 66, 152, 252, 28, 20
    .byte 154, 251, 244, 200, 153, 111, 185, 36
    .byte 39, 174, 65, 228, 100, 155, 147, 76
    .byte 164, 149, 153, 27, 120, 82, 184, 85

// 32 zero bytes (for HKDF null salt / zero IKM)
zero32:
    .rept 32
    .byte 0
    .endr

// RFC 8446 HelloRetryRequest special random value
hrr_random:
    .byte 207, 33, 173, 116, 229, 154, 97, 17
    .byte 190, 29, 140, 2, 30, 101, 184, 145
    .byte 194, 162, 17, 22, 122, 187, 140, 94
    .byte 7, 158, 9, 226, 200, 168, 51, 156

// TLS 1.3 HKDF labels
lbl_tls13_prefix:
    .ascii "tls13 "
lbl_derived:
    .ascii "derived"
lbl_c_hs_traffic:
    .ascii "c hs traffic"
lbl_s_hs_traffic:
    .ascii "s hs traffic"
lbl_c_ap_traffic:
    .ascii "c ap traffic"
lbl_s_ap_traffic:
    .ascii "s ap traffic"
lbl_key:
    .ascii "key"
lbl_iv:
    .ascii "iv"
lbl_finished:
    .ascii "finished"

// Static TLS 1.3 ClientHello extension tail (supported_versions, supported_groups, signature_algorithms, ALPN)
ch_ext_static:
// supported_versions (0x002b): TLS 1.3 (0x0304)
    .byte 0, 43, 0, 3, 2, 3, 4
// supported_groups (0x000a): X25519MLKEM768 (0x11ec), x25519 (0x001d)
    .byte 0, 10, 0, 6, 0, 4, 17, 236, 0, 29
// signature_algorithms (0x000d): 6 verified algorithms (12 bytes)
    .byte 0, 13, 0, 14, 0, 12
    .byte 4, 3    // ecdsa_secp256r1_sha256
    .byte 5, 3    // ecdsa_secp384r1_sha384
    .byte 8, 4    // rsa_pss_rsae_sha256
    .byte 8, 5    // rsa_pss_rsae_sha384
    .byte 4, 1    // rsa_pkcs1_sha256
    .byte 5, 1    // rsa_pkcs1_sha384
// ALPN (0x0010): ["h2", "http/1.1"]
    .byte 0, 16, 0, 14, 0, 12
    .byte 2, 0x68, 0x32
    .byte 8, 0x68, 0x74, 0x74, 0x70, 0x2f, 0x31, 0x2e, 0x31

// Middlebox compatibility ChangeCipherSpec record (6 bytes)
tls_ccs_record:
    .byte 20, 3, 3, 0, 1, 1

// CloseNotify alert payload (level=warning(1), desc=close_notify(0))
tls_close_alert:
    .byte 1, 0

.section .text, "ax", %progbits
.balign 16

// Public exports
.global sha256_init
.global sha256_update
.global sha256_final
.global sha256_oneshot
.global hmac_sha256
.global hkdf_extract
.global hkdf_expand
.global hkdf_expand_label
.global x25519_scalarmult
.global x25519_base
.global chacha20_block
.global chacha20_xor
.global poly1305_mac
.global aead_chacha20_poly1305_encrypt
.global aead_chacha20_poly1305_decrypt
.global tls_connect
.global tls_write
.global tls_read
.global tls_close

// ============================================================================
// SECTION 1: SHA-256 (FIPS 180-4)
// Context layout (112 bytes):
//   [0..31]   : uint32 H[8]
//   [32..39]  : uint64 total_bytes
//   [40..103] : uint8  buf[64]
//   [104..107]: uint32 buflen (0..63)
// ============================================================================

// sha256_init(rdi=ctx)
sha256_init:
    adrp x1, sha256_iv
    add x1, x1, :lo12:sha256_iv
    mov w3, #8
sha256_init.copy_iv:
    ldr w8, [x1]
    str w8, [x0]
    add x1, x1, #4
    add x0, x0, #4
    subs w3, w3, #1
    b.ne sha256_init.copy_iv
    str xzr, [x0]    // total_bytes = 0 (at ctx + 32)
    str wzr, [x0, #72]    // buflen = 0 (at ctx + 104)
    return

// Internal: sha256_compress(rdi=state_ptr, rsi=block64_ptr)
sha256_compress:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #264    // W[64] (256B) + saved state_ptr (8B)
    str x0, [x28, #256]

// Load W[0..15] (big-endian -> host)
    mov w3, #0
sha256_compress.load_w:
    ldr w8, [x1, x3, lsl #2]
    rev w8, w8
    str w8, [x28, x3, lsl #2]
    add w3, w3, #1
    cmp w3, #16
    b.lo sha256_compress.load_w

// Expand W[16..63]
sha256_compress.expand_w:
// s0 = ror(W[i-15],7) ^ ror(W[i-15],18) ^ shr(W[i-15],3)
    add x16, x28, x3, lsl #2
    ldr w8, [x16, #-60]
    mov w2, w8
    mov w19, w8
    ror w8, w8, #7
    ror w2, w2, #18
    lsr w19, w19, #3
    eor w8, w8, w2
    eor w8, w8, w19    // eax = s0

// s1 = ror(W[i-2],17) ^ ror(W[i-2],19) ^ shr(W[i-2],10)
    add x16, x28, x3, lsl #2
    ldr w2, [x16, #-8]
    mov w19, w2
    mov w20, w2
    ror w2, w2, #17
    ror w19, w19, #19
    lsr w20, w20, #10
    eor w2, w2, w19
    eor w2, w2, w20    // edx = s1

    add x16, x28, x3, lsl #2    // + W[i-16]
    ldr w15, [x16, #-64]
    add w8, w8, w15
    add x16, x28, x3, lsl #2    // + W[i-7]
    ldr w15, [x16, #-28]
    add w8, w8, w15
    add w8, w8, w2    // + s1
    str w8, [x28, x3, lsl #2]
    add w3, w3, #1
    cmp w3, #64
    b.lo sha256_compress.expand_w

// Working variables: r8d=a, r9d=b, r10d=c, r11d=d, r12d=e, r13d=f, r14d=g, r15d=h
    ldr w4, [x0]
    ldr w5, [x0, #4]
    ldr w9, [x0, #8]
    ldr w10, [x0, #12]
    ldr w21, [x0, #16]
    ldr w22, [x0, #20]
    ldr w23, [x0, #24]
    ldr w24, [x0, #28]

    adrp x20, sha256_k
    add x20, x20, :lo12:sha256_k
    mov w3, #0
sha256_compress.round:
// S1 = ror(e,6) ^ ror(e,11) ^ ror(e,25)
    mov w8, w21
    mov w2, w21
    mov w19, w21
    ror w8, w8, #6
    ror w2, w2, #11
    ror w19, w19, #25
    eor w8, w8, w2
    eor w8, w8, w19

// ch = ((f ^ g) & e) ^ g
    mov w2, w22
    eor w2, w2, w23
    and w2, w2, w21
    eor w2, w2, w23

// temp1 (ebx) = h + S1 + ch + K[i] + W[i]
    add w19, w24, w8
    add w19, w19, w2
    ldr w15, [x20, x3, lsl #2]
    add w19, w19, w15
    ldr w15, [x28, x3, lsl #2]
    add w19, w19, w15

// S0 = ror(a,2) ^ ror(a,13) ^ ror(a,22)
    mov w8, w4
    mov w2, w4
    mov w1, w4
    ror w8, w8, #2
    ror w2, w2, #13
    ror w1, w1, #22
    eor w8, w8, w2
    eor w8, w8, w1

// maj = (a & b) | (c & (a | b))
    mov w2, w4
    orr w2, w2, w5
    and w2, w2, w9
    mov w1, w4
    and w1, w1, w5
    orr w2, w2, w1

// temp2 (eax) = S0 + maj
    add w8, w8, w2

// Shift registers
    mov w24, w23    // h = g
    mov w23, w22    // g = f
    mov w22, w21    // f = e
    add w21, w10, w19    // e = d + temp1
    mov w10, w9    // d = c
    mov w9, w5    // c = b
    mov w5, w4    // b = a
    add w4, w19, w8    // a = temp1 + temp2

    add w3, w3, #1
    cmp w3, #64
    b.lo sha256_compress.round

// Add back to state
    ldr x0, [x28, #256]
    ldr w14, [x0]
    add w14, w14, w4
    str w14, [x0]
    ldr w14, [x0, #4]
    add w14, w14, w5
    str w14, [x0, #4]
    ldr w14, [x0, #8]
    add w14, w14, w9
    str w14, [x0, #8]
    ldr w14, [x0, #12]
    add w14, w14, w10
    str w14, [x0, #12]
    ldr w14, [x0, #16]
    add w14, w14, w21
    str w14, [x0, #16]
    ldr w14, [x0, #20]
    add w14, w14, w22
    str w14, [x0, #20]
    ldr w14, [x0, #24]
    add w14, w14, w23
    str w14, [x0, #24]
    ldr w14, [x0, #28]
    add w14, w14, w24
    str w14, [x0, #28]

    add x28, x28, #264
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// sha256_update(rdi=ctx, rsi=data, rdx=len)
sha256_update:
    cbz x2, sha256_update.ret_fast
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // ctx
    mov x21, x1    // data
    mov x22, x2    // len
    ldr x14, [x19, #32]    // total_bytes += len
    add x14, x14, x22
    str x14, [x19, #32]

// If partial buffer has bytes, fill to 64 first
    ldr w8, [x19, #104]    // buflen
    cbz w8, sha256_update.full_blocks
    mov w3, #64
    sub w3, w3, w8    // space = 64 - buflen
    cmp x22, x3
    b.lo sha256_update.copy_tail
// Fill buffer to 64 and compress
    add x0, x19, x8
    add x0, x0, #40
    mov x1, x21
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x21, x21, x3
    sub x22, x22, x3
    str wzr, [x19, #104]
    mov x0, x19
    add x1, x19, #40
    call sha256_compress

sha256_update.full_blocks:
    cmp x22, #64
    b.lo sha256_update.copy_tail
    mov x0, x19
    mov x1, x21
    call sha256_compress
    add x21, x21, #64
    sub x22, x22, #64
    b sha256_update.full_blocks

sha256_update.copy_tail:
    cbz x22, sha256_update.done
    ldr w8, [x19, #104]
    add x0, x19, x8
    add x0, x0, #40
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr w14, [x19, #104]
    add w14, w14, w22
    str w14, [x19, #104]
sha256_update.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
sha256_update.ret_fast:
    return

// sha256_final(rdi=ctx, rsi=out32)
sha256_final:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8    // 16B stack align
    mov x19, x0    // ctx
    mov x21, x1    // out32

    ldr w8, [x19, #104]    // buflen
    mov w14, #128
    add x16, x19, x8
    strb w14, [x16, #40]
    add w8, w8, #1
    cmp w8, #56
    b.ls sha256_final.pad_zero
// Zero to 64 and compress
    add x0, x19, x8
    add x0, x0, #40
    mov w1, #64
    sub w1, w1, w8
    call mem_zero
    mov x0, x19
    add x1, x19, #40
    call sha256_compress
    mov w8, #0
sha256_final.pad_zero:
    add x0, x19, x8
    add x0, x0, #40
    mov w1, #56
    sub w1, w1, w8
    call mem_zero

// Append bit length (big-endian 64-bit)
    ldr x8, [x19, #32]
    lsl x8, x8, #3
    rev x8, x8
    str x8, [x19, #96]

    mov x0, x19
    add x1, x19, #40
    call sha256_compress

// Serialize H[0..7] big-endian to out32
    mov w3, #0
sha256_final.out_loop:
    ldr w8, [x19, x3, lsl #2]
    rev w8, w8
    str w8, [x21, x3, lsl #2]
    add w3, w3, #1
    cmp w3, #8
    b.lo sha256_final.out_loop

    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// sha256_oneshot(rdi=data, rsi=len, rdx=out32)
sha256_oneshot:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #112    // sub rsp, SHA256_CTX_SIZE  ; 112B (aligned since 3 pushes + 112 = 136 -> wait: 8 + 24 + 112 = 144 = 16*9!)
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x0, x28
    call sha256_init
    mov x0, x28
    mov x1, x19
    mov x2, x21
    call sha256_update
    mov x0, x28
    mov x1, x22
    call sha256_final
    add x28, x28, #112    // add rsp, SHA256_CTX_SIZE
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: sha256_snapshot(rdi=ctx, rsi=out32) - hashes copy of ctx without mutating ctx
sha256_snapshot:
    str x19, [x28, #-8]!
    sub x28, x28, #112    // sub rsp, SHA256_CTX_SIZE  ; 8 + 8 + 112 = 128 (16B aligned)
    mov x19, x1
    mov x1, x0
    mov x0, x28
    mov w2, #112    // mov edx, SHA256_CTX_SIZE
    call mem_copy
    mov x0, x28
    mov x1, x19
    call sha256_final
    add x28, x28, #112    // add rsp, SHA256_CTX_SIZE
    ldr x19, [x28], #8
    return

// ============================================================================
// SECTION 2: HMAC-SHA256 & HKDF (RFC 2104, RFC 5869, RFC 8446)
// ============================================================================

// hmac_sha256(rdi=key, rsi=key_len, rdx=data, rcx=data_len, r8=out32)
hmac_sha256:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #208    // [0..63] k_pad, [64..175] sha_ctx, [176..207] inner_hash
    mov x21, x0    // key
    mov x22, x1    // key_len
    mov x23, x2    // data
    mov x24, x3    // data_len
    mov x19, x4    // out32

// Zero k_pad[64]
    mov x0, x28
    mov w1, #64
    call mem_zero

// If key_len > 64: k_pad = SHA256(key), else copy key
    cmp x22, #64
    b.ls hmac_sha256.key_short
    mov x0, x21
    mov x1, x22
    mov x2, x28
    call sha256_oneshot
    b hmac_sha256.xor_ipad
hmac_sha256.key_short:
    mov x0, x28
    mov x1, x21
    mov x2, x22
    call mem_copy

hmac_sha256.xor_ipad:
    movz x8, #0x3636
    movk x8, #0x3636, lsl #16
    movk x8, #0x3636, lsl #32
    movk x8, #0x3636, lsl #48
    mov w3, #0
hmac_sha256.ipad_loop:
    ldr x14, [x28, x3, lsl #3]
    eor x14, x14, x8
    str x14, [x28, x3, lsl #3]
    add w3, w3, #1
    cmp w3, #8
    b.lo hmac_sha256.ipad_loop

// inner = SHA256(k_ipad || data)
    add x0, x28, #64
    call sha256_init
    add x0, x28, #64
    mov x1, x28
    mov w2, #64
    call sha256_update
    add x0, x28, #64
    mov x1, x23
    mov x2, x24
    call sha256_update
    add x0, x28, #64
    add x1, x28, #176
    call sha256_final

// Switch k_pad from ipad (0x36) to opad (0x5c): XOR with 0x6a
    movz x8, #0x6a6a
    movk x8, #0x6a6a, lsl #16
    movk x8, #0x6a6a, lsl #32
    movk x8, #0x6a6a, lsl #48
    mov w3, #0
hmac_sha256.opad_loop:
    ldr x14, [x28, x3, lsl #3]
    eor x14, x14, x8
    str x14, [x28, x3, lsl #3]
    add w3, w3, #1
    cmp w3, #8
    b.lo hmac_sha256.opad_loop

// out32 = SHA256(k_opad || inner)
    add x0, x28, #64
    call sha256_init
    add x0, x28, #64
    mov x1, x28
    mov w2, #64
    call sha256_update
    add x0, x28, #64
    add x1, x28, #176
    mov w2, #32
    call sha256_update
    add x0, x28, #64
    mov x1, x19
    call sha256_final

    add x28, x28, #208
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// hkdf_extract(rdi=salt, rsi=salt_len, rdx=ikm, rcx=ikm_len, r8=out_prk32)
hkdf_extract:
    cbz x0, hkdf_extract.use_zero
    cbnz x1, hmac_sha256
hkdf_extract.use_zero:
    adrp x0, zero32
    add x0, x0, :lo12:zero32
    mov w1, #32
    b hmac_sha256

// hkdf_expand(rdi=prk32, rsi=info, rdx=info_len, rcx=out, r8=out_len)
// Streaming HMAC per block T(i) = HMAC(prk, T(i-1) || info || byte(i))
hkdf_expand:
    cbz x4, hkdf_expand.ret_fast
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack layout (320 bytes; 8+48+320 = 376? Wait: 6 pushes = 48B, +8 ret = 56B -> need 328B for 16B align!)
    sub x28, x28, #328
// [rsp + 0..63]   : k_ipad[64]
// [rsp + 64..127] : k_opad[64]
// [rsp + 128..239]: sha_ctx[112]
// [rsp + 240..271]: t_block[32]
// [rsp + 272..303]: inner_hash[32]
// [rsp + 304]     : counter byte (1..255)
// [rsp + 312]     : out_ptr
// [rsp + 320]     : out_rem

    mov x21, x1    // info
    mov x22, x2    // info_len
    str x3, [x28, #312]    // out_ptr
    str x4, [x28, #320]    // out_rem
    mov x19, x0    // prk32

// Prepare k_ipad and k_opad from 32-byte PRK
    mov x0, x28
    mov w1, #128
    call mem_zero
    mov x0, x28
    mov x1, x19
    mov w2, #32
    call mem_copy
    add x0, x28, #64
    mov x1, x19
    mov w2, #32
    call mem_copy

    movz x8, #0x3636
    movk x8, #0x3636, lsl #16
    movk x8, #0x3636, lsl #32
    movk x8, #0x3636, lsl #48
    movz x2, #0x5c5c
    movk x2, #0x5c5c, lsl #16
    movk x2, #0x5c5c, lsl #32
    movk x2, #0x5c5c, lsl #48
    mov w3, #0
hkdf_expand.prep_pads:
    ldr x14, [x28, x3, lsl #3]
    eor x14, x14, x8
    str x14, [x28, x3, lsl #3]
    add x16, x28, x3, lsl #3
    ldr x14, [x16, #64]
    eor x14, x14, x2
    str x14, [x16, #64]
    add w3, w3, #1
    cmp w3, #8
    b.lo hkdf_expand.prep_pads

    mov w23, #1    // counter i = 1
hkdf_expand.block_loop:
    ldr x24, [x28, #320]
    cbz x24, hkdf_expand.done

// Inner SHA256(k_ipad || (i>1 ? t_block : "") || info || byte(i))
    add x0, x28, #128
    call sha256_init
    add x0, x28, #128
    mov x1, x28
    mov w2, #64
    call sha256_update
    cmp w23, #1
    b.eq hkdf_expand.skip_tprev
    add x0, x28, #128
    add x1, x28, #240
    mov w2, #32
    call sha256_update
hkdf_expand.skip_tprev:
    add x0, x28, #128
    mov x1, x21
    mov x2, x22
    call sha256_update
    strb w23, [x28, #304]
    add x0, x28, #128
    add x1, x28, #304
    mov w2, #1
    call sha256_update
    add x0, x28, #128
    add x1, x28, #272
    call sha256_final

// Outer SHA256(k_opad || inner_hash) -> t_block
    add x0, x28, #128
    call sha256_init
    add x0, x28, #128
    add x1, x28, #64
    mov w2, #64
    call sha256_update
    add x0, x28, #128
    add x1, x28, #272
    mov w2, #32
    call sha256_update
    add x0, x28, #128
    add x1, x28, #240
    call sha256_final

// Copy min(32, out_rem) bytes to out_ptr
    ldr x2, [x28, #320]
    cmp x2, #32
    b.ls hkdf_expand.copy_out
    mov w2, #32
hkdf_expand.copy_out:
    ldr x0, [x28, #312]
    add x1, x28, #240
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    ldr x14, [x28, #312]
    add x14, x14, x2
    str x14, [x28, #312]
    ldr x14, [x28, #320]
    sub x14, x14, x2
    str x14, [x28, #320]
    add w23, w23, #1
    b hkdf_expand.block_loop

hkdf_expand.done:
    add x28, x28, #328
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
hkdf_expand.ret_fast:
    return

// hkdf_expand_label(rdi=secret32, rsi=label, rdx=label_len, rcx=context, r8=context_len, r9=out, [rsp+8]=out_len)
// RFC 8446 Section 7.1 HkdfLabel format. 7th arg out_len is on stack at [rbp+16].
hkdf_expand_label:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #536    // 528B HkdfLabel buf + 8B align (push rbp + 5 regs = 48B + 8 ret = 56B; +536 = 592 = 16*37)

    mov x21, x0    // secret32
    mov x22, x5    // out
    ldr x23, [x20, #16]    // out_len (7th arg)
    mov x19, x3    // context
    mov x24, x4    // context_len

// Header: uint16 BE out_len, uint8 (6 + label_len), "tls13 "
    mov w8, w23
    lsr w8, w8, #8
    strb w8, [x28]
    strb w23, [x28, #1]
    add w8, w2, #6
    strb w8, [x28, #2]

// Copy "tls13 " (6 bytes)
    adrp x16, lbl_tls13_prefix
    ldr w8, [x16, :lo12:lbl_tls13_prefix]
    str w8, [x28, #3]
    adrp x16, lbl_tls13_prefix+4
    ldrh w14, [x16, :lo12:lbl_tls13_prefix+4]
    bfi x8, x14, #0, #16
    strh w8, [x28, #7]

// Copy label
    str x2, [x28, #-8]!
    add x0, x28, #17    // +8 from push rdx -> rsp_orig + 9
    ldr x2, [x28]
    call mem_copy
    ldr x2, [x28], #8    // label_len

// Write context_len and copy context
    add x3, x2, #9
    strb w24, [x28, x3]
    add x3, x3, #1
    str x3, [x28, #-8]!
    add x0, x28, x3
    add x0, x0, #8
    mov x1, x19
    mov x2, x24
    call mem_copy
    ldr x3, [x28], #8
    add x3, x3, x24    // total info_len = 10 + label_len + context_len

// Call hkdf_expand(secret32, buf, info_len, out, out_len)
    mov x0, x21
    mov x1, x28
    mov x2, x3
    mov x3, x22
    mov x4, x23
    call hkdf_expand

    add x28, x28, #536
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 3: X25519 (RFC 7748) - Field Arithmetic mod p = 2^255 - 19
// Representation: 4 x uint64 little-endian limbs in [0, 2^256 - 1]
// Reduction identity: 2^256 == 38 (mod p)
// ============================================================================

// fe_add(rdi=out, rsi=a, rdx=b)
fe_add:
    ldr x4, [x1]
    ldr x5, [x1, #8]
    ldr x9, [x1, #16]
    ldr x10, [x1, #24]
    ldr x15, [x2]
    adds x4, x4, x15
    ldr x15, [x2, #8]
    adcs x5, x5, x15
    ldr x15, [x2, #16]
    adcs x9, x9, x15
    ldr x15, [x2, #24]
    adcs x10, x10, x15
    mov w8, #38
    mov w3, #0    // mov preserves CF!
    csel x8, x3, x8, cc
    adds x4, x4, x8
    adcs x5, x5, xzr
    adcs x9, x9, xzr
    adcs x10, x10, xzr
    mov w8, #38
    csel x8, x3, x8, cc
    add x4, x4, x8    // guaranteed no carry
    str x4, [x0]
    str x5, [x0, #8]
    str x9, [x0, #16]
    str x10, [x0, #24]
    return

// fe_sub(rdi=out, rsi=a, rdx=b)
fe_sub:
    ldr x4, [x1]
    ldr x5, [x1, #8]
    ldr x9, [x1, #16]
    ldr x10, [x1, #24]
    ldr x15, [x2]
    subs x4, x4, x15
    ldr x15, [x2, #8]
    sbcs x5, x5, x15
    ldr x15, [x2, #16]
    sbcs x9, x9, x15
    ldr x15, [x2, #24]
    sbcs x10, x10, x15
    mov w8, #38
    mov w3, #0    // mov preserves CF!
    csel x8, x3, x8, hs
    subs x4, x4, x8
    sbcs x5, x5, xzr
    sbcs x9, x9, xzr
    sbcs x10, x10, xzr
    mov w8, #38
    csel x8, x3, x8, hs
    sub x4, x4, x8    // guaranteed no borrow
    str x4, [x0]
    str x5, [x0, #8]
    str x9, [x0, #16]
    str x10, [x0, #24]
    return

// fe_mul(rdi=out, rsi=a, rdx=b) - 256x256->512 multiply + fold mod 2^255-19
fe_mul:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #72    // [rsp+0..63] t[8], [rsp+64] out
    str x0, [x28, #64]
    mov x23, x1    // a
    mov x24, x2    // b

// Zero t[0..7]
    mov w8, #0
    str x8, [x28]
    str x8, [x28, #8]
    str x8, [x28, #16]
    str x8, [x28, #24]
    str x8, [x28, #32]
    str x8, [x28, #40]
    str x8, [x28, #48]
    str x8, [x28, #56]

// Schoolbook 4x4 multiply: for i = 0..3, accumulate a[i] * b[0..3] into t[i..i+4]
    mov w3, #0
fe_mul.mul_i:
    ldr x20, [x23, x3, lsl #3]    // a[i]
    mov w4, #0    // carry = 0
    mov w19, #0    // j = 0
fe_mul.mul_j:
    mov x8, x20
    ldr x14, [x24, x19, lsl #3]    // rdx:rax = a[i] * b[j]
    umulh x12, x8, x14
    mul x8, x8, x14
    mov x2, x12
    add x5, x3, x19
    ldr x15, [x28, x5, lsl #3]
    adds x8, x8, x15
    adc x2, x2, xzr
    adds x8, x8, x4
    adc x2, x2, xzr
    str x8, [x28, x5, lsl #3]
    mov x4, x2
    add w19, w19, #1
    cmp w19, #4
    b.lo fe_mul.mul_j
    add x5, x3, #4
    str x4, [x28, x5, lsl #3]
    add w3, w3, #1
    cmp w3, #4
    b.lo fe_mul.mul_i

// Fold t[4..7] * 38 into t[0..3], tracking top carry in r12
    ldr x4, [x28]
    ldr x5, [x28, #8]
    ldr x9, [x28, #16]
    ldr x10, [x28, #24]
    mov w19, #38

// t[4] * 38 -> add to (r8, r9, r10, r11, r12)
    ldr x8, [x28, #32]
    umulh x12, x8, x19
    mul x8, x8, x19
    mov x2, x12
    mov w21, #0
    adds x4, x4, x8
    adcs x5, x5, x2
    adcs x9, x9, xzr
    adcs x10, x10, xzr
    adc x21, x21, xzr

// t[5] * 38 -> add to (r9, r10, r11, r12)
    ldr x8, [x28, #40]
    umulh x12, x8, x19
    mul x8, x8, x19
    mov x2, x12
    adds x5, x5, x8
    adcs x9, x9, x2
    adcs x10, x10, xzr
    adc x21, x21, xzr

// t[6] * 38 -> add to (r10, r11, r12)
    ldr x8, [x28, #48]
    umulh x12, x8, x19
    mul x8, x8, x19
    mov x2, x12
    adds x9, x9, x8
    adcs x10, x10, x2
    adc x21, x21, xzr

// t[7] * 38 -> add to (r11, r12)
    ldr x8, [x28, #56]
    umulh x12, x8, x19
    mul x8, x8, x19
    mov x2, x12
    adds x10, x10, x8
    adc x21, x21, x2

// Fold r12 * 38 into (r8..r11); r12 <= 38 so r12*38 <= 1444
    mov x13, #38
    mul x21, x21, x13
    adds x4, x4, x21
    adcs x5, x5, xzr
    adcs x9, x9, xzr
    adcs x10, x10, xzr
// Final carry (0 or 1): if carry, r8..r11 < 1444 so +38 cannot carry
    mov w8, #38
    mov w3, #0    // mov preserves CF!
    csel x8, x3, x8, cc
    add x4, x4, x8

    ldr x0, [x28, #64]
    str x4, [x0]
    str x5, [x0, #8]
    str x9, [x0, #16]
    str x10, [x0, #24]

    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// fe_sq(rdi=out, rsi=a)
fe_sq:
    mov x2, x1
    b fe_mul

// fe_reduce(rdi=a) - canonical constant-time reduction mod 2^255 - 19
fe_reduce:
    ldr x4, [x0]
    ldr x5, [x0, #8]
    ldr x9, [x0, #16]
    ldr x10, [x0, #24]

// Step 1: fold bit 255 (top bit of r11) * 19 into r8..r11
    mov x8, x10
    lsr x8, x8, #63
    mov x13, #19
    mul x8, x8, x13
    ubfx x15, x10, #63, #1    // clear bit 63
    and x10, x10, #0x7fffffffffffffff
    adds x4, x4, x8
    adcs x5, x5, xzr
    adcs x9, x9, xzr
    adc x10, x10, xzr    // now a <= 2^255 + 18

// Step 2: t = a + 19; if bit 255 of t is 1, replace a with (t & (2^255 - 1))
    mov x8, x4
    mov x3, x5
    mov x2, x9
    mov x1, x10
    adds x8, x8, #19
    adcs x3, x3, xzr
    adcs x2, x2, xzr
    adc x1, x1, xzr
    // CF = 1 iff a >= 2^255 - 19
    ubfx x15, x1, #63, #1
    and x1, x1, #0x7fffffffffffffff
    negs wzr, w15
    csel x4, x8, x4, lo
    csel x5, x3, x5, lo
    csel x9, x2, x9, lo
    csel x10, x1, x10, lo

    str x4, [x0]
    str x5, [x0, #8]
    str x9, [x0, #16]
    str x10, [x0, #24]
    return

// fe_cswap(rdi=swap_bit, rsi=a, rdx=b) - constant-time conditional swap of 32B elements
fe_cswap:
    neg x0, x0    // 0 -> 0, 1 -> -1 (all ones mask)
    mov w3, #0
fe_cswap.loop:
    ldr x8, [x1, x3, lsl #3]
    ldr x4, [x2, x3, lsl #3]
    mov x5, x8
    eor x5, x5, x4
    and x5, x5, x0
    eor x8, x8, x5
    eor x4, x4, x5
    str x8, [x1, x3, lsl #3]
    str x4, [x2, x3, lsl #3]
    add w3, w3, #1
    cmp w3, #4
    b.lo fe_cswap.loop
    return

// fe_inv(rdi=out, rsi=z) - compute z^(p-2) mod p, p-2 = 2^255 - 21 (only bits 2 and 4 are 0)
fe_inv:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #64    // [0..31] res, [32..63] z_copy
    mov x21, x0    // out
// Copy z in case out == z
    mov x0, x28
    mov w2, #32
    call mem_copy    // res = z
    add x0, x28, #32
    mov x1, x28
    mov w2, #32
    call mem_copy    // z_copy = z

    mov w19, #253    // bits 253 down to 0
fe_inv.inv_loop:
    mov x0, x28
    mov x1, x28
    call fe_sq
    cmp w19, #4
    b.eq fe_inv.skip_mul
    cmp w19, #2
    b.eq fe_inv.skip_mul
    mov x0, x28
    mov x1, x28
    add x2, x28, #32
    call fe_mul
fe_inv.skip_mul:
    subs w19, w19, #1
    b.pl fe_inv.inv_loop

    mov x0, x21
    mov x1, x28
    mov w2, #32
    call mem_copy

    add x28, x28, #64
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// x25519_scalarmult(rdi=out32, rsi=scalar32, rdx=u_coord32)
x25519_scalarmult:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack slots (15 * 32 = 480 bytes + 16 = 496; 8+48+496 = 552? Wait: 6 pushes = 48B + 8 = 56B; +488 = 544 = 16*34)
    sub x28, x28, #488
// [rsp + 0]   : k[32]
// [rsp + 32]  : x_1[32]
// [rsp + 64]  : x_2[32]
// [rsp + 96]  : z_2[32]
// [rsp + 128] : x_3[32]
// [rsp + 160] : z_3[32]
// [rsp + 192] : A[32]
// [rsp + 224] : AA[32]
// [rsp + 256] : B[32]
// [rsp + 288] : BB[32]
// [rsp + 320] : E[32]
// [rsp + 352] : C[32]
// [rsp + 384] : D[32]
// [rsp + 416] : DA[32]
// [rsp + 448] : CB[32]
// [rsp + 480] : out32

    str x0, [x28, #480]
    mov x21, x2    // u_coord32

// Copy and clamp scalar k
    mov x0, x28
    mov w2, #32
    call mem_copy
    ldrb w14, [x28]
    and w14, w14, #0xfffffff8
    strb w14, [x28]
    ldrb w14, [x28, #31]
    and w14, w14, #0xffffff7f
    strb w14, [x28, #31]
    ldrb w14, [x28, #31]
    orr w14, w14, #0x40
    strb w14, [x28, #31]

// Copy u_coord to x_1 and clear bit 255
    add x0, x28, #32
    mov x1, x21
    mov w2, #32
    call mem_copy
    ldrb w14, [x28, #63]
    and w14, w14, #0xffffff7f
    strb w14, [x28, #63]

// x_2 = 1, z_2 = 0, x_3 = x_1, z_3 = 1
    add x0, x28, #64
    mov w1, #128
    call mem_zero
    mov x14, #1    // x_2 = 1
    str x14, [x28, #64]
    mov x14, #1    // z_3 = 1
    str x14, [x28, #160]
    add x0, x28, #128
    add x1, x28, #32
    mov w2, #32
    call mem_copy    // x_3 = x_1

    mov w23, #0    // swap = 0
    mov w24, #254    // t = 254 down to 0

x25519_scalarmult.ladder:
// k_t = (k[t >> 3] >> (t & 7)) & 1
    mov w8, w24
    lsr w8, w8, #3
    ldrb w22, [x28, x8]
    mov w3, w24
    and w3, w3, #0x7
    lsr w22, w22, w3
    and w22, w22, #0x1    // r13d = k_t

    eor w23, w23, w22    // swap ^= k_t
    mov x0, x23
    add x1, x28, #64
    add x2, x28, #128
    call fe_cswap
    mov x0, x23
    add x1, x28, #96
    add x2, x28, #160
    call fe_cswap
    mov w23, w22    // swap = k_t

// A = x_2 + z_2
    add x0, x28, #192
    add x1, x28, #64
    add x2, x28, #96
    call fe_add
// AA = A^2
    add x0, x28, #224
    add x1, x28, #192
    call fe_sq
// B = x_2 - z_2
    add x0, x28, #256
    add x1, x28, #64
    add x2, x28, #96
    call fe_sub
// BB = B^2
    add x0, x28, #288
    add x1, x28, #256
    call fe_sq
// E = AA - BB
    add x0, x28, #320
    add x1, x28, #224
    add x2, x28, #288
    call fe_sub
// C = x_3 + z_3
    add x0, x28, #352
    add x1, x28, #128
    add x2, x28, #160
    call fe_add
// D = x_3 - z_3
    add x0, x28, #384
    add x1, x28, #128
    add x2, x28, #160
    call fe_sub
// DA = D * A
    add x0, x28, #416
    add x1, x28, #384
    add x2, x28, #192
    call fe_mul
// CB = C * B
    add x0, x28, #448
    add x1, x28, #352
    add x2, x28, #256
    call fe_mul
// x_3 = (DA + CB)^2  (use A as temp)
    add x0, x28, #192
    add x1, x28, #416
    add x2, x28, #448
    call fe_add
    add x0, x28, #128
    add x1, x28, #192
    call fe_sq
// z_3 = x_1 * (DA - CB)^2  (use A, B as temp)
    add x0, x28, #192
    add x1, x28, #416
    add x2, x28, #448
    call fe_sub
    add x0, x28, #256
    add x1, x28, #192
    call fe_sq
    add x0, x28, #160
    add x1, x28, #32
    add x2, x28, #256
    call fe_mul
// x_2 = AA * BB
    add x0, x28, #64
    add x1, x28, #224
    add x2, x28, #288
    call fe_mul
// z_2 = E * (AA + a24 * E)  (use A, B as temp)
    add x0, x28, #192
    add x1, x28, #320
    adrp x2, fe_a24
    add x2, x2, :lo12:fe_a24
    call fe_mul
    add x0, x28, #256
    add x1, x28, #224
    add x2, x28, #192
    call fe_add
    add x0, x28, #96
    add x1, x28, #320
    add x2, x28, #256
    call fe_mul

    subs w24, w24, #1
    b.pl x25519_scalarmult.ladder

// Final conditional swap
    mov x0, x23
    add x1, x28, #64
    add x2, x28, #128
    call fe_cswap
    mov x0, x23
    add x1, x28, #96
    add x2, x28, #160
    call fe_cswap

// out = x_2 * z_2^(p-2), then canonical reduce
    add x0, x28, #192
    add x1, x28, #96
    call fe_inv
    ldr x0, [x28, #480]
    add x1, x28, #64
    add x2, x28, #192
    call fe_mul
    ldr x0, [x28, #480]
    call fe_reduce

    add x28, x28, #488
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// x25519_base(rdi=out32, rsi=scalar32)
x25519_base:
    adrp x2, x25519_basepoint
    add x2, x2, :lo12:x25519_basepoint
    b x25519_scalarmult

// ============================================================================
// SECTION 4: ChaCha20, Poly1305 & AEAD_CHACHA20_POLY1305 (RFC 8439)
// ============================================================================

// chacha20_block(rdi=key32, rsi=counter_u32, rdx=nonce12, rcx=out64)
// SSE2 4-lane vectorized ChaCha20 block function.
// Leaves the 64-byte keystream in xmm0..xmm3 as well as storing it to [rcx].
chacha20_block:
// Load 4x4 state matrix into xmm0..xmm3
    adrp x16, chacha20_sigma
    ldr q0, [x16, :lo12:chacha20_sigma]
    ldr q1, [x0]
    ldr q2, [x0, #16]
    fmov s3, w1
    ldr s8, [x2]
    ldr d9, [x2, #4]
    zip1 v3.4s, v3.4s, v8.4s
    zip1 v3.2d, v3.2d, v9.2d

// Save initial state in xmm4..xmm7
    mov v4.16b, v0.16b
    mov v5.16b, v1.16b
    mov v6.16b, v2.16b
    mov v7.16b, v3.16b

// 10 double rounds (20 rounds)
    mov w8, #10
chacha20_block.rounds:
    call chacha20_block.qr    // Column round
    mov v17.s[0], v1.s[1]    // Diagonal align: rotl1, rot2, rotr1
    mov v17.s[1], v1.s[2]
    mov v17.s[2], v1.s[3]
    mov v17.s[3], v1.s[0]
    mov v1.16b, v17.16b
    ext v2.16b, v2.16b, v2.16b, #8
    mov v17.s[0], v3.s[3]
    mov v17.s[1], v3.s[0]
    mov v17.s[2], v3.s[1]
    mov v17.s[3], v3.s[2]
    mov v3.16b, v17.16b
    call chacha20_block.qr    // Diagonal round
    mov v17.s[0], v1.s[3]    // Un-align back to columns
    mov v17.s[1], v1.s[0]
    mov v17.s[2], v1.s[1]
    mov v17.s[3], v1.s[2]
    mov v1.16b, v17.16b
    ext v2.16b, v2.16b, v2.16b, #8
    mov v17.s[0], v3.s[1]
    mov v17.s[1], v3.s[2]
    mov v17.s[2], v3.s[3]
    mov v17.s[3], v3.s[0]
    mov v3.16b, v17.16b
    subs w8, w8, #1
    b.ne chacha20_block.rounds

// Add initial state and store 64 bytes
    add v0.4s, v0.4s, v4.4s
    add v1.4s, v1.4s, v5.4s
    add v2.4s, v2.4s, v6.4s
    add v3.4s, v3.4s, v7.4s

    str q0, [x3]
    str q1, [x3, #16]
    str q2, [x3, #32]
    str q3, [x3, #48]
    return

chacha20_block.qr:
// 4 parallel quarter-rounds on (xmm0, xmm1, xmm2, xmm3), scratch xmm8
    add v0.4s, v0.4s, v1.4s
    eor v3.16b, v3.16b, v0.16b
    mov v17.16b, v3.16b    // rotl32(d, 16)
    mov v17.h[0], v3.h[1]
    mov v17.h[1], v3.h[0]
    mov v17.h[2], v3.h[3]
    mov v17.h[3], v3.h[2]
    mov v3.16b, v17.16b
    mov v17.16b, v3.16b
    mov v17.h[4], v3.h[5]
    mov v17.h[5], v3.h[4]
    mov v17.h[6], v3.h[7]
    mov v17.h[7], v3.h[6]
    mov v3.16b, v17.16b

    add v2.4s, v2.4s, v3.4s
    eor v1.16b, v1.16b, v2.16b
    mov v8.16b, v1.16b
    shl v1.4s, v1.4s, #12    // rotl32(b, 12)
    ushr v8.4s, v8.4s, #20
    orr v1.16b, v1.16b, v8.16b

    add v0.4s, v0.4s, v1.4s
    eor v3.16b, v3.16b, v0.16b
    mov v8.16b, v3.16b
    shl v3.4s, v3.4s, #8    // rotl32(d, 8)
    ushr v8.4s, v8.4s, #24
    orr v3.16b, v3.16b, v8.16b

    add v2.4s, v2.4s, v3.4s
    eor v1.16b, v1.16b, v2.16b
    mov v8.16b, v1.16b
    shl v1.4s, v1.4s, #7    // rotl32(b, 7)
    ushr v8.4s, v8.4s, #25
    orr v1.16b, v1.16b, v8.16b
    return

// chacha20_xor(rdi=key32, rsi=counter_u32, rdx=nonce12, rcx=in_buf, r8=out_buf, r9=len)
// Safe for in-place encryption (in_buf == out_buf).
chacha20_xor:
    cbz x5, chacha20_xor.ret_fast
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #72    // [0..63] keystream (6 pushes + 8 + 72 = 128, 16B aligned)
    mov x21, x0    // key32
    mov w19, w1    // counter_u32
    mov x20, x2    // nonce12
    mov x22, x3    // in_buf
    mov x23, x4    // out_buf
    mov x24, x5    // rem len

chacha20_xor.blk_loop:
    cbz x24, chacha20_xor.done
    mov x0, x21
    mov w1, w19
    mov x2, x20
    mov x3, x28
    call chacha20_block
    add w19, w19, #1

    cmp x24, #64
    b.lo chacha20_xor.tail_xor
    ldr q4, [x22]
    ldr q5, [x22, #16]
    ldr q6, [x22, #32]
    ldr q7, [x22, #48]
    eor v0.16b, v0.16b, v4.16b
    eor v1.16b, v1.16b, v5.16b
    eor v2.16b, v2.16b, v6.16b
    eor v3.16b, v3.16b, v7.16b
    str q0, [x23]
    str q1, [x23, #16]
    str q2, [x23, #32]
    str q3, [x23, #48]
    add x22, x22, #64
    add x23, x23, #64
    sub x24, x24, #64
    b chacha20_xor.blk_loop

chacha20_xor.tail_xor:
    mov w2, #0
chacha20_xor.xb_loop:
    ldrb w14, [x22, x2]
    bfi x8, x14, #0, #8
    ldrb w15, [x28, x2]
    eor w14, w8, w15
    bfi x8, x14, #0, #8
    strb w8, [x23, x2]
    add x2, x2, #1
    cmp x2, x24
    b.lo chacha20_xor.xb_loop

chacha20_xor.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
chacha20_xor.ret_fast:
    return

// ----------------------------------------------------------------------------
// Poly1305 (RFC 8439) - 3x64-bit limbs mod 2^130 - 5
// Internal state struct on stack (40 bytes):
//   [0]  h0, [8]  h1, [16] h2  (accumulator, invariant h2 <= 4)
//   [24] r0, [32] r1           (clamped r)
// ----------------------------------------------------------------------------

// Internal: poly1305_init_state(rdi=st40, rsi=key32)
poly1305_init_state:
    mov w8, #0
    str x8, [x0]
    str x8, [x0, #8]
    str x8, [x0, #16]
    movn x8, #0xf000, lsl #16
    movk x8, #0xfffc, lsl #32
    movk x8, #0xfff, lsl #48
    ldr x15, [x1]
    and x8, x8, x15
    str x8, [x0, #24]
    mov x8, #0xffffffc0ffffffc
    ldr x15, [x1, #8]
    and x8, x8, x15
    str x8, [x0, #32]
    return

// Internal: poly1305_block(rdi=st40, rsi=blk_ptr, rdx=blk_len_1_to_16)
// Adds (blk || 0x01) to h and multiplies by r mod (2^130 - 5).
poly1305_block:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #24    // 24-byte zero-padded block buffer

// Build 24-byte padded block with trailing 0x01 byte
    mov w8, #0
    str x8, [x28]
    str x8, [x28, #8]
    str x8, [x28, #16]
    mov w3, #0
poly1305_block.copy_b:
    cmp x3, x2
    b.hs poly1305_block.set_one
    ldrb w14, [x1, x3]
    bfi x8, x14, #0, #8
    strb w8, [x28, x3]
    add x3, x3, #1
    b poly1305_block.copy_b
poly1305_block.set_one:
    mov w14, #1
    strb w14, [x28, x2]

// h += blk
    ldr x4, [x0]
    ldr x5, [x0, #8]
    ldr x9, [x0, #16]
    ldr x15, [x28]
    adds x4, x4, x15
    ldr x15, [x28, #8]
    adcs x5, x5, x15
    ldr x15, [x28, #16]    // r10 <= 6
    adc x9, x9, x15

    ldr x10, [x0, #24]    // r0
    ldr x21, [x0, #32]    // r1

// Compute (p0, p1, p2, p3) = (r8, r9, r10) * (r11, r12)
// d0 = h0 * r0 -> r13 (p0), r14 (p1)
    mov x8, x4
    umulh x12, x8, x10
    mul x8, x8, x10
    mov x2, x12
    mov x22, x8
    mov x23, x2
    mov w24, #0    // p2 = 0
    mov w19, #0    // p3 = 0

// d1 = h1 * r0 -> add to (p1, p2, p3)
    mov x8, x5
    umulh x12, x8, x10
    mul x8, x8, x10
    mov x2, x12
    adds x23, x23, x8
    adcs x24, x24, x2
    adc x19, x19, xzr

// d2 = h2 * r0 -> fits in 64 bits (h2<=6, r0<2^60), add to (p2, p3)
    mov x8, x9
    umulh x12, x8, x10
    mul x8, x8, x10
    mov x2, x12
    adds x24, x24, x8
    adc x19, x19, x2

// e0 = h0 * r1 -> add to (p1, p2, p3)
    mov x8, x4
    umulh x12, x8, x21
    mul x8, x8, x21
    mov x2, x12
    adds x23, x23, x8
    adcs x24, x24, x2
    adc x19, x19, xzr

// e1 = h1 * r1 -> add to (p2, p3)
    mov x8, x5
    umulh x12, x8, x21
    mul x8, x8, x21
    mov x2, x12
    adds x24, x24, x8
    adc x19, x19, x2

// e2 = h2 * r1 -> add to p3
    mov x8, x9
    umulh x12, x8, x21
    mul x8, x8, x21
    mov x2, x12
    add x19, x19, x8

// Reduce (p0=r13, p1=r14, p2=r15, p3=rbx) mod 2^130 - 5:
// Low 130 bits: h0 = p0, h1 = p1, h2 = p2 & 3
// High quotient Q = (p2 >> 2) | (p3 << 62), q1 = p3 >> 2
    mov x4, x22
    mov x5, x23
    mov x9, x24
    and x9, x9, #0x3

    extr x24, x19, x24, #2    // q0
    lsr x19, x19, #2    // q1

// Add 5 * (q0 + q1 * 2^64) to (r8, r9, r10)
    mov w20, #5
    mov x8, x24
    umulh x12, x8, x20    // rdx:rax = 5 * q0
    mul x8, x8, x20
    mov x2, x12
    adds x4, x4, x8
    adcs x5, x5, x2
    adc x9, x9, xzr

    mov x8, x19
    umulh x12, x8, x20    // rdx:rax = 5 * q1
    mul x8, x8, x20
    mov x2, x12
    adds x5, x5, x8
    adc x9, x9, x2    // invariant: r10 <= 4

    str x4, [x0]
    str x5, [x0, #8]
    str x9, [x0, #16]

    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// Internal: poly1305_finish(rdi=st40, rsi=key32, rdx=out16)
poly1305_finish:
    ldr x4, [x0]
    ldr x5, [x0, #8]
    ldr x9, [x0, #16]

// Fold h2 >= 4 into h0..h2
    mov x8, x9
    lsr x8, x8, #2
    mov x13, #5
    mul x8, x8, x13
    and x9, x9, #0x3
    adds x4, x4, x8
    adcs x5, x5, xzr
    adc x9, x9, xzr    // now 0 <= h < 2^130

// Constant-time subtract p = 2^130 - 5 if h >= p:
// g = h + 5; if g2 >= 4 then h = (g0, g1)
    mov x8, x4
    mov x3, x5
    mov x10, x9
    adds x8, x8, #5
    adcs x3, x3, xzr
    adc x10, x10, xzr
    cmp x10, #4
    csel x4, x8, x4, hs
    csel x5, x3, x5, hs

// Add s = key[16..31] mod 2^128
    ldr x15, [x1, #16]
    adds x4, x4, x15
    ldr x15, [x1, #24]
    adc x5, x5, x15
    str x4, [x2]
    str x5, [x2, #8]
    return

// poly1305_mac(rdi=key32, rsi=msg, rdx=msg_len, rcx=out16)
poly1305_mac:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #56    // [0..39] st40 + 16B align (32 + 8 + 56 = 96)
    mov x21, x0    // key32
    mov x22, x1    // msg
    mov x23, x2    // msg_len
    mov x19, x3    // out16

    mov x0, x28
    mov x1, x21
    call poly1305_init_state

poly1305_mac.loop:
    cbz x23, poly1305_mac.fin
    mov x2, x23
    cmp x2, #16
    b.ls poly1305_mac.do_blk
    mov w2, #16
poly1305_mac.do_blk:
    mov x0, x28
    mov x1, x22
    str x2, [x28, #-8]!
    call poly1305_block
    ldr x2, [x28], #8
    add x22, x22, x2
    sub x23, x23, x2
    b poly1305_mac.loop

poly1305_mac.fin:
    mov x0, x28
    mov x1, x21
    mov x2, x19
    call poly1305_finish

    add x28, x28, #56
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: poly1305_feed_padded16(rdi=st40, rsi=data, rdx=len)
// Feeds data padded with zero bytes to a multiple of 16 bytes into Poly1305.
poly1305_feed_padded16:
    cbz x2, poly1305_feed_padded16.ret_fast
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #16    // 16-byte pad buffer (3 pushes = 24 + 8 + 16 = 48 = 16*3)
    mov x19, x0    // st40
    mov x21, x1    // data
    mov x22, x2    // rem
poly1305_feed_padded16.full16:
    cmp x22, #16
    b.lo poly1305_feed_padded16.tail
    mov x0, x19
    mov x1, x21
    mov w2, #16
    call poly1305_block
    add x21, x21, #16
    sub x22, x22, #16
    b poly1305_feed_padded16.full16
poly1305_feed_padded16.tail:
    cbz x22, poly1305_feed_padded16.done
    str xzr, [x28]
    str xzr, [x28, #8]
    mov x0, x28
    mov x1, x21
    mov x2, x22
    call mem_copy
    mov x0, x19
    mov x1, x28
    mov w2, #16
    call poly1305_block
poly1305_feed_padded16.done:
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
poly1305_feed_padded16.ret_fast:
    return

// Internal: poly1305_aead_mac(rdi=otk32, rsi=aad, rdx=aad_len, rcx=ct, r8=ct_len, r9=out_tag16)
poly1305_aead_mac:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #72    // [0..39] st40, [40..55] lens16, [56] out_tag16 (48+8+72=128)
    mov x19, x0    // otk32
    mov x21, x1    // aad
    mov x22, x2    // aad_len
    mov x23, x3    // ct
    mov x24, x4    // ct_len
    str x5, [x28, #56]    // out_tag16

    mov x0, x28
    mov x1, x19
    call poly1305_init_state

    mov x0, x28
    mov x1, x21
    mov x2, x22
    call poly1305_feed_padded16

    mov x0, x28
    mov x1, x23
    mov x2, x24
    call poly1305_feed_padded16

// 16-byte length trailer: le64(aad_len) || le64(ct_len)
    str x22, [x28, #40]
    str x24, [x28, #48]
    mov x0, x28
    add x1, x28, #40
    mov w2, #16
    call poly1305_block

    mov x0, x28
    mov x1, x19
    ldr x2, [x28, #56]
    call poly1305_finish

    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// aead_chacha20_poly1305_encrypt(rdi=key32, rsi=nonce12, rdx=aad, rcx=aad_len,
//                                r8=pt, r9=pt_len, [rsp+8]=ct, [rsp+16]=tag16)
aead_chacha20_poly1305_encrypt:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // [0..63] block0 (otk in [0..31]) + 8B align (48+8+72=128)
    mov x19, x0    // key32
    mov x21, x1    // nonce12
    mov x22, x2    // aad
    mov x23, x3    // aad_len
    mov x24, x5    // pt_len

// 1. Encrypt plaintext with counter=1 (before overwriting r8)
    mov x3, x4    // in = pt
    ldr x4, [x20, #16]    // out = ct
    mov x5, x24    // len = pt_len
    mov x0, x19
    mov w1, #1
    mov x2, x21
    call chacha20_xor

// 2. Generate Poly1305 one-time key with counter=0
    mov x0, x19
    mov w1, #0
    mov x2, x21
    mov x3, x28
    call chacha20_block

// 3. Compute Poly1305 tag
    mov x0, x28    // otk32
    mov x1, x22    // aad
    mov x2, x23    // aad_len
    ldr x3, [x20, #16]    // ct
    mov x4, x24    // ct_len
    ldr x5, [x20, #24]    // tag16
    call poly1305_aead_mac

    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// aead_chacha20_poly1305_decrypt(rdi=key32, rsi=nonce12, rdx=aad, rcx=aad_len,
//                                r8=ct, r9=ct_len, [rsp+8]=tag16, [rsp+16]=pt) -> rax (0 ok, -1 bad tag)
aead_chacha20_poly1305_decrypt:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88    // [0..63] block0, [64..79] expected_tag16, [80] ct_ptr (48+8+88=144)
    mov x19, x0    // key32
    mov x21, x1    // nonce12
    mov x22, x2    // aad
    mov x23, x3    // aad_len
    str x4, [x28, #80]    // ct
    mov x24, x5    // ct_len

// 1. Generate Poly1305 one-time key with counter=0
    mov x0, x19
    mov w1, #0
    mov x2, x21
    mov x3, x28
    call chacha20_block

// 2. Compute expected Poly1305 tag
    mov x0, x28
    mov x1, x22
    mov x2, x23
    ldr x3, [x28, #80]
    mov x4, x24
    add x5, x28, #64
    call poly1305_aead_mac

// 3. Constant-time 16-byte tag verification
    ldr x2, [x20, #16]    // tag16
    ldr x8, [x2]
    ldr x15, [x28, #64]
    eor x8, x8, x15
    ldr x3, [x2, #8]
    ldr x15, [x28, #72]
    eor x3, x3, x15
    orr x8, x8, x3
    cmp x8, #0
    b.ne aead_chacha20_poly1305_decrypt.auth_fail

// 4. Decrypt ciphertext with counter=1
    mov x0, x19
    mov w1, #1
    mov x2, x21
    ldr x3, [x28, #80]    // in = ct
    ldr x4, [x20, #24]    // out = pt
    mov x5, x24    // len = ct_len
    call chacha20_xor

    mov w8, #0
    b aead_chacha20_poly1305_decrypt.ret
aead_chacha20_poly1305_decrypt.auth_fail:
    mov x8, #-1
aead_chacha20_poly1305_decrypt.ret:
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 5: TLS 1.3 CLIENT (RFC 8446)
// Cipher suite: TLS_CHACHA20_POLY1305_SHA256 (0x1303), Group: X25519 (0x001d)
// ============================================================================

// Internal: tls_is_ipv4_literal(rdi=str, rsi=len) -> eax = 1 if IPv4 literal else 0
tls_is_ipv4_literal:
    cbz x1, tls_is_ipv4_literal.yes
    mov w3, #0
tls_is_ipv4_literal.loop:
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq tls_is_ipv4_literal.ok
    and w14, w8, #0xff
    cmp w14, #48
    b.lo tls_is_ipv4_literal.no
    and w14, w8, #0xff
    cmp w14, #57
    b.hi tls_is_ipv4_literal.no
tls_is_ipv4_literal.ok:
    add x3, x3, #1
    cmp x3, x1
    b.lo tls_is_ipv4_literal.loop
tls_is_ipv4_literal.yes:
    mov w8, #1
    return
tls_is_ipv4_literal.no:
    mov w8, #0
    return

// Internal: tls_make_nonce(rdi=iv12, rsi=seq_u64, rdx=out_nonce12)
tls_make_nonce:
    ldr w8, [x0]
    str w8, [x2]
    ldr x8, [x0, #4]
    rev x1, x1
    eor x8, x8, x1
    str x8, [x2, #4]
    return

// Internal: tls_derive_traffic_keys(rdi=secret32, rsi=key_out32, rdx=iv_out12)
tls_derive_traffic_keys:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2

// key = HKDF-Expand-Label(secret, "key", "", 32)
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    mov x0, x19
    adrp x1, lbl_key
    add x1, x1, :lo12:lbl_key
    mov w2, #3
    adrp x3, zero32
    add x3, x3, :lo12:zero32
    mov w4, #0
    mov x5, x21
    call hkdf_expand_label

// iv = HKDF-Expand-Label(secret, "iv", "", 12)
    mov x14, #12
    str x14, [x28]
    mov x0, x19
    adrp x1, lbl_iv
    add x1, x1, :lo12:lbl_iv
    mov w2, #2
    adrp x3, zero32
    add x3, x3, :lo12:zero32
    mov w4, #0
    mov x5, x22
    call hkdf_expand_label
    add x28, x28, #16

    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: tls_send_record(rdi=tls, sil=inner_type, rdx=data, rcx=len) -> rax (0 ok, -1 err)
// Uses io_buf[0..18432] as scratch. Max len = 16384.
tls_send_record:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40    // [0..11] nonce12, [16] ct, [24] tag (48+8+40=96)
    mov x19, x0    // tls
    and w21, w1, #0xff    // inner_type
    mov x22, x2    // data
    mov x23, x3    // len
    ldr x24, [x19, #352]    // mov r15, [rbx + TLS_IO_BUF]  ; io_buf

// Copy data to io_buf + 5 and append inner_type
    add x0, x24, #5
    mov x1, x22
    mov x2, x23
    call mem_copy
    add x16, x24, x23
    strb w21, [x16, #5]
    add x21, x23, #1    // inner_len = len + 1
    add x8, x21, #16    // ct_len = inner_len + 16

// Build 5-byte TLS record header (ApplicationData 0x17, TLS 1.2 0x0303)
    mov w14, #23
    strb w14, [x24]
    mov w14, #3
    strb w14, [x24, #1]
    mov w14, #3
    strb w14, [x24, #2]
    mov w2, w8
    lsr w2, w2, #8
    strb w2, [x24, #3]
    strb w8, [x24, #4]

// Compute per-record nonce
    add x0, x19, #40    // lea rdi, [rbx + TLS_CLIENT_IV]
    ldr x1, [x19, #96]    // mov rsi, [rbx + TLS_CLIENT_SEQ]
    mov x2, x28
    call tls_make_nonce

// AEAD encrypt in-place
    add x8, x24, #5    // ct = io_buf + 5
    add x2, x24, x21    // tag = io_buf + 5 + inner_len
    add x2, x2, #5
    sub x28, x28, #16
    str x8, [x28]    // arg7: ct
    str x2, [x28, #8]    // arg8: tag16
    add x0, x19, #8    // lea rdi, [rbx + TLS_CLIENT_KEY]
    mov x1, x28
    add x1, x1, #16    // nonce12
    mov x2, x24    // aad = 5-byte header
    mov w3, #5    // aad_len = 5
    mov x4, x8    // pt = io_buf + 5
    mov x5, x21    // pt_len = inner_len
    call aead_chacha20_poly1305_encrypt
    add x28, x28, #16

    ldr x14, [x19, #96]    // inc qword [rbx + TLS_CLIENT_SEQ]
    add x14, x14, #1
    str x14, [x19, #96]

// Write full record (5 + inner_len + 16 bytes)
    ldr w0, [x19]    // mov edi, [rbx + TLS_FD]
    mov x1, x24
    add x2, x21, #21
    call sys_write_all
    add x2, x21, #21
    cmp x8, x2
    b.ne tls_send_record.err
    mov w8, #0
    b tls_send_record.ret
tls_send_record.err:
    mov x8, #-1
tls_send_record.ret:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: tls_recv_record(rdi=tls, rsi=out_inner_type_ptr, rdx=out_data_ptr_ptr, rcx=out_len_ptr)
// -> rax = 1 if decrypted record returned, 0 on EOF/CloseNotify, -1 on error.
// Automatically skips ChangeCipherSpec (0x14).
tls_recv_record:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40    // [0..11] nonce12 (48+8+40=96)
    mov x19, x0    // tls
    mov x21, x1    // out_inner_type_ptr
    mov x22, x2    // out_data_ptr_ptr
    mov x23, x3    // out_len_ptr
    ldr x24, [x19, #352]    // mov r15, [rbx + TLS_IO_BUF]  ; io_buf

tls_recv_record.read_next:
// Read 5-byte TLS record header
    ldr w0, [x19]    // mov edi, [rbx + TLS_FD]
    mov x1, x24
    mov w2, #5
    call sys_read_full
    cbz x8, tls_recv_record.eof
    cmp x8, #5
    b.ne tls_recv_record.err

    ldrb w8, [x24, #3]
    lsl w8, w8, #8
    ldrb w3, [x24, #4]
    orr w8, w8, w3    // eax = rec_len
    mov w13, #18432
    cmp w8, w13
    b.hi tls_recv_record.err
    mov w20, w8    // ebp = rec_len

// Read record body
    cbz w20, tls_recv_record.check_type
    ldr w0, [x19]    // mov edi, [rbx + TLS_FD]
    add x1, x24, #5
    mov w2, w20
    call sys_read_full
    cmp x8, x20
    b.ne tls_recv_record.err

tls_recv_record.check_type:
    ldrb w8, [x24]
    and w14, w8, #0xff    // ChangeCipherSpec -> ignore
    cmp w14, #20
    b.eq tls_recv_record.read_next
    and w14, w8, #0xff    // Unencrypted Alert
    cmp w14, #21
    b.eq tls_recv_record.unenc_alert
    and w14, w8, #0xff    // Encrypted ApplicationData
    cmp w14, #23
    b.ne tls_recv_record.err

// Must have at least 1 byte content_type + 16 bytes tag
    cmp w20, #17
    b.lo tls_recv_record.err
    sub w20, w20, #16    // ebp = pt_len (inner plaintext + type + padding)

// Compute per-record nonce
    add x0, x19, #84    // lea rdi, [rbx + TLS_SERVER_IV]
    ldr x1, [x19, #104]    // mov rsi, [rbx + TLS_SERVER_SEQ]
    mov x2, x28
    call tls_make_nonce

// AEAD decrypt in-place
    add x8, x24, x20    // tag16
    add x8, x8, #5
    add x2, x24, #5    // pt = ct = io_buf + 5
    sub x28, x28, #16
    str x8, [x28]    // arg7: tag16
    str x2, [x28, #8]    // arg8: pt
    add x0, x19, #52    // lea rdi, [rbx + TLS_SERVER_KEY]
    mov x1, x28
    add x1, x1, #16    // nonce12
    mov x2, x24    // aad = 5-byte header
    mov w3, #5
    mov x4, x2
    add x4, x4, #5    // ct = io_buf + 5
    mov x5, x20    // ct_len = pt_len
    call aead_chacha20_poly1305_decrypt
    add x28, x28, #16
    cbnz x8, tls_recv_record.err

    ldr x14, [x19, #104]    // inc qword [rbx + TLS_SERVER_SEQ]
    add x14, x14, #1
    str x14, [x19, #104]

// Strip trailing zero padding bytes to locate inner content_type
tls_recv_record.strip_pad:
    cbz w20, tls_recv_record.err
    sub w20, w20, #1
    add x16, x24, x20
    ldrb w8, [x16, #5]
    and w14, w8, #0xff
    cbz w14, tls_recv_record.strip_pad

    strb w8, [x21]
    add x8, x24, #5
    str x8, [x22]
    str x20, [x23]
    mov w8, #1
    b tls_recv_record.ret

tls_recv_record.unenc_alert:
    cmp w20, #2
    b.lo tls_recv_record.err
    // close_notify
    ldrb w14, [x24, #6]
    cbnz w14, tls_recv_record.err
tls_recv_record.eof:
    mov w8, #0
    b tls_recv_record.ret
tls_recv_record.err:
    mov x8, #-1
tls_recv_record.ret:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// tls_connect(rdi=tls_conn_ptr, rsi=fd, rdx=sni_host, rcx=sni_len) -> rax (0 ok, -1 err)
// Performs full RFC 8446 TLS 1.3 handshake.
// ----------------------------------------------------------------------------
tls_connect:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Local frame (48+8 = 56B before sub -> sub 616 makes 672 = 16*42)
    sub x28, x28, #616
// Stack layout:
// [rsp + 0..31]    : client_priv[32]
// [rsp + 32..63]   : client_pub[32]
// [rsp + 64..95]   : server_pub[32]
// [rsp + 96..127]  : shared_secret[32]
// [rsp + 128..159] : tmp_secret1[32] (early / derived / finished_key / c_app)
// [rsp + 160..191] : tmp_secret2[32] (derived / s_app)
// [rsp + 192..223] : th_hash[32]     (transcript snapshot)
// [rsp + 224..255] : th_before_fin[32]
// [rsp + 256..287] : hs_fin_buf[32]  (server Finished verify_data)
// [rsp + 288..319] : verify_buf[32]  (expected/client Finished verify_data)
// [rsp + 320..355] : client_fin_msg[36]
// [rsp + 360..363] : hs_hdr[4]       (streaming handshake header)
// [rsp + 364..367] : hs_hdr_have (dword)
// [rsp + 368..371] : hs_rem (dword)
// [rsp + 372..375] : hs_fin_have (dword)
// [rsp + 376..379] : got_server_fin (dword)
// [rsp + 384]      : rec_inner_type (byte)
// [rsp + 392]      : rec_data_ptr (qword)
// [rsp + 400]      : rec_data_len (qword)
// [rsp + 408]      : sni_host (qword)
// [rsp + 416]      : sni_len (qword)
// [rsp + 424]      : fd (dword)
// [rsp + 432]      : hs_buf (qword, 32KB temp buffer for EE/Cert/CertVerify)
// [rsp + 440]      : start_us (qword)
// [rsp + 448]      : conn_insecure (dword)
// [rsp + 452]      : ee_len (dword)
// [rsp + 456]      : cert_msg_len (dword)
// [rsp + 460]      : cv_msg_len (dword)
// [rsp + 464]      : got_cert (dword)
// [rsp + 468]      : got_cv (dword)
// [rsp + 472]      : cert_overflow (dword)
// [rsp + 480..511] : th_before_cv[32]

    mov x19, x0    // tls
    str w1, [x28, #424]    // fd
    str x2, [x28, #408]    // sni_host
    str x3, [x28, #416]    // sni_len
    str xzr, [x28, #432]    // hs_buf = NULL

// Preserve caller's TLS_INSECURE == 1 before zeroing TlsConn
    mov w8, #0
    ldr w14, [x19, #376]    // cmp dword [rbx + TLS_INSECURE], 1
    cmp w14, #1
    cset w12, eq
    bfi x8, x12, #0, #8
    str w8, [x28, #448]

// Record start timestamp
    call sys_now_us
    str x8, [x28, #440]

// 1. Zero TlsConn, store fd + insecure flag, allocate 64 KB io_buf + 32 KB hs_buf
    mov x0, x19
    mov w1, #448    // mov esi, TLS_SIZE
    call mem_zero
    ldr w8, [x28, #424]
    str w8, [x19]    // mov [rbx + TLS_FD], eax
    ldr w8, [x28, #448]
    str w8, [x19, #376]    // mov [rbx + TLS_INSECURE], eax

    mov w0, #0x10000
    call mem_alloc_pages
    cbz x8, tls_connect.fail
    str x8, [x19, #352]    // mov [rbx + TLS_IO_BUF], rax
    mov x24, x8    // r15 = io_buf

    mov w0, #36864
    call mem_alloc_pages
    cbz x8, tls_connect.fail_free
    str x8, [x28, #432]    // hs_buf (36KB: +32768=mlkem_dk[2400], +35200=mlkem_ek[1184])

// 2. Generate ephemeral X25519 & ML-KEM-768 keypairs
    mov x0, x28    // client_priv
    mov w1, #32
    mov w2, #0
    call sys_getrandom
    cmp x8, #32
    b.ne tls_connect.fail_free

    add x0, x28, #32    // client_pub
    mov x1, x28    // client_priv
    call x25519_base

    add x0, x28, #512    // mlkem768 seed64 (d || z)
    mov w1, #64
    mov w2, #0
    call sys_getrandom
    cmp x8, #64
    b.ne tls_connect.fail_free

    add x0, x28, #512
    ldr x1, [x28, #432]
    add x1, x1, #32768    // mlkem768_ek (1184B)
    add x1, x1, #2432
    ldr x2, [x28, #432]
    add x2, x2, #32768    // mlkem768_dk (2400B)
    call mlkem768_keygen

// 3. Build ClientHello inside io_buf:
//    [0..4] = 5-byte TLS record header (filled once len is known)
//    [5..8] = 4-byte Handshake header (0x01, len24)
//    [9..]  = ClientHello body
    add x21, x24, #9    // write cursor
    mov w14, #3    // legacy_version = 0x0303
    strb w14, [x21]
    mov w14, #3
    strb w14, [x21, #1]
    add x21, x21, #2

// 32-byte client_random
    mov x0, x21
    mov w1, #32
    mov w2, #0
    call sys_getrandom
    cmp x8, #32
    b.ne tls_connect.fail_free
    add x21, x21, #32

// 32-byte legacy_session_id (middlebox compatibility)
    mov w14, #32
    strb w14, [x21]
    add x21, x21, #1
    mov x0, x21
    mov w1, #32
    mov w2, #0
    call sys_getrandom
    cmp x8, #32
    b.ne tls_connect.fail_free
    add x21, x21, #32

// cipher_suites: len=2, TLS_CHACHA20_POLY1305_SHA256 (0x1303)
    strb wzr, [x21]
    mov w14, #2
    strb w14, [x21, #1]
    mov w14, #19
    strb w14, [x21, #2]
    mov w14, #3
    strb w14, [x21, #3]
// legacy_compression_methods: len=1, null (0x00)
    mov w14, #1
    strb w14, [x21, #4]
    strb wzr, [x21, #5]
    add x21, x21, #6

// Reserve 2 bytes for extensions total length
    mov x22, x21    // r13 = ptr to ext_len_be16
    add x21, x21, #2

// Extension: server_name (0x0000) if non-empty and not IPv4 literal
    ldr x0, [x28, #408]
    ldr x1, [x28, #416]
    cbz x0, tls_connect.skip_sni
    cbz x1, tls_connect.skip_sni
    cmp x1, #255
    b.hi tls_connect.skip_sni
    call tls_is_ipv4_literal
    cbnz w8, tls_connect.skip_sni

    ldr x3, [x28, #416]    // sni_len
    strb wzr, [x21]    // ext type 0x0000
    strb wzr, [x21, #1]
    add w8, w3, #5    // ext len = sni_len + 5
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x21, #2]
    add w8, w3, #3    // list len = sni_len + 3
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x21, #4]
    strb wzr, [x21, #6]    // host_name type = 0
    mov w8, w3    // host_name len BE16
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x21, #7]
    add x21, x21, #9
    mov x0, x21
    ldr x1, [x28, #408]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x21, x21, x3

tls_connect.skip_sni:
// Extension: key_share (0x0033): X25519MLKEM768 (0x11EC, 1216B) + x25519 (0x001D, 32B)
    strb wzr, [x21]
    mov w14, #51
    strb w14, [x21, #1]
    mov w14, #4
    strb w14, [x21, #2]
    mov w14, #234    // ext len = 1258
    strb w14, [x21, #3]
    mov w14, #4
    strb w14, [x21, #4]
    mov w14, #232    // client_shares len = 1256
    strb w14, [x21, #5]
    mov w14, #17
    strb w14, [x21, #6]
    mov w14, #236    // group = X25519MLKEM768
    strb w14, [x21, #7]
    mov w14, #4
    strb w14, [x21, #8]
    mov w14, #192    // key_exchange len = 1216 (1184 + 32)
    strb w14, [x21, #9]
    add x21, x21, #10
    mov x0, x21
    ldr x1, [x28, #432]
    add x1, x1, #32768    // mlkem768_ek (1184B)
    add x1, x1, #2432
    mov w2, #1184
    call mem_copy
    add x21, x21, #1184
    mov x0, x21
    add x1, x28, #32    // x25519 client_pub (32B)
    mov w2, #32
    call mem_copy
    add x21, x21, #32
// Fallback key_share entry: x25519 (0x001D, 32B)
    strb wzr, [x21]
    mov w14, #29
    strb w14, [x21, #1]
    strb wzr, [x21, #2]
    mov w14, #32
    strb w14, [x21, #3]
    add x21, x21, #4
    mov x0, x21
    add x1, x28, #32    // x25519 client_pub (32B)
    mov w2, #32
    call mem_copy
    add x21, x21, #32

// Static extensions: supported_versions, supported_groups, signature_algorithms
    mov x0, x21
    adrp x1, ch_ext_static
    add x1, x1, :lo12:ch_ext_static
    mov w2, #53    // mov edx, CH_EXT_STATIC_LEN
    call mem_copy
    add x21, x21, #53    // add r12, CH_EXT_STATIC_LEN

// Fill extensions length
    mov x8, x21
    sub x8, x8, x22
    sub x8, x8, #2
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x22]

// Fill Handshake header at io_buf[5..8]
    mov x8, x21
    sub x8, x8, x24
    sub x8, x8, #9    // hs_body_len
    mov w14, #1    // ClientHello
    strb w14, [x24, #5]
    strb wzr, [x24, #6]
    mov x2, x8
    rev16 w14, w2
    bfi x2, x14, #0, #16
    strh w2, [x24, #7]

// Fill TLS record header at io_buf[0..4] (0x16, 0x0301, hs_msg_len)
    add x8, x8, #4    // r14 = hs_msg_len
    mov x23, x8
    mov w14, #22
    strb w14, [x24]
    mov w14, #3
    strb w14, [x24, #1]
    mov w14, #1
    strb w14, [x24, #2]
    mov x2, x8
    rev16 w14, w2
    bfi x2, x14, #0, #16
    strh w2, [x24, #3]

// 4. Init transcript SHA-256 and hash ClientHello handshake message
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    call sha256_init
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    add x1, x24, #5
    mov x2, x23
    call sha256_update

// Send ClientHello record
    ldr w0, [x19]    // mov edi, [rbx + TLS_FD]
    mov x1, x24
    add x2, x23, #5
    call sys_write_all
    add x2, x23, #5
    cmp x8, x2
    b.ne tls_connect.fail_free

// 5. Receive ServerHello (accumulate plaintext handshake record(s) into io_buf+32768)
    add x21, x24, #32768    // sh_buf
    mov w22, #0    // sh_have = 0
tls_connect.read_sh:
    ldr w0, [x19]    // mov edi, [rbx + TLS_FD]
    mov x1, x24
    mov w2, #5
    call sys_read_full
    cmp x8, #5
    b.ne tls_connect.fail_free
    ldrb w14, [x24]    // must be Handshake
    cmp w14, #22
    b.ne tls_connect.fail_free
    ldrb w23, [x24, #3]
    lsl w23, w23, #8
    ldrb w8, [x24, #4]
    orr w23, w23, w8    // rec_len
    cbz w23, tls_connect.fail_free
    add x8, x22, x23
    cmp x8, #16384
    b.hi tls_connect.fail_free
    ldr w0, [x19]    // mov edi, [rbx + TLS_FD]
    add x1, x21, x22
    mov x2, x23
    call sys_read_full
    cmp x8, x23
    b.ne tls_connect.fail_free
    add x22, x22, x23

    cmp x22, #4
    b.lo tls_connect.read_sh
    ldrb w14, [x21]    // ServerHello
    cmp w14, #2
    b.ne tls_connect.fail_free
    ldrb w8, [x21, #1]
    lsl w8, w8, #16
    ldrb w3, [x21, #2]
    lsl w3, w3, #8
    orr w8, w8, w3
    ldrb w3, [x21, #3]
    orr w8, w8, w3    // sh_body_len
    add x23, x8, #4    // sh_total_len
    cmp x22, x23
    b.lo tls_connect.read_sh

// Hash ServerHello into transcript
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    mov x1, x21
    mov x2, x23
    call sha256_update

// Parse ServerHello:
// [0..3] hs_hdr, [4..5] legacy_version, [6..37] random, [38] sid_len
    cmp x23, #44
    b.lo tls_connect.fail_free
// Check NOT HelloRetryRequest
    mov w3, #0
    mov w8, #0
    adrp x2, hrr_random
    add x2, x2, :lo12:hrr_random
tls_connect.chk_hrr:
    add x16, x21, x3
    ldrb w14, [x16, #6]
    bfi x4, x14, #0, #8
    ldrb w15, [x2, x3]
    eor w14, w4, w15
    bfi x4, x14, #0, #8
    orr w14, w8, w4
    bfi x8, x14, #0, #8
    add w3, w3, #1
    cmp w3, #32
    b.lo tls_connect.chk_hrr
    and w14, w8, #0xff    // HelloRetryRequest unsupported
    cbz w14, tls_connect.fail_free

// Skip legacy_session_id_echo
    ldrb w8, [x21, #38]
    add x3, x8, #39    // offset of cipher_suite
    add x2, x3, #5    // cipher(2) + comp(1) + ext_len(2)
    cmp x2, x23
    b.hi tls_connect.fail_free

// Verify cipher_suite == 0x1303 and compression == 0x00
    ldrb w14, [x21, x3]
    cmp w14, #19
    b.ne tls_connect.fail_free
    add x16, x21, x3
    ldrb w14, [x16, #1]
    cmp w14, #3
    b.ne tls_connect.fail_free
    add x16, x21, x3
    ldrb w14, [x16, #2]
    cbnz w14, tls_connect.fail_free

// Extensions length
    add x16, x21, x3
    ldrb w8, [x16, #3]
    lsl w8, w8, #8
    add x16, x21, x3
    ldrb w2, [x16, #4]
    orr w8, w8, w2    // ext_len
    add x3, x3, #5    // start of extensions
    add x4, x3, x8    // ext_end
    cmp x4, x23
    b.hi tls_connect.fail_free

    mov w5, #0    // flags: bit0=found_key_share, bit1=found_tls13
tls_connect.sh_ext_loop:
    add x8, x3, #4
    cmp x8, x4
    b.hi tls_connect.sh_ext_done
    ldrb w2, [x21, x3]
    lsl w2, w2, #8
    add x16, x21, x3
    ldrb w8, [x16, #1]
    orr w2, w2, w8    // etype
    add x16, x21, x3
    ldrb w9, [x16, #2]
    lsl w9, w9, #8
    add x16, x21, x3
    ldrb w8, [x16, #3]
    orr w9, w9, w8    // elen
    add x3, x3, #4
    add x8, x3, x9
    cmp x8, x4
    b.hi tls_connect.fail_free

    cmp w2, #51    // key_share
    b.ne tls_connect.chk_sv
    cmp w9, #1124
    b.eq tls_connect.sh_ks_pq
    cmp w9, #36
    b.ne tls_connect.fail_free
    ldrb w14, [x21, x3]
    cbnz w14, tls_connect.fail_free
    add x16, x21, x3    // x25519
    ldrb w14, [x16, #1]
    cmp w14, #29
    b.ne tls_connect.fail_free
    add x16, x21, x3
    ldrb w14, [x16, #2]
    cbnz w14, tls_connect.fail_free
    add x16, x21, x3    // 32 bytes
    ldrb w14, [x16, #3]
    cmp w14, #32
    b.ne tls_connect.fail_free
// Copy server_pub[32]
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    add x0, x28, #96    // server_pub
    add x1, x21, x3
    add x1, x1, #4
    mov w2, #32
    call mem_copy
    ldp x9, x5, [x28], #16
    ldp x4, x3, [x28], #16
    str wzr, [x19, #384]    // mov dword [rbx + TLS_USED_PQ], 0
    mov w14, #32
    str w14, [x28, #576]
    orr w5, w5, #0x1
    b tls_connect.sh_ext_next

tls_connect.sh_ks_pq:
    ldrb w14, [x21, x3]
    cmp w14, #17
    b.ne tls_connect.fail_free
    add x16, x21, x3    // X25519MLKEM768
    ldrb w14, [x16, #1]
    cmp w14, #236
    b.ne tls_connect.fail_free
    add x16, x21, x3
    ldrb w14, [x16, #2]
    cmp w14, #4
    b.ne tls_connect.fail_free
    add x16, x21, x3    // 1120 bytes (1088 ct + 32 x25519)
    ldrb w14, [x16, #3]
    cmp w14, #96
    b.ne tls_connect.fail_free
    add x8, x21, x3
    add x8, x8, #4
    str x8, [x28, #584]    // mlkem768_ct_ptr
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    add x0, x28, #96    // server_pub
    add x1, x21, x3
    add x1, x1, #1092
    mov w2, #32
    call mem_copy
    ldp x9, x5, [x28], #16
    ldp x4, x3, [x28], #16
    mov w14, #1    // mov dword [rbx + TLS_USED_PQ], 1
    str w14, [x19, #384]
    mov w14, #64
    str w14, [x28, #576]
    orr w5, w5, #0x1
    b tls_connect.sh_ext_next

tls_connect.chk_sv:
    cmp w2, #43    // supported_versions
    b.ne tls_connect.sh_ext_next
    cmp w9, #2
    b.ne tls_connect.fail_free
    ldrb w14, [x21, x3]
    cmp w14, #3
    b.ne tls_connect.fail_free
    add x16, x21, x3
    ldrb w14, [x16, #1]
    cmp w14, #4
    b.ne tls_connect.fail_free
    orr w5, w5, #0x2

tls_connect.sh_ext_next:
    add x3, x3, x9
    b tls_connect.sh_ext_loop

tls_connect.sh_ext_done:
    cmp w5, #3
    b.ne tls_connect.fail_free

// 6. Compute shared secret: X25519MLKEM768 (64B) or X25519 (32B) in [rsp + 512]
    // cmp dword [rbx + TLS_USED_PQ], 0
    ldr w14, [x19, #384]
    cbz w14, tls_connect.ss_x25519_only
// Hybrid: ss_mlkem768 (32B) || ss_x25519 (32B)
    ldr x0, [x28, #432]
    add x0, x0, #32768    // mlkem768_dk
    ldr x1, [x28, #584]    // mlkem768_ct (1088B)
    add x2, x28, #512    // shared_secret[0..31]
    call mlkem768_decaps

    add x0, x28, #544    // shared_secret[32..63]
    mov x1, x28    // client_priv
    add x2, x28, #64    // server_pub
    call x25519_scalarmult

// Reject all-zero X25519 shared secret (RFC 7748 Section 6.1)
    ldr x8, [x28, #544]
    ldr x15, [x28, #552]
    orr x8, x8, x15
    ldr x15, [x28, #560]
    orr x8, x8, x15
    ldr x15, [x28, #568]
    orr x8, x8, x15
    cmp x8, #0
    b.eq tls_connect.fail_free
    b tls_connect.ss_ready

tls_connect.ss_x25519_only:
    add x0, x28, #512    // shared_secret[0..31]
    mov x1, x28    // client_priv
    add x2, x28, #64    // server_pub
    call x25519_scalarmult

    ldr x8, [x28, #512]
    ldr x15, [x28, #520]
    orr x8, x8, x15
    ldr x15, [x28, #528]
    orr x8, x8, x15
    ldr x15, [x28, #536]
    orr x8, x8, x15
    cmp x8, #0
    b.eq tls_connect.fail_free

tls_connect.ss_ready:
// 7. TLS 1.3 Handshake Key Schedule (RFC 8446 Section 7.1)
// early_secret = HKDF-Extract(0*32, 0*32) -> tmp_secret1
    adrp x0, zero32
    add x0, x0, :lo12:zero32
    mov w1, #32
    adrp x2, zero32
    add x2, x2, :lo12:zero32
    mov w3, #32
    add x4, x28, #128
    call hkdf_extract

// derived1 = HKDF-Expand-Label(early_secret, "derived", SHA256(""), 32) -> tmp_secret2
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    add x0, x28, #144
    adrp x1, lbl_derived
    add x1, x1, :lo12:lbl_derived
    mov w2, #7
    adrp x3, sha256_empty
    add x3, x3, :lo12:sha256_empty
    mov w4, #32
    add x5, x28, #176
    call hkdf_expand_label
    add x28, x28, #16

// handshake_secret = HKDF-Extract(derived1, shared_secret[32 or 64]) -> TLS_HS_SECRET
    add x0, x28, #160
    mov w1, #32
    add x2, x28, #512
    ldr w3, [x28, #576]
    add x4, x19, #112    // lea r8,  [rbx + TLS_HS_SECRET]
    call hkdf_extract

// th1 = SHA256(ClientHello || ServerHello) -> th_hash
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    add x1, x28, #192
    call sha256_snapshot

// c_hs_secret = HKDF-Expand-Label(hs_secret, "c hs traffic", th1, 32)
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    add x0, x19, #112    // lea rdi, [rbx + TLS_HS_SECRET]
    adrp x1, lbl_c_hs_traffic
    add x1, x1, :lo12:lbl_c_hs_traffic
    mov w2, #12
    add x3, x28, #208
    mov w4, #32
    add x5, x19, #176    // lea r9,  [rbx + TLS_C_HS_SECRET]
    call hkdf_expand_label

// s_hs_secret = HKDF-Expand-Label(hs_secret, "s hs traffic", th1, 32)
    mov x14, #32
    str x14, [x28]
    add x0, x19, #112    // lea rdi, [rbx + TLS_HS_SECRET]
    adrp x1, lbl_s_hs_traffic
    add x1, x1, :lo12:lbl_s_hs_traffic
    mov w2, #12
    add x3, x28, #208
    mov w4, #32
    add x5, x19, #208    // lea r9,  [rbx + TLS_S_HS_SECRET]
    call hkdf_expand_label
    add x28, x28, #16

// Derive handshake keys & IVs
    add x0, x19, #176    // lea rdi, [rbx + TLS_C_HS_SECRET]
    add x1, x19, #8    // lea rsi, [rbx + TLS_CLIENT_KEY]
    add x2, x19, #40    // lea rdx, [rbx + TLS_CLIENT_IV]
    call tls_derive_traffic_keys

    add x0, x19, #208    // lea rdi, [rbx + TLS_S_HS_SECRET]
    add x1, x19, #52    // lea rsi, [rbx + TLS_SERVER_KEY]
    add x2, x19, #84    // lea rdx, [rbx + TLS_SERVER_IV]
    call tls_derive_traffic_keys

    str xzr, [x19, #96]    // mov qword [rbx + TLS_CLIENT_SEQ], 0
    str xzr, [x19, #104]    // mov qword [rbx + TLS_SERVER_SEQ], 0
    mov w14, #1    // mov dword [rbx + TLS_STATE], 1
    str w14, [x19, #4]

// 8. Receive encrypted server handshake records until Server Finished (type 20)
    str wzr, [x28, #364]    // hs_hdr_have = 0
    str wzr, [x28, #368]    // hs_rem = 0
    str wzr, [x28, #372]    // hs_fin_have = 0
    str wzr, [x28, #376]    // got_server_fin = 0
    str wzr, [x28, #452]    // ee_len = 0
    str wzr, [x28, #456]    // cert_msg_len = 0
    str wzr, [x28, #460]    // cv_msg_len = 0
    str wzr, [x28, #464]    // got_cert = 0
    str wzr, [x28, #468]    // got_cv = 0
    str wzr, [x28, #472]    // cert_overflow = 0

tls_connect.hs_recv_loop:
    ldr w14, [x28, #376]
    cbnz w14, tls_connect.server_fin_done

    mov x0, x19
    add x1, x28, #384    // rec_inner_type
    add x2, x28, #392    // rec_data_ptr
    add x3, x28, #400    // rec_data_len
    call tls_recv_record
    cmp x8, #1
    b.ne tls_connect.fail_free

    ldrb w14, [x28, #384]    // must be Handshake
    cmp w14, #22
    b.ne tls_connect.fail_free

    ldr x21, [x28, #392]    // chunk_ptr
    ldr x22, [x28, #400]    // chunk_len

tls_connect.hs_parse_chunk:
    cbz x22, tls_connect.hs_recv_loop

// Phase A: fill 4-byte handshake header
    ldr w8, [x28, #364]    // hs_hdr_have
    cmp w8, #4
    b.hs tls_connect.hs_parse_body
    ldrb w14, [x21]
    bfi x3, x14, #0, #8
    add x16, x28, x8
    strb w3, [x16, #360]
    add x21, x21, #1
    sub x22, x22, #1
    add w8, w8, #1
    str w8, [x28, #364]
    cmp w8, #4
    b.lo tls_connect.hs_parse_chunk

// Completed 4-byte handshake header
    ldrb w8, [x28, #361]
    lsl w8, w8, #16
    ldrb w3, [x28, #362]
    lsl w3, w3, #8
    orr w8, w8, w3
    ldrb w3, [x28, #363]
    orr w8, w8, w3
    str w8, [x28, #368]    // hs_rem

    ldrb w8, [x28, #360]    // handshake msg_type
    and w14, w8, #0xff    // Finished?
    cmp w14, #20
    b.eq tls_connect.hs_start_fin
    and w14, w8, #0xff    // EncryptedExtensions?
    cmp w14, #8
    b.eq tls_connect.hs_start_ee
    and w14, w8, #0xff    // Certificate?
    cmp w14, #11
    b.eq tls_connect.hs_start_cert
    and w14, w8, #0xff    // CertificateVerify?
    cmp w14, #15
    b.eq tls_connect.hs_start_cv
    b tls_connect.hs_hash_hdr

tls_connect.hs_start_ee:
    str wzr, [x28, #452]
    b tls_connect.hs_hash_hdr
tls_connect.hs_start_cert:
    str wzr, [x28, #456]
    str wzr, [x28, #472]
    b tls_connect.hs_hash_hdr
tls_connect.hs_start_cv:
    str wzr, [x28, #460]
// RFC 8446 Section 4.4.3: snapshot transcript hash RIGHT BEFORE CertificateVerify
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    add x1, x28, #480    // th_before_cv
    call sha256_snapshot

tls_connect.hs_hash_hdr:
// Non-Finished handshake message: hash 4-byte header into transcript
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    add x1, x28, #360
    mov w2, #4
    call sha256_update
    b tls_connect.hs_check_msg_end

tls_connect.hs_start_fin:
    ldr w14, [x28, #368]    // Finished verify_data must be 32 bytes
    cmp w14, #32
    b.ne tls_connect.fail_free
    str wzr, [x28, #372]
// Snapshot transcript BEFORE Server Finished
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    add x1, x28, #224    // th_before_fin
    call sha256_snapshot
    b tls_connect.hs_check_msg_end

tls_connect.hs_parse_body:
    ldr w8, [x28, #368]    // hs_rem
    cbz w8, tls_connect.hs_check_msg_end
    mov x23, x22
    cmp x23, x8
    b.ls tls_connect.hs_take_ok
    mov x23, x8    // take = min(chunk_len, hs_rem)
tls_connect.hs_take_ok:
    ldrb w8, [x28, #360]
    and w14, w8, #0xff
    cmp w14, #20
    b.eq tls_connect.hs_body_fin

// Stream non-Finished bytes into transcript SHA-256
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    mov x1, x21
    mov x2, x23
    call sha256_update

// Also capture body for EncryptedExtensions(8), Certificate(11), CertificateVerify(15)
    ldrb w8, [x28, #360]
    and w14, w8, #0xff
    cmp w14, #8
    b.eq tls_connect.cap_ee
    and w14, w8, #0xff
    cmp w14, #11
    b.eq tls_connect.cap_cert
    and w14, w8, #0xff
    cmp w14, #15
    b.eq tls_connect.cap_cv
    b tls_connect.hs_body_adv

tls_connect.cap_ee:
    ldr w8, [x28, #452]
    add x3, x8, x23
    cmp x3, #4096
    b.hi tls_connect.hs_body_adv
    ldr x0, [x28, #432]    // hs_buf + 0
    add x0, x0, x8
    mov x1, x21
    mov x2, x23
    call mem_copy
    ldr w14, [x28, #452]
    add w14, w14, w23
    str w14, [x28, #452]
    b tls_connect.hs_body_adv

tls_connect.cap_cert:
    ldr w8, [x28, #456]
    add x3, x8, x23
    cmp x3, #24576
    b.hi tls_connect.cap_cert_ovf
    ldr x0, [x28, #432]
    add x0, x0, #4096    // hs_buf + 4096
    add x0, x0, x8
    mov x1, x21
    mov x2, x23
    call mem_copy
    ldr w14, [x28, #456]
    add w14, w14, w23
    str w14, [x28, #456]
    b tls_connect.hs_body_adv
tls_connect.cap_cert_ovf:
    mov w14, #1
    str w14, [x28, #472]
    b tls_connect.hs_body_adv

tls_connect.cap_cv:
    ldr w8, [x28, #460]
    add x3, x8, x23
    cmp x3, #2048
    b.hi tls_connect.hs_body_adv
    ldr x0, [x28, #432]
    add x0, x0, #28672    // hs_buf + 28672
    add x0, x0, x8
    mov x1, x21
    mov x2, x23
    call mem_copy
    ldr w14, [x28, #460]
    add w14, w14, w23
    str w14, [x28, #460]
    b tls_connect.hs_body_adv

tls_connect.hs_body_fin:
    ldr w8, [x28, #372]
    add x0, x28, x8    // hs_fin_buf + hs_fin_have
    add x0, x0, #256
    mov x1, x21
    mov x2, x23
    call mem_copy
    ldr w14, [x28, #372]
    add w14, w14, w23
    str w14, [x28, #372]

tls_connect.hs_body_adv:
    add x21, x21, x23
    sub x22, x22, x23
    ldr w14, [x28, #368]
    sub w14, w14, w23
    str w14, [x28, #368]

tls_connect.hs_check_msg_end:
    ldr w14, [x28, #368]
    cbnz w14, tls_connect.hs_parse_chunk
    str wzr, [x28, #364]    // reset for next handshake msg
    ldrb w8, [x28, #360]
    and w14, w8, #0xff
    cmp w14, #8
    b.eq tls_connect.finish_ee
    and w14, w8, #0xff
    cmp w14, #11
    b.eq tls_connect.finish_cert
    and w14, w8, #0xff
    cmp w14, #15
    b.eq tls_connect.finish_cv
    and w14, w8, #0xff
    cmp w14, #20
    b.ne tls_connect.hs_parse_chunk
    b tls_connect.finish_server_fin

tls_connect.finish_ee:
// Parse EncryptedExtensions for ALPN (0x0010)
    ldr x4, [x28, #432]    // ee_buf
    ldr w5, [x28, #452]    // ee_len
    cmp w5, #2
    b.lo tls_connect.hs_parse_chunk
    ldrb w8, [x4]
    lsl w8, w8, #8
    ldrb w3, [x4, #1]
    orr w8, w8, w3    // ext_total_len
    add w9, w8, #2
    cmp w9, w5
    b.hi tls_connect.hs_parse_chunk
    mov w3, #2    // pos
tls_connect.ee_ext_loop:
    add w8, w3, #4
    cmp w8, w9
    b.hi tls_connect.hs_parse_chunk
    ldrb w2, [x4, x3]
    lsl w2, w2, #8
    add x16, x4, x3
    ldrb w8, [x16, #1]
    orr w2, w2, w8    // etype
    add x16, x4, x3
    ldrb w10, [x16, #2]
    lsl w10, w10, #8
    add x16, x4, x3
    ldrb w8, [x16, #3]
    orr w10, w10, w8    // elen
    add w3, w3, #4
    add w8, w3, w10
    cmp w8, w9
    b.hi tls_connect.hs_parse_chunk
    cmp w2, #16    // ALPN?
    b.ne tls_connect.ee_ext_next
// ALPN: uint16 list_len, uint8 proto_len, proto[]
    cmp w10, #5
    b.lo tls_connect.ee_ext_next
    add x16, x4, x3
    ldrb w14, [x16, #2]
    cmp w14, #2
    b.ne tls_connect.ee_ext_next
    add x16, x4, x3
    ldrh w14, [x16, #3]
    mov w13, #12904
    cmp w14, w13
    b.ne tls_connect.ee_ext_next
    mov w14, #1    // mov dword [rbx + TLS_ALPN_PROTO], 1
    str w14, [x19, #368]
tls_connect.ee_ext_next:
    add w3, w3, w10
    b tls_connect.ee_ext_loop

tls_connect.finish_cert:
    mov w14, #1
    str w14, [x28, #464]
    b tls_connect.hs_parse_chunk

tls_connect.finish_cv:
    mov w14, #1
    str w14, [x28, #468]
    b tls_connect.hs_parse_chunk

tls_connect.finish_server_fin:
// Verify Server Finished MAC!
// finished_key = HKDF-Expand-Label(s_hs_secret, "finished", "", 32) -> tmp_secret1
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    add x0, x19, #208    // lea rdi, [rbx + TLS_S_HS_SECRET]
    adrp x1, lbl_finished
    add x1, x1, :lo12:lbl_finished
    mov w2, #8
    adrp x3, zero32
    add x3, x3, :lo12:zero32
    mov w4, #0
    add x5, x28, #144
    call hkdf_expand_label
    add x28, x28, #16

// expected = HMAC-SHA256(finished_key, th_before_fin) -> verify_buf
    add x0, x28, #128
    mov w1, #32
    add x2, x28, #224
    mov w3, #32
    add x4, x28, #288
    call hmac_sha256

// Constant-time 32-byte compare hs_fin_buf vs verify_buf
    ldr x8, [x28, #256]
    ldr x15, [x28, #288]
    eor x8, x8, x15
    ldr x3, [x28, #264]
    ldr x15, [x28, #296]
    eor x3, x3, x15
    orr x8, x8, x3
    ldr x3, [x28, #272]
    ldr x15, [x28, #304]
    eor x3, x3, x15
    orr x8, x8, x3
    ldr x3, [x28, #280]
    ldr x15, [x28, #312]
    eor x3, x3, x15
    orr x8, x8, x3
    cmp x8, #0
    b.ne tls_connect.fail_free

// Hash Server Finished (header + 32B body) into transcript
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    add x1, x28, #360
    mov w2, #4
    call sha256_update
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    add x1, x28, #256
    mov w2, #32
    call sha256_update

    mov w14, #1
    str w14, [x28, #376]
    b tls_connect.server_fin_done

tls_connect.server_fin_done:
// 8b. FAIL-CLOSED X.509 Certificate Chain & TLS CertificateVerify Verification
    adrp x16, g_tls_insecure
    ldr w14, [x16, :lo12:g_tls_insecure]
    cbnz w14, tls_connect.skip_x509
    // cmp dword [rbx + TLS_INSECURE], 0
    ldr w14, [x19, #376]
    cbnz w14, tls_connect.skip_x509

// Must have received Certificate, CertificateVerify, without overflow
    ldr w14, [x28, #464]
    cmp w14, #1
    b.ne tls_connect.fail_free
    ldr w14, [x28, #468]
    cmp w14, #1
    b.ne tls_connect.fail_free
    ldr w14, [x28, #472]
    cbnz w14, tls_connect.fail_free

// Parse TLS 1.3 Certificate message body at hs_buf + 4096
    ldr x21, [x28, #432]
    add x22, x21, #4096    // cert_body
    ldr w23, [x28, #456]    // cert_msg_len
    cmp w23, #4
    b.lo tls_connect.fail_free
    ldrb w8, [x22]    // certificate_request_context_len
    add w3, w8, #1    // pos
    add w8, w3, #3
    cmp w8, w23
    b.hi tls_connect.fail_free
    ldrb w2, [x22, x3]
    lsl w2, w2, #16
    add x16, x22, x3
    ldrb w8, [x16, #1]
    lsl w8, w8, #8
    orr w2, w2, w8
    add x16, x22, x3
    ldrb w8, [x16, #2]
    orr w2, w2, w8    // list_len
    add w3, w3, #3
    add w4, w3, w2    // list_end
    cmp w4, w23
    b.hi tls_connect.fail_free

    add x5, x21, #28672    // cert_ptrs[8]
    add x5, x5, #2048
    add x9, x21, #28672    // cert_lens[8]
    add x9, x9, #2112
    mov w10, #0    // cert_count = 0
tls_connect.parse_certs_loop:
    cmp w3, w4
    b.hs tls_connect.parse_certs_done
    cmp w10, #8
    b.hs tls_connect.parse_certs_done
    add w8, w3, #3
    cmp w8, w4
    b.hi tls_connect.fail_free
    ldrb w2, [x22, x3]
    lsl w2, w2, #16
    add x16, x22, x3
    ldrb w8, [x16, #1]
    lsl w8, w8, #8
    orr w2, w2, w8
    add x16, x22, x3
    ldrb w8, [x16, #2]
    orr w2, w2, w8    // cert_len
    add w3, w3, #3
    cbz w2, tls_connect.fail_free
    add w8, w3, w2
    add w8, w8, #2
    cmp w8, w4
    b.hi tls_connect.fail_free
    add x8, x22, x3
    str x8, [x5, x10, lsl #3]    // cert_ptrs[cert_count]
    str w2, [x9, x10, lsl #2]    // cert_lens[cert_count]
    add w10, w10, #1
    add w3, w3, w2
// Skip per-cert extensions (uint16 len)
    ldrb w2, [x22, x3]
    lsl w2, w2, #8
    add x16, x22, x3
    ldrb w8, [x16, #1]
    orr w2, w2, w8
    add w3, w3, #2
    add w8, w3, w2
    cmp w8, w4
    b.hi tls_connect.fail_free
    add w3, w3, w2
    b tls_connect.parse_certs_loop

tls_connect.parse_certs_done:
    cbz w10, tls_connect.fail_free

// Verify X.509 certificate chain against system trust store & hostname
    mov x0, x5    // cert_ptrs
    mov x1, x9    // cert_lens_u32
    mov x2, x10    // cert_count
    ldr x3, [x28, #408]    // sni_host
    ldr x4, [x28, #416]    // sni_len
    call x509_verify_chain
    cbnz x8, tls_connect.fail_free

// Parse TLS 1.3 CertificateVerify body at hs_buf + 28672
    ldr x21, [x28, #432]
    add x22, x21, #28672    // cv_body
    ldr w23, [x28, #460]    // cv_msg_len
    cmp w23, #4
    b.lo tls_connect.fail_free
    ldrb w2, [x22]
    lsl w2, w2, #8
    ldrb w8, [x22, #1]
    orr w2, w2, w8    // sig_alg_u16
    ldrb w4, [x22, #2]
    lsl w4, w4, #8
    ldrb w8, [x22, #3]
    orr w4, w4, w8    // sig_len
    add w8, w4, #4
    cmp w8, w23
    b.ne tls_connect.fail_free

// Verify CertificateVerify signature over RFC 8446 Section 4.4.3 transcript
    ldr x0, [x21, #30720]    // cert_ptrs[0] (leaf_der)
    add x16, x21, #28672    // cert_lens[0] (leaf_len)
    ldr w1, [x16, #2112]
// rdx = sig_alg_u16, r8 = sig_len
    add x3, x22, #4    // sig_ptr
    add x5, x28, #480    // th_before_cv[32]
    call x509_verify_tls_cert_verify
    cbnz x8, tls_connect.fail_free

    mov w14, #1    // mov dword [rbx + TLS_CERT_VERIFIED], 1
    str w14, [x19, #372]
    b tls_connect.x509_done

tls_connect.skip_x509:
    str wzr, [x19, #372]    // mov dword [rbx + TLS_CERT_VERIFIED], 0
tls_connect.x509_done:
// 9. Derive Application Traffic Secrets & Master Secret
// th2 = SHA256(transcript through Server Finished) -> th_hash
    add x0, x19, #240    // lea rdi, [rbx + TLS_TRANSCRIPT]
    add x1, x28, #192
    call sha256_snapshot

// derived2 = HKDF-Expand-Label(hs_secret, "derived", SHA256(""), 32) -> tmp_secret1
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    add x0, x19, #112    // lea rdi, [rbx + TLS_HS_SECRET]
    adrp x1, lbl_derived
    add x1, x1, :lo12:lbl_derived
    mov w2, #7
    adrp x3, sha256_empty
    add x3, x3, :lo12:sha256_empty
    mov w4, #32
    add x5, x28, #144
    call hkdf_expand_label
    add x28, x28, #16

// master_secret = HKDF-Extract(derived2, 0*32) -> TLS_MASTER_SECRET
    add x0, x28, #128
    mov w1, #32
    adrp x2, zero32
    add x2, x2, :lo12:zero32
    mov w3, #32
    add x4, x19, #144    // lea r8,  [rbx + TLS_MASTER_SECRET]
    call hkdf_extract

// c_app_secret -> tmp_secret1, s_app_secret -> tmp_secret2
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    add x0, x19, #144    // lea rdi, [rbx + TLS_MASTER_SECRET]
    adrp x1, lbl_c_ap_traffic
    add x1, x1, :lo12:lbl_c_ap_traffic
    mov w2, #12
    add x3, x28, #208
    mov w4, #32
    add x5, x28, #144
    call hkdf_expand_label

    mov x14, #32
    str x14, [x28]
    add x0, x19, #144    // lea rdi, [rbx + TLS_MASTER_SECRET]
    adrp x1, lbl_s_ap_traffic
    add x1, x1, :lo12:lbl_s_ap_traffic
    mov w2, #12
    add x3, x28, #208
    mov w4, #32
    add x5, x28, #176
    call hkdf_expand_label
    add x28, x28, #16

// 10. Send Client ChangeCipherSpec (middlebox compat)
    ldr w0, [x19]    // mov edi, [rbx + TLS_FD]
    adrp x1, tls_ccs_record
    add x1, x1, :lo12:tls_ccs_record
    mov w2, #6
    call sys_write_all
    cmp x8, #6
    b.ne tls_connect.fail_free

// 11. Compute and send encrypted Client Finished (using client handshake keys)
// client_finished_key = HKDF-Expand-Label(c_hs_secret, "finished", "", 32) -> verify_buf
    sub x28, x28, #16
    mov x14, #32
    str x14, [x28]
    add x0, x19, #176    // lea rdi, [rbx + TLS_C_HS_SECRET]
    adrp x1, lbl_finished
    add x1, x1, :lo12:lbl_finished
    mov w2, #8
    adrp x3, zero32
    add x3, x3, :lo12:zero32
    mov w4, #0
    add x5, x28, #304
    call hkdf_expand_label
    add x28, x28, #16

// client_fin_msg = {0x14, 0x00, 0x00, 0x20} || HMAC-SHA256(client_finished_key, th2)
    mov w14, #20
    strb w14, [x28, #320]
    strb wzr, [x28, #321]
    strb wzr, [x28, #322]
    mov w14, #32
    strb w14, [x28, #323]
    add x0, x28, #288
    mov w1, #32
    add x2, x28, #192    // th2
    mov w3, #32
    add x4, x28, #324
    call hmac_sha256

    mov x0, x19
    mov w14, #22    // Handshake inner content type
    bfi x1, x14, #0, #8
    add x2, x28, #320
    mov w3, #36
    call tls_send_record
    cbnz x8, tls_connect.fail_free

// 12. Switch to Application Traffic Keys & IVs
    add x0, x28, #128    // c_app_secret
    add x1, x19, #8    // lea rsi, [rbx + TLS_CLIENT_KEY]
    add x2, x19, #40    // lea rdx, [rbx + TLS_CLIENT_IV]
    call tls_derive_traffic_keys

    add x0, x28, #160    // s_app_secret
    add x1, x19, #52    // lea rsi, [rbx + TLS_SERVER_KEY]
    add x2, x19, #84    // lea rdx, [rbx + TLS_SERVER_IV]
    call tls_derive_traffic_keys

    str xzr, [x19, #96]    // mov qword [rbx + TLS_CLIENT_SEQ], 0
    str xzr, [x19, #104]    // mov qword [rbx + TLS_SERVER_SEQ], 0
    str wzr, [x19, #360]    // mov dword [rbx + TLS_PT_OFF], 0
    str wzr, [x19, #364]    // mov dword [rbx + TLS_PT_LEN], 0
    mov w14, #2    // mov dword [rbx + TLS_STATE], 2
    str w14, [x19, #4]

// Free temp handshake buffer (after wiping ML-KEM dk) & record total TLS+X.509 handshake time
    ldr x0, [x28, #432]
    cbz x0, tls_connect.no_free_hs_ok
    add x0, x0, #32768
    mov w1, #2400
    call mem_zero
    ldr x0, [x28, #432]
    mov w1, #36864
    call mem_free_pages
    str xzr, [x28, #432]
tls_connect.no_free_hs_ok:
    call sys_now_us
    ldr x15, [x28, #440]
    sub x8, x8, x15
    str w8, [x19, #380]    // mov [rbx + TLS_HS_US], eax

// Wipe stack secrets
    mov x0, x28
    mov w1, #360
    call mem_zero
    add x0, x28, #512
    mov w1, #64
    call mem_zero

    mov w8, #0
    b tls_connect.ret

tls_connect.fail_free:
    ldr x0, [x28, #432]
    cbz x0, tls_connect.no_free_hs_err
    add x0, x0, #32768
    mov w1, #2400
    call mem_zero
    ldr x0, [x28, #432]
    mov w1, #36864
    call mem_free_pages
    str xzr, [x28, #432]
tls_connect.no_free_hs_err:
    ldr x0, [x19, #352]    // mov rdi, [rbx + TLS_IO_BUF]
    mov w1, #0x10000
    call mem_free_pages
    str xzr, [x19, #352]    // mov qword [rbx + TLS_IO_BUF], 0
tls_connect.fail:
    mov x0, x28
    mov w1, #360
    call mem_zero
    add x0, x28, #512
    mov w1, #64
    call mem_zero
    mov x8, #-1
tls_connect.ret:
    add x28, x28, #616
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// tls_write(rdi=tls_conn_ptr, rsi=buf, rdx=len) -> rax = bytes written or -1
// ----------------------------------------------------------------------------
tls_write:
    ldr w14, [x0, #4]    // cmp dword [rdi + TLS_STATE], 2
    cmp w14, #2
    b.ne tls_write.err_fast
    cbz x2, tls_write.zero_fast
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!    // 5 pushes + 8 ret = 48 (16B aligned)
    mov x19, x0
    mov x21, x1
    mov x22, x2    // remaining
    mov w23, #0    // total written
tls_write.loop:
    cbz x22, tls_write.done
    mov x24, x22
    cmp x24, #16384
    b.ls tls_write.send
    mov w24, #16384
tls_write.send:
    mov x0, x19
    mov w14, #23    // ApplicationData
    bfi x1, x14, #0, #8
    mov x2, x21
    mov x3, x24
    call tls_send_record
    cbnz x8, tls_write.err
    add x21, x21, x24
    sub x22, x22, x24
    add x23, x23, x24
    b tls_write.loop
tls_write.done:
    mov x8, x23
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
tls_write.err:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
tls_write.err_fast:
    mov x8, #-1
    return
tls_write.zero_fast:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// tls_read(rdi=tls_conn_ptr, rsi=buf, rdx=cap) -> rax (>0 bytes, 0 EOF, -1 err)
// ----------------------------------------------------------------------------
tls_read:
    ldr w14, [x0, #4]    // cmp dword [rdi + TLS_STATE], 2
    cmp w14, #2
    b.ne tls_read.err_fast
    cbz x2, tls_read.eof_fast
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #40    // [0] inner_type, [8] data_ptr, [16] data_len (32+8+40=80)
    mov x19, x0    // tls
    mov x21, x1    // buf
    mov x22, x2    // cap

// 1. Serve buffered plaintext if available
    ldr w8, [x19, #364]    // mov eax, [rbx + TLS_PT_LEN]
    cbz w8, tls_read.read_rec
    mov x23, x22
    cmp x23, x8
    b.ls tls_read.take_buf
    mov x23, x8
tls_read.take_buf:
    mov x0, x21
    ldr x1, [x19, #352]    // mov rsi, [rbx + TLS_IO_BUF]
    add x1, x1, #32768
    ldr w3, [x19, #360]    // mov ecx, [rbx + TLS_PT_OFF]
    add x1, x1, x3
    mov x2, x23
    call mem_copy
    ldr w14, [x19, #360]    // add [rbx + TLS_PT_OFF], r14d
    add w14, w14, w23
    str w14, [x19, #360]
    ldr w14, [x19, #364]    // sub [rbx + TLS_PT_LEN], r14d
    sub w14, w14, w23
    str w14, [x19, #364]
    mov x8, x23
    b tls_read.ret

tls_read.read_rec:
    mov x0, x19
    mov x1, x28    // inner_type
    add x2, x28, #8    // data_ptr
    add x3, x28, #16    // data_len
    call tls_recv_record
    cmp x8, #0
    b.mi tls_read.err
    b.eq tls_read.eof

    ldrb w8, [x28]
    and w14, w8, #0xff    // Post-handshake Handshake (NewSessionTicket, etc.) -> ignore
    cmp w14, #22
    b.eq tls_read.read_rec
    and w14, w8, #0xff    // Encrypted Alert
    cmp w14, #21
    b.eq tls_read.handle_alert
    and w14, w8, #0xff    // ApplicationData
    cmp w14, #23
    b.ne tls_read.err

    ldr x23, [x28, #16]    // data_len
    cbz x23, tls_read.read_rec    // ignore empty AppData record

    cmp x23, x22
    b.ls tls_read.copy_all

// Copy cap bytes to caller, buffer remainder at io_buf + 32768
    mov x0, x21
    ldr x1, [x28, #8]
    mov x2, x22
    call mem_copy

    sub x23, x23, x22    // rem
    ldr x0, [x19, #352]    // mov rdi, [rbx + TLS_IO_BUF]
    add x0, x0, #32768
    ldr x1, [x28, #8]
    add x1, x1, x22
    mov x2, x23
    call mem_copy
    str wzr, [x19, #360]    // mov dword [rbx + TLS_PT_OFF], 0
    str w23, [x19, #364]    // mov [rbx + TLS_PT_LEN], r14d
    mov x8, x22
    b tls_read.ret

tls_read.copy_all:
    mov x0, x21
    ldr x1, [x28, #8]
    mov x2, x23
    call mem_copy
    mov x8, x23
    b tls_read.ret

tls_read.handle_alert:
    ldr x14, [x28, #16]
    cmp x14, #2
    b.lo tls_read.err
    ldr x8, [x28, #8]
    // close_notify
    ldrb w14, [x8, #1]
    cbnz w14, tls_read.err
tls_read.eof:
    mov w8, #0
    b tls_read.ret
tls_read.err:
    mov x8, #-1
tls_read.ret:
    add x28, x28, #40
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
tls_read.eof_fast:
    mov w8, #0
    return
tls_read.err_fast:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// tls_close(rdi=tls_conn_ptr) - sends CloseNotify, frees io_buf, zeroes keys
// ----------------------------------------------------------------------------
tls_close:
    cbz x0, tls_close.ret_fast
    str x19, [x28, #-8]!
    mov x19, x0

    ldr w14, [x19, #4]    // cmp dword [rbx + TLS_STATE], 2
    cmp w14, #2
    b.ne tls_close.free_buf
    // cmp qword [rbx + TLS_IO_BUF], 0
    ldr x14, [x19, #352]
    cbz x14, tls_close.free_buf
// Send encrypted CloseNotify alert (best-effort)
    mov x0, x19
    mov w14, #21
    bfi x1, x14, #0, #8
    adrp x2, tls_close_alert
    add x2, x2, :lo12:tls_close_alert
    mov w3, #2
    call tls_send_record

tls_close.free_buf:
    ldr x0, [x19, #352]    // mov rdi, [rbx + TLS_IO_BUF]
    cbz x0, tls_close.wipe
    mov w1, #0x10000
    call mem_free_pages

tls_close.wipe:
    mov x0, x19
    mov w1, #448    // mov esi, TLS_SIZE
    call mem_zero
    mov w14, #3    // mov dword [rbx + TLS_STATE], 3
    str w14, [x19, #4]
    ldr x19, [x28], #8
tls_close.ret_fast:
    return

