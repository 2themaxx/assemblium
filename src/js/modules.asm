; src/js/modules.asm - Pure x86-64 ES Modules (<script type="module">) Loader & Resolver
; Zero C, zero libc, zero external libraries.
;
; Supports:
;   - <script type="module"> inline and external src="..."
;   - import x from '...'
;   - import { a, b as c } from '...'
;   - import x, { a, b as c } from '...'
;   - import * as ns from '...'
;   - import './side-effect.js'
;   - export default expr / function / class
;   - export const / let / var / function / class
;   - export { a, b as c } and re-exports export { ... } from '...' / export * from '...'
;   - URL resolution via url_resolve + http_fetch with per-document module cache

%include "syscall.inc"
%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern str_len, str_eq, i64_to_dec
extern url_parse, url_resolve, http_fetch, http_response_free
extern js_vm_init, js_eval
extern vm_hobj_new, vm_decl_var, vm_set_var

; JsVal definitions (must match src/js/vm.asm)
%define JVT_HOBJ            8
%define VAL_TYPE            0
%define VAL_EXTRA           4
%define VAL_DATA            8
%define VAL_LEN             16
%define VAL_SIZE            24

; Module cache entry (320 bytes, max 64 modules)
%define MC_ACTIVE           0       ; dword
%define MC_OBJ_ID           4       ; dword (exports HOBJ id)
%define MC_DOC_PTR          8       ; qword (owning DomDoc*)
%define MC_URL_LEN          16      ; dword
%define MC_URL              24      ; 296 bytes (NUL-terminated resolved URL)
%define MC_SIZE             320
%define MC_MAX              64

%define MOD_OUT_CAP         262144  ; 256 KB transpiled module buffer

; Local frame for js_run_module
%define MF_DOC              0       ; qword
%define MF_VM               8       ; qword
%define MF_SRC              16      ; qword
%define MF_SRC_LEN          24      ; qword
%define MF_BASE_URL         32      ; qword
%define MF_BASE_LEN         40      ; qword
%define MF_OUT_BUF          48      ; qword
%define MF_OUT_POS          56      ; qword
%define MF_EXP_ID           64      ; dword
%define MF_IMP_SEQ          68      ; dword
%define MF_POS              72      ; qword
%define MF_VAL_TMP          80      ; JsVal (24 bytes)
%define MF_SPEC_PTR         104     ; qword
%define MF_SPEC_LEN         112     ; qword
%define MF_URL_BUF          128     ; 512 bytes (resolved URL scratch)
%define MF_NAME_BUF         640     ; 64 bytes (__mod_imp_N scratch)
%define MF_SPEC_LIST        704     ; 512 bytes (parsed import/export specifiers)
%define MF_DEF_NAME         1216    ; 64 bytes (default import ident)
%define MF_DEF_LEN          1280    ; qword
%define MF_NS_NAME          1288    ; 64 bytes (namespace import ident)
%define MF_NS_LEN           1352    ; qword
%define MF_FRAME_SIZE       1408

section .rodata

s_kw_import:        db "import", 0
s_kw_export:        db "export", 0
s_kw_from:          db "from", 0
s_kw_as:            db "as", 0
s_kw_default:       db "default", 0
s_kw_function:      db "function", 0
s_kw_class:         db "class", 0
s_kw_const:         db "const", 0
s_kw_let:           db "let", 0
s_kw_var:           db "var", 0
s_kw_async:         db "async", 0

s_mod_hdr:          db "(function(__mod_exp){", 10
s_mod_hdr_len       equ $ - s_mod_hdr
s_mod_ftr:          db 10, "})(__mod_cur_exp);", 10
s_mod_ftr_len       equ $ - s_mod_ftr

s_mod_cur_exp:      db "__mod_cur_exp", 0
s_mod_imp_pfx:      db "__mod_imp_", 0
s_exp_def_pfx:      db '__mod_exp["default"]=(', 0
s_exp_def_sfx:      db ");", 10, 0
s_exp_set1:         db '__mod_exp["', 0
s_exp_set2:         db '"]=', 0
s_const_pfx:        db "const ", 0
s_eq_sp:            db "=", 0
s_lbr_q:            db '["', 0
s_q_rbr_sc:         db '"];', 10, 0
s_obj_ass1:         db "Object.assign(__mod_exp,", 0
s_obj_ass2:         db ");", 10, 0
s_semi_nl:          db ";", 10, 0
s_default_str:      db "default", 0

section .bss
alignb 16
g_mod_cache:        resb MC_MAX * MC_SIZE
g_mod_imp_counter:  resd 1

section .text

global js_run_module, js_module_reset

; ============================================================================
; js_module_reset(rdi=doc_ptr)
; Clears cached ES modules belonging to doc_ptr (or all if rdi == 0).
; ============================================================================
js_module_reset:
    xor ecx, ecx
    lea rax, [rel g_mod_cache]
.loop:
    cmp ecx, MC_MAX
    jae .done
    imul rdx, rcx, MC_SIZE
    cmp dword [rax + rdx + MC_ACTIVE], 0
    je .next
    test rdi, rdi
    jz .clr
    cmp [rax + rdx + MC_DOC_PTR], rdi
    jne .next
.clr:
    mov dword [rax + rdx + MC_ACTIVE], 0
    mov dword [rax + rdx + MC_OBJ_ID], -1
    mov qword [rax + rdx + MC_DOC_PTR], 0
.next:
    inc ecx
    jmp .loop
.done:
    ret

; ============================================================================
; Internal: mod_cache_find(rdi=doc, rsi=url, rdx=url_len) -> eax = exports HOBJ id or -1
; ============================================================================
mod_cache_find:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    xor r14d, r14d
.loop:
    cmp r14d, MC_MAX
    jae .miss
    lea rax, [rel g_mod_cache]
    imul rcx, r14, MC_SIZE
    lea rcx, [rax + rcx]
    cmp dword [rcx + MC_ACTIVE], 0
    je .next
    cmp [rcx + MC_DOC_PTR], rbx
    jne .next
    cmp [rcx + MC_URL_LEN], r13d
    jne .next
    push rcx
    lea rdi, [rcx + MC_URL]
    mov rsi, r13
    mov rdx, r12
    mov rcx, r13
    call str_eq
    pop rcx
    test eax, eax
    jnz .hit
.next:
    inc r14d
    jmp .loop
.hit:
    mov eax, [rcx + MC_OBJ_ID]
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.miss:
    mov eax, -1
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: mod_cache_put(rdi=doc, rsi=url, rdx=url_len, ecx=obj_id)
; ============================================================================
mod_cache_put:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, ecx
    cmp r13, 295
    jbe .len_ok
    mov r13, 295
.len_ok:
    xor ecx, ecx
    lea r8, [rel g_mod_cache]
.loop:
    cmp ecx, MC_MAX
    jae .done
    imul rax, rcx, MC_SIZE
    cmp dword [r8 + rax + MC_ACTIVE], 0
    je .claim
    inc ecx
    jmp .loop
.claim:
    lea r8, [r8 + rax]
    mov dword [r8 + MC_ACTIVE], 1
    mov [r8 + MC_OBJ_ID], r14d
    mov [r8 + MC_DOC_PTR], rbx
    mov [r8 + MC_URL_LEN], r13d
    push r8
    lea rdi, [r8 + MC_URL]
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    pop r8
    mov byte [r8 + MC_URL + r13], 0
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal Output Buffer Emitters (r15 = MF frame ptr)
; ============================================================================
; mod_emit_bytes(r15=mf, rdi=ptr, rsi=len)
mod_emit_bytes:
    mov rcx, [r15 + MF_OUT_POS]
    lea rax, [rcx + rsi]
    cmp rax, MOD_OUT_CAP - 16
    jae .skip
    push rsi
    push rcx
    mov rdx, rsi
    mov rsi, rdi
    mov rdi, [r15 + MF_OUT_BUF]
    add rdi, rcx
    call mem_copy
    pop rcx
    pop rsi
    add rcx, rsi
    mov [r15 + MF_OUT_POS], rcx
.skip:
    ret

; mod_emit_cstr(r15=mf, rdi=cstr)
mod_emit_cstr:
    push rdi
    call str_len
    pop rdi
    mov rsi, rax
    jmp mod_emit_bytes

; mod_emit_byte(r15=mf, al=ch)
mod_emit_byte:
    mov rcx, [r15 + MF_OUT_POS]
    cmp rcx, MOD_OUT_CAP - 16
    jae .skip
    mov rdx, [r15 + MF_OUT_BUF]
    mov [rdx + rcx], al
    inc rcx
    mov [r15 + MF_OUT_POS], rcx
.skip:
    ret

; ============================================================================
; Internal Source Scanning Helpers (r15 = MF frame ptr)
; ============================================================================
mod_is_id_ch:
    cmp al, 'a'
    jb .c1
    cmp al, 'z'
    jbe .yes
.c1:
    cmp al, 'A'
    jb .c2
    cmp al, 'Z'
    jbe .yes
.c2:
    cmp al, '0'
    jb .c3
    cmp al, '9'
    jbe .yes
.c3:
    cmp al, '_'
    je .yes
    cmp al, '$'
    je .yes
    xor eax, eax
    ret
.yes:
    mov eax, 1
    ret

; mod_skip_ws(r15=mf) - skips spaces, tabs, CR, LF, // and /* comments
mod_skip_ws:
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
.l:
    cmp r10, r9
    jae .d
    movzx eax, byte [r8 + r10]
    cmp al, ' '
    jbe .inc
    cmp al, '/'
    jne .d
    lea rcx, [r10 + 1]
    cmp rcx, r9
    jae .d
    cmp byte [r8 + rcx], '/'
    je .lcmt
    cmp byte [r8 + rcx], '*'
    je .bcmt
    jmp .d
.lcmt:
    add r10, 2
.lcl:
    cmp r10, r9
    jae .d
    cmp byte [r8 + r10], 10
    je .inc
    inc r10
    jmp .lcl
.bcmt:
    add r10, 2
.bcl:
    lea rcx, [r10 + 1]
    cmp rcx, r9
    jae .d
    cmp byte [r8 + r10], '*'
    jne .bci
    cmp byte [r8 + rcx], '/'
    jne .bci
    add r10, 2
    jmp .l
.bci:
    inc r10
    jmp .bcl
.inc:
    inc r10
    jmp .l
.d:
    mov [r15 + MF_POS], r10
    ret

; mod_match_kw(r15=mf, rdi=kw_ptr, rsi=kw_len) -> eax = 1 if matched (and advances MF_POS), 0 else
mod_match_kw:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
    lea rax, [r10 + r12]
    cmp rax, r9
    ja .no
    ; Check boundary after keyword
    cmp rax, r9
    je .cmp_txt
    movzx eax, byte [r8 + rax]
    call mod_is_id_ch
    test eax, eax
    jnz .no
.cmp_txt:
    lea rdi, [r8 + r10]
    mov rsi, r12
    mov rdx, rbx
    mov rcx, r12
    call str_eq
    test eax, eax
    jz .no
    add [r15 + MF_POS], r12
    mov eax, 1
    pop r12
    pop rbx
    ret
.no:
    xor eax, eax
    pop r12
    pop rbx
    ret

; mod_read_ident(r15=mf) -> rax=ptr, rdx=len (0 if none)
mod_read_ident:
    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
    mov r11, r10
    cmp r10, r9
    jae .empty
    movzx eax, byte [r8 + r10]
    cmp al, '0'
    jb .chk
    cmp al, '9'
    jbe .empty
.chk:
    call mod_is_id_ch
    test eax, eax
    jz .empty
.l:
    inc r10
    cmp r10, r9
    jae .done
    movzx eax, byte [r8 + r10]
    call mod_is_id_ch
    test eax, eax
    jnz .l
.done:
    mov [r15 + MF_POS], r10
    lea rax, [r8 + r11]
    mov rdx, r10
    sub rdx, r11
    ret
.empty:
    xor eax, eax
    xor edx, edx
    ret

; mod_read_string(r15=mf) -> rax=inner_ptr, rdx=inner_len (0 if not quote)
mod_read_string:
    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
    cmp r10, r9
    jae .none
    movzx ecx, byte [r8 + r10]
    cmp cl, '"'
    je .ok
    cmp cl, "'"
    jne .none
.ok:
    inc r10
    mov r11, r10
.l:
    cmp r10, r9
    jae .none
    movzx eax, byte [r8 + r10]
    cmp al, '\'
    jne .chk_q
    add r10, 2
    jmp .l
.chk_q:
    cmp al, cl
    je .end
    inc r10
    jmp .l
.end:
    lea rax, [r8 + r11]
    mov rdx, r10
    sub rdx, r11
    inc r10
    mov [r15 + MF_POS], r10
    ret
.none:
    xor eax, eax
    xor edx, edx
    ret

; mod_skip_balanced_brace(r15=mf) - starting on '{', emits everything through matching '}'
mod_emit_balanced_brace:
    push rbx
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
    xor ebx, ebx
.l:
    cmp r10, r9
    jae .d
    movzx eax, byte [r8 + r10]
    cmp al, '"'
    je .q
    cmp al, "'"
    je .q
    cmp al, '`'
    je .q
    cmp al, '{'
    jne .rb
    inc ebx
    jmp .em
.rb:
    cmp al, '}'
    jne .em
    dec ebx
    jmp .em_end
.q:
    mov r11b, al
.ql:
    push r8
    push r9
    push r10
    push r11
    call mod_emit_byte
    pop r11
    pop r10
    pop r9
    pop r8
    inc r10
    cmp r10, r9
    jae .d
    movzx eax, byte [r8 + r10]
    cmp al, '\'
    jne .qchk
    push r8
    push r9
    push r10
    push r11
    call mod_emit_byte
    pop r11
    pop r10
    pop r9
    pop r8
    inc r10
    cmp r10, r9
    jae .d
    movzx eax, byte [r8 + r10]
    jmp .ql
.qchk:
    cmp al, r11b
    jne .ql
.em:
    push r8
    push r9
    push r10
    call mod_emit_byte
    pop r10
    pop r9
    pop r8
    inc r10
    jmp .l
.em_end:
    push r8
    push r9
    push r10
    call mod_emit_byte
    pop r10
    pop r9
    pop r8
    inc r10
    test ebx, ebx
    jnz .l
.d:
    mov [r15 + MF_POS], r10
    pop rbx
    ret

; ============================================================================
; Internal: mod_load_dep(r15=mf, rdi=spec_ptr, rsi=spec_len) -> eax = exp_obj_id or -1
; Resolves module specifier against base URL, fetches if not cached, runs module.
; ============================================================================
mod_load_dep:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, RESP_SIZE + URL_SIZE + 32
    mov r12, rdi
    mov r13, rsi
    ; Strip leading "./" so url_resolve resolves "./math.js" -> "/math.js"
.strip_dotslash:
    cmp r13, 2
    jb .after_strip
    cmp word [r12], "./"
    jne .after_strip
    add r12, 2
    sub r13, 2
    jmp .strip_dotslash
.after_strip:

    ; Resolve spec against MF_BASE_URL (parsed into stack Url) or DOC_BASE_URL_PTR (Url*)
    mov rdi, [r15 + MF_BASE_URL]
    mov rsi, [r15 + MF_BASE_LEN]
    test rdi, rdi
    jz .use_doc_base
    test rsi, rsi
    jz .use_doc_base
    lea rdx, [rsp + RESP_SIZE + 16]
    call url_parse
    test rax, rax
    js .use_doc_base
    lea rdi, [rsp + RESP_SIZE + 16]
    jmp .have_base
.use_doc_base:
    mov rax, [r15 + MF_DOC]
    mov rdi, [rax + DOC_BASE_URL_PTR]
    test rdi, rdi
    jz .raw_url
.have_base:
    mov rsi, r12
    mov rdx, r13
    lea rcx, [r15 + MF_URL_BUF]
    mov r8d, 511
    call url_resolve
    test rax, rax
    jle .raw_url
    mov r14, rax
    jmp .chk_cache
.raw_url:
    mov r14, r13
    cmp r14, 511
    jbe .cp_raw
    mov r14, 511
.cp_raw:
    lea rdi, [r15 + MF_URL_BUF]
    mov rsi, r12
    mov rdx, r14
    call mem_copy
    mov byte [r15 + MF_URL_BUF + r14], 0

.chk_cache:
    mov rdi, [r15 + MF_DOC]
    lea rsi, [r15 + MF_URL_BUF]
    mov rdx, r14
    call mod_cache_find
    test eax, eax
    jns .ret

    ; Fetch remote/local module source via http_fetch
    mov rdi, rsp
    mov esi, RESP_SIZE
    call mem_zero
    lea rdi, [r15 + MF_URL_BUF]
    mov rsi, r14
    mov edx, HTTP_GET
    xor ecx, ecx
    xor r8d, r8d
    mov r9, rsp
    call http_fetch
    test rax, rax
    js .fail
    cmp qword [rsp + RESP_BODY_PTR], 0
    je .fail_free

    ; Recursively execute imported module!
    mov rdi, [r15 + MF_DOC]
    mov rsi, [rsp + RESP_BODY_PTR]
    mov rdx, [rsp + RESP_BODY_LEN]
    lea rcx, [r15 + MF_URL_BUF]
    mov r8, r14
    call js_run_module
    mov ebx, eax
    mov rdi, rsp
    call http_response_free
    mov eax, ebx
    jmp .ret

.fail_free:
    mov rdi, rsp
    call http_response_free
.fail:
    ; Return empty exports object so dependent module doesn't crash hard
    mov rdi, [r15 + MF_VM]
    call vm_hobj_new
.ret:
    add rsp, RESP_SIZE + URL_SIZE + 32
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: mod_bind_dep_tmp(r15=mf, edi=dep_obj_id) -> rax=name_ptr, rdx=name_len
; Stores dep exports HOBJ into VM global __mod_imp_N
; ============================================================================
mod_bind_dep_tmp:
    push rbx
    push r12
    mov ebx, edi
    mov eax, [rel g_mod_imp_counter]
    inc dword [rel g_mod_imp_counter]
    lea rdi, [r15 + MF_NAME_BUF]
    lea rsi, [rel s_mod_imp_pfx]
    mov edx, 10
    push rax
    call mem_copy
    pop rdi
    lea rsi, [r15 + MF_NAME_BUF + 10]
    call i64_to_dec
    lea r12, [rax + 10]
    mov byte [r15 + MF_NAME_BUF + r12], 0

    mov dword [r15 + MF_VAL_TMP + VAL_TYPE], JVT_HOBJ
    mov dword [r15 + MF_VAL_TMP + VAL_EXTRA], 0
    mov [r15 + MF_VAL_TMP + VAL_DATA], rbx
    mov qword [r15 + MF_VAL_TMP + VAL_LEN], 0

    mov rdi, [r15 + MF_VM]
    lea rsi, [r15 + MF_NAME_BUF]
    mov rdx, r12
    lea rcx, [r15 + MF_VAL_TMP]
    call vm_set_var

    lea rax, [r15 + MF_NAME_BUF]
    mov rdx, r12
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: mod_handle_import(r15=mf)
; Called right after consuming keyword 'import'.
; ============================================================================
mod_handle_import:
    push rbx
    push r12
    push r13
    push r14
    mov qword [r15 + MF_DEF_LEN], 0
    mov qword [r15 + MF_NS_LEN], 0
    xor r14d, r14d              ; named_count (stored in MF_SPEC_LIST as pairs: 2*16 bytes each)

    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
    cmp r10, r9
    jae .done
    movzx eax, byte [r8 + r10]

    ; Case 1: import './side.js'
    cmp al, '"'
    je .bare_str
    cmp al, "'"
    je .bare_str

    ; Case 2: import * as ns from '...'
    cmp al, '*'
    je .star_imp

    ; Case 3: import { a, b as c } from '...'
    cmp al, '{'
    je .named_imp

    ; Case 4: import defName [, { ... } | * as ns] from '...'
    call mod_read_ident
    test rdx, rdx
    jz .skip_stmt
    cmp rdx, 63
    jbe .dl_ok
    mov rdx, 63
.dl_ok:
    mov [r15 + MF_DEF_LEN], rdx
    lea rdi, [r15 + MF_DEF_NAME]
    mov rsi, rax
    call mem_copy
    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r10, [r15 + MF_POS]
    cmp r10, [r15 + MF_SRC_LEN]
    jae .done
    cmp byte [r8 + r10], ','
    jne .expect_from
    inc qword [r15 + MF_POS]
    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r10, [r15 + MF_POS]
    cmp r10, [r15 + MF_SRC_LEN]
    jae .done
    cmp byte [r8 + r10], '*'
    je .star_imp
    cmp byte [r8 + r10], '{'
    je .named_imp
    jmp .expect_from

.star_imp:
    inc qword [r15 + MF_POS]
    call mod_skip_ws
    lea rdi, [rel s_kw_as]
    mov esi, 2
    call mod_match_kw
    call mod_read_ident
    test rdx, rdx
    jz .expect_from
    cmp rdx, 63
    jbe .nl_ok
    mov rdx, 63
.nl_ok:
    mov [r15 + MF_NS_LEN], rdx
    lea rdi, [r15 + MF_NS_NAME]
    mov rsi, rax
    call mem_copy
    jmp .expect_from

.named_imp:
    inc qword [r15 + MF_POS]    ; skip '{'
.ni_loop:
    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r10, [r15 + MF_POS]
    cmp r10, [r15 + MF_SRC_LEN]
    jae .expect_from
    cmp byte [r8 + r10], '}'
    je .ni_end
    call mod_read_ident         ; exported name
    test rdx, rdx
    jz .ni_end
    mov rbx, rax
    mov r12, rdx
    mov r13, rax                ; local = exported by default
    push rdx                    ; local_len
    call mod_skip_ws
    lea rdi, [rel s_kw_as]
    mov esi, 2
    call mod_match_kw
    test eax, eax
    jz .ni_store
    call mod_read_ident
    test rdx, rdx
    jz .ni_store
    mov r13, rax
    mov [rsp], rdx
.ni_store:
    pop rax                     ; local_len
    cmp r14d, 16
    jae .ni_comma
    imul rcx, r14, 32
    lea rdx, [r15 + MF_SPEC_LIST + rcx]
    mov [rdx + 0], rbx          ; exp_ptr
    mov [rdx + 8], r12          ; exp_len
    mov [rdx + 16], r13         ; loc_ptr
    mov [rdx + 24], rax         ; loc_len
    inc r14d
.ni_comma:
    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r10, [r15 + MF_POS]
    cmp r10, [r15 + MF_SRC_LEN]
    jae .expect_from
    cmp byte [r8 + r10], ','
    jne .ni_loop
    inc qword [r15 + MF_POS]
    jmp .ni_loop
.ni_end:
    inc qword [r15 + MF_POS]    ; skip '}'

.expect_from:
    call mod_skip_ws
    lea rdi, [rel s_kw_from]
    mov esi, 4
    call mod_match_kw
.bare_str:
    call mod_read_string
    test rdx, rdx
    jz .skip_stmt
    mov [r15 + MF_SPEC_PTR], rax
    mov [r15 + MF_SPEC_LEN], rdx
    ; Consume optional trailing ';'
    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r10, [r15 + MF_POS]
    cmp r10, [r15 + MF_SRC_LEN]
    jae .do_load
    cmp byte [r8 + r10], ';'
    jne .do_load
    inc qword [r15 + MF_POS]

.do_load:
    mov rdi, [r15 + MF_SPEC_PTR]
    mov rsi, [r15 + MF_SPEC_LEN]
    call mod_load_dep
    mov edi, eax
    call mod_bind_dep_tmp
    mov rbx, rax                ; __mod_imp_N ptr
    mov r12, rdx                ; __mod_imp_N len

    ; Emit default import: const <def> = __mod_imp_N["default"];
    cmp qword [r15 + MF_DEF_LEN], 0
    je .emit_ns
    lea rdi, [rel s_const_pfx]
    call mod_emit_cstr
    lea rdi, [r15 + MF_DEF_NAME]
    mov rsi, [r15 + MF_DEF_LEN]
    call mod_emit_bytes
    lea rdi, [rel s_eq_sp]
    call mod_emit_cstr
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    lea rdi, [rel s_lbr_q]
    call mod_emit_cstr
    lea rdi, [rel s_default_str]
    call mod_emit_cstr
    lea rdi, [rel s_q_rbr_sc]
    call mod_emit_cstr

.emit_ns:
    cmp qword [r15 + MF_NS_LEN], 0
    je .emit_named
    lea rdi, [rel s_const_pfx]
    call mod_emit_cstr
    lea rdi, [r15 + MF_NS_NAME]
    mov rsi, [r15 + MF_NS_LEN]
    call mod_emit_bytes
    lea rdi, [rel s_eq_sp]
    call mod_emit_cstr
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    lea rdi, [rel s_semi_nl]
    call mod_emit_cstr

.emit_named:
    xor r13d, r13d
.en_l:
    cmp r13d, r14d
    jae .done
    imul rcx, r13, 32
    lea rax, [r15 + MF_SPEC_LIST + rcx]
    push rax
    lea rdi, [rel s_const_pfx]
    call mod_emit_cstr
    pop rax
    push rax
    mov rdi, [rax + 16]         ; loc_ptr
    mov rsi, [rax + 24]         ; loc_len
    call mod_emit_bytes
    lea rdi, [rel s_eq_sp]
    call mod_emit_cstr
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    lea rdi, [rel s_lbr_q]
    call mod_emit_cstr
    pop rax
    mov rdi, [rax + 0]          ; exp_ptr
    mov rsi, [rax + 8]          ; exp_len
    call mod_emit_bytes
    lea rdi, [rel s_q_rbr_sc]
    call mod_emit_cstr
    inc r13d
    jmp .en_l

.skip_stmt:
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
.ss_l:
    cmp r10, r9
    jae .ss_d
    mov al, [r8 + r10]
    inc r10
    cmp al, ';'
    je .ss_d
    cmp al, 10
    je .ss_d
    jmp .ss_l
.ss_d:
    mov [r15 + MF_POS], r10
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: mod_handle_export(r15=mf)
; Called right after consuming keyword 'export'.
; ============================================================================
mod_handle_export:
    push rbx
    push r12
    push r13
    push r14
    call mod_skip_ws

    ; 1. export default ...
    lea rdi, [rel s_kw_default]
    mov esi, 7
    call mod_match_kw
    test eax, eax
    jnz .exp_default

    ; 2. export * from '...'
    mov r8, [r15 + MF_SRC]
    mov r10, [r15 + MF_POS]
    cmp r10, [r15 + MF_SRC_LEN]
    jae .done
    cmp byte [r8 + r10], '*'
    je .exp_star

    ; 3. export { a, b as c } [from '...']
    cmp byte [r8 + r10], '{'
    je .exp_braces

    ; 4. export async function / export function / export class
    lea rdi, [rel s_kw_async]
    mov esi, 5
    call mod_match_kw
    test eax, eax
    jz .chk_fn
    lea rdi, [rel s_kw_async]
    call mod_emit_cstr
    mov al, ' '
    call mod_emit_byte
    call mod_skip_ws
.chk_fn:
    lea rdi, [rel s_kw_function]
    mov esi, 8
    call mod_match_kw
    test eax, eax
    jnz .exp_fn_or_cls_f
    lea rdi, [rel s_kw_class]
    mov esi, 5
    call mod_match_kw
    test eax, eax
    jnz .exp_fn_or_cls_c

    ; 5. export const / let / var name = expr;
    lea rdi, [rel s_kw_const]
    mov esi, 5
    call mod_match_kw
    test eax, eax
    jnz .exp_var_c
    lea rdi, [rel s_kw_let]
    mov esi, 3
    call mod_match_kw
    test eax, eax
    jnz .exp_var_l
    lea rdi, [rel s_kw_var]
    mov esi, 3
    call mod_match_kw
    test eax, eax
    jnz .exp_var_v
    jmp .done

.exp_var_c:
    lea rdi, [rel s_kw_const]
    jmp .exp_var_go
.exp_var_l:
    lea rdi, [rel s_kw_let]
    jmp .exp_var_go
.exp_var_v:
    lea rdi, [rel s_kw_var]
.exp_var_go:
    call mod_emit_cstr
    mov al, ' '
    call mod_emit_byte
    call mod_read_ident
    test rdx, rdx
    jz .done
    mov rbx, rax                ; var name ptr
    mov r12, rdx                ; var name len
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    ; Emit rest of statement until ';' or newline at brace/paren depth 0
    call .emit_stmt_tail
    lea rdi, [rel s_semi_nl]
    call mod_emit_cstr
    ; Emit __mod_exp["name"] = name;
    lea rdi, [rel s_exp_set1]
    call mod_emit_cstr
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    lea rdi, [rel s_exp_set2]
    call mod_emit_cstr
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    lea rdi, [rel s_semi_nl]
    call mod_emit_cstr
    jmp .done

.exp_fn_or_cls_f:
    lea rdi, [rel s_kw_function]
    jmp .exp_fc_go
.exp_fn_or_cls_c:
    lea rdi, [rel s_kw_class]
.exp_fc_go:
    call mod_emit_cstr
    mov al, ' '
    call mod_emit_byte
    call mod_read_ident
    test rdx, rdx
    jz .done
    mov rbx, rax
    mov r12, rdx
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    ; Copy until '{', then balanced '{...}'
    call .emit_until_lbrace
    call mod_emit_balanced_brace
    mov al, 10
    call mod_emit_byte
    lea rdi, [rel s_exp_set1]
    call mod_emit_cstr
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    lea rdi, [rel s_exp_set2]
    call mod_emit_cstr
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    lea rdi, [rel s_semi_nl]
    call mod_emit_cstr
    jmp .done

.exp_default:
    call mod_skip_ws
    lea rdi, [rel s_exp_def_pfx]
    call mod_emit_cstr
    ; Check if default exports a function or class expression
    mov r8, [r15 + MF_SRC]
    mov r10, [r15 + MF_POS]
    lea rdi, [rel s_kw_function]
    mov esi, 8
    call mod_match_kw
    test eax, eax
    jnz .ed_fc_f
    lea rdi, [rel s_kw_class]
    mov esi, 5
    call mod_match_kw
    test eax, eax
    jnz .ed_fc_c
    call .emit_stmt_tail
    lea rdi, [rel s_exp_def_sfx]
    call mod_emit_cstr
    jmp .done
.ed_fc_f:
    lea rdi, [rel s_kw_function]
    jmp .ed_fc_go
.ed_fc_c:
    lea rdi, [rel s_kw_class]
.ed_fc_go:
    call mod_emit_cstr
    call .emit_until_lbrace
    call mod_emit_balanced_brace
    lea rdi, [rel s_exp_def_sfx]
    call mod_emit_cstr
    jmp .done

.exp_star:
    inc qword [r15 + MF_POS]
    call mod_skip_ws
    lea rdi, [rel s_kw_from]
    mov esi, 4
    call mod_match_kw
    call mod_read_string
    test rdx, rdx
    jz .done
    mov rdi, rax
    mov rsi, rdx
    call mod_load_dep
    mov edi, eax
    call mod_bind_dep_tmp
    mov rbx, rax
    mov r12, rdx
    lea rdi, [rel s_obj_ass1]
    call mod_emit_cstr
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    lea rdi, [rel s_obj_ass2]
    call mod_emit_cstr
    jmp .done

.exp_braces:
    inc qword [r15 + MF_POS]    ; skip '{'
    xor r14d, r14d
.eb_l:
    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r10, [r15 + MF_POS]
    cmp r10, [r15 + MF_SRC_LEN]
    jae .eb_after
    cmp byte [r8 + r10], '}'
    je .eb_end
    call mod_read_ident         ; local name
    test rdx, rdx
    jz .eb_end
    mov rbx, rax
    mov r12, rdx
    mov r13, rax                ; export name = local by default
    push rdx
    call mod_skip_ws
    lea rdi, [rel s_kw_as]
    mov esi, 2
    call mod_match_kw
    test eax, eax
    jz .eb_st
    call mod_read_ident
    test rdx, rdx
    jz .eb_st
    mov r13, rax
    mov [rsp], rdx
.eb_st:
    pop rax
    cmp r14d, 16
    jae .eb_c
    imul rcx, r14, 32
    lea rdx, [r15 + MF_SPEC_LIST + rcx]
    mov [rdx + 0], rbx          ; loc_ptr
    mov [rdx + 8], r12          ; loc_len
    mov [rdx + 16], r13         ; exp_ptr
    mov [rdx + 24], rax         ; exp_len
    inc r14d
.eb_c:
    call mod_skip_ws
    mov r8, [r15 + MF_SRC]
    mov r10, [r15 + MF_POS]
    cmp r10, [r15 + MF_SRC_LEN]
    jae .eb_after
    cmp byte [r8 + r10], ','
    jne .eb_l
    inc qword [r15 + MF_POS]
    jmp .eb_l
.eb_end:
    inc qword [r15 + MF_POS]
.eb_after:
    call mod_skip_ws
    lea rdi, [rel s_kw_from]
    mov esi, 4
    call mod_match_kw
    test eax, eax
    jnz .eb_reexport

    xor r13d, r13d
.eb_em:
    cmp r13d, r14d
    jae .done
    imul rcx, r13, 32
    lea rax, [r15 + MF_SPEC_LIST + rcx]
    push rax
    lea rdi, [rel s_exp_set1]
    call mod_emit_cstr
    pop rax
    push rax
    mov rdi, [rax + 16]
    mov rsi, [rax + 24]
    call mod_emit_bytes
    lea rdi, [rel s_exp_set2]
    call mod_emit_cstr
    pop rax
    mov rdi, [rax + 0]
    mov rsi, [rax + 8]
    call mod_emit_bytes
    lea rdi, [rel s_semi_nl]
    call mod_emit_cstr
    inc r13d
    jmp .eb_em

.eb_reexport:
    call mod_read_string
    test rdx, rdx
    jz .done
    mov rdi, rax
    mov rsi, rdx
    call mod_load_dep
    mov edi, eax
    call mod_bind_dep_tmp
    mov rbx, rax
    mov r12, rdx
    xor r13d, r13d
.eb_re_l:
    cmp r13d, r14d
    jae .done
    imul rcx, r13, 32
    lea rax, [r15 + MF_SPEC_LIST + rcx]
    push rax
    lea rdi, [rel s_exp_set1]
    call mod_emit_cstr
    pop rax
    push rax
    mov rdi, [rax + 16]
    mov rsi, [rax + 24]
    call mod_emit_bytes
    lea rdi, [rel s_exp_set2]
    call mod_emit_cstr
    mov rdi, rbx
    mov rsi, r12
    call mod_emit_bytes
    lea rdi, [rel s_lbr_q]
    call mod_emit_cstr
    pop rax
    mov rdi, [rax + 0]
    mov rsi, [rax + 8]
    call mod_emit_bytes
    lea rdi, [rel s_q_rbr_sc]
    call mod_emit_cstr
    inc r13d
    jmp .eb_re_l

.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; Local helper: emit bytes until '{' (leaves MF_POS on '{')
.emit_until_lbrace:
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
.eul_l:
    cmp r10, r9
    jae .eul_d
    movzx eax, byte [r8 + r10]
    cmp al, '{'
    je .eul_d
    push r8
    push r9
    push r10
    call mod_emit_byte
    pop r10
    pop r9
    pop r8
    inc r10
    jmp .eul_l
.eul_d:
    mov [r15 + MF_POS], r10
    ret

; Local helper: emit expression/statement tail up to depth-0 ';' or newline
.emit_stmt_tail:
    push rbx
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
    xor ebx, ebx
.est_l:
    cmp r10, r9
    jae .est_d
    movzx eax, byte [r8 + r10]
    cmp al, '"'
    je .est_q
    cmp al, "'"
    je .est_q
    cmp al, '`'
    je .est_q
    cmp al, '('
    je .est_o
    cmp al, '['
    je .est_o
    cmp al, '{'
    je .est_o
    cmp al, ')'
    je .est_c
    cmp al, ']'
    je .est_c
    cmp al, '}'
    je .est_c
    test ebx, ebx
    jnz .est_em
    cmp al, ';'
    je .est_semi
    cmp al, 10
    je .est_nl
    jmp .est_em
.est_o:
    inc ebx
    jmp .est_em
.est_c:
    test ebx, ebx
    jz .est_d
    dec ebx
    jmp .est_em
.est_q:
    mov r11b, al
.est_ql:
    push r8
    push r9
    push r10
    push r11
    call mod_emit_byte
    pop r11
    pop r10
    pop r9
    pop r8
    inc r10
    cmp r10, r9
    jae .est_d
    movzx eax, byte [r8 + r10]
    cmp al, '\'
    jne .est_qc
    push r8
    push r9
    push r10
    push r11
    call mod_emit_byte
    pop r11
    pop r10
    pop r9
    pop r8
    inc r10
    cmp r10, r9
    jae .est_d
    movzx eax, byte [r8 + r10]
    jmp .est_ql
.est_qc:
    cmp al, r11b
    jne .est_ql
.est_em:
    push r8
    push r9
    push r10
    call mod_emit_byte
    pop r10
    pop r9
    pop r8
    inc r10
    jmp .est_l
.est_semi:
    inc r10
.est_nl:
.est_d:
    mov [r15 + MF_POS], r10
    pop rbx
    ret

; ============================================================================
; js_run_module(rdi=doc, rsi=src, rdx=src_len, rcx=base_url_ptr, r8=base_url_len)
;   -> rax = exports HOBJ id (>= 0) on success, -1 on error
; ============================================================================
js_run_module:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, MF_FRAME_SIZE
    mov r15, rsp

    mov [r15 + MF_DOC], rdi
    mov [r15 + MF_SRC], rsi
    mov [r15 + MF_SRC_LEN], rdx
    mov [r15 + MF_BASE_URL], rcx
    mov [r15 + MF_BASE_LEN], r8
    mov qword [r15 + MF_POS], 0
    mov qword [r15 + MF_OUT_POS], 0
    mov qword [r15 + MF_OUT_BUF], 0

    ; Ensure VM initialized
    cmp qword [rdi + DOC_JS_VM_PTR], 0
    jne .have_vm
    call js_vm_init
    test rax, rax
    js .fail
    mov rdi, [r15 + MF_DOC]
.have_vm:
    mov rax, [rdi + DOC_JS_VM_PTR]
    mov [r15 + MF_VM], rax

    ; Check module cache if base_url provided
    cmp qword [r15 + MF_BASE_URL], 0
    je .new_exp
    cmp qword [r15 + MF_BASE_LEN], 0
    je .new_exp
    mov rdi, [r15 + MF_DOC]
    mov rsi, [r15 + MF_BASE_URL]
    mov rdx, [r15 + MF_BASE_LEN]
    call mod_cache_find
    test eax, eax
    jns .ret_id

.new_exp:
    mov rdi, [r15 + MF_VM]
    call vm_hobj_new
    test eax, eax
    js .fail
    mov [r15 + MF_EXP_ID], eax

    ; Register in cache before executing (circular-import safe!)
    cmp qword [r15 + MF_BASE_URL], 0
    je .alloc_out
    cmp qword [r15 + MF_BASE_LEN], 0
    je .alloc_out
    mov rdi, [r15 + MF_DOC]
    mov rsi, [r15 + MF_BASE_URL]
    mov rdx, [r15 + MF_BASE_LEN]
    mov ecx, [r15 + MF_EXP_ID]
    call mod_cache_put

.alloc_out:
    mov rdi, MOD_OUT_CAP
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [r15 + MF_OUT_BUF], rax

    ; Emit IIFE header
    lea rdi, [rel s_mod_hdr]
    mov esi, s_mod_hdr_len
    call mod_emit_bytes

    ; Scan module source, rewriting top-level import/export statements
    xor r14d, r14d              ; brace depth = 0
.scan_loop:
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
    cmp r10, r9
    jae .scan_done

    ; Only match import/export at top level (brace depth 0)
    test r14d, r14d
    jnz .copy_ch

    ; Check if we are at start of an identifier matching import / export
    movzx eax, byte [r8 + r10]
    cmp al, 'i'
    jne .chk_exp_kw
    ; Verify preceded by non-ident char (or start of file)
    test r10, r10
    jz .try_imp
    movzx eax, byte [r8 + r10 - 1]
    call mod_is_id_ch
    test eax, eax
    jnz .copy_ch
    cmp byte [r8 + r10 - 1], '.'
    je .copy_ch
.try_imp:
    lea rdi, [rel s_kw_import]
    mov esi, 6
    call mod_match_kw
    test eax, eax
    jz .copy_ch
    call mod_handle_import
    jmp .scan_loop

.chk_exp_kw:
    cmp al, 'e'
    jne .copy_ch
    test r10, r10
    jz .try_exp
    movzx eax, byte [r8 + r10 - 1]
    call mod_is_id_ch
    test eax, eax
    jnz .copy_ch
    cmp byte [r8 + r10 - 1], '.'
    je .copy_ch
.try_exp:
    lea rdi, [rel s_kw_export]
    mov esi, 6
    call mod_match_kw
    test eax, eax
    jz .copy_ch
    call mod_handle_export
    jmp .scan_loop

.copy_ch:
    mov r8, [r15 + MF_SRC]
    mov r9, [r15 + MF_SRC_LEN]
    mov r10, [r15 + MF_POS]
    movzx eax, byte [r8 + r10]

    ; Preserve string literals intact
    cmp al, '"'
    je .copy_str
    cmp al, "'"
    je .copy_str
    cmp al, '`'
    je .copy_str

    ; Preserve comments intact
    cmp al, '/'
    jne .chk_brace
    lea rcx, [r10 + 1]
    cmp rcx, r9
    jae .emit_one
    cmp byte [r8 + rcx], '/'
    je .copy_lcmt
    cmp byte [r8 + rcx], '*'
    je .copy_bcmt
    jmp .emit_one

.chk_brace:
    cmp al, '{'
    jne .chk_rbr
    inc r14d
    jmp .emit_one
.chk_rbr:
    cmp al, '}'
    jne .emit_one
    test r14d, r14d
    jz .emit_one
    dec r14d
.emit_one:
    push r10
    call mod_emit_byte
    pop r10
    inc r10
    mov [r15 + MF_POS], r10
    jmp .scan_loop

.copy_str:
    mov bl, al
.cs_l:
    push r8
    push r9
    push r10
    call mod_emit_byte
    pop r10
    pop r9
    pop r8
    inc r10
    cmp r10, r9
    jae .cs_d
    movzx eax, byte [r8 + r10]
    cmp al, '\'
    jne .cs_q
    push r8
    push r9
    push r10
    call mod_emit_byte
    pop r10
    pop r9
    pop r8
    inc r10
    cmp r10, r9
    jae .cs_d
    movzx eax, byte [r8 + r10]
    jmp .cs_l
.cs_q:
    cmp al, bl
    jne .cs_l
    push r10
    call mod_emit_byte
    pop r10
    inc r10
.cs_d:
    mov [r15 + MF_POS], r10
    jmp .scan_loop

.copy_lcmt:
    push r8
    push r9
    push r10
    call mod_emit_byte
    pop r10
    pop r9
    pop r8
    inc r10
    cmp r10, r9
    jae .cl_d
    movzx eax, byte [r8 + r10]
    cmp al, 10
    jne .copy_lcmt
.cl_d:
    mov [r15 + MF_POS], r10
    jmp .scan_loop

.copy_bcmt:
    push r8
    push r9
    push r10
    call mod_emit_byte
    pop r10
    pop r9
    pop r8
    inc r10
    cmp r10, r9
    jae .cb_d
    movzx eax, byte [r8 + r10]
    cmp al, '*'
    jne .copy_bcmt
    lea rcx, [r10 + 1]
    cmp rcx, r9
    jae .copy_bcmt
    cmp byte [r8 + rcx], '/'
    jne .copy_bcmt
    push r10
    call mod_emit_byte
    mov al, '/'
    call mod_emit_byte
    pop r10
    add r10, 2
.cb_d:
    mov [r15 + MF_POS], r10
    jmp .scan_loop

.scan_done:
    lea rdi, [rel s_mod_ftr]
    mov esi, s_mod_ftr_len
    call mod_emit_bytes

    ; Bind __mod_cur_exp to this module's exports HOBJ
    mov eax, [r15 + MF_EXP_ID]
    mov dword [r15 + MF_VAL_TMP + VAL_TYPE], JVT_HOBJ
    mov dword [r15 + MF_VAL_TMP + VAL_EXTRA], 0
    mov [r15 + MF_VAL_TMP + VAL_DATA], rax
    mov qword [r15 + MF_VAL_TMP + VAL_LEN], 0
    mov rdi, [r15 + MF_VM]
    lea rsi, [rel s_mod_cur_exp]
    mov edx, 13
    lea rcx, [r15 + MF_VAL_TMP]
    call vm_set_var

    ; Execute transpiled module in VM!
    mov rdi, [r15 + MF_DOC]
    mov rsi, [r15 + MF_OUT_BUF]
    mov rdx, [r15 + MF_OUT_POS]
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call js_eval

    ; Free transpiled buffer
    mov rdi, [r15 + MF_OUT_BUF]
    mov rsi, MOD_OUT_CAP
    call mem_free_pages

    mov eax, [r15 + MF_EXP_ID]
.ret_id:
    add rsp, MF_FRAME_SIZE
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.fail:
    mov rdi, [r15 + MF_OUT_BUF]
    test rdi, rdi
    jz .fail_ret
    mov rsi, MOD_OUT_CAP
    call mem_free_pages
.fail_ret:
    mov rax, -1
    add rsp, MF_FRAME_SIZE
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
