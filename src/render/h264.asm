; src/render/h264.asm - Pure x86-64 H.264/AVC Baseline + Main Profile (profile_idc=66/77) Decoder
; Complete ITU-T H.264 Baseline & Main Profile decoder: avcC & Annex-B NAL parser,
; RBSP unescaping, Exp-Golomb (ue/se/te), SPS/PPS/Slice header, multi-frame POC DPB,
; CAVLC & CABAC entropy decoders, 4x4/16x16/chroma8x8 intra prediction, inter P-frame
; and bidirectional B-frame (B_Skip, B_Direct, L0/L1/Bi 16x16/16x8/8x16/8x8/sub-8x8)
; motion compensation with explicit & implicit weighted prediction, integer 4x4 IDCT
; + 4x4/2x2 Hadamard DC, in-loop deblocking filter, and SSE2 YUV420p->BGRA.
; Zero C, zero libc, zero external libraries.

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero, mem_set

; ============================================================================
; Constants & Context Layout (8192 bytes)
; ============================================================================
%define H264_CTX_SIZE           8192
%define H264_MAX_REFS           16
%define H264_MAX_MB_DIM         256
%define H264_MAX_MBS            65536

; Bitstream & container state (0..31)
%define H_BS_BUF                0       ; qword: RBSP ptr
%define H_BS_BITPOS             8       ; dword
%define H_BS_BITLEN             12      ; dword
%define H_BS_DATALEN            16      ; dword (rbsp_trailing_bits pos)
%define H_BS_EOF                20      ; dword
%define H_NAL_LEN_SIZE          24      ; dword (1..4)
%define H_HAS_AVCC              28      ; dword

; SPS state (32..95)
%define H_SPS_VALID             32      ; dword
%define H_PROFILE_IDC           36      ; dword
%define H_LOG2_MAX_FNUM         40      ; dword
%define H_POC_TYPE              44      ; dword
%define H_LOG2_MAX_POC          48      ; dword
%define H_MAX_REF_FRAMES        52      ; dword
%define H_MB_W                  56      ; dword
%define H_MB_H                  60      ; dword
%define H_MB_COUNT              64      ; dword
%define H_FRAME_MBS_ONLY        68      ; dword
%define H_CROP_L                72      ; dword (px)
%define H_CROP_T                76      ; dword (px)
%define H_DISP_W                80      ; dword (px)
%define H_DISP_H                84      ; dword (px)
%define H_Y_STRIDE              88      ; dword (= mb_w * 16)
%define H_UV_STRIDE             92      ; dword (= mb_w * 8)

; PPS state (96..127)
%define H_PPS_VALID             96      ; dword
%define H_DEF_NUM_REF_L0        100     ; dword
%define H_INIT_QP_M26           104     ; dword (signed)
%define H_CHROMA_QP_OFF         108     ; dword (signed)
%define H_DEBLOCK_CTRL          112     ; dword
%define H_CONSTRAINED_INTRA     116     ; dword
%define H_REDUNDANT_PIC         120     ; dword
%define H_BOT_FIELD_POC         124     ; dword

; Slice state (128..191)
%define H_NAL_TYPE              128     ; dword
%define H_NAL_REF_IDC           132     ; dword
%define H_FIRST_MB              136     ; dword
%define H_SLICE_TYPE            140     ; dword (0=P, 2=I)
%define H_FRAME_NUM             144     ; dword
%define H_NUM_REF_L0            148     ; dword (1..16)
%define H_SLICE_QP              152     ; dword
%define H_CUR_QP                156     ; dword
%define H_DEBLOCK_IDC           160     ; dword
%define H_ALPHA_OFF             164     ; dword
%define H_BETA_OFF              168     ; dword
%define H_SLICE_ID              172     ; dword
%define H_CUR_MB_IDX            176     ; dword
%define H_CUR_MB_X              180     ; dword
%define H_CUR_MB_Y              184     ; dword
%define H_FRAME_AGE             188     ; dword

; Dynamic allocations (192..319)
%define H_RBSP_PTR              192     ; qword
%define H_RBSP_CAP              200     ; qword
%define H_MBINFO_PTR            208     ; qword
%define H_MBINFO_ALLOC          216     ; qword
%define H_CUR_Y                 224     ; qword (frame base)
%define H_CUR_U                 232     ; qword
%define H_CUR_V                 240     ; qword
%define H_FRAME_ALLOC           248     ; qword
%define H_ALLOC_MB_W            256     ; dword
%define H_ALLOC_MB_H            260     ; dword
%define H_DPB_COUNT             264     ; dword
%define H_REF_L0_CNT            268     ; dword
%define H_DECODED_SLICE         272     ; dword
%define H_DELTA_PIC_ZERO        276     ; dword
%define H_U_OFF                 280     ; qword
%define H_V_OFF                 288     ; qword
%define H_IDR_FLAG              296     ; dword
%define H_LAST_REF_IDC          300     ; dword
%define H_LAST_FRAME_NUM        304     ; dword
%define H_CUR_MB_PTR            312     ; qword

; DPB slot array: 16 slots * 32 bytes = 512 bytes (320..831)
%define DPB_BASE                0       ; qword
%define DPB_USED                8       ; dword
%define DPB_FRAME_NUM           12      ; dword
%define DPB_AGE                 16      ; dword
%define DPB_PIC_NUM             20      ; dword
%define DPB_POC                 24      ; dword (signed POC)
%define DPB_SLOT_SIZE           32
%define H_DPB_SLOTS             320

; RefPicList0: 16 dwords (832..895)
%define H_REF_L0                832

; Scratch arrays inside ctx (896..3359)
%define H_DC_BLK                896     ; 16 dwords (64 B)
%define H_COEFF_BLK             960     ; 16 dwords (64 B)
%define H_LEVEL_TMP             1024    ; 16 dwords (64 B)
%define H_RUN_TMP               1088    ; 16 dwords (64 B)
%define H_SUB_TYPES             1152    ; 4 dwords (16 B)
%define H_SUB_REFS              1168    ; 4 dwords (16 B)
%define H_MB_DECMASK            1184    ; dword (16-bit mask of decoded L0 4x4 blks)
%define H_MB_AVAIL              1188    ; dword (bit0=L, bit1=T, bit2=TR, bit3=TL)
%define H_CB_DC                 1192    ; 4 dwords (16 B)
%define H_CR_DC                 1208    ; 4 dwords (16 B)
%define H_MC_PATCH              1224    ; 576 bytes (24*24 bytes, 1224..1799)
%define H_MC_HORIZ              1800    ; 1536 bytes (24*16 dwords, 1800..3335)
%define H_DEBLOCK_BS            3336    ; 16 bytes (4x4 edge bS)

; Main Profile (CABAC + B-Slice + Weighted Pred + POC) Extensions (3360..8191)
%define H_ENTROPY_MODE          3360    ; dword (0=CAVLC, 1=CABAC)
%define H_DEF_NUM_REF_L1        3364    ; dword (default num_ref_l1 - 1)
%define H_WEIGHTED_PRED         3368    ; dword (PPS weighted_pred_flag)
%define H_WEIGHTED_BIPRED       3372    ; dword (PPS weighted_bipred_idc 0..2)
%define H_DIRECT_8X8_INF        3376    ; dword (SPS direct_8x8_inference_flag)
%define H_CABAC_INIT_IDC        3380    ; dword (0..2)
%define H_NUM_REF_L1            3384    ; dword (1..16)
%define H_REF_L1_CNT            3388    ; dword
%define H_DIRECT_SPATIAL        3392    ; dword (B-slice direct_spatial_mv_pred_flag)
%define H_CUR_POC               3396    ; dword (signed)
%define H_PREV_POC_MSB          3400    ; dword (signed)
%define H_PREV_POC_LSB          3404    ; dword
%define H_LAST_POC              3408    ; dword (signed)
%define H_CUR_MV_LIST           3412    ; dword (0=L0, 1=L1)
%define H_MB_DECMASK1           3416    ; dword (16-bit mask of decoded L1 4x4 blks)
%define H_LAST_QP_DELTA         3420    ; dword (1 if previous MB had nonzero mb_qp_delta)
%define H_LUMA_W_DENOM          3424    ; dword
%define H_CHROMA_W_DENOM        3428    ; dword
%define H_W_USE                 3432    ; dword (1 if explicit P-slice weights active)
%define H_MMCO_DEL_CNT          3436    ; dword
%define H_CABAC_RANGE           3440    ; dword (codIRange)
%define H_CABAC_OFFSET          3444    ; dword (codIOffset)
%define H_COL_ZERO_PTR          3448    ; qword (16 * mb_count * 2 bytes)
%define H_COL_ZERO_ALLOC        3456    ; qword
%define H_REF_L1                3464    ; 16 dwords (64 B, 3464..3527)
%define H_MMCO_DEL_PIC          3528    ; 16 dwords (64 B, 3528..3591)
%define H_WL0_Y                 3592    ; 16 words (32 B)
%define H_OL0_Y                 3624    ; 16 words (32 B)
%define H_WL0_U                 3656    ; 16 words (32 B)
%define H_OL0_U                 3688    ; 16 words (32 B)
%define H_WL0_V                 3720    ; 16 words (32 B)
%define H_OL0_V                 3752    ; 16 words (32 B)
%define H_SUB_REFS1             3784    ; 4 dwords (16 B)
%define H_CABAC_CTX             3800    ; 280 bytes (3800..4079)
%define H_B_MC_Y                4096    ; 256 bytes (16x16 L1 scratch, 4096..4351)
%define H_B_MC_U                4352    ; 64 bytes (8x8 Cb L1 scratch, 4352..4415)
%define H_B_MC_V                4416    ; 64 bytes (8x8 Cr L1 scratch, 4416..4479)
%define H_CABAC_SIG             4480    ; 16 bytes (significant coeff indices)

; Per-MB Info Struct (512 bytes exact, shift by 9)
%define MBI_TYPE                0       ; byte
%define MBI_QP                  1       ; byte
%define MBI_SLICE_ID            2       ; word
%define MBI_CBP_L               4       ; byte
%define MBI_CBP_C               5       ; byte
%define MBI_IS_INTRA            6       ; byte
%define MBI_NZ_Y                8       ; 16 bytes (raster by*4+bx)
%define MBI_NZ_UV               24      ; 8 bytes (0..3 Cb, 4..7 Cr)
%define MBI_I4_MODE             32      ; 16 bytes (raster by*4+bx)
%define MBI_MV                  48      ; 16 dwords (lo16=mvx, hi16=mvy)
%define MBI_REF                 112     ; 16 sbytes (-1 if intra/unused)
; Main Profile extensions (128..511)
%define MBI_MV1                 128     ; 16 dwords (L1 MVs)
%define MBI_REF1                192     ; 16 sbytes (L1 refs, -1 if unused)
%define MBI_MVD0                208     ; 16 words (lo8=|mvdx|, hi8=|mvdy| clamped to 64)
%define MBI_MVD1                240     ; 16 words (L1 abs mvd)
%define MBI_CBF_Y               272     ; dword (bits 0..15=4x4 raster, bit 16=luma DC)
%define MBI_CBF_UV              276     ; dword (bits 0..3=Cb AC, 4..7=Cr AC, 8=Cb DC, 9=Cr DC)
%define MBI_CHROMA_MODE         280     ; byte
%define MBI_IS_SKIP             281     ; byte
%define MBI_IS_DIRECT           282     ; byte (1 if B_Direct_16x16 or B_Skip)
%define MBI_DIRECT_8X8          283     ; byte (4-bit mask of B_Direct_8x8 sub-MBs)
%define MBI_SIZE                512
%define MBI_SHIFT               9

section .bss
align 8
g_h264_ctx:     resq 1

section .rodata
align 16
; SSE2 YUV420 -> BGRA BT.601 studio swing constants
h264_yuv_c16:   times 8 dw 16
h264_yuv_c32:   times 8 dw 32
h264_yuv_c128:  times 8 dw 128
h264_yuv_c75:   times 8 dw 75
h264_yuv_c102:  times 8 dw 102
h264_yuv_cm25:  times 8 dw -25
h264_yuv_cm52:  times 8 dw -52
h264_yuv_c129:  times 8 dw 129
h264_alpha_ff:  times 4 dd 0xFF000000

; 4x4 zigzag scan order
h264_zigzag4:
    db 0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15

; Double-Z 4x4 block coordinates inside MB: bx[16], by[16], raster[16]
h264_blk_bx:
    db 0, 1, 0, 1, 2, 3, 2, 3, 0, 1, 0, 1, 2, 3, 2, 3
h264_blk_by:
    db 0, 0, 1, 1, 0, 0, 1, 1, 2, 2, 3, 3, 2, 2, 3, 3
h264_blk_ras:
    db 0, 1, 4, 5, 2, 3, 6, 7, 8, 9, 12, 13, 10, 11, 14, 15

; Position type for 4x4 dequantization LevelScale (0=even/even, 1=odd/odd, 2=mixed)
h264_deq_pos_type:
    db 0, 2, 0, 2, 2, 1, 2, 1, 0, 2, 0, 2, 2, 1, 2, 1

; LevelScale v[qp%6][pos_type] (Table 8-13, divided by 16)
h264_level_scale:
    db 10, 16, 13
    db 11, 18, 14
    db 13, 20, 16
    db 14, 23, 18
    db 16, 25, 20
    db 18, 29, 23

; Chroma QP mapping QPc[qPi] for qPi = 0..51 (Table 8-15)
h264_chroma_qp:
    db 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19
    db 20,21,22,23,24,25,26,27,28,29,29,30,31,32,32,33,34,34,35,35
    db 36,36,37,37,37,38,38,38,39,39,39,39

; Coded Block Pattern mapping (Table 9-4): low nibble=cbp_luma, high nibble=cbp_chroma
h264_cbp_intra:
    db 47, 31, 15,  0, 23, 27, 29, 30,  7, 11, 13, 14, 39, 43, 45, 46
    db 16,  3,  5, 10, 12, 19, 21, 26, 28, 35, 37, 42, 44,  1,  2,  4
    db  8, 17, 18, 20, 24,  6,  9, 22, 25, 32, 33, 34, 36, 40, 38, 41

h264_cbp_inter:
    db  0, 16,  1,  2,  4,  8, 32,  3,  5, 10, 12, 15, 47,  7, 11, 13
    db 14,  6,  9, 31, 35, 37, 42, 44, 33, 34, 36, 40, 39, 43, 45, 46
    db 17, 18, 20, 24, 19, 21, 26, 28, 23, 27, 29, 30, 22, 25, 38, 41

; Deblocking tables (Table 8-16 & 8-17): alpha[52], beta[52], tc0[52][3]
h264_alpha_tbl:
    db   0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0
    db   4,  4,  5,  6,  7,  8,  9, 10, 12, 13, 15, 17, 20, 22, 25, 28
    db  32, 36, 40, 45, 50, 56, 63, 71, 80, 90,101,113,127,144,162,182
    db 203,226,255,255

h264_beta_tbl:
    db  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    db  2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 6, 6, 7, 7, 8, 8
    db  9, 9,10,10,11,11,12,12,13,13,14,14,15,15,16,16
    db 17,17,18,18

h264_tc0_tbl:
    db  0,0,0,  0,0,0,  0,0,0,  0,0,0,  0,0,0,  0,0,0,  0,0,0,  0,0,0
    db  0,0,0,  0,0,0,  0,0,0,  0,0,0,  0,0,0,  0,0,0,  0,0,0,  0,0,0
    db  0,0,0,  0,0,1,  0,0,1,  0,0,1,  0,0,1,  0,1,1,  0,1,1,  1,1,1
    db  1,1,1,  1,1,1,  1,1,1,  1,1,2,  1,1,2,  1,1,2,  1,1,2,  1,2,3
    db  1,2,3,  2,2,3,  2,2,4,  2,3,4,  2,3,4,  3,3,5,  3,4,6,  3,4,6
    db  4,5,7,  4,5,8,  4,6,9,  5,7,10, 6,8,11, 6,8,13, 7,10,14, 8,11,16
    db  9,12,18, 10,13,20, 11,15,23, 13,17,25

; ============================================================================
; CAVLC VLC Tables (ITU-T H.264 Tables 9-5, 9-7, 9-8, 9-9, 9-10)
; Entry format (4 bytes): dw code, db len, db packed_val
; For coeff_token: packed_val = (tc << 2) | t1
; ============================================================================
%macro CT_ENT 4
    dw %1
    db %2, ((%3 << 2) | %4)
%endmacro
%macro VLC_ENT 3
    dw %1
    db %2, %3
%endmacro

align 4
; Table 9-5: coeff_token (0 <= nC < 2), 62 entries
cavlc_ct0:
    CT_ENT  1, 1, 0,0
    CT_ENT  1, 2, 1,1
    CT_ENT  1, 3, 2,2
    CT_ENT  3, 5, 3,3
    CT_ENT  5, 6, 1,0
    CT_ENT  4, 6, 2,1
    CT_ENT  3, 6, 4,3
    CT_ENT  5, 7, 3,2
    CT_ENT  4, 7, 5,3
    CT_ENT  7, 8, 2,0
    CT_ENT  6, 8, 3,1
    CT_ENT  5, 8, 4,2
    CT_ENT  4, 8, 6,3
    CT_ENT  7, 9, 3,0
    CT_ENT  6, 9, 4,1
    CT_ENT  5, 9, 5,2
    CT_ENT  4, 9, 7,3
    CT_ENT  7,10, 4,0
    CT_ENT  6,10, 5,1
    CT_ENT  5,10, 6,2
    CT_ENT  4,10, 8,3
    CT_ENT  7,11, 5,0
    CT_ENT  6,11, 6,1
    CT_ENT  5,11, 7,2
    CT_ENT  4,11, 9,3
    CT_ENT 15,13, 6,0
    CT_ENT 11,13, 7,0
    CT_ENT 14,13, 7,1
    CT_ENT  8,13, 8,0
    CT_ENT 10,13, 8,1
    CT_ENT 13,13, 8,2
    CT_ENT  9,13, 9,2
    CT_ENT 12,13,10,3
    CT_ENT 15,14, 9,0
    CT_ENT 14,14, 9,1
    CT_ENT 11,14,10,0
    CT_ENT 10,14,10,1
    CT_ENT 13,14,10,2
    CT_ENT  9,14,11,2
    CT_ENT 12,14,11,3
    CT_ENT  8,14,12,3
    CT_ENT 15,15,11,0
    CT_ENT 14,15,11,1
    CT_ENT 11,15,12,0
    CT_ENT 10,15,12,1
    CT_ENT 13,15,12,2
    CT_ENT  1,15,13,1
    CT_ENT  9,15,13,2
    CT_ENT 12,15,13,3
    CT_ENT  8,15,14,3
    CT_ENT 15,16,13,0
    CT_ENT 11,16,14,0
    CT_ENT 14,16,14,1
    CT_ENT 13,16,14,2
    CT_ENT  7,16,15,0
    CT_ENT 10,16,15,1
    CT_ENT  9,16,15,2
    CT_ENT 12,16,15,3
    CT_ENT  4,16,16,0
    CT_ENT  6,16,16,1
    CT_ENT  5,16,16,2
    CT_ENT  8,16,16,3

; Table 9-5: coeff_token (2 <= nC < 4), 62 entries
cavlc_ct1:
    CT_ENT  3, 2, 0,0
    CT_ENT  2, 2, 1,1
    CT_ENT  3, 3, 2,2
    CT_ENT  5, 4, 3,3
    CT_ENT  4, 4, 4,3
    CT_ENT  7, 5, 2,1
    CT_ENT  6, 5, 5,3
    CT_ENT 11, 6, 1,0
    CT_ENT  7, 6, 2,0
    CT_ENT 10, 6, 3,1
    CT_ENT  9, 6, 3,2
    CT_ENT  6, 6, 4,1
    CT_ENT  5, 6, 4,2
    CT_ENT  8, 6, 6,3
    CT_ENT  4, 6, 7,3
    CT_ENT  7, 7, 3,0
    CT_ENT  6, 7, 5,1
    CT_ENT  5, 7, 5,2
    CT_ENT  4, 7, 8,3
    CT_ENT  7, 8, 4,0
    CT_ENT  4, 8, 5,0
    CT_ENT  6, 8, 6,1
    CT_ENT  5, 8, 6,2
    CT_ENT  7, 9, 6,0
    CT_ENT  6, 9, 7,1
    CT_ENT  5, 9, 7,2
    CT_ENT  4, 9, 9,3
    CT_ENT 15,11, 7,0
    CT_ENT 11,11, 8,0
    CT_ENT 14,11, 8,1
    CT_ENT 13,11, 8,2
    CT_ENT 10,11, 9,1
    CT_ENT  9,11, 9,2
    CT_ENT 12,11,10,3
    CT_ENT  8,11,11,3
    CT_ENT 15,12, 9,0
    CT_ENT 11,12,10,0
    CT_ENT 14,12,10,1
    CT_ENT 13,12,10,2
    CT_ENT  8,12,11,0
    CT_ENT 10,12,11,1
    CT_ENT  9,12,11,2
    CT_ENT 12,12,12,3
    CT_ENT 15,13,12,0
    CT_ENT 14,13,12,1
    CT_ENT 13,13,12,2
    CT_ENT 11,13,13,0
    CT_ENT 10,13,13,1
    CT_ENT  9,13,13,2
    CT_ENT 12,13,13,3
    CT_ENT  7,13,14,0
    CT_ENT  6,13,14,2
    CT_ENT  8,13,14,3
    CT_ENT  1,13,15,3
    CT_ENT 11,14,14,1
    CT_ENT  9,14,15,0
    CT_ENT  8,14,15,1
    CT_ENT 10,14,15,2
    CT_ENT  7,14,16,0
    CT_ENT  6,14,16,1
    CT_ENT  5,14,16,2
    CT_ENT  4,14,16,3

; Table 9-5: coeff_token (4 <= nC < 8), 62 entries
cavlc_ct2:
    CT_ENT 15, 4, 0,0
    CT_ENT 14, 4, 1,1
    CT_ENT 13, 4, 2,2
    CT_ENT 12, 4, 3,3
    CT_ENT 11, 4, 4,3
    CT_ENT 10, 4, 5,3
    CT_ENT  9, 4, 6,3
    CT_ENT  8, 4, 7,3
    CT_ENT 15, 5, 2,1
    CT_ENT 12, 5, 3,1
    CT_ENT 14, 5, 3,2
    CT_ENT 10, 5, 4,1
    CT_ENT 11, 5, 4,2
    CT_ENT  8, 5, 5,1
    CT_ENT  9, 5, 5,2
    CT_ENT 13, 5, 8,3
    CT_ENT 15, 6, 1,0
    CT_ENT 11, 6, 2,0
    CT_ENT  8, 6, 3,0
    CT_ENT 14, 6, 6,1
    CT_ENT 13, 6, 6,2
    CT_ENT 10, 6, 7,1
    CT_ENT  9, 6, 7,2
    CT_ENT 12, 6, 9,3
    CT_ENT 15, 7, 4,0
    CT_ENT 11, 7, 5,0
    CT_ENT  9, 7, 6,0
    CT_ENT  8, 7, 7,0
    CT_ENT 14, 7, 8,1
    CT_ENT 13, 7, 8,2
    CT_ENT 10, 7, 9,2
    CT_ENT 12, 7,10,3
    CT_ENT 15, 8, 8,0
    CT_ENT 11, 8, 9,0
    CT_ENT 14, 8, 9,1
    CT_ENT 10, 8,10,1
    CT_ENT 13, 8,10,2
    CT_ENT  9, 8,11,2
    CT_ENT 12, 8,11,3
    CT_ENT  8, 8,12,3
    CT_ENT 15, 9,10,0
    CT_ENT 11, 9,11,0
    CT_ENT 14, 9,11,1
    CT_ENT  8, 9,12,0
    CT_ENT 10, 9,12,1
    CT_ENT 13, 9,12,2
    CT_ENT  7, 9,13,1
    CT_ENT  9, 9,13,2
    CT_ENT 12, 9,13,3
    CT_ENT 13,10,13,0
    CT_ENT  9,10,14,0
    CT_ENT 12,10,14,1
    CT_ENT 11,10,14,2
    CT_ENT 10,10,14,3
    CT_ENT  5,10,15,0
    CT_ENT  8,10,15,1
    CT_ENT  7,10,15,2
    CT_ENT  6,10,15,3
    CT_ENT  1,10,16,0
    CT_ENT  4,10,16,1
    CT_ENT  3,10,16,2
    CT_ENT  2,10,16,3

; Table 9-5: coeff_token ChromaDC (nC == -1), 14 entries
cavlc_ct_dc:
    CT_ENT  1, 1, 1,1
    CT_ENT  1, 2, 0,0
    CT_ENT  1, 3, 2,2
    CT_ENT  7, 6, 1,0
    CT_ENT  4, 6, 2,0
    CT_ENT  6, 6, 2,1
    CT_ENT  3, 6, 3,0
    CT_ENT  5, 6, 3,3
    CT_ENT  2, 6, 4,0
    CT_ENT  3, 7, 3,1
    CT_ENT  2, 7, 3,2
    CT_ENT  0, 7, 4,3
    CT_ENT  3, 8, 4,1
    CT_ENT  2, 8, 4,2

; Table 9-7 & 9-8: total_zeros 4x4 (tzVlcIndex = 1..15)
; Index offsets (in entries) and entry counts for tz4[1..15]:
cavlc_tz4_off:
    dw 0, 16, 31, 45, 58, 70, 81, 91, 100, 108, 115, 121, 126, 130, 133
cavlc_tz4_cnt:
    db 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2

align 4
cavlc_tz4_data:
    ; tc=1 (16)
    VLC_ENT 1,1,0
    VLC_ENT 3,3,1
    VLC_ENT 2,3,2
    VLC_ENT 3,4,3
    VLC_ENT 2,4,4
    VLC_ENT 3,5,5
    VLC_ENT 2,5,6
    VLC_ENT 3,6,7
    VLC_ENT 2,6,8
    VLC_ENT 3,7,9
    VLC_ENT 2,7,10
    VLC_ENT 3,8,11
    VLC_ENT 2,8,12
    VLC_ENT 3,9,13
    VLC_ENT 2,9,14
    VLC_ENT 1,9,15
    ; tc=2 (15)
    VLC_ENT 7,3,0
    VLC_ENT 6,3,1
    VLC_ENT 5,3,2
    VLC_ENT 4,3,3
    VLC_ENT 3,3,4
    VLC_ENT 5,4,5
    VLC_ENT 4,4,6
    VLC_ENT 3,4,7
    VLC_ENT 2,4,8
    VLC_ENT 3,5,9
    VLC_ENT 2,5,10
    VLC_ENT 3,6,11
    VLC_ENT 2,6,12
    VLC_ENT 1,6,13
    VLC_ENT 0,6,14
    ; tc=3 (14)
    VLC_ENT 5,4,0
    VLC_ENT 7,3,1
    VLC_ENT 6,3,2
    VLC_ENT 5,3,3
    VLC_ENT 4,4,4
    VLC_ENT 3,4,5
    VLC_ENT 4,3,6
    VLC_ENT 3,3,7
    VLC_ENT 2,4,8
    VLC_ENT 3,5,9
    VLC_ENT 2,5,10
    VLC_ENT 1,6,11
    VLC_ENT 1,5,12
    VLC_ENT 0,6,13
    ; tc=4 (13)
    VLC_ENT 3,5,0
    VLC_ENT 7,3,1
    VLC_ENT 5,4,2
    VLC_ENT 4,4,3
    VLC_ENT 6,3,4
    VLC_ENT 5,3,5
    VLC_ENT 4,3,6
    VLC_ENT 3,4,7
    VLC_ENT 3,3,8
    VLC_ENT 2,4,9
    VLC_ENT 2,5,10
    VLC_ENT 1,5,11
    VLC_ENT 0,5,12
    ; tc=5 (12)
    VLC_ENT 5,4,0
    VLC_ENT 4,4,1
    VLC_ENT 3,4,2
    VLC_ENT 7,3,3
    VLC_ENT 6,3,4
    VLC_ENT 5,3,5
    VLC_ENT 4,3,6
    VLC_ENT 3,3,7
    VLC_ENT 2,4,8
    VLC_ENT 1,5,9
    VLC_ENT 1,4,10
    VLC_ENT 0,5,11
    ; tc=6 (11)
    VLC_ENT 1,6,0
    VLC_ENT 1,5,1
    VLC_ENT 7,3,2
    VLC_ENT 6,3,3
    VLC_ENT 5,3,4
    VLC_ENT 4,3,5
    VLC_ENT 3,3,6
    VLC_ENT 2,3,7
    VLC_ENT 1,4,8
    VLC_ENT 1,3,9
    VLC_ENT 0,6,10
    ; tc=7 (10)
    VLC_ENT 1,6,0
    VLC_ENT 1,5,1
    VLC_ENT 5,3,2
    VLC_ENT 4,3,3
    VLC_ENT 3,3,4
    VLC_ENT 3,2,5
    VLC_ENT 2,3,6
    VLC_ENT 1,4,7
    VLC_ENT 1,3,8
    VLC_ENT 0,6,9
    ; tc=8 (9)
    VLC_ENT 1,6,0
    VLC_ENT 1,4,1
    VLC_ENT 1,5,2
    VLC_ENT 3,3,3
    VLC_ENT 3,2,4
    VLC_ENT 2,2,5
    VLC_ENT 2,3,6
    VLC_ENT 1,3,7
    VLC_ENT 0,6,8
    ; tc=9 (8)
    VLC_ENT 1,6,0
    VLC_ENT 0,6,1
    VLC_ENT 1,4,2
    VLC_ENT 3,2,3
    VLC_ENT 2,2,4
    VLC_ENT 1,3,5
    VLC_ENT 1,2,6
    VLC_ENT 1,5,7
    ; tc=10 (7)
    VLC_ENT 1,5,0
    VLC_ENT 0,5,1
    VLC_ENT 1,3,2
    VLC_ENT 3,2,3
    VLC_ENT 2,2,4
    VLC_ENT 1,2,5
    VLC_ENT 1,4,6
    ; tc=11 (6)
    VLC_ENT 0,4,0
    VLC_ENT 1,4,1
    VLC_ENT 1,3,2
    VLC_ENT 2,3,3
    VLC_ENT 1,1,4
    VLC_ENT 3,3,5
    ; tc=12 (5)
    VLC_ENT 0,4,0
    VLC_ENT 1,4,1
    VLC_ENT 1,2,2
    VLC_ENT 1,1,3
    VLC_ENT 1,3,4
    ; tc=13 (4)
    VLC_ENT 0,3,0
    VLC_ENT 1,3,1
    VLC_ENT 1,1,2
    VLC_ENT 1,2,3
    ; tc=14 (3)
    VLC_ENT 0,2,0
    VLC_ENT 1,2,1
    VLC_ENT 1,1,2
    ; tc=15 (2)
    VLC_ENT 0,1,0
    VLC_ENT 1,1,1

; Table 9-9: total_zeros ChromaDC (tc = 1..3)
cavlc_tzdc_off: db 0, 4, 7
cavlc_tzdc_cnt: db 4, 3, 2
align 4
cavlc_tzdc_data:
    VLC_ENT 1,1,0
    VLC_ENT 1,2,1
    VLC_ENT 1,3,2
    VLC_ENT 0,3,3
    VLC_ENT 1,1,0
    VLC_ENT 1,2,1
    VLC_ENT 0,2,2
    VLC_ENT 1,1,0
    VLC_ENT 0,1,1

; Table 9-10: run_before (zerosLeft = 1..6, >=7)
cavlc_rb_off: db 0, 2, 5, 9, 14, 20, 27
cavlc_rb_cnt: db 2, 3, 4, 5, 6, 7, 15
align 4
cavlc_rb_data:
    ; zl=1 (2)
    VLC_ENT 1,1,0
    VLC_ENT 0,1,1
    ; zl=2 (3)
    VLC_ENT 1,1,0
    VLC_ENT 1,2,1
    VLC_ENT 0,2,2
    ; zl=3 (4)
    VLC_ENT 3,2,0
    VLC_ENT 2,2,1
    VLC_ENT 1,2,2
    VLC_ENT 0,2,3
    ; zl=4 (5)
    VLC_ENT 3,2,0
    VLC_ENT 2,2,1
    VLC_ENT 1,2,2
    VLC_ENT 1,3,3
    VLC_ENT 0,3,4
    ; zl=5 (6)
    VLC_ENT 3,2,0
    VLC_ENT 2,2,1
    VLC_ENT 3,3,2
    VLC_ENT 2,3,3
    VLC_ENT 1,3,4
    VLC_ENT 0,3,5
    ; zl=6 (7)
    VLC_ENT 3,2,0
    VLC_ENT 0,3,1
    VLC_ENT 1,3,2
    VLC_ENT 3,3,3
    VLC_ENT 2,3,4
    VLC_ENT 5,3,5
    VLC_ENT 4,3,6
    ; zl>=7 (15)
    VLC_ENT 7,3,0
    VLC_ENT 6,3,1
    VLC_ENT 5,3,2
    VLC_ENT 4,3,3
    VLC_ENT 3,3,4
    VLC_ENT 2,3,5
    VLC_ENT 1,3,6
    VLC_ENT 1,4,7
    VLC_ENT 1,5,8
    VLC_ENT 1,6,9
    VLC_ENT 1,7,10
    VLC_ENT 1,8,11
    VLC_ENT 1,9,12
    VLC_ENT 1,10,13
    VLC_ENT 1,11,14

; ============================================================================
; Main Profile CABAC & B-Slice Tables (2.6 KB total)
; ============================================================================
; B-MB inter type descriptor (types 0..22): byte 0 = shape (0=Direct,1=16x16,2=16x8,3=8x16,4=8x8),
; byte 1 = (dir1 << 2) | dir0  (1=L0, 2=L1, 3=Bi)
h264_b_mb_desc:
    db 0, 0x00                  ; 0:  B_Direct_16x16
    db 1, 0x01                  ; 1:  B_L0_16x16
    db 1, 0x02                  ; 2:  B_L1_16x16
    db 1, 0x03                  ; 3:  B_Bi_16x16
    db 2, 0x05                  ; 4:  B_L0_L0_16x8
    db 3, 0x05                  ; 5:  B_L0_L0_8x16
    db 2, 0x0A                  ; 6:  B_L1_L1_16x8
    db 3, 0x0A                  ; 7:  B_L1_L1_8x16
    db 2, 0x09                  ; 8:  B_L0_L1_16x8
    db 3, 0x09                  ; 9:  B_L0_L1_8x16
    db 2, 0x06                  ; 10: B_L1_L0_16x8
    db 3, 0x06                  ; 11: B_L1_L0_8x16
    db 2, 0x0D                  ; 12: B_L0_Bi_16x8
    db 3, 0x0D                  ; 13: B_L0_Bi_8x16
    db 2, 0x0E                  ; 14: B_L1_Bi_16x8
    db 3, 0x0E                  ; 15: B_L1_Bi_8x16
    db 2, 0x07                  ; 16: B_Bi_L0_16x8
    db 3, 0x07                  ; 17: B_Bi_L0_8x16
    db 2, 0x0B                  ; 18: B_Bi_L1_16x8
    db 3, 0x0B                  ; 19: B_Bi_L1_8x16
    db 2, 0x0F                  ; 20: B_Bi_Bi_16x8
    db 3, 0x0F                  ; 21: B_Bi_Bi_8x16
    db 4, 0x00                  ; 22: B_8x8

; B-sub-MB type descriptor (types 0..12): (shape << 2) | dir
; shape: 0=Direct8x8, 1=8x8, 2=8x4, 3=4x8, 4=4x4; dir: 1=L0, 2=L1, 3=Bi
h264_b_sub_desc:
    db 0x00                     ; 0:  B_Direct_8x8
    db 0x05                     ; 1:  B_L0_8x8
    db 0x06                     ; 2:  B_L1_8x8
    db 0x07                     ; 3:  B_Bi_8x8
    db 0x09                     ; 4:  B_L0_8x4
    db 0x0D                     ; 5:  B_L0_4x8
    db 0x0A                     ; 6:  B_L1_8x4
    db 0x0E                     ; 7:  B_L1_4x8
    db 0x0B                     ; 8:  B_Bi_8x4
    db 0x0F                     ; 9:  B_Bi_4x8
    db 0x11                     ; 10: B_L0_4x4
    db 0x12                     ; 11: B_L1_4x4
    db 0x13                     ; 12: B_Bi_4x4

; CABAC residual category descriptor (5 categories x 8 bytes):
;   +0: max_num(b), +1: start_idx(b), +2: cbf_off(b), +3: max_gt1_ctx(b)
;   +4: sig_off(w), +6: last_off(w) -- abs_off stored separately below
cabac_cat_desc:
    db 16, 0,  85, 4
    dw 105, 166
    db 15, 1,  89, 4
    dw 120, 181
    db 16, 0,  93, 4
    dw 134, 195
    db  4, 0,  97, 3
    dw 149, 210
    db 15, 1, 101, 4
    dw 152, 213
cabac_cat_abs_off:
    dw 227, 237, 247, 257, 266

; ITU-T H.264 Table 9-40 rangeTabLPS[64][4] (256 B)
cabac_lps_range:
    db 128, 176, 208, 240, 128, 167, 197, 227, 128, 158, 187, 216, 123, 150, 178, 205
    db 116, 142, 169, 195, 111, 135, 160, 185, 105, 128, 152, 175, 100, 122, 144, 166
    db 95, 116, 137, 158, 90, 110, 130, 150, 85, 104, 123, 142, 81, 99, 117, 135
    db 77, 94, 111, 128, 73, 89, 105, 122, 69, 85, 100, 116, 66, 80, 95, 110
    db 62, 76, 90, 104, 59, 72, 86, 99, 56, 69, 81, 94, 53, 65, 77, 89
    db 51, 62, 73, 85, 48, 59, 69, 80, 46, 56, 66, 76, 43, 53, 63, 72
    db 41, 50, 59, 69, 39, 48, 56, 65, 37, 45, 54, 62, 35, 43, 51, 59
    db 33, 41, 48, 56, 32, 39, 46, 53, 30, 37, 43, 50, 29, 35, 41, 48
    db 27, 33, 39, 45, 26, 31, 37, 43, 24, 30, 35, 41, 23, 28, 33, 39
    db 22, 27, 32, 37, 21, 26, 30, 35, 20, 24, 29, 33, 19, 23, 27, 31
    db 18, 22, 26, 30, 17, 21, 25, 28, 16, 20, 23, 27, 15, 19, 22, 25
    db 14, 18, 21, 24, 14, 17, 20, 23, 13, 16, 19, 22, 12, 15, 18, 21
    db 12, 14, 17, 20, 11, 14, 16, 19, 11, 13, 15, 18, 10, 12, 15, 17
    db 10, 12, 14, 16, 9, 11, 13, 15, 9, 11, 12, 14, 8, 10, 12, 14
    db 8, 9, 11, 13, 7, 9, 11, 12, 7, 9, 10, 12, 7, 8, 10, 11
    db 6, 8, 9, 11, 6, 7, 9, 10, 6, 7, 8, 9, 2, 2, 2, 2
; ITU-T H.264 Table 9-41 transIdxLPS[64] (64 B)
cabac_trans_lps:
    db 0, 0, 1, 2, 2, 4, 4, 5, 6, 7, 8, 9, 9, 11, 11, 12
    db 13, 13, 15, 15, 16, 16, 18, 18, 19, 19, 21, 21, 22, 22, 23, 24
    db 24, 25, 26, 26, 27, 27, 28, 29, 29, 30, 30, 30, 31, 32, 32, 33
    db 33, 33, 34, 34, 35, 35, 35, 36, 36, 36, 37, 37, 37, 38, 38, 63
; ITU-T H.264 Main Profile CABAC context init tables [0..275] (2208 B)
cabac_init_I:
    db 20, -15, 2, 54, 3, 74, 20, -15, 2, 54, 3, 74, -28, 127, -23, 104
    db -6, 53, -1, 54, 7, 51
cabac_init_I_hi: ; indices 60..275 (216 pairs = 432 B; indices 11..59 unused in I-slice!)
    db 0, 41, 0, 63, 0, 63, 0, 63
    db -9, 83, 4, 86, 0, 97, -7, 72, 13, 41, 3, 62, 0, 11, 1, 55
    db 0, 69, -17, 127, -13, 102, 0, 82, -7, 74, -21, 107, -27, 127, -31, 127
    db -24, 127, -18, 95, -27, 127, -21, 114, -30, 127, -17, 123, -12, 115, -16, 122
    db -11, 115, -12, 63, -2, 68, -15, 84, -13, 104, -3, 70, -8, 93, -10, 90
    db -30, 127, -1, 74, -6, 97, -7, 91, -20, 127, -4, 56, -5, 82, -7, 76
    db -22, 125, -7, 93, -11, 87, -3, 77, -5, 71, -4, 63, -4, 68, -12, 84
    db -7, 62, -7, 65, 8, 61, 5, 56, -2, 66, 1, 64, 0, 61, -2, 78
    db 1, 50, 7, 52, 10, 35, 0, 44, 11, 38, 1, 45, 0, 46, 5, 44
    db 31, 17, 1, 51, 7, 50, 28, 19, 16, 33, 14, 62, -13, 108, -15, 100
    db -13, 101, -13, 91, -12, 94, -10, 88, -16, 84, -10, 86, -7, 83, -13, 87
    db -19, 94, 1, 70, 0, 72, -5, 74, 18, 59, -8, 102, -15, 100, 0, 95
    db -4, 75, 2, 72, -11, 75, -3, 71, 15, 46, -13, 69, 0, 62, 0, 65
    db 21, 37, -15, 72, 9, 57, 16, 54, 0, 62, 12, 72, 24, 0, 15, 9
    db 8, 25, 13, 18, 15, 9, 13, 19, 10, 37, 12, 18, 6, 29, 20, 33
    db 15, 30, 4, 45, 1, 58, 0, 62, 7, 61, 12, 38, 11, 45, 15, 39
    db 11, 42, 13, 44, 16, 45, 12, 41, 10, 49, 30, 34, 18, 42, 10, 55
    db 17, 51, 17, 46, 0, 89, 26, -19, 22, -17, 26, -17, 30, -25, 28, -20
    db 33, -23, 37, -27, 33, -23, 40, -28, 38, -17, 33, -11, 40, -15, 41, -6
    db 38, 1, 41, 17, 30, -6, 27, 3, 26, 22, 37, -16, 35, -4, 38, -8
    db 38, -3, 37, 3, 38, 5, 42, 0, 35, 16, 39, 22, 14, 48, 27, 37
    db 21, 60, 12, 68, 2, 97, -3, 71, -6, 42, -5, 50, -3, 54, -2, 62
    db 0, 58, 1, 63, -2, 72, -1, 74, -9, 91, -5, 67, -5, 27, -3, 39
    db -2, 44, 0, 46, -16, 64, -8, 68, -10, 78, -6, 77, -10, 86, -12, 92
    db -15, 55, -10, 60, -6, 62, -4, 65, -12, 73, -8, 76, -7, 80, -9, 88
    db -17, 110, -11, 97, -20, 84, -11, 79, -6, 73, -4, 74, -13, 86, -13, 96
    db -11, 97, -19, 117, -8, 78, -5, 33, -4, 48, -2, 53, -3, 62, -13, 71
    db -10, 79, -12, 86, -13, 90, -14, 97
cabac_init_PB0: ; indices 11..275 (265 pairs = 530 B)
    db 23, 33, 23, 2, 21, 0, 1, 9, 0, 49
    db -37, 118, 5, 57, -13, 78, -11, 65, 1, 62, 12, 49, -4, 73, 17, 50
    db 18, 64, 9, 43, 29, 0, 26, 67, 16, 90, 9, 104, -46, 127, -20, 104
    db 1, 67, -13, 78, -11, 65, 1, 62, -6, 86, -17, 95, -6, 61, 9, 45
    db -3, 69, -6, 81, -11, 96, 6, 55, 7, 67, -5, 86, 2, 88, 0, 58
    db -3, 76, -10, 94, 5, 54, 4, 69, -3, 81, 0, 88, -7, 67, -5, 74
    db -4, 74, -5, 80, -7, 72, 1, 58, 0, 41, 0, 63, 0, 63, 0, 63
    db -9, 83, 4, 86, 0, 97, -7, 72, 13, 41, 3, 62, 0, 45, -4, 78
    db -3, 96, -27, 126, -28, 98, -25, 101, -23, 67, -28, 82, -20, 94, -16, 83
    db -22, 110, -21, 91, -18, 102, -13, 93, -29, 127, -7, 92, -5, 89, -7, 96
    db -13, 108, -3, 46, -1, 65, -1, 57, -9, 93, -3, 74, -9, 92, -8, 87
    db -23, 126, 5, 54, 6, 60, 6, 59, 6, 69, -1, 48, 0, 68, -4, 69
    db -8, 88, -2, 85, -6, 78, -1, 75, -7, 77, 2, 54, 5, 50, -3, 68
    db 1, 50, 6, 42, -4, 81, 1, 63, -4, 70, 0, 67, 2, 57, -2, 76
    db 11, 35, 4, 64, 1, 61, 11, 35, 18, 25, 12, 24, 13, 29, 13, 36
    db -10, 93, -7, 73, -2, 73, 13, 46, 9, 49, -7, 100, 9, 53, 2, 53
    db 5, 53, -2, 61, 0, 56, 0, 56, -13, 63, -5, 60, -1, 62, 4, 57
    db -6, 69, 4, 57, 14, 39, 4, 51, 13, 68, 3, 64, 1, 61, 9, 63
    db 7, 50, 16, 39, 5, 44, 4, 52, 11, 48, -5, 60, -1, 59, 0, 59
    db 22, 33, 5, 44, 14, 43, -1, 78, 0, 60, 9, 69, 11, 28, 2, 40
    db 3, 44, 0, 49, 0, 46, 2, 44, 2, 51, 0, 47, 4, 39, 2, 62
    db 6, 46, 0, 54, 3, 54, 2, 58, 4, 63, 6, 51, 6, 57, 7, 53
    db 6, 52, 6, 55, 11, 45, 14, 36, 8, 53, -1, 82, 7, 55, -3, 78
    db 15, 46, 22, 31, -1, 84, 25, 7, 30, -7, 28, 3, 28, 4, 32, 0
    db 34, -1, 30, 6, 30, 6, 32, 9, 31, 19, 26, 27, 26, 30, 37, 20
    db 28, 34, 17, 70, 1, 67, 5, 59, 9, 67, 16, 30, 18, 32, 18, 35
    db 22, 29, 24, 31, 23, 38, 18, 43, 20, 41, 11, 63, 9, 59, 9, 64
    db -1, 94, -2, 89, -9, 108, -6, 76, -2, 44, 0, 45, 0, 52, -3, 64
    db -2, 59, -4, 70, -4, 75, -8, 82, -17, 102, -9, 77, 3, 24, 0, 42
    db 0, 48, 0, 55, -6, 59, -7, 71, -12, 83, -11, 87, -30, 119, 1, 58
    db -3, 29, -1, 36, 1, 38, 2, 43, -6, 55, 0, 58, 0, 64, -3, 74
    db -10, 90, 0, 70, -4, 29, 5, 31, 7, 42, 1, 59, -2, 58, -3, 72
    db -3, 81, -11, 97, 0, 58, 8, 5, 10, 14, 14, 18, 13, 27, 2, 40
    db 0, 58, -3, 70, -6, 79, -8, 85
cabac_init_PB1: ; indices 11..275 (265 pairs = 530 B)
    db 22, 25, 34, 0, 16, 0, -2, 9, 4, 41
    db -29, 118, 2, 65, -6, 71, -13, 79, 5, 52, 9, 50, -3, 70, 10, 54
    db 26, 34, 19, 22, 40, 0, 57, 2, 41, 36, 26, 69, -45, 127, -15, 101
    db -4, 76, -6, 71, -13, 79, 5, 52, 6, 69, -13, 90, 0, 52, 8, 43
    db -2, 69, -5, 82, -10, 96, 2, 59, 2, 75, -3, 87, -3, 100, 1, 56
    db -3, 74, -6, 85, 0, 59, -3, 81, -7, 86, -5, 95, -1, 66, -1, 77
    db 1, 70, -2, 86, -5, 72, 0, 61, 0, 41, 0, 63, 0, 63, 0, 63
    db -9, 83, 4, 86, 0, 97, -7, 72, 13, 41, 3, 62, 13, 15, 7, 51
    db 2, 80, -39, 127, -18, 91, -17, 96, -26, 81, -35, 98, -24, 102, -23, 97
    db -27, 119, -24, 99, -21, 110, -18, 102, -36, 127, 0, 80, -5, 89, -7, 94
    db -4, 92, 0, 39, 0, 65, -15, 84, -35, 127, -2, 73, -12, 104, -9, 91
    db -31, 127, 3, 55, 7, 56, 7, 55, 8, 61, -3, 53, 0, 68, -7, 74
    db -9, 88, -13, 103, -13, 91, -9, 89, -14, 92, -8, 76, -12, 87, -23, 110
    db -24, 105, -10, 78, -20, 112, -17, 99, -78, 127, -70, 127, -50, 127, -46, 127
    db -4, 66, -5, 78, -4, 71, -8, 72, 2, 59, -1, 55, -7, 70, -6, 75
    db -8, 89, -34, 119, -3, 75, 32, 20, 30, 22, -44, 127, 0, 54, -5, 61
    db 0, 58, -1, 60, -3, 61, -8, 67, -25, 84, -14, 74, -5, 65, 5, 52
    db 2, 57, 0, 61, -9, 69, -11, 70, 18, 55, -4, 71, 0, 58, 7, 61
    db 9, 41, 18, 25, 9, 32, 5, 43, 9, 47, 0, 44, 0, 51, 2, 46
    db 19, 38, -4, 66, 15, 38, 12, 42, 9, 34, 0, 89, 4, 45, 10, 28
    db 10, 31, 33, -11, 52, -43, 18, 15, 28, 0, 35, -22, 38, -25, 34, 0
    db 39, -18, 32, -12, 102, -94, 0, 0, 56, -15, 33, -4, 29, 10, 37, -5
    db 51, -29, 39, -9, 52, -34, 69, -58, 67, -63, 44, -5, 32, 7, 55, -29
    db 32, 1, 0, 0, 27, 36, 33, -25, 34, -30, 36, -28, 38, -28, 38, -27
    db 34, -18, 35, -16, 34, -14, 32, -8, 37, -6, 35, 0, 30, 10, 28, 18
    db 26, 25, 29, 41, 0, 75, 2, 72, 8, 77, 14, 35, 18, 31, 17, 35
    db 21, 30, 17, 45, 20, 42, 18, 45, 27, 26, 16, 54, 7, 66, 16, 56
    db 11, 73, 10, 67, -10, 116, -23, 112, -15, 71, -7, 61, 0, 53, -5, 66
    db -11, 77, -9, 80, -9, 84, -10, 87, -34, 127, -21, 101, -3, 39, -5, 53
    db -7, 61, -11, 75, -15, 77, -17, 91, -25, 107, -25, 111, -28, 122, -11, 76
    db -10, 44, -10, 52, -10, 57, -9, 58, -16, 72, -7, 69, -4, 69, -5, 74
    db -9, 86, 2, 66, -9, 34, 1, 32, 11, 31, 5, 52, -2, 55, -2, 67
    db 0, 73, -8, 89, 3, 52, 7, 4, 10, 8, 17, 8, 16, 19, 3, 37
    db -1, 61, -5, 73, -1, 70, -4, 78
cabac_init_PB2: ; indices 11..275 (265 pairs = 530 B)
    db 29, 16, 25, 0, 14, 0, -10, 51, -3, 62
    db -27, 99, 26, 16, -4, 85, -24, 102, 5, 57, 6, 57, -17, 73, 14, 57
    db 20, 40, 20, 10, 29, 0, 54, 0, 37, 42, 12, 97, -32, 127, -22, 117
    db -2, 74, -4, 85, -24, 102, 5, 57, -6, 93, -14, 88, -6, 44, 4, 55
    db -11, 89, -15, 103, -21, 116, 19, 57, 20, 58, 4, 84, 6, 96, 1, 63
    db -5, 85, -13, 106, 5, 63, 6, 75, -3, 90, -1, 101, 3, 55, -4, 79
    db -2, 75, -12, 97, -7, 50, 1, 60, 0, 41, 0, 63, 0, 63, 0, 63
    db -9, 83, 4, 86, 0, 97, -7, 72, 13, 41, 3, 62, 7, 34, -9, 88
    db -20, 127, -36, 127, -17, 91, -14, 95, -25, 84, -25, 86, -12, 89, -17, 91
    db -31, 127, -14, 76, -18, 103, -13, 90, -37, 127, 11, 80, 5, 76, 2, 84
    db 5, 78, -6, 55, 4, 61, -14, 83, -37, 127, -5, 79, -11, 104, -11, 91
    db -30, 127, 0, 65, -2, 79, 0, 72, -4, 92, -6, 56, 3, 68, -8, 71
    db -13, 98, -4, 86, -12, 88, -5, 82, -3, 72, -4, 67, -8, 72, -16, 89
    db -9, 69, -1, 59, 5, 66, 4, 57, -4, 71, -2, 71, 2, 58, -1, 74
    db -4, 44, -1, 69, 0, 62, -7, 51, -4, 47, -6, 42, -3, 41, -6, 53
    db 8, 76, -9, 78, -11, 83, 9, 52, 0, 67, -5, 90, 1, 67, -15, 72
    db -5, 75, -8, 80, -21, 83, -21, 64, -13, 31, -25, 64, -29, 94, 9, 75
    db 17, 63, -8, 74, -5, 35, -2, 27, 13, 91, 3, 65, -7, 69, 8, 77
    db -10, 66, 3, 62, -3, 68, -20, 81, 0, 30, 1, 7, -3, 23, -21, 74
    db 16, 66, -23, 124, 17, 37, 44, -18, 50, -34, -22, 127, 4, 39, 0, 42
    db 7, 34, 11, 29, 8, 31, 6, 37, 7, 42, 3, 40, 8, 33, 13, 43
    db 13, 36, 4, 47, 3, 55, 2, 58, 6, 60, 8, 44, 11, 44, 14, 42
    db 7, 48, 4, 56, 4, 52, 13, 37, 9, 49, 19, 58, 10, 48, 12, 45
    db 0, 69, 20, 33, 8, 63, 35, -18, 33, -25, 28, -3, 24, 10, 27, 0
    db 34, -14, 52, -44, 39, -24, 19, 17, 31, 25, 36, 29, 24, 33, 34, 15
    db 30, 20, 22, 73, 20, 34, 19, 31, 27, 44, 19, 16, 15, 36, 15, 36
    db 21, 28, 25, 21, 30, 20, 31, 12, 27, 16, 24, 42, 0, 93, 14, 56
    db 15, 57, 26, 38, -24, 127, -24, 115, -22, 82, -9, 62, 0, 53, 0, 59
    db -14, 85, -13, 89, -13, 94, -11, 92, -29, 127, -21, 100, -14, 57, -12, 67
    db -11, 71, -10, 77, -21, 85, -16, 88, -23, 104, -15, 98, -37, 127, -10, 82
    db -8, 48, -8, 61, -8, 66, -7, 70, -14, 75, -10, 79, -9, 83, -12, 92
    db -18, 108, -4, 79, -22, 69, -16, 75, -2, 58, 1, 58, -13, 78, -9, 83
    db -4, 81, -13, 99, -13, 81, -6, 38, -13, 62, -6, 58, -2, 59, -16, 73
    db -10, 76, -13, 86, -9, 83, -10, 87

section .text

global h264_init_avcc, h264_decode_nal_stream, h264_decode_annexb, h264_reset
global h264_get_dims, h264_get_last_poc

; ============================================================================
; Bitstream Reader & Exp-Golomb Helpers (all take rdi=ctx)
; ============================================================================

; Internal: bs_init(rdi=ctx, rsi=rbsp_ptr, edx=rbsp_len)
bs_init:
    mov [rdi + H_BS_BUF], rsi
    mov dword [rdi + H_BS_BITPOS], 0
    mov eax, edx
    shl eax, 3
    mov [rdi + H_BS_BITLEN], eax
    mov dword [rdi + H_BS_EOF], 0
    ; Compute H_BS_DATALEN by locating the last '1' bit (rbsp_trailing_bits)
    mov ecx, edx
.find_nz:
    test ecx, ecx
    jz .no_stop
    dec ecx
    movzx r8d, byte [rsi + rcx]
    test r8d, r8d
    jz .find_nz
    bsf r9d, r8d                ; lowest set bit (0..7)
    shl ecx, 3
    mov eax, 7
    sub eax, r9d
    add ecx, eax                ; bit index of trailing stop '1'
    mov [rdi + H_BS_DATALEN], ecx
    ret
.no_stop:
    mov dword [rdi + H_BS_DATALEN], 0
    ret

; Internal: bs_peek24(rdi=ctx) -> eax (top 24 bits left-aligned in bits 23..0, 0-padded)
bs_peek24:
    mov ecx, [rdi + H_BS_BITPOS]
    mov edx, [rdi + H_BS_BITLEN]
    cmp ecx, edx
    jae .ret0
    mov r8, [rdi + H_BS_BUF]
    mov eax, ecx
    shr eax, 3                  ; byte_idx
    and ecx, 7                  ; bit_off (0..7)
    ; Safe to read 4 bytes because RBSP buffer has 8 zero padding bytes!
    mov r9d, [r8 + rax]
    bswap r9d                   ; big-endian 32 bits
    shl r9d, cl                 ; shift out already-consumed bits
    shr r9d, 8                  ; top 24 bits in bits 23..0
    mov eax, r9d
    ret
.ret0:
    xor eax, eax
    ret

; Internal: bs_read_bits(rdi=ctx, esi=n [0..32]) -> eax
bs_read_bits:
    test esi, esi
    jle .ret0
    cmp esi, 32
    ja .ret0
    mov ecx, [rdi + H_BS_BITPOS]
    lea r8d, [ecx + esi]
    cmp r8d, [rdi + H_BS_BITLEN]
    ja .eof
    mov [rdi + H_BS_BITPOS], r8d
    mov r9, [rdi + H_BS_BUF]
    mov eax, ecx
    shr eax, 3                  ; byte_idx
    and ecx, 7                  ; bit_off
    ; Read 64-bit big-endian window (safe due to 8 zero pad bytes!)
    mov rax, [r9 + rax]
    bswap rax
    shl rax, cl
    mov ecx, 64
    sub ecx, esi
    shr rax, cl
    ret
.eof:
    mov eax, [rdi + H_BS_BITLEN]
    mov [rdi + H_BS_BITPOS], eax
    mov dword [rdi + H_BS_EOF], 1
.ret0:
    xor eax, eax
    ret

; Internal: bs_skip_bits(rdi=ctx, esi=n)
bs_skip_bits:
    mov eax, [rdi + H_BS_BITPOS]
    add eax, esi
    cmp eax, [rdi + H_BS_BITLEN]
    jbe .ok
    mov eax, [rdi + H_BS_BITLEN]
    mov dword [rdi + H_BS_EOF], 1
.ok:
    mov [rdi + H_BS_BITPOS], eax
    ret

; Internal: bs_read_ue(rdi=ctx) -> eax (unsigned Exp-Golomb, capped safely)
bs_read_ue:
    push rbx
    push r12
    mov rbx, rdi
    xor r12d, r12d              ; lz = 0
.lz_loop:
    cmp dword [rbx + H_BS_EOF], 0
    jne .ret0
    cmp r12d, 31
    jae .ret0
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits
    test eax, eax
    jnz .got1
    inc r12d
    jmp .lz_loop
.got1:
    test r12d, r12d
    jz .ret0
    mov rdi, rbx
    mov esi, r12d
    call bs_read_bits
    mov edx, 1
    mov ecx, r12d
    shl edx, cl
    dec edx
    add eax, edx
    pop r12
    pop rbx
    ret
.ret0:
    xor eax, eax
    pop r12
    pop rbx
    ret

; Internal: bs_read_se(rdi=ctx) -> eax (signed Exp-Golomb)
bs_read_se:
    call bs_read_ue
    test eax, 1
    jz .neg
    add eax, 1
    shr eax, 1
    ret
.neg:
    shr eax, 1
    neg eax
    ret

; Internal: bs_read_te(rdi=ctx, esi=max_val) -> eax
bs_read_te:
    cmp esi, 1
    ja .use_ue
    mov esi, 1
    call bs_read_bits
    xor eax, 1
    ret
.use_ue:
    jmp bs_read_ue

; Internal: bs_decode_vlc(rdi=ctx, rsi=tbl_ptr, edx=entry_cnt) -> eax (packed val, or -1)
bs_decode_vlc:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13d, edx
    call bs_peek24
    mov r8d, eax                ; top 24 bits
    xor r9d, r9d
.loop:
    cmp r9d, r13d
    jae .not_found
    movzx ecx, byte [r12 + r9*4 + 2]    ; len (1..16)
    mov eax, 24
    sub eax, ecx
    mov r10d, r8d
    xchg ecx, eax
    shr r10d, cl
    movzx edx, word [r12 + r9*4]        ; code
    cmp r10d, edx
    je .matched
    inc r9d
    jmp .loop
.matched:
    movzx esi, byte [r12 + r9*4 + 2]    ; len
    movzx r10d, byte [r12 + r9*4 + 3]   ; packed val
    mov rdi, rbx
    call bs_skip_bits
    mov eax, r10d
    pop r13
    pop r12
    pop rbx
    ret
.not_found:
    mov dword [rbx + H_BS_EOF], 1
    mov eax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Context & Buffer Management
; ============================================================================

; Internal: h264_ensure_ctx() -> rax = ctx (or 0 on OOM)
h264_ensure_ctx:
    mov rax, [rel g_h264_ctx]
    test rax, rax
    jnz .ret
    mov rdi, H264_CTX_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .ret
    mov [rel g_h264_ctx], rax
    mov dword [rax + H_NAL_LEN_SIZE], 4
.ret:
    ret

; Internal: h264_free_frame_buffers(rdi=ctx)
h264_free_frame_buffers:
    push rbx
    push r12
    mov rbx, rdi
    ; Free current frame
    mov rdi, [rbx + H_CUR_Y]
    mov rsi, [rbx + H_FRAME_ALLOC]
    test rdi, rdi
    jz .dpb_loop_init
    call mem_free_pages
    mov qword [rbx + H_CUR_Y], 0
    mov qword [rbx + H_CUR_U], 0
    mov qword [rbx + H_CUR_V], 0
.dpb_loop_init:
    xor r12d, r12d
.dpb_loop:
    cmp r12d, H264_MAX_REFS
    jae .free_mbinfo
    imul rax, r12, DPB_SLOT_SIZE
    mov rdi, [rbx + H_DPB_SLOTS + rax + DPB_BASE]
    mov rsi, [rbx + H_FRAME_ALLOC]
    test rdi, rdi
    jz .dpb_next
    call mem_free_pages
    imul rax, r12, DPB_SLOT_SIZE
    mov qword [rbx + H_DPB_SLOTS + rax + DPB_BASE], 0
    mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
.dpb_next:
    inc r12d
    jmp .dpb_loop
.free_mbinfo:
    mov rdi, [rbx + H_MBINFO_PTR]
    mov rsi, [rbx + H_MBINFO_ALLOC]
    test rdi, rdi
    jz .free_col
    call mem_free_pages
    mov qword [rbx + H_MBINFO_PTR], 0
    mov qword [rbx + H_MBINFO_ALLOC], 0
.free_col:
    mov rdi, [rbx + H_COL_ZERO_PTR]
    mov rsi, [rbx + H_COL_ZERO_ALLOC]
    test rdi, rdi
    jz .done
    call mem_free_pages
    mov qword [rbx + H_COL_ZERO_PTR], 0
    mov qword [rbx + H_COL_ZERO_ALLOC], 0
.done:
    mov dword [rbx + H_ALLOC_MB_W], 0
    mov dword [rbx + H_ALLOC_MB_H], 0
    mov dword [rbx + H_DPB_COUNT], 0
    pop r12
    pop rbx
    ret

; Internal: h264_ensure_buffers(rdi=ctx) -> rax (0 ok, -1 err)
h264_ensure_buffers:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov eax, [rbx + H_MB_W]
    cmp eax, [rbx + H_ALLOC_MB_W]
    jne .realloc
    mov eax, [rbx + H_MB_H]
    cmp eax, [rbx + H_ALLOC_MB_H]
    jne .realloc
    cmp qword [rbx + H_CUR_Y], 0
    je .realloc
    xor eax, eax
    jmp .done

.realloc:
    mov rdi, rbx
    call h264_free_frame_buffers

    ; Compute plane sizes: Y = mb_w*16 * mb_h*16, U = Y/4, V = Y/4
    mov eax, [rbx + H_MB_W]
    imul eax, [rbx + H_MB_H]
    mov [rbx + H_MB_COUNT], eax
    mov r12d, eax
    shl r12, 8                  ; Y bytes = mb_count * 256
    mov [rbx + H_U_OFF], r12
    mov rax, r12
    shr rax, 2                  ; U bytes = mb_count * 64
    lea r13, [r12 + rax]        ; V offset
    mov [rbx + H_V_OFF], r13
    add r13, rax                ; total YUV bytes
    add r13, 4095
    and r13, ~4095
    mov [rbx + H_FRAME_ALLOC], r13

    ; Allocate MbInfo array (mb_count * MBI_SIZE)
    mov eax, [rbx + H_MB_COUNT]
    shl rax, MBI_SHIFT
    add rax, 4095
    and rax, ~4095
    mov [rbx + H_MBINFO_ALLOC], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .oom
    mov [rbx + H_MBINFO_PTR], rax

    ; Allocate colocated zero-MV mask buffer (16 * mb_count * 2 bytes)
    mov eax, [rbx + H_MB_COUNT]
    shl rax, 5                  ; * 32 (= 16 slots * 2 bytes)
    add rax, 4095
    and rax, ~4095
    mov [rbx + H_COL_ZERO_ALLOC], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .oom
    mov [rbx + H_COL_ZERO_PTR], rax

    ; Allocate current frame buffer
    mov rdi, r13
    call mem_alloc_pages
    test rax, rax
    jz .oom
    mov [rbx + H_CUR_Y], rax
    mov rcx, [rbx + H_U_OFF]
    add rcx, rax
    mov [rbx + H_CUR_U], rcx
    mov rcx, [rbx + H_V_OFF]
    add rcx, rax
    mov [rbx + H_CUR_V], rcx

    ; Allocate DPB reference slots: max(1, min(16, max_num_ref_frames + 1))
    mov r12d, [rbx + H_MAX_REF_FRAMES]
    inc r12d
    cmp r12d, 1
    jge .c_lo
    mov r12d, 1
.c_lo:
    cmp r12d, H264_MAX_REFS
    jle .c_hi
    mov r12d, H264_MAX_REFS
.c_hi:
    mov [rbx + H_DPB_COUNT], r12d
    xor r13d, r13d
.alloc_dpb:
    cmp r13d, r12d
    jae .alloc_ok
    mov rdi, [rbx + H_FRAME_ALLOC]
    call mem_alloc_pages
    test rax, rax
    jz .oom
    imul rcx, r13, DPB_SLOT_SIZE
    mov [rbx + H_DPB_SLOTS + rcx + DPB_BASE], rax
    mov dword [rbx + H_DPB_SLOTS + rcx + DPB_USED], 0
    inc r13d
    jmp .alloc_dpb

.alloc_ok:
    mov eax, [rbx + H_MB_W]
    mov [rbx + H_ALLOC_MB_W], eax
    mov eax, [rbx + H_MB_H]
    mov [rbx + H_ALLOC_MB_H], eax
    xor eax, eax
    jmp .done

.oom:
    mov rdi, rbx
    call h264_free_frame_buffers
    mov rax, -1
.done:
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_rbsp_unescape(rdi=ctx, rsi=src, edx=src_len) -> eax (rbsp_len or -1)
; Unescapes 00 00 03 -> 00 00 into ctx->H_RBSP_PTR (growing buffer as needed) + 8 zero pad bytes.
h264_rbsp_unescape:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13d, edx
    test r13d, r13d
    jle .err
    ; Ensure RBSP buffer capacity >= src_len + 16
    lea rax, [r13 + 16]
    cmp rax, [rbx + H_RBSP_CAP]
    jbe .buf_ok
    ; Free old buffer
    mov rdi, [rbx + H_RBSP_PTR]
    mov rsi, [rbx + H_RBSP_CAP]
    test rdi, rdi
    jz .alloc_new
    call mem_free_pages
.alloc_new:
    lea rax, [r13 + 4096 + 16]
    and rax, ~4095
    mov [rbx + H_RBSP_CAP], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .oom
    mov [rbx + H_RBSP_PTR], rax
.buf_ok:
    mov rdi, [rbx + H_RBSP_PTR]
    xor ecx, ecx                ; in_i
    xor edx, edx                ; out_len
    xor r8d, r8d                ; zero_cnt
.loop:
    cmp ecx, r13d
    jae .pad
    movzx eax, byte [r12 + rcx]
    inc ecx
    cmp r8d, 2
    jb .emit
    cmp al, 3
    jne .emit
    xor r8d, r8d                ; drop emulation prevention byte 0x03
    jmp .loop
.emit:
    mov [rdi + rdx], al
    inc edx
    test al, al
    jnz .nz
    inc r8d
    jmp .loop
.nz:
    xor r8d, r8d
    jmp .loop
.pad:
    mov qword [rdi + rdx], 0
    mov eax, edx
    pop r13
    pop r12
    pop rbx
    ret
.oom:
    mov qword [rbx + H_RBSP_PTR], 0
    mov qword [rbx + H_RBSP_CAP], 0
.err:
    mov eax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; h264_reset() -> void
; Frees all decoder buffers cleanly.
; ============================================================================
h264_reset:
    push rbx
    mov rbx, [rel g_h264_ctx]
    test rbx, rbx
    jz .done
    mov rdi, rbx
    call h264_free_frame_buffers
    mov rdi, [rbx + H_RBSP_PTR]
    mov rsi, [rbx + H_RBSP_CAP]
    test rdi, rdi
    jz .free_ctx
    call mem_free_pages
.free_ctx:
    mov rdi, rbx
    mov esi, H264_CTX_SIZE
    call mem_free_pages
    mov qword [rel g_h264_ctx], 0
.done:
    pop rbx
    ret

; ============================================================================
; h264_get_dims(rdi=out_w_ptr, rsi=out_h_ptr) -> rax (0 ok, -1 if no SPS)
; ============================================================================
h264_get_dims:
    mov rcx, [rel g_h264_ctx]
    test rcx, rcx
    jz .err
    cmp dword [rcx + H_SPS_VALID], 0
    je .err
    test rdi, rdi
    jz .no_w
    mov eax, [rcx + H_DISP_W]
    mov [rdi], eax
.no_w:
    test rsi, rsi
    jz .ok
    mov eax, [rcx + H_DISP_H]
    mov [rsi], eax
.ok:
    xor eax, eax
    ret
.err:
    mov rax, -1
    ret

; h264_get_last_poc() -> eax (signed POC of most recently decoded frame)
h264_get_last_poc:
    mov r8, [rel g_h264_ctx]
    test r8, r8
    jz .z
    mov eax, [r8 + H_LAST_POC]
    ret
.z:
    xor eax, eax
    ret

; ============================================================================
; SPS & PPS Parsers (NAL types 7 & 8)
; ============================================================================

; Internal: h264_parse_sps(rdi=ctx, rsi=nal_payload, edx=payload_len) -> rax (0/-1)
h264_parse_sps:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    call h264_rbsp_unescape
    test eax, eax
    jle .fail
    mov rdi, rbx
    mov rsi, [rbx + H_RBSP_PTR]
    mov edx, eax
    call bs_init

    mov rdi, rbx
    mov esi, 8
    call bs_read_bits
    mov [rbx + H_PROFILE_IDC], eax
    mov rdi, rbx
    mov esi, 16                 ; constraint flags + level_idc
    call bs_read_bits
    mov rdi, rbx
    call bs_read_ue             ; sps_id

    ; Check High-profile SPS extensions (100,110,122,244,44,83,86,118,128)
    mov eax, [rbx + H_PROFILE_IDC]
    cmp eax, 100
    je .high_ext
    cmp eax, 110
    je .high_ext
    cmp eax, 122
    je .high_ext
    cmp eax, 244
    je .high_ext
    cmp eax, 44
    je .high_ext
    jmp .after_high

.high_ext:
    mov rdi, rbx
    call bs_read_ue             ; chroma_format_idc
    cmp eax, 3
    jne .he_bd
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; separate_colour_plane_flag
.he_bd:
    mov rdi, rbx
    call bs_read_ue             ; bit_depth_luma_minus8
    mov rdi, rbx
    call bs_read_ue             ; bit_depth_chroma_minus8
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; qpprime_y_zero_transform_bypass_flag
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; seq_scaling_matrix_present_flag
    test eax, eax
    jz .after_high
    ; Skip 8 scaling lists
    xor r12d, r12d
.sl_loop:
    cmp r12d, 8
    jae .after_high
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits
    test eax, eax
    jz .sl_next
    mov r13d, 16
    cmp r12d, 6
    jb .sl_sz
    mov r13d, 64
.sl_sz:
    push r14
    mov r14d, 8                 ; lastScale = 8
    push r15
    mov r15d, 8                 ; nextScale = 8
.sl_inner:
    test r13d, r13d
    jle .sl_inner_done
    test r15d, r15d
    jz .sl_inner_step
    mov rdi, rbx
    call bs_read_se
    add eax, r14d
    add eax, 256
    and eax, 255
    mov r15d, eax
.sl_inner_step:
    test r15d, r15d
    jz .sl_keep
    mov r14d, r15d
.sl_keep:
    dec r13d
    jmp .sl_inner
.sl_inner_done:
    pop r15
    pop r14
.sl_next:
    inc r12d
    jmp .sl_loop

.after_high:
    mov rdi, rbx
    call bs_read_ue             ; log2_max_frame_num_minus4
    cmp eax, 12
    ja .fail
    add eax, 4
    mov [rbx + H_LOG2_MAX_FNUM], eax

    mov rdi, rbx
    call bs_read_ue             ; pic_order_cnt_type
    cmp eax, 2
    ja .fail
    mov [rbx + H_POC_TYPE], eax
    test eax, eax
    jz .poc0
    cmp eax, 1
    jne .poc_done
    ; POC type 1
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits
    mov [rbx + H_DELTA_PIC_ZERO], eax
    mov rdi, rbx
    call bs_read_se             ; offset_for_non_ref_pic
    mov rdi, rbx
    call bs_read_se             ; offset_for_top_to_bottom_field
    mov rdi, rbx
    call bs_read_ue             ; num_ref_frames_in_pic_order_cnt_cycle
    cmp eax, 255
    ja .fail
    mov r12d, eax
.poc1_loop:
    test r12d, r12d
    jle .poc_done
    mov rdi, rbx
    call bs_read_se
    dec r12d
    jmp .poc1_loop
.poc0:
    mov rdi, rbx
    call bs_read_ue             ; log2_max_pic_order_cnt_lsb_minus4
    cmp eax, 12
    ja .fail
    add eax, 4
    mov [rbx + H_LOG2_MAX_POC], eax
.poc_done:

    mov rdi, rbx
    call bs_read_ue             ; max_num_ref_frames
    cmp eax, H264_MAX_REFS
    jbe .mrf_ok
    mov eax, H264_MAX_REFS
.mrf_ok:
    mov [rbx + H_MAX_REF_FRAMES], eax

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; gaps_in_frame_num_value_allowed_flag

    mov rdi, rbx
    call bs_read_ue             ; pic_width_in_mbs_minus1
    inc eax
    cmp eax, 1
    jb .fail
    cmp eax, H264_MAX_MB_DIM
    ja .fail
    mov [rbx + H_MB_W], eax
    mov r12d, eax

    mov rdi, rbx
    call bs_read_ue             ; pic_height_in_map_units_minus1
    inc eax
    cmp eax, 1
    jb .fail
    cmp eax, H264_MAX_MB_DIM
    ja .fail
    mov [rbx + H_MB_H], eax
    mov r13d, eax
    imul eax, r12d
    cmp eax, H264_MAX_MBS
    ja .fail
    mov [rbx + H_MB_COUNT], eax

    mov eax, r12d
    shl eax, 4
    mov [rbx + H_Y_STRIDE], eax
    mov eax, r12d
    shl eax, 3
    mov [rbx + H_UV_STRIDE], eax

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; frame_mbs_only_flag
    mov [rbx + H_FRAME_MBS_ONLY], eax
    test eax, eax
    jnz .fmo_ok
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; mb_adaptive_frame_field_flag
.fmo_ok:
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; direct_8x8_inference_flag
    mov [rbx + H_DIRECT_8X8_INF], eax

    ; Frame cropping
    mov eax, r12d
    shl eax, 4                  ; raw_w
    mov ecx, r13d
    shl ecx, 4                  ; raw_h
    mov dword [rbx + H_CROP_L], 0
    mov dword [rbx + H_CROP_T], 0
    mov [rbx + H_DISP_W], eax
    mov [rbx + H_DISP_H], ecx

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; frame_cropping_flag
    test eax, eax
    jz .crop_done

    mov rdi, rbx
    call bs_read_ue             ; crop_left
    shl eax, 1
    mov [rbx + H_CROP_L], eax
    mov r12d, eax               ; cl_px

    mov rdi, rbx
    call bs_read_ue             ; crop_right
    shl eax, 1
    add r12d, eax               ; cl + cr

    mov rdi, rbx
    call bs_read_ue             ; crop_top
    shl eax, 1
    mov [rbx + H_CROP_T], eax
    mov r13d, eax               ; ct_px

    mov rdi, rbx
    call bs_read_ue             ; crop_bottom
    shl eax, 1
    add r13d, eax               ; ct + cb

    mov eax, [rbx + H_DISP_W]
    sub eax, r12d
    jle .fail
    mov [rbx + H_DISP_W], eax

    mov eax, [rbx + H_DISP_H]
    sub eax, r13d
    jle .fail
    mov [rbx + H_DISP_H], eax

.crop_done:
    cmp dword [rbx + H_BS_EOF], 0
    jne .fail
    mov dword [rbx + H_SPS_VALID], 1
    mov rdi, rbx
    call h264_ensure_buffers
    jmp .out
.fail:
    mov rax, -1
.out:
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_parse_pps(rdi=ctx, rsi=nal_payload, edx=payload_len) -> rax (0/-1)
h264_parse_pps:
    push rbx
    mov rbx, rdi
    call h264_rbsp_unescape
    test eax, eax
    jle .fail
    mov rdi, rbx
    mov rsi, [rbx + H_RBSP_PTR]
    mov edx, eax
    call bs_init

    mov rdi, rbx
    call bs_read_ue             ; pps_id
    mov rdi, rbx
    call bs_read_ue             ; sps_id

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; entropy_coding_mode_flag (0=CAVLC, 1=CABAC)
    mov [rbx + H_ENTROPY_MODE], eax

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; bottom_field_pic_order_in_frame_present_flag
    mov [rbx + H_BOT_FIELD_POC], eax

    mov rdi, rbx
    call bs_read_ue             ; num_slice_groups_minus1
    test eax, eax
    jnz .fail                   ; FMO unsupported

    mov rdi, rbx
    call bs_read_ue             ; num_ref_idx_l0_default_active_minus1
    cmp eax, 15
    jbe .nr0_ok
    mov eax, 15
.nr0_ok:
    mov [rbx + H_DEF_NUM_REF_L0], eax

    mov rdi, rbx
    call bs_read_ue             ; num_ref_idx_l1_default_active_minus1
    cmp eax, 15
    jbe .nr1_ok
    mov eax, 15
.nr1_ok:
    mov [rbx + H_DEF_NUM_REF_L1], eax
    mov rdi, rbx
    mov esi, 1                  ; weighted_pred_flag
    call bs_read_bits
    mov [rbx + H_WEIGHTED_PRED], eax
    mov rdi, rbx
    mov esi, 2                  ; weighted_bipred_idc
    call bs_read_bits
    mov [rbx + H_WEIGHTED_BIPRED], eax

    mov rdi, rbx
    call bs_read_se             ; pic_init_qp_minus26
    cmp eax, -26
    jge .qp_lo
    mov eax, -26
.qp_lo:
    cmp eax, 25
    jle .qp_hi
    mov eax, 25
.qp_hi:
    mov [rbx + H_INIT_QP_M26], eax

    mov rdi, rbx
    call bs_read_se             ; pic_init_qs_minus26

    mov rdi, rbx
    call bs_read_se             ; chroma_qp_index_offset
    cmp eax, -12
    jge .cq_lo
    mov eax, -12
.cq_lo:
    cmp eax, 12
    jle .cq_hi
    mov eax, 12
.cq_hi:
    mov [rbx + H_CHROMA_QP_OFF], eax

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; deblocking_filter_control_present_flag
    mov [rbx + H_DEBLOCK_CTRL], eax

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; constrained_intra_pred_flag
    mov [rbx + H_CONSTRAINED_INTRA], eax

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; redundant_pic_cnt_present_flag
    mov [rbx + H_REDUNDANT_PIC], eax

    cmp dword [rbx + H_BS_EOF], 0
    jne .fail
    mov dword [rbx + H_PPS_VALID], 1
    xor eax, eax
    pop rbx
    ret
.fail:
    mov rax, -1
    pop rbx
    ret

; ============================================================================
; h264_init_avcc(rdi=avcc_ptr, esi=avcc_len) -> rax (0 ok, -1 err)
; Parses ISO 14496-15 avcC configuration box (NAL length size, SPS, PPS).
; ============================================================================
h264_init_avcc:
    push rbx
    push r12
    push r13
    push r14
    push r15

    test rdi, rdi
    jz .fail
    cmp esi, 7
    jl .fail
    cmp byte [rdi], 1           ; configurationVersion == 1
    jne .fail

    mov r12, rdi                ; avcc_ptr
    mov eax, esi
    lea r13, [rdi + rax]        ; avcc_end

    call h264_ensure_ctx
    test rax, rax
    jz .fail
    mov rbx, rax

    ; Clear DPB state on fresh avcC init
    xor ecx, ecx
.clr_dpb:
    cmp ecx, H264_MAX_REFS
    jae .clr_done
    imul rax, rcx, DPB_SLOT_SIZE
    mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    inc ecx
    jmp .clr_dpb
.clr_done:
    mov dword [rbx + H_FRAME_AGE], 0
    mov dword [rbx + H_SLICE_ID], 0

    ; lengthSizeMinusOne at avcc[4] & 3
    movzx eax, byte [r12 + 4]
    and eax, 3
    inc eax
    mov [rbx + H_NAL_LEN_SIZE], eax
    mov dword [rbx + H_HAS_AVCC], 1

    ; SPS list
    movzx r14d, byte [r12 + 5]
    and r14d, 0x1F              ; numSPS
    lea r15, [r12 + 6]          ; cur ptr
.sps_loop:
    test r14d, r14d
    jz .pps_start
    lea rax, [r15 + 2]
    cmp rax, r13
    ja .fail
    movzx edx, byte [r15]
    shl edx, 8
    movzx ecx, byte [r15 + 1]
    or edx, ecx                 ; sps_len
    add r15, 2
    lea rax, [r15 + rdx]
    cmp rax, r13
    ja .fail
    cmp edx, 2
    jb .sps_next
    movzx eax, byte [r15]
    and eax, 0x1F
    cmp eax, 7
    jne .sps_next
    mov rdi, rbx
    lea rsi, [r15 + 1]
    dec edx
    push r14
    push r15
    push rdx
    call h264_parse_sps
    pop rdx
    pop r15
    pop r14
    inc edx
    test rax, rax
    jnz .fail
.sps_next:
    add r15, rdx
    dec r14d
    jmp .sps_loop

.pps_start:
    cmp r15, r13
    jae .fail
    movzx r14d, byte [r15]      ; numPPS
    inc r15
.pps_loop:
    test r14d, r14d
    jz .check_ok
    lea rax, [r15 + 2]
    cmp rax, r13
    ja .fail
    movzx edx, byte [r15]
    shl edx, 8
    movzx ecx, byte [r15 + 1]
    or edx, ecx                 ; pps_len
    add r15, 2
    lea rax, [r15 + rdx]
    cmp rax, r13
    ja .fail
    cmp edx, 2
    jb .pps_next
    movzx eax, byte [r15]
    and eax, 0x1F
    cmp eax, 8
    jne .pps_next
    mov rdi, rbx
    lea rsi, [r15 + 1]
    dec edx
    push r14
    push r15
    push rdx
    call h264_parse_pps
    pop rdx
    pop r15
    pop r14
    inc edx
    test rax, rax
    jnz .fail
.pps_next:
    add r15, rdx
    dec r14d
    jmp .pps_loop

.check_ok:
    cmp dword [rbx + H_SPS_VALID], 0
    je .fail
    cmp dword [rbx + H_PPS_VALID], 0
    je .fail
    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Inverse Transforms & Dequantization (ITU-T H.264 Section 8.5)
; ============================================================================

; Internal: h264_hadamard4x4_dc(rdi=dc_i32_16, esi=qp)
; Inverse 4x4 Hadamard + Luma DC dequantization in-place.
h264_hadamard4x4_dc:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; tmp[16] (64 B) + align

    mov rbx, rdi
    ; Horizontal pass (rows r=0..3)
    xor ecx, ecx
.h_row:
    cmp ecx, 4
    jae .h_col_init
    mov eax, ecx
    shl eax, 4
    mov r8d,  [rbx + rax + 0]
    mov r9d,  [rbx + rax + 4]
    mov r10d, [rbx + rax + 8]
    mov r11d, [rbx + rax + 12]
    lea r12d, [r8d + r10d]      ; s0 = c0 + c2
    mov r13d, r8d
    sub r13d, r10d              ; s1 = c0 - c2
    mov r14d, r9d
    sub r14d, r11d              ; s2 = c1 - c3
    lea r15d, [r9d + r11d]      ; s3 = c1 + c3
    lea edx, [r12d + r15d]
    mov [rsp + rax + 0], edx
    lea edx, [r13d + r14d]
    mov [rsp + rax + 4], edx
    mov edx, r13d
    sub edx, r14d
    mov [rsp + rax + 8], edx
    mov edx, r12d
    sub edx, r15d
    mov [rsp + rax + 12], edx
    inc ecx
    jmp .h_row

.h_col_init:
    ; Compute qp_per = qp / 6, qp_rem = qp % 6, scale = v[qp_rem][0]
    mov eax, esi
    xor edx, edx
    mov ecx, 6
    div ecx                     ; eax = qp_per, edx = qp_rem
    mov r15d, eax               ; qp_per
    lea r8, [rel h264_level_scale]
    imul edx, 3
    movzx r14d, byte [r8 + rdx] ; v[qp_rem][0]

    ; Vertical pass (cols c=0..3) + scaling
    xor ecx, ecx
.h_col:
    cmp ecx, 4
    jae .done
    mov r8d,  [rsp + rcx*4 + 0]
    mov r9d,  [rsp + rcx*4 + 16]
    mov r10d, [rsp + rcx*4 + 32]
    mov r11d, [rsp + rcx*4 + 48]
    lea r12d, [r8d + r10d]
    mov r13d, r8d
    sub r13d, r10d
    mov eax, r9d
    sub eax, r11d               ; s2
    add r9d, r11d               ; s3
    ; Outputs: r12+r9, r13+eax, r13-eax, r12-r9
    mov r8d, r12d
    add r8d, r9d                ; d0
    mov r10d, r13d
    add r10d, eax               ; d1
    mov r11d, r13d
    sub r11d, eax               ; d2
    sub r12d, r9d               ; d3

    ; Scale helper macro inline for 4 values
    push rcx
    ; Scale d0..d3 into [rbx + rcx*4 + 0/16/32/48]
    imul r8d, r14d
    imul r10d, r14d
    imul r11d, r14d
    imul r12d, r14d
    cmp r15d, 2
    jae .shl_dc
    ; qp_per < 2: (f*v + (1 << (1 - qp_per))) >> (2 - qp_per)
    mov ecx, 1
    sub ecx, r15d
    mov eax, 1
    shl eax, cl                 ; round = 1 << (1 - qp_per)
    inc ecx                     ; shift = 2 - qp_per
    add r8d, eax
    sar r8d, cl
    add r10d, eax
    sar r10d, cl
    add r11d, eax
    sar r11d, cl
    add r12d, eax
    sar r12d, cl
    jmp .store_dc
.shl_dc:
    mov ecx, r15d
    sub ecx, 2
    shl r8d, cl
    shl r10d, cl
    shl r11d, cl
    shl r12d, cl
.store_dc:
    pop rcx
    mov [rbx + rcx*4 + 0], r8d
    mov [rbx + rcx*4 + 16], r10d
    mov [rbx + rcx*4 + 32], r11d
    mov [rbx + rcx*4 + 48], r12d
    inc ecx
    jmp .h_col

.done:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_hadamard2x2_dc(rdi=dc_i32_4, esi=qpc)
; Inverse 2x2 Hadamard + Chroma DC dequantization in-place.
h264_hadamard2x2_dc:
    mov r8d,  [rdi + 0]
    mov r9d,  [rdi + 4]
    mov r10d, [rdi + 8]
    mov r11d, [rdi + 12]
    ; 2x2 butterfly
    lea eax, [r8d + r9d]        ; s0 = c0 + c1
    mov ecx, r8d
    sub ecx, r9d                ; s1 = c0 - c1
    lea edx, [r10d + r11d]      ; s2 = c2 + c3
    sub r10d, r11d              ; s3 = c2 - c3
    mov r8d, eax
    add r8d, edx                ; d0 = s0 + s2
    mov r9d, ecx
    add r9d, r10d               ; d1 = s1 + s3
    sub eax, edx                ; d2 = s0 - s2
    sub ecx, r10d               ; d3 = s1 - s3
    mov r10d, eax
    mov r11d, ecx

    mov eax, esi
    xor edx, edx
    mov ecx, 6
    div ecx                     ; eax = qpc_per, edx = qpc_rem
    lea rcx, [rel h264_level_scale]
    imul edx, 3
    movzx edx, byte [rcx + rdx] ; v[qpc_rem][0]
    imul r8d, edx
    imul r9d, edx
    imul r10d, edx
    imul r11d, edx
    test eax, eax
    jz .shr1
    lea ecx, [eax - 1]
    shl r8d, cl
    shl r9d, cl
    shl r10d, cl
    shl r11d, cl
    jmp .store
.shr1:
    sar r8d, 1
    sar r9d, 1
    sar r10d, 1
    sar r11d, 1
.store:
    mov [rdi + 0], r8d
    mov [rdi + 4], r9d
    mov [rdi + 8], r10d
    mov [rdi + 12], r11d
    ret

; Internal: h264_dequant_4x4(rdi=blk_i32_16, esi=qp, edx=start_idx)
h264_dequant_4x4:
    push rbx
    mov r8d, edx                ; start_idx (0 or 1)
    mov eax, esi
    xor edx, edx
    mov ecx, 6
    div ecx                     ; eax = qp_per, edx = qp_rem
    mov ecx, eax                ; shift = qp_per
    lea r9, [rel h264_level_scale]
    imul edx, 3
    add r9, rdx                 ; &v[qp_rem][0]
    lea r10, [rel h264_deq_pos_type]
.loop:
    cmp r8d, 16
    jae .done
    mov eax, [rdi + r8*4]
    test eax, eax
    jz .next
    movzx ebx, byte [r10 + r8]
    movzx ebx, byte [r9 + rbx]
    imul eax, ebx
    shl eax, cl
    mov [rdi + r8*4], eax
.next:
    inc r8d
    jmp .loop
.done:
    pop rbx
    ret

; Internal: h264_idct4x4_add(rdi=coeffs_i32_16, rsi=dst_ptr, edx=stride)
; Exact ITU-T H.264 integer 4x4 inverse DCT + residual add + [0,255] clamp.
h264_idct4x4_add:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; tmp[16] (64 B) + align

    movsxd rbx, edx             ; stride
    ; Horizontal pass: rows r = 0..3
    xor ecx, ecx
.h_loop:
    cmp ecx, 4
    jae .v_init
    mov eax, ecx
    shl eax, 4
    mov r8d,  [rdi + rax + 0]
    mov r9d,  [rdi + rax + 4]
    mov r10d, [rdi + rax + 8]
    mov r11d, [rdi + rax + 12]

    lea r12d, [r8d + r10d]      ; e0 = d0 + d2
    mov r13d, r8d
    sub r13d, r10d              ; e1 = d0 - d2
    mov r14d, r9d
    sar r14d, 1
    sub r14d, r11d              ; e2 = (d1 >> 1) - d3
    mov r15d, r11d
    sar r15d, 1
    add r15d, r9d               ; e3 = d1 + (d3 >> 1)

    lea edx, [r12d + r15d]
    mov [rsp + rax + 0], edx
    lea edx, [r13d + r14d]
    mov [rsp + rax + 4], edx
    mov edx, r13d
    sub edx, r14d
    mov [rsp + rax + 8], edx
    mov edx, r12d
    sub edx, r15d
    mov [rsp + rax + 12], edx
    inc ecx
    jmp .h_loop

.v_init:
    ; Vertical pass: cols c = 0..3 -> add to dst_ptr[r*stride + c]
    xor ecx, ecx
.v_loop:
    cmp ecx, 4
    jae .done
    mov r8d,  [rsp + rcx*4 + 0]
    mov r9d,  [rsp + rcx*4 + 16]
    mov r10d, [rsp + rcx*4 + 32]
    mov r11d, [rsp + rcx*4 + 48]

    lea r12d, [r8d + r10d]      ; g0
    mov r13d, r8d
    sub r13d, r10d              ; g1
    mov r14d, r9d
    sar r14d, 1
    sub r14d, r11d              ; g2
    mov r15d, r11d
    sar r15d, 1
    add r15d, r9d               ; g3

    ; Row 0: (g0 + g3 + 32) >> 6
    lea eax, [r12d + r15d + 32]
    sar eax, 6
    movzx edx, byte [rsi + rcx]
    add eax, edx
    test eax, eax
    jns .c0h
    xor eax, eax
.c0h:
    cmp eax, 255
    jle .c0s
    mov eax, 255
.c0s:
    mov [rsi + rcx], al

    ; Row 1: (g1 + g2 + 32) >> 6
    lea eax, [r13d + r14d + 32]
    sar eax, 6
    lea r8, [rsi + rbx]
    movzx edx, byte [r8 + rcx]
    add eax, edx
    test eax, eax
    jns .c1h
    xor eax, eax
.c1h:
    cmp eax, 255
    jle .c1s
    mov eax, 255
.c1s:
    mov [r8 + rcx], al

    ; Row 2: (g1 - g2 + 32) >> 6
    mov eax, r13d
    sub eax, r14d
    add eax, 32
    sar eax, 6
    add r8, rbx
    movzx edx, byte [r8 + rcx]
    add eax, edx
    test eax, eax
    jns .c2h
    xor eax, eax
.c2h:
    cmp eax, 255
    jle .c2s
    mov eax, 255
.c2s:
    mov [r8 + rcx], al

    ; Row 3: (g0 - g3 + 32) >> 6
    mov eax, r12d
    sub eax, r15d
    add eax, 32
    sar eax, 6
    add r8, rbx
    movzx edx, byte [r8 + rcx]
    add eax, edx
    test eax, eax
    jns .c3h
    xor eax, eax
.c3h:
    cmp eax, 255
    jle .c3s
    mov eax, 255
.c3s:
    mov [r8 + rcx], al

    inc ecx
    jmp .v_loop

.done:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; CAVLC Residual Block Decoder (ITU-T H.264 Section 9.2)
; h264_cavlc_block(rdi=ctx, esi=nC, edx=max_coeff, ecx=start_idx, r8=out_i32_16)
; -> eax = total_coeff (0..max_coeff)
; Zeroes out_i32_16[start_idx .. start_idx+max_coeff-1] (or 0..3 for ChromaDC).
; ============================================================================
h264_cavlc_block:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    ; [rsp + 0]  = out_i32_16 (qword)
    ; [rsp + 8]  = max_coeff (dword: 4, 15, or 16)
    ; [rsp + 12] = start_idx (dword: 0 or 1)
    ; [rsp + 16] = total_coeff (dword)
    ; [rsp + 20] = trailing_ones (dword)
    ; [rsp + 24] = suffix_len (dword)
    ; [rsp + 28] = zeros_left (dword)
    ; [rsp + 32] = nC (dword)

    mov rbx, rdi
    mov [rsp + 0], r8
    mov [rsp + 8], edx
    mov [rsp + 12], ecx
    mov [rsp + 32], esi

    ; Zero destination coefficients safely
    cmp edx, 4
    je .zero4
    mov eax, ecx
.z_loop:
    cmp eax, 16
    jae .z_done
    mov dword [r8 + rax*4], 0
    inc eax
    jmp .z_loop
.zero4:
    mov qword [r8], 0
    mov qword [r8 + 8], 0
.z_done:

    cmp dword [rbx + H_BS_EOF], 0
    jne .ret0

    ; 1. Decode coeff_token based on nC
    cmp esi, -1
    je .ct_dc
    cmp esi, 2
    jl .ct_t0
    cmp esi, 4
    jl .ct_t1
    cmp esi, 8
    jl .ct_t2
    ; nC >= 8: 6-bit fixed-length code
    mov rdi, rbx
    mov esi, 6
    call bs_read_bits
    cmp eax, 3
    je .ret0                    ; 000011 -> tc=0, t1=0
    mov ecx, eax
    shr eax, 2
    inc eax                     ; tc = (code >> 2) + 1
    and ecx, 3                  ; t1 = code & 3
    jmp .got_ct

.ct_dc:
    lea rsi, [rel cavlc_ct_dc]
    mov edx, 14
    jmp .ct_vlc
.ct_t0:
    lea rsi, [rel cavlc_ct0]
    mov edx, 62
    jmp .ct_vlc
.ct_t1:
    lea rsi, [rel cavlc_ct1]
    mov edx, 62
    jmp .ct_vlc
.ct_t2:
    lea rsi, [rel cavlc_ct2]
    mov edx, 62
.ct_vlc:
    mov rdi, rbx
    call bs_decode_vlc
    test eax, eax
    js .ret0
    mov ecx, eax
    and ecx, 3                  ; t1
    shr eax, 2                  ; tc

.got_ct:
    test eax, eax
    jz .ret0
    cmp eax, [rsp + 8]
    jbe .tc_ok
    mov eax, [rsp + 8]
.tc_ok:
    cmp ecx, eax
    jbe .t1_ok
    mov ecx, eax
.t1_ok:
    mov [rsp + 16], eax         ; total_coeff
    mov [rsp + 20], ecx         ; trailing_ones

    ; 2. Decode trailing_ones sign flags
    xor r12d, r12d              ; i = 0
.t1_loop:
    cmp r12d, [rsp + 20]
    jae .levels_init
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits
    mov edx, 1
    test eax, eax
    jz .t1_pos
    mov edx, -1
.t1_pos:
    mov [rbx + H_LEVEL_TMP + r12*4], edx
    inc r12d
    jmp .t1_loop

.levels_init:
    ; suffixLength = (tc > 10 && t1 < 3) ? 1 : 0
    xor eax, eax
    cmp dword [rsp + 16], 10
    jle .sl_set
    cmp dword [rsp + 20], 3
    jge .sl_set
    mov eax, 1
.sl_set:
    mov [rsp + 24], eax         ; suffixLength
    mov r12d, [rsp + 20]        ; i = trailing_ones

.lvl_loop:
    cmp r12d, [rsp + 16]
    jae .tz_stage
    cmp dword [rbx + H_BS_EOF], 0
    jne .ret0

    ; level_prefix = count leading zeros before '1'
    xor r13d, r13d
.lp_loop:
    cmp r13d, 30
    jae .lp_done
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits
    test eax, eax
    jnz .lp_done
    inc r13d
    cmp dword [rbx + H_BS_EOF], 0
    je .lp_loop
.lp_done:
    ; Determine levelSuffixSize
    mov r14d, [rsp + 24]        ; suffixLength
    mov r15d, r14d              ; levelSuffixSize = suffixLength
    cmp r13d, 14
    jne .chk_lp15
    test r14d, r14d
    jnz .read_lsuf
    mov r15d, 4
    jmp .read_lsuf
.chk_lp15:
    cmp r13d, 15
    jb .read_lsuf
    lea r15d, [r13d - 3]
.read_lsuf:
    xor eax, eax
    test r15d, r15d
    jle .got_lsuf
    mov rdi, rbx
    mov esi, r15d
    call bs_read_bits
.got_lsuf:
    ; levelCode = (min(15, lp) << suffixLength) + level_suffix
    mov edx, r13d
    cmp edx, 15
    jbe .lp_min
    mov edx, 15
.lp_min:
    mov ecx, r14d
    shl edx, cl
    add edx, eax
    ; if lp >= 15 && suffixLength == 0: levelCode += 15
    cmp r13d, 15
    jb .chk_lp16
    test r14d, r14d
    jnz .chk_lp16
    add edx, 15
.chk_lp16:
    ; if lp >= 16: levelCode += (1 << (lp - 3)) - 4096
    cmp r13d, 16
    jb .chk_first_lvl
    mov eax, 1
    lea ecx, [r13d - 3]
    shl eax, cl
    sub eax, 4096
    add edx, eax
.chk_first_lvl:
    ; if i == t1 && t1 < 3: levelCode += 2
    cmp r12d, [rsp + 20]
    jne .sign_lvl
    cmp dword [rsp + 20], 3
    jge .sign_lvl
    add edx, 2
.sign_lvl:
    test edx, 1
    jnz .lvl_neg
    add edx, 2
    sar edx, 1
    jmp .store_lvl
.lvl_neg:
    neg edx
    dec edx
    sar edx, 1
.store_lvl:
    mov [rbx + H_LEVEL_TMP + r12*4], edx
    ; Update suffixLength
    test r14d, r14d
    jnz .upd_sl
    mov r14d, 1
.upd_sl:
    ; abs(level) > (3 << (suffixLength - 1)) && suffixLength < 6
    mov eax, edx
    test eax, eax
    jns .abs_ok
    neg eax
.abs_ok:
    mov ecx, r14d
    dec ecx
    mov edx, 3
    shl edx, cl
    cmp eax, edx
    jle .sl_keep
    cmp r14d, 6
    jae .sl_keep
    inc r14d
.sl_keep:
    mov [rsp + 24], r14d
    inc r12d
    jmp .lvl_loop

    ; 3. Decode total_zeros
.tz_stage:
    mov eax, [rsp + 16]         ; total_coeff
    cmp eax, [rsp + 8]          ; tc < max_coeff?
    jae .tz_zero
    cmp dword [rsp + 8], 4
    je .tz_chromadc
    ; 4x4 table indexed by tc - 1 (0..14)
    dec eax
    lea r8, [rel cavlc_tz4_off]
    movzx ecx, word [r8 + rax*2]
    lea r9, [rel cavlc_tz4_cnt]
    movzx edx, byte [r9 + rax]
    lea rsi, [rel cavlc_tz4_data]
    lea rsi, [rsi + rcx*4]
    mov rdi, rbx
    call bs_decode_vlc
    test eax, eax
    js .tz_zero
    jmp .got_tz

.tz_chromadc:
    dec eax
    lea r8, [rel cavlc_tzdc_off]
    movzx ecx, byte [r8 + rax]
    lea r9, [rel cavlc_tzdc_cnt]
    movzx edx, byte [r9 + rax]
    lea rsi, [rel cavlc_tzdc_data]
    lea rsi, [rsi + rcx*4]
    mov rdi, rbx
    call bs_decode_vlc
    test eax, eax
    js .tz_zero
    jmp .got_tz

.tz_zero:
    xor eax, eax
.got_tz:
    mov [rsp + 28], eax         ; zerosLeft

    ; 4. Decode run_before for i = 0 .. total_coeff - 2
    xor r12d, r12d
    mov r13d, [rsp + 16]
    dec r13d                    ; tc - 1
.rb_loop:
    cmp r12d, r13d
    jae .rb_last
    mov eax, [rsp + 28]         ; zerosLeft
    test eax, eax
    jle .rb_z
    cmp eax, 7
    jbe .rb_idx
    mov eax, 7
.rb_idx:
    dec eax                     ; 0..6
    lea r8, [rel cavlc_rb_off]
    movzx ecx, byte [r8 + rax]
    lea r9, [rel cavlc_rb_cnt]
    movzx edx, byte [r9 + rax]
    lea rsi, [rel cavlc_rb_data]
    lea rsi, [rsi + rcx*4]
    mov rdi, rbx
    call bs_decode_vlc
    test eax, eax
    js .rb_z
    mov [rbx + H_RUN_TMP + r12*4], eax
    sub [rsp + 28], eax
    cmp dword [rsp + 28], 0
    jge .rb_next
    mov dword [rsp + 28], 0
    jmp .rb_next
.rb_z:
    mov dword [rbx + H_RUN_TMP + r12*4], 0
.rb_next:
    inc r12d
    jmp .rb_loop

.rb_last:
    mov eax, [rsp + 28]
    mov [rbx + H_RUN_TMP + r13*4], eax

    ; 5. Scatter levels into out_i32_16 in reverse scan order
    mov r8, [rsp + 0]           ; out_i32_16
    mov r12d, r13d              ; i = tc - 1 down to 0
    mov r14d, -1                ; coeffNum = -1
    mov r15d, [rsp + 12]        ; start_idx
    lea r9, [rel h264_zigzag4]
.place_loop:
    test r12d, r12d
    js .done
    mov eax, [rbx + H_RUN_TMP + r12*4]
    add r14d, eax
    inc r14d
    cmp r14d, [rsp + 8]
    jae .done                   ; bounds guard
    mov edx, [rbx + H_LEVEL_TMP + r12*4]
    cmp dword [rsp + 8], 4
    je .place_dc2
    lea ecx, [r14d + r15d]
    cmp ecx, 16
    jae .done
    movzx ecx, byte [r9 + rcx]
    mov [r8 + rcx*4], edx
    jmp .place_next
.place_dc2:
    mov [r8 + r14*4], edx
.place_next:
    dec r12d
    jmp .place_loop

.done:
    mov eax, [rsp + 16]
    jmp .epilogue
.ret0:
    xor eax, eax
.epilogue:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Intra Prediction (ITU-T H.264 Section 8.3)
; ============================================================================

; Internal: h264_pred_16x16(rdi=dst_y, esi=stride, edx=mode, ecx=avail_mask)
; avail_mask: bit0=left, bit1=top, bit3=top_left
h264_pred_16x16:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; dst
    movsxd r12, esi             ; stride
    cmp edx, 0
    je .m_v
    cmp edx, 1
    je .m_h
    cmp edx, 2
    je .m_dc
    cmp edx, 3
    je .m_plane
    jmp .m_dc

.m_v:
    test ecx, 2
    jz .fill_128
    mov r8, rbx
    sub r8, r12                 ; top row
    movdqu xmm0, [r8]
    xor r9d, r9d
.v_loop:
    cmp r9d, 16
    jae .done
    movdqu [rbx], xmm0
    add rbx, r12
    inc r9d
    jmp .v_loop

.m_h:
    test ecx, 1
    jz .fill_128
    xor r9d, r9d
.h_loop:
    cmp r9d, 16
    jae .done
    movzx eax, byte [rbx - 1]
    movd xmm0, eax
    punpcklbw xmm0, xmm0
    punpcklwd xmm0, xmm0
    pshufd xmm0, xmm0, 0
    movdqu [rbx], xmm0
    add rbx, r12
    inc r9d
    jmp .h_loop

.m_dc:
    xor r13d, r13d              ; sum
    xor r14d, r14d              ; cnt_flags (bit0=L, bit1=T)
    test ecx, 2
    jz .dc_left
    or r14d, 2
    mov r8, rbx
    sub r8, r12
    xor r9d, r9d
.dc_t:
    cmp r9d, 16
    jae .dc_left
    movzx eax, byte [r8 + r9]
    add r13d, eax
    inc r9d
    jmp .dc_t
.dc_left:
    test ecx, 1
    jz .dc_calc
    or r14d, 1
    mov r8, rbx
    xor r9d, r9d
.dc_l:
    cmp r9d, 16
    jae .dc_calc
    movzx eax, byte [r8 - 1]
    add r13d, eax
    add r8, r12
    inc r9d
    jmp .dc_l
.dc_calc:
    cmp r14d, 3
    je .dc_both
    test r14d, r14d
    jz .fill_128
    lea eax, [r13d + 8]
    shr eax, 4
    jmp .fill_val
.dc_both:
    lea eax, [r13d + 16]
    shr eax, 5
    jmp .fill_val
.fill_128:
    mov eax, 128
.fill_val:
    movd xmm0, eax
    punpcklbw xmm0, xmm0
    punpcklwd xmm0, xmm0
    pshufd xmm0, xmm0, 0
    xor r9d, r9d
.fv_loop:
    cmp r9d, 16
    jae .done
    movdqu [rbx], xmm0
    add rbx, r12
    inc r9d
    jmp .fv_loop

.m_plane:
    mov eax, ecx
    and eax, 3
    cmp eax, 3
    jne .m_dc
    ; H = sum_{x=0..7} (x+1)*(T[8+x] - T[6-x])
    mov r8, rbx
    sub r8, r12                 ; top row
    xor r13d, r13d              ; H
    xor r9d, r9d
.pl_h:
    cmp r9d, 8
    jae .pl_v_init
    movzx eax, byte [r8 + r9 + 8]
    mov r10, 6
    sub r10, r9
    movzx edx, byte [r8 + r10]  ; note: when r9=7, r10=-1 -> TL!
    sub eax, edx
    lea r11d, [r9d + 1]
    imul eax, r11d
    add r13d, eax
    inc r9d
    jmp .pl_h
.pl_v_init:
    ; V = sum_{y=0..7} (y+1)*(L[8+y] - L[6-y])
    xor r14d, r14d              ; V
    xor r9d, r9d
.pl_v:
    cmp r9d, 8
    jae .pl_fill
    lea rax, [r9 + 8]
    imul rax, r12
    movzx eax, byte [rbx + rax - 1]
    mov r10, 6
    sub r10, r9                 ; -1 when r9=7 -> TL!
    imul r10, r12
    movzx edx, byte [rbx + r10 - 1]
    sub eax, edx
    lea r11d, [r9d + 1]
    imul eax, r11d
    add r14d, eax
    inc r9d
    jmp .pl_v
.pl_fill:
    ; a = 16*(T[15] + L[15]), b = (5*H + 32) >> 6, c = (5*V + 32) >> 6
    movzx eax, byte [r8 + 15]
    imul r10, r12, 15
    movzx edx, byte [rbx + r10 - 1]
    add eax, edx
    shl eax, 4
    mov r15d, eax               ; a
    imul r13d, 5
    add r13d, 32
    sar r13d, 6                 ; b
    imul r14d, 5
    add r14d, 32
    sar r14d, 6                 ; c

    xor r9d, r9d                ; y = 0..15
.pl_y:
    cmp r9d, 16
    jae .done
    ; base = a + c*(y-7) + 16
    lea r10d, [r9d - 7]
    imul r10d, r14d
    add r10d, r15d
    add r10d, 16
    xor r11d, r11d              ; x = 0..15
.pl_x:
    cmp r11d, 16
    jae .pl_yn
    lea eax, [r11d - 7]
    imul eax, r13d
    add eax, r10d
    sar eax, 5
    test eax, eax
    jns .pl_ch
    xor eax, eax
.pl_ch:
    cmp eax, 255
    jle .pl_st
    mov eax, 255
.pl_st:
    mov [rbx + r11], al
    inc r11d
    jmp .pl_x
.pl_yn:
    add rbx, r12
    inc r9d
    jmp .pl_y

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_pred_4x4(rdi=dst_4x4, esi=stride, edx=mode, ecx=avail_mask)
; avail_mask: bit0=L, bit1=T, bit2=TR, bit3=TL
h264_pred_4x4:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    ; Stack locals:
    ; [rsp + 0..7]   = T[0..7]
    ; [rsp + 8..11]  = L[0..3]
    ; [rsp + 12]     = TL (byte)
    ; [rsp + 16..24] = E[0..8] = [L3,L2,L1,L0,TL,T0,T1,T2,T3]
    ; [rsp + 25..33] = F[0..8] = [T3,T2,T1,T0,TL,L0,L1,L2,L3]

    mov rbx, rdi                ; dst
    movsxd r12, esi             ; stride
    mov r13d, edx               ; mode
    mov r14d, ecx               ; avail

    ; Fill T[0..7] (default 128)
    mov rax, 0x8080808080808080
    mov [rsp + 0], rax
    mov dword [rsp + 8], 0x80808080
    mov byte [rsp + 12], 128

    test r14d, 2
    jz .load_l
    mov r8, rbx
    sub r8, r12
    mov eax, [r8]
    mov [rsp + 0], eax
    test r14d, 4
    jz .rep_tr
    mov eax, [r8 + 4]
    mov [rsp + 4], eax
    jmp .load_l
.rep_tr:
    movzx eax, byte [rsp + 3]
    imul eax, 0x01010101
    mov [rsp + 4], eax

.load_l:
    test r14d, 1
    jz .load_tl
    mov r8, rbx
    mov al, [r8 - 1]
    mov [rsp + 8], al
    add r8, r12
    mov al, [r8 - 1]
    mov [rsp + 9], al
    add r8, r12
    mov al, [r8 - 1]
    mov [rsp + 10], al
    add r8, r12
    mov al, [r8 - 1]
    mov [rsp + 11], al

.load_tl:
    test r14d, 8
    jz .build_ef
    mov r8, rbx
    sub r8, r12
    mov al, [r8 - 1]
    mov [rsp + 12], al

.build_ef:
    ; E[0..8] = [L3,L2,L1,L0,TL,T0,T1,T2,T3]
    mov al, [rsp + 11]
    mov [rsp + 16], al
    mov al, [rsp + 10]
    mov [rsp + 17], al
    mov al, [rsp + 9]
    mov [rsp + 18], al
    mov al, [rsp + 8]
    mov [rsp + 19], al
    mov al, [rsp + 12]
    mov [rsp + 20], al
    mov eax, [rsp + 0]
    mov [rsp + 21], eax

    ; Dispatch mode 0..8
    cmp r13d, 0
    je .m0_v
    cmp r13d, 1
    je .m1_h
    cmp r13d, 2
    je .m2_dc
    cmp r13d, 3
    je .m3_ddl
    cmp r13d, 4
    je .m4_ddr
    cmp r13d, 5
    je .m5_vr
    cmp r13d, 6
    je .m6_hd
    cmp r13d, 7
    je .m7_vl
    cmp r13d, 8
    je .m8_hu
    jmp .m2_dc

.m0_v:
    mov eax, [rsp + 0]
    mov [rbx], eax
    lea r8, [rbx + r12]
    mov [r8], eax
    add r8, r12
    mov [r8], eax
    add r8, r12
    mov [r8], eax
    jmp .done

.m1_h:
    mov r8, rbx
    xor ecx, ecx
.m1_l:
    cmp ecx, 4
    jae .done
    movzx eax, byte [rsp + 8 + rcx]
    imul eax, 0x01010101
    mov [r8], eax
    add r8, r12
    inc ecx
    jmp .m1_l

.m2_dc:
    xor eax, eax
    mov ecx, r14d
    and ecx, 3
    test ecx, 2
    jz .dc_l
    movzx edx, byte [rsp + 0]
    add eax, edx
    movzx edx, byte [rsp + 1]
    add eax, edx
    movzx edx, byte [rsp + 2]
    add eax, edx
    movzx edx, byte [rsp + 3]
    add eax, edx
.dc_l:
    test ecx, 1
    jz .dc_div
    movzx edx, byte [rsp + 8]
    add eax, edx
    movzx edx, byte [rsp + 9]
    add eax, edx
    movzx edx, byte [rsp + 10]
    add eax, edx
    movzx edx, byte [rsp + 11]
    add eax, edx
.dc_div:
    cmp ecx, 3
    je .dc_8
    test ecx, ecx
    jz .dc_128
    add eax, 2
    shr eax, 2
    jmp .dc_fill
.dc_8:
    add eax, 4
    shr eax, 3
    jmp .dc_fill
.dc_128:
    mov eax, 128
.dc_fill:
    imul eax, 0x01010101
    mov [rbx], eax
    lea r8, [rbx + r12]
    mov [r8], eax
    add r8, r12
    mov [r8], eax
    add r8, r12
    mov [r8], eax
    jmp .done

.m3_ddl:
    mov r8, rbx
    xor r9d, r9d                ; y
.m3_y:
    cmp r9d, 4
    jae .done
    xor r10d, r10d              ; x
.m3_x:
    cmp r10d, 4
    jae .m3_yn
    lea ecx, [r9d + r10d]
    cmp ecx, 6
    je .m3_last
    movzx eax, byte [rsp + rcx]
    movzx edx, byte [rsp + rcx + 1]
    shl edx, 1
    add eax, edx
    movzx edx, byte [rsp + rcx + 2]
    lea eax, [eax + edx + 2]
    shr eax, 2
    jmp .m3_st
.m3_last:
    movzx eax, byte [rsp + 6]
    movzx edx, byte [rsp + 7]
    imul edx, 3
    lea eax, [eax + edx + 2]
    shr eax, 2
.m3_st:
    mov [r8 + r10], al
    inc r10d
    jmp .m3_x
.m3_yn:
    add r8, r12
    inc r9d
    jmp .m3_y

.m4_ddr:
    mov r8, rbx
    xor r9d, r9d
.m4_y:
    cmp r9d, 4
    jae .done
    xor r10d, r10d
.m4_x:
    cmp r10d, 4
    jae .m4_yn
    lea ecx, [r10d + 4]
    sub ecx, r9d                ; idx = 4 + x - y
    movzx eax, byte [rsp + 16 + rcx - 1]
    movzx edx, byte [rsp + 16 + rcx]
    shl edx, 1
    add eax, edx
    movzx edx, byte [rsp + 16 + rcx + 1]
    lea eax, [eax + edx + 2]
    shr eax, 2
    mov [r8 + r10], al
    inc r10d
    jmp .m4_x
.m4_yn:
    add r8, r12
    inc r9d
    jmp .m4_y

.m5_vr:
    mov r8, rbx
    xor r9d, r9d
.m5_y:
    cmp r9d, 4
    jae .done
    xor r10d, r10d
.m5_x:
    cmp r10d, 4
    jae .m5_yn
    lea ecx, [r10d*2]
    sub ecx, r9d                ; zVR = 2*x - y
    test ecx, ecx
    js .m5_neg
    test ecx, 1
    jnz .m5_odd
    sar ecx, 1
    add ecx, 4
    movzx eax, byte [rsp + 16 + rcx]
    movzx edx, byte [rsp + 16 + rcx + 1]
    lea eax, [eax + edx + 1]
    shr eax, 1
    jmp .m5_st
.m5_odd:
    dec ecx
    sar ecx, 1
    add ecx, 4
    jmp .m5_3tap
.m5_neg:
    add ecx, 4
.m5_3tap:
    movzx eax, byte [rsp + 16 + rcx]
    movzx edx, byte [rsp + 16 + rcx + 1]
    shl edx, 1
    add eax, edx
    movzx edx, byte [rsp + 16 + rcx + 2]
    lea eax, [eax + edx + 2]
    shr eax, 2
.m5_st:
    mov [r8 + r10], al
    inc r10d
    jmp .m5_x
.m5_yn:
    add r8, r12
    inc r9d
    jmp .m5_y

.m6_hd:
    ; Build F[0..8] = [T3,T2,T1,T0,TL,L0,L1,L2,L3]
    mov al, [rsp + 3]
    mov [rsp + 25], al
    mov al, [rsp + 2]
    mov [rsp + 26], al
    mov al, [rsp + 1]
    mov [rsp + 27], al
    mov al, [rsp + 0]
    mov [rsp + 28], al
    mov al, [rsp + 12]
    mov [rsp + 29], al
    mov eax, [rsp + 8]
    mov [rsp + 30], eax

    mov r8, rbx
    xor r9d, r9d
.m6_y:
    cmp r9d, 4
    jae .done
    xor r10d, r10d
.m6_x:
    cmp r10d, 4
    jae .m6_yn
    lea ecx, [r9d*2]
    sub ecx, r10d               ; zHD = 2*y - x
    test ecx, ecx
    js .m6_neg
    test ecx, 1
    jnz .m6_odd
    sar ecx, 1
    add ecx, 4
    movzx eax, byte [rsp + 25 + rcx]
    movzx edx, byte [rsp + 25 + rcx + 1]
    lea eax, [eax + edx + 1]
    shr eax, 1
    jmp .m6_st
.m6_odd:
    dec ecx
    sar ecx, 1
    add ecx, 4
    jmp .m6_3tap
.m6_neg:
    add ecx, 4
.m6_3tap:
    movzx eax, byte [rsp + 25 + rcx]
    movzx edx, byte [rsp + 25 + rcx + 1]
    shl edx, 1
    add eax, edx
    movzx edx, byte [rsp + 25 + rcx + 2]
    lea eax, [eax + edx + 2]
    shr eax, 2
.m6_st:
    mov [r8 + r10], al
    inc r10d
    jmp .m6_x
.m6_yn:
    add r8, r12
    inc r9d
    jmp .m6_y

.m7_vl:
    mov r8, rbx
    xor r9d, r9d
.m7_y:
    cmp r9d, 4
    jae .done
    xor r10d, r10d
.m7_x:
    cmp r10d, 4
    jae .m7_yn
    mov ecx, r9d
    shr ecx, 1
    add ecx, r10d               ; k = x + (y >> 1)
    test r9d, 1
    jnz .m7_odd
    movzx eax, byte [rsp + rcx]
    movzx edx, byte [rsp + rcx + 1]
    lea eax, [eax + edx + 1]
    shr eax, 1
    jmp .m7_st
.m7_odd:
    movzx eax, byte [rsp + rcx]
    movzx edx, byte [rsp + rcx + 1]
    shl edx, 1
    add eax, edx
    movzx edx, byte [rsp + rcx + 2]
    lea eax, [eax + edx + 2]
    shr eax, 2
.m7_st:
    mov [r8 + r10], al
    inc r10d
    jmp .m7_x
.m7_yn:
    add r8, r12
    inc r9d
    jmp .m7_y

.m8_hu:
    mov r8, rbx
    xor r9d, r9d
.m8_y:
    cmp r9d, 4
    jae .done
    xor r10d, r10d
.m8_x:
    cmp r10d, 4
    jae .m8_yn
    lea ecx, [r10d + r9d*2]     ; zHU = x + 2*y
    cmp ecx, 5
    je .m8_5
    ja .m8_gt5
    mov edx, ecx
    shr ecx, 1
    test edx, 1
    jnz .m8_odd
    movzx eax, byte [rsp + 8 + rcx]
    movzx edx, byte [rsp + 8 + rcx + 1]
    lea eax, [eax + edx + 1]
    shr eax, 1
    jmp .m8_st
.m8_odd:
    movzx eax, byte [rsp + 8 + rcx]
    movzx edx, byte [rsp + 8 + rcx + 1]
    shl edx, 1
    add eax, edx
    movzx edx, byte [rsp + 8 + rcx + 2]
    lea eax, [eax + edx + 2]
    shr eax, 2
    jmp .m8_st
.m8_5:
    movzx eax, byte [rsp + 10]
    movzx edx, byte [rsp + 11]
    imul edx, 3
    lea eax, [eax + edx + 2]
    shr eax, 2
    jmp .m8_st
.m8_gt5:
    movzx eax, byte [rsp + 11]
.m8_st:
    mov [r8 + r10], al
    inc r10d
    jmp .m8_x
.m8_yn:
    add r8, r12
    inc r9d
    jmp .m8_y

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_pred_chroma8x8(rdi=dst_uv, esi=stride, edx=mode, ecx=avail_mask)
; Modes: 0=DC, 1=H, 2=V, 3=Plane
h264_pred_chroma8x8:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    movsxd r12, esi
    cmp edx, 0
    je .c_dc
    cmp edx, 1
    je .c_h
    cmp edx, 2
    je .c_v
    cmp edx, 3
    je .c_plane
    jmp .c_dc

.c_v:
    test ecx, 2
    jz .c_128
    mov r8, rbx
    sub r8, r12
    mov rax, [r8]
    xor r9d, r9d
.cv_l:
    cmp r9d, 8
    jae .done
    mov [rbx], rax
    add rbx, r12
    inc r9d
    jmp .cv_l

.c_h:
    test ecx, 1
    jz .c_128
    xor r9d, r9d
.ch_l:
    cmp r9d, 8
    jae .done
    movzx eax, byte [rbx - 1]
    mov rdx, 0x0101010101010101
    imul rax, rdx
    mov [rbx], rax
    add rbx, r12
    inc r9d
    jmp .ch_l

.c_128:
    mov rax, 0x8080808080808080
    xor r9d, r9d
.c128_l:
    cmp r9d, 8
    jae .done
    mov [rbx], rax
    add rbx, r12
    inc r9d
    jmp .c128_l

.c_dc:
    ; Compute 4 sums: sT0 (T[0..3]), sT1 (T[4..7]), sL0 (L[0..3]), sL1 (L[4..7])
    xor r8d, r8d                ; sT0
    xor r9d, r9d                ; sT1
    xor r10d, r10d              ; sL0
    xor r11d, r11d              ; sL1
    test ecx, 2
    jz .cdc_l
    mov r13, rbx
    sub r13, r12
    xor r14d, r14d
.cdc_t0:
    cmp r14d, 4
    jae .cdc_l
    movzx eax, byte [r13 + r14]
    add r8d, eax
    movzx eax, byte [r13 + r14 + 4]
    add r9d, eax
    inc r14d
    jmp .cdc_t0
.cdc_l:
    test ecx, 1
    jz .cdc_q
    mov r13, rbx
    xor r14d, r14d
.cdc_l0:
    cmp r14d, 4
    jae .cdc_l1_init
    movzx eax, byte [r13 - 1]
    add r10d, eax
    add r13, r12
    inc r14d
    jmp .cdc_l0
.cdc_l1_init:
    xor r14d, r14d
.cdc_l1:
    cmp r14d, 4
    jae .cdc_q
    movzx eax, byte [r13 - 1]
    add r11d, eax
    add r13, r12
    inc r14d
    jmp .cdc_l1

.cdc_q:
    ; Q00 -> r13d, Q10 -> r14d, Q01 -> r15d, Q11 -> eax
    mov edx, ecx
    and edx, 3
    cmp edx, 3
    je .cdc_both
    cmp edx, 2
    je .cdc_tonly
    cmp edx, 1
    je .cdc_lonly
    jmp .c_128

.cdc_both:
    lea r13d, [r8d + r10d + 4]
    shr r13d, 3
    lea r14d, [r9d + 2]
    shr r14d, 2
    lea r15d, [r11d + 2]
    shr r15d, 2
    lea eax, [r9d + r11d + 4]
    shr eax, 3
    jmp .cdc_fill
.cdc_tonly:
    lea r13d, [r8d + 2]
    shr r13d, 2
    lea r14d, [r9d + 2]
    shr r14d, 2
    mov r15d, r13d
    mov eax, r14d
    jmp .cdc_fill
.cdc_lonly:
    lea r13d, [r10d + 2]
    shr r13d, 2
    mov r14d, r13d
    lea r15d, [r11d + 2]
    shr r15d, 2
    mov eax, r15d

.cdc_fill:
    imul r13d, 0x01010101
    imul r14d, 0x01010101
    imul r15d, 0x01010101
    imul eax,  0x01010101
    xor ecx, ecx
.cdc_r0:
    cmp ecx, 4
    jae .cdc_r1_init
    mov [rbx], r13d
    mov [rbx + 4], r14d
    add rbx, r12
    inc ecx
    jmp .cdc_r0
.cdc_r1_init:
    xor ecx, ecx
.cdc_r1:
    cmp ecx, 4
    jae .done
    mov [rbx], r15d
    mov [rbx + 4], eax
    add rbx, r12
    inc ecx
    jmp .cdc_r1

.c_plane:
    mov eax, ecx
    and eax, 3
    cmp eax, 3
    jne .c_dc
    mov r8, rbx
    sub r8, r12                 ; top row
    xor r13d, r13d              ; H
    xor r9d, r9d
.cpl_h:
    cmp r9d, 4
    jae .cpl_v_init
    movzx eax, byte [r8 + r9 + 4]
    mov r10, 2
    sub r10, r9                 ; -1 when r9=3 -> TL!
    movzx edx, byte [r8 + r10]
    sub eax, edx
    lea r11d, [r9d + 1]
    imul eax, r11d
    add r13d, eax
    inc r9d
    jmp .cpl_h
.cpl_v_init:
    xor r14d, r14d              ; V
    xor r9d, r9d
.cpl_v:
    cmp r9d, 4
    jae .cpl_fill
    lea rax, [r9 + 4]
    imul rax, r12
    movzx eax, byte [rbx + rax - 1]
    mov r10, 2
    sub r10, r9
    imul r10, r12
    movzx edx, byte [rbx + r10 - 1]
    sub eax, edx
    lea r11d, [r9d + 1]
    imul eax, r11d
    add r14d, eax
    inc r9d
    jmp .cpl_v
.cpl_fill:
    movzx eax, byte [r8 + 7]
    imul r10, r12, 7
    movzx edx, byte [rbx + r10 - 1]
    add eax, edx
    shl eax, 4
    mov r15d, eax               ; a
    imul r13d, 17
    add r13d, 16
    sar r13d, 5                 ; b
    imul r14d, 17
    add r14d, 16
    sar r14d, 5                 ; c
    xor r9d, r9d
.cpl_y:
    cmp r9d, 8
    jae .done
    lea r10d, [r9d - 3]
    imul r10d, r14d
    add r10d, r15d
    add r10d, 16
    xor r11d, r11d
.cpl_x:
    cmp r11d, 8
    jae .cpl_yn
    lea eax, [r11d - 3]
    imul eax, r13d
    add eax, r10d
    sar eax, 5
    test eax, eax
    jns .cpl_ch
    xor eax, eax
.cpl_ch:
    cmp eax, 255
    jle .cpl_st
    mov eax, 255
.cpl_st:
    mov [rbx + r11], al
    inc r11d
    jmp .cpl_x
.cpl_yn:
    add rbx, r12
    inc r9d
    jmp .cpl_y

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Neighbor Lookups (nC, i4_mode, MV)
; ============================================================================

; Internal: h264_get_nc_y(rdi=ctx, esi=bx, edx=by) -> eax (nC)
h264_get_nc_y:
    push rbx
    mov rbx, rdi
    mov r8, [rbx + H_CUR_MB_PTR]
    mov r9d, [rbx + H_MB_AVAIL]
    xor r10d, r10d              ; nA
    xor r11d, r11d              ; nB
    xor ecx, ecx                ; flags: bit0=hasA, bit1=hasB

    ; Left neighbor A: (bx-1, by)
    test esi, esi
    jnz .a_cur
    test r9d, 1
    jz .chk_b
    lea rax, [r8 - MBI_SIZE]
    mov r10d, edx
    shl r10d, 2
    add r10d, 3
    movzx r10d, byte [rax + MBI_NZ_Y + r10]
    or ecx, 1
    jmp .chk_b
.a_cur:
    mov r10d, edx
    shl r10d, 2
    lea r10d, [r10d + esi - 1]
    movzx r10d, byte [r8 + MBI_NZ_Y + r10]
    or ecx, 1

.chk_b:
    ; Top neighbor B: (bx, by-1)
    test edx, edx
    jnz .b_cur
    test r9d, 2
    jz .calc
    mov eax, [rbx + H_MB_W]
    shl rax, MBI_SHIFT
    mov rdi, r8
    sub rdi, rax
    movzx r11d, byte [rdi + MBI_NZ_Y + 12 + rsi]
    or ecx, 2
    jmp .calc
.b_cur:
    lea eax, [edx - 1]
    shl eax, 2
    add eax, esi
    movzx r11d, byte [r8 + MBI_NZ_Y + rax]
    or ecx, 2

.calc:
    cmp ecx, 3
    je .both
    cmp ecx, 1
    je .only_a
    cmp ecx, 2
    je .only_b
    xor eax, eax
    pop rbx
    ret
.both:
    lea eax, [r10d + r11d + 1]
    shr eax, 1
    pop rbx
    ret
.only_a:
    mov eax, r10d
    pop rbx
    ret
.only_b:
    mov eax, r11d
    pop rbx
    ret

; Internal: h264_get_nc_uv(rdi=ctx, esi=cx(0..1), edx=cy(0..1), ecx=plane_off(0=Cb, 4=Cr)) -> eax (nC)
h264_get_nc_uv:
    push rbx
    mov rbx, rdi
    mov r8, [rbx + H_CUR_MB_PTR]
    mov r9d, [rbx + H_MB_AVAIL]
    xor r10d, r10d              ; nA
    xor r11d, r11d              ; nB
    xor eax, eax                ; flags

    ; Left A
    test esi, esi
    jnz .a_cur
    test r9d, 1
    jz .chk_b
    lea rdi, [r8 - MBI_SIZE]
    lea r10d, [edx*2 + 1]
    add r10d, ecx
    movzx r10d, byte [rdi + MBI_NZ_UV + r10]
    or eax, 1
    jmp .chk_b
.a_cur:
    lea r10d, [edx*2]
    add r10d, ecx
    movzx r10d, byte [r8 + MBI_NZ_UV + r10]
    or eax, 1

.chk_b:
    ; Top B
    test edx, edx
    jnz .b_cur
    test r9d, 2
    jz .calc
    mov r11d, [rbx + H_MB_W]
    shl r11, MBI_SHIFT
    mov rdi, r8
    sub rdi, r11
    lea r11d, [esi + 2]
    add r11d, ecx
    movzx r11d, byte [rdi + MBI_NZ_UV + r11]
    or eax, 2
    jmp .calc
.b_cur:
    lea r11d, [esi + ecx]
    movzx r11d, byte [r8 + MBI_NZ_UV + r11]
    or eax, 2

.calc:
    cmp eax, 3
    je .both
    cmp eax, 1
    je .only_a
    cmp eax, 2
    je .only_b
    xor eax, eax
    pop rbx
    ret
.both:
    lea eax, [r10d + r11d + 1]
    shr eax, 1
    pop rbx
    ret
.only_a:
    mov eax, r10d
    pop rbx
    ret
.only_b:
    mov eax, r11d
    pop rbx
    ret

; Internal: h264_get_i4_pred_mode(rdi=ctx, esi=bx, edx=by) -> eax (mostProbableMode 0..8)
h264_get_i4_pred_mode:
    mov r8, [rdi + H_CUR_MB_PTR]
    mov r9d, [rdi + H_MB_AVAIL]
    ; If either A or B unavailable -> return 2 (DC)
    ; Left A
    test esi, esi
    jnz .a_cur
    test r9d, 1
    jz .ret_dc
    lea rax, [r8 - MBI_SIZE]
    cmp dword [rdi + H_CONSTRAINED_INTRA], 0
    je .a_ok
    cmp byte [rax + MBI_IS_INTRA], 0
    je .ret_dc
.a_ok:
    mov r10d, edx
    shl r10d, 2
    add r10d, 3
    movzx r10d, byte [rax + MBI_I4_MODE + r10]
    jmp .chk_b
.a_cur:
    mov r10d, edx
    shl r10d, 2
    lea r10d, [r10d + esi - 1]
    movzx r10d, byte [r8 + MBI_I4_MODE + r10]

.chk_b:
    test edx, edx
    jnz .b_cur
    test r9d, 2
    jz .ret_dc
    mov eax, [rdi + H_MB_W]
    shl rax, MBI_SHIFT
    mov rcx, r8
    sub rcx, rax
    cmp dword [rdi + H_CONSTRAINED_INTRA], 0
    je .b_ok
    cmp byte [rcx + MBI_IS_INTRA], 0
    je .ret_dc
.b_ok:
    movzx r11d, byte [rcx + MBI_I4_MODE + 12 + rsi]
    jmp .min_ab
.b_cur:
    lea eax, [edx - 1]
    shl eax, 2
    add eax, esi
    movzx r11d, byte [r8 + MBI_I4_MODE + rax]

.min_ab:
    mov eax, r10d
    cmp eax, r11d
    jle .done
    mov eax, r11d
.done:
    ret
.ret_dc:
    mov eax, 2
    ret

; Internal: h264_get_nb_mv(rdi=ctx, esi=nb_bx, edx=nb_by)
; -> eax = packed mv (lo16=mvx, hi16=mvy), edx = ref_idx (-1 if intra/unavail), ecx = avail (0/1)
; nb_bx in -1..4, nb_by in -1..3
h264_get_nb_mv:
    mov r8, [rdi + H_CUR_MB_PTR]
    mov r9d, [rdi + H_MB_AVAIL]
    ; Determine target MB and subblock (sbx, sby)
    test edx, edx
    js .row_top
    test esi, esi
    js .col_left
    cmp esi, 4
    jae .unavail
    ; Inside current MB: must already be decoded (check H_MB_DECMASK / H_MB_DECMASK1)
    mov eax, edx
    shl eax, 2
    add eax, esi
    cmp dword [rdi + H_CUR_MV_LIST], 0
    jne .cur_l1
    bt dword [rdi + H_MB_DECMASK], eax
    jnc .unavail
    mov r10, r8
    jmp .fetch
.cur_l1:
    bt dword [rdi + H_MB_DECMASK1], eax
    jnc .unavail
    mov r10, r8
    jmp .fetch

.col_left:
    test r9d, 1
    jz .unavail
    lea r10, [r8 - MBI_SIZE]
    mov eax, edx
    shl eax, 2
    add eax, 3
    jmp .fetch

.row_top:
    mov r11d, [rdi + H_MB_W]
    shl r11, MBI_SHIFT
    test esi, esi
    js .top_left
    cmp esi, 4
    jae .top_right
    test r9d, 2
    jz .unavail
    mov r10, r8
    sub r10, r11
    lea eax, [esi + 12]
    jmp .fetch

.top_left:
    test r9d, 8
    jz .unavail
    mov r10, r8
    sub r10, r11
    sub r10, MBI_SIZE
    mov eax, 15
    jmp .fetch

.top_right:
    test r9d, 4
    jz .unavail
    mov r10, r8
    sub r10, r11
    add r10, MBI_SIZE
    mov eax, 12

.fetch:
    cmp dword [rdi + H_CUR_MV_LIST], 0
    jne .fetch_l1
    movsx edx, byte [r10 + MBI_REF + rax]
    mov eax, [r10 + MBI_MV + rax*4]
    mov ecx, 1
    ret
.fetch_l1:
    movsx edx, byte [r10 + MBI_REF1 + rax]
    mov eax, [r10 + MBI_MV1 + rax*4]
    mov ecx, 1
    ret

.unavail:
    xor eax, eax
    mov edx, -1
    xor ecx, ecx
    ret

; Internal: median3(edi=a, esi=b, edx=c) -> eax
h264_median3:
    cmp edi, esi
    jle .ab
    xchg edi, esi
.ab:
    cmp esi, edx
    jle .done
    mov esi, edx
    cmp edi, esi
    jle .done
    mov esi, edi
.done:
    mov eax, esi
    ret

; Internal: h264_predict_mv(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=cur_ref, r9d=dir_mode)
; dir_mode: 0=normal median, 1=16x8_top(B), 2=16x8_bot(A), 3=8x16_left(A), 4=8x16_right(C)
; -> eax = packed mvp (lo16=mvpx, hi16=mvpy)
h264_predict_mv:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    ; Locals:
    ; [rsp+0]  = mvA, [rsp+4]  = refA, [rsp+8]  = avA
    ; [rsp+12] = mvB, [rsp+16] = refB, [rsp+20] = avB
    ; [rsp+24] = mvC, [rsp+28] = refC, [rsp+32] = avC
    ; [rsp+36] = cur_ref, [rsp+40] = dir_mode

    mov rbx, rdi
    mov r12d, esi               ; bx
    mov r13d, edx               ; by
    mov r14d, ecx               ; bw
    mov [rsp + 36], r8d
    mov [rsp + 40], r9d

    ; Fetch A = (bx-1, by)
    mov rdi, rbx
    lea esi, [r12d - 1]
    mov edx, r13d
    call h264_get_nb_mv
    mov [rsp + 0], eax
    mov [rsp + 4], edx
    mov [rsp + 8], ecx

    ; Fetch B = (bx, by-1)
    mov rdi, rbx
    mov esi, r12d
    lea edx, [r13d - 1]
    call h264_get_nb_mv
    mov [rsp + 12], eax
    mov [rsp + 16], edx
    mov [rsp + 20], ecx

    ; Fetch C = (bx+bw, by-1); if unavailable, substitute D = (bx-1, by-1)
    mov rdi, rbx
    lea esi, [r12d + r14d]
    lea edx, [r13d - 1]
    call h264_get_nb_mv
    test ecx, ecx
    jnz .c_ok
    mov rdi, rbx
    lea esi, [r12d - 1]
    lea edx, [r13d - 1]
    call h264_get_nb_mv
.c_ok:
    mov [rsp + 24], eax
    mov [rsp + 28], edx
    mov [rsp + 32], ecx

    ; Directional overrides (Section 8.4.1.3.1)
    mov r15d, [rsp + 36]        ; cur_ref
    mov eax, [rsp + 40]         ; dir_mode
    cmp eax, 1
    je .dir_b
    cmp eax, 2
    je .dir_a
    cmp eax, 3
    je .dir_a
    cmp eax, 4
    je .dir_c
    jmp .median_rule

.dir_b:
    cmp dword [rsp + 20], 0
    je .median_rule
    cmp [rsp + 16], r15d
    jne .median_rule
    mov eax, [rsp + 12]
    jmp .done
.dir_a:
    cmp dword [rsp + 8], 0
    je .median_rule
    cmp [rsp + 4], r15d
    jne .median_rule
    mov eax, [rsp + 0]
    jmp .done
.dir_c:
    cmp dword [rsp + 32], 0
    je .median_rule
    cmp [rsp + 28], r15d
    jne .median_rule
    mov eax, [rsp + 24]
    jmp .done

.median_rule:
    ; If !avB && !avC && avA -> return mvA
    cmp dword [rsp + 20], 0
    jne .chk_ref_match
    cmp dword [rsp + 32], 0
    jne .chk_ref_match
    cmp dword [rsp + 8], 0
    je .chk_ref_match
    mov eax, [rsp + 0]
    jmp .done

.chk_ref_match:
    ; Count how many of A, B, C are available AND match cur_ref
    xor ecx, ecx                ; match_cnt
    xor edx, edx                ; matched_mv
    cmp dword [rsp + 8], 0
    je .m_b
    cmp [rsp + 4], r15d
    jne .m_b
    inc ecx
    mov edx, [rsp + 0]
.m_b:
    cmp dword [rsp + 20], 0
    je .m_c
    cmp [rsp + 16], r15d
    jne .m_c
    inc ecx
    mov edx, [rsp + 12]
.m_c:
    cmp dword [rsp + 32], 0
    je .m_chk
    cmp [rsp + 28], r15d
    jne .m_chk
    inc ecx
    mov edx, [rsp + 24]
.m_chk:
    cmp ecx, 1
    jne .do_median
    mov eax, edx
    jmp .done

.do_median:
    ; Median of X components
    movsx edi, word [rsp + 0]
    movsx esi, word [rsp + 12]
    movsx edx, word [rsp + 24]
    call h264_median3
    movzx r12d, ax              ; mvpx in low 16
    ; Median of Y components
    movsx edi, word [rsp + 2]
    movsx esi, word [rsp + 14]
    movsx edx, word [rsp + 26]
    call h264_median3
    shl eax, 16
    or eax, r12d

.done:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Motion Compensation (Quarter-Pel 6-Tap Luma & Eighth-Pel Bilinear Chroma)
; ============================================================================

; Internal: h264_mc_luma(rdi=ctx, rsi=ref_y, rdx=dst_y, ecx=dst_x, r8d=dst_y_coord,
;                        r9d=packed_wh [(ph<<8)|pw], [rsp+8]=packed_mv)
h264_mc_luma:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88
    ; Locals:
    ; [rsp+0]  = ref_y (q)
    ; [rsp+8]  = dst_y (q)
    ; [rsp+16] = pw (d), [rsp+20] = ph (d)
    ; [rsp+24] = ix (d), [rsp+28] = iy (d)
    ; [rsp+32] = fx (d), [rsp+36] = fy (d)
    ; [rsp+40] = pic_w (d), [rsp+44] = pic_h (d)
    ; [rsp+48] = y_stride (d)
    ; [rsp+52] = y (d), [rsp+56] = x (d)
    ; [rsp+60] = h_off (d), [rsp+64] = v_off (d)

    mov rbx, rdi
    mov [rsp + 0], rsi
    mov [rsp + 8], rdx
    mov eax, r9d
    and eax, 0xFF
    mov [rsp + 16], eax         ; pw
    mov eax, r9d
    shr eax, 8
    and eax, 0xFF
    mov [rsp + 20], eax         ; ph

    mov eax, [rbx + H_Y_STRIDE]
    mov [rsp + 48], eax
    mov [rsp + 40], eax         ; pic_w = mb_w * 16
    mov eax, [rbx + H_MB_H]
    shl eax, 4
    mov [rsp + 44], eax         ; pic_h = mb_h * 16

    ; Unpack MV (signed int16 mvx, int16 mvy) from [rbp + 16]
    movsx eax, word [rbp + 16]  ; mvx
    mov r10d, eax
    and r10d, 3
    mov [rsp + 32], r10d        ; fx
    sar eax, 2
    add eax, ecx
    mov [rsp + 24], eax         ; ix

    movsx eax, word [rbp + 18]  ; mvy
    mov r10d, eax
    and r10d, 3
    mov [rsp + 36], r10d        ; fy
    sar eax, 2
    add eax, r8d
    mov [rsp + 28], eax         ; iy

    ; 1. Extract edge-clamped (pw+5) x (ph+5) patch into ctx->H_MC_PATCH (stride 24)
    mov r12d, [rsp + 20]
    add r12d, 5                 ; patch_h
    mov r13d, [rsp + 16]
    add r13d, 5                 ; patch_w
    mov r14d, [rsp + 40]
    dec r14d                    ; max_x = pic_w - 1
    mov r15d, [rsp + 44]
    dec r15d                    ; max_y = pic_h - 1

    xor r8d, r8d                ; r = 0 .. patch_h - 1
.patch_r:
    cmp r8d, r12d
    jae .patch_done
    mov eax, [rsp + 28]         ; iy
    lea eax, [eax + r8d - 2]
    test eax, eax
    jns .py_hi
    xor eax, eax
.py_hi:
    cmp eax, r15d
    jle .py_ok
    mov eax, r15d
.py_ok:
    mov ecx, [rsp + 48]
    imul rax, rcx
    add rax, [rsp + 0]          ; ref_row ptr
    imul r10d, r8d, 24
    lea r11, [rbx + H_MC_PATCH + r10]

    xor r9d, r9d                ; c = 0 .. patch_w - 1
.patch_c:
    cmp r9d, r13d
    jae .patch_rn
    mov edx, [rsp + 24]         ; ix
    lea edx, [edx + r9d - 2]
    test edx, edx
    jns .px_hi
    xor edx, edx
.px_hi:
    cmp edx, r14d
    jle .px_ok
    mov edx, r14d
.px_ok:
    mov dl, [rax + rdx]
    mov [r11 + r9], dl
    inc r9d
    jmp .patch_c
.patch_rn:
    inc r8d
    jmp .patch_r

.patch_done:
    mov eax, [rsp + 32]         ; fx
    mov ecx, [rsp + 36]         ; fy
    or eax, ecx
    jnz .subpel

    ; Fast path: (fx=0, fy=0) full-pel copy
    mov r8, [rsp + 8]           ; dst
    movsxd r9, dword [rsp + 48] ; y_stride
    xor r10d, r10d              ; y
.fp_y:
    cmp r10d, [rsp + 20]
    jae .done
    lea eax, [r10d + 2]
    imul eax, 24
    lea r11, [rbx + H_MC_PATCH + rax + 2]
    xor r12d, r12d
.fp_x:
    cmp r12d, [rsp + 16]
    jae .fp_yn
    mov al, [r11 + r12]
    mov [r8 + r12], al
    inc r12d
    jmp .fp_x
.fp_yn:
    add r8, r9
    inc r10d
    jmp .fp_y

.subpel:
    ; Check if we need center half-pel j: (fx==2 && fy!=0) || (fy==2 && fx!=0)
    mov eax, [rsp + 32]         ; fx
    mov ecx, [rsp + 36]         ; fy
    test eax, eax
    jz .no_center
    test ecx, ecx
    jz .no_center
    cmp eax, 2
    je .need_center
    cmp ecx, 2
    jne .no_center

.need_center:
    ; Precompute unclipped H_raw for r = 0..ph+4, x = 0..pw-1 into ctx->H_MC_HORIZ[r*16+x]
    mov r12d, [rsp + 20]
    add r12d, 5
    xor r8d, r8d                ; r
.ch_r:
    cmp r8d, r12d
    jae .center_loop_init
    imul eax, r8d, 24
    lea r10, [rbx + H_MC_PATCH + rax]
    mov eax, r8d
    shl eax, 6                  ; r * 16 * 4
    lea r11, [rbx + H_MC_HORIZ + rax]
    xor r9d, r9d                ; x
.ch_x:
    cmp r9d, [rsp + 16]
    jae .ch_rn
    movzx eax, byte [r10 + r9 + 0]
    movzx edx, byte [r10 + r9 + 5]
    add eax, edx                ; p[-2] + p[3]
    movzx edx, byte [r10 + r9 + 1]
    movzx ecx, byte [r10 + r9 + 4]
    add edx, ecx
    imul edx, 5
    sub eax, edx                ; - 5*(p[-1] + p[2])
    movzx edx, byte [r10 + r9 + 2]
    movzx ecx, byte [r10 + r9 + 3]
    add edx, ecx
    imul edx, 20
    add eax, edx                ; + 20*(p[0] + p[1])
    mov [r11 + r9*4], eax
    inc r9d
    jmp .ch_x
.ch_rn:
    inc r8d
    jmp .ch_r

.center_loop_init:
    ; Produce pixels for (2,1),(2,2),(2,3),(1,2),(3,2)
    mov r14, [rsp + 8]          ; dst row ptr
    movsxd r15, dword [rsp + 48]
    xor r8d, r8d                ; y = 0..ph-1
.c_y:
    cmp r8d, [rsp + 20]
    jae .done
    xor r9d, r9d                ; x = 0..pw-1
.c_x:
    cmp r9d, [rsp + 16]
    jae .c_yn
    ; Compute j = clip((V6tap(H_MC_HORIZ[y..y+5][x]) + 512) >> 10)
    mov eax, r8d
    shl eax, 6
    lea rax, [rax + r9*4]
    lea r10, [rbx + H_MC_HORIZ + rax]
    mov eax, [r10 + 0]
    add eax, [r10 + 320]        ; r0 + r5
    mov edx, [r10 + 64]
    add edx, [r10 + 256]        ; r1 + r4
    imul edx, 5
    sub eax, edx
    mov edx, [r10 + 128]
    add edx, [r10 + 192]        ; r2 + r3
    imul edx, 20
    add eax, edx
    add eax, 512
    sar eax, 10
    test eax, eax
    jns .j_hi
    xor eax, eax
.j_hi:
    cmp eax, 255
    jle .j_ok
    mov eax, 255
.j_ok:
    mov r11d, eax               ; j

    ; If fx==2 && fy==2: store j directly
    cmp dword [rsp + 32], 2
    jne .c_avg_h
    cmp dword [rsp + 36], 2
    je .c_store_j
    ; fx==2, fy==1 or 3: average j with b(dy) where dy = (fy==3 ? 1 : 0)
    mov ecx, 128                ; row y+2 offset in H_MC_HORIZ (2*64)
    cmp dword [rsp + 36], 3
    jne .c_b_rd
    mov ecx, 192                ; row y+3 offset (3*64)
.c_b_rd:
    mov eax, [r10 + rcx]
    add eax, 16
    sar eax, 5
    test eax, eax
    jns .cb_hi
    xor eax, eax
.cb_hi:
    cmp eax, 255
    jle .cb_ok
    mov eax, 255
.cb_ok:
    lea eax, [eax + r11d + 1]
    shr eax, 1
    jmp .c_store_al

.c_avg_h:
    ; fy==2, fx==1 or 3: average j with h(dx) where dx = (fx==3 ? 1 : 0)
    lea ecx, [r9d + 2]
    cmp dword [rsp + 32], 3
    jne .ch_v
    inc ecx
.ch_v:
    imul eax, r8d, 24
    add eax, ecx
    lea r12, [rbx + H_MC_PATCH + rax]
    movzx eax, byte [r12 + 0]
    movzx edx, byte [r12 + 120] ; 5*24
    add eax, edx
    movzx edx, byte [r12 + 24]
    movzx ecx, byte [r12 + 96]  ; 4*24
    add edx, ecx
    imul edx, 5
    sub eax, edx
    movzx edx, byte [r12 + 48]
    movzx ecx, byte [r12 + 72]
    add edx, ecx
    imul edx, 20
    add eax, edx
    add eax, 16
    sar eax, 5
    test eax, eax
    jns .cv_hi
    xor eax, eax
.cv_hi:
    cmp eax, 255
    jle .cv_ok
    mov eax, 255
.cv_ok:
    lea eax, [eax + r11d + 1]
    shr eax, 1
    jmp .c_store_al

.c_store_j:
    mov eax, r11d
.c_store_al:
    mov [r14 + r9], al
    inc r9d
    jmp .c_x
.c_yn:
    add r14, r15
    inc r8d
    jmp .c_y

.no_center:
    ; Remaining 10 cases:
    ; fy==0 (fx=1,2,3), fx==0 (fy=1,2,3), or diagonal (fx in {1,3}, fy in {1,3})
    mov r14, [rsp + 8]
    movsxd r15, dword [rsp + 48]
    xor r8d, r8d                ; y = 0..ph-1
.nc_y:
    cmp r8d, [rsp + 20]
    jae .done
    xor r9d, r9d                ; x = 0..pw-1
.nc_x:
    cmp r9d, [rsp + 16]
    jae .nc_yn

    ; Compute b(dy) if fx != 0, where dy = (fy==3 ? 1 : 0)
    xor r11d, r11d
    cmp dword [rsp + 32], 0
    je .nc_only_v
    lea eax, [r8d + 2]
    cmp dword [rsp + 36], 3
    jne .nc_by
    inc eax
.nc_by:
    imul eax, 24
    add eax, r9d
    lea r10, [rbx + H_MC_PATCH + rax]
    movzx eax, byte [r10 + 0]
    movzx edx, byte [r10 + 5]
    add eax, edx
    movzx edx, byte [r10 + 1]
    movzx ecx, byte [r10 + 4]
    add edx, ecx
    imul edx, 5
    sub eax, edx
    movzx edx, byte [r10 + 2]
    movzx ecx, byte [r10 + 3]
    add edx, ecx
    imul edx, 20
    add eax, edx
    add eax, 16
    sar eax, 5
    test eax, eax
    jns .ncb_hi
    xor eax, eax
.ncb_hi:
    cmp eax, 255
    jle .ncb_ok
    mov eax, 255
.ncb_ok:
    mov r11d, eax               ; b

    cmp dword [rsp + 36], 0
    jne .nc_diag
    ; fy == 0: fx in {1,2,3}
    cmp dword [rsp + 32], 2
    je .nc_st_r11
    lea ecx, [r9d + 2]
    cmp dword [rsp + 32], 3
    jne .nc_fx1
    inc ecx
.nc_fx1:
    lea eax, [r8d + 2]
    imul eax, 24
    add eax, ecx
    movzx eax, byte [rbx + H_MC_PATCH + rax]
    lea eax, [eax + r11d + 1]
    shr eax, 1
    jmp .nc_st_al

.nc_diag:
    ; fx in {1,3}, fy in {1,3}: average b(dy) with h(dx) where dx = (fx==3 ? 1 : 0)
    lea ecx, [r9d + 2]
    cmp dword [rsp + 32], 3
    jne .nc_hv
    inc ecx
.nc_hv:
    imul eax, r8d, 24
    add eax, ecx
    lea r10, [rbx + H_MC_PATCH + rax]
    movzx eax, byte [r10 + 0]
    movzx edx, byte [r10 + 120]
    add eax, edx
    movzx edx, byte [r10 + 24]
    movzx ecx, byte [r10 + 96]
    add edx, ecx
    imul edx, 5
    sub eax, edx
    movzx edx, byte [r10 + 48]
    movzx ecx, byte [r10 + 72]
    add edx, ecx
    imul edx, 20
    add eax, edx
    add eax, 16
    sar eax, 5
    test eax, eax
    jns .ncd_hi
    xor eax, eax
.ncd_hi:
    cmp eax, 255
    jle .ncd_ok
    mov eax, 255
.ncd_ok:
    lea eax, [eax + r11d + 1]
    shr eax, 1
    jmp .nc_st_al

.nc_only_v:
    ; fx == 0, fy in {1,2,3}: compute h(0)
    imul eax, r8d, 24
    add eax, r9d
    lea r10, [rbx + H_MC_PATCH + rax + 2]
    movzx eax, byte [r10 + 0]
    movzx edx, byte [r10 + 120]
    add eax, edx
    movzx edx, byte [r10 + 24]
    movzx ecx, byte [r10 + 96]
    add edx, ecx
    imul edx, 5
    sub eax, edx
    movzx edx, byte [r10 + 48]
    movzx ecx, byte [r10 + 72]
    add edx, ecx
    imul edx, 20
    add eax, edx
    add eax, 16
    sar eax, 5
    test eax, eax
    jns .ncv_hi
    xor eax, eax
.ncv_hi:
    cmp eax, 255
    jle .ncv_ok
    mov eax, 255
.ncv_ok:
    cmp dword [rsp + 36], 2
    je .nc_st_al
    mov r11d, eax               ; h
    lea eax, [r8d + 2]
    cmp dword [rsp + 36], 3
    jne .nc_fy1
    inc eax
.nc_fy1:
    imul eax, 24
    add eax, r9d
    movzx eax, byte [rbx + H_MC_PATCH + rax + 2]
    lea eax, [eax + r11d + 1]
    shr eax, 1
    jmp .nc_st_al

.nc_st_r11:
    mov eax, r11d
.nc_st_al:
    mov [r14 + r9], al
    inc r9d
    jmp .nc_x
.nc_yn:
    add r14, r15
    inc r8d
    jmp .nc_y

.done:
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_mc_chroma(rdi=ctx, rsi=ref_c, rdx=dst_c, ecx=dst_cx, r8d=dst_cy,
;                          r9d=packed_cwh [(ch<<8)|cw], [rsp+8]=packed_mv)
h264_mc_chroma:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    ; [rsp+0]  = ref_c, [rsp+8] = dst_c
    ; [rsp+16] = cw, [rsp+20] = ch
    ; [rsp+24] = ix, [rsp+28] = iy
    ; [rsp+32] = w00, [rsp+36] = w10, [rsp+40] = w01, [rsp+44] = w11
    ; [rsp+48] = max_cx, [rsp+52] = max_cy, [rsp+56] = uv_stride

    mov rbx, rdi
    mov [rsp + 0], rsi
    mov [rsp + 8], rdx
    mov eax, r9d
    and eax, 0xFF
    mov [rsp + 16], eax         ; cw
    mov eax, r9d
    shr eax, 8
    and eax, 0xFF
    mov [rsp + 20], eax         ; ch

    mov eax, [rbx + H_UV_STRIDE]
    mov [rsp + 56], eax
    dec eax
    mov [rsp + 48], eax         ; max_cx
    mov eax, [rbx + H_MB_H]
    shl eax, 3
    dec eax
    mov [rsp + 52], eax         ; max_cy

    movsx eax, word [rbp + 16]  ; mvx (eighth-pel for chroma!)
    mov r10d, eax
    and r10d, 7                 ; dx
    sar eax, 3
    add eax, ecx
    mov [rsp + 24], eax         ; ix

    movsx eax, word [rbp + 18]  ; mvy
    mov r11d, eax
    and r11d, 7                 ; dy
    sar eax, 3
    add eax, r8d
    mov [rsp + 28], eax         ; iy

    mov eax, 8
    sub eax, r10d               ; 8 - dx
    mov edx, 8
    sub edx, r11d               ; 8 - dy
    mov ecx, eax
    imul ecx, edx
    mov [rsp + 32], ecx         ; w00 = (8-dx)*(8-dy)
    mov ecx, r10d
    imul ecx, edx
    mov [rsp + 36], ecx         ; w10 = dx*(8-dy)
    mov ecx, eax
    imul ecx, r11d
    mov [rsp + 40], ecx         ; w01 = (8-dx)*dy
    mov ecx, r10d
    imul ecx, r11d
    mov [rsp + 44], ecx         ; w11 = dx*dy

    mov r14, [rsp + 8]          ; dst row ptr
    movsxd r15, dword [rsp + 56] ; uv_stride
    xor r8d, r8d                ; y = 0..ch-1
.cy_loop:
    cmp r8d, [rsp + 20]
    jae .done
    ; Clamp y0 = iy + y, y1 = y0 + 1
    mov eax, [rsp + 28]
    add eax, r8d
    mov edx, eax
    inc edx
    test eax, eax
    jns .y0h
    xor eax, eax
.y0h:
    cmp eax, [rsp + 52]
    jle .y0ok
    mov eax, [rsp + 52]
.y0ok:
    test edx, edx
    jns .y1h
    xor edx, edx
.y1h:
    cmp edx, [rsp + 52]
    jle .y1ok
    mov edx, [rsp + 52]
.y1ok:
    imul rax, r15
    add rax, [rsp + 0]
    mov r10, rax                ; row0
    imul rdx, r15
    add rdx, [rsp + 0]
    mov r11, rdx                ; row1

    xor r9d, r9d                ; x = 0..cw-1
.cx_loop:
    cmp r9d, [rsp + 16]
    jae .cy_next
    mov eax, [rsp + 24]
    add eax, r9d
    mov edx, eax
    inc edx
    test eax, eax
    jns .x0h
    xor eax, eax
.x0h:
    cmp eax, [rsp + 48]
    jle .x0ok
    mov eax, [rsp + 48]
.x0ok:
    test edx, edx
    jns .x1h
    xor edx, edx
.x1h:
    cmp edx, [rsp + 48]
    jle .x1ok
    mov edx, [rsp + 48]
.x1ok:
    movzx r12d, byte [r10 + rax]
    imul r12d, [rsp + 32]
    movzx r13d, byte [r10 + rdx]
    imul r13d, [rsp + 36]
    add r12d, r13d
    movzx r13d, byte [r11 + rax]
    imul r13d, [rsp + 40]
    add r12d, r13d
    movzx r13d, byte [r11 + rdx]
    imul r13d, [rsp + 44]
    lea r12d, [r12d + r13d + 32]
    shr r12d, 6
    mov [r14 + r9], r12b
    inc r9d
    jmp .cx_loop
.cy_next:
    add r14, r15
    inc r8d
    jmp .cy_loop

.done:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_mc_partition(rdi=ctx, esi=bx(0..3), edx=by(0..3), ecx=bw(1,2,4),
;                             r8d=bh(1,2,4), r9d=ref_idx, [rsp+8]=packed_mv)
; Runs luma + Cb + Cr motion compensation for a partition inside current MB.
h264_mc_partition:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    ; [rsp+0]  = ref_base (q)
    ; [rsp+8]  = dst_x (d), [rsp+12] = dst_y (d)
    ; [rsp+16] = pw (d), [rsp+20] = ph (d)
    ; [rsp+24] = packed_mv (d)

    mov rbx, rdi
    mov eax, [rbp + 16]
    mov [rsp + 24], eax

    ; Resolve ref_idx via RefPicList0 or RefPicList1 -> DPB slot
    mov eax, r9d
    cmp eax, 0
    jge .r_lo
    xor eax, eax
.r_lo:
    cmp dword [rbx + H_CUR_MV_LIST], 0
    jne .r_l1
    cmp eax, [rbx + H_REF_L0_CNT]
    jb .r_ok0
    xor eax, eax
.r_ok0:
    mov eax, [rbx + H_REF_L0 + rax*4]
    jmp .r_dpb
.r_l1:
    cmp eax, [rbx + H_REF_L1_CNT]
    jb .r_ok1
    xor eax, eax
.r_ok1:
    mov eax, [rbx + H_REF_L1 + rax*4]
.r_dpb:
    mov [rsp + 28], r9d         ; save ref_idx for explicit weighted pred
    imul rax, DPB_SLOT_SIZE
    mov r10, [rbx + H_DPB_SLOTS + rax + DPB_BASE]
    test r10, r10
    jz .done
    mov [rsp + 0], r10

    ; dst_x = mb_x*16 + bx*4, dst_y = mb_y*16 + by*4
    mov r12d, [rbx + H_CUR_MB_X]
    shl r12d, 4
    lea r12d, [r12d + esi*4]
    mov [rsp + 8], r12d
    mov r13d, [rbx + H_CUR_MB_Y]
    shl r13d, 4
    lea r13d, [r13d + edx*4]
    mov [rsp + 12], r13d

    shl ecx, 2                  ; pw = bw * 4
    shl r8d, 2                  ; ph = bh * 4
    mov [rsp + 16], ecx
    mov [rsp + 20], r8d

    ; Luma dst = cur_y + dst_y*y_stride + dst_x
    mov eax, [rbx + H_Y_STRIDE]
    imul rax, r13
    add rax, r12
    add rax, [rbx + H_CUR_Y]

    mov r9d, r8d
    shl r9d, 8
    or r9d, ecx                 ; (ph << 8) | pw
    mov edi, [rsp + 24]
    push rdi                    ; packed_mv
    mov rdi, rbx
    mov rsi, [rsp + 0 + 8]      ; ref_y
    mov rdx, rax                ; dst_y
    mov ecx, r12d               ; dst_x
    mov r8d, r13d               ; dst_y_coord
    call h264_mc_luma
    add rsp, 8

    ; Chroma Cb: cx = dst_x>>1, cy = dst_y>>1, cw = pw>>1, ch = ph>>1
    mov r12d, [rsp + 8]
    shr r12d, 1
    mov r13d, [rsp + 12]
    shr r13d, 1
    mov ecx, [rsp + 16]
    shr ecx, 1
    mov r8d, [rsp + 20]
    shr r8d, 1
    mov r9d, r8d
    shl r9d, 8
    or r9d, ecx
    mov r14d, r9d               ; save packed_cwh

    mov eax, [rbx + H_UV_STRIDE]
    imul rax, r13
    add rax, r12
    mov r15, rax                ; uv_dst_off

    ; Cb
    mov edi, [rsp + 24]
    push rdi
    mov rdi, rbx
    mov rsi, [rsp + 0 + 8]
    add rsi, [rbx + H_U_OFF]
    mov rdx, [rbx + H_CUR_U]
    add rdx, r15
    mov ecx, r12d
    mov r8d, r13d
    mov r9d, r14d
    call h264_mc_chroma
    add rsp, 8

    ; Cr
    mov edi, [rsp + 24]
    push rdi
    mov rdi, rbx
    mov rsi, [rsp + 0 + 8]
    add rsi, [rbx + H_V_OFF]
    mov rdx, [rbx + H_CUR_V]
    add rdx, r15
    mov ecx, r12d
    mov r8d, r13d
    mov r9d, r14d
    call h264_mc_chroma
    add rsp, 8

    ; Apply explicit P-slice weighted prediction if active (H_W_USE != 0 && slice_type == 0)
    cmp dword [rbx + H_W_USE], 0
    je .done
    cmp dword [rbx + H_SLICE_TYPE], 0
    jne .done
    mov rdi, rbx
    mov esi, [rsp + 8]          ; dst_x
    mov edx, [rsp + 12]         ; dst_y
    mov ecx, [rsp + 16]         ; pw
    mov r8d, [rsp + 20]         ; ph
    mov r9d, [rsp + 28]         ; ref_idx
    call h264_apply_p_weight

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_store_part_mv(rdi=mb_info, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=packed_mv, [rsp+8]=ref_idx)
; Writes MV, ref_idx, and updates H_MB_DECMASK in ctx (passed via r11? No, pass ctx in rdi!).
; Signature: h264_store_part_mv(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=packed_mv, [rbp+16]=ref_idx)
h264_store_part_mv:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    mov r10, [rdi + H_CUR_MB_PTR]
    mov r11b, byte [rbp + 16]   ; ref_idx
    xor r12d, r12d              ; dy = 0..bh-1
.sy:
    cmp r12d, r8d
    jae .done
    xor r13d, r13d              ; dx = 0..bw-1
.sx:
    cmp r13d, ecx
    jae .syn
    lea eax, [edx + r12d]
    shl eax, 2
    add eax, esi
    add eax, r13d               ; raster pos (0..15)
    cmp dword [rdi + H_CUR_MV_LIST], 0
    jne .st_l1
    mov [r10 + MBI_MV + rax*4], r9d
    mov [r10 + MBI_REF + rax], r11b
    bts dword [rdi + H_MB_DECMASK], eax
    jmp .st_n
.st_l1:
    mov [r10 + MBI_MV1 + rax*4], r9d
    mov [r10 + MBI_REF1 + rax], r11b
    bts dword [rdi + H_MB_DECMASK1], eax
.st_n:
    inc r13d
    jmp .sx
.syn:
    inc r12d
    jmp .sy
.done:
    pop r13
    pop r12
    pop rbp
    ret

; ============================================================================
; Chroma & Inter Luma Residual Decoders
; ============================================================================

; Internal: h264_decode_chroma_residual(rdi=ctx, esi=cbp_chroma)
; Decodes Cb/Cr DC (if cbp_c >= 1) and Cb/Cr AC (if cbp_c == 2), adds to cur_u/cur_v.
h264_decode_chroma_residual:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp+0]=cbp_c, [rsp+4]=qpc, [rsp+8]=u_mb, [rsp+16]=v_mb

    mov rbx, rdi
    mov [rsp + 0], esi
    mov r12, [rbx + H_CUR_MB_PTR]

    ; Compute QPc = h264_chroma_qp[clamp(cur_qp + chroma_qp_off, 0, 51)]
    mov eax, [rbx + H_CUR_QP]
    add eax, [rbx + H_CHROMA_QP_OFF]
    test eax, eax
    jns .qp_hi
    xor eax, eax
.qp_hi:
    cmp eax, 51
    jle .qp_ok
    mov eax, 51
.qp_ok:
    lea r8, [rel h264_chroma_qp]
    movzx eax, byte [r8 + rax]
    mov [rsp + 4], eax          ; qpc

    ; Compute u_mb / v_mb pointers
    mov eax, [rbx + H_CUR_MB_Y]
    shl eax, 3
    imul eax, [rbx + H_UV_STRIDE]
    mov ecx, [rbx + H_CUR_MB_X]
    shl ecx, 3
    add rax, rcx
    mov rcx, [rbx + H_CUR_U]
    add rcx, rax
    mov [rsp + 8], rcx
    mov rcx, [rbx + H_CUR_V]
    add rcx, rax
    mov [rsp + 16], rcx

    ; Zero nz_uv[0..7] and DC blocks by default
    mov qword [r12 + MBI_NZ_UV], 0
    mov qword [rbx + H_CB_DC], 0
    mov qword [rbx + H_CB_DC + 8], 0
    mov qword [rbx + H_CR_DC], 0
    mov qword [rbx + H_CR_DC + 8], 0

    cmp dword [rsp + 0], 1
    jl .done

    ; Decode Cb DC (2x2 Hadamard)
    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .cb_dc_cabac
    mov rdi, rbx
    mov esi, -1
    mov edx, 4
    xor ecx, ecx
    lea r8, [rbx + H_CB_DC]
    call h264_cavlc_block
    jmp .cb_dc_got
.cb_dc_cabac:
    mov rdi, rbx
    mov esi, 3                  ; cat 3 = Chroma DC
    xor edx, edx                ; plane 0 (Cb)
    xor ecx, ecx
    lea r8, [rbx + H_CB_DC]
    call h264_cabac_block
.cb_dc_got:
    test eax, eax
    jz .cr_dc
    lea rdi, [rbx + H_CB_DC]
    mov esi, [rsp + 4]
    call h264_hadamard2x2_dc

.cr_dc:
    ; Decode Cr DC (2x2 Hadamard)
    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .cr_dc_cabac
    mov rdi, rbx
    mov esi, -1
    mov edx, 4
    xor ecx, ecx
    lea r8, [rbx + H_CR_DC]
    call h264_cavlc_block
    jmp .cr_dc_got
.cr_dc_cabac:
    mov rdi, rbx
    mov esi, 3                  ; cat 3 = Chroma DC
    mov edx, 1                  ; plane 1 (Cr)
    xor ecx, ecx
    lea r8, [rbx + H_CR_DC]
    call h264_cabac_block
.cr_dc_got:
    test eax, eax
    jz .ac_stage
    lea rdi, [rbx + H_CR_DC]
    mov esi, [rsp + 4]
    call h264_hadamard2x2_dc

.ac_stage:
    ; For plane p = 0 (Cb), 1 (Cr): loop 4 subblocks (cy=0..1, cx=0..1)
    xor r13d, r13d              ; plane = 0 (Cb) or 1 (Cr)
.pl_loop:
    cmp r13d, 2
    jae .done
    xor r14d, r14d              ; blk = 0..3 (cx = blk&1, cy = blk>>1)
.blk_loop:
    cmp r14d, 4
    jae .pl_next
    ; Zero coeff block
    lea rdi, [rbx + H_COEFF_BLK]
    mov esi, 64
    call mem_zero

    xor r15d, r15d              ; tc_ac = 0
    cmp dword [rsp + 0], 2
    jl .insert_dc

    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .cac_cabac
    ; Compute nC for chroma subblock
    mov rdi, rbx
    mov esi, r14d
    and esi, 1                  ; cx
    mov edx, r14d
    shr edx, 1                  ; cy
    mov ecx, r13d
    shl ecx, 2                  ; 0 or 4
    call h264_get_nc_uv

    mov rdi, rbx
    mov esi, eax
    mov edx, 15
    mov ecx, 1
    lea r8, [rbx + H_COEFF_BLK]
    call h264_cavlc_block
    jmp .cac_got
.cac_cabac:
    mov rdi, rbx
    mov esi, 4                  ; cat 4 = Chroma AC
    mov edx, r14d
    and edx, 1                  ; cx
    mov eax, r13d
    shl eax, 2
    or edx, eax                 ; (plane << 2) | cx
    mov ecx, r14d
    shr ecx, 1                  ; cy
    lea r8, [rbx + H_COEFF_BLK]
    call h264_cabac_block
.cac_got:
    mov r15d, eax
    mov ecx, r13d
    shl ecx, 2
    add ecx, r14d
    mov [r12 + MBI_NZ_UV + rcx], al
    test r15d, r15d
    jz .insert_dc
    lea rdi, [rbx + H_COEFF_BLK]
    mov esi, [rsp + 4]
    mov edx, 1
    call h264_dequant_4x4

.insert_dc:
    lea rax, [rbx + H_CB_DC]
    test r13d, r13d
    jz .dc_ptr
    lea rax, [rbx + H_CR_DC]
.dc_ptr:
    mov eax, [rax + r14*4]
    mov [rbx + H_COEFF_BLK], eax
    or eax, r15d
    jz .blk_next                ; all 0 -> skip IDCT!

    ; dst = (p==0 ? u_mb : v_mb) + (cy*4)*uv_stride + cx*4
    mov eax, r14d
    shr eax, 1
    shl eax, 2
    mov edx, [rbx + H_UV_STRIDE]
    imul rax, rdx
    mov ecx, r14d
    and ecx, 1
    shl ecx, 2
    add rax, rcx
    mov rsi, [rsp + 8 + r13*8]
    add rsi, rax
    lea rdi, [rbx + H_COEFF_BLK]
    call h264_idct4x4_add

.blk_next:
    inc r14d
    jmp .blk_loop
.pl_next:
    inc r13d
    jmp .pl_loop

.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_decode_inter_luma_residual(rdi=ctx, esi=cbp_luma)
; Decodes 4x4 luma residual blocks (double-Z order) for Inter P-MBs.
h264_decode_inter_luma_residual:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16                 ; [rsp+0]=cbp_l, [rsp+8]=y_mb

    mov rbx, rdi
    mov [rsp + 0], esi
    mov r12, [rbx + H_CUR_MB_PTR]
    mov qword [r12 + MBI_NZ_Y], 0
    mov qword [r12 + MBI_NZ_Y + 8], 0
    test esi, esi
    jz .done

    ; y_mb ptr
    mov eax, [rbx + H_CUR_MB_Y]
    shl eax, 4
    imul eax, [rbx + H_Y_STRIDE]
    mov ecx, [rbx + H_CUR_MB_X]
    shl ecx, 4
    add rax, rcx
    add rax, [rbx + H_CUR_Y]
    mov [rsp + 8], rax

    xor r13d, r13d              ; k = 0..15 (double-Z order)
.loop:
    cmp r13d, 16
    jae .done
    mov ecx, r13d
    shr ecx, 2                  ; blk8x8 = 0..3
    bt dword [rsp + 0], ecx
    jnc .next

    lea r8, [rel h264_blk_bx]
    movzx r14d, byte [r8 + r13] ; bx
    lea r9, [rel h264_blk_by]
    movzx r15d, byte [r9 + r13] ; by

    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .il_cabac
    mov rdi, rbx
    mov esi, r14d
    mov edx, r15d
    call h264_get_nc_y

    mov rdi, rbx
    mov esi, eax
    mov edx, 16
    xor ecx, ecx
    lea r8, [rbx + H_COEFF_BLK]
    call h264_cavlc_block
    jmp .il_got
.il_cabac:
    mov rdi, rbx
    mov esi, 2                  ; cat 2 = Luma 4x4
    mov edx, r14d               ; bx
    mov ecx, r15d               ; by
    lea r8, [rbx + H_COEFF_BLK]
    call h264_cabac_block
.il_got:
    lea r8, [rel h264_blk_ras]
    movzx ecx, byte [r8 + r13]
    mov [r12 + MBI_NZ_Y + rcx], al
    test eax, eax
    jz .next

    lea rdi, [rbx + H_COEFF_BLK]
    mov esi, [rbx + H_CUR_QP]
    xor edx, edx
    call h264_dequant_4x4

    mov edx, [rbx + H_Y_STRIDE]
    mov eax, r15d
    shl eax, 2
    imul rax, rdx
    lea rsi, [rax + r14*4]
    add rsi, [rsp + 8]
    lea rdi, [rbx + H_COEFF_BLK]
    call h264_idct4x4_add

.next:
    inc r13d
    jmp .loop

.done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Macroblock Decoders (I_4x4, I_16x16, I_PCM, P_Skip, P_16x16/16x8/8x16/8x8)
; ============================================================================

; Internal: h264_setup_mb(rdi=ctx, esi=mb_idx)
; Sets H_CUR_MB_IDX/X/Y/PTR, initializes MBI_SLICE_ID, MBI_I4_MODE=2, MBI_REF=-1,
; H_MB_DECMASK=0, and computes H_MB_AVAIL (bit0=L, bit1=T, bit2=TR, bit3=TL).
h264_setup_mb:
    push rbx
    mov rbx, rdi
    mov [rbx + H_CUR_MB_IDX], esi
    mov eax, esi
    xor edx, edx
    div dword [rbx + H_MB_W]    ; eax = mb_y, edx = mb_x
    mov [rbx + H_CUR_MB_Y], eax
    mov [rbx + H_CUR_MB_X], edx

    mov r8d, esi
    shl r8, MBI_SHIFT
    add r8, [rbx + H_MBINFO_PTR]
    mov [rbx + H_CUR_MB_PTR], r8

    ; Zero MB info quickly (512 bytes)
    mov rdi, r8
    mov esi, MBI_SIZE
    push rax
    push rdx
    push r8
    call mem_zero
    pop r8
    pop rdx
    pop rax

    mov ecx, [rbx + H_SLICE_ID]
    mov [r8 + MBI_SLICE_ID], cx
    ; Default i4_mode = 2 (DC), ref0 = -1, ref1 = -1 (intra/unused)
    mov r9, 0x0202020202020202
    mov [r8 + MBI_I4_MODE], r9
    mov [r8 + MBI_I4_MODE + 8], r9
    mov r9, -1
    mov [r8 + MBI_REF], r9
    mov [r8 + MBI_REF + 8], r9
    mov [r8 + MBI_REF1], r9
    mov [r8 + MBI_REF1 + 8], r9
    mov dword [rbx + H_MB_DECMASK], 0
    mov dword [rbx + H_MB_DECMASK1], 0
    mov dword [rbx + H_CUR_MV_LIST], 0

    ; Compute neighbor availability mask (same slice_id)
    xor r9d, r9d
    mov r10d, [rbx + H_MB_W]
    shl r10, MBI_SHIFT          ; mb_w * MBI_SIZE

    ; Left (mb_x > 0)
    test edx, edx
    jz .chk_t
    cmp [r8 - MBI_SIZE + MBI_SLICE_ID], cx
    jne .chk_t
    or r9d, 1
.chk_t:
    ; Top (mb_y > 0)
    test eax, eax
    jz .store_av
    mov r11, r8
    sub r11, r10
    cmp [r11 + MBI_SLICE_ID], cx
    jne .chk_tr
    or r9d, 2
.chk_tr:
    lea edi, [edx + 1]
    cmp edi, [rbx + H_MB_W]
    jae .chk_tl
    cmp [r11 + MBI_SIZE + MBI_SLICE_ID], cx
    jne .chk_tl
    or r9d, 4
.chk_tl:
    test edx, edx
    jz .store_av
    cmp [r11 - MBI_SIZE + MBI_SLICE_ID], cx
    jne .store_av
    or r9d, 8
.store_av:
    mov [rbx + H_MB_AVAIL], r9d
    pop rbx
    ret

; Internal: h264_update_qp(rdi=ctx)
; Reads mb_qp_delta (se(v) or CABAC) and updates ctx->H_CUR_QP in [0..51].
h264_update_qp:
    push rbx
    mov rbx, rdi
    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .uqp_cabac
    call bs_read_se
    jmp .uqp_apply
.uqp_cabac:
    call cabac_dec_qp_delta
.uqp_apply:
    xor ecx, ecx
    test eax, eax
    setnz cl
    mov [rbx + H_LAST_QP_DELTA], ecx
    ; Clamp delta safely for fuzz resilience, then mod 52
    cdq
    mov ecx, 52
    idiv ecx                    ; edx = delta % 52 (-51..51)
    mov eax, [rbx + H_CUR_QP]
    add eax, edx
    add eax, 52
    cdq
    idiv ecx                    ; edx = (cur_qp + delta + 52) % 52 in [0..51]
    mov [rbx + H_CUR_QP], edx
    pop rbx
    ret

; Internal: h264_decode_intra_mb(rdi=ctx, esi=intra_type [0..25]) -> rax (0/-1)
h264_decode_intra_mb:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    ; [rsp+0]  = intra_type
    ; [rsp+4]  = chroma_mode
    ; [rsp+8]  = cbp_luma
    ; [rsp+12] = cbp_chroma
    ; [rsp+16] = y_mb_ptr
    ; [rsp+24] = u_mb_ptr
    ; [rsp+32] = v_mb_ptr
    ; [rsp+40] = i16_mode

    mov rbx, rdi
    mov [rsp + 0], esi
    mov r12, [rbx + H_CUR_MB_PTR]
    mov byte [r12 + MBI_IS_INTRA], 1

    ; Compute y_mb, u_mb, v_mb pointers
    mov eax, [rbx + H_CUR_MB_Y]
    shl eax, 4
    imul eax, [rbx + H_Y_STRIDE]
    mov ecx, [rbx + H_CUR_MB_X]
    shl ecx, 4
    add rax, rcx
    add rax, [rbx + H_CUR_Y]
    mov [rsp + 16], rax

    mov eax, [rbx + H_CUR_MB_Y]
    shl eax, 3
    imul eax, [rbx + H_UV_STRIDE]
    mov ecx, [rbx + H_CUR_MB_X]
    shl ecx, 3
    add rax, rcx
    mov rcx, [rbx + H_CUR_U]
    add rcx, rax
    mov [rsp + 24], rcx
    mov rcx, [rbx + H_CUR_V]
    add rcx, rax
    mov [rsp + 32], rcx

    cmp esi, 0
    je .i4x4
    cmp esi, 25
    je .ipcm
    cmp esi, 25
    ja .fail

    ; --- I_16x16 (intra_type = 1..24) ---
    mov byte [r12 + MBI_TYPE], 1
    lea eax, [esi - 1]          ; m = 0..23
    mov ecx, eax
    and ecx, 3
    mov [rsp + 40], ecx         ; i16_mode (0..3)
    xor edx, edx
    cmp eax, 12
    jb .i16_l0
    sub eax, 12
    mov edx, 15
.i16_l0:
    mov [rsp + 8], edx          ; cbp_luma (0 or 15)
    shr eax, 2                  ; cbp_chroma (0..2)
    mov [rsp + 12], eax

    ; Read intra_chroma_pred_mode + mb_qp_delta (ALWAYS coded for I_16x16!)
    mov rdi, rbx
    call h264_read_chroma_mode
    cmp eax, 3
    ja .fail
    mov [rsp + 4], eax
    mov [r12 + MBI_CHROMA_MODE], al
    mov rdi, rbx
    call h264_update_qp
    mov eax, [rbx + H_CUR_QP]
    mov [r12 + MBI_QP], al
    mov eax, [rsp + 8]
    mov [r12 + MBI_CBP_L], al
    mov eax, [rsp + 12]
    mov [r12 + MBI_CBP_C], al

    ; Intra 16x16 Luma prediction
    mov rdi, [rsp + 16]
    mov esi, [rbx + H_Y_STRIDE]
    mov edx, [rsp + 40]
    mov ecx, [rbx + H_MB_AVAIL]
    call h264_pred_16x16

    ; Decode Luma 4x4 DC (Hadamard)
    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .i16_dc_cabac
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    call h264_get_nc_y
    mov rdi, rbx
    mov esi, eax
    mov edx, 16
    xor ecx, ecx
    lea r8, [rbx + H_DC_BLK]
    call h264_cavlc_block
    jmp .i16_dc_got
.i16_dc_cabac:
    mov rdi, rbx
    xor esi, esi                ; cat 0 = Intra16x16 Luma DC
    xor edx, edx
    xor ecx, ecx
    lea r8, [rbx + H_DC_BLK]
    call h264_cabac_block
.i16_dc_got:
    test eax, eax
    jz .i16_ac
    lea rdi, [rbx + H_DC_BLK]
    mov esi, [rbx + H_CUR_QP]
    call h264_hadamard4x4_dc

.i16_ac:
    ; Reconstruct 16 4x4 luma subblocks in double-Z order
    xor r13d, r13d              ; k = 0..15
.i16_blk:
    cmp r13d, 16
    jae .intra_chroma
    lea r8, [rel h264_blk_bx]
    movzx r14d, byte [r8 + r13] ; bx
    lea r9, [rel h264_blk_by]
    movzx r15d, byte [r9 + r13] ; by
    lea r8, [rel h264_blk_ras]
    movzx ecx, byte [r8 + r13]  ; ras

    lea rdi, [rbx + H_COEFF_BLK]
    mov esi, 64
    push rcx
    call mem_zero
    pop rcx

    xor eax, eax                ; tc_ac = 0
    cmp dword [rsp + 8], 0
    je .i16_dc_only
    push rcx
    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .i16_ac_cabac
    mov rdi, rbx
    mov esi, r14d
    mov edx, r15d
    call h264_get_nc_y
    mov rdi, rbx
    mov esi, eax
    mov edx, 15
    mov ecx, 1
    lea r8, [rbx + H_COEFF_BLK]
    call h264_cavlc_block
    jmp .i16_ac_got
.i16_ac_cabac:
    mov rdi, rbx
    mov esi, 1                  ; cat 1 = Intra16x16 Luma AC
    mov edx, r14d
    mov ecx, r15d
    lea r8, [rbx + H_COEFF_BLK]
    call h264_cabac_block
.i16_ac_got:
    pop rcx
    mov [r12 + MBI_NZ_Y + rcx], al
    test eax, eax
    jz .i16_dc_only
    push rax
    push rcx
    lea rdi, [rbx + H_COEFF_BLK]
    mov esi, [rbx + H_CUR_QP]
    mov edx, 1
    call h264_dequant_4x4
    pop rcx
    pop rax
.i16_dc_only:
    mov edx, [rbx + H_DC_BLK + rcx*4]
    mov [rbx + H_COEFF_BLK], edx
    or eax, edx
    jz .i16_blk_n
    mov edx, [rbx + H_Y_STRIDE]
    mov eax, r15d
    shl eax, 2
    imul rax, rdx
    lea rsi, [rax + r14*4]
    add rsi, [rsp + 16]
    lea rdi, [rbx + H_COEFF_BLK]
    call h264_idct4x4_add
.i16_blk_n:
    inc r13d
    jmp .i16_blk

    ; --- I_4x4 (intra_type == 0) ---
.i4x4:
    mov byte [r12 + MBI_TYPE], 0
    ; 1. Decode all 16 intra4x4_pred_modes in double-Z order
    xor r13d, r13d              ; k = 0..15
.i4_m_loop:
    cmp r13d, 16
    jae .i4_hdr
    lea r8, [rel h264_blk_bx]
    movzx r14d, byte [r8 + r13]
    lea r9, [rel h264_blk_by]
    movzx r15d, byte [r9 + r13]
    mov rdi, rbx
    mov esi, r14d
    mov edx, r15d
    call h264_get_i4_pred_mode
    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .i4_m_cabac
    push rax                    ; mostProbableMode
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; prev_intra4x4_pred_mode_flag
    pop r8                      ; mostProbableMode
    test eax, eax
    jnz .i4_m_store
    push r8
    mov rdi, rbx
    mov esi, 3
    call bs_read_bits           ; rem_intra4x4_pred_mode
    pop r8
    cmp eax, r8d
    jl .i4_m_use
    inc eax
.i4_m_use:
    mov r8d, eax
    jmp .i4_m_store
.i4_m_cabac:
    mov rdi, rbx
    mov esi, eax
    call cabac_dec_i4_mode
    mov r8d, eax
.i4_m_store:
    lea r9, [rel h264_blk_ras]
    movzx ecx, byte [r9 + r13]
    mov [r12 + MBI_I4_MODE + rcx], r8b
    inc r13d
    jmp .i4_m_loop

.i4_hdr:
    ; 2. intra_chroma_pred_mode + coded_block_pattern + optional mb_qp_delta
    mov rdi, rbx
    call h264_read_chroma_mode
    cmp eax, 3
    ja .fail
    mov [rsp + 4], eax
    mov [r12 + MBI_CHROMA_MODE], al

    mov rdi, rbx
    mov esi, 1                  ; is_intra = 1
    call h264_read_cbp
    test eax, eax
    js .fail
    mov ecx, eax
    and ecx, 15
    mov [rsp + 8], ecx          ; cbp_luma
    shr eax, 4
    mov [rsp + 12], eax         ; cbp_chroma
    mov [r12 + MBI_CBP_L], cl
    mov [r12 + MBI_CBP_C], al

    or ecx, eax
    jz .i4_qp_zero
    mov rdi, rbx
    call h264_update_qp
    jmp .i4_qp_done
.i4_qp_zero:
    mov dword [rbx + H_LAST_QP_DELTA], 0
.i4_qp_done:
    mov eax, [rbx + H_CUR_QP]
    mov [r12 + MBI_QP], al

    ; 3. Predict + decode residual + reconstruct each 4x4 block in double-Z order!
    xor r13d, r13d              ; k = 0..15
.i4_rec_loop:
    cmp r13d, 16
    jae .intra_chroma
    lea r8, [rel h264_blk_bx]
    movzx r14d, byte [r8 + r13] ; bx
    lea r9, [rel h264_blk_by]
    movzx r15d, byte [r9 + r13] ; by

    ; Compute 4x4 subblock avail_mask: bit0=L, bit1=T, bit2=TR, bit3=TL
    mov r8d, [rbx + H_MB_AVAIL]
    xor ecx, ecx
    ; Left
    test r14d, r14d
    jnz .av_l1
    test r8d, 1
    jz .av_t
.av_l1:
    or ecx, 1
.av_t:
    test r15d, r15d
    jnz .av_t1
    test r8d, 2
    jz .av_tr
.av_t1:
    or ecx, 2
.av_tr:
    test r15d, r15d
    jnz .av_tr_in
    ; by == 0: bx < 3 -> mb_top; bx == 3 -> mb_tr
    cmp r14d, 3
    je .av_tr_mbtr
    test r8d, 2
    jz .av_tl
    or ecx, 4
    jmp .av_tl
.av_tr_mbtr:
    test r8d, 4
    jz .av_tl
    or ecx, 4
    jmp .av_tl
.av_tr_in:
    ; by > 0: available iff (bx==0) || (bx==2) || (bx==1 && by==2)
    test r14d, 1
    jz .av_tr_yes
    cmp r14d, 1
    jne .av_tl
    cmp r15d, 2
    jne .av_tl
.av_tr_yes:
    or ecx, 4
.av_tl:
    test r14d, r14d
    jz .av_tl_x0
    test r15d, r15d
    jnz .av_tl_yes
    test r8d, 2                 ; bx>0, by==0 -> top avail
    jz .av_done
    jmp .av_tl_yes
.av_tl_x0:
    test r15d, r15d
    jnz .av_tl_ygt0
    test r8d, 8                 ; bx==0, by==0 -> mb_tl avail
    jz .av_done
    jmp .av_tl_yes
.av_tl_ygt0:
    test r8d, 1                 ; bx==0, by>0 -> left avail
    jz .av_done
.av_tl_yes:
    or ecx, 8
.av_done:
    ; Compute subblock dst_y = y_mb + by*4*y_stride + bx*4
    mov esi, [rbx + H_Y_STRIDE]
    mov eax, r15d
    shl eax, 2
    imul rax, rsi
    lea rdi, [rax + r14*4]
    add rdi, [rsp + 16]
    push rdi                    ; save subblock dst

    lea r9, [rel h264_blk_ras]
    movzx eax, byte [r9 + r13]
    movzx edx, byte [r12 + MBI_I4_MODE + rax]
    call h264_pred_4x4

    pop rsi                     ; subblock dst
    mov ecx, r13d
    shr ecx, 2
    bt dword [rsp + 8], ecx     ; cbp_luma bit for 8x8 quadrant
    jnc .i4_rec_n

    push rsi
    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .i4_res_cabac
    mov rdi, rbx
    mov esi, r14d
    mov edx, r15d
    call h264_get_nc_y
    mov rdi, rbx
    mov esi, eax
    mov edx, 16
    xor ecx, ecx
    lea r8, [rbx + H_COEFF_BLK]
    call h264_cavlc_block
    jmp .i4_res_got
.i4_res_cabac:
    mov rdi, rbx
    mov esi, 2                  ; cat 2 = Luma 4x4
    mov edx, r14d
    mov ecx, r15d
    lea r8, [rbx + H_COEFF_BLK]
    call h264_cabac_block
.i4_res_got:
    pop rsi
    lea r9, [rel h264_blk_ras]
    movzx ecx, byte [r9 + r13]
    mov [r12 + MBI_NZ_Y + rcx], al
    test eax, eax
    jz .i4_rec_n

    push rsi
    lea rdi, [rbx + H_COEFF_BLK]
    mov esi, [rbx + H_CUR_QP]
    xor edx, edx
    call h264_dequant_4x4
    pop rsi
    lea rdi, [rbx + H_COEFF_BLK]
    mov edx, [rbx + H_Y_STRIDE]
    call h264_idct4x4_add

.i4_rec_n:
    inc r13d
    jmp .i4_rec_loop

    ; --- Shared Chroma Intra Prediction + Chroma Residual ---
.intra_chroma:
    mov rdi, [rsp + 24]         ; u_mb
    mov esi, [rbx + H_UV_STRIDE]
    mov edx, [rsp + 4]          ; chroma_mode
    mov ecx, [rbx + H_MB_AVAIL]
    call h264_pred_chroma8x8

    mov rdi, [rsp + 32]         ; v_mb
    mov esi, [rbx + H_UV_STRIDE]
    mov edx, [rsp + 4]
    mov ecx, [rbx + H_MB_AVAIL]
    call h264_pred_chroma8x8

    mov rdi, rbx
    mov esi, [rsp + 12]         ; cbp_chroma
    call h264_decode_chroma_residual
    jmp .ok

    ; --- I_PCM (intra_type == 25) ---
.ipcm:
    mov byte [r12 + MBI_TYPE], 2
    mov byte [r12 + MBI_QP], 0
    mov byte [r12 + MBI_CBP_L], 15
    mov byte [r12 + MBI_CBP_C], 2
    mov dword [r12 + MBI_CBF_Y], 0x1FFFF
    mov dword [r12 + MBI_CBF_UV], 0x3FF
    mov dword [rbx + H_LAST_QP_DELTA], 0
    mov rax, 0x1010101010101010
    mov [r12 + MBI_NZ_Y], rax
    mov [r12 + MBI_NZ_Y + 8], rax
    mov [r12 + MBI_NZ_UV], rax
    ; Byte-align bitstream
    mov eax, [rbx + H_BS_BITPOS]
    add eax, 7
    and eax, ~7
    mov [rbx + H_BS_BITPOS], eax
    ; Copy 16x16 Y
    mov r14, [rsp + 16]
    movsxd r15, dword [rbx + H_Y_STRIDE]
    xor r13d, r13d
.pcm_y:
    cmp r13d, 16
    jae .pcm_u_init
    xor ecx, ecx
.pcm_yx:
    cmp ecx, 16
    jae .pcm_yn
    push rcx
    mov rdi, rbx
    mov esi, 8
    call bs_read_bits
    pop rcx
    mov [r14 + rcx], al
    inc ecx
    jmp .pcm_yx
.pcm_yn:
    add r14, r15
    inc r13d
    jmp .pcm_y
.pcm_u_init:
    mov r14, [rsp + 24]
    movsxd r15, dword [rbx + H_UV_STRIDE]
    xor r13d, r13d
.pcm_u:
    cmp r13d, 8
    jae .pcm_v_init
    xor ecx, ecx
.pcm_ux:
    cmp ecx, 8
    jae .pcm_un
    push rcx
    mov rdi, rbx
    mov esi, 8
    call bs_read_bits
    pop rcx
    mov [r14 + rcx], al
    inc ecx
    jmp .pcm_ux
.pcm_un:
    add r14, r15
    inc r13d
    jmp .pcm_u
.pcm_v_init:
    mov r14, [rsp + 32]
    xor r13d, r13d
.pcm_v:
    cmp r13d, 8
    jae .pcm_done
    xor ecx, ecx
.pcm_vx:
    cmp ecx, 8
    jae .pcm_vn
    push rcx
    mov rdi, rbx
    mov esi, 8
    call bs_read_bits
    pop rcx
    mov [r14 + rcx], al
    inc ecx
    jmp .pcm_vx
.pcm_vn:
    add r14, r15
    inc r13d
    jmp .pcm_v
.pcm_done:
    cmp dword [rbx + H_ENTROPY_MODE], 0
    je .ok
    ; Re-initialize CABAC arithmetic engine after I_PCM raw bytes
    mov dword [rbx + H_CABAC_RANGE], 510
    mov rdi, rbx
    mov esi, 9
    call bs_read_bits
    mov [rbx + H_CABAC_OFFSET], eax
    jmp .ok

.ok:
    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_read_add_mvd(rdi=ctx, esi=packed_mvp) -> eax = packed mv
h264_read_add_mvd:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov rdi, rbx
    call bs_read_se             ; mvdx
    movsx ecx, r12w
    add eax, ecx
    mov r13d, eax               ; mvx
    mov rdi, rbx
    call bs_read_se             ; mvdy
    sar r12d, 16
    add eax, r12d               ; mvy
    shl eax, 16
    and r13d, 0xFFFF
    or eax, r13d
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_decode_p_skip_mb(rdi=ctx)
h264_decode_p_skip_mb:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, [rbx + H_CUR_MB_PTR]
    mov byte [r12 + MBI_TYPE], 7
    mov byte [r12 + MBI_IS_INTRA], 0
    mov byte [r12 + MBI_IS_SKIP], 1
    mov dword [rbx + H_LAST_QP_DELTA], 0
    mov eax, [rbx + H_CUR_QP]
    mov [r12 + MBI_QP], al

    ; Check P_Skip zero-MV condition (Section 8.4.1.1)
    mov rdi, rbx
    mov esi, -1
    xor edx, edx
    call h264_get_nb_mv
    test ecx, ecx
    jz .zero_mv
    test edx, edx
    jnz .chk_b
    test eax, eax
    jz .zero_mv
.chk_b:
    mov rdi, rbx
    xor esi, esi
    mov edx, -1
    call h264_get_nb_mv
    test ecx, ecx
    jz .zero_mv
    test edx, edx
    jnz .use_mvp
    test eax, eax
    jz .zero_mv
.use_mvp:
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    xor r8d, r8d
    xor r9d, r9d
    call h264_predict_mv
    mov r13d, eax
    jmp .do_mc
.zero_mv:
    xor r13d, r13d
.do_mc:
    push qword 0                ; ref = 0
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 4
    mov r9d, r13d
    call h264_store_part_mv
    add rsp, 8

    push r13                    ; packed_mv
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 4
    xor r9d, r9d                ; ref = 0
    call h264_mc_partition
    add rsp, 8

    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_decode_p_mb(rdi=ctx, esi=p_mb_type) -> rax (0/-1)
h264_decode_p_mb:
    cmp esi, 5
    jb .is_inter
    sub esi, 5
    jmp h264_decode_intra_mb

.is_inter:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    ; [rsp+0]  = p_mb_type
    ; [rsp+4]  = ref0
    ; [rsp+8]  = ref1
    ; [rsp+12] = num_ref_l0_minus1
    ; [rsp+16] = cbp_luma
    ; [rsp+20] = cbp_chroma

    mov rbx, rdi
    mov [rsp + 0], esi
    mov r12, [rbx + H_CUR_MB_PTR]
    lea eax, [esi + 3]
    mov [r12 + MBI_TYPE], al
    mov byte [r12 + MBI_IS_INTRA], 0
    mov eax, [rbx + H_NUM_REF_L0]
    dec eax
    mov [rsp + 12], eax

    cmp esi, 0
    je .p_16x16
    cmp esi, 1
    je .p_16x8
    cmp esi, 2
    je .p_8x16
    jmp .p_8x8

    ; --- P_L0_16x16 ---
.p_16x16:
    xor r13d, r13d              ; ref0 = 0
    cmp dword [rsp + 12], 0
    jle .p16_mv
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, [rsp + 12]
    call h264_read_ref_idx
    mov r13d, eax
.p16_mv:
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, r13d
    xor r9d, r9d
    call h264_predict_mv
    mov r9d, eax
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 4
    call h264_read_mvd_part
    mov r14d, eax
    push r13
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 4
    mov r9d, r14d
    call h264_store_part_mv
    add rsp, 8
    push r14
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 4
    mov r9d, r13d
    call h264_mc_partition
    add rsp, 8
    jmp .inter_res

    ; --- P_L0_L0_16x8 ---
.p_16x8:
    mov dword [rsp + 4], 0
    mov dword [rsp + 8], 0
    cmp dword [rsp + 12], 0
    jle .p168_mv
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, [rsp + 12]
    call h264_read_ref_idx
    mov [rsp + 4], eax
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 2
    mov r9d, eax
    call h264_fill_part_ref
    mov rdi, rbx
    xor esi, esi
    mov edx, 2
    mov ecx, [rsp + 12]
    call h264_read_ref_idx
    mov [rsp + 8], eax
.p168_mv:
    ; Top 16x8 (dir_mode = 1 -> B)
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, [rsp + 4]
    mov r9d, 1
    call h264_predict_mv
    mov r9d, eax
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 2
    call h264_read_mvd_part
    mov r14d, eax
    mov eax, [rsp + 4]
    push rax
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 2
    mov r9d, r14d
    call h264_store_part_mv
    add rsp, 8
    mov r9d, [rsp + 4]
    push r14
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 2
    call h264_mc_partition
    add rsp, 8

    ; Bottom 16x8 (dir_mode = 2 -> A)
    mov rdi, rbx
    xor esi, esi
    mov edx, 2
    mov ecx, 4
    mov r8d, [rsp + 8]
    mov r9d, 2
    call h264_predict_mv
    mov r9d, eax
    mov rdi, rbx
    xor esi, esi
    mov edx, 2
    mov ecx, 4
    mov r8d, 2
    call h264_read_mvd_part
    mov r14d, eax
    mov eax, [rsp + 8]
    push rax
    mov rdi, rbx
    xor esi, esi
    mov edx, 2
    mov ecx, 4
    mov r8d, 2
    mov r9d, r14d
    call h264_store_part_mv
    add rsp, 8
    mov r9d, [rsp + 8]
    push r14
    mov rdi, rbx
    xor esi, esi
    mov edx, 2
    mov ecx, 4
    mov r8d, 2
    call h264_mc_partition
    add rsp, 8
    jmp .inter_res

    ; --- P_L0_L0_8x16 ---
.p_8x16:
    mov dword [rsp + 4], 0
    mov dword [rsp + 8], 0
    cmp dword [rsp + 12], 0
    jle .p816_mv
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, [rsp + 12]
    call h264_read_ref_idx
    mov [rsp + 4], eax
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 2
    mov r8d, 4
    mov r9d, eax
    call h264_fill_part_ref
    mov rdi, rbx
    mov esi, 2
    xor edx, edx
    mov ecx, [rsp + 12]
    call h264_read_ref_idx
    mov [rsp + 8], eax
.p816_mv:
    ; Left 8x16 (dir_mode = 3 -> A)
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 2
    mov r8d, [rsp + 4]
    mov r9d, 3
    call h264_predict_mv
    mov r9d, eax
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 2
    mov r8d, 4
    call h264_read_mvd_part
    mov r14d, eax
    mov eax, [rsp + 4]
    push rax
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 2
    mov r8d, 4
    mov r9d, r14d
    call h264_store_part_mv
    add rsp, 8
    mov r9d, [rsp + 4]
    push r14
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 2
    mov r8d, 4
    call h264_mc_partition
    add rsp, 8

    ; Right 8x16 (dir_mode = 4 -> C)
    mov rdi, rbx
    mov esi, 2
    xor edx, edx
    mov ecx, 2
    mov r8d, [rsp + 8]
    mov r9d, 4
    call h264_predict_mv
    mov r9d, eax
    mov rdi, rbx
    mov esi, 2
    xor edx, edx
    mov ecx, 2
    mov r8d, 4
    call h264_read_mvd_part
    mov r14d, eax
    mov eax, [rsp + 8]
    push rax
    mov rdi, rbx
    mov esi, 2
    xor edx, edx
    mov ecx, 2
    mov r8d, 4
    mov r9d, r14d
    call h264_store_part_mv
    add rsp, 8
    mov r9d, [rsp + 8]
    push r14
    mov rdi, rbx
    mov esi, 2
    xor edx, edx
    mov ecx, 2
    mov r8d, 4
    call h264_mc_partition
    add rsp, 8
    jmp .inter_res

    ; --- P_8x8 (type 3) / P_8x8ref0 (type 4) ---
.p_8x8:
    ; 1. Read 4 sub_mb_types
    xor r13d, r13d
.p8_st:
    cmp r13d, 4
    jae .p8_refs_init
    mov rdi, rbx
    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .p8_st_cabac
    call bs_read_ue
    jmp .p8_st_got
.p8_st_cabac:
    call cabac_dec_p_sub_mb_type
.p8_st_got:
    cmp eax, 3
    ja .fail
    mov [rbx + H_SUB_TYPES + r13*4], eax
    inc r13d
    jmp .p8_st

.p8_refs_init:
    ; 2. Read 4 ref_idx_l0 if type == 3 && num_ref_l0 > 1 (fill MBI_REF immediately for CABAC!)
    xor r13d, r13d
.p8_ref:
    cmp r13d, 4
    jae .p8_mvs_init
    xor eax, eax
    cmp dword [rsp + 0], 3
    jne .p8_rset
    cmp dword [rsp + 12], 0
    jle .p8_rset
    mov esi, r13d
    and esi, 1
    shl esi, 1
    mov edx, r13d
    and edx, 2
    mov rdi, rbx
    mov ecx, [rsp + 12]
    call h264_read_ref_idx
.p8_rset:
    mov [rbx + H_SUB_REFS + r13*4], eax
    mov esi, r13d
    and esi, 1
    shl esi, 1
    mov edx, r13d
    and edx, 2
    mov rdi, rbx
    mov ecx, 2
    mov r8d, 2
    mov r9d, eax
    call h264_fill_part_ref
    inc r13d
    jmp .p8_ref

.p8_mvs_init:
    ; 3. Decode MVs and run MC for each of the 4 8x8 sub-MBs
    xor r13d, r13d              ; sub = 0..3
.p8_sub:
    cmp r13d, 4
    jae .inter_res
    mov r14d, r13d
    and r14d, 1
    shl r14d, 1                 ; sbx = (sub & 1) * 2
    mov r15d, r13d
    and r15d, 2                 ; sby = (sub >> 1) * 2
    mov eax, [rbx + H_SUB_TYPES + r13*4]
    mov [rsp + 4], eax          ; sub_type
    xor ebp, ebp                ; sub-part index p
    mov ecx, 1
    cmp eax, 0
    je .p8_p_loop
    mov ecx, 2
    cmp eax, 3
    jb .p8_p_loop
    mov ecx, 4
.p8_p_loop:
    cmp ebp, ecx
    jae .p8_sub_next
    push rcx
    mov eax, [rsp + 4 + 8]      ; sub_type
    mov esi, r14d               ; px
    mov edx, r15d               ; py
    mov ecx, 2                  ; bw
    mov r8d, 2                  ; bh
    cmp eax, 0
    je .p8_go
    cmp eax, 1
    je .p8_8x4
    cmp eax, 2
    je .p8_4x8
    mov ecx, 1
    mov r8d, 1
    mov eax, ebp
    and eax, 1
    add esi, eax
    mov eax, ebp
    shr eax, 1
    add edx, eax
    jmp .p8_go
.p8_8x4:
    mov r8d, 1
    add edx, ebp
    jmp .p8_go
.p8_4x8:
    mov ecx, 1
    add esi, ebp
.p8_go:
    push rsi
    push rdx
    push rcx
    push r8
    mov r8d, [rbx + H_SUB_REFS + r13*4]
    xor r9d, r9d
    mov rdi, rbx
    call h264_predict_mv
    mov r9d, eax                ; mvp
    mov r8,  [rsp + 0]          ; bh
    mov rcx, [rsp + 8]          ; bw
    mov rdx, [rsp + 16]         ; py
    mov rsi, [rsp + 24]         ; px
    mov rdi, rbx
    call h264_read_mvd_part
    mov r9d, eax                ; mv
    pop r8                      ; bh
    pop rcx                     ; bw
    pop rdx                     ; py
    pop rsi                     ; px
    push rsi
    push rdx
    push rcx
    push r8
    push r9
    mov eax, [rbx + H_SUB_REFS + r13*4]
    push rax
    mov rdi, rbx
    call h264_store_part_mv
    add rsp, 8
    pop r9                      ; mv
    pop r8                      ; bh
    pop rcx                     ; bw
    pop rdx                     ; py
    pop rsi                     ; px
    push r9                     ; packed_mv
    mov rdi, rbx
    mov r9d, [rbx + H_SUB_REFS + r13*4]
    call h264_mc_partition
    add rsp, 8
    pop rcx
    inc ebp
    jmp .p8_p_loop

.p8_sub_next:
    inc r13d
    jmp .p8_sub

    ; --- Inter Residual (CBP + optional mb_qp_delta + Luma + Chroma) ---
.inter_res:
    mov rdi, rbx
    xor esi, esi                ; is_intra = 0
    call h264_read_cbp
    test eax, eax
    js .fail
    mov ecx, eax
    and ecx, 15
    mov [rsp + 16], ecx         ; cbp_luma
    shr eax, 4
    mov [rsp + 20], eax         ; cbp_chroma
    mov [r12 + MBI_CBP_L], cl
    mov [r12 + MBI_CBP_C], al

    or ecx, eax
    jz .ir_qp_zero
    mov rdi, rbx
    call h264_update_qp
    jmp .ir_qp_done
.ir_qp_zero:
    mov dword [rbx + H_LAST_QP_DELTA], 0
.ir_qp_done:
    mov eax, [rbx + H_CUR_QP]
    mov [r12 + MBI_QP], al

    mov rdi, rbx
    mov esi, [rsp + 16]
    call h264_decode_inter_luma_residual

    mov rdi, rbx
    mov esi, [rsp + 20]
    call h264_decode_chroma_residual

    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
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
; RefPicList0 Builder, Slice Header & Slice Decoder
; ============================================================================

; Internal: h264_build_ref_list0(rdi=ctx)
; Populates H_REF_L0 with active DPB slot indices sorted by descending H_FRAME_AGE.
h264_build_ref_list0:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    xor r12d, r12d              ; cnt = 0
    xor ecx, ecx
.collect:
    cmp ecx, [rbx + H_DPB_COUNT]
    jae .sort
    imul rax, rcx, DPB_SLOT_SIZE
    cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    je .c_next
    mov [rbx + H_REF_L0 + r12*4], ecx
    inc r12d
.c_next:
    inc ecx
    jmp .collect

.sort:
    mov [rbx + H_REF_L0_CNT], r12d
    ; Simple insertion sort by descending DPB_AGE (cnt <= 16)
    mov ecx, 1
.s_out:
    cmp ecx, r12d
    jae .check_empty
    mov edx, ecx
.s_in:
    test edx, edx
    jz .s_next
    mov r8d, [rbx + H_REF_L0 + rdx*4 - 4]
    mov r9d, [rbx + H_REF_L0 + rdx*4]
    imul r10, r8, DPB_SLOT_SIZE
    imul r11, r9, DPB_SLOT_SIZE
    mov eax, [rbx + H_DPB_SLOTS + r10 + DPB_AGE]
    cmp eax, [rbx + H_DPB_SLOTS + r11 + DPB_AGE]
    jge .s_next
    mov [rbx + H_REF_L0 + rdx*4 - 4], r9d
    mov [rbx + H_REF_L0 + rdx*4], r8d
    dec edx
    jmp .s_in
.s_next:
    inc ecx
    jmp .s_out

.check_empty:
    test r12d, r12d
    jnz .done
    ; Safety fallback: point ref0 at DPB slot 0
    mov dword [rbx + H_REF_L0], 0
    mov dword [rbx + H_REF_L0_CNT], 1
.done:
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_decode_slice(rdi=ctx, rsi=nal_payload, edx=payload_len, ecx=nal_type, r8d=nal_ref_idc)
; -> rax = 0 ok, -1 err
h264_decode_slice:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24

    mov rbx, rdi
    cmp dword [rbx + H_SPS_VALID], 0
    je .fail
    cmp dword [rbx + H_PPS_VALID], 0
    je .fail

    mov [rbx + H_NAL_TYPE], ecx
    mov [rbx + H_NAL_REF_IDC], r8d

    call h264_rbsp_unescape
    test eax, eax
    jle .fail
    mov rdi, rbx
    mov rsi, [rbx + H_RBSP_PTR]
    mov edx, eax
    call bs_init

    ; --- Parse Slice Header ---
    mov rdi, rbx
    call bs_read_ue             ; first_mb_in_slice
    cmp eax, [rbx + H_MB_COUNT]
    jae .fail
    mov [rbx + H_FIRST_MB], eax

    mov rdi, rbx
    call bs_read_ue             ; slice_type
    cmp eax, 5
    jb .st_ok
    sub eax, 5
.st_ok:
    cmp eax, 0                  ; P-slice
    je .st_valid
    cmp eax, 1                  ; B-slice
    je .st_valid
    cmp eax, 2                  ; I-slice
    jne .fail
.st_valid:
    mov [rbx + H_SLICE_TYPE], eax
    mov dword [rbx + H_W_USE], 0
    mov dword [rbx + H_MMCO_DEL_CNT], 0
    mov dword [rbx + H_CABAC_INIT_IDC], 0

    mov rdi, rbx
    call bs_read_ue             ; pic_parameter_set_id

    mov rdi, rbx
    mov esi, [rbx + H_LOG2_MAX_FNUM]
    call bs_read_bits           ; frame_num
    mov [rbx + H_FRAME_NUM], eax

    ; field_pic_flag if !frame_mbs_only
    xor r12d, r12d              ; field_pic_flag = 0
    cmp dword [rbx + H_FRAME_MBS_ONLY], 0
    jne .chk_idr
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits
    mov r12d, eax
    test eax, eax
    jz .chk_idr
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; bottom_field_flag

.chk_idr:
    cmp dword [rbx + H_NAL_TYPE], 5
    jne .chk_poc
    mov dword [rbx + H_IDR_FLAG], 1
    mov dword [rbx + H_PREV_POC_MSB], 0
    mov dword [rbx + H_PREV_POC_LSB], 0
    mov rdi, rbx
    call bs_read_ue             ; idr_pic_id

.chk_poc:
    mov eax, [rbx + H_POC_TYPE]
    test eax, eax
    jz .poc0
    cmp eax, 1
    jne .poc2
    cmp dword [rbx + H_DELTA_PIC_ZERO], 0
    jne .chk_red
    mov rdi, rbx
    call bs_read_se
    cmp dword [rbx + H_BOT_FIELD_POC], 0
    je .chk_red
    test r12d, r12d
    jnz .chk_red
    mov rdi, rbx
    call bs_read_se
    jmp .chk_red
.poc2:
    mov eax, [rbx + H_FRAME_NUM]
    shl eax, 1
    mov [rbx + H_CUR_POC], eax
    jmp .chk_red
.poc0:
    mov rdi, rbx
    mov esi, [rbx + H_LOG2_MAX_POC]
    call bs_read_bits           ; pic_order_cnt_lsb
    mov r13d, eax               ; lsb
    cmp dword [rbx + H_BOT_FIELD_POC], 0
    je .poc0_calc
    test r12d, r12d
    jnz .poc0_calc
    mov rdi, rbx
    call bs_read_se             ; delta_pic_order_cnt_bottom
.poc0_calc:
    ; ITU-T Section 8.2.1.1 POC Type 0 calculation
    mov ecx, [rbx + H_LOG2_MAX_POC]
    mov r14d, 1
    shl r14d, cl                ; MaxPocLsb
    mov r15d, r14d
    shr r15d, 1                 ; MaxPocLsb / 2
    mov eax, [rbx + H_PREV_POC_MSB]
    mov edx, [rbx + H_PREV_POC_LSB]
    cmp r13d, edx
    jge .poc0_ge
    mov ecx, edx
    sub ecx, r13d
    cmp ecx, r15d
    jl .poc0_set
    add eax, r14d
    jmp .poc0_set
.poc0_ge:
    mov ecx, r13d
    sub ecx, edx
    cmp ecx, r15d
    jle .poc0_set
    sub eax, r14d
.poc0_set:
    lea ecx, [eax + r13d]
    mov [rbx + H_CUR_POC], ecx
    cmp dword [rbx + H_NAL_REF_IDC], 0
    je .chk_red
    mov [rbx + H_PREV_POC_MSB], eax
    mov [rbx + H_PREV_POC_LSB], r13d

.chk_red:
    cmp dword [rbx + H_REDUNDANT_PIC], 0
    je .chk_pb_refs
    mov rdi, rbx
    call bs_read_ue

.chk_pb_refs:
    ; P-slice (0) and B-slice (1) reference list setup
    cmp dword [rbx + H_SLICE_TYPE], 2
    je .ref_marking

    ; B-slice: direct_spatial_mv_pred_flag
    cmp dword [rbx + H_SLICE_TYPE], 1
    jne .pb_def_refs
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits
    mov [rbx + H_DIRECT_SPATIAL], eax

.pb_def_refs:
    mov eax, [rbx + H_DEF_NUM_REF_L0]
    inc eax
    mov [rbx + H_NUM_REF_L0], eax
    mov eax, [rbx + H_DEF_NUM_REF_L1]
    inc eax
    mov [rbx + H_NUM_REF_L1], eax

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; num_ref_idx_active_override_flag
    test eax, eax
    jz .build_refs
    mov rdi, rbx
    call bs_read_ue             ; num_ref_idx_l0_active_minus1
    cmp eax, 15
    jbe .nr0_ok
    mov eax, 15
.nr0_ok:
    inc eax
    mov [rbx + H_NUM_REF_L0], eax
    cmp dword [rbx + H_SLICE_TYPE], 1
    jne .build_refs
    mov rdi, rbx
    call bs_read_ue             ; num_ref_idx_l1_active_minus1
    cmp eax, 15
    jbe .nr1_ok
    mov eax, 15
.nr1_ok:
    inc eax
    mov [rbx + H_NUM_REF_L1], eax

.build_refs:
    mov rdi, rbx
    cmp dword [rbx + H_SLICE_TYPE], 1
    je .build_rl_b
    call h264_build_ref_list0
    jmp .do_rplm
.build_rl_b:
    call h264_build_ref_lists_b

.do_rplm:
    mov rdi, rbx
    xor esi, esi                ; list 0
    call h264_parse_rplm
    test rax, rax
    jnz .fail
    cmp dword [rbx + H_SLICE_TYPE], 1
    jne .chk_weights
    mov rdi, rbx
    mov esi, 1                  ; list 1
    call h264_parse_rplm
    test rax, rax
    jnz .fail

.chk_weights:
    ; pred_weight_table if (weighted_pred && P) || (weighted_bipred==1 && B)
    cmp dword [rbx + H_SLICE_TYPE], 0
    jne .chk_wb
    cmp dword [rbx + H_WEIGHTED_PRED], 0
    je .ref_marking
    mov rdi, rbx
    call h264_parse_pred_weight_table
    jmp .ref_marking
.chk_wb:
    cmp dword [rbx + H_WEIGHTED_BIPRED], 1
    jne .ref_marking
    mov rdi, rbx
    call h264_parse_pred_weight_table

.ref_marking:
    cmp dword [rbx + H_NAL_REF_IDC], 0
    je .cabac_idc
    cmp dword [rbx + H_NAL_TYPE], 5
    jne .non_idr_mark
    mov rdi, rbx
    mov esi, 2                  ; no_output_of_prior_pics + long_term_ref
    call bs_read_bits
    jmp .cabac_idc
.non_idr_mark:
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; adaptive_ref_pic_marking_mode_flag
    test eax, eax
    jz .cabac_idc
.mmco_loop:
    cmp dword [rbx + H_BS_EOF], 0
    jne .fail
    mov rdi, rbx
    call bs_read_ue             ; memory_management_control_operation
    test eax, eax
    jz .cabac_idc
    cmp eax, 1
    je .mmco_1
    cmp eax, 5
    je .mmco_loop
    cmp eax, 3
    je .mmco_2ue
    cmp eax, 6
    ja .cabac_idc
    mov rdi, rbx
    call bs_read_ue
    jmp .mmco_loop
.mmco_1:
    ; Record short-term picNum to mark unused in h264_dpb_store
    mov rdi, rbx
    call bs_read_ue             ; difference_of_pic_nums_minus1
    inc eax
    mov ecx, [rbx + H_LOG2_MAX_FNUM]
    mov edx, 1
    shl edx, cl                 ; MaxFrameNum
    dec edx                     ; mask
    mov ecx, [rbx + H_FRAME_NUM]
    sub ecx, eax
    and ecx, edx                ; target frame_num
    mov eax, [rbx + H_MMCO_DEL_CNT]
    cmp eax, 16
    jae .mmco_loop
    mov [rbx + H_MMCO_DEL_PIC + rax*4], ecx
    inc dword [rbx + H_MMCO_DEL_CNT]
    jmp .mmco_loop
.mmco_2ue:
    mov rdi, rbx
    call bs_read_ue
    mov rdi, rbx
    call bs_read_ue
    jmp .mmco_loop

.cabac_idc:
    cmp dword [rbx + H_ENTROPY_MODE], 0
    je .slice_qp
    cmp dword [rbx + H_SLICE_TYPE], 2
    je .slice_qp
    mov rdi, rbx
    call bs_read_ue             ; cabac_init_idc (0..2)
    cmp eax, 2
    jbe .cidc_ok
    mov eax, 2
.cidc_ok:
    mov [rbx + H_CABAC_INIT_IDC], eax

.slice_qp:
    mov rdi, rbx
    call bs_read_se             ; slice_qp_delta
    add eax, 26
    add eax, [rbx + H_INIT_QP_M26]
    test eax, eax
    jns .sq_hi
    xor eax, eax
.sq_hi:
    cmp eax, 51
    jle .sq_ok
    mov eax, 51
.sq_ok:
    mov [rbx + H_SLICE_QP], eax
    mov [rbx + H_CUR_QP], eax

    ; Deblocking filter parameters
    mov dword [rbx + H_DEBLOCK_IDC], 0
    mov dword [rbx + H_ALPHA_OFF], 0
    mov dword [rbx + H_BETA_OFF], 0
    cmp dword [rbx + H_DEBLOCK_CTRL], 0
    je .mb_loop_init
    mov rdi, rbx
    call bs_read_ue             ; disable_deblocking_filter_idc
    cmp eax, 2
    ja .fail
    mov [rbx + H_DEBLOCK_IDC], eax
    cmp eax, 1
    je .mb_loop_init
    mov rdi, rbx
    call bs_read_se             ; slice_alpha_c0_offset_div2
    shl eax, 1
    mov [rbx + H_ALPHA_OFF], eax
    mov rdi, rbx
    call bs_read_se             ; slice_beta_offset_div2
    shl eax, 1
    mov [rbx + H_BETA_OFF], eax

.mb_loop_init:
    cmp dword [rbx + H_BS_EOF], 0
    jne .fail

    inc dword [rbx + H_SLICE_ID]
    mov dword [rbx + H_LAST_QP_DELTA], 0
    mov r12d, [rbx + H_FIRST_MB] ; cur mb_idx
    mov r13d, [rbx + H_MB_COUNT]

    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .cabac_slice_loop

.mb_loop:
    cmp r12d, r13d
    jae .slice_done
    cmp dword [rbx + H_BS_EOF], 0
    jne .slice_done

    ; P/B-slice CAVLC: decode mb_skip_run
    cmp dword [rbx + H_SLICE_TYPE], 2
    je .dec_i_mb

    mov rdi, rbx
    call bs_read_ue             ; mb_skip_run
    mov r14d, eax
.skip_loop:
    test r14d, r14d
    jz .after_skip
    cmp r12d, r13d
    jae .slice_done
    mov rdi, rbx
    mov esi, r12d
    call h264_setup_mb
    mov rdi, rbx
    cmp dword [rbx + H_SLICE_TYPE], 1
    je .cavlc_bskip
    call h264_decode_p_skip_mb
    jmp .cavlc_skip_n
.cavlc_bskip:
    call h264_decode_b_skip_mb
.cavlc_skip_n:
    inc r12d
    dec r14d
    jmp .skip_loop

.after_skip:
    cmp r12d, r13d
    jae .slice_done
    mov eax, [rbx + H_BS_BITPOS]
    cmp eax, [rbx + H_BS_DATALEN]
    jae .slice_done

    mov rdi, rbx
    mov esi, r12d
    call h264_setup_mb
    mov rdi, rbx
    call bs_read_ue             ; p_mb_type or b_mb_type
    mov rdi, rbx
    mov esi, eax
    cmp dword [rbx + H_SLICE_TYPE], 1
    je .cavlc_bmb
    call h264_decode_p_mb
    jmp .cavlc_pb_chk
.cavlc_bmb:
    call h264_decode_b_mb
.cavlc_pb_chk:
    test rax, rax
    jnz .fail
    inc r12d
    jmp .mb_loop

.dec_i_mb:
    mov rdi, rbx
    mov esi, r12d
    call h264_setup_mb
    mov rdi, rbx
    call bs_read_ue             ; i_mb_type
    mov rdi, rbx
    mov esi, eax
    call h264_decode_intra_mb
    test rax, rax
    jnz .fail
    inc r12d
    mov eax, [rbx + H_BS_BITPOS]
    cmp eax, [rbx + H_BS_DATALEN]
    jb .mb_loop
    jmp .slice_done

    ; --- CABAC Slice MB Loop (I, P, B) ---
.cabac_slice_loop:
    mov rdi, rbx
    call cabac_init
.cabac_mb_loop:
    cmp r12d, r13d
    jae .slice_done
    mov rdi, rbx
    mov esi, r12d
    call h264_setup_mb

    mov eax, [rbx + H_SLICE_TYPE]
    cmp eax, 2
    je .cab_i_mb

    ; P or B slice: decode mb_skip_flag
    mov rdi, rbx
    call cabac_dec_mb_skip
    test eax, eax
    jz .cab_coded_pb

    mov rdi, rbx
    cmp dword [rbx + H_SLICE_TYPE], 1
    je .cab_bskip
    call h264_decode_p_skip_mb
    jmp .cab_eos
.cab_bskip:
    call h264_decode_b_skip_mb
    jmp .cab_eos

.cab_coded_pb:
    mov rdi, rbx
    call cabac_dec_mb_type
    test eax, eax
    js .fail
    mov rdi, rbx
    mov esi, eax
    cmp dword [rbx + H_SLICE_TYPE], 1
    je .cab_b_mb
    call h264_decode_p_mb
    jmp .cab_chk_err
.cab_b_mb:
    call h264_decode_b_mb
    jmp .cab_chk_err

.cab_i_mb:
    mov rdi, rbx
    call cabac_dec_mb_type
    test eax, eax
    js .fail
    mov rdi, rbx
    mov esi, eax
    call h264_decode_intra_mb
.cab_chk_err:
    test rax, rax
    jnz .fail

.cab_eos:
    inc r12d
    mov rdi, rbx
    call cabac_dec_terminate    ; end_of_slice_flag
    test eax, eax
    jz .cabac_mb_loop

.slice_done:
    mov dword [rbx + H_DECODED_SLICE], 1
    mov eax, [rbx + H_NAL_REF_IDC]
    mov [rbx + H_LAST_REF_IDC], eax
    mov eax, [rbx + H_FRAME_NUM]
    mov [rbx + H_LAST_FRAME_NUM], eax
    mov eax, [rbx + H_CUR_POC]
    mov [rbx + H_LAST_POC], eax
    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; In-Loop Deblocking Filter (ITU-T H.264 Section 8.7)
; ============================================================================

; Internal: h264_deblock_luma_seg(rdi=q0_ptr, rsi=step, rdx=line_step,
;                                 ecx=alpha, r8d=beta, r9d=packed_bs_tc0 [(bs<<8)|tc0])
; Filters 4 samples along one 4-pixel luma edge segment.
h264_deblock_luma_seg:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    ; [rsp+0]  = alpha, [rsp+4]  = beta
    ; [rsp+8]  = bs, [rsp+12] = tc0
    ; [rsp+16] = p0, [rsp+20] = p1, [rsp+24] = p2, [rsp+28] = p3
    ; [rsp+32] = q0, [rsp+36] = q1, [rsp+40] = q2, [rsp+44] = q3
    ; [rsp+48] = ap, [rsp+52] = aq

    mov rbx, rdi                ; q0_ptr
    mov r12, rsi                ; step (1 or stride)
    mov r13, rdx                ; line_step (stride or 1)
    mov [rsp + 0], ecx          ; alpha
    mov [rsp + 4], r8d          ; beta
    mov eax, r9d
    and eax, 0xFF
    mov [rsp + 12], eax         ; tc0
    mov eax, r9d
    shr eax, 8
    mov [rsp + 8], eax          ; bs

    xor r14d, r14d              ; i = 0..3
.loop:
    cmp r14d, 4
    jae .done

    ; Load p0, p1, p2, q0, q1, q2
    mov r8, rbx
    sub r8, r12
    movzx eax, byte [r8]        ; p0
    mov [rsp + 16], eax
    sub r8, r12
    movzx ecx, byte [r8]        ; p1
    mov [rsp + 20], ecx
    sub r8, r12
    movzx edx, byte [r8]        ; p2
    mov [rsp + 24], edx
    sub r8, r12
    movzx r9d, byte [r8]        ; p3
    mov [rsp + 28], r9d

    movzx r9d, byte [rbx]       ; q0
    mov [rsp + 32], r9d
    mov r8, rbx
    add r8, r12
    movzx r10d, byte [r8]       ; q1
    mov [rsp + 36], r10d
    add r8, r12
    movzx r11d, byte [r8]       ; q2
    mov [rsp + 40], r11d
    add r8, r12
    movzx r15d, byte [r8]       ; q3
    mov [rsp + 44], r15d

    ; Check |p0 - q0| < alpha
    mov r15d, eax
    sub r15d, r9d
    jns .d0
    neg r15d
.d0:
    cmp r15d, [rsp + 0]
    jge .next
    ; Check |p1 - p0| < beta
    mov r8d, ecx
    sub r8d, eax
    jns .d1
    neg r8d
.d1:
    cmp r8d, [rsp + 4]
    jge .next
    ; Check |q1 - q0| < beta
    mov r8d, r10d
    sub r8d, r9d
    jns .d2
    neg r8d
.d2:
    cmp r8d, [rsp + 4]
    jge .next

    ; ap = |p2 - p0| < beta, aq = |q2 - q0| < beta
    mov r8d, edx
    sub r8d, eax
    jns .dap
    neg r8d
.dap:
    xor edx, edx
    cmp r8d, [rsp + 4]
    setl dl
    mov [rsp + 48], edx         ; ap

    mov r8d, r11d
    sub r8d, r9d
    jns .daq
    neg r8d
.daq:
    xor edx, edx
    cmp r8d, [rsp + 4]
    setl dl
    mov [rsp + 52], edx         ; aq

    cmp dword [rsp + 8], 4
    je .strong

    ; --- Normal filter (bS = 1..3) ---
    mov r8d, [rsp + 12]         ; tc0
    mov r11d, r8d
    add r11d, [rsp + 48]
    add r11d, [rsp + 52]        ; tc = tc0 + ap + aq

    ; delta = clip3(-tc, tc, (((q0 - p0) << 2) + (p1 - q1) + 4) >> 3)
    mov eax, [rsp + 32]
    sub eax, [rsp + 16]
    shl eax, 2
    add eax, [rsp + 20]
    sub eax, [rsp + 36]
    add eax, 4
    sar eax, 3
    mov edx, r11d
    neg edx
    cmp eax, edx
    jge .dl_hi
    mov eax, edx
.dl_hi:
    cmp eax, r11d
    jle .dl_ok
    mov eax, r11d
.dl_ok:
    ; p0' = clip(p0 + delta), q0' = clip(q0 - delta)
    mov ecx, [rsp + 16]
    add ecx, eax
    test ecx, ecx
    jns .p0h
    xor ecx, ecx
.p0h:
    cmp ecx, 255
    jle .p0s
    mov ecx, 255
.p0s:
    mov r9, rbx
    sub r9, r12
    mov [r9], cl

    mov ecx, [rsp + 32]
    sub ecx, eax
    test ecx, ecx
    jns .q0h
    xor ecx, ecx
.q0h:
    cmp ecx, 255
    jle .q0s
    mov ecx, 255
.q0s:
    mov [rbx], cl

    ; If ap && tc0 > 0: filter p1
    cmp dword [rsp + 48], 0
    je .chk_aq
    test r8d, r8d
    jz .chk_aq
    mov eax, [rsp + 16]
    add eax, [rsp + 32]
    inc eax
    sar eax, 1
    add eax, [rsp + 24]
    mov edx, [rsp + 20]
    shl edx, 1
    sub eax, edx
    sar eax, 1
    mov edx, r8d
    neg edx
    cmp eax, edx
    jge .dp_hi
    mov eax, edx
.dp_hi:
    cmp eax, r8d
    jle .dp_ok
    mov eax, r8d
.dp_ok:
    add eax, [rsp + 20]
    mov r9, rbx
    sub r9, r12
    sub r9, r12
    mov [r9], al

.chk_aq:
    cmp dword [rsp + 52], 0
    je .next
    test r8d, r8d
    jz .next
    mov eax, [rsp + 16]
    add eax, [rsp + 32]
    inc eax
    sar eax, 1
    add eax, [rsp + 40]
    mov edx, [rsp + 36]
    shl edx, 1
    sub eax, edx
    sar eax, 1
    mov edx, r8d
    neg edx
    cmp eax, edx
    jge .dq_hi
    mov eax, edx
.dq_hi:
    cmp eax, r8d
    jle .dq_ok
    mov eax, r8d
.dq_ok:
    add eax, [rsp + 36]
    mov r9, rbx
    add r9, r12
    mov [r9], al
    jmp .next

    ; --- Strong filter (bS == 4) ---
.strong:
    ; small_gap = (|p0 - q0| < ((alpha >> 2) + 2))
    mov eax, [rsp + 0]
    shr eax, 2
    add eax, 2
    cmp r15d, eax
    setl cl
    movzx ecx, cl               ; small_gap

    ; P side
    test ecx, ecx
    jz .sp_weak
    cmp dword [rsp + 48], 0
    je .sp_weak
    ; p0' = (p2 + 2*p1 + 2*p0 + 2*q0 + q1 + 4) >> 3
    mov eax, [rsp + 20]
    add eax, [rsp + 16]
    add eax, [rsp + 32]
    shl eax, 1
    add eax, [rsp + 24]
    add eax, [rsp + 36]
    add eax, 4
    shr eax, 3
    mov r9, rbx
    sub r9, r12
    mov [r9], al
    ; p1' = (p2 + p1 + p0 + q0 + 2) >> 2
    mov eax, [rsp + 24]
    add eax, [rsp + 20]
    add eax, [rsp + 16]
    add eax, [rsp + 32]
    add eax, 2
    shr eax, 2
    sub r9, r12
    mov [r9], al
    ; p2' = (2*p3 + 3*p2 + p1 + p0 + q0 + 4) >> 3
    mov eax, [rsp + 28]
    shl eax, 1
    mov edx, [rsp + 24]
    imul edx, 3
    add eax, edx
    add eax, [rsp + 20]
    add eax, [rsp + 16]
    add eax, [rsp + 32]
    add eax, 4
    shr eax, 3
    sub r9, r12
    mov [r9], al
    jmp .sq_side

.sp_weak:
    mov eax, [rsp + 20]
    shl eax, 1
    add eax, [rsp + 16]
    add eax, [rsp + 36]
    add eax, 2
    shr eax, 2
    mov r9, rbx
    sub r9, r12
    mov [r9], al

.sq_side:
    test ecx, ecx
    jz .sq_weak
    cmp dword [rsp + 52], 0
    je .sq_weak
    ; q0' = (p1 + 2*p0 + 2*q0 + 2*q1 + q2 + 4) >> 3
    mov eax, [rsp + 16]
    add eax, [rsp + 32]
    add eax, [rsp + 36]
    shl eax, 1
    add eax, [rsp + 20]
    add eax, [rsp + 40]
    add eax, 4
    shr eax, 3
    mov [rbx], al
    ; q1' = (p0 + q0 + q1 + q2 + 2) >> 2
    mov eax, [rsp + 16]
    add eax, [rsp + 32]
    add eax, [rsp + 36]
    add eax, [rsp + 40]
    add eax, 2
    shr eax, 2
    mov r9, rbx
    add r9, r12
    mov [r9], al
    ; q2' = (2*q3 + 3*q2 + q1 + q0 + p0 + 4) >> 3
    mov eax, [rsp + 44]
    shl eax, 1
    mov edx, [rsp + 40]
    imul edx, 3
    add eax, edx
    add eax, [rsp + 36]
    add eax, [rsp + 32]
    add eax, [rsp + 16]
    add eax, 4
    shr eax, 3
    add r9, r12
    mov [r9], al
    jmp .next

.sq_weak:
    mov eax, [rsp + 36]
    shl eax, 1
    add eax, [rsp + 32]
    add eax, [rsp + 20]
    add eax, 2
    shr eax, 2
    mov [rbx], al

.next:
    add rbx, r13
    inc r14d
    jmp .loop

.done:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_deblock_chroma_seg(rdi=q0_ptr, rsi=step, rdx=line_step,
;                                   ecx=alpha, r8d=beta, r9d=packed_bs_tc0)
; Filters 2 samples along one chroma edge segment.
h264_deblock_chroma_seg:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi                ; step
    mov r13, rdx                ; line_step
    mov r14d, r9d
    shr r14d, 8                 ; bs
    and r9d, 0xFF               ; tc0
    inc r9d                     ; tc = tc0 + 1

    xor r15d, r15d              ; i = 0..1
.cloop:
    cmp r15d, 2
    jae .cdone
    mov r10, rbx
    sub r10, r12
    movzx eax, byte [r10]       ; p0
    sub r10, r12
    movzx r11d, byte [r10]      ; p1
    movzx edx, byte [rbx]       ; q0
    mov r10, rbx
    add r10, r12
    movzx edi, byte [r10]       ; q1

    ; Threshold checks
    mov esi, eax
    sub esi, edx
    jns .cd0
    neg esi
.cd0:
    cmp esi, ecx
    jge .cnext
    mov esi, r11d
    sub esi, eax
    jns .cd1
    neg esi
.cd1:
    cmp esi, r8d
    jge .cnext
    mov esi, edi
    sub esi, edx
    jns .cd2
    neg esi
.cd2:
    cmp esi, r8d
    jge .cnext

    cmp r14d, 4
    je .cstrong
    ; Normal chroma filter
    mov esi, edx
    sub esi, eax
    shl esi, 2
    add esi, r11d
    sub esi, edi
    add esi, 4
    sar esi, 3
    mov r10d, r9d
    neg r10d
    cmp esi, r10d
    jge .cd_hi
    mov esi, r10d
.cd_hi:
    cmp esi, r9d
    jle .cd_ok
    mov esi, r9d
.cd_ok:
    add eax, esi
    test eax, eax
    jns .cp0h
    xor eax, eax
.cp0h:
    cmp eax, 255
    jle .cp0s
    mov eax, 255
.cp0s:
    mov r10, rbx
    sub r10, r12
    mov [r10], al
    sub edx, esi
    test edx, edx
    jns .cq0h
    xor edx, edx
.cq0h:
    cmp edx, 255
    jle .cq0s
    mov edx, 255
.cq0s:
    mov [rbx], dl
    jmp .cnext

.cstrong:
    lea esi, [r11d*2 + eax]
    add esi, edi
    add esi, 2
    shr esi, 2
    mov r10, rbx
    sub r10, r12
    mov [r10], sil
    lea esi, [edi*2 + edx]
    add esi, r11d
    add esi, 2
    shr esi, 2
    mov [rbx], sil

.cnext:
    add rbx, r13
    inc r15d
    jmp .cloop

.cdone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_calc_bs(rdi=mbP, rsi=mbQ, edx=p_ras, ecx=q_ras, r8d=is_mb_edge) -> eax (0..4)
h264_calc_bs:
    movzx eax, byte [rdi + MBI_IS_INTRA]
    or al, [rsi + MBI_IS_INTRA]
    jz .inter
    mov eax, 3
    test r8d, r8d
    jz .ret
    mov eax, 4
    ret
.inter:
    movzx eax, byte [rdi + MBI_NZ_Y + rdx]
    or al, [rsi + MBI_NZ_Y + rcx]
    jz .mv_chk
    mov eax, 2
    ret
.mv_chk:
    mov al, [rdi + MBI_REF + rdx]
    cmp al, [rsi + MBI_REF + rcx]
    jne .ret1
    mov r9d, [rdi + MBI_MV + rdx*4]
    mov r10d, [rsi + MBI_MV + rcx*4]
    movsx eax, r9w
    movsx r11d, r10w
    sub eax, r11d
    jns .dx_ok
    neg eax
.dx_ok:
    cmp eax, 4
    jge .ret1
    sar r9d, 16
    sar r10d, 16
    sub r9d, r10d
    jns .dy_ok
    neg r9d
.dy_ok:
    cmp r9d, 4
    jge .ret1
    xor eax, eax
    ret
.ret1:
    mov eax, 1
.ret:
    ret

; Internal: h264_deblock_frame(rdi=ctx)
h264_deblock_frame:
    cmp dword [rdi + H_DEBLOCK_IDC], 1
    je .ret_early
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64
    ; [rsp+0]  = mb_y, [rsp+4]  = mb_x
    ; [rsp+8]  = mbQ ptr, [rsp+16] = mbP ptr
    ; [rsp+24] = alpha, [rsp+28] = beta, [rsp+32] = idxA
    ; [rsp+36] = c_alpha, [rsp+40] = c_beta, [rsp+44] = c_idxA
    ; [rsp+48] = edge (0..3)

    mov rbx, rdi
    mov dword [rsp + 0], 0
.y_loop:
    mov eax, [rsp + 0]
    cmp eax, [rbx + H_MB_H]
    jae .done
    mov dword [rsp + 4], 0
.x_loop:
    mov eax, [rsp + 4]
    cmp eax, [rbx + H_MB_W]
    jae .y_next

    mov eax, [rsp + 0]
    imul eax, [rbx + H_MB_W]
    add eax, [rsp + 4]
    shl rax, MBI_SHIFT
    add rax, [rbx + H_MBINFO_PTR]
    mov [rsp + 8], rax          ; mbQ

    ; --- Vertical edges e = 0..3 (x = e*4) ---
    mov dword [rsp + 48], 0
.ve_loop:
    mov r12d, [rsp + 48]        ; e
    cmp r12d, 4
    jae .he_start
    mov r13, [rsp + 8]          ; mbQ
    mov r14, r13                ; mbP = mbQ (internal edge)
    test r12d, r12d
    jnz .ve_qp
    cmp dword [rsp + 4], 0
    je .ve_next
    lea r14, [r13 - MBI_SIZE]   ; left MB
    cmp dword [rbx + H_DEBLOCK_IDC], 2
    jne .ve_qp
    mov ax, [r14 + MBI_SLICE_ID]
    cmp ax, [r13 + MBI_SLICE_ID]
    jne .ve_next
.ve_qp:
    mov [rsp + 16], r14
    ; Compute luma alpha/beta/idxA
    movzx eax, byte [r14 + MBI_QP]
    movzx ecx, byte [r13 + MBI_QP]
    lea r15d, [eax + ecx + 1]
    shr r15d, 1                 ; qpAv
    mov eax, r15d
    add eax, [rbx + H_ALPHA_OFF]
    test eax, eax
    jns .va_h
    xor eax, eax
.va_h:
    cmp eax, 51
    jle .va_ok
    mov eax, 51
.va_ok:
    mov [rsp + 32], eax
    lea r8, [rel h264_alpha_tbl]
    movzx eax, byte [r8 + rax]
    mov [rsp + 24], eax         ; alpha
    mov eax, r15d
    add eax, [rbx + H_BETA_OFF]
    test eax, eax
    jns .vb_h
    xor eax, eax
.vb_h:
    cmp eax, 51
    jle .vb_ok
    mov eax, 51
.vb_ok:
    lea r8, [rel h264_beta_tbl]
    movzx eax, byte [r8 + rax]
    mov [rsp + 28], eax         ; beta

    ; Compute chroma alpha/beta/idxA (only needed for e==0 or e==2)
    test r12d, 1
    jnz .ve_segs
    movzx eax, byte [r14 + MBI_QP]
    add eax, [rbx + H_CHROMA_QP_OFF]
    test eax, eax
    jns .vcp1
    xor eax, eax
.vcp1:
    cmp eax, 51
    jle .vcp2
    mov eax, 51
.vcp2:
    lea r8, [rel h264_chroma_qp]
    movzx r15d, byte [r8 + rax]
    movzx eax, byte [r13 + MBI_QP]
    add eax, [rbx + H_CHROMA_QP_OFF]
    test eax, eax
    jns .vcq1
    xor eax, eax
.vcq1:
    cmp eax, 51
    jle .vcq2
    mov eax, 51
.vcq2:
    movzx eax, byte [r8 + rax]
    lea r15d, [r15d + eax + 1]
    shr r15d, 1                 ; qpcAv
    mov eax, r15d
    add eax, [rbx + H_ALPHA_OFF]
    test eax, eax
    jns .vca_h
    xor eax, eax
.vca_h:
    cmp eax, 51
    jle .vca_ok
    mov eax, 51
.vca_ok:
    mov [rsp + 44], eax
    lea r8, [rel h264_alpha_tbl]
    movzx eax, byte [r8 + rax]
    mov [rsp + 36], eax
    mov eax, r15d
    add eax, [rbx + H_BETA_OFF]
    test eax, eax
    jns .vcb_h
    xor eax, eax
.vcb_h:
    cmp eax, 51
    jle .vcb_ok
    mov eax, 51
.vcb_ok:
    lea r8, [rel h264_beta_tbl]
    movzx eax, byte [r8 + rax]
    mov [rsp + 40], eax

.ve_segs:
    xor r15d, r15d              ; seg k = 0..3 (row = k*4)
.ve_k:
    cmp r15d, 4
    jae .ve_next
    ; p_ras = k*4 + ((e==0) ? 3 : e-1), q_ras = k*4 + e
    mov edx, r15d
    shl edx, 2
    mov ecx, edx
    add ecx, r12d               ; q_ras
    test r12d, r12d
    jz .ve_p3
    lea edx, [edx + r12d - 1]
    xor r8d, r8d
    jmp .ve_bs
.ve_p3:
    add edx, 3
    mov r8d, 1
.ve_bs:
    mov rdi, [rsp + 16]
    mov rsi, [rsp + 8]
    call h264_calc_bs
    test eax, eax
    jz .ve_kn
    push rax                    ; save bs
    ; tc0 lookup for luma
    xor r9d, r9d
    cmp eax, 4
    je .ve_lpack
    mov ecx, [rsp + 32 + 8]     ; idxA
    imul ecx, 3
    lea ecx, [ecx + eax - 1]
    lea r8, [rel h264_tc0_tbl]
    movzx r9d, byte [r8 + rcx]
.ve_lpack:
    shl eax, 8
    or r9d, eax                 ; (bs<<8) | tc0

    ; q0_ptr = cur_y + (mb_y*16 + k*4)*y_stride + mb_x*16 + e*4
    mov eax, [rsp + 0 + 8]
    shl eax, 4
    lea eax, [eax + r15d*4]
    mov edx, [rbx + H_Y_STRIDE]
    imul rax, rdx
    mov ecx, [rsp + 4 + 8]
    shl ecx, 4
    lea ecx, [ecx + r12d*4]
    add rax, rcx
    lea rdi, [rax]
    add rdi, [rbx + H_CUR_Y]
    mov rsi, 1                  ; step = 1
    mov ecx, [rsp + 24 + 8]     ; alpha
    mov r8d, [rsp + 28 + 8]     ; beta
    call h264_deblock_luma_seg

    pop rax                     ; bs
    ; Chroma vertical edge (only e==0 or e==2)
    test r12d, 1
    jnz .ve_kn
    xor r9d, r9d
    cmp eax, 4
    je .ve_cpack
    mov ecx, [rsp + 44]
    imul ecx, 3
    lea ecx, [ecx + eax - 1]
    lea r8, [rel h264_tc0_tbl]
    movzx r9d, byte [r8 + rcx]
.ve_cpack:
    shl eax, 8
    or r9d, eax
    push r9
    ; uv_off = (mb_y*8 + k*2)*uv_stride + mb_x*8 + (e>>1)*4
    mov eax, [rsp + 0 + 8]
    shl eax, 3
    lea eax, [eax + r15d*2]
    mov edx, [rbx + H_UV_STRIDE]
    imul rax, rdx
    mov ecx, [rsp + 4 + 8]
    shl ecx, 3
    mov edi, r12d
    shl edi, 1                  ; (e>>1)*4 == e*2 for even e
    add ecx, edi
    add rax, rcx
    push rax                    ; save uv_off
    mov rdi, [rbx + H_CUR_U]
    add rdi, rax
    mov rsi, 1
    mov ecx, [rsp + 36 + 16]
    mov r8d, [rsp + 40 + 16]
    call h264_deblock_chroma_seg
    pop rax
    pop r9
    mov rdi, [rbx + H_CUR_V]
    add rdi, rax
    mov rsi, 1
    mov edx, [rbx + H_UV_STRIDE]
    mov ecx, [rsp + 36]
    mov r8d, [rsp + 40]
    call h264_deblock_chroma_seg

.ve_kn:
    inc r15d
    jmp .ve_k
.ve_next:
    inc dword [rsp + 48]
    jmp .ve_loop

    ; --- Horizontal edges e = 0..3 (y = e*4) ---
.he_start:
    mov dword [rsp + 48], 0
.he_loop:
    mov r12d, [rsp + 48]        ; e
    cmp r12d, 4
    jae .x_next
    mov r13, [rsp + 8]          ; mbQ
    mov r14, r13                ; mbP = mbQ
    test r12d, r12d
    jnz .he_qp
    cmp dword [rsp + 0], 0
    je .he_next
    mov eax, [rbx + H_MB_W]
    shl rax, MBI_SHIFT
    sub r14, rax                ; top MB
    cmp dword [rbx + H_DEBLOCK_IDC], 2
    jne .he_qp
    mov ax, [r14 + MBI_SLICE_ID]
    cmp ax, [r13 + MBI_SLICE_ID]
    jne .he_next
.he_qp:
    mov [rsp + 16], r14
    movzx eax, byte [r14 + MBI_QP]
    movzx ecx, byte [r13 + MBI_QP]
    lea r15d, [eax + ecx + 1]
    shr r15d, 1
    mov eax, r15d
    add eax, [rbx + H_ALPHA_OFF]
    test eax, eax
    jns .ha_h
    xor eax, eax
.ha_h:
    cmp eax, 51
    jle .ha_ok
    mov eax, 51
.ha_ok:
    mov [rsp + 32], eax
    lea r8, [rel h264_alpha_tbl]
    movzx eax, byte [r8 + rax]
    mov [rsp + 24], eax
    mov eax, r15d
    add eax, [rbx + H_BETA_OFF]
    test eax, eax
    jns .hb_h
    xor eax, eax
.hb_h:
    cmp eax, 51
    jle .hb_ok
    mov eax, 51
.hb_ok:
    lea r8, [rel h264_beta_tbl]
    movzx eax, byte [r8 + rax]
    mov [rsp + 28], eax

    test r12d, 1
    jnz .he_segs
    movzx eax, byte [r14 + MBI_QP]
    add eax, [rbx + H_CHROMA_QP_OFF]
    test eax, eax
    jns .hcp1
    xor eax, eax
.hcp1:
    cmp eax, 51
    jle .hcp2
    mov eax, 51
.hcp2:
    lea r8, [rel h264_chroma_qp]
    movzx r15d, byte [r8 + rax]
    movzx eax, byte [r13 + MBI_QP]
    add eax, [rbx + H_CHROMA_QP_OFF]
    test eax, eax
    jns .hcq1
    xor eax, eax
.hcq1:
    cmp eax, 51
    jle .hcq2
    mov eax, 51
.hcq2:
    movzx eax, byte [r8 + rax]
    lea r15d, [r15d + eax + 1]
    shr r15d, 1
    mov eax, r15d
    add eax, [rbx + H_ALPHA_OFF]
    test eax, eax
    jns .hca_h
    xor eax, eax
.hca_h:
    cmp eax, 51
    jle .hca_ok
    mov eax, 51
.hca_ok:
    mov [rsp + 44], eax
    lea r8, [rel h264_alpha_tbl]
    movzx eax, byte [r8 + rax]
    mov [rsp + 36], eax
    mov eax, r15d
    add eax, [rbx + H_BETA_OFF]
    test eax, eax
    jns .hcb_h
    xor eax, eax
.hcb_h:
    cmp eax, 51
    jle .hcb_ok
    mov eax, 51
.hcb_ok:
    lea r8, [rel h264_beta_tbl]
    movzx eax, byte [r8 + rax]
    mov [rsp + 40], eax

.he_segs:
    xor r15d, r15d              ; seg k = 0..3 (col = k*4)
.he_k:
    cmp r15d, 4
    jae .he_next
    ; q_ras = e*4 + k; p_ras = (e==0) ? (12 + k) : ((e-1)*4 + k)
    mov ecx, r12d
    shl ecx, 2
    add ecx, r15d
    test r12d, r12d
    jz .he_p12
    lea edx, [r12d - 1]
    shl edx, 2
    add edx, r15d
    xor r8d, r8d
    jmp .he_bs
.he_p12:
    lea edx, [r15d + 12]
    mov r8d, 1
.he_bs:
    mov rdi, [rsp + 16]
    mov rsi, [rsp + 8]
    call h264_calc_bs
    test eax, eax
    jz .he_kn
    push rax
    xor r9d, r9d
    cmp eax, 4
    je .he_lpack
    mov ecx, [rsp + 32 + 8]
    imul ecx, 3
    lea ecx, [ecx + eax - 1]
    lea r8, [rel h264_tc0_tbl]
    movzx r9d, byte [r8 + rcx]
.he_lpack:
    shl eax, 8
    or r9d, eax

    ; q0_ptr = cur_y + (mb_y*16 + e*4)*y_stride + mb_x*16 + k*4
    mov eax, [rsp + 0 + 8]
    shl eax, 4
    lea eax, [eax + r12d*4]
    mov esi, [rbx + H_Y_STRIDE]
    imul rax, rsi
    mov ecx, [rsp + 4 + 8]
    shl ecx, 4
    lea ecx, [ecx + r15d*4]
    add rax, rcx
    mov rdi, [rbx + H_CUR_Y]
    add rdi, rax
    mov rdx, 1                  ; line_step = 1
    mov ecx, [rsp + 24 + 8]
    mov r8d, [rsp + 28 + 8]
    call h264_deblock_luma_seg

    pop rax
    test r12d, 1
    jnz .he_kn
    xor r9d, r9d
    cmp eax, 4
    je .he_cpack
    mov ecx, [rsp + 44]
    imul ecx, 3
    lea ecx, [ecx + eax - 1]
    lea r8, [rel h264_tc0_tbl]
    movzx r9d, byte [r8 + rcx]
.he_cpack:
    shl eax, 8
    or r9d, eax
    push r9
    ; uv_off = (mb_y*8 + e*2)*uv_stride + mb_x*8 + k*2
    mov eax, [rsp + 0 + 8]
    shl eax, 3
    lea eax, [eax + r12d*2]
    mov esi, [rbx + H_UV_STRIDE]
    imul rax, rsi
    mov ecx, [rsp + 4 + 8]
    shl ecx, 3
    lea ecx, [ecx + r15d*2]
    add rax, rcx
    push rax
    mov rdi, [rbx + H_CUR_U]
    add rdi, rax
    mov rdx, 1
    mov ecx, [rsp + 36 + 16]
    mov r8d, [rsp + 40 + 16]
    call h264_deblock_chroma_seg
    pop rax
    pop r9
    mov rdi, [rbx + H_CUR_V]
    add rdi, rax
    mov esi, [rbx + H_UV_STRIDE]
    mov rdx, 1
    mov ecx, [rsp + 36]
    mov r8d, [rsp + 40]
    call h264_deblock_chroma_seg

.he_kn:
    inc r15d
    jmp .he_k
.he_next:
    inc dword [rsp + 48]
    jmp .he_loop

.x_next:
    inc dword [rsp + 4]
    jmp .x_loop
.y_next:
    inc dword [rsp + 0]
    jmp .y_loop

.done:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_early:
    ret

; ============================================================================
; DPB Sliding-Window Reference Frame Update
; ============================================================================

; Internal: h264_dpb_store(rdi=ctx)
; Stores H_CUR_Y/U/V into DPB by zero-copy pointer swap with free/oldest slot.
h264_dpb_store:
    push rbx
    mov rbx, rdi
    cmp dword [rbx + H_LAST_REF_IDC], 0
    je .done

    ; On IDR, clear all existing DPB slots
    cmp dword [rbx + H_IDR_FLAG], 0
    je .apply_mmco
    xor ecx, ecx
.clr_idr:
    cmp ecx, [rbx + H_DPB_COUNT]
    jae .find_slot
    imul rax, rcx, DPB_SLOT_SIZE
    mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    inc ecx
    jmp .clr_idr

.apply_mmco:
    ; Mark any short-term ref frames deleted by MMCO=1 as unused
    xor edx, edx
.mm_del_l:
    cmp edx, [rbx + H_MMCO_DEL_CNT]
    jae .find_slot
    mov r9d, [rbx + H_MMCO_DEL_PIC + rdx*4]
    xor ecx, ecx
.mm_scan:
    cmp ecx, [rbx + H_DPB_COUNT]
    jae .mm_del_n
    imul rax, rcx, DPB_SLOT_SIZE
    cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    je .mm_sn
    cmp [rbx + H_DPB_SLOTS + rax + DPB_FRAME_NUM], r9d
    jne .mm_sn
    mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
.mm_sn:
    inc ecx
    jmp .mm_scan
.mm_del_n:
    inc edx
    jmp .mm_del_l

.find_slot:
    ; Count used slots and locate either a free slot or the oldest slot
    mov r8d, -1                 ; free_slot
    mov r9d, 0                  ; oldest_slot
    mov r10d, 0x7FFFFFFF        ; min_age
    xor r11d, r11d              ; used_cnt
    xor ecx, ecx
.scan:
    cmp ecx, [rbx + H_DPB_COUNT]
    jae .pick
    imul rax, rcx, DPB_SLOT_SIZE
    cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    jne .is_used
    cmp r8d, -1
    jne .s_next
    mov r8d, ecx
    jmp .s_next
.is_used:
    inc r11d
    mov edx, [rbx + H_DPB_SLOTS + rax + DPB_AGE]
    cmp edx, r10d
    jge .s_next
    mov r10d, edx
    mov r9d, ecx
.s_next:
    inc ecx
    jmp .scan

.pick:
    ; Evict oldest if used_cnt >= max_num_ref_frames OR no free slot
    mov eax, [rbx + H_MAX_REF_FRAMES]
    cmp eax, 1
    jge .mrf_ok
    mov eax, 1
.mrf_ok:
    cmp r11d, eax
    jge .use_oldest
    cmp r8d, -1
    jne .swap_slot
.use_oldest:
    mov r8d, r9d

.swap_slot:
    imul rax, r8, DPB_SLOT_SIZE
    mov rcx, [rbx + H_CUR_Y]
    mov rdx, [rbx + H_DPB_SLOTS + rax + DPB_BASE]
    mov [rbx + H_DPB_SLOTS + rax + DPB_BASE], rcx
    mov dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 1
    mov ecx, [rbx + H_LAST_FRAME_NUM]
    mov [rbx + H_DPB_SLOTS + rax + DPB_FRAME_NUM], ecx
    inc dword [rbx + H_FRAME_AGE]
    mov ecx, [rbx + H_FRAME_AGE]
    mov [rbx + H_DPB_SLOTS + rax + DPB_AGE], ecx
    mov ecx, [rbx + H_LAST_POC]
    mov [rbx + H_DPB_SLOTS + rax + DPB_POC], ecx

    ; Save colocated zero-MV mask for this DPB slot r8d (for B-slice Spatial Direct!)
    mov r9, [rbx + H_COL_ZERO_PTR]
    test r9, r9
    jz .swap_cur
    mov eax, [rbx + H_MB_COUNT]
    imul rcx, r8, 2
    imul rcx, rax
    add r9, rcx                 ; dst u16[mb_count]
    mov r10, [rbx + H_MBINFO_PTR]
    xor ecx, ecx                ; mb_idx = 0..mb_count-1
.cz_mb:
    cmp ecx, [rbx + H_MB_COUNT]
    jae .swap_cur
    xor r11d, r11d              ; 16-bit mask
    cmp byte [r10 + MBI_IS_INTRA], 0
    jne .cz_st
    push rcx
    xor ecx, ecx                ; blk = 0..15
.cz_b:
    cmp ecx, 16
    jae .cz_bdone
    movsx eax, byte [r10 + MBI_REF + rcx]
    test eax, eax
    js .cz_try1
    jnz .cz_bn
    mov eax, [r10 + MBI_MV + rcx*4]
    jmp .cz_chk_mv
.cz_try1:
    movsx eax, byte [r10 + MBI_REF1 + rcx]
    test eax, eax
    jnz .cz_bn
    mov eax, [r10 + MBI_MV1 + rcx*4]
.cz_chk_mv:
    movsx edi, ax               ; mvx
    inc edi
    cmp edi, 2                  ; |mvx| <= 1 iff (mvx+1) <= 2 unsigned!
    ja .cz_bn
    sar eax, 16                 ; mvy
    inc eax
    cmp eax, 2
    ja .cz_bn
    bts r11d, ecx
.cz_bn:
    inc ecx
    jmp .cz_b
.cz_bdone:
    pop rcx
.cz_st:
    mov [r9 + rcx*2], r11w
    add r10, MBI_SIZE
    inc ecx
    jmp .cz_mb

.swap_cur:
    ; Set new current frame buffer to the swapped-out DPB buffer
    mov [rbx + H_CUR_Y], rdx
    mov rcx, rdx
    add rcx, [rbx + H_U_OFF]
    mov [rbx + H_CUR_U], rcx
    mov rcx, rdx
    add rcx, [rbx + H_V_OFF]
    mov [rbx + H_CUR_V], rcx

.done:
    pop rbx
    ret

; ============================================================================
; SSE2 YUV420p -> 32-bit BGRA (0xFFRRGGBB) with Cropping
; h264_yuv420_to_bgra(rdi=ctx, rsi=dst_bgra, edx=out_w, ecx=out_h)
; ============================================================================
h264_yuv420_to_bgra:
    test rsi, rsi
    jz .ret_early
    test edx, edx
    jle .ret_early
    test ecx, ecx
    jle .ret_early

    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    ; [rsp+0]  = copy_w, [rsp+4]  = copy_h
    ; [rsp+8]  = out_stride (out_w * 4)
    ; [rsp+16] = y_base (cropped), [rsp+24] = u_base (cropped), [rsp+32] = v_base (cropped)
    ; [rsp+40] = y_stride, [rsp+44] = uv_stride

    mov rbx, rdi
    mov r12, rsi
    mov eax, edx
    shl eax, 2
    mov [rsp + 8], eax          ; out_stride

    ; copy_w = min(out_w, disp_w), copy_h = min(out_h, disp_h)
    mov eax, [rbx + H_DISP_W]
    cmp edx, eax
    jge .cw_ok
    mov eax, edx
.cw_ok:
    mov [rsp + 0], eax

    mov eax, [rbx + H_DISP_H]
    cmp ecx, eax
    jge .ch_ok
    mov eax, ecx
.ch_ok:
    mov [rsp + 4], eax

    mov eax, [rbx + H_Y_STRIDE]
    mov [rsp + 40], eax
    mov eax, [rbx + H_UV_STRIDE]
    mov [rsp + 44], eax

    ; Cropped Y/U/V starting pointers
    mov eax, [rbx + H_CROP_T]
    imul eax, [rbx + H_Y_STRIDE]
    mov ecx, [rbx + H_CROP_L]
    add rax, rcx
    add rax, [rbx + H_CUR_Y]
    mov [rsp + 16], rax

    mov eax, [rbx + H_CROP_T]
    shr eax, 1
    imul eax, [rbx + H_UV_STRIDE]
    mov ecx, [rbx + H_CROP_L]
    shr ecx, 1
    add rax, rcx
    mov rcx, [rbx + H_CUR_U]
    add rcx, rax
    mov [rsp + 24], rcx
    mov rcx, [rbx + H_CUR_V]
    add rcx, rax
    mov [rsp + 32], rcx

    movdqa xmm8,  [rel h264_yuv_c16]
    movdqa xmm9,  [rel h264_yuv_c128]
    movdqa xmm10, [rel h264_yuv_c75]
    movdqa xmm11, [rel h264_yuv_c102]
    movdqa xmm12, [rel h264_yuv_cm25]
    movdqa xmm13, [rel h264_yuv_cm52]
    movdqa xmm14, [rel h264_yuv_c129]
    movdqa xmm15, [rel h264_alpha_ff]

    xor r13d, r13d              ; y = 0..copy_h-1
.row_loop:
    cmp r13d, [rsp + 4]
    jae .done

    mov eax, [rsp + 40]
    imul rax, r13
    add rax, [rsp + 16]
    mov r14, rax                ; y_ptr

    mov eax, r13d
    shr eax, 1
    mov ecx, [rsp + 44]
    imul rax, rcx
    mov r15, [rsp + 24]
    add r15, rax                ; u_ptr
    mov r8,  [rsp + 32]
    add r8,  rax                ; v_ptr

    xor ecx, ecx                ; x = 0
    mov r9d, [rsp + 0]          ; copy_w

.sse_loop:
    lea eax, [ecx + 4]
    cmp eax, r9d
    ja .scalar_loop

    movd xmm0, [r14 + rcx]
    pxor xmm7, xmm7
    punpcklbw xmm0, xmm7
    psubw xmm0, xmm8
    pmullw xmm0, xmm10
    paddsw xmm0, [rel h264_yuv_c32]

    mov edx, ecx
    shr edx, 1
    movzx eax, word [r15 + rdx]
    movd xmm1, eax
    punpcklbw xmm1, xmm1
    punpcklbw xmm1, xmm7
    psubw xmm1, xmm9

    movzx eax, word [r8 + rdx]
    movd xmm2, eax
    punpcklbw xmm2, xmm2
    punpcklbw xmm2, xmm7
    psubw xmm2, xmm9

    movdqa xmm3, xmm2
    pmullw xmm3, xmm11
    paddsw xmm3, xmm0
    psraw xmm3, 6
    packuswb xmm3, xmm7         ; R

    movdqa xmm4, xmm1
    pmullw xmm4, xmm12
    movdqa xmm5, xmm2
    pmullw xmm5, xmm13
    paddsw xmm4, xmm5
    paddsw xmm4, xmm0
    psraw xmm4, 6
    packuswb xmm4, xmm7         ; G

    movdqa xmm5, xmm1
    pmullw xmm5, xmm14
    paddsw xmm5, xmm0
    psraw xmm5, 6
    packuswb xmm5, xmm7         ; B

    punpcklbw xmm5, xmm4
    punpcklbw xmm3, xmm7
    punpcklwd xmm5, xmm3
    por xmm5, xmm15
    movdqu [r12 + rcx*4], xmm5

    add ecx, 4
    jmp .sse_loop

.scalar_loop:
    cmp ecx, r9d
    jae .row_next
    movzx eax, byte [r14 + rcx]
    sub eax, 16
    imul eax, 75
    add eax, 32                 ; Yc
    mov edx, ecx
    shr edx, 1
    movzx r10d, byte [r15 + rdx]
    sub r10d, 128               ; D
    movzx r11d, byte [r8 + rdx]
    sub r11d, 128               ; E

    ; B
    mov edx, r10d
    imul edx, 129
    add edx, eax
    sar edx, 6
    test edx, edx
    jns .bh
    xor edx, edx
.bh:
    cmp edx, 255
    jle .bs
    mov edx, 255
.bs:
    mov [r12 + rcx*4 + 0], dl

    ; G
    mov edx, r10d
    imul edx, -25
    mov esi, r11d
    imul esi, -52
    add edx, esi
    add edx, eax
    sar edx, 6
    test edx, edx
    jns .gh
    xor edx, edx
.gh:
    cmp edx, 255
    jle .gs
    mov edx, 255
.gs:
    mov [r12 + rcx*4 + 1], dl

    ; R
    mov edx, r11d
    imul edx, 102
    add edx, eax
    sar edx, 6
    test edx, edx
    jns .rh
    xor edx, edx
.rh:
    cmp edx, 255
    jle .rs
    mov edx, 255
.rs:
    mov [r12 + rcx*4 + 2], dl
    mov byte [r12 + rcx*4 + 3], 0xFF

    inc ecx
    jmp .scalar_loop

.row_next:
    mov eax, [rsp + 8]
    add r12, rax
    inc r13d
    jmp .row_loop

.done:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.ret_early:
    ret

; ============================================================================
; NAL Unit Dispatcher & Public Entry Points
; ============================================================================

; Internal: h264_process_nal(rdi=ctx, rsi=nal_ptr, edx=nal_len) -> rax (0 ok, -1 err)
h264_process_nal:
    cmp edx, 2
    jb .ok
    movzx eax, byte [rsi]
    test eax, 0x80              ; forbidden_zero_bit must be 0
    jnz .err
    mov r8d, eax
    shr r8d, 5
    and r8d, 3                  ; nal_ref_idc
    and eax, 0x1F               ; nal_unit_type
    inc rsi
    dec edx

    cmp eax, 7                  ; SPS
    je h264_parse_sps
    cmp eax, 8                  ; PPS
    je h264_parse_pps
    cmp eax, 5                  ; IDR slice
    je .slice
    cmp eax, 1                  ; Non-IDR slice
    je .slice
    ; SEI (6), AUD (9), Filler (12), etc.: skip cleanly
.ok:
    xor eax, eax
    ret
.slice:
    mov ecx, eax
    jmp h264_decode_slice
.err:
    mov rax, -1
    ret

; Internal: h264_find_start_code(rdi=ptr, rsi=end) -> rax=start_ptr (or 0), edx=sc_len (3 or 4)
h264_find_start_code:
    mov rax, rdi
.loop:
    lea rcx, [rax + 3]
    cmp rcx, rsi
    ja .none
    cmp byte [rax], 0
    jne .inc
    cmp byte [rax + 1], 0
    jne .inc
    cmp byte [rax + 2], 1
    je .sc3
    cmp byte [rax + 2], 0
    jne .inc
    lea rcx, [rax + 4]
    cmp rcx, rsi
    ja .none
    cmp byte [rax + 3], 1
    je .sc4
.inc:
    inc rax
    jmp .loop
.sc3:
    mov edx, 3
    ret
.sc4:
    mov edx, 4
    ret
.none:
    xor eax, eax
    xor edx, edx
    ret

; ============================================================================
; h264_decode_nal_stream(rdi=sample_ptr, esi=sample_len, rdx=out_bgra_ptr,
;                        ecx=out_w, r8d=out_h) -> rax (0 ok, -1 err)
; Decodes length-prefixed AVC or Annex-B NAL stream for one video frame.
; ============================================================================
h264_decode_nal_stream:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    ; [rsp+0]  = out_bgra_ptr
    ; [rsp+8]  = out_w, [rsp+12] = out_h
    ; [rsp+16] = sample_ptr, [rsp+24] = sample_end

    test rdi, rdi
    jz .fail
    cmp esi, 2
    jl .fail

    mov [rsp + 0], rdx
    mov [rsp + 8], ecx
    mov [rsp + 12], r8d
    mov [rsp + 16], rdi
    mov eax, esi
    lea r12, [rdi + rax]
    mov [rsp + 24], r12

    call h264_ensure_ctx
    test rax, rax
    jz .fail
    mov rbx, rax
    mov dword [rbx + H_DECODED_SLICE], 0
    mov dword [rbx + H_IDR_FLAG], 0

    ; Decide between length-prefixed AVC and Annex-B start codes
    mov r13, [rsp + 16]         ; cur
    cmp dword [rbx + H_HAS_AVCC], 0
    je .try_annexb
    ; Check if first length-prefixed NAL is valid and not a 00 00 00 01 start code
    mov r14d, [rbx + H_NAL_LEN_SIZE]
    lea rax, [r13 + r14]
    cmp rax, r12
    ja .try_annexb
    xor r15d, r15d
    xor ecx, ecx
.peek_len:
    cmp ecx, r14d
    jae .chk_len
    shl r15d, 8
    movzx eax, byte [r13 + rcx]
    or r15d, eax
    inc ecx
    jmp .peek_len
.chk_len:
    cmp r15d, 2
    jb .try_annexb              ; length 0 or 1 (e.g. 00 00 00 01 Annex-B!)
    lea rax, [r13 + r14]
    add rax, r15
    cmp rax, r12
    ja .try_annexb

    ; --- Length-Prefixed AVC NAL Loop ---
.avc_loop:
    mov r14d, [rbx + H_NAL_LEN_SIZE]
    lea rax, [r13 + r14]
    cmp rax, r12
    ja .finish_frame
    xor r15d, r15d
    xor ecx, ecx
.read_len:
    cmp ecx, r14d
    jae .got_len
    shl r15d, 8
    movzx eax, byte [r13 + rcx]
    or r15d, eax
    inc ecx
    jmp .read_len
.got_len:
    add r13, r14
    test r15d, r15d
    jz .avc_loop
    mov rax, r12
    sub rax, r13
    cmp r15, rax
    ja .finish_frame
    mov rdi, rbx
    mov rsi, r13
    mov edx, r15d
    call h264_process_nal
    add r13, r15
    test rax, rax
    jnz .fail
    jmp .avc_loop

    ; --- Annex-B Start-Code NAL Loop ---
.try_annexb:
    mov rdi, r13
    mov rsi, r12
    call h264_find_start_code
    test rax, rax
    jz .fail
    lea r13, [rax + rdx]        ; start of first NAL payload

.ab_loop:
    cmp r13, r12
    jae .finish_frame
    mov rdi, r13
    mov rsi, r12
    call h264_find_start_code
    test rax, rax
    jz .ab_last
    mov r14, rax                ; next_sc
    mov r15d, edx               ; next_sc_len
    mov rdx, r14
    sub rdx, r13
    mov rdi, rbx
    mov rsi, r13
    call h264_process_nal
    test rax, rax
    jnz .fail
    lea r13, [r14 + r15]
    jmp .ab_loop

.ab_last:
    mov rdx, r12
    sub rdx, r13
    mov rdi, rbx
    mov rsi, r13
    call h264_process_nal
    test rax, rax
    jnz .fail

.finish_frame:
    cmp dword [rbx + H_DECODED_SLICE], 0
    je .fail

    ; 1. In-loop deblocking filter BEFORE storing into DPB!
    mov rdi, rbx
    call h264_deblock_frame

    ; 2. YUV420p -> BGRA output (before DPB swaps H_CUR_Y!)
    mov rsi, [rsp + 0]
    test rsi, rsi
    jz .store_dpb
    mov rdi, rbx
    mov edx, [rsp + 8]
    mov ecx, [rsp + 12]
    call h264_yuv420_to_bgra

.store_dpb:
    ; 3. Store reconstructed frame into DPB for future P-frames
    mov rdi, rbx
    call h264_dpb_store

    xor eax, eax
    jmp .out

.fail:
    mov rax, -1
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
; h264_decode_annexb(rdi=data, rsi=len, rdx=img_asset_ptr) -> rax (0 ok, -1 err)
; Convenience single-frame Annex-B entry for fuzzing & standalone tests.
; ============================================================================
h264_decode_annexb:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp+0]=data, [rsp+8]=len, [rsp+16]=img_asset_ptr

    test rdi, rdi
    jz .fail
    test rdx, rdx
    jz .fail
    cmp rsi, 6
    jb .fail
    cmp rsi, 0x04000000         ; 64 MB sanity cap
    ja .fail

    mov [rsp + 0], rdi
    mov [rsp + 8], rsi
    mov [rsp + 16], rdx

    call h264_ensure_ctx
    test rax, rax
    jz .fail
    mov rbx, rax
    mov dword [rbx + H_HAS_AVCC], 0

    ; Decode frame (without BGRA first, so SPS establishes exact dimensions!)
    mov rdi, [rsp + 0]
    mov esi, [rsp + 8]
    xor edx, edx                ; out_bgra = NULL for pass 1
    xor ecx, ecx
    xor r8d, r8d
    call h264_decode_nal_stream
    test rax, rax
    jnz .fail

    cmp dword [rbx + H_SPS_VALID], 0
    je .fail
    mov r12d, [rbx + H_DISP_W]
    mov r13d, [rbx + H_DISP_H]
    test r12d, r12d
    jle .fail
    test r13d, r13d
    jle .fail

    ; Note: h264_dpb_store may have swapped H_CUR_Y into a DPB slot; locate the
    ; most recently decoded frame (if H_LAST_REF_IDC != 0, it is in DPB at H_FRAME_AGE!)
    mov r14, [rbx + H_CUR_Y]
    cmp dword [rbx + H_LAST_REF_IDC], 0
    je .alloc_img
    mov ecx, [rbx + H_FRAME_AGE]
    xor eax, eax
.find_latest:
    cmp eax, [rbx + H_DPB_COUNT]
    jae .alloc_img
    imul rdx, rax, DPB_SLOT_SIZE
    cmp dword [rbx + H_DPB_SLOTS + rdx + DPB_USED], 0
    je .fl_next
    cmp [rbx + H_DPB_SLOTS + rdx + DPB_AGE], ecx
    jne .fl_next
    mov r14, [rbx + H_DPB_SLOTS + rdx + DPB_BASE]
    jmp .alloc_img
.fl_next:
    inc eax
    jmp .find_latest

.alloc_img:
    mov r15, [rsp + 16]         ; img_asset_ptr
    mov eax, r12d
    imul rax, r13
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    mov rdi, rax
    push rax
    call mem_alloc_pages
    pop rcx
    test rax, rax
    jz .fail

    mov [r15 + IMG_PIXELS], rax
    mov [r15 + IMG_ALLOC_SIZE], rcx
    mov [r15 + IMG_WIDTH], r12d
    mov [r15 + IMG_HEIGHT], r13d
    mov dword [r15 + IMG_VALID], 1

    ; Temporarily point H_CUR_Y/U/V at r14 for BGRA conversion, then restore
    push qword [rbx + H_CUR_Y]
    push qword [rbx + H_CUR_U]
    push qword [rbx + H_CUR_V]
    mov [rbx + H_CUR_Y], r14
    mov rcx, r14
    add rcx, [rbx + H_U_OFF]
    mov [rbx + H_CUR_U], rcx
    mov rcx, r14
    add rcx, [rbx + H_V_OFF]
    mov [rbx + H_CUR_V], rcx

    mov rdi, rbx
    mov rsi, rax
    mov edx, r12d
    mov ecx, r13d
    call h264_yuv420_to_bgra

    pop qword [rbx + H_CUR_V]
    pop qword [rbx + H_CUR_U]
    pop qword [rbx + H_CUR_Y]

    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret


; ============================================================================
; H.264 Main Profile CABAC Arithmetic Engine (ITU-T H.264 Section 9.3)
; ============================================================================

; Internal: cabac_init(rdi=ctx)
cabac_init:
    push rbx
    push r12
    push r13
    mov rbx, rdi

    ; Select init table: cabac_init_I if I-slice, else cabac_init_PB[cabac_init_idc]
    cmp dword [rbx + H_SLICE_TYPE], 2
    jne .use_pb
    lea r12, [rel cabac_init_I]
    jmp .init_ctx
.use_pb:
    mov eax, [rbx + H_CABAC_INIT_IDC]
    imul eax, 265 * 2
    lea r12, [rel cabac_init_PB0]
    add r12, rax

.init_ctx:
    mov r13d, [rbx + H_SLICE_QP]
    xor ecx, ecx
.ci_loop:
    cmp ecx, 276
    jae .init_engine
    ; I-slice uses 0..10 and 60..275; P/B-slice uses 11..275
    mov rdx, rcx
    cmp dword [rbx + H_SLICE_TYPE], 2
    jne .ci_pb_idx
    cmp ecx, 11
    jb .ci_rd
    cmp ecx, 60
    jb .ci_next
    sub rdx, 49
    jmp .ci_rd
.ci_pb_idx:
    cmp ecx, 11
    jb .ci_next
    sub rdx, 11
.ci_rd:
    movsx eax, byte [r12 + rdx*2]       ; m
    imul eax, r13d
    sar eax, 4
    movsx edx, byte [r12 + rdx*2 + 1]   ; n
    add eax, edx
    cmp eax, 1
    jge .ci_lo
    mov eax, 1
.ci_lo:
    cmp eax, 126
    jle .ci_hi
    mov eax, 126
.ci_hi:
    cmp eax, 63
    jg .ci_mps1
    mov edx, 63
    sub edx, eax
    shl edx, 1                  ; (pState << 1) | 0
    jmp .ci_st
.ci_mps1:
    lea edx, [eax - 64]
    shl edx, 1
    or edx, 1                   ; (pState << 1) | 1
.ci_st:
    mov [rbx + H_CABAC_CTX + rcx], dl
.ci_next:
    inc ecx
    jmp .ci_loop

.init_engine:
    ; Byte-align bitstream (skip cabac_alignment_one_bit)
    mov eax, [rbx + H_BS_BITPOS]
    add eax, 7
    and eax, ~7
    mov [rbx + H_BS_BITPOS], eax
    mov dword [rbx + H_CABAC_RANGE], 510
    mov rdi, rbx
    mov esi, 9
    call bs_read_bits
    mov [rbx + H_CABAC_OFFSET], eax
    pop r13
    pop r12
    pop rbx
    ret

; Internal: cabac_read_bit(rdi=ctx) -> eax (0/1, fast inline-friendly)
cabac_read_bit:
    mov ecx, [rdi + H_BS_BITPOS]
    cmp ecx, [rdi + H_BS_BITLEN]
    jae .eof
    lea eax, [ecx + 1]
    mov [rdi + H_BS_BITPOS], eax
    mov r8, [rdi + H_BS_BUF]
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
    mov dword [rdi + H_BS_EOF], 1
    xor eax, eax
    ret

; Internal: cabac_dec_bin(rdi=ctx, esi=ctxIdx) -> eax (0/1)
cabac_dec_bin:
    movzx r9d, byte [rdi + H_CABAC_CTX + rsi]
    mov r10d, r9d
    shr r10d, 1                 ; pState (0..63)
    and r9d, 1                  ; valMPS (0/1)

    mov eax, [rdi + H_CABAC_RANGE]
    mov ecx, eax
    shr ecx, 6
    and ecx, 3                  ; qRangeIdx
    mov edx, r10d
    shl edx, 2
    or edx, ecx
    lea r11, [rel cabac_lps_range]
    movzx r11d, byte [r11 + rdx] ; codIRangeLPS

    sub eax, r11d               ; codIRange -= codIRangeLPS
    mov edx, [rdi + H_CABAC_OFFSET]
    cmp edx, eax
    jae .lps

    ; MPS
    mov [rdi + H_CABAC_RANGE], eax
    cmp r10d, 62
    jae .mps_st
    inc r10d
.mps_st:
    shl r10d, 1
    or r10d, r9d
    mov [rdi + H_CABAC_CTX + rsi], r10b
    mov r11d, r9d               ; binVal = valMPS
    jmp .renorm

.lps:
    sub edx, eax
    mov [rdi + H_CABAC_OFFSET], edx
    mov [rdi + H_CABAC_RANGE], r11d
    mov r11d, r9d
    xor r11d, 1                 ; binVal = !valMPS
    test r10d, r10d
    jnz .lps_tr
    xor r9d, 1                  ; flip valMPS when pState == 0
.lps_tr:
    lea r8, [rel cabac_trans_lps]
    movzx r10d, byte [r8 + r10]
    shl r10d, 1
    or r10d, r9d
    mov [rdi + H_CABAC_CTX + rsi], r10b

.renorm:
    cmp dword [rdi + H_CABAC_RANGE], 256
    jae .done
    shl dword [rdi + H_CABAC_RANGE], 1
    shl dword [rdi + H_CABAC_OFFSET], 1
    push r11
    call cabac_read_bit
    pop r11
    or [rdi + H_CABAC_OFFSET], eax
    jmp .renorm
.done:
    mov eax, r11d
    ret

; Internal: cabac_dec_bypass(rdi=ctx) -> eax (0/1)
cabac_dec_bypass:
    shl dword [rdi + H_CABAC_OFFSET], 1
    call cabac_read_bit
    or eax, [rdi + H_CABAC_OFFSET]
    mov ecx, [rdi + H_CABAC_RANGE]
    cmp eax, ecx
    jae .one
    mov [rdi + H_CABAC_OFFSET], eax
    xor eax, eax
    ret
.one:
    sub eax, ecx
    mov [rdi + H_CABAC_OFFSET], eax
    mov eax, 1
    ret

; Internal: cabac_dec_terminate(rdi=ctx) -> eax (0/1)
cabac_dec_terminate:
    mov eax, [rdi + H_CABAC_RANGE]
    sub eax, 2
    cmp [rdi + H_CABAC_OFFSET], eax
    jae .term
    mov [rdi + H_CABAC_RANGE], eax
    cmp eax, 256
    jae .ret0
    shl dword [rdi + H_CABAC_RANGE], 1
    shl dword [rdi + H_CABAC_OFFSET], 1
    call cabac_read_bit
    or [rdi + H_CABAC_OFFSET], eax
.ret0:
    xor eax, eax
    ret
.term:
    mov eax, 1
    ret

; ============================================================================
; CABAC Syntax Element Decoders (mb_skip, mb_type, sub_mb_type, ref, mvd, cbp)
; ============================================================================

; Internal: cabac_dec_mb_skip(rdi=ctx) -> eax (0/1)
cabac_dec_mb_skip:
    mov r8, [rdi + H_CUR_MB_PTR]
    mov r9d, [rdi + H_MB_AVAIL]
    xor esi, esi
    test r9d, 1
    jz .chk_t
    cmp byte [r8 - MBI_SIZE + MBI_IS_SKIP], 0
    jne .chk_t
    inc esi
.chk_t:
    test r9d, 2
    jz .go
    mov eax, [rdi + H_MB_W]
    shl rax, MBI_SHIFT
    mov r10, r8
    sub r10, rax
    cmp byte [r10 + MBI_IS_SKIP], 0
    jne .go
    inc esi
.go:
    add esi, 11
    cmp dword [rdi + H_SLICE_TYPE], 1
    jne .call_b
    add esi, 13                 ; B-slice base = 24
.call_b:
    jmp cabac_dec_bin

; Internal: cabac_dec_intra_suffix(rdi=ctx, esi=ctx_base, edx=is_islice) -> eax (0..25)
cabac_dec_intra_suffix:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12d, esi               ; ctx_base (3, 17, or 32)
    mov r13d, edx               ; is_islice (1 or 0)

    test r13d, r13d
    jz .pb_b0
    ; I-slice: ctx = condA + condB where condX = (X avail && X.type != 0 [I_4x4])
    mov r8, [rbx + H_CUR_MB_PTR]
    mov r9d, [rbx + H_MB_AVAIL]
    xor ecx, ecx
    test r9d, 1
    jz .i_t
    cmp byte [r8 - MBI_SIZE + MBI_TYPE], 0
    je .i_t
    inc ecx
.i_t:
    test r9d, 2
    jz .i_b0
    mov eax, [rbx + H_MB_W]
    shl rax, MBI_SHIFT
    mov r10, r8
    sub r10, rax
    cmp byte [r10 + MBI_TYPE], 0
    je .i_b0
    inc ecx
.i_b0:
    lea esi, [r12d + ecx]
    mov rdi, rbx
    call cabac_dec_bin
    test eax, eax
    jz .ret_i4
    add r12d, 2
    jmp .chk_pcm
.pb_b0:
    mov rdi, rbx
    mov esi, r12d
    call cabac_dec_bin
    test eax, eax
    jz .ret_i4

.chk_pcm:
    mov rdi, rbx
    call cabac_dec_terminate
    test eax, eax
    jnz .ret_pcm

    ; I_16x16: 1 + 12*cbp_l + 4*cbp_c + pred_mode
    mov r14d, 1
    mov rdi, rbx
    lea esi, [r12d + 1]
    call cabac_dec_bin
    test eax, eax
    jz .i16_c
    add r14d, 12
.i16_c:
    mov rdi, rbx
    lea esi, [r12d + 2]
    call cabac_dec_bin
    test eax, eax
    jz .i16_p
    add r14d, 4
    mov rdi, rbx
    lea esi, [r12d + 2]
    add esi, r13d               ; +3 for I-slice, +2 for P/B
    call cabac_dec_bin
    shl eax, 2
    add r14d, eax
.i16_p:
    mov rdi, rbx
    lea esi, [r12d + 3]
    add esi, r13d               ; +4 for I-slice, +3 for P/B
    call cabac_dec_bin
    shl eax, 1
    add r14d, eax
    mov rdi, rbx
    lea esi, [r12d + 3]
    lea esi, [esi + r13d*2]     ; +5 for I-slice, +3 for P/B
    call cabac_dec_bin
    add eax, r14d
    jmp .done

.ret_i4:
    xor eax, eax
    jmp .done
.ret_pcm:
    mov eax, 25
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: cabac_dec_mb_type(rdi=ctx) -> eax (mb_type for current slice type)
cabac_dec_mb_type:
    push rbx
    push r12
    mov rbx, rdi
    mov eax, [rbx + H_SLICE_TYPE]
    cmp eax, 2
    je .t_i
    cmp eax, 1
    je .t_b

    ; --- P-slice ---
    mov rdi, rbx
    mov esi, 14
    call cabac_dec_bin
    test eax, eax
    jnz .p_intra
    mov rdi, rbx
    mov esi, 15
    call cabac_dec_bin
    test eax, eax
    jnz .p_168
    mov rdi, rbx
    mov esi, 16
    call cabac_dec_bin
    ; 0 -> P_L0_16x16 (0), 1 -> P_8x8 (3)
    imul eax, 3
    jmp .done
.p_168:
    mov rdi, rbx
    mov esi, 17
    call cabac_dec_bin
    ; 0 -> P_8x16 (2), 1 -> P_16x8 (1)
    mov ecx, 2
    sub ecx, eax
    mov eax, ecx
    jmp .done
.p_intra:
    mov rdi, rbx
    mov esi, 17
    xor edx, edx
    call cabac_dec_intra_suffix
    add eax, 5
    jmp .done

    ; --- I-slice ---
.t_i:
    mov rdi, rbx
    mov esi, 3
    mov edx, 1
    call cabac_dec_intra_suffix
    jmp .done

    ; --- B-slice ---
.t_b:
    mov r8, [rbx + H_CUR_MB_PTR]
    mov r9d, [rbx + H_MB_AVAIL]
    xor ecx, ecx
    test r9d, 1
    jz .b_t
    cmp byte [r8 - MBI_SIZE + MBI_IS_DIRECT], 0
    jne .b_t
    inc ecx
.b_t:
    test r9d, 2
    jz .b_b0
    mov eax, [rbx + H_MB_W]
    shl rax, MBI_SHIFT
    mov r10, r8
    sub r10, rax
    cmp byte [r10 + MBI_IS_DIRECT], 0
    jne .b_b0
    inc ecx
.b_b0:
    mov rdi, rbx
    lea esi, [ecx + 27]
    call cabac_dec_bin
    test eax, eax
    jz .b_direct
    mov rdi, rbx
    mov esi, 30
    call cabac_dec_bin
    test eax, eax
    jnz .b_gt2
    mov rdi, rbx
    mov esi, 32
    call cabac_dec_bin
    inc eax                     ; 1 or 2
    jmp .done
.b_gt2:
    mov rdi, rbx
    mov esi, 31
    call cabac_dec_bin
    shl eax, 3
    mov r12d, eax
    mov rdi, rbx
    mov esi, 32
    call cabac_dec_bin
    shl eax, 2
    or r12d, eax
    mov rdi, rbx
    mov esi, 32
    call cabac_dec_bin
    shl eax, 1
    or r12d, eax
    mov rdi, rbx
    mov esi, 32
    call cabac_dec_bin
    or r12d, eax
    cmp r12d, 8
    jb .b_3_10
    cmp r12d, 13
    je .b_intra
    cmp r12d, 14
    je .b_11
    cmp r12d, 15
    je .b_22
    ; 8..12 -> (bits<<1) + bin(32) - 4  (gives 12..21)
    mov rdi, rbx
    mov esi, 32
    call cabac_dec_bin
    lea eax, [r12d*2 + eax - 4]
    jmp .done
.b_3_10:
    lea eax, [r12d + 3]
    jmp .done
.b_11:
    mov eax, 11
    jmp .done
.b_22:
    mov eax, 22
    jmp .done
.b_intra:
    mov rdi, rbx
    mov esi, 32
    xor edx, edx
    call cabac_dec_intra_suffix
    add eax, 23
    jmp .done
.b_direct:
    xor eax, eax
.done:
    pop r12
    pop rbx
    ret

; Internal: cabac_dec_p_sub_mb_type(rdi=ctx) -> eax (0..3)
cabac_dec_p_sub_mb_type:
    push rbx
    mov rbx, rdi
    mov esi, 21
    call cabac_dec_bin
    test eax, eax
    jnz .r0
    mov rdi, rbx
    mov esi, 22
    call cabac_dec_bin
    test eax, eax
    jz .r1
    mov rdi, rbx
    mov esi, 23
    call cabac_dec_bin
    ; 1 -> 2 (4x8), 0 -> 3 (4x4)
    mov ecx, 3
    sub ecx, eax
    mov eax, ecx
    pop rbx
    ret
.r0:
    xor eax, eax
    pop rbx
    ret
.r1:
    mov eax, 1
    pop rbx
    ret

; Internal: cabac_dec_b_sub_mb_type(rdi=ctx) -> eax (0..12)
cabac_dec_b_sub_mb_type:
    push rbx
    push r12
    mov rbx, rdi
    mov esi, 36
    call cabac_dec_bin
    test eax, eax
    jz .r0
    mov rdi, rbx
    mov esi, 37
    call cabac_dec_bin
    test eax, eax
    jnz .ge3
    mov rdi, rbx
    mov esi, 39
    call cabac_dec_bin
    inc eax                     ; 1 or 2
    jmp .done
.ge3:
    mov r12d, 3
    mov rdi, rbx
    mov esi, 38
    call cabac_dec_bin
    test eax, eax
    jz .last2
    mov rdi, rbx
    mov esi, 39
    call cabac_dec_bin
    test eax, eax
    jz .add4
    mov rdi, rbx
    mov esi, 39
    call cabac_dec_bin
    add eax, 11                 ; 11 or 12
    jmp .done
.add4:
    add r12d, 4
.last2:
    mov rdi, rbx
    mov esi, 39
    call cabac_dec_bin
    shl eax, 1
    add r12d, eax
    mov rdi, rbx
    mov esi, 39
    call cabac_dec_bin
    add eax, r12d
    jmp .done
.r0:
    xor eax, eax
.done:
    pop r12
    pop rbx
    ret

; Internal: cabac_dec_i4_mode(rdi=ctx, esi=pred_mode) -> eax (0..8)
cabac_dec_i4_mode:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov esi, 68
    call cabac_dec_bin
    test eax, eax
    jnz .use_pred
    mov rdi, rbx
    mov esi, 69
    call cabac_dec_bin
    mov r13d, eax
    mov rdi, rbx
    mov esi, 69
    call cabac_dec_bin
    shl eax, 1
    or r13d, eax
    mov rdi, rbx
    mov esi, 69
    call cabac_dec_bin
    shl eax, 2
    or r13d, eax
    cmp r13d, r12d
    jl .ret_m
    inc r13d
.ret_m:
    mov eax, r13d
    pop r13
    pop r12
    pop rbx
    ret
.use_pred:
    mov eax, r12d
    pop r13
    pop r12
    pop rbx
    ret

; Internal: cabac_dec_qp_delta(rdi=ctx) -> eax (signed delta)
cabac_dec_qp_delta:
    push rbx
    push r12
    mov rbx, rdi
    mov esi, [rbx + H_LAST_QP_DELTA]
    add esi, 60
    call cabac_dec_bin
    test eax, eax
    jz .ret0
    mov r12d, 1
    mov rdi, rbx
    mov esi, 62
    call cabac_dec_bin
    test eax, eax
    jz .map
    inc r12d
.l2:
    cmp r12d, 104
    jae .map
    mov rdi, rbx
    mov esi, 63
    call cabac_dec_bin
    test eax, eax
    jz .map
    inc r12d
    jmp .l2
.map:
    ; codeNum -> signed: odd -> (c+1)>>1, even -> -(c>>1)
    test r12d, 1
    jz .even
    lea eax, [r12d + 1]
    shr eax, 1
    pop r12
    pop rbx
    ret
.even:
    mov eax, r12d
    shr eax, 1
    neg eax
    pop r12
    pop rbx
    ret
.ret0:
    xor eax, eax
    pop r12
    pop rbx
    ret

; Internal: h264_read_chroma_mode(rdi=ctx) -> eax (0..3)
h264_read_chroma_mode:
    cmp dword [rdi + H_ENTROPY_MODE], 0
    je bs_read_ue
    push rbx
    mov rbx, rdi
    mov r8, [rbx + H_CUR_MB_PTR]
    mov r9d, [rbx + H_MB_AVAIL]
    xor esi, esi
    test r9d, 1
    jz .chk_t
    cmp byte [r8 - MBI_SIZE + MBI_CHROMA_MODE], 0
    je .chk_t
    inc esi
.chk_t:
    test r9d, 2
    jz .b0
    mov eax, [rbx + H_MB_W]
    shl rax, MBI_SHIFT
    mov r10, r8
    sub r10, rax
    cmp byte [r10 + MBI_CHROMA_MODE], 0
    je .b0
    inc esi
.b0:
    add esi, 64
    mov rdi, rbx
    call cabac_dec_bin
    test eax, eax
    jz .r0
    mov rdi, rbx
    mov esi, 67
    call cabac_dec_bin
    test eax, eax
    jz .r1
    mov rdi, rbx
    mov esi, 67
    call cabac_dec_bin
    add eax, 2
    pop rbx
    ret
.r0:
    xor eax, eax
    pop rbx
    ret
.r1:
    mov eax, 1
    pop rbx
    ret

; Internal: h264_read_cbp(rdi=ctx, esi=is_intra) -> eax ((cbp_c << 4) | cbp_l, or -1)
h264_read_cbp:
    cmp dword [rdi + H_ENTROPY_MODE], 0
    jne .cabac
    push rsi
    call bs_read_ue
    pop rsi
    cmp eax, 47
    ja .err
    lea r8, [rel h264_cbp_inter]
    test esi, esi
    jz .lk
    lea r8, [rel h264_cbp_intra]
.lk:
    movzx eax, byte [r8 + rax]
    ret
.err:
    mov eax, -1
    ret

.cabac:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, [rbx + H_CUR_MB_PTR]
    mov eax, [rbx + H_MB_W]
    shl rax, MBI_SHIFT
    mov r13, r12
    sub r13, rax                ; top MB ptr
    xor r14d, r14d              ; cbp_luma = 0

    ; 4 luma 8x8 bits q = 0..3
    xor ecx, ecx
.cl_loop:
    cmp ecx, 4
    jae .cbp_chroma
    xor esi, esi                ; ctxInc = 0
    ; Left 8x8 neighbor
    test ecx, 1
    jnz .la_in
    test dword [rbx + H_MB_AVAIL], 1
    jz .chk_lb
    movzx edx, byte [r12 - MBI_SIZE + MBI_CBP_L]
    lea eax, [ecx + 1]          ; right col of left MB: q=0->1, q=2->3
    bt edx, eax
    jc .chk_lb
    or esi, 1
    jmp .chk_lb
.la_in:
    lea eax, [ecx - 1]
    bt r14d, eax
    jc .chk_lb
    or esi, 1
.chk_lb:
    ; Top 8x8 neighbor
    test ecx, 2
    jnz .lb_in
    test dword [rbx + H_MB_AVAIL], 2
    jz .dec_lbit
    movzx edx, byte [r13 + MBI_CBP_L]
    lea eax, [ecx + 2]          ; bottom row of top MB: q=0->2, q=1->3
    bt edx, eax
    jc .dec_lbit
    or esi, 2
    jmp .dec_lbit
.lb_in:
    lea eax, [ecx - 2]
    bt r14d, eax
    jc .dec_lbit
    or esi, 2
.dec_lbit:
    push rcx
    add esi, 73
    mov rdi, rbx
    call cabac_dec_bin
    pop rcx
    test eax, eax
    jz .cl_next
    bts r14d, ecx
.cl_next:
    inc ecx
    jmp .cl_loop

.cbp_chroma:
    ; Chroma bin 0 (ctx 77..80): condX = (X avail && X.cbp_c != 0)
    xor esi, esi
    test dword [rbx + H_MB_AVAIL], 1
    jz .cc0_t
    cmp byte [r12 - MBI_SIZE + MBI_CBP_C], 0
    je .cc0_t
    or esi, 1
.cc0_t:
    test dword [rbx + H_MB_AVAIL], 2
    jz .cc0_go
    cmp byte [r13 + MBI_CBP_C], 0
    je .cc0_go
    or esi, 2
.cc0_go:
    add esi, 77
    mov rdi, rbx
    call cabac_dec_bin
    test eax, eax
    jz .ret_cbp                 ; cbp_c == 0

    ; Chroma bin 1 (ctx 81..84): condX = (X avail && X.cbp_c == 2)
    xor esi, esi
    test dword [rbx + H_MB_AVAIL], 1
    jz .cc1_t
    cmp byte [r12 - MBI_SIZE + MBI_CBP_C], 2
    jne .cc1_t
    or esi, 1
.cc1_t:
    test dword [rbx + H_MB_AVAIL], 2
    jz .cc1_go
    cmp byte [r13 + MBI_CBP_C], 2
    jne .cc1_go
    or esi, 2
.cc1_go:
    add esi, 81
    mov rdi, rbx
    call cabac_dec_bin
    inc eax                     ; 1 or 2
    shl eax, 4
    or r14d, eax
.ret_cbp:
    mov eax, r14d
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_fill_part_ref(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=ref)
; Writes ref into MBI_REF (or MBI_REF1) without setting H_MB_DECMASK (for CABAC ref_idx ctx).
h264_fill_part_ref:
    mov r10, [rdi + H_CUR_MB_PTR]
    add r10, MBI_REF
    cmp dword [rdi + H_CUR_MV_LIST], 0
    je .go
    add r10, MBI_REF1 - MBI_REF
.go:
    xor r11d, r11d
.fy:
    cmp r11d, r8d
    jae .done
    push rcx
    xor eax, eax
.fx:
    cmp eax, ecx
    jae .fyn
    push rax
    lea eax, [edx + r11d]
    shl eax, 2
    add eax, esi
    add eax, [rsp]
    mov [r10 + rax], r9b
    pop rax
    inc eax
    jmp .fx
.fyn:
    pop rcx
    inc r11d
    jmp .fy
.done:
    ret

; Internal: h264_read_ref_idx(rdi=ctx, esi=bx, edx=by, ecx=max_ref) -> eax (0..max_ref)
h264_read_ref_idx:
    cmp dword [rdi + H_ENTROPY_MODE], 0
    jne .cabac
    mov esi, ecx
    jmp bs_read_te
.cabac:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, ecx               ; max_ref
    mov r8, [rbx + H_CUR_MB_PTR]
    mov r9d, [rbx + H_MB_AVAIL]
    mov r10d, MBI_REF
    cmp dword [rbx + H_CUR_MV_LIST], 0
    je .r_l0
    mov r10d, MBI_REF1
.r_l0:
    xor r13d, r13d              ; ctxInc = 0
    ; Left neighbor A: (bx-1, by)
    test esi, esi
    jnz .ra_in
    test r9d, 1
    jz .chk_rb
    lea r11, [r8 - MBI_SIZE]
    mov eax, edx
    shl eax, 2
    add eax, 3
    ; Check not B_Direct/B_Skip in B-slice!
    cmp byte [r11 + MBI_IS_DIRECT], 0
    jne .chk_rb
    mov ecx, edx
    and ecx, 2
    or ecx, 1                   ; 8x8 quadrant (1 or 3)
    bt dword [r11 + MBI_DIRECT_8X8], ecx
    jc .chk_rb
    add r11, r10
    cmp byte [r11 + rax], 0
    jle .chk_rb
    or r13d, 1
    jmp .chk_rb
.ra_in:
    mov eax, edx
    shl eax, 2
    lea eax, [eax + esi - 1]
    mov ecx, edx
    and ecx, 2
    mov r11d, esi
    dec r11d
    shr r11d, 1
    or ecx, r11d
    bt dword [r8 + MBI_DIRECT_8X8], ecx
    jc .chk_rb
    lea r11, [r8 + r10]
    cmp byte [r11 + rax], 0
    jle .chk_rb
    or r13d, 1
.chk_rb:
    ; Top neighbor B: (bx, by-1)
    test edx, edx
    jnz .rb_in
    test r9d, 2
    jz .dec_u
    mov eax, [rbx + H_MB_W]
    shl rax, MBI_SHIFT
    mov r11, r8
    sub r11, rax
    cmp byte [r11 + MBI_IS_DIRECT], 0
    jne .dec_u
    mov ecx, esi
    shr ecx, 1
    or ecx, 2                   ; 8x8 quadrant (2 or 3)
    bt dword [r11 + MBI_DIRECT_8X8], ecx
    jc .dec_u
    add r11, r10
    cmp byte [r11 + 12 + rsi], 0
    jle .dec_u
    or r13d, 2
    jmp .dec_u
.rb_in:
    lea eax, [edx - 1]
    shl eax, 2
    add eax, esi
    lea ecx, [edx - 1]
    and ecx, 2
    mov r11d, esi
    shr r11d, 1
    or ecx, r11d
    bt dword [r8 + MBI_DIRECT_8X8], ecx
    jc .dec_u
    lea r11, [r8 + r10]
    cmp byte [r11 + rax], 0
    jle .dec_u
    or r13d, 2

.dec_u:
    xor edx, edx                ; ref = 0
    mov rdi, rbx
    lea esi, [r13d + 54]
    push rdx
    call cabac_dec_bin
    pop rdx
    test eax, eax
    jz .done
    inc edx
    mov rdi, rbx
    mov esi, 58
    push rdx
    call cabac_dec_bin
    pop rdx
    test eax, eax
    jz .done
    inc edx
.u_loop:
    cmp edx, 15
    jae .done
    mov rdi, rbx
    mov esi, 59
    push rdx
    call cabac_dec_bin
    pop rdx
    test eax, eax
    jz .done
    inc edx
    jmp .u_loop
.done:
    cmp edx, r12d
    jbe .ok
    mov edx, r12d
.ok:
    mov eax, edx
    pop r13
    pop r12
    pop rbx
    ret

; Internal: cabac_dec_mvd_comp(rdi=ctx, esi=ctx_base [40 or 47], edx=amvd)
; -> eax = signed mvd, edx = clamped |mvd| (0..64)
cabac_dec_mvd_comp:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12d, esi               ; ctx_base
    xor ecx, ecx
    cmp edx, 3
    jl .c0
    inc ecx
    cmp edx, 32
    jle .c0
    inc ecx
.c0:
    mov rdi, rbx
    lea esi, [r12d + ecx]
    call cabac_dec_bin
    test eax, eax
    jz .ret0

    mov r13d, 1                 ; mvd = 1
    lea r14d, [r12d + 3]        ; ctx = base + 3
.pref:
    cmp r13d, 9
    jae .eg3
    mov rdi, rbx
    mov esi, r14d
    call cabac_dec_bin
    test eax, eax
    jz .sign
    cmp r13d, 4
    jae .p_noinc
    inc r14d
.p_noinc:
    inc r13d
    jmp .pref

.eg3:
    ; UEG3 bypass suffix
    mov r14d, 3                 ; k = 3
.eg_ones:
    cmp r14d, 20
    jae .eg_rem
    mov rdi, rbx
    call cabac_dec_bypass
    test eax, eax
    jz .eg_rem
    mov eax, 1
    mov ecx, r14d
    shl eax, cl
    add r13d, eax
    inc r14d
    jmp .eg_ones
.eg_rem:
    test r14d, r14d
    jz .sign
    dec r14d
    mov rdi, rbx
    call cabac_dec_bypass
    mov ecx, r14d
    shl eax, cl
    add r13d, eax
    jmp .eg_rem

.sign:
    mov r14d, r13d              ; abs_mvd
    cmp r14d, 64
    jbe .s_go
    mov r14d, 64
.s_go:
    mov rdi, rbx
    call cabac_dec_bypass
    test eax, eax
    jz .pos
    neg r13d
.pos:
    mov eax, r13d
    mov edx, r14d
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.ret0:
    xor eax, eax
    xor edx, edx
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_read_mvd_part(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=packed_mvp)
; -> eax = packed mv (lo16=mvx, hi16=mvy); stores abs mvd in MBI_MVD0/1 for CABAC!
h264_read_mvd_part:
    cmp dword [rdi + H_ENTROPY_MODE], 0
    jne .cabac
    mov esi, r9d
    jmp h264_read_add_mvd

.cabac:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    ; [rsp+0]=bx, [rsp+4]=by, [rsp+8]=bw, [rsp+12]=bh, [rsp+16]=mvp, [rsp+20]=mvd_off
    mov rbx, rdi
    mov [rsp + 0], esi
    mov [rsp + 4], edx
    mov [rsp + 8], ecx
    mov [rsp + 12], r8d
    mov [rsp + 16], r9d

    mov r10d, MBI_MVD0
    cmp dword [rbx + H_CUR_MV_LIST], 0
    je .mo_ok
    mov r10d, MBI_MVD1
.mo_ok:
    mov [rsp + 20], r10d
    mov r12, [rbx + H_CUR_MB_PTR]
    mov r13d, [rbx + H_MB_AVAIL]

    ; Fetch neighbor A (bx-1, by) and neighbor B (bx, by-1) packed abs_mvd words
    xor r14d, r14d              ; mvdA (lo8=ax, hi8=ay)
    test esi, esi
    jnz .ma_in
    test r13d, 1
    jz .chk_mb
    mov eax, edx
    shl eax, 2
    add eax, 3
    lea r11, [r12 - MBI_SIZE]
    add r11, r10
    movzx r14d, word [r11 + rax*2]
    jmp .chk_mb
.ma_in:
    mov eax, edx
    shl eax, 2
    lea eax, [eax + esi - 1]
    lea r11, [r12 + r10]
    movzx r14d, word [r11 + rax*2]

.chk_mb:
    xor r15d, r15d              ; mvdB
    test edx, edx
    jnz .mb_in
    test r13d, 2
    jz .dec_xy
    mov eax, [rbx + H_MB_W]
    shl rax, MBI_SHIFT
    mov r11, r12
    sub r11, rax
    add r11, r10
    movzx r15d, word [r11 + 24 + rsi*2]
    jmp .dec_xy
.mb_in:
    lea eax, [edx - 1]
    shl eax, 2
    add eax, esi
    lea r11, [r12 + r10]
    movzx r15d, word [r11 + rax*2]

.dec_xy:
    ; Decode mvdx (ctx_base = 40)
    mov edx, r14d
    and edx, 0xFF
    mov eax, r15d
    and eax, 0xFF
    add edx, eax                ; amvd_x
    mov rdi, rbx
    mov esi, 40
    call cabac_dec_mvd_comp     ; eax=mvdx, edx=abs_x
    mov r13d, eax               ; mvdx
    push rdx                    ; save abs_x

    ; Decode mvdy (ctx_base = 47)
    shr r14d, 8
    shr r15d, 8
    lea edx, [r14d + r15d]      ; amvd_y
    mov rdi, rbx
    mov esi, 47
    call cabac_dec_mvd_comp     ; eax=mvdy, edx=abs_y
    pop rcx                     ; abs_x
    shl edx, 8
    or ecx, edx                 ; packed abs_mvd word (lo8=abs_x, hi8=abs_y)

    ; Store packed abs_mvd across [bx..bx+bw-1, by..by+bh-1]
    mov r10d, [rsp + 20]
    add r10, r12
    mov r14d, [rsp + 4]         ; by
    mov r15d, [rsp + 12]        ; bh
.sm_y:
    test r15d, r15d
    jle .add_mvp
    mov r8d, [rsp + 0]          ; bx
    mov r9d, [rsp + 8]          ; bw
.sm_x:
    test r9d, r9d
    jle .sm_yn
    mov edx, r14d
    shl edx, 2
    add edx, r8d
    mov [r10 + rdx*2], cx
    inc r8d
    dec r9d
    jmp .sm_x
.sm_yn:
    inc r14d
    dec r15d
    jmp .sm_y

.add_mvp:
    ; Add (mvdx, mvdy) to packed_mvp [rsp+16]
    mov edx, [rsp + 16]
    movsx ecx, dx               ; mvpx
    add r13d, ecx               ; mvx
    sar edx, 16                 ; mvpy
    add eax, edx                ; mvy
    shl eax, 16
    and r13d, 0xFFFF
    or eax, r13d

    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; CABAC Residual Block Decoder (ITU-T H.264 Section 9.3.3.1.3)
; h264_cabac_block(rdi=ctx, esi=cat [0..4], edx=bx_or_plane_cx, ecx=by, r8=out_blk)
; -> eax = num_nonzero (0..16)
; ============================================================================
h264_cabac_block:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    ; [rsp+0]  = cat, [rsp+4] = bx_or_pcx, [rsp+8] = by, [rsp+12] = max_num
    ; [rsp+16] = out_blk (q)
    ; [rsp+24] = start_idx (d), [rsp+28] = max_gt1 (d)
    ; [rsp+32] = sig_off (d), [rsp+36] = last_off (d), [rsp+40] = abs_off (d)
    ; [rsp+44] = n_sig (d), [rsp+48] = eq1 (d), [rsp+52] = gt1 (d)

    mov rbx, rdi
    mov [rsp + 0], esi
    mov [rsp + 4], edx
    mov [rsp + 8], ecx
    mov [rsp + 16], r8

    ; Zero output 16-dword block
    mov rdi, r8
    mov esi, 64
    call mem_zero

    ; Load category descriptor
    mov esi, [rsp + 0]
    lea r9, [rel cabac_cat_desc]
    movzx eax, byte [r9 + rsi*8 + 0]
    mov [rsp + 12], eax         ; max_num
    movzx eax, byte [r9 + rsi*8 + 1]
    mov [rsp + 24], eax         ; start_idx
    movzx r12d, byte [r9 + rsi*8 + 2] ; cbf_off
    movzx eax, byte [r9 + rsi*8 + 3]
    mov [rsp + 28], eax         ; max_gt1
    movzx eax, word [r9 + rsi*8 + 4]
    mov [rsp + 32], eax         ; sig_off
    movzx eax, word [r9 + rsi*8 + 6]
    mov [rsp + 36], eax         ; last_off
    lea r9, [rel cabac_cat_abs_off]
    movzx eax, word [r9 + rsi*2]
    mov [rsp + 40], eax         ; abs_off

    ; 1. Derive coded_block_flag context (condA + 2*condB)
    mov r13, [rbx + H_CUR_MB_PTR]
    mov eax, [rbx + H_MB_W]
    shl rax, MBI_SHIFT
    mov r14, r13
    sub r14, rax                ; top MB ptr
    movzx r15d, byte [r13 + MBI_IS_INTRA] ; default when unavail (1=intra, 0=inter)
    xor ecx, ecx                ; ctxInc = 0

    mov esi, [rsp + 0]
    cmp esi, 0
    je .cbf_cat0
    cmp esi, 3
    je .cbf_cat3
    cmp esi, 4
    je .cbf_cat4

    ; --- cat 1 (I16 AC) or cat 2 (Luma 4x4) ---
    mov edx, [rsp + 4]          ; bx
    mov r8d, [rsp + 8]          ; by
    ; Left A
    test edx, edx
    jnz .cy_ain
    test dword [rbx + H_MB_AVAIL], 1
    jz .cy_a_def
    mov eax, r8d
    shl eax, 2
    add eax, 3
    bt dword [r13 - MBI_SIZE + MBI_CBF_Y], eax
    adc ecx, 0
    jmp .cy_b
.cy_a_def:
    or ecx, r15d
    jmp .cy_b
.cy_ain:
    mov eax, r8d
    shl eax, 2
    lea eax, [eax + edx - 1]
    bt dword [r13 + MBI_CBF_Y], eax
    adc ecx, 0
.cy_b:
    ; Top B
    test r8d, r8d
    jnz .cy_bin
    test dword [rbx + H_MB_AVAIL], 2
    jz .cy_b_def
    lea eax, [edx + 12]
    bt dword [r14 + MBI_CBF_Y], eax
    jnc .dec_cbf
    or ecx, 2
    jmp .dec_cbf
.cy_b_def:
    test r15d, r15d
    jz .dec_cbf
    or ecx, 2
    jmp .dec_cbf
.cy_bin:
    lea eax, [r8d - 1]
    shl eax, 2
    add eax, edx
    bt dword [r13 + MBI_CBF_Y], eax
    jnc .dec_cbf
    or ecx, 2
    jmp .dec_cbf

    ; --- cat 0 (I16 Luma DC: bit 16 of MBI_CBF_Y; neighbor must be I_16x16 or I_PCM!) ---
.cbf_cat0:
    ; Left A (unavail->1, I_PCM->1, I_16x16->bit16, I_4x4/Inter->0!)
    test dword [rbx + H_MB_AVAIL], 1
    jz .c0_a1
    movzx eax, byte [r13 - MBI_SIZE + MBI_TYPE]
    cmp eax, 1                  ; I_16x16
    je .c0_a_chk
    cmp eax, 2                  ; I_PCM
    je .c0_a1
    jmp .c0_b                   ; I_4x4 or Inter -> 0!
.c0_a_chk:
    bt dword [r13 - MBI_SIZE + MBI_CBF_Y], 16
    jnc .c0_b
.c0_a1:
    or ecx, 1
.c0_b:
    test dword [rbx + H_MB_AVAIL], 2
    jz .c0_b1
    movzx eax, byte [r14 + MBI_TYPE]
    cmp eax, 1
    je .c0_b_chk
    cmp eax, 2
    je .c0_b1
    jmp .dec_cbf                ; I_4x4 or Inter -> 0!
.c0_b_chk:
    bt dword [r14 + MBI_CBF_Y], 16
    jnc .dec_cbf
.c0_b1:
    or ecx, 2
    jmp .dec_cbf

    ; --- cat 3 (Chroma DC: bit 8=Cb, 9=Cr of MBI_CBF_UV) ---
.cbf_cat3:
    mov eax, [rsp + 4]          ; plane (0 or 1)
    add eax, 8
    test dword [rbx + H_MB_AVAIL], 1
    jz .c3_ad
    bt dword [r13 - MBI_SIZE + MBI_CBF_UV], eax
    adc ecx, 0
    jmp .c3_b
.c3_ad:
    or ecx, r15d
.c3_b:
    test dword [rbx + H_MB_AVAIL], 2
    jz .c3_bd
    bt dword [r14 + MBI_CBF_UV], eax
    jnc .dec_cbf
    or ecx, 2
    jmp .dec_cbf
.c3_bd:
    test r15d, r15d
    jz .dec_cbf
    or ecx, 2
    jmp .dec_cbf

    ; --- cat 4 (Chroma AC: edx = (plane<<2)|cx, ecx_arg = cy) ---
.cbf_cat4:
    mov edx, [rsp + 4]
    mov r9d, edx
    and r9d, 4                  ; plane_off (0 or 4)
    and edx, 1                  ; cx
    mov r8d, [rsp + 8]          ; cy
    test edx, edx
    jnz .c4_ain
    test dword [rbx + H_MB_AVAIL], 1
    jz .c4_ad
    lea eax, [r8d*2 + 1]
    add eax, r9d
    bt dword [r13 - MBI_SIZE + MBI_CBF_UV], eax
    adc ecx, 0
    jmp .c4_b
.c4_ad:
    or ecx, r15d
    jmp .c4_b
.c4_ain:
    lea eax, [r8d*2]
    add eax, r9d
    bt dword [r13 + MBI_CBF_UV], eax
    adc ecx, 0
.c4_b:
    test r8d, r8d
    jnz .c4_bin
    test dword [rbx + H_MB_AVAIL], 2
    jz .c4_bd
    lea eax, [edx + 2]
    add eax, r9d
    bt dword [r14 + MBI_CBF_UV], eax
    jnc .dec_cbf
    or ecx, 2
    jmp .dec_cbf
.c4_bd:
    test r15d, r15d
    jz .dec_cbf
    or ecx, 2
    jmp .dec_cbf
.c4_bin:
    lea eax, [edx + r9d]
    bt dword [r13 + MBI_CBF_UV], eax
    jnc .dec_cbf
    or ecx, 2

.dec_cbf:
    lea esi, [r12d + ecx]
    mov rdi, rbx
    call cabac_dec_bin
    test eax, eax
    jz .ret_zero

    ; Record CBF = 1 in MBI_CBF_Y / MBI_CBF_UV
    mov esi, [rsp + 0]
    cmp esi, 0
    je .set_c0
    cmp esi, 3
    je .set_c3
    cmp esi, 4
    je .set_c4
    mov eax, [rsp + 8]
    shl eax, 2
    add eax, [rsp + 4]
    bts dword [r13 + MBI_CBF_Y], eax
    jmp .sig_map
.set_c0:
    bts dword [r13 + MBI_CBF_Y], 16
    jmp .sig_map
.set_c3:
    mov eax, [rsp + 4]
    add eax, 8
    bts dword [r13 + MBI_CBF_UV], eax
    jmp .sig_map
.set_c4:
    mov eax, [rsp + 4]
    mov edx, eax
    and edx, 4
    and eax, 1
    mov ecx, [rsp + 8]
    shl ecx, 1
    add eax, ecx
    add eax, edx
    bts dword [r13 + MBI_CBF_UV], eax

    ; 2. Decode Significance Map (significant_coeff_flag + last_significant_coeff_flag)
.sig_map:
    xor r12d, r12d              ; i = 0
    xor r13d, r13d              ; n_sig = 0
    mov r14d, [rsp + 12]
    dec r14d                    ; max_num - 1
.sm_loop:
    cmp r12d, r14d
    jae .sm_last_imp
    mov rdi, rbx
    mov esi, [rsp + 32]         ; sig_off
    add esi, r12d
    call cabac_dec_bin
    test eax, eax
    jz .sm_next
    mov [rbx + H_CABAC_SIG + r13], r12b
    inc r13d
    mov rdi, rbx
    mov esi, [rsp + 36]         ; last_off
    add esi, r12d
    call cabac_dec_bin
    test eax, eax
    jnz .levels_init
.sm_next:
    inc r12d
    jmp .sm_loop
.sm_last_imp:
    mov [rbx + H_CABAC_SIG + r13], r14b
    inc r13d

    ; 3. Decode coeff_abs_level_minus1 + sign in reverse order!
.levels_init:
    mov [rsp + 44], r13d        ; n_sig
    mov dword [rsp + 48], 0     ; eq1 = 0
    mov dword [rsp + 52], 0     ; gt1 = 0
    mov r12d, r13d              ; k = n_sig down to 1
.lv_loop:
    test r12d, r12d
    jle .ret_nsig
    dec r12d

    ; ctx1 = (gt1 != 0) ? 0 : min(4, 1 + eq1)
    xor ecx, ecx
    cmp dword [rsp + 52], 0
    jne .lv_b0
    mov ecx, [rsp + 48]
    inc ecx
    cmp ecx, 4
    jbe .lv_b0
    mov ecx, 4
.lv_b0:
    mov rdi, rbx
    mov esi, [rsp + 40]         ; abs_off
    add esi, ecx
    call cabac_dec_bin
    test eax, eax
    jnz .lv_gt1
    ; abs_level = 1
    inc dword [rsp + 48]
    mov r13d, 1
    jmp .lv_sign

.lv_gt1:
    ; ctx2 = 5 + min(max_gt1, gt1)
    mov ecx, [rsp + 52]
    cmp ecx, [rsp + 28]
    jbe .lv_c2
    mov ecx, [rsp + 28]
.lv_c2:
    add ecx, 5
    add ecx, [rsp + 40]
    mov r14d, ecx               ; ctx2
    inc dword [rsp + 52]
    mov r13d, 2                 ; level = 2 (abs_m1 = 1)
.lv_tu:
    cmp r13d, 15                ; abs_m1 == 14?
    jae .lv_eg0
    mov rdi, rbx
    mov esi, r14d
    call cabac_dec_bin
    test eax, eax
    jz .lv_sign
    inc r13d
    jmp .lv_tu

.lv_eg0:
    ; UEG0 bypass suffix
    xor r14d, r14d              ; k = 0
.eg0_1:
    cmp r14d, 20
    jae .eg0_r
    mov rdi, rbx
    call cabac_dec_bypass
    test eax, eax
    jz .eg0_r
    mov eax, 1
    mov ecx, r14d
    shl eax, cl
    add r13d, eax
    inc r14d
    jmp .eg0_1
.eg0_r:
    test r14d, r14d
    jz .lv_sign
    dec r14d
    mov rdi, rbx
    call cabac_dec_bypass
    mov ecx, r14d
    shl eax, cl
    add r13d, eax
    jmp .eg0_r

.lv_sign:
    mov rdi, rbx
    call cabac_dec_bypass
    test eax, eax
    jz .lv_store
    neg r13d
.lv_store:
    movzx eax, byte [rbx + H_CABAC_SIG + r12]
    cmp dword [rsp + 0], 3      ; Chroma DC 2x2: direct raster index
    je .lv_put
    add eax, [rsp + 24]         ; + start_idx
    lea r8, [rel h264_zigzag4]
    movzx eax, byte [r8 + rax]
.lv_put:
    mov r9, [rsp + 16]
    mov [r9 + rax*4], r13d
    jmp .lv_loop

.ret_nsig:
    mov eax, [rsp + 44]
    jmp .out
.ret_zero:
    xor eax, eax
.out:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; RefPicList Modification (L0 & L1), Weighted Prediction & B-Slice Decoder
; ============================================================================

; Internal: h264_parse_rplm(rdi=ctx, esi=list_idx [0 or 1]) -> rax (0 ok, -1 err)
h264_parse_rplm:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12d, esi               ; 0=L0, 1=L1

    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; ref_pic_list_modification_flag
    test eax, eax
    jz .ok

    xor r13d, r13d              ; refIdx = 0
    mov r14d, [rbx + H_FRAME_NUM] ; picNumPred
    mov ecx, [rbx + H_LOG2_MAX_FNUM]
    mov r15d, 1
    shl r15d, cl                ; MaxFrameNum
    dec r15d                    ; mask = MaxFrameNum - 1

.loop:
    cmp dword [rbx + H_BS_EOF], 0
    jne .fail
    mov rdi, rbx
    call bs_read_ue             ; idc
    cmp eax, 3
    je .ok
    cmp eax, 2
    je .lt
    cmp eax, 1
    ja .ok
    push rax
    mov rdi, rbx
    call bs_read_ue             ; abs_diff_pic_num_minus1
    inc eax
    pop rcx
    test ecx, ecx
    jnz .add_pn
    sub r14d, eax
    jmp .wrap_pn
.add_pn:
    add r14d, eax
.wrap_pn:
    and r14d, r15d              ; wrap mod MaxFrameNum

    cmp r13d, H264_MAX_REFS
    jae .loop
    xor ecx, ecx
.find:
    cmp ecx, [rbx + H_DPB_COUNT]
    jae .inc_idx
    imul rax, rcx, DPB_SLOT_SIZE
    cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    je .fn
    cmp [rbx + H_DPB_SLOTS + rax + DPB_FRAME_NUM], r14d
    je .found
.fn:
    inc ecx
    jmp .find
.found:
    lea r8, [rbx + H_REF_L0]
    mov edx, [rbx + H_NUM_REF_L0]
    test r12d, r12d
    jz .sh_ok
    lea r8, [rbx + H_REF_L1]
    mov edx, [rbx + H_NUM_REF_L1]
.sh_ok:
    cmp edx, H264_MAX_REFS - 1
    jb .sh_l
    mov edx, H264_MAX_REFS - 1
.sh_l:
    cmp edx, r13d
    jle .put
    mov eax, [r8 + rdx*4 - 4]
    mov [r8 + rdx*4], eax
    dec edx
    jmp .sh_l
.put:
    mov [r8 + r13*4], ecx
.inc_idx:
    inc r13d
    jmp .loop
.lt:
    mov rdi, rbx
    call bs_read_ue
    jmp .loop
.ok:
    ; Ensure active ref list count reflects at least H_NUM_REF_L0/L1 after RPLM (for weighted dup refs!)
    test r12d, r12d
    jnz .ok_l1
    mov eax, [rbx + H_NUM_REF_L0]
    cmp [rbx + H_REF_L0_CNT], eax
    jae .ok_ret
    mov [rbx + H_REF_L0_CNT], eax
    jmp .ok_ret
.ok_l1:
    mov eax, [rbx + H_NUM_REF_L1]
    cmp [rbx + H_REF_L1_CNT], eax
    jae .ok_ret
    mov [rbx + H_REF_L1_CNT], eax
.ok_ret:
    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_parse_pred_weight_table(rdi=ctx)
h264_parse_pred_weight_table:
    push rbx
    push r12
    push r13
    mov rbx, rdi

    call bs_read_ue             ; luma_log2_weight_denom
    cmp eax, 7
    jbe .ld_ok
    mov eax, 7
.ld_ok:
    mov [rbx + H_LUMA_W_DENOM], eax
    mov rdi, rbx
    call bs_read_ue             ; chroma_log2_weight_denom
    cmp eax, 7
    jbe .cd_ok
    mov eax, 7
.cd_ok:
    mov [rbx + H_CHROMA_W_DENOM], eax

    ; Default weights = (1 << denom), offsets = 0
    mov ecx, [rbx + H_LUMA_W_DENOM]
    mov r12d, 1
    shl r12d, cl
    mov ecx, [rbx + H_CHROMA_W_DENOM]
    mov r13d, 1
    shl r13d, cl
    xor ecx, ecx
.def_l:
    cmp ecx, 16
    jae .read_l0
    mov [rbx + H_WL0_Y + rcx*2], r12w
    mov word [rbx + H_OL0_Y + rcx*2], 0
    mov [rbx + H_WL0_U + rcx*2], r13w
    mov word [rbx + H_OL0_U + rcx*2], 0
    mov [rbx + H_WL0_V + rcx*2], r13w
    mov word [rbx + H_OL0_V + rcx*2], 0
    inc ecx
    jmp .def_l

.read_l0:
    xor r12d, r12d
.l0_loop:
    cmp r12d, [rbx + H_NUM_REF_L0]
    jae .chk_l1
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; luma_weight_l0_flag
    test eax, eax
    jz .l0_c
    mov dword [rbx + H_W_USE], 1
    mov rdi, rbx
    call bs_read_se
    mov [rbx + H_WL0_Y + r12*2], ax
    mov rdi, rbx
    call bs_read_se
    mov [rbx + H_OL0_Y + r12*2], ax
.l0_c:
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits           ; chroma_weight_l0_flag
    test eax, eax
    jz .l0_n
    mov dword [rbx + H_W_USE], 1
    mov rdi, rbx
    call bs_read_se
    mov [rbx + H_WL0_U + r12*2], ax
    mov rdi, rbx
    call bs_read_se
    mov [rbx + H_OL0_U + r12*2], ax
    mov rdi, rbx
    call bs_read_se
    mov [rbx + H_WL0_V + r12*2], ax
    mov rdi, rbx
    call bs_read_se
    mov [rbx + H_OL0_V + r12*2], ax
.l0_n:
    inc r12d
    jmp .l0_loop

.chk_l1:
    cmp dword [rbx + H_SLICE_TYPE], 1
    jne .done
    xor r12d, r12d
.l1_loop:
    cmp r12d, [rbx + H_NUM_REF_L1]
    jae .done
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits
    test eax, eax
    jz .l1_c
    mov rdi, rbx
    call bs_read_se
    mov rdi, rbx
    call bs_read_se
.l1_c:
    mov rdi, rbx
    mov esi, 1
    call bs_read_bits
    test eax, eax
    jz .l1_n
    mov rdi, rbx
    call bs_read_se
    mov rdi, rbx
    call bs_read_se
    mov rdi, rbx
    call bs_read_se
    mov rdi, rbx
    call bs_read_se
.l1_n:
    inc r12d
    jmp .l1_loop
.done:
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_weight_plane(rdi=ptr, esi=stride, edx=w, ecx=h, r8d=weight, r9d=offset, [rsp+8]=denom)
h264_weight_plane:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    mov r10d, [rbp + 16]        ; denom
    ; Skip if weight == (1<<denom) && offset == 0
    mov eax, 1
    push rcx
    mov ecx, r10d
    shl eax, cl
    pop rcx
    cmp eax, r8d
    jne .go
    test r9d, r9d
    jz .done
.go:
    xor r11d, r11d              ; round = denom ? (1 << (denom-1)) : 0
    test r10d, r10d
    jz .yloop
    mov r11d, 1
    push rcx
    lea ecx, [r10d - 1]
    shl r11d, cl
    pop rcx
.yloop:
    test ecx, ecx
    jle .done
    xor r12d, r12d
.xloop:
    cmp r12d, edx
    jae .yn
    movzx eax, byte [rdi + r12]
    imul eax, r8d
    add eax, r11d
    push rcx
    mov ecx, r10d
    sar eax, cl
    pop rcx
    add eax, r9d
    test eax, eax
    jns .hi
    xor eax, eax
.hi:
    cmp eax, 255
    jle .st
    mov eax, 255
.st:
    mov [rdi + r12], al
    inc r12d
    jmp .xloop
.yn:
    movsxd rax, esi
    add rdi, rax
    dec ecx
    jmp .yloop
.done:
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_apply_p_weight(rdi=ctx, esi=dx, edx=dy, ecx=pw, r8d=ph, r9d=ref_idx)
h264_apply_p_weight:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    and r9d, 15
    mov r12d, esi               ; dx
    mov r13d, edx               ; dy
    mov r14d, ecx               ; pw
    mov r15d, r8d               ; ph
    push r9                     ; save ref_idx

    ; Luma
    mov eax, [rbx + H_Y_STRIDE]
    imul rax, r13
    add rax, r12
    add rax, [rbx + H_CUR_Y]
    mov edi, [rbx + H_LUMA_W_DENOM]
    push rdi
    mov rdi, rax
    mov esi, [rbx + H_Y_STRIDE]
    mov edx, r14d
    mov ecx, r15d
    movsx r8d, word [rbx + H_WL0_Y + r9*2]
    movsx r9d, word [rbx + H_OL0_Y + r9*2]
    call h264_weight_plane
    add rsp, 8

    ; Chroma Cb & Cr
    pop r9
    shr r12d, 1
    shr r13d, 1
    shr r14d, 1
    shr r15d, 1
    mov eax, [rbx + H_UV_STRIDE]
    imul rax, r13
    add rax, r12
    push rax
    push r9
    mov edi, [rbx + H_CHROMA_W_DENOM]
    push rdi
    mov rdi, [rbx + H_CUR_U]
    add rdi, rax
    mov esi, [rbx + H_UV_STRIDE]
    mov edx, r14d
    mov ecx, r15d
    movsx r8d, word [rbx + H_WL0_U + r9*2]
    movsx r9d, word [rbx + H_OL0_U + r9*2]
    call h264_weight_plane
    add rsp, 8
    pop r9
    pop rax
    mov edi, [rbx + H_CHROMA_W_DENOM]
    push rdi
    mov rdi, [rbx + H_CUR_V]
    add rdi, rax
    mov esi, [rbx + H_UV_STRIDE]
    mov edx, r14d
    mov ecx, r15d
    movsx r8d, word [rbx + H_WL0_V + r9*2]
    movsx r9d, word [rbx + H_OL0_V + r9*2]
    call h264_weight_plane
    add rsp, 8

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_sort_poc_range(rdi=ctx, esi=start, edx=end, ecx=asc [0=desc, 1=asc])
h264_sort_poc_range:
    push r12
    lea r12d, [esi + 1]
.so:
    cmp r12d, edx
    jae .done
    mov r8d, r12d
.si:
    cmp r8d, esi
    jle .sn
    mov r9d, [rdi + H_REF_L0 + r8*4 - 4]
    mov r10d, [rdi + H_REF_L0 + r8*4]
    imul rax, r9, DPB_SLOT_SIZE
    imul r11, r10, DPB_SLOT_SIZE
    mov eax, [rdi + H_DPB_SLOTS + rax + DPB_POC]
    test ecx, ecx
    jz .desc
    cmp eax, [rdi + H_DPB_SLOTS + r11 + DPB_POC]
    jle .sn
    jmp .swp
.desc:
    cmp eax, [rdi + H_DPB_SLOTS + r11 + DPB_POC]
    jge .sn
.swp:
    mov [rdi + H_REF_L0 + r8*4 - 4], r10d
    mov [rdi + H_REF_L0 + r8*4], r9d
    dec r8d
    jmp .si
.sn:
    inc r12d
    jmp .so
.done:
    pop r12
    ret

; Internal: h264_build_ref_lists_b(rdi=ctx)
; ITU-T Section 8.2.4.2.3: POC-sorted RefPicList0 & RefPicList1 for B-slices.
h264_build_ref_lists_b:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r14d, [rbx + H_CUR_POC]

    xor r12d, r12d
    xor ecx, ecx
.l0_p:
    cmp ecx, [rbx + H_DPB_COUNT]
    jae .l0_sp
    imul rax, rcx, DPB_SLOT_SIZE
    cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    je .l0_pn
    cmp [rbx + H_DPB_SLOTS + rax + DPB_POC], r14d
    jge .l0_pn
    mov [rbx + H_REF_L0 + r12*4], ecx
    inc r12d
.l0_pn:
    inc ecx
    jmp .l0_p
.l0_sp:
    mov rdi, rbx
    xor esi, esi
    mov edx, r12d
    xor ecx, ecx                ; descending
    call h264_sort_poc_range

    mov r13d, r12d
    xor ecx, ecx
.l0_fc:
    cmp ecx, [rbx + H_DPB_COUNT]
    jae .l0_sf
    imul rax, rcx, DPB_SLOT_SIZE
    cmp dword [rbx + H_DPB_SLOTS + rax + DPB_USED], 0
    je .l0_fn
    cmp [rbx + H_DPB_SLOTS + rax + DPB_POC], r14d
    jl .l0_fn
    mov [rbx + H_REF_L0 + r12*4], ecx
    inc r12d
.l0_fn:
    inc ecx
    jmp .l0_fc
.l0_sf:
    mov rdi, rbx
    mov esi, r13d
    mov edx, r12d
    mov ecx, 1                  ; ascending
    call h264_sort_poc_range

.l0_done:
    mov [rbx + H_REF_L0_CNT], r12d
    ; --- Build L1: future part L0[r13..r12-1] FIRST, then past part L0[0..r13-1]! ---
    xor r15d, r15d
    mov ecx, r13d
.l1_f:
    cmp ecx, r12d
    jae .l1_p_init
    mov eax, [rbx + H_REF_L0 + rcx*4]
    mov [rbx + H_REF_L1 + r15*4], eax
    inc r15d
    inc ecx
    jmp .l1_f
.l1_p_init:
    xor ecx, ecx
.l1_p:
    cmp ecx, r13d
    jae .l1_done
    mov eax, [rbx + H_REF_L0 + rcx*4]
    mov [rbx + H_REF_L1 + r15*4], eax
    inc r15d
    inc ecx
    jmp .l1_p
.l1_done:
    mov [rbx + H_REF_L1_CNT], r15d

    ; If cnt > 1 and L1 == L0 element-by-element, swap L1[0] and L1[1]
    cmp r15d, 1
    jle .chk_empty
    xor ecx, ecx
.cmp_l:
    cmp ecx, r15d
    jae .do_swap
    mov eax, [rbx + H_REF_L0 + rcx*4]
    cmp eax, [rbx + H_REF_L1 + rcx*4]
    jne .chk_empty
    inc ecx
    jmp .cmp_l
.do_swap:
    mov eax, [rbx + H_REF_L1]
    mov edx, [rbx + H_REF_L1 + 4]
    mov [rbx + H_REF_L1], edx
    mov [rbx + H_REF_L1 + 4], eax

.chk_empty:
    test r12d, r12d
    jnz .done
    mov dword [rbx + H_REF_L0], 0
    mov dword [rbx + H_REF_L0_CNT], 1
    mov dword [rbx + H_REF_L1], 0
    mov dword [rbx + H_REF_L1_CNT], 1
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Internal: h264_bipred_blend(rdi=dst_p0, rsi=dst_stride, rdx=src_p1, ecx=src_stride,
;                             r8d=w, r9d=h, [rbp+16]=w0_w1 [lo16=w0, hi16=w1])
; Blends dst = clip((w0*p0 + w1*p1 + 32) >> 6), or (p0 + p1 + 1) >> 1 if w0==32 && w1==32.
h264_bipred_blend:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    mov r10d, [rbp + 16]
    movsx r11d, r10w            ; w0
    sar r10d, 16                ; w1
    movsxd rsi, esi
    movsxd rcx, ecx

    cmp r11d, 32
    jne .w_y
    cmp r10d, 32
    jne .w_y
    ; Fast equal-weight average: (p0 + p1 + 1) >> 1
.eq_y:
    test r9d, r9d
    jle .done
    xor r12d, r12d
.eq_x:
    cmp r12d, r8d
    jae .eq_yn
    movzx eax, byte [rdi + r12]
    movzx ebx, byte [rdx + r12]
    lea eax, [eax + ebx + 1]
    shr eax, 1
    mov [rdi + r12], al
    inc r12d
    jmp .eq_x
.eq_yn:
    add rdi, rsi
    add rdx, rcx
    dec r9d
    jmp .eq_y

    ; Implicit weighted average: clip((w0*p0 + w1*p1 + 32) >> 6)
.w_y:
    test r9d, r9d
    jle .done
    xor r12d, r12d
.w_x:
    cmp r12d, r8d
    jae .w_yn
    movzx eax, byte [rdi + r12]
    imul eax, r11d
    movzx ebx, byte [rdx + r12]
    imul ebx, r10d
    lea eax, [eax + ebx + 32]
    sar eax, 6
    test eax, eax
    jns .w_hi
    xor eax, eax
.w_hi:
    cmp eax, 255
    jle .w_st
    mov eax, 255
.w_st:
    mov [rdi + r12], al
    inc r12d
    jmp .w_x
.w_yn:
    add rdi, rsi
    add rdx, rcx
    dec r9d
    jmp .w_y
.done:
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_mc_b_partition(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh, r9d=pred_flags [1=L0,2=L1,3=Bi],
;                               [rbp+16]=refs [lo16=ref0, hi16=ref1], [rbp+24]=mv0, [rbp+32]=mv1)
h264_mc_b_partition:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    ; [rsp+0]=bx, [rsp+4]=by, [rsp+8]=bw, [rsp+12]=bh, [rsp+16]=pred_flags, [rsp+20]=w0_w1
    mov rbx, rdi
    mov [rsp + 0], esi
    mov [rsp + 4], edx
    mov [rsp + 8], ecx
    mov [rsp + 12], r8d
    mov [rsp + 16], r9d

    cmp r9d, 1
    je .only_l0
    cmp r9d, 2
    je .only_l1

    ; --- Bi-prediction (L0 into cur frame, L1 into H_B_MC_Y/U/V, then blend!) ---
    mov dword [rbx + H_CUR_MV_LIST], 0
    mov eax, [rbp + 16]
    movsx r9d, ax               ; ref0
    mov eax, [rbp + 24]         ; mv0
    push rax
    mov rdi, rbx
    call h264_mc_partition
    add rsp, 8

    ; Compute L1 ref base ptr
    mov eax, [rbp + 16]
    sar eax, 16                 ; ref1
    test eax, eax
    jns .r1_lo
    xor eax, eax
.r1_lo:
    cmp eax, [rbx + H_REF_L1_CNT]
    jb .r1_ok
    xor eax, eax
.r1_ok:
    mov r12d, [rbx + H_REF_L1 + rax*4] ; dpb_slot1
    imul rax, r12, DPB_SLOT_SIZE
    mov r14, [rbx + H_DPB_SLOTS + rax + DPB_BASE]
    test r14, r14
    jz .done

    ; Compute implicit bipred weights (w0, w1) if weighted_bipred_idc == 2
    mov dword [rsp + 20], (32 << 16) | 32
    cmp dword [rbx + H_WEIGHTED_BIPRED], 2
    jne .do_l1_mc
    mov eax, [rbp + 16]
    movsx eax, ax
    cmp eax, [rbx + H_REF_L0_CNT]
    jb .r0_w
    xor eax, eax
.r0_w:
    mov eax, [rbx + H_REF_L0 + rax*4]
    imul rax, DPB_SLOT_SIZE
    mov r10d, [rbx + H_DPB_SLOTS + rax + DPB_POC] ; poc0
    imul rax, r12, DPB_SLOT_SIZE
    mov r11d, [rbx + H_DPB_SLOTS + rax + DPB_POC] ; poc1
    mov ecx, r11d
    sub ecx, r10d               ; td = poc1 - poc0
    cmp ecx, -128
    jge .td_lo
    mov ecx, -128
.td_lo:
    cmp ecx, 127
    jle .td_hi
    mov ecx, 127
.td_hi:
    test ecx, ecx
    jz .do_l1_mc
    mov eax, ecx
    sar eax, 1
    test eax, eax
    jns .td_abs
    neg eax
.td_abs:
    add eax, 16384
    cdq
    idiv ecx                    ; tx = (16384 + abs(td>>1)) / td
    mov r8d, [rbx + H_CUR_POC]
    sub r8d, r10d               ; tb = cur_poc - poc0
    cmp r8d, -128
    jge .tb_lo
    mov r8d, -128
.tb_lo:
    cmp r8d, 127
    jle .tb_hi
    mov r8d, 127
.tb_hi:
    imul eax, r8d
    add eax, 32
    sar eax, 6                  ; distScaleFactor
    cmp eax, -1024
    jge .ds_lo
    mov eax, -1024
.ds_lo:
    cmp eax, 1023
    jle .ds_hi
    mov eax, 1023
.ds_hi:
    sar eax, 2                  ; w1
    cmp eax, -64
    jl .do_l1_mc
    cmp eax, 128
    jg .do_l1_mc
    mov edx, 64
    sub edx, eax                ; w0 = 64 - w1
    shl eax, 16
    and edx, 0xFFFF
    or eax, edx
    mov [rsp + 20], eax

.do_l1_mc:
    ; Temporarily set H_Y_STRIDE=16, H_UV_STRIDE=8? NO! h264_mc_luma/chroma use H_Y_STRIDE for BOTH ref & dst!
    ; Even cleaner: save 16x16 cur_y (and 8x8 cur_u, cur_v) of this partition into H_B_MC_Y/U/V,
    ; then run standard h264_mc_partition for L1 straight into cur_y/u/v, then blend H_B_MC (L0) with cur (L1)!
    mov r12d, [rbx + H_CUR_MB_X]
    shl r12d, 4
    mov eax, [rsp + 0]
    lea r12d, [r12d + eax*4]    ; dst_x
    mov r13d, [rbx + H_CUR_MB_Y]
    shl r13d, 4
    mov eax, [rsp + 4]
    lea r13d, [r13d + eax*4]    ; dst_y
    mov [rsp + 24], r12d
    mov [rsp + 28], r13d

    ; Copy L0 luma partition (pw x ph) from cur_y -> H_B_MC_Y (stride 16)
    mov eax, [rbx + H_Y_STRIDE]
    imul rax, r13
    add rax, r12
    add rax, [rbx + H_CUR_Y]
    mov r14, rax                ; cur_y_part
    lea r15, [rbx + H_B_MC_Y]
    mov ecx, [rsp + 12]
    shl ecx, 2                  ; ph
    mov r8d, [rsp + 8]
    shl r8d, 2                  ; pw
    movsxd r9, dword [rbx + H_Y_STRIDE]
.cp_ly:
    test ecx, ecx
    jle .cp_uv
    xor edx, edx
.cp_lx:
    cmp edx, r8d
    jae .cp_lyn
    mov al, [r14 + rdx]
    mov [r15 + rdx], al
    inc edx
    jmp .cp_lx
.cp_lyn:
    add r14, r9
    add r15, 16
    dec ecx
    jmp .cp_ly

.cp_uv:
    ; Copy L0 Cb & Cr partitions (pw/2 x ph/2) -> H_B_MC_U / H_B_MC_V (stride 8)
    mov eax, r13d
    shr eax, 1
    imul eax, [rbx + H_UV_STRIDE]
    mov ecx, r12d
    shr ecx, 1
    add rax, rcx
    mov [rsp + 32], rax         ; uv_part_off
    mov r14, [rbx + H_CUR_U]
    add r14, rax
    mov r10, [rbx + H_CUR_V]
    add r10, rax
    lea r15, [rbx + H_B_MC_U]
    lea r11, [rbx + H_B_MC_V]
    mov ecx, [rsp + 12]
    shl ecx, 1                  ; ch = ph/2
    mov r8d, [rsp + 8]
    shl r8d, 1                  ; cw = pw/2
    movsxd r9, dword [rbx + H_UV_STRIDE]
.cp_uy:
    test ecx, ecx
    jle .run_l1
    xor edx, edx
.cp_ux:
    cmp edx, r8d
    jae .cp_uyn
    mov al, [r14 + rdx]
    mov [r15 + rdx], al
    mov al, [r10 + rdx]
    mov [r11 + rdx], al
    inc edx
    jmp .cp_ux
.cp_uyn:
    add r14, r9
    add r10, r9
    add r15, 8
    add r11, 8
    dec ecx
    jmp .cp_uy

.run_l1:
    ; Run L1 MC directly into cur_y/u/v!
    mov dword [rbx + H_CUR_MV_LIST], 1
    mov eax, [rbp + 16]
    sar eax, 16
    mov r9d, eax                ; ref1
    mov eax, [rbp + 32]         ; mv1
    push rax
    mov rdi, rbx
    mov esi, [rsp + 0 + 8]
    mov edx, [rsp + 4 + 8]
    mov ecx, [rsp + 8 + 8]
    mov r8d, [rsp + 12 + 8]
    call h264_mc_partition
    add rsp, 8
    mov dword [rbx + H_CUR_MV_LIST], 0

    ; Swap w0 & w1 because dst currently holds L1 (p1) and H_B_MC holds L0 (p0)!
    mov eax, [rsp + 20]         ; lo16=w0, hi16=w1
    rol eax, 16                 ; lo16=w1 (for dst=p1), hi16=w0 (for src=p0)!
    mov [rsp + 20], eax

    ; Blend Luma
    mov eax, [rbx + H_Y_STRIDE]
    mov ecx, [rsp + 28]
    imul rax, rcx
    mov ecx, [rsp + 24]
    add rax, rcx
    add rax, [rbx + H_CUR_Y]
    mov edi, [rsp + 20]
    push rdi
    mov rdi, rax
    mov esi, [rbx + H_Y_STRIDE]
    lea rdx, [rbx + H_B_MC_Y]
    mov ecx, 16
    mov r8d, [rsp + 8 + 8]
    shl r8d, 2
    mov r9d, [rsp + 12 + 8]
    shl r9d, 2
    call h264_bipred_blend
    add rsp, 8

    ; Blend Cb
    mov edi, [rsp + 20]
    push rdi
    mov rdi, [rbx + H_CUR_U]
    add rdi, [rsp + 32 + 8]
    mov esi, [rbx + H_UV_STRIDE]
    lea rdx, [rbx + H_B_MC_U]
    mov ecx, 8
    mov r8d, [rsp + 8 + 8]
    shl r8d, 1
    mov r9d, [rsp + 12 + 8]
    shl r9d, 1
    call h264_bipred_blend
    add rsp, 8

    ; Blend Cr
    mov edi, [rsp + 20]
    push rdi
    mov rdi, [rbx + H_CUR_V]
    add rdi, [rsp + 32 + 8]
    mov esi, [rbx + H_UV_STRIDE]
    lea rdx, [rbx + H_B_MC_V]
    mov ecx, 8
    mov r8d, [rsp + 8 + 8]
    shl r8d, 1
    mov r9d, [rsp + 12 + 8]
    shl r9d, 1
    call h264_bipred_blend
    add rsp, 8
    jmp .done

.only_l0:
    mov dword [rbx + H_CUR_MV_LIST], 0
    mov eax, [rbp + 16]
    movsx r9d, ax
    mov eax, [rbp + 24]
    push rax
    mov rdi, rbx
    call h264_mc_partition
    add rsp, 8
    jmp .done

.only_l1:
    mov dword [rbx + H_CUR_MV_LIST], 1
    mov eax, [rbp + 16]
    sar eax, 16
    mov r9d, eax
    mov eax, [rbp + 32]
    push rax
    mov rdi, rbx
    call h264_mc_partition
    add rsp, 8
    mov dword [rbx + H_CUR_MV_LIST], 0

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_min_pos_ref(edi=rA, esi=rB, edx=rC) -> eax (min >=0, or -1)
h264_min_pos_ref:
    mov eax, 127
    test edi, edi
    js .b
    cmp edi, eax
    jge .b
    mov eax, edi
.b:
    test esi, esi
    js .c
    cmp esi, eax
    jge .c
    mov eax, esi
.c:
    test edx, edx
    js .fin
    cmp edx, eax
    jge .fin
    mov eax, edx
.fin:
    cmp eax, 127
    jne .ok
    mov eax, -1
.ok:
    ret

; Internal: h264_decode_b_direct(rdi=ctx, esi=bx, edx=by, ecx=bw, r8d=bh)
; ITU-T Section 8.4.1.2.2 Spatial Direct MV prediction + colocated zero-MV check + MC.
h264_decode_b_direct:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48
    ; [rsp+0]=bx, [rsp+4]=by, [rsp+8]=bw, [rsp+12]=bh
    ; [rsp+16]=ref0, [rsp+20]=ref1, [rsp+24]=mv0, [rsp+28]=mv1
    ; [rsp+32]=pred_flags, [rsp+36]=col_mask (u16), [rsp+40]=direct_zero_flag
    mov rbx, rdi
    mov [rsp + 0], esi
    mov [rsp + 4], edx
    mov [rsp + 8], ecx
    mov [rsp + 12], r8d

    ; Derive refIdxL0 and refIdxL1 via shared 2-iteration loop over list = 0..1
    xor r14d, r14d
.dir_ref_l:
    cmp r14d, 2
    jae .dir_ref_done
    mov [rbx + H_CUR_MV_LIST], r14d
    mov rdi, rbx
    mov esi, -1
    xor edx, edx
    call h264_get_nb_mv
    mov r12d, edx               ; rA
    mov rdi, rbx
    xor esi, esi
    mov edx, -1
    call h264_get_nb_mv
    mov r13d, edx               ; rB
    mov rdi, rbx
    mov esi, 4
    mov edx, -1
    call h264_get_nb_mv
    test ecx, ecx
    jnz .dir_c_ok
    mov rdi, rbx
    mov esi, -1
    mov edx, -1
    call h264_get_nb_mv
.dir_c_ok:
    mov edi, r12d
    mov esi, r13d
    call h264_min_pos_ref
    mov [rsp + 16 + r14*4], eax
    inc r14d
    jmp .dir_ref_l
.dir_ref_done:
    mov dword [rbx + H_CUR_MV_LIST], 0

    mov dword [rsp + 24], 0
    mov dword [rsp + 28], 0
    mov dword [rsp + 40], 0     ; directZeroPredFlag = 0

    ; If both ref0 < 0 && ref1 < 0 -> directZeroPredFlag = 1, ref0=0, ref1=0, mv0=0, mv1=0
    mov eax, [rsp + 16]
    and eax, [rsp + 20]
    jns .has_ref
    mov dword [rsp + 40], 1
    mov dword [rsp + 16], 0
    mov dword [rsp + 20], 0
    mov dword [rsp + 32], 3
    jmp .fetch_col

.has_ref:
    xor r14d, r14d              ; pred_flags
    cmp dword [rsp + 16], 0
    jl .chk_mv1
    or r14d, 1
    mov dword [rbx + H_CUR_MV_LIST], 0
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, [rsp + 16]
    xor r9d, r9d
    call h264_predict_mv
    mov [rsp + 24], eax
.chk_mv1:
    cmp dword [rsp + 20], 0
    jl .set_pf
    or r14d, 2
    mov dword [rbx + H_CUR_MV_LIST], 1
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, [rsp + 20]
    xor r9d, r9d
    call h264_predict_mv
    mov [rsp + 28], eax
.set_pf:
    mov dword [rbx + H_CUR_MV_LIST], 0
    mov [rsp + 32], r14d

.fetch_col:
    ; Fetch colocated zero-MV 16-bit mask from RefPicList1[0]
    xor eax, eax
    mov r8, [rbx + H_COL_ZERO_PTR]
    test r8, r8
    jz .col_ok
    mov ecx, [rbx + H_REF_L1]   ; dpb slot of L1[0]
    mov edx, [rbx + H_MB_COUNT]
    imul rcx, rdx
    add ecx, [rbx + H_CUR_MB_IDX]
    movzx eax, word [r8 + rcx*2]
.col_ok:
    mov [rsp + 36], eax

    ; Run per-8x8 quadrant inside [bx..bx+bw, by..by+bh] (direct_8x8_inference)
    mov r12d, [rsp + 4]         ; qy = by
    mov r14d, r12d
    add r14d, [rsp + 12]        ; by + bh
.qy_l:
    cmp r12d, r14d
    jae .done
    mov r13d, [rsp + 0]         ; qx = bx
    mov r15d, r13d
    add r15d, [rsp + 8]         ; bx + bw
.qx_l:
    cmp r13d, r15d
    jae .qy_n
    ; Corner 4x4 block in this 8x8 quadrant: ((qx?3:0), (qy?3:0))
    xor ecx, ecx
    test r13d, r13d
    jz .c_y
    add ecx, 3
.c_y:
    test r12d, r12d
    jz .c_chk
    add ecx, 12
.c_chk:
    mov r8d, [rsp + 24]         ; mv0_q
    mov r9d, [rsp + 28]         ; mv1_q
    cmp dword [rsp + 40], 0
    jne .q_go
    bt dword [rsp + 36], ecx
    jnc .q_go
    cmp dword [rsp + 16], 0
    jne .cz1
    xor r8d, r8d
.cz1:
    cmp dword [rsp + 20], 0
    jne .q_go
    xor r9d, r9d
.q_go:
    ; Store L0 and L1 MVs for this 8x8 quadrant
    push r8
    push r9
    test dword [rsp + 32 + 16], 1
    jz .st_q1
    mov dword [rbx + H_CUR_MV_LIST], 0
    mov eax, [rsp + 16 + 16]
    push rax
    mov rdi, rbx
    mov esi, r13d
    mov edx, r12d
    mov ecx, 2
    mov r8d, 2
    mov r9d, [rsp + 8 + 8]      ; mv0_q
    call h264_store_part_mv
    add rsp, 8
.st_q1:
    test dword [rsp + 32 + 16], 2
    jz .mc_q
    mov dword [rbx + H_CUR_MV_LIST], 1
    mov eax, [rsp + 20 + 16]
    push rax
    mov rdi, rbx
    mov esi, r13d
    mov edx, r12d
    mov ecx, 2
    mov r8d, 2
    mov r9d, [rsp + 0 + 8]      ; mv1_q
    call h264_store_part_mv
    add rsp, 8
    mov dword [rbx + H_CUR_MV_LIST], 0
.mc_q:
    pop r9                      ; mv1_q
    pop r8                      ; mv0_q
    ; Pack refs: lo16=ref0, hi16=ref1
    mov eax, [rsp + 20]
    shl eax, 16
    mov edx, [rsp + 16]
    and edx, 0xFFFF
    or eax, edx
    push r9                     ; mv1
    push r8                     ; mv0
    push rax                    ; refs
    mov rdi, rbx
    mov esi, r13d
    mov edx, r12d
    mov ecx, 2
    mov r8d, 2
    mov r9d, [rsp + 32 + 24]    ; pred_flags
    call h264_mc_b_partition
    add rsp, 24

    add r13d, 2
    jmp .qx_l
.qy_n:
    add r12d, 2
    jmp .qy_l

.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Internal: h264_decode_b_skip_mb(rdi=ctx)
h264_decode_b_skip_mb:
    push rbx
    mov rbx, rdi
    mov r8, [rbx + H_CUR_MB_PTR]
    mov byte [r8 + MBI_TYPE], 8
    mov byte [r8 + MBI_IS_INTRA], 0
    mov byte [r8 + MBI_IS_SKIP], 1
    mov byte [r8 + MBI_IS_DIRECT], 1
    mov dword [rbx + H_LAST_QP_DELTA], 0
    mov eax, [rbx + H_CUR_QP]
    mov [r8 + MBI_QP], al
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 4
    call h264_decode_b_direct
    pop rbx
    ret

; Internal: h264_decode_b_mb(rdi=ctx, esi=b_mb_type) -> rax (0 ok, -1 err)
h264_decode_b_mb:
    cmp esi, 23
    jb .is_b_inter
    sub esi, 23
    jmp h264_decode_intra_mb

.is_b_inter:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64
    ; [rsp+0]=b_type, [rsp+4]=shape, [rsp+8]=dir0, [rsp+12]=dir1
    ; [rsp+16]=ref0_0, [rsp+20]=ref0_1, [rsp+24]=ref1_0, [rsp+28]=ref1_1
    ; [rsp+32]=mv0_0,  [rsp+36]=mv0_1,  [rsp+40]=mv1_0,  [rsp+44]=mv1_1
    ; [rsp+48]=max_ref0, [rsp+52]=max_ref1, [rsp+56]=cbp_l, [rsp+60]=cbp_c

    mov rbx, rdi
    mov [rsp + 0], esi
    mov r12, [rbx + H_CUR_MB_PTR]
    mov byte [r12 + MBI_TYPE], 9
    mov byte [r12 + MBI_IS_INTRA], 0

    mov eax, [rbx + H_NUM_REF_L0]
    dec eax
    mov [rsp + 48], eax
    mov eax, [rbx + H_NUM_REF_L1]
    dec eax
    mov [rsp + 52], eax

    lea r8, [rel h264_b_mb_desc]
    movzx eax, byte [r8 + rsi*2]        ; shape (0..4)
    mov [rsp + 4], eax
    movzx ecx, byte [r8 + rsi*2 + 1]
    mov edx, ecx
    and edx, 3
    mov [rsp + 8], edx                  ; dir0
    shr ecx, 2
    and ecx, 3
    mov [rsp + 12], ecx                 ; dir1

    cmp eax, 0
    je .b_dir16
    cmp eax, 4
    je .b_8x8

    ; --- Shapes 1 (16x16), 2 (16x8), 3 (8x16) ---
    mov qword [rsp + 16], 0     ; ref0_0, ref0_1
    mov qword [rsp + 24], 0     ; ref1_0, ref1_1
    mov qword [rsp + 32], 0     ; mv0_0, mv0_1
    mov qword [rsp + 40], 0     ; mv1_0, mv1_1

    mov r14d, 4                 ; bw
    mov r15d, 4                 ; bh
    cmp eax, 2
    jne .g_chk3
    mov r15d, 2
    jmp .b_refs_init
.g_chk3:
    cmp eax, 3
    jne .b_refs_init
    mov r14d, 2

.b_refs_init:
    ; Unified loop: list = 0..1, part = 0..(shape>=2 ? 1 : 0)
    xor r13d, r13d              ; list = 0 then 1
.b_ref_list:
    cmp r13d, 2
    jae .b_mvs_init
    mov [rbx + H_CUR_MV_LIST], r13d
    xor ebp, ebp                ; part = 0..1
.b_ref_part:
    test ebp, ebp
    jz .brp_go
    cmp dword [rsp + 4], 1
    je .b_ref_ln
.brp_go:
    mov eax, [rsp + 8 + rbp*4]  ; dir_p
    mov ecx, r13d
    inc ecx                     ; mask: 1 (L0) or 2 (L1)
    test eax, ecx
    jz .b_ref_pn
    ; Compute (bx, by) for part p
    xor esi, esi
    xor edx, edx
    test ebp, ebp
    jz .brp_rd
    cmp dword [rsp + 4], 2
    je .brp_168
    mov esi, 2
    jmp .brp_rd
.brp_168:
    mov edx, 2
.brp_rd:
    xor eax, eax
    cmp dword [rsp + 48 + r13*4], 0
    jle .brp_st
    push rsi
    push rdx
    mov rdi, rbx
    mov ecx, [rsp + 48 + 16 + r13*4]
    call h264_read_ref_idx
    pop rdx
    pop rsi
.brp_st:
    lea ecx, [r13d*2 + ebp]
    mov [rsp + 16 + rcx*4], eax
    mov rdi, rbx
    mov ecx, r14d
    mov r8d, r15d
    mov r9d, eax
    call h264_fill_part_ref
.b_ref_pn:
    inc ebp
    cmp ebp, 2
    jb .b_ref_part
.b_ref_ln:
    inc r13d
    jmp .b_ref_list

.b_mvs_init:
    ; Unified loop: list = 0..1, part = 0..(shape>=2 ? 1 : 0)
    xor r13d, r13d              ; list = 0..1
.b_mv_list:
    cmp r13d, 2
    jae .run_b_mc
    mov [rbx + H_CUR_MV_LIST], r13d
    xor ebp, ebp                ; part = 0..1
.b_mv_part:
    test ebp, ebp
    jz .bmp_go
    cmp dword [rsp + 4], 1
    je .b_mv_ln
.bmp_go:
    mov eax, [rsp + 8 + rbp*4]  ; dir_p
    mov ecx, r13d
    inc ecx
    test eax, ecx
    jz .b_mv_pn
    ; Compute (bx, by, dir_mode) for (shape, part)
    xor esi, esi
    xor edx, edx
    xor r9d, r9d
    mov eax, [rsp + 4]
    cmp eax, 2
    je .bmp_168
    cmp eax, 3
    jne .bmp_pred
    mov r9d, 3
    test ebp, ebp
    jz .bmp_pred
    mov esi, 2
    mov r9d, 4
    jmp .bmp_pred
.bmp_168:
    mov r9d, 1
    test ebp, ebp
    jz .bmp_pred
    mov edx, 2
    mov r9d, 2
.bmp_pred:
    lea eax, [r13d*2 + ebp]
    push rax                    ; [rsp+16] = idx
    push rsi                    ; [rsp+8]  = bx
    push rdx                    ; [rsp+0]  = by
    mov rdi, rbx
    mov ecx, r14d
    mov r8d, [rsp + 16 + 24 + rax*4] ; ref
    call h264_predict_mv
    mov r9d, eax
    mov rdx, [rsp + 0]
    mov rsi, [rsp + 8]
    mov rdi, rbx
    mov ecx, r14d
    mov r8d, r15d
    call h264_read_mvd_part
    pop rdx
    pop rsi
    pop r10                     ; idx
    mov [rsp + 32 + r10*4], eax
    mov r9d, eax
    mov eax, [rsp + 16 + r10*4] ; ref
    push rax
    mov rdi, rbx
    mov ecx, r14d
    mov r8d, r15d
    call h264_store_part_mv
    add rsp, 8
.b_mv_pn:
    inc ebp
    cmp ebp, 2
    jb .b_mv_part
.b_mv_ln:
    inc r13d
    jmp .b_mv_list

.run_b_mc:
    mov dword [rbx + H_CUR_MV_LIST], 0
    xor ebp, ebp                ; part = 0..1
.b_mc_part:
    test ebp, ebp
    jz .bmc_go
    cmp dword [rsp + 4], 1
    je .b_res
.bmc_go:
    xor esi, esi
    xor edx, edx
    test ebp, ebp
    jz .bmc_call
    cmp dword [rsp + 4], 2
    je .bmc_168
    mov esi, 2
    jmp .bmc_call
.bmc_168:
    mov edx, 2
.bmc_call:
    mov eax, [rsp + 24 + rbp*4] ; ref1
    shl eax, 16
    mov r10d, [rsp + 16 + rbp*4] ; ref0
    and r10d, 0xFFFF
    or eax, r10d
    mov ecx, [rsp + 40 + rbp*4] ; mv1
    push rcx
    mov ecx, [rsp + 32 + 8 + rbp*4] ; mv0
    push rcx
    push rax
    mov rdi, rbx
    mov ecx, r14d
    mov r8d, r15d
    mov r9d, [rsp + 8 + 24 + rbp*4] ; dir
    call h264_mc_b_partition
    add rsp, 24
    inc ebp
    cmp ebp, 2
    jb .b_mc_part
    jmp .b_res

    ; --- B_Direct_16x16 (type 0) ---
.b_dir16:
    mov byte [r12 + MBI_IS_DIRECT], 1
    mov rdi, rbx
    xor esi, esi
    xor edx, edx
    mov ecx, 4
    mov r8d, 4
    call h264_decode_b_direct
    jmp .b_res

    ; --- B_8x8 (type 22) ---
.b_8x8:
    ; 1. Read 4 B sub_mb_types
    xor r13d, r13d
.b8_st:
    cmp r13d, 4
    jae .b8_r0_init
    mov rdi, rbx
    cmp dword [rbx + H_ENTROPY_MODE], 0
    jne .b8_st_cab
    call bs_read_ue
    jmp .b8_st_ok
.b8_st_cab:
    call cabac_dec_b_sub_mb_type
.b8_st_ok:
    cmp eax, 12
    ja .fail
    mov [rbx + H_SUB_TYPES + r13*4], eax
    test eax, eax
    jnz .b8_stn
    bts dword [r12 + MBI_DIRECT_8X8], r13d
.b8_stn:
    inc r13d
    jmp .b8_st

.b8_r0_init:
    ; 2. Unified L0 & L1 ref_idx loop for B_8x8
    xor r14d, r14d              ; list = 0..1
.b8_rl:
    cmp r14d, 2
    jae .b8_mv0_init
    mov [rbx + H_CUR_MV_LIST], r14d
    xor r13d, r13d
.b8_rs:
    cmp r13d, 4
    jae .b8_rln
    lea r9, [rbx + H_SUB_REFS]
    test r14d, r14d
    jz .b8_rp
    lea r9, [rbx + H_SUB_REFS1]
.b8_rp:
    mov dword [r9 + r13*4], 0
    mov eax, [rbx + H_SUB_TYPES + r13*4]
    lea r8, [rel h264_b_sub_desc]
    movzx eax, byte [r8 + rax]
    mov ecx, r14d
    inc ecx
    test eax, ecx
    jz .b8_rsn
    xor eax, eax
    cmp dword [rsp + 48 + r14*4], 0
    jle .b8_rf
    mov esi, r13d
    and esi, 1
    shl esi, 1
    mov edx, r13d
    and edx, 2
    mov rdi, rbx
    mov ecx, [rsp + 48 + r14*4]
    push r9
    call h264_read_ref_idx
    pop r9
.b8_rf:
    mov [r9 + r13*4], eax
    mov esi, r13d
    and esi, 1
    shl esi, 1
    mov edx, r13d
    and edx, 2
    mov rdi, rbx
    mov ecx, 2
    mov r8d, 2
    mov r9d, eax
    call h264_fill_part_ref
.b8_rsn:
    inc r13d
    jmp .b8_rs
.b8_rln:
    inc r14d
    jmp .b8_rl

.b8_mv0_init:
    ; 3b. Derive & store MVs/refs + MC for all B_Direct_8x8 sub-MBs FIRST
    ; so subsequent L0/L1 sub-MBs can predict MVs from them!
    mov dword [rbx + H_CUR_MV_LIST], 0
    xor r13d, r13d
.b8_dir_pre:
    cmp r13d, 4
    jae .b8_mv_go
    cmp dword [rbx + H_SUB_TYPES + r13*4], 0
    jne .b8_dp_n
    mov esi, r13d
    and esi, 1
    shl esi, 1
    mov edx, r13d
    and edx, 2
    mov rdi, rbx
    mov ecx, 2
    mov r8d, 2
    call h264_decode_b_direct
.b8_dp_n:
    inc r13d
    jmp .b8_dir_pre

.b8_mv_go:
    ; 4. Read ALL L0 MVDs (list=0) then ALL L1 MVDs (list=1) across sub-MBs 0..3!
    xor r14d, r14d              ; list = 0 then 1
.b8_list:
    cmp r14d, 2
    jae .b8_mc_init
    mov [rbx + H_CUR_MV_LIST], r14d
    xor r13d, r13d              ; sub = 0..3
.b8_sub_mv:
    cmp r13d, 4
    jae .b8_list_n
    mov eax, [rbx + H_SUB_TYPES + r13*4]
    lea r8, [rel h264_b_sub_desc]
    movzx eax, byte [r8 + rax]
    mov ecx, r14d
    inc ecx                     ; mask = 1 (L0) or 2 (L1)
    test eax, ecx
    jz .b8_sub_mvn
    shr eax, 2                  ; shape: 1=8x8(1), 2=8x4(2), 3=4x8(2), 4=4x4(4)
    mov [rsp + 4], eax
    mov r15d, 1
    cmp eax, 1
    je .b8_p_init
    mov r15d, 2
    cmp eax, 4
    jb .b8_p_init
    mov r15d, 4
.b8_p_init:
    xor ebp, ebp                ; p = 0..r15d-1
.b8_p:
    cmp ebp, r15d
    jae .b8_sub_mvn
    mov esi, r13d
    and esi, 1
    shl esi, 1                  ; px
    mov edx, r13d
    and edx, 2                  ; py
    mov ecx, 2                  ; bw
    mov r8d, 2                  ; bh
    mov eax, [rsp + 4]
    cmp eax, 1
    je .b8_pgo
    cmp eax, 2
    je .b8_84
    cmp eax, 3
    je .b8_48
    mov ecx, 1
    mov r8d, 1
    mov eax, ebp
    and eax, 1
    add esi, eax
    mov eax, ebp
    shr eax, 1
    add edx, eax
    jmp .b8_pgo
.b8_84:
    mov r8d, 1
    add edx, ebp
    jmp .b8_pgo
.b8_48:
    mov ecx, 1
    add esi, ebp
.b8_pgo:
    push rsi
    push rdx
    push rcx
    push r8
    mov r8d, [rbx + H_SUB_REFS + r13*4]
    test r14d, r14d
    jz .b8_pr
    mov r8d, [rbx + H_SUB_REFS1 + r13*4]
.b8_pr:
    xor r9d, r9d
    mov rdi, rbx
    call h264_predict_mv
    mov r9d, eax
    mov r8,  [rsp + 0]
    mov rcx, [rsp + 8]
    mov rdx, [rsp + 16]
    mov rsi, [rsp + 24]
    mov rdi, rbx
    call h264_read_mvd_part
    mov r9d, eax
    pop r8
    pop rcx
    pop rdx
    pop rsi
    mov eax, [rbx + H_SUB_REFS + r13*4]
    test r14d, r14d
    jz .b8_sr
    mov eax, [rbx + H_SUB_REFS1 + r13*4]
.b8_sr:
    push rax
    mov rdi, rbx
    call h264_store_part_mv
    add rsp, 8
    inc ebp
    jmp .b8_p
.b8_sub_mvn:
    inc r13d
    jmp .b8_sub_mv
.b8_list_n:
    inc r14d
    jmp .b8_list

.b8_mc_init:
    ; 5. Run MC for all 4 8x8 sub-MBs (Direct8x8 or per-4x4 from stored MBI_MV/MV1!)
    mov dword [rbx + H_CUR_MV_LIST], 0
    xor r13d, r13d
.b8_mc:
    cmp r13d, 4
    jae .b_res
    mov esi, r13d
    and esi, 1
    shl esi, 1                  ; sbx
    mov edx, r13d
    and edx, 2                  ; sby
    mov eax, [rbx + H_SUB_TYPES + r13*4]
    test eax, eax
    jz .b8_mc_n                 ; B_Direct_8x8 already MC'd in .b8_dir_pre
.b8_mc_sub:
    ; Execute MC on each 4x4 block of this 8x8 sub-MB using stored MBI_MV/MV1/REF/REF1
    lea r8, [rel h264_b_sub_desc]
    movzx r14d, byte [r8 + rax]
    and r14d, 3                 ; pred_flags (1, 2, or 3)
    xor r15d, r15d              ; k = 0..3
.b8_m4:
    cmp r15d, 4
    jae .b8_mc_n
    mov esi, r13d
    and esi, 1
    shl esi, 1
    mov eax, r15d
    and eax, 1
    add esi, eax                ; bx
    mov edx, r13d
    and edx, 2
    mov eax, r15d
    shr eax, 1
    add edx, eax                ; by
    mov ecx, edx
    shl ecx, 2
    add ecx, esi                ; ras
    movsx eax, byte [r12 + MBI_REF1 + rcx]
    shl eax, 16
    movsx r8d, byte [r12 + MBI_REF + rcx]
    and r8d, 0xFFFF
    or eax, r8d                 ; refs
    mov r8d, [r12 + MBI_MV1 + rcx*4]
    push r8                     ; mv1
    mov r8d, [r12 + MBI_MV + rcx*4]
    push r8                     ; mv0
    push rax                    ; refs
    mov rdi, rbx
    mov ecx, 1
    mov r8d, 1
    mov r9d, r14d
    call h264_mc_b_partition
    add rsp, 24
    inc r15d
    jmp .b8_m4
.b8_mc_n:
    inc r13d
    jmp .b8_mc

    ; --- B-MB Inter Residual (CBP + optional mb_qp_delta + Luma + Chroma) ---
.b_res:
    mov rdi, rbx
    xor esi, esi
    call h264_read_cbp
    test eax, eax
    js .fail
    mov ecx, eax
    and ecx, 15
    mov [rsp + 56], ecx
    shr eax, 4
    mov [rsp + 60], eax
    mov [r12 + MBI_CBP_L], cl
    mov [r12 + MBI_CBP_C], al

    or ecx, eax
    jz .br_qp0
    mov rdi, rbx
    call h264_update_qp
    jmp .br_qpd
.br_qp0:
    mov dword [rbx + H_LAST_QP_DELTA], 0
.br_qpd:
    mov eax, [rbx + H_CUR_QP]
    mov [r12 + MBI_QP], al

    mov rdi, rbx
    mov esi, [rsp + 56]
    call h264_decode_inter_luma_residual

    mov rdi, rbx
    mov esi, [rsp + 60]
    call h264_decode_chroma_residual

    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    add rsp, 64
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
