#!/usr/bin/env python3
"""x2a - translate Assemblium's NASM x86-64 sources to GNU as AArch64 sources.

usage: x2a.py ROOT OUTDIR WORKDIR file.asm...

Register map (fixed, so every routine can call every other routine):

    rdi rsi rdx rcx r8 r9   -> x0 x1 x2 x3 x4 x5     (argument order is kept)
    rax -> x8     r10 -> x9     r11 -> x10
    rbx -> x19    rbp -> x20    r12..r15 -> x21..x24
    rsp -> x28    (SP itself needs 16-byte alignment, x86 pushes 8 bytes)
    xmm0..xmm15 -> v0..v15
    scratch, never live across an x86 instruction: x11-x17, x30, v16-v31

A call pushes its return address on the x28 stack, exactly like x86, so stack
offsets, tail calls and fallthrough into another routine stay valid.

Flags: ARM sets C to "no borrow" on subtraction and x86 sets CF to "borrow".
Every flag reader is matched with all of its writers through the control-flow
graph, and each such group gets one carry convention ('sub' or 'add').
"""
import collections, os, re, struct, subprocess, sys

# ---------------------------------------------------------------- registers
G64 = {'rdi':0,'rsi':1,'rdx':2,'rcx':3,'r8':4,'r9':5,'rax':8,'r10':9,'r11':10,
       'rbx':19,'rbp':20,'r12':21,'r13':22,'r14':23,'r15':24,'rsp':28}
REG = {}
for n, a in G64.items():
    REG[n] = (a, 8, 0)
    if n[1:].isdigit():
        REG[n+'d'] = (a, 4, 0); REG[n+'w'] = (a, 2, 0); REG[n+'b'] = (a, 1, 0)
    elif n[-1] == 'x':
        REG['e'+n[1:]] = (a, 4, 0); REG[n[1:]] = (a, 2, 0)
        REG[n[1]+'l'] = (a, 1, 0); REG[n[1]+'h'] = (a, 1, 8)
    else:
        REG['e'+n[1:]] = (a, 4, 0); REG[n[1:]] = (a, 2, 0); REG[n[1:]+'l'] = (a, 1, 0)
SIZES = {'byte':1,'word':2,'dword':4,'qword':8,'oword':16,'yword':32}
CC = {'a':'CZ','nbe':'CZ','ae':'C','nb':'C','nc':'C','b':'C','c':'C','nae':'C','be':'CZ','na':'CZ',
      'e':'Z','z':'Z','ne':'Z','nz':'Z','s':'S','ns':'S','p':'P','np':'P','pe':'P','po':'P',
      'g':'ZSO','nle':'ZSO','ge':'SO','nl':'SO','l':'SO','nge':'SO','le':'ZSO','ng':'ZSO','o':'O','no':'O'}
ALIAS = {'nbe':'a','nb':'ae','nc':'ae','c':'b','nae':'b','na':'be','z':'e','nz':'ne','pe':'p','po':'np',
         'nle':'g','nl':'ge','nge':'l','ng':'le'}
SUBC = {'a':'hi','ae':'hs','b':'lo','be':'ls','e':'eq','ne':'ne','s':'mi','ns':'pl','g':'gt','ge':'ge','l':'lt','le':'le','o':'vs','no':'vc'}
ADDC = dict(SUBC, ae='cc', b='cs')
FPC = {'a':'gt','ae':'ge','b':'lt','be':'le','p':'vs','np':'vc'}   # e / ne need two tests
INV = {'eq':'ne','ne':'eq','hi':'ls','ls':'hi','hs':'lo','lo':'hs','cc':'cs','cs':'cc','mi':'pl','pl':'mi',
       'gt':'le','le':'gt','ge':'lt','lt':'ge','vs':'vc','vc':'vs'}

class Err(Exception): pass

# ---------------------------------------------------------------- expressions
TOK = re.compile(r"""\s*(?:(0[xX][0-9a-fA-F_]+|0[oO][0-7]+|0[bB][01_]+|\d[0-9a-fA-F_]*[hH]|[01]+b\b|[0-7]+[oOqQ]\b|\d+\.\d*(?:[eE][+-]?\d+)?|\d+[eE][+-]?\d+|\d[\d_]*)
   |('(?:[^'])*'|"(?:[^"])*"|`(?:\\.|[^`])*`)|(\$\$|\$(?![\w.])|[A-Za-z_.?@$][\w.$?@~\#]*)|(<<|>>|//|%%|[-+*/%&|^~()]))""", re.X)

def unq(s):
    if s[0] == '`':
        b = s[1:-1].encode('utf-8').decode('unicode_escape').encode('latin1'); return b
    return s[1:-1].encode('utf-8')

class Lin(dict):
    """constant (key None) plus symbol coefficients"""
    def const(self): return all(k is None or v == 0 for k, v in self.items())
    def val(self):
        if not self.const(): raise Err('not constant: %r' % dict(self))
        return self.get(None, 0)

def lin(c): return Lin({None: c})

def parse_expr(s, lookup):
    toks = []; p = 0; s = s.strip()
    while p < len(s):
        m = TOK.match(s, p)
        if not m: raise Err('expr %r' % s)
        toks.append(m.groups()); p = m.end()
        while p < len(s) and s[p].isspace(): p += 1
    pos = [0]
    def peek(): return toks[pos[0]] if pos[0] < len(toks) else (None,)*4
    def nxt(): t = peek(); pos[0] += 1; return t
    def prim():
        n, q, i, o = nxt()
        if n:
            l = n.lower().replace('_', '')
            if l.startswith('0x'): return lin(int(l, 16))
            if l.startswith('0o'): return lin(int(l[2:], 8))
            if l.startswith('0b') and set(l[2:]) <= set('01') and l[2:]: return lin(int(l[2:], 2))
            if l.endswith('h'): return lin(int(l[:-1], 16))
            if l.endswith('b'): return lin(int(l[:-1], 2))
            if l[-1] in 'oq': return lin(int(l[:-1], 8))
            if '.' in l or 'e' in l: return lin(float(l))
            return lin(int(l))
        if q: return lin(int.from_bytes(unq(q), 'little'))
        if i: return lookup(i)
        if o == '(':
            v = binop(0)
            if nxt()[3] != ')': raise Err('paren')
            return v
        if o == '-': return Lin({k: -v for k, v in prim().items()})
        if o == '+': return prim()
        if o == '~': return lin(~prim().val())
        raise Err('prim %r in %r' % (o, s))
    LV = [['|'], ['^'], ['&'], ['<<', '>>'], ['+', '-'], ['*', '/', '//', '%', '%%']]
    def binop(l):
        if l == len(LV): return prim()
        a = binop(l+1)
        while peek()[3] in LV[l]:
            o = nxt()[3]; b = binop(l+1)
            if o in '+-':
                a = Lin(a)
                for k, v in b.items(): a[k] = a.get(k, 0) + (v if o == '+' else -v)
            elif o == '*':
                if not a.const(): a, b = b, a
                k0 = a.val(); a = Lin({k: v*k0 for k, v in b.items()})
            else:
                x, y = a.val(), b.val(); M = (1 << 64)-1
                a = lin({'|':lambda:x|y,'^':lambda:x^y,'&':lambda:x&y,'<<':lambda:x<<y,'>>':lambda:(x&M)>>y,
                         '/':lambda:(x&M)//(y&M),'//':lambda:int(x/y),'%':lambda:(x&M)%(y&M),'%%':lambda:x-y*int(x/y)}[o]())
        return a
    v = binop(0)
    if pos[0] != len(toks): raise Err('trailing in %r' % s)
    return v

def split_ops(s):
    out = []; cur = ''; q = None; d = 0
    for ch in s:
        if q:
            cur += ch
            if ch == q: q = None
            continue
        if ch in '\'"`': q = ch
        elif ch in '([': d += 1
        elif ch in ')]': d -= 1
        elif ch == ',' and d == 0:
            out.append(cur.strip()); cur = ''; continue
        cur += ch
    if cur.strip() or out: out.append(cur.strip())
    return out

# ---------------------------------------------------------------- immediates
def is_bitmask(v, w):
    """AArch64 logical-immediate test"""
    v &= (1 << w)-1
    if v == 0 or v == (1 << w)-1: return False
    e = w
    while e > 2:
        h = e//2
        if (v & ((1 << h)-1)) != ((v >> h) & ((1 << h)-1)): break
        e = h
    x = v & ((1 << e)-1)
    for _ in range(e):
        if x & (x+1) == 0 and x: return True
        x = ((x >> 1) | ((x & 1) << (e-1)))
    return False

def is_addimm(v): return 0 <= v < 4096 or (v & 0xfff == 0 and 0 <= v < (1 << 24))

def mov_imm(r, v):
    """load a constant into register name r (w or x)"""
    w = 32 if r[0] == 'w' else 64
    v &= (1 << w)-1
    if v < 65536: return ['mov %s, #%d' % (r, v)]
    if ((~v) & ((1 << w)-1)) < 65536: return ['mov %s, #%d' % (r, v-(1 << w))]
    if is_bitmask(v, w): return ['mov %s, #0x%x' % (r, v)]
    h = [(v >> s) & 0xffff for s in range(0, w, 16)]
    inv = sum(x == 0xffff for x in h) > sum(x == 0 for x in h)
    skip = 0xffff if inv else 0
    out = []
    for i, x in enumerate(h):
        if x == skip: continue
        if not out: out.append('%s %s, #0x%x%s' % ('movn' if inv else 'movz', r, x ^ (0xffff if inv else 0), ', lsl #%d' % (16*i) if i else ''))
        else: out.append('movk %s, #0x%x%s' % (r, x, ', lsl #%d' % (16*i) if i else ''))
    return out

SETS_FLAGS = re.compile(r'^(adds|subs|cmp|cmn|tst|ands|bics|fcmpe?|adcs|sbcs|negs|ngcs|ccmp|ccmn|fccmp|msr)\b')

class Ins:
    __slots__ = ('op','ops','line','fn','labels','raw','need','cons','conv','through','fp','out','fused','pre','clobber_ok','std','merge','comps')

# ---------------------------------------------------------------- per file
class File:
    def __init__(s, root, work, path, galign):
        s.root, s.path, s.galign = root, path, galign
        s.base = path.replace('/', '_')
        s.src = open(os.path.join(root, path), encoding='utf-8', errors='surrogateescape').read().split('\n')
        inc = ['-I%s/arm64/include/nasm/' % root, '-I%s/include/' % root]
        obj = os.path.join(work, s.base+'.o'); pp = os.path.join(work, s.base+'.i')
        subprocess.run(['nasm','-f','elf64',*inc,path,'-o',obj], check=True, cwd=root)
        subprocess.run(['nasm','-E','-f','elf64',*inc,path,'-o',pp], check=True, cwd=root)
        s.items = [l for l in open(pp, encoding='utf-8', errors='surrogateescape').read().split('\n')]
        s.syms = {}; s.secalign = {}
        s.weak = {m[1] for l in s.items for m in [re.match(r'^\[extern (\S+):weak\]', l)] if m}
        out = subprocess.run(['readelf','-SW',obj], capture_output=True, text=True).stdout
        idx = {}
        for m in re.finditer(r'^\s*\[\s*(\d+)\]\s+(\S+)\s+\S+\s+\S+\s+\S+\s+(\S+)\s.*?(\d+)$', out, re.M):
            idx[m[1]] = m[2]; s.secalign[m[2]] = int(m[4])
        out = subprocess.run(['readelf','-sW',obj], capture_output=True, text=True).stdout
        for l in out.split('\n'):
            p = l.split()
            if len(p) == 8 and p[0][:-1].isdigit():
                s.syms[p[7]] = (p[6], int(p[1], 16))
        s.idx = idx
        s.warn = []
        s.ctr = 0
        s.stats = collections.Counter()

    # symbols
    def full(s, n):
        if n.startswith('.') and not n.startswith('..@'): return s.fn + n
        return n
    def mangle(s, n):
        if n.startswith('..@'): return '.Lm' + re.sub(r'\W', '_', n[3:])
        if n.lower() in GASREG: return n + '_'
        return n.replace('?', '_q').replace('@', '_at').replace('~', '_t').replace('#', '_h')
    def look(s, n):
        if n == '$': return Lin({'.': 1, None: 0})
        if n == '$$': raise Err('$$')
        f = s.full(n)
        if f in s.syms and s.syms[f][0] == 'ABS':
            v = s.syms[f][1]
            return lin(v - (1 << 64) if v >> 63 else v)
        return Lin({f: 1, None: 0})
    def ex(s, e): return parse_expr(e, s.look)
    def symalign(s, n):
        if n in s.syms and s.syms[n][0] in s.idx:
            sec, off = s.syms[n]; a = s.secalign[s.idx[sec]]
            return min(a, (off & -off) or a)
        return s.galign.get(n, 1)

    # ------------------------------------------------ operands
    def parse_op(s, o):
        l = o.lower()
        if l in REG: a, z, h = REG[l]; return ('r', a, z, h)
        m = re.fullmatch(r'xmm(\d+)', l)
        if m: return ('x', int(m[1]), 16)
        m = re.fullmatch(r'ymm(\d+)', l)
        if m: return ('y', int(m[1]), 32)
        m = re.match(r'^(?:(byte|word|dword|qword|oword|yword)\s*)?\[(.*)\]$', o, re.I | re.S)
        if m: return s.parse_mem(SIZES[m[1].lower()] if m[1] else 0, m[2])
        m = re.match(r'^(byte|word|dword|qword|strict)\s+(.*)$', o, re.I)
        if m: return s.parse_op(m[2])
        if re.fullmatch(r'st\d?', l): return ('st', l)
        v = s.ex(o)
        if v.const():
            v = v.val()
            if isinstance(v, float): raise Err('float imm')
            return ('i', v)
        return ('l', v)
    def parse_mem(s, size, e):
        e = re.sub(r'^\s*(rel|abs)\s+', '', e, flags=re.I)
        regs = []
        def lk(n):
            if n.lower() in REG:
                return Lin({('R', n.lower()): 1, None: 0})
            return s.look(n)
        v = parse_expr(e, lk)
        disp = v.get(None, 0); sym = None; rs = []; w32 = False
        for k, c in v.items():
            if k is None or c == 0: continue
            if isinstance(k, tuple):
                a, z, _ = REG[k[1]]
                if z == 4: w32 = True
                rs.append([a, c])
            else:
                if c != 1 or sym: raise Err('mem sym %s' % e)
                sym = k
        base = idx = None; sc = 1
        ones = [r for r in rs if r[1] == 1]; oth = [r for r in rs if r[1] != 1]
        if len(oth) > 1 or len(rs) > 2: raise Err('mem regs %s' % e)
        if oth:
            c = oth[0][1]
            if c in (2, 4, 8): idx, sc = oth[0][0], c; base = ones[0][0] if ones else None
            elif c in (3, 5, 9) and not ones: base = idx = oth[0][0]; sc = c-1
            else: raise Err('scale %s' % e)
        elif ones:
            base = ones[0][0]
            if len(ones) == 2: idx = ones[1][0]
        return ('m', size, base, idx, sc, disp, sym, w32)

    # ------------------------------------------------ emission helpers
    def e(s, *l):
        for x in l:
            if isinstance(x, (list, tuple)): s.e(*x)
            else: s.o.append(x)
    def lab(s):
        s.ctr += 1; return '.Lt%d' % s.ctr
    def symx(s, sym, disp):
        n = s.mangle(sym)
        return n + ('%+d' % disp if disp else '')
    def addr(s, m, size, t='x16', pair=False):
        """memory operand -> arm addressing string (may emit code using t and x17)"""
        _, _, b, i, sc, d, sym, w32 = m
        if w32:
            s.lea(m, t); return '[%s]' % t
        if sym:
            if b is None and i is None and s.symalign(sym) >= size and d % size == 0 and size <= 16:
                s.e('adrp %s, %s' % (t, s.symx(sym, d)))
                return '[%s, :lo12:%s]' % (t, s.symx(sym, d))
            s.e('adrp %s, %s' % (t, s.symx(sym, d)), 'add %s, %s, :lo12:%s' % (t, t, s.symx(sym, d)))
            if b is None and i is None: return '[%s]' % t
            if b is not None and i is not None:
                s.e('add %s, %s, x%d' % (t, t, b)); b = None
            if i is None: i, sc = b, 1
            if sc == 1 or sc == size: return '[%s, x%d%s]' % (t, i, ', lsl #%d' % LG[sc] if sc > 1 else '')
            s.e('add %s, %s, x%d, lsl #%d' % (t, t, i, LG[sc])); return '[%s]' % t
        if b is None and i is None:
            s.e(mov_imm(t, d)); return '[%s]' % t
        if i is not None:
            if b is None:
                s.e('lsl %s, x%d, #%d' % (t, i, LG[sc])); base = t
            elif d == 0 and (sc == 1 or sc == size):
                return '[x%d, x%d%s]' % (b, i, ', lsl #%d' % LG[sc] if sc > 1 else '')
            else:
                s.e('add %s, x%d, x%d%s' % (t, b, i, ', lsl #%d' % LG[sc] if sc > 1 else '')); base = t
        else: base = 'x%d' % b
        if d == 0: return '[%s]' % base
        if (d % size == 0 and 0 <= d < 4096*size) or -256 <= d < 256: return '[%s, #%d]' % (base, d)
        if abs(d) < (1 << 24):
            op = 'add' if d > 0 else 'sub'
            hi = abs(d) & ~0xfff; lo = abs(d) & 0xfff
            if d > 0 and lo % size == 0:
                s.e('add %s, %s, #%d' % (t, base, hi)); return '[%s, #%d]' % (t, lo)
            if hi: s.e('%s %s, %s, #%d' % (op, t, base, hi)); base = t
            if lo: s.e('%s %s, %s, #%d' % (op, t, base, lo))
            return '[%s]' % t
        s.e(mov_imm('x17', d)); return '[%s, x17]' % base if base != t else (s.e('add %s, %s, x17' % (t, t)) or '[%s]' % t)
    def lea(s, m, r):
        """address arithmetic into register name r"""
        _, _, b, i, sc, d, sym, w32 = m
        n = int(r[1:]); w = r[0] == 'w' or w32
        p = 'w' if w else 'x'; R = '%s%d' % (p, n)
        if sym:
            if b is None and i is None and sym in s.weak:
                s.e('ldr x%d, =%s' % (n, s.symx(sym, d))); return     # adrp of an undefined weak symbol is not 0
            if b is None and i is None:
                s.e('adrp x%d, %s' % (n, s.symx(sym, d)), 'add x%d, x%d, :lo12:%s' % (n, n, s.symx(sym, d))); return
            s.e('adrp x16, %s' % s.symx(sym, d), 'add x16, x16, :lo12:%s' % s.symx(sym, d))
            if b is not None: s.e('add x16, x16, x%d' % b)
            if i is not None: s.e('add x16, x16, x%d%s' % (i, ', lsl #%d' % LG[sc] if sc > 1 else ''))
            s.e('mov %s, %s16' % (R, p)); return
        if b is None and i is None: s.e(mov_imm(R, d)); return
        if i is None: cur = '%s%d' % (p, b)
        elif b is None: s.e('lsl %s, %s%d, #%d' % (R, p, i, LG[sc])); cur = R
        else:
            s.e('add %s, %s%d, %s%d%s' % (R, p, b, p, i, ', lsl #%d' % LG[sc] if sc > 1 else '')); cur = R
        if d == 0:
            if cur != R or (w and i is None): s.e('mov %s, %s' % (R, cur))
            return
        s.addi(R, cur, d)
    def addi(s, R, a, d, fl=''):
        w = 32 if R[0] == 'w' else 64
        d &= (1 << w)-1
        if d >> (w-1): d -= 1 << w
        op = 'add' if d >= 0 else 'sub'; v = abs(d)
        if is_addimm(v): s.e('%s%s %s, %s, #%d' % (op, fl, R, a, v)); return
        if not fl and v < (1 << 24):
            s.e('%s %s, %s, #%d' % (op, R, a, v & ~0xfff), '%s %s, %s, #%d' % (op, R, R, v & 0xfff)); return
        t = '%s13' % R[0]
        s.e(mov_imm(t, v), '%s%s %s, %s, %s' % (op, fl, R, a, t))
    LD = {1:'ldrb',2:'ldrh',4:'ldr',8:'ldr'}; ST = {1:'strb',2:'strh',4:'str',8:'str'}
    def n(s, a, z): return ('x' if z == 8 else 'w') + str(a)
    def rd(s, o, z, t):
        """read operand as zero-extended value; returns register name (o's own or t)"""
        k = o[0]
        if k == 'r':
            if o[2] >= 4 or (z >= 4): return s.n(o[1], z)
            if o[3]: s.e('ubfx w%d, w%d, #8, #8' % (t, o[1]))
            else: s.e('and w%d, w%d, #0x%x' % (t, o[1], (1 << 8*z)-1))
            return 'w%d' % t
        if k == 'm':
            a = s.addr(o, z)
            if s.atomic(o): s.e('ldar%s %s, %s' % ({1:'b',2:'h',4:'',8:''}[z], s.n(t, z), s.flat(a)))
            else: s.e('%s %s, %s' % (s.LD[z], s.n(t, z), a))
            return s.n(t, z)
        if k == 'i':
            v = o[1] & ((1 << 8*z)-1)
            if v == 0: return 'wzr' if z < 8 else 'xzr'
            s.e(mov_imm(s.n(t, z), v)); return s.n(t, z)
        if k == 'l':
            sy, d = s.onesym(o[1])
            s.e('adrp x%d, %s' % (t, s.symx(sy, d)), 'add x%d, x%d, :lo12:%s' % (t, t, s.symx(sy, d))); return s.n(t, z)
        raise Err('rd %r' % (o,))
    def onesym(s, v):
        sy = [k for k, c in v.items() if k is not None and c]
        if len(sy) != 1 or v[sy[0]] != 1: raise Err('sym expr %r' % dict(v))
        return sy[0], v.get(None, 0)
    def raw(s, o, z, t):
        """like rd but upper bits of narrow registers may be garbage"""
        if o[0] == 'r' and not o[3]: return s.n(o[1], z)
        return s.rd(o, z, t)
    def wr(s, o, z, r):
        """store register r (name) into operand; narrow registers merge"""
        k = o[0]
        if k == 'r':
            if z >= 4:
                d = s.n(o[1], z)
                if d != r: s.e('mov %s, %s' % (d, r))
            else: s.e('bfi x%d, x%s, #%d, #%d' % (o[1], r[1:] if r != 'wzr' else 'zr', o[3], 8*z))
        elif k == 'm':
            a = s.addr(o, z)
            if s.atomic(o): s.e('stlr%s %s, %s' % ({1:'b',2:'h',4:'',8:''}[z], r, s.flat(a)))
            else: s.e('%s %s, %s' % (s.ST[z], r, a))
        else: raise Err('wr')
    def flat(s, a):
        """addressing string -> plain [reg] for exclusives and acquire/release"""
        m = re.fullmatch(r'\[(\w+)\]', a)
        if m: return a
        m = re.fullmatch(r'\[(\w+), (.*)\]', a)
        x = m[2]
        if re.match(r'^#-\d+', x): s.e('sub x16, %s, #%s' % (m[1], x[2:]))
        else: s.e('add x16, %s, %s' % (m[1], x))
        return '[x16]'
    def atomic(s, m):
        if s.path in ATOMIC_FILES and m[6] and m[1] != 16: return True
        return s.path == 'src/net/http.asm' and s.fn in ('spin_lock', 'spin_unlock')
    def dst(s, o, z, t):
        """register name to compute a z-byte result into (o itself or scratch t)"""
        return s.n(o[1], z) if o[0] == 'r' and z >= 4 else s.n(t, z)
    def size(s, *ops):
        for o in ops:
            if o[0] == 'r': return o[2]
        for o in ops:
            if o[0] == 'm' and o[1]: return o[1]
        raise Err('size?')
    # RMW: returns (value reg, writeback closure)
    def rmw(s, o, z, t):
        if o[0] == 'r': return s.rd(o, z, t) if o[3] else s.n(o[1], z), lambda r: s.wr(o, z, r)
        a = s.addr(o, z)
        r = s.n(t, z); s.e('%s %s, %s' % (s.LD[z], r, a))
        return r, lambda r2: s.e('%s %s, %s' % (s.ST[z], r2, a))

LG = {1:0, 2:1, 4:2, 8:3, 16:4}
GASREG = set(['x%d' % i for i in range(31)] + ['w%d' % i for i in range(31)] + ['%s%d' % (c, i) for c in 'vqdshb' for i in range(32)] + ['sp','wsp','xzr','wzr','lr','fp','ip0','ip1'])
ATOMIC_FILES = {'src/sys/threads.asm'}
SUBLIKE = {'sub', 'cmp', 'neg', 'sbb'}
ALLF = frozenset('CZSOP')
DEFS = {}
for _o in 'add sub cmp neg adc sbb and or xor test shl sal shr sar xadd shld shrd ucomisd ucomiss comiss comisd'.split(): DEFS[_o] = ALLF
for _o in ('inc', 'dec'): DEFS[_o] = frozenset('ZSOP')
for _o in 'bt bts btr stc clc cmc'.split(): DEFS[_o] = frozenset('C')
for _o in ('bsf', 'bsr'): DEFS[_o] = frozenset('Z')
for _o in ('imul', 'mul', 'rol', 'ror', 'rcl', 'rcr'): DEFS[_o] = frozenset('CO')
FPCMP = {'ucomisd', 'ucomiss', 'comiss', 'comisd'}
PACKED = re.compile(r'^(add|sub|mul|div|min|max|shuf|cmplt)ps$|^p(add|sub|mul|shuf|unpck|ack|srl|sll|sra|cmp|movmsk)|^cvt(t?ps2dq|dq2ps)|^movmskps|^aes|^pclmul')
P2 = {'addps':'fadd','subps':'fsub','mulps':'fmul','divps':'fdiv'}
VI = {'paddw':('add','8h'),'paddd':('add','4s'),'psubw':('sub','8h'),'psubd':('sub','4s'),'pmullw':('mul','8h'),'paddsw':('sqadd','8h'),
      'pcmpeqb':('cmeq','16b'),'punpcklbw':('zip1','16b'),'punpcklwd':('zip1','8h'),'punpckldq':('zip1','4s'),'punpcklqdq':('zip1','2d'),
      'pand':('and','16b'),'por':('orr','16b'),'pxor':('eor','16b'),'andps':('and','16b'),'andpd':('and','16b'),'orps':('orr','16b'),
      'orpd':('orr','16b'),'xorps':('eor','16b'),'xorpd':('eor','16b'),'addps':('fadd','4s'),'subps':('fsub','4s'),'mulps':('fmul','4s'),'divps':('fdiv','4s')}
VSH = {'psllw':('shl','8h'),'pslld':('shl','4s'),'psllq':('shl','2d'),'psrlw':('ushr','8h'),'psrld':('ushr','4s'),'psrlq':('ushr','2d'),'psraw':('sshr','8h'),'psrad':('sshr','4s')}
SC = {'add':'fadd','sub':'fsub','mul':'fmul','div':'fdiv'}

def is_cc(op):
    for p in ('j', 'set', 'cmov'):
        if op.startswith(p) and op[len(p):] in CC and op != 'jmp': return p, ALIAS.get(op[len(p):], op[len(p):])
    return None

class Tr(File):
    # ---------------------------------------------------------------- parse
    def parse(s):
        s.ents = []          # ('ins', Ins) ('lab', name) ('dir', kind, arg) with source line
        s.fn = ''; sec = None; line = 0; inc = 1; mainf = False; skip = False
        for t in s.items:
            m = re.match(r'^%line (\d+)\+(-?\d+) (.*)$', t)
            if m:
                line = int(m[1]); inc = int(m[2]); mainf = m[3].strip() == s.path; continue
            cur = line; line += inc
            l = t.strip()
            if not l: continue
            if not mainf and not s.path.endswith('.asm'): continue
            m = re.match(r'^\[\s*(\w+)\s*(.*?)\]$', l)
            if m and m[1].lower() in ('extern','global','section','sectalign','bits','default','cpu','warning'):
                k, a = m[1].lower(), m[2]
                if k == 'section':
                    sec = a.split()[0]; s.ents.append((cur, 'sec', sec, a))
                elif k == 'sectalign':
                    s.ents.append((cur, 'align', int(s.ex(a).val()))); skip = True
                elif k == 'extern' and a.strip().endswith(':weak'): s.ents.append((cur, 'weak', a.strip()[:-5].strip()))
                elif k == 'global': s.ents.append((cur, 'global', a.strip()))
                continue
            if skip and re.match(r'^(times\s*\(\(\(|resb\s*\(\(\()', l) or (skip and '$$' in l): skip = False; continue
            skip = False
            m = re.match(r'^([A-Za-z_.?@][\w.$?@~#]*)\s*(:)?\s*(?:equ)\b', l)
            if m: continue
            m = re.match(r'^([A-Za-z_.?@][\w.$?@~#]*):\s*(.*)$', l, re.S)
            if not m:
                m2 = re.match(r'^([A-Za-z_.?@][\w.$?@~#]*)\s+((?:db|dw|dd|dq|resb|resw|resd|resq|times)\b.*)$', l, re.S | re.I)
                if m2 and m2[1].lower() not in ('times',): m = m2
            if m:
                n = m[1]
                if not n.startswith('.'): s.fn = n
                s.ents.append((cur, 'lab', s.full(n), sec)); l = m[2].strip()
                if not l: continue
            p = l.split(None, 1); op = p[0].lower(); a = p[1] if len(p) > 1 else ''
            if op == 'db' and a.startswith("'A64!'"):
                s.ents.append((cur, 'a64', [unq(x).decode() for x in split_ops(a)[1:]])); continue
            if op in ('db','dw','dd','dq','times','resb','resw','resd','resq'):
                s.ents.append((cur, 'data', op, a, s.fn)); continue
            pre = ''
            while op in ('lock','rep','repe','repne'):
                pre = op; q = a.split(None, 1); op = q[0].lower(); a = q[1] if len(q) > 1 else ''
            i = Ins(); i.op, i.raw, i.line, i.fn, i.pre = op, l, cur, s.fn, pre
            i.need = set(); i.cons = []; i.through = set(); i.conv = {}; i.fused = None; i.fp = False; i.std = False; i.merge = False
            i.ops = [s.parse_op(x) for x in split_ops(a)] if a else []
            s.ents.append((cur, 'ins', i))
    # ---------------------------------------------------------------- flags
    def flow(s):
        ins = s.ins = []; labs = {}; pend = []
        for e in s.ents:
            if e[1] == 'lab': pend.append(e[2])
            elif e[1] == 'ins':
                e[2].labels = pend
                for l in pend: labs[l] = len(ins)
                pend = []; ins.append(e[2])
        preds = [[] for _ in ins]
        for k, i in enumerate(ins):
            cc = is_cc(i.op)
            if i.op == 'jmp' or (cc and cc[0] == 'j'):
                if i.ops[0][0] == 'l':
                    t, _ = s.onesym(i.ops[0][1])
                    if t in labs: preds[labs[t]].append(k)
            if i.op not in ('jmp','ret','hlt','ud2') and k+1 < len(ins): preds[k+1].append(k)
        succ = [[] for _ in ins]; memo = {}
        for k, q in enumerate(preds):
            for j in q: succ[j].append(k)
        def rets(t):
            if t not in memo:
                seen = set(); st = [labs[t]] if t in labs else []
                while st:
                    j = st.pop()
                    if j not in seen: seen.add(j); st.extend(succ[j])
                memo[t] = [j for j in seen if ins[j].op == 'ret']
            return memo[t]
        s.rets = rets
        uf = {}
        def find(x):
            uf.setdefault(x, x)
            while uf[x] != x: uf[x] = uf[uf[x]]; x = uf[x]
            return x
        for k, i in enumerate(ins):
            cc = is_cc(i.op); rf = None
            if cc: rf = CC[cc[1]]
            elif i.op in ('adc','sbb','rcl','cmc'): rf = 'C'
            if not rf: continue
            for f in rf:
                seen = set(); st = list(preds[k])
                if not st: s.warn.append('%d: %s has no predecessor' % (i.line, i.raw))
                while st:
                    j = st.pop()
                    if j in seen: continue
                    seen.add(j); p = ins[j]
                    d = DEFS.get(p.op, ())
                    if f in d:
                        p.need.add(f); p.cons.append(k); uf[find((j,'o'))] = find((k,'i')); continue
                    if p.op == 'call' and p.ops[0][0] == 'l':     # flags returned by a local routine
                        t = s.onesym(p.ops[0][1])[0]; r = s.rets(t)
                        if r: st.extend(r); continue
                    if p.op == 'call': s.warn.append('%d: flag %s of "%s" comes from a call (line %d)' % (i.line, f, i.raw, p.line)); continue
                    p.through.add(f)
                    if not preds[j]: s.warn.append('%d: flag %s reaches entry' % (i.line, f))
                    st.extend(preds[j])
        comp = collections.defaultdict(list)
        for x in list(uf): comp[find(x)].append(x)
        for c in comp.values():
            fp = {ins[k].op in FPCMP for k, w in c if w == 'o'}
            if len(fp) > 1: s.warn.append('mixed int/fp flags near line %d' % ins[c[0][0]].line)
            fp = True in fp
            vote = 0; force = False
            for k, w in c:
                i = ins[k]; cc = is_cc(i.op)
                if w == 'i' and cc and cc[1] in ('a','be'): force = True
                if 'C' not in i.need and w == 'o': continue
                if w == 'o' and i.op in SUBLIKE or w == 'i' and i.op == 'sbb': vote += 1
                if w == 'o' and i.op in ('add','adc','xadd','rcl') or w == 'i' and i.op in ('adc','rcl'): vote -= 1
            conv = 'fp' if fp else 'sub' if force or vote >= 0 else 'add'
            for k, w in c: ins[k].conv[w] = conv
        for k, i in enumerate(ins):          # fuse "cmp r,0 / test r,r ; jz" into cbz
            if k+1 >= len(ins): break
            n = ins[k+1]; cc = is_cc(n.op)
            if i.op in ('cmp','test') and i.need == {'Z'} and set(i.cons) == {k+1} and cc and cc[0] == 'j' and cc[1] in ('e','ne') and not n.labels and len(preds[k+1]) == 1:
                if i.op == 'cmp' and i.ops[1] == ('i', 0) or i.op == 'test' and i.ops[0] == i.ops[1]:
                    i.fused = n; n.fused = i
        dirn = False
        for i in ins:
            if i.op == 'std': dirn = True
            elif i.op == 'cld': dirn = False
            i.std = dirn
        fnp = collections.defaultdict(bool)
        for i in ins:
            if PACKED.match(i.op): fnp[i.fn] = True
        for i in ins: i.merge = fnp[i.fn]
    # ---------------------------------------------------------------- flag emission
    def flipc(s): s.e('mrs x11, nzcv', 'eor x11, x11, #0x20000000', 'msr nzcv, x11')
    def fin(s, i, natural):
        if 'C' in i.need and i.conv['o'] != natural: s.flipc()
    def setlog(s, i, r, z):
        if not i.need: return
        r = s.n(r[1:] if r[1:].isdigit() else 'zr', z)
        add = 'C' in i.need and i.conv['o'] == 'add'
        if z < 4:
            m = (1 << 8*z)-1
            if i.need == {'Z'}: s.e('tst %s, #0x%x' % (r, m)); return
            if i.need & {'S','O'}: s.e('lsl w12, %s, #%d' % (r, 32-8*z))
            else: s.e('and w12, %s, #0x%x' % (r, m))
            r = 'w12'
        s.e('%s %s, #0' % ('cmn' if add else 'cmp', r))
    def setcbit(s, i, r):
        """CF := bit 0 of w-register r"""
        if 'C' not in i.need: return
        add = i.conv['o'] == 'add'
        if i.need == {'C'} and not i.through:
            s.e('cmp %s, #1' % r if add else 'negs wzr, %s' % r)
        else:
            if not add: s.e('eor %s, %s, #1' % (r, r))
            s.e('mrs x11, nzcv', 'bfi x11, x%s, #29, #1' % r[1:], 'msr nzcv, x11')
    # ---------------------------------------------------------------- one instruction
    def tr(s, i, k):
        s.fn = i.fn; op = i.op; O = i.ops
        cc = is_cc(op)
        if cc: return s.cond(i, cc)
        f = getattr(s, 'i_' + op, None)
        if f: return f(i, *O)
        return s.simd(i, op, O)
    def cond(s, i, cc):
        kind, c = cc
        if i.fused and kind == 'j':
            p = i.fused; z = s.size(*p.ops)
            r = s.rd(p.ops[0], z, 14)
            t = s.symx(*s.onesym(i.ops[0][1]))
            s.e('%s %s, %s' % ('cbz' if c == 'e' else 'cbnz', r, t)); return
        cv = i.conv.get('i')
        if cv is None: raise Err('no flag writer')
        if cv == 'fp':
            a = FPC.get(c)
            if a is None and c not in ('e','ne'): raise Err('fp cc %s' % c)
        elif c in ('p','np'): raise Err('int parity')
        else: a = (SUBC if cv == 'sub' else ADDC)[c]
        if kind == 'j':
            t = s.symx(*s.onesym(i.ops[0][1]))
            if a: s.e('b.%s %s' % (a, t))
            elif c == 'e': s.e('b.eq %s' % t, 'b.vs %s' % t)
            else: l = s.lab(); s.e('b.vs %s' % l, 'b.ne %s' % t, l + ':')
        elif kind == 'set':
            if a: s.e('cset w12, %s' % a)
            elif c == 'e': s.e('cset w12, eq', 'csinc w12, w12, wzr, vc')
            else: s.e('cset w12, ne', 'csel w12, w12, wzr, vc')
            s.wr(i.ops[0], 1, 'w12')
        else:
            z = i.ops[0][2]; d = s.n(i.ops[0][1], z); r = s.rd(i.ops[1], z, 14)
            if a: s.e('csel %s, %s, %s, %s' % (d, r, d, a))
            elif c == 'e': s.e('csel %s, %s, %s, eq' % (d, r, d), 'csel %s, %s, %s, vs' % (d, r, d))
            else: t = s.n(12, z); s.e('csel %s, %s, %s, ne' % (t, r, d), 'csel %s, %s, %s, vc' % (d, t, d))
    # moves
    def i_mov(s, i, d, a):
        z = s.size(d, a) if d[0] == 'r' or a[0] == 'r' else (d[1] or a[1])
        if d[0] == 'r':
            if z >= 4:
                R = s.n(d[1], z)
                if a[0] == 'i':
                    v = a[1] & ((1 << 8*z)-1)
                    s.e(mov_imm('w%d' % d[1] if v < (1 << 32) else R, v))
                elif a[0] == 'l':
                    sy, o = s.onesym(a[1]); s.e('adrp x%d, %s' % (d[1], s.symx(sy, o)), 'add x%d, x%d, :lo12:%s' % (d[1], d[1], s.symx(sy, o)))
                else:
                    r = s.rd(a, z, d[1])
                    if r != R or z == 4 and a[0] == 'r': s.e('mov %s, %s' % (R, r))
            else: s.wr(d, z, s.raw(a, z, 14))
        else:
            s.wr(d, z, s.raw(a, z, 14))
    def i_movzx(s, i, d, a):
        z = s.size(a); r = s.rd(a, z, d[1])
        if r != 'w%d' % d[1]: s.e('mov w%d, %s' % (d[1], r))
    def i_movsx(s, i, d, a):
        z = s.size(a); R = s.n(d[1], d[2])
        if a[0] == 'm': s.e('ldrs%s %s, %s' % ({1:'b',2:'h',4:'w'}[z], R, s.addr(a, z)))
        elif a[3]: s.e('sbfx %s, %s, #8, #8' % (R, s.n(a[1], d[2])))
        else: s.e('sxt%s %s, w%d' % ({1:'b',2:'h',4:'w'}[z], R, a[1]))
    def i_movsxd(s, i, d, a): s.i_movsx(i, d, a if a[0] == 'r' else ('m', 4) + a[2:])
    def i_lea(s, i, d, a): s.lea(a, s.n(d[1], d[2]))
    def i_bswap(s, i, d): R = s.n(d[1], d[2]); s.e('rev %s, %s' % (R, R))
    def i_cdq(s, i): s.e('asr w2, w8, #31')
    def i_cqo(s, i): s.e('asr x2, x8, #63')
    def i_cdqe(s, i): s.e('sxtw x8, w8')
    def i_push(s, i, a):
        s.e('str %s, [x28, #-8]!' % s.rd(a if a[0] != 'm' else ('m', 8) + a[2:], 8, 14))
    def i_pop(s, i, a):
        if a[0] == 'r': s.e('ldr x%d, [x28], #8' % a[1])
        else: s.e('ldr x14, [x28], #8'); s.wr(('m', 8) + a[2:], 8, 'x14')
    def excl(s, a, z, body, old='14', new='15'):
        """atomic read-modify-write; body(oldreg,newreg) emits the update"""
        p = s.flat(s.addr(a, z)); l = s.lab(); sf = {1:'b',2:'h',4:'',8:''}[z]
        s.e(l + ':', 'ldaxr%s %s, %s' % (sf, s.n(old, z), p)); body(s.n(old, z), s.n(new, z))
        s.e('stlxr%s w13, %s, %s' % (sf, s.n(new, z), p), 'cbnz w13, %s' % l, 'dmb ish')
    def i_xchg(s, i, a, b):
        if b[0] == 'm': a, b = b, a
        if a[0] == 'm':
            z = b[2]; p = s.flat(s.addr(a, z)); l = s.lab(); r = s.n(b[1], z)
            s.e(l + ':', 'ldaxr %s, %s' % (s.n(14, z), p), 'stlxr w13, %s, %s' % (r, p), 'cbnz w13, %s' % l, 'dmb ish', 'mov %s, %s' % (r, s.n(14, z))); return
        z = a[2]
        if z == 1:
            if a[1] != b[1] or a[3] == b[3]: raise Err('xchg8')
            s.e('rev16 w12, w%d' % a[1], 'bfi x%d, x12, #0, #16' % a[1]); return
        A, B, T = s.n(a[1], z), s.n(b[1], z), s.n(12, z)
        s.e('mov %s, %s' % (T, A), 'mov %s, %s' % (A, B), 'mov %s, %s' % (B, T))
    def i_xadd(s, i, a, b):
        z = b[2]
        s.excl(a, z, lambda o, n: s.e('add %s, %s, %s' % (n, o, s.n(b[1], z))))
        if i.need: raise Err('xadd flags')
        s.e('mov %s, %s' % (s.n(b[1], z), s.n(14, z)))
    # add / sub family
    def shifted(s, i, op, a, b, z):
        """flags of an 8/16-bit add/sub: do it in the top bits"""
        sh = 32-8*z
        s.e('lsl w12, %s, #%d' % (a, sh))
        if isinstance(b, int):
            v = (b << sh) & 0xffffffff
            if v == 0: s.e('%s w12, #0' % op)
            else: s.e(mov_imm('w13', v), '%s w12, w13' % op)
        else: s.e('%s w12, %s, lsl #%d' % (op, b, sh))
    def arith(s, i, d, a, op, store=True):
        z = s.size(d, a) if 'r' in (d[0], a[0]) else (d[1] or a[1])
        nat = 'add' if op == 'add' else 'sub'
        if i.pre == 'lock':
            b = s.rd(a, z, 12); s.excl(d, z, lambda o, n: s.e('%s %s, %s, %s' % (op, n, o, b)))
            if i.need: s.e('cmp %s, #0' % s.n(15, z))
            return
        fl = 's' if i.need else ''
        if not store:
            x = s.raw(d, z, 14) if z >= 4 else None
            if z < 4:
                if i.need <= {'C','Z'} and op == 'sub':
                    x = s.rd(d, z, 14)
                    if a[0] == 'i': s.cmpi(x, a[1] & ((1 << 8*z)-1))
                    else: s.e('cmp %s, %s' % (x, s.rd(a, z, 15)))
                else:
                    x = s.raw(d, z, 14)
                    s.shifted(i, 'cmp', x, a[1] if a[0] == 'i' else s.raw(a, z, 15), z)
            elif a[0] == 'i': s.cmpi(x, a[1])
            else: s.e('cmp %s, %s' % (x, s.rd(a, z, 15)))
            s.fin(i, 'sub'); return
        if a[0] != 'i': b = s.raw(a, z, 15)
        x, wb = s.rmw(d, z, 14)
        if z >= 4:
            R = s.dst(d, z, 14)
            if a[0] == 'i':
                v = a[1]
                if fl: s.addsi(op, R, x, v)
                else: s.addi(R, x, v if op == 'add' else -v)
            else: s.e('%s%s %s, %s, %s' % (op, fl, R, x, b))
            wb(R)
        else:
            if fl: s.shifted(i, 'cmn' if op == 'add' else 'cmp', x, a[1] if a[0] == 'i' else b, z)
            if a[0] == 'i': s.addi('w14', x, (a[1] if op == 'add' else -a[1]))
            else: s.e('%s w14, %s, %s' % (op, x, b))
            wb('w14')
        if fl: s.fin(i, nat)
    def cmpi(s, x, v): s.addsi('sub', 'xzr' if x[0] == 'x' else 'wzr', x, v)
    def addsi(s, op, R, x, v):
        n = len(s.o); s.addsi_(op, R, x, v)
        if R[1:] == 'zr': s.o[-1] = re.sub(r'^(sub|add)s \w+, ', lambda m: 'cmp ' if m[1] == 'sub' else 'cmn ', s.o[-1])
    def addsi_(s, op, R, x, v):
        w = 64 if x[0] == 'x' else 32
        v &= (1 << w)-1
        if v >> (w-1): v -= 1 << w
        if is_addimm(v): s.e('%ss %s, %s, #%d' % (op, R, x, v))
        elif v < 0 and is_addimm(-v): s.e('%ss %s, %s, #%d' % ('sub' if op == 'add' else 'add', R, x, -v))
        else: s.e(mov_imm(s.n(13, w//8), v), '%ss %s, %s, %s' % (op, R, x, s.n(13, w//8)))
    def i_add(s, i, d, a): s.arith(i, d, a, 'add')
    def i_sub(s, i, d, a): s.arith(i, d, a, 'sub')
    def i_cmp(s, i, d, a):
        if i.fused or not i.need: return
        s.arith(i, d, a, 'sub', False)
    def incdec(s, i, d, op):
        keep = 'C' in i.through and i.need
        if keep: s.e('cset w15, cs')
        cs = i.conv.get('o'); s.arith(i, d, ('i', 1), op)
        if keep: s.e('mrs x11, nzcv', 'bfi x11, x15, #29, #1', 'msr nzcv, x11')
    def i_inc(s, i, d): s.incdec(i, d, 'add')
    def i_dec(s, i, d): s.incdec(i, d, 'sub')
    def carry(s, i, d, a, op, nat):
        z = s.size(d, a)
        b = s.rd(a, z, 15); x, wb = s.rmw(d, z, 14); R = s.dst(d, z, 14)
        if i.conv['i'] != nat: s.flipc()
        s.e('%s%s %s, %s, %s' % (op, 's' if i.need else '', R, x, b)); wb(R); s.fin(i, nat)
    def i_adc(s, i, d, a): s.carry(i, d, a, 'adc', 'add')
    def i_sbb(s, i, d, a): s.carry(i, d, a, 'sbc', 'sub')
    def i_rcl(s, i, d, n):
        if n != ('i', 1): raise Err('rcl')
        z = s.size(d); x, wb = s.rmw(d, z, 14); R = s.dst(d, z, 14)
        if i.conv['i'] != 'add': s.flipc()
        s.e('adc%s %s, %s, %s' % ('s' if i.need else '', R, x, x)); wb(R); s.fin(i, 'add')
    def i_cmc(s, i):
        if i.need and i.conv['i'] == i.conv['o']: s.flipc()
    def i_clc(s, i):
        if i.need: s.e('cmp wzr, wzr' if i.conv['o'] == 'sub' else 'cmn wzr, wzr')
    def i_neg(s, i, d):
        z = s.size(d); x, wb = s.rmw(d, z, 14); R = s.dst(d, z, 14)
        s.e('neg%s %s, %s' % ('s' if i.need else '', R, x)); wb(R); s.fin(i, 'sub')
    def i_not(s, i, d):
        z = s.size(d); x, wb = s.rmw(d, z, 14); R = s.dst(d, z, 14); s.e('mvn %s, %s' % (R, x)); wb(R)
    # logic
    def logic(s, i, d, a, op):
        z = s.size(d, a) if 'r' in (d[0], a[0]) else (d[1] or a[1]); W = max(z, 4); m = (1 << 8*W)-1
        if d == a and op == 'eor' and d[0] == 'r':
            if z >= 4: s.e('mov w%d, #0' % d[1]); s.setlog(i, 'w%d' % d[1], z)
            else: s.e('bfi x%d, xzr, #%d, #%d' % (d[1], d[3], 8*z)); s.setlog(i, 'wzr', z)
            return
        if a[0] != 'i': b = s.raw(a, z, 15)
        x, wb = s.rmw(d, z, 14); R = s.dst(d, z, 14)
        if a[0] == 'i':
            v = a[1] & ((1 << 8*z)-1)
            if z < 4 and op == 'and': v |= m & ~((1 << 8*z)-1)
            if is_bitmask(v, 8*W): s.e('%s %s, %s, #0x%x' % (op, R, x, v))
            elif v == 0 and op == 'and': s.e(mov_imm(R, 0))
            elif v == 0: s.e('mov %s, %s' % (R, x))
            elif v == m: s.e({'and': 'mov %s, %s' % (R, x), 'orr': mov_imm(R, -1), 'eor': 'mvn %s, %s' % (R, x)}[op])
            else: t = s.n(13, W); s.e(mov_imm(t, v), '%s %s, %s, %s' % (op, R, x, t))
        elif d == a:
            if R != x or z == 4: s.e('mov %s, %s' % (R, x))
        else: s.e('%s %s, %s, %s' % (op, R, x, b))
        wb(R); s.setlog(i, R, z)
        if s.o and op == 'and' and z >= 4 and d[0] == 'r' and s.o[-1] == 'cmp %s, #0' % R and s.o[-2].startswith('and %s,' % R) and 'C' not in i.need:
            s.o.pop(); s.o[-1] = 'ands' + s.o[-1][3:]
    def i_and(s, i, d, a): s.logic(i, d, a, 'and')
    def i_or(s, i, d, a): s.logic(i, d, a, 'orr')
    def i_xor(s, i, d, a): s.logic(i, d, a, 'eor')
    def i_test(s, i, d, a):
        if i.fused or not i.need: return
        if d[0] == 'i' or (a[0] == 'm'): d, a = a, d
        z = s.size(d, a) if 'r' in (d[0], a[0]) else d[1]; W = max(z, 4)
        x = s.raw(d, z, 14)
        if d == a: s.setlog(i, x, z); return
        if a[0] == 'i':
            v = a[1] & ((1 << 8*z)-1)
            b = '#0x%x' % v if is_bitmask(v, 8*W) else None
            if not b: b = s.n(13, W); s.e(mov_imm(b, v))
        else: b = s.raw(a, z, 15)
        if 'C' not in i.need and (z >= 4 or (a[0] == 'i' and i.need == {'Z'})): s.e('tst %s, %s' % (x, b)); return
        t = s.n(12, W); s.e('and %s, %s, %s' % (t, x, b)); s.setlog(i, t, z)
    # shifts
    def shift(s, i, d, c, op):
        z = d[2] if d[0] == 'r' else d[1]; bits = 8*z
        x, wb = s.rmw(d, z, 14); R = s.dst(d, z, 14)
        if c[0] == 'i':
            n = c[1] & (63 if z == 8 else 31)
            if n == 0:
                if i.need: raise Err('shift by 0 with flags')
                if z == 4 and d[0] == 'r': s.e('mov %s, %s' % (R, R))
                return
            if z < 4:
                if 'C' in i.need:
                    if op != 'lsl': raise Err('narrow shift CF')
                    s.e('ubfx w15, %s, #%d, #1' % (x, bits-n))
                if op == 'lsl': s.e('lsl w14, %s, #%d' % (x, n))
                elif op == 'lsr': s.e('ubfx w14, %s, #%d, #%d' % (x, n, bits-n))
                elif op == 'rol' and z == 2 and n == 8: s.e('rev16 w14, %s' % x)
                elif op in ('rol','ror') and z == 2:
                    n = n if op == 'ror' else 16-n
                    s.e('and w12, %s, #0xffff' % x, 'orr w12, w12, w12, lsl #16', 'lsr w14, w12, #%d' % n)
                else: raise Err('narrow shift')
                wb('w14'); s.shflags(i, 'w14', z); return
            if 'C' in i.need:
                if op in ('rol','ror'): raise Err('rot CF')
                b = bits-n if op == 'lsl' else n-1
                s.e('ubfx %s, %s, #%d, #1' % (s.n(15, z), x, b))
            s.e({'rol': 'ror %s, %s, #%d' % (R, x, bits-n)}.get(op, '%s %s, %s, #%d' % (op, R, x, n)))
        else:
            if c[0] != 'r' or c[1] != 3: raise Err('shift count')
            if i.need: s.warn.append('%d: flags of a shift by cl' % i.line)
            if 'C' in i.need: raise Err('cl CF')
            if z < 4: raise Err('narrow cl')
            cr = s.n(3, z)
            if op == 'rol': s.e('neg w12, w3'); cr = s.n(12, z); op = 'ror'
            s.e('%s %s, %s, %s' % (op, R, x, cr))
        wb(R); s.shflags(i, R, z)
    def shflags(s, i, R, z):
        if i.need == {'C'}: s.setcbit(i, 'w15')
        elif i.need:
            c0 = 'C' in i.need; sv = i.need; i.need = i.need - {'C'}; s.setlog(i, R, z); i.need = sv
            if c0: i.through = i.through | {'Z'}; s.setcbit(i, 'w15')
    def i_shl(s, i, d, c): s.shift(i, d, c, 'lsl')
    def i_shr(s, i, d, c): s.shift(i, d, c, 'lsr')
    def i_sar(s, i, d, c): s.shift(i, d, c, 'asr')
    def i_rol(s, i, d, c): s.shift(i, d, c, 'rol')
    def i_ror(s, i, d, c): s.shift(i, d, c, 'ror')
    def i_shld(s, i, d, a, c):
        if i.need: raise Err('shld flags')
        A, B = s.n(d[1], d[2]), s.n(a[1], d[2]); s.e('extr %s, %s, %s, #%d' % (A, A, B, 8*d[2]-c[1]))
    def i_shrd(s, i, d, a, c):
        if i.need: raise Err('shrd flags')
        A, B = s.n(d[1], d[2]), s.n(a[1], d[2]); s.e('extr %s, %s, %s, #%d' % (A, B, A, c[1]))
    def bits(s, i, d, c, op):
        z = d[2] if d[0] == 'r' else (d[1] or 4); T = s.n(12, z); a = None
        if d[0] == 'm':
            if c[0] == 'r':
                s.lea(d, 'x16'); s.e('asr w11, w%d, #5' % c[1], 'add x16, x16, w11, sxtw #2'); a = '[x16]'
                if z != 4: raise Err('bt64 mem')
            else: a = s.addr(d, z)
            x = s.n(14, z); s.e('ldr %s, %s' % (x, a))
        else: x = s.n(d[1], z)
        if c[0] == 'i': n = c[1] & (8*z-1); s.e('ubfx %s, %s, #%d, #1' % (s.n(15, z), x, n))
        else: s.e('lsr %s, %s, %s' % (s.n(15, z), x, s.n(c[1], z)), 'and w15, w15, #1')
        if op:
            R = x if d[0] == 'r' else s.n(14, z)
            if c[0] == 'i':
                v = 1 << (c[1] & (8*z-1))
                if op == 'bic': op, v = 'and', ~v & ((1 << 8*z)-1)
                s.e('%s %s, %s, #0x%x' % (op, R, x, v))
            else: s.e('mov w12, #1', 'lsl %s, %s, %s' % (T, T, s.n(c[1], z)), '%s %s, %s, %s' % (op, R, x, T))
            if a: s.e('str %s, %s' % (R, a))
        s.setcbit(i, 'w15')
    def i_bt(s, i, d, c):
        if i.need: s.bits(i, d, c, None)
    def i_bts(s, i, d, c): s.bits(i, d, c, 'orr')
    def i_btr(s, i, d, c): s.bits(i, d, c, 'bic')
    def bscan(s, i, d, a, fwd):
        z = d[2]; x = s.rd(a, z, 14); R = s.n(d[1], z)
        if i.need: s.e('cmp %s, #0' % x)
        if fwd: s.e('rbit %s, %s' % (R, x), 'clz %s, %s' % (R, R))
        else: s.e('clz %s, %s' % (R, x), 'eor %s, %s, #%d' % (R, R, 8*z-1))
    def i_bsf(s, i, d, a): s.bscan(i, d, a, True)
    def i_bsr(s, i, d, a): s.bscan(i, d, a, False)
    # multiply / divide
    def i_imul(s, i, d, a, c=None):
        if i.need: raise Err('imul flags')
        z = d[2]; R = s.n(d[1], z)
        if c is None and a[0] == 'i': a, c = d, a
        x = s.rd(a, z, 14)
        y = R if c is None else None
        if c is not None:
            v = c[1]
            if v > 0 and v & (v-1) == 0: s.e('lsl %s, %s, #%d' % (R, x, v.bit_length()-1)); return
            y = s.n(13, z); s.e(mov_imm(y, v))
        s.e('mul %s, %s, %s' % (R, x, y))
    def i_mul(s, i, a):
        if i.need: raise Err('mul flags')
        z = s.size(a); x = s.rd(a, z, 14)
        if z == 8: s.e('umulh x12, x8, %s' % x, 'mul x8, x8, %s' % x, 'mov x2, x12')
        else: raise Err('mul')
    def prior(s, k, ops):
        """is rdx known to come from one of ops right before instruction k?"""
        for j in range(k, max(k-4, 0), -1):
            if s.ins[j].labels: return False
            p = s.ins[j-1]
            if p.op in ops and (p.op != 'xor' or (p.ops[0] == p.ops[1] and p.ops[0][:2] == ('r', 2) and p.ops[0][2] >= 4)): return True
            if p.op in ('call','div','idiv','mul','jmp','ret','cdq','cqo') or (p.ops and p.ops[0][:2] == ('r', 2)): return False
        return False
    def i_div(s, i, a):
        z = s.size(a); x = s.rd(a, z, 15); k0 = s.prior(s.k, ('xor',))
        if z == 8:
            f = ['udiv x12, x8, %s' % x, 'msub x2, x12, %s, x8' % x, 'mov x8, x12']
            if x in ('x8','x2'): f = ['mov x15, %s' % x] + [l.replace(', %s,' % x, ', x15,') if 'msub' in l else l for l in f]; f[1] = 'udiv x12, x8, x15'
            if k0 and x != 'x2': s.e(f); return
            l1, l2 = s.lab(), s.lab()
            s.e('cbnz x2, %s' % l1, f, 'b %s' % l2, l1 + ':', 'mov x15, %s' % x if x != 'x15' else [], 'bl __udiv128', l2 + ':')
        elif z == 4:
            if k0 and x != 'w2': s.e('mov w15, %s' % x if x != 'w15' else [], 'udiv w12, w8, w15', 'msub w2, w12, w15, w8', 'mov w8, w12')
            else: s.e('mov w15, %s' % x, 'mov w12, w8', 'bfi x12, x2, #32, #32', 'udiv x13, x12, x15', 'msub x2, x13, x15, x12', 'mov w2, w2', 'mov w8, w13')
        else: raise Err('div')
    def i_idiv(s, i, a):
        z = s.size(a); x = s.rd(a, z, 15); T, Q, A, D = s.n(15, z), s.n(12, z), s.n(8, z), s.n(2, z)
        if not s.prior(s.k, ('cdq','cqo')): raise Err('idiv without cdq')
        s.e('mov %s, %s' % (T, x) if x != T else [], 'sdiv %s, %s, %s' % (Q, A, T), 'msub %s, %s, %s, %s' % (D, Q, T, A), 'mov %s, %s' % (A, Q))
    # control
    def i_call(s, i, a):
        if a[0] == 'l': s.e('call %s' % s.symx(*s.onesym(a[1]))); return
        r = s.rd(a if a[0] == 'r' else ('m', 8) + a[2:], 8, 14)
        s.e('callr %s' % r)
    def i_jmp(s, i, a):
        if a[0] == 'l': s.e('b %s' % s.symx(*s.onesym(a[1])))
        else: s.e('br %s' % s.rd(a, 8, 16))
    def i_ret(s, i): s.e('return')
    def i_syscall(s, i): s.e('syscall')
    def i_cpuid(s, i): s.e('bl __cpuid')
    def i_xgetbv(s, i): s.e('mov w8, #0', 'mov w2, #0')
    def i_hlt(s, i): s.e('brk #0')
    def i_ud2(s, i): s.e('udf #0')
    def i_pause(s, i): s.e('yield')
    # x87: the few uses are straight-line, so the register stack is resolved here
    # (st values live in d20..d27; the C library-style kernels are in rt.S)
    def st(s, n=0): return 'd%d' % (20 + len(s.x87) - 1 - n)
    x87 = []
    def i_fld(s, i, a):
        a = s.addr(a, a[1]) if a[0] == 'm' else a; s.x87.append(0)
        if i.ops[0][1] == 4: s.e('ldr s16, %s' % a, 'fcvt %s, s16' % s.st())
        else: s.e('ldr %s, %s' % (s.st(), a))
    def i_fstp(s, i, d):
        if d[1] == 4: a = s.addr(d, 4); s.e('fcvt s16, %s' % s.st(), 'str s16, %s' % a)
        else: s.e('str %s, %s' % (s.st(), s.addr(d, 8)))
        s.x87.pop()
    def sincos(s): s.e('fmov d16, %s' % s.st(), 'bl __sincos')
    def i_fsin(s, i): s.sincos(); s.e('fmov %s, d16' % s.st())
    def i_fcos(s, i): s.sincos(); s.e('fmov %s, d17' % s.st())
    def i_fsincos(s, i): s.sincos(); s.e('fmov %s, d16' % s.st()); s.x87.append(0); s.e('fmov %s, d17' % s.st())
    def i_fpatan(s, i): s.e('fmov d16, %s' % s.st(1), 'fmov d17, %s' % s.st(), 'bl __atan2'); s.x87.pop(); s.e('fmov %s, d16' % s.st())
    def i_std(s, i): pass
    def i_cld(s, i): pass
    def rep(s, i, n):
        if i.pre != 'rep': raise Err('string op without rep')
        s.e('bl __rep_%s%s' % (n, '_down' if i.std else ''))
    def i_movsb(s, i): s.rep(i, 'movsb')
    def i_stosb(s, i): s.rep(i, 'stosb')
    def i_stosd(s, i): s.rep(i, 'stosd')
    # ---------------------------------------------------------------- simd
    def vs(s, o, z, t):
        """scalar/vector source -> register number"""
        if o[0] == 'x': return o[1]
        s.e('ldr %s%d, %s' % ({4:'s',8:'d',16:'q'}[z], t, s.addr(o, z))); return t
    def put(s, i, d, z, t):
        """scalar result t -> d, keeping the upper lanes only where packed code can see them"""
        c = 's' if z == 4 else 'd'
        if i.merge: s.e('mov v%d.%s[0], v%d.%s[0]' % (d, c, t, c))
        elif d != t: s.e('fmov %s%d, %s%d' % (c, d, c, t))
    def toint(s, i, d, a, fz, mode):
        x = s.vs(a, fz, 16); z = d[2]; c = 'd' if fz == 8 else 's'; l = s.lab()
        lo, wd, bias = (52, 11, 1023) if fz == 8 else (23, 8, 127)
        g = 'x' if fz == 8 else 'w'
        # out of range and NaN give 0x80000000... on x86, ARM saturates
        s.e('fmov %s12, %s%d' % (g, c, x), 'ubfx %s12, %s12, #%d, #%d' % (g, g, lo, wd), 'sub w12, w12, #%d' % (bias+8*z-1),
            '%s %s, %s%d' % (mode, s.n(d[1], z), c, x), 'tbnz w12, #31, %s' % l, 'mov %s, #0x%x' % (s.n(d[1], z), 1 << (8*z-1)), l + ':')
    def simd(s, i, op, O):
        e = s.e
        d = O[0] if O else None; a = O[1] if len(O) > 1 else None
        if any(o[0] == 'y' for o in O): e('brk #0x256'); s.stats['ymm'] += 1; return
        if op in ('movsd','movss'):
            z = 8 if op == 'movsd' else 4; c = 'd' if z == 8 else 's'
            if a[0] == 'm': e('ldr %s%d, %s' % (c, d[1], s.addr(a, z)))
            elif d[0] == 'm': e('str %s%d, %s' % (c, a[1], s.addr(d, z)))
            elif d[1] != a[1]: e('mov v%d.%s[0], v%d.%s[0]' % (d[1], c, a[1], c))
            return
        if op in ('movaps','movapd','movups','movupd','movdqa','movdqu'):
            if a[0] == 'm': e('ldr q%d, %s' % (d[1], s.addr(a, 16)))
            elif d[0] == 'm': e('str q%d, %s' % (a[1], s.addr(d, 16)))
            else: e('mov v%d.16b, v%d.16b' % (d[1], a[1]))
            return
        if op in ('movd','movq'):
            z = 4 if op == 'movd' else 8; c = 's' if z == 4 else 'd'
            if d[0] == 'x':
                if a[0] == 'm': e('ldr %s%d, %s' % (c, d[1], s.addr(a, z)))
                elif a[0] == 'r': e('fmov %s%d, %s' % (c, d[1], s.n(a[1], z)))
                else: e('fmov %s%d, %s%d' % (c, d[1], c, a[1]))
            elif d[0] == 'r': e('fmov %s, %s%d' % (s.n(d[1], z), c, a[1]))
            else: e('str %s%d, %s' % (c, a[1], s.addr(d, z)))
            return
        if op in ('pxor','xorps','xorpd') and d == a: e('movi v%d.2d, #0' % d[1]); return
        m = re.fullmatch(r'(add|sub|mul|div)(ss|sd)', op)
        if m:
            z = 8 if m[2] == 'sd' else 4; c = 'd' if z == 8 else 's'; b = s.vs(a, z, 16)
            t = 17 if i.merge else d[1]
            e('%s %s%d, %s%d, %s%d' % (SC[m[1]], c, t, c, d[1], c, b)); s.put(i, d[1], z, t); return
        m = re.fullmatch(r'(min|max|sqrt)(ss|sd)', op)
        if m:
            z = 8 if m[2] == 'sd' else 4; c = 'd' if z == 8 else 's'; b = s.vs(a, z, 16)
            if m[1] == 'sqrt':
                t = 17 if i.merge else d[1]; e('fsqrt %s%d, %s%d' % (c, t, c, b))
            else:
                t = 17; p, q = (b, d[1]) if m[1] == 'min' else (d[1], b)
                e('fcmgt %s17, %s%d, %s%d' % (c, c, p, c, q), 'bsl v17.8b, v%d.8b, v%d.8b' % (d[1], b))
            s.put(i, d[1], z, t); return
        if op in FPCMP:
            z = 8 if op.endswith('sd') else 4; c = 'd' if z == 8 else 's'
            if i.need: b = s.vs(a, z, 16); e('fcmp %s%d, %s%d' % (c, d[1], c, b))
            return
        if op in ('cvtsi2sd','cvtsi2ss'):
            z = 8 if op.endswith('sd') else 4; c = 'd' if z == 8 else 's'
            t = 17 if i.merge else d[1]
            e('scvtf %s%d, %s' % (c, t, s.rd(a, s.size(a), 14))); s.put(i, d[1], z, t); return
        if op in ('cvtsd2ss','cvtss2sd'):
            f, t = (8, 4) if op == 'cvtsd2ss' else (4, 8); b = s.vs(a, f, 16); r = 17 if i.merge else d[1]
            e('fcvt %s%d, %s%d' % ('d' if t == 8 else 's', r, 'd' if f == 8 else 's', b)); s.put(i, d[1], t, r); return
        m = re.fullmatch(r'cvt(t?)(ss|sd)2si', op)
        if m: s.toint(i, d, a, 8 if m[2] == 'sd' else 4, 'fcvtzs' if m[1] else 'fcvtns'); return
        if op in VSH: n, t = VSH[op]; e('%s v%d.%s, v%d.%s, #%d' % (n, d[1], t, d[1], t, a[1])); return
        if op == 'pslldq': e('movi v17.2d, #0', 'ext v%d.16b, v17.16b, v%d.16b, #%d' % (d[1], d[1], 16-a[1])); return
        if op == 'psrldq': e('movi v17.2d, #0', 'ext v%d.16b, v%d.16b, v17.16b, #%d' % (d[1], d[1], a[1])); return
        if op == 'pmovmskb':
            e('ushr v17.16b, v%d.16b, #7' % a[1], 'usra v17.8h, v17.8h, #7', 'usra v17.4s, v17.4s, #14', 'usra v17.2d, v17.2d, #28',
              'umov w%d, v17.b[0]' % d[1], 'umov w12, v17.b[8]', 'orr w%d, w%d, w12, lsl #8' % (d[1], d[1])); return
        if op == 'movmskps':
            e('ushr v17.4s, v%d.4s, #31' % a[1], 'usra v17.2d, v17.2d, #31', 'umov w%d, v17.b[0]' % d[1], 'umov w12, v17.b[8]', 'orr w%d, w%d, w12, lsl #2' % (d[1], d[1])); return
        if d is None or d[0] != 'x': raise Err('unknown instruction')
        D = d[1]; A = s.vs(a, 16, 16)
        if op in VI: n, t = VI[op]; e('%s v%d.%s, v%d.%s, v%d.%s' % (n, D, t, D, t, A, t)); return
        if op == 'andnps': e('bic v%d.16b, v%d.16b, v%d.16b' % (D, A, D)); return
        if op in ('minps','maxps'):
            p, q = (A, D) if op == 'minps' else (D, A)
            e('fcmgt v17.4s, v%d.4s, v%d.4s' % (p, q), 'bsl v17.16b, v%d.16b, v%d.16b' % (D, A), 'mov v%d.16b, v17.16b' % D); return
        if op == 'cmpltps': e('fcmgt v%d.4s, v%d.4s, v%d.4s' % (D, A, D)); return
        if op == 'cvtdq2ps': e('scvtf v%d.4s, v%d.4s' % (D, A)); return
        if op in ('cvttps2dq','cvtps2dq'):
            e('movi v17.4s, #0x4f, lsl #24', 'fcmge v18.4s, v%d.4s, v17.4s' % A, 'fcmeq v19.4s, v%d.4s, v%d.4s' % (A, A),
              '%s v%d.4s, v%d.4s' % ('fcvtzs' if op[3:5] == 'tt' or op.startswith('cvtt') else 'fcvtns', D, A),
              'orn v18.16b, v18.16b, v19.16b', 'movi v17.4s, #0x80, lsl #24', 'bit v%d.16b, v17.16b, v18.16b' % D); return
        if op == 'pmulhuw':
            e('umull v17.4s, v%d.4h, v%d.4h' % (D, A), 'umull2 v18.4s, v%d.8h, v%d.8h' % (D, A), 'uzp2 v%d.8h, v17.8h, v18.8h' % D); return
        if op == 'packuswb': e('sqxtun v17.8b, v%d.8h' % D, 'sqxtun2 v17.16b, v%d.8h' % A, 'mov v%d.16b, v17.16b' % D); return
        if op == 'packssdw': e('sqxtn v17.4h, v%d.4s' % D, 'sqxtn2 v17.8h, v%d.4s' % A, 'mov v%d.16b, v17.16b' % D); return
        if op == 'pshufb': e('movi v17.16b, #0x8f', 'and v17.16b, v17.16b, v%d.16b' % A, 'tbl v%d.16b, {v%d.16b}, v17.16b' % (D, D)); return
        if op == 'aesenc': e('movi v17.2d, #0', 'aese v%d.16b, v17.16b' % D, 'aesmc v%d.16b, v%d.16b' % (D, D), 'eor v%d.16b, v%d.16b, v%d.16b' % (D, D, A)); return
        if op == 'aesenclast': e('movi v17.2d, #0', 'aese v%d.16b, v17.16b' % D, 'eor v%d.16b, v%d.16b, v%d.16b' % (D, D, A)); return
        n = O[2][1]; f = [(n >> 2*j) & 3 for j in range(4)]
        if op == 'pshufd':
            if len(set(f)) == 1: e('dup v%d.4s, v%d.s[%d]' % (D, A, f[0]))
            elif n == 0x4e: e('ext v%d.16b, v%d.16b, v%d.16b, #8' % (D, A, A))
            elif n == 0xb1: e('rev64 v%d.4s, v%d.4s' % (D, A))
            elif n in (0xee, 0x44): e('dup v%d.2d, v%d.d[%d]' % (D, A, n == 0xee))
            else: e(['mov v17.s[%d], v%d.s[%d]' % (j, A, f[j]) for j in range(4)], 'mov v%d.16b, v17.16b' % D)
            return
        if op == 'shufps': e(['mov v17.s[%d], v%d.s[%d]' % (j, D if j < 2 else A, f[j]) for j in range(4)], 'mov v%d.16b, v17.16b' % D); return
        if op in ('pshuflw','pshufhw'):
            b = 4 if op == 'pshufhw' else 0
            e('mov v17.16b, v%d.16b' % A, ['mov v17.h[%d], v%d.h[%d]' % (b+j, A, b+f[j]) for j in range(4) if f[j] != j], 'mov v%d.16b, v17.16b' % D); return
        if op == 'pclmulqdq': e('dup v17.2d, v%d.d[%d]' % (D, n & 1), 'dup v18.2d, v%d.d[%d]' % (A, (n >> 4) & 1), 'pmull v%d.1q, v17.1d, v18.1d' % D); return
        if op == 'aeskeygenassist':
            e('movi v19.2d, #0', 'dup v17.4s, v%d.s[1]' % A, 'dup v18.4s, v%d.s[3]' % A, 'aese v17.16b, v19.16b', 'aese v18.16b, v19.16b',
              'mov w13, #%d' % n, 'fmov w12, s17', 'eor w12, w13, w12, ror #8', 'mov v17.s[1], w12', 'fmov w12, s18', 'eor w12, w13, w12, ror #8',
              'mov v18.s[1], w12', 'zip1 v%d.2d, v17.2d, v18.2d' % D); return
        raise Err('unknown instruction')
    # ---------------------------------------------------------------- data
    def data(s, op, a, fn, out):
        s.fn = fn
        if op.startswith('res'):
            n = s.ex(a).val() * {'b':1,'w':2,'d':4,'q':8}[op[3]]; out.append('.skip %d' % n); return
        if op == 'times':
            m = re.match(r'^(.*?)\s*\b(db|dw|dd|dq|nop)\b\s*(.*)$', a, re.S)
            n = s.ex(m[1]).val()
            if m[2] == 'nop': out.append('.skip %d' % n); return
            t = []; s.data(m[2], m[3], fn, t); out.append('.rept %d' % n); out.extend(t); out.append('.endr'); return
        z = {'db':1,'dw':2,'dd':4,'dq':8}[op]; d = {1:'.byte',2:'.hword',4:'.word',8:'.xword'}[z]; num = []
        def fl():
            if num: out.append('%s %s' % (d, ', '.join(num))); num.clear()
        for x in split_ops(a):
            if x and x[0] in '\'"`' and x[-1] == x[0] and TOK.match(x) and TOK.match(x).end() == len(x):
                b = unq(x)
                if z == 1 and len(b) != 1:
                    fl(); out.append('.ascii "%s"' % ''.join(chr(c) if 32 <= c < 127 and c not in (34, 92) else '\\%03o' % c for c in b)); continue
                b = b + b'\0' * (-len(b) % z)
                num += ['0x%x' % int.from_bytes(b[j:j+z], 'little') for j in range(0, len(b), z)]; continue
            v = s.ex(x)
            if v.const():
                v = v.val()
                if isinstance(v, float): v = int.from_bytes(struct.pack('<d' if z == 8 else '<f', v), 'little'); num.append('0x%x' % v)
                else: num.append(str(v) if -1024 < v < 1024 else '0x%x' % (v & ((1 << 8*z)-1)))
            else:
                t = ''
                for q, c in sorted(((q, c) for q, c in v.items() if q is not None and c), key=lambda p: -p[1]):
                    if abs(c) != 1: raise Err('data coef')
                    t += ('-' if c < 0 else '+' if t else '') + (q if q == '.' else s.mangle(q))
                k = v.get(None, 0); num.append(t + ('%+d' % k if k else ''))
        fl()
    # ---------------------------------------------------------------- output
    def comment(s, line):
        t = s.src[line-1] if 0 < line <= len(s.src) else ''
        q = None
        for p, ch in enumerate(t):
            if q: q = None if ch == q else q
            elif ch in '\'"`': q = ch
            elif ch == ';': return t[:p].strip(), t[p+1:].strip()
        return t.strip(), ''
    def run(s, overrides):
        s.parse(); s.flow()
        out = ['// Translated from %s by arm64/tools/x2a.py. Do not edit: change the' % s.path, '// source, the translator or a file in arm64/overrides, then run "make arm64-gen".',
               '', '.include "macros.inc"', '']
        last = 0; k = 0; seen = set(); skipfn = None; errs = []; prev = None; secs = {}
        inmac = set(); f = False
        for n, t in enumerate(s.src, 1):
            if t.startswith('%macro'): f = True
            if f: inmac.add(n)
            if t.startswith('%endmacro'): f = False
        intext = odd = False
        def notes(cur):
            nonlocal last
            if cur <= last: return
            for n in range(last+1, cur):
                t = s.src[n-1].strip()
                if n in inmac: continue
                if t.startswith(';'):
                    if not skipfn: out.append('//' + t[1:])
                elif not t and out and out[-1] != '': out.append('')
            last = cur
        for e in s.ents:
            cur, kind = e[0], e[1]
            if kind == 'sec': intext = e[2] == '.text'
            if kind in ('lab','ins') and odd: out.append('.balign 4')
            odd = kind == 'data' and intext and not skipfn
            if kind == 'lab':
                n = e[2]; top = '.' not in n.lstrip('.') and not n.startswith('.')
                if top and skipfn: skipfn = None; notes(cur)
                if top and n in overrides:
                    notes(cur); skipfn = n; out.extend(overrides[n].rstrip('\n').split('\n')); out.append(''); prev = None
                    seen.add(n); continue
                if skipfn: last = max(last, cur); continue
                notes(cur); out.append(s.mangle(n) + ':'); prev = None
                if n == '_start': out.append('    bl __rt_start    // x28 = initial stack, SP = runtime helper stack')
                continue
            if skipfn and kind not in ('sec','global','weak'):
                if kind == 'ins': k += 1
                last = max(last, cur); continue
            if skipfn: skipfn = None
            notes(cur)
            if kind == 'sec':
                n = e[2]; prev = None
                if n == '.note.GNU-stack': continue
                fl = {'.text':'"ax", %progbits','.rodata':'"a", %progbits','.data':'"aw", %progbits','.bss':'"aw", %nobits'}[n]
                out.append('.section %s, %s' % (n, fl))
                if n not in secs: secs[n] = 1; out.append('.balign %d' % max(s.secalign.get(n, 1), 1))
            elif kind == 'align': out.append('.balign %d' % e[2]); prev = None
            elif kind == 'weak': out.append('.weak %s' % s.mangle(e[2]))
            elif kind == 'global': out.append('.global %s' % s.mangle(e[2]))
            elif kind == 'a64':
                s.na64 = getattr(s, 'na64', 0) + 1; l = '.La64_%d' % s.na64; prev = None
                out += ['    .pushsection .rodata', '    .balign 4', '    .word %s_end - %s' % (l, l), l + ':'] + ['      ' + x for x in e[2]]
                out += [l + '_end:', '    .popsection', '    adrp x1, ' + l, '    add x1, x1, :lo12:' + l, '    ldr w3, [x1, #-4]']
            elif kind == 'data':
                t = []; s.data(e[2], e[3], e[4], t); c = s.comment(cur)[1]
                if c and t: t[-1] += '    // ' + c
                out.extend('    ' + x for x in t)
            else:
                i = e[2]; s.o = []; s.k = k; k += 1
                try: s.tr(i, k-1)
                except Err as x: errs.append('%s:%d: %s: %s' % (s.path, i.line, i.raw, x)); s.o = ['brk #0x999']
                except Exception as x: errs.append('%s:%d: %s: %r' % (s.path, i.line, i.raw, x)); s.o = ['brk #0x999']
                if i.through and any(SETS_FLAGS.match(x) for x in s.o) and not (i.op in ('inc','dec') and i.need):
                    lost = i.through - (i.need if i.op not in ('bt','bts','btr','clc') else set())
                    if lost and i.op not in ('adc','sbb'): errs.append('%s:%d: %s: clobbers live flags %s' % (s.path, i.line, i.raw, i.through))
                code, c = s.comment(cur)
                note = c
                if re.search(r'\b[A-Z][A-Z0-9]*_[A-Z0-9_]+\b', code) and cur not in inmac: note = code + ('  ; ' + c if c else '')
                m = len(s.o) == 1 and re.fullmatch(r'(str|ldr) (x\d+), (\[x28, #-8\]!|\[x28\], #8)', s.o[0])
                if m and prev and prev[0] == m[1] and prev[1] != m[2]:
                    out[prev[2]] = '    ' + ('stp %s, %s, [x28, #-16]!' % (m[2], prev[1]) if m[1] == 'str' else 'ldp %s, %s, [x28], #16' % (prev[1], m[2]))
                    prev = None; continue
                prev = (m[1], m[2], len(out)) if m and not note else None
                L = ['    ' + x if not x.endswith(':') else x for x in s.o]
                if note:
                    if L: L[0] += '    // ' + note
                    else: L = ['    // ' + note]
                out.extend(L)
        missing = set(overrides) - seen
        if missing: errs.append('%s: overrides not used: %s' % (s.path, missing))
        return out, errs

def main():
    root, outd, work = sys.argv[1:4]; files = sys.argv[4:]
    root = os.path.abspath(root); work = os.path.abspath(work); os.makedirs(work, exist_ok=True)
    allt = []
    for f in files: allt.append(Tr(root, work, f, {}))
    g = {}
    for t in allt:
        for n in t.syms:
            if n not in g and t.syms[n][0] in t.idx: g[n] = t.symalign(n)
            elif n in g and t.syms[n][0] in t.idx: g[n] = min(g[n], t.symalign(n))
    bad = 0; ov = {}
    od = os.path.join(root, 'arm64/overrides')
    for fn in sorted(os.listdir(od)):
        if not fn.endswith('.S'): continue
        cur = None; path = 'src/' + fn[:-2].replace('__', '/') + '.asm'; d = ov.setdefault(path, {})
        for l in open(os.path.join(od, fn)):
            m = re.match(r'^//@ override (\w+)', l)
            if m: cur = m[1]; d[cur] = ''; continue
            if cur: d[cur] += l
    for t in allt:
        t.galign = g
        o, errs = t.run(ov.get(t.path, {}))
        for x in errs: print('ERR', x); bad += 1
        for x in t.warn: print('WARN %s:%s' % (t.path, x))
        p = os.path.join(outd, re.sub(r'\.asm$', '.S', t.path).replace('src/', '', 1)); os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, 'w', encoding='utf-8', errors='surrogateescape').write('\n'.join(o) + '\n')
    print('%d files, %d errors' % (len(allt), bad)); return bad != 0

if __name__ == '__main__': sys.exit(main())
