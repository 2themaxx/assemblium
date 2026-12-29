; src/js/jit.asm - Pure x86-64 W^X Baseline JavaScript JIT Compiler
; Zero C, zero libc, zero external libraries.
;
; Strict W^X enforcement:
;   1. Allocate 4096-byte page with PROT_READ | PROT_WRITE (PROT_RW)
;   2. Emit raw x86-64 machine code directly into RW buffer
;   3. Flip permissions via sys_mprotect to PROT_READ | PROT_EXEC (PROT_RX)
;   4. NEVER map any page PROT_READ | PROT_WRITE | PROT_EXEC!

%include "syscall.inc"
%include "abi.inc"

extern sys_mmap, sys_mprotect, sys_munmap, sys_now_us
extern mem_copy, mem_zero
extern str_len, str_eq, dec_to_i64, hex_to_u64
extern js_vm_init, js_vm_free, js_eval, js_vm_get_fn_info
extern g_js_jit_enabled

; ============================================================================
; Constants & Struct Layouts
; ============================================================================
%ifdef AARCH64
; Fixed-width instructions need more room, and arm64 kernels may use 16 KB pages.
%define JIT_PAGE_SIZE   16384
%define JIT_CODE_LIMIT  16256
%define A64_EMIT        emit_bytes
%else
%define JIT_PAGE_SIZE   4096
%define JIT_CODE_LIMIT  4032
%endif

; JIT cache entry (80 bytes, 64 slots in .bss)
%define JCACHE_VM           0       ; qword: vm_ptr (0 = free)
%define JCACHE_FN_IDX       8       ; dword
%define JCACHE_STATE        12      ; dword: 0=empty, 1=compiled, 2=ineligible
%define JCACHE_CODE         16      ; qword: RX page ptr
%define JCACHE_CODE_SIZE    24      ; dword: exact emitted byte count
%define JCACHE_NAME_LEN     28      ; dword
%define JCACHE_CALL_COUNT   32      ; qword
%define JCACHE_LAST_US      40      ; qword
%define JCACHE_NAME         48      ; 32 bytes (NUL-terminated)
%define JCACHE_SIZE         80
%define JCACHE_CAP          64

; External WASM JIT registry entry (72 bytes, 16 slots in .bss)
%define WJIT_ACTIVE          0       ; dword: 0=free, 1=active
%define WJIT_CODE_SIZE       4       ; dword: emitted byte count
%define WJIT_CODE            8       ; qword: RX code ptr
%define WJIT_CALL_COUNT_PTR  16      ; qword: optional live call counter ptr
%define WJIT_LAST_US_PTR     24      ; qword: optional live last_us ptr
%define WJIT_NAME_LEN        32      ; dword
%define WJIT_NAME            36      ; 32 bytes (NUL-terminated)
%define WJIT_SIZE            72
%define WJIT_CAP             16

; FnInfo struct filled by js_vm_get_fn_info (40 bytes)
%define FINFO_NAME_PTR  0
%define FINFO_NAME_LEN  8
%define FINFO_PARAM_CNT 12
%define FINFO_BODY_PTR  16
%define FINFO_BODY_LEN  24
%define FINFO_PARAMS    32
%define FINFO_SIZE      40

; JitCtx struct (stack-allocated during compilation, 1440 bytes)
%define JCTX_CODE       0       ; qword
%define JCTX_LEN        8       ; dword
%define JCTX_ERR        12      ; dword
%define JCTX_SRC        16      ; qword
%define JCTX_SRC_LEN    24      ; qword
%define JCTX_POS        32      ; qword
%define JCTX_TOK        40      ; dword
%define JCTX_LOC_CNT    44      ; dword
%define JCTX_TOK_PTR    48      ; qword
%define JCTX_TOK_LEN    56      ; qword
%define JCTX_TOK_INT    64      ; qword
%define JCTX_FN_NAME    72      ; qword
%define JCTX_FN_NLEN    80      ; dword
%define JCTX_FN_PARAMS  84      ; dword
%define JCTX_LAST_SLOT  88      ; dword (-1 if not assignable local)
%define JCTX_BRK_CNT    92      ; dword (number of pending break patches in active loop)
%define JCTX_BRK_ARR    96      ; 16 * 4 = 64 bytes (rel32 patch offsets for break)
%define JCTX_LOCALS     160     ; 32 * 40 = 1280 bytes
%define JLOC_NAME       0       ; 32 bytes
%define JLOC_LEN        32      ; dword
%define JLOC_SIZE       40
%define JLOC_MAX        32
%define JCTX_SIZE       1440

; JIT Lexer Tokens
%define JT_EOF          0
%define JT_INT          1
%define JT_IDENT        2
%define JT_LPAREN       3
%define JT_RPAREN       4
%define JT_LBRACE       5
%define JT_RBRACE       6
%define JT_SEMI         7
%define JT_COMMA        8
%define JT_QMARK        9
%define JT_COLON        10
%define JT_PLUS         11
%define JT_MINUS        12
%define JT_STAR         13
%define JT_SLASH        14
%define JT_PERCENT      15
%define JT_BANG         16
%define JT_ASSIGN       17
%define JT_PLUSEQ       18
%define JT_MINUSEQ      19
%define JT_STAREQ       20
%define JT_SLASHEQ      21
%define JT_PLUSPLUS     22
%define JT_MINUSMINUS   23
%define JT_EQ           24
%define JT_NEQ          25
%define JT_LT           26
%define JT_LE           27
%define JT_GT           28
%define JT_GE           29
%define JT_AND          30
%define JT_OR           31
%define JT_LET          32
%define JT_IF           33
%define JT_ELSE         34
%define JT_WHILE        35
%define JT_FOR          36
%define JT_RETURN       37
%define JT_BREAK        38
%define JT_BITAND       39
%define JT_BITOR        40
%define JT_BITXOR       41
%define JT_BITNOT       42
%define JT_SHL          43
%define JT_SAR          44
%define JT_SHR          45
%define JT_UNSUP        99

section .rodata

; JIT Keywords
jkw_let:        db "let", 0
jkw_var:        db "var", 0
jkw_const:      db "const", 0
jkw_if:         db "if", 0
jkw_else:       db "else", 0
jkw_while:      db "while", 0
jkw_for:        db "for", 0
jkw_return:     db "return", 0
jkw_break:      db "break", 0
jkw_true:       db "true", 0
jkw_false:      db "false", 0

; x86-64 machine code templates
; Prologue: push rbp; mov rbp, rsp; sub rsp, 256 (room for 32 qword locals)
mc_prologue:    db 0x55, 0x48, 0x89, 0xE5, 0x48, 0x81, 0xEC, 0x00, 0x01, 0x00, 0x00
%define MC_PROLOGUE_LEN 11

; Implicit return 0: xor eax, eax; leave; ret
mc_ret0:        db 0x31, 0xC0, 0xC9, 0xC3
%define MC_RET0_LEN 4

; mov rcx, rax; pop rax  (sets rax=LHS, rcx=RHS after eval LHS; push rax; eval RHS)
mc_pop_lhs:     db 0x48, 0x89, 0xC1, 0x58
%define MC_POP_LHS_LEN 4

; Unary !: test rax, rax; sete al; movzx eax, al
mc_not_rax:     db 0x48, 0x85, 0xC0, 0x0F, 0x94, 0xC0, 0x0F, 0xB6, 0xC0
%define MC_NOT_LEN 9

; Safe signed divide (rax / rcx, 0 if rcx == 0):
;   test rcx, rcx; jnz +4; xor eax, eax; jmp +5; cqo; idiv rcx
mc_div_safe:    db 0x48, 0x85, 0xC9, 0x75, 0x04, 0x31, 0xC0, 0xEB, 0x05, 0x48, 0x99, 0x48, 0xF7, 0xF9
%define MC_DIV_LEN 14

; Safe signed modulo (rax % rcx, 0 if rcx == 0):
;   test rcx, rcx; jnz +4; xor eax, eax; jmp +8; cqo; idiv rcx; mov rax, rdx
mc_mod_safe:    db 0x48, 0x85, 0xC9, 0x75, 0x04, 0x31, 0xC0, 0xEB, 0x08, 0x48, 0x99, 0x48, 0xF7, 0xF9, 0x48, 0x89, 0xD0
%define MC_MOD_LEN 17

; Param store REX & ModRM bytes for [rbp + disp8]:
; rdi(48 7D), rsi(48 75), rdx(48 55), rcx(48 4D), r8(4C 45), r9(4C 4D)
%ifdef AARCH64
; Inverted arm64 condition for each x86 condition code (cset encodes the inverse)
cset_inv:       db 7, 6, 2, 3, 1, 0, 8, 9, 5, 4, 0, 0, 10, 11, 12, 13
%endif
param_rex:      db 0x48, 0x48, 0x48, 0x48, 0x4C, 0x4C
param_modrm:    db 0x7D, 0x75, 0x55, 0x4D, 0x45, 0x4D
; Pop arg register opcodes in reverse order:
; arg0=rdi(5F), arg1=rsi(5E), arg2=rdx(5A), arg3=rcx(59), arg4=r8(41 58), arg5=r9(41 59)
arg_pop_op:     db 0x5F, 0x5E, 0x5A, 0x59, 0x58, 0x59

; Live benchmark JS scripts (exercises BOTH tight arithmetic loop AND recursion!)
bench_defs_js:
    db "function fib(n){if(n<=1)return n;return fib(n-1)+fib(n-2);}"
    db "function bench(n){let s=0;for(let i=1;i<=n;i++){s+=(i*7)%101;}return s;}"
bench_defs_len equ $ - bench_defs_js

bench_call_js:
    db "bench(20000)+fib(18)"
bench_call_len equ $ - bench_call_js

section .bss
align 16
jit_cache:      resb JCACHE_CAP * JCACHE_SIZE
align 16
wasm_jit_cache: resb WJIT_CAP * WJIT_SIZE

section .text

global js_jit_compile_fn, js_jit_call_fn, js_jit_bench, js_jit_free
global js_jit_get_count, js_jit_get_entry
global js_jit_register_wasm, js_jit_reset_wasm, js_jit_get_page_stats

; ============================================================================
; Cache Helpers
; ============================================================================

; jit_cache_find(rdi=vm_ptr, esi=fn_idx) -> rax = entry_ptr or 0
jit_cache_find:
    lea rax, [rel jit_cache]
    xor ecx, ecx
.loop:
    cmp ecx, JCACHE_CAP
    jae .miss
    cmp [rax + JCACHE_VM], rdi
    jne .next
    cmp [rax + JCACHE_FN_IDX], esi
    je .hit
.next:
    add rax, JCACHE_SIZE
    inc ecx
    jmp .loop
.hit:
    ret
.miss:
    xor eax, eax
    ret

; jit_cache_alloc(rdi=vm_ptr, esi=fn_idx) -> rax = entry_ptr or 0
jit_cache_alloc:
    call jit_cache_find
    test rax, rax
    jnz .found
    mov r8, rdi
    mov r9d, esi
    lea rax, [rel jit_cache]
    xor ecx, ecx
.loop:
    cmp ecx, JCACHE_CAP
    jae .full
    cmp qword [rax + JCACHE_VM], 0
    je .claim
    add rax, JCACHE_SIZE
    inc ecx
    jmp .loop
.claim:
    push rax
    push r8
    push r9
    mov rdi, rax
    mov esi, JCACHE_SIZE
    call mem_zero
    pop r9
    pop r8
    pop rax
    mov [rax + JCACHE_VM], r8
    mov [rax + JCACHE_FN_IDX], r9d
.found:
    ret
.full:
    xor eax, eax
    ret

; ============================================================================
; js_jit_get_count() -> rax = number of live compiled JIT entries (JS + WASM)
; ============================================================================
js_jit_get_count:
    lea rcx, [rel jit_cache]
    xor eax, eax
    xor edx, edx
.loop:
    cmp edx, JCACHE_CAP
    jae .wasm_init
    cmp qword [rcx + JCACHE_VM], 0
    je .next
    cmp dword [rcx + JCACHE_STATE], 1
    jne .next
    inc eax
.next:
    add rcx, JCACHE_SIZE
    inc edx
    jmp .loop
.wasm_init:
    lea rcx, [rel wasm_jit_cache]
    xor edx, edx
.wasm_loop:
    cmp edx, WJIT_CAP
    jae .done
    cmp dword [rcx + WJIT_ACTIVE], 0
    je .wasm_next
    inc eax
.wasm_next:
    add rcx, WJIT_SIZE
    inc edx
    jmp .wasm_loop
.done:
    ret

; ============================================================================
; js_jit_get_entry(rdi=idx, rsi=out_jitinfo_ptr) -> rax = 0 ok, -1 out of range
; Transparently serves both JS JIT (JITKIND_JS=0) and WASM JIT (JITKIND_WASM=1).
; ============================================================================
js_jit_get_entry:
    test rsi, rsi
    jz .oob
    lea rcx, [rel jit_cache]
    xor eax, eax                ; matched count
    xor edx, edx                ; slot index
.loop:
    cmp edx, JCACHE_CAP
    jae .wasm_scan
    cmp qword [rcx + JCACHE_VM], 0
    je .next
    cmp dword [rcx + JCACHE_STATE], 1
    jne .next
    cmp rax, rdi
    je .found_js
    inc eax
.next:
    add rcx, JCACHE_SIZE
    inc edx
    jmp .loop
.found_js:
    lea rax, [rcx + JCACHE_NAME]
    mov [rsi + JITINFO_NAME_PTR], rax
    mov eax, [rcx + JCACHE_NAME_LEN]
    mov [rsi + JITINFO_NAME_LEN], eax
    mov eax, [rcx + JCACHE_CODE_SIZE]
    mov [rsi + JITINFO_CODE_SIZE], eax
    mov rax, [rcx + JCACHE_CODE]
    mov [rsi + JITINFO_CODE_PTR], rax
    mov rax, [rcx + JCACHE_CALL_COUNT]
    mov [rsi + JITINFO_CALL_COUNT], rax
    mov rax, [rcx + JCACHE_LAST_US]
    mov [rsi + JITINFO_LAST_US], rax
    mov dword [rsi + JITINFO_PROT_FLAGS], PROT_RX
    mov dword [rsi + JITINFO_KIND], JITKIND_JS
    mov qword [rsi + JITINFO_INTERP_US], 0
    xor eax, eax
    ret
.wasm_scan:
    lea rcx, [rel wasm_jit_cache]
    xor edx, edx
.wasm_loop:
    cmp edx, WJIT_CAP
    jae .oob
    cmp dword [rcx + WJIT_ACTIVE], 0
    je .wasm_next
    cmp rax, rdi
    je .found_wasm
    inc eax
.wasm_next:
    add rcx, WJIT_SIZE
    inc edx
    jmp .wasm_loop
.found_wasm:
    lea rax, [rcx + WJIT_NAME]
    mov [rsi + JITINFO_NAME_PTR], rax
    mov eax, [rcx + WJIT_NAME_LEN]
    mov [rsi + JITINFO_NAME_LEN], eax
    mov eax, [rcx + WJIT_CODE_SIZE]
    mov [rsi + JITINFO_CODE_SIZE], eax
    mov rax, [rcx + WJIT_CODE]
    mov [rsi + JITINFO_CODE_PTR], rax
    xor eax, eax
    mov r8, [rcx + WJIT_CALL_COUNT_PTR]
    test r8, r8
    jz .w_cc_ok
    mov rax, [r8]
.w_cc_ok:
    mov [rsi + JITINFO_CALL_COUNT], rax
    xor eax, eax
    mov r8, [rcx + WJIT_LAST_US_PTR]
    test r8, r8
    jz .w_us_ok
    mov rax, [r8]
.w_us_ok:
    mov [rsi + JITINFO_LAST_US], rax
    mov dword [rsi + JITINFO_PROT_FLAGS], PROT_RX
    mov dword [rsi + JITINFO_KIND], JITKIND_WASM
    mov qword [rsi + JITINFO_INTERP_US], 0
    xor eax, eax
    ret
.oob:
    mov rax, -1
    ret

; ============================================================================
; js_jit_register_wasm(rdi=name_ptr, esi=name_len, rdx=code_ptr, ecx=code_size,
;                      r8=call_count_ptr, r9=last_us_ptr) -> eax=entry_idx (-1 if full)
; Registers a compiled WebAssembly W^X JIT function into the shared inspector table.
; ============================================================================
js_jit_register_wasm:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi                ; name_ptr
    mov r13d, esi               ; name_len
    mov r14, rdx                ; code_ptr
    mov r15d, ecx               ; code_size
    push r8                     ; [rsp + 8] = call_count_ptr
    push r9                     ; [rsp]     = last_us_ptr

    lea rbx, [rel wasm_jit_cache]
    xor ecx, ecx
.find_free:
    cmp ecx, WJIT_CAP
    jae .full
    cmp dword [rbx + WJIT_ACTIVE], 0
    je .claim
    add rbx, WJIT_SIZE
    inc ecx
    jmp .find_free

.claim:
    push rcx
    sub rsp, 8
    mov rdi, rbx
    mov esi, WJIT_SIZE
    call mem_zero
    add rsp, 8
    pop rcx

    mov dword [rbx + WJIT_ACTIVE], 1
    mov [rbx + WJIT_CODE], r14
    mov [rbx + WJIT_CODE_SIZE], r15d
    mov rax, [rsp + 8]
    mov [rbx + WJIT_CALL_COUNT_PTR], rax
    mov rax, [rsp]
    mov [rbx + WJIT_LAST_US_PTR], rax

    test r12, r12
    jz .no_name
    test r13d, r13d
    jle .no_name
    cmp r13d, 31
    jbe .nlen_ok
    mov r13d, 31
.nlen_ok:
    mov [rbx + WJIT_NAME_LEN], r13d
    push rcx
    sub rsp, 8
    lea rdi, [rbx + WJIT_NAME]
    mov rsi, r12
    mov edx, r13d
    call mem_copy
    add rsp, 8
    pop rcx
    mov byte [rbx + WJIT_NAME + r13], 0
    jmp .calc_idx

.no_name:
    mov dword [rbx + WJIT_NAME_LEN], 0
    mov byte [rbx + WJIT_NAME], 0

.calc_idx:
    mov r8d, ecx                ; claimed WASM slot index
    lea rdx, [rel jit_cache]
    xor eax, eax
    xor r9d, r9d
.cnt_js:
    cmp r9d, JCACHE_CAP
    jae .cnt_w_init
    cmp qword [rdx + JCACHE_VM], 0
    je .cnt_js_n
    cmp dword [rdx + JCACHE_STATE], 1
    jne .cnt_js_n
    inc eax
.cnt_js_n:
    add rdx, JCACHE_SIZE
    inc r9d
    jmp .cnt_js
.cnt_w_init:
    lea rdx, [rel wasm_jit_cache]
    xor r9d, r9d
.cnt_w:
    cmp r9d, r8d
    jae .done
    cmp dword [rdx + WJIT_ACTIVE], 0
    je .cnt_w_n
    inc eax
.cnt_w_n:
    add rdx, WJIT_SIZE
    inc r9d
    jmp .cnt_w

.full:
    mov eax, -1
.done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; js_jit_reset_wasm()
; Clears all registered WASM JIT entries (called on new page navigation).
; ============================================================================
js_jit_reset_wasm:
    sub rsp, 8
    lea rdi, [rel wasm_jit_cache]
    mov esi, WJIT_CAP * WJIT_SIZE
    call mem_zero
    add rsp, 8
    ret

; ============================================================================
; js_jit_get_page_stats(rdi=rx_pages_out, rsi=total_bytes_out) -> rax = rx_pages
; Returns active PROT_READ|PROT_EXEC W^X JIT pages and total emitted code bytes
; across both JS JIT and WASM JIT.
; ============================================================================
js_jit_get_page_stats:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi                ; rx_pages_out
    mov r13, rsi                ; total_bytes_out
    xor r14, r14                ; rx_pages
    xor r15, r15                ; total_bytes

    ; 1. Active JS JIT entries (each owns 1 4KB PROT_RX page)
    lea rcx, [rel jit_cache]
    xor edx, edx
.js_loop:
    cmp edx, JCACHE_CAP
    jae .wasm_init
    cmp qword [rcx + JCACHE_VM], 0
    je .js_next
    cmp dword [rcx + JCACHE_STATE], 1
    jne .js_next
    inc r14
    mov eax, [rcx + JCACHE_CODE_SIZE]
    add r15, rax
.js_next:
    add rcx, JCACHE_SIZE
    inc edx
    jmp .js_loop

    ; 2. Active WASM JIT entries (deduplicate shared 4KB RX pages)
.wasm_init:
    lea rbx, [rel wasm_jit_cache]
    xor ecx, ecx
.w_loop:
    cmp ecx, WJIT_CAP
    jae .write_out
    imul rax, rcx, WJIT_SIZE
    lea r8, [rbx + rax]
    cmp dword [r8 + WJIT_ACTIVE], 0
    je .w_next
    mov eax, [r8 + WJIT_CODE_SIZE]
    add r15, rax
    mov r9, [r8 + WJIT_CODE]
    test r9, r9
    jz .w_next
    and r9, ~4095
    xor edx, edx
.w_dup:
    cmp edx, ecx
    jae .w_add_pages
    imul rax, rdx, WJIT_SIZE
    lea r10, [rbx + rax]
    cmp dword [r10 + WJIT_ACTIVE], 0
    je .w_dup_next
    mov r11, [r10 + WJIT_CODE]
    and r11, ~4095
    cmp r11, r9
    je .w_next
.w_dup_next:
    inc edx
    jmp .w_dup
.w_add_pages:
    mov eax, [r8 + WJIT_CODE_SIZE]
    test eax, eax
    jz .w_one_pg
    add eax, 4095
    shr eax, 12
    add r14, rax
    jmp .w_next
.w_one_pg:
    inc r14
.w_next:
    inc ecx
    jmp .w_loop

.write_out:
    test r12, r12
    jz .skip_pg
    mov [r12], r14
.skip_pg:
    test r13, r13
    jz .skip_by
    mov [r13], r15
.skip_by:
    mov rax, r14
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; js_jit_free(rdi=vm_ptr)
; Unmaps all JIT code pages owned by vm_ptr and clears cache slots.
; ============================================================================
js_jit_free:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    test rbx, rbx
    jz .done
    lea r12, [rel jit_cache]
    xor r13d, r13d
.loop:
    cmp r13d, JCACHE_CAP
    jae .done
    cmp [r12 + JCACHE_VM], rbx
    jne .next
    mov rdi, [r12 + JCACHE_CODE]
    test rdi, rdi
    jz .clear
    mov rsi, JIT_PAGE_SIZE
    call sys_munmap
.clear:
    mov rdi, r12
    mov esi, JCACHE_SIZE
    call mem_zero
.next:
    add r12, JCACHE_SIZE
    inc r13d
    jmp .loop
.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Code Emission Helpers (assume rbx = JitCtx*)
; ============================================================================
emit1:
    mov ecx, [rbx + JCTX_LEN]
    cmp ecx, JIT_CODE_LIMIT
    jae .err
    mov rdx, [rbx + JCTX_CODE]
    mov [rdx + rcx], al
    inc ecx
    mov [rbx + JCTX_LEN], ecx
    ret
.err:
    mov dword [rbx + JCTX_ERR], 1
    ret

emit4:
    mov ecx, [rbx + JCTX_LEN]
    cmp ecx, JIT_CODE_LIMIT
    jae .err
    mov rdx, [rbx + JCTX_CODE]
    mov [rdx + rcx], eax
    add ecx, 4
    mov [rbx + JCTX_LEN], ecx
    ret
.err:
    mov dword [rbx + JCTX_ERR], 1
    ret

emit8:
    mov ecx, [rbx + JCTX_LEN]
    cmp ecx, JIT_CODE_LIMIT
    jae .err
    mov rdx, [rbx + JCTX_CODE]
    mov [rdx + rcx], rax
    add ecx, 8
    mov [rbx + JCTX_LEN], ecx
    ret
.err:
    mov dword [rbx + JCTX_ERR], 1
    ret

; emit_bytes(rsi=src, ecx=count)
emit_bytes:
    mov edx, [rbx + JCTX_LEN]
    lea eax, [edx + ecx]
    cmp eax, JIT_CODE_LIMIT
    jae .err
    mov rdi, [rbx + JCTX_CODE]
    add rdi, rdx
    mov [rbx + JCTX_LEN], eax
    ; small copy loop
.cp:
    test ecx, ecx
    jz .done
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec ecx
    jmp .cp
.done:
    ret
.err:
    mov dword [rbx + JCTX_ERR], 1
    ret

; emit_imm64(rax=int64) -> emits mov eax, imm32 / mov rax, sign_ext(imm32) / movabs rax, imm64
%ifdef AARCH64
; movz/movn x8 for the low half-word, then a movk for each half-word that differs
emit_imm64:
    push r12
    push r13
    mov r12, rax
    mov eax, 0xD2800008         ; movz x8, #imm16
    movzx ecx, r12w
    xor r13d, r13d              ; r13 = value of the half-words not written
    test r12, r12
    jns .first
    mov eax, 0x92800008         ; movn x8, #imm16
    xor ecx, 0xFFFF
    mov r13d, 0xFFFF
.first:
    shl ecx, 5
    or eax, ecx
    call emit4
    shr r12, 16
    movzx eax, r12w
    cmp eax, r13d
    je .h2
    shl eax, 5
    or eax, 0xF2A00008          ; movk x8, #imm16, lsl #16
    call emit4
.h2:
    shr r12, 16
    movzx eax, r12w
    cmp eax, r13d
    je .h3
    shl eax, 5
    or eax, 0xF2C00008          ; movk x8, #imm16, lsl #32
    call emit4
.h3:
    shr r12, 16
    movzx eax, r12w
    cmp eax, r13d
    je .done
    shl eax, 5
    or eax, 0xF2E00008          ; movk x8, #imm16, lsl #48
    call emit4
.done:
    pop r13
    pop r12
    ret
%else
emit_imm64:
    push r12
    mov r12, rax
    mov rcx, 0x7FFFFFFF
    cmp r12, rcx
    ja .chk_s32
    ; Unsigned 0..2^31-1: B8 imm32
    mov al, 0xB8
    call emit1
    mov eax, r12d
    call emit4
    pop r12
    ret
.chk_s32:
    movsxd rcx, r12d
    cmp r12, rcx
    jne .full64
    ; Signed 32-bit: 48 C7 C0 imm32
    mov al, 0x48
    call emit1
    mov al, 0xC7
    call emit1
    mov al, 0xC0
    call emit1
    mov eax, r12d
    call emit4
    pop r12
    ret
.full64:
    ; Full 64-bit: 48 B8 imm64
    mov al, 0x48
    call emit1
    mov al, 0xB8
    call emit1
    mov rax, r12
    call emit8
    pop r12
    ret
%endif

; emit_load_slot(eax=slot 0..31) -> 48 8B 45 disp8 (0..15) or 48 8B 85 disp32 (16..31)
%ifdef AARCH64
; ldur x8, [x20, #-8*(slot+1)]
emit_load_slot:
    inc eax
    neg eax
    shl eax, 3
    and eax, 0x1FF
    shl eax, 12
    or eax, 0xF8400288
    jmp emit4
%else
emit_load_slot:
    push r12
    inc eax
    imul eax, -8
    mov r12d, eax
    mov al, 0x48
    call emit1
    mov al, 0x8B
    call emit1
    cmp r12d, -128
    jl .d32
    mov al, 0x45
    call emit1
    mov al, r12b
    call emit1
    pop r12
    ret
.d32:
    mov al, 0x85
    call emit1
    mov eax, r12d
    call emit4
    pop r12
    ret
%endif

; emit_store_slot(eax=slot 0..31) -> 48 89 45 disp8 (0..15) or 48 89 85 disp32 (16..31)
%ifdef AARCH64
; stur x8, [x20, #-8*(slot+1)]
emit_store_slot:
    inc eax
    neg eax
    shl eax, 3
    and eax, 0x1FF
    shl eax, 12
    or eax, 0xF8000288
    jmp emit4
%else
emit_store_slot:
    push r12
    inc eax
    imul eax, -8
    mov r12d, eax
    mov al, 0x48
    call emit1
    mov al, 0x89
    call emit1
    cmp r12d, -128
    jl .d32
    mov al, 0x45
    call emit1
    mov al, r12b
    call emit1
    pop r12
    ret
.d32:
    mov al, 0x85
    call emit1
    mov eax, r12d
    call emit4
    pop r12
    ret
%endif

; emit_jz_ph() -> eax = rel32 patch offset (test rax, rax; jz rel32)
%ifdef AARCH64
; cbz x8, 0, patched later; returns the offset of the instruction
emit_jz_ph:
    push qword [rbx + JCTX_LEN]
    mov eax, 0xB4000008
    call emit4
    pop rax
    mov eax, eax
    ret
%else
emit_jz_ph:
    mov al, 0x48
    call emit1
    mov al, 0x85
    call emit1
    mov al, 0xC0
    call emit1
    mov al, 0x0F
    call emit1
    mov al, 0x84
    call emit1
    mov eax, [rbx + JCTX_LEN]
    push rax
    xor eax, eax
    call emit4
    pop rax
    ret
%endif

; emit_jnz_ph() -> eax = rel32 patch offset (test rax, rax; jnz rel32)
%ifdef AARCH64
; cbnz x8, 0, patched later; returns the offset of the instruction
emit_jnz_ph:
    push qword [rbx + JCTX_LEN]
    mov eax, 0xB5000008
    call emit4
    pop rax
    mov eax, eax
    ret
%else
emit_jnz_ph:
    mov al, 0x48
    call emit1
    mov al, 0x85
    call emit1
    mov al, 0xC0
    call emit1
    mov al, 0x0F
    call emit1
    mov al, 0x85
    call emit1
    mov eax, [rbx + JCTX_LEN]
    push rax
    xor eax, eax
    call emit4
    pop rax
    ret
%endif

; emit_jmp_ph() -> eax = rel32 patch offset (jmp rel32)
%ifdef AARCH64
; b 0, patched later; returns the offset of the instruction
emit_jmp_ph:
    push qword [rbx + JCTX_LEN]
    mov eax, 0x14000000
    call emit4
    pop rax
    mov eax, eax
    ret
%else
emit_jmp_ph:
    mov al, 0xE9
    call emit1
    mov eax, [rbx + JCTX_LEN]
    push rax
    xor eax, eax
    call emit4
    pop rax
    ret
%endif

; emit_jmp_to(eax=target_offset) -> jmp rel32
%ifdef AARCH64
; b target
emit_jmp_to:
    sub eax, [rbx + JCTX_LEN]
    sar eax, 2
    and eax, 0x03FFFFFF
    or eax, 0x14000000
    jmp emit4
%else
emit_jmp_to:
    push r12
    mov r12d, eax
    mov al, 0xE9
    call emit1
    mov eax, r12d
    mov ecx, [rbx + JCTX_LEN]
    add ecx, 4
    sub eax, ecx
    call emit4
    pop r12
    ret
%endif

; patch_rel32(eax=patch_off, edx=target_off)
%ifdef AARCH64
; Fill in the distance of the b (imm26) or cbz/cbnz (imm19) at patch_off
patch_rel32:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    sub edx, eax
    sar edx, 2
    mov r8, [rbx + JCTX_CODE]
    mov ecx, [r8 + rax]
    cmp ecx, 0x14000000
    jne .cond
    and edx, 0x03FFFFFF
    or ecx, edx
    mov [r8 + rax], ecx
    ret
.cond:
    and edx, 0x7FFFF
    shl edx, 5
    or ecx, edx
    mov [r8 + rax], ecx
.done:
    ret

; emit_setcc(al = x86 setcc opcode byte) -> cmp x8, x3; cset x8, <condition>
emit_setcc:
    push rax
    A64 "cmp x8, x3"
    pop rax
    lea rcx, [rel cset_inv]
    and eax, 15
    movzx eax, byte [rcx + rax]
    shl eax, 12
    or eax, 0x9A9F07E8
    jmp emit4
%else
patch_rel32:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    lea ecx, [eax + 4]
    sub edx, ecx
    mov r8, [rbx + JCTX_CODE]
    mov [r8 + rax], edx
.done:
    ret
%endif

; ============================================================================
; Local Variable Table Helpers (rbx = JitCtx*)
; ============================================================================

; jit_find_local(rsi=name, rdx=len) -> eax = slot (0..15) or -1
jit_find_local:
    push r12
    push r13
    push r14
    mov r12, rsi
    mov r13, rdx
    xor r14d, r14d
.loop:
    cmp r14d, [rbx + JCTX_LOC_CNT]
    jae .miss
    imul rax, r14, JLOC_SIZE
    lea rcx, [rbx + JCTX_LOCALS + rax]
    cmp [rcx + JLOC_LEN], r13d
    jne .next
    lea rdi, [rcx + JLOC_NAME]
    mov rsi, r13
    mov rdx, r12
    mov rcx, r13
    call str_eq
    test eax, eax
    jnz .hit
.next:
    inc r14d
    jmp .loop
.hit:
    mov eax, r14d
    pop r14
    pop r13
    pop r12
    ret
.miss:
    mov eax, -1
    pop r14
    pop r13
    pop r12
    ret

; jit_add_local(rsi=name, rdx=len) -> eax = slot (0..15) or -1 (sets JCTX_ERR)
jit_add_local:
    push r12
    push r13
    mov r12, rsi
    mov r13, rdx
    call jit_find_local
    test eax, eax
    jns .done
    mov eax, [rbx + JCTX_LOC_CNT]
    cmp eax, JLOC_MAX
    jae .full
    cmp r13, 31
    ja .full
    inc dword [rbx + JCTX_LOC_CNT]
    push rax
    imul rcx, rax, JLOC_SIZE
    lea rdi, [rbx + JCTX_LOCALS + rcx]
    mov [rdi + JLOC_LEN], r13d
    mov rsi, r12
    mov rdx, r13
    push rdi
    call mem_copy
    pop rdi
    mov byte [rdi + r13], 0
    pop rax
.done:
    pop r13
    pop r12
    ret
.full:
    mov dword [rbx + JCTX_ERR], 1
    mov eax, -1
    pop r13
    pop r12
    ret

; ============================================================================
; Self-Contained JIT Lexer (rbx = JitCtx*)
; ============================================================================
jit_is_id_start:
    cmp al, '_'
    je .y
    cmp al, '$'
    je .y
    movzx ecx, al
    or ecx, 32
    cmp cl, 'a'
    jb .n
    cmp cl, 'z'
    ja .n
.y:
    mov eax, 1
    ret
.n:
    xor eax, eax
    ret

jit_is_id_char:
    cmp al, '0'
    jb jit_is_id_start
    cmp al, '9'
    jbe .y
    jmp jit_is_id_start
.y:
    mov eax, 1
    ret

jit_lex:
    push r12
    push r13
    push r14
    push r15
    mov r12, [rbx + JCTX_SRC]
    mov r13, [rbx + JCTX_SRC_LEN]
    mov r14, [rbx + JCTX_POS]

.skip:
    cmp r14, r13
    jae .eof
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .s_inc
    cmp al, '/'
    jne .tok
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .tok
    movzx edx, byte [r12 + rcx]
    cmp dl, '/'
    je .lcmt
    cmp dl, '*'
    je .bcmt
    jmp .tok
.s_inc:
    inc r14
    jmp .skip
.lcmt:
    add r14, 2
.lc_l:
    cmp r14, r13
    jae .eof
    cmp byte [r12 + r14], 10
    je .s_inc
    inc r14
    jmp .lc_l
.bcmt:
    add r14, 2
.bc_l:
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .eof
    cmp byte [r12 + r14], '*'
    jne .bc_i
    cmp byte [r12 + rcx], '/'
    jne .bc_i
    add r14, 2
    jmp .skip
.bc_i:
    inc r14
    jmp .bc_l

.eof:
    mov [rbx + JCTX_POS], r14
    mov dword [rbx + JCTX_TOK], JT_EOF
    jmp .ret

.tok:
    lea rax, [r12 + r14]
    mov [rbx + JCTX_TOK_PTR], rax
    mov qword [rbx + JCTX_TOK_LEN], 1
    movzx eax, byte [r12 + r14]

    cmp al, '0'
    jb .chk_id
    cmp al, '9'
    jbe .num

.chk_id:
    call jit_is_id_start
    test eax, eax
    jnz .ident

    movzx eax, byte [r12 + r14]
    inc r14
    cmp al, '('
    je .t_lp
    cmp al, ')'
    je .t_rp
    cmp al, '{'
    je .t_lb
    cmp al, '}'
    je .t_rb
    cmp al, ';'
    je .t_semi
    cmp al, ','
    je .t_comma
    cmp al, '?'
    je .t_qmark
    cmp al, ':'
    je .t_colon
    cmp al, '%'
    je .t_pct
    cmp al, '+'
    je .t_plus
    cmp al, '-'
    je .t_minus
    cmp al, '*'
    je .t_star
    cmp al, '/'
    je .t_slash
    cmp al, '!'
    je .t_bang
    cmp al, '='
    je .t_eq
    cmp al, '<'
    je .t_lt
    cmp al, '>'
    je .t_gt
    cmp al, '&'
    je .t_amp
    cmp al, '|'
    je .t_pipe
    cmp al, '^'
    je .t_xor
    cmp al, '~'
    je .t_not
    ; Unsupported (strings, dots, brackets, etc.)
    mov dword [rbx + JCTX_TOK], JT_UNSUP
    jmp .save

.t_lp:      mov dword [rbx + JCTX_TOK], JT_LPAREN
            jmp .save
.t_rp:      mov dword [rbx + JCTX_TOK], JT_RPAREN
            jmp .save
.t_lb:      mov dword [rbx + JCTX_TOK], JT_LBRACE
            jmp .save
.t_rb:      mov dword [rbx + JCTX_TOK], JT_RBRACE
            jmp .save
.t_semi:    mov dword [rbx + JCTX_TOK], JT_SEMI
            jmp .save
.t_comma:   mov dword [rbx + JCTX_TOK], JT_COMMA
            jmp .save
.t_qmark:   mov dword [rbx + JCTX_TOK], JT_QMARK
            jmp .save
.t_colon:   mov dword [rbx + JCTX_TOK], JT_COLON
            jmp .save
.t_pct:     mov dword [rbx + JCTX_TOK], JT_PERCENT
            jmp .save

.t_plus:
    cmp r14, r13
    jae .tp1
    cmp byte [r12 + r14], '+'
    je .tpp
    cmp byte [r12 + r14], '='
    je .tpe
.tp1:
    mov dword [rbx + JCTX_TOK], JT_PLUS
    jmp .save
.tpp:
    inc r14
    mov dword [rbx + JCTX_TOK], JT_PLUSPLUS
    jmp .save
.tpe:
    inc r14
    mov dword [rbx + JCTX_TOK], JT_PLUSEQ
    jmp .save

.t_minus:
    cmp r14, r13
    jae .tm1
    cmp byte [r12 + r14], '-'
    je .tmm
    cmp byte [r12 + r14], '='
    je .tme
.tm1:
    mov dword [rbx + JCTX_TOK], JT_MINUS
    jmp .save
.tmm:
    inc r14
    mov dword [rbx + JCTX_TOK], JT_MINUSMINUS
    jmp .save
.tme:
    inc r14
    mov dword [rbx + JCTX_TOK], JT_MINUSEQ
    jmp .save

.t_star:
    cmp r14, r13
    jae .ts1
    cmp byte [r12 + r14], '='
    jne .ts1
    inc r14
    mov dword [rbx + JCTX_TOK], JT_STAREQ
    jmp .save
.ts1:
    mov dword [rbx + JCTX_TOK], JT_STAR
    jmp .save

.t_slash:
    cmp r14, r13
    jae .tsl1
    cmp byte [r12 + r14], '='
    jne .tsl1
    inc r14
    mov dword [rbx + JCTX_TOK], JT_SLASHEQ
    jmp .save
.tsl1:
    mov dword [rbx + JCTX_TOK], JT_SLASH
    jmp .save

.t_bang:
    cmp r14, r13
    jae .tb1
    cmp byte [r12 + r14], '='
    jne .tb1
    inc r14
    cmp r14, r13
    jae .tb_ne
    cmp byte [r12 + r14], '='
    jne .tb_ne
    inc r14
.tb_ne:
    mov dword [rbx + JCTX_TOK], JT_NEQ
    jmp .save
.tb1:
    mov dword [rbx + JCTX_TOK], JT_BANG
    jmp .save

.t_eq:
    cmp r14, r13
    jae .te_ass
    cmp byte [r12 + r14], '>'
    je .te_bad
    cmp byte [r12 + r14], '='
    jne .te_ass
    inc r14
    cmp r14, r13
    jae .te_eq
    cmp byte [r12 + r14], '='
    jne .te_eq
    inc r14
.te_eq:
    mov dword [rbx + JCTX_TOK], JT_EQ
    jmp .save
.te_bad:
    inc r14
    mov dword [rbx + JCTX_TOK], JT_UNSUP
    jmp .save
.te_ass:
    mov dword [rbx + JCTX_TOK], JT_ASSIGN
    jmp .save

.t_lt:
    cmp r14, r13
    jae .tlt1
    cmp byte [r12 + r14], '<'
    je .t_shl
    cmp byte [r12 + r14], '='
    jne .tlt1
    inc r14
    mov dword [rbx + JCTX_TOK], JT_LE
    jmp .save
.t_shl:
    inc r14
    mov dword [rbx + JCTX_TOK], JT_SHL
    jmp .save
.tlt1:
    mov dword [rbx + JCTX_TOK], JT_LT
    jmp .save

.t_gt:
    cmp r14, r13
    jae .tgt1
    cmp byte [r12 + r14], '>'
    je .t_shr_chk
    cmp byte [r12 + r14], '='
    jne .tgt1
    inc r14
    mov dword [rbx + JCTX_TOK], JT_GE
    jmp .save
.t_shr_chk:
    inc r14
    cmp r14, r13
    jae .t_sar
    cmp byte [r12 + r14], '>'
    jne .t_sar
    inc r14
    mov dword [rbx + JCTX_TOK], JT_SHR
    jmp .save
.t_sar:
    mov dword [rbx + JCTX_TOK], JT_SAR
    jmp .save
.tgt1:
    mov dword [rbx + JCTX_TOK], JT_GT
    jmp .save

.t_amp:
    cmp r14, r13
    jae .t_band
    cmp byte [r12 + r14], '&'
    jne .t_band
    inc r14
    mov dword [rbx + JCTX_TOK], JT_AND
    jmp .save
.t_band:
    mov dword [rbx + JCTX_TOK], JT_BITAND
    jmp .save

.t_pipe:
    cmp r14, r13
    jae .t_bor
    cmp byte [r12 + r14], '|'
    jne .t_bor
    inc r14
    mov dword [rbx + JCTX_TOK], JT_OR
    jmp .save
.t_bor:
    mov dword [rbx + JCTX_TOK], JT_BITOR
    jmp .save

.t_xor:
    mov dword [rbx + JCTX_TOK], JT_BITXOR
    jmp .save

.t_not:
    mov dword [rbx + JCTX_TOK], JT_BITNOT
    jmp .save

.t_unsup:
    mov dword [rbx + JCTX_TOK], JT_UNSUP
    jmp .save

.num:
    mov r15, r14
    cmp byte [r12 + r14], '0'
    jne .dec
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .dec
    movzx eax, byte [r12 + rcx]
    cmp al, 'x'
    je .hex
    cmp al, 'X'
    je .hex
.dec:
    xor rax, rax
.dec_l:
    cmp r14, r13
    jae .num_ok
    movzx ecx, byte [r12 + r14]
    cmp cl, '.'
    je .t_unsup                 ; floats -> fallback to interpreter
    sub ecx, '0'
    cmp ecx, 9
    ja .num_ok
    imul rax, 10
    add rax, rcx
    inc r14
    jmp .dec_l
.hex:
    add r14, 2
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    lea rdx, [rbx + JCTX_TOK_INT]
    call hex_to_u64
    add r14, rax
    mov dword [rbx + JCTX_TOK], JT_INT
    jmp .save
.num_ok:
    mov [rbx + JCTX_TOK_INT], rax
    mov dword [rbx + JCTX_TOK], JT_INT
    jmp .save

.ident:
    mov r15, r14
    inc r14
.id_l:
    cmp r14, r13
    jae .id_end
    movzx eax, byte [r12 + r14]
    call jit_is_id_char
    test eax, eax
    jz .id_end
    inc r14
    jmp .id_l
.id_end:
    mov [rbx + JCTX_POS], r14
    sub r14, r15                ; len
    mov [rbx + JCTX_TOK_LEN], r14
    lea r15, [r12 + r15]        ; ptr
    mov [rbx + JCTX_TOK_PTR], r15

    ; Check keywords
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_let]
    mov ecx, 3
    call str_eq
    test eax, eax
    jnz .k_let
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_var]
    mov ecx, 3
    call str_eq
    test eax, eax
    jnz .k_let
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_const]
    mov ecx, 5
    call str_eq
    test eax, eax
    jnz .k_let
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_if]
    mov ecx, 2
    call str_eq
    test eax, eax
    jnz .k_if
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_else]
    mov ecx, 4
    call str_eq
    test eax, eax
    jnz .k_else
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_while]
    mov ecx, 5
    call str_eq
    test eax, eax
    jnz .k_while
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_for]
    mov ecx, 3
    call str_eq
    test eax, eax
    jnz .k_for
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_return]
    mov ecx, 6
    call str_eq
    test eax, eax
    jnz .k_ret
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_break]
    mov ecx, 5
    call str_eq
    test eax, eax
    jnz .k_brk
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_true]
    mov ecx, 4
    call str_eq
    test eax, eax
    jnz .k_true
    mov rdi, r15
    mov rsi, r14
    lea rdx, [rel jkw_false]
    mov ecx, 5
    call str_eq
    test eax, eax
    jnz .k_false

    mov dword [rbx + JCTX_TOK], JT_IDENT
    jmp .ret

.k_let:     mov dword [rbx + JCTX_TOK], JT_LET
            jmp .ret
.k_if:      mov dword [rbx + JCTX_TOK], JT_IF
            jmp .ret
.k_else:    mov dword [rbx + JCTX_TOK], JT_ELSE
            jmp .ret
.k_while:   mov dword [rbx + JCTX_TOK], JT_WHILE
            jmp .ret
.k_for:     mov dword [rbx + JCTX_TOK], JT_FOR
            jmp .ret
.k_ret:     mov dword [rbx + JCTX_TOK], JT_RETURN
            jmp .ret
.k_brk:     mov dword [rbx + JCTX_TOK], JT_BREAK
            jmp .ret
.k_true:    mov dword [rbx + JCTX_TOK], JT_INT
            mov qword [rbx + JCTX_TOK_INT], 1
            jmp .ret
.k_false:   mov dword [rbx + JCTX_TOK], JT_INT
            mov qword [rbx + JCTX_TOK_INT], 0
            jmp .ret

.save:
    mov [rbx + JCTX_POS], r14
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

jit_expect:
    ; eax = expected token kind
    cmp [rbx + JCTX_TOK], eax
    jne .bad
    call jit_lex
    mov eax, 1
    ret
.bad:
    mov dword [rbx + JCTX_ERR], 1
    xor eax, eax
    ret

; ============================================================================
; Expression Compiler (rbx = JitCtx*, leaves int64 result in native RAX)
; ============================================================================

jit_compile_primary:
    push r12
    push r13
    push r14
    mov dword [rbx + JCTX_LAST_SLOT], -1
    cmp dword [rbx + JCTX_ERR], 0
    jne .done

    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_INT
    je .p_int
    cmp eax, JT_LPAREN
    je .p_paren
    cmp eax, JT_IDENT
    je .p_ident
    mov dword [rbx + JCTX_ERR], 1
    jmp .done

.p_int:
    mov rax, [rbx + JCTX_TOK_INT]
    call emit_imm64
    call jit_lex
    jmp .done

.p_paren:
    call jit_lex
    call jit_compile_expr
    mov eax, JT_RPAREN
    call jit_expect
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .done

.p_ident:
    mov r12, [rbx + JCTX_TOK_PTR]
    mov r13, [rbx + JCTX_TOK_LEN]
    call jit_lex

    ; Check for direct self-recursive call: fn_name(args...)
    cmp dword [rbx + JCTX_TOK], JT_LPAREN
    je .p_self_call

    ; Local / parameter variable load
    mov rsi, r12
    mov rdx, r13
    call jit_find_local
    test eax, eax
    js .p_err                   ; undeclared / global -> fallback to interpreter!
    mov [rbx + JCTX_LAST_SLOT], eax
    call emit_load_slot
    jmp .done

.p_self_call:
    ; Must match current function's own name
    mov ecx, [rbx + JCTX_FN_NLEN]
    test ecx, ecx
    jz .p_err
    cmp rcx, r13
    jne .p_err
    mov rdi, r12
    mov rsi, r13
    mov rdx, [rbx + JCTX_FN_NAME]
    call str_eq
    test eax, eax
    jz .p_err

    call jit_lex                ; consume '('
    xor r14d, r14d              ; argc = 0
.arg_loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    cmp dword [rbx + JCTX_TOK], JT_RPAREN
    je .arg_end
    cmp r14d, 6
    jae .p_err                  ; >6 args -> fallback
    call jit_compile_assign
    ; push rax (50)
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call emit1
%endif
    inc r14d
    cmp dword [rbx + JCTX_TOK], JT_COMMA
    jne .arg_loop
    call jit_lex
    jmp .arg_loop

.arg_end:
    call jit_lex                ; consume ')'
    ; Pad missing arguments up to param_count with 0 (6A 00 = push 0)
.pad_args:
    cmp r14d, [rbx + JCTX_FN_PARAMS]
    jae .pop_args
%ifdef AARCH64
    A64 "str xzr, [x28, #-8]!"
%else
    mov al, 0x6A
    call emit1
    xor al, al
    call emit1
%endif
    inc r14d
    jmp .pad_args

.pop_args:
    ; Pop arguments in reverse order into r9(5), r8(4), rcx(3), rdx(2), rsi(1), rdi(0)
    lea r12, [rel arg_pop_op]
.pop_l:
    test r14d, r14d
    jz .emit_call
    dec r14d
%ifdef AARCH64
    mov eax, 0xF8408780         ; ldr xN, [x28], #8
    or eax, r14d
    call emit4
%else
    cmp r14d, 4
    jb .pop_no_rex
    mov al, 0x41                ; REX.B for r8/r9
    call emit1
.pop_no_rex:
    mov al, [r12 + r14]
    call emit1
%endif
    jmp .pop_l

.emit_call:
    ; Emit direct native self-call: E8 rel32 (target = offset 0)
%ifdef AARCH64
    A64 "adr x30, .+12", "str x30, [x28, #-8]!"
    mov eax, [rbx + JCTX_LEN]
    neg eax
    sar eax, 2
    and eax, 0x03FFFFFF
    or eax, 0x94000000          ; bl start
    call emit4
%else
    mov al, 0xE8
    call emit1
    mov eax, [rbx + JCTX_LEN]
    add eax, 4
    neg eax
    call emit4
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .done

.p_err:
    mov dword [rbx + JCTX_ERR], 1
.done:
    pop r14
    pop r13
    pop r12
    ret

jit_compile_postfix:
    call jit_compile_primary
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_PLUSPLUS
    je .inc
    cmp eax, JT_MINUSMINUS
    je .dec
    ret
.inc:
%ifdef AARCH64
    mov r8d, 0x91000502         ; add x2, x8, #1
%else
    mov r8b, 0x45               ; add qword [rbp+disp8], 1 (ModRM /0)
%endif
    jmp .do_id
.dec:
%ifdef AARCH64
    mov r8d, 0xD1000502         ; sub x2, x8, #1
%else
    mov r8b, 0x6D               ; sub qword [rbp+disp8], 1 (ModRM /5)
%endif
.do_id:
    mov ecx, [rbx + JCTX_LAST_SLOT]
    test ecx, ecx
    js .err
    push r8
    push rcx
    call jit_lex
    pop rcx
    pop r8
%ifdef AARCH64
    ; Old value stays in x8; store the new one from x2
    push rcx
    mov eax, r8d
    call emit4
    pop rax
    inc eax
    neg eax
    shl eax, 3
    and eax, 0x1FF
    shl eax, 12
    or eax, 0xF8000282          ; stur x2, [x20, #-8*(slot+1)]
    call emit4
%else
    ; Old value is already in rax; update [rbp+disp] in place!
    inc ecx
    imul ecx, -8
    push rcx
    push r8
    mov al, 0x48
    call emit1
    mov al, 0x83
    call emit1
    pop rax                     ; ModRM (0x45 or 0x6D for disp8)
    pop rcx                     ; disp
    cmp ecx, -128
    jl .id_d32
    push rcx
    call emit1
    pop rax                     ; disp8
    call emit1
    jmp .id_imm
.id_d32:
    add al, 0x40                ; disp8 ModRM (01) -> disp32 ModRM (10): 45->85, 6D->AD
    push rcx
    call emit1
    pop rax
    call emit4
.id_imm:
    mov al, 0x01
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
.done:
    ret
.err:
    mov dword [rbx + JCTX_ERR], 1
    ret

jit_compile_unary:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_MINUS
    je .u_neg
    cmp eax, JT_PLUS
    je .u_plus
    cmp eax, JT_BANG
    je .u_not
    cmp eax, JT_BITNOT
    je .u_bnot
    cmp eax, JT_PLUSPLUS
    je .u_pinc
    cmp eax, JT_MINUSMINUS
    je .u_pdec
    jmp jit_compile_postfix

.u_bnot:
    call jit_lex
    call jit_compile_unary
    ; not rax: 48 F7 D0
%ifdef AARCH64
    A64 "mvn x8, x8"
%else
    mov al, 0x48
    call emit1
    mov al, 0xF7
    call emit1
    mov al, 0xD0
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    ret

.u_neg:
    call jit_lex
    call jit_compile_unary
    ; neg rax: 48 F7 D8
%ifdef AARCH64
    A64 "neg x8, x8"
%else
    mov al, 0x48
    call emit1
    mov al, 0xF7
    call emit1
    mov al, 0xD8
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    ret
.u_plus:
    call jit_lex
    call jit_compile_unary
    mov dword [rbx + JCTX_LAST_SLOT], -1
    ret
.u_not:
    call jit_lex
    call jit_compile_unary
%ifdef AARCH64
    A64 "cmp x8, #0", "cset x8, eq"
%else
    lea rsi, [rel mc_not_rax]
    mov ecx, MC_NOT_LEN
    call emit_bytes
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    ret
.u_pinc:
%ifdef AARCH64
    mov r8d, 0x91000508         ; add x8, x8, #1
%else
    mov r8b, 0xC0               ; add rax, 1 (48 83 C0 01)
%endif
    jmp .u_pid
.u_pdec:
%ifdef AARCH64
    mov r8d, 0xD1000508         ; sub x8, x8, #1
%else
    mov r8b, 0xE8               ; sub rax, 1 (48 83 E8 01)
%endif
.u_pid:
    push r8
    call jit_lex
    call jit_compile_unary
    pop r8
    mov ecx, [rbx + JCTX_LAST_SLOT]
    test ecx, ecx
    js .u_err
%ifdef AARCH64
    push rcx
    mov eax, r8d
    call emit4
    pop rax
%else
    push rcx
    push r8
    mov al, 0x48
    call emit1
    mov al, 0x83
    call emit1
    pop rax
    call emit1
    mov al, 0x01
    call emit1
    pop rax
%endif
    call emit_store_slot
    mov dword [rbx + JCTX_LAST_SLOT], -1
.done:
    ret
.u_err:
    mov dword [rbx + JCTX_ERR], 1
    ret

jit_compile_mul:
    push r12
    call jit_compile_unary
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_STAR
    je .op
    cmp eax, JT_SLASH
    je .op
    cmp eax, JT_PERCENT
    je .op
    jmp .done
.op:
    mov r12d, eax
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50                ; push rax
    call emit1
%endif
    call jit_lex
    call jit_compile_unary
%ifdef AARCH64
    A64 "mov x3, x8", "ldr x8, [x28], #8"
%else
    lea rsi, [rel mc_pop_lhs]   ; mov rcx, rax; pop rax
    mov ecx, MC_POP_LHS_LEN
    call emit_bytes
%endif
    cmp r12d, JT_STAR
    je .do_mul
    cmp r12d, JT_SLASH
    je .do_div
%ifdef AARCH64
    A64 "sdiv x2, x8, x3", "msub x8, x2, x3, x8", "cmp x3, #0", "csel x8, xzr, x8, eq"
%else
    lea rsi, [rel mc_mod_safe]
    mov ecx, MC_MOD_LEN
    call emit_bytes
%endif
    jmp .clr
.do_div:
%ifdef AARCH64
    A64 "sdiv x8, x8, x3"
%else
    lea rsi, [rel mc_div_safe]
    mov ecx, MC_DIV_LEN
    call emit_bytes
%endif
    jmp .clr
.do_mul:
    ; imul rax, rcx: 48 0F AF C1
%ifdef AARCH64
    A64 "mul x8, x8, x3"
%else
    mov al, 0x48
    call emit1
    mov al, 0x0F
    call emit1
    mov al, 0xAF
    call emit1
    mov al, 0xC1
    call emit1
%endif
.clr:
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    pop r12
    ret

jit_compile_add:
    push r12
    call jit_compile_mul
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_PLUS
    je .op
    cmp eax, JT_MINUS
    je .op
    jmp .done
.op:
    mov r12d, eax
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50                ; push rax
    call emit1
%endif
    call jit_lex
    call jit_compile_mul
%ifdef AARCH64
    A64 "mov x3, x8", "ldr x8, [x28], #8"
    mov eax, 0x8B030108         ; add x8, x8, x3
    cmp r12d, JT_PLUS
    je .fin
    mov eax, 0xCB030108         ; sub x8, x8, x3
.fin:
    call emit4
%else
    lea rsi, [rel mc_pop_lhs]   ; mov rcx, rax; pop rax
    mov ecx, MC_POP_LHS_LEN
    call emit_bytes
    mov al, 0x48
    call emit1
    cmp r12d, JT_PLUS
    jne .sub
    mov al, 0x01                ; add rax, rcx (48 01 C8)
    jmp .fin
.sub:
    mov al, 0x29                ; sub rax, rcx (48 29 C8)
.fin:
    call emit1
    mov al, 0xC8
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    pop r12
    ret

jit_compile_shift:
    push r12
    call jit_compile_add
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_SHL
    je .op
    cmp eax, JT_SAR
    je .op
    cmp eax, JT_SHR
    je .op
    jmp .done
.op:
    mov r12d, eax
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50                ; push rax
    call emit1
%endif
    call jit_lex
    call jit_compile_add
%ifdef AARCH64
    A64 "mov x3, x8", "ldr x8, [x28], #8"
%else
    lea rsi, [rel mc_pop_lhs]   ; mov rcx, rax; pop rax
    mov ecx, MC_POP_LHS_LEN
    call emit_bytes
%endif
%ifdef AARCH64
    mov eax, 0x9AC32108         ; lsl x8, x8, x3
    cmp r12d, JT_SHL
    je .emit_end
    mov eax, 0x9AC32908         ; asr x8, x8, x3
    cmp r12d, JT_SAR
    je .emit_end
    mov eax, 0x1AC32508         ; lsr w8, w8, w3
.emit_end:
    call emit4
%else
    cmp r12d, JT_SHR
    je .do_shr
    ; 64-bit shl (48 D3 E0) or sar (48 D3 F8)
    mov al, 0x48
    call emit1
    mov al, 0xD3
    call emit1
    cmp r12d, JT_SHL
    jne .do_sar
    mov al, 0xE0
    jmp .emit_end
.do_sar:
    mov al, 0xF8
    jmp .emit_end
.do_shr:
    ; Unsigned 32-bit shift right: shr eax, cl (D3 E8, zero-extends to rax!)
    mov al, 0xD3
    call emit1
    mov al, 0xE8
.emit_end:
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    pop r12
    ret

jit_compile_rel:
    push r12
    call jit_compile_shift
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_LT
    je .c_lt
    cmp eax, JT_LE
    je .c_le
    cmp eax, JT_GT
    je .c_gt
    cmp eax, JT_GE
    je .c_ge
    jmp .done
.c_lt: mov r12b, 0x9C
       jmp .emit_cmp
.c_le: mov r12b, 0x9E
       jmp .emit_cmp
.c_gt: mov r12b, 0x9F
       jmp .emit_cmp
.c_ge: mov r12b, 0x9D
.emit_cmp:
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call emit1
%endif
    call jit_lex
    call jit_compile_shift
%ifdef AARCH64
    A64 "mov x3, x8", "ldr x8, [x28], #8"
%else
    lea rsi, [rel mc_pop_lhs]
    mov ecx, MC_POP_LHS_LEN
    call emit_bytes
%endif
    ; cmp rax, rcx (48 39 C8); setcc al (0F cc C0); movzx eax, al (0F B6 C0)
%ifdef AARCH64
    mov al, r12b
    call emit_setcc
%else
    mov al, 0x48
    call emit1
    mov al, 0x39
    call emit1
    mov al, 0xC8
    call emit1
    mov al, 0x0F
    call emit1
    mov al, r12b
    call emit1
    mov al, 0xC0
    call emit1
    mov al, 0x0F
    call emit1
    mov al, 0xB6
    call emit1
    mov al, 0xC0
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    pop r12
    ret

jit_compile_eq:
    push r12
    call jit_compile_rel
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_EQ
    je .c_eq
    cmp eax, JT_NEQ
    je .c_ne
    jmp .done
.c_eq: mov r12b, 0x94
       jmp .emit_eq
.c_ne: mov r12b, 0x95
.emit_eq:
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call emit1
%endif
    call jit_lex
    call jit_compile_rel
%ifdef AARCH64
    A64 "mov x3, x8", "ldr x8, [x28], #8"
%else
    lea rsi, [rel mc_pop_lhs]
    mov ecx, MC_POP_LHS_LEN
    call emit_bytes
%endif
%ifdef AARCH64
    mov al, r12b
    call emit_setcc
%else
    mov al, 0x48
    call emit1
    mov al, 0x39
    call emit1
    mov al, 0xC8
    call emit1
    mov al, 0x0F
    call emit1
    mov al, r12b
    call emit1
    mov al, 0xC0
    call emit1
    mov al, 0x0F
    call emit1
    mov al, 0xB6
    call emit1
    mov al, 0xC0
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    pop r12
    ret

jit_compile_bitand:
    call jit_compile_eq
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    cmp dword [rbx + JCTX_TOK], JT_BITAND
    jne .done
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call emit1
%endif
    call jit_lex
    call jit_compile_eq
%ifdef AARCH64
    A64 "mov x3, x8", "ldr x8, [x28], #8", "and x8, x8, x3"
%else
    lea rsi, [rel mc_pop_lhs]
    mov ecx, MC_POP_LHS_LEN
    call emit_bytes
    ; and rax, rcx: 48 21 C8
    mov al, 0x48
    call emit1
    mov al, 0x21
    call emit1
    mov al, 0xC8
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    ret

jit_compile_bitxor:
    call jit_compile_bitand
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    cmp dword [rbx + JCTX_TOK], JT_BITXOR
    jne .done
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call emit1
%endif
    call jit_lex
    call jit_compile_bitand
%ifdef AARCH64
    A64 "mov x3, x8", "ldr x8, [x28], #8", "eor x8, x8, x3"
%else
    lea rsi, [rel mc_pop_lhs]
    mov ecx, MC_POP_LHS_LEN
    call emit_bytes
    ; xor rax, rcx: 48 31 C8
    mov al, 0x48
    call emit1
    mov al, 0x31
    call emit1
    mov al, 0xC8
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    ret

jit_compile_bitor:
    call jit_compile_bitxor
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    cmp dword [rbx + JCTX_TOK], JT_BITOR
    jne .done
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call emit1
%endif
    call jit_lex
    call jit_compile_bitxor
%ifdef AARCH64
    A64 "mov x3, x8", "ldr x8, [x28], #8", "orr x8, x8, x3"
%else
    lea rsi, [rel mc_pop_lhs]
    mov ecx, MC_POP_LHS_LEN
    call emit_bytes
    ; or rax, rcx: 48 09 C8
    mov al, 0x48
    call emit1
    mov al, 0x09
    call emit1
    mov al, 0xC8
    call emit1
%endif
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    ret

jit_compile_and:
    push r12
    call jit_compile_bitor
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    cmp dword [rbx + JCTX_TOK], JT_AND
    jne .done
    call jit_lex
    call emit_jz_ph
    mov r12d, eax               ; short-circuit patch
    call jit_compile_bitor
    mov eax, r12d
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    pop r12
    ret

jit_compile_or:
    push r12
    call jit_compile_and
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    cmp dword [rbx + JCTX_TOK], JT_OR
    jne .done
    call jit_lex
    call emit_jnz_ph
    mov r12d, eax
    call jit_compile_and
    mov eax, r12d
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .loop
.done:
    pop r12
    ret

jit_compile_ternary:
    push r12
    push r13
    call jit_compile_or
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    cmp dword [rbx + JCTX_TOK], JT_QMARK
    jne .done
    call jit_lex
    call emit_jz_ph
    mov r12d, eax               ; else_patch
    call jit_compile_assign
    mov eax, JT_COLON
    call jit_expect
    call emit_jmp_ph
    mov r13d, eax               ; end_patch
    mov eax, r12d
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    call jit_compile_assign
    mov eax, r13d
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    mov dword [rbx + JCTX_LAST_SLOT], -1
.done:
    pop r13
    pop r12
    ret

jit_compile_assign:
    push r12
    push r13
    call jit_compile_ternary
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_ASSIGN
    je .is_ass
    cmp eax, JT_PLUSEQ
    je .is_ass
    cmp eax, JT_MINUSEQ
    je .is_ass
    cmp eax, JT_STAREQ
    je .is_ass
    cmp eax, JT_SLASHEQ
    je .is_ass
    jmp .done

.is_ass:
    mov r12d, eax               ; op
    mov r13d, [rbx + JCTX_LAST_SLOT]
    test r13d, r13d
    js .ass_err
    call jit_lex

    cmp r12d, JT_ASSIGN
    je .plain
    ; Compound op: LHS is in rax -> push rax
%ifdef AARCH64
    A64 "str x8, [x28, #-8]!"
%else
    mov al, 0x50
    call emit1
%endif
    call jit_compile_assign
%ifdef AARCH64
    A64 "mov x3, x8", "ldr x8, [x28], #8"
%else
    lea rsi, [rel mc_pop_lhs]
    mov ecx, MC_POP_LHS_LEN
    call emit_bytes
%endif
    cmp r12d, JT_PLUSEQ
    je .c_add
    cmp r12d, JT_MINUSEQ
    je .c_sub
    cmp r12d, JT_STAREQ
    je .c_mul
%ifdef AARCH64
    A64 "sdiv x8, x8, x3"
%else
    lea rsi, [rel mc_div_safe]
    mov ecx, MC_DIV_LEN
    call emit_bytes
%endif
    jmp .store
.c_add:
%ifdef AARCH64
    A64 "add x8, x8, x3"
%else
    mov al, 0x48
    call emit1
    mov al, 0x01
    call emit1
    mov al, 0xC8
    call emit1
%endif
    jmp .store
.c_sub:
%ifdef AARCH64
    A64 "sub x8, x8, x3"
%else
    mov al, 0x48
    call emit1
    mov al, 0x29
    call emit1
    mov al, 0xC8
    call emit1
%endif
    jmp .store
.c_mul:
%ifdef AARCH64
    A64 "mul x8, x8, x3"
%else
    mov al, 0x48
    call emit1
    mov al, 0x0F
    call emit1
    mov al, 0xAF
    call emit1
    mov al, 0xC1
    call emit1
%endif
    jmp .store

.plain:
    call jit_compile_assign
.store:
    mov eax, r13d
    call emit_store_slot
    mov dword [rbx + JCTX_LAST_SLOT], -1
    jmp .done
.ass_err:
    mov dword [rbx + JCTX_ERR], 1
.done:
    pop r13
    pop r12
    ret

jit_compile_expr:
    jmp jit_compile_assign

; ============================================================================
; Statement Compiler (rbx = JitCtx*)
; ============================================================================
jit_compile_vardecl:
    push r12
    call jit_lex                ; consume let/var/const
.loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    cmp dword [rbx + JCTX_TOK], JT_IDENT
    jne .err
    mov rsi, [rbx + JCTX_TOK_PTR]
    mov rdx, [rbx + JCTX_TOK_LEN]
    call jit_add_local
    test eax, eax
    js .done
    mov r12d, eax               ; slot
    call jit_lex
    cmp dword [rbx + JCTX_TOK], JT_ASSIGN
    jne .init0
    call jit_lex
    call jit_compile_assign
    jmp .st
.init0:
    xor eax, eax
    call emit_imm64
.st:
    mov eax, r12d
    call emit_store_slot
    cmp dword [rbx + JCTX_TOK], JT_COMMA
    jne .opt_semi
    call jit_lex
    jmp .loop
.opt_semi:
    cmp dword [rbx + JCTX_TOK], JT_SEMI
    jne .done
    call jit_lex
    jmp .done
.err:
    mov dword [rbx + JCTX_ERR], 1
.done:
    pop r12
    ret

jit_compile_stmt:
    push r12
    push r13
    push r14
    push r15
    cmp dword [rbx + JCTX_ERR], 0
    jne .done

    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_EOF
    je .done
    cmp eax, JT_SEMI
    je .s_empty
    cmp eax, JT_LBRACE
    je .s_block
    cmp eax, JT_LET
    je .s_var
    cmp eax, JT_IF
    je .s_if
    cmp eax, JT_WHILE
    je .s_while
    cmp eax, JT_FOR
    je .s_for
    cmp eax, JT_RETURN
    je .s_return
    cmp eax, JT_BREAK
    je .s_break
    cmp eax, JT_UNSUP
    je .s_err

    ; Expression statement
    call jit_compile_expr
    cmp dword [rbx + JCTX_TOK], JT_SEMI
    jne .done
    call jit_lex
    jmp .done

.s_empty:
    call jit_lex
    jmp .done

.s_var:
    call jit_compile_vardecl
    jmp .done

.s_block:
    call jit_lex                ; consume '{'
.blk_l:
    cmp dword [rbx + JCTX_ERR], 0
    jne .done
    cmp dword [rbx + JCTX_TOK], JT_RBRACE
    je .blk_end
    cmp dword [rbx + JCTX_TOK], JT_EOF
    je .s_err
    call jit_compile_stmt
    jmp .blk_l
.blk_end:
    call jit_lex                ; consume '}'
    jmp .done

.s_if:
    call jit_lex
    mov eax, JT_LPAREN
    call jit_expect
    call jit_compile_expr
    mov eax, JT_RPAREN
    call jit_expect
    call emit_jz_ph
    mov r12d, eax               ; else_patch
    call jit_compile_stmt
    cmp dword [rbx + JCTX_TOK], JT_ELSE
    jne .if_no_else
    call jit_lex
    call emit_jmp_ph
    mov r13d, eax               ; end_patch
    mov eax, r12d
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    call jit_compile_stmt
    mov eax, r13d
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    jmp .done
.if_no_else:
    mov eax, r12d
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    jmp .done

.s_while:
    call jit_lex
    mov eax, JT_LPAREN
    call jit_expect
    mov r12d, [rbx + JCTX_LEN]  ; loop_pos
    call jit_compile_expr
    mov eax, JT_RPAREN
    call jit_expect
    call emit_jz_ph
    mov r13d, eax               ; exit_patch
    mov r14d, [rbx + JCTX_BRK_CNT] ; save outer break count
    call jit_compile_stmt
    mov eax, r12d
    call emit_jmp_to
    mov edx, [rbx + JCTX_LEN]
    mov eax, r13d
    call patch_rel32
.w_brk_patch:
    mov ecx, [rbx + JCTX_BRK_CNT]
    cmp ecx, r14d
    jbe .done
    dec ecx
    mov [rbx + JCTX_BRK_CNT], ecx
    mov eax, [rbx + JCTX_BRK_ARR + rcx * 4]
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    jmp .w_brk_patch

.s_for:
    ; Zero-backtracking single-pass for-loop layout:
    ;   <init>; cond_pos: <cond> jz exit; jmp body; step_pos: <step> jmp cond;
    ;   body_pos: <body> jmp step; exit_pos:
    call jit_lex
    mov eax, JT_LPAREN
    call jit_expect
    ; 1. Init
    cmp dword [rbx + JCTX_TOK], JT_SEMI
    je .f_init_semi
    cmp dword [rbx + JCTX_TOK], JT_LET
    je .f_init_var
    call jit_compile_expr
    mov eax, JT_SEMI
    call jit_expect
    jmp .f_cond
.f_init_var:
    call jit_compile_vardecl
    jmp .f_cond
.f_init_semi:
    call jit_lex

.f_cond:
    mov r12d, [rbx + JCTX_LEN]  ; cond_pos
    mov r13d, -1                ; exit_patch (-1 = none)
    cmp dword [rbx + JCTX_TOK], JT_SEMI
    je .f_cond_end
    call jit_compile_expr
    call emit_jz_ph
    mov r13d, eax
.f_cond_end:
    mov eax, JT_SEMI
    call jit_expect

    call emit_jmp_ph
    mov r14d, eax               ; body_patch
    mov r15d, [rbx + JCTX_LEN]  ; step_pos
    cmp dword [rbx + JCTX_TOK], JT_RPAREN
    je .f_step_end
    call jit_compile_expr
.f_step_end:
    mov eax, JT_RPAREN
    call jit_expect
    mov eax, r12d
    call emit_jmp_to            ; jmp cond_pos

    mov eax, r14d
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32            ; body_pos
    mov eax, [rbx + JCTX_BRK_CNT]
    push rax                    ; save outer break count
    call jit_compile_stmt
    mov eax, r15d
    call emit_jmp_to            ; jmp step_pos

    test r13d, r13d
    js .f_brk_loop
    mov eax, r13d
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32            ; exit_pos
.f_brk_loop:
    pop r14                     ; outer break count
.f_brk_patch:
    mov ecx, [rbx + JCTX_BRK_CNT]
    cmp ecx, r14d
    jbe .done
    dec ecx
    mov [rbx + JCTX_BRK_CNT], ecx
    mov eax, [rbx + JCTX_BRK_ARR + rcx * 4]
    mov edx, [rbx + JCTX_LEN]
    call patch_rel32
    jmp .f_brk_patch

.s_break:
    call jit_lex
    mov ecx, [rbx + JCTX_BRK_CNT]
    cmp ecx, 16
    jae .s_err
    call emit_jmp_ph
    mov ecx, [rbx + JCTX_BRK_CNT]
    mov [rbx + JCTX_BRK_ARR + rcx * 4], eax
    inc ecx
    mov [rbx + JCTX_BRK_CNT], ecx
    cmp dword [rbx + JCTX_TOK], JT_SEMI
    jne .done
    call jit_lex
    jmp .done

.s_return:
    call jit_lex
    mov eax, [rbx + JCTX_TOK]
    cmp eax, JT_SEMI
    je .ret_zero
    cmp eax, JT_RBRACE
    je .ret_zero
    cmp eax, JT_EOF
    je .ret_zero
    call jit_compile_expr
    jmp .ret_epilogue
.ret_zero:
    xor eax, eax
    call emit_imm64
.ret_epilogue:
%ifdef AARCH64
    A64 "mov x28, x20", "ldr x20, [x28], #8", "ldr x30, [x28], #8", "ret"
%else
    mov al, 0xC9                ; leave
    call emit1
    mov al, 0xC3                ; ret
    call emit1
%endif
    cmp dword [rbx + JCTX_TOK], JT_SEMI
    jne .done
    call jit_lex
    jmp .done

.s_err:
    mov dword [rbx + JCTX_ERR], 1
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; js_jit_compile_fn(rdi=vm_ptr, rsi=fn_idx) -> rax = 0 compiled, -1 unsupported
; Strictly enforces W^X: mmap(PROT_RW) -> emit -> mprotect(PROT_RX).
; ============================================================================
js_jit_compile_fn:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, JCTX_SIZE + FINFO_SIZE + 16
    mov r12, rdi                ; vm_ptr
    mov r13d, esi               ; fn_idx
    lea rbx, [rsp]              ; JitCtx*
    lea r14, [rsp + JCTX_SIZE]  ; FnInfo*

    ; Check cache entry
    mov rdi, r12
    mov esi, r13d
    call jit_cache_alloc
    test rax, rax
    jz .fail_nocache
    mov r15, rax                ; cache entry*
    cmp dword [r15 + JCACHE_STATE], 1
    je .already_ok
    cmp dword [r15 + JCACHE_STATE], 2
    je .fail_nocache

    ; Query function metadata from vm.asm
    mov rdi, r12
    mov esi, r13d
    mov rdx, r14
    call js_vm_get_fn_info
    test rax, rax
    js .mark_ineligible

    ; Require <= 6 integer parameters and non-empty body
    cmp dword [r14 + FINFO_PARAM_CNT], 6
    ja .mark_ineligible
    cmp qword [r14 + FINFO_BODY_PTR], 0
    je .mark_ineligible

    ; Zero JitCtx
    mov rdi, rbx
    mov esi, JCTX_SIZE
    call mem_zero

    ; Step 1 (W^X): mmap 4096 bytes PROT_READ | PROT_WRITE (NEVER RWX!)
    xor edi, edi
    mov esi, JIT_PAGE_SIZE
    mov edx, PROT_RW
    mov ecx, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .mark_ineligible
    mov [rbx + JCTX_CODE], rax

    ; Populate JitCtx from FnInfo
    mov rax, [r14 + FINFO_BODY_PTR]
    mov [rbx + JCTX_SRC], rax
    mov rax, [r14 + FINFO_BODY_LEN]
    mov [rbx + JCTX_SRC_LEN], rax
    mov rax, [r14 + FINFO_NAME_PTR]
    mov [rbx + JCTX_FN_NAME], rax
    mov eax, [r14 + FINFO_NAME_LEN]
    mov [rbx + JCTX_FN_NLEN], eax
    mov eax, [r14 + FINFO_PARAM_CNT]
    mov [rbx + JCTX_FN_PARAMS], eax

    ; Emit function prologue
%ifdef AARCH64
    A64 "str x20, [x28, #-8]!", "mov x20, x28", "sub x28, x28, #256"
%else
    lea rsi, [rel mc_prologue]
    mov ecx, MC_PROLOGUE_LEN
    call emit_bytes
%endif

    ; Register parameters as local slots 0..param_cnt-1 and spill regs to [rbp-8..]
    xor r12d, r12d              ; i = 0
.param_loop:
    cmp r12d, [r14 + FINFO_PARAM_CNT]
    jae .compile_body
    imul rax, r12, 16
    mov rsi, [r14 + FINFO_PARAMS]
    add rsi, rax
    push rsi
    mov rdi, rsi
    call str_len
    pop rsi
    mov rdx, rax
    call jit_add_local
    test eax, eax
    js .abort_unmap
    ; Emit: <param_rex[i]> 89 <param_modrm[i]> <disp8>
%ifdef AARCH64
    mov eax, r12d
    inc eax
    neg eax
    shl eax, 3
    and eax, 0x1FF
    shl eax, 12
    or eax, 0xF8000280          ; stur xI, [x20, #-8*(i+1)]
    or eax, r12d
    call emit4
%else
    lea rcx, [rel param_rex]
    mov al, [rcx + r12]
    call emit1
    mov al, 0x89
    call emit1
    lea rcx, [rel param_modrm]
    mov al, [rcx + r12]
    call emit1
    mov eax, r12d
    inc eax
    imul eax, -8
    call emit1
%endif
    inc r12d
    jmp .param_loop

.compile_body:
    call jit_lex
.stmt_loop:
    cmp dword [rbx + JCTX_ERR], 0
    jne .abort_unmap
    cmp dword [rbx + JCTX_TOK], JT_EOF
    je .emit_epilogue
    call jit_compile_stmt
    jmp .stmt_loop

.emit_epilogue:
%ifdef AARCH64
    A64 "mov x8, #0", "mov x28, x20", "ldr x20, [x28], #8", "ldr x30, [x28], #8", "ret"
%else
    lea rsi, [rel mc_ret0]
    mov ecx, MC_RET0_LEN
    call emit_bytes
%endif
    cmp dword [rbx + JCTX_ERR], 0
    jne .abort_unmap

    ; Step 2 (W^X): Flip code page from PROT_RW -> PROT_RX (removes PROT_WRITE!)
    mov rdi, [rbx + JCTX_CODE]
    mov esi, JIT_PAGE_SIZE
    mov edx, PROT_RX
    call sys_mprotect
    test rax, rax
    js .abort_unmap

    ; Record JIT metadata for live F12 Disassembler introspection
    mov rax, [rbx + JCTX_CODE]
    mov [r15 + JCACHE_CODE], rax
    mov eax, [rbx + JCTX_LEN]
    mov [r15 + JCACHE_CODE_SIZE], eax
    mov qword [r15 + JCACHE_CALL_COUNT], 0
    mov qword [r15 + JCACHE_LAST_US], 0
    mov ecx, [r14 + FINFO_NAME_LEN]
    cmp ecx, 31
    jbe .nl_ok
    mov ecx, 31
.nl_ok:
    mov [r15 + JCACHE_NAME_LEN], ecx
    test ecx, ecx
    jz .no_nm
    lea rdi, [r15 + JCACHE_NAME]
    mov rsi, [r14 + FINFO_NAME_PTR]
    mov edx, ecx
    push rcx
    call mem_copy
    pop rcx
.no_nm:
    mov byte [r15 + JCACHE_NAME + rcx], 0
    mov dword [r15 + JCACHE_STATE], 1
.already_ok:
    xor eax, eax
    jmp .ret

.abort_unmap:
    mov rdi, [rbx + JCTX_CODE]
    mov esi, JIT_PAGE_SIZE
    call sys_munmap
.mark_ineligible:
    mov dword [r15 + JCACHE_STATE], 2
    mov qword [r15 + JCACHE_CODE], 0
.fail_nocache:
    mov rax, -1
.ret:
    add rsp, JCTX_SIZE + FINFO_SIZE + 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; js_jit_call_fn(rdi=vm_ptr, rsi=fn_idx, rdx=args_i64_ptr, rcx=argc, r8=out_ret_i64_ptr) -> rax
; Returns 0 if executed natively via x86-64 JIT, -1 to fall back to interpreter.
; ============================================================================
js_jit_call_fn:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp]=cache_entry, [rsp+8]=t0, [rsp+16]=ret_val (16-byte aligned)
    mov rbx, rdi                ; vm_ptr
    mov r12d, esi               ; fn_idx
    mov r13, rdx                ; args_i64_ptr
    mov r14d, ecx               ; argc
    mov r15, r8                 ; out_ret_i64_ptr

    cmp r14d, 6
    ja .fallback

    mov rdi, rbx
    mov esi, r12d
    call jit_cache_find
    test rax, rax
    jz .try_compile
    cmp dword [rax + JCACHE_STATE], 1
    je .run_native
    cmp dword [rax + JCACHE_STATE], 2
    je .fallback

.try_compile:
    mov rdi, rbx
    mov esi, r12d
    call js_jit_compile_fn
    test rax, rax
    js .fallback
    mov rdi, rbx
    mov esi, r12d
    call jit_cache_find
    test rax, rax
    jz .fallback
    cmp dword [rax + JCACHE_STATE], 1
    jne .fallback

.run_native:
    mov [rsp], rax              ; save cache_entry
    call sys_now_us
    mov [rsp + 8], rax          ; t0

    mov rax, [rsp]
    mov r10, [rax + JCACHE_CODE]
    ; Marshal up to 6 int64 args into System V AMD64 regs (rdi, rsi, rdx, rcx, r8, r9)
    xor edi, edi
    xor esi, esi
    xor edx, edx
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    cmp r14d, 1
    jb .do_call
    mov rdi, [r13]
    cmp r14d, 2
    jb .do_call
    mov rsi, [r13 + 8]
    cmp r14d, 3
    jb .do_call
    mov rdx, [r13 + 16]
    cmp r14d, 4
    jb .do_call
    mov rcx, [r13 + 24]
    cmp r14d, 5
    jb .do_call
    mov r8, [r13 + 32]
    cmp r14d, 6
    jb .do_call
    mov r9, [r13 + 40]

.do_call:
    call r10
    mov [rsp + 16], rax         ; save native return value
    call sys_now_us
    sub rax, [rsp + 8]          ; elapsed us
    mov rcx, [rsp]              ; cache_entry
    inc qword [rcx + JCACHE_CALL_COUNT]
    mov [rcx + JCACHE_LAST_US], rax
    mov rax, [rsp + 16]
    test r15, r15
    jz .ok
    mov [r15], rax
.ok:
    xor eax, eax
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.fallback:
    mov rax, -1
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; js_jit_bench(rdi=out_interp_us, rsi=out_jit_us, rdx=out_interp_res, rcx=out_jit_res) -> rax=0
; Benchmarks bench(20000)+fib(18) in interpreter vs pure x86-64 JIT, verifying
; bit-identical results and measuring real microsecond speedup.
; ============================================================================
js_jit_bench:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [rsp..255]=DomDoc, [rsp+256..319]=out_buf, [rsp+320]=out_len,
    ;        [rsp+328]=tmp_i64, [rsp+336]=saved_jit_en, [rsp+344]=t0
    sub rsp, 368
    mov r12, rdi                ; out_interp_us
    mov r13, rsi                ; out_jit_us
    mov r14, rdx                ; out_interp_res
    mov r15, rcx                ; out_jit_res

    ; Init minimal DomDoc + JsVm
    mov rdi, rsp
    mov esi, DOC_SIZE
    call mem_zero
    mov rdi, rsp
    call js_vm_init
    test rax, rax
    js .fail

    ; Define benchmark functions once
    mov rdi, rsp
    lea rsi, [rel bench_defs_js]
    mov edx, bench_defs_len
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call js_eval

    mov eax, [rel g_js_jit_enabled]
    mov [rsp + 336], eax

    ; 1. Interpreter run (g_js_jit_enabled = 0)
    mov dword [rel g_js_jit_enabled], 0
    call sys_now_us
    mov [rsp + 344], rax
    mov rdi, rsp
    lea rsi, [rel bench_call_js]
    mov edx, bench_call_len
    lea rcx, [rsp + 256]
    mov r8d, 64
    lea r9, [rsp + 320]
    call js_eval
    call sys_now_us
    sub rax, [rsp + 344]
    test r12, r12
    jz .p_ires
    mov [r12], rax
.p_ires:
    lea rdi, [rsp + 256]
    mov rsi, [rsp + 320]
    lea rdx, [rsp + 328]
    call dec_to_i64
    mov rax, [rsp + 328]
    test r14, r14
    jz .jit_run
    mov [r14], rax

.jit_run:
    ; 2. Native x86-64 JIT run (g_js_jit_enabled = 1)
    mov dword [rel g_js_jit_enabled], 1
    call sys_now_us
    mov [rsp + 344], rax
    mov rdi, rsp
    lea rsi, [rel bench_call_js]
    mov edx, bench_call_len
    lea rcx, [rsp + 256]
    mov r8d, 64
    lea r9, [rsp + 320]
    call js_eval
    call sys_now_us
    sub rax, [rsp + 344]
    test r13, r13
    jz .p_jres
    mov [r13], rax
.p_jres:
    lea rdi, [rsp + 256]
    mov rsi, [rsp + 320]
    lea rdx, [rsp + 328]
    call dec_to_i64
    mov rax, [rsp + 328]
    test r15, r15
    jz .cleanup
    mov [r15], rax

.cleanup:
    mov eax, [rsp + 336]
    mov [rel g_js_jit_enabled], eax
    mov rdi, rsp
    call js_vm_free
    xor eax, eax
    jmp .ret

.fail:
    mov rax, -1
.ret:
    add rsp, 368
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
