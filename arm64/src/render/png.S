// Translated from src/render/png.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/png.asm - Pure x86-64 Assembly PNG Decoder & Encoder (RFC 2083)
// Decoder supports: color_type 0 (gray), 2 (RGB), 3 (indexed PLTE+tRNS, 1/2/4/8-bit),
//                   4 (gray+alpha), 6 (RGBA); multi-IDAT; all 5 scanline unfilters.
// Encoder outputs: valid 24-bit RGB (color_type=2, bit_depth=8) Fixed-Huffman LZ77 PNG.

.section .rodata, "a", %progbits
.balign 4
png_sig:
    .byte 137, 80, 78, 71, 13, 10, 26, 10
png_iend:
    .byte 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130

.section .bss, "aw", %nobits
.balign 16
.balign 16
png_lit_code:
    .skip 512    // Bit-reversed Fixed-Huffman literal codes (0..255)
png_len_tbl:
    .skip 1036    // Packed (total_bits << 16) | combined_code for len 3..258
png_enc_inited:
    .skip 1

.section .text, "ax", %progbits
.balign 16

.global png_decode
.global png_encode

// ============================================================================
// png_decode(rdi=png_data, rsi=png_len, rdx=out_pixels_ptr_ptr,
//            rcx=out_w_ptr, r8=out_h_ptr, r9=out_alloc_size_ptr) -> rax (0 ok, -1 err)
// ============================================================================
// Note: rbx, r12..r15 occupy [rbp - 8 .. rbp - 40].
// Local frame starts at [rbp - 48]:
//   [rbp - 48]   = png_data
//   [rbp - 56]   = png_len
//   [rbp - 64]   = out_pixels_ptr_ptr
//   [rbp - 72]   = out_w_ptr
//   [rbp - 80]   = out_h_ptr
//   [rbp - 88]   = out_alloc_size_ptr
//   [rbp - 96]   = idat_buf
//   [rbp - 104]  = idat_len
//   [rbp - 112]  = idat_cap
//   [rbp - 120]  = raw_buf
//   [rbp - 128]  = raw_cap
//   [rbp - 136]  = out_buf
//   [rbp - 144]  = out_alloc_size
//   [rbp - 152]  = inflated_len (qword)
//   [rbp - 156]  = width (u32)
//   [rbp - 160]  = height (u32)
//   [rbp - 164]  = bit_depth (u32)
//   [rbp - 168]  = color_type (u32)
//   [rbp - 172]  = has_ihdr (u32)
//   [rbp - 176]  = row_bytes (u32)
//   [rbp - 180]  = filter_bpp (u32)
//   [rbp - 184]  = raw_stride (u32 = 1 + row_bytes)
//   [rbp - 440]  = trns[256]    (256 bytes: rbp-440 .. rbp-185)
//   [rbp - 1208] = palette[768] (768 bytes: rbp-1208 .. rbp-441)
png_decode:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1208    // rsp = rbp - 1248 (16-byte aligned)

    str x0, [x20, #-48]
    str x1, [x20, #-56]
    str x2, [x20, #-64]
    str x3, [x20, #-72]
    str x4, [x20, #-80]
    str x5, [x20, #-88]

    mov w8, #0
    str x8, [x20, #-96]    // idat_buf = 0
    str x8, [x20, #-104]    // idat_len = 0
    str x8, [x20, #-112]    // idat_cap = 0
    str x8, [x20, #-120]    // raw_buf = 0
    str x8, [x20, #-128]    // raw_cap = 0
    str x8, [x20, #-136]    // out_buf = 0
    str x8, [x20, #-144]    // out_alloc_size = 0
    str wzr, [x20, #-172]    // has_ihdr = 0

// Validate input pointer & minimum length (8 sig + 25 IHDR)
    cbz x0, png_decode.fail
    cmp x1, #33
    b.lo png_decode.fail

// Verify 8-byte PNG signature
    ldr x8, [x0]
    adrp x16, png_sig
    add x16, x16, :lo12:png_sig
    ldr x3, [x16]
    cmp x8, x3
    b.ne png_decode.fail

// Initialize palette to 0 and tRNS alpha table to 0xFF
    sub x0, x20, #1208
    mov w1, #768
    call mem_zero
    sub x0, x20, #440
    mov w1, #255
    mov w2, #256
    call mem_set

// Walk chunks starting at offset 8
    mov w21, #8    // pos = 8
    ldr x22, [x20, #-48]    // png_data
    ldr x23, [x20, #-56]    // png_len

png_decode.chunk_loop:
    add x8, x21, #12
    cmp x8, x23
    b.hi png_decode.chunks_done

// Chunk length (big-endian u32)
    ldr w8, [x22, x21]
    rev w8, w8
    mov w24, w8    // r15 = clen (zero-extended)

// Verify pos + 12 + clen <= png_len (64-bit safe)
    add x3, x21, #12
    add x3, x3, x24
    cmp x3, x23
    b.hi png_decode.fail

// Chunk type (4 ASCII bytes) and data pointer
    add x16, x22, x21
    ldr w8, [x16, #4]
    add x19, x22, x21    // cdata
    add x19, x19, #8

    movz w13, #0x4849
    movk w13, #0x5244, lsl #16
    cmp w8, w13
    b.eq png_decode.handle_ihdr
    movz w13, #0x4c50
    movk w13, #0x4554, lsl #16
    cmp w8, w13
    b.eq png_decode.handle_plte
    movz w13, #0x5274
    movk w13, #0x534e, lsl #16
    cmp w8, w13
    b.eq png_decode.handle_trns
    movz w13, #0x4449
    movk w13, #0x5441, lsl #16
    cmp w8, w13
    b.eq png_decode.handle_idat
    movz w13, #0x4549
    movk w13, #0x444e, lsl #16
    cmp w8, w13
    b.eq png_decode.chunks_done
    b png_decode.next_chunk

png_decode.handle_ihdr:
    cmp x24, #13
    b.lo png_decode.fail
    ldr w8, [x19]
    rev w8, w8
    cbz w8, png_decode.fail
    cmp w8, #4096
    b.hi png_decode.fail
    str w8, [x20, #-156]    // width

    ldr w8, [x19, #4]
    rev w8, w8
    cbz w8, png_decode.fail
    cmp w8, #4096
    b.hi png_decode.fail
    str w8, [x20, #-160]    // height

    ldrb w8, [x19, #8]    // bit_depth
    str w8, [x20, #-164]
    ldrb w3, [x19, #9]    // color_type
    str w3, [x20, #-168]

// Require compression=0, filter=0, interlace=0
    ldrb w14, [x19, #10]
    cbnz w14, png_decode.fail
    ldrb w14, [x19, #11]
    cbnz w14, png_decode.fail
    ldrb w14, [x19, #12]
    cbnz w14, png_decode.fail

// Validate (color_type, bit_depth) and compute channels in edx
    // grayscale
    cbz w3, png_decode.ct_gray
    cmp w3, #2    // RGB
    b.eq png_decode.ct_rgb
    cmp w3, #3    // indexed PLTE
    b.eq png_decode.ct_idx
    cmp w3, #4    // gray + alpha
    b.eq png_decode.ct_ga
    cmp w3, #6    // RGBA
    b.eq png_decode.ct_rgba
    b png_decode.fail

png_decode.ct_gray:
    cmp w8, #8
    b.eq png_decode.ct_g_ok
    cmp w8, #4
    b.eq png_decode.ct_g_ok
    cmp w8, #2
    b.eq png_decode.ct_g_ok
    cmp w8, #1
    b.ne png_decode.fail
png_decode.ct_g_ok:
    mov w2, #1
    b png_decode.ihdr_calc

png_decode.ct_idx:
    cmp w8, #8
    b.eq png_decode.ct_i_ok
    cmp w8, #4
    b.eq png_decode.ct_i_ok
    cmp w8, #2
    b.eq png_decode.ct_i_ok
    cmp w8, #1
    b.ne png_decode.fail
png_decode.ct_i_ok:
    mov w2, #1
    b png_decode.ihdr_calc

png_decode.ct_rgb:
    cmp w8, #8
    b.ne png_decode.fail
    mov w2, #3
    b png_decode.ihdr_calc

png_decode.ct_ga:
    cmp w8, #8
    b.ne png_decode.fail
    mov w2, #2
    b png_decode.ihdr_calc

png_decode.ct_rgba:
    cmp w8, #8
    b.ne png_decode.fail
    mov w2, #4

png_decode.ihdr_calc:
    mul w2, w8, w2    // bits_per_pixel = channels * bit_depth
    add w3, w2, #7
    lsr w3, w3, #3
    str w3, [x20, #-180]    // filter_bpp = (bits_per_pixel + 7) >> 3
    ldr w8, [x20, #-156]    // width
    mul x8, x2, x8
    add x8, x8, #7
    lsr x8, x8, #3
    str w8, [x20, #-176]    // row_bytes
    add w8, w8, #1
    str w8, [x20, #-184]    // raw_stride = 1 + row_bytes
    mov w14, #1    // has_ihdr = 1
    str w14, [x20, #-172]
    b png_decode.next_chunk

png_decode.handle_plte:
    mov x2, x24
    cmp x2, #768
    b.ls png_decode.plte_copy
    mov w2, #768
png_decode.plte_copy:
    sub x0, x20, #1208
    mov x1, x19
    call mem_copy
    b png_decode.next_chunk

png_decode.handle_trns:
    ldr w14, [x20, #-168]
    cmp w14, #3
    b.ne png_decode.next_chunk
    mov x2, x24
    cmp x2, #256
    b.ls png_decode.trns_copy
    mov w2, #256
png_decode.trns_copy:
    sub x0, x20, #440
    mov x1, x19
    call mem_copy
    b png_decode.next_chunk

png_decode.handle_idat:
    cbz x24, png_decode.next_chunk
    ldr x14, [x20, #-96]
    cbnz x14, png_decode.idat_append
// Allocate idat buffer of size png_len (upper bound on all IDAT chunks)
    mov x0, x23
    add x0, x0, #4095
    and x0, x0, #0xfffffffffffff000
    str x0, [x20, #-112]
    call mem_alloc_pages
    cbz x8, png_decode.fail
    str x8, [x20, #-96]
png_decode.idat_append:
    ldr x8, [x20, #-104]    // idat_len
    add x3, x8, x24
    ldr x15, [x20, #-112]
    cmp x3, x15
    b.hi png_decode.fail
    ldr x0, [x20, #-96]
    add x0, x0, x8
    mov x1, x19
    mov x2, x24
    call mem_copy
    ldr x14, [x20, #-104]
    add x14, x14, x24
    str x14, [x20, #-104]

png_decode.next_chunk:
    add x21, x21, x24
    add x21, x21, #12
    b png_decode.chunk_loop

png_decode.chunks_done:
    ldr w14, [x20, #-172]
    cmp w14, #1
    b.ne png_decode.fail
    ldr x14, [x20, #-104]
    cbz x14, png_decode.fail

// Allocate raw scanline buffer: height * raw_stride
    ldr w8, [x20, #-160]    // height
    ldr w3, [x20, #-184]    // raw_stride
    mul x8, x3, x8
    mov x21, x8    // r12 = raw_size
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x20, #-128]    // raw_cap
    mov x0, x8
    call mem_alloc_pages
    cbz x8, png_decode.fail
    str x8, [x20, #-120]    // raw_buf

// Decompress zlib stream
    ldr x0, [x20, #-96]    // idat_buf
    ldr x1, [x20, #-104]    // idat_len
    ldr x2, [x20, #-120]    // raw_buf
    ldr x3, [x20, #-128]    // raw_cap
    sub x4, x20, #152    // &inflated_len
    call inflate_zlib
    mov x19, x8

// Free idat_buf immediately
    ldr x0, [x20, #-96]
    ldr x1, [x20, #-112]
    call mem_free_pages
    str xzr, [x20, #-96]

    cbnz x19, png_decode.fail
    ldr x14, [x20, #-152]
    cmp x14, x21
    b.lo png_decode.fail

// ------------------------------------------------------------------------
// Unfilter all scanlines in-place (0=None, 1=Sub, 2=Up, 3=Avg, 4=Paeth)
// ------------------------------------------------------------------------
    mov w21, #0    // y = 0
    ldr x22, [x20, #-120]    // cur_row_start
    mov w23, #0    // prev_cur (0 on y==0)
    ldr w24, [x20, #-176]    // row_bytes

png_decode.unfilt_y:
    ldr w15, [x20, #-160]
    cmp w21, w15
    b.ge png_decode.unfilt_done

    ldrb w8, [x22]    // filter_type
    add x19, x22, #1    // cur = r13 + 1

    cbz w8, png_decode.unfilt_next_y
    cmp w8, #1
    b.eq png_decode.uf_sub
    cmp w8, #2
    b.eq png_decode.uf_up
    cmp w8, #3
    b.eq png_decode.uf_avg
    cmp w8, #4
    b.eq png_decode.uf_paeth
    b png_decode.fail

png_decode.uf_sub:
    ldr w3, [x20, #-180]    // filter_bpp
    mov x2, x3
png_decode.uf_sub_loop:
    cmp x2, x24
    b.hs png_decode.unfilt_next_y
    mov x4, x2
    sub x4, x4, x3
    ldrb w14, [x19, x4]
    bfi x8, x14, #0, #8
    ldrb w14, [x19, x2]
    add w14, w14, w8
    strb w14, [x19, x2]
    add x2, x2, #1
    b png_decode.uf_sub_loop

png_decode.uf_up:
    cbz x23, png_decode.unfilt_next_y
    mov w2, #0
png_decode.uf_up_loop:
    cmp x2, x24
    b.hs png_decode.unfilt_next_y
    ldrb w14, [x23, x2]
    bfi x8, x14, #0, #8
    ldrb w14, [x19, x2]
    add w14, w14, w8
    strb w14, [x19, x2]
    add x2, x2, #1
    b png_decode.uf_up_loop

png_decode.uf_avg:
    ldr w3, [x20, #-180]
    mov w2, #0
png_decode.uf_avg_loop:
    cmp x2, x24
    b.hs png_decode.unfilt_next_y
    mov w4, #0
    cmp x2, x3
    b.lo png_decode.avg_no_a
    mov x5, x2
    sub x5, x5, x3
    ldrb w4, [x19, x5]
png_decode.avg_no_a:
    mov w5, #0
    cbz x23, png_decode.avg_no_b
    ldrb w5, [x23, x2]
png_decode.avg_no_b:
    add w4, w4, w5
    lsr w4, w4, #1
    ldrb w14, [x19, x2]
    add w14, w14, w4
    strb w14, [x19, x2]
    add x2, x2, #1
    b png_decode.uf_avg_loop

png_decode.uf_paeth:
    ldr w3, [x20, #-180]
    mov w2, #0
png_decode.uf_paeth_loop:
    cmp x2, x24
    b.hs png_decode.unfilt_next_y
    mov w4, #0    // a
    mov w5, #0    // b
    mov w9, #0    // c
    cmp x2, x3
    b.lo png_decode.pa_no_a
    mov x1, x2
    sub x1, x1, x3
    ldrb w4, [x19, x1]
    cbz x23, png_decode.pa_no_bc
    ldrb w9, [x23, x1]
png_decode.pa_no_a:
    cbz x23, png_decode.pa_no_bc
    ldrb w5, [x23, x2]
png_decode.pa_no_bc:
// pa = |b - c|, pb = |a - c|, pc = |a + b - 2*c|
    mov w8, w5
    subs w8, w8, w9
    b.pl png_decode.pa_pos
    neg w8, w8
png_decode.pa_pos:
    mov w1, w4
    subs w1, w1, w9
    b.pl png_decode.pb_pos
    neg w1, w1
png_decode.pb_pos:
    add w0, w4, w5
    sub w0, w0, w9
    subs w0, w0, w9
    b.pl png_decode.pc_pos
    neg w0, w0
png_decode.pc_pos:
    cmp w8, w1
    b.gt png_decode.chk_pb
    cmp w8, w0
    b.gt png_decode.use_c
    mov w10, w4
    b png_decode.pa_add
png_decode.chk_pb:
    cmp w1, w0
    b.gt png_decode.use_c
    mov w10, w5
    b png_decode.pa_add
png_decode.use_c:
    mov w10, w9
png_decode.pa_add:
    ldrb w14, [x19, x2]
    add w14, w14, w10
    strb w14, [x19, x2]
    add x2, x2, #1
    b png_decode.uf_paeth_loop

png_decode.unfilt_next_y:
    mov x23, x19
    ldr w8, [x20, #-184]
    add x22, x22, x8
    add w21, w21, #1
    b png_decode.unfilt_y

png_decode.unfilt_done:
// ------------------------------------------------------------------------
// Allocate BGRA output buffer and convert scanlines
// ------------------------------------------------------------------------
    ldr w8, [x20, #-156]    // width
    ldr w3, [x20, #-160]    // height
    mul x8, x3, x8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x20, #-144]    // out_alloc_size
    mov x0, x8
    call mem_alloc_pages
    cbz x8, png_decode.fail
    str x8, [x20, #-136]    // out_buf

    ldr x21, [x20, #-136]    // dst pixel ptr (BGRA)
    ldr x22, [x20, #-120]    // src scanline ptr
    mov w23, #0    // y = 0
    ldr w24, [x20, #-156]    // width

png_decode.conv_y:
    ldr w15, [x20, #-160]
    cmp w23, w15
    b.ge png_decode.conv_done
    add x1, x22, #1
    ldr w8, [x20, #-168]    // color_type

    cmp w8, #6
    b.eq png_decode.conv_rgba
    cmp w8, #2
    b.eq png_decode.conv_rgb
    cmp w8, #3
    b.eq png_decode.conv_indexed
    cmp w8, #4
    b.eq png_decode.conv_ga
    b png_decode.conv_gray

png_decode.conv_rgba:
    mov w3, #0
png_decode.crgba_x:
    cmp w3, w24
    b.ge png_decode.conv_next_y
    ldrb w8, [x1, #3]    // A
    lsl w8, w8, #8
    ldrb w14, [x1]    // R
    bfi x8, x14, #0, #8
    lsl w8, w8, #8
    ldrb w14, [x1, #1]    // G
    bfi x8, x14, #0, #8
    lsl w8, w8, #8
    ldrb w14, [x1, #2]    // B
    bfi x8, x14, #0, #8
    str w8, [x21]
    add x1, x1, #4
    add x21, x21, #4
    add w3, w3, #1
    b png_decode.crgba_x

png_decode.conv_rgb:
    mov w3, #0
png_decode.crgb_x:
    cmp w3, w24
    b.ge png_decode.conv_next_y
    mov w8, #255
    lsl w8, w8, #8
    ldrb w14, [x1]    // R
    bfi x8, x14, #0, #8
    lsl w8, w8, #8
    ldrb w14, [x1, #1]    // G
    bfi x8, x14, #0, #8
    lsl w8, w8, #8
    ldrb w14, [x1, #2]    // B
    bfi x8, x14, #0, #8
    str w8, [x21]
    add x1, x1, #3
    add x21, x21, #4
    add w3, w3, #1
    b png_decode.crgb_x

png_decode.conv_ga:
    mov w3, #0
png_decode.cga_x:
    cmp w3, w24
    b.ge png_decode.conv_next_y
    ldrb w2, [x1]    // gray
    ldrb w8, [x1, #1]    // alpha
    lsl w8, w8, #24
    mov w4, w2
    lsl w4, w4, #16
    orr w8, w8, w4
    mov w4, w2
    lsl w4, w4, #8
    orr w8, w8, w4
    orr w8, w8, w2
    str w8, [x21]
    add x1, x1, #2
    add x21, x21, #4
    add w3, w3, #1
    b png_decode.cga_x

png_decode.conv_indexed:
    sub x4, x20, #1208    // palette[768]
    sub x5, x20, #440    // trns[256]
    ldr w9, [x20, #-164]    // bit_depth
    mov w3, #0
png_decode.cidx_x:
    cmp w3, w24
    b.ge png_decode.conv_next_y
    cmp w9, #8
    b.ne png_decode.cidx_sub
    ldrb w2, [x1, x3]
    b png_decode.cidx_emit
png_decode.cidx_sub:
    mov w8, w3
    mul w8, w9, w8
    mov w2, w8
    lsr w2, w2, #3
    ldrb w0, [x1, x2]
    and w8, w8, #0x7
    mov w10, #8
    sub w10, w10, w9
    sub w10, w10, w8
    str x3, [x28, #-8]!
    mov w3, w10
    lsr w0, w0, w3
    mov w3, w9
    mov w8, #1
    lsl w8, w8, w3
    sub w8, w8, #1
    and w0, w0, w8
    ldr x3, [x28], #8
    mov w2, w0
png_decode.cidx_emit:
    add w10, w2, w2, lsl #1    // idx * 3
    ldrb w8, [x5, x2]    // A
    lsl w8, w8, #8
    ldrb w14, [x4, x10]    // R
    bfi x8, x14, #0, #8
    lsl w8, w8, #8
    add x16, x4, x10    // G
    ldrb w14, [x16, #1]
    bfi x8, x14, #0, #8
    lsl w8, w8, #8
    add x16, x4, x10    // B
    ldrb w14, [x16, #2]
    bfi x8, x14, #0, #8
    str w8, [x21]
    add x21, x21, #4
    add w3, w3, #1
    b png_decode.cidx_x

png_decode.conv_gray:
    ldr w9, [x20, #-164]    // bit_depth
    mov w3, #0
png_decode.cgray_x:
    cmp w3, w24
    b.ge png_decode.conv_next_y
    cmp w9, #8
    b.ne png_decode.cgray_sub
    ldrb w2, [x1, x3]
    b png_decode.cgray_emit
png_decode.cgray_sub:
    mov w8, w3
    mul w8, w9, w8
    mov w2, w8
    lsr w2, w2, #3
    ldrb w0, [x1, x2]
    and w8, w8, #0x7
    mov w10, #8
    sub w10, w10, w9
    sub w10, w10, w8
    str x3, [x28, #-8]!
    mov w3, w10
    lsr w0, w0, w3
    mov w3, w9
    mov w8, #1
    lsl w8, w8, w3
    sub w8, w8, #1
    and w0, w0, w8
    mov w4, w8
    mov w8, #255
    mov w2, #0
    mov w15, w4
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mul w0, w8, w0
    ldr x3, [x28], #8
    mov w2, w0
png_decode.cgray_emit:
    mov w8, #0xff000000
    mov w4, w2
    lsl w4, w4, #16
    orr w8, w8, w4
    mov w4, w2
    lsl w4, w4, #8
    orr w8, w8, w4
    orr w8, w8, w2
    str w8, [x21]
    add x21, x21, #4
    add w3, w3, #1
    b png_decode.cgray_x

png_decode.conv_next_y:
    ldr w8, [x20, #-184]
    add x22, x22, x8
    add w23, w23, #1
    b png_decode.conv_y

png_decode.conv_done:
    ldr x0, [x20, #-120]
    ldr x1, [x20, #-128]
    call mem_free_pages
    str xzr, [x20, #-120]

    ldr x0, [x20, #-64]
    cbz x0, png_decode.o_w
    ldr x8, [x20, #-136]
    str x8, [x0]
png_decode.o_w:
    ldr x0, [x20, #-72]
    cbz x0, png_decode.o_h
    ldr w8, [x20, #-156]
    str w8, [x0]
png_decode.o_h:
    ldr x0, [x20, #-80]
    cbz x0, png_decode.o_sz
    ldr w8, [x20, #-160]
    str w8, [x0]
png_decode.o_sz:
    ldr x0, [x20, #-88]
    cbz x0, png_decode.ok
    ldr x8, [x20, #-144]
    str x8, [x0]
png_decode.ok:
    mov w8, #0
    b png_decode.cleanup_ret

png_decode.fail:
    ldr x0, [x20, #-96]
    cbz x0, png_decode.f_raw
    ldr x1, [x20, #-112]
    call mem_free_pages
png_decode.f_raw:
    ldr x0, [x20, #-120]
    cbz x0, png_decode.f_out
    ldr x1, [x20, #-128]
    call mem_free_pages
png_decode.f_out:
    ldr x0, [x20, #-136]
    cbz x0, png_decode.f_ret
    ldr x1, [x20, #-144]
    call mem_free_pages
png_decode.f_ret:
    mov x8, #-1

png_decode.cleanup_ret:
    add x28, x28, #1208
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// _png_bitrev(eax=val, ecx=nbits) -> eax = bottom nbits reversed
// Clobbers only eax, ecx, edx.
// ----------------------------------------------------------------------------
_png_bitrev:
    mov w2, #0
_png_bitrev.lp:
    lsl w2, w2, #1
    ubfx w15, w8, #0, #1
    lsr w8, w8, #1
    cmp w15, #1
    adc w2, w2, wzr
    subs w3, w3, #1
    b.ne _png_bitrev.lp
    mov w8, w2
    return

// ----------------------------------------------------------------------------
// _png_enc_init_tables() - Lazily builds Fixed-Huffman literal & length tables
// in .bss (zero ELF disk footprint).
// ----------------------------------------------------------------------------
_png_enc_init_tables:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

// 1. Build png_lit_code[0..255]
    adrp x4, png_lit_code
    add x4, x4, :lo12:png_lit_code
    mov w19, #0
_png_enc_init_tables.lit_lp:
    cmp w19, #144
    b.hs _png_enc_init_tables.lit9
    add w8, w19, #48
    mov w3, #8
    b _png_enc_init_tables.lit_rev
_png_enc_init_tables.lit9:
    add w8, w19, #256    // 0x190 + (i - 144)
    mov w3, #9
_png_enc_init_tables.lit_rev:
    call _png_bitrev
    strh w8, [x4, x19, lsl #1]
    add w19, w19, #1
    cmp w19, #256
    b.lo _png_enc_init_tables.lit_lp

// 2. Build png_len_tbl[3..258]: (total_bits << 16) | (huff_rev | (ev << huff_nbits))
    adrp x4, png_len_tbl
    add x4, x4, :lo12:png_len_tbl
    adrp x5, inflate_len_base
    add x5, x5, :lo12:inflate_len_base
    adrp x9, inflate_len_extra
    add x9, x9, :lo12:inflate_len_extra
    mov w19, #0    // sym_idx = 0..28 (symbols 257..285)
_png_enc_init_tables.sym_lp:
    cmp w19, #23
    b.hs _png_enc_init_tables.sym8
    add w8, w19, #1    // sym - 256 = 1..23
    mov w3, #7
    mov w21, #7    // huff_nbits = 7
    b _png_enc_init_tables.sym_rev
_png_enc_init_tables.sym8:
    add w8, w19, #169    // 0xC0..0xC5 for syms 280..285
    mov w3, #8
    mov w21, #8    // huff_nbits = 8
_png_enc_init_tables.sym_rev:
    call _png_bitrev
    mov w22, w8    // r13d = huff_rev

    ldrh w23, [x5, x19, lsl #1]    // base
    ldrb w24, [x9, x19]    // ebits (0..5)
    mov w3, w24
    mov w0, #1
    lsl w0, w0, w3    // count = 1 << ebits
    mov w1, #0    // ev = 0..count-1
_png_enc_init_tables.ev_lp:
    mov w8, w1
    mov w3, w21
    lsl w8, w8, w3
    orr w8, w8, w22    // combined = huff_rev | (ev << huff_nbits)
    add w2, w21, w24    // total_bits = huff_nbits + ebits
    lsl w2, w2, #16
    orr w8, w8, w2
    add w3, w23, w1    // L = base + ev
    str w8, [x4, x3, lsl #2]
    add w1, w1, #1
    cmp w1, w0
    b.lo _png_enc_init_tables.ev_lp

    add w19, w19, #1
    cmp w19, #29
    b.lo _png_enc_init_tables.sym_lp

    mov w14, #1
    adrp x16, png_enc_inited
    strb w14, [x16, :lo12:png_enc_inited]
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// png_encode(rdi=pixels_bgra, rsi=width, rdx=height, rcx=stride_bytes,
//            r8=out_buf_ptr_ptr, r9=out_len_ptr, [rsp+8]=out_alloc_size_ptr) -> rax
// Encodes 32-bit BGRA framebuffer to compact valid 24-bit RGB (color_type=2) PNG
// using fast BGRA->RGB packing and Fixed-Huffman LZ77/RLE DEFLATE (BFINAL=1, BTYPE=01).
// ============================================================================
png_encode:
    ldr x8, [x28, #8]    // 7th arg: out_alloc_size_ptr
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #136    // rsp = rbp - 176 (16-byte aligned)

// Locals:
// [rbp - 48]  = pixels_bgra
// [rbp - 56]  = width (u32)
// [rbp - 60]  = height (u32)
// [rbp - 64]  = stride_bytes (u32)
// [rbp - 72]  = out_buf_ptr_ptr
// [rbp - 80]  = out_len_ptr
// [rbp - 88]  = out_alloc_size_ptr
// [rbp - 96]  = raw_buf
// [rbp - 104] = raw_len
// [rbp - 112] = raw_cap
// [rbp - 120] = out_buf
// [rbp - 128] = out_alloc_size
// [rbp - 136] = adler32 (u32)
// [rbp - 140] = row_stride (u32 = width * 3 + 1)
// [rbp - 144] = row_dist_packed (u32: (dist_bits << 24) | dist_code)
// [rbp - 148] = cur_dist_packed (u32: scratch)
// [rbp - 160] = idat_hdr_ptr (qword)
    str x0, [x20, #-48]
    str w1, [x20, #-56]
    str w2, [x20, #-60]
    str w3, [x20, #-64]
    str x4, [x20, #-72]
    str x5, [x20, #-80]
    str x8, [x20, #-88]

    mov w8, #0
    str x8, [x20, #-96]
    str x8, [x20, #-120]

    cbz x0, png_encode.enc_fail
    cmp w1, #0
    b.le png_encode.enc_fail
    cmp w1, #4096
    b.hi png_encode.enc_fail
    cmp w2, #0
    b.le png_encode.enc_fail
    cmp w2, #4096
    b.hi png_encode.enc_fail

// Lazy-init Fixed-Huffman tables
    adrp x16, png_enc_inited
    ldrb w14, [x16, :lo12:png_enc_inited]
    cbnz w14, png_encode.tables_ok
    call _png_enc_init_tables
png_encode.tables_ok:

// row_stride = width * 3 + 1; raw_len = height * row_stride
    ldr w8, [x20, #-56]
    add w8, w8, w8, lsl #1
    add w8, w8, #1
    str w8, [x20, #-140]
    ldr w3, [x20, #-60]
    mul x8, x3, x8
    str x8, [x20, #-104]
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x20, #-112]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, png_encode.enc_fail
    str x8, [x20, #-96]

// Fast 4-pixel-at-a-time BGRA -> RGB scanline packing (filter 0x00 + R,G,B)
    mov x21, x8    // dst raw scanline ptr
    ldr x22, [x20, #-48]    // src BGRA row ptr
    mov w23, #0    // y = 0
    ldr w24, [x20, #-56]    // width
png_encode.build_y:
    ldr w15, [x20, #-60]
    cmp w23, w15
    b.ge png_encode.build_done
    strb wzr, [x21]    // filter byte = None
    add x21, x21, #1
    mov x1, x22
    mov w3, w24
    lsr w3, w3, #2    // width / 4
    cmp w3, #0
    b.eq png_encode.build_x_tail
png_encode.build_x4:
    ldr w8, [x1]    // pixel 0: BGRA
    rev w8, w8
    lsr w8, w8, #8    // 0x00B0G0R0
    ldr w2, [x1, #4]    // pixel 1
    rev w2, w2
    lsr w2, w2, #8    // 0x00B1G1R1
    ldr w4, [x1, #8]    // pixel 2
    rev w4, w4
    lsr w4, w4, #8    // 0x00B2G2R2
    ldr w5, [x1, #12]    // pixel 3
    rev w5, w5
    lsr w5, w5, #8    // 0x00B3G3R3
    lsl x2, x2, #24
    orr x8, x8, x2    // [R0,G0,B0,R1,G1,B1,0,0]
    mov x9, x4
    lsl x9, x9, #48
    orr x8, x8, x9    // [R0,G0,B0,R1,G1,B1,R2,G2]
    str x8, [x21]
    lsr w4, w4, #16    // B2
    lsl w5, w5, #8    // [0,R3,G3,B3]
    orr w4, w4, w5    // [B2,R3,G3,B3]
    str w4, [x21, #8]
    add x1, x1, #16
    add x21, x21, #12
    subs w3, w3, #1
    b.ne png_encode.build_x4
png_encode.build_x_tail:
    mov w3, w24
    ands w3, w3, #0x3
    b.eq png_encode.build_next_y
png_encode.build_x1:
    ldr w8, [x1]
    rev w8, w8
    lsr w8, w8, #8
    strh w8, [x21]    // R, G
    lsr w8, w8, #16
    strb w8, [x21, #2]    // B
    add x1, x1, #4
    add x21, x21, #3
    subs w3, w3, #1
    b.ne png_encode.build_x1
png_encode.build_next_y:
    ldr w8, [x20, #-64]
    add x22, x22, x8
    add w23, w23, #1
    b png_encode.build_y
png_encode.build_done:

// Fast Adler-32 over raw scanline buffer
    ldr x0, [x20, #-96]
    ldr x1, [x20, #-104]
    call adler32_compute
    str w8, [x20, #-136]

// Precompute Fixed-Huffman distance encoding for dist = row_stride
    ldr w9, [x20, #-140]    // row_stride (4..12289 <= 32768)
    adrp x4, inflate_dist_base
    add x4, x4, :lo12:inflate_dist_base
    mov w3, #0    // d = 0..29
png_encode.find_dist:
    cmp w3, #29
    b.eq png_encode.found_dist
    add x16, x4, x3, lsl #1
    ldrh w8, [x16, #2]
    cmp w8, w9
    b.hi png_encode.found_dist
    add w3, w3, #1
    b png_encode.find_dist
png_encode.found_dist:
    ldrh w5, [x4, x3, lsl #1]
    sub w9, w9, w5    // r10d = extra_val
    adrp x4, inflate_dist_extra
    add x4, x4, :lo12:inflate_dist_extra
    ldrb w10, [x4, x3]    // r11d = extra_nbits
    mov w8, w3
    mov w3, #5
    call _png_bitrev    // eax = bitrev5(d)
    lsl w9, w9, #5
    orr w8, w8, w9    // dist_code
    add w10, w10, #5    // dist_bits (5..18)
    lsl w10, w10, #24
    orr w8, w8, w10
    str w8, [x20, #-144]    // row_dist_packed = (dist_bits << 24) | dist_code

// Allocate output buffer (worst-case Fixed Huffman: raw_len * 9/8 + 256, demand-paged)
    ldr x8, [x20, #-104]
    mov x3, x8
    lsr x3, x3, #3
    add x8, x8, x3
    add x8, x8, #256
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x20, #-128]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, png_encode.enc_fail
    str x8, [x20, #-120]
    mov x19, x8

// 1. PNG signature
    adrp x16, png_sig
    add x16, x16, :lo12:png_sig
    ldr x8, [x16]
    str x8, [x19]
    add x19, x19, #8

// 2. IHDR chunk
    mov w8, #13
    rev w8, w8
    str w8, [x19]
    movz w14, #0x4849
    movk w14, #0x5244, lsl #16
    str w14, [x19, #4]
    ldr w8, [x20, #-56]
    rev w8, w8
    str w8, [x19, #8]
    ldr w8, [x20, #-60]
    rev w8, w8
    str w8, [x19, #12]
    mov w14, #8
    strb w14, [x19, #16]
    mov w14, #2
    strb w14, [x19, #17]
    strb wzr, [x19, #18]
    strb wzr, [x19, #19]
    strb wzr, [x19, #20]
    add x0, x19, #4
    mov w1, #17
    call crc32_compute
    rev w8, w8
    str w8, [x19, #21]
    add x19, x19, #25

// 3. IDAT chunk header (length patched after DEFLATE completes)
    str x19, [x20, #-160]    // save idat_hdr_ptr
    movz w14, #0x4449
    movk w14, #0x5441, lsl #16
    str w14, [x19, #4]
    add x19, x19, #8

// Zlib header (0x78 0x01)
    mov w14, #120
    strb w14, [x19]
    mov w14, #1
    strb w14, [x19, #1]
    add x19, x19, #2

// Fixed-Huffman LZ77/RLE DEFLATE encoder (BFINAL=1, BTYPE=01 -> 3 bits: 0b011)
// Hot registers:
//   rbx  = dst ptr
//   r11  = raw_buf start
//   r12  = cur ptr
//   r13  = raw_end ptr
//   r14  = 64-bit LSB-first bit accumulator
//   r15d = bit count (0..31 between symbols)
//   r8   = &png_lit_code
//   r9   = &png_len_tbl
//   r10  = row_stride (zero-extended)
    ldr x10, [x20, #-96]
    mov x21, x10
    mov x22, x10
    ldr x15, [x20, #-104]
    add x22, x22, x15
    mov w23, #3    // BFINAL=1, BTYPE=01
    mov w24, #3
    adrp x4, png_lit_code
    add x4, x4, :lo12:png_lit_code
    adrp x5, png_len_tbl
    add x5, x5, :lo12:png_len_tbl
    ldr w9, [x20, #-140]

png_encode.deflate_loop:
    mov x0, x22
    subs x0, x0, x21    // rdi = rem = raw_end - cur
    b.eq png_encode.deflate_eob
    cmp x0, #4
    b.lo png_encode.emit_lit

// pos = cur - raw_buf
    mov x8, x21
    sub x8, x8, x10

// Strategy 1: Previous-row match (dist = row_stride, len >= 4)
    cmp x8, x9
    b.lo png_encode.try_dist3
    mov x1, x21
    sub x1, x1, x9
    ldr w2, [x21]
    ldr w15, [x1]
    cmp w2, w15
    b.ne png_encode.try_dist3
    ldr w2, [x20, #-144]    // row_dist_packed
    str w2, [x20, #-148]
    mov w3, #4
    b png_encode.match_scan

png_encode.try_dist3:
// Strategy 2: Horizontal RGB pixel RLE (dist = 3, len >= 3)
    cmp x8, #3
    b.lo png_encode.try_dist1
    sub x1, x21, #3
    ldr w2, [x21]
    ldr w15, [x1]
    eor w2, w2, w15
    tst w2, #0xffffff
    b.ne png_encode.try_dist1
    movz w14, #0x8    // bitrev5(2)=8, 5 bits
    movk w14, #0x500, lsl #16
    str w14, [x20, #-148]
    mov w3, #3
    b png_encode.match_scan

png_encode.try_dist1:
// Strategy 3: Byte RLE (dist = 1, len >= 4)
    cbz x8, png_encode.emit_lit
    sub x1, x21, #1
    ldr w2, [x21]
    ldr w15, [x1]
    cmp w2, w15
    b.ne png_encode.emit_lit
    movz w14, #0x500, lsl #16    // bitrev5(0)=0, 5 bits
    str w14, [x20, #-148]
    mov w3, #4

png_encode.match_scan:
    cmp x0, #258
    b.ls png_encode.ms_cap_ok
    mov w0, #258
png_encode.ms_cap_ok:
png_encode.ms_cmp8:
    add x8, x3, #8
    cmp x8, x0
    b.hi png_encode.ms_cmp1
    ldr x8, [x21, x3]
    ldr x15, [x1, x3]
    eor x8, x8, x15
    cmp x8, #0
    b.ne png_encode.ms_diff8
    add w3, w3, #8
    b png_encode.ms_cmp8
png_encode.ms_diff8:
    rbit x8, x8
    clz x8, x8
    lsr w8, w8, #3
    add w3, w3, w8
    b png_encode.ms_emit
png_encode.ms_cmp1:
    cmp w3, w0
    b.hs png_encode.ms_emit
    ldrb w14, [x21, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x1, x3]
    cmp w14, w15
    b.ne png_encode.ms_emit
    add w3, w3, #1
    b png_encode.ms_cmp1
png_encode.ms_emit:
    add x21, x21, x3    // advance cur by match_len
    ldr w8, [x5, x3, lsl #2]    // len_tbl[len]
    mov w2, w8
    and w8, w8, #0xffff    // len_code (zero-extended)
    lsr w2, w2, #16    // len_nbits (7..13)
    mov w3, w24
    lsl x8, x8, x3
    orr x23, x23, x8
    add w24, w24, w2
// Emit distance code + extra bits
    ldr w8, [x20, #-148]
    mov w2, w8
    and w8, w8, #0xffffff    // dist_code (zero-extended)
    lsr w2, w2, #24    // dist_bits (5..18)
    mov w3, w24
    lsl x8, x8, x3
    orr x23, x23, x8
    add w24, w24, w2
    b png_encode.flush_bits

png_encode.emit_lit:
    ldrb w8, [x21]
    add x21, x21, #1
    ldrh w2, [x4, x8, lsl #1]
    cmp w8, #144
    cset w12, hs
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    add w8, w8, #8    // 8 bits (0..143) or 9 bits (144..255)
    mov w3, w24
    lsl x2, x2, x3
    orr x23, x23, x2
    add w24, w24, w8

png_encode.flush_bits:
    cmp w24, #32
    b.lo png_encode.deflate_loop
    str w23, [x19]
    add x19, x19, #4
    lsr x23, x23, #32
    sub w24, w24, #32
    b png_encode.deflate_loop

png_encode.deflate_eob:
// Emit EOB symbol 256 (7 zero bits) and flush remaining bytes
    add w24, w24, #7
png_encode.flush_final:
    cmp w24, #0
    b.le png_encode.deflate_done
    strb w23, [x19]
    add x19, x19, #1
    lsr x23, x23, #8
    sub w24, w24, #8
    b png_encode.flush_final
png_encode.deflate_done:

// Adler-32 trailer (BE)
    ldr w8, [x20, #-136]
    rev w8, w8
    str w8, [x19]
    add x19, x19, #4

// Patch IDAT chunk length and compute IDAT CRC-32 (BE)
    ldr x22, [x20, #-160]    // idat_hdr_ptr
    add x8, x22, #8    // idat_data_start
    mov x21, x19
    sub x21, x21, x8    // r12 = idat_data_len
    mov w8, w21
    rev w8, w8
    str w8, [x22]    // patch IDAT length (BE)

    add x0, x22, #4    // start of "IDAT"
    add x1, x21, #4    // 4 + idat_data_len
    call crc32_compute
    rev w8, w8
    str w8, [x19]
    add x19, x19, #4

// 4. IEND chunk
    mov x0, x19
    adrp x1, png_iend
    add x1, x1, :lo12:png_iend
    mov w2, #12
    call mem_copy
    add x19, x19, #12

// Free raw_buf
    ldr x0, [x20, #-96]
    ldr x1, [x20, #-112]
    call mem_free_pages
    str xzr, [x20, #-96]

    ldr x15, [x20, #-120]
    sub x19, x19, x15

    ldr x0, [x20, #-72]
    cbz x0, png_encode.eo_len
    ldr x8, [x20, #-120]
    str x8, [x0]
png_encode.eo_len:
    ldr x0, [x20, #-80]
    cbz x0, png_encode.eo_sz
    str x19, [x0]
png_encode.eo_sz:
    ldr x0, [x20, #-88]
    cbz x0, png_encode.enc_ok
    ldr x8, [x20, #-128]
    str x8, [x0]
png_encode.enc_ok:
    mov w8, #0
    b png_encode.enc_ret

png_encode.enc_fail:
    ldr x0, [x20, #-96]
    cbz x0, png_encode.ef_out
    ldr x1, [x20, #-112]
    call mem_free_pages
png_encode.ef_out:
    ldr x0, [x20, #-120]
    cbz x0, png_encode.ef_ret
    ldr x1, [x20, #-128]
    call mem_free_pages
png_encode.ef_ret:
    mov x8, #-1

png_encode.enc_ret:
    add x28, x28, #136
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
