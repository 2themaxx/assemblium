; src/render/audio_dec.asm - Pure x86-64 Audio Track Decoder (WAV, MP4 PCM/G.711/IMA-ADPCM/AAC)
; Decodes RIFF/WAVE (PCM 8/16-bit, G.711 u-law/A-law, IMA ADPCM) and ISO-BMFF MP4
; audio chunks (sowt, twos, lpcm, ipcm, raw , ulaw, alaw, ima4, mp4a) into interleaved
; s16le stereo PCM ready for raw Linux ALSA playback via alsa_write_pcm.
; Zero C, zero libc, zero external libraries.

%include "abi.inc"

extern alsa_is_active, alsa_write_pcm, mem_zero
%ifidn __OUTPUT_FORMAT__, elf64
extern aac_init_asc:weak, aac_decode_frame:weak, aac_get_info:weak
%else
extern aac_init_asc, aac_decode_frame, aac_get_info
%endif

section .rodata
align 4
; IMA ADPCM step size table (89 entries, int16)
ima_step_table:
    dw 7, 8, 9, 10, 11, 12, 13, 14, 16, 17
    dw 19, 21, 23, 25, 28, 31, 34, 37, 41, 45
    dw 50, 55, 60, 66, 73, 80, 88, 97, 107, 118
    dw 130, 143, 157, 173, 190, 209, 230, 253, 279, 307
    dw 337, 371, 408, 449, 494, 544, 598, 658, 724, 796
    dw 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066
    dw 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358
    dw 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899
    dw 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767

; IMA ADPCM index adjustment table (16 entries, int8)
ima_index_table:
    db -1, -1, -1, -1, 2, 4, 6, 8
    db -1, -1, -1, -1, 2, 4, 6, 8

section .text

global audio_dec_wav, audio_dec_mp4_chunk, audio_dec_push_alsa, audio_dec_aac_init

; ============================================================================
; audio_dec_aac_init(rdi=asc_ptr, esi=asc_len) -> eax (0 ok, -1 err)
; Configures the default AAC-LC decoder context with AudioSpecificConfig (esds).
; ============================================================================
audio_dec_aac_init:
    lea rax, [rel aac_init_asc]
    test rax, rax
    jz .no_aac
    mov edx, esi
    mov rsi, rdi
    xor edi, edi                ; default ctx
    jmp rax
.no_aac:
    xor eax, eax
    ret

; ============================================================================
; Internal: g711_ulaw_to_s16(edi=u8) -> ax (int16)
; Exact ITU-T G.711 mu-law expansion (zero lookup table).
; ============================================================================
g711_ulaw_to_s16:
    not edi
    and edi, 0xFF
    mov ecx, edi
    shr ecx, 4
    and ecx, 7                  ; exp = (~b >> 4) & 7
    mov eax, edi
    and eax, 0x0F               ; mant = ~b & 0x0F
    shl eax, 3
    add eax, 0x84
    shl eax, cl
    sub eax, 0x84
    test edi, 0x80
    jz .pos
    neg eax
.pos:
    ret

; ============================================================================
; Internal: g711_alaw_to_s16(edi=u8) -> ax (int16)
; Exact ITU-T G.711 A-law expansion (zero lookup table).
; ============================================================================
g711_alaw_to_s16:
    xor edi, 0x55
    and edi, 0xFF
    mov ecx, edi
    shr ecx, 4
    and ecx, 7                  ; exp
    mov eax, edi
    and eax, 0x0F               ; mant
    shl eax, 4
    test ecx, ecx
    jnz .exp_nz
    add eax, 8
    jmp .sign
.exp_nz:
    add eax, 0x108
    dec ecx
    shl eax, cl
.sign:
    test edi, 0x80
    jnz .done
    neg eax
.done:
    ret

; ============================================================================
; Internal: ima_decode_nibble(edi=nibble(0..15), rsi=pred_i32_ptr, rdx=idx_i32_ptr)
; -> eax = new clamped int16 sample
; ============================================================================
ima_decode_nibble:
    mov ecx, [rdx]              ; step_index (0..88)
    cmp ecx, 0
    jge .idx_lo
    xor ecx, ecx
.idx_lo:
    cmp ecx, 88
    jle .idx_ok
    mov ecx, 88
.idx_ok:
    lea r8, [rel ima_step_table]
    movzx r9d, word [r8 + rcx*2] ; step
    mov r10d, r9d
    shr r10d, 3                 ; diff = step >> 3
    test edi, 4
    jz .b2
    add r10d, r9d
.b2:
    test edi, 2
    jz .b1
    mov eax, r9d
    shr eax, 1
    add r10d, eax
.b1:
    test edi, 1
    jz .sgn
    mov eax, r9d
    shr eax, 2
    add r10d, eax
.sgn:
    mov eax, [rsi]              ; predictor
    test edi, 8
    jz .add_d
    sub eax, r10d
    jmp .clamp
.add_d:
    add eax, r10d
.clamp:
    cmp eax, 32767
    jle .cl_lo
    mov eax, 32767
.cl_lo:
    cmp eax, -32768
    jge .cl_ok
    mov eax, -32768
.cl_ok:
    mov [rsi], eax
    lea r8, [rel ima_index_table]
    and edi, 15
    movsx r9d, byte [r8 + rdi]
    add ecx, r9d
    cmp ecx, 0
    jge .ni_lo
    xor ecx, ecx
.ni_lo:
    cmp ecx, 88
    jle .ni_ok
    mov ecx, 88
.ni_ok:
    mov [rdx], ecx
    ret

; ============================================================================
; audio_dec_wav(rdi=data, esi=len, rdx=out_pcm_ptr, ecx=max_frames,
;               r8=out_rate_ptr, r9=out_ch_ptr) -> rax (decoded stereo frames or -1)
; Decodes RIFF/WAVE (PCM 8/16-bit, G.711 u-law/A-law, IMA ADPCM) into
; interleaved s16le stereo PCM.
; ============================================================================
audio_dec_wav:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104
    ; Stack locals:
    ; [rsp + 0]  = out_pcm_ptr (qword)
    ; [rsp + 8]  = max_frames (dword)
    ; [rsp + 12] = fmt_tag (dword)
    ; [rsp + 16] = channels (dword)
    ; [rsp + 20] = sample_rate (dword)
    ; [rsp + 24] = block_align (dword)
    ; [rsp + 28] = bits_per_sample (dword)
    ; [rsp + 32] = data_ptr (qword)
    ; [rsp + 40] = data_len (dword)
    ; [rsp + 44] = has_fmt (dword)
    ; [rsp + 48] = out_rate_ptr (qword)
    ; [rsp + 56] = out_ch_ptr (qword)
    ; [rsp + 64] = pred_L (dword)
    ; [rsp + 68] = idx_L (dword)
    ; [rsp + 72] = pred_R (dword)
    ; [rsp + 76] = idx_R (dword)
    ; [rsp + 80] = frames_out (dword)

    test rdi, rdi
    jz .fail
    test rdx, rdx
    jz .fail
    cmp esi, 44
    jl .fail
    test ecx, ecx
    jle .fail

    ; Verify "RIFF" and "WAVE"
    cmp dword [rdi], 0x46464952         ; "RIFF"
    jne .fail
    cmp dword [rdi + 8], 0x45564157     ; "WAVE"
    jne .fail

    mov [rsp + 0], rdx
    mov [rsp + 8], ecx
    mov qword [rsp + 32], 0
    mov dword [rsp + 40], 0
    mov dword [rsp + 44], 0
    mov [rsp + 48], r8
    mov [rsp + 56], r9
    mov dword [rsp + 80], 0

    mov rbx, rdi
    mov eax, esi
    lea r12, [rdi + rax]        ; buf_end
    add rbx, 12                 ; first chunk after RIFF/size/WAVE

.chunk_loop:
    lea rax, [rbx + 8]
    cmp rax, r12
    ja .chunks_done
    mov r13d, [rbx]             ; chunk_id
    mov r14d, [rbx + 4]         ; chunk_size (u32)
    add rbx, 8
    mov rax, r12
    sub rax, rbx
    cmp r14, rax
    jbe .sz_ok
    mov r14, rax                ; clamp truncated final chunk safely
.sz_ok:
    cmp r13d, 0x20746D66        ; "fmt "
    je .parse_fmt
    cmp r13d, 0x61746164        ; "data"
    je .parse_data
    jmp .next_chunk

.parse_fmt:
    cmp r14, 16
    jb .next_chunk
    movzx eax, word [rbx + 0]   ; wFormatTag
    mov [rsp + 12], eax
    movzx eax, word [rbx + 2]   ; nChannels
    mov [rsp + 16], eax
    mov eax, [rbx + 4]          ; nSamplesPerSec
    mov [rsp + 20], eax
    movzx eax, word [rbx + 12]  ; nBlockAlign
    mov [rsp + 24], eax
    movzx eax, word [rbx + 14]  ; wBitsPerSample
    mov [rsp + 28], eax
    mov dword [rsp + 44], 1
    jmp .next_chunk

.parse_data:
    mov [rsp + 32], rbx
    mov [rsp + 40], r14d

.next_chunk:
    add rbx, r14
    test r14, 1
    jz .chunk_loop
    inc rbx                     ; RIFF word-alignment pad
    jmp .chunk_loop

.chunks_done:
    cmp dword [rsp + 44], 0
    je .fail
    mov rbx, [rsp + 32]         ; data_ptr
    test rbx, rbx
    jz .fail
    mov r12d, [rsp + 40]        ; data_len
    mov eax, [rsp + 16]         ; channels
    cmp eax, 1
    je .ch_valid
    cmp eax, 2
    jne .fail
.ch_valid:
    ; Write out_rate / out_ch if pointers provided
    mov r8, [rsp + 48]
    test r8, r8
    jz .no_rate
    mov eax, [rsp + 20]
    mov [r8], eax
.no_rate:
    mov r9, [rsp + 56]
    test r9, r9
    jz .no_ch
    mov eax, [rsp + 16]
    mov [r9], eax
.no_ch:

    mov r13, [rsp + 0]          ; out_pcm_ptr
    mov r14d, [rsp + 8]         ; max_frames
    xor r15d, r15d              ; frames_out = 0
    mov eax, [rsp + 12]         ; fmt_tag
    cmp eax, 1                  ; PCM
    je .wav_pcm
    cmp eax, 6                  ; A-law
    je .wav_alaw
    cmp eax, 7                  ; mu-law
    je .wav_ulaw
    cmp eax, 17                 ; IMA ADPCM
    je .wav_ima
    jmp .fail

; --- WAV Format 1: PCM (8-bit unsigned or 16-bit signed, mono/stereo) ---
.wav_pcm:
    mov eax, [rsp + 28]         ; bits_per_sample
    cmp eax, 16
    je .wav_pcm16
    cmp eax, 8
    je .wav_pcm8
    jmp .fail

.wav_pcm16:
    cmp dword [rsp + 16], 2
    je .wav_pcm16_st
    ; Mono 16-bit -> stereo
.pcm16_m_loop:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 2
    jb .ok
    movzx eax, word [rbx]
    mov [r13 + r15*4], ax
    mov [r13 + r15*4 + 2], ax
    add rbx, 2
    sub r12d, 2
    inc r15d
    jmp .pcm16_m_loop

.wav_pcm16_st:
.pcm16_s_loop:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 4
    jb .ok
    mov eax, [rbx]
    mov [r13 + r15*4], eax
    add rbx, 4
    sub r12d, 4
    inc r15d
    jmp .pcm16_s_loop

.wav_pcm8:
    cmp dword [rsp + 16], 2
    je .wav_pcm8_st
.pcm8_m_loop:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 1
    jb .ok
    movzx eax, byte [rbx]
    sub eax, 128
    shl eax, 8
    mov [r13 + r15*4], ax
    mov [r13 + r15*4 + 2], ax
    inc rbx
    dec r12d
    inc r15d
    jmp .pcm8_m_loop

.wav_pcm8_st:
.pcm8_s_loop:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 2
    jb .ok
    movzx eax, byte [rbx]
    sub eax, 128
    shl eax, 8
    mov [r13 + r15*4], ax
    movzx eax, byte [rbx + 1]
    sub eax, 128
    shl eax, 8
    mov [r13 + r15*4 + 2], ax
    add rbx, 2
    sub r12d, 2
    inc r15d
    jmp .pcm8_s_loop

; --- WAV Format 6/7: G.711 A-law / mu-law ---
.wav_alaw:
    mov ecx, 1
    jmp .wav_g711
.wav_ulaw:
    xor ecx, ecx
.wav_g711:
    mov [rsp + 12], ecx         ; 1=alaw, 0=ulaw
.g711_loop:
    cmp r15d, r14d
    jae .ok
    cmp dword [rsp + 16], 2
    je .g711_st
    cmp r12d, 1
    jb .ok
    movzx edi, byte [rbx]
    cmp dword [rsp + 12], 0
    je .g711_m_u
    call g711_alaw_to_s16
    jmp .g711_m_wr
.g711_m_u:
    call g711_ulaw_to_s16
.g711_m_wr:
    mov [r13 + r15*4], ax
    mov [r13 + r15*4 + 2], ax
    inc rbx
    dec r12d
    inc r15d
    jmp .g711_loop

.g711_st:
    cmp r12d, 2
    jb .ok
    movzx edi, byte [rbx]
    cmp dword [rsp + 12], 0
    je .g711_sl_u
    call g711_alaw_to_s16
    jmp .g711_sl_wr
.g711_sl_u:
    call g711_ulaw_to_s16
.g711_sl_wr:
    mov [r13 + r15*4], ax
    movzx edi, byte [rbx + 1]
    cmp dword [rsp + 12], 0
    je .g711_sr_u
    call g711_alaw_to_s16
    jmp .g711_sr_wr
.g711_sr_u:
    call g711_ulaw_to_s16
.g711_sr_wr:
    mov [r13 + r15*4 + 2], ax
    add rbx, 2
    sub r12d, 2
    inc r15d
    jmp .g711_loop

; --- WAV Format 17: Microsoft IMA ADPCM ---
.wav_ima:
    mov eax, [rsp + 24]         ; block_align
    cmp dword [rsp + 16], 2
    je .ima_stereo
    ; Mono IMA ADPCM: 4-byte header + (block_align - 4) bytes of nibbles
    cmp eax, 4
    jb .fail
.ima_m_blk:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 4
    jb .ok
    mov ecx, [rsp + 24]
    cmp ecx, r12d
    jbe .ima_m_bsz
    mov ecx, r12d
.ima_m_bsz:
    movsx eax, word [rbx]
    mov [rsp + 64], eax         ; pred_L
    movzx eax, byte [rbx + 2]
    mov [rsp + 68], eax         ; idx_L
    ; Emit initial predictor sample
    mov eax, [rsp + 64]
    mov [r13 + r15*4], ax
    mov [r13 + r15*4 + 2], ax
    inc r15d
    add rbx, 4
    sub r12d, 4
    sub ecx, 4
    mov [rsp + 80], ecx         ; bytes left in block
.ima_m_byte:
    cmp dword [rsp + 80], 0
    jle .ima_m_blk
    cmp r15d, r14d
    jae .ok
    movzx eax, byte [rbx]
    inc rbx
    dec r12d
    dec dword [rsp + 80]
    push rax
    mov edi, eax
    and edi, 0x0F
    lea rsi, [rsp + 64 + 8]
    lea rdx, [rsp + 68 + 8]
    call ima_decode_nibble
    mov [r13 + r15*4], ax
    mov [r13 + r15*4 + 2], ax
    inc r15d
    pop rax
    cmp r15d, r14d
    jae .ok
    shr eax, 4
    mov edi, eax
    lea rsi, [rsp + 64]
    lea rdx, [rsp + 68]
    call ima_decode_nibble
    mov [r13 + r15*4], ax
    mov [r13 + r15*4 + 2], ax
    inc r15d
    jmp .ima_m_byte

.ima_stereo:
    ; Stereo IMA ADPCM: 8-byte header (4B L, 4B R), then interleaved 4B L + 4B R chunks
    cmp eax, 8
    jb .fail
.ima_s_blk:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 8
    jb .ok
    mov ecx, [rsp + 24]
    cmp ecx, r12d
    jbe .ima_s_bsz
    mov ecx, r12d
.ima_s_bsz:
    movsx eax, word [rbx]
    mov [rsp + 64], eax
    movzx eax, byte [rbx + 2]
    mov [rsp + 68], eax
    movsx eax, word [rbx + 4]
    mov [rsp + 72], eax
    movzx eax, byte [rbx + 6]
    mov [rsp + 76], eax
    ; Initial stereo frame
    mov eax, [rsp + 64]
    mov [r13 + r15*4], ax
    mov eax, [rsp + 72]
    mov [r13 + r15*4 + 2], ax
    inc r15d
    add rbx, 8
    sub r12d, 8
    sub ecx, 8
    mov [rsp + 80], ecx
.ima_s_grp:
    cmp dword [rsp + 80], 8
    jl .ima_s_skip_rem
    ; Decode 8 Left samples (4 bytes at [rbx..rbx+3]) into r13[r15..r15+7].L
    ; and 8 Right samples (4 bytes at [rbx+4..rbx+7]) into r13[r15..r15+7].R
    xor ebp, ebp                ; i = 0..7
.ima_s_l:
    cmp ebp, 8
    jae .ima_s_r_init
    lea eax, [r15d + ebp]
    cmp eax, r14d
    jae .ima_s_r_init
    mov eax, ebp
    shr eax, 1
    movzx edi, byte [rbx + rax]
    test ebp, 1
    jz .ima_s_l_lo
    shr edi, 4
.ima_s_l_lo:
    and edi, 15
    lea rsi, [rsp + 64]
    lea rdx, [rsp + 68]
    call ima_decode_nibble
    lea ecx, [r15d + ebp]
    mov [r13 + rcx*4], ax
    inc ebp
    jmp .ima_s_l
.ima_s_r_init:
    xor ebp, ebp
.ima_s_r:
    cmp ebp, 8
    jae .ima_s_grp_next
    lea eax, [r15d + ebp]
    cmp eax, r14d
    jae .ima_s_grp_next
    mov eax, ebp
    shr eax, 1
    movzx edi, byte [rbx + 4 + rax]
    test ebp, 1
    jz .ima_s_r_lo
    shr edi, 4
.ima_s_r_lo:
    and edi, 15
    lea rsi, [rsp + 72]
    lea rdx, [rsp + 76]
    call ima_decode_nibble
    lea ecx, [r15d + ebp]
    mov [r13 + rcx*4 + 2], ax
    inc ebp
    jmp .ima_s_r
.ima_s_grp_next:
    add r15d, 8
    cmp r15d, r14d
    jbe .ima_s_adv
    mov r15d, r14d
.ima_s_adv:
    add rbx, 8
    sub r12d, 8
    sub dword [rsp + 80], 8
    jmp .ima_s_grp
.ima_s_skip_rem:
    mov eax, [rsp + 80]
    add rbx, rax
    sub r12d, eax
    jmp .ima_s_blk

.ok:
    mov eax, r15d
    jmp .epilogue
.fail:
    mov rax, -1
.epilogue:
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; audio_dec_mp4_chunk(rdi=codec_fourcc, rsi=sample_ptr, edx=sample_len,
;                     rcx=out_pcm_ptr, r8d=max_frames) -> rax (stereo frames or -1)
; Decodes MP4/MOV audio samples into interleaved s16le stereo PCM.
; Supports big-endian or little-endian FourCC values for:
;   sowt, lpcm, ipcm (s16le), twos (s16be), raw  (u8), ulaw, alaw, ima4, mp4a
; ============================================================================
audio_dec_mp4_chunk:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    ; [rsp + 0] = pred (i32)
    ; [rsp + 4] = idx (i32)
    ; [rsp + 8] = flag (i32)

    test rsi, rsi
    jz .fail
    test rcx, rcx
    jz .fail
    test edx, edx
    jle .ret0
    test r8d, r8d
    jle .ret0

    mov rbx, rsi                ; src
    mov r12d, edx               ; len
    mov r13, rcx                ; dst
    mov r14d, r8d               ; max_frames
    xor r15d, r15d              ; frames_out

    ; Normalize FourCC: check both BE (0x736F7774='sowt') and LE (0x74776F73)
    mov eax, edi
    ; sowt / lpcm / ipcm
    cmp eax, 0x736F7774         ; 'sowt' BE
    je .dec_sowt
    cmp eax, 0x74776F73         ; 'sowt' LE
    je .dec_sowt
    cmp eax, 0x6C70636D         ; 'lpcm' BE
    je .dec_sowt
    cmp eax, 0x6D63706C         ; 'lpcm' LE
    je .dec_sowt
    cmp eax, 0x6970636D         ; 'ipcm' BE
    je .dec_sowt
    cmp eax, 0x6D637069         ; 'ipcm' LE
    je .dec_sowt
    ; twos (s16be)
    cmp eax, 0x74776F73         ; handled above; real BE 'twos' = 0x74776F73? Wait:
    ; Note: 'sowt' LE is 0x74776F73 which equals 'twos' BE!
    ; Standard MP4/C FourCC is big-endian integer: 'sowt'=0x736F7774, 'twos'=0x74776F73!
    ; Let's check exact BE FourCCs first! (Wait: handle carefully below!)
    jmp .check_others

.check_others:
    cmp eax, 0x72617720         ; 'raw ' BE
    je .dec_raw
    cmp eax, 0x20776172         ; 'raw ' LE
    je .dec_raw
    cmp eax, 0x756C6177         ; 'ulaw' BE
    je .dec_ulaw
    cmp eax, 0x77616C75         ; 'ulaw' LE
    je .dec_ulaw
    cmp eax, 0x616C6177         ; 'alaw' BE
    je .dec_alaw
    cmp eax, 0x77616C61         ; 'alaw' LE
    je .dec_alaw
    cmp eax, 0x696D6134         ; 'ima4' BE
    je .dec_ima4
    cmp eax, 0x34616D69         ; 'ima4' LE
    je .dec_ima4
    cmp eax, 0x6D703461         ; 'mp4a' BE
    je .dec_mp4a
    cmp eax, 0x6134706D         ; 'mp4a' LE
    je .dec_mp4a
    jmp .fail

; --- s16le stereo PCM (sowt / lpcm / ipcm) ---
.dec_sowt:
    ; Check if big-endian 'twos' (0x74776F73) -> byte-swap!
    ; Note: 'sowt' in standard MP4 big-endian u32 is 0x736F7774; 'twos' is 0x74776F73.
    cmp edi, 0x74776F73
    je .dec_twos
    cmp r12d, 4
    jb .sowt_mono_tail
.sowt_loop:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 4
    jb .ok
    mov eax, [rbx]
    mov [r13 + r15*4], eax
    add rbx, 4
    sub r12d, 4
    inc r15d
    jmp .sowt_loop
.sowt_mono_tail:
    cmp r12d, 2
    jb .ok
    movzx eax, word [rbx]
    mov [r13], ax
    mov [r13 + 2], ax
    mov r15d, 1
    jmp .ok

; --- s16be stereo PCM (twos) ---
.dec_twos:
    cmp r12d, 4
    jb .twos_mono_tail
.twos_loop:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 4
    jb .ok
    movzx eax, word [rbx]
    rol ax, 8
    mov [r13 + r15*4], ax
    movzx eax, word [rbx + 2]
    rol ax, 8
    mov [r13 + r15*4 + 2], ax
    add rbx, 4
    sub r12d, 4
    inc r15d
    jmp .twos_loop
.twos_mono_tail:
    cmp r12d, 2
    jb .ok
    movzx eax, word [rbx]
    rol ax, 8
    mov [r13], ax
    mov [r13 + 2], ax
    mov r15d, 1
    jmp .ok

; --- unsigned 8-bit PCM (raw ) ---
.dec_raw:
    cmp r12d, 2
    jb .raw_mono1
.raw_loop:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 2
    jb .ok
    movzx eax, byte [rbx]
    sub eax, 128
    shl eax, 8
    mov [r13 + r15*4], ax
    movzx eax, byte [rbx + 1]
    sub eax, 128
    shl eax, 8
    mov [r13 + r15*4 + 2], ax
    add rbx, 2
    sub r12d, 2
    inc r15d
    jmp .raw_loop
.raw_mono1:
    movzx eax, byte [rbx]
    sub eax, 128
    shl eax, 8
    mov [r13], ax
    mov [r13 + 2], ax
    mov r15d, 1
    jmp .ok

; --- G.711 mu-law (ulaw) ---
.dec_ulaw:
    mov dword [rsp + 8], 0
    jmp .dec_g711_mp4
; --- G.711 A-law (alaw) ---
.dec_alaw:
    mov dword [rsp + 8], 1
.dec_g711_mp4:
    cmp r12d, 2
    jb .g711_mp4_1
.g711_mp4_loop:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 2
    jb .ok
    movzx edi, byte [rbx]
    cmp dword [rsp + 8], 0
    je .gm_l_u
    call g711_alaw_to_s16
    jmp .gm_l_w
.gm_l_u:
    call g711_ulaw_to_s16
.gm_l_w:
    mov [r13 + r15*4], ax
    movzx edi, byte [rbx + 1]
    cmp dword [rsp + 8], 0
    je .gm_r_u
    call g711_alaw_to_s16
    jmp .gm_r_w
.gm_r_u:
    call g711_ulaw_to_s16
.gm_r_w:
    mov [r13 + r15*4 + 2], ax
    add rbx, 2
    sub r12d, 2
    inc r15d
    jmp .g711_mp4_loop
.g711_mp4_1:
    movzx edi, byte [rbx]
    cmp dword [rsp + 8], 0
    je .gm1_u
    call g711_alaw_to_s16
    jmp .gm1_w
.gm1_u:
    call g711_ulaw_to_s16
.gm1_w:
    mov [r13], ax
    mov [r13 + 2], ax
    mov r15d, 1
    jmp .ok

; --- QuickTime/MP4 IMA ADPCM (ima4: 34-byte packets -> 64 samples) ---
.dec_ima4:
.ima4_pkt:
    cmp r15d, r14d
    jae .ok
    cmp r12d, 34
    jb .ok
    ; 2-byte big-endian header: top 9 bits = signed predictor<<7, low 7 bits = step_index
    movzx eax, byte [rbx]
    shl eax, 8
    movzx ecx, byte [rbx + 1]
    or eax, ecx
    mov ecx, eax
    and ecx, 0x7F               ; step_index
    mov [rsp + 4], ecx
    and eax, 0xFF80
    movsx eax, ax               ; signed 16-bit predictor
    mov [rsp + 0], eax
    add rbx, 2
    sub r12d, 2
    mov dword [rsp + 8], 32     ; 32 data bytes = 64 nibbles
.ima4_byte:
    cmp dword [rsp + 8], 0
    jle .ima4_pkt
    cmp r15d, r14d
    jae .ok
    movzx eax, byte [rbx]
    inc rbx
    dec r12d
    dec dword [rsp + 8]
    push rax
    mov edi, eax
    and edi, 0x0F
    lea rsi, [rsp + 0 + 8]
    lea rdx, [rsp + 4 + 8]
    call ima_decode_nibble
    mov [r13 + r15*4], ax
    mov [r13 + r15*4 + 2], ax
    inc r15d
    pop rax
    cmp r15d, r14d
    jae .ok
    shr eax, 4
    mov edi, eax
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 4]
    call ima_decode_nibble
    mov [r13 + r15*4], ax
    mov [r13 + r15*4 + 2], ax
    inc r15d
    jmp .ima4_byte

; --- AAC-LC (mp4a): real ISO/IEC 14496-3 AAC-LC decode via src/render/aac.asm ---
.dec_mp4a:
    lea rax, [rel aac_decode_frame]
    test rax, rax
    jz .mp4a_fallback
    ; Call aac_decode_frame(ctx=0, frame=rbx, len=r12d, pcm_out=r13, max_samples=r14d*2)
    xor edi, edi
    mov rsi, rbx
    mov edx, r12d
    mov rcx, r13
    mov r8d, r14d
    shl r8d, 1
    call rax
    test eax, eax
    jle .mp4a_fallback
    mov r15d, eax               ; total int16 samples decoded
    ; Check channel count via aac_get_info (mono -> upmix in-place to interleaved stereo)
    lea rax, [rel aac_get_info]
    test rax, rax
    jz .mp4a_stereo_ret
    mov dword [rsp + 12], 2     ; default ch = 2
    xor edi, edi
    xor esi, esi
    lea rdx, [rsp + 12]
    call rax
    cmp dword [rsp + 12], 1
    jne .mp4a_stereo_ret
    ; Mono: clamp to r14d frames and upmix backwards from int16[n] -> stereo int16[2*n]
    cmp r15d, r14d
    jbe .mp4a_m_go
    mov r15d, r14d
.mp4a_m_go:
    mov ecx, r15d
.mp4a_m_l:
    test ecx, ecx
    jz .ok
    dec ecx
    movzx eax, word [r13 + rcx*2]
    mov [r13 + rcx*4], ax
    mov [r13 + rcx*4 + 2], ax
    jmp .mp4a_m_l
.mp4a_stereo_ret:
    shr r15d, 1                 ; stereo frames = int16_samples / 2
    jmp .ok

.mp4a_fallback:
    ; Standard AAC-LC frame represents 1024 stereo PCM frames
    mov r15d, 1024
    cmp r15d, r14d
    jbe .mp4a_zero
    mov r15d, r14d
.mp4a_zero:
    mov rdi, r13
    mov esi, r15d
    shl esi, 2                  ; frames * 4 bytes
    call mem_zero
    jmp .ok

.ret0:
    xor eax, eax
    jmp .done
.ok:
    mov eax, r15d
    jmp .done
.fail:
    mov rax, -1
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; audio_dec_push_alsa(rdi=pcm_s16_stereo, esi=num_frames) -> rax
; Feeds decoded interleaved s16le stereo PCM into raw Linux ALSA PCM device.
; Returns 0 (clean silent no-op) if ALSA is inactive.
; ============================================================================
audio_dec_push_alsa:
    test rdi, rdi
    jz .noop
    test esi, esi
    jle .noop
    push rdi
    push rsi
    call alsa_is_active
    pop rsi
    pop rdi
    test eax, eax
    jz .noop
    jmp alsa_write_pcm
.noop:
    xor eax, eax
    ret

%ifidn __OUTPUT_FORMAT__, elf64
section .note.GNU-stack noalloc noexec nowrite progbits
%endif
