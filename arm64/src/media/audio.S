// Translated from src/media/audio.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/media/audio.asm - Pure x86-64 SSE2 Web Audio DSP Synthesizer & WAV Exporter
// Zero C, zero libc, zero external audio libraries.
// Features: Up to 8 polyphonic oscillators (sine, square, sawtooth, triangle),
// 4-wide SSE2 waveform generation & mixing with [-1.0, 1.0] clamping, real-time
// oscilloscope waveform readout, and 16-bit signed LE PCM RIFF/WAVE file export.

// Oscillator slot layout (48 bytes)

.section .rodata, "a", %progbits
.balign 16
.balign 16
af_zero_ps:
    .word 0x0, 0x0, 0x0, 0x0
af_qtr_ps:
    .word 0x3e800000, 0x3e800000, 0x3e800000, 0x3e800000
af_half_ps:
    .word 0x3f000000, 0x3f000000, 0x3f000000, 0x3f000000
af_one_ps:
    .word 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
af_neg1_ps:
    .word 0xbf800000, 0xbf800000, 0xbf800000, 0xbf800000
af_two_ps:
    .word 0x40000000, 0x40000000, 0x40000000, 0x40000000
af_four_ps:
    .word 0x40800000, 0x40800000, 0x40800000, 0x40800000
af_sin_q_ps:
    .word 0x3e666666, 0x3e666666, 0x3e666666, 0x3e666666
af_abs_mask:
    .word 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff
af_pcm_scale:
    .word 0x46fffe00, 0x46fffe00, 0x46fffe00, 0x46fffe00
af_ramp_0123:
    .word 0x0, 0x3f800000, 0x40000000, 0x40400000

.balign 8
ad_zero:
    .xword 0x0
ad_one:
    .xword 0x3ff0000000000000
ad_1000:
    .xword 0x408f400000000000
ad_a4_freq:
    .xword 0x407b800000000000
ad_cs5_freq:
    .xword 0x408152ec0e750dc9
ad_e5_freq:
    .xword 0x40849a0a791ea4dc
ad_g_a4:
    .xword 0x3fd5c28f5c28f5c3
ad_g_cs5:
    .xword 0x3fd147ae147ae148
ad_g_e5:
    .xword 0x3fd147ae147ae148

.section .bss, "aw", %nobits
.balign 16
.balign 16
g_oscs:
    .skip 384

.section .text, "ax", %progbits
.balign 16

.global audio_reset
.global audio_add_osc
.global audio_render_samples
.global audio_get_waveform
.global audio_write_wav

// ============================================================================
// audio_reset() - Clears all 8 oscillator slots.
// ============================================================================
audio_reset:
    adrp x0, g_oscs
    add x0, x0, :lo12:g_oscs
    mov w1, #384    // mov esi, MAX_OSCS * OSC_SIZE
    b mem_zero

// ============================================================================
// audio_add_osc(edi=wave_type, xmm0=freq_f64, xmm1=gain_f64,
//               xmm2=start_f64, xmm3=dur_f64) -> eax = osc_id (0..7) or -1
// wave_type: 0=sine, 1=square, 2=sawtooth, 3=triangle
// ============================================================================
audio_add_osc:
// Clamp wave_type to 0..3
    cmp w0, #3
    b.ls audio_add_osc.w_ok
    mov w0, #0
audio_add_osc.w_ok:
    adrp x3, g_oscs
    add x3, x3, :lo12:g_oscs
    mov w8, #0
audio_add_osc.find:
    cmp w8, #8    // cmp eax, MAX_OSCS
    b.hs audio_add_osc.full
    // cmp dword [rcx + OSC_ACTIVE], 0
    ldr w14, [x3]
    cbz w14, audio_add_osc.found
    add x3, x3, #48    // add rcx, OSC_SIZE
    add w8, w8, #1
    b audio_add_osc.find
audio_add_osc.found:
    mov w14, #1    // mov dword [rcx + OSC_ACTIVE], 1
    str w14, [x3]
    str w0, [x3, #4]    // mov [rcx + OSC_WAVE], edi
    str d0, [x3, #8]    // movsd [rcx + OSC_FREQ], xmm0
    str d1, [x3, #16]    // movsd [rcx + OSC_GAIN], xmm1
    str d2, [x3, #24]    // movsd [rcx + OSC_START], xmm2
    str d3, [x3, #32]    // movsd [rcx + OSC_DUR], xmm3
    return
audio_add_osc.full:
    mov w8, #-1
    return

// ----------------------------------------------------------------------------
// Internal: _audio_eval_wave4(edi=wave_type, xmm0=phase4_in_0_1) -> xmm0=sample4
// Clobbers xmm1, xmm2, xmm3. Pure SSE2 4-wide DSP synthesis.
// ----------------------------------------------------------------------------
_audio_eval_wave4:
    cmp w0, #1
    b.eq _audio_eval_wave4.w_square
    cmp w0, #2
    b.eq _audio_eval_wave4.w_saw
    cmp w0, #3
    b.eq _audio_eval_wave4.w_tri

// 0: Sine via accurate parabolic + cubic refinement (max err < 0.0011)
// x = 1.0 - 2.0 * p   (in [-1, 1])
    adrp x16, af_two_ps
    ldr q16, [x16, :lo12:af_two_ps]
    fmul v0.4s, v0.4s, v16.4s
    adrp x16, af_one_ps
    ldr q1, [x16, :lo12:af_one_ps]
    fsub v1.4s, v1.4s, v0.4s    // xmm1 = x
    mov v2.16b, v1.16b
    adrp x16, af_abs_mask    // |x|
    ldr q16, [x16, :lo12:af_abs_mask]
    and v2.16b, v2.16b, v16.16b
    adrp x16, af_one_ps
    ldr q3, [x16, :lo12:af_one_ps]
    fsub v3.4s, v3.4s, v2.4s    // 1 - |x|
    fmul v1.4s, v1.4s, v3.4s
    adrp x16, af_four_ps    // y = 4 * x * (1 - |x|)
    ldr q16, [x16, :lo12:af_four_ps]
    fmul v1.4s, v1.4s, v16.4s
    mov v2.16b, v1.16b
    adrp x16, af_abs_mask    // |y|
    ldr q16, [x16, :lo12:af_abs_mask]
    and v2.16b, v2.16b, v16.16b
    fmul v2.4s, v2.4s, v1.4s    // y * |y|
    fsub v2.4s, v2.4s, v1.4s    // y * |y| - y
    adrp x16, af_sin_q_ps
    ldr q16, [x16, :lo12:af_sin_q_ps]
    fmul v2.4s, v2.4s, v16.4s
    fadd v1.4s, v1.4s, v2.4s    // s = y + 0.225*(y*|y| - y)
    mov v0.16b, v1.16b
    return

_audio_eval_wave4.w_square:
// p < 0.5 ? +1.0 : -1.0
    mov v1.16b, v0.16b
    adrp x16, af_half_ps
    ldr q16, [x16, :lo12:af_half_ps]
    fcmgt v1.4s, v16.4s, v1.4s
    mov v2.16b, v1.16b
    adrp x16, af_one_ps
    ldr q16, [x16, :lo12:af_one_ps]
    and v2.16b, v2.16b, v16.16b
    adrp x16, af_neg1_ps
    ldr q16, [x16, :lo12:af_neg1_ps]
    bic v1.16b, v16.16b, v1.16b
    orr v2.16b, v2.16b, v1.16b
    mov v0.16b, v2.16b
    return

_audio_eval_wave4.w_saw:
// 2.0 * p - 1.0
    adrp x16, af_two_ps
    ldr q16, [x16, :lo12:af_two_ps]
    fmul v0.4s, v0.4s, v16.4s
    adrp x16, af_one_ps
    ldr q16, [x16, :lo12:af_one_ps]
    fsub v0.4s, v0.4s, v16.4s
    return

_audio_eval_wave4.w_tri:
// q = frac(p + 0.25); s = 1.0 - 4.0 * |q - 0.5|
    adrp x16, af_qtr_ps
    ldr q16, [x16, :lo12:af_qtr_ps]
    fadd v0.4s, v0.4s, v16.4s
    movi v17.4s, #0x4f, lsl #24
    fcmge v18.4s, v0.4s, v17.4s
    fcmeq v19.4s, v0.4s, v0.4s
    fcvtzs v1.4s, v0.4s
    orn v18.16b, v18.16b, v19.16b
    movi v17.4s, #0x80, lsl #24
    bit v1.16b, v17.16b, v18.16b
    scvtf v1.4s, v1.4s
    fsub v0.4s, v0.4s, v1.4s    // q in [0, 1)
    adrp x16, af_half_ps
    ldr q16, [x16, :lo12:af_half_ps]
    fsub v0.4s, v0.4s, v16.4s
    adrp x16, af_abs_mask
    ldr q16, [x16, :lo12:af_abs_mask]
    and v0.16b, v0.16b, v16.16b
    adrp x16, af_four_ps
    ldr q16, [x16, :lo12:af_four_ps]
    fmul v0.4s, v0.4s, v16.4s
    adrp x16, af_one_ps
    ldr q1, [x16, :lo12:af_one_ps]
    fsub v1.4s, v1.4s, v0.4s
    mov v0.16b, v1.16b
    return

// ----------------------------------------------------------------------------
// Internal: _audio_render_range(rdi=out_f32_buf, esi=num_samples,
//                               edx=sample_rate, xmm0=start_time_f64) -> eax
// Renders num_samples starting at start_time_f64 using 4-wide SSE2 mixing.
// ----------------------------------------------------------------------------
_audio_render_range:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72
// [rsp+0]  = start_time_f64
// [rsp+8]  = sr_f64
// [rsp+16] = inv_sr_f64
// [rsp+24] = i_begin (i32), [rsp+28] = i_end (i32)
// [rsp+32] = tail_tmp[4] (16 bytes, 16-byte aligned)

    cbz x0, _audio_render_range.ret_zero
    cmp w1, #0
    b.le _audio_render_range.ret_zero

    cmp w2, #0
    b.gt _audio_render_range.sr_ok
    mov w2, #44100
_audio_render_range.sr_ok:
    mov x21, x0    // out_f32_buf
    mov w22, w1    // num_samples
    mov w23, w2    // sample_rate

    str d0, [x28]    // start_time_f64
    scvtf d17, w23
    mov v1.d[0], v17.d[0]
    str d1, [x28, #8]    // sr_f64
    adrp x16, ad_one
    ldr d2, [x16, :lo12:ad_one]
    fdiv d17, d2, d1
    mov v2.d[0], v17.d[0]
    str d2, [x28, #16]    // inv_sr_f64

// Zero output buffer via SSE2
    mov x0, x21
    movi v0.2d, #0
    mov w3, w22
    lsr w3, w3, #2
    cbz w3, _audio_render_range.z_tail
_audio_render_range.z_vec:
    str q0, [x0]
    add x0, x0, #16
    subs w3, w3, #1
    b.ne _audio_render_range.z_vec
_audio_render_range.z_tail:
    mov w3, w22
    ands w3, w3, #0x3
    b.eq _audio_render_range.osc_init
_audio_render_range.z_sc:
    str s0, [x0]
    add x0, x0, #4
    subs w3, w3, #1
    b.ne _audio_render_range.z_sc

_audio_render_range.osc_init:
    adrp x19, g_oscs
    add x19, x19, :lo12:g_oscs
    mov w24, #0    // osc index 0..7

_audio_render_range.osc_loop:
    cmp w24, #8    // cmp r15d, MAX_OSCS
    b.hs _audio_render_range.clamp_pass
    // cmp dword [rbx + OSC_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, _audio_render_range.osc_next

// Compute active sample range [i_begin, i_end) in [0, num_samples)
// i_begin = max(0, (int)ceil((osc.start - start_time) * sr))
    ldr d0, [x19, #24]    // movsd xmm0, [rbx + OSC_START]
    ldr d16, [x28]    // dt_start
    fsub d17, d0, d16
    mov v0.d[0], v17.d[0]
    ldr d16, [x28, #8]    // * sr
    fmul d17, d0, d16
    mov v0.d[0], v17.d[0]
    mov w8, #0
    adrp x16, ad_zero
    ldr d16, [x16, :lo12:ad_zero]
    fcmp d0, d16
    b.le _audio_render_range.ib_ok
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt1
    mov w8, #0x80000000
.Lt1:
    scvtf d17, w8
    mov v1.d[0], v17.d[0]
    fcmp d0, d1
    b.le _audio_render_range.ib_ok
    add w8, w8, #1
_audio_render_range.ib_ok:
    cmp w8, w22
    b.ge _audio_render_range.osc_next
    str w8, [x28, #24]    // i_begin

// i_end = num_samples if dur <= 0 else min(num_samples, (int)((start+dur - start_time)*sr))
    mov w3, w22
    ldr d0, [x19, #32]    // movsd xmm0, [rbx + OSC_DUR]
    adrp x16, ad_zero
    ldr d16, [x16, :lo12:ad_zero]
    fcmp d0, d16
    b.le _audio_render_range.ie_ok
    ldr d16, [x19, #24]    // addsd xmm0, [rbx + OSC_START]
    fadd d17, d0, d16
    mov v0.d[0], v17.d[0]
    ldr d16, [x28]
    fsub d17, d0, d16
    mov v0.d[0], v17.d[0]
    adrp x16, ad_zero
    ldr d16, [x16, :lo12:ad_zero]
    fcmp d0, d16
    b.le _audio_render_range.osc_next
    ldr d16, [x28, #8]
    fmul d17, d0, d16
    mov v0.d[0], v17.d[0]
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w2, d0
    tbnz w12, #31, .Lt2
    mov w2, #0x80000000
.Lt2:
    cmp w2, w3
    b.ge _audio_render_range.ie_ok
    mov w3, w2
_audio_render_range.ie_ok:
    cmp w3, w8
    b.le _audio_render_range.osc_next
    str w3, [x28, #28]    // i_end

// Compute initial fractional phase p0 at i_begin in f64:
//   t0 = start_time + i_begin * inv_sr - osc.start
//   cyc = t0 * freq
//   p0 = cyc - floor(cyc)  (strictly in [0.0, 1.0))
    scvtf d17, w8
    mov v0.d[0], v17.d[0]
    ldr d16, [x28, #16]
    fmul d17, d0, d16
    mov v0.d[0], v17.d[0]
    ldr d16, [x28]
    fadd d17, d0, d16
    mov v0.d[0], v17.d[0]
    ldr d16, [x19, #24]    // subsd xmm0, [rbx + OSC_START]
    fsub d17, d0, d16
    mov v0.d[0], v17.d[0]
    ldr d16, [x19, #8]    // mulsd xmm0, [rbx + OSC_FREQ]
    fmul d17, d0, d16
    mov v0.d[0], v17.d[0]
// floor(xmm0)
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x2, d0
    tbnz w12, #31, .Lt3
    mov x2, #0x8000000000000000
.Lt3:
    scvtf d17, x2
    mov v1.d[0], v17.d[0]
    fcmp d0, d1
    b.ge _audio_render_range.fl_ok
    adrp x16, ad_one
    ldr d16, [x16, :lo12:ad_one]
    fsub d17, d1, d16
    mov v1.d[0], v17.d[0]
_audio_render_range.fl_ok:
    fsub d17, d0, d1    // p0 in [0, 1)
    mov v0.d[0], v17.d[0]
    fcvt s17, d0    // xmm4 = p0 (f32)
    mov v4.s[0], v17.s[0]

// dphase = freq * inv_sr (f32)
    ldr d0, [x19, #8]    // movsd xmm0, [rbx + OSC_FREQ]
    ldr d16, [x28, #16]
    fmul d17, d0, d16
    mov v0.d[0], v17.d[0]
    fcvt s17, d0    // xmm5 = dphase (f32)
    mov v5.s[0], v17.s[0]

// Build 4-wide initial phase vector: xmm8 = [p0, p0+dp, p0+2dp, p0+3dp]
    mov v17.s[0], v4.s[0]
    mov v17.s[1], v4.s[0]
    mov v17.s[2], v4.s[0]
    mov v17.s[3], v4.s[0]
    mov v4.16b, v17.16b
    mov v6.s[0], v5.s[0]
    mov v17.s[0], v6.s[0]    // [dp, dp, dp, dp]
    mov v17.s[1], v6.s[0]
    mov v17.s[2], v6.s[0]
    mov v17.s[3], v6.s[0]
    mov v6.16b, v17.16b
    adrp x16, af_ramp_0123
    ldr q8, [x16, :lo12:af_ramp_0123]
    fmul v8.4s, v8.4s, v6.4s
    fadd v8.4s, v8.4s, v4.4s    // xmm8 = p_vec

// xmm9 = dp4 = [4*dp, 4*dp, 4*dp, 4*dp]
    mov v9.16b, v6.16b
    adrp x16, af_four_ps
    ldr q16, [x16, :lo12:af_four_ps]
    fmul v9.4s, v9.4s, v16.4s

// xmm10 = gain4 = [gain, gain, gain, gain]
    ldr d16, [x19, #16]    // cvtsd2ss xmm10, [rbx + OSC_GAIN]
    fcvt s17, d16
    mov v10.s[0], v17.s[0]
    mov v17.s[0], v10.s[0]
    mov v17.s[1], v10.s[0]
    mov v17.s[2], v10.s[0]
    mov v17.s[3], v10.s[0]
    mov v10.16b, v17.16b

    ldr w0, [x19, #4]    // mov edi, [rbx + OSC_WAVE]
    ldr w8, [x28, #24]    // i_begin
    ldr w3, [x28, #28]    // i_end
    sub w3, w3, w8    // count = i_end - i_begin
    add x1, x21, x8, lsl #2    // dst_ptr

    mov w2, w3
    lsr w2, w2, #2    // vec4_iters
    cbz w2, _audio_render_range.osc_tail

_audio_render_range.osc_vec4:
// Wrap xmm8 into [0, 1)
    movi v17.4s, #0x4f, lsl #24
    fcmge v18.4s, v8.4s, v17.4s
    fcmeq v19.4s, v8.4s, v8.4s
    fcvtzs v1.4s, v8.4s
    orn v18.16b, v18.16b, v19.16b
    movi v17.4s, #0x80, lsl #24
    bit v1.16b, v17.16b, v18.16b
    scvtf v1.4s, v1.4s
    fsub v8.4s, v8.4s, v1.4s

    mov v0.16b, v8.16b
    call _audio_eval_wave4    // xmm0 = 4 wave samples
    fmul v0.4s, v0.4s, v10.4s    // * gain
    ldr q1, [x1]
    fadd v1.4s, v1.4s, v0.4s
    str q1, [x1]

    fadd v8.4s, v8.4s, v9.4s    // p_vec += 4*dp
    add x1, x1, #16
    subs w2, w2, #1
    b.ne _audio_render_range.osc_vec4

_audio_render_range.osc_tail:
    ands w3, w3, #0x3
    b.eq _audio_render_range.osc_next
// Evaluate final 1..3 samples using xmm8 lanes into stack scratch
    movi v17.4s, #0x4f, lsl #24
    fcmge v18.4s, v8.4s, v17.4s
    fcmeq v19.4s, v8.4s, v8.4s
    fcvtzs v1.4s, v8.4s
    orn v18.16b, v18.16b, v19.16b
    movi v17.4s, #0x80, lsl #24
    bit v1.16b, v17.16b, v18.16b
    scvtf v1.4s, v1.4s
    fsub v8.4s, v8.4s, v1.4s
    mov v0.16b, v8.16b
    call _audio_eval_wave4
    fmul v0.4s, v0.4s, v10.4s
    str q0, [x28, #32]
    mov w2, #0
_audio_render_range.ot_lp:
    ldr s0, [x1, x2, lsl #2]
    add x16, x28, x2, lsl #2
    ldr s16, [x16, #32]
    fadd s17, s0, s16
    mov v0.s[0], v17.s[0]
    str s0, [x1, x2, lsl #2]
    add w2, w2, #1
    cmp w2, w3
    b.lo _audio_render_range.ot_lp

_audio_render_range.osc_next:
    add x19, x19, #48    // add rbx, OSC_SIZE
    add w24, w24, #1
    b _audio_render_range.osc_loop

_audio_render_range.clamp_pass:
// SSE2 hard clamp all output samples to [-1.0, +1.0]
    mov x0, x21
    adrp x16, af_neg1_ps
    ldr q1, [x16, :lo12:af_neg1_ps]
    adrp x16, af_one_ps
    ldr q2, [x16, :lo12:af_one_ps]
    mov w3, w22
    lsr w3, w3, #2
    cbz w3, _audio_render_range.cl_tail
_audio_render_range.cl_vec:
    ldr q0, [x0]
    fcmgt v17.4s, v0.4s, v1.4s
    bsl v17.16b, v0.16b, v1.16b
    mov v0.16b, v17.16b
    fcmgt v17.4s, v2.4s, v0.4s
    bsl v17.16b, v0.16b, v2.16b
    mov v0.16b, v17.16b
    str q0, [x0]
    add x0, x0, #16
    subs w3, w3, #1
    b.ne _audio_render_range.cl_vec
_audio_render_range.cl_tail:
    mov w3, w22
    ands w3, w3, #0x3
    b.eq _audio_render_range.done
_audio_render_range.cl_sc:
    ldr s0, [x0]
    fcmgt s17, s0, s1
    bsl v17.8b, v0.8b, v1.8b
    mov v0.s[0], v17.s[0]
    fcmgt s17, s2, s0
    bsl v17.8b, v0.8b, v2.8b
    mov v0.s[0], v17.s[0]
    str s0, [x0]
    add x0, x0, #4
    subs w3, w3, #1
    b.ne _audio_render_range.cl_sc

_audio_render_range.done:
    mov w8, w22
    b _audio_render_range.out
_audio_render_range.ret_zero:
    mov w8, #0
_audio_render_range.out:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// audio_render_samples(rdi=out_f32_buf, esi=num_samples, edx=sample_rate) -> eax
// Renders num_samples starting at t = 0.0.
// ============================================================================
audio_render_samples:
    movi v0.2d, #0
    b _audio_render_range

// ============================================================================
// audio_get_waveform(rdi=out_f32_buf, esi=count, xmm0=time_f64) -> eax=count
// Renders count samples starting at time_f64 at 44100 Hz for live oscilloscope.
// ============================================================================
audio_get_waveform:
    mov w2, #44100
    b _audio_render_range

// ============================================================================
// audio_write_wav(rdi=path_cstr, esi=duration_ms, edx=sample_rate) -> rax
// Returns 0 on success, -1 on error.
// If no oscillators are active, adds a pleasant A440+C#5+E5 major chord.
// ============================================================================
audio_write_wav:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// [rsp+0]  = path_cstr
// [rsp+8]  = f32_buf
// [rsp+16] = f32_alloc
// [rsp+24] = wav_buf
// [rsp+32] = wav_alloc
// [rsp+40] = wav_total_bytes

    cbz x0, audio_write_wav.fail_early
    str x0, [x28]
    str xzr, [x28, #8]
    str xzr, [x28, #24]

// Defaults: duration_ms=2000, sample_rate=44100
    cmp w1, #0
    b.gt audio_write_wav.dur_ok
    mov w1, #2000
audio_write_wav.dur_ok:
    cmp w2, #0
    b.gt audio_write_wav.sr_ok
    mov w2, #44100
audio_write_wav.sr_ok:
    mov w21, w1    // duration_ms
    mov w22, w2    // sample_rate

// Check if any oscillator is active
    adrp x3, g_oscs
    add x3, x3, :lo12:g_oscs
    mov w8, #0
    mov w19, #0
audio_write_wav.chk_osc:
    cmp w19, #8    // cmp ebx, MAX_OSCS
    b.hs audio_write_wav.chk_done
    ldr w15, [x3]    // or eax, [rcx + OSC_ACTIVE]
    orr w8, w8, w15
    add x3, x3, #48    // add rcx, OSC_SIZE
    add w19, w19, #1
    b audio_write_wav.chk_osc
audio_write_wav.chk_done:
    cbnz w8, audio_write_wav.have_oscs

// Add default A-major chord (A4 440 Hz + C#5 554.37 Hz + E5 659.26 Hz)
    scvtf d17, w21
    mov v3.d[0], v17.d[0]
    adrp x16, ad_1000    // dur_sec
    ldr d16, [x16, :lo12:ad_1000]
    fdiv d17, d3, d16
    mov v3.d[0], v17.d[0]
    movi v2.2d, #0    // start_sec = 0.0

    mov w0, #0    // sine
    adrp x16, ad_a4_freq
    ldr d0, [x16, :lo12:ad_a4_freq]
    adrp x16, ad_g_a4
    ldr d1, [x16, :lo12:ad_g_a4]
    call audio_add_osc

    scvtf d17, w21
    mov v3.d[0], v17.d[0]
    adrp x16, ad_1000
    ldr d16, [x16, :lo12:ad_1000]
    fdiv d17, d3, d16
    mov v3.d[0], v17.d[0]
    movi v2.2d, #0
    mov w0, #0
    adrp x16, ad_cs5_freq
    ldr d0, [x16, :lo12:ad_cs5_freq]
    adrp x16, ad_g_cs5
    ldr d1, [x16, :lo12:ad_g_cs5]
    call audio_add_osc

    scvtf d17, w21
    mov v3.d[0], v17.d[0]
    adrp x16, ad_1000
    ldr d16, [x16, :lo12:ad_1000]
    fdiv d17, d3, d16
    mov v3.d[0], v17.d[0]
    movi v2.2d, #0
    mov w0, #0
    adrp x16, ad_e5_freq
    ldr d0, [x16, :lo12:ad_e5_freq]
    adrp x16, ad_g_e5
    ldr d1, [x16, :lo12:ad_g_e5]
    call audio_add_osc

audio_write_wav.have_oscs:
// num_samples = (duration_ms * sample_rate) / 1000
    mov w8, w21
    mul x8, x22, x8
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    cmp x8, #1
    b.hs audio_write_wav.ns_ok
    mov w8, #1
audio_write_wav.ns_ok:
    mov x23, x8    // r14 = num_samples

// Allocate float32 render buffer
    mov x8, x23
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #16]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, audio_write_wav.fail
    str x8, [x28, #8]

// Render float32 samples
    mov x0, x8
    mov w1, w23
    mov w2, w22
    call audio_render_samples

// Apply subtle 256-sample fade-in & fade-out envelope so WAV has zero clicks
    ldr x0, [x28, #8]
    mov w3, #256
    cmp x23, #512
    b.hs audio_write_wav.fade_ok
    mov w3, w23
    lsr w3, w3, #1
audio_write_wav.fade_ok:
    cbz w3, audio_write_wav.alloc_wav
    scvtf s17, w3
    mov v2.s[0], v17.s[0]
    mov w2, #0
audio_write_wav.fade_lp:
    scvtf s17, w2
    mov v0.s[0], v17.s[0]
    fdiv s17, s0, s2    // env in [0, 1)
    mov v0.s[0], v17.s[0]
// fade-in sample[edx]
    ldr s1, [x0, x2, lsl #2]
    fmul s17, s1, s0
    mov v1.s[0], v17.s[0]
    str s1, [x0, x2, lsl #2]
// fade-out sample[num_samples - 1 - edx]
    mov x8, x23
    sub x8, x8, #1
    sub x8, x8, x2
    ldr s1, [x0, x8, lsl #2]
    fmul s17, s1, s0
    mov v1.s[0], v17.s[0]
    str s1, [x0, x8, lsl #2]
    add w2, w2, #1
    cmp w2, w3
    b.lo audio_write_wav.fade_lp

audio_write_wav.alloc_wav:
// WAV total size = 44 + num_samples * 2
    mov x8, x23
    lsl x8, x8, #1    // data_bytes
    mov x24, x8    // r15 = data_bytes
    add x8, x8, #44
    str x8, [x28, #40]    // wav_total_bytes
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #32]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, audio_write_wav.fail
    str x8, [x28, #24]

// Write standard 44-byte RIFF/WAVE 16-bit mono PCM header
    mov x0, x8
    movz w14, #0x4952
    movk w14, #0x4646, lsl #16
    str w14, [x0]
    add w8, w24, #36
    str w8, [x0, #4]    // ChunkSize = 36 + data_bytes
    movz w14, #0x4157
    movk w14, #0x4556, lsl #16
    str w14, [x0, #8]
    movz w14, #0x6d66
    movk w14, #0x2074, lsl #16
    str w14, [x0, #12]
    mov w14, #16    // Subchunk1Size (PCM)
    str w14, [x0, #16]
    mov w14, #1    // AudioFormat = 1 (PCM)
    strh w14, [x0, #20]
    mov w14, #1    // NumChannels = 1 (mono)
    strh w14, [x0, #22]
    str w22, [x0, #24]    // SampleRate
    lsl w8, w22, #1
    str w8, [x0, #28]    // ByteRate = SampleRate * 2
    mov w14, #2    // BlockAlign = 2
    strh w14, [x0, #32]
    mov w14, #16    // BitsPerSample = 16
    strh w14, [x0, #34]
    movz w14, #0x6164
    movk w14, #0x6174, lsl #16
    str w14, [x0, #36]
    str w24, [x0, #40]    // Subchunk2Size = data_bytes

// Convert f32 [-1.0, 1.0] -> i16 [-32767, 32767] via SSE2 (4 samples/iter)
    ldr x1, [x28, #8]    // src f32
    add x0, x0, #44    // dst i16
    adrp x16, af_pcm_scale
    ldr q2, [x16, :lo12:af_pcm_scale]
    mov x3, x23
    lsr x3, x3, #2
    cbz x3, audio_write_wav.pcm_tail
audio_write_wav.pcm_vec:
    ldr q0, [x1]
    fmul v0.4s, v0.4s, v2.4s
    movi v17.4s, #0x4f, lsl #24
    fcmge v18.4s, v0.4s, v17.4s
    fcmeq v19.4s, v0.4s, v0.4s
    fcvtns v0.4s, v0.4s
    orn v18.16b, v18.16b, v19.16b
    movi v17.4s, #0x80, lsl #24
    bit v0.16b, v17.16b, v18.16b
    sqxtn v17.4h, v0.4s    // low 64 bits = 4 signed int16s
    sqxtn2 v17.8h, v0.4s
    mov v0.16b, v17.16b
    str d0, [x0]
    add x1, x1, #16
    add x0, x0, #8
    subs x3, x3, #1
    b.ne audio_write_wav.pcm_vec
audio_write_wav.pcm_tail:
    mov x3, x23
    ands x3, x3, #0x3
    b.eq audio_write_wav.write_file
audio_write_wav.pcm_sc:
    ldr s0, [x1]
    fmul s17, s0, s2
    mov v0.s[0], v17.s[0]
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtns w8, s0
    tbnz w12, #31, .Lt4
    mov w8, #0x80000000
.Lt4:
    mov w13, #32767
    cmp w8, w13
    b.le audio_write_wav.ps_hi
    mov w8, #32767
audio_write_wav.ps_hi:
    mov w13, #-32767
    cmp w8, w13
    b.ge audio_write_wav.ps_lo
    mov w8, #-32767
audio_write_wav.ps_lo:
    strh w8, [x0]
    add x1, x1, #4
    add x0, x0, #2
    subs x3, x3, #1
    b.ne audio_write_wav.pcm_sc

audio_write_wav.write_file:
// sys_openat(AT_FDCWD, path_cstr, O_WRONLY | O_CREAT | O_TRUNC, 0644)
    mov w0, #-100    // mov edi, AT_FDCWD
    ldr x1, [x28]
    mov w2, #577    // mov edx, O_WRONLY | O_CREAT | O_TRUNC
    mov w3, #420
    call sys_openat
    cmp x8, #0
    b.mi audio_write_wav.fail
    mov x19, x8    // fd

    mov x0, x19
    ldr x1, [x28, #24]
    ldr x2, [x28, #40]
    call sys_write_all
    mov x21, x8    // bytes written

    mov x0, x19
    call sys_close

    ldr x15, [x28, #40]
    cmp x21, x15
    b.ne audio_write_wav.fail
    mov w19, #0    // success = 0
    b audio_write_wav.cleanup

audio_write_wav.fail:
    mov x19, #-1
audio_write_wav.cleanup:
    ldr x0, [x28, #8]
    cbz x0, audio_write_wav.c_wav
    ldr x1, [x28, #16]
    call mem_free_pages
audio_write_wav.c_wav:
    ldr x0, [x28, #24]
    cbz x0, audio_write_wav.ret_rbx
    ldr x1, [x28, #32]
    call mem_free_pages
audio_write_wav.ret_rbx:
    mov x8, x19
    b audio_write_wav.out
audio_write_wav.fail_early:
    mov x8, #-1
audio_write_wav.out:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
