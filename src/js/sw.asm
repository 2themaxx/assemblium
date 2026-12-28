; src/js/sw.asm - Persistent ServiceWorker Lifecycle & CacheStorage API
; 100% Pure x86-64 NASM Assembly - Raw Linux syscalls via storage.asm (zero libc)
;
; Persists ServiceWorker registrations to:
;   <data_dir>/sw/<origin_hash>.sw
; Persists CacheStorage entries to:
;   <data_dir>/swcache/<url_hash>.dat
; All writes are atomic (.tmp + pwrite64 + fsync + renameat) and survive full
; process restarts for offline PWA reloads.

%include "syscall.inc"
%include "abi.inc"

%define FILE_MODE           0x1A4       ; 0644

; ServiceWorker registration file header (20 bytes)
%define SWREG_MAGIC         0           ; dword: "ASWR" (0x52575341)
%define SWREG_ORIGIN_LEN    4           ; dword: origin_len_u32
%define SWREG_SCRIPT_LEN    8           ; dword: script_len_u32
%define SWREG_TS_UNIX       12          ; qword: registered_unix_u64
%define SWREG_HDR_SIZE      20
%define SWREG_MAGIC_VAL     0x52575341  ; "ASWR"

; CacheStorage entry file header (20 bytes)
%define SWCACHE_MAGIC       0           ; dword: "ASWC" (0x43575341)
%define SWCACHE_CNAME_LEN   4           ; dword: cache_name_len_u32
%define SWCACHE_URL_LEN     8           ; dword: url_len_u32
%define SWCACHE_BODY_LEN    12          ; qword: body_len_u64
%define SWCACHE_HDR_SIZE    20
%define SWCACHE_MAGIC_VAL   0x43575341  ; "ASWC"
%define SWCACHE_MAX_BODY    (128 * 1024 * 1024)

extern sys_openat, sys_fsync, sys_renameat, sys_unlinkat, sys_close
extern sys_now_unix_sec
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern storage_is_enabled, storage_get_dir, storage_sha256_hex
extern storage_pread_all, storage_pwrite_all, storage_infer_ctype

section .rodata
str_sub_sw:         db "/sw/", 0
str_sub_swcache:    db "/swcache/", 0
str_ext_sw:         db ".sw", 0
str_ext_sw_tmp:     db ".sw.tmp", 0
str_ext_dat:        db ".dat", 0
str_ext_dat_tmp:    db ".dat.tmp", 0

section .text

global sw_register
global sw_has_worker
global sw_cache_put
global sw_cache_match
global sw_intercept_fetch

; ============================================================================
; Internal: sw_cstr_append(rdi=dst, rsi=pos, rdx=src_cstr, rcx=cap) -> rax=new_pos
; ============================================================================
sw_cstr_append:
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
; Internal: extract_origin_len(rdi=url_or_origin, esi=len) -> eax = canonical origin len
; Normalizes "http://127.0.0.1:8080/offline_pwa.html" -> "http://127.0.0.1:8080"
; while leaving "http://127.0.0.1:8080" unchanged.
; ============================================================================
extract_origin_len:
    xor ecx, ecx
    ; Look for "://"
.find_scheme:
    lea eax, [ecx + 3]
    cmp eax, esi
    ja .no_scheme
    cmp byte [rdi + rcx], ':'
    jne .next_s
    cmp byte [rdi + rcx + 1], '/'
    jne .next_s
    cmp byte [rdi + rcx + 2], '/'
    jne .next_s
    add ecx, 3
    ; Scan host[:port] until '/', '?', '#', or end
.host_scan:
    cmp ecx, esi
    jae .ret_ecx
    mov al, [rdi + rcx]
    cmp al, '/'
    je .ret_ecx
    cmp al, '?'
    je .ret_ecx
    cmp al, '#'
    je .ret_ecx
    inc ecx
    jmp .host_scan
.next_s:
    inc ecx
    jmp .find_scheme
.no_scheme:
    mov ecx, esi
.strip_trail:
    cmp ecx, 1
    jbe .ret_ecx
    cmp byte [rdi + rcx - 1], '/'
    jne .ret_ecx
    dec ecx
    jmp .strip_trail
.ret_ecx:
    mov eax, ecx
    ret

; ============================================================================
; Internal: extract_path_slice(rdi=url, esi=ulen) -> rax=path_ptr (0 if none), edx=path_len
; For "http://host:port/a/b", returns ptr to "/a/b" and its length.
; ============================================================================
extract_path_slice:
    xor ecx, ecx
.find_s:
    lea eax, [ecx + 3]
    cmp eax, esi
    ja .none
    cmp byte [rdi + rcx], ':'
    jne .ns
    cmp byte [rdi + rcx + 1], '/'
    jne .ns
    cmp byte [rdi + rcx + 2], '/'
    jne .ns
    add ecx, 3
.scan_slash:
    cmp ecx, esi
    jae .none
    cmp byte [rdi + rcx], '/'
    je .found
    inc ecx
    jmp .scan_slash
.ns:
    inc ecx
    jmp .find_s
.found:
    lea rax, [rdi + rcx]
    mov edx, esi
    sub edx, ecx
    ret
.none:
    xor eax, eax
    xor edx, edx
    ret

; ============================================================================
; Internal: build_sw_paths(rdi=data, esi=len, rdx=subdir_cstr,
;                          rcx=ext_cstr, r8=tmp_ext_cstr,
;                          r9=final_buf, [rsp+8]=tmp_buf)
; ============================================================================
build_sw_paths:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; 6 pushes + ret = 56 -> sub 120 -> total 176 (16*11)
    ; [rsp + 0 .. 79]  : hex65
    ; [rsp + 80 .. 87] : subdir_cstr
    ; [rsp + 88 .. 95] : ext_cstr
    ; [rsp + 96 .. 103]: tmp_ext_cstr
    ; [rsp + 104..111] : tmp_buf
    sub rsp, 120

    mov [rsp + 80], rdx
    mov [rsp + 88], rcx
    mov [rsp + 96], r8
    mov rbx, r9                 ; final_buf
    mov rax, [rbp + 16]         ; tmp_buf (may be 0)
    mov [rsp + 104], rax

    mov esi, esi
    mov rdx, rsp                ; hex65
    call storage_sha256_hex

    call storage_get_dir        ; rax=dir_ptr
    mov r12, rax

    mov rdi, rbx
    xor esi, esi
    mov rdx, r12
    mov ecx, 640
    call sw_cstr_append

    mov rdi, rbx
    mov rsi, rax
    mov rdx, [rsp + 80]         ; "/sw/" or "/swcache/"
    mov ecx, 640
    call sw_cstr_append

    mov rdi, rbx
    mov rsi, rax
    mov rdx, rsp                ; 64 hex chars
    mov ecx, 640
    call sw_cstr_append
    mov r13, rax                ; prefix len up to end of hex

    mov rdi, rbx
    mov rsi, r13
    mov rdx, [rsp + 88]         ; ".sw" or ".dat"
    mov ecx, 640
    call sw_cstr_append

    mov r14, [rsp + 104]        ; tmp_buf
    test r14, r14
    jz .done
    mov rdi, r14
    mov rsi, rbx
    mov rdx, r13
    call mem_copy
    mov byte [r14 + r13], 0
    mov rdi, r14
    mov rsi, r13
    mov rdx, [rsp + 96]         ; ".sw.tmp" or ".dat.tmp"
    mov ecx, 640
    call sw_cstr_append
.done:
    add rsp, 120
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; sw_register(rdi=origin_ptr, esi=origin_len, rdx=script_url, ecx=script_len) -> eax = 0 ok
; Persists ServiceWorker registration to <data_dir>/sw/<origin_hash>.sw atomically.
; ============================================================================
sw_register:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; 6 pushes + ret = 56 -> sub 1352 -> total 1408 (16*88)
    ;   [rsp + 0    .. 639 ] : final_path (640B)
    ;   [rsp + 640  .. 1279] : tmp_path   (640B)
    ;   [rsp + 1280 .. 1311] : hdr        (32B, 20B used)
    ;   [rsp + 1312 .. 1319] : script_ptr
    ;   [rsp + 1320 .. 1327] : script_len
    sub rsp, 1352

    mov rbx, rdi                ; origin_ptr
    mov r12d, esi               ; origin_len
    mov [rsp + 1312], rdx       ; script_ptr
    mov eax, ecx
    mov [rsp + 1320], rax       ; script_len

    call storage_is_enabled
    test eax, eax
    jz .fail
    test rbx, rbx
    jz .fail
    test r12d, r12d
    jle .fail

    ; Normalize origin
    mov rdi, rbx
    mov esi, r12d
    call extract_origin_len
    mov r12d, eax
    test r12d, r12d
    jle .fail

    ; Build <dir>/sw/<origin_hash>.sw and .sw.tmp
    lea rax, [rsp + 640]        ; tmp_buf
    sub rsp, 16                 ; maintain 16B alignment + 7th arg
    mov [rsp], rax
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel str_sub_sw]
    lea rcx, [rel str_ext_sw]
    lea r8, [rel str_ext_sw_tmp]
    lea r9, [rsp + 16]          ; final_path
    call build_sw_paths
    add rsp, 16

    ; Build header
    call sys_now_unix_sec
    mov dword [rsp + 1280 + SWREG_MAGIC], SWREG_MAGIC_VAL
    mov [rsp + 1280 + SWREG_ORIGIN_LEN], r12d
    mov r14, [rsp + 1320]
    cmp qword [rsp + 1312], 0
    jne .s_ok
    xor r14, r14
.s_ok:
    mov [rsp + 1280 + SWREG_SCRIPT_LEN], r14d
    mov [rsp + 1280 + SWREG_TS_UNIX], rax

    ; Open tmp file
    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov ecx, FILE_MODE
    call sys_openat
    test rax, rax
    js .fail
    mov r13, rax                ; fd

    ; Write 20B header
    mov rdi, r13
    lea rsi, [rsp + 1280]
    mov edx, SWREG_HDR_SIZE
    xor ecx, ecx
    call storage_pwrite_all
    cmp rax, SWREG_HDR_SIZE
    jne .fail_close

    ; Write origin bytes
    mov rdi, r13
    mov rsi, rbx
    mov edx, r12d
    mov ecx, SWREG_HDR_SIZE
    call storage_pwrite_all
    cmp eax, r12d
    jne .fail_close

    ; Write script_url bytes
    test r14, r14
    jz .skip_script
    mov rdi, r13
    mov rsi, [rsp + 1312]
    mov rdx, r14
    lea rcx, [r12 + SWREG_HDR_SIZE]
    call storage_pwrite_all
    cmp rax, r14
    jne .fail_close
.skip_script:

    ; fsync + close + atomic renameat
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
    mov eax, -1
.out:
    add rsp, 1352
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; sw_has_worker(rdi=origin_ptr, esi=origin_len) -> eax = 1 yes, 0 no
; Checks persistent registration file on disk so it survives process restarts.
; ============================================================================
sw_has_worker:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    ; 4 pushes + ret = 40 -> sub 664 -> total 704 (16*44)
    ;   [rsp + 0   .. 639] : path_buf (640B)
    ;   [rsp + 640 .. 647] : magic_buf (8B)
    sub rsp, 664

    mov rbx, rdi
    mov r12d, esi
    call storage_is_enabled
    test eax, eax
    jz .no
    test rbx, rbx
    jz .no
    test r12d, r12d
    jle .no

    mov rdi, rbx
    mov esi, r12d
    call extract_origin_len
    mov r12d, eax
    test r12d, r12d
    jle .no

    sub rsp, 16
    mov qword [rsp], 0          ; tmp_buf = NULL
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel str_sub_sw]
    lea rcx, [rel str_ext_sw]
    xor r8d, r8d
    lea r9, [rsp + 16]          ; path_buf
    call build_sw_paths
    add rsp, 16

    mov edi, AT_FDCWD
    lea rsi, [rsp + 0]
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .no
    mov r13, rax

    mov rdi, r13
    lea rsi, [rsp + 640]
    mov edx, 4
    xor ecx, ecx
    call storage_pread_all
    mov r12, rax

    mov rdi, r13
    call sys_close

    cmp r12, 4
    jne .no
    cmp dword [rsp + 640], SWREG_MAGIC_VAL
    jne .no
    mov eax, 1
    jmp .out
.no:
    xor eax, eax
.out:
    add rsp, 664
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; sw_cache_put(rdi=cache_name, esi=clen, rdx=url, ecx=ulen,
;              r8=body, r9=blen) -> eax = 0 ok, -1 err
; Persists response body to <data_dir>/swcache/<url_hash>.dat atomically.
; ============================================================================
sw_cache_put:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; 6 pushes + ret = 56 -> sub 1368 -> total 1424 (16*89)
    ;   [rsp + 0    .. 639 ] : final_path (640B)
    ;   [rsp + 640  .. 1279] : tmp_path   (640B)
    ;   [rsp + 1280 .. 1311] : hdr        (32B, 20B used)
    ;   [rsp + 1312 .. 1319] : cache_name
    ;   [rsp + 1320 .. 1327] : clen
    ;   [rsp + 1328 .. 1335] : url
    ;   [rsp + 1336 .. 1343] : ulen
    ;   [rsp + 1344 .. 1351] : body
    ;   [rsp + 1352 .. 1359] : blen
    sub rsp, 1368

    mov [rsp + 1312], rdi
    mov eax, esi
    test rdi, rdi
    jnz .c_ok
    xor eax, eax
.c_ok:
    mov [rsp + 1320], rax
    mov [rsp + 1328], rdx
    mov eax, ecx
    mov [rsp + 1336], rax
    mov [rsp + 1344], r8
    test r8, r8
    jnz .b_ok
    xor r9, r9
.b_ok:
    mov [rsp + 1352], r9

    call storage_is_enabled
    test eax, eax
    jz .fail
    cmp qword [rsp + 1328], 0
    je .fail
    cmp qword [rsp + 1336], 0
    jle .fail

    ; Build <dir>/swcache/<url_hash>.dat and .dat.tmp
    lea rax, [rsp + 640]
    sub rsp, 16
    mov [rsp], rax
    mov rdi, [rsp + 16 + 1328]  ; url
    mov esi, [rsp + 16 + 1336]  ; ulen
    lea rdx, [rel str_sub_swcache]
    lea rcx, [rel str_ext_dat]
    lea r8, [rel str_ext_dat_tmp]
    lea r9, [rsp + 16]          ; final_path
    call build_sw_paths
    add rsp, 16

    ; Build 20-byte header
    mov dword [rsp + 1280 + SWCACHE_MAGIC], SWCACHE_MAGIC_VAL
    mov eax, [rsp + 1320]
    mov [rsp + 1280 + SWCACHE_CNAME_LEN], eax
    mov eax, [rsp + 1336]
    mov [rsp + 1280 + SWCACHE_URL_LEN], eax
    mov rax, [rsp + 1352]
    mov [rsp + 1280 + SWCACHE_BODY_LEN], rax

    ; Open tmp file
    mov edi, AT_FDCWD
    lea rsi, [rsp + 640]
    mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov ecx, FILE_MODE
    call sys_openat
    test rax, rax
    js .fail
    mov r13, rax                ; fd
    xor r14, r14                ; offset

    ; Write 20B header
    mov rdi, r13
    lea rsi, [rsp + 1280]
    mov edx, SWCACHE_HDR_SIZE
    xor ecx, ecx
    call storage_pwrite_all
    cmp rax, SWCACHE_HDR_SIZE
    jne .fail_close
    add r14, SWCACHE_HDR_SIZE

    ; Write cache_name
    mov r15, [rsp + 1320]
    test r15, r15
    jz .skip_cname
    mov rdi, r13
    mov rsi, [rsp + 1312]
    mov rdx, r15
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, r15
    jne .fail_close
    add r14, r15
.skip_cname:

    ; Write url
    mov r15, [rsp + 1336]
    mov rdi, r13
    mov rsi, [rsp + 1328]
    mov rdx, r15
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, r15
    jne .fail_close
    add r14, r15

    ; Write body
    mov r15, [rsp + 1352]
    test r15, r15
    jz .skip_body
    mov rdi, r13
    mov rsi, [rsp + 1344]
    mov rdx, r15
    mov rcx, r14
    call storage_pwrite_all
    cmp rax, r15
    jne .fail_close
.skip_body:

    ; fsync + close + atomic renameat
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
    mov eax, -1
.out:
    add rsp, 1368
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: sw_cache_match_exact(rdi=url, esi=ulen, rdx=out_ptr_ptr,
;                                rcx=out_len_ptr, r8=out_cap_ptr) -> eax=1 hit, 0 miss
; ============================================================================
sw_cache_match_exact:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; 6 pushes + ret = 56 -> sub 728 -> total 784 (16*49)
    ;   [rsp + 0   .. 639] : path_buf (640B)
    ;   [rsp + 640 .. 671] : hdr      (32B, 20B used)
    ;   [rsp + 672 .. 679] : out_ptr_ptr
    ;   [rsp + 680 .. 687] : out_len_ptr
    ;   [rsp + 688 .. 695] : out_cap_ptr
    ;   [rsp + 696 .. 703] : body_ptr
    ;   [rsp + 704 .. 711] : body_cap
    sub rsp, 728

    mov [rsp + 672], rdx
    mov [rsp + 680], rcx
    mov [rsp + 688], r8

    sub rsp, 16
    mov qword [rsp], 0
    lea rdx, [rel str_sub_swcache]
    lea rcx, [rel str_ext_dat]
    xor r8d, r8d
    lea r9, [rsp + 16]          ; path_buf
    call build_sw_paths
    add rsp, 16

    mov edi, AT_FDCWD
    lea rsi, [rsp + 0]
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .miss
    mov r13, rax                ; fd

    mov rdi, r13
    lea rsi, [rsp + 640]
    mov edx, SWCACHE_HDR_SIZE
    xor ecx, ecx
    call storage_pread_all
    cmp rax, SWCACHE_HDR_SIZE
    jne .miss_close

    cmp dword [rsp + 640 + SWCACHE_MAGIC], SWCACHE_MAGIC_VAL
    jne .miss_close

    mov r14d, [rsp + 640 + SWCACHE_CNAME_LEN]
    cmp r14d, 4096
    ja .miss_close
    mov r15d, [rsp + 640 + SWCACHE_URL_LEN]
    cmp r15d, 4096
    ja .miss_close
    mov rbx, [rsp + 640 + SWCACHE_BODY_LEN]
    cmp rbx, SWCACHE_MAX_BODY
    ja .miss_close

    ; Allocate page-rounded buffer (+1 for NUL)
    lea rax, [rbx + 1 + 4095]
    and rax, ~4095
    mov [rsp + 704], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .miss_close
    mov [rsp + 696], rax

    test rbx, rbx
    jz .body_ok
    mov rdi, r13
    mov rsi, rax
    mov rdx, rbx
    mov ecx, SWCACHE_HDR_SIZE
    add rcx, r14
    add rcx, r15
    call storage_pread_all
    cmp rax, rbx
    jne .miss_free
.body_ok:
    mov rdi, [rsp + 696]
    mov byte [rdi + rbx], 0

    mov rdi, r13
    call sys_close

    ; Write out parameters
    mov rax, [rsp + 680]        ; out_len_ptr
    test rax, rax
    jz .skip_len
    mov [rax], rbx
.skip_len:
    mov rax, [rsp + 688]        ; out_cap_ptr
    test rax, rax
    jz .skip_cap
    mov rcx, [rsp + 704]
    mov [rax], rcx
.skip_cap:
    mov rax, [rsp + 672]        ; out_ptr_ptr
    test rax, rax
    jz .free_no_ptr
    mov rcx, [rsp + 696]
    mov [rax], rcx
    mov eax, 1
    jmp .out

.free_no_ptr:
    mov rdi, [rsp + 696]
    mov rsi, [rsp + 704]
    call mem_free_pages
    mov eax, 1
    jmp .out

.miss_free:
    mov rdi, [rsp + 696]
    mov rsi, [rsp + 704]
    call mem_free_pages
.miss_close:
    mov rdi, r13
    call sys_close
.miss:
    xor eax, eax
.out:
    add rsp, 728
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; sw_cache_match(rdi=url, esi=ulen, rdx=out_ptr_ptr, rcx=out_len_ptr,
;                r8=out_cap_ptr) -> eax = 1 hit, 0 miss
; Checks exact URL hash first, then falls back to relative path slice if full URL.
; ============================================================================
sw_cache_match:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; 5 pushes + ret = 48 (16-byte aligned!)
    mov rbx, rdi                ; url
    mov r12d, esi               ; ulen
    mov r13, rdx                ; out_ptr_ptr
    mov r14, rcx                ; out_len_ptr
    mov r15, r8                 ; out_cap_ptr

    call storage_is_enabled
    test eax, eax
    jz .miss
    test rbx, rbx
    jz .miss
    test r12d, r12d
    jle .miss

    ; 1. Exact URL match
    mov rdi, rbx
    mov esi, r12d
    mov rdx, r13
    mov rcx, r14
    mov r8, r15
    call sw_cache_match_exact
    test eax, eax
    jnz .done

    ; 2. Fallback to path slice (e.g. "/offline_pwa.html") for full URLs
    mov rdi, rbx
    mov esi, r12d
    call extract_path_slice
    test rax, rax
    jz .miss
    test edx, edx
    jle .miss

    mov rdi, rax
    mov esi, edx
    mov rdx, r13
    mov rcx, r14
    mov r8, r15
    call sw_cache_match_exact
    jmp .done

.miss:
    xor eax, eax
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; sw_intercept_fetch(rdi=url_ptr, esi=url_len, rdx=resp_ptr) -> eax
;   1 = served from ServiceWorker CacheStorage (RESP_STATUS=200, RESP_FROM_CACHE=1)
;   0 = miss (no SW registered for origin or URL not cached)
; ============================================================================
sw_intercept_fetch:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; 6 pushes + ret = 56 -> sub 40 -> total 96 (16*6)
    ;   [rsp + 0  .. 7 ] : body_ptr
    ;   [rsp + 8  .. 15] : body_len
    ;   [rsp + 16 .. 23] : body_cap
    sub rsp, 40

    mov rbx, rdi                ; url_ptr
    mov r12d, esi               ; url_len
    mov r13, rdx                ; resp_ptr

    call storage_is_enabled
    test eax, eax
    jz .miss
    test rbx, rbx
    jz .miss
    test r12d, r12d
    jle .miss

    ; Check if origin has a registered ServiceWorker
    mov rdi, rbx
    mov esi, r12d
    call sw_has_worker
    test eax, eax
    jz .miss

    ; Match URL in persistent CacheStorage
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rsp + 0]          ; &body_ptr
    lea rcx, [rsp + 8]          ; &body_len
    lea r8, [rsp + 16]          ; &body_cap
    call sw_cache_match
    test eax, eax
    jz .miss

    ; Populate HttpResponse struct
    test r13, r13
    jz .free_no_resp

    mov rdi, r13
    mov esi, RESP_SIZE
    call mem_zero

    mov dword [r13 + RESP_STATUS], 200
    mov rax, [rsp + 0]
    mov [r13 + RESP_BODY_PTR], rax
    mov rax, [rsp + 8]
    mov [r13 + RESP_BODY_LEN], rax
    mov rax, [rsp + 16]
    mov [r13 + RESP_BODY_CAP], rax
    mov dword [r13 + RESP_FROM_CACHE], 1

    ; Copy final URL
    mov ecx, r12d
    cmp ecx, (URL_MAX_LEN - 1)
    jbe .u_ok
    mov ecx, (URL_MAX_LEN - 1)
.u_ok:
    mov [r13 + RESP_FINAL_URL_LEN], ecx
    lea rdi, [r13 + RESP_FINAL_URL]
    mov rsi, rbx
    mov edx, ecx
    call mem_copy
    mov ecx, [r13 + RESP_FINAL_URL_LEN]
    mov byte [r13 + RESP_FINAL_URL + rcx], 0

    ; Infer Content-Type
    mov rdi, rbx
    mov esi, r12d
    mov rdx, [rsp + 0]
    mov rcx, [rsp + 8]
    lea r8, [r13 + RESP_CTYPE]
    mov r9d, CTYPE_MAX_LEN
    call storage_infer_ctype
    mov [r13 + RESP_CTYPE_LEN], eax

    mov eax, 1
    jmp .out

.free_no_resp:
    mov rdi, [rsp + 0]
    mov rsi, [rsp + 16]
    call mem_free_pages
    mov eax, 1
    jmp .out

.miss:
    xor eax, eax
.out:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
