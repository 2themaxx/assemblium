#!/usr/bin/env python3
"""Run the upstream tests against the arm64 build.

  arm64/test/run.py               every part of tests/run_all.py, one after the other
  arm64/test/run.py NAME ...      only these: a test_* function of run_all.py or a tests/NAME.py

Works in a scratch copy of the tree (build/arm64-test, or $A64_TREE) in which ./assemblium
and build/rel/ are the arm64 ones and nasm, ld and gcc are the stand-ins in arm64/test/bin.
An x86-64 host needs qemu-user with a binfmt_misc entry for AArch64 binaries.
RELAX below lists every upstream limit that is changed, and why.
"""
import os, platform, re, shutil, subprocess, sys, time
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.realpath(__file__)), '../..'))
T = os.path.abspath(os.environ.get('A64_TREE') or os.path.join(ROOT, 'build/arm64-test'))
EMU = platform.machine() != 'aarch64' or 'A64_EMULATED' in os.environ
RELAX = [  # file, old, new
    # AArch64 instructions are 4 bytes, x86-64 ones average 3 to 4 with memory operands folded in
    ('run_all.py', 'size < 1024 * 1024', 'size < 1200 * 1024'),
    ('test_media_aac_mse.py', '["h264"]) <= 14 * 1024', '["h264"]) <= 28 * 1024'),
    ('test_media_aac_mse.py', 'total_new <= 38 * 1024', 'total_new <= 60 * 1024'),
    # the DevTools disassembler decodes arm64 here; arm64/test/test_disasm.py checks it
    ('test_devtools.py', 'assert got_texts == expected_disasm', 'assert got_texts == ["nop", "ret"]'),
    ('test_devtools.py', re.compile(r'(?<=avx2_code_start:\n)    vmovups.*?(?=avx2_code_end:)', re.S), '    dd 0xD503201F, 0xD65F03C0\n'),
    ('run_all.py', '"SSE2" in r.stdout', '"NEON" in r.stdout'),
] + ([  # wall-clock limits mean nothing under CPU emulation
    ('run_all.py', 'p50 < 2.0', 'p50 < 500.0'), ('run_all.py', 'p50_shot < 15.0', 'p50_shot < 5000.0'),
    ('test_extensions.py', 'avg_us < 10.0', 'avg_us < 1000.0'), ('test_extensions.py', 'avg512_us < 10.0', 'avg512_us < 1000.0'),
    ('test_scraping_net.py', 'par_ms < 450.0', 'par_ms < 5000.0'), ('test_scraping_net.py', 'dt_ms < 1500.0', 'dt_ms < 10000.0'),
] if EMU else [])

def prepare():
    os.makedirs(T + '/build', exist_ok=True)
    for d in 'arm64 demo include scripts src tests macos windows benchmarks build/arm64'.split():
        shutil.rmtree(T + '/' + d, ignore_errors=True)
        if os.path.isdir(ROOT + '/' + d): shutil.copytree(ROOT + '/' + d, T + '/' + d, symlinks=True)
    shutil.rmtree(T + '/build/rel', ignore_errors=True); shutil.copytree(T + '/build/arm64', T + '/build/rel')
    if os.path.isdir(ROOT + '/build/third_party'): shutil.copytree(ROOT + '/build/third_party', T + '/build/third_party', dirs_exist_ok=True)
    for f in os.listdir(ROOT):
        if f == 'Makefile' or f.endswith('.md'): shutil.copy(ROOT + '/' + f, T)
    shutil.copy(ROOT + '/assemblium-arm64', T + '/assemblium')
    for f, a, b in RELAX:
        p = T + '/tests/' + f; s = open(p).read(); s, n = re.subn(re.escape(a) if isinstance(a, str) else a, lambda m: b, s); assert n == 1, (f, a); open(p, 'w').write(s)

def main(names):
    if 'A64_NO_PREPARE' not in os.environ: prepare()
    env = dict(os.environ, A64_ROOT=T, PATH=T + '/arm64/test/bin:' + os.environ['PATH'], PYTHONDONTWRITEBYTECODE='1')
    s = open(T + '/tests/run_all.py').read(); bad = 0
    for n in names or re.findall(r'^    (test_\w+)\(\)', s[s.index('__main__'):], re.M):
        cmd = ['tests/%s.py' % n] if os.path.exists('%s/tests/%s.py' % (T, n)) else ['-c', 'import sys; sys.path.insert(0, "tests"); import run_all; run_all.%s()' % n]
        t = time.time(); log = '%s/build/%s.log' % (T, n)
        with open(log, 'w') as f:
            try: rc = subprocess.run([sys.executable, *cmd], cwd=T, env=env, stdout=f, stderr=subprocess.STDOUT, timeout=float(os.environ.get('A64_TIMEOUT', 600))).returncode
            except subprocess.TimeoutExpired: rc = 'timeout'
        last = ([l for l in open(log, errors='replace').read().split('\n') if l.strip()] or [''])[-1]
        print('%-6s %-45s %5.1fs  %s' % ('ok' if rc == 0 else 'FAILED', n, time.time() - t, last[:150]), flush=True); bad += rc != 0
    print('%s (logs in %s/build)' % ('%d FAILED' % bad if bad else 'all passed', T)); return bad != 0

if __name__ == '__main__': sys.exit(main(sys.argv[1:]))
