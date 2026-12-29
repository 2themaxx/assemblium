// Translated from src/net/quic.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/quic.asm - Pure x86-64 Assembly QUIC v1 (RFC 9000 / RFC 9001) + AES-128-GCM
// Implements:
//   - Hardware AES-NI + PCLMULQDQ AES-128-GCM with compact software fallback
//   - QUIC v1 Variable-Length Integers, Initial/Handshake/1-RTT Key Derivation
//   - Header Protection (AES-128-ECB & ChaCha20), Packet Protection (AES-128-GCM & ChaCha20-Poly1305)
//   - Coalesced UDP datagram RX, out-of-order CRYPTO & STREAM reassembly, ACKs, Retry, flow control
//   - Embedded TLS 1.3 handshake with fail-closed X.509 chain & CertificateVerify verification
// Zero libc, zero external libraries. System V AMD64 ABI.

// ============================================================================
// Constants & QuicConn Layout (96 KB page block)
// ============================================================================

// KeySet struct (80 bytes)

// PnSpace struct (32 bytes)

// Stream Reassembler struct (288 bytes)

// QuicConn offsets

// Embedded buffers inside the 96 KB QuicConn allocation

// Handshake flag bits

// ============================================================================
// Read-only data
// ============================================================================
.section .rodata, "a", %progbits
.balign 16

.balign 16
gcm_bswap_mask:
    .byte 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0

// AES-128 S-box (for software fallback if CPU lacks AES-NI)
aes_sbox:
    .byte 99, 124, 119, 123, 242, 107, 111, 197, 48, 1, 103, 43, 254, 215, 171, 118
    .byte 202, 130, 201, 125, 250, 89, 71, 240, 173, 212, 162, 175, 156, 164, 114, 192
    .byte 183, 253, 147, 38, 54, 63, 247, 204, 52, 165, 229, 241, 113, 216, 49, 21
    .byte 4, 199, 35, 195, 24, 150, 5, 154, 7, 18, 128, 226, 235, 39, 178, 117
    .byte 9, 131, 44, 26, 27, 110, 90, 160, 82, 59, 214, 179, 41, 227, 47, 132
    .byte 83, 209, 0, 237, 32, 252, 177, 91, 106, 203, 190, 57, 74, 76, 88, 207
    .byte 208, 239, 170, 251, 67, 77, 51, 133, 69, 249, 2, 127, 80, 60, 159, 168
    .byte 81, 163, 64, 143, 146, 157, 56, 245, 188, 182, 218, 33, 16, 255, 243, 210
    .byte 205, 12, 19, 236, 95, 151, 68, 23, 196, 167, 126, 61, 100, 93, 25, 115
    .byte 96, 129, 79, 220, 34, 42, 144, 136, 70, 238, 184, 20, 222, 94, 11, 219
    .byte 224, 50, 58, 10, 73, 6, 36, 92, 194, 211, 172, 98, 145, 149, 228, 121
    .byte 231, 200, 55, 109, 141, 213, 78, 169, 108, 86, 244, 234, 101, 122, 174, 8
    .byte 186, 120, 37, 46, 28, 166, 180, 198, 232, 221, 116, 31, 75, 189, 139, 138
    .byte 112, 62, 181, 102, 72, 3, 246, 14, 97, 53, 87, 185, 134, 193, 29, 158
    .byte 225, 248, 152, 17, 105, 217, 142, 148, 155, 30, 135, 233, 206, 85, 40, 223
    .byte 140, 161, 137, 13, 191, 230, 66, 104, 65, 153, 45, 15, 176, 84, 187, 22

aes_rcon:
    .byte 1, 2, 4, 8, 16, 32, 64, 128, 27, 54

// RFC 9001 v1 Initial Salt (20 bytes)
quic_v1_salt:
    .byte 56, 118, 44, 247, 245, 89, 52, 179, 77, 23
    .byte 154, 230, 164, 200, 12, 173, 204, 187, 127, 10

// SHA-256("")
q_sha256_empty:
    .byte 227, 176, 196, 66, 152, 252, 28, 20
    .byte 154, 251, 244, 200, 153, 111, 185, 36
    .byte 39, 174, 65, 228, 100, 155, 147, 76
    .byte 164, 149, 153, 27, 120, 82, 184, 85

q_zero32:
    .rept 32
    .byte 0
    .endr

q_hrr_random:
    .byte 207, 33, 173, 116, 229, 154, 97, 17
    .byte 190, 29, 140, 2, 30, 101, 184, 145
    .byte 194, 162, 17, 22, 122, 187, 140, 94
    .byte 7, 158, 9, 226, 200, 168, 51, 156

// HKDF labels
q_lbl_client_in:
    .ascii "client in"
q_lbl_server_in:
    .ascii "server in"
q_lbl_quic_key:
    .ascii "quic key"
q_lbl_quic_iv:
    .ascii "quic iv"
q_lbl_quic_hp:
    .ascii "quic hp"
q_lbl_derived:
    .ascii "derived"
q_lbl_c_hs:
    .ascii "c hs traffic"
q_lbl_s_hs:
    .ascii "s hs traffic"
q_lbl_c_ap:
    .ascii "c ap traffic"
q_lbl_s_ap:
    .ascii "s ap traffic"
q_lbl_finished:
    .ascii "finished"

// Static TLS 1.3 ClientHello extensions for QUIC/h3
q_ch_ext_static:
// supported_versions (0x002b): TLS 1.3 (0x0304)
    .byte 0, 43, 0, 3, 2, 3, 4
// supported_groups (0x000a): X25519MLKEM768 (0x11ec), x25519 (0x001d)
    .byte 0, 10, 0, 6, 0, 4, 17, 236, 0, 29
// signature_algorithms (0x000d): 6 verified schemes
    .byte 0, 13, 0, 14, 0, 12
    .byte 4, 3    // ecdsa_secp256r1_sha256
    .byte 5, 3    // ecdsa_secp384r1_sha384
    .byte 8, 4    // rsa_pss_rsae_sha256
    .byte 8, 5    // rsa_pss_rsae_sha384
    .byte 4, 1    // rsa_pkcs1_sha256
    .byte 5, 1    // rsa_pkcs1_sha384
// ALPN (0x0010): ["h3"]
    .byte 0, 16, 0, 5, 0, 3, 2, 0x68, 0x33

// Fixed prefix of quic_transport_parameters (ext 0x0039) body:
//   0x01 max_idle_timeout                = 30000    (varint 0x80007530, len 4)
//   0x03 max_udp_payload_size            = 1472     (varint 0x45c0, len 2)
//   0x04 initial_max_data                = 4194304  (varint 0x80400000, len 4)
//   0x05 initial_max_stream_data_bidi_l  = 4194304  (varint 0x80400000, len 4)
//   0x06 initial_max_stream_data_bidi_r  = 4194304  (varint 0x80400000, len 4)
//   0x07 initial_max_stream_data_uni     = 1048576  (varint 0x80100000, len 4)
//   0x08 initial_max_streams_bidi        = 16       (varint 0x10, len 1)
//   0x09 initial_max_streams_uni         = 16       (varint 0x10, len 1)
//   Followed dynamically by 0x0f initial_source_connection_id (len 8 + 8 bytes scid)
q_tp_static:
    .byte 1, 4, 128, 0, 117, 48
    .byte 3, 2, 69, 192
    .byte 4, 4, 128, 64, 0, 0
    .byte 5, 4, 128, 64, 0, 0
    .byte 6, 4, 128, 64, 0, 0
    .byte 7, 4, 128, 16, 0, 0
    .byte 8, 1, 16
    .byte 9, 1, 16

.section .bss, "aw", %nobits
.balign 4
.balign 4
g_aes_hw_checked:
    .skip 4
g_aes_hw_avail:
    .skip 4
g_quic_no_h3_ips:
    .skip 64
g_quic_no_h3_idx:
    .skip 4

.section .text, "ax", %progbits
.balign 16

// Public exports
.global aes128_ecb_block
.global aes128_gcm_encrypt
.global aes128_gcm_decrypt
.global quic_derive_initial_secrets
.global quic_varint_encode
.global quic_varint_decode
.global quic_parse_frames
.global quic_connect
.global quic_stream_send
.global quic_stream_recv
.global quic_is_cert_verified
.global quic_is_pq
.global quic_get_hs_us
.global quic_close

// ============================================================================
// SECTION 1: AES-128 & AES-128-GCM (Hardware AES-NI + PCLMULQDQ + SW Fallback)
// ============================================================================

// Internal: aes_check_hw() -> eax = 1 if AES-NI + PCLMULQDQ present, 0 otherwise
aes_check_hw:
    adrp x16, g_aes_hw_checked
    ldr w14, [x16, :lo12:g_aes_hw_checked]
    cbnz w14, aes_check_hw.cached
    str x19, [x28, #-8]!
    mov w8, #1
    bl __cpuid
    mov w8, #0
    tst w3, #0x2000000    // AES-NI
    b.eq aes_check_hw.store
    tst w3, #0x2    // PCLMULQDQ
    b.eq aes_check_hw.store
    mov w8, #1
aes_check_hw.store:
    adrp x16, g_aes_hw_avail
    str w8, [x16, :lo12:g_aes_hw_avail]
    mov w14, #1
    adrp x16, g_aes_hw_checked
    str w14, [x16, :lo12:g_aes_hw_checked]
    ldr x19, [x28], #8
    return
aes_check_hw.cached:
    adrp x16, g_aes_hw_avail
    ldr w8, [x16, :lo12:g_aes_hw_avail]
    return

// Internal: aes128_expand_ni(rdi=key16, rsi=rk176_aligned16)
aes128_expand_ni:
    ldr q0, [x0]
    str q0, [x1]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #1
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #16]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #2
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #32]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #4
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #48]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #8
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #64]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #16
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #80]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #32
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #96]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #64
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #112]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #128
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #128]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #27
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #144]
    movi v19.2d, #0
    dup v17.4s, v0.s[1]
    dup v18.4s, v0.s[3]
    aese v17.16b, v19.16b
    aese v18.16b, v19.16b
    mov w13, #54
    fmov w12, s17
    eor w12, w13, w12, ror #8
    mov v17.s[1], w12
    fmov w12, s18
    eor w12, w13, w12, ror #8
    mov v18.s[1], w12
    zip1 v1.2d, v17.2d, v18.2d
    call aes128_expand_ni.step
    str q0, [x1, #160]
    return
aes128_expand_ni.step:
    dup v1.4s, v1.s[3]
    mov v2.16b, v0.16b
    movi v17.2d, #0
    ext v2.16b, v17.16b, v2.16b, #12
    eor v0.16b, v0.16b, v2.16b
    movi v17.2d, #0
    ext v2.16b, v17.16b, v2.16b, #12
    eor v0.16b, v0.16b, v2.16b
    movi v17.2d, #0
    ext v2.16b, v17.16b, v2.16b, #12
    eor v0.16b, v0.16b, v2.16b
    eor v0.16b, v0.16b, v1.16b
    return

// Internal: aes128_enc_xmm0_ni(rdi=rk176_aligned16, xmm0=block) -> xmm0=encrypted
aes128_enc_xmm0_ni:
    ldr q16, [x0]
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #16]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    aesmc v0.16b, v0.16b
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #32]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    aesmc v0.16b, v0.16b
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #48]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    aesmc v0.16b, v0.16b
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #64]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    aesmc v0.16b, v0.16b
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #80]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    aesmc v0.16b, v0.16b
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #96]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    aesmc v0.16b, v0.16b
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #112]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    aesmc v0.16b, v0.16b
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #128]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    aesmc v0.16b, v0.16b
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #144]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    aesmc v0.16b, v0.16b
    eor v0.16b, v0.16b, v16.16b
    ldr q16, [x0, #160]
    movi v17.2d, #0
    aese v0.16b, v17.16b
    eor v0.16b, v0.16b, v16.16b
    return

// Internal: ghash_mul_pclmul(xmm0=X_ref, xmm1=H_ref) -> xmm0 = (X * H) in reflected bit order
// Clobbers xmm2..xmm9. Both inputs and output are byte-swapped (bswap128) form.
ghash_mul_pclmul:
// Karatsuba / schoolbook 128x128 -> 256-bit carry-less multiply: (xmm6 : xmm3)
    mov v3.16b, v0.16b
    dup v17.2d, v3.d[0]    // lo = X0 * H0
    dup v18.2d, v1.d[0]
    pmull v3.1q, v17.1d, v18.1d
    mov v6.16b, v0.16b
    dup v17.2d, v6.d[1]    // hi = X1 * H1
    dup v18.2d, v1.d[1]
    pmull v6.1q, v17.1d, v18.1d
    mov v4.16b, v0.16b
    dup v17.2d, v4.d[0]    // m1 = X0 * H1
    dup v18.2d, v1.d[1]
    pmull v4.1q, v17.1d, v18.1d
    mov v5.16b, v0.16b
    dup v17.2d, v5.d[1]    // m2 = X1 * H0
    dup v18.2d, v1.d[0]
    pmull v5.1q, v17.1d, v18.1d
    eor v4.16b, v4.16b, v5.16b    // mid = m1 ^ m2
    mov v5.16b, v4.16b
    movi v17.2d, #0
    ext v4.16b, v17.16b, v4.16b, #8
    movi v17.2d, #0
    ext v5.16b, v5.16b, v17.16b, #8
    eor v3.16b, v3.16b, v4.16b    // xmm3 = full low 128
    eor v6.16b, v6.16b, v5.16b    // xmm6 = full high 128

// Shift 256-bit product (xmm6 : xmm3) left by 1 bit for reflected GF(2^128) alignment
    mov v7.16b, v6.16b
    shl v6.2d, v6.2d, #1
    ushr v7.2d, v7.2d, #63
    movi v17.2d, #0
    ext v7.16b, v17.16b, v7.16b, #8
    orr v6.16b, v6.16b, v7.16b

    mov v7.16b, v3.16b
    ushr v7.2d, v7.2d, #63
    mov v8.16b, v7.16b
    movi v17.2d, #0
    ext v8.16b, v8.16b, v17.16b, #8
    orr v6.16b, v6.16b, v8.16b

    shl v3.2d, v3.2d, #1
    movi v17.2d, #0
    ext v7.16b, v17.16b, v7.16b, #8
    orr v3.16b, v3.16b, v7.16b

// Phase 1: reduce bits 0..6 of L0 into L1 using P(t) = t^128 + t^7 + t^2 + t + 1
    mov v7.16b, v3.16b
    mov v8.16b, v3.16b
    mov v9.16b, v3.16b
    shl v7.2d, v7.2d, #63
    shl v8.2d, v8.2d, #62
    shl v9.2d, v9.2d, #57
    eor v7.16b, v7.16b, v8.16b
    eor v7.16b, v7.16b, v9.16b
    movi v17.2d, #0
    ext v7.16b, v17.16b, v7.16b, #8
    eor v3.16b, v3.16b, v7.16b    // xmm3 = Q_lo'

// Phase 2: fold Q_lo' ^ (Q_lo' >> 1) ^ (Q_lo' >> 2) ^ (Q_lo' >> 7) into xmm6
    mov v7.16b, v3.16b
    movi v17.2d, #0    // [0 : L1']
    ext v7.16b, v7.16b, v17.16b, #8
    eor v6.16b, v6.16b, v3.16b

    mov v8.16b, v3.16b
    ushr v8.2d, v8.2d, #1
    mov v9.16b, v7.16b
    shl v9.2d, v9.2d, #63
    eor v8.16b, v8.16b, v9.16b
    eor v6.16b, v6.16b, v8.16b

    mov v8.16b, v3.16b
    ushr v8.2d, v8.2d, #2
    mov v9.16b, v7.16b
    shl v9.2d, v9.2d, #62
    eor v8.16b, v8.16b, v9.16b
    eor v6.16b, v6.16b, v8.16b

    mov v8.16b, v3.16b
    ushr v8.2d, v8.2d, #7
    mov v9.16b, v7.16b
    shl v9.2d, v9.2d, #57
    eor v8.16b, v8.16b, v9.16b
    eor v6.16b, v6.16b, v8.16b

    mov v0.16b, v6.16b
    return

// ---- Compact Software AES-128 & GHASH Fallback (if CPU lacks AES-NI/PCLMULQDQ) ----

// Internal: aes128_expand_sw(rdi=key16, rsi=rk176)
aes128_expand_sw:
    stp x21, x19, [x28, #-16]!
    ldr x8, [x0]
    str x8, [x1]
    ldr x8, [x0, #8]
    str x8, [x1, #8]
    adrp x4, aes_sbox
    add x4, x4, :lo12:aes_sbox
    adrp x5, aes_rcon
    add x5, x5, :lo12:aes_rcon
    mov w3, #0    // round 0..9
    add x9, x1, #16    // dst round key
aes128_expand_sw.rloop:
    ldrb w8, [x9, #-3]    // rotword + subword + rcon
    ldrb w8, [x4, x8]
    ldrb w15, [x5, x3]
    eor w14, w8, w15
    bfi x8, x14, #0, #8
    ldrb w15, [x9, #-16]
    eor w14, w8, w15
    bfi x8, x14, #0, #8
    strb w8, [x9]
    ldrb w8, [x9, #-2]
    ldrb w8, [x4, x8]
    ldrb w15, [x9, #-15]
    eor w14, w8, w15
    bfi x8, x14, #0, #8
    strb w8, [x9, #1]
    ldrb w8, [x9, #-1]
    ldrb w8, [x4, x8]
    ldrb w15, [x9, #-14]
    eor w14, w8, w15
    bfi x8, x14, #0, #8
    strb w8, [x9, #2]
    ldrb w8, [x9, #-4]
    ldrb w8, [x4, x8]
    ldrb w15, [x9, #-13]
    eor w14, w8, w15
    bfi x8, x14, #0, #8
    strb w8, [x9, #3]
    mov w2, #4
aes128_expand_sw.wloop:
    add x16, x9, x2
    ldr w8, [x16, #-4]
    add x16, x9, x2
    ldr w15, [x16, #-16]
    eor w8, w8, w15
    str w8, [x9, x2]
    add w2, w2, #4
    cmp w2, #16
    b.lo aes128_expand_sw.wloop
    add x9, x9, #16
    add w3, w3, #1
    cmp w3, #10
    b.lo aes128_expand_sw.rloop
    ldp x21, x19, [x28], #16
    return

// Internal: gf_xtime(al) -> al = (al << 1) ^ ((al & 0x80) ? 0x1b : 0)
aes_xtime:
    and w2, w8, #0xff
    lsl w14, w8, #1
    bfi x8, x14, #0, #8
    tst w2, #0x80
    b.eq aes_xtime.done
    mov w13, #27
    eor w14, w8, w13
    bfi x8, x14, #0, #8
aes_xtime.done:
    return

// Internal: aes128_enc_block_sw(rdi=rk176, rsi=in16, rdx=out16)
aes128_enc_block_sw:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #40    // [0..15] st, [16..31] tmp, [32] out16
    str x2, [x28, #32]
    mov x21, x0    // rk
    adrp x22, aes_sbox
    add x22, x22, :lo12:aes_sbox

// Initial AddRoundKey
    ldr x8, [x1]
    ldr x15, [x21]
    eor x8, x8, x15
    str x8, [x28]
    ldr x8, [x1, #8]
    ldr x15, [x21, #8]
    eor x8, x8, x15
    str x8, [x28, #8]

    mov w23, #1    // round 1..10
aes128_enc_block_sw.round:
// SubBytes + ShiftRows into tmp[0..15]
// Col 0: (0,5,10,15), Col 1: (4,9,14,3), Col 2: (8,13,2,7), Col 3: (12,1,6,11)
    mov w3, #0
aes128_enc_block_sw.sr:
// col c = ecx/4, row r = ecx%4 -> src idx = ((c + r) & 3)*4 + r
    mov w8, w3
    lsr w8, w8, #2    // c
    mov w2, w3
    and w2, w2, #0x3    // r
    add w8, w8, w2
    and w8, w8, #0x3
    lsl w8, w8, #2
    add w8, w8, w2
    ldrb w19, [x28, x8]
    ldrb w14, [x22, x19]
    bfi x19, x14, #0, #8
    add x16, x28, x3
    strb w19, [x16, #16]
    add w3, w3, #1
    cmp w3, #16
    b.lo aes128_enc_block_sw.sr

    cmp w23, #10
    b.eq aes128_enc_block_sw.last_ark

// MixColumns: tmp -> st
    mov w3, #0    // col offset 0,4,8,12
aes128_enc_block_sw.mc:
    add x16, x28, x3
    ldrb w14, [x16, #16]
    bfi x4, x14, #0, #8
    add x16, x28, x3
    ldrb w14, [x16, #17]
    bfi x5, x14, #0, #8
    add x16, x28, x3
    ldrb w14, [x16, #18]
    bfi x9, x14, #0, #8
    add x16, x28, x3
    ldrb w14, [x16, #19]
    bfi x10, x14, #0, #8
    bfi x19, x4, #0, #8
    eor w14, w19, w5
    bfi x19, x14, #0, #8
    eor w14, w19, w9
    bfi x19, x14, #0, #8
    eor w14, w19, w10    // t = a0^a1^a2^a3
    bfi x19, x14, #0, #8

    bfi x8, x4, #0, #8
    eor w14, w8, w5
    bfi x8, x14, #0, #8
    call aes_xtime
    eor w14, w8, w19
    bfi x8, x14, #0, #8
    eor w14, w8, w4
    bfi x8, x14, #0, #8
    strb w8, [x28, x3]

    bfi x8, x5, #0, #8
    eor w14, w8, w9
    bfi x8, x14, #0, #8
    call aes_xtime
    eor w14, w8, w19
    bfi x8, x14, #0, #8
    eor w14, w8, w5
    bfi x8, x14, #0, #8
    add x16, x28, x3
    strb w8, [x16, #1]

    bfi x8, x9, #0, #8
    eor w14, w8, w10
    bfi x8, x14, #0, #8
    call aes_xtime
    eor w14, w8, w19
    bfi x8, x14, #0, #8
    eor w14, w8, w9
    bfi x8, x14, #0, #8
    add x16, x28, x3
    strb w8, [x16, #2]

    bfi x8, x10, #0, #8
    eor w14, w8, w4
    bfi x8, x14, #0, #8
    call aes_xtime
    eor w14, w8, w19
    bfi x8, x14, #0, #8
    eor w14, w8, w10
    bfi x8, x14, #0, #8
    add x16, x28, x3
    strb w8, [x16, #3]

    add w3, w3, #4
    cmp w3, #16
    b.lo aes128_enc_block_sw.mc
    b aes128_enc_block_sw.do_ark

aes128_enc_block_sw.last_ark:
    ldr x8, [x28, #16]
    str x8, [x28]
    ldr x8, [x28, #24]
    str x8, [x28, #8]

aes128_enc_block_sw.do_ark:
    mov w8, w23
    lsl w8, w8, #4
    ldr x2, [x21, x8]
    ldr x14, [x28]
    eor x14, x14, x2
    str x14, [x28]
    add x16, x21, x8
    ldr x2, [x16, #8]
    ldr x14, [x28, #8]
    eor x14, x14, x2
    str x14, [x28, #8]

    add w23, w23, #1
    cmp w23, #10
    b.ls aes128_enc_block_sw.round

    ldr x2, [x28, #32]
    ldr x8, [x28]
    str x8, [x2]
    ldr x8, [x28, #8]
    str x8, [x2, #8]

    add x28, x28, #40
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: ghash_mul_sw(rdi=X16_be, rsi=H16_be) -> overwrites X16_be with X*H in GF(2^128)
ghash_mul_sw:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
// Load X and V=H as big-endian 128-bit ints (hi = b[0..7] bswapped, lo = b[8..15] bswapped)
    ldr x4, [x0]
    rev x4, x4    // x_hi
    ldr x5, [x0, #8]
    rev x5, x5    // x_lo
    ldr x9, [x1]
    rev x9, x9    // v_hi
    ldr x10, [x1, #8]
    rev x10, x10    // v_lo
    mov w21, #0    // z_hi = 0
    mov w22, #0    // z_lo = 0
    movz x19, #0xe100, lsl #48    // R constant
    mov w3, #128
ghash_mul_sw.bit_lp:
    cmp x4, #0    // MSB of X (bit 63 of x_hi)
    b.pl ghash_mul_sw.no_add
    eor x21, x21, x9
    eor x22, x22, x10
ghash_mul_sw.no_add:
// Shift X left by 1
    extr x4, x4, x5, #63
    lsl x5, x5, #1
// Shift V right by 1, XOR R if LSB of V was 1
    mov x8, x10
    and w8, w8, #0x1
    extr x10, x9, x10, #1
    lsr x9, x9, #1
    cbz w8, ghash_mul_sw.next
    eor x9, x9, x19
ghash_mul_sw.next:
    subs w3, w3, #1
    b.ne ghash_mul_sw.bit_lp
    rev x21, x21
    rev x22, x22
    str x21, [x0]
    str x22, [x0, #8]
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// aes128_ecb_block(rdi=key16, rsi=in16, rdx=out16)
// ----------------------------------------------------------------------------
aes128_ecb_block:
    str x20, [x28, #-8]!
    mov x20, x28
    and x28, x28, #0xfffffffffffffff0
    sub x28, x28, #208    // [0..175] rk176, [176] in16, [184] out16, [192] key16
    str x0, [x28, #192]
    str x1, [x28, #176]
    str x2, [x28, #184]
    call aes_check_hw
    cbz w8, aes128_ecb_block.sw
    ldr x0, [x28, #192]
    mov x1, x28
    call aes128_expand_ni
    ldr x1, [x28, #176]
    ldr q0, [x1]
    mov x0, x28
    call aes128_enc_xmm0_ni
    ldr x2, [x28, #184]
    str q0, [x2]
    b aes128_ecb_block.done
aes128_ecb_block.sw:
    ldr x0, [x28, #192]
    mov x1, x28
    call aes128_expand_sw
    mov x0, x28
    ldr x1, [x28, #176]
    ldr x2, [x28, #184]
    call aes128_enc_block_sw
aes128_ecb_block.done:
    mov x28, x20
    ldr x20, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal unified GCM core:
// aes128_gcm_core(rdi=key16, rsi=iv12, rdx=aad, rcx=aad_len,
//                 r8=in, r9=len, [rbp+16]=out, [rbp+24]=tag16, r10d=is_decrypt)
// Returns 0 on success, -1 on decrypt auth failure.
// ----------------------------------------------------------------------------
aes128_gcm_core:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Align stack to 16 bytes for xmm/movdqa
    and x28, x28, #0xfffffffffffffff0
    sub x28, x28, #384
// Stack layout (all 16-byte aligned):
//   [rsp + 0..175]   : rk[11] (176B)
//   [rsp + 176..191] : H (reflected if HW, BE if SW)
//   [rsp + 192..207] : Y (GHASH accumulator)
//   [rsp + 208..223] : S0 = AES(J0)
//   [rsp + 224..239] : ctr_blk (16B: iv12 || be32(ctr))
//   [rsp + 240..255] : tmp_blk (16B)
//   [rsp + 256..271] : expected_tag (16B)
//   [rsp + 272]      : aad
//   [rsp + 280]      : aad_len
//   [rsp + 288]      : in
//   [rsp + 296]      : len
//   [rsp + 304]      : out
//   [rsp + 312]      : tag16
//   [rsp + 320]      : is_decrypt (dword)
//   [rsp + 324]      : hw_flag (dword)
//   [rsp + 328]      : key16
//   [rsp + 336]      : iv12

    str x0, [x28, #328]
    str x1, [x28, #336]
    str x2, [x28, #272]
    str x3, [x28, #280]
    str x4, [x28, #288]
    str x5, [x28, #296]
    ldr x8, [x20, #16]
    str x8, [x28, #304]
    ldr x8, [x20, #24]
    str x8, [x28, #312]
    str w9, [x28, #320]

    call aes_check_hw
    str w8, [x28, #324]

// Expand AES-128 key
    ldr x0, [x28, #328]
    mov x1, x28
    cbz w8, aes128_gcm_core.exp_sw
    call aes128_expand_ni
// H = bswap128(AES_K(0))
    movi v0.2d, #0
    mov x0, x28
    call aes128_enc_xmm0_ni
    adrp x16, gcm_bswap_mask
    ldr q16, [x16, :lo12:gcm_bswap_mask]
    movi v17.16b, #0x8f
    and v17.16b, v17.16b, v16.16b
    tbl v0.16b, {v0.16b}, v17.16b
    str q0, [x28, #176]
    b aes128_gcm_core.init_j0
aes128_gcm_core.exp_sw:
    call aes128_expand_sw
    movi v0.2d, #0
    str q0, [x28, #240]
    mov x0, x28
    add x1, x28, #240
    add x2, x28, #176
    call aes128_enc_block_sw

aes128_gcm_core.init_j0:
// J0 = iv12 || 0x00000001
    ldr x1, [x28, #336]
    ldr x8, [x1]
    str x8, [x28, #224]
    ldr w8, [x1, #8]
    str w8, [x28, #232]
    mov w14, #0x1000000    // be32(1)
    str w14, [x28, #236]

// S0 = AES_K(J0)
    ldr w14, [x28, #324]
    cbz w14, aes128_gcm_core.s0_sw
    ldr q0, [x28, #224]
    mov x0, x28
    call aes128_enc_xmm0_ni
    str q0, [x28, #208]
    b aes128_gcm_core.init_ghash
aes128_gcm_core.s0_sw:
    mov x0, x28
    add x1, x28, #224
    add x2, x28, #208
    call aes128_enc_block_sw

aes128_gcm_core.init_ghash:
// Y = 0
    movi v0.2d, #0
    str q0, [x28, #192]

// 1. GHASH AAD
    ldr x21, [x28, #272]    // ptr
    ldr x22, [x28, #280]    // rem
    call aes128_gcm_core.ghash_buf

// If decrypt: GHASH ciphertext FIRST, verify tag, THEN CTR-decrypt!
    ldr w14, [x28, #320]
    cbnz w14, aes128_gcm_core.dec_path

// ---- ENCRYPT PATH: CTR-encrypt in->out, then GHASH ciphertext ----
    ldr x21, [x28, #288]    // in (pt)
    ldr x22, [x28, #304]    // out (ct)
    ldr x23, [x28, #296]    // len
    call aes128_gcm_core.ctr_crypt

// GHASH ciphertext (out, len)
    ldr x21, [x28, #304]
    ldr x22, [x28, #296]
    call aes128_gcm_core.ghash_buf

// Finalize GHASH with length block & output tag = GHASH ^ S0
    call aes128_gcm_core.ghash_final
    ldr x2, [x28, #312]    // tag16_out
    ldr q0, [x28, #256]
    str q0, [x2]
    mov w8, #0
    b aes128_gcm_core.ret

aes128_gcm_core.dec_path:
// ---- DECRYPT PATH: GHASH ciphertext (in, len), verify tag, THEN CTR-decrypt ----
    ldr x21, [x28, #288]    // in (ct)
    ldr x22, [x28, #296]    // len
    call aes128_gcm_core.ghash_buf

    call aes128_gcm_core.ghash_final
// Constant-time 16-byte compare expected_tag vs tag16_in
    ldr x2, [x28, #312]
    ldr x8, [x2]
    ldr x15, [x28, #256]
    eor x8, x8, x15
    ldr x3, [x2, #8]
    ldr x15, [x28, #264]
    eor x3, x3, x15
    orr x8, x8, x3
    cmp x8, #0
    b.ne aes128_gcm_core.auth_fail

// Tag valid -> CTR-decrypt in -> out
    ldr x21, [x28, #288]
    ldr x22, [x28, #304]
    ldr x23, [x28, #296]
    call aes128_gcm_core.ctr_crypt
    mov w8, #0
    b aes128_gcm_core.ret

aes128_gcm_core.auth_fail:
    mov x8, #-1
aes128_gcm_core.ret:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Local helper: .ghash_buf (r12=ptr, r13=rem, updates [rsp+8+192]=Y)
aes128_gcm_core.ghash_buf:
// Note: called via `call`, so frame offsets are shifted by +8!
aes128_gcm_core.gb_full:
    cmp x22, #16
    b.lo aes128_gcm_core.gb_tail
    ldr w14, [x28, #332]
    cbz w14, aes128_gcm_core.gb_full_sw
    ldr q0, [x21]
    adrp x16, gcm_bswap_mask
    ldr q16, [x16, :lo12:gcm_bswap_mask]
    movi v17.16b, #0x8f
    and v17.16b, v17.16b, v16.16b
    tbl v0.16b, {v0.16b}, v17.16b
    ldr q16, [x28, #200]
    eor v0.16b, v0.16b, v16.16b
    ldr q1, [x28, #184]
    call ghash_mul_pclmul
    str q0, [x28, #200]
    b aes128_gcm_core.gb_next
aes128_gcm_core.gb_full_sw:
    ldr x8, [x21]
    ldr x14, [x28, #200]
    eor x14, x14, x8
    str x14, [x28, #200]
    ldr x8, [x21, #8]
    ldr x14, [x28, #208]
    eor x14, x14, x8
    str x14, [x28, #208]
    add x0, x28, #200
    add x1, x28, #184
    call ghash_mul_sw
aes128_gcm_core.gb_next:
    add x21, x21, #16
    sub x22, x22, #16
    b aes128_gcm_core.gb_full

aes128_gcm_core.gb_tail:
    cbz x22, aes128_gcm_core.gb_done
    movi v0.2d, #0
    str q0, [x28, #248]
    mov w3, #0
aes128_gcm_core.gb_cp:
    ldrb w14, [x21, x3]
    bfi x8, x14, #0, #8
    add x16, x28, x3
    strb w8, [x16, #248]
    add w3, w3, #1
    cmp x3, x22
    b.lo aes128_gcm_core.gb_cp
    ldr w14, [x28, #332]
    cbz w14, aes128_gcm_core.gb_tail_sw
    ldr q0, [x28, #248]
    adrp x16, gcm_bswap_mask
    ldr q16, [x16, :lo12:gcm_bswap_mask]
    movi v17.16b, #0x8f
    and v17.16b, v17.16b, v16.16b
    tbl v0.16b, {v0.16b}, v17.16b
    ldr q16, [x28, #200]
    eor v0.16b, v0.16b, v16.16b
    ldr q1, [x28, #184]
    call ghash_mul_pclmul
    str q0, [x28, #200]
    return
aes128_gcm_core.gb_tail_sw:
    ldr x8, [x28, #248]
    ldr x14, [x28, #200]
    eor x14, x14, x8
    str x14, [x28, #200]
    ldr x8, [x28, #256]
    ldr x14, [x28, #208]
    eor x14, x14, x8
    str x14, [x28, #208]
    add x0, x28, #200
    add x1, x28, #184
    call ghash_mul_sw
aes128_gcm_core.gb_done:
    return

// Local helper: .ghash_final -> stores expected_tag into [rsp+8+256]
aes128_gcm_core.ghash_final:
// Length block = be64(aad_len * 8) || be64(len * 8)
    ldr x8, [x28, #288]
    lsl x8, x8, #3
    rev x8, x8
    str x8, [x28, #248]
    ldr x8, [x28, #304]
    lsl x8, x8, #3
    rev x8, x8
    str x8, [x28, #256]

    ldr w14, [x28, #332]
    cbz w14, aes128_gcm_core.gf_sw
    ldr q0, [x28, #248]
    adrp x16, gcm_bswap_mask
    ldr q16, [x16, :lo12:gcm_bswap_mask]
    movi v17.16b, #0x8f
    and v17.16b, v17.16b, v16.16b
    tbl v0.16b, {v0.16b}, v17.16b
    ldr q16, [x28, #200]
    eor v0.16b, v0.16b, v16.16b
    ldr q1, [x28, #184]
    call ghash_mul_pclmul
    adrp x16, gcm_bswap_mask
    ldr q16, [x16, :lo12:gcm_bswap_mask]
    movi v17.16b, #0x8f
    and v17.16b, v17.16b, v16.16b
    tbl v0.16b, {v0.16b}, v17.16b
    ldr q16, [x28, #216]    // ^ S0
    eor v0.16b, v0.16b, v16.16b
    add x16, x28, #264
    str q0, [x16]
    return
aes128_gcm_core.gf_sw:
    ldr x8, [x28, #248]
    ldr x14, [x28, #200]
    eor x14, x14, x8
    str x14, [x28, #200]
    ldr x8, [x28, #256]
    ldr x14, [x28, #208]
    eor x14, x14, x8
    str x14, [x28, #208]
    add x0, x28, #200
    add x1, x28, #184
    call ghash_mul_sw
    ldr q0, [x28, #200]
    ldr q16, [x28, #216]
    eor v0.16b, v0.16b, v16.16b
    add x16, x28, #264
    str q0, [x16]
    return

// Local helper: .ctr_crypt (r12=in, r13=out, r14=len, ctr starts at 2)
aes128_gcm_core.ctr_crypt:
    mov w19, #2    // counter = 2
aes128_gcm_core.cc_lp:
    cbz x23, aes128_gcm_core.cc_done
    mov w8, w19
    rev w8, w8
    str w8, [x28, #244]
    add w19, w19, #1

    ldr w14, [x28, #332]
    cbz w14, aes128_gcm_core.cc_sw
    ldr q0, [x28, #232]
    add x0, x28, #8
    call aes128_enc_xmm0_ni
    cmp x23, #16
    b.lo aes128_gcm_core.cc_tail_ni
    ldr q1, [x21]
    eor v0.16b, v0.16b, v1.16b
    str q0, [x22]
    add x21, x21, #16
    add x22, x22, #16
    sub x23, x23, #16
    b aes128_gcm_core.cc_lp
aes128_gcm_core.cc_tail_ni:
    str q0, [x28, #248]
    b aes128_gcm_core.cc_tail_bytes
aes128_gcm_core.cc_sw:
    add x0, x28, #8
    add x1, x28, #232
    add x2, x28, #248
    call aes128_enc_block_sw
    cmp x23, #16
    b.lo aes128_gcm_core.cc_tail_bytes
    ldr x8, [x21]
    ldr x15, [x28, #248]
    eor x8, x8, x15
    str x8, [x22]
    ldr x8, [x21, #8]
    ldr x15, [x28, #256]
    eor x8, x8, x15
    str x8, [x22, #8]
    add x21, x21, #16
    add x22, x22, #16
    sub x23, x23, #16
    b aes128_gcm_core.cc_lp
aes128_gcm_core.cc_tail_bytes:
    mov w3, #0
aes128_gcm_core.cc_tb:
    ldrb w14, [x21, x3]
    bfi x8, x14, #0, #8
    add x16, x28, x3
    ldrb w15, [x16, #248]
    eor w14, w8, w15
    bfi x8, x14, #0, #8
    strb w8, [x22, x3]
    add w3, w3, #1
    cmp x3, x23
    b.lo aes128_gcm_core.cc_tb
aes128_gcm_core.cc_done:
    return

// aes128_gcm_encrypt(rdi=key16, rsi=iv12, rdx=aad, rcx=aad_len, r8=pt, r9=pt_len,
//                    [rsp+8]=ct_out, [rsp+16]=tag16_out) -> rax=0
aes128_gcm_encrypt:
    mov w9, #0
    b aes128_gcm_core

// aes128_gcm_decrypt(rdi=key16, rsi=iv12, rdx=aad, rcx=aad_len, r8=ct, r9=ct_len,
//                    [rsp+8]=pt_out, [rsp+16]=tag16_in) -> rax=0 ok, -1 auth fail
aes128_gcm_decrypt:
    mov w9, #1
    b aes128_gcm_core

// ============================================================================
// SECTION 2: QUIC Variable-Length Integers (RFC 9000 Section 16)
// ============================================================================

// quic_varint_encode(rdi=dst, rsi=val) -> rax = bytes written (1, 2, 4, or 8)
quic_varint_encode:
    cmp x1, #63
    b.hi quic_varint_encode.v2
    strb w1, [x0]
    mov w8, #1
    return
quic_varint_encode.v2:
    mov x13, #16383
    cmp x1, x13
    b.hi quic_varint_encode.v4
    mov w8, w1
    orr w8, w8, #0x4000
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0]
    mov w8, #2
    return
quic_varint_encode.v4:
    mov x13, #0x3fffffff
    cmp x1, x13
    b.hi quic_varint_encode.v8
    mov w8, w1
    orr w8, w8, #0x80000000
    rev w8, w8
    str w8, [x0]
    mov w8, #4
    return
quic_varint_encode.v8:
    mov x8, x1
    mov x3, #0xc000000000000000
    orr x8, x8, x3
    rev x8, x8
    str x8, [x0]
    mov w8, #8
    return

// quic_varint_decode(rdi=src, rsi=len, rdx=out_val_ptr) -> rax = bytes consumed or -1
quic_varint_decode:
    cbz x1, quic_varint_decode.err
    ldrb w8, [x0]
    mov w3, w8
    lsr w3, w3, #6    // prefix 0..3 -> 1, 2, 4, 8 bytes
    cbz w3, quic_varint_decode.d1
    cmp w3, #1
    b.eq quic_varint_decode.d2
    cmp w3, #2
    b.eq quic_varint_decode.d4
// 8-byte
    cmp x1, #8
    b.lo quic_varint_decode.err
    ldr x8, [x0]
    rev x8, x8
    mov x4, #0x3fffffffffffffff
    and x8, x8, x4
    str x8, [x2]
    mov w8, #8
    return
quic_varint_decode.d1:
    and w8, w8, #0x3f
    str x8, [x2]
    mov w8, #1
    return
quic_varint_decode.d2:
    cmp x1, #2
    b.lo quic_varint_decode.err
    ldrh w8, [x0]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    and w8, w8, #0x3fff
    str x8, [x2]
    mov w8, #2
    return
quic_varint_decode.d4:
    cmp x1, #4
    b.lo quic_varint_decode.err
    ldr w8, [x0]
    rev w8, w8
    and w8, w8, #0x3fffffff
    str x8, [x2]
    mov w8, #4
    return
quic_varint_decode.err:
    mov x8, #-1
    return

// ============================================================================
// SECTION 3: QUIC Key Derivation (RFC 9001 Section 5)
// ============================================================================

// Internal: quic_expand_keyset(rdi=secret32, rsi=key_out, rdx=iv12_out, rcx=hp_out, r8d=key_len)
quic_expand_keyset:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #16    // 7th arg slot at [rsp] (5 pushes + 8 + 16 = 64, 16B aligned)
    mov x19, x0    // secret32
    mov x21, x1    // key_out
    mov x22, x2    // iv12_out
    mov x23, x3    // hp_out
    mov w24, w4    // key_len (16 or 32)

// "quic key"
    str x24, [x28]
    mov x0, x19
    adrp x1, q_lbl_quic_key
    add x1, x1, :lo12:q_lbl_quic_key
    mov w2, #8
    adrp x3, q_zero32
    add x3, x3, :lo12:q_zero32
    mov w4, #0
    mov x5, x21
    call hkdf_expand_label

// "quic iv" (always 12)
    mov x14, #12
    str x14, [x28]
    mov x0, x19
    adrp x1, q_lbl_quic_iv
    add x1, x1, :lo12:q_lbl_quic_iv
    mov w2, #7
    adrp x3, q_zero32
    add x3, x3, :lo12:q_zero32
    mov w4, #0
    mov x5, x22
    call hkdf_expand_label

// "quic hp"
    str x24, [x28]
    mov x0, x19
    adrp x1, q_lbl_quic_hp
    add x1, x1, :lo12:q_lbl_quic_hp
    mov w2, #7
    adrp x3, q_zero32
    add x3, x3, :lo12:q_zero32
    mov w4, #0
    mov x5, x23
    call hkdf_expand_label

    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// quic_derive_initial_secrets(rdi=dcid, rsi=dcid_len, rdx=c_key16, rcx=c_iv12,
//                             r8=c_hp16, r9=s_key16, [rsp+8]=s_iv12, [rsp+16]=s_hp16) -> rax=0
quic_derive_initial_secrets:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #120    // [0..31] init_sec, [32..63] c_sec, [64..95] s_sec, [96..111] 7th arg/align
    mov x21, x2    // c_key16
    mov x22, x3    // c_iv12
    mov x23, x4    // c_hp16
    mov x24, x5    // s_key16

// initial_secret = HKDF-Extract(quic_v1_salt, dcid)
    mov x2, x0    // ikm = dcid
    mov x3, x1    // ikm_len = dcid_len
    adrp x0, quic_v1_salt
    add x0, x0, :lo12:quic_v1_salt
    mov w1, #20
    add x4, x28, #16    // init_sec at [rsp+16..47]
    call hkdf_extract

// client_initial_secret = HKDF-Expand-Label(init_sec, "client in", "", 32)
    mov x14, #32
    str x14, [x28]
    add x0, x28, #16
    adrp x1, q_lbl_client_in
    add x1, x1, :lo12:q_lbl_client_in
    mov w2, #9
    adrp x3, q_zero32
    add x3, x3, :lo12:q_zero32
    mov w4, #0
    add x5, x28, #48    // c_sec at [rsp+48..79]
    call hkdf_expand_label

// server_initial_secret = HKDF-Expand-Label(init_sec, "server in", "", 32)
    mov x14, #32
    str x14, [x28]
    add x0, x28, #16
    adrp x1, q_lbl_server_in
    add x1, x1, :lo12:q_lbl_server_in
    mov w2, #9
    adrp x3, q_zero32
    add x3, x3, :lo12:q_zero32
    mov w4, #0
    add x5, x28, #80    // s_sec at [rsp+80..111]
    call hkdf_expand_label

// Client keys (16B)
    add x0, x28, #48
    mov x1, x21
    mov x2, x22
    mov x3, x23
    mov w4, #16
    call quic_expand_keyset

// Server keys (16B)
    add x0, x28, #80
    mov x1, x24
    ldr x2, [x20, #16]    // s_iv12
    ldr x3, [x20, #24]    // s_hp16
    mov w4, #16
    call quic_expand_keyset

    mov w8, #0
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 4: Generic Out-of-Order Stream Reassembler (CRYPTO & STREAM 0)
// ============================================================================

// Internal: reasm_insert(rdi=rs, rsi=off, rdx=data, rcx=len, r8d=is_fin) -> rax (0 ok, -1 err)
reasm_insert:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [0]=is_fin

    mov x19, x0    // rs
    mov x21, x1    // off
    mov x22, x2    // data
    mov x23, x3    // len
    str w4, [x28]

    add x24, x21, x23    // end_off = off + len
    cbz w4, reasm_insert.chk_cap
    str x24, [x19, #32]    // mov [rbx + RS_FIN_OFF], r15

reasm_insert.chk_cap:
    cbz x23, reasm_insert.ok
// Ensure buffer has capacity >= end_off
    ldr x8, [x19, #8]    // mov rax, [rbx + RS_BUF_CAP]
    cmp x24, x8
    b.ls reasm_insert.do_copy
    // cmp dword [rbx + RS_GROWABLE], 0
    ldr w14, [x19, #44]    // fixed buffer overflow
    cbz w14, reasm_insert.err
    cmp x24, #4194304    // cmp r15, QUIC_S0_MAX_CAP
    b.hi reasm_insert.err
// Grow mmap buffer (double until >= end_off, capped at 4MB)
reasm_insert.grow_lp:
    lsl x8, x8, #1
    cmp x8, x24
    b.lo reasm_insert.grow_lp
    cmp x8, #4194304    // cmp rax, QUIC_S0_MAX_CAP
    b.ls reasm_insert.grow_alloc
    mov w8, #0x400000    // mov rax, QUIC_S0_MAX_CAP
reasm_insert.grow_alloc:
    str x8, [x28, #-8]!
    mov x0, x8
    call mem_alloc_pages
    ldr x3, [x28], #8    // new_cap
    cbz x8, reasm_insert.err
    stp x3, x8, [x28, #-16]!
    mov x0, x8
    ldr x1, [x19]    // mov rsi, [rbx + RS_BUF_PTR]
    ldr x2, [x19, #8]    // mov rdx, [rbx + RS_BUF_CAP]
    call mem_copy
    ldr x0, [x19]    // mov rdi, [rbx + RS_BUF_PTR]
    ldr x1, [x19, #8]    // mov rsi, [rbx + RS_BUF_CAP]
    call mem_free_pages
    ldp x3, x8, [x28], #16
    str x8, [x19]    // mov [rbx + RS_BUF_PTR], rax
    str x3, [x19, #8]    // mov [rbx + RS_BUF_CAP], rcx

reasm_insert.do_copy:
// Copy data into buf_ptr + off
    ldr x0, [x19]    // mov rdi, [rbx + RS_BUF_PTR]
    add x0, x0, x21
    mov x1, x22
    mov x2, x23
    call mem_copy

// Update contig_end or insert into out-of-order segment table
    ldr x8, [x19, #24]    // mov rax, [rbx + RS_CONTIG_END]
    cmp x21, x8
    b.hi reasm_insert.add_seg
    cmp x24, x8
    b.ls reasm_insert.ok    // completely already covered
    str x24, [x19, #24]    // mov [rbx + RS_CONTIG_END], r15

// Merge any queued segments now reachable from contig_end
reasm_insert.merge_pass:
    mov w4, #0    // changed = 0
    ldr w3, [x19, #40]    // mov ecx, [rbx + RS_SEG_CNT]
    mov w2, #0    // i = 0
reasm_insert.merge_lp:
    cmp w2, w3
    b.hs reasm_insert.merge_chk
    add x16, x19, x2, lsl #3    // mov eax, [rbx + RS_SEGS + rdx*8 + 0]  ; seg.start
    ldr w8, [x16, #48]
    ldr x15, [x19, #24]    // cmp rax, [rbx + RS_CONTIG_END]
    cmp x8, x15
    b.hi reasm_insert.merge_next
    add x16, x19, x2, lsl #3    // mov r9d, [rbx + RS_SEGS + rdx*8 + 4]  ; seg.end
    ldr w5, [x16, #52]
    ldr x15, [x19, #24]    // cmp r9, [rbx + RS_CONTIG_END]
    cmp x5, x15
    b.ls reasm_insert.merge_rm
    str x5, [x19, #24]    // mov [rbx + RS_CONTIG_END], r9
reasm_insert.merge_rm:
// Swap-remove segment edx with last segment (ecx - 1)
    sub w3, w3, #1
    str w3, [x19, #40]    // mov [rbx + RS_SEG_CNT], ecx
    add x16, x19, x3, lsl #3    // mov r10, [rbx + RS_SEGS + rcx*8]
    ldr x9, [x16, #48]
    add x16, x19, x2, lsl #3    // mov [rbx + RS_SEGS + rdx*8], r10
    str x9, [x16, #48]
    mov w4, #1
    b reasm_insert.merge_lp    // recheck same index
reasm_insert.merge_next:
    add w2, w2, #1
    b reasm_insert.merge_lp
reasm_insert.merge_chk:
    cbnz w4, reasm_insert.merge_pass
    b reasm_insert.ok

reasm_insert.add_seg:
// Try coalescing with existing segment
    ldr w3, [x19, #40]    // mov ecx, [rbx + RS_SEG_CNT]
    mov w2, #0
reasm_insert.seg_scan:
    cmp w2, w3
    b.hs reasm_insert.seg_push
    add x16, x19, x2, lsl #3    // mov eax, [rbx + RS_SEGS + rdx*8 + 0]  ; s
    ldr w8, [x16, #48]
    add x16, x19, x2, lsl #3    // mov r9d, [rbx + RS_SEGS + rdx*8 + 4]  ; e
    ldr w5, [x16, #52]
    cmp x24, x8
    b.lo reasm_insert.seg_next
    cmp x21, x5
    b.hi reasm_insert.seg_next
// Overlap/adjacent: expand [s, e]
    cmp x21, x8
    b.hs reasm_insert.s_ok
    add x16, x19, x2, lsl #3    // mov [rbx + RS_SEGS + rdx*8 + 0], r12d
    str w21, [x16, #48]
reasm_insert.s_ok:
    cmp x24, x5
    b.ls reasm_insert.ok
    add x16, x19, x2, lsl #3    // mov [rbx + RS_SEGS + rdx*8 + 4], r15d
    str w24, [x16, #52]
    b reasm_insert.ok
reasm_insert.seg_next:
    add w2, w2, #1
    b reasm_insert.seg_scan
reasm_insert.seg_push:
    cmp w3, #30    // cmp ecx, RS_MAX_SEGS
    b.hs reasm_insert.ok    // table full -> peer will retransmit
    add x16, x19, x3, lsl #3    // mov [rbx + RS_SEGS + rcx*8 + 0], r12d
    str w21, [x16, #48]
    add x16, x19, x3, lsl #3    // mov [rbx + RS_SEGS + rcx*8 + 4], r15d
    str w24, [x16, #52]
    add w3, w3, #1
    str w3, [x19, #40]    // mov [rbx + RS_SEG_CNT], ecx

reasm_insert.ok:
    mov w8, #0
    b reasm_insert.ret
reasm_insert.err:
    mov x8, #-1
reasm_insert.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 5: QUIC Packet Protection, Header Protection & Frame Builders
// ============================================================================

// Internal: quic_pn_space_ptr(rdi=qconn, esi=space 0..2) -> rax = PnSpace*
quic_pn_space_ptr:
    lsl w8, w1, #5    // imul eax, esi, PN_SIZE
    add x8, x0, x8    // lea rax, [rdi + QC_PN_INIT + rax]
    add x8, x8, #1088
    return

// Internal: quic_decode_pn(rdi=largest_pn_i64, rsi=trunc_pn, edx=pn_nbits) -> rax=full_pn
quic_decode_pn:
    cmp x0, #0
    b.mi quic_decode_pn.first
    add x4, x0, #1    // expected_pn = largest_pn + 1
    mov w3, w2
    mov w5, #1
    lsl x5, x5, x3    // pn_win = 1 << pn_nbits
    mov x9, x5
    lsr x9, x9, #1    // pn_hwin = pn_win >> 1
    sub x10, x5, #1    // pn_mask
    mvn x10, x10
    and x10, x10, x4
    orr x10, x10, x1    // candidate = (expected & ~mask) | trunc
    mov x8, x4
    sub x8, x8, x9    // expected - pn_hwin
    cmp x10, x8
    b.gt quic_decode_pn.chk_hi
    add x10, x10, x5
    mov x8, x10
    return
quic_decode_pn.chk_hi:
    add x8, x4, x9    // expected + pn_hwin
    cmp x10, x8
    b.le quic_decode_pn.done
    cmp x10, x5
    b.lo quic_decode_pn.done
    sub x10, x10, x5
quic_decode_pn.done:
    mov x8, x10
    return
quic_decode_pn.first:
    mov x8, x1
    return

// Internal: quic_record_rx_pn(rdi=pn_space, rsi=full_pn)
// Updates rx_largest_pn and 64-packet rx_pn_mask.
quic_record_rx_pn:
    ldr x8, [x0, #8]    // mov rax, [rdi + PN_RX_LARGEST]
    cmp x8, #0
    b.mi quic_record_rx_pn.first
    cmp x1, x8
    b.gt quic_record_rx_pn.newer
// Older or equal PN: delta = largest - full_pn
    mov x3, x8
    sub x3, x3, x1
    cmp x3, #64
    b.hs quic_record_rx_pn.done
    mov w2, #1
    lsl x2, x2, x3
    ldr x14, [x0, #16]    // or  [rdi + PN_RX_MASK], rdx
    orr x14, x14, x2
    str x14, [x0, #16]
    return
quic_record_rx_pn.newer:
    mov x3, x1
    sub x3, x3, x8
    cmp x3, #64
    b.hs quic_record_rx_pn.reset_mask
    ldr x14, [x0, #16]    // shl qword [rdi + PN_RX_MASK], cl
    lsl x14, x14, x3
    str x14, [x0, #16]
    ldr x14, [x0, #16]    // or  qword [rdi + PN_RX_MASK], 1
    orr x14, x14, #0x1
    str x14, [x0, #16]
    str x1, [x0, #8]    // mov [rdi + PN_RX_LARGEST], rsi
    return
quic_record_rx_pn.reset_mask:
    mov x14, #1    // mov qword [rdi + PN_RX_MASK], 1
    str x14, [x0, #16]
    str x1, [x0, #8]    // mov [rdi + PN_RX_LARGEST], rsi
    return
quic_record_rx_pn.first:
    str x1, [x0, #8]    // mov [rdi + PN_RX_LARGEST], rsi
    mov x14, #1    // mov qword [rdi + PN_RX_MASK], 1
    str x14, [x0, #16]
quic_record_rx_pn.done:
    return

// Internal: quic_build_nonce(rdi=iv12, rsi=pn64, rdx=out12)
quic_build_nonce:
    ldr w8, [x0]
    str w8, [x2]
    ldr x8, [x0, #4]
    rev x1, x1
    eor x8, x8, x1
    str x8, [x2, #4]
    return

// Internal: quic_hp_mask(rdi=hp_key, rsi=sample16, rdx=mask16_out, ecx=use_chacha)
quic_hp_mask:
    cbnz w3, quic_hp_mask.chacha
    b aes128_ecb_block
quic_hp_mask.chacha:
// RFC 9001 5.4.4: counter = le32(sample[0..3]), nonce = sample[4..15], 64B out
    sub x28, x28, #72    // [0..63] blk64, [64] mask16_out
    str x2, [x28, #64]
    ldr w8, [x1]    // counter_u32
    add x2, x1, #4    // nonce12
    mov w1, w8
    mov x3, x28
    call chacha20_block
    ldr x2, [x28, #64]
    ldr x8, [x28]
    str x8, [x2]
    ldr x8, [x28, #8]
    str x8, [x2, #8]
    add x28, x28, #72
    return

// Internal: quic_write_ack_frame(rdi=dst, rsi=pn_space) -> rax = bytes written
// Encodes RFC 9000 ACK frame (type 0x02) from rx_largest_pn and rx_pn_mask.
quic_write_ack_frame:
    ldr x14, [x1, #8]    // cmp qword [rsi + PN_RX_LARGEST], 0
    cmp x14, #0
    b.lt quic_write_ack_frame.none
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #80    // [0..63] pairs (up to 4 * (gap, rlen))

    mov x21, x0    // dst start
    mov x22, x0    // cursor
    mov x19, x1    // pn_space

    mov w14, #2    // ACK frame
    strb w14, [x22]
    add x22, x22, #1

// Largest Acknowledged
    mov x0, x22
    ldr x1, [x19, #8]    // mov rsi, [rbx + PN_RX_LARGEST]
    call quic_varint_encode
    add x22, x22, x8

// ACK Delay = 0
    strb wzr, [x22]
    add x22, x22, #1

// Scan rx_pn_mask (bit 0 = largest, bit k = largest - k)
    ldr x23, [x19, #16]    // mov r14, [rbx + PN_RX_MASK]
// Count leading 1s from bit 0 -> first_range = count - 1
    mov w24, #0    // bit index
quic_write_ack_frame.first_ones:
    lsr x15, x23, x24
    and w15, w15, #1
    negs wzr, w15
    b.hs quic_write_ack_frame.first_done
    add w24, w24, #1
    cmp w24, #64
    b.lo quic_write_ack_frame.first_ones
quic_write_ack_frame.first_done:
    sub w4, w24, #1    // first_ack_range
    cbnz w24, quic_write_ack_frame.scan_gaps
    mov w4, #0

quic_write_ack_frame.scan_gaps:
// Collect up to 4 additional (gap, range_len) pairs
    mov w5, #0    // extra_cnt = 0
quic_write_ack_frame.gap_lp:
    cmp w24, #64
    b.hs quic_write_ack_frame.emit_ranges
    cmp w5, #4
    b.hs quic_write_ack_frame.emit_ranges
// Count consecutive 0s (gap)
    mov w9, #0
quic_write_ack_frame.z_lp:
    cmp w24, #64
    b.hs quic_write_ack_frame.emit_ranges
    lsr x15, x23, x24
    and w15, w15, #1
    negs wzr, w15
    b.lo quic_write_ack_frame.got_gap
    add w9, w9, #1
    add w24, w24, #1
    b quic_write_ack_frame.z_lp
quic_write_ack_frame.got_gap:
// Count consecutive 1s (range)
    mov w10, #0
quic_write_ack_frame.o_lp:
    cmp w24, #64
    b.hs quic_write_ack_frame.store_pair
    lsr x15, x23, x24
    and w15, w15, #1
    negs wzr, w15
    b.hs quic_write_ack_frame.store_pair
    add w10, w10, #1
    add w24, w24, #1
    b quic_write_ack_frame.o_lp
quic_write_ack_frame.store_pair:
// RFC 9000: Gap = zeros - 1, AckRangeLen = ones - 1
    sub w9, w9, #1
    sub w10, w10, #1
    add x16, x28, x5, lsl #3
    str w9, [x16]
    add x16, x28, x5, lsl #3
    str w10, [x16, #4]
    add w5, w5, #1
    b quic_write_ack_frame.gap_lp

quic_write_ack_frame.emit_ranges:
// ACK Range Count
    strb w5, [x22]
    add x22, x22, #1
// First ACK Range
    strb w4, [x22]
    add x22, x22, #1
// Extra (gap, rlen) pairs (all < 64 -> 1-byte varints)
    mov w3, #0
quic_write_ack_frame.pair_lp:
    cmp w3, w5
    b.hs quic_write_ack_frame.done
    add x16, x28, x3, lsl #3
    ldrb w14, [x16]
    bfi x8, x14, #0, #8
    strb w8, [x22]
    add x16, x28, x3, lsl #3
    ldrb w14, [x16, #4]
    bfi x8, x14, #0, #8
    strb w8, [x22, #1]
    add x22, x22, #2
    add w3, w3, #1
    b quic_write_ack_frame.pair_lp

quic_write_ack_frame.done:
    str wzr, [x19, #24]    // mov dword [rbx + PN_ACK_NEEDED], 0
    mov x8, x22
    sub x8, x8, x21
    add x28, x28, #80
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
quic_write_ack_frame.none:
    mov w8, #0
    return

// Internal: quic_send_packet(rdi=qconn, esi=space 0..2, rdx=payload, rcx=payload_len, r8d=min_pkt_size)
// Builds, encrypts, header-protects, and transmits ONE QUIC packet over UDP.
// Uses 2-byte Packet Number (always >= 4 bytes before tag via PADDING if needed).
// Returns 0 on success, -1 on error.
quic_send_packet:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104
// [rsp+0..15]  : 7th/8th args for AEAD
// [rsp+16..27] : nonce12
// [rsp+32..47] : hp_mask16
// [rsp+48]     : keyset ptr
// [rsp+56]     : pn_space ptr
// [rsp+64]     : pn64
// [rsp+72]     : pn_offset
// [rsp+80]     : use_chacha (dword)
// [rsp+84]     : space (dword)
// [rsp+88]     : min_pkt_size (dword)
// [rsp+96]     : payload_len (with padding)

    mov x19, x0    // qconn
    str w1, [x28, #84]    // space
    mov x21, x2    // payload
    mov x22, x3    // payload_len
    str w4, [x28, #88]    // min_pkt_size

// Select client KeySet and cipher
    mov w8, #0
    cbz w1, quic_send_packet.ks_init
    cmp w1, #1
    b.eq quic_send_packet.ks_hs
    add x5, x19, #928    // lea r9, [rbx + QC_C_APP]
    ldr w8, [x19, #8]    // mov eax, [rbx + QC_CIPHER]
    b quic_send_packet.ks_ok
quic_send_packet.ks_init:
    add x5, x19, #608    // lea r9, [rbx + QC_C_INIT]
    b quic_send_packet.ks_ok
quic_send_packet.ks_hs:
    add x5, x19, #768    // lea r9, [rbx + QC_C_HS]
    ldr w8, [x19, #8]    // mov eax, [rbx + QC_CIPHER]
quic_send_packet.ks_ok:
    // cmp dword [r9 + KS_VALID], 0
    ldr w14, [x5, #76]
    cbz w14, quic_send_packet.err
    str x5, [x28, #48]
    str w8, [x28, #80]

// Select PN space and allocate next PN
    mov x0, x19
    call quic_pn_space_ptr
    str x8, [x28, #56]
    ldr x9, [x8]    // mov r10, [rax + PN_TX_NEXT]
    str x9, [x28, #64]
    ldr x14, [x8]    // inc qword [rax + PN_TX_NEXT]
    add x14, x14, #1
    str x14, [x8]

// Build unprotected header in QC_TX_PKT_BUF
    add x23, x19, #45056    // lea r14, [rbx + QC_TX_PKT_BUF]
    mov x24, x23    // write cursor

    ldr w1, [x28, #84]
    cmp w1, #2
    b.eq quic_send_packet.short_hdr

// Long Header: Initial (0xC1) or Handshake (0xE1), 2-byte PN
    mov w14, #193
    bfi x8, x14, #0, #8
    cbz w1, quic_send_packet.lh_b0
    mov w14, #225
    bfi x8, x14, #0, #8
quic_send_packet.lh_b0:
    strb w8, [x24]
    add x24, x24, #1
// Version = 0x00000001 (BE)
    mov w14, #0x1000000
    str w14, [x24]
    add x24, x24, #4

// DCID len + DCID
    ldr w3, [x19, #40]    // mov ecx, [rbx + QC_DCID_LEN]
    strb w3, [x24]
    add x24, x24, #1
    mov x0, x24
    add x1, x19, #48    // lea rsi, [rbx + QC_DCID]
    mov w2, w3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x24, x24, x3

// SCID len + SCID
    ldr w3, [x19, #44]    // mov ecx, [rbx + QC_SCID_LEN]
    strb w3, [x24]
    add x24, x24, #1
    mov x0, x24
    add x1, x19, #68    // lea rsi, [rbx + QC_SCID]
    mov w2, w3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x24, x24, x3

// If Initial (space==0): Token len + Token
    ldr w14, [x28, #84]
    cbnz w14, quic_send_packet.lh_len
    ldr w3, [x19, #88]    // mov ecx, [rbx + QC_RETRY_TOK_LEN]
    mov x0, x24
    mov w1, w3
    str x3, [x28, #-8]!
    call quic_varint_encode
    ldr x3, [x28], #8
    add x24, x24, x8
    cbz w3, quic_send_packet.lh_len
    mov x0, x24
    add x1, x19, #96    // lea rsi, [rbx + QC_RETRY_TOK]
    mov w2, w3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x24, x24, x3

quic_send_packet.lh_len:
// Compute padded payload length so:
//   1) 2 + padded_len >= 4  (for 16B HP sample at pn_off + 4)
//   2) total packet >= min_pkt_size (e.g. 1200 for client Initial!)
// Reserve 2 bytes for Length varint (holds up to 16383 -> covers all UDP packets <= 4096)
    mov x8, x22
    cmp x8, #2
    b.hs quic_send_packet.pad_chk_min
    mov w8, #2
quic_send_packet.pad_chk_min:
    ldr w3, [x28, #88]
    cbz w3, quic_send_packet.write_len_vi
// header_so_far + 2(len_vi) + 2(pn) + padded_len + 16(tag) >= min_pkt_size
    mov x2, x24
    sub x2, x2, x23
    add x2, x2, #20    // 2 + 2 + 16
    cmp w3, w2
    b.ls quic_send_packet.write_len_vi
    sub w3, w3, w2
    cmp x8, x3
    b.hs quic_send_packet.write_len_vi
    mov x8, x3

quic_send_packet.write_len_vi:
    str x8, [x28, #96]    // padded_payload_len
// Encode Length = 2 (pn) + padded_len + 16 (tag) as 2-byte varint (0x4000 | val)
    add w3, w8, #18
    orr w3, w3, #0x4000
    rev16 w14, w3
    bfi x3, x14, #0, #16
    strh w3, [x24]
    add x24, x24, #2
    b quic_send_packet.write_pn

quic_send_packet.short_hdr:
// 1-RTT Short Header: 0x41 (fixed=1, pn_len=2) + DCID
    mov w14, #65
    strb w14, [x24]
    add x24, x24, #1
    ldr w3, [x19, #40]    // mov ecx, [rbx + QC_DCID_LEN]
    mov x0, x24
    add x1, x19, #48    // lea rsi, [rbx + QC_DCID]
    mov w2, w3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x24, x24, x3

    mov x8, x22
    cmp x8, #2
    b.hs quic_send_packet.sh_len_ok
    mov w8, #2
quic_send_packet.sh_len_ok:
    str x8, [x28, #96]

quic_send_packet.write_pn:
// Record pn_offset
    mov x8, x24
    sub x8, x8, x23
    str x8, [x28, #72]

// Write 2-byte big-endian PN
    ldr x8, [x28, #64]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x24]
    add x24, x24, #2    // r15 = start of ciphertext area; aad_len = r15 - r14

// Copy payload into QC_SCRATCH_BUF and zero-pad to padded_payload_len (PADDING frame = 0x00)
    add x0, x19, #57344    // lea rdi, [rbx + QC_SCRATCH_BUF]
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr x3, [x28, #96]
    subs x3, x3, x22
    b.eq quic_send_packet.do_aead
    add x0, x19, #57344    // lea rdi, [rbx + QC_SCRATCH_BUF]
    add x0, x0, x22
    mov x1, x3
    call mem_zero

quic_send_packet.do_aead:
// Build 12-byte AEAD nonce
    ldr x5, [x28, #48]    // KeySet*
    add x0, x5, #32    // lea rdi, [r9 + KS_IV]
    ldr x1, [x28, #64]
    add x2, x28, #16    // nonce12
    call quic_build_nonce

// AEAD encrypt scratch -> r15, tag -> r15 + padded_len
    ldr x5, [x28, #48]    // KeySet*
    mov x2, x23    // aad = unprotected header
    mov x3, x24
    sub x3, x3, x23    // aad_len
    ldr x9, [x28, #96]    // pt_len
    str x24, [x28]    // 7th arg = ct_out
    add x8, x24, x9
    str x8, [x28, #8]    // 8th arg = tag16_out

    mov x0, x5    // lea rdi, [r9 + KS_KEY]
    add x1, x28, #16    // nonce12
    add x4, x19, #57344    // lea r8,  [rbx + QC_SCRATCH_BUF]
    mov x5, x9    // pt_len
    ldr w14, [x28, #80]
    cbnz w14, quic_send_packet.enc_chacha
    call aes128_gcm_encrypt
    b quic_send_packet.apply_hp
quic_send_packet.enc_chacha:
    call aead_chacha20_poly1305_encrypt

quic_send_packet.apply_hp:
// Header protection sample is at r14 + pn_offset + 4
    ldr x8, [x28, #72]
    add x1, x23, x8
    add x1, x1, #4
    ldr x5, [x28, #48]
    add x0, x5, #44    // lea rdi, [r9 + KS_HP]
    add x2, x28, #32    // hp_mask16
    ldr w3, [x28, #80]
    call quic_hp_mask

// Mask byte 0 (0x0F for Long Header, 0x1F for Short Header)
    ldrb w8, [x28, #32]
    mov w14, #15
    bfi x3, x14, #0, #8
    ldr w14, [x28, #84]
    cmp w14, #2
    b.ne quic_send_packet.m_b0
    mov w14, #31
    bfi x3, x14, #0, #8
quic_send_packet.m_b0:
    and w14, w8, w3
    bfi x8, x14, #0, #8
    ldrb w14, [x23]
    eor w14, w14, w8
    strb w14, [x23]

// Mask 2-byte PN
    ldr x3, [x28, #72]
    ldrb w14, [x28, #33]
    bfi x8, x14, #0, #8
    ldrb w14, [x23, x3]
    eor w14, w14, w8
    strb w14, [x23, x3]
    ldrb w14, [x28, #34]
    bfi x8, x14, #0, #8
    add x16, x23, x3
    ldrb w14, [x16, #1]
    eor w14, w14, w8
    strb w14, [x16, #1]

// Send UDP datagram: total_len = (r15 - r14) + padded_len + 16
    mov x2, x24
    sub x2, x2, x23
    ldr x15, [x28, #96]
    add x2, x2, x15
    add x2, x2, #16
    ldr w0, [x19]    // mov edi, [rbx + QC_FD]
    mov x1, x23
    mov w3, #0    // flags = 0
    mov w4, #0    // dest_addr = NULL (connected UDP)
    mov w5, #0
    call sys_sendto
    cmp x8, #0
    b.mi quic_send_packet.err

    call sys_now_us
    str x8, [x19, #2656]    // mov [rbx + QC_LAST_TX_US], rax
    mov w8, #0
    b quic_send_packet.ret
quic_send_packet.err:
    mov x8, #-1
quic_send_packet.ret:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: quic_flush_acks(rdi=qconn)
// Sends pending ACKs for Initial/Handshake/1-RTT spaces and pending PATH_RESPONSE / MAX_DATA.
quic_flush_acks:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #128    // small frame assembly buf [0..111]
    mov x19, x0

// Check spaces 0, 1, 2
    mov w21, #0
quic_flush_acks.sp_lp:
    cmp w21, #3
    b.hs quic_flush_acks.done
    mov x0, x19
    mov w1, w21
    call quic_pn_space_ptr
    mov x22, x8

// Check if key valid for this space
    mov w13, #160    // imul ecx, r12d, (KS_SIZE * 2)
    mul w3, w21, w13
    // cmp dword [rbx + QC_C_INIT + rcx + KS_VALID], 0
    add x16, x19, x3
    ldr w14, [x16, #684]
    cbz w14, quic_flush_acks.sp_next

    mov w2, #0    // buf_len = 0
    // cmp dword [r13 + PN_ACK_NEEDED], 0
    ldr w14, [x22, #24]
    cbz w14, quic_flush_acks.chk_extra
    mov x0, x28
    mov x1, x22
    call quic_write_ack_frame
    mov x2, x8

quic_flush_acks.chk_extra:
// For 1-RTT space (2), also piggyback PATH_RESPONSE or flow control updates
    cmp w21, #2
    b.ne quic_flush_acks.maybe_send

    // cmp dword [rbx + QC_PATH_CHAL_PEND], 0
    ldr w14, [x19, #1584]
    cbz w14, quic_flush_acks.chk_fc
    mov w14, #27    // PATH_RESPONSE
    strb w14, [x28, x2]
    ldr x8, [x19, #1592]    // mov rax, [rbx + QC_PATH_CHAL_DATA]
    add x16, x28, x2
    str x8, [x16, #1]
    add x2, x2, #9
    str wzr, [x19, #1584]    // mov dword [rbx + QC_PATH_CHAL_PEND], 0

quic_flush_acks.chk_fc:
// If we received >= 512 KB since last MAX_DATA window, grant +2 MB
    ldr x8, [x19, #1568]    // mov rax, [rbx + QC_RX_STREAM_BYTES]
    add x8, x8, #524288
    ldr x15, [x19, #1576]    // cmp rax, [rbx + QC_MAX_DATA_SENT]
    cmp x8, x15
    b.lo quic_flush_acks.maybe_send
    ldr x14, [x19, #1576]    // add qword [rbx + QC_MAX_DATA_SENT], (2 * 1024 * 1024)
    add x14, x14, #2097152
    str x14, [x19, #1576]
// MAX_DATA (0x10) + varint(new_max)
    mov w14, #16
    strb w14, [x28, x2]
    add x2, x2, #1
    str x2, [x28, #-8]!
    add x0, x28, x2
    add x0, x0, #8
    ldr x1, [x19, #1576]    // mov rsi, [rbx + QC_MAX_DATA_SENT]
    call quic_varint_encode
    ldr x2, [x28], #8
    add x2, x2, x8
// MAX_STREAM_DATA (0x11) + stream 0 (0x00) + varint(new_max)
    mov w14, #17
    strb w14, [x28, x2]
    add x16, x28, x2
    strb wzr, [x16, #1]
    add x2, x2, #2
    str x2, [x28, #-8]!
    add x0, x28, x2
    add x0, x0, #8
    ldr x1, [x19, #1576]    // mov rsi, [rbx + QC_MAX_DATA_SENT]
    call quic_varint_encode
    ldr x2, [x28], #8
    add x2, x2, x8

quic_flush_acks.maybe_send:
    cbz x2, quic_flush_acks.sp_next
    mov x0, x19
    mov w1, w21
    mov x3, x2
    mov x2, x28
    mov w4, #0
    call quic_send_packet

quic_flush_acks.sp_next:
    add w21, w21, #1
    b quic_flush_acks.sp_lp

quic_flush_acks.done:
    add x28, x28, #128
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// SECTION 6: TLS 1.3 Handshake State Machine Inside QUIC
// ============================================================================

// Internal: q_sha256_snapshot(rdi=ctx, rsi=out32)
q_sha256_snapshot:
    str x19, [x28, #-8]!
    sub x28, x28, #112    // sub rsp, SHA256_CTX_SIZE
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

// Internal: quic_process_server_hello(rdi=qconn) -> rax (0 ok/need-more, -1 err)
// Checks Initial CRYPTO reassembler for a complete ServerHello message,
// derives Handshake keys immediately so coalesced Handshake packets decrypt!
quic_process_server_hello:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #312
// [0..15]    : 7th arg slot
// [16..47]   : server_pub[32]
// [48..111]  : shared_secret[64]
// [112..143] : tmp1[32]
// [144..175] : tmp2[32]
// [176..207] : th1[32]
// [208]      : mlkem_ct_ptr (qword)
// [216]      : shared_secret_len (dword)

    mov x19, x0
    ldr w14, [x19, #1648]    // test dword [rbx + QC_HS_FLAGS], QHS_SH
    tst w14, #0x1
    b.ne quic_process_server_hello.ok

    ldr x21, [x19, #1696]    // mov r12, [rbx + QC_REASM_INIT + RS_BUF_PTR]
    ldr x22, [x19, #1720]    // mov r13, [rbx + QC_REASM_INIT + RS_CONTIG_END]
    cmp x22, #4
    b.lo quic_process_server_hello.ok    // need more bytes

    ldrb w14, [x21]    // ServerHello
    cmp w14, #2
    b.ne quic_process_server_hello.err
    ldrb w8, [x21, #1]
    lsl w8, w8, #16
    ldrb w3, [x21, #2]
    lsl w3, w3, #8
    orr w8, w8, w3
    ldrb w3, [x21, #3]
    orr w8, w8, w3
    add x23, x8, #4    // sh_total_len
    cmp x22, x23
    b.lo quic_process_server_hello.ok    // incomplete ServerHello

// Hash ServerHello into transcript
    add x0, x19, #1376    // lea rdi, [rbx + QC_TRANSCRIPT]
    mov x1, x21
    mov x2, x23
    call sha256_update

// Validate ServerHello & check not HelloRetryRequest
    cmp x23, #44
    b.lo quic_process_server_hello.err
    mov w3, #0
    mov w8, #0
    adrp x2, q_hrr_random
    add x2, x2, :lo12:q_hrr_random
quic_process_server_hello.chk_hrr:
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
    b.lo quic_process_server_hello.chk_hrr
    and w14, w8, #0xff    // HRR unsupported
    cbz w14, quic_process_server_hello.err

    ldrb w8, [x21, #38]    // sid_len
    add x3, x8, #39
    add x2, x3, #5
    cmp x2, x23
    b.hi quic_process_server_hello.err

// Cipher suite: 0x1301 (AES-128-GCM) or 0x1303 (ChaCha20-Poly1305)
    ldrb w14, [x21, x3]
    cmp w14, #19
    b.ne quic_process_server_hello.err
    add x16, x21, x3
    ldrb w8, [x16, #1]
    and w14, w8, #0xff
    cmp w14, #1
    b.eq quic_process_server_hello.c_aes
    and w14, w8, #0xff
    cmp w14, #3
    b.ne quic_process_server_hello.err
    mov w14, #1    // mov dword [rbx + QC_CIPHER], 1
    str w14, [x19, #8]
    b quic_process_server_hello.c_ok
quic_process_server_hello.c_aes:
    str wzr, [x19, #8]    // mov dword [rbx + QC_CIPHER], 0
quic_process_server_hello.c_ok:
    add x16, x21, x3
    ldrb w14, [x16, #2]
    cbnz w14, quic_process_server_hello.err

    add x16, x21, x3
    ldrb w8, [x16, #3]
    lsl w8, w8, #8
    add x16, x21, x3
    ldrb w2, [x16, #4]
    orr w8, w8, w2
    add x3, x3, #5
    add x4, x3, x8    // ext_end
    cmp x4, x23
    b.hi quic_process_server_hello.err

    mov w5, #0    // bit0=key_share, bit1=tls13
quic_process_server_hello.ext_lp:
    add x8, x3, #4
    cmp x8, x4
    b.hi quic_process_server_hello.ext_done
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
    b.hi quic_process_server_hello.err

    cmp w2, #51    // key_share
    b.ne quic_process_server_hello.chk_sv
    cmp w9, #1124
    b.eq quic_process_server_hello.ks_pq
    cmp w9, #36
    b.ne quic_process_server_hello.err
    ldrh w14, [x21, x3]    // x25519 (BE 0x001d)
    mov w13, #7424
    cmp w14, w13
    b.ne quic_process_server_hello.err
    add x16, x21, x3    // len 32 (BE 0x0020)
    ldrh w14, [x16, #2]
    cmp w14, #8192
    b.ne quic_process_server_hello.err
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    add x0, x28, #48    // server_pub
    add x1, x21, x3
    add x1, x1, #4
    mov w2, #32
    call mem_copy
    ldp x9, x5, [x28], #16
    ldp x4, x3, [x28], #16
    str wzr, [x19, #2668]    // mov dword [rbx + QC_USED_PQ], 0
    mov w14, #32
    str w14, [x28, #216]
    orr w5, w5, #0x1
    b quic_process_server_hello.ext_next
quic_process_server_hello.ks_pq:
    ldrh w14, [x21, x3]    // X25519MLKEM768 (BE 0x11ec)
    mov w13, #60433
    cmp w14, w13
    b.ne quic_process_server_hello.err
    add x16, x21, x3    // len 1120 (BE 0x0460)
    ldrh w14, [x16, #2]
    mov w13, #24580
    cmp w14, w13
    b.ne quic_process_server_hello.err
    add x8, x21, x3
    add x8, x8, #4
    str x8, [x28, #208]    // mlkem768_ct_ptr
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    add x0, x28, #48    // server_pub
    add x1, x21, x3
    add x1, x1, #1092
    mov w2, #32
    call mem_copy
    ldp x9, x5, [x28], #16
    ldp x4, x3, [x28], #16
    mov w14, #1    // mov dword [rbx + QC_USED_PQ], 1
    str w14, [x19, #2668]
    mov w14, #64
    str w14, [x28, #216]
    orr w5, w5, #0x1
    b quic_process_server_hello.ext_next
quic_process_server_hello.chk_sv:
    cmp w2, #43
    b.ne quic_process_server_hello.ext_next
    cmp w9, #2
    b.ne quic_process_server_hello.err
    ldrh w14, [x21, x3]    // TLS 1.3 (BE 0x0304)
    cmp w14, #1027
    b.ne quic_process_server_hello.err
    orr w5, w5, #0x2
quic_process_server_hello.ext_next:
    add x3, x3, x9
    b quic_process_server_hello.ext_lp

quic_process_server_hello.ext_done:
    cmp w5, #3
    b.ne quic_process_server_hello.err

// Compute shared secret: X25519MLKEM768 (64B) or X25519 (32B)
    // cmp dword [rbx + QC_USED_PQ], 0
    ldr w14, [x19, #2668]
    cbz w14, quic_process_server_hello.ss_x25519_only
    add x0, x19, #65536    // lea rdi, [rbx + QC_MLKEM_DK]
    ldr x1, [x28, #208]    // mlkem768_ct (1088B)
    add x2, x28, #48    // shared_secret[0..31]
    call mlkem768_decaps

    add x0, x28, #80    // shared_secret[32..63]
    add x1, x19, #1184    // lea rsi, [rbx + QC_CLIENT_PRIV]
    add x2, x28, #16    // server_pub
    call x25519_scalarmult
    ldr x8, [x28, #80]
    ldr x15, [x28, #88]
    orr x8, x8, x15
    ldr x15, [x28, #96]
    orr x8, x8, x15
    ldr x15, [x28, #104]
    orr x8, x8, x15
    cmp x8, #0
    b.eq quic_process_server_hello.err
    b quic_process_server_hello.ss_ok

quic_process_server_hello.ss_x25519_only:
    add x0, x28, #48    // shared_secret[0..31]
    add x1, x19, #1184    // lea rsi, [rbx + QC_CLIENT_PRIV]
    add x2, x28, #16    // server_pub
    call x25519_scalarmult
    ldr x8, [x28, #48]
    ldr x15, [x28, #56]
    orr x8, x8, x15
    ldr x15, [x28, #64]
    orr x8, x8, x15
    ldr x15, [x28, #72]
    orr x8, x8, x15
    cmp x8, #0
    b.eq quic_process_server_hello.err

quic_process_server_hello.ss_ok:
// TLS 1.3 Handshake Key Schedule
    adrp x0, q_zero32
    add x0, x0, :lo12:q_zero32
    mov w1, #32
    adrp x2, q_zero32
    add x2, x2, :lo12:q_zero32
    mov w3, #32
    add x4, x28, #112    // early_secret
    call hkdf_extract

    mov x14, #32
    str x14, [x28]
    add x0, x28, #112
    adrp x1, q_lbl_derived
    add x1, x1, :lo12:q_lbl_derived
    mov w2, #7
    adrp x3, q_sha256_empty
    add x3, x3, :lo12:q_sha256_empty
    mov w4, #32
    add x5, x28, #144    // derived1
    call hkdf_expand_label

    add x0, x28, #144
    mov w1, #32
    add x2, x28, #48    // shared_secret (32B or 64B)
    ldr w3, [x28, #216]
    add x4, x19, #1248    // lea r8,  [rbx + QC_HS_SECRET]
    call hkdf_extract

    add x0, x19, #1376    // lea rdi, [rbx + QC_TRANSCRIPT]
    add x1, x28, #176    // th1
    call q_sha256_snapshot

    mov x14, #32
    str x14, [x28]
    add x0, x19, #1248    // lea rdi, [rbx + QC_HS_SECRET]
    adrp x1, q_lbl_c_hs
    add x1, x1, :lo12:q_lbl_c_hs
    mov w2, #12
    add x3, x28, #176
    mov w4, #32
    add x5, x19, #1280    // lea r9,  [rbx + QC_C_HS_SECRET]
    call hkdf_expand_label

    mov x14, #32
    str x14, [x28]
    add x0, x19, #1248    // lea rdi, [rbx + QC_HS_SECRET]
    adrp x1, q_lbl_s_hs
    add x1, x1, :lo12:q_lbl_s_hs
    mov w2, #12
    add x3, x28, #176
    mov w4, #32
    add x5, x19, #1312    // lea r9,  [rbx + QC_S_HS_SECRET]
    call hkdf_expand_label

// Derive QUIC Handshake keys (16B if AES, 32B if ChaCha20)
    mov w24, #16
    // cmp dword [rbx + QC_CIPHER], 0
    ldr w14, [x19, #8]
    cbz w14, quic_process_server_hello.hs_klen
    mov w24, #32
quic_process_server_hello.hs_klen:
    add x0, x19, #1280    // lea rdi, [rbx + QC_C_HS_SECRET]
    add x1, x19, #768    // lea rsi, [rbx + QC_C_HS + KS_KEY]
    add x2, x19, #800    // lea rdx, [rbx + QC_C_HS + KS_IV]
    add x3, x19, #812    // lea rcx, [rbx + QC_C_HS + KS_HP]
    mov w4, w24
    call quic_expand_keyset
    mov w14, #1    // mov dword [rbx + QC_C_HS + KS_VALID], 1
    str w14, [x19, #844]

    add x0, x19, #1312    // lea rdi, [rbx + QC_S_HS_SECRET]
    add x1, x19, #848    // lea rsi, [rbx + QC_S_HS + KS_KEY]
    add x2, x19, #880    // lea rdx, [rbx + QC_S_HS + KS_IV]
    add x3, x19, #892    // lea rcx, [rbx + QC_S_HS + KS_HP]
    mov w4, w24
    call quic_expand_keyset
    mov w14, #1    // mov dword [rbx + QC_S_HS + KS_VALID], 1
    str w14, [x19, #924]

    ldr w14, [x19, #1648]    // or dword [rbx + QC_HS_FLAGS], QHS_SH
    orr w14, w14, #0x1
    str w14, [x19, #1648]
    mov w14, #1    // mov dword [rbx + QC_STATE], 1
    str w14, [x19, #4]
quic_process_server_hello.ok:
    mov w8, #0
    b quic_process_server_hello.ret
quic_process_server_hello.err:
    ldr w14, [x19, #1648]    // or dword [rbx + QC_HS_FLAGS], QHS_ERR
    orr w14, w14, #0x20
    str w14, [x19, #1648]
    mov x8, #-1
quic_process_server_hello.ret:
    str x8, [x28, #-8]!
    add x0, x28, #56
    mov w1, #64
    call mem_zero
    ldr x8, [x28], #8
    add x28, x28, #312
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: quic_process_hs_crypto(rdi=qconn) -> rax (0 ok, -1 err)
// Parses complete TLS 1.3 handshake messages from QC_REASM_HS (EncryptedExtensions,
// Certificate, CertificateVerify, Finished). Upon Server Finished: runs fail-closed
// X.509 verification, derives 1-RTT application keys, and builds Client Finished!
quic_process_hs_crypto:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #184
// [0..15]    : 7th arg slot
// [16..47]   : tmp1[32]
// [48..79]   : tmp2[32]
// [80..111]  : th2[32]
// [112..143] : verify_buf[32]

    mov x19, x0
    ldr w14, [x19, #1648]    // test dword [rbx + QC_HS_FLAGS], QHS_SFIN
    tst w14, #0x10
    b.ne quic_process_hs_crypto.ok

    ldr x21, [x19, #1984]    // mov r12, [rbx + QC_REASM_HS + RS_BUF_PTR]
quic_process_hs_crypto.msg_lp:
    ldr w22, [x19, #1668]    // mov r13d, [rbx + QC_HS_PARSE_POS]
    ldr x8, [x19, #2008]    // mov rax, [rbx + QC_REASM_HS + RS_CONTIG_END]
    sub x8, x8, x22
    cmp x8, #4
    b.lo quic_process_hs_crypto.ok    // wait for header

    ldrb w23, [x21, x22]    // msg_type
    add x16, x21, x22
    ldrb w24, [x16, #1]
    lsl w24, w24, #16
    add x16, x21, x22
    ldrb w3, [x16, #2]
    lsl w3, w3, #8
    orr w24, w24, w3
    add x16, x21, x22
    ldrb w3, [x16, #3]
    orr w24, w24, w3    // body_len
    add x3, x24, #4
    cmp x8, x3
    b.lo quic_process_hs_crypto.ok    // wait for full message

    cmp w23, #20    // Finished?
    b.eq quic_process_hs_crypto.handle_sfin

    cmp w23, #15    // CertificateVerify?
    b.ne quic_process_hs_crypto.hash_msg
// Snapshot transcript BEFORE CertificateVerify (RFC 8446 4.4.3)
    add x0, x19, #1376    // lea rdi, [rbx + QC_TRANSCRIPT]
    add x1, x19, #1488    // lea rsi, [rbx + QC_TH_BEFORE_CV]
    call q_sha256_snapshot

quic_process_hs_crypto.hash_msg:
// Hash header + body into transcript
    add x0, x19, #1376    // lea rdi, [rbx + QC_TRANSCRIPT]
    add x1, x21, x22
    add x2, x24, #4
    call sha256_update

    add x8, x22, #4    // body offset inside HS crypto buf
    cmp w23, #8    // EncryptedExtensions
    b.eq quic_process_hs_crypto.got_ee
    cmp w23, #11    // Certificate
    b.eq quic_process_hs_crypto.got_cert
    cmp w23, #15    // CertificateVerify
    b.eq quic_process_hs_crypto.got_cv
    b quic_process_hs_crypto.adv_msg

quic_process_hs_crypto.got_ee:
    ldr w14, [x19, #1648]    // or dword [rbx + QC_HS_FLAGS], QHS_EE
    orr w14, w14, #0x2
    str w14, [x19, #1648]
    b quic_process_hs_crypto.adv_msg
quic_process_hs_crypto.got_cert:
    str w8, [x19, #1652]    // mov [rbx + QC_CERT_OFF], eax
    str w24, [x19, #1656]    // mov [rbx + QC_CERT_LEN], r15d
    ldr w14, [x19, #1648]    // or dword [rbx + QC_HS_FLAGS], QHS_CERT
    orr w14, w14, #0x4
    str w14, [x19, #1648]
    b quic_process_hs_crypto.adv_msg
quic_process_hs_crypto.got_cv:
    str w8, [x19, #1660]    // mov [rbx + QC_CV_OFF], eax
    str w24, [x19, #1664]    // mov [rbx + QC_CV_LEN], r15d
    ldr w14, [x19, #1648]    // or dword [rbx + QC_HS_FLAGS], QHS_CV
    orr w14, w14, #0x8
    str w14, [x19, #1648]
quic_process_hs_crypto.adv_msg:
    add w8, w22, w24
    add w8, w8, #4
    str w8, [x19, #1668]    // mov [rbx + QC_HS_PARSE_POS], eax
    b quic_process_hs_crypto.msg_lp

quic_process_hs_crypto.handle_sfin:
    cmp w24, #32
    b.ne quic_process_hs_crypto.err
// Snapshot transcript BEFORE Server Finished
    add x0, x19, #1376    // lea rdi, [rbx + QC_TRANSCRIPT]
    add x1, x19, #1520    // lea rsi, [rbx + QC_TH_BEFORE_FIN]
    call q_sha256_snapshot

// finished_key = HKDF-Expand-Label(s_hs_secret, "finished", "", 32)
    mov x14, #32
    str x14, [x28]
    add x0, x19, #1312    // lea rdi, [rbx + QC_S_HS_SECRET]
    adrp x1, q_lbl_finished
    add x1, x1, :lo12:q_lbl_finished
    mov w2, #8
    adrp x3, q_zero32
    add x3, x3, :lo12:q_zero32
    mov w4, #0
    add x5, x28, #16
    call hkdf_expand_label

// expected = HMAC-SHA256(finished_key, th_before_fin)
    add x0, x28, #16
    mov w1, #32
    add x2, x19, #1520    // lea rdx, [rbx + QC_TH_BEFORE_FIN]
    mov w3, #32
    add x4, x28, #112
    call hmac_sha256

// Constant-time 32-byte compare
    add x2, x21, x22
    add x2, x2, #4
    ldr x8, [x2]
    ldr x15, [x28, #112]
    eor x8, x8, x15
    ldr x3, [x2, #8]
    ldr x15, [x28, #120]
    eor x3, x3, x15
    orr x8, x8, x3
    ldr x3, [x2, #16]
    ldr x15, [x28, #128]
    eor x3, x3, x15
    orr x8, x8, x3
    ldr x3, [x2, #24]
    ldr x15, [x28, #136]
    eor x3, x3, x15
    orr x8, x8, x3
    cmp x8, #0
    b.ne quic_process_hs_crypto.err

// Hash Server Finished into transcript
    add x0, x19, #1376    // lea rdi, [rbx + QC_TRANSCRIPT]
    add x1, x21, x22
    mov w2, #36
    call sha256_update
    add w8, w22, #36
    str w8, [x19, #1668]    // mov [rbx + QC_HS_PARSE_POS], eax

// ---- FAIL-CLOSED X.509 Verification ----
    // cmp dword [rbx + QC_INSECURE], 0
    ldr w14, [x19, #12]
    cbnz w14, quic_process_hs_crypto.skip_x509
    adrp x16, g_tls_insecure
    ldr w14, [x16, :lo12:g_tls_insecure]
    cbnz w14, quic_process_hs_crypto.skip_x509

    ldr w8, [x19, #1648]    // mov eax, [rbx + QC_HS_FLAGS]
    and w8, w8, #0xc    // and eax, (QHS_CERT | QHS_CV)
    cmp w8, #12    // cmp eax, (QHS_CERT | QHS_CV)
    b.ne quic_process_hs_crypto.err

// Parse Certificate message body
    ldr w8, [x19, #1652]    // mov eax, [rbx + QC_CERT_OFF]
    add x22, x21, x8    // cert_body
    ldr w23, [x19, #1656]    // mov r14d, [rbx + QC_CERT_LEN]
    cmp w23, #4
    b.lo quic_process_hs_crypto.err
    ldrb w8, [x22]    // request_context_len
    add w3, w8, #1
    add w8, w3, #3
    cmp w8, w23
    b.hi quic_process_hs_crypto.err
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
    b.hi quic_process_hs_crypto.err

    add x5, x19, #2560    // lea r9,  [rbx + QC_CERT_PTRS]
    add x9, x19, #2624    // lea r10, [rbx + QC_CERT_LENS]
    mov w10, #0
quic_process_hs_crypto.c_lp:
    cmp w3, w4
    b.hs quic_process_hs_crypto.c_done
    cmp w10, #8
    b.hs quic_process_hs_crypto.c_done
    add w8, w3, #3
    cmp w8, w4
    b.hi quic_process_hs_crypto.err
    ldrb w2, [x22, x3]
    lsl w2, w2, #16
    add x16, x22, x3
    ldrb w8, [x16, #1]
    lsl w8, w8, #8
    orr w2, w2, w8
    add x16, x22, x3
    ldrb w8, [x16, #2]
    orr w2, w2, w8
    add w3, w3, #3
    cbz w2, quic_process_hs_crypto.err
    add w8, w3, w2
    add w8, w8, #2
    cmp w8, w4
    b.hi quic_process_hs_crypto.err
    add x8, x22, x3
    str x8, [x5, x10, lsl #3]
    str w2, [x9, x10, lsl #2]
    add w10, w10, #1
    add w3, w3, w2
// skip cert extensions
    ldrb w2, [x22, x3]
    lsl w2, w2, #8
    add x16, x22, x3
    ldrb w8, [x16, #1]
    orr w2, w2, w8
    add w3, w3, #2
    add w8, w3, w2
    cmp w8, w4
    b.hi quic_process_hs_crypto.err
    add w3, w3, w2
    b quic_process_hs_crypto.c_lp

quic_process_hs_crypto.c_done:
    cbz w10, quic_process_hs_crypto.err

    mov x0, x5
    mov x1, x9
    mov x2, x10
    add x3, x19, #352    // lea rcx, [rbx + QC_HOST]
    ldr w4, [x19, #92]    // mov r8d, [rbx + QC_HOST_LEN]
    call x509_verify_chain
    cbnz x8, quic_process_hs_crypto.err

// Parse & verify CertificateVerify
    ldr w8, [x19, #1660]    // mov eax, [rbx + QC_CV_OFF]
    add x22, x21, x8
    ldr w23, [x19, #1664]    // mov r14d, [rbx + QC_CV_LEN]
    cmp w23, #4
    b.lo quic_process_hs_crypto.err
    ldrb w2, [x22]
    lsl w2, w2, #8
    ldrb w8, [x22, #1]
    orr w2, w2, w8    // sig_alg
    ldrb w4, [x22, #2]
    lsl w4, w4, #8
    ldrb w8, [x22, #3]
    orr w4, w4, w8    // sig_len
    add w8, w4, #4
    cmp w8, w23
    b.ne quic_process_hs_crypto.err

    ldr x0, [x19, #2560]    // mov rdi, [rbx + QC_CERT_PTRS]
    ldr w1, [x19, #2624]    // mov esi, [rbx + QC_CERT_LENS]
    add x3, x22, #4
    add x5, x19, #1488    // lea r9,  [rbx + QC_TH_BEFORE_CV]
    call x509_verify_tls_cert_verify
    cbnz x8, quic_process_hs_crypto.err

    mov w14, #1    // mov dword [rbx + QC_CERT_VERIFIED], 1
    str w14, [x19, #16]
    b quic_process_hs_crypto.derive_app

quic_process_hs_crypto.skip_x509:
    str wzr, [x19, #16]    // mov dword [rbx + QC_CERT_VERIFIED], 0

quic_process_hs_crypto.derive_app:
// th2 = transcript through Server Finished
    add x0, x19, #1376    // lea rdi, [rbx + QC_TRANSCRIPT]
    add x1, x28, #80    // th2
    call q_sha256_snapshot

// derived2 = HKDF-Expand-Label(hs_secret, "derived", SHA256(""), 32)
    mov x14, #32
    str x14, [x28]
    add x0, x19, #1248    // lea rdi, [rbx + QC_HS_SECRET]
    adrp x1, q_lbl_derived
    add x1, x1, :lo12:q_lbl_derived
    mov w2, #7
    adrp x3, q_sha256_empty
    add x3, x3, :lo12:q_sha256_empty
    mov w4, #32
    add x5, x28, #16
    call hkdf_expand_label

// master_secret = HKDF-Extract(derived2, 0*32)
    add x0, x28, #16
    mov w1, #32
    adrp x2, q_zero32
    add x2, x2, :lo12:q_zero32
    mov w3, #32
    add x4, x19, #1344    // lea r8,  [rbx + QC_MASTER_SECRET]
    call hkdf_extract

// c_app_secret -> tmp1, s_app_secret -> tmp2
    mov x14, #32
    str x14, [x28]
    add x0, x19, #1344    // lea rdi, [rbx + QC_MASTER_SECRET]
    adrp x1, q_lbl_c_ap
    add x1, x1, :lo12:q_lbl_c_ap
    mov w2, #12
    add x3, x28, #80
    mov w4, #32
    add x5, x28, #16
    call hkdf_expand_label

    mov x14, #32
    str x14, [x28]
    add x0, x19, #1344    // lea rdi, [rbx + QC_MASTER_SECRET]
    adrp x1, q_lbl_s_ap
    add x1, x1, :lo12:q_lbl_s_ap
    mov w2, #12
    add x3, x28, #80
    mov w4, #32
    add x5, x28, #48
    call hkdf_expand_label

// Derive 1-RTT Application Traffic Keys
    mov w24, #16
    // cmp dword [rbx + QC_CIPHER], 0
    ldr w14, [x19, #8]
    cbz w14, quic_process_hs_crypto.ap_klen
    mov w24, #32
quic_process_hs_crypto.ap_klen:
    add x0, x28, #16
    add x1, x19, #928    // lea rsi, [rbx + QC_C_APP + KS_KEY]
    add x2, x19, #960    // lea rdx, [rbx + QC_C_APP + KS_IV]
    add x3, x19, #972    // lea rcx, [rbx + QC_C_APP + KS_HP]
    mov w4, w24
    call quic_expand_keyset
    mov w14, #1    // mov dword [rbx + QC_C_APP + KS_VALID], 1
    str w14, [x19, #1004]

    add x0, x28, #48
    add x1, x19, #1008    // lea rsi, [rbx + QC_S_APP + KS_KEY]
    add x2, x19, #1040    // lea rdx, [rbx + QC_S_APP + KS_IV]
    add x3, x19, #1052    // lea rcx, [rbx + QC_S_APP + KS_HP]
    mov w4, w24
    call quic_expand_keyset
    mov w14, #1    // mov dword [rbx + QC_S_APP + KS_VALID], 1
    str w14, [x19, #1084]

// Build Client Finished message in QC_CFIN_MSG (36 bytes)
    mov x14, #32
    str x14, [x28]
    add x0, x19, #1280    // lea rdi, [rbx + QC_C_HS_SECRET]
    adrp x1, q_lbl_finished
    add x1, x1, :lo12:q_lbl_finished
    mov w2, #8
    adrp x3, q_zero32
    add x3, x3, :lo12:q_zero32
    mov w4, #0
    add x5, x28, #112
    call hkdf_expand_label

    mov w14, #20    // mov byte [rbx + QC_CFIN_MSG + 0], 0x14
    strb w14, [x19, #1608]
    strb wzr, [x19, #1609]    // mov byte [rbx + QC_CFIN_MSG + 1], 0x00
    strb wzr, [x19, #1610]    // mov byte [rbx + QC_CFIN_MSG + 2], 0x00
    mov w14, #32    // mov byte [rbx + QC_CFIN_MSG + 3], 0x20
    strb w14, [x19, #1611]
    add x0, x28, #112
    mov w1, #32
    add x2, x28, #80    // th2
    mov w3, #32
    add x4, x19, #1612    // lea r8,  [rbx + QC_CFIN_MSG + 4]
    call hmac_sha256

    ldr w14, [x19, #1648]    // or dword [rbx + QC_HS_FLAGS], QHS_SFIN
    orr w14, w14, #0x10
    str w14, [x19, #1648]
quic_process_hs_crypto.ok:
    mov w8, #0
    b quic_process_hs_crypto.ret
quic_process_hs_crypto.err:
    ldr w14, [x19, #1648]    // or dword [rbx + QC_HS_FLAGS], QHS_ERR
    orr w14, w14, #0x20
    str w14, [x19, #1648]
    mov x8, #-1
quic_process_hs_crypto.ret:
    add x28, x28, #184
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 7: QUIC Frame Parser & Coalesced Datagram Receiver
// ============================================================================

// Internal: quic_parse_frames(rdi=qconn, esi=space, rdx=pt, rcx=pt_len) -> rax (0 ok, -1 err)
quic_parse_frames:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // [0]=vi1, [8]=vi2, [16]=vi3, [24]=space, [28]=ack_elicit

    mov x19, x0    // qconn
    str w1, [x28, #24]    // space
    mov x21, x2    // cur
    add x22, x2, x3    // end
    str wzr, [x28, #28]    // ack_eliciting = 0

quic_parse_frames.fr_lp:
    cmp x21, x22
    b.hs quic_parse_frames.done
    ldrb w8, [x21]
    add x21, x21, #1

// 0x00 PADDING
    and w14, w8, #0xff
    cbz w14, quic_parse_frames.fr_lp
// 0x01 PING
    and w14, w8, #0xff
    cmp w14, #1
    b.eq quic_parse_frames.fr_ping
// 0x02 / 0x03 ACK
    and w14, w8, #0xff
    cmp w14, #2
    b.eq quic_parse_frames.fr_ack
    and w14, w8, #0xff
    cmp w14, #3
    b.eq quic_parse_frames.fr_ack
// 0x04 RESET_STREAM
    and w14, w8, #0xff
    cmp w14, #4
    b.eq quic_parse_frames.fr_reset
// 0x05 STOP_SENDING
    and w14, w8, #0xff
    cmp w14, #5
    b.eq quic_parse_frames.fr_skip2
// 0x06 CRYPTO
    and w14, w8, #0xff
    cmp w14, #6
    b.eq quic_parse_frames.fr_crypto
// 0x07 NEW_TOKEN
    and w14, w8, #0xff
    cmp w14, #7
    b.eq quic_parse_frames.fr_new_tok
// 0x08..0x0f STREAM
    and w14, w8, #0xff
    cmp w14, #8
    b.lo quic_parse_frames.skip_unknown
    and w14, w8, #0xff
    cmp w14, #15
    b.ls quic_parse_frames.fr_stream
// 0x10 MAX_DATA, 0x12/0x13 MAX_STREAMS, 0x14 DATA_BLOCKED, 0x16/0x17 STREAMS_BLOCKED, 0x19 RETIRE_CID
    and w14, w8, #0xff
    cmp w14, #16
    b.eq quic_parse_frames.fr_skip1
    and w14, w8, #0xff    // MAX_STREAM_DATA
    cmp w14, #17
    b.eq quic_parse_frames.fr_skip2
    and w14, w8, #0xff
    cmp w14, #18
    b.eq quic_parse_frames.fr_skip1
    and w14, w8, #0xff
    cmp w14, #19
    b.eq quic_parse_frames.fr_skip1
    and w14, w8, #0xff
    cmp w14, #20
    b.eq quic_parse_frames.fr_skip1
    and w14, w8, #0xff    // STREAM_DATA_BLOCKED
    cmp w14, #21
    b.eq quic_parse_frames.fr_skip2
    and w14, w8, #0xff
    cmp w14, #22
    b.eq quic_parse_frames.fr_skip1
    and w14, w8, #0xff
    cmp w14, #23
    b.eq quic_parse_frames.fr_skip1
    and w14, w8, #0xff    // NEW_CONNECTION_ID
    cmp w14, #24
    b.eq quic_parse_frames.fr_new_cid
    and w14, w8, #0xff
    cmp w14, #25
    b.eq quic_parse_frames.fr_skip1
    and w14, w8, #0xff    // PATH_CHALLENGE
    cmp w14, #26
    b.eq quic_parse_frames.fr_path_chal
    and w14, w8, #0xff    // PATH_RESPONSE
    cmp w14, #27
    b.eq quic_parse_frames.fr_path_resp
    and w14, w8, #0xff    // CONNECTION_CLOSE (transport)
    cmp w14, #28
    b.eq quic_parse_frames.fr_conn_close
    and w14, w8, #0xff    // CONNECTION_CLOSE (app)
    cmp w14, #29
    b.eq quic_parse_frames.fr_conn_close
    and w14, w8, #0xff    // HANDSHAKE_DONE
    cmp w14, #30
    b.eq quic_parse_frames.fr_hs_done
    and w14, w8, #0xff    // DATAGRAM no len
    cmp w14, #48
    b.eq quic_parse_frames.done
    and w14, w8, #0xff    // DATAGRAM with len
    cmp w14, #49
    b.eq quic_parse_frames.fr_new_tok
quic_parse_frames.skip_unknown:
    b quic_parse_frames.done

quic_parse_frames.fr_ping:
    mov w14, #1
    str w14, [x28, #28]
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_hs_done:
    mov w14, #1
    str w14, [x28, #28]
    mov w14, #1    // mov dword [rbx + QC_HS_DONE], 1
    str w14, [x19, #28]
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_skip1:
    mov w14, #1
    str w14, [x28, #28]
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_skip2:
    mov w14, #1
    str w14, [x28, #28]
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_ack:
    mov w23, w8    // save frame type (0x02 or 0x03)
// LargestAcked, AckDelay, AckRangeCount, FirstAckRange
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
    ldr x24, [x28]    // range_count
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
quic_parse_frames.ack_rng:
    cbz x24, quic_parse_frames.ack_ecn
    call quic_parse_frames.read_vi    // gap
    cmp x8, #0
    b.mi quic_parse_frames.done
    call quic_parse_frames.read_vi    // range len
    cmp x8, #0
    b.mi quic_parse_frames.done
    sub x24, x24, #1
    b quic_parse_frames.ack_rng
quic_parse_frames.ack_ecn:
    cmp w23, #3
    b.ne quic_parse_frames.fr_lp
    call quic_parse_frames.read_vi
    call quic_parse_frames.read_vi
    call quic_parse_frames.read_vi
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_reset:
    mov w14, #1
    str w14, [x28, #28]
    call quic_parse_frames.read_vi    // stream_id
    cmp x8, #0
    b.mi quic_parse_frames.done
    ldr x23, [x28]
    call quic_parse_frames.read_vi    // err_code
    call quic_parse_frames.read_vi    // final_size
    cbnz x23, quic_parse_frames.fr_lp
    mov w14, #1    // mov dword [rbx + QC_S0_RESET], 1
    str w14, [x19, #1672]
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_new_tok:
    mov w14, #1
    str w14, [x28, #28]
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
    ldr x8, [x28]
    add x21, x21, x8
    cmp x21, x22
    b.hi quic_parse_frames.done
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_new_cid:
    mov w14, #1
    str w14, [x28, #28]
    call quic_parse_frames.read_vi    // seq
    cmp x8, #0
    b.mi quic_parse_frames.done
    call quic_parse_frames.read_vi    // retire
    cmp x8, #0
    b.mi quic_parse_frames.done
    cmp x21, x22
    b.hs quic_parse_frames.done
    ldrb w8, [x21]    // cid_len
    add x21, x21, x8    // 1 + cid_len + 16 reset token
    add x21, x21, #17
    cmp x21, x22
    b.hi quic_parse_frames.done
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_path_chal:
    mov w14, #1
    str w14, [x28, #28]
    add x8, x21, #8
    cmp x8, x22
    b.hi quic_parse_frames.done
    ldr x8, [x21]
    str x8, [x19, #1592]    // mov [rbx + QC_PATH_CHAL_DATA], rax
    mov w14, #1    // mov dword [rbx + QC_PATH_CHAL_PEND], 1
    str w14, [x19, #1584]
    add x21, x21, #8
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_path_resp:
    mov w14, #1
    str w14, [x28, #28]
    add x21, x21, #8
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_conn_close:
    mov w23, w8
    call quic_parse_frames.read_vi    // error_code
    cmp w23, #28
    b.ne quic_parse_frames.cc_rsn
    call quic_parse_frames.read_vi    // frame_type
quic_parse_frames.cc_rsn:
    call quic_parse_frames.read_vi    // reason_len
    mov w14, #1    // mov dword [rbx + QC_PEER_CLOSED], 1
    str w14, [x19, #24]
    b quic_parse_frames.done

quic_parse_frames.fr_crypto:
    mov w14, #1
    str w14, [x28, #28]
    call quic_parse_frames.read_vi    // offset
    cmp x8, #0
    b.mi quic_parse_frames.done
    ldr x23, [x28]
    call quic_parse_frames.read_vi    // length
    cmp x8, #0
    b.mi quic_parse_frames.done
    ldr x24, [x28]
    mov x8, x22
    sub x8, x8, x21
    cmp x24, x8
    b.hi quic_parse_frames.done

// Insert into Initial (0) or Handshake (1) CRYPTO reassembler
    ldr w8, [x28, #24]
    cbz w8, quic_parse_frames.cr_init
    cmp w8, #1
    b.ne quic_parse_frames.cr_skip
    add x0, x19, #1984    // lea rdi, [rbx + QC_REASM_HS]
    mov x1, x23
    mov x2, x21
    mov x3, x24
    mov w4, #0
    call reasm_insert
    add x21, x21, x24
    mov x0, x19
    call quic_process_hs_crypto
    b quic_parse_frames.fr_lp
quic_parse_frames.cr_init:
    add x0, x19, #1696    // lea rdi, [rbx + QC_REASM_INIT]
    mov x1, x23
    mov x2, x21
    mov x3, x24
    mov w4, #0
    call reasm_insert
    add x21, x21, x24
    mov x0, x19
    call quic_process_server_hello
    b quic_parse_frames.fr_lp
quic_parse_frames.cr_skip:
    add x21, x21, x24
    b quic_parse_frames.fr_lp

quic_parse_frames.fr_stream:
    mov w14, #1
    str w14, [x28, #28]
    mov w23, w8    // flags: bit0=FIN, bit1=LEN, bit2=OFF
    call quic_parse_frames.read_vi    // stream_id
    cmp x8, #0
    b.mi quic_parse_frames.done
    ldr x24, [x28]    // stream_id
    str x24, [x28, #8]

    mov w8, #0
    str x8, [x28, #16]    // offset = 0
    tst w23, #0x4    // OFF bit
    b.eq quic_parse_frames.st_len
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
    ldr x8, [x28]
    str x8, [x28, #16]

quic_parse_frames.st_len:
    mov x3, x22
    sub x3, x3, x21    // default len = remainder of packet
    tst w23, #0x2    // LEN bit
    b.eq quic_parse_frames.st_data
    call quic_parse_frames.read_vi
    cmp x8, #0
    b.mi quic_parse_frames.done
    ldr x3, [x28]
    mov x8, x22
    sub x8, x8, x21
    cmp x3, x8
    b.hi quic_parse_frames.done

quic_parse_frames.st_data:
// Track total stream bytes received for flow control
    ldr x14, [x19, #1568]    // add [rbx + QC_RX_STREAM_BYTES], rcx
    add x14, x14, x3
    str x14, [x19, #1568]
// Only reassemble stream 0 (our HTTP/3 bidi request/response stream)
    ldr x14, [x28, #8]
    cbnz x14, quic_parse_frames.st_skip
    mov w14, #1    // mov dword [rbx + QC_GOT_1RTT_DATA], 1
    str w14, [x19, #1676]
    str x3, [x28, #-8]!
    add x0, x19, #2272    // lea rdi, [rbx + QC_REASM_S0]
    ldr x1, [x28, #24]    // offset
    mov x2, x21    // data
// rcx = len
    mov w4, w23
    and w4, w4, #0x1    // is_fin
    call reasm_insert
    ldr x3, [x28], #8
quic_parse_frames.st_skip:
    add x21, x21, x3
    b quic_parse_frames.fr_lp

quic_parse_frames.done:
    ldr w14, [x28, #28]
    cbz w14, quic_parse_frames.ret_ok
    mov x0, x19
    ldr w1, [x28, #24]
    call quic_pn_space_ptr
    mov w14, #1    // mov dword [rax + PN_ACK_NEEDED], 1
    str w14, [x8, #24]
quic_parse_frames.ret_ok:
    mov w8, #0
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Local helper: .read_vi -> reads varint at r12..r13 into [rsp+8], advances r12, rax>=0 ok
quic_parse_frames.read_vi:
    mov x0, x21
    mov x1, x22
    sub x1, x1, x21
    add x2, x28, #8
    call quic_varint_decode
    cmp x8, #0
    b.mi quic_parse_frames.rvi_err
    add x21, x21, x8
quic_parse_frames.rvi_err:
    return

// Internal: quic_process_datagram(rdi=qconn, rsi=dgram, rdx=dgram_len)
// Processes all coalesced QUIC packets inside one received UDP datagram.
quic_process_datagram:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104
// [0..15]  : 7th/8th args for AEAD
// [16..27] : nonce12
// [32..47] : hp_mask16
// [48]     : varint tmp
// [56]     : pkt_start
// [64]     : pkt_end
// [72]     : pn_offset
// [80]     : space (dword)
// [84]     : use_chacha (dword)
// [88]     : keyset ptr
// [96]     : pn64

    mov x19, x0    // qconn
    mov x21, x1    // cur pkt ptr
    add x22, x1, x2    // dgram end

quic_process_datagram.pkt_lp:
    cmp x21, x22
    b.hs quic_process_datagram.done
    str x21, [x28, #56]    // pkt_start
    ldrb w8, [x21]
    tst w8, #0x80
    b.eq quic_process_datagram.short_pkt

// ---- LONG HEADER PACKET ----
    add x3, x21, #7
    cmp x3, x22
    b.hi quic_process_datagram.done
// Check version (must be 0x00000001; 0x00000000 = Version Negotiation -> fail)
    ldr w3, [x21, #1]
    rev w3, w3
    cbz w3, quic_process_datagram.ver_neg
    cmp w3, #1
    b.ne quic_process_datagram.done

// Parse DCID and SCID
    ldrb w4, [x21, #5]    // dcid_len
    add x23, x21, x4
    add x23, x23, #6
    cmp x23, x22
    b.hs quic_process_datagram.done
    ldrb w5, [x23]    // scid_len
    add x24, x23, #1    // scid_ptr
    add x23, x24, x5    // after SCID
    cmp x23, x22
    b.hi quic_process_datagram.done

// Packet type = (byte0 >> 4) & 3: 0=Initial, 1=0-RTT, 2=Handshake, 3=Retry
    ldrb w8, [x21]
    lsr w8, w8, #4
    and w8, w8, #0x3
    cmp w8, #3
    b.eq quic_process_datagram.handle_retry
    cbz w8, quic_process_datagram.lh_initial
    cmp w8, #2
    b.eq quic_process_datagram.lh_hs
    b quic_process_datagram.done    // ignore 0-RTT

quic_process_datagram.handle_retry:
// Retry packet: token = [r14 .. r13 - 16), new DCID = SCID (r15, r9d)
    // cmp dword [rbx + QC_RETRY_DONE], 0
    ldr w14, [x19, #36]
    cbnz w14, quic_process_datagram.done
    mov x3, x22
    sub x3, x3, x23
    cmp x3, #16
    b.ls quic_process_datagram.done
    sub x3, x3, #16    // token_len
    cmp x3, #256
    b.hi quic_process_datagram.done
    cmp w5, #20
    b.hi quic_process_datagram.done
    cbz w5, quic_process_datagram.done
    str w5, [x19, #40]    // mov [rbx + QC_DCID_LEN], r9d
    str w3, [x19, #88]    // mov [rbx + QC_RETRY_TOK_LEN], ecx
    str x3, [x28, #-8]!
    add x0, x19, #48    // lea rdi, [rbx + QC_DCID]
    mov x1, x24
    mov w2, w5
    call mem_copy
    ldr x3, [x28], #8
    add x0, x19, #96    // lea rdi, [rbx + QC_RETRY_TOK]
    mov x1, x23
    mov x2, x3
    call mem_copy
// Re-derive Initial secrets with new DCID
    add x0, x19, #48    // lea rdi, [rbx + QC_DCID]
    ldr w1, [x19, #40]    // mov esi, [rbx + QC_DCID_LEN]
    add x2, x19, #608    // lea rdx, [rbx + QC_C_INIT + KS_KEY]
    add x3, x19, #640    // lea rcx, [rbx + QC_C_INIT + KS_IV]
    add x4, x19, #652    // lea r8,  [rbx + QC_C_INIT + KS_HP]
    add x5, x19, #688    // lea r9,  [rbx + QC_S_INIT + KS_KEY]
    add x8, x19, #720    // lea rax, [rbx + QC_S_INIT + KS_IV]
    str x8, [x28]
    add x8, x19, #732    // lea rax, [rbx + QC_S_INIT + KS_HP]
    str x8, [x28, #8]
    call quic_derive_initial_secrets
    mov w14, #1    // mov dword [rbx + QC_RETRY_DONE], 1
    str w14, [x19, #36]
// Signal caller to resend Initial by resetting GOT_SCID=0
    b quic_process_datagram.done

quic_process_datagram.ver_neg:
    ldr w14, [x19, #1648]    // or dword [rbx + QC_HS_FLAGS], QHS_ERR
    orr w14, w14, #0x20
    str w14, [x19, #1648]
    b quic_process_datagram.done

quic_process_datagram.lh_initial:
    str wzr, [x28, #80]
    str wzr, [x28, #84]    // Initial is always AES-128-GCM
    add x8, x19, #688    // lea rax, [rbx + QC_S_INIT]
    str x8, [x28, #88]
// Skip Token
    mov x0, x23
    mov x1, x22
    sub x1, x1, x23
    add x2, x28, #48
    call quic_varint_decode
    cmp x8, #0
    b.mi quic_process_datagram.done
    add x23, x23, x8
    ldr x15, [x28, #48]
    add x23, x23, x15
    cmp x23, x22
    b.hi quic_process_datagram.done
    b quic_process_datagram.lh_parse_len

quic_process_datagram.lh_hs:
    mov w14, #1
    str w14, [x28, #80]
    ldr w8, [x19, #8]    // mov eax, [rbx + QC_CIPHER]
    str w8, [x28, #84]
    add x8, x19, #848    // lea rax, [rbx + QC_S_HS]
    str x8, [x28, #88]

quic_process_datagram.lh_parse_len:
// Save SCID info in case this is first valid Initial packet
    str x24, [x28, #-8]!    // scid_ptr
    str x5, [x28, #-8]!    // scid_len
    mov x0, x23
    mov x1, x22
    sub x1, x1, x23
    add x2, x28, #64
    call quic_varint_decode
    ldp x5, x24, [x28], #16
    cmp x8, #0
    b.mi quic_process_datagram.done
    add x23, x23, x8    // r14 = pn_offset ptr
    ldr x3, [x28, #48]    // remaining packet length (pn + ct + tag16)
    add x8, x23, x3
    cmp x8, x22
    b.hi quic_process_datagram.done
    str x8, [x28, #64]    // pkt_end
    mov x8, x23
    sub x8, x8, x21
    str x8, [x28, #72]    // pn_offset
    b quic_process_datagram.decrypt_pkt

quic_process_datagram.short_pkt:
// 1-RTT Short Header consumes rest of datagram
    mov w14, #2
    str w14, [x28, #80]
    ldr w8, [x19, #8]    // mov eax, [rbx + QC_CIPHER]
    str w8, [x28, #84]
    add x8, x19, #1008    // lea rax, [rbx + QC_S_APP]
    str x8, [x28, #88]
    str x22, [x28, #64]    // pkt_end = dgram end
    ldr w8, [x19, #40]    // mov eax, [rbx + QC_DCID_LEN]
    add w8, w8, #1    // pn_offset = 1 + dcid_len (our SCID len! Wait: peer sends OUR scid!)
// Note: Server sends OUR SCID in 1-RTT DCID! Our SCID length is QC_SCID_LEN (8).
    ldr w8, [x19, #44]    // mov eax, [rbx + QC_SCID_LEN]
    add w8, w8, #1
    str x8, [x28, #72]
    mov w24, #0
    mov w5, #0

quic_process_datagram.decrypt_pkt:
// Ensure keyset is valid and sample (pn_offset + 4 + 16) fits inside packet
    ldr x9, [x28, #88]
    // cmp dword [r10 + KS_VALID], 0
    ldr w14, [x9, #76]
    cbz w14, quic_process_datagram.next_pkt
    ldr x3, [x28, #64]
    sub x3, x3, x21    // pkt_len
    ldr x8, [x28, #72]
    add x8, x8, #20    // pn_offset + 4 + 16
    cmp x3, x8
    b.lo quic_process_datagram.next_pkt

// Remove header protection
    stp x5, x24, [x28, #-16]!
    add x0, x9, #44    // lea rdi, [r10 + KS_HP]
    ldr x8, [x28, #88]
    add x1, x21, x8    // sample16
    add x1, x1, #4
    add x2, x28, #48    // hp_mask16
    ldr w3, [x28, #100]
    call quic_hp_mask
    ldp x5, x24, [x28], #16

    ldrb w8, [x28, #32]
    mov w14, #15
    bfi x3, x14, #0, #8
    ldr w14, [x28, #80]
    cmp w14, #2
    b.ne quic_process_datagram.unm_b0
    mov w14, #31
    bfi x3, x14, #0, #8
quic_process_datagram.unm_b0:
    and w14, w8, w3
    bfi x8, x14, #0, #8
    ldrb w14, [x21]
    eor w14, w14, w8
    strb w14, [x21]

// Extract pn_len = (byte0 & 3) + 1 (1..4)
    ldrb w23, [x21]
    and w23, w23, #0x3
    add w23, w23, #1

// Unmask PN bytes & read big-endian truncated PN into r11
    ldr x3, [x28, #72]
    add x3, x3, x21
    mov w10, #0
    mov w2, #0
quic_process_datagram.unm_pn:
    add x16, x28, x2
    ldrb w14, [x16, #33]
    bfi x8, x14, #0, #8
    ldrb w14, [x3, x2]
    eor w14, w14, w8
    strb w14, [x3, x2]
    ldrb w8, [x3, x2]
    lsl w10, w10, #8
    orr w10, w10, w8
    add w2, w2, #1
    cmp w2, w23
    b.lo quic_process_datagram.unm_pn

// Reconstruct full 64-bit PN
    stp x5, x24, [x28, #-16]!
    mov x0, x19
    ldr w1, [x28, #96]
    call quic_pn_space_ptr
    ldr x0, [x8, #8]    // mov rdi, [rax + PN_RX_LARGEST]
    mov x1, x10
    mov w2, w23
    lsl w2, w2, #3    // pn_nbits = pn_len * 8
    call quic_decode_pn
    str x8, [x28, #112]    // full pn64
    ldp x5, x24, [x28], #16

// Compute aad_len = pn_offset + pn_len, ct_len = pkt_len - aad_len - 16
    ldr x4, [x28, #72]
    add x4, x4, x23    // aad_len
    ldr x9, [x28, #64]
    sub x9, x9, x21    // pkt_len
    sub x9, x9, x4
    subs x9, x9, #16    // ct_len
    b.lt quic_process_datagram.next_pkt

// Build 12-byte nonce
    stp x5, x24, [x28, #-16]!
    stp x9, x4, [x28, #-16]!
    ldr x10, [x28, #120]    // KeySet*
    add x0, x10, #32    // lea rdi, [r11 + KS_IV]
    ldr x1, [x28, #128]
    add x2, x28, #48    // nonce12
    call quic_build_nonce
    ldr x9, [x28], #8    // ct_len
    ldr x4, [x28], #8    // aad_len

// Decrypt into QC_SCRATCH_BUF
    ldr x10, [x28, #104]
    mov x0, x10    // lea rdi, [r11 + KS_KEY]
    add x1, x28, #32    // nonce12
    mov x2, x21    // aad
    mov x3, x4    // aad_len
    add x4, x21, x4    // ct
    mov x5, x9    // ct_len
    add x8, x4, x9    // tag16_in
    add x10, x19, #57344    // lea r11, [rbx + QC_SCRATCH_BUF]  ; pt_out
    str x9, [x28, #-8]!    // save ct_len (now extra +24 on stack? wait: r15, r9, r10 = 24B -> keep 16B align!)
    sub x28, x28, #8    // total extra pushes = 32B (16B aligned!)
    ldr w14, [x28, #116]
    cbnz w14, quic_process_datagram.dec_chacha
// aes128_gcm_decrypt: [rsp+8]=pt_out, [rsp+16]=tag16_in -> [rsp+0]=pt_out, [rsp+8]=tag16_in
    sub x28, x28, #16
    str x10, [x28]
    str x8, [x28, #8]
    call aes128_gcm_decrypt
    add x28, x28, #16
    b quic_process_datagram.dec_chk
quic_process_datagram.dec_chacha:
// aead_chacha20_poly1305_decrypt: [rsp+8]=tag16_in, [rsp+16]=pt_out!
    sub x28, x28, #16
    str x8, [x28]
    str x10, [x28, #8]
    call aead_chacha20_poly1305_decrypt
    add x28, x28, #16
quic_process_datagram.dec_chk:
    add x28, x28, #8
    ldr x9, [x28], #8    // ct_len
    ldr x5, [x28], #8    // scid_len
    ldr x24, [x28], #8    // scid_ptr
    cbnz x8, quic_process_datagram.next_pkt    // auth failure -> discard packet silently per RFC 9001

// Valid packet! Record RX PN
    stp x5, x9, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x0, x19
    ldr w1, [x28, #104]
    call quic_pn_space_ptr
    mov x0, x8
    ldr x1, [x28, #120]
    call quic_record_rx_pn
    ldp x24, x5, [x28], #16
    ldr x9, [x28], #8

// If first valid Server Initial, adopt server's SCID as our new DCID!
    ldr w14, [x28, #80]
    cbnz w14, quic_process_datagram.parse_fr
    // cmp dword [rbx + QC_GOT_SCID], 0
    ldr w14, [x19, #32]
    cbnz w14, quic_process_datagram.parse_fr
    mov w14, #1    // mov dword [rbx + QC_GOT_SCID], 1
    str w14, [x19, #32]
    cmp w5, #20
    b.hi quic_process_datagram.parse_fr
    str w5, [x19, #40]    // mov [rbx + QC_DCID_LEN], r9d
    cbz w5, quic_process_datagram.parse_fr
    str x9, [x28, #-8]!
    add x0, x19, #48    // lea rdi, [rbx + QC_DCID]
    mov x1, x24
    mov w2, w5
    call mem_copy
    ldr x9, [x28], #8

quic_process_datagram.parse_fr:
    mov x0, x19
    ldr w1, [x28, #80]
    add x2, x19, #57344    // lea rdx, [rbx + QC_SCRATCH_BUF]
    mov x3, x9
    call quic_parse_frames

quic_process_datagram.next_pkt:
    ldr x21, [x28, #64]
    b quic_process_datagram.pkt_lp

quic_process_datagram.done:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: quic_poll_recv(rdi=qconn, esi=timeout_ms) -> rax (>0 packets processed, 0 timeout, -1 err)
quic_poll_recv:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #24    // pollfd (8B) + align (16+8+24=48)
    mov x19, x0
    ldr w8, [x19]    // mov eax, [rbx + QC_FD]
    str w8, [x28]
    mov w14, #1
    strh w14, [x28, #4]
    strh wzr, [x28, #6]

    mov x0, x28
    mov w2, w1    // timeout_ms
    mov w1, #1    // nfds = 1
    call sys_poll
    cmn x8, #4
    b.eq quic_poll_recv.timeout
    cmp x8, #0
    b.mi quic_poll_recv.err
    b.eq quic_poll_recv.timeout
    ldrh w14, [x28, #6]
    tst w14, #0x18
    b.ne quic_poll_recv.err

// Drain all currently queued UDP datagrams non-blockingly
    mov w21, #0
quic_poll_recv.drain_lp:
    ldr w0, [x19]    // mov edi, [rbx + QC_FD]
    add x1, x19, #40960    // lea rsi, [rbx + QC_RX_PKT_BUF]
    mov w2, #4096
    mov w3, #64    // mov ecx, QUIC_MSG_DONTWAIT
    mov w4, #0
    mov w5, #0
    call sys_recvfrom
    cmn x8, #11
    b.eq quic_poll_recv.drain_done
    cmn x8, #4
    b.eq quic_poll_recv.drain_lp
    cmp x8, #0
    b.le quic_poll_recv.drain_err
    mov x0, x19
    add x1, x19, #40960    // lea rsi, [rbx + QC_RX_PKT_BUF]
    mov x2, x8
    call quic_process_datagram
    add w21, w21, #1
    cmp w21, #32    // yield back periodically to send ACKs
    b.lo quic_poll_recv.drain_lp
quic_poll_recv.drain_done:
    mov x8, x21
    b quic_poll_recv.ret
quic_poll_recv.drain_err:
    cbnz w21, quic_poll_recv.drain_done
quic_poll_recv.err:
    mov x8, #-1
    b quic_poll_recv.ret
quic_poll_recv.timeout:
    mov w8, #0
quic_poll_recv.ret:
    add x28, x28, #24
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// SECTION 8: Public QUIC Client API
// ============================================================================

// Internal: q_is_ipv4_literal(rdi=str, rsi=len) -> eax
q_is_ipv4_literal:
    cbz x1, q_is_ipv4_literal.yes
    mov w3, #0
q_is_ipv4_literal.lp:
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq q_is_ipv4_literal.ok
    and w14, w8, #0xff
    cmp w14, #48
    b.lo q_is_ipv4_literal.no
    and w14, w8, #0xff
    cmp w14, #57
    b.hi q_is_ipv4_literal.no
q_is_ipv4_literal.ok:
    add w3, w3, #1
    cmp x3, x1
    b.lo q_is_ipv4_literal.lp
q_is_ipv4_literal.yes:
    mov w8, #1
    return
q_is_ipv4_literal.no:
    mov w8, #0
    return

// Internal: quic_send_initial_ch(rdi=qconn) -> rax (0 ok, -1 err)
// Wraps saved ClientHello (QC_CH_BUF, QC_CH_LEN) into one or more CRYPTO frames
// (chunked at 1050 bytes for PQ X25519MLKEM768 ClientHellos) and sends 1200-byte
// padded QUIC v1 Initial packets per RFC 9000 Section 14.1.
quic_send_initial_ch:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1200    // [0..1199] CRYPTO frame buf (40+8+1200=1248, 16B aligned)
    mov x19, x0
    mov w22, #0    // off = 0
    ldr w23, [x19, #1600]    // mov r14d, [rbx + QC_CH_LEN]  ; total_len

quic_send_initial_ch.frag_lp:
    cmp w22, w23
    b.hs quic_send_initial_ch.ok
    mov w24, w23
    sub w24, w24, w22    // rem
    cmp w24, #1050
    b.ls quic_send_initial_ch.chunk_ok
    mov w24, #1050
quic_send_initial_ch.chunk_ok:
    mov x21, x28    // cursor
    mov w14, #6    // CRYPTO frame
    strb w14, [x21]
    add x21, x21, #1
    mov x0, x21
    mov w1, w22    // offset
    call quic_varint_encode
    add x21, x21, x8
    mov x0, x21
    mov w1, w24    // length
    call quic_varint_encode
    add x21, x21, x8
    mov x0, x21
    add x1, x19, #49152    // lea rsi, [rbx + QC_CH_BUF]
    add x1, x1, x22
    mov w2, w24
    call mem_copy
    add x21, x21, x24
    mov x3, x21
    sub x3, x3, x28    // total CRYPTO frame len
    mov x0, x19
    mov w1, #0    // space 0 = Initial
    mov x2, x28
    mov w4, #1200    // mov r8d, QUIC_MAX_UDP_PAYLOAD  ; pad each Initial datagram to >= 1200 bytes
    call quic_send_packet
    cmp x8, #0
    b.mi quic_send_initial_ch.ret
    add w22, w22, w24
    b quic_send_initial_ch.frag_lp

quic_send_initial_ch.ok:
    mov w8, #0
quic_send_initial_ch.ret:
    add x28, x28, #1200
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: quic_send_client_fin(rdi=qconn) -> rax (0 ok, -1 err)
// Sends Handshake packet containing ACK (if any) + CRYPTO frame with Client Finished.
quic_send_client_fin:
    str x19, [x28, #-8]!
    sub x28, x28, #112    // [0..111] frame buf (8+8+112=128, 16B aligned)
    mov x19, x0
    mov w3, #0    // pos = 0

// Piggyback Handshake ACK if needed
    add x1, x19, #1120    // lea rsi, [rbx + QC_PN_HS]
    ldr x14, [x1, #8]    // cmp qword [rsi + PN_RX_LARGEST], 0
    cmp x14, #0
    b.lt quic_send_client_fin.emit_cfin
    mov x0, x28
    call quic_write_ack_frame
    mov x3, x8

quic_send_client_fin.emit_cfin:
    mov w14, #6    // CRYPTO frame
    strb w14, [x28, x3]
    add x16, x28, x3    // offset = 0
    strb wzr, [x16, #1]
    mov w14, #36    // len = 36
    add x16, x28, x3
    strb w14, [x16, #2]
    add x3, x3, #3
    str x3, [x28, #-8]!
    add x0, x28, x3
    add x0, x0, #8
    add x1, x19, #1608    // lea rsi, [rbx + QC_CFIN_MSG]
    mov w2, #36
    call mem_copy
    ldr x3, [x28], #8
    add x3, x3, #36

    mov x0, x19
    mov w1, #1    // space 1 = Handshake
    mov x2, x28
    mov w4, #0
    call quic_send_packet
    add x28, x28, #112
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// quic_connect(rdi=ip_net_order, esi=port_host_order, rdx=hostname_cstr, ecx=insecure_flag)
// -> rax = QuicConn* on success, 0 on error.
// ----------------------------------------------------------------------------
quic_connect:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// [rsp+0..15]  : sockaddr_in
// [rsp+16]     : ip_net_order (dword)
// [rsp+20]     : port_host_order (dword)
// [rsp+24]     : hostname_cstr (qword)
// [rsp+32]     : insecure_flag (dword)
// [rsp+36]     : retx_cnt (dword)
// [rsp+40]     : deadline_us (qword)

    str w0, [x28, #16]
    str w1, [x28, #20]
    str x2, [x28, #24]
    str w3, [x28, #32]

// Fast-reject IPv4 hosts known not to speak QUIC v1 on UDP 443
    mov w4, #0
    adrp x5, g_quic_no_h3_ips
    add x5, x5, :lo12:g_quic_no_h3_ips
quic_connect.chk_neg_cache:
    cmp w4, #16
    b.hs quic_connect.neg_miss
    ldr w14, [x5, x4, lsl #2]
    cmp w14, w0
    b.eq quic_connect.ret_null
    add w4, w4, #1
    b quic_connect.chk_neg_cache
quic_connect.neg_miss:

// Allocate 64 KB QuicConn
    mov w0, #0x18000    // mov edi, QUIC_ALLOC_SIZE
    call mem_alloc_pages
    cbz x8, quic_connect.ret_null
    mov x19, x8
    mov w14, #-1    // mov dword [rbx + QC_FD], -1
    str w14, [x19]

    call sys_now_us
    str x8, [x19, #1680]    // mov [rbx + QC_HS_T0], rax
    add x8, x8, #2498560    // 2.5s total handshake budget
    add x8, x8, #1440
    str x8, [x28, #40]

    ldr w8, [x28, #32]
    str w8, [x19, #12]    // mov [rbx + QC_INSECURE], eax

// Initialize PN spaces (rx_largest = -1)
    mov x14, #-1    // mov qword [rbx + QC_PN_INIT + PN_RX_LARGEST], -1
    str x14, [x19, #1096]
    mov x14, #-1    // mov qword [rbx + QC_PN_HS   + PN_RX_LARGEST], -1
    str x14, [x19, #1128]
    mov x14, #-1    // mov qword [rbx + QC_PN_APP  + PN_RX_LARGEST], -1
    str x14, [x19, #1160]
    mov x14, #0x400000    // mov qword [rbx + QC_MAX_DATA_SENT], QUIC_INIT_MAX_DATA
    str x14, [x19, #1576]

// Initialize CRYPTO reassemblers
    add x8, x19, #4096    // lea rax, [rbx + QC_INIT_CRYPTO_BUF]
    str x8, [x19, #1696]    // mov [rbx + QC_REASM_INIT + RS_BUF_PTR], rax
    mov x14, #4096    // mov qword [rbx + QC_REASM_INIT + RS_BUF_CAP], QC_INIT_CRYPTO_CAP
    str x14, [x19, #1704]
    mov x14, #-1    // mov qword [rbx + QC_REASM_INIT + RS_FIN_OFF], -1
    str x14, [x19, #1728]

    add x8, x19, #8192    // lea rax, [rbx + QC_HS_CRYPTO_BUF]
    str x8, [x19, #1984]    // mov [rbx + QC_REASM_HS + RS_BUF_PTR], rax
    mov x14, #32768    // mov qword [rbx + QC_REASM_HS + RS_BUF_CAP], QC_HS_CRYPTO_CAP
    str x14, [x19, #1992]
    mov x14, #-1    // mov qword [rbx + QC_REASM_HS + RS_FIN_OFF], -1
    str x14, [x19, #2016]

// Allocate stream 0 receive buffer (256 KB growable)
    mov w0, #0x40000    // mov edi, QUIC_S0_INIT_CAP
    call mem_alloc_pages
    cbz x8, quic_connect.fail_free
    str x8, [x19, #2272]    // mov [rbx + QC_REASM_S0 + RS_BUF_PTR], rax
    mov x14, #0x40000    // mov qword [rbx + QC_REASM_S0 + RS_BUF_CAP], QUIC_S0_INIT_CAP
    str x14, [x19, #2280]
    mov x14, #-1    // mov qword [rbx + QC_REASM_S0 + RS_FIN_OFF], -1
    str x14, [x19, #2304]
    mov w14, #1    // mov dword [rbx + QC_REASM_S0 + RS_GROWABLE], 1
    str w14, [x19, #2316]

// Copy hostname
    ldr x0, [x28, #24]
    cbz x0, quic_connect.no_host
    call str_len
    cmp x8, #255
    b.lo quic_connect.h_ok
    mov w8, #255
quic_connect.h_ok:
    str w8, [x19, #92]    // mov [rbx + QC_HOST_LEN], eax
    str x8, [x28, #-8]!
    add x0, x19, #352    // lea rdi, [rbx + QC_HOST]
    ldr x1, [x28, #32]
    mov x2, x8
    call mem_copy
    ldr x8, [x28], #8
    add x16, x19, x8    // mov byte [rbx + QC_HOST + rax], 0
    strb wzr, [x16, #352]
quic_connect.no_host:

// Open & connect UDP socket
    mov w0, #2    // mov edi, AF_INET
    mov w1, #2    // mov esi, SOCK_DGRAM
    mov w2, #0
    call sys_socket
    cmp x8, #0
    b.mi quic_connect.fail_free
    str w8, [x19]    // mov [rbx + QC_FD], eax

    mov w14, #2    // mov word [rsp + 0], AF_INET
    strh w14, [x28]
    ldr w8, [x28, #20]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x28, #2]
    ldr w8, [x28, #16]
    str w8, [x28, #4]
    str xzr, [x28, #8]

    ldr w0, [x19]    // mov edi, [rbx + QC_FD]
    mov x1, x28
    mov w2, #16
    call sys_connect
    cmp x8, #0
    b.mi quic_connect.fail_free

// Generate 8-byte random DCID, 8-byte random SCID, and 32-byte X25519 private key
    mov w14, #8    // mov dword [rbx + QC_DCID_LEN], 8
    str w14, [x19, #40]
    mov w14, #8    // mov dword [rbx + QC_SCID_LEN], 8
    str w14, [x19, #44]
    add x0, x19, #48    // lea rdi, [rbx + QC_DCID]
    mov w1, #8
    mov w2, #0
    call sys_getrandom
    cmp x8, #8
    b.ne quic_connect.fail_free

    add x0, x19, #68    // lea rdi, [rbx + QC_SCID]
    mov w1, #8
    mov w2, #0
    call sys_getrandom
    cmp x8, #8
    b.ne quic_connect.fail_free

    add x0, x19, #1184    // lea rdi, [rbx + QC_CLIENT_PRIV]
    mov w1, #32
    mov w2, #0
    call sys_getrandom
    cmp x8, #32
    b.ne quic_connect.fail_free

    add x0, x19, #1216    // lea rdi, [rbx + QC_CLIENT_PUB]
    add x1, x19, #1184    // lea rsi, [rbx + QC_CLIENT_PRIV]
    call x25519_base

// Generate ephemeral ML-KEM-768 keypair (ek=1184B, dk=2400B)
    add x0, x19, #57344    // lea rdi, [rbx + QC_SCRATCH_BUF]
    mov w1, #64
    mov w2, #0
    call sys_getrandom
    cmp x8, #64
    b.ne quic_connect.fail_free

    add x0, x19, #57344    // lea rdi, [rbx + QC_SCRATCH_BUF]
    add x1, x19, #65536    // lea rsi, [rbx + QC_MLKEM_EK]
    add x1, x1, #2560
    add x2, x19, #65536    // lea rdx, [rbx + QC_MLKEM_DK]
    call mlkem768_keygen

    add x0, x19, #57344    // lea rdi, [rbx + QC_SCRATCH_BUF]
    mov w1, #64
    call mem_zero

// Derive Initial secrets from client's random DCID
    sub x28, x28, #16
    add x8, x19, #720    // lea rax, [rbx + QC_S_INIT + KS_IV]
    str x8, [x28]
    add x8, x19, #732    // lea rax, [rbx + QC_S_INIT + KS_HP]
    str x8, [x28, #8]
    add x0, x19, #48    // lea rdi, [rbx + QC_DCID]
    mov w1, #8
    add x2, x19, #608    // lea rdx, [rbx + QC_C_INIT + KS_KEY]
    add x3, x19, #640    // lea rcx, [rbx + QC_C_INIT + KS_IV]
    add x4, x19, #652    // lea r8,  [rbx + QC_C_INIT + KS_HP]
    add x5, x19, #688    // lea r9,  [rbx + QC_S_INIT + KS_KEY]
    call quic_derive_initial_secrets
    add x28, x28, #16
    mov w14, #1    // mov dword [rbx + QC_C_INIT + KS_VALID], 1
    str w14, [x19, #684]
    mov w14, #1    // mov dword [rbx + QC_S_INIT + KS_VALID], 1
    str w14, [x19, #764]

// Build TLS 1.3 ClientHello into QC_CH_BUF (with 4-byte handshake header)
    add x23, x19, #49152    // lea r14, [rbx + QC_CH_BUF]
    add x21, x23, #4    // body start
    mov w14, #3    // legacy_version 0x0303
    strb w14, [x21]
    mov w14, #3
    strb w14, [x21, #1]
    add x21, x21, #2

// 32-byte random
    mov x0, x21
    mov w1, #32
    mov w2, #0
    call sys_getrandom
    cmp x8, #32
    b.ne quic_connect.fail_free
    add x21, x21, #32

// RFC 9001 8.4: legacy_session_id MUST be empty (0) in QUIC
    strb wzr, [x21]
    add x21, x21, #1

// cipher_suites: TLS_AES_128_GCM_SHA256 (0x1301) + TLS_CHACHA20_POLY1305_SHA256 (0x1303)
    strb wzr, [x21]
    mov w14, #4
    strb w14, [x21, #1]
    mov w14, #19
    strb w14, [x21, #2]
    mov w14, #1
    strb w14, [x21, #3]
    mov w14, #19
    strb w14, [x21, #4]
    mov w14, #3
    strb w14, [x21, #5]
// compression methods: null
    mov w14, #1
    strb w14, [x21, #6]
    strb wzr, [x21, #7]
    add x21, x21, #8

// Reserve 2 bytes for extensions length
    mov x22, x21
    add x21, x21, #2

// Extension 0x0000: SNI (if non-empty and not IPv4 literal)
    add x0, x19, #352    // lea rdi, [rbx + QC_HOST]
    ldr w1, [x19, #92]    // mov esi, [rbx + QC_HOST_LEN]
    cbz w1, quic_connect.ch_no_sni
    call q_is_ipv4_literal
    cbnz w8, quic_connect.ch_no_sni
    ldr w3, [x19, #92]    // mov ecx, [rbx + QC_HOST_LEN]
    strh wzr, [x21]
    add w8, w3, #5
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x21, #2]
    add w8, w3, #3
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x21, #4]
    strb wzr, [x21, #6]
    mov w8, w3
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x21, #7]
    add x21, x21, #9
    str x3, [x28, #-8]!
    mov x0, x21
    add x1, x19, #352    // lea rsi, [rbx + QC_HOST]
    mov w2, w3
    call mem_copy
    ldr x3, [x28], #8
    add x21, x21, x3
quic_connect.ch_no_sni:

// Extension 0x0033: key_share: X25519MLKEM768 (0x11EC, 1216B) + x25519 (0x001D, 32B)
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
    add x1, x19, #65536    // lea rsi, [rbx + QC_MLKEM_EK]
    add x1, x1, #2560
    mov w2, #1184
    call mem_copy
    add x21, x21, #1184
    mov x0, x21
    add x1, x19, #1216    // lea rsi, [rbx + QC_CLIENT_PUB]
    mov w2, #32
    call mem_copy
    add x21, x21, #32
// Fallback x25519 (0x001D, 32B)
    strb wzr, [x21]
    mov w14, #29
    strb w14, [x21, #1]
    strb wzr, [x21, #2]
    mov w14, #32
    strb w14, [x21, #3]
    add x21, x21, #4
    mov x0, x21
    add x1, x19, #1216    // lea rsi, [rbx + QC_CLIENT_PUB]
    mov w2, #32
    call mem_copy
    add x21, x21, #32

// Static extensions (supported_versions, supported_groups, sig_algs, ALPN "h3")
    mov x0, x21
    adrp x1, q_ch_ext_static
    add x1, x1, :lo12:q_ch_ext_static
    mov w2, #44    // mov edx, Q_CH_EXT_STATIC_LEN
    call mem_copy
    add x21, x21, #44    // add r12, Q_CH_EXT_STATIC_LEN

// Extension 0x0039: quic_transport_parameters
    strb wzr, [x21]
    mov w14, #57
    strb w14, [x21, #1]
    mov w8, #50    // mov eax, Q_TP_STATIC_LEN + 10
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x21, #2]
    add x21, x21, #4
    mov x0, x21
    adrp x1, q_tp_static
    add x1, x1, :lo12:q_tp_static
    mov w2, #40    // mov edx, Q_TP_STATIC_LEN
    call mem_copy
    add x21, x21, #40    // add r12, Q_TP_STATIC_LEN
// 0x0f initial_source_connection_id (len 8 + scid[8])
    mov w14, #15
    strb w14, [x21]
    mov w14, #8
    strb w14, [x21, #1]
    ldr x8, [x19, #68]    // mov rax, [rbx + QC_SCID]
    str x8, [x21, #2]
    add x21, x21, #10

// Fill extensions length
    mov x8, x21
    sub x8, x8, x22
    sub x8, x8, #2
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x22]

// Fill 4-byte TLS Handshake header
    mov x8, x21
    sub x8, x8, x23
    str w8, [x19, #1600]    // mov [rbx + QC_CH_LEN], eax
    sub w8, w8, #4
    mov w14, #1    // ClientHello
    strb w14, [x23]
    strb wzr, [x23, #1]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x23, #2]

// Initialize SHA-256 transcript & hash ClientHello
    add x0, x19, #1376    // lea rdi, [rbx + QC_TRANSCRIPT]
    call sha256_init
    add x0, x19, #1376    // lea rdi, [rbx + QC_TRANSCRIPT]
    mov x1, x23
    ldr w2, [x19, #1600]    // mov edx, [rbx + QC_CH_LEN]
    call sha256_update

// Send Initial packet with ClientHello!
    mov x0, x19
    call quic_send_initial_ch
    cmp x8, #0
    b.mi quic_connect.fail_free
    str wzr, [x28, #36]    // retx_cnt = 0

// Handshake event loop until Server Finished verified + Client Finished sent
quic_connect.hs_loop:
    ldr w14, [x19, #1648]    // test dword [rbx + QC_HS_FLAGS], QHS_ERR
    tst w14, #0x20
    b.ne quic_connect.fail_free
    // cmp dword [rbx + QC_PEER_CLOSED], 0
    ldr w14, [x19, #24]
    cbnz w14, quic_connect.fail_free

// If Server Finished verified, send Initial ACK (if pending) + Client Finished & succeed!
    ldr w14, [x19, #1648]    // test dword [rbx + QC_HS_FLAGS], QHS_SFIN
    tst w14, #0x10
    b.ne quic_connect.hs_complete

// Check Retry triggered (QC_RETRY_DONE == 1 and not yet resent)
    ldr w14, [x19, #36]    // cmp dword [rbx + QC_RETRY_DONE], 1
    cmp w14, #1
    b.ne quic_connect.hs_poll
    mov w14, #2    // mov dword [rbx + QC_RETRY_DONE], 2
    str w14, [x19, #36]
    mov x0, x19
    call quic_send_initial_ch
    cmp x8, #0
    b.mi quic_connect.fail_free

quic_connect.hs_poll:
// Send any pending Initial/Handshake ACKs promptly
    mov x0, x19
    call quic_flush_acks

// Check deadline
    call sys_now_us
    ldr x15, [x28, #40]
    cmp x8, x15
    b.hs quic_connect.fail_free

    mov x0, x19
    mov w1, #200    // 200 ms poll timeout
    call quic_poll_recv
    cmp x8, #0
    b.mi quic_connect.fail_free
    b.gt quic_connect.hs_loop

// Timeout without packet: retransmit Initial if SH not yet received
    ldr w14, [x19, #1648]    // test dword [rbx + QC_HS_FLAGS], QHS_SH
    tst w14, #0x1
    b.ne quic_connect.hs_loop
    ldr w14, [x28, #36]
    add w14, w14, #1
    str w14, [x28, #36]
    ldr w14, [x28, #36]
    cmp w14, #2
    b.hi quic_connect.no_h3_cache_fail
    mov x0, x19
    call quic_send_initial_ch
    cmp x8, #0
    b.mi quic_connect.fail_free
    b quic_connect.hs_loop

quic_connect.no_h3_cache_fail:
// Remember this IP does not answer QUIC v1 so subresources skip UDP timeout
    adrp x16, g_quic_no_h3_idx
    ldr w8, [x16, :lo12:g_quic_no_h3_idx]
    and w8, w8, #0xf
    adrp x3, g_quic_no_h3_ips
    add x3, x3, :lo12:g_quic_no_h3_ips
    ldr w2, [x28, #16]
    str w2, [x3, x8, lsl #2]
    add w8, w8, #1
    and w8, w8, #0xf
    adrp x16, g_quic_no_h3_idx
    str w8, [x16, :lo12:g_quic_no_h3_idx]
    b quic_connect.fail_free

quic_connect.hs_complete:
// Flush Initial ACK if still needed, then send Client Finished in Handshake packet
    mov x0, x19
    call quic_flush_acks
    mov x0, x19
    call quic_send_client_fin
    cmp x8, #0
    b.mi quic_connect.fail_free
    mov w14, #1    // mov dword [rbx + QC_CFIN_SENT], 1
    str w14, [x19, #1604]
    mov w14, #2    // mov dword [rbx + QC_STATE], 2
    str w14, [x19, #4]

    call sys_now_us
    ldr x15, [x19, #1680]    // sub rax, [rbx + QC_HS_T0]
    sub x8, x8, x15
    str w8, [x19, #20]    // mov [rbx + QC_HS_US], eax

    mov x8, x19
    b quic_connect.ret

quic_connect.fail_free:
    mov x0, x19
    call quic_close
quic_connect.ret_null:
    mov w8, #0
quic_connect.ret:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// quic_stream_send(rdi=qconn, rsi=stream_id, rdx=data, rcx=len, r8d=fin) -> rax (0 ok, <0 err)
// Sends STREAM frames on stream_id (supports stream 0 & stream 2) over 1-RTT packets.
// ----------------------------------------------------------------------------
quic_stream_send:
    cbz x0, quic_stream_send.err_fast
    ldr w14, [x0, #4]    // cmp dword [rdi + QC_STATE], 2
    cmp w14, #2
    b.ne quic_stream_send.err_fast
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1288    // [0..1247] frame buf, [1248] stream_id, [1256] fin, [1264] off_ptr

    mov x19, x0    // qconn
    str x1, [x28, #1248]    // stream_id
    mov x21, x2    // data
    mov x22, x3    // rem len
    str w4, [x28, #1256]    // fin

// Select stream tx offset pointer
    add x8, x19, #1552    // lea rax, [rbx + QC_S0_TX_OFF]
    cbz x1, quic_stream_send.got_off
    add x8, x19, #1560    // lea rax, [rbx + QC_S2_TX_OFF]
quic_stream_send.got_off:
    str x8, [x28, #1264]

// If stream 0 & first write fits in 4 KB, save copy for potential retransmit
    cbnz x1, quic_stream_send.send_lp
    ldr x14, [x8]
    cbnz x14, quic_stream_send.send_lp
    cmp x22, #4096
    b.hi quic_stream_send.send_lp
    str w22, [x19, #1644]    // mov [rbx + QC_S0_SAVED_LEN], r13d
    str w4, [x19, #1588]    // mov [rbx + QC_S0_FIN_SENT], r8d
    cbz x22, quic_stream_send.send_lp
    add x0, x19, #53248    // lea rdi, [rbx + QC_S0_SAVED_BUF]
    mov x1, x21
    mov x2, x22
    call mem_copy

quic_stream_send.send_lp:
// Chunk size <= 1100 bytes so 1-RTT packet stays <= 1200 bytes
    mov x23, x22
    cmp x23, #1100
    b.ls quic_stream_send.chunk_ok
    mov w23, #1100
quic_stream_send.chunk_ok:
    mov x24, x28    // frame cursor
// Piggyback 1-RTT ACK if needed
    add x1, x19, #1152    // lea rsi, [rbx + QC_PN_APP]
    // cmp dword [rsi + PN_ACK_NEEDED], 0
    ldr w14, [x1, #24]
    cbz w14, quic_stream_send.mk_st
    mov x0, x24
    call quic_write_ack_frame
    add x24, x24, x8

quic_stream_send.mk_st:
// STREAM frame type: 0x0a (LEN=1) | (OFF=0x04 if off>0) | (FIN=0x01 if last chunk & fin)
    ldr x4, [x28, #1264]
    ldr x5, [x4]    // cur tx offset
    mov w14, #10
    bfi x8, x14, #0, #8
    cbz x5, quic_stream_send.no_off_bit
    orr w14, w8, #0x4
    bfi x8, x14, #0, #8
quic_stream_send.no_off_bit:
    cmp x23, x22
    b.lo quic_stream_send.no_fin_bit
    ldr w14, [x28, #1256]
    cbz w14, quic_stream_send.no_fin_bit
    orr w14, w8, #0x1
    bfi x8, x14, #0, #8
quic_stream_send.no_fin_bit:
    strb w8, [x24]
    add x24, x24, #1

// Stream ID varint
    mov x0, x24
    ldr x1, [x28, #1248]
    call quic_varint_encode
    add x24, x24, x8

// Offset varint (if > 0)
    ldr x4, [x28, #1264]
    ldr x5, [x4]
    cbz x5, quic_stream_send.emit_slen
    mov x0, x24
    mov x1, x5
    call quic_varint_encode
    add x24, x24, x8

quic_stream_send.emit_slen:
// Length varint
    mov x0, x24
    mov x1, x23
    call quic_varint_encode
    add x24, x24, x8

// Copy data chunk
    cbz x23, quic_stream_send.do_tx
    mov x0, x24
    mov x1, x21
    mov x2, x23
    call mem_copy
    add x24, x24, x23

quic_stream_send.do_tx:
    mov x0, x19
    mov w1, #2    // space 2 = 1-RTT
    mov x2, x28
    mov x3, x24
    sub x3, x3, x28
    mov w4, #0
    call quic_send_packet
    cmp x8, #0
    b.mi quic_stream_send.err

    ldr x4, [x28, #1264]
    ldr x14, [x4]
    add x14, x14, x23
    str x14, [x4]
    add x21, x21, x23
    sub x22, x22, x23
    cbnz x22, quic_stream_send.send_lp

    mov w8, #0
    b quic_stream_send.ret
quic_stream_send.err:
    mov x8, #-1
quic_stream_send.ret:
    add x28, x28, #1288
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
quic_stream_send.err_fast:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// quic_stream_recv(rdi=qconn, rsi=stream_id, rdx=buf, rcx=max_len, r8=fin_out_ptr)
// -> rax = bytes read (>0), 0 on FIN, <0 on error/timeout.
// ----------------------------------------------------------------------------
quic_stream_recv:
    cbz x0, quic_stream_recv.err_fast
    ldr w14, [x0, #4]    // cmp dword [rdi + QC_STATE], 2
    cmp w14, #2
    b.ne quic_stream_recv.err_fast
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [0]=deadline_us, [8]=idle_polls

    mov x19, x0    // qconn
    mov x21, x2    // buf
    mov x22, x3    // max_len
    mov x23, x4    // fin_out_ptr
    cbz x23, quic_stream_recv.no_fin_clr
    str wzr, [x23]
quic_stream_recv.no_fin_clr:
    call sys_now_us
    add x8, x8, #5996544    // 6s receive timeout
    add x8, x8, #3456
    str x8, [x28]
    str wzr, [x28, #8]

quic_stream_recv.loop:
// Check if contiguous unread bytes are ready in stream 0 reassembler
    ldr x8, [x19, #2296]    // mov rax, [rbx + QC_REASM_S0 + RS_CONTIG_END]
    ldr x3, [x19, #2288]    // mov rcx, [rbx + QC_REASM_S0 + RS_READ_POS]
    sub x8, x8, x3
    cbnz x8, quic_stream_recv.deliver

// Check if FIN reached
    ldr x2, [x19, #2304]    // mov rdx, [rbx + QC_REASM_S0 + RS_FIN_OFF]
    cmp x2, #0
    b.mi quic_stream_recv.chk_closed
    cmp x3, x2
    b.lo quic_stream_recv.chk_closed
    cbz x23, quic_stream_recv.ret_fin
    mov w14, #1
    str w14, [x23]
quic_stream_recv.ret_fin:
    mov w8, #0
    b quic_stream_recv.ret

quic_stream_recv.chk_closed:
    // cmp dword [rbx + QC_S0_RESET], 0
    ldr w14, [x19, #1672]
    cbnz w14, quic_stream_recv.err
    // cmp dword [rbx + QC_PEER_CLOSED], 0
    ldr w14, [x19, #24]
    cbnz w14, quic_stream_recv.err

// Flush pending ACKs / flow control updates
    mov x0, x19
    call quic_flush_acks

// Check deadline
    call sys_now_us
    ldr x15, [x28]
    cmp x8, x15
    b.hs quic_stream_recv.err

    mov x0, x19
    mov w1, #250
    call quic_poll_recv
    cmp x8, #0
    b.mi quic_stream_recv.err
    b.gt quic_stream_recv.loop

// Timeout tick: if no 1-RTT response yet, retransmit Client Finished + Stream 0 request
    ldr w14, [x28, #8]
    add w14, w14, #1
    str w14, [x28, #8]
    // cmp dword [rbx + QC_GOT_1RTT_DATA], 0
    ldr w14, [x19, #1676]
    cbnz w14, quic_stream_recv.loop
    ldr w14, [x19, #2664]    // cmp dword [rbx + QC_S0_RETX_CNT], 2
    cmp w14, #2
    b.hs quic_stream_recv.loop
    ldr w14, [x28, #8]
    cmp w14, #2
    b.lo quic_stream_recv.loop
    str wzr, [x28, #8]
    ldr w14, [x19, #2664]    // inc dword [rbx + QC_S0_RETX_CNT]
    add w14, w14, #1
    str w14, [x19, #2664]
// Retransmit Client Finished (in case server lost it)
    mov x0, x19
    call quic_send_client_fin
// Retransmit Stream 0 request from offset 0
    ldr w3, [x19, #1644]    // mov ecx, [rbx + QC_S0_SAVED_LEN]
    cbz w3, quic_stream_recv.loop
    str xzr, [x19, #1552]    // mov qword [rbx + QC_S0_TX_OFF], 0
    mov x0, x19
    mov w1, #0
    add x2, x19, #53248    // lea rdx, [rbx + QC_S0_SAVED_BUF]
    ldr w4, [x19, #1588]    // mov r8d, [rbx + QC_S0_FIN_SENT]
    call quic_stream_send
    b quic_stream_recv.loop

quic_stream_recv.deliver:
// Copy min(avail, max_len) bytes to caller
    mov x24, x8
    cmp x24, x22
    b.ls quic_stream_recv.take_ok
    mov x24, x22
quic_stream_recv.take_ok:
    mov x0, x21
    ldr x1, [x19, #2272]    // mov rsi, [rbx + QC_REASM_S0 + RS_BUF_PTR]
    ldr x15, [x19, #2288]    // add rsi, [rbx + QC_REASM_S0 + RS_READ_POS]
    add x1, x1, x15
    mov x2, x24
    call mem_copy

    ldr x14, [x19, #2288]    // add [rbx + QC_REASM_S0 + RS_READ_POS], r15
    add x14, x14, x24
    str x14, [x19, #2288]
// Check if we just consumed through FIN
    ldr x2, [x19, #2304]    // mov rdx, [rbx + QC_REASM_S0 + RS_FIN_OFF]
    cmp x2, #0
    b.mi quic_stream_recv.deliver_ret
    ldr x14, [x19, #2288]    // cmp [rbx + QC_REASM_S0 + RS_READ_POS], rdx
    cmp x14, x2
    b.lo quic_stream_recv.deliver_ret
    cbz x23, quic_stream_recv.deliver_ret
    mov w14, #1
    str w14, [x23]
quic_stream_recv.deliver_ret:
// Flush ACK promptly if needed
    mov x0, x19
    call quic_flush_acks
    mov x8, x24
    b quic_stream_recv.ret

quic_stream_recv.err:
    mov x8, #-1
quic_stream_recv.ret:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
quic_stream_recv.err_fast:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// quic_is_cert_verified(rdi=qconn) -> eax
// ----------------------------------------------------------------------------
quic_is_cert_verified:
    mov w8, #0
    cbz x0, quic_is_cert_verified.done
    ldr w8, [x0, #16]    // mov eax, [rdi + QC_CERT_VERIFIED]
quic_is_cert_verified.done:
    return

// ----------------------------------------------------------------------------
// quic_is_pq(rdi=qconn) -> eax
// ----------------------------------------------------------------------------
quic_is_pq:
    mov w8, #0
    cbz x0, quic_is_pq.done
    ldr w8, [x0, #2668]    // mov eax, [rdi + QC_USED_PQ]
quic_is_pq.done:
    return

// ----------------------------------------------------------------------------
// quic_get_hs_us(rdi=qconn) -> eax
// ----------------------------------------------------------------------------
quic_get_hs_us:
    mov w8, #0
    cbz x0, quic_get_hs_us.done
    ldr w8, [x0, #20]    // mov eax, [rdi + QC_HS_US]
quic_get_hs_us.done:
    return

// ----------------------------------------------------------------------------
// quic_close(rdi=qconn)
// Sends best-effort CONNECTION_CLOSE, closes UDP fd, frees buffers & wipes keys.
// ----------------------------------------------------------------------------
quic_close:
    cbz x0, quic_close.done
    str x19, [x28, #-8]!
    sub x28, x28, #16
    mov x19, x0

// Best-effort 1-RTT CONNECTION_CLOSE (0x1c, err=0, frame=0, reason=0)
    ldr w14, [x19, #4]    // cmp dword [rbx + QC_STATE], 2
    cmp w14, #2
    b.ne quic_close.close_fd
    mov w14, #28
    str w14, [x28]
    mov x0, x19
    mov w1, #2
    mov x2, x28
    mov w3, #4
    mov w4, #0
    call quic_send_packet

quic_close.close_fd:
    ldr w0, [x19]    // mov edi, [rbx + QC_FD]
    cmp w0, #0
    b.mi quic_close.free_s0
    call sys_close
    mov w14, #-1    // mov dword [rbx + QC_FD], -1
    str w14, [x19]

quic_close.free_s0:
    ldr x0, [x19, #2272]    // mov rdi, [rbx + QC_REASM_S0 + RS_BUF_PTR]
    ldr x1, [x19, #2280]    // mov rsi, [rbx + QC_REASM_S0 + RS_BUF_CAP]
    cbz x0, quic_close.free_qc
    call mem_free_pages

quic_close.free_qc:
// Wipe key material (X25519/TLS keys + ML-KEM dk) & free 96 KB QuicConn
    mov x0, x19
    mov w1, #1600
    call mem_zero
    add x0, x19, #65536    // lea rdi, [rbx + QC_MLKEM_DK]
    mov w1, #2400
    call mem_zero
    mov x0, x19
    mov w1, #0x18000    // mov esi, QUIC_ALLOC_SIZE
    call mem_free_pages

    add x28, x28, #16
    ldr x19, [x28], #8
quic_close.done:
    return

