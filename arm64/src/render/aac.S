// Translated from src/render/aac.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/aac.asm - Pure x86-64 ISO/IEC 14496-3 AAC-LC Audio Decoder
// Supports raw MP4 AAC-LC frames (AudioSpecificConfig / esds) and ADTS streams.
// Implements SCE/CPE, common_window, ONLY_LONG/LONG_START/EIGHT_SHORT/LONG_STOP,
// section & scalefactor canonical Huffman decoding, all 11 spectral codebooks
// (signed/unsigned 4-tuple & 2-tuple + escape), pulse data, inverse quantization,
// M/S & Intensity stereo, PNS, TNS all-pole filtering, fast N/4-FFT IMDCT
// (1024-point & 128-point), and sine/KBD overlap-add -> clamped s16le PCM.
// Zero C, zero libc, zero external libraries.

// ============================================================================
// Constants & Context Layout (65536 bytes = 64 KB)
// ============================================================================

// Header & config (0..255)

// SWB cumulative offset tables (256..511)

// Per-channel SFB codebooks, scalefactors & M/S mask (512..4095)

// TNS state per channel (4096..6143, 1024 bytes each)
// Layout: +0 tns_present(d), +4 n_filt[8](8B), +16 filt[8][3] (stride 32B/filt, 96B/win)
// Filter entry (32B): +0 length(b), +1 order(b), +2 dir(b), +3 coef_res(b), +4 coef[20](20 sbytes)

// Float DSP buffers (8192..65535)

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_aac_default_ctx:
    .skip 8

.section .rodata, "a", %progbits
.balign 16
.balign 16
aac_f64_neg_mask:
    .xword 0x8000000000000000, 0
aac_f64_abs_mask:
    .xword 0x7fffffffffffffff, 0
aac_f32_neg_mask:
    .word 0x80000000, 0, 0, 0

.balign 8
aac_f64_pi:
    .xword 0x400921fb54442d18
aac_f64_2pi:
    .xword 0x401921fb54442d18
aac_f64_half_pi:
    .xword 0x3ff921fb54442d18
aac_f64_inv_2pi:
    .xword 0x3fc45f306dc9c883
aac_f64_one:
    .xword 0x3ff0000000000000
aac_f64_half:
    .xword 0x3fe0000000000000
aac_f64_two:
    .xword 0x4000000000000000
aac_f64_three:
    .xword 0x4008000000000000
aac_f64_four:
    .xword 0x4010000000000000
aac_f64_six:
    .xword 0x4018000000000000
aac_f64_eighth:
    .xword 0x3fc0000000000000
aac_f64_sin_c3:
    .xword 0xbfc5555555555555
aac_f64_sin_c5:
    .xword 0x3f81111111111111
aac_f64_sin_c7:
    .xword 0xbf2a01a01a01a01a
aac_f64_sin_c9:
    .xword 0x3ec71de3a556c733
aac_f64_sin_c11:
    .xword 0xbe5ae64567f544e4
aac_f64_cos_c2:
    .xword 0xbfe0000000000000
aac_f64_cos_c4:
    .xword 0x3fa5555555555555
aac_f64_cos_c6:
    .xword 0xbf56c16c16c16c17
aac_f64_cos_c8:
    .xword 0x3efa01a01a01a01a
aac_f64_cos_c10:
    .xword 0xbe927e4fb7789f5c
aac_f64_cos_c12:
    .xword 0x3e21eed8eff8d898
aac_f64_pow2_frac:
    .xword 0x3ff0000000000000
    .xword 0x3ff306fe0a31b715    // 2^0.25
    .xword 0x3ff6a09e667f3bcd    // 2^0.50
    .xword 0x3ffae89f995ad3ad    // 2^0.75

.balign 4
aac_f32_min_i16:
    .word 0xc7000000
aac_f32_max_i16:
    .word 0x46fffe00
aac_f32_inv_1024:
    .word 0x3a800000    // 2 / 2048
aac_f32_inv_128:
    .word 0x3c000000    // 2 / 256
aac_f32_pns_scale:
    .word 0x30000000    // 1 / 2^31

// ISO/IEC 14496-3 Sampling Frequency Table (indices 0..12)
aac_sample_rates:
    .word 0x17700, 0x15888, 0xfa00, 0xbb80, 0xac44, 0x7d00, 0x5dc0, 0x5622
    .word 0x3e80, 0x2ee0, 0x2b11, 0x1f40, 0x1cb6

aac_tns_max_1024:
    .byte 31, 31, 34, 40, 42, 51, 46, 46, 42, 42, 42, 39, 39
aac_tns_max_128:
    .byte 9, 9, 10, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14

// Map sfi (0..12) -> swb_l index (0..6) and swb_s index (0..4)
aac_sfi_to_swbl:
    .byte 0, 0, 1, 2, 2, 3, 4, 4, 5, 5, 5, 6, 6
aac_sfi_to_swbs:
    .byte 0, 0, 0, 1, 1, 1, 2, 2, 3, 3, 3, 4, 4

// Canonical Huffman Codebook Descriptors (cb=0 is SF, cb=1..11 spectral)
// Relative offsets from aac_hcb_base (0 relocations across elf64/win64/macho64!)
.balign 4
aac_hcb_cnt_off:
    .word aac_hcb_sf_cnt-aac_hcb_base
    .word aac_hcb_1_cnt-aac_hcb_base
    .word aac_hcb_2_cnt-aac_hcb_base
    .word aac_hcb_3_cnt-aac_hcb_base
    .word aac_hcb_4_cnt-aac_hcb_base
    .word aac_hcb_5_cnt-aac_hcb_base
    .word aac_hcb_6_cnt-aac_hcb_base
    .word aac_hcb_7_cnt-aac_hcb_base
    .word aac_hcb_8_cnt-aac_hcb_base
    .word aac_hcb_9_cnt-aac_hcb_base
    .word aac_hcb_10_cnt-aac_hcb_base
    .word aac_hcb_11_cnt-aac_hcb_base

aac_hcb_sym_off:
    .word aac_hcb_sf_sym-aac_hcb_base
    .word aac_hcb_1_sym-aac_hcb_base
    .word aac_hcb_2_sym-aac_hcb_base
    .word aac_hcb_3_sym-aac_hcb_base
    .word aac_hcb_4_sym-aac_hcb_base
    .word aac_hcb_5_sym-aac_hcb_base
    .word aac_hcb_6_sym-aac_hcb_base
    .word aac_hcb_7_sym-aac_hcb_base
    .word aac_hcb_8_sym-aac_hcb_base
    .word aac_hcb_9_sym-aac_hcb_base
    .word aac_hcb_10_sym-aac_hcb_base
    .word aac_hcb_11_sym-aac_hcb_base

aac_hcb_maxlen:
    .byte 19, 11, 9, 16, 12, 13, 11, 12, 10, 15, 12, 12

// SWB table relative offsets from aac_hcb_base & counts
.balign 4
aac_swbl_off:
    .word aac_swb_offset_1024_96-aac_hcb_base
    .word aac_swb_offset_1024_64-aac_hcb_base
    .word aac_swb_offset_1024_48-aac_hcb_base
    .word aac_swb_offset_1024_32-aac_hcb_base
    .word aac_swb_offset_1024_24-aac_hcb_base
    .word aac_swb_offset_1024_16-aac_hcb_base
    .word aac_swb_offset_1024_8-aac_hcb_base
aac_swbl_cnt:
    .byte 41, 47, 49, 51, 47, 43, 40

.balign 4
aac_swbs_off:
    .word aac_swb_offset_128_96-aac_hcb_base
    .word aac_swb_offset_128_48-aac_hcb_base
    .word aac_swb_offset_128_24-aac_hcb_base
    .word aac_swb_offset_128_16-aac_hcb_base
    .word aac_swb_offset_128_8-aac_hcb_base
aac_swbs_cnt:
    .byte 12, 14, 15, 15, 15

// ============================================================================
// Compact ISO/IEC 14496-3 Canonical Huffman Codebooks + SWB Width Tables
// ============================================================================
.balign 2
aac_hcb_base:
aac_hcb_sf_cnt:
    .byte 1, 0, 1, 3, 2, 4, 3, 5, 4, 6, 6, 6, 5, 8, 4, 7, 3, 7, 46
aac_hcb_sf_sym:
    .byte 60, 59, 61, 58, 62, 57, 63, 56, 64, 55, 65, 66, 54, 67, 53, 68
    .byte 52, 69, 51, 70, 50, 49, 71, 72, 48, 73, 47, 74, 46, 76, 75, 77
    .byte 78, 45, 43, 44, 79, 42, 41, 80, 40, 81, 39, 82, 38, 83, 37, 35
    .byte 85, 33, 36, 34, 84, 32, 87, 89, 30, 31, 86, 29, 26, 27, 28, 24
    .byte 88, 25, 22, 23, 90, 21, 19, 3, 1, 2, 0, 98, 99, 100, 101, 102
    .byte 117, 97, 91, 92, 93, 94, 95, 96, 104, 111, 112, 113, 114, 115, 116, 110
    .byte 105, 106, 107, 108, 109, 118, 6, 8, 9, 10, 5, 103, 120, 119, 4, 7
    .byte 15, 16, 18, 20, 17, 11, 12, 14, 13
aac_hcb_1_cnt:
    .byte 1, 0, 0, 0, 8, 0, 24, 0, 24, 8, 16
aac_hcb_1_sym:
    .byte 40, 67, 13, 39, 49, 41, 37, 43, 31, 58, 22, 38, 46, 34, 42, 76
    .byte 36, 4, 28, 64, 48, 16, 44, 70, 32, 52, 50, 10, 68, 12, 66, 14
    .byte 30, 73, 19, 61, 51, 47, 35, 33, 55, 65, 45, 25, 15, 7, 29, 59
    .byte 57, 21, 1, 27, 53, 69, 77, 23, 79, 5, 9, 75, 63, 11, 3, 17
    .byte 71, 60, 20, 24, 56, 80, 8, 72, 6, 0, 74, 62, 26, 18, 2, 54
    .byte 78
aac_hcb_2_cnt:
    .byte 0, 0, 1, 1, 7, 24, 15, 19, 14
aac_hcb_2_sym:
    .byte 40, 67, 13, 41, 37, 39, 31, 43, 49, 34, 22, 46, 42, 48, 38, 12
    .byte 58, 64, 4, 36, 70, 68, 32, 16, 50, 28, 14, 30, 10, 76, 52, 44
    .byte 66, 47, 65, 19, 33, 61, 75, 71, 25, 29, 79, 15, 1, 11, 55, 73
    .byte 59, 21, 7, 17, 5, 3, 27, 69, 63, 45, 53, 23, 9, 51, 57, 35
    .byte 77, 60, 20, 56, 0, 24, 26, 80, 6, 62, 18, 8, 72, 54, 2, 74
    .byte 78
aac_hcb_3_cnt:
    .byte 1, 0, 0, 4, 2, 6, 3, 5, 15, 15, 8, 9, 3, 3, 5, 2
aac_hcb_3_sym:
    .byte 0, 27, 1, 9, 3, 36, 4, 12, 10, 30, 13, 28, 39, 40, 31, 37
    .byte 54, 2, 5, 63, 48, 7, 16, 45, 14, 66, 6, 21, 15, 18, 11, 57
    .byte 49, 22, 42, 43, 46, 33, 34, 19, 67, 41, 64, 32, 8, 17, 75, 51
    .byte 29, 55, 25, 72, 52, 38, 58, 44, 76, 24, 23, 35, 73, 69, 78, 26
    .byte 79, 70, 50, 53, 20, 60, 47, 61, 68, 65, 80, 77, 71, 59, 56, 74
    .byte 62
aac_hcb_4_cnt:
    .byte 0, 0, 0, 10, 6, 0, 9, 21, 8, 14, 11, 2
aac_hcb_4_sym:
    .byte 40, 13, 37, 39, 31, 27, 36, 0, 4, 30, 28, 12, 1, 10, 3, 9
    .byte 67, 43, 49, 41, 66, 64, 48, 58, 16, 14, 42, 22, 32, 46, 38, 34
    .byte 63, 57, 45, 55, 11, 21, 5, 15, 19, 29, 7, 33, 54, 2, 18, 6
    .byte 52, 76, 70, 44, 50, 68, 51, 75, 69, 25, 17, 73, 23, 61, 35, 79
    .byte 47, 59, 65, 53, 71, 77, 24, 72, 8, 60, 20, 56, 80, 26, 78, 74
    .byte 62
aac_hcb_5_cnt:
    .byte 1, 0, 0, 4, 4, 0, 4, 12, 12, 12, 18, 10, 4
aac_hcb_5_sym:
    .byte 40, 31, 49, 41, 39, 48, 32, 30, 50, 22, 42, 58, 38, 21, 59, 29
    .byte 51, 23, 57, 33, 47, 13, 67, 37, 43, 12, 52, 68, 28, 14, 66, 46
    .byte 34, 24, 60, 20, 56, 11, 65, 25, 55, 69, 61, 15, 19, 36, 4, 77
    .byte 76, 3, 44, 75, 27, 53, 35, 5, 45, 64, 10, 16, 26, 2, 78, 54
    .byte 62, 70, 6, 18, 74, 63, 1, 7, 71, 17, 79, 73, 9, 72, 8, 80
    .byte 0
aac_hcb_6_cnt:
    .byte 0, 0, 0, 9, 0, 16, 13, 8, 23, 8, 4
aac_hcb_6_sym:
    .byte 40, 49, 39, 41, 31, 50, 32, 48, 30, 57, 59, 23, 21, 22, 33, 58
    .byte 47, 51, 38, 29, 42, 56, 24, 20, 60, 14, 68, 66, 34, 12, 52, 46
    .byte 28, 67, 13, 37, 43, 69, 11, 25, 61, 65, 55, 19, 15, 70, 64, 10
    .byte 16, 45, 27, 77, 5, 3, 53, 75, 35, 36, 6, 2, 62, 18, 4, 78
    .byte 74, 26, 76, 54, 44, 9, 17, 63, 73, 71, 79, 7, 1, 80, 8, 0
    .byte 72
aac_hcb_7_cnt:
    .byte 1, 0, 2, 1, 0, 4, 5, 10, 14, 15, 8, 4
aac_hcb_7_sym:
    .byte 0, 8, 1, 9, 17, 10, 16, 2, 25, 11, 18, 24, 3, 19, 26, 12
    .byte 33, 13, 41, 27, 20, 4, 32, 34, 21, 42, 5, 49, 40, 14, 35, 29
    .byte 28, 43, 22, 50, 15, 30, 6, 48, 36, 57, 37, 58, 44, 51, 23, 59
    .byte 52, 45, 38, 31, 56, 7, 53, 46, 60, 39, 47, 61, 62, 54, 55, 63
aac_hcb_8_cnt:
    .byte 0, 0, 1, 5, 7, 10, 14, 15, 8, 4
aac_hcb_8_sym:
    .byte 9, 17, 8, 10, 1, 18, 0, 16, 2, 25, 11, 26, 19, 27, 33, 12
    .byte 34, 20, 24, 3, 35, 28, 42, 41, 21, 13, 43, 29, 36, 44, 4, 37
    .byte 32, 22, 50, 49, 14, 30, 51, 45, 40, 52, 5, 38, 57, 58, 23, 53
    .byte 59, 15, 46, 31, 54, 60, 48, 39, 6, 61, 62, 55, 47, 56, 7, 63
aac_hcb_9_cnt:
    .byte 1, 0, 2, 1, 0, 4, 3, 8, 11, 20, 31, 38, 32, 14, 4
aac_hcb_9_sym:
    .byte 0, 13, 1, 14, 27, 15, 26, 2, 40, 28, 16, 39, 3, 29, 41, 17
    .byte 53, 30, 18, 54, 42, 4, 52, 66, 31, 19, 43, 67, 79, 55, 5, 32
    .byte 65, 20, 44, 21, 105, 56, 68, 80, 92, 6, 106, 34, 45, 33, 57, 118
    .byte 22, 93, 78, 69, 81, 107, 7, 119, 47, 58, 46, 8, 131, 82, 35, 70
    .byte 104, 91, 94, 132, 120, 108, 23, 95, 83, 71, 60, 59, 48, 144, 73, 117
    .byte 109, 133, 36, 9, 145, 121, 84, 157, 61, 110, 24, 122, 134, 72, 96, 37
    .byte 25, 158, 146, 49, 74, 85, 111, 147, 10, 97, 159, 130, 135, 62, 86, 38
    .byte 123, 124, 63, 143, 87, 50, 75, 112, 99, 161, 51, 148, 98, 160, 149, 136
    .byte 64, 100, 76, 11, 162, 88, 156, 137, 77, 101, 125, 12, 150, 113, 126, 138
    .byte 102, 163, 89, 115, 151, 103, 90, 114, 139, 116, 127, 128, 129, 141, 165, 140
    .byte 152, 164, 153, 166, 167, 142, 154, 155, 168
aac_hcb_10_cnt:
    .byte 0, 0, 0, 3, 8, 14, 17, 25, 31, 41, 22, 8
aac_hcb_10_sym:
    .byte 14, 15, 27, 28, 13, 1, 16, 41, 40, 29, 42, 26, 2, 30, 54, 17
    .byte 53, 0, 55, 43, 39, 3, 56, 31, 67, 18, 66, 68, 44, 69, 57, 80
    .byte 32, 81, 52, 79, 4, 19, 45, 70, 82, 58, 83, 93, 46, 33, 71, 106
    .byte 94, 65, 92, 5, 105, 20, 107, 95, 59, 34, 84, 96, 21, 47, 108, 60
    .byte 72, 109, 73, 97, 85, 119, 78, 86, 120, 48, 118, 35, 6, 110, 121, 61
    .byte 132, 22, 98, 111, 122, 99, 133, 74, 134, 36, 131, 49, 123, 87, 104, 62
    .byte 91, 145, 100, 146, 136, 23, 144, 124, 7, 112, 135, 50, 75, 113, 148, 8
    .byte 147, 37, 101, 88, 137, 63, 24, 158, 125, 159, 149, 76, 160, 150, 161, 51
    .byte 89, 117, 138, 130, 157, 9, 64, 126, 162, 38, 114, 127, 25, 151, 163, 102
    .byte 77, 90, 139, 115, 164, 10, 103, 143, 140, 152, 153, 11, 154, 128, 141, 156
    .byte 116, 165, 142, 129, 155, 167, 12, 166, 168
aac_hcb_11_cnt:
    .byte 0, 0, 0, 2, 6, 7, 16, 59, 55, 95, 43, 6
.balign 2
aac_hcb_11_sym:
    .hword 0, 18, 288, 17, 1, 35, 19, 36, 20, 52, 53, 34, 37, 2, 54, 69
    .hword 21, 70, 38, 71, 55, 51, 3, 86, 87, 39, 72, 22, 88, 56, 89, 73
    .hword 104, 40, 103, 105, 57, 23, 84, 67, 277, 275, 276, 106, 278, 68, 74, 4
    .hword 50, 90, 101, 279, 274, 280, 41, 121, 58, 107, 91, 118, 282, 122, 120, 281
    .hword 135, 33, 24, 75, 283, 123, 284, 152, 273, 108, 169, 42, 92, 186, 285, 139
    .hword 138, 59, 85, 286, 203, 124, 76, 109, 125, 5, 140, 287, 220, 25, 137, 254
    .hword 93, 237, 60, 141, 126, 43, 142, 155, 156, 271, 77, 110, 102, 157, 94, 143
    .hword 127, 26, 173, 6, 172, 154, 158, 78, 44, 159, 61, 111, 174, 144, 175, 160
    .hword 190, 27, 119, 176, 128, 62, 95, 171, 79, 189, 223, 112, 224, 45, 272, 96
    .hword 192, 191, 161, 129, 145, 16, 81, 7, 64, 193, 222, 225, 207, 47, 226, 146
    .hword 113, 178, 177, 240, 208, 28, 80, 188, 63, 30, 206, 130, 65, 97, 98, 242
    .hword 82, 194, 241, 209, 227, 210, 136, 195, 46, 162, 243, 115, 180, 257, 147, 163
    .hword 244, 179, 99, 196, 239, 48, 114, 29, 229, 8, 228, 131, 211, 132, 258, 205
    .hword 116, 49, 260, 259, 31, 164, 83, 245, 149, 230, 148, 100, 66, 181, 197, 212
    .hword 261, 262, 150, 256, 133, 153, 9, 166, 165, 213, 246, 183, 247, 214, 117, 134
    .hword 167, 263, 198, 201, 32, 182, 184, 232, 231, 200, 199, 151, 249, 233, 217, 264
    .hword 248, 170, 215, 168, 10, 216, 187, 218, 185, 234, 13, 250, 265, 266, 202, 251
    .hword 221, 11, 235, 267, 268, 219, 238, 252, 236, 204, 253, 14, 12, 269, 255, 15
    .hword 270
aac_swb_offset_1024_96:
    .byte 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8
    .byte 8, 8, 8, 12, 12, 12, 12, 12, 16, 16, 24, 28, 36, 44, 64, 64
    .byte 64, 64, 64, 64, 64, 64, 64, 64, 64
aac_swb_offset_1024_64:
    .byte 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8
    .byte 8, 8, 12, 12, 12, 16, 16, 16, 20, 24, 24, 28, 36, 40, 40, 40
    .byte 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40
aac_swb_offset_1024_48:
    .byte 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 8, 8, 8
    .byte 8, 12, 12, 12, 12, 16, 16, 20, 20, 24, 24, 28, 28, 32, 32, 32
    .byte 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32
    .byte 96
aac_swb_offset_1024_32:
    .byte 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 8, 8, 8
    .byte 8, 12, 12, 12, 12, 16, 16, 20, 20, 24, 24, 28, 28, 32, 32, 32
    .byte 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32
    .byte 32, 32, 32
aac_swb_offset_1024_24:
    .byte 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 8, 8
    .byte 8, 8, 8, 8, 8, 12, 12, 12, 12, 16, 16, 16, 20, 20, 24, 24
    .byte 28, 28, 32, 36, 36, 40, 44, 48, 52, 52, 64, 64, 64, 64, 64
aac_swb_offset_1024_16:
    .byte 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 12, 12, 12, 12, 12
    .byte 12, 12, 12, 12, 16, 16, 16, 16, 20, 20, 20, 24, 24, 28, 28, 32
    .byte 36, 40, 40, 44, 48, 52, 56, 60, 64, 64, 64
aac_swb_offset_1024_8:
    .byte 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 16, 16, 16
    .byte 16, 16, 16, 16, 20, 20, 20, 20, 24, 24, 24, 28, 28, 32, 36, 36
    .byte 40, 44, 48, 52, 56, 60, 64, 80
aac_swb_offset_128_96:
    .byte 4, 4, 4, 4, 4, 4, 8, 8, 8, 16, 28, 36
aac_swb_offset_128_48:
    .byte 4, 4, 4, 4, 4, 8, 8, 8, 12, 12, 12, 16, 16, 16
aac_swb_offset_128_24:
    .byte 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 12, 12, 16, 16, 20
aac_swb_offset_128_16:
    .byte 4, 4, 4, 4, 4, 4, 4, 4, 8, 8, 12, 12, 16, 20, 20
aac_swb_offset_128_8:
    .byte 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 8, 12, 16, 20, 20

.section .text, "ax", %progbits
.balign 16

.global aac_ctx_new
.global aac_ctx_free
.global aac_init_asc
.global aac_decode_frame
.global aac_decode_adts
.global aac_get_info

// ============================================================================
// SSE2 Double-Precision Math Primitives (sin, cos, I0, pow43, pow2_qtr)
// Zero x87, zero lookup tables in .rodata, 100% cross-platform ABI-safe.
// ============================================================================

// Internal: aac_sincos_f64(xmm0=theta) -> xmm0=sin(theta), xmm1=cos(theta)
// Reduces theta to [-pi, pi] then [-pi/2, pi/2] and evaluates degree-11/12 Taylor.
aac_sincos_f64:
// k = round(theta / (2*pi))
    mov v2.d[0], v0.d[0]
    adrp x16, aac_f64_inv_2pi
    ldr d16, [x16, :lo12:aac_f64_inv_2pi]
    fmul d2, d2, d16
    fmov x12, d2
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtns x8, d2
    tbnz w12, #31, .Lt1
    mov x8, #0x8000000000000000
.Lt1:
    scvtf d2, x8
    adrp x16, aac_f64_2pi
    ldr d16, [x16, :lo12:aac_f64_2pi]
    fmul d2, d2, d16
    fsub d0, d0, d2    // theta in [-pi, pi]

// Track sign flip for cos if |theta| > pi/2
    mov w8, #0    // cos_neg = 0
    mov v2.d[0], v0.d[0]
    adrp x16, aac_f64_abs_mask
    ldr q16, [x16, :lo12:aac_f64_abs_mask]
    and v2.16b, v2.16b, v16.16b
    adrp x16, aac_f64_half_pi
    ldr d16, [x16, :lo12:aac_f64_half_pi]
    fcmp d2, d16
    b.le aac_sincos_f64.in_range
    mov w8, #1    // cos_neg = 1
// If theta > 0: theta = pi - theta; else theta = -pi - theta
    movi v3.2d, #0
    fcmp d0, d3
    b.lt aac_sincos_f64.neg_quad
    adrp x16, aac_f64_pi
    ldr d3, [x16, :lo12:aac_f64_pi]
    fsub d3, d3, d0
    mov v0.d[0], v3.d[0]
    b aac_sincos_f64.in_range
aac_sincos_f64.neg_quad:
    adrp x16, aac_f64_pi
    ldr d3, [x16, :lo12:aac_f64_pi]
    adrp x16, aac_f64_neg_mask
    ldr q16, [x16, :lo12:aac_f64_neg_mask]
    eor v3.16b, v3.16b, v16.16b
    fsub d3, d3, d0
    mov v0.d[0], v3.d[0]

aac_sincos_f64.in_range:
// x2 = x * x
    mov v2.d[0], v0.d[0]
    fmul d2, d2, d0

// sin(x) = x * (1 + x2*(c3 + x2*(c5 + x2*(c7 + x2*(c9 + x2*c11)))))
    adrp x16, aac_f64_sin_c11
    ldr d3, [x16, :lo12:aac_f64_sin_c11]
    fmul d3, d3, d2
    adrp x16, aac_f64_sin_c9
    ldr d16, [x16, :lo12:aac_f64_sin_c9]
    fadd d3, d3, d16
    fmul d3, d3, d2
    adrp x16, aac_f64_sin_c7
    ldr d16, [x16, :lo12:aac_f64_sin_c7]
    fadd d3, d3, d16
    fmul d3, d3, d2
    adrp x16, aac_f64_sin_c5
    ldr d16, [x16, :lo12:aac_f64_sin_c5]
    fadd d3, d3, d16
    fmul d3, d3, d2
    adrp x16, aac_f64_sin_c3
    ldr d16, [x16, :lo12:aac_f64_sin_c3]
    fadd d3, d3, d16
    fmul d3, d3, d2
    adrp x16, aac_f64_one
    ldr d16, [x16, :lo12:aac_f64_one]
    fadd d3, d3, d16
    fmul d3, d3, d0    // xmm3 = sin(theta)

// cos(x) = 1 + x2*(c2 + x2*(c4 + x2*(c6 + x2*(c8 + x2*(c10 + x2*c12)))))
    adrp x16, aac_f64_cos_c12
    ldr d1, [x16, :lo12:aac_f64_cos_c12]
    fmul d1, d1, d2
    adrp x16, aac_f64_cos_c10
    ldr d16, [x16, :lo12:aac_f64_cos_c10]
    fadd d1, d1, d16
    fmul d1, d1, d2
    adrp x16, aac_f64_cos_c8
    ldr d16, [x16, :lo12:aac_f64_cos_c8]
    fadd d1, d1, d16
    fmul d1, d1, d2
    adrp x16, aac_f64_cos_c6
    ldr d16, [x16, :lo12:aac_f64_cos_c6]
    fadd d1, d1, d16
    fmul d1, d1, d2
    adrp x16, aac_f64_cos_c4
    ldr d16, [x16, :lo12:aac_f64_cos_c4]
    fadd d1, d1, d16
    fmul d1, d1, d2
    adrp x16, aac_f64_cos_c2
    ldr d16, [x16, :lo12:aac_f64_cos_c2]
    fadd d1, d1, d16
    fmul d1, d1, d2
    adrp x16, aac_f64_one
    ldr d16, [x16, :lo12:aac_f64_one]
    fadd d1, d1, d16
    cbz w8, aac_sincos_f64.done
    adrp x16, aac_f64_neg_mask
    ldr q16, [x16, :lo12:aac_f64_neg_mask]
    eor v1.16b, v1.16b, v16.16b
aac_sincos_f64.done:
    mov v0.d[0], v3.d[0]
    return

// Internal: aac_bessel_i0(xmm0=x) -> xmm0=I0(x)
aac_bessel_i0:
    adrp x16, aac_f64_half
    ldr d16, [x16, :lo12:aac_f64_half]
    fmul d0, d0, d16
    fmul d0, d0, d0    // xh2 = (x/2)^2
    adrp x16, aac_f64_one    // sum = 1.0
    ldr d1, [x16, :lo12:aac_f64_one]
    mov v2.d[0], v1.d[0]    // term = 1.0
    mov w3, #1
aac_bessel_i0.loop:
    cmp w3, #25
    b.hs aac_bessel_i0.done
    scvtf d3, w3
    fmul d3, d3, d3    // k*k
    fmul d2, d2, d0
    fdiv d2, d2, d3
    fadd d1, d1, d2
    add w3, w3, #1
    b aac_bessel_i0.loop
aac_bessel_i0.done:
    mov v0.d[0], v1.d[0]
    return

// Internal: aac_pow43_f32(edi=abs_x [>=0]) -> xmm0 (float32 x^(4/3))
// Computes x * cbrt(x) via IEEE-754 seed + 6 Newton-Raphson iterations in f64.
aac_pow43_f32:
    cbnz w0, aac_pow43_f32.nz
    movi v0.2d, #0
    return
aac_pow43_f32.nz:
    scvtf d1, w0    // x (double)
// Seed cbrt(x) from IEEE-754 double exponent
    fmov x8, d1
    mov x2, x8
    lsr x2, x2, #52
    sub w2, w2, #1023    // unbiased exp
// exp_cbrt = floor(exp / 3)
    mov w8, w2
    asr w2, w8, #31
    mov w3, #3
    mov w15, w3
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w8, w8, #1023
    lsl x8, x8, #52
    fmov d0, x8    // initial guess y ~ 2^(exp/3)
    adrp x16, aac_f64_two
    ldr d3, [x16, :lo12:aac_f64_two]
    adrp x16, aac_f64_three
    ldr d4, [x16, :lo12:aac_f64_three]
    mov w3, #6
aac_pow43_f32.nr:
    mov v2.d[0], v0.d[0]
    fmul d2, d2, d0    // y^2
    mov v5.d[0], v1.d[0]
    fdiv d5, d5, d2    // x / y^2
    fmul d0, d0, d3    // 2*y
    fadd d0, d0, d5    // 2*y + x/y^2
    fdiv d0, d0, d4    // y = (2*y + x/y^2) / 3
    subs w3, w3, #1
    b.ne aac_pow43_f32.nr
    fmul d0, d0, d1    // x * cbrt(x) = x^(4/3)
    fcvt s0, d0
    return

// Internal: aac_pow2_qtr_f32(edi=qtr_exp [signed int]) -> xmm0 (float32 2^(qtr_exp/4))
aac_pow2_qtr_f32:
// Clamp exponent to safe IEEE-754 range [-400, 400]
    cmn w0, #400
    b.ge aac_pow2_qtr_f32.lo_ok
    mov w0, #-400
aac_pow2_qtr_f32.lo_ok:
    cmp w0, #400
    b.le aac_pow2_qtr_f32.hi_ok
    mov w0, #400
aac_pow2_qtr_f32.hi_ok:
    mov w8, w0
    asr w8, w8, #2    // q = floor(edi / 4) (arithmetic shift floors!)
    and w0, w0, #0x3    // r = edi & 3 in {0, 1, 2, 3}
    adrp x4, aac_f64_pow2_frac
    add x4, x4, :lo12:aac_f64_pow2_frac
    ldr d0, [x4, x0, lsl #3]
// Multiply by 2^q by adding (q << 52) to double bits
    sxtw x8, w8
    lsl x8, x8, #52
    fmov x2, d0
    add x2, x2, x8
    fmov d0, x2
    fcvt s0, d0
    return

// ============================================================================
// Bitstream Reader (rdi=ctx)
// ============================================================================
aac_bs_init:
// rdi=ctx, rsi=ptr, edx=len_bytes
    str x1, [x0, #16]    // mov [rdi + AC_BS_PTR], rsi
    str w2, [x0, #24]    // mov [rdi + AC_BS_LEN], edx
    str wzr, [x0, #28]    // mov dword [rdi + AC_BS_BITPOS], 0
    lsl w2, w2, #3
    str w2, [x0, #32]    // mov [rdi + AC_BS_BITLEN], edx
    str wzr, [x0, #36]    // mov dword [rdi + AC_BS_EOF], 0
    return

// Internal: aac_read_bits(rdi=ctx, esi=n [0..24]) -> eax
aac_read_bits:
    cmp w1, #0
    b.le aac_read_bits.ret0
    ldr w3, [x0, #28]    // mov ecx, [rdi + AC_BS_BITPOS]
    add w4, w3, w1
    ldr w15, [x0, #32]    // cmp r8d, [rdi + AC_BS_BITLEN]
    cmp w4, w15
    b.hi aac_read_bits.eof
    str w4, [x0, #28]    // mov [rdi + AC_BS_BITPOS], r8d
    ldr x5, [x0, #16]    // mov r9, [rdi + AC_BS_PTR]
    ldr w9, [x0, #24]    // mov r10d, [rdi + AC_BS_LEN]
    mov w8, w3
    lsr w8, w8, #3    // byte_idx
    and w3, w3, #0x7    // bit_off
// Safely assemble up to 4 big-endian bytes without reading past AC_BS_LEN
    mov w10, #0
    mov w2, #0
aac_read_bits.b_loop:
    cmp w2, #4
    b.hs aac_read_bits.extract
    lsl w10, w10, #8
    add w4, w8, w2
    cmp w4, w9
    b.hs aac_read_bits.b_next
    ldrb w4, [x5, x4]
    orr w10, w10, w4
aac_read_bits.b_next:
    add w2, w2, #1
    b aac_read_bits.b_loop
aac_read_bits.extract:
    lsl w10, w10, w3
    mov w3, #32
    sub w3, w3, w1
    lsr w10, w10, w3
    mov w8, w10
    return
aac_read_bits.eof:
    ldr w8, [x0, #32]    // mov eax, [rdi + AC_BS_BITLEN]
    str w8, [x0, #28]    // mov [rdi + AC_BS_BITPOS], eax
    mov w14, #1    // mov dword [rdi + AC_BS_EOF], 1
    str w14, [x0, #36]
aac_read_bits.ret0:
    mov w8, #0
    return

// Internal: aac_read_bit(rdi=ctx) -> eax (0 or 1)
aac_read_bit:
    ldr w3, [x0, #28]    // mov ecx, [rdi + AC_BS_BITPOS]
    ldr w15, [x0, #32]    // cmp ecx, [rdi + AC_BS_BITLEN]
    cmp w3, w15
    b.hs aac_read_bit.eof
    add w8, w3, #1
    str w8, [x0, #28]    // mov [rdi + AC_BS_BITPOS], eax
    ldr x4, [x0, #16]    // mov r8, [rdi + AC_BS_PTR]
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
aac_read_bit.eof:
    mov w14, #1    // mov dword [rdi + AC_BS_EOF], 1
    str w14, [x0, #36]
    mov w8, #0
    return

// Internal: aac_huff_decode(rdi=ctx, esi=cb [0=SF, 1..11=spectral]) -> eax (symbol or -1)
// Exact canonical Huffman decoder over compact ISO/IEC 14496-3 tables.
aac_huff_decode:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // ctx
    mov w21, w1    // cb

    adrp x4, aac_hcb_base
    add x4, x4, :lo12:aac_hcb_base
    adrp x5, aac_hcb_cnt_off
    add x5, x5, :lo12:aac_hcb_cnt_off
    ldr w8, [x5, x21, lsl #2]
    add x22, x4, x8    // cnt_ptr
    adrp x5, aac_hcb_sym_off
    add x5, x5, :lo12:aac_hcb_sym_off
    ldr w8, [x5, x21, lsl #2]
    add x23, x4, x8    // sym_ptr
    adrp x5, aac_hcb_maxlen
    add x5, x5, :lo12:aac_hcb_maxlen
    ldrb w24, [x5, x21]    // max_len

    mov w4, #0    // code = 0
    mov w5, #0    // first = 0
    mov w9, #0    // idx = 0
    mov w10, #0    // len_idx = 0..max_len-1
aac_huff_decode.loop:
    cmp w10, w24
    b.hs aac_huff_decode.fail
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    mov x0, x19
    call aac_read_bit
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    // cmp dword [rbx + AC_BS_EOF], 0
    ldr w14, [x19, #36]
    cbnz w14, aac_huff_decode.fail
    lsl w4, w4, #1
    orr w4, w4, w8    // code = (code << 1) | bit
    ldrb w3, [x22, x10]    // cnt = counts[len]
    mov w2, w4
    sub w2, w2, w5    // code - first
    cmp w2, w3
    b.lo aac_huff_decode.found
    add w9, w9, w3    // idx += cnt
    add w5, w5, w3
    lsl w5, w5, #1    // first = (first + cnt) << 1
    add w10, w10, #1
    b aac_huff_decode.loop

aac_huff_decode.found:
    add w9, w9, w2
    cmp w21, #11
    b.eq aac_huff_decode.sym16
    ldrb w8, [x23, x9]
    b aac_huff_decode.done
aac_huff_decode.sym16:
    ldrh w8, [x23, x9, lsl #1]
    b aac_huff_decode.done
aac_huff_decode.fail:
    mov w8, #-1
aac_huff_decode.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Runtime DSP Table Initialization (Windows, IMDCT Twiddles, FFT, pow43)
// ============================================================================

// Internal: aac_build_kbd(rdi=dst_f32, esi=half_n, xmm0=alpha_f64)
aac_build_kbd:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
// [rsp+0]  = alpha*pi (f64)
// [rsp+8]  = half_n_f64 (f64)
// [rsp+16] = sum (f64)
    mov x19, x0    // dst_f32
    mov w21, w1    // half_n
    adrp x16, aac_f64_pi
    ldr d16, [x16, :lo12:aac_f64_pi]
    fmul d0, d0, d16
    str d0, [x28]
    scvtf d1, w21
    str d1, [x28, #8]
    movi v2.2d, #0
    str d2, [x28, #16]    // sum = 0

    mov w22, #0    // j = 0..half_n
aac_build_kbd.loop1:
    cmp w22, w21
    b.hi aac_build_kbd.norm
// t = 2.0 * j / half_n - 1.0
    scvtf d0, w22
    fadd d0, d0, d0
    ldr d16, [x28, #8]
    fdiv d0, d0, d16
    adrp x16, aac_f64_one
    ldr d16, [x16, :lo12:aac_f64_one]
    fsub d0, d0, d16
    fmul d0, d0, d0
    adrp x16, aac_f64_one
    ldr d1, [x16, :lo12:aac_f64_one]
    fsub d1, d1, d0
    movi v2.2d, #0
    fcmgt d17, d1, d2
    bsl v17.8b, v1.8b, v2.8b
    fmov d1, d17
    fsqrt d0, d1
    ldr d16, [x28]    // pi * alpha * sqrt(max(0, 1 - t^2))
    fmul d0, d0, d16
    call aac_bessel_i0
    ldr d16, [x28, #16]
    fadd d0, d0, d16
    str d0, [x28, #16]
    cmp w22, w21
    b.hs aac_build_kbd.l1_next
    fcvt s1, d0
    str s1, [x19, x22, lsl #2]    // store partial sum s[j]
aac_build_kbd.l1_next:
    add w22, w22, #1
    b aac_build_kbd.loop1

aac_build_kbd.norm:
    ldr d2, [x28, #16]    // denom = s[half_n]
    mov w22, #0
aac_build_kbd.loop2:
    cmp w22, w21
    b.hs aac_build_kbd.done
    ldr s16, [x19, x22, lsl #2]
    fcvt d0, s16
    fdiv d0, d0, d2
    fsqrt d0, d0
    fcvt s0, d0
    str s0, [x19, x22, lsl #2]
    add w22, w22, #1
    b aac_build_kbd.loop2
aac_build_kbd.done:
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: aac_init_tables(rdi=ctx)
aac_init_tables:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    ldr w14, [x19, #160]    // cmp dword [rbx + AC_TABLES_READY], 1
    cmp w14, #1
    b.eq aac_init_tables.done

// 1. Long sine window (1024): sin(pi/2048 * (n + 0.5))
    mov w21, #0
aac_init_tables.lsin:
    cmp w21, #1024
    b.hs aac_init_tables.ssin_init
    scvtf d0, w21
    adrp x16, aac_f64_half
    ldr d16, [x16, :lo12:aac_f64_half]
    fadd d0, d0, d16
    adrp x16, aac_f64_pi
    ldr d16, [x16, :lo12:aac_f64_pi]
    fmul d0, d0, d16
    mov w8, #2048
    scvtf d1, w8
    fdiv d0, d0, d1
    call aac_sincos_f64
    fcvt s0, d0
    add x16, x19, x21, lsl #2    // movss [rbx + AC_WIN_LSIN + r12*4], xmm0
    add x16, x16, #45056
    str s0, [x16, #0]
    add w21, w21, #1
    b aac_init_tables.lsin

aac_init_tables.ssin_init:
// 2. Short sine window (128): sin(pi/256 * (n + 0.5))
    mov w21, #0
aac_init_tables.ssin:
    cmp w21, #128
    b.hs aac_init_tables.kbd_init
    scvtf d0, w21
    adrp x16, aac_f64_half
    ldr d16, [x16, :lo12:aac_f64_half]
    fadd d0, d0, d16
    adrp x16, aac_f64_pi
    ldr d16, [x16, :lo12:aac_f64_pi]
    fmul d0, d0, d16
    mov w8, #256
    scvtf d1, w8
    fdiv d0, d0, d1
    call aac_sincos_f64
    fcvt s0, d0
    add x16, x19, x21, lsl #2    // movss [rbx + AC_WIN_SSIN + r12*4], xmm0
    add x16, x16, #53248
    str s0, [x16, #0]
    add w21, w21, #1
    b aac_init_tables.ssin

aac_init_tables.kbd_init:
// 3. KBD windows (long alpha=4.0, short alpha=6.0)
    add x0, x19, #49152    // lea rdi, [rbx + AC_WIN_LKBD]
    mov w1, #1024
    adrp x16, aac_f64_four
    ldr d0, [x16, :lo12:aac_f64_four]
    call aac_build_kbd

    add x0, x19, #53248    // lea rdi, [rbx + AC_WIN_SKBD]
    add x0, x0, #512
    mov w1, #128
    adrp x16, aac_f64_six
    ldr d0, [x16, :lo12:aac_f64_six]
    call aac_build_kbd

// 4. IMDCT long twiddles (512): cos/sin(2*pi*(k + 0.125)/2048)
    mov w21, #0
aac_init_tables.tw_l:
    cmp w21, #512
    b.hs aac_init_tables.tw_s_init
    scvtf d0, w21
    adrp x16, aac_f64_eighth
    ldr d16, [x16, :lo12:aac_f64_eighth]
    fadd d0, d0, d16
    adrp x16, aac_f64_2pi
    ldr d16, [x16, :lo12:aac_f64_2pi]
    fmul d0, d0, d16
    mov w8, #2048
    scvtf d1, w8
    fdiv d0, d0, d1
    call aac_sincos_f64
    fcvt s0, d0
    fcvt s1, d1
    add x16, x19, x21, lsl #2    // movss [rbx + AC_TWID_L_SIN + r12*4], xmm0
    add x16, x16, #53248
    str s0, [x16, #3072]
    add x16, x19, x21, lsl #2    // movss [rbx + AC_TWID_L_COS + r12*4], xmm1
    add x16, x16, #53248
    str s1, [x16, #1024]
    add w21, w21, #1
    b aac_init_tables.tw_l

aac_init_tables.tw_s_init:
// 5. IMDCT short twiddles (64): cos/sin(2*pi*(k + 0.125)/256)
    mov w21, #0
aac_init_tables.tw_s:
    cmp w21, #64
    b.hs aac_init_tables.fft_tw_init
    scvtf d0, w21
    adrp x16, aac_f64_eighth
    ldr d16, [x16, :lo12:aac_f64_eighth]
    fadd d0, d0, d16
    adrp x16, aac_f64_2pi
    ldr d16, [x16, :lo12:aac_f64_2pi]
    fmul d0, d0, d16
    mov w8, #256
    scvtf d1, w8
    fdiv d0, d0, d1
    call aac_sincos_f64
    fcvt s0, d0
    fcvt s1, d1
    add x16, x19, x21, lsl #2    // movss [rbx + AC_TWID_S_SIN + r12*4], xmm0
    add x16, x16, #57344
    str s0, [x16, #1280]
    add x16, x19, x21, lsl #2    // movss [rbx + AC_TWID_S_COS + r12*4], xmm1
    add x16, x16, #57344
    str s1, [x16, #1024]
    add w21, w21, #1
    b aac_init_tables.tw_s

aac_init_tables.fft_tw_init:
// 6. FFT twiddles (256): cos/sin(-2*pi*k/512)
    mov w21, #0
aac_init_tables.fft_tw:
    cmp w21, #256
    b.hs aac_init_tables.pow43_init
    scvtf d0, w21
    adrp x16, aac_f64_2pi
    ldr d16, [x16, :lo12:aac_f64_2pi]
    fmul d0, d0, d16
    mov w8, #512
    scvtf d1, w8
    fdiv d0, d0, d1
    adrp x16, aac_f64_neg_mask
    ldr q16, [x16, :lo12:aac_f64_neg_mask]
    eor v0.16b, v0.16b, v16.16b
    call aac_sincos_f64
    fcvt s0, d0
    fcvt s1, d1
    add x16, x19, x21, lsl #2    // movss [rbx + AC_FFT_SIN + r12*4], xmm0
    add x16, x16, #57344
    str s0, [x16, #2560]
    add x16, x19, x21, lsl #2    // movss [rbx + AC_FFT_COS + r12*4], xmm1
    add x16, x16, #57344
    str s1, [x16, #1536]
    add w21, w21, #1
    b aac_init_tables.fft_tw

aac_init_tables.pow43_init:
// 7. pow43_tbl[0..255]
    mov w21, #0
aac_init_tables.p43:
    cmp w21, #256
    b.hs aac_init_tables.mark_ready
    mov w0, w21
    call aac_pow43_f32
    add x16, x19, x21, lsl #2    // movss [rbx + AC_POW43_TBL + r12*4], xmm0
    add x16, x16, #57344
    str s0, [x16, #3584]
    add w21, w21, #1
    b aac_init_tables.p43

aac_init_tables.mark_ready:
    mov w14, #1    // mov dword [rbx + AC_TABLES_READY], 1
    str w14, [x19, #160]
aac_init_tables.done:
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Context Allocation & AudioSpecificConfig Initialization
// ============================================================================

// aac_ctx_new() -> rax (ctx_ptr or 0)
aac_ctx_new:
    str x19, [x28, #-8]!
    mov w0, #0x10000    // mov edi, AAC_CTX_SIZE
    call mem_alloc_pages
    cbz x8, aac_ctx_new.done
    mov x19, x8
    movz w14, #0x4332    // mov dword [rbx + AC_MAGIC], AAC_MAGIC_VAL
    movk w14, #0x4141, lsl #16
    str w14, [x19]
    movz w14, #0x3d4c    // mov dword [rbx + AC_PRNG], 0x1F2E3D4C
    movk w14, #0x1f2e, lsl #16
    str w14, [x19, #76]
    mov x0, x19
    call aac_init_tables
    mov x8, x19
aac_ctx_new.done:
    ldr x19, [x28], #8
    return

// aac_ctx_free(rdi=ctx_ptr)
aac_ctx_free:
    cbz x0, aac_ctx_free.done
    mov w1, #0x10000    // mov esi, AAC_CTX_SIZE
    b mem_free_pages
aac_ctx_free.done:
    return

// Internal: aac_resolve_ctx(rdi=ctx_ptr) -> rax (valid ctx_ptr or 0)
aac_resolve_ctx:
    cbnz x0, aac_resolve_ctx.check_init
    adrp x16, g_aac_default_ctx
    ldr x8, [x16, :lo12:g_aac_default_ctx]
    cbnz x8, aac_resolve_ctx.ret
    call aac_ctx_new
    adrp x16, g_aac_default_ctx
    str x8, [x16, :lo12:g_aac_default_ctx]
    return
aac_resolve_ctx.check_init:
    ldr w14, [x0]    // cmp dword [rdi + AC_MAGIC], AAC_MAGIC_VAL
    movz w13, #0x4332
    movk w13, #0x4141, lsl #16
    cmp w14, w13
    b.eq aac_resolve_ctx.ret_rdi
    str x0, [x28, #-8]!
    mov w1, #0x10000    // mov esi, AAC_CTX_SIZE
    call mem_zero
    ldr x0, [x28], #8
    movz w14, #0x4332    // mov dword [rdi + AC_MAGIC], AAC_MAGIC_VAL
    movk w14, #0x4141, lsl #16
    str w14, [x0]
    movz w14, #0x3d4c    // mov dword [rdi + AC_PRNG], 0x1F2E3D4C
    movk w14, #0x1f2e, lsl #16
    str w14, [x0, #76]
    str x0, [x28, #-8]!
    call aac_init_tables
    ldr x8, [x28], #8
    return
aac_resolve_ctx.ret_rdi:
    mov x8, x0
aac_resolve_ctx.ret:
    return

// Internal: aac_setup_swb(rdi=ctx, esi=sfi [0..12])
aac_setup_swb:
    str w1, [x0, #8]    // mov [rdi + AC_SFI], esi
    adrp x4, aac_sample_rates
    add x4, x4, :lo12:aac_sample_rates
    ldr w8, [x4, x1, lsl #2]
    str w8, [x0, #4]    // mov [rdi + AC_SAMPLE_RATE], eax
    adrp x4, aac_tns_max_1024
    add x4, x4, :lo12:aac_tns_max_1024
    ldrb w8, [x4, x1]
    str w8, [x0, #56]    // mov [rdi + AC_TNS_MAX_L], eax
    adrp x4, aac_tns_max_128
    add x4, x4, :lo12:aac_tns_max_128
    ldrb w8, [x4, x1]
    str w8, [x0, #60]    // mov [rdi + AC_TNS_MAX_S], eax

// Build cumulative long SWB offsets
    adrp x4, aac_sfi_to_swbl
    add x4, x4, :lo12:aac_sfi_to_swbl
    ldrb w3, [x4, x1]
    adrp x4, aac_swbl_cnt
    add x4, x4, :lo12:aac_swbl_cnt
    ldrb w5, [x4, x3]
    str w5, [x0, #48]    // mov [rdi + AC_NUM_SWB_L], r9d
    adrp x4, aac_swbl_off
    add x4, x4, :lo12:aac_swbl_off
    ldr w8, [x4, x3, lsl #2]
    adrp x9, aac_hcb_base
    add x9, x9, :lo12:aac_hcb_base
    add x9, x9, x8
    mov w2, #0    // sum = 0
    mov w3, #0
    strh wzr, [x0, #256]    // mov word [rdi + AC_SWB_LONG], 0
aac_setup_swb.sl:
    cmp w3, w5
    b.hs aac_setup_swb.short_swb
    ldrb w8, [x9, x3]
    add w2, w2, w8
    add x16, x0, x3, lsl #1    // mov [rdi + AC_SWB_LONG + rcx*2 + 2], dx
    strh w2, [x16, #258]
    add w3, w3, #1
    b aac_setup_swb.sl

aac_setup_swb.short_swb:
    adrp x4, aac_sfi_to_swbs
    add x4, x4, :lo12:aac_sfi_to_swbs
    ldrb w3, [x4, x1]
    adrp x4, aac_swbs_cnt
    add x4, x4, :lo12:aac_swbs_cnt
    ldrb w5, [x4, x3]
    str w5, [x0, #52]    // mov [rdi + AC_NUM_SWB_S], r9d
    adrp x4, aac_swbs_off
    add x4, x4, :lo12:aac_swbs_off
    ldr w8, [x4, x3, lsl #2]
    adrp x9, aac_hcb_base
    add x9, x9, :lo12:aac_hcb_base
    add x9, x9, x8
    mov w2, #0
    mov w3, #0
    strh wzr, [x0, #384]    // mov word [rdi + AC_SWB_SHORT], 0
aac_setup_swb.ss:
    cmp w3, w5
    b.hs aac_setup_swb.done
    ldrb w8, [x9, x3]
    add w2, w2, w8
    add x16, x0, x3, lsl #1    // mov [rdi + AC_SWB_SHORT + rcx*2 + 2], dx
    strh w2, [x16, #386]
    add w3, w3, #1
    b aac_setup_swb.ss
aac_setup_swb.done:
    return

// ============================================================================
// aac_init_asc(rdi=ctx_ptr, rsi=asc_ptr, edx=asc_len) -> eax (0 ok, -1 err)
// Parses ISO/IEC 14496-3 AudioSpecificConfig (e.g. 2-byte 0x11 0x90 / 0x12 0x10).
// ============================================================================
aac_init_asc:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    cbz x1, aac_init_asc.fail
    cmp w2, #2
    b.lt aac_init_asc.fail
    mov x21, x1
    mov w22, w2
    call aac_resolve_ctx
    cbz x8, aac_init_asc.fail
    mov x19, x8

    mov x0, x19
    mov x1, x21
    mov w2, w22
    call aac_bs_init

// audioObjectType (5 bits; if 31 -> 32 + 6 bits)
    mov x0, x19
    mov w1, #5
    call aac_read_bits
    cmp w8, #31
    b.ne aac_init_asc.aot_ok
    mov x0, x19
    mov w1, #6
    call aac_read_bits
    add w8, w8, #32
aac_init_asc.aot_ok:
// Accept AAC-LC (2) and HE-AAC backward-compatible core (5, 29)
    cmp w8, #2
    b.eq aac_init_asc.aot_good
    cmp w8, #5
    b.eq aac_init_asc.aot_good
    cmp w8, #29
    b.ne aac_init_asc.fail
aac_init_asc.aot_good:
// samplingFrequencyIndex (4 bits)
    mov x0, x19
    mov w1, #4
    call aac_read_bits
    cmp w8, #15
    b.ne aac_init_asc.sfi_check
// Explicit 24-bit sample rate -> map to nearest sfi
    mov x0, x19
    mov w1, #24
    call aac_read_bits
    mov w21, w8    // explicit rate
    mov w3, #0
    adrp x4, aac_sample_rates
    add x4, x4, :lo12:aac_sample_rates
aac_init_asc.map_sr:
    cmp w3, #12
    b.hs aac_init_asc.sfi_found
    ldr w15, [x4, x3, lsl #2]
    cmp w21, w15
    b.hs aac_init_asc.sfi_found
    add w3, w3, #1
    b aac_init_asc.map_sr
aac_init_asc.sfi_found:
    mov w8, w3
    b aac_init_asc.sfi_set
aac_init_asc.sfi_check:
    cmp w8, #12
    b.hi aac_init_asc.fail
aac_init_asc.sfi_set:
    mov x0, x19
    mov w1, w8
    call aac_setup_swb

// channelConfiguration (4 bits)
    mov x0, x19
    mov w1, #4
    call aac_read_bits
    cmp w8, #1
    b.eq aac_init_asc.ch_ok
    cmp w8, #2
    b.eq aac_init_asc.ch_ok
// Clamp 0 or >2 to stereo (2) safely
    mov w8, #2
aac_init_asc.ch_ok:
    str w8, [x19, #12]    // mov [rbx + AC_CHANNELS], eax

// Zero overlap & previous window shape state
    add x0, x19, #16384    // lea rdi, [rbx + AC_OVERLAP0]
    mov w1, #8192
    call mem_zero
    str wzr, [x19, #40]    // mov dword [rbx + AC_PREV_SHP0], 0
    str wzr, [x19, #44]    // mov dword [rbx + AC_PREV_SHP1], 0

    mov w8, #0
    b aac_init_asc.out
aac_init_asc.fail:
    mov w8, #-1
aac_init_asc.out:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// aac_get_info(rdi=ctx_ptr, rsi=out_rate_ptr, rdx=out_ch_ptr) -> eax (0 ok, -1 err)
aac_get_info:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x1
    mov x22, x2
    call aac_resolve_ctx
    cbz x8, aac_get_info.fail
    mov x19, x8
    cbz x21, aac_get_info.no_r
    ldr w8, [x19, #4]    // mov eax, [rbx + AC_SAMPLE_RATE]
    str w8, [x21]
aac_get_info.no_r:
    cbz x22, aac_get_info.ok
    ldr w8, [x19, #12]    // mov eax, [rbx + AC_CHANNELS]
    str w8, [x22]
aac_get_info.ok:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
aac_get_info.fail:
    mov w8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Fast Radix-2 Complex FFT & N/4-Point Exact IMDCT (1024-pt & 128-pt)
// ============================================================================

// Internal: aac_fft(rdi=ctx, esi=M [512 or 64])
// In-place radix-2 Cooley-Tukey complex FFT on AC_FFT_RE / AC_FFT_IM.
aac_fft:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24
// [rsp+0]  = M
// [rsp+4]  = size
// [rsp+8]  = half
// [rsp+12] = tw_step

    mov x19, x0
    str w1, [x28]
    add x23, x19, #40960    // lea r14, [rbx + AC_FFT_RE]
    add x24, x19, #40960    // lea r15, [rbx + AC_FFT_IM]
    add x24, x24, #2048

// 1. Bit-reversal permutation
    mov w3, #0    // i = 0
    mov w2, #0    // j = 0
aac_fft.br_loop:
    cmp w3, w1
    b.hs aac_fft.stages_init
    cmp w3, w2
    b.hs aac_fft.br_adv
    ldr s0, [x23, x3, lsl #2]
    ldr s1, [x23, x2, lsl #2]
    str s1, [x23, x3, lsl #2]
    str s0, [x23, x2, lsl #2]
    ldr s0, [x24, x3, lsl #2]
    ldr s1, [x24, x2, lsl #2]
    str s1, [x24, x3, lsl #2]
    str s0, [x24, x2, lsl #2]
aac_fft.br_adv:
    mov w8, w1
    lsr w8, w8, #1    // m = M >> 1
aac_fft.br_sub:
    cbz w8, aac_fft.br_add
    cmp w2, w8
    b.lo aac_fft.br_add
    sub w2, w2, w8
    lsr w8, w8, #1
    b aac_fft.br_sub
aac_fft.br_add:
    add w2, w2, w8
    add w3, w3, #1
    b aac_fft.br_loop

// 2. Butterfly stages (size = 2, 4, ..., M)
aac_fft.stages_init:
    mov w14, #2    // size = 2
    str w14, [x28, #4]
aac_fft.st_loop:
    ldr w8, [x28, #4]
    ldr w15, [x28]
    cmp w8, w15
    b.hi aac_fft.done
    mov w3, w8
    lsr w3, w3, #1
    str w3, [x28, #8]    // half = size >> 1
// tw_step = 512 / size
    mov w2, #512
    str x8, [x28, #-8]!
    mov w3, w8
    mov w8, w2
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str w8, [x28, #20]
    ldr x8, [x28], #8

    mov w21, #0    // i = 0
aac_fft.grp_loop:
    ldr w15, [x28]
    cmp w21, w15
    b.hs aac_fft.st_next
    mov w22, #0    // k = 0
    mov w3, #0    // tw_idx = 0
aac_fft.bf_loop:
    ldr w15, [x28, #8]
    cmp w22, w15
    b.hs aac_fft.grp_next
    add x16, x19, x3, lsl #2    // movss xmm4, [rbx + AC_FFT_COS + rcx*4]  ; wr
    add x16, x16, #57344
    ldr s4, [x16, #1536]
    add x16, x19, x3, lsl #2    // movss xmm5, [rbx + AC_FFT_SIN + rcx*4]  ; wi
    add x16, x16, #57344
    ldr s5, [x16, #2560]
    add w8, w21, w22    // idx1 = i + k
    mov w2, w8
    ldr w15, [x28, #8]    // idx2 = i + k + half
    add w2, w2, w15
    ldr s0, [x23, x8, lsl #2]    // u_r
    ldr s1, [x24, x8, lsl #2]    // u_i
    ldr s2, [x23, x2, lsl #2]    // b_r
    ldr s3, [x24, x2, lsl #2]    // b_i
// v_r = b_r*wr - b_i*wi, v_i = b_r*wi + b_i*wr
    mov v6.s[0], v2.s[0]
    fmul s6, s6, s4
    mov v7.s[0], v3.s[0]
    fmul s7, s7, s5
    fsub s6, s6, s7    // v_r
    fmul s2, s2, s5
    fmul s3, s3, s4
    fadd s2, s2, s3    // v_i
// u + v and u - v
    mov v3.s[0], v0.s[0]
    fadd s3, s3, s6
    str s3, [x23, x8, lsl #2]
    fsub s0, s0, s6
    str s0, [x23, x2, lsl #2]
    mov v3.s[0], v1.s[0]
    fadd s3, s3, s2
    str s3, [x24, x8, lsl #2]
    fsub s1, s1, s2
    str s1, [x24, x2, lsl #2]

    ldr w15, [x28, #12]
    add w3, w3, w15
    add w22, w22, #1
    b aac_fft.bf_loop
aac_fft.grp_next:
    ldr w15, [x28, #4]
    add w21, w21, w15
    b aac_fft.grp_loop
aac_fft.st_next:
    ldr w14, [x28, #4]
    lsl w14, w14, #1
    str w14, [x28, #4]
    b aac_fft.st_loop

aac_fft.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: aac_imdct(rdi=ctx, rsi=spec_in, rdx=out_buf, ecx=N2 [1024 or 128])
// Exact N/4-FFT IMDCT: writes 2*N2 floats into out_buf (2048 or 256 floats).
aac_imdct:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
// [rsp+0]  = out_buf (q)
// [rsp+8]  = tw_cos (q)
// [rsp+16] = tw_sin (q)
// [rsp+24] = N2 (d), [rsp+28] = M (d)

    mov x19, x0
    mov x21, x1    // spec_in
    str x2, [x28]
    str w3, [x28, #24]
    mov w22, w3
    lsr w22, w22, #1    // M = N2 / 2 (512 or 64)
    str w22, [x28, #28]

    cmp w3, #1024
    b.ne aac_imdct.tw_short
    add x23, x19, #53248    // lea r14, [rbx + AC_TWID_L_COS]
    add x23, x23, #1024
    add x24, x19, #53248    // lea r15, [rbx + AC_TWID_L_SIN]
    add x24, x24, #3072
    b aac_imdct.tw_set
aac_imdct.tw_short:
    add x23, x19, #57344    // lea r14, [rbx + AC_TWID_S_COS]
    add x23, x23, #1024
    add x24, x19, #57344    // lea r15, [rbx + AC_TWID_S_SIN]
    add x24, x24, #1280
aac_imdct.tw_set:
    str x23, [x28, #8]
    str x24, [x28, #16]

// 1. Pre-twiddle: Z[k] = (a + i*b) * (c - i*s), a=X[2k], b=X[N2-1-2k]
    mov w3, #0
aac_imdct.pre_loop:
    cmp w3, w22
    b.hs aac_imdct.run_fft
    mov w8, w3
    lsl w8, w8, #1    // 2k
    ldr w2, [x28, #24]
    sub w2, w2, #1
    sub w2, w2, w8    // N2 - 1 - 2k
    ldr s0, [x21, x8, lsl #2]    // a
    ldr s1, [x21, x2, lsl #2]    // b
    ldr s2, [x23, x3, lsl #2]    // c
    ldr s3, [x24, x3, lsl #2]    // s
    mov v4.s[0], v0.s[0]
    fmul s4, s4, s2
    mov v5.s[0], v1.s[0]
    fmul s5, s5, s3
    fadd s4, s4, s5    // a*c + b*s
    add x16, x19, x3, lsl #2    // movss [rbx + AC_FFT_RE + rcx*4], xmm4
    add x16, x16, #40960
    str s4, [x16, #0]
    fmul s1, s1, s2
    fmul s0, s0, s3
    fsub s1, s1, s0    // b*c - a*s
    add x16, x19, x3, lsl #2    // movss [rbx + AC_FFT_IM + rcx*4], xmm1
    add x16, x16, #40960
    str s1, [x16, #2048]
    add w3, w3, #1
    b aac_imdct.pre_loop

aac_imdct.run_fft:
    mov x0, x19
    mov w1, w22
    call aac_fft

// 2. Post-twiddle into y[0..N2-1] stored temporarily at out_buf[N2..2*N2-1]!
    ldr x21, [x28]    // out_buf
    ldr w8, [x28, #24]    // N2
    add x9, x21, x8, lsl #2    // y_ptr = out_buf + N2*4
    adrp x16, aac_f32_inv_1024
    ldr s6, [x16, :lo12:aac_f32_inv_1024]
    cmp w8, #1024
    b.eq aac_imdct.sc_ok
    adrp x16, aac_f32_inv_128
    ldr s6, [x16, :lo12:aac_f32_inv_128]
aac_imdct.sc_ok:
    adrp x16, aac_f32_neg_mask
    ldr s7, [x16, :lo12:aac_f32_neg_mask]
    ldr x23, [x28, #8]
    ldr x24, [x28, #16]
    mov w3, #0
aac_imdct.post_loop:
    cmp w3, w22
    b.hs aac_imdct.unfold
    add x16, x19, x3, lsl #2    // movss xmm0, [rbx + AC_FFT_RE + rcx*4]
    add x16, x16, #40960
    ldr s0, [x16, #0]
    add x16, x19, x3, lsl #2    // movss xmm1, [rbx + AC_FFT_IM + rcx*4]
    add x16, x16, #40960
    ldr s1, [x16, #2048]
    ldr s2, [x23, x3, lsl #2]    // c
    ldr s3, [x24, x3, lsl #2]    // s
    mov v4.s[0], v0.s[0]
    fmul s4, s4, s2
    mov v5.s[0], v1.s[0]
    fmul s5, s5, s3
    fadd s4, s4, s5
    fmul s4, s4, s6    // yr = (re*c + im*s) * sc
    fmul s1, s1, s2
    fmul s0, s0, s3
    fsub s1, s1, s0
    fmul s1, s1, s6    // yi = (im*c - re*s) * sc
    eor v1.16b, v1.16b, v7.16b    // -yi
    mov w8, w3
    lsl w8, w8, #1    // 2m
    ldr w2, [x28, #24]
    sub w2, w2, #1
    sub w2, w2, w8    // N2 - 1 - 2m
    str s4, [x9, x8, lsl #2]    // y[2m] = yr
    str s1, [x9, x2, lsl #2]    // y[N2-1-2m] = -yi
    add w3, w3, #1
    b aac_imdct.post_loop

aac_imdct.unfold:
// Unfold y[0..2M-1] (at r10 = out_buf + 2M*4) into out_buf[0..4M-1]
// Write out[0..M-1] and out[M..2M-1] first (doesn't touch r10!), then out[3M..4M-1] and out[2M..3M-1]!
// Wait: out[2M..3M-1] overlaps y[0..M-1], and out[3M..4M-1] overlaps y[M..2M-1]!
// Notice: out[2M + r] = -y[M - 1 - r] and out[3M + r] = -y[r]:
//   If we first copy out[0..M-1] = y[M..2M-1] and out[M..2M-1] = -y[2M-1..M],
//   then y[M..2M-1] is NO LONGER NEEDED! So we can write out[3M + r] = -y[r],
//   and reverse-negate y[0..M-1] in place for out[2M + r] = -y[M - 1 - r]!
    mov w3, #0
aac_imdct.uf1:
    cmp w3, w22
    b.hs aac_imdct.uf2_init
    add w8, w22, w3    // M + r
    ldr s0, [x9, x8, lsl #2]    // y[M + r]
    str s0, [x21, x3, lsl #2]    // out[r] = y[M + r]
    ldr w2, [x28, #24]
    sub w2, w2, #1
    sub w2, w2, w3    // 2M - 1 - r
    ldr s1, [x9, x2, lsl #2]
    eor v1.16b, v1.16b, v7.16b
    str s1, [x21, x8, lsl #2]    // out[M + r] = -y[2M - 1 - r]
    add w3, w3, #1
    b aac_imdct.uf1

aac_imdct.uf2_init:
// out[3M + r] = -y[r] (r = 0..M-1)
    mov w8, w22
    mov w13, #3    // 3M
    mul w8, w8, w13
    mov w3, #0
aac_imdct.uf2:
    cmp w3, w22
    b.hs aac_imdct.uf3_init
    ldr s0, [x9, x3, lsl #2]
    eor v0.16b, v0.16b, v7.16b
    add w2, w8, w3
    str s0, [x21, x2, lsl #2]
    add w3, w3, #1
    b aac_imdct.uf2

aac_imdct.uf3_init:
// out[2M + r] = -y[M - 1 - r] (in-place reverse & negate on r10[0..M-1]!)
    mov w3, #0
    mov w2, w22
    sub w2, w2, #1    // M - 1
aac_imdct.uf3:
    cmp w3, w2
    b.hi aac_imdct.done
    ldr s0, [x9, x3, lsl #2]
    ldr s1, [x9, x2, lsl #2]
    eor v0.16b, v0.16b, v7.16b
    eor v1.16b, v1.16b, v7.16b
    str s1, [x9, x3, lsl #2]
    str s0, [x9, x2, lsl #2]
    add w3, w3, #1
    sub w2, w2, #1
    b aac_imdct.uf3

aac_imdct.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// ICS, Section, Scalefactor, Pulse, TNS & Spectral Decoding
// ============================================================================

// Internal: aac_parse_ics_info(rdi=ctx, esi=ch [0 or 1]) -> eax (0 ok, -1 err)
aac_parse_ics_info:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1

    mov x0, x19
    call aac_read_bit    // ics_reserved_bit
    mov x0, x19
    mov w1, #2
    call aac_read_bits    // window_sequence (0..3)
    add x16, x19, x21, lsl #2    // mov [rbx + AC_WIN_SEQ0 + r12*4], eax
    str w8, [x16, #84]
    mov w22, w8

    mov x0, x19
    call aac_read_bit    // window_shape (0 or 1)
    add x16, x19, x21, lsl #2    // mov [rbx + AC_WIN_SHP0 + r12*4], eax
    str w8, [x16, #92]

    cmp w22, #2    // EIGHT_SHORT_SEQUENCE?
    b.eq aac_parse_ics_info.short_info

// Long window
    mov x0, x19
    mov w1, #6
    call aac_read_bits    // max_sfb
    ldr w15, [x19, #48]    // cmp eax, [rbx + AC_NUM_SWB_L]
    cmp w8, w15
    b.ls aac_parse_ics_info.ms_l_ok
    ldr w8, [x19, #48]    // mov eax, [rbx + AC_NUM_SWB_L]
aac_parse_ics_info.ms_l_ok:
    add x16, x19, x21, lsl #2    // mov [rbx + AC_MAX_SFB0 + r12*4], eax
    str w8, [x16, #100]
    mov x0, x19
    call aac_read_bit    // predictor_data_present (must be 0 in AAC-LC)
    cbnz w8, aac_parse_ics_info.fail
    mov w14, #1    // mov dword [rbx + AC_NUM_WG0 + r12*4], 1
    add x16, x19, x21, lsl #2
    str w14, [x16, #108]
    add x4, x19, #116    // lea r8, [rbx + AC_WG_LEN0]
    cbz w21, aac_parse_ics_info.wg_l_set
    add x4, x19, #124    // lea r8, [rbx + AC_WG_LEN1]
aac_parse_ics_info.wg_l_set:
    mov w14, #1
    strb w14, [x4]
    b aac_parse_ics_info.ok

aac_parse_ics_info.short_info:
    mov x0, x19
    mov w1, #4
    call aac_read_bits    // max_sfb
    ldr w15, [x19, #52]    // cmp eax, [rbx + AC_NUM_SWB_S]
    cmp w8, w15
    b.ls aac_parse_ics_info.ms_s_ok
    ldr w8, [x19, #52]    // mov eax, [rbx + AC_NUM_SWB_S]
aac_parse_ics_info.ms_s_ok:
    add x16, x19, x21, lsl #2    // mov [rbx + AC_MAX_SFB0 + r12*4], eax
    str w8, [x16, #100]
    mov x0, x19
    mov w1, #7
    call aac_read_bits    // scale_factor_grouping (bits 6..0)
    add x4, x19, #116    // lea r8, [rbx + AC_WG_LEN0]
    cbz w21, aac_parse_ics_info.wg_s_go
    add x4, x19, #124    // lea r8, [rbx + AC_WG_LEN1]
aac_parse_ics_info.wg_s_go:
    mov w2, #0    // cur_g = 0
    mov w14, #1
    strb w14, [x4]
    mov w3, #6    // bit = 6 down to 0
aac_parse_ics_info.sfg_loop:
    lsr w15, w8, w3
    and w15, w15, #1
    negs wzr, w15
    b.lo aac_parse_ics_info.sfg_same
    add w2, w2, #1
    mov w14, #1
    strb w14, [x4, x2]
    b aac_parse_ics_info.sfg_next
aac_parse_ics_info.sfg_same:
    ldrb w14, [x4, x2]
    add w14, w14, #1
    strb w14, [x4, x2]
aac_parse_ics_info.sfg_next:
    subs w3, w3, #1
    b.pl aac_parse_ics_info.sfg_loop
    add w2, w2, #1
    add x16, x19, x21, lsl #2    // mov [rbx + AC_NUM_WG0 + r12*4], edx
    str w2, [x16, #108]

aac_parse_ics_info.ok:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
aac_parse_ics_info.fail:
    mov w8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: aac_decode_ics(rdi=ctx, esi=ch [0 or 1], edx=common_window) -> eax (0/-1)
aac_decode_ics:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64
// [rsp+0]  = ch
// [rsp+4]  = common_window
// [rsp+8]  = is_short
// [rsp+12] = max_sfb
// [rsp+16] = num_wg
// [rsp+24] = wg_len_ptr
// [rsp+32] = sfb_cb_ptr
// [rsp+40] = sf_ptr
// [rsp+48] = tns_ptr
// [rsp+56] = sf_cur (d), [rsp+60] = noise_e (d)

    mov x19, x0
    str w1, [x28]
    str w2, [x28, #4]
    str w1, [x19, #64]    // mov [rbx + AC_CUR_CH], esi

// 1. global_gain (8 bits)
    mov x0, x19
    mov w1, #8
    call aac_read_bits
    ldr w3, [x28]
    add x16, x19, x3, lsl #2    // mov [rbx + AC_GGAIN0 + rcx*4], eax
    str w8, [x16, #132]

// 2. ics_info if !common_window
    ldr w14, [x28, #4]
    cbnz w14, aac_decode_ics.got_info
    mov x0, x19
    ldr w1, [x28]
    call aac_parse_ics_info
    cbnz w8, aac_decode_ics.fail

aac_decode_ics.got_info:
    ldr w3, [x28]
    mov w8, #0
    add x16, x19, x3, lsl #2    // cmp dword [rbx + AC_WIN_SEQ0 + rcx*4], 2
    ldr w14, [x16, #84]
    cmp w14, #2
    cset w12, eq
    bfi x8, x12, #0, #8
    str w8, [x28, #8]    // is_short
    add x16, x19, x3, lsl #2    // mov eax, [rbx + AC_MAX_SFB0 + rcx*4]
    ldr w8, [x16, #100]
    str w8, [x28, #12]    // max_sfb
    add x16, x19, x3, lsl #2    // mov eax, [rbx + AC_NUM_WG0 + rcx*4]
    ldr w8, [x16, #108]
    str w8, [x28, #16]    // num_wg

    cbnz w3, aac_decode_ics.ch1_ptrs
    add x8, x19, #116    // lea rax, [rbx + AC_WG_LEN0]
    str x8, [x28, #24]
    add x8, x19, #1024    // lea rax, [rbx + AC_SFB_CB0]
    str x8, [x28, #32]
    add x8, x19, #2048    // lea rax, [rbx + AC_SF0]
    str x8, [x28, #40]
    add x8, x19, #4096    // lea rax, [rbx + AC_TNS0]
    str x8, [x28, #48]
    b aac_decode_ics.sect_data
aac_decode_ics.ch1_ptrs:
    add x8, x19, #124    // lea rax, [rbx + AC_WG_LEN1]
    str x8, [x28, #24]
    add x8, x19, #1536    // lea rax, [rbx + AC_SFB_CB1]
    str x8, [x28, #32]
    add x8, x19, #3072    // lea rax, [rbx + AC_SF1]
    str x8, [x28, #40]
    add x8, x19, #4096    // lea rax, [rbx + AC_TNS1]
    add x8, x8, #1024
    str x8, [x28, #48]

// 3. Section data
aac_decode_ics.sect_data:
    ldr x0, [x28, #32]
    mov w1, #512
    call mem_zero

    mov w23, #5    // sect_bits = 5 (long) or 3 (short)
    mov w24, #31    // sect_esc
    ldr w14, [x28, #8]
    cbz w14, aac_decode_ics.sd_go
    mov w23, #3
    mov w24, #7
aac_decode_ics.sd_go:
    mov w21, #0    // g = 0
aac_decode_ics.sd_g:
    ldr w15, [x28, #16]
    cmp w21, w15
    b.hs aac_decode_ics.sf_data
    mov w22, #0    // k = 0
aac_decode_ics.sd_k:
    ldr w15, [x28, #12]
    cmp w22, w15
    b.hs aac_decode_ics.sd_g_next
    // cmp dword [rbx + AC_BS_EOF], 0
    ldr w14, [x19, #36]
    cbnz w14, aac_decode_ics.fail
    mov x0, x19
    mov w1, #4
    call aac_read_bits    // sect_cb
    str x8, [x28, #-8]!
    mov w3, #0    // sect_len = 0
aac_decode_ics.sd_len:
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, w23
    call aac_read_bits
    ldr x3, [x28], #8
    add w3, w3, w8
    cmp w8, w24
    b.eq aac_decode_ics.sd_len
    ldr x8, [x28], #8    // sect_cb
    cbz w3, aac_decode_ics.fail
    ldr x4, [x28, #32]
    mov w2, w21
    lsl w2, w2, #6
    add x4, x4, x2    // &sfb_cb[g][0]
aac_decode_ics.sd_fill:
    cbz w3, aac_decode_ics.sd_k
    ldr w15, [x28, #12]
    cmp w22, w15
    b.hs aac_decode_ics.fail
    strb w8, [x4, x22]
    add w22, w22, #1
    sub w3, w3, #1
    b aac_decode_ics.sd_fill
aac_decode_ics.sd_g_next:
    add w21, w21, #1
    b aac_decode_ics.sd_g

// 4. Scalefactor data
aac_decode_ics.sf_data:
    ldr w3, [x28]
    add x16, x19, x3, lsl #2    // mov eax, [rbx + AC_GGAIN0 + rcx*4]
    ldr w8, [x16, #132]
    str w8, [x28, #56]    // sf = global_gain
    sub w8, w8, #90
    str w8, [x28, #60]    // noise_energy = global_gain - 90
    mov w23, #0    // is_pos = 0
    mov w24, #1    // noise_pcm_flag = 1

    mov w21, #0    // g = 0
aac_decode_ics.sf_g:
    ldr w15, [x28, #16]
    cmp w21, w15
    b.hs aac_decode_ics.pulse_data
    mov w22, #0    // sfb = 0
aac_decode_ics.sf_sfb:
    ldr w15, [x28, #12]
    cmp w22, w15
    b.hs aac_decode_ics.sf_g_next
    mov w8, w21
    lsl w8, w8, #6
    add w8, w8, w22    // flat_idx = g*64 + sfb
    ldr x4, [x28, #32]
    ldrb w3, [x4, x8]    // cb
    ldr x5, [x28, #40]    // sf_ptr (int16)

    cbz w3, aac_decode_ics.sf_zero
    cmp w3, #13
    b.eq aac_decode_ics.sf_noise
    cmp w3, #14
    b.eq aac_decode_ics.sf_is
    cmp w3, #15
    b.eq aac_decode_ics.sf_is
// Normal spectral codebook (1..11)
    stp x5, x8, [x28, #-16]!
    mov x0, x19
    mov w1, #0    // SF Huffman table (0)
    call aac_huff_decode
    ldp x5, x2, [x28], #16
    cmp w8, #0
    b.mi aac_decode_ics.fail
    sub w8, w8, #60
    ldr w14, [x28, #56]
    add w14, w14, w8
    str w14, [x28, #56]
    ldr w8, [x28, #56]
    strh w8, [x5, x2, lsl #1]
    b aac_decode_ics.sf_next

aac_decode_ics.sf_zero:
    strh wzr, [x5, x8, lsl #1]
    b aac_decode_ics.sf_next

aac_decode_ics.sf_noise:
    stp x5, x8, [x28, #-16]!
    cbz w24, aac_decode_ics.sf_n_huff
    mov w24, #0
    mov x0, x19
    mov w1, #9
    call aac_read_bits
    sub w8, w8, #256
    b aac_decode_ics.sf_n_add
aac_decode_ics.sf_n_huff:
    mov x0, x19
    mov w1, #0
    call aac_huff_decode
    cmp w8, #0
    b.mi aac_decode_ics.sf_n_fail
    sub w8, w8, #60
aac_decode_ics.sf_n_add:
    ldp x5, x2, [x28], #16
    ldr w14, [x28, #60]
    add w14, w14, w8
    str w14, [x28, #60]
    ldr w8, [x28, #60]
    strh w8, [x5, x2, lsl #1]
    b aac_decode_ics.sf_next
aac_decode_ics.sf_n_fail:
    ldp x5, x2, [x28], #16
    b aac_decode_ics.fail

aac_decode_ics.sf_is:
    stp x5, x8, [x28, #-16]!
    mov x0, x19
    mov w1, #0
    call aac_huff_decode
    ldp x5, x2, [x28], #16
    cmp w8, #0
    b.mi aac_decode_ics.fail
    sub w8, w8, #60
    add w23, w23, w8
    strh w23, [x5, x2, lsl #1]

aac_decode_ics.sf_next:
    add w22, w22, #1
    b aac_decode_ics.sf_sfb
aac_decode_ics.sf_g_next:
    add w21, w21, #1
    b aac_decode_ics.sf_g

// 5. Pulse data
aac_decode_ics.pulse_data:
    mov x0, x19
    call aac_read_bit
    str w8, [x19, #140]    // mov [rbx + AC_PULSE_PRES], eax
    cbz w8, aac_decode_ics.tns_data
    ldr w14, [x28, #8]    // pulse not allowed in short windows
    cbnz w14, aac_decode_ics.fail
    mov x0, x19
    mov w1, #2
    call aac_read_bits
    add w8, w8, #1
    str w8, [x19, #144]    // mov [rbx + AC_PULSE_NUM], eax
    mov x0, x19
    mov w1, #6
    call aac_read_bits
    str w8, [x19, #148]    // mov [rbx + AC_PULSE_SFB], eax
    mov w21, #0
aac_decode_ics.pls_l:
    ldr w15, [x19, #144]    // cmp r12d, [rbx + AC_PULSE_NUM]
    cmp w21, w15
    b.hs aac_decode_ics.tns_data
    mov x0, x19
    mov w1, #5
    call aac_read_bits
    add x16, x19, x21    // mov [rbx + AC_PULSE_OFF + r12], al
    strb w8, [x16, #152]
    mov x0, x19
    mov w1, #4
    call aac_read_bits
    add x16, x19, x21    // mov [rbx + AC_PULSE_AMP + r12], al
    strb w8, [x16, #156]
    add w21, w21, #1
    b aac_decode_ics.pls_l

// 6. TNS data
aac_decode_ics.tns_data:
    ldr x23, [x28, #48]    // tns_ptr
    mov x0, x23
    mov w1, #1024    // mov esi, TNS_CH_STRIDE
    call mem_zero
    mov x0, x19
    call aac_read_bit
    str w8, [x23]    // tns_present
    cbz w8, aac_decode_ics.gain_ctrl

    mov w24, #1    // n_wins = 1 (long) or 8 (short)
    ldr w14, [x28, #8]
    cbz w14, aac_decode_ics.tns_w_init
    mov w24, #8
aac_decode_ics.tns_w_init:
    mov w21, #0    // w = 0..n_wins-1
aac_decode_ics.tns_w:
    cmp w21, w24
    b.hs aac_decode_ics.gain_ctrl
    mov w1, #2    // n_filt bits (2 long, 1 short)
    ldr w14, [x28, #8]
    cbz w14, aac_decode_ics.tns_nf
    mov w1, #1
aac_decode_ics.tns_nf:
    mov x0, x19
    call aac_read_bits
    add x16, x23, x21    // n_filt[w]
    strb w8, [x16, #4]
    cbz w8, aac_decode_ics.tns_w_next
    str x8, [x28, #-8]!    // save n_filt
    mov x0, x19
    call aac_read_bit    // coef_res (0 or 1)
    mov w2, w8    // coef_res
    ldr x8, [x28], #8    // n_filt
    mov w22, #0    // f = 0..n_filt-1
aac_decode_ics.tns_f:
    cmp w22, w8
    b.hs aac_decode_ics.tns_w_next
    stp x2, x8, [x28, #-16]!
// filt_ptr = tns_ptr + 16 + w*96 + f*32
    mov w13, #96    // imul ecx, r12d, TNS_WIN_STRIDE
    mul w3, w21, w13
    lsl w4, w22, #5    // imul r8d, r13d, TNS_FILT_STRIDE
    add x5, x23, x3    // lea r9, [r14 + TNS_FILT_OFF + rcx]
    add x5, x5, #16
    add x5, x5, x4
    str x5, [x28, #-8]!
// length (6 long, 4 short)
    mov w1, #6
    ldr w14, [x28, #32]
    cbz w14, aac_decode_ics.tns_len
    mov w1, #4
aac_decode_ics.tns_len:
    mov x0, x19
    call aac_read_bits
    ldr x5, [x28]
    strb w8, [x5]
// order (5 long, 3 short)
    mov w1, #5
    ldr w14, [x28, #32]
    cbz w14, aac_decode_ics.tns_ord
    mov w1, #3
aac_decode_ics.tns_ord:
    mov x0, x19
    call aac_read_bits
    ldr x5, [x28]
    cmp w8, #20
    b.ls aac_decode_ics.tns_ord_ok
    mov w8, #20
aac_decode_ics.tns_ord_ok:
    strb w8, [x5, #1]
    cbz w8, aac_decode_ics.tns_f_done
    ldr w2, [x28, #8]    // coef_res
    strb w2, [x5, #3]
    str x8, [x28, #-8]!    // save order
    mov x0, x19
    call aac_read_bit    // direction
    ldr x5, [x28, #8]
    strb w8, [x5, #2]
    mov x0, x19
    call aac_read_bit    // coef_compress
    ldr w3, [x28, #16]    // coef_res
    add w3, w3, #3
    sub w3, w3, w8    // coef_len = coef_res + 3 - coef_compress (2..4)
    ldr x9, [x28], #8    // order
    ldr x5, [x28]    // filt_ptr
    mov w10, #0    // i = 0..order-1
aac_decode_ics.tns_c:
    cmp w10, w9
    b.hs aac_decode_ics.tns_f_done
    stp x5, x3, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    mov x0, x19
    mov w1, w3
    call aac_read_bits
    ldp x10, x9, [x28], #16
    ldp x5, x3, [x28], #16
// Sign-extend from coef_len bits
    mov w2, #1
    sub w3, w3, #1
    lsl w2, w2, w3    // 1 << (coef_len - 1)
    add w3, w3, #1
    cmp w8, w2
    b.lt aac_decode_ics.tns_c_st
    lsl w2, w2, #1
    sub w8, w8, w2
aac_decode_ics.tns_c_st:
    add x16, x5, x10
    strb w8, [x16, #4]
    add w10, w10, #1
    b aac_decode_ics.tns_c
aac_decode_ics.tns_f_done:
    ldp x5, x2, [x28], #16
    ldr x8, [x28], #8
    add w22, w22, #1
    b aac_decode_ics.tns_f
aac_decode_ics.tns_w_next:
    add w21, w21, #1
    b aac_decode_ics.tns_w

// 7. Gain control (must be 0 in AAC-LC)
aac_decode_ics.gain_ctrl:
    mov x0, x19
    call aac_read_bit
    cbnz w8, aac_decode_ics.fail

// 8. Spectral data -> int32 qspec[1024] in AC_SHORT_TMP, then pulse + dequant -> AC_SPEC
    add x0, x19, #32768    // lea rdi, [rbx + AC_SHORT_TMP]
    mov w1, #4096
    call mem_zero

    mov w21, #0    // g = 0
    mov w23, #0    // win_base = 0
aac_decode_ics.sp_g:
    ldr w15, [x28, #16]
    cmp w21, w15
    b.hs aac_decode_ics.apply_pulse
    ldr x4, [x28, #24]
    ldrb w24, [x4, x21]    // grp_len

    mov w22, #0    // sfb = 0
aac_decode_ics.sp_sfb:
    ldr w15, [x28, #12]
    cmp w22, w15
    b.hs aac_decode_ics.sp_g_next
    mov w8, w21
    lsl w8, w8, #6
    add w8, w8, w22
    ldr x4, [x28, #32]
    ldrb w3, [x4, x8]    // cb
    cmp w3, #1
    b.lo aac_decode_ics.sp_sfb_next
    cmp w3, #11
    b.hi aac_decode_ics.sp_sfb_next

// Get [s0, s1) for this sfb
    ldr w14, [x28, #8]
    cbnz w14, aac_decode_ics.sp_swb_s
    add x16, x19, x22, lsl #1    // movzx eax, word [rbx + AC_SWB_LONG + r13*2]
    ldrh w8, [x16, #256]
    add x16, x19, x22, lsl #1    // movzx edx, word [rbx + AC_SWB_LONG + r13*2 + 2]
    ldrh w2, [x16, #258]
    b aac_decode_ics.sp_win_init
aac_decode_ics.sp_swb_s:
    add x16, x19, x22, lsl #1    // movzx eax, word [rbx + AC_SWB_SHORT + r13*2]
    ldrh w8, [x16, #384]
    add x16, x19, x22, lsl #1    // movzx edx, word [rbx + AC_SWB_SHORT + r13*2 + 2]
    ldrh w2, [x16, #386]

aac_decode_ics.sp_win_init:
// Loop w_in_g = 0..grp_len-1
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
// Stack: [rsp+0]=grp_len, [rsp+8]=win_base, [rsp+16]=sfb, [rsp+24]=g
    mov w21, w3    // cb (1..11)
    mov w22, w8    // s0
    mov w23, w2    // s1
    mov w24, #0    // w_in_g = 0
aac_decode_ics.sp_win:
    ldr w15, [x28]
    cmp w24, w15
    b.hs aac_decode_ics.sp_win_done
    ldr w8, [x28, #8]    // win_base
    add w8, w8, w24    // win = win_base + w_in_g
    lsl w8, w8, #7    // win * 128 (0 for long!)
    add w4, w8, w22    // pos = win*128 + s0
    add w5, w8, w23    // end = win*128 + s1

aac_decode_ics.sp_line:
    cmp w4, w5
    b.hs aac_decode_ics.sp_win_next
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    mov w1, w21
    call aac_huff_decode
    ldp x5, x4, [x28], #16
    cmp w8, #0
    b.mi aac_decode_ics.sp_fail

// Unpack tuple according to codebook r12d (1..11)
    cmp w21, #4
    b.hi aac_decode_ics.sp_2tup

// --- 4-tuple (cb 1..4): base 3, digits (w, x, y, z) ---
// w = sym/27, r = sym%27, x = r/9, r %= 9, y = r/3, z = r%3
    mov w3, #27
    mov w2, #0
    mov w15, w3    // eax=w, edx=rem
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w9, w8
    mov w8, w2
    mov w3, #9
    mov w2, #0
    mov w15, w3    // eax=x, edx=rem
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w10, w8
    mov w8, w2
    mov w3, #3
    mov w2, #0
    mov w15, w3    // eax=y, edx=z
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
// Pack 4 values on stack for uniform sign handling
    sub x28, x28, #16
    str w9, [x28]
    str w10, [x28, #4]
    str w8, [x28, #8]
    str w2, [x28, #12]
    cmp w21, #2
    b.hi aac_decode_ics.sp4_unsig
// Signed (cb 1, 2): subtract 1 from each
    ldr w14, [x28]
    sub w14, w14, #1
    str w14, [x28]
    ldr w14, [x28, #4]
    sub w14, w14, #1
    str w14, [x28, #4]
    ldr w14, [x28, #8]
    sub w14, w14, #1
    str w14, [x28, #8]
    ldr w14, [x28, #12]
    sub w14, w14, #1
    str w14, [x28, #12]
    b aac_decode_ics.sp4_store
aac_decode_ics.sp4_unsig:
// Unsigned (cb 3, 4): read 1 sign bit for each nonzero element
    mov w3, #0
aac_decode_ics.sp4_sl:
    cmp w3, #4
    b.hs aac_decode_ics.sp4_store
    ldr w14, [x28, x3, lsl #2]
    cbz w14, aac_decode_ics.sp4_sn
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    mov x0, x19
    call aac_read_bit
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    cbz w8, aac_decode_ics.sp4_sn
    ldr w14, [x28, x3, lsl #2]
    neg w14, w14
    str w14, [x28, x3, lsl #2]
aac_decode_ics.sp4_sn:
    add w3, w3, #1
    b aac_decode_ics.sp4_sl
aac_decode_ics.sp4_store:
    ldr w8, [x28]
    add x16, x19, x4, lsl #2    // mov [rbx + AC_SHORT_TMP + r8*4], eax
    add x16, x16, #32768
    str w8, [x16, #0]
    ldr w8, [x28, #4]
    add x16, x19, x4, lsl #2    // mov [rbx + AC_SHORT_TMP + r8*4 + 4], eax
    add x16, x16, #32768
    str w8, [x16, #4]
    ldr w8, [x28, #8]
    add x16, x19, x4, lsl #2    // mov [rbx + AC_SHORT_TMP + r8*4 + 8], eax
    add x16, x16, #32768
    str w8, [x16, #8]
    ldr w8, [x28, #12]
    add x16, x19, x4, lsl #2    // mov [rbx + AC_SHORT_TMP + r8*4 + 12], eax
    add x16, x16, #32768
    str w8, [x16, #12]
    add x28, x28, #16
    add w4, w4, #4
    b aac_decode_ics.sp_line

// --- 2-tuple (cb 5..11) ---
aac_decode_ics.sp_2tup:
    cmp w21, #6
    b.ls aac_decode_ics.sp2_sig9
    cmp w21, #8
    b.ls aac_decode_ics.sp2_u8
    cmp w21, #10
    b.ls aac_decode_ics.sp2_u13
// cb 11: base 17, unsigned + escape!
    mov w3, #17
    mov w2, #0
    mov w15, w3    // eax=y, edx=z
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w9, w8
    mov w10, w2
    mov w8, #0    // sy = 0
    mov w2, #0    // sz = 0
// Read signs FIRST for BOTH y and z!
    cbz w9, aac_decode_ics.cb11_sz
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    mov x0, x19
    call aac_read_bit
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
aac_decode_ics.cb11_sz:
    str x8, [x28, #-8]!    // [rsp+0] = sy
    mov w8, #0
    cbz w10, aac_decode_ics.cb11_escy
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    mov x0, x19
    call aac_read_bit
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
aac_decode_ics.cb11_escy:
    str x8, [x28, #-8]!    // [rsp+0] = sz, [rsp+8] = sy
// Escape for y if r10d == 16
    cmp w9, #16
    b.ne aac_decode_ics.cb11_escz
    stp x5, x4, [x28, #-16]!
    str x10, [x28, #-8]!
    mov x0, x19
    call aac_read_escape
    mov w9, w8
    ldp x10, x5, [x28], #16
    ldr x4, [x28], #8
aac_decode_ics.cb11_escz:
    cmp w10, #16
    b.ne aac_decode_ics.cb11_apply_s
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x0, x19
    call aac_read_escape
    mov w10, w8
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
aac_decode_ics.cb11_apply_s:
    ldr x2, [x28], #8    // sz
    ldr x8, [x28], #8    // sy
    cbz w8, aac_decode_ics.cb11_az
    neg w9, w9
aac_decode_ics.cb11_az:
    cbz w2, aac_decode_ics.sp2_store
    neg w10, w10
    b aac_decode_ics.sp2_store

aac_decode_ics.sp2_sig9:
    mov w3, #9
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    sub w8, w8, #4
    sub w2, w2, #4
    mov w9, w8
    mov w10, w2
    b aac_decode_ics.sp2_store

aac_decode_ics.sp2_u8:
    mov w9, w8
    lsr w9, w9, #3
    mov w10, w8
    and w10, w10, #0x7
    b aac_decode_ics.sp2_unsig_s

aac_decode_ics.sp2_u13:
    mov w3, #13
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w9, w8
    mov w10, w2

aac_decode_ics.sp2_unsig_s:
    cbz w9, aac_decode_ics.sp2_us2
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    mov x0, x19
    call aac_read_bit
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbz w8, aac_decode_ics.sp2_us2
    neg w9, w9
aac_decode_ics.sp2_us2:
    cbz w10, aac_decode_ics.sp2_store
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    mov x0, x19
    call aac_read_bit
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cbz w8, aac_decode_ics.sp2_store
    neg w10, w10

aac_decode_ics.sp2_store:
    add x16, x19, x4, lsl #2    // mov [rbx + AC_SHORT_TMP + r8*4], r10d
    add x16, x16, #32768
    str w9, [x16, #0]
    add x16, x19, x4, lsl #2    // mov [rbx + AC_SHORT_TMP + r8*4 + 4], r11d
    add x16, x16, #32768
    str w10, [x16, #4]
    add w4, w4, #2
    b aac_decode_ics.sp_line

aac_decode_ics.sp_fail:
    add x28, x28, #32
    b aac_decode_ics.fail

aac_decode_ics.sp_win_next:
    add w24, w24, #1
    b aac_decode_ics.sp_win
aac_decode_ics.sp_win_done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
aac_decode_ics.sp_sfb_next:
    add w22, w22, #1
    b aac_decode_ics.sp_sfb
aac_decode_ics.sp_g_next:
    add w23, w23, w24    // win_base += grp_len
    add w21, w21, #1
    b aac_decode_ics.sp_g

// 9. Apply Pulse Data (long windows only)
aac_decode_ics.apply_pulse:
    // cmp dword [rbx + AC_PULSE_PRES], 0
    ldr w14, [x19, #140]
    cbz w14, aac_decode_ics.inv_quant
    ldr w8, [x19, #148]    // mov eax, [rbx + AC_PULSE_SFB]
    ldr w15, [x19, #48]    // cmp eax, [rbx + AC_NUM_SWB_L]
    cmp w8, w15
    b.hs aac_decode_ics.inv_quant
    add x16, x19, x8, lsl #1    // movzx edx, word [rbx + AC_SWB_LONG + rax*2]  ; k = swb_offset[pulse_start_sfb]
    ldrh w2, [x16, #256]
    mov w3, #0
aac_decode_ics.pls_ap:
    ldr w15, [x19, #144]    // cmp ecx, [rbx + AC_PULSE_NUM]
    cmp w3, w15
    b.hs aac_decode_ics.inv_quant
    add x16, x19, x3    // movzx eax, byte [rbx + AC_PULSE_OFF + rcx]
    ldrb w8, [x16, #152]
    add w2, w2, w8
    cmp w2, #1024
    b.hs aac_decode_ics.inv_quant
    add x16, x19, x3    // movzx r8d, byte [rbx + AC_PULSE_AMP + rcx]
    ldrb w4, [x16, #156]
    add x16, x19, x2, lsl #2    // mov eax, [rbx + AC_SHORT_TMP + rdx*4]
    add x16, x16, #32768
    ldr w8, [x16, #0]
    cmp w8, #0
    b.le aac_decode_ics.pls_neg
    add w8, w8, w4
    b aac_decode_ics.pls_st
aac_decode_ics.pls_neg:
    sub w8, w8, w4
aac_decode_ics.pls_st:
    add x16, x19, x2, lsl #2    // mov [rbx + AC_SHORT_TMP + rdx*4], eax
    add x16, x16, #32768
    str w8, [x16, #0]
    add w3, w3, #1
    b aac_decode_ics.pls_ap

// 10. Inverse Quantization & Rescaling (spec[ch][0..1023])
aac_decode_ics.inv_quant:
    add x23, x19, #8192    // lea r14, [rbx + AC_SPEC0]
    ldr w14, [x28]
    cbz w14, aac_decode_ics.iq_zero
    add x23, x19, #12288    // lea r14, [rbx + AC_SPEC1]
aac_decode_ics.iq_zero:
    mov x0, x23
    mov w1, #4096
    call mem_zero

    mov w21, #0    // g = 0
    mov w24, #0    // win_base = 0
aac_decode_ics.iq_g:
    ldr w15, [x28, #16]
    cmp w21, w15
    b.hs aac_decode_ics.ok
    ldr x4, [x28, #24]
    ldrb w3, [x4, x21]    // grp_len
    str x3, [x28, #-8]!    // [rsp+0] = grp_len

    mov w22, #0    // sfb = 0
aac_decode_ics.iq_sfb:
    ldr w15, [x28, #20]
    cmp w22, w15
    b.hs aac_decode_ics.iq_g_next
    mov w8, w21
    lsl w8, w8, #6
    add w8, w8, w22
    ldr x4, [x28, #40]
    ldrb w3, [x4, x8]    // cb
    cbz w3, aac_decode_ics.iq_sfb_next
    cmp w3, #14
    b.hs aac_decode_ics.iq_sfb_next    // IS handled in CPE

// Compute gain = 2^(0.25 * (sf - 100))
    ldr x5, [x28, #48]
    ldrsh w0, [x5, x8, lsl #1]    // sf
    cmp w3, #13
    b.eq aac_decode_ics.iq_pns
    sub w0, w0, #100
    call aac_pow2_qtr_f32    // xmm0 = gain (f32)
    mov v6.s[0], v0.s[0]

// Get [s0, s1)
    ldr w14, [x28, #16]
    cbnz w14, aac_decode_ics.iq_swb_s
    add x16, x19, x22, lsl #1    // movzx r8d, word [rbx + AC_SWB_LONG + r13*2]
    ldrh w4, [x16, #256]
    add x16, x19, x22, lsl #1    // movzx r9d, word [rbx + AC_SWB_LONG + r13*2 + 2]
    ldrh w5, [x16, #258]
    b aac_decode_ics.iq_win_init
aac_decode_ics.iq_swb_s:
    add x16, x19, x22, lsl #1    // movzx r8d, word [rbx + AC_SWB_SHORT + r13*2]
    ldrh w4, [x16, #384]
    add x16, x19, x22, lsl #1    // movzx r9d, word [rbx + AC_SWB_SHORT + r13*2 + 2]
    ldrh w5, [x16, #386]

aac_decode_ics.iq_win_init:
    mov w9, #0    // w_in_g = 0
aac_decode_ics.iq_win:
    ldr w15, [x28]
    cmp w9, w15
    b.hs aac_decode_ics.iq_sfb_next
    mov w8, w24
    add w8, w8, w9
    lsl w8, w8, #7    // win * 128
    add w3, w8, w4    // pos
    add w2, w8, w5    // end
aac_decode_ics.iq_line:
    cmp w3, w2
    b.hs aac_decode_ics.iq_win_next
    add x16, x19, x3, lsl #2    // mov eax, [rbx + AC_SHORT_TMP + rcx*4]
    add x16, x16, #32768
    ldr w8, [x16, #0]
    cbz w8, aac_decode_ics.iq_line_next
    mov w10, w8
    cmp w8, #0
    b.pl aac_decode_ics.iq_abs
    neg w8, w8
aac_decode_ics.iq_abs:
    cmp w8, #256
    b.hs aac_decode_ics.iq_big
    add x16, x19, x8, lsl #2    // movss xmm0, [rbx + AC_POW43_TBL + rax*4]
    add x16, x16, #57344
    ldr s0, [x16, #3584]
    b aac_decode_ics.iq_sgn
aac_decode_ics.iq_big:
    stp x2, x3, [x28, #-16]!
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    sub x28, x28, #16
    str s6, [x28]
    mov w0, w8
    call aac_pow43_f32
    ldr s6, [x28]
    add x28, x28, #16
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    ldp x2, x3, [x28], #16
aac_decode_ics.iq_sgn:
    cmp w10, #0
    b.pl aac_decode_ics.iq_mul
    adrp x16, aac_f32_neg_mask
    ldr q16, [x16, :lo12:aac_f32_neg_mask]
    eor v0.16b, v0.16b, v16.16b
aac_decode_ics.iq_mul:
    fmul s0, s0, s6
    str s0, [x23, x3, lsl #2]
aac_decode_ics.iq_line_next:
    add w3, w3, #1
    b aac_decode_ics.iq_line
aac_decode_ics.iq_win_next:
    add w9, w9, #1
    b aac_decode_ics.iq_win

// Perceptual Noise Substitution (cb == 13)
aac_decode_ics.iq_pns:
// Fill band with PRNG noise scaled by 2^(0.25 * noise_e) * norm
    call aac_pow2_qtr_f32    // xmm0 = 2^(0.25 * noise_e)
    adrp x16, aac_f32_pns_scale
    ldr s16, [x16, :lo12:aac_f32_pns_scale]
    fmul s0, s0, s16
    mov v6.s[0], v0.s[0]
    ldr w14, [x28, #16]
    cbnz w14, aac_decode_ics.pns_swb_s
    add x16, x19, x22, lsl #1    // movzx r8d, word [rbx + AC_SWB_LONG + r13*2]
    ldrh w4, [x16, #256]
    add x16, x19, x22, lsl #1    // movzx r9d, word [rbx + AC_SWB_LONG + r13*2 + 2]
    ldrh w5, [x16, #258]
    b aac_decode_ics.pns_win_init
aac_decode_ics.pns_swb_s:
    add x16, x19, x22, lsl #1    // movzx r8d, word [rbx + AC_SWB_SHORT + r13*2]
    ldrh w4, [x16, #384]
    add x16, x19, x22, lsl #1    // movzx r9d, word [rbx + AC_SWB_SHORT + r13*2 + 2]
    ldrh w5, [x16, #386]
aac_decode_ics.pns_win_init:
    mov w9, #0
aac_decode_ics.pns_win:
    ldr w15, [x28]
    cmp w9, w15
    b.hs aac_decode_ics.iq_sfb_next
    mov w8, w24
    add w8, w8, w9
    lsl w8, w8, #7
    add w3, w8, w4
    add w2, w8, w5
aac_decode_ics.pns_line:
    cmp w3, w2
    b.hs aac_decode_ics.pns_wn
    ldr w8, [x19, #76]    // mov eax, [rbx + AC_PRNG]
    movz w13, #0x660d
    movk w13, #0x19, lsl #16
    mul w8, w8, w13
    movz w13, #0xf35f
    movk w13, #0x3c6e, lsl #16
    add w8, w8, w13
    str w8, [x19, #76]    // mov [rbx + AC_PRNG], eax
    scvtf s0, w8
    fmul s0, s0, s6
    str s0, [x23, x3, lsl #2]
    add w3, w3, #1
    b aac_decode_ics.pns_line
aac_decode_ics.pns_wn:
    add w9, w9, #1
    b aac_decode_ics.pns_win

aac_decode_ics.iq_sfb_next:
    add w22, w22, #1
    b aac_decode_ics.iq_sfb
aac_decode_ics.iq_g_next:
    ldr x3, [x28], #8
    add w24, w24, w3
    add w21, w21, #1
    b aac_decode_ics.iq_g

aac_decode_ics.ok:
    mov w8, #0
    b aac_decode_ics.out
aac_decode_ics.fail:
    mov w8, #-1
aac_decode_ics.out:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: aac_read_escape(rdi=ctx) -> eax (16..8191)
aac_read_escape:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, #4    // bits = 4
aac_read_escape.ones:
    cmp w21, #13
    b.hs aac_read_escape.read_rem
    mov x0, x19
    call aac_read_bit
    cbz w8, aac_read_escape.read_rem
    add w21, w21, #1
    b aac_read_escape.ones
aac_read_escape.read_rem:
    mov x0, x19
    mov w1, w21
    call aac_read_bits
    mov w2, #1
    mov w3, w21
    lsl w2, w2, w3
    orr w8, w8, w2
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// TNS Filtering (ISO/IEC 14496-3 Section 4.6.9)
// ============================================================================

// Internal: aac_apply_tns(rdi=ctx, esi=ch [0 or 1])
aac_apply_tns:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
// [rsp+0]  = ch, [rsp+4] = is_short, [rsp+8] = n_wins
// [rsp+16] = spec_ptr, [rsp+24] = tns_ptr, [rsp+32] = bottom (d), [rsp+36] = top (d)

    mov x19, x0
    str w1, [x28]
    add x8, x19, #4096    // lea rax, [rbx + AC_TNS0]
    add x3, x19, #8192    // lea rcx, [rbx + AC_SPEC0]
    cbz w1, aac_apply_tns.ptrs_ok
    add x8, x19, #4096    // lea rax, [rbx + AC_TNS1]
    add x8, x8, #1024
    add x3, x19, #12288    // lea rcx, [rbx + AC_SPEC1]
aac_apply_tns.ptrs_ok:
    str x8, [x28, #24]
    str x3, [x28, #16]
    ldr w14, [x8]
    cbz w14, aac_apply_tns.done

    mov w2, #0
    add x16, x19, x1, lsl #2    // cmp dword [rbx + AC_WIN_SEQ0 + rsi*4], 2
    ldr w14, [x16, #84]
    cmp w14, #2
    cset w12, eq
    bfi x2, x12, #0, #8
    str w2, [x28, #4]
    mov w8, #1
    cbz w2, aac_apply_tns.nw_ok
    mov w8, #8
aac_apply_tns.nw_ok:
    str w8, [x28, #8]

    mov w21, #0    // w = 0..n_wins-1
aac_apply_tns.w_loop:
    ldr w15, [x28, #8]
    cmp w21, w15
    b.hs aac_apply_tns.done
    ldr x23, [x28, #24]
    add x16, x23, x21    // n_filt[w]
    ldrb w24, [x16, #4]
    cbz w24, aac_apply_tns.w_next

// bottom = num_swb (long or short)
    ldr w8, [x19, #48]    // mov eax, [rbx + AC_NUM_SWB_L]
    ldr w14, [x28, #4]
    cbz w14, aac_apply_tns.bot_ok
    ldr w8, [x19, #52]    // mov eax, [rbx + AC_NUM_SWB_S]
aac_apply_tns.bot_ok:
    str w8, [x28, #32]    // bottom

    mov w22, #0    // f = 0..n_filt-1
aac_apply_tns.f_loop:
    cmp w22, w24
    b.hs aac_apply_tns.w_next
    mov w13, #96    // imul ecx, r12d, TNS_WIN_STRIDE
    mul w3, w21, w13
    lsl w2, w22, #5    // imul edx, r13d, TNS_FILT_STRIDE
    add x4, x23, x3    // lea r8, [r14 + TNS_FILT_OFF + rcx]
    add x4, x4, #16
    add x4, x4, x2    // filt_ptr

    ldr w8, [x28, #32]    // top = bottom
    str w8, [x28, #36]
    ldrb w3, [x4]    // length
    subs w8, w8, w3
    b.pl aac_apply_tns.b_cl
    mov w8, #0
aac_apply_tns.b_cl:
    str w8, [x28, #32]    // new bottom
    ldrb w2, [x4, #1]    // order
    cbz w2, aac_apply_tns.f_next
    cmp w2, #20
    b.hi aac_apply_tns.f_next

// Clamp top & bottom to min(max_sfb, tns_max_bands)
    ldr w3, [x28]
    add x16, x19, x3, lsl #2    // mov eax, [rbx + AC_MAX_SFB0 + rcx*4]
    ldr w8, [x16, #100]
    ldr w5, [x19, #56]    // mov r9d, [rbx + AC_TNS_MAX_L]
    ldr w14, [x28, #4]
    cbz w14, aac_apply_tns.mxb_ok
    ldr w5, [x19, #60]    // mov r9d, [rbx + AC_TNS_MAX_S]
aac_apply_tns.mxb_ok:
    cmp w8, w5
    b.ls aac_apply_tns.mxb_c
    mov w8, w5
aac_apply_tns.mxb_c:
    ldr w5, [x28, #36]    // top
    cmp w5, w8
    b.ls aac_apply_tns.t_ok
    mov w5, w8
aac_apply_tns.t_ok:
    ldr w9, [x28, #32]    // bottom
    cmp w9, w8
    b.ls aac_apply_tns.bo_ok
    mov w9, w8
aac_apply_tns.bo_ok:
    cmp w5, w9
    b.le aac_apply_tns.f_next

// Convert sfb [bottom, top) to spectral line [start, end)
    ldr w14, [x28, #4]
    cbnz w14, aac_apply_tns.s_idx
    add x16, x19, x9, lsl #1    // movzx r10d, word [rbx + AC_SWB_LONG + r10*2]
    ldrh w9, [x16, #256]
    add x16, x19, x5, lsl #1    // movzx r9d,  word [rbx + AC_SWB_LONG + r9*2]
    ldrh w5, [x16, #256]
    b aac_apply_tns.build_lpc
aac_apply_tns.s_idx:
    add x16, x19, x9, lsl #1    // movzx r10d, word [rbx + AC_SWB_SHORT + r10*2]
    ldrh w9, [x16, #384]
    add x16, x19, x5, lsl #1    // movzx r9d,  word [rbx + AC_SWB_SHORT + r9*2]
    ldrh w5, [x16, #384]

aac_apply_tns.build_lpc:
    subs w5, w5, w9    // size = end - start
    b.le aac_apply_tns.f_next
// Save start(r10), size(r9), order(rdx), filt_ptr(r8)
    stp x5, x4, [x28, #-16]!
    stp x2, x9, [x28, #-16]!

// 1. Dequantize reflection coeffs into AC_TNS_TMP[0..order-1]
    ldrb w3, [x4, #3]    // coef_res (0 or 1)
    mov w8, #1
    add w3, w3, #2
    lsl w8, w8, w3    // 1 << (coef_res + 2) (4 or 8)
    scvtf d6, w8
    mov v7.d[0], v6.d[0]
    adrp x16, aac_f64_half    // iqfac_p_num = 2^(res+2) - 0.5
    ldr d16, [x16, :lo12:aac_f64_half]
    fsub d6, d6, d16
    adrp x16, aac_f64_half    // iqfac_m_num = 2^(res+2) + 0.5
    ldr d16, [x16, :lo12:aac_f64_half]
    fadd d7, d7, d16
    adrp x16, aac_f64_half_pi
    ldr d16, [x16, :lo12:aac_f64_half_pi]
    fdiv d6, d6, d16
    adrp x16, aac_f64_half_pi
    ldr d16, [x16, :lo12:aac_f64_half_pi]
    fdiv d7, d7, d16

    mov w3, #0
aac_apply_tns.dq_loop:
    ldr w15, [x28]
    cmp w3, w15
    b.hs aac_apply_tns.levinson
    ldr x4, [x28, #24]
    add x16, x4, x3
    ldrsb w8, [x16, #4]
    scvtf d0, w8
    cmp w8, #0
    b.mi aac_apply_tns.dq_neg
    fdiv d0, d0, d6
    b aac_apply_tns.dq_sin
aac_apply_tns.dq_neg:
    fdiv d0, d0, d7
aac_apply_tns.dq_sin:
    str x3, [x28, #-8]!
    sub x28, x28, #32
    str d6, [x28]
    str d7, [x28, #16]
    call aac_sincos_f64
    ldr d6, [x28]
    ldr d7, [x28, #16]
    add x28, x28, #32
    ldr x3, [x28], #8
    fcvt s0, d0
    add x16, x19, x3, lsl #2    // movss [rbx + AC_TNS_TMP + rcx*4], xmm0
    add x16, x16, #61440
    str s0, [x16, #640]
    add w3, w3, #1
    b aac_apply_tns.dq_loop

// 2. Levinson-Durbin: reflection[0..order-1] -> LPC[1..order]
aac_apply_tns.levinson:
    ldr w9, [x28]    // order
    mov w3, #1    // m = 1..order
aac_apply_tns.ld_m:
    cmp w3, w9
    b.hi aac_apply_tns.run_ar
    add x16, x19, x3, lsl #2    // movss xmm0, [rbx + AC_TNS_TMP + rcx*4 - 4]  ; r = refl[m-1]
    add x16, x16, #61440
    ldr s0, [x16, #636]
    add x16, x19, x3, lsl #2    // movss [rbx + AC_TNS_STATE + rcx*4], xmm0  ; b[m] = r
    add x16, x16, #61440
    str s0, [x16, #768]
    mov w2, #1    // i = 1..m-1
aac_apply_tns.ld_i:
    cmp w2, w3
    b.hs aac_apply_tns.ld_copy
    mov w8, w3
    sub w8, w8, w2    // m - i
    add x16, x19, x2, lsl #2    // movss xmm1, [rbx + AC_TNS_LPC + rdx*4]
    add x16, x16, #61440
    ldr s1, [x16, #512]
    add x16, x19, x8, lsl #2    // movss xmm2, [rbx + AC_TNS_LPC + rax*4]
    add x16, x16, #61440
    ldr s2, [x16, #512]
    fmul s2, s2, s0
    fadd s1, s1, s2
    add x16, x19, x2, lsl #2    // movss [rbx + AC_TNS_STATE + rdx*4], xmm1
    add x16, x16, #61440
    str s1, [x16, #768]
    add w2, w2, #1
    b aac_apply_tns.ld_i
aac_apply_tns.ld_copy:
    mov w2, #1
aac_apply_tns.ld_cp:
    cmp w2, w3
    b.hi aac_apply_tns.ld_next
    add x16, x19, x2, lsl #2    // movss xmm1, [rbx + AC_TNS_STATE + rdx*4]
    add x16, x16, #61440
    ldr s1, [x16, #768]
    add x16, x19, x2, lsl #2    // movss [rbx + AC_TNS_LPC + rdx*4], xmm1
    add x16, x16, #61440
    str s1, [x16, #512]
    add w2, w2, #1
    b aac_apply_tns.ld_cp
aac_apply_tns.ld_next:
    add w3, w3, #1
    b aac_apply_tns.ld_m

// 3. All-pole AR filter on spec[w*128 + start .. end-1]
aac_apply_tns.run_ar:
    ldr x9, [x28], #8    // order
    ldr x10, [x28], #8    // start
    ldr x5, [x28], #8    // size
    ldr x4, [x28], #8    // filt_ptr

    add x0, x19, #61440    // lea rdi, [rbx + AC_TNS_STATE]
    add x0, x0, #768
    mov w1, #96
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    call mem_zero
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16

    mov w8, w21
    lsl w8, w8, #7    // w * 128
    add w10, w10, w8    // pos = w*128 + start
    mov w3, #1    // inc = +1
    // direction
    ldrb w14, [x4, #2]
    cbz w14, aac_apply_tns.ar_go
    add w10, w10, w5
    sub w10, w10, #1    // pos = end - 1
    mov w3, #-1    // inc = -1
aac_apply_tns.ar_go:
    ldr x4, [x28, #16]    // spec_ptr
aac_apply_tns.ar_loop:
    cmp w5, #0
    b.le aac_apply_tns.f_next
    ldr s0, [x4, x10, lsl #2]    // x
    mov w2, #1
aac_apply_tns.ar_tap:
    cmp w2, w9
    b.hi aac_apply_tns.ar_shift
    add x16, x19, x2, lsl #2    // movss xmm1, [rbx + AC_TNS_LPC + rdx*4]
    add x16, x16, #61440
    ldr s1, [x16, #512]
    add x16, x19, x2, lsl #2    // movss xmm2, [rbx + AC_TNS_STATE + rdx*4 - 4]
    add x16, x16, #61440
    ldr s2, [x16, #764]
    fmul s1, s1, s2
    fsub s0, s0, s1
    add w2, w2, #1
    b aac_apply_tns.ar_tap
aac_apply_tns.ar_shift:
    mov w2, w9
    sub w2, w2, #1
aac_apply_tns.ar_sh:
    cmp w2, #0
    b.le aac_apply_tns.ar_st
    add x16, x19, x2, lsl #2    // movss xmm1, [rbx + AC_TNS_STATE + rdx*4 - 4]
    add x16, x16, #61440
    ldr s1, [x16, #764]
    add x16, x19, x2, lsl #2    // movss [rbx + AC_TNS_STATE + rdx*4], xmm1
    add x16, x16, #61440
    str s1, [x16, #768]
    sub w2, w2, #1
    b aac_apply_tns.ar_sh
aac_apply_tns.ar_st:
    add x16, x19, #61440    // movss [rbx + AC_TNS_STATE], xmm0
    str s0, [x16, #768]
    str s0, [x4, x10, lsl #2]
    add w10, w10, w3
    sub w5, w5, #1
    b aac_apply_tns.ar_loop

aac_apply_tns.f_next:
    add w22, w22, #1
    b aac_apply_tns.f_loop
aac_apply_tns.w_next:
    add w21, w21, #1
    b aac_apply_tns.w_loop
aac_apply_tns.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// IMDCT + Windowing + Overlap-Add for One Channel -> float[1024] in AC_IMDCT_OUT
// ============================================================================

// Internal: aac_synth_channel(rdi=ctx, esi=ch [0 or 1])
// Synthesizes 1024 time-domain float samples into AC_IMDCT_OUT[0..1023]
// and updates AC_OVERLAP{0,1} and AC_PREV_SHP{0,1}.
aac_synth_channel:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
// [rsp+0]  = ch, [rsp+4] = win_seq, [rsp+8] = cur_shp, [rsp+12] = prev_shp
// [rsp+16] = spec_ptr, [rsp+24] = ov_ptr
// [rsp+32] = wl_prev, [rsp+40] = wl_cur

    mov x19, x0
    str w1, [x28]
    add x16, x19, x1, lsl #2    // mov eax, [rbx + AC_WIN_SEQ0 + rsi*4]
    ldr w8, [x16, #84]
    str w8, [x28, #4]
    add x16, x19, x1, lsl #2    // mov eax, [rbx + AC_WIN_SHP0 + rsi*4]
    ldr w8, [x16, #92]
    str w8, [x28, #8]
    add x16, x19, x1, lsl #2    // mov eax, [rbx + AC_PREV_SHP0 + rsi*4]
    ldr w8, [x16, #40]
    str w8, [x28, #12]

// Apply TNS first
    call aac_apply_tns

    ldr w1, [x28]
    add x8, x19, #8192    // lea rax, [rbx + AC_SPEC0]
    add x3, x19, #16384    // lea rcx, [rbx + AC_OVERLAP0]
    cbz w1, aac_synth_channel.chp_ok
    add x8, x19, #12288    // lea rax, [rbx + AC_SPEC1]
    add x3, x19, #20480    // lea rcx, [rbx + AC_OVERLAP1]
aac_synth_channel.chp_ok:
    str x8, [x28, #16]
    str x3, [x28, #24]

    ldr w14, [x28, #4]    // EIGHT_SHORT?
    cmp w14, #2
    b.eq aac_synth_channel.eight_short

// --- Long IMDCT (ONLY_LONG=0, LONG_START=1, LONG_STOP=3) ---
    mov x0, x19
    ldr x1, [x28, #16]
    add x2, x19, #24576    // lea rdx, [rbx + AC_IMDCT_OUT]
    mov w3, #1024
    call aac_imdct

// Select left window pointers (prev_shp) & right window pointers (cur_shp)
    add x21, x19, #45056    // lea r12, [rbx + AC_WIN_LSIN]
    ldr w14, [x28, #12]
    cbz w14, aac_synth_channel.wl_p_ok
    add x21, x19, #49152    // lea r12, [rbx + AC_WIN_LKBD]
aac_synth_channel.wl_p_ok:
    add x22, x19, #45056    // lea r13, [rbx + AC_WIN_LSIN]
    ldr w14, [x28, #8]
    cbz w14, aac_synth_channel.wl_c_ok
    add x22, x19, #49152    // lea r13, [rbx + AC_WIN_LKBD]
aac_synth_channel.wl_c_ok:
    ldr x23, [x28, #24]    // overlap
    add x24, x19, #24576    // lea r15, [rbx + AC_IMDCT_OUT]

// Left half (0..1023): ONLY_LONG & LONG_START use long win; LONG_STOP uses 0/short/1
    ldr w14, [x28, #4]    // LONG_STOP?
    cmp w14, #3
    b.eq aac_synth_channel.left_stop

    mov w3, #0
aac_synth_channel.l_long:
    cmp w3, #1024
    b.hs aac_synth_channel.right_half
    ldr s0, [x24, x3, lsl #2]
    ldr s16, [x21, x3, lsl #2]
    fmul s0, s0, s16
    ldr s16, [x23, x3, lsl #2]
    fadd s0, s0, s16
    str s0, [x24, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.l_long

aac_synth_channel.left_stop:
    add x4, x19, #53248    // lea r8, [rbx + AC_WIN_SSIN]
    ldr w14, [x28, #12]
    cbz w14, aac_synth_channel.ls_ok
    add x4, x19, #53248    // lea r8, [rbx + AC_WIN_SKBD]
    add x4, x4, #512
aac_synth_channel.ls_ok:
// 0..447: out = overlap + 0
    mov w3, #0
aac_synth_channel.ls_0:
    cmp w3, #448
    b.hs aac_synth_channel.ls_1
    ldr s0, [x23, x3, lsl #2]
    str s0, [x24, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.ls_0
aac_synth_channel.ls_1:
// 448..575: out = overlap + imdct * ws_prev[c-448]
    cmp w3, #576
    b.hs aac_synth_channel.ls_2
    sub w8, w3, #448
    ldr s0, [x24, x3, lsl #2]
    ldr s16, [x4, x8, lsl #2]
    fmul s0, s0, s16
    ldr s16, [x23, x3, lsl #2]
    fadd s0, s0, s16
    str s0, [x24, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.ls_1
aac_synth_channel.ls_2:
// 576..1023: out = overlap + imdct * 1.0
    cmp w3, #1024
    b.hs aac_synth_channel.right_half
    ldr s0, [x24, x3, lsl #2]
    ldr s16, [x23, x3, lsl #2]
    fadd s0, s0, s16
    str s0, [x24, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.ls_2

aac_synth_channel.right_half:
// Right half -> overlap[0..1023]
    ldr w14, [x28, #4]    // LONG_START?
    cmp w14, #1
    b.eq aac_synth_channel.right_start

    mov w3, #0
aac_synth_channel.r_long:
    cmp w3, #1024
    b.hs aac_synth_channel.update_shp
    mov w8, #1023
    sub w8, w8, w3
    add x16, x24, x3, lsl #2
    ldr s0, [x16, #4096]
    ldr s16, [x22, x8, lsl #2]
    fmul s0, s0, s16
    str s0, [x23, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.r_long

aac_synth_channel.right_start:
    add x4, x19, #53248    // lea r8, [rbx + AC_WIN_SSIN]
    ldr w14, [x28, #8]
    cbz w14, aac_synth_channel.rs_ok
    add x4, x19, #53248    // lea r8, [rbx + AC_WIN_SKBD]
    add x4, x4, #512
aac_synth_channel.rs_ok:
    mov w3, #0
aac_synth_channel.rs_0:
    cmp w3, #448
    b.hs aac_synth_channel.rs_1
    add x16, x24, x3, lsl #2
    ldr s0, [x16, #4096]
    str s0, [x23, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.rs_0
aac_synth_channel.rs_1:
    cmp w3, #576
    b.hs aac_synth_channel.rs_2
    mov w8, #575
    sub w8, w8, w3    // 127..0
    add x16, x24, x3, lsl #2
    ldr s0, [x16, #4096]
    ldr s16, [x4, x8, lsl #2]
    fmul s0, s0, s16
    str s0, [x23, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.rs_1
aac_synth_channel.rs_2:
    cmp w3, #1024
    b.hs aac_synth_channel.update_shp
    str wzr, [x23, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.rs_2

// --- EIGHT_SHORT_SEQUENCE (8 x 128-pt IMDCT + overlap-add) ---
aac_synth_channel.eight_short:
    add x0, x19, #32768    // lea rdi, [rbx + AC_SHORT_TMP]
    mov w1, #8192
    call mem_zero

    add x21, x19, #53248    // lea r12, [rbx + AC_WIN_SSIN]
    ldr w14, [x28, #12]
    cbz w14, aac_synth_channel.wsp_ok
    add x21, x19, #53248    // lea r12, [rbx + AC_WIN_SKBD]  ; ws_prev
    add x21, x21, #512
aac_synth_channel.wsp_ok:
    add x22, x19, #53248    // lea r13, [rbx + AC_WIN_SSIN]
    ldr w14, [x28, #8]
    cbz w14, aac_synth_channel.wsc_ok
    add x22, x19, #53248    // lea r13, [rbx + AC_WIN_SKBD]  ; ws_cur
    add x22, x22, #512
aac_synth_channel.wsc_ok:
    mov w23, #0    // w = 0..7
aac_synth_channel.es_loop:
    cmp w23, #8
    b.hs aac_synth_channel.es_finish
    mov w8, w23
    lsl w8, w8, #9    // w * 128 * 4
    ldr x1, [x28, #16]
    add x1, x1, x8
    mov x0, x19
    add x2, x19, #24576    // lea rdx, [rbx + AC_IMDCT_OUT]
    mov w3, #128
    call aac_imdct

// Window left (w==0 ? ws_prev : ws_cur) & right (ws_cur reversed) into AC_SHORT_TMP[448 + w*128]
    mov x4, x22    // left win = ws_cur
    cbnz w23, aac_synth_channel.es_wl_ok
    mov x4, x21    // w==0 -> ws_prev
aac_synth_channel.es_wl_ok:
    mov w8, w23
    lsl w8, w8, #7
    add w8, w8, #448    // base = 448 + w*128
    add x5, x19, x8, lsl #2    // lea r9, [rbx + AC_SHORT_TMP + rax*4]
    add x5, x5, #32768
    add x9, x19, #24576    // lea r10, [rbx + AC_IMDCT_OUT]
    mov w3, #0
aac_synth_channel.es_wl:
    cmp w3, #128
    b.hs aac_synth_channel.es_wr_init
    ldr s0, [x9, x3, lsl #2]
    ldr s16, [x4, x3, lsl #2]
    fmul s0, s0, s16
    ldr s16, [x5, x3, lsl #2]
    fadd s0, s0, s16
    str s0, [x5, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.es_wl
aac_synth_channel.es_wr_init:
    mov w3, #0
aac_synth_channel.es_wr:
    cmp w3, #128
    b.hs aac_synth_channel.es_next
    mov w8, #127
    sub w8, w8, w3
    add x16, x9, x3, lsl #2
    ldr s0, [x16, #512]
    ldr s16, [x22, x8, lsl #2]
    fmul s0, s0, s16
    add x16, x5, x3, lsl #2
    ldr s16, [x16, #512]
    fadd s0, s0, s16
    add x16, x5, x3, lsl #2
    str s0, [x16, #512]
    add w3, w3, #1
    b aac_synth_channel.es_wr
aac_synth_channel.es_next:
    add w23, w23, #1
    b aac_synth_channel.es_loop

aac_synth_channel.es_finish:
// out[0..1023] = overlap + short_tmp[0..1023]; overlap = short_tmp[1024..2047]
    ldr x23, [x28, #24]
    add x24, x19, #24576    // lea r15, [rbx + AC_IMDCT_OUT]
    add x4, x19, #32768    // lea r8,  [rbx + AC_SHORT_TMP]
    mov w3, #0
aac_synth_channel.es_oa:
    cmp w3, #1024
    b.hs aac_synth_channel.update_shp
    ldr s0, [x4, x3, lsl #2]
    ldr s16, [x23, x3, lsl #2]
    fadd s0, s0, s16
    str s0, [x24, x3, lsl #2]
    add x16, x4, x3, lsl #2
    ldr s1, [x16, #4096]
    str s1, [x23, x3, lsl #2]
    add w3, w3, #1
    b aac_synth_channel.es_oa

aac_synth_channel.update_shp:
    ldr w1, [x28]
    ldr w8, [x28, #8]
    add x16, x19, x1, lsl #2    // mov [rbx + AC_PREV_SHP0 + rsi*4], eax
    str w8, [x16, #40]

    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// CPE Stereo Tools (M/S Stereo + Intensity Stereo)
// ============================================================================

// Internal: aac_apply_stereo(rdi=ctx)
aac_apply_stereo:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24
// [rsp+0] = is_short, [rsp+4] = max_sfb, [rsp+8] = num_wg

    mov x19, x0
    // cmp dword [rbx + AC_COMMON_WIN], 0
    ldr w14, [x19, #68]
    cbz w14, aac_apply_stereo.done

    mov w8, #0
    ldr w14, [x19, #84]    // cmp dword [rbx + AC_WIN_SEQ0], 2
    cmp w14, #2
    cset w12, eq
    bfi x8, x12, #0, #8
    str w8, [x28]
    ldr w8, [x19, #100]    // mov eax, [rbx + AC_MAX_SFB0]
    str w8, [x28, #4]
    ldr w8, [x19, #108]    // mov eax, [rbx + AC_NUM_WG0]
    str w8, [x28, #8]

    mov w21, #0    // g = 0
    mov w24, #0    // win_base = 0
aac_apply_stereo.st_g:
    ldr w15, [x28, #8]
    cmp w21, w15
    b.hs aac_apply_stereo.done
    add x16, x19, x21    // movzx r14d, byte [rbx + AC_WG_LEN0 + r12]  ; grp_len
    ldrb w23, [x16, #116]

    mov w22, #0    // sfb = 0
aac_apply_stereo.st_sfb:
    ldr w15, [x28, #4]
    cmp w22, w15
    b.hs aac_apply_stereo.st_g_next
    mov w8, w21
    lsl w8, w8, #6
    add w8, w8, w22    // flat_idx
    add x16, x19, x8    // movzx ecx, byte [rbx + AC_SFB_CB1 + rax]  ; cb1
    ldrb w3, [x16, #1536]

// Get [s0, s1)
    ldr w14, [x28]
    cbnz w14, aac_apply_stereo.st_swb_s
    add x16, x19, x22, lsl #1    // movzx r8d, word [rbx + AC_SWB_LONG + r13*2]
    ldrh w4, [x16, #256]
    add x16, x19, x22, lsl #1    // movzx r9d, word [rbx + AC_SWB_LONG + r13*2 + 2]
    ldrh w5, [x16, #258]
    b aac_apply_stereo.st_chk
aac_apply_stereo.st_swb_s:
    add x16, x19, x22, lsl #1    // movzx r8d, word [rbx + AC_SWB_SHORT + r13*2]
    ldrh w4, [x16, #384]
    add x16, x19, x22, lsl #1    // movzx r9d, word [rbx + AC_SWB_SHORT + r13*2 + 2]
    ldrh w5, [x16, #386]

aac_apply_stereo.st_chk:
// Intensity stereo if cb1 == 14 or 15
    cmp w3, #14
    b.eq aac_apply_stereo.do_is
    cmp w3, #15
    b.eq aac_apply_stereo.do_is

// M/S stereo if ms_mask_present != 0 && ms_used[g][sfb] != 0
    // cmp dword [rbx + AC_MS_MASK_PRES], 0
    ldr w14, [x19, #72]
    cbz w14, aac_apply_stereo.st_sfb_next
    // cmp byte [rbx + AC_MS_USED + rax], 0
    add x16, x19, x8
    ldrb w14, [x16, #512]
    cbz w14, aac_apply_stereo.st_sfb_next
// Skip if either channel is NOISE_HCB (13)
    cmp w3, #13
    b.eq aac_apply_stereo.st_sfb_next
    add x16, x19, x8    // cmp byte [rbx + AC_SFB_CB0 + rax], 13
    ldrb w14, [x16, #1024]
    cmp w14, #13
    b.eq aac_apply_stereo.st_sfb_next

    mov w9, #0
aac_apply_stereo.ms_w:
    cmp w9, w23
    b.hs aac_apply_stereo.st_sfb_next
    mov w8, w24
    add w8, w8, w9
    lsl w8, w8, #7
    add w3, w8, w4
    add w2, w8, w5
aac_apply_stereo.ms_l:
    cmp w3, w2
    b.hs aac_apply_stereo.ms_wn
    add x16, x19, x3, lsl #2    // movss xmm0, [rbx + AC_SPEC0 + rcx*4]  ; M
    ldr s0, [x16, #8192]
    add x16, x19, x3, lsl #2    // movss xmm1, [rbx + AC_SPEC1 + rcx*4]  ; S
    ldr s1, [x16, #12288]
    mov v2.s[0], v0.s[0]
    fadd s2, s2, s1    // L = M + S
    fsub s0, s0, s1    // R = M - S
    add x16, x19, x3, lsl #2    // movss [rbx + AC_SPEC0 + rcx*4], xmm2
    str s2, [x16, #8192]
    add x16, x19, x3, lsl #2    // movss [rbx + AC_SPEC1 + rcx*4], xmm0
    str s0, [x16, #12288]
    add w3, w3, #1
    b aac_apply_stereo.ms_l
aac_apply_stereo.ms_wn:
    add w9, w9, #1
    b aac_apply_stereo.ms_w

aac_apply_stereo.do_is:
// scale = is_sign * 2^(-0.25 * is_pos)
    add x16, x19, x8, lsl #1    // movsx edi, word [rbx + AC_SF1 + rax*2]
    ldrsh w0, [x16, #3072]
    neg w0, w0    // -is_pos
    stp x8, x3, [x28, #-16]!
    stp x5, x4, [x28, #-16]!
    call aac_pow2_qtr_f32    // xmm0 = 2^(-0.25 * is_pos)
    ldp x5, x4, [x28], #16
    ldp x8, x3, [x28], #16
// Determine sign: cb1==15 -> +1, cb1==14 -> -1; invert if ms_mask_present==1 && ms_used
    mov w2, #0
    cmp w3, #14
    cset w12, eq
    bfi x2, x12, #0, #8
    ldr w14, [x19, #72]    // cmp dword [rbx + AC_MS_MASK_PRES], 1
    cmp w14, #1
    b.ne aac_apply_stereo.is_sgn
    // cmp byte [rbx + AC_MS_USED + rax], 0
    add x16, x19, x8
    ldrb w14, [x16, #512]
    cbz w14, aac_apply_stereo.is_sgn
    eor w2, w2, #0x1
aac_apply_stereo.is_sgn:
    cbz w2, aac_apply_stereo.is_go
    adrp x16, aac_f32_neg_mask
    ldr q16, [x16, :lo12:aac_f32_neg_mask]
    eor v0.16b, v0.16b, v16.16b
aac_apply_stereo.is_go:
    mov w9, #0
aac_apply_stereo.is_w:
    cmp w9, w23
    b.hs aac_apply_stereo.st_sfb_next
    mov w8, w24
    add w8, w8, w9
    lsl w8, w8, #7
    add w3, w8, w4
    add w2, w8, w5
aac_apply_stereo.is_l:
    cmp w3, w2
    b.hs aac_apply_stereo.is_wn
    add x16, x19, x3, lsl #2    // movss xmm1, [rbx + AC_SPEC0 + rcx*4]
    ldr s1, [x16, #8192]
    fmul s1, s1, s0
    add x16, x19, x3, lsl #2    // movss [rbx + AC_SPEC1 + rcx*4], xmm1
    str s1, [x16, #12288]
    add w3, w3, #1
    b aac_apply_stereo.is_l
aac_apply_stereo.is_wn:
    add w9, w9, #1
    b aac_apply_stereo.is_w

aac_apply_stereo.st_sfb_next:
    add w22, w22, #1
    b aac_apply_stereo.st_sfb
aac_apply_stereo.st_g_next:
    add w24, w24, w23
    add w21, w21, #1
    b aac_apply_stereo.st_g

aac_apply_stereo.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// aac_decode_frame(rdi=ctx_ptr, rsi=frame_ptr, edx=frame_len,
//                  rcx=pcm_out_i16, r8d=max_samples) -> eax (samples_written or -1)
// Decodes one raw AAC-LC frame (raw_data_block) into 16-bit signed PCM.
// Writes 1024 samples for mono or 2048 interleaved L/R samples for stereo.
// ============================================================================
aac_decode_frame:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
// [rsp+0]  = pcm_out_i16
// [rsp+8]  = max_samples
// [rsp+16] = frame_ptr
// [rsp+24] = frame_len

    cbz x1, aac_decode_frame.fail
    cbz x3, aac_decode_frame.fail
    cmp w2, #1
    b.lt aac_decode_frame.fail
    cmp w4, #0
    b.le aac_decode_frame.fail

    str x3, [x28]
    str w4, [x28, #8]
    str x1, [x28, #16]
    str w2, [x28, #24]

    call aac_resolve_ctx
    cbz x8, aac_decode_frame.fail
    mov x19, x8

// Strip optional ADTS header if caller passed ADTS frame directly
    ldr x1, [x28, #16]
    ldr w2, [x28, #24]
    cmp w2, #7
    b.lo aac_decode_frame.bs_go
    ldrb w14, [x1]
    cmp w14, #255
    b.ne aac_decode_frame.bs_go
    ldrb w8, [x1, #1]
    mov w13, #246
    and w8, w8, w13
    cmp w8, #240
    b.ne aac_decode_frame.bs_go
// Valid ADTS header: init ASC if sample_rate == 0, then skip 7 or 9 bytes
    // cmp dword [rbx + AC_SAMPLE_RATE], 0
    ldr w14, [x19, #4]
    cbnz w14, aac_decode_frame.skip_adts
    ldrb w8, [x1, #2]
    lsr w8, w8, #2
    and w8, w8, #0xf    // sfi
    cmp w8, #12
    b.hi aac_decode_frame.skip_adts
    stp x2, x1, [x28, #-16]!
    mov x0, x19
    mov w1, w8
    call aac_setup_swb
    ldp x2, x1, [x28], #16
    ldrb w8, [x1, #2]
    and w8, w8, #0x1
    lsl w8, w8, #2
    ldrb w3, [x1, #3]
    lsr w3, w3, #6
    orr w8, w8, w3
    cmp w8, #1
    b.eq aac_decode_frame.adts_ch
    mov w8, #2
aac_decode_frame.adts_ch:
    str w8, [x19, #12]    // mov [rbx + AC_CHANNELS], eax
aac_decode_frame.skip_adts:
    mov w8, #7
    ldrb w14, [x1, #1]
    tst w14, #0x1
    b.ne aac_decode_frame.adts_off
    mov w8, #9
aac_decode_frame.adts_off:
    cmp w2, w8
    b.lo aac_decode_frame.fail
    add x1, x1, x8
    sub w2, w2, w8

aac_decode_frame.bs_go:
    mov x0, x19
    call aac_bs_init

// Ensure SWB tables initialized (fallback to 44100 Hz stereo if uninit)
    // cmp dword [rbx + AC_NUM_SWB_L], 0
    ldr w14, [x19, #48]
    cbnz w14, aac_decode_frame.swb_ok
    mov x0, x19
    mov w1, #4    // 44100 Hz
    call aac_setup_swb
    mov w14, #2    // mov dword [rbx + AC_CHANNELS], 2
    str w14, [x19, #12]
aac_decode_frame.swb_ok:
    str wzr, [x19, #80]    // mov dword [rbx + AC_CH_DECODED], 0
    str wzr, [x19, #68]    // mov dword [rbx + AC_COMMON_WIN], 0
    str wzr, [x19, #72]    // mov dword [rbx + AC_MS_MASK_PRES], 0

// --- Syntactic Element Loop ---
aac_decode_frame.syn_loop:
    // cmp dword [rbx + AC_BS_EOF], 0
    ldr w14, [x19, #36]
    cbnz w14, aac_decode_frame.synth
    mov x0, x19
    mov w1, #3
    call aac_read_bits    // id_syn_ele
    // cmp dword [rbx + AC_BS_EOF], 0
    ldr w14, [x19, #36]
    cbnz w14, aac_decode_frame.synth

    // ID_SCE
    cbz w8, aac_decode_frame.el_sce
    cmp w8, #1    // ID_CPE
    b.eq aac_decode_frame.el_cpe
    cmp w8, #4    // ID_DSE
    b.eq aac_decode_frame.el_dse
    cmp w8, #6    // ID_FIL
    b.eq aac_decode_frame.el_fil
    cmp w8, #7    // ID_END
    b.eq aac_decode_frame.synth
// Unsupported element (CCE/LFE/PCE): finish cleanly
    b aac_decode_frame.synth

aac_decode_frame.el_sce:
    mov x0, x19
    mov w1, #4
    call aac_read_bits    // element_instance_tag
// Decode into ch0 if not yet decoded, else ch1
    mov w1, #0
    ldr w14, [x19, #80]    // test dword [rbx + AC_CH_DECODED], 1
    tst w14, #0x1
    b.eq aac_decode_frame.sce_go
    mov w1, #1
aac_decode_frame.sce_go:
    str x1, [x28, #-8]!
    mov x0, x19
    mov w2, #0    // common_window = 0
    call aac_decode_ics
    ldr x3, [x28], #8
    cbnz w8, aac_decode_frame.fail
    add x16, x19, #80    // bts dword [rbx + AC_CH_DECODED], ecx
    asr w11, w3, #5
    add x16, x16, w11, sxtw #2
    ldr w14, [x16]
    lsr w15, w14, w3
    and w15, w15, #1
    mov w12, #1
    lsl w12, w12, w3
    orr w14, w14, w12
    str w14, [x16]
    b aac_decode_frame.syn_loop

aac_decode_frame.el_cpe:
    mov x0, x19
    mov w1, #4
    call aac_read_bits    // element_instance_tag
    mov x0, x19
    call aac_read_bit    // common_window
    str w8, [x19, #68]    // mov [rbx + AC_COMMON_WIN], eax
    str wzr, [x19, #72]    // mov dword [rbx + AC_MS_MASK_PRES], 0
    cbz w8, aac_decode_frame.cpe_ics

// Parse shared ics_info into ch0 and copy to ch1
    mov x0, x19
    mov w1, #0
    call aac_parse_ics_info
    cbnz w8, aac_decode_frame.fail
    ldr w8, [x19, #84]    // mov eax, [rbx + AC_WIN_SEQ0]
    str w8, [x19, #88]    // mov [rbx + AC_WIN_SEQ1], eax
    ldr w8, [x19, #92]    // mov eax, [rbx + AC_WIN_SHP0]
    str w8, [x19, #96]    // mov [rbx + AC_WIN_SHP1], eax
    ldr w8, [x19, #100]    // mov eax, [rbx + AC_MAX_SFB0]
    str w8, [x19, #104]    // mov [rbx + AC_MAX_SFB1], eax
    ldr w8, [x19, #108]    // mov eax, [rbx + AC_NUM_WG0]
    str w8, [x19, #112]    // mov [rbx + AC_NUM_WG1], eax
    ldr x8, [x19, #116]    // mov rax, [rbx + AC_WG_LEN0]
    str x8, [x19, #124]    // mov [rbx + AC_WG_LEN1], rax

// ms_mask_present (2 bits)
    mov x0, x19
    mov w1, #2
    call aac_read_bits
    str w8, [x19, #72]    // mov [rbx + AC_MS_MASK_PRES], eax
    cmp w8, #1
    b.eq aac_decode_frame.ms_read
    cmp w8, #2
    b.eq aac_decode_frame.ms_all1
    b aac_decode_frame.cpe_ics

aac_decode_frame.ms_all1:
    add x0, x19, #512    // lea rdi, [rbx + AC_MS_USED]
    mov w3, #512
aac_decode_frame.ms1_l:
    mov w14, #1
    add x16, x0, x3
    strb w14, [x16, #-1]
    subs w3, w3, #1
    b.ne aac_decode_frame.ms1_l
    b aac_decode_frame.cpe_ics

aac_decode_frame.ms_read:
    add x0, x19, #512    // lea rdi, [rbx + AC_MS_USED]
    mov w1, #512
    call mem_zero
    mov w21, #0    // g = 0
aac_decode_frame.msr_g:
    ldr w15, [x19, #108]    // cmp r12d, [rbx + AC_NUM_WG0]
    cmp w21, w15
    b.hs aac_decode_frame.cpe_ics
    mov w22, #0    // sfb = 0
aac_decode_frame.msr_s:
    ldr w15, [x19, #100]    // cmp r13d, [rbx + AC_MAX_SFB0]
    cmp w22, w15
    b.hs aac_decode_frame.msr_gn
    mov x0, x19
    call aac_read_bit
    mov w3, w21
    lsl w3, w3, #6
    add w3, w3, w22
    add x16, x19, x3    // mov [rbx + AC_MS_USED + rcx], al
    strb w8, [x16, #512]
    add w22, w22, #1
    b aac_decode_frame.msr_s
aac_decode_frame.msr_gn:
    add w21, w21, #1
    b aac_decode_frame.msr_g

aac_decode_frame.cpe_ics:
    mov x0, x19
    mov w1, #0
    ldr w2, [x19, #68]    // mov edx, [rbx + AC_COMMON_WIN]
    call aac_decode_ics
    cbnz w8, aac_decode_frame.fail
    mov x0, x19
    mov w1, #1
    ldr w2, [x19, #68]    // mov edx, [rbx + AC_COMMON_WIN]
    call aac_decode_ics
    cbnz w8, aac_decode_frame.fail
    mov x0, x19
    call aac_apply_stereo
    ldr w14, [x19, #80]    // or dword [rbx + AC_CH_DECODED], 3
    orr w14, w14, #0x3
    str w14, [x19, #80]
    b aac_decode_frame.syn_loop

aac_decode_frame.el_fil:
    mov x0, x19
    mov w1, #4
    call aac_read_bits    // count
    cmp w8, #15
    b.ne aac_decode_frame.fil_skip
    mov x0, x19
    mov w1, #8
    call aac_read_bits
    add w8, w8, #14
aac_decode_frame.fil_skip:
    lsl w8, w8, #3
    ldr w14, [x19, #28]    // add [rbx + AC_BS_BITPOS], eax
    add w14, w14, w8
    str w14, [x19, #28]
    b aac_decode_frame.syn_loop

aac_decode_frame.el_dse:
    mov x0, x19
    mov w1, #4
    call aac_read_bits    // tag
    mov x0, x19
    call aac_read_bit    // align_flag
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, #8
    call aac_read_bits    // cnt
    cmp w8, #255
    b.ne aac_decode_frame.dse_al
    mov x0, x19
    mov w1, #8
    call aac_read_bits
    add w8, w8, #255
aac_decode_frame.dse_al:
    ldr x3, [x28], #8
    cbz w3, aac_decode_frame.dse_sk
    ldr w2, [x19, #28]    // mov edx, [rbx + AC_BS_BITPOS]
    add w2, w2, #7
    and w2, w2, #0xfffffff8
    str w2, [x19, #28]    // mov [rbx + AC_BS_BITPOS], edx
aac_decode_frame.dse_sk:
    lsl w8, w8, #3
    ldr w14, [x19, #28]    // add [rbx + AC_BS_BITPOS], eax
    add w14, w14, w8
    str w14, [x19, #28]
    b aac_decode_frame.syn_loop

// --- Synthesize Decoded Channels & Convert to Clamped int16 PCM ---
aac_decode_frame.synth:
    ldr w8, [x19, #80]    // mov eax, [rbx + AC_CH_DECODED]
    cbz w8, aac_decode_frame.fail

    ldr x21, [x28]    // pcm_out
    ldr w22, [x28, #8]    // max_samples

// Determine output channel count: 2 if both channels decoded or AC_CHANNELS==2
    mov w23, #1
    ldr w14, [x19, #80]    // test dword [rbx + AC_CH_DECODED], 2
    tst w14, #0x2
    b.ne aac_decode_frame.is_stereo
    ldr w14, [x19, #12]    // cmp dword [rbx + AC_CHANNELS], 2
    cmp w14, #2
    b.ne aac_decode_frame.mono_out

aac_decode_frame.is_stereo:
    mov w23, #2
// Synthesize ch0 -> write to even indices pcm_out[2*i]
    mov x0, x19
    mov w1, #0
    call aac_synth_channel
    adrp x16, aac_f32_min_i16
    ldr s6, [x16, :lo12:aac_f32_min_i16]
    adrp x16, aac_f32_max_i16
    ldr s7, [x16, :lo12:aac_f32_max_i16]
    mov w24, w22
    lsr w24, w24, #1    // max stereo frames
    cmp w24, #1024
    b.ls aac_decode_frame.st0_ok
    mov w24, #1024
aac_decode_frame.st0_ok:
    mov w3, #0
aac_decode_frame.st0_l:
    cmp w3, w24
    b.hs aac_decode_frame.st1_go
    add x16, x19, x3, lsl #2    // movss xmm0, [rbx + AC_IMDCT_OUT + rcx*4]
    add x16, x16, #24576
    ldr s0, [x16, #0]
    fcmgt s17, s0, s6
    bsl v17.8b, v0.8b, v6.8b
    fmov s0, s17
    fcmgt s17, s7, s0
    bsl v17.8b, v0.8b, v7.8b
    fmov s0, s17
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtns w8, s0
    tbnz w12, #31, .Lt2
    mov w8, #0x80000000
.Lt2:
    add x16, x21, x3, lsl #2
    strh w8, [x16]
    ldr w14, [x19, #80]    // test dword [rbx + AC_CH_DECODED], 2
    tst w14, #0x2
    b.ne aac_decode_frame.st0_n
    add x16, x21, x3, lsl #2    // duplicate mono into R if ch1 absent
    strh w8, [x16, #2]
aac_decode_frame.st0_n:
    add w3, w3, #1
    b aac_decode_frame.st0_l

aac_decode_frame.st1_go:
    ldr w14, [x19, #80]    // test dword [rbx + AC_CH_DECODED], 2
    tst w14, #0x2
    b.eq aac_decode_frame.st_ret
    mov x0, x19
    mov w1, #1
    call aac_synth_channel
    adrp x16, aac_f32_min_i16
    ldr s6, [x16, :lo12:aac_f32_min_i16]
    adrp x16, aac_f32_max_i16
    ldr s7, [x16, :lo12:aac_f32_max_i16]
    mov w3, #0
aac_decode_frame.st1_l:
    cmp w3, w24
    b.hs aac_decode_frame.st_ret
    add x16, x19, x3, lsl #2    // movss xmm0, [rbx + AC_IMDCT_OUT + rcx*4]
    add x16, x16, #24576
    ldr s0, [x16, #0]
    fcmgt s17, s0, s6
    bsl v17.8b, v0.8b, v6.8b
    fmov s0, s17
    fcmgt s17, s7, s0
    bsl v17.8b, v0.8b, v7.8b
    fmov s0, s17
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtns w8, s0
    tbnz w12, #31, .Lt3
    mov w8, #0x80000000
.Lt3:
    add x16, x21, x3, lsl #2
    strh w8, [x16, #2]
    add w3, w3, #1
    b aac_decode_frame.st1_l
aac_decode_frame.st_ret:
    mov w8, w24
    lsl w8, w8, #1    // total int16 samples written
    b aac_decode_frame.out

aac_decode_frame.mono_out:
    mov x0, x19
    mov w1, #0
    call aac_synth_channel
    adrp x16, aac_f32_min_i16
    ldr s6, [x16, :lo12:aac_f32_min_i16]
    adrp x16, aac_f32_max_i16
    ldr s7, [x16, :lo12:aac_f32_max_i16]
    mov w24, w22
    cmp w24, #1024
    b.ls aac_decode_frame.mo_ok
    mov w24, #1024
aac_decode_frame.mo_ok:
    mov w3, #0
aac_decode_frame.mo_l:
    cmp w3, w24
    b.hs aac_decode_frame.mo_ret
    add x16, x19, x3, lsl #2    // movss xmm0, [rbx + AC_IMDCT_OUT + rcx*4]
    add x16, x16, #24576
    ldr s0, [x16, #0]
    fcmgt s17, s0, s6
    bsl v17.8b, v0.8b, v6.8b
    fmov s0, s17
    fcmgt s17, s7, s0
    bsl v17.8b, v0.8b, v7.8b
    fmov s0, s17
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtns w8, s0
    tbnz w12, #31, .Lt4
    mov w8, #0x80000000
.Lt4:
    strh w8, [x21, x3, lsl #1]
    add w3, w3, #1
    b aac_decode_frame.mo_l
aac_decode_frame.mo_ret:
    mov w8, w24
    b aac_decode_frame.out

aac_decode_frame.fail:
    mov w8, #-1
aac_decode_frame.out:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// aac_decode_adts(rdi=adts_ptr, rsi=adts_len, rdx=pcm_out_ptr_ptr,
//                 rcx=out_samples_ptr, r8=out_rate_ptr, r9=out_ch_ptr)
// -> eax = 0 ok, -1 err
// Decodes an entire ADTS AAC-LC stream into a newly mem_alloc_pages'd s16le buffer.
// ============================================================================
aac_decode_adts:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72
// [rsp+0]  = adts_ptr, [rsp+8] = adts_len
// [rsp+16] = pcm_out_ptr_ptr, [rsp+24] = out_samples_ptr
// [rsp+32] = out_rate_ptr, [rsp+40] = out_ch_ptr
// [rsp+48] = ctx_ptr, [rsp+56] = pcm_buf, [rsp+64] = pcm_cap_samples (d), [rsp+68] = ch (d)

    cbz x0, aac_decode_adts.fail
    cmp x1, #7
    b.lo aac_decode_adts.fail
    cbz x2, aac_decode_adts.fail

    str x0, [x28]
    str x1, [x28, #8]
    str x2, [x28, #16]
    str x3, [x28, #24]
    str x4, [x28, #32]
    str x5, [x28, #40]

// Pass 1: count valid ADTS frames and read header config from frame 0
    mov x21, x0
    add x22, x0, x1
    mov w23, #0    // frame_count = 0
    mov w14, #2    // default ch
    str w14, [x28, #68]
    mov w24, #0    // sfi_first = 4
    mov w24, #4
aac_decode_adts.cnt_loop:
    add x8, x21, #7
    cmp x8, x22
    b.hi aac_decode_adts.cnt_done
    ldrb w14, [x21]
    cmp w14, #255
    b.ne aac_decode_adts.cnt_sync_inc
    ldrb w8, [x21, #1]
    mov w13, #246
    and w8, w8, w13
    cmp w8, #240
    b.ne aac_decode_adts.cnt_sync_inc
// frame_length = ((b3 & 3) << 11) | (b4 << 3) | (b5 >> 5)
    ldrb w8, [x21, #3]
    and w8, w8, #0x3
    lsl w8, w8, #11
    ldrb w3, [x21, #4]
    lsl w3, w3, #3
    orr w8, w8, w3
    ldrb w3, [x21, #5]
    lsr w3, w3, #5
    orr w8, w8, w3
    cmp w8, #7
    b.lo aac_decode_adts.cnt_done
    add x3, x21, x8
    cmp x3, x22
    b.hi aac_decode_adts.cnt_done
    cbnz w23, aac_decode_adts.cnt_next
// Record sfi and channels from first ADTS header
    ldrb w3, [x21, #2]
    lsr w3, w3, #2
    and w3, w3, #0xf
    cmp w3, #12
    b.hi aac_decode_adts.cnt_next
    mov w24, w3
    ldrb w3, [x21, #2]
    and w3, w3, #0x1
    lsl w3, w3, #2
    ldrb w2, [x21, #3]
    lsr w2, w2, #6
    orr w3, w3, w2
    cmp w3, #1
    b.eq aac_decode_adts.cnt_ch
    mov w3, #2
aac_decode_adts.cnt_ch:
    str w3, [x28, #68]
aac_decode_adts.cnt_next:
    add x21, x21, x8
    add w23, w23, #1
    b aac_decode_adts.cnt_loop
aac_decode_adts.cnt_sync_inc:
    add x21, x21, #1
    b aac_decode_adts.cnt_loop

aac_decode_adts.cnt_done:
    cbz w23, aac_decode_adts.fail

// Allocate AAC ctx & output PCM buffer
    call aac_ctx_new
    cbz x8, aac_decode_adts.fail
    str x8, [x28, #48]
    mov x19, x8

// Configure ctx with 2-byte synthesized ASC: (aot=2<<11) | (sfi<<7) | (ch<<3)
    mov w8, #4096
    mov w3, w24
    lsl w3, w3, #7
    orr w8, w8, w3
    ldr w3, [x28, #68]
    lsl w3, w3, #3
    orr w8, w8, w3
    rev16 w14, w8    // big-endian 2 bytes
    bfi x8, x14, #0, #16
    str x8, [x28, #-8]!
    mov x0, x19
    mov x1, x28
    mov w2, #2
    call aac_init_asc
    ldr x3, [x28], #8
    cbnz w8, aac_decode_adts.fail_ctx

// Allocate PCM buffer: frame_count * 1024 * ch * 2 bytes
    mov w8, w23
    lsl w8, w8, #10
    ldr w14, [x28, #68]    // total_cap_samples
    mul w8, w14, w8
    str w8, [x28, #64]
    mov x0, x8
    lsl x0, x0, #1    // bytes
    add x0, x0, #4095
    and x0, x0, #0xfffffffffffff000
    call mem_alloc_pages
    cbz x8, aac_decode_adts.fail_ctx
    str x8, [x28, #56]

// Pass 2: decode all ADTS frames sequentially
    ldr x21, [x28]
    mov x22, x21
    ldr x15, [x28, #8]
    add x22, x22, x15
    mov w23, #0    // total_samples_written = 0
aac_decode_adts.dec_loop:
    add x8, x21, #7
    cmp x8, x22
    b.hi aac_decode_adts.dec_done
    ldrb w14, [x21]
    cmp w14, #255
    b.ne aac_decode_adts.dec_inc
    ldrb w8, [x21, #1]
    mov w13, #246
    and w8, w8, w13
    cmp w8, #240
    b.ne aac_decode_adts.dec_inc
    ldrb w24, [x21, #3]
    and w24, w24, #0x3
    lsl w24, w24, #11
    ldrb w3, [x21, #4]
    lsl w3, w3, #3
    orr w24, w24, w3
    ldrb w3, [x21, #5]
    lsr w3, w3, #5
    orr w24, w24, w3
    cmp w24, #7
    b.lo aac_decode_adts.dec_done
    add x3, x21, x24
    cmp x3, x22
    b.hi aac_decode_adts.dec_done

    mov w8, #7
    ldrb w14, [x21, #1]
    tst w14, #0x1
    b.ne aac_decode_adts.hdr_ok
    mov w8, #9
aac_decode_adts.hdr_ok:
    ldr w4, [x28, #64]
    subs w4, w4, w23
    b.le aac_decode_adts.dec_done
    mov x0, x19
    add x1, x21, x8
    mov w2, w24
    sub w2, w2, w8
    ldr x3, [x28, #56]
    add x3, x3, x23, lsl #1
    call aac_decode_frame
    cmp w8, #0
    b.le aac_decode_adts.dec_next
    add w23, w23, w8
aac_decode_adts.dec_next:
    add x21, x21, x24
    b aac_decode_adts.dec_loop
aac_decode_adts.dec_inc:
    add x21, x21, #1
    b aac_decode_adts.dec_loop

aac_decode_adts.dec_done:
    ldr x8, [x28, #16]
    ldr x3, [x28, #56]
    str x3, [x8]
    ldr x8, [x28, #24]
    cbz x8, aac_decode_adts.no_os
    str w23, [x8]
aac_decode_adts.no_os:
    ldr x8, [x28, #32]
    cbz x8, aac_decode_adts.no_or
    ldr w3, [x19, #4]    // mov ecx, [rbx + AC_SAMPLE_RATE]
    str w3, [x8]
aac_decode_adts.no_or:
    ldr x8, [x28, #40]
    cbz x8, aac_decode_adts.cleanup
    ldr w3, [x19, #12]    // mov ecx, [rbx + AC_CHANNELS]
    str w3, [x8]
aac_decode_adts.cleanup:
    mov x0, x19
    call aac_ctx_free
    mov w8, #0
    b aac_decode_adts.out

aac_decode_adts.fail_ctx:
    ldr x0, [x28, #48]
    call aac_ctx_free
aac_decode_adts.fail:
    mov w8, #-1
aac_decode_adts.out:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

