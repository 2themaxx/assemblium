; src/sys/macos/macos_storage.asm - macOS Persistent HTTP Disk Cache & IndexedDB
; 100% Pure x86-64 NASM Assembly (nasm -f macho64 -Iinclude/).
;
; Default cache directory:
;   --data-dir <dir>, else $XDG_CACHE_HOME/assemblium, else ~/Library/Caches/assemblium,
;   else /tmp/assemblium-cache.
; Directory enumeration uses macOS _opendir / _readdir$INODE64 / _closedir.
;
; Exports all 15 storage_* symbols:
;   storage_init, storage_is_enabled, storage_cache_lookup, storage_cache_revalidate,
;   storage_cache_store, storage_idb_open, storage_idb_put, storage_idb_get,
;   storage_idb_delete, storage_idb_getall, storage_get_dir, storage_sha256_hex,
;   storage_pread_all, storage_pwrite_all, storage_infer_ctype

default rel

%include "syscall.inc"
%include "abi.inc"

%define DIR_MODE            0x1ED       ; 0755
%define FILE_MODE           0x1A4       ; 0644
%define ENOENT_NEG          -2
%define EEXIST_NEG          -17

; HTTP Disk Cache binary header (28 bytes)
%define HCACHE_MAGIC        0           ; dword: "ASMC" (0x434D5341)
%define HCACHE_EXPIRES      4           ; qword: expires_unix_u64
%define HCACHE_ETAG_LEN     12          ; dword: etag_len_u32
%define HCACHE_BODY_LEN     16          ; qword: body_len_u64
%define HCACHE_CTYPE_LEN    24          ; dword: ctype_len_u32
%define HCACHE_HDR_SIZE     28
%define HCACHE_MAGIC_VAL    0x434D5341  ; "ASMC"
%define HCACHE_MAX_BODY     (128 * 1024 * 1024)

; IndexedDB record header (8 bytes)
%define IDB_REC_KLEN        0           ; dword: key_len_u32
%define IDB_REC_VLEN        4           ; dword: val_len_u32
%define IDB_REC_HDR_SIZE    8

; Open IndexedDB registry
%define IDB_MAX_DBS         32
%define IDB_SLOT_SIZE       40          ; 32 hex chars + NUL + pad + used(4)
%define IDB_SLOT_HASH       0
%define IDB_SLOT_USED       36

; macOS struct dirent (INODE64) offsets
%define MAC_DIRENT_NAME     21          ; char d_name[1024]

extern sys_openat, sys_mkdirat, sys_pread64, sys_pwrite64, sys_fsync
extern sys_renameat, sys_unlinkat, sys_close, sys_now_unix_sec
extern _opendir$INODE64, _readdir$INODE64, _closedir
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern str_len
extern sha256_oneshot

section .rodata
hex_chars:          db "0123456789abcdef"
str_xdg_key:        db "XDG_CACHE_HOME="
STR_XDG_KEY_LEN     equ ($ - str_xdg_key)
str_home_key:       db "HOME="
STR_HOME_KEY_LEN    equ ($ - str_home_key)
str_xdg_suffix:     db "/assemblium", 0
str_mac_suffix:     db "/Library/Caches/assemblium", 0
str_default_dir:    db "/tmp/assemblium-cache", 0
str_sub_http:       db "/http", 0
str_sub_idb:        db "/idb", 0
str_sub_sw:         db "/sw", 0
str_sub_swcache:    db "/swcache", 0
str_ext_cache:      db ".cache", 0
str_ext_cache_tmp:  db ".cache.tmp", 0
str_ext_kv:         db ".kv", 0
str_ext_kv_tmp:     db ".kv.tmp", 0

str_ct_html:        db "text/html", 0
str_ct_css:         db "text/css", 0
str_ct_js:          db "application/javascript", 0
str_ct_json:        db "application/json", 0
str_ct_png:         db "image/png", 0
str_ct_jpg:         db "image/jpeg", 0
str_ct_svg:         db "image/svg+xml", 0
str_ct_wasm:        db "application/wasm", 0
str_ct_plain:       db "text/plain", 0

section .bss
alignb 8
g_storage_enabled:  resd 1
g_storage_dir_len:  resd 1
g_storage_dir:      resb 512

alignb 8
g_idb_count:        resd 1
                    resd 1
g_idb_dbs:          resb (IDB_MAX_DBS * IDB_SLOT_SIZE)

section .text

global storage_init
global storage_is_enabled
global storage_cache_lookup
global storage_cache_revalidate
global storage_cache_store
global storage_idb_open
global storage_idb_put
global storage_idb_get
global storage_idb_delete
global storage_idb_getall
global storage_get_dir
global storage_sha256_hex
global storage_pread_all
global storage_pwrite_all
global storage_infer_ctype

; ============================================================================
; storage_get_dir() -> rax = ptr to g_storage_dir, edx = length
; ============================================================================
storage_get_dir:
    lea rax, [rel g_storage_dir]
    mov edx, [rel g_storage_dir_len]
    ret

; ============================================================================
; storage_is_enabled() -> eax (1 if initialized, 0 otherwise)
; ============================================================================
storage_is_enabled:
    mov eax, [rel g_storage_enabled]
    ret

; ============================================================================
; storage_sha256_hex(rdi=data, rsi=len, rdx=out_hex65)
; ============================================================================
storage_sha256_hex:
    push rbx
    push r12
    sub rsp, 40
    mov rbx, rdx
    mov rdx, rsp
    call sha256_oneshot
    lea r12, [rel hex_chars]
    xor ecx, ecx
.hex_loop:
    movzx eax, byte [rsp + rcx]
    mov edx, eax
    shr edx, 4
    mov dl, [r12 + rdx]
    mov [rbx + rcx*2], dl
    and eax, 0x0F
    mov al, [r12 + rax]
    mov [rbx + rcx*2 + 1], al
    inc ecx
    cmp ecx, 32
    jb .hex_loop
    mov byte [rbx + 64], 0
    add rsp, 40
    pop r12
    pop rbx
    ret

; ============================================================================
; storage_pread_all(rdi=fd, rsi=buf, rdx=len, rcx=off) -> rax = bytes read or <0
; ============================================================================
storage_pread_all:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    xor r15, r15
.loop:
    test r13, r13
    jz .done
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call sys_pread64
    cmp rax, -EINTR
    je .loop
    test rax, rax
    js .err
    jz .done
    add r12, rax
    add r14, rax
    sub r13, rax
    add r15, rax
    jmp .loop
.done:
    mov rax, r15
.err:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; storage_pwrite_all(rdi=fd, rsi=buf, rdx=len, rcx=off) -> rax = bytes written or <0
; ============================================================================
storage_pwrite_all:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    xor r15, r15
.loop:
    test r13, r13
    jz .done
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call sys_pwrite64
    cmp rax, -EINTR
    je .loop
    test rax, rax
    jle .err
    add r12, rax
    add r14, rax
    sub r13, rax
    add r15, rax
    jmp .loop
.done:
    mov rax, r15
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.err:
    test rax, rax
    js .ret_err
    mov rax, -1
.ret_err:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: mkdir_p(rdi=path_cstr) -> eax = 0 ok, -1 err
; ============================================================================
mkdir_p:
    push rbx
    push r12
    push r13
    sub rsp, 528
    mov rbx, rdi
    call str_len
    test rax, rax
    jz .fail
    cmp rax, 511
    jbe .len_ok
    mov rax, 511
.len_ok:
    mov r12, rax
    mov rdi, rsp
    mov rsi, rbx
    mov rdx, r12
    call mem_copy
    mov byte [rsp + r12], 0

    mov r13, 1
.scan:
    cmp r13, r12
    jae .final
    cmp byte [rsp + r13], '/'
    jne .next
    mov byte [rsp + r13], 0
    mov edi, AT_FDCWD
    mov rsi, rsp
    mov edx, DIR_MODE
    call sys_mkdirat
    mov byte [rsp + r13], '/'
.next:
    inc r13
    jmp .scan
.final:
    mov edi, AT_FDCWD
    mov rsi, rsp
    mov edx, DIR_MODE
    call sys_mkdirat
    test rax, rax
    jz .ok
    cmp rax, EEXIST_NEG
    je .ok
.fail:
    mov eax, -1
    add rsp, 528
    pop r13
    pop r12
    pop rbx
    ret
.ok:
    xor eax, eax
    add rsp, 528
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: cstr_append(rdi=dst, rsi=pos, rdx=src_cstr, rcx=cap) -> rax=new_pos
; ============================================================================
cstr_append:
    mov rax, rsi
.loop:
    movzx r8d, byte [rdx]
    test r8d, r8d
    jz .done
    lea r9, [rax + 1]
    cmp r9, rcx
    jae .done
    mov [rdi + rax], r8b
    inc rax
    inc rdx
    jmp .loop
.done:
    cmp rax, rcx
    jae .ret
    mov byte [rdi + rax], 0
.ret:
    ret

; ============================================================================
; Internal: bytes_append(rdi=dst, rsi=pos, rdx=src, rcx=slen, r8=cap) -> rax=new_pos
; ============================================================================
bytes_append:
    mov rax, rsi
    xor r9, r9
.loop:
    cmp r9, rcx
    jae .done
    lea r10, [rax + 1]
    cmp r10, r8
    jae .done
    mov r11b, [rdx + r9]
    mov [rdi + rax], r11b
    inc rax
    inc r9
    jmp .loop
.done:
    cmp rax, r8
    jae .ret
    mov byte [rdi + rax], 0
.ret:
    ret

; ============================================================================
; storage_infer_ctype(rdi=url, esi=ulen, rdx=body, rcx=blen, r8=out, r9d=cap) -> eax=len
; ============================================================================
storage_infer_ctype:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12d, esi
    mov r13, rdx
    mov r14, rcx
    mov r15, r8
    push r9
    sub rsp, 8

    xor ecx, ecx
.q_scan:
    cmp ecx, r12d
    jae .q_done
    mov al, [rbx + rcx]
    cmp al, '?'
    je .q_cut
    cmp al, '#'
    je .q_cut
    inc ecx
    jmp .q_scan
.q_cut:
    mov r12d, ecx
.q_done:

    cmp r12d, 5
    jb .chk_4
    lea rax, [rbx + r12 - 5]
    cmp dword [rax], ".htm"
    jne .chk_json
    cmp byte [rax + 4], 'l'
    je .is_html
.chk_json:
    cmp dword [rax], ".jso"
    jne .chk_wasm
    cmp byte [rax + 4], 'n'
    je .is_json
.chk_wasm:
    cmp dword [rax], ".was"
    jne .chk_jpeg
    cmp byte [rax + 4], 'm'
    je .is_wasm
.chk_jpeg:
    cmp dword [rax], ".jpe"
    jne .chk_4
    cmp byte [rax + 4], 'g'
    je .is_jpg

.chk_4:
    cmp r12d, 4
    jb .chk_3
    lea rax, [rbx + r12 - 4]
    cmp dword [rax], ".htm"
    je .is_html
    cmp dword [rax], ".css"
    je .is_css
    cmp dword [rax], ".png"
    je .is_png
    cmp dword [rax], ".jpg"
    je .is_jpg
    cmp dword [rax], ".svg"
    je .is_svg

.chk_3:
    cmp r12d, 3
    jb .chk_body
    lea rax, [rbx + r12 - 3]
    cmp byte [rax], '.'
    jne .chk_body
    cmp word [rax + 1], "js"
    je .is_js

.chk_body:
    test r13, r13
    jz .is_html
    test r14, r14
    jz .is_html
    xor ecx, ecx
.ws:
    cmp rcx, r14
    jae .is_plain
    mov al, [r13 + rcx]
    cmp al, ' '
    je .ws_n
    cmp al, 10
    je .ws_n
    cmp al, 13
    je .ws_n
    cmp al, 9
    je .ws_n
    jmp .ws_done
.ws_n:
    inc rcx
    cmp rcx, 32
    jb .ws
.ws_done:
    cmp byte [r13 + rcx], '<'
    je .is_html
    cmp byte [r13 + rcx], '{'
    je .is_json
    cmp byte [r13 + rcx], '['
    je .is_json
    jmp .is_plain

.is_html:  lea rsi, [rel str_ct_html]
           jmp .copy_ct
.is_css:   lea rsi, [rel str_ct_css]
           jmp .copy_ct
.is_js:    lea rsi, [rel str_ct_js]
           jmp .copy_ct
.is_json:  lea rsi, [rel str_ct_json]
           jmp .copy_ct
.is_png:   lea rsi, [rel str_ct_png]
           jmp .copy_ct
.is_jpg:   lea rsi, [rel str_ct_jpg]
           jmp .copy_ct
.is_svg:   lea rsi, [rel str_ct_svg]
           jmp .copy_ct
.is_wasm:  lea rsi, [rel str_ct_wasm]
           jmp .copy_ct
.is_plain: lea rsi, [rel str_ct_plain]

.copy_ct:
    mov rbx, rsi
    mov rdi, rsi
    call str_len
    mov rcx, [rsp + 8]
    test rcx, rcx
    jz .zero_out
    dec rcx
    cmp rax, rcx
    jbe .fit
    mov rax, rcx
.fit:
    mov r12, rax
    mov rdi, r15
    mov rsi, rbx
    mov rdx, r12
    call mem_copy
    mov byte [r15 + r12], 0
    mov eax, r12d
    jmp .done
.zero_out:
    xor eax, eax
.done:
    add rsp, 8
    pop r9
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; storage_init(rdi=data_dir_or_null, rsi=envp) -> rax = 0 ok, -1 err
; Resolves: --data-dir -> $XDG_CACHE_HOME/assemblium -> $HOME/Library/Caches/assemblium
;           -> /tmp/assemblium-cache
; ============================================================================
storage_init:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 608
    mov rbx, rdi                ; data_dir_or_null
    mov r12, rsi                ; envp

    mov dword [rel g_storage_enabled], 0
    mov dword [rel g_storage_dir_len], 0
    mov dword [rel g_idb_count], 0
    lea rdi, [rel g_idb_dbs]
    mov esi, (IDB_MAX_DBS * IDB_SLOT_SIZE)
    call mem_zero

    ; 1. Explicit --data-dir?
    test rbx, rbx
    jz .try_env
    cmp byte [rbx], 0
    je .try_env
    lea rdi, [rel g_storage_dir]
    xor esi, esi
    mov rdx, rbx
    mov ecx, 512
    call cstr_append
    mov r13, rax
    jmp .strip_slash

.try_env:
    test r12, r12
    jz .use_default
    ; Scan envp for XDG_CACHE_HOME= (priority) and HOME= (macOS ~/Library/Caches/assemblium)
    xor r15, r15                ; saved HOME value
    mov rbx, r12
.env_loop:
    mov r14, [rbx]
    test r14, r14
    jz .env_done

    ; Check XDG_CACHE_HOME=
    xor ecx, ecx
    lea rdx, [rel str_xdg_key]
.xdg_cmp:
    mov al, [r14 + rcx]
    cmp al, [rdx + rcx]
    jne .chk_home
    inc ecx
    cmp ecx, STR_XDG_KEY_LEN
    jb .xdg_cmp
    lea r14, [r14 + STR_XDG_KEY_LEN]
    cmp byte [r14], 0
    je .env_next
    lea rdi, [rel g_storage_dir]
    xor esi, esi
    mov rdx, r14
    mov ecx, 480
    call cstr_append
    lea rdi, [rel g_storage_dir]
    mov rsi, rax
    lea rdx, [rel str_xdg_suffix]
    mov ecx, 512
    call cstr_append
    mov r13, rax
    jmp .strip_slash

.chk_home:
    xor ecx, ecx
    lea rdx, [rel str_home_key]
.home_cmp:
    mov al, [r14 + rcx]
    cmp al, [rdx + rcx]
    jne .env_next
    inc ecx
    cmp ecx, STR_HOME_KEY_LEN
    jb .home_cmp
    lea rax, [r14 + STR_HOME_KEY_LEN]
    cmp byte [rax], 0
    je .env_next
    mov r15, rax

.env_next:
    add rbx, 8
    jmp .env_loop

.env_done:
    test r15, r15
    jz .use_default
    ; Native macOS default: ~/Library/Caches/assemblium
    lea rdi, [rel g_storage_dir]
    xor esi, esi
    mov rdx, r15
    mov ecx, 470
    call cstr_append
    lea rdi, [rel g_storage_dir]
    mov rsi, rax
    lea rdx, [rel str_mac_suffix]
    mov ecx, 512
    call cstr_append
    mov r13, rax
    jmp .strip_slash

.use_default:
    lea rdi, [rel g_storage_dir]
    xor esi, esi
    lea rdx, [rel str_default_dir]
    mov ecx, 512
    call cstr_append
    mov r13, rax

.strip_slash:
    lea rdi, [rel g_storage_dir]
.strip_loop:
    cmp r13, 1
    jbe .strip_done
    cmp byte [rdi + r13 - 1], '/'
    jne .strip_done
    dec r13
    mov byte [rdi + r13], 0
    jmp .strip_loop
.strip_done:
    mov [rel g_storage_dir_len], r13d

    lea rdi, [rel g_storage_dir]
    call mkdir_p
    test eax, eax
    js .fail

    lea r14, [rel str_sub_http]
    call .make_subdir
    test eax, eax
    js .fail

    lea r14, [rel str_sub_idb]
    call .make_subdir
    test eax, eax
    js .fail

    lea r14, [rel str_sub_sw]
    call .make_subdir
    test eax, eax
    js .fail

    lea r14, [rel str_sub_swcache]
    call .make_subdir
    test eax, eax
    js .fail

    mov dword [rel g_storage_enabled], 1
    xor eax, eax
    add rsp, 608
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.fail:
    mov rax, -1
    add rsp, 608
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.make_subdir:
    lea rdi, [rsp + 8]
    xor esi, esi
    lea rdx, [rel g_storage_dir]
    mov ecx, 600
    call cstr_append
    lea rdi, [rsp + 8]
    mov rsi, rax
    mov rdx, r14
    mov ecx, 600
    call cstr_append
    mov edi, AT_FDCWD
    lea rsi, [rsp + 8]
    mov edx, DIR_MODE
    call sys_mkdirat
    test rax, rax
    jz .ms_ok
    cmp rax, EEXIST_NEG
    je .ms_ok
    mov eax, -1
    ret
.ms_ok:
    xor eax, eax
    ret

; ============================================================================
; Internal: build_http_cache_paths(rdi=url, esi=ulen, rdx=final_buf, rcx=tmp_buf)
; ============================================================================
build_http_cache_paths:
    push rbx
    push r12
    push r13
    sub rsp, 80
    mov rbx, rdx
    mov r12, rcx
    mov esi, esi
    mov rdx, rsp
    call storage_sha256_hex

    mov rdi, rbx
    xor esi, esi
    lea rdx, [rel g_storage_dir]
    mov ecx, 640
    call cstr_append
    mov rdi, rbx
    mov rsi, rax
    lea rdx, [rel str_sub_http]
    mov ecx, 640
    call cstr_append
    mov byte [rbx + rax], '/'
    inc rax
    mov byte [rbx + rax], 0
    mov rdi, rbx
    mov rsi, rax
    mov rdx, rsp
    mov ecx, 640
    call cstr_append
    mov r13, rax
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rel str_ext_cache]
    mov ecx, 640
    call cstr_append

    test r12, r12
    jz .done
    mov rdi, r12
    mov rsi, rbx
    mov rdx, r13
    call mem_copy
    mov byte [r12 + r13], 0
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel str_ext_cache_tmp]
    mov ecx, 640
    call cstr_append
.done:
    add rsp, 80
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; storage_cache_store(rdi=url_ptr, esi=url_len, rdx=body_ptr, rcx=body_len,
;                     r8=etag_ptr, r9d=max_age_sec) -> rax = 0 ok, -1 err
; ============================================================================
storage_cache_store:
    test r9d, r9d
    jns .do_store
    xor eax, eax
    ret
.do_store:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1496

    cmp dword [rel g_storage_enabled], 0
    je .fail
    test rdi, rdi
    jz .fail
    test esi, esi
    jle .fail

    mov rbx, rdi
    mov r12d, esi
    mov [rsp + 1440], rdx
    mov [rsp + 1448], rcx
    mov [rsp + 1456], r8
    movsxd rax, r9d
    mov [rsp + 1480], rax

    xor eax, eax
    test r8, r8
    jz .etag_done
    mov rdi, r8
    call str_len
    cmp rax, 255
    jbe .etag_done
    mov rax, 255
.etag_done:
    mov [rsp + 1464], rax

    mov rdi, rbx
    mov esi, r12d
    mov rdx, [rsp + 1440]
    mov rcx, [rsp + 1448]
    lea r8, [rsp + 1280]
    mov r9d, 128
    call storage_infer_ctype
    mov [rsp + 1472], rax

    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rsp + 0]
    lea rcx, [rsp + 640]
    call build_http_cache_paths

    call sys_now_unix_sec
    add rax, [rsp + 1480]

    mov dword [rsp + 1408 + HCACHE_MAGIC], HCACHE_MAGIC_VAL
    mov [rsp + 1408 + HCACHE_EXPIRES], rax
    mov eax, [rsp + 1464]
    mov [rsp + 1408 + HCACHE_ETAG_LEN], eax
    mov rax, [rsp + 1448]
    mov [rsp + 1408 + HCACHE_BODY_LEN], rax
    mov eax, [rsp + 1472]
    mov [rsp + 1408 + HCACHE_CTYPE_LEN], eax

    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov ecx, FILE_MODE
    call sys_openat
    test rax, rax
    js .fail
    mov r13, rax
    xor r14, r14

    mov rdi, r13
    lea rsi, [rsp + 1408]
    mov edx, HCACHE_HDR_SIZE
    xor ecx, ecx
    call storage_pwrite_all
    cmp rax, HCACHE_HDR_SIZE
    jne .fail_close
    add r14, HCACHE_HDR_SIZE

    mov r15, [rsp + 1464]
    test r15, r15
    jz .skip_etag
    mov rdi, r13
    mov rsi, [rsp + 1456]
    mov rdx, r15
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, r15
    jne .fail_close
    add r14, r15
.skip_etag:

    mov r15, [rsp + 1472]
    test r15, r15
    jz .skip_ctype
    mov rdi, r13
    lea rsi, [rsp + 1280]
    mov rdx, r15
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, r15
    jne .fail_close
    add r14, r15
.skip_ctype:

    mov r15, [rsp + 1448]
    test r15, r15
    jz .skip_body
    mov rdi, r13
    mov rsi, [rsp + 1440]
    mov rdx, r15
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, r15
    jne .fail_close
.skip_body:

    mov rdi, r13
    call sys_fsync
    test rax, rax
    js .fail_close
    mov rdi, r13
    call sys_close

    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    mov edx, AT_FDCWD
    lea rcx, [rsp + 0]
    call sys_renameat
    test rax, rax
    js .fail_unlink

    xor eax, eax
    jmp .out

.fail_close:
    mov rdi, r13
    call sys_close
.fail_unlink:
    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    xor edx, edx
    call sys_unlinkat
.fail:
    mov rax, -1
.out:
    add rsp, 1496
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; storage_cache_lookup(rdi=url_ptr, esi=url_len, rdx=resp_ptr,
;                      rcx=etag_out, r8d=etag_cap) -> eax (1=fresh, 2=stale, 0=miss)
; ============================================================================
storage_cache_lookup:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 856

    cmp dword [rel g_storage_enabled], 0
    je .miss
    test rdi, rdi
    jz .miss
    test esi, esi
    jle .miss

    mov rbx, rdi
    mov r12d, esi
    mov [rsp + 800], rdx
    mov [rsp + 808], rcx
    mov eax, r8d
    mov [rsp + 816], rax

    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rsp + 0]
    xor ecx, ecx
    call build_http_cache_paths

    mov edi, AT_FDCWD
    lea rsi, [rsp + 0]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .miss
    mov r13, rax

    mov rdi, r13
    lea rsi, [rsp + 640]
    mov edx, HCACHE_HDR_SIZE
    xor ecx, ecx
    call storage_pread_all
    cmp rax, HCACHE_HDR_SIZE
    jne .miss_close

    cmp dword [rsp + 640 + HCACHE_MAGIC], HCACHE_MAGIC_VAL
    jne .miss_close
    mov r14d, [rsp + 640 + HCACHE_ETAG_LEN]
    cmp r14d, 4096
    ja .miss_close
    mov r15d, [rsp + 640 + HCACHE_CTYPE_LEN]
    cmp r15d, 1024
    ja .miss_close
    mov rax, [rsp + 640 + HCACHE_BODY_LEN]
    cmp rax, HCACHE_MAX_BODY
    ja .miss_close

    call sys_now_unix_sec
    cmp rax, [rsp + 640 + HCACHE_EXPIRES]
    jb .fresh_hit

    test r14d, r14d
    jz .miss_close
    mov rcx, [rsp + 808]
    mov rdx, [rsp + 816]
    test rcx, rcx
    jz .ret_stale
    test rdx, rdx
    jz .ret_stale
    dec rdx
    mov eax, r14d
    cmp rax, rdx
    jbe .etag_fit
    mov rax, rdx
.etag_fit:
    mov r14, rax
    mov rdi, r13
    mov rsi, rcx
    mov rdx, r14
    mov ecx, HCACHE_HDR_SIZE
    call storage_pread_all
    cmp rax, r14
    jne .miss_close
    mov rcx, [rsp + 808]
    mov byte [rcx + r14], 0
.ret_stale:
    mov rdi, r13
    call sys_close
    mov eax, 2
    jmp .out

.fresh_hit:
    mov eax, r15d
    cmp eax, (CTYPE_MAX_LEN - 1)
    jbe .ct_ok
    mov eax, (CTYPE_MAX_LEN - 1)
.ct_ok:
    mov [rsp + 840], rax
    test eax, eax
    jz .ct_zero
    mov rdi, r13
    lea rsi, [rsp + 672]
    mov rdx, rax
    mov ecx, HCACHE_HDR_SIZE
    add rcx, r14
    call storage_pread_all
    cmp rax, [rsp + 840]
    jne .miss_close
.ct_zero:
    mov rax, [rsp + 840]
    mov byte [rsp + 672 + rax], 0

    mov rax, [rsp + 640 + HCACHE_BODY_LEN]
    add rax, 1 + 4095
    and rax, ~4095
    mov [rsp + 832], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .miss_close
    mov [rsp + 824], rax

    mov rdx, [rsp + 640 + HCACHE_BODY_LEN]
    test rdx, rdx
    jz .body_done
    mov rdi, r13
    mov rsi, rax
    mov ecx, HCACHE_HDR_SIZE
    add rcx, r14
    add rcx, r15
    call storage_pread_all
    cmp rax, [rsp + 640 + HCACHE_BODY_LEN]
    jne .miss_free
.body_done:
    mov rdi, [rsp + 824]
    mov rax, [rsp + 640 + HCACHE_BODY_LEN]
    mov byte [rdi + rax], 0

    mov rdi, r13
    call sys_close

    mov r14, [rsp + 800]
    test r14, r14
    jz .free_no_resp

    mov rdi, r14
    mov esi, RESP_SIZE
    call mem_zero

    mov dword [r14 + RESP_STATUS], 200
    mov rax, [rsp + 824]
    mov [r14 + RESP_BODY_PTR], rax
    mov rax, [rsp + 640 + HCACHE_BODY_LEN]
    mov [r14 + RESP_BODY_LEN], rax
    mov rax, [rsp + 832]
    mov [r14 + RESP_BODY_CAP], rax
    mov dword [r14 + RESP_FROM_CACHE], 1

    mov rcx, [rsp + 840]
    mov [r14 + RESP_CTYPE_LEN], ecx
    test rcx, rcx
    jz .copy_url
    lea rdi, [r14 + RESP_CTYPE]
    lea rsi, [rsp + 672]
    mov rdx, rcx
    call mem_copy
    mov rcx, [rsp + 840]
    mov byte [r14 + RESP_CTYPE + rcx], 0

.copy_url:
    mov ecx, r12d
    cmp ecx, (URL_MAX_LEN - 1)
    jbe .url_ok
    mov ecx, (URL_MAX_LEN - 1)
.url_ok:
    mov [r14 + RESP_FINAL_URL_LEN], ecx
    lea rdi, [r14 + RESP_FINAL_URL]
    mov rsi, rbx
    mov edx, ecx
    call mem_copy
    mov ecx, [r14 + RESP_FINAL_URL_LEN]
    mov byte [r14 + RESP_FINAL_URL + rcx], 0

    mov eax, 1
    jmp .out

.free_no_resp:
    mov rdi, [rsp + 824]
    mov rsi, [rsp + 832]
    call mem_free_pages
    mov eax, 1
    jmp .out

.miss_free:
    mov rdi, [rsp + 824]
    mov rsi, [rsp + 832]
    call mem_free_pages
.miss_close:
    mov rdi, r13
    call sys_close
.miss:
    xor eax, eax
.out:
    add rsp, 856
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; storage_cache_revalidate(rdi=url_ptr, esi=url_len, rdx=resp_ptr,
;                          ecx=new_max_age_sec) -> eax (1=ok, 0=miss)
; ============================================================================
storage_cache_revalidate:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1768

    cmp dword [rel g_storage_enabled], 0
    je .miss
    test rdi, rdi
    jz .miss
    test esi, esi
    jle .miss

    mov rbx, rdi
    mov r12d, esi
    mov [rsp + 1696], rdx
    test ecx, ecx
    jns .age_pos
    xor ecx, ecx
.age_pos:
    movsxd rax, ecx
    mov [rsp + 1704], rax

    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rsp + 0]
    lea rcx, [rsp + 640]
    call build_http_cache_paths

    mov edi, AT_FDCWD
    lea rsi, [rsp + 0]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .miss
    mov r13, rax

    mov rdi, r13
    lea rsi, [rsp + 1664]
    mov edx, HCACHE_HDR_SIZE
    xor ecx, ecx
    call storage_pread_all
    cmp rax, HCACHE_HDR_SIZE
    jne .miss_close

    cmp dword [rsp + 1664 + HCACHE_MAGIC], HCACHE_MAGIC_VAL
    jne .miss_close

    mov r14d, [rsp + 1664 + HCACHE_ETAG_LEN]
    cmp r14d, 255
    ja .miss_close
    mov [rsp + 1728], r14

    mov r15d, [rsp + 1664 + HCACHE_CTYPE_LEN]
    cmp r15d, (CTYPE_MAX_LEN - 1)
    ja .miss_close
    mov [rsp + 1736], r15

    mov rax, [rsp + 1664 + HCACHE_BODY_LEN]
    cmp rax, HCACHE_MAX_BODY
    ja .miss_close

    test r14, r14
    jz .no_etag
    mov rdi, r13
    lea rsi, [rsp + 1280]
    mov rdx, r14
    mov ecx, HCACHE_HDR_SIZE
    call storage_pread_all
    cmp rax, r14
    jne .miss_close
.no_etag:
    mov byte [rsp + 1280 + r14], 0

    test r15, r15
    jz .no_ctype
    mov rdi, r13
    lea rsi, [rsp + 1536]
    mov rdx, r15
    mov ecx, HCACHE_HDR_SIZE
    add rcx, r14
    call storage_pread_all
    cmp rax, r15
    jne .miss_close
.no_ctype:
    mov byte [rsp + 1536 + r15], 0

    mov rax, [rsp + 1664 + HCACHE_BODY_LEN]
    add rax, 1 + 4095
    and rax, ~4095
    mov [rsp + 1720], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .miss_close
    mov [rsp + 1712], rax

    mov rdx, [rsp + 1664 + HCACHE_BODY_LEN]
    test rdx, rdx
    jz .body_ok
    mov rdi, r13
    mov rsi, rax
    mov ecx, HCACHE_HDR_SIZE
    add rcx, r14
    add rcx, r15
    call storage_pread_all
    cmp rax, [rsp + 1664 + HCACHE_BODY_LEN]
    jne .miss_free
.body_ok:
    mov rdi, [rsp + 1712]
    mov rax, [rsp + 1664 + HCACHE_BODY_LEN]
    mov byte [rdi + rax], 0

    mov rdi, r13
    call sys_close

    call sys_now_unix_sec
    add rax, [rsp + 1704]
    mov [rsp + 1664 + HCACHE_EXPIRES], rax

    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov ecx, FILE_MODE
    call sys_openat
    test rax, rax
    js .populate_resp
    mov r13, rax

    mov rdi, r13
    lea rsi, [rsp + 1664]
    mov edx, HCACHE_HDR_SIZE
    xor ecx, ecx
    call storage_pwrite_all
    cmp rax, HCACHE_HDR_SIZE
    jne .rw_abort

    mov rcx, HCACHE_HDR_SIZE
    test r14, r14
    jz .rw_ct
    mov rdi, r13
    lea rsi, [rsp + 1280]
    mov rdx, r14
    call storage_pwrite_all
    cmp rax, r14
    jne .rw_abort
.rw_ct:
    test r15, r15
    jz .rw_body
    mov rdi, r13
    lea rsi, [rsp + 1536]
    mov rdx, r15
    mov rcx, HCACHE_HDR_SIZE
    add rcx, r14
    call storage_pwrite_all
    cmp rax, r15
    jne .rw_abort
.rw_body:
    mov rdx, [rsp + 1664 + HCACHE_BODY_LEN]
    test rdx, rdx
    jz .rw_sync
    mov rdi, r13
    mov rsi, [rsp + 1712]
    mov rcx, HCACHE_HDR_SIZE
    add rcx, r14
    add rcx, r15
    call storage_pwrite_all
    cmp rax, [rsp + 1664 + HCACHE_BODY_LEN]
    jne .rw_abort
.rw_sync:
    mov rdi, r13
    call sys_fsync
    mov rdi, r13
    call sys_close
    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    mov edx, AT_FDCWD
    lea rcx, [rsp + 0]
    call sys_renameat
    jmp .populate_resp

.rw_abort:
    mov rdi, r13
    call sys_close
    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    xor edx, edx
    call sys_unlinkat

.populate_resp:
    mov r14, [rsp + 1696]
    test r14, r14
    jz .free_no_resp

    mov rdi, r14
    mov esi, RESP_SIZE
    call mem_zero

    mov dword [r14 + RESP_STATUS], 200
    mov rax, [rsp + 1712]
    mov [r14 + RESP_BODY_PTR], rax
    mov rax, [rsp + 1664 + HCACHE_BODY_LEN]
    mov [r14 + RESP_BODY_LEN], rax
    mov rax, [rsp + 1720]
    mov [r14 + RESP_BODY_CAP], rax
    mov dword [r14 + RESP_FROM_CACHE], 1

    mov rcx, [rsp + 1736]
    mov [r14 + RESP_CTYPE_LEN], ecx
    test rcx, rcx
    jz .pop_url
    lea rdi, [r14 + RESP_CTYPE]
    lea rsi, [rsp + 1536]
    mov rdx, rcx
    call mem_copy
    mov rcx, [rsp + 1736]
    mov byte [r14 + RESP_CTYPE + rcx], 0

.pop_url:
    mov ecx, r12d
    cmp ecx, (URL_MAX_LEN - 1)
    jbe .u_ok
    mov ecx, (URL_MAX_LEN - 1)
.u_ok:
    mov [r14 + RESP_FINAL_URL_LEN], ecx
    lea rdi, [r14 + RESP_FINAL_URL]
    mov rsi, rbx
    mov edx, ecx
    call mem_copy
    mov ecx, [r14 + RESP_FINAL_URL_LEN]
    mov byte [r14 + RESP_FINAL_URL + rcx], 0

    mov eax, 1
    jmp .out

.free_no_resp:
    mov rdi, [rsp + 1712]
    mov rsi, [rsp + 1720]
    call mem_free_pages
    mov eax, 1
    jmp .out

.miss_free:
    mov rdi, [rsp + 1712]
    mov rsi, [rsp + 1720]
    call mem_free_pages
.miss_close:
    mov rdi, r13
    call sys_close
.miss:
    xor eax, eax
.out:
    add rsp, 1768
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; storage_idb_open(rdi=db_name, esi=db_len) -> eax = db_id (1..32) or -1
; ============================================================================
storage_idb_open:
    push rbx
    push r12
    push r13
    sub rsp, 80
    test rdi, rdi
    jz .fail
    test esi, esi
    jle .fail

    mov esi, esi
    mov rdx, rsp
    call storage_sha256_hex

    mov r12d, [rel g_idb_count]
    xor ebx, ebx
    lea r13, [rel g_idb_dbs]
.find_loop:
    cmp ebx, r12d
    jae .alloc_new
    imul eax, ebx, IDB_SLOT_SIZE
    lea rdi, [r13 + rax + IDB_SLOT_HASH]
    mov rcx, [rdi]
    cmp rcx, [rsp]
    jne .next_slot
    mov rcx, [rdi + 8]
    cmp rcx, [rsp + 8]
    jne .next_slot
    mov rcx, [rdi + 16]
    cmp rcx, [rsp + 16]
    jne .next_slot
    mov rcx, [rdi + 24]
    cmp rcx, [rsp + 24]
    jne .next_slot
    lea eax, [ebx + 1]
    jmp .done
.next_slot:
    inc ebx
    jmp .find_loop

.alloc_new:
    cmp r12d, IDB_MAX_DBS
    jae .fail
    imul eax, r12d, IDB_SLOT_SIZE
    lea rdi, [r13 + rax + IDB_SLOT_HASH]
    mov rsi, rsp
    mov edx, 32
    call mem_copy
    imul eax, r12d, IDB_SLOT_SIZE
    mov byte [r13 + rax + IDB_SLOT_HASH + 32], 0
    mov dword [r13 + rax + IDB_SLOT_USED], 1
    inc r12d
    mov [rel g_idb_count], r12d
    mov eax, r12d
    jmp .done

.fail:
    mov eax, -1
.done:
    add rsp, 80
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: idb_build_store_dir(edi=db_id, rsi=store, edx=slen, rcx=dir_out) -> eax=len or -1
; ============================================================================
idb_build_store_dir:
    push rbx
    push r12
    push r13
    sub rsp, 80
    cmp dword [rel g_storage_enabled], 0
    je .fail
    cmp edi, 1
    jl .fail
    cmp edi, [rel g_idb_count]
    jg .fail
    test rsi, rsi
    jz .fail
    test edx, edx
    jle .fail

    mov r12d, edi
    mov rbx, rcx

    mov rdi, rsi
    mov esi, edx
    mov rdx, rsp
    call storage_sha256_hex

    dec r12d
    imul r12d, r12d, IDB_SLOT_SIZE
    lea r13, [rel g_idb_dbs]
    lea r13, [r13 + r12 + IDB_SLOT_HASH]

    mov rdi, rbx
    xor esi, esi
    lea rdx, [rel g_storage_dir]
    mov ecx, 640
    call cstr_append
    mov rdi, rbx
    mov rsi, rax
    lea rdx, [rel str_sub_idb]
    mov ecx, 640
    call cstr_append
    mov byte [rbx + rax], '/'
    inc rax
    mov byte [rbx + rax], 0
    mov rdi, rbx
    mov rsi, rax
    mov rdx, r13
    mov ecx, 32
    mov r8d, 640
    call bytes_append
    mov byte [rbx + rax], '_'
    inc rax
    mov byte [rbx + rax], 0
    mov rdi, rbx
    mov rsi, rax
    mov rdx, rsp
    mov ecx, 32
    mov r8d, 640
    call bytes_append

    add rsp, 80
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    mov eax, -1
    add rsp, 80
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; storage_idb_put(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen,
;                 r9=val, [rsp+8]=vlen) -> eax = 0 ok, -1 err
; ============================================================================
storage_idb_put:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 2072

    test rcx, rcx
    jz .fail
    test r8d, r8d
    js .fail
    mov eax, [rbp + 16]
    test eax, eax
    js .fail

    mov [rsp + 2008], rcx
    mov r10d, r8d
    mov [rsp + 2016], r10
    mov [rsp + 2024], r9
    mov [rsp + 2032], rax

    lea rcx, [rsp + 0]
    call idb_build_store_dir
    test eax, eax
    js .fail
    mov r12, rax

    mov edi, AT_FDCWD
    lea rsi, [rsp + 0]
    mov edx, DIR_MODE
    call sys_mkdirat
    test rax, rax
    jz .dir_ok
    cmp rax, EEXIST_NEG
    jne .fail
.dir_ok:

    mov rdi, [rsp + 2008]
    mov rsi, [rsp + 2016]
    lea rdx, [rsp + 1920]
    call storage_sha256_hex

    lea rdi, [rsp + 640]
    lea rsi, [rsp + 0]
    mov rdx, r12
    call mem_copy
    mov byte [rsp + 640 + r12], '/'
    inc r12
    mov byte [rsp + 640 + r12], 0
    lea rdi, [rsp + 640]
    mov rsi, r12
    lea rdx, [rsp + 1920]
    mov ecx, 32
    mov r8d, 640
    call bytes_append
    mov r14, rax
    lea rdi, [rsp + 640]
    mov rsi, r14
    lea rdx, [rel str_ext_kv]
    mov ecx, 640
    call cstr_append

    lea rdi, [rsp + 1280]
    lea rsi, [rsp + 640]
    mov rdx, r14
    call mem_copy
    mov byte [rsp + 1280 + r14], 0
    lea rdi, [rsp + 1280]
    mov rsi, r14
    lea rdx, [rel str_ext_kv_tmp]
    mov ecx, 640
    call cstr_append

    mov edi, AT_FDCWD
    lea rsi, [rsp + 1280]
    mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov ecx, FILE_MODE
    call sys_openat
    test rax, rax
    js .fail
    mov r13, rax

    mov eax, [rsp + 2016]
    mov [rsp + 2000 + IDB_REC_KLEN], eax
    mov eax, [rsp + 2032]
    mov [rsp + 2000 + IDB_REC_VLEN], eax

    mov rdi, r13
    lea rsi, [rsp + 2000]
    mov edx, IDB_REC_HDR_SIZE
    xor ecx, ecx
    call storage_pwrite_all
    cmp rax, IDB_REC_HDR_SIZE
    jne .fail_close

    mov r15, [rsp + 2016]
    test r15, r15
    jz .skip_key
    mov rdi, r13
    mov rsi, [rsp + 2008]
    mov rdx, r15
    mov ecx, IDB_REC_HDR_SIZE
    call storage_pwrite_all
    cmp rax, r15
    jne .fail_close
.skip_key:

    mov rdx, [rsp + 2032]
    test rdx, rdx
    jz .skip_val
    mov rdi, r13
    mov rsi, [rsp + 2024]
    lea rcx, [r15 + IDB_REC_HDR_SIZE]
    call storage_pwrite_all
    cmp rax, [rsp + 2032]
    jne .fail_close
.skip_val:

    mov rdi, r13
    call sys_fsync
    test rax, rax
    js .fail_close
    mov rdi, r13
    call sys_close

    mov edi, AT_FDCWD
    lea rsi, [rsp + 1280]
    mov edx, AT_FDCWD
    lea rcx, [rsp + 640]
    call sys_renameat
    test rax, rax
    js .fail_unlink

    xor eax, eax
    jmp .out

.fail_close:
    mov rdi, r13
    call sys_close
.fail_unlink:
    mov edi, AT_FDCWD
    lea rsi, [rsp + 1280]
    xor edx, edx
    call sys_unlinkat
.fail:
    mov eax, -1
.out:
    add rsp, 2072
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; storage_idb_get(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen,
;                 r9=out_buf, [rsp+8]=out_cap) -> rax = len or -1
; ============================================================================
storage_idb_get:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 776

    test rcx, rcx
    jz .miss
    test r8d, r8d
    js .miss
    test r9, r9
    jz .miss

    mov [rsp + 728], rcx
    mov r10d, r8d
    mov [rsp + 736], r10
    mov [rsp + 744], r9
    mov eax, [rbp + 16]
    mov [rsp + 752], rax

    lea rcx, [rsp + 0]
    call idb_build_store_dir
    test eax, eax
    js .miss
    mov r12, rax

    mov rdi, [rsp + 728]
    mov rsi, [rsp + 736]
    lea rdx, [rsp + 640]
    call storage_sha256_hex

    mov byte [rsp + r12], '/'
    inc r12
    mov byte [rsp + r12], 0
    lea rdi, [rsp + 0]
    mov rsi, r12
    lea rdx, [rsp + 640]
    mov ecx, 32
    mov r8d, 640
    call bytes_append
    lea rdi, [rsp + 0]
    mov rsi, rax
    lea rdx, [rel str_ext_kv]
    mov ecx, 640
    call cstr_append

    mov edi, AT_FDCWD
    lea rsi, [rsp + 0]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .miss
    mov r13, rax

    mov rdi, r13
    lea rsi, [rsp + 720]
    mov edx, IDB_REC_HDR_SIZE
    xor ecx, ecx
    call storage_pread_all
    cmp rax, IDB_REC_HDR_SIZE
    jne .miss_close

    mov r14d, [rsp + 720 + IDB_REC_KLEN]
    mov r15d, [rsp + 720 + IDB_REC_VLEN]
    mov rax, [rsp + 752]
    cmp r15, rax
    jbe .fit
    mov r15, rax
.fit:
    test r15, r15
    jz .val_zero
    mov rdi, r13
    mov rsi, [rsp + 744]
    mov rdx, r15
    lea rcx, [r14 + IDB_REC_HDR_SIZE]
    call storage_pread_all
    cmp rax, r15
    jne .miss_close
.val_zero:
    mov rax, [rsp + 752]
    cmp r15, rax
    jae .no_nul
    mov rdi, [rsp + 744]
    mov byte [rdi + r15], 0
.no_nul:
    mov rdi, r13
    call sys_close
    mov rax, r15
    jmp .out

.miss_close:
    mov rdi, r13
    call sys_close
.miss:
    mov rax, -1
.out:
    add rsp, 776
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; storage_idb_delete(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen) -> eax=0 ok
; ============================================================================
storage_idb_delete:
    push rbx
    push r12
    push r13
    sub rsp, 752

    test rcx, rcx
    jz .fail
    test r8d, r8d
    js .fail
    mov [rsp + 720], rcx
    mov eax, r8d
    mov [rsp + 728], rax

    lea rcx, [rsp + 0]
    call idb_build_store_dir
    test eax, eax
    js .fail
    mov r12, rax

    mov rdi, [rsp + 720]
    mov rsi, [rsp + 728]
    lea rdx, [rsp + 640]
    call storage_sha256_hex

    mov byte [rsp + r12], '/'
    inc r12
    mov byte [rsp + r12], 0
    lea rdi, [rsp + 0]
    mov rsi, r12
    lea rdx, [rsp + 640]
    mov ecx, 32
    mov r8d, 640
    call bytes_append
    lea rdi, [rsp + 0]
    mov rsi, rax
    lea rdx, [rel str_ext_kv]
    mov ecx, 640
    call cstr_append

    mov edi, AT_FDCWD
    lea rsi, [rsp + 0]
    xor edx, edx
    call sys_unlinkat
    test rax, rax
    jz .ok
    cmp rax, ENOENT_NEG
    je .ok
.fail:
    mov eax, -1
    jmp .done
.ok:
    xor eax, eax
.done:
    add rsp, 752
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: is_raw_json_val(rdi=buf, rsi=len) -> eax = 1 if already JSON, 0 else
; ============================================================================
is_raw_json_val:
    test rsi, rsi
    jz .no
    movzx eax, byte [rdi]
    movzx ecx, byte [rdi + rsi - 1]
    cmp al, '{'
    jne .chk_arr
    cmp cl, '}'
    je .yes
    jmp .no
.chk_arr:
    cmp al, '['
    jne .chk_str
    cmp cl, ']'
    je .yes
    jmp .no
.chk_str:
    cmp al, '"'
    jne .chk_lit
    cmp rsi, 2
    jb .no
    cmp cl, '"'
    je .yes
    jmp .no
.chk_lit:
    cmp rsi, 4
    jne .chk_false
    cmp dword [rdi], "true"
    je .yes
    cmp dword [rdi], "null"
    je .yes
.chk_false:
    cmp rsi, 5
    jne .chk_num
    cmp dword [rdi], "fals"
    jne .chk_num
    cmp byte [rdi + 4], 'e'
    je .yes
.chk_num:
    xor rdx, rdx
    cmp al, '-'
    jne .num_d
    inc rdx
    cmp rdx, rsi
    jae .no
.num_d:
    xor r8d, r8d
.num_loop:
    cmp rdx, rsi
    jae .num_done
    movzx eax, byte [rdi + rdx]
    cmp al, '.'
    je .num_next
    sub eax, '0'
    cmp eax, 9
    ja .no
    mov r8d, 1
.num_next:
    inc rdx
    jmp .num_loop
.num_done:
    test r8d, r8d
    jnz .yes
.no:
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

; ============================================================================
; storage_idb_getall(edi=db_id, rsi=store, edx=slen, rcx=out_json_buf,
;                    r8d=out_cap) -> rax = JSON byte length
; Enumerates *.kv via macOS _opendir / _readdir$INODE64 / _closedir.
; ============================================================================
storage_idb_getall:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    and rsp, -16
    ; Stack layout (all 16B aligned):
    ;   [rsp + 0    .. 639 ] : store_dir  (640B)
    ;   [rsp + 640  .. 1279] : file_path  (640B)
    ;   [rsp + 1280 .. 9471] : val_buf    (8192B)
    ;   [rsp + 9472 .. 9479] : rec_hdr    (8B)
    ;   [rsp + 9480 .. 9487] : out_buf
    ;   [rsp + 9488 .. 9495] : out_cap
    ;   [rsp + 9496 .. 9503] : out_pos
    ;   [rsp + 9504 .. 9511] : item_count
    ;   [rsp + 9512 .. 9519] : DIR* handle
    ;   [rsp + 9520 .. 9527] : store_dir_len
    ;   [rsp + 9528 .. 9535] : val_ptr_dyn
    ;   [rsp + 9536 .. 9543] : val_cap_dyn
    sub rsp, 9568

    test rcx, rcx
    jz .zero_ret
    cmp r8d, 2
    jb .zero_ret

    mov [rsp + 9480], rcx
    mov eax, r8d
    mov [rsp + 9488], rax
    mov byte [rcx], '['
    mov qword [rsp + 9496], 1
    mov qword [rsp + 9504], 0

    lea rcx, [rsp + 0]
    call idb_build_store_dir
    test eax, eax
    js .finish_empty
    mov [rsp + 9520], rax

    ; DIR* dir = opendir(store_dir)
    lea rdi, [rsp + 0]
    call _opendir$INODE64
    test rax, rax
    jz .finish_empty
    mov [rsp + 9512], rax

.dent_loop:
    mov rdi, [rsp + 9512]
    call _readdir$INODE64
    test rax, rax
    jz .dent_done

    ; Check d_name (offset 21 in macOS INODE64 dirent) ends with ".kv"
    lea r13, [rax + MAC_DIRENT_NAME]
    mov rdi, r13
    call str_len
    cmp rax, 4
    jb .dent_loop
    cmp byte [r13 + rax - 3], '.'
    jne .dent_loop
    cmp byte [r13 + rax - 2], 'k'
    jne .dent_loop
    cmp byte [r13 + rax - 1], 'v'
    jne .dent_loop

    ; Build file_path = <store_dir>/<d_name>
    mov r14, [rsp + 9520]
    lea rdi, [rsp + 640]
    lea rsi, [rsp + 0]
    mov rdx, r14
    call mem_copy
    mov byte [rsp + 640 + r14], '/'
    inc r14
    mov byte [rsp + 640 + r14], 0
    lea rdi, [rsp + 640]
    mov rsi, r14
    mov rdx, r13
    mov ecx, 640
    call cstr_append

    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .dent_loop
    mov r14, rax

    mov rdi, r14
    lea rsi, [rsp + 9472]
    mov edx, IDB_REC_HDR_SIZE
    xor ecx, ecx
    call storage_pread_all
    cmp rax, IDB_REC_HDR_SIZE
    jne .close_file_next

    mov ebx, [rsp + 9472 + IDB_REC_KLEN]
    mov r15d, [rsp + 9472 + IDB_REC_VLEN]

    mov qword [rsp + 9528], 0
    mov qword [rsp + 9536], 0
    cmp r15, 8192
    jbe .use_stack_val
    cmp r15, [rsp + 9488]
    ja .close_file_next
    lea rax, [r15 + 4095]
    and rax, ~4095
    mov [rsp + 9536], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .close_file_next
    mov [rsp + 9528], rax
    mov r12, rax
    jmp .read_val
.use_stack_val:
    lea r12, [rsp + 1280]

.read_val:
    test r15, r15
    jz .got_val
    mov rdi, r14
    mov rsi, r12
    mov rdx, r15
    lea rcx, [rbx + IDB_REC_HDR_SIZE]
    call storage_pread_all
    cmp rax, r15
    jne .free_close_next
.got_val:
    mov rdi, r14
    call sys_close

    mov rdi, r12
    mov rsi, r15
    call is_raw_json_val
    mov rbx, rax

    mov rdi, [rsp + 9480]
    mov r13, [rsp + 9496]
    mov rcx, r13
    mov r8, [rsp + 9488]
    dec r8

    cmp qword [rsp + 9504], 0
    je .no_comma
    cmp rcx, r8
    jae .rollback_next
    mov byte [rdi + rcx], ','
    inc rcx
.no_comma:
    test ebx, ebx
    jz .emit_quoted

    lea rax, [rcx + r15]
    cmp rax, r8
    ja .rollback_next
    xor rdx, rdx
.raw_cp:
    cmp rdx, r15
    jae .item_ok
    mov al, [r12 + rdx]
    mov [rdi + rcx], al
    inc rcx
    inc rdx
    jmp .raw_cp

.emit_quoted:
    cmp rcx, r8
    jae .rollback_next
    mov byte [rdi + rcx], '"'
    inc rcx
    xor rdx, rdx
.esc_loop:
    cmp rdx, r15
    jae .esc_end
    movzx eax, byte [r12 + rdx]
    cmp al, '"'
    je .esc_bs
    cmp al, '\'
    je .esc_bs
    cmp al, 10
    je .esc_nl
    cmp al, 13
    je .esc_cr
    cmp al, 9
    je .esc_tab
    cmp al, 0x20
    jb .esc_sp
    cmp rcx, r8
    jae .rollback_next
    mov [rdi + rcx], al
    inc rcx
    jmp .esc_next
.esc_bs:
    lea r9, [rcx + 2]
    cmp r9, r8
    ja .rollback_next
    mov byte [rdi + rcx], '\'
    mov [rdi + rcx + 1], al
    add rcx, 2
    jmp .esc_next
.esc_nl:
    lea r9, [rcx + 2]
    cmp r9, r8
    ja .rollback_next
    mov byte [rdi + rcx], '\'
    mov byte [rdi + rcx + 1], 'n'
    add rcx, 2
    jmp .esc_next
.esc_cr:
    lea r9, [rcx + 2]
    cmp r9, r8
    ja .rollback_next
    mov byte [rdi + rcx], '\'
    mov byte [rdi + rcx + 1], 'r'
    add rcx, 2
    jmp .esc_next
.esc_tab:
    lea r9, [rcx + 2]
    cmp r9, r8
    ja .rollback_next
    mov byte [rdi + rcx], '\'
    mov byte [rdi + rcx + 1], 't'
    add rcx, 2
    jmp .esc_next
.esc_sp:
    cmp rcx, r8
    jae .rollback_next
    mov byte [rdi + rcx], ' '
    inc rcx
.esc_next:
    inc rdx
    jmp .esc_loop
.esc_end:
    cmp rcx, r8
    jae .rollback_next
    mov byte [rdi + rcx], '"'
    inc rcx

.item_ok:
    mov [rsp + 9496], rcx
    inc qword [rsp + 9504]
    jmp .free_dyn_next

.rollback_next:
    mov [rsp + 9496], r13
.free_dyn_next:
    mov rdi, [rsp + 9528]
    test rdi, rdi
    jz .dent_loop
    mov rsi, [rsp + 9536]
    call mem_free_pages
    jmp .dent_loop

.free_close_next:
    mov rdi, [rsp + 9528]
    test rdi, rdi
    jz .close_file_next
    mov rsi, [rsp + 9536]
    call mem_free_pages
.close_file_next:
    mov rdi, r14
    call sys_close
    jmp .dent_loop

.dent_done:
    mov rdi, [rsp + 9512]
    call _closedir

.finish_empty:
    mov rdi, [rsp + 9480]
    mov rax, [rsp + 9496]
    mov byte [rdi + rax], ']'
    inc rax
    cmp rax, [rsp + 9488]
    jae .out
    mov byte [rdi + rax], 0
    jmp .out

.zero_ret:
    xor eax, eax
.out:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
