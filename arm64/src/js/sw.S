// Translated from src/js/sw.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/js/sw.asm - Persistent ServiceWorker Lifecycle & CacheStorage API
// 100% Pure x86-64 NASM Assembly - Raw Linux syscalls via storage.asm (zero libc)
//
// Persists ServiceWorker registrations to:
//   <data_dir>/sw/<origin_hash>.sw
// Persists CacheStorage entries to:
//   <data_dir>/swcache/<url_hash>.dat
// All writes are atomic (.tmp + pwrite64 + fsync + renameat) and survive full
// process restarts for offline PWA reloads.

// ServiceWorker registration file header (20 bytes)

// CacheStorage entry file header (20 bytes)

.section .rodata, "a", %progbits
.balign 4
str_sub_sw:
    .ascii "/sw/"
    .byte 0
str_sub_swcache:
    .ascii "/swcache/"
    .byte 0
str_ext_sw:
    .ascii ".sw"
    .byte 0
str_ext_sw_tmp:
    .ascii ".sw.tmp"
    .byte 0
str_ext_dat:
    .ascii ".dat"
    .byte 0
str_ext_dat_tmp:
    .ascii ".dat.tmp"
    .byte 0

.section .text, "ax", %progbits
.balign 16

.global sw_register
.global sw_has_worker
.global sw_cache_put
.global sw_cache_match
.global sw_intercept_fetch

// ============================================================================
// Internal: sw_cstr_append(rdi=dst, rsi=pos, rdx=src_cstr, rcx=cap) -> rax=new_pos
// ============================================================================
sw_cstr_append:
    mov x8, x1
sw_cstr_append.loop:
    ldrb w4, [x2]
    cbz w4, sw_cstr_append.done
    add x5, x8, #1
    cmp x5, x3
    b.hs sw_cstr_append.done
    strb w4, [x0, x8]
    add x8, x8, #1
    add x2, x2, #1
    b sw_cstr_append.loop
sw_cstr_append.done:
    cmp x8, x3
    b.hs sw_cstr_append.ret
    strb wzr, [x0, x8]
sw_cstr_append.ret:
    return

// ============================================================================
// Internal: extract_origin_len(rdi=url_or_origin, esi=len) -> eax = canonical origin len
// Normalizes "http://127.0.0.1:8080/offline_pwa.html" -> "http://127.0.0.1:8080"
// while leaving "http://127.0.0.1:8080" unchanged.
// ============================================================================
extract_origin_len:
    mov w3, #0
// Look for "://"
extract_origin_len.find_scheme:
    add w8, w3, #3
    cmp w8, w1
    b.hi extract_origin_len.no_scheme
    ldrb w14, [x0, x3]
    cmp w14, #58
    b.ne extract_origin_len.next_s
    add x16, x0, x3
    ldrb w14, [x16, #1]
    cmp w14, #47
    b.ne extract_origin_len.next_s
    add x16, x0, x3
    ldrb w14, [x16, #2]
    cmp w14, #47
    b.ne extract_origin_len.next_s
    add w3, w3, #3
// Scan host[:port] until '/', '?', '#', or end
extract_origin_len.host_scan:
    cmp w3, w1
    b.hs extract_origin_len.ret_ecx
    ldrb w14, [x0, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #47
    b.eq extract_origin_len.ret_ecx
    and w14, w8, #0xff
    cmp w14, #63
    b.eq extract_origin_len.ret_ecx
    and w14, w8, #0xff
    cmp w14, #35
    b.eq extract_origin_len.ret_ecx
    add w3, w3, #1
    b extract_origin_len.host_scan
extract_origin_len.next_s:
    add w3, w3, #1
    b extract_origin_len.find_scheme
extract_origin_len.no_scheme:
    mov w3, w1
extract_origin_len.strip_trail:
    cmp w3, #1
    b.ls extract_origin_len.ret_ecx
    add x16, x0, x3
    ldrb w14, [x16, #-1]
    cmp w14, #47
    b.ne extract_origin_len.ret_ecx
    sub w3, w3, #1
    b extract_origin_len.strip_trail
extract_origin_len.ret_ecx:
    mov w8, w3
    return

// ============================================================================
// Internal: extract_path_slice(rdi=url, esi=ulen) -> rax=path_ptr (0 if none), edx=path_len
// For "http://host:port/a/b", returns ptr to "/a/b" and its length.
// ============================================================================
extract_path_slice:
    mov w3, #0
extract_path_slice.find_s:
    add w8, w3, #3
    cmp w8, w1
    b.hi extract_path_slice.none
    ldrb w14, [x0, x3]
    cmp w14, #58
    b.ne extract_path_slice.ns
    add x16, x0, x3
    ldrb w14, [x16, #1]
    cmp w14, #47
    b.ne extract_path_slice.ns
    add x16, x0, x3
    ldrb w14, [x16, #2]
    cmp w14, #47
    b.ne extract_path_slice.ns
    add w3, w3, #3
extract_path_slice.scan_slash:
    cmp w3, w1
    b.hs extract_path_slice.none
    ldrb w14, [x0, x3]
    cmp w14, #47
    b.eq extract_path_slice.found
    add w3, w3, #1
    b extract_path_slice.scan_slash
extract_path_slice.ns:
    add w3, w3, #1
    b extract_path_slice.find_s
extract_path_slice.found:
    add x8, x0, x3
    mov w2, w1
    sub w2, w2, w3
    return
extract_path_slice.none:
    mov w8, #0
    mov w2, #0
    return

// ============================================================================
// Internal: build_sw_paths(rdi=data, esi=len, rdx=subdir_cstr,
//                          rcx=ext_cstr, r8=tmp_ext_cstr,
//                          r9=final_buf, [rsp+8]=tmp_buf)
// ============================================================================
build_sw_paths:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 6 pushes + ret = 56 -> sub 120 -> total 176 (16*11)
// [rsp + 0 .. 79]  : hex65
// [rsp + 80 .. 87] : subdir_cstr
// [rsp + 88 .. 95] : ext_cstr
// [rsp + 96 .. 103]: tmp_ext_cstr
// [rsp + 104..111] : tmp_buf
    sub x28, x28, #120

    str x2, [x28, #80]
    str x3, [x28, #88]
    str x4, [x28, #96]
    mov x19, x5    // final_buf
    ldr x8, [x20, #16]    // tmp_buf (may be 0)
    str x8, [x28, #104]

    mov w1, w1
    mov x2, x28    // hex65
    call storage_sha256_hex

    call storage_get_dir    // rax=dir_ptr
    mov x21, x8

    mov x0, x19
    mov w1, #0
    mov x2, x21
    mov w3, #640
    call sw_cstr_append

    mov x0, x19
    mov x1, x8
    ldr x2, [x28, #80]    // "/sw/" or "/swcache/"
    mov w3, #640
    call sw_cstr_append

    mov x0, x19
    mov x1, x8
    mov x2, x28    // 64 hex chars
    mov w3, #640
    call sw_cstr_append
    mov x22, x8    // prefix len up to end of hex

    mov x0, x19
    mov x1, x22
    ldr x2, [x28, #88]    // ".sw" or ".dat"
    mov w3, #640
    call sw_cstr_append

    ldr x23, [x28, #104]    // tmp_buf
    cbz x23, build_sw_paths.done
    mov x0, x23
    mov x1, x19
    mov x2, x22
    call mem_copy
    strb wzr, [x23, x22]
    mov x0, x23
    mov x1, x22
    ldr x2, [x28, #96]    // ".sw.tmp" or ".dat.tmp"
    mov w3, #640
    call sw_cstr_append
build_sw_paths.done:
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// sw_register(rdi=origin_ptr, esi=origin_len, rdx=script_url, ecx=script_len) -> eax = 0 ok
// Persists ServiceWorker registration to <data_dir>/sw/<origin_hash>.sw atomically.
// ============================================================================
sw_register:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 6 pushes + ret = 56 -> sub 1352 -> total 1408 (16*88)
//   [rsp + 0    .. 639 ] : final_path (640B)
//   [rsp + 640  .. 1279] : tmp_path   (640B)
//   [rsp + 1280 .. 1311] : hdr        (32B, 20B used)
//   [rsp + 1312 .. 1319] : script_ptr
//   [rsp + 1320 .. 1327] : script_len
    sub x28, x28, #1352

    mov x19, x0    // origin_ptr
    mov w21, w1    // origin_len
    str x2, [x28, #1312]    // script_ptr
    mov w8, w3
    str x8, [x28, #1320]    // script_len

    call storage_is_enabled
    cbz w8, sw_register.fail
    cbz x19, sw_register.fail
    cmp w21, #0
    b.le sw_register.fail

// Normalize origin
    mov x0, x19
    mov w1, w21
    call extract_origin_len
    mov w21, w8
    cmp w21, #0
    b.le sw_register.fail

// Build <dir>/sw/<origin_hash>.sw and .sw.tmp
    add x8, x28, #640    // tmp_buf
    sub x28, x28, #16    // maintain 16B alignment + 7th arg
    str x8, [x28]
    mov x0, x19
    mov w1, w21
    adrp x2, str_sub_sw
    add x2, x2, :lo12:str_sub_sw
    adrp x3, str_ext_sw
    add x3, x3, :lo12:str_ext_sw
    adrp x4, str_ext_sw_tmp
    add x4, x4, :lo12:str_ext_sw_tmp
    add x5, x28, #16    // final_path
    call build_sw_paths
    add x28, x28, #16

// Build header
    call sys_now_unix_sec
    movz w14, #0x5341    // mov dword [rsp + 1280 + SWREG_MAGIC], SWREG_MAGIC_VAL
    movk w14, #0x5257, lsl #16
    str w14, [x28, #1280]
    str w21, [x28, #1284]    // mov [rsp + 1280 + SWREG_ORIGIN_LEN], r12d
    ldr x23, [x28, #1320]
    ldr x14, [x28, #1312]
    cbnz x14, sw_register.s_ok
    mov w23, #0
sw_register.s_ok:
    str w23, [x28, #1288]    // mov [rsp + 1280 + SWREG_SCRIPT_LEN], r14d
    add x16, x28, #1292    // mov [rsp + 1280 + SWREG_TS_UNIX], rax
    str x8, [x16]

// Open tmp file
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #577    // mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov w3, #420    // mov ecx, FILE_MODE
    call sys_openat
    cmp x8, #0
    b.mi sw_register.fail
    mov x22, x8    // fd

// Write 20B header
    mov x0, x22
    add x1, x28, #1280
    mov w2, #20    // mov edx, SWREG_HDR_SIZE
    mov w3, #0
    call storage_pwrite_all
    cmp x8, #20    // cmp rax, SWREG_HDR_SIZE
    b.ne sw_register.fail_close

// Write origin bytes
    mov x0, x22
    mov x1, x19
    mov w2, w21
    mov w3, #20    // mov ecx, SWREG_HDR_SIZE
    call storage_pwrite_all
    cmp w8, w21
    b.ne sw_register.fail_close

// Write script_url bytes
    cbz x23, sw_register.skip_script
    mov x0, x22
    ldr x1, [x28, #1312]
    mov x2, x23
    add x3, x21, #20    // lea rcx, [r12 + SWREG_HDR_SIZE]
    call storage_pwrite_all
    cmp x8, x23
    b.ne sw_register.fail_close
sw_register.skip_script:

// fsync + close + atomic renameat
    mov x0, x22
    call sys_fsync
    cmp x8, #0
    b.mi sw_register.fail_close
    mov x0, x22
    call sys_close

    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #-100    // mov edx, AT_FDCWD
    mov x3, x28
    call sys_renameat
    cmp x8, #0
    b.mi sw_register.fail_unlink

    mov w8, #0
    b sw_register.out

sw_register.fail_close:
    mov x0, x22
    call sys_close
sw_register.fail_unlink:
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #0
    call sys_unlinkat
sw_register.fail:
    mov w8, #-1
sw_register.out:
    add x28, x28, #1352
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// sw_has_worker(rdi=origin_ptr, esi=origin_len) -> eax = 1 yes, 0 no
// Checks persistent registration file on disk so it survives process restarts.
// ============================================================================
sw_has_worker:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
// 4 pushes + ret = 40 -> sub 664 -> total 704 (16*44)
//   [rsp + 0   .. 639] : path_buf (640B)
//   [rsp + 640 .. 647] : magic_buf (8B)
    sub x28, x28, #664

    mov x19, x0
    mov w21, w1
    call storage_is_enabled
    cbz w8, sw_has_worker.no
    cbz x19, sw_has_worker.no
    cmp w21, #0
    b.le sw_has_worker.no

    mov x0, x19
    mov w1, w21
    call extract_origin_len
    mov w21, w8
    cmp w21, #0
    b.le sw_has_worker.no

    sub x28, x28, #16
    str xzr, [x28]    // tmp_buf = NULL
    mov x0, x19
    mov w1, w21
    adrp x2, str_sub_sw
    add x2, x2, :lo12:str_sub_sw
    adrp x3, str_ext_sw
    add x3, x3, :lo12:str_ext_sw
    mov w4, #0
    add x5, x28, #16    // path_buf
    call build_sw_paths
    add x28, x28, #16

    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi sw_has_worker.no
    mov x22, x8

    mov x0, x22
    add x1, x28, #640
    mov w2, #4
    mov w3, #0
    call storage_pread_all
    mov x21, x8

    mov x0, x22
    call sys_close

    cmp x21, #4
    b.ne sw_has_worker.no
    ldr w14, [x28, #640]    // cmp dword [rsp + 640], SWREG_MAGIC_VAL
    movz w13, #0x5341
    movk w13, #0x5257, lsl #16
    cmp w14, w13
    b.ne sw_has_worker.no
    mov w8, #1
    b sw_has_worker.out
sw_has_worker.no:
    mov w8, #0
sw_has_worker.out:
    add x28, x28, #664
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// sw_cache_put(rdi=cache_name, esi=clen, rdx=url, ecx=ulen,
//              r8=body, r9=blen) -> eax = 0 ok, -1 err
// Persists response body to <data_dir>/swcache/<url_hash>.dat atomically.
// ============================================================================
sw_cache_put:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 6 pushes + ret = 56 -> sub 1368 -> total 1424 (16*89)
//   [rsp + 0    .. 639 ] : final_path (640B)
//   [rsp + 640  .. 1279] : tmp_path   (640B)
//   [rsp + 1280 .. 1311] : hdr        (32B, 20B used)
//   [rsp + 1312 .. 1319] : cache_name
//   [rsp + 1320 .. 1327] : clen
//   [rsp + 1328 .. 1335] : url
//   [rsp + 1336 .. 1343] : ulen
//   [rsp + 1344 .. 1351] : body
//   [rsp + 1352 .. 1359] : blen
    sub x28, x28, #1368

    str x0, [x28, #1312]
    mov w8, w1
    cbnz x0, sw_cache_put.c_ok
    mov w8, #0
sw_cache_put.c_ok:
    str x8, [x28, #1320]
    str x2, [x28, #1328]
    mov w8, w3
    str x8, [x28, #1336]
    str x4, [x28, #1344]
    cbnz x4, sw_cache_put.b_ok
    mov w5, #0
sw_cache_put.b_ok:
    str x5, [x28, #1352]

    call storage_is_enabled
    cbz w8, sw_cache_put.fail
    ldr x14, [x28, #1328]
    cbz x14, sw_cache_put.fail
    ldr x14, [x28, #1336]
    cmp x14, #0
    b.le sw_cache_put.fail

// Build <dir>/swcache/<url_hash>.dat and .dat.tmp
    add x8, x28, #640
    sub x28, x28, #16
    str x8, [x28]
    ldr x0, [x28, #1344]    // url
    ldr w1, [x28, #1352]    // ulen
    adrp x2, str_sub_swcache
    add x2, x2, :lo12:str_sub_swcache
    adrp x3, str_ext_dat
    add x3, x3, :lo12:str_ext_dat
    adrp x4, str_ext_dat_tmp
    add x4, x4, :lo12:str_ext_dat_tmp
    add x5, x28, #16    // final_path
    call build_sw_paths
    add x28, x28, #16

// Build 20-byte header
    movz w14, #0x5341    // mov dword [rsp + 1280 + SWCACHE_MAGIC], SWCACHE_MAGIC_VAL
    movk w14, #0x4357, lsl #16
    str w14, [x28, #1280]
    ldr w8, [x28, #1320]
    str w8, [x28, #1284]    // mov [rsp + 1280 + SWCACHE_CNAME_LEN], eax
    ldr w8, [x28, #1336]
    str w8, [x28, #1288]    // mov [rsp + 1280 + SWCACHE_URL_LEN], eax
    ldr x8, [x28, #1352]
    add x16, x28, #1292    // mov [rsp + 1280 + SWCACHE_BODY_LEN], rax
    str x8, [x16]

// Open tmp file
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #577    // mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov w3, #420    // mov ecx, FILE_MODE
    call sys_openat
    cmp x8, #0
    b.mi sw_cache_put.fail
    mov x22, x8    // fd
    mov w23, #0    // offset

// Write 20B header
    mov x0, x22
    add x1, x28, #1280
    mov w2, #20    // mov edx, SWCACHE_HDR_SIZE
    mov w3, #0
    call storage_pwrite_all
    cmp x8, #20    // cmp rax, SWCACHE_HDR_SIZE
    b.ne sw_cache_put.fail_close
    add x23, x23, #20    // add r14, SWCACHE_HDR_SIZE

// Write cache_name
    ldr x24, [x28, #1320]
    cbz x24, sw_cache_put.skip_cname
    mov x0, x22
    ldr x1, [x28, #1312]
    mov x2, x24
    mov x3, x23
    call storage_pwrite_all
    cmp x8, x24
    b.ne sw_cache_put.fail_close
    add x23, x23, x24
sw_cache_put.skip_cname:

// Write url
    ldr x24, [x28, #1336]
    mov x0, x22
    ldr x1, [x28, #1328]
    mov x2, x24
    mov x3, x23
    call storage_pwrite_all
    cmp x8, x24
    b.ne sw_cache_put.fail_close
    add x23, x23, x24

// Write body
    ldr x24, [x28, #1352]
    cbz x24, sw_cache_put.skip_body
    mov x0, x22
    ldr x1, [x28, #1344]
    mov x2, x24
    mov x3, x23
    call storage_pwrite_all
    cmp x8, x24
    b.ne sw_cache_put.fail_close
sw_cache_put.skip_body:

// fsync + close + atomic renameat
    mov x0, x22
    call sys_fsync
    cmp x8, #0
    b.mi sw_cache_put.fail_close
    mov x0, x22
    call sys_close

    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #-100    // mov edx, AT_FDCWD
    mov x3, x28
    call sys_renameat
    cmp x8, #0
    b.mi sw_cache_put.fail_unlink

    mov w8, #0
    b sw_cache_put.out

sw_cache_put.fail_close:
    mov x0, x22
    call sys_close
sw_cache_put.fail_unlink:
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x28, #640
    mov w2, #0
    call sys_unlinkat
sw_cache_put.fail:
    mov w8, #-1
sw_cache_put.out:
    add x28, x28, #1368
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: sw_cache_match_exact(rdi=url, esi=ulen, rdx=out_ptr_ptr,
//                                rcx=out_len_ptr, r8=out_cap_ptr) -> eax=1 hit, 0 miss
// ============================================================================
sw_cache_match_exact:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 6 pushes + ret = 56 -> sub 728 -> total 784 (16*49)
//   [rsp + 0   .. 639] : path_buf (640B)
//   [rsp + 640 .. 671] : hdr      (32B, 20B used)
//   [rsp + 672 .. 679] : out_ptr_ptr
//   [rsp + 680 .. 687] : out_len_ptr
//   [rsp + 688 .. 695] : out_cap_ptr
//   [rsp + 696 .. 703] : body_ptr
//   [rsp + 704 .. 711] : body_cap
    sub x28, x28, #728

    str x2, [x28, #672]
    str x3, [x28, #680]
    str x4, [x28, #688]

    sub x28, x28, #16
    str xzr, [x28]
    adrp x2, str_sub_swcache
    add x2, x2, :lo12:str_sub_swcache
    adrp x3, str_ext_dat
    add x3, x3, :lo12:str_ext_dat
    mov w4, #0
    add x5, x28, #16    // path_buf
    call build_sw_paths
    add x28, x28, #16

    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x28
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi sw_cache_match_exact.miss
    mov x22, x8    // fd

    mov x0, x22
    add x1, x28, #640
    mov w2, #20    // mov edx, SWCACHE_HDR_SIZE
    mov w3, #0
    call storage_pread_all
    cmp x8, #20    // cmp rax, SWCACHE_HDR_SIZE
    b.ne sw_cache_match_exact.miss_close

    ldr w14, [x28, #640]    // cmp dword [rsp + 640 + SWCACHE_MAGIC], SWCACHE_MAGIC_VAL
    movz w13, #0x5341
    movk w13, #0x4357, lsl #16
    cmp w14, w13
    b.ne sw_cache_match_exact.miss_close

    ldr w23, [x28, #644]    // mov r14d, [rsp + 640 + SWCACHE_CNAME_LEN]
    cmp w23, #4096
    b.hi sw_cache_match_exact.miss_close
    ldr w24, [x28, #648]    // mov r15d, [rsp + 640 + SWCACHE_URL_LEN]
    cmp w24, #4096
    b.hi sw_cache_match_exact.miss_close
    add x16, x28, #652    // mov rbx, [rsp + 640 + SWCACHE_BODY_LEN]
    ldr x19, [x16]
    mov x13, #0x8000000    // cmp rbx, SWCACHE_MAX_BODY
    cmp x19, x13
    b.hi sw_cache_match_exact.miss_close

// Allocate page-rounded buffer (+1 for NUL)
    add x8, x19, #4096
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #704]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, sw_cache_match_exact.miss_close
    str x8, [x28, #696]

    cbz x19, sw_cache_match_exact.body_ok
    mov x0, x22
    mov x1, x8
    mov x2, x19
    mov w3, #20    // mov ecx, SWCACHE_HDR_SIZE
    add x3, x3, x23
    add x3, x3, x24
    call storage_pread_all
    cmp x8, x19
    b.ne sw_cache_match_exact.miss_free
sw_cache_match_exact.body_ok:
    ldr x0, [x28, #696]
    strb wzr, [x0, x19]

    mov x0, x22
    call sys_close

// Write out parameters
    ldr x8, [x28, #680]    // out_len_ptr
    cbz x8, sw_cache_match_exact.skip_len
    str x19, [x8]
sw_cache_match_exact.skip_len:
    ldr x8, [x28, #688]    // out_cap_ptr
    cbz x8, sw_cache_match_exact.skip_cap
    ldr x3, [x28, #704]
    str x3, [x8]
sw_cache_match_exact.skip_cap:
    ldr x8, [x28, #672]    // out_ptr_ptr
    cbz x8, sw_cache_match_exact.free_no_ptr
    ldr x3, [x28, #696]
    str x3, [x8]
    mov w8, #1
    b sw_cache_match_exact.out

sw_cache_match_exact.free_no_ptr:
    ldr x0, [x28, #696]
    ldr x1, [x28, #704]
    call mem_free_pages
    mov w8, #1
    b sw_cache_match_exact.out

sw_cache_match_exact.miss_free:
    ldr x0, [x28, #696]
    ldr x1, [x28, #704]
    call mem_free_pages
sw_cache_match_exact.miss_close:
    mov x0, x22
    call sys_close
sw_cache_match_exact.miss:
    mov w8, #0
sw_cache_match_exact.out:
    add x28, x28, #728
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// sw_cache_match(rdi=url, esi=ulen, rdx=out_ptr_ptr, rcx=out_len_ptr,
//                r8=out_cap_ptr) -> eax = 1 hit, 0 miss
// Checks exact URL hash first, then falls back to relative path slice if full URL.
// ============================================================================
sw_cache_match:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 5 pushes + ret = 48 (16-byte aligned!)
    mov x19, x0    // url
    mov w21, w1    // ulen
    mov x22, x2    // out_ptr_ptr
    mov x23, x3    // out_len_ptr
    mov x24, x4    // out_cap_ptr

    call storage_is_enabled
    cbz w8, sw_cache_match.miss
    cbz x19, sw_cache_match.miss
    cmp w21, #0
    b.le sw_cache_match.miss

// 1. Exact URL match
    mov x0, x19
    mov w1, w21
    mov x2, x22
    mov x3, x23
    mov x4, x24
    call sw_cache_match_exact
    cbnz w8, sw_cache_match.done

// 2. Fallback to path slice (e.g. "/offline_pwa.html") for full URLs
    mov x0, x19
    mov w1, w21
    call extract_path_slice
    cbz x8, sw_cache_match.miss
    cmp w2, #0
    b.le sw_cache_match.miss

    mov x0, x8
    mov w1, w2
    mov x2, x22
    mov x3, x23
    mov x4, x24
    call sw_cache_match_exact
    b sw_cache_match.done

sw_cache_match.miss:
    mov w8, #0
sw_cache_match.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// sw_intercept_fetch(rdi=url_ptr, esi=url_len, rdx=resp_ptr) -> eax
//   1 = served from ServiceWorker CacheStorage (RESP_STATUS=200, RESP_FROM_CACHE=1)
//   0 = miss (no SW registered for origin or URL not cached)
// ============================================================================
sw_intercept_fetch:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// 6 pushes + ret = 56 -> sub 40 -> total 96 (16*6)
//   [rsp + 0  .. 7 ] : body_ptr
//   [rsp + 8  .. 15] : body_len
//   [rsp + 16 .. 23] : body_cap
    sub x28, x28, #40

    mov x19, x0    // url_ptr
    mov w21, w1    // url_len
    mov x22, x2    // resp_ptr

    call storage_is_enabled
    cbz w8, sw_intercept_fetch.miss
    cbz x19, sw_intercept_fetch.miss
    cmp w21, #0
    b.le sw_intercept_fetch.miss

// Check if origin has a registered ServiceWorker
    mov x0, x19
    mov w1, w21
    call sw_has_worker
    cbz w8, sw_intercept_fetch.miss

// Match URL in persistent CacheStorage
    mov x0, x19
    mov w1, w21
    mov x2, x28    // &body_ptr
    add x3, x28, #8    // &body_len
    add x4, x28, #16    // &body_cap
    call sw_cache_match
    cbz w8, sw_intercept_fetch.miss

// Populate HttpResponse struct
    cbz x22, sw_intercept_fetch.free_no_resp

    mov x0, x22
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero

    mov w14, #200    // mov dword [r13 + RESP_STATUS], 200
    str w14, [x22]
    ldr x8, [x28]
    str x8, [x22, #8]    // mov [r13 + RESP_BODY_PTR], rax
    ldr x8, [x28, #8]
    str x8, [x22, #16]    // mov [r13 + RESP_BODY_LEN], rax
    ldr x8, [x28, #16]
    str x8, [x22, #24]    // mov [r13 + RESP_BODY_CAP], rax
    mov w14, #1    // mov dword [r13 + RESP_FROM_CACHE], 1
    str w14, [x22, #1316]

// Copy final URL
    mov w3, w21
    cmp w3, #1023    // cmp ecx, (URL_MAX_LEN - 1)
    b.ls sw_intercept_fetch.u_ok
    mov w3, #1023    // mov ecx, (URL_MAX_LEN - 1)
sw_intercept_fetch.u_ok:
    str w3, [x22, #40]    // mov [r13 + RESP_FINAL_URL_LEN], ecx
    add x0, x22, #48    // lea rdi, [r13 + RESP_FINAL_URL]
    mov x1, x19
    mov w2, w3
    call mem_copy
    ldr w3, [x22, #40]    // mov ecx, [r13 + RESP_FINAL_URL_LEN]
    add x16, x22, x3    // mov byte [r13 + RESP_FINAL_URL + rcx], 0
    strb wzr, [x16, #48]

// Infer Content-Type
    mov x0, x19
    mov w1, w21
    ldr x2, [x28]
    ldr x3, [x28, #8]
    add x4, x22, #1072    // lea r8, [r13 + RESP_CTYPE]
    mov w5, #128    // mov r9d, CTYPE_MAX_LEN
    call storage_infer_ctype
    str w8, [x22, #44]    // mov [r13 + RESP_CTYPE_LEN], eax

    mov w8, #1
    b sw_intercept_fetch.out

sw_intercept_fetch.free_no_resp:
    ldr x0, [x28]
    ldr x1, [x28, #16]
    call mem_free_pages
    mov w8, #1
    b sw_intercept_fetch.out

sw_intercept_fetch.miss:
    mov w8, #0
sw_intercept_fetch.out:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
