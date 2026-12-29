#!/usr/bin/env python3
"""nasm, ld and gcc stand-ins that let the upstream tests build arm64 drivers.

The tests in tests/ assemble small x86-64 drivers and link them with the browser's
object files. With arm64/test/bin first in PATH those calls land here:

  nasm  translates the driver with arm64/tools/x2a.py and assembles the result;
        for a file in src/ it hands out the object that "make arm64" built.
  ld    links with the AArch64 linker and adds the runtime helpers (arm64/rt.S).
  gcc   compiles the C harness for AArch64 and puts a small bridge between C
        (AAPCS64) and the port's calling convention at every call in between.

Anything else (nasm -f win64 / macho64) goes to the real tool.
"""
import os, re, shutil, subprocess, sys, tempfile

ROOT = os.environ.get('A64_ROOT') or os.path.abspath(os.path.join(os.path.dirname(os.path.realpath(__file__)), '../..'))
OBJ = os.path.join(ROOT, 'build/arm64'); X = os.environ.get('CROSS', 'aarch64-linux-gnu-')
RT = [os.path.join(OBJ, x) for x in ('rt.o', 'android.o')]  # what the translated sources call
HERE = os.path.join(os.path.dirname(os.path.realpath(__file__)), 'bin')

def real(tool):
    for d in os.environ['PATH'].split(':'):
        p = os.path.join(d, tool)
        if os.path.realpath(d) != os.path.realpath(HERE) and os.access(p, os.X_OK): return p
    sys.exit('%s not found' % tool)
def run(*a, **k):
    r = subprocess.run(a, **k)
    if r.returncode: sys.exit(r.returncode)
    return r
def assemble(src, out): run(X + 'as', '-I', os.path.join(ROOT, 'arm64/include'), src, '-o', out)

def nasm(a):
    if 'elf64' not in a and '-felf64' not in a or '-E' in a: os.execv(real('nasm'), ['nasm'] + a)
    out = a[a.index('-o') + 1]; src = [x for x in a if x.endswith('.asm')][0]
    rel = os.path.relpath(os.path.realpath(src), os.path.realpath(ROOT))
    if rel.startswith('src/'): shutil.copyfile(os.path.join(OBJ, rel[4:-4] + '.o'), out); return
    with tempfile.TemporaryDirectory() as t:
        r = subprocess.run([sys.executable, os.path.join(ROOT, 'arm64/tools/x2a.py'), ROOT, t, t + '/w', rel],
            capture_output=True, text=True, env=dict(os.environ, PATH=os.path.dirname(real('nasm')) + ':' + os.environ['PATH']))
        if r.returncode: sys.exit(r.stdout + r.stderr)
        assemble(os.path.join(t, rel[:-4] + '.S'), out)

def ld(a): run(X + 'ld', '-z', 'max-page-size=0x4000', *a, *RT)

def symbols(o):
    """names defined in .text, all defined names, undefined names"""
    text, defs, und = set(), set(), set()
    for l in run(X + 'nm', '-g', o, capture_output=True, text=True).stdout.split('\n'):
        p = l.split()
        if len(p) == 2: und.add(p[1])
        elif len(p) == 3: defs.add(p[2]); (p[1] in 'TtWw') and text.add(p[2])
    return text, defs, und

C2A = '''
.global __c2a_{f}
__c2a_{f}:
    adrp x16, {f}
    add x16, x16, :lo12:{f}
    b __c2a
'''
A2C = '''
.global __a2c_{f}
__a2c_{f}:                      // the return address is on the x28 stack
    ldp x6, x7, [x28, #8]
    bl {f}
    mov x8, x0
    mov x2, x1
    ldr x30, [x28], #8
    ret
'''
BRIDGE = '''
.section .note.GNU-stack, "", %progbits
.text
__c2a:                          // x16 = function using the port's convention
    stp x29, x30, [sp, #-176]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    stp x27, x28, [sp, #80]
    stp d8, d9, [sp, #96]
    stp d10, d11, [sp, #112]
    stp d12, d13, [sp, #128]
    stp d14, d15, [sp, #144]
    mov x28, sp                 // 1 MB for the x28 stack, C continues below it
    sub sp, sp, #0x100, lsl #12
    stp x6, x7, [x28, #-16]!    // 7th and 8th argument
    adr x30, 1f
    str x30, [x28, #-8]!
    blr x16
1:  mov x0, x8
    mov x1, x2
    mov sp, x29
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x23, x24, [sp, #48]
    ldp x25, x26, [sp, #64]
    ldp x27, x28, [sp, #80]
    ldp d8, d9, [sp, #96]
    ldp d10, d11, [sp, #112]
    ldp d12, d13, [sp, #128]
    ldp d14, d15, [sp, #144]
    ldp x29, x30, [sp], #176
    ret
'''

def gcc(a):
    with tempfile.TemporaryDirectory() as t:
        cs = [x for x in a if x.endswith('.c')]; objs = [x for x in a if x.endswith('.o')]
        out = a[a.index('-o') + 1]; rest = [x for i, x in enumerate(a) if x not in cs and x not in objs and x != '-o' and (i == 0 or a[i-1] != '-o')]
        if '-c' in a or not objs: run(X + 'gcc', *a); return
        co, ao = [], []
        for i, c in enumerate(cs):
            o = '%s/c%d.o' % (t, i); run(X + 'gcc', '-w', *[x for x in rest if not x.startswith(('-l', '-Wl', '-shared'))], *(['-fPIC'] if '-shared' in a else []), '-c', c, '-o', o); co.append(o)
        for i, x in enumerate(objs):
            o = '%s/a%d.o' % (t, i); shutil.copyfile(x, o); ao.append(o)
        cinfo = [symbols(o) for o in co]; ainfo = [symbols(o) for o in ao]
        ctext, atext = (set().union(*(i[0] for i in q)) for q in (cinfo, ainfo))
        c2a = atext & set().union(*(i[2] for i in cinfo)); a2c = ctext & set().union(*(i[2] for i in ainfo))
        for o in co: run(X + 'objcopy', *sum((['--redefine-sym', '%s=__c2a_%s' % (f, f)] for f in c2a), []), o)
        for o in ao: run(X + 'objcopy', *sum((['--redefine-sym', '%s=__a2c_%s' % (f, f)] for f in a2c), []), o)
        s = t + '/bridge.S'; open(s, 'w').write(BRIDGE + ''.join(C2A.format(f=f) for f in sorted(c2a)) + ''.join(A2C.format(f=f) for f in sorted(a2c)))
        assemble(s, t + '/bridge.o')
        run(X + 'gcc', *rest, *([] if '-shared' in a else ['-static']), *co, *ao, t + '/bridge.o', *RT, *[x for x in rest if x.startswith('-l')], '-o', out)

{'nasm': nasm, 'ld': ld, 'gcc': gcc, 'cc': gcc}[os.path.basename(sys.argv[0])](sys.argv[1:])
