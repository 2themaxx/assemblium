// Translated from src/render/gif.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/gif.asm - Pure x86-64 Animated GIF87a/GIF89a & LZW Decoder
// Full Logical Screen Descriptor, GCT/LCT, Graphic Control Extension (0x21 0xF9:
// delay, transparency, disposal 0..3), Image Descriptor (0x2C, interlaced + non),
// variable-width 4096-entry LZW decoder, and up to 8 concurrent 32-frame animations.
// Zero C, zero libc, zero external libraries.

// Scratch offsets

// GifAnim struct (192 bytes)

.section .rodata, "a", %progbits
.balign 4
gif_interlace_start:
    .word 0, 4, 2, 1
gif_interlace_step:
    .word 8, 8, 4, 2

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_gif_anims:
    .skip 1536

.section .text, "ax", %progbits
.balign 16

.global gif_decode
.global gif_tick_animations
.global gif_reset_animations

// ============================================================================
// gif_reset_animations()
// Frees all multi-frame animation buffers and resets animation slots.
// ============================================================================
gif_reset_animations:
    stp x21, x19, [x28, #-16]!
    adrp x19, g_gif_anims
    add x19, x19, :lo12:g_gif_anims
    mov w21, #0
gif_reset_animations.loop:
    cmp w21, #8    // cmp r12d, GIF_MAX_ANIMS
    b.hs gif_reset_animations.clear
    ldr x0, [x19, #32]    // mov rdi, [rbx + GANIM_FRAMES_PTR]
    ldr x1, [x19, #40]    // mov rsi, [rbx + GANIM_ALLOC_SIZE]
    cbz x0, gif_reset_animations.next
    call mem_free_pages
gif_reset_animations.next:
    add x19, x19, #192    // add rbx, GANIM_SIZE
    add w21, w21, #1
    b gif_reset_animations.loop
gif_reset_animations.clear:
    adrp x0, g_gif_anims
    add x0, x0, :lo12:g_gif_anims
    mov w1, #1536    // mov esi, GIF_MAX_ANIMS * GANIM_SIZE
    call mem_zero
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// gif_tick_animations(rdi=doc_ptr, rsi=now_ms) -> eax (1 if any frame stepped)
// ============================================================================
gif_tick_animations:
    cbz x0, gif_tick_animations.ret0
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0    // doc_ptr
    mov x22, x1    // now_ms
    mov w23, #0    // any_changed = 0
    adrp x19, g_gif_anims
    add x19, x19, :lo12:g_gif_anims
    mov w24, #0    // slot = 0

gif_tick_animations.loop:
    cmp w24, #8    // cmp r15d, GIF_MAX_ANIMS
    b.hs gif_tick_animations.done
    // cmp dword [rbx + GANIM_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, gif_tick_animations.next
    ldr w14, [x19, #16]    // cmp dword [rbx + GANIM_FRAME_CNT], 2
    cmp w14, #2
    b.lt gif_tick_animations.next

    ldr x8, [x19, #24]    // mov rax, [rbx + GANIM_LAST_MS]
    cbnz x8, gif_tick_animations.chk_elapsed
    str x22, [x19, #24]    // mov [rbx + GANIM_LAST_MS], r13
    b gif_tick_animations.next

gif_tick_animations.chk_elapsed:
    mov x3, x22
    sub x3, x3, x8    // elapsed_ms
    ldr w8, [x19, #20]    // mov eax, [rbx + GANIM_CUR_FRAME]
    add x16, x19, x8, lsl #2    // mov edx, [rbx + GANIM_DELAYS + rax * 4]
    ldr w2, [x16, #56]
    cmp w2, #10
    b.ge gif_tick_animations.d_ok
    mov w2, #100
gif_tick_animations.d_ok:
    sxtw x2, w2
    cmp x3, x2
    b.lt gif_tick_animations.next

// Advance to next frame
    add w8, w8, #1
    ldr w15, [x19, #16]    // cmp eax, [rbx + GANIM_FRAME_CNT]
    cmp w8, w15
    b.lt gif_tick_animations.fr_ok
    mov w8, #0
gif_tick_animations.fr_ok:
    str w8, [x19, #20]    // mov [rbx + GANIM_CUR_FRAME], eax
    str x22, [x19, #24]    // mov [rbx + GANIM_LAST_MS], r13

// Validate target ImageAsset in doc_ptr
    ldr w3, [x19, #4]    // mov ecx, [rbx + GANIM_IMG_SLOT]
    cmp w3, #0
    b.mi gif_tick_animations.next
    ldr w15, [x21, #80]    // cmp ecx, [r12 + DOC_IMAGE_COUNT]
    cmp w3, w15
    b.ge gif_tick_animations.next
    ldr x4, [x21, #72]    // mov r8, [r12 + DOC_IMAGES_PTR]
    cbz x4, gif_tick_animations.next
    mov x13, #48    // imul rcx, IMG_SIZE
    mul x3, x3, x13
    add x4, x4, x3    // ImageAsset*
    // cmp dword [r8 + IMG_VALID], 0
    ldr w14, [x4, #36]
    cbz w14, gif_tick_animations.next
    ldr x0, [x4]    // mov rdi, [r8 + IMG_PIXELS]
    cbz x0, gif_tick_animations.next
    ldr w3, [x19, #8]    // mov ecx, [rbx + GANIM_WIDTH]
    ldr w15, [x4, #16]    // cmp ecx, [r8 + IMG_WIDTH]
    cmp w3, w15
    b.ne gif_tick_animations.next
    ldr w3, [x19, #12]    // mov ecx, [rbx + GANIM_HEIGHT]
    ldr w15, [x4, #20]    // cmp ecx, [r8 + IMG_HEIGHT]
    cmp w3, w15
    b.ne gif_tick_animations.next

// Copy frame pixels into IMG_PIXELS
    ldr x2, [x19, #48]    // mov rdx, [rbx + GANIM_FRAME_BYTES]
    sxtw x1, w8
    mul x1, x2, x1
    ldr x15, [x19, #32]    // add rsi, [rbx + GANIM_FRAMES_PTR]
    add x1, x1, x15
    call mem_copy
    mov w23, #1

gif_tick_animations.next:
    add x19, x19, #192    // add rbx, GANIM_SIZE
    add w24, w24, #1
    b gif_tick_animations.loop

gif_tick_animations.done:
    mov w8, w23
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
gif_tick_animations.ret0:
    mov w8, #0
    return

// ============================================================================
// Internal: _gif_read_palette(rdi=src_rgb, esi=num_entries, rdx=dst_bgra)
// Converts GIF 24-bit RGB table into 256-entry 0xFFRRGGBB BGRA table.
// ============================================================================
_gif_read_palette:
    mov w3, #0
_gif_read_palette.loop:
    cmp w3, w1
    b.hs _gif_read_palette.done
    ldrb w8, [x0]    // R
    lsl w8, w8, #16
    ldrb w4, [x0, #1]    // G
    lsl w4, w4, #8
    orr w8, w8, w4
    ldrb w4, [x0, #2]    // B
    orr w8, w8, w4
    orr w8, w8, #0xff000000
    str w8, [x2, x3, lsl #2]
    add x0, x0, #3
    add w3, w3, #1
    b _gif_read_palette.loop
_gif_read_palette.done:
    return

// ============================================================================
// Internal: _gif_lzw_decode(rdi=src_ptr, rsi=src_end, rdx=min_code_size,
//                           rcx=dst_idx_buf, r8=dst_cap, r9=scratch_ptr)
//   -> rax = new src_ptr after 0x00 sub-block terminator (or 0 on err)
// Variable-width LSB-first GIF LZW decoder (4096-entry dictionary).
// ============================================================================
_gif_lzw_decode:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88    // 6 pushes + ret + 88 = 144 (16-byte aligned!)

// Locals:
// [rbp-48] = src_end
// [rbp-56] = dst_buf
// [rbp-64] = dst_cap
// [rbp-72] = dst_pos
// [rbp-80] = scratch
// [rbp-84] = min_code_size
// [rbp-88] = clear_code
// [rbp-92] = eoi_code
// [rbp-96] = code_size
// [rbp-100]= next_code
// [rbp-104]= old_code
// [rbp-108]= first_char
// [rbp-112]= sub_rem (bytes remaining in current sub-block)
// [rbp-116]= sub_eof (1 if 0-length terminator reached)
// [rbp-120]= bit_buf (u64)
// [rbp-124]= bit_cnt (u32)
    str x1, [x20, #-48]
    str x3, [x20, #-56]
    str x4, [x20, #-64]
    str xzr, [x20, #-72]
    str x5, [x20, #-80]
    str w2, [x20, #-84]

    mov x21, x0    // src_ptr (advances through sub-blocks)

    mov w3, w2
    mov w8, #1
    lsl w8, w8, w3    // clear_code = 1 << min_code_size
    str w8, [x20, #-88]
    add w2, w8, #1    // eoi_code
    str w2, [x20, #-92]
    add w2, w2, #1    // next_code = eoi_code + 1
    str w2, [x20, #-100]
    ldr w8, [x20, #-84]
    add w8, w8, #1    // code_size = min_code_size + 1
    str w8, [x20, #-96]
    mov w14, #-1    // old_code = -1
    str w14, [x20, #-104]
    str wzr, [x20, #-108]    // first_char = 0
    str wzr, [x20, #-112]    // sub_rem = 0
    str wzr, [x20, #-116]    // sub_eof = 0
    str xzr, [x20, #-120]    // bit_buf = 0
    str wzr, [x20, #-124]    // bit_cnt = 0

// Initialize base dictionary suffix[0..clear_code-1] = i
    mov x19, x5
    mov w3, #0
    ldr w2, [x20, #-88]
_gif_lzw_decode.init_dict:
    cmp w3, w2
    b.hs _gif_lzw_decode.code_loop
    add x16, x19, x3    // mov [rbx + GSCR_SUFFIX + rcx], cl
    add x16, x16, #8192
    strb w3, [x16, #0]
    strh wzr, [x19, x3, lsl #1]    // mov word [rbx + GSCR_PREFIX + rcx * 2], 0
    add w3, w3, #1
    b _gif_lzw_decode.init_dict

_gif_lzw_decode.code_loop:
// Refill bit_buf until bit_cnt >= code_size
    ldr x22, [x20, #-120]    // bit_buf
    ldr w23, [x20, #-124]    // bit_cnt
_gif_lzw_decode.refill:
    ldr w15, [x20, #-96]
    cmp w23, w15
    b.ge _gif_lzw_decode.have_bits
    ldr w14, [x20, #-112]
    cmp w14, #0
    b.gt _gif_lzw_decode.read_byte
    ldr w14, [x20, #-116]
    cbnz w14, _gif_lzw_decode.skip_rest
    ldr x15, [x20, #-48]
    cmp x21, x15
    b.hs _gif_lzw_decode.skip_rest
    ldrb w8, [x21]
    add x21, x21, #1
    cbnz w8, _gif_lzw_decode.new_sub
    mov w14, #1
    str w14, [x20, #-116]
    b _gif_lzw_decode.skip_rest
_gif_lzw_decode.new_sub:
    str w8, [x20, #-112]
_gif_lzw_decode.read_byte:
    ldr x15, [x20, #-48]
    cmp x21, x15
    b.hs _gif_lzw_decode.skip_rest
    ldrb w8, [x21]
    add x21, x21, #1
    ldr w14, [x20, #-112]
    sub w14, w14, #1
    str w14, [x20, #-112]
    mov w3, w23
    lsl x8, x8, x3
    orr x22, x22, x8
    add w23, w23, #8
    b _gif_lzw_decode.refill

_gif_lzw_decode.have_bits:
    ldr w3, [x20, #-96]    // code_size
    mov w8, #1
    lsl w8, w8, w3
    sub w8, w8, #1    // mask = (1 << code_size) - 1
    and w8, w8, w22    // code
    lsr x22, x22, x3
    sub w23, w23, w3
    str x22, [x20, #-120]
    str w23, [x20, #-124]

// Handle Clear Code
    ldr w15, [x20, #-88]
    cmp w8, w15
    b.ne _gif_lzw_decode.chk_eoi
    ldr w3, [x20, #-84]
    add w3, w3, #1
    str w3, [x20, #-96]    // code_size = min_code_size + 1
    ldr w3, [x20, #-92]
    add w3, w3, #1
    str w3, [x20, #-100]    // next_code = eoi_code + 1
    mov w14, #-1    // old_code = -1
    str w14, [x20, #-104]
    b _gif_lzw_decode.code_loop

_gif_lzw_decode.chk_eoi:
    ldr w15, [x20, #-92]
    cmp w8, w15
    b.eq _gif_lzw_decode.skip_rest

// First code after Clear
    ldr w14, [x20, #-104]
    cmn w14, #1
    b.ne _gif_lzw_decode.normal_code
    ldr w15, [x20, #-88]
    cmp w8, w15
    b.hs _gif_lzw_decode.skip_rest
    str w8, [x20, #-104]
    str w8, [x20, #-108]
    ldr x4, [x20, #-72]
    ldr x15, [x20, #-64]
    cmp x4, x15
    b.hs _gif_lzw_decode.code_loop
    ldr x5, [x20, #-56]
    strb w8, [x5, x4]
    ldr x14, [x20, #-72]
    add x14, x14, #1
    str x14, [x20, #-72]
    b _gif_lzw_decode.code_loop

_gif_lzw_decode.normal_code:
    mov w24, w8    // in_code
    mov w23, #0    // stack_sp = 0
    mov w3, w8    // cur = code

    ldr w15, [x20, #-100]
    cmp w8, w15
    b.lo _gif_lzw_decode.walk_dict
    b.hi _gif_lzw_decode.skip_rest    // invalid code -> stop frame cleanly
// Special KwKwK case: code == next_code
    ldrb w14, [x20, #-108]
    bfi x2, x14, #0, #8
    add x16, x19, #12288    // mov [rbx + GSCR_STACK], dl
    strb w2, [x16, #0]
    mov w23, #1
    ldr w3, [x20, #-104]    // cur = old_code

_gif_lzw_decode.walk_dict:
    ldr w2, [x20, #-88]    // clear_code
_gif_lzw_decode.wd_loop:
    cmp w3, w2
    b.lo _gif_lzw_decode.wd_base
    cmp w23, #4095
    b.hs _gif_lzw_decode.wd_base
    add x16, x19, x3    // mov al, [rbx + GSCR_SUFFIX + rcx]
    add x16, x16, #8192
    ldrb w14, [x16, #0]
    bfi x8, x14, #0, #8
    add x16, x19, x23    // mov [rbx + GSCR_STACK + r14], al
    add x16, x16, #12288
    strb w8, [x16, #0]
    add w23, w23, #1
    ldrh w3, [x19, x3, lsl #1]    // movzx ecx, word [rbx + GSCR_PREFIX + rcx * 2]
    b _gif_lzw_decode.wd_loop

_gif_lzw_decode.wd_base:
    str w3, [x20, #-108]    // first_char = base symbol
    add x16, x19, x23    // mov [rbx + GSCR_STACK + r14], cl
    add x16, x16, #12288
    strb w3, [x16, #0]
    add w23, w23, #1

// Pop stack[] to dst_buf
    ldr x4, [x20, #-72]
    ldr x5, [x20, #-64]
    ldr x9, [x20, #-56]
_gif_lzw_decode.pop_loop:
    cbz w23, _gif_lzw_decode.pop_done
    sub w23, w23, #1
    cmp x4, x5
    b.hs _gif_lzw_decode.pop_loop
    add x16, x19, x23    // mov al, [rbx + GSCR_STACK + r14]
    add x16, x16, #12288
    ldrb w14, [x16, #0]
    bfi x8, x14, #0, #8
    strb w8, [x9, x4]
    add x4, x4, #1
    b _gif_lzw_decode.pop_loop
_gif_lzw_decode.pop_done:
    str x4, [x20, #-72]

// Add (old_code, first_char) to dictionary if next_code < 4096
    ldr w8, [x20, #-100]
    cmp w8, #4096
    b.hs _gif_lzw_decode.upd_old
    ldr w3, [x20, #-104]
    strh w3, [x19, x8, lsl #1]    // mov [rbx + GSCR_PREFIX + rax * 2], cx
    ldrb w14, [x20, #-108]
    bfi x3, x14, #0, #8
    add x16, x19, x8    // mov [rbx + GSCR_SUFFIX + rax], cl
    add x16, x16, #8192
    strb w3, [x16, #0]
    add w8, w8, #1
    str w8, [x20, #-100]
// Increase code_size if next_code == (1 << code_size) && code_size < 12
    ldr w3, [x20, #-96]
    cmp w3, #12
    b.ge _gif_lzw_decode.upd_old
    mov w2, #1
    lsl w2, w2, w3
    cmp w8, w2
    b.ne _gif_lzw_decode.upd_old
    add w3, w3, #1
    str w3, [x20, #-96]

_gif_lzw_decode.upd_old:
    str w24, [x20, #-104]    // old_code = in_code
    b _gif_lzw_decode.code_loop

_gif_lzw_decode.skip_rest:
// Drain remainder of current sub-block and any trailing sub-blocks until 0x00
    ldr w8, [x20, #-112]
    add x21, x21, x8
    ldr x15, [x20, #-48]
    cmp x21, x15
    b.ls _gif_lzw_decode.sr_chk
    ldr x21, [x20, #-48]
    b _gif_lzw_decode.done
_gif_lzw_decode.sr_chk:
    ldr w14, [x20, #-116]
    cbnz w14, _gif_lzw_decode.done
_gif_lzw_decode.sr_loop:
    ldr x15, [x20, #-48]
    cmp x21, x15
    b.hs _gif_lzw_decode.done
    ldrb w8, [x21]
    add x21, x21, #1
    cbz w8, _gif_lzw_decode.done
    add x21, x21, x8
    b _gif_lzw_decode.sr_loop

_gif_lzw_decode.done:
    mov x8, x21
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// gif_decode(rdi=data_ptr, rsi=data_len, rdx=img_asset_ptr, ecx=img_slot_idx)
//   -> rax = 0 ok, -1 err
// ============================================================================
gif_decode:
    cbz x0, gif_decode.err_early
    cmp x1, #14
    b.lo gif_decode.err_early
    cbz x2, gif_decode.err_early

// Verify "GIF87a" or "GIF89a"
    ldr w14, [x0]
    movz w13, #0x4947
    movk w13, #0x3846, lsl #16
    cmp w14, w13
    b.ne gif_decode.err_early
    ldrh w14, [x0, #4]
    bfi x8, x14, #0, #16
    and w14, w8, #0xffff
    mov w13, #24889
    cmp w14, w13
    b.eq gif_decode.sig_ok
    and w14, w8, #0xffff
    mov w13, #24887
    cmp w14, w13
    b.ne gif_decode.err_early
gif_decode.sig_ok:

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #344    // 6 pushes + ret + 344 = 400 (16-byte aligned!)

// Locals:
// [rbp-48]  = img_asset_ptr
// [rbp-52]  = img_slot_idx
// [rbp-56]  = ls_w
// [rbp-60]  = ls_h
// [rbp-64]  = has_gct
// [rbp-72]  = frame_bytes (ls_w * ls_h * 4)
// [rbp-80]  = frame_alloc (page-aligned frame_bytes)
// [rbp-88]  = scratch_ptr
// [rbp-96]  = canvas_ptr
// [rbp-104] = prev_canvas_ptr
// [rbp-112] = frame0_ptr (dest for img_asset)
// [rbp-120] = multi_ptr (allocated on frame 2+)
// [rbp-128] = multi_alloc
// [rbp-132] = max_multi_frames
// [rbp-136] = frame_count
// [rbp-140] = gce_delay_ms
// [rbp-144] = gce_disposal
// [rbp-148] = gce_has_trans
// [rbp-152] = gce_trans_idx
// [rbp-156] = img_left
// [rbp-160] = img_top
// [rbp-164] = img_w
// [rbp-168] = img_h
// [rbp-172] = img_interlaced
// [rbp-184] = active_pal_ptr
// [rbp-192] = idx_buf_ptr
// [rbp-200] = idx_buf_alloc
// [rbp-328..rbp-201] = delays[32] (128 bytes)

    str x2, [x20, #-48]
    str w3, [x20, #-52]
    mov w8, #0
    str x8, [x20, #-88]
    str x8, [x20, #-96]
    str x8, [x20, #-104]
    str x8, [x20, #-112]
    str x8, [x20, #-120]
    str x8, [x20, #-128]
    str x8, [x20, #-192]
    str x8, [x20, #-200]
    str wzr, [x20, #-136]    // frame_count = 0
    mov w14, #100    // default delay 100ms
    str w14, [x20, #-140]
    str wzr, [x20, #-144]    // disposal = 0
    str wzr, [x20, #-148]    // has_trans = 0
    str wzr, [x20, #-152]    // trans_idx = 0

    mov x21, x0    // cur_ptr
    add x22, x0, x1    // data_end

// Parse Logical Screen Descriptor (offset 6..12)
    ldrh w8, [x21, #6]
    str w8, [x20, #-56]    // ls_w
    ldrh w3, [x21, #8]
    str w3, [x20, #-60]    // ls_h
    cbz w8, gif_decode.fail
    cbz w3, gif_decode.fail
    cmp w8, #4096    // cmp eax, GIF_MAX_DIM
    b.hi gif_decode.fail
    cmp w3, #4096    // cmp ecx, GIF_MAX_DIM
    b.hi gif_decode.fail

    mul x8, x3, x8
    lsl x8, x8, #2    // frame_bytes = w * h * 4
    str x8, [x20, #-72]
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x20, #-80]    // frame_alloc

// Allocate scratch, canvas, prev_canvas, frame0
    mov w0, #24576    // mov rdi, GIF_LZW_SCRATCH
    call mem_alloc_pages
    cbz x8, gif_decode.fail
    str x8, [x20, #-88]

    ldr x0, [x20, #-80]
    call mem_alloc_pages
    cbz x8, gif_decode.fail
    str x8, [x20, #-96]    // canvas (zeroed = transparent)

    ldr x0, [x20, #-80]
    call mem_alloc_pages
    cbz x8, gif_decode.fail
    str x8, [x20, #-104]    // prev_canvas

    ldr x0, [x20, #-80]
    call mem_alloc_pages
    cbz x8, gif_decode.fail
    str x8, [x20, #-112]    // frame0_ptr

// Parse Global Color Table if present
    ldrb w8, [x21, #10]    // packed
    add x21, x21, #13    // past header + LSD
    str wzr, [x20, #-64]
    tst w8, #0x80
    b.eq gif_decode.block_loop
    and w8, w8, #0x7
    mov w3, w8
    add w3, w3, #1
    mov w1, #1
    lsl w1, w1, w3    // num_gct = 1 << ((packed & 7) + 1)
    add x2, x1, x1, lsl #1    // gct_bytes = num_gct * 3
    add x8, x21, x2
    cmp x8, x22
    b.hi gif_decode.fail
    mov x0, x21
    ldr x19, [x20, #-88]
    add x2, x19, #16384    // lea rdx, [rbx + GSCR_GCT]
    str x1, [x28, #-8]!
    call _gif_read_palette
    ldr x1, [x28], #8
    add x8, x1, x1, lsl #1
    add x21, x21, x8
    mov w14, #1
    str w14, [x20, #-64]

// ========================================================================
// Main GIF Block Loop
// ========================================================================
gif_decode.block_loop:
    cmp x21, x22
    b.hs gif_decode.finish_decode
    ldrb w8, [x21]
    add x21, x21, #1
    and w14, w8, #0xff    // Trailer
    cmp w14, #59
    b.eq gif_decode.finish_decode
    and w14, w8, #0xff    // Extension
    cmp w14, #33
    b.eq gif_decode.handle_ext
    and w14, w8, #0xff    // Image Descriptor
    cmp w14, #44
    b.eq gif_decode.handle_img
// Skip unexpected padding / 0x00 bytes
    b gif_decode.block_loop

gif_decode.handle_ext:
    cmp x21, x22
    b.hs gif_decode.finish_decode
    ldrb w8, [x21]    // ext label
    add x21, x21, #1
    and w14, w8, #0xff    // Graphic Control Extension
    cmp w14, #249
    b.ne gif_decode.skip_subblocks
    cmp x21, x22
    b.hs gif_decode.finish_decode
    ldrb w3, [x21]    // block size
    add x21, x21, #1
    cmp w3, #4
    b.lo gif_decode.skip_subblocks
    add x8, x21, x3
    cmp x8, x22
    b.hi gif_decode.finish_decode

    ldrb w2, [x21]    // packed
    mov w8, w2
    lsr w8, w8, #2
    and w8, w8, #0x7
    str w8, [x20, #-144]    // disposal
    and w2, w2, #0x1
    str w2, [x20, #-148]    // has_trans
    ldrh w8, [x21, #1]    // delay in centiseconds
    mov w13, #10    // -> milliseconds
    mul w8, w8, w13
    cbnz w8, gif_decode.gce_d_ok
    mov w8, #100
gif_decode.gce_d_ok:
    str w8, [x20, #-140]
    ldrb w8, [x21, #3]
    str w8, [x20, #-152]    // trans_idx
    add x21, x21, x3
// Fall through to skip terminating 0x00 sub-block

gif_decode.skip_subblocks:
    cmp x21, x22
    b.hs gif_decode.finish_decode
    ldrb w8, [x21]
    add x21, x21, #1
    cbz w8, gif_decode.block_loop
    add x21, x21, x8
    b gif_decode.skip_subblocks

// ========================================================================
// Image Descriptor (0x2C)
// ========================================================================
gif_decode.handle_img:
    add x8, x21, #10    // 9-byte descriptor + 1-byte LZW min code size
    cmp x8, x22
    b.hi gif_decode.finish_decode

    ldrh w8, [x21]
    str w8, [x20, #-156]    // img_left
    ldrh w8, [x21, #2]
    str w8, [x20, #-160]    // img_top
    ldrh w8, [x21, #4]
    str w8, [x20, #-164]    // img_w
    ldrh w8, [x21, #6]
    str w8, [x20, #-168]    // img_h
    ldrb w8, [x21, #8]    // img_packed
    add x21, x21, #9

    mov w3, w8
    lsr w3, w3, #6
    and w3, w3, #0x1
    str w3, [x20, #-172]    // interlaced

// Select LCT or GCT
    ldr x19, [x20, #-88]
    add x2, x19, #16384    // lea rdx, [rbx + GSCR_GCT]
    str x2, [x20, #-184]
    tst w8, #0x80
    b.eq gif_decode.img_lzw_size
    and w8, w8, #0x7
    mov w3, w8
    add w3, w3, #1
    mov w1, #1
    lsl w1, w1, w3    // num_lct
    add x2, x1, x1, lsl #1
    add x8, x21, x2
    cmp x8, x22
    b.hi gif_decode.finish_decode
    mov x0, x21
    add x2, x19, #16384    // lea rdx, [rbx + GSCR_LCT]
    add x2, x2, #1024
    str x2, [x20, #-184]
    str x1, [x28, #-8]!
    call _gif_read_palette
    ldr x1, [x28], #8
    add x8, x1, x1, lsl #1
    add x21, x21, x8

gif_decode.img_lzw_size:
    cmp x21, x22
    b.hs gif_decode.finish_decode
    ldrb w2, [x21]    // lzw_min_code_size
    add x21, x21, #1
    cmp w2, #2
    b.lo gif_decode.finish_decode
    cmp w2, #8
    b.hi gif_decode.finish_decode

// Allocate decoded index buffer for img_w * img_h
    ldr w8, [x20, #-164]
    ldr w14, [x20, #-168]
    mul w8, w14, w8
    cbz x8, gif_decode.skip_subblocks
    mov x23, x8    // img_npix
    mov x0, x8
    add x0, x0, #4095
    and x0, x0, #0xfffffffffffff000
    str x0, [x20, #-200]
    str x2, [x28, #-8]!
    call mem_alloc_pages
    ldr x2, [x28], #8
    cbz x8, gif_decode.fail
    str x8, [x20, #-192]

// Decode LZW stream into idx_buf
    mov x0, x21
    mov x1, x22
// edx = min_code_size
    mov x3, x8    // dst_idx_buf
    mov x4, x23    // dst_cap
    ldr x5, [x20, #-88]    // scratch
    call _gif_lzw_decode
    mov x21, x8    // advance past image sub-blocks

// If disposal == 3 (restore to previous), save canvas -> prev_canvas
    ldr w14, [x20, #-144]
    cmp w14, #3
    b.ne gif_decode.composite
    ldr x0, [x20, #-104]
    ldr x1, [x20, #-96]
    ldr x2, [x20, #-72]
    call mem_copy

// Composite decoded indices onto canvas (handling interlace + transparency)
gif_decode.composite:
    ldr x19, [x20, #-192]    // src_idx_ptr
    ldr x23, [x20, #-184]    // palette_ptr
    ldr x24, [x20, #-96]    // canvas_ptr

    ldr w14, [x20, #-172]
    cbnz w14, gif_decode.comp_interlaced

// Non-interlaced row loop
    mov w4, #0    // iy = 0..img_h-1
gif_decode.ni_y:
    ldr w15, [x20, #-168]
    cmp w4, w15
    b.ge gif_decode.comp_done
    ldr w8, [x20, #-160]
    add w8, w8, w4    // cy = img_top + iy
    ldr w15, [x20, #-60]
    cmp w8, w15
    b.hs gif_decode.ni_y_skip
    ldr w14, [x20, #-56]
    mul w8, w14, w8
    add x5, x24, x8, lsl #2    // dst_row = canvas + cy * ls_w * 4
    mov w9, #0    // ix = 0..img_w-1
gif_decode.ni_x:
    ldr w15, [x20, #-164]
    cmp w9, w15
    b.ge gif_decode.ni_y_next
    ldrb w8, [x19]
    add x19, x19, #1
    ldr w14, [x20, #-148]
    cbz w14, gif_decode.ni_plot
    ldr w15, [x20, #-152]
    cmp w8, w15
    b.eq gif_decode.ni_x_next
gif_decode.ni_plot:
    ldr w3, [x20, #-156]
    add w3, w3, w9    // cx = img_left + ix
    ldr w15, [x20, #-56]
    cmp w3, w15
    b.hs gif_decode.ni_x_next
    ldr w2, [x23, x8, lsl #2]
    str w2, [x5, x3, lsl #2]
gif_decode.ni_x_next:
    add w9, w9, #1
    b gif_decode.ni_x
gif_decode.ni_y_skip:
    ldr w8, [x20, #-164]
    add x19, x19, x8
gif_decode.ni_y_next:
    add w4, w4, #1
    b gif_decode.ni_y

gif_decode.comp_interlaced:
    mov w10, #0    // pass = 0..3
gif_decode.il_pass:
    cmp w10, #4
    b.ge gif_decode.comp_done
    adrp x8, gif_interlace_start
    add x8, x8, :lo12:gif_interlace_start
    ldr w4, [x8, x10, lsl #2]    // iy = start[pass]
gif_decode.il_y:
    ldr w15, [x20, #-168]
    cmp w4, w15
    b.ge gif_decode.il_next_pass
    ldr w8, [x20, #-160]
    add w8, w8, w4    // cy
    ldr w15, [x20, #-60]
    cmp w8, w15
    b.hs gif_decode.il_y_skip
    ldr w14, [x20, #-56]
    mul w8, w14, w8
    add x5, x24, x8, lsl #2
    mov w9, #0
gif_decode.il_x:
    ldr w15, [x20, #-164]
    cmp w9, w15
    b.ge gif_decode.il_y_next
    ldrb w8, [x19]
    add x19, x19, #1
    ldr w14, [x20, #-148]
    cbz w14, gif_decode.il_plot
    ldr w15, [x20, #-152]
    cmp w8, w15
    b.eq gif_decode.il_x_next
gif_decode.il_plot:
    ldr w3, [x20, #-156]
    add w3, w3, w9
    ldr w15, [x20, #-56]
    cmp w3, w15
    b.hs gif_decode.il_x_next
    ldr w2, [x23, x8, lsl #2]
    str w2, [x5, x3, lsl #2]
gif_decode.il_x_next:
    add w9, w9, #1
    b gif_decode.il_x
gif_decode.il_y_skip:
    ldr w8, [x20, #-164]
    add x19, x19, x8
gif_decode.il_y_next:
    adrp x8, gif_interlace_step
    add x8, x8, :lo12:gif_interlace_step
    ldr w15, [x8, x10, lsl #2]
    add w4, w4, w15
    b gif_decode.il_y
gif_decode.il_next_pass:
    add w10, w10, #1
    b gif_decode.il_pass

gif_decode.comp_done:
// Free temporary idx_buf
    ldr x0, [x20, #-192]
    ldr x1, [x20, #-200]
    call mem_free_pages
    str xzr, [x20, #-192]

// Snapshot canvas into frame slot (up to GIF_MAX_FRAMES)
    ldr w8, [x20, #-136]    // frame_idx
    cmp w8, #32    // cmp eax, GIF_MAX_FRAMES
    b.ge gif_decode.apply_disposal

// Record delay for this frame
    ldr w3, [x20, #-140]
    add x16, x20, x8, lsl #2
    sub x16, x16, #328
    str w3, [x16]

    cbnz w8, gif_decode.store_multi_frame

// Frame 0 -> copy into frame0_ptr
    ldr x0, [x20, #-112]
    ldr x1, [x20, #-96]
    ldr x2, [x20, #-72]
    call mem_copy
    ldr w14, [x20, #-136]
    add w14, w14, #1
    str w14, [x20, #-136]
    b gif_decode.apply_disposal

gif_decode.store_multi_frame:
// Lazily allocate multi-frame buffer on frame 1
    ldr x14, [x20, #-120]
    cbnz x14, gif_decode.copy_to_multi
// Compute max_multi_frames = clamp(32MB / frame_bytes, 2, 32)
    mov w8, #0x2000000
    mov w2, #0
    ldr x15, [x20, #-72]
    udiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    cmp x8, #2
    b.lo gif_decode.apply_disposal    // single huge frame -> skip multi-frame anim
    cmp x8, #32    // cmp rax, GIF_MAX_FRAMES
    b.ls gif_decode.mm_ok
    mov w8, #32    // mov eax, GIF_MAX_FRAMES
gif_decode.mm_ok:
    str w8, [x20, #-132]    // max_multi_frames
    ldr x14, [x20, #-72]
    mul x8, x14, x8
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x20, #-128]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, gif_decode.apply_disposal
    str x8, [x20, #-120]
// Copy frame 0 into multi[0]
    mov x0, x8
    ldr x1, [x20, #-112]
    ldr x2, [x20, #-72]
    call mem_copy

gif_decode.copy_to_multi:
    ldr w8, [x20, #-136]
    ldr w15, [x20, #-132]
    cmp w8, w15
    b.ge gif_decode.apply_disposal
    sxtw x0, w8
    ldr x14, [x20, #-72]
    mul x0, x14, x0
    ldr x15, [x20, #-120]
    add x0, x0, x15
    ldr x1, [x20, #-96]
    ldr x2, [x20, #-72]
    call mem_copy
    ldr w14, [x20, #-136]
    add w14, w14, #1
    str w14, [x20, #-136]

gif_decode.apply_disposal:
    ldr w8, [x20, #-144]
    cmp w8, #2
    b.eq gif_decode.disp_bg
    cmp w8, #3
    b.eq gif_decode.disp_prev
    b gif_decode.reset_gce

gif_decode.disp_bg:
// Clear rect (img_left, img_top, img_w, img_h) on canvas to transparent 0
    mov w4, #0
gif_decode.db_y:
    ldr w15, [x20, #-168]
    cmp w4, w15
    b.ge gif_decode.reset_gce
    ldr w8, [x20, #-160]
    add w8, w8, w4
    ldr w15, [x20, #-60]
    cmp w8, w15
    b.hs gif_decode.db_yn
    ldr w14, [x20, #-56]
    mul w8, w14, w8
    ldr x5, [x20, #-96]
    add x5, x5, x8, lsl #2
    mov w9, #0
gif_decode.db_x:
    ldr w15, [x20, #-164]
    cmp w9, w15
    b.ge gif_decode.db_yn
    ldr w3, [x20, #-156]
    add w3, w3, w9
    ldr w15, [x20, #-56]
    cmp w3, w15
    b.hs gif_decode.db_xn
    str wzr, [x5, x3, lsl #2]
gif_decode.db_xn:
    add w9, w9, #1
    b gif_decode.db_x
gif_decode.db_yn:
    add w4, w4, #1
    b gif_decode.db_y

gif_decode.disp_prev:
    ldr x0, [x20, #-96]
    ldr x1, [x20, #-104]
    ldr x2, [x20, #-72]
    call mem_copy

gif_decode.reset_gce:
    mov w14, #100
    str w14, [x20, #-140]
    str wzr, [x20, #-144]
    str wzr, [x20, #-148]
    str wzr, [x20, #-152]
    b gif_decode.block_loop

// ========================================================================
// Finalize GIF Decode
// ========================================================================
gif_decode.finish_decode:
    ldr w14, [x20, #-136]
    cbz w14, gif_decode.fail

// Populate img_asset_ptr with frame 0 immediately
    ldr x4, [x20, #-48]
    ldr x8, [x20, #-112]
    str x8, [x4]    // mov [r8 + IMG_PIXELS], rax
    ldr x8, [x20, #-80]
    str x8, [x4, #8]    // mov [r8 + IMG_ALLOC_SIZE], rax
    ldr w8, [x20, #-56]
    str w8, [x4, #16]    // mov [r8 + IMG_WIDTH], eax
    ldr w8, [x20, #-60]
    str w8, [x4, #20]    // mov [r8 + IMG_HEIGHT], eax
    mov w14, #1    // mov dword [r8 + IMG_VALID], 1
    str w14, [x4, #36]
    str xzr, [x20, #-112]    // ownership transferred to img_asset_ptr

// If multi-frame (>= 2) and img_slot_idx >= 0, register animation slot
    ldr w14, [x20, #-136]
    cmp w14, #2
    b.lt gif_decode.free_tmp_ok
    ldr x14, [x20, #-120]
    cbz x14, gif_decode.free_tmp_ok
    ldr w14, [x20, #-52]
    cmp w14, #0
    b.lt gif_decode.free_multi_ok

// Find free animation slot
    adrp x19, g_gif_anims
    add x19, x19, :lo12:g_gif_anims
    mov w3, #0
gif_decode.find_slot:
    cmp w3, #8    // cmp ecx, GIF_MAX_ANIMS
    b.hs gif_decode.free_multi_ok
    // cmp dword [rbx + GANIM_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, gif_decode.got_slot
    add x19, x19, #192    // add rbx, GANIM_SIZE
    add w3, w3, #1
    b gif_decode.find_slot

gif_decode.got_slot:
    mov w14, #1    // mov dword [rbx + GANIM_ACTIVE], 1
    str w14, [x19]
    ldr w8, [x20, #-52]
    str w8, [x19, #4]    // mov [rbx + GANIM_IMG_SLOT], eax
    ldr w8, [x20, #-56]
    str w8, [x19, #8]    // mov [rbx + GANIM_WIDTH], eax
    ldr w8, [x20, #-60]
    str w8, [x19, #12]    // mov [rbx + GANIM_HEIGHT], eax
    ldr w8, [x20, #-136]
    str w8, [x19, #16]    // mov [rbx + GANIM_FRAME_CNT], eax
    str wzr, [x19, #20]    // mov dword [rbx + GANIM_CUR_FRAME], 0
    str xzr, [x19, #24]    // mov qword [rbx + GANIM_LAST_MS], 0
    ldr x8, [x20, #-120]
    str x8, [x19, #32]    // mov [rbx + GANIM_FRAMES_PTR], rax
    ldr x8, [x20, #-128]
    str x8, [x19, #40]    // mov [rbx + GANIM_ALLOC_SIZE], rax
    ldr x8, [x20, #-72]
    str x8, [x19, #48]    // mov [rbx + GANIM_FRAME_BYTES], rax
    add x0, x19, #56    // lea rdi, [rbx + GANIM_DELAYS]
    sub x1, x20, #328
    mov w2, #128
    call mem_copy
    str xzr, [x20, #-120]    // ownership transferred to g_gif_anims
    b gif_decode.free_tmp_ok

gif_decode.free_multi_ok:
    ldr x0, [x20, #-120]
    ldr x1, [x20, #-128]
    call mem_free_pages
    str xzr, [x20, #-120]

gif_decode.free_tmp_ok:
    ldr x0, [x20, #-88]
    mov w1, #24576    // mov esi, GIF_LZW_SCRATCH
    call mem_free_pages
    ldr x0, [x20, #-96]
    ldr x1, [x20, #-80]
    call mem_free_pages
    ldr x0, [x20, #-104]
    ldr x1, [x20, #-80]
    call mem_free_pages
    mov w8, #0
    b gif_decode.epilogue

gif_decode.fail:
    ldr x0, [x20, #-192]
    ldr x1, [x20, #-200]
    call mem_free_pages
    ldr x0, [x20, #-120]
    ldr x1, [x20, #-128]
    call mem_free_pages
    ldr x0, [x20, #-112]
    ldr x1, [x20, #-80]
    call mem_free_pages
    ldr x0, [x20, #-104]
    ldr x1, [x20, #-80]
    call mem_free_pages
    ldr x0, [x20, #-96]
    ldr x1, [x20, #-80]
    call mem_free_pages
    ldr x0, [x20, #-88]
    mov w1, #24576    // mov esi, GIF_LZW_SCRATCH
    call mem_free_pages
    mov x8, #-1

gif_decode.epilogue:
    add x28, x28, #344
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
gif_decode.err_early:
    mov x8, #-1
    return
