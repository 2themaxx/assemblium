# Assemblium on arm64 (Linux and Android)

`assemblium-arm64` is a static AArch64 binary: assembly only, no libc, raw Linux syscalls.

    make arm64        # build from arm64/src (needs aarch64-linux-gnu binutils; CROSS= on an arm64 host)
    make arm64-gen    # translate src/*.asm again after changing it (needs nasm, python3)
    make arm64-test   # disassembler check, then tests/run_all.py against the arm64 binary
    make arm64-vm     # boot Alpine arm64 in qemu-system-aarch64 and run the browser there
    make android      # assemblium.apk (needs aapt2, zipalign, apksigner, a JDK and an android.jar)
    make termux       # assemblium_VERSION_aarch64.deb for Termux (needs dpkg-deb)

## How it is made

The x86-64 sources in `src/` stay the single source. `tools/x2a.py` translates each file to
`arm64/src/**/*.S`, and those files are committed. Do not edit them: change the source, the
translator, or an override.

| Path | Purpose |
| --- | --- |
| `tools/x2a.py` | NASM to GNU AArch64 translator |
| `rt.S` | start-up, thread entry, `rep` string loops, 128-bit division, sin/cos/atan2/pow |
| `android.S` | Android display, fonts, certificates, DNS (part of the same binary) |
| `termux/control` | description of the Termux package |
| `android/` | the app: `host.S`, the manifest, and names of the system library functions |
| `overrides/` | functions written by hand (`src/render/devtools.asm` is `render__devtools.S`) |
| `include/nasm/syscall.inc` | arm64 syscall numbers; defines `AARCH64` for `%ifdef` in `src/` |
| `test/` | test runner, stand-ins for nasm/ld/gcc, disassembler test, Alpine VM |

The JavaScript, WebAssembly and WebGPU JITs emit AArch64 through `%ifdef AARCH64` blocks in
`src/`. `A64 "insn", "insn"` there is a template that the translator assembles.

## Registers

| x86-64 | arm64 | | x86-64 | arm64 |
| --- | --- | --- | --- | --- |
| rdi rsi rdx rcx r8 r9 | x0 x1 x2 x3 x4 x5 | | rsp | x28 |
| rax | x8 | | xmm0-15 | v0-v15 |
| r10 r11 | x9 x10 | | x87 stack | d20-d27 |
| rbx rbp r12-r15 | x19 x20 x21-x24 | | scratch | x11-x17 x30 v16-v31 |

Return addresses go on the x28 stack, so `[rsp + n]` offsets keep their meaning. SP is used
only by the helpers in `rt.S`. This is not AAPCS64; `test/toolshim.py` has a bridge for C.

## Android

`adb install assemblium.apk` needs Android 11 or later on a 64-bit phone. On Ubuntu the build
needs `aapt zipalign apksigner libandroid-23-java`; `ANDROID_JAR=` selects another android.jar.
The app is signed with `~/.android/debug.keystore`, which is created if missing. Keep that file:
an update has to be signed with the same key.

The app has no Java or C. Android's own `NativeActivity` loads `libhost.so` (`android/host.S`),
which owns the window, touch, keys and the soft keyboard. It starts the ordinary static
`assemblium-arm64`, packed as `libassemblium.so`, as a child process:

    libhost.so  <- finished frames, "text field has focus" -  assemblium-arm64 --display android
                -  taps, scrolling, keys, new window size  ->

Frames are in a shared memfd; messages go over a socket pair. The protocol is at the top of
`android.S`. The browser's output is in the app's `files/assemblium.log`.

The binary also runs alone from `adb shell` or Termux. When the Linux files are missing it uses:

| Linux | Android |
| --- | --- |
| `/usr/share/fonts` | `/system/fonts` |
| `/etc/ssl/certs/ca-certificates.crt` | the system's certificate directory (not certificates the user added) |
| `/etc/resolv.conf` | netd, through `/dev/socket/dnsproxyd` |
| Landlock in the tab sandbox | missing on most phones; the seccomp filter stays |

Known gaps: no sound (Android has no ALSA access for apps), no pinch zoom, no text selection or
paste, and typing is limited to ASCII, as in the desktop version.

It was tested on an Android 14 system image in qemu-system-aarch64, also with that image's
system-call filter for apps applied. SELinux was off in that image, and no phone was used.

## Termux

    apt install ./assemblium_*_aarch64.deb
    assemblium --headless --markdown https://example.com
    assemblium --headless --screenshot page.png https://example.com
    assemblium serve --port 8080

The package holds the one static binary, with no dependencies. Fonts, certificates and DNS come
from Android, as in the table above. Termux has no `/tmp`, so two paths follow `$TMPDIR` (this
applies to the x86-64 Linux build too):

- the cache: `$XDG_CACHE_HOME/assemblium`, else `$TMPDIR/assemblium-cache`, else `/tmp/assemblium-cache`
- the X11 socket: `/tmp/.X11-unix`, then `$TMPDIR/.X11-unix`

For a window, start Termux:X11, then `DISPLAY=:0 assemblium --width 1000 --height 700 URL`.

It was tested in the userland of the `termux/termux-docker` image under qemu-user: `apt install`,
the headless modes, `serve`, `--mcp`, and a window on Xvfb through `$TMPDIR/.X11-unix`. It has not
been run on a phone or with Termux:X11 itself.

## Limits

- The binary is about 1.1 MB; upstream's own limit is 1 MiB. `test/run.py` lists each
  upstream limit that it relaxes.
- WebGPU shaders run 4 lanes wide (NEON). The AVX2 code paths are never selected.
- It has only run under QEMU so far. QEMU on x86 does not reproduce arm64 memory reordering,
  so thread synchronisation still needs a run on real hardware.
- macOS is not ported yet.
