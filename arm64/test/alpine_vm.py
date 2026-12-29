#!/usr/bin/env python3
"""Boot Alpine Linux arm64 in qemu-system-aarch64 and run the browser in it.

  arm64/test/alpine_vm.py              smoke run: pages, JITs, sandbox, tab isolation
  arm64/test/alpine_vm.py NAME ...     tests for arm64/test/run.py, inside the VM

Userland: the official python:3.12-alpine image (arm64), checked by digest, plus Pillow.
Kernel: $A64_KERNEL, or Ubuntu's arm64 generic kernel (its virtio and Landlock are built in).
Downloads are kept in build/alpine-vm. Everything runs from an initramfs; no root is needed.
Fonts are copied from this host when present: without them pages use the bitmap font.
"""
import glob, gzip, hashlib, io, json, os, stat, subprocess, sys, tarfile, urllib.request as U, zipfile
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.realpath(__file__)), '../..')); D = ROOT + '/build/alpine-vm'
IMAGE, TAG = 'library/python', '3.12-alpine'
DEB = 'http://ports.ubuntu.com/ubuntu-ports/pool/main/l/linux/linux-image-unsigned-6.8.0-71-generic_6.8.0-71.71_arm64.deb'
OCI = 'application/vnd.oci.image.%s.v1+json'
INIT = '''#!/bin/sh
export PATH=/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LANG=C.UTF-8
mount -t proc proc /proc; mount -t sysfs sys /sys; mount -t devtmpfs dev /dev
mkdir -p /dev/shm; mount -t tmpfs tmpfs /dev/shm; mount -t tmpfs tmpfs /tmp
ip link set lo up; echo 127.0.0.1 localhost > /etc/hosts
echo "BOOTED: $(uname -srm) Alpine $(cat /etc/alpine-release)"
cd /work; sh vm.sh; echo "VM_DONE rc=$?"; poweroff -f
'''
SMOKE = '''set -e
./assemblium --version
./assemblium --test-isolation
./assemblium --headless --sandbox --stats file:///work/demo/spa_app.html | grep Sandbox
rc=0; ./assemblium --headless --sandbox --test-seccomp-violation || rc=$?; test $rc = 159; echo "forbidden syscall killed (SIGSYS)"
./assemblium --js-bench
for p in doom webgpu wasm_demo webgl acid1; do ./assemblium --headless --screenshot /tmp/$p.png file:///work/demo/$p.html >/dev/null; echo "$p $(sha256sum < /tmp/$p.png)"; done
'''
def layers():
    os.makedirs(D, exist_ok=True); idx = D + '/layers.json'
    if not os.path.exists(idx):
        tok = json.load(U.urlopen('https://auth.docker.io/token?service=registry.docker.io&scope=repository:%s:pull' % IMAGE))['token']
        def get(p, a):
            r = U.Request('https://registry-1.docker.io/v2/%s/%s' % (IMAGE, p), headers={'Accept': a}); r.add_unredirected_header('Authorization', 'Bearer ' + tok); return U.urlopen(r).read()
        d = [m['digest'] for m in json.loads(get('manifests/' + TAG, OCI % 'index'))['manifests'] if m['platform']['architecture'] == 'arm64'][0]
        names = [l['digest'] for l in json.loads(get('manifests/' + d, OCI % 'manifest'))['layers']]
        for n in names:
            b = get('blobs/' + n, '*/*'); assert 'sha256:' + hashlib.sha256(b).hexdigest() == n; open(D + '/' + n[7:] + '.tgz', 'wb').write(b)
        json.dump(names, open(idx, 'w'))
    return [D + '/' + n[7:] + '.tgz' for n in json.load(open(idx))]
def kernel():
    if os.environ.get('A64_KERNEL'): return os.environ['A64_KERNEL']
    k = D + '/vmlinuz'
    if not os.path.exists(k):
        U.urlretrieve(DEB, D + '/linux.deb'); tar = subprocess.run(['dpkg-deb', '--fsys-tarfile', D + '/linux.deb'], capture_output=True, check=True).stdout
        t = tarfile.open(fileobj=io.BytesIO(tar)); m = [m for m in t if '/vmlinuz-' in m.name][0]; open(k, 'wb').write(t.extractfile(m).read())
    return k
def initramfs(script):
    F = {}                                  # path -> (mode, data); layers are never unpacked on the host
    for l in layers():
        t = tarfile.open(l)
        for m in t:
            n = os.path.normpath(m.name).lstrip('/'); b = os.path.basename(n)
            if n == '.': continue
            if b.startswith('.wh.'):
                v = os.path.join(os.path.dirname(n), b[4:]); F = {k: x for k, x in F.items() if k != v and not k.startswith(v + '/')}
            elif m.isdir(): F[n] = (0o40000 | m.mode, b'')
            elif m.issym(): F[n] = (0o120777, m.linkname.encode())
            elif m.islnk(): F[n] = F[os.path.normpath(m.linkname)]
            elif m.isfile(): F[n] = (0o100000 | m.mode, t.extractfile(m).read())
    def put(n, data, mode=0o644):
        p = os.path.dirname(n)
        while p and p not in F: F[p] = (0o40755, b''); p = os.path.dirname(p)
        F[n] = (0o100000 | mode, data)
    wh = glob.glob(D + '/pillow*.whl')
    if not wh:
        subprocess.run([sys.executable, '-m', 'pip', 'download', '-q', '--no-deps', '--only-binary', ':all:', '--platform', 'musllinux_1_2_aarch64', '--python-version', '3.12', '-d', D, 'pillow'], check=True); wh = glob.glob(D + '/pillow*.whl')
    z = zipfile.ZipFile(wh[0]); [put('usr/local/lib/python3.12/site-packages/' + n, z.read(n)) for n in z.namelist() if not n.endswith('/')]
    sys.path.insert(0, os.path.dirname(os.path.realpath(__file__))); import run
    run.EMU or sys.exit('run arm64/test/run.py directly on an arm64 host'); run.T = D + '/tree'; run.prepare()
    for top in ('tests', 'demo', 'arm64/test', 'assemblium'):
        p = run.T + '/' + top
        for f in [p] if os.path.isfile(p) else [os.path.join(d, x) for d, _, fs in os.walk(p) for x in fs]:
            if os.path.isfile(f): put('work/' + os.path.relpath(f, run.T), open(f, 'rb').read(), os.stat(f).st_mode & 0o777)
    for f in glob.glob('/usr/share/fonts/truetype/dejavu/*.ttf') + glob.glob('/usr/share/fonts/truetype/liberation/*.ttf'): put(f[1:], open(f, 'rb').read())
    put('init', INIT.encode(), 0o755); put('work/vm.sh', script.encode()); F['work/build'] = (0o40755, b'')
    for d in ('proc', 'sys', 'dev', 'tmp', 'root'): F.setdefault(d, (0o40755, b''))
    out = D + '/initrd.gz'
    with gzip.open(out, 'wb', 1) as o:
        for i, (n, (mode, data)) in enumerate(sorted(F.items()) + [('TRAILER!!!', (0, b''))], 1):
            n = n.encode() + b'\0'; h = b'070701' + b''.join(b'%08X' % v for v in (i, mode, 0, 0, 1, 0, len(data), 0, 0, 0, 0, len(n), 0)) + n
            o.write(h + b'\0' * (-len(h) % 4) + data + b'\0' * (-len(data) % 4))
    return out
def main(names):
    s = 'A64_TREE=/work A64_NO_PREPARE=1 A64_EMULATED=1 python3 arm64/test/run.py %s\n' % ' '.join(names) if names else SMOKE
    rd = initramfs(s)
    p = subprocess.Popen(['qemu-system-aarch64', '-M', 'virt', '-cpu', 'max,pauth-impdef=on', '-smp', '2', '-m', '2048', '-nographic', '-no-reboot', '-nic', 'none',
        '-kernel', kernel(), '-initrd', rd, '-append', 'console=ttyAMA0 quiet loglevel=3'], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, text=True, errors='replace')
    ok = False
    for l in p.stdout: print(l.rstrip()); ok |= l.startswith('VM_DONE rc=0')
    return not ok
if __name__ == '__main__': sys.exit(main(sys.argv[1:]))
