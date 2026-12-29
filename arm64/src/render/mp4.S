// Translated from src/render/mp4.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/mp4.asm - Pure x86-64 ISO-BMFF MP4 / fMP4 Demuxer & MediaSource (MSE) Engine
// Parses ftyp, moov, mvex/trex, trak/tkhd, mdia (mdhd, hdlr), minf, stbl (stsd/avcC/esds,
// stts, stsc, stsz, stco/co64, stss), moof (mfhd, traf/tfhd/tfdt/trun), mdat;
// decodes H.264/AVC Baseline+Main video frames + AAC-LC/PCM/ADPCM audio across
// 4 <video>/<audio> slots AND 8 MediaSource (MSE) slots.
// Zero C, zero libc, zero external libraries.

// ============================================================================
// Constants & Struct Layouts
// ============================================================================

// MP4Slot struct (256 bytes, shift by 8)

// Video sample index entry (24 bytes)

// Audio chunk index entry (24 bytes)

// Temporary TrakParse struct on stack (160 bytes)

// Big-endian FourCC constants

// ============================================================================
// MediaSource (MSE) Slot Struct (1024 bytes, shift by 10, up to 8 slots)
// ============================================================================

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_mp4_slots:
    .skip 1024
g_mse_slots:
    .skip 8192
g_mp4_cur_h264:
    .skip 4
g_mse_cur_h264:
    .skip 4

.section .rodata, "a", %progbits
.balign 4
mse_tok_vmp4:
    .ascii "video/mp4"
    .byte 0
mse_tok_amp4:
    .ascii "audio/mp4"
    .byte 0
mse_tok_avc1:
    .ascii "avc1"
    .byte 0
mse_tok_mp4a:
    .ascii "mp4a.40.2"
    .byte 0
mse_tok_webm:
    .ascii "video/webm"
    .byte 0
mse_tok_vp8:
    .ascii "vp8"
    .byte 0

.section .text, "ax", %progbits
.balign 16

.global mp4_is_mp4
.global mp4_decode
.global mp4_tick_videos
.global mp4_reset_videos
.global mp4_video_control
.global mp4_video_get_state
.global mse_create
.global mse_close
.global mse_reset_all
.global mse_is_type_supported
.global mse_append_buffer
.global mse_get_video_frame
.global mse_get_audio_pcm
.global mse_bind_node
.global mse_find_by_node

// ============================================================================
// Internal: mp4_read_box(rdi=ptr, rsi=end)
// -> rax = hdr_size (8 or 16, 0 on err), rdx = total_box_size, ecx = fourcc_be
// ============================================================================
mp4_read_box:
    add x8, x0, #8
    cmp x8, x1
    b.hi mp4_read_box.err
    ldr w2, [x0]
    rev w2, w2    // 32-bit size
    ldr w3, [x0, #4]
    rev w3, w3    // fourcc BE
    cbz w2, mp4_read_box.to_end
    cmp w2, #1
    b.eq mp4_read_box.ext64
    cmp w2, #8
    b.lo mp4_read_box.err
    mov w8, #8
    b mp4_read_box.bounds
mp4_read_box.to_end:
    mov x2, x1
    sub x2, x2, x0
    mov w8, #8
    b mp4_read_box.bounds
mp4_read_box.ext64:
    add x8, x0, #16
    cmp x8, x1
    b.hi mp4_read_box.err
    ldr x2, [x0, #8]
    rev x2, x2
    cmp x2, #16
    b.lo mp4_read_box.err
    mov w8, #16
mp4_read_box.bounds:
    mov x4, x1
    sub x4, x4, x0
    cmp x2, x4
    b.hi mp4_read_box.err
    return
mp4_read_box.err:
    mov w8, #0
    mov w2, #0
    mov w3, #0
    return

// ============================================================================
// mp4_is_mp4(rdi=data, rsi=len) -> rax (1 if ftyp box present, 0 otherwise)
// ============================================================================
mp4_is_mp4:
    cbz x0, mp4_is_mp4.no
    cmp x1, #12
    b.lo mp4_is_mp4.no
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    add x21, x0, x1
    mov w5, #0    // inspect up to 4 leading boxes
mp4_is_mp4.loop:
    cmp w5, #4
    b.hs mp4_is_mp4.not_found
    cmp x19, x21
    b.hs mp4_is_mp4.not_found
    mov x0, x19
    mov x1, x21
    call mp4_read_box
    cbz x8, mp4_is_mp4.not_found
    movz w13, #0x7970    // cmp ecx, FCC_FTYP
    movk w13, #0x6674, lsl #16
    cmp w3, w13
    b.eq mp4_is_mp4.found
    add x19, x19, x2
    add w5, w5, #1
    b mp4_is_mp4.loop
mp4_is_mp4.found:
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
mp4_is_mp4.not_found:
    ldp x21, x19, [x28], #16
mp4_is_mp4.no:
    mov w8, #0
    return

// ============================================================================
// Internal: mp4_free_slot(rdi=slot_ptr)
// Frees all buffers owned by a single slot and zeroes it.
// ============================================================================
mp4_free_slot:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x0, [x19, #72]    // mov rdi, [rbx + MS_DATA_PTR]
    ldr x1, [x19, #80]    // mov rsi, [rbx + MS_DATA_ALLOC]
    cbz x0, mp4_free_slot.f1
    call mem_free_pages
mp4_free_slot.f1:
    ldr x0, [x19, #112]    // mov rdi, [rbx + MS_VSAMPS_PTR]
    ldr x1, [x19, #120]    // mov rsi, [rbx + MS_VSAMPS_ALLOC]
    cbz x0, mp4_free_slot.f2
    call mem_free_pages
mp4_free_slot.f2:
    ldr x0, [x19, #128]    // mov rdi, [rbx + MS_ACHUNKS_PTR]
    ldr x1, [x19, #136]    // mov rsi, [rbx + MS_ACHUNKS_ALLOC]
    cbz x0, mp4_free_slot.f3
    call mem_free_pages
mp4_free_slot.f3:
    ldr x0, [x19, #168]    // mov rdi, [rbx + MS_PCM_BUF]
    ldr x1, [x19, #176]    // mov rsi, [rbx + MS_PCM_ALLOC]
    cbz x0, mp4_free_slot.clr
    call mem_free_pages
mp4_free_slot.clr:
    mov x0, x19
    mov w1, #256    // mov esi, MS_SIZE
    call mem_zero
    ldr x19, [x28], #8
    return

// ============================================================================
// mp4_reset_videos() -> void
// Releases all 4 slots and resets the H.264 decoder.
// ============================================================================
mp4_reset_videos:
    stp x21, x19, [x28, #-16]!
    adrp x19, g_mp4_slots
    add x19, x19, :lo12:g_mp4_slots
    mov w21, #0
mp4_reset_videos.loop:
    cmp w21, #4    // cmp r12d, MP4_MAX_SLOTS
    b.hs mp4_reset_videos.done
    mov x0, x19
    call mp4_free_slot
    add x19, x19, #256    // add rbx, MS_SIZE
    add w21, w21, #1
    b mp4_reset_videos.loop
mp4_reset_videos.done:
    mov w14, #-1
    adrp x16, g_mp4_cur_h264
    str w14, [x16, :lo12:g_mp4_cur_h264]
    mov w14, #-1
    adrp x16, g_mse_cur_h264
    str w14, [x16, :lo12:g_mse_cur_h264]
    call h264_reset
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: mp4_parse_stbl(rdi=tp, rsi=ptr, rdx=end)
// ============================================================================
mp4_parse_stbl:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
mp4_parse_stbl.loop:
    cmp x21, x22
    b.hs mp4_parse_stbl.done
    mov x0, x21
    mov x1, x22
    call mp4_read_box
    cbz x8, mp4_parse_stbl.done
    add x4, x21, x8    // payload ptr
    mov x5, x2
    sub x5, x5, x8    // payload len
    movz w13, #0x7364    // cmp ecx, FCC_STSD
    movk w13, #0x7374, lsl #16
    cmp w3, w13
    b.eq mp4_parse_stbl.b_stsd
    movz w13, #0x7473    // cmp ecx, FCC_STTS
    movk w13, #0x7374, lsl #16
    cmp w3, w13
    b.eq mp4_parse_stbl.b_stts
    movz w13, #0x7363    // cmp ecx, FCC_STSC
    movk w13, #0x7374, lsl #16
    cmp w3, w13
    b.eq mp4_parse_stbl.b_stsc
    movz w13, #0x737a    // cmp ecx, FCC_STSZ
    movk w13, #0x7374, lsl #16
    cmp w3, w13
    b.eq mp4_parse_stbl.b_stsz
    movz w13, #0x636f    // cmp ecx, FCC_STCO
    movk w13, #0x7374, lsl #16
    cmp w3, w13
    b.eq mp4_parse_stbl.b_stco
    movz w13, #0x3634    // cmp ecx, FCC_CO64
    movk w13, #0x636f, lsl #16
    cmp w3, w13
    b.eq mp4_parse_stbl.b_co64
    movz w13, #0x7373    // cmp ecx, FCC_STSS
    movk w13, #0x7374, lsl #16
    cmp w3, w13
    b.eq mp4_parse_stbl.b_stss
    b mp4_parse_stbl.next
mp4_parse_stbl.b_stsd:
    str x4, [x19, #16]    // mov [rbx + TP_STSD_PTR], r8
    str w5, [x19, #24]    // mov [rbx + TP_STSD_LEN], r9d
    b mp4_parse_stbl.next
mp4_parse_stbl.b_stts:
    str x4, [x19, #32]    // mov [rbx + TP_STTS_PTR], r8
    str w5, [x19, #40]    // mov [rbx + TP_STTS_LEN], r9d
    b mp4_parse_stbl.next
mp4_parse_stbl.b_stsc:
    str x4, [x19, #48]    // mov [rbx + TP_STSC_PTR], r8
    str w5, [x19, #56]    // mov [rbx + TP_STSC_LEN], r9d
    b mp4_parse_stbl.next
mp4_parse_stbl.b_stsz:
    str x4, [x19, #64]    // mov [rbx + TP_STSZ_PTR], r8
    str w5, [x19, #72]    // mov [rbx + TP_STSZ_LEN], r9d
    b mp4_parse_stbl.next
mp4_parse_stbl.b_stco:
    str x4, [x19, #80]    // mov [rbx + TP_STCO_PTR], r8
    str w5, [x19, #88]    // mov [rbx + TP_STCO_LEN], r9d
    b mp4_parse_stbl.next
mp4_parse_stbl.b_co64:
    str x4, [x19, #96]    // mov [rbx + TP_CO64_PTR], r8
    str w5, [x19, #104]    // mov [rbx + TP_CO64_LEN], r9d
    b mp4_parse_stbl.next
mp4_parse_stbl.b_stss:
    str x4, [x19, #112]    // mov [rbx + TP_STSS_PTR], r8
    str w5, [x19, #120]    // mov [rbx + TP_STSS_LEN], r9d
mp4_parse_stbl.next:
    add x21, x21, x2
    b mp4_parse_stbl.loop
mp4_parse_stbl.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: mp4_parse_mdia(rdi=tp, rsi=ptr, rdx=end)
// ============================================================================
mp4_parse_mdia:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
mp4_parse_mdia.loop:
    cmp x21, x22
    b.hs mp4_parse_mdia.done
    mov x0, x21
    mov x1, x22
    call mp4_read_box
    cbz x8, mp4_parse_mdia.done
    add x4, x21, x8
    mov x5, x2
    sub x5, x5, x8
    mov x23, x2    // save box_size
    movz w13, #0x6864    // cmp ecx, FCC_MDHD
    movk w13, #0x6d64, lsl #16
    cmp w3, w13
    b.eq mp4_parse_mdia.b_mdhd
    movz w13, #0x6c72    // cmp ecx, FCC_HDLR
    movk w13, #0x6864, lsl #16
    cmp w3, w13
    b.eq mp4_parse_mdia.b_hdlr
    movz w13, #0x6e66    // cmp ecx, FCC_MINF
    movk w13, #0x6d69, lsl #16
    cmp w3, w13
    b.eq mp4_parse_mdia.b_minf
    b mp4_parse_mdia.next

mp4_parse_mdia.b_mdhd:
    cmp x5, #24
    b.lo mp4_parse_mdia.next
    ldrb w8, [x4]    // version
    and w14, w8, #0xff
    cmp w14, #1
    b.eq mp4_parse_mdia.mdhd_v1
    ldr w8, [x4, #12]
    rev w8, w8
    str w8, [x19, #4]    // mov [rbx + TP_TIMESCALE], eax
    ldr w8, [x4, #16]
    rev w8, w8
    str x8, [x19, #8]    // mov [rbx + TP_DURATION], rax
    b mp4_parse_mdia.next
mp4_parse_mdia.mdhd_v1:
    cmp x5, #36
    b.lo mp4_parse_mdia.next
    ldr w8, [x4, #20]
    rev w8, w8
    str w8, [x19, #4]    // mov [rbx + TP_TIMESCALE], eax
    ldr x8, [x4, #24]
    rev x8, x8
    str x8, [x19, #8]    // mov [rbx + TP_DURATION], rax
    b mp4_parse_mdia.next

mp4_parse_mdia.b_hdlr:
    cmp x5, #12
    b.lo mp4_parse_mdia.next
    ldr w8, [x4, #8]
    rev w8, w8
    str w8, [x19]    // mov [rbx + TP_HANDLER], eax
    b mp4_parse_mdia.next

mp4_parse_mdia.b_minf:
// Scan minf children for stbl
    stp x22, x21, [x28, #-16]!
    mov x21, x4
    add x22, x4, x5
mp4_parse_mdia.minf_loop:
    cmp x21, x22
    b.hs mp4_parse_mdia.minf_done
    mov x0, x21
    mov x1, x22
    call mp4_read_box
    cbz x8, mp4_parse_mdia.minf_done
    movz w13, #0x626c    // cmp ecx, FCC_STBL
    movk w13, #0x7374, lsl #16
    cmp w3, w13
    b.ne mp4_parse_mdia.minf_next
    mov x0, x19
    add x1, x21, x8
    add x2, x21, x2
    str x2, [x28, #-8]!
    call mp4_parse_stbl
    ldr x2, [x28], #8
    b mp4_parse_mdia.minf_done
mp4_parse_mdia.minf_next:
    add x21, x21, x2
    b mp4_parse_mdia.minf_loop
mp4_parse_mdia.minf_done:
    ldp x22, x21, [x28], #16

mp4_parse_mdia.next:
    add x21, x21, x23
    b mp4_parse_mdia.loop
mp4_parse_mdia.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: mp4_get_chunk_off(rdi=tp, esi=chunk_0b) -> rax (offset or -1)
// ============================================================================
mp4_get_chunk_off:
    ldr x4, [x0, #80]    // mov r8, [rdi + TP_STCO_PTR]
    cbz x4, mp4_get_chunk_off.try_co64
    ldr w14, [x0, #88]    // cmp dword [rdi + TP_STCO_LEN], 8
    cmp w14, #8
    b.lo mp4_get_chunk_off.err
    ldr w8, [x4, #4]
    rev w8, w8
    cmp w1, w8
    b.hs mp4_get_chunk_off.err
    lsl w3, w1, #2
    add w3, w3, #8
    add w3, w3, #4
    ldr w15, [x0, #88]    // cmp ecx, [rdi + TP_STCO_LEN]
    cmp w3, w15
    b.hi mp4_get_chunk_off.err
    add x16, x4, x1, lsl #2
    ldr w8, [x16, #8]
    rev w8, w8
    return
mp4_get_chunk_off.try_co64:
    ldr x4, [x0, #96]    // mov r8, [rdi + TP_CO64_PTR]
    cbz x4, mp4_get_chunk_off.err
    ldr w14, [x0, #104]    // cmp dword [rdi + TP_CO64_LEN], 8
    cmp w14, #8
    b.lo mp4_get_chunk_off.err
    ldr w8, [x4, #4]
    rev w8, w8
    cmp w1, w8
    b.hs mp4_get_chunk_off.err
    lsl w3, w1, #3
    add w3, w3, #8
    add w3, w3, #8
    ldr w15, [x0, #104]    // cmp ecx, [rdi + TP_CO64_LEN]
    cmp w3, w15
    b.hi mp4_get_chunk_off.err
    add x16, x4, x1, lsl #3
    ldr x8, [x16, #8]
    rev x8, x8
    return
mp4_get_chunk_off.err:
    mov x8, #-1
    return

// ============================================================================
// Internal: mp4_get_chunk_cnt(rdi=tp) -> eax
// ============================================================================
mp4_get_chunk_cnt:
    ldr x4, [x0, #80]    // mov r8, [rdi + TP_STCO_PTR]
    cbz x4, mp4_get_chunk_cnt.c64
    ldr w14, [x0, #88]    // cmp dword [rdi + TP_STCO_LEN], 8
    cmp w14, #8
    b.lo mp4_get_chunk_cnt.ret0
    ldr w8, [x4, #4]
    rev w8, w8
    return
mp4_get_chunk_cnt.c64:
    ldr x4, [x0, #96]    // mov r8, [rdi + TP_CO64_PTR]
    cbz x4, mp4_get_chunk_cnt.ret0
    ldr w14, [x0, #104]    // cmp dword [rdi + TP_CO64_LEN], 8
    cmp w14, #8
    b.lo mp4_get_chunk_cnt.ret0
    ldr w8, [x4, #4]
    rev w8, w8
    return
mp4_get_chunk_cnt.ret0:
    mov w8, #0
    return

// ============================================================================
// Internal: mp4_build_video_track(rdi=slot, rsi=tp) -> rax (0 ok, -1 err)
// Extracts avcC from stsd and builds flat VSamp array in slot.
// ============================================================================
mp4_build_video_track:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
// [rsp+0]  = sample_count
// [rsp+4]  = chunk_count
// [rsp+8]  = stsc_cnt
// [rsp+16] = cur_dts (qword)
// [rsp+24] = timescale (d)

    mov x19, x0    // slot
    mov x21, x1    // tp

// 1. Parse stsd -> find avc1/avc3 -> find avcC
    ldr x4, [x21, #16]    // mov r8, [r12 + TP_STSD_PTR]
    cbz x4, mp4_build_video_track.fail
    ldr w5, [x21, #24]    // mov r9d, [r12 + TP_STSD_LEN]
    cmp w5, #16
    b.lo mp4_build_video_track.fail
    add x22, x4, #8    // first sample entry box
    add x23, x4, x5    // stsd end

    mov x0, x22
    mov x1, x23
    call mp4_read_box
    cbz x8, mp4_build_video_track.fail
    movz w13, #0x6331    // cmp ecx, FCC_AVC1
    movk w13, #0x6176, lsl #16
    cmp w3, w13
    b.eq mp4_build_video_track.avc_ent
    movz w13, #0x6333    // cmp ecx, FCC_AVC3
    movk w13, #0x6176, lsl #16
    cmp w3, w13
    b.ne mp4_build_video_track.fail
mp4_build_video_track.avc_ent:
// VisualSampleEntry has 86 bytes before child boxes (8B hdr + 78B fields)
    cmp x2, #94
    b.lo mp4_build_video_track.fail
// Save fallback width/height from VisualSampleEntry (+32, +34)
    ldrh w8, [x22, #32]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    str w8, [x19, #24]    // mov [rbx + MS_WIDTH], eax
    ldrh w8, [x22, #34]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    str w8, [x19, #28]    // mov [rbx + MS_HEIGHT], eax

    add x23, x22, x2    // entry end
    add x22, x22, #86    // first child box inside avc1
mp4_build_video_track.avcc_scan:
    cmp x22, x23
    b.hs mp4_build_video_track.fail
    mov x0, x22
    mov x1, x23
    call mp4_read_box
    cbz x8, mp4_build_video_track.fail
    movz w13, #0x6343    // cmp ecx, FCC_AVCC
    movk w13, #0x6176, lsl #16
    cmp w3, w13
    b.eq mp4_build_video_track.got_avcc
    add x22, x22, x2
    b mp4_build_video_track.avcc_scan

mp4_build_video_track.got_avcc:
    add x4, x22, x8
    sub x2, x2, x8
    str x4, [x19, #96]    // mov [rbx + MS_AVCC_PTR], r8
    str w2, [x19, #104]    // mov [rbx + MS_AVCC_LEN], edx

// 2. Parse stsz -> sample_count & allocate VSamp table
    ldr x4, [x21, #64]    // mov r8, [r12 + TP_STSZ_PTR]
    cbz x4, mp4_build_video_track.fail
    ldr w14, [x21, #72]    // cmp dword [r12 + TP_STSZ_LEN], 12
    cmp w14, #12
    b.lo mp4_build_video_track.fail
    ldr w23, [x4, #4]
    rev w23, w23    // uniform_size
    ldr w24, [x4, #8]
    rev w24, w24    // sample_count
    cbz w24, mp4_build_video_track.fail
    cmp w24, #65536    // cmp r15d, MP4_MAX_VSAMPS
    b.ls mp4_build_video_track.sc_ok
    mov w24, #0x10000    // mov r15d, MP4_MAX_VSAMPS
mp4_build_video_track.sc_ok:
    str w24, [x28]
    str w24, [x19, #36]    // mov [rbx + MS_FRAME_CNT], r15d

    mov x13, #24    // imul rax, r15, VS_STRIDE
    mul x8, x24, x13
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #120]    // mov [rbx + MS_VSAMPS_ALLOC], rax
    mov x0, x8
    call mem_alloc_pages
    cbz x8, mp4_build_video_track.fail
    str x8, [x19, #112]    // mov [rbx + MS_VSAMPS_PTR], rax
    mov x22, x8    // vsamps

// Populate sizes from stsz
    ldr x4, [x21, #64]    // mov r8, [r12 + TP_STSZ_PTR]
    ldr w5, [x21, #72]    // mov r9d, [r12 + TP_STSZ_LEN]
    mov w3, #0
mp4_build_video_track.sz_loop:
    cmp w3, w24
    b.hs mp4_build_video_track.do_stsc
    mov w8, w23
    cbnz w8, mp4_build_video_track.sz_store
    lsl w2, w3, #2
    add w2, w2, #16
    cmp w2, w5
    b.hi mp4_build_video_track.fail
    add x16, x4, x3, lsl #2
    ldr w8, [x16, #12]
    rev w8, w8
mp4_build_video_track.sz_store:
    mov x13, #24    // imul rdx, rcx, VS_STRIDE
    mul x2, x3, x13
    add x16, x22, x2    // mov [r13 + rdx + VS_SIZE], eax
    str w8, [x16, #8]
    add w3, w3, #1
    b mp4_build_video_track.sz_loop

mp4_build_video_track.do_stsc:
// 3. Resolve sample offsets via stsc + stco/co64
    mov x0, x21
    call mp4_get_chunk_cnt
    cbz w8, mp4_build_video_track.fail
    str w8, [x28, #4]    // chunk_cnt

    ldr x4, [x21, #48]    // mov r8, [r12 + TP_STSC_PTR]
    cbz x4, mp4_build_video_track.fail
    ldr w14, [x21, #56]    // cmp dword [r12 + TP_STSC_LEN], 8
    cmp w14, #8
    b.lo mp4_build_video_track.fail
    ldr w8, [x4, #4]
    rev w8, w8
    cbz w8, mp4_build_video_track.fail
    str w8, [x28, #8]    // stsc_cnt

    mov w23, #0    // stsc_idx = 0
    mov w24, #0    // sample_idx = 0
    mov w3, #0    // chunk_0b = 0
mp4_build_video_track.ch_loop:
    ldr w15, [x28, #4]
    cmp w3, w15
    b.hs mp4_build_video_track.do_stts
    ldr w15, [x28]
    cmp w24, w15
    b.hs mp4_build_video_track.do_stts

// Advance stsc_idx while stsc[idx+1].first_chunk <= chunk_0b + 1
    add w2, w3, #1    // chunk_1b
    ldr x4, [x21, #48]    // mov r8, [r12 + TP_STSC_PTR]
mp4_build_video_track.stsc_adv:
    add w8, w23, #1
    ldr w15, [x28, #8]
    cmp w8, w15
    b.hs mp4_build_video_track.stsc_ready
    mov w13, #12
    mul w5, w8, w13
    add w5, w5, #20
    ldr w15, [x21, #56]    // cmp r9d, [r12 + TP_STSC_LEN]
    cmp w5, w15
    b.hi mp4_build_video_track.stsc_ready
    mov w13, #12
    mul w5, w8, w13
    add x16, x4, x5
    ldr w9, [x16, #8]
    rev w9, w9    // next first_chunk
    cmp w2, w9
    b.lo mp4_build_video_track.stsc_ready
    add w23, w23, #1
    b mp4_build_video_track.stsc_adv

mp4_build_video_track.stsc_ready:
    mov w13, #12
    mul w5, w23, w13
    add x16, x4, x5
    ldr w9, [x16, #12]
    rev w9, w9    // samples_per_chunk

    stp x9, x3, [x28, #-16]!
    mov x0, x21
    mov w1, w3
    call mp4_get_chunk_off
    ldp x9, x3, [x28], #16
    cmp x8, #0
    b.mi mp4_build_video_track.fail
    mov x10, x8    // cur_off

mp4_build_video_track.spc_loop:
    cbz w9, mp4_build_video_track.ch_next
    ldr w15, [x28]
    cmp w24, w15
    b.hs mp4_build_video_track.ch_next
    mov x13, #24    // imul rdx, r15, VS_STRIDE
    mul x2, x24, x13
    str x10, [x22, x2]    // mov [r13 + rdx + VS_OFFSET], r11
    add x16, x22, x2    // mov eax, [r13 + rdx + VS_SIZE]
    ldr w8, [x16, #8]
    add x10, x10, x8
    add w24, w24, #1
    sub w9, w9, #1
    b mp4_build_video_track.spc_loop

mp4_build_video_track.ch_next:
    add w3, w3, #1
    b mp4_build_video_track.ch_loop

mp4_build_video_track.do_stts:
// 4. Compute PTS & duration (ms) from stts + mdhd timescale
    ldr w8, [x21, #4]    // mov eax, [r12 + TP_TIMESCALE]
    cbnz w8, mp4_build_video_track.ts_ok
    mov w8, #1000
mp4_build_video_track.ts_ok:
    str w8, [x28, #24]    // timescale
    str xzr, [x28, #16]    // cur_dts_ticks
    mov w24, #0    // sample_idx

    ldr x4, [x21, #32]    // mov r8, [r12 + TP_STTS_PTR]
    cbz x4, mp4_build_video_track.stts_done
    ldr w14, [x21, #40]    // cmp dword [r12 + TP_STTS_LEN], 8
    cmp w14, #8
    b.lo mp4_build_video_track.stts_done
    ldr w23, [x4, #4]
    rev w23, w23    // stts entry count
    mov w3, #0    // e = 0
mp4_build_video_track.stts_e:
    cmp w3, w23
    b.hs mp4_build_video_track.stts_done
    ldr w15, [x28]
    cmp w24, w15
    b.hs mp4_build_video_track.stts_done
    lsl w8, w3, #3
    add w8, w8, #16
    ldr w15, [x21, #40]    // cmp eax, [r12 + TP_STTS_LEN]
    cmp w8, w15
    b.hi mp4_build_video_track.stts_done
    add x16, x4, x3, lsl #3
    ldr w5, [x16, #8]
    rev w5, w5    // cnt
    add x16, x4, x3, lsl #3
    ldr w9, [x16, #12]
    rev w9, w9    // delta
// dur_ms = (delta * 1000) / timescale
    mov w8, w9
    mov x13, #1000
    mul x8, x8, x13
    mov w2, #0
    ldr w10, [x28, #24]
    udiv x12, x8, x10
    msub x2, x12, x10, x8
    mov x8, x12
    mov w10, w8    // dur_ms

mp4_build_video_track.stts_k:
    cbz w5, mp4_build_video_track.stts_en
    ldr w15, [x28]
    cmp w24, w15
    b.hs mp4_build_video_track.stts_done
    ldr x8, [x28, #16]
    mov x13, #1000
    mul x8, x8, x13
    mov w2, #0
    str x3, [x28, #-8]!
    ldr w3, [x28, #32]
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    ldr x3, [x28], #8
    mov x13, #24    // imul rdx, r15, VS_STRIDE
    mul x2, x24, x13
    add x16, x22, x2    // mov [r13 + rdx + VS_PTS_MS], eax
    str w8, [x16, #12]
    add x16, x22, x2    // mov [r13 + rdx + VS_DUR_MS], r11d
    str w10, [x16, #16]
    mov w8, w9
    ldr x14, [x28, #16]
    add x14, x14, x8
    str x14, [x28, #16]
    add w24, w24, #1
    sub w5, w5, #1
    b mp4_build_video_track.stts_k
mp4_build_video_track.stts_en:
    add w3, w3, #1
    b mp4_build_video_track.stts_e

mp4_build_video_track.stts_done:
// Total duration in ms = (cur_dts_ticks * 1000) / timescale
    ldr x8, [x28, #16]
    mov x13, #1000
    mul x8, x8, x13
    mov w2, #0
    ldr w3, [x28, #24]
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    str w8, [x19, #20]    // mov [rbx + MS_DUR_MS], eax

// 5. Mark keyframes from stss (if absent, all samples are keyframes)
    ldr x4, [x21, #112]    // mov r8, [r12 + TP_STSS_PTR]
    cbz x4, mp4_build_video_track.all_kf
    ldr w14, [x21, #120]    // cmp dword [r12 + TP_STSS_LEN], 8
    cmp w14, #8
    b.lo mp4_build_video_track.all_kf
    ldr w23, [x4, #4]
    rev w23, w23    // stss_cnt
    mov w3, #0
mp4_build_video_track.kf_loop:
    cmp w3, w23
    b.hs mp4_build_video_track.kf0
    lsl w8, w3, #2
    add w8, w8, #12
    ldr w15, [x21, #120]    // cmp eax, [r12 + TP_STSS_LEN]
    cmp w8, w15
    b.hi mp4_build_video_track.kf0
    add x16, x4, x3, lsl #2
    ldr w8, [x16, #8]
    rev w8, w8
    cbz w8, mp4_build_video_track.kf_n
    sub w8, w8, #1
    ldr w15, [x28]
    cmp w8, w15
    b.hs mp4_build_video_track.kf_n
    mov x13, #24    // imul rdx, rax, VS_STRIDE
    mul x2, x8, x13
    mov w14, #1    // mov dword [r13 + rdx + VS_IS_KF], 1
    add x16, x22, x2
    str w14, [x16, #20]
mp4_build_video_track.kf_n:
    add w3, w3, #1
    b mp4_build_video_track.kf_loop
mp4_build_video_track.all_kf:
    mov w3, #0
mp4_build_video_track.akf_l:
    ldr w15, [x28]
    cmp w3, w15
    b.hs mp4_build_video_track.kf0
    mov x13, #24    // imul rdx, rcx, VS_STRIDE
    mul x2, x3, x13
    mov w14, #1    // mov dword [r13 + rdx + VS_IS_KF], 1
    add x16, x22, x2
    str w14, [x16, #20]
    add w3, w3, #1
    b mp4_build_video_track.akf_l
mp4_build_video_track.kf0:
    mov w14, #1    // mov dword [r13 + VS_IS_KF], 1
    str w14, [x22, #20]

    mov w8, #0
    b mp4_build_video_track.out
mp4_build_video_track.fail:
    mov x8, #-1
mp4_build_video_track.out:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: mp4_build_audio_track(rdi=slot, rsi=tp) -> rax (0 ok, -1 skip)
// Indexes audio track by chunks for O(1) PTS-synced audio decoding.
// ============================================================================
mp4_build_audio_track:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
// [rsp+0]  = chunk_cnt
// [rsp+4]  = stsc_cnt
// [rsp+8]  = uniform_sz
// [rsp+12] = total_samples
// [rsp+16] = timescale
// [rsp+20] = sample_delta (avg/first from stts)
// [rsp+24] = cur_ticks (qword)
// [rsp+32] = cur_sample_idx (d)

    mov x19, x0
    mov x21, x1

// 1. Parse stsd AudioSampleEntry
    ldr x4, [x21, #16]    // mov r8, [r12 + TP_STSD_PTR]
    cbz x4, mp4_build_audio_track.fail
    ldr w5, [x21, #24]    // mov r9d, [r12 + TP_STSD_LEN]
    cmp w5, #44
    b.lo mp4_build_audio_track.fail
    add x22, x4, #8    // entry start
    ldr w8, [x22, #4]
    rev w8, w8    // audio FourCC BE
    str w8, [x19, #56]    // mov [rbx + MS_AUDIO_FOURCC], eax

    ldrh w8, [x22, #24]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    cmp w8, #1
    b.eq mp4_build_audio_track.ch_ok
    mov w8, #2
mp4_build_audio_track.ch_ok:
    str w8, [x19, #60]    // mov [rbx + MS_AUDIO_CH], eax

    ldrh w8, [x22, #26]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    cbnz w8, mp4_build_audio_track.bits_ok
    mov w8, #16
mp4_build_audio_track.bits_ok:
    str w8, [x19, #68]    // mov [rbx + MS_AUDIO_BITS], eax

    ldr w8, [x22, #32]
    rev w8, w8
    lsr w8, w8, #16
    cbnz w8, mp4_build_audio_track.sr_ok
    mov w8, #44100
mp4_build_audio_track.sr_ok:
    str w8, [x19, #64]    // mov [rbx + MS_AUDIO_RATE], eax

// If mp4a, extract AudioSpecificConfig from esds child box & configure AAC-LC
    ldr w14, [x19, #56]    // cmp dword [rbx + MS_AUDIO_FOURCC], FCC_MP4A
    movz w13, #0x3461
    movk w13, #0x6d70, lsl #16
    cmp w14, w13
    b.ne mp4_build_audio_track.after_esds
    ldr w8, [x22]
    rev w8, w8    // entry_size
    sub w3, w5, #8
    cmp w8, w3
    b.ls mp4_build_audio_track.esds_sz_ok
    mov w8, w3
mp4_build_audio_track.esds_sz_ok:
    mov x0, x22
    mov w1, w8
    add x2, x19, #184    // lea rdx, [rbx + MS_ASC_PTR]
    add x3, x19, #192    // lea rcx, [rbx + MS_ASC_LEN]
    call mp4_parse_esds
    cbnz w8, mp4_build_audio_track.after_esds
    ldr x0, [x19, #184]    // mov rdi, [rbx + MS_ASC_PTR]
    ldr w1, [x19, #192]    // mov esi, [rbx + MS_ASC_LEN]
    call audio_dec_aac_init
mp4_build_audio_track.after_esds:

// 2. Chunk count & stsz
    mov x0, x21
    call mp4_get_chunk_cnt
    cbz w8, mp4_build_audio_track.fail
    cmp w8, #32768    // cmp eax, MP4_MAX_ACHUNKS
    b.ls mp4_build_audio_track.cc_ok
    mov w8, #32768    // mov eax, MP4_MAX_ACHUNKS
mp4_build_audio_track.cc_ok:
    str w8, [x28]

    ldr x4, [x21, #64]    // mov r8, [r12 + TP_STSZ_PTR]
    cbz x4, mp4_build_audio_track.fail
    ldr w14, [x21, #72]    // cmp dword [r12 + TP_STSZ_LEN], 12
    cmp w14, #12
    b.lo mp4_build_audio_track.fail
    ldr w8, [x4, #4]
    rev w8, w8    // uniform_sz
// Handle QuickTime PCM uniform_sz == 1 -> ch * (bits/8)
    cmp w8, #1
    b.ne mp4_build_audio_track.usz_ok
    ldr w3, [x19, #56]    // mov ecx, [rbx + MS_AUDIO_FOURCC]
    movz w13, #0x7774    // sowt
    movk w13, #0x736f, lsl #16
    cmp w3, w13
    b.eq mp4_build_audio_track.fix_usz
    movz w13, #0x6f73    // twos
    movk w13, #0x7477, lsl #16
    cmp w3, w13
    b.eq mp4_build_audio_track.fix_usz
    movz w13, #0x636d    // lpcm
    movk w13, #0x6c70, lsl #16
    cmp w3, w13
    b.eq mp4_build_audio_track.fix_usz
    movz w13, #0x636d    // ipcm
    movk w13, #0x6970, lsl #16
    cmp w3, w13
    b.ne mp4_build_audio_track.usz_ok
mp4_build_audio_track.fix_usz:
    ldr w8, [x19, #68]    // mov eax, [rbx + MS_AUDIO_BITS]
    lsr w8, w8, #3
    ldr w14, [x19, #60]    // imul eax, [rbx + MS_AUDIO_CH]
    mul w8, w14, w8
mp4_build_audio_track.usz_ok:
    str w8, [x28, #8]
    ldr w8, [x4, #8]
    rev w8, w8
    str w8, [x28, #12]    // total_samples

// stts first delta (for fast chunk PTS)
    ldr w8, [x21, #4]    // mov eax, [r12 + TP_TIMESCALE]
    cbnz w8, mp4_build_audio_track.ats_ok
    ldr w8, [x19, #64]    // mov eax, [rbx + MS_AUDIO_RATE]
mp4_build_audio_track.ats_ok:
    str w8, [x28, #16]
    mov w14, #1
    str w14, [x28, #20]
    ldr x4, [x21, #32]    // mov r8, [r12 + TP_STTS_PTR]
    cbz x4, mp4_build_audio_track.alloc_ac
    ldr w14, [x21, #40]    // cmp dword [r12 + TP_STTS_LEN], 16
    cmp w14, #16
    b.lo mp4_build_audio_track.alloc_ac
    ldr w8, [x4, #12]
    rev w8, w8
    cbz w8, mp4_build_audio_track.alloc_ac
    str w8, [x28, #20]

mp4_build_audio_track.alloc_ac:
    ldr x4, [x21, #48]    // mov r8, [r12 + TP_STSC_PTR]
    cbz x4, mp4_build_audio_track.fail
    ldr w14, [x21, #56]    // cmp dword [r12 + TP_STSC_LEN], 8
    cmp w14, #8
    b.lo mp4_build_audio_track.fail
    ldr w8, [x4, #4]
    rev w8, w8
    cbz w8, mp4_build_audio_track.fail
    str w8, [x28, #4]    // stsc_cnt

    ldr w8, [x28]
    ldr w14, [x19, #56]    // cmp dword [rbx + MS_AUDIO_FOURCC], FCC_MP4A
    movz w13, #0x3461
    movk w13, #0x6d70, lsl #16
    cmp w14, w13
    b.ne mp4_build_audio_track.ac_alloc_sz
// For AAC-LC (mp4a), index per-sample (1 AAC frame per AC entry!)
    ldr w8, [x28, #12]    // total_samples
    cmp w8, #32768    // cmp eax, MP4_MAX_ACHUNKS
    b.ls mp4_build_audio_track.ac_alloc_sz
    mov w8, #32768    // mov eax, MP4_MAX_ACHUNKS
mp4_build_audio_track.ac_alloc_sz:
    str w8, [x28, #36]    // entry_cap
    mov x13, #24    // imul rax, AC_STRIDE
    mul x8, x8, x13
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #136]    // mov [rbx + MS_ACHUNKS_ALLOC], rax
    mov x0, x8
    call mem_alloc_pages
    cbz x8, mp4_build_audio_track.fail
    str x8, [x19, #128]    // mov [rbx + MS_ACHUNKS_PTR], rax
    mov x22, x8

// Allocate PCM scratch buffer
    mov w0, #0x10000    // mov rdi, MP4_PCM_BUF_SIZE
    call mem_alloc_pages
    cbz x8, mp4_build_audio_track.fail
    str x8, [x19, #168]    // mov [rbx + MS_PCM_BUF], rax
    mov x14, #0x10000    // mov qword [rbx + MS_PCM_ALLOC], MP4_PCM_BUF_SIZE
    str x14, [x19, #176]

    str xzr, [x28, #24]    // cur_ticks
    str wzr, [x28, #32]    // cur_sample_idx
    str wzr, [x28, #40]    // ac_written = 0
    mov w23, #0    // stsc_idx
    mov w3, #0    // chunk_0b
mp4_build_audio_track.loop:
    ldr w15, [x28]
    cmp w3, w15
    b.hs mp4_build_audio_track.done_chunks
    add w2, w3, #1
    ldr x4, [x21, #48]    // mov r8, [r12 + TP_STSC_PTR]
mp4_build_audio_track.adv:
    add w8, w23, #1
    ldr w15, [x28, #4]
    cmp w8, w15
    b.hs mp4_build_audio_track.ready
    mov w13, #12
    mul w5, w8, w13
    add w5, w5, #20
    ldr w15, [x21, #56]    // cmp r9d, [r12 + TP_STSC_LEN]
    cmp w5, w15
    b.hi mp4_build_audio_track.ready
    mov w13, #12
    mul w5, w8, w13
    add x16, x4, x5
    ldr w9, [x16, #8]
    rev w9, w9
    cmp w2, w9
    b.lo mp4_build_audio_track.ready
    add w23, w23, #1
    b mp4_build_audio_track.adv
mp4_build_audio_track.ready:
    mov w13, #12
    mul w5, w23, w13
    add x16, x4, x5
    ldr w9, [x16, #12]
    rev w9, w9    // spc (samples in chunk)

    stp x9, x3, [x28, #-16]!
    mov x0, x21
    mov w1, w3
    call mp4_get_chunk_off
    ldp x9, x3, [x28], #16
    cmp x8, #0
    b.mi mp4_build_audio_track.fail
    mov x10, x8    // chunk file offset

// For mp4a, emit one AC entry per AAC frame inside this chunk!
    ldr w14, [x19, #56]    // cmp dword [rbx + MS_AUDIO_FOURCC], FCC_MP4A
    movz w13, #0x3461
    movk w13, #0x6d70, lsl #16
    cmp w14, w13
    b.eq mp4_build_audio_track.mp4a_per_samp

// Compute chunk byte_size
    ldr w8, [x28, #8]    // uniform_sz
    cbz w8, mp4_build_audio_track.var_sz
    mul w8, w9, w8
    b mp4_build_audio_track.store_ch
mp4_build_audio_track.var_sz:
    mov w8, #0
    ldr x4, [x21, #64]    // mov r8, [r12 + TP_STSZ_PTR]
    ldr w5, [x28, #32]    // start sample
    mov w24, #0
mp4_build_audio_track.vsz_l:
    cmp w24, w9
    b.hs mp4_build_audio_track.store_ch
    add w2, w5, w24
    ldr w15, [x28, #12]
    cmp w2, w15
    b.hs mp4_build_audio_track.store_ch
    lsl w0, w2, #2
    add w0, w0, #16
    ldr w15, [x21, #72]    // cmp edi, [r12 + TP_STSZ_LEN]
    cmp w0, w15
    b.hi mp4_build_audio_track.store_ch
    add x16, x4, x2, lsl #2
    ldr w0, [x16, #12]
    rev w0, w0
    add w8, w8, w0
    add w24, w24, #1
    b mp4_build_audio_track.vsz_l

mp4_build_audio_track.store_ch:
    ldr w0, [x28, #40]
    ldr w15, [x28, #36]
    cmp w0, w15
    b.hs mp4_build_audio_track.done_chunks
    mov x13, #24    // imul rdx, rdi, AC_STRIDE
    mul x2, x0, x13
    str x10, [x22, x2]    // mov [r13 + rdx + AC_OFFSET], r11
    add x16, x22, x2    // mov [r13 + rdx + AC_BYTES], eax
    str w8, [x16, #8]
    add x16, x22, x2    // mov [r13 + rdx + AC_SAMPLES], r10d
    str w9, [x16, #16]
// pts_ms = (cur_ticks * 1000) / timescale
    ldr x8, [x28, #24]
    mov x13, #1000
    mul x8, x8, x13
    str x2, [x28, #-8]!
    mov w2, #0
    ldr w24, [x28, #24]
    udiv x12, x8, x24
    msub x2, x12, x24, x8
    mov x8, x12
    ldr x2, [x28], #8
    add x16, x22, x2    // mov [r13 + rdx + AC_PTS_MS], eax
    str w8, [x16, #12]
    ldr w14, [x28, #40]
    add w14, w14, #1
    str w14, [x28, #40]

    ldr w14, [x28, #32]
    add w14, w14, w9
    str w14, [x28, #32]
    mov w8, w9
    ldr w24, [x28, #20]
    mul x8, x24, x8
    ldr x14, [x28, #24]
    add x14, x14, x8
    str x14, [x28, #24]

    add w3, w3, #1
    b mp4_build_audio_track.loop

mp4_build_audio_track.mp4a_per_samp:
    ldr x4, [x21, #64]    // mov r8, [r12 + TP_STSZ_PTR]
    mov w24, #0
mp4_build_audio_track.mps_l:
    cmp w24, w9
    b.hs mp4_build_audio_track.mps_done
    ldr w0, [x28, #40]
    ldr w15, [x28, #36]
    cmp w0, w15
    b.hs mp4_build_audio_track.done_chunks
    ldr w2, [x28, #32]
    ldr w15, [x28, #12]
    cmp w2, w15
    b.hs mp4_build_audio_track.done_chunks
    ldr w8, [x28, #8]    // uniform_sz
    cbnz w8, mp4_build_audio_track.mps_sz
    lsl w8, w2, #2
    add w8, w8, #16
    ldr w15, [x21, #72]    // cmp eax, [r12 + TP_STSZ_LEN]
    cmp w8, w15
    b.hi mp4_build_audio_track.done_chunks
    add x16, x4, x2, lsl #2
    ldr w8, [x16, #12]
    rev w8, w8
mp4_build_audio_track.mps_sz:
    mov x13, #24    // imul rdx, rdi, AC_STRIDE
    mul x2, x0, x13
    str x10, [x22, x2]    // mov [r13 + rdx + AC_OFFSET], r11
    add x16, x22, x2    // mov [r13 + rdx + AC_BYTES], eax
    str w8, [x16, #8]
    mov w14, #1    // mov dword [r13 + rdx + AC_SAMPLES], 1
    add x16, x22, x2
    str w14, [x16, #16]
    add x10, x10, x8
    stp x2, x3, [x28, #-16]!
    ldr x8, [x28, #40]
    mov x13, #1000
    mul x8, x8, x13
    mov w2, #0
    ldr w3, [x28, #32]
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    ldp x2, x3, [x28], #16
    add x16, x22, x2    // mov [r13 + rdx + AC_PTS_MS], eax
    str w8, [x16, #12]
    ldr w14, [x28, #40]
    add w14, w14, #1
    str w14, [x28, #40]
    ldr w14, [x28, #32]
    add w14, w14, #1
    str w14, [x28, #32]
    ldr w8, [x28, #20]
    ldr x14, [x28, #24]
    add x14, x14, x8
    str x14, [x28, #24]
    add w24, w24, #1
    b mp4_build_audio_track.mps_l
mp4_build_audio_track.mps_done:
    add w3, w3, #1
    b mp4_build_audio_track.loop

mp4_build_audio_track.done_chunks:
    ldr w8, [x28, #40]
    str w8, [x19, #52]    // mov [rbx + MS_ACHUNK_CNT], eax
    mov w14, #1    // mov dword [rbx + MS_HAS_AUDIO], 1
    str w14, [x19, #40]
    mov w8, #0
    b mp4_build_audio_track.out
mp4_build_audio_track.fail:
    mov x8, #-1
mp4_build_audio_track.out:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: mp4_decode_sample(rdi=slot, esi=slot_idx, edx=sample_idx, rcx=out_bgra)
// -> rax (0 ok, -1 err)
// ============================================================================
mp4_decode_sample:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov w21, w1    // slot_idx
    mov w22, w2    // sample_idx
    mov x23, x3    // out_bgra (may be NULL)

    ldr w15, [x19, #36]    // cmp r13d, [rbx + MS_FRAME_CNT]
    cmp w22, w15
    b.hs mp4_decode_sample.fail

// Ensure H.264 decoder is configured for this slot
    adrp x16, g_mp4_cur_h264
    ldr w14, [x16, :lo12:g_mp4_cur_h264]
    cmp w14, w21
    b.eq mp4_decode_sample.h264_ok
    ldr x0, [x19, #96]    // mov rdi, [rbx + MS_AVCC_PTR]
    ldr w1, [x19, #104]    // mov esi, [rbx + MS_AVCC_LEN]
    call h264_init_avcc
    cbnz x8, mp4_decode_sample.fail
    adrp x16, g_mp4_cur_h264
    str w21, [x16, :lo12:g_mp4_cur_h264]

mp4_decode_sample.h264_ok:
    ldr x4, [x19, #112]    // mov r8, [rbx + MS_VSAMPS_PTR]
    mov x13, #24    // imul rax, r13, VS_STRIDE
    mul x8, x22, x13
    ldr x5, [x4, x8]    // mov r9, [r8 + rax + VS_OFFSET]
    add x16, x4, x8    // mov esi, [r8 + rax + VS_SIZE]
    ldr w1, [x16, #8]
    cbz w1, mp4_decode_sample.fail
// Bounds check against copied MP4 buffer
    add x3, x5, x1
    ldr x15, [x19, #88]    // cmp rcx, [rbx + MS_DATA_LEN]
    cmp x3, x15
    b.hi mp4_decode_sample.fail

    ldr x0, [x19, #72]    // mov rdi, [rbx + MS_DATA_PTR]
    add x0, x0, x5
    mov x2, x23
    ldr w3, [x19, #24]    // mov ecx, [rbx + MS_WIDTH]
    ldr w4, [x19, #28]    // mov r8d, [rbx + MS_HEIGHT]
    call h264_decode_nal_stream
    b mp4_decode_sample.out
mp4_decode_sample.fail:
    mov x8, #-1
mp4_decode_sample.out:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: mp4_push_audio_chunk(rdi=slot, esi=chunk_idx) -> eax (frames decoded)
// Decodes one audio chunk into slot's PCM buffer and pushes to ALSA if unmuted.
// ============================================================================
mp4_push_audio_chunk:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    // cmp dword [rbx + MS_HAS_AUDIO], 0
    ldr w14, [x19, #40]
    cbz w14, mp4_push_audio_chunk.ret0
    ldr w15, [x19, #52]    // cmp esi, [rbx + MS_ACHUNK_CNT]
    cmp w1, w15
    b.hs mp4_push_audio_chunk.ret0
    ldr x21, [x19, #168]    // mov r12, [rbx + MS_PCM_BUF]
    cbz x21, mp4_push_audio_chunk.ret0

    ldr x4, [x19, #128]    // mov r8, [rbx + MS_ACHUNKS_PTR]
    mov x13, #24    // imul rax, rsi, AC_STRIDE
    mul x8, x1, x13
    ldr x5, [x4, x8]    // mov r9, [r8 + rax + AC_OFFSET]
    add x16, x4, x8    // mov edx, [r8 + rax + AC_BYTES]
    ldr w2, [x16, #8]
    cbz w2, mp4_push_audio_chunk.ret0
    add x3, x5, x2
    ldr x15, [x19, #88]    // cmp rcx, [rbx + MS_DATA_LEN]
    cmp x3, x15
    b.hi mp4_push_audio_chunk.ret0

    ldr x1, [x19, #72]    // mov rsi, [rbx + MS_DATA_PTR]
    add x1, x1, x5    // sample_ptr

// Handle mono s16le (sowt/lpcm/ipcm) upmix cleanly if audio_ch == 1
    ldr w14, [x19, #60]    // cmp dword [rbx + MS_AUDIO_CH], 1
    cmp w14, #1
    b.ne mp4_push_audio_chunk.call_dec
    ldr w8, [x19, #56]    // mov eax, [rbx + MS_AUDIO_FOURCC]
    movz w13, #0x7774    // sowt
    movk w13, #0x736f, lsl #16
    cmp w8, w13
    b.eq mp4_push_audio_chunk.mono_s16
    movz w13, #0x636d    // lpcm
    movk w13, #0x6c70, lsl #16
    cmp w8, w13
    b.eq mp4_push_audio_chunk.mono_s16
    movz w13, #0x636d    // ipcm
    movk w13, #0x6970, lsl #16
    cmp w8, w13
    b.ne mp4_push_audio_chunk.call_dec
mp4_push_audio_chunk.mono_s16:
    lsr w2, w2, #1    // mono sample count
    cmp w2, #16384    // cmp edx, MP4_PCM_BUF_SIZE / 4
    b.ls mp4_push_audio_chunk.ms_ok
    mov w2, #16384    // mov edx, MP4_PCM_BUF_SIZE / 4
mp4_push_audio_chunk.ms_ok:
    mov w3, #0
mp4_push_audio_chunk.ms_l:
    cmp w3, w2
    b.hs mp4_push_audio_chunk.got_frames
    ldrh w8, [x1, x3, lsl #1]
    add x16, x21, x3, lsl #2
    strh w8, [x16]
    add x16, x21, x3, lsl #2
    strh w8, [x16, #2]
    add w3, w3, #1
    b mp4_push_audio_chunk.ms_l
mp4_push_audio_chunk.got_frames:
    mov w22, w2
    b mp4_push_audio_chunk.after_dec

mp4_push_audio_chunk.call_dec:
    ldr w0, [x19, #56]    // mov edi, [rbx + MS_AUDIO_FOURCC]
    mov x3, x21
    mov w4, #16384    // mov r8d, MP4_PCM_BUF_SIZE / 4
    call audio_dec_mp4_chunk
    cmp w8, #0
    b.le mp4_push_audio_chunk.ret0
    mov w22, w8

mp4_push_audio_chunk.after_dec:
    ldr w14, [x19, #44]    // add [rbx + MS_AUDIO_PLAYED], r13d
    add w14, w14, w22
    str w14, [x19, #44]
    // cmp dword [rbx + MS_MUTED], 0
    ldr w14, [x19, #8]
    cbnz w14, mp4_push_audio_chunk.done_fr
    mov x0, x21
    mov w1, w22
    call audio_dec_push_alsa
mp4_push_audio_chunk.done_fr:
    mov w8, w22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
mp4_push_audio_chunk.ret0:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// mp4_decode(rdi=data, rsi=len, rdx=img_asset_ptr, ecx=slot_idx) -> rax (0/-1)
// Demuxes MP4/MOV container, initializes H.264 decoder, decodes poster frame 0
// into img_asset_ptr, and registers track state in slot_idx (0..3).
// ============================================================================
mp4_decode:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #216    // sub rsp, TP_SIZE + 56
// Stack layout:
// [rsp + 0 .. 159] = TrakParse struct
// [rsp + 160] = img_asset_ptr
// [rsp + 168] = slot_idx (d)
// [rsp + 172] = has_ftyp (d)
// [rsp + 176] = has_video (d)
// [rsp + 184] = moov_ptr (q)
// [rsp + 192] = moov_end (q)

    cbz x0, mp4_decode.fail
    cbz x2, mp4_decode.fail
    cmp x1, #24
    b.lo mp4_decode.fail
    mov x13, #0x10000000    // 256 MB cap
    cmp x1, x13
    b.hi mp4_decode.fail

// Normalize slot_idx: <0 -> 0, >=4 -> error
    cmp w3, #0
    b.pl mp4_decode.sl_chk
    mov w3, #0
mp4_decode.sl_chk:
    cmp w3, #4    // cmp ecx, MP4_MAX_SLOTS
    b.hs mp4_decode.fail

    str x2, [x28, #160]
    str w3, [x28, #168]
    str wzr, [x28, #172]
    str wzr, [x28, #176]
    str xzr, [x28, #184]

// Locate slot struct & free previous contents
    mov w8, w3
    lsl x8, x8, #8
    adrp x19, g_mp4_slots
    add x19, x19, :lo12:g_mp4_slots
    add x19, x19, x8
    stp x1, x0, [x28, #-16]!
    mov x0, x19
    call mp4_free_slot
    ldp x1, x0, [x28], #16

// Allocate persistent copy of MP4 data inside slot
    mov x21, x1    // data_len
    add x8, x21, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x19, #80]    // mov [rbx + MS_DATA_ALLOC], rax
    str x21, [x19, #88]    // mov [rbx + MS_DATA_LEN], r12
    str x0, [x28, #-8]!
    mov x0, x8
    call mem_alloc_pages
    ldr x1, [x28], #8    // original data ptr
    cbz x8, mp4_decode.fail_free
    str x8, [x19, #72]    // mov [rbx + MS_DATA_PTR], rax
    mov x0, x8
    mov x2, x21
    call mem_copy

// Scan top-level boxes for ftyp and moov
    ldr x21, [x19, #72]    // mov r12, [rbx + MS_DATA_PTR]
    mov x22, x21
    ldr x15, [x19, #88]    // add r13, [rbx + MS_DATA_LEN]
    add x22, x22, x15
mp4_decode.top_loop:
    cmp x21, x22
    b.hs mp4_decode.top_done
    mov x0, x21
    mov x1, x22
    call mp4_read_box
    cbz x8, mp4_decode.top_done
    movz w13, #0x7970    // cmp ecx, FCC_FTYP
    movk w13, #0x6674, lsl #16
    cmp w3, w13
    b.eq mp4_decode.got_ftyp
    movz w13, #0x6f76    // cmp ecx, FCC_MOOV
    movk w13, #0x6d6f, lsl #16
    cmp w3, w13
    b.eq mp4_decode.got_moov
    b mp4_decode.top_next
mp4_decode.got_ftyp:
    mov w14, #1
    str w14, [x28, #172]
    b mp4_decode.top_next
mp4_decode.got_moov:
    add x4, x21, x8
    add x5, x21, x2
    str x4, [x28, #184]
    str x5, [x28, #192]
mp4_decode.top_next:
    add x21, x21, x2
    b mp4_decode.top_loop

mp4_decode.top_done:
    ldr w14, [x28, #172]
    cbz w14, mp4_decode.fail_free
    ldr x21, [x28, #184]
    cbz x21, mp4_decode.fail_free
    ldr x22, [x28, #192]

// Iterate moov children for trak boxes
mp4_decode.moov_loop:
    cmp x21, x22
    b.hs mp4_decode.moov_done
    mov x0, x21
    mov x1, x22
    call mp4_read_box
    cbz x8, mp4_decode.moov_done
    mov x23, x2    // box_size
    movz w13, #0x616b    // cmp ecx, FCC_TRAK
    movk w13, #0x7472, lsl #16
    cmp w3, w13
    b.ne mp4_decode.moov_next

// Zero TrakParse on stack
    mov x0, x28
    mov w1, #160    // mov esi, TP_SIZE
    str x8, [x28, #-8]!
    call mem_zero
    ldr x8, [x28], #8

// Scan trak children for mdia
    add x24, x21, x8
    add x4, x21, x23
mp4_decode.trak_loop:
    cmp x24, x4
    b.hs mp4_decode.trak_commit
    str x4, [x28, #-8]!
    mov x0, x24
    mov x1, x4
    call mp4_read_box
    ldr x4, [x28], #8
    cbz x8, mp4_decode.trak_commit
    movz w13, #0x6961    // cmp ecx, FCC_MDIA
    movk w13, #0x6d64, lsl #16
    cmp w3, w13
    b.ne mp4_decode.trak_next
    stp x2, x4, [x28, #-16]!
    mov x0, x28
    add x0, x0, #16    // TrakParse ptr
    add x1, x24, x8
    add x2, x24, x2
    call mp4_parse_mdia
    ldp x2, x4, [x28], #16
mp4_decode.trak_next:
    add x24, x24, x2
    b mp4_decode.trak_loop

mp4_decode.trak_commit:
    ldr w8, [x28]    // mov eax, [rsp + TP_HANDLER]
    movz w13, #0x6465    // cmp eax, FCC_VIDE
    movk w13, #0x7669, lsl #16
    cmp w8, w13
    b.eq mp4_decode.commit_vid
    movz w13, #0x756e    // cmp eax, FCC_SOUN
    movk w13, #0x736f, lsl #16
    cmp w8, w13
    b.eq mp4_decode.commit_aud
    b mp4_decode.moov_next

mp4_decode.commit_vid:
    ldr w14, [x28, #176]    // already have primary video track
    cbnz w14, mp4_decode.moov_next
    mov x0, x19
    mov x1, x28
    call mp4_build_video_track
    cbnz x8, mp4_decode.moov_next
    mov w14, #1
    str w14, [x28, #176]
    b mp4_decode.moov_next

mp4_decode.commit_aud:
    // cmp dword [rbx + MS_HAS_AUDIO], 0
    ldr w14, [x19, #40]
    cbnz w14, mp4_decode.moov_next
    mov x0, x19
    mov x1, x28
    call mp4_build_audio_track

mp4_decode.moov_next:
    add x21, x21, x23
    b mp4_decode.moov_loop

mp4_decode.moov_done:
    ldr w14, [x28, #176]
    cbz w14, mp4_decode.fail_free

// Initialize H.264 decoder with avcC
    ldr x0, [x19, #96]    // mov rdi, [rbx + MS_AVCC_PTR]
    ldr w1, [x19, #104]    // mov esi, [rbx + MS_AVCC_LEN]
    call h264_init_avcc
    cbnz x8, mp4_decode.fail_free
    ldr w8, [x28, #168]
    adrp x16, g_mp4_cur_h264
    str w8, [x16, :lo12:g_mp4_cur_h264]

// Update exact cropped dimensions from SPS
    add x0, x19, #24    // lea rdi, [rbx + MS_WIDTH]
    add x1, x19, #28    // lea rsi, [rbx + MS_HEIGHT]
    call h264_get_dims

    ldr w23, [x19, #24]    // mov r14d, [rbx + MS_WIDTH]
    ldr w24, [x19, #28]    // mov r15d, [rbx + MS_HEIGHT]
    cmp w23, #0
    b.le mp4_decode.fail_free
    cmp w24, #0
    b.le mp4_decode.fail_free

// Allocate or reuse IMG_PIXELS in img_asset_ptr
    ldr x21, [x28, #160]
    ldr w14, [x21, #36]    // cmp dword [r12 + IMG_VALID], 2
    cmp w14, #2
    b.ne mp4_decode.alloc_pix
    ldr x8, [x21]    // mov rax, [r12 + IMG_PIXELS]
    cbz x8, mp4_decode.alloc_pix
    ldr w14, [x21, #16]    // cmp [r12 + IMG_WIDTH], r14d
    cmp w14, w23
    b.ne mp4_decode.alloc_pix
    ldr w14, [x21, #20]    // cmp [r12 + IMG_HEIGHT], r15d
    cmp w14, w24
    b.ne mp4_decode.alloc_pix
    mov w14, #1    // mov dword [r12 + IMG_VALID], 1
    str w14, [x21, #36]
    b mp4_decode.have_pix

mp4_decode.alloc_pix:
    mov w8, w23
    mul x8, x24, x8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #-8]!
    mov x0, x8
    call mem_alloc_pages
    ldr x3, [x28], #8
    cbz x8, mp4_decode.fail_free
    str x8, [x21]    // mov [r12 + IMG_PIXELS], rax
    str x3, [x21, #8]    // mov [r12 + IMG_ALLOC_SIZE], rcx
    str w23, [x21, #16]    // mov [r12 + IMG_WIDTH], r14d
    str w24, [x21, #20]    // mov [r12 + IMG_HEIGHT], r15d
    mov w14, #1    // mov dword [r12 + IMG_VALID], 1
    str w14, [x21, #36]

mp4_decode.have_pix:
    str x8, [x19, #144]    // mov [rbx + MS_IMG_PIXELS], rax
    str x21, [x19, #152]    // mov [rbx + MS_IMG_ASSET], r12

// Decode poster frame (sample 0) immediately!
    mov x0, x19
    ldr w1, [x28, #168]
    mov w2, #0
    mov x3, x8
    call mp4_decode_sample
    cbnz x8, mp4_decode.fail_free

// Mark slot active & playing
    mov w14, #1    // mov dword [rbx + MS_ACTIVE], 1
    str w14, [x19]
    mov w14, #1    // mov dword [rbx + MS_PLAYING], 1
    str w14, [x19, #4]
    str wzr, [x19, #8]    // mov dword [rbx + MS_MUTED], 0
    str wzr, [x19, #12]    // mov dword [rbx + MS_ENDED], 0
    str wzr, [x19, #16]    // mov dword [rbx + MS_CUR_MS], 0
    str wzr, [x19, #32]    // mov dword [rbx + MS_FRAME_IDX], 0
    str wzr, [x19, #48]    // mov dword [rbx + MS_ACHUNK_IDX], 0
    str wzr, [x19, #44]    // mov dword [rbx + MS_AUDIO_PLAYED], 0
    str xzr, [x19, #160]    // mov qword [rbx + MS_LAST_TICK_US], 0

    mov w8, #0
    b mp4_decode.epilogue

mp4_decode.fail_free:
    mov x0, x19
    call mp4_free_slot
mp4_decode.fail:
    mov x8, #-1
mp4_decode.epilogue:
    add x28, x28, #216    // add rsp, TP_SIZE + 56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// mp4_tick_videos(rdi=doc_ptr) -> rax (1 if any active video advanced a frame)
// Advances playback clocks via sys_now_us (CLOCK_MONOTONIC), decodes next video
// frame(s) into IMG_PIXELS, and pushes PTS-synced audio chunks to ALSA.
// ============================================================================
mp4_tick_videos:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp+0]=now_us, [rsp+8]=any_changed, [rsp+12]=slot_idx

    call sys_now_us
    str x8, [x28]
    str wzr, [x28, #8]
    str wzr, [x28, #12]
    adrp x19, g_mp4_slots
    add x19, x19, :lo12:g_mp4_slots

mp4_tick_videos.slot_loop:
    ldr w21, [x28, #12]
    cmp w21, #4    // cmp r12d, MP4_MAX_SLOTS
    b.hs mp4_tick_videos.done
    // cmp dword [rbx + MS_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, mp4_tick_videos.slot_next
    // cmp dword [rbx + MS_PLAYING], 0
    ldr w14, [x19, #4]
    cbz w14, mp4_tick_videos.slot_next
    // cmp dword [rbx + MS_ENDED], 0
    ldr w14, [x19, #12]
    cbnz w14, mp4_tick_videos.slot_next
    ldr w14, [x19, #36]    // cmp dword [rbx + MS_FRAME_CNT], 2
    cmp w14, #2
    b.lt mp4_tick_videos.slot_next

    ldr x8, [x19, #160]    // mov rax, [rbx + MS_LAST_TICK_US]
    cbnz x8, mp4_tick_videos.calc_dt
    ldr x8, [x28]
    str x8, [x19, #160]    // mov [rbx + MS_LAST_TICK_US], rax
    b mp4_tick_videos.slot_next

mp4_tick_videos.calc_dt:
    ldr x3, [x28]
    sub x3, x3, x8    // dt_us
    cmp x3, #1000
    b.lt mp4_tick_videos.slot_next
// elapsed_ms = dt_us / 1000
    mov x8, x3
    mov w2, #0
    mov w4, #1000
    udiv x12, x8, x4
    msub x2, x12, x4, x8
    mov x8, x12
// Cap catch-up dt at 250 ms per tick so UI pauses don't burst
    cmp x8, #250
    b.ls mp4_tick_videos.dt_ok
    mov w8, #250
mp4_tick_videos.dt_ok:
    ldr w14, [x19, #16]    // add [rbx + MS_CUR_MS], eax
    add w14, w14, w8
    str w14, [x19, #16]
    ldr x8, [x28]
    str x8, [x19, #160]    // mov [rbx + MS_LAST_TICK_US], rax

// Find target video frame whose pts_ms <= cur_ms (cap catch-up at 8 frames)
    ldr w22, [x19, #16]    // mov r13d, [rbx + MS_CUR_MS]
    ldr w23, [x19, #32]    // mov r14d, [rbx + MS_FRAME_IDX]
    ldr x4, [x19, #112]    // mov r8, [rbx + MS_VSAMPS_PTR]
    mov w24, w23    // target_idx
    mov w3, #0    // steps
mp4_tick_videos.find_tgt:
    cmp w3, #8
    b.hs mp4_tick_videos.check_adv
    add w8, w24, #1
    ldr w15, [x19, #36]    // cmp eax, [rbx + MS_FRAME_CNT]
    cmp w8, w15
    b.hs mp4_tick_videos.check_adv
    mov x13, #24    // imul rdx, rax, VS_STRIDE
    mul x2, x8, x13
    add x16, x4, x2    // cmp [r8 + rdx + VS_PTS_MS], r13d
    ldr w14, [x16, #12]
    cmp w14, w22
    b.hi mp4_tick_videos.check_adv
    mov w24, w8
    add w3, w3, #1
    b mp4_tick_videos.find_tgt

mp4_tick_videos.check_adv:
    cmp w24, w23
    b.le mp4_tick_videos.chk_audio
// Decode intermediate frames (out_bgra = NULL) then final target_idx with BGRA!
mp4_tick_videos.dec_step:
    add w23, w23, #1
    mov w3, #0
    cmp w23, w24
    b.ne mp4_tick_videos.dec_go
    ldr x3, [x19, #144]    // mov rcx, [rbx + MS_IMG_PIXELS]
mp4_tick_videos.dec_go:
    mov x0, x19
    mov w1, w21
    mov w2, w23
    call mp4_decode_sample
    cmp w23, w24
    b.lt mp4_tick_videos.dec_step

    str w24, [x19, #32]    // mov [rbx + MS_FRAME_IDX], r15d
    mov w14, #1
    str w14, [x28, #8]

mp4_tick_videos.chk_audio:
// Push any audio chunks whose pts_ms <= cur_ms
    // cmp dword [rbx + MS_HAS_AUDIO], 0
    ldr w14, [x19, #40]
    cbz w14, mp4_tick_videos.chk_end
    ldr x4, [x19, #128]    // mov r8, [rbx + MS_ACHUNKS_PTR]
mp4_tick_videos.aud_loop:
    ldr w1, [x19, #48]    // mov esi, [rbx + MS_ACHUNK_IDX]
    ldr w15, [x19, #52]    // cmp esi, [rbx + MS_ACHUNK_CNT]
    cmp w1, w15
    b.hs mp4_tick_videos.chk_end
    mov x13, #24    // imul rax, rsi, AC_STRIDE
    mul x8, x1, x13
    add x16, x4, x8    // cmp [r8 + rax + AC_PTS_MS], r13d
    ldr w14, [x16, #12]
    cmp w14, w22
    b.hi mp4_tick_videos.chk_end
    str x4, [x28, #-8]!
    mov x0, x19
    call mp4_push_audio_chunk
    ldr x4, [x28], #8
    ldr w14, [x19, #48]    // inc dword [rbx + MS_ACHUNK_IDX]
    add w14, w14, #1
    str w14, [x19, #48]
    b mp4_tick_videos.aud_loop

mp4_tick_videos.chk_end:
    ldr w8, [x19, #32]    // mov eax, [rbx + MS_FRAME_IDX]
    add w8, w8, #1
    ldr w15, [x19, #36]    // cmp eax, [rbx + MS_FRAME_CNT]
    cmp w8, w15
    b.lo mp4_tick_videos.slot_next
    ldr w8, [x19, #20]    // mov eax, [rbx + MS_DUR_MS]
    ldr w14, [x19, #16]    // cmp [rbx + MS_CUR_MS], eax
    cmp w14, w8
    b.lo mp4_tick_videos.slot_next
    str w8, [x19, #16]    // mov [rbx + MS_CUR_MS], eax
    mov w14, #1    // mov dword [rbx + MS_ENDED], 1
    str w14, [x19, #12]
    str wzr, [x19, #4]    // mov dword [rbx + MS_PLAYING], 0

mp4_tick_videos.slot_next:
    add x19, x19, #256    // add rbx, MS_SIZE
    ldr w14, [x28, #12]
    add w14, w14, #1
    str w14, [x28, #12]
    b mp4_tick_videos.slot_loop

mp4_tick_videos.done:
    ldr w8, [x28, #8]
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// mp4_video_control(edi=slot_idx, esi=cmd, edx=arg) -> rax (0 ok, -1 err)
//   cmd=0: toggle play/pause
//   cmd=1: play
//   cmd=2: pause
//   cmd=3: seek (arg = target_ms -> nearest preceding stss keyframe + decode forward)
//   cmd=4: toggle mute
//   cmd=5: set mute (arg = 0/1)
// ============================================================================
mp4_video_control:
    cmp w0, #4    // cmp edi, MP4_MAX_SLOTS
    b.hs mp4_video_control.err
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov w21, w0    // slot_idx
    mov w8, w0
    lsl x8, x8, #8
    adrp x19, g_mp4_slots
    add x19, x19, :lo12:g_mp4_slots
    add x19, x19, x8
    // cmp dword [rbx + MS_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, mp4_video_control.fail

    cbz w1, mp4_video_control.cmd_toggle
    cmp w1, #1
    b.eq mp4_video_control.cmd_play
    cmp w1, #2
    b.eq mp4_video_control.cmd_pause
    cmp w1, #3
    b.eq mp4_video_control.cmd_seek
    cmp w1, #4
    b.eq mp4_video_control.cmd_tmute
    cmp w1, #5
    b.eq mp4_video_control.cmd_smute
    b mp4_video_control.fail

mp4_video_control.cmd_toggle:
    ldr w14, [x19, #4]    // xor dword [rbx + MS_PLAYING], 1
    eor w14, w14, #0x1
    str w14, [x19, #4]
    str xzr, [x19, #160]    // mov qword [rbx + MS_LAST_TICK_US], 0
    // cmp dword [rbx + MS_PLAYING], 0
    ldr w14, [x19, #4]
    cbz w14, mp4_video_control.ok
    // cmp dword [rbx + MS_ENDED], 0
    ldr w14, [x19, #12]
    cbz w14, mp4_video_control.ok
    mov w2, #0
    b mp4_video_control.do_seek_resume

mp4_video_control.cmd_play:
    mov w14, #1    // mov dword [rbx + MS_PLAYING], 1
    str w14, [x19, #4]
    str xzr, [x19, #160]    // mov qword [rbx + MS_LAST_TICK_US], 0
    // cmp dword [rbx + MS_ENDED], 0
    ldr w14, [x19, #12]
    cbz w14, mp4_video_control.ok
    mov w2, #0
    b mp4_video_control.do_seek_resume

mp4_video_control.cmd_pause:
    str wzr, [x19, #4]    // mov dword [rbx + MS_PLAYING], 0
    str xzr, [x19, #160]    // mov qword [rbx + MS_LAST_TICK_US], 0
    b mp4_video_control.ok

mp4_video_control.cmd_tmute:
    ldr w14, [x19, #8]    // xor dword [rbx + MS_MUTED], 1
    eor w14, w14, #0x1
    str w14, [x19, #8]
    b mp4_video_control.ok

mp4_video_control.cmd_smute:
    mov w8, #0
    cmp w2, #0
    cset w12, ne
    bfi x8, x12, #0, #8
    str w8, [x19, #8]    // mov [rbx + MS_MUTED], eax
    b mp4_video_control.ok

mp4_video_control.cmd_seek:
mp4_video_control.do_seek_resume:
// Clamp target_ms (edx) to [0, dur_ms]
    cmp w2, #0
    b.pl mp4_video_control.sk_hi
    mov w2, #0
mp4_video_control.sk_hi:
    ldr w15, [x19, #20]    // cmp edx, [rbx + MS_DUR_MS]
    cmp w2, w15
    b.le mp4_video_control.sk_ok
    ldr w2, [x19, #20]    // mov edx, [rbx + MS_DUR_MS]
mp4_video_control.sk_ok:
    mov w22, w2    // target_ms

// Find target_idx: largest i with vsamp[i].pts_ms <= target_ms
    ldr x4, [x19, #112]    // mov r8, [rbx + MS_VSAMPS_PTR]
    ldr w5, [x19, #36]    // mov r9d, [rbx + MS_FRAME_CNT]
    mov w23, #0    // target_idx = 0
    mov w3, #0
mp4_video_control.find_t:
    cmp w3, w5
    b.hs mp4_video_control.find_kf
    mov x13, #24    // imul rax, rcx, VS_STRIDE
    mul x8, x3, x13
    add x16, x4, x8    // cmp [r8 + rax + VS_PTS_MS], r13d
    ldr w14, [x16, #12]
    cmp w14, w22
    b.hi mp4_video_control.find_kf
    mov w23, w3
    add w3, w3, #1
    b mp4_video_control.find_t

mp4_video_control.find_kf:
// Find nearest preceding keyframe kf_idx <= target_idx
    mov w24, w23
mp4_video_control.kf_back:
    cbz w24, mp4_video_control.kf_found
    mov x13, #24    // imul rax, r15, VS_STRIDE
    mul x8, x24, x13
    // cmp dword [r8 + rax + VS_IS_KF], 0
    add x16, x4, x8
    ldr w14, [x16, #20]
    cbnz w14, mp4_video_control.kf_found
    sub w24, w24, #1
    b mp4_video_control.kf_back

mp4_video_control.kf_found:
// Re-init H.264 DPB cleanly from avcC
    ldr x0, [x19, #96]    // mov rdi, [rbx + MS_AVCC_PTR]
    ldr w1, [x19, #104]    // mov esi, [rbx + MS_AVCC_LEN]
    call h264_init_avcc
    cbnz x8, mp4_video_control.fail
    adrp x16, g_mp4_cur_h264
    str w21, [x16, :lo12:g_mp4_cur_h264]

// Decode from kf_idx forward to target_idx (BGRA only on target_idx!)
mp4_video_control.sk_dec:
    mov w3, #0
    cmp w24, w23
    b.ne mp4_video_control.sk_go
    ldr x3, [x19, #144]    // mov rcx, [rbx + MS_IMG_PIXELS]
mp4_video_control.sk_go:
    mov x0, x19
    mov w1, w21
    mov w2, w24
    call mp4_decode_sample
    cbnz x8, mp4_video_control.fail
    cmp w24, w23
    b.hs mp4_video_control.sk_done
    add w24, w24, #1
    b mp4_video_control.sk_dec

mp4_video_control.sk_done:
    str w23, [x19, #32]    // mov [rbx + MS_FRAME_IDX], r14d
    str w22, [x19, #16]    // mov [rbx + MS_CUR_MS], r13d
    str wzr, [x19, #12]    // mov dword [rbx + MS_ENDED], 0
    str xzr, [x19, #160]    // mov qword [rbx + MS_LAST_TICK_US], 0

// Reposition audio chunk cursor to target_ms
    // cmp dword [rbx + MS_HAS_AUDIO], 0
    ldr w14, [x19, #40]
    cbz w14, mp4_video_control.ok
    ldr x4, [x19, #128]    // mov r8, [rbx + MS_ACHUNKS_PTR]
    ldr w5, [x19, #52]    // mov r9d, [rbx + MS_ACHUNK_CNT]
    mov w3, #0
mp4_video_control.sk_aud:
    cmp w3, w5
    b.hs mp4_video_control.sk_aud_set
    mov x13, #24    // imul rax, rcx, AC_STRIDE
    mul x8, x3, x13
    add x16, x4, x8    // cmp [r8 + rax + AC_PTS_MS], r13d
    ldr w14, [x16, #12]
    cmp w14, w22
    b.hs mp4_video_control.sk_aud_set
    add w3, w3, #1
    b mp4_video_control.sk_aud
mp4_video_control.sk_aud_set:
    str w3, [x19, #48]    // mov [rbx + MS_ACHUNK_IDX], ecx

mp4_video_control.ok:
    mov w8, #0
    b mp4_video_control.out
mp4_video_control.fail:
    mov x8, #-1
mp4_video_control.out:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
mp4_video_control.err:
    mov x8, #-1
    return

// ============================================================================
// mp4_video_get_state(edi=slot_idx, rsi=out_state_64b) -> rax (0 ok, -1 err)
// Fills 64-byte state struct:
//   [0]=playing, [4]=muted, [8]=ended, [12]=cur_ms, [16]=dur_ms,
//   [20]=width, [24]=height, [28]=frame_idx, [32]=frame_count,
//   [36]=has_audio, [40]=audio_frames_played
// ============================================================================
mp4_video_get_state:
    cmp w0, #4    // cmp edi, MP4_MAX_SLOTS
    b.hs mp4_video_get_state.err
    cbz x1, mp4_video_get_state.err
    stp x21, x19, [x28, #-16]!
    mov x21, x1
    mov w8, w0
    lsl x8, x8, #8
    adrp x19, g_mp4_slots
    add x19, x19, :lo12:g_mp4_slots
    add x19, x19, x8
    // cmp dword [rbx + MS_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, mp4_video_get_state.fail

    mov x0, x21
    mov w1, #64
    call mem_zero

    ldr w8, [x19, #4]    // mov eax, [rbx + MS_PLAYING]
    str w8, [x21]
    ldr w8, [x19, #8]    // mov eax, [rbx + MS_MUTED]
    str w8, [x21, #4]
    ldr w8, [x19, #12]    // mov eax, [rbx + MS_ENDED]
    str w8, [x21, #8]
    ldr w8, [x19, #16]    // mov eax, [rbx + MS_CUR_MS]
    str w8, [x21, #12]
    ldr w8, [x19, #20]    // mov eax, [rbx + MS_DUR_MS]
    str w8, [x21, #16]
    ldr w8, [x19, #24]    // mov eax, [rbx + MS_WIDTH]
    str w8, [x21, #20]
    ldr w8, [x19, #28]    // mov eax, [rbx + MS_HEIGHT]
    str w8, [x21, #24]
    ldr w8, [x19, #32]    // mov eax, [rbx + MS_FRAME_IDX]
    str w8, [x21, #28]
    ldr w8, [x19, #36]    // mov eax, [rbx + MS_FRAME_CNT]
    str w8, [x21, #32]
    ldr w8, [x19, #40]    // mov eax, [rbx + MS_HAS_AUDIO]
    str w8, [x21, #36]
    ldr w8, [x19, #44]    // mov eax, [rbx + MS_AUDIO_PLAYED]
    str w8, [x21, #40]

    mov w8, #0
    ldp x21, x19, [x28], #16
    return
mp4_video_get_state.fail:
    ldp x21, x19, [x28], #16
mp4_video_get_state.err:
    mov x8, #-1
    return

// ============================================================================
// ISO 14496-1 esds Box Parser (AudioSpecificConfig Extraction for mp4a)
// ============================================================================

// Internal: mp4_read_esds_len(rdi=ptr, rsi=end) -> rax=next_ptr (0 on err), edx=len
mp4_read_esds_len:
    mov w2, #0
    mov w3, #0
mp4_read_esds_len.loop:
    cmp w3, #4
    b.hs mp4_read_esds_len.done
    cmp x0, x1
    b.hs mp4_read_esds_len.err
    ldrb w8, [x0]
    add x0, x0, #1
    lsl w2, w2, #7
    mov w4, w8
    and w4, w4, #0x7f
    orr w2, w2, w4
    add w3, w3, #1
    tst w8, #0x80
    b.ne mp4_read_esds_len.loop
mp4_read_esds_len.done:
    mov x8, x0
    return
mp4_read_esds_len.err:
    mov w8, #0
    mov w2, #0
    return

// Internal: mp4_scan_esds_payload(rdi=ptr, rsi=end, rdx=out_asc_ptr_ptr, rcx=out_asc_len_ptr)
// -> eax = 0 found, -1 not found
mp4_scan_esds_payload:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // cur
    mov x21, x1    // end
    mov x22, x2
    mov x23, x3

// Skip 4-byte FullBox version+flags
    add x19, x19, #4
    cmp x19, x21
    b.hs mp4_scan_esds_payload.fail

mp4_scan_esds_payload.tag_loop:
    cmp x19, x21
    b.hs mp4_scan_esds_payload.fail
    ldrb w8, [x19]    // descriptor tag
    add x19, x19, #1
    str x8, [x28, #-8]!
    mov x0, x19
    mov x1, x21
    call mp4_read_esds_len
    ldr x4, [x28], #8    // tag
    cbz x8, mp4_scan_esds_payload.fail
    mov x19, x8
    mov w5, w2    // desc_len
    add x8, x19, x5
    cmp x8, x21
    b.ls mp4_scan_esds_payload.len_ok
    mov x5, x21
    sub x5, x5, x19
mp4_scan_esds_payload.len_ok:
    cmp w4, #3    // ES_DescrTag
    b.eq mp4_scan_esds_payload.t_es
    cmp w4, #4    // DecoderConfigDescrTag
    b.eq mp4_scan_esds_payload.t_dcfg
    cmp w4, #5    // DecoderSpecificInfoTag -> AudioSpecificConfig!
    b.eq mp4_scan_esds_payload.t_dsi
    add x19, x19, x5
    b mp4_scan_esds_payload.tag_loop

mp4_scan_esds_payload.t_es:
// ES_ID (2) + flags (1)
    add x8, x19, #3
    cmp x8, x21
    b.hi mp4_scan_esds_payload.fail
    ldrb w3, [x19, #2]
    add x19, x19, #3
    tst w3, #0x80    // streamDependenceFlag
    b.eq mp4_scan_esds_payload.es_u
    add x19, x19, #2
mp4_scan_esds_payload.es_u:
    tst w3, #0x40    // URL_Flag
    b.eq mp4_scan_esds_payload.es_o
    cmp x19, x21
    b.hs mp4_scan_esds_payload.fail
    ldrb w8, [x19]
    add x19, x19, x8
    add x19, x19, #1
mp4_scan_esds_payload.es_o:
    tst w3, #0x20    // OCRstreamFlag
    b.eq mp4_scan_esds_payload.tag_loop
    add x19, x19, #2
    b mp4_scan_esds_payload.tag_loop

mp4_scan_esds_payload.t_dcfg:
// Skip 13 fixed bytes of DecoderConfigDescriptor -> next tag is 0x05!
    add x8, x19, #13
    cmp x8, x21
    b.hi mp4_scan_esds_payload.fail
    add x19, x19, #13
    b mp4_scan_esds_payload.tag_loop

mp4_scan_esds_payload.t_dsi:
    cmp w5, #2
    b.lo mp4_scan_esds_payload.fail
    str x19, [x22]
    str w5, [x23]
    mov w8, #0
    b mp4_scan_esds_payload.out

mp4_scan_esds_payload.fail:
    mov w8, #-1
mp4_scan_esds_payload.out:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: mp4_parse_esds(rdi=mp4a_entry_ptr, esi=entry_len, rdx=out_asc_ptr_ptr, rcx=out_asc_len_ptr)
// -> eax = 0 found, -1 not found. Handles AudioSampleEntry v0/v1/v2 and QuickTime wave->esds.
mp4_parse_esds:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x22, x2
    mov x23, x3
    cmp w1, #36
    b.lo mp4_parse_esds.fail
    mov w8, w1
    add x21, x0, x8    // entry end

// AudioSampleEntry version at +16 (BE u16): v0->36, v1->52, v2->72
    ldrh w8, [x0, #16]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    mov w2, #36
    cmp w8, #1
    b.ne mp4_parse_esds.chk_v2
    mov w2, #52
    b mp4_parse_esds.scan_init
mp4_parse_esds.chk_v2:
    cmp w8, #2
    b.ne mp4_parse_esds.scan_init
    mov w2, #72
mp4_parse_esds.scan_init:
    add x19, x0, x2
mp4_parse_esds.scan:
    cmp x19, x21
    b.hs mp4_parse_esds.fail
    mov x0, x19
    mov x1, x21
    call mp4_read_box
    cbz x8, mp4_parse_esds.fail
    movz w13, #0x6473    // cmp ecx, FCC_ESDS
    movk w13, #0x6573, lsl #16
    cmp w3, w13
    b.eq mp4_parse_esds.found_esds
    movz w13, #0x7665    // cmp ecx, FCC_WAVE
    movk w13, #0x7761, lsl #16
    cmp w3, w13
    b.eq mp4_parse_esds.scan_wave
    add x19, x19, x2
    b mp4_parse_esds.scan

mp4_parse_esds.scan_wave:
    str x2, [x28, #-8]!
    add x4, x19, x8
    add x5, x19, x2
mp4_parse_esds.wv_l:
    cmp x4, x5
    b.hs mp4_parse_esds.wv_done
    stp x5, x4, [x28, #-16]!
    mov x0, x4
    mov x1, x5
    call mp4_read_box
    ldp x5, x4, [x28], #16
    cbz x8, mp4_parse_esds.wv_done
    movz w13, #0x6473    // cmp ecx, FCC_ESDS
    movk w13, #0x6573, lsl #16
    cmp w3, w13
    b.ne mp4_parse_esds.wv_next
    add x0, x4, x8
    add x1, x4, x2
    mov x2, x22
    mov x3, x23
    call mp4_scan_esds_payload
    cbnz w8, mp4_parse_esds.wv_done
    ldr x2, [x28], #8
    mov w8, #0
    b mp4_parse_esds.out
mp4_parse_esds.wv_next:
    add x4, x4, x2
    b mp4_parse_esds.wv_l
mp4_parse_esds.wv_done:
    ldr x2, [x28], #8
    add x19, x19, x2
    b mp4_parse_esds.scan

mp4_parse_esds.found_esds:
    add x0, x19, x8
    add x1, x19, x2
    mov x2, x22
    mov x3, x23
    call mp4_scan_esds_payload
    b mp4_parse_esds.out
mp4_parse_esds.fail:
    mov w8, #-1
mp4_parse_esds.out:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// MediaSource (MSE) & Fragmented MP4 (fMP4: mvex/trex, moof/traf/trun/mdat)
// ============================================================================

// Internal: mse_free_slot(rdi=mse_slot_ptr)
mse_free_slot:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x0, [x19, #64]    // mov rdi, [rbx + MSE_VID_BGRA]
    ldr x1, [x19, #72]    // mov rsi, [rbx + MSE_VID_BGRA_ALLOC]
    cbz x0, mse_free_slot.f1
    call mem_free_pages
mse_free_slot.f1:
    ldr x0, [x19, #80]    // mov rdi, [rbx + MSE_AUD_PCM]
    ldr x1, [x19, #88]    // mov rsi, [rbx + MSE_AUD_PCM_ALLOC]
    cbz x0, mse_free_slot.f2
    call mem_free_pages
mse_free_slot.f2:
    ldr x0, [x19, #96]    // mov rdi, [rbx + MSE_AAC_CTX]
    cbz x0, mse_free_slot.clr
    adrp x8, aac_ctx_free
    add x8, x8, :lo12:aac_ctx_free
    cbz x8, mse_free_slot.clr
    callr x8
mse_free_slot.clr:
    mov x0, x19
    mov w1, #1024    // mov esi, MSE_SIZE
    call mem_zero
    mov w14, #-1    // mov dword [rbx + MSE_NODE_IDX], -1
    str w14, [x19, #4]
    ldr x19, [x28], #8
    return

// mse_create() -> eax (mse_id 0..7 or -1)
mse_create:
    adrp x4, g_mse_slots
    add x4, x4, :lo12:g_mse_slots
    mov w3, #0
mse_create.find:
    cmp w3, #8    // cmp ecx, MSE_MAX_SLOTS
    b.hs mse_create.full
    // cmp dword [r8 + MSE_ACTIVE], 0
    ldr w14, [x4]
    cbz w14, mse_create.init
    add x4, x4, #1024    // add r8, MSE_SIZE
    add w3, w3, #1
    b mse_create.find
mse_create.init:
    stp x4, x3, [x28, #-16]!
    mov x0, x4
    mov w1, #1024    // mov esi, MSE_SIZE
    call mem_zero
    ldp x4, x3, [x28], #16
    mov w14, #1    // mov dword [r8 + MSE_ACTIVE], 1
    str w14, [x4]
    mov w14, #-1    // mov dword [r8 + MSE_NODE_IDX], -1
    str w14, [x4, #4]
    mov w8, w3
    return
mse_create.full:
    mov w8, #-1
    return

// mse_close(edi=mse_id)
mse_close:
    cmp w0, #8    // cmp edi, MSE_MAX_SLOTS
    b.hs mse_close.ret
    mov w8, w0
    lsl x8, x8, #10
    adrp x0, g_mse_slots
    add x0, x0, :lo12:g_mse_slots
    add x0, x0, x8
    adrp x16, g_mse_cur_h264
    ldr w14, [x16, :lo12:g_mse_cur_h264]
    cmp w14, w0
    b.ne mse_close.go
    mov w14, #-1
    adrp x16, g_mse_cur_h264
    str w14, [x16, :lo12:g_mse_cur_h264]
mse_close.go:
    b mse_free_slot
mse_close.ret:
    return

// mse_reset_all()
mse_reset_all:
    stp x21, x19, [x28, #-16]!
    adrp x19, g_mse_slots
    add x19, x19, :lo12:g_mse_slots
    mov w21, #0
mse_reset_all.l:
    cmp w21, #8    // cmp r12d, MSE_MAX_SLOTS
    b.hs mse_reset_all.done
    mov x0, x19
    call mse_free_slot
    add x19, x19, #1024    // add rbx, MSE_SIZE
    add w21, w21, #1
    b mse_reset_all.l
mse_reset_all.done:
    mov w14, #-1
    adrp x16, g_mse_cur_h264
    str w14, [x16, :lo12:g_mse_cur_h264]
    ldp x21, x19, [x28], #16
    return

// Internal: mse_contains_ci(rdi=hay, rsi=hay_len, rdx=needle_cstr) -> eax (1/0)
mse_contains_ci:
// Compute needle len in r8
    mov w4, #0
mse_contains_ci.nlen:
    ldrb w14, [x2, x4]
    cbz w14, mse_contains_ci.scan
    add x4, x4, #1
    b mse_contains_ci.nlen
mse_contains_ci.scan:
    cmp x1, x4
    b.lo mse_contains_ci.no
    sub x1, x1, x4    // max start index
    mov w5, #0    // i = 0..rsi
mse_contains_ci.ol:
    cmp x5, x1
    b.hi mse_contains_ci.no
    add x10, x0, x5
    mov w9, #0
mse_contains_ci.il:
    cmp x9, x4
    b.hs mse_contains_ci.yes
    ldrb w8, [x10, x9]
    and w14, w8, #0xff
    cmp w14, #65
    b.lo mse_contains_ci.lc_ok
    and w14, w8, #0xff
    cmp w14, #90
    b.hi mse_contains_ci.lc_ok
    add w14, w8, #32
    bfi x8, x14, #0, #8
mse_contains_ci.lc_ok:
    and w14, w8, #0xff
    ldrb w15, [x2, x9]
    cmp w14, w15
    b.ne mse_contains_ci.on
    add x9, x9, #1
    b mse_contains_ci.il
mse_contains_ci.on:
    add x5, x5, #1
    b mse_contains_ci.ol
mse_contains_ci.yes:
    mov w8, #1
    return
mse_contains_ci.no:
    mov w8, #0
    return

// mse_is_type_supported(rdi=mime_ptr, rsi=mime_len) -> eax (1 yes, 0 no)
mse_is_type_supported:
    cbz x0, mse_is_type_supported.no
    cbz x1, mse_is_type_supported.no
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1

    adrp x2, mse_tok_vmp4
    add x2, x2, :lo12:mse_tok_vmp4
    call mse_contains_ci
    cbnz w8, mse_is_type_supported.yes
    mov x0, x19
    mov x1, x21
    adrp x2, mse_tok_amp4
    add x2, x2, :lo12:mse_tok_amp4
    call mse_contains_ci
    cbnz w8, mse_is_type_supported.yes
    mov x0, x19
    mov x1, x21
    adrp x2, mse_tok_avc1
    add x2, x2, :lo12:mse_tok_avc1
    call mse_contains_ci
    cbnz w8, mse_is_type_supported.yes
    mov x0, x19
    mov x1, x21
    adrp x2, mse_tok_mp4a
    add x2, x2, :lo12:mse_tok_mp4a
    call mse_contains_ci
    cbnz w8, mse_is_type_supported.yes
    mov x0, x19
    mov x1, x21
    adrp x2, mse_tok_webm
    add x2, x2, :lo12:mse_tok_webm
    call mse_contains_ci
    cbnz w8, mse_is_type_supported.yes
    mov x0, x19
    mov x1, x21
    adrp x2, mse_tok_vp8
    add x2, x2, :lo12:mse_tok_vp8
    call mse_contains_ci
    cbnz w8, mse_is_type_supported.yes
    mov w8, #0
    ldp x21, x19, [x28], #16
    return
mse_is_type_supported.yes:
    mov w8, #1
    ldp x21, x19, [x28], #16
    return
mse_is_type_supported.no:
    mov w8, #0
    return

// mse_bind_node(edi=mse_id, esi=node_idx)
mse_bind_node:
    cmp w0, #8    // cmp edi, MSE_MAX_SLOTS
    b.hs mse_bind_node.ret
    mov w8, w0
    lsl x8, x8, #10
    adrp x4, g_mse_slots
    add x4, x4, :lo12:g_mse_slots
    add x4, x4, x8
    // cmp dword [r8 + MSE_ACTIVE], 0
    ldr w14, [x4]
    cbz w14, mse_bind_node.ret
    str w1, [x4, #4]    // mov [r8 + MSE_NODE_IDX], esi
mse_bind_node.ret:
    return

// mse_find_by_node(edi=node_idx) -> eax (mse_id or -1)
mse_find_by_node:
    cmp w0, #0
    b.mi mse_find_by_node.none
    adrp x4, g_mse_slots
    add x4, x4, :lo12:g_mse_slots
    mov w3, #0
mse_find_by_node.l:
    cmp w3, #8    // cmp ecx, MSE_MAX_SLOTS
    b.hs mse_find_by_node.none
    // cmp dword [r8 + MSE_ACTIVE], 0
    ldr w14, [x4]
    cbz w14, mse_find_by_node.n
    ldr w14, [x4, #4]    // cmp [r8 + MSE_NODE_IDX], edi
    cmp w14, w0
    b.eq mse_find_by_node.found
mse_find_by_node.n:
    add x4, x4, #1024    // add r8, MSE_SIZE
    add w3, w3, #1
    b mse_find_by_node.l
mse_find_by_node.found:
    mov w8, w3
    return
mse_find_by_node.none:
    mov w8, #-1
    return

// mse_get_video_frame(edi=mse_id, rsi=out_bgra_ptr_ptr, rdx=out_w_ptr, rcx=out_h_ptr)
// -> eax (1 has_frame, 0 none)
mse_get_video_frame:
    cmp w0, #8    // cmp edi, MSE_MAX_SLOTS
    b.hs mse_get_video_frame.none
    mov w8, w0
    lsl x8, x8, #10
    adrp x4, g_mse_slots
    add x4, x4, :lo12:g_mse_slots
    add x4, x4, x8
    // cmp dword [r8 + MSE_ACTIVE], 0
    ldr w14, [x4]
    cbz w14, mse_get_video_frame.none
    // cmp dword [r8 + MSE_HAS_VID], 0
    ldr w14, [x4, #40]
    cbz w14, mse_get_video_frame.none
    cbz x1, mse_get_video_frame.nw
    ldr x8, [x4, #64]    // mov rax, [r8 + MSE_VID_BGRA]
    str x8, [x1]
mse_get_video_frame.nw:
    cbz x2, mse_get_video_frame.nh
    ldr w8, [x4, #32]    // mov eax, [r8 + MSE_VID_W]
    str w8, [x2]
mse_get_video_frame.nh:
    cbz x3, mse_get_video_frame.ok
    ldr w8, [x4, #36]    // mov eax, [r8 + MSE_VID_H]
    str w8, [x3]
mse_get_video_frame.ok:
    mov w8, #1
    return
mse_get_video_frame.none:
    mov w8, #0
    return

// mse_get_audio_pcm(edi=mse_id, rsi=out_pcm_ptr_ptr, rdx=out_samples_ptr, rcx=out_rate_ptr)
// -> eax (1 has_audio, 0 none)
mse_get_audio_pcm:
    cmp w0, #8    // cmp edi, MSE_MAX_SLOTS
    b.hs mse_get_audio_pcm.none
    mov w8, w0
    lsl x8, x8, #10
    adrp x4, g_mse_slots
    add x4, x4, :lo12:g_mse_slots
    add x4, x4, x8
    // cmp dword [r8 + MSE_ACTIVE], 0
    ldr w14, [x4]
    cbz w14, mse_get_audio_pcm.none
    // cmp dword [r8 + MSE_HAS_AUD], 0
    ldr w14, [x4, #60]
    cbz w14, mse_get_audio_pcm.none
    cbz x1, mse_get_audio_pcm.ns
    ldr x8, [x4, #80]    // mov rax, [r8 + MSE_AUD_PCM]
    str x8, [x1]
mse_get_audio_pcm.ns:
    cbz x2, mse_get_audio_pcm.nr
    ldr w8, [x4, #56]    // mov eax, [r8 + MSE_AUD_SAMPLES]
    str w8, [x2]
mse_get_audio_pcm.nr:
    cbz x3, mse_get_audio_pcm.ok
    ldr w8, [x4, #48]    // mov eax, [r8 + MSE_AUD_RATE]
    str w8, [x3]
mse_get_audio_pcm.ok:
    mov w8, #1
    return
mse_get_audio_pcm.none:
    mov w8, #0
    return

// Internal: mse_parse_moov(rdi=mse_slot, esi=mse_id, rdx=moov_pay, rcx=moov_end)
mse_parse_moov:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #192    // sub rsp, TP_SIZE + 32
// [rsp+0..159] = TrakParse
// [rsp+160] = mse_id (d), [rsp+164] = cur_tid (d)
// [rsp+168] = moov_pay (q), [rsp+176] = moov_end (q)

    mov x19, x0
    str w1, [x28, #160]
    str x2, [x28, #168]
    str x3, [x28, #176]

// Pass 1: parse trak boxes (tkhd track_id + mdia/stsd avcC & esds)
    mov x21, x2
    mov x22, x3
mse_parse_moov.trk_loop:
    cmp x21, x22
    b.hs mse_parse_moov.pass2_mvex
    mov x0, x21
    mov x1, x22
    call mp4_read_box
    cbz x8, mse_parse_moov.pass2_mvex
    mov x23, x2
    movz w13, #0x616b    // cmp ecx, FCC_TRAK
    movk w13, #0x7472, lsl #16
    cmp w3, w13
    b.ne mse_parse_moov.trk_next

    mov x0, x28
    mov w1, #160    // mov esi, TP_SIZE
    str x8, [x28, #-8]!
    call mem_zero
    ldr x8, [x28], #8
    str wzr, [x28, #164]

    add x24, x21, x8
    add x4, x21, x23
mse_parse_moov.tc_l:
    cmp x24, x4
    b.hs mse_parse_moov.tc_commit
    str x4, [x28, #-8]!
    mov x0, x24
    mov x1, x4
    call mp4_read_box
    ldr x4, [x28], #8
    cbz x8, mse_parse_moov.tc_commit
    movz w13, #0x6864    // cmp ecx, FCC_TKHD
    movk w13, #0x746b, lsl #16
    cmp w3, w13
    b.eq mse_parse_moov.tc_tkhd
    movz w13, #0x6961    // cmp ecx, FCC_MDIA
    movk w13, #0x6d64, lsl #16
    cmp w3, w13
    b.ne mse_parse_moov.tc_n
    stp x2, x4, [x28, #-16]!
    mov x0, x28
    add x0, x0, #16
    add x1, x24, x8
    add x2, x24, x2
    call mp4_parse_mdia
    ldp x2, x4, [x28], #16
    b mse_parse_moov.tc_n
mse_parse_moov.tc_tkhd:
// FullBox: v0 -> track_id at +12, v1 -> track_id at +20
    add x5, x24, x8
    mov x9, x2
    sub x9, x9, x8
    cmp x9, #16
    b.lo mse_parse_moov.tc_n
    ldrb w8, [x5]
    and w14, w8, #0xff
    cmp w14, #1
    b.eq mse_parse_moov.tk_v1
    ldr w8, [x5, #12]
    rev w8, w8
    str w8, [x28, #164]
    b mse_parse_moov.tc_n
mse_parse_moov.tk_v1:
    cmp x9, #24
    b.lo mse_parse_moov.tc_n
    ldr w8, [x5, #20]
    rev w8, w8
    str w8, [x28, #164]
mse_parse_moov.tc_n:
    add x24, x24, x2
    b mse_parse_moov.tc_l

mse_parse_moov.tc_commit:
    ldr w8, [x28]    // mov eax, [rsp + TP_HANDLER]
    movz w13, #0x6465    // cmp eax, FCC_VIDE
    movk w13, #0x7669, lsl #16
    cmp w8, w13
    b.eq mse_parse_moov.init_vid
    movz w13, #0x756e    // cmp eax, FCC_SOUN
    movk w13, #0x736f, lsl #16
    cmp w8, w13
    b.eq mse_parse_moov.init_aud
    b mse_parse_moov.trk_next

mse_parse_moov.init_vid:
    ldr x4, [x28, #16]    // mov r8, [rsp + TP_STSD_PTR]
    cbz x4, mse_parse_moov.trk_next
    ldr w5, [x28, #24]    // mov r9d, [rsp + TP_STSD_LEN]
    cmp w5, #16
    b.lo mse_parse_moov.trk_next
    add x24, x4, #8
    add x5, x4, x5
    mov x0, x24
    mov x1, x5
    call mp4_read_box
    cbz x8, mse_parse_moov.trk_next
    movz w13, #0x6331    // cmp ecx, FCC_AVC1
    movk w13, #0x6176, lsl #16
    cmp w3, w13
    b.eq mse_parse_moov.v_ent
    movz w13, #0x6333    // cmp ecx, FCC_AVC3
    movk w13, #0x6176, lsl #16
    cmp w3, w13
    b.ne mse_parse_moov.trk_next
mse_parse_moov.v_ent:
    cmp x2, #94
    b.lo mse_parse_moov.trk_next
    ldrh w8, [x24, #32]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    str w8, [x19, #32]    // mov [rbx + MSE_VID_W], eax
    ldrh w8, [x24, #34]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    str w8, [x19, #36]    // mov [rbx + MSE_VID_H], eax
    add x5, x24, x2
    add x24, x24, #86
mse_parse_moov.v_avcc:
    cmp x24, x5
    b.hs mse_parse_moov.trk_next
    str x5, [x28, #-8]!
    mov x0, x24
    mov x1, x5
    call mp4_read_box
    ldr x5, [x28], #8
    cbz x8, mse_parse_moov.trk_next
    movz w13, #0x6343    // cmp ecx, FCC_AVCC
    movk w13, #0x6176, lsl #16
    cmp w3, w13
    b.eq mse_parse_moov.v_got_avcc
    add x24, x24, x2
    b mse_parse_moov.v_avcc
mse_parse_moov.v_got_avcc:
    add x1, x24, x8
    sub x2, x2, x8
    cmp x2, #512    // cmp rdx, MSE_AVCC_MAX
    b.hi mse_parse_moov.trk_next
    str w2, [x19, #104]    // mov [rbx + MSE_AVCC_LEN], edx
    add x0, x19, #144    // lea rdi, [rbx + MSE_AVCC_BUF]
    call mem_copy
    ldr w8, [x28, #164]
    str w8, [x19, #8]    // mov [rbx + MSE_VID_TID], eax

// Initialize H.264 decoder & allocate BGRA frame buffer
    add x0, x19, #144    // lea rdi, [rbx + MSE_AVCC_BUF]
    ldr w1, [x19, #104]    // mov esi, [rbx + MSE_AVCC_LEN]
    call h264_init_avcc
    cbnz x8, mse_parse_moov.trk_next
    ldr w8, [x28, #160]
    adrp x16, g_mse_cur_h264
    str w8, [x16, :lo12:g_mse_cur_h264]
    mov w14, #-1
    adrp x16, g_mp4_cur_h264
    str w14, [x16, :lo12:g_mp4_cur_h264]
    add x0, x19, #32    // lea rdi, [rbx + MSE_VID_W]
    add x1, x19, #36    // lea rsi, [rbx + MSE_VID_H]
    call h264_get_dims

    ldr w8, [x19, #32]    // mov eax, [rbx + MSE_VID_W]
    ldr x14, [x19, #36]    // imul rax, [rbx + MSE_VID_H]
    mul x8, x14, x8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    cbz x8, mse_parse_moov.trk_next
    ldr x15, [x19, #72]    // cmp rax, [rbx + MSE_VID_BGRA_ALLOC]
    cmp x8, x15
    b.ls mse_parse_moov.trk_next
    str x8, [x28, #-8]!
    ldr x0, [x19, #64]    // mov rdi, [rbx + MSE_VID_BGRA]
    ldr x1, [x19, #72]    // mov rsi, [rbx + MSE_VID_BGRA_ALLOC]
    cbz x0, mse_parse_moov.v_alloc
    call mem_free_pages
mse_parse_moov.v_alloc:
    ldr x0, [x28]
    call mem_alloc_pages
    ldr x3, [x28], #8
    cbz x8, mse_parse_moov.trk_next
    str x8, [x19, #64]    // mov [rbx + MSE_VID_BGRA], rax
    str x3, [x19, #72]    // mov [rbx + MSE_VID_BGRA_ALLOC], rcx
    b mse_parse_moov.trk_next

mse_parse_moov.init_aud:
    ldr x4, [x28, #16]    // mov r8, [rsp + TP_STSD_PTR]
    cbz x4, mse_parse_moov.trk_next
    ldr w5, [x28, #24]    // mov r9d, [rsp + TP_STSD_LEN]
    cmp w5, #44
    b.lo mse_parse_moov.trk_next
    add x24, x4, #8
    ldr w8, [x24, #4]
    rev w8, w8
    movz w13, #0x3461    // cmp eax, FCC_MP4A
    movk w13, #0x6d70, lsl #16
    cmp w8, w13
    b.ne mse_parse_moov.trk_next
    ldr w8, [x28, #164]
    str w8, [x19, #12]    // mov [rbx + MSE_AUD_TID], eax
    ldr w8, [x24, #32]
    rev w8, w8
    lsr w8, w8, #16
    cbnz w8, mse_parse_moov.asr_ok
    mov w8, #44100
mse_parse_moov.asr_ok:
    str w8, [x19, #48]    // mov [rbx + MSE_AUD_RATE], eax
    ldrh w8, [x24, #24]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    str w8, [x19, #52]    // mov [rbx + MSE_AUD_CH], eax

// Extract ASC from esds
    ldr w8, [x24]
    rev w8, w8
    sub w3, w5, #8
    cmp w8, w3
    b.ls mse_parse_moov.a_esz
    mov w8, w3
mse_parse_moov.a_esz:
    sub x28, x28, #16
    mov x0, x24
    mov w1, w8
    mov x2, x28    // asc_ptr
    add x3, x28, #8    // asc_len
    call mp4_parse_esds
    ldr x1, [x28]
    ldr w2, [x28, #8]
    add x28, x28, #16
    cbnz w8, mse_parse_moov.trk_next
    cmp w2, #32
    b.hi mse_parse_moov.trk_next
    str w2, [x19, #108]    // mov [rbx + MSE_ASC_LEN], edx
    add x0, x19, #112    // lea rdi, [rbx + MSE_ASC_BUF]
    call mem_copy

// Allocate AAC ctx & init with ASC
    // cmp qword [rbx + MSE_AAC_CTX], 0
    ldr x14, [x19, #96]
    cbnz x14, mse_parse_moov.a_init_asc
    adrp x8, aac_ctx_new
    add x8, x8, :lo12:aac_ctx_new
    cbz x8, mse_parse_moov.trk_next
    callr x8
    cbz x8, mse_parse_moov.trk_next
    str x8, [x19, #96]    // mov [rbx + MSE_AAC_CTX], rax
mse_parse_moov.a_init_asc:
    adrp x8, aac_init_asc
    add x8, x8, :lo12:aac_init_asc
    cbz x8, mse_parse_moov.trk_next
    ldr x0, [x19, #96]    // mov rdi, [rbx + MSE_AAC_CTX]
    add x1, x19, #112    // lea rsi, [rbx + MSE_ASC_BUF]
    ldr w2, [x19, #108]    // mov edx, [rbx + MSE_ASC_LEN]
    callr x8
    adrp x8, aac_get_info
    add x8, x8, :lo12:aac_get_info
    cbz x8, mse_parse_moov.a_alloc_pcm
    ldr x0, [x19, #96]    // mov rdi, [rbx + MSE_AAC_CTX]
    add x1, x19, #48    // lea rsi, [rbx + MSE_AUD_RATE]
    add x2, x19, #52    // lea rdx, [rbx + MSE_AUD_CH]
    callr x8
mse_parse_moov.a_alloc_pcm:
    // cmp qword [rbx + MSE_AUD_PCM], 0
    ldr x14, [x19, #80]
    cbnz x14, mse_parse_moov.trk_next
    mov w0, #0x100000    // mov edi, MSE_PCM_CAP_BYTES
    call mem_alloc_pages
    cbz x8, mse_parse_moov.trk_next
    str x8, [x19, #80]    // mov [rbx + MSE_AUD_PCM], rax
    mov x14, #0x100000    // mov qword [rbx + MSE_AUD_PCM_ALLOC], MSE_PCM_CAP_BYTES
    str x14, [x19, #88]

mse_parse_moov.trk_next:
    add x21, x21, x23
    b mse_parse_moov.trk_loop

// Pass 2: parse mvex -> trex defaults
mse_parse_moov.pass2_mvex:
    ldr x21, [x28, #168]
    ldr x22, [x28, #176]
mse_parse_moov.mv_l:
    cmp x21, x22
    b.hs mse_parse_moov.done
    mov x0, x21
    mov x1, x22
    call mp4_read_box
    cbz x8, mse_parse_moov.done
    mov x23, x2
    movz w13, #0x6578    // cmp ecx, FCC_MVEX
    movk w13, #0x6d76, lsl #16
    cmp w3, w13
    b.ne mse_parse_moov.mv_n
    add x24, x21, x8
    add x4, x21, x23
mse_parse_moov.tx_l:
    cmp x24, x4
    b.hs mse_parse_moov.mv_n
    str x4, [x28, #-8]!
    mov x0, x24
    mov x1, x4
    call mp4_read_box
    ldr x4, [x28], #8
    cbz x8, mse_parse_moov.mv_n
    movz w13, #0x6578    // cmp ecx, FCC_TREX
    movk w13, #0x7472, lsl #16
    cmp w3, w13
    b.ne mse_parse_moov.tx_n
    mov x5, x2
    sub x5, x5, x8
    cmp x5, #24
    b.lo mse_parse_moov.tx_n
    add x5, x24, x8
    ldr w8, [x5, #4]
    rev w8, w8    // track_id
    ldr w3, [x5, #12]
    rev w3, w3    // default_sample_duration
    ldr w9, [x5, #16]
    rev w9, w9    // default_sample_size
    ldr w15, [x19, #8]    // cmp eax, [rbx + MSE_VID_TID]
    cmp w8, w15
    b.ne mse_parse_moov.tx_aud
    str w3, [x19, #16]    // mov [rbx + MSE_VID_DEF_DUR], ecx
    str w9, [x19, #20]    // mov [rbx + MSE_VID_DEF_SZ], r10d
    b mse_parse_moov.tx_n
mse_parse_moov.tx_aud:
    ldr w15, [x19, #12]    // cmp eax, [rbx + MSE_AUD_TID]
    cmp w8, w15
    b.ne mse_parse_moov.tx_n
    str w3, [x19, #24]    // mov [rbx + MSE_AUD_DEF_DUR], ecx
    str w9, [x19, #28]    // mov [rbx + MSE_AUD_DEF_SZ], r10d
mse_parse_moov.tx_n:
    add x24, x24, x2
    b mse_parse_moov.tx_l
mse_parse_moov.mv_n:
    add x21, x21, x23
    b mse_parse_moov.mv_l

mse_parse_moov.done:
    add x28, x28, #192    // add rsp, TP_SIZE + 32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: mse_parse_moof(rdi=mse_slot, esi=mse_id, rdx=moof_ptr, rcx=moof_end,
//                          r8=seg_buf_start, r9=seg_buf_end, [rbp+16]=mdat_pay_ptr)
mse_parse_moof:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88
// [rsp+0]  = mse_id (d), [rsp+4] = track_id (d)
// [rsp+8]  = moof_ptr (q), [rsp+16] = seg_start (q), [rsp+24] = seg_end (q)
// [rsp+32] = base_data_off (q), [rsp+40] = has_base_off (d), [rsp+44] = def_sz (d)
// [rsp+48] = traf_start (q), [rsp+56] = traf_end (q)
// [rsp+64] = trun_flags (d), [rsp+68] = sample_cnt (d)
// [rsp+72] = sample_ptr (q)

    mov x19, x0
    str w1, [x28]
    str x2, [x28, #8]
    str x4, [x28, #16]
    str x5, [x28, #24]

// Skip moof box header
    mov x0, x2
    mov x1, x3
    call mp4_read_box
    cbz x8, mse_parse_moof.done
    add x21, x2, x8    // Wait: rdx was clobbered by mp4_read_box! Use [rsp+8]!
    ldr x21, [x28, #8]
    add x21, x21, x8
    ldr x22, [x28, #8]
    add x22, x22, x2    // moof_end

mse_parse_moof.traf_loop:
    cmp x21, x22
    b.hs mse_parse_moof.done
    mov x0, x21
    mov x1, x22
    call mp4_read_box
    cbz x8, mse_parse_moof.done
    mov x23, x2
    movz w13, #0x6166    // cmp ecx, FCC_TRAF
    movk w13, #0x7472, lsl #16
    cmp w3, w13
    b.ne mse_parse_moof.traf_next

    add x24, x21, x8
    add x4, x21, x23
    str x24, [x28, #48]
    str x4, [x28, #56]
    str wzr, [x28, #4]    // track_id
    str xzr, [x28, #32]    // base_data_off
    str wzr, [x28, #40]    // has_base_off
    str wzr, [x28, #44]    // def_sz

// Pass 1 in traf: parse tfhd
mse_parse_moof.tfhd_scan:
    ldr x15, [x28, #56]
    cmp x24, x15
    b.hs mse_parse_moof.trun_scan_init
    mov x0, x24
    ldr x1, [x28, #56]
    call mp4_read_box
    cbz x8, mse_parse_moof.trun_scan_init
    movz w13, #0x6864    // cmp ecx, FCC_TFHD
    movk w13, #0x7466, lsl #16
    cmp w3, w13
    b.ne mse_parse_moof.tfhd_next
    add x4, x24, x8
    add x5, x24, x2
    add x8, x4, #8
    cmp x8, x5
    b.hi mse_parse_moof.tfhd_next
    ldr w3, [x4]
    rev w3, w3
    and w3, w3, #0xffffff    // tfhd flags
    ldr w8, [x4, #4]
    rev w8, w8
    str w8, [x28, #4]    // track_id
// Load trex default_sample_size first
    ldr w15, [x19, #8]    // cmp eax, [rbx + MSE_VID_TID]
    cmp w8, w15
    b.ne mse_parse_moof.tf_aud_def
    ldr w8, [x19, #20]    // mov eax, [rbx + MSE_VID_DEF_SZ]
    str w8, [x28, #44]
    b mse_parse_moof.tf_flds
mse_parse_moof.tf_aud_def:
    ldr w15, [x19, #12]    // cmp eax, [rbx + MSE_AUD_TID]
    cmp w8, w15
    b.ne mse_parse_moof.tf_flds
    ldr w8, [x19, #28]    // mov eax, [rbx + MSE_AUD_DEF_SZ]
    str w8, [x28, #44]
mse_parse_moof.tf_flds:
    add x4, x4, #8
    tst w3, #0x1    // base_data_offset_present
    b.eq mse_parse_moof.tf_sdi
    add x8, x4, #8
    cmp x8, x5
    b.hi mse_parse_moof.trun_scan_init
    ldr x8, [x4]
    rev x8, x8
    str x8, [x28, #32]
    mov w14, #1
    str w14, [x28, #40]
    add x4, x4, #8
mse_parse_moof.tf_sdi:
    tst w3, #0x2    // sample_description_index
    b.eq mse_parse_moof.tf_dur
    add x4, x4, #4
mse_parse_moof.tf_dur:
    tst w3, #0x8    // default_sample_duration
    b.eq mse_parse_moof.tf_sz
    add x4, x4, #4
mse_parse_moof.tf_sz:
    tst w3, #0x10    // default_sample_size
    b.eq mse_parse_moof.trun_scan_init
    add x8, x4, #4
    cmp x8, x5
    b.hi mse_parse_moof.trun_scan_init
    ldr w8, [x4]
    rev w8, w8
    str w8, [x28, #44]
    b mse_parse_moof.trun_scan_init
mse_parse_moof.tfhd_next:
    add x24, x24, x2
    b mse_parse_moof.tfhd_scan

// Pass 2 in traf: parse all trun boxes and decode samples!
mse_parse_moof.trun_scan_init:
    ldr x24, [x28, #48]
mse_parse_moof.trun_scan:
    ldr x15, [x28, #56]
    cmp x24, x15
    b.hs mse_parse_moof.traf_next
    mov x0, x24
    ldr x1, [x28, #56]
    call mp4_read_box
    cbz x8, mse_parse_moof.traf_next
    str x2, [x28, #-8]!    // save box_size
    movz w13, #0x756e    // cmp ecx, FCC_TRUN
    movk w13, #0x7472, lsl #16
    cmp w3, w13
    b.ne mse_parse_moof.trun_next
    add x4, x24, x8
    add x5, x24, x2
    add x8, x4, #8
    cmp x8, x5
    b.hi mse_parse_moof.trun_next

    ldr w3, [x4]
    rev w3, w3
    and w3, w3, #0xffffff    // trun flags
    str w3, [x28, #72]
    ldr w8, [x4, #4]
    rev w8, w8    // sample_count
    str w8, [x28, #76]
    add x4, x4, #8

// Compute base sample_ptr
    ldr x9, [x20, #16]    // fallback = mdat_pay_ptr
    tst w3, #0x1    // data_offset_present
    b.eq mse_parse_moof.tr_fsf
    add x8, x4, #4
    cmp x8, x5
    b.hi mse_parse_moof.trun_next
    ldr w8, [x4]
    rev w8, w8
    sxtw x8, w8    // signed data_offset
    add x4, x4, #4
    ldr x9, [x28, #16]    // moof_ptr
    ldr w14, [x28, #48]
    cbz w14, mse_parse_moof.tr_add_off
    ldr x9, [x28, #24]    // seg_start + base_data_off
    ldr x15, [x28, #40]
    add x9, x9, x15
mse_parse_moof.tr_add_off:
    add x9, x9, x8
mse_parse_moof.tr_fsf:
    str x9, [x28, #80]    // sample_ptr
    tst w3, #0x4    // first_sample_flags_present
    b.eq mse_parse_moof.tr_samps
    add x4, x4, #4

mse_parse_moof.tr_samps:
// Decode each sample in trun! (r8=entry_ptr, r9=trun_end)
    mov w10, #0    // i = 0..sample_cnt-1
mse_parse_moof.samp_loop:
    ldr w15, [x28, #76]
    cmp w10, w15
    b.hs mse_parse_moof.trun_next
    ldr w3, [x28, #72]    // trun flags
    tst w3, #0x100    // sample_duration
    b.eq mse_parse_moof.s_sz
    add x4, x4, #4
mse_parse_moof.s_sz:
    ldr w2, [x28, #52]    // default_sample_size
    tst w3, #0x200    // sample_size_present
    b.eq mse_parse_moof.s_fl
    add x8, x4, #4
    cmp x8, x5
    b.hi mse_parse_moof.trun_next
    ldr w2, [x4]
    rev w2, w2
    add x4, x4, #4
mse_parse_moof.s_fl:
    tst w3, #0x400    // sample_flags
    b.eq mse_parse_moof.s_cto
    add x4, x4, #4
mse_parse_moof.s_cto:
    tst w3, #0x800    // sample_composition_time_offset
    b.eq mse_parse_moof.s_dec
    add x4, x4, #4

mse_parse_moof.s_dec:
    ldr x9, [x28, #80]    // sample_ptr
    cbz x9, mse_parse_moof.s_adv
    cbz w2, mse_parse_moof.s_adv
    ldr x15, [x28, #24]    // >= seg_start
    cmp x9, x15
    b.lo mse_parse_moof.s_adv
    add x8, x9, x2
    ldr x15, [x28, #32]    // <= seg_end
    cmp x8, x15
    b.hi mse_parse_moof.s_adv

    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    str x2, [x28, #-8]!

    ldr w8, [x28, #52]    // track_id
    ldr w15, [x19, #8]    // cmp eax, [rbx + MSE_VID_TID]
    cmp w8, w15
    b.eq mse_parse_moof.dec_vid_s
    ldr w15, [x19, #12]    // cmp eax, [rbx + MSE_AUD_TID]
    cmp w8, w15
    b.eq mse_parse_moof.dec_aud_s
    b mse_parse_moof.s_pop

mse_parse_moof.dec_vid_s:
    // cmp qword [rbx + MSE_VID_BGRA], 0
    ldr x14, [x19, #64]
    cbz x14, mse_parse_moof.s_pop
    ldr w8, [x28, #48]    // mse_id
    adrp x16, g_mse_cur_h264
    ldr w14, [x16, :lo12:g_mse_cur_h264]
    cmp w14, w8
    b.eq mse_parse_moof.dv_go
    stp x2, x9, [x28, #-16]!
    add x0, x19, #144    // lea rdi, [rbx + MSE_AVCC_BUF]
    ldr w1, [x19, #104]    // mov esi, [rbx + MSE_AVCC_LEN]
    call h264_init_avcc
    ldp x2, x9, [x28], #16
    cbnz x8, mse_parse_moof.s_pop
    ldr w8, [x28, #48]
    adrp x16, g_mse_cur_h264
    str w8, [x16, :lo12:g_mse_cur_h264]
    mov w14, #-1
    adrp x16, g_mp4_cur_h264
    str w14, [x16, :lo12:g_mp4_cur_h264]
mse_parse_moof.dv_go:
    mov x0, x9
    mov w1, w2
    ldr x2, [x19, #64]    // mov rdx, [rbx + MSE_VID_BGRA]
    ldr w3, [x19, #32]    // mov ecx, [rbx + MSE_VID_W]
    ldr w4, [x19, #36]    // mov r8d, [rbx + MSE_VID_H]
    call h264_decode_nal_stream
    cbnz x8, mse_parse_moof.s_pop
    mov w14, #1    // mov dword [rbx + MSE_HAS_VID], 1
    str w14, [x19, #40]
    ldr w14, [x19, #44]    // inc dword [rbx + MSE_VID_FRAMES]
    add w14, w14, #1
    str w14, [x19, #44]
    b mse_parse_moof.s_pop

mse_parse_moof.dec_aud_s:
    // cmp qword [rbx + MSE_AAC_CTX], 0
    ldr x14, [x19, #96]
    cbz x14, mse_parse_moof.s_pop
    // cmp qword [rbx + MSE_AUD_PCM], 0
    ldr x14, [x19, #80]
    cbz x14, mse_parse_moof.s_pop
    adrp x8, aac_decode_frame
    add x8, x8, :lo12:aac_decode_frame
    cbz x8, mse_parse_moof.s_pop
    ldr w3, [x19, #56]    // mov ecx, [rbx + MSE_AUD_SAMPLES]
    mov w4, #0x80000    // mov r8d, MSE_PCM_CAP_BYTES / 2
    sub w4, w4, w3
    cmp w4, #2048
    b.lt mse_parse_moof.s_pop
    ldr x0, [x19, #96]    // mov rdi, [rbx + MSE_AAC_CTX]
    mov x1, x9
// edx already has sample_size
    ldr x5, [x19, #80]    // mov r9, [rbx + MSE_AUD_PCM]
    add x3, x5, x3, lsl #1
    callr x8
    cmp w8, #0
    b.le mse_parse_moof.s_pop
    ldr w14, [x19, #56]    // add [rbx + MSE_AUD_SAMPLES], eax
    add w14, w14, w8
    str w14, [x19, #56]
    mov w14, #1    // mov dword [rbx + MSE_HAS_AUD], 1
    str w14, [x19, #60]

mse_parse_moof.s_pop:
    ldp x2, x10, [x28], #16
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
mse_parse_moof.s_adv:
    ldr x14, [x28, #80]
    add x14, x14, x2
    str x14, [x28, #80]
    add w10, w10, #1
    b mse_parse_moof.samp_loop

mse_parse_moof.trun_next:
    ldr x2, [x28], #8
    add x24, x24, x2
    b mse_parse_moof.trun_scan

mse_parse_moof.traf_next:
    add x21, x21, x23
    b mse_parse_moof.traf_loop

mse_parse_moof.done:
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// mse_append_buffer(edi=mse_id, rsi=data_ptr, rdx=data_len) -> eax (0 ok, -1 err)
// Feeds fMP4 init segment (ftyp+moov) and/or media segments (moof+mdat).
// ============================================================================
mse_append_buffer:
    cmp w0, #8    // cmp edi, MSE_MAX_SLOTS
    b.hs mse_append_buffer.fail_early
    cbz x1, mse_append_buffer.fail_early
    cmp x2, #8
    b.lo mse_append_buffer.fail_early

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40
// [rsp+0]  = mse_id (d), [rsp+4] = parsed_any (d)
// [rsp+8]  = seg_start (q), [rsp+16] = seg_end (q)

    str w0, [x28]
    str wzr, [x28, #4]
    str x1, [x28, #8]
    add x22, x1, x2
    str x22, [x28, #16]

    mov w8, w0
    lsl x8, x8, #10
    adrp x19, g_mse_slots
    add x19, x19, :lo12:g_mse_slots
    add x19, x19, x8
    // cmp dword [rbx + MSE_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, mse_append_buffer.fail

    mov x21, x1    // cur box ptr
mse_append_buffer.box_loop:
    cmp x21, x22
    b.hs mse_append_buffer.finish
    mov x0, x21
    mov x1, x22
    call mp4_read_box
    cbz x8, mse_append_buffer.finish
    mov x23, x2    // box_size
    movz w13, #0x7970    // cmp ecx, FCC_FTYP
    movk w13, #0x6674, lsl #16
    cmp w3, w13
    b.eq mse_append_buffer.b_ok
    movz w13, #0x6f76    // cmp ecx, FCC_MOOV
    movk w13, #0x6d6f, lsl #16
    cmp w3, w13
    b.eq mse_append_buffer.b_moov
    movz w13, #0x6f66    // cmp ecx, FCC_MOOF
    movk w13, #0x6d6f, lsl #16
    cmp w3, w13
    b.eq mse_append_buffer.b_moof
    movz w13, #0x6174    // cmp ecx, FCC_MDAT
    movk w13, #0x6d64, lsl #16
    cmp w3, w13
    b.eq mse_append_buffer.b_ok
    b mse_append_buffer.box_next

mse_append_buffer.b_ok:
    mov w14, #1
    str w14, [x28, #4]
    b mse_append_buffer.box_next

mse_append_buffer.b_moov:
    mov w14, #1
    str w14, [x28, #4]
    mov x0, x19
    ldr w1, [x28]
    add x2, x21, x8
    add x3, x21, x23
    call mse_parse_moov
    b mse_append_buffer.box_next

mse_append_buffer.b_moof:
    mov w14, #1
    str w14, [x28, #4]
// Peek following box for mdat payload fallback
    mov w24, #0
    add x0, x21, x23
    cmp x0, x22
    b.hs mse_append_buffer.call_moof
    mov x1, x22
    call mp4_read_box
    cbz x8, mse_append_buffer.call_moof
    movz w13, #0x6174    // cmp ecx, FCC_MDAT
    movk w13, #0x6d64, lsl #16
    cmp w3, w13
    b.ne mse_append_buffer.call_moof
    add x24, x21, x23
    add x24, x24, x8    // mdat_pay_ptr
mse_append_buffer.call_moof:
    str x24, [x28, #-8]!    // [rbp+16] = mdat_pay_ptr
    mov x0, x19
    ldr w1, [x28, #8]
    mov x2, x21    // moof_ptr
    add x3, x21, x23    // moof_end
    ldr x4, [x28, #16]    // seg_start
    ldr x5, [x28, #24]    // seg_end
    call mse_parse_moof
    add x28, x28, #8

mse_append_buffer.box_next:
    add x21, x21, x23
    b mse_append_buffer.box_loop

mse_append_buffer.finish:
    ldr w14, [x28, #4]
    cbz w14, mse_append_buffer.fail
    mov w8, #0
    b mse_append_buffer.out
mse_append_buffer.fail:
    mov w8, #-1
mse_append_buffer.out:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
mse_append_buffer.fail_early:
    mov w8, #-1
    return

