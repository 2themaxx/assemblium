// Translated from src/sys/storage.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/sys/storage.asm - Persistent HTTP Disk Cache & Persistent IndexedDB
// 100% Pure x86-64 NASM Assembly - Raw Linux syscalls only (zero libc)
//
// Directory layout under <data_dir>:
//   <data_dir>/http/<sha256_hex>.cache
//   <data_dir>/idb/<db_hash>_<store_hash>/<key_hash>.kv
//   <data_dir>/sw/<origin_hash>.sw
//   <data_dir>/swcache/<url_hash>.dat

// HTTP Disk Cache binary header (28 bytes)

// IndexedDB record header (8 bytes)

// Open IndexedDB registry

// Linux dirent64 offsets

.section .rodata, "a", %progbits
.balign 4
hex_chars:
    .ascii "0123456789abcdef"
str_xdg_key:
    .ascii "XDG_CACHE_HOME="
str_xdg_suffix:
    .ascii "/assemblium"
    .byte 0
str_tmpdir_key:
    .ascii "TMPDIR="
str_default_dir:
    .ascii "/tmp/assemblium-cache"
    .byte 0
str_sub_http:
    .ascii "/http"
    .byte 0
str_sub_idb:
    .ascii "/idb"
    .byte 0
str_sub_sw:
    .ascii "/sw"
    .byte 0
str_sub_swcache:
    .ascii "/swcache"
    .byte 0
str_ext_cache:
    .ascii ".cache"
    .byte 0
str_ext_cache_tmp:
    .ascii ".cache.tmp"
    .byte 0
str_ext_kv:
    .ascii ".kv"
    .byte 0
str_ext_kv_tmp:
    .ascii ".kv.tmp"
    .byte 0

str_ct_html:
    .ascii "text/html"
    .byte 0
str_ct_css:
    .ascii "text/css"
    .byte 0
str_ct_js:
    .ascii "application/javascript"
    .byte 0
str_ct_json:
    .ascii "application/json"
    .byte 0
str_ct_png:
    .ascii "image/png"
    .byte 0
str_ct_jpg:
    .ascii "image/jpeg"
    .byte 0
str_ct_svg:
    .ascii "image/svg+xml"
    .byte 0
str_ct_wasm:
    .ascii "application/wasm"
    .byte 0
str_ct_plain:
    .ascii "text/plain"
    .byte 0

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_storage_enabled:
    .skip 4
g_storage_dir_len:
    .skip 4
g_storage_dir:
    .skip 512

.balign 8
g_idb_count:
    .skip 4
    .skip 4
g_idb_dbs:
    .skip 1280

.section .text, "ax", %progbits
.balign 16

// Required public exports
.global storage_init
.global storage_is_enabled
.global storage_cache_lookup
.global storage_cache_revalidate
.global storage_cache_store
.global storage_idb_open
.global storage_idb_put
.global storage_idb_get
.global storage_idb_delete
.global storage_idb_getall

// Shared helpers for src/js/sw.asm
.global storage_get_dir
.global storage_sha256_hex
.global storage_pread_all
.global storage_pwrite_all
.global storage_infer_ctype

// ============================================================================
// storage_get_dir() -> rax = ptr to g_storage_dir, edx = length
// ============================================================================
storage_get_dir:
    adrp x8, g_storage_dir
    add x8, x8, :lo12:g_storage_dir
    adrp x16, g_storage_dir_len
    ldr w2, [x16, :lo12:g_storage_dir_len]
    return

// ============================================================================
// storage_is_enabled() -> eax (1 if initialized, 0 otherwise)
// ============================================================================
storage_is_enabled:
    adrp x16, g_storage_enabled
    ldr w8, [x16, :lo12:g_storage_enabled]
    return

// ============================================================================
// storage_sha256_hex(rdi=data, rsi=len, rdx=out_hex65)
// Hashes (data, len) via SHA-256 and writes 64 lowercase hex chars + NUL.
// ============================================================================
storage_sha256_hex:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #40    // 32B digest + 8B align (2 pushes + ret + 40 = 64)
    mov x19, x2    // out_hex65
    mov x2, x28    // out32
    call sha256_oneshot
    adrp x21, hex_chars
    add x21, x21, :lo12:hex_chars
    mov w3, #0
storage_sha256_hex.hex_loop:
    ldrb w8, [x28, x3]
    mov w2, w8
    lsr w2, w2, #4
    ldrb w14, [x21, x2]
    bfi x2, x14, #0, #8
    add x16, x19, x3, lsl #1
    strb w2, [x16]
    and w8, w8, #0xf
    ldrb w14, [x21, x8]
    bfi x8, x14, #0, #8
    add x16, x19, x3, lsl #1
    strb w8, [x16, #1]
    add w3, w3, #1
    cmp w3, #32
    b.lo storage_sha256_hex.hex_loop
    strb wzr, [x19, #64]
    add x28, x28, #40
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// storage_pread_all(rdi=fd, rsi=buf, rdx=len, rcx=off) -> rax = bytes read or <0
// ============================================================================
storage_pread_all:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // fd
    mov x21, x1    // buf
    mov x22, x2    // remaining
    mov x23, x3    // offset
    mov w24, #0    // total read
storage_pread_all.loop:
    cbz x22, storage_pread_all.done
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call sys_pread64
    cmn x8, #4
    b.eq storage_pread_all.loop
    cmp x8, #0
    b.mi storage_pread_all.err
    b.eq storage_pread_all.done    // EOF
    add x21, x21, x8
    add x23, x23, x8
    sub x22, x22, x8
    add x24, x24, x8
    b storage_pread_all.loop
storage_pread_all.done:
    mov x8, x24
storage_pread_all.err:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// storage_pwrite_all(rdi=fd, rsi=buf, rdx=len, rcx=off) -> rax = bytes written or <0
// ============================================================================
storage_pwrite_all:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // fd
    mov x21, x1    // buf
    mov x22, x2    // remaining
    mov x23, x3    // offset
    mov w24, #0    // total written
storage_pwrite_all.loop:
    cbz x22, storage_pwrite_all.done
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call sys_pwrite64
    cmn x8, #4
    b.eq storage_pwrite_all.loop
    cmp x8, #0
    b.le storage_pwrite_all.err
    add x21, x21, x8
    add x23, x23, x8
    sub x22, x22, x8
    add x24, x24, x8
    b storage_pwrite_all.loop
storage_pwrite_all.done:
    mov x8, x24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
storage_pwrite_all.err:
    cmp x8, #0
    b.mi storage_pwrite_all.ret_err
    mov x8, #-1
storage_pwrite_all.ret_err:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: mkdir_p(rdi=path_cstr) -> eax = 0 ok, -1 err
// Creates parent directories recursively via sys_mkdirat.
// ============================================================================
mkdir_p:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #528    // 520B buf + 8B align (3 pushes + ret + 528 = 560)
    mov x19, x0
    call str_len
    cbz x8, mkdir_p.fail
    cmp x8, #511
    b.ls mkdir_p.len_ok
    mov w8, #511
mkdir_p.len_ok:
    mov x21, x8    // path len
    mov x0, x28
    mov x1, x19
    mov x2, x21
    call mem_copy
    strb wzr, [x28, x21]

    mov w22, #1    // start after leading '/' if any
mkdir_p.scan:
    cmp x22, x21
    b.hs mkdir_p.final
    ldrb w14, [x28, x22]
    cmp w14, #47
    b.ne mkdir_p.next
    strb wzr, [x28, x22]
    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #493    // mov edx, DIR_MODE
    call sys_mkdirat
    mov w14, #47
    strb w14, [x28, x22]
mkdir_p.next:
    add x22, x22, #1
    b mkdir_p.scan
mkdir_p.final:
    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #493    // mov edx, DIR_MODE
    call sys_mkdirat
    cbz x8, mkdir_p.ok
    cmn x8, #17    // cmp rax, EEXIST_NEG
    b.eq mkdir_p.ok
mkdir_p.fail:
    mov w8, #-1
    add x28, x28, #528
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
mkdir_p.ok:
    mov w8, #0
    add x28, x28, #528
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: cstr_append(rdi=dst, rsi=pos, rdx=src_cstr, rcx=cap) -> rax=new_pos
// ============================================================================
cstr_append:
    mov x8, x1
cstr_append.loop:
    ldrb w4, [x2]
    cbz w4, cstr_append.done
    add x5, x8, #1
    cmp x5, x3
    b.hs cstr_append.done
    strb w4, [x0, x8]
    add x8, x8, #1
    add x2, x2, #1
    b cstr_append.loop
cstr_append.done:
    cmp x8, x3
    b.hs cstr_append.ret
    strb wzr, [x0, x8]
cstr_append.ret:
    return

// ============================================================================
// Internal: bytes_append(rdi=dst, rsi=pos, rdx=src, rcx=slen, r8=cap) -> rax=new_pos
// ============================================================================
bytes_append:
    mov x8, x1
    mov w5, #0
bytes_append.loop:
    cmp x5, x3
    b.hs bytes_append.done
    add x9, x8, #1
    cmp x9, x4
    b.hs bytes_append.done
    ldrb w14, [x2, x5]
    bfi x10, x14, #0, #8
    strb w10, [x0, x8]
    add x8, x8, #1
    add x5, x5, #1
    b bytes_append.loop
bytes_append.done:
    cmp x8, x4
    b.hs bytes_append.ret
    strb wzr, [x0, x8]
bytes_append.ret:
    return

// ============================================================================
// storage_infer_ctype(rdi=url, esi=ulen, rdx=body, rcx=blen, r8=out, r9d=cap) -> eax=len
// Infers a clean MIME Content-Type from URL extension or body prefix.
// ============================================================================
storage_infer_ctype:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // url
    mov w21, w1    // ulen
    mov x22, x2    // body
    mov x23, x3    // blen
    mov x24, x4    // out
    str x5, [x28, #-8]!    // save cap (6 pushes + ret = 56 -> sub 8 for align)
    sub x28, x28, #8

// Strip query '?' or fragment '#' from ulen
    mov w3, #0
storage_infer_ctype.q_scan:
    cmp w3, w21
    b.hs storage_infer_ctype.q_done
    ldrb w14, [x19, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #63
    b.eq storage_infer_ctype.q_cut
    and w14, w8, #0xff
    cmp w14, #35
    b.eq storage_infer_ctype.q_cut
    add w3, w3, #1
    b storage_infer_ctype.q_scan
storage_infer_ctype.q_cut:
    mov w21, w3
storage_infer_ctype.q_done:

// Check extension suffixes on URL
    cmp w21, #5
    b.lo storage_infer_ctype.chk_4
    add x8, x19, x21
    sub x8, x8, #5
    ldr w14, [x8]
    movz w13, #0x682e
    movk w13, #0x6d74, lsl #16
    cmp w14, w13
    b.ne storage_infer_ctype.chk_json
    ldrb w14, [x8, #4]
    cmp w14, #108
    b.eq storage_infer_ctype.is_html
storage_infer_ctype.chk_json:
    ldr w14, [x8]
    movz w13, #0x6a2e
    movk w13, #0x6f73, lsl #16
    cmp w14, w13
    b.ne storage_infer_ctype.chk_wasm
    ldrb w14, [x8, #4]
    cmp w14, #110
    b.eq storage_infer_ctype.is_json
storage_infer_ctype.chk_wasm:
    ldr w14, [x8]
    movz w13, #0x772e
    movk w13, #0x7361, lsl #16
    cmp w14, w13
    b.ne storage_infer_ctype.chk_jpeg
    ldrb w14, [x8, #4]
    cmp w14, #109
    b.eq storage_infer_ctype.is_wasm
storage_infer_ctype.chk_jpeg:
    ldr w14, [x8]
    movz w13, #0x6a2e
    movk w13, #0x6570, lsl #16
    cmp w14, w13
    b.ne storage_infer_ctype.chk_4
    ldrb w14, [x8, #4]
    cmp w14, #103
    b.eq storage_infer_ctype.is_jpg

storage_infer_ctype.chk_4:
    cmp w21, #4
    b.lo storage_infer_ctype.chk_3
    add x8, x19, x21
    sub x8, x8, #4
    ldr w14, [x8]
    movz w13, #0x682e
    movk w13, #0x6d74, lsl #16
    cmp w14, w13
    b.eq storage_infer_ctype.is_html
    ldr w14, [x8]
    movz w13, #0x632e
    movk w13, #0x7373, lsl #16
    cmp w14, w13
    b.eq storage_infer_ctype.is_css
    ldr w14, [x8]
    movz w13, #0x702e
    movk w13, #0x676e, lsl #16
    cmp w14, w13
    b.eq storage_infer_ctype.is_png
    ldr w14, [x8]
    movz w13, #0x6a2e
    movk w13, #0x6770, lsl #16
    cmp w14, w13
    b.eq storage_infer_ctype.is_jpg
    ldr w14, [x8]
    movz w13, #0x732e
    movk w13, #0x6776, lsl #16
    cmp w14, w13
    b.eq storage_infer_ctype.is_svg

storage_infer_ctype.chk_3:
    cmp w21, #3
    b.lo storage_infer_ctype.chk_body
    add x8, x19, x21
    sub x8, x8, #3
    ldrb w14, [x8]
    cmp w14, #46
    b.ne storage_infer_ctype.chk_body
    ldrh w14, [x8, #1]
    mov w13, #29546
    cmp w14, w13
    b.eq storage_infer_ctype.is_js

storage_infer_ctype.chk_body:
    cbz x22, storage_infer_ctype.is_html
    cbz x23, storage_infer_ctype.is_html
// Skip leading whitespace in body
    mov w3, #0
storage_infer_ctype.ws:
    cmp x3, x23
    b.hs storage_infer_ctype.is_plain
    ldrb w14, [x22, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq storage_infer_ctype.ws_n
    and w14, w8, #0xff
    cmp w14, #10
    b.eq storage_infer_ctype.ws_n
    and w14, w8, #0xff
    cmp w14, #13
    b.eq storage_infer_ctype.ws_n
    and w14, w8, #0xff
    cmp w14, #9
    b.eq storage_infer_ctype.ws_n
    b storage_infer_ctype.ws_done
storage_infer_ctype.ws_n:
    add x3, x3, #1
    cmp x3, #32
    b.lo storage_infer_ctype.ws
storage_infer_ctype.ws_done:
    ldrb w14, [x22, x3]
    cmp w14, #60
    b.eq storage_infer_ctype.is_html
    ldrb w14, [x22, x3]
    cmp w14, #123
    b.eq storage_infer_ctype.is_json
    ldrb w14, [x22, x3]
    cmp w14, #91
    b.eq storage_infer_ctype.is_json
    b storage_infer_ctype.is_plain

storage_infer_ctype.is_html:
    adrp x1, str_ct_html
    add x1, x1, :lo12:str_ct_html
    b storage_infer_ctype.copy_ct
storage_infer_ctype.is_css:
    adrp x1, str_ct_css
    add x1, x1, :lo12:str_ct_css
    b storage_infer_ctype.copy_ct
storage_infer_ctype.is_js:
    adrp x1, str_ct_js
    add x1, x1, :lo12:str_ct_js
    b storage_infer_ctype.copy_ct
storage_infer_ctype.is_json:
    adrp x1, str_ct_json
    add x1, x1, :lo12:str_ct_json
    b storage_infer_ctype.copy_ct
storage_infer_ctype.is_png:
    adrp x1, str_ct_png
    add x1, x1, :lo12:str_ct_png
    b storage_infer_ctype.copy_ct
storage_infer_ctype.is_jpg:
    adrp x1, str_ct_jpg
    add x1, x1, :lo12:str_ct_jpg
    b storage_infer_ctype.copy_ct
storage_infer_ctype.is_svg:
    adrp x1, str_ct_svg
    add x1, x1, :lo12:str_ct_svg
    b storage_infer_ctype.copy_ct
storage_infer_ctype.is_wasm:
    adrp x1, str_ct_wasm
    add x1, x1, :lo12:str_ct_wasm
    b storage_infer_ctype.copy_ct
storage_infer_ctype.is_plain:
    adrp x1, str_ct_plain
    add x1, x1, :lo12:str_ct_plain

storage_infer_ctype.copy_ct:
    mov x19, x1
    mov x0, x1
    call str_len
    ldr x3, [x28, #8]    // saved out_cap
    cbz x3, storage_infer_ctype.zero_out
    sub x3, x3, #1
    cmp x8, x3
    b.ls storage_infer_ctype.fit
    mov x8, x3
storage_infer_ctype.fit:
    mov x21, x8
    mov x0, x24
    mov x1, x19
    mov x2, x21
    call mem_copy
    strb wzr, [x24, x21]
    mov w8, w21
    b storage_infer_ctype.done
storage_infer_ctype.zero_out:
    mov w8, #0
storage_infer_ctype.done:
    add x28, x28, #8
    ldp x5, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// storage_init(rdi=data_dir_or_null, rsi=envp) -> rax = 0 ok, -1 err
// Resolves <data_dir> (--data-dir, else $XDG_CACHE_HOME/assemblium, else
// $TMPDIR/assemblium-cache, else /tmp/assemblium-cache), creates http/, idb/, sw/, swcache/ subdirectories.
// ============================================================================
storage_init:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #608    // path scratch buffer (5 pushes + ret + 608 = 656)
    mov x19, x0    // data_dir_or_null
    mov x21, x1    // envp

// Clear previous state (supports clean re-init in tests)
    adrp x16, g_storage_enabled
    str wzr, [x16, :lo12:g_storage_enabled]
    adrp x16, g_storage_dir_len
    str wzr, [x16, :lo12:g_storage_dir_len]
    adrp x16, g_idb_count
    str wzr, [x16, :lo12:g_idb_count]
    adrp x0, g_idb_dbs
    add x0, x0, :lo12:g_idb_dbs
    mov w1, #1280    // mov esi, (IDB_MAX_DBS * IDB_SLOT_SIZE)
    call mem_zero

// 1. Explicit data_dir?
    cbz x19, storage_init.try_env
    ldrb w14, [x19]
    cbz w14, storage_init.try_env
    adrp x0, g_storage_dir
    add x0, x0, :lo12:g_storage_dir
    mov w1, #0
    mov x2, x19
    mov w3, #512
    call cstr_append
    mov x22, x8
    b storage_init.strip_slash

storage_init.try_env:
    mov w19, #0    // value of TMPDIR=, if seen
    cbz x21, storage_init.use_default
storage_init.env_loop:
    ldr x23, [x21]
    cbz x23, storage_init.use_default
// Compare prefix "XDG_CACHE_HOME=" (15 bytes)
    mov w3, #0
    adrp x2, str_xdg_key
    add x2, x2, :lo12:str_xdg_key
storage_init.env_cmp:
    ldrb w14, [x23, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x2, x3]
    cmp w14, w15
    b.ne storage_init.env_next
    add w3, w3, #1
    cmp w3, #15    // cmp ecx, STR_XDG_KEY_LEN
    b.lo storage_init.env_cmp
// Matched XDG_CACHE_HOME=
    add x23, x23, #15    // lea r14, [r14 + STR_XDG_KEY_LEN]
    ldrb w14, [x23]
    cbz w14, storage_init.env_skip
    adrp x0, g_storage_dir
    add x0, x0, :lo12:g_storage_dir
    mov w1, #0
    mov x2, x23
    mov w3, #496
    call cstr_append
    adrp x0, g_storage_dir
    add x0, x0, :lo12:g_storage_dir
    mov x1, x8
    adrp x2, str_xdg_suffix
    add x2, x2, :lo12:str_xdg_suffix
    mov w3, #512
    call cstr_append
    mov x22, x8
    b storage_init.strip_slash
storage_init.env_next:
// Compare prefix "TMPDIR=" (7 bytes)
    mov w3, #0
    adrp x2, str_tmpdir_key
    add x2, x2, :lo12:str_tmpdir_key
storage_init.env_tmp_cmp:
    ldrb w14, [x23, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x2, x3]
    cmp w14, w15
    b.ne storage_init.env_skip
    add w3, w3, #1
    cmp w3, #7    // cmp ecx, STR_TMPDIR_KEY_LEN
    b.lo storage_init.env_tmp_cmp
    add x19, x23, #7    // lea rbx, [r14 + STR_TMPDIR_KEY_LEN]
storage_init.env_skip:
    add x21, x21, #8
    b storage_init.env_loop

storage_init.use_default:
    cbz x19, storage_init.use_tmp
    ldrb w14, [x19]
    cbz w14, storage_init.use_tmp
    adrp x0, g_storage_dir
    add x0, x0, :lo12:g_storage_dir
    mov w1, #0
    mov x2, x19
    mov w3, #488
    call cstr_append
    adrp x0, g_storage_dir
    add x0, x0, :lo12:g_storage_dir
    mov x1, x8
    adrp x2, str_default_dir+4    // "/assemblium-cache"
    add x2, x2, :lo12:str_default_dir+4
    mov w3, #512
    call cstr_append
    mov x22, x8
    b storage_init.strip_slash

storage_init.use_tmp:
    adrp x0, g_storage_dir
    add x0, x0, :lo12:g_storage_dir
    mov w1, #0
    adrp x2, str_default_dir
    add x2, x2, :lo12:str_default_dir
    mov w3, #512
    call cstr_append
    mov x22, x8

storage_init.strip_slash:
    adrp x0, g_storage_dir
    add x0, x0, :lo12:g_storage_dir
storage_init.strip_loop:
    cmp x22, #1
    b.ls storage_init.strip_done
    add x16, x0, x22
    ldrb w14, [x16, #-1]
    cmp w14, #47
    b.ne storage_init.strip_done
    sub x22, x22, #1
    strb wzr, [x0, x22]
    b storage_init.strip_loop
storage_init.strip_done:
    adrp x16, g_storage_dir_len
    str w22, [x16, :lo12:g_storage_dir_len]

// Create base directory recursively
    adrp x0, g_storage_dir
    add x0, x0, :lo12:g_storage_dir
    call mkdir_p
    cmp w8, #0
    b.mi storage_init.fail

// Create subdirectories: http, idb, sw, swcache
    adrp x23, str_sub_http
    add x23, x23, :lo12:str_sub_http
    call storage_init.make_subdir
    cmp w8, #0
    b.mi storage_init.fail

    adrp x23, str_sub_idb
    add x23, x23, :lo12:str_sub_idb
    call storage_init.make_subdir
    cmp w8, #0
    b.mi storage_init.fail

    adrp x23, str_sub_sw
    add x23, x23, :lo12:str_sub_sw
    call storage_init.make_subdir
    cmp w8, #0
    b.mi storage_init.fail

    adrp x23, str_sub_swcache
    add x23, x23, :lo12:str_sub_swcache
    call storage_init.make_subdir
    cmp w8, #0
    b.mi storage_init.fail

    mov w14, #1
    adrp x16, g_storage_enabled
    str w14, [x16, :lo12:g_storage_enabled]
    mov w8, #0
    add x28, x28, #608
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

storage_init.fail:
    mov x8, #-1
    add x28, x28, #608
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Local helper (uses rsp+8 as 600B path buffer, r14=sub suffix)
storage_init.make_subdir:
    add x0, x28, #8
    mov w1, #0
    adrp x2, g_storage_dir
    add x2, x2, :lo12:g_storage_dir
    mov w3, #600
    call cstr_append
    add x0, x28, #8
    mov x1, x8
    mov x2, x23
    mov w3, #600
    call cstr_append
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #8
    mov w2, #493    // mov edx, DIR_MODE
    call sys_mkdirat
    cbz x8, storage_init.ms_ok
    cmn x8, #17    // cmp rax, EEXIST_NEG
    b.eq storage_init.ms_ok
    mov w8, #-1
    return
storage_init.ms_ok:
    mov w8, #0
    return

// ============================================================================
// Internal: build_http_cache_paths(rdi=url, esi=ulen, rdx=final_buf, rcx=tmp_buf)
// Builds <dir>/http/<sha256_hex>.cache and optionally <dir>/http/<sha256_hex>.cache.tmp
// ============================================================================
build_http_cache_paths:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #80    // 65B hex + align (3 pushes + ret + 80 = 112)
    mov x19, x2    // final_buf
    mov x21, x3    // tmp_buf (may be 0)
    mov w1, w1    // zero-extend ulen
    mov x2, x28    // out_hex65
    call storage_sha256_hex

// Build final_buf
    mov x0, x19
    mov w1, #0
    adrp x2, g_storage_dir
    add x2, x2, :lo12:g_storage_dir
    mov w3, #640
    call cstr_append
    mov x0, x19
    mov x1, x8
    adrp x2, str_sub_http
    add x2, x2, :lo12:str_sub_http
    mov w3, #640
    call cstr_append
    mov w14, #47
    strb w14, [x19, x8]
    add x8, x8, #1
    strb wzr, [x19, x8]
    mov x0, x19
    mov x1, x8
    mov x2, x28
    mov w3, #640
    call cstr_append
    mov x22, x8    // prefix len up to end of hex
    mov x0, x19
    mov x1, x22
    adrp x2, str_ext_cache
    add x2, x2, :lo12:str_ext_cache
    mov w3, #640
    call cstr_append

    cbz x21, build_http_cache_paths.done
    mov x0, x21
    mov x1, x19
    mov x2, x22
    call mem_copy
    strb wzr, [x21, x22]
    mov x0, x21
    mov x1, x22
    adrp x2, str_ext_cache_tmp
    add x2, x2, :lo12:str_ext_cache_tmp
    mov w3, #640
    call cstr_append
build_http_cache_paths.done:
    add x28, x28, #80
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// storage_cache_store(rdi=url_ptr, esi=url_len, rdx=body_ptr, rcx=body_len,
//                     r8=etag_ptr, r9d=max_age_sec) -> rax = 0 ok, -1 err
// Honors Cache-Control: no-store when max_age_sec < 0 (returns 0 without writing).
// ============================================================================
storage_cache_store:
// Honor no-store when max_age_sec < 0
    cmp w5, #0
    b.pl storage_cache_store.do_store
    mov w8, #0
    return
storage_cache_store.do_store:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Frame: 6 pushes (48) + ret (8) = 56 -> sub 1496 -> total 1552 (16*97)
// Layout on stack:
//   [rsp + 0   .. 639 ] : final_path (640B)
//   [rsp + 640 .. 1279] : tmp_path   (640B)
//   [rsp + 1280.. 1407] : ctype_buf  (128B)
//   [rsp + 1408.. 1439] : hdr        (32B, 28B used)
//   [rsp + 1440.. 1447] : body_ptr
//   [rsp + 1448.. 1455] : body_len
//   [rsp + 1456.. 1463] : etag_ptr
//   [rsp + 1464.. 1471] : etag_len
//   [rsp + 1472.. 1479] : ctype_len
//   [rsp + 1480.. 1487] : max_age_sec (qword)
    sub x28, x28, #1496

    adrp x16, g_storage_enabled
    ldr w14, [x16, :lo12:g_storage_enabled]
    cbz w14, storage_cache_store.fail
    cbz x0, storage_cache_store.fail
    cmp w1, #0
    b.le storage_cache_store.fail

    mov x19, x0    // url_ptr
    mov w21, w1    // url_len
    str x2, [x28, #1440]    // body_ptr
    str x3, [x28, #1448]    // body_len
    str x4, [x28, #1456]    // etag_ptr
    sxtw x8, w5
    str x8, [x28, #1480]    // max_age_sec

// Compute etag_len (capped at 255)
    mov w8, #0
    cbz x4, storage_cache_store.etag_done
    mov x0, x4
    call str_len
    cmp x8, #255
    b.ls storage_cache_store.etag_done
    mov w8, #255
storage_cache_store.etag_done:
    str x8, [x28, #1464]

// Infer ctype
    mov x0, x19
    mov w1, w21
    ldr x2, [x28, #1440]
    ldr x3, [x28, #1448]
    add x4, x28, #1280
    mov w5, #128
    call storage_infer_ctype
    str x8, [x28, #1472]

// Build cache paths
    mov x0, x19
    mov w1, w21
    mov x2, x28
    add x3, x28, #640
    call build_http_cache_paths

// Compute expires_unix_u64 = now + max_age_sec
    call sys_now_unix_sec
    ldr x15, [x28, #1480]
    add x8, x8, x15

// Fill 28-byte header
    movz w14, #0x5341    // mov dword [rsp + 1408 + HCACHE_MAGIC], HCACHE_MAGIC_VAL
    movk w14, #0x434d, lsl #16
    str w14, [x28, #1408]
    add x16, x28, #1412    // mov [rsp + 1408 + HCACHE_EXPIRES], rax
    str x8, [x16]
    ldr w8, [x28, #1464]
    str w8, [x28, #1420]    // mov [rsp + 1408 + HCACHE_ETAG_LEN], eax
    ldr x8, [x28, #1448]
    str x8, [x28, #1424]    // mov [rsp + 1408 + HCACHE_BODY_LEN], rax
    ldr w8, [x28, #1472]
    str w8, [x28, #1432]    // mov [rsp + 1408 + HCACHE_CTYPE_LEN], eax

// Open tmp file
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #577    // mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov w3, #420    // mov ecx, FILE_MODE
    call sys_openat
    cmp x8, #0
    b.mi storage_cache_store.fail
    mov x22, x8    // fd
    mov w23, #0    // write offset

// Write 28-byte header
    mov x0, x22
    add x1, x28, #1408
    mov w2, #28    // mov edx, HCACHE_HDR_SIZE
    mov w3, #0
    call storage_pwrite_all
    cmp x8, #28    // cmp rax, HCACHE_HDR_SIZE
    b.ne storage_cache_store.fail_close
    add x23, x23, #28    // add r14, HCACHE_HDR_SIZE

// Write etag
    ldr x24, [x28, #1464]
    cbz x24, storage_cache_store.skip_etag
    mov x0, x22
    ldr x1, [x28, #1456]
    mov x2, x24
    mov x3, x23
    call storage_pwrite_all
    cmp x8, x24
    b.ne storage_cache_store.fail_close
    add x23, x23, x24
storage_cache_store.skip_etag:

// Write ctype
    ldr x24, [x28, #1472]
    cbz x24, storage_cache_store.skip_ctype
    mov x0, x22
    add x1, x28, #1280
    mov x2, x24
    mov x3, x23
    call storage_pwrite_all
    cmp x8, x24
    b.ne storage_cache_store.fail_close
    add x23, x23, x24
storage_cache_store.skip_ctype:

// Write body
    ldr x24, [x28, #1448]
    cbz x24, storage_cache_store.skip_body
    mov x0, x22
    ldr x1, [x28, #1440]
    mov x2, x24
    mov x3, x23
    call storage_pwrite_all
    cmp x8, x24
    b.ne storage_cache_store.fail_close
storage_cache_store.skip_body:

// fsync + close + atomic renameat
    mov x0, x22
    call sys_fsync
    cmp x8, #0
    b.mi storage_cache_store.fail_close
    mov x0, x22
    call sys_close

    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #-100    // mov edx, AT_FDCWD
    mov x3, x28
    call sys_renameat
    cmp x8, #0
    b.mi storage_cache_store.fail_unlink

    mov w8, #0
    b storage_cache_store.out

storage_cache_store.fail_close:
    mov x0, x22
    call sys_close
storage_cache_store.fail_unlink:
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #0
    call sys_unlinkat
storage_cache_store.fail:
    mov x8, #-1
storage_cache_store.out:
    add x28, x28, #1496
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// storage_cache_lookup(rdi=url_ptr, esi=url_len, rdx=resp_ptr,
//                      rcx=etag_out, r8d=etag_cap) -> eax
//   1 = fresh cache hit (populates resp_ptr with RESP_STATUS=200, RESP_FROM_CACHE=1)
//   2 = stale cache entry (populates etag_out for conditional If-None-Match 304)
//   0 = miss
// ============================================================================
storage_cache_lookup:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 6 pushes + ret = 56 -> sub 856 -> total 912 (16*57)
//   [rsp + 0   .. 639] : path_buf (640B)
//   [rsp + 640 .. 671] : hdr (32B)
//   [rsp + 672 .. 799] : ctype_buf (128B)
//   [rsp + 800 .. 807] : resp_ptr
//   [rsp + 808 .. 815] : etag_out
//   [rsp + 816 .. 823] : etag_cap
//   [rsp + 824 .. 831] : body_ptr
//   [rsp + 832 .. 839] : body_cap
//   [rsp + 840 .. 847] : ctype_copy_len
    sub x28, x28, #856

    adrp x16, g_storage_enabled
    ldr w14, [x16, :lo12:g_storage_enabled]
    cbz w14, storage_cache_lookup.miss
    cbz x0, storage_cache_lookup.miss
    cmp w1, #0
    b.le storage_cache_lookup.miss

    mov x19, x0    // url_ptr
    mov w21, w1    // url_len
    str x2, [x28, #800]    // resp_ptr
    str x3, [x28, #808]    // etag_out
    mov w8, w4
    str x8, [x28, #816]    // etag_cap

// Build cache path
    mov x0, x19
    mov w1, w21
    mov x2, x28
    mov w3, #0
    call build_http_cache_paths

// Open O_RDONLY
    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi storage_cache_lookup.miss
    mov x22, x8    // fd

// Read 28-byte header
    mov x0, x22
    add x1, x28, #640
    mov w2, #28    // mov edx, HCACHE_HDR_SIZE
    mov w3, #0
    call storage_pread_all
    cmp x8, #28    // cmp rax, HCACHE_HDR_SIZE
    b.ne storage_cache_lookup.miss_close

// Validate magic and field bounds
    ldr w14, [x28, #640]    // cmp dword [rsp + 640 + HCACHE_MAGIC], HCACHE_MAGIC_VAL
    movz w13, #0x5341
    movk w13, #0x434d, lsl #16
    cmp w14, w13
    b.ne storage_cache_lookup.miss_close
    ldr w23, [x28, #652]    // mov r14d, [rsp + 640 + HCACHE_ETAG_LEN]
    cmp w23, #4096
    b.hi storage_cache_lookup.miss_close
    ldr w24, [x28, #664]    // mov r15d, [rsp + 640 + HCACHE_CTYPE_LEN]
    cmp w24, #1024
    b.hi storage_cache_lookup.miss_close
    ldr x8, [x28, #656]    // mov rax, [rsp + 640 + HCACHE_BODY_LEN]
    mov x13, #0x8000000    // cmp rax, HCACHE_MAX_BODY
    cmp x8, x13
    b.hi storage_cache_lookup.miss_close

// Check freshness against CLOCK_REALTIME
    call sys_now_unix_sec
    add x16, x28, #644    // cmp rax, [rsp + 640 + HCACHE_EXPIRES]
    ldr x15, [x16]
    cmp x8, x15
    b.lo storage_cache_lookup.fresh_hit

// Stale entry: if ETag present, copy into etag_out and return 2
    cbz w23, storage_cache_lookup.miss_close
    ldr x3, [x28, #808]    // etag_out
    ldr x2, [x28, #816]    // etag_cap
    cbz x3, storage_cache_lookup.ret_stale
    cbz x2, storage_cache_lookup.ret_stale
    sub x2, x2, #1    // leave room for NUL
    mov w8, w23
    cmp x8, x2
    b.ls storage_cache_lookup.etag_fit
    mov x8, x2
storage_cache_lookup.etag_fit:
    mov x23, x8    // bytes to read
    mov x0, x22
    mov x1, x3
    mov x2, x23
    mov w3, #28    // mov ecx, HCACHE_HDR_SIZE
    call storage_pread_all
    cmp x8, x23
    b.ne storage_cache_lookup.miss_close
    ldr x3, [x28, #808]
    strb wzr, [x3, x23]
storage_cache_lookup.ret_stale:
    mov x0, x22
    call sys_close
    mov w8, #2
    b storage_cache_lookup.out

storage_cache_lookup.fresh_hit:
// Read ctype (capped to CTYPE_MAX_LEN - 1 = 127)
    mov w8, w24
    cmp w8, #127    // cmp eax, (CTYPE_MAX_LEN - 1)
    b.ls storage_cache_lookup.ct_ok
    mov w8, #127    // mov eax, (CTYPE_MAX_LEN - 1)
storage_cache_lookup.ct_ok:
    str x8, [x28, #840]
    cbz w8, storage_cache_lookup.ct_zero
    mov x0, x22
    add x1, x28, #672
    mov x2, x8
    mov w3, #28    // mov ecx, HCACHE_HDR_SIZE
    add x3, x3, x23    // offset = 28 + etag_len
    call storage_pread_all
    ldr x15, [x28, #840]
    cmp x8, x15
    b.ne storage_cache_lookup.miss_close
storage_cache_lookup.ct_zero:
    ldr x8, [x28, #840]
    add x16, x28, x8
    strb wzr, [x16, #672]

// Allocate page-rounded body buffer (+1 for trailing NUL)
    ldr x8, [x28, #656]    // mov rax, [rsp + 640 + HCACHE_BODY_LEN]
    add x8, x8, #4096
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #832]    // body_cap
    mov x0, x8
    call mem_alloc_pages
    cbz x8, storage_cache_lookup.miss_close
    str x8, [x28, #824]    // body_ptr

// Read body from offset = 28 + etag_len + ctype_len
    ldr x2, [x28, #656]    // mov rdx, [rsp + 640 + HCACHE_BODY_LEN]
    cbz x2, storage_cache_lookup.body_done
    mov x0, x22
    mov x1, x8
    mov w3, #28    // mov ecx, HCACHE_HDR_SIZE
    add x3, x3, x23
    add x3, x3, x24
    call storage_pread_all
    ldr x15, [x28, #656]    // cmp rax, [rsp + 640 + HCACHE_BODY_LEN]
    cmp x8, x15
    b.ne storage_cache_lookup.miss_free
storage_cache_lookup.body_done:
    ldr x0, [x28, #824]
    ldr x8, [x28, #656]    // mov rax, [rsp + 640 + HCACHE_BODY_LEN]
    strb wzr, [x0, x8]

    mov x0, x22
    call sys_close

// Populate HttpResponse struct
    ldr x23, [x28, #800]    // resp_ptr
    cbz x23, storage_cache_lookup.free_no_resp

    mov x0, x23
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero

    mov w14, #200    // mov dword [r14 + RESP_STATUS], 200
    str w14, [x23]
    ldr x8, [x28, #824]
    str x8, [x23, #8]    // mov [r14 + RESP_BODY_PTR], rax
    ldr x8, [x28, #656]    // mov rax, [rsp + 640 + HCACHE_BODY_LEN]
    str x8, [x23, #16]    // mov [r14 + RESP_BODY_LEN], rax
    ldr x8, [x28, #832]
    str x8, [x23, #24]    // mov [r14 + RESP_BODY_CAP], rax
    mov w14, #1    // mov dword [r14 + RESP_FROM_CACHE], 1
    str w14, [x23, #1316]

// Copy Content-Type
    ldr x3, [x28, #840]
    str w3, [x23, #44]    // mov [r14 + RESP_CTYPE_LEN], ecx
    cbz x3, storage_cache_lookup.copy_url
    add x0, x23, #1072    // lea rdi, [r14 + RESP_CTYPE]
    add x1, x28, #672
    mov x2, x3
    call mem_copy
    ldr x3, [x28, #840]
    add x16, x23, x3    // mov byte [r14 + RESP_CTYPE + rcx], 0
    strb wzr, [x16, #1072]

storage_cache_lookup.copy_url:
    mov w3, w21
    cmp w3, #1023    // cmp ecx, (URL_MAX_LEN - 1)
    b.ls storage_cache_lookup.url_ok
    mov w3, #1023    // mov ecx, (URL_MAX_LEN - 1)
storage_cache_lookup.url_ok:
    str w3, [x23, #40]    // mov [r14 + RESP_FINAL_URL_LEN], ecx
    add x0, x23, #48    // lea rdi, [r14 + RESP_FINAL_URL]
    mov x1, x19
    mov w2, w3
    call mem_copy
    ldr w3, [x23, #40]    // mov ecx, [r14 + RESP_FINAL_URL_LEN]
    add x16, x23, x3    // mov byte [r14 + RESP_FINAL_URL + rcx], 0
    strb wzr, [x16, #48]

    mov w8, #1
    b storage_cache_lookup.out

storage_cache_lookup.free_no_resp:
    ldr x0, [x28, #824]
    ldr x1, [x28, #832]
    call mem_free_pages
    mov w8, #1
    b storage_cache_lookup.out

storage_cache_lookup.miss_free:
    ldr x0, [x28, #824]
    ldr x1, [x28, #832]
    call mem_free_pages
storage_cache_lookup.miss_close:
    mov x0, x22
    call sys_close
storage_cache_lookup.miss:
    mov w8, #0
storage_cache_lookup.out:
    add x28, x28, #856
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// storage_cache_revalidate(rdi=url_ptr, esi=url_len, rdx=resp_ptr,
//                          ecx=new_max_age_sec) -> eax (1=ok served, 0=miss)
// Serves cached body on 304 Not Modified and atomically refreshes expiry.
// ============================================================================
storage_cache_revalidate:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 6 pushes + ret = 56 -> sub 1768 -> total 1824 (16*114)
//   [rsp + 0    .. 639 ] : final_path (640B)
//   [rsp + 640  .. 1279] : tmp_path   (640B)
//   [rsp + 1280 .. 1535] : etag_buf   (256B)
//   [rsp + 1536 .. 1663] : ctype_buf  (128B)
//   [rsp + 1664 .. 1695] : hdr        (32B)
//   [rsp + 1696 .. 1703] : resp_ptr
//   [rsp + 1704 .. 1711] : new_max_age (qword)
//   [rsp + 1712 .. 1719] : body_ptr
//   [rsp + 1720 .. 1727] : body_cap
//   [rsp + 1728 .. 1735] : etag_len
//   [rsp + 1736 .. 1743] : ctype_len
    sub x28, x28, #1768

    adrp x16, g_storage_enabled
    ldr w14, [x16, :lo12:g_storage_enabled]
    cbz w14, storage_cache_revalidate.miss
    cbz x0, storage_cache_revalidate.miss
    cmp w1, #0
    b.le storage_cache_revalidate.miss

    mov x19, x0    // url_ptr
    mov w21, w1    // url_len
    str x2, [x28, #1696]    // resp_ptr
    cmp w3, #0
    b.pl storage_cache_revalidate.age_pos
    mov w3, #0
storage_cache_revalidate.age_pos:
    sxtw x8, w3
    str x8, [x28, #1704]

// Build final & tmp paths
    mov x0, x19
    mov w1, w21
    mov x2, x28
    add x3, x28, #640
    call build_http_cache_paths

// Open existing cache file O_RDONLY
    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #0
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi storage_cache_revalidate.miss
    mov x22, x8    // read fd

// Read header
    mov x0, x22
    add x1, x28, #1664
    mov w2, #28    // mov edx, HCACHE_HDR_SIZE
    mov w3, #0
    call storage_pread_all
    cmp x8, #28    // cmp rax, HCACHE_HDR_SIZE
    b.ne storage_cache_revalidate.miss_close

    ldr w14, [x28, #1664]    // cmp dword [rsp + 1664 + HCACHE_MAGIC], HCACHE_MAGIC_VAL
    movz w13, #0x5341
    movk w13, #0x434d, lsl #16
    cmp w14, w13
    b.ne storage_cache_revalidate.miss_close

    ldr w23, [x28, #1676]    // mov r14d, [rsp + 1664 + HCACHE_ETAG_LEN]
    cmp w23, #255
    b.hi storage_cache_revalidate.miss_close
    str x23, [x28, #1728]

    ldr w24, [x28, #1688]    // mov r15d, [rsp + 1664 + HCACHE_CTYPE_LEN]
    cmp w24, #127    // cmp r15d, (CTYPE_MAX_LEN - 1)
    b.hi storage_cache_revalidate.miss_close
    str x24, [x28, #1736]

    ldr x8, [x28, #1680]    // mov rax, [rsp + 1664 + HCACHE_BODY_LEN]
    mov x13, #0x8000000    // cmp rax, HCACHE_MAX_BODY
    cmp x8, x13
    b.hi storage_cache_revalidate.miss_close

// Read etag
    cbz x23, storage_cache_revalidate.no_etag
    mov x0, x22
    add x1, x28, #1280
    mov x2, x23
    mov w3, #28    // mov ecx, HCACHE_HDR_SIZE
    call storage_pread_all
    cmp x8, x23
    b.ne storage_cache_revalidate.miss_close
storage_cache_revalidate.no_etag:
    add x16, x28, x23
    strb wzr, [x16, #1280]

// Read ctype
    cbz x24, storage_cache_revalidate.no_ctype
    mov x0, x22
    add x1, x28, #1536
    mov x2, x24
    mov w3, #28    // mov ecx, HCACHE_HDR_SIZE
    add x3, x3, x23
    call storage_pread_all
    cmp x8, x24
    b.ne storage_cache_revalidate.miss_close
storage_cache_revalidate.no_ctype:
    add x16, x28, x24
    strb wzr, [x16, #1536]

// Allocate & read body
    ldr x8, [x28, #1680]    // mov rax, [rsp + 1664 + HCACHE_BODY_LEN]
    add x8, x8, #4096
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #1720]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, storage_cache_revalidate.miss_close
    str x8, [x28, #1712]

    ldr x2, [x28, #1680]    // mov rdx, [rsp + 1664 + HCACHE_BODY_LEN]
    cbz x2, storage_cache_revalidate.body_ok
    mov x0, x22
    mov x1, x8
    mov w3, #28    // mov ecx, HCACHE_HDR_SIZE
    add x3, x3, x23
    add x3, x3, x24
    call storage_pread_all
    ldr x15, [x28, #1680]    // cmp rax, [rsp + 1664 + HCACHE_BODY_LEN]
    cmp x8, x15
    b.ne storage_cache_revalidate.miss_free
storage_cache_revalidate.body_ok:
    ldr x0, [x28, #1712]
    ldr x8, [x28, #1680]    // mov rax, [rsp + 1664 + HCACHE_BODY_LEN]
    strb wzr, [x0, x8]

    mov x0, x22
    call sys_close

// Update expiry and atomically rewrite cache file
    call sys_now_unix_sec
    ldr x15, [x28, #1704]
    add x8, x8, x15
    add x16, x28, #1668    // mov [rsp + 1664 + HCACHE_EXPIRES], rax
    str x8, [x16]

    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #577    // mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov w3, #420    // mov ecx, FILE_MODE
    call sys_openat
    cmp x8, #0
    b.mi storage_cache_revalidate.populate_resp    // still serve body even if refresh write fails
    mov x22, x8

// Write updated header + etag + ctype + body
    mov x0, x22
    add x1, x28, #1664
    mov w2, #28    // mov edx, HCACHE_HDR_SIZE
    mov w3, #0
    call storage_pwrite_all
    cmp x8, #28    // cmp rax, HCACHE_HDR_SIZE
    b.ne storage_cache_revalidate.rw_abort

    mov w3, #28    // mov rcx, HCACHE_HDR_SIZE
    cbz x23, storage_cache_revalidate.rw_ct
    mov x0, x22
    add x1, x28, #1280
    mov x2, x23
    call storage_pwrite_all
    cmp x8, x23
    b.ne storage_cache_revalidate.rw_abort
storage_cache_revalidate.rw_ct:
    cbz x24, storage_cache_revalidate.rw_body
    mov x0, x22
    add x1, x28, #1536
    mov x2, x24
    mov w3, #28    // mov rcx, HCACHE_HDR_SIZE
    add x3, x3, x23
    call storage_pwrite_all
    cmp x8, x24
    b.ne storage_cache_revalidate.rw_abort
storage_cache_revalidate.rw_body:
    ldr x2, [x28, #1680]    // mov rdx, [rsp + 1664 + HCACHE_BODY_LEN]
    cbz x2, storage_cache_revalidate.rw_sync
    mov x0, x22
    ldr x1, [x28, #1712]
    mov w3, #28    // mov rcx, HCACHE_HDR_SIZE
    add x3, x3, x23
    add x3, x3, x24
    call storage_pwrite_all
    ldr x15, [x28, #1680]    // cmp rax, [rsp + 1664 + HCACHE_BODY_LEN]
    cmp x8, x15
    b.ne storage_cache_revalidate.rw_abort
storage_cache_revalidate.rw_sync:
    mov x0, x22
    call sys_fsync
    mov x0, x22
    call sys_close
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #-100    // mov edx, AT_FDCWD
    mov x3, x28
    call sys_renameat
    b storage_cache_revalidate.populate_resp

storage_cache_revalidate.rw_abort:
    mov x0, x22
    call sys_close
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #0
    call sys_unlinkat

storage_cache_revalidate.populate_resp:
    ldr x23, [x28, #1696]
    cbz x23, storage_cache_revalidate.free_no_resp

    mov x0, x23
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero

    mov w14, #200    // mov dword [r14 + RESP_STATUS], 200
    str w14, [x23]
    ldr x8, [x28, #1712]
    str x8, [x23, #8]    // mov [r14 + RESP_BODY_PTR], rax
    ldr x8, [x28, #1680]    // mov rax, [rsp + 1664 + HCACHE_BODY_LEN]
    str x8, [x23, #16]    // mov [r14 + RESP_BODY_LEN], rax
    ldr x8, [x28, #1720]
    str x8, [x23, #24]    // mov [r14 + RESP_BODY_CAP], rax
    mov w14, #1    // mov dword [r14 + RESP_FROM_CACHE], 1
    str w14, [x23, #1316]

    ldr x3, [x28, #1736]
    str w3, [x23, #44]    // mov [r14 + RESP_CTYPE_LEN], ecx
    cbz x3, storage_cache_revalidate.pop_url
    add x0, x23, #1072    // lea rdi, [r14 + RESP_CTYPE]
    add x1, x28, #1536
    mov x2, x3
    call mem_copy
    ldr x3, [x28, #1736]
    add x16, x23, x3    // mov byte [r14 + RESP_CTYPE + rcx], 0
    strb wzr, [x16, #1072]

storage_cache_revalidate.pop_url:
    mov w3, w21
    cmp w3, #1023    // cmp ecx, (URL_MAX_LEN - 1)
    b.ls storage_cache_revalidate.u_ok
    mov w3, #1023    // mov ecx, (URL_MAX_LEN - 1)
storage_cache_revalidate.u_ok:
    str w3, [x23, #40]    // mov [r14 + RESP_FINAL_URL_LEN], ecx
    add x0, x23, #48    // lea rdi, [r14 + RESP_FINAL_URL]
    mov x1, x19
    mov w2, w3
    call mem_copy
    ldr w3, [x23, #40]    // mov ecx, [r14 + RESP_FINAL_URL_LEN]
    add x16, x23, x3    // mov byte [r14 + RESP_FINAL_URL + rcx], 0
    strb wzr, [x16, #48]

    mov w8, #1
    b storage_cache_revalidate.out

storage_cache_revalidate.free_no_resp:
    ldr x0, [x28, #1712]
    ldr x1, [x28, #1720]
    call mem_free_pages
    mov w8, #1
    b storage_cache_revalidate.out

storage_cache_revalidate.miss_free:
    ldr x0, [x28, #1712]
    ldr x1, [x28, #1720]
    call mem_free_pages
storage_cache_revalidate.miss_close:
    mov x0, x22
    call sys_close
storage_cache_revalidate.miss:
    mov w8, #0
storage_cache_revalidate.out:
    add x28, x28, #1768
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// storage_idb_open(rdi=db_name, esi=db_len) -> eax = db_id (1..32) or -1
// ============================================================================
storage_idb_open:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #80    // 65B hex + align (3 pushes + ret + 80 = 112)
    cbz x0, storage_idb_open.fail
    cmp w1, #0
    b.le storage_idb_open.fail

    mov w1, w1
    mov x2, x28
    call storage_sha256_hex

// Search existing open DB slots by 32-char hash prefix
    adrp x16, g_idb_count
    ldr w21, [x16, :lo12:g_idb_count]
    mov w19, #0
    adrp x22, g_idb_dbs
    add x22, x22, :lo12:g_idb_dbs
storage_idb_open.find_loop:
    cmp w19, w21
    b.hs storage_idb_open.alloc_new
    mov w13, #40    // imul eax, ebx, IDB_SLOT_SIZE
    mul w8, w19, w13
    add x0, x22, x8    // lea rdi, [r13 + rax + IDB_SLOT_HASH]
// Compare 32 bytes (4 qwords)
    ldr x3, [x0]
    ldr x15, [x28]
    cmp x3, x15
    b.ne storage_idb_open.next_slot
    ldr x3, [x0, #8]
    ldr x15, [x28, #8]
    cmp x3, x15
    b.ne storage_idb_open.next_slot
    ldr x3, [x0, #16]
    ldr x15, [x28, #16]
    cmp x3, x15
    b.ne storage_idb_open.next_slot
    ldr x3, [x0, #24]
    ldr x15, [x28, #24]
    cmp x3, x15
    b.ne storage_idb_open.next_slot
    add w8, w19, #1    // 1-based db_id
    b storage_idb_open.done
storage_idb_open.next_slot:
    add w19, w19, #1
    b storage_idb_open.find_loop

storage_idb_open.alloc_new:
    cmp w21, #32    // cmp r12d, IDB_MAX_DBS
    b.hs storage_idb_open.fail
    mov w13, #40    // imul eax, r12d, IDB_SLOT_SIZE
    mul w8, w21, w13
    add x0, x22, x8    // lea rdi, [r13 + rax + IDB_SLOT_HASH]
    mov x1, x28
    mov w2, #32
    call mem_copy
    mov w13, #40    // imul eax, r12d, IDB_SLOT_SIZE
    mul w8, w21, w13
    add x16, x22, x8    // mov byte [r13 + rax + IDB_SLOT_HASH + 32], 0
    strb wzr, [x16, #32]
    mov w14, #1    // mov dword [r13 + rax + IDB_SLOT_USED], 1
    add x16, x22, x8
    str w14, [x16, #36]
    add w21, w21, #1
    adrp x16, g_idb_count
    str w21, [x16, :lo12:g_idb_count]
    mov w8, w21
    b storage_idb_open.done

storage_idb_open.fail:
    mov w8, #-1
storage_idb_open.done:
    add x28, x28, #80
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: idb_build_store_dir(edi=db_id, rsi=store, edx=slen, rcx=dir_out) -> eax=len or -1
// Builds <data_dir>/idb/<db_hash32>_<store_hash32>
// ============================================================================
idb_build_store_dir:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #80    // 65B hex + align
    adrp x16, g_storage_enabled
    ldr w14, [x16, :lo12:g_storage_enabled]
    cbz w14, idb_build_store_dir.fail
    cmp w0, #1
    b.lt idb_build_store_dir.fail
    adrp x16, g_idb_count
    ldr w15, [x16, :lo12:g_idb_count]
    cmp w0, w15
    b.gt idb_build_store_dir.fail
    cbz x1, idb_build_store_dir.fail
    cmp w2, #0
    b.le idb_build_store_dir.fail

    mov w21, w0    // db_id (1-based)
    mov x19, x3    // dir_out

// Hash store name
    mov x0, x1
    mov w1, w2
    mov x2, x28
    call storage_sha256_hex

// Resolve db_hash ptr
    sub w21, w21, #1
    mov w13, #40    // imul r12d, r12d, IDB_SLOT_SIZE
    mul w21, w21, w13
    adrp x22, g_idb_dbs
    add x22, x22, :lo12:g_idb_dbs
    add x22, x22, x21    // lea r13, [r13 + r12 + IDB_SLOT_HASH]

// Build <data_dir>/idb/<db_hash32>_<store_hash32>
    mov x0, x19
    mov w1, #0
    adrp x2, g_storage_dir
    add x2, x2, :lo12:g_storage_dir
    mov w3, #640
    call cstr_append
    mov x0, x19
    mov x1, x8
    adrp x2, str_sub_idb
    add x2, x2, :lo12:str_sub_idb
    mov w3, #640
    call cstr_append
    mov w14, #47
    strb w14, [x19, x8]
    add x8, x8, #1
    strb wzr, [x19, x8]
    mov x0, x19
    mov x1, x8
    mov x2, x22
    mov w3, #32
    mov w4, #640
    call bytes_append
    mov w14, #95
    strb w14, [x19, x8]
    add x8, x8, #1
    strb wzr, [x19, x8]
    mov x0, x19
    mov x1, x8
    mov x2, x28
    mov w3, #32
    mov w4, #640
    call bytes_append

    add x28, x28, #80
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
idb_build_store_dir.fail:
    mov w8, #-1
    add x28, x28, #80
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// storage_idb_put(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen,
//                 r9=val, [rsp+8]=vlen) -> eax = 0 ok, -1 err
// ============================================================================
storage_idb_put:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 7th arg vlen is at [rbp + 16]
// 6 pushes + ret = 56 -> sub 2072 -> total 2128 (16*133)
//   [rsp + 0    .. 639 ] : store_dir  (640B)
//   [rsp + 640  .. 1279] : final_path (640B)
//   [rsp + 1280 .. 1919] : tmp_path   (640B)
//   [rsp + 1920 .. 1999] : key_hex    (80B)
//   [rsp + 2000 .. 2007] : rec_hdr    (8B: klen u32, vlen u32)
//   [rsp + 2008 .. 2015] : key_ptr
//   [rsp + 2016 .. 2023] : key_len
//   [rsp + 2024 .. 2031] : val_ptr
//   [rsp + 2032 .. 2039] : val_len
    sub x28, x28, #2072

    cbz x3, storage_idb_put.fail
    cmp w4, #0
    b.mi storage_idb_put.fail
    ldr w8, [x20, #16]    // vlen
    cmp w8, #0
    b.mi storage_idb_put.fail

    str x3, [x28, #2008]    // key_ptr
    mov w9, w4
    str x9, [x28, #2016]    // key_len
    str x5, [x28, #2024]    // val_ptr
    str x8, [x28, #2032]    // val_len

// Build store dir
    mov x3, x28
    call idb_build_store_dir
    cmp w8, #0
    b.mi storage_idb_put.fail
    mov x21, x8    // store_dir len

// Ensure store directory exists
    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #493    // mov edx, DIR_MODE
    call sys_mkdirat
    cbz x8, storage_idb_put.dir_ok
    cmn x8, #17    // cmp rax, EEXIST_NEG
    b.ne storage_idb_put.fail
storage_idb_put.dir_ok:

// Hash key -> 32 hex chars
    ldr x0, [x28, #2008]
    ldr x1, [x28, #2016]
    add x2, x28, #1920
    call storage_sha256_hex

// Build final_path = <store_dir>/<key_hash32>.kv
    add x0, x28, #640
    mov x1, x28
    mov x2, x21
    call mem_copy
    mov w14, #47
    add x16, x28, x21
    strb w14, [x16, #640]
    add x21, x21, #1
    add x16, x28, x21
    strb wzr, [x16, #640]
    add x0, x28, #640
    mov x1, x21
    add x2, x28, #1920
    mov w3, #32
    mov w4, #640
    call bytes_append
    mov x23, x8    // len up to end of key_hash32
    add x0, x28, #640
    mov x1, x23
    adrp x2, str_ext_kv
    add x2, x2, :lo12:str_ext_kv
    mov w3, #640
    call cstr_append

// Build tmp_path = <store_dir>/<key_hash32>.kv.tmp
    add x0, x28, #1280
    add x1, x28, #640
    mov x2, x23
    call mem_copy
    add x16, x28, x23
    strb wzr, [x16, #1280]
    add x0, x28, #1280
    mov x1, x23
    adrp x2, str_ext_kv_tmp
    add x2, x2, :lo12:str_ext_kv_tmp
    mov w3, #640
    call cstr_append

// Open tmp file
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #1280
    mov w2, #577    // mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov w3, #420    // mov ecx, FILE_MODE
    call sys_openat
    cmp x8, #0
    b.mi storage_idb_put.fail
    mov x22, x8    // fd

// Write 8-byte header (klen, vlen)
    ldr w8, [x28, #2016]
    str w8, [x28, #2000]    // mov [rsp + 2000 + IDB_REC_KLEN], eax
    ldr w8, [x28, #2032]
    str w8, [x28, #2004]    // mov [rsp + 2000 + IDB_REC_VLEN], eax

    mov x0, x22
    add x1, x28, #2000
    mov w2, #8    // mov edx, IDB_REC_HDR_SIZE
    mov w3, #0
    call storage_pwrite_all
    cmp x8, #8    // cmp rax, IDB_REC_HDR_SIZE
    b.ne storage_idb_put.fail_close

// Write key bytes at offset 8
    ldr x24, [x28, #2016]
    cbz x24, storage_idb_put.skip_key
    mov x0, x22
    ldr x1, [x28, #2008]
    mov x2, x24
    mov w3, #8    // mov ecx, IDB_REC_HDR_SIZE
    call storage_pwrite_all
    cmp x8, x24
    b.ne storage_idb_put.fail_close
storage_idb_put.skip_key:

// Write val bytes at offset 8 + klen
    ldr x2, [x28, #2032]
    cbz x2, storage_idb_put.skip_val
    mov x0, x22
    ldr x1, [x28, #2024]
    add x3, x24, #8    // lea rcx, [r15 + IDB_REC_HDR_SIZE]
    call storage_pwrite_all
    ldr x15, [x28, #2032]
    cmp x8, x15
    b.ne storage_idb_put.fail_close
storage_idb_put.skip_val:

// fsync + close + atomic renameat
    mov x0, x22
    call sys_fsync
    cmp x8, #0
    b.mi storage_idb_put.fail_close
    mov x0, x22
    call sys_close

    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #1280
    mov w2, #-100    // mov edx, AT_FDCWD
    add x3, x28, #640
    call sys_renameat
    cmp x8, #0
    b.mi storage_idb_put.fail_unlink

    mov w8, #0
    b storage_idb_put.out

storage_idb_put.fail_close:
    mov x0, x22
    call sys_close
storage_idb_put.fail_unlink:
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #1280
    mov w2, #0
    call sys_unlinkat
storage_idb_put.fail:
    mov w8, #-1
storage_idb_put.out:
    add x28, x28, #2072
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// storage_idb_get(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen,
//                 r9=out_buf, [rsp+8]=out_cap) -> rax = len or -1
// ============================================================================
storage_idb_get:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 7th arg out_cap is at [rbp + 16]
// 6 pushes + ret = 56 -> sub 776 -> total 832 (16*52)
//   [rsp + 0   .. 639] : path_buf (640B)
//   [rsp + 640 .. 719] : key_hex  (80B)
//   [rsp + 720 .. 727] : rec_hdr  (8B)
//   [rsp + 728 .. 735] : key_ptr
//   [rsp + 736 .. 743] : key_len
//   [rsp + 744 .. 751] : out_buf
//   [rsp + 752 .. 759] : out_cap
    sub x28, x28, #776

    cbz x3, storage_idb_get.miss
    cmp w4, #0
    b.mi storage_idb_get.miss
    cbz x5, storage_idb_get.miss

    str x3, [x28, #728]
    mov w9, w4
    str x9, [x28, #736]
    str x5, [x28, #744]
    ldr w8, [x20, #16]
    str x8, [x28, #752]

// Build store dir into path_buf
    mov x3, x28
    call idb_build_store_dir
    cmp w8, #0
    b.mi storage_idb_get.miss
    mov x21, x8

// Hash key -> 32 hex chars
    ldr x0, [x28, #728]
    ldr x1, [x28, #736]
    add x2, x28, #640
    call storage_sha256_hex

// Append /<key_hash32>.kv
    mov w14, #47
    strb w14, [x28, x21]
    add x21, x21, #1
    strb wzr, [x28, x21]
    mov x0, x28
    mov x1, x21
    add x2, x28, #640
    mov w3, #32
    mov w4, #640
    call bytes_append
    mov x0, x28
    mov x1, x8
    adrp x2, str_ext_kv
    add x2, x2, :lo12:str_ext_kv
    mov w3, #640
    call cstr_append

// Open O_RDONLY
    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #0
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi storage_idb_get.miss
    mov x22, x8    // fd

// Read 8-byte header
    mov x0, x22
    add x1, x28, #720
    mov w2, #8    // mov edx, IDB_REC_HDR_SIZE
    mov w3, #0
    call storage_pread_all
    cmp x8, #8    // cmp rax, IDB_REC_HDR_SIZE
    b.ne storage_idb_get.miss_close

    ldr w23, [x28, #720]    // mov r14d, [rsp + 720 + IDB_REC_KLEN]
    ldr w24, [x28, #724]    // mov r15d, [rsp + 720 + IDB_REC_VLEN]
    ldr x8, [x28, #752]    // out_cap
    cmp x24, x8
    b.ls storage_idb_get.fit
    mov x24, x8
storage_idb_get.fit:
    cbz x24, storage_idb_get.val_zero
    mov x0, x22
    ldr x1, [x28, #744]
    mov x2, x24
    add x3, x23, #8    // lea rcx, [r14 + IDB_REC_HDR_SIZE]
    call storage_pread_all
    cmp x8, x24
    b.ne storage_idb_get.miss_close
storage_idb_get.val_zero:
// NUL-terminate if space remains
    ldr x8, [x28, #752]
    cmp x24, x8
    b.hs storage_idb_get.no_nul
    ldr x0, [x28, #744]
    strb wzr, [x0, x24]
storage_idb_get.no_nul:
    mov x0, x22
    call sys_close
    mov x8, x24
    b storage_idb_get.out

storage_idb_get.miss_close:
    mov x0, x22
    call sys_close
storage_idb_get.miss:
    mov x8, #-1
storage_idb_get.out:
    add x28, x28, #776
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// storage_idb_delete(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen) -> eax=0 ok
// ============================================================================
storage_idb_delete:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
// 3 pushes + ret = 32 -> sub 752 -> total 784 (16*49)
//   [rsp + 0   .. 639] : path_buf (640B)
//   [rsp + 640 .. 719] : key_hex  (80B)
//   [rsp + 720 .. 727] : key_ptr
//   [rsp + 728 .. 735] : key_len
    sub x28, x28, #752

    cbz x3, storage_idb_delete.fail
    cmp w4, #0
    b.mi storage_idb_delete.fail
    str x3, [x28, #720]
    mov w8, w4
    str x8, [x28, #728]

    mov x3, x28
    call idb_build_store_dir
    cmp w8, #0
    b.mi storage_idb_delete.fail
    mov x21, x8

    ldr x0, [x28, #720]
    ldr x1, [x28, #728]
    add x2, x28, #640
    call storage_sha256_hex

    mov w14, #47
    strb w14, [x28, x21]
    add x21, x21, #1
    strb wzr, [x28, x21]
    mov x0, x28
    mov x1, x21
    add x2, x28, #640
    mov w3, #32
    mov w4, #640
    call bytes_append
    mov x0, x28
    mov x1, x8
    adrp x2, str_ext_kv
    add x2, x2, :lo12:str_ext_kv
    mov w3, #640
    call cstr_append

    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #0
    call sys_unlinkat
    cbz x8, storage_idb_delete.ok
    cmn x8, #2    // cmp rax, ENOENT_NEG
    b.eq storage_idb_delete.ok
storage_idb_delete.fail:
    mov w8, #-1
    b storage_idb_delete.done
storage_idb_delete.ok:
    mov w8, #0
storage_idb_delete.done:
    add x28, x28, #752
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: is_raw_json_val(rdi=buf, rsi=len) -> eax = 1 if already JSON, 0 else
// ============================================================================
is_raw_json_val:
    cbz x1, is_raw_json_val.no
    ldrb w8, [x0]
    add x16, x0, x1
    ldrb w3, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #123
    b.ne is_raw_json_val.chk_arr
    and w14, w3, #0xff
    cmp w14, #125
    b.eq is_raw_json_val.yes
    b is_raw_json_val.no
is_raw_json_val.chk_arr:
    and w14, w8, #0xff
    cmp w14, #91
    b.ne is_raw_json_val.chk_str
    and w14, w3, #0xff
    cmp w14, #93
    b.eq is_raw_json_val.yes
    b is_raw_json_val.no
is_raw_json_val.chk_str:
    and w14, w8, #0xff
    cmp w14, #34
    b.ne is_raw_json_val.chk_lit
    cmp x1, #2
    b.lo is_raw_json_val.no
    and w14, w3, #0xff
    cmp w14, #34
    b.eq is_raw_json_val.yes
    b is_raw_json_val.no
is_raw_json_val.chk_lit:
    cmp x1, #4
    b.ne is_raw_json_val.chk_false
    ldr w14, [x0]
    movz w13, #0x7274
    movk w13, #0x6575, lsl #16
    cmp w14, w13
    b.eq is_raw_json_val.yes
    ldr w14, [x0]
    movz w13, #0x756e
    movk w13, #0x6c6c, lsl #16
    cmp w14, w13
    b.eq is_raw_json_val.yes
is_raw_json_val.chk_false:
    cmp x1, #5
    b.ne is_raw_json_val.chk_num
    ldr w14, [x0]
    movz w13, #0x6166
    movk w13, #0x736c, lsl #16
    cmp w14, w13
    b.ne is_raw_json_val.chk_num
    ldrb w14, [x0, #4]
    cmp w14, #101
    b.eq is_raw_json_val.yes
is_raw_json_val.chk_num:
    mov w2, #0
    and w14, w8, #0xff
    cmp w14, #45
    b.ne is_raw_json_val.num_d
    add x2, x2, #1
    cmp x2, x1
    b.hs is_raw_json_val.no
is_raw_json_val.num_d:
    mov w4, #0    // saw_digit
is_raw_json_val.num_loop:
    cmp x2, x1
    b.hs is_raw_json_val.num_done
    ldrb w8, [x0, x2]
    and w14, w8, #0xff
    cmp w14, #46
    b.eq is_raw_json_val.num_next
    sub w8, w8, #48
    cmp w8, #9
    b.hi is_raw_json_val.no
    mov w4, #1
is_raw_json_val.num_next:
    add x2, x2, #1
    b is_raw_json_val.num_loop
is_raw_json_val.num_done:
    cbnz w4, is_raw_json_val.yes
is_raw_json_val.no:
    mov w8, #0
    return
is_raw_json_val.yes:
    mov w8, #1
    return

// ============================================================================
// storage_idb_getall(edi=db_id, rsi=store, edx=slen, rcx=out_json_buf,
//                    r8d=out_cap) -> rax = JSON byte length
// Enumerates <data_dir>/idb/<db_hash>_<store_hash>/*.kv via getdents64 and
// formats a valid JSON array of all stored values.
// ============================================================================
storage_idb_getall:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 6 pushes + ret = 56 -> sub 13688 -> total 13744 (16*859)
//   [rsp + 0     .. 639  ] : store_dir  (640B)
//   [rsp + 640   .. 1279 ] : file_path  (640B)
//   [rsp + 1280  .. 5375 ] : dent_buf   (4096B)
//   [rsp + 5376  .. 13567] : val_buf    (8192B)
//   [rsp + 13568 .. 13575] : rec_hdr    (8B)
//   [rsp + 13576 .. 13583] : out_buf
//   [rsp + 13584 .. 13591] : out_cap
//   [rsp + 13592 .. 13599] : out_pos
//   [rsp + 13600 .. 13607] : item_count
//   [rsp + 13608 .. 13615] : dir_fd
//   [rsp + 13616 .. 13623] : store_dir_len
//   [rsp + 13624 .. 13631] : dent_nread
//   [rsp + 13632 .. 13639] : dent_off
//   [rsp + 13640 .. 13647] : val_ptr_dyn (0 if stack val_buf used)
//   [rsp + 13648 .. 13655] : val_cap_dyn
    sub x28, x28, #12288
    sub x28, x28, #1400

    cbz x3, storage_idb_getall.zero_ret
    cmp w4, #2
    b.lo storage_idb_getall.zero_ret

    str x3, [x28, #13576]    // out_buf
    mov w8, w4
    str x8, [x28, #13584]    // out_cap
    mov w14, #91
    strb w14, [x3]
    mov x14, #1    // out_pos = 1
    str x14, [x28, #13592]
    str xzr, [x28, #13600]    // item_count = 0

// Build store dir
    mov x3, x28
    call idb_build_store_dir
    cmp w8, #0
    b.mi storage_idb_getall.finish_empty
    str x8, [x28, #13616]

// Open directory with O_RDONLY | O_DIRECTORY
    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #16384    // mov edx, (O_RDONLY | O_DIRECTORY)
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi storage_idb_getall.finish_empty
    str x8, [x28, #13608]    // dir_fd

storage_idb_getall.dent_read_loop:
    ldr x0, [x28, #13608]
    add x1, x28, #1280
    mov w2, #4096
    call sys_getdents64
    cmp x8, #0
    b.le storage_idb_getall.dent_done
    str x8, [x28, #13624]    // dent_nread
    str xzr, [x28, #13632]    // dent_off = 0

storage_idb_getall.dent_entry_loop:
    ldr x19, [x28, #13632]
    ldr x15, [x28, #13624]
    cmp x19, x15
    b.hs storage_idb_getall.dent_read_loop

    add x21, x28, x19
    add x21, x21, #1280
    ldrh w8, [x21, #16]    // movzx eax, word [r12 + DIRENT_RECLEN]
    cbz w8, storage_idb_getall.dent_read_loop
    add x19, x19, x8
    str x19, [x28, #13632]    // advance dent_off for next iteration

// Check d_name ends with exact ".kv"
    add x22, x21, #19    // lea r13, [r12 + DIRENT_NAME]
    mov x0, x22
    call str_len
    cmp x8, #4
    b.lo storage_idb_getall.dent_entry_loop
    add x16, x22, x8
    ldrb w14, [x16, #-3]
    cmp w14, #46
    b.ne storage_idb_getall.dent_entry_loop
    add x16, x22, x8
    ldrb w14, [x16, #-2]
    cmp w14, #107
    b.ne storage_idb_getall.dent_entry_loop
    add x16, x22, x8
    ldrb w14, [x16, #-1]
    cmp w14, #118
    b.ne storage_idb_getall.dent_entry_loop

// Build file_path = <store_dir>/<d_name>
    ldr x23, [x28, #13616]
    add x0, x28, #640
    mov x1, x28
    mov x2, x23
    call mem_copy
    mov w14, #47
    add x16, x28, x23
    strb w14, [x16, #640]
    add x23, x23, #1
    add x16, x28, x23
    strb wzr, [x16, #640]
    add x0, x28, #640
    mov x1, x23
    mov x2, x22
    mov w3, #640
    call cstr_append

// Open .kv file
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #0
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi storage_idb_getall.dent_entry_loop
    mov x23, x8    // file fd

// Read 8-byte header
    mov x0, x23
    add x1, x28, #12288
    add x1, x1, #1280
    mov w2, #8    // mov edx, IDB_REC_HDR_SIZE
    mov w3, #0
    call storage_pread_all
    cmp x8, #8    // cmp rax, IDB_REC_HDR_SIZE
    b.ne storage_idb_getall.close_file_next

    ldr w19, [x28, #13568]    // mov ebx, [rsp + 13568 + IDB_REC_KLEN]
    ldr w24, [x28, #13572]    // mov r15d, [rsp + 13568 + IDB_REC_VLEN]

// Choose stack val_buf (<= 8192) or dynamic mmap buffer
    str xzr, [x28, #13640]
    str xzr, [x28, #13648]
    cmp x24, #8192
    b.ls storage_idb_getall.use_stack_val
    ldr x15, [x28, #13584]
    cmp x24, x15
    b.hi storage_idb_getall.close_file_next    // won't fit in out_cap anyway
    add x8, x24, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #13648]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, storage_idb_getall.close_file_next
    str x8, [x28, #13640]
    mov x21, x8
    b storage_idb_getall.read_val
storage_idb_getall.use_stack_val:
    add x21, x28, #4096
    add x21, x21, #1280

storage_idb_getall.read_val:
    cbz x24, storage_idb_getall.got_val
    mov x0, x23
    mov x1, x21
    mov x2, x24
    add x3, x19, #8    // lea rcx, [rbx + IDB_REC_HDR_SIZE]
    call storage_pread_all
    cmp x8, x24
    b.ne storage_idb_getall.free_close_next
storage_idb_getall.got_val:
    mov x0, x23
    call sys_close
    mov x23, #-1

// Append value to out_json_buf (reserve 1 byte for closing ']')
    mov x0, x21
    mov x1, x24
    call is_raw_json_val
    mov x19, x8    // 1=raw JSON, 0=needs quotes+escaping

    ldr x0, [x28, #13576]    // out_buf
    ldr x22, [x28, #13592]    // saved_pos (rollback point if out_cap reached)
    mov x3, x22    // cur_pos
    ldr x4, [x28, #13584]
    sub x4, x4, #1    // max_pos = out_cap - 1 (reserve ']')

// Comma separator if item_count > 0
    ldr x14, [x28, #13600]
    cbz x14, storage_idb_getall.no_comma
    cmp x3, x4
    b.hs storage_idb_getall.rollback_next
    mov w14, #44
    strb w14, [x0, x3]
    add x3, x3, #1
storage_idb_getall.no_comma:
    cbz w19, storage_idb_getall.emit_quoted

// Emit raw JSON value verbatim
    add x8, x3, x24
    cmp x8, x4
    b.hi storage_idb_getall.rollback_next
    mov w2, #0
storage_idb_getall.raw_cp:
    cmp x2, x24
    b.hs storage_idb_getall.item_ok
    ldrb w14, [x21, x2]
    bfi x8, x14, #0, #8
    strb w8, [x0, x3]
    add x3, x3, #1
    add x2, x2, #1
    b storage_idb_getall.raw_cp

storage_idb_getall.emit_quoted:
    cmp x3, x4
    b.hs storage_idb_getall.rollback_next
    mov w14, #34
    strb w14, [x0, x3]
    add x3, x3, #1
    mov w2, #0
storage_idb_getall.esc_loop:
    cmp x2, x24
    b.hs storage_idb_getall.esc_end
    ldrb w8, [x21, x2]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq storage_idb_getall.esc_bs
    and w14, w8, #0xff
    cmp w14, #92
    b.eq storage_idb_getall.esc_bs
    and w14, w8, #0xff
    cmp w14, #10
    b.eq storage_idb_getall.esc_nl
    and w14, w8, #0xff
    cmp w14, #13
    b.eq storage_idb_getall.esc_cr
    and w14, w8, #0xff
    cmp w14, #9
    b.eq storage_idb_getall.esc_tab
    and w14, w8, #0xff
    cmp w14, #32
    b.lo storage_idb_getall.esc_sp
    cmp x3, x4
    b.hs storage_idb_getall.rollback_next
    strb w8, [x0, x3]
    add x3, x3, #1
    b storage_idb_getall.esc_next
storage_idb_getall.esc_bs:
    add x5, x3, #2
    cmp x5, x4
    b.hi storage_idb_getall.rollback_next
    mov w14, #92
    strb w14, [x0, x3]
    add x16, x0, x3
    strb w8, [x16, #1]
    add x3, x3, #2
    b storage_idb_getall.esc_next
storage_idb_getall.esc_nl:
    add x5, x3, #2
    cmp x5, x4
    b.hi storage_idb_getall.rollback_next
    mov w14, #92
    strb w14, [x0, x3]
    mov w14, #110
    add x16, x0, x3
    strb w14, [x16, #1]
    add x3, x3, #2
    b storage_idb_getall.esc_next
storage_idb_getall.esc_cr:
    add x5, x3, #2
    cmp x5, x4
    b.hi storage_idb_getall.rollback_next
    mov w14, #92
    strb w14, [x0, x3]
    mov w14, #114
    add x16, x0, x3
    strb w14, [x16, #1]
    add x3, x3, #2
    b storage_idb_getall.esc_next
storage_idb_getall.esc_tab:
    add x5, x3, #2
    cmp x5, x4
    b.hi storage_idb_getall.rollback_next
    mov w14, #92
    strb w14, [x0, x3]
    mov w14, #116
    add x16, x0, x3
    strb w14, [x16, #1]
    add x3, x3, #2
    b storage_idb_getall.esc_next
storage_idb_getall.esc_sp:
    cmp x3, x4
    b.hs storage_idb_getall.rollback_next
    mov w14, #32
    strb w14, [x0, x3]
    add x3, x3, #1
storage_idb_getall.esc_next:
    add x2, x2, #1
    b storage_idb_getall.esc_loop
storage_idb_getall.esc_end:
    cmp x3, x4
    b.hs storage_idb_getall.rollback_next
    mov w14, #34
    strb w14, [x0, x3]
    add x3, x3, #1

storage_idb_getall.item_ok:
    str x3, [x28, #13592]
    ldr x14, [x28, #13600]
    add x14, x14, #1
    str x14, [x28, #13600]
    b storage_idb_getall.free_dyn_next

storage_idb_getall.rollback_next:
    str x22, [x28, #13592]
storage_idb_getall.free_dyn_next:
    ldr x0, [x28, #13640]
    cbz x0, storage_idb_getall.dent_entry_loop
    ldr x1, [x28, #13648]
    call mem_free_pages
    b storage_idb_getall.dent_entry_loop

storage_idb_getall.free_close_next:
    ldr x0, [x28, #13640]
    cbz x0, storage_idb_getall.close_file_next
    ldr x1, [x28, #13648]
    call mem_free_pages
storage_idb_getall.close_file_next:
    mov x0, x23
    call sys_close
    b storage_idb_getall.dent_entry_loop

storage_idb_getall.dent_done:
    ldr x0, [x28, #13608]
    call sys_close

storage_idb_getall.finish_empty:
    ldr x0, [x28, #13576]
    ldr x8, [x28, #13592]
    mov w14, #93
    strb w14, [x0, x8]
    add x8, x8, #1
    ldr x15, [x28, #13584]
    cmp x8, x15
    b.hs storage_idb_getall.out
    strb wzr, [x0, x8]
    b storage_idb_getall.out

storage_idb_getall.zero_ret:
    mov w8, #0
storage_idb_getall.out:
    add x28, x28, #12288
    add x28, x28, #1400
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
