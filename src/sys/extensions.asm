; src/sys/extensions.asm - Chrome Manifest V3 Extension Engine
; 100% Pure x86-64 NASM Assembly - Raw Linux syscalls only (zero libc)
;
; Implements:
;   - Unpacked Manifest V3 loader (manifest.json + static rules.json + cached CSS/JS)
;   - Ultra-fast declarativeNetRequest (DNR) engine (up to 512 priority-ordered rules)
;   - Content script URL pattern matcher (CSS & JS payload iteration)
;   - chrome.storage.local in-memory KV store (up to 64 keys)

%include "syscall.inc"
%include "abi.inc"

; ============================================================================
; Limits & Struct Offsets
; ============================================================================
%define EXT_MAX                 8
%define EXT_MAX_CS              32
%define EXT_MAX_CS_MATCHES      8
%define EXT_MAX_CS_FILES        8
%define EXT_MAX_DNR_RULES       512
%define EXT_MAX_KV              64
%define EXT_ARENA_CAP           (2 * 1024 * 1024)
%define EXT_MAX_FILE_SIZE       (512 * 1024)

; ExtInfo struct (64 bytes, shift 6)
%define EXT_NAME_PTR            0       ; qword
%define EXT_NAME_LEN            8       ; dword
%define EXT_VER_LEN             12      ; dword
%define EXT_VER_PTR             16      ; qword
%define EXT_PERMS               24      ; dword (bit0=dnr, bit1=storage, bit2=activeTab, bit3=scripting)
%define EXT_RULE_COUNT          28      ; dword
%define EXT_CS_COUNT            32      ; dword
%define EXT_ACTIVE              36      ; dword
%define EXT_DIR_PTR             40      ; qword
%define EXT_DIR_LEN             48      ; dword
%define EXT_SIZE                64

; ContentScript struct (320 bytes)
%define CS_EXT_IDX              0       ; dword
%define CS_RUN_AT               4       ; dword (0=document_start, 1=document_end, 2=document_idle)
%define CS_MATCH_CNT            8       ; dword
%define CS_CSS_CNT              12      ; dword
%define CS_JS_CNT               16      ; dword
%define CS_MATCH_PTRS           24      ; 8 qwords (24..87)
%define CS_MATCH_LENS           88      ; 8 dwords (88..119)
%define CS_CSS_PTRS             120     ; 8 qwords (120..183)
%define CS_CSS_LENS             184     ; 8 dwords (184..215)
%define CS_JS_PTRS              216     ; 8 qwords (216..279)
%define CS_JS_LENS              280     ; 8 dwords (280..311)
%define CS_SIZE                 320

; DnrRule struct (64 bytes, shift 6)
%define DNR_ID                  0       ; dword
%define DNR_PRIORITY            4       ; dword
%define DNR_ACTION              8       ; dword (0=allow, 1=block, 2=redirect, 3=modifyHeaders)
%define DNR_RES_MASK            12      ; dword (bitmask of res_type 0..6)
%define DNR_FLAGS               16      ; dword (DNR_F_*)
%define DNR_FILTER_LEN          20      ; dword
%define DNR_FILTER_PTR          24      ; qword (lowercased, anchor-stripped)
%define DNR_REDIR_PTR           32      ; qword
%define DNR_REDIR_LEN           40      ; dword
%define DNR_HDR_OP              44      ; dword (0=none, 1=set, 2=remove)
%define DNR_HDR_NAME_P          48      ; qword
%define DNR_HDR_VAL_P           56      ; qword
%define DNR_SIZE                64

; DNR action codes
%define DNR_ACT_ALLOW           0
%define DNR_ACT_BLOCK           1
%define DNR_ACT_REDIRECT        2
%define DNR_ACT_MODHDR          3

; DNR filter precomputed flags
%define DNR_F_DOMAIN_ANCHOR     0x01    ; started with "||"
%define DNR_F_START_ANCHOR      0x02    ; started with "|"
%define DNR_F_END_ANCHOR        0x04    ; ended with "|"
%define DNR_F_FAST_DOMAIN       0x08    ; pure "||domain^" host-suffix check

; KV store entry (1160 bytes)
%define KV_KEY_CAP              128
%define KV_VAL_CAP              1024
%define KV_KEY_LEN              0       ; dword
%define KV_VAL_LEN              4       ; dword
%define KV_KEY_BUF              8       ; 128 bytes
%define KV_VAL_BUF              136     ; 1024 bytes
%define KV_SIZE                 1160

; JsonCtx (16 bytes)
%define JCTX_CUR                0       ; qword
%define JCTX_END                8       ; qword

extern sys_openat, sys_fstat, sys_read_full, sys_close
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero, mem_cmp
extern arena_init, arena_alloc_unaligned, arena_strdup, arena_reset
extern str_len, str_eq, str_eq_ci

; ============================================================================
; Read-only strings
; ============================================================================
section .rodata
s_manifest_json:        db "manifest.json", 0
s_k_manifest_version:   db "manifest_version"
s_k_name:               db "name"
s_k_version:            db "version"
s_k_permissions:        db "permissions"
s_k_content_scripts:    db "content_scripts"
s_k_dnr:                db "declarative_net_request"
s_k_rule_resources:     db "rule_resources"
s_k_matches:            db "matches"
s_k_css:                db "css"
s_k_js:                 db "js"
s_k_run_at:             db "run_at"
s_k_path:               db "path"
s_k_enabled:            db "enabled"
s_k_id:                 db "id"
s_k_priority:           db "priority"
s_k_action:             db "action"
s_k_condition:          db "condition"
s_k_type:               db "type"
s_k_redirect:           db "redirect"
s_k_url:                db "url"
s_k_req_headers:        db "requestHeaders"
s_k_header:             db "header"
s_k_operation:          db "operation"
s_k_value:              db "value"
s_k_url_filter:         db "urlFilter"
s_k_res_types:          db "resourceTypes"

s_v_dnr_perm:           db "declarativeNetRequest"
s_v_storage_perm:       db "storage"
s_v_activetab_perm:     db "activeTab"
s_v_scripting_perm:     db "scripting"
s_v_doc_start:          db "document_start"
s_v_doc_end:            db "document_end"
s_v_doc_idle:           db "document_idle"
s_v_block:              db "block"
s_v_allow:              db "allow"
s_v_modify_headers:     db "modifyHeaders"
s_v_set:                db "set"
s_v_remove:             db "remove"
s_v_main_frame:         db "main_frame"
s_v_sub_frame:          db "sub_frame"
s_v_stylesheet:         db "stylesheet"
s_v_script:             db "script"
s_v_image:              db "image"
s_v_xhr:                db "xmlhttprequest"
s_v_other:              db "other"
s_v_all_urls:           db "<all_urls>"
s_v_http:               db "http"
s_v_https:              db "https"
s_v_slash:              db "/"

; ============================================================================
; BSS State (zero bytes on disk in ELF)
; ============================================================================
section .bss
align 8
g_ext_arena:            resb ARENA_SIZE
g_ext_count:            resd 1
g_cs_count:             resd 1
g_dnr_count:            resd 1
g_ext_blocked_count:    resd 1
g_kv_count:             resd 1
g_last_mod_rule:        resd 1

align 8
g_exts:                 resb (EXT_MAX * EXT_SIZE)
align 8
g_cs:                   resb (EXT_MAX_CS * CS_SIZE)
align 8
g_dnr_rules:            resb (EXT_MAX_DNR_RULES * DNR_SIZE)
align 8
g_kv_store:             resb (EXT_MAX_KV * KV_SIZE)

; ============================================================================
; Code
; ============================================================================
section .text

global ext_init
global ext_load_dir
global ext_get_loaded_count
global ext_get_blocked_count
global ext_reset_page_stats
global ext_get_ext_name
global ext_check_request
global ext_match_content_css
global ext_match_content_js
global ext_storage_set
global ext_storage_get

; ============================================================================
; ext_init() -> void
; Resets extension table, content scripts, DNR rules, stats, and KV store.
; ============================================================================
ext_init:
    push rbx
    mov dword [rel g_ext_count], 0
    mov dword [rel g_cs_count], 0
    mov dword [rel g_dnr_count], 0
    mov dword [rel g_ext_blocked_count], 0
    mov dword [rel g_kv_count], 0
    mov dword [rel g_last_mod_rule], -1

    ; Zero extension & rule metadata tables
    lea rdi, [rel g_exts]
    mov esi, (EXT_MAX * EXT_SIZE)
    call mem_zero

    ; Initialize or reset mmap arena
    lea rdi, [rel g_ext_arena]
    cmp qword [rdi + ARENA_BASE], 0
    jne .reset_arena
    mov esi, EXT_ARENA_CAP
    call arena_init
    jmp .done
.reset_arena:
    call arena_reset
.done:
    pop rbx
    ret

; ============================================================================
; ext_get_loaded_count() -> eax
; ============================================================================
ext_get_loaded_count:
    mov eax, [rel g_ext_count]
    ret

; ============================================================================
; ext_get_blocked_count() -> eax
; ============================================================================
ext_get_blocked_count:
    mov eax, [rel g_ext_blocked_count]
    ret

; ============================================================================
; ext_reset_page_stats() -> void
; ============================================================================
ext_reset_page_stats:
    mov dword [rel g_ext_blocked_count], 0
    ret

; ============================================================================
; ext_get_ext_name(edi=idx, rsi=out_ptr_ptr, rdx=out_len_ptr) -> eax (1 ok, 0 err)
; ============================================================================
ext_get_ext_name:
    test edi, edi
    js .invalid
    cmp edi, [rel g_ext_count]
    jae .invalid
    mov eax, edi
    shl eax, 6                  ; * EXT_SIZE (64)
    lea rcx, [rel g_exts]
    add rcx, rax
    test rsi, rsi
    jz .skip_ptr
    mov rax, [rcx + EXT_NAME_PTR]
    mov [rsi], rax
.skip_ptr:
    test rdx, rdx
    jz .skip_len
    mov eax, [rcx + EXT_NAME_LEN]
    mov [rdx], rax              ; zero-extended qword
.skip_len:
    mov eax, 1
    ret
.invalid:
    xor eax, eax
    ret

; ============================================================================
; ext_storage_set(rdi=key_ptr, esi=key_len, rdx=val_ptr, ecx=val_len) -> eax
; Returns 0 on success, -1 if full or invalid.
; ============================================================================
ext_storage_set:
    push rbx
    push r12
    push r13
    push r14
    push r15

    test rdi, rdi
    jz .err
    test esi, esi
    jle .err
    cmp esi, KV_KEY_CAP - 1
    ja .err
    test ecx, ecx
    js .err
    cmp ecx, KV_VAL_CAP - 1
    jbe .vlen_ok
    mov ecx, KV_VAL_CAP - 1
.vlen_ok:
    mov r12, rdi                ; key_ptr
    mov r13d, esi               ; key_len
    mov r14, rdx                ; val_ptr
    mov r15d, ecx               ; val_len

    ; Search existing keys for update
    xor ebx, ebx
.search:
    cmp ebx, [rel g_kv_count]
    jae .insert_new
    imul rax, rbx, KV_SIZE
    lea rdi, [rel g_kv_store]
    add rdi, rax
    cmp [rdi + KV_KEY_LEN], r13d
    jne .next_slot
    push rdi
    lea rdi, [rdi + KV_KEY_BUF]
    mov rsi, r12
    mov edx, r13d
    call mem_cmp
    pop rdi
    test rax, rax
    jz .store_at_rdi
.next_slot:
    inc ebx
    jmp .search

.insert_new:
    mov ebx, [rel g_kv_count]
    cmp ebx, EXT_MAX_KV
    jae .err
    imul rax, rbx, KV_SIZE
    lea rdi, [rel g_kv_store]
    add rdi, rax
    ; Copy key
    mov [rdi + KV_KEY_LEN], r13d
    push rdi
    lea rdi, [rdi + KV_KEY_BUF]
    mov rsi, r12
    mov edx, r13d
    call mem_copy
    pop rdi
    mov byte [rdi + KV_KEY_BUF + r13], 0
    inc dword [rel g_kv_count]

.store_at_rdi:
    mov [rdi + KV_VAL_LEN], r15d
    test r15d, r15d
    jz .nul_val
    test r14, r14
    jz .nul_val
    push rdi
    lea rdi, [rdi + KV_VAL_BUF]
    mov rsi, r14
    mov edx, r15d
    call mem_copy
    pop rdi
.nul_val:
    mov byte [rdi + KV_VAL_BUF + r15], 0
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; ext_storage_get(rdi=key_ptr, esi=key_len, rdx=out_ptr_ptr, rcx=out_len_ptr) -> eax
; Returns 1 if found, 0 if missing.
; ============================================================================
ext_storage_get:
    push rbx
    push r12
    push r13
    push r14
    push r15

    test rdi, rdi
    jz .miss
    test esi, esi
    jle .miss
    mov r12, rdi
    mov r13d, esi
    mov r14, rdx                ; out_ptr_ptr
    mov r15, rcx                ; out_len_ptr

    xor ebx, ebx
.loop:
    cmp ebx, [rel g_kv_count]
    jae .miss
    imul rax, rbx, KV_SIZE
    lea rdi, [rel g_kv_store]
    add rdi, rax
    cmp [rdi + KV_KEY_LEN], r13d
    jne .next
    push rdi
    lea rdi, [rdi + KV_KEY_BUF]
    mov rsi, r12
    mov edx, r13d
    call mem_cmp
    pop rdi
    test rax, rax
    jnz .next
    ; Found!
    test r14, r14
    jz .skip_p
    lea rax, [rdi + KV_VAL_BUF]
    mov [r14], rax
.skip_p:
    test r15, r15
    jz .skip_l
    mov eax, [rdi + KV_VAL_LEN]
    mov [r15], rax
.skip_l:
    mov eax, 1
    jmp .ret
.next:
    inc ebx
    jmp .loop
.miss:
    xor eax, eax
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Minimal Pure-ASM JSON Scanner / Parser Helpers
; ============================================================================

; json_skip_ws(rdi=jctx) -> eax = next byte or -1 on EOF
json_skip_ws:
    mov rsi, [rdi + JCTX_CUR]
    mov rdx, [rdi + JCTX_END]
.loop:
    cmp rsi, rdx
    jae .eof
    movzx eax, byte [rsi]
    cmp al, ' '
    je .inc
    cmp al, 9
    je .inc
    cmp al, 10
    je .inc
    cmp al, 13
    je .inc
    mov [rdi + JCTX_CUR], rsi
    ret
.inc:
    inc rsi
    jmp .loop
.eof:
    mov [rdi + JCTX_CUR], rsi
    mov eax, -1
    ret

; json_expect_char(rdi=jctx, esi=ch) -> eax (1 ok, 0 fail)
json_expect_char:
    push rsi
    call json_skip_ws
    pop rsi
    cmp eax, esi
    jne .no
    inc qword [rdi + JCTX_CUR]
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; json_parse_string(rdi=jctx, rsi=out_buf, edx=out_cap) -> rax = len (>=0) or -1
json_parse_string:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                ; jctx
    mov r12, rsi                ; out_buf
    mov r13d, edx               ; out_cap
    dec r13d                    ; reserve NUL

    mov rdi, rbx
    mov esi, '"'
    call json_expect_char
    test eax, eax
    jz .err

    mov rsi, [rbx + JCTX_CUR]
    mov rdx, [rbx + JCTX_END]
    xor r14d, r14d              ; out_len
.loop:
    cmp rsi, rdx
    jae .err
    movzx eax, byte [rsi]
    inc rsi
    cmp al, '"'
    je .done
    cmp al, '\'
    jne .emit
    ; Escape sequence
    cmp rsi, rdx
    jae .err
    movzx eax, byte [rsi]
    inc rsi
    cmp al, 'n'
    je .esc_n
    cmp al, 'r'
    je .esc_r
    cmp al, 't'
    je .esc_t
    cmp al, 'b'
    je .esc_b
    cmp al, 'f'
    je .esc_f
    cmp al, 'u'
    jne .emit                   ; \", \\, \/ pass through literally
    ; \uXXXX: decode 4 hex digits
    lea rcx, [rsi + 4]
    cmp rcx, rdx
    ja .err
    xor eax, eax
    mov ecx, 4
.uhex:
    shl eax, 4
    movzx r8d, byte [rsi]
    inc rsi
    cmp r8b, '0'
    jb .uhex_next
    cmp r8b, '9'
    jbe .uhex_dig
    or r8b, 0x20
    sub r8b, 'a' - 10
    jmp .uhex_or
.uhex_dig:
    sub r8b, '0'
.uhex_or:
    and r8d, 0xF
    or eax, r8d
.uhex_next:
    dec ecx
    jnz .uhex
    jmp .emit
.esc_n:
    mov al, 10
    jmp .emit
.esc_r:
    mov al, 13
    jmp .emit
.esc_t:
    mov al, 9
    jmp .emit
.esc_b:
    mov al, 8
    jmp .emit
.esc_f:
    mov al, 12
.emit:
    cmp r14d, r13d
    jge .loop
    mov [r12 + r14], al
    inc r14d
    jmp .loop
.done:
    mov [rbx + JCTX_CUR], rsi
    mov byte [r12 + r14], 0
    mov eax, r14d
    jmp .ret
.err:
    mov rax, -1
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; json_parse_int(rdi=jctx, rsi=out_i64_ptr) -> eax (1 ok, 0 err)
json_parse_int:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    call json_skip_ws
    test eax, eax
    js .err
    mov rsi, [rbx + JCTX_CUR]
    mov rdx, [rbx + JCTX_END]
    xor r8d, r8d                ; neg
    xor r9d, r9d                ; digit_count
    xor rax, rax                ; val
    cmp byte [rsi], '-'
    jne .digits
    mov r8d, 1
    inc rsi
.digits:
    cmp rsi, rdx
    jae .finish
    movzx ecx, byte [rsi]
    sub ecx, '0'
    cmp ecx, 9
    ja .finish
    imul rax, 10
    add rax, rcx
    inc r9d
    inc rsi
    jmp .digits
.finish:
    test r9d, r9d
    jz .err
    test r8d, r8d
    jz .store
    neg rax
.store:
    mov [rbx + JCTX_CUR], rsi
    mov [r12], rax
    mov eax, 1
    jmp .ret
.err:
    xor eax, eax
.ret:
    pop r12
    pop rbx
    ret

; json_parse_bool(rdi=jctx, rsi=out_dword_ptr) -> eax (1 ok, 0 err)
json_parse_bool:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    call json_skip_ws
    mov rsi, [rbx + JCTX_CUR]
    mov rdx, [rbx + JCTX_END]
    cmp al, 't'
    je .try_true
    cmp al, 'f'
    je .try_false
    jmp .err
.try_true:
    lea rcx, [rsi + 4]
    cmp rcx, rdx
    ja .err
    cmp dword [rsi], "true"
    jne .err
    mov [rbx + JCTX_CUR], rcx
    mov dword [r12], 1
    mov eax, 1
    jmp .ret
.try_false:
    lea rcx, [rsi + 5]
    cmp rcx, rdx
    ja .err
    cmp dword [rsi], "fals"
    jne .err
    cmp byte [rsi + 4], 'e'
    jne .err
    mov [rbx + JCTX_CUR], rcx
    mov dword [r12], 0
    mov eax, 1
    jmp .ret
.err:
    xor eax, eax
.ret:
    pop r12
    pop rbx
    ret

; json_skip_value(rdi=jctx) -> eax (1 ok, 0 err)
; Iterative (zero recursion) skipper for any JSON value.
json_skip_value:
    push rbx
    mov rbx, rdi
    call json_skip_ws
    test eax, eax
    js .err
    mov rsi, [rbx + JCTX_CUR]
    mov rdx, [rbx + JCTX_END]
    cmp al, '"'
    je .skip_str_only
    cmp al, '{'
    je .skip_nest
    cmp al, '['
    je .skip_nest
    ; Primitive (number / true / false / null)
.prim:
    cmp rsi, rdx
    jae .ok
    movzx eax, byte [rsi]
    cmp al, ','
    je .ok
    cmp al, '}'
    je .ok
    cmp al, ']'
    je .ok
    cmp al, ' '
    jbe .ok
    inc rsi
    jmp .prim

.skip_str_only:
    inc rsi                     ; past opening '"'
.str_l:
    cmp rsi, rdx
    jae .err
    movzx eax, byte [rsi]
    inc rsi
    cmp al, '"'
    je .ok
    cmp al, '\'
    jne .str_l
    cmp rsi, rdx
    jae .err
    inc rsi
    jmp .str_l

.skip_nest:
    xor ecx, ecx                ; depth
.nest_l:
    cmp rsi, rdx
    jae .err
    movzx eax, byte [rsi]
    inc rsi
    cmp al, '"'
    je .nest_str
    cmp al, '{'
    je .nest_inc
    cmp al, '['
    je .nest_inc
    cmp al, '}'
    je .nest_dec
    cmp al, ']'
    je .nest_dec
    jmp .nest_l
.nest_inc:
    inc ecx
    jmp .nest_l
.nest_dec:
    dec ecx
    jnz .nest_l
    jmp .ok
.nest_str:
    cmp rsi, rdx
    jae .err
    movzx eax, byte [rsi]
    inc rsi
    cmp al, '"'
    je .nest_l
    cmp al, '\'
    jne .nest_str
    cmp rsi, rdx
    jae .err
    inc rsi
    jmp .nest_str

.ok:
    mov [rbx + JCTX_CUR], rsi
    mov eax, 1
    pop rbx
    ret
.err:
    xor eax, eax
    pop rbx
    ret

; ============================================================================
; File Reader Helpers (Raw Linux syscalls: openat, fstat, read, close)
; ============================================================================

; ext_build_path(rdi=dir, esi=dir_len, rdx=rel, ecx=rel_len, r8=out_buf, r9d=out_cap) -> rax = len or -1
ext_build_path:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; dir
    mov r12d, esi               ; dir_len
    mov r13, rdx                ; rel
    mov r14d, ecx               ; rel_len
    mov r15, r8                 ; out_buf

    ; Trim trailing '/' from dir (keep at least 1 char if "/")
.trim_d:
    cmp r12d, 1
    jbe .trim_r
    cmp byte [rbx + r12 - 1], '/'
    jne .trim_r
    dec r12d
    jmp .trim_d
    ; Trim leading '/' or "./" from rel
.trim_r:
    test r14d, r14d
    jz .chk_len
    cmp byte [r13], '/'
    je .tr_inc
    cmp r14d, 2
    jb .chk_len
    cmp word [r13], "./"
    jne .chk_len
    add r13, 2
    sub r14d, 2
    jmp .trim_r
.tr_inc:
    inc r13
    dec r14d
    jmp .trim_r
.chk_len:
    lea eax, [r12d + r14d + 2]
    cmp eax, r9d
    ja .err
    ; Copy dir
    mov rdi, r15
    mov rsi, rbx
    mov edx, r12d
    call mem_copy
    mov byte [r15 + r12], '/'
    inc r12d
    ; Copy rel
    lea rdi, [r15 + r12]
    mov rsi, r13
    mov edx, r14d
    call mem_copy
    add r12d, r14d
    mov byte [r15 + r12], 0
    mov eax, r12d
    jmp .ret
.err:
    mov rax, -1
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ext_read_file_raw(rdi=path_cstr, rsi=to_arena(0=pages,1=arena),
;                   rdx=out_ptr_ptr, rcx=out_len_ptr) -> rax (0 ok, -1 err)
ext_read_file_raw:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, STAT_SIZE + 16     ; rsp..143 = stat_buf, rsp+144 = to_arena

    mov [rsp + 144], rsi        ; to_arena
    mov r14, rdx                ; out_ptr_ptr
    mov r15, rcx                ; out_len_ptr

    ; openat(AT_FDCWD, path, O_RDONLY, 0)
    mov rsi, rdi
    mov edi, AT_FDCWD
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .err
    mov rbx, rax                ; fd

    ; fstat(fd, stat_buf)
    mov rdi, rbx
    mov rsi, rsp
    call sys_fstat
    test rax, rax
    js .err_close

    mov r12, [rsp + STAT_ST_SIZE]
    test r12, r12
    js .err_close
    cmp r12, EXT_MAX_FILE_SIZE
    ja .err_close

    ; Allocate r12 + 1 bytes
    cmp qword [rsp + 144], 0
    jne .alloc_arena
    lea rdi, [r12 + 1]
    call mem_alloc_pages
    jmp .chk_alloc
.alloc_arena:
    lea rdi, [rel g_ext_arena]
    lea rsi, [r12 + 1]
    call arena_alloc_unaligned
.chk_alloc:
    test rax, rax
    jz .err_close
    mov r13, rax                ; buf

    test r12, r12
    jz .read_ok
    mov rdi, rbx
    mov rsi, r13
    mov rdx, r12
    call sys_read_full
    cmp rax, r12
    jne .err_free
.read_ok:
    mov byte [r13 + r12], 0
    mov rdi, rbx
    call sys_close

    mov [r14], r13
    mov [r15], r12
    xor eax, eax
    jmp .ret

.err_free:
    cmp qword [rsp + 144], 0
    jne .err_close
    mov rdi, r13
    lea rsi, [r12 + 1]
    call mem_free_pages
.err_close:
    mov rdi, rbx
    call sys_close
.err:
    mov rax, -1
.ret:
    add rsp, STAT_SIZE + 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; DNR Rule Parser & Insertion Sort (by priority descending)
; ============================================================================

; dnr_insert_rule(rdi=rule_ptr) -> void
dnr_insert_rule:
    push rbx
    push r12
    push r13
    mov eax, [rel g_dnr_count]
    cmp eax, EXT_MAX_DNR_RULES
    jae .done
    mov rbx, rdi                ; new rule ptr
    mov r12d, [rbx + DNR_PRIORITY]
    mov r13d, eax               ; insert_idx = count

    lea r8, [rel g_dnr_rules]
.shift_loop:
    test r13d, r13d
    jz .place
    mov eax, r13d
    dec eax
    shl eax, 6                  ; * 64
    cmp [r8 + rax + DNR_PRIORITY], r12d
    jge .place
    ; Shift g_dnr_rules[r13d-1] -> g_dnr_rules[r13d]
    lea rsi, [r8 + rax]
    lea rdi, [rsi + DNR_SIZE]
    mov edx, DNR_SIZE
    push r8
    call mem_copy
    pop r8
    dec r13d
    jmp .shift_loop

.place:
    mov eax, r13d
    shl eax, 6
    lea rdi, [r8 + rax]
    mov rsi, rbx
    mov edx, DNR_SIZE
    call mem_copy
    inc dword [rel g_dnr_count]
.done:
    pop r13
    pop r12
    pop rbx
    ret

; dnr_compile_filter(rdi=raw_str, esi=raw_len, rdx=rule_ptr) -> void
; Lowercases filter, extracts ||, |, | anchors, sets DNR_F_FAST_DOMAIN if applicable.
dnr_compile_filter:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 528                ; lowercased scratch buffer [rsp..511]

    mov r14, rdx                ; rule_ptr
    cmp esi, 511
    jbe .len_ok
    mov esi, 511
.len_ok:
    ; Lowercase into rsp
    xor ecx, ecx
.lc:
    cmp ecx, esi
    jae .lc_done
    movzx eax, byte [rdi + rcx]
    cmp al, 'A'
    jb .lc_st
    cmp al, 'Z'
    ja .lc_st
    add al, 32
.lc_st:
    mov [rsp + rcx], al
    inc ecx
    jmp .lc
.lc_done:
    mov byte [rsp + rsi], 0

    xor ebx, ebx                ; start = 0
    mov r12d, esi               ; end = raw_len
    xor r13d, r13d              ; flags = 0

    ; Check leading "||" or "|"
    cmp r12d, 2
    jb .chk_lead_1
    cmp word [rsp], "||"
    jne .chk_lead_1
    or r13d, DNR_F_DOMAIN_ANCHOR
    add ebx, 2
    jmp .chk_trail
.chk_lead_1:
    cmp r12d, 1
    jb .chk_trail
    cmp byte [rsp], '|'
    jne .chk_trail
    or r13d, DNR_F_START_ANCHOR
    inc ebx

.chk_trail:
    cmp r12d, ebx
    jbe .strip_stars
    cmp byte [rsp + r12 - 1], '|'
    jne .strip_stars
    or r13d, DNR_F_END_ANCHOR
    dec r12d

.strip_stars:
    ; If unanchored at start, strip leading '*'
    test r13d, (DNR_F_DOMAIN_ANCHOR | DNR_F_START_ANCHOR)
    jnz .strip_trail_star
.ls_loop:
    cmp ebx, r12d
    jae .strip_trail_star
    cmp byte [rsp + rbx], '*'
    jne .strip_trail_star
    inc ebx
    jmp .ls_loop

.strip_trail_star:
    test r13d, DNR_F_END_ANCHOR
    jnz .chk_fast_dom
.ts_loop:
    cmp r12d, ebx
    jbe .chk_fast_dom
    cmp byte [rsp + r12 - 1], '*'
    jne .chk_fast_dom
    dec r12d
    jmp .ts_loop

.chk_fast_dom:
    ; Fast-domain pattern: DNR_F_DOMAIN_ANCHOR, no END_ANCHOR, ends with '^',
    ; and inner chars contain no '*', '^', '/', '?', ':', '#'
    test r13d, DNR_F_DOMAIN_ANCHOR
    jz .store_pat
    test r13d, DNR_F_END_ANCHOR
    jnz .store_pat
    mov eax, r12d
    sub eax, ebx
    cmp eax, 2
    jb .store_pat
    cmp byte [rsp + r12 - 1], '^'
    jne .store_pat
    ; Check inner [rbx .. r12-1)
    mov ecx, ebx
    lea edx, [r12d - 1]
.fd_chk:
    cmp ecx, edx
    jae .fd_yes
    movzx eax, byte [rsp + rcx]
    cmp al, '*'
    je .store_pat
    cmp al, '^'
    je .store_pat
    cmp al, '/'
    je .store_pat
    cmp al, '?'
    je .store_pat
    cmp al, ':'
    je .store_pat
    cmp al, '#'
    je .store_pat
    inc ecx
    jmp .fd_chk
.fd_yes:
    or r13d, DNR_F_FAST_DOMAIN
    dec r12d                    ; drop trailing '^'

.store_pat:
    mov r15d, r12d
    sub r15d, ebx               ; final pat len
    lea rdi, [rel g_ext_arena]
    lea rsi, [rsp + rbx]
    mov edx, r15d
    call arena_strdup
    mov [r14 + DNR_FILTER_PTR], rax
    mov [r14 + DNR_FILTER_LEN], r15d
    mov [r14 + DNR_FLAGS], r13d

    add rsp, 528
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; parse_dnr_rules_json(rdi=buf, rsi=len) -> rax = rules loaded (>=0) or -1
parse_dnr_rules_json:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout:
    ;   [rsp + 0   .. 15 ] : JsonCtx
    ;   [rsp + 16  .. 79 ] : DnrRule temp (64 bytes)
    ;   [rsp + 80  .. 87 ] : int temp
    ;   [rsp + 88  .. 95 ] : rules_added
    ;   [rsp + 96  .. 607] : str_buf (512 bytes)
    ;   [rsp + 608 .. 671] : key_buf (64 bytes)
    sub rsp, 688

    mov [rsp + JCTX_CUR], rdi
    lea rax, [rdi + rsi]
    mov [rsp + JCTX_END], rax
    mov qword [rsp + 88], 0     ; rules_added

    mov rdi, rsp
    mov esi, '['
    call json_expect_char
    test eax, eax
    jz .err

    mov rdi, rsp
    call json_skip_ws
    cmp eax, ']'
    je .done_arr

.rule_loop:
    ; Zero temp DnrRule
    lea rdi, [rsp + 16]
    mov esi, DNR_SIZE
    call mem_zero
    mov dword [rsp + 16 + DNR_PRIORITY], 1
    mov dword [rsp + 16 + DNR_RES_MASK], 0xFFFFFFFF

    mov rdi, rsp
    mov esi, '{'
    call json_expect_char
    test eax, eax
    jz .err

    mov rdi, rsp
    call json_skip_ws
    cmp eax, '}'
    je .rule_obj_end

.rule_kv:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .err
    mov r12, rax                ; key_len

    mov rdi, rsp
    mov esi, ':'
    call json_expect_char
    test eax, eax
    jz .err

    ; Dispatch rule keys: id, priority, action, condition
    lea rdi, [rsp + 608]
    mov rsi, r12
    lea rdx, [rel s_k_id]
    mov ecx, 2
    call str_eq
    test eax, eax
    jnz .k_id

    lea rdi, [rsp + 608]
    mov rsi, r12
    lea rdx, [rel s_k_priority]
    mov ecx, 8
    call str_eq
    test eax, eax
    jnz .k_priority

    lea rdi, [rsp + 608]
    mov rsi, r12
    lea rdx, [rel s_k_action]
    mov ecx, 6
    call str_eq
    test eax, eax
    jnz .k_action

    lea rdi, [rsp + 608]
    mov rsi, r12
    lea rdx, [rel s_k_condition]
    mov ecx, 9
    call str_eq
    test eax, eax
    jnz .k_condition

    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .err
    jmp .rule_next_kv

.k_id:
    mov rdi, rsp
    lea rsi, [rsp + 80]
    call json_parse_int
    test eax, eax
    jz .err
    mov eax, [rsp + 80]
    mov [rsp + 16 + DNR_ID], eax
    jmp .rule_next_kv

.k_priority:
    mov rdi, rsp
    lea rsi, [rsp + 80]
    call json_parse_int
    test eax, eax
    jz .err
    mov eax, [rsp + 80]
    mov [rsp + 16 + DNR_PRIORITY], eax
    jmp .rule_next_kv

; ---- Parse "action": { ... } ----
.k_action:
    mov rdi, rsp
    mov esi, '{'
    call json_expect_char
    test eax, eax
    jz .err
    mov rdi, rsp
    call json_skip_ws
    cmp eax, '}'
    je .act_end
.act_kv:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .err
    mov r12, rax
    mov rdi, rsp
    mov esi, ':'
    call json_expect_char
    test eax, eax
    jz .err

    ; "type"
    lea rdi, [rsp + 608]
    mov rsi, r12
    lea rdx, [rel s_k_type]
    mov ecx, 4
    call str_eq
    test eax, eax
    jnz .act_type

    ; "redirect"
    lea rdi, [rsp + 608]
    mov rsi, r12
    lea rdx, [rel s_k_redirect]
    mov ecx, 8
    call str_eq
    test eax, eax
    jnz .act_redirect

    ; "requestHeaders"
    lea rdi, [rsp + 608]
    mov rsi, r12
    lea rdx, [rel s_k_req_headers]
    mov ecx, 14
    call str_eq
    test eax, eax
    jnz .act_req_hdrs

    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .err
    jmp .act_next

.act_type:
    mov rdi, rsp
    lea rsi, [rsp + 96]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .err
    mov r13, rax

    lea rdi, [rsp + 96]
    mov rsi, r13
    lea rdx, [rel s_v_block]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .at_chk_redir
    mov dword [rsp + 16 + DNR_ACTION], DNR_ACT_BLOCK
    jmp .act_next
.at_chk_redir:
    lea rdi, [rsp + 96]
    mov rsi, r13
    lea rdx, [rel s_k_redirect]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .at_chk_mod
    mov dword [rsp + 16 + DNR_ACTION], DNR_ACT_REDIRECT
    jmp .act_next
.at_chk_mod:
    lea rdi, [rsp + 96]
    mov rsi, r13
    lea rdx, [rel s_v_modify_headers]
    mov ecx, 13
    call str_eq
    test eax, eax
    jz .at_chk_allow
    mov dword [rsp + 16 + DNR_ACTION], DNR_ACT_MODHDR
    jmp .act_next
.at_chk_allow:
    mov dword [rsp + 16 + DNR_ACTION], DNR_ACT_ALLOW
    jmp .act_next

.act_redirect:
    mov rdi, rsp
    mov esi, '{'
    call json_expect_char
    test eax, eax
    jz .err
    mov rdi, rsp
    call json_skip_ws
    cmp eax, '}'
    je .ar_end
.ar_kv:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .err
    mov r13, rax
    mov rdi, rsp
    mov esi, ':'
    call json_expect_char
    test eax, eax
    jz .err
    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_k_url]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .ar_skip
    mov rdi, rsp
    lea rsi, [rsp + 96]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .err
    mov r14, rax
    lea rdi, [rel g_ext_arena]
    lea rsi, [rsp + 96]
    mov rdx, r14
    call arena_strdup
    mov [rsp + 16 + DNR_REDIR_PTR], rax
    mov [rsp + 16 + DNR_REDIR_LEN], r14d
    jmp .ar_next
.ar_skip:
    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .err
.ar_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .ar_end
    inc qword [rsp + JCTX_CUR]
    jmp .ar_kv
.ar_end:
    mov rdi, rsp
    mov esi, '}'
    call json_expect_char
    test eax, eax
    jz .err
    jmp .act_next

.act_req_hdrs:
    mov rdi, rsp
    mov esi, '['
    call json_expect_char
    test eax, eax
    jz .err
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ']'
    je .ah_end
.ah_item:
    mov rdi, rsp
    mov esi, '{'
    call json_expect_char
    test eax, eax
    jz .err
    mov rdi, rsp
    call json_skip_ws
    cmp eax, '}'
    je .ah_obj_end
.ah_kv:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .err
    mov r13, rax
    mov rdi, rsp
    mov esi, ':'
    call json_expect_char
    test eax, eax
    jz .err
    ; header / operation / value
    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_k_header]
    mov ecx, 6
    call str_eq
    test eax, eax
    jnz .ah_hdr
    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_k_operation]
    mov ecx, 9
    call str_eq
    test eax, eax
    jnz .ah_op
    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_k_value]
    mov ecx, 5
    call str_eq
    test eax, eax
    jnz .ah_val
    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .err
    jmp .ah_kv_next
.ah_hdr:
    mov rdi, rsp
    lea rsi, [rsp + 96]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .err
    lea rdi, [rel g_ext_arena]
    lea rsi, [rsp + 96]
    mov rdx, rax
    call arena_strdup
    mov [rsp + 16 + DNR_HDR_NAME_P], rax
    jmp .ah_kv_next
.ah_op:
    mov rdi, rsp
    lea rsi, [rsp + 96]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .err
    mov r14, rax
    lea rdi, [rsp + 96]
    mov rsi, r14
    lea rdx, [rel s_v_remove]
    mov ecx, 6
    call str_eq
    test eax, eax
    jnz .ah_op_rm
    mov dword [rsp + 16 + DNR_HDR_OP], 1
    jmp .ah_kv_next
.ah_op_rm:
    mov dword [rsp + 16 + DNR_HDR_OP], 2
    jmp .ah_kv_next
.ah_val:
    mov rdi, rsp
    lea rsi, [rsp + 96]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .err
    lea rdi, [rel g_ext_arena]
    lea rsi, [rsp + 96]
    mov rdx, rax
    call arena_strdup
    mov [rsp + 16 + DNR_HDR_VAL_P], rax
.ah_kv_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .ah_obj_end
    inc qword [rsp + JCTX_CUR]
    jmp .ah_kv
.ah_obj_end:
    mov rdi, rsp
    mov esi, '}'
    call json_expect_char
    test eax, eax
    jz .err
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .ah_end
    inc qword [rsp + JCTX_CUR]
    jmp .ah_item
.ah_end:
    mov rdi, rsp
    mov esi, ']'
    call json_expect_char
    test eax, eax
    jz .err

.act_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .act_end
    inc qword [rsp + JCTX_CUR]
    jmp .act_kv
.act_end:
    mov rdi, rsp
    mov esi, '}'
    call json_expect_char
    test eax, eax
    jz .err
    jmp .rule_next_kv

; ---- Parse "condition": { ... } ----
.k_condition:
    mov rdi, rsp
    mov esi, '{'
    call json_expect_char
    test eax, eax
    jz .err
    mov rdi, rsp
    call json_skip_ws
    cmp eax, '}'
    je .cond_end
.cond_kv:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .err
    mov r12, rax
    mov rdi, rsp
    mov esi, ':'
    call json_expect_char
    test eax, eax
    jz .err

    lea rdi, [rsp + 608]
    mov rsi, r12
    lea rdx, [rel s_k_url_filter]
    mov ecx, 9
    call str_eq
    test eax, eax
    jnz .cond_uf

    lea rdi, [rsp + 608]
    mov rsi, r12
    lea rdx, [rel s_k_res_types]
    mov ecx, 13
    call str_eq
    test eax, eax
    jnz .cond_rt

    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .err
    jmp .cond_next

.cond_uf:
    mov rdi, rsp
    lea rsi, [rsp + 96]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .err
    lea rdi, [rsp + 96]
    mov esi, eax
    lea rdx, [rsp + 16]
    call dnr_compile_filter
    jmp .cond_next

.cond_rt:
    mov dword [rsp + 16 + DNR_RES_MASK], 0
    mov rdi, rsp
    mov esi, '['
    call json_expect_char
    test eax, eax
    jz .err
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ']'
    je .rt_end
.rt_loop:
    mov rdi, rsp
    lea rsi, [rsp + 96]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .err
    mov r13, rax

    ; Map resourceType string to bitmask
    lea rdi, [rsp + 96]
    mov rsi, r13
    lea rdx, [rel s_v_main_frame]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .rt_1
    or dword [rsp + 16 + DNR_RES_MASK], (1 << 0)
    jmp .rt_next
.rt_1:
    lea rdi, [rsp + 96]
    mov rsi, r13
    lea rdx, [rel s_v_stylesheet]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .rt_2
    or dword [rsp + 16 + DNR_RES_MASK], (1 << 1)
    jmp .rt_next
.rt_2:
    lea rdi, [rsp + 96]
    mov rsi, r13
    lea rdx, [rel s_v_script]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .rt_3
    or dword [rsp + 16 + DNR_RES_MASK], (1 << 2)
    jmp .rt_next
.rt_3:
    lea rdi, [rsp + 96]
    mov rsi, r13
    lea rdx, [rel s_v_image]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .rt_4
    or dword [rsp + 16 + DNR_RES_MASK], (1 << 3)
    jmp .rt_next
.rt_4:
    lea rdi, [rsp + 96]
    mov rsi, r13
    lea rdx, [rel s_v_xhr]
    mov ecx, 14
    call str_eq
    test eax, eax
    jz .rt_5
    or dword [rsp + 16 + DNR_RES_MASK], (1 << 4)
    jmp .rt_next
.rt_5:
    lea rdi, [rsp + 96]
    mov rsi, r13
    lea rdx, [rel s_v_sub_frame]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .rt_6
    or dword [rsp + 16 + DNR_RES_MASK], (1 << 6)
    jmp .rt_next
.rt_6:
    ; "other" or other subresource types -> bit 5
    or dword [rsp + 16 + DNR_RES_MASK], (1 << 5)

.rt_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .rt_end
    inc qword [rsp + JCTX_CUR]
    jmp .rt_loop
.rt_end:
    mov rdi, rsp
    mov esi, ']'
    call json_expect_char
    test eax, eax
    jz .err

.cond_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .cond_end
    inc qword [rsp + JCTX_CUR]
    jmp .cond_kv
.cond_end:
    mov rdi, rsp
    mov esi, '}'
    call json_expect_char
    test eax, eax
    jz .err

.rule_next_kv:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .rule_obj_end
    inc qword [rsp + JCTX_CUR]
    jmp .rule_kv

.rule_obj_end:
    mov rdi, rsp
    mov esi, '}'
    call json_expect_char
    test eax, eax
    jz .err

    lea rdi, [rsp + 16]
    call dnr_insert_rule
    inc qword [rsp + 88]

    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .done_arr
    inc qword [rsp + JCTX_CUR]
    jmp .rule_loop

.done_arr:
    mov rdi, rsp
    mov esi, ']'
    call json_expect_char
    test eax, eax
    jz .err
    mov rax, [rsp + 88]
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 688
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Manifest V3 Loader: ext_load_one_dir(rdi=dir_ptr, esi=dir_len) -> rax (0/-1)
; ============================================================================
ext_load_one_dir:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout:
    ;   [rsp + 0   .. 15 ] : JsonCtx
    ;   [rsp + 16  .. 23 ] : dir_ptr
    ;   [rsp + 24  .. 31 ] : dir_len (qword)
    ;   [rsp + 32  .. 39 ] : manifest_buf ptr
    ;   [rsp + 40  .. 47 ] : manifest_len
    ;   [rsp + 48  .. 55 ] : manifest_version (i64)
    ;   [rsp + 56  .. 63 ] : ext_ptr
    ;   [rsp + 64  .. 67 ] : orig_cs_count
    ;   [rsp + 68  .. 71 ] : orig_dnr_count
    ;   [rsp + 72  .. 79 ] : tmp_ptr
    ;   [rsp + 80  .. 87 ] : tmp_len / tmp_int
    ;   [rsp + 88  .. 91 ] : enabled flag
    ;   [rsp + 92  .. 95 ] : rule_path_len
    ;   [rsp + 96  .. 607] : path_buf (512 bytes)
    ;   [rsp + 608 .. 1119]: str_buf (512 bytes)
    ;   [rsp + 1120.. 1183]: key_buf (64 bytes)
    ;   [rsp + 1184.. 1439]: rule_path_buf (256 bytes)
    sub rsp, 1456

    mov eax, [rel g_ext_count]
    cmp eax, EXT_MAX
    jae .fail_early

    mov [rsp + 16], rdi
    mov [rsp + 24], rsi
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], 0
    mov qword [rsp + 48], 0
    mov eax, [rel g_cs_count]
    mov [rsp + 64], eax
    mov eax, [rel g_dnr_count]
    mov [rsp + 68], eax

    ; Point to next ExtInfo slot and zero it
    mov eax, [rel g_ext_count]
    shl eax, 6
    lea rbx, [rel g_exts]
    add rbx, rax
    mov [rsp + 56], rbx
    mov rdi, rbx
    mov esi, EXT_SIZE
    call mem_zero

    ; Store dir string in arena
    lea rdi, [rel g_ext_arena]
    mov rsi, [rsp + 16]
    mov rdx, [rsp + 24]
    call arena_strdup
    mov [rbx + EXT_DIR_PTR], rax
    mov eax, [rsp + 24]
    mov [rbx + EXT_DIR_LEN], eax

    ; Build <dir>/manifest.json
    mov rdi, [rsp + 16]
    mov esi, [rsp + 24]
    lea rdx, [rel s_manifest_json]
    mov ecx, 13
    lea r8, [rsp + 96]
    mov r9d, 512
    call ext_build_path
    test rax, rax
    js .fail_rollback

    ; Read manifest.json into temporary pages
    lea rdi, [rsp + 96]
    xor esi, esi                ; 0 = pages
    lea rdx, [rsp + 32]
    lea rcx, [rsp + 40]
    call ext_read_file_raw
    test rax, rax
    js .fail_rollback

    ; Init JsonCtx
    mov rax, [rsp + 32]
    mov [rsp + JCTX_CUR], rax
    add rax, [rsp + 40]
    mov [rsp + JCTX_END], rax

    ; Expect top-level '{'
    mov rdi, rsp
    mov esi, '{'
    call json_expect_char
    test eax, eax
    jz .fail_free

    mov rdi, rsp
    call json_skip_ws
    cmp eax, '}'
    je .top_end

.top_kv:
    mov rdi, rsp
    lea rsi, [rsp + 1120]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r12, rax

    mov rdi, rsp
    mov esi, ':'
    call json_expect_char
    test eax, eax
    jz .fail_free

    ; "manifest_version"
    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_manifest_version]
    mov ecx, 16
    call str_eq
    test eax, eax
    jnz .m_ver

    ; "name"
    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_name]
    mov ecx, 4
    call str_eq
    test eax, eax
    jnz .m_name

    ; "version"
    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_version]
    mov ecx, 7
    call str_eq
    test eax, eax
    jnz .m_version

    ; "permissions"
    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_permissions]
    mov ecx, 11
    call str_eq
    test eax, eax
    jnz .m_perms

    ; "content_scripts"
    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_content_scripts]
    mov ecx, 15
    call str_eq
    test eax, eax
    jnz .m_cs

    ; "declarative_net_request"
    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_dnr]
    mov ecx, 23
    call str_eq
    test eax, eax
    jnz .m_dnr

    ; Skip unknown keys (description, host_permissions, icons, etc.)
    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .fail_free
    jmp .top_next

.m_ver:
    mov rdi, rsp
    lea rsi, [rsp + 48]
    call json_parse_int
    test eax, eax
    jz .fail_free
    jmp .top_next

.m_name:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r13, rax
    lea rdi, [rel g_ext_arena]
    lea rsi, [rsp + 608]
    mov rdx, r13
    call arena_strdup
    mov rbx, [rsp + 56]
    mov [rbx + EXT_NAME_PTR], rax
    mov [rbx + EXT_NAME_LEN], r13d
    jmp .top_next

.m_version:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r13, rax
    lea rdi, [rel g_ext_arena]
    lea rsi, [rsp + 608]
    mov rdx, r13
    call arena_strdup
    mov rbx, [rsp + 56]
    mov [rbx + EXT_VER_PTR], rax
    mov [rbx + EXT_VER_LEN], r13d
    jmp .top_next

.m_perms:
    mov rdi, rsp
    mov esi, '['
    call json_expect_char
    test eax, eax
    jz .fail_free
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ']'
    je .mp_end
.mp_loop:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r13, rax
    mov rbx, [rsp + 56]

    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_v_dnr_perm]
    mov ecx, 21
    call str_eq
    test eax, eax
    jz .mp_st
    or dword [rbx + EXT_PERMS], 1
    jmp .mp_next
.mp_st:
    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_v_storage_perm]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .mp_at
    or dword [rbx + EXT_PERMS], 2
    jmp .mp_next
.mp_at:
    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_v_activetab_perm]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .mp_sc
    or dword [rbx + EXT_PERMS], 4
    jmp .mp_next
.mp_sc:
    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_v_scripting_perm]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .mp_next
    or dword [rbx + EXT_PERMS], 8
.mp_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .mp_end
    inc qword [rsp + JCTX_CUR]
    jmp .mp_loop
.mp_end:
    mov rdi, rsp
    mov esi, ']'
    call json_expect_char
    test eax, eax
    jz .fail_free
    jmp .top_next

; ---- Parse "content_scripts": [ { matches, css, js, run_at }, ... ] ----
.m_cs:
    mov rdi, rsp
    mov esi, '['
    call json_expect_char
    test eax, eax
    jz .fail_free
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ']'
    je .cs_arr_end
.cs_item:
    mov eax, [rel g_cs_count]
    cmp eax, EXT_MAX_CS
    jb .cs_alloc_slot
    ; Full: skip object
    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .fail_free
    jmp .cs_arr_next
.cs_alloc_slot:
    imul rax, rax, CS_SIZE
    lea r14, [rel g_cs]
    add r14, rax                ; r14 = ContentScript*
    mov rdi, r14
    mov esi, CS_SIZE
    call mem_zero
    mov eax, [rel g_ext_count]
    mov [r14 + CS_EXT_IDX], eax
    mov dword [r14 + CS_RUN_AT], 1 ; default document_end

    mov rdi, rsp
    mov esi, '{'
    call json_expect_char
    test eax, eax
    jz .fail_free
    mov rdi, rsp
    call json_skip_ws
    cmp eax, '}'
    je .cs_obj_end
.cs_kv:
    mov rdi, rsp
    lea rsi, [rsp + 1120]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r12, rax
    mov rdi, rsp
    mov esi, ':'
    call json_expect_char
    test eax, eax
    jz .fail_free

    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_matches]
    mov ecx, 7
    call str_eq
    test eax, eax
    jnz .cs_matches

    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_css]
    mov ecx, 3
    call str_eq
    test eax, eax
    jnz .cs_css

    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_js]
    mov ecx, 2
    call str_eq
    test eax, eax
    jnz .cs_js

    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_run_at]
    mov ecx, 6
    call str_eq
    test eax, eax
    jnz .cs_run_at

    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .fail_free
    jmp .cs_kv_next

.cs_matches:
    mov rdi, rsp
    mov esi, '['
    call json_expect_char
    test eax, eax
    jz .fail_free
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ']'
    je .csm_end
.csm_loop:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r13, rax
    mov eax, [r14 + CS_MATCH_CNT]
    cmp eax, EXT_MAX_CS_MATCHES
    jae .csm_next
    lea rdi, [rel g_ext_arena]
    lea rsi, [rsp + 608]
    mov rdx, r13
    call arena_strdup
    mov ecx, [r14 + CS_MATCH_CNT]
    mov [r14 + CS_MATCH_PTRS + rcx * 8], rax
    mov [r14 + CS_MATCH_LENS + rcx * 4], r13d
    inc dword [r14 + CS_MATCH_CNT]
.csm_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .csm_end
    inc qword [rsp + JCTX_CUR]
    jmp .csm_loop
.csm_end:
    mov rdi, rsp
    mov esi, ']'
    call json_expect_char
    test eax, eax
    jz .fail_free
    jmp .cs_kv_next

.cs_css:
    mov rdi, rsp
    mov esi, '['
    call json_expect_char
    test eax, eax
    jz .fail_free
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ']'
    je .csc_end
.csc_loop:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r13, rax
    cmp dword [r14 + CS_CSS_CNT], EXT_MAX_CS_FILES
    jae .csc_next
    ; Build <dir>/<css_file> and read into mmap arena
    mov rdi, [rsp + 16]
    mov esi, [rsp + 24]
    lea rdx, [rsp + 608]
    mov ecx, r13d
    lea r8, [rsp + 96]
    mov r9d, 512
    call ext_build_path
    test rax, rax
    js .fail_free
    lea rdi, [rsp + 96]
    mov esi, 1                  ; into mmap arena
    lea rdx, [rsp + 72]
    lea rcx, [rsp + 80]
    call ext_read_file_raw
    test rax, rax
    js .fail_free
    mov ecx, [r14 + CS_CSS_CNT]
    mov rax, [rsp + 72]
    mov [r14 + CS_CSS_PTRS + rcx * 8], rax
    mov eax, [rsp + 80]
    mov [r14 + CS_CSS_LENS + rcx * 4], eax
    inc dword [r14 + CS_CSS_CNT]
.csc_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .csc_end
    inc qword [rsp + JCTX_CUR]
    jmp .csc_loop
.csc_end:
    mov rdi, rsp
    mov esi, ']'
    call json_expect_char
    test eax, eax
    jz .fail_free
    jmp .cs_kv_next

.cs_js:
    mov rdi, rsp
    mov esi, '['
    call json_expect_char
    test eax, eax
    jz .fail_free
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ']'
    je .csj_end
.csj_loop:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 512
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r13, rax
    cmp dword [r14 + CS_JS_CNT], EXT_MAX_CS_FILES
    jae .csj_next
    mov rdi, [rsp + 16]
    mov esi, [rsp + 24]
    lea rdx, [rsp + 608]
    mov ecx, r13d
    lea r8, [rsp + 96]
    mov r9d, 512
    call ext_build_path
    test rax, rax
    js .fail_free
    lea rdi, [rsp + 96]
    mov esi, 1                  ; into mmap arena
    lea rdx, [rsp + 72]
    lea rcx, [rsp + 80]
    call ext_read_file_raw
    test rax, rax
    js .fail_free
    mov ecx, [r14 + CS_JS_CNT]
    mov rax, [rsp + 72]
    mov [r14 + CS_JS_PTRS + rcx * 8], rax
    mov eax, [rsp + 80]
    mov [r14 + CS_JS_LENS + rcx * 4], eax
    inc dword [r14 + CS_JS_CNT]
.csj_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .csj_end
    inc qword [rsp + JCTX_CUR]
    jmp .csj_loop
.csj_end:
    mov rdi, rsp
    mov esi, ']'
    call json_expect_char
    test eax, eax
    jz .fail_free
    jmp .cs_kv_next

.cs_run_at:
    mov rdi, rsp
    lea rsi, [rsp + 608]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r13, rax
    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_v_doc_start]
    mov ecx, 14
    call str_eq
    test eax, eax
    jz .ra_idle
    mov dword [r14 + CS_RUN_AT], 0
    jmp .cs_kv_next
.ra_idle:
    lea rdi, [rsp + 608]
    mov rsi, r13
    lea rdx, [rel s_v_doc_idle]
    mov ecx, 13
    call str_eq
    test eax, eax
    jz .cs_kv_next
    mov dword [r14 + CS_RUN_AT], 2

.cs_kv_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .cs_obj_end
    inc qword [rsp + JCTX_CUR]
    jmp .cs_kv
.cs_obj_end:
    mov rdi, rsp
    mov esi, '}'
    call json_expect_char
    test eax, eax
    jz .fail_free
    inc dword [rel g_cs_count]
    mov rbx, [rsp + 56]
    inc dword [rbx + EXT_CS_COUNT]
.cs_arr_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .cs_arr_end
    inc qword [rsp + JCTX_CUR]
    jmp .cs_item
.cs_arr_end:
    mov rdi, rsp
    mov esi, ']'
    call json_expect_char
    test eax, eax
    jz .fail_free
    jmp .top_next

; ---- Parse "declarative_net_request": { "rule_resources": [ { "path": ..., "enabled": ... } ] } ----
.m_dnr:
    mov rdi, rsp
    mov esi, '{'
    call json_expect_char
    test eax, eax
    jz .fail_free
    mov rdi, rsp
    call json_skip_ws
    cmp eax, '}'
    je .dnr_end
.dnr_kv:
    mov rdi, rsp
    lea rsi, [rsp + 1120]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r12, rax
    mov rdi, rsp
    mov esi, ':'
    call json_expect_char
    test eax, eax
    jz .fail_free

    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_rule_resources]
    mov ecx, 14
    call str_eq
    test eax, eax
    jnz .dnr_rr

    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .fail_free
    jmp .dnr_next

.dnr_rr:
    mov rdi, rsp
    mov esi, '['
    call json_expect_char
    test eax, eax
    jz .fail_free
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ']'
    je .rr_end
.rr_item:
    mov dword [rsp + 88], 1     ; enabled = 1
    mov dword [rsp + 92], 0     ; rule_path_len = 0
    mov rdi, rsp
    mov esi, '{'
    call json_expect_char
    test eax, eax
    jz .fail_free
    mov rdi, rsp
    call json_skip_ws
    cmp eax, '}'
    je .rr_obj_end
.rr_kv:
    mov rdi, rsp
    lea rsi, [rsp + 1120]
    mov edx, 64
    call json_parse_string
    test rax, rax
    js .fail_free
    mov r12, rax
    mov rdi, rsp
    mov esi, ':'
    call json_expect_char
    test eax, eax
    jz .fail_free

    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_path]
    mov ecx, 4
    call str_eq
    test eax, eax
    jnz .rr_path

    lea rdi, [rsp + 1120]
    mov rsi, r12
    lea rdx, [rel s_k_enabled]
    mov ecx, 7
    call str_eq
    test eax, eax
    jnz .rr_enabled

    mov rdi, rsp
    call json_skip_value
    test eax, eax
    jz .fail_free
    jmp .rr_kv_next

.rr_path:
    mov rdi, rsp
    lea rsi, [rsp + 1184]
    mov edx, 256
    call json_parse_string
    test rax, rax
    js .fail_free
    mov [rsp + 92], eax
    jmp .rr_kv_next

.rr_enabled:
    mov rdi, rsp
    lea rsi, [rsp + 88]
    call json_parse_bool
    test eax, eax
    jz .fail_free

.rr_kv_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .rr_obj_end
    inc qword [rsp + JCTX_CUR]
    jmp .rr_kv

.rr_obj_end:
    mov rdi, rsp
    mov esi, '}'
    call json_expect_char
    test eax, eax
    jz .fail_free

    ; Load rules file if enabled && path_len > 0
    cmp dword [rsp + 88], 0
    je .rr_next
    mov ecx, [rsp + 92]
    test ecx, ecx
    jz .rr_next

    mov rdi, [rsp + 16]
    mov esi, [rsp + 24]
    lea rdx, [rsp + 1184]
    lea r8, [rsp + 96]
    mov r9d, 512
    call ext_build_path
    test rax, rax
    js .fail_free

    lea rdi, [rsp + 96]
    xor esi, esi                ; temporary pages
    lea rdx, [rsp + 72]
    lea rcx, [rsp + 80]
    call ext_read_file_raw
    test rax, rax
    js .fail_free

    mov rdi, [rsp + 72]
    mov rsi, [rsp + 80]
    call parse_dnr_rules_json
    mov r15, rax
    mov rdi, [rsp + 72]
    mov rsi, [rsp + 80]
    inc rsi
    call mem_free_pages
    mov rax, r15
    test rax, rax
    js .fail_free
    mov rbx, [rsp + 56]
    add [rbx + EXT_RULE_COUNT], eax

.rr_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .rr_end
    inc qword [rsp + JCTX_CUR]
    jmp .rr_item
.rr_end:
    mov rdi, rsp
    mov esi, ']'
    call json_expect_char
    test eax, eax
    jz .fail_free

.dnr_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .dnr_end
    inc qword [rsp + JCTX_CUR]
    jmp .dnr_kv
.dnr_end:
    mov rdi, rsp
    mov esi, '}'
    call json_expect_char
    test eax, eax
    jz .fail_free

.top_next:
    mov rdi, rsp
    call json_skip_ws
    cmp eax, ','
    jne .top_end
    inc qword [rsp + JCTX_CUR]
    jmp .top_kv

.top_end:
    mov rdi, rsp
    mov esi, '}'
    call json_expect_char
    test eax, eax
    jz .fail_free

    ; Free manifest.json buffer
    mov rdi, [rsp + 32]
    mov rsi, [rsp + 40]
    inc rsi
    call mem_free_pages
    mov qword [rsp + 32], 0

    ; Enforce Manifest V3!
    cmp qword [rsp + 48], 3
    jne .fail_rollback

    ; Commit extension slot
    mov rbx, [rsp + 56]
    mov dword [rbx + EXT_ACTIVE], 1
    inc dword [rel g_ext_count]
    xor eax, eax
    jmp .ret

.fail_free:
    mov rdi, [rsp + 32]
    test rdi, rdi
    jz .fail_rollback
    mov rsi, [rsp + 40]
    inc rsi
    call mem_free_pages
.fail_rollback:
    mov eax, [rsp + 64]
    mov [rel g_cs_count], eax
    mov eax, [rsp + 68]
    mov [rel g_dnr_count], eax
.fail_early:
    mov rax, -1
.ret:
    add rsp, 1456
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; ext_load_dir(rdi=dir_path_cstr) -> rax (0 ok, -1 err)
; Supports single path or comma-separated list of extension directories.
; ============================================================================
ext_load_dir:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 520                ; segment buffer [rsp..511]

    test rdi, rdi
    jz .err
    mov r12, rdi

    ; Auto-init arena if ext_init() was not called yet
    lea rax, [rel g_ext_arena]
    cmp qword [rax + ARENA_BASE], 0
    jne .arena_ready
    call ext_init
.arena_ready:
    xor r14d, r14d              ; loaded_any = 0

.seg_loop:
    ; Skip leading spaces / commas
.skip_lead:
    movzx eax, byte [r12]
    test al, al
    jz .finish
    cmp al, ','
    je .sl_inc
    cmp al, ' '
    je .sl_inc
    cmp al, 9
    je .sl_inc
    jmp .scan_seg
.sl_inc:
    inc r12
    jmp .skip_lead

.scan_seg:
    mov rbx, r12                ; seg_start
.find_end:
    movzx eax, byte [r12]
    test al, al
    jz .have_seg
    cmp al, ','
    je .have_seg
    inc r12
    jmp .find_end

.have_seg:
    mov r13, r12
    sub r13, rbx                ; seg_len
    ; Trim trailing spaces
.trim_end:
    test r13, r13
    jz .seg_loop
    movzx eax, byte [rbx + r13 - 1]
    cmp al, ' '
    je .te_dec
    cmp al, 9
    je .te_dec
    jmp .copy_seg
.te_dec:
    dec r13
    jmp .trim_end

.copy_seg:
    cmp r13, 511
    jae .err
    mov rdi, rsp
    mov rsi, rbx
    mov rdx, r13
    call mem_copy
    mov byte [rsp + r13], 0

    mov rdi, rsp
    mov esi, r13d
    call ext_load_one_dir
    test rax, rax
    js .err
    mov r14d, 1
    jmp .seg_loop

.finish:
    test r14d, r14d
    jz .err
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 520
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Ultra-Fast declarativeNetRequest Matcher
; ============================================================================

; dnr_match_at(rdi=url_lc, esi=url_len, edx=u_pos, rcx=pat, r8d=pat_len, r9d=flags) -> eax (1/0)
; Iterative O(N) wildcard + '^' separator + end-anchor matcher.
dnr_match_at:
    push rbx
    push r12
    push r13
    ; rdi = url_lc, esi = url_len, edx = u, rcx = pat, r8d = pat_len, r9d = flags
    xor r10d, r10d              ; p = 0
    mov r11d, -1                ; star_p = -1
    xor ebx, ebx                ; star_u = 0

.loop:
    cmp r10d, r8d
    jae .pat_done
    movzx eax, byte [rcx + r10]
    cmp al, '*'
    je .got_star
    cmp al, '^'
    je .got_sep
    ; Literal char match
    cmp edx, esi
    jae .backtrack
    cmp al, [rdi + rdx]
    jne .backtrack
    inc edx
    inc r10d
    jmp .loop

.got_star:
    inc r10d
    mov r11d, r10d              ; star_p = p + 1
    mov ebx, edx                ; star_u = u
    jmp .loop

.got_sep:
    cmp edx, esi
    jae .sep_eof
    movzx eax, byte [rdi + rdx]
    ; Inline is_sep check for maximum speed
    cmp al, 'a'
    jb .s_num
    cmp al, 'z'
    jbe .backtrack
    jmp .sep_ok
.s_num:
    cmp al, '0'
    jb .s_sym
    cmp al, '9'
    jbe .backtrack
.s_sym:
    cmp al, '_'
    je .backtrack
    cmp al, '-'
    je .backtrack
    cmp al, '.'
    je .backtrack
    cmp al, '%'
    je .backtrack
.sep_ok:
    inc edx
.sep_eof:
    inc r10d
    jmp .loop

.pat_done:
    test r9d, DNR_F_END_ANCHOR
    jz .match_yes
    cmp edx, esi
    je .match_yes
    ; Fall through to backtrack if star available

.backtrack:
    cmp r11d, 0
    jl .match_no
    cmp ebx, esi
    jae .match_no
    inc ebx
    mov edx, ebx
    mov r10d, r11d
    jmp .loop

.match_yes:
    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret
.match_no:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; ext_check_request(rdi=url_ptr, esi=url_len, edx=res_type,
;                   rcx=redirect_out_buf, r8d=redirect_cap) -> eax
;
; res_type: 0=main_frame, 1=stylesheet, 2=script, 3=image, 4=xhr, 5=other
; Returns:
;   0 = allow
;   1 = BLOCK (increments g_ext_blocked_count)
;   2 = REDIRECT (writes NUL-terminated URL to redirect_out_buf, len in edx)
;   3 = allow with header modification
; ============================================================================
ext_check_request:
    ; Fast exit when no rules loaded
    cmp dword [rel g_dnr_count], 0
    je .ret_allow_fast
    test rdi, rdi
    jz .ret_allow_fast
    test esi, esi
    jle .ret_allow_fast

    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout:
    ;   [rsp + 0   .. 1023]: url_lc (lowercased URL)
    ;   [rsp + 1024.. 1031]: redirect_out_buf
    ;   [rsp + 1032.. 1035]: redirect_cap
    ;   [rsp + 1036.. 1039]: res_type_bit
    ;   [rsp + 1040.. 1043]: host_start
    ;   [rsp + 1044.. 1047]: host_end
    ;   [rsp + 1048.. 1051]: url_len
    sub rsp, 1072

    mov [rsp + 1024], rcx
    mov [rsp + 1032], r8d
    cmp edx, 31
    jbe .rt_ok
    mov edx, 5
.rt_ok:
    mov [rsp + 1036], edx

    cmp esi, 1023
    jbe .ulen_ok
    mov esi, 1023
.ulen_ok:
    mov [rsp + 1048], esi

    ; Lowercase URL once + locate "://" and host [host_start .. host_end)
    xor ecx, ecx
    mov r10d, -1                ; host_start
.lc_url:
    cmp ecx, esi
    jae .lc_url_done
    movzx eax, byte [rdi + rcx]
    cmp al, 'A'
    jb .lcu_st
    cmp al, 'Z'
    ja .lcu_st
    add al, 32
.lcu_st:
    mov [rsp + rcx], al
    inc ecx
    jmp .lc_url
.lc_url_done:
    mov byte [rsp + rsi], 0

    ; Find "://"
    xor ecx, ecx
    lea edx, [esi - 3]
.find_scheme:
    cmp ecx, edx
    jg .no_scheme
    cmp byte [rsp + rcx], ':'
    jne .fs_inc
    cmp word [rsp + rcx + 1], "//"
    jne .fs_inc
    lea r10d, [ecx + 3]         ; host_start
    jmp .find_host_end
.fs_inc:
    inc ecx
    jmp .find_scheme
.no_scheme:
    xor r10d, r10d
.find_host_end:
    mov ecx, r10d
.fhe_loop:
    cmp ecx, esi
    jae .fhe_done
    movzx eax, byte [rsp + rcx]
    cmp al, '/'
    je .fhe_done
    cmp al, '?'
    je .fhe_done
    cmp al, '#'
    je .fhe_done
    cmp al, ':'
    je .fhe_done
    cmp al, '@'
    jne .fhe_inc
    lea r10d, [ecx + 1]         ; skip userinfo@
.fhe_inc:
    inc ecx
    jmp .fhe_loop
.fhe_done:
    mov [rsp + 1040], r10d      ; host_start
    mov [rsp + 1044], ecx       ; host_end

    ; Evaluate rules in priority order (0 .. g_dnr_count - 1)
    xor ebx, ebx                ; rule_idx = 0
    mov r14d, [rel g_dnr_count]
    lea r15, [rel g_dnr_rules]
    mov r13d, [rsp + 1036]      ; res_type bit

.rule_loop:
    cmp ebx, r14d
    jae .allow_exit

    mov eax, ebx
    shl eax, 6
    lea r12, [r15 + rax]        ; r12 = DnrRule*

    ; Check resourceType bitmask
    mov eax, [r12 + DNR_RES_MASK]
    bt eax, r13d
    jnc .next_rule

    mov r8d, [r12 + DNR_FILTER_LEN]
    test r8d, r8d
    jz .rule_matched            ; empty urlFilter matches all

    mov rcx, [r12 + DNR_FILTER_PTR]
    mov r9d, [r12 + DNR_FLAGS]

    ; ---- Fast Path: DNR_F_FAST_DOMAIN ("||domain^") ----
    test r9d, DNR_F_FAST_DOMAIN
    jz .chk_domain_anchor
    mov eax, [rsp + 1044]       ; host_end
    mov edx, [rsp + 1040]       ; host_start
    sub eax, edx                ; host_len
    cmp eax, r8d
    jb .next_rule
    sub eax, r8d                ; offset within host
    add edx, eax                ; start idx in rsp
    ; If offset > 0, preceding char must be '.'
    test eax, eax
    jz .fd_cmp
    cmp byte [rsp + rdx - 1], '.'
    jne .next_rule
.fd_cmp:
    ; Compare r8d bytes: [rsp + rdx] vs [rcx]
    xor eax, eax
.fd_loop:
    cmp eax, r8d
    jae .rule_matched
    mov r10b, [rsp + rdx]
    cmp r10b, [rcx + rax]
    jne .next_rule
    inc rdx
    inc rax
    jmp .fd_loop

.chk_domain_anchor:
    test r9d, DNR_F_DOMAIN_ANCHOR
    jz .chk_start_anchor
    ; Try host_start and after each '.' in [host_start .. host_end)
    mov edx, [rsp + 1040]       ; pos = host_start
    mov r10d, [rsp + 1044]      ; host_end
.dom_try:
    cmp edx, r10d
    jae .next_rule
    push rdx
    push r10
    mov rdi, rsp
    add rdi, 16                 ; url_lc
    mov esi, [rsp + 1048 + 16]
    mov rcx, [r12 + DNR_FILTER_PTR]
    mov r8d, [r12 + DNR_FILTER_LEN]
    mov r9d, [r12 + DNR_FLAGS]
    call dnr_match_at
    pop r10
    pop rdx
    test eax, eax
    jnz .rule_matched
    ; Advance edx past next '.' inside host
.dom_dot:
    cmp edx, r10d
    jae .next_rule
    movzx eax, byte [rsp + rdx]
    inc edx
    cmp al, '.'
    je .dom_try
    jmp .dom_dot

.chk_start_anchor:
    test r9d, DNR_F_START_ANCHOR
    jz .unanchored
    mov rdi, rsp
    mov esi, [rsp + 1048]
    xor edx, edx
    call dnr_match_at
    test eax, eax
    jnz .rule_matched
    jmp .next_rule

.unanchored:
    ; Scan positions in url_lc; skip quickly using first pattern byte if literal
    movzx r10d, byte [rcx]      ; first char of pattern
    xor edx, edx                ; pos = 0
    mov esi, [rsp + 1048]       ; url_len
.ua_loop:
    cmp edx, esi
    jae .next_rule
    cmp r10b, '*'
    je .ua_try
    cmp r10b, '^'
    je .ua_try
    cmp [rsp + rdx], r10b
    jne .ua_inc
.ua_try:
    push rdx
    push r10
    mov rdi, rsp
    add rdi, 16
    mov esi, [rsp + 1048 + 16]
    mov rcx, [r12 + DNR_FILTER_PTR]
    mov r8d, [r12 + DNR_FILTER_LEN]
    mov r9d, [r12 + DNR_FLAGS]
    call dnr_match_at
    pop r10
    pop rdx
    test eax, eax
    jnz .rule_matched
    mov esi, [rsp + 1048]
.ua_inc:
    inc edx
    jmp .ua_loop

.next_rule:
    inc ebx
    jmp .rule_loop

.rule_matched:
    mov eax, [r12 + DNR_ACTION]
    cmp eax, DNR_ACT_BLOCK
    je .do_block
    cmp eax, DNR_ACT_REDIRECT
    je .do_redirect
    cmp eax, DNR_ACT_MODHDR
    je .do_modhdr
    ; DNR_ACT_ALLOW
    xor eax, eax
    jmp .done

.do_block:
    inc dword [rel g_ext_blocked_count]
    mov eax, 1
    jmp .done

.do_redirect:
    mov rdi, [rsp + 1024]       ; redirect_out_buf
    mov ecx, [rsp + 1032]       ; redirect_cap
    xor edx, edx
    test rdi, rdi
    jz .redir_ret
    test ecx, ecx
    jle .redir_ret
    dec ecx
    mov r8d, [r12 + DNR_REDIR_LEN]
    cmp r8d, ecx
    jbe .rlen_ok
    mov r8d, ecx
.rlen_ok:
    mov rsi, [r12 + DNR_REDIR_PTR]
    test rsi, rsi
    jz .redir_nul
    mov edx, r8d
    push r8
    push rdi
    call mem_copy
    pop rdi
    pop r8
.redir_nul:
    mov byte [rdi + r8], 0
    mov edx, r8d                ; redirected URL length in edx
.redir_ret:
    mov eax, 2
    jmp .done

.do_modhdr:
    mov [rel g_last_mod_rule], ebx
    mov eax, 3
    jmp .done

.allow_exit:
    xor eax, eax
.done:
    add rsp, 1072
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.ret_allow_fast:
    xor eax, eax
    ret

; ============================================================================
; Content Script URL Match Pattern Matching
; ============================================================================

; wildcard_match_ci(rdi=str, esi=slen, rdx=pat, ecx=plen) -> eax (1/0)
; Case-insensitive '*' wildcard matcher (full-string match).
wildcard_match_ci:
    push rbx
    xor r8d, r8d                ; s = 0
    xor r9d, r9d                ; p = 0
    mov r10d, -1                ; star_p = -1
    xor r11d, r11d              ; star_s = 0
.loop:
    cmp r8d, esi
    jae .s_done
    cmp r9d, ecx
    jae .bt
    movzx eax, byte [rdx + r9]
    cmp al, '*'
    je .star
    movzx ebx, byte [rdi + r8]
    ; Lowercase al & bl
    cmp al, 'A'
    jb .a_ok
    cmp al, 'Z'
    ja .a_ok
    add al, 32
.a_ok:
    cmp bl, 'A'
    jb .b_ok
    cmp bl, 'Z'
    ja .b_ok
    add bl, 32
.b_ok:
    cmp al, bl
    jne .bt
    inc r8d
    inc r9d
    jmp .loop
.star:
    inc r9d
    mov r10d, r9d
    mov r11d, r8d
    jmp .loop
.bt:
    cmp r10d, 0
    jl .no
    inc r11d
    mov r8d, r11d
    mov r9d, r10d
    jmp .loop
.s_done:
    cmp r9d, ecx
    jae .yes
    cmp byte [rdx + r9], '*'
    jne .no
    inc r9d
    jmp .s_done
.yes:
    mov eax, 1
    pop rbx
    ret
.no:
    xor eax, eax
    pop rbx
    ret

; ext_url_matches_pattern(rdi=url, esi=ulen, rdx=pat, ecx=plen) -> eax (1/0)
; Supports Chrome MV3 match patterns:
;   <all_urls>, *://*/*, http://127.0.0.1/*, https://*.example.com/*, file:///*
ext_url_matches_pattern:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack locals:
    ;   [rsp+0..7]   : url_ptr
    ;   [rsp+8..11]  : url_len
    ;   [rsp+16..23] : pat_ptr
    ;   [rsp+24..27] : pat_len
    ;   [rsp+32..35] : u_scheme_len
    ;   [rsp+36..39] : u_host_off
    ;   [rsp+40..43] : u_host_len (without :port)
    ;   [rsp+44..47] : u_path_off
    ;   [rsp+48..51] : u_path_len
    sub rsp, 64

    mov [rsp + 0], rdi
    mov [rsp + 8], esi
    mov [rsp + 16], rdx
    mov [rsp + 24], ecx

    ; Split URL into scheme, host (strip :port), path
    mov r12, [rsp + 0]
    mov r13d, [rsp + 8]
    xor eax, eax
    lea edx, [r13d - 3]
.u_sch:
    cmp eax, edx
    jg .no
    cmp byte [r12 + rax], ':'
    jne .u_sch_inc
    cmp word [r12 + rax + 1], "//"
    je .u_sch_ok
.u_sch_inc:
    inc eax
    jmp .u_sch
.u_sch_ok:
    mov [rsp + 32], eax         ; u_scheme_len

    ; Check "<all_urls>" (matches any URL with a valid scheme://)
    mov rdi, [rsp + 16]
    mov esi, [rsp + 24]
    lea rdx, [rel s_v_all_urls]
    mov ecx, 10
    call str_eq
    test eax, eax
    jnz .yes

    mov eax, [rsp + 32]
    add eax, 3
    mov [rsp + 36], eax         ; u_host_off
    mov ecx, eax
    mov ebx, -1                 ; colon_pos
.u_hend:
    cmp ecx, r13d
    jae .u_hend_ok
    movzx edx, byte [r12 + rcx]
    cmp dl, '/'
    je .u_hend_ok
    cmp dl, '?'
    je .u_hend_ok
    cmp dl, ':'
    jne .u_hend_inc
    cmp ebx, -1
    jne .u_hend_inc
    mov ebx, ecx
.u_hend_inc:
    inc ecx
    jmp .u_hend
.u_hend_ok:
    ; host_len = (colon_pos != -1 ? colon_pos : ecx) - u_host_off
    mov edx, ecx
    cmp ebx, -1
    je .u_hlen_set
    mov edx, ebx
.u_hlen_set:
    sub edx, [rsp + 36]
    mov [rsp + 40], edx         ; u_host_len
    mov [rsp + 44], ecx         ; u_path_off
    mov edx, r13d
    sub edx, ecx
    mov [rsp + 48], edx         ; u_path_len

    ; Split pattern into p_scheme, p_host, p_path
    mov r14, [rsp + 16]
    mov r15d, [rsp + 24]
    xor eax, eax
    lea edx, [r15d - 3]
.p_sch:
    cmp eax, edx
    jg .no
    cmp byte [r14 + rax], ':'
    jne .p_sch_inc
    cmp word [r14 + rax + 1], "//"
    je .p_sch_ok
.p_sch_inc:
    inc eax
    jmp .p_sch
.p_sch_ok:
    mov ebx, eax                ; p_scheme_len

    ; 1) Match scheme: "*" matches http or https; else exact CI match
    cmp ebx, 1
    jne .sch_exact
    cmp byte [r14], '*'
    jne .sch_exact
    mov rdi, r12
    mov esi, [rsp + 32]
    lea rdx, [rel s_v_http]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .sch_matched
    mov rdi, r12
    mov esi, [rsp + 32]
    lea rdx, [rel s_v_https]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jz .no
    jmp .sch_matched
.sch_exact:
    mov rdi, r12
    mov esi, [rsp + 32]
    mov rdx, r14
    mov ecx, ebx
    call str_eq_ci
    test eax, eax
    jz .no
.sch_matched:

    ; Locate p_host [ebx+3 .. p_slash) and p_path [p_slash .. r15d)
    lea ecx, [ebx + 3]          ; p_host_off
    mov ebx, ecx                ; scan for '/'
.p_hend:
    cmp ebx, r15d
    jae .no                     ; valid MV3 pattern must have path starting with '/'
    cmp byte [r14 + rbx], '/'
    je .p_hend_ok
    inc ebx
    jmp .p_hend
.p_hend_ok:
    ; p_host = r14 + rcx, p_host_len = ebx - ecx
    mov edx, ebx
    sub edx, ecx                ; p_host_len
    lea rsi, [r14 + rcx]        ; p_host_ptr

    ; 2) Match host
    test edx, edx
    jz .host_empty
    cmp edx, 1
    jne .chk_wild_host
    cmp byte [rsi], '*'
    je .host_matched            ; "*" matches any host
.chk_wild_host:
    cmp edx, 2
    jb .host_exact
    cmp word [rsi], "*."
    jne .host_exact
    ; "*.domain" matches "domain" OR "*.domain"
    add rsi, 2
    sub edx, 2                  ; suffix = domain, len = edx
    mov eax, [rsp + 40]         ; u_host_len
    cmp eax, edx
    jb .no
    mov ecx, [rsp + 36]         ; u_host_off
    sub eax, edx                ; offset in u_host
    add ecx, eax
    test eax, eax
    jz .wh_cmp
    cmp byte [r12 + rcx - 1], '.'
    jne .no
.wh_cmp:
    lea rdi, [r12 + rcx]
    mov r8d, edx
    mov rdx, rsi
    mov esi, r8d
    mov ecx, r8d
    call str_eq_ci
    test eax, eax
    jz .no
    jmp .host_matched

.host_empty:
    cmp dword [rsp + 40], 0
    jne .no
    jmp .host_matched

.host_exact:
    mov ecx, [rsp + 36]
    lea rdi, [r12 + rcx]
    mov r8d, edx
    mov rdx, rsi
    mov esi, [rsp + 40]
    mov ecx, r8d
    call str_eq_ci
    test eax, eax
    jz .no
.host_matched:

    ; 3) Match path: u_path vs p_path (r14 + rbx, len r15d - ebx)
    mov eax, [rsp + 48]         ; u_path_len
    test eax, eax
    jnz .have_upath
    lea rdi, [rel s_v_slash]
    mov esi, 1
    jmp .do_path_cmp
.have_upath:
    mov ecx, [rsp + 44]
    lea rdi, [r12 + rcx]
    mov esi, eax
.do_path_cmp:
    lea rdx, [r14 + rbx]
    mov ecx, r15d
    sub ecx, ebx
    call wildcard_match_ci
    test eax, eax
    jz .no

.yes:
    mov eax, 1
    jmp .ret
.no:
    xor eax, eax
.ret:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; ext_match_content_common(rdi=url, esi=ulen, edx=index, rcx=out_ptr_ptr,
;                          r8=out_len_ptr, r9d=is_js) -> eax (1 found, 0 done)
; ============================================================================
ext_match_content_common:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48
    ; [rsp+0]  = url
    ; [rsp+8]  = ulen
    ; [rsp+12] = target_idx
    ; [rsp+16] = out_ptr_ptr
    ; [rsp+24] = out_len_ptr
    ; [rsp+32] = is_js
    ; [rsp+36] = cur_match_idx
    test rdi, rdi
    jz .none
    test esi, esi
    jle .none
    test edx, edx
    js .none

    mov [rsp + 0], rdi
    mov [rsp + 8], esi
    mov [rsp + 12], edx
    mov [rsp + 16], rcx
    mov [rsp + 24], r8
    mov [rsp + 32], r9d
    mov dword [rsp + 36], 0

    xor ebx, ebx                ; cs_idx = 0
.cs_loop:
    cmp ebx, [rel g_cs_count]
    jae .none
    imul rax, rbx, CS_SIZE
    lea r12, [rel g_cs]
    add r12, rax                ; r12 = ContentScript*

    ; Check if URL matches any pattern in this content_script
    xor r13d, r13d              ; m = 0
.m_loop:
    cmp r13d, [r12 + CS_MATCH_CNT]
    jae .cs_next
    mov rdi, [rsp + 0]
    mov esi, [rsp + 8]
    mov rdx, [r12 + CS_MATCH_PTRS + r13 * 8]
    mov ecx, [r12 + CS_MATCH_LENS + r13 * 4]
    call ext_url_matches_pattern
    test eax, eax
    jnz .cs_matched
    inc r13d
    jmp .m_loop

.cs_matched:
    ; Iterate CSS or JS files in this content_script
    cmp dword [rsp + 32], 0
    jne .iter_js
    mov r14d, [r12 + CS_CSS_CNT]
    lea r15, [r12 + CS_CSS_PTRS]
    lea rcx, [r12 + CS_CSS_LENS]
    jmp .iter_files
.iter_js:
    mov r14d, [r12 + CS_JS_CNT]
    lea r15, [r12 + CS_JS_PTRS]
    lea rcx, [r12 + CS_JS_LENS]
.iter_files:
    xor r13d, r13d
.f_loop:
    cmp r13d, r14d
    jae .cs_next
    mov eax, [rsp + 36]
    cmp eax, [rsp + 12]
    jne .f_inc
    ; Found payload at target index!
    mov rdx, [rsp + 16]
    test rdx, rdx
    jz .sk_p
    mov rax, [r15 + r13 * 8]
    mov [rdx], rax
.sk_p:
    mov rdx, [rsp + 24]
    test rdx, rdx
    jz .sk_l
    mov eax, [rcx + r13 * 4]
    mov [rdx], rax
.sk_l:
    mov eax, 1
    jmp .ret
.f_inc:
    inc dword [rsp + 36]
    inc r13d
    jmp .f_loop

.cs_next:
    inc ebx
    jmp .cs_loop

.none:
    xor eax, eax
.ret:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; ext_match_content_css(rdi=url, esi=ulen, edx=index, rcx=out_ptr_ptr, r8=out_len_ptr) -> eax
; ============================================================================
ext_match_content_css:
    xor r9d, r9d
    jmp ext_match_content_common

; ============================================================================
; ext_match_content_js(rdi=url, esi=ulen, edx=index, rcx=out_ptr_ptr, r8=out_len_ptr) -> eax
; ============================================================================
ext_match_content_js:
    mov r9d, 1
    jmp ext_match_content_common
