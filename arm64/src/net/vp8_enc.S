// Translated from src/net/vp8_enc.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/vp8_enc.asm - Pure x86-64 NASM RFC 6386 VP8 Keyframe Encoder
// Implements:
//   - BT.601 studio-swing BGRA -> YUV420 converter with edge padding
//   - RFC 6386 Section 7.2 Boolean Arithmetic Range Encoder with carry propagation
//   - Closed-loop 16x16 Y & 8x8 UV Intra Prediction (DC, V, H, TM) with SAD selection
//   - Exact RFC 6386 Forward/Inverse 4x4 DCT & 4x4 Walsh-Hadamard Transform (Y2)
//   - Quantization, Zigzag Scan, RFC 6386 Section 13.2 Token Encoding (default probs)
//   - Animated Virtual Camera Test Pattern Generator (vp8_enc_test_pattern)
// Zero C, zero libc, zero libvpx, zero external libraries. System V AMD64 ABI.

// ============================================================================
// Constants & Struct Layouts
// ============================================================================

// Default quantizer index = 10 (y1_dc=13, y1_ac=14, y2_dc=26, y2_ac=21, uv_dc=13, uv_ac=14)

// Intra prediction modes (RFC 6386 Section 11)

// BoolEnc struct (48 bytes)

// Vp8EncCtx struct (2048 bytes at base of single mmap slab)

// ============================================================================
// Read-only RFC 6386 Probability & Scan Tables
// ============================================================================
.section .rodata, "a", %progbits
.balign 16
.balign 16

vp8e_zigzag:
    .byte 0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15

vp8e_coeff_bands:
    .byte 0, 1, 2, 3, 6, 4, 5, 6, 6, 6, 6, 6, 6, 6, 6, 7

// Extra-bit probability tables for token categories 1..6 (0-terminated)
vp8e_pcat1:
    .byte 159, 0
vp8e_pcat2:
    .byte 165, 145, 0
vp8e_pcat3:
    .byte 173, 148, 140, 0
vp8e_pcat4:
    .byte 176, 155, 140, 135, 0
vp8e_pcat5:
    .byte 180, 157, 141, 134, 130, 0
vp8e_pcat6:
    .byte 254, 254, 243, 230, 196, 177, 153, 140, 133, 130, 129, 0

// Default coefficient probabilities [4][8][3][11] = 1056 bytes (RFC 6386 Section 13.4)
vp8e_default_coeff_probs:
    .byte 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 253, 136, 254, 255, 228, 219, 128, 128, 128, 128, 128
    .byte 189, 129, 242, 255, 227, 213, 255, 219, 128, 128, 128
    .byte 106, 126, 227, 252, 214, 209, 255, 255, 128, 128, 128
    .byte 1, 98, 248, 255, 236, 226, 255, 255, 128, 128, 128
    .byte 181, 133, 238, 254, 221, 234, 255, 154, 128, 128, 128
    .byte 78, 134, 202, 247, 198, 180, 255, 219, 128, 128, 128
    .byte 1, 185, 249, 255, 243, 255, 128, 128, 128, 128, 128
    .byte 184, 150, 247, 255, 236, 224, 128, 128, 128, 128, 128
    .byte 77, 110, 216, 255, 236, 230, 128, 128, 128, 128, 128
    .byte 1, 101, 251, 255, 241, 255, 128, 128, 128, 128, 128
    .byte 170, 139, 241, 252, 236, 209, 255, 255, 128, 128, 128
    .byte 37, 116, 196, 243, 228, 255, 255, 255, 128, 128, 128
    .byte 1, 204, 254, 255, 245, 255, 128, 128, 128, 128, 128
    .byte 207, 160, 250, 255, 238, 128, 128, 128, 128, 128, 128
    .byte 102, 103, 231, 255, 211, 171, 128, 128, 128, 128, 128
    .byte 1, 152, 252, 255, 240, 255, 128, 128, 128, 128, 128
    .byte 177, 135, 243, 255, 234, 225, 128, 128, 128, 128, 128
    .byte 80, 129, 211, 255, 194, 224, 128, 128, 128, 128, 128
    .byte 1, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 246, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 255, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 198, 35, 237, 223, 193, 187, 162, 160, 145, 155, 62
    .byte 131, 45, 198, 221, 172, 176, 220, 157, 252, 221, 1
    .byte 68, 47, 146, 208, 149, 167, 221, 162, 255, 223, 128
    .byte 1, 149, 241, 255, 221, 224, 255, 255, 128, 128, 128
    .byte 184, 141, 234, 253, 222, 220, 255, 199, 128, 128, 128
    .byte 81, 99, 181, 242, 176, 190, 249, 202, 255, 255, 128
    .byte 1, 129, 232, 253, 214, 197, 242, 196, 255, 255, 128
    .byte 99, 121, 210, 250, 201, 198, 255, 202, 128, 128, 128
    .byte 23, 91, 163, 242, 170, 187, 247, 210, 255, 255, 128
    .byte 1, 200, 246, 255, 234, 255, 128, 128, 128, 128, 128
    .byte 109, 178, 241, 255, 231, 245, 255, 255, 128, 128, 128
    .byte 44, 130, 201, 253, 205, 192, 255, 255, 128, 128, 128
    .byte 1, 132, 239, 251, 219, 209, 255, 165, 128, 128, 128
    .byte 94, 136, 225, 251, 218, 190, 255, 255, 128, 128, 128
    .byte 22, 100, 174, 245, 186, 161, 255, 199, 128, 128, 128
    .byte 1, 182, 249, 255, 232, 235, 128, 128, 128, 128, 128
    .byte 124, 143, 241, 255, 227, 234, 128, 128, 128, 128, 128
    .byte 35, 77, 181, 251, 193, 211, 255, 205, 128, 128, 128
    .byte 1, 157, 247, 255, 236, 231, 255, 255, 128, 128, 128
    .byte 121, 141, 235, 255, 225, 227, 255, 255, 128, 128, 128
    .byte 45, 99, 188, 251, 195, 217, 255, 224, 128, 128, 128
    .byte 1, 1, 251, 255, 213, 255, 128, 128, 128, 128, 128
    .byte 203, 1, 248, 255, 255, 128, 128, 128, 128, 128, 128
    .byte 137, 1, 177, 255, 224, 255, 128, 128, 128, 128, 128
    .byte 253, 9, 248, 251, 207, 208, 255, 192, 128, 128, 128
    .byte 175, 13, 224, 243, 193, 185, 249, 198, 255, 255, 128
    .byte 73, 17, 171, 221, 161, 179, 236, 167, 255, 234, 128
    .byte 1, 95, 247, 253, 212, 183, 255, 255, 128, 128, 128
    .byte 239, 90, 244, 250, 211, 209, 255, 255, 128, 128, 128
    .byte 155, 77, 195, 248, 188, 195, 255, 255, 128, 128, 128
    .byte 1, 24, 239, 251, 218, 219, 255, 205, 128, 128, 128
    .byte 201, 51, 219, 255, 196, 186, 128, 128, 128, 128, 128
    .byte 69, 46, 190, 239, 201, 218, 255, 228, 128, 128, 128
    .byte 1, 191, 251, 255, 255, 128, 128, 128, 128, 128, 128
    .byte 223, 165, 249, 255, 213, 255, 128, 128, 128, 128, 128
    .byte 141, 124, 248, 255, 255, 128, 128, 128, 128, 128, 128
    .byte 1, 16, 248, 255, 255, 128, 128, 128, 128, 128, 128
    .byte 190, 36, 230, 255, 236, 255, 128, 128, 128, 128, 128
    .byte 149, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 1, 226, 255, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 247, 192, 255, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 240, 128, 255, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 1, 134, 252, 255, 255, 128, 128, 128, 128, 128, 128
    .byte 213, 62, 250, 255, 255, 128, 128, 128, 128, 128, 128
    .byte 55, 93, 255, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 202, 24, 213, 235, 186, 191, 220, 160, 240, 175, 255
    .byte 126, 38, 182, 232, 169, 184, 228, 174, 255, 187, 128
    .byte 61, 46, 138, 219, 151, 178, 240, 170, 255, 216, 128
    .byte 1, 112, 230, 250, 199, 191, 247, 159, 255, 255, 128
    .byte 166, 109, 228, 252, 211, 215, 255, 174, 128, 128, 128
    .byte 39, 77, 162, 232, 172, 180, 245, 178, 255, 255, 128
    .byte 1, 52, 220, 246, 198, 199, 249, 220, 255, 255, 128
    .byte 124, 74, 191, 243, 183, 193, 250, 221, 255, 255, 128
    .byte 24, 71, 130, 219, 154, 170, 243, 182, 255, 255, 128
    .byte 1, 182, 225, 249, 219, 240, 255, 224, 128, 128, 128
    .byte 149, 150, 226, 252, 216, 205, 255, 171, 128, 128, 128
    .byte 28, 108, 170, 242, 183, 194, 254, 223, 255, 255, 128
    .byte 1, 81, 230, 252, 204, 203, 255, 192, 128, 128, 128
    .byte 123, 102, 209, 247, 188, 196, 255, 233, 128, 128, 128
    .byte 20, 95, 153, 243, 164, 173, 255, 203, 128, 128, 128
    .byte 1, 222, 248, 255, 216, 213, 128, 128, 128, 128, 128
    .byte 168, 175, 246, 252, 235, 205, 255, 255, 128, 128, 128
    .byte 47, 116, 215, 255, 211, 212, 255, 255, 128, 128, 128
    .byte 1, 121, 236, 253, 212, 214, 255, 255, 128, 128, 128
    .byte 141, 84, 213, 252, 201, 202, 255, 219, 128, 128, 128
    .byte 42, 80, 160, 240, 162, 185, 255, 205, 128, 128, 128
    .byte 1, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 244, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128
    .byte 238, 1, 255, 128, 128, 128, 128, 128, 128, 128, 128

vp8e_coeff_update_probs:
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 176, 246, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 223, 241, 252, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 249, 253, 253, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 244, 252, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 234, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 253, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 246, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 239, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 254, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 248, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 251, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 251, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 254, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 254, 253, 255, 254, 255, 255, 255, 255, 255, 255
    .byte 250, 255, 254, 255, 254, 255, 255, 255, 255, 255, 255
    .byte 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 217, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 225, 252, 241, 253, 255, 255, 254, 255, 255, 255, 255
    .byte 234, 250, 241, 250, 253, 255, 253, 254, 255, 255, 255
    .byte 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 223, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 238, 253, 254, 254, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 248, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 249, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 253, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 247, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 252, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 253, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 254, 253, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 250, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 186, 251, 250, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 234, 251, 244, 254, 255, 255, 255, 255, 255, 255, 255
    .byte 251, 251, 243, 253, 254, 255, 254, 255, 255, 255, 255
    .byte 255, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 236, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 251, 253, 253, 254, 254, 255, 255, 255, 255, 255, 255
    .byte 255, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 254, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 248, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 250, 254, 252, 254, 255, 255, 255, 255, 255, 255, 255
    .byte 248, 254, 249, 253, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 253, 253, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 246, 253, 253, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 252, 254, 251, 254, 254, 255, 255, 255, 255, 255, 255
    .byte 255, 254, 252, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 248, 254, 253, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 253, 255, 254, 254, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 251, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 245, 251, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 253, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 251, 253, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 252, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 252, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 249, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 253, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 250, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    .byte 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255

// Color bar palette (BGRA) for virtual camera test pattern
vp8e_bars_bgra:
    .word 0xffe8e8e8, 0xffe8d820, 0xff20d8d8, 0xff28d040
    .word 0xffd830d8, 0xffe03030, 0xff3050e8, 0xff182030

.section .text, "ax", %progbits
.balign 16

.global vp8_encode_keyframe
.global vp8_enc_test_pattern

// ============================================================================
// SECTION 1: Boolean Arithmetic Range Encoder (RFC 6386 Section 7.2)
// ============================================================================

// vp8e_bool_init(rdi=be, rsi=buf, rdx=cap)
vp8e_bool_init:
    str x1, [x0]    // mov [rdi + BE_BUF], rsi
    str xzr, [x0, #8]    // mov qword [rdi + BE_POS], 0
    str x2, [x0, #16]    // mov [rdi + BE_CAP], rdx
    str wzr, [x0, #24]    // mov dword [rdi + BE_LOW], 0
    mov w14, #255    // mov dword [rdi + BE_RANGE], 255
    str w14, [x0, #28]
    mov w14, #-24    // mov dword [rdi + BE_COUNT], -24
    str w14, [x0, #32]
    str wzr, [x0, #36]    // mov dword [rdi + BE_ERR], 0
    return

// vp8e_write_bool(rdi=be, esi=bit(0|1), edx=prob(1..255))
vp8e_write_bool:
    ldr w4, [x0, #28]    // mov r8d, [rdi + BE_RANGE]
    ldr w5, [x0, #24]    // mov r9d, [rdi + BE_LOW]
    ldr w9, [x0, #32]    // mov r10d, [rdi + BE_COUNT]

    sub w8, w4, #1
    mul w8, w2, w8
    lsr w8, w8, #8
    add w8, w8, #1    // split = 1 + (((range - 1) * prob) >> 8)

    cbz w1, vp8e_write_bool.bit_zero
    add w5, w5, w8    // low += split
    sub w4, w4, w8    // range -= split
    b vp8e_write_bool.renorm
vp8e_write_bool.bit_zero:
    mov w4, w8    // range = split

vp8e_write_bool.renorm:
    cmp w4, #128
    b.hs vp8e_write_bool.done
    lsl w4, w4, #1

// Check carry out of bit 31 before shifting low left
    tst w5, #0x80000000
    b.eq vp8e_write_bool.no_carry
    ldr x3, [x0, #8]    // mov rcx, [rdi + BE_POS]
    ldr x10, [x0]    // mov r11, [rdi + BE_BUF]
vp8e_write_bool.carry_lp:
    cbz x3, vp8e_write_bool.no_carry
    sub x3, x3, #1
    ldrb w14, [x10, x3]
    cmp w14, #255
    b.ne vp8e_write_bool.carry_inc
    strb wzr, [x10, x3]
    b vp8e_write_bool.carry_lp
vp8e_write_bool.carry_inc:
    ldrb w14, [x10, x3]
    add w14, w14, #1
    strb w14, [x10, x3]

vp8e_write_bool.no_carry:
    lsl w5, w5, #1
    adds w9, w9, #1
    b.ne vp8e_write_bool.renorm

// count == 0: emit top byte (r9d >> 24), reset count = -8, mask low &= 0xFFFFFF
    mov w9, #-8
    ldr x3, [x0, #8]    // mov rcx, [rdi + BE_POS]
    ldr x15, [x0, #16]    // cmp rcx, [rdi + BE_CAP]
    cmp x3, x15
    b.hs vp8e_write_bool.ovf
    ldr x10, [x0]    // mov r11, [rdi + BE_BUF]
    mov w8, w5
    lsr w8, w8, #24
    strb w8, [x10, x3]
    add x3, x3, #1
    str x3, [x0, #8]    // mov [rdi + BE_POS], rcx
    and w5, w5, #0xffffff
    b vp8e_write_bool.renorm
vp8e_write_bool.ovf:
    mov w14, #1    // mov dword [rdi + BE_ERR], 1
    str w14, [x0, #36]
    and w5, w5, #0xffffff
    b vp8e_write_bool.renorm

vp8e_write_bool.done:
    str w4, [x0, #28]    // mov [rdi + BE_RANGE], r8d
    str w5, [x0, #24]    // mov [rdi + BE_LOW], r9d
    str w9, [x0, #32]    // mov [rdi + BE_COUNT], r10d
    return

// vp8e_write_lit(rdi=be, esi=val, edx=num_bits)
vp8e_write_lit:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov w22, w2
vp8e_write_lit.lp:
    cmp w22, #0
    b.le vp8e_write_lit.done
    sub w22, w22, #1
    mov w1, w21
    mov w3, w22
    lsr w1, w1, w3
    and w1, w1, #0x1
    mov x0, x19
    mov w2, #128
    call vp8e_write_bool
    b vp8e_write_lit.lp
vp8e_write_lit.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vp8e_flush_bool(rdi=be)
vp8e_flush_bool:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, #32
vp8e_flush_bool.lp:
    mov x0, x19
    mov w1, #0
    mov w2, #128
    call vp8e_write_bool
    subs w21, w21, #1
    b.ne vp8e_flush_bool.lp
    ldp x21, x19, [x28], #16
    return

// vp8e_write_cat(rdi=be, esi=extra_val, rdx=pcat_ptr, ecx=nbits)
vp8e_write_cat:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov w23, w3
vp8e_write_cat.lp:
    cmp w23, #0
    b.le vp8e_write_cat.done
    sub w23, w23, #1
    mov w1, w21
    mov w3, w23
    lsr w1, w1, w3
    and w1, w1, #0x1
    ldrb w2, [x22]
    add x22, x22, #1
    mov x0, x19
    call vp8e_write_bool
    b vp8e_write_cat.lp
vp8e_write_cat.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// SECTION 2: Forward/Inverse 4x4 WHT & 4x4 DCT (RFC 6386 Section 14)
// ============================================================================

// vp8e_wht4x4(rdi=in_i32_16, rsi=out_i32_16, edx=is_inv)
// Unified 4x4 Walsh-Hadamard: forward (edx=0: round+sar 1) or inverse (edx=1: +3, sar 3).
vp8e_wht4x4:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // tmp[16] (64B) + align
    mov w19, w2    // is_inv

// Column pass (c = 0..3)
    mov w3, #0
vp8e_wht4x4.col:
    cmp w3, #4
    b.hs vp8e_wht4x4.row_init
    ldr w4, [x0, x3, lsl #2]
    add x16, x0, x3, lsl #2
    ldr w5, [x16, #16]
    add x16, x0, x3, lsl #2
    ldr w9, [x16, #32]
    add x16, x0, x3, lsl #2
    ldr w10, [x16, #48]

    add w8, w4, w10    // a = ip[0] + ip[12]
    add w2, w5, w9    // b = ip[4] + ip[8]
    mov w21, w5
    sub w21, w21, w9    // c = ip[4] - ip[8]
    mov w22, w4
    sub w22, w22, w10    // d = ip[0] - ip[12]

    add w23, w8, w2
    str w23, [x28, x3, lsl #2]
    add w23, w21, w22
    add x16, x28, x3, lsl #2
    str w23, [x16, #16]
    mov w23, w8
    sub w23, w23, w2
    add x16, x28, x3, lsl #2
    str w23, [x16, #32]
    mov w23, w22
    sub w23, w23, w21
    add x16, x28, x3, lsl #2
    str w23, [x16, #48]
    add w3, w3, #1
    b vp8e_wht4x4.col

vp8e_wht4x4.row_init:
    mov w3, #0
vp8e_wht4x4.row:
    cmp w3, #4
    b.hs vp8e_wht4x4.done
    mov w8, w3
    lsl w8, w8, #4
    ldr w4, [x28, x8]
    add x16, x28, x8
    ldr w5, [x16, #4]
    add x16, x28, x8
    ldr w9, [x16, #8]
    add x16, x28, x8
    ldr w10, [x16, #12]

    add w24, w4, w10    // a
    add w2, w5, w9    // b
    mov w21, w5
    sub w21, w21, w9    // c
    mov w22, w4
    sub w22, w22, w10    // d

    cbnz w19, vp8e_wht4x4.row_inv

// Forward WHT: divide by 2 (round toward zero: (v + (v < 0 ? 1 : 0)) >> 1)
    add w23, w24, w2
    mov w4, w23
    lsr w4, w4, #31
    add w23, w23, w4
    asr w23, w23, #1
    str w23, [x1, x8]

    add w23, w21, w22
    mov w4, w23
    lsr w4, w4, #31
    add w23, w23, w4
    asr w23, w23, #1
    add x16, x1, x8
    str w23, [x16, #4]

    mov w23, w24
    sub w23, w23, w2
    mov w4, w23
    lsr w4, w4, #31
    add w23, w23, w4
    asr w23, w23, #1
    add x16, x1, x8
    str w23, [x16, #8]

    mov w23, w22
    sub w23, w23, w21
    mov w4, w23
    lsr w4, w4, #31
    add w23, w23, w4
    asr w23, w23, #1
    add x16, x1, x8
    str w23, [x16, #12]
    b vp8e_wht4x4.row_next

vp8e_wht4x4.row_inv:
// Exact RFC 6386 IWHT: (val + 3) >> 3
    add w23, w24, w2
    add w23, w23, #3
    asr w23, w23, #3
    str w23, [x1, x8]

    add w23, w21, w22
    add w23, w23, #3
    asr w23, w23, #3
    add x16, x1, x8
    str w23, [x16, #4]

    mov w23, w24
    sub w23, w23, w2
    add w23, w23, #3
    asr w23, w23, #3
    add x16, x1, x8
    str w23, [x16, #8]

    mov w23, w22
    sub w23, w23, w21
    add w23, w23, #3
    asr w23, w23, #3
    add x16, x1, x8
    str w23, [x16, #12]

vp8e_wht4x4.row_next:
    add w3, w3, #1
    b vp8e_wht4x4.row

vp8e_wht4x4.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vp8e_fdct4x4(rdi=src_u8, esi=src_stride, rdx=pred_u8, ecx=pred_stride, r8=out_i32_16)
// Computes 4x4 residual (src - pred) and exact VP8 Forward 4x4 DCT into out_i32_16.
vp8e_fdct4x4:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #72    // tmp[16] (64B) + align (6 pushes+ret=56, +72=128)

    sxtw x19, w1    // src_stride
    sxtw x20, w3    // pred_stride
    mov x24, x4    // out_i32_16

// Pass 1: rows (r = 0..3)
    mov w3, #0
vp8e_fdct4x4.row:
    cmp w3, #4
    b.hs vp8e_fdct4x4.col_init
    ldrb w4, [x0]
    ldrb w8, [x2]
    sub w4, w4, w8    // d0
    ldrb w5, [x0, #1]
    ldrb w8, [x2, #1]
    sub w5, w5, w8    // d1
    ldrb w9, [x0, #2]
    ldrb w8, [x2, #2]
    sub w9, w9, w8    // d2
    ldrb w10, [x0, #3]
    ldrb w8, [x2, #3]
    sub w10, w10, w8    // d3

    add w21, w4, w10
    lsl w21, w21, #3    // a1 = (d0 + d3) * 8
    add w22, w5, w9
    lsl w22, w22, #3    // b1 = (d1 + d2) * 8
    mov w23, w5
    sub w23, w23, w9
    lsl w23, w23, #3    // c1 = (d1 - d2) * 8
    sub w4, w4, w10
    lsl w4, w4, #3    // d1 = (d0 - d3) * 8

    mov w8, w3
    lsl w8, w8, #4
    add w5, w21, w22
    str w5, [x28, x8]    // tmp[0] = a1 + b1
    mov w5, w21
    sub w5, w5, w22
    add x16, x28, x8    // tmp[2] = a1 - b1
    str w5, [x16, #8]

// tmp[1] = (c1 * 2217 + d1 * 5352 + 14500) >> 12
    mov w13, #2217
    mul w5, w23, w13
    mov w13, #5352
    mul w9, w4, w13
    add w5, w5, w9
    add w5, w5, #12288
    add w5, w5, #2212
    asr w5, w5, #12
    add x16, x28, x8
    str w5, [x16, #4]

// tmp[3] = (d1 * 2217 - c1 * 5352 + 7500) >> 12
    mov w13, #2217
    mul w5, w4, w13
    mov w13, #5352
    mul w9, w23, w13
    sub w5, w5, w9
    add w5, w5, #4096
    add w5, w5, #3404
    asr w5, w5, #12
    add x16, x28, x8
    str w5, [x16, #12]

    add x0, x0, x19
    add x2, x2, x20
    add w3, w3, #1
    b vp8e_fdct4x4.row

vp8e_fdct4x4.col_init:
    mov w3, #0
vp8e_fdct4x4.col:
    cmp w3, #4
    b.hs vp8e_fdct4x4.done
    ldr w4, [x28, x3, lsl #2]
    add x16, x28, x3, lsl #2
    ldr w5, [x16, #16]
    add x16, x28, x3, lsl #2
    ldr w9, [x16, #32]
    add x16, x28, x3, lsl #2
    ldr w10, [x16, #48]

    add w21, w4, w10    // a1 = t[0] + t[12]
    add w22, w5, w9    // b1 = t[4] + t[8]
    mov w23, w5
    sub w23, w23, w9    // c1 = t[4] - t[8]
    sub w4, w4, w10    // d1 = t[0] - t[12]

    add w8, w21, w22
    add w8, w8, #7
    asr w8, w8, #4
    str w8, [x24, x3, lsl #2]

    mov w8, w21
    sub w8, w8, w22
    add w8, w8, #7
    asr w8, w8, #4
    add x16, x24, x3, lsl #2
    str w8, [x16, #32]

// out[4] = ((c1 * 2217 + d1 * 5352 + 12000) >> 16) + (d1 != 0)
    mov w13, #2217
    mul w8, w23, w13
    mov w13, #5352
    mul w2, w4, w13
    add w8, w8, w2
    add w8, w8, #8192
    add w8, w8, #3808
    asr w8, w8, #16
    mov w2, #0
    cmp w4, #0
    cset w12, ne
    bfi x2, x12, #0, #8
    add w8, w8, w2
    add x16, x24, x3, lsl #2
    str w8, [x16, #16]

// out[12] = (d1 * 2217 - c1 * 5352 + 51000) >> 16
    mov w13, #2217
    mul w8, w4, w13
    mov w13, #5352
    mul w2, w23, w13
    sub w8, w8, w2
    add w8, w8, #49152
    add w8, w8, #1848
    asr w8, w8, #16
    add x16, x24, x3, lsl #2
    str w8, [x16, #48]

    add w3, w3, #1
    b vp8e_fdct4x4.col

vp8e_fdct4x4.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// vp8e_idct4x4_add(rdi=coeffs_i32_16, rsi=dst_u8, edx=stride)
// Exact RFC 6386 Section 14.3 Inverse 4x4 DCT + saturating add (matches decoder bit-for-bit).
vp8e_idct4x4_add:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72
    sxtw x19, w2

    mov w3, #0
vp8e_idct4x4_add.col:
    cmp w3, #4
    b.hs vp8e_idct4x4_add.row_init
    ldr w4, [x0, x3, lsl #2]
    add x16, x0, x3, lsl #2
    ldr w5, [x16, #16]
    add x16, x0, x3, lsl #2
    ldr w9, [x16, #32]
    add x16, x0, x3, lsl #2
    ldr w10, [x16, #48]

    add w21, w4, w9
    mov w22, w4
    sub w22, w22, w9

    mov w13, #35468
    mul w8, w5, w13
    asr w8, w8, #16
    mov w13, #20091
    mul w2, w10, w13
    asr w2, w2, #16
    add w2, w2, w10
    mov w23, w8
    sub w23, w23, w2

    mov w13, #20091
    mul w8, w5, w13
    asr w8, w8, #16
    add w8, w8, w5
    mov w13, #35468
    mul w2, w10, w13
    asr w2, w2, #16
    add w24, w8, w2

    add w8, w21, w24
    str w8, [x28, x3, lsl #2]
    mov w8, w21
    sub w8, w8, w24
    add x16, x28, x3, lsl #2
    str w8, [x16, #48]
    add w8, w22, w23
    add x16, x28, x3, lsl #2
    str w8, [x16, #16]
    mov w8, w22
    sub w8, w8, w23
    add x16, x28, x3, lsl #2
    str w8, [x16, #32]
    add w3, w3, #1
    b vp8e_idct4x4_add.col

vp8e_idct4x4_add.row_init:
    mov w3, #0
vp8e_idct4x4_add.row:
    cmp w3, #4
    b.hs vp8e_idct4x4_add.done
    mov w8, w3
    lsl w8, w8, #4
    ldr w4, [x28, x8]
    add x16, x28, x8
    ldr w5, [x16, #4]
    add x16, x28, x8
    ldr w9, [x16, #8]
    add x16, x28, x8
    ldr w10, [x16, #12]

    add w21, w4, w9
    mov w22, w4
    sub w22, w22, w9

    mov w13, #35468
    mul w8, w5, w13
    asr w8, w8, #16
    mov w13, #20091
    mul w2, w10, w13
    asr w2, w2, #16
    add w2, w2, w10
    mov w23, w8
    sub w23, w23, w2

    mov w13, #20091
    mul w8, w5, w13
    asr w8, w8, #16
    add w8, w8, w5
    mov w13, #35468
    mul w2, w10, w13
    asr w2, w2, #16
    add w24, w8, w2

// col 0
    add w8, w21, w24
    add w8, w8, #4
    asr w8, w8, #3
    ldrb w2, [x1]
    add w8, w8, w2
    call vp8e_clamp_u8
    strb w8, [x1]

// col 1
    add w8, w22, w23
    add w8, w8, #4
    asr w8, w8, #3
    ldrb w2, [x1, #1]
    add w8, w8, w2
    call vp8e_clamp_u8
    strb w8, [x1, #1]

// col 2
    mov w8, w22
    sub w8, w8, w23
    add w8, w8, #4
    asr w8, w8, #3
    ldrb w2, [x1, #2]
    add w8, w8, w2
    call vp8e_clamp_u8
    strb w8, [x1, #2]

// col 3
    mov w8, w21
    sub w8, w8, w24
    add w8, w8, #4
    asr w8, w8, #3
    ldrb w2, [x1, #3]
    add w8, w8, w2
    call vp8e_clamp_u8
    strb w8, [x1, #3]

    add x1, x1, x19
    add w3, w3, #1
    b vp8e_idct4x4_add.row

vp8e_idct4x4_add.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Helper: clamp eax -> [0..255]
vp8e_clamp_u8:
    cmp w8, #0
    b.pl vp8e_clamp_u8.hi
    mov w8, #0
    return
vp8e_clamp_u8.hi:
    cmp w8, #255
    b.le vp8e_clamp_u8.ok
    mov w8, #255
vp8e_clamp_u8.ok:
    return

// ============================================================================
// SECTION 3: Intra Prediction (DC, V, H, TM) & SAD Mode Selection
// ============================================================================

// vp8e_pred_nxn(rdi=dst, esi=dst_stride, rdx=ref_mb, ecx=ref_stride,
//               r8d=mode, r9d=mb_x, [rsp+8]=mb_y, [rsp+16]=N)
vp8e_pred_nxn:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    sxtw x19, w1    // dst_stride
    sxtw x21, w3    // ref_stride
    ldr w22, [x20, #24]    // N (16 or 8)
    ldr w23, [x20, #16]    // mb_y

    // cmp r8d, DC_PRED
    cbz w4, vp8e_pred_nxn.m_dc
    cmp w4, #1    // cmp r8d, V_PRED
    b.eq vp8e_pred_nxn.m_v
    cmp w4, #2    // cmp r8d, H_PRED
    b.eq vp8e_pred_nxn.m_h
    b vp8e_pred_nxn.m_tm

vp8e_pred_nxn.m_dc:
    mov w8, #0
    mov w10, #3
    cmp w22, #16
    b.ne vp8e_pred_nxn.dc_chk
    mov w10, #4
vp8e_pred_nxn.dc_chk:
    cbnz w23, vp8e_pred_nxn.dc_has_top
    cbnz w5, vp8e_pred_nxn.dc_left_only
    mov w8, #128
    b vp8e_pred_nxn.dc_fill

vp8e_pred_nxn.dc_has_top:
    mov x9, x2
    sub x9, x9, x21
    mov w3, #0
vp8e_pred_nxn.dc_tlp:
    cmp w3, w22
    b.hs vp8e_pred_nxn.dc_top_done
    ldrb w24, [x9, x3]
    add w8, w8, w24
    add w3, w3, #1
    b vp8e_pred_nxn.dc_tlp
vp8e_pred_nxn.dc_top_done:
    cbz w5, vp8e_pred_nxn.dc_div
    add w10, w10, #1

vp8e_pred_nxn.dc_left_only:
    mov x9, x2
    mov w3, #0
vp8e_pred_nxn.dc_llp:
    cmp w3, w22
    b.hs vp8e_pred_nxn.dc_div
    ldrb w24, [x9, #-1]
    add w8, w8, w24
    add x9, x9, x21
    add w3, w3, #1
    b vp8e_pred_nxn.dc_llp

vp8e_pred_nxn.dc_div:
    mov w3, w10
    mov w9, #1
    lsl w9, w9, w3
    lsr w9, w9, #1
    add w8, w8, w9
    lsr w8, w8, w3

vp8e_pred_nxn.dc_fill:
    mov w3, #0
vp8e_pred_nxn.dcf_r:
    cmp w3, w22
    b.hs vp8e_pred_nxn.done
    mov w24, #0
vp8e_pred_nxn.dcf_c:
    cmp w24, w22
    b.hs vp8e_pred_nxn.dcf_rn
    strb w8, [x0, x24]
    add w24, w24, #1
    b vp8e_pred_nxn.dcf_c
vp8e_pred_nxn.dcf_rn:
    add x0, x0, x19
    add w3, w3, #1
    b vp8e_pred_nxn.dcf_r

vp8e_pred_nxn.m_v:
    mov x9, x2
    sub x9, x9, x21    // above row
    mov w3, #0
vp8e_pred_nxn.v_r:
    cmp w3, w22
    b.hs vp8e_pred_nxn.done
    cmp w22, #16
    b.ne vp8e_pred_nxn.v_8
    ldr q0, [x9]
    str q0, [x0]
    b vp8e_pred_nxn.v_rn
vp8e_pred_nxn.v_8:
    ldr x8, [x9]
    str x8, [x0]
vp8e_pred_nxn.v_rn:
    add x0, x0, x19
    add w3, w3, #1
    b vp8e_pred_nxn.v_r

vp8e_pred_nxn.m_h:
    mov x9, x2
    mov w3, #0
vp8e_pred_nxn.h_r:
    cmp w3, w22
    b.hs vp8e_pred_nxn.done
    ldrb w8, [x9, #-1]
    mov w24, #0
vp8e_pred_nxn.h_c:
    cmp w24, w22
    b.hs vp8e_pred_nxn.h_rn
    strb w8, [x0, x24]
    add w24, w24, #1
    b vp8e_pred_nxn.h_c
vp8e_pred_nxn.h_rn:
    add x9, x9, x21
    add x0, x0, x19
    add w3, w3, #1
    b vp8e_pred_nxn.h_r

vp8e_pred_nxn.m_tm:
    mov x9, x2
    sub x9, x9, x21    // above row A[0..N-1]
    ldrb w4, [x9, #-1]    // P = A[-1]
    mov x10, x2    // left cursor
    mov w3, #0
vp8e_pred_nxn.tm_r:
    cmp w3, w22
    b.hs vp8e_pred_nxn.done
    ldrb w5, [x10, #-1]
    sub w5, w5, w4    // L[r] - P
    mov w24, #0
vp8e_pred_nxn.tm_c:
    cmp w24, w22
    b.hs vp8e_pred_nxn.tm_rn
    ldrb w8, [x9, x24]
    add w8, w8, w5
    call vp8e_clamp_u8
    strb w8, [x0, x24]
    add w24, w24, #1
    b vp8e_pred_nxn.tm_c
vp8e_pred_nxn.tm_rn:
    add x10, x10, x21
    add x0, x0, x19
    add w3, w3, #1
    b vp8e_pred_nxn.tm_r

vp8e_pred_nxn.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vp8e_sad_nxn(rdi=src, esi=src_stride, rdx=pred, ecx=pred_stride, r8d=N) -> eax = SAD
vp8e_sad_nxn:
    sxtw x1, w1
    sxtw x3, w3
    mov w8, #0
    mov w5, #0    // r
vp8e_sad_nxn.rlp:
    cmp w5, w4
    b.hs vp8e_sad_nxn.done
    mov w9, #0    // c
vp8e_sad_nxn.clp:
    cmp w9, w4
    b.hs vp8e_sad_nxn.rnext
    ldrb w10, [x0, x9]
    str x3, [x28, #-8]!
    ldrb w3, [x2, x9]
    subs w10, w10, w3
    ldr x3, [x28], #8
    b.pl vp8e_sad_nxn.pos
    neg w10, w10
vp8e_sad_nxn.pos:
    add w8, w8, w10
    add w9, w9, #1
    b vp8e_sad_nxn.clp
vp8e_sad_nxn.rnext:
    add x0, x0, x1
    add x2, x2, x3
    add w5, w5, #1
    b vp8e_sad_nxn.rlp
vp8e_sad_nxn.done:
    return

// vp8e_write_ymode(rdi=be, esi=mode(0..3))
vp8e_write_ymode:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, w1
// Not B_PRED -> bit 1 with prob 145
    mov x0, x19
    mov w1, #1
    mov w2, #145
    call vp8e_write_bool
// bit 1 of mode (0=DC/V, 1=H/TM) with prob 156
    mov w1, w21
    lsr w1, w1, #1
    and w1, w1, #0x1
    mov x0, x19
    mov w2, #156
    call vp8e_write_bool
// bit 0 of mode with prob 163 (DC/V) or 128 (H/TM)
    mov w2, #163
    tst w21, #0x2
    b.eq vp8e_write_ymode.p_ok
    mov w2, #128
vp8e_write_ymode.p_ok:
    mov w1, w21
    and w1, w1, #0x1
    mov x0, x19
    call vp8e_write_bool
    ldp x21, x19, [x28], #16
    return

// vp8e_write_uvmode(rdi=be, esi=mode(0..3))
vp8e_write_uvmode:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, w1
// node 0 (prob 142): 0 -> DC_PRED
    cbnz w21, vp8e_write_uvmode.not_dc
    mov x0, x19
    mov w1, #0
    mov w2, #142
    call vp8e_write_bool
    b vp8e_write_uvmode.done
vp8e_write_uvmode.not_dc:
    mov x0, x19
    mov w1, #1
    mov w2, #142
    call vp8e_write_bool
// node 2 (prob 114): 0 -> V_PRED
    cmp w21, #1
    b.ne vp8e_write_uvmode.not_v
    mov x0, x19
    mov w1, #0
    mov w2, #114
    call vp8e_write_bool
    b vp8e_write_uvmode.done
vp8e_write_uvmode.not_v:
    mov x0, x19
    mov w1, #1
    mov w2, #114
    call vp8e_write_bool
// node 4 (prob 183): 0 -> H_PRED (2), 1 -> TM_PRED (3)
    mov w1, w21
    sub w1, w1, #2
    mov x0, x19
    mov w2, #183
    call vp8e_write_bool
vp8e_write_uvmode.done:
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// SECTION 4: Quantize + Token Encode + Dequantize (RFC 6386 Section 13.2)
// vp8e_encode_block(rdi=be, rsi=coeffs_i32_16, edx=plane, ecx=first_coeff,
//                   r8d=init_ctx, r9d=dc_q, [rsp+8]=ac_q) -> eax (has_nz)
// Overwrites coeffs_i32_16[first_coeff..15] with dequantized coefficients!
// ============================================================================
vp8e_encode_block:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104    // [0..63] qcoeffs[16] (in zigzag order), [64] plane_probs
// [72] skip_eob(d), [76] has_nz(d), [80] last_nz(d), [84] first_coeff(d)
// [88] coeffs_ptr
// 6 pushes+ret=56, +104=160 (16B aligned)

    mov x19, x0    // be
    str x1, [x28, #88]    // coeffs_ptr
    str w3, [x28, #84]    // first_coeff
    mov w22, w4    // tok_ctx

    mov w13, #264
    mul w8, w2, w13
    adrp x9, vp8e_default_coeff_probs
    add x9, x9, :lo12:vp8e_default_coeff_probs
    add x9, x9, x8
    str x9, [x28, #64]    // plane_probs_base

// Quantize coeffs[first_coeff..15] in zigzag order -> qcoeffs[i], and dequantize back into coeffs[]
    mov w14, #-1    // last_nz = -1
    str w14, [x28, #80]
    mov w21, w3    // i = first_coeff
vp8e_encode_block.q_lp:
    cmp w21, #16
    b.hs vp8e_encode_block.q_done
    adrp x9, vp8e_zigzag
    add x9, x9, :lo12:vp8e_zigzag
    ldrb w10, [x9, x21]    // zig = zigzag[i]
    ldr x9, [x28, #88]
    ldr w8, [x9, x10, lsl #2]    // c = coeffs[zig]

// Pick quantizer q = (i == 0 ? dc_q : ac_q)
    ldr w23, [x20, #16]    // ac_q
    cbnz w21, vp8e_encode_block.q_have_q
    mov w23, w5    // dc_q
vp8e_encode_block.q_have_q:
// Signed rounded division: sign = (c < 0), abs_c = |c|, qv = (abs_c + (q >> 1)) / q
    mov w24, #0    // neg_flag
    cmp w8, #0
    b.pl vp8e_encode_block.q_pos
    neg w8, w8
    mov w24, #1
vp8e_encode_block.q_pos:
    mov w2, w23
    lsr w2, w2, #1
    add w8, w8, w2
    mov w2, #0
    mov w15, w23    // eax = qv
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #2048
    b.ls vp8e_encode_block.q_clamp_ok
    mov w8, #2048
vp8e_encode_block.q_clamp_ok:
    cbz w24, vp8e_encode_block.q_store
    neg w8, w8
vp8e_encode_block.q_store:
    str w8, [x28, x21, lsl #2]    // qcoeffs[i] = qv (signed)
    cbz w8, vp8e_encode_block.q_dq
    str w21, [x28, #80]    // last_nz = i
vp8e_encode_block.q_dq:
    mul w8, w23, w8    // dequant = qv * q
    str w8, [x9, x10, lsl #2]
    add w21, w21, #1
    b vp8e_encode_block.q_lp

vp8e_encode_block.q_done:
    str wzr, [x28, #72]    // skip_eob = 0
    str wzr, [x28, #76]    // has_nz = 0
    ldr w21, [x28, #84]    // i = first_coeff

vp8e_encode_block.tok_lp:
    cmp w21, #16
    b.hs vp8e_encode_block.done

// cur_probs = plane_probs_base + band[i]*33 + tok_ctx*11
    adrp x8, vp8e_coeff_bands
    add x8, x8, :lo12:vp8e_coeff_bands
    ldrb w8, [x8, x21]
    mov w13, #33
    mul w8, w8, w13
    mov w13, #11
    mul w3, w22, w13
    add w8, w8, w3
    ldr x15, [x28, #64]
    add x8, x8, x15
    mov x23, x8    // cur_probs

// EOB check if skip_eob == 0
    ldr w14, [x28, #72]
    cbnz w14, vp8e_encode_block.chk_val
    ldr w15, [x28, #80]
    cmp w21, w15
    b.gt vp8e_encode_block.emit_eob
// Not EOB: write bit 1 with prob[0]
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23]
    call vp8e_write_bool
    b vp8e_encode_block.chk_val

vp8e_encode_block.emit_eob:
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23]
    call vp8e_write_bool
    b vp8e_encode_block.done

vp8e_encode_block.chk_val:
    ldr w24, [x28, x21, lsl #2]    // v = qcoeffs[i]
    cbnz w24, vp8e_encode_block.nonzero

// v == 0 -> DCT_0
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23, #1]
    call vp8e_write_bool
    mov w22, #0    // tok_ctx = 0
    mov w14, #1    // skip_eob = 1
    str w14, [x28, #72]
    add w21, w21, #1
    b vp8e_encode_block.tok_lp

vp8e_encode_block.nonzero:
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23, #1]
    call vp8e_write_bool
    str wzr, [x28, #72]    // skip_eob = 0
    mov w14, #1    // has_nz = 1
    str w14, [x28, #76]

// Extract sign (saved in [rsp + 96]) and abs_v in r15d
    mov w8, #0
    cmp w24, #0
    b.pl vp8e_encode_block.abs_ok
    neg w24, w24
    mov w8, #1
vp8e_encode_block.abs_ok:
    str w8, [x28, #96]    // sign

    cmp w24, #1
    b.ne vp8e_encode_block.gt1
// val == 1
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23, #2]
    call vp8e_write_bool
    mov w22, #1    // tok_ctx = 1
    b vp8e_encode_block.emit_sign

vp8e_encode_block.gt1:
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23, #2]
    call vp8e_write_bool
    mov w22, #2    // tok_ctx = 2

    cmp w24, #4
    b.hi vp8e_encode_block.gt4
// 2..4
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23, #3]
    call vp8e_write_bool
    cmp w24, #2
    b.ne vp8e_encode_block.is_3_4
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23, #4]
    call vp8e_write_bool
    b vp8e_encode_block.emit_sign
vp8e_encode_block.is_3_4:
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23, #4]
    call vp8e_write_bool
    mov x0, x19
    sub w1, w24, #3
    ldrb w2, [x23, #5]
    call vp8e_write_bool
    b vp8e_encode_block.emit_sign

vp8e_encode_block.gt4:
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23, #3]
    call vp8e_write_bool

    cmp w24, #10
    b.hi vp8e_encode_block.gt10
// cat1 (5..6) or cat2 (7..10)
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23, #6]
    call vp8e_write_bool
    cmp w24, #6
    b.hi vp8e_encode_block.cat2
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23, #7]
    call vp8e_write_bool
    mov x0, x19
    sub w1, w24, #5
    adrp x2, vp8e_pcat1
    add x2, x2, :lo12:vp8e_pcat1
    mov w3, #1
    call vp8e_write_cat
    b vp8e_encode_block.emit_sign
vp8e_encode_block.cat2:
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23, #7]
    call vp8e_write_bool
    mov x0, x19
    sub w1, w24, #7
    adrp x2, vp8e_pcat2
    add x2, x2, :lo12:vp8e_pcat2
    mov w3, #2
    call vp8e_write_cat
    b vp8e_encode_block.emit_sign

vp8e_encode_block.gt10:
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23, #6]
    call vp8e_write_bool

    cmp w24, #34
    b.hi vp8e_encode_block.gt34
// cat3 (11..18) or cat4 (19..34)
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23, #8]
    call vp8e_write_bool
    cmp w24, #18
    b.hi vp8e_encode_block.cat4
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23, #9]
    call vp8e_write_bool
    mov x0, x19
    sub w1, w24, #11
    adrp x2, vp8e_pcat3
    add x2, x2, :lo12:vp8e_pcat3
    mov w3, #3
    call vp8e_write_cat
    b vp8e_encode_block.emit_sign
vp8e_encode_block.cat4:
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23, #9]
    call vp8e_write_bool
    mov x0, x19
    sub w1, w24, #19
    adrp x2, vp8e_pcat4
    add x2, x2, :lo12:vp8e_pcat4
    mov w3, #4
    call vp8e_write_cat
    b vp8e_encode_block.emit_sign

vp8e_encode_block.gt34:
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23, #8]
    call vp8e_write_bool
    cmp w24, #66
    b.hi vp8e_encode_block.cat6
// cat5 (35..66)
    mov x0, x19
    mov w1, #0
    ldrb w2, [x23, #10]
    call vp8e_write_bool
    mov x0, x19
    sub w1, w24, #35
    adrp x2, vp8e_pcat5
    add x2, x2, :lo12:vp8e_pcat5
    mov w3, #5
    call vp8e_write_cat
    b vp8e_encode_block.emit_sign
vp8e_encode_block.cat6:
    mov x0, x19
    mov w1, #1
    ldrb w2, [x23, #10]
    call vp8e_write_bool
    mov x0, x19
    sub w1, w24, #67
    adrp x2, vp8e_pcat6
    add x2, x2, :lo12:vp8e_pcat6
    mov w3, #11
    call vp8e_write_cat

vp8e_encode_block.emit_sign:
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, #128
    call vp8e_write_bool

    add w21, w21, #1
    b vp8e_encode_block.tok_lp

vp8e_encode_block.done:
    ldr w8, [x28, #76]    // has_nz
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 5: BGRA -> YUV420 BT.601 Studio Swing Conversion
// vp8e_bgra_to_yuv420(rdi=ctx, rsi=bgra_pixels)
// ============================================================================
vp8e_bgra_to_yuv420:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40    // [0]=w, [4]=h, [8]=y_w, [12]=y_h, [16]=uv_w, [20]=uv_h, [24]=bgra
// 6 pushes+ret=56, +40=96 (16B aligned)

    mov x19, x0
    str x1, [x28, #24]
    ldr w8, [x19]    // mov eax, [rbx + VE_WIDTH]
    str w8, [x28]
    ldr w8, [x19, #4]    // mov eax, [rbx + VE_HEIGHT]
    str w8, [x28, #4]
    ldr w8, [x19, #8]    // mov eax, [rbx + VE_MB_COLS]
    lsl w8, w8, #4
    str w8, [x28, #8]    // y_w = mb_cols * 16
    lsr w8, w8, #1
    str w8, [x28, #16]    // uv_w = mb_cols * 8
    ldr w8, [x19, #12]    // mov eax, [rbx + VE_MB_ROWS]
    lsl w8, w8, #4
    str w8, [x28, #12]    // y_h = mb_rows * 16
    lsr w8, w8, #1
    str w8, [x28, #20]    // uv_h = mb_rows * 8

// --- Y Plane (y = 0 .. y_h-1, x = 0 .. y_w-1, edge-clamped to w-1, h-1) ---
    mov w21, #0    // y
vp8e_bgra_to_yuv420.y_row:
    ldr w15, [x28, #12]
    cmp w21, w15
    b.hs vp8e_bgra_to_yuv420.uv_start
    mov w22, w21
    ldr w8, [x28, #4]
    sub w8, w8, #1
    cmp w22, w8
    b.le vp8e_bgra_to_yuv420.yr_ok
    mov w22, w8
vp8e_bgra_to_yuv420.yr_ok:
// bgra row ptr = bgra + clamped_y * w * 4
    ldr w8, [x28]
    mul x8, x22, x8
    lsl x8, x8, #2
    ldr x15, [x28, #24]
    add x8, x8, x15
    mov x23, x8    // bgra_row

// dst y row = VE_SRC_Y_PIX + y * y_stride
    ldr w8, [x19, #16]    // mov eax, [rbx + VE_Y_STRIDE]
    mul x8, x21, x8
    ldr x15, [x19, #32]    // add rax, [rbx + VE_SRC_Y_PIX]
    add x8, x8, x15
    mov x24, x8

    mov w3, #0    // x
vp8e_bgra_to_yuv420.y_col:
    ldr w15, [x28, #8]
    cmp w3, w15
    b.hs vp8e_bgra_to_yuv420.y_rn
    mov w2, w3
    ldr w8, [x28]
    sub w8, w8, #1
    cmp w2, w8
    b.le vp8e_bgra_to_yuv420.yc_ok
    mov w2, w8
vp8e_bgra_to_yuv420.yc_ok:
    add x16, x23, x2, lsl #2    // B
    ldrb w4, [x16]
    add x16, x23, x2, lsl #2    // G
    ldrb w5, [x16, #1]
    add x16, x23, x2, lsl #2    // R
    ldrb w9, [x16, #2]
// Y = ((66*R + 129*G + 25*B + 128) >> 8) + 16
    mov w13, #66
    mul w9, w9, w13
    mov w13, #129
    mul w5, w5, w13
    mov w13, #25
    mul w4, w4, w13
    add w8, w9, w5
    add w8, w8, #128
    add w8, w8, w4
    asr w8, w8, #8
    add w8, w8, #16
    call vp8e_clamp_u8
    strb w8, [x24, x3]
    add w3, w3, #1
    b vp8e_bgra_to_yuv420.y_col
vp8e_bgra_to_yuv420.y_rn:
    add w21, w21, #1
    b vp8e_bgra_to_yuv420.y_row

// --- U & V Planes (2x2 box average, cy = 0..uv_h-1, cx = 0..uv_w-1) ---
vp8e_bgra_to_yuv420.uv_start:
    mov w21, #0    // cy
vp8e_bgra_to_yuv420.uv_row:
    ldr w15, [x28, #20]
    cmp w21, w15
    b.hs vp8e_bgra_to_yuv420.done
// y0 = min(cy*2, h-1), y1 = min(cy*2+1, h-1)
    mov w4, w21
    lsl w4, w4, #1
    mov w5, w4
    add w5, w5, #1
    ldr w8, [x28, #4]
    sub w8, w8, #1
    cmp w4, w8
    b.le vp8e_bgra_to_yuv420.uy0_ok
    mov w4, w8
vp8e_bgra_to_yuv420.uy0_ok:
    cmp w5, w8
    b.le vp8e_bgra_to_yuv420.uy1_ok
    mov w5, w8
vp8e_bgra_to_yuv420.uy1_ok:
    ldr w8, [x28]
    mul x4, x8, x4
    lsl x4, x4, #2
    ldr x15, [x28, #24]    // row0 ptr
    add x4, x4, x15
    mul x5, x8, x5
    lsl x5, x5, #2
    ldr x15, [x28, #24]    // row1 ptr
    add x5, x5, x15

    ldr w8, [x19, #20]    // mov eax, [rbx + VE_UV_STRIDE]
    mul x8, x21, x8
    ldr x23, [x19, #40]    // mov r14, [rbx + VE_SRC_U_PIX]
    add x23, x23, x8    // dst U row
    ldr x24, [x19, #48]    // mov r15, [rbx + VE_SRC_V_PIX]
    add x24, x24, x8    // dst V row

    mov w3, #0    // cx
vp8e_bgra_to_yuv420.uv_col:
    ldr w15, [x28, #16]
    cmp w3, w15
    b.hs vp8e_bgra_to_yuv420.uv_rn
    mov w9, w3
    lsl w9, w9, #1
    mov w10, w9
    add w10, w10, #1
    ldr w8, [x28]
    sub w8, w8, #1
    cmp w9, w8
    b.le vp8e_bgra_to_yuv420.ux0_ok
    mov w9, w8
vp8e_bgra_to_yuv420.ux0_ok:
    cmp w10, w8
    b.le vp8e_bgra_to_yuv420.ux1_ok
    mov w10, w8
vp8e_bgra_to_yuv420.ux1_ok:
// Average B, G, R over 4 pixels (row0[x0], row0[x1], row1[x0], row1[x1])
// B_avg -> ebp, G_avg -> r13d, R_avg -> edx
    add x16, x4, x9, lsl #2
    ldrb w20, [x16]
    add x16, x4, x10, lsl #2
    ldrb w8, [x16]
    add w20, w20, w8
    add x16, x5, x9, lsl #2
    ldrb w8, [x16]
    add w20, w20, w8
    add x16, x5, x10, lsl #2
    ldrb w8, [x16]
    add w20, w20, w8
    add w20, w20, #2
    lsr w20, w20, #2    // B

    add x16, x4, x9, lsl #2
    ldrb w22, [x16, #1]
    add x16, x4, x10, lsl #2
    ldrb w8, [x16, #1]
    add w22, w22, w8
    add x16, x5, x9, lsl #2
    ldrb w8, [x16, #1]
    add w22, w22, w8
    add x16, x5, x10, lsl #2
    ldrb w8, [x16, #1]
    add w22, w22, w8
    add w22, w22, #2
    lsr w22, w22, #2    // G

    add x16, x4, x9, lsl #2
    ldrb w2, [x16, #2]
    add x16, x4, x10, lsl #2
    ldrb w8, [x16, #2]
    add w2, w2, w8
    add x16, x5, x9, lsl #2
    ldrb w8, [x16, #2]
    add w2, w2, w8
    add x16, x5, x10, lsl #2
    ldrb w8, [x16, #2]
    add w2, w2, w8
    add w2, w2, #2
    lsr w2, w2, #2    // R

// U = ((-38*R - 74*G + 112*B + 128) >> 8) + 128
    mov w13, #-38
    mul w8, w2, w13
    mov w13, #-74
    mul w9, w22, w13
    add w8, w8, w9
    mov w13, #112
    mul w9, w20, w13
    add w8, w8, w9
    add w8, w8, #128
    asr w8, w8, #8
    add w8, w8, #128
    call vp8e_clamp_u8
    strb w8, [x23, x3]

// V = ((112*R - 94*G - 18*B + 128) >> 8) + 128
    mov w13, #112
    mul w8, w2, w13
    mov w13, #-94
    mul w9, w22, w13
    add w8, w8, w9
    mov w13, #-18
    mul w9, w20, w13
    add w8, w8, w9
    add w8, w8, #128
    asr w8, w8, #8
    add w8, w8, #128
    call vp8e_clamp_u8
    strb w8, [x24, x3]

    add w3, w3, #1
    b vp8e_bgra_to_yuv420.uv_col
vp8e_bgra_to_yuv420.uv_rn:
    add w21, w21, #1
    b vp8e_bgra_to_yuv420.uv_row

vp8e_bgra_to_yuv420.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return

// ============================================================================
// SECTION 6: Public Export — vp8_encode_keyframe
// vp8_encode_keyframe(rdi=bgra_pixels, esi=w, edx=h, rcx=out_buf, r8=out_cap) -> rax
// Returns encoded VP8 bitstream length in bytes, or -1 on error.
// ============================================================================
vp8_encode_keyframe:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #136    // locals (6 pushes+ret=56, +136=192, 16B aligned)
// Locals:
// [rsp + 0]   = bgra_pixels
// [rsp + 8]   = out_buf
// [rsp + 16]  = out_cap
// [rsp + 24]  = width (d), [28] = height (d)
// [rsp + 32]  = mb_y (d), [36] = mb_x (d)
// [rsp + 40]  = src_y_mb, [48] = rec_y_mb
// [rsp + 56]  = src_u_mb, [64] = rec_u_mb
// [rsp + 72]  = src_v_mb, [80] = rec_v_mb
// [rsp + 88]  = best_mode (d), [92] = best_sad (d)
// [rsp + 96]  = part0_buf, [104] = part1_buf
// [rsp + 112] = part0_cap, [120] = part1_cap

    str x0, [x28]
    str w1, [x28, #24]
    str w2, [x28, #28]
    str x3, [x28, #8]
    str x4, [x28, #16]
    mov w19, #0    // ctx = 0

    cbz x0, vp8_encode_keyframe.fail
    cbz x3, vp8_encode_keyframe.fail
    cmp w1, #1
    b.lt vp8_encode_keyframe.fail
    cmp w2, #1
    b.lt vp8_encode_keyframe.fail
    cmp w1, #4096    // cmp esi, VP8E_MAX_DIM
    b.gt vp8_encode_keyframe.fail
    cmp w2, #4096    // cmp edx, VP8E_MAX_DIM
    b.gt vp8_encode_keyframe.fail
    cmp x4, #32
    b.lo vp8_encode_keyframe.fail

// Compute MB grid & strides
    add w21, w1, #15
    lsr w21, w21, #4    // mb_cols
    add w22, w2, #15
    lsr w22, w22, #4    // mb_rows

    mov w23, w21
    lsl w23, w23, #4
    add w23, w23, #32    // y_stride
    mov w24, w21
    lsl w24, w24, #3
    add w24, w24, #16    // uv_stride

// Compute single slab size:
//   VE_CTX_SIZE (2048)
//   + 2 * Y plane ((mb_rows*16 + 2) * y_stride)
//   + 4 * UV plane ((mb_rows*8 + 2) * uv_stride)
//   + above_nz (mb_cols * 16)
//   + part0_cap (mb_cols * mb_rows * 4 + 4096)
//   + part1_cap (max(out_cap, 65536))
    mov w8, w22
    lsl w8, w8, #4
    add w8, w8, #2
    mul x8, x23, x8    // y_plane_bytes
    str x8, [x28, #-8]!    // [save1]
    mov w3, w22
    lsl w3, w3, #3
    add w3, w3, #2
    mul x3, x24, x3    // uv_plane_bytes
    str x3, [x28, #-8]!    // [save2]

    mov x2, x21
    mul x2, x22, x2
    lsl x2, x2, #2
    add x2, x2, #4096    // part0_cap
    str x2, [x28, #128]

    ldr x4, [x28, #32]    // out_cap
    cmp x4, #65536
    b.hs vp8_encode_keyframe.p1c_ok
    mov w4, #0x10000
vp8_encode_keyframe.p1c_ok:
    str x4, [x28, #136]    // part1_cap

    mov w0, #2048    // mov rdi, VE_CTX_SIZE
    add x0, x0, x8, lsl #1    // + 2*Y
    add x0, x0, x3, lsl #2    // + 4*UV
    mov x5, x21
    lsl x5, x5, #4    // above_nz (mb_cols*16)
    add x0, x0, x5
    add x0, x0, x2    // + part0_cap
    add x0, x0, x4    // + part1_cap
    add x0, x0, #4095
    and x0, x0, #0xfffffffffffff000    // page-aligned slab_size
    str x0, [x28, #-8]!    // [save3 = slab_size]

    call mem_alloc_pages
    ldr x9, [x28], #8    // slab_size
    ldr x5, [x28], #8    // uv_plane_bytes
    ldr x4, [x28], #8    // y_plane_bytes
    cbz x8, vp8_encode_keyframe.fail
    mov x19, x8

// Zero header + above context (only need to zero ctx)
    mov x0, x19
    mov w1, #2048    // mov esi, VE_CTX_SIZE
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call mem_zero
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8

    ldr w8, [x28, #24]
    str w8, [x19]    // mov [rbx + VE_WIDTH], eax
    ldr w8, [x28, #28]
    str w8, [x19, #4]    // mov [rbx + VE_HEIGHT], eax
    str w21, [x19, #8]    // mov [rbx + VE_MB_COLS], r12d
    str w22, [x19, #12]    // mov [rbx + VE_MB_ROWS], r13d
    str w23, [x19, #16]    // mov [rbx + VE_Y_STRIDE], r14d
    str w24, [x19, #20]    // mov [rbx + VE_UV_STRIDE], r15d
    str x9, [x19, #24]    // mov [rbx + VE_SLAB_SIZE], r10

// Carve pointers from slab (rcx = running cursor)
    add x3, x19, #2048    // lea rcx, [rbx + VE_CTX_SIZE]
// src_y
    add x8, x3, x23
    add x8, x8, #16
    str x8, [x19, #32]    // mov [rbx + VE_SRC_Y_PIX], rax
    add x3, x3, x4
// rec_y (top row = 127, left col = 129)
    add x8, x3, x23
    add x8, x8, #16
    str x8, [x19, #56]    // mov [rbx + VE_REC_Y_PIX], rax
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    mov x0, x3
    mov w1, #127
    mov w2, w23
    call mem_set
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    add x3, x3, x4

// src_u
    add x8, x3, x24
    add x8, x8, #8
    str x8, [x19, #40]    // mov [rbx + VE_SRC_U_PIX], rax
    add x3, x3, x5
// rec_u (top row = 127)
    add x8, x3, x24
    add x8, x8, #8
    str x8, [x19, #64]    // mov [rbx + VE_REC_U_PIX], rax
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    mov x0, x3
    mov w1, #127
    mov w2, w24
    call mem_set
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    add x3, x3, x5

// src_v
    add x8, x3, x24
    add x8, x8, #8
    str x8, [x19, #48]    // mov [rbx + VE_SRC_V_PIX], rax
    add x3, x3, x5
// rec_v (top row = 127)
    add x8, x3, x24
    add x8, x8, #8
    str x8, [x19, #72]    // mov [rbx + VE_REC_V_PIX], rax
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    mov x0, x3
    mov w1, #127
    mov w2, w24
    call mem_set
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    add x3, x3, x5

// Fill left border column (-1) of rec_y, rec_u, rec_v with 129
    mov w8, w22
    lsl w8, w8, #4
    ldr x0, [x19, #56]    // mov rdi, [rbx + VE_REC_Y_PIX]
vp8_encode_keyframe.ry_lb:
    mov w14, #129
    strb w14, [x0, #-1]
    add x0, x0, x23
    subs w8, w8, #1
    b.ne vp8_encode_keyframe.ry_lb

    mov w8, w22
    lsl w8, w8, #3
    ldr x0, [x19, #64]    // mov rdi, [rbx + VE_REC_U_PIX]
    ldr x1, [x19, #72]    // mov rsi, [rbx + VE_REC_V_PIX]
vp8_encode_keyframe.ruv_lb:
    mov w14, #129
    strb w14, [x0, #-1]
    mov w14, #129
    strb w14, [x1, #-1]
    add x0, x0, x24
    add x1, x1, x24
    subs w8, w8, #1
    b.ne vp8_encode_keyframe.ruv_lb

// Above-row nz arrays (zeroed)
    mov x8, x21
    lsl x8, x8, #4
    stp x8, x3, [x28, #-16]!
    mov x0, x3
    mov x1, x8
    call mem_zero
    ldp x8, x3, [x28], #16
    str x3, [x19, #80]    // mov [rbx + VE_ABOVE_NZY], rcx
    add x2, x3, x21, lsl #2
    str x2, [x19, #88]    // mov [rbx + VE_ABOVE_NZY2], rdx
    add x2, x2, x21
    str x2, [x19, #96]    // mov [rbx + VE_ABOVE_NZU], rdx
    add x2, x2, x21, lsl #1
    str x2, [x19, #104]    // mov [rbx + VE_ABOVE_NZV], rdx
    add x3, x3, x8

// Part0 & Part1 scratch buffers
    str x3, [x28, #96]
    ldr x15, [x28, #112]
    add x3, x3, x15
    str x3, [x28, #104]

// 1. Convert BGRA -> YUV420 source planes
    mov x0, x19
    ldr x1, [x28]
    call vp8e_bgra_to_yuv420

// 2. Initialize Partition 0 & Partition 1 boolean encoders
    add x0, x19, #128    // lea rdi, [rbx + VE_PART0]
    ldr x1, [x28, #96]
    ldr x2, [x28, #112]
    call vp8e_bool_init

    add x0, x19, #176    // lea rdi, [rbx + VE_PART1]
    ldr x1, [x28, #104]
    ldr x2, [x28, #120]
    call vp8e_bool_init

// 3. Write Partition 0 Keyframe Frame Header (RFC 6386 Section 9)
    add x21, x19, #128    // lea r12, [rbx + VE_PART0]
// color_space(1)=0, clamping(1)=0, seg_en(1)=0, filter_type(1)=0,
// lf_level(6)=0, sharpness(3)=0, lf_delta_en(1)=0, log2_parts(2)=0 -> 16 zero bits!
    mov x0, x21
    mov w1, #0
    mov w2, #16
    call vp8e_write_lit

// y_ac_qi (7 bits) = VP8E_Q_IDX
    mov x0, x21
    mov w1, #10    // mov esi, VP8E_Q_IDX
    mov w2, #7
    call vp8e_write_lit

// 5 quant delta flags (0) + refresh_entropy_probs (0) -> 6 zero bits
    mov x0, x21
    mov w1, #0
    mov w2, #6
    call vp8e_write_lit

// Token probability updates: 1056 zero-bits with vp8e_coeff_update_probs[i]
    mov w22, #0
    adrp x23, vp8e_coeff_update_probs
    add x23, x23, :lo12:vp8e_coeff_update_probs
vp8_encode_keyframe.pupd_lp:
    cmp w22, #1056
    b.hs vp8_encode_keyframe.pupd_done
    mov x0, x21
    mov w1, #0
    ldrb w2, [x23, x22]
    call vp8e_write_bool
    add w22, w22, #1
    b vp8_encode_keyframe.pupd_lp
vp8_encode_keyframe.pupd_done:

// mb_no_skip_coeff (1 bit) = 0
    mov x0, x21
    mov w1, #0
    mov w2, #1
    call vp8e_write_lit

// ------------------------------------------------------------------------
// 4. Main Macroblock Encoding Loop
// ------------------------------------------------------------------------
    str wzr, [x28, #32]    // mb_y = 0
vp8_encode_keyframe.mb_row:
    ldr w8, [x28, #32]
    ldr w15, [x19, #12]    // cmp eax, [rbx + VE_MB_ROWS]
    cmp w8, w15
    b.hs vp8_encode_keyframe.enc_done

// Reset left-column nz contexts at start of each MB row
    str wzr, [x19, #112]    // mov dword [rbx + VE_LEFT_NZY], 0
    str wzr, [x19, #116]    // mov dword [rbx + VE_LEFT_NZY2], 0
    str wzr, [x19, #120]    // mov dword [rbx + VE_LEFT_NZU], 0
    str wzr, [x19, #124]    // mov dword [rbx + VE_LEFT_NZV], 0

    str wzr, [x28, #36]    // mb_x = 0
vp8_encode_keyframe.mb_col:
    ldr w8, [x28, #36]
    ldr w15, [x19, #8]    // cmp eax, [rbx + VE_MB_COLS]
    cmp w8, w15
    b.hs vp8_encode_keyframe.mb_row_next

// Compute src/rec MB pointers for Y, U, V
    ldr w3, [x19, #16]    // mov ecx, [rbx + VE_Y_STRIDE]
    ldr w8, [x28, #32]
    lsl w8, w8, #4
    mul x8, x3, x8
    ldr w2, [x28, #36]
    lsl w2, w2, #4
    add x8, x8, x2
    ldr x4, [x19, #32]    // mov r8, [rbx + VE_SRC_Y_PIX]
    add x4, x4, x8
    str x4, [x28, #40]    // src_y_mb
    ldr x15, [x19, #56]    // add rax, [rbx + VE_REC_Y_PIX]
    add x8, x8, x15
    str x8, [x28, #48]    // rec_y_mb

    ldr w3, [x19, #20]    // mov ecx, [rbx + VE_UV_STRIDE]
    ldr w8, [x28, #32]
    lsl w8, w8, #3
    mul x8, x3, x8
    ldr w2, [x28, #36]
    lsl w2, w2, #3
    add x8, x8, x2
    ldr x4, [x19, #40]    // mov r8, [rbx + VE_SRC_U_PIX]
    add x4, x4, x8
    str x4, [x28, #56]    // src_u_mb
    ldr x4, [x19, #64]    // mov r8, [rbx + VE_REC_U_PIX]
    add x4, x4, x8
    str x4, [x28, #64]    // rec_u_mb
    ldr x4, [x19, #48]    // mov r8, [rbx + VE_SRC_V_PIX]
    add x4, x4, x8
    str x4, [x28, #72]    // src_v_mb
    ldr x15, [x19, #72]    // add rax, [rbx + VE_REC_V_PIX]
    add x8, x8, x15
    str x8, [x28, #80]    // rec_v_mb

// --- 4a. Select Best 16x16 Y Intra Mode (0..3) by SAD ---
    str wzr, [x28, #88]    // best_mode = DC_PRED
    mov w14, #0x7fffffff
    str w14, [x28, #92]
    mov w22, #0    // m = 0..3
vp8_encode_keyframe.ym_lp:
    cmp w22, #4
    b.hs vp8_encode_keyframe.ym_done
    sub x28, x28, #16
    ldr w8, [x28, #48]    // mb_y
    str x8, [x28]
    mov x14, #16    // N = 16
    str x14, [x28, #8]
    add x0, x19, #1536    // lea rdi, [rbx + VE_PRED_CAND]
    mov w1, #16
    ldr x2, [x28, #64]    // rec_y_mb
    ldr w3, [x19, #16]    // mov ecx, [rbx + VE_Y_STRIDE]
    mov w4, w22    // mode
    ldr w5, [x28, #52]    // mb_x
    call vp8e_pred_nxn
    add x28, x28, #16

    ldr x0, [x28, #40]    // src_y_mb
    ldr w1, [x19, #16]    // mov esi, [rbx + VE_Y_STRIDE]
    add x2, x19, #1536    // lea rdx, [rbx + VE_PRED_CAND]
    mov w3, #16
    mov w4, #16
    call vp8e_sad_nxn
    ldr w15, [x28, #92]
    cmp w8, w15
    b.ge vp8_encode_keyframe.ym_next
    str w8, [x28, #92]
    str w22, [x28, #88]
vp8_encode_keyframe.ym_next:
    add w22, w22, #1
    b vp8_encode_keyframe.ym_lp
vp8_encode_keyframe.ym_done:
// Write winning Y prediction directly into rec_y_mb & encode y_mode into Part0
    sub x28, x28, #16
    ldr w8, [x28, #48]
    str x8, [x28]
    mov x14, #16
    str x14, [x28, #8]
    ldr x0, [x28, #64]    // rec_y_mb
    ldr w1, [x19, #16]    // mov esi, [rbx + VE_Y_STRIDE]
    mov x2, x0
    mov w3, w1
    ldr w4, [x28, #104]    // best_ymode
    ldr w5, [x28, #52]
    call vp8e_pred_nxn
    add x28, x28, #16

    add x0, x19, #128    // lea rdi, [rbx + VE_PART0]
    ldr w1, [x28, #88]
    call vp8e_write_ymode

// --- 4b. Select Best 8x8 UV Intra Mode (0..3) by combined U+V SAD ---
    str wzr, [x28, #88]
    mov w14, #0x7fffffff
    str w14, [x28, #92]
    mov w22, #0
vp8_encode_keyframe.uvm_lp:
    cmp w22, #4
    b.hs vp8_encode_keyframe.uvm_done
    sub x28, x28, #16
    ldr w8, [x28, #48]
    str x8, [x28]
    mov x14, #8
    str x14, [x28, #8]
    add x0, x19, #1536    // lea rdi, [rbx + VE_PRED_CAND]
    mov w1, #8
    ldr x2, [x28, #80]    // rec_u_mb
    ldr w3, [x19, #20]    // mov ecx, [rbx + VE_UV_STRIDE]
    mov w4, w22
    ldr w5, [x28, #52]
    call vp8e_pred_nxn
    add x28, x28, #16

    ldr x0, [x28, #56]
    ldr w1, [x19, #20]    // mov esi, [rbx + VE_UV_STRIDE]
    add x2, x19, #1536    // lea rdx, [rbx + VE_PRED_CAND]
    mov w3, #8
    mov w4, #8
    call vp8e_sad_nxn
    mov w23, w8    // sad_u

    sub x28, x28, #16
    ldr w8, [x28, #48]
    str x8, [x28]
    mov x14, #8
    str x14, [x28, #8]
    add x0, x19, #1792    // lea rdi, [rbx + VE_PRED_CAND2]
    mov w1, #8
    ldr x2, [x28, #96]    // rec_v_mb
    ldr w3, [x19, #20]    // mov ecx, [rbx + VE_UV_STRIDE]
    mov w4, w22
    ldr w5, [x28, #52]
    call vp8e_pred_nxn
    add x28, x28, #16

    ldr x0, [x28, #72]
    ldr w1, [x19, #20]    // mov esi, [rbx + VE_UV_STRIDE]
    add x2, x19, #1792    // lea rdx, [rbx + VE_PRED_CAND2]
    mov w3, #8
    mov w4, #8
    call vp8e_sad_nxn
    add w8, w8, w23
    ldr w15, [x28, #92]
    cmp w8, w15
    b.ge vp8_encode_keyframe.uvm_next
    str w8, [x28, #92]
    str w22, [x28, #88]
vp8_encode_keyframe.uvm_next:
    add w22, w22, #1
    b vp8_encode_keyframe.uvm_lp
vp8_encode_keyframe.uvm_done:
// Write winning UV prediction into rec_u_mb & rec_v_mb & encode uv_mode
    sub x28, x28, #16
    ldr w8, [x28, #48]
    str x8, [x28]
    mov x14, #8
    str x14, [x28, #8]
    ldr x0, [x28, #80]
    ldr w1, [x19, #20]    // mov esi, [rbx + VE_UV_STRIDE]
    mov x2, x0
    mov w3, w1
    ldr w4, [x28, #104]
    ldr w5, [x28, #52]
    call vp8e_pred_nxn
    add x28, x28, #16

    sub x28, x28, #16
    ldr w8, [x28, #48]
    str x8, [x28]
    mov x14, #8
    str x14, [x28, #8]
    ldr x0, [x28, #96]
    ldr w1, [x19, #20]    // mov esi, [rbx + VE_UV_STRIDE]
    mov x2, x0
    mov w3, w1
    ldr w4, [x28, #104]
    ldr w5, [x28, #52]
    call vp8e_pred_nxn
    add x28, x28, #16

    add x0, x19, #128    // lea rdi, [rbx + VE_PART0]
    ldr w1, [x28, #88]
    call vp8e_write_uvmode

// --- 4c. Forward 4x4 DCT on all 16 Y subblocks, gather DC into VE_Y2_DC_IN ---
    mov w22, #0    // by = 0..3
vp8_encode_keyframe.fdct_y_r:
    cmp w22, #4
    b.hs vp8_encode_keyframe.do_y2
    mov w23, #0    // bx = 0..3
vp8_encode_keyframe.fdct_y_c:
    cmp w23, #4
    b.hs vp8_encode_keyframe.fdct_y_rn
    ldr w3, [x19, #16]    // mov ecx, [rbx + VE_Y_STRIDE]
    mov w8, w22
    lsl w8, w8, #2
    mul x8, x3, x8
    add x8, x8, x23, lsl #2
    ldr x0, [x28, #40]
    add x0, x0, x8    // src_y_blk
    ldr x2, [x28, #48]
    add x2, x2, x8    // pred (in rec_y_blk)
    mov w1, w3
    mov w24, w22
    lsl w24, w24, #2
    add w24, w24, w23    // idx = by*4 + bx
    mov w8, w24
    lsl w8, w8, #6    // * 64 bytes
    add x4, x19, x8    // lea r8, [rbx + VE_Y1_COEFFS + rax]
    add x4, x4, #448
    call vp8e_fdct4x4
// Store DC into VE_Y2_DC_IN[idx]
    mov w8, w24
    lsl w8, w8, #6
    add x16, x19, x8    // mov eax, [rbx + VE_Y1_COEFFS + rax]
    ldr w8, [x16, #448]
    add x16, x19, x24, lsl #2    // mov [rbx + VE_Y2_DC_IN + r15*4], eax
    str w8, [x16, #256]
    add w23, w23, #1
    b vp8_encode_keyframe.fdct_y_c
vp8_encode_keyframe.fdct_y_rn:
    add w22, w22, #1
    b vp8_encode_keyframe.fdct_y_r

vp8_encode_keyframe.do_y2:
// Forward 4x4 WHT on VE_Y2_DC_IN -> VE_Y2_WHT
    add x0, x19, #256    // lea rdi, [rbx + VE_Y2_DC_IN]
    add x1, x19, #320    // lea rsi, [rbx + VE_Y2_WHT]
    mov w2, #0    // is_inv = 0
    call vp8e_wht4x4

// Quantize & encode Y2 (plane 1, first_coeff=0)
    ldr x4, [x19, #88]    // mov r8, [rbx + VE_ABOVE_NZY2]
    ldr w8, [x28, #36]
    ldrb w4, [x4, x8]
    ldrb w3, [x19, #116]    // movzx ecx, byte [rbx + VE_LEFT_NZY2]
    add w4, w4, w3
    sub x28, x28, #16
    mov x14, #21    // mov qword [rsp], VP8E_Q_Y2_AC
    str x14, [x28]
    add x0, x19, #176    // lea rdi, [rbx + VE_PART1]
    add x1, x19, #320    // lea rsi, [rbx + VE_Y2_WHT]
    mov w2, #1    // plane = 1 (Y2)
    mov w3, #0    // first_coeff = 0
    mov w5, #26    // mov r9d, VP8E_Q_Y2_DC
    call vp8e_encode_block
    add x28, x28, #16

    ldr x4, [x19, #88]    // mov r8, [rbx + VE_ABOVE_NZY2]
    ldr w3, [x28, #36]
    strb w8, [x4, x3]
    strb w8, [x19, #116]    // mov [rbx + VE_LEFT_NZY2], al

    cbz w8, vp8_encode_keyframe.y2_is_zero
    add x0, x19, #320    // lea rdi, [rbx + VE_Y2_WHT]
    add x1, x19, #384    // lea rsi, [rbx + VE_Y2_RECON]
    mov w2, #1    // is_inv = 1 (exact IWHT)
    call vp8e_wht4x4
    b vp8_encode_keyframe.do_y1
vp8_encode_keyframe.y2_is_zero:
    add x0, x19, #384    // lea rdi, [rbx + VE_Y2_RECON]
    mov w1, #64
    call mem_zero

// --- 4d. Encode & Reconstruct 16 Y1 Subblocks (plane 0, first_coeff=1) ---
vp8_encode_keyframe.do_y1:
    mov w22, #0    // by = 0..3
vp8_encode_keyframe.y1_r:
    cmp w22, #4
    b.hs vp8_encode_keyframe.do_u
    mov w23, #0    // bx = 0..3
vp8_encode_keyframe.y1_c:
    cmp w23, #4
    b.hs vp8_encode_keyframe.y1_rn
    ldr x4, [x19, #80]    // mov r8, [rbx + VE_ABOVE_NZY]
    ldr w8, [x28, #36]
    lsl w8, w8, #2
    add w8, w8, w23
    ldrb w4, [x4, x8]
    add x16, x19, x22    // movzx ecx, byte [rbx + VE_LEFT_NZY + r13]
    ldrb w3, [x16, #112]
    add w4, w4, w3

    mov w24, w22
    lsl w24, w24, #2
    add w24, w24, w23    // idx
    mov w8, w24
    lsl w8, w8, #6
    add x1, x19, x8    // lea rsi, [rbx + VE_Y1_COEFFS + rax]
    add x1, x1, #448

    sub x28, x28, #16
    mov x14, #14    // mov qword [rsp], VP8E_Q_Y1_AC
    str x14, [x28]
    add x0, x19, #176    // lea rdi, [rbx + VE_PART1]
    mov w2, #0    // plane = 0 (Y after Y2)
    mov w3, #1    // first_coeff = 1
    mov w5, #13    // mov r9d, VP8E_Q_Y1_DC
    call vp8e_encode_block
    add x28, x28, #16

    ldr x4, [x19, #80]    // mov r8, [rbx + VE_ABOVE_NZY]
    ldr w3, [x28, #36]
    lsl w3, w3, #2
    add w3, w3, w23
    strb w8, [x4, x3]
    add x16, x19, x22    // mov [rbx + VE_LEFT_NZY + r13], al
    strb w8, [x16, #112]

// Insert reconstructed Y2 DC into coeff[0] & IDCT add onto rec_y_blk
    mov w3, w24
    lsl w3, w3, #6
    add x0, x19, x3    // lea rdi, [rbx + VE_Y1_COEFFS + rcx]
    add x0, x0, #448
    add x16, x19, x24, lsl #2    // mov edx, [rbx + VE_Y2_RECON + r15*4]
    ldr w2, [x16, #384]
    str w2, [x0]
    orr w8, w8, w2
    cmp w8, #0
    b.eq vp8_encode_keyframe.y1_cn

    ldr w2, [x19, #16]    // mov edx, [rbx + VE_Y_STRIDE]
    mov w8, w22
    lsl w8, w8, #2
    mul x8, x2, x8
    add x1, x8, x23, lsl #2
    ldr x15, [x28, #48]    // rec_y_blk
    add x1, x1, x15
    call vp8e_idct4x4_add
vp8_encode_keyframe.y1_cn:
    add w23, w23, #1
    b vp8_encode_keyframe.y1_c
vp8_encode_keyframe.y1_rn:
    add w22, w22, #1
    b vp8_encode_keyframe.y1_r

// --- 4e. Encode & Reconstruct 4 U Subblocks (plane 2, first_coeff=0) ---
vp8_encode_keyframe.do_u:
    mov w22, #0    // by = 0..1
vp8_encode_keyframe.u_r:
    cmp w22, #2
    b.hs vp8_encode_keyframe.do_v
    mov w23, #0    // bx = 0..1
vp8_encode_keyframe.u_c:
    cmp w23, #2
    b.hs vp8_encode_keyframe.u_rn
    ldr w3, [x19, #20]    // mov ecx, [rbx + VE_UV_STRIDE]
    mov w8, w22
    lsl w8, w8, #2
    mul x8, x3, x8
    add x8, x8, x23, lsl #2
    ldr x0, [x28, #56]
    add x0, x0, x8    // src_u_blk
    ldr x2, [x28, #64]
    add x2, x2, x8    // rec_u_blk
    mov w1, w3
    add x4, x19, #1472    // lea r8, [rbx + VE_TMP_BLK]
    str x2, [x28, #-8]!    // save rec_u_blk
    call vp8e_fdct4x4

    ldr x4, [x19, #96]    // mov r8, [rbx + VE_ABOVE_NZU]
    ldr w8, [x28, #44]
    lsl w8, w8, #1
    add w8, w8, w23
    ldrb w4, [x4, x8]
    add x16, x19, x22    // movzx ecx, byte [rbx + VE_LEFT_NZU + r13]
    ldrb w3, [x16, #120]
    add w4, w4, w3
    sub x28, x28, #16
    mov x14, #14    // mov qword [rsp], VP8E_Q_UV_AC
    str x14, [x28]
    add x0, x19, #176    // lea rdi, [rbx + VE_PART1]
    add x1, x19, #1472    // lea rsi, [rbx + VE_TMP_BLK]
    mov w2, #2    // plane = 2 (chroma)
    mov w3, #0
    mov w5, #13    // mov r9d, VP8E_Q_UV_DC
    call vp8e_encode_block
    add x28, x28, #16
    ldr x1, [x28], #8    // rec_u_blk

    ldr x4, [x19, #96]    // mov r8, [rbx + VE_ABOVE_NZU]
    ldr w3, [x28, #36]
    lsl w3, w3, #1
    add w3, w3, w23
    strb w8, [x4, x3]
    add x16, x19, x22    // mov [rbx + VE_LEFT_NZU + r13], al
    strb w8, [x16, #120]

    cbz w8, vp8_encode_keyframe.u_cn
    add x0, x19, #1472    // lea rdi, [rbx + VE_TMP_BLK]
    ldr w2, [x19, #20]    // mov edx, [rbx + VE_UV_STRIDE]
    call vp8e_idct4x4_add
vp8_encode_keyframe.u_cn:
    add w23, w23, #1
    b vp8_encode_keyframe.u_c
vp8_encode_keyframe.u_rn:
    add w22, w22, #1
    b vp8_encode_keyframe.u_r

// --- 4f. Encode & Reconstruct 4 V Subblocks (plane 2, first_coeff=0) ---
vp8_encode_keyframe.do_v:
    mov w22, #0
vp8_encode_keyframe.v_r:
    cmp w22, #2
    b.hs vp8_encode_keyframe.mb_col_next
    mov w23, #0
vp8_encode_keyframe.v_c:
    cmp w23, #2
    b.hs vp8_encode_keyframe.v_rn
    ldr w3, [x19, #20]    // mov ecx, [rbx + VE_UV_STRIDE]
    mov w8, w22
    lsl w8, w8, #2
    mul x8, x3, x8
    add x8, x8, x23, lsl #2
    ldr x0, [x28, #72]
    add x0, x0, x8
    ldr x2, [x28, #80]
    add x2, x2, x8
    mov w1, w3
    add x4, x19, #1472    // lea r8, [rbx + VE_TMP_BLK]
    str x2, [x28, #-8]!
    call vp8e_fdct4x4

    ldr x4, [x19, #104]    // mov r8, [rbx + VE_ABOVE_NZV]
    ldr w8, [x28, #44]
    lsl w8, w8, #1
    add w8, w8, w23
    ldrb w4, [x4, x8]
    add x16, x19, x22    // movzx ecx, byte [rbx + VE_LEFT_NZV + r13]
    ldrb w3, [x16, #124]
    add w4, w4, w3
    sub x28, x28, #16
    mov x14, #14    // mov qword [rsp], VP8E_Q_UV_AC
    str x14, [x28]
    add x0, x19, #176    // lea rdi, [rbx + VE_PART1]
    add x1, x19, #1472    // lea rsi, [rbx + VE_TMP_BLK]
    mov w2, #2
    mov w3, #0
    mov w5, #13    // mov r9d, VP8E_Q_UV_DC
    call vp8e_encode_block
    add x28, x28, #16
    ldr x1, [x28], #8

    ldr x4, [x19, #104]    // mov r8, [rbx + VE_ABOVE_NZV]
    ldr w3, [x28, #36]
    lsl w3, w3, #1
    add w3, w3, w23
    strb w8, [x4, x3]
    add x16, x19, x22    // mov [rbx + VE_LEFT_NZV + r13], al
    strb w8, [x16, #124]

    cbz w8, vp8_encode_keyframe.v_cn
    add x0, x19, #1472    // lea rdi, [rbx + VE_TMP_BLK]
    ldr w2, [x19, #20]    // mov edx, [rbx + VE_UV_STRIDE]
    call vp8e_idct4x4_add
vp8_encode_keyframe.v_cn:
    add w23, w23, #1
    b vp8_encode_keyframe.v_c
vp8_encode_keyframe.v_rn:
    add w22, w22, #1
    b vp8_encode_keyframe.v_r

vp8_encode_keyframe.mb_col_next:
    ldr w14, [x28, #36]
    add w14, w14, #1
    str w14, [x28, #36]
    b vp8_encode_keyframe.mb_col
vp8_encode_keyframe.mb_row_next:
    ldr w14, [x28, #32]
    add w14, w14, #1
    str w14, [x28, #32]
    b vp8_encode_keyframe.mb_row

// ------------------------------------------------------------------------
// 5. Flush Both Partitions & Assemble Complete RFC 6386 VP8 Keyframe
// ------------------------------------------------------------------------
vp8_encode_keyframe.enc_done:
    add x0, x19, #128    // lea rdi, [rbx + VE_PART0]
    call vp8e_flush_bool
    add x0, x19, #176    // lea rdi, [rbx + VE_PART1]
    call vp8e_flush_bool

    // cmp dword [rbx + VE_PART0 + BE_ERR], 0
    ldr w14, [x19, #164]
    cbnz w14, vp8_encode_keyframe.fail
    // cmp dword [rbx + VE_PART1 + BE_ERR], 0
    ldr w14, [x19, #212]
    cbnz w14, vp8_encode_keyframe.fail

    ldr x21, [x19, #136]    // mov r12, [rbx + VE_PART0 + BE_POS]  ; p0_len
    ldr x22, [x19, #184]    // mov r13, [rbx + VE_PART1 + BE_POS]  ; p1_len
    mov x13, #0x7ffff    // 19-bit first_part_size limit
    cmp x21, x13
    b.hi vp8_encode_keyframe.fail

    add x23, x21, x22    // total_len = 10 + p0_len + p1_len
    add x23, x23, #10
    ldr x15, [x28, #16]    // <= out_cap?
    cmp x23, x15
    b.hi vp8_encode_keyframe.fail

    ldr x24, [x28, #8]    // out_buf
// 3-byte uncompressed frame tag: (p0_len << 5) | 0x10 (keyframe, v0, show=1)
    mov w8, w21
    lsl w8, w8, #5
    orr w8, w8, #0x10
    strb w8, [x24]
    lsr w8, w8, #8
    strb w8, [x24, #1]
    lsr w8, w8, #8
    strb w8, [x24, #2]

// Keyframe start code 0x9D 0x01 0x2A
    mov w14, #157
    strb w14, [x24, #3]
    mov w14, #1
    strb w14, [x24, #4]
    mov w14, #42
    strb w14, [x24, #5]

// 14-bit width & height (LE)
    ldr w8, [x28, #24]
    and w8, w8, #0x3fff
    strh w8, [x24, #6]
    ldr w8, [x28, #28]
    and w8, w8, #0x3fff
    strh w8, [x24, #8]

// Copy Partition 0
    add x0, x24, #10
    ldr x1, [x28, #96]
    mov x2, x21
    call mem_copy

// Copy Partition 1
    add x0, x24, x21
    add x0, x0, #10
    ldr x1, [x28, #104]
    mov x2, x22
    call mem_copy

    mov x24, x23    // return total_len
    b vp8_encode_keyframe.cleanup

vp8_encode_keyframe.fail:
    mov x24, #-1

vp8_encode_keyframe.cleanup:
    cbz x19, vp8_encode_keyframe.ret
    mov x0, x19
    ldr x1, [x19, #24]    // mov rsi, [rbx + VE_SLAB_SIZE]
    call mem_free_pages
vp8_encode_keyframe.ret:
    mov x8, x24
    add x28, x28, #136
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// SECTION 7: Public Export — vp8_enc_test_pattern
// vp8_enc_test_pattern(rdi=bgra_pixels, esi=w, edx=h, ecx=frame_num) -> void
// Draws a crisp animated virtual-camera test pattern:
//   - Smooth colorful shifting gradient background
//   - Top SMPTE-style 8 color bars
//   - Moving bright orange/cyan filled circle + sliding magenta rectangle
//   - Bottom animated timestamp progress bar + binary frame counter blocks
// ============================================================================
vp8_enc_test_pattern:
    stp x20, x19, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40
// Locals: [0]=cx, [4]=cy, [8]=rx, [12]=ry, [16]=bar_h, [20]=ts_y, [24]=prog_x, [28]=rad2

    cbz x0, vp8_enc_test_pattern.done
    cmp w1, #1
    b.lt vp8_enc_test_pattern.done
    cmp w2, #1
    b.lt vp8_enc_test_pattern.done

    mov x19, x0    // bgra
    mov w21, w1    // w
    mov w22, w2    // h
    mov w23, w3    // frame_num

// bar_h = (h / 7) & ~1 (2px aligned for crisp 4:2:0 chroma edges)
    mov w8, w22
    mov w2, #0
    mov w3, #7
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    and w8, w8, #0xfffffffe
    str w8, [x28, #16]

// ts_y = (h - bar_h) & ~1 (bottom timestamp bar region)
    mov w8, w22
    ldr w15, [x28, #16]
    sub w8, w8, w15
    and w8, w8, #0xfffffffe
    str w8, [x28, #20]

// Circle center cx = ((frame_num * 17 + 40) % max(1, w - 32)) + 16
    mov w8, w23
    mov w13, #17
    mul w8, w8, w13
    add w8, w8, #40
    mov w3, w21
    sub w3, w3, #32
    cmp w3, #1
    b.ge vp8_enc_test_pattern.cx_mod
    mov w3, #1
vp8_enc_test_pattern.cx_mod:
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w2, w2, #16
    str w2, [x28]    // cx

// cy = ((frame_num * 11 + 36) % max(1, h - 48)) + 24
    mov w8, w23
    mov w13, #11
    mul w8, w8, w13
    add w8, w8, #36
    mov w3, w22
    sub w3, w3, #48
    cmp w3, #1
    b.ge vp8_enc_test_pattern.cy_mod
    mov w3, #1
vp8_enc_test_pattern.cy_mod:
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w2, w2, #24
    str w2, [x28, #4]    // cy

// rad = min(w, h) / 6; rad2 = rad * rad
    mov w8, w21
    cmp w8, w22
    b.le vp8_enc_test_pattern.r_min
    mov w8, w22
vp8_enc_test_pattern.r_min:
    mov w2, #0
    mov w3, #6
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mul w8, w8, w8
    str w8, [x28, #28]    // rad2

// Sliding rect rx = (((frame_num * 23 + 12) % max(1, w - 40)) + 8) & ~1, ry = (h/2 - 12) & ~1
    mov w8, w23
    mov w13, #23
    mul w8, w8, w13
    add w8, w8, #12
    mov w3, w21
    sub w3, w3, #40
    cmp w3, #1
    b.ge vp8_enc_test_pattern.rx_mod
    mov w3, #1
vp8_enc_test_pattern.rx_mod:
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w2, w2, #8
    and w2, w2, #0xfffffffe
    str w2, [x28, #8]    // rx
    mov w8, w22
    lsr w8, w8, #1
    sub w8, w8, #12
    and w8, w8, #0xfffffffe
    str w8, [x28, #12]    // ry

// Progress bar width = (((frame_num * 13) % max(1, w))) & ~1
    mov w8, w23
    mov w13, #13
    mul w8, w8, w13
    mov w2, #0
    mov w15, w21
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    and w2, w2, #0xfffffffe
    str w2, [x28, #24]    // prog_x

// Pixel loop: y = 0..h-1, x = 0..w-1
    mov w24, #0    // y
vp8_enc_test_pattern.y_lp:
    cmp w24, w22
    b.hs vp8_enc_test_pattern.done
    mov w20, #0    // x
vp8_enc_test_pattern.x_lp:
    cmp w20, w21
    b.hs vp8_enc_test_pattern.y_next

// 1. Top color bars (y < bar_h)
    ldr w15, [x28, #16]
    cmp w24, w15
    b.hs vp8_enc_test_pattern.chk_ts
    mov w8, w20
    lsl w8, w8, #3
    mov w2, #0
    mov w15, w21    // bar index 0..7
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    and w8, w8, #0x7
    adrp x3, vp8e_bars_bgra
    add x3, x3, :lo12:vp8e_bars_bgra
    ldr w8, [x3, x8, lsl #2]
    b vp8_enc_test_pattern.put_pix

vp8_enc_test_pattern.chk_ts:
// 2. Bottom timestamp & binary frame counter bar (y >= ts_y)
    ldr w15, [x28, #20]
    cmp w24, w15
    b.lo vp8_enc_test_pattern.bg_grad
// Dark bar background with cyan progress fill + bright green bit blocks for frame_num
    movz w8, #0x1a2a
    movk w8, #0xff12, lsl #16
    ldr w15, [x28, #24]
    cmp w20, w15
    b.hs vp8_enc_test_pattern.ts_bits
    movz w8, #0xb8e8
    movk w8, #0xff28, lsl #16
vp8_enc_test_pattern.ts_bits:
// Upper half of timestamp bar: 8 binary bit cells of (frame_num + 1)
    mov w3, w24
    ldr w15, [x28, #20]
    sub w3, w3, w15
    cmp w3, #6
    b.hs vp8_enc_test_pattern.put_pix
    mov w3, w20
    lsr w3, w3, #4    // bit cell index = x / 16
    cmp w3, #8
    b.hs vp8_enc_test_pattern.put_pix
    mov w2, w23
    add w2, w2, #1
    lsr w2, w2, w3
    tst w2, #0x1
    b.eq vp8_enc_test_pattern.put_pix
    movz w8, #0xe888
    movk w8, #0xff34, lsl #16
    b vp8_enc_test_pattern.put_pix

vp8_enc_test_pattern.bg_grad:
// 3. Smooth colorful animated gradient background
// R = clamp(x * 160 / w + (frame_num % 16) * 5, 0, 255)
    mov w8, w20
    mov w13, #160
    mul w8, w8, w13
    mov w2, #0
    mov w15, w21
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w4, w23
    and w4, w4, #0xf
    mov w13, #5
    mul w4, w4, w13
    add w8, w8, w4
    call vp8e_clamp_u8
    mov w5, w8    // R

// G = (y * 190 / h + 30) & 255
    mov w8, w24
    mov w13, #190
    mul w8, w8, w13
    mov w2, #0
    mov w15, w22
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w8, w8, #30
    and w8, w8, #0xff
    mov w9, w8    // G

// B = (220 - (x * 160 / w) + (y * 60 / h)) clamped
    mov w8, w20
    mov w13, #160
    mul w8, w8, w13
    mov w2, #0
    mov w15, w21
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w10, #220
    sub w10, w10, w8
    mov w8, w24
    mov w13, #60
    mul w8, w8, w13
    mov w2, #0
    mov w15, w22
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w10, w10, w8
    mov w8, w10
    call vp8e_clamp_u8
    mov w10, w8    // B

// Pack 0xFF000000 | (R<<16) | (G<<8) | B
    lsl w5, w5, #16
    lsl w9, w9, #8
    mov w8, #0xff000000
    orr w8, w8, w5
    orr w8, w8, w9
    orr w8, w8, w10

// 4. Sliding colored rectangle (width=32, height=24)
    mov w3, w20
    ldr w15, [x28, #8]
    sub w3, w3, w15
    cmp w3, #32
    b.hs vp8_enc_test_pattern.chk_circ
    mov w3, w24
    ldr w15, [x28, #12]
    sub w3, w3, w15
    cmp w3, #24
    b.hs vp8_enc_test_pattern.chk_circ
    movz w8, #0x40b8    // bright magenta/pink rectangle
    movk w8, #0xffe8, lsl #16

vp8_enc_test_pattern.chk_circ:
// 5. Moving bright golden-orange circle
    mov w3, w20
    ldr w15, [x28]
    sub w3, w3, w15
    mul w3, w3, w3
    mov w2, w24
    ldr w15, [x28, #4]
    sub w2, w2, w15
    mul w2, w2, w2
    add w3, w3, w2
    ldr w15, [x28, #28]
    cmp w3, w15
    b.hi vp8_enc_test_pattern.put_pix
    mov w8, #-20448    // bright gold circle

vp8_enc_test_pattern.put_pix:
    str w8, [x19]
    add x19, x19, #4
    add w20, w20, #1
    b vp8_enc_test_pattern.x_lp
vp8_enc_test_pattern.y_next:
    add w24, w24, #1
    b vp8_enc_test_pattern.y_lp

vp8_enc_test_pattern.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x20, x19, [x28], #16
    return
