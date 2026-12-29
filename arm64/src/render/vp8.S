// Translated from src/render/vp8.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/vp8.asm - Pure x86-64 RFC 6386 VP8 Decoder, WebP Decoder & WebM Demuxer
// Complete keyframe VP8 decoder: boolean arithmetic range decoder, partition 0
// header + segmentation + dequant + token prob updates, 16x16 Y / 8x8 UV / 4x4
// B_PRED (all 10 modes), DCT/WHT token decoding, IWHT4x4, IDCT4x4, loop filter,
// SSE2 YUV420->BGRA conversion, RIFF/WebP container parser, and EBML/Matroska
// WebM <video> demuxer + multi-frame playback engine.
// Zero C, zero libc, zero libwebp, zero libvpx, zero external libraries.

// ============================================================================
// Constants & Limits
// ============================================================================

// BoolDec struct (32 bytes)

// Vp8Dec Context Layout (4096 bytes)

// Per-segment dequant table: 4 segments * 6 dwords (24 B each = 96 B)
// Offsets within segment: +0=y1_dc, +4=y1_ac, +8=y2_dc, +12=y2_ac, +16=uv_dc, +20=uv_ac

// WebM Multi-Frame Video Slot Struct (64 bytes, up to 8 concurrent videos)

// Intra Prediction Mode IDs (RFC 6386 Section 11)

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_webm_videos:
    .skip 512

.section .rodata, "a", %progbits
.balign 16
.balign 16
// SSE2 YUV420->BGRA BT.601 studio swing constants (8x int16, scaled by 64 so products never overflow int16!)
yuv_c16:
    .rept 8
    .hword 16
    .endr
yuv_c32:
    .rept 8
    .hword 32
    .endr
yuv_c128:
    .rept 8
    .hword 128
    .endr
yuv_c75:
    .rept 8
    .hword 75
    .endr
yuv_c102:
    .rept 8
    .hword 102
    .endr
yuv_c_m25:
    .rept 8
    .hword -25
    .endr
yuv_c_m52:
    .rept 8
    .hword -52
    .endr
yuv_c129:
    .rept 8
    .hword 129
    .endr
yuv_alpha_ff:
    .rept 4
    .word 0xff000000
    .endr

// VP8 Trees (signed 8-bit: positive = even child index, <= 0 = -leaf_value)
vp8_segment_tree:
    .byte 2, 4, 0, -1, -2, -3

vp8_kf_ymode_tree:
    .byte -4, 2, 4, 6, 0, -1, -2, -3
vp8_kf_ymode_probs:
    .byte 145, 156, 163, 128

vp8_uv_mode_tree:
    .byte 0, 2, -1, 4, -2, -3
vp8_kf_uv_mode_probs:
    .byte 142, 114, 183

vp8_bmode_tree:
    .byte 0, 2
    .byte -1, 4
    .byte -2, 6
    .byte 8, 12
    .byte -3, 10
    .byte -5, -6
    .byte -4, 14
    .byte -7, 16
    .byte -8, -9

// Map 16x16 y_mode (DC=0, V=1, H=2, TM=3) -> 4x4 B_*_PRED for above/left context
vp8_ymode_to_bmode:
    .byte 0, 2, 3, 1

// Token scan order & coefficient bands (RFC 6386 Section 13.1 & 13.3)
vp8_zigzag:
    .byte 0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15
vp8_coeff_bands:
    .byte 0, 1, 2, 3, 6, 4, 5, 6, 6, 6, 6, 6, 6, 6, 6, 7

// Extra-bit probability tables for token categories 1..6 (0-terminated)
vp8_pcat1:
    .byte 159, 0
vp8_pcat2:
    .byte 165, 145, 0
vp8_pcat3:
    .byte 173, 148, 140, 0
vp8_pcat4:
    .byte 176, 155, 140, 135, 0
vp8_pcat5:
    .byte 180, 157, 141, 134, 130, 0
vp8_pcat6:
    .byte 254, 254, 243, 230, 196, 177, 153, 140, 133, 130, 129, 0

vp8_dc_qlookup:
    .hword 4, 5, 6, 7, 8, 9, 10, 10, 11, 12, 13, 14, 15, 16, 17, 17
    .hword 18, 19, 20, 20, 21, 21, 22, 22, 23, 23, 24, 25, 25, 26, 27, 28
    .hword 29, 30, 31, 32, 33, 34, 35, 36, 37, 37, 38, 39, 40, 41, 42, 43
    .hword 44, 45, 46, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58
    .hword 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74
    .hword 75, 76, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89
    .hword 91, 93, 95, 96, 98, 100, 101, 102, 104, 106, 108, 110, 112, 114, 116, 118
    .hword 122, 124, 126, 128, 130, 132, 134, 136, 138, 140, 143, 145, 148, 151, 154, 157

vp8_ac_qlookup:
    .hword 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19
    .hword 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35
    .hword 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51
    .hword 52, 53, 54, 55, 56, 57, 58, 60, 62, 64, 66, 68, 70, 72, 74, 76
    .hword 78, 80, 82, 84, 86, 88, 90, 92, 94, 96, 98, 100, 102, 104, 106, 108
    .hword 110, 112, 114, 116, 119, 122, 125, 128, 131, 134, 137, 140, 143, 146, 149, 152
    .hword 155, 158, 161, 164, 167, 170, 173, 177, 181, 185, 189, 193, 197, 201, 205, 209
    .hword 213, 217, 221, 225, 229, 234, 239, 245, 249, 254, 259, 264, 269, 274, 279, 284

vp8_kf_bmode_probs:
    .byte 231, 120, 48, 89, 115, 113, 120, 152, 112
    .byte 152, 179, 64, 126, 170, 118, 46, 70, 95
    .byte 175, 69, 143, 80, 85, 82, 72, 155, 103
    .byte 56, 58, 10, 171, 218, 189, 17, 13, 152
    .byte 144, 71, 10, 38, 171, 213, 144, 34, 26
    .byte 114, 26, 17, 163, 44, 195, 21, 10, 173
    .byte 121, 24, 80, 195, 26, 62, 44, 64, 85
    .byte 170, 46, 55, 19, 136, 160, 33, 206, 71
    .byte 63, 20, 8, 114, 114, 208, 12, 9, 226
    .byte 81, 40, 11, 96, 182, 84, 29, 16, 36
    .byte 134, 183, 89, 137, 98, 101, 106, 165, 148
    .byte 72, 187, 100, 130, 157, 111, 32, 75, 80
    .byte 66, 102, 167, 99, 74, 62, 40, 234, 128
    .byte 41, 53, 9, 178, 241, 141, 26, 8, 107
    .byte 104, 79, 12, 27, 217, 255, 87, 17, 7
    .byte 74, 43, 26, 146, 73, 166, 49, 23, 157
    .byte 65, 38, 105, 160, 51, 52, 31, 115, 128
    .byte 87, 68, 71, 44, 114, 51, 15, 186, 23
    .byte 47, 41, 14, 110, 182, 183, 21, 17, 194
    .byte 66, 45, 25, 102, 197, 189, 23, 18, 22
    .byte 88, 88, 147, 150, 42, 46, 45, 196, 205
    .byte 43, 97, 183, 117, 85, 38, 35, 179, 61
    .byte 39, 53, 200, 87, 26, 21, 43, 232, 171
    .byte 56, 34, 51, 104, 114, 102, 29, 93, 77
    .byte 107, 54, 32, 26, 51, 1, 81, 43, 31
    .byte 39, 28, 85, 171, 58, 165, 90, 98, 64
    .byte 34, 22, 116, 206, 23, 34, 43, 166, 73
    .byte 68, 25, 106, 22, 64, 171, 36, 225, 114
    .byte 34, 19, 21, 102, 132, 188, 16, 76, 124
    .byte 62, 18, 78, 95, 85, 57, 50, 48, 51
    .byte 193, 101, 35, 159, 215, 111, 89, 46, 111
    .byte 60, 148, 31, 172, 219, 228, 21, 18, 111
    .byte 112, 113, 77, 85, 179, 255, 38, 120, 114
    .byte 40, 42, 1, 196, 245, 209, 10, 25, 109
    .byte 100, 80, 8, 43, 154, 1, 51, 26, 71
    .byte 88, 43, 29, 140, 166, 213, 37, 43, 154
    .byte 61, 63, 30, 155, 67, 45, 68, 1, 209
    .byte 142, 78, 78, 16, 255, 128, 34, 197, 171
    .byte 41, 40, 5, 102, 211, 183, 4, 1, 221
    .byte 51, 50, 17, 168, 209, 192, 23, 25, 82
    .byte 125, 98, 42, 88, 104, 85, 117, 175, 82
    .byte 95, 84, 53, 89, 128, 100, 113, 101, 45
    .byte 75, 79, 123, 47, 51, 128, 81, 171, 1
    .byte 57, 17, 5, 71, 102, 57, 53, 41, 49
    .byte 115, 21, 2, 10, 102, 255, 166, 23, 6
    .byte 38, 33, 13, 121, 57, 73, 26, 1, 85
    .byte 41, 10, 67, 138, 77, 110, 90, 47, 114
    .byte 101, 29, 16, 10, 85, 128, 101, 196, 26
    .byte 57, 18, 10, 102, 102, 213, 34, 20, 43
    .byte 117, 20, 15, 36, 163, 128, 68, 1, 26
    .byte 138, 31, 36, 171, 27, 166, 38, 44, 229
    .byte 67, 87, 58, 169, 82, 115, 26, 59, 179
    .byte 63, 59, 90, 180, 59, 166, 93, 73, 154
    .byte 40, 40, 21, 116, 143, 209, 34, 39, 175
    .byte 57, 46, 22, 24, 128, 1, 54, 17, 37
    .byte 47, 15, 16, 183, 34, 223, 49, 45, 183
    .byte 46, 17, 33, 183, 6, 98, 15, 32, 183
    .byte 65, 32, 73, 115, 28, 128, 23, 128, 205
    .byte 40, 3, 9, 115, 51, 192, 18, 6, 223
    .byte 87, 37, 9, 115, 59, 77, 64, 21, 47
    .byte 104, 55, 44, 218, 9, 54, 53, 130, 226
    .byte 64, 90, 70, 205, 40, 41, 23, 26, 57
    .byte 54, 57, 112, 184, 5, 41, 38, 166, 213
    .byte 30, 34, 26, 133, 152, 116, 10, 32, 134
    .byte 75, 32, 12, 51, 192, 255, 160, 43, 51
    .byte 39, 19, 53, 221, 26, 114, 32, 73, 255
    .byte 31, 9, 65, 234, 2, 15, 1, 118, 73
    .byte 88, 31, 35, 67, 102, 85, 55, 186, 85
    .byte 56, 21, 23, 111, 59, 205, 45, 37, 192
    .byte 55, 38, 70, 124, 73, 102, 1, 34, 98
    .byte 102, 61, 71, 37, 34, 53, 31, 243, 192
    .byte 69, 60, 71, 38, 73, 119, 28, 222, 37
    .byte 68, 45, 128, 34, 1, 47, 11, 245, 171
    .byte 62, 17, 19, 70, 146, 85, 55, 62, 70
    .byte 75, 15, 9, 9, 64, 255, 184, 119, 16
    .byte 37, 43, 37, 154, 100, 163, 85, 160, 1
    .byte 63, 9, 92, 136, 28, 64, 32, 201, 85
    .byte 86, 6, 28, 5, 64, 255, 25, 248, 1
    .byte 56, 8, 17, 132, 137, 255, 55, 116, 128
    .byte 58, 15, 20, 82, 135, 57, 26, 121, 40
    .byte 164, 50, 31, 137, 154, 133, 25, 35, 218
    .byte 51, 103, 44, 131, 131, 123, 31, 6, 158
    .byte 86, 40, 64, 135, 148, 224, 45, 183, 128
    .byte 22, 26, 17, 131, 240, 154, 14, 1, 209
    .byte 83, 12, 13, 54, 192, 255, 68, 47, 28
    .byte 45, 16, 21, 91, 64, 222, 7, 1, 197
    .byte 56, 21, 39, 155, 60, 138, 23, 102, 213
    .byte 85, 26, 85, 85, 128, 128, 32, 146, 171
    .byte 18, 11, 7, 63, 144, 171, 4, 4, 246
    .byte 35, 27, 10, 146, 174, 171, 12, 26, 128
    .byte 190, 80, 35, 99, 180, 80, 126, 54, 45
    .byte 85, 126, 47, 87, 176, 51, 41, 20, 32
    .byte 101, 75, 128, 139, 118, 146, 116, 128, 85
    .byte 56, 41, 15, 176, 236, 85, 37, 9, 62
    .byte 146, 36, 19, 30, 171, 255, 97, 27, 20
    .byte 71, 30, 17, 119, 118, 255, 17, 18, 138
    .byte 101, 38, 60, 138, 55, 70, 43, 26, 142
    .byte 138, 45, 61, 62, 219, 1, 81, 188, 64
    .byte 32, 41, 20, 117, 151, 142, 20, 21, 163
    .byte 112, 19, 12, 61, 195, 128, 48, 4, 24

vp8_default_coeff_probs:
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

vp8_coeff_update_probs:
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

.section .text, "ax", %progbits
.balign 16

.global vp8_decode_frame
.global webp_decode
.global webm_decode
.global webm_tick_videos
.global webm_reset_videos
.global vp8_bool_init
.global vp8_read_bool
.global vp8_read_lit
.global vp8_read_signed
.global vp8_read_tree

// ============================================================================
// Boolean Arithmetic Range Decoder (RFC 6386 Section 7.3)
// ============================================================================

// vp8_bool_init(rdi=bd, rsi=buf, rdx=len)
vp8_bool_init:
    str x1, [x0]    // mov [rdi + BD_PTR], rsi
    add x8, x1, x2
    str x8, [x0, #8]    // mov [rdi + BD_END], rax
    mov w14, #255    // mov dword [rdi + BD_RANGE], 255
    str w14, [x0, #20]
    str wzr, [x0, #24]    // mov dword [rdi + BD_BITCNT], 0
    mov w8, #0
    ldr x15, [x0, #8]    // cmp rsi, [rdi + BD_END]
    cmp x1, x15
    b.hs vp8_bool_init.store
    ldrb w8, [x1]
    lsl w8, w8, #8
    add x1, x1, #1
    ldr x15, [x0, #8]    // cmp rsi, [rdi + BD_END]
    cmp x1, x15
    b.hs vp8_bool_init.store
    ldrb w3, [x1]
    orr w8, w8, w3
    add x1, x1, #1
vp8_bool_init.store:
    str x1, [x0]    // mov [rdi + BD_PTR], rsi
    str w8, [x0, #16]    // mov [rdi + BD_VALUE], eax
    return

// vp8_read_bool(rdi=bd, esi=prob) -> eax (0 or 1)
vp8_read_bool:
    ldr w4, [x0, #20]    // mov r8d, [rdi + BD_RANGE]
    sub w8, w4, #1
    mul w8, w1, w8
    lsr w8, w8, #8
    add w8, w8, #1    // split = 1 + (((range - 1) * prob) >> 8)
    mov w3, w8
    lsl w3, w3, #8    // bigsplit = split << 8
    ldr w2, [x0, #16]    // mov edx, [rdi + BD_VALUE]
    mov w5, #0    // bit = 0
    cmp w2, w3
    b.lo vp8_read_bool.is_zero
    mov w5, #1    // bit = 1
    sub w4, w4, w8    // range -= split
    sub w2, w2, w3    // value -= bigsplit
    b vp8_read_bool.renorm
vp8_read_bool.is_zero:
    mov w4, w8    // range = split
vp8_read_bool.renorm:
    ldr w9, [x0, #24]    // mov r10d, [rdi + BD_BITCNT]
vp8_read_bool.renorm_loop:
    cmp w4, #128
    b.hs vp8_read_bool.done
    lsl w2, w2, #1
    lsl w4, w4, #1
    add w9, w9, #1
    cmp w9, #8
    b.ne vp8_read_bool.renorm_loop
    mov w9, #0
    ldr x10, [x0]    // mov r11, [rdi + BD_PTR]
    ldr x15, [x0, #8]    // cmp r11, [rdi + BD_END]
    cmp x10, x15
    b.hs vp8_read_bool.renorm_loop
    ldrb w3, [x10]
    orr w2, w2, w3
    add x10, x10, #1
    str x10, [x0]    // mov [rdi + BD_PTR], r11
    b vp8_read_bool.renorm_loop
vp8_read_bool.done:
    str w4, [x0, #20]    // mov [rdi + BD_RANGE], r8d
    str w2, [x0, #16]    // mov [rdi + BD_VALUE], edx
    str w9, [x0, #24]    // mov [rdi + BD_BITCNT], r10d
    mov w8, w5
    return

// vp8_read_lit(rdi=bd, esi=num_bits) -> eax (unsigned literal)
vp8_read_lit:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov w22, #0
vp8_read_lit.loop:
    cmp w21, #0
    b.le vp8_read_lit.done
    mov x0, x19
    mov w1, #128
    call vp8_read_bool
    lsl w22, w22, #1
    orr w22, w22, w8
    sub w21, w21, #1
    b vp8_read_lit.loop
vp8_read_lit.done:
    mov w8, w22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vp8_read_signed(rdi=bd, esi=num_bits) -> eax (signed int32)
vp8_read_signed:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    call vp8_read_lit
    mov w21, w8
    mov x0, x19
    mov w1, #128
    call vp8_read_bool
    cbz w8, vp8_read_signed.pos
    neg w21, w21
vp8_read_signed.pos:
    mov w8, w21
    ldp x21, x19, [x28], #16
    return

// vp8_read_tree(rdi=bd, rsi=tree_ptr, rdx=probs_ptr) -> eax (leaf symbol)
vp8_read_tree:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // bd
    mov x21, x1    // tree
    mov x22, x2    // probs
    mov w23, #0    // i = 0
vp8_read_tree.loop:
    mov w8, w23
    lsr w8, w8, #1
    ldrb w1, [x22, x8]
    mov x0, x19
    call vp8_read_bool
    add w8, w8, w23
    ldrsb w23, [x21, x8]
    cmp w23, #0
    b.gt vp8_read_tree.loop
    neg w23, w23
    mov w8, w23
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: vp8_read_cat(rdi=bd, rsi=pcat_ptr) -> eax (extra value)
vp8_read_cat:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov w22, #0
vp8_read_cat.loop:
    ldrb w1, [x21]
    cbz w1, vp8_read_cat.done
    mov x0, x19
    call vp8_read_bool
    lsl w22, w22, #1
    orr w22, w22, w8
    add x21, x21, #1
    b vp8_read_cat.loop
vp8_read_cat.done:
    mov w8, w22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Inverse 4x4 Walsh-Hadamard Transform (RFC 6386 Section 14.4)
// vp8_iwht4x4(rdi=in_i32_16, rsi=out_i32_16)
// ============================================================================
vp8_iwht4x4:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // tmp[16] (64 B) + align

// Column pass: c = 0..3
    mov w3, #0
vp8_iwht4x4.col:
    cmp w3, #4
    b.hs vp8_iwht4x4.row_init
    ldr w4, [x0, x3, lsl #2]    // ip[0]
    add x16, x0, x3, lsl #2    // ip[4]
    ldr w5, [x16, #16]
    add x16, x0, x3, lsl #2    // ip[8]
    ldr w9, [x16, #32]
    add x16, x0, x3, lsl #2    // ip[12]
    ldr w10, [x16, #48]

    add w8, w4, w10    // a = ip[0] + ip[12]
    add w2, w5, w9    // b = ip[4] + ip[8]
    mov w21, w5
    sub w21, w21, w9    // c = ip[4] - ip[8]
    mov w22, w4
    sub w22, w22, w10    // d = ip[0] - ip[12]

    add w23, w8, w2    // a + b
    str w23, [x28, x3, lsl #2]
    add w23, w21, w22    // c + d
    add x16, x28, x3, lsl #2
    str w23, [x16, #16]
    mov w23, w8
    sub w23, w23, w2    // a - b
    add x16, x28, x3, lsl #2
    str w23, [x16, #32]
    mov w23, w22
    sub w23, w23, w21    // d - c
    add x16, x28, x3, lsl #2
    str w23, [x16, #48]

    add w3, w3, #1
    b vp8_iwht4x4.col

vp8_iwht4x4.row_init:
    mov w3, #0
vp8_iwht4x4.row:
    cmp w3, #4
    b.hs vp8_iwht4x4.done
    mov w8, w3
    lsl w8, w8, #4    // row * 16 bytes
    ldr w4, [x28, x8]    // t[0]
    add x16, x28, x8    // t[1]
    ldr w5, [x16, #4]
    add x16, x28, x8    // t[2]
    ldr w9, [x16, #8]
    add x16, x28, x8    // t[3]
    ldr w10, [x16, #12]

    add w19, w4, w10    // a = t[0] + t[3]
    add w2, w5, w9    // b = t[1] + t[2]
    mov w21, w5
    sub w21, w21, w9    // c = t[1] - t[2]
    mov w22, w4
    sub w22, w22, w10    // d = t[0] - t[3]

    add w23, w19, w2
    add w23, w23, #3
    asr w23, w23, #3
    str w23, [x1, x8]

    add w23, w21, w22
    add w23, w23, #3
    asr w23, w23, #3
    add x16, x1, x8
    str w23, [x16, #4]

    mov w23, w19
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

    add w3, w3, #1
    b vp8_iwht4x4.row

vp8_iwht4x4.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Inverse 4x4 DCT + Residual Add (RFC 6386 Section 14.3)
// vp8_idct4x4_add(rdi=coeffs_i32_16, rsi=dst_ptr, edx=stride)
// ============================================================================
vp8_idct4x4_add:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // tmp[16] (64 B) + align

    sxtw x19, w2    // stride

// Pass 1: columns c = 0..3
    mov w3, #0
vp8_idct4x4_add.col:
    cmp w3, #4
    b.hs vp8_idct4x4_add.row_init
    ldr w4, [x0, x3, lsl #2]    // ip[0]
    add x16, x0, x3, lsl #2    // ip[4]
    ldr w5, [x16, #16]
    add x16, x0, x3, lsl #2    // ip[8]
    ldr w9, [x16, #32]
    add x16, x0, x3, lsl #2    // ip[12]
    ldr w10, [x16, #48]

    add w21, w4, w9    // a1 = ip[0] + ip[8]
    mov w22, w4
    sub w22, w22, w9    // b1 = ip[0] - ip[8]

// t1 = (ip[4] * 35468) >> 16
    mov w13, #35468
    mul w8, w5, w13
    asr w8, w8, #16
// t2 = ip[12] + ((ip[12] * 20091) >> 16)
    mov w13, #20091
    mul w2, w10, w13
    asr w2, w2, #16
    add w2, w2, w10
    mov w23, w8
    sub w23, w23, w2    // c1 = t1 - t2

// t1 = ip[4] + ((ip[4] * 20091) >> 16)
    mov w13, #20091
    mul w8, w5, w13
    asr w8, w8, #16
    add w8, w8, w5
// t2 = (ip[12] * 35468) >> 16
    mov w13, #35468
    mul w2, w10, w13
    asr w2, w2, #16
    add w24, w8, w2    // d1 = t1 + t2

    add w8, w21, w24
    str w8, [x28, x3, lsl #2]    // tmp[0] = a1 + d1
    mov w8, w21
    sub w8, w8, w24
    add x16, x28, x3, lsl #2    // tmp[12] = a1 - d1
    str w8, [x16, #48]
    add w8, w22, w23
    add x16, x28, x3, lsl #2    // tmp[4] = b1 + c1
    str w8, [x16, #16]
    mov w8, w22
    sub w8, w8, w23
    add x16, x28, x3, lsl #2    // tmp[8] = b1 - c1
    str w8, [x16, #32]

    add w3, w3, #1
    b vp8_idct4x4_add.col

vp8_idct4x4_add.row_init:
    mov w3, #0
vp8_idct4x4_add.row:
    cmp w3, #4
    b.hs vp8_idct4x4_add.done
    mov w8, w3
    lsl w8, w8, #4
    ldr w4, [x28, x8]    // t[0]
    add x16, x28, x8    // t[1]
    ldr w5, [x16, #4]
    add x16, x28, x8    // t[2]
    ldr w9, [x16, #8]
    add x16, x28, x8    // t[3]
    ldr w10, [x16, #12]

    add w21, w4, w9    // a1
    mov w22, w4
    sub w22, w22, w9    // b1

    mov w13, #35468
    mul w8, w5, w13
    asr w8, w8, #16
    mov w13, #20091
    mul w2, w10, w13
    asr w2, w2, #16
    add w2, w2, w10
    mov w23, w8
    sub w23, w23, w2    // c1

    mov w13, #20091
    mul w8, w5, w13
    asr w8, w8, #16
    add w8, w8, w5
    mov w13, #35468
    mul w2, w10, w13
    asr w2, w2, #16
    add w24, w8, w2    // d1

// Output 4 pixels with clamping [0..255]
// col 0: (a1 + d1 + 4) >> 3
    add w8, w21, w24
    add w8, w8, #4
    asr w8, w8, #3
    ldrb w2, [x1]
    add w8, w8, w2
    cmp w8, #0
    b.pl vp8_idct4x4_add.c0_hi
    mov w8, #0
vp8_idct4x4_add.c0_hi:
    cmp w8, #255
    b.le vp8_idct4x4_add.c0_st
    mov w8, #255
vp8_idct4x4_add.c0_st:
    strb w8, [x1]

// col 1: (b1 + c1 + 4) >> 3
    add w8, w22, w23
    add w8, w8, #4
    asr w8, w8, #3
    ldrb w2, [x1, #1]
    add w8, w8, w2
    cmp w8, #0
    b.pl vp8_idct4x4_add.c1_hi
    mov w8, #0
vp8_idct4x4_add.c1_hi:
    cmp w8, #255
    b.le vp8_idct4x4_add.c1_st
    mov w8, #255
vp8_idct4x4_add.c1_st:
    strb w8, [x1, #1]

// col 2: (b1 - c1 + 4) >> 3
    mov w8, w22
    sub w8, w8, w23
    add w8, w8, #4
    asr w8, w8, #3
    ldrb w2, [x1, #2]
    add w8, w8, w2
    cmp w8, #0
    b.pl vp8_idct4x4_add.c2_hi
    mov w8, #0
vp8_idct4x4_add.c2_hi:
    cmp w8, #255
    b.le vp8_idct4x4_add.c2_st
    mov w8, #255
vp8_idct4x4_add.c2_st:
    strb w8, [x1, #2]

// col 3: (a1 - d1 + 4) >> 3
    mov w8, w21
    sub w8, w8, w24
    add w8, w8, #4
    asr w8, w8, #3
    ldrb w2, [x1, #3]
    add w8, w8, w2
    cmp w8, #0
    b.pl vp8_idct4x4_add.c3_hi
    mov w8, #0
vp8_idct4x4_add.c3_hi:
    cmp w8, #255
    b.le vp8_idct4x4_add.c3_st
    mov w8, #255
vp8_idct4x4_add.c3_st:
    strb w8, [x1, #3]

    add x1, x1, x19
    add w3, w3, #1
    b vp8_idct4x4_add.row

vp8_idct4x4_add.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// DCT/WHT Block Token Decoder (RFC 6386 Section 13.2)
// vp8_decode_block(rdi=ctx, rsi=bd, edx=plane, ecx=first_coeff, r8d=init_ctx,
//                  r9d=dc_q, [rsp+8]=ac_q, [rsp+16]=out_i32_16) -> eax (has_nz)
// ============================================================================
vp8_decode_block:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // 6 pushes + ret + 56 = 112 (16-byte aligned!)

// [rbp + 16] = ac_q
// [rbp + 24] = out_i32_16
// Locals:
// [rsp + 0]  = plane_probs_base (ctx + VP8_COEFF_PROBS + plane * 264)
// [rsp + 8]  = out_ptr
// [rsp + 16] = dc_q (d)
// [rsp + 20] = ac_q (d)
// [rsp + 24] = skip_eob (d)
// [rsp + 28] = has_nz (d)
// [rsp + 32] = cur_probs (qword)

    mov x19, x1    // bd
    mov w13, #264    // 8 * 3 * 11 = 264 bytes per plane
    mul w8, w2, w13
    add x8, x0, x8    // lea rax, [rdi + VP8_COEFF_PROBS + rax]
    add x8, x8, #1024
    str x8, [x28]
    ldr x8, [x20, #24]
    str x8, [x28, #8]
    str w5, [x28, #16]    // dc_q
    ldr w8, [x20, #16]
    str w8, [x28, #20]    // ac_q
    str wzr, [x28, #24]    // skip_eob = 0
    str wzr, [x28, #28]    // has_nz = 0

// Zero out_i32_16 (64 bytes)
    ldr x9, [x28, #8]
    movi v0.2d, #0
    str q0, [x9]
    str q0, [x9, #16]
    str q0, [x9, #32]
    str q0, [x9, #48]

    mov w21, w3    // i = first_coeff (0 or 1)
    mov w22, w4    // tok_ctx (0, 1, or 2)

vp8_decode_block.tok_loop:
    cmp w21, #16
    b.hs vp8_decode_block.done

// probs = plane_probs_base + band[i]*33 + tok_ctx*11
    adrp x8, vp8_coeff_bands
    add x8, x8, :lo12:vp8_coeff_bands
    ldrb w8, [x8, x21]
    mov w13, #33
    mul w8, w8, w13
    mov w13, #11
    mul w3, w22, w13
    add w8, w8, w3
    ldr x15, [x28]
    add x8, x8, x15
    mov x23, x8    // cur_probs
    str x23, [x28, #32]

// EOB check unless previous token was ZERO
    ldr w14, [x28, #24]
    cbnz w14, vp8_decode_block.chk_zero
    mov x0, x19
    ldrb w1, [x23]
    call vp8_read_bool
    cbz w8, vp8_decode_block.done    // EOB!

vp8_decode_block.chk_zero:
    mov x0, x19
    ldrb w1, [x23, #1]
    call vp8_read_bool
    cbnz w8, vp8_decode_block.nonzero
// Token == DCT_0 (zero)
    mov w22, #0    // tok_ctx = 0
    mov w14, #1    // skip_eob = 1
    str w14, [x28, #24]
    add w21, w21, #1
    b vp8_decode_block.tok_loop

vp8_decode_block.nonzero:
    str wzr, [x28, #24]    // skip_eob = 0
    mov w14, #1    // has_nz = 1
    str w14, [x28, #28]

// Prob[2]: 0 -> 1, 1 -> >1
    mov x0, x19
    ldrb w1, [x23, #2]
    call vp8_read_bool
    cbnz w8, vp8_decode_block.gt1
    mov w24, #1    // val = 1
    mov w22, #1    // next_ctx = 1
    b vp8_decode_block.read_sign

vp8_decode_block.gt1:
    mov w22, #2    // next_ctx = 2
    mov x0, x19
    ldrb w1, [x23, #3]
    call vp8_read_bool
    cbnz w8, vp8_decode_block.gt4

// 2..4
    mov x0, x19
    ldrb w1, [x23, #4]
    call vp8_read_bool
    cbnz w8, vp8_decode_block.is_3_4
    mov w24, #2
    b vp8_decode_block.read_sign
vp8_decode_block.is_3_4:
    mov x0, x19
    ldrb w1, [x23, #5]
    call vp8_read_bool
    add w24, w8, #3
    b vp8_decode_block.read_sign

vp8_decode_block.gt4:
    mov x0, x19
    ldrb w1, [x23, #6]
    call vp8_read_bool
    cbnz w8, vp8_decode_block.gt10

// cat1 (5..6) or cat2 (7..10)
    mov x0, x19
    ldrb w1, [x23, #7]
    call vp8_read_bool
    cbnz w8, vp8_decode_block.cat2
    mov x0, x19
    adrp x1, vp8_pcat1
    add x1, x1, :lo12:vp8_pcat1
    call vp8_read_cat
    add w24, w8, #5
    b vp8_decode_block.read_sign
vp8_decode_block.cat2:
    mov x0, x19
    adrp x1, vp8_pcat2
    add x1, x1, :lo12:vp8_pcat2
    call vp8_read_cat
    add w24, w8, #7
    b vp8_decode_block.read_sign

vp8_decode_block.gt10:
    mov x0, x19
    ldrb w1, [x23, #8]
    call vp8_read_bool
    cbnz w8, vp8_decode_block.gt34

// cat3 (11..18) or cat4 (19..34)
    mov x0, x19
    ldrb w1, [x23, #9]
    call vp8_read_bool
    cbnz w8, vp8_decode_block.cat4
    mov x0, x19
    adrp x1, vp8_pcat3
    add x1, x1, :lo12:vp8_pcat3
    call vp8_read_cat
    add w24, w8, #11
    b vp8_decode_block.read_sign
vp8_decode_block.cat4:
    mov x0, x19
    adrp x1, vp8_pcat4
    add x1, x1, :lo12:vp8_pcat4
    call vp8_read_cat
    add w24, w8, #19
    b vp8_decode_block.read_sign

vp8_decode_block.gt34:
// cat5 (35..66) or cat6 (67..2048)
    mov x0, x19
    ldrb w1, [x23, #10]
    call vp8_read_bool
    cbnz w8, vp8_decode_block.cat6
    mov x0, x19
    adrp x1, vp8_pcat5
    add x1, x1, :lo12:vp8_pcat5
    call vp8_read_cat
    add w24, w8, #35
    b vp8_decode_block.read_sign
vp8_decode_block.cat6:
    mov x0, x19
    adrp x1, vp8_pcat6
    add x1, x1, :lo12:vp8_pcat6
    call vp8_read_cat
    add w24, w8, #67

vp8_decode_block.read_sign:
    mov x0, x19
    mov w1, #128
    call vp8_read_bool
    cbz w8, vp8_decode_block.dequant
    neg w24, w24

vp8_decode_block.dequant:
    ldr w8, [x28, #20]    // ac_q
    cbnz w21, vp8_decode_block.mul_q
    ldr w8, [x28, #16]    // dc_q
vp8_decode_block.mul_q:
    mul w24, w8, w24
    adrp x8, vp8_zigzag
    add x8, x8, :lo12:vp8_zigzag
    ldrb w8, [x8, x21]
    ldr x3, [x28, #8]
    str w24, [x3, x8, lsl #2]

    add w21, w21, #1
    b vp8_decode_block.tok_loop

vp8_decode_block.done:
    ldr w8, [x28, #28]    // has_nz
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// 16x16 Luma & 8x8 Chroma Intra Prediction (RFC 6386 Section 12.2 & 12.3)
// vp8_pred_nxn(rdi=dst, esi=stride, edx=mode, ecx=mb_x, r8d=mb_y, r9d=size(16|8))
// ============================================================================
vp8_pred_nxn:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sxtw x19, w1    // stride
    mov w21, w5    // N (16 or 8)

    // cmp edx, DC_PRED
    cbz w2, vp8_pred_nxn.m_dc
    cmp w2, #1    // cmp edx, V_PRED
    b.eq vp8_pred_nxn.m_v
    cmp w2, #2    // cmp edx, H_PRED
    b.eq vp8_pred_nxn.m_h
// TM_PRED (mode == 3)
    b vp8_pred_nxn.m_tm

vp8_pred_nxn.m_dc:
    mov w8, #0    // sum = 0
    mov w9, #0    // shift_add = 0
    mov w10, #3    // shift = 3 (for N=8)
    cmp w21, #16
    b.ne vp8_pred_nxn.dc_chk
    mov w10, #4    // shift = 4 (for N=16)
vp8_pred_nxn.dc_chk:
    cbnz w4, vp8_pred_nxn.dc_has_top
    cbnz w3, vp8_pred_nxn.dc_left_only
// Neither top nor left -> 128
    mov w8, #128
    b vp8_pred_nxn.dc_fill

vp8_pred_nxn.dc_has_top:
// Sum above row
    mov x23, x0
    sub x23, x23, x19
    mov w22, #0
vp8_pred_nxn.dc_tloop:
    cmp w22, w21
    b.hs vp8_pred_nxn.dc_top_done
    ldrb w24, [x23, x22]
    add w8, w8, w24
    add w22, w22, #1
    b vp8_pred_nxn.dc_tloop
vp8_pred_nxn.dc_top_done:
    cbz w3, vp8_pred_nxn.dc_div    // top only
    add w10, w10, #1    // both top & left -> shift++

vp8_pred_nxn.dc_left_only:
    mov x23, x0
    mov w22, #0
vp8_pred_nxn.dc_lloop:
    cmp w22, w21
    b.hs vp8_pred_nxn.dc_div
    ldrb w24, [x23, #-1]
    add w8, w8, w24
    add x23, x23, x19
    add w22, w22, #1
    b vp8_pred_nxn.dc_lloop

vp8_pred_nxn.dc_div:
    mov w3, w10
    mov w2, #1
    lsl w2, w2, w3
    lsr w2, w2, #1    // rounding = 1 << (shift - 1)
    add w8, w8, w2
    lsr w8, w8, w3

vp8_pred_nxn.dc_fill:
    mov x23, x0
    mov w22, #0
vp8_pred_nxn.dcf_r:
    cmp w22, w21
    b.hs vp8_pred_nxn.done
    mov w24, #0
vp8_pred_nxn.dcf_c:
    cmp w24, w21
    b.hs vp8_pred_nxn.dcf_rn
    strb w8, [x23, x24]
    add w24, w24, #1
    b vp8_pred_nxn.dcf_c
vp8_pred_nxn.dcf_rn:
    add x23, x23, x19
    add w22, w22, #1
    b vp8_pred_nxn.dcf_r

vp8_pred_nxn.m_v:
// Copy row above into all N rows
    mov x23, x0
    sub x23, x23, x19    // above row ptr
    mov x24, x0
    mov w22, #0
vp8_pred_nxn.v_r:
    cmp w22, w21
    b.hs vp8_pred_nxn.done
    cmp w21, #16
    b.ne vp8_pred_nxn.v_8
    ldr q0, [x23]
    str q0, [x24]
    b vp8_pred_nxn.v_rn
vp8_pred_nxn.v_8:
    ldr x8, [x23]
    str x8, [x24]
vp8_pred_nxn.v_rn:
    add x24, x24, x19
    add w22, w22, #1
    b vp8_pred_nxn.v_r

vp8_pred_nxn.m_h:
// Replicate left pixel across each row
    mov x23, x0
    mov w22, #0
vp8_pred_nxn.h_r:
    cmp w22, w21
    b.hs vp8_pred_nxn.done
    ldrb w8, [x23, #-1]
    mov w24, #0
vp8_pred_nxn.h_c:
    cmp w24, w21
    b.hs vp8_pred_nxn.h_rn
    strb w8, [x23, x24]
    add w24, w24, #1
    b vp8_pred_nxn.h_c
vp8_pred_nxn.h_rn:
    add x23, x23, x19
    add w22, w22, #1
    b vp8_pred_nxn.h_r

vp8_pred_nxn.m_tm:
// dst[r,c] = clamp(L[r] + A[c] - P, 0, 255)
    mov x23, x0
    sub x23, x23, x19    // above row A[0..N-1]
    ldrb w9, [x23, #-1]    // P = A[-1]
    mov x24, x0
    mov w22, #0    // r = 0..N-1
vp8_pred_nxn.tm_r:
    cmp w22, w21
    b.hs vp8_pred_nxn.done
    ldrb w10, [x24, #-1]
    sub w10, w10, w9    // L[r] - P
    mov w3, #0
vp8_pred_nxn.tm_c:
    cmp w3, w21
    b.hs vp8_pred_nxn.tm_rn
    ldrb w8, [x23, x3]
    add w8, w8, w10
    cmp w8, #0
    b.pl vp8_pred_nxn.tm_hi
    mov w8, #0
vp8_pred_nxn.tm_hi:
    cmp w8, #255
    b.le vp8_pred_nxn.tm_st
    mov w8, #255
vp8_pred_nxn.tm_st:
    strb w8, [x24, x3]
    add w3, w3, #1
    b vp8_pred_nxn.tm_c
vp8_pred_nxn.tm_rn:
    add x24, x24, x19
    add w22, w22, #1
    b vp8_pred_nxn.tm_r

vp8_pred_nxn.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// 4x4 Subblock Intra Prediction — All 10 B_PRED Modes (RFC 6386 Section 12.3)
// vp8_pred_4x4(rdi=dst, esi=stride, edx=bmode, rcx=topright4_ptr, r8d=bx)
// ============================================================================

vp8_pred_4x4:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
// Stack arrays:
// [rsp + 0..8]   = A[-1..7]  (so A[k] is at [rsp + 1 + k])
// [rsp + 16..20] = L[-1..3]  (so L[k] is at [rsp + 17 + k])
// [rsp + 24..32] = E[0..8]   (L[3],L[2],L[1],L[0],P,A[0],A[1],A[2],A[3])

    sxtw x19, w1    // stride
    mov x21, x0    // dst row 0
    add x22, x21, x19    // dst row 1
    add x23, x22, x19    // dst row 2
    add x24, x23, x19    // dst row 3

// Load A[-1..3] from row above
    mov x10, x21
    sub x10, x10, x19
    ldrb w14, [x10, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28]    // A[-1] = P
    strb w8, [x28, #16]    // L[-1] = P
    strb w8, [x28, #28]    // E[4]  = P
    ldr w8, [x10]
    str w8, [x28, #1]    // A[0..3]
    str w8, [x28, #29]    // E[5..8] = A[0..3]

// Load A[4..7]: from topright4_ptr if bx == 3, else from r11 + 4
    cmp w4, #3
    b.eq vp8_pred_4x4.use_tr
    ldr w8, [x10, #4]
    b vp8_pred_4x4.st_tr
vp8_pred_4x4.use_tr:
    ldr w8, [x3]
vp8_pred_4x4.st_tr:
    str w8, [x28, #5]    // A[4..7]

// Load L[0..3] and E[0..3]
    ldrb w14, [x21, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #17]    // L[0]
    strb w8, [x28, #27]    // E[3]
    ldrb w14, [x22, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #18]    // L[1]
    strb w8, [x28, #26]    // E[2]
    ldrb w14, [x23, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #19]    // L[2]
    strb w8, [x28, #25]    // E[1]
    ldrb w14, [x24, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #20]    // L[3]
    strb w8, [x28, #24]    // E[0]

    // cmp edx, B_DC_PRED
    cbz w2, vp8_pred_4x4.b_dc
    cmp w2, #1    // cmp edx, B_TM_PRED
    b.eq vp8_pred_4x4.b_tm
    cmp w2, #2    // cmp edx, B_VE_PRED
    b.eq vp8_pred_4x4.b_ve
    cmp w2, #3    // cmp edx, B_HE_PRED
    b.eq vp8_pred_4x4.b_he
    cmp w2, #4    // cmp edx, B_LD_PRED
    b.eq vp8_pred_4x4.b_ld
    cmp w2, #5    // cmp edx, B_RD_PRED
    b.eq vp8_pred_4x4.b_rd
    cmp w2, #6    // cmp edx, B_VR_PRED
    b.eq vp8_pred_4x4.b_vr
    cmp w2, #7    // cmp edx, B_VL_PRED
    b.eq vp8_pred_4x4.b_vl
    cmp w2, #8    // cmp edx, B_HD_PRED
    b.eq vp8_pred_4x4.b_hd
    b vp8_pred_4x4.b_hu

vp8_pred_4x4.b_dc:
    mov w8, #4
    ldrb w3, [x28, #1]
    add w8, w8, w3
    ldrb w3, [x28, #2]
    add w8, w8, w3
    ldrb w3, [x28, #3]
    add w8, w8, w3
    ldrb w3, [x28, #4]
    add w8, w8, w3
    ldrb w3, [x28, #17]
    add w8, w8, w3
    ldrb w3, [x28, #18]
    add w8, w8, w3
    ldrb w3, [x28, #19]
    add w8, w8, w3
    ldrb w3, [x28, #20]
    add w8, w8, w3
    lsr w8, w8, #3
    mov w13, #0x1010101
    mul w8, w8, w13
    str w8, [x21]
    str w8, [x22]
    str w8, [x23]
    str w8, [x24]
    b vp8_pred_4x4.done

vp8_pred_4x4.b_tm:
    ldrb w5, [x28]    // P
    mov w3, #0    // row 0..3
vp8_pred_4x4.btm_r:
    cmp w3, #4
    b.hs vp8_pred_4x4.done
    add x16, x28, x3
    ldrb w9, [x16, #17]
    sub w9, w9, w5    // L[r] - P
// Select row ptr
    mov x10, x21
    cmp w3, #1
    b.ne vp8_pred_4x4.btm_r2
    mov x10, x22
vp8_pred_4x4.btm_r2:
    cmp w3, #2
    b.ne vp8_pred_4x4.btm_r3
    mov x10, x23
vp8_pred_4x4.btm_r3:
    cmp w3, #3
    b.ne vp8_pred_4x4.btm_c0
    mov x10, x24
vp8_pred_4x4.btm_c0:
    mov w2, #0
vp8_pred_4x4.btm_c:
    cmp w2, #4
    b.hs vp8_pred_4x4.btm_rn
    add x16, x28, x2
    ldrb w8, [x16, #1]
    add w8, w8, w9
    cmp w8, #0
    b.pl vp8_pred_4x4.btm_hi
    mov w8, #0
vp8_pred_4x4.btm_hi:
    cmp w8, #255
    b.le vp8_pred_4x4.btm_st
    mov w8, #255
vp8_pred_4x4.btm_st:
    strb w8, [x10, x2]
    add w2, w2, #1
    b vp8_pred_4x4.btm_c
vp8_pred_4x4.btm_rn:
    add w3, w3, #1
    b vp8_pred_4x4.btm_r

vp8_pred_4x4.b_ve:
    ldrb w8, [x28, #1]
    lsl w8, w8, #1
    ldrb w9, [x28]
    add w8, w8, w9
    ldrb w9, [x28, #2]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21]
    strb w8, [x22]
    strb w8, [x23]
    strb w8, [x24]
    ldrb w8, [x28, #2]
    lsl w8, w8, #1
    ldrb w9, [x28, #1]
    add w8, w8, w9
    ldrb w9, [x28, #3]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #1]
    strb w8, [x22, #1]
    strb w8, [x23, #1]
    strb w8, [x24, #1]
    ldrb w8, [x28, #3]
    lsl w8, w8, #1
    ldrb w9, [x28, #2]
    add w8, w8, w9
    ldrb w9, [x28, #4]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #2]
    strb w8, [x22, #2]
    strb w8, [x23, #2]
    strb w8, [x24, #2]
    ldrb w8, [x28, #4]
    lsl w8, w8, #1
    ldrb w9, [x28, #3]
    add w8, w8, w9
    ldrb w9, [x28, #5]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #3]
    strb w8, [x22, #3]
    strb w8, [x23, #3]
    strb w8, [x24, #3]
    b vp8_pred_4x4.done

vp8_pred_4x4.b_he:
    ldrb w8, [x28, #17]
    lsl w8, w8, #1
    ldrb w9, [x28, #16]
    add w8, w8, w9
    ldrb w9, [x28, #18]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    mov w13, #0x1010101
    mul w8, w8, w13
    str w8, [x21]
    ldrb w8, [x28, #18]
    lsl w8, w8, #1
    ldrb w9, [x28, #17]
    add w8, w8, w9
    ldrb w9, [x28, #19]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    mov w13, #0x1010101
    mul w8, w8, w13
    str w8, [x22]
    ldrb w8, [x28, #19]
    lsl w8, w8, #1
    ldrb w9, [x28, #18]
    add w8, w8, w9
    ldrb w9, [x28, #20]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    mov w13, #0x1010101
    mul w8, w8, w13
    str w8, [x23]
    ldrb w8, [x28, #20]
    lsl w8, w8, #1
    ldrb w9, [x28, #19]
    add w8, w8, w9
    ldrb w9, [x28, #20]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    mov w13, #0x1010101
    mul w8, w8, w13
    str w8, [x24]
    b vp8_pred_4x4.done

vp8_pred_4x4.b_ld:
    ldrb w8, [x28, #2]
    lsl w8, w8, #1
    ldrb w9, [x28, #1]
    add w8, w8, w9
    ldrb w9, [x28, #3]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
// A[k] = rsp + 1 + k
    strb w8, [x21]
    ldrb w8, [x28, #3]
    lsl w8, w8, #1
    ldrb w9, [x28, #2]
    add w8, w8, w9
    ldrb w9, [x28, #4]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #1]
    strb w8, [x22]
    ldrb w8, [x28, #4]
    lsl w8, w8, #1
    ldrb w9, [x28, #3]
    add w8, w8, w9
    ldrb w9, [x28, #5]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #2]
    strb w8, [x22, #1]
    strb w8, [x23]
    ldrb w8, [x28, #5]
    lsl w8, w8, #1
    ldrb w9, [x28, #4]
    add w8, w8, w9
    ldrb w9, [x28, #6]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #3]
    strb w8, [x22, #2]
    strb w8, [x23, #1]
    strb w8, [x24]
    ldrb w8, [x28, #6]
    lsl w8, w8, #1
    ldrb w9, [x28, #5]
    add w8, w8, w9
    ldrb w9, [x28, #7]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x22, #3]
    strb w8, [x23, #2]
    strb w8, [x24, #1]
    ldrb w8, [x28, #7]
    lsl w8, w8, #1
    ldrb w9, [x28, #6]
    add w8, w8, w9
    ldrb w9, [x28, #8]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x23, #3]
    strb w8, [x24, #2]
    ldrb w8, [x28, #8]
    lsl w8, w8, #1
    ldrb w9, [x28, #7]
    add w8, w8, w9
    ldrb w9, [x28, #8]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #3]
    b vp8_pred_4x4.done

vp8_pred_4x4.b_rd:
    ldrb w8, [x28, #25]
    lsl w8, w8, #1
    ldrb w9, [x28, #24]
    add w8, w8, w9
    ldrb w9, [x28, #26]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
// E[k] = rsp + 24 + k
    strb w8, [x24]
    ldrb w8, [x28, #26]
    lsl w8, w8, #1
    ldrb w9, [x28, #25]
    add w8, w8, w9
    ldrb w9, [x28, #27]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #1]
    strb w8, [x23]
    ldrb w8, [x28, #27]
    lsl w8, w8, #1
    ldrb w9, [x28, #26]
    add w8, w8, w9
    ldrb w9, [x28, #28]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #2]
    strb w8, [x23, #1]
    strb w8, [x22]
    ldrb w8, [x28, #28]
    lsl w8, w8, #1
    ldrb w9, [x28, #27]
    add w8, w8, w9
    ldrb w9, [x28, #29]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #3]
    strb w8, [x23, #2]
    strb w8, [x22, #1]
    strb w8, [x21]
    ldrb w8, [x28, #29]
    lsl w8, w8, #1
    ldrb w9, [x28, #28]
    add w8, w8, w9
    ldrb w9, [x28, #30]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x23, #3]
    strb w8, [x22, #2]
    strb w8, [x21, #1]
    ldrb w8, [x28, #30]
    lsl w8, w8, #1
    ldrb w9, [x28, #29]
    add w8, w8, w9
    ldrb w9, [x28, #31]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x22, #3]
    strb w8, [x21, #2]
    ldrb w8, [x28, #31]
    lsl w8, w8, #1
    ldrb w9, [x28, #30]
    add w8, w8, w9
    ldrb w9, [x28, #32]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #3]
    b vp8_pred_4x4.done

vp8_pred_4x4.b_vr:
    ldrb w8, [x28, #26]
    lsl w8, w8, #1
    ldrb w9, [x28, #25]
    add w8, w8, w9
    ldrb w9, [x28, #27]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24]
    ldrb w8, [x28, #27]
    lsl w8, w8, #1
    ldrb w9, [x28, #26]
    add w8, w8, w9
    ldrb w9, [x28, #28]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x23]
    ldrb w8, [x28, #28]
    lsl w8, w8, #1
    ldrb w9, [x28, #27]
    add w8, w8, w9
    ldrb w9, [x28, #29]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #1]
    strb w8, [x22]
    ldrb w8, [x28, #28]
    ldrb w9, [x28, #29]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x23, #1]
    strb w8, [x21]
    ldrb w8, [x28, #29]
    lsl w8, w8, #1
    ldrb w9, [x28, #28]
    add w8, w8, w9
    ldrb w9, [x28, #30]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #2]
    strb w8, [x22, #1]
    ldrb w8, [x28, #29]
    ldrb w9, [x28, #30]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x23, #2]
    strb w8, [x21, #1]
    ldrb w8, [x28, #30]
    lsl w8, w8, #1
    ldrb w9, [x28, #29]
    add w8, w8, w9
    ldrb w9, [x28, #31]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #3]
    strb w8, [x22, #2]
    ldrb w8, [x28, #30]
    ldrb w9, [x28, #31]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x23, #3]
    strb w8, [x21, #2]
    ldrb w8, [x28, #31]
    lsl w8, w8, #1
    ldrb w9, [x28, #30]
    add w8, w8, w9
    ldrb w9, [x28, #32]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x22, #3]
    ldrb w8, [x28, #31]
    ldrb w9, [x28, #32]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x21, #3]
    b vp8_pred_4x4.done

vp8_pred_4x4.b_vl:
    ldrb w8, [x28, #1]
    ldrb w9, [x28, #2]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x21]
    ldrb w8, [x28, #2]
    lsl w8, w8, #1
    ldrb w9, [x28, #1]
    add w8, w8, w9
    ldrb w9, [x28, #3]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x22]
    ldrb w8, [x28, #2]
    ldrb w9, [x28, #3]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x23]
    strb w8, [x21, #1]
    ldrb w8, [x28, #3]
    lsl w8, w8, #1
    ldrb w9, [x28, #2]
    add w8, w8, w9
    ldrb w9, [x28, #4]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x22, #1]
    strb w8, [x24]
    ldrb w8, [x28, #3]
    ldrb w9, [x28, #4]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x23, #1]
    strb w8, [x21, #2]
    ldrb w8, [x28, #4]
    lsl w8, w8, #1
    ldrb w9, [x28, #3]
    add w8, w8, w9
    ldrb w9, [x28, #5]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #1]
    strb w8, [x22, #2]
    ldrb w8, [x28, #4]
    ldrb w9, [x28, #5]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x23, #2]
    strb w8, [x21, #3]
    ldrb w8, [x28, #5]
    lsl w8, w8, #1
    ldrb w9, [x28, #4]
    add w8, w8, w9
    ldrb w9, [x28, #6]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #2]
    strb w8, [x22, #3]
    ldrb w8, [x28, #6]
    lsl w8, w8, #1
    ldrb w9, [x28, #5]
    add w8, w8, w9
    ldrb w9, [x28, #7]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x23, #3]
    ldrb w8, [x28, #7]
    lsl w8, w8, #1
    ldrb w9, [x28, #6]
    add w8, w8, w9
    ldrb w9, [x28, #8]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #3]
    b vp8_pred_4x4.done

vp8_pred_4x4.b_hd:
    ldrb w8, [x28, #24]
    ldrb w9, [x28, #25]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x24]
    ldrb w8, [x28, #25]
    lsl w8, w8, #1
    ldrb w9, [x28, #24]
    add w8, w8, w9
    ldrb w9, [x28, #26]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x24, #1]
    ldrb w8, [x28, #25]
    ldrb w9, [x28, #26]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x23]
    strb w8, [x24, #2]
    ldrb w8, [x28, #26]
    lsl w8, w8, #1
    ldrb w9, [x28, #25]
    add w8, w8, w9
    ldrb w9, [x28, #27]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x23, #1]
    strb w8, [x24, #3]
    ldrb w8, [x28, #26]
    ldrb w9, [x28, #27]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x23, #2]
    strb w8, [x22]
    ldrb w8, [x28, #27]
    lsl w8, w8, #1
    ldrb w9, [x28, #26]
    add w8, w8, w9
    ldrb w9, [x28, #28]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x23, #3]
    strb w8, [x22, #1]
    ldrb w8, [x28, #27]
    ldrb w9, [x28, #28]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x22, #2]
    strb w8, [x21]
    ldrb w8, [x28, #28]
    lsl w8, w8, #1
    ldrb w9, [x28, #27]
    add w8, w8, w9
    ldrb w9, [x28, #29]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x22, #3]
    strb w8, [x21, #1]
    ldrb w8, [x28, #29]
    lsl w8, w8, #1
    ldrb w9, [x28, #28]
    add w8, w8, w9
    ldrb w9, [x28, #30]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #2]
    ldrb w8, [x28, #30]
    lsl w8, w8, #1
    ldrb w9, [x28, #29]
    add w8, w8, w9
    ldrb w9, [x28, #31]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #3]
    b vp8_pred_4x4.done

vp8_pred_4x4.b_hu:
    ldrb w8, [x28, #17]
    ldrb w9, [x28, #18]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x21]
    ldrb w8, [x28, #18]
    lsl w8, w8, #1
    ldrb w9, [x28, #17]
    add w8, w8, w9
    ldrb w9, [x28, #19]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #1]
    ldrb w8, [x28, #18]
    ldrb w9, [x28, #19]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x21, #2]
    strb w8, [x22]
    ldrb w8, [x28, #19]
    lsl w8, w8, #1
    ldrb w9, [x28, #18]
    add w8, w8, w9
    ldrb w9, [x28, #20]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x21, #3]
    strb w8, [x22, #1]
    ldrb w8, [x28, #19]
    ldrb w9, [x28, #20]
    add w8, w8, w9
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x22, #2]
    strb w8, [x23]
    ldrb w8, [x28, #20]
    lsl w8, w8, #1
    ldrb w9, [x28, #19]
    add w8, w8, w9
    ldrb w9, [x28, #20]
    add w8, w8, w9
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x22, #3]
    strb w8, [x23, #1]
    ldrb w14, [x28, #20]    // L[3]
    bfi x8, x14, #0, #8
    strb w8, [x23, #2]
    strb w8, [x23, #3]
    strb w8, [x24]
    strb w8, [x24, #1]
    strb w8, [x24, #2]
    strb w8, [x24, #3]

vp8_pred_4x4.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Simple Deblocking Loop Filter (RFC 6386 Section 15.2)
// vp8_simple_filter_edge(rdi=ptr, esi=step, edx=limit)
// Filters 4 pixels: p1=ptr[-2*step], p0=ptr[-step], q0=ptr[0], q1=ptr[step]
// ============================================================================
vp8_simple_filter_edge:
    sxtw x1, w1
    mov x4, x0
    sub x4, x4, x1    // &p0
    mov x5, x4
    sub x5, x5, x1    // &p1
    add x9, x0, x1    // &q1

    ldrb w8, [x4]    // p0
    ldrb w3, [x0]    // q0
    mov w10, w8
    subs w10, w10, w3
    b.pl vp8_simple_filter_edge.abs0
    neg w10, w10
vp8_simple_filter_edge.abs0:
    lsl w10, w10, #1    // 2 * |p0 - q0|

    stp x3, x8, [x28, #-16]!
    ldrb w8, [x5]    // p1
    ldrb w3, [x9]    // q1
    subs w8, w8, w3
    b.pl vp8_simple_filter_edge.abs1
    neg w8, w8
vp8_simple_filter_edge.abs1:
    lsr w8, w8, #1    // |p1 - q1| >> 1
    add w10, w10, w8
    ldp x3, x8, [x28], #16
    cmp w10, w2    // <= limit?
    b.gt vp8_simple_filter_edge.ret

// f = clamp_s8(3*(q0 - p0) + clamp_s8(p1 - q1))
    ldrb w10, [x5]    // p1
    ldrb w2, [x9]    // q1
    sub w10, w10, w2
    cmn w10, #128
    b.ge vp8_simple_filter_edge.c1_hi
    mov w10, #-128
vp8_simple_filter_edge.c1_hi:
    cmp w10, #127
    b.le vp8_simple_filter_edge.c1_ok
    mov w10, #127
vp8_simple_filter_edge.c1_ok:
    mov w2, w3
    sub w2, w2, w8    // q0 - p0
    mov w13, #3
    mul w2, w2, w13
    add w2, w2, w10
    cmn w2, #128
    b.ge vp8_simple_filter_edge.f_hi
    mov w2, #-128
vp8_simple_filter_edge.f_hi:
    cmp w2, #127
    b.le vp8_simple_filter_edge.f_ok
    mov w2, #127
vp8_simple_filter_edge.f_ok:
// f1 = clamp_s8(f + 4) >> 3, f2 = clamp_s8(f + 3) >> 3
    add w10, w2, #4
    cmp w10, #127
    b.le vp8_simple_filter_edge.f1_ok
    mov w10, #127
vp8_simple_filter_edge.f1_ok:
    asr w10, w10, #3    // f1
    add w2, w2, #3
    cmp w2, #127
    b.le vp8_simple_filter_edge.f2_ok
    mov w2, #127
vp8_simple_filter_edge.f2_ok:
    asr w2, w2, #3    // f2

// p0' = clamp255(p0 + f2), q0' = clamp255(q0 - f1)
    add w8, w8, w2
    cmp w8, #0
    b.pl vp8_simple_filter_edge.p0_hi
    mov w8, #0
vp8_simple_filter_edge.p0_hi:
    cmp w8, #255
    b.le vp8_simple_filter_edge.p0_st
    mov w8, #255
vp8_simple_filter_edge.p0_st:
    strb w8, [x4]

    sub w3, w3, w10
    cmp w3, #0
    b.pl vp8_simple_filter_edge.q0_hi
    mov w3, #0
vp8_simple_filter_edge.q0_hi:
    cmp w3, #255
    b.le vp8_simple_filter_edge.q0_st
    mov w3, #255
vp8_simple_filter_edge.q0_st:
    strb w3, [x0]
vp8_simple_filter_edge.ret:
    return

// vp8_loop_filter(rdi=ctx)
vp8_loop_filter:
    ldr w8, [x0, #52]    // mov eax, [rdi + VP8_LF_LEVEL]
    cmp w8, #0
    b.le vp8_loop_filter.ret_now
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=blimit, [rsp+4]=mb_y, [rsp+8]=mb_x
    mov x19, x0

// blimit = 2*lvl + 4 (RFC 6386 Section 15.2 simple MB boundary threshold)
    lsl w8, w8, #1
    add w8, w8, #4
    str w8, [x28]

    str wzr, [x28, #4]    // mb_y = 0
vp8_loop_filter.row_loop:
    ldr w8, [x28, #4]
    ldr w15, [x19, #12]    // cmp eax, [rbx + VP8_MB_ROWS]
    cmp w8, w15
    b.hs vp8_loop_filter.done
    str wzr, [x28, #8]    // mb_x = 0
vp8_loop_filter.col_loop:
    ldr w8, [x28, #8]
    ldr w15, [x19, #8]    // cmp eax, [rbx + VP8_MB_COLS]
    cmp w8, w15
    b.hs vp8_loop_filter.row_next

// Compute Y MB base = y_pix + mb_y*16*y_stride + mb_x*16
    ldr w8, [x28, #4]
    lsl w8, w8, #4
    ldr x14, [x19, #16]    // imul rax, [rbx + VP8_Y_STRIDE]  ; note: zero-ext 32-bit
    mul x8, x14, x8
// Safer 32-bit stride mul:
    ldr w21, [x19, #16]    // mov r12d, [rbx + VP8_Y_STRIDE]
    ldr w8, [x28, #4]
    lsl w8, w8, #4
    mul x8, x21, x8
    ldr w3, [x28, #8]
    lsl w3, w3, #4
    add x8, x8, x3
    ldr x15, [x19, #80]    // add rax, [rbx + VP8_Y_PIX]
    add x8, x8, x15
    mov x22, x8    // y_mb_ptr

// Left vertical MB edge (if mb_x > 0)
    ldr w14, [x28, #8]
    cbz w14, vp8_loop_filter.chk_top
    mov x23, x22
    mov w24, #0
vp8_loop_filter.ve_loop:
    cmp w24, #16
    b.hs vp8_loop_filter.chk_top
    mov x0, x23
    mov w1, #1
    ldr w2, [x28]
    call vp8_simple_filter_edge
    add x23, x23, x21
    add w24, w24, #1
    b vp8_loop_filter.ve_loop

vp8_loop_filter.chk_top:
// Top horizontal MB edge (if mb_y > 0)
    ldr w14, [x28, #4]
    cbz w14, vp8_loop_filter.col_next
    mov w24, #0
vp8_loop_filter.he_loop:
    cmp w24, #16
    b.hs vp8_loop_filter.col_next
    add x0, x22, x24
    mov w1, w21
    ldr w2, [x28]
    call vp8_simple_filter_edge
    add w24, w24, #1
    b vp8_loop_filter.he_loop

vp8_loop_filter.col_next:
    ldr w14, [x28, #8]
    add w14, w14, #1
    str w14, [x28, #8]
    b vp8_loop_filter.col_loop
vp8_loop_filter.row_next:
    ldr w14, [x28, #4]
    add w14, w14, #1
    str w14, [x28, #4]
    b vp8_loop_filter.row_loop

vp8_loop_filter.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
vp8_loop_filter.ret_now:
    return

// ============================================================================
// SSE2 YUV420 -> 32-bit BGRA Conversion
// vp8_yuv420_to_bgra(rdi=ctx, rsi=dst_bgra)
// Processes 4 pixels at a time with SSE2 (BT.601 studio swing) + scalar tail.
// ============================================================================
vp8_yuv420_to_bgra:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // [rsp]=y_row, [rsp+8]=width, [rsp+12]=height
// [rsp+16]=y_stride, [rsp+20]=uv_stride

    mov x19, x0    // ctx
    mov x21, x1    // dst_bgra
    ldr w8, [x19]    // mov eax, [rbx + VP8_WIDTH]
    str w8, [x28, #8]
    ldr w8, [x19, #4]    // mov eax, [rbx + VP8_HEIGHT]
    str w8, [x28, #12]
    ldr w8, [x19, #16]    // mov eax, [rbx + VP8_Y_STRIDE]
    str w8, [x28, #16]
    ldr w8, [x19, #20]    // mov eax, [rbx + VP8_UV_STRIDE]
    str w8, [x28, #20]

// Load SSE2 constants into xmm8..xmm15
    adrp x16, yuv_c16
    ldr q8, [x16, :lo12:yuv_c16]
    adrp x16, yuv_c128
    ldr q9, [x16, :lo12:yuv_c128]
    adrp x16, yuv_c75
    ldr q10, [x16, :lo12:yuv_c75]
    adrp x16, yuv_c102
    ldr q11, [x16, :lo12:yuv_c102]
    adrp x16, yuv_c_m25
    ldr q12, [x16, :lo12:yuv_c_m25]
    adrp x16, yuv_c_m52
    ldr q13, [x16, :lo12:yuv_c_m52]
    adrp x16, yuv_c129
    ldr q14, [x16, :lo12:yuv_c129]
    adrp x16, yuv_alpha_ff
    ldr q15, [x16, :lo12:yuv_alpha_ff]

    mov w22, #0    // y = 0
vp8_yuv420_to_bgra.row_loop:
    ldr w15, [x28, #12]
    cmp w22, w15
    b.hs vp8_yuv420_to_bgra.done

// y_ptr = y_pix + y * y_stride
    ldr w8, [x28, #16]
    mul x8, x22, x8
    ldr x15, [x19, #80]    // add rax, [rbx + VP8_Y_PIX]
    add x8, x8, x15
    mov x23, x8    // y_ptr

// uv_off = (y >> 1) * uv_stride
    mov w8, w22
    lsr w8, w8, #1
    ldr w3, [x28, #20]
    mul x8, x3, x8
    ldr x24, [x19, #104]    // mov r15, [rbx + VP8_U_PIX]
    add x24, x24, x8    // u_ptr
    ldr x4, [x19, #128]    // mov r8,  [rbx + VP8_V_PIX]
    add x4, x4, x8    // v_ptr

    mov w3, #0    // x = 0
    ldr w5, [x28, #8]    // width

// SSE2 4-pixel loop
vp8_yuv420_to_bgra.sse_loop:
    add w8, w3, #4
    cmp w8, w5
    b.hi vp8_yuv420_to_bgra.scalar_loop

// Load 4 Y bytes -> unpack to 4 int16 in low 64 bits of xmm0
    ldr s0, [x23, x3]
    movi v7.2d, #0
    zip1 v0.16b, v0.16b, v7.16b    // [Y0, Y1, Y2, Y3, 0, 0, 0, 0]
    sub v0.8h, v0.8h, v8.8h    // C = Y - 16
    mul v0.8h, v0.8h, v10.8h    // 75*C
    adrp x16, yuv_c32    // 75*C + 32
    ldr q16, [x16, :lo12:yuv_c32]
    sqadd v0.8h, v0.8h, v16.8h

// Load 2 U bytes (for 4 pixels: U0, U0, U1, U1) -> 4 int16 in xmm1
    mov w2, w3
    lsr w2, w2, #1
    ldrh w8, [x24, x2]
    fmov s1, w8
    zip1 v1.16b, v1.16b, v1.16b    // [U0, U0, U1, U1, ...]
    zip1 v1.16b, v1.16b, v7.16b    // int16[U0, U0, U1, U1, ...]
    sub v1.8h, v1.8h, v9.8h    // D = U - 128

// Load 2 V bytes (V0, V0, V1, V1) -> 4 int16 in xmm2
    ldrh w8, [x4, x2]
    fmov s2, w8
    zip1 v2.16b, v2.16b, v2.16b
    zip1 v2.16b, v2.16b, v7.16b
    sub v2.8h, v2.8h, v9.8h    // E = V - 128

// R = clamp((75*C + 102*E + 32) >> 6)
    mov v3.16b, v2.16b
    mul v3.8h, v3.8h, v11.8h    // 102*E
    sqadd v3.8h, v3.8h, v0.8h
    sshr v3.8h, v3.8h, #6
    sqxtun v17.8b, v3.8h    // R0..R3 in low 32 bits
    sqxtun2 v17.16b, v7.8h
    mov v3.16b, v17.16b

// G = clamp((75*C - 25*D - 52*E + 32) >> 6)
    mov v4.16b, v1.16b
    mul v4.8h, v4.8h, v12.8h    // -25*D
    mov v5.16b, v2.16b
    mul v5.8h, v5.8h, v13.8h    // -52*E
    sqadd v4.8h, v4.8h, v5.8h
    sqadd v4.8h, v4.8h, v0.8h
    sshr v4.8h, v4.8h, #6
    sqxtun v17.8b, v4.8h    // G0..G3 in low 32 bits
    sqxtun2 v17.16b, v7.8h
    mov v4.16b, v17.16b

// B = clamp((75*C + 129*D + 32) >> 6)
    mov v5.16b, v1.16b
    mul v5.8h, v5.8h, v14.8h    // 129*D
    sqadd v5.8h, v5.8h, v0.8h
    sshr v5.8h, v5.8h, #6
    sqxtun v17.8b, v5.8h    // B0..B3 in low 32 bits
    sqxtun2 v17.16b, v7.8h
    mov v5.16b, v17.16b

// Interleave BGRA: [B0,G0,B1,G1,...] and [R0,0,R1,0,...] -> [B,G,R,FF]
    zip1 v5.16b, v5.16b, v4.16b    // [B0,G0, B1,G1, B2,G2, B3,G3, ...]
    zip1 v3.16b, v3.16b, v7.16b    // [R0,00, R1,00, R2,00, R3,00, ...]
    zip1 v5.8h, v5.8h, v3.8h    // [B0,G0,R0,00, B1,G1,R1,00, ...]
    orr v5.16b, v5.16b, v15.16b    // set alpha = 0xFF
    add x16, x21, x3, lsl #2
    str q5, [x16]

    add w3, w3, #4
    b vp8_yuv420_to_bgra.sse_loop

vp8_yuv420_to_bgra.scalar_loop:
    cmp w3, w5
    b.hs vp8_yuv420_to_bgra.row_next
    ldrb w8, [x23, x3]
    sub w8, w8, #16
    mov w13, #298
    mul w8, w8, w13
    add w8, w8, #128    // base = 298*C + 128
    mov w2, w3
    lsr w2, w2, #1
    ldrb w9, [x24, x2]
    sub w9, w9, #128    // D
    ldrb w10, [x4, x2]
    sub w10, w10, #128    // E

// R
    mov w13, #409
    mul w2, w10, w13
    add w2, w2, w8
    asr w2, w2, #8
    cmp w2, #0
    b.pl vp8_yuv420_to_bgra.sr_hi
    mov w2, #0
vp8_yuv420_to_bgra.sr_hi:
    cmp w2, #255
    b.le vp8_yuv420_to_bgra.sr_ok
    mov w2, #255
vp8_yuv420_to_bgra.sr_ok:
    lsl w2, w2, #16
    orr w2, w2, #0xff000000
    str x2, [x28, #-8]!

// G
    mov w13, #-100
    mul w2, w9, w13
    mov w13, #-208
    mul w10, w10, w13
    add w2, w2, w10
    add w2, w2, w8
    asr w2, w2, #8
    cmp w2, #0
    b.pl vp8_yuv420_to_bgra.sg_hi
    mov w2, #0
vp8_yuv420_to_bgra.sg_hi:
    cmp w2, #255
    b.le vp8_yuv420_to_bgra.sg_ok
    mov w2, #255
vp8_yuv420_to_bgra.sg_ok:
    lsl w2, w2, #8
    ldr x10, [x28], #8
    orr w10, w10, w2

// B
    mov w13, #516
    mul w2, w9, w13
    add w2, w2, w8
    asr w2, w2, #8
    cmp w2, #0
    b.pl vp8_yuv420_to_bgra.sb_hi
    mov w2, #0
vp8_yuv420_to_bgra.sb_hi:
    cmp w2, #255
    b.le vp8_yuv420_to_bgra.sb_ok
    mov w2, #255
vp8_yuv420_to_bgra.sb_ok:
    orr w10, w10, w2
    str w10, [x21, x3, lsl #2]

    add w3, w3, #1
    b vp8_yuv420_to_bgra.scalar_loop

vp8_yuv420_to_bgra.row_next:
    mov w8, w5
    lsl w8, w8, #2
    add x21, x21, x8
    add w22, w22, #1
    b vp8_yuv420_to_bgra.row_loop

vp8_yuv420_to_bgra.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: clamp_qidx(eax=idx) -> eax (0..127)
// ============================================================================
vp8_clamp_qidx:
    cmp w8, #0
    b.pl vp8_clamp_qidx.hi
    mov w8, #0
    return
vp8_clamp_qidx.hi:
    cmp w8, #127
    b.le vp8_clamp_qidx.ok
    mov w8, #127
vp8_clamp_qidx.ok:
    return

// ============================================================================
// Core RFC 6386 VP8 Keyframe Decoder
// vp8_decode_frame(rdi=frame_ptr, rsi=frame_len, rdx=img_asset_ptr) -> rax (0 ok, -1 err)
// Allocates BGRA buffer into img_asset_ptr (or reuses pre-allocated IMG_PIXELS
// if IMG_VALID == 2 and dims match, used internally by webm_decode!).
// ============================================================================
vp8_decode_frame:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #120    // 6 pushes + ret + 120 = 176 (16-byte aligned!)

// Locals:
// [rsp + 0]  = frame_ptr
// [rsp + 8]  = frame_len
// [rsp + 16] = img_asset_ptr
// [rsp + 24] = first_part_size (qword)
// [rsp + 32] = y_ac_qi (d), [rsp+36]=y_dc_d, [rsp+40]=y2_dc_d, [rsp+44]=y2_ac_d
// [rsp + 48] = uv_dc_d (d), [rsp+52]=uv_ac_d
// [rsp + 56] = mb_y (d), [rsp + 60] = mb_x (d)
// [rsp + 64] = cur_bd (qword)
// [rsp + 72] = cur_dq_ptr (qword)
// [rsp + 80] = out_pixels (qword)
// [rsp + 88] = out_alloc_size (qword)
// [rsp + 96] = y_mb_ptr (qword)
// [rsp + 104]= u_mb_ptr (qword)
// [rsp + 112]= v_mb_ptr (qword)

    str x0, [x28]
    str x1, [x28, #8]
    str x2, [x28, #16]
    mov w19, #0    // ctx = 0
    str xzr, [x28, #80]
    str xzr, [x28, #88]

    cbz x0, vp8_decode_frame.fail
    cbz x2, vp8_decode_frame.fail
    cmp x1, #16
    b.lo vp8_decode_frame.fail

// 1. Uncompressed 3-byte frame tag
    ldrb w8, [x0]
    ldrb w3, [x0, #1]
    lsl w3, w3, #8
    orr w8, w8, w3
    ldrb w3, [x0, #2]
    lsl w3, w3, #16
    orr w8, w8, w3

    tst w8, #0x1    // frame_type == 0 (keyframe)?
    b.ne vp8_decode_frame.fail
    lsr w8, w8, #5    // first_part_size (19 bits)
    str x8, [x28, #24]
    add x3, x8, #10
    cmp x3, x1
    b.hi vp8_decode_frame.fail

// 2. Keyframe 3-byte start code 0x9D 0x01 0x2A
    ldrb w14, [x0, #3]
    cmp w14, #157
    b.ne vp8_decode_frame.fail
    ldrb w14, [x0, #4]
    cmp w14, #1
    b.ne vp8_decode_frame.fail
    ldrb w14, [x0, #5]
    cmp w14, #42
    b.ne vp8_decode_frame.fail

// 3. Dimensions (14-bit width & height)
    ldrh w21, [x0, #6]
    and w21, w21, #0x3fff    // width
    ldrh w22, [x0, #8]
    and w22, w22, #0x3fff    // height
    cbz w21, vp8_decode_frame.fail
    cbz w22, vp8_decode_frame.fail
    cmp w21, #4096    // cmp r12d, VP8_MAX_DIM
    b.hi vp8_decode_frame.fail
    cmp w22, #4096    // cmp r13d, VP8_MAX_DIM
    b.hi vp8_decode_frame.fail

// Allocate Vp8Dec context page (4096 B)
    mov w0, #4096    // mov rdi, VP8_CTX_SIZE
    call mem_alloc_pages
    cbz x8, vp8_decode_frame.fail
    mov x19, x8
    mov x0, x19
    mov w1, #4096    // mov esi, VP8_CTX_SIZE
    call mem_zero

    str w21, [x19]    // mov [rbx + VP8_WIDTH], r12d
    str w22, [x19, #4]    // mov [rbx + VP8_HEIGHT], r13d
    add w8, w21, #15
    lsr w8, w8, #4
    str w8, [x19, #8]    // mov [rbx + VP8_MB_COLS], eax
    add w3, w22, #15
    lsr w3, w3, #4
    str w3, [x19, #12]    // mov [rbx + VP8_MB_ROWS], ecx

// Y stride = mb_cols*16 + 32, UV stride = mb_cols*8 + 16
    mov w2, w8
    lsl w2, w2, #4
    add w2, w2, #32
    str w2, [x19, #16]    // mov [rbx + VP8_Y_STRIDE], edx
    mov w2, w8
    lsl w2, w2, #3
    add w2, w2, #16
    str w2, [x19, #20]    // mov [rbx + VP8_UV_STRIDE], edx

// Initialize Partition 0 BoolDec
    add x0, x19, #320    // lea rdi, [rbx + VP8_PART0]
    ldr x1, [x28]
    add x1, x1, #10
    ldr x2, [x28, #24]
    call vp8_bool_init

// --- Partition 0 Keyframe Header (RFC 6386 Section 9) ---
    add x21, x19, #320    // lea r12, [rbx + VP8_PART0]
// color_space (1b) + clamping_type (1b)
    mov x0, x21
    mov w1, #2
    call vp8_read_lit

// Segmentation (Section 9.3)
    mov w14, #255    // mov byte [rbx + VP8_SEG_PROBS + 0], 255
    strb w14, [x19, #152]
    mov w14, #255    // mov byte [rbx + VP8_SEG_PROBS + 1], 255
    strb w14, [x19, #153]
    mov w14, #255    // mov byte [rbx + VP8_SEG_PROBS + 2], 255
    strb w14, [x19, #154]
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    str w8, [x19, #36]    // mov [rbx + VP8_SEG_ENABLED], eax
    cbz w8, vp8_decode_frame.after_seg

    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    str w8, [x19, #40]    // mov [rbx + VP8_SEG_UPDATE_MAP], eax
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    cbz w8, vp8_decode_frame.seg_map_probs

// segment_feature_mode (0=delta, 1=abs)
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    str w8, [x19, #44]    // mov [rbx + VP8_SEG_ABS], eax

// 4 quantizer feature values
    mov w22, #0
vp8_decode_frame.sq_loop:
    cmp w22, #4
    b.hs vp8_decode_frame.slf_init
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    cbz w8, vp8_decode_frame.sq_next
    mov x0, x21
    mov w1, #7
    call vp8_read_signed
    add x16, x19, x22, lsl #2    // mov [rbx + VP8_SEG_QUANT + r13*4], eax
    str w8, [x16, #156]
vp8_decode_frame.sq_next:
    add w22, w22, #1
    b vp8_decode_frame.sq_loop

vp8_decode_frame.slf_init:
    mov w22, #0
vp8_decode_frame.slf_loop:
    cmp w22, #4
    b.hs vp8_decode_frame.seg_map_probs
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    cbz w8, vp8_decode_frame.slf_next
    mov x0, x21
    mov w1, #6
    call vp8_read_signed
    add x16, x19, x22, lsl #2    // mov [rbx + VP8_SEG_LF + r13*4], eax
    str w8, [x16, #172]
vp8_decode_frame.slf_next:
    add w22, w22, #1
    b vp8_decode_frame.slf_loop

vp8_decode_frame.seg_map_probs:
    // cmp dword [rbx + VP8_SEG_UPDATE_MAP], 0
    ldr w14, [x19, #40]
    cbz w14, vp8_decode_frame.after_seg
    mov w22, #0
vp8_decode_frame.smp_loop:
    cmp w22, #3
    b.hs vp8_decode_frame.after_seg
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    cbz w8, vp8_decode_frame.smp_next
    mov x0, x21
    mov w1, #8
    call vp8_read_lit
    add x16, x19, x22    // mov [rbx + VP8_SEG_PROBS + r13], al
    strb w8, [x16, #152]
vp8_decode_frame.smp_next:
    add w22, w22, #1
    b vp8_decode_frame.smp_loop

vp8_decode_frame.after_seg:
// Loop filter parameters (Section 9.4)
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    str w8, [x19, #48]    // mov [rbx + VP8_FILTER_TYPE], eax
    mov x0, x21
    mov w1, #6
    call vp8_read_lit
    str w8, [x19, #52]    // mov [rbx + VP8_LF_LEVEL], eax
    mov x0, x21
    mov w1, #3
    call vp8_read_lit
    str w8, [x19, #56]    // mov [rbx + VP8_SHARPNESS], eax
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    str w8, [x19, #60]    // mov [rbx + VP8_LF_DELTA_EN], eax
    cbz w8, vp8_decode_frame.after_lf

    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    cbz w8, vp8_decode_frame.after_lf
    mov w22, #0
vp8_decode_frame.lfr_loop:
    cmp w22, #4
    b.hs vp8_decode_frame.lfm_init
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    cbz w8, vp8_decode_frame.lfr_next
    mov x0, x21
    mov w1, #6
    call vp8_read_signed
    add x16, x19, x22, lsl #2    // mov [rbx + VP8_REF_LF_DELTA + r13*4], eax
    str w8, [x16, #188]
vp8_decode_frame.lfr_next:
    add w22, w22, #1
    b vp8_decode_frame.lfr_loop
vp8_decode_frame.lfm_init:
    mov w22, #0
vp8_decode_frame.lfm_loop:
    cmp w22, #4
    b.hs vp8_decode_frame.after_lf
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    cbz w8, vp8_decode_frame.lfm_next
    mov x0, x21
    mov w1, #6
    call vp8_read_signed
    add x16, x19, x22, lsl #2    // mov [rbx + VP8_MODE_LF_DELTA + r13*4], eax
    str w8, [x16, #204]
vp8_decode_frame.lfm_next:
    add w22, w22, #1
    b vp8_decode_frame.lfm_loop

vp8_decode_frame.after_lf:
// Token partitions (Section 9.5)
    mov x0, x21
    mov w1, #2
    call vp8_read_lit
    mov w3, w8
    mov w8, #1
    lsl w8, w8, w3
    str w8, [x19, #24]    // mov [rbx + VP8_NUM_PARTS], eax

// Initialize token partition BoolDecs
    ldr x23, [x28]
    add x23, x23, #10
    ldr x15, [x28, #24]    // start of token partition area
    add x23, x23, x15
    ldr x24, [x28]
    ldr x15, [x28, #8]    // frame end
    add x24, x24, x15
    ldr w22, [x19, #24]    // mov r13d, [rbx + VP8_NUM_PARTS]
    sub w4, w22, #1
    mov w13, #3    // size table bytes = (num_parts - 1) * 3
    mul w4, w4, w13
    add x5, x23, x4    // data_cursor after size table
    cmp x5, x24
    b.hi vp8_decode_frame.fail

    mov w3, #0    // p = 0 .. num_parts-1
vp8_decode_frame.init_parts:
    cmp w3, w22
    b.hs vp8_decode_frame.parts_done
    mov w8, w3
    lsl w8, w8, #5    // * BD_SIZE (32)
    add x0, x19, x8    // lea rdi, [rbx + VP8_PARTS + rax]
    add x0, x0, #352
    mov x1, x5
    sub w2, w22, #1
    cmp w3, w2
    b.eq vp8_decode_frame.last_part
// Read 3-byte LE partition size from r14 + ecx*3
    mov w13, #3
    mul w8, w3, w13
    ldrb w2, [x23, x8]
    add x16, x23, x8
    ldrb w9, [x16, #1]
    lsl w9, w9, #8
    orr w2, w2, w9
    add x16, x23, x8
    ldrb w9, [x16, #2]
    lsl w9, w9, #16
    orr w2, w2, w9
    add x8, x5, x2
    cmp x8, x24
    b.hi vp8_decode_frame.fail
    stp x5, x3, [x28, #-16]!
    str x2, [x28, #-8]!
    call vp8_bool_init
    ldp x2, x5, [x28], #16
    ldr x3, [x28], #8
    add x5, x5, x2
    add w3, w3, #1
    b vp8_decode_frame.init_parts
vp8_decode_frame.last_part:
    mov x2, x24
    sub x2, x2, x5
    str x3, [x28, #-8]!
    call vp8_bool_init
    ldr x3, [x28], #8
    add w3, w3, #1
    b vp8_decode_frame.init_parts
vp8_decode_frame.parts_done:

// Dequantization indices (Section 9.6)
    mov x0, x21
    mov w1, #7
    call vp8_read_lit
    str w8, [x28, #32]    // y_ac_qi

    mov w22, #0    // 5 optional 4-bit signed deltas at [rsp+36..52]
vp8_decode_frame.dq_deltas:
    cmp w22, #5
    b.hs vp8_decode_frame.build_dquant
    add x16, x28, x22, lsl #2
    str wzr, [x16, #36]
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    cbz w8, vp8_decode_frame.dq_dnext
    mov x0, x21
    mov w1, #4
    call vp8_read_signed
    add x16, x28, x22, lsl #2
    str w8, [x16, #36]
vp8_decode_frame.dq_dnext:
    add w22, w22, #1
    b vp8_decode_frame.dq_deltas

vp8_decode_frame.build_dquant:
// Populate VP8_DQUANT[0..3] (6 dwords each: y1_dc, y1_ac, y2_dc, y2_ac, uv_dc, uv_ac)
    mov w22, #0    // seg = 0..3
vp8_decode_frame.seg_dq_loop:
    cmp w22, #4
    b.hs vp8_decode_frame.after_dq
    ldr w23, [x28, #32]    // base qi = y_ac_qi
    // cmp dword [rbx + VP8_SEG_ENABLED], 0
    ldr w14, [x19, #36]
    cbz w14, vp8_decode_frame.sdq_base_ok
    // cmp dword [rbx + VP8_SEG_ABS], 0
    ldr w14, [x19, #44]
    cbz w14, vp8_decode_frame.sdq_delta
    add x16, x19, x22, lsl #2    // mov r14d, [rbx + VP8_SEG_QUANT + r13*4]
    ldr w23, [x16, #156]
    b vp8_decode_frame.sdq_base_ok
vp8_decode_frame.sdq_delta:
    add x16, x19, x22, lsl #2    // add r14d, [rbx + VP8_SEG_QUANT + r13*4]
    ldr w15, [x16, #156]
    add w23, w23, w15
vp8_decode_frame.sdq_base_ok:
    mov w13, #24
    mul w24, w22, w13
    add x24, x19, x24    // lea r15, [rbx + VP8_DQUANT + r15]
    add x24, x24, #220

// y1_dc = dc_qlookup[clamp(qi + y_dc_d)]
    mov w8, w23
    ldr w15, [x28, #36]
    add w8, w8, w15
    call vp8_clamp_qidx
    adrp x3, vp8_dc_qlookup
    add x3, x3, :lo12:vp8_dc_qlookup
    ldrh w8, [x3, x8, lsl #1]
    str w8, [x24]

// y1_ac = ac_qlookup[clamp(qi)]
    mov w8, w23
    call vp8_clamp_qidx
    adrp x3, vp8_ac_qlookup
    add x3, x3, :lo12:vp8_ac_qlookup
    ldrh w8, [x3, x8, lsl #1]
    str w8, [x24, #4]

// y2_dc = dc_qlookup[clamp(qi + y2_dc_d)] * 2
    mov w8, w23
    ldr w15, [x28, #40]
    add w8, w8, w15
    call vp8_clamp_qidx
    adrp x3, vp8_dc_qlookup
    add x3, x3, :lo12:vp8_dc_qlookup
    ldrh w8, [x3, x8, lsl #1]
    lsl w8, w8, #1
    str w8, [x24, #8]

// y2_ac = max(8, (ac_qlookup[clamp(qi + y2_ac_d)] * 155) / 100)
    mov w8, w23
    ldr w15, [x28, #44]
    add w8, w8, w15
    call vp8_clamp_qidx
    adrp x3, vp8_ac_qlookup
    add x3, x3, :lo12:vp8_ac_qlookup
    ldrh w8, [x3, x8, lsl #1]
    mov w13, #155
    mul w8, w8, w13
    mov w2, #0
    mov w3, #100
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #8
    b.ge vp8_decode_frame.y2ac_ok
    mov w8, #8
vp8_decode_frame.y2ac_ok:
    str w8, [x24, #12]

// uv_dc = min(132, dc_qlookup[clamp(qi + uv_dc_d)])
    mov w8, w23
    ldr w15, [x28, #48]
    add w8, w8, w15
    call vp8_clamp_qidx
    adrp x3, vp8_dc_qlookup
    add x3, x3, :lo12:vp8_dc_qlookup
    ldrh w8, [x3, x8, lsl #1]
    cmp w8, #132
    b.le vp8_decode_frame.uvdc_ok
    mov w8, #132
vp8_decode_frame.uvdc_ok:
    str w8, [x24, #16]

// uv_ac = ac_qlookup[clamp(qi + uv_ac_d)]
    mov w8, w23
    ldr w15, [x28, #52]
    add w8, w8, w15
    call vp8_clamp_qidx
    adrp x3, vp8_ac_qlookup
    add x3, x3, :lo12:vp8_ac_qlookup
    ldrh w8, [x3, x8, lsl #1]
    str w8, [x24, #20]

    add w22, w22, #1
    b vp8_decode_frame.seg_dq_loop

vp8_decode_frame.after_dq:
// refresh_entropy_probs (1 bit)
    mov x0, x21
    mov w1, #1
    call vp8_read_lit

// Token probability updates (Section 13.4): copy defaults then update 1056 entries
    add x0, x19, #1024    // lea rdi, [rbx + VP8_COEFF_PROBS]
    adrp x1, vp8_default_coeff_probs
    add x1, x1, :lo12:vp8_default_coeff_probs
    mov w2, #1056
    call mem_copy

    mov w22, #0
    adrp x23, vp8_coeff_update_probs
    add x23, x23, :lo12:vp8_coeff_update_probs
vp8_decode_frame.prob_upd_loop:
    cmp w22, #1056
    b.hs vp8_decode_frame.prob_upd_done
    mov x0, x21
    ldrb w1, [x23, x22]
    call vp8_read_bool
    cbz w8, vp8_decode_frame.prob_upd_next
    mov x0, x21
    mov w1, #8
    call vp8_read_lit
    add x16, x19, x22    // mov [rbx + VP8_COEFF_PROBS + r13], al
    strb w8, [x16, #1024]
vp8_decode_frame.prob_upd_next:
    add w22, w22, #1
    b vp8_decode_frame.prob_upd_loop
vp8_decode_frame.prob_upd_done:

// mb_no_skip_coeff (Section 9.10)
    mov x0, x21
    mov w1, #1
    call vp8_read_lit
    str w8, [x19, #28]    // mov [rbx + VP8_MB_NO_SKIP], eax
    cbz w8, vp8_decode_frame.alloc_planes
    mov x0, x21
    mov w1, #8
    call vp8_read_lit
    str w8, [x19, #32]    // mov [rbx + VP8_PROB_SKIP], eax

// ------------------------------------------------------------------------
// Allocate Padded Y, U, V Planes + Above-Row Context Buffers
// ------------------------------------------------------------------------
vp8_decode_frame.alloc_planes:
// Y plane: (mb_rows*16 + 2) * y_stride
    ldr w8, [x19, #12]    // mov eax, [rbx + VP8_MB_ROWS]
    lsl w8, w8, #4
    add w8, w8, #2
    ldr w3, [x19, #16]    // mov ecx, [rbx + VP8_Y_STRIDE]
    mul x8, x3, x8
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #72]    // mov [rbx + VP8_Y_ALLOC], rax
    mov x0, x8
    call mem_alloc_pages
    cbz x8, vp8_decode_frame.fail
    str x8, [x19, #64]    // mov [rbx + VP8_Y_BASE], rax
    ldr w3, [x19, #16]    // mov ecx, [rbx + VP8_Y_STRIDE]
    add x2, x8, x3
    add x2, x2, #16
    str x2, [x19, #80]    // mov [rbx + VP8_Y_PIX], rdx

// Pre-fill Y top border row (-1) with 127, left border col (-1) with 129
    mov x0, x8
    mov w1, #127
    mov w2, w3
    call mem_set
    ldr w8, [x19, #12]    // mov eax, [rbx + VP8_MB_ROWS]
    lsl w8, w8, #4
    ldr x0, [x19, #80]    // mov rdi, [rbx + VP8_Y_PIX]
    ldrsw x3, [x19, #16]    // movsxd rcx, dword [rbx + VP8_Y_STRIDE]
vp8_decode_frame.y_lborder:
    mov w14, #129
    strb w14, [x0, #-1]
    add x0, x0, x3
    subs w8, w8, #1
    b.ne vp8_decode_frame.y_lborder

// U & V planes: (mb_rows*8 + 2) * uv_stride
    ldr w8, [x19, #12]    // mov eax, [rbx + VP8_MB_ROWS]
    lsl w8, w8, #3
    add w8, w8, #2
    ldr w3, [x19, #20]    // mov ecx, [rbx + VP8_UV_STRIDE]
    mul x8, x3, x8
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #96]    // mov [rbx + VP8_U_ALLOC], rax
    str x8, [x19, #120]    // mov [rbx + VP8_V_ALLOC], rax
    mov x0, x8
    call mem_alloc_pages
    cbz x8, vp8_decode_frame.fail
    str x8, [x19, #88]    // mov [rbx + VP8_U_BASE], rax
    ldr w3, [x19, #20]    // mov ecx, [rbx + VP8_UV_STRIDE]
    add x2, x8, x3
    add x2, x2, #8
    str x2, [x19, #104]    // mov [rbx + VP8_U_PIX], rdx
    mov x0, x8
    mov w1, #127
    mov w2, w3
    call mem_set
    ldr w8, [x19, #12]    // mov eax, [rbx + VP8_MB_ROWS]
    lsl w8, w8, #3
    ldr x0, [x19, #104]    // mov rdi, [rbx + VP8_U_PIX]
    ldrsw x3, [x19, #20]    // movsxd rcx, dword [rbx + VP8_UV_STRIDE]
vp8_decode_frame.u_lborder:
    mov w14, #129
    strb w14, [x0, #-1]
    add x0, x0, x3
    subs w8, w8, #1
    b.ne vp8_decode_frame.u_lborder

    ldr x0, [x19, #120]    // mov rdi, [rbx + VP8_V_ALLOC]
    call mem_alloc_pages
    cbz x8, vp8_decode_frame.fail
    str x8, [x19, #112]    // mov [rbx + VP8_V_BASE], rax
    ldr w3, [x19, #20]    // mov ecx, [rbx + VP8_UV_STRIDE]
    add x2, x8, x3
    add x2, x2, #8
    str x2, [x19, #128]    // mov [rbx + VP8_V_PIX], rdx
    mov x0, x8
    mov w1, #127
    mov w2, w3
    call mem_set
    ldr w8, [x19, #12]    // mov eax, [rbx + VP8_MB_ROWS]
    lsl w8, w8, #3
    ldr x0, [x19, #128]    // mov rdi, [rbx + VP8_V_PIX]
    ldrsw x3, [x19, #20]    // movsxd rcx, dword [rbx + VP8_UV_STRIDE]
vp8_decode_frame.v_lborder:
    mov w14, #129
    strb w14, [x0, #-1]
    add x0, x0, x3
    subs w8, w8, #1
    b.ne vp8_decode_frame.v_lborder

// Above-row context arrays: 13 * mb_cols bytes (bmode*4, nzy*4, nzy2*1, nzu*2, nzv*2)
    ldr w8, [x19, #8]    // mov eax, [rbx + VP8_MB_COLS]
    lsl x8, x8, #4
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #144]    // mov [rbx + VP8_ABOVE_ALLOC], rax
    mov x0, x8
    call mem_alloc_pages
    cbz x8, vp8_decode_frame.fail
    str x8, [x19, #136]    // mov [rbx + VP8_ABOVE_BASE], rax
    mov x0, x8
    ldr x1, [x19, #144]    // mov rsi, [rbx + VP8_ABOVE_ALLOC]
    call mem_zero

    ldr x3, [x19, #136]    // mov rcx, [rbx + VP8_ABOVE_BASE]
    ldr w2, [x19, #8]    // mov edx, [rbx + VP8_MB_COLS]
    str x3, [x19, #800]    // mov [rbx + VP8_ABOVE_BMODE_OFF], rcx
    add x3, x3, x2, lsl #2
    str x3, [x19, #808]    // mov [rbx + VP8_ABOVE_NZY_OFF], rcx
    add x3, x3, x2, lsl #2
    str x3, [x19, #816]    // mov [rbx + VP8_ABOVE_NZY2_OFF], rcx
    add x3, x3, x2
    str x3, [x19, #824]    // mov [rbx + VP8_ABOVE_NZU_OFF], rcx
    add x3, x3, x2, lsl #1
    str x3, [x19, #832]    // mov [rbx + VP8_ABOVE_NZV_OFF], rcx

// ------------------------------------------------------------------------
// Main Macroblock Reconstruction Loop (mb_y = 0..mb_rows-1, mb_x = 0..mb_cols-1)
// ------------------------------------------------------------------------
    str wzr, [x28, #56]    // mb_y = 0
vp8_decode_frame.mb_row_loop:
    ldr w8, [x28, #56]
    ldr w15, [x19, #12]    // cmp eax, [rbx + VP8_MB_ROWS]
    cmp w8, w15
    b.hs vp8_decode_frame.decode_done

// Reset left-column contexts at start of every macroblock row
    str wzr, [x19, #608]    // mov dword [rbx + VP8_LEFT_BMODE], 0
    str wzr, [x19, #612]    // mov dword [rbx + VP8_LEFT_NZ_Y], 0
    str wzr, [x19, #616]    // mov dword [rbx + VP8_LEFT_NZ_Y2], 0
    str wzr, [x19, #620]    // mov dword [rbx + VP8_LEFT_NZ_U], 0
    str wzr, [x19, #624]    // mov dword [rbx + VP8_LEFT_NZ_V], 0

// Select token partition BoolDec for this row: part = mb_y & (num_parts - 1)
    ldr w3, [x19, #24]    // mov ecx, [rbx + VP8_NUM_PARTS]
    sub w3, w3, #1
    and w8, w8, w3
    lsl w8, w8, #5    // * BD_SIZE (32)
    add x8, x19, x8    // lea rax, [rbx + VP8_PARTS + rax]
    add x8, x8, #352
    str x8, [x28, #64]    // cur_bd

    str wzr, [x28, #60]    // mb_x = 0
vp8_decode_frame.mb_col_loop:
    ldr w8, [x28, #60]
    ldr w15, [x19, #8]    // cmp eax, [rbx + VP8_MB_COLS]
    cmp w8, w15
    b.hs vp8_decode_frame.mb_row_next

// Compute y_mb_ptr, u_mb_ptr, v_mb_ptr
    ldr w3, [x19, #16]    // mov ecx, [rbx + VP8_Y_STRIDE]
    ldr w8, [x28, #56]
    lsl w8, w8, #4
    mul x8, x3, x8
    ldr w2, [x28, #60]
    lsl w2, w2, #4
    add x8, x8, x2
    ldr x15, [x19, #80]    // add rax, [rbx + VP8_Y_PIX]
    add x8, x8, x15
    str x8, [x28, #96]    // y_mb_ptr

// Save MB top-right 4 pixels for B_PRED right-edge subblocks (3, 7, 11, 15)
    mov x4, x8
    sub x4, x4, x3    // above row of MB
    ldr w14, [x28, #56]
    cbz w14, vp8_decode_frame.tr_toprow
    ldr w2, [x28, #60]
    add w2, w2, #1
    ldr w15, [x19, #8]    // cmp edx, [rbx + VP8_MB_COLS]
    cmp w2, w15
    b.hs vp8_decode_frame.tr_rightmost
    ldr w8, [x4, #16]
    str w8, [x19, #644]    // mov [rbx + VP8_MB_TOPRIGHT], eax
    b vp8_decode_frame.tr_done
vp8_decode_frame.tr_toprow:
    mov w14, #0x7f7f7f7f    // mov dword [rbx + VP8_MB_TOPRIGHT], 0x7F7F7F7F
    str w14, [x19, #644]
    b vp8_decode_frame.tr_done
vp8_decode_frame.tr_rightmost:
    ldrb w8, [x4, #15]
    mov w13, #0x1010101
    mul w8, w8, w13
    str w8, [x19, #644]    // mov [rbx + VP8_MB_TOPRIGHT], eax
vp8_decode_frame.tr_done:

    ldr w3, [x19, #20]    // mov ecx, [rbx + VP8_UV_STRIDE]
    ldr w8, [x28, #56]
    lsl w8, w8, #3
    mul x8, x3, x8
    ldr w2, [x28, #60]
    lsl w2, w2, #3
    add x8, x8, x2
    mov x4, x8
    ldr x15, [x19, #104]    // add r8, [rbx + VP8_U_PIX]
    add x4, x4, x15
    str x4, [x28, #104]    // u_mb_ptr
    ldr x15, [x19, #128]    // add rax, [rbx + VP8_V_PIX]
    add x8, x8, x15
    str x8, [x28, #112]    // v_mb_ptr

// --- Decode MB Header from Partition 0 ---
    add x21, x19, #320    // lea r12, [rbx + VP8_PART0]
    str wzr, [x19, #648]    // mov dword [rbx + VP8_CUR_SEG], 0
    // cmp dword [rbx + VP8_SEG_ENABLED], 0
    ldr w14, [x19, #36]
    cbz w14, vp8_decode_frame.mb_chk_skip
    // cmp dword [rbx + VP8_SEG_UPDATE_MAP], 0
    ldr w14, [x19, #40]
    cbz w14, vp8_decode_frame.mb_chk_skip
    mov x0, x21
    adrp x1, vp8_segment_tree
    add x1, x1, :lo12:vp8_segment_tree
    add x2, x19, #152    // lea rdx, [rbx + VP8_SEG_PROBS]
    call vp8_read_tree
    str w8, [x19, #648]    // mov [rbx + VP8_CUR_SEG], eax

vp8_decode_frame.mb_chk_skip:
    ldr w14, [x19, #648]    // imul eax, [rbx + VP8_CUR_SEG], 24
    mov w13, #24
    mul w8, w14, w13
    add x8, x19, x8    // lea rax, [rbx + VP8_DQUANT + rax]
    add x8, x8, #220
    str x8, [x28, #72]    // cur_dq_ptr

    str wzr, [x19, #660]    // mov dword [rbx + VP8_CUR_SKIP], 0
    // cmp dword [rbx + VP8_MB_NO_SKIP], 0
    ldr w14, [x19, #28]
    cbz w14, vp8_decode_frame.mb_ymode
    mov x0, x21
    ldr w1, [x19, #32]    // mov esi, [rbx + VP8_PROB_SKIP]
    call vp8_read_bool
    str w8, [x19, #660]    // mov [rbx + VP8_CUR_SKIP], eax

vp8_decode_frame.mb_ymode:
    mov x0, x21
    adrp x1, vp8_kf_ymode_tree
    add x1, x1, :lo12:vp8_kf_ymode_tree
    adrp x2, vp8_kf_ymode_probs
    add x2, x2, :lo12:vp8_kf_ymode_probs
    call vp8_read_tree
    str w8, [x19, #652]    // mov [rbx + VP8_CUR_YMODE], eax

    cmp w8, #4    // cmp eax, B_PRED
    b.ne vp8_decode_frame.mb_non_bpred

// Read 16 4x4 B_PRED modes using above & left bmode contexts
    mov w22, #0    // by = 0..3
vp8_decode_frame.bm_y:
    cmp w22, #4
    b.hs vp8_decode_frame.mb_uvmode
    mov w23, #0    // bx = 0..3
vp8_decode_frame.bm_x:
    cmp w23, #4
    b.hs vp8_decode_frame.bm_yn
    ldr x4, [x19, #800]    // mov r8, [rbx + VP8_ABOVE_BMODE_OFF]
    ldr w8, [x28, #60]
    lsl w8, w8, #2
    add w8, w8, w23
    ldrb w5, [x4, x8]    // above_mode (0..9)
    add x16, x19, x22    // movzx r10d, byte [rbx + VP8_LEFT_BMODE + r13]  ; left_mode (0..9)
    ldrb w9, [x16, #608]
    mov w13, #90
    mul w5, w5, w13
    mov w13, #9
    mul w9, w9, w13
    add w5, w5, w9
    adrp x2, vp8_kf_bmode_probs
    add x2, x2, :lo12:vp8_kf_bmode_probs
    add x2, x2, x5
    mov x0, x21
    adrp x1, vp8_bmode_tree
    add x1, x1, :lo12:vp8_bmode_tree
    call vp8_read_tree
// Store bmode & update above/left contexts
    mov w3, w22
    lsl w3, w3, #2
    add w3, w3, w23
    add x16, x19, x3    // mov [rbx + VP8_BMODES + rcx], al
    strb w8, [x16, #628]
    ldr x4, [x19, #800]    // mov r8, [rbx + VP8_ABOVE_BMODE_OFF]
    ldr w3, [x28, #60]
    lsl w3, w3, #2
    add w3, w3, w23
    strb w8, [x4, x3]
    add x16, x19, x22    // mov [rbx + VP8_LEFT_BMODE + r13], al
    strb w8, [x16, #608]
    add w23, w23, #1
    b vp8_decode_frame.bm_x
vp8_decode_frame.bm_yn:
    add w22, w22, #1
    b vp8_decode_frame.bm_y

vp8_decode_frame.mb_non_bpred:
// Map y_mode -> B_*_PRED for above/left bmode context
    adrp x3, vp8_ymode_to_bmode
    add x3, x3, :lo12:vp8_ymode_to_bmode
    ldrb w8, [x3, x8]
    mov w13, #0x1010101
    mul w8, w8, w13
    ldr x4, [x19, #800]    // mov r8, [rbx + VP8_ABOVE_BMODE_OFF]
    ldr w3, [x28, #60]
    lsl w3, w3, #2
    str w8, [x4, x3]
    str w8, [x19, #608]    // mov [rbx + VP8_LEFT_BMODE], eax

vp8_decode_frame.mb_uvmode:
    mov x0, x21
    adrp x1, vp8_uv_mode_tree
    add x1, x1, :lo12:vp8_uv_mode_tree
    adrp x2, vp8_kf_uv_mode_probs
    add x2, x2, :lo12:vp8_kf_uv_mode_probs
    call vp8_read_tree
    str w8, [x19, #656]    // mov [rbx + VP8_CUR_UVMODE], eax

// --- Reconstruct Luma (Y) ---
    ldr w14, [x19, #652]    // cmp dword [rbx + VP8_CUR_YMODE], B_PRED
    cmp w14, #4
    b.eq vp8_decode_frame.recon_y_bpred

// 16x16 Luma Intra Prediction
    ldr x0, [x28, #96]
    ldr w1, [x19, #16]    // mov esi, [rbx + VP8_Y_STRIDE]
    ldr w2, [x19, #652]    // mov edx, [rbx + VP8_CUR_YMODE]
    ldr w3, [x28, #60]
    ldr w4, [x28, #56]
    mov w5, #16
    call vp8_pred_nxn

    // cmp dword [rbx + VP8_CUR_SKIP], 0
    ldr w14, [x19, #660]
    cbnz w14, vp8_decode_frame.skip_y_16x16

// Decode Y2 block (plane 1, first_coeff=0) -> IWHT -> 16 DC values
    ldr x4, [x19, #816]    // mov r8, [rbx + VP8_ABOVE_NZY2_OFF]
    ldr w8, [x28, #60]
    ldrb w4, [x4, x8]
    ldrb w3, [x19, #616]    // movzx ecx, byte [rbx + VP8_LEFT_NZ_Y2]
    add w4, w4, w3    // init_ctx (0..2)
    ldr x24, [x28, #72]    // cur_dq_ptr
    add x8, x19, #736    // lea rax, [rbx + VP8_BLK_COEFFS]
    str x8, [x28, #-8]!    // out_i32_16
    ldr w8, [x24, #12]    // y2_ac
    str x8, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #80]    // cur_bd
    mov w2, #1    // plane = 1 (Y2)
    mov w3, #0    // first_coeff = 0
    ldr w5, [x24, #8]    // y2_dc
    call vp8_decode_block
    add x28, x28, #16
    ldr x4, [x19, #816]    // mov r8, [rbx + VP8_ABOVE_NZY2_OFF]
    ldr w3, [x28, #60]
    strb w8, [x4, x3]
    strb w8, [x19, #616]    // mov [rbx + VP8_LEFT_NZ_Y2], al

    cbz w8, vp8_decode_frame.y2_zero
    add x0, x19, #736    // lea rdi, [rbx + VP8_BLK_COEFFS]
    add x1, x19, #672    // lea rsi, [rbx + VP8_Y2_COEFFS]
    call vp8_iwht4x4
    b vp8_decode_frame.y1_after_y2
vp8_decode_frame.y2_zero:
    add x0, x19, #672    // lea rdi, [rbx + VP8_Y2_COEFFS]
    mov w1, #64
    call mem_zero

vp8_decode_frame.y1_after_y2:
// Decode 16 Y1 subblocks (plane 0, first_coeff=1, DC from Y2_COEFFS)
    mov w22, #0    // by = 0..3
vp8_decode_frame.y1_row:
    cmp w22, #4
    b.hs vp8_decode_frame.recon_uv
    mov w23, #0    // bx = 0..3
vp8_decode_frame.y1_col:
    cmp w23, #4
    b.hs vp8_decode_frame.y1_rn
    ldr x4, [x19, #808]    // mov r8, [rbx + VP8_ABOVE_NZY_OFF]
    ldr w8, [x28, #60]
    lsl w8, w8, #2
    add w8, w8, w23
    ldrb w4, [x4, x8]
    add x16, x19, x22    // movzx ecx, byte [rbx + VP8_LEFT_NZ_Y + r13]
    ldrb w3, [x16, #612]
    add w4, w4, w3
    ldr x24, [x28, #72]
    add x8, x19, #736    // lea rax, [rbx + VP8_BLK_COEFFS]
    str x8, [x28, #-8]!
    ldr w8, [x24, #4]    // y1_ac
    str x8, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #80]    // cur_bd
    mov w2, #0    // plane = 0 (Y after Y2)
    mov w3, #1    // first_coeff = 1
    ldr w5, [x24]    // y1_dc (unused for i>=1)
    call vp8_decode_block
    add x28, x28, #16

    ldr x4, [x19, #808]    // mov r8, [rbx + VP8_ABOVE_NZY_OFF]
    ldr w3, [x28, #60]
    lsl w3, w3, #2
    add w3, w3, w23
    strb w8, [x4, x3]
    add x16, x19, x22    // mov [rbx + VP8_LEFT_NZ_Y + r13], al
    strb w8, [x16, #612]

// Insert DC from Y2_COEFFS[by*4 + bx]
    mov w3, w22
    lsl w3, w3, #2
    add w3, w3, w23
    add x16, x19, x3, lsl #2    // mov edx, [rbx + VP8_Y2_COEFFS + rcx*4]
    ldr w2, [x16, #672]
    str w2, [x19, #736]    // mov [rbx + VP8_BLK_COEFFS], edx
    orr w8, w8, w2
    cmp w8, #0
    b.eq vp8_decode_frame.y1_cn    // all 16 coeffs are 0 -> skip IDCT!

// Compute subblock dst ptr = y_mb_ptr + by*4*y_stride + bx*4
    ldr w3, [x19, #16]    // mov ecx, [rbx + VP8_Y_STRIDE]
    mov w8, w22
    lsl w8, w8, #2
    mul x8, x3, x8
    add x1, x8, x23, lsl #2
    ldr x15, [x28, #96]
    add x1, x1, x15
    add x0, x19, #736    // lea rdi, [rbx + VP8_BLK_COEFFS]
    mov w2, w3
    call vp8_idct4x4_add
vp8_decode_frame.y1_cn:
    add w23, w23, #1
    b vp8_decode_frame.y1_col
vp8_decode_frame.y1_rn:
    add w22, w22, #1
    b vp8_decode_frame.y1_row

vp8_decode_frame.skip_y_16x16:
// Zero Y and Y2 nz contexts (skip_coeff == 1)
    ldr x4, [x19, #816]    // mov r8, [rbx + VP8_ABOVE_NZY2_OFF]
    ldr w3, [x28, #60]
    strb wzr, [x4, x3]
    strb wzr, [x19, #616]    // mov byte [rbx + VP8_LEFT_NZ_Y2], 0
    ldr x4, [x19, #808]    // mov r8, [rbx + VP8_ABOVE_NZY_OFF]
    lsl w3, w3, #2
    str wzr, [x4, x3]
    str wzr, [x19, #612]    // mov dword [rbx + VP8_LEFT_NZ_Y], 0
    b vp8_decode_frame.recon_uv

// --- 4x4 B_PRED Reconstruction (predict -> decode -> idct_add per subblock!) ---
vp8_decode_frame.recon_y_bpred:
    mov w22, #0    // by = 0..3
vp8_decode_frame.bp_row:
    cmp w22, #4
    b.hs vp8_decode_frame.recon_uv
    mov w23, #0    // bx = 0..3
vp8_decode_frame.bp_col:
    cmp w23, #4
    b.hs vp8_decode_frame.bp_rn

// Subblock dst = y_mb_ptr + by*4*y_stride + bx*4
    ldr w3, [x19, #16]    // mov ecx, [rbx + VP8_Y_STRIDE]
    mov w8, w22
    lsl w8, w8, #2
    mul x8, x3, x8
    add x0, x8, x23, lsl #2
    ldr x15, [x28, #96]
    add x0, x0, x15
    str x0, [x28, #-8]!    // save subblock dst

    mov w8, w22
    lsl w8, w8, #2
    add w8, w8, w23
    add x16, x19, x8    // movzx edx, byte [rbx + VP8_BMODES + rax]
    ldrb w2, [x16, #628]
    mov w1, w3
    add x3, x19, #644    // lea rcx, [rbx + VP8_MB_TOPRIGHT]
    mov w4, w23
    call vp8_pred_4x4

    ldr x1, [x28], #8    // subblock dst
    // cmp dword [rbx + VP8_CUR_SKIP], 0
    ldr w14, [x19, #660]
    cbnz w14, vp8_decode_frame.bp_skip_blk

    str x1, [x28, #-8]!
    ldr x4, [x19, #808]    // mov r8, [rbx + VP8_ABOVE_NZY_OFF]
    ldr w8, [x28, #68]
    lsl w8, w8, #2
    add w8, w8, w23
    ldrb w4, [x4, x8]
    add x16, x19, x22    // movzx ecx, byte [rbx + VP8_LEFT_NZ_Y + r13]
    ldrb w3, [x16, #612]
    add w4, w4, w3
    ldr x24, [x28, #80]
    add x8, x19, #736    // lea rax, [rbx + VP8_BLK_COEFFS]
    str x8, [x28, #-8]!
    ldr w8, [x24, #4]    // y1_ac
    str x8, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #88]    // cur_bd
    mov w2, #3    // plane = 3 (Y without Y2)
    mov w3, #0    // first_coeff = 0
    ldr w5, [x24]    // y1_dc
    call vp8_decode_block
    add x28, x28, #16
    ldr x1, [x28], #8    // subblock dst

    ldr x4, [x19, #808]    // mov r8, [rbx + VP8_ABOVE_NZY_OFF]
    ldr w3, [x28, #60]
    lsl w3, w3, #2
    add w3, w3, w23
    strb w8, [x4, x3]
    add x16, x19, x22    // mov [rbx + VP8_LEFT_NZ_Y + r13], al
    strb w8, [x16, #612]

    cbz w8, vp8_decode_frame.bp_cn
    add x0, x19, #736    // lea rdi, [rbx + VP8_BLK_COEFFS]
    ldr w2, [x19, #16]    // mov edx, [rbx + VP8_Y_STRIDE]
    call vp8_idct4x4_add
    b vp8_decode_frame.bp_cn

vp8_decode_frame.bp_skip_blk:
    ldr x4, [x19, #808]    // mov r8, [rbx + VP8_ABOVE_NZY_OFF]
    ldr w3, [x28, #60]
    lsl w3, w3, #2
    add w3, w3, w23
    strb wzr, [x4, x3]
    add x16, x19, x22    // mov byte [rbx + VP8_LEFT_NZ_Y + r13], 0
    strb wzr, [x16, #612]
vp8_decode_frame.bp_cn:
    add w23, w23, #1
    b vp8_decode_frame.bp_col
vp8_decode_frame.bp_rn:
    add w22, w22, #1
    b vp8_decode_frame.bp_row

// --- Reconstruct Chroma (U & V, 8x8 each) ---
vp8_decode_frame.recon_uv:
// Predict U 8x8
    ldr x0, [x28, #104]
    ldr w1, [x19, #20]    // mov esi, [rbx + VP8_UV_STRIDE]
    ldr w2, [x19, #656]    // mov edx, [rbx + VP8_CUR_UVMODE]
    ldr w3, [x28, #60]
    ldr w4, [x28, #56]
    mov w5, #8
    call vp8_pred_nxn

// Predict V 8x8
    ldr x0, [x28, #112]
    ldr w1, [x19, #20]    // mov esi, [rbx + VP8_UV_STRIDE]
    ldr w2, [x19, #656]    // mov edx, [rbx + VP8_CUR_UVMODE]
    ldr w3, [x28, #60]
    ldr w4, [x28, #56]
    mov w5, #8
    call vp8_pred_nxn

    // cmp dword [rbx + VP8_CUR_SKIP], 0
    ldr w14, [x19, #660]
    cbnz w14, vp8_decode_frame.skip_uv

// Decode 4 U subblocks (plane 2, first_coeff=0)
    mov w22, #0    // by = 0..1
vp8_decode_frame.u_row:
    cmp w22, #2
    b.hs vp8_decode_frame.v_start
    mov w23, #0    // bx = 0..1
vp8_decode_frame.u_col:
    cmp w23, #2
    b.hs vp8_decode_frame.u_rn
    ldr x4, [x19, #824]    // mov r8, [rbx + VP8_ABOVE_NZU_OFF]
    ldr w8, [x28, #60]
    lsl w8, w8, #1
    add w8, w8, w23
    ldrb w4, [x4, x8]
    add x16, x19, x22    // movzx ecx, byte [rbx + VP8_LEFT_NZ_U + r13]
    ldrb w3, [x16, #620]
    add w4, w4, w3
    ldr x24, [x28, #72]
    add x8, x19, #736    // lea rax, [rbx + VP8_BLK_COEFFS]
    str x8, [x28, #-8]!
    ldr w8, [x24, #20]    // uv_ac
    str x8, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #80]    // cur_bd
    mov w2, #2    // plane = 2 (chroma)
    mov w3, #0    // first_coeff = 0
    ldr w5, [x24, #16]    // uv_dc
    call vp8_decode_block
    add x28, x28, #16

    ldr x4, [x19, #824]    // mov r8, [rbx + VP8_ABOVE_NZU_OFF]
    ldr w3, [x28, #60]
    lsl w3, w3, #1
    add w3, w3, w23
    strb w8, [x4, x3]
    add x16, x19, x22    // mov [rbx + VP8_LEFT_NZ_U + r13], al
    strb w8, [x16, #620]

    cbz w8, vp8_decode_frame.u_cn
    ldr w3, [x19, #20]    // mov ecx, [rbx + VP8_UV_STRIDE]
    mov w8, w22
    lsl w8, w8, #2
    mul x8, x3, x8
    add x1, x8, x23, lsl #2
    ldr x15, [x28, #104]
    add x1, x1, x15
    add x0, x19, #736    // lea rdi, [rbx + VP8_BLK_COEFFS]
    mov w2, w3
    call vp8_idct4x4_add
vp8_decode_frame.u_cn:
    add w23, w23, #1
    b vp8_decode_frame.u_col
vp8_decode_frame.u_rn:
    add w22, w22, #1
    b vp8_decode_frame.u_row

vp8_decode_frame.v_start:
    mov w22, #0
vp8_decode_frame.v_row:
    cmp w22, #2
    b.hs vp8_decode_frame.mb_col_next
    mov w23, #0
vp8_decode_frame.v_col:
    cmp w23, #2
    b.hs vp8_decode_frame.v_rn
    ldr x4, [x19, #832]    // mov r8, [rbx + VP8_ABOVE_NZV_OFF]
    ldr w8, [x28, #60]
    lsl w8, w8, #1
    add w8, w8, w23
    ldrb w4, [x4, x8]
    add x16, x19, x22    // movzx ecx, byte [rbx + VP8_LEFT_NZ_V + r13]
    ldrb w3, [x16, #624]
    add w4, w4, w3
    ldr x24, [x28, #72]
    add x8, x19, #736    // lea rax, [rbx + VP8_BLK_COEFFS]
    str x8, [x28, #-8]!
    ldr w8, [x24, #20]    // uv_ac
    str x8, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #80]    // cur_bd
    mov w2, #2    // plane = 2 (chroma)
    mov w3, #0    // first_coeff = 0
    ldr w5, [x24, #16]    // uv_dc
    call vp8_decode_block
    add x28, x28, #16

    ldr x4, [x19, #832]    // mov r8, [rbx + VP8_ABOVE_NZV_OFF]
    ldr w3, [x28, #60]
    lsl w3, w3, #1
    add w3, w3, w23
    strb w8, [x4, x3]
    add x16, x19, x22    // mov [rbx + VP8_LEFT_NZ_V + r13], al
    strb w8, [x16, #624]

    cbz w8, vp8_decode_frame.v_cn
    ldr w3, [x19, #20]    // mov ecx, [rbx + VP8_UV_STRIDE]
    mov w8, w22
    lsl w8, w8, #2
    mul x8, x3, x8
    add x1, x8, x23, lsl #2
    ldr x15, [x28, #112]
    add x1, x1, x15
    add x0, x19, #736    // lea rdi, [rbx + VP8_BLK_COEFFS]
    mov w2, w3
    call vp8_idct4x4_add
vp8_decode_frame.v_cn:
    add w23, w23, #1
    b vp8_decode_frame.v_col
vp8_decode_frame.v_rn:
    add w22, w22, #1
    b vp8_decode_frame.v_row

vp8_decode_frame.skip_uv:
    ldr w3, [x28, #60]
    lsl w3, w3, #1
    ldr x4, [x19, #824]    // mov r8, [rbx + VP8_ABOVE_NZU_OFF]
    strh wzr, [x4, x3]
    strh wzr, [x19, #620]    // mov word [rbx + VP8_LEFT_NZ_U], 0
    ldr x4, [x19, #832]    // mov r8, [rbx + VP8_ABOVE_NZV_OFF]
    strh wzr, [x4, x3]
    strh wzr, [x19, #624]    // mov word [rbx + VP8_LEFT_NZ_V], 0

vp8_decode_frame.mb_col_next:
    ldr w14, [x28, #60]
    add w14, w14, #1
    str w14, [x28, #60]
    b vp8_decode_frame.mb_col_loop
vp8_decode_frame.mb_row_next:
    ldr w14, [x28, #56]
    add w14, w14, #1
    str w14, [x28, #56]
    b vp8_decode_frame.mb_row_loop

// ------------------------------------------------------------------------
// Loop Filter + YUV420 -> BGRA Output into img_asset_ptr
// ------------------------------------------------------------------------
vp8_decode_frame.decode_done:
    mov x0, x19
    call vp8_loop_filter

    ldr x21, [x28, #16]    // img_asset_ptr
    ldr w8, [x19]    // mov eax, [rbx + VP8_WIDTH]
    ldr w3, [x19, #4]    // mov ecx, [rbx + VP8_HEIGHT]
    mul x8, x3, x8
    lsl x8, x8, #2    // width * height * 4
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #88]

// Check if caller provided a pre-allocated buffer (IMG_VALID == 2)
    ldr w14, [x21, #36]    // cmp dword [r12 + IMG_VALID], 2
    cmp w14, #2
    b.ne vp8_decode_frame.alloc_out
    ldr x2, [x21]    // mov rdx, [r12 + IMG_PIXELS]
    cbz x2, vp8_decode_frame.alloc_out
    ldr w8, [x19]    // mov eax, [rbx + VP8_WIDTH]
    ldr w15, [x21, #16]    // cmp eax, [r12 + IMG_WIDTH]
    cmp w8, w15
    b.ne vp8_decode_frame.alloc_out
    ldr w8, [x19, #4]    // mov eax, [rbx + VP8_HEIGHT]
    ldr w15, [x21, #20]    // cmp eax, [r12 + IMG_HEIGHT]
    cmp w8, w15
    b.ne vp8_decode_frame.alloc_out
    str x2, [x28, #80]
    b vp8_decode_frame.do_yuv

vp8_decode_frame.alloc_out:
    ldr x0, [x28, #88]
    call mem_alloc_pages
    cbz x8, vp8_decode_frame.fail
    str x8, [x28, #80]
    str x8, [x21]    // mov [r12 + IMG_PIXELS], rax
    ldr x8, [x28, #88]
    str x8, [x21, #8]    // mov [r12 + IMG_ALLOC_SIZE], rax
    ldr w8, [x19]    // mov eax, [rbx + VP8_WIDTH]
    str w8, [x21, #16]    // mov [r12 + IMG_WIDTH], eax
    ldr w8, [x19, #4]    // mov eax, [rbx + VP8_HEIGHT]
    str w8, [x21, #20]    // mov [r12 + IMG_HEIGHT], eax
    mov w14, #1    // mov dword [r12 + IMG_VALID], 1
    str w14, [x21, #36]

vp8_decode_frame.do_yuv:
    mov x0, x19
    ldr x1, [x28, #80]
    call vp8_yuv420_to_bgra

// Free temporary decoder buffers
    mov w24, #0    // return 0 (ok)
    b vp8_decode_frame.cleanup

vp8_decode_frame.fail:
    mov x24, #-1

vp8_decode_frame.cleanup:
    cbz x19, vp8_decode_frame.epilogue
    ldr x0, [x19, #64]    // mov rdi, [rbx + VP8_Y_BASE]
    ldr x1, [x19, #72]    // mov rsi, [rbx + VP8_Y_ALLOC]
    cbz x0, vp8_decode_frame.c_u
    call mem_free_pages
vp8_decode_frame.c_u:
    ldr x0, [x19, #88]    // mov rdi, [rbx + VP8_U_BASE]
    ldr x1, [x19, #96]    // mov rsi, [rbx + VP8_U_ALLOC]
    cbz x0, vp8_decode_frame.c_v
    call mem_free_pages
vp8_decode_frame.c_v:
    ldr x0, [x19, #112]    // mov rdi, [rbx + VP8_V_BASE]
    ldr x1, [x19, #120]    // mov rsi, [rbx + VP8_V_ALLOC]
    cbz x0, vp8_decode_frame.c_ab
    call mem_free_pages
vp8_decode_frame.c_ab:
    ldr x0, [x19, #136]    // mov rdi, [rbx + VP8_ABOVE_BASE]
    ldr x1, [x19, #144]    // mov rsi, [rbx + VP8_ABOVE_ALLOC]
    cbz x0, vp8_decode_frame.c_ctx
    call mem_free_pages
vp8_decode_frame.c_ctx:
    mov x0, x19
    mov w1, #4096    // mov esi, VP8_CTX_SIZE
    call mem_free_pages

vp8_decode_frame.epilogue:
    mov x8, x24
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// WebP Image Decoder (RIFF....WEBPVP8 )
// webp_decode(rdi=data_ptr, rsi=data_len, rdx=img_asset_ptr) -> rax (0 ok, -1 err)
// Parses RIFF/WEBP container, cleanly skips VP8X/ICCP/EXIF/ALPH chunks,
// and invokes vp8_decode_frame on the VP8 bitstream chunk.
// ============================================================================
webp_decode:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // data_ptr
    mov x21, x1    // data_len
    mov x22, x2    // img_asset_ptr

    cbz x19, webp_decode.fail
    cbz x22, webp_decode.fail
    cmp x21, #20
    b.lo webp_decode.fail

// Verify 'RIFF' at +0 and 'WEBP' at +8
    ldr w14, [x19]
    movz w13, #0x4952
    movk w13, #0x4646, lsl #16
    cmp w14, w13
    b.ne webp_decode.fail
    ldr w14, [x19, #8]
    movz w13, #0x4557
    movk w13, #0x5042, lsl #16
    cmp w14, w13
    b.ne webp_decode.fail

    mov w23, #12    // chunk cursor
webp_decode.chunk_loop:
    add x8, x23, #8
    cmp x8, x21
    b.hi webp_decode.fail

    ldr w8, [x19, x23]    // fourcc
    add x16, x19, x23    // chunk_size (u32 LE)
    ldr w3, [x16, #4]
    add x2, x23, #8
    add x4, x2, x3
    cmp x4, x21
    b.hi webp_decode.fail

    movz w13, #0x5056
    movk w13, #0x2038, lsl #16
    cmp w8, w13
    b.eq webp_decode.found_vp8

// Advance past chunk (+1 pad byte if chunk_size is odd)
    mov x8, x3
    add x8, x8, #1
    and x8, x8, #0xfffffffffffffffe
    add x23, x23, #8
    add x23, x23, x8
    b webp_decode.chunk_loop

webp_decode.found_vp8:
    add x0, x19, x23
    add x0, x0, #8
    mov x1, x3
    mov x2, x22
    call vp8_decode_frame
    b webp_decode.ret

webp_decode.fail:
    mov x8, #-1
webp_decode.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// WebM (EBML/Matroska) <video> Demuxer & Multi-Frame Player
// ============================================================================

// Internal: ebml_read_id(rdi=ptr, rsi=end) -> rax=id (0 err), rdx=bytes_read
ebml_read_id:
    cmp x0, x1
    b.hs ebml_read_id.err
    ldrb w8, [x0]
    cbz w8, ebml_read_id.err
    tst w8, #0x80
    b.ne ebml_read_id.len1
    tst w8, #0x40
    b.ne ebml_read_id.len2
    tst w8, #0x20
    b.ne ebml_read_id.len3
    tst w8, #0x10
    b.ne ebml_read_id.len4
    b ebml_read_id.err
ebml_read_id.len1:
    mov w2, #1
    return
ebml_read_id.len2:
    add x3, x0, #2
    cmp x3, x1
    b.hi ebml_read_id.err
    lsl w8, w8, #8
    ldrb w3, [x0, #1]
    orr w8, w8, w3
    mov w2, #2
    return
ebml_read_id.len3:
    add x3, x0, #3
    cmp x3, x1
    b.hi ebml_read_id.err
    lsl w8, w8, #16
    ldrb w3, [x0, #1]
    lsl w3, w3, #8
    orr w8, w8, w3
    ldrb w3, [x0, #2]
    orr w8, w8, w3
    mov w2, #3
    return
ebml_read_id.len4:
    add x3, x0, #4
    cmp x3, x1
    b.hi ebml_read_id.err
    ldr w8, [x0]
    rev w8, w8
    mov w2, #4
    return
ebml_read_id.err:
    mov w8, #0
    mov w2, #0
    return

// Internal: ebml_read_size(rdi=ptr, rsi=end) -> rax=size (-1 unknown/err), rdx=bytes_read
ebml_read_size:
    cmp x0, x1
    b.hs ebml_read_size.err
    ldrb w3, [x0]
    cbz w3, ebml_read_size.err
// Find highest set bit (7..0) -> len = 8 - bit_pos
    clz w4, w3    // 0..7
    eor w4, w4, #31
    mov w5, #8
    sub w5, w5, w4    // len = 1..8
    add x8, x0, x5
    cmp x8, x1
    b.hi ebml_read_size.err

// Mask off leading marker bit in first byte
    mov w8, #1
    mov w3, w4
    lsl w8, w8, w3
    sub w8, w8, #1    // mask = (1 << r8d) - 1
    ldrb w9, [x0]
    and w9, w9, w8    // val = first_byte & mask
    mov x8, x9

// Track all-1s mask to detect unknown/indefinite size
    mov w10, #1
    mov w3, w4
    lsl w10, w10, w3
    sub w10, w10, #1
    mov x9, x10    // all_ones

    mov w3, #1
ebml_read_size.sloop:
    cmp w3, w5
    b.hs ebml_read_size.sdone
    lsl x8, x8, #8
    ldrb w2, [x0, x3]
    orr x8, x8, x2
    lsl x9, x9, #8
    orr x9, x9, #0xff
    add w3, w3, #1
    b ebml_read_size.sloop
ebml_read_size.sdone:
    mov x2, x5
    cmp x8, x9
    b.eq ebml_read_size.unknown
    return
ebml_read_size.unknown:
    mov x8, #-2    // indefinite/unknown container size
    return
ebml_read_size.err:
    mov x8, #-1
    mov w2, #0
    return

// ============================================================================
// webm_reset_videos()
// Frees all multi-frame WebM playback buffers and resets video slots.
// ============================================================================
webm_reset_videos:
    stp x21, x19, [x28, #-16]!
    adrp x19, g_webm_videos
    add x19, x19, :lo12:g_webm_videos
    mov w21, #0
webm_reset_videos.loop:
    cmp w21, #8    // cmp r12d, WEBM_MAX_VIDEOS
    b.hs webm_reset_videos.clear
    ldr x0, [x19, #32]    // mov rdi, [rbx + WVID_FRAMES_PTR]
    ldr x1, [x19, #40]    // mov rsi, [rbx + WVID_ALLOC_SIZE]
    cbz x0, webm_reset_videos.next
    call mem_free_pages
webm_reset_videos.next:
    add x19, x19, #64    // add rbx, WVID_SIZE
    add w21, w21, #1
    b webm_reset_videos.loop
webm_reset_videos.clear:
    adrp x0, g_webm_videos
    add x0, x0, :lo12:g_webm_videos
    mov w1, #512    // mov esi, WEBM_MAX_VIDEOS * WVID_SIZE
    call mem_zero
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// webm_tick_videos(rdi=doc_ptr, rsi=now_ms) -> eax (1 if any frame stepped)
// Advances active WebM <video> elements at ~12.5-15 FPS in the GUI event loop.
// ============================================================================
webm_tick_videos:
    cbz x0, webm_tick_videos.ret0
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0    // doc_ptr
    mov x22, x1    // now_ms
    mov w23, #0    // any_changed = 0
    adrp x19, g_webm_videos
    add x19, x19, :lo12:g_webm_videos
    mov w24, #0

webm_tick_videos.loop:
    cmp w24, #8    // cmp r15d, WEBM_MAX_VIDEOS
    b.hs webm_tick_videos.done
    // cmp dword [rbx + WVID_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, webm_tick_videos.next
    ldr w14, [x19, #16]    // cmp dword [rbx + WVID_FRAME_CNT], 2
    cmp w14, #2
    b.lt webm_tick_videos.next

    ldr x8, [x19, #24]    // mov rax, [rbx + WVID_LAST_MS]
    cbnz x8, webm_tick_videos.chk_elapsed
    str x22, [x19, #24]    // mov [rbx + WVID_LAST_MS], r13
    b webm_tick_videos.next

webm_tick_videos.chk_elapsed:
    mov x3, x22
    sub x3, x3, x8
    ldrsw x2, [x19, #56]    // movsxd rdx, dword [rbx + WVID_DELAY_MS]
    cmp x2, #16
    b.ge webm_tick_videos.d_ok
    mov w2, #80    // mov edx, WEBM_DEFAULT_DELAY_MS
webm_tick_videos.d_ok:
    cmp x3, x2
    b.lt webm_tick_videos.next

    ldr w8, [x19, #20]    // mov eax, [rbx + WVID_CUR_FRAME]
    add w8, w8, #1
    ldr w15, [x19, #16]    // cmp eax, [rbx + WVID_FRAME_CNT]
    cmp w8, w15
    b.lt webm_tick_videos.fr_ok
    mov w8, #0
webm_tick_videos.fr_ok:
    str w8, [x19, #20]    // mov [rbx + WVID_CUR_FRAME], eax
    str x22, [x19, #24]    // mov [rbx + WVID_LAST_MS], r13

    ldr w3, [x19, #4]    // mov ecx, [rbx + WVID_IMG_SLOT]
    cmp w3, #0
    b.mi webm_tick_videos.next
    ldr w15, [x21, #80]    // cmp ecx, [r12 + DOC_IMAGE_COUNT]
    cmp w3, w15
    b.ge webm_tick_videos.next
    ldr x4, [x21, #72]    // mov r8, [r12 + DOC_IMAGES_PTR]
    cbz x4, webm_tick_videos.next
    mov x13, #48    // imul rcx, IMG_SIZE
    mul x3, x3, x13
    add x4, x4, x3
    // cmp dword [r8 + IMG_VALID], 0
    ldr w14, [x4, #36]
    cbz w14, webm_tick_videos.next
    ldr x0, [x4]    // mov rdi, [r8 + IMG_PIXELS]
    cbz x0, webm_tick_videos.next
    ldr w3, [x19, #8]    // mov ecx, [rbx + WVID_WIDTH]
    ldr w15, [x4, #16]    // cmp ecx, [r8 + IMG_WIDTH]
    cmp w3, w15
    b.ne webm_tick_videos.next
    ldr w3, [x19, #12]    // mov ecx, [rbx + WVID_HEIGHT]
    ldr w15, [x4, #20]    // cmp ecx, [r8 + IMG_HEIGHT]
    cmp w3, w15
    b.ne webm_tick_videos.next

    ldr x2, [x19, #48]    // mov rdx, [rbx + WVID_FRAME_BYTES]
    sxtw x1, w8
    mul x1, x2, x1
    ldr x15, [x19, #32]    // add rsi, [rbx + WVID_FRAMES_PTR]
    add x1, x1, x15
    call mem_copy
    mov w23, #1

webm_tick_videos.next:
    add x19, x19, #64    // add rbx, WVID_SIZE
    add w24, w24, #1
    b webm_tick_videos.loop

webm_tick_videos.done:
    mov w8, w23
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
webm_tick_videos.ret0:
    mov w8, #0
    return

// ============================================================================
// webm_decode(rdi=data_ptr, rsi=data_len, rdx=img_asset_ptr, ecx=img_slot_idx)
// -> rax = 0 ok, -1 err
// Demuxes EBML/Matroska WebM container, extracts VP8 keyframes from SimpleBlock
// (0xA3) / Block (0xA1), populates img_asset_ptr with frame 0, and registers
// multi-frame playback buffer (up to 32 frames) for webm_tick_videos.
// ============================================================================
webm_decode:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #136    // 6 pushes + ret + 136 = 192 (16-byte aligned!)

// Locals:
// [rsp + 0]   = img_asset_ptr
// [rsp + 8]   = img_slot_idx (d)
// [rsp + 12]  = frame_cnt (d)
// [rsp + 16]  = width (d)
// [rsp + 20]  = height (d)
// [rsp + 24]  = frame_bytes (qword)
// [rsp + 32]  = frames_buf (qword)
// [rsp + 40]  = frames_alloc (qword)
// [rsp + 48]  = frame0_buf (qword)
// [rsp + 56]  = frame0_alloc (qword)
// [rsp + 64..111] = tmp ImageAsset (48 B)

    str x2, [x28]
    str w3, [x28, #8]
    str wzr, [x28, #12]
    str wzr, [x28, #16]
    str wzr, [x28, #20]
    str xzr, [x28, #24]
    str xzr, [x28, #32]
    str xzr, [x28, #40]
    str xzr, [x28, #48]
    str xzr, [x28, #56]

    cbz x0, webm_decode.fail
    cbz x2, webm_decode.fail
    cmp x1, #32
    b.lo webm_decode.fail

// Verify EBML magic 0x1A45DFA3
    ldr w8, [x0]
    rev w8, w8
    movz w13, #0xdfa3
    movk w13, #0x1a45, lsl #16
    cmp w8, w13
    b.ne webm_decode.fail

    mov x19, x0    // cur
    add x21, x0, x1    // end

// Iterative EBML element scanner:
// Descends into Segment (0x18538067), Cluster (0x1F43B675), BlockGroup (0xA0),
// decodes SimpleBlock (0xA3) & Block (0xA1), skips all other elements!
webm_decode.ebml_loop:
    cmp x19, x21
    b.hs webm_decode.finish
    ldr w14, [x28, #12]    // cmp dword [rsp + 12], WEBM_MAX_FRAMES
    cmp w14, #32
    b.hs webm_decode.finish

    mov x0, x19
    mov x1, x21
    call ebml_read_id
    cbz w2, webm_decode.finish
    mov x22, x8    // elem_id
    add x19, x19, x2

    mov x0, x19
    mov x1, x21
    call ebml_read_size
    cbz w2, webm_decode.finish
    mov x23, x8    // elem_size (-2 = unknown/indefinite)
    add x19, x19, x2

// Master container elements we descend into directly:
    movz x13, #0x8067    // Segment
    movk x13, #0x1853, lsl #16
    cmp x22, x13
    b.eq webm_decode.ebml_loop
    movz x13, #0xb675    // Cluster
    movk x13, #0x1f43, lsl #16
    cmp x22, x13
    b.eq webm_decode.ebml_loop
    cmp x22, #160    // BlockGroup
    b.eq webm_decode.ebml_loop

// Non-master: must have known finite size within [rbx, r12]
    cmp x23, #0
    b.lt webm_decode.finish
    add x24, x19, x23    // elem_end
    cmp x24, x21
    b.hi webm_decode.finish

    cmp x22, #163    // SimpleBlock
    b.eq webm_decode.handle_block
    cmp x22, #161    // Block (inside BlockGroup)
    b.eq webm_decode.handle_block

// Skip EBML header, Info, Tracks, Cues, Timecode, etc.
    mov x19, x24
    b webm_decode.ebml_loop

webm_decode.handle_block:
// Parse Matroska Block/SimpleBlock header:
// track_num (VINT), timecode (2B), flags (1B), then VP8 frame bytes
    mov x0, x19
    mov x1, x24
    call ebml_read_size    // track number VINT
    cbz w2, webm_decode.blk_skip
    add x4, x19, x2    // skip track_vint + 2B timecode + 1B flags
    add x4, x4, #3
    cmp x4, x24
    b.hs webm_decode.blk_skip
    mov x5, x24
    sub x5, x5, x4    // payload_len
    cmp x5, #16
    b.lo webm_decode.blk_skip

// Verify VP8 keyframe: (b0 & 1) == 0 and start code 0x9D 0x01 0x2A
    ldrb w14, [x4]
    tst w14, #0x1
    b.ne webm_decode.blk_skip
    ldrb w14, [x4, #3]
    cmp w14, #157
    b.ne webm_decode.blk_skip
    ldrb w14, [x4, #4]
    cmp w14, #1
    b.ne webm_decode.blk_skip
    ldrb w14, [x4, #5]
    cmp w14, #42
    b.ne webm_decode.blk_skip

// Decode VP8 keyframe
    ldr w14, [x28, #12]
    cbnz w14, webm_decode.decode_subsequent

// Frame 0: decode into tmp ImageAsset to establish width/height
    add x0, x28, #64
    mov w1, #48    // mov esi, IMG_SIZE
    call mem_zero
    mov x0, x4
    mov x1, x5
    add x2, x28, #64
    call vp8_decode_frame
    cbnz x8, webm_decode.blk_skip

    ldr w8, [x28, #80]    // mov eax, [rsp + 64 + IMG_WIDTH]
    ldr w3, [x28, #84]    // mov ecx, [rsp + 64 + IMG_HEIGHT]
    str w8, [x28, #16]
    str w3, [x28, #20]
    ldr x2, [x28, #64]    // mov rdx, [rsp + 64 + IMG_PIXELS]
    str x2, [x28, #48]    // frame0_buf
    ldr x2, [x28, #72]    // mov rdx, [rsp + 64 + IMG_ALLOC_SIZE]
    str x2, [x28, #56]    // frame0_alloc

    mul x8, x3, x8
    lsl x8, x8, #2
    str x8, [x28, #24]    // frame_bytes

// Allocate multi-frame ring buffer (WEBM_MAX_FRAMES * frame_bytes)
    lsl x8, x8, #5    // imul rax, WEBM_MAX_FRAMES
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #40]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, webm_decode.f0_only
    str x8, [x28, #32]
// Copy frame 0 into slot 0 of multi-frame buffer
    mov x0, x8
    ldr x1, [x28, #48]
    ldr x2, [x28, #24]
    call mem_copy
webm_decode.f0_only:
    mov w14, #1
    str w14, [x28, #12]
    b webm_decode.blk_skip

webm_decode.decode_subsequent:
    ldr x14, [x28, #32]
    cbz x14, webm_decode.blk_skip
// Target slice inside frames_buf
    ldr w8, [x28, #12]
    ldr x14, [x28, #24]
    mul x8, x14, x8
    ldr x15, [x28, #32]
    add x8, x8, x15
    str x8, [x28, #64]    // mov [rsp + 64 + IMG_PIXELS], rax
    ldr w8, [x28, #16]
    str w8, [x28, #80]    // mov [rsp + 64 + IMG_WIDTH], eax
    ldr w8, [x28, #20]
    str w8, [x28, #84]    // mov [rsp + 64 + IMG_HEIGHT], eax
    mov w14, #2    // mov dword [rsp + 64 + IMG_VALID], 2  ; reuse pre-allocated buffer!
    str w14, [x28, #100]

    mov x0, x4
    mov x1, x5
    add x2, x28, #64
    call vp8_decode_frame
    cbnz x8, webm_decode.blk_skip
    ldr w14, [x28, #12]
    add w14, w14, #1
    str w14, [x28, #12]

webm_decode.blk_skip:
    mov x19, x24
    b webm_decode.ebml_loop

webm_decode.finish:
    ldr w14, [x28, #12]
    cbz w14, webm_decode.fail

// Populate caller's img_asset_ptr with frame 0
    ldr x4, [x28]
    ldr x8, [x28, #48]
    str x8, [x4]    // mov [r8 + IMG_PIXELS], rax
    ldr x8, [x28, #56]
    str x8, [x4, #8]    // mov [r8 + IMG_ALLOC_SIZE], rax
    ldr w8, [x28, #16]
    str w8, [x4, #16]    // mov [r8 + IMG_WIDTH], eax
    ldr w8, [x28, #20]
    str w8, [x4, #20]    // mov [r8 + IMG_HEIGHT], eax
    mov w14, #1    // mov dword [r8 + IMG_VALID], 1
    str w14, [x4, #36]
    str xzr, [x28, #48]    // ownership transferred

// Register video playback slot if >= 2 frames and img_slot_idx >= 0
    ldr w14, [x28, #12]
    cmp w14, #2
    b.lt webm_decode.free_multi_ok
    ldr x14, [x28, #32]
    cbz x14, webm_decode.ok
    ldr w14, [x28, #8]
    cmp w14, #0
    b.lt webm_decode.free_multi_ok

    adrp x19, g_webm_videos
    add x19, x19, :lo12:g_webm_videos
    mov w3, #0
webm_decode.find_slot:
    cmp w3, #8    // cmp ecx, WEBM_MAX_VIDEOS
    b.hs webm_decode.free_multi_ok
    // cmp dword [rbx + WVID_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, webm_decode.got_slot
    add x19, x19, #64    // add rbx, WVID_SIZE
    add w3, w3, #1
    b webm_decode.find_slot

webm_decode.got_slot:
    mov w14, #1    // mov dword [rbx + WVID_ACTIVE], 1
    str w14, [x19]
    ldr w8, [x28, #8]
    str w8, [x19, #4]    // mov [rbx + WVID_IMG_SLOT], eax
    ldr w8, [x28, #16]
    str w8, [x19, #8]    // mov [rbx + WVID_WIDTH], eax
    ldr w8, [x28, #20]
    str w8, [x19, #12]    // mov [rbx + WVID_HEIGHT], eax
    ldr w8, [x28, #12]
    str w8, [x19, #16]    // mov [rbx + WVID_FRAME_CNT], eax
    str wzr, [x19, #20]    // mov dword [rbx + WVID_CUR_FRAME], 0
    str xzr, [x19, #24]    // mov qword [rbx + WVID_LAST_MS], 0
    ldr x8, [x28, #32]
    str x8, [x19, #32]    // mov [rbx + WVID_FRAMES_PTR], rax
    ldr x8, [x28, #40]
    str x8, [x19, #40]    // mov [rbx + WVID_ALLOC_SIZE], rax
    ldr x8, [x28, #24]
    str x8, [x19, #48]    // mov [rbx + WVID_FRAME_BYTES], rax
    mov w14, #80    // mov dword [rbx + WVID_DELAY_MS], WEBM_DEFAULT_DELAY_MS
    str w14, [x19, #56]
    str xzr, [x28, #32]    // ownership transferred
    b webm_decode.ok

webm_decode.free_multi_ok:
    ldr x0, [x28, #32]
    ldr x1, [x28, #40]
    cbz x0, webm_decode.ok
    call mem_free_pages
webm_decode.ok:
    mov w8, #0
    b webm_decode.epilogue

webm_decode.fail:
    ldr x0, [x28, #32]
    ldr x1, [x28, #40]
    cbz x0, webm_decode.f_f0
    call mem_free_pages
webm_decode.f_f0:
    ldr x0, [x28, #48]
    ldr x1, [x28, #56]
    cbz x0, webm_decode.ret_err
    call mem_free_pages
webm_decode.ret_err:
    mov x8, #-1

webm_decode.epilogue:
    add x28, x28, #136
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
