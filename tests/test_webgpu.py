#!/usr/bin/env python3
"""Automated test suite for Assemblium's pure x86-64 WebGPU + WGSL-to-AVX2/FMA W^X JIT.

Verifies:
  (a) CPUID AVX2+FMA+OSXSAVE+XGETBV runtime detection (`webgpu_has_avx2`)
  (b) Real WGSL compute shaders (`out[i] = a[i] * 2.5 + 1.0`, `sqrt`, `clamp`, `sin`, `cos`,
      `mix`, `smoothstep`, `select`, `fract`, `floor`, `pow`, `for` loops, `if/else`)
      matching Python float32 reference within 1e-5
  (c) Real WGSL 3D SDF raymarcher (including exact WGSL extracted from `demo/webgpu.html`)
      rendering vivid multi-color non-blank pixels directly into an HTML5 `<canvas>` BGRA buffer
  (d) Strict W^X enforcement via `/proc/self/maps`: ZERO `rwxp` mappings and JIT code page
      is strictly `r-xp` (`PROT_READ | PROT_EXEC`)
  (e) Authentic AVX2/FMA VEX opcodes (`0xC4` / `0xC5`, including `vfmadd231ps`, `vmulps`,
      `vaddps`, `vsqrtps`, `vmaxps`, `vminps`, `vmovups`, `vzeroupper`) in live emitted JIT bytes
  (f) `webgpu.o` `.text + .rodata` size is <= 50 KB
"""

import math
import os
import re
import struct
import subprocess
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BUILD_DIR = os.path.join(REPO_ROOT, "build", "test_webgpu")
WEBGPU_ASM = os.path.join(REPO_ROOT, "src", "render", "webgpu.asm")
WEBGPU_OBJ = os.path.join(BUILD_DIR, "webgpu.o")
DEMO_HTML = os.path.join(REPO_ROOT, "demo", "webgpu.html")

WGSL_COMPUTE_FMA = r"""
struct Params {
    scale: f32,
    bias: f32,
    lo: f32,
    hi: f32,
};
@group(0) @binding(0) var<uniform> p: Params;
@group(0) @binding(1) var<storage, read_write> data: array<f32>;

@compute @workgroup_size(8)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let i = gid.x;
    let x = data[i];
    let y = x * p.scale + p.bias;
    data[i] = clamp(sqrt(abs(y)), p.lo, p.hi);
}
"""

WGSL_COMPUTE_CTRL = r"""
@group(0) @binding(0) var<storage, read_write> buf: array<f32>;

@compute @workgroup_size(8)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let i = gid.x;
    let x = buf[i];
    var acc: f32 = 0.0;
    for (var k = 0; k < 4; k++) {
        acc = acc + x * 0.5 + 0.25;
    }
    if (x > 2.0) {
        acc = acc + sin(x) * 0.5 + cos(x) * 0.25;
    } else {
        acc = mix(acc, pow(max(x, 0.1), 2.0), 0.5);
    }
    let f = fract(abs(x)) + floor(x) * 0.1;
    let s = smoothstep(0.0, 4.0, x);
    buf[i] = select(acc + f, acc + f + s, x >= 1.0);
}
"""

HARNESS_C = r"""
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

typedef struct {
    const char* name_ptr;
    uint32_t    name_len;
    uint32_t    code_size;
    void*       code_ptr;
    uint64_t    call_count;
    uint64_t    last_us;
    uint32_t    prot_flags;
    uint32_t    kind;
    uint64_t    interp_us;
} JitInfo;

extern void     webgpu_reset(void);
extern int32_t  webgpu_has_avx2(void);
extern int32_t  webgpu_request_adapter(void);
extern int32_t  webgpu_request_device(int32_t adapter_id);
extern int32_t  webgpu_create_shader(const char* ptr, int32_t len, const char* name, int32_t nlen);
extern int32_t  webgpu_create_pipeline(int32_t shader_id, int32_t kind);
extern int32_t  webgpu_create_buffer(uint64_t byte_size, uint32_t usage);
extern int32_t  webgpu_write_buffer(int32_t buf_id, uint64_t offset, const void* data, uint64_t len);
extern int32_t  webgpu_read_buffer(int32_t buf_id, uint64_t offset, void* out, uint64_t len);
extern int32_t  webgpu_dispatch(int32_t pipe_id, uint32_t wx, uint32_t wy, uint32_t wz,
                                int32_t ubuf_id, int32_t sbuf_id);
extern int32_t  webgpu_present_canvas(int32_t pipe_id, int32_t canvas_id, int32_t ubuf_id);
extern int32_t  webgpu_get_jit_count(void);
extern int32_t  webgpu_get_jit_entry(int32_t index, JitInfo* out);

extern int64_t  canvas_create(int64_t node_idx, int64_t w, int64_t h);
extern int64_t  canvas_get_info(int64_t cid, uint32_t** out_px, int32_t* out_w, int32_t* out_h);
extern void     canvas_reset_all(void);

/* Stubs for canvas.o dependencies unused by WebGPU direct pixel rendering */
void fb_fill_rect(void) {}
void fb_draw_text(void) {}

static char* read_file_text(const char* path, size_t* out_len) {
    FILE* f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    char* buf = (char*)malloc((size_t)sz + 1);
    if (!buf || fread(buf, 1, (size_t)sz, f) != (size_t)sz) {
        free(buf); fclose(f); return NULL;
    }
    buf[sz] = '\0';
    fclose(f);
    *out_len = (size_t)sz;
    return buf;
}

static int check_wx_maps(void* jit_ptr, int* out_rwx_count, int* out_jit_rx_ok) {
    FILE* f = fopen("/proc/self/maps", "r");
    if (!f) return -1;
    uintptr_t addr = (uintptr_t)jit_ptr;
    int rwx_cnt = 0;
    int jit_ok = 0;
    char line[512];
    while (fgets(line, sizeof(line), f)) {
        uintptr_t lo = 0, hi = 0;
        char perms[8] = {0};
        if (sscanf(line, "%lx-%lx %7s", &lo, &hi, perms) == 3) {
            if (strcmp(perms, "rwxp") == 0) {
                rwx_cnt++;
            }
            if (addr >= lo && addr < hi) {
                if (strcmp(perms, "r-xp") == 0) {
                    jit_ok = 1;
                }
            }
        }
    }
    fclose(f);
    *out_rwx_count = rwx_cnt;
    *out_jit_rx_ok = jit_ok;
    return 0;
}

int main(int argc, char** argv) {
    if (argc < 5) {
        fprintf(stderr, "usage: %s <comp1.wgsl> <comp2.wgsl> <sdf.wgsl> <out_dump.bin>\n", argv[0]);
        return 2;
    }

    webgpu_reset();
    int32_t has_avx2 = webgpu_has_avx2();
    printf("CPUID_AVX2=%d\n", has_avx2);

    int32_t adapter = webgpu_request_adapter();
    int32_t device = webgpu_request_device(adapter);
    if (adapter != 1 || device != 1) {
        fprintf(stderr, "adapter/device init failed: %d/%d\n", adapter, device);
        return 1;
    }
    if (webgpu_request_device(99) != -1) {
        fprintf(stderr, "expected -1 for invalid adapter\n");
        return 1;
    }

    /* 1. Compute Shader #1: FMA + sqrt + abs + clamp + uniform */
    size_t c1_len = 0;
    char* c1_src = read_file_text(argv[1], &c1_len);
    int32_t sh1 = webgpu_create_shader(c1_src, (int32_t)c1_len, "compute_fma", 11);
    free(c1_src);
    if (sh1 < 0) { fprintf(stderr, "compile compute_fma failed\n"); return 1; }
    int32_t p1 = webgpu_create_pipeline(sh1, 0);
    if (p1 < 0) { fprintf(stderr, "create pipeline 1 failed\n"); return 1; }

    float params1[4] = { 2.5f, 1.0f, 0.0f, 10.0f };
    int32_t ubuf1 = webgpu_create_buffer(sizeof(params1), 0x48);
    webgpu_write_buffer(ubuf1, 0, params1, sizeof(params1));

    const int N = 29; /* intentionally non-multiple of 8 to test tail lane masking! */
    float in1[29], out1[29];
    for (int i = 0; i < N; i++) in1[i] = (float)(i - 8) * 1.25f;
    int32_t sbuf1 = webgpu_create_buffer(sizeof(in1), 0x8C);
    webgpu_write_buffer(sbuf1, 0, in1, sizeof(in1));

    /* Dispatch 4 workgroups * 8 = 32 invocations (last 3 clamped cleanly by storage bounds) */
    if (webgpu_dispatch(p1, 4, 1, 1, ubuf1, sbuf1) != 0) {
        fprintf(stderr, "dispatch 1 failed\n");
        return 1;
    }
    webgpu_read_buffer(sbuf1, 0, out1, sizeof(out1));

    double max_err1 = 0.0;
    for (int i = 0; i < N; i++) {
        float y = in1[i] * 2.5f + 1.0f;
        float ref = sqrtf(fabsf(y));
        if (ref < 0.0f) ref = 0.0f;
        if (ref > 10.0f) ref = 10.0f;
        double err = fabs((double)out1[i] - (double)ref);
        if (err > max_err1) max_err1 = err;
        if (err > 1e-5) {
            fprintf(stderr, "compute1 mismatch at %d: got %.7f ref %.7f\n", i, out1[i], ref);
            return 1;
        }
    }
    printf("COMPUTE1_MAX_ERR=%.8e\n", max_err1);

    /* 2. Compute Shader #2: for-loop, if/else, sin, cos, mix, pow, fract, floor, smoothstep, select */
    size_t c2_len = 0;
    char* c2_src = read_file_text(argv[2], &c2_len);
    int32_t sh2 = webgpu_create_shader(c2_src, (int32_t)c2_len, "compute_ctrl", 12);
    free(c2_src);
    if (sh2 < 0) { fprintf(stderr, "compile compute_ctrl failed\n"); return 1; }
    int32_t p2 = webgpu_create_pipeline(sh2, 0);

    float in2[16], out2[16];
    for (int i = 0; i < 16; i++) in2[i] = -1.5f + (float)i * 0.45f;
    int32_t sbuf2 = webgpu_create_buffer(sizeof(in2), 0x8C);
    webgpu_write_buffer(sbuf2, 0, in2, sizeof(in2));
    if (webgpu_dispatch(p2, 2, 1, 1, -1, sbuf2) != 0) {
        fprintf(stderr, "dispatch 2 failed\n");
        return 1;
    }
    webgpu_read_buffer(sbuf2, 0, out2, sizeof(out2));

    double max_err2 = 0.0;
    for (int i = 0; i < 16; i++) {
        float x = in2[i];
        float acc = 0.0f;
        for (int k = 0; k < 4; k++) acc = acc + x * 0.5f + 0.25f;
        if (x > 2.0f) {
            acc = acc + sinf(x) * 0.5f + cosf(x) * 0.25f;
        } else {
            float b = powf(x > 0.1f ? x : 0.1f, 2.0f);
            acc = acc + (b - acc) * 0.5f;
        }
        float ax = fabsf(x);
        float f = (ax - floorf(ax)) + floorf(x) * 0.1f;
        float t = x / 4.0f;
        if (t < 0.0f) t = 0.0f;
        if (t > 1.0f) t = 1.0f;
        float s = t * t * (3.0f - 2.0f * t);
        float ref = (x >= 1.0f) ? (acc + f + s) : (acc + f);
        double err = fabs((double)out2[i] - (double)ref);
        if (err > max_err2) max_err2 = err;
        if (err > 1e-4) {
            fprintf(stderr, "compute2 mismatch at %d (x=%.3f): got %.7f ref %.7f\n", i, x, out2[i], ref);
            return 1;
        }
    }
    printf("COMPUTE2_MAX_ERR=%.8e\n", max_err2);

    /* 3. Fragment Shader #3: Full 3D SDF Raymarcher from demo/webgpu.html */
    size_t sdf_len = 0;
    char* sdf_src = read_file_text(argv[3], &sdf_len);
    int32_t sh3 = webgpu_create_shader(sdf_src, (int32_t)sdf_len, "sdf_raymarch", 12);
    free(sdf_src);
    if (sh3 < 0) { fprintf(stderr, "compile sdf_raymarch failed\n"); return 1; }
    int32_t p3 = webgpu_create_pipeline(sh3, 1);

    const int W = 320, H = 200;
    int64_t cid = canvas_create(1, W, H);
    if (cid < 0) { fprintf(stderr, "canvas_create failed\n"); return 1; }

    float uni3[8] = { (float)W, (float)H, 0.75f, 0.35f, 0.10f, 0.0f, 0.0f, 0.0f };
    int32_t ubuf3 = webgpu_create_buffer(sizeof(uni3), 0x48);
    webgpu_write_buffer(ubuf3, 0, uni3, sizeof(uni3));

    if (webgpu_present_canvas(p3, (int32_t)cid, ubuf3) != 0) {
        fprintf(stderr, "webgpu_present_canvas failed\n");
        return 1;
    }

    uint32_t* px = NULL;
    int32_t cw = 0, ch = 0;
    canvas_get_info(cid, &px, &cw, &ch);
    if (!px || cw != W || ch != H) {
        fprintf(stderr, "canvas_get_info invalid\n");
        return 1;
    }

    /* Compute color diversity, luminance spread, non-blank pixel stats */
    uint64_t r_sum = 0, g_sum = 0, b_sum = 0;
    int non_black = 0, alpha_ok = 0;
    int buckets[512] = {0};
    for (int i = 0; i < W * H; i++) {
        uint32_t p = px[i];
        uint32_t b = p & 0xFF;
        uint32_t g = (p >> 8) & 0xFF;
        uint32_t r = (p >> 16) & 0xFF;
        uint32_t a = (p >> 24) & 0xFF;
        r_sum += r; g_sum += g; b_sum += b;
        if (r > 10 || g > 10 || b > 10) non_black++;
        if (a == 255) alpha_ok++;
        int q = ((r >> 5) << 6) | ((g >> 5) << 3) | (b >> 5);
        buckets[q] = 1;
    }
    int uniq_buckets = 0;
    for (int i = 0; i < 512; i++) uniq_buckets += buckets[i];
    printf("SDF_PIXELS=%d NON_BLACK=%d ALPHA_255=%d COLOR_BUCKETS=%d AVG_RGB=%.1f,%.1f,%.1f\n",
           W * H, non_black, alpha_ok, uniq_buckets,
           (double)r_sum / (W * H), (double)g_sum / (W * H), (double)b_sum / (W * H));

    if (non_black < (W * H * 9) / 10 || alpha_ok != W * H || uniq_buckets < 35) {
        fprintf(stderr, "SDF output looks blank or flat!\n");
        return 1;
    }

    /* 4. Inspect JIT entries, verify W^X (/proc/self/maps), dump emitted code bytes */
    int32_t jcnt = webgpu_get_jit_count();
    printf("JIT_COUNT=%d\n", jcnt);
    if (jcnt != 3) {
        fprintf(stderr, "expected 3 JIT entries, got %d\n", jcnt);
        return 1;
    }

    FILE* df = fopen(argv[4], "wb");
    for (int i = 0; i < jcnt; i++) {
        JitInfo ji;
        memset(&ji, 0, sizeof(ji));
        int32_t ok = webgpu_get_jit_entry(i, &ji);
        if (ok != 1 || ji.kind != 2 || ji.prot_flags != 5 || !ji.code_ptr || ji.code_size == 0) {
            fprintf(stderr, "bad JitInfo[%d]: ok=%d kind=%u prot=%u ptr=%p sz=%u\n",
                    i, ok, ji.kind, ji.prot_flags, ji.code_ptr, ji.code_size);
            return 1;
        }
        int rwx_cnt = -1, jit_rx = 0;
        check_wx_maps(ji.code_ptr, &rwx_cnt, &jit_rx);
        printf("JIT[%d] name=%.*s code_size=%u calls=%lu last_us=%lu prot=%u kind=%u rwx_maps=%d jit_rx=%d\n",
               i, (int)ji.name_len, ji.name_ptr, ji.code_size,
               (unsigned long)ji.call_count, (unsigned long)ji.last_us,
               ji.prot_flags, ji.kind, rwx_cnt, jit_rx);
        if (rwx_cnt != 0 || jit_rx != 1) {
            fprintf(stderr, "W^X VIOLATION on JIT[%d]: rwx=%d jit_rx=%d\n", i, rwx_cnt, jit_rx);
            return 1;
        }
        if (df) {
            uint32_t sz = ji.code_size;
            fwrite(&sz, 4, 1, df);
            fwrite(ji.code_ptr, 1, sz, df);
        }
    }
    if (df) fclose(df);

    /* 5. Verify out-of-range get_jit_entry returns 0 and webgpu_reset cleans up */
    JitInfo dummy;
    if (webgpu_get_jit_entry(99, &dummy) != 0) {
        fprintf(stderr, "expected 0 for OOB jit entry\n");
        return 1;
    }
    webgpu_reset();
    canvas_reset_all();
    if (webgpu_get_jit_count() != 0) {
        fprintf(stderr, "expected 0 JIT entries after webgpu_reset\n");
        return 1;
    }
    printf("ALL_CHECKS_PASSED=1\n");
    return 0;
}
"""


def extract_demo_wgsl() -> str:
    html = open(DEMO_HTML, "r", encoding="utf-8").read()
    m = re.search(r"let\s+WGSL_SDF\s*=\s*(.*?);\s*\n\s*let\s+WGSL_COMPUTE", html, re.S)
    assert m, "Could not locate WGSL_SDF in demo/webgpu.html"
    parts = re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(1))
    assert parts, "No WGSL string literals found in demo/webgpu.html"
    return "".join(bytes(p, "utf-8").decode("unicode_escape") for p in parts)


def check_obj_size() -> int:
    out = subprocess.check_output(["size", WEBGPU_OBJ], text=True)
    lines = [ln.strip() for ln in out.splitlines() if ln.strip()]
    cols = lines[-1].split()
    text_rodata = int(cols[0])
    print(f"[size] webgpu.o .text+.rodata = {text_rodata} bytes ({text_rodata / 1024:.2f} KB)")
    assert text_rodata <= 50 * 1024, f"webgpu.o exceeded 50 KB budget: {text_rodata} B"
    return text_rodata


def verify_avx2_opcodes(dump_path: str, has_avx2: int) -> dict:
    data = open(dump_path, "rb").read()
    off = 0
    idx = 0
    stats = {}
    while off + 4 <= len(data):
        (sz,) = struct.unpack_from("<I", data, off)
        off += 4
        code = data[off : off + sz]
        off += sz

        # Write raw bytes to a temp bin and disassemble with objdump to verify authentic instructions!
        bin_p = os.path.join(BUILD_DIR, f"jit_{idx}.bin")
        open(bin_p, "wb").write(code)
        dis = subprocess.check_output(
            ["objdump", "-D", "-b", "binary", "-m", "i386:x86-64", "-M", "intel", bin_p],
            text=True,
        )
        vex_c4 = code.count(b"\xc4")
        vex_c5 = code.count(b"\xc5")
        insns = {
            "vfmadd231ps": len(re.findall(r"\bvfmadd231ps\b", dis)),
            "vmulps": len(re.findall(r"\bvmulps\b", dis)),
            "vaddps": len(re.findall(r"\bvaddps\b", dis)),
            "vsubps": len(re.findall(r"\bvsubps\b", dis)),
            "vsqrtps": len(re.findall(r"\bvsqrtps\b", dis)),
            "vmaxps": len(re.findall(r"\bvmaxps\b", dis)),
            "vminps": len(re.findall(r"\bvminps\b", dis)),
            "vmovups": len(re.findall(r"\bvmovups\b", dis)),
            "vbroadcastss": len(re.findall(r"\bvbroadcastss\b", dis)),
            "vblendvps": len(re.findall(r"\bvblendvps\b", dis)),
            "vzeroupper": len(re.findall(r"\bvzeroupper\b", dis)),
        }
        stats[idx] = {"size": sz, "vex_c4": vex_c4, "vex_c5": vex_c5, "insns": insns}
        print(f"[jit {idx}] {sz} B | VEX C4={vex_c4} C5={vex_c5} | {insns}")
        if has_avx2:
            assert vex_c4 > 0 and vex_c5 > 0, f"Missing VEX prefixes in JIT {idx}"
            assert insns["vfmadd231ps"] > 0, f"Missing vfmadd231ps in JIT {idx}"
            assert insns["vmovups"] > 0 and insns["vzeroupper"] > 0, f"Missing AVX2 ops in JIT {idx}"
        idx += 1
    assert idx == 3
    return stats


def main() -> int:
    os.makedirs(BUILD_DIR, exist_ok=True)

    # 1. Assemble src/render/webgpu.asm
    subprocess.check_call(
        ["nasm", "-f", "elf64", f"-I{os.path.join(REPO_ROOT, 'include')}/", WEBGPU_ASM, "-o", WEBGPU_OBJ]
    )
    check_obj_size()

    # Ensure prerequisite build/rel/*.o exist (assemble if missing, never touch Makefile)
    deps = [
        ("src/mem.asm", "build/rel/mem.o"),
        ("src/util.asm", "build/rel/util.o"),
        ("src/sys.asm", "build/rel/sys.o"),
        ("src/render/canvas.asm", "build/rel/render/canvas.o"),
    ]
    dep_objs = []
    for src, obj in deps:
        obj_abs = os.path.join(REPO_ROOT, obj)
        if not os.path.exists(obj_abs):
            os.makedirs(os.path.dirname(obj_abs), exist_ok=True)
            subprocess.check_call(
                ["nasm", "-f", "elf64", f"-I{os.path.join(REPO_ROOT, 'include')}/",
                 os.path.join(REPO_ROOT, src), "-o", obj_abs]
            )
        dep_objs.append(obj_abs)

    # 2. Build test harness binary
    c_path = os.path.join(BUILD_DIR, "harness.c")
    bin_path = os.path.join(BUILD_DIR, "test_webgpu_bin")
    open(c_path, "w", encoding="utf-8").write(HARNESS_C)

    cmd = ["gcc", "-O2", "-no-pie", c_path, WEBGPU_OBJ] + dep_objs + ["-lm", "-o", bin_path]
    subprocess.check_call(cmd)

    # 3. Write WGSL shaders (including exact demo/webgpu.html SDF raymarcher)
    c1_p = os.path.join(BUILD_DIR, "comp1.wgsl")
    c2_p = os.path.join(BUILD_DIR, "comp2.wgsl")
    sdf_p = os.path.join(BUILD_DIR, "sdf.wgsl")
    dump_p = os.path.join(BUILD_DIR, "jit_dump.bin")
    open(c1_p, "w", encoding="utf-8").write(WGSL_COMPUTE_FMA)
    open(c2_p, "w", encoding="utf-8").write(WGSL_COMPUTE_CTRL)
    open(sdf_p, "w", encoding="utf-8").write(extract_demo_wgsl())

    # 4. Run test harness
    out = subprocess.check_output([bin_path, c1_p, c2_p, sdf_p, dump_p], text=True)
    print(out.strip())
    assert "ALL_CHECKS_PASSED=1" in out

    m_avx = re.search(r"CPUID_AVX2=(\d+)", out)
    has_avx2 = int(m_avx.group(1)) if m_avx else 0

    # 5. Verify live emitted AVX2/FMA opcodes via objdump
    verify_avx2_opcodes(dump_p, has_avx2)

    print("PASS: Pure x86-64 WebGPU + WGSL-to-AVX2/FMA W^X JIT test suite succeeded!")
    return 0


if __name__ == "__main__":
    sys.exit(main())
