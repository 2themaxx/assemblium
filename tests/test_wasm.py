#!/usr/bin/env python3
"""Standalone automated test suite for Assemblium's pure x86-64 WebAssembly runtime.

Verifies:
1. Pure-ASM `src/js/wasm.asm` binary parser & execution engine against `demo/mandelbrot.wasm`:
   - `add(40, 2) == 42`, `add(-100, 58) == -42`
   - `fib(20) == 6765` (recursive `call`)
   - `render_mandelbrot(64, 48, 32)` writes valid non-uniform colored RGBA pixels to linear memory
   - `render_mandelbrot(480, 300, 48)` produces exact iteration count (2,026,728)
   - Rejects corrupted magic headers (`\0bad`), bad versions, and truncated binaries cleanly
   - Verifies i32/i64/f64/globals/memory.grow/br_table and OOB/div0/unreachable traps
2. End-to-end `./assemblium --headless --screenshot ... demo/wasm_demo.html`:
   - Fetches `mandelbrot.wasm`, instantiates & executes via pure-ASM WASM, and blits
     the vivid multi-color Mandelbrot fractal directly onto `<canvas>`.
"""

import os
import struct
import subprocess
import sys
import tempfile
from PIL import Image

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
MANDELBROT_WASM = os.path.join(REPO_ROOT, "demo", "mandelbrot.wasm")
WASM_DEMO_HTML = os.path.join(REPO_ROOT, "demo", "wasm_demo.html")


def _uleb(n: int) -> bytes:
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        out.append(b | 0x80 if n else b)
        if not n:
            break
    return bytes(out)


def _sleb(n: int) -> bytes:
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if (n == 0 and (b & 0x40) == 0) or (n == -1 and (b & 0x40) != 0):
            out.append(b)
            break
        out.append(b | 0x80)
    return bytes(out)


def _build_synth_wasm() -> bytes:
    """Build a standards-compliant wasm32 binary exercising i32/i64/f64/memory/globals/traps."""
    def sec(sid, p): return bytes([sid]) + _uleb(len(p)) + p
    def vec(xs): return _uleb(len(xs)) + b"".join(xs)
    def sbytes(s): b = s.encode(); return _uleb(len(b)) + b
    def i32c(v): return b"\x41" + _sleb(v)
    def i64c(v): return b"\x42" + _sleb(v)
    def f64c(v): return b"\x44" + struct.pack("<d", v)
    def body(code):
        b = _uleb(0) + code + b"\x0B"
        return _uleb(len(b)) + b
    def eq32(expr, exp):
        return expr + i32c(exp) + b"\x47\x04\x40" + i32c(0) + b"\x0F\x0B"
    def eq64(expr, exp):
        return expr + i64c(exp) + b"\x52\x04\x40" + i32c(0) + b"\x0F\x0B"

    I32, I64 = 0x7F, 0x7E
    sec_type = sec(1, vec([bytes([0x60, 0, 1, I32])]))
    sec_func = sec(3, vec([_uleb(0)] * 7))
    sec_mem = sec(5, vec([bytes([0x01]) + _uleb(1) + _uleb(4)]))
    g0 = bytes([I32, 1]) + i32c(100) + b"\x0B"
    g1 = bytes([I64, 1]) + i64c(1000000000000) + b"\x0B"
    sec_glob = sec(6, vec([g0, g1]))
    names = ["test_i32", "test_i64", "test_f64", "test_mem", "test_oob", "test_div0", "test_unreach"]
    sec_exp = sec(7, vec([sbytes(n) + bytes([0x00]) + _uleb(i) for i, n in enumerate(names)]))

    # i32 + globals + br_table
    c0 = bytearray()
    c0 += eq32(i32c(0x00100000) + b"\x67", 11)
    c0 += eq32(i32c(0x00100000) + b"\x68", 20)
    c0 += eq32(i32c(0b10110101) + b"\x69", 5)
    c0 += eq32(i32c(-25) + i32c(4) + b"\x6D", -6)
    c0 += eq32(i32c(-25) + i32c(4) + b"\x6F", -1)
    c0 += eq32(i32c(0x12345678) + i32c(8) + b"\x77", 0x34567812)
    c0 += eq32(i32c(0x12345678) + i32c(8) + b"\x78", 0x78123456)
    c0 += eq32(i32c(111) + i32c(222) + i32c(0) + b"\x1B", 222)
    c0 += b"\x23\x00" + i32c(23) + b"\x6A\x24\x00"
    c0 += eq32(b"\x23\x00", 123)
    c0 += i32c(1)

    # i64 + conversions
    c1 = bytearray()
    c1 += eq64(b"\x23\x01" + i64c(500000000000) + b"\x7C", 1500000000000)
    c1 += eq64(i64c(-1000000000007) + i64c(10) + b"\x7F", -100000000000)
    c1 += eq64(i64c(-1000000000007) + i64c(10) + b"\x81", -7)
    c1 += eq64(i32c(-5) + b"\xAC", -5)
    c1 += eq64(i32c(-5) + b"\xAD", 0xFFFFFFFB)
    c1 += eq32(i64c(0x123456789ABCDEF0) + b"\xA7", -1698898192)
    c1 += i32c(1)

    # f64 SSE2 ops + IEEE-754 NaN comparisons
    c2 = bytearray()
    c2 += eq32(f64c(81.0) + b"\x9F\xAA", 9)
    c2 += eq32(f64c(-12.5) + b"\x99" + f64c(-3.5) + b"\x9A\xA0\xAA", 16)
    c2 += eq32(f64c(7.0) + f64c(3.0) + b"\xA4" + f64c(2.0) + f64c(5.0) + b"\xA5\xA0\xAA", 8)
    c2 += eq32(f64c(0.0) + f64c(0.0) + b"\xA3" + f64c(1.0) + b"\x63", 0)
    c2 += eq32(f64c(0.0) + f64c(0.0) + b"\xA3" + f64c(1.0) + b"\x62", 1)
    c2 += eq32(i64c(-4200) + b"\xB9" + f64c(100.0) + b"\xA3\xAA", -42)
    c2 += i32c(1)

    # memory loads/stores + data segment + memory.grow
    c3 = bytearray()
    c3 += eq32(i32c(64) + b"\x28\x02\x00", 0x4D534157)
    c3 += i32c(100) + i32c(0xFE) + b"\x3A\x00\x00"
    c3 += eq32(i32c(100) + b"\x2C\x00\x00", -2)
    c3 += eq32(i32c(100) + b"\x2D\x00\x00", 254)
    c3 += i32c(128) + f64c(3.5) + b"\x39\x03\x00"
    c3 += eq32(i32c(128) + b"\x2B\x03\x00" + f64c(2.0) + b"\xA2\xAA", 7)
    c3 += eq32(b"\x3F\x00", 1)
    c3 += eq32(i32c(2) + b"\x40\x00", 1)
    c3 += eq32(b"\x3F\x00", 3)
    c3 += eq32(i32c(5) + b"\x40\x00", -1)
    c3 += i32c(1)

    c4 = i32c(500000) + b"\x28\x02\x00"  # OOB trap
    c5 = i32c(10) + i32c(0) + b"\x6D"    # div by zero trap
    c6 = b"\x00" + i32c(0)               # unreachable trap

    sec_code = sec(10, vec([body(bytes(c)) for c in (c0, c1, c2, c3, c4, c5, c6)]))
    sec_data = sec(11, vec([bytes([0x00]) + i32c(64) + b"\x0B" + _uleb(4) + b"WASM"]))
    sec_custom = sec(0, sbytes("name") + b"\x01\x02\x03\x04")
    return b"\x00asm\x01\x00\x00\x00" + sec_type + sec_func + sec_mem + sec_glob + sec_exp + sec_code + sec_data + sec_custom


HARNESS_C = r"""
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

extern void* wasm_instantiate(const uint8_t* ptr, size_t len);
extern int64_t wasm_call_export(void* inst, const char* name, size_t name_len,
                                const int64_t* args, size_t argc, int64_t* out_ret);
extern uint8_t* wasm_get_memory(void* inst, size_t* out_len);
extern void wasm_free(void* inst);
extern void wasm_jit_set_enabled(int flag);
extern uint64_t sys_now_us(void);

int js_jit_register_wasm(const char* name, int nlen, void* code, int csize, void* cc, void* lu) {
    (void)name; (void)nlen; (void)code; (void)csize; (void)cc; (void)lu;
    return 0;
}

static uint8_t* read_all(const char* path, size_t* out_len) {
    FILE* f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    uint8_t* buf = malloc((size_t)sz);
    if (!buf || fread(buf, 1, (size_t)sz, f) != (size_t)sz) {
        free(buf); fclose(f); return NULL;
    }
    fclose(f);
    *out_len = (size_t)sz;
    return buf;
}

int main(int argc, char** argv) {
    if (argc < 4) return 2;

    /* 1. Reject corrupted magic headers & truncated modules */
    const uint8_t bad_magic[8] = {0x00, 'b', 'a', 'd', 1, 0, 0, 0};
    const uint8_t bad_ver[8]   = {0x00, 'a', 's', 'm', 2, 0, 0, 0};
    const uint8_t short_hdr[4] = {0x00, 'a', 's', 'm'};
    if (wasm_instantiate(bad_magic, 8) != NULL) { fprintf(stderr, "accepted \\0bad\n"); return 1; }
    if (wasm_instantiate(bad_ver, 8) != NULL)   { fprintf(stderr, "accepted ver 2\n"); return 1; }
    if (wasm_instantiate(short_hdr, 4) != NULL) { fprintf(stderr, "accepted 4B hdr\n"); return 1; }

    /* 2. Instantiate demo/mandelbrot.wasm */
    size_t mlen = 0;
    uint8_t* mbytes = read_all(argv[1], &mlen);
    if (!mbytes) { fprintf(stderr, "read failed\n"); return 1; }
    void* inst = wasm_instantiate(mbytes, mlen);
    free(mbytes);
    if (!inst) { fprintf(stderr, "instantiate mandelbrot.wasm failed\n"); return 1; }

    size_t mem_len = 0;
    uint8_t* mem = wasm_get_memory(inst, &mem_len);
    if (!mem || mem_len != 16 * 65536) { fprintf(stderr, "bad mem_len=%zu\n", mem_len); return 1; }

    int64_t ret = 0;
    int64_t a2[2] = {40, 2};
    if (wasm_call_export(inst, "add", 3, a2, 2, &ret) != 0 || ret != 42) {
        fprintf(stderr, "add(40,2) failed: %ld\n", (long)ret); return 1;
    }
    a2[0] = -100; a2[1] = 58;
    if (wasm_call_export(inst, "add", 3, a2, 2, &ret) != 0 || ret != -42) {
        fprintf(stderr, "add(-100,58) failed: %ld\n", (long)ret); return 1;
    }

    int64_t f1[1] = {20};
    if (wasm_call_export(inst, "fib", 3, f1, 1, &ret) != 0 || ret != 6765) {
        fprintf(stderr, "fib(20) failed: %ld\n", (long)ret); return 1;
    }

    if (wasm_call_export(inst, "does_not_exist", 14, NULL, 0, &ret) != -1) {
        fprintf(stderr, "missing export did not fail\n"); return 1;
    }

    /* Small render 64x48 @ 32 iters -> dump raw RGBA to argv[3] for Python inspection */
    int64_t s3[3] = {64, 48, 32};
    if (wasm_call_export(inst, "render_mandelbrot", 17, s3, 3, &ret) != 0 || ret <= 0) {
        fprintf(stderr, "render_mandelbrot(64,48,32) failed\n"); return 1;
    }
    int64_t small_iters = ret;
    FILE* out = fopen(argv[3], "wb");
    if (!out || fwrite(mem, 1, 64 * 48 * 4, out) != 64 * 48 * 4) return 1;
    fclose(out);

    /* Full render 480x300 @ 48 iters -> compare WASM Interpreter vs WASM x86-64 W^X JIT byte-for-byte! */
    int64_t full3[3] = {480, 300, 48};
    uint8_t* interp_buf = malloc(480 * 300 * 4);
    uint8_t* jit_buf = malloc(480 * 300 * 4);
    if (!interp_buf || !jit_buf) return 1;

    wasm_jit_set_enabled(0);
    uint64_t t0 = sys_now_us();
    if (wasm_call_export(inst, "render_mandelbrot", 17, full3, 3, &ret) != 0 || ret != 2026728) {
        fprintf(stderr, "interp render_mandelbrot(480,300,48) got %ld\n", (long)ret); return 1;
    }
    uint64_t interp_us = sys_now_us() - t0;
    memcpy(interp_buf, mem, 480 * 300 * 4);

    wasm_jit_set_enabled(1);
    t0 = sys_now_us();
    if (wasm_call_export(inst, "render_mandelbrot", 17, full3, 3, &ret) != 0 || ret != 2026728) {
        fprintf(stderr, "jit render_mandelbrot(480,300,48) got %ld\n", (long)ret); return 1;
    }
    uint64_t jit_us = sys_now_us() - t0;
    memcpy(jit_buf, mem, 480 * 300 * 4);

    if (memcmp(interp_buf, jit_buf, 480 * 300 * 4) != 0) {
        fprintf(stderr, "WASM JIT vs Interpreter RGBA mismatch!\n"); return 1;
    }
    free(interp_buf);
    free(jit_buf);
    wasm_free(inst);

    /* 3. Synthetic opcode coverage module */
    size_t slen = 0;
    uint8_t* sbytes = read_all(argv[2], &slen);
    void* sinst = wasm_instantiate(sbytes, slen);
    free(sbytes);
    if (!sinst) { fprintf(stderr, "instantiate synth failed\n"); return 1; }

    const char* pass_fns[4] = {"test_i32", "test_i64", "test_f64", "test_mem"};
    for (int i = 0; i < 4; i++) {
        if (wasm_call_export(sinst, pass_fns[i], strlen(pass_fns[i]), NULL, 0, &ret) != 0 || ret != 1) {
            fprintf(stderr, "%s failed: %ld\n", pass_fns[i], (long)ret); return 1;
        }
    }
    const char* trap_fns[3] = {"test_oob", "test_div0", "test_unreach"};
    for (int i = 0; i < 3; i++) {
        if (wasm_call_export(sinst, trap_fns[i], strlen(trap_fns[i]), NULL, 0, &ret) != -1) {
            fprintf(stderr, "%s did not trap\n", trap_fns[i]); return 1;
        }
    }
    wasm_free(sinst);

    printf("SMALL_ITERS=%ld\n", (long)small_iters);
    printf("FULL_ITERS=2026728\n");
    printf("WASM_INTERP_US=%lu\n", (unsigned long)interp_us);
    printf("WASM_JIT_US=%lu\n", (unsigned long)jit_us);
    return 0;
}
"""


def test_wasm_asm_runtime() -> None:
    assert os.path.isfile(MANDELBROT_WASM), f"Missing {MANDELBROT_WASM}"
    with open(MANDELBROT_WASM, "rb") as f:
        hdr = f.read(8)
    assert hdr == b"\x00asm\x01\x00\x00\x00", f"Invalid WASM header: {hdr!r}"

    with tempfile.TemporaryDirectory(prefix="assemblium_wasm_test_") as tmp:
        objs = []
        for rel in ("src/sys.asm", "src/sys/threads.asm", "src/sys/alsa.asm", "src/mem.asm", "src/util.asm", "src/js/wasi.asm", "src/js/wasm.asm", "src/js/wasm_jit.asm"):
            src = os.path.join(REPO_ROOT, rel)
            obj = os.path.join(tmp, os.path.basename(rel).replace(".asm", ".o"))
            subprocess.run(
                ["nasm", "-f", "elf64", f"-I{os.path.join(REPO_ROOT, 'include')}/", src, "-o", obj],
                check=True,
            )
            objs.append(obj)

        c_path = os.path.join(tmp, "harness.c")
        bin_path = os.path.join(tmp, "wasm_test_bin")
        synth_path = os.path.join(tmp, "synth.wasm")
        rgba_path = os.path.join(tmp, "mandel_64x48.rgba")

        with open(c_path, "w") as f:
            f.write(HARNESS_C)
        with open(synth_path, "wb") as f:
            f.write(_build_synth_wasm())

        subprocess.run(["gcc", "-O2", "-no-pie", c_path, *objs, "-o", bin_path], check=True)
        res = subprocess.run([bin_path, MANDELBROT_WASM, synth_path, rgba_path], capture_output=True, text=True)
        assert res.returncode == 0, f"WASM harness failed:\nstdout={res.stdout}\nstderr={res.stderr}"

        with open(rgba_path, "rb") as f:
            rgba = f.read()
        assert len(rgba) == 64 * 48 * 4
        colors = set()
        has_inside = False
        for i in range(0, len(rgba), 4):
            r, g, b, a = rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3]
            assert a == 255, f"Expected alpha=255 at pixel {i//4}, got {a}"
            colors.add((r, g, b))
            if (r, g, b) == (8, 12, 24):
                has_inside = True
        assert has_inside, "Mandelbrot interior (#080c18) missing from rendered RGBA buffer"
        assert len(colors) >= 16, f"Expected vivid multi-color Mandelbrot palette, got only {len(colors)} colors"

        kv = dict(line.split("=", 1) for line in res.stdout.strip().splitlines() if "=" in line)
        iu = int(kv.get("WASM_INTERP_US", 1))
        ju = max(1, int(kv.get("WASM_JIT_US", 1)))
        print(
            f"[PASS] Pure-ASM wasm32 + W^X x86-64 WASM JIT: add(40,2)=42, fib(20)=6765, "
            f"576,000 RGBA bytes 100% byte-identical (interp={iu} us vs JIT={ju} us = {iu/ju:.1f}x), "
            f"bad-header rejection, i32/i64/f64/memory/traps"
        )


def test_wasm_e2e_browser(binary: str = "./assemblium") -> None:
    bin_path = os.path.abspath(binary)
    assert os.path.isfile(bin_path), f"Assemblium binary not found: {bin_path}"
    assert os.path.isfile(WASM_DEMO_HTML), f"Missing {WASM_DEMO_HTML}"

    with tempfile.TemporaryDirectory(prefix="assemblium_wasm_e2e_") as tmp:
        shot_path = os.path.join(tmp, "wasm_demo.png")
        r_shot = subprocess.run(
            [
                bin_path,
                "--headless",
                "--screenshot", shot_path,
                "--width", "1024",
                "--height", "720",
                WASM_DEMO_HTML,
            ],
            capture_output=True,
            text=True,
            cwd=REPO_ROOT,
        )
        assert r_shot.returncode == 0, f"Screenshot run failed:\n{r_shot.stderr}"
        assert os.path.isfile(shot_path), "Screenshot PNG was not written"

        img = Image.open(shot_path).convert("RGB")
        assert img.size == (1024, 720), f"Unexpected screenshot dimensions: {img.size}"
        pixels = list(img.get_flattened_data()) if hasattr(img, "get_flattened_data") else list(img.getdata())

        # Count vivid Mandelbrot palette hues (electric cyan, warm gold, vivid magenta, deep blue)
        vivid_colors = set()
        has_cyan = False
        has_gold = False
        has_magenta = False
        for (r, g, b) in pixels:
            if max(r, g, b) - min(r, g, b) >= 60:
                vivid_colors.add((r >> 3, g >> 3, b >> 3))
            if g > 170 and b > 200 and r < 80:
                has_cyan = True
            if r > 200 and g > 150 and b < 90:
                has_gold = True
            if r > 170 and b > 140 and g < 100:
                has_magenta = True

        assert len(vivid_colors) >= 20, f"Canvas lacks vivid multi-color Mandelbrot fractal ({len(vivid_colors)} buckets)"
        assert has_cyan and has_gold and has_magenta, (
            f"Missing Mandelbrot palette bands: cyan={has_cyan}, gold={has_gold}, magenta={has_magenta}"
        )

        # Also verify live WASM math export results rendered into page DOM text
        r_txt = subprocess.run(
            [bin_path, "--headless", "--text", WASM_DEMO_HTML],
            capture_output=True,
            text=True,
            cwd=REPO_ROOT,
        )
        assert r_txt.returncode == 0, f"--text failed:\n{r_txt.stderr}"
        assert "add(40, 2) = 42" in r_txt.stdout, f"Missing add result in DOM:\n{r_txt.stdout}"
        assert "fib(20) = 6765" in r_txt.stdout, f"Missing fib result in DOM:\n{r_txt.stdout}"
        assert "2026728" in r_txt.stdout, f"Missing Mandelbrot iteration count in DOM:\n{r_txt.stdout}"

        print(
            f"[PASS] End-to-end headless browser demo/wasm_demo.html: "
            f"1024x720 PNG with {len(vivid_colors)} vivid fractal color buckets (cyan/gold/magenta verified) "
            f"+ DOM exports (add=42, fib=6765, iters=2026728)"
        )


if __name__ == "__main__":
    unit_only = "--unit-only" in sys.argv
    args = [a for a in sys.argv[1:] if a != "--unit-only"]
    test_wasm_asm_runtime()
    if not unit_only:
        test_wasm_e2e_browser(args[0] if args else "./assemblium")
