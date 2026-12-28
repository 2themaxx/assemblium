; src/sys/win64/win64_storage.asm - Native Windows Persistent HTTP Disk Cache & IndexedDB
; Assemblium v0.9.1 - 100% Pure x86-64 NASM Assembly (zero C, zero libc)
;
; Directory layout under <data_dir>:
;   <data_dir>\http\<sha256_hex>.cache
;   <data_dir>\idb\<db_hash>_<store_hash>\<key_hash>.kv
;   <data_dir>\sw\<origin_hash>.sw
;   <data_dir>\swcache\<url_hash>.dat
;
; Links strictly against kernel32.lib + Assemblium's sys_win64.asm & common core.

%include "syscall.inc"
%include "abi.inc"
%include "src/sys/win64/abi_win64.inc"

extern sys_openat, sys_close, sys_read, sys_write, sys_lseek
extern sys_fsync, sys_renameat, sys_unlinkat, sys_now_unix_sec
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern str_len
extern sha256_oneshot

; kernel32.lib
extern CreateDirectoryA
extern GetEnvironmentVariableA
extern GetTempPathA
extern FindFirstFileA
extern FindNextFileA
extern FindClose

%define INVALID_HANDLE_VALUE    -1
%define HCACHE_MAGIC            0
%define HCACHE_EXPIRES          4
%define HCACHE_ETAG_LEN         12
%define HCACHE_BODY_LEN         16
%define HCACHE_CTYPE_LEN        24
%define HCACHE_HDR_SIZE         28
%define HCACHE_MAGIC_VAL        0x434D5341
%define HCACHE_MAX_BODY         (128 * 1024 * 1024)

%define IDB_REC_KLEN            0
%define IDB_REC_VLEN            4
%define IDB_REC_HDR_SIZE        8

%define IDB_MAX_DBS             32
%define IDB_SLOT_SIZE           40
%define IDB_SLOT_HASH           0
%define IDB_SLOT_USED           36

%define FIND_DATA_SIZE          320
%define FIND_DATA_FILENAME      44

section .rodata
hex_chars:          db "0123456789abcdef"
str_env_localapp:   db "LOCALAPPDATA", 0
str_dir_suffix:     db "\Assemblium\cache", 0
str_temp_suffix:    db "assemblium-cache", 0
str_sub_http:       db "\http", 0
str_sub_idb:        db "\idb", 0
str_sub_sw:         db "\sw", 0
str_sub_swcache:    db "\swcache", 0
str_ext_cache:      db ".cache", 0
str_ext_cache_tmp:  db ".cache.tmp", 0
str_ext_kv:         db ".kv", 0
str_ext_kv_tmp:     db ".kv.tmp", 0
str_glob_kv:        db "\*.kv", 0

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
; storage_get_dir() -> rax = ptr, edx = len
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
; Implemented via sys_lseek(SEEK_SET) + sys_read loop (works on all VFDs).
; ============================================================================
storage_pread_all:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                ; fd
    mov r12, rsi                ; buf
    mov r13, rdx                ; remaining
    xor r14, r14                ; total

    ; Seek to offset
    mov rdi, rbx
    mov rsi, rcx
    xor edx, edx                ; SEEK_SET = 0
    call sys_lseek
    test rax, rax
    js .err

.loop:
    test r13, r13
    jz .done
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call sys_read
    cmp rax, -EINTR
    je .loop
    test rax, rax
    js .err
    jz .done
    add r12, rax
    sub r13, rax
    add r14, rax
    jmp .loop
.done:
    mov rax, r14
.err:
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
    mov rbx, rdi                ; fd
    mov r12, rsi                ; buf
    mov r13, rdx                ; remaining
    xor r14, r14                ; total

    mov rdi, rbx
    mov rsi, rcx
    xor edx, edx                ; SEEK_SET = 0
    call sys_lseek
    test rax, rax
    js .err

.loop:
    test r13, r13
    jz .done
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call sys_write
    cmp rax, -EINTR
    je .loop
    test rax, rax
    jle .err
    add r12, rax
    sub r13, rax
    add r14, rax
    jmp .loop
.done:
    mov rax, r14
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
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: win64_mkdir_p(rdi=path_cstr) -> eax = 0
; Creates every path component via CreateDirectoryA (normalizing '/' -> '\').
; ============================================================================
win64_mkdir_p:
    push rbx
    push r12
    sub rsp, 520                ; local mutable copy

    xor ecx, ecx
.cp:
    cmp ecx, 511
    jae .cp_end
    mov al, [rdi + rcx]
    test al, al
    jz .cp_end
    cmp al, '/'
    jne .put
    mov al, '\'
.put:
    mov [rsp + rcx], al
    inc ecx
    jmp .cp
.cp_end:
    mov byte [rsp + rcx], 0
    mov r12d, ecx

    ; Walk from index 1 (skip leading drive "C:\")
    mov ebx, 1
.scan:
    cmp ebx, r12d
    jae .final
    cmp byte [rsp + rbx], '\'
    jne .next
    ; Skip drive root "C:\"
    cmp ebx, 2
    jne .mk_prefix
    cmp byte [rsp + 1], ':'
    je .next
.mk_prefix:
    mov byte [rsp + rbx], 0
    mov rcx, rsp
    xor edx, edx
    WIN64_CALL CreateDirectoryA
    mov byte [rsp + rbx], '\'
.next:
    inc ebx
    jmp .scan

.final:
    mov rcx, rsp
    xor edx, edx
    WIN64_CALL CreateDirectoryA
    xor eax, eax
    add rsp, 520
    pop r12
    pop rbx
    ret

; Internal: cstr_append(rdi=dst, rsi=cur_len, rdx=src_cstr, rcx=cap) -> rax = new_len
cstr_append:
    mov rax, rsi
    mov r8, rcx
    test r8, r8
    jz .ret
    dec r8
.loop:
    mov cl, [rdx]
    test cl, cl
    jz .done
    cmp rax, r8
    jae .done
    mov [rdi + rax], cl
    inc rax
    inc rdx
    jmp .loop
.done:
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
; ============================================================================
storage_init:
    push rbx
    push r12
    push r13
    sub rsp, 608

    mov rbx, rdi                ; data_dir_or_null
    mov dword [rel g_storage_enabled], 0
    mov dword [rel g_storage_dir_len], 0
    mov dword [rel g_idb_count], 0
    lea rdi, [rel g_idb_dbs]
    mov esi, (IDB_MAX_DBS * IDB_SLOT_SIZE)
    call mem_zero

    ; 1. Explicit --data-dir provided?
    test rbx, rbx
    jz .try_localappdata
    cmp byte [rbx], 0
    je .try_localappdata
    mov rdi, rbx
    call str_len
    cmp rax, 480
    jbe .cp_explicit
    mov eax, 480
.cp_explicit:
    mov r12, rax
    lea rdi, [rel g_storage_dir]
    mov rsi, rbx
    mov rdx, r12
    call mem_copy
    lea rdi, [rel g_storage_dir]
    mov byte [rdi + r12], 0
    jmp .strip_slash

.try_localappdata:
    lea rcx, [rel str_env_localapp]
    lea rdx, [rel g_storage_dir]
    mov r8d, 460
    WIN64_CALL GetEnvironmentVariableA
    test eax, eax
    jz .try_temp
    cmp eax, 460
    jae .try_temp
    lea rdi, [rel g_storage_dir]
    mov rsi, rax
    lea rdx, [rel str_dir_suffix]
    mov ecx, 512
    call cstr_append
    mov r12, rax
    jmp .strip_slash

.try_temp:
    mov ecx, 460
    lea rdx, [rel g_storage_dir]
    WIN64_CALL GetTempPathA
    test eax, eax
    jz .fail
    lea rdi, [rel g_storage_dir]
    mov rsi, rax
    lea rdx, [rel str_temp_suffix]
    mov ecx, 512
    call cstr_append
    mov r12, rax

.strip_slash:
    lea rdi, [rel g_storage_dir]
.st_loop:
    cmp r12, 3
    jbe .st_done
    mov al, [rdi + r12 - 1]
    cmp al, '\'
    je .st_dec
    cmp al, '/'
    jne .st_done
.st_dec:
    dec r12
    mov byte [rdi + r12], 0
    jmp .st_loop
.st_done:
    mov [rel g_storage_dir_len], r12d

    ; Create base dir and http/, idb/, sw/, swcache/
    lea rdi, [rel g_storage_dir]
    call win64_mkdir_p

    ; Helper inline: build <base><sub_str> in [rsp] and mkdir_p
    lea r13, [rel str_sub_http]
    call .mk_sub
    lea r13, [rel str_sub_idb]
    call .mk_sub
    lea r13, [rel str_sub_sw]
    call .mk_sub
    lea r13, [rel str_sub_swcache]
    call .mk_sub

    mov dword [rel g_storage_enabled], 1
    xor eax, eax
    jmp .done

.mk_sub:
    lea rdi, [rsp + 8]
    lea rsi, [rel g_storage_dir]
    mov edx, [rel g_storage_dir_len]
    call mem_copy
    lea rdi, [rsp + 8]
    mov esi, [rel g_storage_dir_len]
    mov rdx, r13
    mov ecx, 580
    call cstr_append
    lea rdi, [rsp + 8]
    call win64_mkdir_p
    ret

.fail:
    mov rax, -1
.done:
    add rsp, 608
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: build_http_cache_paths(rdi=url, esi=ulen, rdx=final640, rcx=tmp640_or_0)
; ============================================================================
build_http_cache_paths:
    push rbx
    push r12
    push r13
    sub rsp, 80                 ; [rsp..64]=hex65
    mov rbx, rdx
    mov r12, rcx

    mov esi, esi
    mov rdx, rsp
    call storage_sha256_hex

    mov rdi, rbx
    lea rsi, [rel g_storage_dir]
    mov edx, [rel g_storage_dir_len]
    call mem_copy
    mov rdi, rbx
    mov esi, [rel g_storage_dir_len]
    lea rdx, [rel str_sub_http]
    mov ecx, 640
    call cstr_append
    mov byte [rbx + rax], '\'
    inc rax
    mov byte [rbx + rax], 0
    mov rdi, rbx
    mov rsi, rax
    mov rdx, rsp
    mov ecx, 640
    call cstr_append
    mov r13, rax

    test r12, r12
    jz .only_final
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

.only_final:
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rel str_ext_cache]
    mov ecx, 640
    call cstr_append

    add rsp, 80
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; storage_cache_store(rdi=url, esi=ulen, rdx=body, rcx=blen, r8=etag, r9d=max_age)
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
    ; [rsp+0..639]=final, [rsp+640..1279]=tmp, [rsp+1280..1407]=ctype, [rsp+1408..1439]=hdr
    ; [rsp+1440]=body_ptr, [rsp+1448]=body_len, [rsp+1456]=etag_ptr, [rsp+1464]=etag_len
    ; [rsp+1472]=max_age, [rsp+1480]=ctype_len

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
    mov eax, r9d
    mov [rsp + 1472], rax

    ; Compute etag_len
    xor eax, eax
    test r8, r8
    jz .etag_done
    mov rdi, r8
    call str_len
    cmp rax, 1024
    jbe .etag_done
    mov eax, 1024
.etag_done:
    mov [rsp + 1464], rax

    ; Infer content-type
    mov rdi, rbx
    mov esi, r12d
    mov rdx, [rsp + 1440]
    mov rcx, [rsp + 1448]
    lea r8, [rsp + 1280]
    mov r9d, 128
    call storage_infer_ctype
    mov [rsp + 1480], rax

    ; Build final + tmp paths
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rsp + 0]
    lea rcx, [rsp + 640]
    call build_http_cache_paths

    ; Populate 28-byte header
    call sys_now_unix_sec
    add rax, [rsp + 1472]
    mov dword [rsp + 1408 + HCACHE_MAGIC], HCACHE_MAGIC_VAL
    mov [rsp + 1408 + HCACHE_EXPIRES], rax
    mov eax, [rsp + 1464]
    mov [rsp + 1408 + HCACHE_ETAG_LEN], eax
    mov rax, [rsp + 1448]
    mov [rsp + 1408 + HCACHE_BODY_LEN], rax
    mov eax, [rsp + 1480]
    mov [rsp + 1408 + HCACHE_CTYPE_LEN], eax

    ; Open tmp file O_WRONLY | O_CREAT | O_TRUNC
    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov ecx, 0x1A4
    call sys_openat
    test rax, rax
    js .fail
    mov r13, rax                ; fd

    ; Write hdr + etag + ctype + body
    xor r14, r14                ; offset
    mov rdi, r13
    lea rsi, [rsp + 1408]
    mov edx, HCACHE_HDR_SIZE
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, HCACHE_HDR_SIZE
    jne .fail_cl
    add r14, HCACHE_HDR_SIZE

    mov rdx, [rsp + 1464]
    test rdx, rdx
    jz .wr_ct
    mov rdi, r13
    mov rsi, [rsp + 1456]
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, [rsp + 1464]
    jne .fail_cl
    add r14, rax

.wr_ct:
    mov rdx, [rsp + 1480]
    test rdx, rdx
    jz .wr_body
    mov rdi, r13
    lea rsi, [rsp + 1280]
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, [rsp + 1480]
    jne .fail_cl
    add r14, rax

.wr_body:
    mov rdx, [rsp + 1448]
    test rdx, rdx
    jz .commit
    mov rdi, r13
    mov rsi, [rsp + 1440]
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, [rsp + 1448]
    jne .fail_cl

.commit:
    mov rdi, r13
    call sys_fsync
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

.fail_cl:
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
; storage_cache_lookup(rdi=url, esi=ulen, rdx=resp, rcx=etag_out, r8d=etag_cap) -> eax
;   1 = fresh hit, 2 = stale w/ ETag, 0 = miss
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

    ; Stale entry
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
    jbe .et_fit
    mov rax, rdx
.et_fit:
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
    jz .cp_url
    lea rdi, [r14 + RESP_CTYPE]
    lea rsi, [rsp + 672]
    mov rdx, rcx
    call mem_copy
    mov rcx, [rsp + 840]
    mov byte [r14 + RESP_CTYPE + rcx], 0
.cp_url:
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
; storage_cache_revalidate(rdi=url, esi=ulen, rdx=resp, ecx=new_max_age) -> eax (1/0)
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
    ; [rsp+0..639]=final, [rsp+640..1279]=tmp, [rsp+1280..1535]=etag, [rsp+1536..1663]=ctype
    ; [rsp+1664..1695]=hdr, [rsp+1696]=resp, [rsp+1704]=new_max_age, [rsp+1712]=body_ptr, [rsp+1720]=body_cap

    cmp dword [rel g_storage_enabled], 0
    je .miss
    test rdi, rdi
    jz .miss
    test esi, esi
    jle .miss

    mov rbx, rdi
    mov r12d, esi
    mov [rsp + 1696], rdx
    mov eax, ecx
    test eax, eax
    jns .ma_ok
    xor eax, eax
.ma_ok:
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
    mov r15d, [rsp + 1664 + HCACHE_CTYPE_LEN]
    cmp r15d, 127
    ja .miss_close
    mov rax, [rsp + 1664 + HCACHE_BODY_LEN]
    cmp rax, HCACHE_MAX_BODY
    ja .miss_close

    ; Read etag
    test r14d, r14d
    jz .rd_ct
    mov rdi, r13
    lea rsi, [rsp + 1280]
    mov edx, r14d
    mov ecx, HCACHE_HDR_SIZE
    call storage_pread_all
    cmp rax, r14
    jne .miss_close
.rd_ct:
    mov byte [rsp + 1280 + r14], 0

    test r15d, r15d
    jz .rd_body
    mov rdi, r13
    lea rsi, [rsp + 1536]
    mov edx, r15d
    mov ecx, HCACHE_HDR_SIZE
    add rcx, r14
    call storage_pread_all
    cmp rax, r15
    jne .miss_close
.rd_body:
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

    ; Atomically rewrite entry with refreshed expiry
    mov rdi, rbx
    mov esi, r12d
    mov rdx, [rsp + 1712]
    mov rcx, [rsp + 1664 + HCACHE_BODY_LEN]
    lea r8, [rsp + 1280]
    mov r9d, [rsp + 1704]
    call storage_cache_store

    ; Populate resp
    mov r14, [rsp + 1696]
    test r14, r14
    jz .free_ret1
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
    mov [r14 + RESP_CTYPE_LEN], r15d
    test r15d, r15d
    jz .cp_url
    lea rdi, [r14 + RESP_CTYPE]
    lea rsi, [rsp + 1536]
    mov edx, r15d
    call mem_copy
    mov byte [r14 + RESP_CTYPE + r15], 0
.cp_url:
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

.free_ret1:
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
; IndexedDB Persistence
; ============================================================================

; storage_idb_open(rdi=db_name, esi=db_len) -> eax = db_id (1..32) or -1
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

    lea rbx, [rel g_idb_dbs]
    xor r12d, r12d
.find_loop:
    cmp r12d, IDB_MAX_DBS
    jae .alloc_new
    imul eax, r12d, IDB_SLOT_SIZE
    cmp dword [rbx + rax + IDB_SLOT_USED], 0
    je .next_f
    ; Compare 32-char hash prefix
    lea rdi, [rbx + rax + IDB_SLOT_HASH]
    xor ecx, ecx
.cmp32:
    mov dl, [rdi + rcx]
    cmp dl, [rsp + rcx]
    jne .next_f
    inc ecx
    cmp ecx, 32
    jb .cmp32
    lea eax, [r12d + 1]
    jmp .done
.next_f:
    inc r12d
    jmp .find_loop

.alloc_new:
    xor r12d, r12d
.slot_loop:
    cmp r12d, IDB_MAX_DBS
    jae .fail
    imul eax, r12d, IDB_SLOT_SIZE
    cmp dword [rbx + rax + IDB_SLOT_USED], 0
    je .take_slot
    inc r12d
    jmp .slot_loop

.take_slot:
    lea rdi, [rbx + rax + IDB_SLOT_HASH]
    mov rsi, rsp
    mov edx, 32
    call mem_copy
    imul eax, r12d, IDB_SLOT_SIZE
    mov byte [rbx + rax + 32], 0
    mov dword [rbx + rax + IDB_SLOT_USED], 1
    inc dword [rel g_idb_count]
    lea eax, [r12d + 1]
    jmp .done

.fail:
    mov eax, -1
.done:
    add rsp, 80
    pop r13
    pop r12
    pop rbx
    ret

; Internal: idb_build_store_dir(edi=db_id, rsi=store, edx=slen, rcx=out640) -> rax = len or -1
idb_build_store_dir:
    push rbx
    push r12
    push r13
    sub rsp, 80
    cmp dword [rel g_storage_enabled], 0
    je .bad
    cmp edi, 1
    jb .bad
    cmp edi, IDB_MAX_DBS
    ja .bad
    test rsi, rsi
    jz .bad
    test edx, edx
    jle .bad

    mov ebx, edi
    dec ebx
    imul ebx, IDB_SLOT_SIZE
    lea rax, [rel g_idb_dbs]
    cmp dword [rax + rbx + IDB_SLOT_USED], 0
    je .bad
    lea r12, [rax + rbx + IDB_SLOT_HASH]
    mov r13, rcx

    mov rdi, rsi
    mov esi, edx
    mov rdx, rsp
    call storage_sha256_hex
    mov byte [rsp + 32], 0

    mov rdi, r13
    lea rsi, [rel g_storage_dir]
    mov edx, [rel g_storage_dir_len]
    call mem_copy
    mov rdi, r13
    mov esi, [rel g_storage_dir_len]
    lea rdx, [rel str_sub_idb]
    mov ecx, 640
    call cstr_append
    mov byte [r13 + rax], '\'
    inc rax
    mov byte [r13 + rax], 0
    mov rdi, r13
    mov rsi, rax
    mov rdx, r12
    mov ecx, 640
    call cstr_append
    mov byte [r13 + rax], '_'
    inc rax
    mov byte [r13 + rax], 0
    mov rdi, r13
    mov rsi, rax
    mov rdx, rsp
    mov ecx, 640
    call cstr_append
    jmp .done
.bad:
    mov rax, -1
.done:
    add rsp, 80
    pop r13
    pop r12
    pop rbx
    ret

; storage_idb_put(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen, r9=val, [rsp+8]=vlen) -> eax=0/-1
storage_idb_put:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 2072
    ; 7th arg vlen at [rbp + 16]

    test rcx, rcx
    jz .fail
    test r8d, r8d
    js .fail
    mov [rsp + 2008], rcx       ; key_ptr
    mov eax, r8d
    mov [rsp + 2016], rax       ; key_len
    mov [rsp + 2024], r9        ; val_ptr
    mov eax, [rbp + 16]
    test eax, eax
    js .fail
    mov [rsp + 2032], rax       ; val_len

    lea rcx, [rsp + 0]
    call idb_build_store_dir
    test rax, rax
    js .fail
    mov r12, rax                ; store_dir_len

    lea rdi, [rsp + 0]
    call win64_mkdir_p

    ; Hash key -> 64 hex chars
    mov rdi, [rsp + 2008]
    mov rsi, [rsp + 2016]
    lea rdx, [rsp + 1920]
    call storage_sha256_hex

    ; Build final_path & tmp_path
    lea rdi, [rsp + 640]
    lea rsi, [rsp + 0]
    mov rdx, r12
    call mem_copy
    mov byte [rsp + 640 + r12], '\'
    inc r12
    mov byte [rsp + 640 + r12], 0
    lea rdi, [rsp + 640]
    mov rsi, r12
    lea rdx, [rsp + 1920]
    mov ecx, 640
    call cstr_append
    mov r13, rax

    lea rdi, [rsp + 1280]
    lea rsi, [rsp + 640]
    mov rdx, r13
    call mem_copy
    mov byte [rsp + 1280 + r13], 0
    lea rdi, [rsp + 1280]
    mov rsi, r13
    lea rdx, [rel str_ext_kv_tmp]
    mov ecx, 640
    call cstr_append

    lea rdi, [rsp + 640]
    mov rsi, r13
    lea rdx, [rel str_ext_kv]
    mov ecx, 640
    call cstr_append

    ; Open tmp file
    mov edi, AT_FDCWD
    lea rsi, [rsp + 1280]
    mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov ecx, 0x1A4
    call sys_openat
    test rax, rax
    js .fail
    mov r14, rax

    mov eax, [rsp + 2016]
    mov [rsp + 2000 + IDB_REC_KLEN], eax
    mov eax, [rsp + 2032]
    mov [rsp + 2000 + IDB_REC_VLEN], eax

    xor r15, r15
    mov rdi, r14
    lea rsi, [rsp + 2000]
    mov edx, IDB_REC_HDR_SIZE
    mov rcx, r15
    call storage_pwrite_all
    cmp rax, IDB_REC_HDR_SIZE
    jne .fail_cl
    add r15, IDB_REC_HDR_SIZE

    mov rdx, [rsp + 2016]
    test rdx, rdx
    jz .wr_v
    mov rdi, r14
    mov rsi, [rsp + 2008]
    mov rcx, r15
    call storage_pwrite_all
    cmp rax, [rsp + 2016]
    jne .fail_cl
    add r15, rax

.wr_v:
    mov rdx, [rsp + 2032]
    test rdx, rdx
    jz .commit
    mov rdi, r14
    mov rsi, [rsp + 2024]
    mov rcx, r15
    call storage_pwrite_all
    cmp rax, [rsp + 2032]
    jne .fail_cl

.commit:
    mov rdi, r14
    call sys_fsync
    mov rdi, r14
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

.fail_cl:
    mov rdi, r14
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

; storage_idb_get(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen, r9=out, [rsp+8]=cap) -> rax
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
    mov eax, r8d
    mov [rsp + 736], rax
    mov [rsp + 744], r9
    mov eax, [rbp + 16]
    mov [rsp + 752], rax

    lea rcx, [rsp + 0]
    call idb_build_store_dir
    test rax, rax
    js .miss
    mov r12, rax

    mov rdi, [rsp + 728]
    mov rsi, [rsp + 736]
    lea rdx, [rsp + 640]
    call storage_sha256_hex

    mov byte [rsp + r12], '\'
    inc r12
    mov byte [rsp + r12], 0
    lea rdi, [rsp + 0]
    mov rsi, r12
    lea rdx, [rsp + 640]
    mov ecx, 640
    call cstr_append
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
    jne .miss_cl

    mov r14d, [rsp + 720 + IDB_REC_KLEN]
    mov r15d, [rsp + 720 + IDB_REC_VLEN]
    mov rax, [rsp + 752]
    test rax, rax
    jz .miss_cl
    dec rax
    cmp r15, rax
    jbe .v_fit
    mov r15, rax
.v_fit:
    test r15, r15
    jz .got_zero
    mov rdi, r13
    mov rsi, [rsp + 744]
    mov rdx, r15
    lea rcx, [r14 + IDB_REC_HDR_SIZE]
    call storage_pread_all
    cmp rax, r15
    jne .miss_cl
.got_zero:
    mov rdi, [rsp + 744]
    mov byte [rdi + r15], 0
    mov rdi, r13
    call sys_close
    mov rax, r15
    jmp .out

.miss_cl:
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

; storage_idb_delete(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen) -> eax = 0 ok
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
    test rax, rax
    js .fail
    mov r12, rax

    mov rdi, [rsp + 720]
    mov rsi, [rsp + 728]
    lea rdx, [rsp + 640]
    call storage_sha256_hex

    mov byte [rsp + r12], '\'
    inc r12
    mov byte [rsp + r12], 0
    lea rdi, [rsp + 0]
    mov rsi, r12
    lea rdx, [rsp + 640]
    mov ecx, 640
    call cstr_append
    lea rdi, [rsp + 0]
    mov rsi, rax
    lea rdx, [rel str_ext_kv]
    mov ecx, 640
    call cstr_append

    mov edi, AT_FDCWD
    lea rsi, [rsp + 0]
    xor edx, edx
    call sys_unlinkat
    xor eax, eax
    jmp .out
.fail:
    mov eax, -1
.out:
    add rsp, 752
    pop r13
    pop r12
    pop rbx
    ret

; Internal: is_raw_json_val(rdi=buf, rsi=len) -> eax = 1 if JSON object/array/string/num/bool/null
is_raw_json_val:
    test rsi, rsi
    jz .no
    movzx eax, byte [rdi]
    cmp al, '{'
    je .yes
    cmp al, '['
    je .yes
    cmp al, '"'
    je .yes
    cmp al, '-'
    je .yes
    cmp al, '0'
    jb .chk_kw
    cmp al, '9'
    jbe .yes
.chk_kw:
    cmp rsi, 4
    jne .chk_f
    cmp dword [rdi], "true"
    je .yes
    cmp dword [rdi], "null"
    je .yes
.chk_f:
    cmp rsi, 5
    jne .no
    cmp dword [rdi], "fals"
    jne .no
    cmp byte [rdi + 4], 'e'
    je .yes
.no:
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

; ============================================================================
; storage_idb_getall(edi=db_id, rsi=store, edx=slen, rcx=out_json, r8d=out_cap) -> rax = len
; Enumerates <store_dir>\*.kv via Win32 FindFirstFileA / FindNextFileA / FindClose.
; ============================================================================
storage_idb_getall:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack layout (total 10600B):
    ;   [rsp + 0    .. 639 ] : store_dir (640B)
    ;   [rsp + 640  .. 1279] : file_path (640B)
    ;   [rsp + 1280 .. 1919] : glob_path (640B)
    ;   [rsp + 1920 .. 2239] : WIN32_FIND_DATAA (320B)
    ;   [rsp + 2240 .. 10431]: val_buf (8192B)
    ;   [rsp + 10432..10439] : rec_hdr (8B)
    ;   [rsp + 10440]        : out_buf
    ;   [rsp + 10448]        : out_cap
    ;   [rsp + 10456]        : out_pos
    ;   [rsp + 10464]        : item_count
    ;   [rsp + 10472]        : hFind
    ;   [rsp + 10480]        : store_dir_len
    sub rsp, 10504

    test rcx, rcx
    jz .zero_ret
    cmp r8d, 2
    jb .zero_ret

    mov [rsp + 10440], rcx
    mov eax, r8d
    mov [rsp + 10448], rax
    mov byte [rcx], '['
    mov qword [rsp + 10456], 1
    mov qword [rsp + 10464], 0

    lea rcx, [rsp + 0]
    call idb_build_store_dir
    test rax, rax
    js .finish_empty
    mov [rsp + 10480], rax

    ; glob_path = <store_dir>\*.kv
    lea rdi, [rsp + 1280]
    lea rsi, [rsp + 0]
    mov rdx, rax
    call mem_copy
    mov rax, [rsp + 10480]
    mov byte [rsp + 1280 + rax], 0
    lea rdi, [rsp + 1280]
    mov rsi, rax
    lea rdx, [rel str_glob_kv]
    mov ecx, 640
    call cstr_append

    lea rcx, [rsp + 1280]
    lea rdx, [rsp + 1920]
    WIN64_CALL FindFirstFileA
    cmp rax, INVALID_HANDLE_VALUE
    je .finish_empty
    mov [rsp + 10472], rax

.find_item:
    ; Build file_path = <store_dir>\<cFileName>
    mov r14, [rsp + 10480]
    lea rdi, [rsp + 640]
    lea rsi, [rsp + 0]
    mov rdx, r14
    call mem_copy
    mov byte [rsp + 640 + r14], '\'
    inc r14
    mov byte [rsp + 640 + r14], 0
    lea rdi, [rsp + 640]
    mov rsi, r14
    lea rdx, [rsp + 1920 + FIND_DATA_FILENAME]
    mov ecx, 640
    call cstr_append

    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    xor edx, edx
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .find_next
    mov r14, rax

    mov rdi, r14
    lea rsi, [rsp + 10432]
    mov edx, IDB_REC_HDR_SIZE
    xor ecx, ecx
    call storage_pread_all
    cmp rax, IDB_REC_HDR_SIZE
    jne .close_next

    mov ebx, [rsp + 10432 + IDB_REC_KLEN]
    mov r15d, [rsp + 10432 + IDB_REC_VLEN]
    cmp r15, 8192
    ja .close_next

    test r15, r15
    jz .got_val
    mov rdi, r14
    lea rsi, [rsp + 2240]
    mov rdx, r15
    lea rcx, [rbx + IDB_REC_HDR_SIZE]
    call storage_pread_all
    cmp rax, r15
    jne .close_next
.got_val:
    mov rdi, r14
    call sys_close

    lea r12, [rsp + 2240]
    mov rdi, r12
    mov rsi, r15
    call is_raw_json_val
    mov rbx, rax

    mov rdi, [rsp + 10440]
    mov r13, [rsp + 10456]
    mov rcx, r13
    mov r8, [rsp + 10448]
    dec r8

    cmp qword [rsp + 10464], 0
    je .no_comma
    cmp rcx, r8
    jae .rb
    mov byte [rdi + rcx], ','
    inc rcx
.no_comma:
    test ebx, ebx
    jz .emit_q
    lea rax, [rcx + r15]
    cmp rax, r8
    ja .rb
    xor rdx, rdx
.raw_cp:
    cmp rdx, r15
    jae .item_ok
    mov al, [r12 + rdx]
    mov [rdi + rcx], al
    inc rcx
    inc rdx
    jmp .raw_cp

.emit_q:
    cmp rcx, r8
    jae .rb
    mov byte [rdi + rcx], '"'
    inc rcx
    xor rdx, rdx
.esc_l:
    cmp rdx, r15
    jae .esc_e
    movzx eax, byte [r12 + rdx]
    cmp al, '"'
    je .e_bs
    cmp al, '\'
    je .e_bs
    cmp al, 10
    je .e_nl
    cmp al, 13
    je .e_cr
    cmp al, 9
    je .e_tb
    cmp al, 0x20
    jb .e_sp
    cmp rcx, r8
    jae .rb
    mov [rdi + rcx], al
    inc rcx
    jmp .e_nx
.e_bs:
    lea r9, [rcx + 2]
    cmp r9, r8
    ja .rb
    mov byte [rdi + rcx], '\'
    mov [rdi + rcx + 1], al
    add rcx, 2
    jmp .e_nx
.e_nl:
    lea r9, [rcx + 2]
    cmp r9, r8
    ja .rb
    mov byte [rdi + rcx], '\'
    mov byte [rdi + rcx + 1], 'n'
    add rcx, 2
    jmp .e_nx
.e_cr:
    lea r9, [rcx + 2]
    cmp r9, r8
    ja .rb
    mov byte [rdi + rcx], '\'
    mov byte [rdi + rcx + 1], 'r'
    add rcx, 2
    jmp .e_nx
.e_tb:
    lea r9, [rcx + 2]
    cmp r9, r8
    ja .rb
    mov byte [rdi + rcx], '\'
    mov byte [rdi + rcx + 1], 't'
    add rcx, 2
    jmp .e_nx
.e_sp:
    cmp rcx, r8
    jae .rb
    mov byte [rdi + rcx], ' '
    inc rcx
.e_nx:
    inc rdx
    jmp .esc_l
.esc_e:
    cmp rcx, r8
    jae .rb
    mov byte [rdi + rcx], '"'
    inc rcx

.item_ok:
    mov [rsp + 10456], rcx
    inc qword [rsp + 10464]
    jmp .find_next

.rb:
    mov [rsp + 10456], r13
    jmp .find_next

.close_next:
    mov rdi, r14
    call sys_close

.find_next:
    mov rcx, [rsp + 10472]
    lea rdx, [rsp + 1920]
    WIN64_CALL FindNextFileA
    test eax, eax
    jnz .find_item

    mov rcx, [rsp + 10472]
    WIN64_CALL FindClose

.finish_empty:
    mov rdi, [rsp + 10440]
    mov rax, [rsp + 10456]
    mov byte [rdi + rax], ']'
    inc rax
    cmp rax, [rsp + 10448]
    jae .out
    mov byte [rdi + rax], 0
    jmp .out

.zero_ret:
    xor eax, eax
.out:
    add rsp, 10504
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
