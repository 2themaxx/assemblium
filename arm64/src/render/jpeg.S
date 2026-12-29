// Translated from src/render/jpeg.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/jpeg.asm - Pure x86-64 Assembly Baseline JPEG (SOF0) Decoder
// Supports: JFIF/EXIF/SOF0, 8-bit & 16-bit DQT, canonical DC/AC DHT,
//           4:4:4 (1x1), 4:2:2 (2x1), 4:4:0 (1x2), 4:2:0 (2x2), and grayscale,
//           DRI restart markers (RST0..RST7), 0xFF00 byte unstuffing,
//           exact integer 2D 8x8 LLM IDCT, and YCbCr -> 32-bit BGRA output.
// Zero C, zero libc, zero external libraries.

// ============================================================================
// JpegState Layout (allocated as 8192-byte zeroed page via mem_alloc_pages)
// ============================================================================

// Component array: 4 entries x 16 bytes = 64 bytes (608..671)

// Scan component order: 4 dwords (672..687)

// 8x8 DCT block (64 x int32 = 256 bytes: 688..943)

// 1D IDCT intermediate buffer (64 x int32 = 256 bytes: 944..1199)

// Per-MCU decoded component planes: 3 x 256 bytes = 768 bytes (1200..1967)

// 8 Huffman tables x 512 bytes = 4096 bytes (2048..6143)
// Indices 0..3 = DC tables, indices 4..7 = AC tables

.section .rodata, "a", %progbits
.balign 16
.balign 16
// Standard JPEG zigzag-to-natural index mapping (64 bytes)
jpeg_zigzag:
    .byte 0, 1, 8, 16, 9, 2, 3, 10
    .byte 17, 24, 32, 25, 18, 11, 4, 5
    .byte 12, 19, 26, 33, 40, 48, 41, 34
    .byte 27, 20, 13, 6, 7, 14, 21, 28
    .byte 35, 42, 49, 56, 57, 50, 43, 36
    .byte 29, 22, 15, 23, 30, 37, 44, 51
    .byte 58, 59, 52, 45, 38, 31, 39, 46
    .byte 53, 60, 61, 54, 47, 55, 62, 63

.section .text, "ax", %progbits
.balign 16

.global jpeg_decode

// ============================================================================
// _jpeg_refill_bits(rbx=state)
// Refills MSB-aligned bit_buf up to 64 bits (while bit_cnt <= 56) with JPEG
// 0xFF 0x00 byte unstuffing. Stops cleanly before any real marker (0xFF xx).
// Preserves rbx, rdi, r12..r15, rbp. Clobbers rax, rcx, rdx, rsi, r8..r11.
// ============================================================================
_jpeg_refill_bits:
    // cmp dword [rbx + JS_HIT_MARKER], 0
    ldr w14, [x19, #556]
    cbnz w14, _jpeg_refill_bits.done
    ldr x4, [x19, #520]    // mov r8, [rbx + JS_SRC_PTR]
    ldr x5, [x19, #528]    // mov r9, [rbx + JS_SRC_LEN]
    ldr x9, [x19, #536]    // mov r10, [rbx + JS_SRC_POS]
    ldr x10, [x19, #544]    // mov r11, [rbx + JS_BIT_BUF]
    ldr w3, [x19, #552]    // mov ecx, [rbx + JS_BIT_CNT]
_jpeg_refill_bits.loop:
    cmp w3, #56
    b.gt _jpeg_refill_bits.save
    cmp x9, x5
    b.hs _jpeg_refill_bits.eof
    ldrb w8, [x4, x9]
    add x9, x9, #1
    cmp w8, #255
    b.ne _jpeg_refill_bits.push_byte
_jpeg_refill_bits.skip_ff:
    cmp x9, x5
    b.hs _jpeg_refill_bits.eof
    ldrb w2, [x4, x9]
    add x9, x9, #1
    cmp w2, #255
    b.eq _jpeg_refill_bits.skip_ff
    cbz w2, _jpeg_refill_bits.push_byte    // 0xFF 0x00 -> literal 0xFF (eax == 0xFF)
// Real marker encountered: back up 2 bytes to the 0xFF before marker
    sub x9, x9, #2
    mov w14, #1    // mov dword [rbx + JS_HIT_MARKER], 1
    str w14, [x19, #556]
    b _jpeg_refill_bits.save
_jpeg_refill_bits.push_byte:
    mov w1, w3    // save bit_cnt
    mov w3, #56
    sub w3, w3, w1
    lsl x8, x8, x3
    orr x10, x10, x8
    add w3, w1, #8
    b _jpeg_refill_bits.loop
_jpeg_refill_bits.eof:
    mov w14, #1    // mov dword [rbx + JS_HIT_MARKER], 1
    str w14, [x19, #556]
_jpeg_refill_bits.save:
    str x9, [x19, #536]    // mov [rbx + JS_SRC_POS], r10
    str x10, [x19, #544]    // mov [rbx + JS_BIT_BUF], r11
    str w3, [x19, #552]    // mov [rbx + JS_BIT_CNT], ecx
_jpeg_refill_bits.done:
    return

// ============================================================================
// _jpeg_huff_decode(rbx=state, rdi=huff_tbl_ptr) -> eax (0..255, or -1 err)
// Preserves rbx, rdi, r12..r15, rbp.
// ============================================================================
_jpeg_huff_decode:
    ldr w14, [x19, #552]    // cmp dword [rbx + JS_BIT_CNT], 16
    cmp w14, #16
    b.hs _jpeg_huff_decode.have_bits
    // cmp dword [rbx + JS_HIT_MARKER], 0
    ldr w14, [x19, #556]
    cbnz w14, _jpeg_huff_decode.have_bits
    call _jpeg_refill_bits
_jpeg_huff_decode.have_bits:
    ldr x4, [x19, #544]    // mov r8, [rbx + JS_BIT_BUF]
    ldr w5, [x19, #552]    // mov r9d, [rbx + JS_BIT_CNT]
    mov w8, #0    // code = 0
    mov w3, #1    // len = 1..16
_jpeg_huff_decode.loop:
    cmp w5, #0
    b.le _jpeg_huff_decode.pad_zero
    ubfx x15, x4, #63, #1
    lsl x4, x4, #1
    cmp w15, #1
    adc w8, w8, w8
    sub w5, w5, #1
    b _jpeg_huff_decode.check
_jpeg_huff_decode.pad_zero:
    lsl w8, w8, #1
_jpeg_huff_decode.check:
    add x16, x0, x3, lsl #2    // cmp eax, [rdi + HT_MAXCODE + rcx * 4]
    ldr w15, [x16, #68]
    cmp w8, w15
    b.le _jpeg_huff_decode.found
    add w3, w3, #1
    cmp w3, #16
    b.le _jpeg_huff_decode.loop
    str x4, [x19, #544]    // mov [rbx + JS_BIT_BUF], r8
    str w5, [x19, #552]    // mov [rbx + JS_BIT_CNT], r9d
    mov w8, #-1
    return
_jpeg_huff_decode.found:
    str x4, [x19, #544]    // mov [rbx + JS_BIT_BUF], r8
    str w5, [x19, #552]    // mov [rbx + JS_BIT_CNT], r9d
    ldr w15, [x0, x3, lsl #2]    // sub eax, [rdi + HT_MINCODE + rcx * 4]
    sub w8, w8, w15
    add x16, x0, x3, lsl #2    // add eax, [rdi + HT_VALPTR + rcx * 4]
    ldr w15, [x16, #136]
    add w8, w8, w15
    cmp w8, #255
    b.hi _jpeg_huff_decode.bad
    add x16, x0, x8    // movzx eax, byte [rdi + HT_HUFFVAL + rax]
    ldrb w8, [x16, #208]
    return
_jpeg_huff_decode.bad:
    mov w8, #-1
    return

// ============================================================================
// _jpeg_get_bits_extend(rbx=state, edi=nbits 1..15) -> eax (signed EXTEND val)
// Reads edi bits from bitstream and applies JPEG EXTEND sign extension.
// Preserves rbx, r12..r15, rbp.
// ============================================================================
_jpeg_get_bits_extend:
    cbz w0, _jpeg_get_bits_extend.zero
    ldr w14, [x19, #552]    // cmp [rbx + JS_BIT_CNT], edi
    cmp w14, w0
    b.hs _jpeg_get_bits_extend.have
    // cmp dword [rbx + JS_HIT_MARKER], 0
    ldr w14, [x19, #556]
    cbnz w14, _jpeg_get_bits_extend.have
    call _jpeg_refill_bits    // preserves rdi
_jpeg_get_bits_extend.have:
    ldr x4, [x19, #544]    // mov r8, [rbx + JS_BIT_BUF]
    ldr w5, [x19, #552]    // mov r9d, [rbx + JS_BIT_CNT]
    mov w3, #64
    sub w3, w3, w0
    mov x8, x4
    lsr x8, x8, x3    // eax = unsigned n-bit value
    mov w3, w0
    lsl x4, x4, x3
    subs w5, w5, w0
    b.pl _jpeg_get_bits_extend.cnt_ok
    mov w5, #0
_jpeg_get_bits_extend.cnt_ok:
    str x4, [x19, #544]    // mov [rbx + JS_BIT_BUF], r8
    str w5, [x19, #552]    // mov [rbx + JS_BIT_CNT], r9d

// EXTEND(eax, edi): if val < (1 << (t-1)), val -= (1 << t) - 1
    mov w2, #1
    sub w3, w0, #1
    lsl w2, w2, w3    // 1 << (t - 1)
    cmp w8, w2
    b.ge _jpeg_get_bits_extend.done
    lsl w2, w2, #1    // 1 << t
    sub w8, w8, w2
    add w8, w8, #1
_jpeg_get_bits_extend.done:
    return
_jpeg_get_bits_extend.zero:
    mov w8, #0
    return

// ============================================================================
// _jpeg_idct_1d(rdi=in8_i32_ptr, rsi=out8_i32_ptr, edx=bias, ecx=shift)
// Exact 12-bit scaled Loeffler/IJG 1D 8-point IDCT.
// Preserves rbx, r12..r15, rbp.
// ============================================================================
_jpeg_idct_1d:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40
// Stack locals:
//   [rsp+0]  = x0
//   [rsp+4]  = x1
//   [rsp+8]  = x2
//   [rsp+12] = x3
//   [rsp+16] = shift
//   [rsp+20] = o0
//   [rsp+24] = o1
//   [rsp+28] = o2
//   [rsp+32] = o3
    str w3, [x28, #16]    // save shift

// --- Even part: s0, s2, s4, s6 ---
    ldr w4, [x0, #8]    // p2 = s2
    ldr w5, [x0, #24]    // p3 = s6
    add w8, w4, w5
    mov w13, #2217    // p1 = (p2 + p3) * 2217
    mul w8, w8, w13
    mov w13, #-7567
    mul w9, w5, w13
    add w9, w9, w8    // t2 = p1 + p3 * -7567
    mov w13, #3135
    mul w10, w4, w13
    add w10, w10, w8    // t3 = p1 + p2 * 3135

    ldr w4, [x0]    // s0
    ldr w5, [x0, #16]    // s4
    add w21, w4, w5
    lsl w21, w21, #12    // t0 = (s0 + s4) << 12
    mov w22, w4
    sub w22, w22, w5
    lsl w22, w22, #12    // t1 = (s0 - s4) << 12

    add w8, w21, w10
    add w8, w8, w2
    str w8, [x28]    // x0 = t0 + t3 + bias
    mov w8, w21
    sub w8, w8, w10
    add w8, w8, w2
    str w8, [x28, #12]    // x3 = t0 - t3 + bias
    add w8, w22, w9
    add w8, w8, w2
    str w8, [x28, #4]    // x1 = t1 + t2 + bias
    mov w8, w22
    sub w8, w8, w9
    add w8, w8, w2
    str w8, [x28, #8]    // x2 = t1 - t2 + bias

// --- Odd part: o0=s7, o1=s5, o2=s3, o3=s1 ---
    ldr w4, [x0, #28]    // o0 = s7
    ldr w5, [x0, #20]    // o1 = s5
    ldr w9, [x0, #12]    // o2 = s3
    ldr w10, [x0, #4]    // o3 = s1

    add w21, w4, w9    // p3 = o0 + o2
    add w22, w5, w10    // p4 = o1 + o3
    add w23, w4, w10    // p1 = o0 + o3
    add w24, w5, w9    // p2 = o1 + o2

    add w8, w21, w22
    mov w13, #4816    // p5 = (p3 + p4) * 4816
    mul w8, w8, w13

    mov w13, #1223    // o0 *= 1223
    mul w4, w4, w13
    mov w13, #8410    // o1 *= 8410
    mul w5, w5, w13
    mov w13, #12586    // o2 *= 12586
    mul w9, w9, w13
    mov w13, #6149    // o3 *= 6149
    mul w10, w10, w13

    mov w13, #-3685
    mul w23, w23, w13
    add w23, w23, w8    // p1 = p5 + p1 * -3685
    mov w13, #-10497
    mul w24, w24, w13
    add w24, w24, w8    // p2 = p5 + p2 * -10497
    mov w13, #-8034    // p3 *= -8034
    mul w21, w21, w13
    mov w13, #-1598    // p4 *= -1598
    mul w22, w22, w13

    add w10, w10, w23
    add w10, w10, w22    // o3 += p1 + p4
    add w9, w9, w24
    add w9, w9, w21    // o2 += p2 + p3
    add w5, w5, w24
    add w5, w5, w22    // o1 += p2 + p4
    add w4, w4, w23
    add w4, w4, w21    // o0 += p1 + p3

// --- Combine & arithmetic right shift ---
    ldr w3, [x28, #16]    // shift

    ldr w8, [x28]    // x0
    add w2, w8, w10
    asr w2, w2, w3
    str w2, [x1]    // out[0] = (x0 + o3) >> shift
    sub w8, w8, w10
    asr w8, w8, w3
    str w8, [x1, #28]    // out[7] = (x0 - o3) >> shift

    ldr w8, [x28, #4]    // x1
    add w2, w8, w9
    asr w2, w2, w3
    str w2, [x1, #4]    // out[1] = (x1 + o2) >> shift
    sub w8, w8, w9
    asr w8, w8, w3
    str w8, [x1, #24]    // out[6] = (x1 - o2) >> shift

    ldr w8, [x28, #8]    // x2
    add w2, w8, w5
    asr w2, w2, w3
    str w2, [x1, #8]    // out[2] = (x2 + o1) >> shift
    sub w8, w8, w5
    asr w8, w8, w3
    str w8, [x1, #20]    // out[5] = (x2 - o1) >> shift

    ldr w8, [x28, #12]    // x3
    add w2, w8, w4
    asr w2, w2, w3
    str w2, [x1, #12]    // out[3] = (x3 + o0) >> shift
    sub w8, w8, w4
    asr w8, w8, w3
    str w8, [x1, #16]    // out[4] = (x3 - o0) >> shift

    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// _jpeg_idct_8x8(rbx=state, rdi=out_plane_ptr, esi=out_stride)
// Separable 2D 8x8 integer IDCT: rows from JS_BLOCK -> JS_IDCT_TMP,
// columns from JS_IDCT_TMP -> clamped uint8 [0..255] in out_plane_ptr.
// ============================================================================
_jpeg_idct_8x8:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #72    // [rsp+0..31]=in8, [rsp+32..63]=out8 (16-aligned)

    mov x21, x0    // out_plane_ptr
    sxtw x22, w1    // out_stride

// --- Pass 1: 8 rows (JS_BLOCK is already int32[8][8]) ---
    mov w23, #0    // r = 0..7
_jpeg_idct_8x8.row_loop:
    mov w8, w23
    lsl w8, w8, #5    // r * 32 bytes (8 int32s)
    add x0, x19, x8    // lea rdi, [rbx + JS_BLOCK + rax]
    add x0, x0, #688
    add x1, x19, x8    // lea rsi, [rbx + JS_IDCT_TMP + rax]
    add x1, x1, #944
    mov w2, #512    // rounding bias for >> 10
    mov w3, #10
    call _jpeg_idct_1d

    add w23, w23, #1
    cmp w23, #8
    b.lo _jpeg_idct_8x8.row_loop

// --- Pass 2: 8 columns ---
    mov w23, #0    // c = 0..7
_jpeg_idct_8x8.col_loop:
    add x4, x19, x23, lsl #2    // lea r8, [rbx + JS_IDCT_TMP + r14 * 4]
    add x4, x4, #944
    mov w3, #0
_jpeg_idct_8x8.col_load:
    ldr w2, [x4]
    str w2, [x28, x3, lsl #2]
    add x4, x4, #32
    add w3, w3, #1
    cmp w3, #8
    b.lo _jpeg_idct_8x8.col_load

    mov x0, x28    // in8
    add x1, x28, #32    // out8
    movz w2, #0x101, lsl #16    // 65536 + (128 << 17)
    mov w3, #17
    call _jpeg_idct_1d

// Store clamped bytes down column c
    add x4, x21, x23    // out_plane_ptr + c
    mov w3, #0
_jpeg_idct_8x8.col_store:
    add x16, x28, x3, lsl #2
    ldr w8, [x16, #32]
    cmp w8, #0
    b.pl _jpeg_idct_8x8.chk_max
    mov w8, #0
    b _jpeg_idct_8x8.put_b
_jpeg_idct_8x8.chk_max:
    cmp w8, #255
    b.le _jpeg_idct_8x8.put_b
    mov w8, #255
_jpeg_idct_8x8.put_b:
    strb w8, [x4]
    add x4, x4, x22    // + out_stride
    add w3, w3, #1
    cmp w3, #8
    b.lo _jpeg_idct_8x8.col_store

    add w23, w23, #1
    cmp w23, #8
    b.lo _jpeg_idct_8x8.col_loop

    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// _jpeg_decode_blk(rbx=state, edi=comp_idx) -> eax (0 ok, -1 err)
// Decodes one 8x8 DCT block into JS_BLOCK (dequantized, natural order).
// ============================================================================
_jpeg_decode_blk:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #8    // 16-byte aligned

// r12 = &comp[comp_idx]
    mov w8, w0
    lsl w8, w8, #4
    add x21, x19, x8    // lea r12, [rbx + JS_COMP + rax]
    add x21, x21, #608

// Zero JS_BLOCK (256 bytes = 64 int32s)
    movi v0.2d, #0
    add x8, x19, #688    // lea rax, [rbx + JS_BLOCK]
    mov w3, #0
_jpeg_decode_blk.zero_blk:
    str q0, [x8, x3]
    add w3, w3, #16
    cmp w3, #256
    b.lo _jpeg_decode_blk.zero_blk

// r13 = dqt table ptr (&dqt[qt_id][0])
    ldrb w8, [x21, #3]    // movzx eax, byte [r12 + COMP_QT_ID]
    lsl w8, w8, #7    // * 128 bytes (64 words)
    add x22, x19, x8    // lea r13, [rbx + JS_DQT + rax]

// --- Decode DC coefficient ---
    ldrb w8, [x21, #4]    // movzx eax, byte [r12 + COMP_DC_TBL]
    lsl w8, w8, #9    // * 512 bytes
    add x0, x19, x8    // lea rdi, [rbx + JS_HUFF + rax]
    add x0, x0, #2048
    call _jpeg_huff_decode
    cmp w8, #0
    b.mi _jpeg_decode_blk.fail
    cmp w8, #15
    b.hi _jpeg_decode_blk.fail
    mov w2, #0    // diff = 0
    cbz w8, _jpeg_decode_blk.dc_apply
    mov w0, w8
    call _jpeg_get_bits_extend
    mov w2, w8
_jpeg_decode_blk.dc_apply:
    ldr w15, [x21, #8]    // add edx, [r12 + COMP_DC_PRED]
    add w2, w2, w15
    str w2, [x21, #8]    // mov [r12 + COMP_DC_PRED], edx
    ldrh w8, [x22]    // dqt[0]
    mul w2, w8, w2
    str w2, [x19, #688]    // mov [rbx + JS_BLOCK], edx

// --- Decode AC coefficients (k = 1..63) ---
    ldrb w8, [x21, #5]    // movzx eax, byte [r12 + COMP_AC_TBL]
    add w8, w8, #4    // AC tables are indices 4..7
    lsl w8, w8, #9
    add x23, x19, x8    // lea r14, [rbx + JS_HUFF + rax]  ; r14 = AC huff table ptr
    add x23, x23, #2048
    mov w24, #1    // k = 1

_jpeg_decode_blk.ac_loop:
    cmp w24, #64
    b.hs _jpeg_decode_blk.ok
    mov x0, x23
    call _jpeg_huff_decode
    cmp w8, #0
    b.mi _jpeg_decode_blk.fail
    mov w3, w8
    and w3, w3, #0xf    // s = rs & 0x0F
    lsr w8, w8, #4    // r = rs >> 4
    cbnz w3, _jpeg_decode_blk.ac_val
// s == 0: EOB (r==0) or ZRL (r==15)
    cmp w8, #15
    b.ne _jpeg_decode_blk.ok    // EOB -> done with block
    add w24, w24, #16    // ZRL -> skip 16 zeros
    b _jpeg_decode_blk.ac_loop

_jpeg_decode_blk.ac_val:
    add w24, w24, w8    // k += r
    cmp w24, #64
    b.hs _jpeg_decode_blk.ok    // defensive guard
    mov w0, w3    // s bits
    call _jpeg_get_bits_extend
    ldrh w2, [x22, x24, lsl #1]    // dqt[k]
    mul w8, w2, w8
    adrp x2, jpeg_zigzag
    add x2, x2, :lo12:jpeg_zigzag
    ldrb w3, [x2, x24]    // natural index
    add x16, x19, x3, lsl #2    // mov [rbx + JS_BLOCK + rcx * 4], eax
    str w8, [x16, #688]
    add w24, w24, #1
    b _jpeg_decode_blk.ac_loop

_jpeg_decode_blk.ok:
    mov w8, #0
    add x28, x28, #8
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return
_jpeg_decode_blk.fail:
    mov w8, #-1
    add x28, x28, #8
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// jpeg_decode(rdi=jpeg_data, rsi=jpeg_len, rdx=out_pixels_ptr_ptr,
//             rcx=out_w_ptr, r8=out_h_ptr, r9=out_alloc_size_ptr) -> rax (0 ok, -1 err)
// ============================================================================
jpeg_decode:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104    // rbp - 144 (16-byte aligned)

// Stack frame:
//   [rbp - 48]  = jpeg_data
//   [rbp - 56]  = jpeg_len
//   [rbp - 64]  = out_pixels_ptr_ptr
//   [rbp - 72]  = out_w_ptr
//   [rbp - 80]  = out_h_ptr
//   [rbp - 88]  = out_alloc_size_ptr
//   [rbp - 96]  = out_buf
//   [rbp - 104] = out_alloc_size
//   [rbp - 108] = mcu_y
//   [rbp - 112] = mcu_x
//   [rbp - 116] = mcu_in_rst
//   [rbp - 120] = total_mcus
//   [rbp - 124] = mcu_done_cnt
//   [rbp - 128] = cur_bv
//   [rbp - 132] = cur_bh
//   [rbp - 136] = cur_scan_idx
//   [rbp - 140] = cur_dy
    str x0, [x20, #-48]
    str x1, [x20, #-56]
    str x2, [x20, #-64]
    str x3, [x20, #-72]
    str x4, [x20, #-80]
    str x5, [x20, #-88]
    mov w8, #0
    str x8, [x20, #-96]
    str x8, [x20, #-104]
    mov w19, #0    // state = NULL

// Validate input & SOI marker (0xFF 0xD8)
    cbz x0, jpeg_decode.fail
    cmp x1, #4
    b.lo jpeg_decode.fail
    ldrb w14, [x0]
    cmp w14, #255
    b.ne jpeg_decode.fail
    ldrb w14, [x0, #1]
    cmp w14, #216
    b.ne jpeg_decode.fail

// Allocate 8 KB zeroed JpegState
    mov w0, #8192    // mov edi, JS_SIZE
    call mem_alloc_pages
    cbz x8, jpeg_decode.fail
    mov x19, x8    // rbx = JpegState*

    ldr x8, [x20, #-48]
    str x8, [x19, #520]    // mov [rbx + JS_SRC_PTR], rax
    ldr x8, [x20, #-56]
    str x8, [x19, #528]    // mov [rbx + JS_SRC_LEN], rax
    mov x14, #2    // mov qword [rbx + JS_SRC_POS], 2
    str x14, [x19, #536]

// ========================================================================
// Marker Parsing Loop
// ========================================================================
    ldr x21, [x19, #520]    // mov r12, [rbx + JS_SRC_PTR]
    ldr x22, [x19, #528]    // mov r13, [rbx + JS_SRC_LEN]
    mov w23, #2    // pos = 2

jpeg_decode.marker_loop:
    cmp x23, x22
    b.hs jpeg_decode.fail
    ldrb w8, [x21, x23]
    add x23, x23, #1
    cmp w8, #255
    b.ne jpeg_decode.marker_loop    // skip any stray non-FF bytes between markers
jpeg_decode.skip_ff_m:
    cmp x23, x22
    b.hs jpeg_decode.fail
    ldrb w8, [x21, x23]
    add x23, x23, #1
    cmp w8, #255
    b.eq jpeg_decode.skip_ff_m
    cbz w8, jpeg_decode.marker_loop    // 0xFF 0x00 ignore

// Standalone markers (no 2-byte length)
    cmp w8, #217    // EOI before SOS -> error
    b.eq jpeg_decode.fail
    cmp w8, #216    // SOI
    b.eq jpeg_decode.marker_loop
    cmp w8, #1    // TEM
    b.eq jpeg_decode.marker_loop
    cmp w8, #208
    b.lo jpeg_decode.has_len
    cmp w8, #215
    b.ls jpeg_decode.marker_loop    // RSTm

jpeg_decode.has_len:
// Reject non-baseline SOF markers cleanly (progressive 0xC2, etc.)
    cmp w8, #193
    b.eq jpeg_decode.fail
    cmp w8, #194
    b.eq jpeg_decode.fail
    cmp w8, #195
    b.eq jpeg_decode.fail
    cmp w8, #197
    b.lo jpeg_decode.read_len
    cmp w8, #207
    b.hi jpeg_decode.read_len
    cmp w8, #200
    b.eq jpeg_decode.read_len    // JPG reserved
    cmp w8, #204    // DAC (arithmetic coding unsupported)
    b.eq jpeg_decode.fail
    b jpeg_decode.fail    // other SOF5..SOF15

jpeg_decode.read_len:
    add x3, x23, #2
    cmp x3, x22
    b.hi jpeg_decode.fail
    ldrb w2, [x21, x23]
    lsl w2, w2, #8
    add x16, x21, x23    // seg_len (be16)
    ldrb w14, [x16, #1]
    bfi x2, x14, #0, #8
    cmp w2, #2
    b.lo jpeg_decode.fail
    add x3, x23, x2
    cmp x3, x22
    b.hi jpeg_decode.fail

    add x24, x21, x23    // seg_data
    add x24, x24, #2
    sub w2, w2, #2    // seg_payload_len (in rdx)
    mov x23, x3    // advance pos to next marker

    cmp w8, #219    // DQT
    b.eq jpeg_decode.parse_dqt
    cmp w8, #196    // DHT
    b.eq jpeg_decode.parse_dht
    cmp w8, #192    // SOF0 (Baseline DCT)
    b.eq jpeg_decode.parse_sof0
    cmp w8, #221    // DRI
    b.eq jpeg_decode.parse_dri
    cmp w8, #218    // SOS
    b.eq jpeg_decode.parse_sos
    b jpeg_decode.marker_loop    // skip APPn, COM, etc.

// --- DQT (0xDB): 1 or more quantization tables ---
jpeg_decode.parse_dqt:
    mov x4, x24    // p
    mov x5, x2    // rem
jpeg_decode.dqt_lp:
    cbz x5, jpeg_decode.marker_loop
    ldrb w8, [x4]
    add x4, x4, #1
    sub x5, x5, #1
    mov w3, w8
    lsr w3, w3, #4    // pq (0=8-bit, 1=16-bit)
    and w8, w8, #0xf    // tq (0..3)
    cmp w8, #3
    b.hi jpeg_decode.fail
    cmp w3, #1
    b.hi jpeg_decode.fail
    mov w14, #1    // mov byte [rbx + JS_DQT_VALID + rax], 1
    add x16, x19, x8
    strb w14, [x16, #512]
    lsl w8, w8, #7    // tq * 128 bytes
    add x9, x19, x8    // lea r10, [rbx + JS_DQT + rax]
    cbnz w3, jpeg_decode.dqt_16
    cmp x5, #64
    b.lo jpeg_decode.fail
    mov w3, #0
jpeg_decode.dqt_8_cp:
    ldrb w8, [x4, x3]
    strh w8, [x9, x3, lsl #1]
    add w3, w3, #1
    cmp w3, #64
    b.lo jpeg_decode.dqt_8_cp
    add x4, x4, #64
    sub x5, x5, #64
    b jpeg_decode.dqt_lp
jpeg_decode.dqt_16:
    cmp x5, #128
    b.lo jpeg_decode.fail
    mov w3, #0
jpeg_decode.dqt_16_cp:
    add x16, x4, x3, lsl #1
    ldrb w8, [x16]
    lsl w8, w8, #8
    add x16, x4, x3, lsl #1
    ldrb w14, [x16, #1]
    bfi x8, x14, #0, #8
    strh w8, [x9, x3, lsl #1]
    add w3, w3, #1
    cmp w3, #64
    b.lo jpeg_decode.dqt_16_cp
    add x4, x4, #128
    sub x5, x5, #128
    b jpeg_decode.dqt_lp

// --- DHT (0xC4): 1 or more canonical Huffman tables ---
jpeg_decode.parse_dht:
    mov x4, x24    // p
    mov x5, x2    // rem
jpeg_decode.dht_lp:
    cbz x5, jpeg_decode.marker_loop
    cmp x5, #17
    b.lo jpeg_decode.fail
    ldrb w8, [x4]
    add x4, x4, #1
    sub x5, x5, #1
    mov w3, w8
    lsr w3, w3, #4    // tc (0=DC, 1=AC)
    and w8, w8, #0xf    // th (0..3)
    cmp w3, #1
    b.hi jpeg_decode.fail
    cmp w8, #3
    b.hi jpeg_decode.fail
    lsl w3, w3, #2
    orr w8, w8, w3    // tbl_idx = 0..7
    lsl w8, w8, #9    // * 512 bytes
    add x9, x19, x8    // lea r10, [rbx + JS_HUFF + rax]
    add x9, x9, #2048

// Sum BITS[1..16]
    mov w8, #0    // total_syms
    mov w3, #0
jpeg_decode.dht_sum:
    ldrb w1, [x4, x3]
    add w8, w8, w1
    add w3, w3, #1
    cmp w3, #16
    b.lo jpeg_decode.dht_sum
    cmp w8, #256
    b.hi jpeg_decode.fail
    add x1, x8, #16
    cmp x5, x1
    b.lo jpeg_decode.fail

// Copy HUFFVAL[0..total_syms-1]
    mov w3, #0
jpeg_decode.dht_val_cp:
    cmp w3, w8
    b.hs jpeg_decode.dht_build
    add x16, x4, x3
    ldrb w14, [x16, #16]
    bfi x2, x14, #0, #8
    add x16, x9, x3    // mov [r10 + HT_HUFFVAL + rcx], dl
    strb w2, [x16, #208]
    add w3, w3, #1
    b jpeg_decode.dht_val_cp

jpeg_decode.dht_build:
// Build mincode[1..16], maxcode[1..16], valptr[1..16]
    mov w0, #0    // code = 0
    mov w1, #0    // k = 0
    mov w3, #1    // L = 1..16
jpeg_decode.dht_canon:
    add x16, x4, x3    // bits[L]
    ldrb w2, [x16, #-1]
    cbnz w2, jpeg_decode.dht_nonempty
    mov w14, #-1    // mov dword [r10 + HT_MAXCODE + rcx * 4], -1
    add x16, x9, x3, lsl #2
    str w14, [x16, #68]
    str wzr, [x9, x3, lsl #2]    // mov dword [r10 + HT_MINCODE + rcx * 4], 0
    add x16, x9, x3, lsl #2    // mov dword [r10 + HT_VALPTR + rcx * 4], 0
    str wzr, [x16, #136]
    b jpeg_decode.dht_next_l
jpeg_decode.dht_nonempty:
    add x16, x9, x3, lsl #2    // mov [r10 + HT_VALPTR + rcx * 4], esi
    str w1, [x16, #136]
    str w0, [x9, x3, lsl #2]    // mov [r10 + HT_MINCODE + rcx * 4], edi
    add w0, w0, w2
    sub w10, w0, #1
    add x16, x9, x3, lsl #2    // mov [r10 + HT_MAXCODE + rcx * 4], r11d
    str w10, [x16, #68]
    add w1, w1, w2
jpeg_decode.dht_next_l:
    lsl w0, w0, #1
    add w3, w3, #1
    cmp w3, #16
    b.le jpeg_decode.dht_canon

    mov w14, #1    // mov dword [r10 + HT_VALID], 1
    str w14, [x9, #204]
    add x1, x8, #16
    add x4, x4, x1
    sub x5, x5, x1
    b jpeg_decode.dht_lp

// --- SOF0 (0xC0): Baseline DCT Frame Header ---
jpeg_decode.parse_sof0:
    cmp x2, #6
    b.lo jpeg_decode.fail
    ldrb w14, [x24]    // precision must be 8
    cmp w14, #8
    b.ne jpeg_decode.fail
    ldrb w8, [x24, #1]
    lsl w8, w8, #8
    ldrb w14, [x24, #2]    // height
    bfi x8, x14, #0, #8
    cbz w8, jpeg_decode.fail
    cmp w8, #4096
    b.hi jpeg_decode.fail
    str w8, [x19, #564]    // mov [rbx + JS_HEIGHT], eax

    ldrb w8, [x24, #3]
    lsl w8, w8, #8
    ldrb w14, [x24, #4]    // width
    bfi x8, x14, #0, #8
    cbz w8, jpeg_decode.fail
    cmp w8, #4096
    b.hi jpeg_decode.fail
    str w8, [x19, #560]    // mov [rbx + JS_WIDTH], eax

    ldrb w8, [x24, #5]    // ncomp
    cmp w8, #1
    b.eq jpeg_decode.sof_nc_ok
    cmp w8, #3
    b.ne jpeg_decode.fail
jpeg_decode.sof_nc_ok:
    str w8, [x19, #568]    // mov [rbx + JS_NCOMP], eax
    add w3, w8, w8, lsl #1
    add w3, w3, #6
    cmp x2, x3
    b.lo jpeg_decode.fail

    mov w14, #1    // mov dword [rbx + JS_MAX_H], 1
    str w14, [x19, #572]
    mov w14, #1    // mov dword [rbx + JS_MAX_V], 1
    str w14, [x19, #576]
    mov w3, #0    // i = 0..ncomp-1
jpeg_decode.sof_comp_lp:
    ldr w15, [x19, #568]    // cmp ecx, [rbx + JS_NCOMP]
    cmp w3, w15
    b.hs jpeg_decode.sof_shifts
    add x4, x24, #6
    add w8, w3, w3, lsl #1
    add x4, x4, x8
    mov w8, w3
    lsl w8, w8, #4
    add x5, x19, x8    // lea r9, [rbx + JS_COMP + rax]
    add x5, x5, #608

    ldrb w14, [x4]    // id
    bfi x8, x14, #0, #8
    strb w8, [x5]    // mov [r9 + COMP_ID], al
    ldrb w8, [x4, #1]    // hv
    mov w2, w8
    lsr w8, w8, #4    // h_samp
    and w2, w2, #0xf    // v_samp
    cmp w8, #1
    b.lo jpeg_decode.fail
    cmp w8, #2
    b.hi jpeg_decode.fail
    cmp w2, #1
    b.lo jpeg_decode.fail
    cmp w2, #2
    b.hi jpeg_decode.fail
    strb w8, [x5, #1]    // mov [r9 + COMP_H_SAMP], al
    strb w2, [x5, #2]    // mov [r9 + COMP_V_SAMP], dl
    lsl w1, w8, #3
    str w1, [x5, #12]    // mov [r9 + COMP_STRIDE], esi
    ldr w15, [x19, #572]    // cmp eax, [rbx + JS_MAX_H]
    cmp w8, w15
    b.le jpeg_decode.sof_h_ok
    str w8, [x19, #572]    // mov [rbx + JS_MAX_H], eax
jpeg_decode.sof_h_ok:
    ldr w15, [x19, #576]    // cmp edx, [rbx + JS_MAX_V]
    cmp w2, w15
    b.le jpeg_decode.sof_v_ok
    str w2, [x19, #576]    // mov [rbx + JS_MAX_V], edx
jpeg_decode.sof_v_ok:
    ldrb w8, [x4, #2]    // qt_id
    cmp w8, #3
    b.hi jpeg_decode.fail
    strb w8, [x5, #3]    // mov [r9 + COMP_QT_ID], al
    add w3, w3, #1
    b jpeg_decode.sof_comp_lp

jpeg_decode.sof_shifts:
    mov w3, #0
jpeg_decode.sof_sh_lp:
    ldr w15, [x19, #568]    // cmp ecx, [rbx + JS_NCOMP]
    cmp w3, w15
    b.hs jpeg_decode.sof_done
    mov w8, w3
    lsl w8, w8, #4
    add x5, x19, x8    // lea r9, [rbx + JS_COMP + rax]
    add x5, x5, #608
    mov w2, #0
    ldrb w8, [x5, #1]    // movzx eax, byte [r9 + COMP_H_SAMP]
    ldr w15, [x19, #572]    // cmp eax, [rbx + JS_MAX_H]
    cmp w8, w15
    cset w12, lo
    bfi x2, x12, #0, #8
    strb w2, [x5, #6]    // mov [r9 + COMP_H_SHIFT], dl
    mov w2, #0
    ldrb w8, [x5, #2]    // movzx eax, byte [r9 + COMP_V_SAMP]
    ldr w15, [x19, #576]    // cmp eax, [rbx + JS_MAX_V]
    cmp w8, w15
    cset w12, lo
    bfi x2, x12, #0, #8
    strb w2, [x5, #7]    // mov [r9 + COMP_V_SHIFT], dl
    add w3, w3, #1
    b jpeg_decode.sof_sh_lp

jpeg_decode.sof_done:
    ldr w8, [x19, #572]    // mov eax, [rbx + JS_MAX_H]
    lsl w8, w8, #3
    str w8, [x19, #588]    // mov [rbx + JS_MCU_W], eax
    ldr w8, [x19, #576]    // mov eax, [rbx + JS_MAX_V]
    lsl w8, w8, #3
    str w8, [x19, #592]    // mov [rbx + JS_MCU_H], eax
    mov w14, #1    // mov dword [rbx + JS_HAS_SOF], 1
    str w14, [x19, #584]
    b jpeg_decode.marker_loop

// --- DRI (0xDD): Define Restart Interval ---
jpeg_decode.parse_dri:
    cmp x2, #2
    b.lo jpeg_decode.fail
    ldrb w8, [x24]
    lsl w8, w8, #8
    ldrb w14, [x24, #1]
    bfi x8, x14, #0, #8
    str w8, [x19, #580]    // mov [rbx + JS_DRI], eax
    b jpeg_decode.marker_loop

// --- SOS (0xDA): Start of Scan ---
jpeg_decode.parse_sos:
    ldr w14, [x19, #584]    // cmp dword [rbx + JS_HAS_SOF], 1
    cmp w14, #1
    b.ne jpeg_decode.fail
    cmp x2, #1
    b.lo jpeg_decode.fail
    ldrb w8, [x24]    // ns
    ldr w15, [x19, #568]    // cmp eax, [rbx + JS_NCOMP]
    cmp w8, w15
    b.ne jpeg_decode.fail
    lsl w3, w8, #1
    add w3, w3, #4
    cmp x2, x3
    b.lo jpeg_decode.fail

    mov w3, #0    // s = 0..ncomp-1
jpeg_decode.sos_comp_lp:
    ldr w15, [x19, #568]    // cmp ecx, [rbx + JS_NCOMP]
    cmp w3, w15
    b.hs jpeg_decode.sos_ready
    add x16, x24, x3, lsl #1    // Cs
    ldrb w1, [x16, #1]
    add x16, x24, x3, lsl #1    // TdTa
    ldrb w0, [x16, #2]
    mov w2, w0
    lsr w0, w0, #4    // td (DC tbl 0..3)
    and w2, w2, #0xf    // ta (AC tbl 0..3)
    cmp w0, #3
    b.hi jpeg_decode.fail
    cmp w2, #3
    b.hi jpeg_decode.fail

// Match Cs against comp[0..ncomp-1].id
    mov w4, #0
jpeg_decode.sos_find:
    ldr w15, [x19, #568]    // cmp r8d, [rbx + JS_NCOMP]
    cmp w4, w15
    b.hs jpeg_decode.fail
    mov w8, w4
    lsl w8, w8, #4
    and w14, w1, #0xff    // cmp sil, [rbx + JS_COMP + rax + COMP_ID]
    add x16, x19, x8
    ldrb w15, [x16, #608]
    cmp w14, w15
    b.eq jpeg_decode.sos_matched
    add w4, w4, #1
    b jpeg_decode.sos_find

jpeg_decode.sos_matched:
    add x5, x19, x8    // lea r9, [rbx + JS_COMP + rax]
    add x5, x5, #608
// Validate DQT and DC/AC Huffman tables are defined
    ldrb w9, [x5, #3]    // movzx r10d, byte [r9 + COMP_QT_ID]
    add x16, x19, x9    // cmp byte [rbx + JS_DQT_VALID + r10], 1
    ldrb w14, [x16, #512]
    cmp w14, #1
    b.ne jpeg_decode.fail
    mov w9, w0
    lsl w9, w9, #9
    add x16, x19, x9    // cmp dword [rbx + JS_HUFF + r10 + HT_VALID], 1
    ldr w14, [x16, #2252]
    cmp w14, #1
    b.ne jpeg_decode.fail
    add w9, w2, #4
    lsl w9, w9, #9
    add x16, x19, x9    // cmp dword [rbx + JS_HUFF + r10 + HT_VALID], 1
    ldr w14, [x16, #2252]
    cmp w14, #1
    b.ne jpeg_decode.fail

    strb w0, [x5, #4]    // mov [r9 + COMP_DC_TBL], dil
    strb w2, [x5, #5]    // mov [r9 + COMP_AC_TBL], dl
    add x16, x19, x3, lsl #2    // mov [rbx + JS_SCAN_ORDER + rcx * 4], r8d
    str w4, [x16, #672]
    add w3, w3, #1
    b jpeg_decode.sos_comp_lp

jpeg_decode.sos_ready:
// Set bitstream position to first byte after SOS header
    str x23, [x19, #536]    // mov [rbx + JS_SRC_POS], r14
    str xzr, [x19, #544]    // mov qword [rbx + JS_BIT_BUF], 0
    str wzr, [x19, #552]    // mov dword [rbx + JS_BIT_CNT], 0
    str wzr, [x19, #556]    // mov dword [rbx + JS_HIT_MARKER], 0

// ========================================================================
// Allocate 32-bit BGRA Output Pixel Buffer
// ========================================================================
    ldr w8, [x19, #560]    // mov eax, [rbx + JS_WIDTH]
    ldr w3, [x19, #564]    // mov ecx, [rbx + JS_HEIGHT]
    mul x8, x3, x8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x20, #-104]    // out_alloc_size
    mov x0, x8
    call mem_alloc_pages
    cbz x8, jpeg_decode.fail
    str x8, [x20, #-96]    // out_buf

// Compute MCU grid dimensions
    ldr w8, [x19, #560]    // mov eax, [rbx + JS_WIDTH]
    ldr w3, [x19, #588]    // mov ecx, [rbx + JS_MCU_W]
    add w8, w8, w3
    sub w8, w8, #1
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str w8, [x19, #596]    // mov [rbx + JS_MCU_COLS], eax

    ldr w8, [x19, #564]    // mov eax, [rbx + JS_HEIGHT]
    ldr w3, [x19, #592]    // mov ecx, [rbx + JS_MCU_H]
    add w8, w8, w3
    sub w8, w8, #1
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str w8, [x19, #600]    // mov [rbx + JS_MCU_ROWS], eax

    ldr w14, [x19, #596]    // imul eax, [rbx + JS_MCU_COLS]
    mul w8, w14, w8
    str w8, [x20, #-120]    // total_mcus
    str wzr, [x20, #-116]    // mcu_in_rst = 0
    str wzr, [x20, #-124]    // mcu_done_cnt = 0

// ========================================================================
// MCU Decode & YCbCr -> BGRA Conversion Loop
// ========================================================================
    str wzr, [x20, #-108]    // mcu_y = 0
jpeg_decode.mcu_y_lp:
    ldr w8, [x20, #-108]
    ldr w15, [x19, #600]    // cmp eax, [rbx + JS_MCU_ROWS]
    cmp w8, w15
    b.ge jpeg_decode.decode_done

    str wzr, [x20, #-112]    // mcu_x = 0
jpeg_decode.mcu_x_lp:
    ldr w8, [x20, #-112]
    ldr w15, [x19, #596]    // cmp eax, [rbx + JS_MCU_COLS]
    cmp w8, w15
    b.ge jpeg_decode.next_mcu_y

// --- Decode all blocks in this MCU in SOS order ---
    str wzr, [x20, #-136]    // s = 0..ncomp-1
jpeg_decode.mcu_comp_lp:
    ldr w8, [x20, #-136]
    ldr w15, [x19, #568]    // cmp eax, [rbx + JS_NCOMP]
    cmp w8, w15
    b.ge jpeg_decode.mcu_emit

    add x16, x19, x8, lsl #2    // mov r12d, [rbx + JS_SCAN_ORDER + rax * 4]  ; comp_idx
    ldr w21, [x16, #672]
    mov w8, w21
    lsl w8, w8, #4
    add x22, x19, x8    // lea r13, [rbx + JS_COMP + rax]  ; comp*
    add x22, x22, #608

    str wzr, [x20, #-128]    // bv = 0
jpeg_decode.bv_lp:
    ldrb w8, [x22, #2]    // movzx eax, byte [r13 + COMP_V_SAMP]
    ldr w14, [x20, #-128]
    cmp w14, w8
    b.ge jpeg_decode.next_mcu_comp

    str wzr, [x20, #-132]    // bh = 0
jpeg_decode.bh_lp:
    ldrb w8, [x22, #1]    // movzx eax, byte [r13 + COMP_H_SAMP]
    ldr w14, [x20, #-132]
    cmp w14, w8
    b.ge jpeg_decode.next_bv

// Decode 8x8 DCT block for component r12d
    mov w0, w21
    call _jpeg_decode_blk
    cmp w8, #0
    b.mi jpeg_decode.fail

// Compute destination pointer inside JS_MCU_PLANES[comp_idx]
// offset = (bv * 8) * stride + bh * 8
    mov w8, w21
    lsl w8, w8, #8    // comp_idx * 256
    add x0, x19, x8    // lea rdi, [rbx + JS_MCU_PLANES + rax]
    add x0, x0, #1200
    ldr w1, [x22, #12]    // mov esi, [r13 + COMP_STRIDE]
    ldr w8, [x20, #-128]    // bv
    lsl w8, w8, #3    // bv * 8
    mul w8, w1, w8
    ldr w2, [x20, #-132]    // bh
    lsl w2, w2, #3    // bh * 8
    add w8, w8, w2
    add x0, x0, x8
    call _jpeg_idct_8x8

    ldr w14, [x20, #-132]
    add w14, w14, #1
    str w14, [x20, #-132]
    b jpeg_decode.bh_lp
jpeg_decode.next_bv:
    ldr w14, [x20, #-128]
    add w14, w14, #1
    str w14, [x20, #-128]
    b jpeg_decode.bv_lp
jpeg_decode.next_mcu_comp:
    ldr w14, [x20, #-136]
    add w14, w14, #1
    str w14, [x20, #-136]
    b jpeg_decode.mcu_comp_lp

// --- Emit MCU pixels to BGRA output buffer ---
jpeg_decode.mcu_emit:
    ldr w21, [x20, #-112]
    ldr w14, [x19, #588]    // imul r12d, [rbx + JS_MCU_W]  ; px0 = mcu_x * mcu_w
    mul w21, w14, w21
    ldr w22, [x20, #-108]
    ldr w14, [x19, #592]    // imul r13d, [rbx + JS_MCU_H]  ; py0 = mcu_y * mcu_h
    mul w22, w14, w22

    str wzr, [x20, #-140]    // dy = 0..mcu_h-1
jpeg_decode.emit_y_lp:
    ldr w23, [x20, #-140]
    ldr w15, [x19, #592]    // cmp r14d, [rbx + JS_MCU_H]
    cmp w23, w15
    b.ge jpeg_decode.after_emit
    add w8, w22, w23    // py = py0 + dy
    ldr w15, [x19, #564]    // cmp eax, [rbx + JS_HEIGHT]
    cmp w8, w15
    b.ge jpeg_decode.after_emit

// dst_row = out_buf + (py * width + px0) * 4
    mov w8, w22
    add w8, w8, w23
    ldr w3, [x19, #560]    // mov ecx, [rbx + JS_WIDTH]
    mul x8, x3, x8
    mov w2, w21
    add x8, x8, x2
    lsl x8, x8, #2
    ldr x15, [x20, #-96]
    add x8, x8, x15
    mov x24, x8    // r15 = dst_px ptr

// Compute clipped width for this MCU row: min(mcu_w, width - px0)
    ldr w4, [x19, #560]    // mov r8d, [rbx + JS_WIDTH]
    sub w4, w4, w21
    ldr w15, [x19, #588]    // cmp r8d, [rbx + JS_MCU_W]
    cmp w4, w15
    b.le jpeg_decode.ew_ok
    ldr w4, [x19, #588]    // mov r8d, [rbx + JS_MCU_W]
jpeg_decode.ew_ok:
    ldr w14, [x19, #568]    // cmp dword [rbx + JS_NCOMP], 1
    cmp w14, #1
    b.eq jpeg_decode.emit_gray_row

// --- YCbCr 3-component row ---
// Precompute plane row pointers for Y (comp 0), Cb (comp 1), Cr (comp 2)
// Y row offset: (dy >> comp0.v_shift) * comp0.stride
    mov w8, w23
    ldrb w3, [x19, #615]    // movzx ecx, byte [rbx + JS_COMP + COMP_V_SHIFT]
    lsr w8, w8, w3
    ldr w14, [x19, #620]    // imul eax, [rbx + JS_COMP + COMP_STRIDE]
    mul w8, w14, w8
    add x5, x19, x8    // lea r9, [rbx + JS_MCU_PLANES + rax]  ; r9 = Y row ptr
    add x5, x5, #1200

    mov w8, w23
    ldrb w3, [x19, #631]    // movzx ecx, byte [rbx + JS_COMP + 16 + COMP_V_SHIFT]
    lsr w8, w8, w3
    ldr w14, [x19, #636]    // imul eax, [rbx + JS_COMP + 16 + COMP_STRIDE]
    mul w8, w14, w8
    add x9, x19, x8    // lea r10, [rbx + JS_MCU_PLANES + 256 + rax]  ; r10 = Cb row ptr
    add x9, x9, #1456

    mov w8, w23
    ldrb w3, [x19, #647]    // movzx ecx, byte [rbx + JS_COMP + 32 + COMP_V_SHIFT]
    lsr w8, w8, w3
    ldr w14, [x19, #652]    // imul eax, [rbx + JS_COMP + 32 + COMP_STRIDE]
    mul w8, w14, w8
    add x10, x19, x8    // lea r11, [rbx + JS_MCU_PLANES + 512 + rax]  ; r11 = Cr row ptr
    add x10, x10, #1712

    mov w1, #0    // dx = 0..r8d-1
jpeg_decode.emit_x_lp:
    cmp w1, w4
    b.ge jpeg_decode.next_emit_y

// Fetch Y
    mov w8, w1
    ldrb w3, [x19, #614]    // movzx ecx, byte [rbx + JS_COMP + COMP_H_SHIFT]
    lsr w8, w8, w3
    ldrb w0, [x5, x8]    // edi = Y (0..255)

// Fetch Cb - 128
    mov w8, w1
    ldrb w3, [x19, #630]    // movzx ecx, byte [rbx + JS_COMP + 16 + COMP_H_SHIFT]
    lsr w8, w8, w3
    ldrb w3, [x9, x8]
    sub w3, w3, #128    // ecx = cb

// Fetch Cr - 128
    mov w8, w1
    str x3, [x28, #-8]!    // save cb
    ldrb w3, [x19, #646]    // movzx ecx, byte [rbx + JS_COMP + 32 + COMP_H_SHIFT]
    lsr w8, w8, w3
    ldrb w2, [x10, x8]
    sub w2, w2, #128    // edx = cr
    ldr x3, [x28], #8    // restore cb

// R = clamp(Y + ((359 * cr + 128) >> 8), 0, 255)
    mov w13, #359
    mul w8, w2, w13
    add w8, w8, #128
    asr w8, w8, #8
    add w8, w8, w0
    cmp w8, #0
    b.pl jpeg_decode.r_p
    mov w8, #0
    b jpeg_decode.r_ok
jpeg_decode.r_p:
    cmp w8, #255
    b.le jpeg_decode.r_ok
    mov w8, #255
jpeg_decode.r_ok:
    lsl w8, w8, #16
    orr w8, w8, #0xff000000
    str x8, [x28, #-8]!    // save 0xFFRR0000

// G = clamp(Y - ((88 * cb + 183 * cr + 128) >> 8), 0, 255)
    mov w13, #88
    mul w8, w3, w13
    mov w13, #183
    mul w2, w2, w13
    add w8, w8, w2
    add w8, w8, #128
    asr w8, w8, #8
    mov w2, w0
    sub w2, w2, w8
    cmp w2, #0
    b.pl jpeg_decode.g_p
    mov w2, #0
    b jpeg_decode.g_ok
jpeg_decode.g_p:
    cmp w2, #255
    b.le jpeg_decode.g_ok
    mov w2, #255
jpeg_decode.g_ok:
    lsl w2, w2, #8
    ldr x8, [x28], #8
    orr w8, w8, w2    // 0xFFRRGG00
    str x8, [x28, #-8]!

// B = clamp(Y + ((454 * cb + 128) >> 8), 0, 255)
    mov w13, #454
    mul w8, w3, w13
    add w8, w8, #128
    asr w8, w8, #8
    add w8, w8, w0
    cmp w8, #0
    b.pl jpeg_decode.b_p
    mov w8, #0
    b jpeg_decode.b_ok
jpeg_decode.b_p:
    cmp w8, #255
    b.le jpeg_decode.b_ok
    mov w8, #255
jpeg_decode.b_ok:
    ldr x2, [x28], #8
    orr w8, w8, w2    // 0xFFRRGGBB (BGRA in LE)
    str w8, [x24, x1, lsl #2]

    add w1, w1, #1
    b jpeg_decode.emit_x_lp

// --- Grayscale 1-component row ---
jpeg_decode.emit_gray_row:
    mov w8, w23
    ldr w14, [x19, #620]    // imul eax, [rbx + JS_COMP + COMP_STRIDE]
    mul w8, w14, w8
    add x5, x19, x8    // lea r9, [rbx + JS_MCU_PLANES + rax]
    add x5, x5, #1200
    mov w1, #0
jpeg_decode.emit_gx_lp:
    cmp w1, w4
    b.ge jpeg_decode.next_emit_y
    ldrb w8, [x5, x1]
    mov w2, w8
    lsl w2, w2, #8
    orr w8, w8, w2
    lsl w2, w2, #8
    orr w8, w8, w2
    orr w8, w8, #0xff000000
    str w8, [x24, x1, lsl #2]
    add w1, w1, #1
    b jpeg_decode.emit_gx_lp

jpeg_decode.next_emit_y:
    ldr w14, [x20, #-140]
    add w14, w14, #1
    str w14, [x20, #-140]
    b jpeg_decode.emit_y_lp

// --- DRI Restart Interval Handling ---
jpeg_decode.after_emit:
    ldr w14, [x20, #-124]    // mcu_done_cnt++
    add w14, w14, #1
    str w14, [x20, #-124]
    ldr w8, [x19, #580]    // mov eax, [rbx + JS_DRI]
    cbz w8, jpeg_decode.next_mcu_x
    ldr w3, [x20, #-124]
    ldr w15, [x20, #-120]    // last MCU of image? Don't seek RST!
    cmp w3, w15
    b.ge jpeg_decode.next_mcu_x
    ldr w14, [x20, #-116]    // mcu_in_rst++
    add w14, w14, #1
    str w14, [x20, #-116]
    ldr w14, [x20, #-116]
    cmp w14, w8
    b.lo jpeg_decode.next_mcu_x

// Perform restart: reset predictors, bit buffer, and consume 0xFF RSTm
    str wzr, [x20, #-116]
    str wzr, [x19, #616]    // mov dword [rbx + JS_COMP + COMP_DC_PRED], 0
    str wzr, [x19, #632]    // mov dword [rbx + JS_COMP + 16 + COMP_DC_PRED], 0
    str wzr, [x19, #648]    // mov dword [rbx + JS_COMP + 32 + COMP_DC_PRED], 0
    str xzr, [x19, #544]    // mov qword [rbx + JS_BIT_BUF], 0
    str wzr, [x19, #552]    // mov dword [rbx + JS_BIT_CNT], 0
    str wzr, [x19, #556]    // mov dword [rbx + JS_HIT_MARKER], 0

    ldr x4, [x19, #520]    // mov r8, [rbx + JS_SRC_PTR]
    ldr x5, [x19, #528]    // mov r9, [rbx + JS_SRC_LEN]
    ldr x9, [x19, #536]    // mov r10, [rbx + JS_SRC_POS]
jpeg_decode.rst_scan:
    cmp x9, x5
    b.hs jpeg_decode.rst_done
    ldrb w8, [x4, x9]
    add x9, x9, #1
    cmp w8, #255
    b.ne jpeg_decode.rst_scan
jpeg_decode.rst_ff:
    cmp x9, x5
    b.hs jpeg_decode.rst_done
    ldrb w8, [x4, x9]
    add x9, x9, #1
    cmp w8, #255
    b.eq jpeg_decode.rst_ff
    cmp w8, #208
    b.lo jpeg_decode.rst_chk_eoi
    cmp w8, #215
    b.ls jpeg_decode.rst_done    // consumed RST0..RST7!
jpeg_decode.rst_chk_eoi:
    cmp w8, #217
    b.eq jpeg_decode.decode_done
    b jpeg_decode.rst_scan
jpeg_decode.rst_done:
    str x9, [x19, #536]    // mov [rbx + JS_SRC_POS], r10

jpeg_decode.next_mcu_x:
    ldr w14, [x20, #-112]
    add w14, w14, #1
    str w14, [x20, #-112]
    b jpeg_decode.mcu_x_lp
jpeg_decode.next_mcu_y:
    ldr w14, [x20, #-108]
    add w14, w14, #1
    str w14, [x20, #-108]
    b jpeg_decode.mcu_y_lp

// ========================================================================
// Success: populate output pointers, free state, return 0
// ========================================================================
jpeg_decode.decode_done:
    ldr x0, [x20, #-64]
    cbz x0, jpeg_decode.o_w
    ldr x8, [x20, #-96]
    str x8, [x0]
jpeg_decode.o_w:
    ldr x0, [x20, #-72]
    cbz x0, jpeg_decode.o_h
    ldr w8, [x19, #560]    // mov eax, [rbx + JS_WIDTH]
    str w8, [x0]
jpeg_decode.o_h:
    ldr x0, [x20, #-80]
    cbz x0, jpeg_decode.o_sz
    ldr w8, [x19, #564]    // mov eax, [rbx + JS_HEIGHT]
    str w8, [x0]
jpeg_decode.o_sz:
    ldr x0, [x20, #-88]
    cbz x0, jpeg_decode.free_ok
    ldr x8, [x20, #-104]
    str x8, [x0]
jpeg_decode.free_ok:
    mov x0, x19
    mov w1, #8192    // mov esi, JS_SIZE
    call mem_free_pages
    mov w8, #0
    b jpeg_decode.ret_clean

// ========================================================================
// Failure: free state & output buffer, return -1
// ========================================================================
jpeg_decode.fail:
    cbz x19, jpeg_decode.f_out
    mov x0, x19
    mov w1, #8192    // mov esi, JS_SIZE
    call mem_free_pages
jpeg_decode.f_out:
    ldr x0, [x20, #-96]
    cbz x0, jpeg_decode.f_ret
    ldr x1, [x20, #-104]
    call mem_free_pages
jpeg_decode.f_ret:
    mov x8, #-1

jpeg_decode.ret_clean:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
