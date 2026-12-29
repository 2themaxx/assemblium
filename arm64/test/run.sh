#!/bin/sh
# Run upstream tests against the arm64 build: arm64/test/run.sh [test_name ...]
# Works in a scratch copy (build/arm64-test) in which ./assemblium and build/rel/ are
# the arm64 ones. On an x86-64 host the kernel needs a qemu-aarch64 binfmt_misc entry.
set -e
cd "$(dirname "$0")/../.."
T=${A64_TREE:-build/arm64-test}
mkdir -p "$T/build"
for d in arm64 demo include scripts src tests macos windows benchmarks; do rm -rf "$T/$d"; cp -R $d "$T/"; done
cp Makefile *.md "$T/"
rm -rf "$T/build/arm64" "$T/build/rel"
cp -R build/arm64 "$T/build/arm64"
cp -R build/arm64 "$T/build/rel"
cp assemblium-arm64 "$T/assemblium"
cd "$T"
export A64_ROOT="$PWD" PATH="$PWD/arm64/test/bin:$PATH"
[ $# -gt 0 ] || set -- run_all
for t in "$@"; do python3 "tests/$t.py"; done
