// Translated from src/render/h264.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/h264.asm - Pure x86-64 H.264/AVC Baseline + Main Profile (profile_idc=66/77) Decoder
// Complete ITU-T H.264 Baseline & Main Profile decoder: avcC & Annex-B NAL parser,
// RBSP unescaping, Exp-Golomb (ue/se/te), SPS/PPS/Slice header, multi-frame POC DPB,
// CAVLC & CABAC entropy decoders, 4x4/16x16/chroma8x8 intra prediction, inter P-frame
// and bidirectional B-frame (B_Skip, B_Direct, L0/L1/Bi 16x16/16x8/8x16/8x8/sub-8x8)
// motion compensation with explicit & implicit weighted prediction, integer 4x4 IDCT
// + 4x4/2x2 Hadamard DC, in-loop deblocking filter, and SSE2 YUV420p->BGRA.
// Zero C, zero libc, zero external libraries.

// ============================================================================
// Constants & Context Layout (8192 bytes)
// ============================================================================

// Bitstream & container state (0..31)

// SPS state (32..95)

// PPS state (96..127)

// Slice state (128..191)

// Dynamic allocations (192..319)

// DPB slot array: 16 slots * 32 bytes = 512 bytes (320..831)

// RefPicList0: 16 dwords (832..895)

// Scratch arrays inside ctx (896..3359)

// Main Profile (CABAC + B-Slice + Weighted Pred + POC) Extensions (3360..8191)

// Per-MB Info Struct (512 bytes exact, shift by 9)
// Main Profile extensions (128..511)

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_h264_ctx:
    .skip 8

.section .rodata, "a", %progbits
.balign 16
.balign 16
// SSE2 YUV420 -> BGRA BT.601 studio swing constants
h264_yuv_c16:
    .rept 8
    .hword 16
    .endr
h264_yuv_c32:
    .rept 8
    .hword 32
    .endr
h264_yuv_c128:
    .rept 8
    .hword 128
    .endr
h264_yuv_c75:
    .rept 8
    .hword 75
    .endr
h264_yuv_c102:
    .rept 8
    .hword 102
    .endr
h264_yuv_cm25:
    .rept 8
    .hword -25
    .endr
h264_yuv_cm52:
    .rept 8
    .hword -52
    .endr
h264_yuv_c129:
    .rept 8
    .hword 129
    .endr
h264_alpha_ff:
    .rept 4
    .word 0xff000000
    .endr

// 4x4 zigzag scan order
h264_zigzag4:
    .byte 0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15

// Double-Z 4x4 block coordinates inside MB: bx[16], by[16], raster[16]
h264_blk_bx:
    .byte 0, 1, 0, 1, 2, 3, 2, 3, 0, 1, 0, 1, 2, 3, 2, 3
h264_blk_by:
    .byte 0, 0, 1, 1, 0, 0, 1, 1, 2, 2, 3, 3, 2, 2, 3, 3
h264_blk_ras:
    .byte 0, 1, 4, 5, 2, 3, 6, 7, 8, 9, 12, 13, 10, 11, 14, 15

// Position type for 4x4 dequantization LevelScale (0=even/even, 1=odd/odd, 2=mixed)
h264_deq_pos_type:
    .byte 0, 2, 0, 2, 2, 1, 2, 1, 0, 2, 0, 2, 2, 1, 2, 1

// LevelScale v[qp%6][pos_type] (Table 8-13, divided by 16)
h264_level_scale:
    .byte 10, 16, 13
    .byte 11, 18, 14
    .byte 13, 20, 16
    .byte 14, 23, 18
    .byte 16, 25, 20
    .byte 18, 29, 23

// Chroma QP mapping QPc[qPi] for qPi = 0..51 (Table 8-15)
h264_chroma_qp:
    .byte 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19
    .byte 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 29, 30, 31, 32, 32, 33, 34, 34, 35, 35
    .byte 36, 36, 37, 37, 37, 38, 38, 38, 39, 39, 39, 39

// Coded Block Pattern mapping (Table 9-4): low nibble=cbp_luma, high nibble=cbp_chroma
h264_cbp_intra:
    .byte 47, 31, 15, 0, 23, 27, 29, 30, 7, 11, 13, 14, 39, 43, 45, 46
    .byte 16, 3, 5, 10, 12, 19, 21, 26, 28, 35, 37, 42, 44, 1, 2, 4
    .byte 8, 17, 18, 20, 24, 6, 9, 22, 25, 32, 33, 34, 36, 40, 38, 41

h264_cbp_inter:
    .byte 0, 16, 1, 2, 4, 8, 32, 3, 5, 10, 12, 15, 47, 7, 11, 13
    .byte 14, 6, 9, 31, 35, 37, 42, 44, 33, 34, 36, 40, 39, 43, 45, 46
    .byte 17, 18, 20, 24, 19, 21, 26, 28, 23, 27, 29, 30, 22, 25, 38, 41

// Deblocking tables (Table 8-16 & 8-17): alpha[52], beta[52], tc0[52][3]
h264_alpha_tbl:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 4, 4, 5, 6, 7, 8, 9, 10, 12, 13, 15, 17, 20, 22, 25, 28
    .byte 32, 36, 40, 45, 50, 56, 63, 71, 80, 90, 101, 113, 127, 144, 162, 182
    .byte 203, 226, 255, 255

h264_beta_tbl:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 6, 6, 7, 7, 8, 8
    .byte 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 14, 14, 15, 15, 16, 16
    .byte 17, 17, 18, 18

h264_tc0_tbl:
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    .byte 0, 0, 0, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1, 1, 1, 1
    .byte 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 2, 1, 1, 2, 1, 1, 2, 1, 2, 3
    .byte 1, 2, 3, 2, 2, 3, 2, 2, 4, 2, 3, 4, 2, 3, 4, 3, 3, 5, 3, 4, 6, 3, 4, 6
    .byte 4, 5, 7, 4, 5, 8, 4, 6, 9, 5, 7, 10, 6, 8, 11, 6, 8, 13, 7, 10, 14, 8, 11, 16
    .byte 9, 12, 18, 10, 13, 20, 11, 15, 23, 13, 17, 25

// ============================================================================
// CAVLC VLC Tables (ITU-T H.264 Tables 9-5, 9-7, 9-8, 9-9, 9-10)
// Entry format (4 bytes): dw code, db len, db packed_val
// For coeff_token: packed_val = (tc << 2) | t1
// ============================================================================

.balign 4
// Table 9-5: coeff_token (0 <= nC < 2), 62 entries
cavlc_ct0:
    .hword 1
    .byte 1, 0
    .hword 1
    .byte 2, 5
    .hword 1
    .byte 3, 10
    .hword 3
    .byte 5, 15
    .hword 5
    .byte 6, 4
    .hword 4
    .byte 6, 9
    .hword 3
    .byte 6, 19
    .hword 5
    .byte 7, 14
    .hword 4
    .byte 7, 23
    .hword 7
    .byte 8, 8
    .hword 6
    .byte 8, 13
    .hword 5
    .byte 8, 18
    .hword 4
    .byte 8, 27
    .hword 7
    .byte 9, 12
    .hword 6
    .byte 9, 17
    .hword 5
    .byte 9, 22
    .hword 4
    .byte 9, 31
    .hword 7
    .byte 10, 16
    .hword 6
    .byte 10, 21
    .hword 5
    .byte 10, 26
    .hword 4
    .byte 10, 35
    .hword 7
    .byte 11, 20
    .hword 6
    .byte 11, 25
    .hword 5
    .byte 11, 30
    .hword 4
    .byte 11, 39
    .hword 15
    .byte 13, 24
    .hword 11
    .byte 13, 28
    .hword 14
    .byte 13, 29
    .hword 8
    .byte 13, 32
    .hword 10
    .byte 13, 33
    .hword 13
    .byte 13, 34
    .hword 9
    .byte 13, 38
    .hword 12
    .byte 13, 43
    .hword 15
    .byte 14, 36
    .hword 14
    .byte 14, 37
    .hword 11
    .byte 14, 40
    .hword 10
    .byte 14, 41
    .hword 13
    .byte 14, 42
    .hword 9
    .byte 14, 46
    .hword 12
    .byte 14, 47
    .hword 8
    .byte 14, 51
    .hword 15
    .byte 15, 44
    .hword 14
    .byte 15, 45
    .hword 11
    .byte 15, 48
    .hword 10
    .byte 15, 49
    .hword 13
    .byte 15, 50
    .hword 1
    .byte 15, 53
    .hword 9
    .byte 15, 54
    .hword 12
    .byte 15, 55
    .hword 8
    .byte 15, 59
    .hword 15
    .byte 16, 52
    .hword 11
    .byte 16, 56
    .hword 14
    .byte 16, 57
    .hword 13
    .byte 16, 58
    .hword 7
    .byte 16, 60
    .hword 10
    .byte 16, 61
    .hword 9
    .byte 16, 62
    .hword 12
    .byte 16, 63
    .hword 4
    .byte 16, 64
    .hword 6
    .byte 16, 65
    .hword 5
    .byte 16, 66
    .hword 8
    .byte 16, 67

// Table 9-5: coeff_token (2 <= nC < 4), 62 entries
cavlc_ct1:
    .hword 3
    .byte 2, 0
    .hword 2
    .byte 2, 5
    .hword 3
    .byte 3, 10
    .hword 5
    .byte 4, 15
    .hword 4
    .byte 4, 19
    .hword 7
    .byte 5, 9
    .hword 6
    .byte 5, 23
    .hword 11
    .byte 6, 4
    .hword 7
    .byte 6, 8
    .hword 10
    .byte 6, 13
    .hword 9
    .byte 6, 14
    .hword 6
    .byte 6, 17
    .hword 5
    .byte 6, 18
    .hword 8
    .byte 6, 27
    .hword 4
    .byte 6, 31
    .hword 7
    .byte 7, 12
    .hword 6
    .byte 7, 21
    .hword 5
    .byte 7, 22
    .hword 4
    .byte 7, 35
    .hword 7
    .byte 8, 16
    .hword 4
    .byte 8, 20
    .hword 6
    .byte 8, 25
    .hword 5
    .byte 8, 26
    .hword 7
    .byte 9, 24
    .hword 6
    .byte 9, 29
    .hword 5
    .byte 9, 30
    .hword 4
    .byte 9, 39
    .hword 15
    .byte 11, 28
    .hword 11
    .byte 11, 32
    .hword 14
    .byte 11, 33
    .hword 13
    .byte 11, 34
    .hword 10
    .byte 11, 37
    .hword 9
    .byte 11, 38
    .hword 12
    .byte 11, 43
    .hword 8
    .byte 11, 47
    .hword 15
    .byte 12, 36
    .hword 11
    .byte 12, 40
    .hword 14
    .byte 12, 41
    .hword 13
    .byte 12, 42
    .hword 8
    .byte 12, 44
    .hword 10
    .byte 12, 45
    .hword 9
    .byte 12, 46
    .hword 12
    .byte 12, 51
    .hword 15
    .byte 13, 48
    .hword 14
    .byte 13, 49
    .hword 13
    .byte 13, 50
    .hword 11
    .byte 13, 52
    .hword 10
    .byte 13, 53
    .hword 9
    .byte 13, 54
    .hword 12
    .byte 13, 55
    .hword 7
    .byte 13, 56
    .hword 6
    .byte 13, 58
    .hword 8
    .byte 13, 59
    .hword 1
    .byte 13, 63
    .hword 11
    .byte 14, 57
    .hword 9
    .byte 14, 60
    .hword 8
    .byte 14, 61
    .hword 10
    .byte 14, 62
    .hword 7
    .byte 14, 64
    .hword 6
    .byte 14, 65
    .hword 5
    .byte 14, 66
    .hword 4
    .byte 14, 67

// Table 9-5: coeff_token (4 <= nC < 8), 62 entries
cavlc_ct2:
    .hword 15
    .byte 4, 0
    .hword 14
    .byte 4, 5
    .hword 13
    .byte 4, 10
    .hword 12
    .byte 4, 15
    .hword 11
    .byte 4, 19
    .hword 10
    .byte 4, 23
    .hword 9
    .byte 4, 27
    .hword 8
    .byte 4, 31
    .hword 15
    .byte 5, 9
    .hword 12
    .byte 5, 13
    .hword 14
    .byte 5, 14
    .hword 10
    .byte 5, 17
    .hword 11
    .byte 5, 18
    .hword 8
    .byte 5, 21
    .hword 9
    .byte 5, 22
    .hword 13
    .byte 5, 35
    .hword 15
    .byte 6, 4
    .hword 11
    .byte 6, 8
    .hword 8
    .byte 6, 12
    .hword 14
    .byte 6, 25
    .hword 13
    .byte 6, 26
    .hword 10
    .byte 6, 29
    .hword 9
    .byte 6, 30
    .hword 12
    .byte 6, 39
    .hword 15
    .byte 7, 16
    .hword 11
    .byte 7, 20
    .hword 9
    .byte 7, 24
    .hword 8
    .byte 7, 28
    .hword 14
    .byte 7, 33
    .hword 13
    .byte 7, 34
    .hword 10
    .byte 7, 38
    .hword 12
    .byte 7, 43
    .hword 15
    .byte 8, 32
    .hword 11
    .byte 8, 36
    .hword 14
    .byte 8, 37
    .hword 10
    .byte 8, 41
    .hword 13
    .byte 8, 42
    .hword 9
    .byte 8, 46
    .hword 12
    .byte 8, 47
    .hword 8
    .byte 8, 51
    .hword 15
    .byte 9, 40
    .hword 11
    .byte 9, 44
    .hword 14
    .byte 9, 45
    .hword 8
    .byte 9, 48
    .hword 10
    .byte 9, 49
    .hword 13
    .byte 9, 50
    .hword 7
    .byte 9, 53
    .hword 9
    .byte 9, 54
    .hword 12
    .byte 9, 55
    .hword 13
    .byte 10, 52
    .hword 9
    .byte 10, 56
    .hword 12
    .byte 10, 57
    .hword 11
    .byte 10, 58
    .hword 10
    .byte 10, 59
    .hword 5
    .byte 10, 60
    .hword 8
    .byte 10, 61
    .hword 7
    .byte 10, 62
    .hword 6
    .byte 10, 63
    .hword 1
    .byte 10, 64
    .hword 4
    .byte 10, 65
    .hword 3
    .byte 10, 66
    .hword 2
    .byte 10, 67

// Table 9-5: coeff_token ChromaDC (nC == -1), 14 entries
cavlc_ct_dc:
    .hword 1
    .byte 1, 5
    .hword 1
    .byte 2, 0
    .hword 1
    .byte 3, 10
    .hword 7
    .byte 6, 4
    .hword 4
    .byte 6, 8
    .hword 6
    .byte 6, 9
    .hword 3
    .byte 6, 12
    .hword 5
    .byte 6, 15
    .hword 2
    .byte 6, 16
    .hword 3
    .byte 7, 13
    .hword 2
    .byte 7, 14
    .hword 0
    .byte 7, 19
    .hword 3
    .byte 8, 17
    .hword 2
    .byte 8, 18

// Table 9-7 & 9-8: total_zeros 4x4 (tzVlcIndex = 1..15)
// Index offsets (in entries) and entry counts for tz4[1..15]:
cavlc_tz4_off:
    .hword 0, 16, 31, 45, 58, 70, 81, 91, 100, 108, 115, 121, 126, 130, 133
cavlc_tz4_cnt:
    .byte 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2

.balign 4
cavlc_tz4_data:
    .hword 1
    .byte 1, 0
    .hword 3
    .byte 3, 1
    .hword 2
    .byte 3, 2
    .hword 3
    .byte 4, 3
    .hword 2
    .byte 4, 4
    .hword 3
    .byte 5, 5
    .hword 2
    .byte 5, 6
    .hword 3
    .byte 6, 7
    .hword 2
    .byte 6, 8
    .hword 3
    .byte 7, 9
    .hword 2
    .byte 7, 10
    .hword 3
    .byte 8, 11
    .hword 2
    .byte 8, 12
    .hword 3
    .byte 9, 13
    .hword 2
    .byte 9, 14
    .hword 1
    .byte 9, 15
    .hword 7
    .byte 3, 0
    .hword 6
    .byte 3, 1
    .hword 5
    .byte 3, 2
    .hword 4
    .byte 3, 3
    .hword 3
    .byte 3, 4
    .hword 5
    .byte 4, 5
    .hword 4
    .byte 4, 6
    .hword 3
    .byte 4, 7
    .hword 2
    .byte 4, 8
    .hword 3
    .byte 5, 9
    .hword 2
    .byte 5, 10
    .hword 3
    .byte 6, 11
    .hword 2
    .byte 6, 12
    .hword 1
    .byte 6, 13
    .hword 0
    .byte 6, 14
    .hword 5
    .byte 4, 0
    .hword 7
    .byte 3, 1
    .hword 6
    .byte 3, 2
    .hword 5
    .byte 3, 3
    .hword 4
    .byte 4, 4
    .hword 3
    .byte 4, 5
    .hword 4
    .byte 3, 6
    .hword 3
    .byte 3, 7
    .hword 2
    .byte 4, 8
    .hword 3
    .byte 5, 9
    .hword 2
    .byte 5, 10
    .hword 1
    .byte 6, 11
    .hword 1
    .byte 5, 12
    .hword 0
    .byte 6, 13
    .hword 3
    .byte 5, 0
    .hword 7
    .byte 3, 1
    .hword 5
    .byte 4, 2
    .hword 4
    .byte 4, 3
    .hword 6
    .byte 3, 4
    .hword 5
    .byte 3, 5
    .hword 4
    .byte 3, 6
    .hword 3
    .byte 4, 7
    .hword 3
    .byte 3, 8
    .hword 2
    .byte 4, 9
    .hword 2
    .byte 5, 10
    .hword 1
    .byte 5, 11
    .hword 0
    .byte 5, 12
    .hword 5
    .byte 4, 0
    .hword 4
    .byte 4, 1
    .hword 3
    .byte 4, 2
    .hword 7
    .byte 3, 3
    .hword 6
    .byte 3, 4
    .hword 5
    .byte 3, 5
    .hword 4
    .byte 3, 6
    .hword 3
    .byte 3, 7
    .hword 2
    .byte 4, 8
    .hword 1
    .byte 5, 9
    .hword 1
    .byte 4, 10
    .hword 0
    .byte 5, 11
    .hword 1
    .byte 6, 0
    .hword 1
    .byte 5, 1
    .hword 7
    .byte 3, 2
    .hword 6
    .byte 3, 3
    .hword 5
    .byte 3, 4
    .hword 4
    .byte 3, 5
    .hword 3
    .byte 3, 6
    .hword 2
    .byte 3, 7
    .hword 1
    .byte 4, 8
    .hword 1
    .byte 3, 9
    .hword 0
    .byte 6, 10
    .hword 1
    .byte 6, 0
    .hword 1
    .byte 5, 1
    .hword 5
    .byte 3, 2
    .hword 4
    .byte 3, 3
    .hword 3
    .byte 3, 4
    .hword 3
    .byte 2, 5
    .hword 2
    .byte 3, 6
    .hword 1
    .byte 4, 7
    .hword 1
    .byte 3, 8
    .hword 0
    .byte 6, 9
    .hword 1
    .byte 6, 0
    .hword 1
    .byte 4, 1
    .hword 1
    .byte 5, 2
    .hword 3
    .byte 3, 3
    .hword 3
    .byte 2, 4
    .hword 2
    .byte 2, 5
    .hword 2
    .byte 3, 6
    .hword 1
    .byte 3, 7
    .hword 0
    .byte 6, 8
    .hword 1
    .byte 6, 0
    .hword 0
    .byte 6, 1
    .hword 1
    .byte 4, 2
    .hword 3
    .byte 2, 3
    .hword 2
    .byte 2, 4
    .hword 1
    .byte 3, 5
    .hword 1
    .byte 2, 6
    .hword 1
    .byte 5, 7
    .hword 1
    .byte 5, 0
    .hword 0
    .byte 5, 1
    .hword 1
    .byte 3, 2
    .hword 3
    .byte 2, 3
    .hword 2
    .byte 2, 4
    .hword 1
    .byte 2, 5
    .hword 1
    .byte 4, 6
    .hword 0
    .byte 4, 0
    .hword 1
    .byte 4, 1
    .hword 1
    .byte 3, 2
    .hword 2
    .byte 3, 3
    .hword 1
    .byte 1, 4
    .hword 3
    .byte 3, 5
    .hword 0
    .byte 4, 0
    .hword 1
    .byte 4, 1
    .hword 1
    .byte 2, 2
    .hword 1
    .byte 1, 3
    .hword 1
    .byte 3, 4
    .hword 0
    .byte 3, 0
    .hword 1
    .byte 3, 1
    .hword 1
    .byte 1, 2
    .hword 1
    .byte 2, 3
    .hword 0
    .byte 2, 0
    .hword 1
    .byte 2, 1
    .hword 1
    .byte 1, 2
    .hword 0
    .byte 1, 0
    .hword 1
    .byte 1, 1
// tc=1 (16)
// tc=2 (15)
// tc=3 (14)
// tc=4 (13)
// tc=5 (12)
// tc=6 (11)
// tc=7 (10)
// tc=8 (9)
// tc=9 (8)
// tc=10 (7)
// tc=11 (6)
// tc=12 (5)
// tc=13 (4)
// tc=14 (3)
// tc=15 (2)

// Table 9-9: total_zeros ChromaDC (tc = 1..3)
cavlc_tzdc_off:
    .byte 0, 4, 7
cavlc_tzdc_cnt:
    .byte 4, 3, 2
.balign 4
cavlc_tzdc_data:
    .hword 1
    .byte 1, 0
    .hword 1
    .byte 2, 1
    .hword 1
    .byte 3, 2
    .hword 0
    .byte 3, 3
    .hword 1
    .byte 1, 0
    .hword 1
    .byte 2, 1
    .hword 0
    .byte 2, 2
    .hword 1
    .byte 1, 0
    .hword 0
    .byte 1, 1

// Table 9-10: run_before (zerosLeft = 1..6, >=7)
cavlc_rb_off:
    .byte 0, 2, 5, 9, 14, 20, 27
cavlc_rb_cnt:
    .byte 2, 3, 4, 5, 6, 7, 15
.balign 4
cavlc_rb_data:
    .hword 1
    .byte 1, 0
    .hword 0
    .byte 1, 1
    .hword 1
    .byte 1, 0
    .hword 1
    .byte 2, 1
    .hword 0
    .byte 2, 2
    .hword 3
    .byte 2, 0
    .hword 2
    .byte 2, 1
    .hword 1
    .byte 2, 2
    .hword 0
    .byte 2, 3
    .hword 3
    .byte 2, 0
    .hword 2
    .byte 2, 1
    .hword 1
    .byte 2, 2
    .hword 1
    .byte 3, 3
    .hword 0
    .byte 3, 4
    .hword 3
    .byte 2, 0
    .hword 2
    .byte 2, 1
    .hword 3
    .byte 3, 2
    .hword 2
    .byte 3, 3
    .hword 1
    .byte 3, 4
    .hword 0
    .byte 3, 5
    .hword 3
    .byte 2, 0
    .hword 0
    .byte 3, 1
    .hword 1
    .byte 3, 2
    .hword 3
    .byte 3, 3
    .hword 2
    .byte 3, 4
    .hword 5
    .byte 3, 5
    .hword 4
    .byte 3, 6
    .hword 7
    .byte 3, 0
    .hword 6
    .byte 3, 1
    .hword 5
    .byte 3, 2
    .hword 4
    .byte 3, 3
    .hword 3
    .byte 3, 4
    .hword 2
    .byte 3, 5
    .hword 1
    .byte 3, 6
    .hword 1
    .byte 4, 7
    .hword 1
    .byte 5, 8
    .hword 1
    .byte 6, 9
    .hword 1
    .byte 7, 10
    .hword 1
    .byte 8, 11
    .hword 1
    .byte 9, 12
    .hword 1
    .byte 10, 13
    .hword 1
    .byte 11, 14
// zl=1 (2)
// zl=2 (3)
// zl=3 (4)
// zl=4 (5)
// zl=5 (6)
// zl=6 (7)
// zl>=7 (15)

// ============================================================================
// Main Profile CABAC & B-Slice Tables (2.6 KB total)
// ============================================================================
// B-MB inter type descriptor (types 0..22): byte 0 = shape (0=Direct,1=16x16,2=16x8,3=8x16,4=8x8),
// byte 1 = (dir1 << 2) | dir0  (1=L0, 2=L1, 3=Bi)
h264_b_mb_desc:
    .byte 0, 0    // 0:  B_Direct_16x16
    .byte 1, 1    // 1:  B_L0_16x16
    .byte 1, 2    // 2:  B_L1_16x16
    .byte 1, 3    // 3:  B_Bi_16x16
    .byte 2, 5    // 4:  B_L0_L0_16x8
    .byte 3, 5    // 5:  B_L0_L0_8x16
    .byte 2, 10    // 6:  B_L1_L1_16x8
    .byte 3, 10    // 7:  B_L1_L1_8x16
    .byte 2, 9    // 8:  B_L0_L1_16x8
    .byte 3, 9    // 9:  B_L0_L1_8x16
    .byte 2, 6    // 10: B_L1_L0_16x8
    .byte 3, 6    // 11: B_L1_L0_8x16
    .byte 2, 13    // 12: B_L0_Bi_16x8
    .byte 3, 13    // 13: B_L0_Bi_8x16
    .byte 2, 14    // 14: B_L1_Bi_16x8
    .byte 3, 14    // 15: B_L1_Bi_8x16
    .byte 2, 7    // 16: B_Bi_L0_16x8
    .byte 3, 7    // 17: B_Bi_L0_8x16
    .byte 2, 11    // 18: B_Bi_L1_16x8
    .byte 3, 11    // 19: B_Bi_L1_8x16
    .byte 2, 15    // 20: B_Bi_Bi_16x8
    .byte 3, 15    // 21: B_Bi_Bi_8x16
    .byte 4, 0    // 22: B_8x8

// B-sub-MB type descriptor (types 0..12): (shape << 2) | dir
// shape: 0=Direct8x8, 1=8x8, 2=8x4, 3=4x8, 4=4x4; dir: 1=L0, 2=L1, 3=Bi
h264_b_sub_desc:
    .byte 0    // 0:  B_Direct_8x8
    .byte 5    // 1:  B_L0_8x8
    .byte 6    // 2:  B_L1_8x8
    .byte 7    // 3:  B_Bi_8x8
    .byte 9    // 4:  B_L0_8x4
    .byte 13    // 5:  B_L0_4x8
    .byte 10    // 6:  B_L1_8x4
    .byte 14    // 7:  B_L1_4x8
    .byte 11    // 8:  B_Bi_8x4
    .byte 15    // 9:  B_Bi_4x8
    .byte 17    // 10: B_L0_4x4
    .byte 18    // 11: B_L1_4x4
    .byte 19    // 12: B_Bi_4x4

// CABAC residual category descriptor (5 categories x 8 bytes):
//   +0: max_num(b), +1: start_idx(b), +2: cbf_off(b), +3: max_gt1_ctx(b)
//   +4: sig_off(w), +6: last_off(w) -- abs_off stored separately below
cabac_cat_desc:
    .byte 16, 0, 85, 4
    .hword 105, 166
    .byte 15, 1, 89, 4
    .hword 120, 181
    .byte 16, 0, 93, 4
    .hword 134, 195
    .byte 4, 0, 97, 3
    .hword 149, 210
    .byte 15, 1, 101, 4
    .hword 152, 213
cabac_cat_abs_off:
    .hword 227, 237, 247, 257, 266

// ITU-T H.264 Table 9-40 rangeTabLPS[64][4] (256 B)
cabac_lps_range:
    .byte 128, 176, 208, 240, 128, 167, 197, 227, 128, 158, 187, 216, 123, 150, 178, 205
    .byte 116, 142, 169, 195, 111, 135, 160, 185, 105, 128, 152, 175, 100, 122, 144, 166
    .byte 95, 116, 137, 158, 90, 110, 130, 150, 85, 104, 123, 142, 81, 99, 117, 135
    .byte 77, 94, 111, 128, 73, 89, 105, 122, 69, 85, 100, 116, 66, 80, 95, 110
    .byte 62, 76, 90, 104, 59, 72, 86, 99, 56, 69, 81, 94, 53, 65, 77, 89
    .byte 51, 62, 73, 85, 48, 59, 69, 80, 46, 56, 66, 76, 43, 53, 63, 72
    .byte 41, 50, 59, 69, 39, 48, 56, 65, 37, 45, 54, 62, 35, 43, 51, 59
    .byte 33, 41, 48, 56, 32, 39, 46, 53, 30, 37, 43, 50, 29, 35, 41, 48
    .byte 27, 33, 39, 45, 26, 31, 37, 43, 24, 30, 35, 41, 23, 28, 33, 39
    .byte 22, 27, 32, 37, 21, 26, 30, 35, 20, 24, 29, 33, 19, 23, 27, 31
    .byte 18, 22, 26, 30, 17, 21, 25, 28, 16, 20, 23, 27, 15, 19, 22, 25
    .byte 14, 18, 21, 24, 14, 17, 20, 23, 13, 16, 19, 22, 12, 15, 18, 21
    .byte 12, 14, 17, 20, 11, 14, 16, 19, 11, 13, 15, 18, 10, 12, 15, 17
    .byte 10, 12, 14, 16, 9, 11, 13, 15, 9, 11, 12, 14, 8, 10, 12, 14
    .byte 8, 9, 11, 13, 7, 9, 11, 12, 7, 9, 10, 12, 7, 8, 10, 11
    .byte 6, 8, 9, 11, 6, 7, 9, 10, 6, 7, 8, 9, 2, 2, 2, 2
// ITU-T H.264 Table 9-41 transIdxLPS[64] (64 B)
cabac_trans_lps:
    .byte 0, 0, 1, 2, 2, 4, 4, 5, 6, 7, 8, 9, 9, 11, 11, 12
    .byte 13, 13, 15, 15, 16, 16, 18, 18, 19, 19, 21, 21, 22, 22, 23, 24
    .byte 24, 25, 26, 26, 27, 27, 28, 29, 29, 30, 30, 30, 31, 32, 32, 33
    .byte 33, 33, 34, 34, 35, 35, 35, 36, 36, 36, 37, 37, 37, 38, 38, 63
// ITU-T H.264 Main Profile CABAC context init tables [0..275] (2208 B)
cabac_init_I:
    .byte 20, -15, 2, 54, 3, 74, 20, -15, 2, 54, 3, 74, -28, 127, -23, 104
    .byte -6, 53, -1, 54, 7, 51
cabac_init_I_hi:
    .byte 0, 41, 0, 63, 0, 63, 0, 63
    .byte -9, 83, 4, 86, 0, 97, -7, 72, 13, 41, 3, 62, 0, 11, 1, 55
    .byte 0, 69, -17, 127, -13, 102, 0, 82, -7, 74, -21, 107, -27, 127, -31, 127
    .byte -24, 127, -18, 95, -27, 127, -21, 114, -30, 127, -17, 123, -12, 115, -16, 122
    .byte -11, 115, -12, 63, -2, 68, -15, 84, -13, 104, -3, 70, -8, 93, -10, 90
    .byte -30, 127, -1, 74, -6, 97, -7, 91, -20, 127, -4, 56, -5, 82, -7, 76
    .byte -22, 125, -7, 93, -11, 87, -3, 77, -5, 71, -4, 63, -4, 68, -12, 84
    .byte -7, 62, -7, 65, 8, 61, 5, 56, -2, 66, 1, 64, 0, 61, -2, 78
    .byte 1, 50, 7, 52, 10, 35, 0, 44, 11, 38, 1, 45, 0, 46, 5, 44
    .byte 31, 17, 1, 51, 7, 50, 28, 19, 16, 33, 14, 62, -13, 108, -15, 100
    .byte -13, 101, -13, 91, -12, 94, -10, 88, -16, 84, -10, 86, -7, 83, -13, 87
    .byte -19, 94, 1, 70, 0, 72, -5, 74, 18, 59, -8, 102, -15, 100, 0, 95
    .byte -4, 75, 2, 72, -11, 75, -3, 71, 15, 46, -13, 69, 0, 62, 0, 65
    .byte 21, 37, -15, 72, 9, 57, 16, 54, 0, 62, 12, 72, 24, 0, 15, 9
    .byte 8, 25, 13, 18, 15, 9, 13, 19, 10, 37, 12, 18, 6, 29, 20, 33
    .byte 15, 30, 4, 45, 1, 58, 0, 62, 7, 61, 12, 38, 11, 45, 15, 39
    .byte 11, 42, 13, 44, 16, 45, 12, 41, 10, 49, 30, 34, 18, 42, 10, 55
    .byte 17, 51, 17, 46, 0, 89, 26, -19, 22, -17, 26, -17, 30, -25, 28, -20
    .byte 33, -23, 37, -27, 33, -23, 40, -28, 38, -17, 33, -11, 40, -15, 41, -6
    .byte 38, 1, 41, 17, 30, -6, 27, 3, 26, 22, 37, -16, 35, -4, 38, -8
    .byte 38, -3, 37, 3, 38, 5, 42, 0, 35, 16, 39, 22, 14, 48, 27, 37
    .byte 21, 60, 12, 68, 2, 97, -3, 71, -6, 42, -5, 50, -3, 54, -2, 62
    .byte 0, 58, 1, 63, -2, 72, -1, 74, -9, 91, -5, 67, -5, 27, -3, 39
    .byte -2, 44, 0, 46, -16, 64, -8, 68, -10, 78, -6, 77, -10, 86, -12, 92
    .byte -15, 55, -10, 60, -6, 62, -4, 65, -12, 73, -8, 76, -7, 80, -9, 88
    .byte -17, 110, -11, 97, -20, 84, -11, 79, -6, 73, -4, 74, -13, 86, -13, 96
    .byte -11, 97, -19, 117, -8, 78, -5, 33, -4, 48, -2, 53, -3, 62, -13, 71
    .byte -10, 79, -12, 86, -13, 90, -14, 97
cabac_init_PB0:
    .byte 23, 33, 23, 2, 21, 0, 1, 9, 0, 49
    .byte -37, 118, 5, 57, -13, 78, -11, 65, 1, 62, 12, 49, -4, 73, 17, 50
    .byte 18, 64, 9, 43, 29, 0, 26, 67, 16, 90, 9, 104, -46, 127, -20, 104
    .byte 1, 67, -13, 78, -11, 65, 1, 62, -6, 86, -17, 95, -6, 61, 9, 45
    .byte -3, 69, -6, 81, -11, 96, 6, 55, 7, 67, -5, 86, 2, 88, 0, 58
    .byte -3, 76, -10, 94, 5, 54, 4, 69, -3, 81, 0, 88, -7, 67, -5, 74
    .byte -4, 74, -5, 80, -7, 72, 1, 58, 0, 41, 0, 63, 0, 63, 0, 63
    .byte -9, 83, 4, 86, 0, 97, -7, 72, 13, 41, 3, 62, 0, 45, -4, 78
    .byte -3, 96, -27, 126, -28, 98, -25, 101, -23, 67, -28, 82, -20, 94, -16, 83
    .byte -22, 110, -21, 91, -18, 102, -13, 93, -29, 127, -7, 92, -5, 89, -7, 96
    .byte -13, 108, -3, 46, -1, 65, -1, 57, -9, 93, -3, 74, -9, 92, -8, 87
    .byte -23, 126, 5, 54, 6, 60, 6, 59, 6, 69, -1, 48, 0, 68, -4, 69
    .byte -8, 88, -2, 85, -6, 78, -1, 75, -7, 77, 2, 54, 5, 50, -3, 68
    .byte 1, 50, 6, 42, -4, 81, 1, 63, -4, 70, 0, 67, 2, 57, -2, 76
    .byte 11, 35, 4, 64, 1, 61, 11, 35, 18, 25, 12, 24, 13, 29, 13, 36
    .byte -10, 93, -7, 73, -2, 73, 13, 46, 9, 49, -7, 100, 9, 53, 2, 53
    .byte 5, 53, -2, 61, 0, 56, 0, 56, -13, 63, -5, 60, -1, 62, 4, 57
    .byte -6, 69, 4, 57, 14, 39, 4, 51, 13, 68, 3, 64, 1, 61, 9, 63
    .byte 7, 50, 16, 39, 5, 44, 4, 52, 11, 48, -5, 60, -1, 59, 0, 59
    .byte 22, 33, 5, 44, 14, 43, -1, 78, 0, 60, 9, 69, 11, 28, 2, 40
    .byte 3, 44, 0, 49, 0, 46, 2, 44, 2, 51, 0, 47, 4, 39, 2, 62
    .byte 6, 46, 0, 54, 3, 54, 2, 58, 4, 63, 6, 51, 6, 57, 7, 53
    .byte 6, 52, 6, 55, 11, 45, 14, 36, 8, 53, -1, 82, 7, 55, -3, 78
    .byte 15, 46, 22, 31, -1, 84, 25, 7, 30, -7, 28, 3, 28, 4, 32, 0
    .byte 34, -1, 30, 6, 30, 6, 32, 9, 31, 19, 26, 27, 26, 30, 37, 20
    .byte 28, 34, 17, 70, 1, 67, 5, 59, 9, 67, 16, 30, 18, 32, 18, 35
    .byte 22, 29, 24, 31, 23, 38, 18, 43, 20, 41, 11, 63, 9, 59, 9, 64
    .byte -1, 94, -2, 89, -9, 108, -6, 76, -2, 44, 0, 45, 0, 52, -3, 64
    .byte -2, 59, -4, 70, -4, 75, -8, 82, -17, 102, -9, 77, 3, 24, 0, 42
    .byte 0, 48, 0, 55, -6, 59, -7, 71, -12, 83, -11, 87, -30, 119, 1, 58
    .byte -3, 29, -1, 36, 1, 38, 2, 43, -6, 55, 0, 58, 0, 64, -3, 74
    .byte -10, 90, 0, 70, -4, 29, 5, 31, 7, 42, 1, 59, -2, 58, -3, 72
    .byte -3, 81, -11, 97, 0, 58, 8, 5, 10, 14, 14, 18, 13, 27, 2, 40
    .byte 0, 58, -3, 70, -6, 79, -8, 85
cabac_init_PB1:
    .byte 22, 25, 34, 0, 16, 0, -2, 9, 4, 41
    .byte -29, 118, 2, 65, -6, 71, -13, 79, 5, 52, 9, 50, -3, 70, 10, 54
    .byte 26, 34, 19, 22, 40, 0, 57, 2, 41, 36, 26, 69, -45, 127, -15, 101
    .byte -4, 76, -6, 71, -13, 79, 5, 52, 6, 69, -13, 90, 0, 52, 8, 43
    .byte -2, 69, -5, 82, -10, 96, 2, 59, 2, 75, -3, 87, -3, 100, 1, 56
    .byte -3, 74, -6, 85, 0, 59, -3, 81, -7, 86, -5, 95, -1, 66, -1, 77
    .byte 1, 70, -2, 86, -5, 72, 0, 61, 0, 41, 0, 63, 0, 63, 0, 63
    .byte -9, 83, 4, 86, 0, 97, -7, 72, 13, 41, 3, 62, 13, 15, 7, 51
    .byte 2, 80, -39, 127, -18, 91, -17, 96, -26, 81, -35, 98, -24, 102, -23, 97
    .byte -27, 119, -24, 99, -21, 110, -18, 102, -36, 127, 0, 80, -5, 89, -7, 94
    .byte -4, 92, 0, 39, 0, 65, -15, 84, -35, 127, -2, 73, -12, 104, -9, 91
    .byte -31, 127, 3, 55, 7, 56, 7, 55, 8, 61, -3, 53, 0, 68, -7, 74
    .byte -9, 88, -13, 103, -13, 91, -9, 89, -14, 92, -8, 76, -12, 87, -23, 110
    .byte -24, 105, -10, 78, -20, 112, -17, 99, -78, 127, -70, 127, -50, 127, -46, 127
    .byte -4, 66, -5, 78, -4, 71, -8, 72, 2, 59, -1, 55, -7, 70, -6, 75
    .byte -8, 89, -34, 119, -3, 75, 32, 20, 30, 22, -44, 127, 0, 54, -5, 61
    .byte 0, 58, -1, 60, -3, 61, -8, 67, -25, 84, -14, 74, -5, 65, 5, 52
    .byte 2, 57, 0, 61, -9, 69, -11, 70, 18, 55, -4, 71, 0, 58, 7, 61
    .byte 9, 41, 18, 25, 9, 32, 5, 43, 9, 47, 0, 44, 0, 51, 2, 46
    .byte 19, 38, -4, 66, 15, 38, 12, 42, 9, 34, 0, 89, 4, 45, 10, 28
    .byte 10, 31, 33, -11, 52, -43, 18, 15, 28, 0, 35, -22, 38, -25, 34, 0
    .byte 39, -18, 32, -12, 102, -94, 0, 0, 56, -15, 33, -4, 29, 10, 37, -5
    .byte 51, -29, 39, -9, 52, -34, 69, -58, 67, -63, 44, -5, 32, 7, 55, -29
    .byte 32, 1, 0, 0, 27, 36, 33, -25, 34, -30, 36, -28, 38, -28, 38, -27
    .byte 34, -18, 35, -16, 34, -14, 32, -8, 37, -6, 35, 0, 30, 10, 28, 18
    .byte 26, 25, 29, 41, 0, 75, 2, 72, 8, 77, 14, 35, 18, 31, 17, 35
    .byte 21, 30, 17, 45, 20, 42, 18, 45, 27, 26, 16, 54, 7, 66, 16, 56
    .byte 11, 73, 10, 67, -10, 116, -23, 112, -15, 71, -7, 61, 0, 53, -5, 66
    .byte -11, 77, -9, 80, -9, 84, -10, 87, -34, 127, -21, 101, -3, 39, -5, 53
    .byte -7, 61, -11, 75, -15, 77, -17, 91, -25, 107, -25, 111, -28, 122, -11, 76
    .byte -10, 44, -10, 52, -10, 57, -9, 58, -16, 72, -7, 69, -4, 69, -5, 74
    .byte -9, 86, 2, 66, -9, 34, 1, 32, 11, 31, 5, 52, -2, 55, -2, 67
    .byte 0, 73, -8, 89, 3, 52, 7, 4, 10, 8, 17, 8, 16, 19, 3, 37
    .byte -1, 61, -5, 73, -1, 70, -4, 78
cabac_init_PB2:
    .byte 29, 16, 25, 0, 14, 0, -10, 51, -3, 62
    .byte -27, 99, 26, 16, -4, 85, -24, 102, 5, 57, 6, 57, -17, 73, 14, 57
    .byte 20, 40, 20, 10, 29, 0, 54, 0, 37, 42, 12, 97, -32, 127, -22, 117
    .byte -2, 74, -4, 85, -24, 102, 5, 57, -6, 93, -14, 88, -6, 44, 4, 55
    .byte -11, 89, -15, 103, -21, 116, 19, 57, 20, 58, 4, 84, 6, 96, 1, 63
    .byte -5, 85, -13, 106, 5, 63, 6, 75, -3, 90, -1, 101, 3, 55, -4, 79
    .byte -2, 75, -12, 97, -7, 50, 1, 60, 0, 41, 0, 63, 0, 63, 0, 63
    .byte -9, 83, 4, 86, 0, 97, -7, 72, 13, 41, 3, 62, 7, 34, -9, 88
    .byte -20, 127, -36, 127, -17, 91, -14, 95, -25, 84, -25, 86, -12, 89, -17, 91
    .byte -31, 127, -14, 76, -18, 103, -13, 90, -37, 127, 11, 80, 5, 76, 2, 84
    .byte 5, 78, -6, 55, 4, 61, -14, 83, -37, 127, -5, 79, -11, 104, -11, 91
    .byte -30, 127, 0, 65, -2, 79, 0, 72, -4, 92, -6, 56, 3, 68, -8, 71
    .byte -13, 98, -4, 86, -12, 88, -5, 82, -3, 72, -4, 67, -8, 72, -16, 89
    .byte -9, 69, -1, 59, 5, 66, 4, 57, -4, 71, -2, 71, 2, 58, -1, 74
    .byte -4, 44, -1, 69, 0, 62, -7, 51, -4, 47, -6, 42, -3, 41, -6, 53
    .byte 8, 76, -9, 78, -11, 83, 9, 52, 0, 67, -5, 90, 1, 67, -15, 72
    .byte -5, 75, -8, 80, -21, 83, -21, 64, -13, 31, -25, 64, -29, 94, 9, 75
    .byte 17, 63, -8, 74, -5, 35, -2, 27, 13, 91, 3, 65, -7, 69, 8, 77
    .byte -10, 66, 3, 62, -3, 68, -20, 81, 0, 30, 1, 7, -3, 23, -21, 74
    .byte 16, 66, -23, 124, 17, 37, 44, -18, 50, -34, -22, 127, 4, 39, 0, 42
    .byte 7, 34, 11, 29, 8, 31, 6, 37, 7, 42, 3, 40, 8, 33, 13, 43
    .byte 13, 36, 4, 47, 3, 55, 2, 58, 6, 60, 8, 44, 11, 44, 14, 42
    .byte 7, 48, 4, 56, 4, 52, 13, 37, 9, 49, 19, 58, 10, 48, 12, 45
    .byte 0, 69, 20, 33, 8, 63, 35, -18, 33, -25, 28, -3, 24, 10, 27, 0
    .byte 34, -14, 52, -44, 39, -24, 19, 17, 31, 25, 36, 29, 24, 33, 34, 15
    .byte 30, 20, 22, 73, 20, 34, 19, 31, 27, 44, 19, 16, 15, 36, 15, 36
    .byte 21, 28, 25, 21, 30, 20, 31, 12, 27, 16, 24, 42, 0, 93, 14, 56
    .byte 15, 57, 26, 38, -24, 127, -24, 115, -22, 82, -9, 62, 0, 53, 0, 59
    .byte -14, 85, -13, 89, -13, 94, -11, 92, -29, 127, -21, 100, -14, 57, -12, 67
    .byte -11, 71, -10, 77, -21, 85, -16, 88, -23, 104, -15, 98, -37, 127, -10, 82
    .byte -8, 48, -8, 61, -8, 66, -7, 70, -14, 75, -10, 79, -9, 83, -12, 92
    .byte -18, 108, -4, 79, -22, 69, -16, 75, -2, 58, 1, 58, -13, 78, -9, 83
    .byte -4, 81, -13, 99, -13, 81, -6, 38, -13, 62, -6, 58, -2, 59, -16, 73
    .byte -10, 76, -13, 86, -9, 83, -10, 87

.section .text, "ax", %progbits
.balign 16

.global h264_init_avcc
.global h264_decode_nal_stream
.global h264_decode_annexb
.global h264_reset
.global h264_get_dims
.global h264_get_last_poc

// ============================================================================
// Bitstream Reader & Exp-Golomb Helpers (all take rdi=ctx)
// ============================================================================

// Internal: bs_init(rdi=ctx, rsi=rbsp_ptr, edx=rbsp_len)
bs_init:
    str x1, [x0]    // mov [rdi + H_BS_BUF], rsi
    str wzr, [x0, #8]    // mov dword [rdi + H_BS_BITPOS], 0
    mov w8, w2
    lsl w8, w8, #3
    str w8, [x0, #12]    // mov [rdi + H_BS_BITLEN], eax
    str wzr, [x0, #20]    // mov dword [rdi + H_BS_EOF], 0
// Compute H_BS_DATALEN by locating the last '1' bit (rbsp_trailing_bits)
    mov w3, w2
bs_init.find_nz:
    cbz w3, bs_init.no_stop
    sub w3, w3, #1
    ldrb w4, [x1, x3]
    cbz w4, bs_init.find_nz
    rbit w5, w4    // lowest set bit (0..7)
    clz w5, w5
    lsl w3, w3, #3
    mov w8, #7
    sub w8, w8, w5
    add w3, w3, w8    // bit index of trailing stop '1'
    str w3, [x0, #16]    // mov [rdi + H_BS_DATALEN], ecx
    return
bs_init.no_stop:
    str wzr, [x0, #16]    // mov dword [rdi + H_BS_DATALEN], 0
    return

// Internal: bs_peek24(rdi=ctx) -> eax (top 24 bits left-aligned in bits 23..0, 0-padded)
bs_peek24:
    ldr w3, [x0, #8]    // mov ecx, [rdi + H_BS_BITPOS]
    ldr w2, [x0, #12]    // mov edx, [rdi + H_BS_BITLEN]
    cmp w3, w2
    b.hs bs_peek24.ret0
    ldr x4, [x0]    // mov r8, [rdi + H_BS_BUF]
    mov w8, w3
    lsr w8, w8, #3    // byte_idx
    and w3, w3, #0x7    // bit_off (0..7)
// Safe to read 4 bytes because RBSP buffer has 8 zero padding bytes!
    ldr w5, [x4, x8]
    rev w5, w5    // big-endian 32 bits
    lsl w5, w5, w3    // shift out already-consumed bits
    lsr w5, w5, #8    // top 24 bits in bits 23..0
    mov w8, w5
    return
bs_peek24.ret0:
    mov w8, #0
    return

// Internal: bs_read_bits(rdi=ctx, esi=n [0..32]) -> eax
bs_read_bits:
    cmp w1, #0
    b.le bs_read_bits.ret0
    cmp w1, #32
    b.hi bs_read_bits.ret0
    ldr w3, [x0, #8]    // mov ecx, [rdi + H_BS_BITPOS]
    add w4, w3, w1
    ldr w15, [x0, #12]    // cmp r8d, [rdi + H_BS_BITLEN]
    cmp w4, w15
    b.hi bs_read_bits.eof
    str w4, [x0, #8]    // mov [rdi + H_BS_BITPOS], r8d
    ldr x5, [x0]    // mov r9, [rdi + H_BS_BUF]
    mov w8, w3
    lsr w8, w8, #3    // byte_idx
    and w3, w3, #0x7    // bit_off
// Read 64-bit big-endian window (safe due to 8 zero pad bytes!)
    ldr x8, [x5, x8]
    rev x8, x8
    lsl x8, x8, x3
    mov w3, #64
    sub w3, w3, w1
    lsr x8, x8, x3
    return
bs_read_bits.eof:
    ldr w8, [x0, #12]    // mov eax, [rdi + H_BS_BITLEN]
    str w8, [x0, #8]    // mov [rdi + H_BS_BITPOS], eax
    mov w14, #1    // mov dword [rdi + H_BS_EOF], 1
    str w14, [x0, #20]
bs_read_bits.ret0:
    mov w8, #0
    return

// Internal: bs_skip_bits(rdi=ctx, esi=n)
bs_skip_bits:
    ldr w8, [x0, #8]    // mov eax, [rdi + H_BS_BITPOS]
    add w8, w8, w1
    ldr w15, [x0, #12]    // cmp eax, [rdi + H_BS_BITLEN]
    cmp w8, w15
    b.ls bs_skip_bits.ok
    ldr w8, [x0, #12]    // mov eax, [rdi + H_BS_BITLEN]
    mov w14, #1    // mov dword [rdi + H_BS_EOF], 1
    str w14, [x0, #20]
bs_skip_bits.ok:
    str w8, [x0, #8]    // mov [rdi + H_BS_BITPOS], eax
    return

// Internal: bs_read_ue(rdi=ctx) -> eax (unsigned Exp-Golomb, capped safely)
bs_read_ue:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, #0    // lz = 0
bs_read_ue.lz_loop:
    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbnz w14, bs_read_ue.ret0
    cmp w21, #31
    b.hs bs_read_ue.ret0
    mov x0, x19
    mov w1, #1
    call bs_read_bits
    cbnz w8, bs_read_ue.got1
    add w21, w21, #1
    b bs_read_ue.lz_loop
bs_read_ue.got1:
    cbz w21, bs_read_ue.ret0
    mov x0, x19
    mov w1, w21
    call bs_read_bits
    mov w2, #1
    mov w3, w21
    lsl w2, w2, w3
    sub w2, w2, #1
    add w8, w8, w2
    ldp x21, x19, [x28], #16
    return
bs_read_ue.ret0:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// Internal: bs_read_se(rdi=ctx) -> eax (signed Exp-Golomb)
bs_read_se:
    call bs_read_ue
    tst w8, #0x1
    b.eq bs_read_se.neg
    add w8, w8, #1
    lsr w8, w8, #1
    return
bs_read_se.neg:
    lsr w8, w8, #1
    neg w8, w8
    return

// Internal: bs_read_te(rdi=ctx, esi=max_val) -> eax
bs_read_te:
    cmp w1, #1
    b.hi bs_read_te.use_ue
    mov w1, #1
    call bs_read_bits
    eor w8, w8, #0x1
    return
bs_read_te.use_ue:
    b bs_read_ue

// Internal: bs_decode_vlc(rdi=ctx, rsi=tbl_ptr, edx=entry_cnt) -> eax (packed val, or -1)
bs_decode_vlc:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov w22, w2
    call bs_peek24
    mov w4, w8    // top 24 bits
    mov w5, #0
bs_decode_vlc.loop:
    cmp w5, w22
    b.hs bs_decode_vlc.not_found
    add x16, x21, x5, lsl #2    // len (1..16)
    ldrb w3, [x16, #2]
    mov w8, #24
    sub w8, w8, w3
    mov w9, w4
    mov w12, w3
    mov w3, w8
    mov w8, w12
    lsr w9, w9, w3
    add x16, x21, x5, lsl #2    // code
    ldrh w2, [x16]
    cmp w9, w2
    b.eq bs_decode_vlc.matched
    add w5, w5, #1
    b bs_decode_vlc.loop
bs_decode_vlc.matched:
    add x16, x21, x5, lsl #2    // len
    ldrb w1, [x16, #2]
    add x16, x21, x5, lsl #2    // packed val
    ldrb w9, [x16, #3]
    mov x0, x19
    call bs_skip_bits
    mov w8, w9
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
bs_decode_vlc.not_found:
    mov w14, #1    // mov dword [rbx + H_BS_EOF], 1
    str w14, [x19, #20]
    mov w8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Context & Buffer Management
// ============================================================================

// Internal: h264_ensure_ctx() -> rax = ctx (or 0 on OOM)
h264_ensure_ctx:
    adrp x16, g_h264_ctx
    ldr x8, [x16, :lo12:g_h264_ctx]
    cbnz x8, h264_ensure_ctx.ret
    mov w0, #8192    // mov rdi, H264_CTX_SIZE
    call mem_alloc_pages
    cbz x8, h264_ensure_ctx.ret
    adrp x16, g_h264_ctx
    str x8, [x16, :lo12:g_h264_ctx]
    mov w14, #4    // mov dword [rax + H_NAL_LEN_SIZE], 4
    str w14, [x8, #24]
h264_ensure_ctx.ret:
    return

// Internal: h264_free_frame_buffers(rdi=ctx)
h264_free_frame_buffers:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
// Free current frame
    ldr x0, [x19, #224]    // mov rdi, [rbx + H_CUR_Y]
    ldr x1, [x19, #248]    // mov rsi, [rbx + H_FRAME_ALLOC]
    cbz x0, h264_free_frame_buffers.dpb_loop_init
    call mem_free_pages
    str xzr, [x19, #224]    // mov qword [rbx + H_CUR_Y], 0
    str xzr, [x19, #232]    // mov qword [rbx + H_CUR_U], 0
    str xzr, [x19, #240]    // mov qword [rbx + H_CUR_V], 0
h264_free_frame_buffers.dpb_loop_init:
    mov w21, #0
h264_free_frame_buffers.dpb_loop:
    cmp w21, #16    // cmp r12d, H264_MAX_REFS
    b.hs h264_free_frame_buffers.free_mbinfo
    lsl x8, x21, #5    // imul rax, r12, DPB_SLOT_SIZE
    add x16, x19, x8    // mov rdi, [rbx + H_DPB_SLOTS + rax + DPB_BASE]
    ldr x0, [x16, #320]
    ldr x1, [x19, #248]    // mov rsi, [rbx + H_FRAME_ALLOC]
    cbz x0, h264_free_frame_buffers.dpb_next
    call mem_free_pages
    lsl x8, x21, #5    // imul rax, r12, DPB_SLOT_SIZE
    add x16, x19, x8    // mov qword [rbx + H_DPB_SLOTS + rax + DPB_BASE], 0
    str xzr, [x16, #320]
    add x16, x19, x8    // mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    str wzr, [x16, #328]
h264_free_frame_buffers.dpb_next:
    add w21, w21, #1
    b h264_free_frame_buffers.dpb_loop
h264_free_frame_buffers.free_mbinfo:
    ldr x0, [x19, #208]    // mov rdi, [rbx + H_MBINFO_PTR]
    ldr x1, [x19, #216]    // mov rsi, [rbx + H_MBINFO_ALLOC]
    cbz x0, h264_free_frame_buffers.free_col
    call mem_free_pages
    str xzr, [x19, #208]    // mov qword [rbx + H_MBINFO_PTR], 0
    str xzr, [x19, #216]    // mov qword [rbx + H_MBINFO_ALLOC], 0
h264_free_frame_buffers.free_col:
    ldr x0, [x19, #3448]    // mov rdi, [rbx + H_COL_ZERO_PTR]
    ldr x1, [x19, #3456]    // mov rsi, [rbx + H_COL_ZERO_ALLOC]
    cbz x0, h264_free_frame_buffers.done
    call mem_free_pages
    str xzr, [x19, #3448]    // mov qword [rbx + H_COL_ZERO_PTR], 0
    str xzr, [x19, #3456]    // mov qword [rbx + H_COL_ZERO_ALLOC], 0
h264_free_frame_buffers.done:
    str wzr, [x19, #256]    // mov dword [rbx + H_ALLOC_MB_W], 0
    str wzr, [x19, #260]    // mov dword [rbx + H_ALLOC_MB_H], 0
    str wzr, [x19, #264]    // mov dword [rbx + H_DPB_COUNT], 0
    ldp x21, x19, [x28], #16
    return

// Internal: h264_ensure_buffers(rdi=ctx) -> rax (0 ok, -1 err)
h264_ensure_buffers:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    ldr w15, [x19, #256]    // cmp eax, [rbx + H_ALLOC_MB_W]
    cmp w8, w15
    b.ne h264_ensure_buffers.realloc
    ldr w8, [x19, #60]    // mov eax, [rbx + H_MB_H]
    ldr w15, [x19, #260]    // cmp eax, [rbx + H_ALLOC_MB_H]
    cmp w8, w15
    b.ne h264_ensure_buffers.realloc
    // cmp qword [rbx + H_CUR_Y], 0
    ldr x14, [x19, #224]
    cbz x14, h264_ensure_buffers.realloc
    mov w8, #0
    b h264_ensure_buffers.done

h264_ensure_buffers.realloc:
    mov x0, x19
    call h264_free_frame_buffers

// Compute plane sizes: Y = mb_w*16 * mb_h*16, U = Y/4, V = Y/4
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    ldr w14, [x19, #60]    // imul eax, [rbx + H_MB_H]
    mul w8, w14, w8
    str w8, [x19, #64]    // mov [rbx + H_MB_COUNT], eax
    mov w21, w8
    lsl x21, x21, #8    // Y bytes = mb_count * 256
    str x21, [x19, #280]    // mov [rbx + H_U_OFF], r12
    mov x8, x21
    lsr x8, x8, #2    // U bytes = mb_count * 64
    add x22, x21, x8    // V offset
    str x22, [x19, #288]    // mov [rbx + H_V_OFF], r13
    add x22, x22, x8    // total YUV bytes
    add x22, x22, #4095
    and x22, x22, #0xfffffffffffff000
    str x22, [x19, #248]    // mov [rbx + H_FRAME_ALLOC], r13

// Allocate MbInfo array (mb_count * MBI_SIZE)
    ldr w8, [x19, #64]    // mov eax, [rbx + H_MB_COUNT]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #216]    // mov [rbx + H_MBINFO_ALLOC], rax
    mov x0, x8
    call mem_alloc_pages
    cbz x8, h264_ensure_buffers.oom
    str x8, [x19, #208]    // mov [rbx + H_MBINFO_PTR], rax

// Allocate colocated zero-MV mask buffer (16 * mb_count * 2 bytes)
    ldr w8, [x19, #64]    // mov eax, [rbx + H_MB_COUNT]
    lsl x8, x8, #5    // * 32 (= 16 slots * 2 bytes)
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #3456]    // mov [rbx + H_COL_ZERO_ALLOC], rax
    mov x0, x8
    call mem_alloc_pages
    cbz x8, h264_ensure_buffers.oom
    str x8, [x19, #3448]    // mov [rbx + H_COL_ZERO_PTR], rax

// Allocate current frame buffer
    mov x0, x22
    call mem_alloc_pages
    cbz x8, h264_ensure_buffers.oom
    str x8, [x19, #224]    // mov [rbx + H_CUR_Y], rax
    ldr x3, [x19, #280]    // mov rcx, [rbx + H_U_OFF]
    add x3, x3, x8
    str x3, [x19, #232]    // mov [rbx + H_CUR_U], rcx
    ldr x3, [x19, #288]    // mov rcx, [rbx + H_V_OFF]
    add x3, x3, x8
    str x3, [x19, #240]    // mov [rbx + H_CUR_V], rcx

// Allocate DPB reference slots: max(1, min(16, max_num_ref_frames + 1))
    ldr w21, [x19, #52]    // mov r12d, [rbx + H_MAX_REF_FRAMES]
    add w21, w21, #1
    cmp w21, #1
    b.ge h264_ensure_buffers.c_lo
    mov w21, #1
h264_ensure_buffers.c_lo:
    cmp w21, #16    // cmp r12d, H264_MAX_REFS
    b.le h264_ensure_buffers.c_hi
    mov w21, #16    // mov r12d, H264_MAX_REFS
h264_ensure_buffers.c_hi:
    str w21, [x19, #264]    // mov [rbx + H_DPB_COUNT], r12d
    mov w22, #0
h264_ensure_buffers.alloc_dpb:
    cmp w22, w21
    b.hs h264_ensure_buffers.alloc_ok
    ldr x0, [x19, #248]    // mov rdi, [rbx + H_FRAME_ALLOC]
    call mem_alloc_pages
    cbz x8, h264_ensure_buffers.oom
    lsl x3, x22, #5    // imul rcx, r13, DPB_SLOT_SIZE
    add x16, x19, x3    // mov [rbx + H_DPB_SLOTS + rcx + DPB_BASE], rax
    str x8, [x16, #320]
    add x16, x19, x3    // mov dword [rbx + H_DPB_SLOTS + rcx + DPB_USED], 0
    str wzr, [x16, #328]
    add w22, w22, #1
    b h264_ensure_buffers.alloc_dpb

h264_ensure_buffers.alloc_ok:
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    str w8, [x19, #256]    // mov [rbx + H_ALLOC_MB_W], eax
    ldr w8, [x19, #60]    // mov eax, [rbx + H_MB_H]
    str w8, [x19, #260]    // mov [rbx + H_ALLOC_MB_H], eax
    mov w8, #0
    b h264_ensure_buffers.done

h264_ensure_buffers.oom:
    mov x0, x19
    call h264_free_frame_buffers
    mov x8, #-1
h264_ensure_buffers.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_rbsp_unescape(rdi=ctx, rsi=src, edx=src_len) -> eax (rbsp_len or -1)
// Unescapes 00 00 03 -> 00 00 into ctx->H_RBSP_PTR (growing buffer as needed) + 8 zero pad bytes.
h264_rbsp_unescape:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov w22, w2
    cmp w22, #0
    b.le h264_rbsp_unescape.err
// Ensure RBSP buffer capacity >= src_len + 16
    add x8, x22, #16
    ldr x15, [x19, #200]    // cmp rax, [rbx + H_RBSP_CAP]
    cmp x8, x15
    b.ls h264_rbsp_unescape.buf_ok
// Free old buffer
    ldr x0, [x19, #192]    // mov rdi, [rbx + H_RBSP_PTR]
    ldr x1, [x19, #200]    // mov rsi, [rbx + H_RBSP_CAP]
    cbz x0, h264_rbsp_unescape.alloc_new
    call mem_free_pages
h264_rbsp_unescape.alloc_new:
    add x8, x22, #4096
    add x8, x8, #16
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #200]    // mov [rbx + H_RBSP_CAP], rax
    mov x0, x8
    call mem_alloc_pages
    cbz x8, h264_rbsp_unescape.oom
    str x8, [x19, #192]    // mov [rbx + H_RBSP_PTR], rax
h264_rbsp_unescape.buf_ok:
    ldr x0, [x19, #192]    // mov rdi, [rbx + H_RBSP_PTR]
    mov w3, #0    // in_i
    mov w2, #0    // out_len
    mov w4, #0    // zero_cnt
h264_rbsp_unescape.loop:
    cmp w3, w22
    b.hs h264_rbsp_unescape.pad
    ldrb w8, [x21, x3]
    add w3, w3, #1
    cmp w4, #2
    b.lo h264_rbsp_unescape.emit
    and w14, w8, #0xff
    cmp w14, #3
    b.ne h264_rbsp_unescape.emit
    mov w4, #0    // drop emulation prevention byte 0x03
    b h264_rbsp_unescape.loop
h264_rbsp_unescape.emit:
    strb w8, [x0, x2]
    add w2, w2, #1
    and w14, w8, #0xff
    cbnz w14, h264_rbsp_unescape.nz
    add w4, w4, #1
    b h264_rbsp_unescape.loop
h264_rbsp_unescape.nz:
    mov w4, #0
    b h264_rbsp_unescape.loop
h264_rbsp_unescape.pad:
    str xzr, [x0, x2]
    mov w8, w2
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
h264_rbsp_unescape.oom:
    str xzr, [x19, #192]    // mov qword [rbx + H_RBSP_PTR], 0
    str xzr, [x19, #200]    // mov qword [rbx + H_RBSP_CAP], 0
h264_rbsp_unescape.err:
    mov w8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// h264_reset() -> void
// Frees all decoder buffers cleanly.
// ============================================================================
h264_reset:
    str x19, [x28, #-8]!
    adrp x16, g_h264_ctx
    ldr x19, [x16, :lo12:g_h264_ctx]
    cbz x19, h264_reset.done
    mov x0, x19
    call h264_free_frame_buffers
    ldr x0, [x19, #192]    // mov rdi, [rbx + H_RBSP_PTR]
    ldr x1, [x19, #200]    // mov rsi, [rbx + H_RBSP_CAP]
    cbz x0, h264_reset.free_ctx
    call mem_free_pages
h264_reset.free_ctx:
    mov x0, x19
    mov w1, #8192    // mov esi, H264_CTX_SIZE
    call mem_free_pages
    adrp x16, g_h264_ctx
    str xzr, [x16, :lo12:g_h264_ctx]
h264_reset.done:
    ldr x19, [x28], #8
    return

// ============================================================================
// h264_get_dims(rdi=out_w_ptr, rsi=out_h_ptr) -> rax (0 ok, -1 if no SPS)
// ============================================================================
h264_get_dims:
    adrp x16, g_h264_ctx
    ldr x3, [x16, :lo12:g_h264_ctx]
    cbz x3, h264_get_dims.err
    // cmp dword [rcx + H_SPS_VALID], 0
    ldr w14, [x3, #32]
    cbz w14, h264_get_dims.err
    cbz x0, h264_get_dims.no_w
    ldr w8, [x3, #80]    // mov eax, [rcx + H_DISP_W]
    str w8, [x0]
h264_get_dims.no_w:
    cbz x1, h264_get_dims.ok
    ldr w8, [x3, #84]    // mov eax, [rcx + H_DISP_H]
    str w8, [x1]
h264_get_dims.ok:
    mov w8, #0
    return
h264_get_dims.err:
    mov x8, #-1
    return

// h264_get_last_poc() -> eax (signed POC of most recently decoded frame)
h264_get_last_poc:
    adrp x16, g_h264_ctx
    ldr x4, [x16, :lo12:g_h264_ctx]
    cbz x4, h264_get_last_poc.z
    ldr w8, [x4, #3408]    // mov eax, [r8 + H_LAST_POC]
    return
h264_get_last_poc.z:
    mov w8, #0
    return

// ============================================================================
// SPS & PPS Parsers (NAL types 7 & 8)
// ============================================================================

// Internal: h264_parse_sps(rdi=ctx, rsi=nal_payload, edx=payload_len) -> rax (0/-1)
h264_parse_sps:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    call h264_rbsp_unescape
    cmp w8, #0
    b.le h264_parse_sps.fail
    mov x0, x19
    ldr x1, [x19, #192]    // mov rsi, [rbx + H_RBSP_PTR]
    mov w2, w8
    call bs_init

    mov x0, x19
    mov w1, #8
    call bs_read_bits
    str w8, [x19, #36]    // mov [rbx + H_PROFILE_IDC], eax
    mov x0, x19
    mov w1, #16    // constraint flags + level_idc
    call bs_read_bits
    mov x0, x19
    call bs_read_ue    // sps_id

// Check High-profile SPS extensions (100,110,122,244,44,83,86,118,128)
    ldr w8, [x19, #36]    // mov eax, [rbx + H_PROFILE_IDC]
    cmp w8, #100
    b.eq h264_parse_sps.high_ext
    cmp w8, #110
    b.eq h264_parse_sps.high_ext
    cmp w8, #122
    b.eq h264_parse_sps.high_ext
    cmp w8, #244
    b.eq h264_parse_sps.high_ext
    cmp w8, #44
    b.eq h264_parse_sps.high_ext
    b h264_parse_sps.after_high

h264_parse_sps.high_ext:
    mov x0, x19
    call bs_read_ue    // chroma_format_idc
    cmp w8, #3
    b.ne h264_parse_sps.he_bd
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // separate_colour_plane_flag
h264_parse_sps.he_bd:
    mov x0, x19
    call bs_read_ue    // bit_depth_luma_minus8
    mov x0, x19
    call bs_read_ue    // bit_depth_chroma_minus8
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // qpprime_y_zero_transform_bypass_flag
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // seq_scaling_matrix_present_flag
    cbz w8, h264_parse_sps.after_high
// Skip 8 scaling lists
    mov w21, #0
h264_parse_sps.sl_loop:
    cmp w21, #8
    b.hs h264_parse_sps.after_high
    mov x0, x19
    mov w1, #1
    call bs_read_bits
    cbz w8, h264_parse_sps.sl_next
    mov w22, #16
    cmp w21, #6
    b.lo h264_parse_sps.sl_sz
    mov w22, #64
h264_parse_sps.sl_sz:
    str x23, [x28, #-8]!
    mov w23, #8    // lastScale = 8
    str x24, [x28, #-8]!
    mov w24, #8    // nextScale = 8
h264_parse_sps.sl_inner:
    cmp w22, #0
    b.le h264_parse_sps.sl_inner_done
    cbz w24, h264_parse_sps.sl_inner_step
    mov x0, x19
    call bs_read_se
    add w8, w8, w23
    add w8, w8, #256
    and w8, w8, #0xff
    mov w24, w8
h264_parse_sps.sl_inner_step:
    cbz w24, h264_parse_sps.sl_keep
    mov w23, w24
h264_parse_sps.sl_keep:
    sub w22, w22, #1
    b h264_parse_sps.sl_inner
h264_parse_sps.sl_inner_done:
    ldp x24, x23, [x28], #16
h264_parse_sps.sl_next:
    add w21, w21, #1
    b h264_parse_sps.sl_loop

h264_parse_sps.after_high:
    mov x0, x19
    call bs_read_ue    // log2_max_frame_num_minus4
    cmp w8, #12
    b.hi h264_parse_sps.fail
    add w8, w8, #4
    str w8, [x19, #40]    // mov [rbx + H_LOG2_MAX_FNUM], eax

    mov x0, x19
    call bs_read_ue    // pic_order_cnt_type
    cmp w8, #2
    b.hi h264_parse_sps.fail
    str w8, [x19, #44]    // mov [rbx + H_POC_TYPE], eax
    cbz w8, h264_parse_sps.poc0
    cmp w8, #1
    b.ne h264_parse_sps.poc_done
// POC type 1
    mov x0, x19
    mov w1, #1
    call bs_read_bits
    str w8, [x19, #276]    // mov [rbx + H_DELTA_PIC_ZERO], eax
    mov x0, x19
    call bs_read_se    // offset_for_non_ref_pic
    mov x0, x19
    call bs_read_se    // offset_for_top_to_bottom_field
    mov x0, x19
    call bs_read_ue    // num_ref_frames_in_pic_order_cnt_cycle
    cmp w8, #255
    b.hi h264_parse_sps.fail
    mov w21, w8
h264_parse_sps.poc1_loop:
    cmp w21, #0
    b.le h264_parse_sps.poc_done
    mov x0, x19
    call bs_read_se
    sub w21, w21, #1
    b h264_parse_sps.poc1_loop
h264_parse_sps.poc0:
    mov x0, x19
    call bs_read_ue    // log2_max_pic_order_cnt_lsb_minus4
    cmp w8, #12
    b.hi h264_parse_sps.fail
    add w8, w8, #4
    str w8, [x19, #48]    // mov [rbx + H_LOG2_MAX_POC], eax
h264_parse_sps.poc_done:

    mov x0, x19
    call bs_read_ue    // max_num_ref_frames
    cmp w8, #16    // cmp eax, H264_MAX_REFS
    b.ls h264_parse_sps.mrf_ok
    mov w8, #16    // mov eax, H264_MAX_REFS
h264_parse_sps.mrf_ok:
    str w8, [x19, #52]    // mov [rbx + H_MAX_REF_FRAMES], eax

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // gaps_in_frame_num_value_allowed_flag

    mov x0, x19
    call bs_read_ue    // pic_width_in_mbs_minus1
    add w8, w8, #1
    cmp w8, #1
    b.lo h264_parse_sps.fail
    cmp w8, #256    // cmp eax, H264_MAX_MB_DIM
    b.hi h264_parse_sps.fail
    str w8, [x19, #56]    // mov [rbx + H_MB_W], eax
    mov w21, w8

    mov x0, x19
    call bs_read_ue    // pic_height_in_map_units_minus1
    add w8, w8, #1
    cmp w8, #1
    b.lo h264_parse_sps.fail
    cmp w8, #256    // cmp eax, H264_MAX_MB_DIM
    b.hi h264_parse_sps.fail
    str w8, [x19, #60]    // mov [rbx + H_MB_H], eax
    mov w22, w8
    mul w8, w21, w8
    cmp w8, #65536    // cmp eax, H264_MAX_MBS
    b.hi h264_parse_sps.fail
    str w8, [x19, #64]    // mov [rbx + H_MB_COUNT], eax

    mov w8, w21
    lsl w8, w8, #4
    str w8, [x19, #88]    // mov [rbx + H_Y_STRIDE], eax
    mov w8, w21
    lsl w8, w8, #3
    str w8, [x19, #92]    // mov [rbx + H_UV_STRIDE], eax

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // frame_mbs_only_flag
    str w8, [x19, #68]    // mov [rbx + H_FRAME_MBS_ONLY], eax
    cbnz w8, h264_parse_sps.fmo_ok
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // mb_adaptive_frame_field_flag
h264_parse_sps.fmo_ok:
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // direct_8x8_inference_flag
    str w8, [x19, #3376]    // mov [rbx + H_DIRECT_8X8_INF], eax

// Frame cropping
    mov w8, w21
    lsl w8, w8, #4    // raw_w
    mov w3, w22
    lsl w3, w3, #4    // raw_h
    str wzr, [x19, #72]    // mov dword [rbx + H_CROP_L], 0
    str wzr, [x19, #76]    // mov dword [rbx + H_CROP_T], 0
    str w8, [x19, #80]    // mov [rbx + H_DISP_W], eax
    str w3, [x19, #84]    // mov [rbx + H_DISP_H], ecx

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // frame_cropping_flag
    cbz w8, h264_parse_sps.crop_done

    mov x0, x19
    call bs_read_ue    // crop_left
    lsl w8, w8, #1
    str w8, [x19, #72]    // mov [rbx + H_CROP_L], eax
    mov w21, w8    // cl_px

    mov x0, x19
    call bs_read_ue    // crop_right
    lsl w8, w8, #1
    add w21, w21, w8    // cl + cr

    mov x0, x19
    call bs_read_ue    // crop_top
    lsl w8, w8, #1
    str w8, [x19, #76]    // mov [rbx + H_CROP_T], eax
    mov w22, w8    // ct_px

    mov x0, x19
    call bs_read_ue    // crop_bottom
    lsl w8, w8, #1
    add w22, w22, w8    // ct + cb

    ldr w8, [x19, #80]    // mov eax, [rbx + H_DISP_W]
    subs w8, w8, w21
    b.le h264_parse_sps.fail
    str w8, [x19, #80]    // mov [rbx + H_DISP_W], eax

    ldr w8, [x19, #84]    // mov eax, [rbx + H_DISP_H]
    subs w8, w8, w22
    b.le h264_parse_sps.fail
    str w8, [x19, #84]    // mov [rbx + H_DISP_H], eax

h264_parse_sps.crop_done:
    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbnz w14, h264_parse_sps.fail
    mov w14, #1    // mov dword [rbx + H_SPS_VALID], 1
    str w14, [x19, #32]
    mov x0, x19
    call h264_ensure_buffers
    b h264_parse_sps.out
h264_parse_sps.fail:
    mov x8, #-1
h264_parse_sps.out:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_parse_pps(rdi=ctx, rsi=nal_payload, edx=payload_len) -> rax (0/-1)
h264_parse_pps:
    str x19, [x28, #-8]!
    mov x19, x0
    call h264_rbsp_unescape
    cmp w8, #0
    b.le h264_parse_pps.fail
    mov x0, x19
    ldr x1, [x19, #192]    // mov rsi, [rbx + H_RBSP_PTR]
    mov w2, w8
    call bs_init

    mov x0, x19
    call bs_read_ue    // pps_id
    mov x0, x19
    call bs_read_ue    // sps_id

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // entropy_coding_mode_flag (0=CAVLC, 1=CABAC)
    str w8, [x19, #3360]    // mov [rbx + H_ENTROPY_MODE], eax

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // bottom_field_pic_order_in_frame_present_flag
    str w8, [x19, #124]    // mov [rbx + H_BOT_FIELD_POC], eax

    mov x0, x19
    call bs_read_ue    // num_slice_groups_minus1
    cbnz w8, h264_parse_pps.fail    // FMO unsupported

    mov x0, x19
    call bs_read_ue    // num_ref_idx_l0_default_active_minus1
    cmp w8, #15
    b.ls h264_parse_pps.nr0_ok
    mov w8, #15
h264_parse_pps.nr0_ok:
    str w8, [x19, #100]    // mov [rbx + H_DEF_NUM_REF_L0], eax

    mov x0, x19
    call bs_read_ue    // num_ref_idx_l1_default_active_minus1
    cmp w8, #15
    b.ls h264_parse_pps.nr1_ok
    mov w8, #15
h264_parse_pps.nr1_ok:
    str w8, [x19, #3364]    // mov [rbx + H_DEF_NUM_REF_L1], eax
    mov x0, x19
    mov w1, #1    // weighted_pred_flag
    call bs_read_bits
    str w8, [x19, #3368]    // mov [rbx + H_WEIGHTED_PRED], eax
    mov x0, x19
    mov w1, #2    // weighted_bipred_idc
    call bs_read_bits
    str w8, [x19, #3372]    // mov [rbx + H_WEIGHTED_BIPRED], eax

    mov x0, x19
    call bs_read_se    // pic_init_qp_minus26
    cmn w8, #26
    b.ge h264_parse_pps.qp_lo
    mov w8, #-26
h264_parse_pps.qp_lo:
    cmp w8, #25
    b.le h264_parse_pps.qp_hi
    mov w8, #25
h264_parse_pps.qp_hi:
    str w8, [x19, #104]    // mov [rbx + H_INIT_QP_M26], eax

    mov x0, x19
    call bs_read_se    // pic_init_qs_minus26

    mov x0, x19
    call bs_read_se    // chroma_qp_index_offset
    cmn w8, #12
    b.ge h264_parse_pps.cq_lo
    mov w8, #-12
h264_parse_pps.cq_lo:
    cmp w8, #12
    b.le h264_parse_pps.cq_hi
    mov w8, #12
h264_parse_pps.cq_hi:
    str w8, [x19, #108]    // mov [rbx + H_CHROMA_QP_OFF], eax

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // deblocking_filter_control_present_flag
    str w8, [x19, #112]    // mov [rbx + H_DEBLOCK_CTRL], eax

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // constrained_intra_pred_flag
    str w8, [x19, #116]    // mov [rbx + H_CONSTRAINED_INTRA], eax

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // redundant_pic_cnt_present_flag
    str w8, [x19, #120]    // mov [rbx + H_REDUNDANT_PIC], eax

    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbnz w14, h264_parse_pps.fail
    mov w14, #1    // mov dword [rbx + H_PPS_VALID], 1
    str w14, [x19, #96]
    mov w8, #0
    ldr x19, [x28], #8
    return
h264_parse_pps.fail:
    mov x8, #-1
    ldr x19, [x28], #8
    return

// ============================================================================
// h264_init_avcc(rdi=avcc_ptr, esi=avcc_len) -> rax (0 ok, -1 err)
// Parses ISO 14496-15 avcC configuration box (NAL length size, SPS, PPS).
// ============================================================================
h264_init_avcc:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    cbz x0, h264_init_avcc.fail
    cmp w1, #7
    b.lt h264_init_avcc.fail
    ldrb w14, [x0]    // configurationVersion == 1
    cmp w14, #1
    b.ne h264_init_avcc.fail

    mov x21, x0    // avcc_ptr
    mov w8, w1
    add x22, x0, x8    // avcc_end

    call h264_ensure_ctx
    cbz x8, h264_init_avcc.fail
    mov x19, x8

// Clear DPB state on fresh avcC init
    mov w3, #0
h264_init_avcc.clr_dpb:
    cmp w3, #16    // cmp ecx, H264_MAX_REFS
    b.hs h264_init_avcc.clr_done
    lsl x8, x3, #5    // imul rax, rcx, DPB_SLOT_SIZE
    add x16, x19, x8    // mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    str wzr, [x16, #328]
    add w3, w3, #1
    b h264_init_avcc.clr_dpb
h264_init_avcc.clr_done:
    str wzr, [x19, #188]    // mov dword [rbx + H_FRAME_AGE], 0
    str wzr, [x19, #172]    // mov dword [rbx + H_SLICE_ID], 0

// lengthSizeMinusOne at avcc[4] & 3
    ldrb w8, [x21, #4]
    and w8, w8, #0x3
    add w8, w8, #1
    str w8, [x19, #24]    // mov [rbx + H_NAL_LEN_SIZE], eax
    mov w14, #1    // mov dword [rbx + H_HAS_AVCC], 1
    str w14, [x19, #28]

// SPS list
    ldrb w23, [x21, #5]
    and w23, w23, #0x1f    // numSPS
    add x24, x21, #6    // cur ptr
h264_init_avcc.sps_loop:
    cbz w23, h264_init_avcc.pps_start
    add x8, x24, #2
    cmp x8, x22
    b.hi h264_init_avcc.fail
    ldrb w2, [x24]
    lsl w2, w2, #8
    ldrb w3, [x24, #1]
    orr w2, w2, w3    // sps_len
    add x24, x24, #2
    add x8, x24, x2
    cmp x8, x22
    b.hi h264_init_avcc.fail
    cmp w2, #2
    b.lo h264_init_avcc.sps_next
    ldrb w8, [x24]
    and w8, w8, #0x1f
    cmp w8, #7
    b.ne h264_init_avcc.sps_next
    mov x0, x19
    add x1, x24, #1
    sub w2, w2, #1
    stp x24, x23, [x28, #-16]!
    str x2, [x28, #-8]!
    call h264_parse_sps
    ldp x2, x24, [x28], #16
    ldr x23, [x28], #8
    add w2, w2, #1
    cbnz x8, h264_init_avcc.fail
h264_init_avcc.sps_next:
    add x24, x24, x2
    sub w23, w23, #1
    b h264_init_avcc.sps_loop

h264_init_avcc.pps_start:
    cmp x24, x22
    b.hs h264_init_avcc.fail
    ldrb w23, [x24]    // numPPS
    add x24, x24, #1
h264_init_avcc.pps_loop:
    cbz w23, h264_init_avcc.check_ok
    add x8, x24, #2
    cmp x8, x22
    b.hi h264_init_avcc.fail
    ldrb w2, [x24]
    lsl w2, w2, #8
    ldrb w3, [x24, #1]
    orr w2, w2, w3    // pps_len
    add x24, x24, #2
    add x8, x24, x2
    cmp x8, x22
    b.hi h264_init_avcc.fail
    cmp w2, #2
    b.lo h264_init_avcc.pps_next
    ldrb w8, [x24]
    and w8, w8, #0x1f
    cmp w8, #8
    b.ne h264_init_avcc.pps_next
    mov x0, x19
    add x1, x24, #1
    sub w2, w2, #1
    stp x24, x23, [x28, #-16]!
    str x2, [x28, #-8]!
    call h264_parse_pps
    ldp x2, x24, [x28], #16
    ldr x23, [x28], #8
    add w2, w2, #1
    cbnz x8, h264_init_avcc.fail
h264_init_avcc.pps_next:
    add x24, x24, x2
    sub w23, w23, #1
    b h264_init_avcc.pps_loop

h264_init_avcc.check_ok:
    // cmp dword [rbx + H_SPS_VALID], 0
    ldr w14, [x19, #32]
    cbz w14, h264_init_avcc.fail
    // cmp dword [rbx + H_PPS_VALID], 0
    ldr w14, [x19, #96]
    cbz w14, h264_init_avcc.fail
    mov w8, #0
    b h264_init_avcc.out
h264_init_avcc.fail:
    mov x8, #-1
h264_init_avcc.out:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Inverse Transforms & Dequantization (ITU-T H.264 Section 8.5)
// ============================================================================

// Internal: h264_hadamard4x4_dc(rdi=dc_i32_16, esi=qp)
// Inverse 4x4 Hadamard + Luma DC dequantization in-place.
h264_hadamard4x4_dc:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // tmp[16] (64 B) + align

    mov x19, x0
// Horizontal pass (rows r=0..3)
    mov w3, #0
h264_hadamard4x4_dc.h_row:
    cmp w3, #4
    b.hs h264_hadamard4x4_dc.h_col_init
    mov w8, w3
    lsl w8, w8, #4
    ldr w4, [x19, x8]
    add x16, x19, x8
    ldr w5, [x16, #4]
    add x16, x19, x8
    ldr w9, [x16, #8]
    add x16, x19, x8
    ldr w10, [x16, #12]
    add w21, w4, w9    // s0 = c0 + c2
    mov w22, w4
    sub w22, w22, w9    // s1 = c0 - c2
    mov w23, w5
    sub w23, w23, w10    // s2 = c1 - c3
    add w24, w5, w10    // s3 = c1 + c3
    add w2, w21, w24
    str w2, [x28, x8]
    add w2, w22, w23
    add x16, x28, x8
    str w2, [x16, #4]
    mov w2, w22
    sub w2, w2, w23
    add x16, x28, x8
    str w2, [x16, #8]
    mov w2, w21
    sub w2, w2, w24
    add x16, x28, x8
    str w2, [x16, #12]
    add w3, w3, #1
    b h264_hadamard4x4_dc.h_row

h264_hadamard4x4_dc.h_col_init:
// Compute qp_per = qp / 6, qp_rem = qp % 6, scale = v[qp_rem][0]
    mov w8, w1
    mov w2, #0
    mov w3, #6
    mov w15, w3    // eax = qp_per, edx = qp_rem
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w24, w8    // qp_per
    adrp x4, h264_level_scale
    add x4, x4, :lo12:h264_level_scale
    mov w13, #3
    mul w2, w2, w13
    ldrb w23, [x4, x2]    // v[qp_rem][0]

// Vertical pass (cols c=0..3) + scaling
    mov w3, #0
h264_hadamard4x4_dc.h_col:
    cmp w3, #4
    b.hs h264_hadamard4x4_dc.done
    ldr w4, [x28, x3, lsl #2]
    add x16, x28, x3, lsl #2
    ldr w5, [x16, #16]
    add x16, x28, x3, lsl #2
    ldr w9, [x16, #32]
    add x16, x28, x3, lsl #2
    ldr w10, [x16, #48]
    add w21, w4, w9
    mov w22, w4
    sub w22, w22, w9
    mov w8, w5
    sub w8, w8, w10    // s2
    add w5, w5, w10    // s3
// Outputs: r12+r9, r13+eax, r13-eax, r12-r9
    mov w4, w21
    add w4, w4, w5    // d0
    mov w9, w22
    add w9, w9, w8    // d1
    mov w10, w22
    sub w10, w10, w8    // d2
    sub w21, w21, w5    // d3

// Scale helper macro inline for 4 values
    str x3, [x28, #-8]!
// Scale d0..d3 into [rbx + rcx*4 + 0/16/32/48]
    mul w4, w23, w4
    mul w9, w23, w9
    mul w10, w23, w10
    mul w21, w23, w21
    cmp w24, #2
    b.hs h264_hadamard4x4_dc.shl_dc
// qp_per < 2: (f*v + (1 << (1 - qp_per))) >> (2 - qp_per)
    mov w3, #1
    sub w3, w3, w24
    mov w8, #1
    lsl w8, w8, w3    // round = 1 << (1 - qp_per)
    add w3, w3, #1    // shift = 2 - qp_per
    add w4, w4, w8
    asr w4, w4, w3
    add w9, w9, w8
    asr w9, w9, w3
    add w10, w10, w8
    asr w10, w10, w3
    add w21, w21, w8
    asr w21, w21, w3
    b h264_hadamard4x4_dc.store_dc
h264_hadamard4x4_dc.shl_dc:
    mov w3, w24
    sub w3, w3, #2
    lsl w4, w4, w3
    lsl w9, w9, w3
    lsl w10, w10, w3
    lsl w21, w21, w3
h264_hadamard4x4_dc.store_dc:
    ldr x3, [x28], #8
    str w4, [x19, x3, lsl #2]
    add x16, x19, x3, lsl #2
    str w9, [x16, #16]
    add x16, x19, x3, lsl #2
    str w10, [x16, #32]
    add x16, x19, x3, lsl #2
    str w21, [x16, #48]
    add w3, w3, #1
    b h264_hadamard4x4_dc.h_col

h264_hadamard4x4_dc.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_hadamard2x2_dc(rdi=dc_i32_4, esi=qpc)
// Inverse 2x2 Hadamard + Chroma DC dequantization in-place.
h264_hadamard2x2_dc:
    ldr w4, [x0]
    ldr w5, [x0, #4]
    ldr w9, [x0, #8]
    ldr w10, [x0, #12]
// 2x2 butterfly
    add w8, w4, w5    // s0 = c0 + c1
    mov w3, w4
    sub w3, w3, w5    // s1 = c0 - c1
    add w2, w9, w10    // s2 = c2 + c3
    sub w9, w9, w10    // s3 = c2 - c3
    mov w4, w8
    add w4, w4, w2    // d0 = s0 + s2
    mov w5, w3
    add w5, w5, w9    // d1 = s1 + s3
    sub w8, w8, w2    // d2 = s0 - s2
    sub w3, w3, w9    // d3 = s1 - s3
    mov w9, w8
    mov w10, w3

    mov w8, w1
    mov w2, #0
    mov w3, #6
    mov w15, w3    // eax = qpc_per, edx = qpc_rem
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    adrp x3, h264_level_scale
    add x3, x3, :lo12:h264_level_scale
    mov w13, #3
    mul w2, w2, w13
    ldrb w2, [x3, x2]    // v[qpc_rem][0]
    mul w4, w2, w4
    mul w5, w2, w5
    mul w9, w2, w9
    mul w10, w2, w10
    cbz w8, h264_hadamard2x2_dc.shr1
    sub w3, w8, #1
    lsl w4, w4, w3
    lsl w5, w5, w3
    lsl w9, w9, w3
    lsl w10, w10, w3
    b h264_hadamard2x2_dc.store
h264_hadamard2x2_dc.shr1:
    asr w4, w4, #1
    asr w5, w5, #1
    asr w9, w9, #1
    asr w10, w10, #1
h264_hadamard2x2_dc.store:
    str w4, [x0]
    str w5, [x0, #4]
    str w9, [x0, #8]
    str w10, [x0, #12]
    return

// Internal: h264_dequant_4x4(rdi=blk_i32_16, esi=qp, edx=start_idx)
h264_dequant_4x4:
    str x19, [x28, #-8]!
    mov w4, w2    // start_idx (0 or 1)
    mov w8, w1
    mov w2, #0
    mov w3, #6
    mov w15, w3    // eax = qp_per, edx = qp_rem
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w3, w8    // shift = qp_per
    adrp x5, h264_level_scale
    add x5, x5, :lo12:h264_level_scale
    mov w13, #3
    mul w2, w2, w13
    add x5, x5, x2    // &v[qp_rem][0]
    adrp x9, h264_deq_pos_type
    add x9, x9, :lo12:h264_deq_pos_type
h264_dequant_4x4.loop:
    cmp w4, #16
    b.hs h264_dequant_4x4.done
    ldr w8, [x0, x4, lsl #2]
    cbz w8, h264_dequant_4x4.next
    ldrb w19, [x9, x4]
    ldrb w19, [x5, x19]
    mul w8, w19, w8
    lsl w8, w8, w3
    str w8, [x0, x4, lsl #2]
h264_dequant_4x4.next:
    add w4, w4, #1
    b h264_dequant_4x4.loop
h264_dequant_4x4.done:
    ldr x19, [x28], #8
    return

// Internal: h264_idct4x4_add(rdi=coeffs_i32_16, rsi=dst_ptr, edx=stride)
// Exact ITU-T H.264 integer 4x4 inverse DCT + residual add + [0,255] clamp.
h264_idct4x4_add:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // tmp[16] (64 B) + align

    sxtw x19, w2    // stride
// Horizontal pass: rows r = 0..3
    mov w3, #0
h264_idct4x4_add.h_loop:
    cmp w3, #4
    b.hs h264_idct4x4_add.v_init
    mov w8, w3
    lsl w8, w8, #4
    ldr w4, [x0, x8]
    add x16, x0, x8
    ldr w5, [x16, #4]
    add x16, x0, x8
    ldr w9, [x16, #8]
    add x16, x0, x8
    ldr w10, [x16, #12]

    add w21, w4, w9    // e0 = d0 + d2
    mov w22, w4
    sub w22, w22, w9    // e1 = d0 - d2
    mov w23, w5
    asr w23, w23, #1
    sub w23, w23, w10    // e2 = (d1 >> 1) - d3
    mov w24, w10
    asr w24, w24, #1
    add w24, w24, w5    // e3 = d1 + (d3 >> 1)

    add w2, w21, w24
    str w2, [x28, x8]
    add w2, w22, w23
    add x16, x28, x8
    str w2, [x16, #4]
    mov w2, w22
    sub w2, w2, w23
    add x16, x28, x8
    str w2, [x16, #8]
    mov w2, w21
    sub w2, w2, w24
    add x16, x28, x8
    str w2, [x16, #12]
    add w3, w3, #1
    b h264_idct4x4_add.h_loop

h264_idct4x4_add.v_init:
// Vertical pass: cols c = 0..3 -> add to dst_ptr[r*stride + c]
    mov w3, #0
h264_idct4x4_add.v_loop:
    cmp w3, #4
    b.hs h264_idct4x4_add.done
    ldr w4, [x28, x3, lsl #2]
    add x16, x28, x3, lsl #2
    ldr w5, [x16, #16]
    add x16, x28, x3, lsl #2
    ldr w9, [x16, #32]
    add x16, x28, x3, lsl #2
    ldr w10, [x16, #48]

    add w21, w4, w9    // g0
    mov w22, w4
    sub w22, w22, w9    // g1
    mov w23, w5
    asr w23, w23, #1
    sub w23, w23, w10    // g2
    mov w24, w10
    asr w24, w24, #1
    add w24, w24, w5    // g3

// Row 0: (g0 + g3 + 32) >> 6
    add w8, w21, w24
    add w8, w8, #32
    asr w8, w8, #6
    ldrb w2, [x1, x3]
    add w8, w8, w2
    cmp w8, #0
    b.pl h264_idct4x4_add.c0h
    mov w8, #0
h264_idct4x4_add.c0h:
    cmp w8, #255
    b.le h264_idct4x4_add.c0s
    mov w8, #255
h264_idct4x4_add.c0s:
    strb w8, [x1, x3]

// Row 1: (g1 + g2 + 32) >> 6
    add w8, w22, w23
    add w8, w8, #32
    asr w8, w8, #6
    add x4, x1, x19
    ldrb w2, [x4, x3]
    add w8, w8, w2
    cmp w8, #0
    b.pl h264_idct4x4_add.c1h
    mov w8, #0
h264_idct4x4_add.c1h:
    cmp w8, #255
    b.le h264_idct4x4_add.c1s
    mov w8, #255
h264_idct4x4_add.c1s:
    strb w8, [x4, x3]

// Row 2: (g1 - g2 + 32) >> 6
    mov w8, w22
    sub w8, w8, w23
    add w8, w8, #32
    asr w8, w8, #6
    add x4, x4, x19
    ldrb w2, [x4, x3]
    add w8, w8, w2
    cmp w8, #0
    b.pl h264_idct4x4_add.c2h
    mov w8, #0
h264_idct4x4_add.c2h:
    cmp w8, #255
    b.le h264_idct4x4_add.c2s
    mov w8, #255
h264_idct4x4_add.c2s:
    strb w8, [x4, x3]

// Row 3: (g0 - g3 + 32) >> 6
    mov w8, w21
    sub w8, w8, w24
    add w8, w8, #32
    asr w8, w8, #6
    add x4, x4, x19
    ldrb w2, [x4, x3]
    add w8, w8, w2
    cmp w8, #0
    b.pl h264_idct4x4_add.c3h
    mov w8, #0
h264_idct4x4_add.c3h:
    cmp w8, #255
    b.le h264_idct4x4_add.c3s
    mov w8, #255
h264_idct4x4_add.c3s:
    strb w8, [x4, x3]

    add w3, w3, #1
    b h264_idct4x4_add.v_loop

h264_idct4x4_add.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// CAVLC Residual Block Decoder (ITU-T H.264 Section 9.2)
// h264_cavlc_block(rdi=ctx, esi=nC, edx=max_coeff, ecx=start_idx, r8=out_i32_16)
// -> eax = total_coeff (0..max_coeff)
// Zeroes out_i32_16[start_idx .. start_idx+max_coeff-1] (or 0..3 for ChromaDC).
// ============================================================================
h264_cavlc_block:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
// [rsp + 0]  = out_i32_16 (qword)
// [rsp + 8]  = max_coeff (dword: 4, 15, or 16)
// [rsp + 12] = start_idx (dword: 0 or 1)
// [rsp + 16] = total_coeff (dword)
// [rsp + 20] = trailing_ones (dword)
// [rsp + 24] = suffix_len (dword)
// [rsp + 28] = zeros_left (dword)
// [rsp + 32] = nC (dword)

    mov x19, x0
    str x4, [x28]
    str w2, [x28, #8]
    str w3, [x28, #12]
    str w1, [x28, #32]

// Zero destination coefficients safely
    cmp w2, #4
    b.eq h264_cavlc_block.zero4
    mov w8, w3
h264_cavlc_block.z_loop:
    cmp w8, #16
    b.hs h264_cavlc_block.z_done
    str wzr, [x4, x8, lsl #2]
    add w8, w8, #1
    b h264_cavlc_block.z_loop
h264_cavlc_block.zero4:
    str xzr, [x4]
    str xzr, [x4, #8]
h264_cavlc_block.z_done:

    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbnz w14, h264_cavlc_block.ret0

// 1. Decode coeff_token based on nC
    cmn w1, #1
    b.eq h264_cavlc_block.ct_dc
    cmp w1, #2
    b.lt h264_cavlc_block.ct_t0
    cmp w1, #4
    b.lt h264_cavlc_block.ct_t1
    cmp w1, #8
    b.lt h264_cavlc_block.ct_t2
// nC >= 8: 6-bit fixed-length code
    mov x0, x19
    mov w1, #6
    call bs_read_bits
    cmp w8, #3
    b.eq h264_cavlc_block.ret0    // 000011 -> tc=0, t1=0
    mov w3, w8
    lsr w8, w8, #2
    add w8, w8, #1    // tc = (code >> 2) + 1
    and w3, w3, #0x3    // t1 = code & 3
    b h264_cavlc_block.got_ct

h264_cavlc_block.ct_dc:
    adrp x1, cavlc_ct_dc
    add x1, x1, :lo12:cavlc_ct_dc
    mov w2, #14
    b h264_cavlc_block.ct_vlc
h264_cavlc_block.ct_t0:
    adrp x1, cavlc_ct0
    add x1, x1, :lo12:cavlc_ct0
    mov w2, #62
    b h264_cavlc_block.ct_vlc
h264_cavlc_block.ct_t1:
    adrp x1, cavlc_ct1
    add x1, x1, :lo12:cavlc_ct1
    mov w2, #62
    b h264_cavlc_block.ct_vlc
h264_cavlc_block.ct_t2:
    adrp x1, cavlc_ct2
    add x1, x1, :lo12:cavlc_ct2
    mov w2, #62
h264_cavlc_block.ct_vlc:
    mov x0, x19
    call bs_decode_vlc
    cmp w8, #0
    b.mi h264_cavlc_block.ret0
    mov w3, w8
    and w3, w3, #0x3    // t1
    lsr w8, w8, #2    // tc

h264_cavlc_block.got_ct:
    cbz w8, h264_cavlc_block.ret0
    ldr w15, [x28, #8]
    cmp w8, w15
    b.ls h264_cavlc_block.tc_ok
    ldr w8, [x28, #8]
h264_cavlc_block.tc_ok:
    cmp w3, w8
    b.ls h264_cavlc_block.t1_ok
    mov w3, w8
h264_cavlc_block.t1_ok:
    str w8, [x28, #16]    // total_coeff
    str w3, [x28, #20]    // trailing_ones

// 2. Decode trailing_ones sign flags
    mov w21, #0    // i = 0
h264_cavlc_block.t1_loop:
    ldr w15, [x28, #20]
    cmp w21, w15
    b.hs h264_cavlc_block.levels_init
    mov x0, x19
    mov w1, #1
    call bs_read_bits
    mov w2, #1
    cbz w8, h264_cavlc_block.t1_pos
    mov w2, #-1
h264_cavlc_block.t1_pos:
    add x16, x19, x21, lsl #2    // mov [rbx + H_LEVEL_TMP + r12*4], edx
    str w2, [x16, #1024]
    add w21, w21, #1
    b h264_cavlc_block.t1_loop

h264_cavlc_block.levels_init:
// suffixLength = (tc > 10 && t1 < 3) ? 1 : 0
    mov w8, #0
    ldr w14, [x28, #16]
    cmp w14, #10
    b.le h264_cavlc_block.sl_set
    ldr w14, [x28, #20]
    cmp w14, #3
    b.ge h264_cavlc_block.sl_set
    mov w8, #1
h264_cavlc_block.sl_set:
    str w8, [x28, #24]    // suffixLength
    ldr w21, [x28, #20]    // i = trailing_ones

h264_cavlc_block.lvl_loop:
    ldr w15, [x28, #16]
    cmp w21, w15
    b.hs h264_cavlc_block.tz_stage
    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbnz w14, h264_cavlc_block.ret0

// level_prefix = count leading zeros before '1'
    mov w22, #0
h264_cavlc_block.lp_loop:
    cmp w22, #30
    b.hs h264_cavlc_block.lp_done
    mov x0, x19
    mov w1, #1
    call bs_read_bits
    cbnz w8, h264_cavlc_block.lp_done
    add w22, w22, #1
    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbz w14, h264_cavlc_block.lp_loop
h264_cavlc_block.lp_done:
// Determine levelSuffixSize
    ldr w23, [x28, #24]    // suffixLength
    mov w24, w23    // levelSuffixSize = suffixLength
    cmp w22, #14
    b.ne h264_cavlc_block.chk_lp15
    cbnz w23, h264_cavlc_block.read_lsuf
    mov w24, #4
    b h264_cavlc_block.read_lsuf
h264_cavlc_block.chk_lp15:
    cmp w22, #15
    b.lo h264_cavlc_block.read_lsuf
    sub w24, w22, #3
h264_cavlc_block.read_lsuf:
    mov w8, #0
    cmp w24, #0
    b.le h264_cavlc_block.got_lsuf
    mov x0, x19
    mov w1, w24
    call bs_read_bits
h264_cavlc_block.got_lsuf:
// levelCode = (min(15, lp) << suffixLength) + level_suffix
    mov w2, w22
    cmp w2, #15
    b.ls h264_cavlc_block.lp_min
    mov w2, #15
h264_cavlc_block.lp_min:
    mov w3, w23
    lsl w2, w2, w3
    add w2, w2, w8
// if lp >= 15 && suffixLength == 0: levelCode += 15
    cmp w22, #15
    b.lo h264_cavlc_block.chk_lp16
    cbnz w23, h264_cavlc_block.chk_lp16
    add w2, w2, #15
h264_cavlc_block.chk_lp16:
// if lp >= 16: levelCode += (1 << (lp - 3)) - 4096
    cmp w22, #16
    b.lo h264_cavlc_block.chk_first_lvl
    mov w8, #1
    sub w3, w22, #3
    lsl w8, w8, w3
    sub w8, w8, #4096
    add w2, w2, w8
h264_cavlc_block.chk_first_lvl:
// if i == t1 && t1 < 3: levelCode += 2
    ldr w15, [x28, #20]
    cmp w21, w15
    b.ne h264_cavlc_block.sign_lvl
    ldr w14, [x28, #20]
    cmp w14, #3
    b.ge h264_cavlc_block.sign_lvl
    add w2, w2, #2
h264_cavlc_block.sign_lvl:
    tst w2, #0x1
    b.ne h264_cavlc_block.lvl_neg
    add w2, w2, #2
    asr w2, w2, #1
    b h264_cavlc_block.store_lvl
h264_cavlc_block.lvl_neg:
    neg w2, w2
    sub w2, w2, #1
    asr w2, w2, #1
h264_cavlc_block.store_lvl:
    add x16, x19, x21, lsl #2    // mov [rbx + H_LEVEL_TMP + r12*4], edx
    str w2, [x16, #1024]
// Update suffixLength
    cbnz w23, h264_cavlc_block.upd_sl
    mov w23, #1
h264_cavlc_block.upd_sl:
// abs(level) > (3 << (suffixLength - 1)) && suffixLength < 6
    mov w8, w2
    cmp w8, #0
    b.pl h264_cavlc_block.abs_ok
    neg w8, w8
h264_cavlc_block.abs_ok:
    mov w3, w23
    sub w3, w3, #1
    mov w2, #3
    lsl w2, w2, w3
    cmp w8, w2
    b.le h264_cavlc_block.sl_keep
    cmp w23, #6
    b.hs h264_cavlc_block.sl_keep
    add w23, w23, #1
h264_cavlc_block.sl_keep:
    str w23, [x28, #24]
    add w21, w21, #1
    b h264_cavlc_block.lvl_loop

// 3. Decode total_zeros
h264_cavlc_block.tz_stage:
    ldr w8, [x28, #16]    // total_coeff
    ldr w15, [x28, #8]    // tc < max_coeff?
    cmp w8, w15
    b.hs h264_cavlc_block.tz_zero
    ldr w14, [x28, #8]
    cmp w14, #4
    b.eq h264_cavlc_block.tz_chromadc
// 4x4 table indexed by tc - 1 (0..14)
    sub w8, w8, #1
    adrp x4, cavlc_tz4_off
    add x4, x4, :lo12:cavlc_tz4_off
    ldrh w3, [x4, x8, lsl #1]
    adrp x5, cavlc_tz4_cnt
    add x5, x5, :lo12:cavlc_tz4_cnt
    ldrb w2, [x5, x8]
    adrp x1, cavlc_tz4_data
    add x1, x1, :lo12:cavlc_tz4_data
    add x1, x1, x3, lsl #2
    mov x0, x19
    call bs_decode_vlc
    cmp w8, #0
    b.mi h264_cavlc_block.tz_zero
    b h264_cavlc_block.got_tz

h264_cavlc_block.tz_chromadc:
    sub w8, w8, #1
    adrp x4, cavlc_tzdc_off
    add x4, x4, :lo12:cavlc_tzdc_off
    ldrb w3, [x4, x8]
    adrp x5, cavlc_tzdc_cnt
    add x5, x5, :lo12:cavlc_tzdc_cnt
    ldrb w2, [x5, x8]
    adrp x1, cavlc_tzdc_data
    add x1, x1, :lo12:cavlc_tzdc_data
    add x1, x1, x3, lsl #2
    mov x0, x19
    call bs_decode_vlc
    cmp w8, #0
    b.mi h264_cavlc_block.tz_zero
    b h264_cavlc_block.got_tz

h264_cavlc_block.tz_zero:
    mov w8, #0
h264_cavlc_block.got_tz:
    str w8, [x28, #28]    // zerosLeft

// 4. Decode run_before for i = 0 .. total_coeff - 2
    mov w21, #0
    ldr w22, [x28, #16]
    sub w22, w22, #1    // tc - 1
h264_cavlc_block.rb_loop:
    cmp w21, w22
    b.hs h264_cavlc_block.rb_last
    ldr w8, [x28, #28]    // zerosLeft
    cmp w8, #0
    b.le h264_cavlc_block.rb_z
    cmp w8, #7
    b.ls h264_cavlc_block.rb_idx
    mov w8, #7
h264_cavlc_block.rb_idx:
    sub w8, w8, #1    // 0..6
    adrp x4, cavlc_rb_off
    add x4, x4, :lo12:cavlc_rb_off
    ldrb w3, [x4, x8]
    adrp x5, cavlc_rb_cnt
    add x5, x5, :lo12:cavlc_rb_cnt
    ldrb w2, [x5, x8]
    adrp x1, cavlc_rb_data
    add x1, x1, :lo12:cavlc_rb_data
    add x1, x1, x3, lsl #2
    mov x0, x19
    call bs_decode_vlc
    cmp w8, #0
    b.mi h264_cavlc_block.rb_z
    add x16, x19, x21, lsl #2    // mov [rbx + H_RUN_TMP + r12*4], eax
    str w8, [x16, #1088]
    ldr w14, [x28, #28]
    sub w14, w14, w8
    str w14, [x28, #28]
    ldr w14, [x28, #28]
    cmp w14, #0
    b.ge h264_cavlc_block.rb_next
    str wzr, [x28, #28]
    b h264_cavlc_block.rb_next
h264_cavlc_block.rb_z:
    add x16, x19, x21, lsl #2    // mov dword [rbx + H_RUN_TMP + r12*4], 0
    str wzr, [x16, #1088]
h264_cavlc_block.rb_next:
    add w21, w21, #1
    b h264_cavlc_block.rb_loop

h264_cavlc_block.rb_last:
    ldr w8, [x28, #28]
    add x16, x19, x22, lsl #2    // mov [rbx + H_RUN_TMP + r13*4], eax
    str w8, [x16, #1088]

// 5. Scatter levels into out_i32_16 in reverse scan order
    ldr x4, [x28]    // out_i32_16
    mov w21, w22    // i = tc - 1 down to 0
    mov w23, #-1    // coeffNum = -1
    ldr w24, [x28, #12]    // start_idx
    adrp x5, h264_zigzag4
    add x5, x5, :lo12:h264_zigzag4
h264_cavlc_block.place_loop:
    cmp w21, #0
    b.mi h264_cavlc_block.done
    add x16, x19, x21, lsl #2    // mov eax, [rbx + H_RUN_TMP + r12*4]
    ldr w8, [x16, #1088]
    add w23, w23, w8
    add w23, w23, #1
    ldr w15, [x28, #8]
    cmp w23, w15
    b.hs h264_cavlc_block.done    // bounds guard
    add x16, x19, x21, lsl #2    // mov edx, [rbx + H_LEVEL_TMP + r12*4]
    ldr w2, [x16, #1024]
    ldr w14, [x28, #8]
    cmp w14, #4
    b.eq h264_cavlc_block.place_dc2
    add w3, w23, w24
    cmp w3, #16
    b.hs h264_cavlc_block.done
    ldrb w3, [x5, x3]
    str w2, [x4, x3, lsl #2]
    b h264_cavlc_block.place_next
h264_cavlc_block.place_dc2:
    str w2, [x4, x23, lsl #2]
h264_cavlc_block.place_next:
    sub w21, w21, #1
    b h264_cavlc_block.place_loop

h264_cavlc_block.done:
    ldr w8, [x28, #16]
    b h264_cavlc_block.epilogue
h264_cavlc_block.ret0:
    mov w8, #0
h264_cavlc_block.epilogue:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Intra Prediction (ITU-T H.264 Section 8.3)
// ============================================================================

// Internal: h264_pred_16x16(rdi=dst_y, esi=stride, edx=mode, ecx=avail_mask)
// avail_mask: bit0=left, bit1=top, bit3=top_left
h264_pred_16x16:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // dst
    sxtw x21, w1    // stride
    cbz w2, h264_pred_16x16.m_v
    cmp w2, #1
    b.eq h264_pred_16x16.m_h
    cmp w2, #2
    b.eq h264_pred_16x16.m_dc
    cmp w2, #3
    b.eq h264_pred_16x16.m_plane
    b h264_pred_16x16.m_dc

h264_pred_16x16.m_v:
    tst w3, #0x2
    b.eq h264_pred_16x16.fill_128
    mov x4, x19
    sub x4, x4, x21    // top row
    ldr q0, [x4]
    mov w5, #0
h264_pred_16x16.v_loop:
    cmp w5, #16
    b.hs h264_pred_16x16.done
    str q0, [x19]
    add x19, x19, x21
    add w5, w5, #1
    b h264_pred_16x16.v_loop

h264_pred_16x16.m_h:
    tst w3, #0x1
    b.eq h264_pred_16x16.fill_128
    mov w5, #0
h264_pred_16x16.h_loop:
    cmp w5, #16
    b.hs h264_pred_16x16.done
    ldrb w8, [x19, #-1]
    fmov s0, w8
    zip1 v0.16b, v0.16b, v0.16b
    zip1 v0.8h, v0.8h, v0.8h
    dup v0.4s, v0.s[0]
    str q0, [x19]
    add x19, x19, x21
    add w5, w5, #1
    b h264_pred_16x16.h_loop

h264_pred_16x16.m_dc:
    mov w22, #0    // sum
    mov w23, #0    // cnt_flags (bit0=L, bit1=T)
    tst w3, #0x2
    b.eq h264_pred_16x16.dc_left
    orr w23, w23, #0x2
    mov x4, x19
    sub x4, x4, x21
    mov w5, #0
h264_pred_16x16.dc_t:
    cmp w5, #16
    b.hs h264_pred_16x16.dc_left
    ldrb w8, [x4, x5]
    add w22, w22, w8
    add w5, w5, #1
    b h264_pred_16x16.dc_t
h264_pred_16x16.dc_left:
    tst w3, #0x1
    b.eq h264_pred_16x16.dc_calc
    orr w23, w23, #0x1
    mov x4, x19
    mov w5, #0
h264_pred_16x16.dc_l:
    cmp w5, #16
    b.hs h264_pred_16x16.dc_calc
    ldrb w8, [x4, #-1]
    add w22, w22, w8
    add x4, x4, x21
    add w5, w5, #1
    b h264_pred_16x16.dc_l
h264_pred_16x16.dc_calc:
    cmp w23, #3
    b.eq h264_pred_16x16.dc_both
    cbz w23, h264_pred_16x16.fill_128
    add w8, w22, #8
    lsr w8, w8, #4
    b h264_pred_16x16.fill_val
h264_pred_16x16.dc_both:
    add w8, w22, #16
    lsr w8, w8, #5
    b h264_pred_16x16.fill_val
h264_pred_16x16.fill_128:
    mov w8, #128
h264_pred_16x16.fill_val:
    fmov s0, w8
    zip1 v0.16b, v0.16b, v0.16b
    zip1 v0.8h, v0.8h, v0.8h
    dup v0.4s, v0.s[0]
    mov w5, #0
h264_pred_16x16.fv_loop:
    cmp w5, #16
    b.hs h264_pred_16x16.done
    str q0, [x19]
    add x19, x19, x21
    add w5, w5, #1
    b h264_pred_16x16.fv_loop

h264_pred_16x16.m_plane:
    mov w8, w3
    and w8, w8, #0x3
    cmp w8, #3
    b.ne h264_pred_16x16.m_dc
// H = sum_{x=0..7} (x+1)*(T[8+x] - T[6-x])
    mov x4, x19
    sub x4, x4, x21    // top row
    mov w22, #0    // H
    mov w5, #0
h264_pred_16x16.pl_h:
    cmp w5, #8
    b.hs h264_pred_16x16.pl_v_init
    add x16, x4, x5
    ldrb w8, [x16, #8]
    mov w9, #6
    sub x9, x9, x5
    ldrb w2, [x4, x9]    // note: when r9=7, r10=-1 -> TL!
    sub w8, w8, w2
    add w10, w5, #1
    mul w8, w10, w8
    add w22, w22, w8
    add w5, w5, #1
    b h264_pred_16x16.pl_h
h264_pred_16x16.pl_v_init:
// V = sum_{y=0..7} (y+1)*(L[8+y] - L[6-y])
    mov w23, #0    // V
    mov w5, #0
h264_pred_16x16.pl_v:
    cmp w5, #8
    b.hs h264_pred_16x16.pl_fill
    add x8, x5, #8
    mul x8, x21, x8
    add x16, x19, x8
    ldrb w8, [x16, #-1]
    mov w9, #6
    sub x9, x9, x5    // -1 when r9=7 -> TL!
    mul x9, x21, x9
    add x16, x19, x9
    ldrb w2, [x16, #-1]
    sub w8, w8, w2
    add w10, w5, #1
    mul w8, w10, w8
    add w23, w23, w8
    add w5, w5, #1
    b h264_pred_16x16.pl_v
h264_pred_16x16.pl_fill:
// a = 16*(T[15] + L[15]), b = (5*H + 32) >> 6, c = (5*V + 32) >> 6
    ldrb w8, [x4, #15]
    mov x13, #15
    mul x9, x21, x13
    add x16, x19, x9
    ldrb w2, [x16, #-1]
    add w8, w8, w2
    lsl w8, w8, #4
    mov w24, w8    // a
    mov w13, #5
    mul w22, w22, w13
    add w22, w22, #32
    asr w22, w22, #6    // b
    mov w13, #5
    mul w23, w23, w13
    add w23, w23, #32
    asr w23, w23, #6    // c

    mov w5, #0    // y = 0..15
h264_pred_16x16.pl_y:
    cmp w5, #16
    b.hs h264_pred_16x16.done
// base = a + c*(y-7) + 16
    sub w9, w5, #7
    mul w9, w23, w9
    add w9, w9, w24
    add w9, w9, #16
    mov w10, #0    // x = 0..15
h264_pred_16x16.pl_x:
    cmp w10, #16
    b.hs h264_pred_16x16.pl_yn
    sub w8, w10, #7
    mul w8, w22, w8
    add w8, w8, w9
    asr w8, w8, #5
    cmp w8, #0
    b.pl h264_pred_16x16.pl_ch
    mov w8, #0
h264_pred_16x16.pl_ch:
    cmp w8, #255
    b.le h264_pred_16x16.pl_st
    mov w8, #255
h264_pred_16x16.pl_st:
    strb w8, [x19, x10]
    add w10, w10, #1
    b h264_pred_16x16.pl_x
h264_pred_16x16.pl_yn:
    add x19, x19, x21
    add w5, w5, #1
    b h264_pred_16x16.pl_y

h264_pred_16x16.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_pred_4x4(rdi=dst_4x4, esi=stride, edx=mode, ecx=avail_mask)
// avail_mask: bit0=L, bit1=T, bit2=TR, bit3=TL
h264_pred_4x4:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
// Stack locals:
// [rsp + 0..7]   = T[0..7]
// [rsp + 8..11]  = L[0..3]
// [rsp + 12]     = TL (byte)
// [rsp + 16..24] = E[0..8] = [L3,L2,L1,L0,TL,T0,T1,T2,T3]
// [rsp + 25..33] = F[0..8] = [T3,T2,T1,T0,TL,L0,L1,L2,L3]

    mov x19, x0    // dst
    sxtw x21, w1    // stride
    mov w22, w2    // mode
    mov w23, w3    // avail

// Fill T[0..7] (default 128)
    mov x8, #0x8080808080808080
    str x8, [x28]
    mov w14, #0x80808080
    str w14, [x28, #8]
    mov w14, #128
    strb w14, [x28, #12]

    tst w23, #0x2
    b.eq h264_pred_4x4.load_l
    mov x4, x19
    sub x4, x4, x21
    ldr w8, [x4]
    str w8, [x28]
    tst w23, #0x4
    b.eq h264_pred_4x4.rep_tr
    ldr w8, [x4, #4]
    str w8, [x28, #4]
    b h264_pred_4x4.load_l
h264_pred_4x4.rep_tr:
    ldrb w8, [x28, #3]
    mov w13, #0x1010101
    mul w8, w8, w13
    str w8, [x28, #4]

h264_pred_4x4.load_l:
    tst w23, #0x1
    b.eq h264_pred_4x4.load_tl
    mov x4, x19
    ldrb w14, [x4, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #8]
    add x4, x4, x21
    ldrb w14, [x4, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #9]
    add x4, x4, x21
    ldrb w14, [x4, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #10]
    add x4, x4, x21
    ldrb w14, [x4, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #11]

h264_pred_4x4.load_tl:
    tst w23, #0x8
    b.eq h264_pred_4x4.build_ef
    mov x4, x19
    sub x4, x4, x21
    ldrb w14, [x4, #-1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #12]

h264_pred_4x4.build_ef:
// E[0..8] = [L3,L2,L1,L0,TL,T0,T1,T2,T3]
    ldrb w14, [x28, #11]
    bfi x8, x14, #0, #8
    strb w8, [x28, #16]
    ldrb w14, [x28, #10]
    bfi x8, x14, #0, #8
    strb w8, [x28, #17]
    ldrb w14, [x28, #9]
    bfi x8, x14, #0, #8
    strb w8, [x28, #18]
    ldrb w14, [x28, #8]
    bfi x8, x14, #0, #8
    strb w8, [x28, #19]
    ldrb w14, [x28, #12]
    bfi x8, x14, #0, #8
    strb w8, [x28, #20]
    ldr w8, [x28]
    str w8, [x28, #21]

// Dispatch mode 0..8
    cbz w22, h264_pred_4x4.m0_v
    cmp w22, #1
    b.eq h264_pred_4x4.m1_h
    cmp w22, #2
    b.eq h264_pred_4x4.m2_dc
    cmp w22, #3
    b.eq h264_pred_4x4.m3_ddl
    cmp w22, #4
    b.eq h264_pred_4x4.m4_ddr
    cmp w22, #5
    b.eq h264_pred_4x4.m5_vr
    cmp w22, #6
    b.eq h264_pred_4x4.m6_hd
    cmp w22, #7
    b.eq h264_pred_4x4.m7_vl
    cmp w22, #8
    b.eq h264_pred_4x4.m8_hu
    b h264_pred_4x4.m2_dc

h264_pred_4x4.m0_v:
    ldr w8, [x28]
    str w8, [x19]
    add x4, x19, x21
    str w8, [x4]
    add x4, x4, x21
    str w8, [x4]
    add x4, x4, x21
    str w8, [x4]
    b h264_pred_4x4.done

h264_pred_4x4.m1_h:
    mov x4, x19
    mov w3, #0
h264_pred_4x4.m1_l:
    cmp w3, #4
    b.hs h264_pred_4x4.done
    add x16, x28, x3
    ldrb w8, [x16, #8]
    mov w13, #0x1010101
    mul w8, w8, w13
    str w8, [x4]
    add x4, x4, x21
    add w3, w3, #1
    b h264_pred_4x4.m1_l

h264_pred_4x4.m2_dc:
    mov w8, #0
    mov w3, w23
    and w3, w3, #0x3
    tst w3, #0x2
    b.eq h264_pred_4x4.dc_l
    ldrb w2, [x28]
    add w8, w8, w2
    ldrb w2, [x28, #1]
    add w8, w8, w2
    ldrb w2, [x28, #2]
    add w8, w8, w2
    ldrb w2, [x28, #3]
    add w8, w8, w2
h264_pred_4x4.dc_l:
    tst w3, #0x1
    b.eq h264_pred_4x4.dc_div
    ldrb w2, [x28, #8]
    add w8, w8, w2
    ldrb w2, [x28, #9]
    add w8, w8, w2
    ldrb w2, [x28, #10]
    add w8, w8, w2
    ldrb w2, [x28, #11]
    add w8, w8, w2
h264_pred_4x4.dc_div:
    cmp w3, #3
    b.eq h264_pred_4x4.dc_8
    cbz w3, h264_pred_4x4.dc_128
    add w8, w8, #2
    lsr w8, w8, #2
    b h264_pred_4x4.dc_fill
h264_pred_4x4.dc_8:
    add w8, w8, #4
    lsr w8, w8, #3
    b h264_pred_4x4.dc_fill
h264_pred_4x4.dc_128:
    mov w8, #128
h264_pred_4x4.dc_fill:
    mov w13, #0x1010101
    mul w8, w8, w13
    str w8, [x19]
    add x4, x19, x21
    str w8, [x4]
    add x4, x4, x21
    str w8, [x4]
    add x4, x4, x21
    str w8, [x4]
    b h264_pred_4x4.done

h264_pred_4x4.m3_ddl:
    mov x4, x19
    mov w5, #0    // y
h264_pred_4x4.m3_y:
    cmp w5, #4
    b.hs h264_pred_4x4.done
    mov w9, #0    // x
h264_pred_4x4.m3_x:
    cmp w9, #4
    b.hs h264_pred_4x4.m3_yn
    add w3, w5, w9
    cmp w3, #6
    b.eq h264_pred_4x4.m3_last
    ldrb w8, [x28, x3]
    add x16, x28, x3
    ldrb w2, [x16, #1]
    lsl w2, w2, #1
    add w8, w8, w2
    add x16, x28, x3
    ldrb w2, [x16, #2]
    add w8, w8, w2
    add w8, w8, #2
    lsr w8, w8, #2
    b h264_pred_4x4.m3_st
h264_pred_4x4.m3_last:
    ldrb w8, [x28, #6]
    ldrb w2, [x28, #7]
    mov w13, #3
    mul w2, w2, w13
    add w8, w8, w2
    add w8, w8, #2
    lsr w8, w8, #2
h264_pred_4x4.m3_st:
    strb w8, [x4, x9]
    add w9, w9, #1
    b h264_pred_4x4.m3_x
h264_pred_4x4.m3_yn:
    add x4, x4, x21
    add w5, w5, #1
    b h264_pred_4x4.m3_y

h264_pred_4x4.m4_ddr:
    mov x4, x19
    mov w5, #0
h264_pred_4x4.m4_y:
    cmp w5, #4
    b.hs h264_pred_4x4.done
    mov w9, #0
h264_pred_4x4.m4_x:
    cmp w9, #4
    b.hs h264_pred_4x4.m4_yn
    add w3, w9, #4
    sub w3, w3, w5    // idx = 4 + x - y
    add x16, x28, x3
    ldrb w8, [x16, #15]
    add x16, x28, x3
    ldrb w2, [x16, #16]
    lsl w2, w2, #1
    add w8, w8, w2
    add x16, x28, x3
    ldrb w2, [x16, #17]
    add w8, w8, w2
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x4, x9]
    add w9, w9, #1
    b h264_pred_4x4.m4_x
h264_pred_4x4.m4_yn:
    add x4, x4, x21
    add w5, w5, #1
    b h264_pred_4x4.m4_y

h264_pred_4x4.m5_vr:
    mov x4, x19
    mov w5, #0
h264_pred_4x4.m5_y:
    cmp w5, #4
    b.hs h264_pred_4x4.done
    mov w9, #0
h264_pred_4x4.m5_x:
    cmp w9, #4
    b.hs h264_pred_4x4.m5_yn
    lsl w3, w9, #1
    sub w3, w3, w5    // zVR = 2*x - y
    cmp w3, #0
    b.mi h264_pred_4x4.m5_neg
    tst w3, #0x1
    b.ne h264_pred_4x4.m5_odd
    asr w3, w3, #1
    add w3, w3, #4
    add x16, x28, x3
    ldrb w8, [x16, #16]
    add x16, x28, x3
    ldrb w2, [x16, #17]
    add w8, w8, w2
    add w8, w8, #1
    lsr w8, w8, #1
    b h264_pred_4x4.m5_st
h264_pred_4x4.m5_odd:
    sub w3, w3, #1
    asr w3, w3, #1
    add w3, w3, #4
    b h264_pred_4x4.m5_3tap
h264_pred_4x4.m5_neg:
    add w3, w3, #4
h264_pred_4x4.m5_3tap:
    add x16, x28, x3
    ldrb w8, [x16, #16]
    add x16, x28, x3
    ldrb w2, [x16, #17]
    lsl w2, w2, #1
    add w8, w8, w2
    add x16, x28, x3
    ldrb w2, [x16, #18]
    add w8, w8, w2
    add w8, w8, #2
    lsr w8, w8, #2
h264_pred_4x4.m5_st:
    strb w8, [x4, x9]
    add w9, w9, #1
    b h264_pred_4x4.m5_x
h264_pred_4x4.m5_yn:
    add x4, x4, x21
    add w5, w5, #1
    b h264_pred_4x4.m5_y

h264_pred_4x4.m6_hd:
// Build F[0..8] = [T3,T2,T1,T0,TL,L0,L1,L2,L3]
    ldrb w14, [x28, #3]
    bfi x8, x14, #0, #8
    strb w8, [x28, #25]
    ldrb w14, [x28, #2]
    bfi x8, x14, #0, #8
    strb w8, [x28, #26]
    ldrb w14, [x28, #1]
    bfi x8, x14, #0, #8
    strb w8, [x28, #27]
    ldrb w14, [x28]
    bfi x8, x14, #0, #8
    strb w8, [x28, #28]
    ldrb w14, [x28, #12]
    bfi x8, x14, #0, #8
    strb w8, [x28, #29]
    ldr w8, [x28, #8]
    str w8, [x28, #30]

    mov x4, x19
    mov w5, #0
h264_pred_4x4.m6_y:
    cmp w5, #4
    b.hs h264_pred_4x4.done
    mov w9, #0
h264_pred_4x4.m6_x:
    cmp w9, #4
    b.hs h264_pred_4x4.m6_yn
    lsl w3, w5, #1
    sub w3, w3, w9    // zHD = 2*y - x
    cmp w3, #0
    b.mi h264_pred_4x4.m6_neg
    tst w3, #0x1
    b.ne h264_pred_4x4.m6_odd
    asr w3, w3, #1
    add w3, w3, #4
    add x16, x28, x3
    ldrb w8, [x16, #25]
    add x16, x28, x3
    ldrb w2, [x16, #26]
    add w8, w8, w2
    add w8, w8, #1
    lsr w8, w8, #1
    b h264_pred_4x4.m6_st
h264_pred_4x4.m6_odd:
    sub w3, w3, #1
    asr w3, w3, #1
    add w3, w3, #4
    b h264_pred_4x4.m6_3tap
h264_pred_4x4.m6_neg:
    add w3, w3, #4
h264_pred_4x4.m6_3tap:
    add x16, x28, x3
    ldrb w8, [x16, #25]
    add x16, x28, x3
    ldrb w2, [x16, #26]
    lsl w2, w2, #1
    add w8, w8, w2
    add x16, x28, x3
    ldrb w2, [x16, #27]
    add w8, w8, w2
    add w8, w8, #2
    lsr w8, w8, #2
h264_pred_4x4.m6_st:
    strb w8, [x4, x9]
    add w9, w9, #1
    b h264_pred_4x4.m6_x
h264_pred_4x4.m6_yn:
    add x4, x4, x21
    add w5, w5, #1
    b h264_pred_4x4.m6_y

h264_pred_4x4.m7_vl:
    mov x4, x19
    mov w5, #0
h264_pred_4x4.m7_y:
    cmp w5, #4
    b.hs h264_pred_4x4.done
    mov w9, #0
h264_pred_4x4.m7_x:
    cmp w9, #4
    b.hs h264_pred_4x4.m7_yn
    mov w3, w5
    lsr w3, w3, #1
    add w3, w3, w9    // k = x + (y >> 1)
    tst w5, #0x1
    b.ne h264_pred_4x4.m7_odd
    ldrb w8, [x28, x3]
    add x16, x28, x3
    ldrb w2, [x16, #1]
    add w8, w8, w2
    add w8, w8, #1
    lsr w8, w8, #1
    b h264_pred_4x4.m7_st
h264_pred_4x4.m7_odd:
    ldrb w8, [x28, x3]
    add x16, x28, x3
    ldrb w2, [x16, #1]
    lsl w2, w2, #1
    add w8, w8, w2
    add x16, x28, x3
    ldrb w2, [x16, #2]
    add w8, w8, w2
    add w8, w8, #2
    lsr w8, w8, #2
h264_pred_4x4.m7_st:
    strb w8, [x4, x9]
    add w9, w9, #1
    b h264_pred_4x4.m7_x
h264_pred_4x4.m7_yn:
    add x4, x4, x21
    add w5, w5, #1
    b h264_pred_4x4.m7_y

h264_pred_4x4.m8_hu:
    mov x4, x19
    mov w5, #0
h264_pred_4x4.m8_y:
    cmp w5, #4
    b.hs h264_pred_4x4.done
    mov w9, #0
h264_pred_4x4.m8_x:
    cmp w9, #4
    b.hs h264_pred_4x4.m8_yn
    add w3, w9, w5, lsl #1    // zHU = x + 2*y
    cmp w3, #5
    b.eq h264_pred_4x4.m8_5
    b.hi h264_pred_4x4.m8_gt5
    mov w2, w3
    lsr w3, w3, #1
    tst w2, #0x1
    b.ne h264_pred_4x4.m8_odd
    add x16, x28, x3
    ldrb w8, [x16, #8]
    add x16, x28, x3
    ldrb w2, [x16, #9]
    add w8, w8, w2
    add w8, w8, #1
    lsr w8, w8, #1
    b h264_pred_4x4.m8_st
h264_pred_4x4.m8_odd:
    add x16, x28, x3
    ldrb w8, [x16, #8]
    add x16, x28, x3
    ldrb w2, [x16, #9]
    lsl w2, w2, #1
    add w8, w8, w2
    add x16, x28, x3
    ldrb w2, [x16, #10]
    add w8, w8, w2
    add w8, w8, #2
    lsr w8, w8, #2
    b h264_pred_4x4.m8_st
h264_pred_4x4.m8_5:
    ldrb w8, [x28, #10]
    ldrb w2, [x28, #11]
    mov w13, #3
    mul w2, w2, w13
    add w8, w8, w2
    add w8, w8, #2
    lsr w8, w8, #2
    b h264_pred_4x4.m8_st
h264_pred_4x4.m8_gt5:
    ldrb w8, [x28, #11]
h264_pred_4x4.m8_st:
    strb w8, [x4, x9]
    add w9, w9, #1
    b h264_pred_4x4.m8_x
h264_pred_4x4.m8_yn:
    add x4, x4, x21
    add w5, w5, #1
    b h264_pred_4x4.m8_y

h264_pred_4x4.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: h264_pred_chroma8x8(rdi=dst_uv, esi=stride, edx=mode, ecx=avail_mask)
// Modes: 0=DC, 1=H, 2=V, 3=Plane
h264_pred_chroma8x8:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    sxtw x21, w1
    cbz w2, h264_pred_chroma8x8.c_dc
    cmp w2, #1
    b.eq h264_pred_chroma8x8.c_h
    cmp w2, #2
    b.eq h264_pred_chroma8x8.c_v
    cmp w2, #3
    b.eq h264_pred_chroma8x8.c_plane
    b h264_pred_chroma8x8.c_dc

h264_pred_chroma8x8.c_v:
    tst w3, #0x2
    b.eq h264_pred_chroma8x8.c_128
    mov x4, x19
    sub x4, x4, x21
    ldr x8, [x4]
    mov w5, #0
h264_pred_chroma8x8.cv_l:
    cmp w5, #8
    b.hs h264_pred_chroma8x8.done
    str x8, [x19]
    add x19, x19, x21
    add w5, w5, #1
    b h264_pred_chroma8x8.cv_l

h264_pred_chroma8x8.c_h:
    tst w3, #0x1
    b.eq h264_pred_chroma8x8.c_128
    mov w5, #0
h264_pred_chroma8x8.ch_l:
    cmp w5, #8
    b.hs h264_pred_chroma8x8.done
    ldrb w8, [x19, #-1]
    mov x2, #0x101010101010101
    mul x8, x2, x8
    str x8, [x19]
    add x19, x19, x21
    add w5, w5, #1
    b h264_pred_chroma8x8.ch_l

h264_pred_chroma8x8.c_128:
    mov x8, #0x8080808080808080
    mov w5, #0
h264_pred_chroma8x8.c128_l:
    cmp w5, #8
    b.hs h264_pred_chroma8x8.done
    str x8, [x19]
    add x19, x19, x21
    add w5, w5, #1
    b h264_pred_chroma8x8.c128_l

h264_pred_chroma8x8.c_dc:
// Compute 4 sums: sT0 (T[0..3]), sT1 (T[4..7]), sL0 (L[0..3]), sL1 (L[4..7])
    mov w4, #0    // sT0
    mov w5, #0    // sT1
    mov w9, #0    // sL0
    mov w10, #0    // sL1
    tst w3, #0x2
    b.eq h264_pred_chroma8x8.cdc_l
    mov x22, x19
    sub x22, x22, x21
    mov w23, #0
h264_pred_chroma8x8.cdc_t0:
    cmp w23, #4
    b.hs h264_pred_chroma8x8.cdc_l
    ldrb w8, [x22, x23]
    add w4, w4, w8
    add x16, x22, x23
    ldrb w8, [x16, #4]
    add w5, w5, w8
    add w23, w23, #1
    b h264_pred_chroma8x8.cdc_t0
h264_pred_chroma8x8.cdc_l:
    tst w3, #0x1
    b.eq h264_pred_chroma8x8.cdc_q
    mov x22, x19
    mov w23, #0
h264_pred_chroma8x8.cdc_l0:
    cmp w23, #4
    b.hs h264_pred_chroma8x8.cdc_l1_init
    ldrb w8, [x22, #-1]
    add w9, w9, w8
    add x22, x22, x21
    add w23, w23, #1
    b h264_pred_chroma8x8.cdc_l0
h264_pred_chroma8x8.cdc_l1_init:
    mov w23, #0
h264_pred_chroma8x8.cdc_l1:
    cmp w23, #4
    b.hs h264_pred_chroma8x8.cdc_q
    ldrb w8, [x22, #-1]
    add w10, w10, w8
    add x22, x22, x21
    add w23, w23, #1
    b h264_pred_chroma8x8.cdc_l1

h264_pred_chroma8x8.cdc_q:
// Q00 -> r13d, Q10 -> r14d, Q01 -> r15d, Q11 -> eax
    mov w2, w3
    and w2, w2, #0x3
    cmp w2, #3
    b.eq h264_pred_chroma8x8.cdc_both
    cmp w2, #2
    b.eq h264_pred_chroma8x8.cdc_tonly
    cmp w2, #1
    b.eq h264_pred_chroma8x8.cdc_lonly
    b h264_pred_chroma8x8.c_128

h264_pred_chroma8x8.cdc_both:
    add w22, w4, w9
    add w22, w22, #4
    lsr w22, w22, #3
    add w23, w5, #2
    lsr w23, w23, #2
    add w24, w10, #2
    lsr w24, w24, #2
    add w8, w5, w10
    add w8, w8, #4
    lsr w8, w8, #3
    b h264_pred_chroma8x8.cdc_fill
h264_pred_chroma8x8.cdc_tonly:
    add w22, w4, #2
    lsr w22, w22, #2
    add w23, w5, #2
    lsr w23, w23, #2
    mov w24, w22
    mov w8, w23
    b h264_pred_chroma8x8.cdc_fill
h264_pred_chroma8x8.cdc_lonly:
    add w22, w9, #2
    lsr w22, w22, #2
    mov w23, w22
    add w24, w10, #2
    lsr w24, w24, #2
    mov w8, w24

h264_pred_chroma8x8.cdc_fill:
    mov w13, #0x1010101
    mul w22, w22, w13
    mov w13, #0x1010101
    mul w23, w23, w13
    mov w13, #0x1010101
    mul w24, w24, w13
    mov w13, #0x1010101
    mul w8, w8, w13
    mov w3, #0
h264_pred_chroma8x8.cdc_r0:
    cmp w3, #4
    b.hs h264_pred_chroma8x8.cdc_r1_init
    str w22, [x19]
    str w23, [x19, #4]
    add x19, x19, x21
    add w3, w3, #1
    b h264_pred_chroma8x8.cdc_r0
h264_pred_chroma8x8.cdc_r1_init:
    mov w3, #0
h264_pred_chroma8x8.cdc_r1:
    cmp w3, #4
    b.hs h264_pred_chroma8x8.done
    str w24, [x19]
    str w8, [x19, #4]
    add x19, x19, x21
    add w3, w3, #1
    b h264_pred_chroma8x8.cdc_r1

h264_pred_chroma8x8.c_plane:
    mov w8, w3
    and w8, w8, #0x3
    cmp w8, #3
    b.ne h264_pred_chroma8x8.c_dc
    mov x4, x19
    sub x4, x4, x21    // top row
    mov w22, #0    // H
    mov w5, #0
h264_pred_chroma8x8.cpl_h:
    cmp w5, #4
    b.hs h264_pred_chroma8x8.cpl_v_init
    add x16, x4, x5
    ldrb w8, [x16, #4]
    mov w9, #2
    sub x9, x9, x5    // -1 when r9=3 -> TL!
    ldrb w2, [x4, x9]
    sub w8, w8, w2
    add w10, w5, #1
    mul w8, w10, w8
    add w22, w22, w8
    add w5, w5, #1
    b h264_pred_chroma8x8.cpl_h
h264_pred_chroma8x8.cpl_v_init:
    mov w23, #0    // V
    mov w5, #0
h264_pred_chroma8x8.cpl_v:
    cmp w5, #4
    b.hs h264_pred_chroma8x8.cpl_fill
    add x8, x5, #4
    mul x8, x21, x8
    add x16, x19, x8
    ldrb w8, [x16, #-1]
    mov w9, #2
    sub x9, x9, x5
    mul x9, x21, x9
    add x16, x19, x9
    ldrb w2, [x16, #-1]
    sub w8, w8, w2
    add w10, w5, #1
    mul w8, w10, w8
    add w23, w23, w8
    add w5, w5, #1
    b h264_pred_chroma8x8.cpl_v
h264_pred_chroma8x8.cpl_fill:
    ldrb w8, [x4, #7]
    mov x13, #7
    mul x9, x21, x13
    add x16, x19, x9
    ldrb w2, [x16, #-1]
    add w8, w8, w2
    lsl w8, w8, #4
    mov w24, w8    // a
    mov w13, #17
    mul w22, w22, w13
    add w22, w22, #16
    asr w22, w22, #5    // b
    mov w13, #17
    mul w23, w23, w13
    add w23, w23, #16
    asr w23, w23, #5    // c
    mov w5, #0
h264_pred_chroma8x8.cpl_y:
    cmp w5, #8
    b.hs h264_pred_chroma8x8.done
    sub w9, w5, #3
    mul w9, w23, w9
    add w9, w9, w24
    add w9, w9, #16
    mov w10, #0
h264_pred_chroma8x8.cpl_x:
    cmp w10, #8
    b.hs h264_pred_chroma8x8.cpl_yn
    sub w8, w10, #3
    mul w8, w22, w8
    add w8, w8, w9
    asr w8, w8, #5
    cmp w8, #0
    b.pl h264_pred_chroma8x8.cpl_ch
    mov w8, #0
h264_pred_chroma8x8.cpl_ch:
    cmp w8, #255
    b.le h264_pred_chroma8x8.cpl_st
    mov w8, #255
h264_pred_chroma8x8.cpl_st:
    strb w8, [x19, x10]
    add w10, w10, #1
    b h264_pred_chroma8x8.cpl_x
h264_pred_chroma8x8.cpl_yn:
    add x19, x19, x21
    add w5, w5, #1
    b h264_pred_chroma8x8.cpl_y

h264_pred_chroma8x8.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Neighbor Lookups (nC, i4_mode, MV)
// ============================================================================

// Internal: h264_get_nc_y(rdi=ctx, esi=bx, edx=by) -> eax (nC)
h264_get_nc_y:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x4, [x19, #312]    // mov r8, [rbx + H_CUR_MB_PTR]
    ldr w5, [x19, #1188]    // mov r9d, [rbx + H_MB_AVAIL]
    mov w9, #0    // nA
    mov w10, #0    // nB
    mov w3, #0    // flags: bit0=hasA, bit1=hasB

// Left neighbor A: (bx-1, by)
    cbnz w1, h264_get_nc_y.a_cur
    tst w5, #0x1
    b.eq h264_get_nc_y.chk_b
    sub x8, x4, #512    // lea rax, [r8 - MBI_SIZE]
    mov w9, w2
    lsl w9, w9, #2
    add w9, w9, #3
    add x16, x8, x9    // movzx r10d, byte [rax + MBI_NZ_Y + r10]
    ldrb w9, [x16, #8]
    orr w3, w3, #0x1
    b h264_get_nc_y.chk_b
h264_get_nc_y.a_cur:
    mov w9, w2
    lsl w9, w9, #2
    add w9, w9, w1
    sub w9, w9, #1
    add x16, x4, x9    // movzx r10d, byte [r8 + MBI_NZ_Y + r10]
    ldrb w9, [x16, #8]
    orr w3, w3, #0x1

h264_get_nc_y.chk_b:
// Top neighbor B: (bx, by-1)
    cbnz w2, h264_get_nc_y.b_cur
    tst w5, #0x2
    b.eq h264_get_nc_y.calc
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x0, x4
    sub x0, x0, x8
    add x16, x0, x1    // movzx r11d, byte [rdi + MBI_NZ_Y + 12 + rsi]
    ldrb w10, [x16, #20]
    orr w3, w3, #0x2
    b h264_get_nc_y.calc
h264_get_nc_y.b_cur:
    sub w8, w2, #1
    lsl w8, w8, #2
    add w8, w8, w1
    add x16, x4, x8    // movzx r11d, byte [r8 + MBI_NZ_Y + rax]
    ldrb w10, [x16, #8]
    orr w3, w3, #0x2

h264_get_nc_y.calc:
    cmp w3, #3
    b.eq h264_get_nc_y.both
    cmp w3, #1
    b.eq h264_get_nc_y.only_a
    cmp w3, #2
    b.eq h264_get_nc_y.only_b
    mov w8, #0
    ldr x19, [x28], #8
    return
h264_get_nc_y.both:
    add w8, w9, w10
    add w8, w8, #1
    lsr w8, w8, #1
    ldr x19, [x28], #8
    return
h264_get_nc_y.only_a:
    mov w8, w9
    ldr x19, [x28], #8
    return
h264_get_nc_y.only_b:
    mov w8, w10
    ldr x19, [x28], #8
    return

// Internal: h264_get_nc_uv(rdi=ctx, esi=cx(0..1), edx=cy(0..1), ecx=plane_off(0=Cb, 4=Cr)) -> eax (nC)
h264_get_nc_uv:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x4, [x19, #312]    // mov r8, [rbx + H_CUR_MB_PTR]
    ldr w5, [x19, #1188]    // mov r9d, [rbx + H_MB_AVAIL]
    mov w9, #0    // nA
    mov w10, #0    // nB
    mov w8, #0    // flags

// Left A
    cbnz w1, h264_get_nc_uv.a_cur
    tst w5, #0x1
    b.eq h264_get_nc_uv.chk_b
    sub x0, x4, #512    // lea rdi, [r8 - MBI_SIZE]
    lsl w9, w2, #1
    add w9, w9, #1
    add w9, w9, w3
    add x16, x0, x9    // movzx r10d, byte [rdi + MBI_NZ_UV + r10]
    ldrb w9, [x16, #24]
    orr w8, w8, #0x1
    b h264_get_nc_uv.chk_b
h264_get_nc_uv.a_cur:
    lsl w9, w2, #1
    add w9, w9, w3
    add x16, x4, x9    // movzx r10d, byte [r8 + MBI_NZ_UV + r10]
    ldrb w9, [x16, #24]
    orr w8, w8, #0x1

h264_get_nc_uv.chk_b:
// Top B
    cbnz w2, h264_get_nc_uv.b_cur
    tst w5, #0x2
    b.eq h264_get_nc_uv.calc
    ldr w10, [x19, #56]    // mov r11d, [rbx + H_MB_W]
    lsl x10, x10, #9    // shl r11, MBI_SHIFT
    mov x0, x4
    sub x0, x0, x10
    add w10, w1, #2
    add w10, w10, w3
    add x16, x0, x10    // movzx r11d, byte [rdi + MBI_NZ_UV + r11]
    ldrb w10, [x16, #24]
    orr w8, w8, #0x2
    b h264_get_nc_uv.calc
h264_get_nc_uv.b_cur:
    add w10, w1, w3
    add x16, x4, x10    // movzx r11d, byte [r8 + MBI_NZ_UV + r11]
    ldrb w10, [x16, #24]
    orr w8, w8, #0x2

h264_get_nc_uv.calc:
    cmp w8, #3
    b.eq h264_get_nc_uv.both
    cmp w8, #1
    b.eq h264_get_nc_uv.only_a
    cmp w8, #2
    b.eq h264_get_nc_uv.only_b
    mov w8, #0
    ldr x19, [x28], #8
    return
h264_get_nc_uv.both:
    add w8, w9, w10
    add w8, w8, #1
    lsr w8, w8, #1
    ldr x19, [x28], #8
    return
h264_get_nc_uv.only_a:
    mov w8, w9
    ldr x19, [x28], #8
    return
h264_get_nc_uv.only_b:
    mov w8, w10
    ldr x19, [x28], #8
    return

// Internal: h264_get_i4_pred_mode(rdi=ctx, esi=bx, edx=by) -> eax (mostProbableMode 0..8)
h264_get_i4_pred_mode:
    ldr x4, [x0, #312]    // mov r8, [rdi + H_CUR_MB_PTR]
    ldr w5, [x0, #1188]    // mov r9d, [rdi + H_MB_AVAIL]
// If either A or B unavailable -> return 2 (DC)
// Left A
    cbnz w1, h264_get_i4_pred_mode.a_cur
    tst w5, #0x1
    b.eq h264_get_i4_pred_mode.ret_dc
    sub x8, x4, #512    // lea rax, [r8 - MBI_SIZE]
    // cmp dword [rdi + H_CONSTRAINED_INTRA], 0
    ldr w14, [x0, #116]
    cbz w14, h264_get_i4_pred_mode.a_ok
    // cmp byte [rax + MBI_IS_INTRA], 0
    ldrb w14, [x8, #6]
    cbz w14, h264_get_i4_pred_mode.ret_dc
h264_get_i4_pred_mode.a_ok:
    mov w9, w2
    lsl w9, w9, #2
    add w9, w9, #3
    add x16, x8, x9    // movzx r10d, byte [rax + MBI_I4_MODE + r10]
    ldrb w9, [x16, #32]
    b h264_get_i4_pred_mode.chk_b
h264_get_i4_pred_mode.a_cur:
    mov w9, w2
    lsl w9, w9, #2
    add w9, w9, w1
    sub w9, w9, #1
    add x16, x4, x9    // movzx r10d, byte [r8 + MBI_I4_MODE + r10]
    ldrb w9, [x16, #32]

h264_get_i4_pred_mode.chk_b:
    cbnz w2, h264_get_i4_pred_mode.b_cur
    tst w5, #0x2
    b.eq h264_get_i4_pred_mode.ret_dc
    ldr w8, [x0, #56]    // mov eax, [rdi + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x3, x4
    sub x3, x3, x8
    // cmp dword [rdi + H_CONSTRAINED_INTRA], 0
    ldr w14, [x0, #116]
    cbz w14, h264_get_i4_pred_mode.b_ok
    // cmp byte [rcx + MBI_IS_INTRA], 0
    ldrb w14, [x3, #6]
    cbz w14, h264_get_i4_pred_mode.ret_dc
h264_get_i4_pred_mode.b_ok:
    add x16, x3, x1    // movzx r11d, byte [rcx + MBI_I4_MODE + 12 + rsi]
    ldrb w10, [x16, #44]
    b h264_get_i4_pred_mode.min_ab
h264_get_i4_pred_mode.b_cur:
    sub w8, w2, #1
    lsl w8, w8, #2
    add w8, w8, w1
    add x16, x4, x8    // movzx r11d, byte [r8 + MBI_I4_MODE + rax]
    ldrb w10, [x16, #32]

h264_get_i4_pred_mode.min_ab:
    mov w8, w9
    cmp w8, w10
    b.le h264_get_i4_pred_mode.done
    mov w8, w10
h264_get_i4_pred_mode.done:
    return
h264_get_i4_pred_mode.ret_dc:
    mov w8, #2
    return

// Internal: h264_get_nb_mv(rdi=ctx, esi=nb_bx, edx=nb_by)
// -> eax = packed mv (lo16=mvx, hi16=mvy), edx = ref_idx (-1 if intra/unavail), ecx = avail (0/1)
// nb_bx in -1..4, nb_by in -1..3
h264_get_nb_mv:
    ldr x4, [x0, #312]    // mov r8, [rdi + H_CUR_MB_PTR]
    ldr w5, [x0, #1188]    // mov r9d, [rdi + H_MB_AVAIL]
// Determine target MB and subblock (sbx, sby)
    cmp w2, #0
    b.mi h264_get_nb_mv.row_top
    cmp w1, #0
    b.mi h264_get_nb_mv.col_left
    cmp w1, #4
    b.hs h264_get_nb_mv.unavail
// Inside current MB: must already be decoded (check H_MB_DECMASK / H_MB_DECMASK1)
    mov w8, w2
    lsl w8, w8, #2
    add w8, w8, w1
    // cmp dword [rdi + H_CUR_MV_LIST], 0
    ldr w14, [x0, #3412]
    cbnz w14, h264_get_nb_mv.cur_l1
    add x16, x0, #1184    // bt dword [rdi + H_MB_DECMASK], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_get_nb_mv.unavail
    mov x9, x4
    b h264_get_nb_mv.fetch
h264_get_nb_mv.cur_l1:
    add x16, x0, #3416    // bt dword [rdi + H_MB_DECMASK1], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_get_nb_mv.unavail
    mov x9, x4
    b h264_get_nb_mv.fetch

h264_get_nb_mv.col_left:
    tst w5, #0x1
    b.eq h264_get_nb_mv.unavail
    sub x9, x4, #512    // lea r10, [r8 - MBI_SIZE]
    mov w8, w2
    lsl w8, w8, #2
    add w8, w8, #3
    b h264_get_nb_mv.fetch

h264_get_nb_mv.row_top:
    ldr w10, [x0, #56]    // mov r11d, [rdi + H_MB_W]
    lsl x10, x10, #9    // shl r11, MBI_SHIFT
    cmp w1, #0
    b.mi h264_get_nb_mv.top_left
    cmp w1, #4
    b.hs h264_get_nb_mv.top_right
    tst w5, #0x2
    b.eq h264_get_nb_mv.unavail
    mov x9, x4
    sub x9, x9, x10
    add w8, w1, #12
    b h264_get_nb_mv.fetch

h264_get_nb_mv.top_left:
    tst w5, #0x8
    b.eq h264_get_nb_mv.unavail
    mov x9, x4
    sub x9, x9, x10
    sub x9, x9, #512    // sub r10, MBI_SIZE
    mov w8, #15
    b h264_get_nb_mv.fetch

h264_get_nb_mv.top_right:
    tst w5, #0x4
    b.eq h264_get_nb_mv.unavail
    mov x9, x4
    sub x9, x9, x10
    add x9, x9, #512    // add r10, MBI_SIZE
    mov w8, #12

h264_get_nb_mv.fetch:
    // cmp dword [rdi + H_CUR_MV_LIST], 0
    ldr w14, [x0, #3412]
    cbnz w14, h264_get_nb_mv.fetch_l1
    add x16, x9, x8    // movsx edx, byte [r10 + MBI_REF + rax]
    ldrsb w2, [x16, #112]
    add x16, x9, x8, lsl #2    // mov eax, [r10 + MBI_MV + rax*4]
    ldr w8, [x16, #48]
    mov w3, #1
    return
h264_get_nb_mv.fetch_l1:
    add x16, x9, x8    // movsx edx, byte [r10 + MBI_REF1 + rax]
    ldrsb w2, [x16, #192]
    add x16, x9, x8, lsl #2    // mov eax, [r10 + MBI_MV1 + rax*4]
    ldr w8, [x16, #128]
    mov w3, #1
    return

h264_get_nb_mv.unavail:
    mov w8, #0
    mov w2, #-1
    mov w3, #0
    return

// Internal: median3(edi=a, esi=b, edx=c) -> eax
h264_median3:
    cmp w0, w1
    b.le h264_median3.ab
    mov w12, w0
    mov w0, w1
    mov w1, w12
h264_median3.ab:
    cmp w1, w2
    b.le h264_median3.done
    mov w1, w2
    cmp w0, w1
    b.le h264_median3.done
    mov w1, w0
h264_median3.done:
    mov w8, w1
    return

// Internal: h264_predict_mv(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=cur_ref, r9d=dir_mode)
// dir_mode: 0=normal median, 1=16x8_top(B), 2=16x8_bot(A), 3=8x16_left(A), 4=8x16_right(C)
// -> eax = packed mvp (lo16=mvpx, hi16=mvpy)
h264_predict_mv:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// Locals:
// [rsp+0]  = mvA, [rsp+4]  = refA, [rsp+8]  = avA
// [rsp+12] = mvB, [rsp+16] = refB, [rsp+20] = avB
// [rsp+24] = mvC, [rsp+28] = refC, [rsp+32] = avC
// [rsp+36] = cur_ref, [rsp+40] = dir_mode

    mov x19, x0
    mov w21, w1    // bx
    mov w22, w2    // by
    mov w23, w3    // bw
    str w4, [x28, #36]
    str w5, [x28, #40]

// Fetch A = (bx-1, by)
    mov x0, x19
    sub w1, w21, #1
    mov w2, w22
    call h264_get_nb_mv
    str w8, [x28]
    str w2, [x28, #4]
    str w3, [x28, #8]

// Fetch B = (bx, by-1)
    mov x0, x19
    mov w1, w21
    sub w2, w22, #1
    call h264_get_nb_mv
    str w8, [x28, #12]
    str w2, [x28, #16]
    str w3, [x28, #20]

// Fetch C = (bx+bw, by-1); if unavailable, substitute D = (bx-1, by-1)
    mov x0, x19
    add w1, w21, w23
    sub w2, w22, #1
    call h264_get_nb_mv
    cbnz w3, h264_predict_mv.c_ok
    mov x0, x19
    sub w1, w21, #1
    sub w2, w22, #1
    call h264_get_nb_mv
h264_predict_mv.c_ok:
    str w8, [x28, #24]
    str w2, [x28, #28]
    str w3, [x28, #32]

// Directional overrides (Section 8.4.1.3.1)
    ldr w24, [x28, #36]    // cur_ref
    ldr w8, [x28, #40]    // dir_mode
    cmp w8, #1
    b.eq h264_predict_mv.dir_b
    cmp w8, #2
    b.eq h264_predict_mv.dir_a
    cmp w8, #3
    b.eq h264_predict_mv.dir_a
    cmp w8, #4
    b.eq h264_predict_mv.dir_c
    b h264_predict_mv.median_rule

h264_predict_mv.dir_b:
    ldr w14, [x28, #20]
    cbz w14, h264_predict_mv.median_rule
    ldr w14, [x28, #16]
    cmp w14, w24
    b.ne h264_predict_mv.median_rule
    ldr w8, [x28, #12]
    b h264_predict_mv.done
h264_predict_mv.dir_a:
    ldr w14, [x28, #8]
    cbz w14, h264_predict_mv.median_rule
    ldr w14, [x28, #4]
    cmp w14, w24
    b.ne h264_predict_mv.median_rule
    ldr w8, [x28]
    b h264_predict_mv.done
h264_predict_mv.dir_c:
    ldr w14, [x28, #32]
    cbz w14, h264_predict_mv.median_rule
    ldr w14, [x28, #28]
    cmp w14, w24
    b.ne h264_predict_mv.median_rule
    ldr w8, [x28, #24]
    b h264_predict_mv.done

h264_predict_mv.median_rule:
// If !avB && !avC && avA -> return mvA
    ldr w14, [x28, #20]
    cbnz w14, h264_predict_mv.chk_ref_match
    ldr w14, [x28, #32]
    cbnz w14, h264_predict_mv.chk_ref_match
    ldr w14, [x28, #8]
    cbz w14, h264_predict_mv.chk_ref_match
    ldr w8, [x28]
    b h264_predict_mv.done

h264_predict_mv.chk_ref_match:
// Count how many of A, B, C are available AND match cur_ref
    mov w3, #0    // match_cnt
    mov w2, #0    // matched_mv
    ldr w14, [x28, #8]
    cbz w14, h264_predict_mv.m_b
    ldr w14, [x28, #4]
    cmp w14, w24
    b.ne h264_predict_mv.m_b
    add w3, w3, #1
    ldr w2, [x28]
h264_predict_mv.m_b:
    ldr w14, [x28, #20]
    cbz w14, h264_predict_mv.m_c
    ldr w14, [x28, #16]
    cmp w14, w24
    b.ne h264_predict_mv.m_c
    add w3, w3, #1
    ldr w2, [x28, #12]
h264_predict_mv.m_c:
    ldr w14, [x28, #32]
    cbz w14, h264_predict_mv.m_chk
    ldr w14, [x28, #28]
    cmp w14, w24
    b.ne h264_predict_mv.m_chk
    add w3, w3, #1
    ldr w2, [x28, #24]
h264_predict_mv.m_chk:
    cmp w3, #1
    b.ne h264_predict_mv.do_median
    mov w8, w2
    b h264_predict_mv.done

h264_predict_mv.do_median:
// Median of X components
    ldrsh w0, [x28]
    ldrsh w1, [x28, #12]
    ldrsh w2, [x28, #24]
    call h264_median3
    and w21, w8, #0xffff    // mvpx in low 16
// Median of Y components
    ldrsh w0, [x28, #2]
    ldrsh w1, [x28, #14]
    ldrsh w2, [x28, #26]
    call h264_median3
    lsl w8, w8, #16
    orr w8, w8, w21

h264_predict_mv.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Motion Compensation (Quarter-Pel 6-Tap Luma & Eighth-Pel Bilinear Chroma)
// ============================================================================

// Internal: h264_mc_luma(rdi=ctx, rsi=ref_y, rdx=dst_y, ecx=dst_x, r8d=dst_y_coord,
//                        r9d=packed_wh [(ph<<8)|pw], [rsp+8]=packed_mv)
h264_mc_luma:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88
// Locals:
// [rsp+0]  = ref_y (q)
// [rsp+8]  = dst_y (q)
// [rsp+16] = pw (d), [rsp+20] = ph (d)
// [rsp+24] = ix (d), [rsp+28] = iy (d)
// [rsp+32] = fx (d), [rsp+36] = fy (d)
// [rsp+40] = pic_w (d), [rsp+44] = pic_h (d)
// [rsp+48] = y_stride (d)
// [rsp+52] = y (d), [rsp+56] = x (d)
// [rsp+60] = h_off (d), [rsp+64] = v_off (d)

    mov x19, x0
    str x1, [x28]
    str x2, [x28, #8]
    mov w8, w5
    and w8, w8, #0xff
    str w8, [x28, #16]    // pw
    mov w8, w5
    lsr w8, w8, #8
    and w8, w8, #0xff
    str w8, [x28, #20]    // ph

    ldr w8, [x19, #88]    // mov eax, [rbx + H_Y_STRIDE]
    str w8, [x28, #48]
    str w8, [x28, #40]    // pic_w = mb_w * 16
    ldr w8, [x19, #60]    // mov eax, [rbx + H_MB_H]
    lsl w8, w8, #4
    str w8, [x28, #44]    // pic_h = mb_h * 16

// Unpack MV (signed int16 mvx, int16 mvy) from [rbp + 16]
    ldrsh w8, [x20, #16]    // mvx
    mov w9, w8
    and w9, w9, #0x3
    str w9, [x28, #32]    // fx
    asr w8, w8, #2
    add w8, w8, w3
    str w8, [x28, #24]    // ix

    ldrsh w8, [x20, #18]    // mvy
    mov w9, w8
    and w9, w9, #0x3
    str w9, [x28, #36]    // fy
    asr w8, w8, #2
    add w8, w8, w4
    str w8, [x28, #28]    // iy

// 1. Extract edge-clamped (pw+5) x (ph+5) patch into ctx->H_MC_PATCH (stride 24)
    ldr w21, [x28, #20]
    add w21, w21, #5    // patch_h
    ldr w22, [x28, #16]
    add w22, w22, #5    // patch_w
    ldr w23, [x28, #40]
    sub w23, w23, #1    // max_x = pic_w - 1
    ldr w24, [x28, #44]
    sub w24, w24, #1    // max_y = pic_h - 1

    mov w4, #0    // r = 0 .. patch_h - 1
h264_mc_luma.patch_r:
    cmp w4, w21
    b.hs h264_mc_luma.patch_done
    ldr w8, [x28, #28]    // iy
    add w8, w8, w4
    sub w8, w8, #2
    cmp w8, #0
    b.pl h264_mc_luma.py_hi
    mov w8, #0
h264_mc_luma.py_hi:
    cmp w8, w24
    b.le h264_mc_luma.py_ok
    mov w8, w24
h264_mc_luma.py_ok:
    ldr w3, [x28, #48]
    mul x8, x3, x8
    ldr x15, [x28]    // ref_row ptr
    add x8, x8, x15
    mov w13, #24
    mul w9, w4, w13
    add x10, x19, x9    // lea r11, [rbx + H_MC_PATCH + r10]
    add x10, x10, #1224

    mov w5, #0    // c = 0 .. patch_w - 1
h264_mc_luma.patch_c:
    cmp w5, w22
    b.hs h264_mc_luma.patch_rn
    ldr w2, [x28, #24]    // ix
    add w2, w2, w5
    sub w2, w2, #2
    cmp w2, #0
    b.pl h264_mc_luma.px_hi
    mov w2, #0
h264_mc_luma.px_hi:
    cmp w2, w23
    b.le h264_mc_luma.px_ok
    mov w2, w23
h264_mc_luma.px_ok:
    ldrb w14, [x8, x2]
    bfi x2, x14, #0, #8
    strb w2, [x10, x5]
    add w5, w5, #1
    b h264_mc_luma.patch_c
h264_mc_luma.patch_rn:
    add w4, w4, #1
    b h264_mc_luma.patch_r

h264_mc_luma.patch_done:
    ldr w8, [x28, #32]    // fx
    ldr w3, [x28, #36]    // fy
    orr w8, w8, w3
    cmp w8, #0
    b.ne h264_mc_luma.subpel

// Fast path: (fx=0, fy=0) full-pel copy
    ldr x4, [x28, #8]    // dst
    ldrsw x5, [x28, #48]    // y_stride
    mov w9, #0    // y
h264_mc_luma.fp_y:
    ldr w15, [x28, #20]
    cmp w9, w15
    b.hs h264_mc_luma.done
    add w8, w9, #2
    mov w13, #24
    mul w8, w8, w13
    add x10, x19, x8    // lea r11, [rbx + H_MC_PATCH + rax + 2]
    add x10, x10, #1226
    mov w21, #0
h264_mc_luma.fp_x:
    ldr w15, [x28, #16]
    cmp w21, w15
    b.hs h264_mc_luma.fp_yn
    ldrb w14, [x10, x21]
    bfi x8, x14, #0, #8
    strb w8, [x4, x21]
    add w21, w21, #1
    b h264_mc_luma.fp_x
h264_mc_luma.fp_yn:
    add x4, x4, x5
    add w9, w9, #1
    b h264_mc_luma.fp_y

h264_mc_luma.subpel:
// Check if we need center half-pel j: (fx==2 && fy!=0) || (fy==2 && fx!=0)
    ldr w8, [x28, #32]    // fx
    ldr w3, [x28, #36]    // fy
    cbz w8, h264_mc_luma.no_center
    cbz w3, h264_mc_luma.no_center
    cmp w8, #2
    b.eq h264_mc_luma.need_center
    cmp w3, #2
    b.ne h264_mc_luma.no_center

h264_mc_luma.need_center:
// Precompute unclipped H_raw for r = 0..ph+4, x = 0..pw-1 into ctx->H_MC_HORIZ[r*16+x]
    ldr w21, [x28, #20]
    add w21, w21, #5
    mov w4, #0    // r
h264_mc_luma.ch_r:
    cmp w4, w21
    b.hs h264_mc_luma.center_loop_init
    mov w13, #24
    mul w8, w4, w13
    add x9, x19, x8    // lea r10, [rbx + H_MC_PATCH + rax]
    add x9, x9, #1224
    mov w8, w4
    lsl w8, w8, #6    // r * 16 * 4
    add x10, x19, x8    // lea r11, [rbx + H_MC_HORIZ + rax]
    add x10, x10, #1800
    mov w5, #0    // x
h264_mc_luma.ch_x:
    ldr w15, [x28, #16]
    cmp w5, w15
    b.hs h264_mc_luma.ch_rn
    ldrb w8, [x9, x5]
    add x16, x9, x5
    ldrb w2, [x16, #5]
    add w8, w8, w2    // p[-2] + p[3]
    add x16, x9, x5
    ldrb w2, [x16, #1]
    add x16, x9, x5
    ldrb w3, [x16, #4]
    add w2, w2, w3
    mov w13, #5
    mul w2, w2, w13
    sub w8, w8, w2    // - 5*(p[-1] + p[2])
    add x16, x9, x5
    ldrb w2, [x16, #2]
    add x16, x9, x5
    ldrb w3, [x16, #3]
    add w2, w2, w3
    mov w13, #20
    mul w2, w2, w13
    add w8, w8, w2    // + 20*(p[0] + p[1])
    str w8, [x10, x5, lsl #2]
    add w5, w5, #1
    b h264_mc_luma.ch_x
h264_mc_luma.ch_rn:
    add w4, w4, #1
    b h264_mc_luma.ch_r

h264_mc_luma.center_loop_init:
// Produce pixels for (2,1),(2,2),(2,3),(1,2),(3,2)
    ldr x23, [x28, #8]    // dst row ptr
    ldrsw x24, [x28, #48]
    mov w4, #0    // y = 0..ph-1
h264_mc_luma.c_y:
    ldr w15, [x28, #20]
    cmp w4, w15
    b.hs h264_mc_luma.done
    mov w5, #0    // x = 0..pw-1
h264_mc_luma.c_x:
    ldr w15, [x28, #16]
    cmp w5, w15
    b.hs h264_mc_luma.c_yn
// Compute j = clip((V6tap(H_MC_HORIZ[y..y+5][x]) + 512) >> 10)
    mov w8, w4
    lsl w8, w8, #6
    add x8, x8, x5, lsl #2
    add x9, x19, x8    // lea r10, [rbx + H_MC_HORIZ + rax]
    add x9, x9, #1800
    ldr w8, [x9]
    ldr w15, [x9, #320]    // r0 + r5
    add w8, w8, w15
    ldr w2, [x9, #64]
    ldr w15, [x9, #256]    // r1 + r4
    add w2, w2, w15
    mov w13, #5
    mul w2, w2, w13
    sub w8, w8, w2
    ldr w2, [x9, #128]
    ldr w15, [x9, #192]    // r2 + r3
    add w2, w2, w15
    mov w13, #20
    mul w2, w2, w13
    add w8, w8, w2
    add w8, w8, #512
    asr w8, w8, #10
    cmp w8, #0
    b.pl h264_mc_luma.j_hi
    mov w8, #0
h264_mc_luma.j_hi:
    cmp w8, #255
    b.le h264_mc_luma.j_ok
    mov w8, #255
h264_mc_luma.j_ok:
    mov w10, w8    // j

// If fx==2 && fy==2: store j directly
    ldr w14, [x28, #32]
    cmp w14, #2
    b.ne h264_mc_luma.c_avg_h
    ldr w14, [x28, #36]
    cmp w14, #2
    b.eq h264_mc_luma.c_store_j
// fx==2, fy==1 or 3: average j with b(dy) where dy = (fy==3 ? 1 : 0)
    mov w3, #128    // row y+2 offset in H_MC_HORIZ (2*64)
    ldr w14, [x28, #36]
    cmp w14, #3
    b.ne h264_mc_luma.c_b_rd
    mov w3, #192    // row y+3 offset (3*64)
h264_mc_luma.c_b_rd:
    ldr w8, [x9, x3]
    add w8, w8, #16
    asr w8, w8, #5
    cmp w8, #0
    b.pl h264_mc_luma.cb_hi
    mov w8, #0
h264_mc_luma.cb_hi:
    cmp w8, #255
    b.le h264_mc_luma.cb_ok
    mov w8, #255
h264_mc_luma.cb_ok:
    add w8, w8, w10
    add w8, w8, #1
    lsr w8, w8, #1
    b h264_mc_luma.c_store_al

h264_mc_luma.c_avg_h:
// fy==2, fx==1 or 3: average j with h(dx) where dx = (fx==3 ? 1 : 0)
    add w3, w5, #2
    ldr w14, [x28, #32]
    cmp w14, #3
    b.ne h264_mc_luma.ch_v
    add w3, w3, #1
h264_mc_luma.ch_v:
    mov w13, #24
    mul w8, w4, w13
    add w8, w8, w3
    add x21, x19, x8    // lea r12, [rbx + H_MC_PATCH + rax]
    add x21, x21, #1224
    ldrb w8, [x21]
    ldrb w2, [x21, #120]    // 5*24
    add w8, w8, w2
    ldrb w2, [x21, #24]
    ldrb w3, [x21, #96]    // 4*24
    add w2, w2, w3
    mov w13, #5
    mul w2, w2, w13
    sub w8, w8, w2
    ldrb w2, [x21, #48]
    ldrb w3, [x21, #72]
    add w2, w2, w3
    mov w13, #20
    mul w2, w2, w13
    add w8, w8, w2
    add w8, w8, #16
    asr w8, w8, #5
    cmp w8, #0
    b.pl h264_mc_luma.cv_hi
    mov w8, #0
h264_mc_luma.cv_hi:
    cmp w8, #255
    b.le h264_mc_luma.cv_ok
    mov w8, #255
h264_mc_luma.cv_ok:
    add w8, w8, w10
    add w8, w8, #1
    lsr w8, w8, #1
    b h264_mc_luma.c_store_al

h264_mc_luma.c_store_j:
    mov w8, w10
h264_mc_luma.c_store_al:
    strb w8, [x23, x5]
    add w5, w5, #1
    b h264_mc_luma.c_x
h264_mc_luma.c_yn:
    add x23, x23, x24
    add w4, w4, #1
    b h264_mc_luma.c_y

h264_mc_luma.no_center:
// Remaining 10 cases:
// fy==0 (fx=1,2,3), fx==0 (fy=1,2,3), or diagonal (fx in {1,3}, fy in {1,3})
    ldr x23, [x28, #8]
    ldrsw x24, [x28, #48]
    mov w4, #0    // y = 0..ph-1
h264_mc_luma.nc_y:
    ldr w15, [x28, #20]
    cmp w4, w15
    b.hs h264_mc_luma.done
    mov w5, #0    // x = 0..pw-1
h264_mc_luma.nc_x:
    ldr w15, [x28, #16]
    cmp w5, w15
    b.hs h264_mc_luma.nc_yn

// Compute b(dy) if fx != 0, where dy = (fy==3 ? 1 : 0)
    mov w10, #0
    ldr w14, [x28, #32]
    cbz w14, h264_mc_luma.nc_only_v
    add w8, w4, #2
    ldr w14, [x28, #36]
    cmp w14, #3
    b.ne h264_mc_luma.nc_by
    add w8, w8, #1
h264_mc_luma.nc_by:
    mov w13, #24
    mul w8, w8, w13
    add w8, w8, w5
    add x9, x19, x8    // lea r10, [rbx + H_MC_PATCH + rax]
    add x9, x9, #1224
    ldrb w8, [x9]
    ldrb w2, [x9, #5]
    add w8, w8, w2
    ldrb w2, [x9, #1]
    ldrb w3, [x9, #4]
    add w2, w2, w3
    mov w13, #5
    mul w2, w2, w13
    sub w8, w8, w2
    ldrb w2, [x9, #2]
    ldrb w3, [x9, #3]
    add w2, w2, w3
    mov w13, #20
    mul w2, w2, w13
    add w8, w8, w2
    add w8, w8, #16
    asr w8, w8, #5
    cmp w8, #0
    b.pl h264_mc_luma.ncb_hi
    mov w8, #0
h264_mc_luma.ncb_hi:
    cmp w8, #255
    b.le h264_mc_luma.ncb_ok
    mov w8, #255
h264_mc_luma.ncb_ok:
    mov w10, w8    // b

    ldr w14, [x28, #36]
    cbnz w14, h264_mc_luma.nc_diag
// fy == 0: fx in {1,2,3}
    ldr w14, [x28, #32]
    cmp w14, #2
    b.eq h264_mc_luma.nc_st_r11
    add w3, w5, #2
    ldr w14, [x28, #32]
    cmp w14, #3
    b.ne h264_mc_luma.nc_fx1
    add w3, w3, #1
h264_mc_luma.nc_fx1:
    add w8, w4, #2
    mov w13, #24
    mul w8, w8, w13
    add w8, w8, w3
    add x16, x19, x8    // movzx eax, byte [rbx + H_MC_PATCH + rax]
    ldrb w8, [x16, #1224]
    add w8, w8, w10
    add w8, w8, #1
    lsr w8, w8, #1
    b h264_mc_luma.nc_st_al

h264_mc_luma.nc_diag:
// fx in {1,3}, fy in {1,3}: average b(dy) with h(dx) where dx = (fx==3 ? 1 : 0)
    add w3, w5, #2
    ldr w14, [x28, #32]
    cmp w14, #3
    b.ne h264_mc_luma.nc_hv
    add w3, w3, #1
h264_mc_luma.nc_hv:
    mov w13, #24
    mul w8, w4, w13
    add w8, w8, w3
    add x9, x19, x8    // lea r10, [rbx + H_MC_PATCH + rax]
    add x9, x9, #1224
    ldrb w8, [x9]
    ldrb w2, [x9, #120]
    add w8, w8, w2
    ldrb w2, [x9, #24]
    ldrb w3, [x9, #96]
    add w2, w2, w3
    mov w13, #5
    mul w2, w2, w13
    sub w8, w8, w2
    ldrb w2, [x9, #48]
    ldrb w3, [x9, #72]
    add w2, w2, w3
    mov w13, #20
    mul w2, w2, w13
    add w8, w8, w2
    add w8, w8, #16
    asr w8, w8, #5
    cmp w8, #0
    b.pl h264_mc_luma.ncd_hi
    mov w8, #0
h264_mc_luma.ncd_hi:
    cmp w8, #255
    b.le h264_mc_luma.ncd_ok
    mov w8, #255
h264_mc_luma.ncd_ok:
    add w8, w8, w10
    add w8, w8, #1
    lsr w8, w8, #1
    b h264_mc_luma.nc_st_al

h264_mc_luma.nc_only_v:
// fx == 0, fy in {1,2,3}: compute h(0)
    mov w13, #24
    mul w8, w4, w13
    add w8, w8, w5
    add x9, x19, x8    // lea r10, [rbx + H_MC_PATCH + rax + 2]
    add x9, x9, #1226
    ldrb w8, [x9]
    ldrb w2, [x9, #120]
    add w8, w8, w2
    ldrb w2, [x9, #24]
    ldrb w3, [x9, #96]
    add w2, w2, w3
    mov w13, #5
    mul w2, w2, w13
    sub w8, w8, w2
    ldrb w2, [x9, #48]
    ldrb w3, [x9, #72]
    add w2, w2, w3
    mov w13, #20
    mul w2, w2, w13
    add w8, w8, w2
    add w8, w8, #16
    asr w8, w8, #5
    cmp w8, #0
    b.pl h264_mc_luma.ncv_hi
    mov w8, #0
h264_mc_luma.ncv_hi:
    cmp w8, #255
    b.le h264_mc_luma.ncv_ok
    mov w8, #255
h264_mc_luma.ncv_ok:
    ldr w14, [x28, #36]
    cmp w14, #2
    b.eq h264_mc_luma.nc_st_al
    mov w10, w8    // h
    add w8, w4, #2
    ldr w14, [x28, #36]
    cmp w14, #3
    b.ne h264_mc_luma.nc_fy1
    add w8, w8, #1
h264_mc_luma.nc_fy1:
    mov w13, #24
    mul w8, w8, w13
    add w8, w8, w5
    add x16, x19, x8    // movzx eax, byte [rbx + H_MC_PATCH + rax + 2]
    ldrb w8, [x16, #1226]
    add w8, w8, w10
    add w8, w8, #1
    lsr w8, w8, #1
    b h264_mc_luma.nc_st_al

h264_mc_luma.nc_st_r11:
    mov w8, w10
h264_mc_luma.nc_st_al:
    strb w8, [x23, x5]
    add w5, w5, #1
    b h264_mc_luma.nc_x
h264_mc_luma.nc_yn:
    add x23, x23, x24
    add w4, w4, #1
    b h264_mc_luma.nc_y

h264_mc_luma.done:
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: h264_mc_chroma(rdi=ctx, rsi=ref_c, rdx=dst_c, ecx=dst_cx, r8d=dst_cy,
//                          r9d=packed_cwh [(ch<<8)|cw], [rsp+8]=packed_mv)
h264_mc_chroma:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72
// [rsp+0]  = ref_c, [rsp+8] = dst_c
// [rsp+16] = cw, [rsp+20] = ch
// [rsp+24] = ix, [rsp+28] = iy
// [rsp+32] = w00, [rsp+36] = w10, [rsp+40] = w01, [rsp+44] = w11
// [rsp+48] = max_cx, [rsp+52] = max_cy, [rsp+56] = uv_stride

    mov x19, x0
    str x1, [x28]
    str x2, [x28, #8]
    mov w8, w5
    and w8, w8, #0xff
    str w8, [x28, #16]    // cw
    mov w8, w5
    lsr w8, w8, #8
    and w8, w8, #0xff
    str w8, [x28, #20]    // ch

    ldr w8, [x19, #92]    // mov eax, [rbx + H_UV_STRIDE]
    str w8, [x28, #56]
    sub w8, w8, #1
    str w8, [x28, #48]    // max_cx
    ldr w8, [x19, #60]    // mov eax, [rbx + H_MB_H]
    lsl w8, w8, #3
    sub w8, w8, #1
    str w8, [x28, #52]    // max_cy

    ldrsh w8, [x20, #16]    // mvx (eighth-pel for chroma!)
    mov w9, w8
    and w9, w9, #0x7    // dx
    asr w8, w8, #3
    add w8, w8, w3
    str w8, [x28, #24]    // ix

    ldrsh w8, [x20, #18]    // mvy
    mov w10, w8
    and w10, w10, #0x7    // dy
    asr w8, w8, #3
    add w8, w8, w4
    str w8, [x28, #28]    // iy

    mov w8, #8
    sub w8, w8, w9    // 8 - dx
    mov w2, #8
    sub w2, w2, w10    // 8 - dy
    mov w3, w8
    mul w3, w2, w3
    str w3, [x28, #32]    // w00 = (8-dx)*(8-dy)
    mov w3, w9
    mul w3, w2, w3
    str w3, [x28, #36]    // w10 = dx*(8-dy)
    mov w3, w8
    mul w3, w10, w3
    str w3, [x28, #40]    // w01 = (8-dx)*dy
    mov w3, w9
    mul w3, w10, w3
    str w3, [x28, #44]    // w11 = dx*dy

    ldr x23, [x28, #8]    // dst row ptr
    ldrsw x24, [x28, #56]    // uv_stride
    mov w4, #0    // y = 0..ch-1
h264_mc_chroma.cy_loop:
    ldr w15, [x28, #20]
    cmp w4, w15
    b.hs h264_mc_chroma.done
// Clamp y0 = iy + y, y1 = y0 + 1
    ldr w8, [x28, #28]
    add w8, w8, w4
    mov w2, w8
    add w2, w2, #1
    cmp w8, #0
    b.pl h264_mc_chroma.y0h
    mov w8, #0
h264_mc_chroma.y0h:
    ldr w15, [x28, #52]
    cmp w8, w15
    b.le h264_mc_chroma.y0ok
    ldr w8, [x28, #52]
h264_mc_chroma.y0ok:
    cmp w2, #0
    b.pl h264_mc_chroma.y1h
    mov w2, #0
h264_mc_chroma.y1h:
    ldr w15, [x28, #52]
    cmp w2, w15
    b.le h264_mc_chroma.y1ok
    ldr w2, [x28, #52]
h264_mc_chroma.y1ok:
    mul x8, x24, x8
    ldr x15, [x28]
    add x8, x8, x15
    mov x9, x8    // row0
    mul x2, x24, x2
    ldr x15, [x28]
    add x2, x2, x15
    mov x10, x2    // row1

    mov w5, #0    // x = 0..cw-1
h264_mc_chroma.cx_loop:
    ldr w15, [x28, #16]
    cmp w5, w15
    b.hs h264_mc_chroma.cy_next
    ldr w8, [x28, #24]
    add w8, w8, w5
    mov w2, w8
    add w2, w2, #1
    cmp w8, #0
    b.pl h264_mc_chroma.x0h
    mov w8, #0
h264_mc_chroma.x0h:
    ldr w15, [x28, #48]
    cmp w8, w15
    b.le h264_mc_chroma.x0ok
    ldr w8, [x28, #48]
h264_mc_chroma.x0ok:
    cmp w2, #0
    b.pl h264_mc_chroma.x1h
    mov w2, #0
h264_mc_chroma.x1h:
    ldr w15, [x28, #48]
    cmp w2, w15
    b.le h264_mc_chroma.x1ok
    ldr w2, [x28, #48]
h264_mc_chroma.x1ok:
    ldrb w21, [x9, x8]
    ldr w14, [x28, #32]
    mul w21, w14, w21
    ldrb w22, [x9, x2]
    ldr w14, [x28, #36]
    mul w22, w14, w22
    add w21, w21, w22
    ldrb w22, [x10, x8]
    ldr w14, [x28, #40]
    mul w22, w14, w22
    add w21, w21, w22
    ldrb w22, [x10, x2]
    ldr w14, [x28, #44]
    mul w22, w14, w22
    add w21, w21, w22
    add w21, w21, #32
    lsr w21, w21, #6
    strb w21, [x23, x5]
    add w5, w5, #1
    b h264_mc_chroma.cx_loop
h264_mc_chroma.cy_next:
    add x23, x23, x24
    add w4, w4, #1
    b h264_mc_chroma.cy_loop

h264_mc_chroma.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: h264_mc_partition(rdi=ctx, esi=bx(0..3), edx=by(0..3), ecx=bw(1,2,4),
//                             r8d=bh(1,2,4), r9d=ref_idx, [rsp+8]=packed_mv)
// Runs luma + Cb + Cr motion compensation for a partition inside current MB.
h264_mc_partition:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
// [rsp+0]  = ref_base (q)
// [rsp+8]  = dst_x (d), [rsp+12] = dst_y (d)
// [rsp+16] = pw (d), [rsp+20] = ph (d)
// [rsp+24] = packed_mv (d)

    mov x19, x0
    ldr w8, [x20, #16]
    str w8, [x28, #24]

// Resolve ref_idx via RefPicList0 or RefPicList1 -> DPB slot
    mov w8, w5
    cmp w8, #0
    b.ge h264_mc_partition.r_lo
    mov w8, #0
h264_mc_partition.r_lo:
    // cmp dword [rbx + H_CUR_MV_LIST], 0
    ldr w14, [x19, #3412]
    cbnz w14, h264_mc_partition.r_l1
    ldr w15, [x19, #268]    // cmp eax, [rbx + H_REF_L0_CNT]
    cmp w8, w15
    b.lo h264_mc_partition.r_ok0
    mov w8, #0
h264_mc_partition.r_ok0:
    add x16, x19, x8, lsl #2    // mov eax, [rbx + H_REF_L0 + rax*4]
    ldr w8, [x16, #832]
    b h264_mc_partition.r_dpb
h264_mc_partition.r_l1:
    ldr w15, [x19, #3388]    // cmp eax, [rbx + H_REF_L1_CNT]
    cmp w8, w15
    b.lo h264_mc_partition.r_ok1
    mov w8, #0
h264_mc_partition.r_ok1:
    add x16, x19, x8, lsl #2    // mov eax, [rbx + H_REF_L1 + rax*4]
    ldr w8, [x16, #3464]
h264_mc_partition.r_dpb:
    str w5, [x28, #28]    // save ref_idx for explicit weighted pred
    lsl x8, x8, #5    // imul rax, DPB_SLOT_SIZE
    add x16, x19, x8    // mov r10, [rbx + H_DPB_SLOTS + rax + DPB_BASE]
    ldr x9, [x16, #320]
    cbz x9, h264_mc_partition.done
    str x9, [x28]

// dst_x = mb_x*16 + bx*4, dst_y = mb_y*16 + by*4
    ldr w21, [x19, #180]    // mov r12d, [rbx + H_CUR_MB_X]
    lsl w21, w21, #4
    add w21, w21, w1, lsl #2
    str w21, [x28, #8]
    ldr w22, [x19, #184]    // mov r13d, [rbx + H_CUR_MB_Y]
    lsl w22, w22, #4
    add w22, w22, w2, lsl #2
    str w22, [x28, #12]

    lsl w3, w3, #2    // pw = bw * 4
    lsl w4, w4, #2    // ph = bh * 4
    str w3, [x28, #16]
    str w4, [x28, #20]

// Luma dst = cur_y + dst_y*y_stride + dst_x
    ldr w8, [x19, #88]    // mov eax, [rbx + H_Y_STRIDE]
    mul x8, x22, x8
    add x8, x8, x21
    ldr x15, [x19, #224]    // add rax, [rbx + H_CUR_Y]
    add x8, x8, x15

    mov w5, w4
    lsl w5, w5, #8
    orr w5, w5, w3    // (ph << 8) | pw
    ldr w0, [x28, #24]
    str x0, [x28, #-8]!    // packed_mv
    mov x0, x19
    ldr x1, [x28, #8]    // ref_y
    mov x2, x8    // dst_y
    mov w3, w21    // dst_x
    mov w4, w22    // dst_y_coord
    call h264_mc_luma
    add x28, x28, #8

// Chroma Cb: cx = dst_x>>1, cy = dst_y>>1, cw = pw>>1, ch = ph>>1
    ldr w21, [x28, #8]
    lsr w21, w21, #1
    ldr w22, [x28, #12]
    lsr w22, w22, #1
    ldr w3, [x28, #16]
    lsr w3, w3, #1
    ldr w4, [x28, #20]
    lsr w4, w4, #1
    mov w5, w4
    lsl w5, w5, #8
    orr w5, w5, w3
    mov w23, w5    // save packed_cwh

    ldr w8, [x19, #92]    // mov eax, [rbx + H_UV_STRIDE]
    mul x8, x22, x8
    add x8, x8, x21
    mov x24, x8    // uv_dst_off

// Cb
    ldr w0, [x28, #24]
    str x0, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #8]
    ldr x15, [x19, #280]    // add rsi, [rbx + H_U_OFF]
    add x1, x1, x15
    ldr x2, [x19, #232]    // mov rdx, [rbx + H_CUR_U]
    add x2, x2, x24
    mov w3, w21
    mov w4, w22
    mov w5, w23
    call h264_mc_chroma
    add x28, x28, #8

// Cr
    ldr w0, [x28, #24]
    str x0, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #8]
    ldr x15, [x19, #288]    // add rsi, [rbx + H_V_OFF]
    add x1, x1, x15
    ldr x2, [x19, #240]    // mov rdx, [rbx + H_CUR_V]
    add x2, x2, x24
    mov w3, w21
    mov w4, w22
    mov w5, w23
    call h264_mc_chroma
    add x28, x28, #8

// Apply explicit P-slice weighted prediction if active (H_W_USE != 0 && slice_type == 0)
    // cmp dword [rbx + H_W_USE], 0
    ldr w14, [x19, #3432]
    cbz w14, h264_mc_partition.done
    // cmp dword [rbx + H_SLICE_TYPE], 0
    ldr w14, [x19, #140]
    cbnz w14, h264_mc_partition.done
    mov x0, x19
    ldr w1, [x28, #8]    // dst_x
    ldr w2, [x28, #12]    // dst_y
    ldr w3, [x28, #16]    // pw
    ldr w4, [x28, #20]    // ph
    ldr w5, [x28, #28]    // ref_idx
    call h264_apply_p_weight

h264_mc_partition.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: h264_store_part_mv(rdi=mb_info, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=packed_mv, [rsp+8]=ref_idx)
// Writes MV, ref_idx, and updates H_MB_DECMASK in ctx (passed via r11? No, pass ctx in rdi!).
// Signature: h264_store_part_mv(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=packed_mv, [rbp+16]=ref_idx)
h264_store_part_mv:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    ldr x9, [x0, #312]    // mov r10, [rdi + H_CUR_MB_PTR]
    ldrb w14, [x20, #16]    // ref_idx
    bfi x10, x14, #0, #8
    mov w21, #0    // dy = 0..bh-1
h264_store_part_mv.sy:
    cmp w21, w4
    b.hs h264_store_part_mv.done
    mov w22, #0    // dx = 0..bw-1
h264_store_part_mv.sx:
    cmp w22, w3
    b.hs h264_store_part_mv.syn
    add w8, w2, w21
    lsl w8, w8, #2
    add w8, w8, w1
    add w8, w8, w22    // raster pos (0..15)
    // cmp dword [rdi + H_CUR_MV_LIST], 0
    ldr w14, [x0, #3412]
    cbnz w14, h264_store_part_mv.st_l1
    add x16, x9, x8, lsl #2    // mov [r10 + MBI_MV + rax*4], r9d
    str w5, [x16, #48]
    add x16, x9, x8    // mov [r10 + MBI_REF + rax], r11b
    strb w10, [x16, #112]
    add x16, x0, #1184    // bts dword [rdi + H_MB_DECMASK], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    mov w12, #1
    lsl w12, w12, w8
    orr w14, w14, w12
    str w14, [x16]
    b h264_store_part_mv.st_n
h264_store_part_mv.st_l1:
    add x16, x9, x8, lsl #2    // mov [r10 + MBI_MV1 + rax*4], r9d
    str w5, [x16, #128]
    add x16, x9, x8    // mov [r10 + MBI_REF1 + rax], r11b
    strb w10, [x16, #192]
    add x16, x0, #3416    // bts dword [rdi + H_MB_DECMASK1], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    mov w12, #1
    lsl w12, w12, w8
    orr w14, w14, w12
    str w14, [x16]
h264_store_part_mv.st_n:
    add w22, w22, #1
    b h264_store_part_mv.sx
h264_store_part_mv.syn:
    add w21, w21, #1
    b h264_store_part_mv.sy
h264_store_part_mv.done:
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Chroma & Inter Luma Residual Decoders
// ============================================================================

// Internal: h264_decode_chroma_residual(rdi=ctx, esi=cbp_chroma)
// Decodes Cb/Cr DC (if cbp_c >= 1) and Cb/Cr AC (if cbp_c == 2), adds to cur_u/cur_v.
h264_decode_chroma_residual:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp+0]=cbp_c, [rsp+4]=qpc, [rsp+8]=u_mb, [rsp+16]=v_mb

    mov x19, x0
    str w1, [x28]
    ldr x21, [x19, #312]    // mov r12, [rbx + H_CUR_MB_PTR]

// Compute QPc = h264_chroma_qp[clamp(cur_qp + chroma_qp_off, 0, 51)]
    ldr w8, [x19, #156]    // mov eax, [rbx + H_CUR_QP]
    ldr w15, [x19, #108]    // add eax, [rbx + H_CHROMA_QP_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_decode_chroma_residual.qp_hi
    mov w8, #0
h264_decode_chroma_residual.qp_hi:
    cmp w8, #51
    b.le h264_decode_chroma_residual.qp_ok
    mov w8, #51
h264_decode_chroma_residual.qp_ok:
    adrp x4, h264_chroma_qp
    add x4, x4, :lo12:h264_chroma_qp
    ldrb w8, [x4, x8]
    str w8, [x28, #4]    // qpc

// Compute u_mb / v_mb pointers
    ldr w8, [x19, #184]    // mov eax, [rbx + H_CUR_MB_Y]
    lsl w8, w8, #3
    ldr w14, [x19, #92]    // imul eax, [rbx + H_UV_STRIDE]
    mul w8, w14, w8
    ldr w3, [x19, #180]    // mov ecx, [rbx + H_CUR_MB_X]
    lsl w3, w3, #3
    add x8, x8, x3
    ldr x3, [x19, #232]    // mov rcx, [rbx + H_CUR_U]
    add x3, x3, x8
    str x3, [x28, #8]
    ldr x3, [x19, #240]    // mov rcx, [rbx + H_CUR_V]
    add x3, x3, x8
    str x3, [x28, #16]

// Zero nz_uv[0..7] and DC blocks by default
    str xzr, [x21, #24]    // mov qword [r12 + MBI_NZ_UV], 0
    str xzr, [x19, #1192]    // mov qword [rbx + H_CB_DC], 0
    str xzr, [x19, #1200]    // mov qword [rbx + H_CB_DC + 8], 0
    str xzr, [x19, #1208]    // mov qword [rbx + H_CR_DC], 0
    str xzr, [x19, #1216]    // mov qword [rbx + H_CR_DC + 8], 0

    ldr w14, [x28]
    cmp w14, #1
    b.lt h264_decode_chroma_residual.done

// Decode Cb DC (2x2 Hadamard)
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_chroma_residual.cb_dc_cabac
    mov x0, x19
    mov w1, #-1
    mov w2, #4
    mov w3, #0
    add x4, x19, #1192    // lea r8, [rbx + H_CB_DC]
    call h264_cavlc_block
    b h264_decode_chroma_residual.cb_dc_got
h264_decode_chroma_residual.cb_dc_cabac:
    mov x0, x19
    mov w1, #3    // cat 3 = Chroma DC
    mov w2, #0    // plane 0 (Cb)
    mov w3, #0
    add x4, x19, #1192    // lea r8, [rbx + H_CB_DC]
    call h264_cabac_block
h264_decode_chroma_residual.cb_dc_got:
    cbz w8, h264_decode_chroma_residual.cr_dc
    add x0, x19, #1192    // lea rdi, [rbx + H_CB_DC]
    ldr w1, [x28, #4]
    call h264_hadamard2x2_dc

h264_decode_chroma_residual.cr_dc:
// Decode Cr DC (2x2 Hadamard)
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_chroma_residual.cr_dc_cabac
    mov x0, x19
    mov w1, #-1
    mov w2, #4
    mov w3, #0
    add x4, x19, #1208    // lea r8, [rbx + H_CR_DC]
    call h264_cavlc_block
    b h264_decode_chroma_residual.cr_dc_got
h264_decode_chroma_residual.cr_dc_cabac:
    mov x0, x19
    mov w1, #3    // cat 3 = Chroma DC
    mov w2, #1    // plane 1 (Cr)
    mov w3, #0
    add x4, x19, #1208    // lea r8, [rbx + H_CR_DC]
    call h264_cabac_block
h264_decode_chroma_residual.cr_dc_got:
    cbz w8, h264_decode_chroma_residual.ac_stage
    add x0, x19, #1208    // lea rdi, [rbx + H_CR_DC]
    ldr w1, [x28, #4]
    call h264_hadamard2x2_dc

h264_decode_chroma_residual.ac_stage:
// For plane p = 0 (Cb), 1 (Cr): loop 4 subblocks (cy=0..1, cx=0..1)
    mov w22, #0    // plane = 0 (Cb) or 1 (Cr)
h264_decode_chroma_residual.pl_loop:
    cmp w22, #2
    b.hs h264_decode_chroma_residual.done
    mov w23, #0    // blk = 0..3 (cx = blk&1, cy = blk>>1)
h264_decode_chroma_residual.blk_loop:
    cmp w23, #4
    b.hs h264_decode_chroma_residual.pl_next
// Zero coeff block
    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    mov w1, #64
    call mem_zero

    mov w24, #0    // tc_ac = 0
    ldr w14, [x28]
    cmp w14, #2
    b.lt h264_decode_chroma_residual.insert_dc

    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_chroma_residual.cac_cabac
// Compute nC for chroma subblock
    mov x0, x19
    mov w1, w23
    and w1, w1, #0x1    // cx
    mov w2, w23
    lsr w2, w2, #1    // cy
    mov w3, w22
    lsl w3, w3, #2    // 0 or 4
    call h264_get_nc_uv

    mov x0, x19
    mov w1, w8
    mov w2, #15
    mov w3, #1
    add x4, x19, #960    // lea r8, [rbx + H_COEFF_BLK]
    call h264_cavlc_block
    b h264_decode_chroma_residual.cac_got
h264_decode_chroma_residual.cac_cabac:
    mov x0, x19
    mov w1, #4    // cat 4 = Chroma AC
    mov w2, w23
    and w2, w2, #0x1    // cx
    mov w8, w22
    lsl w8, w8, #2
    orr w2, w2, w8    // (plane << 2) | cx
    mov w3, w23
    lsr w3, w3, #1    // cy
    add x4, x19, #960    // lea r8, [rbx + H_COEFF_BLK]
    call h264_cabac_block
h264_decode_chroma_residual.cac_got:
    mov w24, w8
    mov w3, w22
    lsl w3, w3, #2
    add w3, w3, w23
    add x16, x21, x3    // mov [r12 + MBI_NZ_UV + rcx], al
    strb w8, [x16, #24]
    cbz w24, h264_decode_chroma_residual.insert_dc
    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    ldr w1, [x28, #4]
    mov w2, #1
    call h264_dequant_4x4

h264_decode_chroma_residual.insert_dc:
    add x8, x19, #1192    // lea rax, [rbx + H_CB_DC]
    cbz w22, h264_decode_chroma_residual.dc_ptr
    add x8, x19, #1208    // lea rax, [rbx + H_CR_DC]
h264_decode_chroma_residual.dc_ptr:
    ldr w8, [x8, x23, lsl #2]
    str w8, [x19, #960]    // mov [rbx + H_COEFF_BLK], eax
    orr w8, w8, w24
    cmp w8, #0
    b.eq h264_decode_chroma_residual.blk_next    // all 0 -> skip IDCT!

// dst = (p==0 ? u_mb : v_mb) + (cy*4)*uv_stride + cx*4
    mov w8, w23
    lsr w8, w8, #1
    lsl w8, w8, #2
    ldr w2, [x19, #92]    // mov edx, [rbx + H_UV_STRIDE]
    mul x8, x2, x8
    mov w3, w23
    and w3, w3, #0x1
    lsl w3, w3, #2
    add x8, x8, x3
    add x16, x28, x22, lsl #3
    ldr x1, [x16, #8]
    add x1, x1, x8
    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    call h264_idct4x4_add

h264_decode_chroma_residual.blk_next:
    add w23, w23, #1
    b h264_decode_chroma_residual.blk_loop
h264_decode_chroma_residual.pl_next:
    add w22, w22, #1
    b h264_decode_chroma_residual.pl_loop

h264_decode_chroma_residual.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_decode_inter_luma_residual(rdi=ctx, esi=cbp_luma)
// Decodes 4x4 luma residual blocks (double-Z order) for Inter P-MBs.
h264_decode_inter_luma_residual:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #16    // [rsp+0]=cbp_l, [rsp+8]=y_mb

    mov x19, x0
    str w1, [x28]
    ldr x21, [x19, #312]    // mov r12, [rbx + H_CUR_MB_PTR]
    str xzr, [x21, #8]    // mov qword [r12 + MBI_NZ_Y], 0
    str xzr, [x21, #16]    // mov qword [r12 + MBI_NZ_Y + 8], 0
    cbz w1, h264_decode_inter_luma_residual.done

// y_mb ptr
    ldr w8, [x19, #184]    // mov eax, [rbx + H_CUR_MB_Y]
    lsl w8, w8, #4
    ldr w14, [x19, #88]    // imul eax, [rbx + H_Y_STRIDE]
    mul w8, w14, w8
    ldr w3, [x19, #180]    // mov ecx, [rbx + H_CUR_MB_X]
    lsl w3, w3, #4
    add x8, x8, x3
    ldr x15, [x19, #224]    // add rax, [rbx + H_CUR_Y]
    add x8, x8, x15
    str x8, [x28, #8]

    mov w22, #0    // k = 0..15 (double-Z order)
h264_decode_inter_luma_residual.loop:
    cmp w22, #16
    b.hs h264_decode_inter_luma_residual.done
    mov w3, w22
    lsr w3, w3, #2    // blk8x8 = 0..3
    mov x16, x28
    asr w11, w3, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w3
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_decode_inter_luma_residual.next

    adrp x4, h264_blk_bx
    add x4, x4, :lo12:h264_blk_bx
    ldrb w23, [x4, x22]    // bx
    adrp x5, h264_blk_by
    add x5, x5, :lo12:h264_blk_by
    ldrb w24, [x5, x22]    // by

    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_inter_luma_residual.il_cabac
    mov x0, x19
    mov w1, w23
    mov w2, w24
    call h264_get_nc_y

    mov x0, x19
    mov w1, w8
    mov w2, #16
    mov w3, #0
    add x4, x19, #960    // lea r8, [rbx + H_COEFF_BLK]
    call h264_cavlc_block
    b h264_decode_inter_luma_residual.il_got
h264_decode_inter_luma_residual.il_cabac:
    mov x0, x19
    mov w1, #2    // cat 2 = Luma 4x4
    mov w2, w23    // bx
    mov w3, w24    // by
    add x4, x19, #960    // lea r8, [rbx + H_COEFF_BLK]
    call h264_cabac_block
h264_decode_inter_luma_residual.il_got:
    adrp x4, h264_blk_ras
    add x4, x4, :lo12:h264_blk_ras
    ldrb w3, [x4, x22]
    add x16, x21, x3    // mov [r12 + MBI_NZ_Y + rcx], al
    strb w8, [x16, #8]
    cbz w8, h264_decode_inter_luma_residual.next

    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    ldr w1, [x19, #156]    // mov esi, [rbx + H_CUR_QP]
    mov w2, #0
    call h264_dequant_4x4

    ldr w2, [x19, #88]    // mov edx, [rbx + H_Y_STRIDE]
    mov w8, w24
    lsl w8, w8, #2
    mul x8, x2, x8
    add x1, x8, x23, lsl #2
    ldr x15, [x28, #8]
    add x1, x1, x15
    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    call h264_idct4x4_add

h264_decode_inter_luma_residual.next:
    add w22, w22, #1
    b h264_decode_inter_luma_residual.loop

h264_decode_inter_luma_residual.done:
    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Macroblock Decoders (I_4x4, I_16x16, I_PCM, P_Skip, P_16x16/16x8/8x16/8x8)
// ============================================================================

// Internal: h264_setup_mb(rdi=ctx, esi=mb_idx)
// Sets H_CUR_MB_IDX/X/Y/PTR, initializes MBI_SLICE_ID, MBI_I4_MODE=2, MBI_REF=-1,
// H_MB_DECMASK=0, and computes H_MB_AVAIL (bit0=L, bit1=T, bit2=TR, bit3=TL).
h264_setup_mb:
    str x19, [x28, #-8]!
    mov x19, x0
    str w1, [x19, #176]    // mov [rbx + H_CUR_MB_IDX], esi
    mov w8, w1
    mov w2, #0
    ldr w15, [x19, #56]    // div dword [rbx + H_MB_W]  ; eax = mb_y, edx = mb_x
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str w8, [x19, #184]    // mov [rbx + H_CUR_MB_Y], eax
    str w2, [x19, #180]    // mov [rbx + H_CUR_MB_X], edx

    mov w4, w1
    lsl x4, x4, #9    // shl r8, MBI_SHIFT
    ldr x15, [x19, #208]    // add r8, [rbx + H_MBINFO_PTR]
    add x4, x4, x15
    str x4, [x19, #312]    // mov [rbx + H_CUR_MB_PTR], r8

// Zero MB info quickly (512 bytes)
    mov x0, x4
    mov w1, #512    // mov esi, MBI_SIZE
    stp x2, x8, [x28, #-16]!
    str x4, [x28, #-8]!
    call mem_zero
    ldp x4, x2, [x28], #16
    ldr x8, [x28], #8

    ldr w3, [x19, #172]    // mov ecx, [rbx + H_SLICE_ID]
    strh w3, [x4, #2]    // mov [r8 + MBI_SLICE_ID], cx
// Default i4_mode = 2 (DC), ref0 = -1, ref1 = -1 (intra/unused)
    mov x5, #0x202020202020202
    str x5, [x4, #32]    // mov [r8 + MBI_I4_MODE], r9
    str x5, [x4, #40]    // mov [r8 + MBI_I4_MODE + 8], r9
    mov x5, #-1
    str x5, [x4, #112]    // mov [r8 + MBI_REF], r9
    str x5, [x4, #120]    // mov [r8 + MBI_REF + 8], r9
    str x5, [x4, #192]    // mov [r8 + MBI_REF1], r9
    str x5, [x4, #200]    // mov [r8 + MBI_REF1 + 8], r9
    str wzr, [x19, #1184]    // mov dword [rbx + H_MB_DECMASK], 0
    str wzr, [x19, #3416]    // mov dword [rbx + H_MB_DECMASK1], 0
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0

// Compute neighbor availability mask (same slice_id)
    mov w5, #0
    ldr w9, [x19, #56]    // mov r10d, [rbx + H_MB_W]
    lsl x9, x9, #9    // shl r10, MBI_SHIFT  ; mb_w * MBI_SIZE

// Left (mb_x > 0)
    cbz w2, h264_setup_mb.chk_t
    sub x16, x4, #510    // cmp [r8 - MBI_SIZE + MBI_SLICE_ID], cx
    ldrh w14, [x16]
    and w15, w3, #0xffff
    cmp w14, w15
    b.ne h264_setup_mb.chk_t
    orr w5, w5, #0x1
h264_setup_mb.chk_t:
// Top (mb_y > 0)
    cbz w8, h264_setup_mb.store_av
    mov x10, x4
    sub x10, x10, x9
    ldrh w14, [x10, #2]    // cmp [r11 + MBI_SLICE_ID], cx
    and w15, w3, #0xffff
    cmp w14, w15
    b.ne h264_setup_mb.chk_tr
    orr w5, w5, #0x2
h264_setup_mb.chk_tr:
    add w0, w2, #1
    ldr w15, [x19, #56]    // cmp edi, [rbx + H_MB_W]
    cmp w0, w15
    b.hs h264_setup_mb.chk_tl
    ldrh w14, [x10, #514]    // cmp [r11 + MBI_SIZE + MBI_SLICE_ID], cx
    and w15, w3, #0xffff
    cmp w14, w15
    b.ne h264_setup_mb.chk_tl
    orr w5, w5, #0x4
h264_setup_mb.chk_tl:
    cbz w2, h264_setup_mb.store_av
    sub x16, x10, #510    // cmp [r11 - MBI_SIZE + MBI_SLICE_ID], cx
    ldrh w14, [x16]
    and w15, w3, #0xffff
    cmp w14, w15
    b.ne h264_setup_mb.store_av
    orr w5, w5, #0x8
h264_setup_mb.store_av:
    str w5, [x19, #1188]    // mov [rbx + H_MB_AVAIL], r9d
    ldr x19, [x28], #8
    return

// Internal: h264_update_qp(rdi=ctx)
// Reads mb_qp_delta (se(v) or CABAC) and updates ctx->H_CUR_QP in [0..51].
h264_update_qp:
    str x19, [x28, #-8]!
    mov x19, x0
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_update_qp.uqp_cabac
    call bs_read_se
    b h264_update_qp.uqp_apply
h264_update_qp.uqp_cabac:
    call cabac_dec_qp_delta
h264_update_qp.uqp_apply:
    mov w3, #0
    cmp w8, #0
    cset w12, ne
    bfi x3, x12, #0, #8
    str w3, [x19, #3420]    // mov [rbx + H_LAST_QP_DELTA], ecx
// Clamp delta safely for fuzz resilience, then mod 52
    asr w2, w8, #31
    mov w3, #52
    mov w15, w3    // edx = delta % 52 (-51..51)
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr w8, [x19, #156]    // mov eax, [rbx + H_CUR_QP]
    add w8, w8, w2
    add w8, w8, #52
    asr w2, w8, #31
    mov w15, w3    // edx = (cur_qp + delta + 52) % 52 in [0..51]
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str w2, [x19, #156]    // mov [rbx + H_CUR_QP], edx
    ldr x19, [x28], #8
    return

// Internal: h264_decode_intra_mb(rdi=ctx, esi=intra_type [0..25]) -> rax (0/-1)
h264_decode_intra_mb:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// [rsp+0]  = intra_type
// [rsp+4]  = chroma_mode
// [rsp+8]  = cbp_luma
// [rsp+12] = cbp_chroma
// [rsp+16] = y_mb_ptr
// [rsp+24] = u_mb_ptr
// [rsp+32] = v_mb_ptr
// [rsp+40] = i16_mode

    mov x19, x0
    str w1, [x28]
    ldr x21, [x19, #312]    // mov r12, [rbx + H_CUR_MB_PTR]
    mov w14, #1    // mov byte [r12 + MBI_IS_INTRA], 1
    strb w14, [x21, #6]

// Compute y_mb, u_mb, v_mb pointers
    ldr w8, [x19, #184]    // mov eax, [rbx + H_CUR_MB_Y]
    lsl w8, w8, #4
    ldr w14, [x19, #88]    // imul eax, [rbx + H_Y_STRIDE]
    mul w8, w14, w8
    ldr w3, [x19, #180]    // mov ecx, [rbx + H_CUR_MB_X]
    lsl w3, w3, #4
    add x8, x8, x3
    ldr x15, [x19, #224]    // add rax, [rbx + H_CUR_Y]
    add x8, x8, x15
    str x8, [x28, #16]

    ldr w8, [x19, #184]    // mov eax, [rbx + H_CUR_MB_Y]
    lsl w8, w8, #3
    ldr w14, [x19, #92]    // imul eax, [rbx + H_UV_STRIDE]
    mul w8, w14, w8
    ldr w3, [x19, #180]    // mov ecx, [rbx + H_CUR_MB_X]
    lsl w3, w3, #3
    add x8, x8, x3
    ldr x3, [x19, #232]    // mov rcx, [rbx + H_CUR_U]
    add x3, x3, x8
    str x3, [x28, #24]
    ldr x3, [x19, #240]    // mov rcx, [rbx + H_CUR_V]
    add x3, x3, x8
    str x3, [x28, #32]

    cbz w1, h264_decode_intra_mb.i4x4
    cmp w1, #25
    b.eq h264_decode_intra_mb.ipcm
    cmp w1, #25
    b.hi h264_decode_intra_mb.fail

// --- I_16x16 (intra_type = 1..24) ---
    mov w14, #1    // mov byte [r12 + MBI_TYPE], 1
    strb w14, [x21]
    sub w8, w1, #1    // m = 0..23
    mov w3, w8
    and w3, w3, #0x3
    str w3, [x28, #40]    // i16_mode (0..3)
    mov w2, #0
    cmp w8, #12
    b.lo h264_decode_intra_mb.i16_l0
    sub w8, w8, #12
    mov w2, #15
h264_decode_intra_mb.i16_l0:
    str w2, [x28, #8]    // cbp_luma (0 or 15)
    lsr w8, w8, #2    // cbp_chroma (0..2)
    str w8, [x28, #12]

// Read intra_chroma_pred_mode + mb_qp_delta (ALWAYS coded for I_16x16!)
    mov x0, x19
    call h264_read_chroma_mode
    cmp w8, #3
    b.hi h264_decode_intra_mb.fail
    str w8, [x28, #4]
    strb w8, [x21, #280]    // mov [r12 + MBI_CHROMA_MODE], al
    mov x0, x19
    call h264_update_qp
    ldr w8, [x19, #156]    // mov eax, [rbx + H_CUR_QP]
    strb w8, [x21, #1]    // mov [r12 + MBI_QP], al
    ldr w8, [x28, #8]
    strb w8, [x21, #4]    // mov [r12 + MBI_CBP_L], al
    ldr w8, [x28, #12]
    strb w8, [x21, #5]    // mov [r12 + MBI_CBP_C], al

// Intra 16x16 Luma prediction
    ldr x0, [x28, #16]
    ldr w1, [x19, #88]    // mov esi, [rbx + H_Y_STRIDE]
    ldr w2, [x28, #40]
    ldr w3, [x19, #1188]    // mov ecx, [rbx + H_MB_AVAIL]
    call h264_pred_16x16

// Decode Luma 4x4 DC (Hadamard)
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_intra_mb.i16_dc_cabac
    mov x0, x19
    mov w1, #0
    mov w2, #0
    call h264_get_nc_y
    mov x0, x19
    mov w1, w8
    mov w2, #16
    mov w3, #0
    add x4, x19, #896    // lea r8, [rbx + H_DC_BLK]
    call h264_cavlc_block
    b h264_decode_intra_mb.i16_dc_got
h264_decode_intra_mb.i16_dc_cabac:
    mov x0, x19
    mov w1, #0    // cat 0 = Intra16x16 Luma DC
    mov w2, #0
    mov w3, #0
    add x4, x19, #896    // lea r8, [rbx + H_DC_BLK]
    call h264_cabac_block
h264_decode_intra_mb.i16_dc_got:
    cbz w8, h264_decode_intra_mb.i16_ac
    add x0, x19, #896    // lea rdi, [rbx + H_DC_BLK]
    ldr w1, [x19, #156]    // mov esi, [rbx + H_CUR_QP]
    call h264_hadamard4x4_dc

h264_decode_intra_mb.i16_ac:
// Reconstruct 16 4x4 luma subblocks in double-Z order
    mov w22, #0    // k = 0..15
h264_decode_intra_mb.i16_blk:
    cmp w22, #16
    b.hs h264_decode_intra_mb.intra_chroma
    adrp x4, h264_blk_bx
    add x4, x4, :lo12:h264_blk_bx
    ldrb w23, [x4, x22]    // bx
    adrp x5, h264_blk_by
    add x5, x5, :lo12:h264_blk_by
    ldrb w24, [x5, x22]    // by
    adrp x4, h264_blk_ras
    add x4, x4, :lo12:h264_blk_ras
    ldrb w3, [x4, x22]    // ras

    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    mov w1, #64
    str x3, [x28, #-8]!
    call mem_zero
    ldr x3, [x28], #8

    mov w8, #0    // tc_ac = 0
    ldr w14, [x28, #8]
    cbz w14, h264_decode_intra_mb.i16_dc_only
    str x3, [x28, #-8]!
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_intra_mb.i16_ac_cabac
    mov x0, x19
    mov w1, w23
    mov w2, w24
    call h264_get_nc_y
    mov x0, x19
    mov w1, w8
    mov w2, #15
    mov w3, #1
    add x4, x19, #960    // lea r8, [rbx + H_COEFF_BLK]
    call h264_cavlc_block
    b h264_decode_intra_mb.i16_ac_got
h264_decode_intra_mb.i16_ac_cabac:
    mov x0, x19
    mov w1, #1    // cat 1 = Intra16x16 Luma AC
    mov w2, w23
    mov w3, w24
    add x4, x19, #960    // lea r8, [rbx + H_COEFF_BLK]
    call h264_cabac_block
h264_decode_intra_mb.i16_ac_got:
    ldr x3, [x28], #8
    add x16, x21, x3    // mov [r12 + MBI_NZ_Y + rcx], al
    strb w8, [x16, #8]
    cbz w8, h264_decode_intra_mb.i16_dc_only
    stp x3, x8, [x28, #-16]!
    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    ldr w1, [x19, #156]    // mov esi, [rbx + H_CUR_QP]
    mov w2, #1
    call h264_dequant_4x4
    ldp x3, x8, [x28], #16
h264_decode_intra_mb.i16_dc_only:
    add x16, x19, x3, lsl #2    // mov edx, [rbx + H_DC_BLK + rcx*4]
    ldr w2, [x16, #896]
    str w2, [x19, #960]    // mov [rbx + H_COEFF_BLK], edx
    orr w8, w8, w2
    cmp w8, #0
    b.eq h264_decode_intra_mb.i16_blk_n
    ldr w2, [x19, #88]    // mov edx, [rbx + H_Y_STRIDE]
    mov w8, w24
    lsl w8, w8, #2
    mul x8, x2, x8
    add x1, x8, x23, lsl #2
    ldr x15, [x28, #16]
    add x1, x1, x15
    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    call h264_idct4x4_add
h264_decode_intra_mb.i16_blk_n:
    add w22, w22, #1
    b h264_decode_intra_mb.i16_blk

// --- I_4x4 (intra_type == 0) ---
h264_decode_intra_mb.i4x4:
    strb wzr, [x21]    // mov byte [r12 + MBI_TYPE], 0
// 1. Decode all 16 intra4x4_pred_modes in double-Z order
    mov w22, #0    // k = 0..15
h264_decode_intra_mb.i4_m_loop:
    cmp w22, #16
    b.hs h264_decode_intra_mb.i4_hdr
    adrp x4, h264_blk_bx
    add x4, x4, :lo12:h264_blk_bx
    ldrb w23, [x4, x22]
    adrp x5, h264_blk_by
    add x5, x5, :lo12:h264_blk_by
    ldrb w24, [x5, x22]
    mov x0, x19
    mov w1, w23
    mov w2, w24
    call h264_get_i4_pred_mode
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_intra_mb.i4_m_cabac
    str x8, [x28, #-8]!    // mostProbableMode
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // prev_intra4x4_pred_mode_flag
    ldr x4, [x28], #8    // mostProbableMode
    cbnz w8, h264_decode_intra_mb.i4_m_store
    str x4, [x28, #-8]!
    mov x0, x19
    mov w1, #3
    call bs_read_bits    // rem_intra4x4_pred_mode
    ldr x4, [x28], #8
    cmp w8, w4
    b.lt h264_decode_intra_mb.i4_m_use
    add w8, w8, #1
h264_decode_intra_mb.i4_m_use:
    mov w4, w8
    b h264_decode_intra_mb.i4_m_store
h264_decode_intra_mb.i4_m_cabac:
    mov x0, x19
    mov w1, w8
    call cabac_dec_i4_mode
    mov w4, w8
h264_decode_intra_mb.i4_m_store:
    adrp x5, h264_blk_ras
    add x5, x5, :lo12:h264_blk_ras
    ldrb w3, [x5, x22]
    add x16, x21, x3    // mov [r12 + MBI_I4_MODE + rcx], r8b
    strb w4, [x16, #32]
    add w22, w22, #1
    b h264_decode_intra_mb.i4_m_loop

h264_decode_intra_mb.i4_hdr:
// 2. intra_chroma_pred_mode + coded_block_pattern + optional mb_qp_delta
    mov x0, x19
    call h264_read_chroma_mode
    cmp w8, #3
    b.hi h264_decode_intra_mb.fail
    str w8, [x28, #4]
    strb w8, [x21, #280]    // mov [r12 + MBI_CHROMA_MODE], al

    mov x0, x19
    mov w1, #1    // is_intra = 1
    call h264_read_cbp
    cmp w8, #0
    b.mi h264_decode_intra_mb.fail
    mov w3, w8
    and w3, w3, #0xf
    str w3, [x28, #8]    // cbp_luma
    lsr w8, w8, #4
    str w8, [x28, #12]    // cbp_chroma
    strb w3, [x21, #4]    // mov [r12 + MBI_CBP_L], cl
    strb w8, [x21, #5]    // mov [r12 + MBI_CBP_C], al

    orr w3, w3, w8
    cmp w3, #0
    b.eq h264_decode_intra_mb.i4_qp_zero
    mov x0, x19
    call h264_update_qp
    b h264_decode_intra_mb.i4_qp_done
h264_decode_intra_mb.i4_qp_zero:
    str wzr, [x19, #3420]    // mov dword [rbx + H_LAST_QP_DELTA], 0
h264_decode_intra_mb.i4_qp_done:
    ldr w8, [x19, #156]    // mov eax, [rbx + H_CUR_QP]
    strb w8, [x21, #1]    // mov [r12 + MBI_QP], al

// 3. Predict + decode residual + reconstruct each 4x4 block in double-Z order!
    mov w22, #0    // k = 0..15
h264_decode_intra_mb.i4_rec_loop:
    cmp w22, #16
    b.hs h264_decode_intra_mb.intra_chroma
    adrp x4, h264_blk_bx
    add x4, x4, :lo12:h264_blk_bx
    ldrb w23, [x4, x22]    // bx
    adrp x5, h264_blk_by
    add x5, x5, :lo12:h264_blk_by
    ldrb w24, [x5, x22]    // by

// Compute 4x4 subblock avail_mask: bit0=L, bit1=T, bit2=TR, bit3=TL
    ldr w4, [x19, #1188]    // mov r8d, [rbx + H_MB_AVAIL]
    mov w3, #0
// Left
    cbnz w23, h264_decode_intra_mb.av_l1
    tst w4, #0x1
    b.eq h264_decode_intra_mb.av_t
h264_decode_intra_mb.av_l1:
    orr w3, w3, #0x1
h264_decode_intra_mb.av_t:
    cbnz w24, h264_decode_intra_mb.av_t1
    tst w4, #0x2
    b.eq h264_decode_intra_mb.av_tr
h264_decode_intra_mb.av_t1:
    orr w3, w3, #0x2
h264_decode_intra_mb.av_tr:
    cbnz w24, h264_decode_intra_mb.av_tr_in
// by == 0: bx < 3 -> mb_top; bx == 3 -> mb_tr
    cmp w23, #3
    b.eq h264_decode_intra_mb.av_tr_mbtr
    tst w4, #0x2
    b.eq h264_decode_intra_mb.av_tl
    orr w3, w3, #0x4
    b h264_decode_intra_mb.av_tl
h264_decode_intra_mb.av_tr_mbtr:
    tst w4, #0x4
    b.eq h264_decode_intra_mb.av_tl
    orr w3, w3, #0x4
    b h264_decode_intra_mb.av_tl
h264_decode_intra_mb.av_tr_in:
// by > 0: available iff (bx==0) || (bx==2) || (bx==1 && by==2)
    tst w23, #0x1
    b.eq h264_decode_intra_mb.av_tr_yes
    cmp w23, #1
    b.ne h264_decode_intra_mb.av_tl
    cmp w24, #2
    b.ne h264_decode_intra_mb.av_tl
h264_decode_intra_mb.av_tr_yes:
    orr w3, w3, #0x4
h264_decode_intra_mb.av_tl:
    cbz w23, h264_decode_intra_mb.av_tl_x0
    cbnz w24, h264_decode_intra_mb.av_tl_yes
    tst w4, #0x2    // bx>0, by==0 -> top avail
    b.eq h264_decode_intra_mb.av_done
    b h264_decode_intra_mb.av_tl_yes
h264_decode_intra_mb.av_tl_x0:
    cbnz w24, h264_decode_intra_mb.av_tl_ygt0
    tst w4, #0x8    // bx==0, by==0 -> mb_tl avail
    b.eq h264_decode_intra_mb.av_done
    b h264_decode_intra_mb.av_tl_yes
h264_decode_intra_mb.av_tl_ygt0:
    tst w4, #0x1    // bx==0, by>0 -> left avail
    b.eq h264_decode_intra_mb.av_done
h264_decode_intra_mb.av_tl_yes:
    orr w3, w3, #0x8
h264_decode_intra_mb.av_done:
// Compute subblock dst_y = y_mb + by*4*y_stride + bx*4
    ldr w1, [x19, #88]    // mov esi, [rbx + H_Y_STRIDE]
    mov w8, w24
    lsl w8, w8, #2
    mul x8, x1, x8
    add x0, x8, x23, lsl #2
    ldr x15, [x28, #16]
    add x0, x0, x15
    str x0, [x28, #-8]!    // save subblock dst

    adrp x5, h264_blk_ras
    add x5, x5, :lo12:h264_blk_ras
    ldrb w8, [x5, x22]
    add x16, x21, x8    // movzx edx, byte [r12 + MBI_I4_MODE + rax]
    ldrb w2, [x16, #32]
    call h264_pred_4x4

    ldr x1, [x28], #8    // subblock dst
    mov w3, w22
    lsr w3, w3, #2
    add x16, x28, #8    // cbp_luma bit for 8x8 quadrant
    asr w11, w3, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w3
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_decode_intra_mb.i4_rec_n

    str x1, [x28, #-8]!
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_intra_mb.i4_res_cabac
    mov x0, x19
    mov w1, w23
    mov w2, w24
    call h264_get_nc_y
    mov x0, x19
    mov w1, w8
    mov w2, #16
    mov w3, #0
    add x4, x19, #960    // lea r8, [rbx + H_COEFF_BLK]
    call h264_cavlc_block
    b h264_decode_intra_mb.i4_res_got
h264_decode_intra_mb.i4_res_cabac:
    mov x0, x19
    mov w1, #2    // cat 2 = Luma 4x4
    mov w2, w23
    mov w3, w24
    add x4, x19, #960    // lea r8, [rbx + H_COEFF_BLK]
    call h264_cabac_block
h264_decode_intra_mb.i4_res_got:
    ldr x1, [x28], #8
    adrp x5, h264_blk_ras
    add x5, x5, :lo12:h264_blk_ras
    ldrb w3, [x5, x22]
    add x16, x21, x3    // mov [r12 + MBI_NZ_Y + rcx], al
    strb w8, [x16, #8]
    cbz w8, h264_decode_intra_mb.i4_rec_n

    str x1, [x28, #-8]!
    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    ldr w1, [x19, #156]    // mov esi, [rbx + H_CUR_QP]
    mov w2, #0
    call h264_dequant_4x4
    ldr x1, [x28], #8
    add x0, x19, #960    // lea rdi, [rbx + H_COEFF_BLK]
    ldr w2, [x19, #88]    // mov edx, [rbx + H_Y_STRIDE]
    call h264_idct4x4_add

h264_decode_intra_mb.i4_rec_n:
    add w22, w22, #1
    b h264_decode_intra_mb.i4_rec_loop

// --- Shared Chroma Intra Prediction + Chroma Residual ---
h264_decode_intra_mb.intra_chroma:
    ldr x0, [x28, #24]    // u_mb
    ldr w1, [x19, #92]    // mov esi, [rbx + H_UV_STRIDE]
    ldr w2, [x28, #4]    // chroma_mode
    ldr w3, [x19, #1188]    // mov ecx, [rbx + H_MB_AVAIL]
    call h264_pred_chroma8x8

    ldr x0, [x28, #32]    // v_mb
    ldr w1, [x19, #92]    // mov esi, [rbx + H_UV_STRIDE]
    ldr w2, [x28, #4]
    ldr w3, [x19, #1188]    // mov ecx, [rbx + H_MB_AVAIL]
    call h264_pred_chroma8x8

    mov x0, x19
    ldr w1, [x28, #12]    // cbp_chroma
    call h264_decode_chroma_residual
    b h264_decode_intra_mb.ok

// --- I_PCM (intra_type == 25) ---
h264_decode_intra_mb.ipcm:
    mov w14, #2    // mov byte [r12 + MBI_TYPE], 2
    strb w14, [x21]
    strb wzr, [x21, #1]    // mov byte [r12 + MBI_QP], 0
    mov w14, #15    // mov byte [r12 + MBI_CBP_L], 15
    strb w14, [x21, #4]
    mov w14, #2    // mov byte [r12 + MBI_CBP_C], 2
    strb w14, [x21, #5]
    mov w14, #0x1ffff    // mov dword [r12 + MBI_CBF_Y], 0x1FFFF
    str w14, [x21, #272]
    mov w14, #1023    // mov dword [r12 + MBI_CBF_UV], 0x3FF
    str w14, [x21, #276]
    str wzr, [x19, #3420]    // mov dword [rbx + H_LAST_QP_DELTA], 0
    mov x8, #0x1010101010101010
    str x8, [x21, #8]    // mov [r12 + MBI_NZ_Y], rax
    str x8, [x21, #16]    // mov [r12 + MBI_NZ_Y + 8], rax
    str x8, [x21, #24]    // mov [r12 + MBI_NZ_UV], rax
// Byte-align bitstream
    ldr w8, [x19, #8]    // mov eax, [rbx + H_BS_BITPOS]
    add w8, w8, #7
    and w8, w8, #0xfffffff8
    str w8, [x19, #8]    // mov [rbx + H_BS_BITPOS], eax
// Copy 16x16 Y
    ldr x23, [x28, #16]
    ldrsw x24, [x19, #88]    // movsxd r15, dword [rbx + H_Y_STRIDE]
    mov w22, #0
h264_decode_intra_mb.pcm_y:
    cmp w22, #16
    b.hs h264_decode_intra_mb.pcm_u_init
    mov w3, #0
h264_decode_intra_mb.pcm_yx:
    cmp w3, #16
    b.hs h264_decode_intra_mb.pcm_yn
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, #8
    call bs_read_bits
    ldr x3, [x28], #8
    strb w8, [x23, x3]
    add w3, w3, #1
    b h264_decode_intra_mb.pcm_yx
h264_decode_intra_mb.pcm_yn:
    add x23, x23, x24
    add w22, w22, #1
    b h264_decode_intra_mb.pcm_y
h264_decode_intra_mb.pcm_u_init:
    ldr x23, [x28, #24]
    ldrsw x24, [x19, #92]    // movsxd r15, dword [rbx + H_UV_STRIDE]
    mov w22, #0
h264_decode_intra_mb.pcm_u:
    cmp w22, #8
    b.hs h264_decode_intra_mb.pcm_v_init
    mov w3, #0
h264_decode_intra_mb.pcm_ux:
    cmp w3, #8
    b.hs h264_decode_intra_mb.pcm_un
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, #8
    call bs_read_bits
    ldr x3, [x28], #8
    strb w8, [x23, x3]
    add w3, w3, #1
    b h264_decode_intra_mb.pcm_ux
h264_decode_intra_mb.pcm_un:
    add x23, x23, x24
    add w22, w22, #1
    b h264_decode_intra_mb.pcm_u
h264_decode_intra_mb.pcm_v_init:
    ldr x23, [x28, #32]
    mov w22, #0
h264_decode_intra_mb.pcm_v:
    cmp w22, #8
    b.hs h264_decode_intra_mb.pcm_done
    mov w3, #0
h264_decode_intra_mb.pcm_vx:
    cmp w3, #8
    b.hs h264_decode_intra_mb.pcm_vn
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, #8
    call bs_read_bits
    ldr x3, [x28], #8
    strb w8, [x23, x3]
    add w3, w3, #1
    b h264_decode_intra_mb.pcm_vx
h264_decode_intra_mb.pcm_vn:
    add x23, x23, x24
    add w22, w22, #1
    b h264_decode_intra_mb.pcm_v
h264_decode_intra_mb.pcm_done:
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbz w14, h264_decode_intra_mb.ok
// Re-initialize CABAC arithmetic engine after I_PCM raw bytes
    mov w14, #510    // mov dword [rbx + H_CABAC_RANGE], 510
    str w14, [x19, #3440]
    mov x0, x19
    mov w1, #9
    call bs_read_bits
    str w8, [x19, #3444]    // mov [rbx + H_CABAC_OFFSET], eax
    b h264_decode_intra_mb.ok

h264_decode_intra_mb.ok:
    mov w8, #0
    b h264_decode_intra_mb.out
h264_decode_intra_mb.fail:
    mov x8, #-1
h264_decode_intra_mb.out:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: h264_read_add_mvd(rdi=ctx, esi=packed_mvp) -> eax = packed mv
h264_read_add_mvd:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov x0, x19
    call bs_read_se    // mvdx
    sxth w3, w21
    add w8, w8, w3
    mov w22, w8    // mvx
    mov x0, x19
    call bs_read_se    // mvdy
    asr w21, w21, #16
    add w8, w8, w21    // mvy
    lsl w8, w8, #16
    and w22, w22, #0xffff
    orr w8, w8, w22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_decode_p_skip_mb(rdi=ctx)
h264_decode_p_skip_mb:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    ldr x21, [x19, #312]    // mov r12, [rbx + H_CUR_MB_PTR]
    mov w14, #7    // mov byte [r12 + MBI_TYPE], 7
    strb w14, [x21]
    strb wzr, [x21, #6]    // mov byte [r12 + MBI_IS_INTRA], 0
    mov w14, #1    // mov byte [r12 + MBI_IS_SKIP], 1
    strb w14, [x21, #281]
    str wzr, [x19, #3420]    // mov dword [rbx + H_LAST_QP_DELTA], 0
    ldr w8, [x19, #156]    // mov eax, [rbx + H_CUR_QP]
    strb w8, [x21, #1]    // mov [r12 + MBI_QP], al

// Check P_Skip zero-MV condition (Section 8.4.1.1)
    mov x0, x19
    mov w1, #-1
    mov w2, #0
    call h264_get_nb_mv
    cbz w3, h264_decode_p_skip_mb.zero_mv
    cbnz w2, h264_decode_p_skip_mb.chk_b
    cbz w8, h264_decode_p_skip_mb.zero_mv
h264_decode_p_skip_mb.chk_b:
    mov x0, x19
    mov w1, #0
    mov w2, #-1
    call h264_get_nb_mv
    cbz w3, h264_decode_p_skip_mb.zero_mv
    cbnz w2, h264_decode_p_skip_mb.use_mvp
    cbz w8, h264_decode_p_skip_mb.zero_mv
h264_decode_p_skip_mb.use_mvp:
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #0
    mov w5, #0
    call h264_predict_mv
    mov w22, w8
    b h264_decode_p_skip_mb.do_mc
h264_decode_p_skip_mb.zero_mv:
    mov w22, #0
h264_decode_p_skip_mb.do_mc:
    str xzr, [x28, #-8]!    // ref = 0
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #4
    mov w5, w22
    call h264_store_part_mv
    add x28, x28, #8

    str x22, [x28, #-8]!    // packed_mv
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #4
    mov w5, #0    // ref = 0
    call h264_mc_partition
    add x28, x28, #8

    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_decode_p_mb(rdi=ctx, esi=p_mb_type) -> rax (0/-1)
h264_decode_p_mb:
    cmp w1, #5
    b.lo h264_decode_p_mb.is_inter
    sub w1, w1, #5
    b h264_decode_intra_mb

h264_decode_p_mb.is_inter:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
// [rsp+0]  = p_mb_type
// [rsp+4]  = ref0
// [rsp+8]  = ref1
// [rsp+12] = num_ref_l0_minus1
// [rsp+16] = cbp_luma
// [rsp+20] = cbp_chroma

    mov x19, x0
    str w1, [x28]
    ldr x21, [x19, #312]    // mov r12, [rbx + H_CUR_MB_PTR]
    add w8, w1, #3
    strb w8, [x21]    // mov [r12 + MBI_TYPE], al
    strb wzr, [x21, #6]    // mov byte [r12 + MBI_IS_INTRA], 0
    ldr w8, [x19, #148]    // mov eax, [rbx + H_NUM_REF_L0]
    sub w8, w8, #1
    str w8, [x28, #12]

    cbz w1, h264_decode_p_mb.p_16x16
    cmp w1, #1
    b.eq h264_decode_p_mb.p_16x8
    cmp w1, #2
    b.eq h264_decode_p_mb.p_8x16
    b h264_decode_p_mb.p_8x8

// --- P_L0_16x16 ---
h264_decode_p_mb.p_16x16:
    mov w22, #0    // ref0 = 0
    ldr w14, [x28, #12]
    cmp w14, #0
    b.le h264_decode_p_mb.p16_mv
    mov x0, x19
    mov w1, #0
    mov w2, #0
    ldr w3, [x28, #12]
    call h264_read_ref_idx
    mov w22, w8
h264_decode_p_mb.p16_mv:
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, w22
    mov w5, #0
    call h264_predict_mv
    mov w5, w8
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #4
    call h264_read_mvd_part
    mov w23, w8
    str x22, [x28, #-8]!
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #4
    mov w5, w23
    call h264_store_part_mv
    add x28, x28, #8
    str x23, [x28, #-8]!
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #4
    mov w5, w22
    call h264_mc_partition
    add x28, x28, #8
    b h264_decode_p_mb.inter_res

// --- P_L0_L0_16x8 ---
h264_decode_p_mb.p_16x8:
    str wzr, [x28, #4]
    str wzr, [x28, #8]
    ldr w14, [x28, #12]
    cmp w14, #0
    b.le h264_decode_p_mb.p168_mv
    mov x0, x19
    mov w1, #0
    mov w2, #0
    ldr w3, [x28, #12]
    call h264_read_ref_idx
    str w8, [x28, #4]
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #2
    mov w5, w8
    call h264_fill_part_ref
    mov x0, x19
    mov w1, #0
    mov w2, #2
    ldr w3, [x28, #12]
    call h264_read_ref_idx
    str w8, [x28, #8]
h264_decode_p_mb.p168_mv:
// Top 16x8 (dir_mode = 1 -> B)
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    ldr w4, [x28, #4]
    mov w5, #1
    call h264_predict_mv
    mov w5, w8
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #2
    call h264_read_mvd_part
    mov w23, w8
    ldr w8, [x28, #4]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #2
    mov w5, w23
    call h264_store_part_mv
    add x28, x28, #8
    ldr w5, [x28, #4]
    str x23, [x28, #-8]!
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #2
    call h264_mc_partition
    add x28, x28, #8

// Bottom 16x8 (dir_mode = 2 -> A)
    mov x0, x19
    mov w1, #0
    mov w2, #2
    mov w3, #4
    ldr w4, [x28, #8]
    mov w5, #2
    call h264_predict_mv
    mov w5, w8
    mov x0, x19
    mov w1, #0
    mov w2, #2
    mov w3, #4
    mov w4, #2
    call h264_read_mvd_part
    mov w23, w8
    ldr w8, [x28, #8]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, #0
    mov w2, #2
    mov w3, #4
    mov w4, #2
    mov w5, w23
    call h264_store_part_mv
    add x28, x28, #8
    ldr w5, [x28, #8]
    str x23, [x28, #-8]!
    mov x0, x19
    mov w1, #0
    mov w2, #2
    mov w3, #4
    mov w4, #2
    call h264_mc_partition
    add x28, x28, #8
    b h264_decode_p_mb.inter_res

// --- P_L0_L0_8x16 ---
h264_decode_p_mb.p_8x16:
    str wzr, [x28, #4]
    str wzr, [x28, #8]
    ldr w14, [x28, #12]
    cmp w14, #0
    b.le h264_decode_p_mb.p816_mv
    mov x0, x19
    mov w1, #0
    mov w2, #0
    ldr w3, [x28, #12]
    call h264_read_ref_idx
    str w8, [x28, #4]
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #2
    mov w4, #4
    mov w5, w8
    call h264_fill_part_ref
    mov x0, x19
    mov w1, #2
    mov w2, #0
    ldr w3, [x28, #12]
    call h264_read_ref_idx
    str w8, [x28, #8]
h264_decode_p_mb.p816_mv:
// Left 8x16 (dir_mode = 3 -> A)
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #2
    ldr w4, [x28, #4]
    mov w5, #3
    call h264_predict_mv
    mov w5, w8
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #2
    mov w4, #4
    call h264_read_mvd_part
    mov w23, w8
    ldr w8, [x28, #4]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #2
    mov w4, #4
    mov w5, w23
    call h264_store_part_mv
    add x28, x28, #8
    ldr w5, [x28, #4]
    str x23, [x28, #-8]!
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #2
    mov w4, #4
    call h264_mc_partition
    add x28, x28, #8

// Right 8x16 (dir_mode = 4 -> C)
    mov x0, x19
    mov w1, #2
    mov w2, #0
    mov w3, #2
    ldr w4, [x28, #8]
    mov w5, #4
    call h264_predict_mv
    mov w5, w8
    mov x0, x19
    mov w1, #2
    mov w2, #0
    mov w3, #2
    mov w4, #4
    call h264_read_mvd_part
    mov w23, w8
    ldr w8, [x28, #8]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, #2
    mov w2, #0
    mov w3, #2
    mov w4, #4
    mov w5, w23
    call h264_store_part_mv
    add x28, x28, #8
    ldr w5, [x28, #8]
    str x23, [x28, #-8]!
    mov x0, x19
    mov w1, #2
    mov w2, #0
    mov w3, #2
    mov w4, #4
    call h264_mc_partition
    add x28, x28, #8
    b h264_decode_p_mb.inter_res

// --- P_8x8 (type 3) / P_8x8ref0 (type 4) ---
h264_decode_p_mb.p_8x8:
// 1. Read 4 sub_mb_types
    mov w22, #0
h264_decode_p_mb.p8_st:
    cmp w22, #4
    b.hs h264_decode_p_mb.p8_refs_init
    mov x0, x19
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_p_mb.p8_st_cabac
    call bs_read_ue
    b h264_decode_p_mb.p8_st_got
h264_decode_p_mb.p8_st_cabac:
    call cabac_dec_p_sub_mb_type
h264_decode_p_mb.p8_st_got:
    cmp w8, #3
    b.hi h264_decode_p_mb.fail
    add x16, x19, x22, lsl #2    // mov [rbx + H_SUB_TYPES + r13*4], eax
    str w8, [x16, #1152]
    add w22, w22, #1
    b h264_decode_p_mb.p8_st

h264_decode_p_mb.p8_refs_init:
// 2. Read 4 ref_idx_l0 if type == 3 && num_ref_l0 > 1 (fill MBI_REF immediately for CABAC!)
    mov w22, #0
h264_decode_p_mb.p8_ref:
    cmp w22, #4
    b.hs h264_decode_p_mb.p8_mvs_init
    mov w8, #0
    ldr w14, [x28]
    cmp w14, #3
    b.ne h264_decode_p_mb.p8_rset
    ldr w14, [x28, #12]
    cmp w14, #0
    b.le h264_decode_p_mb.p8_rset
    mov w1, w22
    and w1, w1, #0x1
    lsl w1, w1, #1
    mov w2, w22
    and w2, w2, #0x2
    mov x0, x19
    ldr w3, [x28, #12]
    call h264_read_ref_idx
h264_decode_p_mb.p8_rset:
    add x16, x19, x22, lsl #2    // mov [rbx + H_SUB_REFS + r13*4], eax
    str w8, [x16, #1168]
    mov w1, w22
    and w1, w1, #0x1
    lsl w1, w1, #1
    mov w2, w22
    and w2, w2, #0x2
    mov x0, x19
    mov w3, #2
    mov w4, #2
    mov w5, w8
    call h264_fill_part_ref
    add w22, w22, #1
    b h264_decode_p_mb.p8_ref

h264_decode_p_mb.p8_mvs_init:
// 3. Decode MVs and run MC for each of the 4 8x8 sub-MBs
    mov w22, #0    // sub = 0..3
h264_decode_p_mb.p8_sub:
    cmp w22, #4
    b.hs h264_decode_p_mb.inter_res
    mov w23, w22
    and w23, w23, #0x1
    lsl w23, w23, #1    // sbx = (sub & 1) * 2
    mov w24, w22
    and w24, w24, #0x2    // sby = (sub >> 1) * 2
    add x16, x19, x22, lsl #2    // mov eax, [rbx + H_SUB_TYPES + r13*4]
    ldr w8, [x16, #1152]
    str w8, [x28, #4]    // sub_type
    mov w20, #0    // sub-part index p
    mov w3, #1
    cbz w8, h264_decode_p_mb.p8_p_loop
    mov w3, #2
    cmp w8, #3
    b.lo h264_decode_p_mb.p8_p_loop
    mov w3, #4
h264_decode_p_mb.p8_p_loop:
    cmp w20, w3
    b.hs h264_decode_p_mb.p8_sub_next
    str x3, [x28, #-8]!
    ldr w8, [x28, #12]    // sub_type
    mov w1, w23    // px
    mov w2, w24    // py
    mov w3, #2    // bw
    mov w4, #2    // bh
    cbz w8, h264_decode_p_mb.p8_go
    cmp w8, #1
    b.eq h264_decode_p_mb.p8_8x4
    cmp w8, #2
    b.eq h264_decode_p_mb.p8_4x8
    mov w3, #1
    mov w4, #1
    mov w8, w20
    and w8, w8, #0x1
    add w1, w1, w8
    mov w8, w20
    lsr w8, w8, #1
    add w2, w2, w8
    b h264_decode_p_mb.p8_go
h264_decode_p_mb.p8_8x4:
    mov w4, #1
    add w2, w2, w20
    b h264_decode_p_mb.p8_go
h264_decode_p_mb.p8_4x8:
    mov w3, #1
    add w1, w1, w20
h264_decode_p_mb.p8_go:
    stp x2, x1, [x28, #-16]!
    stp x4, x3, [x28, #-16]!
    add x16, x19, x22, lsl #2    // mov r8d, [rbx + H_SUB_REFS + r13*4]
    ldr w4, [x16, #1168]
    mov w5, #0
    mov x0, x19
    call h264_predict_mv
    mov w5, w8    // mvp
    ldr x4, [x28]    // bh
    ldr x3, [x28, #8]    // bw
    ldr x2, [x28, #16]    // py
    ldr x1, [x28, #24]    // px
    mov x0, x19
    call h264_read_mvd_part
    mov w5, w8    // mv
    ldr x4, [x28], #8    // bh
    ldr x3, [x28], #8    // bw
    ldr x2, [x28], #8    // py
    ldr x1, [x28], #8    // px
    stp x2, x1, [x28, #-16]!
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    add x16, x19, x22, lsl #2    // mov eax, [rbx + H_SUB_REFS + r13*4]
    ldr w8, [x16, #1168]
    str x8, [x28, #-8]!
    mov x0, x19
    call h264_store_part_mv
    add x28, x28, #8
    ldr x5, [x28], #8    // mv
    ldr x4, [x28], #8    // bh
    ldr x3, [x28], #8    // bw
    ldr x2, [x28], #8    // py
    ldr x1, [x28], #8    // px
    str x5, [x28, #-8]!    // packed_mv
    mov x0, x19
    add x16, x19, x22, lsl #2    // mov r9d, [rbx + H_SUB_REFS + r13*4]
    ldr w5, [x16, #1168]
    call h264_mc_partition
    add x28, x28, #8
    ldr x3, [x28], #8
    add w20, w20, #1
    b h264_decode_p_mb.p8_p_loop

h264_decode_p_mb.p8_sub_next:
    add w22, w22, #1
    b h264_decode_p_mb.p8_sub

// --- Inter Residual (CBP + optional mb_qp_delta + Luma + Chroma) ---
h264_decode_p_mb.inter_res:
    mov x0, x19
    mov w1, #0    // is_intra = 0
    call h264_read_cbp
    cmp w8, #0
    b.mi h264_decode_p_mb.fail
    mov w3, w8
    and w3, w3, #0xf
    str w3, [x28, #16]    // cbp_luma
    lsr w8, w8, #4
    str w8, [x28, #20]    // cbp_chroma
    strb w3, [x21, #4]    // mov [r12 + MBI_CBP_L], cl
    strb w8, [x21, #5]    // mov [r12 + MBI_CBP_C], al

    orr w3, w3, w8
    cmp w3, #0
    b.eq h264_decode_p_mb.ir_qp_zero
    mov x0, x19
    call h264_update_qp
    b h264_decode_p_mb.ir_qp_done
h264_decode_p_mb.ir_qp_zero:
    str wzr, [x19, #3420]    // mov dword [rbx + H_LAST_QP_DELTA], 0
h264_decode_p_mb.ir_qp_done:
    ldr w8, [x19, #156]    // mov eax, [rbx + H_CUR_QP]
    strb w8, [x21, #1]    // mov [r12 + MBI_QP], al

    mov x0, x19
    ldr w1, [x28, #16]
    call h264_decode_inter_luma_residual

    mov x0, x19
    ldr w1, [x28, #20]
    call h264_decode_chroma_residual

    mov w8, #0
    b h264_decode_p_mb.out
h264_decode_p_mb.fail:
    mov x8, #-1
h264_decode_p_mb.out:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// RefPicList0 Builder, Slice Header & Slice Decoder
// ============================================================================

// Internal: h264_build_ref_list0(rdi=ctx)
// Populates H_REF_L0 with active DPB slot indices sorted by descending H_FRAME_AGE.
h264_build_ref_list0:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, #0    // cnt = 0
    mov w3, #0
h264_build_ref_list0.collect:
    ldr w15, [x19, #264]    // cmp ecx, [rbx + H_DPB_COUNT]
    cmp w3, w15
    b.hs h264_build_ref_list0.sort
    lsl x8, x3, #5    // imul rax, rcx, DPB_SLOT_SIZE
    // cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    add x16, x19, x8
    ldr w14, [x16, #328]
    cbz w14, h264_build_ref_list0.c_next
    add x16, x19, x21, lsl #2    // mov [rbx + H_REF_L0 + r12*4], ecx
    str w3, [x16, #832]
    add w21, w21, #1
h264_build_ref_list0.c_next:
    add w3, w3, #1
    b h264_build_ref_list0.collect

h264_build_ref_list0.sort:
    str w21, [x19, #268]    // mov [rbx + H_REF_L0_CNT], r12d
// Simple insertion sort by descending DPB_AGE (cnt <= 16)
    mov w3, #1
h264_build_ref_list0.s_out:
    cmp w3, w21
    b.hs h264_build_ref_list0.check_empty
    mov w2, w3
h264_build_ref_list0.s_in:
    cbz w2, h264_build_ref_list0.s_next
    add x16, x19, x2, lsl #2    // mov r8d, [rbx + H_REF_L0 + rdx*4 - 4]
    ldr w4, [x16, #828]
    add x16, x19, x2, lsl #2    // mov r9d, [rbx + H_REF_L0 + rdx*4]
    ldr w5, [x16, #832]
    lsl x9, x4, #5    // imul r10, r8, DPB_SLOT_SIZE
    lsl x10, x5, #5    // imul r11, r9, DPB_SLOT_SIZE
    add x16, x19, x9    // mov eax, [rbx + H_DPB_SLOTS + r10 + DPB_AGE]
    ldr w8, [x16, #336]
    add x16, x19, x10    // cmp eax, [rbx + H_DPB_SLOTS + r11 + DPB_AGE]
    ldr w15, [x16, #336]
    cmp w8, w15
    b.ge h264_build_ref_list0.s_next
    add x16, x19, x2, lsl #2    // mov [rbx + H_REF_L0 + rdx*4 - 4], r9d
    str w5, [x16, #828]
    add x16, x19, x2, lsl #2    // mov [rbx + H_REF_L0 + rdx*4], r8d
    str w4, [x16, #832]
    sub w2, w2, #1
    b h264_build_ref_list0.s_in
h264_build_ref_list0.s_next:
    add w3, w3, #1
    b h264_build_ref_list0.s_out

h264_build_ref_list0.check_empty:
    cbnz w21, h264_build_ref_list0.done
// Safety fallback: point ref0 at DPB slot 0
    str wzr, [x19, #832]    // mov dword [rbx + H_REF_L0], 0
    mov w14, #1    // mov dword [rbx + H_REF_L0_CNT], 1
    str w14, [x19, #268]
h264_build_ref_list0.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_decode_slice(rdi=ctx, rsi=nal_payload, edx=payload_len, ecx=nal_type, r8d=nal_ref_idc)
// -> rax = 0 ok, -1 err
h264_decode_slice:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24

    mov x19, x0
    // cmp dword [rbx + H_SPS_VALID], 0
    ldr w14, [x19, #32]
    cbz w14, h264_decode_slice.fail
    // cmp dword [rbx + H_PPS_VALID], 0
    ldr w14, [x19, #96]
    cbz w14, h264_decode_slice.fail

    str w3, [x19, #128]    // mov [rbx + H_NAL_TYPE], ecx
    str w4, [x19, #132]    // mov [rbx + H_NAL_REF_IDC], r8d

    call h264_rbsp_unescape
    cmp w8, #0
    b.le h264_decode_slice.fail
    mov x0, x19
    ldr x1, [x19, #192]    // mov rsi, [rbx + H_RBSP_PTR]
    mov w2, w8
    call bs_init

// --- Parse Slice Header ---
    mov x0, x19
    call bs_read_ue    // first_mb_in_slice
    ldr w15, [x19, #64]    // cmp eax, [rbx + H_MB_COUNT]
    cmp w8, w15
    b.hs h264_decode_slice.fail
    str w8, [x19, #136]    // mov [rbx + H_FIRST_MB], eax

    mov x0, x19
    call bs_read_ue    // slice_type
    cmp w8, #5
    b.lo h264_decode_slice.st_ok
    sub w8, w8, #5
h264_decode_slice.st_ok:
    // P-slice
    cbz w8, h264_decode_slice.st_valid
    cmp w8, #1    // B-slice
    b.eq h264_decode_slice.st_valid
    cmp w8, #2    // I-slice
    b.ne h264_decode_slice.fail
h264_decode_slice.st_valid:
    str w8, [x19, #140]    // mov [rbx + H_SLICE_TYPE], eax
    str wzr, [x19, #3432]    // mov dword [rbx + H_W_USE], 0
    str wzr, [x19, #3436]    // mov dword [rbx + H_MMCO_DEL_CNT], 0
    str wzr, [x19, #3380]    // mov dword [rbx + H_CABAC_INIT_IDC], 0

    mov x0, x19
    call bs_read_ue    // pic_parameter_set_id

    mov x0, x19
    ldr w1, [x19, #40]    // mov esi, [rbx + H_LOG2_MAX_FNUM]
    call bs_read_bits    // frame_num
    str w8, [x19, #144]    // mov [rbx + H_FRAME_NUM], eax

// field_pic_flag if !frame_mbs_only
    mov w21, #0    // field_pic_flag = 0
    // cmp dword [rbx + H_FRAME_MBS_ONLY], 0
    ldr w14, [x19, #68]
    cbnz w14, h264_decode_slice.chk_idr
    mov x0, x19
    mov w1, #1
    call bs_read_bits
    mov w21, w8
    cbz w8, h264_decode_slice.chk_idr
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // bottom_field_flag

h264_decode_slice.chk_idr:
    ldr w14, [x19, #128]    // cmp dword [rbx + H_NAL_TYPE], 5
    cmp w14, #5
    b.ne h264_decode_slice.chk_poc
    mov w14, #1    // mov dword [rbx + H_IDR_FLAG], 1
    str w14, [x19, #296]
    str wzr, [x19, #3400]    // mov dword [rbx + H_PREV_POC_MSB], 0
    str wzr, [x19, #3404]    // mov dword [rbx + H_PREV_POC_LSB], 0
    mov x0, x19
    call bs_read_ue    // idr_pic_id

h264_decode_slice.chk_poc:
    ldr w8, [x19, #44]    // mov eax, [rbx + H_POC_TYPE]
    cbz w8, h264_decode_slice.poc0
    cmp w8, #1
    b.ne h264_decode_slice.poc2
    // cmp dword [rbx + H_DELTA_PIC_ZERO], 0
    ldr w14, [x19, #276]
    cbnz w14, h264_decode_slice.chk_red
    mov x0, x19
    call bs_read_se
    // cmp dword [rbx + H_BOT_FIELD_POC], 0
    ldr w14, [x19, #124]
    cbz w14, h264_decode_slice.chk_red
    cbnz w21, h264_decode_slice.chk_red
    mov x0, x19
    call bs_read_se
    b h264_decode_slice.chk_red
h264_decode_slice.poc2:
    ldr w8, [x19, #144]    // mov eax, [rbx + H_FRAME_NUM]
    lsl w8, w8, #1
    str w8, [x19, #3396]    // mov [rbx + H_CUR_POC], eax
    b h264_decode_slice.chk_red
h264_decode_slice.poc0:
    mov x0, x19
    ldr w1, [x19, #48]    // mov esi, [rbx + H_LOG2_MAX_POC]
    call bs_read_bits    // pic_order_cnt_lsb
    mov w22, w8    // lsb
    // cmp dword [rbx + H_BOT_FIELD_POC], 0
    ldr w14, [x19, #124]
    cbz w14, h264_decode_slice.poc0_calc
    cbnz w21, h264_decode_slice.poc0_calc
    mov x0, x19
    call bs_read_se    // delta_pic_order_cnt_bottom
h264_decode_slice.poc0_calc:
// ITU-T Section 8.2.1.1 POC Type 0 calculation
    ldr w3, [x19, #48]    // mov ecx, [rbx + H_LOG2_MAX_POC]
    mov w23, #1
    lsl w23, w23, w3    // MaxPocLsb
    mov w24, w23
    lsr w24, w24, #1    // MaxPocLsb / 2
    ldr w8, [x19, #3400]    // mov eax, [rbx + H_PREV_POC_MSB]
    ldr w2, [x19, #3404]    // mov edx, [rbx + H_PREV_POC_LSB]
    cmp w22, w2
    b.ge h264_decode_slice.poc0_ge
    mov w3, w2
    sub w3, w3, w22
    cmp w3, w24
    b.lt h264_decode_slice.poc0_set
    add w8, w8, w23
    b h264_decode_slice.poc0_set
h264_decode_slice.poc0_ge:
    mov w3, w22
    sub w3, w3, w2
    cmp w3, w24
    b.le h264_decode_slice.poc0_set
    sub w8, w8, w23
h264_decode_slice.poc0_set:
    add w3, w8, w22
    str w3, [x19, #3396]    // mov [rbx + H_CUR_POC], ecx
    // cmp dword [rbx + H_NAL_REF_IDC], 0
    ldr w14, [x19, #132]
    cbz w14, h264_decode_slice.chk_red
    str w8, [x19, #3400]    // mov [rbx + H_PREV_POC_MSB], eax
    str w22, [x19, #3404]    // mov [rbx + H_PREV_POC_LSB], r13d

h264_decode_slice.chk_red:
    // cmp dword [rbx + H_REDUNDANT_PIC], 0
    ldr w14, [x19, #120]
    cbz w14, h264_decode_slice.chk_pb_refs
    mov x0, x19
    call bs_read_ue

h264_decode_slice.chk_pb_refs:
// P-slice (0) and B-slice (1) reference list setup
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 2
    cmp w14, #2
    b.eq h264_decode_slice.ref_marking

// B-slice: direct_spatial_mv_pred_flag
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 1
    cmp w14, #1
    b.ne h264_decode_slice.pb_def_refs
    mov x0, x19
    mov w1, #1
    call bs_read_bits
    str w8, [x19, #3392]    // mov [rbx + H_DIRECT_SPATIAL], eax

h264_decode_slice.pb_def_refs:
    ldr w8, [x19, #100]    // mov eax, [rbx + H_DEF_NUM_REF_L0]
    add w8, w8, #1
    str w8, [x19, #148]    // mov [rbx + H_NUM_REF_L0], eax
    ldr w8, [x19, #3364]    // mov eax, [rbx + H_DEF_NUM_REF_L1]
    add w8, w8, #1
    str w8, [x19, #3384]    // mov [rbx + H_NUM_REF_L1], eax

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // num_ref_idx_active_override_flag
    cbz w8, h264_decode_slice.build_refs
    mov x0, x19
    call bs_read_ue    // num_ref_idx_l0_active_minus1
    cmp w8, #15
    b.ls h264_decode_slice.nr0_ok
    mov w8, #15
h264_decode_slice.nr0_ok:
    add w8, w8, #1
    str w8, [x19, #148]    // mov [rbx + H_NUM_REF_L0], eax
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 1
    cmp w14, #1
    b.ne h264_decode_slice.build_refs
    mov x0, x19
    call bs_read_ue    // num_ref_idx_l1_active_minus1
    cmp w8, #15
    b.ls h264_decode_slice.nr1_ok
    mov w8, #15
h264_decode_slice.nr1_ok:
    add w8, w8, #1
    str w8, [x19, #3384]    // mov [rbx + H_NUM_REF_L1], eax

h264_decode_slice.build_refs:
    mov x0, x19
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 1
    cmp w14, #1
    b.eq h264_decode_slice.build_rl_b
    call h264_build_ref_list0
    b h264_decode_slice.do_rplm
h264_decode_slice.build_rl_b:
    call h264_build_ref_lists_b

h264_decode_slice.do_rplm:
    mov x0, x19
    mov w1, #0    // list 0
    call h264_parse_rplm
    cbnz x8, h264_decode_slice.fail
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 1
    cmp w14, #1
    b.ne h264_decode_slice.chk_weights
    mov x0, x19
    mov w1, #1    // list 1
    call h264_parse_rplm
    cbnz x8, h264_decode_slice.fail

h264_decode_slice.chk_weights:
// pred_weight_table if (weighted_pred && P) || (weighted_bipred==1 && B)
    // cmp dword [rbx + H_SLICE_TYPE], 0
    ldr w14, [x19, #140]
    cbnz w14, h264_decode_slice.chk_wb
    // cmp dword [rbx + H_WEIGHTED_PRED], 0
    ldr w14, [x19, #3368]
    cbz w14, h264_decode_slice.ref_marking
    mov x0, x19
    call h264_parse_pred_weight_table
    b h264_decode_slice.ref_marking
h264_decode_slice.chk_wb:
    ldr w14, [x19, #3372]    // cmp dword [rbx + H_WEIGHTED_BIPRED], 1
    cmp w14, #1
    b.ne h264_decode_slice.ref_marking
    mov x0, x19
    call h264_parse_pred_weight_table

h264_decode_slice.ref_marking:
    // cmp dword [rbx + H_NAL_REF_IDC], 0
    ldr w14, [x19, #132]
    cbz w14, h264_decode_slice.cabac_idc
    ldr w14, [x19, #128]    // cmp dword [rbx + H_NAL_TYPE], 5
    cmp w14, #5
    b.ne h264_decode_slice.non_idr_mark
    mov x0, x19
    mov w1, #2    // no_output_of_prior_pics + long_term_ref
    call bs_read_bits
    b h264_decode_slice.cabac_idc
h264_decode_slice.non_idr_mark:
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // adaptive_ref_pic_marking_mode_flag
    cbz w8, h264_decode_slice.cabac_idc
h264_decode_slice.mmco_loop:
    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbnz w14, h264_decode_slice.fail
    mov x0, x19
    call bs_read_ue    // memory_management_control_operation
    cbz w8, h264_decode_slice.cabac_idc
    cmp w8, #1
    b.eq h264_decode_slice.mmco_1
    cmp w8, #5
    b.eq h264_decode_slice.mmco_loop
    cmp w8, #3
    b.eq h264_decode_slice.mmco_2ue
    cmp w8, #6
    b.hi h264_decode_slice.cabac_idc
    mov x0, x19
    call bs_read_ue
    b h264_decode_slice.mmco_loop
h264_decode_slice.mmco_1:
// Record short-term picNum to mark unused in h264_dpb_store
    mov x0, x19
    call bs_read_ue    // difference_of_pic_nums_minus1
    add w8, w8, #1
    ldr w3, [x19, #40]    // mov ecx, [rbx + H_LOG2_MAX_FNUM]
    mov w2, #1
    lsl w2, w2, w3    // MaxFrameNum
    sub w2, w2, #1    // mask
    ldr w3, [x19, #144]    // mov ecx, [rbx + H_FRAME_NUM]
    sub w3, w3, w8
    and w3, w3, w2    // target frame_num
    ldr w8, [x19, #3436]    // mov eax, [rbx + H_MMCO_DEL_CNT]
    cmp w8, #16
    b.hs h264_decode_slice.mmco_loop
    add x16, x19, x8, lsl #2    // mov [rbx + H_MMCO_DEL_PIC + rax*4], ecx
    str w3, [x16, #3528]
    ldr w14, [x19, #3436]    // inc dword [rbx + H_MMCO_DEL_CNT]
    add w14, w14, #1
    str w14, [x19, #3436]
    b h264_decode_slice.mmco_loop
h264_decode_slice.mmco_2ue:
    mov x0, x19
    call bs_read_ue
    mov x0, x19
    call bs_read_ue
    b h264_decode_slice.mmco_loop

h264_decode_slice.cabac_idc:
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbz w14, h264_decode_slice.slice_qp
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 2
    cmp w14, #2
    b.eq h264_decode_slice.slice_qp
    mov x0, x19
    call bs_read_ue    // cabac_init_idc (0..2)
    cmp w8, #2
    b.ls h264_decode_slice.cidc_ok
    mov w8, #2
h264_decode_slice.cidc_ok:
    str w8, [x19, #3380]    // mov [rbx + H_CABAC_INIT_IDC], eax

h264_decode_slice.slice_qp:
    mov x0, x19
    call bs_read_se    // slice_qp_delta
    add w8, w8, #26
    ldr w15, [x19, #104]    // add eax, [rbx + H_INIT_QP_M26]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_decode_slice.sq_hi
    mov w8, #0
h264_decode_slice.sq_hi:
    cmp w8, #51
    b.le h264_decode_slice.sq_ok
    mov w8, #51
h264_decode_slice.sq_ok:
    str w8, [x19, #152]    // mov [rbx + H_SLICE_QP], eax
    str w8, [x19, #156]    // mov [rbx + H_CUR_QP], eax

// Deblocking filter parameters
    str wzr, [x19, #160]    // mov dword [rbx + H_DEBLOCK_IDC], 0
    str wzr, [x19, #164]    // mov dword [rbx + H_ALPHA_OFF], 0
    str wzr, [x19, #168]    // mov dword [rbx + H_BETA_OFF], 0
    // cmp dword [rbx + H_DEBLOCK_CTRL], 0
    ldr w14, [x19, #112]
    cbz w14, h264_decode_slice.mb_loop_init
    mov x0, x19
    call bs_read_ue    // disable_deblocking_filter_idc
    cmp w8, #2
    b.hi h264_decode_slice.fail
    str w8, [x19, #160]    // mov [rbx + H_DEBLOCK_IDC], eax
    cmp w8, #1
    b.eq h264_decode_slice.mb_loop_init
    mov x0, x19
    call bs_read_se    // slice_alpha_c0_offset_div2
    lsl w8, w8, #1
    str w8, [x19, #164]    // mov [rbx + H_ALPHA_OFF], eax
    mov x0, x19
    call bs_read_se    // slice_beta_offset_div2
    lsl w8, w8, #1
    str w8, [x19, #168]    // mov [rbx + H_BETA_OFF], eax

h264_decode_slice.mb_loop_init:
    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbnz w14, h264_decode_slice.fail

    ldr w14, [x19, #172]    // inc dword [rbx + H_SLICE_ID]
    add w14, w14, #1
    str w14, [x19, #172]
    str wzr, [x19, #3420]    // mov dword [rbx + H_LAST_QP_DELTA], 0
    ldr w21, [x19, #136]    // mov r12d, [rbx + H_FIRST_MB]  ; cur mb_idx
    ldr w22, [x19, #64]    // mov r13d, [rbx + H_MB_COUNT]

    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_slice.cabac_slice_loop

h264_decode_slice.mb_loop:
    cmp w21, w22
    b.hs h264_decode_slice.slice_done
    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbnz w14, h264_decode_slice.slice_done

// P/B-slice CAVLC: decode mb_skip_run
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 2
    cmp w14, #2
    b.eq h264_decode_slice.dec_i_mb

    mov x0, x19
    call bs_read_ue    // mb_skip_run
    mov w23, w8
h264_decode_slice.skip_loop:
    cbz w23, h264_decode_slice.after_skip
    cmp w21, w22
    b.hs h264_decode_slice.slice_done
    mov x0, x19
    mov w1, w21
    call h264_setup_mb
    mov x0, x19
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 1
    cmp w14, #1
    b.eq h264_decode_slice.cavlc_bskip
    call h264_decode_p_skip_mb
    b h264_decode_slice.cavlc_skip_n
h264_decode_slice.cavlc_bskip:
    call h264_decode_b_skip_mb
h264_decode_slice.cavlc_skip_n:
    add w21, w21, #1
    sub w23, w23, #1
    b h264_decode_slice.skip_loop

h264_decode_slice.after_skip:
    cmp w21, w22
    b.hs h264_decode_slice.slice_done
    ldr w8, [x19, #8]    // mov eax, [rbx + H_BS_BITPOS]
    ldr w15, [x19, #16]    // cmp eax, [rbx + H_BS_DATALEN]
    cmp w8, w15
    b.hs h264_decode_slice.slice_done

    mov x0, x19
    mov w1, w21
    call h264_setup_mb
    mov x0, x19
    call bs_read_ue    // p_mb_type or b_mb_type
    mov x0, x19
    mov w1, w8
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 1
    cmp w14, #1
    b.eq h264_decode_slice.cavlc_bmb
    call h264_decode_p_mb
    b h264_decode_slice.cavlc_pb_chk
h264_decode_slice.cavlc_bmb:
    call h264_decode_b_mb
h264_decode_slice.cavlc_pb_chk:
    cbnz x8, h264_decode_slice.fail
    add w21, w21, #1
    b h264_decode_slice.mb_loop

h264_decode_slice.dec_i_mb:
    mov x0, x19
    mov w1, w21
    call h264_setup_mb
    mov x0, x19
    call bs_read_ue    // i_mb_type
    mov x0, x19
    mov w1, w8
    call h264_decode_intra_mb
    cbnz x8, h264_decode_slice.fail
    add w21, w21, #1
    ldr w8, [x19, #8]    // mov eax, [rbx + H_BS_BITPOS]
    ldr w15, [x19, #16]    // cmp eax, [rbx + H_BS_DATALEN]
    cmp w8, w15
    b.lo h264_decode_slice.mb_loop
    b h264_decode_slice.slice_done

// --- CABAC Slice MB Loop (I, P, B) ---
h264_decode_slice.cabac_slice_loop:
    mov x0, x19
    call cabac_init
h264_decode_slice.cabac_mb_loop:
    cmp w21, w22
    b.hs h264_decode_slice.slice_done
    mov x0, x19
    mov w1, w21
    call h264_setup_mb

    ldr w8, [x19, #140]    // mov eax, [rbx + H_SLICE_TYPE]
    cmp w8, #2
    b.eq h264_decode_slice.cab_i_mb

// P or B slice: decode mb_skip_flag
    mov x0, x19
    call cabac_dec_mb_skip
    cbz w8, h264_decode_slice.cab_coded_pb

    mov x0, x19
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 1
    cmp w14, #1
    b.eq h264_decode_slice.cab_bskip
    call h264_decode_p_skip_mb
    b h264_decode_slice.cab_eos
h264_decode_slice.cab_bskip:
    call h264_decode_b_skip_mb
    b h264_decode_slice.cab_eos

h264_decode_slice.cab_coded_pb:
    mov x0, x19
    call cabac_dec_mb_type
    cmp w8, #0
    b.mi h264_decode_slice.fail
    mov x0, x19
    mov w1, w8
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 1
    cmp w14, #1
    b.eq h264_decode_slice.cab_b_mb
    call h264_decode_p_mb
    b h264_decode_slice.cab_chk_err
h264_decode_slice.cab_b_mb:
    call h264_decode_b_mb
    b h264_decode_slice.cab_chk_err

h264_decode_slice.cab_i_mb:
    mov x0, x19
    call cabac_dec_mb_type
    cmp w8, #0
    b.mi h264_decode_slice.fail
    mov x0, x19
    mov w1, w8
    call h264_decode_intra_mb
h264_decode_slice.cab_chk_err:
    cbnz x8, h264_decode_slice.fail

h264_decode_slice.cab_eos:
    add w21, w21, #1
    mov x0, x19
    call cabac_dec_terminate    // end_of_slice_flag
    cbz w8, h264_decode_slice.cabac_mb_loop

h264_decode_slice.slice_done:
    mov w14, #1    // mov dword [rbx + H_DECODED_SLICE], 1
    str w14, [x19, #272]
    ldr w8, [x19, #132]    // mov eax, [rbx + H_NAL_REF_IDC]
    str w8, [x19, #300]    // mov [rbx + H_LAST_REF_IDC], eax
    ldr w8, [x19, #144]    // mov eax, [rbx + H_FRAME_NUM]
    str w8, [x19, #304]    // mov [rbx + H_LAST_FRAME_NUM], eax
    ldr w8, [x19, #3396]    // mov eax, [rbx + H_CUR_POC]
    str w8, [x19, #3408]    // mov [rbx + H_LAST_POC], eax
    mov w8, #0
    b h264_decode_slice.out
h264_decode_slice.fail:
    mov x8, #-1
h264_decode_slice.out:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// In-Loop Deblocking Filter (ITU-T H.264 Section 8.7)
// ============================================================================

// Internal: h264_deblock_luma_seg(rdi=q0_ptr, rsi=step, rdx=line_step,
//                                 ecx=alpha, r8d=beta, r9d=packed_bs_tc0 [(bs<<8)|tc0])
// Filters 4 samples along one 4-pixel luma edge segment.
h264_deblock_luma_seg:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// [rsp+0]  = alpha, [rsp+4]  = beta
// [rsp+8]  = bs, [rsp+12] = tc0
// [rsp+16] = p0, [rsp+20] = p1, [rsp+24] = p2, [rsp+28] = p3
// [rsp+32] = q0, [rsp+36] = q1, [rsp+40] = q2, [rsp+44] = q3
// [rsp+48] = ap, [rsp+52] = aq

    mov x19, x0    // q0_ptr
    mov x21, x1    // step (1 or stride)
    mov x22, x2    // line_step (stride or 1)
    str w3, [x28]    // alpha
    str w4, [x28, #4]    // beta
    mov w8, w5
    and w8, w8, #0xff
    str w8, [x28, #12]    // tc0
    mov w8, w5
    lsr w8, w8, #8
    str w8, [x28, #8]    // bs

    mov w23, #0    // i = 0..3
h264_deblock_luma_seg.loop:
    cmp w23, #4
    b.hs h264_deblock_luma_seg.done

// Load p0, p1, p2, q0, q1, q2
    mov x4, x19
    sub x4, x4, x21
    ldrb w8, [x4]    // p0
    str w8, [x28, #16]
    sub x4, x4, x21
    ldrb w3, [x4]    // p1
    str w3, [x28, #20]
    sub x4, x4, x21
    ldrb w2, [x4]    // p2
    str w2, [x28, #24]
    sub x4, x4, x21
    ldrb w5, [x4]    // p3
    str w5, [x28, #28]

    ldrb w5, [x19]    // q0
    str w5, [x28, #32]
    mov x4, x19
    add x4, x4, x21
    ldrb w9, [x4]    // q1
    str w9, [x28, #36]
    add x4, x4, x21
    ldrb w10, [x4]    // q2
    str w10, [x28, #40]
    add x4, x4, x21
    ldrb w24, [x4]    // q3
    str w24, [x28, #44]

// Check |p0 - q0| < alpha
    mov w24, w8
    subs w24, w24, w5
    b.pl h264_deblock_luma_seg.d0
    neg w24, w24
h264_deblock_luma_seg.d0:
    ldr w15, [x28]
    cmp w24, w15
    b.ge h264_deblock_luma_seg.next
// Check |p1 - p0| < beta
    mov w4, w3
    subs w4, w4, w8
    b.pl h264_deblock_luma_seg.d1
    neg w4, w4
h264_deblock_luma_seg.d1:
    ldr w15, [x28, #4]
    cmp w4, w15
    b.ge h264_deblock_luma_seg.next
// Check |q1 - q0| < beta
    mov w4, w9
    subs w4, w4, w5
    b.pl h264_deblock_luma_seg.d2
    neg w4, w4
h264_deblock_luma_seg.d2:
    ldr w15, [x28, #4]
    cmp w4, w15
    b.ge h264_deblock_luma_seg.next

// ap = |p2 - p0| < beta, aq = |q2 - q0| < beta
    mov w4, w2
    subs w4, w4, w8
    b.pl h264_deblock_luma_seg.dap
    neg w4, w4
h264_deblock_luma_seg.dap:
    mov w2, #0
    ldr w15, [x28, #4]
    cmp w4, w15
    cset w12, lt
    bfi x2, x12, #0, #8
    str w2, [x28, #48]    // ap

    mov w4, w10
    subs w4, w4, w5
    b.pl h264_deblock_luma_seg.daq
    neg w4, w4
h264_deblock_luma_seg.daq:
    mov w2, #0
    ldr w15, [x28, #4]
    cmp w4, w15
    cset w12, lt
    bfi x2, x12, #0, #8
    str w2, [x28, #52]    // aq

    ldr w14, [x28, #8]
    cmp w14, #4
    b.eq h264_deblock_luma_seg.strong

// --- Normal filter (bS = 1..3) ---
    ldr w4, [x28, #12]    // tc0
    mov w10, w4
    ldr w15, [x28, #48]
    add w10, w10, w15
    ldr w15, [x28, #52]    // tc = tc0 + ap + aq
    add w10, w10, w15

// delta = clip3(-tc, tc, (((q0 - p0) << 2) + (p1 - q1) + 4) >> 3)
    ldr w8, [x28, #32]
    ldr w15, [x28, #16]
    sub w8, w8, w15
    lsl w8, w8, #2
    ldr w15, [x28, #20]
    add w8, w8, w15
    ldr w15, [x28, #36]
    sub w8, w8, w15
    add w8, w8, #4
    asr w8, w8, #3
    mov w2, w10
    neg w2, w2
    cmp w8, w2
    b.ge h264_deblock_luma_seg.dl_hi
    mov w8, w2
h264_deblock_luma_seg.dl_hi:
    cmp w8, w10
    b.le h264_deblock_luma_seg.dl_ok
    mov w8, w10
h264_deblock_luma_seg.dl_ok:
// p0' = clip(p0 + delta), q0' = clip(q0 - delta)
    ldr w3, [x28, #16]
    add w3, w3, w8
    cmp w3, #0
    b.pl h264_deblock_luma_seg.p0h
    mov w3, #0
h264_deblock_luma_seg.p0h:
    cmp w3, #255
    b.le h264_deblock_luma_seg.p0s
    mov w3, #255
h264_deblock_luma_seg.p0s:
    mov x5, x19
    sub x5, x5, x21
    strb w3, [x5]

    ldr w3, [x28, #32]
    sub w3, w3, w8
    cmp w3, #0
    b.pl h264_deblock_luma_seg.q0h
    mov w3, #0
h264_deblock_luma_seg.q0h:
    cmp w3, #255
    b.le h264_deblock_luma_seg.q0s
    mov w3, #255
h264_deblock_luma_seg.q0s:
    strb w3, [x19]

// If ap && tc0 > 0: filter p1
    ldr w14, [x28, #48]
    cbz w14, h264_deblock_luma_seg.chk_aq
    cbz w4, h264_deblock_luma_seg.chk_aq
    ldr w8, [x28, #16]
    ldr w15, [x28, #32]
    add w8, w8, w15
    add w8, w8, #1
    asr w8, w8, #1
    ldr w15, [x28, #24]
    add w8, w8, w15
    ldr w2, [x28, #20]
    lsl w2, w2, #1
    sub w8, w8, w2
    asr w8, w8, #1
    mov w2, w4
    neg w2, w2
    cmp w8, w2
    b.ge h264_deblock_luma_seg.dp_hi
    mov w8, w2
h264_deblock_luma_seg.dp_hi:
    cmp w8, w4
    b.le h264_deblock_luma_seg.dp_ok
    mov w8, w4
h264_deblock_luma_seg.dp_ok:
    ldr w15, [x28, #20]
    add w8, w8, w15
    mov x5, x19
    sub x5, x5, x21
    sub x5, x5, x21
    strb w8, [x5]

h264_deblock_luma_seg.chk_aq:
    ldr w14, [x28, #52]
    cbz w14, h264_deblock_luma_seg.next
    cbz w4, h264_deblock_luma_seg.next
    ldr w8, [x28, #16]
    ldr w15, [x28, #32]
    add w8, w8, w15
    add w8, w8, #1
    asr w8, w8, #1
    ldr w15, [x28, #40]
    add w8, w8, w15
    ldr w2, [x28, #36]
    lsl w2, w2, #1
    sub w8, w8, w2
    asr w8, w8, #1
    mov w2, w4
    neg w2, w2
    cmp w8, w2
    b.ge h264_deblock_luma_seg.dq_hi
    mov w8, w2
h264_deblock_luma_seg.dq_hi:
    cmp w8, w4
    b.le h264_deblock_luma_seg.dq_ok
    mov w8, w4
h264_deblock_luma_seg.dq_ok:
    ldr w15, [x28, #36]
    add w8, w8, w15
    mov x5, x19
    add x5, x5, x21
    strb w8, [x5]
    b h264_deblock_luma_seg.next

// --- Strong filter (bS == 4) ---
h264_deblock_luma_seg.strong:
// small_gap = (|p0 - q0| < ((alpha >> 2) + 2))
    ldr w8, [x28]
    lsr w8, w8, #2
    add w8, w8, #2
    cmp w24, w8
    cset w12, lt
    bfi x3, x12, #0, #8
    and w3, w3, #0xff    // small_gap

// P side
    cbz w3, h264_deblock_luma_seg.sp_weak
    ldr w14, [x28, #48]
    cbz w14, h264_deblock_luma_seg.sp_weak
// p0' = (p2 + 2*p1 + 2*p0 + 2*q0 + q1 + 4) >> 3
    ldr w8, [x28, #20]
    ldr w15, [x28, #16]
    add w8, w8, w15
    ldr w15, [x28, #32]
    add w8, w8, w15
    lsl w8, w8, #1
    ldr w15, [x28, #24]
    add w8, w8, w15
    ldr w15, [x28, #36]
    add w8, w8, w15
    add w8, w8, #4
    lsr w8, w8, #3
    mov x5, x19
    sub x5, x5, x21
    strb w8, [x5]
// p1' = (p2 + p1 + p0 + q0 + 2) >> 2
    ldr w8, [x28, #24]
    ldr w15, [x28, #20]
    add w8, w8, w15
    ldr w15, [x28, #16]
    add w8, w8, w15
    ldr w15, [x28, #32]
    add w8, w8, w15
    add w8, w8, #2
    lsr w8, w8, #2
    sub x5, x5, x21
    strb w8, [x5]
// p2' = (2*p3 + 3*p2 + p1 + p0 + q0 + 4) >> 3
    ldr w8, [x28, #28]
    lsl w8, w8, #1
    ldr w2, [x28, #24]
    mov w13, #3
    mul w2, w2, w13
    add w8, w8, w2
    ldr w15, [x28, #20]
    add w8, w8, w15
    ldr w15, [x28, #16]
    add w8, w8, w15
    ldr w15, [x28, #32]
    add w8, w8, w15
    add w8, w8, #4
    lsr w8, w8, #3
    sub x5, x5, x21
    strb w8, [x5]
    b h264_deblock_luma_seg.sq_side

h264_deblock_luma_seg.sp_weak:
    ldr w8, [x28, #20]
    lsl w8, w8, #1
    ldr w15, [x28, #16]
    add w8, w8, w15
    ldr w15, [x28, #36]
    add w8, w8, w15
    add w8, w8, #2
    lsr w8, w8, #2
    mov x5, x19
    sub x5, x5, x21
    strb w8, [x5]

h264_deblock_luma_seg.sq_side:
    cbz w3, h264_deblock_luma_seg.sq_weak
    ldr w14, [x28, #52]
    cbz w14, h264_deblock_luma_seg.sq_weak
// q0' = (p1 + 2*p0 + 2*q0 + 2*q1 + q2 + 4) >> 3
    ldr w8, [x28, #16]
    ldr w15, [x28, #32]
    add w8, w8, w15
    ldr w15, [x28, #36]
    add w8, w8, w15
    lsl w8, w8, #1
    ldr w15, [x28, #20]
    add w8, w8, w15
    ldr w15, [x28, #40]
    add w8, w8, w15
    add w8, w8, #4
    lsr w8, w8, #3
    strb w8, [x19]
// q1' = (p0 + q0 + q1 + q2 + 2) >> 2
    ldr w8, [x28, #16]
    ldr w15, [x28, #32]
    add w8, w8, w15
    ldr w15, [x28, #36]
    add w8, w8, w15
    ldr w15, [x28, #40]
    add w8, w8, w15
    add w8, w8, #2
    lsr w8, w8, #2
    mov x5, x19
    add x5, x5, x21
    strb w8, [x5]
// q2' = (2*q3 + 3*q2 + q1 + q0 + p0 + 4) >> 3
    ldr w8, [x28, #44]
    lsl w8, w8, #1
    ldr w2, [x28, #40]
    mov w13, #3
    mul w2, w2, w13
    add w8, w8, w2
    ldr w15, [x28, #36]
    add w8, w8, w15
    ldr w15, [x28, #32]
    add w8, w8, w15
    ldr w15, [x28, #16]
    add w8, w8, w15
    add w8, w8, #4
    lsr w8, w8, #3
    add x5, x5, x21
    strb w8, [x5]
    b h264_deblock_luma_seg.next

h264_deblock_luma_seg.sq_weak:
    ldr w8, [x28, #36]
    lsl w8, w8, #1
    ldr w15, [x28, #32]
    add w8, w8, w15
    ldr w15, [x28, #20]
    add w8, w8, w15
    add w8, w8, #2
    lsr w8, w8, #2
    strb w8, [x19]

h264_deblock_luma_seg.next:
    add x19, x19, x22
    add w23, w23, #1
    b h264_deblock_luma_seg.loop

h264_deblock_luma_seg.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: h264_deblock_chroma_seg(rdi=q0_ptr, rsi=step, rdx=line_step,
//                                   ecx=alpha, r8d=beta, r9d=packed_bs_tc0)
// Filters 2 samples along one chroma edge segment.
h264_deblock_chroma_seg:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x21, x1    // step
    mov x22, x2    // line_step
    mov w23, w5
    lsr w23, w23, #8    // bs
    and w5, w5, #0xff    // tc0
    add w5, w5, #1    // tc = tc0 + 1

    mov w24, #0    // i = 0..1
h264_deblock_chroma_seg.cloop:
    cmp w24, #2
    b.hs h264_deblock_chroma_seg.cdone
    mov x9, x19
    sub x9, x9, x21
    ldrb w8, [x9]    // p0
    sub x9, x9, x21
    ldrb w10, [x9]    // p1
    ldrb w2, [x19]    // q0
    mov x9, x19
    add x9, x9, x21
    ldrb w0, [x9]    // q1

// Threshold checks
    mov w1, w8
    subs w1, w1, w2
    b.pl h264_deblock_chroma_seg.cd0
    neg w1, w1
h264_deblock_chroma_seg.cd0:
    cmp w1, w3
    b.ge h264_deblock_chroma_seg.cnext
    mov w1, w10
    subs w1, w1, w8
    b.pl h264_deblock_chroma_seg.cd1
    neg w1, w1
h264_deblock_chroma_seg.cd1:
    cmp w1, w4
    b.ge h264_deblock_chroma_seg.cnext
    mov w1, w0
    subs w1, w1, w2
    b.pl h264_deblock_chroma_seg.cd2
    neg w1, w1
h264_deblock_chroma_seg.cd2:
    cmp w1, w4
    b.ge h264_deblock_chroma_seg.cnext

    cmp w23, #4
    b.eq h264_deblock_chroma_seg.cstrong
// Normal chroma filter
    mov w1, w2
    sub w1, w1, w8
    lsl w1, w1, #2
    add w1, w1, w10
    sub w1, w1, w0
    add w1, w1, #4
    asr w1, w1, #3
    mov w9, w5
    neg w9, w9
    cmp w1, w9
    b.ge h264_deblock_chroma_seg.cd_hi
    mov w1, w9
h264_deblock_chroma_seg.cd_hi:
    cmp w1, w5
    b.le h264_deblock_chroma_seg.cd_ok
    mov w1, w5
h264_deblock_chroma_seg.cd_ok:
    add w8, w8, w1
    cmp w8, #0
    b.pl h264_deblock_chroma_seg.cp0h
    mov w8, #0
h264_deblock_chroma_seg.cp0h:
    cmp w8, #255
    b.le h264_deblock_chroma_seg.cp0s
    mov w8, #255
h264_deblock_chroma_seg.cp0s:
    mov x9, x19
    sub x9, x9, x21
    strb w8, [x9]
    sub w2, w2, w1
    cmp w2, #0
    b.pl h264_deblock_chroma_seg.cq0h
    mov w2, #0
h264_deblock_chroma_seg.cq0h:
    cmp w2, #255
    b.le h264_deblock_chroma_seg.cq0s
    mov w2, #255
h264_deblock_chroma_seg.cq0s:
    strb w2, [x19]
    b h264_deblock_chroma_seg.cnext

h264_deblock_chroma_seg.cstrong:
    add w1, w8, w10, lsl #1
    add w1, w1, w0
    add w1, w1, #2
    lsr w1, w1, #2
    mov x9, x19
    sub x9, x9, x21
    strb w1, [x9]
    add w1, w2, w0, lsl #1
    add w1, w1, w10
    add w1, w1, #2
    lsr w1, w1, #2
    strb w1, [x19]

h264_deblock_chroma_seg.cnext:
    add x19, x19, x22
    add w24, w24, #1
    b h264_deblock_chroma_seg.cloop

h264_deblock_chroma_seg.cdone:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_calc_bs(rdi=mbP, rsi=mbQ, edx=p_ras, ecx=q_ras, r8d=is_mb_edge) -> eax (0..4)
h264_calc_bs:
    ldrb w8, [x0, #6]    // movzx eax, byte [rdi + MBI_IS_INTRA]
    ldrb w15, [x1, #6]    // or al, [rsi + MBI_IS_INTRA]
    orr w14, w8, w15
    bfi x8, x14, #0, #8
    tst w14, #0xff
    b.eq h264_calc_bs.inter
    mov w8, #3
    cbz w4, h264_calc_bs.ret
    mov w8, #4
    return
h264_calc_bs.inter:
    add x16, x0, x2    // movzx eax, byte [rdi + MBI_NZ_Y + rdx]
    ldrb w8, [x16, #8]
    add x16, x1, x3    // or al, [rsi + MBI_NZ_Y + rcx]
    ldrb w15, [x16, #8]
    orr w14, w8, w15
    bfi x8, x14, #0, #8
    tst w14, #0xff
    b.eq h264_calc_bs.mv_chk
    mov w8, #2
    return
h264_calc_bs.mv_chk:
    add x16, x0, x2    // mov al, [rdi + MBI_REF + rdx]
    ldrb w14, [x16, #112]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff    // cmp al, [rsi + MBI_REF + rcx]
    add x16, x1, x3
    ldrb w15, [x16, #112]
    cmp w14, w15
    b.ne h264_calc_bs.ret1
    add x16, x0, x2, lsl #2    // mov r9d, [rdi + MBI_MV + rdx*4]
    ldr w5, [x16, #48]
    add x16, x1, x3, lsl #2    // mov r10d, [rsi + MBI_MV + rcx*4]
    ldr w9, [x16, #48]
    sxth w8, w5
    sxth w10, w9
    subs w8, w8, w10
    b.pl h264_calc_bs.dx_ok
    neg w8, w8
h264_calc_bs.dx_ok:
    cmp w8, #4
    b.ge h264_calc_bs.ret1
    asr w5, w5, #16
    asr w9, w9, #16
    subs w5, w5, w9
    b.pl h264_calc_bs.dy_ok
    neg w5, w5
h264_calc_bs.dy_ok:
    cmp w5, #4
    b.ge h264_calc_bs.ret1
    mov w8, #0
    return
h264_calc_bs.ret1:
    mov w8, #1
h264_calc_bs.ret:
    return

// Internal: h264_deblock_frame(rdi=ctx)
h264_deblock_frame:
    ldr w14, [x0, #160]    // cmp dword [rdi + H_DEBLOCK_IDC], 1
    cmp w14, #1
    b.eq h264_deblock_frame.ret_early
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64
// [rsp+0]  = mb_y, [rsp+4]  = mb_x
// [rsp+8]  = mbQ ptr, [rsp+16] = mbP ptr
// [rsp+24] = alpha, [rsp+28] = beta, [rsp+32] = idxA
// [rsp+36] = c_alpha, [rsp+40] = c_beta, [rsp+44] = c_idxA
// [rsp+48] = edge (0..3)

    mov x19, x0
    str wzr, [x28]
h264_deblock_frame.y_loop:
    ldr w8, [x28]
    ldr w15, [x19, #60]    // cmp eax, [rbx + H_MB_H]
    cmp w8, w15
    b.hs h264_deblock_frame.done
    str wzr, [x28, #4]
h264_deblock_frame.x_loop:
    ldr w8, [x28, #4]
    ldr w15, [x19, #56]    // cmp eax, [rbx + H_MB_W]
    cmp w8, w15
    b.hs h264_deblock_frame.y_next

    ldr w8, [x28]
    ldr w14, [x19, #56]    // imul eax, [rbx + H_MB_W]
    mul w8, w14, w8
    ldr w15, [x28, #4]
    add w8, w8, w15
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    ldr x15, [x19, #208]    // add rax, [rbx + H_MBINFO_PTR]
    add x8, x8, x15
    str x8, [x28, #8]    // mbQ

// --- Vertical edges e = 0..3 (x = e*4) ---
    str wzr, [x28, #48]
h264_deblock_frame.ve_loop:
    ldr w21, [x28, #48]    // e
    cmp w21, #4
    b.hs h264_deblock_frame.he_start
    ldr x22, [x28, #8]    // mbQ
    mov x23, x22    // mbP = mbQ (internal edge)
    cbnz w21, h264_deblock_frame.ve_qp
    ldr w14, [x28, #4]
    cbz w14, h264_deblock_frame.ve_next
    sub x23, x22, #512    // lea r14, [r13 - MBI_SIZE]  ; left MB
    ldr w14, [x19, #160]    // cmp dword [rbx + H_DEBLOCK_IDC], 2
    cmp w14, #2
    b.ne h264_deblock_frame.ve_qp
    ldrh w14, [x23, #2]    // mov ax, [r14 + MBI_SLICE_ID]
    bfi x8, x14, #0, #16
    and w14, w8, #0xffff    // cmp ax, [r13 + MBI_SLICE_ID]
    ldrh w15, [x22, #2]
    cmp w14, w15
    b.ne h264_deblock_frame.ve_next
h264_deblock_frame.ve_qp:
    str x23, [x28, #16]
// Compute luma alpha/beta/idxA
    ldrb w8, [x23, #1]    // movzx eax, byte [r14 + MBI_QP]
    ldrb w3, [x22, #1]    // movzx ecx, byte [r13 + MBI_QP]
    add w24, w8, w3
    add w24, w24, #1
    lsr w24, w24, #1    // qpAv
    mov w8, w24
    ldr w15, [x19, #164]    // add eax, [rbx + H_ALPHA_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.va_h
    mov w8, #0
h264_deblock_frame.va_h:
    cmp w8, #51
    b.le h264_deblock_frame.va_ok
    mov w8, #51
h264_deblock_frame.va_ok:
    str w8, [x28, #32]
    adrp x4, h264_alpha_tbl
    add x4, x4, :lo12:h264_alpha_tbl
    ldrb w8, [x4, x8]
    str w8, [x28, #24]    // alpha
    mov w8, w24
    ldr w15, [x19, #168]    // add eax, [rbx + H_BETA_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.vb_h
    mov w8, #0
h264_deblock_frame.vb_h:
    cmp w8, #51
    b.le h264_deblock_frame.vb_ok
    mov w8, #51
h264_deblock_frame.vb_ok:
    adrp x4, h264_beta_tbl
    add x4, x4, :lo12:h264_beta_tbl
    ldrb w8, [x4, x8]
    str w8, [x28, #28]    // beta

// Compute chroma alpha/beta/idxA (only needed for e==0 or e==2)
    tst w21, #0x1
    b.ne h264_deblock_frame.ve_segs
    ldrb w8, [x23, #1]    // movzx eax, byte [r14 + MBI_QP]
    ldr w15, [x19, #108]    // add eax, [rbx + H_CHROMA_QP_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.vcp1
    mov w8, #0
h264_deblock_frame.vcp1:
    cmp w8, #51
    b.le h264_deblock_frame.vcp2
    mov w8, #51
h264_deblock_frame.vcp2:
    adrp x4, h264_chroma_qp
    add x4, x4, :lo12:h264_chroma_qp
    ldrb w24, [x4, x8]
    ldrb w8, [x22, #1]    // movzx eax, byte [r13 + MBI_QP]
    ldr w15, [x19, #108]    // add eax, [rbx + H_CHROMA_QP_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.vcq1
    mov w8, #0
h264_deblock_frame.vcq1:
    cmp w8, #51
    b.le h264_deblock_frame.vcq2
    mov w8, #51
h264_deblock_frame.vcq2:
    ldrb w8, [x4, x8]
    add w24, w24, w8
    add w24, w24, #1
    lsr w24, w24, #1    // qpcAv
    mov w8, w24
    ldr w15, [x19, #164]    // add eax, [rbx + H_ALPHA_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.vca_h
    mov w8, #0
h264_deblock_frame.vca_h:
    cmp w8, #51
    b.le h264_deblock_frame.vca_ok
    mov w8, #51
h264_deblock_frame.vca_ok:
    str w8, [x28, #44]
    adrp x4, h264_alpha_tbl
    add x4, x4, :lo12:h264_alpha_tbl
    ldrb w8, [x4, x8]
    str w8, [x28, #36]
    mov w8, w24
    ldr w15, [x19, #168]    // add eax, [rbx + H_BETA_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.vcb_h
    mov w8, #0
h264_deblock_frame.vcb_h:
    cmp w8, #51
    b.le h264_deblock_frame.vcb_ok
    mov w8, #51
h264_deblock_frame.vcb_ok:
    adrp x4, h264_beta_tbl
    add x4, x4, :lo12:h264_beta_tbl
    ldrb w8, [x4, x8]
    str w8, [x28, #40]

h264_deblock_frame.ve_segs:
    mov w24, #0    // seg k = 0..3 (row = k*4)
h264_deblock_frame.ve_k:
    cmp w24, #4
    b.hs h264_deblock_frame.ve_next
// p_ras = k*4 + ((e==0) ? 3 : e-1), q_ras = k*4 + e
    mov w2, w24
    lsl w2, w2, #2
    mov w3, w2
    add w3, w3, w21    // q_ras
    cbz w21, h264_deblock_frame.ve_p3
    add w2, w2, w21
    sub w2, w2, #1
    mov w4, #0
    b h264_deblock_frame.ve_bs
h264_deblock_frame.ve_p3:
    add w2, w2, #3
    mov w4, #1
h264_deblock_frame.ve_bs:
    ldr x0, [x28, #16]
    ldr x1, [x28, #8]
    call h264_calc_bs
    cbz w8, h264_deblock_frame.ve_kn
    str x8, [x28, #-8]!    // save bs
// tc0 lookup for luma
    mov w5, #0
    cmp w8, #4
    b.eq h264_deblock_frame.ve_lpack
    ldr w3, [x28, #40]    // idxA
    mov w13, #3
    mul w3, w3, w13
    add w3, w3, w8
    sub w3, w3, #1
    adrp x4, h264_tc0_tbl
    add x4, x4, :lo12:h264_tc0_tbl
    ldrb w5, [x4, x3]
h264_deblock_frame.ve_lpack:
    lsl w8, w8, #8
    orr w5, w5, w8    // (bs<<8) | tc0

// q0_ptr = cur_y + (mb_y*16 + k*4)*y_stride + mb_x*16 + e*4
    ldr w8, [x28, #8]
    lsl w8, w8, #4
    add w8, w8, w24, lsl #2
    ldr w2, [x19, #88]    // mov edx, [rbx + H_Y_STRIDE]
    mul x8, x2, x8
    ldr w3, [x28, #12]
    lsl w3, w3, #4
    add w3, w3, w21, lsl #2
    add x8, x8, x3
    mov x0, x8
    ldr x15, [x19, #224]    // add rdi, [rbx + H_CUR_Y]
    add x0, x0, x15
    mov w1, #1    // step = 1
    ldr w3, [x28, #32]    // alpha
    ldr w4, [x28, #36]    // beta
    call h264_deblock_luma_seg

    ldr x8, [x28], #8    // bs
// Chroma vertical edge (only e==0 or e==2)
    tst w21, #0x1
    b.ne h264_deblock_frame.ve_kn
    mov w5, #0
    cmp w8, #4
    b.eq h264_deblock_frame.ve_cpack
    ldr w3, [x28, #44]
    mov w13, #3
    mul w3, w3, w13
    add w3, w3, w8
    sub w3, w3, #1
    adrp x4, h264_tc0_tbl
    add x4, x4, :lo12:h264_tc0_tbl
    ldrb w5, [x4, x3]
h264_deblock_frame.ve_cpack:
    lsl w8, w8, #8
    orr w5, w5, w8
    str x5, [x28, #-8]!
// uv_off = (mb_y*8 + k*2)*uv_stride + mb_x*8 + (e>>1)*4
    ldr w8, [x28, #8]
    lsl w8, w8, #3
    add w8, w8, w24, lsl #1
    ldr w2, [x19, #92]    // mov edx, [rbx + H_UV_STRIDE]
    mul x8, x2, x8
    ldr w3, [x28, #12]
    lsl w3, w3, #3
    mov w0, w21
    lsl w0, w0, #1    // (e>>1)*4 == e*2 for even e
    add w3, w3, w0
    add x8, x8, x3
    str x8, [x28, #-8]!    // save uv_off
    ldr x0, [x19, #232]    // mov rdi, [rbx + H_CUR_U]
    add x0, x0, x8
    mov w1, #1
    ldr w3, [x28, #52]
    ldr w4, [x28, #56]
    call h264_deblock_chroma_seg
    ldp x8, x5, [x28], #16
    ldr x0, [x19, #240]    // mov rdi, [rbx + H_CUR_V]
    add x0, x0, x8
    mov w1, #1
    ldr w2, [x19, #92]    // mov edx, [rbx + H_UV_STRIDE]
    ldr w3, [x28, #36]
    ldr w4, [x28, #40]
    call h264_deblock_chroma_seg

h264_deblock_frame.ve_kn:
    add w24, w24, #1
    b h264_deblock_frame.ve_k
h264_deblock_frame.ve_next:
    ldr w14, [x28, #48]
    add w14, w14, #1
    str w14, [x28, #48]
    b h264_deblock_frame.ve_loop

// --- Horizontal edges e = 0..3 (y = e*4) ---
h264_deblock_frame.he_start:
    str wzr, [x28, #48]
h264_deblock_frame.he_loop:
    ldr w21, [x28, #48]    // e
    cmp w21, #4
    b.hs h264_deblock_frame.x_next
    ldr x22, [x28, #8]    // mbQ
    mov x23, x22    // mbP = mbQ
    cbnz w21, h264_deblock_frame.he_qp
    ldr w14, [x28]
    cbz w14, h264_deblock_frame.he_next
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    sub x23, x23, x8    // top MB
    ldr w14, [x19, #160]    // cmp dword [rbx + H_DEBLOCK_IDC], 2
    cmp w14, #2
    b.ne h264_deblock_frame.he_qp
    ldrh w14, [x23, #2]    // mov ax, [r14 + MBI_SLICE_ID]
    bfi x8, x14, #0, #16
    and w14, w8, #0xffff    // cmp ax, [r13 + MBI_SLICE_ID]
    ldrh w15, [x22, #2]
    cmp w14, w15
    b.ne h264_deblock_frame.he_next
h264_deblock_frame.he_qp:
    str x23, [x28, #16]
    ldrb w8, [x23, #1]    // movzx eax, byte [r14 + MBI_QP]
    ldrb w3, [x22, #1]    // movzx ecx, byte [r13 + MBI_QP]
    add w24, w8, w3
    add w24, w24, #1
    lsr w24, w24, #1
    mov w8, w24
    ldr w15, [x19, #164]    // add eax, [rbx + H_ALPHA_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.ha_h
    mov w8, #0
h264_deblock_frame.ha_h:
    cmp w8, #51
    b.le h264_deblock_frame.ha_ok
    mov w8, #51
h264_deblock_frame.ha_ok:
    str w8, [x28, #32]
    adrp x4, h264_alpha_tbl
    add x4, x4, :lo12:h264_alpha_tbl
    ldrb w8, [x4, x8]
    str w8, [x28, #24]
    mov w8, w24
    ldr w15, [x19, #168]    // add eax, [rbx + H_BETA_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.hb_h
    mov w8, #0
h264_deblock_frame.hb_h:
    cmp w8, #51
    b.le h264_deblock_frame.hb_ok
    mov w8, #51
h264_deblock_frame.hb_ok:
    adrp x4, h264_beta_tbl
    add x4, x4, :lo12:h264_beta_tbl
    ldrb w8, [x4, x8]
    str w8, [x28, #28]

    tst w21, #0x1
    b.ne h264_deblock_frame.he_segs
    ldrb w8, [x23, #1]    // movzx eax, byte [r14 + MBI_QP]
    ldr w15, [x19, #108]    // add eax, [rbx + H_CHROMA_QP_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.hcp1
    mov w8, #0
h264_deblock_frame.hcp1:
    cmp w8, #51
    b.le h264_deblock_frame.hcp2
    mov w8, #51
h264_deblock_frame.hcp2:
    adrp x4, h264_chroma_qp
    add x4, x4, :lo12:h264_chroma_qp
    ldrb w24, [x4, x8]
    ldrb w8, [x22, #1]    // movzx eax, byte [r13 + MBI_QP]
    ldr w15, [x19, #108]    // add eax, [rbx + H_CHROMA_QP_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.hcq1
    mov w8, #0
h264_deblock_frame.hcq1:
    cmp w8, #51
    b.le h264_deblock_frame.hcq2
    mov w8, #51
h264_deblock_frame.hcq2:
    ldrb w8, [x4, x8]
    add w24, w24, w8
    add w24, w24, #1
    lsr w24, w24, #1
    mov w8, w24
    ldr w15, [x19, #164]    // add eax, [rbx + H_ALPHA_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.hca_h
    mov w8, #0
h264_deblock_frame.hca_h:
    cmp w8, #51
    b.le h264_deblock_frame.hca_ok
    mov w8, #51
h264_deblock_frame.hca_ok:
    str w8, [x28, #44]
    adrp x4, h264_alpha_tbl
    add x4, x4, :lo12:h264_alpha_tbl
    ldrb w8, [x4, x8]
    str w8, [x28, #36]
    mov w8, w24
    ldr w15, [x19, #168]    // add eax, [rbx + H_BETA_OFF]
    add w8, w8, w15
    cmp w8, #0
    b.pl h264_deblock_frame.hcb_h
    mov w8, #0
h264_deblock_frame.hcb_h:
    cmp w8, #51
    b.le h264_deblock_frame.hcb_ok
    mov w8, #51
h264_deblock_frame.hcb_ok:
    adrp x4, h264_beta_tbl
    add x4, x4, :lo12:h264_beta_tbl
    ldrb w8, [x4, x8]
    str w8, [x28, #40]

h264_deblock_frame.he_segs:
    mov w24, #0    // seg k = 0..3 (col = k*4)
h264_deblock_frame.he_k:
    cmp w24, #4
    b.hs h264_deblock_frame.he_next
// q_ras = e*4 + k; p_ras = (e==0) ? (12 + k) : ((e-1)*4 + k)
    mov w3, w21
    lsl w3, w3, #2
    add w3, w3, w24
    cbz w21, h264_deblock_frame.he_p12
    sub w2, w21, #1
    lsl w2, w2, #2
    add w2, w2, w24
    mov w4, #0
    b h264_deblock_frame.he_bs
h264_deblock_frame.he_p12:
    add w2, w24, #12
    mov w4, #1
h264_deblock_frame.he_bs:
    ldr x0, [x28, #16]
    ldr x1, [x28, #8]
    call h264_calc_bs
    cbz w8, h264_deblock_frame.he_kn
    str x8, [x28, #-8]!
    mov w5, #0
    cmp w8, #4
    b.eq h264_deblock_frame.he_lpack
    ldr w3, [x28, #40]
    mov w13, #3
    mul w3, w3, w13
    add w3, w3, w8
    sub w3, w3, #1
    adrp x4, h264_tc0_tbl
    add x4, x4, :lo12:h264_tc0_tbl
    ldrb w5, [x4, x3]
h264_deblock_frame.he_lpack:
    lsl w8, w8, #8
    orr w5, w5, w8

// q0_ptr = cur_y + (mb_y*16 + e*4)*y_stride + mb_x*16 + k*4
    ldr w8, [x28, #8]
    lsl w8, w8, #4
    add w8, w8, w21, lsl #2
    ldr w1, [x19, #88]    // mov esi, [rbx + H_Y_STRIDE]
    mul x8, x1, x8
    ldr w3, [x28, #12]
    lsl w3, w3, #4
    add w3, w3, w24, lsl #2
    add x8, x8, x3
    ldr x0, [x19, #224]    // mov rdi, [rbx + H_CUR_Y]
    add x0, x0, x8
    mov w2, #1    // line_step = 1
    ldr w3, [x28, #32]
    ldr w4, [x28, #36]
    call h264_deblock_luma_seg

    ldr x8, [x28], #8
    tst w21, #0x1
    b.ne h264_deblock_frame.he_kn
    mov w5, #0
    cmp w8, #4
    b.eq h264_deblock_frame.he_cpack
    ldr w3, [x28, #44]
    mov w13, #3
    mul w3, w3, w13
    add w3, w3, w8
    sub w3, w3, #1
    adrp x4, h264_tc0_tbl
    add x4, x4, :lo12:h264_tc0_tbl
    ldrb w5, [x4, x3]
h264_deblock_frame.he_cpack:
    lsl w8, w8, #8
    orr w5, w5, w8
    str x5, [x28, #-8]!
// uv_off = (mb_y*8 + e*2)*uv_stride + mb_x*8 + k*2
    ldr w8, [x28, #8]
    lsl w8, w8, #3
    add w8, w8, w21, lsl #1
    ldr w1, [x19, #92]    // mov esi, [rbx + H_UV_STRIDE]
    mul x8, x1, x8
    ldr w3, [x28, #12]
    lsl w3, w3, #3
    add w3, w3, w24, lsl #1
    add x8, x8, x3
    str x8, [x28, #-8]!
    ldr x0, [x19, #232]    // mov rdi, [rbx + H_CUR_U]
    add x0, x0, x8
    mov w2, #1
    ldr w3, [x28, #52]
    ldr w4, [x28, #56]
    call h264_deblock_chroma_seg
    ldp x8, x5, [x28], #16
    ldr x0, [x19, #240]    // mov rdi, [rbx + H_CUR_V]
    add x0, x0, x8
    ldr w1, [x19, #92]    // mov esi, [rbx + H_UV_STRIDE]
    mov w2, #1
    ldr w3, [x28, #36]
    ldr w4, [x28, #40]
    call h264_deblock_chroma_seg

h264_deblock_frame.he_kn:
    add w24, w24, #1
    b h264_deblock_frame.he_k
h264_deblock_frame.he_next:
    ldr w14, [x28, #48]
    add w14, w14, #1
    str w14, [x28, #48]
    b h264_deblock_frame.he_loop

h264_deblock_frame.x_next:
    ldr w14, [x28, #4]
    add w14, w14, #1
    str w14, [x28, #4]
    b h264_deblock_frame.x_loop
h264_deblock_frame.y_next:
    ldr w14, [x28]
    add w14, w14, #1
    str w14, [x28]
    b h264_deblock_frame.y_loop

h264_deblock_frame.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
h264_deblock_frame.ret_early:
    return

// ============================================================================
// DPB Sliding-Window Reference Frame Update
// ============================================================================

// Internal: h264_dpb_store(rdi=ctx)
// Stores H_CUR_Y/U/V into DPB by zero-copy pointer swap with free/oldest slot.
h264_dpb_store:
    str x19, [x28, #-8]!
    mov x19, x0
    // cmp dword [rbx + H_LAST_REF_IDC], 0
    ldr w14, [x19, #300]
    cbz w14, h264_dpb_store.done

// On IDR, clear all existing DPB slots
    // cmp dword [rbx + H_IDR_FLAG], 0
    ldr w14, [x19, #296]
    cbz w14, h264_dpb_store.apply_mmco
    mov w3, #0
h264_dpb_store.clr_idr:
    ldr w15, [x19, #264]    // cmp ecx, [rbx + H_DPB_COUNT]
    cmp w3, w15
    b.hs h264_dpb_store.find_slot
    lsl x8, x3, #5    // imul rax, rcx, DPB_SLOT_SIZE
    add x16, x19, x8    // mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    str wzr, [x16, #328]
    add w3, w3, #1
    b h264_dpb_store.clr_idr

h264_dpb_store.apply_mmco:
// Mark any short-term ref frames deleted by MMCO=1 as unused
    mov w2, #0
h264_dpb_store.mm_del_l:
    ldr w15, [x19, #3436]    // cmp edx, [rbx + H_MMCO_DEL_CNT]
    cmp w2, w15
    b.hs h264_dpb_store.find_slot
    add x16, x19, x2, lsl #2    // mov r9d, [rbx + H_MMCO_DEL_PIC + rdx*4]
    ldr w5, [x16, #3528]
    mov w3, #0
h264_dpb_store.mm_scan:
    ldr w15, [x19, #264]    // cmp ecx, [rbx + H_DPB_COUNT]
    cmp w3, w15
    b.hs h264_dpb_store.mm_del_n
    lsl x8, x3, #5    // imul rax, rcx, DPB_SLOT_SIZE
    // cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    add x16, x19, x8
    ldr w14, [x16, #328]
    cbz w14, h264_dpb_store.mm_sn
    add x16, x19, x8    // cmp [rbx + H_DPB_SLOTS + rax + DPB_FRAME_NUM], r9d
    ldr w14, [x16, #332]
    cmp w14, w5
    b.ne h264_dpb_store.mm_sn
    add x16, x19, x8    // mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    str wzr, [x16, #328]
h264_dpb_store.mm_sn:
    add w3, w3, #1
    b h264_dpb_store.mm_scan
h264_dpb_store.mm_del_n:
    add w2, w2, #1
    b h264_dpb_store.mm_del_l

h264_dpb_store.find_slot:
// Count used slots and locate either a free slot or the oldest slot
    mov w4, #-1    // free_slot
    mov w5, #0    // oldest_slot
    mov w9, #0x7fffffff    // min_age
    mov w10, #0    // used_cnt
    mov w3, #0
h264_dpb_store.scan:
    ldr w15, [x19, #264]    // cmp ecx, [rbx + H_DPB_COUNT]
    cmp w3, w15
    b.hs h264_dpb_store.pick
    lsl x8, x3, #5    // imul rax, rcx, DPB_SLOT_SIZE
    // cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    add x16, x19, x8
    ldr w14, [x16, #328]
    cbnz w14, h264_dpb_store.is_used
    cmn w4, #1
    b.ne h264_dpb_store.s_next
    mov w4, w3
    b h264_dpb_store.s_next
h264_dpb_store.is_used:
    add w10, w10, #1
    add x16, x19, x8    // mov edx, [rbx + H_DPB_SLOTS + rax + DPB_AGE]
    ldr w2, [x16, #336]
    cmp w2, w9
    b.ge h264_dpb_store.s_next
    mov w9, w2
    mov w5, w3
h264_dpb_store.s_next:
    add w3, w3, #1
    b h264_dpb_store.scan

h264_dpb_store.pick:
// Evict oldest if used_cnt >= max_num_ref_frames OR no free slot
    ldr w8, [x19, #52]    // mov eax, [rbx + H_MAX_REF_FRAMES]
    cmp w8, #1
    b.ge h264_dpb_store.mrf_ok
    mov w8, #1
h264_dpb_store.mrf_ok:
    cmp w10, w8
    b.ge h264_dpb_store.use_oldest
    cmn w4, #1
    b.ne h264_dpb_store.swap_slot
h264_dpb_store.use_oldest:
    mov w4, w5

h264_dpb_store.swap_slot:
    lsl x8, x4, #5    // imul rax, r8, DPB_SLOT_SIZE
    ldr x3, [x19, #224]    // mov rcx, [rbx + H_CUR_Y]
    add x16, x19, x8    // mov rdx, [rbx + H_DPB_SLOTS + rax + DPB_BASE]
    ldr x2, [x16, #320]
    add x16, x19, x8    // mov [rbx + H_DPB_SLOTS + rax + DPB_BASE], rcx
    str x3, [x16, #320]
    mov w14, #1    // mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 1
    add x16, x19, x8
    str w14, [x16, #328]
    ldr w3, [x19, #304]    // mov ecx, [rbx + H_LAST_FRAME_NUM]
    add x16, x19, x8    // mov [rbx + H_DPB_SLOTS + rax + DPB_FRAME_NUM], ecx
    str w3, [x16, #332]
    ldr w14, [x19, #188]    // inc dword [rbx + H_FRAME_AGE]
    add w14, w14, #1
    str w14, [x19, #188]
    ldr w3, [x19, #188]    // mov ecx, [rbx + H_FRAME_AGE]
    add x16, x19, x8    // mov [rbx + H_DPB_SLOTS + rax + DPB_AGE], ecx
    str w3, [x16, #336]
    ldr w3, [x19, #3408]    // mov ecx, [rbx + H_LAST_POC]
    add x16, x19, x8    // mov [rbx + H_DPB_SLOTS + rax + DPB_POC], ecx
    str w3, [x16, #344]

// Save colocated zero-MV mask for this DPB slot r8d (for B-slice Spatial Direct!)
    ldr x5, [x19, #3448]    // mov r9, [rbx + H_COL_ZERO_PTR]
    cbz x5, h264_dpb_store.swap_cur
    ldr w8, [x19, #64]    // mov eax, [rbx + H_MB_COUNT]
    lsl x3, x4, #1
    mul x3, x8, x3
    add x5, x5, x3    // dst u16[mb_count]
    ldr x9, [x19, #208]    // mov r10, [rbx + H_MBINFO_PTR]
    mov w3, #0    // mb_idx = 0..mb_count-1
h264_dpb_store.cz_mb:
    ldr w15, [x19, #64]    // cmp ecx, [rbx + H_MB_COUNT]
    cmp w3, w15
    b.hs h264_dpb_store.swap_cur
    mov w10, #0    // 16-bit mask
    // cmp byte [r10 + MBI_IS_INTRA], 0
    ldrb w14, [x9, #6]
    cbnz w14, h264_dpb_store.cz_st
    str x3, [x28, #-8]!
    mov w3, #0    // blk = 0..15
h264_dpb_store.cz_b:
    cmp w3, #16
    b.hs h264_dpb_store.cz_bdone
    add x16, x9, x3    // movsx eax, byte [r10 + MBI_REF + rcx]
    ldrsb w8, [x16, #112]
    cmp w8, #0
    b.mi h264_dpb_store.cz_try1
    b.ne h264_dpb_store.cz_bn
    add x16, x9, x3, lsl #2    // mov eax, [r10 + MBI_MV + rcx*4]
    ldr w8, [x16, #48]
    b h264_dpb_store.cz_chk_mv
h264_dpb_store.cz_try1:
    add x16, x9, x3    // movsx eax, byte [r10 + MBI_REF1 + rcx]
    ldrsb w8, [x16, #192]
    cbnz w8, h264_dpb_store.cz_bn
    add x16, x9, x3, lsl #2    // mov eax, [r10 + MBI_MV1 + rcx*4]
    ldr w8, [x16, #128]
h264_dpb_store.cz_chk_mv:
    sxth w0, w8    // mvx
    add w0, w0, #1
    cmp w0, #2    // |mvx| <= 1 iff (mvx+1) <= 2 unsigned!
    b.hi h264_dpb_store.cz_bn
    asr w8, w8, #16    // mvy
    add w8, w8, #1
    cmp w8, #2
    b.hi h264_dpb_store.cz_bn
    lsr w15, w10, w3
    and w15, w15, #1
    mov w12, #1
    lsl w12, w12, w3
    orr w10, w10, w12
h264_dpb_store.cz_bn:
    add w3, w3, #1
    b h264_dpb_store.cz_b
h264_dpb_store.cz_bdone:
    ldr x3, [x28], #8
h264_dpb_store.cz_st:
    strh w10, [x5, x3, lsl #1]
    add x9, x9, #512    // add r10, MBI_SIZE
    add w3, w3, #1
    b h264_dpb_store.cz_mb

h264_dpb_store.swap_cur:
// Set new current frame buffer to the swapped-out DPB buffer
    str x2, [x19, #224]    // mov [rbx + H_CUR_Y], rdx
    mov x3, x2
    ldr x15, [x19, #280]    // add rcx, [rbx + H_U_OFF]
    add x3, x3, x15
    str x3, [x19, #232]    // mov [rbx + H_CUR_U], rcx
    mov x3, x2
    ldr x15, [x19, #288]    // add rcx, [rbx + H_V_OFF]
    add x3, x3, x15
    str x3, [x19, #240]    // mov [rbx + H_CUR_V], rcx

h264_dpb_store.done:
    ldr x19, [x28], #8
    return

// ============================================================================
// SSE2 YUV420p -> 32-bit BGRA (0xFFRRGGBB) with Cropping
// h264_yuv420_to_bgra(rdi=ctx, rsi=dst_bgra, edx=out_w, ecx=out_h)
// ============================================================================
h264_yuv420_to_bgra:
    cbz x1, h264_yuv420_to_bgra.ret_early
    cmp w2, #0
    b.le h264_yuv420_to_bgra.ret_early
    cmp w3, #0
    b.le h264_yuv420_to_bgra.ret_early

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// [rsp+0]  = copy_w, [rsp+4]  = copy_h
// [rsp+8]  = out_stride (out_w * 4)
// [rsp+16] = y_base (cropped), [rsp+24] = u_base (cropped), [rsp+32] = v_base (cropped)
// [rsp+40] = y_stride, [rsp+44] = uv_stride

    mov x19, x0
    mov x21, x1
    mov w8, w2
    lsl w8, w8, #2
    str w8, [x28, #8]    // out_stride

// copy_w = min(out_w, disp_w), copy_h = min(out_h, disp_h)
    ldr w8, [x19, #80]    // mov eax, [rbx + H_DISP_W]
    cmp w2, w8
    b.ge h264_yuv420_to_bgra.cw_ok
    mov w8, w2
h264_yuv420_to_bgra.cw_ok:
    str w8, [x28]

    ldr w8, [x19, #84]    // mov eax, [rbx + H_DISP_H]
    cmp w3, w8
    b.ge h264_yuv420_to_bgra.ch_ok
    mov w8, w3
h264_yuv420_to_bgra.ch_ok:
    str w8, [x28, #4]

    ldr w8, [x19, #88]    // mov eax, [rbx + H_Y_STRIDE]
    str w8, [x28, #40]
    ldr w8, [x19, #92]    // mov eax, [rbx + H_UV_STRIDE]
    str w8, [x28, #44]

// Cropped Y/U/V starting pointers
    ldr w8, [x19, #76]    // mov eax, [rbx + H_CROP_T]
    ldr w14, [x19, #88]    // imul eax, [rbx + H_Y_STRIDE]
    mul w8, w14, w8
    ldr w3, [x19, #72]    // mov ecx, [rbx + H_CROP_L]
    add x8, x8, x3
    ldr x15, [x19, #224]    // add rax, [rbx + H_CUR_Y]
    add x8, x8, x15
    str x8, [x28, #16]

    ldr w8, [x19, #76]    // mov eax, [rbx + H_CROP_T]
    lsr w8, w8, #1
    ldr w14, [x19, #92]    // imul eax, [rbx + H_UV_STRIDE]
    mul w8, w14, w8
    ldr w3, [x19, #72]    // mov ecx, [rbx + H_CROP_L]
    lsr w3, w3, #1
    add x8, x8, x3
    ldr x3, [x19, #232]    // mov rcx, [rbx + H_CUR_U]
    add x3, x3, x8
    str x3, [x28, #24]
    ldr x3, [x19, #240]    // mov rcx, [rbx + H_CUR_V]
    add x3, x3, x8
    str x3, [x28, #32]

    adrp x16, h264_yuv_c16
    ldr q8, [x16, :lo12:h264_yuv_c16]
    adrp x16, h264_yuv_c128
    ldr q9, [x16, :lo12:h264_yuv_c128]
    adrp x16, h264_yuv_c75
    ldr q10, [x16, :lo12:h264_yuv_c75]
    adrp x16, h264_yuv_c102
    ldr q11, [x16, :lo12:h264_yuv_c102]
    adrp x16, h264_yuv_cm25
    ldr q12, [x16, :lo12:h264_yuv_cm25]
    adrp x16, h264_yuv_cm52
    ldr q13, [x16, :lo12:h264_yuv_cm52]
    adrp x16, h264_yuv_c129
    ldr q14, [x16, :lo12:h264_yuv_c129]
    adrp x16, h264_alpha_ff
    ldr q15, [x16, :lo12:h264_alpha_ff]

    mov w22, #0    // y = 0..copy_h-1
h264_yuv420_to_bgra.row_loop:
    ldr w15, [x28, #4]
    cmp w22, w15
    b.hs h264_yuv420_to_bgra.done

    ldr w8, [x28, #40]
    mul x8, x22, x8
    ldr x15, [x28, #16]
    add x8, x8, x15
    mov x23, x8    // y_ptr

    mov w8, w22
    lsr w8, w8, #1
    ldr w3, [x28, #44]
    mul x8, x3, x8
    ldr x24, [x28, #24]
    add x24, x24, x8    // u_ptr
    ldr x4, [x28, #32]
    add x4, x4, x8    // v_ptr

    mov w3, #0    // x = 0
    ldr w5, [x28]    // copy_w

h264_yuv420_to_bgra.sse_loop:
    add w8, w3, #4
    cmp w8, w5
    b.hi h264_yuv420_to_bgra.scalar_loop

    ldr s0, [x23, x3]
    movi v7.2d, #0
    zip1 v0.16b, v0.16b, v7.16b
    sub v0.8h, v0.8h, v8.8h
    mul v0.8h, v0.8h, v10.8h
    adrp x16, h264_yuv_c32
    ldr q16, [x16, :lo12:h264_yuv_c32]
    sqadd v0.8h, v0.8h, v16.8h

    mov w2, w3
    lsr w2, w2, #1
    ldrh w8, [x24, x2]
    fmov s1, w8
    zip1 v1.16b, v1.16b, v1.16b
    zip1 v1.16b, v1.16b, v7.16b
    sub v1.8h, v1.8h, v9.8h

    ldrh w8, [x4, x2]
    fmov s2, w8
    zip1 v2.16b, v2.16b, v2.16b
    zip1 v2.16b, v2.16b, v7.16b
    sub v2.8h, v2.8h, v9.8h

    mov v3.16b, v2.16b
    mul v3.8h, v3.8h, v11.8h
    sqadd v3.8h, v3.8h, v0.8h
    sshr v3.8h, v3.8h, #6
    sqxtun v17.8b, v3.8h    // R
    sqxtun2 v17.16b, v7.8h
    mov v3.16b, v17.16b

    mov v4.16b, v1.16b
    mul v4.8h, v4.8h, v12.8h
    mov v5.16b, v2.16b
    mul v5.8h, v5.8h, v13.8h
    sqadd v4.8h, v4.8h, v5.8h
    sqadd v4.8h, v4.8h, v0.8h
    sshr v4.8h, v4.8h, #6
    sqxtun v17.8b, v4.8h    // G
    sqxtun2 v17.16b, v7.8h
    mov v4.16b, v17.16b

    mov v5.16b, v1.16b
    mul v5.8h, v5.8h, v14.8h
    sqadd v5.8h, v5.8h, v0.8h
    sshr v5.8h, v5.8h, #6
    sqxtun v17.8b, v5.8h    // B
    sqxtun2 v17.16b, v7.8h
    mov v5.16b, v17.16b

    zip1 v5.16b, v5.16b, v4.16b
    zip1 v3.16b, v3.16b, v7.16b
    zip1 v5.8h, v5.8h, v3.8h
    orr v5.16b, v5.16b, v15.16b
    add x16, x21, x3, lsl #2
    str q5, [x16]

    add w3, w3, #4
    b h264_yuv420_to_bgra.sse_loop

h264_yuv420_to_bgra.scalar_loop:
    cmp w3, w5
    b.hs h264_yuv420_to_bgra.row_next
    ldrb w8, [x23, x3]
    sub w8, w8, #16
    mov w13, #75
    mul w8, w8, w13
    add w8, w8, #32    // Yc
    mov w2, w3
    lsr w2, w2, #1
    ldrb w9, [x24, x2]
    sub w9, w9, #128    // D
    ldrb w10, [x4, x2]
    sub w10, w10, #128    // E

// B
    mov w2, w9
    mov w13, #129
    mul w2, w2, w13
    add w2, w2, w8
    asr w2, w2, #6
    cmp w2, #0
    b.pl h264_yuv420_to_bgra.bh
    mov w2, #0
h264_yuv420_to_bgra.bh:
    cmp w2, #255
    b.le h264_yuv420_to_bgra.bs
    mov w2, #255
h264_yuv420_to_bgra.bs:
    add x16, x21, x3, lsl #2
    strb w2, [x16]

// G
    mov w2, w9
    mov w13, #-25
    mul w2, w2, w13
    mov w1, w10
    mov w13, #-52
    mul w1, w1, w13
    add w2, w2, w1
    add w2, w2, w8
    asr w2, w2, #6
    cmp w2, #0
    b.pl h264_yuv420_to_bgra.gh
    mov w2, #0
h264_yuv420_to_bgra.gh:
    cmp w2, #255
    b.le h264_yuv420_to_bgra.gs
    mov w2, #255
h264_yuv420_to_bgra.gs:
    add x16, x21, x3, lsl #2
    strb w2, [x16, #1]

// R
    mov w2, w10
    mov w13, #102
    mul w2, w2, w13
    add w2, w2, w8
    asr w2, w2, #6
    cmp w2, #0
    b.pl h264_yuv420_to_bgra.rh
    mov w2, #0
h264_yuv420_to_bgra.rh:
    cmp w2, #255
    b.le h264_yuv420_to_bgra.rs
    mov w2, #255
h264_yuv420_to_bgra.rs:
    add x16, x21, x3, lsl #2
    strb w2, [x16, #2]
    mov w14, #255
    add x16, x21, x3, lsl #2
    strb w14, [x16, #3]

    add w3, w3, #1
    b h264_yuv420_to_bgra.scalar_loop

h264_yuv420_to_bgra.row_next:
    ldr w8, [x28, #8]
    add x21, x21, x8
    add w22, w22, #1
    b h264_yuv420_to_bgra.row_loop

h264_yuv420_to_bgra.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
h264_yuv420_to_bgra.ret_early:
    return

// ============================================================================
// NAL Unit Dispatcher & Public Entry Points
// ============================================================================

// Internal: h264_process_nal(rdi=ctx, rsi=nal_ptr, edx=nal_len) -> rax (0 ok, -1 err)
h264_process_nal:
    cmp w2, #2
    b.lo h264_process_nal.ok
    ldrb w8, [x1]
    tst w8, #0x80    // forbidden_zero_bit must be 0
    b.ne h264_process_nal.err
    mov w4, w8
    lsr w4, w4, #5
    and w4, w4, #0x3    // nal_ref_idc
    and w8, w8, #0x1f    // nal_unit_type
    add x1, x1, #1
    sub w2, w2, #1

    cmp w8, #7    // SPS
    b.eq h264_parse_sps
    cmp w8, #8    // PPS
    b.eq h264_parse_pps
    cmp w8, #5    // IDR slice
    b.eq h264_process_nal.slice
    cmp w8, #1    // Non-IDR slice
    b.eq h264_process_nal.slice
// SEI (6), AUD (9), Filler (12), etc.: skip cleanly
h264_process_nal.ok:
    mov w8, #0
    return
h264_process_nal.slice:
    mov w3, w8
    b h264_decode_slice
h264_process_nal.err:
    mov x8, #-1
    return

// Internal: h264_find_start_code(rdi=ptr, rsi=end) -> rax=start_ptr (or 0), edx=sc_len (3 or 4)
h264_find_start_code:
    mov x8, x0
h264_find_start_code.loop:
    add x3, x8, #3
    cmp x3, x1
    b.hi h264_find_start_code.none
    ldrb w14, [x8]
    cbnz w14, h264_find_start_code.inc
    ldrb w14, [x8, #1]
    cbnz w14, h264_find_start_code.inc
    ldrb w14, [x8, #2]
    cmp w14, #1
    b.eq h264_find_start_code.sc3
    ldrb w14, [x8, #2]
    cbnz w14, h264_find_start_code.inc
    add x3, x8, #4
    cmp x3, x1
    b.hi h264_find_start_code.none
    ldrb w14, [x8, #3]
    cmp w14, #1
    b.eq h264_find_start_code.sc4
h264_find_start_code.inc:
    add x8, x8, #1
    b h264_find_start_code.loop
h264_find_start_code.sc3:
    mov w2, #3
    return
h264_find_start_code.sc4:
    mov w2, #4
    return
h264_find_start_code.none:
    mov w8, #0
    mov w2, #0
    return

// ============================================================================
// h264_decode_nal_stream(rdi=sample_ptr, esi=sample_len, rdx=out_bgra_ptr,
//                        ecx=out_w, r8d=out_h) -> rax (0 ok, -1 err)
// Decodes length-prefixed AVC or Annex-B NAL stream for one video frame.
// ============================================================================
h264_decode_nal_stream:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
// [rsp+0]  = out_bgra_ptr
// [rsp+8]  = out_w, [rsp+12] = out_h
// [rsp+16] = sample_ptr, [rsp+24] = sample_end

    cbz x0, h264_decode_nal_stream.fail
    cmp w1, #2
    b.lt h264_decode_nal_stream.fail

    str x2, [x28]
    str w3, [x28, #8]
    str w4, [x28, #12]
    str x0, [x28, #16]
    mov w8, w1
    add x21, x0, x8
    str x21, [x28, #24]

    call h264_ensure_ctx
    cbz x8, h264_decode_nal_stream.fail
    mov x19, x8
    str wzr, [x19, #272]    // mov dword [rbx + H_DECODED_SLICE], 0
    str wzr, [x19, #296]    // mov dword [rbx + H_IDR_FLAG], 0

// Decide between length-prefixed AVC and Annex-B start codes
    ldr x22, [x28, #16]    // cur
    // cmp dword [rbx + H_HAS_AVCC], 0
    ldr w14, [x19, #28]
    cbz w14, h264_decode_nal_stream.try_annexb
// Check if first length-prefixed NAL is valid and not a 00 00 00 01 start code
    ldr w23, [x19, #24]    // mov r14d, [rbx + H_NAL_LEN_SIZE]
    add x8, x22, x23
    cmp x8, x21
    b.hi h264_decode_nal_stream.try_annexb
    mov w24, #0
    mov w3, #0
h264_decode_nal_stream.peek_len:
    cmp w3, w23
    b.hs h264_decode_nal_stream.chk_len
    lsl w24, w24, #8
    ldrb w8, [x22, x3]
    orr w24, w24, w8
    add w3, w3, #1
    b h264_decode_nal_stream.peek_len
h264_decode_nal_stream.chk_len:
    cmp w24, #2
    b.lo h264_decode_nal_stream.try_annexb    // length 0 or 1 (e.g. 00 00 00 01 Annex-B!)
    add x8, x22, x23
    add x8, x8, x24
    cmp x8, x21
    b.hi h264_decode_nal_stream.try_annexb

// --- Length-Prefixed AVC NAL Loop ---
h264_decode_nal_stream.avc_loop:
    ldr w23, [x19, #24]    // mov r14d, [rbx + H_NAL_LEN_SIZE]
    add x8, x22, x23
    cmp x8, x21
    b.hi h264_decode_nal_stream.finish_frame
    mov w24, #0
    mov w3, #0
h264_decode_nal_stream.read_len:
    cmp w3, w23
    b.hs h264_decode_nal_stream.got_len
    lsl w24, w24, #8
    ldrb w8, [x22, x3]
    orr w24, w24, w8
    add w3, w3, #1
    b h264_decode_nal_stream.read_len
h264_decode_nal_stream.got_len:
    add x22, x22, x23
    cbz w24, h264_decode_nal_stream.avc_loop
    mov x8, x21
    sub x8, x8, x22
    cmp x24, x8
    b.hi h264_decode_nal_stream.finish_frame
    mov x0, x19
    mov x1, x22
    mov w2, w24
    call h264_process_nal
    add x22, x22, x24
    cbnz x8, h264_decode_nal_stream.fail
    b h264_decode_nal_stream.avc_loop

// --- Annex-B Start-Code NAL Loop ---
h264_decode_nal_stream.try_annexb:
    mov x0, x22
    mov x1, x21
    call h264_find_start_code
    cbz x8, h264_decode_nal_stream.fail
    add x22, x8, x2    // start of first NAL payload

h264_decode_nal_stream.ab_loop:
    cmp x22, x21
    b.hs h264_decode_nal_stream.finish_frame
    mov x0, x22
    mov x1, x21
    call h264_find_start_code
    cbz x8, h264_decode_nal_stream.ab_last
    mov x23, x8    // next_sc
    mov w24, w2    // next_sc_len
    mov x2, x23
    sub x2, x2, x22
    mov x0, x19
    mov x1, x22
    call h264_process_nal
    cbnz x8, h264_decode_nal_stream.fail
    add x22, x23, x24
    b h264_decode_nal_stream.ab_loop

h264_decode_nal_stream.ab_last:
    mov x2, x21
    sub x2, x2, x22
    mov x0, x19
    mov x1, x22
    call h264_process_nal
    cbnz x8, h264_decode_nal_stream.fail

h264_decode_nal_stream.finish_frame:
    // cmp dword [rbx + H_DECODED_SLICE], 0
    ldr w14, [x19, #272]
    cbz w14, h264_decode_nal_stream.fail

// 1. In-loop deblocking filter BEFORE storing into DPB!
    mov x0, x19
    call h264_deblock_frame

// 2. YUV420p -> BGRA output (before DPB swaps H_CUR_Y!)
    ldr x1, [x28]
    cbz x1, h264_decode_nal_stream.store_dpb
    mov x0, x19
    ldr w2, [x28, #8]
    ldr w3, [x28, #12]
    call h264_yuv420_to_bgra

h264_decode_nal_stream.store_dpb:
// 3. Store reconstructed frame into DPB for future P-frames
    mov x0, x19
    call h264_dpb_store

    mov w8, #0
    b h264_decode_nal_stream.out

h264_decode_nal_stream.fail:
    mov x8, #-1
h264_decode_nal_stream.out:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// h264_decode_annexb(rdi=data, rsi=len, rdx=img_asset_ptr) -> rax (0 ok, -1 err)
// Convenience single-frame Annex-B entry for fuzzing & standalone tests.
// ============================================================================
h264_decode_annexb:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp+0]=data, [rsp+8]=len, [rsp+16]=img_asset_ptr

    cbz x0, h264_decode_annexb.fail
    cbz x2, h264_decode_annexb.fail
    cmp x1, #6
    b.lo h264_decode_annexb.fail
    mov x13, #0x4000000    // 64 MB sanity cap
    cmp x1, x13
    b.hi h264_decode_annexb.fail

    str x0, [x28]
    str x1, [x28, #8]
    str x2, [x28, #16]

    call h264_ensure_ctx
    cbz x8, h264_decode_annexb.fail
    mov x19, x8
    str wzr, [x19, #28]    // mov dword [rbx + H_HAS_AVCC], 0

// Decode frame (without BGRA first, so SPS establishes exact dimensions!)
    ldr x0, [x28]
    ldr w1, [x28, #8]
    mov w2, #0    // out_bgra = NULL for pass 1
    mov w3, #0
    mov w4, #0
    call h264_decode_nal_stream
    cbnz x8, h264_decode_annexb.fail

    // cmp dword [rbx + H_SPS_VALID], 0
    ldr w14, [x19, #32]
    cbz w14, h264_decode_annexb.fail
    ldr w21, [x19, #80]    // mov r12d, [rbx + H_DISP_W]
    ldr w22, [x19, #84]    // mov r13d, [rbx + H_DISP_H]
    cmp w21, #0
    b.le h264_decode_annexb.fail
    cmp w22, #0
    b.le h264_decode_annexb.fail

// Note: h264_dpb_store may have swapped H_CUR_Y into a DPB slot; locate the
// most recently decoded frame (if H_LAST_REF_IDC != 0, it is in DPB at H_FRAME_AGE!)
    ldr x23, [x19, #224]    // mov r14, [rbx + H_CUR_Y]
    // cmp dword [rbx + H_LAST_REF_IDC], 0
    ldr w14, [x19, #300]
    cbz w14, h264_decode_annexb.alloc_img
    ldr w3, [x19, #188]    // mov ecx, [rbx + H_FRAME_AGE]
    mov w8, #0
h264_decode_annexb.find_latest:
    ldr w15, [x19, #264]    // cmp eax, [rbx + H_DPB_COUNT]
    cmp w8, w15
    b.hs h264_decode_annexb.alloc_img
    lsl x2, x8, #5    // imul rdx, rax, DPB_SLOT_SIZE
    // cmp dword [rbx + H_DPB_SLOTS + rdx + DPB_USED], 0
    add x16, x19, x2
    ldr w14, [x16, #328]
    cbz w14, h264_decode_annexb.fl_next
    add x16, x19, x2    // cmp [rbx + H_DPB_SLOTS + rdx + DPB_AGE], ecx
    ldr w14, [x16, #336]
    cmp w14, w3
    b.ne h264_decode_annexb.fl_next
    add x16, x19, x2    // mov r14, [rbx + H_DPB_SLOTS + rdx + DPB_BASE]
    ldr x23, [x16, #320]
    b h264_decode_annexb.alloc_img
h264_decode_annexb.fl_next:
    add w8, w8, #1
    b h264_decode_annexb.find_latest

h264_decode_annexb.alloc_img:
    ldr x24, [x28, #16]    // img_asset_ptr
    mov w8, w21
    mul x8, x22, x8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    mov x0, x8
    str x8, [x28, #-8]!
    call mem_alloc_pages
    ldr x3, [x28], #8
    cbz x8, h264_decode_annexb.fail

    str x8, [x24]    // mov [r15 + IMG_PIXELS], rax
    str x3, [x24, #8]    // mov [r15 + IMG_ALLOC_SIZE], rcx
    str w21, [x24, #16]    // mov [r15 + IMG_WIDTH], r12d
    str w22, [x24, #20]    // mov [r15 + IMG_HEIGHT], r13d
    mov w14, #1    // mov dword [r15 + IMG_VALID], 1
    str w14, [x24, #36]

// Temporarily point H_CUR_Y/U/V at r14 for BGRA conversion, then restore
    ldr x14, [x19, #224]    // push qword [rbx + H_CUR_Y]
    str x14, [x28, #-8]!
    ldr x14, [x19, #232]    // push qword [rbx + H_CUR_U]
    str x14, [x28, #-8]!
    ldr x14, [x19, #240]    // push qword [rbx + H_CUR_V]
    str x14, [x28, #-8]!
    str x23, [x19, #224]    // mov [rbx + H_CUR_Y], r14
    mov x3, x23
    ldr x15, [x19, #280]    // add rcx, [rbx + H_U_OFF]
    add x3, x3, x15
    str x3, [x19, #232]    // mov [rbx + H_CUR_U], rcx
    mov x3, x23
    ldr x15, [x19, #288]    // add rcx, [rbx + H_V_OFF]
    add x3, x3, x15
    str x3, [x19, #240]    // mov [rbx + H_CUR_V], rcx

    mov x0, x19
    mov x1, x8
    mov w2, w21
    mov w3, w22
    call h264_yuv420_to_bgra

    ldr x14, [x28], #8    // pop qword [rbx + H_CUR_V]
    str x14, [x19, #240]
    ldr x14, [x28], #8    // pop qword [rbx + H_CUR_U]
    str x14, [x19, #232]
    ldr x14, [x28], #8    // pop qword [rbx + H_CUR_Y]
    str x14, [x19, #224]

    mov w8, #0
    b h264_decode_annexb.out
h264_decode_annexb.fail:
    mov x8, #-1
h264_decode_annexb.out:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// H.264 Main Profile CABAC Arithmetic Engine (ITU-T H.264 Section 9.3)
// ============================================================================

// Internal: cabac_init(rdi=ctx)
cabac_init:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0

// Select init table: cabac_init_I if I-slice, else cabac_init_PB[cabac_init_idc]
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 2
    cmp w14, #2
    b.ne cabac_init.use_pb
    adrp x21, cabac_init_I
    add x21, x21, :lo12:cabac_init_I
    b cabac_init.init_ctx
cabac_init.use_pb:
    ldr w8, [x19, #3380]    // mov eax, [rbx + H_CABAC_INIT_IDC]
    mov w13, #530
    mul w8, w8, w13
    adrp x21, cabac_init_PB0
    add x21, x21, :lo12:cabac_init_PB0
    add x21, x21, x8

cabac_init.init_ctx:
    ldr w22, [x19, #152]    // mov r13d, [rbx + H_SLICE_QP]
    mov w3, #0
cabac_init.ci_loop:
    cmp w3, #276
    b.hs cabac_init.init_engine
// I-slice uses 0..10 and 60..275; P/B-slice uses 11..275
    mov x2, x3
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 2
    cmp w14, #2
    b.ne cabac_init.ci_pb_idx
    cmp w3, #11
    b.lo cabac_init.ci_rd
    cmp w3, #60
    b.lo cabac_init.ci_next
    sub x2, x2, #49
    b cabac_init.ci_rd
cabac_init.ci_pb_idx:
    cmp w3, #11
    b.lo cabac_init.ci_next
    sub x2, x2, #11
cabac_init.ci_rd:
    add x16, x21, x2, lsl #1    // m
    ldrsb w8, [x16]
    mul w8, w22, w8
    asr w8, w8, #4
    add x16, x21, x2, lsl #1    // n
    ldrsb w2, [x16, #1]
    add w8, w8, w2
    cmp w8, #1
    b.ge cabac_init.ci_lo
    mov w8, #1
cabac_init.ci_lo:
    cmp w8, #126
    b.le cabac_init.ci_hi
    mov w8, #126
cabac_init.ci_hi:
    cmp w8, #63
    b.gt cabac_init.ci_mps1
    mov w2, #63
    sub w2, w2, w8
    lsl w2, w2, #1    // (pState << 1) | 0
    b cabac_init.ci_st
cabac_init.ci_mps1:
    sub w2, w8, #64
    lsl w2, w2, #1
    orr w2, w2, #0x1    // (pState << 1) | 1
cabac_init.ci_st:
    add x16, x19, x3    // mov [rbx + H_CABAC_CTX + rcx], dl
    strb w2, [x16, #3800]
cabac_init.ci_next:
    add w3, w3, #1
    b cabac_init.ci_loop

cabac_init.init_engine:
// Byte-align bitstream (skip cabac_alignment_one_bit)
    ldr w8, [x19, #8]    // mov eax, [rbx + H_BS_BITPOS]
    add w8, w8, #7
    and w8, w8, #0xfffffff8
    str w8, [x19, #8]    // mov [rbx + H_BS_BITPOS], eax
    mov w14, #510    // mov dword [rbx + H_CABAC_RANGE], 510
    str w14, [x19, #3440]
    mov x0, x19
    mov w1, #9
    call bs_read_bits
    str w8, [x19, #3444]    // mov [rbx + H_CABAC_OFFSET], eax
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: cabac_read_bit(rdi=ctx) -> eax (0/1, fast inline-friendly)
cabac_read_bit:
    ldr w3, [x0, #8]    // mov ecx, [rdi + H_BS_BITPOS]
    ldr w15, [x0, #12]    // cmp ecx, [rdi + H_BS_BITLEN]
    cmp w3, w15
    b.hs cabac_read_bit.eof
    add w8, w3, #1
    str w8, [x0, #8]    // mov [rdi + H_BS_BITPOS], eax
    ldr x4, [x0]    // mov r8, [rdi + H_BS_BUF]
    mov w8, w3
    lsr w8, w8, #3
    and w3, w3, #0x7
    ldrb w8, [x4, x8]
    mov w2, #7
    sub w2, w2, w3
    mov w3, w2
    lsr w8, w8, w3
    and w8, w8, #0x1
    return
cabac_read_bit.eof:
    mov w14, #1    // mov dword [rdi + H_BS_EOF], 1
    str w14, [x0, #20]
    mov w8, #0
    return

// Internal: cabac_dec_bin(rdi=ctx, esi=ctxIdx) -> eax (0/1)
cabac_dec_bin:
    add x16, x0, x1    // movzx r9d, byte [rdi + H_CABAC_CTX + rsi]
    ldrb w5, [x16, #3800]
    mov w9, w5
    lsr w9, w9, #1    // pState (0..63)
    and w5, w5, #0x1    // valMPS (0/1)

    ldr w8, [x0, #3440]    // mov eax, [rdi + H_CABAC_RANGE]
    mov w3, w8
    lsr w3, w3, #6
    and w3, w3, #0x3    // qRangeIdx
    mov w2, w9
    lsl w2, w2, #2
    orr w2, w2, w3
    adrp x10, cabac_lps_range
    add x10, x10, :lo12:cabac_lps_range
    ldrb w10, [x10, x2]    // codIRangeLPS

    sub w8, w8, w10    // codIRange -= codIRangeLPS
    ldr w2, [x0, #3444]    // mov edx, [rdi + H_CABAC_OFFSET]
    cmp w2, w8
    b.hs cabac_dec_bin.lps

// MPS
    str w8, [x0, #3440]    // mov [rdi + H_CABAC_RANGE], eax
    cmp w9, #62
    b.hs cabac_dec_bin.mps_st
    add w9, w9, #1
cabac_dec_bin.mps_st:
    lsl w9, w9, #1
    orr w9, w9, w5
    add x16, x0, x1    // mov [rdi + H_CABAC_CTX + rsi], r10b
    strb w9, [x16, #3800]
    mov w10, w5    // binVal = valMPS
    b cabac_dec_bin.renorm

cabac_dec_bin.lps:
    sub w2, w2, w8
    str w2, [x0, #3444]    // mov [rdi + H_CABAC_OFFSET], edx
    str w10, [x0, #3440]    // mov [rdi + H_CABAC_RANGE], r11d
    mov w10, w5
    eor w10, w10, #0x1    // binVal = !valMPS
    cbnz w9, cabac_dec_bin.lps_tr
    eor w5, w5, #0x1    // flip valMPS when pState == 0
cabac_dec_bin.lps_tr:
    adrp x4, cabac_trans_lps
    add x4, x4, :lo12:cabac_trans_lps
    ldrb w9, [x4, x9]
    lsl w9, w9, #1
    orr w9, w9, w5
    add x16, x0, x1    // mov [rdi + H_CABAC_CTX + rsi], r10b
    strb w9, [x16, #3800]

cabac_dec_bin.renorm:
    ldr w14, [x0, #3440]    // cmp dword [rdi + H_CABAC_RANGE], 256
    cmp w14, #256
    b.hs cabac_dec_bin.done
    ldr w14, [x0, #3440]    // shl dword [rdi + H_CABAC_RANGE], 1
    lsl w14, w14, #1
    str w14, [x0, #3440]
    ldr w14, [x0, #3444]    // shl dword [rdi + H_CABAC_OFFSET], 1
    lsl w14, w14, #1
    str w14, [x0, #3444]
    str x10, [x28, #-8]!
    call cabac_read_bit
    ldr x10, [x28], #8
    ldr w14, [x0, #3444]    // or [rdi + H_CABAC_OFFSET], eax
    orr w14, w14, w8
    str w14, [x0, #3444]
    b cabac_dec_bin.renorm
cabac_dec_bin.done:
    mov w8, w10
    return

// Internal: cabac_dec_bypass(rdi=ctx) -> eax (0/1)
cabac_dec_bypass:
    ldr w14, [x0, #3444]    // shl dword [rdi + H_CABAC_OFFSET], 1
    lsl w14, w14, #1
    str w14, [x0, #3444]
    call cabac_read_bit
    ldr w15, [x0, #3444]    // or eax, [rdi + H_CABAC_OFFSET]
    orr w8, w8, w15
    ldr w3, [x0, #3440]    // mov ecx, [rdi + H_CABAC_RANGE]
    cmp w8, w3
    b.hs cabac_dec_bypass.one
    str w8, [x0, #3444]    // mov [rdi + H_CABAC_OFFSET], eax
    mov w8, #0
    return
cabac_dec_bypass.one:
    sub w8, w8, w3
    str w8, [x0, #3444]    // mov [rdi + H_CABAC_OFFSET], eax
    mov w8, #1
    return

// Internal: cabac_dec_terminate(rdi=ctx) -> eax (0/1)
cabac_dec_terminate:
    ldr w8, [x0, #3440]    // mov eax, [rdi + H_CABAC_RANGE]
    sub w8, w8, #2
    ldr w14, [x0, #3444]    // cmp [rdi + H_CABAC_OFFSET], eax
    cmp w14, w8
    b.hs cabac_dec_terminate.term
    str w8, [x0, #3440]    // mov [rdi + H_CABAC_RANGE], eax
    cmp w8, #256
    b.hs cabac_dec_terminate.ret0
    ldr w14, [x0, #3440]    // shl dword [rdi + H_CABAC_RANGE], 1
    lsl w14, w14, #1
    str w14, [x0, #3440]
    ldr w14, [x0, #3444]    // shl dword [rdi + H_CABAC_OFFSET], 1
    lsl w14, w14, #1
    str w14, [x0, #3444]
    call cabac_read_bit
    ldr w14, [x0, #3444]    // or [rdi + H_CABAC_OFFSET], eax
    orr w14, w14, w8
    str w14, [x0, #3444]
cabac_dec_terminate.ret0:
    mov w8, #0
    return
cabac_dec_terminate.term:
    mov w8, #1
    return

// ============================================================================
// CABAC Syntax Element Decoders (mb_skip, mb_type, sub_mb_type, ref, mvd, cbp)
// ============================================================================

// Internal: cabac_dec_mb_skip(rdi=ctx) -> eax (0/1)
cabac_dec_mb_skip:
    ldr x4, [x0, #312]    // mov r8, [rdi + H_CUR_MB_PTR]
    ldr w5, [x0, #1188]    // mov r9d, [rdi + H_MB_AVAIL]
    mov w1, #0
    tst w5, #0x1
    b.eq cabac_dec_mb_skip.chk_t
    // cmp byte [r8 - MBI_SIZE + MBI_IS_SKIP], 0
    ldrb w14, [x4, #-231]
    cbnz w14, cabac_dec_mb_skip.chk_t
    add w1, w1, #1
cabac_dec_mb_skip.chk_t:
    tst w5, #0x2
    b.eq cabac_dec_mb_skip.go
    ldr w8, [x0, #56]    // mov eax, [rdi + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x9, x4
    sub x9, x9, x8
    // cmp byte [r10 + MBI_IS_SKIP], 0
    ldrb w14, [x9, #281]
    cbnz w14, cabac_dec_mb_skip.go
    add w1, w1, #1
cabac_dec_mb_skip.go:
    add w1, w1, #11
    ldr w14, [x0, #140]    // cmp dword [rdi + H_SLICE_TYPE], 1
    cmp w14, #1
    b.ne cabac_dec_mb_skip.call_b
    add w1, w1, #13    // B-slice base = 24
cabac_dec_mb_skip.call_b:
    b cabac_dec_bin

// Internal: cabac_dec_intra_suffix(rdi=ctx, esi=ctx_base, edx=is_islice) -> eax (0..25)
cabac_dec_intra_suffix:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov w21, w1    // ctx_base (3, 17, or 32)
    mov w22, w2    // is_islice (1 or 0)

    cbz w22, cabac_dec_intra_suffix.pb_b0
// I-slice: ctx = condA + condB where condX = (X avail && X.type != 0 [I_4x4])
    ldr x4, [x19, #312]    // mov r8, [rbx + H_CUR_MB_PTR]
    ldr w5, [x19, #1188]    // mov r9d, [rbx + H_MB_AVAIL]
    mov w3, #0
    tst w5, #0x1
    b.eq cabac_dec_intra_suffix.i_t
    // cmp byte [r8 - MBI_SIZE + MBI_TYPE], 0
    sub x16, x4, #512
    ldrb w14, [x16]
    cbz w14, cabac_dec_intra_suffix.i_t
    add w3, w3, #1
cabac_dec_intra_suffix.i_t:
    tst w5, #0x2
    b.eq cabac_dec_intra_suffix.i_b0
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x9, x4
    sub x9, x9, x8
    // cmp byte [r10 + MBI_TYPE], 0
    ldrb w14, [x9]
    cbz w14, cabac_dec_intra_suffix.i_b0
    add w3, w3, #1
cabac_dec_intra_suffix.i_b0:
    add w1, w21, w3
    mov x0, x19
    call cabac_dec_bin
    cbz w8, cabac_dec_intra_suffix.ret_i4
    add w21, w21, #2
    b cabac_dec_intra_suffix.chk_pcm
cabac_dec_intra_suffix.pb_b0:
    mov x0, x19
    mov w1, w21
    call cabac_dec_bin
    cbz w8, cabac_dec_intra_suffix.ret_i4

cabac_dec_intra_suffix.chk_pcm:
    mov x0, x19
    call cabac_dec_terminate
    cbnz w8, cabac_dec_intra_suffix.ret_pcm

// I_16x16: 1 + 12*cbp_l + 4*cbp_c + pred_mode
    mov w23, #1
    mov x0, x19
    add w1, w21, #1
    call cabac_dec_bin
    cbz w8, cabac_dec_intra_suffix.i16_c
    add w23, w23, #12
cabac_dec_intra_suffix.i16_c:
    mov x0, x19
    add w1, w21, #2
    call cabac_dec_bin
    cbz w8, cabac_dec_intra_suffix.i16_p
    add w23, w23, #4
    mov x0, x19
    add w1, w21, #2
    add w1, w1, w22    // +3 for I-slice, +2 for P/B
    call cabac_dec_bin
    lsl w8, w8, #2
    add w23, w23, w8
cabac_dec_intra_suffix.i16_p:
    mov x0, x19
    add w1, w21, #3
    add w1, w1, w22    // +4 for I-slice, +3 for P/B
    call cabac_dec_bin
    lsl w8, w8, #1
    add w23, w23, w8
    mov x0, x19
    add w1, w21, #3
    add w1, w1, w22, lsl #1    // +5 for I-slice, +3 for P/B
    call cabac_dec_bin
    add w8, w8, w23
    b cabac_dec_intra_suffix.done

cabac_dec_intra_suffix.ret_i4:
    mov w8, #0
    b cabac_dec_intra_suffix.done
cabac_dec_intra_suffix.ret_pcm:
    mov w8, #25
cabac_dec_intra_suffix.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: cabac_dec_mb_type(rdi=ctx) -> eax (mb_type for current slice type)
cabac_dec_mb_type:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    ldr w8, [x19, #140]    // mov eax, [rbx + H_SLICE_TYPE]
    cmp w8, #2
    b.eq cabac_dec_mb_type.t_i
    cmp w8, #1
    b.eq cabac_dec_mb_type.t_b

// --- P-slice ---
    mov x0, x19
    mov w1, #14
    call cabac_dec_bin
    cbnz w8, cabac_dec_mb_type.p_intra
    mov x0, x19
    mov w1, #15
    call cabac_dec_bin
    cbnz w8, cabac_dec_mb_type.p_168
    mov x0, x19
    mov w1, #16
    call cabac_dec_bin
// 0 -> P_L0_16x16 (0), 1 -> P_8x8 (3)
    mov w13, #3
    mul w8, w8, w13
    b cabac_dec_mb_type.done
cabac_dec_mb_type.p_168:
    mov x0, x19
    mov w1, #17
    call cabac_dec_bin
// 0 -> P_8x16 (2), 1 -> P_16x8 (1)
    mov w3, #2
    sub w3, w3, w8
    mov w8, w3
    b cabac_dec_mb_type.done
cabac_dec_mb_type.p_intra:
    mov x0, x19
    mov w1, #17
    mov w2, #0
    call cabac_dec_intra_suffix
    add w8, w8, #5
    b cabac_dec_mb_type.done

// --- I-slice ---
cabac_dec_mb_type.t_i:
    mov x0, x19
    mov w1, #3
    mov w2, #1
    call cabac_dec_intra_suffix
    b cabac_dec_mb_type.done

// --- B-slice ---
cabac_dec_mb_type.t_b:
    ldr x4, [x19, #312]    // mov r8, [rbx + H_CUR_MB_PTR]
    ldr w5, [x19, #1188]    // mov r9d, [rbx + H_MB_AVAIL]
    mov w3, #0
    tst w5, #0x1
    b.eq cabac_dec_mb_type.b_t
    // cmp byte [r8 - MBI_SIZE + MBI_IS_DIRECT], 0
    ldrb w14, [x4, #-230]
    cbnz w14, cabac_dec_mb_type.b_t
    add w3, w3, #1
cabac_dec_mb_type.b_t:
    tst w5, #0x2
    b.eq cabac_dec_mb_type.b_b0
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x9, x4
    sub x9, x9, x8
    // cmp byte [r10 + MBI_IS_DIRECT], 0
    ldrb w14, [x9, #282]
    cbnz w14, cabac_dec_mb_type.b_b0
    add w3, w3, #1
cabac_dec_mb_type.b_b0:
    mov x0, x19
    add w1, w3, #27
    call cabac_dec_bin
    cbz w8, cabac_dec_mb_type.b_direct
    mov x0, x19
    mov w1, #30
    call cabac_dec_bin
    cbnz w8, cabac_dec_mb_type.b_gt2
    mov x0, x19
    mov w1, #32
    call cabac_dec_bin
    add w8, w8, #1    // 1 or 2
    b cabac_dec_mb_type.done
cabac_dec_mb_type.b_gt2:
    mov x0, x19
    mov w1, #31
    call cabac_dec_bin
    lsl w8, w8, #3
    mov w21, w8
    mov x0, x19
    mov w1, #32
    call cabac_dec_bin
    lsl w8, w8, #2
    orr w21, w21, w8
    mov x0, x19
    mov w1, #32
    call cabac_dec_bin
    lsl w8, w8, #1
    orr w21, w21, w8
    mov x0, x19
    mov w1, #32
    call cabac_dec_bin
    orr w21, w21, w8
    cmp w21, #8
    b.lo cabac_dec_mb_type.b_3_10
    cmp w21, #13
    b.eq cabac_dec_mb_type.b_intra
    cmp w21, #14
    b.eq cabac_dec_mb_type.b_11
    cmp w21, #15
    b.eq cabac_dec_mb_type.b_22
// 8..12 -> (bits<<1) + bin(32) - 4  (gives 12..21)
    mov x0, x19
    mov w1, #32
    call cabac_dec_bin
    add w8, w8, w21, lsl #1
    sub w8, w8, #4
    b cabac_dec_mb_type.done
cabac_dec_mb_type.b_3_10:
    add w8, w21, #3
    b cabac_dec_mb_type.done
cabac_dec_mb_type.b_11:
    mov w8, #11
    b cabac_dec_mb_type.done
cabac_dec_mb_type.b_22:
    mov w8, #22
    b cabac_dec_mb_type.done
cabac_dec_mb_type.b_intra:
    mov x0, x19
    mov w1, #32
    mov w2, #0
    call cabac_dec_intra_suffix
    add w8, w8, #23
    b cabac_dec_mb_type.done
cabac_dec_mb_type.b_direct:
    mov w8, #0
cabac_dec_mb_type.done:
    ldp x21, x19, [x28], #16
    return

// Internal: cabac_dec_p_sub_mb_type(rdi=ctx) -> eax (0..3)
cabac_dec_p_sub_mb_type:
    str x19, [x28, #-8]!
    mov x19, x0
    mov w1, #21
    call cabac_dec_bin
    cbnz w8, cabac_dec_p_sub_mb_type.r0
    mov x0, x19
    mov w1, #22
    call cabac_dec_bin
    cbz w8, cabac_dec_p_sub_mb_type.r1
    mov x0, x19
    mov w1, #23
    call cabac_dec_bin
// 1 -> 2 (4x8), 0 -> 3 (4x4)
    mov w3, #3
    sub w3, w3, w8
    mov w8, w3
    ldr x19, [x28], #8
    return
cabac_dec_p_sub_mb_type.r0:
    mov w8, #0
    ldr x19, [x28], #8
    return
cabac_dec_p_sub_mb_type.r1:
    mov w8, #1
    ldr x19, [x28], #8
    return

// Internal: cabac_dec_b_sub_mb_type(rdi=ctx) -> eax (0..12)
cabac_dec_b_sub_mb_type:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w1, #36
    call cabac_dec_bin
    cbz w8, cabac_dec_b_sub_mb_type.r0
    mov x0, x19
    mov w1, #37
    call cabac_dec_bin
    cbnz w8, cabac_dec_b_sub_mb_type.ge3
    mov x0, x19
    mov w1, #39
    call cabac_dec_bin
    add w8, w8, #1    // 1 or 2
    b cabac_dec_b_sub_mb_type.done
cabac_dec_b_sub_mb_type.ge3:
    mov w21, #3
    mov x0, x19
    mov w1, #38
    call cabac_dec_bin
    cbz w8, cabac_dec_b_sub_mb_type.last2
    mov x0, x19
    mov w1, #39
    call cabac_dec_bin
    cbz w8, cabac_dec_b_sub_mb_type.add4
    mov x0, x19
    mov w1, #39
    call cabac_dec_bin
    add w8, w8, #11    // 11 or 12
    b cabac_dec_b_sub_mb_type.done
cabac_dec_b_sub_mb_type.add4:
    add w21, w21, #4
cabac_dec_b_sub_mb_type.last2:
    mov x0, x19
    mov w1, #39
    call cabac_dec_bin
    lsl w8, w8, #1
    add w21, w21, w8
    mov x0, x19
    mov w1, #39
    call cabac_dec_bin
    add w8, w8, w21
    b cabac_dec_b_sub_mb_type.done
cabac_dec_b_sub_mb_type.r0:
    mov w8, #0
cabac_dec_b_sub_mb_type.done:
    ldp x21, x19, [x28], #16
    return

// Internal: cabac_dec_i4_mode(rdi=ctx, esi=pred_mode) -> eax (0..8)
cabac_dec_i4_mode:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov w1, #68
    call cabac_dec_bin
    cbnz w8, cabac_dec_i4_mode.use_pred
    mov x0, x19
    mov w1, #69
    call cabac_dec_bin
    mov w22, w8
    mov x0, x19
    mov w1, #69
    call cabac_dec_bin
    lsl w8, w8, #1
    orr w22, w22, w8
    mov x0, x19
    mov w1, #69
    call cabac_dec_bin
    lsl w8, w8, #2
    orr w22, w22, w8
    cmp w22, w21
    b.lt cabac_dec_i4_mode.ret_m
    add w22, w22, #1
cabac_dec_i4_mode.ret_m:
    mov w8, w22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
cabac_dec_i4_mode.use_pred:
    mov w8, w21
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: cabac_dec_qp_delta(rdi=ctx) -> eax (signed delta)
cabac_dec_qp_delta:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    ldr w1, [x19, #3420]    // mov esi, [rbx + H_LAST_QP_DELTA]
    add w1, w1, #60
    call cabac_dec_bin
    cbz w8, cabac_dec_qp_delta.ret0
    mov w21, #1
    mov x0, x19
    mov w1, #62
    call cabac_dec_bin
    cbz w8, cabac_dec_qp_delta.map
    add w21, w21, #1
cabac_dec_qp_delta.l2:
    cmp w21, #104
    b.hs cabac_dec_qp_delta.map
    mov x0, x19
    mov w1, #63
    call cabac_dec_bin
    cbz w8, cabac_dec_qp_delta.map
    add w21, w21, #1
    b cabac_dec_qp_delta.l2
cabac_dec_qp_delta.map:
// codeNum -> signed: odd -> (c+1)>>1, even -> -(c>>1)
    tst w21, #0x1
    b.eq cabac_dec_qp_delta.even
    add w8, w21, #1
    lsr w8, w8, #1
    ldp x21, x19, [x28], #16
    return
cabac_dec_qp_delta.even:
    mov w8, w21
    lsr w8, w8, #1
    neg w8, w8
    ldp x21, x19, [x28], #16
    return
cabac_dec_qp_delta.ret0:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// Internal: h264_read_chroma_mode(rdi=ctx) -> eax (0..3)
h264_read_chroma_mode:
    // cmp dword [rdi + H_ENTROPY_MODE], 0
    ldr w14, [x0, #3360]
    cbz w14, bs_read_ue
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x4, [x19, #312]    // mov r8, [rbx + H_CUR_MB_PTR]
    ldr w5, [x19, #1188]    // mov r9d, [rbx + H_MB_AVAIL]
    mov w1, #0
    tst w5, #0x1
    b.eq h264_read_chroma_mode.chk_t
    // cmp byte [r8 - MBI_SIZE + MBI_CHROMA_MODE], 0
    ldrb w14, [x4, #-232]
    cbz w14, h264_read_chroma_mode.chk_t
    add w1, w1, #1
h264_read_chroma_mode.chk_t:
    tst w5, #0x2
    b.eq h264_read_chroma_mode.b0
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x9, x4
    sub x9, x9, x8
    // cmp byte [r10 + MBI_CHROMA_MODE], 0
    ldrb w14, [x9, #280]
    cbz w14, h264_read_chroma_mode.b0
    add w1, w1, #1
h264_read_chroma_mode.b0:
    add w1, w1, #64
    mov x0, x19
    call cabac_dec_bin
    cbz w8, h264_read_chroma_mode.r0
    mov x0, x19
    mov w1, #67
    call cabac_dec_bin
    cbz w8, h264_read_chroma_mode.r1
    mov x0, x19
    mov w1, #67
    call cabac_dec_bin
    add w8, w8, #2
    ldr x19, [x28], #8
    return
h264_read_chroma_mode.r0:
    mov w8, #0
    ldr x19, [x28], #8
    return
h264_read_chroma_mode.r1:
    mov w8, #1
    ldr x19, [x28], #8
    return

// Internal: h264_read_cbp(rdi=ctx, esi=is_intra) -> eax ((cbp_c << 4) | cbp_l, or -1)
h264_read_cbp:
    // cmp dword [rdi + H_ENTROPY_MODE], 0
    ldr w14, [x0, #3360]
    cbnz w14, h264_read_cbp.cabac
    str x1, [x28, #-8]!
    call bs_read_ue
    ldr x1, [x28], #8
    cmp w8, #47
    b.hi h264_read_cbp.err
    adrp x4, h264_cbp_inter
    add x4, x4, :lo12:h264_cbp_inter
    cbz w1, h264_read_cbp.lk
    adrp x4, h264_cbp_intra
    add x4, x4, :lo12:h264_cbp_intra
h264_read_cbp.lk:
    ldrb w8, [x4, x8]
    return
h264_read_cbp.err:
    mov w8, #-1
    return

h264_read_cbp.cabac:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    ldr x21, [x19, #312]    // mov r12, [rbx + H_CUR_MB_PTR]
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x22, x21
    sub x22, x22, x8    // top MB ptr
    mov w23, #0    // cbp_luma = 0

// 4 luma 8x8 bits q = 0..3
    mov w3, #0
h264_read_cbp.cl_loop:
    cmp w3, #4
    b.hs h264_read_cbp.cbp_chroma
    mov w1, #0    // ctxInc = 0
// Left 8x8 neighbor
    tst w3, #0x1
    b.ne h264_read_cbp.la_in
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 1
    tst w14, #0x1
    b.eq h264_read_cbp.chk_lb
    sub x16, x21, #508    // movzx edx, byte [r12 - MBI_SIZE + MBI_CBP_L]
    ldrb w2, [x16]
    add w8, w3, #1    // right col of left MB: q=0->1, q=2->3
    lsr w15, w2, w8
    and w15, w15, #1
    negs wzr, w15
    b.lo h264_read_cbp.chk_lb
    orr w1, w1, #0x1
    b h264_read_cbp.chk_lb
h264_read_cbp.la_in:
    sub w8, w3, #1
    lsr w15, w23, w8
    and w15, w15, #1
    negs wzr, w15
    b.lo h264_read_cbp.chk_lb
    orr w1, w1, #0x1
h264_read_cbp.chk_lb:
// Top 8x8 neighbor
    tst w3, #0x2
    b.ne h264_read_cbp.lb_in
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 2
    tst w14, #0x2
    b.eq h264_read_cbp.dec_lbit
    ldrb w2, [x22, #4]    // movzx edx, byte [r13 + MBI_CBP_L]
    add w8, w3, #2    // bottom row of top MB: q=0->2, q=1->3
    lsr w15, w2, w8
    and w15, w15, #1
    negs wzr, w15
    b.lo h264_read_cbp.dec_lbit
    orr w1, w1, #0x2
    b h264_read_cbp.dec_lbit
h264_read_cbp.lb_in:
    sub w8, w3, #2
    lsr w15, w23, w8
    and w15, w15, #1
    negs wzr, w15
    b.lo h264_read_cbp.dec_lbit
    orr w1, w1, #0x2
h264_read_cbp.dec_lbit:
    str x3, [x28, #-8]!
    add w1, w1, #73
    mov x0, x19
    call cabac_dec_bin
    ldr x3, [x28], #8
    cbz w8, h264_read_cbp.cl_next
    lsr w15, w23, w3
    and w15, w15, #1
    mov w12, #1
    lsl w12, w12, w3
    orr w23, w23, w12
h264_read_cbp.cl_next:
    add w3, w3, #1
    b h264_read_cbp.cl_loop

h264_read_cbp.cbp_chroma:
// Chroma bin 0 (ctx 77..80): condX = (X avail && X.cbp_c != 0)
    mov w1, #0
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 1
    tst w14, #0x1
    b.eq h264_read_cbp.cc0_t
    // cmp byte [r12 - MBI_SIZE + MBI_CBP_C], 0
    sub x16, x21, #507
    ldrb w14, [x16]
    cbz w14, h264_read_cbp.cc0_t
    orr w1, w1, #0x1
h264_read_cbp.cc0_t:
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 2
    tst w14, #0x2
    b.eq h264_read_cbp.cc0_go
    // cmp byte [r13 + MBI_CBP_C], 0
    ldrb w14, [x22, #5]
    cbz w14, h264_read_cbp.cc0_go
    orr w1, w1, #0x2
h264_read_cbp.cc0_go:
    add w1, w1, #77
    mov x0, x19
    call cabac_dec_bin
    cbz w8, h264_read_cbp.ret_cbp    // cbp_c == 0

// Chroma bin 1 (ctx 81..84): condX = (X avail && X.cbp_c == 2)
    mov w1, #0
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 1
    tst w14, #0x1
    b.eq h264_read_cbp.cc1_t
    sub x16, x21, #507    // cmp byte [r12 - MBI_SIZE + MBI_CBP_C], 2
    ldrb w14, [x16]
    cmp w14, #2
    b.ne h264_read_cbp.cc1_t
    orr w1, w1, #0x1
h264_read_cbp.cc1_t:
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 2
    tst w14, #0x2
    b.eq h264_read_cbp.cc1_go
    ldrb w14, [x22, #5]    // cmp byte [r13 + MBI_CBP_C], 2
    cmp w14, #2
    b.ne h264_read_cbp.cc1_go
    orr w1, w1, #0x2
h264_read_cbp.cc1_go:
    add w1, w1, #81
    mov x0, x19
    call cabac_dec_bin
    add w8, w8, #1    // 1 or 2
    lsl w8, w8, #4
    orr w23, w23, w8
h264_read_cbp.ret_cbp:
    mov w8, w23
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: h264_fill_part_ref(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=ref)
// Writes ref into MBI_REF (or MBI_REF1) without setting H_MB_DECMASK (for CABAC ref_idx ctx).
h264_fill_part_ref:
    ldr x9, [x0, #312]    // mov r10, [rdi + H_CUR_MB_PTR]
    add x9, x9, #112    // add r10, MBI_REF
    // cmp dword [rdi + H_CUR_MV_LIST], 0
    ldr w14, [x0, #3412]
    cbz w14, h264_fill_part_ref.go
    add x9, x9, #80    // add r10, MBI_REF1 - MBI_REF
h264_fill_part_ref.go:
    mov w10, #0
h264_fill_part_ref.fy:
    cmp w10, w4
    b.hs h264_fill_part_ref.done
    str x3, [x28, #-8]!
    mov w8, #0
h264_fill_part_ref.fx:
    cmp w8, w3
    b.hs h264_fill_part_ref.fyn
    str x8, [x28, #-8]!
    add w8, w2, w10
    lsl w8, w8, #2
    add w8, w8, w1
    ldr w15, [x28]
    add w8, w8, w15
    strb w5, [x9, x8]
    ldr x8, [x28], #8
    add w8, w8, #1
    b h264_fill_part_ref.fx
h264_fill_part_ref.fyn:
    ldr x3, [x28], #8
    add w10, w10, #1
    b h264_fill_part_ref.fy
h264_fill_part_ref.done:
    return

// Internal: h264_read_ref_idx(rdi=ctx, esi=bx, edx=by, ecx=max_ref) -> eax (0..max_ref)
h264_read_ref_idx:
    // cmp dword [rdi + H_ENTROPY_MODE], 0
    ldr w14, [x0, #3360]
    cbnz w14, h264_read_ref_idx.cabac
    mov w1, w3
    b bs_read_te
h264_read_ref_idx.cabac:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w3    // max_ref
    ldr x4, [x19, #312]    // mov r8, [rbx + H_CUR_MB_PTR]
    ldr w5, [x19, #1188]    // mov r9d, [rbx + H_MB_AVAIL]
    mov w9, #112    // mov r10d, MBI_REF
    // cmp dword [rbx + H_CUR_MV_LIST], 0
    ldr w14, [x19, #3412]
    cbz w14, h264_read_ref_idx.r_l0
    mov w9, #192    // mov r10d, MBI_REF1
h264_read_ref_idx.r_l0:
    mov w22, #0    // ctxInc = 0
// Left neighbor A: (bx-1, by)
    cbnz w1, h264_read_ref_idx.ra_in
    tst w5, #0x1
    b.eq h264_read_ref_idx.chk_rb
    sub x10, x4, #512    // lea r11, [r8 - MBI_SIZE]
    mov w8, w2
    lsl w8, w8, #2
    add w8, w8, #3
// Check not B_Direct/B_Skip in B-slice!
    // cmp byte [r11 + MBI_IS_DIRECT], 0
    ldrb w14, [x10, #282]
    cbnz w14, h264_read_ref_idx.chk_rb
    mov w3, w2
    and w3, w3, #0x2
    orr w3, w3, #0x1    // 8x8 quadrant (1 or 3)
    add x16, x10, #283    // bt dword [r11 + MBI_DIRECT_8X8], ecx
    asr w11, w3, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w3
    and w15, w15, #1
    negs wzr, w15
    b.lo h264_read_ref_idx.chk_rb
    add x10, x10, x9
    ldrb w14, [x10, x8]
    lsl w12, w14, #24
    cmp w12, #0
    b.le h264_read_ref_idx.chk_rb
    orr w22, w22, #0x1
    b h264_read_ref_idx.chk_rb
h264_read_ref_idx.ra_in:
    mov w8, w2
    lsl w8, w8, #2
    add w8, w8, w1
    sub w8, w8, #1
    mov w3, w2
    and w3, w3, #0x2
    mov w10, w1
    sub w10, w10, #1
    lsr w10, w10, #1
    orr w3, w3, w10
    add x16, x4, #283    // bt dword [r8 + MBI_DIRECT_8X8], ecx
    asr w11, w3, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w3
    and w15, w15, #1
    negs wzr, w15
    b.lo h264_read_ref_idx.chk_rb
    add x10, x4, x9
    ldrb w14, [x10, x8]
    lsl w12, w14, #24
    cmp w12, #0
    b.le h264_read_ref_idx.chk_rb
    orr w22, w22, #0x1
h264_read_ref_idx.chk_rb:
// Top neighbor B: (bx, by-1)
    cbnz w2, h264_read_ref_idx.rb_in
    tst w5, #0x2
    b.eq h264_read_ref_idx.dec_u
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x10, x4
    sub x10, x10, x8
    // cmp byte [r11 + MBI_IS_DIRECT], 0
    ldrb w14, [x10, #282]
    cbnz w14, h264_read_ref_idx.dec_u
    mov w3, w1
    lsr w3, w3, #1
    orr w3, w3, #0x2    // 8x8 quadrant (2 or 3)
    add x16, x10, #283    // bt dword [r11 + MBI_DIRECT_8X8], ecx
    asr w11, w3, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w3
    and w15, w15, #1
    negs wzr, w15
    b.lo h264_read_ref_idx.dec_u
    add x10, x10, x9
    add x16, x10, x1
    ldrb w14, [x16, #12]
    lsl w12, w14, #24
    cmp w12, #0
    b.le h264_read_ref_idx.dec_u
    orr w22, w22, #0x2
    b h264_read_ref_idx.dec_u
h264_read_ref_idx.rb_in:
    sub w8, w2, #1
    lsl w8, w8, #2
    add w8, w8, w1
    sub w3, w2, #1
    and w3, w3, #0x2
    mov w10, w1
    lsr w10, w10, #1
    orr w3, w3, w10
    add x16, x4, #283    // bt dword [r8 + MBI_DIRECT_8X8], ecx
    asr w11, w3, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w3
    and w15, w15, #1
    negs wzr, w15
    b.lo h264_read_ref_idx.dec_u
    add x10, x4, x9
    ldrb w14, [x10, x8]
    lsl w12, w14, #24
    cmp w12, #0
    b.le h264_read_ref_idx.dec_u
    orr w22, w22, #0x2

h264_read_ref_idx.dec_u:
    mov w2, #0    // ref = 0
    mov x0, x19
    add w1, w22, #54
    str x2, [x28, #-8]!
    call cabac_dec_bin
    ldr x2, [x28], #8
    cbz w8, h264_read_ref_idx.done
    add w2, w2, #1
    mov x0, x19
    mov w1, #58
    str x2, [x28, #-8]!
    call cabac_dec_bin
    ldr x2, [x28], #8
    cbz w8, h264_read_ref_idx.done
    add w2, w2, #1
h264_read_ref_idx.u_loop:
    cmp w2, #15
    b.hs h264_read_ref_idx.done
    mov x0, x19
    mov w1, #59
    str x2, [x28, #-8]!
    call cabac_dec_bin
    ldr x2, [x28], #8
    cbz w8, h264_read_ref_idx.done
    add w2, w2, #1
    b h264_read_ref_idx.u_loop
h264_read_ref_idx.done:
    cmp w2, w21
    b.ls h264_read_ref_idx.ok
    mov w2, w21
h264_read_ref_idx.ok:
    mov w8, w2
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: cabac_dec_mvd_comp(rdi=ctx, esi=ctx_base [40 or 47], edx=amvd)
// -> eax = signed mvd, edx = clamped |mvd| (0..64)
cabac_dec_mvd_comp:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov w21, w1    // ctx_base
    mov w3, #0
    cmp w2, #3
    b.lt cabac_dec_mvd_comp.c0
    add w3, w3, #1
    cmp w2, #32
    b.le cabac_dec_mvd_comp.c0
    add w3, w3, #1
cabac_dec_mvd_comp.c0:
    mov x0, x19
    add w1, w21, w3
    call cabac_dec_bin
    cbz w8, cabac_dec_mvd_comp.ret0

    mov w22, #1    // mvd = 1
    add w23, w21, #3    // ctx = base + 3
cabac_dec_mvd_comp.pref:
    cmp w22, #9
    b.hs cabac_dec_mvd_comp.eg3
    mov x0, x19
    mov w1, w23
    call cabac_dec_bin
    cbz w8, cabac_dec_mvd_comp.sign
    cmp w22, #4
    b.hs cabac_dec_mvd_comp.p_noinc
    add w23, w23, #1
cabac_dec_mvd_comp.p_noinc:
    add w22, w22, #1
    b cabac_dec_mvd_comp.pref

cabac_dec_mvd_comp.eg3:
// UEG3 bypass suffix
    mov w23, #3    // k = 3
cabac_dec_mvd_comp.eg_ones:
    cmp w23, #20
    b.hs cabac_dec_mvd_comp.eg_rem
    mov x0, x19
    call cabac_dec_bypass
    cbz w8, cabac_dec_mvd_comp.eg_rem
    mov w8, #1
    mov w3, w23
    lsl w8, w8, w3
    add w22, w22, w8
    add w23, w23, #1
    b cabac_dec_mvd_comp.eg_ones
cabac_dec_mvd_comp.eg_rem:
    cbz w23, cabac_dec_mvd_comp.sign
    sub w23, w23, #1
    mov x0, x19
    call cabac_dec_bypass
    mov w3, w23
    lsl w8, w8, w3
    add w22, w22, w8
    b cabac_dec_mvd_comp.eg_rem

cabac_dec_mvd_comp.sign:
    mov w23, w22    // abs_mvd
    cmp w23, #64
    b.ls cabac_dec_mvd_comp.s_go
    mov w23, #64
cabac_dec_mvd_comp.s_go:
    mov x0, x19
    call cabac_dec_bypass
    cbz w8, cabac_dec_mvd_comp.pos
    neg w22, w22
cabac_dec_mvd_comp.pos:
    mov w8, w22
    mov w2, w23
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
cabac_dec_mvd_comp.ret0:
    mov w8, #0
    mov w2, #0
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: h264_read_mvd_part(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=packed_mvp)
// -> eax = packed mv (lo16=mvx, hi16=mvy); stores abs mvd in MBI_MVD0/1 for CABAC!
h264_read_mvd_part:
    // cmp dword [rdi + H_ENTROPY_MODE], 0
    ldr w14, [x0, #3360]
    cbnz w14, h264_read_mvd_part.cabac
    mov w1, w5
    b h264_read_add_mvd

h264_read_mvd_part.cabac:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24
// [rsp+0]=bx, [rsp+4]=by, [rsp+8]=bw, [rsp+12]=bh, [rsp+16]=mvp, [rsp+20]=mvd_off
    mov x19, x0
    str w1, [x28]
    str w2, [x28, #4]
    str w3, [x28, #8]
    str w4, [x28, #12]
    str w5, [x28, #16]

    mov w9, #208    // mov r10d, MBI_MVD0
    // cmp dword [rbx + H_CUR_MV_LIST], 0
    ldr w14, [x19, #3412]
    cbz w14, h264_read_mvd_part.mo_ok
    mov w9, #240    // mov r10d, MBI_MVD1
h264_read_mvd_part.mo_ok:
    str w9, [x28, #20]
    ldr x21, [x19, #312]    // mov r12, [rbx + H_CUR_MB_PTR]
    ldr w22, [x19, #1188]    // mov r13d, [rbx + H_MB_AVAIL]

// Fetch neighbor A (bx-1, by) and neighbor B (bx, by-1) packed abs_mvd words
    mov w23, #0    // mvdA (lo8=ax, hi8=ay)
    cbnz w1, h264_read_mvd_part.ma_in
    tst w22, #0x1
    b.eq h264_read_mvd_part.chk_mb
    mov w8, w2
    lsl w8, w8, #2
    add w8, w8, #3
    sub x10, x21, #512    // lea r11, [r12 - MBI_SIZE]
    add x10, x10, x9
    ldrh w23, [x10, x8, lsl #1]
    b h264_read_mvd_part.chk_mb
h264_read_mvd_part.ma_in:
    mov w8, w2
    lsl w8, w8, #2
    add w8, w8, w1
    sub w8, w8, #1
    add x10, x21, x9
    ldrh w23, [x10, x8, lsl #1]

h264_read_mvd_part.chk_mb:
    mov w24, #0    // mvdB
    cbnz w2, h264_read_mvd_part.mb_in
    tst w22, #0x2
    b.eq h264_read_mvd_part.dec_xy
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x10, x21
    sub x10, x10, x8
    add x10, x10, x9
    add x16, x10, x1, lsl #1
    ldrh w24, [x16, #24]
    b h264_read_mvd_part.dec_xy
h264_read_mvd_part.mb_in:
    sub w8, w2, #1
    lsl w8, w8, #2
    add w8, w8, w1
    add x10, x21, x9
    ldrh w24, [x10, x8, lsl #1]

h264_read_mvd_part.dec_xy:
// Decode mvdx (ctx_base = 40)
    mov w2, w23
    and w2, w2, #0xff
    mov w8, w24
    and w8, w8, #0xff
    add w2, w2, w8    // amvd_x
    mov x0, x19
    mov w1, #40
    call cabac_dec_mvd_comp    // eax=mvdx, edx=abs_x
    mov w22, w8    // mvdx
    str x2, [x28, #-8]!    // save abs_x

// Decode mvdy (ctx_base = 47)
    lsr w23, w23, #8
    lsr w24, w24, #8
    add w2, w23, w24    // amvd_y
    mov x0, x19
    mov w1, #47
    call cabac_dec_mvd_comp    // eax=mvdy, edx=abs_y
    ldr x3, [x28], #8    // abs_x
    lsl w2, w2, #8
    orr w3, w3, w2    // packed abs_mvd word (lo8=abs_x, hi8=abs_y)

// Store packed abs_mvd across [bx..bx+bw-1, by..by+bh-1]
    ldr w9, [x28, #20]
    add x9, x9, x21
    ldr w23, [x28, #4]    // by
    ldr w24, [x28, #12]    // bh
h264_read_mvd_part.sm_y:
    cmp w24, #0
    b.le h264_read_mvd_part.add_mvp
    ldr w4, [x28]    // bx
    ldr w5, [x28, #8]    // bw
h264_read_mvd_part.sm_x:
    cmp w5, #0
    b.le h264_read_mvd_part.sm_yn
    mov w2, w23
    lsl w2, w2, #2
    add w2, w2, w4
    strh w3, [x9, x2, lsl #1]
    add w4, w4, #1
    sub w5, w5, #1
    b h264_read_mvd_part.sm_x
h264_read_mvd_part.sm_yn:
    add w23, w23, #1
    sub w24, w24, #1
    b h264_read_mvd_part.sm_y

h264_read_mvd_part.add_mvp:
// Add (mvdx, mvdy) to packed_mvp [rsp+16]
    ldr w2, [x28, #16]
    sxth w3, w2    // mvpx
    add w22, w22, w3    // mvx
    asr w2, w2, #16    // mvpy
    add w8, w8, w2    // mvy
    lsl w8, w8, #16
    and w22, w22, #0xffff
    orr w8, w8, w22

    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// CABAC Residual Block Decoder (ITU-T H.264 Section 9.3.3.1.3)
// h264_cabac_block(rdi=ctx, esi=cat [0..4], edx=bx_or_plane_cx, ecx=by, r8=out_blk)
// -> eax = num_nonzero (0..16)
// ============================================================================
h264_cabac_block:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// [rsp+0]  = cat, [rsp+4] = bx_or_pcx, [rsp+8] = by, [rsp+12] = max_num
// [rsp+16] = out_blk (q)
// [rsp+24] = start_idx (d), [rsp+28] = max_gt1 (d)
// [rsp+32] = sig_off (d), [rsp+36] = last_off (d), [rsp+40] = abs_off (d)
// [rsp+44] = n_sig (d), [rsp+48] = eq1 (d), [rsp+52] = gt1 (d)

    mov x19, x0
    str w1, [x28]
    str w2, [x28, #4]
    str w3, [x28, #8]
    str x4, [x28, #16]

// Zero output 16-dword block
    mov x0, x4
    mov w1, #64
    call mem_zero

// Load category descriptor
    ldr w1, [x28]
    adrp x5, cabac_cat_desc
    add x5, x5, :lo12:cabac_cat_desc
    add x16, x5, x1, lsl #3
    ldrb w8, [x16]
    str w8, [x28, #12]    // max_num
    add x16, x5, x1, lsl #3
    ldrb w8, [x16, #1]
    str w8, [x28, #24]    // start_idx
    add x16, x5, x1, lsl #3    // cbf_off
    ldrb w21, [x16, #2]
    add x16, x5, x1, lsl #3
    ldrb w8, [x16, #3]
    str w8, [x28, #28]    // max_gt1
    add x16, x5, x1, lsl #3
    ldrh w8, [x16, #4]
    str w8, [x28, #32]    // sig_off
    add x16, x5, x1, lsl #3
    ldrh w8, [x16, #6]
    str w8, [x28, #36]    // last_off
    adrp x5, cabac_cat_abs_off
    add x5, x5, :lo12:cabac_cat_abs_off
    ldrh w8, [x5, x1, lsl #1]
    str w8, [x28, #40]    // abs_off

// 1. Derive coded_block_flag context (condA + 2*condB)
    ldr x22, [x19, #312]    // mov r13, [rbx + H_CUR_MB_PTR]
    ldr w8, [x19, #56]    // mov eax, [rbx + H_MB_W]
    lsl x8, x8, #9    // shl rax, MBI_SHIFT
    mov x23, x22
    sub x23, x23, x8    // top MB ptr
    ldrb w24, [x22, #6]    // movzx r15d, byte [r13 + MBI_IS_INTRA]  ; default when unavail (1=intra, 0=inter)
    mov w3, #0    // ctxInc = 0

    ldr w1, [x28]
    cbz w1, h264_cabac_block.cbf_cat0
    cmp w1, #3
    b.eq h264_cabac_block.cbf_cat3
    cmp w1, #4
    b.eq h264_cabac_block.cbf_cat4

// --- cat 1 (I16 AC) or cat 2 (Luma 4x4) ---
    ldr w2, [x28, #4]    // bx
    ldr w4, [x28, #8]    // by
// Left A
    cbnz w2, h264_cabac_block.cy_ain
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 1
    tst w14, #0x1
    b.eq h264_cabac_block.cy_a_def
    mov w8, w4
    lsl w8, w8, #2
    add w8, w8, #3
    sub x16, x22, #240    // bt dword [r13 - MBI_SIZE + MBI_CBF_Y], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    cmp w15, #1
    adc w3, w3, wzr
    b h264_cabac_block.cy_b
h264_cabac_block.cy_a_def:
    orr w3, w3, w24
    b h264_cabac_block.cy_b
h264_cabac_block.cy_ain:
    mov w8, w4
    lsl w8, w8, #2
    add w8, w8, w2
    sub w8, w8, #1
    add x16, x22, #272    // bt dword [r13 + MBI_CBF_Y], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    cmp w15, #1
    adc w3, w3, wzr
h264_cabac_block.cy_b:
// Top B
    cbnz w4, h264_cabac_block.cy_bin
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 2
    tst w14, #0x2
    b.eq h264_cabac_block.cy_b_def
    add w8, w2, #12
    add x16, x23, #272    // bt dword [r14 + MBI_CBF_Y], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_cabac_block.dec_cbf
    orr w3, w3, #0x2
    b h264_cabac_block.dec_cbf
h264_cabac_block.cy_b_def:
    cbz w24, h264_cabac_block.dec_cbf
    orr w3, w3, #0x2
    b h264_cabac_block.dec_cbf
h264_cabac_block.cy_bin:
    sub w8, w4, #1
    lsl w8, w8, #2
    add w8, w8, w2
    add x16, x22, #272    // bt dword [r13 + MBI_CBF_Y], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_cabac_block.dec_cbf
    orr w3, w3, #0x2
    b h264_cabac_block.dec_cbf

// --- cat 0 (I16 Luma DC: bit 16 of MBI_CBF_Y; neighbor must be I_16x16 or I_PCM!) ---
h264_cabac_block.cbf_cat0:
// Left A (unavail->1, I_PCM->1, I_16x16->bit16, I_4x4/Inter->0!)
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 1
    tst w14, #0x1
    b.eq h264_cabac_block.c0_a1
    sub x16, x22, #512    // movzx eax, byte [r13 - MBI_SIZE + MBI_TYPE]
    ldrb w8, [x16]
    cmp w8, #1    // I_16x16
    b.eq h264_cabac_block.c0_a_chk
    cmp w8, #2    // I_PCM
    b.eq h264_cabac_block.c0_a1
    b h264_cabac_block.c0_b    // I_4x4 or Inter -> 0!
h264_cabac_block.c0_a_chk:
    ldr w14, [x22, #-240]    // bt dword [r13 - MBI_SIZE + MBI_CBF_Y], 16
    ubfx w15, w14, #16, #1
    negs wzr, w15
    b.hs h264_cabac_block.c0_b
h264_cabac_block.c0_a1:
    orr w3, w3, #0x1
h264_cabac_block.c0_b:
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 2
    tst w14, #0x2
    b.eq h264_cabac_block.c0_b1
    ldrb w8, [x23]    // movzx eax, byte [r14 + MBI_TYPE]
    cmp w8, #1
    b.eq h264_cabac_block.c0_b_chk
    cmp w8, #2
    b.eq h264_cabac_block.c0_b1
    b h264_cabac_block.dec_cbf    // I_4x4 or Inter -> 0!
h264_cabac_block.c0_b_chk:
    ldr w14, [x23, #272]    // bt dword [r14 + MBI_CBF_Y], 16
    ubfx w15, w14, #16, #1
    negs wzr, w15
    b.hs h264_cabac_block.dec_cbf
h264_cabac_block.c0_b1:
    orr w3, w3, #0x2
    b h264_cabac_block.dec_cbf

// --- cat 3 (Chroma DC: bit 8=Cb, 9=Cr of MBI_CBF_UV) ---
h264_cabac_block.cbf_cat3:
    ldr w8, [x28, #4]    // plane (0 or 1)
    add w8, w8, #8
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 1
    tst w14, #0x1
    b.eq h264_cabac_block.c3_ad
    sub x16, x22, #236    // bt dword [r13 - MBI_SIZE + MBI_CBF_UV], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    cmp w15, #1
    adc w3, w3, wzr
    b h264_cabac_block.c3_b
h264_cabac_block.c3_ad:
    orr w3, w3, w24
h264_cabac_block.c3_b:
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 2
    tst w14, #0x2
    b.eq h264_cabac_block.c3_bd
    add x16, x23, #276    // bt dword [r14 + MBI_CBF_UV], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_cabac_block.dec_cbf
    orr w3, w3, #0x2
    b h264_cabac_block.dec_cbf
h264_cabac_block.c3_bd:
    cbz w24, h264_cabac_block.dec_cbf
    orr w3, w3, #0x2
    b h264_cabac_block.dec_cbf

// --- cat 4 (Chroma AC: edx = (plane<<2)|cx, ecx_arg = cy) ---
h264_cabac_block.cbf_cat4:
    ldr w2, [x28, #4]
    mov w5, w2
    and w5, w5, #0x4    // plane_off (0 or 4)
    and w2, w2, #0x1    // cx
    ldr w4, [x28, #8]    // cy
    cbnz w2, h264_cabac_block.c4_ain
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 1
    tst w14, #0x1
    b.eq h264_cabac_block.c4_ad
    lsl w8, w4, #1
    add w8, w8, #1
    add w8, w8, w5
    sub x16, x22, #236    // bt dword [r13 - MBI_SIZE + MBI_CBF_UV], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    cmp w15, #1
    adc w3, w3, wzr
    b h264_cabac_block.c4_b
h264_cabac_block.c4_ad:
    orr w3, w3, w24
    b h264_cabac_block.c4_b
h264_cabac_block.c4_ain:
    lsl w8, w4, #1
    add w8, w8, w5
    add x16, x22, #276    // bt dword [r13 + MBI_CBF_UV], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    cmp w15, #1
    adc w3, w3, wzr
h264_cabac_block.c4_b:
    cbnz w4, h264_cabac_block.c4_bin
    ldr w14, [x19, #1188]    // test dword [rbx + H_MB_AVAIL], 2
    tst w14, #0x2
    b.eq h264_cabac_block.c4_bd
    add w8, w2, #2
    add w8, w8, w5
    add x16, x23, #276    // bt dword [r14 + MBI_CBF_UV], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_cabac_block.dec_cbf
    orr w3, w3, #0x2
    b h264_cabac_block.dec_cbf
h264_cabac_block.c4_bd:
    cbz w24, h264_cabac_block.dec_cbf
    orr w3, w3, #0x2
    b h264_cabac_block.dec_cbf
h264_cabac_block.c4_bin:
    add w8, w2, w5
    add x16, x22, #276    // bt dword [r13 + MBI_CBF_UV], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_cabac_block.dec_cbf
    orr w3, w3, #0x2

h264_cabac_block.dec_cbf:
    add w1, w21, w3
    mov x0, x19
    call cabac_dec_bin
    cbz w8, h264_cabac_block.ret_zero

// Record CBF = 1 in MBI_CBF_Y / MBI_CBF_UV
    ldr w1, [x28]
    cbz w1, h264_cabac_block.set_c0
    cmp w1, #3
    b.eq h264_cabac_block.set_c3
    cmp w1, #4
    b.eq h264_cabac_block.set_c4
    ldr w8, [x28, #8]
    lsl w8, w8, #2
    ldr w15, [x28, #4]
    add w8, w8, w15
    add x16, x22, #272    // bts dword [r13 + MBI_CBF_Y], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    mov w12, #1
    lsl w12, w12, w8
    orr w14, w14, w12
    str w14, [x16]
    b h264_cabac_block.sig_map
h264_cabac_block.set_c0:
    ldr w14, [x22, #272]    // bts dword [r13 + MBI_CBF_Y], 16
    ubfx w15, w14, #16, #1
    orr w14, w14, #0x10000
    str w14, [x22, #272]
    b h264_cabac_block.sig_map
h264_cabac_block.set_c3:
    ldr w8, [x28, #4]
    add w8, w8, #8
    add x16, x22, #276    // bts dword [r13 + MBI_CBF_UV], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    mov w12, #1
    lsl w12, w12, w8
    orr w14, w14, w12
    str w14, [x16]
    b h264_cabac_block.sig_map
h264_cabac_block.set_c4:
    ldr w8, [x28, #4]
    mov w2, w8
    and w2, w2, #0x4
    and w8, w8, #0x1
    ldr w3, [x28, #8]
    lsl w3, w3, #1
    add w8, w8, w3
    add w8, w8, w2
    add x16, x22, #276    // bts dword [r13 + MBI_CBF_UV], eax
    asr w11, w8, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w8
    and w15, w15, #1
    mov w12, #1
    lsl w12, w12, w8
    orr w14, w14, w12
    str w14, [x16]

// 2. Decode Significance Map (significant_coeff_flag + last_significant_coeff_flag)
h264_cabac_block.sig_map:
    mov w21, #0    // i = 0
    mov w22, #0    // n_sig = 0
    ldr w23, [x28, #12]
    sub w23, w23, #1    // max_num - 1
h264_cabac_block.sm_loop:
    cmp w21, w23
    b.hs h264_cabac_block.sm_last_imp
    mov x0, x19
    ldr w1, [x28, #32]    // sig_off
    add w1, w1, w21
    call cabac_dec_bin
    cbz w8, h264_cabac_block.sm_next
    add x16, x19, x22    // mov [rbx + H_CABAC_SIG + r13], r12b
    add x16, x16, #4096
    strb w21, [x16, #384]
    add w22, w22, #1
    mov x0, x19
    ldr w1, [x28, #36]    // last_off
    add w1, w1, w21
    call cabac_dec_bin
    cbnz w8, h264_cabac_block.levels_init
h264_cabac_block.sm_next:
    add w21, w21, #1
    b h264_cabac_block.sm_loop
h264_cabac_block.sm_last_imp:
    add x16, x19, x22    // mov [rbx + H_CABAC_SIG + r13], r14b
    add x16, x16, #4096
    strb w23, [x16, #384]
    add w22, w22, #1

// 3. Decode coeff_abs_level_minus1 + sign in reverse order!
h264_cabac_block.levels_init:
    str w22, [x28, #44]    // n_sig
    str wzr, [x28, #48]    // eq1 = 0
    str wzr, [x28, #52]    // gt1 = 0
    mov w21, w22    // k = n_sig down to 1
h264_cabac_block.lv_loop:
    cmp w21, #0
    b.le h264_cabac_block.ret_nsig
    sub w21, w21, #1

// ctx1 = (gt1 != 0) ? 0 : min(4, 1 + eq1)
    mov w3, #0
    ldr w14, [x28, #52]
    cbnz w14, h264_cabac_block.lv_b0
    ldr w3, [x28, #48]
    add w3, w3, #1
    cmp w3, #4
    b.ls h264_cabac_block.lv_b0
    mov w3, #4
h264_cabac_block.lv_b0:
    mov x0, x19
    ldr w1, [x28, #40]    // abs_off
    add w1, w1, w3
    call cabac_dec_bin
    cbnz w8, h264_cabac_block.lv_gt1
// abs_level = 1
    ldr w14, [x28, #48]
    add w14, w14, #1
    str w14, [x28, #48]
    mov w22, #1
    b h264_cabac_block.lv_sign

h264_cabac_block.lv_gt1:
// ctx2 = 5 + min(max_gt1, gt1)
    ldr w3, [x28, #52]
    ldr w15, [x28, #28]
    cmp w3, w15
    b.ls h264_cabac_block.lv_c2
    ldr w3, [x28, #28]
h264_cabac_block.lv_c2:
    add w3, w3, #5
    ldr w15, [x28, #40]
    add w3, w3, w15
    mov w23, w3    // ctx2
    ldr w14, [x28, #52]
    add w14, w14, #1
    str w14, [x28, #52]
    mov w22, #2    // level = 2 (abs_m1 = 1)
h264_cabac_block.lv_tu:
    cmp w22, #15    // abs_m1 == 14?
    b.hs h264_cabac_block.lv_eg0
    mov x0, x19
    mov w1, w23
    call cabac_dec_bin
    cbz w8, h264_cabac_block.lv_sign
    add w22, w22, #1
    b h264_cabac_block.lv_tu

h264_cabac_block.lv_eg0:
// UEG0 bypass suffix
    mov w23, #0    // k = 0
h264_cabac_block.eg0_1:
    cmp w23, #20
    b.hs h264_cabac_block.eg0_r
    mov x0, x19
    call cabac_dec_bypass
    cbz w8, h264_cabac_block.eg0_r
    mov w8, #1
    mov w3, w23
    lsl w8, w8, w3
    add w22, w22, w8
    add w23, w23, #1
    b h264_cabac_block.eg0_1
h264_cabac_block.eg0_r:
    cbz w23, h264_cabac_block.lv_sign
    sub w23, w23, #1
    mov x0, x19
    call cabac_dec_bypass
    mov w3, w23
    lsl w8, w8, w3
    add w22, w22, w8
    b h264_cabac_block.eg0_r

h264_cabac_block.lv_sign:
    mov x0, x19
    call cabac_dec_bypass
    cbz w8, h264_cabac_block.lv_store
    neg w22, w22
h264_cabac_block.lv_store:
    add x16, x19, x21    // movzx eax, byte [rbx + H_CABAC_SIG + r12]
    add x16, x16, #4096
    ldrb w8, [x16, #384]
    ldr w14, [x28]    // Chroma DC 2x2: direct raster index
    cmp w14, #3
    b.eq h264_cabac_block.lv_put
    ldr w15, [x28, #24]    // + start_idx
    add w8, w8, w15
    adrp x4, h264_zigzag4
    add x4, x4, :lo12:h264_zigzag4
    ldrb w8, [x4, x8]
h264_cabac_block.lv_put:
    ldr x5, [x28, #16]
    str w22, [x5, x8, lsl #2]
    b h264_cabac_block.lv_loop

h264_cabac_block.ret_nsig:
    ldr w8, [x28, #44]
    b h264_cabac_block.out
h264_cabac_block.ret_zero:
    mov w8, #0
h264_cabac_block.out:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// RefPicList Modification (L0 & L1), Weighted Prediction & B-Slice Decoder
// ============================================================================

// Internal: h264_parse_rplm(rdi=ctx, esi=list_idx [0 or 1]) -> rax (0 ok, -1 err)
h264_parse_rplm:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov w21, w1    // 0=L0, 1=L1

    mov x0, x19
    mov w1, #1
    call bs_read_bits    // ref_pic_list_modification_flag
    cbz w8, h264_parse_rplm.ok

    mov w22, #0    // refIdx = 0
    ldr w23, [x19, #144]    // mov r14d, [rbx + H_FRAME_NUM]  ; picNumPred
    ldr w3, [x19, #40]    // mov ecx, [rbx + H_LOG2_MAX_FNUM]
    mov w24, #1
    lsl w24, w24, w3    // MaxFrameNum
    sub w24, w24, #1    // mask = MaxFrameNum - 1

h264_parse_rplm.loop:
    // cmp dword [rbx + H_BS_EOF], 0
    ldr w14, [x19, #20]
    cbnz w14, h264_parse_rplm.fail
    mov x0, x19
    call bs_read_ue    // idc
    cmp w8, #3
    b.eq h264_parse_rplm.ok
    cmp w8, #2
    b.eq h264_parse_rplm.lt
    cmp w8, #1
    b.hi h264_parse_rplm.ok
    str x8, [x28, #-8]!
    mov x0, x19
    call bs_read_ue    // abs_diff_pic_num_minus1
    add w8, w8, #1
    ldr x3, [x28], #8
    cbnz w3, h264_parse_rplm.add_pn
    sub w23, w23, w8
    b h264_parse_rplm.wrap_pn
h264_parse_rplm.add_pn:
    add w23, w23, w8
h264_parse_rplm.wrap_pn:
    and w23, w23, w24    // wrap mod MaxFrameNum

    cmp w22, #16    // cmp r13d, H264_MAX_REFS
    b.hs h264_parse_rplm.loop
    mov w3, #0
h264_parse_rplm.find:
    ldr w15, [x19, #264]    // cmp ecx, [rbx + H_DPB_COUNT]
    cmp w3, w15
    b.hs h264_parse_rplm.inc_idx
    lsl x8, x3, #5    // imul rax, rcx, DPB_SLOT_SIZE
    // cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    add x16, x19, x8
    ldr w14, [x16, #328]
    cbz w14, h264_parse_rplm.fn
    add x16, x19, x8    // cmp [rbx + H_DPB_SLOTS + rax + DPB_FRAME_NUM], r14d
    ldr w14, [x16, #332]
    cmp w14, w23
    b.eq h264_parse_rplm.found
h264_parse_rplm.fn:
    add w3, w3, #1
    b h264_parse_rplm.find
h264_parse_rplm.found:
    add x4, x19, #832    // lea r8, [rbx + H_REF_L0]
    ldr w2, [x19, #148]    // mov edx, [rbx + H_NUM_REF_L0]
    cbz w21, h264_parse_rplm.sh_ok
    add x4, x19, #3464    // lea r8, [rbx + H_REF_L1]
    ldr w2, [x19, #3384]    // mov edx, [rbx + H_NUM_REF_L1]
h264_parse_rplm.sh_ok:
    cmp w2, #15    // cmp edx, H264_MAX_REFS - 1
    b.lo h264_parse_rplm.sh_l
    mov w2, #15    // mov edx, H264_MAX_REFS - 1
h264_parse_rplm.sh_l:
    cmp w2, w22
    b.le h264_parse_rplm.put
    add x16, x4, x2, lsl #2
    ldr w8, [x16, #-4]
    str w8, [x4, x2, lsl #2]
    sub w2, w2, #1
    b h264_parse_rplm.sh_l
h264_parse_rplm.put:
    str w3, [x4, x22, lsl #2]
h264_parse_rplm.inc_idx:
    add w22, w22, #1
    b h264_parse_rplm.loop
h264_parse_rplm.lt:
    mov x0, x19
    call bs_read_ue
    b h264_parse_rplm.loop
h264_parse_rplm.ok:
// Ensure active ref list count reflects at least H_NUM_REF_L0/L1 after RPLM (for weighted dup refs!)
    cbnz w21, h264_parse_rplm.ok_l1
    ldr w8, [x19, #148]    // mov eax, [rbx + H_NUM_REF_L0]
    ldr w14, [x19, #268]    // cmp [rbx + H_REF_L0_CNT], eax
    cmp w14, w8
    b.hs h264_parse_rplm.ok_ret
    str w8, [x19, #268]    // mov [rbx + H_REF_L0_CNT], eax
    b h264_parse_rplm.ok_ret
h264_parse_rplm.ok_l1:
    ldr w8, [x19, #3384]    // mov eax, [rbx + H_NUM_REF_L1]
    ldr w14, [x19, #3388]    // cmp [rbx + H_REF_L1_CNT], eax
    cmp w14, w8
    b.hs h264_parse_rplm.ok_ret
    str w8, [x19, #3388]    // mov [rbx + H_REF_L1_CNT], eax
h264_parse_rplm.ok_ret:
    mov w8, #0
    b h264_parse_rplm.out
h264_parse_rplm.fail:
    mov x8, #-1
h264_parse_rplm.out:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_parse_pred_weight_table(rdi=ctx)
h264_parse_pred_weight_table:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0

    call bs_read_ue    // luma_log2_weight_denom
    cmp w8, #7
    b.ls h264_parse_pred_weight_table.ld_ok
    mov w8, #7
h264_parse_pred_weight_table.ld_ok:
    str w8, [x19, #3424]    // mov [rbx + H_LUMA_W_DENOM], eax
    mov x0, x19
    call bs_read_ue    // chroma_log2_weight_denom
    cmp w8, #7
    b.ls h264_parse_pred_weight_table.cd_ok
    mov w8, #7
h264_parse_pred_weight_table.cd_ok:
    str w8, [x19, #3428]    // mov [rbx + H_CHROMA_W_DENOM], eax

// Default weights = (1 << denom), offsets = 0
    ldr w3, [x19, #3424]    // mov ecx, [rbx + H_LUMA_W_DENOM]
    mov w21, #1
    lsl w21, w21, w3
    ldr w3, [x19, #3428]    // mov ecx, [rbx + H_CHROMA_W_DENOM]
    mov w22, #1
    lsl w22, w22, w3
    mov w3, #0
h264_parse_pred_weight_table.def_l:
    cmp w3, #16
    b.hs h264_parse_pred_weight_table.read_l0
    add x16, x19, x3, lsl #1    // mov [rbx + H_WL0_Y + rcx*2], r12w
    strh w21, [x16, #3592]
    add x16, x19, x3, lsl #1    // mov word [rbx + H_OL0_Y + rcx*2], 0
    strh wzr, [x16, #3624]
    add x16, x19, x3, lsl #1    // mov [rbx + H_WL0_U + rcx*2], r13w
    strh w22, [x16, #3656]
    add x16, x19, x3, lsl #1    // mov word [rbx + H_OL0_U + rcx*2], 0
    strh wzr, [x16, #3688]
    add x16, x19, x3, lsl #1    // mov [rbx + H_WL0_V + rcx*2], r13w
    strh w22, [x16, #3720]
    add x16, x19, x3, lsl #1    // mov word [rbx + H_OL0_V + rcx*2], 0
    strh wzr, [x16, #3752]
    add w3, w3, #1
    b h264_parse_pred_weight_table.def_l

h264_parse_pred_weight_table.read_l0:
    mov w21, #0
h264_parse_pred_weight_table.l0_loop:
    ldr w15, [x19, #148]    // cmp r12d, [rbx + H_NUM_REF_L0]
    cmp w21, w15
    b.hs h264_parse_pred_weight_table.chk_l1
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // luma_weight_l0_flag
    cbz w8, h264_parse_pred_weight_table.l0_c
    mov w14, #1    // mov dword [rbx + H_W_USE], 1
    str w14, [x19, #3432]
    mov x0, x19
    call bs_read_se
    add x16, x19, x21, lsl #1    // mov [rbx + H_WL0_Y + r12*2], ax
    strh w8, [x16, #3592]
    mov x0, x19
    call bs_read_se
    add x16, x19, x21, lsl #1    // mov [rbx + H_OL0_Y + r12*2], ax
    strh w8, [x16, #3624]
h264_parse_pred_weight_table.l0_c:
    mov x0, x19
    mov w1, #1
    call bs_read_bits    // chroma_weight_l0_flag
    cbz w8, h264_parse_pred_weight_table.l0_n
    mov w14, #1    // mov dword [rbx + H_W_USE], 1
    str w14, [x19, #3432]
    mov x0, x19
    call bs_read_se
    add x16, x19, x21, lsl #1    // mov [rbx + H_WL0_U + r12*2], ax
    strh w8, [x16, #3656]
    mov x0, x19
    call bs_read_se
    add x16, x19, x21, lsl #1    // mov [rbx + H_OL0_U + r12*2], ax
    strh w8, [x16, #3688]
    mov x0, x19
    call bs_read_se
    add x16, x19, x21, lsl #1    // mov [rbx + H_WL0_V + r12*2], ax
    strh w8, [x16, #3720]
    mov x0, x19
    call bs_read_se
    add x16, x19, x21, lsl #1    // mov [rbx + H_OL0_V + r12*2], ax
    strh w8, [x16, #3752]
h264_parse_pred_weight_table.l0_n:
    add w21, w21, #1
    b h264_parse_pred_weight_table.l0_loop

h264_parse_pred_weight_table.chk_l1:
    ldr w14, [x19, #140]    // cmp dword [rbx + H_SLICE_TYPE], 1
    cmp w14, #1
    b.ne h264_parse_pred_weight_table.done
    mov w21, #0
h264_parse_pred_weight_table.l1_loop:
    ldr w15, [x19, #3384]    // cmp r12d, [rbx + H_NUM_REF_L1]
    cmp w21, w15
    b.hs h264_parse_pred_weight_table.done
    mov x0, x19
    mov w1, #1
    call bs_read_bits
    cbz w8, h264_parse_pred_weight_table.l1_c
    mov x0, x19
    call bs_read_se
    mov x0, x19
    call bs_read_se
h264_parse_pred_weight_table.l1_c:
    mov x0, x19
    mov w1, #1
    call bs_read_bits
    cbz w8, h264_parse_pred_weight_table.l1_n
    mov x0, x19
    call bs_read_se
    mov x0, x19
    call bs_read_se
    mov x0, x19
    call bs_read_se
    mov x0, x19
    call bs_read_se
h264_parse_pred_weight_table.l1_n:
    add w21, w21, #1
    b h264_parse_pred_weight_table.l1_loop
h264_parse_pred_weight_table.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_weight_plane(rdi=ptr, esi=stride, edx=w, ecx=h, r8d=weight, r9d=offset, [rsp+8]=denom)
h264_weight_plane:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    ldr w9, [x20, #16]    // denom
// Skip if weight == (1<<denom) && offset == 0
    mov w8, #1
    str x3, [x28, #-8]!
    mov w3, w9
    lsl w8, w8, w3
    ldr x3, [x28], #8
    cmp w8, w4
    b.ne h264_weight_plane.go
    cbz w5, h264_weight_plane.done
h264_weight_plane.go:
    mov w10, #0    // round = denom ? (1 << (denom-1)) : 0
    cbz w9, h264_weight_plane.yloop
    mov w10, #1
    str x3, [x28, #-8]!
    sub w3, w9, #1
    lsl w10, w10, w3
    ldr x3, [x28], #8
h264_weight_plane.yloop:
    cmp w3, #0
    b.le h264_weight_plane.done
    mov w21, #0
h264_weight_plane.xloop:
    cmp w21, w2
    b.hs h264_weight_plane.yn
    ldrb w8, [x0, x21]
    mul w8, w4, w8
    add w8, w8, w10
    str x3, [x28, #-8]!
    mov w3, w9
    asr w8, w8, w3
    ldr x3, [x28], #8
    add w8, w8, w5
    cmp w8, #0
    b.pl h264_weight_plane.hi
    mov w8, #0
h264_weight_plane.hi:
    cmp w8, #255
    b.le h264_weight_plane.st
    mov w8, #255
h264_weight_plane.st:
    strb w8, [x0, x21]
    add w21, w21, #1
    b h264_weight_plane.xloop
h264_weight_plane.yn:
    sxtw x8, w1
    add x0, x0, x8
    sub w3, w3, #1
    b h264_weight_plane.yloop
h264_weight_plane.done:
    ldp x21, x19, [x28], #16
    ldr x20, [x28], #8
    return

// Internal: h264_apply_p_weight(rdi=ctx, esi=dx, edx=dy, ecx=pw, r8d=ph, r9d=ref_idx)
h264_apply_p_weight:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    and w5, w5, #0xf
    mov w21, w1    // dx
    mov w22, w2    // dy
    mov w23, w3    // pw
    mov w24, w4    // ph
    str x5, [x28, #-8]!    // save ref_idx

// Luma
    ldr w8, [x19, #88]    // mov eax, [rbx + H_Y_STRIDE]
    mul x8, x22, x8
    add x8, x8, x21
    ldr x15, [x19, #224]    // add rax, [rbx + H_CUR_Y]
    add x8, x8, x15
    ldr w0, [x19, #3424]    // mov edi, [rbx + H_LUMA_W_DENOM]
    str x0, [x28, #-8]!
    mov x0, x8
    ldr w1, [x19, #88]    // mov esi, [rbx + H_Y_STRIDE]
    mov w2, w23
    mov w3, w24
    add x16, x19, x5, lsl #1    // movsx r8d, word [rbx + H_WL0_Y + r9*2]
    ldrsh w4, [x16, #3592]
    add x16, x19, x5, lsl #1    // movsx r9d, word [rbx + H_OL0_Y + r9*2]
    ldrsh w5, [x16, #3624]
    call h264_weight_plane
    add x28, x28, #8

// Chroma Cb & Cr
    ldr x5, [x28], #8
    lsr w21, w21, #1
    lsr w22, w22, #1
    lsr w23, w23, #1
    lsr w24, w24, #1
    ldr w8, [x19, #92]    // mov eax, [rbx + H_UV_STRIDE]
    mul x8, x22, x8
    add x8, x8, x21
    stp x5, x8, [x28, #-16]!
    ldr w0, [x19, #3428]    // mov edi, [rbx + H_CHROMA_W_DENOM]
    str x0, [x28, #-8]!
    ldr x0, [x19, #232]    // mov rdi, [rbx + H_CUR_U]
    add x0, x0, x8
    ldr w1, [x19, #92]    // mov esi, [rbx + H_UV_STRIDE]
    mov w2, w23
    mov w3, w24
    add x16, x19, x5, lsl #1    // movsx r8d, word [rbx + H_WL0_U + r9*2]
    ldrsh w4, [x16, #3656]
    add x16, x19, x5, lsl #1    // movsx r9d, word [rbx + H_OL0_U + r9*2]
    ldrsh w5, [x16, #3688]
    call h264_weight_plane
    add x28, x28, #8
    ldp x5, x8, [x28], #16
    ldr w0, [x19, #3428]    // mov edi, [rbx + H_CHROMA_W_DENOM]
    str x0, [x28, #-8]!
    ldr x0, [x19, #240]    // mov rdi, [rbx + H_CUR_V]
    add x0, x0, x8
    ldr w1, [x19, #92]    // mov esi, [rbx + H_UV_STRIDE]
    mov w2, w23
    mov w3, w24
    add x16, x19, x5, lsl #1    // movsx r8d, word [rbx + H_WL0_V + r9*2]
    ldrsh w4, [x16, #3720]
    add x16, x19, x5, lsl #1    // movsx r9d, word [rbx + H_OL0_V + r9*2]
    ldrsh w5, [x16, #3752]
    call h264_weight_plane
    add x28, x28, #8

    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_sort_poc_range(rdi=ctx, esi=start, edx=end, ecx=asc [0=desc, 1=asc])
h264_sort_poc_range:
    str x21, [x28, #-8]!
    add w21, w1, #1
h264_sort_poc_range.so:
    cmp w21, w2
    b.hs h264_sort_poc_range.done
    mov w4, w21
h264_sort_poc_range.si:
    cmp w4, w1
    b.le h264_sort_poc_range.sn
    add x16, x0, x4, lsl #2    // mov r9d, [rdi + H_REF_L0 + r8*4 - 4]
    ldr w5, [x16, #828]
    add x16, x0, x4, lsl #2    // mov r10d, [rdi + H_REF_L0 + r8*4]
    ldr w9, [x16, #832]
    lsl x8, x5, #5    // imul rax, r9, DPB_SLOT_SIZE
    lsl x10, x9, #5    // imul r11, r10, DPB_SLOT_SIZE
    add x16, x0, x8    // mov eax, [rdi + H_DPB_SLOTS + rax + DPB_POC]
    ldr w8, [x16, #344]
    cbz w3, h264_sort_poc_range.desc
    add x16, x0, x10    // cmp eax, [rdi + H_DPB_SLOTS + r11 + DPB_POC]
    ldr w15, [x16, #344]
    cmp w8, w15
    b.le h264_sort_poc_range.sn
    b h264_sort_poc_range.swp
h264_sort_poc_range.desc:
    add x16, x0, x10    // cmp eax, [rdi + H_DPB_SLOTS + r11 + DPB_POC]
    ldr w15, [x16, #344]
    cmp w8, w15
    b.ge h264_sort_poc_range.sn
h264_sort_poc_range.swp:
    add x16, x0, x4, lsl #2    // mov [rdi + H_REF_L0 + r8*4 - 4], r10d
    str w9, [x16, #828]
    add x16, x0, x4, lsl #2    // mov [rdi + H_REF_L0 + r8*4], r9d
    str w5, [x16, #832]
    sub w4, w4, #1
    b h264_sort_poc_range.si
h264_sort_poc_range.sn:
    add w21, w21, #1
    b h264_sort_poc_range.so
h264_sort_poc_range.done:
    ldr x21, [x28], #8
    return

// Internal: h264_build_ref_lists_b(rdi=ctx)
// ITU-T Section 8.2.4.2.3: POC-sorted RefPicList0 & RefPicList1 for B-slices.
h264_build_ref_lists_b:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    ldr w23, [x19, #3396]    // mov r14d, [rbx + H_CUR_POC]

    mov w21, #0
    mov w3, #0
h264_build_ref_lists_b.l0_p:
    ldr w15, [x19, #264]    // cmp ecx, [rbx + H_DPB_COUNT]
    cmp w3, w15
    b.hs h264_build_ref_lists_b.l0_sp
    lsl x8, x3, #5    // imul rax, rcx, DPB_SLOT_SIZE
    // cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    add x16, x19, x8
    ldr w14, [x16, #328]
    cbz w14, h264_build_ref_lists_b.l0_pn
    add x16, x19, x8    // cmp [rbx + H_DPB_SLOTS + rax + DPB_POC], r14d
    ldr w14, [x16, #344]
    cmp w14, w23
    b.ge h264_build_ref_lists_b.l0_pn
    add x16, x19, x21, lsl #2    // mov [rbx + H_REF_L0 + r12*4], ecx
    str w3, [x16, #832]
    add w21, w21, #1
h264_build_ref_lists_b.l0_pn:
    add w3, w3, #1
    b h264_build_ref_lists_b.l0_p
h264_build_ref_lists_b.l0_sp:
    mov x0, x19
    mov w1, #0
    mov w2, w21
    mov w3, #0    // descending
    call h264_sort_poc_range

    mov w22, w21
    mov w3, #0
h264_build_ref_lists_b.l0_fc:
    ldr w15, [x19, #264]    // cmp ecx, [rbx + H_DPB_COUNT]
    cmp w3, w15
    b.hs h264_build_ref_lists_b.l0_sf
    lsl x8, x3, #5    // imul rax, rcx, DPB_SLOT_SIZE
    // cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    add x16, x19, x8
    ldr w14, [x16, #328]
    cbz w14, h264_build_ref_lists_b.l0_fn
    add x16, x19, x8    // cmp [rbx + H_DPB_SLOTS + rax + DPB_POC], r14d
    ldr w14, [x16, #344]
    cmp w14, w23
    b.lt h264_build_ref_lists_b.l0_fn
    add x16, x19, x21, lsl #2    // mov [rbx + H_REF_L0 + r12*4], ecx
    str w3, [x16, #832]
    add w21, w21, #1
h264_build_ref_lists_b.l0_fn:
    add w3, w3, #1
    b h264_build_ref_lists_b.l0_fc
h264_build_ref_lists_b.l0_sf:
    mov x0, x19
    mov w1, w22
    mov w2, w21
    mov w3, #1    // ascending
    call h264_sort_poc_range

h264_build_ref_lists_b.l0_done:
    str w21, [x19, #268]    // mov [rbx + H_REF_L0_CNT], r12d
// --- Build L1: future part L0[r13..r12-1] FIRST, then past part L0[0..r13-1]! ---
    mov w24, #0
    mov w3, w22
h264_build_ref_lists_b.l1_f:
    cmp w3, w21
    b.hs h264_build_ref_lists_b.l1_p_init
    add x16, x19, x3, lsl #2    // mov eax, [rbx + H_REF_L0 + rcx*4]
    ldr w8, [x16, #832]
    add x16, x19, x24, lsl #2    // mov [rbx + H_REF_L1 + r15*4], eax
    str w8, [x16, #3464]
    add w24, w24, #1
    add w3, w3, #1
    b h264_build_ref_lists_b.l1_f
h264_build_ref_lists_b.l1_p_init:
    mov w3, #0
h264_build_ref_lists_b.l1_p:
    cmp w3, w22
    b.hs h264_build_ref_lists_b.l1_done
    add x16, x19, x3, lsl #2    // mov eax, [rbx + H_REF_L0 + rcx*4]
    ldr w8, [x16, #832]
    add x16, x19, x24, lsl #2    // mov [rbx + H_REF_L1 + r15*4], eax
    str w8, [x16, #3464]
    add w24, w24, #1
    add w3, w3, #1
    b h264_build_ref_lists_b.l1_p
h264_build_ref_lists_b.l1_done:
    str w24, [x19, #3388]    // mov [rbx + H_REF_L1_CNT], r15d

// If cnt > 1 and L1 == L0 element-by-element, swap L1[0] and L1[1]
    cmp w24, #1
    b.le h264_build_ref_lists_b.chk_empty
    mov w3, #0
h264_build_ref_lists_b.cmp_l:
    cmp w3, w24
    b.hs h264_build_ref_lists_b.do_swap
    add x16, x19, x3, lsl #2    // mov eax, [rbx + H_REF_L0 + rcx*4]
    ldr w8, [x16, #832]
    add x16, x19, x3, lsl #2    // cmp eax, [rbx + H_REF_L1 + rcx*4]
    ldr w15, [x16, #3464]
    cmp w8, w15
    b.ne h264_build_ref_lists_b.chk_empty
    add w3, w3, #1
    b h264_build_ref_lists_b.cmp_l
h264_build_ref_lists_b.do_swap:
    ldr w8, [x19, #3464]    // mov eax, [rbx + H_REF_L1]
    ldr w2, [x19, #3468]    // mov edx, [rbx + H_REF_L1 + 4]
    str w2, [x19, #3464]    // mov [rbx + H_REF_L1], edx
    str w8, [x19, #3468]    // mov [rbx + H_REF_L1 + 4], eax

h264_build_ref_lists_b.chk_empty:
    cbnz w21, h264_build_ref_lists_b.done
    str wzr, [x19, #832]    // mov dword [rbx + H_REF_L0], 0
    mov w14, #1    // mov dword [rbx + H_REF_L0_CNT], 1
    str w14, [x19, #268]
    str wzr, [x19, #3464]    // mov dword [rbx + H_REF_L1], 0
    mov w14, #1    // mov dword [rbx + H_REF_L1_CNT], 1
    str w14, [x19, #3388]
h264_build_ref_lists_b.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: h264_bipred_blend(rdi=dst_p0, rsi=dst_stride, rdx=src_p1, ecx=src_stride,
//                             r8d=w, r9d=h, [rbp+16]=w0_w1 [lo16=w0, hi16=w1])
// Blends dst = clip((w0*p0 + w1*p1 + 32) >> 6), or (p0 + p1 + 1) >> 1 if w0==32 && w1==32.
h264_bipred_blend:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    ldr w9, [x20, #16]
    sxth w10, w9    // w0
    asr w9, w9, #16    // w1
    sxtw x1, w1
    sxtw x3, w3

    cmp w10, #32
    b.ne h264_bipred_blend.w_y
    cmp w9, #32
    b.ne h264_bipred_blend.w_y
// Fast equal-weight average: (p0 + p1 + 1) >> 1
h264_bipred_blend.eq_y:
    cmp w5, #0
    b.le h264_bipred_blend.done
    mov w21, #0
h264_bipred_blend.eq_x:
    cmp w21, w4
    b.hs h264_bipred_blend.eq_yn
    ldrb w8, [x0, x21]
    ldrb w19, [x2, x21]
    add w8, w8, w19
    add w8, w8, #1
    lsr w8, w8, #1
    strb w8, [x0, x21]
    add w21, w21, #1
    b h264_bipred_blend.eq_x
h264_bipred_blend.eq_yn:
    add x0, x0, x1
    add x2, x2, x3
    sub w5, w5, #1
    b h264_bipred_blend.eq_y

// Implicit weighted average: clip((w0*p0 + w1*p1 + 32) >> 6)
h264_bipred_blend.w_y:
    cmp w5, #0
    b.le h264_bipred_blend.done
    mov w21, #0
h264_bipred_blend.w_x:
    cmp w21, w4
    b.hs h264_bipred_blend.w_yn
    ldrb w8, [x0, x21]
    mul w8, w10, w8
    ldrb w19, [x2, x21]
    mul w19, w9, w19
    add w8, w8, w19
    add w8, w8, #32
    asr w8, w8, #6
    cmp w8, #0
    b.pl h264_bipred_blend.w_hi
    mov w8, #0
h264_bipred_blend.w_hi:
    cmp w8, #255
    b.le h264_bipred_blend.w_st
    mov w8, #255
h264_bipred_blend.w_st:
    strb w8, [x0, x21]
    add w21, w21, #1
    b h264_bipred_blend.w_x
h264_bipred_blend.w_yn:
    add x0, x0, x1
    add x2, x2, x3
    sub w5, w5, #1
    b h264_bipred_blend.w_y
h264_bipred_blend.done:
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: h264_mc_b_partition(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=pred_flags [1=L0,2=L1,3=Bi],
//                               [rbp+16]=refs [lo16=ref0, hi16=ref1], [rbp+24]=mv0, [rbp+32]=mv1)
h264_mc_b_partition:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
// [rsp+0]=bx, [rsp+4]=by, [rsp+8]=bw, [rsp+12]=bh, [rsp+16]=pred_flags, [rsp+20]=w0_w1
    mov x19, x0
    str w1, [x28]
    str w2, [x28, #4]
    str w3, [x28, #8]
    str w4, [x28, #12]
    str w5, [x28, #16]

    cmp w5, #1
    b.eq h264_mc_b_partition.only_l0
    cmp w5, #2
    b.eq h264_mc_b_partition.only_l1

// --- Bi-prediction (L0 into cur frame, L1 into H_B_MC_Y/U/V, then blend!) ---
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0
    ldr w8, [x20, #16]
    sxth w5, w8    // ref0
    ldr w8, [x20, #24]    // mv0
    str x8, [x28, #-8]!
    mov x0, x19
    call h264_mc_partition
    add x28, x28, #8

// Compute L1 ref base ptr
    ldr w8, [x20, #16]
    asr w8, w8, #16    // ref1
    cmp w8, #0
    b.pl h264_mc_b_partition.r1_lo
    mov w8, #0
h264_mc_b_partition.r1_lo:
    ldr w15, [x19, #3388]    // cmp eax, [rbx + H_REF_L1_CNT]
    cmp w8, w15
    b.lo h264_mc_b_partition.r1_ok
    mov w8, #0
h264_mc_b_partition.r1_ok:
    add x16, x19, x8, lsl #2    // mov r12d, [rbx + H_REF_L1 + rax*4]  ; dpb_slot1
    ldr w21, [x16, #3464]
    lsl x8, x21, #5    // imul rax, r12, DPB_SLOT_SIZE
    add x16, x19, x8    // mov r14, [rbx + H_DPB_SLOTS + rax + DPB_BASE]
    ldr x23, [x16, #320]
    cbz x23, h264_mc_b_partition.done

// Compute implicit bipred weights (w0, w1) if weighted_bipred_idc == 2
    mov w14, #0x200020
    str w14, [x28, #20]
    ldr w14, [x19, #3372]    // cmp dword [rbx + H_WEIGHTED_BIPRED], 2
    cmp w14, #2
    b.ne h264_mc_b_partition.do_l1_mc
    ldr w8, [x20, #16]
    sxth w8, w8
    ldr w15, [x19, #268]    // cmp eax, [rbx + H_REF_L0_CNT]
    cmp w8, w15
    b.lo h264_mc_b_partition.r0_w
    mov w8, #0
h264_mc_b_partition.r0_w:
    add x16, x19, x8, lsl #2    // mov eax, [rbx + H_REF_L0 + rax*4]
    ldr w8, [x16, #832]
    lsl x8, x8, #5    // imul rax, DPB_SLOT_SIZE
    add x16, x19, x8    // mov r10d, [rbx + H_DPB_SLOTS + rax + DPB_POC]  ; poc0
    ldr w9, [x16, #344]
    lsl x8, x21, #5    // imul rax, r12, DPB_SLOT_SIZE
    add x16, x19, x8    // mov r11d, [rbx + H_DPB_SLOTS + rax + DPB_POC]  ; poc1
    ldr w10, [x16, #344]
    mov w3, w10
    sub w3, w3, w9    // td = poc1 - poc0
    cmn w3, #128
    b.ge h264_mc_b_partition.td_lo
    mov w3, #-128
h264_mc_b_partition.td_lo:
    cmp w3, #127
    b.le h264_mc_b_partition.td_hi
    mov w3, #127
h264_mc_b_partition.td_hi:
    cbz w3, h264_mc_b_partition.do_l1_mc
    mov w8, w3
    asr w8, w8, #1
    cmp w8, #0
    b.pl h264_mc_b_partition.td_abs
    neg w8, w8
h264_mc_b_partition.td_abs:
    add w8, w8, #16384
    asr w2, w8, #31
    mov w15, w3    // tx = (16384 + abs(td>>1)) / td
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr w4, [x19, #3396]    // mov r8d, [rbx + H_CUR_POC]
    sub w4, w4, w9    // tb = cur_poc - poc0
    cmn w4, #128
    b.ge h264_mc_b_partition.tb_lo
    mov w4, #-128
h264_mc_b_partition.tb_lo:
    cmp w4, #127
    b.le h264_mc_b_partition.tb_hi
    mov w4, #127
h264_mc_b_partition.tb_hi:
    mul w8, w4, w8
    add w8, w8, #32
    asr w8, w8, #6    // distScaleFactor
    cmn w8, #1024
    b.ge h264_mc_b_partition.ds_lo
    mov w8, #-1024
h264_mc_b_partition.ds_lo:
    cmp w8, #1023
    b.le h264_mc_b_partition.ds_hi
    mov w8, #1023
h264_mc_b_partition.ds_hi:
    asr w8, w8, #2    // w1
    cmn w8, #64
    b.lt h264_mc_b_partition.do_l1_mc
    cmp w8, #128
    b.gt h264_mc_b_partition.do_l1_mc
    mov w2, #64
    sub w2, w2, w8    // w0 = 64 - w1
    lsl w8, w8, #16
    and w2, w2, #0xffff
    orr w8, w8, w2
    str w8, [x28, #20]

h264_mc_b_partition.do_l1_mc:
// Temporarily set H_Y_STRIDE=16, H_UV_STRIDE=8? NO! h264_mc_luma/chroma use H_Y_STRIDE for BOTH ref & dst!
// Even cleaner: save 16x16 cur_y (and 8x8 cur_u, cur_v) of this partition into H_B_MC_Y/U/V,
// then run standard h264_mc_partition for L1 straight into cur_y/u/v, then blend H_B_MC (L0) with cur (L1)!
    ldr w21, [x19, #180]    // mov r12d, [rbx + H_CUR_MB_X]
    lsl w21, w21, #4
    ldr w8, [x28]
    add w21, w21, w8, lsl #2    // dst_x
    ldr w22, [x19, #184]    // mov r13d, [rbx + H_CUR_MB_Y]
    lsl w22, w22, #4
    ldr w8, [x28, #4]
    add w22, w22, w8, lsl #2    // dst_y
    str w21, [x28, #24]
    str w22, [x28, #28]

// Copy L0 luma partition (pw x ph) from cur_y -> H_B_MC_Y (stride 16)
    ldr w8, [x19, #88]    // mov eax, [rbx + H_Y_STRIDE]
    mul x8, x22, x8
    add x8, x8, x21
    ldr x15, [x19, #224]    // add rax, [rbx + H_CUR_Y]
    add x8, x8, x15
    mov x23, x8    // cur_y_part
    add x24, x19, #4096    // lea r15, [rbx + H_B_MC_Y]
    ldr w3, [x28, #12]
    lsl w3, w3, #2    // ph
    ldr w4, [x28, #8]
    lsl w4, w4, #2    // pw
    ldrsw x5, [x19, #88]    // movsxd r9, dword [rbx + H_Y_STRIDE]
h264_mc_b_partition.cp_ly:
    cmp w3, #0
    b.le h264_mc_b_partition.cp_uv
    mov w2, #0
h264_mc_b_partition.cp_lx:
    cmp w2, w4
    b.hs h264_mc_b_partition.cp_lyn
    ldrb w14, [x23, x2]
    bfi x8, x14, #0, #8
    strb w8, [x24, x2]
    add w2, w2, #1
    b h264_mc_b_partition.cp_lx
h264_mc_b_partition.cp_lyn:
    add x23, x23, x5
    add x24, x24, #16
    sub w3, w3, #1
    b h264_mc_b_partition.cp_ly

h264_mc_b_partition.cp_uv:
// Copy L0 Cb & Cr partitions (pw/2 x ph/2) -> H_B_MC_U / H_B_MC_V (stride 8)
    mov w8, w22
    lsr w8, w8, #1
    ldr w14, [x19, #92]    // imul eax, [rbx + H_UV_STRIDE]
    mul w8, w14, w8
    mov w3, w21
    lsr w3, w3, #1
    add x8, x8, x3
    str x8, [x28, #32]    // uv_part_off
    ldr x23, [x19, #232]    // mov r14, [rbx + H_CUR_U]
    add x23, x23, x8
    ldr x9, [x19, #240]    // mov r10, [rbx + H_CUR_V]
    add x9, x9, x8
    add x24, x19, #4096    // lea r15, [rbx + H_B_MC_U]
    add x24, x24, #256
    add x10, x19, #4096    // lea r11, [rbx + H_B_MC_V]
    add x10, x10, #320
    ldr w3, [x28, #12]
    lsl w3, w3, #1    // ch = ph/2
    ldr w4, [x28, #8]
    lsl w4, w4, #1    // cw = pw/2
    ldrsw x5, [x19, #92]    // movsxd r9, dword [rbx + H_UV_STRIDE]
h264_mc_b_partition.cp_uy:
    cmp w3, #0
    b.le h264_mc_b_partition.run_l1
    mov w2, #0
h264_mc_b_partition.cp_ux:
    cmp w2, w4
    b.hs h264_mc_b_partition.cp_uyn
    ldrb w14, [x23, x2]
    bfi x8, x14, #0, #8
    strb w8, [x24, x2]
    ldrb w14, [x9, x2]
    bfi x8, x14, #0, #8
    strb w8, [x10, x2]
    add w2, w2, #1
    b h264_mc_b_partition.cp_ux
h264_mc_b_partition.cp_uyn:
    add x23, x23, x5
    add x9, x9, x5
    add x24, x24, #8
    add x10, x10, #8
    sub w3, w3, #1
    b h264_mc_b_partition.cp_uy

h264_mc_b_partition.run_l1:
// Run L1 MC directly into cur_y/u/v!
    mov w14, #1    // mov dword [rbx + H_CUR_MV_LIST], 1
    str w14, [x19, #3412]
    ldr w8, [x20, #16]
    asr w8, w8, #16
    mov w5, w8    // ref1
    ldr w8, [x20, #32]    // mv1
    str x8, [x28, #-8]!
    mov x0, x19
    ldr w1, [x28, #8]
    ldr w2, [x28, #12]
    ldr w3, [x28, #16]
    ldr w4, [x28, #20]
    call h264_mc_partition
    add x28, x28, #8
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0

// Swap w0 & w1 because dst currently holds L1 (p1) and H_B_MC holds L0 (p0)!
    ldr w8, [x28, #20]    // lo16=w0, hi16=w1
    ror w8, w8, #16    // lo16=w1 (for dst=p1), hi16=w0 (for src=p0)!
    str w8, [x28, #20]

// Blend Luma
    ldr w8, [x19, #88]    // mov eax, [rbx + H_Y_STRIDE]
    ldr w3, [x28, #28]
    mul x8, x3, x8
    ldr w3, [x28, #24]
    add x8, x8, x3
    ldr x15, [x19, #224]    // add rax, [rbx + H_CUR_Y]
    add x8, x8, x15
    ldr w0, [x28, #20]
    str x0, [x28, #-8]!
    mov x0, x8
    ldr w1, [x19, #88]    // mov esi, [rbx + H_Y_STRIDE]
    add x2, x19, #4096    // lea rdx, [rbx + H_B_MC_Y]
    mov w3, #16
    ldr w4, [x28, #16]
    lsl w4, w4, #2
    ldr w5, [x28, #20]
    lsl w5, w5, #2
    call h264_bipred_blend
    add x28, x28, #8

// Blend Cb
    ldr w0, [x28, #20]
    str x0, [x28, #-8]!
    ldr x0, [x19, #232]    // mov rdi, [rbx + H_CUR_U]
    ldr x15, [x28, #40]
    add x0, x0, x15
    ldr w1, [x19, #92]    // mov esi, [rbx + H_UV_STRIDE]
    add x2, x19, #4096    // lea rdx, [rbx + H_B_MC_U]
    add x2, x2, #256
    mov w3, #8
    ldr w4, [x28, #16]
    lsl w4, w4, #1
    ldr w5, [x28, #20]
    lsl w5, w5, #1
    call h264_bipred_blend
    add x28, x28, #8

// Blend Cr
    ldr w0, [x28, #20]
    str x0, [x28, #-8]!
    ldr x0, [x19, #240]    // mov rdi, [rbx + H_CUR_V]
    ldr x15, [x28, #40]
    add x0, x0, x15
    ldr w1, [x19, #92]    // mov esi, [rbx + H_UV_STRIDE]
    add x2, x19, #4096    // lea rdx, [rbx + H_B_MC_V]
    add x2, x2, #320
    mov w3, #8
    ldr w4, [x28, #16]
    lsl w4, w4, #1
    ldr w5, [x28, #20]
    lsl w5, w5, #1
    call h264_bipred_blend
    add x28, x28, #8
    b h264_mc_b_partition.done

h264_mc_b_partition.only_l0:
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0
    ldr w8, [x20, #16]
    sxth w5, w8
    ldr w8, [x20, #24]
    str x8, [x28, #-8]!
    mov x0, x19
    call h264_mc_partition
    add x28, x28, #8
    b h264_mc_b_partition.done

h264_mc_b_partition.only_l1:
    mov w14, #1    // mov dword [rbx + H_CUR_MV_LIST], 1
    str w14, [x19, #3412]
    ldr w8, [x20, #16]
    asr w8, w8, #16
    mov w5, w8
    ldr w8, [x20, #32]
    str x8, [x28, #-8]!
    mov x0, x19
    call h264_mc_partition
    add x28, x28, #8
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0

h264_mc_b_partition.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: h264_min_pos_ref(edi=rA, esi=rB, edx=rC) -> eax (min >=0, or -1)
h264_min_pos_ref:
    mov w8, #127
    cmp w0, #0
    b.mi h264_min_pos_ref.b
    cmp w0, w8
    b.ge h264_min_pos_ref.b
    mov w8, w0
h264_min_pos_ref.b:
    cmp w1, #0
    b.mi h264_min_pos_ref.c
    cmp w1, w8
    b.ge h264_min_pos_ref.c
    mov w8, w1
h264_min_pos_ref.c:
    cmp w2, #0
    b.mi h264_min_pos_ref.fin
    cmp w2, w8
    b.ge h264_min_pos_ref.fin
    mov w8, w2
h264_min_pos_ref.fin:
    cmp w8, #127
    b.ne h264_min_pos_ref.ok
    mov w8, #-1
h264_min_pos_ref.ok:
    return

// Internal: h264_decode_b_direct(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh)
// ITU-T Section 8.4.1.2.2 Spatial Direct MV prediction + colocated zero-MV check + MC.
h264_decode_b_direct:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
// [rsp+0]=bx, [rsp+4]=by, [rsp+8]=bw, [rsp+12]=bh
// [rsp+16]=ref0, [rsp+20]=ref1, [rsp+24]=mv0, [rsp+28]=mv1
// [rsp+32]=pred_flags, [rsp+36]=col_mask (u16), [rsp+40]=direct_zero_flag
    mov x19, x0
    str w1, [x28]
    str w2, [x28, #4]
    str w3, [x28, #8]
    str w4, [x28, #12]

// Derive refIdxL0 and refIdxL1 via shared 2-iteration loop over list = 0..1
    mov w23, #0
h264_decode_b_direct.dir_ref_l:
    cmp w23, #2
    b.hs h264_decode_b_direct.dir_ref_done
    str w23, [x19, #3412]    // mov [rbx + H_CUR_MV_LIST], r14d
    mov x0, x19
    mov w1, #-1
    mov w2, #0
    call h264_get_nb_mv
    mov w21, w2    // rA
    mov x0, x19
    mov w1, #0
    mov w2, #-1
    call h264_get_nb_mv
    mov w22, w2    // rB
    mov x0, x19
    mov w1, #4
    mov w2, #-1
    call h264_get_nb_mv
    cbnz w3, h264_decode_b_direct.dir_c_ok
    mov x0, x19
    mov w1, #-1
    mov w2, #-1
    call h264_get_nb_mv
h264_decode_b_direct.dir_c_ok:
    mov w0, w21
    mov w1, w22
    call h264_min_pos_ref
    add x16, x28, x23, lsl #2
    str w8, [x16, #16]
    add w23, w23, #1
    b h264_decode_b_direct.dir_ref_l
h264_decode_b_direct.dir_ref_done:
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0

    str wzr, [x28, #24]
    str wzr, [x28, #28]
    str wzr, [x28, #40]    // directZeroPredFlag = 0

// If both ref0 < 0 && ref1 < 0 -> directZeroPredFlag = 1, ref0=0, ref1=0, mv0=0, mv1=0
    ldr w8, [x28, #16]
    ldr w15, [x28, #20]
    ands w8, w8, w15
    b.pl h264_decode_b_direct.has_ref
    mov w14, #1
    str w14, [x28, #40]
    str wzr, [x28, #16]
    str wzr, [x28, #20]
    mov w14, #3
    str w14, [x28, #32]
    b h264_decode_b_direct.fetch_col

h264_decode_b_direct.has_ref:
    mov w23, #0    // pred_flags
    ldr w14, [x28, #16]
    cmp w14, #0
    b.lt h264_decode_b_direct.chk_mv1
    orr w23, w23, #0x1
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    ldr w4, [x28, #16]
    mov w5, #0
    call h264_predict_mv
    str w8, [x28, #24]
h264_decode_b_direct.chk_mv1:
    ldr w14, [x28, #20]
    cmp w14, #0
    b.lt h264_decode_b_direct.set_pf
    orr w23, w23, #0x2
    mov w14, #1    // mov dword [rbx + H_CUR_MV_LIST], 1
    str w14, [x19, #3412]
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    ldr w4, [x28, #20]
    mov w5, #0
    call h264_predict_mv
    str w8, [x28, #28]
h264_decode_b_direct.set_pf:
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0
    str w23, [x28, #32]

h264_decode_b_direct.fetch_col:
// Fetch colocated zero-MV 16-bit mask from RefPicList1[0]
    mov w8, #0
    ldr x4, [x19, #3448]    // mov r8, [rbx + H_COL_ZERO_PTR]
    cbz x4, h264_decode_b_direct.col_ok
    ldr w3, [x19, #3464]    // mov ecx, [rbx + H_REF_L1]  ; dpb slot of L1[0]
    ldr w2, [x19, #64]    // mov edx, [rbx + H_MB_COUNT]
    mul x3, x2, x3
    ldr w15, [x19, #176]    // add ecx, [rbx + H_CUR_MB_IDX]
    add w3, w3, w15
    ldrh w8, [x4, x3, lsl #1]
h264_decode_b_direct.col_ok:
    str w8, [x28, #36]

// Run per-8x8 quadrant inside [bx..bx+bw, by..by+bh] (direct_8x8_inference)
    ldr w21, [x28, #4]    // qy = by
    mov w23, w21
    ldr w15, [x28, #12]    // by + bh
    add w23, w23, w15
h264_decode_b_direct.qy_l:
    cmp w21, w23
    b.hs h264_decode_b_direct.done
    ldr w22, [x28]    // qx = bx
    mov w24, w22
    ldr w15, [x28, #8]    // bx + bw
    add w24, w24, w15
h264_decode_b_direct.qx_l:
    cmp w22, w24
    b.hs h264_decode_b_direct.qy_n
// Corner 4x4 block in this 8x8 quadrant: ((qx?3:0), (qy?3:0))
    mov w3, #0
    cbz w22, h264_decode_b_direct.c_y
    add w3, w3, #3
h264_decode_b_direct.c_y:
    cbz w21, h264_decode_b_direct.c_chk
    add w3, w3, #12
h264_decode_b_direct.c_chk:
    ldr w4, [x28, #24]    // mv0_q
    ldr w5, [x28, #28]    // mv1_q
    ldr w14, [x28, #40]
    cbnz w14, h264_decode_b_direct.q_go
    add x16, x28, #36
    asr w11, w3, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w3
    and w15, w15, #1
    negs wzr, w15
    b.hs h264_decode_b_direct.q_go
    ldr w14, [x28, #16]
    cbnz w14, h264_decode_b_direct.cz1
    mov w4, #0
h264_decode_b_direct.cz1:
    ldr w14, [x28, #20]
    cbnz w14, h264_decode_b_direct.q_go
    mov w5, #0
h264_decode_b_direct.q_go:
// Store L0 and L1 MVs for this 8x8 quadrant
    stp x5, x4, [x28, #-16]!
    ldr w14, [x28, #48]
    tst w14, #0x1
    b.eq h264_decode_b_direct.st_q1
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0
    ldr w8, [x28, #32]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, w22
    mov w2, w21
    mov w3, #2
    mov w4, #2
    ldr w5, [x28, #16]    // mv0_q
    call h264_store_part_mv
    add x28, x28, #8
h264_decode_b_direct.st_q1:
    ldr w14, [x28, #48]
    tst w14, #0x2
    b.eq h264_decode_b_direct.mc_q
    mov w14, #1    // mov dword [rbx + H_CUR_MV_LIST], 1
    str w14, [x19, #3412]
    ldr w8, [x28, #36]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, w22
    mov w2, w21
    mov w3, #2
    mov w4, #2
    ldr w5, [x28, #8]    // mv1_q
    call h264_store_part_mv
    add x28, x28, #8
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0
h264_decode_b_direct.mc_q:
    ldr x5, [x28], #8    // mv1_q
    ldr x4, [x28], #8    // mv0_q
// Pack refs: lo16=ref0, hi16=ref1
    ldr w8, [x28, #20]
    lsl w8, w8, #16
    ldr w2, [x28, #16]
    and w2, w2, #0xffff
    orr w8, w8, w2
    str x5, [x28, #-8]!    // mv1
    str x4, [x28, #-8]!    // mv0
    str x8, [x28, #-8]!    // refs
    mov x0, x19
    mov w1, w22
    mov w2, w21
    mov w3, #2
    mov w4, #2
    ldr w5, [x28, #56]    // pred_flags
    call h264_mc_b_partition
    add x28, x28, #24

    add w22, w22, #2
    b h264_decode_b_direct.qx_l
h264_decode_b_direct.qy_n:
    add w21, w21, #2
    b h264_decode_b_direct.qy_l

h264_decode_b_direct.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: h264_decode_b_skip_mb(rdi=ctx)
h264_decode_b_skip_mb:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x4, [x19, #312]    // mov r8, [rbx + H_CUR_MB_PTR]
    mov w14, #8    // mov byte [r8 + MBI_TYPE], 8
    strb w14, [x4]
    strb wzr, [x4, #6]    // mov byte [r8 + MBI_IS_INTRA], 0
    mov w14, #1    // mov byte [r8 + MBI_IS_SKIP], 1
    strb w14, [x4, #281]
    mov w14, #1    // mov byte [r8 + MBI_IS_DIRECT], 1
    strb w14, [x4, #282]
    str wzr, [x19, #3420]    // mov dword [rbx + H_LAST_QP_DELTA], 0
    ldr w8, [x19, #156]    // mov eax, [rbx + H_CUR_QP]
    strb w8, [x4, #1]    // mov [r8 + MBI_QP], al
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #4
    call h264_decode_b_direct
    ldr x19, [x28], #8
    return

// Internal: h264_decode_b_mb(rdi=ctx, esi=b_mb_type) -> rax (0 ok, -1 err)
h264_decode_b_mb:
    cmp w1, #23
    b.lo h264_decode_b_mb.is_b_inter
    sub w1, w1, #23
    b h264_decode_intra_mb

h264_decode_b_mb.is_b_inter:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64
// [rsp+0]=b_type, [rsp+4]=shape, [rsp+8]=dir0, [rsp+12]=dir1
// [rsp+16]=ref0_0, [rsp+20]=ref0_1, [rsp+24]=ref1_0, [rsp+28]=ref1_1
// [rsp+32]=mv0_0,  [rsp+36]=mv0_1,  [rsp+40]=mv1_0,  [rsp+44]=mv1_1
// [rsp+48]=max_ref0, [rsp+52]=max_ref1, [rsp+56]=cbp_l, [rsp+60]=cbp_c

    mov x19, x0
    str w1, [x28]
    ldr x21, [x19, #312]    // mov r12, [rbx + H_CUR_MB_PTR]
    mov w14, #9    // mov byte [r12 + MBI_TYPE], 9
    strb w14, [x21]
    strb wzr, [x21, #6]    // mov byte [r12 + MBI_IS_INTRA], 0

    ldr w8, [x19, #148]    // mov eax, [rbx + H_NUM_REF_L0]
    sub w8, w8, #1
    str w8, [x28, #48]
    ldr w8, [x19, #3384]    // mov eax, [rbx + H_NUM_REF_L1]
    sub w8, w8, #1
    str w8, [x28, #52]

    adrp x4, h264_b_mb_desc
    add x4, x4, :lo12:h264_b_mb_desc
    add x16, x4, x1, lsl #1    // shape (0..4)
    ldrb w8, [x16]
    str w8, [x28, #4]
    add x16, x4, x1, lsl #1
    ldrb w3, [x16, #1]
    mov w2, w3
    and w2, w2, #0x3
    str w2, [x28, #8]    // dir0
    lsr w3, w3, #2
    and w3, w3, #0x3
    str w3, [x28, #12]    // dir1

    cbz w8, h264_decode_b_mb.b_dir16
    cmp w8, #4
    b.eq h264_decode_b_mb.b_8x8

// --- Shapes 1 (16x16), 2 (16x8), 3 (8x16) ---
    str xzr, [x28, #16]    // ref0_0, ref0_1
    str xzr, [x28, #24]    // ref1_0, ref1_1
    str xzr, [x28, #32]    // mv0_0, mv0_1
    str xzr, [x28, #40]    // mv1_0, mv1_1

    mov w23, #4    // bw
    mov w24, #4    // bh
    cmp w8, #2
    b.ne h264_decode_b_mb.g_chk3
    mov w24, #2
    b h264_decode_b_mb.b_refs_init
h264_decode_b_mb.g_chk3:
    cmp w8, #3
    b.ne h264_decode_b_mb.b_refs_init
    mov w23, #2

h264_decode_b_mb.b_refs_init:
// Unified loop: list = 0..1, part = 0..(shape>=2 ? 1 : 0)
    mov w22, #0    // list = 0 then 1
h264_decode_b_mb.b_ref_list:
    cmp w22, #2
    b.hs h264_decode_b_mb.b_mvs_init
    str w22, [x19, #3412]    // mov [rbx + H_CUR_MV_LIST], r13d
    mov w20, #0    // part = 0..1
h264_decode_b_mb.b_ref_part:
    cbz w20, h264_decode_b_mb.brp_go
    ldr w14, [x28, #4]
    cmp w14, #1
    b.eq h264_decode_b_mb.b_ref_ln
h264_decode_b_mb.brp_go:
    add x16, x28, x20, lsl #2    // dir_p
    ldr w8, [x16, #8]
    mov w3, w22
    add w3, w3, #1    // mask: 1 (L0) or 2 (L1)
    tst w8, w3
    b.eq h264_decode_b_mb.b_ref_pn
// Compute (bx, by) for part p
    mov w1, #0
    mov w2, #0
    cbz w20, h264_decode_b_mb.brp_rd
    ldr w14, [x28, #4]
    cmp w14, #2
    b.eq h264_decode_b_mb.brp_168
    mov w1, #2
    b h264_decode_b_mb.brp_rd
h264_decode_b_mb.brp_168:
    mov w2, #2
h264_decode_b_mb.brp_rd:
    mov w8, #0
    add x16, x28, x22, lsl #2
    ldr w14, [x16, #48]
    cmp w14, #0
    b.le h264_decode_b_mb.brp_st
    stp x2, x1, [x28, #-16]!
    mov x0, x19
    add x16, x28, x22, lsl #2
    ldr w3, [x16, #64]
    call h264_read_ref_idx
    ldp x2, x1, [x28], #16
h264_decode_b_mb.brp_st:
    add w3, w20, w22, lsl #1
    add x16, x28, x3, lsl #2
    str w8, [x16, #16]
    mov x0, x19
    mov w3, w23
    mov w4, w24
    mov w5, w8
    call h264_fill_part_ref
h264_decode_b_mb.b_ref_pn:
    add w20, w20, #1
    cmp w20, #2
    b.lo h264_decode_b_mb.b_ref_part
h264_decode_b_mb.b_ref_ln:
    add w22, w22, #1
    b h264_decode_b_mb.b_ref_list

h264_decode_b_mb.b_mvs_init:
// Unified loop: list = 0..1, part = 0..(shape>=2 ? 1 : 0)
    mov w22, #0    // list = 0..1
h264_decode_b_mb.b_mv_list:
    cmp w22, #2
    b.hs h264_decode_b_mb.run_b_mc
    str w22, [x19, #3412]    // mov [rbx + H_CUR_MV_LIST], r13d
    mov w20, #0    // part = 0..1
h264_decode_b_mb.b_mv_part:
    cbz w20, h264_decode_b_mb.bmp_go
    ldr w14, [x28, #4]
    cmp w14, #1
    b.eq h264_decode_b_mb.b_mv_ln
h264_decode_b_mb.bmp_go:
    add x16, x28, x20, lsl #2    // dir_p
    ldr w8, [x16, #8]
    mov w3, w22
    add w3, w3, #1
    tst w8, w3
    b.eq h264_decode_b_mb.b_mv_pn
// Compute (bx, by, dir_mode) for (shape, part)
    mov w1, #0
    mov w2, #0
    mov w5, #0
    ldr w8, [x28, #4]
    cmp w8, #2
    b.eq h264_decode_b_mb.bmp_168
    cmp w8, #3
    b.ne h264_decode_b_mb.bmp_pred
    mov w5, #3
    cbz w20, h264_decode_b_mb.bmp_pred
    mov w1, #2
    mov w5, #4
    b h264_decode_b_mb.bmp_pred
h264_decode_b_mb.bmp_168:
    mov w5, #1
    cbz w20, h264_decode_b_mb.bmp_pred
    mov w2, #2
    mov w5, #2
h264_decode_b_mb.bmp_pred:
    add w8, w20, w22, lsl #1
    str x8, [x28, #-8]!    // [rsp+16] = idx
    str x1, [x28, #-8]!    // [rsp+8]  = bx
    str x2, [x28, #-8]!    // [rsp+0]  = by
    mov x0, x19
    mov w3, w23
    add x16, x28, x8, lsl #2    // ref
    ldr w4, [x16, #40]
    call h264_predict_mv
    mov w5, w8
    ldr x2, [x28]
    ldr x1, [x28, #8]
    mov x0, x19
    mov w3, w23
    mov w4, w24
    call h264_read_mvd_part
    ldp x2, x1, [x28], #16
    ldr x9, [x28], #8    // idx
    add x16, x28, x9, lsl #2
    str w8, [x16, #32]
    mov w5, w8
    add x16, x28, x9, lsl #2    // ref
    ldr w8, [x16, #16]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w3, w23
    mov w4, w24
    call h264_store_part_mv
    add x28, x28, #8
h264_decode_b_mb.b_mv_pn:
    add w20, w20, #1
    cmp w20, #2
    b.lo h264_decode_b_mb.b_mv_part
h264_decode_b_mb.b_mv_ln:
    add w22, w22, #1
    b h264_decode_b_mb.b_mv_list

h264_decode_b_mb.run_b_mc:
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0
    mov w20, #0    // part = 0..1
h264_decode_b_mb.b_mc_part:
    cbz w20, h264_decode_b_mb.bmc_go
    ldr w14, [x28, #4]
    cmp w14, #1
    b.eq h264_decode_b_mb.b_res
h264_decode_b_mb.bmc_go:
    mov w1, #0
    mov w2, #0
    cbz w20, h264_decode_b_mb.bmc_call
    ldr w14, [x28, #4]
    cmp w14, #2
    b.eq h264_decode_b_mb.bmc_168
    mov w1, #2
    b h264_decode_b_mb.bmc_call
h264_decode_b_mb.bmc_168:
    mov w2, #2
h264_decode_b_mb.bmc_call:
    add x16, x28, x20, lsl #2    // ref1
    ldr w8, [x16, #24]
    lsl w8, w8, #16
    add x16, x28, x20, lsl #2    // ref0
    ldr w9, [x16, #16]
    and w9, w9, #0xffff
    orr w8, w8, w9
    add x16, x28, x20, lsl #2    // mv1
    ldr w3, [x16, #40]
    str x3, [x28, #-8]!
    add x16, x28, x20, lsl #2    // mv0
    ldr w3, [x16, #40]
    stp x8, x3, [x28, #-16]!
    mov x0, x19
    mov w3, w23
    mov w4, w24
    add x16, x28, x20, lsl #2    // dir
    ldr w5, [x16, #32]
    call h264_mc_b_partition
    add x28, x28, #24
    add w20, w20, #1
    cmp w20, #2
    b.lo h264_decode_b_mb.b_mc_part
    b h264_decode_b_mb.b_res

// --- B_Direct_16x16 (type 0) ---
h264_decode_b_mb.b_dir16:
    mov w14, #1    // mov byte [r12 + MBI_IS_DIRECT], 1
    strb w14, [x21, #282]
    mov x0, x19
    mov w1, #0
    mov w2, #0
    mov w3, #4
    mov w4, #4
    call h264_decode_b_direct
    b h264_decode_b_mb.b_res

// --- B_8x8 (type 22) ---
h264_decode_b_mb.b_8x8:
// 1. Read 4 B sub_mb_types
    mov w22, #0
h264_decode_b_mb.b8_st:
    cmp w22, #4
    b.hs h264_decode_b_mb.b8_r0_init
    mov x0, x19
    // cmp dword [rbx + H_ENTROPY_MODE], 0
    ldr w14, [x19, #3360]
    cbnz w14, h264_decode_b_mb.b8_st_cab
    call bs_read_ue
    b h264_decode_b_mb.b8_st_ok
h264_decode_b_mb.b8_st_cab:
    call cabac_dec_b_sub_mb_type
h264_decode_b_mb.b8_st_ok:
    cmp w8, #12
    b.hi h264_decode_b_mb.fail
    add x16, x19, x22, lsl #2    // mov [rbx + H_SUB_TYPES + r13*4], eax
    str w8, [x16, #1152]
    cbnz w8, h264_decode_b_mb.b8_stn
    add x16, x21, #283    // bts dword [r12 + MBI_DIRECT_8X8], r13d
    asr w11, w22, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w22
    and w15, w15, #1
    mov w12, #1
    lsl w12, w12, w22
    orr w14, w14, w12
    str w14, [x16]
h264_decode_b_mb.b8_stn:
    add w22, w22, #1
    b h264_decode_b_mb.b8_st

h264_decode_b_mb.b8_r0_init:
// 2. Unified L0 & L1 ref_idx loop for B_8x8
    mov w23, #0    // list = 0..1
h264_decode_b_mb.b8_rl:
    cmp w23, #2
    b.hs h264_decode_b_mb.b8_mv0_init
    str w23, [x19, #3412]    // mov [rbx + H_CUR_MV_LIST], r14d
    mov w22, #0
h264_decode_b_mb.b8_rs:
    cmp w22, #4
    b.hs h264_decode_b_mb.b8_rln
    add x5, x19, #1168    // lea r9, [rbx + H_SUB_REFS]
    cbz w23, h264_decode_b_mb.b8_rp
    add x5, x19, #3784    // lea r9, [rbx + H_SUB_REFS1]
h264_decode_b_mb.b8_rp:
    str wzr, [x5, x22, lsl #2]
    add x16, x19, x22, lsl #2    // mov eax, [rbx + H_SUB_TYPES + r13*4]
    ldr w8, [x16, #1152]
    adrp x4, h264_b_sub_desc
    add x4, x4, :lo12:h264_b_sub_desc
    ldrb w8, [x4, x8]
    mov w3, w23
    add w3, w3, #1
    tst w8, w3
    b.eq h264_decode_b_mb.b8_rsn
    mov w8, #0
    add x16, x28, x23, lsl #2
    ldr w14, [x16, #48]
    cmp w14, #0
    b.le h264_decode_b_mb.b8_rf
    mov w1, w22
    and w1, w1, #0x1
    lsl w1, w1, #1
    mov w2, w22
    and w2, w2, #0x2
    mov x0, x19
    add x16, x28, x23, lsl #2
    ldr w3, [x16, #48]
    str x5, [x28, #-8]!
    call h264_read_ref_idx
    ldr x5, [x28], #8
h264_decode_b_mb.b8_rf:
    str w8, [x5, x22, lsl #2]
    mov w1, w22
    and w1, w1, #0x1
    lsl w1, w1, #1
    mov w2, w22
    and w2, w2, #0x2
    mov x0, x19
    mov w3, #2
    mov w4, #2
    mov w5, w8
    call h264_fill_part_ref
h264_decode_b_mb.b8_rsn:
    add w22, w22, #1
    b h264_decode_b_mb.b8_rs
h264_decode_b_mb.b8_rln:
    add w23, w23, #1
    b h264_decode_b_mb.b8_rl

h264_decode_b_mb.b8_mv0_init:
// 3b. Derive & store MVs/refs + MC for all B_Direct_8x8 sub-MBs FIRST
// so subsequent L0/L1 sub-MBs can predict MVs from them!
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0
    mov w22, #0
h264_decode_b_mb.b8_dir_pre:
    cmp w22, #4
    b.hs h264_decode_b_mb.b8_mv_go
    // cmp dword [rbx + H_SUB_TYPES + r13*4], 0
    add x16, x19, x22, lsl #2
    ldr w14, [x16, #1152]
    cbnz w14, h264_decode_b_mb.b8_dp_n
    mov w1, w22
    and w1, w1, #0x1
    lsl w1, w1, #1
    mov w2, w22
    and w2, w2, #0x2
    mov x0, x19
    mov w3, #2
    mov w4, #2
    call h264_decode_b_direct
h264_decode_b_mb.b8_dp_n:
    add w22, w22, #1
    b h264_decode_b_mb.b8_dir_pre

h264_decode_b_mb.b8_mv_go:
// 4. Read ALL L0 MVDs (list=0) then ALL L1 MVDs (list=1) across sub-MBs 0..3!
    mov w23, #0    // list = 0 then 1
h264_decode_b_mb.b8_list:
    cmp w23, #2
    b.hs h264_decode_b_mb.b8_mc_init
    str w23, [x19, #3412]    // mov [rbx + H_CUR_MV_LIST], r14d
    mov w22, #0    // sub = 0..3
h264_decode_b_mb.b8_sub_mv:
    cmp w22, #4
    b.hs h264_decode_b_mb.b8_list_n
    add x16, x19, x22, lsl #2    // mov eax, [rbx + H_SUB_TYPES + r13*4]
    ldr w8, [x16, #1152]
    adrp x4, h264_b_sub_desc
    add x4, x4, :lo12:h264_b_sub_desc
    ldrb w8, [x4, x8]
    mov w3, w23
    add w3, w3, #1    // mask = 1 (L0) or 2 (L1)
    tst w8, w3
    b.eq h264_decode_b_mb.b8_sub_mvn
    lsr w8, w8, #2    // shape: 1=8x8(1), 2=8x4(2), 3=4x8(2), 4=4x4(4)
    str w8, [x28, #4]
    mov w24, #1
    cmp w8, #1
    b.eq h264_decode_b_mb.b8_p_init
    mov w24, #2
    cmp w8, #4
    b.lo h264_decode_b_mb.b8_p_init
    mov w24, #4
h264_decode_b_mb.b8_p_init:
    mov w20, #0    // p = 0..r15d-1
h264_decode_b_mb.b8_p:
    cmp w20, w24
    b.hs h264_decode_b_mb.b8_sub_mvn
    mov w1, w22
    and w1, w1, #0x1
    lsl w1, w1, #1    // px
    mov w2, w22
    and w2, w2, #0x2    // py
    mov w3, #2    // bw
    mov w4, #2    // bh
    ldr w8, [x28, #4]
    cmp w8, #1
    b.eq h264_decode_b_mb.b8_pgo
    cmp w8, #2
    b.eq h264_decode_b_mb.b8_84
    cmp w8, #3
    b.eq h264_decode_b_mb.b8_48
    mov w3, #1
    mov w4, #1
    mov w8, w20
    and w8, w8, #0x1
    add w1, w1, w8
    mov w8, w20
    lsr w8, w8, #1
    add w2, w2, w8
    b h264_decode_b_mb.b8_pgo
h264_decode_b_mb.b8_84:
    mov w4, #1
    add w2, w2, w20
    b h264_decode_b_mb.b8_pgo
h264_decode_b_mb.b8_48:
    mov w3, #1
    add w1, w1, w20
h264_decode_b_mb.b8_pgo:
    stp x2, x1, [x28, #-16]!
    stp x4, x3, [x28, #-16]!
    add x16, x19, x22, lsl #2    // mov r8d, [rbx + H_SUB_REFS + r13*4]
    ldr w4, [x16, #1168]
    cbz w23, h264_decode_b_mb.b8_pr
    add x16, x19, x22, lsl #2    // mov r8d, [rbx + H_SUB_REFS1 + r13*4]
    ldr w4, [x16, #3784]
h264_decode_b_mb.b8_pr:
    mov w5, #0
    mov x0, x19
    call h264_predict_mv
    mov w5, w8
    ldr x4, [x28]
    ldr x3, [x28, #8]
    ldr x2, [x28, #16]
    ldr x1, [x28, #24]
    mov x0, x19
    call h264_read_mvd_part
    mov w5, w8
    ldp x4, x3, [x28], #16
    ldp x2, x1, [x28], #16
    add x16, x19, x22, lsl #2    // mov eax, [rbx + H_SUB_REFS + r13*4]
    ldr w8, [x16, #1168]
    cbz w23, h264_decode_b_mb.b8_sr
    add x16, x19, x22, lsl #2    // mov eax, [rbx + H_SUB_REFS1 + r13*4]
    ldr w8, [x16, #3784]
h264_decode_b_mb.b8_sr:
    str x8, [x28, #-8]!
    mov x0, x19
    call h264_store_part_mv
    add x28, x28, #8
    add w20, w20, #1
    b h264_decode_b_mb.b8_p
h264_decode_b_mb.b8_sub_mvn:
    add w22, w22, #1
    b h264_decode_b_mb.b8_sub_mv
h264_decode_b_mb.b8_list_n:
    add w23, w23, #1
    b h264_decode_b_mb.b8_list

h264_decode_b_mb.b8_mc_init:
// 5. Run MC for all 4 8x8 sub-MBs (Direct8x8 or per-4x4 from stored MBI_MV/MV1!)
    str wzr, [x19, #3412]    // mov dword [rbx + H_CUR_MV_LIST], 0
    mov w22, #0
h264_decode_b_mb.b8_mc:
    cmp w22, #4
    b.hs h264_decode_b_mb.b_res
    mov w1, w22
    and w1, w1, #0x1
    lsl w1, w1, #1    // sbx
    mov w2, w22
    and w2, w2, #0x2    // sby
    add x16, x19, x22, lsl #2    // mov eax, [rbx + H_SUB_TYPES + r13*4]
    ldr w8, [x16, #1152]
    cbz w8, h264_decode_b_mb.b8_mc_n    // B_Direct_8x8 already MC'd in .b8_dir_pre
h264_decode_b_mb.b8_mc_sub:
// Execute MC on each 4x4 block of this 8x8 sub-MB using stored MBI_MV/MV1/REF/REF1
    adrp x4, h264_b_sub_desc
    add x4, x4, :lo12:h264_b_sub_desc
    ldrb w23, [x4, x8]
    and w23, w23, #0x3    // pred_flags (1, 2, or 3)
    mov w24, #0    // k = 0..3
h264_decode_b_mb.b8_m4:
    cmp w24, #4
    b.hs h264_decode_b_mb.b8_mc_n
    mov w1, w22
    and w1, w1, #0x1
    lsl w1, w1, #1
    mov w8, w24
    and w8, w8, #0x1
    add w1, w1, w8    // bx
    mov w2, w22
    and w2, w2, #0x2
    mov w8, w24
    lsr w8, w8, #1
    add w2, w2, w8    // by
    mov w3, w2
    lsl w3, w3, #2
    add w3, w3, w1    // ras
    add x16, x21, x3    // movsx eax, byte [r12 + MBI_REF1 + rcx]
    ldrsb w8, [x16, #192]
    lsl w8, w8, #16
    add x16, x21, x3    // movsx r8d, byte [r12 + MBI_REF + rcx]
    ldrsb w4, [x16, #112]
    and w4, w4, #0xffff
    orr w8, w8, w4    // refs
    add x16, x21, x3, lsl #2    // mov r8d, [r12 + MBI_MV1 + rcx*4]
    ldr w4, [x16, #128]
    str x4, [x28, #-8]!    // mv1
    add x16, x21, x3, lsl #2    // mov r8d, [r12 + MBI_MV + rcx*4]
    ldr w4, [x16, #48]
    str x4, [x28, #-8]!    // mv0
    str x8, [x28, #-8]!    // refs
    mov x0, x19
    mov w3, #1
    mov w4, #1
    mov w5, w23
    call h264_mc_b_partition
    add x28, x28, #24
    add w24, w24, #1
    b h264_decode_b_mb.b8_m4
h264_decode_b_mb.b8_mc_n:
    add w22, w22, #1
    b h264_decode_b_mb.b8_mc

// --- B-MB Inter Residual (CBP + optional mb_qp_delta + Luma + Chroma) ---
h264_decode_b_mb.b_res:
    mov x0, x19
    mov w1, #0
    call h264_read_cbp
    cmp w8, #0
    b.mi h264_decode_b_mb.fail
    mov w3, w8
    and w3, w3, #0xf
    str w3, [x28, #56]
    lsr w8, w8, #4
    str w8, [x28, #60]
    strb w3, [x21, #4]    // mov [r12 + MBI_CBP_L], cl
    strb w8, [x21, #5]    // mov [r12 + MBI_CBP_C], al

    orr w3, w3, w8
    cmp w3, #0
    b.eq h264_decode_b_mb.br_qp0
    mov x0, x19
    call h264_update_qp
    b h264_decode_b_mb.br_qpd
h264_decode_b_mb.br_qp0:
    str wzr, [x19, #3420]    // mov dword [rbx + H_LAST_QP_DELTA], 0
h264_decode_b_mb.br_qpd:
    ldr w8, [x19, #156]    // mov eax, [rbx + H_CUR_QP]
    strb w8, [x21, #1]    // mov [r12 + MBI_QP], al

    mov x0, x19
    ldr w1, [x28, #56]
    call h264_decode_inter_luma_residual

    mov x0, x19
    ldr w1, [x28, #60]
    call h264_decode_chroma_residual

    mov w8, #0
    b h264_decode_b_mb.out
h264_decode_b_mb.fail:
    mov x8, #-1
h264_decode_b_mb.out:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

