# Assemblium - 100% Pure x86-64 Assembly Web Browser
# Zero C, zero libc, zero shared libraries.

NASM       := nasm
LD         := ld
STRIP      := strip

NASM_FLAGS := -f elf64 -Iinclude/
NASM_DBG   := -f elf64 -g -F dwarf -Iinclude/
LD_FLAGS   := --nostdlib -static -z noexecstack -z noseparate-code -z max-page-size=0x1000 --gc-sections

SRCS := \
	src/main.asm \
	src/sys.asm \
	src/sys/threads.asm \
	src/sys/ipc.asm \
	src/sys/isolation.asm \
	src/sys/alsa.asm \
	src/sys/storage.asm \
	src/sys/extensions.asm \
	src/mem.asm \
	src/util.asm \
	src/net/dns.asm \
	src/net/x509.asm \
	src/net/mlkem768.asm \
	src/net/tls13.asm \
	src/net/quic.asm \
	src/net/h3.asm \
	src/net/h2.asm \
	src/net/inflate.asm \
	src/net/brotli.asm \
	src/net/http.asm \
	src/net/vp8_enc.asm \
	src/net/webrtc.asm \
	src/net/cdp.asm \
	src/net/mcp.asm \
	src/dom/html.asm \
	src/dom/css.asm \
	src/js/regex.asm \
	src/js/es_std.asm \
	src/js/modules.asm \
	src/js/sw.asm \
	src/js/vm.asm \
	src/js/jit.asm \
	src/js/wasm.asm \
	src/js/wasm_jit.asm \
	src/js/wasi.asm \
	src/render/png.asm \
	src/render/jpeg.asm \
	src/render/gif.asm \
	src/render/svg.asm \
	src/render/vp8.asm \
	src/render/h264.asm \
	src/render/audio_dec.asm \
	src/render/mp4.asm \
	src/render/woff.asm \
	src/render/woff2.asm \
	src/render/font.asm \
	src/render/ttf.asm \
	src/render/fb.asm \
	src/render/canvas.asm \
	src/render/webgl.asm \
	src/render/webgpu.asm \
	src/render/pdf.asm \
	src/render/pdf_view.asm \
	src/render/layout.asm \
	src/render/devtools.asm \
	src/render/x11.asm \
	src/render/wayland.asm \
	src/media/audio.asm \
	src/cli/markdown.asm

OBJS     := $(patsubst src/%.asm,build/rel/%.o,$(SRCS))
DBG_OBJS := $(patsubst src/%.asm,build/dbg/%.o,$(SRCS))

.PHONY: all clean test bench verify release

all: assemblium assemblium-debug

build/rel/%.o: src/%.asm include/syscall.inc include/abi.inc
	@mkdir -p $(dir $@)
	$(NASM) $(NASM_FLAGS) $< -o $@

build/dbg/%.o: src/%.asm include/syscall.inc include/abi.inc
	@mkdir -p $(dir $@)
	$(NASM) $(NASM_DBG) $< -o $@

assemblium-debug: $(DBG_OBJS)
	$(LD) $(LD_FLAGS) -o $@ $^

assemblium: $(OBJS)
	$(LD) $(LD_FLAGS) -o $@ $^
	$(STRIP) --strip-all --remove-section=.comment --remove-section=.note.gnu.property $@ 2>/dev/null || $(STRIP) --strip-all $@

verify: assemblium
	@echo "=== Binary Verification ==="
	@ls -lh assemblium
	@wc -c assemblium
	@echo "--- ldd ---"
	@ldd ./assemblium 2>&1 || true
	@echo "--- readelf -d ---"
	@readelf -d ./assemblium

test: assemblium
	@python3 tests/run_all.py

bench: assemblium
	@bash scripts/bench.sh

release: assemblium
	@mkdir -p build/release/assemblium-v0.8.0-linux-x86_64
	@cp assemblium LICENSE README.md Dockerfile build/release/assemblium-v0.8.0-linux-x86_64/
	@tar -czf build/release/assemblium-v0.8.0-linux-x86_64.tar.gz -C build/release assemblium-v0.8.0-linux-x86_64
	@(cd build/release && sha256sum assemblium-v0.8.0-linux-x86_64.tar.gz > SHA256SUMS)
	@ls -lh build/release/assemblium-v0.8.0-linux-x86_64.tar.gz
	@cat build/release/SHA256SUMS

clean:
	rm -rf build/rel build/dbg build/release assemblium assemblium-debug tests/crypto_test

distclean:
	rm -rf build assemblium assemblium-debug tests/crypto_test
