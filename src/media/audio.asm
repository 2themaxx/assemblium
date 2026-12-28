; src/media/audio.asm - Pure x86-64 SSE2 Web Audio DSP Synthesizer & WAV Exporter
; Zero C, zero libc, zero external audio libraries.
; Features: Up to 8 polyphonic oscillators (sine, square, sawtooth, triangle),
; 4-wide SSE2 waveform generation & mixing with [-1.0, 1.0] clamping, real-time
; oscilloscope waveform readout, and 16-bit signed LE PCM RIFF/WAVE file export.

%include "syscall.inc"
%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_zero
extern sys_openat, sys_write_all, sys_close

%define MAX_OSCS        8

; Oscillator slot layout (48 bytes)
%define OSC_ACTIVE      0       ; dword (1 if active)
%define OSC_WAVE        4       ; dword (0=sine, 1=square, 2=sawtooth, 3=triangle)
%define OSC_FREQ        8       ; f64 Hz
%define OSC_GAIN        16      ; f64 linear gain (0.0..1.0+)
%define OSC_START       24      ; f64 start time (sec)
%define OSC_DUR         32      ; f64 duration (sec; <=0 means continuous)
%define OSC_SIZE        48

section .rodata
align 16
af_zero_ps:     dd 0.0, 0.0, 0.0, 0.0
af_qtr_ps:      dd 0.25, 0.25, 0.25, 0.25
af_half_ps:     dd 0.5, 0.5, 0.5, 0.5
af_one_ps:      dd 1.0, 1.0, 1.0, 1.0
af_neg1_ps:     dd -1.0, -1.0, -1.0, -1.0
af_two_ps:      dd 2.0, 2.0, 2.0, 2.0
af_four_ps:     dd 4.0, 4.0, 4.0, 4.0
af_sin_q_ps:    dd 0.225, 0.225, 0.225, 0.225
af_abs_mask:    dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
af_pcm_scale:   dd 32767.0, 32767.0, 32767.0, 32767.0
af_ramp_0123:   dd 0.0, 1.0, 2.0, 3.0

align 8
ad_zero:        dq 0.0
ad_one:         dq 1.0
ad_1000:        dq 1000.0
ad_a4_freq:     dq 440.0
ad_cs5_freq:    dq 554.36526195
ad_e5_freq:     dq 659.25511383
ad_g_a4:        dq 0.34
ad_g_cs5:       dq 0.27
ad_g_e5:        dq 0.27

section .bss
align 16
g_oscs:         resb MAX_OSCS * OSC_SIZE

section .text

global audio_reset, audio_add_osc, audio_render_samples
global audio_get_waveform, audio_write_wav

; ============================================================================
; audio_reset() - Clears all 8 oscillator slots.
; ============================================================================
audio_reset:
    lea rdi, [rel g_oscs]
    mov esi, MAX_OSCS * OSC_SIZE
    jmp mem_zero

; ============================================================================
; audio_add_osc(edi=wave_type, xmm0=freq_f64, xmm1=gain_f64,
;               xmm2=start_f64, xmm3=dur_f64) -> eax = osc_id (0..7) or -1
; wave_type: 0=sine, 1=square, 2=sawtooth, 3=triangle
; ============================================================================
audio_add_osc:
    ; Clamp wave_type to 0..3
    cmp edi, 3
    jbe .w_ok
    xor edi, edi
.w_ok:
    lea rcx, [rel g_oscs]
    xor eax, eax
.find:
    cmp eax, MAX_OSCS
    jae .full
    cmp dword [rcx + OSC_ACTIVE], 0
    je .found
    add rcx, OSC_SIZE
    inc eax
    jmp .find
.found:
    mov dword [rcx + OSC_ACTIVE], 1
    mov [rcx + OSC_WAVE], edi
    movsd [rcx + OSC_FREQ], xmm0
    movsd [rcx + OSC_GAIN], xmm1
    movsd [rcx + OSC_START], xmm2
    movsd [rcx + OSC_DUR], xmm3
    ret
.full:
    mov eax, -1
    ret

; ----------------------------------------------------------------------------
; Internal: _audio_eval_wave4(edi=wave_type, xmm0=phase4_in_0_1) -> xmm0=sample4
; Clobbers xmm1, xmm2, xmm3. Pure SSE2 4-wide DSP synthesis.
; ----------------------------------------------------------------------------
_audio_eval_wave4:
    cmp edi, 1
    je .w_square
    cmp edi, 2
    je .w_saw
    cmp edi, 3
    je .w_tri

    ; 0: Sine via accurate parabolic + cubic refinement (max err < 0.0011)
    ; x = 1.0 - 2.0 * p   (in [-1, 1])
    mulps xmm0, [rel af_two_ps]
    movaps xmm1, [rel af_one_ps]
    subps xmm1, xmm0            ; xmm1 = x
    movaps xmm2, xmm1
    andps xmm2, [rel af_abs_mask] ; |x|
    movaps xmm3, [rel af_one_ps]
    subps xmm3, xmm2            ; 1 - |x|
    mulps xmm1, xmm3
    mulps xmm1, [rel af_four_ps] ; y = 4 * x * (1 - |x|)
    movaps xmm2, xmm1
    andps xmm2, [rel af_abs_mask] ; |y|
    mulps xmm2, xmm1            ; y * |y|
    subps xmm2, xmm1            ; y * |y| - y
    mulps xmm2, [rel af_sin_q_ps]
    addps xmm1, xmm2            ; s = y + 0.225*(y*|y| - y)
    movaps xmm0, xmm1
    ret

.w_square:
    ; p < 0.5 ? +1.0 : -1.0
    movaps xmm1, xmm0
    cmpltps xmm1, [rel af_half_ps]
    movaps xmm2, xmm1
    andps xmm2, [rel af_one_ps]
    andnps xmm1, [rel af_neg1_ps]
    orps xmm2, xmm1
    movaps xmm0, xmm2
    ret

.w_saw:
    ; 2.0 * p - 1.0
    mulps xmm0, [rel af_two_ps]
    subps xmm0, [rel af_one_ps]
    ret

.w_tri:
    ; q = frac(p + 0.25); s = 1.0 - 4.0 * |q - 0.5|
    addps xmm0, [rel af_qtr_ps]
    cvttps2dq xmm1, xmm0
    cvtdq2ps xmm1, xmm1
    subps xmm0, xmm1            ; q in [0, 1)
    subps xmm0, [rel af_half_ps]
    andps xmm0, [rel af_abs_mask]
    mulps xmm0, [rel af_four_ps]
    movaps xmm1, [rel af_one_ps]
    subps xmm1, xmm0
    movaps xmm0, xmm1
    ret

; ----------------------------------------------------------------------------
; Internal: _audio_render_range(rdi=out_f32_buf, esi=num_samples,
;                               edx=sample_rate, xmm0=start_time_f64) -> eax
; Renders num_samples starting at start_time_f64 using 4-wide SSE2 mixing.
; ----------------------------------------------------------------------------
_audio_render_range:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    ; [rsp+0]  = start_time_f64
    ; [rsp+8]  = sr_f64
    ; [rsp+16] = inv_sr_f64
    ; [rsp+24] = i_begin (i32), [rsp+28] = i_end (i32)
    ; [rsp+32] = tail_tmp[4] (16 bytes, 16-byte aligned)

    test rdi, rdi
    jz .ret_zero
    test esi, esi
    jle .ret_zero

    cmp edx, 0
    jg .sr_ok
    mov edx, 44100
.sr_ok:
    mov r12, rdi                ; out_f32_buf
    mov r13d, esi               ; num_samples
    mov r14d, edx               ; sample_rate

    movsd [rsp + 0], xmm0       ; start_time_f64
    cvtsi2sd xmm1, r14d
    movsd [rsp + 8], xmm1       ; sr_f64
    movsd xmm2, [rel ad_one]
    divsd xmm2, xmm1
    movsd [rsp + 16], xmm2      ; inv_sr_f64

    ; Zero output buffer via SSE2
    mov rdi, r12
    xorps xmm0, xmm0
    mov ecx, r13d
    shr ecx, 2
    test ecx, ecx
    jz .z_tail
.z_vec:
    movups [rdi], xmm0
    add rdi, 16
    dec ecx
    jnz .z_vec
.z_tail:
    mov ecx, r13d
    and ecx, 3
    jz .osc_init
.z_sc:
    movss [rdi], xmm0
    add rdi, 4
    dec ecx
    jnz .z_sc

.osc_init:
    lea rbx, [rel g_oscs]
    xor r15d, r15d              ; osc index 0..7

.osc_loop:
    cmp r15d, MAX_OSCS
    jae .clamp_pass
    cmp dword [rbx + OSC_ACTIVE], 0
    je .osc_next

    ; Compute active sample range [i_begin, i_end) in [0, num_samples)
    ; i_begin = max(0, (int)ceil((osc.start - start_time) * sr))
    movsd xmm0, [rbx + OSC_START]
    subsd xmm0, [rsp + 0]       ; dt_start
    mulsd xmm0, [rsp + 8]       ; * sr
    xor eax, eax
    ucomisd xmm0, [rel ad_zero]
    jbe .ib_ok
    cvttsd2si eax, xmm0
    cvtsi2sd xmm1, eax
    ucomisd xmm0, xmm1
    jbe .ib_ok
    inc eax
.ib_ok:
    cmp eax, r13d
    jge .osc_next
    mov [rsp + 24], eax         ; i_begin

    ; i_end = num_samples if dur <= 0 else min(num_samples, (int)((start+dur - start_time)*sr))
    mov ecx, r13d
    movsd xmm0, [rbx + OSC_DUR]
    ucomisd xmm0, [rel ad_zero]
    jbe .ie_ok
    addsd xmm0, [rbx + OSC_START]
    subsd xmm0, [rsp + 0]
    ucomisd xmm0, [rel ad_zero]
    jbe .osc_next
    mulsd xmm0, [rsp + 8]
    cvttsd2si edx, xmm0
    cmp edx, ecx
    jge .ie_ok
    mov ecx, edx
.ie_ok:
    cmp ecx, eax
    jle .osc_next
    mov [rsp + 28], ecx         ; i_end

    ; Compute initial fractional phase p0 at i_begin in f64:
    ;   t0 = start_time + i_begin * inv_sr - osc.start
    ;   cyc = t0 * freq
    ;   p0 = cyc - floor(cyc)  (strictly in [0.0, 1.0))
    cvtsi2sd xmm0, eax
    mulsd xmm0, [rsp + 16]
    addsd xmm0, [rsp + 0]
    subsd xmm0, [rbx + OSC_START]
    mulsd xmm0, [rbx + OSC_FREQ]
    ; floor(xmm0)
    cvttsd2si rdx, xmm0
    cvtsi2sd xmm1, rdx
    ucomisd xmm0, xmm1
    jae .fl_ok
    subsd xmm1, [rel ad_one]
.fl_ok:
    subsd xmm0, xmm1            ; p0 in [0, 1)
    cvtsd2ss xmm4, xmm0         ; xmm4 = p0 (f32)

    ; dphase = freq * inv_sr (f32)
    movsd xmm0, [rbx + OSC_FREQ]
    mulsd xmm0, [rsp + 16]
    cvtsd2ss xmm5, xmm0         ; xmm5 = dphase (f32)

    ; Build 4-wide initial phase vector: xmm8 = [p0, p0+dp, p0+2dp, p0+3dp]
    shufps xmm4, xmm4, 0
    movss xmm6, xmm5
    shufps xmm6, xmm6, 0        ; [dp, dp, dp, dp]
    movaps xmm8, [rel af_ramp_0123]
    mulps xmm8, xmm6
    addps xmm8, xmm4            ; xmm8 = p_vec

    ; xmm9 = dp4 = [4*dp, 4*dp, 4*dp, 4*dp]
    movaps xmm9, xmm6
    mulps xmm9, [rel af_four_ps]

    ; xmm10 = gain4 = [gain, gain, gain, gain]
    cvtsd2ss xmm10, [rbx + OSC_GAIN]
    shufps xmm10, xmm10, 0

    mov edi, [rbx + OSC_WAVE]
    mov eax, [rsp + 24]         ; i_begin
    mov ecx, [rsp + 28]         ; i_end
    sub ecx, eax                ; count = i_end - i_begin
    lea rsi, [r12 + rax * 4]    ; dst_ptr

    mov edx, ecx
    shr edx, 2                  ; vec4_iters
    test edx, edx
    jz .osc_tail

.osc_vec4:
    ; Wrap xmm8 into [0, 1)
    cvttps2dq xmm1, xmm8
    cvtdq2ps xmm1, xmm1
    subps xmm8, xmm1

    movaps xmm0, xmm8
    call _audio_eval_wave4      ; xmm0 = 4 wave samples
    mulps xmm0, xmm10           ; * gain
    movups xmm1, [rsi]
    addps xmm1, xmm0
    movups [rsi], xmm1

    addps xmm8, xmm9            ; p_vec += 4*dp
    add rsi, 16
    dec edx
    jnz .osc_vec4

.osc_tail:
    and ecx, 3
    jz .osc_next
    ; Evaluate final 1..3 samples using xmm8 lanes into stack scratch
    cvttps2dq xmm1, xmm8
    cvtdq2ps xmm1, xmm1
    subps xmm8, xmm1
    movaps xmm0, xmm8
    call _audio_eval_wave4
    mulps xmm0, xmm10
    movups [rsp + 32], xmm0
    xor edx, edx
.ot_lp:
    movss xmm0, [rsi + rdx * 4]
    addss xmm0, [rsp + 32 + rdx * 4]
    movss [rsi + rdx * 4], xmm0
    inc edx
    cmp edx, ecx
    jb .ot_lp

.osc_next:
    add rbx, OSC_SIZE
    inc r15d
    jmp .osc_loop

.clamp_pass:
    ; SSE2 hard clamp all output samples to [-1.0, +1.0]
    mov rdi, r12
    movaps xmm1, [rel af_neg1_ps]
    movaps xmm2, [rel af_one_ps]
    mov ecx, r13d
    shr ecx, 2
    test ecx, ecx
    jz .cl_tail
.cl_vec:
    movups xmm0, [rdi]
    maxps xmm0, xmm1
    minps xmm0, xmm2
    movups [rdi], xmm0
    add rdi, 16
    dec ecx
    jnz .cl_vec
.cl_tail:
    mov ecx, r13d
    and ecx, 3
    jz .done
.cl_sc:
    movss xmm0, [rdi]
    maxss xmm0, xmm1
    minss xmm0, xmm2
    movss [rdi], xmm0
    add rdi, 4
    dec ecx
    jnz .cl_sc

.done:
    mov eax, r13d
    jmp .out
.ret_zero:
    xor eax, eax
.out:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; audio_render_samples(rdi=out_f32_buf, esi=num_samples, edx=sample_rate) -> eax
; Renders num_samples starting at t = 0.0.
; ============================================================================
audio_render_samples:
    xorpd xmm0, xmm0
    jmp _audio_render_range

; ============================================================================
; audio_get_waveform(rdi=out_f32_buf, esi=count, xmm0=time_f64) -> eax=count
; Renders count samples starting at time_f64 at 44100 Hz for live oscilloscope.
; ============================================================================
audio_get_waveform:
    mov edx, 44100
    jmp _audio_render_range

; ============================================================================
; audio_write_wav(rdi=path_cstr, esi=duration_ms, edx=sample_rate) -> rax
; Returns 0 on success, -1 on error.
; If no oscillators are active, adds a pleasant A440+C#5+E5 major chord.
; ============================================================================
audio_write_wav:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    ; [rsp+0]  = path_cstr
    ; [rsp+8]  = f32_buf
    ; [rsp+16] = f32_alloc
    ; [rsp+24] = wav_buf
    ; [rsp+32] = wav_alloc
    ; [rsp+40] = wav_total_bytes

    test rdi, rdi
    jz .fail_early
    mov [rsp + 0], rdi
    mov qword [rsp + 8], 0
    mov qword [rsp + 24], 0

    ; Defaults: duration_ms=2000, sample_rate=44100
    cmp esi, 0
    jg .dur_ok
    mov esi, 2000
.dur_ok:
    cmp edx, 0
    jg .sr_ok
    mov edx, 44100
.sr_ok:
    mov r12d, esi               ; duration_ms
    mov r13d, edx               ; sample_rate

    ; Check if any oscillator is active
    lea rcx, [rel g_oscs]
    xor eax, eax
    xor ebx, ebx
.chk_osc:
    cmp ebx, MAX_OSCS
    jae .chk_done
    or eax, [rcx + OSC_ACTIVE]
    add rcx, OSC_SIZE
    inc ebx
    jmp .chk_osc
.chk_done:
    test eax, eax
    jnz .have_oscs

    ; Add default A-major chord (A4 440 Hz + C#5 554.37 Hz + E5 659.26 Hz)
    cvtsi2sd xmm3, r12d
    divsd xmm3, [rel ad_1000]   ; dur_sec
    xorpd xmm2, xmm2            ; start_sec = 0.0

    xor edi, edi                ; sine
    movsd xmm0, [rel ad_a4_freq]
    movsd xmm1, [rel ad_g_a4]
    call audio_add_osc

    cvtsi2sd xmm3, r12d
    divsd xmm3, [rel ad_1000]
    xorpd xmm2, xmm2
    xor edi, edi
    movsd xmm0, [rel ad_cs5_freq]
    movsd xmm1, [rel ad_g_cs5]
    call audio_add_osc

    cvtsi2sd xmm3, r12d
    divsd xmm3, [rel ad_1000]
    xorpd xmm2, xmm2
    xor edi, edi
    movsd xmm0, [rel ad_e5_freq]
    movsd xmm1, [rel ad_g_e5]
    call audio_add_osc

.have_oscs:
    ; num_samples = (duration_ms * sample_rate) / 1000
    mov eax, r12d
    imul rax, r13
    xor edx, edx
    mov ecx, 1000
    div rcx
    cmp rax, 1
    jae .ns_ok
    mov eax, 1
.ns_ok:
    mov r14, rax                ; r14 = num_samples

    ; Allocate float32 render buffer
    mov rax, r14
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    mov [rsp + 16], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rsp + 8], rax

    ; Render float32 samples
    mov rdi, rax
    mov esi, r14d
    mov edx, r13d
    call audio_render_samples

    ; Apply subtle 256-sample fade-in & fade-out envelope so WAV has zero clicks
    mov rdi, [rsp + 8]
    mov ecx, 256
    cmp r14, 512
    jae .fade_ok
    mov ecx, r14d
    shr ecx, 1
.fade_ok:
    test ecx, ecx
    jz .alloc_wav
    cvtsi2ss xmm2, ecx
    xor edx, edx
.fade_lp:
    cvtsi2ss xmm0, edx
    divss xmm0, xmm2            ; env in [0, 1)
    ; fade-in sample[edx]
    movss xmm1, [rdi + rdx * 4]
    mulss xmm1, xmm0
    movss [rdi + rdx * 4], xmm1
    ; fade-out sample[num_samples - 1 - edx]
    mov rax, r14
    dec rax
    sub rax, rdx
    movss xmm1, [rdi + rax * 4]
    mulss xmm1, xmm0
    movss [rdi + rax * 4], xmm1
    inc edx
    cmp edx, ecx
    jb .fade_lp

.alloc_wav:
    ; WAV total size = 44 + num_samples * 2
    mov rax, r14
    shl rax, 1                  ; data_bytes
    mov r15, rax                ; r15 = data_bytes
    add rax, 44
    mov [rsp + 40], rax         ; wav_total_bytes
    add rax, 4095
    and rax, ~4095
    mov [rsp + 32], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rsp + 24], rax

    ; Write standard 44-byte RIFF/WAVE 16-bit mono PCM header
    mov rdi, rax
    mov dword [rdi + 0], "RIFF"
    lea eax, [r15d + 36]
    mov dword [rdi + 4], eax    ; ChunkSize = 36 + data_bytes
    mov dword [rdi + 8], "WAVE"
    mov dword [rdi + 12], "fmt "
    mov dword [rdi + 16], 16    ; Subchunk1Size (PCM)
    mov word  [rdi + 20], 1     ; AudioFormat = 1 (PCM)
    mov word  [rdi + 22], 1     ; NumChannels = 1 (mono)
    mov dword [rdi + 24], r13d  ; SampleRate
    lea eax, [r13d + r13d]
    mov dword [rdi + 28], eax   ; ByteRate = SampleRate * 2
    mov word  [rdi + 32], 2     ; BlockAlign = 2
    mov word  [rdi + 34], 16    ; BitsPerSample = 16
    mov dword [rdi + 36], "data"
    mov dword [rdi + 40], r15d  ; Subchunk2Size = data_bytes

    ; Convert f32 [-1.0, 1.0] -> i16 [-32767, 32767] via SSE2 (4 samples/iter)
    mov rsi, [rsp + 8]          ; src f32
    lea rdi, [rdi + 44]         ; dst i16
    movaps xmm2, [rel af_pcm_scale]
    mov rcx, r14
    shr rcx, 2
    test rcx, rcx
    jz .pcm_tail
.pcm_vec:
    movups xmm0, [rsi]
    mulps xmm0, xmm2
    cvtps2dq xmm0, xmm0
    packssdw xmm0, xmm0         ; low 64 bits = 4 signed int16s
    movq [rdi], xmm0
    add rsi, 16
    add rdi, 8
    dec rcx
    jnz .pcm_vec
.pcm_tail:
    mov rcx, r14
    and rcx, 3
    jz .write_file
.pcm_sc:
    movss xmm0, [rsi]
    mulss xmm0, xmm2
    cvtss2si eax, xmm0
    cmp eax, 32767
    jle .ps_hi
    mov eax, 32767
.ps_hi:
    cmp eax, -32767
    jge .ps_lo
    mov eax, -32767
.ps_lo:
    mov [rdi], ax
    add rsi, 4
    add rdi, 2
    dec rcx
    jnz .pcm_sc

.write_file:
    ; sys_openat(AT_FDCWD, path_cstr, O_WRONLY | O_CREAT | O_TRUNC, 0644)
    mov edi, AT_FDCWD
    mov rsi, [rsp + 0]
    mov edx, O_WRONLY | O_CREAT | O_TRUNC
    mov ecx, 0o644
    call sys_openat
    test rax, rax
    js .fail
    mov rbx, rax                ; fd

    mov rdi, rbx
    mov rsi, [rsp + 24]
    mov rdx, [rsp + 40]
    call sys_write_all
    mov r12, rax                ; bytes written

    mov rdi, rbx
    call sys_close

    cmp r12, [rsp + 40]
    jne .fail
    xor ebx, ebx                ; success = 0
    jmp .cleanup

.fail:
    mov rbx, -1
.cleanup:
    mov rdi, [rsp + 8]
    test rdi, rdi
    jz .c_wav
    mov rsi, [rsp + 16]
    call mem_free_pages
.c_wav:
    mov rdi, [rsp + 24]
    test rdi, rdi
    jz .ret_rbx
    mov rsi, [rsp + 32]
    call mem_free_pages
.ret_rbx:
    mov rax, rbx
    jmp .out
.fail_early:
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
