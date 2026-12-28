#!/usr/bin/env python3
"""Standalone verification suite for Assemblium v0.8.0 pure-ASM MP4 / H.264 / Audio engine."""

import math
import os
import random
import struct
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEST_DIR = os.path.join(ROOT, "build", "test_media")

REQUIRED_SYMBOLS = {
    "h264.o": [
        "h264_init_avcc",
        "h264_decode_nal_stream",
        "h264_decode_annexb",
        "h264_reset",
    ],
    "audio_dec.o": [
        "audio_dec_wav",
        "audio_dec_mp4_chunk",
        "audio_dec_push_alsa",
    ],
    "mp4.o": [
        "mp4_is_mp4",
        "mp4_decode",
        "mp4_tick_videos",
        "mp4_reset_videos",
        "mp4_video_control",
        "mp4_video_get_state",
    ],
}

DRIVER_C = r"""
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef struct {
    uint8_t *pixels;
    uint64_t alloc_size;
    int32_t  width;
    int32_t  height;
    uint8_t *src_ptr;
    int32_t  src_len;
    int32_t  valid;
    int32_t  pad[2];
} ImageAsset;

typedef struct {
    int32_t playing;
    int32_t muted;
    int32_t ended;
    int32_t cur_ms;
    int32_t dur_ms;
    int32_t width;
    int32_t height;
    int32_t frame_idx;
    int32_t frame_count;
    int32_t has_audio;
    int32_t audio_frames_played;
    int32_t reserved[5];
} Mp4State;

extern int64_t mp4_is_mp4(const uint8_t *data, uint64_t len);
extern int64_t mp4_decode(const uint8_t *data, uint64_t len, ImageAsset *img, int32_t slot);
extern int64_t mp4_tick_videos(void *doc);
extern void    mp4_reset_videos(void);
extern int64_t mp4_video_control(int32_t slot, int32_t cmd, int32_t arg);
extern int64_t mp4_video_get_state(int32_t slot, Mp4State *out);

extern int64_t h264_init_avcc(const uint8_t *avcc, int32_t len);
extern int64_t h264_decode_nal_stream(const uint8_t *s, int32_t len, uint8_t *bgra, int32_t w, int32_t h);
extern int64_t h264_decode_annexb(const uint8_t *data, uint64_t len, ImageAsset *img);
extern void    h264_reset(void);

extern int64_t audio_dec_wav(const uint8_t *data, int32_t len, int16_t *out, int32_t max_fr,
                             int32_t *out_rate, int32_t *out_ch);
extern int64_t audio_dec_mp4_chunk(uint32_t fourcc, const uint8_t *s, int32_t len,
                                   int16_t *out, int32_t max_fr);
extern int64_t audio_dec_push_alsa(const int16_t *pcm, int32_t num_fr);
extern int64_t mem_free_pages(void *ptr, uint64_t sz);

static uint8_t *slurp(const char *path, size_t *out_len) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    uint8_t *buf = malloc((size_t)sz + 1);
    if (!buf) { fclose(f); return NULL; }
    if (fread(buf, 1, (size_t)sz, f) != (size_t)sz) { free(buf); fclose(f); return NULL; }
    fclose(f);
    *out_len = (size_t)sz;
    return buf;
}

static void save_bgra(const char *path, const uint8_t *bgra, int w, int h) {
    FILE *f = fopen(path, "wb");
    if (!f) { perror("fopen"); exit(1); }
    fwrite(bgra, 1, (size_t)w * (size_t)h * 4, f);
    fclose(f);
}

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: %s <clip.mov> <frame0.h264> <out_dir> [wav_pcm] [wav_ima]\n", argv[0]);
        return 2;
    }
    const char *mov_path = argv[1];
    const char *h264_path = argv[2];
    const char *out_dir = argv[3];

    size_t mov_len = 0;
    uint8_t *mov = slurp(mov_path, &mov_len);
    if (!mov) { fprintf(stderr, "failed to read %s\n", mov_path); return 1; }

    /* 1. Verify mp4_is_mp4 */
    uint8_t junk[32] = {0x89, 'P', 'N', 'G', 13, 10, 26, 10, 0};
    if (mp4_is_mp4(mov, mov_len) != 1) { fprintf(stderr, "FAIL: mp4_is_mp4(mov) != 1\n"); return 1; }
    if (mp4_is_mp4(junk, sizeof(junk)) != 0) { fprintf(stderr, "FAIL: mp4_is_mp4(png) != 0\n"); return 1; }
    if (mp4_is_mp4(NULL, 0) != 0) { fprintf(stderr, "FAIL: mp4_is_mp4(NULL) != 0\n"); return 1; }

    /* 2. Decode MP4 poster frame 0 */
    ImageAsset img;
    memset(&img, 0, sizeof(img));
    if (mp4_decode(mov, mov_len, &img, 0) != 0) {
        fprintf(stderr, "FAIL: mp4_decode returned error\n");
        return 1;
    }
    if (!img.valid || !img.pixels || img.width <= 0 || img.height <= 0) {
        fprintf(stderr, "FAIL: invalid poster ImageAsset (%dx%d valid=%d)\n",
                img.width, img.height, img.valid);
        return 1;
    }

    Mp4State st;
    if (mp4_video_get_state(0, &st) != 0) {
        fprintf(stderr, "FAIL: mp4_video_get_state failed\n");
        return 1;
    }
    printf("STATE_INIT: w=%d h=%d frames=%d dur_ms=%d playing=%d muted=%d has_audio=%d\n",
           st.width, st.height, st.frame_count, st.dur_ms, st.playing, st.muted, st.has_audio);

    char pbuf[512];
    snprintf(pbuf, sizeof(pbuf), "%s/dec_00.bgra", out_dir);
    save_bgra(pbuf, img.pixels, img.width, img.height);

    /* 3. Seek to multiple I-frames and P-frames across 2 GOPs via stss */
    int target_frames[] = {1, 3, 5, 8, 11, 12, 14, 18, 22};
    int n_targets = (int)(sizeof(target_frames) / sizeof(target_frames[0]));
    for (int i = 0; i < n_targets; i++) {
        int tf = target_frames[i];
        if (tf >= st.frame_count) continue;
        /* 15 fps -> pts_ms ~ tf * 1000 / 15 + 10ms margin */
        int target_ms = (tf * 1000) / 15 + 10;
        if (mp4_video_control(0, 3, target_ms) != 0) {
            fprintf(stderr, "FAIL: seek to frame %d (%dms) failed\n", tf, target_ms);
            return 1;
        }
        mp4_video_get_state(0, &st);
        if (st.frame_idx != tf) {
            fprintf(stderr, "FAIL: seek(%dms) landed on frame %d, expected %d\n",
                    target_ms, st.frame_idx, tf);
            return 1;
        }
        snprintf(pbuf, sizeof(pbuf), "%s/dec_%02d.bgra", out_dir, tf);
        save_bgra(pbuf, img.pixels, img.width, img.height);
    }

    /* 4. Control state transitions: pause, play, toggle, mute, tick */
    mp4_video_control(0, 2, 0); /* pause */
    mp4_video_get_state(0, &st);
    if (st.playing != 0) { fprintf(stderr, "FAIL: pause\n"); return 1; }
    mp4_video_control(0, 0, 0); /* toggle -> play */
    mp4_video_get_state(0, &st);
    if (st.playing != 1) { fprintf(stderr, "FAIL: toggle play\n"); return 1; }
    mp4_video_control(0, 4, 0); /* toggle mute -> 1 */
    mp4_video_get_state(0, &st);
    if (st.muted != 1) { fprintf(stderr, "FAIL: toggle mute\n"); return 1; }
    mp4_video_control(0, 5, 0); /* set mute 0 */
    mp4_video_get_state(0, &st);
    if (st.muted != 0) { fprintf(stderr, "FAIL: set mute 0\n"); return 1; }

    /* Seek back to 0 and tick over ~160ms to verify playback advance & audio sync */
    mp4_video_control(0, 3, 0);
    mp4_video_control(0, 1, 0);
    mp4_tick_videos(NULL);
    usleep(90000);
    int64_t adv1 = mp4_tick_videos(NULL);
    usleep(90000);
    int64_t adv2 = mp4_tick_videos(NULL);
    mp4_video_get_state(0, &st);
    printf("TICK_STATE: adv=%lld,%lld frame_idx=%d cur_ms=%d audio_played=%d\n",
           (long long)adv1, (long long)adv2, st.frame_idx, st.cur_ms, st.audio_frames_played);
    if ((adv1 + adv2) < 1 || st.frame_idx < 1) {
        fprintf(stderr, "FAIL: mp4_tick_videos did not advance playback\n");
        return 1;
    }
    if (st.has_audio && st.audio_frames_played <= 0) {
        fprintf(stderr, "FAIL: audio_frames_played did not advance\n");
        return 1;
    }

    mem_free_pages(img.pixels, img.alloc_size);
    mp4_reset_videos();

    /* 5. Test h264_decode_annexb standalone entry */
    size_t h264_len = 0;
    uint8_t *h264_buf = slurp(h264_path, &h264_len);
    if (!h264_buf) { fprintf(stderr, "failed to read %s\n", h264_path); return 1; }
    ImageAsset ab_img;
    memset(&ab_img, 0, sizeof(ab_img));
    if (h264_decode_annexb(h264_buf, h264_len, &ab_img) != 0) {
        fprintf(stderr, "FAIL: h264_decode_annexb failed\n");
        return 1;
    }
    snprintf(pbuf, sizeof(pbuf), "%s/annexb_00.bgra", out_dir);
    save_bgra(pbuf, ab_img.pixels, ab_img.width, ab_img.height);
    mem_free_pages(ab_img.pixels, ab_img.alloc_size);
    h264_reset();

    /* 6. Audio decoder tests (MP4 chunks & WAV) */
    int16_t pcm[4096];
    int16_t sowt_in[4] = {1000, -1000, 12345, -23456};
    int64_t n = audio_dec_mp4_chunk(0x736F7774, (uint8_t*)sowt_in, sizeof(sowt_in), pcm, 1024);
    if (n != 2 || pcm[0] != 1000 || pcm[1] != -1000 || pcm[2] != 12345 || pcm[3] != -23456) {
        fprintf(stderr, "FAIL: sowt decode n=%lld\n", (long long)n);
        return 1;
    }
    uint8_t twos_in[4] = {0x03, 0xE8, 0xFC, 0x18}; /* +1000, -1000 BE */
    n = audio_dec_mp4_chunk(0x74776F73, twos_in, 4, pcm, 1024);
    if (n != 1 || pcm[0] != 1000 || pcm[1] != -1000) {
        fprintf(stderr, "FAIL: twos decode n=%lld (%d,%d)\n", (long long)n, pcm[0], pcm[1]);
        return 1;
    }
    uint8_t raw_in[2] = {0x80, 0xFF};
    n = audio_dec_mp4_chunk(0x72617720, raw_in, 2, pcm, 1024);
    if (n != 1 || pcm[0] != 0 || pcm[1] != (127 << 8)) {
        fprintf(stderr, "FAIL: raw decode n=%lld (%d,%d)\n", (long long)n, pcm[0], pcm[1]);
        return 1;
    }
    uint8_t ulaw_in[2] = {0xFF, 0x80}; /* 0 and +32124 */
    n = audio_dec_mp4_chunk(0x756C6177, ulaw_in, 2, pcm, 1024);
    if (n != 1 || pcm[0] != 0 || pcm[1] < 30000) {
        fprintf(stderr, "FAIL: ulaw decode n=%lld (%d,%d)\n", (long long)n, pcm[0], pcm[1]);
        return 1;
    }
    uint8_t alaw_in[2] = {0xD5, 0x2A};
    n = audio_dec_mp4_chunk(0x616C6177, alaw_in, 2, pcm, 1024);
    if (n != 1 || abs(pcm[0]) > 16 || pcm[1] > -10000) {
        fprintf(stderr, "FAIL: alaw decode n=%lld (%d,%d)\n", (long long)n, pcm[0], pcm[1]);
        return 1;
    }
    uint8_t adts_in[16] = {0xFF, 0xF1, 0x50, 0x80, 0x02, 0x1F, 0xFC, 0, 0, 0, 0, 0, 0, 0, 0, 0};
    n = audio_dec_mp4_chunk(0x6D703461, adts_in, 16, pcm, 2048);
    if (n != 1024) {
        fprintf(stderr, "FAIL: mp4a decode n=%lld\n", (long long)n);
        return 1;
    }
    audio_dec_push_alsa(pcm, 64);

    if (argc >= 6) {
        size_t wl = 0;
        uint8_t *wb = slurp(argv[4], &wl);
        int32_t rate = 0, ch = 0;
        int64_t wn = audio_dec_wav(wb, (int32_t)wl, pcm, 2048, &rate, &ch);
        if (wn <= 0 || rate != 44100 || ch != 2) {
            fprintf(stderr, "FAIL: wav PCM decode wn=%lld rate=%d ch=%d\n", (long long)wn, rate, ch);
            return 1;
        }
        free(wb);
        wb = slurp(argv[5], &wl);
        wn = audio_dec_wav(wb, (int32_t)wl, pcm, 2048, &rate, &ch);
        if (wn <= 0 || rate != 44100) {
            fprintf(stderr, "FAIL: wav IMA ADPCM decode wn=%lld rate=%d ch=%d\n", (long long)wn, rate, ch);
            return 1;
        }
        free(wb);
    }
    printf("AUDIO_OK\n");

    /* 7. Fuzzing crash-safety sweep (200 random/malformed inputs) */
    uint8_t fuzz[512];
    srand(0xA55E1B1U);
    for (int it = 0; it < 200; it++) {
        int flen = rand() % sizeof(fuzz);
        for (int j = 0; j < flen; j++) fuzz[j] = (uint8_t)(rand() & 0xFF);
        if (it % 4 == 0 && flen >= 16) {
            fuzz[0] = 0; fuzz[1] = 0; fuzz[2] = 0; fuzz[3] = 1;
            fuzz[4] = (uint8_t)(0x60 | (rand() % 10));
        }
        mp4_is_mp4(fuzz, (uint64_t)flen);
        ImageAsset fimg;
        memset(&fimg, 0, sizeof(fimg));
        if (mp4_decode(fuzz, (uint64_t)flen, &fimg, 1) == 0 && fimg.pixels) {
            mem_free_pages(fimg.pixels, fimg.alloc_size);
        }
        h264_init_avcc(fuzz, flen);
        h264_decode_nal_stream(fuzz, flen, NULL, 0, 0);
        memset(&fimg, 0, sizeof(fimg));
        if (h264_decode_annexb(fuzz, (uint64_t)flen, &fimg) == 0 && fimg.pixels) {
            mem_free_pages(fimg.pixels, fimg.alloc_size);
        }
        int32_t fr = 0, fc = 0;
        audio_dec_wav(fuzz, flen, pcm, 64, &fr, &fc);
        audio_dec_mp4_chunk(0x736F7774, fuzz, flen, pcm, 64);
    }
    mp4_reset_videos();
    printf("FUZZ_OK (200 iterations, zero crashes)\n");

    free(mov);
    free(h264_buf);
    return 0;
}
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


def psnr_bgra_vs_rgb(bgra_bytes, rgb_bytes):
    assert len(bgra_bytes) // 4 == len(rgb_bytes) // 3
    n_pix = len(rgb_bytes) // 3
    sse = 0.0
    for i in range(n_pix):
        b = bgra_bytes[i * 4 + 0]
        g = bgra_bytes[i * 4 + 1]
        r = bgra_bytes[i * 4 + 2]
        rr = rgb_bytes[i * 3 + 0]
        rg = rgb_bytes[i * 3 + 1]
        rb = rgb_bytes[i * 3 + 2]
        dr = r - rr
        dg = g - rg
        db = b - rb
        sse += dr * dr + dg * dg + db * db
    mse = sse / (n_pix * 3.0)
    if mse == 0.0:
        return 99.99
    return 10.0 * math.log10((255.0 * 255.0) / mse)


def get_text_rodata_size(obj_path):
    out = run(["size", obj_path])
    lines = [ln.strip() for ln in out.strip().splitlines() if ln.strip()]
    parts = lines[-1].split()
    return int(parts[0])


def main():
    os.makedirs(TEST_DIR, exist_ok=True)
    w, h, fps, nframes = 160, 120, 15, 24

    # 1. Assemble all three pure-ASM modules
    objs = {}
    total_size = 0
    print("=== 1. Assemble & Size Budget Check ===")
    for name in ("h264", "audio_dec", "mp4"):
        src = os.path.join(ROOT, "src", "render", f"{name}.asm")
        obj = os.path.join(TEST_DIR, f"{name}.o")
        run(["nasm", "-f", "elf64", f"-I{os.path.join(ROOT, 'include')}/", src, "-o", obj])
        sz = get_text_rodata_size(obj)
        objs[name] = obj
        total_size += sz
        print(f"  {name}.o (.text+.rodata): {sz:,} bytes")

    budget = 65 * 1024
    print(f"  Combined (.text+.rodata): {total_size:,} bytes / {budget:,} bytes ({100.0*total_size/budget:.1f}%)")
    assert total_size <= budget, f"Size budget exceeded: {total_size} > {budget}"

    # 2. Verify exported symbols
    print("\n=== 2. Exported Symbol Verification ===")
    for obj_name, syms in REQUIRED_SYMBOLS.items():
        nm_out = run(["nm", os.path.join(TEST_DIR, obj_name)])
        exported = {ln.split()[-1] for ln in nm_out.splitlines() if " T " in ln}
        for s in syms:
            assert s in exported, f"Missing exported symbol {s} in {obj_name}"
        print(f"  {obj_name}: OK ({', '.join(syms)})")

    # 3. Generate real multi-frame H.264 Baseline MP4/MOV + stereo audio + Annex-B + WAVs
    print("\n=== 3. Generating H.264 Baseline Media Fixtures via ffmpeg ===")
    mov_path = os.path.join(TEST_DIR, "clip.mov")
    h264_path = os.path.join(TEST_DIR, "frame0.h264")
    wav_pcm = os.path.join(TEST_DIR, "tone_pcm.wav")
    wav_ima = os.path.join(TEST_DIR, "tone_ima.wav")
    ref_rgb_path = os.path.join(TEST_DIR, "ref.rgb")

    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", f"testsrc=duration=1.6:size={w}x{h}:rate={fps}",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=1.6",
        "-ac", "2",
        "-c:v", "libx264", "-profile:v", "baseline", "-pix_fmt", "yuv420p",
        "-g", "12", "-keyint_min", "12", "-sc_threshold", "0", "-bf", "0",
        "-c:a", "pcm_s16le", "-movflags", "+faststart",
        mov_path,
    ])
    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-i", mov_path, "-vframes", "1", "-c:v", "copy", "-bsf:v", "h264_mp4toannexb",
        "-f", "h264", h264_path,
    ])
    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-i", mov_path, "-f", "rawvideo", "-pix_fmt", "rgb24",
        ref_rgb_path,
    ])
    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=0.1",
        "-ac", "2", "-c:a", "pcm_s16le", wav_pcm,
    ])
    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=0.1",
        "-ac", "1", "-c:a", "adpcm_ima_wav", wav_ima,
    ])

    # 4. Build & run temporary test driver in build/test_media/
    print("\n=== 4. Running Pure-ASM Decoder Test Driver ===")
    drv_c = os.path.join(TEST_DIR, "driver.c")
    drv_bin = os.path.join(TEST_DIR, "driver")
    with open(drv_c, "w") as f:
        f.write(DRIVER_C)

    run([
        "gcc", "-O2", "-no-pie", drv_c,
        objs["mp4"], objs["h264"], objs["audio_dec"],
        os.path.join(ROOT, "build", "rel", "mem.o"),
        os.path.join(ROOT, "build", "rel", "util.o"),
        os.path.join(ROOT, "build", "rel", "sys.o"),
        os.path.join(ROOT, "build", "rel", "sys", "alsa.o"),
        "-o", drv_bin,
    ])

    drv_out = run([drv_bin, mov_path, h264_path, TEST_DIR, wav_pcm, wav_ima])
    for ln in drv_out.strip().splitlines():
        print("  " + ln)

    # 5. Compute PSNR against ffmpeg reference RGB24 frames
    print("\n=== 5. PSNR Quality Verification (Target >= 35.0 dB) ===")
    ref_all = open(ref_rgb_path, "rb").read()
    frame_rgb_sz = w * h * 3

    tested = [0, 1, 3, 5, 8, 11, 12, 14, 18, 22]
    min_i_psnr = 999.0
    min_p_psnr = 999.0
    for idx in tested:
        dec_path = os.path.join(TEST_DIR, f"dec_{idx:02d}.bgra")
        if not os.path.exists(dec_path):
            continue
        dec = open(dec_path, "rb").read()
        ref = ref_all[idx * frame_rgb_sz : (idx + 1) * frame_rgb_sz]
        val = psnr_bgra_vs_rgb(dec, ref)
        kind = "I-frame" if idx in (0, 12) else "P-frame"
        print(f"  Frame {idx:02d} ({kind}): PSNR = {val:.2f} dB")
        assert val >= 35.0, f"Frame {idx} ({kind}) PSNR {val:.2f} dB < 35.0 dB!"
        if kind == "I-frame":
            min_i_psnr = min(min_i_psnr, val)
        else:
            min_p_psnr = min(min_p_psnr, val)

    ab_dec = open(os.path.join(TEST_DIR, "annexb_00.bgra"), "rb").read()
    ab_psnr = psnr_bgra_vs_rgb(ab_dec, ref_all[:frame_rgb_sz])
    print(f"  Annex-B Frame 00 (I-frame): PSNR = {ab_psnr:.2f} dB")
    assert ab_psnr >= 35.0, f"Annex-B PSNR {ab_psnr:.2f} dB < 35.0 dB!"

    print(f"\nALL TESTS PASSED! Min I-frame PSNR = {min_i_psnr:.2f} dB, Min P-frame PSNR = {min_p_psnr:.2f} dB, Combined Size = {total_size:,} B")


if __name__ == "__main__":
    main()
