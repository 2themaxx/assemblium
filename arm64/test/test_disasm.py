#!/usr/bin/env python3
"""DevTools disassembler (arm64/overrides/render__devtools.S) against objdump."""
import os, random, re, struct, subprocess, sys
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.realpath(__file__)), '../..'))
T = os.path.join(ROOT, 'build/test_disasm'); X = os.environ.get('CROSS', 'aarch64-linux-gnu-'); O = os.path.join(ROOT, 'build/arm64/')
os.makedirs(T, exist_ok=True)
C = r'''
#include <stdio.h>
extern long disasm_x64_one(const void*, long, long, char*);
static unsigned char b[1 << 20];
int main(int c, char** v) {
    FILE* f = fopen(v[1], "rb"); long n = fread(b, 1, sizeof b, f); char t[128];
    for (long o = 0; o < n; o += 4) { if (disasm_x64_one(b, o, n, t) != 4) return 1; puts(t); }
    return disasm_x64_one(b, n, n, t) != 0 || disasm_x64_one(b, n - 2, n, t) != 0;
}'''
random.seed(1); words = []
for m, v in re.findall(r'\.word (0x[0-9a-f]{8}), (0x[0-9a-f]{8}), \.Ldis_f', open(ROOT + '/arm64/overrides/render__devtools.S').read()):
    m, v = int(m, 16), int(v, 16)
    if m: words += [v | (random.getrandbits(32) & ~m & 0xffffffff) for _ in range(200)] + [v, v | (~m & 0xffffffff)]
open(T + '/code.bin', 'wb').write(struct.pack('<%dI' % len(words), *words)); open(T + '/d.c', 'w').write(C)
deps = 'render/devtools mem util sys dom/html dom/css render/fb render/font render/ttf js/jit'.split()
subprocess.run([os.path.join(ROOT, 'arm64/test/bin/gcc'), '-O2', T + '/d.c', *[O + d + '.o' for d in deps], '-Wl,--gc-sections', '-Wl,--unresolved-symbols=ignore-all', '-o', T + '/d'], check=True)
got = subprocess.run([T + '/d', T + '/code.bin'], capture_output=True, text=True, check=True).stdout.split('\n')
ref = subprocess.run([X + 'objdump', '-D', '-b', 'binary', '-m', 'aarch64', '-M', 'no-aliases', '-z', T + '/code.bin'], capture_output=True, text=True, check=True).stdout
ref = [l.split('\t', 2)[2].split('//')[0].strip() for l in ref.split('\n') if re.match(r'^\s*[0-9a-f]+:\t', l)]
bad = n = 0; bads = {}
def norm(s):
    s = re.sub(r'\s+', ' ', s).strip()
    m = re.search(r'#(0x[0-9a-f]+), lsl #(\d+)$', s)          # we print the shifted value
    if m and re.match(r'(mov|add|sub)', s): s = s[:m.start()] + '#0x%x' % (int(m[1], 16) << int(m[2]))
    return 'nop' if s == 'hint #0x0' else s.replace(', #0]', ']')
assert len(ref) == len(words)
for w, g, r in zip(words, got, ref):
    if r.startswith(('.inst', 'udf')) or 'undefined' in r: continue
    n += 1
    if norm(g) != norm(r): bad += 1; bads.setdefault(g.split()[0], (hex(w), g, r))
for b in bads.values(): print('MISMATCH', *b, sep=' | ')
print('%s disassembler: %d of %d instructions match objdump' % ('FAIL' if bad else 'PASS', n - bad, n)); sys.exit(bad != 0)
