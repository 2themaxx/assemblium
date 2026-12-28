#!/usr/bin/env python3
"""Standalone pure-ASM verification suite for Assemblium v0.10.0 Media & Modern Codecs:
  1. ISO/IEC 14496-3 AAC-LC decoder (ADTS + raw MP4 frames via AudioSpecificConfig)
  2. ITU-T H.264 Main Profile (profile_idc=77, CABAC + I/P/B slices)
  3. Non-faststart MP4 (moov after mdat) + esds AAC extraction
  4. Fragmented MP4 (moof/traf/trun/mdat) chunk-by-chunk via pure-ASM MediaSource (MSE)
  5. Cross-platform NASM assembly (elf64, win64, macho64), 0 dir32 relocs & size budget
"""

import math
import os
import struct
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEST_DIR = os.path.join(ROOT, "build", "test_media_v10")

BASELINE_SIZES = {
    "aac": 0,
    "h264": 23258,
    "mp4": 4971,
    "audio_dec": 2861,
}

REQUIRED_SYMBOLS = {
    "aac.o": [
        "aac_ctx_new",
        "aac_ctx_free",
        "aac_init_asc",
        "aac_decode_frame",
        "aac_decode_adts",
        "aac_get_info",
    ],
    "h264.o": [
        "h264_init_avcc",
        "h264_decode_nal_stream",
        "h264_decode_annexb",
        "h264_reset",
        "h264_get_dims",
        "h264_get_last_poc",
    ],
    "audio_dec.o": [
        "audio_dec_wav",
        "audio_dec_mp4_chunk",
        "audio_dec_push_alsa",
        "audio_dec_aac_init",
    ],
    "mp4.o": [
        "mp4_is_mp4",
        "mp4_decode",
        "mp4_tick_videos",
        "mp4_reset_videos",
        "mp4_video_control",
        "mp4_video_get_state",
        "mse_create",
        "mse_close",
        "mse_reset_all",
        "mse_is_type_supported",
        "mse_append_buffer",
        "mse_get_video_frame",
        "mse_get_audio_pcm",
        "mse_bind_node",
        "mse_find_by_node",
    ],
}

# 100% Pure x86-64 NASM test driver (zero C, zero libc, linked with ld --nostdlib -static)
DRIVER_ASM = r"""; Pure x86-64 NASM standalone test driver for AAC-LC, H.264 Main Profile, MP4 & MSE
%include "syscall.inc"
%include "abi.inc"

extern sys_openat, sys_fstat, sys_read_full, sys_write_all, sys_close, sys_exit_group
extern mem_alloc_pages, mem_free_pages, mem_zero
extern aac_ctx_new, aac_ctx_free, aac_init_asc, aac_decode_frame, aac_decode_adts
extern h264_decode_nal_stream, h264_get_last_poc, h264_reset
extern mp4_is_mp4, mp4_decode, mp4_video_get_state, mp4_reset_videos
extern mse_create, mse_close, mse_reset_all, mse_is_type_supported
extern mse_append_buffer, mse_get_video_frame, mse_get_audio_pcm
extern mse_bind_node, mse_find_by_node

section .rodata
s_mime_ok1:     db 'video/mp4; codecs="avc1.4D401E, mp4a.40.2"', 0
s_mime_ok1_len  equ $ - s_mime_ok1 - 1
s_mime_ok2:     db "audio/mp4", 0
s_mime_ok2_len  equ $ - s_mime_ok2 - 1
s_mime_ok3:     db 'video/webm; codecs="vp8"', 0
s_mime_ok3_len  equ $ - s_mime_ok3 - 1
s_mime_bad1:    db "video/x-msvideo", 0
s_mime_bad1_len equ $ - s_mime_bad1 - 1
s_mime_bad2:    db "image/png", 0
s_mime_bad2_len equ $ - s_mime_bad2 - 1
s_ok_msg:       db "ASM_DRIVER_OK", 10, 0
s_ok_len        equ $ - s_ok_msg - 1

section .bss
align 8
g_stat:         resb 144
g_img:          resb IMG_SIZE
g_mp4st:        resb 64
g_pcm_ptr:      resq 1
g_vid_ptr:      resq 1
g_u32_a:        resd 1
g_u32_b:        resd 1
g_u32_c:        resd 1
g_hdr:          resd 4
g_bgra:         resb 160 * 120 * 4
g_pcm_tmp:      resw 2048

section .text
global _start

; helper: slurp_file(rdi=path_cstr, rsi=out_len_ptr) -> rax=buf_ptr (or 0)
slurp_file:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rsi
    mov rsi, rdi
    mov edi, -100               ; AT_FDCWD
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .err
    mov r13, rax                ; fd
    mov rdi, r13
    lea rsi, [rel g_stat]
    call sys_fstat
    mov r14, [rel g_stat + 48]  ; st_size
    test r14, r14
    jle .err_c
    lea rdi, [r14 + 4095]
    and rdi, ~4095
    call mem_alloc_pages
    test rax, rax
    jz .err_c
    mov rbx, rax
    mov rdi, r13
    mov rsi, rbx
    mov rdx, r14
    call sys_read_full
    mov rdi, r13
    call sys_close
    mov [r12], r14
    mov rax, rbx
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.err_c:
    mov rdi, r13
    call sys_close
.err:
    xor eax, eax
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; helper: write_file(rdi=path_cstr, rsi=buf, rdx=len) -> rax (0/-1)
write_file:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13, rdx
    mov rsi, rdi
    mov edi, -100
    mov edx, 577                ; O_WRONLY|O_CREAT|O_TRUNC
    mov ecx, 0644o
    call sys_openat
    test rax, rax
    js .err
    mov rbx, rax
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call sys_write_all
    mov rdi, rbx
    call sys_close
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.err:
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

; argv dispatch:
;   mode "adts" <in.aac> <out.pcm> <out_meta.bin>
;   mode "rawaac" <in_frames.bin> <out.pcm>
;   mode "h264" <in_au.bin> <out_frames.bin>
;   mode "mp4nf" <in.mp4> <out_poster.bgra> <out_meta.bin>
;   mode "mse" <init.mp4> <frag1.m4s> <frag2.m4s> <out_f1.bgra> <out_f2.bgra> <out_aud.pcm> <out_meta.bin>
_start:
    mov rax, [rsp]              ; argc
    cmp rax, 3
    jl .fail
    mov r12, [rsp + 16]         ; argv[1] = mode string
    movzx eax, byte [r12]
    cmp al, 'a'
    je .mode_adts
    cmp al, 'r'
    je .mode_rawaac
    cmp al, 'h'
    je .mode_h264
    cmp al, 'n'
    je .mode_mp4nf
    cmp al, 'm'
    je .mode_mse
    jmp .fail

; --- Mode 1: ADTS AAC-LC decode ---
.mode_adts:
    sub rsp, 16
    mov rdi, [rsp + 16 + 24]    ; argv[2] in.aac
    mov rsi, rsp
    call slurp_file
    test rax, rax
    jz .fail
    mov rdi, rax
    mov rsi, [rsp]
    lea rdx, [rel g_pcm_ptr]
    lea rcx, [rel g_u32_a]      ; samples
    lea r8,  [rel g_u32_b]      ; rate
    lea r9,  [rel g_u32_c]      ; ch
    call aac_decode_adts
    test eax, eax
    jnz .fail

    mov rdi, [rsp + 16 + 32]    ; argv[3] out.pcm
    mov rsi, [rel g_pcm_ptr]
    mov edx, [rel g_u32_a]
    shl rdx, 1
    call write_file
    test rax, rax
    jnz .fail

    mov eax, [rel g_u32_a]
    mov [rel g_hdr + 0], eax
    mov eax, [rel g_u32_b]
    mov [rel g_hdr + 4], eax
    mov eax, [rel g_u32_c]
    mov [rel g_hdr + 8], eax
    mov rdi, [rsp + 16 + 40]    ; argv[4] out_meta.bin
    lea rsi, [rel g_hdr]
    mov edx, 12
    call write_file
    jmp .ok

; --- Mode 2: Raw MP4 AAC-LC frames (u32 asc_len + asc + [u32 flen + frame]*) ---
.mode_rawaac:
    sub rsp, 16
    mov rdi, [rsp + 16 + 24]    ; argv[2] in_frames.bin
    mov rsi, rsp
    call slurp_file
    test rax, rax
    jz .fail
    mov r12, rax
    mov r13, rax
    add r13, [rsp]

    call aac_ctx_new
    test rax, rax
    jz .fail
    mov rbx, rax

    ; Read ASC
    mov edx, [r12]
    add r12, 4
    mov rdi, rbx
    mov rsi, r12
    push rdx
    call aac_init_asc
    pop rdx
    test eax, eax
    jnz .fail
    add r12, rdx

    ; Open output PCM file
    mov edi, -100
    mov rsi, [rsp + 16 + 32]    ; argv[3] out.pcm
    mov edx, 577
    mov ecx, 0644o
    call sys_openat
    test rax, rax
    js .fail
    mov r14, rax

.ra_loop:
    lea rax, [r12 + 4]
    cmp rax, r13
    ja .ra_done
    mov ebp, [r12]
    add r12, 4
    lea rax, [r12 + rbp]
    cmp rax, r13
    ja .ra_done
    mov rdi, rbx
    mov rsi, r12
    mov edx, ebp
    lea rcx, [rel g_pcm_tmp]
    mov r8d, 2048
    call aac_decode_frame
    test eax, eax
    jle .ra_next
    mov rdi, r14
    lea rsi, [rel g_pcm_tmp]
    mov edx, eax
    shl rdx, 1
    call sys_write_all
.ra_next:
    add r12, rbp
    jmp .ra_loop
.ra_done:
    mov rdi, r14
    call sys_close
    mov rdi, rbx
    call aac_ctx_free
    jmp .ok

; --- Mode 3: H.264 Main Profile access units -> (rc, poc, BGRA)* ---
.mode_h264:
    sub rsp, 16
    mov rdi, [rsp + 16 + 24]    ; argv[2] in_au.bin
    mov rsi, rsp
    call slurp_file
    test rax, rax
    jz .fail
    mov r12, rax
    mov r13, rax
    add r13, [rsp]

    mov edi, -100
    mov rsi, [rsp + 16 + 32]    ; argv[3] out_frames.bin
    mov edx, 577
    mov ecx, 0644o
    call sys_openat
    test rax, rax
    js .fail
    mov r14, rax

.h264_loop:
    lea rax, [r12 + 4]
    cmp rax, r13
    ja .h264_done
    mov ebp, [r12]
    add r12, 4
    lea rax, [r12 + rbp]
    cmp rax, r13
    ja .h264_done

    mov rdi, r12
    mov esi, ebp
    lea rdx, [rel g_bgra]
    mov ecx, 160
    mov r8d, 120
    call h264_decode_nal_stream
    mov [rel g_hdr + 0], eax
    call h264_get_last_poc
    mov [rel g_hdr + 4], eax

    mov rdi, r14
    lea rsi, [rel g_hdr]
    mov edx, 8
    call sys_write_all
    mov rdi, r14
    lea rsi, [rel g_bgra]
    mov edx, 160 * 120 * 4
    call sys_write_all

    add r12, rbp
    jmp .h264_loop
.h264_done:
    mov rdi, r14
    call sys_close
    call h264_reset
    jmp .ok

; --- Mode 4: Non-faststart MP4 (moov after mdat) ---
.mode_mp4nf:
    sub rsp, 16
    mov rdi, [rsp + 16 + 24]    ; argv[2] in.mp4
    mov rsi, rsp
    call slurp_file
    test rax, rax
    jz .fail
    mov r12, rax
    mov r13, [rsp]

    mov rdi, r12
    mov rsi, r13
    call mp4_is_mp4
    cmp eax, 1
    jne .fail

    lea rdi, [rel g_img]
    mov esi, IMG_SIZE
    call mem_zero
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel g_img]
    xor ecx, ecx
    call mp4_decode
    test rax, rax
    jnz .fail

    xor edi, edi
    lea rsi, [rel g_mp4st]
    call mp4_video_get_state
    test rax, rax
    jnz .fail

    ; Write poster BGRA
    mov rdi, [rsp + 16 + 32]    ; argv[3] out_poster.bgra
    mov rsi, [rel g_img + IMG_PIXELS]
    mov eax, [rel g_img + IMG_WIDTH]
    imul eax, [rel g_img + IMG_HEIGHT]
    shl rax, 2
    mov rdx, rax
    call write_file
    test rax, rax
    jnz .fail

    ; Write meta: w, h, frame_count, has_audio
    mov eax, [rel g_img + IMG_WIDTH]
    mov [rel g_hdr + 0], eax
    mov eax, [rel g_img + IMG_HEIGHT]
    mov [rel g_hdr + 4], eax
    mov eax, [rel g_mp4st + 32] ; frame_count
    mov [rel g_hdr + 8], eax
    mov eax, [rel g_mp4st + 36] ; has_audio
    mov [rel g_hdr + 12], eax
    mov rdi, [rsp + 16 + 40]    ; argv[4] out_meta.bin
    lea rsi, [rel g_hdr]
    mov edx, 16
    call write_file

    mov rdi, [rel g_img + IMG_PIXELS]
    mov rsi, [rel g_img + IMG_ALLOC_SIZE]
    call mem_free_pages
    call mp4_reset_videos
    jmp .ok

; --- Mode 5: Fragmented MP4 chunk-by-chunk via MediaSource (MSE) ---
.mode_mse:
    sub rsp, 32
    ; Check mse_is_type_supported positive & negative cases
    lea rdi, [rel s_mime_ok1]
    mov esi, s_mime_ok1_len
    call mse_is_type_supported
    cmp eax, 1
    jne .fail
    lea rdi, [rel s_mime_ok2]
    mov esi, s_mime_ok2_len
    call mse_is_type_supported
    cmp eax, 1
    jne .fail
    lea rdi, [rel s_mime_ok3]
    mov esi, s_mime_ok3_len
    call mse_is_type_supported
    cmp eax, 1
    jne .fail
    lea rdi, [rel s_mime_bad1]
    mov esi, s_mime_bad1_len
    call mse_is_type_supported
    test eax, eax
    jnz .fail
    lea rdi, [rel s_mime_bad2]
    mov esi, s_mime_bad2_len
    call mse_is_type_supported
    test eax, eax
    jnz .fail

    ; Create MSE slot & test node binding
    call mse_create
    test eax, eax
    js .fail
    mov ebx, eax                ; mse_id
    mov edi, ebx
    mov esi, 42
    call mse_bind_node
    mov edi, 42
    call mse_find_by_node
    cmp eax, ebx
    jne .fail

    ; Append init segment (argv[2])
    mov rdi, [rsp + 32 + 24]
    mov rsi, rsp
    call slurp_file
    test rax, rax
    jz .fail
    mov edi, ebx
    mov rsi, rax
    mov rdx, [rsp]
    call mse_append_buffer
    test eax, eax
    jnz .fail

    ; Append frag1 (argv[3])
    mov rdi, [rsp + 32 + 32]
    mov rsi, rsp
    call slurp_file
    test rax, rax
    jz .fail
    mov edi, ebx
    mov rsi, rax
    mov rdx, [rsp]
    call mse_append_buffer
    test eax, eax
    jnz .fail

    ; Get video frame after frag1 & write argv[5]
    mov edi, ebx
    lea rsi, [rel g_vid_ptr]
    lea rdx, [rel g_u32_a]
    lea rcx, [rel g_u32_b]
    call mse_get_video_frame
    cmp eax, 1
    jne .fail
    call h264_get_last_poc
    mov [rel g_hdr + 0], eax    ; poc1
    mov rdi, [rsp + 32 + 48]    ; argv[5] out_f1.bgra
    mov rsi, [rel g_vid_ptr]
    mov eax, [rel g_u32_a]
    imul eax, [rel g_u32_b]
    shl rax, 2
    mov rdx, rax
    call write_file
    test rax, rax
    jnz .fail

    ; Append frag2 (argv[4])
    mov rdi, [rsp + 32 + 40]
    mov rsi, rsp
    call slurp_file
    test rax, rax
    jz .fail
    mov edi, ebx
    mov rsi, rax
    mov rdx, [rsp]
    call mse_append_buffer
    test eax, eax
    jnz .fail

    ; Get video frame after frag2 & write argv[6]
    mov edi, ebx
    lea rsi, [rel g_vid_ptr]
    lea rdx, [rel g_u32_a]
    lea rcx, [rel g_u32_b]
    call mse_get_video_frame
    cmp eax, 1
    jne .fail
    call h264_get_last_poc
    mov [rel g_hdr + 4], eax    ; poc2
    mov rdi, [rsp + 32 + 56]    ; argv[6] out_f2.bgra
    mov rsi, [rel g_vid_ptr]
    mov eax, [rel g_u32_a]
    imul eax, [rel g_u32_b]
    shl rax, 2
    mov rdx, rax
    call write_file
    test rax, rax
    jnz .fail

    ; Get decoded AAC-LC PCM & write argv[7]
    mov edi, ebx
    lea rsi, [rel g_pcm_ptr]
    lea rdx, [rel g_u32_a]      ; samples
    lea rcx, [rel g_u32_b]      ; rate
    call mse_get_audio_pcm
    cmp eax, 1
    jne .fail
    mov rdi, [rsp + 32 + 64]    ; argv[7] out_aud.pcm
    mov rsi, [rel g_pcm_ptr]
    mov edx, [rel g_u32_a]
    shl rdx, 1
    call write_file
    test rax, rax
    jnz .fail

    ; Write meta (poc1, poc2, aud_samples, aud_rate) to argv[8]
    mov eax, [rel g_u32_a]
    mov [rel g_hdr + 8], eax
    mov eax, [rel g_u32_b]
    mov [rel g_hdr + 12], eax
    mov rdi, [rsp + 32 + 72]    ; argv[8] out_meta.bin
    lea rsi, [rel g_hdr]
    mov edx, 16
    call write_file

    mov edi, ebx
    call mse_close
    call mse_reset_all

.ok:
    mov edi, 1
    lea rsi, [rel s_ok_msg]
    mov edx, s_ok_len
    call sys_write_all
    xor edi, edi
    call sys_exit_group
.fail:
    mov edi, 1
    call sys_exit_group

section .note.GNU-stack noalloc noexec nowrite progbits
"""


def run(cmd, **kw):
    r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, **kw)
    if r.returncode != 0:
        print(f"CMD FAILED ({r.returncode}): {' '.join(cmd)}")
        if r.stdout:
            print("STDOUT:\n" + r.stdout)
        if r.stderr:
            print("STDERR:\n" + r.stderr)
        sys.exit(1)
    return r.stdout


def get_text_rodata_size(obj_path):
    out = run(["size", obj_path])
    lines = [ln.strip() for ln in out.strip().splitlines() if ln.strip()]
    return int(lines[-1].split()[0])


def psnr_bgra_vs_rgb(bgra, rgb, w, h):
    sse = 0.0
    n = w * h
    for i in range(n):
        db = bgra[i * 4 + 0] - rgb[i * 3 + 2]
        dg = bgra[i * 4 + 1] - rgb[i * 3 + 1]
        dr = bgra[i * 4 + 2] - rgb[i * 3 + 0]
        sse += dr * dr + dg * dg + db * db
    mse = sse / (n * 3.0)
    return 99.99 if mse == 0.0 else 10.0 * math.log10((255.0 * 255.0) / mse)


def eval_pcm(dec_bytes, ref_bytes, rate, expected_freq=440.0):
    dec = struct.unpack("<" + "h" * (len(dec_bytes) // 2), dec_bytes)
    ref = struct.unpack("<" + "h" * (len(ref_bytes) // 2), ref_bytes)
    rms = math.sqrt(sum(x * x for x in dec) / max(len(dec), 1))

    # Best alignment across standard AAC priming lags (0, +-1024, +-2048)
    best_corr = -2.0
    best_snr = -99.0
    for lag in (0, 1024, 2048, -1024, -2048):
        a, b = (dec[lag:], ref) if lag >= 0 else (dec, ref[-lag:])
        n = min(len(a), len(b))
        if n < 4096:
            continue
        margin = min(2048, n // 5)
        a_s = a[margin : n - margin]
        b_s = b[margin : n - margin]
        sa = math.sqrt(sum(x * x for x in a_s))
        sb = math.sqrt(sum(x * x for x in b_s))
        if sa < 1.0 or sb < 1.0:
            continue
        corr = sum(x * y for x, y in zip(a_s, b_s)) / (sa * sb)
        err = sum((x - y) ** 2 for x, y in zip(a_s, b_s))
        snr = 10.0 * math.log10(sum(y * y for y in b_s) / max(err, 1e-9))
        if corr > best_corr:
            best_corr, best_snr = corr, snr

    # Dominant frequency via DFT around expected_freq on steady-state mono/left slice
    stride = 1 if len(dec) <= int(rate * 0.7) else 2
    sig = dec[2048 : min(len(dec), 2048 + 4096 * stride) : stride]
    best_f, best_mag = 0.0, -1.0
    for f in range(300, 601, 5):
        re_s = sum(sig[k] * math.cos(2.0 * math.pi * f * k / rate) for k in range(len(sig)))
        im_s = sum(sig[k] * math.sin(2.0 * math.pi * f * k / rate) for k in range(len(sig)))
        mag = re_s * re_s + im_s * im_s
        if mag > best_mag:
            best_mag, best_f = mag, float(f)
    return len(dec), rms, best_corr, best_snr, best_f


def split_top_boxes(data):
    boxes = []
    pos = 0
    while pos + 8 <= len(data):
        sz = struct.unpack_from(">I", data, pos)[0]
        fcc = data[pos + 4 : pos + 8]
        if sz == 1 and pos + 16 <= len(data):
            sz = struct.unpack_from(">Q", data, pos + 8)[0]
        elif sz == 0:
            sz = len(data) - pos
        if sz < 8 or pos + sz > len(data):
            break
        boxes.append((fcc, data[pos : pos + sz]))
        pos += sz
    return boxes


def extract_mp4_aac_frames(mp4_bytes):
    """Minimal ISO-BMFF parser in Python to extract ASC + raw AAC frames for testing aac_init_asc/aac_decode_frame."""
    def find_box(buf, target):
        p = 0
        while p + 8 <= len(buf):
            sz = struct.unpack_from(">I", buf, p)[0]
            fcc = buf[p + 4 : p + 8]
            if sz == 0:
                sz = len(buf) - p
            if fcc == target:
                return buf[p + 8 : p + sz]
            p += sz
        return None

    moov = find_box(mp4_bytes, b"moov")
    trak = find_box(moov, b"trak")
    mdia = find_box(trak, b"mdia")
    minf = find_box(mdia, b"minf")
    stbl = find_box(minf, b"stbl")
    stsd = find_box(stbl, b"stsd")
    mp4a = stsd[8:]
    # Find esds inside mp4a
    esds_pos = mp4a.find(b"esds")
    esds = mp4a[esds_pos + 8 :]
    # Locate tag 0x05 (DecoderSpecificInfo) inside esds
    idx = esds.find(b"\x05")
    # Walk descriptors properly
    p = 0
    asc = None
    while p < len(esds):
        tag = esds[p]; p += 1
        dlen = 0
        for _ in range(4):
            b = esds[p]; p += 1
            dlen = (dlen << 7) | (b & 0x7F)
            if not (b & 0x80):
                break
        if tag == 0x03:
            fl = esds[p + 2]; p += 3
            if fl & 0x80: p += 2
            if fl & 0x40: p += 1 + esds[p]
            if fl & 0x20: p += 2
        elif tag == 0x04:
            p += 13
        elif tag == 0x05:
            asc = esds[p : p + dlen]
            break
        else:
            p += dlen

    stsz = find_box(stbl, b"stsz")
    usz, scnt = struct.unpack_from(">II", stsz, 4)
    sizes = [usz if usz else struct.unpack_from(">I", stsz, 12 + i * 4)[0] for i in range(scnt)]
    stco = find_box(stbl, b"stco")
    ccnt = struct.unpack_from(">I", stco, 4)[0]
    coff = [struct.unpack_from(">I", stco, 8 + i * 4)[0] for i in range(ccnt)]
    stsc = find_box(stbl, b"stsc")
    stsc_cnt = struct.unpack_from(">I", stsc, 4)[0]
    stsc_ent = [struct.unpack_from(">III", stsc, 8 + i * 12) for i in range(stsc_cnt)]

    frames = []
    si = 0
    ei = 0
    for ci in range(ccnt):
        while ei + 1 < stsc_cnt and stsc_ent[ei + 1][0] <= ci + 1:
            ei += 1
        spc = stsc_ent[ei][1]
        off = coff[ci]
        for _ in range(spc):
            if si >= scnt:
                break
            frames.append(mp4_bytes[off : off + sizes[si]])
            off += sizes[si]
            si += 1
    return asc, frames


def extract_annexb_aus(h264_bytes):
    nals = []
    i = 0
    n = len(h264_bytes)
    while i < n - 3:
        if h264_bytes[i : i + 4] == b"\x00\x00\x00\x01":
            nals.append((i, 4))
            i += 4
        elif h264_bytes[i : i + 3] == b"\x00\x00\x01":
            nals.append((i, 3))
            i += 3
        else:
            i += 1
    aus = []
    cur = bytearray()
    for k, (st, sc) in enumerate(nals):
        en = nals[k + 1][0] if k + 1 < len(nals) else n
        ntype = h264_bytes[st + sc] & 0x1F
        cur += h264_bytes[st:en]
        if ntype in (1, 5):
            aus.append(bytes(cur))
            cur = bytearray()
    return aus


def main():
    os.makedirs(TEST_DIR, exist_ok=True)
    inc_flag = f"-I{os.path.join(ROOT, 'include')}/"

    # ------------------------------------------------------------------
    # 1. Cross-Platform NASM Assembly (elf64, win64, macho64) & Budgets
    # ------------------------------------------------------------------
    print("=== 1. Cross-Platform NASM Assembly (elf64 / win64 / macho64) & Size Budget ===")
    objs = {}
    total_new = 0
    for name in ("aac", "h264", "mp4", "audio_dec"):
        src = os.path.join(ROOT, "src", "render", f"{name}.asm")
        for fmt, ext in (("elf64", "o"), ("win64", "obj"), ("macho64", "macho.o")):
            out_o = os.path.join(TEST_DIR, f"{name}.{ext}")
            run(["nasm", "-f", fmt, inc_flag, src, "-o", out_o])
            if fmt == "elf64":
                objs[name] = out_o
        # Verify zero R_X86_64_32 / dir32 relocations
        relocs = run(["readelf", "-r", objs[name]])
        assert "R_X86_64_32" not in relocs, f"Forbidden dir32 relocation in {name}.o!"
        sz = get_text_rodata_size(objs[name])
        delta = sz - BASELINE_SIZES[name]
        total_new += delta
        print(f"  {name:10s}.o: {sz:6,d} B (delta = +{delta:6,d} B) [elf64/win64/macho64 OK, 0 dir32]")

    assert get_text_rodata_size(objs["aac"]) <= 20 * 1024, "aac.o exceeds 20 KB budget!"
    assert (get_text_rodata_size(objs["h264"]) - BASELINE_SIZES["h264"]) <= 14 * 1024, "h264.o delta exceeds +14 KB!"
    assert total_new <= 38 * 1024, f"Total NEW .text+.rodata {total_new} exceeds 38 KB!"
    print(f"  TOTAL NEW (.text+.rodata): {total_new:,} B / {38*1024:,} B ({100.0*total_new/(38*1024):.1f}%) -> PASS")

    # ------------------------------------------------------------------
    # 2. Exported Symbol Verification
    # ------------------------------------------------------------------
    print("\n=== 2. Exported Symbol Verification ===")
    for obj_name, syms in REQUIRED_SYMBOLS.items():
        nm_out = run(["nm", os.path.join(TEST_DIR, obj_name)])
        exported = {ln.split()[-1] for ln in nm_out.splitlines() if " T " in ln}
        for s in syms:
            assert s in exported, f"Missing exported symbol {s} in {obj_name}"
        print(f"  {obj_name:12s}: OK ({len(syms)} symbols)")

    # ------------------------------------------------------------------
    # 3. Assemble & Link 100% Pure-ASM Test Driver (zero C!)
    # ------------------------------------------------------------------
    print("\n=== 3. Building 100% Pure-ASM Test Driver (ld --nostdlib -static) ===")
    # Ensure core support objects exist
    support_objs = []
    for rel_src in ("src/mem.asm", "src/util.asm", "src/sys.asm", "src/sys/alsa.asm"):
        base = os.path.splitext(os.path.basename(rel_src))[0]
        dst_o = os.path.join(TEST_DIR, f"sup_{base}.o")
        run(["nasm", "-f", "elf64", inc_flag, os.path.join(ROOT, rel_src), "-o", dst_o])
        support_objs.append(dst_o)

    drv_asm = os.path.join(TEST_DIR, "driver.asm")
    drv_obj = os.path.join(TEST_DIR, "driver.o")
    drv_bin = os.path.join(TEST_DIR, "media_driver")
    with open(drv_asm, "w") as f:
        f.write(DRIVER_ASM)
    run(["nasm", "-f", "elf64", inc_flag, drv_asm, "-o", drv_obj])
    run([
        "ld", "--nostdlib", "-static", "-z", "noexecstack",
        drv_obj, objs["aac"], objs["h264"], objs["mp4"], objs["audio_dec"],
        *support_objs,
        "-o", drv_bin,
    ])
    print(f"  Linked pure-ASM driver: {drv_bin} (0 C, 0 libc)")

    # ------------------------------------------------------------------
    # 4. Test 1: Real ffmpeg AAC-LC (ADTS .aac & raw MP4 mp4a)
    # ------------------------------------------------------------------
    print("\n=== 4. Test 1: Real ffmpeg AAC-LC (ADTS & MP4 mp4a) ===")
    adts_path = os.path.join(TEST_DIR, "sine440.aac")
    adts_ref_pcm = os.path.join(TEST_DIR, "sine440_adts_ref.pcm")
    adts_dec_pcm = os.path.join(TEST_DIR, "sine440_adts_dec.pcm")
    adts_meta = os.path.join(TEST_DIR, "sine440_adts_meta.bin")

    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=0.5",
        "-c:a", "aac", "-b:a", "128k", adts_path,
    ])
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", adts_path, "-f", "s16le", "-acodec", "pcm_s16le", adts_ref_pcm])
    out = run([drv_bin, "adts", adts_path, adts_dec_pcm, adts_meta])
    assert "ASM_DRIVER_OK" in out
    nsmp, rate, ch = struct.unpack("<III", open(adts_meta, "rb").read())
    n_dec, rms, corr, snr, dom_f = eval_pcm(open(adts_dec_pcm, "rb").read(), open(adts_ref_pcm, "rb").read(), rate)
    print(f"  ADTS 440Hz: samples={n_dec} rate={rate} ch={ch} RMS={rms:.1f} dom_freq={dom_f:.0f}Hz corr={corr:.6f} SNR={snr:.2f} dB")
    assert n_dec >= 20000 and rms > 1000.0
    assert abs(dom_f - 440.0) <= 15.0
    assert corr >= 0.85 and snr >= 15.0

    # Raw MP4 mp4a frames (AudioSpecificConfig from esds + raw AAC-LC frames)
    mp4a_path = os.path.join(TEST_DIR, "sine440_mp4a.mp4")
    mp4a_ref_pcm = os.path.join(TEST_DIR, "sine440_mp4a_ref.pcm")
    mp4a_bin = os.path.join(TEST_DIR, "sine440_raw.bin")
    mp4a_dec_pcm = os.path.join(TEST_DIR, "sine440_mp4a_dec.pcm")
    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=0.5",
        "-ac", "2", "-c:a", "aac", "-b:a", "128k", mp4a_path,
    ])
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", mp4a_path, "-f", "s16le", "-acodec", "pcm_s16le", mp4a_ref_pcm])
    asc, raw_frames = extract_mp4_aac_frames(open(mp4a_path, "rb").read())
    assert asc and len(asc) >= 2 and len(raw_frames) >= 20
    with open(mp4a_bin, "wb") as f:
        f.write(struct.pack("<I", len(asc)) + asc)
        for fr in raw_frames:
            f.write(struct.pack("<I", len(fr)) + fr)
    out = run([drv_bin, "rawaac", mp4a_bin, mp4a_dec_pcm])
    assert "ASM_DRIVER_OK" in out
    n_dec2, rms2, corr2, snr2, dom_f2 = eval_pcm(open(mp4a_dec_pcm, "rb").read(), open(mp4a_ref_pcm, "rb").read(), 44100)
    print(f"  MP4 mp4a stereo (ASC={asc.hex()}): samples={n_dec2} RMS={rms2:.1f} dom_freq={dom_f2:.0f}Hz corr={corr2:.6f} SNR={snr2:.2f} dB")
    assert n_dec2 >= 40000 and rms2 > 1000.0
    assert abs(dom_f2 - 440.0) <= 15.0
    assert corr2 >= 0.85 and snr2 >= 15.0

    # ------------------------------------------------------------------
    # 5. Test 2: Real ffmpeg H.264 Main Profile (CABAC + I/P/B slices)
    # ------------------------------------------------------------------
    print("\n=== 5. Test 2: Real ffmpeg H.264 Main Profile (profile_idc=77, CABAC + I/P/B) ===")
    w, h = 160, 120
    main_mp4 = os.path.join(TEST_DIR, "main_bf2.mp4")
    main_h264 = os.path.join(TEST_DIR, "main_bf2.h264")
    main_ref_rgb = os.path.join(TEST_DIR, "main_ref.rgb")
    main_au_bin = os.path.join(TEST_DIR, "main_au.bin")
    main_dec_bin = os.path.join(TEST_DIR, "main_dec.bin")

    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", f"testsrc2=size={w}x{h}:rate=15:duration=0.6",
        "-c:v", "libx264", "-profile:v", "main", "-bf", "2", "-pix_fmt", "yuv420p",
        main_mp4,
    ])
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", main_mp4, "-c:v", "copy", "-bsf:v", "h264_mp4toannexb", "-f", "h264", main_h264])
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", main_mp4, "-f", "rawvideo", "-pix_fmt", "rgb24", main_ref_rgb])

    aus = extract_annexb_aus(open(main_h264, "rb").read())
    with open(main_au_bin, "wb") as f:
        for au in aus:
            f.write(struct.pack("<I", len(au)) + au)

    out = run([drv_bin, "h264", main_au_bin, main_dec_bin])
    assert "ASM_DRIVER_OK" in out

    ref_rgb = open(main_ref_rgb, "rb").read()
    dec_bin = open(main_dec_bin, "rb").read()
    rec_sz = 8 + w * h * 4
    n_dec_fr = len(dec_bin) // rec_sz
    assert n_dec_fr == len(aus) and n_dec_fr >= 9

    frames_dec = []
    for i in range(n_dec_fr):
        rc, poc = struct.unpack_from("<ii", dec_bin, i * rec_sz)
        assert rc == 0, f"H.264 Main decode failed on frame {i}"
        frames_dec.append((i, poc, dec_bin[i * rec_sz + 8 : (i + 1) * rec_sz]))

    # Match by display (POC) order against ffmpeg RGB reference
    frames_disp = sorted(frames_dec, key=lambda x: x[1])
    min_main_psnr = 999.0
    for disp_i, (dec_i, poc, bgra) in enumerate(frames_disp):
        p = psnr_bgra_vs_rgb(bgra, ref_rgb[disp_i * w * h * 3 : (disp_i + 1) * w * h * 3], w, h)
        min_main_psnr = min(min_main_psnr, p)
        kind = "I" if dec_i == 0 else ("P" if poc > frames_dec[dec_i - 1][1] and (dec_i in (1, 4, 6)) else "B")
        print(f"  disp={disp_i:2d} (dec={dec_i:2d}, poc={poc:2d}, {kind}): PSNR = {p:.2f} dB")
        assert p >= 30.0, f"Main Profile frame disp={disp_i} PSNR {p:.2f} dB < 30.0 dB!"
    print(f"  Main Profile CABAC + I/P/B Min PSNR = {min_main_psnr:.2f} dB (>= 30.0 dB) -> PASS")

    # ------------------------------------------------------------------
    # 6. Test 3: Non-Faststart MP4 (moov after mdat) + AAC-LC Track
    # ------------------------------------------------------------------
    print("\n=== 6. Test 3: Non-Faststart MP4 (moov after mdat) + H.264 Main + AAC-LC ===")
    nf_mp4 = os.path.join(TEST_DIR, "nonfaststart.mp4")
    nf_poster = os.path.join(TEST_DIR, "nf_poster.bgra")
    nf_meta = os.path.join(TEST_DIR, "nf_meta.bin")
    nf_ref_rgb = os.path.join(TEST_DIR, "nf_ref.rgb")
    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", f"testsrc2=size={w}x{h}:rate=15:duration=0.4",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=0.4",
        "-c:v", "libx264", "-profile:v", "main", "-bf", "0", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "128k", nf_mp4,
    ])
    nf_boxes = [fcc for fcc, _ in split_top_boxes(open(nf_mp4, "rb").read())]
    assert nf_boxes.index(b"moov") > nf_boxes.index(b"mdat"), f"Expected moov after mdat, got {nf_boxes}"
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", nf_mp4, "-vframes", "1", "-f", "rawvideo", "-pix_fmt", "rgb24", nf_ref_rgb])
    out = run([drv_bin, "nf", nf_mp4, nf_poster, nf_meta])
    assert "ASM_DRIVER_OK" in out
    nw, nh, nfcnt, nhas_aud = struct.unpack("<IIII", open(nf_meta, "rb").read())
    nf_psnr = psnr_bgra_vs_rgb(open(nf_poster, "rb").read(), open(nf_ref_rgb, "rb").read(), nw, nh)
    print(f"  Non-faststart boxes={[b.decode() for b in nf_boxes]}: {nw}x{nh}, frames={nfcnt}, has_audio={nhas_aud}, poster PSNR={nf_psnr:.2f} dB")
    assert nw == w and nh == h and nhas_aud == 1 and nf_psnr >= 30.0

    # ------------------------------------------------------------------
    # 7. Test 4: Fragmented MP4 (fMP4) Chunk-by-Chunk via MediaSource (MSE)
    # ------------------------------------------------------------------
    print("\n=== 7. Test 4: Fragmented MP4 (fMP4) via Pure-ASM MediaSource (MSE) ===")
    fmp4_path = os.path.join(TEST_DIR, "stream_fmp4.mp4")
    fmp4_ref_rgb = os.path.join(TEST_DIR, "fmp4_ref.rgb")
    fmp4_ref_pcm = os.path.join(TEST_DIR, "fmp4_ref.pcm")
    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", f"testsrc2=size={w}x{h}:rate=15:duration=0.8",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=0.8",
        "-c:v", "libx264", "-profile:v", "main", "-bf", "2",
        "-g", "5", "-keyint_min", "5", "-sc_threshold", "0", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "128k",
        "-movflags", "frag_keyframe+empty_moov+default_base_moof",
        fmp4_path,
    ])
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", fmp4_path, "-fps_mode", "passthrough", "-f", "rawvideo", "-pix_fmt", "rgb24", fmp4_ref_rgb])
    run(["ffmpeg", "-y", "-loglevel", "error", "-i", fmp4_path, "-f", "s16le", "-acodec", "pcm_s16le", fmp4_ref_pcm])

    # Split fMP4 cleanly into init (ftyp+moov) + frag1 (moof+mdat) + frag2 (moof+mdat)
    top = split_top_boxes(open(fmp4_path, "rb").read())
    init_seg = b"".join(b for fcc, b in top if fcc in (b"ftyp", b"moov"))
    frags = []
    i = 0
    while i < len(top):
        if top[i][0] == b"moof" and i + 1 < len(top) and top[i + 1][0] == b"mdat":
            frags.append(top[i][1] + top[i + 1][1])
            i += 2
        else:
            i += 1
    assert len(init_seg) > 64 and len(frags) >= 2, f"Expected >=2 fMP4 fragments, got {len(frags)}"
    init_p = os.path.join(TEST_DIR, "mse_init.mp4")
    f1_p = os.path.join(TEST_DIR, "mse_frag1.m4s")
    f2_p = os.path.join(TEST_DIR, "mse_frag2.m4s")
    out_f1 = os.path.join(TEST_DIR, "mse_f1.bgra")
    out_f2 = os.path.join(TEST_DIR, "mse_f2.bgra")
    out_aud = os.path.join(TEST_DIR, "mse_aud.pcm")
    out_meta = os.path.join(TEST_DIR, "mse_meta.bin")
    open(init_p, "wb").write(init_seg)
    open(f1_p, "wb").write(frags[0])
    open(f2_p, "wb").write(frags[1])

    out = run([drv_bin, "mse", init_p, f1_p, f2_p, out_f1, out_f2, out_aud, out_meta])
    assert "ASM_DRIVER_OK" in out

    poc1, poc2, aud_samples, aud_rate = struct.unpack("<iiII", open(out_meta, "rb").read())
    fmp4_rgb = open(fmp4_ref_rgb, "rb").read()
    # Map POC to display frame index (each fragment starts with IDR POC=0, step 2 per frame!)
    # Frag 1 has frames 0..4 (poc1 // 2), Frag 2 has frames 5..9 (5 + poc2 // 2)
    idx1 = poc1 // 2
    idx2 = 5 + (poc2 // 2)
    p1 = psnr_bgra_vs_rgb(open(out_f1, "rb").read(), fmp4_rgb[idx1 * w * h * 3 : (idx1 + 1) * w * h * 3], w, h)
    p2 = psnr_bgra_vs_rgb(open(out_f2, "rb").read(), fmp4_rgb[idx2 * w * h * 3 : (idx2 + 1) * w * h * 3], w, h)
    print(f"  MSE Frag 1 (poc={poc1}, ref_frame={idx1}): Video PSNR = {p1:.2f} dB")
    print(f"  MSE Frag 2 (poc={poc2}, ref_frame={idx2}): Video PSNR = {p2:.2f} dB")
    assert p1 >= 30.0 and p2 >= 30.0, f"MSE video PSNR < 30 dB ({p1:.2f}, {p2:.2f})"

    mse_pcm = open(out_aud, "rb").read()
    mse_n, mse_rms, mse_corr, mse_snr, mse_freq = eval_pcm(mse_pcm, open(fmp4_ref_pcm, "rb").read(), aud_rate)
    print(f"  MSE Audio AAC-LC: samples={mse_n} rate={aud_rate} RMS={mse_rms:.1f} dom_freq={mse_freq:.0f}Hz corr={mse_corr:.6f} SNR={mse_snr:.2f} dB")
    assert mse_n >= 16000 and mse_rms > 1000.0
    assert abs(mse_freq - 440.0) <= 15.0
    assert mse_corr >= 0.85 and mse_snr >= 15.0

    print("\nALL v0.10.0 MEDIA & MODERN CODEC TESTS PASSED!")


if __name__ == "__main__":
    main()
