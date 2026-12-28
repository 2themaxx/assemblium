#!/usr/bin/env bash
# scripts/fetch_third_party.sh
# Reproducible fetch & build script for real unmodified upstream third-party artifacts:
#   1. ozkl/doomgeneric (real id Software DOOM C source) -> build/third_party/doomgeneric.wasm
#   2. Freedoom v0.13.0 (BSD-3-Clause IWAD)              -> build/third_party/freedoom1.wad
#   3. Official SQLite 3.55.0 amalgamation               -> build/third_party/sqlite3.wasm
#   4. Official WebAssembly/spec Core Test Suite         -> build/third_party/spec_tests/
#
# All downloads, toolchains, sources, and compiled .wasm files live strictly inside
# gitignored build/third_party/. Zero C code is linked into ./assemblium or committed to git.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TP_DIR="${ROOT_DIR}/build/third_party"
TOOLS_DIR="${TP_DIR}/tools"
SRC_DIR="${TP_DIR}/src"
SPEC_OUT="${TP_DIR}/spec_tests"

WASI_SDK_URL="https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-35/wasi-sdk-35.0-x86_64-linux.tar.gz"
WABT_URL="https://github.com/WebAssembly/wabt/releases/download/1.0.42/wabt-1.0.42-linux-x64.tar.gz"
FREEDOOM_URL="https://github.com/freedoom/freedoom/releases/download/v0.13.0/freedoom-0.13.0.zip"
DOOMGENERIC_URL="https://github.com/ozkl/doomgeneric.git"
SQLITE_URL="https://www.sqlite.org/2026/sqlite-amalgamation-3550000.zip"
WASM_SPEC_URL="https://github.com/WebAssembly/spec.git"

mkdir -p "${TP_DIR}" "${TOOLS_DIR}" "${SRC_DIR}" "${SPEC_OUT}"

echo "=== [1/6] Toolchain: wasi-sdk-35.0 ==="
WASI_SDK_DIR="${TOOLS_DIR}/wasi-sdk-35.0-x86_64-linux"
if [ ! -x "${WASI_SDK_DIR}/bin/clang" ]; then
    echo "Downloading ${WASI_SDK_URL}..."
    curl -fSL "${WASI_SDK_URL}" -o "${TOOLS_DIR}/wasi-sdk.tar.gz"
    tar -xzf "${TOOLS_DIR}/wasi-sdk.tar.gz" -C "${TOOLS_DIR}"
    rm -f "${TOOLS_DIR}/wasi-sdk.tar.gz"
fi
WASI_CLANG="${WASI_SDK_DIR}/bin/wasm32-wasip1-clang"
WASI_SYSROOT="${WASI_SDK_DIR}/share/wasi-sysroot"
echo "wasi-sdk clang: $("${WASI_CLANG}" --version | head -n 1)"

echo "=== [2/6] Toolchain: WABT 1.0.42 (wast2json / wasm-objdump) ==="
WABT_DIR="${TOOLS_DIR}/wabt-1.0.42"
if [ ! -x "${WABT_DIR}/bin/wast2json" ]; then
    echo "Downloading ${WABT_URL}..."
    curl -fSL "${WABT_URL}" -o "${TOOLS_DIR}/wabt.tar.gz"
    tar -xzf "${TOOLS_DIR}/wabt.tar.gz" -C "${TOOLS_DIR}"
    rm -f "${TOOLS_DIR}/wabt.tar.gz"
fi
WAST2JSON="${WABT_DIR}/bin/wast2json"

echo "=== [3/6] IWAD: Freedoom v0.13.0 (BSD-3-Clause) ==="
if [ ! -f "${TP_DIR}/freedoom1.wad" ]; then
    echo "Downloading ${FREEDOOM_URL}..."
    curl -fSL "${FREEDOOM_URL}" -o "${TP_DIR}/freedoom.zip"
    unzip -jo "${TP_DIR}/freedoom.zip" "freedoom-0.13.0/freedoom1.wad" -d "${TP_DIR}"
    rm -f "${TP_DIR}/freedoom.zip"
fi

echo "=== [4/6] Real Unmodified Upstream DOOM (ozkl/doomgeneric -> doomgeneric.wasm) ==="
DG_DIR="${SRC_DIR}/doomgeneric"
if [ ! -d "${DG_DIR}/doomgeneric" ]; then
    git clone --depth 1 "${DOOMGENERIC_URL}" "${DG_DIR}"
fi

# Generate minimal WASM/WASI platform bridge (implements the 6 DG_* callbacks required by doomgeneric.h)
cat > "${SRC_DIR}/doomgeneric_wasm_platform.c" <<'EOF'
#include "doomgeneric.h"
#include "doomkeys.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

__attribute__((import_module("env"), import_name("dg_draw_frame")))
extern void host_dg_draw_frame(const uint32_t* fb, int width, int height);

__attribute__((import_module("env"), import_name("dg_get_ticks_ms")))
extern uint32_t host_dg_get_ticks_ms(void);

__attribute__((import_module("env"), import_name("dg_get_key")))
extern int host_dg_get_key(int* pressed, unsigned char* doom_key);

__attribute__((import_module("env"), import_name("dg_sleep_ms")))
extern void host_dg_sleep_ms(uint32_t ms);

__attribute__((import_module("env"), import_name("dg_play_audio")))
extern void host_dg_play_audio(const int16_t* pcm, int frames);

void DG_Init(void) {
}

void DG_DrawFrame(void) {
    if (DG_ScreenBuffer) {
        host_dg_draw_frame((const uint32_t*)DG_ScreenBuffer, DOOMGENERIC_RESX, DOOMGENERIC_RESY);
    }
}

void DG_SleepMs(uint32_t ms) {
    host_dg_sleep_ms(ms);
}

uint32_t DG_GetTicksMs(void) {
    return host_dg_get_ticks_ms();
}

int DG_GetKey(int* pressed, unsigned char* doomKey) {
    return host_dg_get_key(pressed, doomKey);
}

void DG_SetWindowTitle(const char* title) {
    (void)title;
}

int system(const char* cmd) {
    (void)cmd;
    return -1;
}

static int g_initialized = 0;

__attribute__((export_name("doom_init")))
int doom_init(void) {
    if (g_initialized) return 0;
    static char arg0[] = "doomgeneric";
    static char arg1[] = "-iwad";
    static char arg2[] = "/wad/doom.wad";
    static char* argv_def[] = { arg0, arg1, arg2, NULL };
    doomgeneric_Create(3, argv_def);
    g_initialized = 1;
    return 1;
}

__attribute__((export_name("doom_tick")))
void doom_tick(void) {
    if (!g_initialized) doom_init();
    doomgeneric_Tick();
}

__attribute__((export_name("doom_get_fb_ptr")))
uint32_t doom_get_fb_ptr(void) {
    return (uint32_t)(uintptr_t)DG_ScreenBuffer;
}

__attribute__((export_name("doom_get_res_x")))
int doom_get_res_x(void) {
    return DOOMGENERIC_RESX;
}

__attribute__((export_name("doom_get_res_y")))
int doom_get_res_y(void) {
    return DOOMGENERIC_RESY;
}

int main(int argc, char** argv) {
    if (argc > 1) {
        doomgeneric_Create(argc, argv);
        g_initialized = 1;
    } else {
        doom_init();
    }
    for (int i = 0; i < 40; i++) {
        doomgeneric_Tick();
    }
    return 0;
}
EOF

if [ ! -f "${TP_DIR}/doomgeneric.wasm" ] || [ "${1:-}" = "--rebuild" ]; then
    echo "Compiling real unmodified ozkl/doomgeneric to ${TP_DIR}/doomgeneric.wasm..."
    DG_SRCS=()
    for f in "${DG_DIR}"/doomgeneric/*.c; do
        base="$(basename "${f}")"
        case "${base}" in
            doomgeneric_*.c|i_allegro*.c|i_sdl*.c)
                continue
                ;;
            *)
                DG_SRCS+=("${f}")
                ;;
        esac
    done
    DG_SRCS+=("${SRC_DIR}/doomgeneric_wasm_platform.c")

    "${WASI_CLANG}" \
        -O2 \
        -mcpu=mvp -msign-ext -mnontrapping-fptoint -mbulk-memory \
        -DDOOMGENERIC_RESX=320 -DDOOMGENERIC_RESY=200 \
        -I"${DG_DIR}/doomgeneric" \
        -Wno-everything \
        -Wl,--export=doom_init \
        -Wl,--export=doom_tick \
        -Wl,--export=doom_get_fb_ptr \
        -Wl,--export=doom_get_res_x \
        -Wl,--export=doom_get_res_y \
        -Wl,--initial-memory=16777216 \
        -Wl,--max-memory=67108864 \
        "${DG_SRCS[@]}" \
        -o "${TP_DIR}/doomgeneric.wasm"
fi

echo "=== [5/6] Real Unmodified Upstream SQLite (sqlite3.c amalgamation -> sqlite3.wasm) ==="
SQLITE_SRC_DIR="${SRC_DIR}/sqlite"
if [ ! -f "${SQLITE_SRC_DIR}/sqlite3.c" ]; then
    mkdir -p "${SQLITE_SRC_DIR}"
    echo "Downloading ${SQLITE_URL}..."
    curl -fSL "${SQLITE_URL}" -o "${TP_DIR}/sqlite.zip"
    unzip -jo "${TP_DIR}/sqlite.zip" -d "${SQLITE_SRC_DIR}"
    rm -f "${TP_DIR}/sqlite.zip"
fi

cat > "${SRC_DIR}/sqlite3_wasm_driver.c" <<'EOF'
#include "sqlite3.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int print_row_cb(void* unused, int argc, char** argv, char** col_names) {
    (void)unused;
    (void)col_names;
    for (int i = 0; i < argc; i++) {
        if (i > 0) putchar('|');
        fputs(argv[i] ? argv[i] : "NULL", stdout);
    }
    putchar('\n');
    return 0;
}

__attribute__((export_name("run_sql_demo")))
int run_sql_demo(void) {
    sqlite3* db = NULL;
    char* errmsg = NULL;
    int rc = sqlite3_open(":memory:", &db);
    if (rc != SQLITE_OK) {
        printf("ERR:open:%d\n", rc);
        return -1;
    }

    const char* sql =
        "CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT, role_id INTEGER);"
        "CREATE TABLE roles (id INTEGER PRIMARY KEY, title TEXT, level INTEGER);"
        "INSERT INTO roles VALUES (1, 'Kernel', 90), (2, 'Compiler', 95), (3, 'Renderer', 85);"
        "INSERT INTO users VALUES (10, 'Ada', 2), (11, 'Linus', 1), (12, 'Carmack', 3), (13, 'Ken', 1);"
        "SELECT u.id, u.name, r.title, r.level FROM users u "
        "INNER JOIN roles r ON u.role_id = r.id "
        "WHERE r.level >= 85 ORDER BY u.id ASC;";

    rc = sqlite3_exec(db, sql, print_row_cb, NULL, &errmsg);
    if (rc != SQLITE_OK) {
        printf("ERR:exec:%s\n", errmsg ? errmsg : "unknown");
        sqlite3_free(errmsg);
        sqlite3_close(db);
        return -2;
    }

    int count = 0;
    sqlite3_stmt* stmt = NULL;
    if (sqlite3_prepare_v2(db, "SELECT COUNT(*), SUM(r.level) FROM users u JOIN roles r ON u.role_id = r.id;", -1, &stmt, NULL) == SQLITE_OK) {
        if (sqlite3_step(stmt) == SQLITE_ROW) {
            count = sqlite3_column_int(stmt, 0);
            int sum = sqlite3_column_int(stmt, 1);
            printf("SUMMARY|%d|%d|%s\n", count, sum, sqlite3_libversion());
        }
        sqlite3_finalize(stmt);
    }
    fflush(stdout);
    sqlite3_close(db);
    return count;
}

int main(void) {
    int n = run_sql_demo();
    return (n == 4) ? 0 : 1;
}
EOF

if [ ! -f "${TP_DIR}/sqlite3.wasm" ] || [ "${1:-}" = "--rebuild" ]; then
    echo "Compiling real unmodified SQLite 3.55.0 amalgamation to ${TP_DIR}/sqlite3.wasm..."
    "${WASI_CLANG}" \
        -O2 \
        -mcpu=mvp -msign-ext -mnontrapping-fptoint -mbulk-memory \
        -DSQLITE_THREADSAFE=0 \
        -DSQLITE_OMIT_LOAD_EXTENSION \
        -DSQLITE_OMIT_WAL \
        -DSQLITE_OMIT_SHARED_CACHE \
        -DSQLITE_DEFAULT_MEMSTATUS=0 \
        -DSQLITE_OS_OTHER=0 \
        -D_WASI_EMULATED_MMAN \
        -I"${SQLITE_SRC_DIR}" \
        -Wno-everything \
        -Wl,--export=run_sql_demo \
        -Wl,--initial-memory=8388608 \
        -Wl,--max-memory=33554432 \
        "${SQLITE_SRC_DIR}/sqlite3.c" \
        "${SRC_DIR}/sqlite3_wasm_driver.c" \
        -o "${TP_DIR}/sqlite3.wasm"
fi

echo "=== [6/6] Official WebAssembly Core Spec Test Suite (WebAssembly/spec) ==="
SPEC_SRC="${SRC_DIR}/wasm-spec"
if [ ! -d "${SPEC_SRC}/test/core" ]; then
    git clone --depth 1 "${WASM_SPEC_URL}" "${SPEC_SRC}"
fi

# Compile official MVP/1.0 core .wast suites into .json + .wasm via WABT wast2json
CORE_SUITES=(
    i32 i64 f32 f64 f32_cmp f64_cmp f32_bitwise f64_bitwise
    conversions int_exprs int_literals float_exprs float_literals
    block loop if br br_if br_table return call call_indirect
    local_get local_set local_tee globals select nop unreachable
    load store memory memory_size memory_grow memory_copy memory_fill
    address align endianness fac forward func func_ptrs
    labels left-to-right stack switch tokens traps unwind
    data elem exports imports start type
)

for name in "${CORE_SUITES[@]}"; do
    wast="${SPEC_SRC}/test/core/${name}.wast"
    out_json="${SPEC_OUT}/${name}.json"
    if [ -f "${wast}" ] && [ ! -f "${out_json}" ]; then
        "${WAST2JSON}" "${wast}" -o "${out_json}" 2>/dev/null || true
    fi
done

echo "=== [7/7] Official Unmodified TC39 Test262 Subset (tc39/test262) ==="
T262_DIR="${TP_DIR}/test262"
if [ ! -f "${T262_DIR}/harness/sta.js" ] || [ ! -f "${T262_DIR}/harness/assert.js" ] || [ "$(find "${T262_DIR}/test" -name '*.js' 2>/dev/null | wc -l)" -lt 50 ]; then
    mkdir -p "${T262_DIR}/harness" "${T262_DIR}/test"
    T262_RAW="https://raw.githubusercontent.com/tc39/test262/main"
    curl -fsSL "${T262_RAW}/harness/sta.js" -o "${T262_DIR}/harness/sta.js"
    curl -fsSL "${T262_RAW}/harness/assert.js" -o "${T262_DIR}/harness/assert.js"
    # Sparse shallow clone of core ES language expression/statement/built-ins tests (60 unmodified files)
    T262_TMP="${SRC_DIR}/test262-sparse"
    if [ ! -d "${T262_TMP}/.git" ]; then
        git clone --depth 1 --filter=blob:none --sparse https://github.com/tc39/test262.git "${T262_TMP}"
        git -C "${T262_TMP}" sparse-checkout set \
            test/language/expressions/addition \
            test/language/expressions/conditional \
            test/language/expressions/coalesce \
            test/language/expressions/optional-chaining \
            test/language/expressions/arrow-function \
            test/language/statements/try \
            test/language/statements/switch \
            test/built-ins/Array/prototype/map \
            test/built-ins/Array/prototype/filter \
            test/built-ins/Promise/resolve
    fi
    python3 - "${T262_TMP}" "${T262_DIR}/test" <<'PYEOF'
import os, shutil, sys
src_root, dst_root = sys.argv[1], sys.argv[2]
cats = [
    "language/expressions/addition",
    "language/expressions/conditional",
    "language/expressions/coalesce",
    "language/expressions/optional-chaining",
    "language/expressions/arrow-function",
    "language/statements/try",
    "language/statements/switch",
    "built-ins/Array/prototype/map",
    "built-ins/Array/prototype/filter",
    "built-ins/Promise/resolve",
]
picked = []
for cat in cats:
    cat_dir = os.path.join(src_root, "test", cat)
    if not os.path.isdir(cat_dir):
        continue
    cat_files = []
    for root, _, files in os.walk(cat_dir):
        for fn in sorted(files):
            if fn.endswith(".js"):
                p = os.path.join(root, fn)
                txt = open(p, errors="ignore").read()
                if "includes:" in txt or "async" in txt or "module" in txt:
                    continue
                cat_files.append(p)
    cat_files.sort()
    picked.extend(cat_files[:6])
for p in picked[:60]:
    rel = os.path.relpath(p, os.path.join(src_root, "test"))
    dst = os.path.join(dst_root, rel)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copy2(p, dst)
print(f"Copied {min(len(picked), 60)} unmodified official TC39 Test262 files across {len(cats)} categories")
PYEOF
fi

echo ""
echo "=== Upstream Third-Party Provenance & SHA-256 Hashes ==="
echo "Upstream URLs:"
echo "  doomgeneric : ${DOOMGENERIC_URL}"
echo "  freedoom1   : ${FREEDOOM_URL}"
echo "  sqlite3     : ${SQLITE_URL}"
echo "  wasm-spec   : ${WASM_SPEC_URL}"
echo "  wasi-sdk    : ${WASI_SDK_URL}"
echo ""
sha256sum "${TP_DIR}/doomgeneric.wasm" "${TP_DIR}/freedoom1.wad" "${TP_DIR}/sqlite3.wasm"
ls -lh "${TP_DIR}/doomgeneric.wasm" "${TP_DIR}/freedoom1.wad" "${TP_DIR}/sqlite3.wasm"
echo "Compiled spec test JSON suites: $(ls "${SPEC_OUT}"/*.json 2>/dev/null | wc -l)"
