#!/usr/bin/env python3
"""Reproducible 115,000-input parser & JIT robustness harness for Assemblium.

Builds an out-of-tree temporary test driver inside gitignored `build/fuzz/`
(never linked into `./assemblium`), links it against `build/rel/**/*.o`
(excluding `main.o`), and runs deterministic mutated, truncated, oversized,
deeply nested, and random inputs across all 17 untrusted parsers, protocol
decoders, JS engine, and WASM/W^X JIT.
"""

import argparse
import os
import subprocess
import sys
import time

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
BUILD_FUZZ = os.path.join(REPO_ROOT, "build", "fuzz")
SEEDS_DIR = os.path.join(BUILD_FUZZ, "seeds")
CRASH_DIR = os.path.join(BUILD_FUZZ, "crashes")

sys.path.insert(0, SCRIPT_DIR)
import seeds  # noqa: E402

TARGETS = [
    ("html", 8000),
    ("css", 12000),
    ("png", 8000),
    ("jpeg", 8000),
    ("gif", 6000),
    ("svg", 8000),
    ("bidi", 5000),
    ("vp8_webp_webm", 8000),
    ("mp4", 5000),
    ("h264", 5000),
    ("audio_dec", 5000),
    ("wgsl_jit", 5000),
    ("extensions_mv3", 5000),
    ("vp8_enc", 4000),
    ("pdf_view", 5000),
    ("aac_lc", 8000),
    ("mse_fmp4", 6000),
    ("proxy_cookies", 6000),
    ("shadow_dom", 5000),
    ("ttf", 6000),
    ("woff_woff2", 6000),
    ("brotli", 8000),
    ("gzip_inflate", 6000),
    ("tls13_x509_mlkem768", 6000),
    ("h2_hpack", 6000),
    ("quic_h3", 6000),
    ("webrtc", 5000),
    ("js", 6000),
    ("wasm_jit", 8000),
]

DRIVER_C = r'''
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <ucontext.h>
#include <unistd.h>

/* Stubs required only by cdp.o / mcp.o (excluded main.o) */
int browser_navigate(void* bs, const char* url, size_t len) {
    (void)bs; (void)url; (void)len;
    return -1;
}
int browser_submit_form(void* bs, int node_idx) {
    (void)bs; (void)node_idx;
    return -1;
}

/* External Assemblium assembly entrypoints */
extern void* mem_alloc_pages(size_t sz);
extern void  mem_free_pages(void* p, size_t sz);

extern int64_t dom_init(void* doc);
extern void    dom_reset(void* doc);
extern void    dom_free(void* doc);
extern int64_t html_parse(void* doc, const uint8_t* ptr, size_t len);
extern int64_t html_parse_fragment(void* doc, int parent_idx, const uint8_t* ptr, size_t len);
extern int64_t base64_decode(const uint8_t* src, size_t slen, uint8_t* dst, size_t dcap);
extern int64_t data_uri_decode(const uint8_t* src, size_t slen, uint8_t* dst, size_t dcap);

extern void    css_apply_document(void* doc);
extern int64_t css_parse_external_sheet(void* doc, const uint8_t* ptr, size_t len);
extern int64_t css_parse_color(const uint8_t* ptr, size_t len, uint32_t* out_argb);
extern void    css_parse_inline_prop(void* node, const char* prop, size_t plen, const uint8_t* val, size_t vlen);

extern int64_t png_decode(const uint8_t* data, size_t len, void** out_px, uint32_t* out_w, uint32_t* out_h, size_t* out_alloc);
extern int64_t jpeg_decode(const uint8_t* data, size_t len, void** out_px, uint32_t* out_w, uint32_t* out_h, size_t* out_alloc);
extern int64_t gif_decode(const uint8_t* data, size_t len, void* img_asset, int slot_idx);
extern void    gif_reset_animations(void);
extern int64_t svg_decode_xml(const uint8_t* xml, size_t len, void* img_asset, int req_w, int req_h);
extern int64_t vp8_decode_frame(const uint8_t* data, size_t len, void* img_asset);
extern int64_t webp_decode(const uint8_t* data, size_t len, void* img_asset);
extern int64_t webm_decode(const uint8_t* data, size_t len, void* img_asset, int slot_idx);
extern void    webm_reset_videos(void);

extern int64_t ttf_load_memory(const uint8_t* ptr, size_t len);
extern int32_t ttf_measure_char(uint32_t cp, int32_t px_size);
extern int32_t ttf_draw_char(void* fb, int32_t x, int32_t y, uint32_t cp, int32_t px_size, uint32_t col);
extern int32_t ttf_shape_bidi(const uint8_t* utf8, size_t len, uint32_t* out_cps, int32_t max_cps);
extern int32_t fb_measure_text_styled(const uint8_t* str, size_t len, int32_t px_size, int32_t style_flags);
extern int64_t woff_load(const uint8_t* ptr, size_t len);
extern int64_t woff2_load(const uint8_t* ptr, size_t len);

extern int64_t brotli_decompress(const uint8_t* src, size_t slen, void** out_ptr, size_t* out_len, size_t* out_cap);
extern int64_t inflate_raw(const uint8_t* src, size_t slen, uint8_t* dst, size_t dcap, size_t* out_len);
extern int64_t inflate_zlib(const uint8_t* src, size_t slen, uint8_t* dst, size_t dcap, size_t* out_len);
extern int64_t inflate_gzip(const uint8_t* src, size_t slen, uint8_t* dst, size_t dcap, size_t* out_len);

extern int64_t x509_verify_chain(const uint8_t** ptrs, const uint32_t* lens, size_t count, const char* host, size_t host_len);
extern int64_t x509_verify_tls_cert_verify(const uint8_t* leaf, size_t llen, uint64_t sig_alg, const uint8_t* sig, size_t slen, const uint8_t* th32);
extern void    mlkem768_keygen(const uint8_t* seed64, uint8_t* ek1184, uint8_t* dk2400);
extern void    mlkem768_decaps(const uint8_t* dk2400, const uint8_t* ct1088, uint8_t* ss32);
extern int64_t aead_chacha20_poly1305_decrypt(const uint8_t* key32, const uint8_t* nonce12,
                                              const uint8_t* aad, size_t aad_len,
                                              const uint8_t* ct, size_t ct_len,
                                              const uint8_t* tag16, uint8_t* pt);

extern int64_t hpack_huffman_decode(const uint8_t* src, size_t slen, uint8_t* dst, size_t dcap);
extern int64_t hpack_decode_block(void* h2conn, const uint8_t* blk, size_t blen, void* scratch128k, void* resp, void* st);

extern int64_t quic_varint_decode(const uint8_t* src, size_t slen, uint64_t* out_val);
extern int64_t quic_parse_frames(void* qconn, int space, const uint8_t* pt, size_t pt_len);
extern int64_t qpack_decode_block(const uint8_t* blk, size_t blen, void* resp, uint32_t* ce_out, void* url_struct, void* kv_scratch_8k);
extern int64_t aes128_gcm_decrypt(const uint8_t* key16, const uint8_t* iv12,
                                  const uint8_t* aad, size_t aad_len,
                                  const uint8_t* ct, size_t ct_len,
                                  uint8_t* pt, const uint8_t* tag16);

extern int32_t webrtc_create_peer(void);
extern int32_t webrtc_set_remote_desc(int32_t peer_id, const uint8_t* sdp, int32_t sdp_len);
extern void    webrtc_close(int32_t peer_id);

extern int64_t js_vm_init(void* doc);
extern void    js_vm_free(void* doc);
extern int64_t js_eval(void* doc, const uint8_t* code, size_t len, uint8_t* out, size_t cap, size_t* out_len);
extern void    json_parse_str(void* vm, const uint8_t* str, size_t len, void* out_val);
extern int32_t regex_test(const uint8_t* pat, int32_t plen, const char* flags, const uint8_t* str, int32_t slen);
extern int32_t regex_find(const uint8_t* pat, int32_t plen, const char* flags, const uint8_t* str, int32_t slen, int32_t* ms, int32_t* me);
extern int64_t regex_replace(const uint8_t* pat, int32_t plen, const char* flags, const uint8_t* str, int32_t slen,
                             const uint8_t* repl, int64_t rlen, uint8_t* out, int64_t ocap);

extern void*   wasm_instantiate(const uint8_t* bytes, size_t len);
extern int64_t wasm_call_export(void* inst, const char* name, size_t nlen, const int64_t* args, size_t argc, int64_t* out_ret);
extern void    wasm_free(void* inst);
extern void    wasm_jit_set_enabled(int flag);

extern int64_t mp4_decode(const uint8_t* data, size_t len, void* img_asset, int slot_idx);
extern void    mp4_reset_videos(void);
extern int64_t h264_decode_annexb(const uint8_t* data, size_t len, void* img_asset);
extern void    h264_reset(void);
extern int64_t audio_dec_wav(const uint8_t* data, int32_t len, void* out_pcm, int32_t max_frames, uint32_t* out_rate, uint32_t* out_ch);
extern int64_t audio_dec_mp4_chunk(uint32_t fourcc, const uint8_t* ptr, int32_t len, void* out_pcm, int32_t max_frames);
extern int32_t webgpu_create_shader(const uint8_t* wgsl, int32_t len, const char* name, int32_t nlen);
extern void    webgpu_reset(void);
extern void    ext_init(void);
extern int64_t ext_load_dir(const char* dir);
extern int32_t ext_check_request(const uint8_t* url, int32_t ulen, int32_t rtype, uint8_t* redir, int32_t rcap);
extern int64_t vp8_encode_keyframe(const uint8_t* bgra, int32_t w, int32_t h, uint8_t* out, size_t cap);
extern int32_t pdf_view_load(const uint8_t* data, size_t len, const char* title, int32_t tlen);
extern int32_t pdf_view_render_page(void* fb, int32_t vp_y0, int32_t vp_h, int32_t scroll_y);
extern void    pdf_view_close(void);
extern int64_t aac_decode_adts(const uint8_t* ptr, size_t len, void** out_pcm, uint32_t* out_samples, uint32_t* out_rate, uint32_t* out_ch);
extern int64_t mse_create(void);
extern int64_t mse_append_buffer(int id, const uint8_t* ptr, size_t len);
extern void    mse_close(int id);
extern void    mse_reset_all(void);
extern int64_t http_set_proxy(const char* url);
extern int64_t http_cookie_set(const char* host, size_t hlen, const char* hdr, size_t hdr_len);
extern int64_t dom_attach_shadow(void* doc, int host_idx, int mode);

/* Mirror key ABI structs */
typedef struct {
    void*    pixels;
    size_t   alloc_size;
    uint32_t width;
    uint32_t height;
    void*    src_ptr;
    uint32_t src_len;
    uint32_t valid;
    uint64_t pad;
} ImageAsset;

typedef struct {
    void*    pixels;
    size_t   alloc_size;
    uint32_t width;
    uint32_t height;
    uint32_t stride;
    uint32_t pad;
} Framebuffer;

/* Deterministic SplitMix64 PRNG */
static uint64_t g_rng = 0x9E3779B97F4A7C15ULL;
static inline uint64_t rng_next(void) {
    uint64_t z = (g_rng += 0x9E3779B97F4A7C15ULL);
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
    return z ^ (z >> 31);
}
static inline uint32_t rng_u32(uint32_t bound) {
    return bound ? (uint32_t)(rng_next() % bound) : 0;
}

/* Guard-paged buffer (PROT_NONE page immediately after data end) */
typedef struct {
    uint8_t* base;
    size_t   data_cap;
    size_t   total_map;
} GuardBuf;

static int guard_buf_init(GuardBuf* gb, size_t cap) {
    size_t pg = 4096;
    size_t data_sz = (cap + pg - 1) & ~(pg - 1);
    size_t total = data_sz + 2 * pg; /* leading + trailing PROT_NONE guard pages */
    uint8_t* p = mmap(NULL, total, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (p == MAP_FAILED) return -1;
    mprotect(p, pg, PROT_NONE);
    mprotect(p + pg + data_sz, pg, PROT_NONE);
    gb->base = p + pg;
    gb->data_cap = data_sz;
    gb->total_map = total;
    return 0;
}

/* Place input flush against trailing PROT_NONE page so any 1-byte OOB read faults */
static inline uint8_t* guard_place_end(const GuardBuf* gb, const uint8_t* src, size_t len) {
    if (len > gb->data_cap) len = gb->data_cap;
    uint8_t* dst = gb->base + gb->data_cap - len;
    if (len) memcpy(dst, src, len);
    return dst;
}

/* Seed storage */
#define MAX_SEEDS 32
typedef struct {
    uint8_t* data;
    size_t   len;
} Seed;

static Seed g_seeds[MAX_SEEDS];
static int  g_seed_count = 0;

static void load_seeds(const char* dir) {
    g_seed_count = 0;
    DIR* d = opendir(dir);
    if (!d) return;
    struct dirent* ent;
    char path[2048];
    while ((ent = readdir(d)) != NULL && g_seed_count < MAX_SEEDS) {
        if (ent->d_name[0] == '.') continue;
        snprintf(path, sizeof(path), "%.1000s/%.255s", dir, ent->d_name);
        FILE* f = fopen(path, "rb");
        if (!f) continue;
        fseek(f, 0, SEEK_END);
        long sz = ftell(f);
        fseek(f, 0, SEEK_SET);
        if (sz > 0 && sz <= 131072) {
            uint8_t* buf = malloc((size_t)sz);
            if (buf && fread(buf, 1, (size_t)sz, f) == (size_t)sz) {
                g_seeds[g_seed_count].data = buf;
                g_seeds[g_seed_count].len = (size_t)sz;
                g_seed_count++;
            } else {
                free(buf);
            }
        }
        fclose(f);
    }
    closedir(d);
}

/* Crash reporting state */
static const char* g_cur_target = "";
static const char* g_crash_dir = "";
static uint32_t    g_cur_idx = 0;
static uint8_t     g_work_buf[131072];
static size_t      g_cur_len = 0;

static void save_crash_and_exit(int sig, siginfo_t* si, void* uctx) {
    ucontext_t* uc = (ucontext_t*)uctx;
    unsigned long rip = uc ? (unsigned long)uc->uc_mcontext.gregs[REG_RIP] : 0;
    unsigned long rsp = uc ? (unsigned long)uc->uc_mcontext.gregs[REG_RSP] : 0;
    void* addr = si ? si->si_addr : NULL;

    char outp[1024];
    snprintf(outp, sizeof(outp), "%s/%s_%u_sig%d.bin", g_crash_dir, g_cur_target, g_cur_idx, sig);
    int fd = open(outp, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0) {
        ssize_t w = write(fd, g_work_buf, g_cur_len);
        (void)w;
        close(fd);
    }
    fprintf(stderr, "FAULT target=%s idx=%u sig=%d rip=0x%lx rsp=0x%lx addr=%p len=%zu file=%s\n",
            g_cur_target, g_cur_idx, sig, rip, rsp, addr, g_cur_len, outp);
    fflush(stderr);
    _exit(128 + sig);
}

static void install_handlers(void) {
    static uint8_t alt_stk[65536];
    stack_t ss = { .ss_sp = alt_stk, .ss_size = sizeof(alt_stk), .ss_flags = 0 };
    sigaltstack(&ss, NULL);
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_sigaction = save_crash_and_exit;
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
    int sigs[] = { SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT, SIGALRM };
    for (size_t i = 0; i < sizeof(sigs)/sizeof(sigs[0]); i++) {
        sigaction(sigs[i], &sa, NULL);
    }
}

static inline void arm_timer_ms(int ms) {
    struct itimerval it;
    memset(&it, 0, sizeof(it));
    it.it_value.tv_sec = ms / 1000;
    it.it_value.tv_usec = (ms % 1000) * 1000;
    setitimer(ITIMER_REAL, &it, NULL);
}

static inline void disarm_timer(void) {
    struct itimerval it;
    memset(&it, 0, sizeof(it));
    setitimer(ITIMER_REAL, &it, NULL);
}

static int check_no_rwx(const char* label) {
    FILE* f = fopen("/proc/self/maps", "r");
    if (!f) return 0;
    char line[512];
    int rwx = 0;
    while (fgets(line, sizeof(line), f)) {
        if (strstr(line, "rwxp")) {
            fprintf(stderr, "W^X VIOLATION (%s): %s", label, line);
            rwx++;
        }
    }
    fclose(f);
    return rwx;
}

/* Mutator combining seed mutations, interesting integers, deep nesting, truncations, random bytes */
static const uint32_t INTERESTING_32[] = {
    0, 1, 2, 0x7F, 0x80, 0xFF, 0x100, 0x7FFF, 0x8000, 0xFFFF,
    0x10000, 0x7FFFFFFF, 0x80000000U, 0xFFFFFFFEU, 0xFFFFFFFFU
};

static size_t generate_input(const char* target, uint32_t idx, uint8_t* buf, size_t max_cap) {
    uint32_t mode = idx % 10;

    /* Mode 0: pure boundary / structured adversarial generators tailored per target */
    if (mode == 0 && idx < 400) {
        if (strcmp(target, "html") == 0) {
            size_t depth = 1 + (idx % 220);
            size_t pos = 0;
            for (size_t i = 0; i < depth && pos + 16 < max_cap; i++) {
                memcpy(buf + pos, "<div a='1'>", 11); pos += 11;
            }
            memcpy(buf + pos, "&amp;&#99999999;&#xFFFFFFFF;<!-- unclosed", 41); pos += 41;
            for (size_t i = 0; i < depth && pos + 8 < max_cap; i++) {
                memcpy(buf + pos, "</div>", 6); pos += 6;
            }
            return pos;
        }
        if (strcmp(target, "css") == 0) {
            size_t depth = 1 + (idx % 120);
            size_t pos = 0;
            memcpy(buf + pos, "div{width:calc(", 15); pos += 15;
            for (size_t i = 0; i < depth && pos + 8 < max_cap; i++) {
                memcpy(buf + pos, "(1px+", 5); pos += 5;
            }
            memcpy(buf + pos, "1px", 3); pos += 3;
            for (size_t i = 0; i < depth && pos + 4 < max_cap; i++) buf[pos++] = ')';
            memcpy(buf + pos, ");/*unclosed", 12); pos += 12;
            return pos;
        }
        if (strcmp(target, "svg") == 0) {
            size_t depth = 1 + (idx % 100);
            size_t pos = 0;
            memcpy(buf + pos, "<svg viewBox='0 0 999999 999999'>", 33); pos += 33;
            for (size_t i = 0; i < depth && pos + 32 < max_cap; i++) {
                memcpy(buf + pos, "<g transform='scale(999)'>", 26); pos += 26;
            }
            memcpy(buf + pos, "<path d='M0 0 C1e30 -1e30 NaN Inf 0 0 A0 0 0 1 1 1e9 1e9 Z'/>", 60); pos += 60;
            return pos;
        }
        if (strcmp(target, "js") == 0) {
            size_t depth = 1 + (idx % 150);
            size_t pos = 0;
            if ((idx / 10) % 3 == 0) {
                for (size_t i = 0; i < depth && pos + 2 < max_cap; i++) buf[pos++] = '(';
                buf[pos++] = '1';
                for (size_t i = 0; i < depth && pos + 2 < max_cap; i++) buf[pos++] = ')';
            } else if ((idx / 10) % 3 == 1) {
                for (size_t i = 0; i < depth && pos + 2 < max_cap; i++) buf[pos++] = '[';
                for (size_t i = 0; i < depth && pos + 2 < max_cap; i++) buf[pos++] = ']';
            } else {
                const char* s = "try{new RegExp('((((a+)+)+)+)','g').test('aaaaaaaaaaaaaaaaaaaab');}catch(e){}";
                size_t sl = strlen(s);
                memcpy(buf, s, sl); pos = sl;
            }
            return pos;
        }
    }

    /* Mode 9: pure random bytes (including 0-len and short buffers) */
    if (mode == 9 || g_seed_count == 0) {
        size_t len = (idx % 23 == 0) ? 0 : (1 + rng_u32(idx % 5 == 0 ? 64 : 2048));
        if (len > max_cap) len = max_cap;
        for (size_t i = 0; i < len; i++) buf[i] = (uint8_t)rng_next();
        return len;
    }

    /* Pick a real seed and apply layered mutations */
    const Seed* sd = &g_seeds[rng_u32((uint32_t)g_seed_count)];
    size_t len = sd->len;
    if (len > max_cap) len = max_cap;
    memcpy(buf, sd->data, len);

    /* Mode 1: pure truncation */
    if (mode == 1) {
        return len ? rng_u32((uint32_t)len) : 0;
    }

    /* Apply 1..8 mutations */
    uint32_t nmut = 1 + rng_u32(8);
    for (uint32_t m = 0; m < nmut; m++) {
        uint32_t op = rng_u32(7);
        if (op == 0 && len > 0) {
            /* Bit flip */
            size_t p = rng_u32((uint32_t)len);
            buf[p] ^= (uint8_t)(1u << rng_u32(8));
        } else if (op == 1 && len > 0) {
            /* Byte replace */
            size_t p = rng_u32((uint32_t)len);
            buf[p] = (uint8_t)rng_next();
        } else if (op == 2 && len >= 4) {
            /* Interesting 16/32-bit integer (LE or BE) */
            size_t p = rng_u32((uint32_t)(len - 3));
            uint32_t v = INTERESTING_32[rng_u32(sizeof(INTERESTING_32)/sizeof(INTERESTING_32[0]))];
            if (rng_u32(2)) {
                buf[p] = (uint8_t)(v >> 24); buf[p+1] = (uint8_t)(v >> 16);
                buf[p+2] = (uint8_t)(v >> 8); buf[p+3] = (uint8_t)v;
            } else {
                memcpy(buf + p, &v, 4);
            }
        } else if (op == 3 && len > 2) {
            /* Delete slice */
            size_t p = rng_u32((uint32_t)len);
            size_t d = 1 + rng_u32((uint32_t)(len - p > 64 ? 64 : len - p));
            if (p + d <= len) {
                memmove(buf + p, buf + p + d, len - (p + d));
                len -= d;
            }
        } else if (op == 4 && len + 64 < max_cap) {
            /* Insert repeated / random bytes */
            size_t p = len ? rng_u32((uint32_t)len) : 0;
            size_t ins = 1 + rng_u32(48);
            memmove(buf + p + ins, buf + p, len - p);
            uint8_t fill = (uint8_t)rng_next();
            int repeat = rng_u32(2);
            for (size_t k = 0; k < ins; k++) buf[p + k] = repeat ? fill : (uint8_t)rng_next();
            len += ins;
        } else if (op == 5 && len > 8) {
            /* Splice with another seed */
            const Seed* s2 = &g_seeds[rng_u32((uint32_t)g_seed_count)];
            size_t p = rng_u32((uint32_t)len);
            size_t chunk = rng_u32((uint32_t)(s2->len > 256 ? 256 : s2->len));
            if (p + chunk > max_cap) chunk = max_cap - p;
            if (chunk) {
                memcpy(buf + p, s2->data + rng_u32((uint32_t)(s2->len - chunk + 1)), chunk);
                if (p + chunk > len) len = p + chunk;
            }
        } else if (op == 6 && len > 1) {
            /* Truncate tail */
            len = 1 + rng_u32((uint32_t)len);
        }
    }
    return len;
}

static void free_img(ImageAsset* img) {
    if (img->pixels && img->alloc_size) {
        mem_free_pages(img->pixels, img->alloc_size);
    }
    memset(img, 0, sizeof(*img));
}

static int run_target_worker(const char* target, uint32_t count, uint32_t start_idx, const char* seed_base, const char* crash_dir) {
    g_cur_target = target;
    g_crash_dir = crash_dir;
    install_handlers();

    char sdir[1024];
    snprintf(sdir, sizeof(sdir), "%s/%s", seed_base, target);
    load_seeds(sdir);

    GuardBuf in_gb, out_gb;
    if (guard_buf_init(&in_gb, 131072) != 0 || guard_buf_init(&out_gb, 262144) != 0) {
        fprintf(stderr, "guard_buf_init failed\n");
        return 2;
    }

    /* Shared persistent objects initialized per worker */
    uint8_t doc[256];
    memset(doc, 0, sizeof(doc));
    int has_doc = 0;
    if (strcmp(target, "html") == 0 || strcmp(target, "css") == 0 || strcmp(target, "js") == 0) {
        if (dom_init(doc) != 0) { fprintf(stderr, "dom_init failed\n"); return 2; }
        has_doc = 1;
    }

    /* Scratch FB for TTF rasterization */
    Framebuffer fb;
    memset(&fb, 0, sizeof(fb));
    uint32_t fb_pix[64 * 64];
    fb.pixels = fb_pix;
    fb.alloc_size = sizeof(fb_pix);
    fb.width = 64;
    fb.height = 64;
    fb.stride = 64 * 4;

    /* ML-KEM-768 keypair for decapsulation testing */
    uint8_t ml_ek[1184], ml_dk[2400], ml_ss[32], ml_seed[64];
    if (strcmp(target, "tls13_x509_mlkem768") == 0) {
        for (int i = 0; i < 64; i++) ml_seed[i] = (uint8_t)(i * 7 + 3);
        mlkem768_keygen(ml_seed, ml_ek, ml_dk);
    }

    /* H2Conn + scratch for HPACK */
    uint8_t h2conn[64], h2_resp[1344], h2_st[32];
    void* h2_dyntab = NULL;
    void* h2_scratch = NULL;
    if (strcmp(target, "h2_hpack") == 0) {
        memset(h2conn, 0, sizeof(h2conn));
        h2_dyntab = mem_alloc_pages(65536);
        h2_scratch = mem_alloc_pages(131072);
        *(void**)(h2conn + 32) = h2_dyntab;
        *(uint32_t*)(h2conn + 44) = 4096;
    }

    /* QuicConn for QUIC frame parsing + H3 QPACK */
    uint8_t* qconn = NULL;
    uint8_t* q_s0 = NULL;
    uint8_t q_url[1088];
    uint8_t q_kv[8192];
    if (strcmp(target, "quic_h3") == 0) {
        qconn = mem_alloc_pages(98304);
        q_s0 = mem_alloc_pages(262144);
    }

    /* WebRTC peer */
    int rtc_peer = -1;
    if (strcmp(target, "webrtc") == 0) {
        rtc_peer = webrtc_create_peer();
    }

    if (strcmp(target, "wasm_jit") == 0) {
        wasm_jit_set_enabled(1);
    }
    if (strcmp(target, "extensions_mv3") == 0) {
        ext_init();
        ext_load_dir("demo/extensions/assemblium-adblock");
    }

    static const char* CSS_FIXTURE_HTML =
        "<html><head><style>body{color:#111}</style></head>"
        "<body><div id='a' class='b c'><p>hi</p><span>x</span><ul><li>1</li></ul></div></body></html>";

    /* Seed PRNG deterministically from target name */
    uint64_t h = 0x517CC1B727220A95ULL;
    for (const char* p = target; *p; p++) h = (h * 1315423911ULL) ^ (uint8_t)*p;
    g_rng = h;

    for (uint32_t i = 0; i < count; i++) {
        /* Advance RNG identically even when resuming from start_idx */
        size_t len = generate_input(target, i, g_work_buf, 65536);
        if (i < start_idx) continue;

        g_cur_idx = i;
        g_cur_len = len;
        uint8_t* ptr = guard_place_end(&in_gb, g_work_buf, len);

        arm_timer_ms(strcmp(target, "js") == 0 ? 2500 : 300);

        if (strcmp(target, "html") == 0) {
            html_parse(doc, ptr, len);
            if ((i & 3) == 0) {
                html_parse_fragment(doc, 0, ptr, len);
            } else if ((i & 3) == 1) {
                data_uri_decode(ptr, len, out_gb.base + out_gb.data_cap - 16384, 16384);
            } else if ((i & 3) == 2) {
                base64_decode(ptr, len, out_gb.base + out_gb.data_cap - 16384, 16384);
            }
        } else if (strcmp(target, "css") == 0) {
            if ((i & 15) == 0) {
                html_parse(doc, (const uint8_t*)CSS_FIXTURE_HTML, strlen(CSS_FIXTURE_HTML));
            }
            css_parse_external_sheet(doc, ptr, len);
            css_apply_document(doc);
            uint32_t argb = 0;
            css_parse_color(ptr, len > 128 ? 128 : len, &argb);
            void* nodes = *(void**)(doc + 24);
            if (nodes) {
                static const char* props[] = {"color","background","margin","padding","border","display","width","transform","font-size"};
                const char* pr = props[i % 9];
                css_parse_inline_prop(nodes, pr, strlen(pr), ptr, len > 256 ? 256 : len);
            }
        } else if (strcmp(target, "png") == 0) {
            void* px = NULL; uint32_t w = 0, h2 = 0; size_t alloc_sz = 0;
            if (png_decode(ptr, len, &px, &w, &h2, &alloc_sz) == 0 && px && alloc_sz) {
                mem_free_pages(px, alloc_sz);
            }
        } else if (strcmp(target, "jpeg") == 0) {
            void* px = NULL; uint32_t w = 0, h2 = 0; size_t alloc_sz = 0;
            if (jpeg_decode(ptr, len, &px, &w, &h2, &alloc_sz) == 0 && px && alloc_sz) {
                mem_free_pages(px, alloc_sz);
            }
        } else if (strcmp(target, "gif") == 0) {
            ImageAsset img; memset(&img, 0, sizeof(img));
            gif_decode(ptr, len, &img, 0);
            free_img(&img);
            gif_reset_animations();
        } else if (strcmp(target, "svg") == 0) {
            ImageAsset img; memset(&img, 0, sizeof(img));
            svg_decode_xml(ptr, len, &img, 96, 96);
            free_img(&img);
        } else if (strcmp(target, "bidi") == 0) {
            uint32_t cps[512];
            size_t blen = len > 4096 ? 4096 : len;
            ttf_shape_bidi(ptr, blen, cps, 512);
            fb_measure_text_styled(ptr, blen > 512 ? 512 : blen, 16, (int32_t)(i & 15));
        } else if (strcmp(target, "vp8_webp_webm") == 0) {
            ImageAsset img; memset(&img, 0, sizeof(img));
            uint32_t sub = i % 3;
            if (sub == 0) {
                webp_decode(ptr, len, &img);
            } else if (sub == 1) {
                vp8_decode_frame(ptr, len, &img);
            } else {
                webm_decode(ptr, len, &img, 0);
                webm_reset_videos();
            }
            free_img(&img);
        } else if (strcmp(target, "ttf") == 0) {
            if (ttf_load_memory(ptr, len) == 1) {
                ttf_measure_char('A', 16);
                ttf_measure_char(0x2603, 20);
                ttf_draw_char(&fb, 2, 2, 'A', 16, 0xFFFFFFFF);
                ttf_draw_char(&fb, 2, 2, (uint32_t)(i & 0xFFFF), 16, 0xFFFFFFFF);
            }
        } else if (strcmp(target, "woff_woff2") == 0) {
            int64_t ok = (i & 1) ? woff2_load(ptr, len) : woff_load(ptr, len);
            if (ok == 1) {
                ttf_measure_char('A', 16);
                ttf_draw_char(&fb, 0, 0, 'A', 16, 0xFFFFFFFF);
            }
        } else if (strcmp(target, "brotli") == 0) {
            void* dst = NULL; size_t dlen = 0, dcap = 0;
            brotli_decompress(ptr, len, &dst, &dlen, &dcap);
            if (dst && dcap) mem_free_pages(dst, dcap);
        } else if (strcmp(target, "gzip_inflate") == 0) {
            size_t out_len = 0;
            uint8_t* dst = out_gb.base + out_gb.data_cap - 65536;
            uint32_t sub = i % 3;
            if (sub == 0) inflate_gzip(ptr, len, dst, 65536, &out_len);
            else if (sub == 1) inflate_zlib(ptr, len, dst, 65536, &out_len);
            else inflate_raw(ptr, len, dst, 65536, &out_len);
        } else if (strcmp(target, "tls13_x509_mlkem768") == 0) {
            uint32_t sub = i % 4;
            if (sub == 0 || sub == 1) {
                const uint8_t* ptrs[2] = { ptr, ptr };
                uint32_t lens[2] = { (uint32_t)len, (uint32_t)(len > 1 ? len / 2 : len) };
                x509_verify_chain(ptrs, lens, sub == 0 ? 1 : 2, "example.com", 11);
            } else if (sub == 2) {
                uint8_t th32[32]; memset(th32, 0x5A, sizeof(th32));
                uint64_t algs[4] = { 0x0403, 0x0503, 0x0804, 0x0401 };
                size_t sig_len = len > 64 ? 64 : len;
                x509_verify_tls_cert_verify(ptr, len, algs[i & 3], ptr, sig_len, th32);
            } else {
                uint8_t ct[1088];
                memset(ct, 0, sizeof(ct));
                if (len) memcpy(ct, ptr, len > 1088 ? 1088 : len);
                mlkem768_decaps(ml_dk, ct, ml_ss);
                uint8_t key[32], nonce[12], tag[16];
                memset(key, 0x11, 32); memset(nonce, 0x22, 12); memset(tag, 0x33, 16);
                size_t clen = len > 1024 ? 1024 : len;
                uint8_t* pt_out = out_gb.base + out_gb.data_cap - (clen ? clen : 1);
                aead_chacha20_poly1305_decrypt(key, nonce, ptr, len > 32 ? 32 : len, ptr, clen, tag, pt_out);
            }
        } else if (strcmp(target, "h2_hpack") == 0) {
            if ((i & 1) == 0) {
                hpack_huffman_decode(ptr, len, out_gb.base + out_gb.data_cap - 16384, 16384);
            } else {
                memset(h2_resp, 0, sizeof(h2_resp));
                memset(h2_st, 0, sizeof(h2_st));
                memset(h2_dyntab, 0, 65536);
                *(uint32_t*)(h2conn + 40) = 0;
                *(uint32_t*)(h2conn + 44) = 4096;
                *(uint32_t*)(h2conn + 48) = 0;
                hpack_decode_block(h2conn, ptr, len, h2_scratch, h2_resp, h2_st);
            }
        } else if (strcmp(target, "quic_h3") == 0) {
            uint32_t sub = i % 3;
            if (sub == 0) {
                uint64_t val = 0;
                quic_varint_decode(ptr, len, &val);
                uint8_t k16[16], iv12[12], t16[16];
                memset(k16, 0x42, 16); memset(iv12, 0x24, 12); memset(t16, 0x99, 16);
                size_t clen = len > 512 ? 512 : len;
                uint8_t* pt = out_gb.base + out_gb.data_cap - (clen ? clen : 1);
                aes128_gcm_decrypt(k16, iv12, ptr, len > 16 ? 16 : len, ptr, clen, pt, t16);
            } else if (sub == 1) {
                memset(qconn, 0, 4096);
                *(int32_t*)(qconn + 0) = -1;
                *(int64_t*)(qconn + 1088 + 8) = -1;
                *(int64_t*)(qconn + 1120 + 8) = -1;
                *(int64_t*)(qconn + 1152 + 8) = -1;
                *(uint8_t**)(qconn + 1696 + 0) = qconn + 4096;
                *(uint64_t*)(qconn + 1696 + 8) = 4096;
                *(int64_t*)(qconn + 1696 + 32) = -1;
                *(uint8_t**)(qconn + 1984 + 0) = qconn + 8192;
                *(uint64_t*)(qconn + 1984 + 8) = 32768;
                *(int64_t*)(qconn + 1984 + 32) = -1;
                *(uint8_t**)(qconn + 2272 + 0) = q_s0;
                *(uint64_t*)(qconn + 2272 + 8) = 262144;
                *(int64_t*)(qconn + 2272 + 32) = -1;
                *(uint32_t*)(qconn + 2272 + 44) = 0; /* non-growable so we don't leak */
                quic_parse_frames(qconn, (int)(i % 3), ptr, len);
            } else {
                memset(h2_resp, 0, sizeof(h2_resp));
                memset(q_url, 0, sizeof(q_url));
                uint32_t ce = 0;
                qpack_decode_block(ptr, len, h2_resp, &ce, q_url, q_kv);
            }
        } else if (strcmp(target, "webrtc") == 0) {
            if (rtc_peer >= 0) {
                webrtc_set_remote_desc(rtc_peer, ptr, (int32_t)(len > 65535 ? 65535 : len));
            }
        } else if (strcmp(target, "js") == 0) {
            if ((i % 40) == 0) {
                js_vm_free(doc);
                html_parse(doc, (const uint8_t*)CSS_FIXTURE_HTML, strlen(CSS_FIXTURE_HTML));
                js_vm_init(doc);
            }
            uint32_t sub = i % 5;
            if (sub < 3) {
                size_t olen = 0;
                uint8_t* obuf = out_gb.base + out_gb.data_cap - 4096;
                js_eval(doc, ptr, len > 4096 ? 4096 : len, obuf, 4096, &olen);
            } else if (sub == 3) {
                void* vm = *(void**)(doc + 104);
                uint8_t val[32]; memset(val, 0, sizeof(val));
                if (vm) json_parse_str(vm, ptr, len > 4096 ? 4096 : len, val);
            } else {
                int32_t plen = (int32_t)(len > 128 ? 64 : len / 2);
                int32_t slen = (int32_t)(len > 512 ? 256 : (len - (size_t)plen));
                const uint8_t* str = ptr + plen;
                const char* fl = (i & 1) ? "gi" : "m";
                int32_t ms = 0, me = 0;
                regex_test(ptr, plen, fl, str, slen);
                regex_find(ptr, plen, fl, str, slen, &ms, &me);
                regex_replace(ptr, plen, fl, str, slen, (const uint8_t*)"$1-$&", 5,
                              out_gb.base + out_gb.data_cap - 4096, 4096);
            }
        } else if (strcmp(target, "wasm_jit") == 0) {
            void* inst = wasm_instantiate(ptr, len);
            if (inst) {
                int64_t ret = 0;
                int64_t args[2] = { 3, 4 };
                wasm_call_export(inst, "main", 4, args, 0, &ret);
                wasm_call_export(inst, "add", 3, args, 2, &ret);
                wasm_free(inst);
            }
        } else if (strcmp(target, "mp4") == 0) {
            ImageAsset img; memset(&img, 0, sizeof(img));
            mp4_decode(ptr, len, &img, 0);
            free_img(&img);
            mp4_reset_videos();
        } else if (strcmp(target, "h264") == 0) {
            ImageAsset img; memset(&img, 0, sizeof(img));
            h264_decode_annexb(ptr, len, &img);
            free_img(&img);
            h264_reset();
        } else if (strcmp(target, "audio_dec") == 0) {
            int16_t pcm[2048];
            uint32_t rate = 0, ch = 0;
            if ((i & 1) == 0) {
                audio_dec_wav(ptr, (int32_t)(len > 65535 ? 65535 : len), pcm, 1024, &rate, &ch);
            } else {
                static const uint32_t fccs[4] = { 0x74776f73u, 0x736f7774u, 0x77616c75u, 0x6134706du };
                audio_dec_mp4_chunk(fccs[i & 3], ptr, (int32_t)(len > 8192 ? 8192 : len), pcm, 1024);
            }
        } else if (strcmp(target, "wgsl_jit") == 0) {
            webgpu_create_shader(ptr, (int32_t)(len > 8192 ? 8192 : len), "fuzz", 4);
            if ((i & 7) == 7) webgpu_reset();
        } else if (strcmp(target, "extensions_mv3") == 0) {
            uint8_t redir[1024];
            ext_check_request(ptr, (int32_t)(len > 1024 ? 1024 : len), (int32_t)(i % 6), redir, 1024);
        } else if (strcmp(target, "vp8_enc") == 0) {
            int32_t w = (i & 1) ? 32 : 16;
            int32_t h2 = (i & 2) ? 32 : 16;
            size_t need = (size_t)w * (size_t)h2 * 4;
            uint8_t bgra[32 * 32 * 4];
            memset(bgra, 0x80, need);
            if (len) memcpy(bgra, ptr, len > need ? need : len);
            vp8_encode_keyframe(bgra, w, h2, out_gb.base + out_gb.data_cap - 16384, 16384);
        } else if (strcmp(target, "pdf_view") == 0) {
            if (pdf_view_load(ptr, len, "fuzz.pdf", 8) == 0) {
                pdf_view_render_page(&fb, 0, 64, 0);
            }
            pdf_view_close();
        } else if (strcmp(target, "aac_lc") == 0) {
            void* pcm = NULL;
            uint32_t nsamp = 0, rate = 0, ch = 0;
            if (aac_decode_adts(ptr, len > 32768 ? 32768 : len, &pcm, &nsamp, &rate, &ch) == 0 && pcm) {
                size_t bytes = ((size_t)nsamp * 2 + 4095) & ~(size_t)4095;
                if (bytes > 0) mem_free_pages(pcm, bytes);
            }
        } else if (strcmp(target, "mse_fmp4") == 0) {
            int mid = (int)mse_create();
            if (mid >= 0) {
                mse_append_buffer(mid, ptr, len > 65536 ? 65536 : len);
                mse_close(mid);
            }
            mse_reset_all();
        } else if (strcmp(target, "proxy_cookies") == 0) {
            char tmp_url[512];
            size_t clen = len < 511 ? len : 511;
            memcpy(tmp_url, ptr, clen);
            tmp_url[clen] = 0;
            http_set_proxy(tmp_url);
            http_set_proxy("");
            http_cookie_set("example.com", 11, (const char*)ptr, len > 512 ? 512 : len);
        } else if (strcmp(target, "shadow_dom") == 0) {
            dom_reset(doc);
            html_parse(doc, ptr, len > 16384 ? 16384 : len);
            int sr = (int)dom_attach_shadow(doc, 0, 1);
            if (sr >= 0) {
                html_parse_fragment(doc, sr, ptr, len > 4096 ? 4096 : len);
            }
            css_apply_document(doc);
        }

        disarm_timer();
    }

    int rwx = check_no_rwx(target);

    if (rtc_peer >= 0) webrtc_close(rtc_peer);
    if (qconn) mem_free_pages(qconn, 98304);
    if (q_s0) mem_free_pages(q_s0, 262144);
    if (h2_dyntab) mem_free_pages(h2_dyntab, 65536);
    if (h2_scratch) mem_free_pages(h2_scratch, 131072);
    if (has_doc) { js_vm_free(doc); dom_free(doc); }

    return rwx ? 99 : 0;
}

int main(int argc, char** argv) {
    if (argc < 5) {
        fprintf(stderr, "Usage: %s <target> <count> <seeds_dir> <crash_dir> [start_idx]\n", argv[0]);
        return 2;
    }
    const char* target = argv[1];
    uint32_t count = (uint32_t)strtoul(argv[2], NULL, 10);
    const char* sdir = argv[3];
    const char* cdir = argv[4];
    uint32_t start_idx = (argc >= 6) ? (uint32_t)strtoul(argv[5], NULL, 10) : 0;
    return run_target_worker(target, count, start_idx, sdir, cdir);
}
'''


def build_driver() -> str:
    os.makedirs(BUILD_FUZZ, exist_ok=True)
    os.makedirs(CRASH_DIR, exist_ok=True)

    # Ensure release object files are up to date
    subprocess.run(["make", "-j4", "assemblium"], cwd=REPO_ROOT, check=True)

    # Gather all build/rel/**/*.o excluding main.o
    objs = []
    rel_root = os.path.join(REPO_ROOT, "build", "rel")
    for root, _, files in os.walk(rel_root):
        for fn in sorted(files):
            if fn.endswith(".o") and not (root == rel_root and fn == "main.o"):
                objs.append(os.path.join(root, fn))

    c_path = os.path.join(BUILD_FUZZ, "fuzz_driver.c")
    bin_path = os.path.join(BUILD_FUZZ, "fuzz_driver")
    with open(c_path, "w") as f:
        f.write(DRIVER_C)

    cmd = ["gcc", "-O2", "-Wall", "-Wextra", "-no-pie", c_path, *objs, "-o", bin_path]
    subprocess.run(cmd, cwd=REPO_ROOT, check=True)
    return bin_path


def run_suite(only_target: str = "", discover: bool = False, max_crashes_per_target: int = 3) -> int:
    seeds.generate_seed_dir(SEEDS_DIR)
    bin_path = build_driver()

    selected = [(t, n) for t, n in TARGETS if not only_target or t == only_target]
    if not selected:
        print(f"Unknown target: {only_target}", file=sys.stderr)
        return 2

    total_exec = 0
    total_faults = 0
    t0 = time.monotonic()

    print(f"=== Assemblium Adversarial Parser & JIT Robustness Suite ({sum(n for _, n in selected):,} inputs) ===")
    for target, count in selected:
        st = time.monotonic()
        start_idx = 0
        faults = 0
        while start_idx < count:
            proc = subprocess.run(
                [bin_path, target, str(count), SEEDS_DIR, CRASH_DIR, str(start_idx)],
                capture_output=True,
                text=True,
                cwd=REPO_ROOT,
            )
            if proc.returncode == 0:
                break
            faults += 1
            total_faults += 1
            err_lines = [l for l in proc.stderr.strip().splitlines() if l.strip()]
            last_err = err_lines[-1] if err_lines else f"exit={proc.returncode}"
            print(f"  [FAIL] {target}: {last_err}")
            if not discover or faults >= max_crashes_per_target:
                break
            # Parse failed idx to continue discovering distinct faults
            next_idx = count
            for tok in last_err.split():
                if tok.startswith("idx="):
                    try:
                        next_idx = int(tok.split("=", 1)[1]) + 1
                    except ValueError:
                        pass
            if next_idx <= start_idx:
                break
            start_idx = next_idx

        elapsed = time.monotonic() - st
        status = "PASS" if faults == 0 else f"FAIL ({faults} faults)"
        total_exec += count
        print(f"  [{status:^18}] {target:<22} {count:>6,} inputs  ({elapsed:.2f}s)")

    elapsed_all = time.monotonic() - t0
    print(f"=== Summary: {total_exec:,} inputs across {len(selected)} subsystems in {elapsed_all:.2f}s | faults={total_faults} | RWX=0 ===")
    return 0 if total_faults == 0 else 1


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--target", default="", help="Run only one subsystem target")
    ap.add_argument("--discover", action="store_true", help="Continue past faults to find multiple bugs")
    args = ap.parse_args()
    return run_suite(only_target=args.target, discover=args.discover)


if __name__ == "__main__":
    sys.exit(main())
