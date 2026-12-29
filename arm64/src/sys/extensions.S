// Translated from src/sys/extensions.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/sys/extensions.asm - Chrome Manifest V3 Extension Engine
// 100% Pure x86-64 NASM Assembly - Raw Linux syscalls only (zero libc)
//
// Implements:
//   - Unpacked Manifest V3 loader (manifest.json + static rules.json + cached CSS/JS)
//   - Ultra-fast declarativeNetRequest (DNR) engine (up to 512 priority-ordered rules)
//   - Content script URL pattern matcher (CSS & JS payload iteration)
//   - chrome.storage.local in-memory KV store (up to 64 keys)

// ============================================================================
// Limits & Struct Offsets
// ============================================================================

// ExtInfo struct (64 bytes, shift 6)

// ContentScript struct (320 bytes)

// DnrRule struct (64 bytes, shift 6)

// DNR action codes

// DNR filter precomputed flags

// KV store entry (1160 bytes)

// JsonCtx (16 bytes)

// ============================================================================
// Read-only strings
// ============================================================================
.section .rodata, "a", %progbits
.balign 4
s_manifest_json:
    .ascii "manifest.json"
    .byte 0
s_k_manifest_version:
    .ascii "manifest_version"
s_k_name:
    .ascii "name"
s_k_version:
    .ascii "version"
s_k_permissions:
    .ascii "permissions"
s_k_content_scripts:
    .ascii "content_scripts"
s_k_dnr:
    .ascii "declarative_net_request"
s_k_rule_resources:
    .ascii "rule_resources"
s_k_matches:
    .ascii "matches"
s_k_css:
    .ascii "css"
s_k_js:
    .ascii "js"
s_k_run_at:
    .ascii "run_at"
s_k_path:
    .ascii "path"
s_k_enabled:
    .ascii "enabled"
s_k_id:
    .ascii "id"
s_k_priority:
    .ascii "priority"
s_k_action:
    .ascii "action"
s_k_condition:
    .ascii "condition"
s_k_type:
    .ascii "type"
s_k_redirect:
    .ascii "redirect"
s_k_url:
    .ascii "url"
s_k_req_headers:
    .ascii "requestHeaders"
s_k_header:
    .ascii "header"
s_k_operation:
    .ascii "operation"
s_k_value:
    .ascii "value"
s_k_url_filter:
    .ascii "urlFilter"
s_k_res_types:
    .ascii "resourceTypes"

s_v_dnr_perm:
    .ascii "declarativeNetRequest"
s_v_storage_perm:
    .ascii "storage"
s_v_activetab_perm:
    .ascii "activeTab"
s_v_scripting_perm:
    .ascii "scripting"
s_v_doc_start:
    .ascii "document_start"
s_v_doc_end:
    .ascii "document_end"
s_v_doc_idle:
    .ascii "document_idle"
s_v_block:
    .ascii "block"
s_v_allow:
    .ascii "allow"
s_v_modify_headers:
    .ascii "modifyHeaders"
s_v_set:
    .ascii "set"
s_v_remove:
    .ascii "remove"
s_v_main_frame:
    .ascii "main_frame"
s_v_sub_frame:
    .ascii "sub_frame"
s_v_stylesheet:
    .ascii "stylesheet"
s_v_script:
    .ascii "script"
s_v_image:
    .ascii "image"
s_v_xhr:
    .ascii "xmlhttprequest"
s_v_other:
    .ascii "other"
s_v_all_urls:
    .ascii "<all_urls>"
s_v_http:
    .ascii "http"
s_v_https:
    .ascii "https"
s_v_slash:
    .byte 0x2f

// ============================================================================
// BSS State (zero bytes on disk in ELF)
// ============================================================================
.section .bss, "aw", %nobits
.balign 8
.balign 8
g_ext_arena:
    .skip 24
g_ext_count:
    .skip 4
g_cs_count:
    .skip 4
g_dnr_count:
    .skip 4
g_ext_blocked_count:
    .skip 4
g_kv_count:
    .skip 4
g_last_mod_rule:
    .skip 4

.balign 8
g_exts:
    .skip 512
.balign 8
g_cs:
    .skip 10240
.balign 8
g_dnr_rules:
    .skip 32768
.balign 8
g_kv_store:
    .skip 74240

// ============================================================================
// Code
// ============================================================================
.section .text, "ax", %progbits
.balign 16

.global ext_init
.global ext_load_dir
.global ext_get_loaded_count
.global ext_get_blocked_count
.global ext_reset_page_stats
.global ext_get_ext_name
.global ext_check_request
.global ext_match_content_css
.global ext_match_content_js
.global ext_storage_set
.global ext_storage_get

// ============================================================================
// ext_init() -> void
// Resets extension table, content scripts, DNR rules, stats, and KV store.
// ============================================================================
ext_init:
    str x19, [x28, #-8]!
    adrp x16, g_ext_count
    str wzr, [x16, :lo12:g_ext_count]
    adrp x16, g_cs_count
    str wzr, [x16, :lo12:g_cs_count]
    adrp x16, g_dnr_count
    str wzr, [x16, :lo12:g_dnr_count]
    adrp x16, g_ext_blocked_count
    str wzr, [x16, :lo12:g_ext_blocked_count]
    adrp x16, g_kv_count
    str wzr, [x16, :lo12:g_kv_count]
    mov w14, #-1
    adrp x16, g_last_mod_rule
    str w14, [x16, :lo12:g_last_mod_rule]

// Zero extension & rule metadata tables
    adrp x0, g_exts
    add x0, x0, :lo12:g_exts
    mov w1, #512    // mov esi, (EXT_MAX * EXT_SIZE)
    call mem_zero

// Initialize or reset mmap arena
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    // cmp qword [rdi + ARENA_BASE], 0
    ldr x14, [x0]
    cbnz x14, ext_init.reset_arena
    mov w1, #0x200000    // mov esi, EXT_ARENA_CAP
    call arena_init
    b ext_init.done
ext_init.reset_arena:
    call arena_reset
ext_init.done:
    ldr x19, [x28], #8
    return

// ============================================================================
// ext_get_loaded_count() -> eax
// ============================================================================
ext_get_loaded_count:
    adrp x16, g_ext_count
    ldr w8, [x16, :lo12:g_ext_count]
    return

// ============================================================================
// ext_get_blocked_count() -> eax
// ============================================================================
ext_get_blocked_count:
    adrp x16, g_ext_blocked_count
    ldr w8, [x16, :lo12:g_ext_blocked_count]
    return

// ============================================================================
// ext_reset_page_stats() -> void
// ============================================================================
ext_reset_page_stats:
    adrp x16, g_ext_blocked_count
    str wzr, [x16, :lo12:g_ext_blocked_count]
    return

// ============================================================================
// ext_get_ext_name(edi=idx, rsi=out_ptr_ptr, rdx=out_len_ptr) -> eax (1 ok, 0 err)
// ============================================================================
ext_get_ext_name:
    cmp w0, #0
    b.mi ext_get_ext_name.invalid
    adrp x16, g_ext_count
    ldr w15, [x16, :lo12:g_ext_count]
    cmp w0, w15
    b.hs ext_get_ext_name.invalid
    mov w8, w0
    lsl w8, w8, #6    // * EXT_SIZE (64)
    adrp x3, g_exts
    add x3, x3, :lo12:g_exts
    add x3, x3, x8
    cbz x1, ext_get_ext_name.skip_ptr
    ldr x8, [x3]    // mov rax, [rcx + EXT_NAME_PTR]
    str x8, [x1]
ext_get_ext_name.skip_ptr:
    cbz x2, ext_get_ext_name.skip_len
    ldr w8, [x3, #8]    // mov eax, [rcx + EXT_NAME_LEN]
    str x8, [x2]    // zero-extended qword
ext_get_ext_name.skip_len:
    mov w8, #1
    return
ext_get_ext_name.invalid:
    mov w8, #0
    return

// ============================================================================
// ext_storage_set(rdi=key_ptr, esi=key_len, rdx=val_ptr, ecx=val_len) -> eax
// Returns 0 on success, -1 if full or invalid.
// ============================================================================
ext_storage_set:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    cbz x0, ext_storage_set.err
    cmp w1, #0
    b.le ext_storage_set.err
    cmp w1, #127    // cmp esi, KV_KEY_CAP - 1
    b.hi ext_storage_set.err
    cmp w3, #0
    b.mi ext_storage_set.err
    cmp w3, #1023    // cmp ecx, KV_VAL_CAP - 1
    b.ls ext_storage_set.vlen_ok
    mov w3, #1023    // mov ecx, KV_VAL_CAP - 1
ext_storage_set.vlen_ok:
    mov x21, x0    // key_ptr
    mov w22, w1    // key_len
    mov x23, x2    // val_ptr
    mov w24, w3    // val_len

// Search existing keys for update
    mov w19, #0
ext_storage_set.search:
    adrp x16, g_kv_count
    ldr w15, [x16, :lo12:g_kv_count]
    cmp w19, w15
    b.hs ext_storage_set.insert_new
    mov x13, #1160    // imul rax, rbx, KV_SIZE
    mul x8, x19, x13
    adrp x0, g_kv_store
    add x0, x0, :lo12:g_kv_store
    add x0, x0, x8
    ldr w14, [x0]    // cmp [rdi + KV_KEY_LEN], r13d
    cmp w14, w22
    b.ne ext_storage_set.next_slot
    str x0, [x28, #-8]!
    add x0, x0, #8    // lea rdi, [rdi + KV_KEY_BUF]
    mov x1, x21
    mov w2, w22
    call mem_cmp
    ldr x0, [x28], #8
    cbz x8, ext_storage_set.store_at_rdi
ext_storage_set.next_slot:
    add w19, w19, #1
    b ext_storage_set.search

ext_storage_set.insert_new:
    adrp x16, g_kv_count
    ldr w19, [x16, :lo12:g_kv_count]
    cmp w19, #64    // cmp ebx, EXT_MAX_KV
    b.hs ext_storage_set.err
    mov x13, #1160    // imul rax, rbx, KV_SIZE
    mul x8, x19, x13
    adrp x0, g_kv_store
    add x0, x0, :lo12:g_kv_store
    add x0, x0, x8
// Copy key
    str w22, [x0]    // mov [rdi + KV_KEY_LEN], r13d
    str x0, [x28, #-8]!
    add x0, x0, #8    // lea rdi, [rdi + KV_KEY_BUF]
    mov x1, x21
    mov w2, w22
    call mem_copy
    ldr x0, [x28], #8
    add x16, x0, x22    // mov byte [rdi + KV_KEY_BUF + r13], 0
    strb wzr, [x16, #8]
    adrp x16, g_kv_count
    ldr w14, [x16, :lo12:g_kv_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_kv_count]

ext_storage_set.store_at_rdi:
    str w24, [x0, #4]    // mov [rdi + KV_VAL_LEN], r15d
    cbz w24, ext_storage_set.nul_val
    cbz x23, ext_storage_set.nul_val
    str x0, [x28, #-8]!
    add x0, x0, #136    // lea rdi, [rdi + KV_VAL_BUF]
    mov x1, x23
    mov w2, w24
    call mem_copy
    ldr x0, [x28], #8
ext_storage_set.nul_val:
    add x16, x0, x24    // mov byte [rdi + KV_VAL_BUF + r15], 0
    strb wzr, [x16, #136]
    mov w8, #0
    b ext_storage_set.ret
ext_storage_set.err:
    mov x8, #-1
ext_storage_set.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// ext_storage_get(rdi=key_ptr, esi=key_len, rdx=out_ptr_ptr, rcx=out_len_ptr) -> eax
// Returns 1 if found, 0 if missing.
// ============================================================================
ext_storage_get:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    cbz x0, ext_storage_get.miss
    cmp w1, #0
    b.le ext_storage_get.miss
    mov x21, x0
    mov w22, w1
    mov x23, x2    // out_ptr_ptr
    mov x24, x3    // out_len_ptr

    mov w19, #0
ext_storage_get.loop:
    adrp x16, g_kv_count
    ldr w15, [x16, :lo12:g_kv_count]
    cmp w19, w15
    b.hs ext_storage_get.miss
    mov x13, #1160    // imul rax, rbx, KV_SIZE
    mul x8, x19, x13
    adrp x0, g_kv_store
    add x0, x0, :lo12:g_kv_store
    add x0, x0, x8
    ldr w14, [x0]    // cmp [rdi + KV_KEY_LEN], r13d
    cmp w14, w22
    b.ne ext_storage_get.next
    str x0, [x28, #-8]!
    add x0, x0, #8    // lea rdi, [rdi + KV_KEY_BUF]
    mov x1, x21
    mov w2, w22
    call mem_cmp
    ldr x0, [x28], #8
    cbnz x8, ext_storage_get.next
// Found!
    cbz x23, ext_storage_get.skip_p
    add x8, x0, #136    // lea rax, [rdi + KV_VAL_BUF]
    str x8, [x23]
ext_storage_get.skip_p:
    cbz x24, ext_storage_get.skip_l
    ldr w8, [x0, #4]    // mov eax, [rdi + KV_VAL_LEN]
    str x8, [x24]
ext_storage_get.skip_l:
    mov w8, #1
    b ext_storage_get.ret
ext_storage_get.next:
    add w19, w19, #1
    b ext_storage_get.loop
ext_storage_get.miss:
    mov w8, #0
ext_storage_get.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Minimal Pure-ASM JSON Scanner / Parser Helpers
// ============================================================================

// json_skip_ws(rdi=jctx) -> eax = next byte or -1 on EOF
json_skip_ws:
    ldr x1, [x0]    // mov rsi, [rdi + JCTX_CUR]
    ldr x2, [x0, #8]    // mov rdx, [rdi + JCTX_END]
json_skip_ws.loop:
    cmp x1, x2
    b.hs json_skip_ws.eof
    ldrb w8, [x1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq json_skip_ws.inc
    and w14, w8, #0xff
    cmp w14, #9
    b.eq json_skip_ws.inc
    and w14, w8, #0xff
    cmp w14, #10
    b.eq json_skip_ws.inc
    and w14, w8, #0xff
    cmp w14, #13
    b.eq json_skip_ws.inc
    str x1, [x0]    // mov [rdi + JCTX_CUR], rsi
    return
json_skip_ws.inc:
    add x1, x1, #1
    b json_skip_ws.loop
json_skip_ws.eof:
    str x1, [x0]    // mov [rdi + JCTX_CUR], rsi
    mov w8, #-1
    return

// json_expect_char(rdi=jctx, esi=ch) -> eax (1 ok, 0 fail)
json_expect_char:
    str x1, [x28, #-8]!
    call json_skip_ws
    ldr x1, [x28], #8
    cmp w8, w1
    b.ne json_expect_char.no
    ldr x14, [x0]    // inc qword [rdi + JCTX_CUR]
    add x14, x14, #1
    str x14, [x0]
    mov w8, #1
    return
json_expect_char.no:
    mov w8, #0
    return

// json_parse_string(rdi=jctx, rsi=out_buf, edx=out_cap) -> rax = len (>=0) or -1
json_parse_string:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // jctx
    mov x21, x1    // out_buf
    mov w22, w2    // out_cap
    sub w22, w22, #1    // reserve NUL

    mov x0, x19
    mov w1, #34
    call json_expect_char
    cbz w8, json_parse_string.err

    ldr x1, [x19]    // mov rsi, [rbx + JCTX_CUR]
    ldr x2, [x19, #8]    // mov rdx, [rbx + JCTX_END]
    mov w23, #0    // out_len
json_parse_string.loop:
    cmp x1, x2
    b.hs json_parse_string.err
    ldrb w8, [x1]
    add x1, x1, #1
    and w14, w8, #0xff
    cmp w14, #34
    b.eq json_parse_string.done
    and w14, w8, #0xff
    cmp w14, #92
    b.ne json_parse_string.emit
// Escape sequence
    cmp x1, x2
    b.hs json_parse_string.err
    ldrb w8, [x1]
    add x1, x1, #1
    and w14, w8, #0xff
    cmp w14, #110
    b.eq json_parse_string.esc_n
    and w14, w8, #0xff
    cmp w14, #114
    b.eq json_parse_string.esc_r
    and w14, w8, #0xff
    cmp w14, #116
    b.eq json_parse_string.esc_t
    and w14, w8, #0xff
    cmp w14, #98
    b.eq json_parse_string.esc_b
    and w14, w8, #0xff
    cmp w14, #102
    b.eq json_parse_string.esc_f
    and w14, w8, #0xff
    cmp w14, #117
    b.ne json_parse_string.emit    // \", \\, \/ pass through literally
// \uXXXX: decode 4 hex digits
    add x3, x1, #4
    cmp x3, x2
    b.hi json_parse_string.err
    mov w8, #0
    mov w3, #4
json_parse_string.uhex:
    lsl w8, w8, #4
    ldrb w4, [x1]
    add x1, x1, #1
    and w14, w4, #0xff
    cmp w14, #48
    b.lo json_parse_string.uhex_next
    and w14, w4, #0xff
    cmp w14, #57
    b.ls json_parse_string.uhex_dig
    orr w14, w4, #0x20
    bfi x4, x14, #0, #8
    sub w14, w4, #87
    bfi x4, x14, #0, #8
    b json_parse_string.uhex_or
json_parse_string.uhex_dig:
    sub w14, w4, #48
    bfi x4, x14, #0, #8
json_parse_string.uhex_or:
    and w4, w4, #0xf
    orr w8, w8, w4
json_parse_string.uhex_next:
    subs w3, w3, #1
    b.ne json_parse_string.uhex
    b json_parse_string.emit
json_parse_string.esc_n:
    mov w14, #10
    bfi x8, x14, #0, #8
    b json_parse_string.emit
json_parse_string.esc_r:
    mov w14, #13
    bfi x8, x14, #0, #8
    b json_parse_string.emit
json_parse_string.esc_t:
    mov w14, #9
    bfi x8, x14, #0, #8
    b json_parse_string.emit
json_parse_string.esc_b:
    mov w14, #8
    bfi x8, x14, #0, #8
    b json_parse_string.emit
json_parse_string.esc_f:
    mov w14, #12
    bfi x8, x14, #0, #8
json_parse_string.emit:
    cmp w23, w22
    b.ge json_parse_string.loop
    strb w8, [x21, x23]
    add w23, w23, #1
    b json_parse_string.loop
json_parse_string.done:
    str x1, [x19]    // mov [rbx + JCTX_CUR], rsi
    strb wzr, [x21, x23]
    mov w8, w23
    b json_parse_string.ret
json_parse_string.err:
    mov x8, #-1
json_parse_string.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// json_parse_int(rdi=jctx, rsi=out_i64_ptr) -> eax (1 ok, 0 err)
json_parse_int:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    call json_skip_ws
    cmp w8, #0
    b.mi json_parse_int.err
    ldr x1, [x19]    // mov rsi, [rbx + JCTX_CUR]
    ldr x2, [x19, #8]    // mov rdx, [rbx + JCTX_END]
    mov w4, #0    // neg
    mov w5, #0    // digit_count
    mov w8, #0    // val
    ldrb w14, [x1]
    cmp w14, #45
    b.ne json_parse_int.digits
    mov w4, #1
    add x1, x1, #1
json_parse_int.digits:
    cmp x1, x2
    b.hs json_parse_int.finish
    ldrb w3, [x1]
    sub w3, w3, #48
    cmp w3, #9
    b.hi json_parse_int.finish
    mov x13, #10
    mul x8, x8, x13
    add x8, x8, x3
    add w5, w5, #1
    add x1, x1, #1
    b json_parse_int.digits
json_parse_int.finish:
    cbz w5, json_parse_int.err
    cbz w4, json_parse_int.store
    neg x8, x8
json_parse_int.store:
    str x1, [x19]    // mov [rbx + JCTX_CUR], rsi
    str x8, [x21]
    mov w8, #1
    b json_parse_int.ret
json_parse_int.err:
    mov w8, #0
json_parse_int.ret:
    ldp x21, x19, [x28], #16
    return

// json_parse_bool(rdi=jctx, rsi=out_dword_ptr) -> eax (1 ok, 0 err)
json_parse_bool:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    call json_skip_ws
    ldr x1, [x19]    // mov rsi, [rbx + JCTX_CUR]
    ldr x2, [x19, #8]    // mov rdx, [rbx + JCTX_END]
    and w14, w8, #0xff
    cmp w14, #116
    b.eq json_parse_bool.try_true
    and w14, w8, #0xff
    cmp w14, #102
    b.eq json_parse_bool.try_false
    b json_parse_bool.err
json_parse_bool.try_true:
    add x3, x1, #4
    cmp x3, x2
    b.hi json_parse_bool.err
    ldr w14, [x1]
    movz w13, #0x7274
    movk w13, #0x6575, lsl #16
    cmp w14, w13
    b.ne json_parse_bool.err
    str x3, [x19]    // mov [rbx + JCTX_CUR], rcx
    mov w14, #1
    str w14, [x21]
    mov w8, #1
    b json_parse_bool.ret
json_parse_bool.try_false:
    add x3, x1, #5
    cmp x3, x2
    b.hi json_parse_bool.err
    ldr w14, [x1]
    movz w13, #0x6166
    movk w13, #0x736c, lsl #16
    cmp w14, w13
    b.ne json_parse_bool.err
    ldrb w14, [x1, #4]
    cmp w14, #101
    b.ne json_parse_bool.err
    str x3, [x19]    // mov [rbx + JCTX_CUR], rcx
    str wzr, [x21]
    mov w8, #1
    b json_parse_bool.ret
json_parse_bool.err:
    mov w8, #0
json_parse_bool.ret:
    ldp x21, x19, [x28], #16
    return

// json_skip_value(rdi=jctx) -> eax (1 ok, 0 err)
// Iterative (zero recursion) skipper for any JSON value.
json_skip_value:
    str x19, [x28, #-8]!
    mov x19, x0
    call json_skip_ws
    cmp w8, #0
    b.mi json_skip_value.err
    ldr x1, [x19]    // mov rsi, [rbx + JCTX_CUR]
    ldr x2, [x19, #8]    // mov rdx, [rbx + JCTX_END]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq json_skip_value.skip_str_only
    and w14, w8, #0xff
    cmp w14, #123
    b.eq json_skip_value.skip_nest
    and w14, w8, #0xff
    cmp w14, #91
    b.eq json_skip_value.skip_nest
// Primitive (number / true / false / null)
json_skip_value.prim:
    cmp x1, x2
    b.hs json_skip_value.ok
    ldrb w8, [x1]
    and w14, w8, #0xff
    cmp w14, #44
    b.eq json_skip_value.ok
    and w14, w8, #0xff
    cmp w14, #125
    b.eq json_skip_value.ok
    and w14, w8, #0xff
    cmp w14, #93
    b.eq json_skip_value.ok
    and w14, w8, #0xff
    cmp w14, #32
    b.ls json_skip_value.ok
    add x1, x1, #1
    b json_skip_value.prim

json_skip_value.skip_str_only:
    add x1, x1, #1    // past opening '"'
json_skip_value.str_l:
    cmp x1, x2
    b.hs json_skip_value.err
    ldrb w8, [x1]
    add x1, x1, #1
    and w14, w8, #0xff
    cmp w14, #34
    b.eq json_skip_value.ok
    and w14, w8, #0xff
    cmp w14, #92
    b.ne json_skip_value.str_l
    cmp x1, x2
    b.hs json_skip_value.err
    add x1, x1, #1
    b json_skip_value.str_l

json_skip_value.skip_nest:
    mov w3, #0    // depth
json_skip_value.nest_l:
    cmp x1, x2
    b.hs json_skip_value.err
    ldrb w8, [x1]
    add x1, x1, #1
    and w14, w8, #0xff
    cmp w14, #34
    b.eq json_skip_value.nest_str
    and w14, w8, #0xff
    cmp w14, #123
    b.eq json_skip_value.nest_inc
    and w14, w8, #0xff
    cmp w14, #91
    b.eq json_skip_value.nest_inc
    and w14, w8, #0xff
    cmp w14, #125
    b.eq json_skip_value.nest_dec
    and w14, w8, #0xff
    cmp w14, #93
    b.eq json_skip_value.nest_dec
    b json_skip_value.nest_l
json_skip_value.nest_inc:
    add w3, w3, #1
    b json_skip_value.nest_l
json_skip_value.nest_dec:
    subs w3, w3, #1
    b.ne json_skip_value.nest_l
    b json_skip_value.ok
json_skip_value.nest_str:
    cmp x1, x2
    b.hs json_skip_value.err
    ldrb w8, [x1]
    add x1, x1, #1
    and w14, w8, #0xff
    cmp w14, #34
    b.eq json_skip_value.nest_l
    and w14, w8, #0xff
    cmp w14, #92
    b.ne json_skip_value.nest_str
    cmp x1, x2
    b.hs json_skip_value.err
    add x1, x1, #1
    b json_skip_value.nest_str

json_skip_value.ok:
    str x1, [x19]    // mov [rbx + JCTX_CUR], rsi
    mov w8, #1
    ldr x19, [x28], #8
    return
json_skip_value.err:
    mov w8, #0
    ldr x19, [x28], #8
    return

// ============================================================================
// File Reader Helpers (Raw Linux syscalls: openat, fstat, read, close)
// ============================================================================

// ext_build_path(rdi=dir, esi=dir_len, rdx=rel, ecx=rel_len, r8=out_buf, r9d=out_cap) -> rax = len or -1
ext_build_path:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // dir
    mov w21, w1    // dir_len
    mov x22, x2    // rel
    mov w23, w3    // rel_len
    mov x24, x4    // out_buf

// Trim trailing '/' from dir (keep at least 1 char if "/")
ext_build_path.trim_d:
    cmp w21, #1
    b.ls ext_build_path.trim_r
    add x16, x19, x21
    ldrb w14, [x16, #-1]
    cmp w14, #47
    b.ne ext_build_path.trim_r
    sub w21, w21, #1
    b ext_build_path.trim_d
// Trim leading '/' or "./" from rel
ext_build_path.trim_r:
    cbz w23, ext_build_path.chk_len
    ldrb w14, [x22]
    cmp w14, #47
    b.eq ext_build_path.tr_inc
    cmp w23, #2
    b.lo ext_build_path.chk_len
    ldrh w14, [x22]
    mov w13, #12078
    cmp w14, w13
    b.ne ext_build_path.chk_len
    add x22, x22, #2
    sub w23, w23, #2
    b ext_build_path.trim_r
ext_build_path.tr_inc:
    add x22, x22, #1
    sub w23, w23, #1
    b ext_build_path.trim_r
ext_build_path.chk_len:
    add w8, w21, w23
    add w8, w8, #2
    cmp w8, w5
    b.hi ext_build_path.err
// Copy dir
    mov x0, x24
    mov x1, x19
    mov w2, w21
    call mem_copy
    mov w14, #47
    strb w14, [x24, x21]
    add w21, w21, #1
// Copy rel
    add x0, x24, x21
    mov x1, x22
    mov w2, w23
    call mem_copy
    add w21, w21, w23
    strb wzr, [x24, x21]
    mov w8, w21
    b ext_build_path.ret
ext_build_path.err:
    mov x8, #-1
ext_build_path.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ext_read_file_raw(rdi=path_cstr, rsi=to_arena(0=pages,1=arena),
//                   rdx=out_ptr_ptr, rcx=out_len_ptr) -> rax (0 ok, -1 err)
ext_read_file_raw:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #160    // sub rsp, STAT_SIZE + 16  ; rsp..143 = stat_buf, rsp+144 = to_arena

    str x1, [x28, #144]    // to_arena
    mov x23, x2    // out_ptr_ptr
    mov x24, x3    // out_len_ptr

// openat(AT_FDCWD, path, O_RDONLY, 0)
    mov x1, x0
    mov w0, #-100    // mov edi, AT_FDCWD
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi ext_read_file_raw.err
    mov x19, x8    // fd

// fstat(fd, stat_buf)
    mov x0, x19
    mov x1, x28
    call sys_fstat
    cmp x8, #0
    b.mi ext_read_file_raw.err_close

    ldr x21, [x28, #48]    // mov r12, [rsp + STAT_ST_SIZE]
    cmp x21, #0
    b.mi ext_read_file_raw.err_close
    cmp x21, #524288    // cmp r12, EXT_MAX_FILE_SIZE
    b.hi ext_read_file_raw.err_close

// Allocate r12 + 1 bytes
    ldr x14, [x28, #144]
    cbnz x14, ext_read_file_raw.alloc_arena
    add x0, x21, #1
    call mem_alloc_pages
    b ext_read_file_raw.chk_alloc
ext_read_file_raw.alloc_arena:
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    add x1, x21, #1
    call arena_alloc_unaligned
ext_read_file_raw.chk_alloc:
    cbz x8, ext_read_file_raw.err_close
    mov x22, x8    // buf

    cbz x21, ext_read_file_raw.read_ok
    mov x0, x19
    mov x1, x22
    mov x2, x21
    call sys_read_full
    cmp x8, x21
    b.ne ext_read_file_raw.err_free
ext_read_file_raw.read_ok:
    strb wzr, [x22, x21]
    mov x0, x19
    call sys_close

    str x22, [x23]
    str x21, [x24]
    mov w8, #0
    b ext_read_file_raw.ret

ext_read_file_raw.err_free:
    ldr x14, [x28, #144]
    cbnz x14, ext_read_file_raw.err_close
    mov x0, x22
    add x1, x21, #1
    call mem_free_pages
ext_read_file_raw.err_close:
    mov x0, x19
    call sys_close
ext_read_file_raw.err:
    mov x8, #-1
ext_read_file_raw.ret:
    add x28, x28, #160    // add rsp, STAT_SIZE + 16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// DNR Rule Parser & Insertion Sort (by priority descending)
// ============================================================================

// dnr_insert_rule(rdi=rule_ptr) -> void
dnr_insert_rule:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    adrp x16, g_dnr_count
    ldr w8, [x16, :lo12:g_dnr_count]
    cmp w8, #512    // cmp eax, EXT_MAX_DNR_RULES
    b.hs dnr_insert_rule.done
    mov x19, x0    // new rule ptr
    ldr w21, [x19, #4]    // mov r12d, [rbx + DNR_PRIORITY]
    mov w22, w8    // insert_idx = count

    adrp x4, g_dnr_rules
    add x4, x4, :lo12:g_dnr_rules
dnr_insert_rule.shift_loop:
    cbz w22, dnr_insert_rule.place
    mov w8, w22
    sub w8, w8, #1
    lsl w8, w8, #6    // * 64
    add x16, x4, x8    // cmp [r8 + rax + DNR_PRIORITY], r12d
    ldr w14, [x16, #4]
    cmp w14, w21
    b.ge dnr_insert_rule.place
// Shift g_dnr_rules[r13d-1] -> g_dnr_rules[r13d]
    add x1, x4, x8
    add x0, x1, #64    // lea rdi, [rsi + DNR_SIZE]
    mov w2, #64    // mov edx, DNR_SIZE
    str x4, [x28, #-8]!
    call mem_copy
    ldr x4, [x28], #8
    sub w22, w22, #1
    b dnr_insert_rule.shift_loop

dnr_insert_rule.place:
    mov w8, w22
    lsl w8, w8, #6
    add x0, x4, x8
    mov x1, x19
    mov w2, #64    // mov edx, DNR_SIZE
    call mem_copy
    adrp x16, g_dnr_count
    ldr w14, [x16, :lo12:g_dnr_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_dnr_count]
dnr_insert_rule.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// dnr_compile_filter(rdi=raw_str, esi=raw_len, rdx=rule_ptr) -> void
// Lowercases filter, extracts ||, |, | anchors, sets DNR_F_FAST_DOMAIN if applicable.
dnr_compile_filter:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #528    // lowercased scratch buffer [rsp..511]

    mov x23, x2    // rule_ptr
    cmp w1, #511
    b.ls dnr_compile_filter.len_ok
    mov w1, #511
dnr_compile_filter.len_ok:
// Lowercase into rsp
    mov w3, #0
dnr_compile_filter.lc:
    cmp w3, w1
    b.hs dnr_compile_filter.lc_done
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #65
    b.lo dnr_compile_filter.lc_st
    and w14, w8, #0xff
    cmp w14, #90
    b.hi dnr_compile_filter.lc_st
    add w14, w8, #32
    bfi x8, x14, #0, #8
dnr_compile_filter.lc_st:
    strb w8, [x28, x3]
    add w3, w3, #1
    b dnr_compile_filter.lc
dnr_compile_filter.lc_done:
    strb wzr, [x28, x1]

    mov w19, #0    // start = 0
    mov w21, w1    // end = raw_len
    mov w22, #0    // flags = 0

// Check leading "||" or "|"
    cmp w21, #2
    b.lo dnr_compile_filter.chk_lead_1
    ldrh w14, [x28]
    mov w13, #31868
    cmp w14, w13
    b.ne dnr_compile_filter.chk_lead_1
    orr w22, w22, #0x1    // or r13d, DNR_F_DOMAIN_ANCHOR
    add w19, w19, #2
    b dnr_compile_filter.chk_trail
dnr_compile_filter.chk_lead_1:
    cmp w21, #1
    b.lo dnr_compile_filter.chk_trail
    ldrb w14, [x28]
    cmp w14, #124
    b.ne dnr_compile_filter.chk_trail
    orr w22, w22, #0x2    // or r13d, DNR_F_START_ANCHOR
    add w19, w19, #1

dnr_compile_filter.chk_trail:
    cmp w21, w19
    b.ls dnr_compile_filter.strip_stars
    add x16, x28, x21
    ldrb w14, [x16, #-1]
    cmp w14, #124
    b.ne dnr_compile_filter.strip_stars
    orr w22, w22, #0x4    // or r13d, DNR_F_END_ANCHOR
    sub w21, w21, #1

dnr_compile_filter.strip_stars:
// If unanchored at start, strip leading '*'
    tst w22, #0x3    // test r13d, (DNR_F_DOMAIN_ANCHOR | DNR_F_START_ANCHOR)
    b.ne dnr_compile_filter.strip_trail_star
dnr_compile_filter.ls_loop:
    cmp w19, w21
    b.hs dnr_compile_filter.strip_trail_star
    ldrb w14, [x28, x19]
    cmp w14, #42
    b.ne dnr_compile_filter.strip_trail_star
    add w19, w19, #1
    b dnr_compile_filter.ls_loop

dnr_compile_filter.strip_trail_star:
    tst w22, #0x4    // test r13d, DNR_F_END_ANCHOR
    b.ne dnr_compile_filter.chk_fast_dom
dnr_compile_filter.ts_loop:
    cmp w21, w19
    b.ls dnr_compile_filter.chk_fast_dom
    add x16, x28, x21
    ldrb w14, [x16, #-1]
    cmp w14, #42
    b.ne dnr_compile_filter.chk_fast_dom
    sub w21, w21, #1
    b dnr_compile_filter.ts_loop

dnr_compile_filter.chk_fast_dom:
// Fast-domain pattern: DNR_F_DOMAIN_ANCHOR, no END_ANCHOR, ends with '^',
// and inner chars contain no '*', '^', '/', '?', ':', '#'
    tst w22, #0x1    // test r13d, DNR_F_DOMAIN_ANCHOR
    b.eq dnr_compile_filter.store_pat
    tst w22, #0x4    // test r13d, DNR_F_END_ANCHOR
    b.ne dnr_compile_filter.store_pat
    mov w8, w21
    sub w8, w8, w19
    cmp w8, #2
    b.lo dnr_compile_filter.store_pat
    add x16, x28, x21
    ldrb w14, [x16, #-1]
    cmp w14, #94
    b.ne dnr_compile_filter.store_pat
// Check inner [rbx .. r12-1)
    mov w3, w19
    sub w2, w21, #1
dnr_compile_filter.fd_chk:
    cmp w3, w2
    b.hs dnr_compile_filter.fd_yes
    ldrb w8, [x28, x3]
    and w14, w8, #0xff
    cmp w14, #42
    b.eq dnr_compile_filter.store_pat
    and w14, w8, #0xff
    cmp w14, #94
    b.eq dnr_compile_filter.store_pat
    and w14, w8, #0xff
    cmp w14, #47
    b.eq dnr_compile_filter.store_pat
    and w14, w8, #0xff
    cmp w14, #63
    b.eq dnr_compile_filter.store_pat
    and w14, w8, #0xff
    cmp w14, #58
    b.eq dnr_compile_filter.store_pat
    and w14, w8, #0xff
    cmp w14, #35
    b.eq dnr_compile_filter.store_pat
    add w3, w3, #1
    b dnr_compile_filter.fd_chk
dnr_compile_filter.fd_yes:
    orr w22, w22, #0x8    // or r13d, DNR_F_FAST_DOMAIN
    sub w21, w21, #1    // drop trailing '^'

dnr_compile_filter.store_pat:
    mov w24, w21
    sub w24, w24, w19    // final pat len
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    add x1, x28, x19
    mov w2, w24
    call arena_strdup
    str x8, [x23, #24]    // mov [r14 + DNR_FILTER_PTR], rax
    str w24, [x23, #20]    // mov [r14 + DNR_FILTER_LEN], r15d
    str w22, [x23, #16]    // mov [r14 + DNR_FLAGS], r13d

    add x28, x28, #528
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// parse_dnr_rules_json(rdi=buf, rsi=len) -> rax = rules loaded (>=0) or -1
parse_dnr_rules_json:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack layout:
//   [rsp + 0   .. 15 ] : JsonCtx
//   [rsp + 16  .. 79 ] : DnrRule temp (64 bytes)
//   [rsp + 80  .. 87 ] : int temp
//   [rsp + 88  .. 95 ] : rules_added
//   [rsp + 96  .. 607] : str_buf (512 bytes)
//   [rsp + 608 .. 671] : key_buf (64 bytes)
    sub x28, x28, #688

    str x0, [x28]    // mov [rsp + JCTX_CUR], rdi
    add x8, x0, x1
    str x8, [x28, #8]    // mov [rsp + JCTX_END], rax
    str xzr, [x28, #88]    // rules_added

    mov x0, x28
    mov w1, #91
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err

    mov x0, x28
    call json_skip_ws
    cmp w8, #93
    b.eq parse_dnr_rules_json.done_arr

parse_dnr_rules_json.rule_loop:
// Zero temp DnrRule
    add x0, x28, #16
    mov w1, #64    // mov esi, DNR_SIZE
    call mem_zero
    mov w14, #1    // mov dword [rsp + 16 + DNR_PRIORITY], 1
    str w14, [x28, #20]
    mov w14, #-1    // mov dword [rsp + 16 + DNR_RES_MASK], 0xFFFFFFFF
    str w14, [x28, #28]

    mov x0, x28
    mov w1, #123
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err

    mov x0, x28
    call json_skip_ws
    cmp w8, #125
    b.eq parse_dnr_rules_json.rule_obj_end

parse_dnr_rules_json.rule_kv:
    mov x0, x28
    add x1, x28, #608
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    mov x21, x8    // key_len

    mov x0, x28
    mov w1, #58
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err

// Dispatch rule keys: id, priority, action, condition
    add x0, x28, #608
    mov x1, x21
    adrp x2, s_k_id
    add x2, x2, :lo12:s_k_id
    mov w3, #2
    call str_eq
    cbnz w8, parse_dnr_rules_json.k_id

    add x0, x28, #608
    mov x1, x21
    adrp x2, s_k_priority
    add x2, x2, :lo12:s_k_priority
    mov w3, #8
    call str_eq
    cbnz w8, parse_dnr_rules_json.k_priority

    add x0, x28, #608
    mov x1, x21
    adrp x2, s_k_action
    add x2, x2, :lo12:s_k_action
    mov w3, #6
    call str_eq
    cbnz w8, parse_dnr_rules_json.k_action

    add x0, x28, #608
    mov x1, x21
    adrp x2, s_k_condition
    add x2, x2, :lo12:s_k_condition
    mov w3, #9
    call str_eq
    cbnz w8, parse_dnr_rules_json.k_condition

    mov x0, x28
    call json_skip_value
    cbz w8, parse_dnr_rules_json.err
    b parse_dnr_rules_json.rule_next_kv

parse_dnr_rules_json.k_id:
    mov x0, x28
    add x1, x28, #80
    call json_parse_int
    cbz w8, parse_dnr_rules_json.err
    ldr w8, [x28, #80]
    str w8, [x28, #16]    // mov [rsp + 16 + DNR_ID], eax
    b parse_dnr_rules_json.rule_next_kv

parse_dnr_rules_json.k_priority:
    mov x0, x28
    add x1, x28, #80
    call json_parse_int
    cbz w8, parse_dnr_rules_json.err
    ldr w8, [x28, #80]
    str w8, [x28, #20]    // mov [rsp + 16 + DNR_PRIORITY], eax
    b parse_dnr_rules_json.rule_next_kv

// ---- Parse "action": { ... } ----
parse_dnr_rules_json.k_action:
    mov x0, x28
    mov w1, #123
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    mov x0, x28
    call json_skip_ws
    cmp w8, #125
    b.eq parse_dnr_rules_json.act_end
parse_dnr_rules_json.act_kv:
    mov x0, x28
    add x1, x28, #608
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    mov x21, x8
    mov x0, x28
    mov w1, #58
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err

// "type"
    add x0, x28, #608
    mov x1, x21
    adrp x2, s_k_type
    add x2, x2, :lo12:s_k_type
    mov w3, #4
    call str_eq
    cbnz w8, parse_dnr_rules_json.act_type

// "redirect"
    add x0, x28, #608
    mov x1, x21
    adrp x2, s_k_redirect
    add x2, x2, :lo12:s_k_redirect
    mov w3, #8
    call str_eq
    cbnz w8, parse_dnr_rules_json.act_redirect

// "requestHeaders"
    add x0, x28, #608
    mov x1, x21
    adrp x2, s_k_req_headers
    add x2, x2, :lo12:s_k_req_headers
    mov w3, #14
    call str_eq
    cbnz w8, parse_dnr_rules_json.act_req_hdrs

    mov x0, x28
    call json_skip_value
    cbz w8, parse_dnr_rules_json.err
    b parse_dnr_rules_json.act_next

parse_dnr_rules_json.act_type:
    mov x0, x28
    add x1, x28, #96
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    mov x22, x8

    add x0, x28, #96
    mov x1, x22
    adrp x2, s_v_block
    add x2, x2, :lo12:s_v_block
    mov w3, #5
    call str_eq
    cbz w8, parse_dnr_rules_json.at_chk_redir
    mov w14, #1    // mov dword [rsp + 16 + DNR_ACTION], DNR_ACT_BLOCK
    str w14, [x28, #24]
    b parse_dnr_rules_json.act_next
parse_dnr_rules_json.at_chk_redir:
    add x0, x28, #96
    mov x1, x22
    adrp x2, s_k_redirect
    add x2, x2, :lo12:s_k_redirect
    mov w3, #8
    call str_eq
    cbz w8, parse_dnr_rules_json.at_chk_mod
    mov w14, #2    // mov dword [rsp + 16 + DNR_ACTION], DNR_ACT_REDIRECT
    str w14, [x28, #24]
    b parse_dnr_rules_json.act_next
parse_dnr_rules_json.at_chk_mod:
    add x0, x28, #96
    mov x1, x22
    adrp x2, s_v_modify_headers
    add x2, x2, :lo12:s_v_modify_headers
    mov w3, #13
    call str_eq
    cbz w8, parse_dnr_rules_json.at_chk_allow
    mov w14, #3    // mov dword [rsp + 16 + DNR_ACTION], DNR_ACT_MODHDR
    str w14, [x28, #24]
    b parse_dnr_rules_json.act_next
parse_dnr_rules_json.at_chk_allow:
    str wzr, [x28, #24]    // mov dword [rsp + 16 + DNR_ACTION], DNR_ACT_ALLOW
    b parse_dnr_rules_json.act_next

parse_dnr_rules_json.act_redirect:
    mov x0, x28
    mov w1, #123
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    mov x0, x28
    call json_skip_ws
    cmp w8, #125
    b.eq parse_dnr_rules_json.ar_end
parse_dnr_rules_json.ar_kv:
    mov x0, x28
    add x1, x28, #608
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    mov x22, x8
    mov x0, x28
    mov w1, #58
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    add x0, x28, #608
    mov x1, x22
    adrp x2, s_k_url
    add x2, x2, :lo12:s_k_url
    mov w3, #3
    call str_eq
    cbz w8, parse_dnr_rules_json.ar_skip
    mov x0, x28
    add x1, x28, #96
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    mov x23, x8
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    add x1, x28, #96
    mov x2, x23
    call arena_strdup
    str x8, [x28, #48]    // mov [rsp + 16 + DNR_REDIR_PTR], rax
    str w23, [x28, #56]    // mov [rsp + 16 + DNR_REDIR_LEN], r14d
    b parse_dnr_rules_json.ar_next
parse_dnr_rules_json.ar_skip:
    mov x0, x28
    call json_skip_value
    cbz w8, parse_dnr_rules_json.err
parse_dnr_rules_json.ar_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne parse_dnr_rules_json.ar_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b parse_dnr_rules_json.ar_kv
parse_dnr_rules_json.ar_end:
    mov x0, x28
    mov w1, #125
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    b parse_dnr_rules_json.act_next

parse_dnr_rules_json.act_req_hdrs:
    mov x0, x28
    mov w1, #91
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    mov x0, x28
    call json_skip_ws
    cmp w8, #93
    b.eq parse_dnr_rules_json.ah_end
parse_dnr_rules_json.ah_item:
    mov x0, x28
    mov w1, #123
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    mov x0, x28
    call json_skip_ws
    cmp w8, #125
    b.eq parse_dnr_rules_json.ah_obj_end
parse_dnr_rules_json.ah_kv:
    mov x0, x28
    add x1, x28, #608
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    mov x22, x8
    mov x0, x28
    mov w1, #58
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
// header / operation / value
    add x0, x28, #608
    mov x1, x22
    adrp x2, s_k_header
    add x2, x2, :lo12:s_k_header
    mov w3, #6
    call str_eq
    cbnz w8, parse_dnr_rules_json.ah_hdr
    add x0, x28, #608
    mov x1, x22
    adrp x2, s_k_operation
    add x2, x2, :lo12:s_k_operation
    mov w3, #9
    call str_eq
    cbnz w8, parse_dnr_rules_json.ah_op
    add x0, x28, #608
    mov x1, x22
    adrp x2, s_k_value
    add x2, x2, :lo12:s_k_value
    mov w3, #5
    call str_eq
    cbnz w8, parse_dnr_rules_json.ah_val
    mov x0, x28
    call json_skip_value
    cbz w8, parse_dnr_rules_json.err
    b parse_dnr_rules_json.ah_kv_next
parse_dnr_rules_json.ah_hdr:
    mov x0, x28
    add x1, x28, #96
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    add x1, x28, #96
    mov x2, x8
    call arena_strdup
    str x8, [x28, #64]    // mov [rsp + 16 + DNR_HDR_NAME_P], rax
    b parse_dnr_rules_json.ah_kv_next
parse_dnr_rules_json.ah_op:
    mov x0, x28
    add x1, x28, #96
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    mov x23, x8
    add x0, x28, #96
    mov x1, x23
    adrp x2, s_v_remove
    add x2, x2, :lo12:s_v_remove
    mov w3, #6
    call str_eq
    cbnz w8, parse_dnr_rules_json.ah_op_rm
    mov w14, #1    // mov dword [rsp + 16 + DNR_HDR_OP], 1
    str w14, [x28, #60]
    b parse_dnr_rules_json.ah_kv_next
parse_dnr_rules_json.ah_op_rm:
    mov w14, #2    // mov dword [rsp + 16 + DNR_HDR_OP], 2
    str w14, [x28, #60]
    b parse_dnr_rules_json.ah_kv_next
parse_dnr_rules_json.ah_val:
    mov x0, x28
    add x1, x28, #96
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    add x1, x28, #96
    mov x2, x8
    call arena_strdup
    str x8, [x28, #72]    // mov [rsp + 16 + DNR_HDR_VAL_P], rax
parse_dnr_rules_json.ah_kv_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne parse_dnr_rules_json.ah_obj_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b parse_dnr_rules_json.ah_kv
parse_dnr_rules_json.ah_obj_end:
    mov x0, x28
    mov w1, #125
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne parse_dnr_rules_json.ah_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b parse_dnr_rules_json.ah_item
parse_dnr_rules_json.ah_end:
    mov x0, x28
    mov w1, #93
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err

parse_dnr_rules_json.act_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne parse_dnr_rules_json.act_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b parse_dnr_rules_json.act_kv
parse_dnr_rules_json.act_end:
    mov x0, x28
    mov w1, #125
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    b parse_dnr_rules_json.rule_next_kv

// ---- Parse "condition": { ... } ----
parse_dnr_rules_json.k_condition:
    mov x0, x28
    mov w1, #123
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    mov x0, x28
    call json_skip_ws
    cmp w8, #125
    b.eq parse_dnr_rules_json.cond_end
parse_dnr_rules_json.cond_kv:
    mov x0, x28
    add x1, x28, #608
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    mov x21, x8
    mov x0, x28
    mov w1, #58
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err

    add x0, x28, #608
    mov x1, x21
    adrp x2, s_k_url_filter
    add x2, x2, :lo12:s_k_url_filter
    mov w3, #9
    call str_eq
    cbnz w8, parse_dnr_rules_json.cond_uf

    add x0, x28, #608
    mov x1, x21
    adrp x2, s_k_res_types
    add x2, x2, :lo12:s_k_res_types
    mov w3, #13
    call str_eq
    cbnz w8, parse_dnr_rules_json.cond_rt

    mov x0, x28
    call json_skip_value
    cbz w8, parse_dnr_rules_json.err
    b parse_dnr_rules_json.cond_next

parse_dnr_rules_json.cond_uf:
    mov x0, x28
    add x1, x28, #96
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    add x0, x28, #96
    mov w1, w8
    add x2, x28, #16
    call dnr_compile_filter
    b parse_dnr_rules_json.cond_next

parse_dnr_rules_json.cond_rt:
    str wzr, [x28, #28]    // mov dword [rsp + 16 + DNR_RES_MASK], 0
    mov x0, x28
    mov w1, #91
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    mov x0, x28
    call json_skip_ws
    cmp w8, #93
    b.eq parse_dnr_rules_json.rt_end
parse_dnr_rules_json.rt_loop:
    mov x0, x28
    add x1, x28, #96
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi parse_dnr_rules_json.err
    mov x22, x8

// Map resourceType string to bitmask
    add x0, x28, #96
    mov x1, x22
    adrp x2, s_v_main_frame
    add x2, x2, :lo12:s_v_main_frame
    mov w3, #10
    call str_eq
    cbz w8, parse_dnr_rules_json.rt_1
    ldr w14, [x28, #28]    // or dword [rsp + 16 + DNR_RES_MASK], (1 << 0)
    orr w14, w14, #0x1
    str w14, [x28, #28]
    b parse_dnr_rules_json.rt_next
parse_dnr_rules_json.rt_1:
    add x0, x28, #96
    mov x1, x22
    adrp x2, s_v_stylesheet
    add x2, x2, :lo12:s_v_stylesheet
    mov w3, #10
    call str_eq
    cbz w8, parse_dnr_rules_json.rt_2
    ldr w14, [x28, #28]    // or dword [rsp + 16 + DNR_RES_MASK], (1 << 1)
    orr w14, w14, #0x2
    str w14, [x28, #28]
    b parse_dnr_rules_json.rt_next
parse_dnr_rules_json.rt_2:
    add x0, x28, #96
    mov x1, x22
    adrp x2, s_v_script
    add x2, x2, :lo12:s_v_script
    mov w3, #6
    call str_eq
    cbz w8, parse_dnr_rules_json.rt_3
    ldr w14, [x28, #28]    // or dword [rsp + 16 + DNR_RES_MASK], (1 << 2)
    orr w14, w14, #0x4
    str w14, [x28, #28]
    b parse_dnr_rules_json.rt_next
parse_dnr_rules_json.rt_3:
    add x0, x28, #96
    mov x1, x22
    adrp x2, s_v_image
    add x2, x2, :lo12:s_v_image
    mov w3, #5
    call str_eq
    cbz w8, parse_dnr_rules_json.rt_4
    ldr w14, [x28, #28]    // or dword [rsp + 16 + DNR_RES_MASK], (1 << 3)
    orr w14, w14, #0x8
    str w14, [x28, #28]
    b parse_dnr_rules_json.rt_next
parse_dnr_rules_json.rt_4:
    add x0, x28, #96
    mov x1, x22
    adrp x2, s_v_xhr
    add x2, x2, :lo12:s_v_xhr
    mov w3, #14
    call str_eq
    cbz w8, parse_dnr_rules_json.rt_5
    ldr w14, [x28, #28]    // or dword [rsp + 16 + DNR_RES_MASK], (1 << 4)
    orr w14, w14, #0x10
    str w14, [x28, #28]
    b parse_dnr_rules_json.rt_next
parse_dnr_rules_json.rt_5:
    add x0, x28, #96
    mov x1, x22
    adrp x2, s_v_sub_frame
    add x2, x2, :lo12:s_v_sub_frame
    mov w3, #9
    call str_eq
    cbz w8, parse_dnr_rules_json.rt_6
    ldr w14, [x28, #28]    // or dword [rsp + 16 + DNR_RES_MASK], (1 << 6)
    orr w14, w14, #0x40
    str w14, [x28, #28]
    b parse_dnr_rules_json.rt_next
parse_dnr_rules_json.rt_6:
// "other" or other subresource types -> bit 5
    ldr w14, [x28, #28]    // or dword [rsp + 16 + DNR_RES_MASK], (1 << 5)
    orr w14, w14, #0x20
    str w14, [x28, #28]

parse_dnr_rules_json.rt_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne parse_dnr_rules_json.rt_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b parse_dnr_rules_json.rt_loop
parse_dnr_rules_json.rt_end:
    mov x0, x28
    mov w1, #93
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err

parse_dnr_rules_json.cond_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne parse_dnr_rules_json.cond_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b parse_dnr_rules_json.cond_kv
parse_dnr_rules_json.cond_end:
    mov x0, x28
    mov w1, #125
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err

parse_dnr_rules_json.rule_next_kv:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne parse_dnr_rules_json.rule_obj_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b parse_dnr_rules_json.rule_kv

parse_dnr_rules_json.rule_obj_end:
    mov x0, x28
    mov w1, #125
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err

    add x0, x28, #16
    call dnr_insert_rule
    ldr x14, [x28, #88]
    add x14, x14, #1
    str x14, [x28, #88]

    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne parse_dnr_rules_json.done_arr
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b parse_dnr_rules_json.rule_loop

parse_dnr_rules_json.done_arr:
    mov x0, x28
    mov w1, #93
    call json_expect_char
    cbz w8, parse_dnr_rules_json.err
    ldr x8, [x28, #88]
    b parse_dnr_rules_json.ret
parse_dnr_rules_json.err:
    mov x8, #-1
parse_dnr_rules_json.ret:
    add x28, x28, #688
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Manifest V3 Loader: ext_load_one_dir(rdi=dir_ptr, esi=dir_len) -> rax (0/-1)
// ============================================================================
ext_load_one_dir:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack layout:
//   [rsp + 0   .. 15 ] : JsonCtx
//   [rsp + 16  .. 23 ] : dir_ptr
//   [rsp + 24  .. 31 ] : dir_len (qword)
//   [rsp + 32  .. 39 ] : manifest_buf ptr
//   [rsp + 40  .. 47 ] : manifest_len
//   [rsp + 48  .. 55 ] : manifest_version (i64)
//   [rsp + 56  .. 63 ] : ext_ptr
//   [rsp + 64  .. 67 ] : orig_cs_count
//   [rsp + 68  .. 71 ] : orig_dnr_count
//   [rsp + 72  .. 79 ] : tmp_ptr
//   [rsp + 80  .. 87 ] : tmp_len / tmp_int
//   [rsp + 88  .. 91 ] : enabled flag
//   [rsp + 92  .. 95 ] : rule_path_len
//   [rsp + 96  .. 607] : path_buf (512 bytes)
//   [rsp + 608 .. 1119]: str_buf (512 bytes)
//   [rsp + 1120.. 1183]: key_buf (64 bytes)
//   [rsp + 1184.. 1439]: rule_path_buf (256 bytes)
    sub x28, x28, #1456

    adrp x16, g_ext_count
    ldr w8, [x16, :lo12:g_ext_count]
    cmp w8, #8    // cmp eax, EXT_MAX
    b.hs ext_load_one_dir.fail_early

    str x0, [x28, #16]
    str x1, [x28, #24]
    str xzr, [x28, #32]
    str xzr, [x28, #40]
    str xzr, [x28, #48]
    adrp x16, g_cs_count
    ldr w8, [x16, :lo12:g_cs_count]
    str w8, [x28, #64]
    adrp x16, g_dnr_count
    ldr w8, [x16, :lo12:g_dnr_count]
    str w8, [x28, #68]

// Point to next ExtInfo slot and zero it
    adrp x16, g_ext_count
    ldr w8, [x16, :lo12:g_ext_count]
    lsl w8, w8, #6
    adrp x19, g_exts
    add x19, x19, :lo12:g_exts
    add x19, x19, x8
    str x19, [x28, #56]
    mov x0, x19
    mov w1, #64    // mov esi, EXT_SIZE
    call mem_zero

// Store dir string in arena
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    ldr x1, [x28, #16]
    ldr x2, [x28, #24]
    call arena_strdup
    str x8, [x19, #40]    // mov [rbx + EXT_DIR_PTR], rax
    ldr w8, [x28, #24]
    str w8, [x19, #48]    // mov [rbx + EXT_DIR_LEN], eax

// Build <dir>/manifest.json
    ldr x0, [x28, #16]
    ldr w1, [x28, #24]
    adrp x2, s_manifest_json
    add x2, x2, :lo12:s_manifest_json
    mov w3, #13
    add x4, x28, #96
    mov w5, #512
    call ext_build_path
    cmp x8, #0
    b.mi ext_load_one_dir.fail_rollback

// Read manifest.json into temporary pages
    add x0, x28, #96
    mov w1, #0    // 0 = pages
    add x2, x28, #32
    add x3, x28, #40
    call ext_read_file_raw
    cmp x8, #0
    b.mi ext_load_one_dir.fail_rollback

// Init JsonCtx
    ldr x8, [x28, #32]
    str x8, [x28]    // mov [rsp + JCTX_CUR], rax
    ldr x15, [x28, #40]
    add x8, x8, x15
    str x8, [x28, #8]    // mov [rsp + JCTX_END], rax

// Expect top-level '{'
    mov x0, x28
    mov w1, #123
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free

    mov x0, x28
    call json_skip_ws
    cmp w8, #125
    b.eq ext_load_one_dir.top_end

ext_load_one_dir.top_kv:
    mov x0, x28
    add x1, x28, #1120
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x21, x8

    mov x0, x28
    mov w1, #58
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free

// "manifest_version"
    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_manifest_version
    add x2, x2, :lo12:s_k_manifest_version
    mov w3, #16
    call str_eq
    cbnz w8, ext_load_one_dir.m_ver

// "name"
    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_name
    add x2, x2, :lo12:s_k_name
    mov w3, #4
    call str_eq
    cbnz w8, ext_load_one_dir.m_name

// "version"
    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_version
    add x2, x2, :lo12:s_k_version
    mov w3, #7
    call str_eq
    cbnz w8, ext_load_one_dir.m_version

// "permissions"
    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_permissions
    add x2, x2, :lo12:s_k_permissions
    mov w3, #11
    call str_eq
    cbnz w8, ext_load_one_dir.m_perms

// "content_scripts"
    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_content_scripts
    add x2, x2, :lo12:s_k_content_scripts
    mov w3, #15
    call str_eq
    cbnz w8, ext_load_one_dir.m_cs

// "declarative_net_request"
    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_dnr
    add x2, x2, :lo12:s_k_dnr
    mov w3, #23
    call str_eq
    cbnz w8, ext_load_one_dir.m_dnr

// Skip unknown keys (description, host_permissions, icons, etc.)
    mov x0, x28
    call json_skip_value
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.top_next

ext_load_one_dir.m_ver:
    mov x0, x28
    add x1, x28, #48
    call json_parse_int
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.top_next

ext_load_one_dir.m_name:
    mov x0, x28
    add x1, x28, #608
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x22, x8
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    add x1, x28, #608
    mov x2, x22
    call arena_strdup
    ldr x19, [x28, #56]
    str x8, [x19]    // mov [rbx + EXT_NAME_PTR], rax
    str w22, [x19, #8]    // mov [rbx + EXT_NAME_LEN], r13d
    b ext_load_one_dir.top_next

ext_load_one_dir.m_version:
    mov x0, x28
    add x1, x28, #608
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x22, x8
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    add x1, x28, #608
    mov x2, x22
    call arena_strdup
    ldr x19, [x28, #56]
    str x8, [x19, #16]    // mov [rbx + EXT_VER_PTR], rax
    str w22, [x19, #12]    // mov [rbx + EXT_VER_LEN], r13d
    b ext_load_one_dir.top_next

ext_load_one_dir.m_perms:
    mov x0, x28
    mov w1, #91
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    mov x0, x28
    call json_skip_ws
    cmp w8, #93
    b.eq ext_load_one_dir.mp_end
ext_load_one_dir.mp_loop:
    mov x0, x28
    add x1, x28, #608
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x22, x8
    ldr x19, [x28, #56]

    add x0, x28, #608
    mov x1, x22
    adrp x2, s_v_dnr_perm
    add x2, x2, :lo12:s_v_dnr_perm
    mov w3, #21
    call str_eq
    cbz w8, ext_load_one_dir.mp_st
    ldr w14, [x19, #24]    // or dword [rbx + EXT_PERMS], 1
    orr w14, w14, #0x1
    str w14, [x19, #24]
    b ext_load_one_dir.mp_next
ext_load_one_dir.mp_st:
    add x0, x28, #608
    mov x1, x22
    adrp x2, s_v_storage_perm
    add x2, x2, :lo12:s_v_storage_perm
    mov w3, #7
    call str_eq
    cbz w8, ext_load_one_dir.mp_at
    ldr w14, [x19, #24]    // or dword [rbx + EXT_PERMS], 2
    orr w14, w14, #0x2
    str w14, [x19, #24]
    b ext_load_one_dir.mp_next
ext_load_one_dir.mp_at:
    add x0, x28, #608
    mov x1, x22
    adrp x2, s_v_activetab_perm
    add x2, x2, :lo12:s_v_activetab_perm
    mov w3, #9
    call str_eq
    cbz w8, ext_load_one_dir.mp_sc
    ldr w14, [x19, #24]    // or dword [rbx + EXT_PERMS], 4
    orr w14, w14, #0x4
    str w14, [x19, #24]
    b ext_load_one_dir.mp_next
ext_load_one_dir.mp_sc:
    add x0, x28, #608
    mov x1, x22
    adrp x2, s_v_scripting_perm
    add x2, x2, :lo12:s_v_scripting_perm
    mov w3, #9
    call str_eq
    cbz w8, ext_load_one_dir.mp_next
    ldr w14, [x19, #24]    // or dword [rbx + EXT_PERMS], 8
    orr w14, w14, #0x8
    str w14, [x19, #24]
ext_load_one_dir.mp_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.mp_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.mp_loop
ext_load_one_dir.mp_end:
    mov x0, x28
    mov w1, #93
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.top_next

// ---- Parse "content_scripts": [ { matches, css, js, run_at }, ... ] ----
ext_load_one_dir.m_cs:
    mov x0, x28
    mov w1, #91
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    mov x0, x28
    call json_skip_ws
    cmp w8, #93
    b.eq ext_load_one_dir.cs_arr_end
ext_load_one_dir.cs_item:
    adrp x16, g_cs_count
    ldr w8, [x16, :lo12:g_cs_count]
    cmp w8, #32    // cmp eax, EXT_MAX_CS
    b.lo ext_load_one_dir.cs_alloc_slot
// Full: skip object
    mov x0, x28
    call json_skip_value
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.cs_arr_next
ext_load_one_dir.cs_alloc_slot:
    mov x13, #320    // imul rax, rax, CS_SIZE
    mul x8, x8, x13
    adrp x23, g_cs
    add x23, x23, :lo12:g_cs
    add x23, x23, x8    // r14 = ContentScript*
    mov x0, x23
    mov w1, #320    // mov esi, CS_SIZE
    call mem_zero
    adrp x16, g_ext_count
    ldr w8, [x16, :lo12:g_ext_count]
    str w8, [x23]    // mov [r14 + CS_EXT_IDX], eax
    mov w14, #1    // mov dword [r14 + CS_RUN_AT], 1  ; default document_end
    str w14, [x23, #4]

    mov x0, x28
    mov w1, #123
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    mov x0, x28
    call json_skip_ws
    cmp w8, #125
    b.eq ext_load_one_dir.cs_obj_end
ext_load_one_dir.cs_kv:
    mov x0, x28
    add x1, x28, #1120
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x21, x8
    mov x0, x28
    mov w1, #58
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free

    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_matches
    add x2, x2, :lo12:s_k_matches
    mov w3, #7
    call str_eq
    cbnz w8, ext_load_one_dir.cs_matches

    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_css
    add x2, x2, :lo12:s_k_css
    mov w3, #3
    call str_eq
    cbnz w8, ext_load_one_dir.cs_css

    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_js
    add x2, x2, :lo12:s_k_js
    mov w3, #2
    call str_eq
    cbnz w8, ext_load_one_dir.cs_js

    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_run_at
    add x2, x2, :lo12:s_k_run_at
    mov w3, #6
    call str_eq
    cbnz w8, ext_load_one_dir.cs_run_at

    mov x0, x28
    call json_skip_value
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.cs_kv_next

ext_load_one_dir.cs_matches:
    mov x0, x28
    mov w1, #91
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    mov x0, x28
    call json_skip_ws
    cmp w8, #93
    b.eq ext_load_one_dir.csm_end
ext_load_one_dir.csm_loop:
    mov x0, x28
    add x1, x28, #608
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x22, x8
    ldr w8, [x23, #8]    // mov eax, [r14 + CS_MATCH_CNT]
    cmp w8, #8    // cmp eax, EXT_MAX_CS_MATCHES
    b.hs ext_load_one_dir.csm_next
    adrp x0, g_ext_arena
    add x0, x0, :lo12:g_ext_arena
    add x1, x28, #608
    mov x2, x22
    call arena_strdup
    ldr w3, [x23, #8]    // mov ecx, [r14 + CS_MATCH_CNT]
    add x16, x23, x3, lsl #3    // mov [r14 + CS_MATCH_PTRS + rcx * 8], rax
    str x8, [x16, #24]
    add x16, x23, x3, lsl #2    // mov [r14 + CS_MATCH_LENS + rcx * 4], r13d
    str w22, [x16, #88]
    ldr w14, [x23, #8]    // inc dword [r14 + CS_MATCH_CNT]
    add w14, w14, #1
    str w14, [x23, #8]
ext_load_one_dir.csm_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.csm_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.csm_loop
ext_load_one_dir.csm_end:
    mov x0, x28
    mov w1, #93
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.cs_kv_next

ext_load_one_dir.cs_css:
    mov x0, x28
    mov w1, #91
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    mov x0, x28
    call json_skip_ws
    cmp w8, #93
    b.eq ext_load_one_dir.csc_end
ext_load_one_dir.csc_loop:
    mov x0, x28
    add x1, x28, #608
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x22, x8
    ldr w14, [x23, #12]    // cmp dword [r14 + CS_CSS_CNT], EXT_MAX_CS_FILES
    cmp w14, #8
    b.hs ext_load_one_dir.csc_next
// Build <dir>/<css_file> and read into mmap arena
    ldr x0, [x28, #16]
    ldr w1, [x28, #24]
    add x2, x28, #608
    mov w3, w22
    add x4, x28, #96
    mov w5, #512
    call ext_build_path
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    add x0, x28, #96
    mov w1, #1    // into mmap arena
    add x2, x28, #72
    add x3, x28, #80
    call ext_read_file_raw
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    ldr w3, [x23, #12]    // mov ecx, [r14 + CS_CSS_CNT]
    ldr x8, [x28, #72]
    add x16, x23, x3, lsl #3    // mov [r14 + CS_CSS_PTRS + rcx * 8], rax
    str x8, [x16, #120]
    ldr w8, [x28, #80]
    add x16, x23, x3, lsl #2    // mov [r14 + CS_CSS_LENS + rcx * 4], eax
    str w8, [x16, #184]
    ldr w14, [x23, #12]    // inc dword [r14 + CS_CSS_CNT]
    add w14, w14, #1
    str w14, [x23, #12]
ext_load_one_dir.csc_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.csc_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.csc_loop
ext_load_one_dir.csc_end:
    mov x0, x28
    mov w1, #93
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.cs_kv_next

ext_load_one_dir.cs_js:
    mov x0, x28
    mov w1, #91
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    mov x0, x28
    call json_skip_ws
    cmp w8, #93
    b.eq ext_load_one_dir.csj_end
ext_load_one_dir.csj_loop:
    mov x0, x28
    add x1, x28, #608
    mov w2, #512
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x22, x8
    ldr w14, [x23, #16]    // cmp dword [r14 + CS_JS_CNT], EXT_MAX_CS_FILES
    cmp w14, #8
    b.hs ext_load_one_dir.csj_next
    ldr x0, [x28, #16]
    ldr w1, [x28, #24]
    add x2, x28, #608
    mov w3, w22
    add x4, x28, #96
    mov w5, #512
    call ext_build_path
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    add x0, x28, #96
    mov w1, #1    // into mmap arena
    add x2, x28, #72
    add x3, x28, #80
    call ext_read_file_raw
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    ldr w3, [x23, #16]    // mov ecx, [r14 + CS_JS_CNT]
    ldr x8, [x28, #72]
    add x16, x23, x3, lsl #3    // mov [r14 + CS_JS_PTRS + rcx * 8], rax
    str x8, [x16, #216]
    ldr w8, [x28, #80]
    add x16, x23, x3, lsl #2    // mov [r14 + CS_JS_LENS + rcx * 4], eax
    str w8, [x16, #280]
    ldr w14, [x23, #16]    // inc dword [r14 + CS_JS_CNT]
    add w14, w14, #1
    str w14, [x23, #16]
ext_load_one_dir.csj_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.csj_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.csj_loop
ext_load_one_dir.csj_end:
    mov x0, x28
    mov w1, #93
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.cs_kv_next

ext_load_one_dir.cs_run_at:
    mov x0, x28
    add x1, x28, #608
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x22, x8
    add x0, x28, #608
    mov x1, x22
    adrp x2, s_v_doc_start
    add x2, x2, :lo12:s_v_doc_start
    mov w3, #14
    call str_eq
    cbz w8, ext_load_one_dir.ra_idle
    str wzr, [x23, #4]    // mov dword [r14 + CS_RUN_AT], 0
    b ext_load_one_dir.cs_kv_next
ext_load_one_dir.ra_idle:
    add x0, x28, #608
    mov x1, x22
    adrp x2, s_v_doc_idle
    add x2, x2, :lo12:s_v_doc_idle
    mov w3, #13
    call str_eq
    cbz w8, ext_load_one_dir.cs_kv_next
    mov w14, #2    // mov dword [r14 + CS_RUN_AT], 2
    str w14, [x23, #4]

ext_load_one_dir.cs_kv_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.cs_obj_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.cs_kv
ext_load_one_dir.cs_obj_end:
    mov x0, x28
    mov w1, #125
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    adrp x16, g_cs_count
    ldr w14, [x16, :lo12:g_cs_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_cs_count]
    ldr x19, [x28, #56]
    ldr w14, [x19, #32]    // inc dword [rbx + EXT_CS_COUNT]
    add w14, w14, #1
    str w14, [x19, #32]
ext_load_one_dir.cs_arr_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.cs_arr_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.cs_item
ext_load_one_dir.cs_arr_end:
    mov x0, x28
    mov w1, #93
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.top_next

// ---- Parse "declarative_net_request": { "rule_resources": [ { "path": ..., "enabled": ... } ] } ----
ext_load_one_dir.m_dnr:
    mov x0, x28
    mov w1, #123
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    mov x0, x28
    call json_skip_ws
    cmp w8, #125
    b.eq ext_load_one_dir.dnr_end
ext_load_one_dir.dnr_kv:
    mov x0, x28
    add x1, x28, #1120
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x21, x8
    mov x0, x28
    mov w1, #58
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free

    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_rule_resources
    add x2, x2, :lo12:s_k_rule_resources
    mov w3, #14
    call str_eq
    cbnz w8, ext_load_one_dir.dnr_rr

    mov x0, x28
    call json_skip_value
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.dnr_next

ext_load_one_dir.dnr_rr:
    mov x0, x28
    mov w1, #91
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    mov x0, x28
    call json_skip_ws
    cmp w8, #93
    b.eq ext_load_one_dir.rr_end
ext_load_one_dir.rr_item:
    mov w14, #1    // enabled = 1
    str w14, [x28, #88]
    str wzr, [x28, #92]    // rule_path_len = 0
    mov x0, x28
    mov w1, #123
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free
    mov x0, x28
    call json_skip_ws
    cmp w8, #125
    b.eq ext_load_one_dir.rr_obj_end
ext_load_one_dir.rr_kv:
    mov x0, x28
    add x1, x28, #1120
    mov w2, #64
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    mov x21, x8
    mov x0, x28
    mov w1, #58
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free

    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_path
    add x2, x2, :lo12:s_k_path
    mov w3, #4
    call str_eq
    cbnz w8, ext_load_one_dir.rr_path

    add x0, x28, #1120
    mov x1, x21
    adrp x2, s_k_enabled
    add x2, x2, :lo12:s_k_enabled
    mov w3, #7
    call str_eq
    cbnz w8, ext_load_one_dir.rr_enabled

    mov x0, x28
    call json_skip_value
    cbz w8, ext_load_one_dir.fail_free
    b ext_load_one_dir.rr_kv_next

ext_load_one_dir.rr_path:
    mov x0, x28
    add x1, x28, #1184
    mov w2, #256
    call json_parse_string
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    str w8, [x28, #92]
    b ext_load_one_dir.rr_kv_next

ext_load_one_dir.rr_enabled:
    mov x0, x28
    add x1, x28, #88
    call json_parse_bool
    cbz w8, ext_load_one_dir.fail_free

ext_load_one_dir.rr_kv_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.rr_obj_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.rr_kv

ext_load_one_dir.rr_obj_end:
    mov x0, x28
    mov w1, #125
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free

// Load rules file if enabled && path_len > 0
    ldr w14, [x28, #88]
    cbz w14, ext_load_one_dir.rr_next
    ldr w3, [x28, #92]
    cbz w3, ext_load_one_dir.rr_next

    ldr x0, [x28, #16]
    ldr w1, [x28, #24]
    add x2, x28, #1184
    add x4, x28, #96
    mov w5, #512
    call ext_build_path
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free

    add x0, x28, #96
    mov w1, #0    // temporary pages
    add x2, x28, #72
    add x3, x28, #80
    call ext_read_file_raw
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free

    ldr x0, [x28, #72]
    ldr x1, [x28, #80]
    call parse_dnr_rules_json
    mov x24, x8
    ldr x0, [x28, #72]
    ldr x1, [x28, #80]
    add x1, x1, #1
    call mem_free_pages
    mov x8, x24
    cmp x8, #0
    b.mi ext_load_one_dir.fail_free
    ldr x19, [x28, #56]
    ldr w14, [x19, #28]    // add [rbx + EXT_RULE_COUNT], eax
    add w14, w14, w8
    str w14, [x19, #28]

ext_load_one_dir.rr_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.rr_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.rr_item
ext_load_one_dir.rr_end:
    mov x0, x28
    mov w1, #93
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free

ext_load_one_dir.dnr_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.dnr_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.dnr_kv
ext_load_one_dir.dnr_end:
    mov x0, x28
    mov w1, #125
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free

ext_load_one_dir.top_next:
    mov x0, x28
    call json_skip_ws
    cmp w8, #44
    b.ne ext_load_one_dir.top_end
    ldr x14, [x28]    // inc qword [rsp + JCTX_CUR]
    add x14, x14, #1
    str x14, [x28]
    b ext_load_one_dir.top_kv

ext_load_one_dir.top_end:
    mov x0, x28
    mov w1, #125
    call json_expect_char
    cbz w8, ext_load_one_dir.fail_free

// Free manifest.json buffer
    ldr x0, [x28, #32]
    ldr x1, [x28, #40]
    add x1, x1, #1
    call mem_free_pages
    str xzr, [x28, #32]

// Enforce Manifest V3!
    ldr x14, [x28, #48]
    cmp x14, #3
    b.ne ext_load_one_dir.fail_rollback

// Commit extension slot
    ldr x19, [x28, #56]
    mov w14, #1    // mov dword [rbx + EXT_ACTIVE], 1
    str w14, [x19, #36]
    adrp x16, g_ext_count
    ldr w14, [x16, :lo12:g_ext_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_ext_count]
    mov w8, #0
    b ext_load_one_dir.ret

ext_load_one_dir.fail_free:
    ldr x0, [x28, #32]
    cbz x0, ext_load_one_dir.fail_rollback
    ldr x1, [x28, #40]
    add x1, x1, #1
    call mem_free_pages
ext_load_one_dir.fail_rollback:
    ldr w8, [x28, #64]
    adrp x16, g_cs_count
    str w8, [x16, :lo12:g_cs_count]
    ldr w8, [x28, #68]
    adrp x16, g_dnr_count
    str w8, [x16, :lo12:g_dnr_count]
ext_load_one_dir.fail_early:
    mov x8, #-1
ext_load_one_dir.ret:
    add x28, x28, #1456
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// ext_load_dir(rdi=dir_path_cstr) -> rax (0 ok, -1 err)
// Supports single path or comma-separated list of extension directories.
// ============================================================================
ext_load_dir:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #520    // segment buffer [rsp..511]

    cbz x0, ext_load_dir.err
    mov x21, x0

// Auto-init arena if ext_init() was not called yet
    adrp x8, g_ext_arena
    add x8, x8, :lo12:g_ext_arena
    // cmp qword [rax + ARENA_BASE], 0
    ldr x14, [x8]
    cbnz x14, ext_load_dir.arena_ready
    call ext_init
ext_load_dir.arena_ready:
    mov w23, #0    // loaded_any = 0

ext_load_dir.seg_loop:
// Skip leading spaces / commas
ext_load_dir.skip_lead:
    ldrb w8, [x21]
    and w14, w8, #0xff
    cbz w14, ext_load_dir.finish
    and w14, w8, #0xff
    cmp w14, #44
    b.eq ext_load_dir.sl_inc
    and w14, w8, #0xff
    cmp w14, #32
    b.eq ext_load_dir.sl_inc
    and w14, w8, #0xff
    cmp w14, #9
    b.eq ext_load_dir.sl_inc
    b ext_load_dir.scan_seg
ext_load_dir.sl_inc:
    add x21, x21, #1
    b ext_load_dir.skip_lead

ext_load_dir.scan_seg:
    mov x19, x21    // seg_start
ext_load_dir.find_end:
    ldrb w8, [x21]
    and w14, w8, #0xff
    cbz w14, ext_load_dir.have_seg
    and w14, w8, #0xff
    cmp w14, #44
    b.eq ext_load_dir.have_seg
    add x21, x21, #1
    b ext_load_dir.find_end

ext_load_dir.have_seg:
    mov x22, x21
    sub x22, x22, x19    // seg_len
// Trim trailing spaces
ext_load_dir.trim_end:
    cbz x22, ext_load_dir.seg_loop
    add x16, x19, x22
    ldrb w8, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq ext_load_dir.te_dec
    and w14, w8, #0xff
    cmp w14, #9
    b.eq ext_load_dir.te_dec
    b ext_load_dir.copy_seg
ext_load_dir.te_dec:
    sub x22, x22, #1
    b ext_load_dir.trim_end

ext_load_dir.copy_seg:
    cmp x22, #511
    b.hs ext_load_dir.err
    mov x0, x28
    mov x1, x19
    mov x2, x22
    call mem_copy
    strb wzr, [x28, x22]

    mov x0, x28
    mov w1, w22
    call ext_load_one_dir
    cmp x8, #0
    b.mi ext_load_dir.err
    mov w23, #1
    b ext_load_dir.seg_loop

ext_load_dir.finish:
    cbz w23, ext_load_dir.err
    mov w8, #0
    b ext_load_dir.ret
ext_load_dir.err:
    mov x8, #-1
ext_load_dir.ret:
    add x28, x28, #520
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Ultra-Fast declarativeNetRequest Matcher
// ============================================================================

// dnr_match_at(rdi=url_lc, esi=url_len, edx=u_pos, rcx=pat, r8d=pat_len, r9d=flags) -> eax (1/0)
// Iterative O(N) wildcard + '^' separator + end-anchor matcher.
dnr_match_at:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
// rdi = url_lc, esi = url_len, edx = u, rcx = pat, r8d = pat_len, r9d = flags
    mov w9, #0    // p = 0
    mov w10, #-1    // star_p = -1
    mov w19, #0    // star_u = 0

dnr_match_at.loop:
    cmp w9, w4
    b.hs dnr_match_at.pat_done
    ldrb w8, [x3, x9]
    and w14, w8, #0xff
    cmp w14, #42
    b.eq dnr_match_at.got_star
    and w14, w8, #0xff
    cmp w14, #94
    b.eq dnr_match_at.got_sep
// Literal char match
    cmp w2, w1
    b.hs dnr_match_at.backtrack
    and w14, w8, #0xff
    ldrb w15, [x0, x2]
    cmp w14, w15
    b.ne dnr_match_at.backtrack
    add w2, w2, #1
    add w9, w9, #1
    b dnr_match_at.loop

dnr_match_at.got_star:
    add w9, w9, #1
    mov w10, w9    // star_p = p + 1
    mov w19, w2    // star_u = u
    b dnr_match_at.loop

dnr_match_at.got_sep:
    cmp w2, w1
    b.hs dnr_match_at.sep_eof
    ldrb w8, [x0, x2]
// Inline is_sep check for maximum speed
    and w14, w8, #0xff
    cmp w14, #97
    b.lo dnr_match_at.s_num
    and w14, w8, #0xff
    cmp w14, #122
    b.ls dnr_match_at.backtrack
    b dnr_match_at.sep_ok
dnr_match_at.s_num:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo dnr_match_at.s_sym
    and w14, w8, #0xff
    cmp w14, #57
    b.ls dnr_match_at.backtrack
dnr_match_at.s_sym:
    and w14, w8, #0xff
    cmp w14, #95
    b.eq dnr_match_at.backtrack
    and w14, w8, #0xff
    cmp w14, #45
    b.eq dnr_match_at.backtrack
    and w14, w8, #0xff
    cmp w14, #46
    b.eq dnr_match_at.backtrack
    and w14, w8, #0xff
    cmp w14, #37
    b.eq dnr_match_at.backtrack
dnr_match_at.sep_ok:
    add w2, w2, #1
dnr_match_at.sep_eof:
    add w9, w9, #1
    b dnr_match_at.loop

dnr_match_at.pat_done:
    tst w5, #0x4    // test r9d, DNR_F_END_ANCHOR
    b.eq dnr_match_at.match_yes
    cmp w2, w1
    b.eq dnr_match_at.match_yes
// Fall through to backtrack if star available

dnr_match_at.backtrack:
    cmp w10, #0
    b.lt dnr_match_at.match_no
    cmp w19, w1
    b.hs dnr_match_at.match_no
    add w19, w19, #1
    mov w2, w19
    mov w9, w10
    b dnr_match_at.loop

dnr_match_at.match_yes:
    mov w8, #1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
dnr_match_at.match_no:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// ext_check_request(rdi=url_ptr, esi=url_len, edx=res_type,
//                   rcx=redirect_out_buf, r8d=redirect_cap) -> eax
//
// res_type: 0=main_frame, 1=stylesheet, 2=script, 3=image, 4=xhr, 5=other
// Returns:
//   0 = allow
//   1 = BLOCK (increments g_ext_blocked_count)
//   2 = REDIRECT (writes NUL-terminated URL to redirect_out_buf, len in edx)
//   3 = allow with header modification
// ============================================================================
ext_check_request:
// Fast exit when no rules loaded
    adrp x16, g_dnr_count
    ldr w14, [x16, :lo12:g_dnr_count]
    cbz w14, ext_check_request.ret_allow_fast
    cbz x0, ext_check_request.ret_allow_fast
    cmp w1, #0
    b.le ext_check_request.ret_allow_fast

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack layout:
//   [rsp + 0   .. 1023]: url_lc (lowercased URL)
//   [rsp + 1024.. 1031]: redirect_out_buf
//   [rsp + 1032.. 1035]: redirect_cap
//   [rsp + 1036.. 1039]: res_type_bit
//   [rsp + 1040.. 1043]: host_start
//   [rsp + 1044.. 1047]: host_end
//   [rsp + 1048.. 1051]: url_len
    sub x28, x28, #1072

    str x3, [x28, #1024]
    str w4, [x28, #1032]
    cmp w2, #31
    b.ls ext_check_request.rt_ok
    mov w2, #5
ext_check_request.rt_ok:
    str w2, [x28, #1036]

    cmp w1, #1023
    b.ls ext_check_request.ulen_ok
    mov w1, #1023
ext_check_request.ulen_ok:
    str w1, [x28, #1048]

// Lowercase URL once + locate "://" and host [host_start .. host_end)
    mov w3, #0
    mov w9, #-1    // host_start
ext_check_request.lc_url:
    cmp w3, w1
    b.hs ext_check_request.lc_url_done
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #65
    b.lo ext_check_request.lcu_st
    and w14, w8, #0xff
    cmp w14, #90
    b.hi ext_check_request.lcu_st
    add w14, w8, #32
    bfi x8, x14, #0, #8
ext_check_request.lcu_st:
    strb w8, [x28, x3]
    add w3, w3, #1
    b ext_check_request.lc_url
ext_check_request.lc_url_done:
    strb wzr, [x28, x1]

// Find "://"
    mov w3, #0
    sub w2, w1, #3
ext_check_request.find_scheme:
    cmp w3, w2
    b.gt ext_check_request.no_scheme
    ldrb w14, [x28, x3]
    cmp w14, #58
    b.ne ext_check_request.fs_inc
    add x16, x28, x3
    ldrh w14, [x16, #1]
    mov w13, #12079
    cmp w14, w13
    b.ne ext_check_request.fs_inc
    add w9, w3, #3    // host_start
    b ext_check_request.find_host_end
ext_check_request.fs_inc:
    add w3, w3, #1
    b ext_check_request.find_scheme
ext_check_request.no_scheme:
    mov w9, #0
ext_check_request.find_host_end:
    mov w3, w9
ext_check_request.fhe_loop:
    cmp w3, w1
    b.hs ext_check_request.fhe_done
    ldrb w8, [x28, x3]
    and w14, w8, #0xff
    cmp w14, #47
    b.eq ext_check_request.fhe_done
    and w14, w8, #0xff
    cmp w14, #63
    b.eq ext_check_request.fhe_done
    and w14, w8, #0xff
    cmp w14, #35
    b.eq ext_check_request.fhe_done
    and w14, w8, #0xff
    cmp w14, #58
    b.eq ext_check_request.fhe_done
    and w14, w8, #0xff
    cmp w14, #64
    b.ne ext_check_request.fhe_inc
    add w9, w3, #1    // skip userinfo@
ext_check_request.fhe_inc:
    add w3, w3, #1
    b ext_check_request.fhe_loop
ext_check_request.fhe_done:
    str w9, [x28, #1040]    // host_start
    str w3, [x28, #1044]    // host_end

// Evaluate rules in priority order (0 .. g_dnr_count - 1)
    mov w19, #0    // rule_idx = 0
    adrp x16, g_dnr_count
    ldr w23, [x16, :lo12:g_dnr_count]
    adrp x24, g_dnr_rules
    add x24, x24, :lo12:g_dnr_rules
    ldr w22, [x28, #1036]    // res_type bit

ext_check_request.rule_loop:
    cmp w19, w23
    b.hs ext_check_request.allow_exit

    mov w8, w19
    lsl w8, w8, #6
    add x21, x24, x8    // r12 = DnrRule*

// Check resourceType bitmask
    ldr w8, [x21, #12]    // mov eax, [r12 + DNR_RES_MASK]
    lsr w15, w8, w22
    and w15, w15, #1
    negs wzr, w15
    b.hs ext_check_request.next_rule

    ldr w4, [x21, #20]    // mov r8d, [r12 + DNR_FILTER_LEN]
    cbz w4, ext_check_request.rule_matched    // empty urlFilter matches all

    ldr x3, [x21, #24]    // mov rcx, [r12 + DNR_FILTER_PTR]
    ldr w5, [x21, #16]    // mov r9d, [r12 + DNR_FLAGS]

// ---- Fast Path: DNR_F_FAST_DOMAIN ("||domain^") ----
    tst w5, #0x8    // test r9d, DNR_F_FAST_DOMAIN
    b.eq ext_check_request.chk_domain_anchor
    ldr w8, [x28, #1044]    // host_end
    ldr w2, [x28, #1040]    // host_start
    sub w8, w8, w2    // host_len
    cmp w8, w4
    b.lo ext_check_request.next_rule
    sub w8, w8, w4    // offset within host
    add w2, w2, w8    // start idx in rsp
// If offset > 0, preceding char must be '.'
    cbz w8, ext_check_request.fd_cmp
    add x16, x28, x2
    ldrb w14, [x16, #-1]
    cmp w14, #46
    b.ne ext_check_request.next_rule
ext_check_request.fd_cmp:
// Compare r8d bytes: [rsp + rdx] vs [rcx]
    mov w8, #0
ext_check_request.fd_loop:
    cmp w8, w4
    b.hs ext_check_request.rule_matched
    ldrb w14, [x28, x2]
    bfi x9, x14, #0, #8
    and w14, w9, #0xff
    ldrb w15, [x3, x8]
    cmp w14, w15
    b.ne ext_check_request.next_rule
    add x2, x2, #1
    add x8, x8, #1
    b ext_check_request.fd_loop

ext_check_request.chk_domain_anchor:
    tst w5, #0x1    // test r9d, DNR_F_DOMAIN_ANCHOR
    b.eq ext_check_request.chk_start_anchor
// Try host_start and after each '.' in [host_start .. host_end)
    ldr w2, [x28, #1040]    // pos = host_start
    ldr w9, [x28, #1044]    // host_end
ext_check_request.dom_try:
    cmp w2, w9
    b.hs ext_check_request.next_rule
    stp x9, x2, [x28, #-16]!
    mov x0, x28
    add x0, x0, #16    // url_lc
    ldr w1, [x28, #1064]
    ldr x3, [x21, #24]    // mov rcx, [r12 + DNR_FILTER_PTR]
    ldr w4, [x21, #20]    // mov r8d, [r12 + DNR_FILTER_LEN]
    ldr w5, [x21, #16]    // mov r9d, [r12 + DNR_FLAGS]
    call dnr_match_at
    ldp x9, x2, [x28], #16
    cbnz w8, ext_check_request.rule_matched
// Advance edx past next '.' inside host
ext_check_request.dom_dot:
    cmp w2, w9
    b.hs ext_check_request.next_rule
    ldrb w8, [x28, x2]
    add w2, w2, #1
    and w14, w8, #0xff
    cmp w14, #46
    b.eq ext_check_request.dom_try
    b ext_check_request.dom_dot

ext_check_request.chk_start_anchor:
    tst w5, #0x2    // test r9d, DNR_F_START_ANCHOR
    b.eq ext_check_request.unanchored
    mov x0, x28
    ldr w1, [x28, #1048]
    mov w2, #0
    call dnr_match_at
    cbnz w8, ext_check_request.rule_matched
    b ext_check_request.next_rule

ext_check_request.unanchored:
// Scan positions in url_lc; skip quickly using first pattern byte if literal
    ldrb w9, [x3]    // first char of pattern
    mov w2, #0    // pos = 0
    ldr w1, [x28, #1048]    // url_len
ext_check_request.ua_loop:
    cmp w2, w1
    b.hs ext_check_request.next_rule
    and w14, w9, #0xff
    cmp w14, #42
    b.eq ext_check_request.ua_try
    and w14, w9, #0xff
    cmp w14, #94
    b.eq ext_check_request.ua_try
    ldrb w14, [x28, x2]
    and w15, w9, #0xff
    cmp w14, w15
    b.ne ext_check_request.ua_inc
ext_check_request.ua_try:
    stp x9, x2, [x28, #-16]!
    mov x0, x28
    add x0, x0, #16
    ldr w1, [x28, #1064]
    ldr x3, [x21, #24]    // mov rcx, [r12 + DNR_FILTER_PTR]
    ldr w4, [x21, #20]    // mov r8d, [r12 + DNR_FILTER_LEN]
    ldr w5, [x21, #16]    // mov r9d, [r12 + DNR_FLAGS]
    call dnr_match_at
    ldp x9, x2, [x28], #16
    cbnz w8, ext_check_request.rule_matched
    ldr w1, [x28, #1048]
ext_check_request.ua_inc:
    add w2, w2, #1
    b ext_check_request.ua_loop

ext_check_request.next_rule:
    add w19, w19, #1
    b ext_check_request.rule_loop

ext_check_request.rule_matched:
    ldr w8, [x21, #8]    // mov eax, [r12 + DNR_ACTION]
    cmp w8, #1    // cmp eax, DNR_ACT_BLOCK
    b.eq ext_check_request.do_block
    cmp w8, #2    // cmp eax, DNR_ACT_REDIRECT
    b.eq ext_check_request.do_redirect
    cmp w8, #3    // cmp eax, DNR_ACT_MODHDR
    b.eq ext_check_request.do_modhdr
// DNR_ACT_ALLOW
    mov w8, #0
    b ext_check_request.done

ext_check_request.do_block:
    adrp x16, g_ext_blocked_count
    ldr w14, [x16, :lo12:g_ext_blocked_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_ext_blocked_count]
    mov w8, #1
    b ext_check_request.done

ext_check_request.do_redirect:
    ldr x0, [x28, #1024]    // redirect_out_buf
    ldr w3, [x28, #1032]    // redirect_cap
    mov w2, #0
    cbz x0, ext_check_request.redir_ret
    cmp w3, #0
    b.le ext_check_request.redir_ret
    sub w3, w3, #1
    ldr w4, [x21, #40]    // mov r8d, [r12 + DNR_REDIR_LEN]
    cmp w4, w3
    b.ls ext_check_request.rlen_ok
    mov w4, w3
ext_check_request.rlen_ok:
    ldr x1, [x21, #32]    // mov rsi, [r12 + DNR_REDIR_PTR]
    cbz x1, ext_check_request.redir_nul
    mov w2, w4
    stp x0, x4, [x28, #-16]!
    call mem_copy
    ldp x0, x4, [x28], #16
ext_check_request.redir_nul:
    strb wzr, [x0, x4]
    mov w2, w4    // redirected URL length in edx
ext_check_request.redir_ret:
    mov w8, #2
    b ext_check_request.done

ext_check_request.do_modhdr:
    adrp x16, g_last_mod_rule
    str w19, [x16, :lo12:g_last_mod_rule]
    mov w8, #3
    b ext_check_request.done

ext_check_request.allow_exit:
    mov w8, #0
ext_check_request.done:
    add x28, x28, #1072
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

ext_check_request.ret_allow_fast:
    mov w8, #0
    return

// ============================================================================
// Content Script URL Match Pattern Matching
// ============================================================================

// wildcard_match_ci(rdi=str, esi=slen, rdx=pat, ecx=plen) -> eax (1/0)
// Case-insensitive '*' wildcard matcher (full-string match).
wildcard_match_ci:
    str x19, [x28, #-8]!
    mov w4, #0    // s = 0
    mov w5, #0    // p = 0
    mov w9, #-1    // star_p = -1
    mov w10, #0    // star_s = 0
wildcard_match_ci.loop:
    cmp w4, w1
    b.hs wildcard_match_ci.s_done
    cmp w5, w3
    b.hs wildcard_match_ci.bt
    ldrb w8, [x2, x5]
    and w14, w8, #0xff
    cmp w14, #42
    b.eq wildcard_match_ci.star
    ldrb w19, [x0, x4]
// Lowercase al & bl
    and w14, w8, #0xff
    cmp w14, #65
    b.lo wildcard_match_ci.a_ok
    and w14, w8, #0xff
    cmp w14, #90
    b.hi wildcard_match_ci.a_ok
    add w14, w8, #32
    bfi x8, x14, #0, #8
wildcard_match_ci.a_ok:
    and w14, w19, #0xff
    cmp w14, #65
    b.lo wildcard_match_ci.b_ok
    and w14, w19, #0xff
    cmp w14, #90
    b.hi wildcard_match_ci.b_ok
    add w14, w19, #32
    bfi x19, x14, #0, #8
wildcard_match_ci.b_ok:
    and w14, w8, #0xff
    and w15, w19, #0xff
    cmp w14, w15
    b.ne wildcard_match_ci.bt
    add w4, w4, #1
    add w5, w5, #1
    b wildcard_match_ci.loop
wildcard_match_ci.star:
    add w5, w5, #1
    mov w9, w5
    mov w10, w4
    b wildcard_match_ci.loop
wildcard_match_ci.bt:
    cmp w9, #0
    b.lt wildcard_match_ci.no
    add w10, w10, #1
    mov w4, w10
    mov w5, w9
    b wildcard_match_ci.loop
wildcard_match_ci.s_done:
    cmp w5, w3
    b.hs wildcard_match_ci.yes
    ldrb w14, [x2, x5]
    cmp w14, #42
    b.ne wildcard_match_ci.no
    add w5, w5, #1
    b wildcard_match_ci.s_done
wildcard_match_ci.yes:
    mov w8, #1
    ldr x19, [x28], #8
    return
wildcard_match_ci.no:
    mov w8, #0
    ldr x19, [x28], #8
    return

// ext_url_matches_pattern(rdi=url, esi=ulen, rdx=pat, ecx=plen) -> eax (1/0)
// Supports Chrome MV3 match patterns:
//   <all_urls>, *://*/*, http://127.0.0.1/*, https://*.example.com/*, file:///*
ext_url_matches_pattern:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack locals:
//   [rsp+0..7]   : url_ptr
//   [rsp+8..11]  : url_len
//   [rsp+16..23] : pat_ptr
//   [rsp+24..27] : pat_len
//   [rsp+32..35] : u_scheme_len
//   [rsp+36..39] : u_host_off
//   [rsp+40..43] : u_host_len (without :port)
//   [rsp+44..47] : u_path_off
//   [rsp+48..51] : u_path_len
    sub x28, x28, #64

    str x0, [x28]
    str w1, [x28, #8]
    str x2, [x28, #16]
    str w3, [x28, #24]

// Split URL into scheme, host (strip :port), path
    ldr x21, [x28]
    ldr w22, [x28, #8]
    mov w8, #0
    sub w2, w22, #3
ext_url_matches_pattern.u_sch:
    cmp w8, w2
    b.gt ext_url_matches_pattern.no
    ldrb w14, [x21, x8]
    cmp w14, #58
    b.ne ext_url_matches_pattern.u_sch_inc
    add x16, x21, x8
    ldrh w14, [x16, #1]
    mov w13, #12079
    cmp w14, w13
    b.eq ext_url_matches_pattern.u_sch_ok
ext_url_matches_pattern.u_sch_inc:
    add w8, w8, #1
    b ext_url_matches_pattern.u_sch
ext_url_matches_pattern.u_sch_ok:
    str w8, [x28, #32]    // u_scheme_len

// Check "<all_urls>" (matches any URL with a valid scheme://)
    ldr x0, [x28, #16]
    ldr w1, [x28, #24]
    adrp x2, s_v_all_urls
    add x2, x2, :lo12:s_v_all_urls
    mov w3, #10
    call str_eq
    cbnz w8, ext_url_matches_pattern.yes

    ldr w8, [x28, #32]
    add w8, w8, #3
    str w8, [x28, #36]    // u_host_off
    mov w3, w8
    mov w19, #-1    // colon_pos
ext_url_matches_pattern.u_hend:
    cmp w3, w22
    b.hs ext_url_matches_pattern.u_hend_ok
    ldrb w2, [x21, x3]
    and w14, w2, #0xff
    cmp w14, #47
    b.eq ext_url_matches_pattern.u_hend_ok
    and w14, w2, #0xff
    cmp w14, #63
    b.eq ext_url_matches_pattern.u_hend_ok
    and w14, w2, #0xff
    cmp w14, #58
    b.ne ext_url_matches_pattern.u_hend_inc
    cmn w19, #1
    b.ne ext_url_matches_pattern.u_hend_inc
    mov w19, w3
ext_url_matches_pattern.u_hend_inc:
    add w3, w3, #1
    b ext_url_matches_pattern.u_hend
ext_url_matches_pattern.u_hend_ok:
// host_len = (colon_pos != -1 ? colon_pos : ecx) - u_host_off
    mov w2, w3
    cmn w19, #1
    b.eq ext_url_matches_pattern.u_hlen_set
    mov w2, w19
ext_url_matches_pattern.u_hlen_set:
    ldr w15, [x28, #36]
    sub w2, w2, w15
    str w2, [x28, #40]    // u_host_len
    str w3, [x28, #44]    // u_path_off
    mov w2, w22
    sub w2, w2, w3
    str w2, [x28, #48]    // u_path_len

// Split pattern into p_scheme, p_host, p_path
    ldr x23, [x28, #16]
    ldr w24, [x28, #24]
    mov w8, #0
    sub w2, w24, #3
ext_url_matches_pattern.p_sch:
    cmp w8, w2
    b.gt ext_url_matches_pattern.no
    ldrb w14, [x23, x8]
    cmp w14, #58
    b.ne ext_url_matches_pattern.p_sch_inc
    add x16, x23, x8
    ldrh w14, [x16, #1]
    mov w13, #12079
    cmp w14, w13
    b.eq ext_url_matches_pattern.p_sch_ok
ext_url_matches_pattern.p_sch_inc:
    add w8, w8, #1
    b ext_url_matches_pattern.p_sch
ext_url_matches_pattern.p_sch_ok:
    mov w19, w8    // p_scheme_len

// 1) Match scheme: "*" matches http or https; else exact CI match
    cmp w19, #1
    b.ne ext_url_matches_pattern.sch_exact
    ldrb w14, [x23]
    cmp w14, #42
    b.ne ext_url_matches_pattern.sch_exact
    mov x0, x21
    ldr w1, [x28, #32]
    adrp x2, s_v_http
    add x2, x2, :lo12:s_v_http
    mov w3, #4
    call str_eq_ci
    cbnz w8, ext_url_matches_pattern.sch_matched
    mov x0, x21
    ldr w1, [x28, #32]
    adrp x2, s_v_https
    add x2, x2, :lo12:s_v_https
    mov w3, #5
    call str_eq_ci
    cbz w8, ext_url_matches_pattern.no
    b ext_url_matches_pattern.sch_matched
ext_url_matches_pattern.sch_exact:
    mov x0, x21
    ldr w1, [x28, #32]
    mov x2, x23
    mov w3, w19
    call str_eq_ci
    cbz w8, ext_url_matches_pattern.no
ext_url_matches_pattern.sch_matched:

// Locate p_host [ebx+3 .. p_slash) and p_path [p_slash .. r15d)
    add w3, w19, #3    // p_host_off
    mov w19, w3    // scan for '/'
ext_url_matches_pattern.p_hend:
    cmp w19, w24
    b.hs ext_url_matches_pattern.no    // valid MV3 pattern must have path starting with '/'
    ldrb w14, [x23, x19]
    cmp w14, #47
    b.eq ext_url_matches_pattern.p_hend_ok
    add w19, w19, #1
    b ext_url_matches_pattern.p_hend
ext_url_matches_pattern.p_hend_ok:
// p_host = r14 + rcx, p_host_len = ebx - ecx
    mov w2, w19
    sub w2, w2, w3    // p_host_len
    add x1, x23, x3    // p_host_ptr

// 2) Match host
    cbz w2, ext_url_matches_pattern.host_empty
    cmp w2, #1
    b.ne ext_url_matches_pattern.chk_wild_host
    ldrb w14, [x1]
    cmp w14, #42
    b.eq ext_url_matches_pattern.host_matched    // "*" matches any host
ext_url_matches_pattern.chk_wild_host:
    cmp w2, #2
    b.lo ext_url_matches_pattern.host_exact
    ldrh w14, [x1]
    mov w13, #11818
    cmp w14, w13
    b.ne ext_url_matches_pattern.host_exact
// "*.domain" matches "domain" OR "*.domain"
    add x1, x1, #2
    sub w2, w2, #2    // suffix = domain, len = edx
    ldr w8, [x28, #40]    // u_host_len
    cmp w8, w2
    b.lo ext_url_matches_pattern.no
    ldr w3, [x28, #36]    // u_host_off
    sub w8, w8, w2    // offset in u_host
    add w3, w3, w8
    cbz w8, ext_url_matches_pattern.wh_cmp
    add x16, x21, x3
    ldrb w14, [x16, #-1]
    cmp w14, #46
    b.ne ext_url_matches_pattern.no
ext_url_matches_pattern.wh_cmp:
    add x0, x21, x3
    mov w4, w2
    mov x2, x1
    mov w1, w4
    mov w3, w4
    call str_eq_ci
    cbz w8, ext_url_matches_pattern.no
    b ext_url_matches_pattern.host_matched

ext_url_matches_pattern.host_empty:
    ldr w14, [x28, #40]
    cbnz w14, ext_url_matches_pattern.no
    b ext_url_matches_pattern.host_matched

ext_url_matches_pattern.host_exact:
    ldr w3, [x28, #36]
    add x0, x21, x3
    mov w4, w2
    mov x2, x1
    ldr w1, [x28, #40]
    mov w3, w4
    call str_eq_ci
    cbz w8, ext_url_matches_pattern.no
ext_url_matches_pattern.host_matched:

// 3) Match path: u_path vs p_path (r14 + rbx, len r15d - ebx)
    ldr w8, [x28, #48]    // u_path_len
    cbnz w8, ext_url_matches_pattern.have_upath
    adrp x0, s_v_slash
    add x0, x0, :lo12:s_v_slash
    mov w1, #1
    b ext_url_matches_pattern.do_path_cmp
ext_url_matches_pattern.have_upath:
    ldr w3, [x28, #44]
    add x0, x21, x3
    mov w1, w8
ext_url_matches_pattern.do_path_cmp:
    add x2, x23, x19
    mov w3, w24
    sub w3, w3, w19
    call wildcard_match_ci
    cbz w8, ext_url_matches_pattern.no

ext_url_matches_pattern.yes:
    mov w8, #1
    b ext_url_matches_pattern.ret
ext_url_matches_pattern.no:
    mov w8, #0
ext_url_matches_pattern.ret:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// ext_match_content_common(rdi=url, esi=ulen, edx=index, rcx=out_ptr_ptr,
//                          r8=out_len_ptr, r9d=is_js) -> eax (1 found, 0 done)
// ============================================================================
ext_match_content_common:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
// [rsp+0]  = url
// [rsp+8]  = ulen
// [rsp+12] = target_idx
// [rsp+16] = out_ptr_ptr
// [rsp+24] = out_len_ptr
// [rsp+32] = is_js
// [rsp+36] = cur_match_idx
    cbz x0, ext_match_content_common.none
    cmp w1, #0
    b.le ext_match_content_common.none
    cmp w2, #0
    b.mi ext_match_content_common.none

    str x0, [x28]
    str w1, [x28, #8]
    str w2, [x28, #12]
    str x3, [x28, #16]
    str x4, [x28, #24]
    str w5, [x28, #32]
    str wzr, [x28, #36]

    mov w19, #0    // cs_idx = 0
ext_match_content_common.cs_loop:
    adrp x16, g_cs_count
    ldr w15, [x16, :lo12:g_cs_count]
    cmp w19, w15
    b.hs ext_match_content_common.none
    mov x13, #320    // imul rax, rbx, CS_SIZE
    mul x8, x19, x13
    adrp x21, g_cs
    add x21, x21, :lo12:g_cs
    add x21, x21, x8    // r12 = ContentScript*

// Check if URL matches any pattern in this content_script
    mov w22, #0    // m = 0
ext_match_content_common.m_loop:
    ldr w15, [x21, #8]    // cmp r13d, [r12 + CS_MATCH_CNT]
    cmp w22, w15
    b.hs ext_match_content_common.cs_next
    ldr x0, [x28]
    ldr w1, [x28, #8]
    add x16, x21, x22, lsl #3    // mov rdx, [r12 + CS_MATCH_PTRS + r13 * 8]
    ldr x2, [x16, #24]
    add x16, x21, x22, lsl #2    // mov ecx, [r12 + CS_MATCH_LENS + r13 * 4]
    ldr w3, [x16, #88]
    call ext_url_matches_pattern
    cbnz w8, ext_match_content_common.cs_matched
    add w22, w22, #1
    b ext_match_content_common.m_loop

ext_match_content_common.cs_matched:
// Iterate CSS or JS files in this content_script
    ldr w14, [x28, #32]
    cbnz w14, ext_match_content_common.iter_js
    ldr w23, [x21, #12]    // mov r14d, [r12 + CS_CSS_CNT]
    add x24, x21, #120    // lea r15, [r12 + CS_CSS_PTRS]
    add x3, x21, #184    // lea rcx, [r12 + CS_CSS_LENS]
    b ext_match_content_common.iter_files
ext_match_content_common.iter_js:
    ldr w23, [x21, #16]    // mov r14d, [r12 + CS_JS_CNT]
    add x24, x21, #216    // lea r15, [r12 + CS_JS_PTRS]
    add x3, x21, #280    // lea rcx, [r12 + CS_JS_LENS]
ext_match_content_common.iter_files:
    mov w22, #0
ext_match_content_common.f_loop:
    cmp w22, w23
    b.hs ext_match_content_common.cs_next
    ldr w8, [x28, #36]
    ldr w15, [x28, #12]
    cmp w8, w15
    b.ne ext_match_content_common.f_inc
// Found payload at target index!
    ldr x2, [x28, #16]
    cbz x2, ext_match_content_common.sk_p
    ldr x8, [x24, x22, lsl #3]
    str x8, [x2]
ext_match_content_common.sk_p:
    ldr x2, [x28, #24]
    cbz x2, ext_match_content_common.sk_l
    ldr w8, [x3, x22, lsl #2]
    str x8, [x2]
ext_match_content_common.sk_l:
    mov w8, #1
    b ext_match_content_common.ret
ext_match_content_common.f_inc:
    ldr w14, [x28, #36]
    add w14, w14, #1
    str w14, [x28, #36]
    add w22, w22, #1
    b ext_match_content_common.f_loop

ext_match_content_common.cs_next:
    add w19, w19, #1
    b ext_match_content_common.cs_loop

ext_match_content_common.none:
    mov w8, #0
ext_match_content_common.ret:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// ext_match_content_css(rdi=url, esi=ulen, edx=index, rcx=out_ptr_ptr, r8=out_len_ptr) -> eax
// ============================================================================
ext_match_content_css:
    mov w5, #0
    b ext_match_content_common

// ============================================================================
// ext_match_content_js(rdi=url, esi=ulen, edx=index, rcx=out_ptr_ptr, r8=out_len_ptr) -> eax
// ============================================================================
ext_match_content_js:
    mov w5, #1
    b ext_match_content_common
