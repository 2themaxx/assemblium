; src/render/aac.asm - Pure x86-64 ISO/IEC 14496-3 AAC-LC Audio Decoder
; Supports raw MP4 AAC-LC frames (AudioSpecificConfig / esds) and ADTS streams.
; Implements SCE/CPE, common_window, ONLY_LONG/LONG_START/EIGHT_SHORT/LONG_STOP,
; section & scalefactor canonical Huffman decoding, all 11 spectral codebooks
; (signed/unsigned 4-tuple & 2-tuple + escape), pulse data, inverse quantization,
; M/S & Intensity stereo, PNS, TNS all-pole filtering, fast N/4-FFT IMDCT
; (1024-point & 128-point), and sine/KBD overlap-add -> clamped s16le PCM.
; Zero C, zero libc, zero external libraries.

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_zero, mem_copy

; ============================================================================
; Constants & Context Layout (65536 bytes = 64 KB)
; ============================================================================
%define AAC_CTX_SIZE            65536
%define AAC_MAGIC_VAL           0x41414332

; Header & config (0..255)
%define AC_MAGIC                0       ; dword
%define AC_SAMPLE_RATE          4       ; dword
%define AC_SFI                  8       ; dword (0..12)
%define AC_CHANNELS             12      ; dword (1 or 2)
%define AC_BS_PTR               16      ; qword
%define AC_BS_LEN               24      ; dword
%define AC_BS_BITPOS            28      ; dword
%define AC_BS_BITLEN            32      ; dword
%define AC_BS_EOF               36      ; dword
%define AC_PREV_SHP0            40      ; dword (0=sine, 1=kbd)
%define AC_PREV_SHP1            44      ; dword
%define AC_NUM_SWB_L            48      ; dword
%define AC_NUM_SWB_S            52      ; dword
%define AC_TNS_MAX_L            56      ; dword
%define AC_TNS_MAX_S            60      ; dword
%define AC_CUR_CH               64      ; dword (0 or 1)
%define AC_COMMON_WIN           68      ; dword
%define AC_MS_MASK_PRES         72      ; dword
%define AC_PRNG                 76      ; dword
%define AC_CH_DECODED           80      ; dword (bitmask)
%define AC_WIN_SEQ0             84      ; dword
%define AC_WIN_SEQ1             88      ; dword
%define AC_WIN_SHP0             92      ; dword
%define AC_WIN_SHP1             96      ; dword
%define AC_MAX_SFB0             100     ; dword
%define AC_MAX_SFB1             104     ; dword
%define AC_NUM_WG0              108     ; dword
%define AC_NUM_WG1              112     ; dword
%define AC_WG_LEN0              116     ; 8 bytes
%define AC_WG_LEN1              124     ; 8 bytes
%define AC_GGAIN0               132     ; dword
%define AC_GGAIN1               136     ; dword
%define AC_PULSE_PRES           140     ; dword
%define AC_PULSE_NUM            144     ; dword
%define AC_PULSE_SFB            148     ; dword
%define AC_PULSE_OFF            152     ; 4 bytes
%define AC_PULSE_AMP            156     ; 4 bytes
%define AC_TABLES_READY         160     ; dword

; SWB cumulative offset tables (256..511)
%define AC_SWB_LONG             256     ; 56 words (112 B)
%define AC_SWB_SHORT            384     ; 20 words (40 B)

; Per-channel SFB codebooks, scalefactors & M/S mask (512..4095)
%define AC_MS_USED              512     ; 512 bytes (8 * 64)
%define AC_SFB_CB0              1024    ; 512 bytes (8 * 64)
%define AC_SFB_CB1              1536    ; 512 bytes (8 * 64)
%define AC_SF0                  2048    ; 1024 bytes (8 * 64 int16)
%define AC_SF1                  3072    ; 1024 bytes (8 * 64 int16)

; TNS state per channel (4096..6143, 1024 bytes each)
; Layout: +0 tns_present(d), +4 n_filt[8](8B), +16 filt[8][3] (stride 32B/filt, 96B/win)
; Filter entry (32B): +0 length(b), +1 order(b), +2 dir(b), +3 coef_res(b), +4 coef[20](20 sbytes)
%define AC_TNS0                 4096
%define AC_TNS1                 5120
%define TNS_CH_STRIDE           1024
%define TNS_FILT_OFF            16
%define TNS_WIN_STRIDE          96
%define TNS_FILT_STRIDE         32

; Float DSP buffers (8192..65535)
%define AC_SPEC0                8192    ; 1024 floats (4096 B)
%define AC_SPEC1                12288   ; 1024 floats (4096 B)
%define AC_OVERLAP0             16384   ; 1024 floats (4096 B)
%define AC_OVERLAP1             20480   ; 1024 floats (4096 B)
%define AC_IMDCT_OUT            24576   ; 2048 floats (8192 B)
%define AC_SHORT_TMP            32768   ; 2048 floats (8192 B) (also int32 qspec[1024])
%define AC_FFT_RE               40960   ; 512 floats (2048 B)
%define AC_FFT_IM               43008   ; 512 floats (2048 B)
%define AC_WIN_LSIN             45056   ; 1024 floats (4096 B)
%define AC_WIN_LKBD             49152   ; 1024 floats (4096 B)
%define AC_WIN_SSIN             53248   ; 128 floats (512 B)
%define AC_WIN_SKBD             53760   ; 128 floats (512 B)
%define AC_TWID_L_COS           54272   ; 512 floats (2048 B)
%define AC_TWID_L_SIN           56320   ; 512 floats (2048 B)
%define AC_TWID_S_COS           58368   ; 64 floats (256 B)
%define AC_TWID_S_SIN           58624   ; 64 floats (256 B)
%define AC_FFT_COS              58880   ; 256 floats (1024 B)
%define AC_FFT_SIN              59904   ; 256 floats (1024 B)
%define AC_POW43_TBL            60928   ; 256 floats (1024 B)
%define AC_TNS_LPC              61952   ; 32 floats (128 B)
%define AC_TNS_TMP              62080   ; 32 floats (128 B)
%define AC_TNS_STATE            62208   ; 32 floats (128 B)

section .bss
align 8
g_aac_default_ctx:  resq 1

section .rodata
align 16
aac_f64_neg_mask:   dq 0x8000000000000000, 0
aac_f64_abs_mask:   dq 0x7FFFFFFFFFFFFFFF, 0
aac_f32_neg_mask:   dd 0x80000000, 0, 0, 0

align 8
aac_f64_pi:         dq 3.14159265358979323846
aac_f64_2pi:        dq 6.28318530717958647692
aac_f64_half_pi:    dq 1.57079632679489661923
aac_f64_inv_2pi:    dq 0.15915494309189533577
aac_f64_one:        dq 1.0
aac_f64_half:       dq 0.5
aac_f64_two:        dq 2.0
aac_f64_three:      dq 3.0
aac_f64_four:       dq 4.0
aac_f64_six:        dq 6.0
aac_f64_eighth:     dq 0.125
aac_f64_sin_c3:     dq -0.16666666666666666
aac_f64_sin_c5:     dq  0.008333333333333333
aac_f64_sin_c7:     dq -0.0001984126984126984
aac_f64_sin_c9:     dq  2.755731922398589e-6
aac_f64_sin_c11:    dq -2.505210838544172e-8
aac_f64_cos_c2:     dq -0.5
aac_f64_cos_c4:     dq  0.041666666666666664
aac_f64_cos_c6:     dq -0.001388888888888889
aac_f64_cos_c8:     dq  2.48015873015873e-5
aac_f64_cos_c10:    dq -2.755731922398589e-7
aac_f64_cos_c12:    dq  2.08767569878681e-9
aac_f64_pow2_frac:
    dq 1.0
    dq 1.18920711500272106672   ; 2^0.25
    dq 1.41421356237309504880   ; 2^0.50
    dq 1.68179283050742908606   ; 2^0.75

align 4
aac_f32_min_i16:    dd -32768.0
aac_f32_max_i16:    dd  32767.0
aac_f32_inv_1024:   dd  0.0009765625   ; 2 / 2048
aac_f32_inv_128:    dd  0.0078125      ; 2 / 256
aac_f32_pns_scale:  dd  4.65661287e-10 ; 1 / 2^31

; ISO/IEC 14496-3 Sampling Frequency Table (indices 0..12)
aac_sample_rates:
    dd 96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050
    dd 16000, 12000, 11025, 8000, 7350

aac_tns_max_1024:
    db 31, 31, 34, 40, 42, 51, 46, 46, 42, 42, 42, 39, 39
aac_tns_max_128:
    db  9,  9, 10, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14

; Map sfi (0..12) -> swb_l index (0..6) and swb_s index (0..4)
aac_sfi_to_swbl:    db 0, 0, 1, 2, 2, 3, 4, 4, 5, 5, 5, 6, 6
aac_sfi_to_swbs:    db 0, 0, 0, 1, 1, 1, 2, 2, 3, 3, 3, 4, 4

; Canonical Huffman Codebook Descriptors (cb=0 is SF, cb=1..11 spectral)
; Relative offsets from aac_hcb_base (0 relocations across elf64/win64/macho64!)
align 4
aac_hcb_cnt_off:
    dd aac_hcb_sf_cnt - aac_hcb_base
    dd aac_hcb_1_cnt  - aac_hcb_base
    dd aac_hcb_2_cnt  - aac_hcb_base
    dd aac_hcb_3_cnt  - aac_hcb_base
    dd aac_hcb_4_cnt  - aac_hcb_base
    dd aac_hcb_5_cnt  - aac_hcb_base
    dd aac_hcb_6_cnt  - aac_hcb_base
    dd aac_hcb_7_cnt  - aac_hcb_base
    dd aac_hcb_8_cnt  - aac_hcb_base
    dd aac_hcb_9_cnt  - aac_hcb_base
    dd aac_hcb_10_cnt - aac_hcb_base
    dd aac_hcb_11_cnt - aac_hcb_base

aac_hcb_sym_off:
    dd aac_hcb_sf_sym - aac_hcb_base
    dd aac_hcb_1_sym  - aac_hcb_base
    dd aac_hcb_2_sym  - aac_hcb_base
    dd aac_hcb_3_sym  - aac_hcb_base
    dd aac_hcb_4_sym  - aac_hcb_base
    dd aac_hcb_5_sym  - aac_hcb_base
    dd aac_hcb_6_sym  - aac_hcb_base
    dd aac_hcb_7_sym  - aac_hcb_base
    dd aac_hcb_8_sym  - aac_hcb_base
    dd aac_hcb_9_sym  - aac_hcb_base
    dd aac_hcb_10_sym - aac_hcb_base
    dd aac_hcb_11_sym - aac_hcb_base

aac_hcb_maxlen:
    db 19, 11, 9, 16, 12, 13, 11, 12, 10, 15, 12, 12

; SWB table relative offsets from aac_hcb_base & counts
align 4
aac_swbl_off:
    dd aac_swb_offset_1024_96 - aac_hcb_base
    dd aac_swb_offset_1024_64 - aac_hcb_base
    dd aac_swb_offset_1024_48 - aac_hcb_base
    dd aac_swb_offset_1024_32 - aac_hcb_base
    dd aac_swb_offset_1024_24 - aac_hcb_base
    dd aac_swb_offset_1024_16 - aac_hcb_base
    dd aac_swb_offset_1024_8  - aac_hcb_base
aac_swbl_cnt: db 41, 47, 49, 51, 47, 43, 40

align 4
aac_swbs_off:
    dd aac_swb_offset_128_96 - aac_hcb_base
    dd aac_swb_offset_128_48 - aac_hcb_base
    dd aac_swb_offset_128_24 - aac_hcb_base
    dd aac_swb_offset_128_16 - aac_hcb_base
    dd aac_swb_offset_128_8  - aac_hcb_base
aac_swbs_cnt: db 12, 14, 15, 15, 15

; ============================================================================
; Compact ISO/IEC 14496-3 Canonical Huffman Codebooks + SWB Width Tables
; ============================================================================
align 2
aac_hcb_base:
aac_hcb_sf_cnt: db 1, 0, 1, 3, 2, 4, 3, 5, 4, 6, 6, 6, 5, 8, 4, 7, 3, 7, 46
aac_hcb_sf_sym:
    db 60, 59, 61, 58, 62, 57, 63, 56, 64, 55, 65, 66, 54, 67, 53, 68
    db 52, 69, 51, 70, 50, 49, 71, 72, 48, 73, 47, 74, 46, 76, 75, 77
    db 78, 45, 43, 44, 79, 42, 41, 80, 40, 81, 39, 82, 38, 83, 37, 35
    db 85, 33, 36, 34, 84, 32, 87, 89, 30, 31, 86, 29, 26, 27, 28, 24
    db 88, 25, 22, 23, 90, 21, 19, 3, 1, 2, 0, 98, 99, 100, 101, 102
    db 117, 97, 91, 92, 93, 94, 95, 96, 104, 111, 112, 113, 114, 115, 116, 110
    db 105, 106, 107, 108, 109, 118, 6, 8, 9, 10, 5, 103, 120, 119, 4, 7
    db 15, 16, 18, 20, 17, 11, 12, 14, 13
aac_hcb_1_cnt: db 1, 0, 0, 0, 8, 0, 24, 0, 24, 8, 16
aac_hcb_1_sym:
    db 40, 67, 13, 39, 49, 41, 37, 43, 31, 58, 22, 38, 46, 34, 42, 76
    db 36, 4, 28, 64, 48, 16, 44, 70, 32, 52, 50, 10, 68, 12, 66, 14
    db 30, 73, 19, 61, 51, 47, 35, 33, 55, 65, 45, 25, 15, 7, 29, 59
    db 57, 21, 1, 27, 53, 69, 77, 23, 79, 5, 9, 75, 63, 11, 3, 17
    db 71, 60, 20, 24, 56, 80, 8, 72, 6, 0, 74, 62, 26, 18, 2, 54
    db 78
aac_hcb_2_cnt: db 0, 0, 1, 1, 7, 24, 15, 19, 14
aac_hcb_2_sym:
    db 40, 67, 13, 41, 37, 39, 31, 43, 49, 34, 22, 46, 42, 48, 38, 12
    db 58, 64, 4, 36, 70, 68, 32, 16, 50, 28, 14, 30, 10, 76, 52, 44
    db 66, 47, 65, 19, 33, 61, 75, 71, 25, 29, 79, 15, 1, 11, 55, 73
    db 59, 21, 7, 17, 5, 3, 27, 69, 63, 45, 53, 23, 9, 51, 57, 35
    db 77, 60, 20, 56, 0, 24, 26, 80, 6, 62, 18, 8, 72, 54, 2, 74
    db 78
aac_hcb_3_cnt: db 1, 0, 0, 4, 2, 6, 3, 5, 15, 15, 8, 9, 3, 3, 5, 2
aac_hcb_3_sym:
    db 0, 27, 1, 9, 3, 36, 4, 12, 10, 30, 13, 28, 39, 40, 31, 37
    db 54, 2, 5, 63, 48, 7, 16, 45, 14, 66, 6, 21, 15, 18, 11, 57
    db 49, 22, 42, 43, 46, 33, 34, 19, 67, 41, 64, 32, 8, 17, 75, 51
    db 29, 55, 25, 72, 52, 38, 58, 44, 76, 24, 23, 35, 73, 69, 78, 26
    db 79, 70, 50, 53, 20, 60, 47, 61, 68, 65, 80, 77, 71, 59, 56, 74
    db 62
aac_hcb_4_cnt: db 0, 0, 0, 10, 6, 0, 9, 21, 8, 14, 11, 2
aac_hcb_4_sym:
    db 40, 13, 37, 39, 31, 27, 36, 0, 4, 30, 28, 12, 1, 10, 3, 9
    db 67, 43, 49, 41, 66, 64, 48, 58, 16, 14, 42, 22, 32, 46, 38, 34
    db 63, 57, 45, 55, 11, 21, 5, 15, 19, 29, 7, 33, 54, 2, 18, 6
    db 52, 76, 70, 44, 50, 68, 51, 75, 69, 25, 17, 73, 23, 61, 35, 79
    db 47, 59, 65, 53, 71, 77, 24, 72, 8, 60, 20, 56, 80, 26, 78, 74
    db 62
aac_hcb_5_cnt: db 1, 0, 0, 4, 4, 0, 4, 12, 12, 12, 18, 10, 4
aac_hcb_5_sym:
    db 40, 31, 49, 41, 39, 48, 32, 30, 50, 22, 42, 58, 38, 21, 59, 29
    db 51, 23, 57, 33, 47, 13, 67, 37, 43, 12, 52, 68, 28, 14, 66, 46
    db 34, 24, 60, 20, 56, 11, 65, 25, 55, 69, 61, 15, 19, 36, 4, 77
    db 76, 3, 44, 75, 27, 53, 35, 5, 45, 64, 10, 16, 26, 2, 78, 54
    db 62, 70, 6, 18, 74, 63, 1, 7, 71, 17, 79, 73, 9, 72, 8, 80
    db 0
aac_hcb_6_cnt: db 0, 0, 0, 9, 0, 16, 13, 8, 23, 8, 4
aac_hcb_6_sym:
    db 40, 49, 39, 41, 31, 50, 32, 48, 30, 57, 59, 23, 21, 22, 33, 58
    db 47, 51, 38, 29, 42, 56, 24, 20, 60, 14, 68, 66, 34, 12, 52, 46
    db 28, 67, 13, 37, 43, 69, 11, 25, 61, 65, 55, 19, 15, 70, 64, 10
    db 16, 45, 27, 77, 5, 3, 53, 75, 35, 36, 6, 2, 62, 18, 4, 78
    db 74, 26, 76, 54, 44, 9, 17, 63, 73, 71, 79, 7, 1, 80, 8, 0
    db 72
aac_hcb_7_cnt: db 1, 0, 2, 1, 0, 4, 5, 10, 14, 15, 8, 4
aac_hcb_7_sym:
    db 0, 8, 1, 9, 17, 10, 16, 2, 25, 11, 18, 24, 3, 19, 26, 12
    db 33, 13, 41, 27, 20, 4, 32, 34, 21, 42, 5, 49, 40, 14, 35, 29
    db 28, 43, 22, 50, 15, 30, 6, 48, 36, 57, 37, 58, 44, 51, 23, 59
    db 52, 45, 38, 31, 56, 7, 53, 46, 60, 39, 47, 61, 62, 54, 55, 63
aac_hcb_8_cnt: db 0, 0, 1, 5, 7, 10, 14, 15, 8, 4
aac_hcb_8_sym:
    db 9, 17, 8, 10, 1, 18, 0, 16, 2, 25, 11, 26, 19, 27, 33, 12
    db 34, 20, 24, 3, 35, 28, 42, 41, 21, 13, 43, 29, 36, 44, 4, 37
    db 32, 22, 50, 49, 14, 30, 51, 45, 40, 52, 5, 38, 57, 58, 23, 53
    db 59, 15, 46, 31, 54, 60, 48, 39, 6, 61, 62, 55, 47, 56, 7, 63
aac_hcb_9_cnt: db 1, 0, 2, 1, 0, 4, 3, 8, 11, 20, 31, 38, 32, 14, 4
aac_hcb_9_sym:
    db 0, 13, 1, 14, 27, 15, 26, 2, 40, 28, 16, 39, 3, 29, 41, 17
    db 53, 30, 18, 54, 42, 4, 52, 66, 31, 19, 43, 67, 79, 55, 5, 32
    db 65, 20, 44, 21, 105, 56, 68, 80, 92, 6, 106, 34, 45, 33, 57, 118
    db 22, 93, 78, 69, 81, 107, 7, 119, 47, 58, 46, 8, 131, 82, 35, 70
    db 104, 91, 94, 132, 120, 108, 23, 95, 83, 71, 60, 59, 48, 144, 73, 117
    db 109, 133, 36, 9, 145, 121, 84, 157, 61, 110, 24, 122, 134, 72, 96, 37
    db 25, 158, 146, 49, 74, 85, 111, 147, 10, 97, 159, 130, 135, 62, 86, 38
    db 123, 124, 63, 143, 87, 50, 75, 112, 99, 161, 51, 148, 98, 160, 149, 136
    db 64, 100, 76, 11, 162, 88, 156, 137, 77, 101, 125, 12, 150, 113, 126, 138
    db 102, 163, 89, 115, 151, 103, 90, 114, 139, 116, 127, 128, 129, 141, 165, 140
    db 152, 164, 153, 166, 167, 142, 154, 155, 168
aac_hcb_10_cnt: db 0, 0, 0, 3, 8, 14, 17, 25, 31, 41, 22, 8
aac_hcb_10_sym:
    db 14, 15, 27, 28, 13, 1, 16, 41, 40, 29, 42, 26, 2, 30, 54, 17
    db 53, 0, 55, 43, 39, 3, 56, 31, 67, 18, 66, 68, 44, 69, 57, 80
    db 32, 81, 52, 79, 4, 19, 45, 70, 82, 58, 83, 93, 46, 33, 71, 106
    db 94, 65, 92, 5, 105, 20, 107, 95, 59, 34, 84, 96, 21, 47, 108, 60
    db 72, 109, 73, 97, 85, 119, 78, 86, 120, 48, 118, 35, 6, 110, 121, 61
    db 132, 22, 98, 111, 122, 99, 133, 74, 134, 36, 131, 49, 123, 87, 104, 62
    db 91, 145, 100, 146, 136, 23, 144, 124, 7, 112, 135, 50, 75, 113, 148, 8
    db 147, 37, 101, 88, 137, 63, 24, 158, 125, 159, 149, 76, 160, 150, 161, 51
    db 89, 117, 138, 130, 157, 9, 64, 126, 162, 38, 114, 127, 25, 151, 163, 102
    db 77, 90, 139, 115, 164, 10, 103, 143, 140, 152, 153, 11, 154, 128, 141, 156
    db 116, 165, 142, 129, 155, 167, 12, 166, 168
aac_hcb_11_cnt: db 0, 0, 0, 2, 6, 7, 16, 59, 55, 95, 43, 6
align 2
aac_hcb_11_sym:
    dw 0, 18, 288, 17, 1, 35, 19, 36, 20, 52, 53, 34, 37, 2, 54, 69
    dw 21, 70, 38, 71, 55, 51, 3, 86, 87, 39, 72, 22, 88, 56, 89, 73
    dw 104, 40, 103, 105, 57, 23, 84, 67, 277, 275, 276, 106, 278, 68, 74, 4
    dw 50, 90, 101, 279, 274, 280, 41, 121, 58, 107, 91, 118, 282, 122, 120, 281
    dw 135, 33, 24, 75, 283, 123, 284, 152, 273, 108, 169, 42, 92, 186, 285, 139
    dw 138, 59, 85, 286, 203, 124, 76, 109, 125, 5, 140, 287, 220, 25, 137, 254
    dw 93, 237, 60, 141, 126, 43, 142, 155, 156, 271, 77, 110, 102, 157, 94, 143
    dw 127, 26, 173, 6, 172, 154, 158, 78, 44, 159, 61, 111, 174, 144, 175, 160
    dw 190, 27, 119, 176, 128, 62, 95, 171, 79, 189, 223, 112, 224, 45, 272, 96
    dw 192, 191, 161, 129, 145, 16, 81, 7, 64, 193, 222, 225, 207, 47, 226, 146
    dw 113, 178, 177, 240, 208, 28, 80, 188, 63, 30, 206, 130, 65, 97, 98, 242
    dw 82, 194, 241, 209, 227, 210, 136, 195, 46, 162, 243, 115, 180, 257, 147, 163
    dw 244, 179, 99, 196, 239, 48, 114, 29, 229, 8, 228, 131, 211, 132, 258, 205
    dw 116, 49, 260, 259, 31, 164, 83, 245, 149, 230, 148, 100, 66, 181, 197, 212
    dw 261, 262, 150, 256, 133, 153, 9, 166, 165, 213, 246, 183, 247, 214, 117, 134
    dw 167, 263, 198, 201, 32, 182, 184, 232, 231, 200, 199, 151, 249, 233, 217, 264
    dw 248, 170, 215, 168, 10, 216, 187, 218, 185, 234, 13, 250, 265, 266, 202, 251
    dw 221, 11, 235, 267, 268, 219, 238, 252, 236, 204, 253, 14, 12, 269, 255, 15
    dw 270
aac_swb_offset_1024_96:
    db 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8
    db 8, 8, 8, 12, 12, 12, 12, 12, 16, 16, 24, 28, 36, 44, 64, 64
    db 64, 64, 64, 64, 64, 64, 64, 64, 64
aac_swb_offset_1024_64:
    db 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8
    db 8, 8, 12, 12, 12, 16, 16, 16, 20, 24, 24, 28, 36, 40, 40, 40
    db 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40
aac_swb_offset_1024_48:
    db 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 8, 8, 8
    db 8, 12, 12, 12, 12, 16, 16, 20, 20, 24, 24, 28, 28, 32, 32, 32
    db 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32
    db 96
aac_swb_offset_1024_32:
    db 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 8, 8, 8
    db 8, 12, 12, 12, 12, 16, 16, 20, 20, 24, 24, 28, 28, 32, 32, 32
    db 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32
    db 32, 32, 32
aac_swb_offset_1024_24:
    db 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 8, 8
    db 8, 8, 8, 8, 8, 12, 12, 12, 12, 16, 16, 16, 20, 20, 24, 24
    db 28, 28, 32, 36, 36, 40, 44, 48, 52, 52, 64, 64, 64, 64, 64
aac_swb_offset_1024_16:
    db 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 12, 12, 12, 12, 12
    db 12, 12, 12, 12, 16, 16, 16, 16, 20, 20, 20, 24, 24, 28, 28, 32
    db 36, 40, 40, 44, 48, 52, 56, 60, 64, 64, 64
aac_swb_offset_1024_8:
    db 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 16, 16, 16
    db 16, 16, 16, 16, 20, 20, 20, 20, 24, 24, 24, 28, 28, 32, 36, 36
    db 40, 44, 48, 52, 56, 60, 64, 80
aac_swb_offset_128_96:
    db 4, 4, 4, 4, 4, 4, 8, 8, 8, 16, 28, 36
aac_swb_offset_128_48:
    db 4, 4, 4, 4, 4, 8, 8, 8, 12, 12, 12, 16, 16, 16
aac_swb_offset_128_24:
    db 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 12, 12, 16, 16, 20
aac_swb_offset_128_16:
    db 4, 4, 4, 4, 4, 4, 4, 4, 8, 8, 12, 12, 16, 20, 20
aac_swb_offset_128_8:
    db 4, 4, 4, 4, 4, 4, 4, 8, 8, 8, 8, 12, 16, 20, 20

section .text

global aac_ctx_new, aac_ctx_free, aac_init_asc, aac_decode_frame
global aac_decode_adts, aac_get_info

; ============================================================================
; SSE2 Double-Precision Math Primitives (sin, cos, I0, pow43, pow2_qtr)
; Zero x87, zero lookup tables in .rodata, 100% cross-platform ABI-safe.
; ============================================================================

; Internal: aac_sincos_f64(xmm0=theta) -> xmm0=sin(theta), xmm1=cos(theta)
; Reduces theta to [-pi, pi] then [-pi/2, pi/2] and evaluates degree-11/12 Taylor.
aac_sincos_f64:
    ; k = round(theta / (2*pi))
    movsd xmm2, xmm0
    mulsd xmm2, [rel aac_f64_inv_2pi]
    cvtsd2si rax, xmm2
    cvtsi2sd xmm2, rax
    mulsd xmm2, [rel aac_f64_2pi]
    subsd xmm0, xmm2            ; theta in [-pi, pi]

    ; Track sign flip for cos if |theta| > pi/2
    xor eax, eax                ; cos_neg = 0
    movsd xmm2, xmm0
    andpd xmm2, [rel aac_f64_abs_mask]
    ucomisd xmm2, [rel aac_f64_half_pi]
    jbe .in_range
    mov eax, 1                  ; cos_neg = 1
    ; If theta > 0: theta = pi - theta; else theta = -pi - theta
    xorpd xmm3, xmm3
    ucomisd xmm0, xmm3
    jb .neg_quad
    movsd xmm3, [rel aac_f64_pi]
    subsd xmm3, xmm0
    movsd xmm0, xmm3
    jmp .in_range
.neg_quad:
    movsd xmm3, [rel aac_f64_pi]
    xorpd xmm3, [rel aac_f64_neg_mask]
    subsd xmm3, xmm0
    movsd xmm0, xmm3

.in_range:
    ; x2 = x * x
    movsd xmm2, xmm0
    mulsd xmm2, xmm0

    ; sin(x) = x * (1 + x2*(c3 + x2*(c5 + x2*(c7 + x2*(c9 + x2*c11)))))
    movsd xmm3, [rel aac_f64_sin_c11]
    mulsd xmm3, xmm2
    addsd xmm3, [rel aac_f64_sin_c9]
    mulsd xmm3, xmm2
    addsd xmm3, [rel aac_f64_sin_c7]
    mulsd xmm3, xmm2
    addsd xmm3, [rel aac_f64_sin_c5]
    mulsd xmm3, xmm2
    addsd xmm3, [rel aac_f64_sin_c3]
    mulsd xmm3, xmm2
    addsd xmm3, [rel aac_f64_one]
    mulsd xmm3, xmm0            ; xmm3 = sin(theta)

    ; cos(x) = 1 + x2*(c2 + x2*(c4 + x2*(c6 + x2*(c8 + x2*(c10 + x2*c12)))))
    movsd xmm1, [rel aac_f64_cos_c12]
    mulsd xmm1, xmm2
    addsd xmm1, [rel aac_f64_cos_c10]
    mulsd xmm1, xmm2
    addsd xmm1, [rel aac_f64_cos_c8]
    mulsd xmm1, xmm2
    addsd xmm1, [rel aac_f64_cos_c6]
    mulsd xmm1, xmm2
    addsd xmm1, [rel aac_f64_cos_c4]
    mulsd xmm1, xmm2
    addsd xmm1, [rel aac_f64_cos_c2]
    mulsd xmm1, xmm2
    addsd xmm1, [rel aac_f64_one]
    test eax, eax
    jz .done
    xorpd xmm1, [rel aac_f64_neg_mask]
.done:
    movsd xmm0, xmm3
    ret

; Internal: aac_bessel_i0(xmm0=x) -> xmm0=I0(x)
aac_bessel_i0:
    mulsd xmm0, [rel aac_f64_half]
    mulsd xmm0, xmm0            ; xh2 = (x/2)^2
    movsd xmm1, [rel aac_f64_one] ; sum = 1.0
    movsd xmm2, xmm1            ; term = 1.0
    mov ecx, 1
.loop:
    cmp ecx, 25
    jae .done
    cvtsi2sd xmm3, ecx
    mulsd xmm3, xmm3            ; k*k
    mulsd xmm2, xmm0
    divsd xmm2, xmm3
    addsd xmm1, xmm2
    inc ecx
    jmp .loop
.done:
    movsd xmm0, xmm1
    ret

; Internal: aac_pow43_f32(edi=abs_x [>=0]) -> xmm0 (float32 x^(4/3))
; Computes x * cbrt(x) via IEEE-754 seed + 6 Newton-Raphson iterations in f64.
aac_pow43_f32:
    test edi, edi
    jnz .nz
    xorps xmm0, xmm0
    ret
.nz:
    cvtsi2sd xmm1, edi          ; x (double)
    ; Seed cbrt(x) from IEEE-754 double exponent
    movq rax, xmm1
    mov rdx, rax
    shr rdx, 52
    sub edx, 1023               ; unbiased exp
    ; exp_cbrt = floor(exp / 3)
    mov eax, edx
    cdq
    mov ecx, 3
    idiv ecx
    add eax, 1023
    shl rax, 52
    movq xmm0, rax              ; initial guess y ~ 2^(exp/3)
    movsd xmm3, [rel aac_f64_two]
    movsd xmm4, [rel aac_f64_three]
    mov ecx, 6
.nr:
    movsd xmm2, xmm0
    mulsd xmm2, xmm0            ; y^2
    movsd xmm5, xmm1
    divsd xmm5, xmm2            ; x / y^2
    mulsd xmm0, xmm3            ; 2*y
    addsd xmm0, xmm5            ; 2*y + x/y^2
    divsd xmm0, xmm4            ; y = (2*y + x/y^2) / 3
    dec ecx
    jnz .nr
    mulsd xmm0, xmm1            ; x * cbrt(x) = x^(4/3)
    cvtsd2ss xmm0, xmm0
    ret

; Internal: aac_pow2_qtr_f32(edi=qtr_exp [signed int]) -> xmm0 (float32 2^(qtr_exp/4))
aac_pow2_qtr_f32:
    ; Clamp exponent to safe IEEE-754 range [-400, 400]
    cmp edi, -400
    jge .lo_ok
    mov edi, -400
.lo_ok:
    cmp edi, 400
    jle .hi_ok
    mov edi, 400
.hi_ok:
    mov eax, edi
    sar eax, 2                  ; q = floor(edi / 4) (arithmetic shift floors!)
    and edi, 3                  ; r = edi & 3 in {0, 1, 2, 3}
    lea r8, [rel aac_f64_pow2_frac]
    movsd xmm0, [r8 + rdi*8]
    ; Multiply by 2^q by adding (q << 52) to double bits
    movsxd rax, eax
    shl rax, 52
    movq rdx, xmm0
    add rdx, rax
    movq xmm0, rdx
    cvtsd2ss xmm0, xmm0
    ret

; ============================================================================
; Bitstream Reader (rdi=ctx)
; ============================================================================
aac_bs_init:
    ; rdi=ctx, rsi=ptr, edx=len_bytes
    mov [rdi + AC_BS_PTR], rsi
    mov [rdi + AC_BS_LEN], edx
    mov dword [rdi + AC_BS_BITPOS], 0
    shl edx, 3
    mov [rdi + AC_BS_BITLEN], edx
    mov dword [rdi + AC_BS_EOF], 0
    ret

; Internal: aac_read_bits(rdi=ctx, esi=n [0..24]) -> eax
aac_read_bits:
    test esi, esi
    jle .ret0
    mov ecx, [rdi + AC_BS_BITPOS]
    lea r8d, [ecx + esi]
    cmp r8d, [rdi + AC_BS_BITLEN]
    ja .eof
    mov [rdi + AC_BS_BITPOS], r8d
    mov r9, [rdi + AC_BS_PTR]
    mov r10d, [rdi + AC_BS_LEN]
    mov eax, ecx
    shr eax, 3                  ; byte_idx
    and ecx, 7                  ; bit_off
    ; Safely assemble up to 4 big-endian bytes without reading past AC_BS_LEN
    xor r11d, r11d
    xor edx, edx
.b_loop:
    cmp edx, 4
    jae .extract
    shl r11d, 8
    lea r8d, [eax + edx]
    cmp r8d, r10d
    jae .b_next
    movzx r8d, byte [r9 + r8]
    or r11d, r8d
.b_next:
    inc edx
    jmp .b_loop
.extract:
    shl r11d, cl
    mov ecx, 32
    sub ecx, esi
    shr r11d, cl
    mov eax, r11d
    ret
.eof:
    mov eax, [rdi + AC_BS_BITLEN]
    mov [rdi + AC_BS_BITPOS], eax
    mov dword [rdi + AC_BS_EOF], 1
.ret0:
    xor eax, eax
    ret

; Internal: aac_read_bit(rdi=ctx) -> eax (0 or 1)
aac_read_bit:
    mov ecx, [rdi + AC_BS_BITPOS]
    cmp ecx, [rdi + AC_BS_BITLEN]
    jae .eof
    lea eax, [ecx + 1]
    mov [rdi + AC_BS_BITPOS], eax
    mov r8, [rdi + AC_BS_PTR]
    mov eax, ecx
    shr eax, 3
    and ecx, 7
    movzx eax, byte [r8 + rax]
    mov edx, 7
    sub edx, ecx
    mov ecx, edx
    shr eax, cl
    and eax, 1
    ret
.eof:
    mov dword [rdi + AC_BS_EOF], 1
    xor eax, eax
    ret

; Internal: aac_huff_decode(rdi=ctx, esi=cb [0=SF, 1..11=spectral]) -> eax (symbol or -1)
; Exact canonical Huffman decoder over compact ISO/IEC 14496-3 tables.
aac_huff_decode:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; ctx
    mov r12d, esi               ; cb

    lea r8, [rel aac_hcb_base]
    lea r9, [rel aac_hcb_cnt_off]
    mov eax, [r9 + r12*4]
    lea r13, [r8 + rax]         ; cnt_ptr
    lea r9, [rel aac_hcb_sym_off]
    mov eax, [r9 + r12*4]
    lea r14, [r8 + rax]         ; sym_ptr
    lea r9, [rel aac_hcb_maxlen]
    movzx r15d, byte [r9 + r12] ; max_len

    xor r8d, r8d                ; code = 0
    xor r9d, r9d                ; first = 0
    xor r10d, r10d              ; idx = 0
    xor r11d, r11d              ; len_idx = 0..max_len-1
.loop:
    cmp r11d, r15d
    jae .fail
    push r8
    push r9
    push r10
    push r11
    mov rdi, rbx
    call aac_read_bit
    pop r11
    pop r10
    pop r9
    pop r8
    cmp dword [rbx + AC_BS_EOF], 0
    jne .fail
    shl r8d, 1
    or r8d, eax                 ; code = (code << 1) | bit
    movzx ecx, byte [r13 + r11] ; cnt = counts[len]
    mov edx, r8d
    sub edx, r9d                ; code - first
    cmp edx, ecx
    jb .found
    add r10d, ecx               ; idx += cnt
    add r9d, ecx
    shl r9d, 1                  ; first = (first + cnt) << 1
    inc r11d
    jmp .loop

.found:
    add r10d, edx
    cmp r12d, 11
    je .sym16
    movzx eax, byte [r14 + r10]
    jmp .done
.sym16:
    movzx eax, word [r14 + r10*2]
    jmp .done
.fail:
    mov eax, -1
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Runtime DSP Table Initialization (Windows, IMDCT Twiddles, FFT, pow43)
; ============================================================================

; Internal: aac_build_kbd(rdi=dst_f32, esi=half_n, xmm0=alpha_f64)
aac_build_kbd:
    push rbx
    push r12
    push r13
    sub rsp, 32
    ; [rsp+0]  = alpha*pi (f64)
    ; [rsp+8]  = half_n_f64 (f64)
    ; [rsp+16] = sum (f64)
    mov rbx, rdi                ; dst_f32
    mov r12d, esi               ; half_n
    mulsd xmm0, [rel aac_f64_pi]
    movsd [rsp + 0], xmm0
    cvtsi2sd xmm1, r12d
    movsd [rsp + 8], xmm1
    xorpd xmm2, xmm2
    movsd [rsp + 16], xmm2      ; sum = 0

    xor r13d, r13d              ; j = 0..half_n
.loop1:
    cmp r13d, r12d
    ja .norm
    ; t = 2.0 * j / half_n - 1.0
    cvtsi2sd xmm0, r13d
    addsd xmm0, xmm0
    divsd xmm0, [rsp + 8]
    subsd xmm0, [rel aac_f64_one]
    mulsd xmm0, xmm0
    movsd xmm1, [rel aac_f64_one]
    subsd xmm1, xmm0
    xorpd xmm2, xmm2
    maxsd xmm1, xmm2
    sqrtsd xmm0, xmm1
    mulsd xmm0, [rsp + 0]       ; pi * alpha * sqrt(max(0, 1 - t^2))
    call aac_bessel_i0
    addsd xmm0, [rsp + 16]
    movsd [rsp + 16], xmm0
    cmp r13d, r12d
    jae .l1_next
    cvtsd2ss xmm1, xmm0
    movss [rbx + r13*4], xmm1   ; store partial sum s[j]
.l1_next:
    inc r13d
    jmp .loop1

.norm:
    movsd xmm2, [rsp + 16]      ; denom = s[half_n]
    xor r13d, r13d
.loop2:
    cmp r13d, r12d
    jae .done
    cvtss2sd xmm0, [rbx + r13*4]
    divsd xmm0, xmm2
    sqrtsd xmm0, xmm0
    cvtsd2ss xmm0, xmm0
    movss [rbx + r13*4], xmm0
    inc r13d
    jmp .loop2
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; Internal: aac_init_tables(rdi=ctx)
aac_init_tables:
    push rbx
    push r12
    mov rbx, rdi
    cmp dword [rbx + AC_TABLES_READY], 1
    je .done

    ; 1. Long sine window (1024): sin(pi/2048 * (n + 0.5))
    xor r12d, r12d
.lsin:
    cmp r12d, 1024
    jae .ssin_init
    cvtsi2sd xmm0, r12d
    addsd xmm0, [rel aac_f64_half]
    mulsd xmm0, [rel aac_f64_pi]
    mov eax, 2048
    cvtsi2sd xmm1, eax
    divsd xmm0, xmm1
    call aac_sincos_f64
    cvtsd2ss xmm0, xmm0
    movss [rbx + AC_WIN_LSIN + r12*4], xmm0
    inc r12d
    jmp .lsin

.ssin_init:
    ; 2. Short sine window (128): sin(pi/256 * (n + 0.5))
    xor r12d, r12d
.ssin:
    cmp r12d, 128
    jae .kbd_init
    cvtsi2sd xmm0, r12d
    addsd xmm0, [rel aac_f64_half]
    mulsd xmm0, [rel aac_f64_pi]
    mov eax, 256
    cvtsi2sd xmm1, eax
    divsd xmm0, xmm1
    call aac_sincos_f64
    cvtsd2ss xmm0, xmm0
    movss [rbx + AC_WIN_SSIN + r12*4], xmm0
    inc r12d
    jmp .ssin

.kbd_init:
    ; 3. KBD windows (long alpha=4.0, short alpha=6.0)
    lea rdi, [rbx + AC_WIN_LKBD]
    mov esi, 1024
    movsd xmm0, [rel aac_f64_four]
    call aac_build_kbd

    lea rdi, [rbx + AC_WIN_SKBD]
    mov esi, 128
    movsd xmm0, [rel aac_f64_six]
    call aac_build_kbd

    ; 4. IMDCT long twiddles (512): cos/sin(2*pi*(k + 0.125)/2048)
    xor r12d, r12d
.tw_l:
    cmp r12d, 512
    jae .tw_s_init
    cvtsi2sd xmm0, r12d
    addsd xmm0, [rel aac_f64_eighth]
    mulsd xmm0, [rel aac_f64_2pi]
    mov eax, 2048
    cvtsi2sd xmm1, eax
    divsd xmm0, xmm1
    call aac_sincos_f64
    cvtsd2ss xmm0, xmm0
    cvtsd2ss xmm1, xmm1
    movss [rbx + AC_TWID_L_SIN + r12*4], xmm0
    movss [rbx + AC_TWID_L_COS + r12*4], xmm1
    inc r12d
    jmp .tw_l

.tw_s_init:
    ; 5. IMDCT short twiddles (64): cos/sin(2*pi*(k + 0.125)/256)
    xor r12d, r12d
.tw_s:
    cmp r12d, 64
    jae .fft_tw_init
    cvtsi2sd xmm0, r12d
    addsd xmm0, [rel aac_f64_eighth]
    mulsd xmm0, [rel aac_f64_2pi]
    mov eax, 256
    cvtsi2sd xmm1, eax
    divsd xmm0, xmm1
    call aac_sincos_f64
    cvtsd2ss xmm0, xmm0
    cvtsd2ss xmm1, xmm1
    movss [rbx + AC_TWID_S_SIN + r12*4], xmm0
    movss [rbx + AC_TWID_S_COS + r12*4], xmm1
    inc r12d
    jmp .tw_s

.fft_tw_init:
    ; 6. FFT twiddles (256): cos/sin(-2*pi*k/512)
    xor r12d, r12d
.fft_tw:
    cmp r12d, 256
    jae .pow43_init
    cvtsi2sd xmm0, r12d
    mulsd xmm0, [rel aac_f64_2pi]
    mov eax, 512
    cvtsi2sd xmm1, eax
    divsd xmm0, xmm1
    xorpd xmm0, [rel aac_f64_neg_mask]
    call aac_sincos_f64
    cvtsd2ss xmm0, xmm0
    cvtsd2ss xmm1, xmm1
    movss [rbx + AC_FFT_SIN + r12*4], xmm0
    movss [rbx + AC_FFT_COS + r12*4], xmm1
    inc r12d
    jmp .fft_tw

.pow43_init:
    ; 7. pow43_tbl[0..255]
    xor r12d, r12d
.p43:
    cmp r12d, 256
    jae .mark_ready
    mov edi, r12d
    call aac_pow43_f32
    movss [rbx + AC_POW43_TBL + r12*4], xmm0
    inc r12d
    jmp .p43

.mark_ready:
    mov dword [rbx + AC_TABLES_READY], 1
.done:
    pop r12
    pop rbx
    ret

; ============================================================================
; Context Allocation & AudioSpecificConfig Initialization
; ============================================================================

; aac_ctx_new() -> rax (ctx_ptr or 0)
aac_ctx_new:
    push rbx
    mov edi, AAC_CTX_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .done
    mov rbx, rax
    mov dword [rbx + AC_MAGIC], AAC_MAGIC_VAL
    mov dword [rbx + AC_PRNG], 0x1F2E3D4C
    mov rdi, rbx
    call aac_init_tables
    mov rax, rbx
.done:
    pop rbx
    ret

; aac_ctx_free(rdi=ctx_ptr)
aac_ctx_free:
    test rdi, rdi
    jz .done
    mov esi, AAC_CTX_SIZE
    jmp mem_free_pages
.done:
    ret

; Internal: aac_resolve_ctx(rdi=ctx_ptr) -> rax (valid ctx_ptr or 0)
aac_resolve_ctx:
    test rdi, rdi
    jnz .check_init
    mov rax, [rel g_aac_default_ctx]
    test rax, rax
    jnz .ret
    call aac_ctx_new
    mov [rel g_aac_default_ctx], rax
    ret
.check_init:
    cmp dword [rdi + AC_MAGIC], AAC_MAGIC_VAL
    je .ret_rdi
    push rdi
    mov esi, AAC_CTX_SIZE
    call mem_zero
    pop rdi
    mov dword [rdi + AC_MAGIC], AAC_MAGIC_VAL
    mov dword [rdi + AC_PRNG], 0x1F2E3D4C
    push rdi
    call aac_init_tables
    pop rax
    ret
.ret_rdi:
    mov rax, rdi
.ret:
    ret

; Internal: aac_setup_swb(rdi=ctx, esi=sfi [0..12])
aac_setup_swb:
    mov [rdi + AC_SFI], esi
    lea r8, [rel aac_sample_rates]
    mov eax, [r8 + rsi*4]
    mov [rdi + AC_SAMPLE_RATE], eax
    lea r8, [rel aac_tns_max_1024]
    movzx eax, byte [r8 + rsi]
    mov [rdi + AC_TNS_MAX_L], eax
    lea r8, [rel aac_tns_max_128]
    movzx eax, byte [r8 + rsi]
    mov [rdi + AC_TNS_MAX_S], eax

    ; Build cumulative long SWB offsets
    lea r8, [rel aac_sfi_to_swbl]
    movzx ecx, byte [r8 + rsi]
    lea r8, [rel aac_swbl_cnt]
    movzx r9d, byte [r8 + rcx]
    mov [rdi + AC_NUM_SWB_L], r9d
    lea r8, [rel aac_swbl_off]
    mov eax, [r8 + rcx*4]
    lea r10, [rel aac_hcb_base]
    add r10, rax
    xor edx, edx                ; sum = 0
    xor ecx, ecx
    mov word [rdi + AC_SWB_LONG], 0
.sl:
    cmp ecx, r9d
    jae .short_swb
    movzx eax, byte [r10 + rcx]
    add edx, eax
    mov [rdi + AC_SWB_LONG + rcx*2 + 2], dx
    inc ecx
    jmp .sl

.short_swb:
    lea r8, [rel aac_sfi_to_swbs]
    movzx ecx, byte [r8 + rsi]
    lea r8, [rel aac_swbs_cnt]
    movzx r9d, byte [r8 + rcx]
    mov [rdi + AC_NUM_SWB_S], r9d
    lea r8, [rel aac_swbs_off]
    mov eax, [r8 + rcx*4]
    lea r10, [rel aac_hcb_base]
    add r10, rax
    xor edx, edx
    xor ecx, ecx
    mov word [rdi + AC_SWB_SHORT], 0
.ss:
    cmp ecx, r9d
    jae .done
    movzx eax, byte [r10 + rcx]
    add edx, eax
    mov [rdi + AC_SWB_SHORT + rcx*2 + 2], dx
    inc ecx
    jmp .ss
.done:
    ret

; ============================================================================
; aac_init_asc(rdi=ctx_ptr, rsi=asc_ptr, edx=asc_len) -> eax (0 ok, -1 err)
; Parses ISO/IEC 14496-3 AudioSpecificConfig (e.g. 2-byte 0x11 0x90 / 0x12 0x10).
; ============================================================================
aac_init_asc:
    push rbx
    push r12
    push r13
    test rsi, rsi
    jz .fail
    cmp edx, 2
    jl .fail
    mov r12, rsi
    mov r13d, edx
    call aac_resolve_ctx
    test rax, rax
    jz .fail
    mov rbx, rax

    mov rdi, rbx
    mov rsi, r12
    mov edx, r13d
    call aac_bs_init

    ; audioObjectType (5 bits; if 31 -> 32 + 6 bits)
    mov rdi, rbx
    mov esi, 5
    call aac_read_bits
    cmp eax, 31
    jne .aot_ok
    mov rdi, rbx
    mov esi, 6
    call aac_read_bits
    add eax, 32
.aot_ok:
    ; Accept AAC-LC (2) and HE-AAC backward-compatible core (5, 29)
    cmp eax, 2
    je .aot_good
    cmp eax, 5
    je .aot_good
    cmp eax, 29
    jne .fail
.aot_good:
    ; samplingFrequencyIndex (4 bits)
    mov rdi, rbx
    mov esi, 4
    call aac_read_bits
    cmp eax, 15
    jne .sfi_check
    ; Explicit 24-bit sample rate -> map to nearest sfi
    mov rdi, rbx
    mov esi, 24
    call aac_read_bits
    mov r12d, eax               ; explicit rate
    xor ecx, ecx
    lea r8, [rel aac_sample_rates]
.map_sr:
    cmp ecx, 12
    jae .sfi_found
    cmp r12d, [r8 + rcx*4]
    jae .sfi_found
    inc ecx
    jmp .map_sr
.sfi_found:
    mov eax, ecx
    jmp .sfi_set
.sfi_check:
    cmp eax, 12
    ja .fail
.sfi_set:
    mov rdi, rbx
    mov esi, eax
    call aac_setup_swb

    ; channelConfiguration (4 bits)
    mov rdi, rbx
    mov esi, 4
    call aac_read_bits
    cmp eax, 1
    je .ch_ok
    cmp eax, 2
    je .ch_ok
    ; Clamp 0 or >2 to stereo (2) safely
    mov eax, 2
.ch_ok:
    mov [rbx + AC_CHANNELS], eax

    ; Zero overlap & previous window shape state
    lea rdi, [rbx + AC_OVERLAP0]
    mov esi, 8192
    call mem_zero
    mov dword [rbx + AC_PREV_SHP0], 0
    mov dword [rbx + AC_PREV_SHP1], 0

    xor eax, eax
    jmp .out
.fail:
    mov eax, -1
.out:
    pop r13
    pop r12
    pop rbx
    ret

; aac_get_info(rdi=ctx_ptr, rsi=out_rate_ptr, rdx=out_ch_ptr) -> eax (0 ok, -1 err)
aac_get_info:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13, rdx
    call aac_resolve_ctx
    test rax, rax
    jz .fail
    mov rbx, rax
    test r12, r12
    jz .no_r
    mov eax, [rbx + AC_SAMPLE_RATE]
    mov [r12], eax
.no_r:
    test r13, r13
    jz .ok
    mov eax, [rbx + AC_CHANNELS]
    mov [r13], eax
.ok:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    mov eax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Fast Radix-2 Complex FFT & N/4-Point Exact IMDCT (1024-pt & 128-pt)
; ============================================================================

; Internal: aac_fft(rdi=ctx, esi=M [512 or 64])
; In-place radix-2 Cooley-Tukey complex FFT on AC_FFT_RE / AC_FFT_IM.
aac_fft:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    ; [rsp+0]  = M
    ; [rsp+4]  = size
    ; [rsp+8]  = half
    ; [rsp+12] = tw_step

    mov rbx, rdi
    mov [rsp + 0], esi
    lea r14, [rbx + AC_FFT_RE]
    lea r15, [rbx + AC_FFT_IM]

    ; 1. Bit-reversal permutation
    xor ecx, ecx                ; i = 0
    xor edx, edx                ; j = 0
.br_loop:
    cmp ecx, esi
    jae .stages_init
    cmp ecx, edx
    jae .br_adv
    movss xmm0, [r14 + rcx*4]
    movss xmm1, [r14 + rdx*4]
    movss [r14 + rcx*4], xmm1
    movss [r14 + rdx*4], xmm0
    movss xmm0, [r15 + rcx*4]
    movss xmm1, [r15 + rdx*4]
    movss [r15 + rcx*4], xmm1
    movss [r15 + rdx*4], xmm0
.br_adv:
    mov eax, esi
    shr eax, 1                  ; m = M >> 1
.br_sub:
    test eax, eax
    jz .br_add
    cmp edx, eax
    jb .br_add
    sub edx, eax
    shr eax, 1
    jmp .br_sub
.br_add:
    add edx, eax
    inc ecx
    jmp .br_loop

    ; 2. Butterfly stages (size = 2, 4, ..., M)
.stages_init:
    mov dword [rsp + 4], 2      ; size = 2
.st_loop:
    mov eax, [rsp + 4]
    cmp eax, [rsp + 0]
    ja .done
    mov ecx, eax
    shr ecx, 1
    mov [rsp + 8], ecx          ; half = size >> 1
    ; tw_step = 512 / size
    mov edx, 512
    push rax
    mov ecx, eax
    mov eax, edx
    xor edx, edx
    div ecx
    mov [rsp + 12 + 8], eax
    pop rax

    xor r12d, r12d              ; i = 0
.grp_loop:
    cmp r12d, [rsp + 0]
    jae .st_next
    xor r13d, r13d              ; k = 0
    xor ecx, ecx                ; tw_idx = 0
.bf_loop:
    cmp r13d, [rsp + 8]
    jae .grp_next
    movss xmm4, [rbx + AC_FFT_COS + rcx*4] ; wr
    movss xmm5, [rbx + AC_FFT_SIN + rcx*4] ; wi
    lea eax, [r12d + r13d]      ; idx1 = i + k
    mov edx, eax
    add edx, [rsp + 8]          ; idx2 = i + k + half
    movss xmm0, [r14 + rax*4]   ; u_r
    movss xmm1, [r15 + rax*4]   ; u_i
    movss xmm2, [r14 + rdx*4]   ; b_r
    movss xmm3, [r15 + rdx*4]   ; b_i
    ; v_r = b_r*wr - b_i*wi, v_i = b_r*wi + b_i*wr
    movss xmm6, xmm2
    mulss xmm6, xmm4
    movss xmm7, xmm3
    mulss xmm7, xmm5
    subss xmm6, xmm7            ; v_r
    mulss xmm2, xmm5
    mulss xmm3, xmm4
    addss xmm2, xmm3            ; v_i
    ; u + v and u - v
    movss xmm3, xmm0
    addss xmm3, xmm6
    movss [r14 + rax*4], xmm3
    subss xmm0, xmm6
    movss [r14 + rdx*4], xmm0
    movss xmm3, xmm1
    addss xmm3, xmm2
    movss [r15 + rax*4], xmm3
    subss xmm1, xmm2
    movss [r15 + rdx*4], xmm1

    add ecx, [rsp + 12]
    inc r13d
    jmp .bf_loop
.grp_next:
    add r12d, [rsp + 4]
    jmp .grp_loop
.st_next:
    shl dword [rsp + 4], 1
    jmp .st_loop

.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: aac_imdct(rdi=ctx, rsi=spec_in, rdx=out_buf, ecx=N2 [1024 or 128])
; Exact N/4-FFT IMDCT: writes 2*N2 floats into out_buf (2048 or 256 floats).
aac_imdct:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    ; [rsp+0]  = out_buf (q)
    ; [rsp+8]  = tw_cos (q)
    ; [rsp+16] = tw_sin (q)
    ; [rsp+24] = N2 (d), [rsp+28] = M (d)

    mov rbx, rdi
    mov r12, rsi                ; spec_in
    mov [rsp + 0], rdx
    mov [rsp + 24], ecx
    mov r13d, ecx
    shr r13d, 1                 ; M = N2 / 2 (512 or 64)
    mov [rsp + 28], r13d

    cmp ecx, 1024
    jne .tw_short
    lea r14, [rbx + AC_TWID_L_COS]
    lea r15, [rbx + AC_TWID_L_SIN]
    jmp .tw_set
.tw_short:
    lea r14, [rbx + AC_TWID_S_COS]
    lea r15, [rbx + AC_TWID_S_SIN]
.tw_set:
    mov [rsp + 8], r14
    mov [rsp + 16], r15

    ; 1. Pre-twiddle: Z[k] = (a + i*b) * (c - i*s), a=X[2k], b=X[N2-1-2k]
    xor ecx, ecx
.pre_loop:
    cmp ecx, r13d
    jae .run_fft
    mov eax, ecx
    shl eax, 1                  ; 2k
    mov edx, [rsp + 24]
    dec edx
    sub edx, eax                ; N2 - 1 - 2k
    movss xmm0, [r12 + rax*4]   ; a
    movss xmm1, [r12 + rdx*4]   ; b
    movss xmm2, [r14 + rcx*4]   ; c
    movss xmm3, [r15 + rcx*4]   ; s
    movss xmm4, xmm0
    mulss xmm4, xmm2
    movss xmm5, xmm1
    mulss xmm5, xmm3
    addss xmm4, xmm5            ; a*c + b*s
    movss [rbx + AC_FFT_RE + rcx*4], xmm4
    mulss xmm1, xmm2
    mulss xmm0, xmm3
    subss xmm1, xmm0            ; b*c - a*s
    movss [rbx + AC_FFT_IM + rcx*4], xmm1
    inc ecx
    jmp .pre_loop

.run_fft:
    mov rdi, rbx
    mov esi, r13d
    call aac_fft

    ; 2. Post-twiddle into y[0..N2-1] stored temporarily at out_buf[N2..2*N2-1]!
    mov r12, [rsp + 0]          ; out_buf
    mov eax, [rsp + 24]         ; N2
    lea r10, [r12 + rax*4]      ; y_ptr = out_buf + N2*4
    movss xmm6, [rel aac_f32_inv_1024]
    cmp eax, 1024
    je .sc_ok
    movss xmm6, [rel aac_f32_inv_128]
.sc_ok:
    movss xmm7, [rel aac_f32_neg_mask]
    mov r14, [rsp + 8]
    mov r15, [rsp + 16]
    xor ecx, ecx
.post_loop:
    cmp ecx, r13d
    jae .unfold
    movss xmm0, [rbx + AC_FFT_RE + rcx*4]
    movss xmm1, [rbx + AC_FFT_IM + rcx*4]
    movss xmm2, [r14 + rcx*4]   ; c
    movss xmm3, [r15 + rcx*4]   ; s
    movss xmm4, xmm0
    mulss xmm4, xmm2
    movss xmm5, xmm1
    mulss xmm5, xmm3
    addss xmm4, xmm5
    mulss xmm4, xmm6            ; yr = (re*c + im*s) * sc
    mulss xmm1, xmm2
    mulss xmm0, xmm3
    subss xmm1, xmm0
    mulss xmm1, xmm6            ; yi = (im*c - re*s) * sc
    xorps xmm1, xmm7            ; -yi
    mov eax, ecx
    shl eax, 1                  ; 2m
    mov edx, [rsp + 24]
    dec edx
    sub edx, eax                ; N2 - 1 - 2m
    movss [r10 + rax*4], xmm4   ; y[2m] = yr
    movss [r10 + rdx*4], xmm1   ; y[N2-1-2m] = -yi
    inc ecx
    jmp .post_loop

.unfold:
    ; Unfold y[0..2M-1] (at r10 = out_buf + 2M*4) into out_buf[0..4M-1]
    ; Write out[0..M-1] and out[M..2M-1] first (doesn't touch r10!), then out[3M..4M-1] and out[2M..3M-1]!
    ; Wait: out[2M..3M-1] overlaps y[0..M-1], and out[3M..4M-1] overlaps y[M..2M-1]!
    ; Notice: out[2M + r] = -y[M - 1 - r] and out[3M + r] = -y[r]:
    ;   If we first copy out[0..M-1] = y[M..2M-1] and out[M..2M-1] = -y[2M-1..M],
    ;   then y[M..2M-1] is NO LONGER NEEDED! So we can write out[3M + r] = -y[r],
    ;   and reverse-negate y[0..M-1] in place for out[2M + r] = -y[M - 1 - r]!
    xor ecx, ecx
.uf1:
    cmp ecx, r13d
    jae .uf2_init
    lea eax, [r13d + ecx]       ; M + r
    movss xmm0, [r10 + rax*4]   ; y[M + r]
    movss [r12 + rcx*4], xmm0   ; out[r] = y[M + r]
    mov edx, [rsp + 24]
    dec edx
    sub edx, ecx                ; 2M - 1 - r
    movss xmm1, [r10 + rdx*4]
    xorps xmm1, xmm7
    movss [r12 + rax*4], xmm1   ; out[M + r] = -y[2M - 1 - r]
    inc ecx
    jmp .uf1

.uf2_init:
    ; out[3M + r] = -y[r] (r = 0..M-1)
    mov eax, r13d
    imul eax, 3                 ; 3M
    xor ecx, ecx
.uf2:
    cmp ecx, r13d
    jae .uf3_init
    movss xmm0, [r10 + rcx*4]
    xorps xmm0, xmm7
    lea edx, [eax + ecx]
    movss [r12 + rdx*4], xmm0
    inc ecx
    jmp .uf2

.uf3_init:
    ; out[2M + r] = -y[M - 1 - r] (in-place reverse & negate on r10[0..M-1]!)
    xor ecx, ecx
    mov edx, r13d
    dec edx                     ; M - 1
.uf3:
    cmp ecx, edx
    ja .done
    movss xmm0, [r10 + rcx*4]
    movss xmm1, [r10 + rdx*4]
    xorps xmm0, xmm7
    xorps xmm1, xmm7
    movss [r10 + rcx*4], xmm1
    movss [r10 + rdx*4], xmm0
    inc ecx
    dec edx
    jmp .uf3

.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; ICS, Section, Scalefactor, Pulse, TNS & Spectral Decoding
; ============================================================================

; Internal: aac_parse_ics_info(rdi=ctx, esi=ch [0 or 1]) -> eax (0 ok, -1 err)
aac_parse_ics_info:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi

    mov rdi, rbx
    call aac_read_bit           ; ics_reserved_bit
    mov rdi, rbx
    mov esi, 2
    call aac_read_bits          ; window_sequence (0..3)
    mov [rbx + AC_WIN_SEQ0 + r12*4], eax
    mov r13d, eax

    mov rdi, rbx
    call aac_read_bit           ; window_shape (0 or 1)
    mov [rbx + AC_WIN_SHP0 + r12*4], eax

    cmp r13d, 2                 ; EIGHT_SHORT_SEQUENCE?
    je .short_info

    ; Long window
    mov rdi, rbx
    mov esi, 6
    call aac_read_bits          ; max_sfb
    cmp eax, [rbx + AC_NUM_SWB_L]
    jbe .ms_l_ok
    mov eax, [rbx + AC_NUM_SWB_L]
.ms_l_ok:
    mov [rbx + AC_MAX_SFB0 + r12*4], eax
    mov rdi, rbx
    call aac_read_bit           ; predictor_data_present (must be 0 in AAC-LC)
    test eax, eax
    jnz .fail
    mov dword [rbx + AC_NUM_WG0 + r12*4], 1
    lea r8, [rbx + AC_WG_LEN0]
    test r12d, r12d
    jz .wg_l_set
    lea r8, [rbx + AC_WG_LEN1]
.wg_l_set:
    mov byte [r8], 1
    jmp .ok

.short_info:
    mov rdi, rbx
    mov esi, 4
    call aac_read_bits          ; max_sfb
    cmp eax, [rbx + AC_NUM_SWB_S]
    jbe .ms_s_ok
    mov eax, [rbx + AC_NUM_SWB_S]
.ms_s_ok:
    mov [rbx + AC_MAX_SFB0 + r12*4], eax
    mov rdi, rbx
    mov esi, 7
    call aac_read_bits          ; scale_factor_grouping (bits 6..0)
    lea r8, [rbx + AC_WG_LEN0]
    test r12d, r12d
    jz .wg_s_go
    lea r8, [rbx + AC_WG_LEN1]
.wg_s_go:
    xor edx, edx                ; cur_g = 0
    mov byte [r8], 1
    mov ecx, 6                  ; bit = 6 down to 0
.sfg_loop:
    bt eax, ecx
    jc .sfg_same
    inc edx
    mov byte [r8 + rdx], 1
    jmp .sfg_next
.sfg_same:
    inc byte [r8 + rdx]
.sfg_next:
    dec ecx
    jns .sfg_loop
    inc edx
    mov [rbx + AC_NUM_WG0 + r12*4], edx

.ok:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    mov eax, -1
    pop r13
    pop r12
    pop rbx
    ret

; Internal: aac_decode_ics(rdi=ctx, esi=ch [0 or 1], edx=common_window) -> eax (0/-1)
aac_decode_ics:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64
    ; [rsp+0]  = ch
    ; [rsp+4]  = common_window
    ; [rsp+8]  = is_short
    ; [rsp+12] = max_sfb
    ; [rsp+16] = num_wg
    ; [rsp+24] = wg_len_ptr
    ; [rsp+32] = sfb_cb_ptr
    ; [rsp+40] = sf_ptr
    ; [rsp+48] = tns_ptr
    ; [rsp+56] = sf_cur (d), [rsp+60] = noise_e (d)

    mov rbx, rdi
    mov [rsp + 0], esi
    mov [rsp + 4], edx
    mov [rbx + AC_CUR_CH], esi

    ; 1. global_gain (8 bits)
    mov rdi, rbx
    mov esi, 8
    call aac_read_bits
    mov ecx, [rsp + 0]
    mov [rbx + AC_GGAIN0 + rcx*4], eax

    ; 2. ics_info if !common_window
    cmp dword [rsp + 4], 0
    jne .got_info
    mov rdi, rbx
    mov esi, [rsp + 0]
    call aac_parse_ics_info
    test eax, eax
    jnz .fail

.got_info:
    mov ecx, [rsp + 0]
    xor eax, eax
    cmp dword [rbx + AC_WIN_SEQ0 + rcx*4], 2
    sete al
    mov [rsp + 8], eax          ; is_short
    mov eax, [rbx + AC_MAX_SFB0 + rcx*4]
    mov [rsp + 12], eax         ; max_sfb
    mov eax, [rbx + AC_NUM_WG0 + rcx*4]
    mov [rsp + 16], eax         ; num_wg

    test ecx, ecx
    jnz .ch1_ptrs
    lea rax, [rbx + AC_WG_LEN0]
    mov [rsp + 24], rax
    lea rax, [rbx + AC_SFB_CB0]
    mov [rsp + 32], rax
    lea rax, [rbx + AC_SF0]
    mov [rsp + 40], rax
    lea rax, [rbx + AC_TNS0]
    mov [rsp + 48], rax
    jmp .sect_data
.ch1_ptrs:
    lea rax, [rbx + AC_WG_LEN1]
    mov [rsp + 24], rax
    lea rax, [rbx + AC_SFB_CB1]
    mov [rsp + 32], rax
    lea rax, [rbx + AC_SF1]
    mov [rsp + 40], rax
    lea rax, [rbx + AC_TNS1]
    mov [rsp + 48], rax

    ; 3. Section data
.sect_data:
    mov rdi, [rsp + 32]
    mov esi, 512
    call mem_zero

    mov r14d, 5                 ; sect_bits = 5 (long) or 3 (short)
    mov r15d, 31                ; sect_esc
    cmp dword [rsp + 8], 0
    je .sd_go
    mov r14d, 3
    mov r15d, 7
.sd_go:
    xor r12d, r12d              ; g = 0
.sd_g:
    cmp r12d, [rsp + 16]
    jae .sf_data
    xor r13d, r13d              ; k = 0
.sd_k:
    cmp r13d, [rsp + 12]
    jae .sd_g_next
    cmp dword [rbx + AC_BS_EOF], 0
    jne .fail
    mov rdi, rbx
    mov esi, 4
    call aac_read_bits          ; sect_cb
    push rax
    xor ecx, ecx                ; sect_len = 0
.sd_len:
    push rcx
    mov rdi, rbx
    mov esi, r14d
    call aac_read_bits
    pop rcx
    add ecx, eax
    cmp eax, r15d
    je .sd_len
    pop rax                     ; sect_cb
    test ecx, ecx
    jz .fail
    mov r8, [rsp + 32]
    mov edx, r12d
    shl edx, 6
    add r8, rdx                 ; &sfb_cb[g][0]
.sd_fill:
    test ecx, ecx
    jz .sd_k
    cmp r13d, [rsp + 12]
    jae .fail
    mov [r8 + r13], al
    inc r13d
    dec ecx
    jmp .sd_fill
.sd_g_next:
    inc r12d
    jmp .sd_g

    ; 4. Scalefactor data
.sf_data:
    mov ecx, [rsp + 0]
    mov eax, [rbx + AC_GGAIN0 + rcx*4]
    mov [rsp + 56], eax         ; sf = global_gain
    sub eax, 90
    mov [rsp + 60], eax         ; noise_energy = global_gain - 90
    xor r14d, r14d              ; is_pos = 0
    mov r15d, 1                 ; noise_pcm_flag = 1

    xor r12d, r12d              ; g = 0
.sf_g:
    cmp r12d, [rsp + 16]
    jae .pulse_data
    xor r13d, r13d              ; sfb = 0
.sf_sfb:
    cmp r13d, [rsp + 12]
    jae .sf_g_next
    mov eax, r12d
    shl eax, 6
    add eax, r13d               ; flat_idx = g*64 + sfb
    mov r8, [rsp + 32]
    movzx ecx, byte [r8 + rax]  ; cb
    mov r9, [rsp + 40]          ; sf_ptr (int16)

    test ecx, ecx
    jz .sf_zero
    cmp ecx, 13
    je .sf_noise
    cmp ecx, 14
    je .sf_is
    cmp ecx, 15
    je .sf_is
    ; Normal spectral codebook (1..11)
    push rax
    push r9
    mov rdi, rbx
    xor esi, esi                ; SF Huffman table (0)
    call aac_huff_decode
    pop r9
    pop rdx                     ; flat_idx
    test eax, eax
    js .fail
    sub eax, 60
    add [rsp + 56], eax
    mov eax, [rsp + 56]
    mov [r9 + rdx*2], ax
    jmp .sf_next

.sf_zero:
    mov word [r9 + rax*2], 0
    jmp .sf_next

.sf_noise:
    push rax
    push r9
    test r15d, r15d
    jz .sf_n_huff
    xor r15d, r15d
    mov rdi, rbx
    mov esi, 9
    call aac_read_bits
    sub eax, 256
    jmp .sf_n_add
.sf_n_huff:
    mov rdi, rbx
    xor esi, esi
    call aac_huff_decode
    test eax, eax
    js .sf_n_fail
    sub eax, 60
.sf_n_add:
    pop r9
    pop rdx
    add [rsp + 60], eax
    mov eax, [rsp + 60]
    mov [r9 + rdx*2], ax
    jmp .sf_next
.sf_n_fail:
    pop r9
    pop rdx
    jmp .fail

.sf_is:
    push rax
    push r9
    mov rdi, rbx
    xor esi, esi
    call aac_huff_decode
    pop r9
    pop rdx
    test eax, eax
    js .fail
    sub eax, 60
    add r14d, eax
    mov [r9 + rdx*2], r14w

.sf_next:
    inc r13d
    jmp .sf_sfb
.sf_g_next:
    inc r12d
    jmp .sf_g

    ; 5. Pulse data
.pulse_data:
    mov rdi, rbx
    call aac_read_bit
    mov [rbx + AC_PULSE_PRES], eax
    test eax, eax
    jz .tns_data
    cmp dword [rsp + 8], 0
    jne .fail                   ; pulse not allowed in short windows
    mov rdi, rbx
    mov esi, 2
    call aac_read_bits
    inc eax
    mov [rbx + AC_PULSE_NUM], eax
    mov rdi, rbx
    mov esi, 6
    call aac_read_bits
    mov [rbx + AC_PULSE_SFB], eax
    xor r12d, r12d
.pls_l:
    cmp r12d, [rbx + AC_PULSE_NUM]
    jae .tns_data
    mov rdi, rbx
    mov esi, 5
    call aac_read_bits
    mov [rbx + AC_PULSE_OFF + r12], al
    mov rdi, rbx
    mov esi, 4
    call aac_read_bits
    mov [rbx + AC_PULSE_AMP + r12], al
    inc r12d
    jmp .pls_l

    ; 6. TNS data
.tns_data:
    mov r14, [rsp + 48]         ; tns_ptr
    mov rdi, r14
    mov esi, TNS_CH_STRIDE
    call mem_zero
    mov rdi, rbx
    call aac_read_bit
    mov [r14], eax              ; tns_present
    test eax, eax
    jz .gain_ctrl

    mov r15d, 1                 ; n_wins = 1 (long) or 8 (short)
    cmp dword [rsp + 8], 0
    je .tns_w_init
    mov r15d, 8
.tns_w_init:
    xor r12d, r12d              ; w = 0..n_wins-1
.tns_w:
    cmp r12d, r15d
    jae .gain_ctrl
    mov esi, 2                  ; n_filt bits (2 long, 1 short)
    cmp dword [rsp + 8], 0
    je .tns_nf
    mov esi, 1
.tns_nf:
    mov rdi, rbx
    call aac_read_bits
    mov [r14 + 4 + r12], al     ; n_filt[w]
    test eax, eax
    jz .tns_w_next
    push rax                    ; save n_filt
    mov rdi, rbx
    call aac_read_bit           ; coef_res (0 or 1)
    mov edx, eax                ; coef_res
    pop rax                     ; n_filt
    xor r13d, r13d              ; f = 0..n_filt-1
.tns_f:
    cmp r13d, eax
    jae .tns_w_next
    push rax
    push rdx
    ; filt_ptr = tns_ptr + 16 + w*96 + f*32
    imul ecx, r12d, TNS_WIN_STRIDE
    imul r8d, r13d, TNS_FILT_STRIDE
    lea r9, [r14 + TNS_FILT_OFF + rcx]
    add r9, r8
    push r9
    ; length (6 long, 4 short)
    mov esi, 6
    cmp dword [rsp + 8 + 24], 0
    je .tns_len
    mov esi, 4
.tns_len:
    mov rdi, rbx
    call aac_read_bits
    mov r9, [rsp]
    mov [r9 + 0], al
    ; order (5 long, 3 short)
    mov esi, 5
    cmp dword [rsp + 8 + 24], 0
    je .tns_ord
    mov esi, 3
.tns_ord:
    mov rdi, rbx
    call aac_read_bits
    mov r9, [rsp]
    cmp eax, 20
    jbe .tns_ord_ok
    mov eax, 20
.tns_ord_ok:
    mov [r9 + 1], al
    test eax, eax
    jz .tns_f_done
    mov edx, [rsp + 8]          ; coef_res
    mov [r9 + 3], dl
    push rax                    ; save order
    mov rdi, rbx
    call aac_read_bit           ; direction
    mov r9, [rsp + 8]
    mov [r9 + 2], al
    mov rdi, rbx
    call aac_read_bit           ; coef_compress
    mov ecx, [rsp + 16]         ; coef_res
    add ecx, 3
    sub ecx, eax                ; coef_len = coef_res + 3 - coef_compress (2..4)
    pop r10                     ; order
    mov r9, [rsp]               ; filt_ptr
    xor r11d, r11d              ; i = 0..order-1
.tns_c:
    cmp r11d, r10d
    jae .tns_f_done
    push rcx
    push r9
    push r10
    push r11
    mov rdi, rbx
    mov esi, ecx
    call aac_read_bits
    pop r11
    pop r10
    pop r9
    pop rcx
    ; Sign-extend from coef_len bits
    mov edx, 1
    dec ecx
    shl edx, cl                 ; 1 << (coef_len - 1)
    inc ecx
    cmp eax, edx
    jl .tns_c_st
    shl edx, 1
    sub eax, edx
.tns_c_st:
    mov [r9 + 4 + r11], al
    inc r11d
    jmp .tns_c
.tns_f_done:
    pop r9
    pop rdx
    pop rax
    inc r13d
    jmp .tns_f
.tns_w_next:
    inc r12d
    jmp .tns_w

    ; 7. Gain control (must be 0 in AAC-LC)
.gain_ctrl:
    mov rdi, rbx
    call aac_read_bit
    test eax, eax
    jnz .fail

    ; 8. Spectral data -> int32 qspec[1024] in AC_SHORT_TMP, then pulse + dequant -> AC_SPEC
    lea rdi, [rbx + AC_SHORT_TMP]
    mov esi, 4096
    call mem_zero

    xor r12d, r12d              ; g = 0
    xor r14d, r14d              ; win_base = 0
.sp_g:
    cmp r12d, [rsp + 16]
    jae .apply_pulse
    mov r8, [rsp + 24]
    movzx r15d, byte [r8 + r12] ; grp_len

    xor r13d, r13d              ; sfb = 0
.sp_sfb:
    cmp r13d, [rsp + 12]
    jae .sp_g_next
    mov eax, r12d
    shl eax, 6
    add eax, r13d
    mov r8, [rsp + 32]
    movzx ecx, byte [r8 + rax]  ; cb
    cmp ecx, 1
    jb .sp_sfb_next
    cmp ecx, 11
    ja .sp_sfb_next

    ; Get [s0, s1) for this sfb
    cmp dword [rsp + 8], 0
    jne .sp_swb_s
    movzx eax, word [rbx + AC_SWB_LONG + r13*2]
    movzx edx, word [rbx + AC_SWB_LONG + r13*2 + 2]
    jmp .sp_win_init
.sp_swb_s:
    movzx eax, word [rbx + AC_SWB_SHORT + r13*2]
    movzx edx, word [rbx + AC_SWB_SHORT + r13*2 + 2]

.sp_win_init:
    ; Loop w_in_g = 0..grp_len-1
    push r12
    push r13
    push r14
    push r15
    ; Stack: [rsp+0]=grp_len, [rsp+8]=win_base, [rsp+16]=sfb, [rsp+24]=g
    mov r12d, ecx               ; cb (1..11)
    mov r13d, eax               ; s0
    mov r14d, edx               ; s1
    xor r15d, r15d              ; w_in_g = 0
.sp_win:
    cmp r15d, [rsp + 0]
    jae .sp_win_done
    mov eax, [rsp + 8]          ; win_base
    add eax, r15d               ; win = win_base + w_in_g
    shl eax, 7                  ; win * 128 (0 for long!)
    lea r8d, [eax + r13d]       ; pos = win*128 + s0
    lea r9d, [eax + r14d]       ; end = win*128 + s1

.sp_line:
    cmp r8d, r9d
    jae .sp_win_next
    push r8
    push r9
    mov rdi, rbx
    mov esi, r12d
    call aac_huff_decode
    pop r9
    pop r8
    test eax, eax
    js .sp_fail

    ; Unpack tuple according to codebook r12d (1..11)
    cmp r12d, 4
    ja .sp_2tup

    ; --- 4-tuple (cb 1..4): base 3, digits (w, x, y, z) ---
    ; w = sym/27, r = sym%27, x = r/9, r %= 9, y = r/3, z = r%3
    mov ecx, 27
    xor edx, edx
    div ecx                     ; eax=w, edx=rem
    mov r10d, eax
    mov eax, edx
    mov ecx, 9
    xor edx, edx
    div ecx                     ; eax=x, edx=rem
    mov r11d, eax
    mov eax, edx
    mov ecx, 3
    xor edx, edx
    div ecx                     ; eax=y, edx=z
    ; Pack 4 values on stack for uniform sign handling
    sub rsp, 16
    mov [rsp + 0], r10d
    mov [rsp + 4], r11d
    mov [rsp + 8], eax
    mov [rsp + 12], edx
    cmp r12d, 2
    ja .sp4_unsig
    ; Signed (cb 1, 2): subtract 1 from each
    dec dword [rsp + 0]
    dec dword [rsp + 4]
    dec dword [rsp + 8]
    dec dword [rsp + 12]
    jmp .sp4_store
.sp4_unsig:
    ; Unsigned (cb 3, 4): read 1 sign bit for each nonzero element
    xor ecx, ecx
.sp4_sl:
    cmp ecx, 4
    jae .sp4_store
    cmp dword [rsp + rcx*4], 0
    je .sp4_sn
    push rcx
    push r8
    push r9
    mov rdi, rbx
    call aac_read_bit
    pop r9
    pop r8
    pop rcx
    test eax, eax
    jz .sp4_sn
    neg dword [rsp + rcx*4]
.sp4_sn:
    inc ecx
    jmp .sp4_sl
.sp4_store:
    mov eax, [rsp + 0]
    mov [rbx + AC_SHORT_TMP + r8*4], eax
    mov eax, [rsp + 4]
    mov [rbx + AC_SHORT_TMP + r8*4 + 4], eax
    mov eax, [rsp + 8]
    mov [rbx + AC_SHORT_TMP + r8*4 + 8], eax
    mov eax, [rsp + 12]
    mov [rbx + AC_SHORT_TMP + r8*4 + 12], eax
    add rsp, 16
    add r8d, 4
    jmp .sp_line

    ; --- 2-tuple (cb 5..11) ---
.sp_2tup:
    cmp r12d, 6
    jbe .sp2_sig9
    cmp r12d, 8
    jbe .sp2_u8
    cmp r12d, 10
    jbe .sp2_u13
    ; cb 11: base 17, unsigned + escape!
    mov ecx, 17
    xor edx, edx
    div ecx                     ; eax=y, edx=z
    mov r10d, eax
    mov r11d, edx
    xor eax, eax                ; sy = 0
    xor edx, edx                ; sz = 0
    ; Read signs FIRST for BOTH y and z!
    test r10d, r10d
    jz .cb11_sz
    push r8
    push r9
    push r10
    push r11
    mov rdi, rbx
    call aac_read_bit
    pop r11
    pop r10
    pop r9
    pop r8
.cb11_sz:
    push rax                    ; [rsp+0] = sy
    xor eax, eax
    test r11d, r11d
    jz .cb11_escy
    push r8
    push r9
    push r10
    push r11
    mov rdi, rbx
    call aac_read_bit
    pop r11
    pop r10
    pop r9
    pop r8
.cb11_escy:
    push rax                    ; [rsp+0] = sz, [rsp+8] = sy
    ; Escape for y if r10d == 16
    cmp r10d, 16
    jne .cb11_escz
    push r8
    push r9
    push r11
    mov rdi, rbx
    call aac_read_escape
    mov r10d, eax
    pop r11
    pop r9
    pop r8
.cb11_escz:
    cmp r11d, 16
    jne .cb11_apply_s
    push r8
    push r9
    push r10
    mov rdi, rbx
    call aac_read_escape
    mov r11d, eax
    pop r10
    pop r9
    pop r8
.cb11_apply_s:
    pop rdx                     ; sz
    pop rax                     ; sy
    test eax, eax
    jz .cb11_az
    neg r10d
.cb11_az:
    test edx, edx
    jz .sp2_store
    neg r11d
    jmp .sp2_store

.sp2_sig9:
    mov ecx, 9
    xor edx, edx
    div ecx
    sub eax, 4
    sub edx, 4
    mov r10d, eax
    mov r11d, edx
    jmp .sp2_store

.sp2_u8:
    mov r10d, eax
    shr r10d, 3
    mov r11d, eax
    and r11d, 7
    jmp .sp2_unsig_s

.sp2_u13:
    mov ecx, 13
    xor edx, edx
    div ecx
    mov r10d, eax
    mov r11d, edx

.sp2_unsig_s:
    test r10d, r10d
    jz .sp2_us2
    push r8
    push r9
    push r10
    push r11
    mov rdi, rbx
    call aac_read_bit
    pop r11
    pop r10
    pop r9
    pop r8
    test eax, eax
    jz .sp2_us2
    neg r10d
.sp2_us2:
    test r11d, r11d
    jz .sp2_store
    push r8
    push r9
    push r10
    push r11
    mov rdi, rbx
    call aac_read_bit
    pop r11
    pop r10
    pop r9
    pop r8
    test eax, eax
    jz .sp2_store
    neg r11d

.sp2_store:
    mov [rbx + AC_SHORT_TMP + r8*4], r10d
    mov [rbx + AC_SHORT_TMP + r8*4 + 4], r11d
    add r8d, 2
    jmp .sp_line

.sp_fail:
    add rsp, 32
    jmp .fail

.sp_win_next:
    inc r15d
    jmp .sp_win
.sp_win_done:
    pop r15
    pop r14
    pop r13
    pop r12
.sp_sfb_next:
    inc r13d
    jmp .sp_sfb
.sp_g_next:
    add r14d, r15d              ; win_base += grp_len
    inc r12d
    jmp .sp_g

    ; 9. Apply Pulse Data (long windows only)
.apply_pulse:
    cmp dword [rbx + AC_PULSE_PRES], 0
    je .inv_quant
    mov eax, [rbx + AC_PULSE_SFB]
    cmp eax, [rbx + AC_NUM_SWB_L]
    jae .inv_quant
    movzx edx, word [rbx + AC_SWB_LONG + rax*2] ; k = swb_offset[pulse_start_sfb]
    xor ecx, ecx
.pls_ap:
    cmp ecx, [rbx + AC_PULSE_NUM]
    jae .inv_quant
    movzx eax, byte [rbx + AC_PULSE_OFF + rcx]
    add edx, eax
    cmp edx, 1024
    jae .inv_quant
    movzx r8d, byte [rbx + AC_PULSE_AMP + rcx]
    mov eax, [rbx + AC_SHORT_TMP + rdx*4]
    test eax, eax
    jle .pls_neg
    add eax, r8d
    jmp .pls_st
.pls_neg:
    sub eax, r8d
.pls_st:
    mov [rbx + AC_SHORT_TMP + rdx*4], eax
    inc ecx
    jmp .pls_ap

    ; 10. Inverse Quantization & Rescaling (spec[ch][0..1023])
.inv_quant:
    lea r14, [rbx + AC_SPEC0]
    cmp dword [rsp + 0], 0
    je .iq_zero
    lea r14, [rbx + AC_SPEC1]
.iq_zero:
    mov rdi, r14
    mov esi, 4096
    call mem_zero

    xor r12d, r12d              ; g = 0
    xor r15d, r15d              ; win_base = 0
.iq_g:
    cmp r12d, [rsp + 16]
    jae .ok
    mov r8, [rsp + 24]
    movzx ecx, byte [r8 + r12]  ; grp_len
    push rcx                    ; [rsp+0] = grp_len

    xor r13d, r13d              ; sfb = 0
.iq_sfb:
    cmp r13d, [rsp + 12 + 8]
    jae .iq_g_next
    mov eax, r12d
    shl eax, 6
    add eax, r13d
    mov r8, [rsp + 32 + 8]
    movzx ecx, byte [r8 + rax]  ; cb
    test ecx, ecx
    jz .iq_sfb_next
    cmp ecx, 14
    jae .iq_sfb_next            ; IS handled in CPE

    ; Compute gain = 2^(0.25 * (sf - 100))
    mov r9, [rsp + 40 + 8]
    movsx edi, word [r9 + rax*2] ; sf
    cmp ecx, 13
    je .iq_pns
    sub edi, 100
    call aac_pow2_qtr_f32       ; xmm0 = gain (f32)
    movss xmm6, xmm0

    ; Get [s0, s1)
    cmp dword [rsp + 8 + 8], 0
    jne .iq_swb_s
    movzx r8d, word [rbx + AC_SWB_LONG + r13*2]
    movzx r9d, word [rbx + AC_SWB_LONG + r13*2 + 2]
    jmp .iq_win_init
.iq_swb_s:
    movzx r8d, word [rbx + AC_SWB_SHORT + r13*2]
    movzx r9d, word [rbx + AC_SWB_SHORT + r13*2 + 2]

.iq_win_init:
    xor r10d, r10d              ; w_in_g = 0
.iq_win:
    cmp r10d, [rsp + 0]
    jae .iq_sfb_next
    mov eax, r15d
    add eax, r10d
    shl eax, 7                  ; win * 128
    lea ecx, [eax + r8d]        ; pos
    lea edx, [eax + r9d]        ; end
.iq_line:
    cmp ecx, edx
    jae .iq_win_next
    mov eax, [rbx + AC_SHORT_TMP + rcx*4]
    test eax, eax
    jz .iq_line_next
    mov r11d, eax
    test eax, eax
    jns .iq_abs
    neg eax
.iq_abs:
    cmp eax, 256
    jae .iq_big
    movss xmm0, [rbx + AC_POW43_TBL + rax*4]
    jmp .iq_sgn
.iq_big:
    push rcx
    push rdx
    push r8
    push r9
    push r10
    push r11
    sub rsp, 16
    movss [rsp], xmm6
    mov edi, eax
    call aac_pow43_f32
    movss xmm6, [rsp]
    add rsp, 16
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdx
    pop rcx
.iq_sgn:
    test r11d, r11d
    jns .iq_mul
    xorps xmm0, [rel aac_f32_neg_mask]
.iq_mul:
    mulss xmm0, xmm6
    movss [r14 + rcx*4], xmm0
.iq_line_next:
    inc ecx
    jmp .iq_line
.iq_win_next:
    inc r10d
    jmp .iq_win

    ; Perceptual Noise Substitution (cb == 13)
.iq_pns:
    ; Fill band with PRNG noise scaled by 2^(0.25 * noise_e) * norm
    call aac_pow2_qtr_f32       ; xmm0 = 2^(0.25 * noise_e)
    mulss xmm0, [rel aac_f32_pns_scale]
    movss xmm6, xmm0
    cmp dword [rsp + 8 + 8], 0
    jne .pns_swb_s
    movzx r8d, word [rbx + AC_SWB_LONG + r13*2]
    movzx r9d, word [rbx + AC_SWB_LONG + r13*2 + 2]
    jmp .pns_win_init
.pns_swb_s:
    movzx r8d, word [rbx + AC_SWB_SHORT + r13*2]
    movzx r9d, word [rbx + AC_SWB_SHORT + r13*2 + 2]
.pns_win_init:
    xor r10d, r10d
.pns_win:
    cmp r10d, [rsp + 0]
    jae .iq_sfb_next
    mov eax, r15d
    add eax, r10d
    shl eax, 7
    lea ecx, [eax + r8d]
    lea edx, [eax + r9d]
.pns_line:
    cmp ecx, edx
    jae .pns_wn
    mov eax, [rbx + AC_PRNG]
    imul eax, eax, 1664525
    add eax, 1013904223
    mov [rbx + AC_PRNG], eax
    cvtsi2ss xmm0, eax
    mulss xmm0, xmm6
    movss [r14 + rcx*4], xmm0
    inc ecx
    jmp .pns_line
.pns_wn:
    inc r10d
    jmp .pns_win

.iq_sfb_next:
    inc r13d
    jmp .iq_sfb
.iq_g_next:
    pop rcx
    add r15d, ecx
    inc r12d
    jmp .iq_g

.ok:
    xor eax, eax
    jmp .out
.fail:
    mov eax, -1
.out:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: aac_read_escape(rdi=ctx) -> eax (16..8191)
aac_read_escape:
    push rbx
    push r12
    mov rbx, rdi
    mov r12d, 4                 ; bits = 4
.ones:
    cmp r12d, 13
    jae .read_rem
    mov rdi, rbx
    call aac_read_bit
    test eax, eax
    jz .read_rem
    inc r12d
    jmp .ones
.read_rem:
    mov rdi, rbx
    mov esi, r12d
    call aac_read_bits
    mov edx, 1
    mov ecx, r12d
    shl edx, cl
    or eax, edx
    pop r12
    pop rbx
    ret

; ============================================================================
; TNS Filtering (ISO/IEC 14496-3 Section 4.6.9)
; ============================================================================

; Internal: aac_apply_tns(rdi=ctx, esi=ch [0 or 1])
aac_apply_tns:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48
    ; [rsp+0]  = ch, [rsp+4] = is_short, [rsp+8] = n_wins
    ; [rsp+16] = spec_ptr, [rsp+24] = tns_ptr, [rsp+32] = bottom (d), [rsp+36] = top (d)

    mov rbx, rdi
    mov [rsp + 0], esi
    lea rax, [rbx + AC_TNS0]
    lea rcx, [rbx + AC_SPEC0]
    test esi, esi
    jz .ptrs_ok
    lea rax, [rbx + AC_TNS1]
    lea rcx, [rbx + AC_SPEC1]
.ptrs_ok:
    mov [rsp + 24], rax
    mov [rsp + 16], rcx
    cmp dword [rax], 0
    je .done

    xor edx, edx
    cmp dword [rbx + AC_WIN_SEQ0 + rsi*4], 2
    sete dl
    mov [rsp + 4], edx
    mov eax, 1
    test edx, edx
    jz .nw_ok
    mov eax, 8
.nw_ok:
    mov [rsp + 8], eax

    xor r12d, r12d              ; w = 0..n_wins-1
.w_loop:
    cmp r12d, [rsp + 8]
    jae .done
    mov r14, [rsp + 24]
    movzx r15d, byte [r14 + 4 + r12] ; n_filt[w]
    test r15d, r15d
    jz .w_next

    ; bottom = num_swb (long or short)
    mov eax, [rbx + AC_NUM_SWB_L]
    cmp dword [rsp + 4], 0
    je .bot_ok
    mov eax, [rbx + AC_NUM_SWB_S]
.bot_ok:
    mov [rsp + 32], eax         ; bottom

    xor r13d, r13d              ; f = 0..n_filt-1
.f_loop:
    cmp r13d, r15d
    jae .w_next
    imul ecx, r12d, TNS_WIN_STRIDE
    imul edx, r13d, TNS_FILT_STRIDE
    lea r8, [r14 + TNS_FILT_OFF + rcx]
    add r8, rdx                 ; filt_ptr

    mov eax, [rsp + 32]         ; top = bottom
    mov [rsp + 36], eax
    movzx ecx, byte [r8 + 0]    ; length
    sub eax, ecx
    jns .b_cl
    xor eax, eax
.b_cl:
    mov [rsp + 32], eax         ; new bottom
    movzx edx, byte [r8 + 1]    ; order
    test edx, edx
    jz .f_next
    cmp edx, 20
    ja .f_next

    ; Clamp top & bottom to min(max_sfb, tns_max_bands)
    mov ecx, [rsp + 0]
    mov eax, [rbx + AC_MAX_SFB0 + rcx*4]
    mov r9d, [rbx + AC_TNS_MAX_L]
    cmp dword [rsp + 4], 0
    je .mxb_ok
    mov r9d, [rbx + AC_TNS_MAX_S]
.mxb_ok:
    cmp eax, r9d
    jbe .mxb_c
    mov eax, r9d
.mxb_c:
    mov r9d, [rsp + 36]         ; top
    cmp r9d, eax
    jbe .t_ok
    mov r9d, eax
.t_ok:
    mov r10d, [rsp + 32]        ; bottom
    cmp r10d, eax
    jbe .bo_ok
    mov r10d, eax
.bo_ok:
    cmp r9d, r10d
    jle .f_next

    ; Convert sfb [bottom, top) to spectral line [start, end)
    cmp dword [rsp + 4], 0
    jne .s_idx
    movzx r10d, word [rbx + AC_SWB_LONG + r10*2]
    movzx r9d,  word [rbx + AC_SWB_LONG + r9*2]
    jmp .build_lpc
.s_idx:
    movzx r10d, word [rbx + AC_SWB_SHORT + r10*2]
    movzx r9d,  word [rbx + AC_SWB_SHORT + r9*2]

.build_lpc:
    sub r9d, r10d               ; size = end - start
    jle .f_next
    ; Save start(r10), size(r9), order(rdx), filt_ptr(r8)
    push r8
    push r9
    push r10
    push rdx

    ; 1. Dequantize reflection coeffs into AC_TNS_TMP[0..order-1]
    movzx ecx, byte [r8 + 3]    ; coef_res (0 or 1)
    mov eax, 1
    add ecx, 2
    shl eax, cl                 ; 1 << (coef_res + 2) (4 or 8)
    cvtsi2sd xmm6, eax
    movsd xmm7, xmm6
    subsd xmm6, [rel aac_f64_half] ; iqfac_p_num = 2^(res+2) - 0.5
    addsd xmm7, [rel aac_f64_half] ; iqfac_m_num = 2^(res+2) + 0.5
    divsd xmm6, [rel aac_f64_half_pi]
    divsd xmm7, [rel aac_f64_half_pi]

    xor ecx, ecx
.dq_loop:
    cmp ecx, [rsp + 0]
    jae .levinson
    mov r8, [rsp + 24]
    movsx eax, byte [r8 + 4 + rcx]
    cvtsi2sd xmm0, eax
    test eax, eax
    js .dq_neg
    divsd xmm0, xmm6
    jmp .dq_sin
.dq_neg:
    divsd xmm0, xmm7
.dq_sin:
    push rcx
    sub rsp, 32
    movsd [rsp + 0], xmm6
    movsd [rsp + 16], xmm7
    call aac_sincos_f64
    movsd xmm6, [rsp + 0]
    movsd xmm7, [rsp + 16]
    add rsp, 32
    pop rcx
    cvtsd2ss xmm0, xmm0
    movss [rbx + AC_TNS_TMP + rcx*4], xmm0
    inc ecx
    jmp .dq_loop

    ; 2. Levinson-Durbin: reflection[0..order-1] -> LPC[1..order]
.levinson:
    mov r10d, [rsp + 0]         ; order
    mov ecx, 1                  ; m = 1..order
.ld_m:
    cmp ecx, r10d
    ja .run_ar
    movss xmm0, [rbx + AC_TNS_TMP + rcx*4 - 4] ; r = refl[m-1]
    movss [rbx + AC_TNS_STATE + rcx*4], xmm0   ; b[m] = r
    mov edx, 1                  ; i = 1..m-1
.ld_i:
    cmp edx, ecx
    jae .ld_copy
    mov eax, ecx
    sub eax, edx                ; m - i
    movss xmm1, [rbx + AC_TNS_LPC + rdx*4]
    movss xmm2, [rbx + AC_TNS_LPC + rax*4]
    mulss xmm2, xmm0
    addss xmm1, xmm2
    movss [rbx + AC_TNS_STATE + rdx*4], xmm1
    inc edx
    jmp .ld_i
.ld_copy:
    mov edx, 1
.ld_cp:
    cmp edx, ecx
    ja .ld_next
    movss xmm1, [rbx + AC_TNS_STATE + rdx*4]
    movss [rbx + AC_TNS_LPC + rdx*4], xmm1
    inc edx
    jmp .ld_cp
.ld_next:
    inc ecx
    jmp .ld_m

    ; 3. All-pole AR filter on spec[w*128 + start .. end-1]
.run_ar:
    pop r10                     ; order
    pop r11                     ; start
    pop r9                      ; size
    pop r8                      ; filt_ptr

    lea rdi, [rbx + AC_TNS_STATE]
    mov esi, 96
    push r8
    push r9
    push r10
    push r11
    call mem_zero
    pop r11
    pop r10
    pop r9
    pop r8

    mov eax, r12d
    shl eax, 7                  ; w * 128
    add r11d, eax               ; pos = w*128 + start
    mov ecx, 1                  ; inc = +1
    cmp byte [r8 + 2], 0        ; direction
    je .ar_go
    add r11d, r9d
    dec r11d                    ; pos = end - 1
    mov ecx, -1                 ; inc = -1
.ar_go:
    mov r8, [rsp + 16]          ; spec_ptr
.ar_loop:
    test r9d, r9d
    jle .f_next
    movss xmm0, [r8 + r11*4]    ; x
    mov edx, 1
.ar_tap:
    cmp edx, r10d
    ja .ar_shift
    movss xmm1, [rbx + AC_TNS_LPC + rdx*4]
    movss xmm2, [rbx + AC_TNS_STATE + rdx*4 - 4]
    mulss xmm1, xmm2
    subss xmm0, xmm1
    inc edx
    jmp .ar_tap
.ar_shift:
    mov edx, r10d
    dec edx
.ar_sh:
    test edx, edx
    jle .ar_st
    movss xmm1, [rbx + AC_TNS_STATE + rdx*4 - 4]
    movss [rbx + AC_TNS_STATE + rdx*4], xmm1
    dec edx
    jmp .ar_sh
.ar_st:
    movss [rbx + AC_TNS_STATE], xmm0
    movss [r8 + r11*4], xmm0
    add r11d, ecx
    dec r9d
    jmp .ar_loop

.f_next:
    inc r13d
    jmp .f_loop
.w_next:
    inc r12d
    jmp .w_loop
.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; IMDCT + Windowing + Overlap-Add for One Channel -> float[1024] in AC_IMDCT_OUT
; ============================================================================

; Internal: aac_synth_channel(rdi=ctx, esi=ch [0 or 1])
; Synthesizes 1024 time-domain float samples into AC_IMDCT_OUT[0..1023]
; and updates AC_OVERLAP{0,1} and AC_PREV_SHP{0,1}.
aac_synth_channel:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48
    ; [rsp+0]  = ch, [rsp+4] = win_seq, [rsp+8] = cur_shp, [rsp+12] = prev_shp
    ; [rsp+16] = spec_ptr, [rsp+24] = ov_ptr
    ; [rsp+32] = wl_prev, [rsp+40] = wl_cur

    mov rbx, rdi
    mov [rsp + 0], esi
    mov eax, [rbx + AC_WIN_SEQ0 + rsi*4]
    mov [rsp + 4], eax
    mov eax, [rbx + AC_WIN_SHP0 + rsi*4]
    mov [rsp + 8], eax
    mov eax, [rbx + AC_PREV_SHP0 + rsi*4]
    mov [rsp + 12], eax

    ; Apply TNS first
    call aac_apply_tns

    mov esi, [rsp + 0]
    lea rax, [rbx + AC_SPEC0]
    lea rcx, [rbx + AC_OVERLAP0]
    test esi, esi
    jz .chp_ok
    lea rax, [rbx + AC_SPEC1]
    lea rcx, [rbx + AC_OVERLAP1]
.chp_ok:
    mov [rsp + 16], rax
    mov [rsp + 24], rcx

    cmp dword [rsp + 4], 2      ; EIGHT_SHORT?
    je .eight_short

    ; --- Long IMDCT (ONLY_LONG=0, LONG_START=1, LONG_STOP=3) ---
    mov rdi, rbx
    mov rsi, [rsp + 16]
    lea rdx, [rbx + AC_IMDCT_OUT]
    mov ecx, 1024
    call aac_imdct

    ; Select left window pointers (prev_shp) & right window pointers (cur_shp)
    lea r12, [rbx + AC_WIN_LSIN]
    cmp dword [rsp + 12], 0
    je .wl_p_ok
    lea r12, [rbx + AC_WIN_LKBD]
.wl_p_ok:
    lea r13, [rbx + AC_WIN_LSIN]
    cmp dword [rsp + 8], 0
    je .wl_c_ok
    lea r13, [rbx + AC_WIN_LKBD]
.wl_c_ok:
    mov r14, [rsp + 24]         ; overlap
    lea r15, [rbx + AC_IMDCT_OUT]

    ; Left half (0..1023): ONLY_LONG & LONG_START use long win; LONG_STOP uses 0/short/1
    cmp dword [rsp + 4], 3      ; LONG_STOP?
    je .left_stop

    xor ecx, ecx
.l_long:
    cmp ecx, 1024
    jae .right_half
    movss xmm0, [r15 + rcx*4]
    mulss xmm0, [r12 + rcx*4]
    addss xmm0, [r14 + rcx*4]
    movss [r15 + rcx*4], xmm0
    inc ecx
    jmp .l_long

.left_stop:
    lea r8, [rbx + AC_WIN_SSIN]
    cmp dword [rsp + 12], 0
    je .ls_ok
    lea r8, [rbx + AC_WIN_SKBD]
.ls_ok:
    ; 0..447: out = overlap + 0
    xor ecx, ecx
.ls_0:
    cmp ecx, 448
    jae .ls_1
    movss xmm0, [r14 + rcx*4]
    movss [r15 + rcx*4], xmm0
    inc ecx
    jmp .ls_0
.ls_1:
    ; 448..575: out = overlap + imdct * ws_prev[c-448]
    cmp ecx, 576
    jae .ls_2
    lea eax, [ecx - 448]
    movss xmm0, [r15 + rcx*4]
    mulss xmm0, [r8 + rax*4]
    addss xmm0, [r14 + rcx*4]
    movss [r15 + rcx*4], xmm0
    inc ecx
    jmp .ls_1
.ls_2:
    ; 576..1023: out = overlap + imdct * 1.0
    cmp ecx, 1024
    jae .right_half
    movss xmm0, [r15 + rcx*4]
    addss xmm0, [r14 + rcx*4]
    movss [r15 + rcx*4], xmm0
    inc ecx
    jmp .ls_2

.right_half:
    ; Right half -> overlap[0..1023]
    cmp dword [rsp + 4], 1      ; LONG_START?
    je .right_start

    xor ecx, ecx
.r_long:
    cmp ecx, 1024
    jae .update_shp
    mov eax, 1023
    sub eax, ecx
    movss xmm0, [r15 + 4096 + rcx*4]
    mulss xmm0, [r13 + rax*4]
    movss [r14 + rcx*4], xmm0
    inc ecx
    jmp .r_long

.right_start:
    lea r8, [rbx + AC_WIN_SSIN]
    cmp dword [rsp + 8], 0
    je .rs_ok
    lea r8, [rbx + AC_WIN_SKBD]
.rs_ok:
    xor ecx, ecx
.rs_0:
    cmp ecx, 448
    jae .rs_1
    movss xmm0, [r15 + 4096 + rcx*4]
    movss [r14 + rcx*4], xmm0
    inc ecx
    jmp .rs_0
.rs_1:
    cmp ecx, 576
    jae .rs_2
    mov eax, 575
    sub eax, ecx                ; 127..0
    movss xmm0, [r15 + 4096 + rcx*4]
    mulss xmm0, [r8 + rax*4]
    movss [r14 + rcx*4], xmm0
    inc ecx
    jmp .rs_1
.rs_2:
    cmp ecx, 1024
    jae .update_shp
    mov dword [r14 + rcx*4], 0
    inc ecx
    jmp .rs_2

    ; --- EIGHT_SHORT_SEQUENCE (8 x 128-pt IMDCT + overlap-add) ---
.eight_short:
    lea rdi, [rbx + AC_SHORT_TMP]
    mov esi, 8192
    call mem_zero

    lea r12, [rbx + AC_WIN_SSIN]
    cmp dword [rsp + 12], 0
    je .wsp_ok
    lea r12, [rbx + AC_WIN_SKBD] ; ws_prev
.wsp_ok:
    lea r13, [rbx + AC_WIN_SSIN]
    cmp dword [rsp + 8], 0
    je .wsc_ok
    lea r13, [rbx + AC_WIN_SKBD] ; ws_cur
.wsc_ok:
    xor r14d, r14d              ; w = 0..7
.es_loop:
    cmp r14d, 8
    jae .es_finish
    mov eax, r14d
    shl eax, 9                  ; w * 128 * 4
    mov rsi, [rsp + 16]
    add rsi, rax
    mov rdi, rbx
    lea rdx, [rbx + AC_IMDCT_OUT]
    mov ecx, 128
    call aac_imdct

    ; Window left (w==0 ? ws_prev : ws_cur) & right (ws_cur reversed) into AC_SHORT_TMP[448 + w*128]
    mov r8, r13                 ; left win = ws_cur
    test r14d, r14d
    jnz .es_wl_ok
    mov r8, r12                 ; w==0 -> ws_prev
.es_wl_ok:
    mov eax, r14d
    shl eax, 7
    add eax, 448                ; base = 448 + w*128
    lea r9, [rbx + AC_SHORT_TMP + rax*4]
    lea r10, [rbx + AC_IMDCT_OUT]
    xor ecx, ecx
.es_wl:
    cmp ecx, 128
    jae .es_wr_init
    movss xmm0, [r10 + rcx*4]
    mulss xmm0, [r8 + rcx*4]
    addss xmm0, [r9 + rcx*4]
    movss [r9 + rcx*4], xmm0
    inc ecx
    jmp .es_wl
.es_wr_init:
    xor ecx, ecx
.es_wr:
    cmp ecx, 128
    jae .es_next
    mov eax, 127
    sub eax, ecx
    movss xmm0, [r10 + 512 + rcx*4]
    mulss xmm0, [r13 + rax*4]
    addss xmm0, [r9 + 512 + rcx*4]
    movss [r9 + 512 + rcx*4], xmm0
    inc ecx
    jmp .es_wr
.es_next:
    inc r14d
    jmp .es_loop

.es_finish:
    ; out[0..1023] = overlap + short_tmp[0..1023]; overlap = short_tmp[1024..2047]
    mov r14, [rsp + 24]
    lea r15, [rbx + AC_IMDCT_OUT]
    lea r8,  [rbx + AC_SHORT_TMP]
    xor ecx, ecx
.es_oa:
    cmp ecx, 1024
    jae .update_shp
    movss xmm0, [r8 + rcx*4]
    addss xmm0, [r14 + rcx*4]
    movss [r15 + rcx*4], xmm0
    movss xmm1, [r8 + 4096 + rcx*4]
    movss [r14 + rcx*4], xmm1
    inc ecx
    jmp .es_oa

.update_shp:
    mov esi, [rsp + 0]
    mov eax, [rsp + 8]
    mov [rbx + AC_PREV_SHP0 + rsi*4], eax

    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; CPE Stereo Tools (M/S Stereo + Intensity Stereo)
; ============================================================================

; Internal: aac_apply_stereo(rdi=ctx)
aac_apply_stereo:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    ; [rsp+0] = is_short, [rsp+4] = max_sfb, [rsp+8] = num_wg

    mov rbx, rdi
    cmp dword [rbx + AC_COMMON_WIN], 0
    je .done

    xor eax, eax
    cmp dword [rbx + AC_WIN_SEQ0], 2
    sete al
    mov [rsp + 0], eax
    mov eax, [rbx + AC_MAX_SFB0]
    mov [rsp + 4], eax
    mov eax, [rbx + AC_NUM_WG0]
    mov [rsp + 8], eax

    xor r12d, r12d              ; g = 0
    xor r15d, r15d              ; win_base = 0
.st_g:
    cmp r12d, [rsp + 8]
    jae .done
    movzx r14d, byte [rbx + AC_WG_LEN0 + r12] ; grp_len

    xor r13d, r13d              ; sfb = 0
.st_sfb:
    cmp r13d, [rsp + 4]
    jae .st_g_next
    mov eax, r12d
    shl eax, 6
    add eax, r13d               ; flat_idx
    movzx ecx, byte [rbx + AC_SFB_CB1 + rax] ; cb1

    ; Get [s0, s1)
    cmp dword [rsp + 0], 0
    jne .st_swb_s
    movzx r8d, word [rbx + AC_SWB_LONG + r13*2]
    movzx r9d, word [rbx + AC_SWB_LONG + r13*2 + 2]
    jmp .st_chk
.st_swb_s:
    movzx r8d, word [rbx + AC_SWB_SHORT + r13*2]
    movzx r9d, word [rbx + AC_SWB_SHORT + r13*2 + 2]

.st_chk:
    ; Intensity stereo if cb1 == 14 or 15
    cmp ecx, 14
    je .do_is
    cmp ecx, 15
    je .do_is

    ; M/S stereo if ms_mask_present != 0 && ms_used[g][sfb] != 0
    cmp dword [rbx + AC_MS_MASK_PRES], 0
    je .st_sfb_next
    cmp byte [rbx + AC_MS_USED + rax], 0
    je .st_sfb_next
    ; Skip if either channel is NOISE_HCB (13)
    cmp ecx, 13
    je .st_sfb_next
    cmp byte [rbx + AC_SFB_CB0 + rax], 13
    je .st_sfb_next

    xor r10d, r10d
.ms_w:
    cmp r10d, r14d
    jae .st_sfb_next
    mov eax, r15d
    add eax, r10d
    shl eax, 7
    lea ecx, [eax + r8d]
    lea edx, [eax + r9d]
.ms_l:
    cmp ecx, edx
    jae .ms_wn
    movss xmm0, [rbx + AC_SPEC0 + rcx*4] ; M
    movss xmm1, [rbx + AC_SPEC1 + rcx*4] ; S
    movss xmm2, xmm0
    addss xmm2, xmm1            ; L = M + S
    subss xmm0, xmm1            ; R = M - S
    movss [rbx + AC_SPEC0 + rcx*4], xmm2
    movss [rbx + AC_SPEC1 + rcx*4], xmm0
    inc ecx
    jmp .ms_l
.ms_wn:
    inc r10d
    jmp .ms_w

.do_is:
    ; scale = is_sign * 2^(-0.25 * is_pos)
    movsx edi, word [rbx + AC_SF1 + rax*2]
    neg edi                     ; -is_pos
    push rcx
    push rax
    push r8
    push r9
    call aac_pow2_qtr_f32       ; xmm0 = 2^(-0.25 * is_pos)
    pop r9
    pop r8
    pop rax
    pop rcx
    ; Determine sign: cb1==15 -> +1, cb1==14 -> -1; invert if ms_mask_present==1 && ms_used
    mov edx, 0
    cmp ecx, 14
    sete dl
    cmp dword [rbx + AC_MS_MASK_PRES], 1
    jne .is_sgn
    cmp byte [rbx + AC_MS_USED + rax], 0
    je .is_sgn
    xor edx, 1
.is_sgn:
    test edx, edx
    jz .is_go
    xorps xmm0, [rel aac_f32_neg_mask]
.is_go:
    xor r10d, r10d
.is_w:
    cmp r10d, r14d
    jae .st_sfb_next
    mov eax, r15d
    add eax, r10d
    shl eax, 7
    lea ecx, [eax + r8d]
    lea edx, [eax + r9d]
.is_l:
    cmp ecx, edx
    jae .is_wn
    movss xmm1, [rbx + AC_SPEC0 + rcx*4]
    mulss xmm1, xmm0
    movss [rbx + AC_SPEC1 + rcx*4], xmm1
    inc ecx
    jmp .is_l
.is_wn:
    inc r10d
    jmp .is_w

.st_sfb_next:
    inc r13d
    jmp .st_sfb
.st_g_next:
    add r15d, r14d
    inc r12d
    jmp .st_g

.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; aac_decode_frame(rdi=ctx_ptr, rsi=frame_ptr, edx=frame_len,
;                  rcx=pcm_out_i16, r8d=max_samples) -> eax (samples_written or -1)
; Decodes one raw AAC-LC frame (raw_data_block) into 16-bit signed PCM.
; Writes 1024 samples for mono or 2048 interleaved L/R samples for stereo.
; ============================================================================
aac_decode_frame:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    ; [rsp+0]  = pcm_out_i16
    ; [rsp+8]  = max_samples
    ; [rsp+16] = frame_ptr
    ; [rsp+24] = frame_len

    test rsi, rsi
    jz .fail
    test rcx, rcx
    jz .fail
    cmp edx, 1
    jl .fail
    test r8d, r8d
    jle .fail

    mov [rsp + 0], rcx
    mov [rsp + 8], r8d
    mov [rsp + 16], rsi
    mov [rsp + 24], edx

    call aac_resolve_ctx
    test rax, rax
    jz .fail
    mov rbx, rax

    ; Strip optional ADTS header if caller passed ADTS frame directly
    mov rsi, [rsp + 16]
    mov edx, [rsp + 24]
    cmp edx, 7
    jb .bs_go
    cmp byte [rsi], 0xFF
    jne .bs_go
    movzx eax, byte [rsi + 1]
    and eax, 0xF6
    cmp eax, 0xF0
    jne .bs_go
    ; Valid ADTS header: init ASC if sample_rate == 0, then skip 7 or 9 bytes
    cmp dword [rbx + AC_SAMPLE_RATE], 0
    jne .skip_adts
    movzx eax, byte [rsi + 2]
    shr eax, 2
    and eax, 15                 ; sfi
    cmp eax, 12
    ja .skip_adts
    push rsi
    push rdx
    mov rdi, rbx
    mov esi, eax
    call aac_setup_swb
    pop rdx
    pop rsi
    movzx eax, byte [rsi + 2]
    and eax, 1
    shl eax, 2
    movzx ecx, byte [rsi + 3]
    shr ecx, 6
    or eax, ecx
    cmp eax, 1
    je .adts_ch
    mov eax, 2
.adts_ch:
    mov [rbx + AC_CHANNELS], eax
.skip_adts:
    mov eax, 7
    test byte [rsi + 1], 1
    jnz .adts_off
    mov eax, 9
.adts_off:
    cmp edx, eax
    jb .fail
    add rsi, rax
    sub edx, eax

.bs_go:
    mov rdi, rbx
    call aac_bs_init

    ; Ensure SWB tables initialized (fallback to 44100 Hz stereo if uninit)
    cmp dword [rbx + AC_NUM_SWB_L], 0
    jne .swb_ok
    mov rdi, rbx
    mov esi, 4                  ; 44100 Hz
    call aac_setup_swb
    mov dword [rbx + AC_CHANNELS], 2
.swb_ok:
    mov dword [rbx + AC_CH_DECODED], 0
    mov dword [rbx + AC_COMMON_WIN], 0
    mov dword [rbx + AC_MS_MASK_PRES], 0

    ; --- Syntactic Element Loop ---
.syn_loop:
    cmp dword [rbx + AC_BS_EOF], 0
    jne .synth
    mov rdi, rbx
    mov esi, 3
    call aac_read_bits          ; id_syn_ele
    cmp dword [rbx + AC_BS_EOF], 0
    jne .synth

    cmp eax, 0                  ; ID_SCE
    je .el_sce
    cmp eax, 1                  ; ID_CPE
    je .el_cpe
    cmp eax, 4                  ; ID_DSE
    je .el_dse
    cmp eax, 6                  ; ID_FIL
    je .el_fil
    cmp eax, 7                  ; ID_END
    je .synth
    ; Unsupported element (CCE/LFE/PCE): finish cleanly
    jmp .synth

.el_sce:
    mov rdi, rbx
    mov esi, 4
    call aac_read_bits          ; element_instance_tag
    ; Decode into ch0 if not yet decoded, else ch1
    xor esi, esi
    test dword [rbx + AC_CH_DECODED], 1
    jz .sce_go
    mov esi, 1
.sce_go:
    push rsi
    mov rdi, rbx
    xor edx, edx                ; common_window = 0
    call aac_decode_ics
    pop rcx
    test eax, eax
    jnz .fail
    bts dword [rbx + AC_CH_DECODED], ecx
    jmp .syn_loop

.el_cpe:
    mov rdi, rbx
    mov esi, 4
    call aac_read_bits          ; element_instance_tag
    mov rdi, rbx
    call aac_read_bit           ; common_window
    mov [rbx + AC_COMMON_WIN], eax
    mov dword [rbx + AC_MS_MASK_PRES], 0
    test eax, eax
    jz .cpe_ics

    ; Parse shared ics_info into ch0 and copy to ch1
    mov rdi, rbx
    xor esi, esi
    call aac_parse_ics_info
    test eax, eax
    jnz .fail
    mov eax, [rbx + AC_WIN_SEQ0]
    mov [rbx + AC_WIN_SEQ1], eax
    mov eax, [rbx + AC_WIN_SHP0]
    mov [rbx + AC_WIN_SHP1], eax
    mov eax, [rbx + AC_MAX_SFB0]
    mov [rbx + AC_MAX_SFB1], eax
    mov eax, [rbx + AC_NUM_WG0]
    mov [rbx + AC_NUM_WG1], eax
    mov rax, [rbx + AC_WG_LEN0]
    mov [rbx + AC_WG_LEN1], rax

    ; ms_mask_present (2 bits)
    mov rdi, rbx
    mov esi, 2
    call aac_read_bits
    mov [rbx + AC_MS_MASK_PRES], eax
    cmp eax, 1
    je .ms_read
    cmp eax, 2
    je .ms_all1
    jmp .cpe_ics

.ms_all1:
    lea rdi, [rbx + AC_MS_USED]
    mov ecx, 512
.ms1_l:
    mov byte [rdi + rcx - 1], 1
    dec ecx
    jnz .ms1_l
    jmp .cpe_ics

.ms_read:
    lea rdi, [rbx + AC_MS_USED]
    mov esi, 512
    call mem_zero
    xor r12d, r12d              ; g = 0
.msr_g:
    cmp r12d, [rbx + AC_NUM_WG0]
    jae .cpe_ics
    xor r13d, r13d              ; sfb = 0
.msr_s:
    cmp r13d, [rbx + AC_MAX_SFB0]
    jae .msr_gn
    mov rdi, rbx
    call aac_read_bit
    mov ecx, r12d
    shl ecx, 6
    add ecx, r13d
    mov [rbx + AC_MS_USED + rcx], al
    inc r13d
    jmp .msr_s
.msr_gn:
    inc r12d
    jmp .msr_g

.cpe_ics:
    mov rdi, rbx
    xor esi, esi
    mov edx, [rbx + AC_COMMON_WIN]
    call aac_decode_ics
    test eax, eax
    jnz .fail
    mov rdi, rbx
    mov esi, 1
    mov edx, [rbx + AC_COMMON_WIN]
    call aac_decode_ics
    test eax, eax
    jnz .fail
    mov rdi, rbx
    call aac_apply_stereo
    or dword [rbx + AC_CH_DECODED], 3
    jmp .syn_loop

.el_fil:
    mov rdi, rbx
    mov esi, 4
    call aac_read_bits          ; count
    cmp eax, 15
    jne .fil_skip
    mov rdi, rbx
    mov esi, 8
    call aac_read_bits
    add eax, 14
.fil_skip:
    shl eax, 3
    add [rbx + AC_BS_BITPOS], eax
    jmp .syn_loop

.el_dse:
    mov rdi, rbx
    mov esi, 4
    call aac_read_bits          ; tag
    mov rdi, rbx
    call aac_read_bit           ; align_flag
    push rax
    mov rdi, rbx
    mov esi, 8
    call aac_read_bits          ; cnt
    cmp eax, 255
    jne .dse_al
    mov rdi, rbx
    mov esi, 8
    call aac_read_bits
    add eax, 255
.dse_al:
    pop rcx
    test ecx, ecx
    jz .dse_sk
    mov edx, [rbx + AC_BS_BITPOS]
    add edx, 7
    and edx, ~7
    mov [rbx + AC_BS_BITPOS], edx
.dse_sk:
    shl eax, 3
    add [rbx + AC_BS_BITPOS], eax
    jmp .syn_loop

    ; --- Synthesize Decoded Channels & Convert to Clamped int16 PCM ---
.synth:
    mov eax, [rbx + AC_CH_DECODED]
    test eax, eax
    jz .fail

    mov r12, [rsp + 0]          ; pcm_out
    mov r13d, [rsp + 8]         ; max_samples

    ; Determine output channel count: 2 if both channels decoded or AC_CHANNELS==2
    mov r14d, 1
    test dword [rbx + AC_CH_DECODED], 2
    jnz .is_stereo
    cmp dword [rbx + AC_CHANNELS], 2
    jne .mono_out

.is_stereo:
    mov r14d, 2
    ; Synthesize ch0 -> write to even indices pcm_out[2*i]
    mov rdi, rbx
    xor esi, esi
    call aac_synth_channel
    movss xmm6, [rel aac_f32_min_i16]
    movss xmm7, [rel aac_f32_max_i16]
    mov r15d, r13d
    shr r15d, 1                 ; max stereo frames
    cmp r15d, 1024
    jbe .st0_ok
    mov r15d, 1024
.st0_ok:
    xor ecx, ecx
.st0_l:
    cmp ecx, r15d
    jae .st1_go
    movss xmm0, [rbx + AC_IMDCT_OUT + rcx*4]
    maxss xmm0, xmm6
    minss xmm0, xmm7
    cvtss2si eax, xmm0
    mov [r12 + rcx*4], ax
    test dword [rbx + AC_CH_DECODED], 2
    jnz .st0_n
    mov [r12 + rcx*4 + 2], ax   ; duplicate mono into R if ch1 absent
.st0_n:
    inc ecx
    jmp .st0_l

.st1_go:
    test dword [rbx + AC_CH_DECODED], 2
    jz .st_ret
    mov rdi, rbx
    mov esi, 1
    call aac_synth_channel
    movss xmm6, [rel aac_f32_min_i16]
    movss xmm7, [rel aac_f32_max_i16]
    xor ecx, ecx
.st1_l:
    cmp ecx, r15d
    jae .st_ret
    movss xmm0, [rbx + AC_IMDCT_OUT + rcx*4]
    maxss xmm0, xmm6
    minss xmm0, xmm7
    cvtss2si eax, xmm0
    mov [r12 + rcx*4 + 2], ax
    inc ecx
    jmp .st1_l
.st_ret:
    mov eax, r15d
    shl eax, 1                  ; total int16 samples written
    jmp .out

.mono_out:
    mov rdi, rbx
    xor esi, esi
    call aac_synth_channel
    movss xmm6, [rel aac_f32_min_i16]
    movss xmm7, [rel aac_f32_max_i16]
    mov r15d, r13d
    cmp r15d, 1024
    jbe .mo_ok
    mov r15d, 1024
.mo_ok:
    xor ecx, ecx
.mo_l:
    cmp ecx, r15d
    jae .mo_ret
    movss xmm0, [rbx + AC_IMDCT_OUT + rcx*4]
    maxss xmm0, xmm6
    minss xmm0, xmm7
    cvtss2si eax, xmm0
    mov [r12 + rcx*2], ax
    inc ecx
    jmp .mo_l
.mo_ret:
    mov eax, r15d
    jmp .out

.fail:
    mov eax, -1
.out:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; aac_decode_adts(rdi=adts_ptr, rsi=adts_len, rdx=pcm_out_ptr_ptr,
;                 rcx=out_samples_ptr, r8=out_rate_ptr, r9=out_ch_ptr)
; -> eax = 0 ok, -1 err
; Decodes an entire ADTS AAC-LC stream into a newly mem_alloc_pages'd s16le buffer.
; ============================================================================
aac_decode_adts:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    ; [rsp+0]  = adts_ptr, [rsp+8] = adts_len
    ; [rsp+16] = pcm_out_ptr_ptr, [rsp+24] = out_samples_ptr
    ; [rsp+32] = out_rate_ptr, [rsp+40] = out_ch_ptr
    ; [rsp+48] = ctx_ptr, [rsp+56] = pcm_buf, [rsp+64] = pcm_cap_samples (d), [rsp+68] = ch (d)

    test rdi, rdi
    jz .fail
    cmp rsi, 7
    jb .fail
    test rdx, rdx
    jz .fail

    mov [rsp + 0], rdi
    mov [rsp + 8], rsi
    mov [rsp + 16], rdx
    mov [rsp + 24], rcx
    mov [rsp + 32], r8
    mov [rsp + 40], r9

    ; Pass 1: count valid ADTS frames and read header config from frame 0
    mov r12, rdi
    lea r13, [rdi + rsi]
    xor r14d, r14d              ; frame_count = 0
    mov dword [rsp + 68], 2     ; default ch
    xor r15d, r15d              ; sfi_first = 4
    mov r15d, 4
.cnt_loop:
    lea rax, [r12 + 7]
    cmp rax, r13
    ja .cnt_done
    cmp byte [r12], 0xFF
    jne .cnt_sync_inc
    movzx eax, byte [r12 + 1]
    and eax, 0xF6
    cmp eax, 0xF0
    jne .cnt_sync_inc
    ; frame_length = ((b3 & 3) << 11) | (b4 << 3) | (b5 >> 5)
    movzx eax, byte [r12 + 3]
    and eax, 3
    shl eax, 11
    movzx ecx, byte [r12 + 4]
    shl ecx, 3
    or eax, ecx
    movzx ecx, byte [r12 + 5]
    shr ecx, 5
    or eax, ecx
    cmp eax, 7
    jb .cnt_done
    lea rcx, [r12 + rax]
    cmp rcx, r13
    ja .cnt_done
    test r14d, r14d
    jnz .cnt_next
    ; Record sfi and channels from first ADTS header
    movzx ecx, byte [r12 + 2]
    shr ecx, 2
    and ecx, 15
    cmp ecx, 12
    ja .cnt_next
    mov r15d, ecx
    movzx ecx, byte [r12 + 2]
    and ecx, 1
    shl ecx, 2
    movzx edx, byte [r12 + 3]
    shr edx, 6
    or ecx, edx
    cmp ecx, 1
    je .cnt_ch
    mov ecx, 2
.cnt_ch:
    mov [rsp + 68], ecx
.cnt_next:
    add r12, rax
    inc r14d
    jmp .cnt_loop
.cnt_sync_inc:
    inc r12
    jmp .cnt_loop

.cnt_done:
    test r14d, r14d
    jz .fail

    ; Allocate AAC ctx & output PCM buffer
    call aac_ctx_new
    test rax, rax
    jz .fail
    mov [rsp + 48], rax
    mov rbx, rax

    ; Configure ctx with 2-byte synthesized ASC: (aot=2<<11) | (sfi<<7) | (ch<<3)
    mov eax, 2 << 11
    mov ecx, r15d
    shl ecx, 7
    or eax, ecx
    mov ecx, [rsp + 68]
    shl ecx, 3
    or eax, ecx
    rol ax, 8                   ; big-endian 2 bytes
    push rax
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 2
    call aac_init_asc
    pop rcx
    test eax, eax
    jnz .fail_ctx

    ; Allocate PCM buffer: frame_count * 1024 * ch * 2 bytes
    mov eax, r14d
    shl eax, 10
    imul eax, [rsp + 68]        ; total_cap_samples
    mov [rsp + 64], eax
    mov rdi, rax
    shl rdi, 1                  ; bytes
    add rdi, 4095
    and rdi, ~4095
    call mem_alloc_pages
    test rax, rax
    jz .fail_ctx
    mov [rsp + 56], rax

    ; Pass 2: decode all ADTS frames sequentially
    mov r12, [rsp + 0]
    mov r13, r12
    add r13, [rsp + 8]
    xor r14d, r14d              ; total_samples_written = 0
.dec_loop:
    lea rax, [r12 + 7]
    cmp rax, r13
    ja .dec_done
    cmp byte [r12], 0xFF
    jne .dec_inc
    movzx eax, byte [r12 + 1]
    and eax, 0xF6
    cmp eax, 0xF0
    jne .dec_inc
    movzx r15d, byte [r12 + 3]
    and r15d, 3
    shl r15d, 11
    movzx ecx, byte [r12 + 4]
    shl ecx, 3
    or r15d, ecx
    movzx ecx, byte [r12 + 5]
    shr ecx, 5
    or r15d, ecx
    cmp r15d, 7
    jb .dec_done
    lea rcx, [r12 + r15]
    cmp rcx, r13
    ja .dec_done

    mov eax, 7
    test byte [r12 + 1], 1
    jnz .hdr_ok
    mov eax, 9
.hdr_ok:
    mov r8d, [rsp + 64]
    sub r8d, r14d
    jle .dec_done
    mov rdi, rbx
    lea rsi, [r12 + rax]
    mov edx, r15d
    sub edx, eax
    mov rcx, [rsp + 56]
    lea rcx, [rcx + r14*2]
    call aac_decode_frame
    test eax, eax
    jle .dec_next
    add r14d, eax
.dec_next:
    add r12, r15
    jmp .dec_loop
.dec_inc:
    inc r12
    jmp .dec_loop

.dec_done:
    mov rax, [rsp + 16]
    mov rcx, [rsp + 56]
    mov [rax], rcx
    mov rax, [rsp + 24]
    test rax, rax
    jz .no_os
    mov [rax], r14d
.no_os:
    mov rax, [rsp + 32]
    test rax, rax
    jz .no_or
    mov ecx, [rbx + AC_SAMPLE_RATE]
    mov [rax], ecx
.no_or:
    mov rax, [rsp + 40]
    test rax, rax
    jz .cleanup
    mov ecx, [rbx + AC_CHANNELS]
    mov [rax], ecx
.cleanup:
    mov rdi, rbx
    call aac_ctx_free
    xor eax, eax
    jmp .out

.fail_ctx:
    mov rdi, [rsp + 48]
    call aac_ctx_free
.fail:
    mov eax, -1
.out:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

%ifidn __OUTPUT_FORMAT__, elf64
section .note.GNU-stack noalloc noexec nowrite progbits
%endif
