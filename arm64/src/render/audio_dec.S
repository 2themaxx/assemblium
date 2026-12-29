// Translated from src/render/audio_dec.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/audio_dec.asm - Pure x86-64 Audio Track Decoder (WAV, MP4 PCM/G.711/IMA-ADPCM/AAC)
// Decodes RIFF/WAVE (PCM 8/16-bit, G.711 u-law/A-law, IMA ADPCM) and ISO-BMFF MP4
// audio chunks (sowt, twos, lpcm, ipcm, raw , ulaw, alaw, ima4, mp4a) into interleaved
// s16le stereo PCM ready for raw Linux ALSA playback via alsa_write_pcm.
// Zero C, zero libc, zero external libraries.

.section .rodata, "a", %progbits
.balign 4
.balign 4
// IMA ADPCM step size table (89 entries, int16)
ima_step_table:
    .hword 7, 8, 9, 10, 11, 12, 13, 14, 16, 17
    .hword 19, 21, 23, 25, 28, 31, 34, 37, 41, 45
    .hword 50, 55, 60, 66, 73, 80, 88, 97, 107, 118
    .hword 130, 143, 157, 173, 190, 209, 230, 253, 279, 307
    .hword 337, 371, 408, 449, 494, 544, 598, 658, 724, 796
    .hword 876, 963, 0x424, 0x48e, 0x502, 0x583, 0x610, 0x6ab, 0x756, 0x812
    .hword 0x8e0, 0x9c3, 0xabd, 0xbd0, 0xcff, 0xe4c, 0xfba, 0x114c, 0x1307, 0x14ee
    .hword 0x1706, 0x1954, 0x1bdc, 0x1ea5, 0x21b6, 0x2515, 0x28ca, 0x2cdf, 0x315b, 0x364b
    .hword 0x3bb9, 0x41b2, 0x4844, 0x4f7e, 0x5771, 0x602f, 0x69ce, 0x7462, 0x7fff

// IMA ADPCM index adjustment table (16 entries, int8)
ima_index_table:
    .byte -1, -1, -1, -1, 2, 4, 6, 8
    .byte -1, -1, -1, -1, 2, 4, 6, 8

.section .text, "ax", %progbits
.balign 16

.global audio_dec_wav
.global audio_dec_mp4_chunk
.global audio_dec_push_alsa
.global audio_dec_aac_init

// ============================================================================
// audio_dec_aac_init(rdi=asc_ptr, esi=asc_len) -> eax (0 ok, -1 err)
// Configures the default AAC-LC decoder context with AudioSpecificConfig (esds).
// ============================================================================
audio_dec_aac_init:
    adrp x8, aac_init_asc
    add x8, x8, :lo12:aac_init_asc
    cbz x8, audio_dec_aac_init.no_aac
    mov w2, w1
    mov x1, x0
    mov w0, #0    // default ctx
    br x8
audio_dec_aac_init.no_aac:
    mov w8, #0
    return

// ============================================================================
// Internal: g711_ulaw_to_s16(edi=u8) -> ax (int16)
// Exact ITU-T G.711 mu-law expansion (zero lookup table).
// ============================================================================
g711_ulaw_to_s16:
    mvn w0, w0
    and w0, w0, #0xff
    mov w3, w0
    lsr w3, w3, #4
    and w3, w3, #0x7    // exp = (~b >> 4) & 7
    mov w8, w0
    and w8, w8, #0xf    // mant = ~b & 0x0F
    lsl w8, w8, #3
    add w8, w8, #132
    lsl w8, w8, w3
    sub w8, w8, #132
    tst w0, #0x80
    b.eq g711_ulaw_to_s16.pos
    neg w8, w8
g711_ulaw_to_s16.pos:
    return

// ============================================================================
// Internal: g711_alaw_to_s16(edi=u8) -> ax (int16)
// Exact ITU-T G.711 A-law expansion (zero lookup table).
// ============================================================================
g711_alaw_to_s16:
    mov w13, #85
    eor w0, w0, w13
    and w0, w0, #0xff
    mov w3, w0
    lsr w3, w3, #4
    and w3, w3, #0x7    // exp
    mov w8, w0
    and w8, w8, #0xf    // mant
    lsl w8, w8, #4
    cbnz w3, g711_alaw_to_s16.exp_nz
    add w8, w8, #8
    b g711_alaw_to_s16.sign
g711_alaw_to_s16.exp_nz:
    add w8, w8, #264
    sub w3, w3, #1
    lsl w8, w8, w3
g711_alaw_to_s16.sign:
    tst w0, #0x80
    b.ne g711_alaw_to_s16.done
    neg w8, w8
g711_alaw_to_s16.done:
    return

// ============================================================================
// Internal: ima_decode_nibble(edi=nibble(0..15), rsi=pred_i32_ptr, rdx=idx_i32_ptr)
// -> eax = new clamped int16 sample
// ============================================================================
ima_decode_nibble:
    ldr w3, [x2]    // step_index (0..88)
    cmp w3, #0
    b.ge ima_decode_nibble.idx_lo
    mov w3, #0
ima_decode_nibble.idx_lo:
    cmp w3, #88
    b.le ima_decode_nibble.idx_ok
    mov w3, #88
ima_decode_nibble.idx_ok:
    adrp x4, ima_step_table
    add x4, x4, :lo12:ima_step_table
    ldrh w5, [x4, x3, lsl #1]    // step
    mov w9, w5
    lsr w9, w9, #3    // diff = step >> 3
    tst w0, #0x4
    b.eq ima_decode_nibble.b2
    add w9, w9, w5
ima_decode_nibble.b2:
    tst w0, #0x2
    b.eq ima_decode_nibble.b1
    mov w8, w5
    lsr w8, w8, #1
    add w9, w9, w8
ima_decode_nibble.b1:
    tst w0, #0x1
    b.eq ima_decode_nibble.sgn
    mov w8, w5
    lsr w8, w8, #2
    add w9, w9, w8
ima_decode_nibble.sgn:
    ldr w8, [x1]    // predictor
    tst w0, #0x8
    b.eq ima_decode_nibble.add_d
    sub w8, w8, w9
    b ima_decode_nibble.clamp
ima_decode_nibble.add_d:
    add w8, w8, w9
ima_decode_nibble.clamp:
    mov w13, #32767
    cmp w8, w13
    b.le ima_decode_nibble.cl_lo
    mov w8, #32767
ima_decode_nibble.cl_lo:
    cmn w8, #32768
    b.ge ima_decode_nibble.cl_ok
    mov w8, #-32768
ima_decode_nibble.cl_ok:
    str w8, [x1]
    adrp x4, ima_index_table
    add x4, x4, :lo12:ima_index_table
    and w0, w0, #0xf
    ldrsb w5, [x4, x0]
    add w3, w3, w5
    cmp w3, #0
    b.ge ima_decode_nibble.ni_lo
    mov w3, #0
ima_decode_nibble.ni_lo:
    cmp w3, #88
    b.le ima_decode_nibble.ni_ok
    mov w3, #88
ima_decode_nibble.ni_ok:
    str w3, [x2]
    return

// ============================================================================
// audio_dec_wav(rdi=data, esi=len, rdx=out_pcm_ptr, ecx=max_frames,
//               r8=out_rate_ptr, r9=out_ch_ptr) -> rax (decoded stereo frames or -1)
// Decodes RIFF/WAVE (PCM 8/16-bit, G.711 u-law/A-law, IMA ADPCM) into
// interleaved s16le stereo PCM.
// ============================================================================
audio_dec_wav:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104
// Stack locals:
// [rsp + 0]  = out_pcm_ptr (qword)
// [rsp + 8]  = max_frames (dword)
// [rsp + 12] = fmt_tag (dword)
// [rsp + 16] = channels (dword)
// [rsp + 20] = sample_rate (dword)
// [rsp + 24] = block_align (dword)
// [rsp + 28] = bits_per_sample (dword)
// [rsp + 32] = data_ptr (qword)
// [rsp + 40] = data_len (dword)
// [rsp + 44] = has_fmt (dword)
// [rsp + 48] = out_rate_ptr (qword)
// [rsp + 56] = out_ch_ptr (qword)
// [rsp + 64] = pred_L (dword)
// [rsp + 68] = idx_L (dword)
// [rsp + 72] = pred_R (dword)
// [rsp + 76] = idx_R (dword)
// [rsp + 80] = frames_out (dword)

    cbz x0, audio_dec_wav.fail
    cbz x2, audio_dec_wav.fail
    cmp w1, #44
    b.lt audio_dec_wav.fail
    cmp w3, #0
    b.le audio_dec_wav.fail

// Verify "RIFF" and "WAVE"
    ldr w14, [x0]    // "RIFF"
    movz w13, #0x4952
    movk w13, #0x4646, lsl #16
    cmp w14, w13
    b.ne audio_dec_wav.fail
    ldr w14, [x0, #8]    // "WAVE"
    movz w13, #0x4157
    movk w13, #0x4556, lsl #16
    cmp w14, w13
    b.ne audio_dec_wav.fail

    str x2, [x28]
    str w3, [x28, #8]
    str xzr, [x28, #32]
    str wzr, [x28, #40]
    str wzr, [x28, #44]
    str x4, [x28, #48]
    str x5, [x28, #56]
    str wzr, [x28, #80]

    mov x19, x0
    mov w8, w1
    add x21, x0, x8    // buf_end
    add x19, x19, #12    // first chunk after RIFF/size/WAVE

audio_dec_wav.chunk_loop:
    add x8, x19, #8
    cmp x8, x21
    b.hi audio_dec_wav.chunks_done
    ldr w22, [x19]    // chunk_id
    ldr w23, [x19, #4]    // chunk_size (u32)
    add x19, x19, #8
    mov x8, x21
    sub x8, x8, x19
    cmp x23, x8
    b.ls audio_dec_wav.sz_ok
    mov x23, x8    // clamp truncated final chunk safely
audio_dec_wav.sz_ok:
    movz w13, #0x6d66    // "fmt "
    movk w13, #0x2074, lsl #16
    cmp w22, w13
    b.eq audio_dec_wav.parse_fmt
    movz w13, #0x6164    // "data"
    movk w13, #0x6174, lsl #16
    cmp w22, w13
    b.eq audio_dec_wav.parse_data
    b audio_dec_wav.next_chunk

audio_dec_wav.parse_fmt:
    cmp x23, #16
    b.lo audio_dec_wav.next_chunk
    ldrh w8, [x19]    // wFormatTag
    str w8, [x28, #12]
    ldrh w8, [x19, #2]    // nChannels
    str w8, [x28, #16]
    ldr w8, [x19, #4]    // nSamplesPerSec
    str w8, [x28, #20]
    ldrh w8, [x19, #12]    // nBlockAlign
    str w8, [x28, #24]
    ldrh w8, [x19, #14]    // wBitsPerSample
    str w8, [x28, #28]
    mov w14, #1
    str w14, [x28, #44]
    b audio_dec_wav.next_chunk

audio_dec_wav.parse_data:
    str x19, [x28, #32]
    str w23, [x28, #40]

audio_dec_wav.next_chunk:
    add x19, x19, x23
    tst x23, #0x1
    b.eq audio_dec_wav.chunk_loop
    add x19, x19, #1    // RIFF word-alignment pad
    b audio_dec_wav.chunk_loop

audio_dec_wav.chunks_done:
    ldr w14, [x28, #44]
    cbz w14, audio_dec_wav.fail
    ldr x19, [x28, #32]    // data_ptr
    cbz x19, audio_dec_wav.fail
    ldr w21, [x28, #40]    // data_len
    ldr w8, [x28, #16]    // channels
    cmp w8, #1
    b.eq audio_dec_wav.ch_valid
    cmp w8, #2
    b.ne audio_dec_wav.fail
audio_dec_wav.ch_valid:
// Write out_rate / out_ch if pointers provided
    ldr x4, [x28, #48]
    cbz x4, audio_dec_wav.no_rate
    ldr w8, [x28, #20]
    str w8, [x4]
audio_dec_wav.no_rate:
    ldr x5, [x28, #56]
    cbz x5, audio_dec_wav.no_ch
    ldr w8, [x28, #16]
    str w8, [x5]
audio_dec_wav.no_ch:

    ldr x22, [x28]    // out_pcm_ptr
    ldr w23, [x28, #8]    // max_frames
    mov w24, #0    // frames_out = 0
    ldr w8, [x28, #12]    // fmt_tag
    cmp w8, #1    // PCM
    b.eq audio_dec_wav.wav_pcm
    cmp w8, #6    // A-law
    b.eq audio_dec_wav.wav_alaw
    cmp w8, #7    // mu-law
    b.eq audio_dec_wav.wav_ulaw
    cmp w8, #17    // IMA ADPCM
    b.eq audio_dec_wav.wav_ima
    b audio_dec_wav.fail

// --- WAV Format 1: PCM (8-bit unsigned or 16-bit signed, mono/stereo) ---
audio_dec_wav.wav_pcm:
    ldr w8, [x28, #28]    // bits_per_sample
    cmp w8, #16
    b.eq audio_dec_wav.wav_pcm16
    cmp w8, #8
    b.eq audio_dec_wav.wav_pcm8
    b audio_dec_wav.fail

audio_dec_wav.wav_pcm16:
    ldr w14, [x28, #16]
    cmp w14, #2
    b.eq audio_dec_wav.wav_pcm16_st
// Mono 16-bit -> stereo
audio_dec_wav.pcm16_m_loop:
    cmp w24, w23
    b.hs audio_dec_wav.ok
    cmp w21, #2
    b.lo audio_dec_wav.ok
    ldrh w8, [x19]
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add x19, x19, #2
    sub w21, w21, #2
    add w24, w24, #1
    b audio_dec_wav.pcm16_m_loop

audio_dec_wav.wav_pcm16_st:
audio_dec_wav.pcm16_s_loop:
    cmp w24, w23
    b.hs audio_dec_wav.ok
    cmp w21, #4
    b.lo audio_dec_wav.ok
    ldr w8, [x19]
    str w8, [x22, x24, lsl #2]
    add x19, x19, #4
    sub w21, w21, #4
    add w24, w24, #1
    b audio_dec_wav.pcm16_s_loop

audio_dec_wav.wav_pcm8:
    ldr w14, [x28, #16]
    cmp w14, #2
    b.eq audio_dec_wav.wav_pcm8_st
audio_dec_wav.pcm8_m_loop:
    cmp w24, w23
    b.hs audio_dec_wav.ok
    cmp w21, #1
    b.lo audio_dec_wav.ok
    ldrb w8, [x19]
    sub w8, w8, #128
    lsl w8, w8, #8
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add x19, x19, #1
    sub w21, w21, #1
    add w24, w24, #1
    b audio_dec_wav.pcm8_m_loop

audio_dec_wav.wav_pcm8_st:
audio_dec_wav.pcm8_s_loop:
    cmp w24, w23
    b.hs audio_dec_wav.ok
    cmp w21, #2
    b.lo audio_dec_wav.ok
    ldrb w8, [x19]
    sub w8, w8, #128
    lsl w8, w8, #8
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    ldrb w8, [x19, #1]
    sub w8, w8, #128
    lsl w8, w8, #8
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add x19, x19, #2
    sub w21, w21, #2
    add w24, w24, #1
    b audio_dec_wav.pcm8_s_loop

// --- WAV Format 6/7: G.711 A-law / mu-law ---
audio_dec_wav.wav_alaw:
    mov w3, #1
    b audio_dec_wav.wav_g711
audio_dec_wav.wav_ulaw:
    mov w3, #0
audio_dec_wav.wav_g711:
    str w3, [x28, #12]    // 1=alaw, 0=ulaw
audio_dec_wav.g711_loop:
    cmp w24, w23
    b.hs audio_dec_wav.ok
    ldr w14, [x28, #16]
    cmp w14, #2
    b.eq audio_dec_wav.g711_st
    cmp w21, #1
    b.lo audio_dec_wav.ok
    ldrb w0, [x19]
    ldr w14, [x28, #12]
    cbz w14, audio_dec_wav.g711_m_u
    call g711_alaw_to_s16
    b audio_dec_wav.g711_m_wr
audio_dec_wav.g711_m_u:
    call g711_ulaw_to_s16
audio_dec_wav.g711_m_wr:
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add x19, x19, #1
    sub w21, w21, #1
    add w24, w24, #1
    b audio_dec_wav.g711_loop

audio_dec_wav.g711_st:
    cmp w21, #2
    b.lo audio_dec_wav.ok
    ldrb w0, [x19]
    ldr w14, [x28, #12]
    cbz w14, audio_dec_wav.g711_sl_u
    call g711_alaw_to_s16
    b audio_dec_wav.g711_sl_wr
audio_dec_wav.g711_sl_u:
    call g711_ulaw_to_s16
audio_dec_wav.g711_sl_wr:
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    ldrb w0, [x19, #1]
    ldr w14, [x28, #12]
    cbz w14, audio_dec_wav.g711_sr_u
    call g711_alaw_to_s16
    b audio_dec_wav.g711_sr_wr
audio_dec_wav.g711_sr_u:
    call g711_ulaw_to_s16
audio_dec_wav.g711_sr_wr:
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add x19, x19, #2
    sub w21, w21, #2
    add w24, w24, #1
    b audio_dec_wav.g711_loop

// --- WAV Format 17: Microsoft IMA ADPCM ---
audio_dec_wav.wav_ima:
    ldr w8, [x28, #24]    // block_align
    ldr w14, [x28, #16]
    cmp w14, #2
    b.eq audio_dec_wav.ima_stereo
// Mono IMA ADPCM: 4-byte header + (block_align - 4) bytes of nibbles
    cmp w8, #4
    b.lo audio_dec_wav.fail
audio_dec_wav.ima_m_blk:
    cmp w24, w23
    b.hs audio_dec_wav.ok
    cmp w21, #4
    b.lo audio_dec_wav.ok
    ldr w3, [x28, #24]
    cmp w3, w21
    b.ls audio_dec_wav.ima_m_bsz
    mov w3, w21
audio_dec_wav.ima_m_bsz:
    ldrsh w8, [x19]
    str w8, [x28, #64]    // pred_L
    ldrb w8, [x19, #2]
    str w8, [x28, #68]    // idx_L
// Emit initial predictor sample
    ldr w8, [x28, #64]
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add w24, w24, #1
    add x19, x19, #4
    sub w21, w21, #4
    sub w3, w3, #4
    str w3, [x28, #80]    // bytes left in block
audio_dec_wav.ima_m_byte:
    ldr w14, [x28, #80]
    cmp w14, #0
    b.le audio_dec_wav.ima_m_blk
    cmp w24, w23
    b.hs audio_dec_wav.ok
    ldrb w8, [x19]
    add x19, x19, #1
    sub w21, w21, #1
    ldr w14, [x28, #80]
    sub w14, w14, #1
    str w14, [x28, #80]
    str x8, [x28, #-8]!
    mov w0, w8
    and w0, w0, #0xf
    add x1, x28, #72
    add x2, x28, #76
    call ima_decode_nibble
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add w24, w24, #1
    ldr x8, [x28], #8
    cmp w24, w23
    b.hs audio_dec_wav.ok
    lsr w8, w8, #4
    mov w0, w8
    add x1, x28, #64
    add x2, x28, #68
    call ima_decode_nibble
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add w24, w24, #1
    b audio_dec_wav.ima_m_byte

audio_dec_wav.ima_stereo:
// Stereo IMA ADPCM: 8-byte header (4B L, 4B R), then interleaved 4B L + 4B R chunks
    cmp w8, #8
    b.lo audio_dec_wav.fail
audio_dec_wav.ima_s_blk:
    cmp w24, w23
    b.hs audio_dec_wav.ok
    cmp w21, #8
    b.lo audio_dec_wav.ok
    ldr w3, [x28, #24]
    cmp w3, w21
    b.ls audio_dec_wav.ima_s_bsz
    mov w3, w21
audio_dec_wav.ima_s_bsz:
    ldrsh w8, [x19]
    str w8, [x28, #64]
    ldrb w8, [x19, #2]
    str w8, [x28, #68]
    ldrsh w8, [x19, #4]
    str w8, [x28, #72]
    ldrb w8, [x19, #6]
    str w8, [x28, #76]
// Initial stereo frame
    ldr w8, [x28, #64]
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    ldr w8, [x28, #72]
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add w24, w24, #1
    add x19, x19, #8
    sub w21, w21, #8
    sub w3, w3, #8
    str w3, [x28, #80]
audio_dec_wav.ima_s_grp:
    ldr w14, [x28, #80]
    cmp w14, #8
    b.lt audio_dec_wav.ima_s_skip_rem
// Decode 8 Left samples (4 bytes at [rbx..rbx+3]) into r13[r15..r15+7].L
// and 8 Right samples (4 bytes at [rbx+4..rbx+7]) into r13[r15..r15+7].R
    mov w20, #0    // i = 0..7
audio_dec_wav.ima_s_l:
    cmp w20, #8
    b.hs audio_dec_wav.ima_s_r_init
    add w8, w24, w20
    cmp w8, w23
    b.hs audio_dec_wav.ima_s_r_init
    mov w8, w20
    lsr w8, w8, #1
    ldrb w0, [x19, x8]
    tst w20, #0x1
    b.eq audio_dec_wav.ima_s_l_lo
    lsr w0, w0, #4
audio_dec_wav.ima_s_l_lo:
    and w0, w0, #0xf
    add x1, x28, #64
    add x2, x28, #68
    call ima_decode_nibble
    add w3, w24, w20
    add x16, x22, x3, lsl #2
    strh w8, [x16]
    add w20, w20, #1
    b audio_dec_wav.ima_s_l
audio_dec_wav.ima_s_r_init:
    mov w20, #0
audio_dec_wav.ima_s_r:
    cmp w20, #8
    b.hs audio_dec_wav.ima_s_grp_next
    add w8, w24, w20
    cmp w8, w23
    b.hs audio_dec_wav.ima_s_grp_next
    mov w8, w20
    lsr w8, w8, #1
    add x16, x19, x8
    ldrb w0, [x16, #4]
    tst w20, #0x1
    b.eq audio_dec_wav.ima_s_r_lo
    lsr w0, w0, #4
audio_dec_wav.ima_s_r_lo:
    and w0, w0, #0xf
    add x1, x28, #72
    add x2, x28, #76
    call ima_decode_nibble
    add w3, w24, w20
    add x16, x22, x3, lsl #2
    strh w8, [x16, #2]
    add w20, w20, #1
    b audio_dec_wav.ima_s_r
audio_dec_wav.ima_s_grp_next:
    add w24, w24, #8
    cmp w24, w23
    b.ls audio_dec_wav.ima_s_adv
    mov w24, w23
audio_dec_wav.ima_s_adv:
    add x19, x19, #8
    sub w21, w21, #8
    ldr w14, [x28, #80]
    sub w14, w14, #8
    str w14, [x28, #80]
    b audio_dec_wav.ima_s_grp
audio_dec_wav.ima_s_skip_rem:
    ldr w8, [x28, #80]
    add x19, x19, x8
    sub w21, w21, w8
    b audio_dec_wav.ima_s_blk

audio_dec_wav.ok:
    mov w8, w24
    b audio_dec_wav.epilogue
audio_dec_wav.fail:
    mov x8, #-1
audio_dec_wav.epilogue:
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// audio_dec_mp4_chunk(rdi=codec_fourcc, rsi=sample_ptr, edx=sample_len,
//                     rcx=out_pcm_ptr, r8d=max_frames) -> rax (stereo frames or -1)
// Decodes MP4/MOV audio samples into interleaved s16le stereo PCM.
// Supports big-endian or little-endian FourCC values for:
//   sowt, lpcm, ipcm (s16le), twos (s16be), raw  (u8), ulaw, alaw, ima4, mp4a
// ============================================================================
audio_dec_mp4_chunk:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
// [rsp + 0] = pred (i32)
// [rsp + 4] = idx (i32)
// [rsp + 8] = flag (i32)

    cbz x1, audio_dec_mp4_chunk.fail
    cbz x3, audio_dec_mp4_chunk.fail
    cmp w2, #0
    b.le audio_dec_mp4_chunk.ret0
    cmp w4, #0
    b.le audio_dec_mp4_chunk.ret0

    mov x19, x1    // src
    mov w21, w2    // len
    mov x22, x3    // dst
    mov w23, w4    // max_frames
    mov w24, #0    // frames_out

// Normalize FourCC: check both BE (0x736F7774='sowt') and LE (0x74776F73)
    mov w8, w0
// sowt / lpcm / ipcm
    movz w13, #0x7774    // 'sowt' BE
    movk w13, #0x736f, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_sowt
    movz w13, #0x6f73    // 'sowt' LE
    movk w13, #0x7477, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_sowt
    movz w13, #0x636d    // 'lpcm' BE
    movk w13, #0x6c70, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_sowt
    movz w13, #0x706c    // 'lpcm' LE
    movk w13, #0x6d63, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_sowt
    movz w13, #0x636d    // 'ipcm' BE
    movk w13, #0x6970, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_sowt
    movz w13, #0x7069    // 'ipcm' LE
    movk w13, #0x6d63, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_sowt
// twos (s16be)
    // handled above; real BE 'twos' = 0x74776F73? Wait:
// Note: 'sowt' LE is 0x74776F73 which equals 'twos' BE!
// Standard MP4/C FourCC is big-endian integer: 'sowt'=0x736F7774, 'twos'=0x74776F73!
// Let's check exact BE FourCCs first! (Wait: handle carefully below!)
    b audio_dec_mp4_chunk.check_others

audio_dec_mp4_chunk.check_others:
    movz w13, #0x7720    // 'raw ' BE
    movk w13, #0x7261, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_raw
    movz w13, #0x6172    // 'raw ' LE
    movk w13, #0x2077, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_raw
    movz w13, #0x6177    // 'ulaw' BE
    movk w13, #0x756c, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_ulaw
    movz w13, #0x6c75    // 'ulaw' LE
    movk w13, #0x7761, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_ulaw
    movz w13, #0x6177    // 'alaw' BE
    movk w13, #0x616c, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_alaw
    movz w13, #0x6c61    // 'alaw' LE
    movk w13, #0x7761, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_alaw
    movz w13, #0x6134    // 'ima4' BE
    movk w13, #0x696d, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_ima4
    movz w13, #0x6d69    // 'ima4' LE
    movk w13, #0x3461, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_ima4
    movz w13, #0x3461    // 'mp4a' BE
    movk w13, #0x6d70, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_mp4a
    movz w13, #0x706d    // 'mp4a' LE
    movk w13, #0x6134, lsl #16
    cmp w8, w13
    b.eq audio_dec_mp4_chunk.dec_mp4a
    b audio_dec_mp4_chunk.fail

// --- s16le stereo PCM (sowt / lpcm / ipcm) ---
audio_dec_mp4_chunk.dec_sowt:
// Check if big-endian 'twos' (0x74776F73) -> byte-swap!
// Note: 'sowt' in standard MP4 big-endian u32 is 0x736F7774; 'twos' is 0x74776F73.
    movz w13, #0x6f73
    movk w13, #0x7477, lsl #16
    cmp w0, w13
    b.eq audio_dec_mp4_chunk.dec_twos
    cmp w21, #4
    b.lo audio_dec_mp4_chunk.sowt_mono_tail
audio_dec_mp4_chunk.sowt_loop:
    cmp w24, w23
    b.hs audio_dec_mp4_chunk.ok
    cmp w21, #4
    b.lo audio_dec_mp4_chunk.ok
    ldr w8, [x19]
    str w8, [x22, x24, lsl #2]
    add x19, x19, #4
    sub w21, w21, #4
    add w24, w24, #1
    b audio_dec_mp4_chunk.sowt_loop
audio_dec_mp4_chunk.sowt_mono_tail:
    cmp w21, #2
    b.lo audio_dec_mp4_chunk.ok
    ldrh w8, [x19]
    strh w8, [x22]
    strh w8, [x22, #2]
    mov w24, #1
    b audio_dec_mp4_chunk.ok

// --- s16be stereo PCM (twos) ---
audio_dec_mp4_chunk.dec_twos:
    cmp w21, #4
    b.lo audio_dec_mp4_chunk.twos_mono_tail
audio_dec_mp4_chunk.twos_loop:
    cmp w24, w23
    b.hs audio_dec_mp4_chunk.ok
    cmp w21, #4
    b.lo audio_dec_mp4_chunk.ok
    ldrh w8, [x19]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    ldrh w8, [x19, #2]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add x19, x19, #4
    sub w21, w21, #4
    add w24, w24, #1
    b audio_dec_mp4_chunk.twos_loop
audio_dec_mp4_chunk.twos_mono_tail:
    cmp w21, #2
    b.lo audio_dec_mp4_chunk.ok
    ldrh w8, [x19]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x22]
    strh w8, [x22, #2]
    mov w24, #1
    b audio_dec_mp4_chunk.ok

// --- unsigned 8-bit PCM (raw ) ---
audio_dec_mp4_chunk.dec_raw:
    cmp w21, #2
    b.lo audio_dec_mp4_chunk.raw_mono1
audio_dec_mp4_chunk.raw_loop:
    cmp w24, w23
    b.hs audio_dec_mp4_chunk.ok
    cmp w21, #2
    b.lo audio_dec_mp4_chunk.ok
    ldrb w8, [x19]
    sub w8, w8, #128
    lsl w8, w8, #8
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    ldrb w8, [x19, #1]
    sub w8, w8, #128
    lsl w8, w8, #8
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add x19, x19, #2
    sub w21, w21, #2
    add w24, w24, #1
    b audio_dec_mp4_chunk.raw_loop
audio_dec_mp4_chunk.raw_mono1:
    ldrb w8, [x19]
    sub w8, w8, #128
    lsl w8, w8, #8
    strh w8, [x22]
    strh w8, [x22, #2]
    mov w24, #1
    b audio_dec_mp4_chunk.ok

// --- G.711 mu-law (ulaw) ---
audio_dec_mp4_chunk.dec_ulaw:
    str wzr, [x28, #8]
    b audio_dec_mp4_chunk.dec_g711_mp4
// --- G.711 A-law (alaw) ---
audio_dec_mp4_chunk.dec_alaw:
    mov w14, #1
    str w14, [x28, #8]
audio_dec_mp4_chunk.dec_g711_mp4:
    cmp w21, #2
    b.lo audio_dec_mp4_chunk.g711_mp4_1
audio_dec_mp4_chunk.g711_mp4_loop:
    cmp w24, w23
    b.hs audio_dec_mp4_chunk.ok
    cmp w21, #2
    b.lo audio_dec_mp4_chunk.ok
    ldrb w0, [x19]
    ldr w14, [x28, #8]
    cbz w14, audio_dec_mp4_chunk.gm_l_u
    call g711_alaw_to_s16
    b audio_dec_mp4_chunk.gm_l_w
audio_dec_mp4_chunk.gm_l_u:
    call g711_ulaw_to_s16
audio_dec_mp4_chunk.gm_l_w:
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    ldrb w0, [x19, #1]
    ldr w14, [x28, #8]
    cbz w14, audio_dec_mp4_chunk.gm_r_u
    call g711_alaw_to_s16
    b audio_dec_mp4_chunk.gm_r_w
audio_dec_mp4_chunk.gm_r_u:
    call g711_ulaw_to_s16
audio_dec_mp4_chunk.gm_r_w:
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add x19, x19, #2
    sub w21, w21, #2
    add w24, w24, #1
    b audio_dec_mp4_chunk.g711_mp4_loop
audio_dec_mp4_chunk.g711_mp4_1:
    ldrb w0, [x19]
    ldr w14, [x28, #8]
    cbz w14, audio_dec_mp4_chunk.gm1_u
    call g711_alaw_to_s16
    b audio_dec_mp4_chunk.gm1_w
audio_dec_mp4_chunk.gm1_u:
    call g711_ulaw_to_s16
audio_dec_mp4_chunk.gm1_w:
    strh w8, [x22]
    strh w8, [x22, #2]
    mov w24, #1
    b audio_dec_mp4_chunk.ok

// --- QuickTime/MP4 IMA ADPCM (ima4: 34-byte packets -> 64 samples) ---
audio_dec_mp4_chunk.dec_ima4:
audio_dec_mp4_chunk.ima4_pkt:
    cmp w24, w23
    b.hs audio_dec_mp4_chunk.ok
    cmp w21, #34
    b.lo audio_dec_mp4_chunk.ok
// 2-byte big-endian header: top 9 bits = signed predictor<<7, low 7 bits = step_index
    ldrb w8, [x19]
    lsl w8, w8, #8
    ldrb w3, [x19, #1]
    orr w8, w8, w3
    mov w3, w8
    and w3, w3, #0x7f    // step_index
    str w3, [x28, #4]
    and w8, w8, #0xff80
    sxth w8, w8    // signed 16-bit predictor
    str w8, [x28]
    add x19, x19, #2
    sub w21, w21, #2
    mov w14, #32    // 32 data bytes = 64 nibbles
    str w14, [x28, #8]
audio_dec_mp4_chunk.ima4_byte:
    ldr w14, [x28, #8]
    cmp w14, #0
    b.le audio_dec_mp4_chunk.ima4_pkt
    cmp w24, w23
    b.hs audio_dec_mp4_chunk.ok
    ldrb w8, [x19]
    add x19, x19, #1
    sub w21, w21, #1
    ldr w14, [x28, #8]
    sub w14, w14, #1
    str w14, [x28, #8]
    str x8, [x28, #-8]!
    mov w0, w8
    and w0, w0, #0xf
    add x1, x28, #8
    add x2, x28, #12
    call ima_decode_nibble
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add w24, w24, #1
    ldr x8, [x28], #8
    cmp w24, w23
    b.hs audio_dec_mp4_chunk.ok
    lsr w8, w8, #4
    mov w0, w8
    mov x1, x28
    add x2, x28, #4
    call ima_decode_nibble
    add x16, x22, x24, lsl #2
    strh w8, [x16]
    add x16, x22, x24, lsl #2
    strh w8, [x16, #2]
    add w24, w24, #1
    b audio_dec_mp4_chunk.ima4_byte

// --- AAC-LC (mp4a): real ISO/IEC 14496-3 AAC-LC decode via src/render/aac.asm ---
audio_dec_mp4_chunk.dec_mp4a:
    adrp x8, aac_decode_frame
    add x8, x8, :lo12:aac_decode_frame
    cbz x8, audio_dec_mp4_chunk.mp4a_fallback
// Call aac_decode_frame(ctx=0, frame=rbx, len=r12d, pcm_out=r13, max_samples=r14d*2)
    mov w0, #0
    mov x1, x19
    mov w2, w21
    mov x3, x22
    mov w4, w23
    lsl w4, w4, #1
    callr x8
    cmp w8, #0
    b.le audio_dec_mp4_chunk.mp4a_fallback
    mov w24, w8    // total int16 samples decoded
// Check channel count via aac_get_info (mono -> upmix in-place to interleaved stereo)
    adrp x8, aac_get_info
    add x8, x8, :lo12:aac_get_info
    cbz x8, audio_dec_mp4_chunk.mp4a_stereo_ret
    mov w14, #2    // default ch = 2
    str w14, [x28, #12]
    mov w0, #0
    mov w1, #0
    add x2, x28, #12
    callr x8
    ldr w14, [x28, #12]
    cmp w14, #1
    b.ne audio_dec_mp4_chunk.mp4a_stereo_ret
// Mono: clamp to r14d frames and upmix backwards from int16[n] -> stereo int16[2*n]
    cmp w24, w23
    b.ls audio_dec_mp4_chunk.mp4a_m_go
    mov w24, w23
audio_dec_mp4_chunk.mp4a_m_go:
    mov w3, w24
audio_dec_mp4_chunk.mp4a_m_l:
    cbz w3, audio_dec_mp4_chunk.ok
    sub w3, w3, #1
    ldrh w8, [x22, x3, lsl #1]
    add x16, x22, x3, lsl #2
    strh w8, [x16]
    add x16, x22, x3, lsl #2
    strh w8, [x16, #2]
    b audio_dec_mp4_chunk.mp4a_m_l
audio_dec_mp4_chunk.mp4a_stereo_ret:
    lsr w24, w24, #1    // stereo frames = int16_samples / 2
    b audio_dec_mp4_chunk.ok

audio_dec_mp4_chunk.mp4a_fallback:
// Standard AAC-LC frame represents 1024 stereo PCM frames
    mov w24, #1024
    cmp w24, w23
    b.ls audio_dec_mp4_chunk.mp4a_zero
    mov w24, w23
audio_dec_mp4_chunk.mp4a_zero:
    mov x0, x22
    mov w1, w24
    lsl w1, w1, #2    // frames * 4 bytes
    call mem_zero
    b audio_dec_mp4_chunk.ok

audio_dec_mp4_chunk.ret0:
    mov w8, #0
    b audio_dec_mp4_chunk.done
audio_dec_mp4_chunk.ok:
    mov w8, w24
    b audio_dec_mp4_chunk.done
audio_dec_mp4_chunk.fail:
    mov x8, #-1
audio_dec_mp4_chunk.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// audio_dec_push_alsa(rdi=pcm_s16_stereo, esi=num_frames) -> rax
// Feeds decoded interleaved s16le stereo PCM into raw Linux ALSA PCM device.
// Returns 0 (clean silent no-op) if ALSA is inactive.
// ============================================================================
audio_dec_push_alsa:
    cbz x0, audio_dec_push_alsa.noop
    cmp w1, #0
    b.le audio_dec_push_alsa.noop
    stp x1, x0, [x28, #-16]!
    call alsa_is_active
    ldp x1, x0, [x28], #16
    cbz w8, audio_dec_push_alsa.noop
    b alsa_write_pcm
audio_dec_push_alsa.noop:
    mov w8, #0
    return

