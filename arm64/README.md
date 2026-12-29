# Assemblium on arm64 (Linux)

`assemblium-arm64` is a static AArch64 binary: assembly only, no libc, raw Linux syscalls.

    make arm64        # build from arm64/src (needs aarch64-linux-gnu binutils; CROSS= on an arm64 host)
    make arm64-gen    # translate src/*.asm again after changing it (needs nasm, python3)
    make arm64-test   # disassembler check, then tests/run_all.py against the arm64 binary
    make arm64-vm     # boot Alpine arm64 in qemu-system-aarch64 and run the browser there

## How it is made

The x86-64 sources in `src/` stay the single source. `tools/x2a.py` translates each file to
`arm64/src/**/*.S`, and those files are committed. Do not edit them: change the source, the
translator, or an override.

| Path | Purpose |
| --- | --- |
| `tools/x2a.py` | NASM to GNU AArch64 translator |
| `rt.S` | start-up, thread entry, `rep` string loops, 128-bit division, sin/cos/atan2/pow |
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

## Limits

- The binary is about 1.1 MB; upstream's own limit is 1 MiB. `test/run.py` lists each
  upstream limit that it relaxes.
- WebGPU shaders run 4 lanes wide (NEON). The AVX2 code paths are never selected.
- It has only run under QEMU so far. QEMU on x86 does not reproduce arm64 memory reordering,
  so thread synchronisation still needs a run on real hardware.
- Android and macOS are not ported yet.
