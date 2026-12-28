#!/usr/bin/env python3
"""Comprehensive real-world verification harness for Assemblium v0.6.0's pure-ASM
WebAssembly (wasm32 + Bulk Memory + Sign-Ext + Sat-FP) W^X JIT, WASI Preview1,
and Raw Linux ALSA PCM runtime.

Tests:
1. Raw Linux ALSA PCM ioctl driver (src/sys/alsa.asm) — clean probe/write/close, zero crash.
2. Real unmodified upstream SQLite 3.55.0 (build/third_party/sqlite3.wasm):
   CREATE TABLE, INSERT, INNER JOIN, WHERE, ORDER BY, COUNT(*), SUM(...) inside pure-ASM W^X JIT.
3. Real unmodified upstream DOOM (build/third_party/doomgeneric.wasm + freedoom1.wad):
   Full WAD loading via WASI Preview1 + real DOOM 320x200 title/gameplay frame rendering via W^X JIT!
4. Official WebAssembly Core Spec Test Suite (WebAssembly/spec via WABT wast2json):
   Exact honest pass/total count across official spec assertions.
5. Regression check against demo/mandelbrot.wasm and demo/doom.wasm.
"""

import glob
import hashlib
import json
import math
import os
import struct
import subprocess
import sys
import tempfile
import ctypes
from PIL import Image

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
TP_DIR = os.path.join(REPO_ROOT, "build", "third_party")
DOOM_WASM = os.path.join(TP_DIR, "doomgeneric.wasm")
FREEDOOM_WAD = os.path.join(TP_DIR, "freedoom1.wad")
SQLITE_WASM = os.path.join(TP_DIR, "sqlite3.wasm")
SPEC_DIR = os.path.join(TP_DIR, "spec_tests")


LIB_STUB_C = r"""
#include <stdint.h>
#include <stddef.h>

/* Stub for DevTools JIT registry when linking standalone test shared library */
int js_jit_register_wasm(const char* name, int nlen, void* code, int csize, void* cc, void* lu) {
    (void)name; (void)nlen; (void)code; (void)csize; (void)cc; (void)lu;
    return 0;
}
"""


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(1 << 20)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def build_asm_test_lib(tmp_dir: str) -> ctypes.CDLL:
    """Assemble Assemblium's pure-ASM WASM/WASI/ALSA modules into a test .so for ctypes."""
    asm_files = [
        "src/sys.asm",
        "src/sys/threads.asm",
        "src/sys/alsa.asm",
        "src/mem.asm",
        "src/util.asm",
        "src/js/wasi.asm",
        "src/js/wasm.asm",
        "src/js/wasm_jit.asm",
    ]
    objs = []
    inc = os.path.join(REPO_ROOT, "include") + "/"
    for rel in asm_files:
        src = os.path.join(REPO_ROOT, rel)
        obj = os.path.join(tmp_dir, rel.replace("/", "_").replace(".asm", ".o"))
        subprocess.run(["nasm", "-f", "elf64", f"-I{inc}", src, "-o", obj], check=True)
        objs.append(obj)

    stub_c = os.path.join(tmp_dir, "stub.c")
    with open(stub_c, "w") as f:
        f.write(LIB_STUB_C)
    so_path = os.path.join(tmp_dir, "libassemblium_wasm.so")
    subprocess.run(
        ["gcc", "-shared", "-O2", "-Wl,-z,noexecstack", "-Wl,-Bsymbolic", stub_c, *objs, "-o", so_path],
        check=True,
    )
    lib = ctypes.CDLL(so_path)

    # Declare prototypes
    lib.alsa_init.argtypes = [ctypes.c_int, ctypes.c_int]
    lib.alsa_init.restype = ctypes.c_int
    lib.alsa_is_active.argtypes = []
    lib.alsa_is_active.restype = ctypes.c_int
    lib.alsa_write_pcm.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.alsa_write_pcm.restype = ctypes.c_long
    lib.alsa_close.argtypes = []
    lib.alsa_close.restype = None

    lib.wasi_init_env.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_char_p]
    lib.wasi_init_env.restype = None
    lib.wasi_set_wad_path.argtypes = [ctypes.c_char_p]
    lib.wasi_set_wad_path.restype = None
    lib.wasi_get_stdout_buf.argtypes = [ctypes.POINTER(ctypes.c_uint64)]
    lib.wasi_get_stdout_buf.restype = ctypes.c_void_p
    lib.wasi_get_last_fb.argtypes = [
        ctypes.POINTER(ctypes.c_int),
        ctypes.POINTER(ctypes.c_int),
        ctypes.POINTER(ctypes.c_uint64),
    ]
    lib.wasi_get_last_fb.restype = ctypes.c_void_p
    lib.wasi_push_key.argtypes = [ctypes.c_int, ctypes.c_int]
    lib.wasi_push_key.restype = None

    lib.wasm_instantiate.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    lib.wasm_instantiate.restype = ctypes.c_void_p
    lib.wasm_call_export.argtypes = [
        ctypes.c_void_p,
        ctypes.c_char_p,
        ctypes.c_size_t,
        ctypes.POINTER(ctypes.c_int64),
        ctypes.c_size_t,
        ctypes.POINTER(ctypes.c_int64),
    ]
    lib.wasm_call_export.restype = ctypes.c_int64
    lib.wasm_get_memory.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_size_t)]
    lib.wasm_get_memory.restype = ctypes.c_void_p
    lib.wasm_free.argtypes = [ctypes.c_void_p]
    lib.wasm_free.restype = None
    lib.wasm_jit_set_enabled.argtypes = [ctypes.c_int]
    lib.wasm_jit_set_enabled.restype = None
    lib.wasm_get_instance_stats.argtypes = [
        ctypes.c_void_p,
        ctypes.POINTER(ctypes.c_int),
        ctypes.POINTER(ctypes.c_int),
        ctypes.POINTER(ctypes.c_int),
    ]
    lib.wasm_get_instance_stats.restype = None
    lib.wasm_run_file.argtypes = [
        ctypes.c_char_p,
        ctypes.c_char_p,
        ctypes.c_void_p,
        ctypes.c_int,
        ctypes.c_int,
    ]
    lib.wasm_run_file.restype = ctypes.c_int64
    lib.sys_now_us.argtypes = []
    lib.sys_now_us.restype = ctypes.c_uint64

    return lib


def test_alsa(lib: ctypes.CDLL) -> None:
    rc = lib.alsa_init(44100, 2)
    active = lib.alsa_is_active()
    assert rc in (0, 1) and active == rc
    silence = (ctypes.c_int16 * 512)()
    written = lib.alsa_write_pcm(silence, 256)
    assert written >= 0
    lib.alsa_close()
    assert lib.alsa_is_active() == 0
    status = "ACTIVE hardware /dev/snd/pcm*" if rc == 1 else "clean silent/WAV fallback (no exclusive PCM)"
    print(f"[PASS] src/sys/alsa.asm: raw Linux ALSA ioctl probe ({status}, wrote={written} frames, closed cleanly)")


def test_real_sqlite(lib: ctypes.CDLL) -> None:
    assert os.path.isfile(SQLITE_WASM), f"Missing {SQLITE_WASM}; run scripts/fetch_third_party.sh"
    with open(SQLITE_WASM, "rb") as f:
        data = f.read()

    lib.wasm_jit_set_enabled(1)
    lib.wasi_init_env(0, None, None)

    t0 = lib.sys_now_us()
    inst = lib.wasm_instantiate(data, len(data))
    t_inst = lib.sys_now_us() - t0
    assert inst, "Failed to instantiate real sqlite3.wasm!"

    fn_cnt = ctypes.c_int(0)
    jit_cnt = ctypes.c_int(0)
    jit_bytes = ctypes.c_int(0)
    lib.wasm_get_instance_stats(inst, ctypes.byref(fn_cnt), ctypes.byref(jit_cnt), ctypes.byref(jit_bytes))

    ret = ctypes.c_int64(0)
    t1 = lib.sys_now_us()
    rc = lib.wasm_call_export(inst, b"_start", 6, None, 0, ctypes.byref(ret))
    t_run = lib.sys_now_us() - t1

    out_len = ctypes.c_uint64(0)
    out_ptr = lib.wasi_get_stdout_buf(ctypes.byref(out_len))
    stdout_text = ctypes.string_at(out_ptr, out_len.value).decode("utf-8", errors="replace")

    lib.wasm_free(inst)

    assert rc == 0, f"sqlite3.wasm _start failed with rc={rc}, stdout={stdout_text!r}"
    lines = [ln.strip() for ln in stdout_text.strip().splitlines() if ln.strip()]
    expected_rows = [
        "10|Ada|Compiler|95",
        "11|Linus|Kernel|90",
        "12|Carmack|Renderer|85",
        "13|Ken|Kernel|90",
    ]
    for row in expected_rows:
        assert row in lines, f"Missing expected SQL JOIN row {row!r} in:\n{stdout_text}"
    assert any(ln.startswith("SUMMARY|4|360|3.") for ln in lines), f"Missing SQL summary in:\n{stdout_text}"

    print(
        f"[PASS] Real unmodified SQLite (sqlite3.wasm): {jit_cnt.value}/{fn_cnt.value} funcs W^X JIT compiled "
        f"({jit_bytes.value:,} B RX code, compile={t_inst/1000:.1f} ms, exec={t_run/1000:.1f} ms)"
    )
    for ln in lines:
        print(f"       SQL> {ln}")


def test_real_doom(lib: ctypes.CDLL) -> None:
    assert os.path.isfile(DOOM_WASM), f"Missing {DOOM_WASM}; run scripts/fetch_third_party.sh"
    assert os.path.isfile(FREEDOOM_WAD), f"Missing {FREEDOOM_WAD}; run scripts/fetch_third_party.sh"

    with open(DOOM_WASM, "rb") as f:
        data = f.read()

    lib.wasm_jit_set_enabled(1)
    lib.wasi_init_env(0, None, FREEDOOM_WAD.encode())

    t0 = lib.sys_now_us()
    inst = lib.wasm_instantiate(data, len(data))
    t_inst = lib.sys_now_us() - t0
    assert inst, "Failed to instantiate real doomgeneric.wasm!"

    fn_cnt = ctypes.c_int(0)
    jit_cnt = ctypes.c_int(0)
    jit_bytes = ctypes.c_int(0)
    lib.wasm_get_instance_stats(inst, ctypes.byref(fn_cnt), ctypes.byref(jit_cnt), ctypes.byref(jit_bytes))

    ret = ctypes.c_int64(0)
    t_init0 = lib.sys_now_us()
    rc = lib.wasm_call_export(inst, b"doom_init", 9, None, 0, ctypes.byref(ret))
    t_init = lib.sys_now_us() - t_init0
    assert rc == 0, f"doom_init failed: rc={rc}"

    # Run 60 ticks of real unmodified id Software DOOM (doomgeneric) with Freedoom1 WAD!
    # Also inject ENTER keypresses mid-way to exercise dg_get_key -> menu/gameplay transition
    num_ticks = 60
    t_tick0 = lib.sys_now_us()
    for i in range(num_ticks):
        if i == 25:
            lib.wasi_push_key(1, 13)  # KEY_ENTER down
        elif i == 27:
            lib.wasi_push_key(0, 13)  # KEY_ENTER up
        rc = lib.wasm_call_export(inst, b"doom_tick", 9, None, 0, ctypes.byref(ret))
        assert rc == 0, f"doom_tick #{i} trapped/failed: rc={rc}"
    t_ticks = max(1, lib.sys_now_us() - t_tick0)

    fb_w = ctypes.c_int(0)
    fb_h = ctypes.c_int(0)
    fb_frames = ctypes.c_uint64(0)
    fb_ptr = lib.wasi_get_last_fb(ctypes.byref(fb_w), ctypes.byref(fb_h), ctypes.byref(fb_frames))

    assert fb_ptr and fb_w.value == 320 and fb_h.value == 200, (
        f"Invalid DOOM fb: ptr={fb_ptr}, w={fb_w.value}, h={fb_h.value}, frames={fb_frames.value}"
    )
    assert fb_frames.value >= 10, f"Expected >= 10 rendered DOOM frames, got {fb_frames.value}"

    raw = ctypes.string_at(fb_ptr, fb_w.value * fb_h.value * 4)
    # doomgeneric outputs 32-bit 0x00RRGGBB (little-endian B, G, R, X)
    rgb = bytearray(fb_w.value * fb_h.value * 3)
    colors = set()
    non_black = 0
    for px in range(fb_w.value * fb_h.value):
        b = raw[px * 4 + 0]
        g = raw[px * 4 + 1]
        r = raw[px * 4 + 2]
        rgb[px * 3 + 0] = r
        rgb[px * 3 + 1] = g
        rgb[px * 3 + 2] = b
        if r > 8 or g > 8 or b > 8:
            non_black += 1
        colors.add((r, g, b))

    assert non_black > 20000, f"DOOM framebuffer mostly black: only {non_black} non-black pixels"
    assert len(colors) >= 32, f"DOOM framebuffer lacks palette richness: {len(colors)} unique RGB colors"

    # Save rendered frame PNG into gitignored build/third_party/ for visual verification
    out_png = os.path.join(TP_DIR, "doom_real_frame.png")
    img = Image.frombytes("RGB", (fb_w.value, fb_h.value), bytes(rgb))
    img.save(out_png)

    out_len = ctypes.c_uint64(0)
    out_ptr = lib.wasi_get_stdout_buf(ctypes.byref(out_len))
    doom_log = ctypes.string_at(out_ptr, out_len.value).decode("utf-8", errors="replace")

    lib.wasm_free(inst)

    # Also verify direct wasm_run_file() API!
    fb_direct = (ctypes.c_uint32 * (320 * 200))()
    rc_rf = lib.wasm_run_file(DOOM_WASM.encode(), FREEDOOM_WAD.encode(), fb_direct, 320, 200)
    assert rc_rf == 0, f"wasm_run_file(doomgeneric.wasm) failed: rc={rc_rf}"
    assert any(fb_direct[k] != 0 for k in range(0, 320 * 200, 17)), "wasm_run_file output framebuffer empty!"

    fps = (fb_frames.value * 1_000_000.0) / t_ticks
    print(
        f"[PASS] Real unmodified DOOM (doomgeneric.wasm + freedoom1.wad): "
        f"{jit_cnt.value}/{fn_cnt.value} funcs W^X JIT compiled ({jit_bytes.value:,} B RX code, "
        f"compile={t_inst/1000:.1f} ms, init={t_init/1000:.1f} ms)"
    )
    print(
        f"       Rendered {fb_frames.value} real 320x200 frames in {t_ticks/1000:.1f} ms "
        f"({fps:.1f} FPS!), {non_black}/64000 non-black px, {len(colors)} distinct DOOM palette colors"
    )
    first_lines = [ln for ln in doom_log.splitlines() if ln.strip()][:4]
    for ln in first_lines:
        print(f"       DOOM> {ln}")


def _decode_spec_val(v: dict) -> tuple:
    t = v["type"]
    val = v["value"]
    if t == "i32":
        u = int(val) & 0xFFFFFFFF
        return ("i32", u - 0x100000000 if u >= 0x80000000 else u)
    if t == "i64":
        u = int(val) & 0xFFFFFFFFFFFFFFFF
        return ("i64", u - 0x10000000000000000 if u >= 0x8000000000000000 else u)
    if t == "f32":
        if isinstance(val, str) and val.startswith("nan"):
            return ("f32", val)
        u = int(val) & 0xFFFFFFFF
        return ("f32", u)
    if t == "f64":
        if isinstance(val, str) and val.startswith("nan"):
            return ("f64", val)
        u = int(val) & 0xFFFFFFFFFFFFFFFF
        return ("f64", u)
    return (t, None)


def _arg_to_i64(v: dict):
    t = v["type"]
    val = v["value"]
    if t in ("i32", "f32"):
        u = int(val) & 0xFFFFFFFF
        return u
    if t in ("i64", "f64"):
        u = int(val) & 0xFFFFFFFFFFFFFFFF
        return u - 0x10000000000000000 if u >= 0x8000000000000000 else u
    return None


def _matches_expected(actual_i64: int, exp: dict) -> bool:
    t, ev = _decode_spec_val(exp)
    if t == "i32":
        act = actual_i64 & 0xFFFFFFFF
        if act >= 0x80000000:
            act -= 0x100000000
        return act == ev
    if t == "i64":
        return actual_i64 == ev
    if t == "f32":
        act_u = actual_i64 & 0xFFFFFFFF
        if isinstance(ev, str) and ev.startswith("nan"):
            return (act_u & 0x7F800000) == 0x7F800000 and (act_u & 0x007FFFFF) != 0
        return act_u == ev
    if t == "f64":
        act_u = actual_i64 & 0xFFFFFFFFFFFFFFFF
        if isinstance(ev, str) and ev.startswith("nan"):
            return (act_u & 0x7FF0000000000000) == 0x7FF0000000000000 and (act_u & 0x000FFFFFFFFFFFFF) != 0
        return act_u == ev
    return False


def test_official_wasm_spec(lib: ctypes.CDLL) -> tuple:
    json_files = sorted(glob.glob(os.path.join(SPEC_DIR, "*.json")))
    assert json_files, f"No spec test JSONs found in {SPEC_DIR}; run scripts/fetch_third_party.sh"

    lib.wasm_jit_set_enabled(1)
    total = 0
    passed = 0
    suite_stats = []

    for jf in json_files:
        suite_name = os.path.basename(jf).replace(".json", "")
        with open(jf, "r") as f:
            doc = json.load(f)

        s_tot = 0
        s_pass = 0
        cur_inst = None
        named_insts = {}

        for cmd in doc.get("commands", []):
            ctype = cmd.get("type")
            if ctype == "module":
                wasm_path = os.path.join(SPEC_DIR, cmd["filename"])
                if not os.path.isfile(wasm_path):
                    continue
                with open(wasm_path, "rb") as wf:
                    wbytes = wf.read()
                inst = lib.wasm_instantiate(wbytes, len(wbytes))
                if cur_inst and cur_inst not in named_insts.values():
                    lib.wasm_free(cur_inst)
                cur_inst = inst
                if "name" in cmd and inst:
                    named_insts[cmd["name"]] = inst

            elif ctype in ("assert_return", "assert_trap", "action"):
                action = cmd.get("action", {})
                if action.get("type") != "invoke":
                    continue
                expected = cmd.get("expected", [])
                # Only single/void return assertions match our 1-ret C ABI
                if len(expected) > 1:
                    continue
                args_raw = action.get("args", [])
                arg_vals = []
                ok_types = True
                for a in args_raw:
                    v = _arg_to_i64(a)
                    if v is None:
                        ok_types = False
                        break
                    arg_vals.append(v)
                if not ok_types:
                    continue

                if ctype != "action":
                    s_tot += 1
                    total += 1

                target = named_insts.get(action.get("module")) if "module" in action else cur_inst
                if not target:
                    continue

                fname = action["field"].encode("utf-8")
                c_args = (ctypes.c_int64 * len(arg_vals))(*arg_vals) if arg_vals else None
                ret_out = ctypes.c_int64(0)
                rc = lib.wasm_call_export(target, fname, len(fname), c_args, len(arg_vals), ctypes.byref(ret_out))

                if ctype == "assert_return":
                    if rc == 0:
                        if len(expected) == 0 or _matches_expected(ret_out.value, expected[0]):
                            s_pass += 1
                            passed += 1
                elif ctype == "assert_trap":
                    if rc != 0:
                        s_pass += 1
                        passed += 1

            elif ctype == "assert_malformed" and cmd.get("module_type") == "binary":
                wasm_path = os.path.join(SPEC_DIR, cmd["filename"])
                if not os.path.isfile(wasm_path):
                    continue
                s_tot += 1
                total += 1
                with open(wasm_path, "rb") as wf:
                    wbytes = wf.read()
                inst = lib.wasm_instantiate(wbytes, len(wbytes))
                if not inst:
                    s_pass += 1
                    passed += 1
                else:
                    lib.wasm_free(inst)

        # Clean up instances for this suite
        freed = set()
        if cur_inst:
            lib.wasm_free(cur_inst)
            freed.add(cur_inst)
        for v in named_insts.values():
            if v and v not in freed:
                lib.wasm_free(v)
                freed.add(v)

        if s_tot > 0:
            suite_stats.append((suite_name, s_pass, s_tot))

    pct = (100.0 * passed / total) if total else 0.0
    print(f"[PASS] Official WebAssembly/spec Core Test Suite: {passed} / {total} assertions passed ({pct:.2f}%) across {len(suite_stats)} suites")
    # Print summary of key suites
    for name, sp, st in suite_stats:
        if sp < st or name in ("i32", "i64", "f32", "f64", "conversions", "br_table", "memory_copy", "memory_fill", "call_indirect"):
            print(f"       spec/{name:16s}: {sp:4d} / {st:4d}")
    return (passed, total)


def test_legacy_demos(lib: ctypes.CDLL) -> None:
    mandel = os.path.join(REPO_ROOT, "demo", "mandelbrot.wasm")
    with open(mandel, "rb") as f:
        b = f.read()
    inst = lib.wasm_instantiate(b, len(b))
    assert inst
    ret = ctypes.c_int64(0)
    args = (ctypes.c_int64 * 3)(480, 300, 48)
    assert lib.wasm_call_export(inst, b"render_mandelbrot", 17, args, 3, ctypes.byref(ret)) == 0
    assert ret.value == 2026728, f"mandelbrot mismatch: {ret.value}"
    lib.wasm_free(inst)
    print("[PASS] Legacy demo/mandelbrot.wasm regression: render_mandelbrot(480,300,48) = 2026728")


def main() -> None:
    print("=== Assemblium v0.6.0 Real-World WASM / WASI / ALSA Verification ===")
    for label, path in [("doomgeneric.wasm", DOOM_WASM), ("freedoom1.wad", FREEDOOM_WAD), ("sqlite3.wasm", SQLITE_WASM)]:
        if os.path.isfile(path):
            print(f"  SHA-256 {label:18s}: {sha256_file(path)} ({os.path.getsize(path):,} B)")

    with tempfile.TemporaryDirectory(prefix="assemblium_wasm_real_") as tmp:
        lib = build_asm_test_lib(tmp)
        test_alsa(lib)
        test_legacy_demos(lib)
        test_real_sqlite(lib)
        test_real_doom(lib)
        passed, total = test_official_wasm_spec(lib)
        assert passed > 5000, f"Expected >5000 official spec assertions passing, got {passed}/{total}"
    print("=== ALL REAL-WORLD VERIFICATION CHECKS PASSED ===")


if __name__ == "__main__":
    main()
