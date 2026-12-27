; src/js/vm.asm - Pure x86-64 Mini-JS Interpreter & DOM Bindings
; Zero libc, zero external libraries.

%include "syscall.inc"
%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern arena_strdup
extern sys_write_all
extern str_len, str_eq, str_eq_ci, str_casecmp
extern i64_to_dec, u64_to_hex, dec_to_i64, hex_to_u64
extern dom_get_attr, dom_set_attr, dom_get_by_id, dom_query_selector
extern dom_get_text_content, dom_set_text_content
extern dom_set_inner_html, dom_get_outer_html
extern css_parse_inline_prop
extern js_jit_call_fn, js_jit_bench, js_jit_free

; ============================================================================
; VM Constants & Struct Layouts
; ============================================================================
%define JVT_NULL        0
%define JVT_INT         1
%define JVT_STR         2
%define JVT_BOOL        3
%define JVT_NODE        4
%define JVT_FN          5
%define JVT_OBJ         6

%define OBJ_DOCUMENT    1
%define OBJ_CONSOLE     2
%define OBJ_STYLE       3
%define OBJ_JIT_BENCH   4

%define LV_NONE         0
%define LV_VAR          1
%define LV_DOC_TITLE    2
%define LV_NODE_PROP    3
%define LV_STYLE_PROP   4

; JsVal (24 bytes)
%define VAL_TYPE        0       ; dword
%define VAL_EXTRA       4       ; dword (node_idx for OBJ_STYLE)
%define VAL_DATA        8       ; qword
%define VAL_LEN         16      ; qword
%define VAL_SIZE        24

; LValue (24 bytes)
%define LV_KIND         0       ; dword
%define LV_NODE_IDX     4       ; dword
%define LV_NAME_PTR     8       ; qword
%define LV_NAME_LEN     16      ; qword
%define LV_SIZE         24

; JsVar (64 bytes, max 128)
%define VAR_NAME        0       ; 32 bytes
%define VAR_NAME_LEN    32      ; dword
%define VAR_SCOPE       36      ; dword
%define VAR_VAL         40      ; JsVal (24 bytes)
%define VAR_SIZE        64
%define VM_MAX_VARS     128

; JsFunc (192 bytes, max 64)
%define FN_NAME         0       ; 32 bytes
%define FN_NAME_LEN     32      ; dword
%define FN_PARAM_COUNT  36      ; dword
%define FN_BODY_PTR     40      ; qword
%define FN_BODY_LEN     48      ; qword
%define FN_PARAMS       56      ; 8 * 16 bytes
%define FN_SIZE         192
%define VM_MAX_FUNCS    64
%define FN_MAX_PARAMS   8

; JsListener (8 bytes, max 64)
%define LST_NODE_IDX    0       ; dword
%define LST_FN_IDX      4       ; dword
%define LST_SIZE        8
%define VM_MAX_LSTS     64

; JsVm (131072 bytes = 128 KB)
%define VM_DOC          0
%define VM_SRC          8
%define VM_SRC_LEN      16
%define VM_POS          24
%define VM_STEPS        32
%define VM_ERROR        36
%define VM_RETURNING    40
%define VM_CALL_DEPTH   44
%define VM_SKIPPING     48
%define VM_VAR_COUNT    52
%define VM_FN_COUNT     56
%define VM_LST_COUNT    60
%define VM_ARENA_USED   64
%define VM_TOK_KIND     68
%define VM_TOK_PTR      72
%define VM_TOK_LEN      80
%define VM_TOK_INT      88
%define VM_RET_VAL      96      ; 24 bytes
%define VM_LAST_VAL     120     ; 24 bytes
%define VM_LAST_LV      144     ; 24 bytes
%define VM_ERR_MSG      168     ; 64 bytes
%define VM_ERR_LEN      232     ; dword
%define VM_JIT_USED     236     ; dword (1 if x86-64 JIT executed a function)
%define VM_VARS_OFF     256
%define VM_FUNCS_OFF    8448
%define VM_LSTS_OFF     20736
%define VM_ARENA_OFF    24576
%define VM_ARENA_CAP    106496
%define VM_TOTAL_SIZE   131072
%define VM_MAX_STEPS    1000000
%define VM_MAX_DEPTH    32

; Token Kinds
%define TOK_EOF         0
%define TOK_INT         1
%define TOK_STR         2
%define TOK_IDENT       3
%define TOK_LPAREN      4
%define TOK_RPAREN      5
%define TOK_LBRACE      6
%define TOK_RBRACE      7
%define TOK_SEMI        8
%define TOK_COMMA       9
%define TOK_DOT         10
%define TOK_QMARK       11
%define TOK_COLON       12
%define TOK_PLUS        13
%define TOK_MINUS       14
%define TOK_STAR        15
%define TOK_SLASH       16
%define TOK_PERCENT     17
%define TOK_BANG        18
%define TOK_ASSIGN      19
%define TOK_PLUSEQ      20
%define TOK_MINUSEQ     21
%define TOK_STAREQ      22
%define TOK_SLASHEQ     23
%define TOK_PLUSPLUS    24
%define TOK_MINUSMINUS  25
%define TOK_EQ          26
%define TOK_NEQ         27
%define TOK_LT          28
%define TOK_LE          29
%define TOK_GT          30
%define TOK_GE          31
%define TOK_AND         32
%define TOK_OR          33

%define KW_LET          40
%define KW_VAR          41
%define KW_CONST        42
%define KW_IF           43
%define KW_ELSE         44
%define KW_WHILE        45
%define KW_FOR          46
%define KW_FUNCTION     47
%define KW_RETURN       48
%define KW_TRUE         49
%define KW_FALSE        50
%define KW_NULL         51
%define KW_UNDEFINED    52
%define KW_TYPEOF       53
%define KW_UNSUP        54
%define TOK_BAD         99

section .rodata

; Keywords
s_kw_let:           db "let", 0
s_kw_var:           db "var", 0
s_kw_const:         db "const", 0
s_kw_if:            db "if", 0
s_kw_else:          db "else", 0
s_kw_while:         db "while", 0
s_kw_for:           db "for", 0
s_kw_function:      db "function", 0
s_kw_return:        db "return", 0
s_kw_true:          db "true", 0
s_kw_false:         db "false", 0
s_kw_null:          db "null", 0
s_kw_undefined:     db "undefined", 0
s_kw_typeof:        db "typeof", 0
s_kw_class:         db "class", 0
s_kw_import:        db "import", 0
s_kw_export:        db "export", 0
s_kw_async:         db "async", 0
s_kw_await:         db "await", 0
s_kw_try:           db "try", 0
s_kw_catch:         db "catch", 0
s_kw_new:           db "new", 0
s_kw_switch:        db "switch", 0
s_kw_throw:         db "throw", 0

; Keyword table: {qword ptr, dword len, dword tok_kind} = 16 bytes
align 8
kw_table:
    dq s_kw_let
    dd 3, KW_LET
    dq s_kw_var
    dd 3, KW_VAR
    dq s_kw_const
    dd 5, KW_CONST
    dq s_kw_if
    dd 2, KW_IF
    dq s_kw_else
    dd 4, KW_ELSE
    dq s_kw_while
    dd 5, KW_WHILE
    dq s_kw_for
    dd 3, KW_FOR
    dq s_kw_function
    dd 8, KW_FUNCTION
    dq s_kw_return
    dd 6, KW_RETURN
    dq s_kw_true
    dd 4, KW_TRUE
    dq s_kw_false
    dd 5, KW_FALSE
    dq s_kw_null
    dd 4, KW_NULL
    dq s_kw_undefined
    dd 9, KW_UNDEFINED
    dq s_kw_typeof
    dd 6, KW_TYPEOF
    dq s_kw_class
    dd 5, KW_UNSUP
    dq s_kw_import
    dd 6, KW_UNSUP
    dq s_kw_export
    dd 6, KW_UNSUP
    dq s_kw_async
    dd 5, KW_UNSUP
    dq s_kw_await
    dd 5, KW_UNSUP
    dq s_kw_try
    dd 3, KW_UNSUP
    dq s_kw_catch
    dd 5, KW_UNSUP
    dq s_kw_new
    dd 3, KW_UNSUP
    dq s_kw_switch
    dd 6, KW_UNSUP
    dq s_kw_throw
    dd 5, KW_UNSUP
%define KW_COUNT 24

; Built-in names & properties
s_document:         db "document", 0
s_console:          db "console", 0
s_jit_bench_fn:     db "assembliumJitBench", 0
s_log:              db "log", 0
s_title:            db "title", 0
s_getElementById:   db "getElementById", 0
s_querySelector:    db "querySelector", 0
s_textContent:      db "textContent", 0
s_innerHTML:        db "innerHTML", 0
s_value:            db "value", 0
s_style:            db "style", 0
s_id:               db "id", 0
s_className:        db "className", 0
s_class:            db "class", 0
s_setAttribute:     db "setAttribute", 0
s_getAttribute:     db "getAttribute", 0
s_addEventListener: db "addEventListener", 0
s_click:            db "click", 0
s_onclick:          db "onclick", 0
s_src:              db "src", 0
s_type:             db "type", 0
s_text_js:          db "text/javascript", 0
s_app_js:           db "application/javascript", 0
s_length:           db "length", 0

; Style property JS -> CSS names
s_js_color:         db "color", 0
s_js_bgColor:       db "backgroundColor", 0
s_css_bgColor:      db "background-color", 0
s_js_display:       db "display", 0
s_js_fontWeight:    db "fontWeight", 0
s_css_fontWeight:   db "font-weight", 0
s_js_fontStyle:     db "fontStyle", 0
s_css_fontStyle:    db "font-style", 0
s_js_textAlign:     db "textAlign", 0
s_css_textAlign:    db "text-align", 0
s_js_textDec:       db "textDecoration", 0
s_css_textDec:      db "text-decoration", 0
s_js_margin:        db "margin", 0
s_js_padding:       db "padding", 0
s_js_border:        db "border", 0

; Display strings
s_disp_none:        db "none", 0
s_disp_block:       db "block", 0
s_disp_inline:      db "inline", 0
s_disp_ib:          db "inline-block", 0
s_disp_flex:        db "flex", 0

; JIT benchmark output fragments
s_jb_1:             db "Interp: "
s_jb_2:             db " us | x86-64 JIT: "
s_jb_3:             db " us ("
s_jb_4:             db "x speedup, result="
s_jb_5:             db ")"

; Stringification literals
s_elem_str:         db "[Element]", 0
s_fn_str:           db "[Function]", 0
s_obj_str:          db "[Object]", 0
s_typeof_num:       db "number", 0
s_typeof_str:       db "string", 0
s_typeof_bool:      db "boolean", 0
s_typeof_obj:       db "object", 0
s_typeof_fn:        db "function", 0
s_typeof_undef:     db "undefined", 0
s_sp:               db " "
s_nl:               db 10

; Error messages
err_syntax:         db "SyntaxError: unsupported expression", 0
err_unexpected:     db "SyntaxError: unexpected token", 0
err_steps:          db "RuntimeError: step limit exceeded", 0
err_depth:          db "RuntimeError: stack overflow", 0
err_lval:           db "SyntaxError: invalid assignment target", 0
err_oom:            db "RuntimeError: out of memory", 0

section .data
global g_js_jit_enabled, g_js_jit_used
g_js_jit_enabled:   dd 1
g_js_jit_used:      dd 0

section .text

global js_vm_init, js_vm_free, js_run_scripts, js_eval, js_trigger_click
global js_vm_get_fn_info, js_vm_get_jit_used

; ============================================================================
; js_vm_init(rdi=doc_ptr) -> rax = 0 ok, -1 err
; ============================================================================
js_vm_init:
    push rbx
    mov rbx, rdi
    cmp qword [rbx + DOC_JS_VM_PTR], 0
    jne .already
    mov rdi, VM_TOTAL_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    push rax
    mov rdi, rax
    mov rsi, VM_TOTAL_SIZE
    call mem_zero
    pop rax
    mov [rax + VM_DOC], rbx
    mov [rbx + DOC_JS_VM_PTR], rax
.already:
    xor eax, eax
    pop rbx
    ret
.fail:
    mov rax, -1
    pop rbx
    ret

; ============================================================================
; js_vm_free(rdi=doc_ptr)
; ============================================================================
js_vm_free:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx + DOC_JS_VM_PTR]
    test rdi, rdi
    jz .done
    push rdi
    call js_jit_free
    pop rdi
    mov rsi, VM_TOTAL_SIZE
    call mem_free_pages
    mov qword [rbx + DOC_JS_VM_PTR], 0
.done:
    pop rbx
    ret

; ============================================================================
; js_vm_get_fn_info(rdi=vm_ptr, rsi=fn_idx, rdx=out_info_ptr) -> rax = 0 ok, -1 err
; Fills 40-byte FnInfo: name_ptr(8), name_len(4), param_cnt(4), body_ptr(8), body_len(8), params_ptr(8).
; ============================================================================
js_vm_get_fn_info:
    test rdi, rdi
    jz .bad
    test rdx, rdx
    jz .bad
    test esi, esi
    js .bad
    cmp esi, [rdi + VM_FN_COUNT]
    jae .bad
    mov eax, esi
    imul rax, FN_SIZE
    lea rcx, [rdi + VM_FUNCS_OFF + rax]
    lea rax, [rcx + FN_NAME]
    mov [rdx], rax
    mov eax, [rcx + FN_NAME_LEN]
    mov [rdx + 8], eax
    mov eax, [rcx + FN_PARAM_COUNT]
    mov [rdx + 12], eax
    mov rax, [rcx + FN_BODY_PTR]
    mov [rdx + 16], rax
    mov rax, [rcx + FN_BODY_LEN]
    mov [rdx + 24], rax
    lea rax, [rcx + FN_PARAMS]
    mov [rdx + 32], rax
    xor eax, eax
    ret
.bad:
    mov rax, -1
    ret

; ============================================================================
; js_vm_get_jit_used(rdi=doc_ptr) -> rax = 1 if x86-64 JIT ran on doc, else 0
; ============================================================================
js_vm_get_jit_used:
    test rdi, rdi
    jz .global
    mov rax, [rdi + DOC_JS_VM_PTR]
    test rax, rax
    jz .zero
    mov eax, [rax + VM_JIT_USED]
    ret
.global:
    mov eax, [rel g_js_jit_used]
    ret
.zero:
    xor eax, eax
    ret

; ============================================================================
; Internal: vm_set_error(rdi=vm, rsi=cstr_msg)
; ============================================================================
vm_set_error:
    cmp dword [rdi + VM_ERROR], 0
    jne .done
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    mov dword [rbx + VM_ERROR], 1
    mov rdi, r12
    call str_len
    cmp rax, 63
    jbe .len_ok
    mov rax, 63
.len_ok:
    mov [rbx + VM_ERR_LEN], eax
    lea rdi, [rbx + VM_ERR_MSG]
    mov rsi, r12
    mov rdx, rax
    push rax
    call mem_copy
    pop rax
    mov byte [rbx + VM_ERR_MSG + rax], 0
    pop r12
    pop rbx
.done:
    ret

; ============================================================================
; Internal: vm_arena_alloc(rdi=vm, rsi=size) -> rax = ptr (or 0)
; ============================================================================
vm_arena_alloc:
    mov eax, [rdi + VM_ARENA_USED]
    mov rcx, rax
    add rcx, rsi
    cmp rcx, VM_ARENA_CAP
    ja .oom
    mov [rdi + VM_ARENA_USED], ecx
    lea rax, [rdi + VM_ARENA_OFF + rax]
    ret
.oom:
    lea rsi, [rel err_oom]
    call vm_set_error
    xor eax, eax
    ret

; ============================================================================
; Internal: vm_arena_strdup(rdi=vm, rsi=src, rdx=len) -> rax = ptr
; ============================================================================
vm_arena_strdup:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    lea rsi, [r13 + 1]
    call vm_arena_alloc
    test rax, rax
    jz .done
    push rax
    mov rdi, rax
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    pop rax
    mov byte [rax + r13], 0
.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: val_copy(rdi=dst, rsi=src)
; ============================================================================
val_copy:
    mov rax, [rsi]
    mov [rdi], rax
    mov rax, [rsi + 8]
    mov [rdi + 8], rax
    mov rax, [rsi + 16]
    mov [rdi + 16], rax
    ret

; ============================================================================
; Internal: val_set_null(rdi=val)
; ============================================================================
val_set_null:
    mov qword [rdi], JVT_NULL
    mov qword [rdi + 8], 0
    mov qword [rdi + 16], 0
    ret

; ============================================================================
; Internal: val_is_truthy(rdi=val) -> eax = 1/0
; ============================================================================
val_is_truthy:
    mov eax, [rdi + VAL_TYPE]
    cmp eax, JVT_NULL
    je .false
    cmp eax, JVT_INT
    je .chk_data
    cmp eax, JVT_BOOL
    je .chk_data
    cmp eax, JVT_STR
    je .chk_len
    ; NODE, FN, OBJ are truthy
    mov eax, 1
    ret
.chk_data:
    cmp qword [rdi + VAL_DATA], 0
    setne al
    movzx eax, al
    ret
.chk_len:
    cmp qword [rdi + VAL_LEN], 0
    setne al
    movzx eax, al
    ret
.false:
    xor eax, eax
    ret

; ============================================================================
; Internal: val_to_int(rdi=val) -> rax = int64
; ============================================================================
val_to_int:
    mov eax, [rdi + VAL_TYPE]
    cmp eax, JVT_INT
    je .ret_data
    cmp eax, JVT_BOOL
    je .ret_data
    cmp eax, JVT_STR
    je .parse_str
    xor eax, eax
    ret
.ret_data:
    mov rax, [rdi + VAL_DATA]
    ret
.parse_str:
    sub rsp, 16
    mov rsi, [rdi + VAL_LEN]
    mov rdi, [rdi + VAL_DATA]
    mov rdx, rsp
    call dec_to_i64
    mov rax, [rsp]
    add rsp, 16
    ret

; ============================================================================
; Internal: val_to_str(rdi=vm, rsi=val, rdx=out_ptr_ptr, rcx=out_len_ptr)
; Stringifies any JsVal into VM arena (or static rodata).
; ============================================================================
val_to_str:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 40
    mov rbx, rdi                ; vm
    mov r12, rsi                ; val
    mov r13, rdx                ; out_ptr_ptr
    mov r14, rcx                ; out_len_ptr

    mov eax, [r12 + VAL_TYPE]
    cmp eax, JVT_STR
    je .s_str
    cmp eax, JVT_INT
    je .s_int
    cmp eax, JVT_BOOL
    je .s_bool
    cmp eax, JVT_NODE
    je .s_node
    cmp eax, JVT_FN
    je .s_fn
    cmp eax, JVT_OBJ
    je .s_obj
    ; NULL / undefined
    lea rax, [rel s_kw_undefined]
    mov ecx, 9
    jmp .store

.s_str:
    mov rax, [r12 + VAL_DATA]
    mov rcx, [r12 + VAL_LEN]
    jmp .store

.s_int:
    mov rdi, [r12 + VAL_DATA]
    mov rsi, rsp
    call i64_to_dec
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, rax
    push rax
    call vm_arena_strdup
    pop rcx
    jmp .store

.s_bool:
    cmp qword [r12 + VAL_DATA], 0
    je .s_false
    lea rax, [rel s_kw_true]
    mov ecx, 4
    jmp .store
.s_false:
    lea rax, [rel s_kw_false]
    mov ecx, 5
    jmp .store

.s_node:
    lea rax, [rel s_elem_str]
    mov ecx, 9
    jmp .store
.s_fn:
    lea rax, [rel s_fn_str]
    mov ecx, 10
    jmp .store
.s_obj:
    lea rax, [rel s_obj_str]
    mov ecx, 8

.store:
    mov [r13], rax
    mov [r14], rcx
    add rsp, 40
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: is_ident_start(al) / is_ident_char(al) -> eax = 1/0
; ============================================================================
is_ident_start:
    cmp al, '_'
    je .yes
    cmp al, '$'
    je .yes
    movzx ecx, al
    or ecx, 32
    cmp cl, 'a'
    jb .no
    cmp cl, 'z'
    ja .no
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

is_ident_char:
    cmp al, '0'
    jb is_ident_start
    cmp al, '9'
    jbe .yes
    jmp is_ident_start
.yes:
    mov eax, 1
    ret

; ============================================================================
; Internal: js_lex_next(rdi=vm)
; Advances lexer to next token in VM_TOK_*. Enforces VM_MAX_STEPS.
; ============================================================================
js_lex_next:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi

    ; Step limit check
    inc dword [rbx + VM_STEPS]
    cmp dword [rbx + VM_STEPS], VM_MAX_STEPS
    jbe .steps_ok
    mov rdi, rbx
    lea rsi, [rel err_steps]
    call vm_set_error
    mov dword [rbx + VM_TOK_KIND], TOK_EOF
    jmp .ret

.steps_ok:
    mov r12, [rbx + VM_SRC]
    mov r13, [rbx + VM_SRC_LEN]
    mov r14, [rbx + VM_POS]

.skip:
    cmp r14, r13
    jae .eof
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .skip_inc
    ; Check // or /* comments
    cmp al, '/'
    jne .tok_start
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .tok_start
    movzx edx, byte [r12 + rcx]
    cmp dl, '/'
    je .line_cmt
    cmp dl, '*'
    je .block_cmt
    jmp .tok_start

.skip_inc:
    inc r14
    jmp .skip

.line_cmt:
    add r14, 2
.lc_loop:
    cmp r14, r13
    jae .eof
    cmp byte [r12 + r14], 10
    je .skip_inc
    inc r14
    jmp .lc_loop

.block_cmt:
    add r14, 2
.bc_loop:
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .eof
    cmp byte [r12 + r14], '*'
    jne .bc_inc
    cmp byte [r12 + rcx], '/'
    jne .bc_inc
    add r14, 2
    jmp .skip
.bc_inc:
    inc r14
    jmp .bc_loop

.eof:
    mov [rbx + VM_POS], r14
    mov dword [rbx + VM_TOK_KIND], TOK_EOF
    mov qword [rbx + VM_TOK_PTR], 0
    mov qword [rbx + VM_TOK_LEN], 0
    jmp .ret

.tok_start:
    lea rax, [r12 + r14]
    mov [rbx + VM_TOK_PTR], rax
    mov qword [rbx + VM_TOK_LEN], 1
    movzx eax, byte [r12 + r14]

    ; String literal
    cmp al, '"'
    je .lex_str
    cmp al, "'"
    je .lex_str

    ; Number literal
    cmp al, '0'
    jb .chk_ident
    cmp al, '9'
    jbe .lex_num

.chk_ident:
    call is_ident_start
    test eax, eax
    jnz .lex_ident

    ; Punctuators / operators
    movzx eax, byte [r12 + r14]
    inc r14
    cmp al, '('
    je .t_lparen
    cmp al, ')'
    je .t_rparen
    cmp al, '{'
    je .t_lbrace
    cmp al, '}'
    je .t_rbrace
    cmp al, ';'
    je .t_semi
    cmp al, ','
    je .t_comma
    cmp al, '.'
    je .t_dot
    cmp al, '?'
    je .t_qmark
    cmp al, ':'
    je .t_colon
    cmp al, '%'
    je .t_percent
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
    ; Unsupported token ([, ], `, ~, ^, etc.)
    mov [rbx + VM_POS], r14
    mov dword [rbx + VM_TOK_KIND], TOK_BAD
    jmp .ret

.t_lparen:  mov dword [rbx + VM_TOK_KIND], TOK_LPAREN
            jmp .save_pos
.t_rparen:  mov dword [rbx + VM_TOK_KIND], TOK_RPAREN
            jmp .save_pos
.t_lbrace:  mov dword [rbx + VM_TOK_KIND], TOK_LBRACE
            jmp .save_pos
.t_rbrace:  mov dword [rbx + VM_TOK_KIND], TOK_RBRACE
            jmp .save_pos
.t_semi:    mov dword [rbx + VM_TOK_KIND], TOK_SEMI
            jmp .save_pos
.t_comma:   mov dword [rbx + VM_TOK_KIND], TOK_COMMA
            jmp .save_pos
.t_dot:     mov dword [rbx + VM_TOK_KIND], TOK_DOT
            jmp .save_pos
.t_qmark:   mov dword [rbx + VM_TOK_KIND], TOK_QMARK
            jmp .save_pos
.t_colon:   mov dword [rbx + VM_TOK_KIND], TOK_COLON
            jmp .save_pos
.t_percent: mov dword [rbx + VM_TOK_KIND], TOK_PERCENT
            jmp .save_pos

.t_plus:
    cmp r14, r13
    jae .t_plus1
    cmp byte [r12 + r14], '+'
    je .t_pp
    cmp byte [r12 + r14], '='
    je .t_peq
.t_plus1:
    mov dword [rbx + VM_TOK_KIND], TOK_PLUS
    jmp .save_pos
.t_pp:
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_PLUSPLUS
    jmp .save_pos
.t_peq:
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_PLUSEQ
    jmp .save_pos

.t_minus:
    cmp r14, r13
    jae .t_minus1
    cmp byte [r12 + r14], '-'
    je .t_mm
    cmp byte [r12 + r14], '='
    je .t_meq
.t_minus1:
    mov dword [rbx + VM_TOK_KIND], TOK_MINUS
    jmp .save_pos
.t_mm:
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_MINUSMINUS
    jmp .save_pos
.t_meq:
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_MINUSEQ
    jmp .save_pos

.t_star:
    cmp r14, r13
    jae .t_star1
    cmp byte [r12 + r14], '='
    je .t_seq
.t_star1:
    mov dword [rbx + VM_TOK_KIND], TOK_STAR
    jmp .save_pos
.t_seq:
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_STAREQ
    jmp .save_pos

.t_slash:
    cmp r14, r13
    jae .t_slash1
    cmp byte [r12 + r14], '='
    je .t_sleq
.t_slash1:
    mov dword [rbx + VM_TOK_KIND], TOK_SLASH
    jmp .save_pos
.t_sleq:
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_SLASHEQ
    jmp .save_pos

.t_bang:
    cmp r14, r13
    jae .t_bang1
    cmp byte [r12 + r14], '='
    jne .t_bang1
    inc r14
    cmp r14, r13
    jae .t_neq
    cmp byte [r12 + r14], '='
    jne .t_neq
    inc r14
.t_neq:
    mov dword [rbx + VM_TOK_KIND], TOK_NEQ
    jmp .save_pos
.t_bang1:
    mov dword [rbx + VM_TOK_KIND], TOK_BANG
    jmp .save_pos

.t_eq:
    cmp r14, r13
    jae .t_ass
    cmp byte [r12 + r14], '>'
    je .t_arrow
    cmp byte [r12 + r14], '='
    jne .t_ass
    inc r14
    cmp r14, r13
    jae .t_eq2
    cmp byte [r12 + r14], '='
    jne .t_eq2
    inc r14
.t_eq2:
    mov dword [rbx + VM_TOK_KIND], TOK_EQ
    jmp .save_pos
.t_arrow:
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_BAD
    jmp .save_pos
.t_ass:
    mov dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    jmp .save_pos

.t_lt:
    cmp r14, r13
    jae .t_lt1
    cmp byte [r12 + r14], '='
    jne .t_lt1
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_LE
    jmp .save_pos
.t_lt1:
    mov dword [rbx + VM_TOK_KIND], TOK_LT
    jmp .save_pos

.t_gt:
    cmp r14, r13
    jae .t_gt1
    cmp byte [r12 + r14], '='
    jne .t_gt1
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_GE
    jmp .save_pos
.t_gt1:
    mov dword [rbx + VM_TOK_KIND], TOK_GT
    jmp .save_pos

.t_amp:
    cmp r14, r13
    jae .t_bad
    cmp byte [r12 + r14], '&'
    jne .t_bad
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_AND
    jmp .save_pos

.t_pipe:
    cmp r14, r13
    jae .t_bad
    cmp byte [r12 + r14], '|'
    jne .t_bad
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_OR
    jmp .save_pos

.t_bad:
    mov dword [rbx + VM_TOK_KIND], TOK_BAD
    jmp .save_pos

.lex_num:
    mov r15, r14
    ; Check 0x hex
    cmp byte [r12 + r14], '0'
    jne .dec_num
    lea rcx, [r14 + 1]
    cmp rcx, r13
    jae .dec_num
    movzx eax, byte [r12 + rcx]
    cmp al, 'x'
    je .hex_num
    cmp al, 'X'
    je .hex_num
.dec_num:
    xor rax, rax
.dn_loop:
    cmp r14, r13
    jae .num_done
    movzx ecx, byte [r12 + r14]
    sub ecx, '0'
    cmp ecx, 9
    ja .num_done
    imul rax, 10
    add rax, rcx
    inc r14
    jmp .dn_loop
.hex_num:
    add r14, 2
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    lea rdx, [rbx + VM_TOK_INT]
    call hex_to_u64
    add r14, rax
    mov dword [rbx + VM_TOK_KIND], TOK_INT
    mov rax, r14
    sub rax, r15
    mov [rbx + VM_TOK_LEN], rax
    jmp .save_pos
.num_done:
    mov [rbx + VM_TOK_INT], rax
    mov dword [rbx + VM_TOK_KIND], TOK_INT
    mov rax, r14
    sub rax, r15
    mov [rbx + VM_TOK_LEN], rax
    jmp .save_pos

.lex_str:
    ; Decode string literal with escapes directly into VM arena
    mov r15b, al                ; quote char ('"' or '\'')
    inc r14                     ; skip opening quote
    mov eax, [rbx + VM_ARENA_USED]
    lea r8, [rbx + VM_ARENA_OFF + rax] ; dst start
    xor r9, r9                  ; out_len
    mov r10, VM_ARENA_CAP
    sub r10, rax
    cmp r10, 2
    jb .str_oom
    dec r10                     ; room for NUL
.str_loop:
    cmp r14, r13
    jae .str_unterm
    movzx eax, byte [r12 + r14]
    inc r14
    cmp al, r15b
    je .str_done
    cmp al, '\'
    jne .str_emit
    cmp r14, r13
    jae .str_unterm
    movzx eax, byte [r12 + r14]
    inc r14
    cmp al, 'n'
    jne .esc_t
    mov al, 10
    jmp .str_emit
.esc_t:
    cmp al, 't'
    jne .esc_r
    mov al, 9
    jmp .str_emit
.esc_r:
    cmp al, 'r'
    jne .str_emit
    mov al, 13
.str_emit:
    cmp r9, r10
    jae .str_loop
    mov [r8 + r9], al
    inc r9
    jmp .str_loop
.str_done:
    mov byte [r8 + r9], 0
    lea rax, [r9 + 1]
    add [rbx + VM_ARENA_USED], eax
    mov [rbx + VM_TOK_PTR], r8
    mov [rbx + VM_TOK_LEN], r9
    mov dword [rbx + VM_TOK_KIND], TOK_STR
    jmp .save_pos
.str_unterm:
    mov [rbx + VM_POS], r14
    mov dword [rbx + VM_TOK_KIND], TOK_BAD
    jmp .ret
.str_oom:
    mov rdi, rbx
    lea rsi, [rel err_oom]
    call vm_set_error
    mov dword [rbx + VM_TOK_KIND], TOK_EOF
    jmp .ret

.lex_ident:
    mov r15, r14
    inc r14
.id_loop:
    cmp r14, r13
    jae .id_done
    movzx eax, byte [r12 + r14]
    call is_ident_char
    test eax, eax
    jz .id_done
    inc r14
    jmp .id_loop
.id_done:
    mov r8, r14
    sub r8, r15                 ; ident len
    mov [rbx + VM_TOK_LEN], r8
    mov [rbx + VM_POS], r14

    ; Keyword table lookup
    xor ecx, ecx
    lea r9, [rel kw_table]
.kw_loop:
    cmp ecx, KW_COUNT
    jae .is_ident
    mov rax, rcx
    shl rax, 4
    mov edx, [r9 + rax + 8]     ; kw len
    cmp rdx, r8
    jne .kw_next
    push rcx
    push r8
    push r9
    lea rdi, [r12 + r15]
    mov rsi, r8
    mov rdx, [r9 + rax]
    mov rcx, r8
    call str_eq
    pop r9
    pop r8
    pop rcx
    test eax, eax
    jnz .kw_hit
.kw_next:
    inc ecx
    jmp .kw_loop
.kw_hit:
    mov rax, rcx
    shl rax, 4
    mov eax, [r9 + rax + 12]
    mov [rbx + VM_TOK_KIND], eax
    jmp .ret

.is_ident:
    mov dword [rbx + VM_TOK_KIND], TOK_IDENT
    jmp .ret

.save_pos:
    mov [rbx + VM_POS], r14
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: js_expect(rdi=vm, esi=tok_kind) -> eax = 1 ok, 0 err
; ============================================================================
js_expect:
    cmp [rdi + VM_TOK_KIND], esi
    jne .bad
    call js_lex_next
    mov eax, 1
    ret
.bad:
    lea rsi, [rel err_unexpected]
    call vm_set_error
    xor eax, eax
    ret

; ============================================================================
; Variable & Function Table Helpers
; ============================================================================

; vm_find_var(rdi=vm, rsi=name, rdx=len) -> rax = JsVar* or 0 (searches newest->oldest)
vm_find_var:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, [rbx + VM_VAR_COUNT]
.loop:
    test r14d, r14d
    jz .not_found
    dec r14d
    mov rax, r14
    shl rax, 6                  ; * VAR_SIZE (64)
    lea rcx, [rbx + VM_VARS_OFF + rax]
    cmp [rcx + VAR_NAME_LEN], r13d
    jne .loop
    push rcx
    lea rdi, [rcx + VAR_NAME]
    mov rsi, r13
    mov rdx, r12
    mov rcx, r13
    call str_eq
    pop rcx
    test eax, eax
    jnz .found
    jmp .loop
.found:
    mov rax, rcx
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.not_found:
    xor eax, eax
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_decl_var(rdi=vm, rsi=name, rdx=len, rcx=val_ptr) -> declares in current scope
vm_decl_var:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    cmp r13, 31
    jbe .len_ok
    mov r13, 31
.len_ok:
    ; Check if already declared in current scope
    mov ecx, [rbx + VM_VAR_COUNT]
    mov r8d, [rbx + VM_CALL_DEPTH]
.chk:
    test ecx, ecx
    jz .create
    dec ecx
    mov rax, rcx
    shl rax, 6
    lea r9, [rbx + VM_VARS_OFF + rax]
    cmp [r9 + VAR_SCOPE], r8d
    jb .create
    cmp [r9 + VAR_NAME_LEN], r13d
    jne .chk
    push rcx
    push r8
    push r9
    lea rdi, [r9 + VAR_NAME]
    mov rsi, r13
    mov rdx, r12
    mov rcx, r13
    call str_eq
    pop r9
    pop r8
    pop rcx
    test eax, eax
    jnz .update
    jmp .chk

.create:
    mov eax, [rbx + VM_VAR_COUNT]
    cmp eax, VM_MAX_VARS
    jae .done
    inc dword [rbx + VM_VAR_COUNT]
    shl rax, 6
    lea r9, [rbx + VM_VARS_OFF + rax]
    push r9
    lea rdi, [r9 + VAR_NAME]
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    pop r9
    mov byte [r9 + VAR_NAME + r13], 0
    mov [r9 + VAR_NAME_LEN], r13d
    mov eax, [rbx + VM_CALL_DEPTH]
    mov [r9 + VAR_SCOPE], eax
.update:
    lea rdi, [r9 + VAR_VAL]
    mov rsi, r14
    call val_copy
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_set_var(rdi=vm, rsi=name, rdx=len, rcx=val_ptr)
vm_set_var:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    call vm_find_var
    test rax, rax
    jz .decl_global
    lea rdi, [rax + VAR_VAL]
    mov rsi, r14
    call val_copy
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.decl_global:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call vm_decl_var
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_find_func(rdi=vm, rsi=name, rdx=len) -> rax = fn_idx or -1
vm_find_func:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, [rbx + VM_FN_COUNT]
.loop:
    test r14d, r14d
    jz .not_found
    dec r14d
    imul rax, r14, FN_SIZE
    lea rcx, [rbx + VM_FUNCS_OFF + rax]
    cmp [rcx + FN_NAME_LEN], r13d
    jne .loop
    push rcx
    lea rdi, [rcx + FN_NAME]
    mov rsi, r13
    mov rdx, r12
    mov rcx, r13
    call str_eq
    pop rcx
    test eax, eax
    jnz .found
    jmp .loop
.found:
    mov eax, r14d
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.not_found:
    mov rax, -1
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Style Property JS -> CSS Mapping & Persistence Helper
; ============================================================================
; map_js_style_prop(rdi=name, rsi=len) -> rax=css_name, rdx=css_len
map_js_style_prop:
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi

    lea rdx, [rel s_js_bgColor]
    mov ecx, 15
    call str_eq
    test eax, eax
    jz .m2
    lea rax, [rel s_css_bgColor]
    mov edx, 16
    jmp .ret
.m2:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel s_js_fontWeight]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .m3
    lea rax, [rel s_css_fontWeight]
    mov edx, 11
    jmp .ret
.m3:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel s_js_fontStyle]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .m4
    lea rax, [rel s_css_fontStyle]
    mov edx, 10
    jmp .ret
.m4:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel s_js_textAlign]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .m5
    lea rax, [rel s_css_textAlign]
    mov edx, 10
    jmp .ret
.m5:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel s_js_textDec]
    mov ecx, 14
    call str_eq
    test eax, eax
    jz .m_pass
    lea rax, [rel s_css_textDec]
    mov edx, 15
    jmp .ret
.m_pass:
    mov rax, r12
    mov rdx, r13
.ret:
    pop r13
    pop r12
    ret

; ============================================================================
; LValue Store: js_lval_store(rdi=vm, rsi=lv_ptr, rdx=val_ptr)
; ============================================================================
js_lval_store:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1088               ; [rsp..1023]=style scratch, [rsp+1024]=sptr, [rsp+1032]=slen, [rsp+1040]=oldp, [rsp+1048]=oldl
    mov rbx, rdi                ; vm
    mov r12, rsi                ; lv
    mov r13, rdx                ; val

    cmp dword [rbx + VM_SKIPPING], 0
    jne .done
    cmp dword [rbx + VM_ERROR], 0
    jne .done

    mov eax, [r12 + LV_KIND]
    cmp eax, LV_VAR
    je .st_var
    cmp eax, LV_DOC_TITLE
    je .st_title
    cmp eax, LV_NODE_PROP
    je .st_node_prop
    cmp eax, LV_STYLE_PROP
    je .st_style_prop
    mov rdi, rbx
    lea rsi, [rel err_lval]
    call vm_set_error
    jmp .done

.st_var:
    mov rdi, rbx
    mov rsi, [r12 + LV_NAME_PTR]
    mov rdx, [r12 + LV_NAME_LEN]
    mov rcx, r13
    call vm_set_var
    jmp .done

.st_title:
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 1024]
    lea rcx, [rsp + 1032]
    call val_to_str
    mov r14, [rbx + VM_DOC]
    lea rdi, [r14 + DOC_ARENA]
    mov rsi, [rsp + 1024]
    mov rdx, [rsp + 1032]
    call arena_strdup
    test rax, rax
    jz .done
    mov [r14 + DOC_TITLE_PTR], rax
    mov eax, [rsp + 1032]
    mov [r14 + DOC_TITLE_LEN], eax
    mov dword [r14 + DOC_DIRTY], 1
    jmp .done

.st_node_prop:
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 1024]
    lea rcx, [rsp + 1032]
    call val_to_str
    mov r14, [rbx + VM_DOC]
    mov r15d, [r12 + LV_NODE_IDX]

    ; textContent
    mov rdi, [r12 + LV_NAME_PTR]
    mov rsi, [r12 + LV_NAME_LEN]
    lea rdx, [rel s_textContent]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .np_inner
    mov rdi, r14
    mov esi, r15d
    mov rdx, [rsp + 1024]
    mov rcx, [rsp + 1032]
    call dom_set_text_content
    jmp .done

.np_inner:
    mov rdi, [r12 + LV_NAME_PTR]
    mov rsi, [r12 + LV_NAME_LEN]
    lea rdx, [rel s_innerHTML]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .np_val
    mov rdi, r14
    mov esi, r15d
    mov rdx, [rsp + 1024]
    mov rcx, [rsp + 1032]
    call dom_set_inner_html
    jmp .done

.np_val:
    mov rdi, [r12 + LV_NAME_PTR]
    mov rsi, [r12 + LV_NAME_LEN]
    lea rdx, [rel s_value]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .np_id
    ; Update NODE_INPUT_BUF/LEN if present, plus 'value' attr
    mov rax, [r14 + DOC_NODES_PTR]
    movsxd rcx, r15d
    shl rcx, 7
    lea rax, [rax + rcx]
    mov rdi, [rax + NODE_INPUT_BUF]
    test rdi, rdi
    jz .np_val_attr
    mov rdx, [rsp + 1032]
    cmp rdx, 255
    jbe .np_vl_ok
    mov rdx, 255
.np_vl_ok:
    push rax
    push rdx
    mov rsi, [rsp + 1024 + 16]
    call mem_copy
    pop rdx
    pop rax
    mov rdi, [rax + NODE_INPUT_BUF]
    mov byte [rdi + rdx], 0
    mov [rax + NODE_INPUT_LEN], edx
.np_val_attr:
    mov rdi, r14
    mov esi, r15d
    lea rdx, [rel s_value]
    mov ecx, 5
    mov r8, [rsp + 1024]
    mov r9, [rsp + 1032]
    call dom_set_attr
    mov dword [r14 + DOC_DIRTY], 1
    jmp .done

.np_id:
    mov rdi, [r12 + LV_NAME_PTR]
    mov rsi, [r12 + LV_NAME_LEN]
    lea rdx, [rel s_id]
    mov ecx, 2
    call str_eq
    test eax, eax
    jz .np_cls
    mov rdi, r14
    mov esi, r15d
    lea rdx, [rel s_id]
    mov ecx, 2
    mov r8, [rsp + 1024]
    mov r9, [rsp + 1032]
    call dom_set_attr
    mov dword [r14 + DOC_DIRTY], 1
    jmp .done

.np_cls:
    mov rdi, [r12 + LV_NAME_PTR]
    mov rsi, [r12 + LV_NAME_LEN]
    lea rdx, [rel s_className]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .done
    mov rdi, r14
    mov esi, r15d
    lea rdx, [rel s_class]
    mov ecx, 5
    mov r8, [rsp + 1024]
    mov r9, [rsp + 1032]
    call dom_set_attr
    mov dword [r14 + DOC_DIRTY], 1
    jmp .done

.st_style_prop:
    ; Convert RHS to string, apply via css_parse_inline_prop, AND persist into inline 'style' attr!
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 1024]       ; val_ptr
    lea rcx, [rsp + 1032]       ; val_len
    call val_to_str

    mov rdi, [r12 + LV_NAME_PTR]
    mov rsi, [r12 + LV_NAME_LEN]
    call map_js_style_prop      ; rax=css_prop, rdx=css_len
    mov [rsp + 1056], rax
    mov [rsp + 1064], rdx

    mov r14, [rbx + VM_DOC]
    mov r15d, [r12 + LV_NODE_IDX]
    mov rax, [r14 + DOC_NODES_PTR]
    movsxd rcx, r15d
    shl rcx, 7
    lea rdi, [rax + rcx]        ; node_ptr
    mov rsi, [rsp + 1056]
    mov rdx, [rsp + 1064]
    mov rcx, [rsp + 1024]
    mov r8, [rsp + 1032]
    call css_parse_inline_prop

    ; Persist in inline style="..." attribute so css_apply_document preserves it
    mov qword [rsp + 1040], 0
    mov qword [rsp + 1048], 0
    mov rdi, r14
    mov esi, r15d
    lea rdx, [rel s_style]
    mov ecx, 5
    lea r8, [rsp + 1040]
    lea r9, [rsp + 1048]
    call dom_get_attr

    xor r8, r8                  ; out_pos in [rsp..rsp+1023]
    mov rdx, [rsp + 1048]
    test rdx, rdx
    jz .sp_prop
    cmp rdx, 800
    jbe .sp_old_ok
    mov rdx, 800
.sp_old_ok:
    mov rdi, rsp
    mov rsi, [rsp + 1040]
    push rdx
    call mem_copy
    pop r8
    mov byte [rsp + r8], ';'
    inc r8
.sp_prop:
    mov rdx, [rsp + 1064]
    lea rcx, [r8 + rdx + 2]
    cmp rcx, 1020
    ja .sp_set
    lea rdi, [rsp + r8]
    mov rsi, [rsp + 1056]
    push r8
    push rdx
    call mem_copy
    pop rdx
    pop r8
    add r8, rdx
    mov byte [rsp + r8], ':'
    inc r8
    mov rdx, [rsp + 1032]
    mov rcx, 1020
    sub rcx, r8
    cmp rdx, rcx
    cmova rdx, rcx
    lea rdi, [rsp + r8]
    mov rsi, [rsp + 1024]
    push r8
    push rdx
    call mem_copy
    pop rdx
    pop r8
    add r8, rdx
.sp_set:
    mov rdi, r14
    mov esi, r15d
    lea rdx, [rel s_style]
    mov ecx, 5
    mov r9, r8
    mov r8, rsp
    call dom_set_attr
    mov dword [r14 + DOC_DIRTY], 1

.done:
    add rsp, 1088
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Function Execution: js_call_fn(rdi=vm, esi=fn_idx, rdx=args_arr, ecx=argc, r8=out_val)
; ============================================================================
js_call_fn:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Save caller VM execution state (64 bytes) + JIT int64 args/ret (48 bytes)
    sub rsp, 128
    mov rbx, rdi                ; vm
    mov r12d, esi               ; fn_idx
    mov r13, rdx                ; args_arr
    mov r14d, ecx               ; argc
    mov r15, r8                 ; out_val

    mov rdi, r15
    call val_set_null

    cmp r12d, 0
    jl .done
    cmp r12d, [rbx + VM_FN_COUNT]
    jae .done
    cmp dword [rbx + VM_CALL_DEPTH], VM_MAX_DEPTH
    jb .depth_ok
    mov rdi, rbx
    lea rsi, [rel err_depth]
    call vm_set_error
    jmp .done

.depth_ok:
    ; Fast-path: pure-ASM W^X x86-64 JIT execution when enabled and all args are int/bool
    cmp dword [rel g_js_jit_enabled], 0
    je .interp_exec
    cmp r14d, 4
    ja .interp_exec
    xor ecx, ecx
.jit_arg_chk:
    cmp ecx, r14d
    jae .jit_try
    imul rax, rcx, VAL_SIZE
    mov edx, [r13 + rax + VAL_TYPE]
    cmp edx, JVT_INT
    je .jit_arg_ok
    cmp edx, JVT_BOOL
    jne .interp_exec
.jit_arg_ok:
    mov rdx, [r13 + rax + VAL_DATA]
    mov [rsp + 72 + rcx * 8], rdx
    inc ecx
    jmp .jit_arg_chk
.jit_try:
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rsp + 72]         ; int64 args[4]
    mov ecx, r14d
    lea r8, [rsp + 104]         ; out_ret_i64
    call js_jit_call_fn
    test rax, rax
    jnz .interp_exec
    mov dword [rbx + VM_JIT_USED], 1
    mov dword [rel g_js_jit_used], 1
    mov dword [r15 + VAL_TYPE], JVT_INT
    mov rax, [rsp + 104]
    mov [r15 + VAL_DATA], rax
    mov qword [r15 + VAL_LEN], 0
    jmp .done

.interp_exec:
    ; Save VM cursor, token, var_count, returning, ret_val
    mov rax, [rbx + VM_SRC]
    mov [rsp], rax
    mov rax, [rbx + VM_SRC_LEN]
    mov [rsp + 8], rax
    mov rax, [rbx + VM_POS]
    mov [rsp + 16], rax
    mov eax, [rbx + VM_TOK_KIND]
    mov [rsp + 24], eax
    mov eax, [rbx + VM_VAR_COUNT]
    mov [rsp + 28], eax
    mov rax, [rbx + VM_TOK_PTR]
    mov [rsp + 32], rax
    mov rax, [rbx + VM_TOK_LEN]
    mov [rsp + 40], rax
    mov rax, [rbx + VM_TOK_INT]
    mov [rsp + 48], rax
    mov eax, [rbx + VM_RETURNING]
    mov [rsp + 56], eax

    inc dword [rbx + VM_CALL_DEPTH]

    ; Bind parameters as local variables
    imul rax, r12, FN_SIZE
    lea r8, [rbx + VM_FUNCS_OFF + rax] ; fn_ptr
    mov [rsp + 64], r8
    xor r9d, r9d                ; i = 0
.bind_params:
    cmp r9d, [r8 + FN_PARAM_COUNT]
    jae .run_body
    imul rax, r9, 16
    lea rsi, [r8 + FN_PARAMS + rax]
    push r8
    push r9
    mov rdi, rsi
    call str_len
    mov rdx, rax                ; param_len
    pop r9
    pop r8
    imul rax, r9, 16
    lea rsi, [r8 + FN_PARAMS + rax]
    cmp r9d, r14d
    jae .param_undef
    imul rax, r9, VAL_SIZE
    lea rcx, [r13 + rax]
    jmp .do_bind
.param_undef:
    lea rcx, [rbx + VM_RET_VAL]
    push rsi
    push rdx
    push r8
    push r9
    mov rdi, rcx
    call val_set_null
    pop r9
    pop r8
    pop rdx
    pop rsi
    lea rcx, [rbx + VM_RET_VAL]
.do_bind:
    push r8
    push r9
    mov rdi, rbx
    call vm_decl_var
    pop r9
    pop r8
    inc r9d
    jmp .bind_params

.run_body:
    mov r8, [rsp + 64]
    mov rax, [r8 + FN_BODY_PTR]
    mov [rbx + VM_SRC], rax
    mov rax, [r8 + FN_BODY_LEN]
    mov [rbx + VM_SRC_LEN], rax
    mov qword [rbx + VM_POS], 0
    mov dword [rbx + VM_RETURNING], 0
    lea rdi, [rbx + VM_RET_VAL]
    call val_set_null

    mov rdi, rbx
    call js_lex_next
.body_loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .body_end
    cmp dword [rbx + VM_ERROR], 0
    jne .body_end
    cmp dword [rbx + VM_RETURNING], 0
    jne .body_end
    mov rdi, rbx
    call js_parse_stmt
    jmp .body_loop

.body_end:
    mov rdi, r15
    lea rsi, [rbx + VM_RET_VAL]
    call val_copy

    ; Restore caller VM state
    dec dword [rbx + VM_CALL_DEPTH]
    mov eax, [rsp + 28]
    mov [rbx + VM_VAR_COUNT], eax
    mov rax, [rsp]
    mov [rbx + VM_SRC], rax
    mov rax, [rsp + 8]
    mov [rbx + VM_SRC_LEN], rax
    mov rax, [rsp + 16]
    mov [rbx + VM_POS], rax
    mov eax, [rsp + 24]
    mov [rbx + VM_TOK_KIND], eax
    mov rax, [rsp + 32]
    mov [rbx + VM_TOK_PTR], rax
    mov rax, [rsp + 40]
    mov [rbx + VM_TOK_LEN], rax
    mov rax, [rsp + 48]
    mov [rbx + VM_TOK_INT], rax
    mov eax, [rsp + 56]
    mov [rbx + VM_RETURNING], eax

.done:
    add rsp, 128
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: js_parse_func_lit(rdi=vm, rsi=out_val, edx=allow_name)
; Parses "[name](p1, p2) { body }" after KW_FUNCTION has been consumed.
; Registers JsFunc and sets out_val = JVT_FN(fn_idx).
; ============================================================================
js_parse_func_lit:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48                 ; [rsp]=name_ptr, [rsp+8]=name_len, [rsp+16]=fn_idx, [rsp+24]=body_start
    mov rbx, rdi                ; vm
    mov r12, rsi                ; out_val
    mov qword [rsp], 0
    mov qword [rsp + 8], 0

    mov rdi, r12
    call val_set_null

    ; Optional function name
    cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    jne .params
    mov rax, [rbx + VM_TOK_PTR]
    mov [rsp], rax
    mov rax, [rbx + VM_TOK_LEN]
    mov [rsp + 8], rax
    mov rdi, rbx
    call js_lex_next

.params:
    mov rdi, rbx
    mov esi, TOK_LPAREN
    call js_expect
    test eax, eax
    jz .done

    ; Allocate JsFunc slot (if not skipping)
    mov eax, [rbx + VM_FN_COUNT]
    cmp eax, VM_MAX_FUNCS
    jae .oom_fn
    mov [rsp + 16], eax
    cmp dword [rbx + VM_SKIPPING], 0
    jne .skip_param_alloc
    inc dword [rbx + VM_FN_COUNT]
    imul rcx, rax, FN_SIZE
    lea r13, [rbx + VM_FUNCS_OFF + rcx]
    mov rdi, r13
    mov esi, FN_SIZE
    call mem_zero
    ; Copy name
    mov rdx, [rsp + 8]
    test rdx, rdx
    jz .p_loop
    cmp rdx, 31
    jbe .fn_nl_ok
    mov rdx, 31
.fn_nl_ok:
    mov [r13 + FN_NAME_LEN], edx
    lea rdi, [r13 + FN_NAME]
    mov rsi, [rsp]
    call mem_copy
    jmp .p_loop
.skip_param_alloc:
    xor r13, r13

.p_loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    je .p_end
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .bad_fn
    cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    jne .bad_fn
    test r13, r13
    jz .p_adv
    mov eax, [r13 + FN_PARAM_COUNT]
    cmp eax, FN_MAX_PARAMS
    jae .p_adv
    inc dword [r13 + FN_PARAM_COUNT]
    imul rcx, rax, 16
    mov rdx, [rbx + VM_TOK_LEN]
    cmp rdx, 15
    jbe .pl_ok
    mov rdx, 15
.pl_ok:
    lea rdi, [r13 + FN_PARAMS + rcx]
    mov rsi, [rbx + VM_TOK_PTR]
    push rdi
    push rdx
    call mem_copy
    pop rdx
    pop rdi
    mov byte [rdi + rdx], 0
.p_adv:
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    jne .p_loop
    mov rdi, rbx
    call js_lex_next
    jmp .p_loop

.p_end:
    mov rdi, rbx
    mov esi, TOK_RPAREN
    call js_expect
    test eax, eax
    jz .done

    ; Must see '{' — capture raw body bytes between matching '{' and '}'
    cmp dword [rbx + VM_TOK_KIND], TOK_LBRACE
    jne .bad_fn
    mov r14, [rbx + VM_POS]     ; byte right after '{'
    mov [rsp + 24], r14
    mov r15, [rbx + VM_SRC]
    mov r8, [rbx + VM_SRC_LEN]
    mov ecx, 1                  ; brace depth
.scan_body:
    cmp r14, r8
    jae .bad_fn
    movzx eax, byte [r15 + r14]
    cmp al, '"'
    je .sb_str
    cmp al, "'"
    je .sb_str
    cmp al, '/'
    je .sb_cmt
    cmp al, '{'
    jne .sb_rb
    inc ecx
    inc r14
    jmp .scan_body
.sb_rb:
    cmp al, '}'
    jne .sb_inc
    dec ecx
    jz .sb_found
    inc r14
    jmp .scan_body
.sb_str:
    mov dl, al
    inc r14
.sbs_l:
    cmp r14, r8
    jae .bad_fn
    movzx eax, byte [r15 + r14]
    inc r14
    cmp al, '\'
    jne .sbs_q
    inc r14
    jmp .sbs_l
.sbs_q:
    cmp al, dl
    jne .sbs_l
    jmp .scan_body
.sb_cmt:
    lea rdx, [r14 + 1]
    cmp rdx, r8
    jae .sb_inc
    cmp byte [r15 + rdx], '/'
    je .sbc_line
    cmp byte [r15 + rdx], '*'
    je .sbc_blk
    jmp .sb_inc
.sbc_line:
    add r14, 2
.sbcl:
    cmp r14, r8
    jae .scan_body
    cmp byte [r15 + r14], 10
    je .sb_inc
    inc r14
    jmp .sbcl
.sbc_blk:
    add r14, 2
.sbcb:
    lea rdx, [r14 + 1]
    cmp rdx, r8
    jae .bad_fn
    cmp byte [r15 + r14], '*'
    jne .sbcb_i
    cmp byte [r15 + rdx], '/'
    jne .sbcb_i
    add r14, 2
    jmp .scan_body
.sbcb_i:
    inc r14
    jmp .sbcb
.sb_inc:
    inc r14
    jmp .scan_body

.sb_found:
    ; Body is [rsp+24] .. r14
    mov rdx, r14
    sub rdx, [rsp + 24]
    lea rax, [r14 + 1]
    mov [rbx + VM_POS], rax     ; position past '}'

    test r13, r13
    jz .fn_next_tok
    mov rsi, [rsp + 24]
    add rsi, r15
    push rdx
    mov rdi, rbx
    call vm_arena_strdup
    pop rdx
    mov [r13 + FN_BODY_PTR], rax
    mov [r13 + FN_BODY_LEN], rdx

    mov dword [r12 + VAL_TYPE], JVT_FN
    mov eax, [rsp + 16]
    mov [r12 + VAL_DATA], rax
    mov qword [r12 + VAL_LEN], 0

    ; If named function, bind variable too so closures/refs work
    cmp qword [rsp + 8], 0
    je .fn_next_tok
    mov rdi, rbx
    mov rsi, [rsp]
    mov rdx, [rsp + 8]
    mov rcx, r12
    call vm_decl_var

.fn_next_tok:
    mov rdi, rbx
    call js_lex_next
    jmp .done

.oom_fn:
    mov rdi, rbx
    lea rsi, [rel err_oom]
    call vm_set_error
    jmp .done
.bad_fn:
    mov rdi, rbx
    lea rsi, [rel err_unexpected]
    call vm_set_error
.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Expression Parser (Recursive Descent)
; Signature: js_parse_*(rdi=vm, rsi=out_val)
; ============================================================================

; Primary expressions
js_parse_primary:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi

    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov rdi, r12
    call val_set_null

    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_INT
    je .p_int
    cmp eax, TOK_STR
    je .p_str
    cmp eax, KW_TRUE
    je .p_true
    cmp eax, KW_FALSE
    je .p_false
    cmp eax, KW_NULL
    je .p_null
    cmp eax, KW_UNDEFINED
    je .p_null
    cmp eax, TOK_LPAREN
    je .p_paren
    cmp eax, KW_FUNCTION
    je .p_func
    cmp eax, TOK_IDENT
    je .p_ident

    mov rdi, rbx
    lea rsi, [rel err_syntax]
    call vm_set_error
    jmp .done

.p_int:
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov rax, [rbx + VM_TOK_INT]
    mov [r12 + VAL_DATA], rax
    mov rdi, rbx
    call js_lex_next
    jmp .done

.p_str:
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov rax, [rbx + VM_TOK_PTR]
    mov [r12 + VAL_DATA], rax
    mov rax, [rbx + VM_TOK_LEN]
    mov [r12 + VAL_LEN], rax
    mov rdi, rbx
    call js_lex_next
    jmp .done

.p_true:
    mov dword [r12 + VAL_TYPE], JVT_BOOL
    mov qword [r12 + VAL_DATA], 1
    mov rdi, rbx
    call js_lex_next
    jmp .done

.p_false:
    mov dword [r12 + VAL_TYPE], JVT_BOOL
    mov qword [r12 + VAL_DATA], 0
    mov rdi, rbx
    call js_lex_next
    jmp .done

.p_null:
    mov rdi, rbx
    call js_lex_next
    jmp .done

.p_paren:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_expr
    mov rdi, rbx
    mov esi, TOK_RPAREN
    call js_expect
    jmp .done

.p_func:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    mov edx, 1
    call js_parse_func_lit
    jmp .done

.p_ident:
    mov r13, [rbx + VM_TOK_PTR]
    mov r14, [rbx + VM_TOK_LEN]
    mov rdi, rbx
    call js_lex_next

    ; Check built-in objects: document, console
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_document]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .chk_console
    mov dword [r12 + VAL_TYPE], JVT_OBJ
    mov qword [r12 + VAL_DATA], OBJ_DOCUMENT
    jmp .done

.chk_console:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_console]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .chk_jit_bench
    mov dword [r12 + VAL_TYPE], JVT_OBJ
    mov qword [r12 + VAL_DATA], OBJ_CONSOLE
    jmp .done

.chk_jit_bench:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_jit_bench_fn]
    mov ecx, 18
    call str_eq
    test eax, eax
    jz .lookup_var
    mov dword [r12 + VAL_TYPE], JVT_OBJ
    mov qword [r12 + VAL_DATA], OBJ_JIT_BENCH
    jmp .done

.lookup_var:
    ; Record variable as valid LValue
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_VAR
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14

    cmp dword [rbx + VM_SKIPPING], 0
    jne .done

    mov rdi, rbx
    mov rsi, r13
    mov rdx, r14
    call vm_find_var
    test rax, rax
    jz .chk_fn_name
    mov rdi, r12
    lea rsi, [rax + VAR_VAL]
    call val_copy
    jmp .done

.chk_fn_name:
    mov rdi, rbx
    mov rsi, r13
    mov rdx, r14
    call vm_find_func
    test rax, rax
    js .done
    mov dword [r12 + VAL_TYPE], JVT_FN
    mov [r12 + VAL_DATA], rax

.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Postfix expressions: member access (.prop), calls (args...), postfix ++/--
; ============================================================================
; Stack frame:
;   [rsp..191]: args[8] (8 * 24 = 192)
;   [rsp+192..215]: obj_val (24)
;   [rsp+216..239]: saved_lv (24)
;   [rsp+240]: method_name_ptr
;   [rsp+248]: method_name_len
;   [rsp+256]: arg_count
;   [rsp+264..327]: tmp_str_buf / out_ptr / out_len (64)
;   [rsp+328..1351]: scratch 1024 bytes for textContent/outerHTML
%define PF_ARGS     0
%define PF_OBJ      192
%define PF_LV       216
%define PF_MPTR     240
%define PF_MLEN     248
%define PF_ARGC     256
%define PF_P1       264
%define PF_L1       272
%define PF_P2       280
%define PF_L2       288
%define PF_SCRATCH  328
%define PF_FRAME    1360

js_parse_postfix:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, PF_FRAME
    mov rbx, rdi                ; vm
    mov r12, rsi                ; out_val

    call js_parse_primary

.loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_DOT
    je .do_dot
    cmp eax, TOK_LPAREN
    je .do_call
    cmp eax, TOK_PLUSPLUS
    je .do_post_inc
    cmp eax, TOK_MINUSMINUS
    je .do_post_dec
    jmp .done

.do_post_inc:
    mov r13d, 1
    jmp .post_incdec
.do_post_dec:
    mov r13d, -1
.post_incdec:
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    ; Copy LV
    lea rdi, [rsp + PF_LV]
    lea rsi, [rbx + VM_LAST_LV]
    call val_copy
    ; Old value -> r12 (keep as result!), new value -> PF_OBJ
    mov rdi, r12
    call val_to_int
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    movsxd r13, r13d
    add rax, r13
    mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_INT
    mov [rsp + PF_OBJ + VAL_DATA], rax
    mov rdi, rbx
    lea rsi, [rsp + PF_LV]
    lea rdx, [rsp + PF_OBJ]
    call js_lval_store
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    jmp .loop

.do_dot:
    ; Save base object value
    lea rdi, [rsp + PF_OBJ]
    mov rsi, r12
    call val_copy

    mov rdi, rbx
    call js_lex_next            ; consume '.'
    ; Property name: accept TOK_IDENT or any KW_*
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_IDENT
    je .got_prop
    cmp eax, KW_LET
    jb .bad_dot
    cmp eax, KW_UNSUP
    jbe .got_prop
.bad_dot:
    mov rdi, rbx
    lea rsi, [rel err_unexpected]
    call vm_set_error
    jmp .done

.got_prop:
    mov r13, [rbx + VM_TOK_PTR]
    mov r14, [rbx + VM_TOK_LEN]
    mov [rsp + PF_MPTR], r13
    mov [rsp + PF_MLEN], r14
    mov rdi, rbx
    call js_lex_next

    ; If immediately followed by '(', handle as method call!
    cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    je .do_method_call

    ; Property GET (and set VM_LAST_LV for potential assignment!)
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov rdi, r12
    call val_set_null

    mov eax, [rsp + PF_OBJ + VAL_TYPE]
    cmp eax, JVT_OBJ
    je .get_obj_prop
    cmp eax, JVT_NODE
    je .get_node_prop
    cmp eax, JVT_STR
    je .get_str_prop
    jmp .loop

.get_str_prop:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_length]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .loop
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov rax, [rsp + PF_OBJ + VAL_LEN]
    mov [r12 + VAL_DATA], rax
    jmp .loop

.get_obj_prop:
    mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp rax, OBJ_DOCUMENT
    je .get_doc_prop
    cmp rax, OBJ_STYLE
    je .get_style_prop
    jmp .loop

.get_doc_prop:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_title]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .loop
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_DOC_TITLE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    mov r15, [rbx + VM_DOC]
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov rax, [r15 + DOC_TITLE_PTR]
    test rax, rax
    jnz .dt_ok
    lea rax, [rel s_sp]
.dt_ok:
    mov [r12 + VAL_DATA], rax
    mov eax, [r15 + DOC_TITLE_LEN]
    mov [r12 + VAL_LEN], rax
    jmp .loop

.get_style_prop:
    mov r15d, [rsp + PF_OBJ + VAL_EXTRA] ; node_idx
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_STYLE_PROP
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop

    mov r8, [rbx + VM_DOC]
    mov rax, [r8 + DOC_NODES_PTR]
    movsxd rcx, r15d
    shl rcx, 7
    lea r8, [rax + rcx]         ; node_ptr

    ; style.display
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_js_display]
    mov ecx, 7
    push r8
    call str_eq
    pop r8
    test eax, eax
    jz .gs_color
    movzx eax, byte [r8 + NODE_STYLE_DISPLAY]
    cmp eax, DISPLAY_NONE
    je .gd_none
    cmp eax, DISPLAY_BLOCK
    je .gd_blk
    cmp eax, DISPLAY_INLINE
    je .gd_inl
    cmp eax, DISPLAY_FLEX
    je .gd_flex
    lea rax, [rel s_disp_ib]
    mov ecx, 12
    jmp .gd_set
.gd_flex:
    lea rax, [rel s_disp_flex]
    mov ecx, 4
    jmp .gd_set
.gd_none:
    lea rax, [rel s_disp_none]
    mov ecx, 4
    jmp .gd_set
.gd_blk:
    lea rax, [rel s_disp_block]
    mov ecx, 5
    jmp .gd_set
.gd_inl:
    lea rax, [rel s_disp_inline]
    mov ecx, 6
.gd_set:
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov [r12 + VAL_LEN], rcx
    jmp .loop

.gs_color:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_js_color]
    mov ecx, 5
    push r8
    call str_eq
    pop r8
    test eax, eax
    jz .gs_bg
    mov edi, [r8 + NODE_STYLE_FG]
    and edi, 0xFFFFFF
    jmp .fmt_hex_col
.gs_bg:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_js_bgColor]
    mov ecx, 15
    push r8
    call str_eq
    pop r8
    test eax, eax
    jz .loop
    mov edi, [r8 + NODE_STYLE_BG]
    and edi, 0xFFFFFF
.fmt_hex_col:
    mov byte [rsp + PF_SCRATCH], '#'
    lea rsi, [rsp + PF_SCRATCH + 1]
    mov edx, 6
    call u64_to_hex
    mov rdi, rbx
    lea rsi, [rsp + PF_SCRATCH]
    mov edx, 7
    call vm_arena_strdup
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov qword [r12 + VAL_LEN], 7
    jmp .loop

.get_node_prop:
    mov r15d, [rsp + PF_OBJ + VAL_DATA] ; node_idx
    ; Check el.style -> OBJ_STYLE
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_style]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .gn_lval
    mov dword [r12 + VAL_TYPE], JVT_OBJ
    mov [r12 + VAL_EXTRA], r15d
    mov qword [r12 + VAL_DATA], OBJ_STYLE
    jmp .loop

.gn_lval:
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NODE_PROP
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop

    ; textContent
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_textContent]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .gn_inner
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    lea rdx, [rsp + PF_SCRATCH]
    mov ecx, 1024
    call dom_get_text_content
    push rax
    mov rdi, rbx
    lea rsi, [rsp + PF_SCRATCH + 8]
    mov rdx, rax
    call vm_arena_strdup
    pop rcx
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov [r12 + VAL_LEN], rcx
    jmp .loop

.gn_inner:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_innerHTML]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .gn_value
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    lea rdx, [rsp + PF_SCRATCH]
    mov ecx, 1024
    call dom_get_outer_html
    push rax
    mov rdi, rbx
    lea rsi, [rsp + PF_SCRATCH + 8]
    mov rdx, rax
    call vm_arena_strdup
    pop rcx
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov [r12 + VAL_LEN], rcx
    jmp .loop

.gn_value:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_value]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .gn_id
    mov r8, [rbx + VM_DOC]
    mov rax, [r8 + DOC_NODES_PTR]
    movsxd rcx, r15d
    shl rcx, 7
    mov rdx, [rax + rcx + NODE_INPUT_BUF]
    test rdx, rdx
    jz .gn_val_attr
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rdx
    mov eax, [rax + rcx + NODE_INPUT_LEN]
    mov [r12 + VAL_LEN], rax
    jmp .loop
.gn_val_attr:
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    lea rdx, [rel s_value]
    mov ecx, 5
    lea r8, [rsp + PF_P1]
    lea r9, [rsp + PF_L1]
    call dom_get_attr
    test eax, eax
    jz .loop
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov rax, [rsp + PF_P1]
    mov [r12 + VAL_DATA], rax
    mov rax, [rsp + PF_L1]
    mov [r12 + VAL_LEN], rax
    jmp .loop

.gn_id:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_id]
    mov ecx, 2
    call str_eq
    test eax, eax
    jz .gn_cls
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    lea rdx, [rel s_id]
    mov ecx, 2
    lea r8, [rsp + PF_P1]
    lea r9, [rsp + PF_L1]
    call dom_get_attr
    test eax, eax
    jz .loop
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov rax, [rsp + PF_P1]
    mov [r12 + VAL_DATA], rax
    mov rax, [rsp + PF_L1]
    mov [r12 + VAL_LEN], rax
    jmp .loop

.gn_cls:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_className]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .loop
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    lea rdx, [rel s_class]
    mov ecx, 5
    lea r8, [rsp + PF_P1]
    lea r9, [rsp + PF_L1]
    call dom_get_attr
    test eax, eax
    jz .loop
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov rax, [rsp + PF_P1]
    mov [r12 + VAL_DATA], rax
    mov rax, [rsp + PF_L1]
    mov [r12 + VAL_LEN], rax
    jmp .loop

; --- Method call: obj.method(args...) ---
.do_method_call:
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov rdi, r12
    call val_set_null
    call .parse_arg_list
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop

    mov r13, [rsp + PF_MPTR]
    mov r14, [rsp + PF_MLEN]
    mov eax, [rsp + PF_OBJ + VAL_TYPE]
    cmp eax, JVT_OBJ
    je .mc_obj
    cmp eax, JVT_NODE
    je .mc_node
    jmp .loop

.mc_obj:
    mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp rax, OBJ_CONSOLE
    je .mc_console
    cmp rax, OBJ_DOCUMENT
    je .mc_document
    jmp .loop

.mc_console:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_log]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .loop
    ; Write space-separated stringified args + '\n' to STDERR_FD
    xor r15d, r15d
.cl_loop:
    cmp r15, [rsp + PF_ARGC]
    jae .cl_nl
    test r15d, r15d
    jz .cl_no_sp
    mov edi, STDERR_FD
    lea rsi, [rel s_sp]
    mov edx, 1
    call sys_write_all
.cl_no_sp:
    imul rax, r15, VAL_SIZE
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS + rax]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str
    mov edi, STDERR_FD
    mov rsi, [rsp + PF_P1]
    mov rdx, [rsp + PF_L1]
    call sys_write_all
    inc r15d
    jmp .cl_loop
.cl_nl:
    mov edi, STDERR_FD
    lea rsi, [rel s_nl]
    mov edx, 1
    call sys_write_all
    jmp .loop

.mc_document:
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    ; Stringify arg0
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str

    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_getElementById]
    mov ecx, 14
    call str_eq
    test eax, eax
    jz .mc_qsel
    mov rdi, [rbx + VM_DOC]
    mov rsi, [rsp + PF_P1]
    mov rdx, [rsp + PF_L1]
    call dom_get_by_id
    test rax, rax
    js .loop
    mov dword [r12 + VAL_TYPE], JVT_NODE
    mov [r12 + VAL_DATA], rax
    jmp .loop

.mc_qsel:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_querySelector]
    mov ecx, 13
    call str_eq
    test eax, eax
    jz .loop
    mov rdi, [rbx + VM_DOC]
    mov rsi, [rsp + PF_P1]
    mov rdx, [rsp + PF_L1]
    call dom_query_selector
    test rax, rax
    js .loop
    mov dword [r12 + VAL_TYPE], JVT_NODE
    mov [r12 + VAL_DATA], rax
    jmp .loop

.mc_node:
    mov r15d, [rsp + PF_OBJ + VAL_DATA] ; node_idx
    ; setAttribute(name, val)
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_setAttribute]
    mov ecx, 12
    call str_eq
    test eax, eax
    jz .mc_getattr
    cmp qword [rsp + PF_ARGC], 2
    jb .loop
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS + VAL_SIZE]
    lea rdx, [rsp + PF_P2]
    lea rcx, [rsp + PF_L2]
    call val_to_str
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    mov rdx, [rsp + PF_P1]
    mov rcx, [rsp + PF_L1]
    mov r8, [rsp + PF_P2]
    mov r9, [rsp + PF_L2]
    call dom_set_attr
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    jmp .loop

.mc_getattr:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_getAttribute]
    mov ecx, 12
    call str_eq
    test eax, eax
    jz .mc_addlst
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    mov rdx, [rsp + PF_P1]
    mov rcx, [rsp + PF_L1]
    lea r8, [rsp + PF_P2]
    lea r9, [rsp + PF_L2]
    call dom_get_attr
    test eax, eax
    jz .loop
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov rax, [rsp + PF_P2]
    mov [r12 + VAL_DATA], rax
    mov rax, [rsp + PF_L2]
    mov [r12 + VAL_LEN], rax
    jmp .loop

.mc_addlst:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_addEventListener]
    mov ecx, 16
    call str_eq
    test eax, eax
    jz .loop
    cmp qword [rsp + PF_ARGC], 2
    jb .loop
    ; Check arg0 == "click" and arg1 is JVT_FN
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    lea rdx, [rel s_click]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jz .loop
    cmp dword [rsp + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FN
    jne .loop
    mov eax, [rbx + VM_LST_COUNT]
    cmp eax, VM_MAX_LSTS
    jae .loop
    inc dword [rbx + VM_LST_COUNT]
    lea rcx, [rbx + VM_LSTS_OFF + rax * 8]
    mov [rcx + LST_NODE_IDX], r15d
    mov edx, [rsp + PF_ARGS + VAL_SIZE + VAL_DATA]
    mov [rcx + LST_FN_IDX], edx
    ; Mark node as clickable
    mov r8, [rbx + VM_DOC]
    mov rax, [r8 + DOC_NODES_PTR]
    movsxd rcx, r15d
    shl rcx, 7
    or dword [rax + rcx + NODE_FLAGS], NFLAG_HAS_CLICK
    mov [rax + rcx + NODE_JS_CLICK_FN], edx
    jmp .loop

; --- Direct function call: fn(args...) ---
.do_call:
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    lea rdi, [rsp + PF_OBJ]
    mov rsi, r12
    call val_copy
    mov rdi, r12
    call val_set_null
    call .parse_arg_list
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    ; Check built-in assembliumJitBench()
    cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    jne .chk_user_fn
    cmp qword [rsp + PF_OBJ + VAL_DATA], OBJ_JIT_BENCH
    jne .loop
    ; Run live interpreter vs x86-64 JIT benchmark
    lea rdi, [rsp + PF_P1]      ; interp_us
    lea rsi, [rsp + PF_L1]      ; jit_us
    lea rdx, [rsp + PF_P2]      ; interp_res
    lea rcx, [rsp + PF_L2]      ; jit_res
    call js_jit_bench
    mov dword [rbx + VM_JIT_USED], 1
    mov dword [rel g_js_jit_used], 1
    ; Format: "Interp: <iu> us | x86-64 JIT: <ju> us (<spd>x speedup, result=<res>)"
    lea r13, [rsp + PF_SCRATCH] ; dst cursor
    mov rdi, r13
    lea rsi, [rel s_jb_1]
    mov edx, 8
    call mem_copy
    add r13, 8
    mov rdi, [rsp + PF_P1]
    mov rsi, r13
    call i64_to_dec
    add r13, rax
    mov rdi, r13
    lea rsi, [rel s_jb_2]
    mov edx, 18
    call mem_copy
    add r13, 18
    mov rdi, [rsp + PF_L1]
    mov rsi, r13
    call i64_to_dec
    add r13, rax
    mov rdi, r13
    lea rsi, [rel s_jb_3]
    mov edx, 5
    call mem_copy
    add r13, 5
    ; Speedup = interp_us / max(jit_us, 1)
    mov rax, [rsp + PF_P1]
    mov rcx, [rsp + PF_L1]
    cmp rcx, 1
    jae .jb_div
    mov ecx, 1
.jb_div:
    xor edx, edx
    div rcx
    mov rdi, rax
    mov rsi, r13
    call i64_to_dec
    add r13, rax
    mov rdi, r13
    lea rsi, [rel s_jb_4]
    mov edx, 18
    call mem_copy
    add r13, 18
    mov rdi, [rsp + PF_L2]
    mov rsi, r13
    call i64_to_dec
    add r13, rax
    mov byte [r13], ')'
    inc r13
    lea rsi, [rsp + PF_SCRATCH]
    mov rdx, r13
    sub rdx, rsi
    mov rdi, rbx
    push rdx
    call vm_arena_strdup
    pop rcx
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov [r12 + VAL_LEN], rcx
    jmp .loop

.chk_user_fn:
    cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_FN
    jne .loop
    mov rdi, rbx
    mov esi, [rsp + PF_OBJ + VAL_DATA]
    lea rdx, [rsp + PF_ARGS]
    mov ecx, [rsp + PF_ARGC]
    mov r8, r12
    call js_call_fn
    jmp .loop

; Local helper to parse "(arg0, arg1, ...)" into [rsp+PF_ARGS], count in [rsp+PF_ARGC]
; Note: called via 'call .parse_arg_list' so rsp shifts by 8! Use rbp-relative? No, let's adjust by +8.
.parse_arg_list:
    mov rdi, rbx
    call js_lex_next            ; consume '('
    mov qword [rsp + 8 + PF_ARGC], 0
.pal_loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .pal_ret
    cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    je .pal_end
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .pal_err
    mov rax, [rsp + 8 + PF_ARGC]
    cmp rax, FN_MAX_PARAMS
    jae .pal_discard
    imul rcx, rax, VAL_SIZE
    lea rsi, [rsp + 8 + PF_ARGS + rcx]
    mov rdi, rbx
    call js_parse_assign
    inc qword [rsp + 8 + PF_ARGC]
    jmp .pal_comma
.pal_discard:
    sub rsp, 24
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_assign
    add rsp, 24
.pal_comma:
    cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    jne .pal_loop
    mov rdi, rbx
    call js_lex_next
    jmp .pal_loop
.pal_end:
    mov rdi, rbx
    call js_lex_next            ; consume ')'
    ret
.pal_err:
    mov rdi, rbx
    lea rsi, [rel err_unexpected]
    call vm_set_error
.pal_ret:
    ret

.done:
    add rsp, PF_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Unary expressions: !, -, +, ++, --, typeof
; ============================================================================
js_parse_unary:
    push rbx
    push r12
    sub rsp, 32                 ; [rsp..23]=saved_lv
    mov rbx, rdi
    mov r12, rsi

    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_BANG
    je .u_bang
    cmp eax, TOK_MINUS
    je .u_minus
    cmp eax, TOK_PLUS
    je .u_plus
    cmp eax, TOK_PLUSPLUS
    je .u_inc
    cmp eax, TOK_MINUSMINUS
    je .u_dec
    cmp eax, KW_TYPEOF
    je .u_typeof

    mov rdi, rbx
    mov rsi, r12
    call js_parse_postfix
    jmp .done

.u_bang:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_unary
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov rdi, r12
    call val_is_truthy
    xor eax, 1
    mov dword [r12 + VAL_TYPE], JVT_BOOL
    mov [r12 + VAL_DATA], rax
    jmp .done

.u_minus:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_unary
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov rdi, r12
    call val_to_int
    neg rax
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .done

.u_plus:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_unary
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov rdi, r12
    call val_to_int
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .done

.u_inc:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_unary
    cmp dword [rbx + VM_SKIPPING], 0
    jne .done
    mov rdi, rsp
    lea rsi, [rbx + VM_LAST_LV]
    call val_copy
    mov rdi, r12
    call val_to_int
    inc rax
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call js_lval_store
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    jmp .done

.u_dec:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_unary
    cmp dword [rbx + VM_SKIPPING], 0
    jne .done
    mov rdi, rsp
    lea rsi, [rbx + VM_LAST_LV]
    call val_copy
    mov rdi, r12
    call val_to_int
    dec rax
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call js_lval_store
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    jmp .done

.u_typeof:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_unary
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov eax, [r12 + VAL_TYPE]
    cmp eax, JVT_INT
    je .to_num
    cmp eax, JVT_STR
    je .to_str
    cmp eax, JVT_BOOL
    je .to_bool
    cmp eax, JVT_FN
    je .to_fn
    cmp eax, JVT_NULL
    je .to_undef
    lea rax, [rel s_typeof_obj]
    mov ecx, 6
    jmp .to_set
.to_num:
    lea rax, [rel s_typeof_num]
    mov ecx, 6
    jmp .to_set
.to_str:
    lea rax, [rel s_typeof_str]
    mov ecx, 6
    jmp .to_set
.to_bool:
    lea rax, [rel s_typeof_bool]
    mov ecx, 7
    jmp .to_set
.to_fn:
    lea rax, [rel s_typeof_fn]
    mov ecx, 8
    jmp .to_set
.to_undef:
    lea rax, [rel s_typeof_undef]
    mov ecx, 9
.to_set:
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov [r12 + VAL_LEN], rcx

.done:
    add rsp, 32
    pop r12
    pop rbx
    ret

; ============================================================================
; Multiplicative: *, /, %
; ============================================================================
js_parse_mul:
    push rbx
    push r12
    push r13
    sub rsp, 32                 ; [rsp..23]=rhs
    mov rbx, rdi
    mov r12, rsi
    call js_parse_unary
.loop:
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_STAR
    je .op
    cmp eax, TOK_SLASH
    je .op
    cmp eax, TOK_PERCENT
    je .op
    jmp .done
.op:
    mov r13d, eax
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_unary
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    mov rdi, r12
    call val_to_int
    push rax
    mov rdi, rsp
    add rdi, 8
    call val_to_int
    mov rcx, rax                ; rhs
    pop rax                     ; lhs
    cmp r13d, TOK_STAR
    je .do_mul
    test rcx, rcx
    jz .div0
    cqo
    idiv rcx
    cmp r13d, TOK_SLASH
    je .store
    mov rax, rdx                ; modulo
    jmp .store
.div0:
    xor eax, eax
    jmp .store
.do_mul:
    imul rax, rcx
.store:
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Additive: + (int add OR string concat!), -
; ============================================================================
js_parse_add:
    push rbx
    push r12
    push r13
    sub rsp, 64                 ; [rsp..23]=rhs, [rsp+24]=p1, [rsp+32]=l1, [rsp+40]=p2, [rsp+48]=l2
    mov rbx, rdi
    mov r12, rsi
    call js_parse_mul
.loop:
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_PLUS
    je .op
    cmp eax, TOK_MINUS
    je .op
    jmp .done
.op:
    mov r13d, eax
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_mul
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop

    cmp r13d, TOK_MINUS
    je .do_sub
    ; If either operand is JVT_STR, concatenate strings
    cmp dword [r12 + VAL_TYPE], JVT_STR
    je .do_concat
    cmp dword [rsp + VAL_TYPE], JVT_STR
    je .do_concat
    ; Numeric add
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 8]
    call val_to_int
    pop rcx
    add rax, rcx
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop

.do_sub:
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 8]
    call val_to_int
    mov rcx, rax
    pop rax
    sub rax, rcx
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop

.do_concat:
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rsp + 24]
    lea rcx, [rsp + 32]
    call val_to_str
    mov rdi, rbx
    mov rsi, rsp
    lea rdx, [rsp + 40]
    lea rcx, [rsp + 48]
    call val_to_str
    mov rsi, [rsp + 32]
    add rsi, [rsp + 48]
    inc rsi
    mov rdi, rbx
    call vm_arena_alloc
    test rax, rax
    jz .done
    push rax
    mov rdi, rax
    mov rsi, [rsp + 24 + 8]
    mov rdx, [rsp + 32 + 8]
    call mem_copy
    mov rdi, [rsp]
    add rdi, [rsp + 32 + 8]
    mov rsi, [rsp + 40 + 8]
    mov rdx, [rsp + 48 + 8]
    call mem_copy
    pop rax
    mov rcx, [rsp + 32]
    add rcx, [rsp + 48]
    mov byte [rax + rcx], 0
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov [r12 + VAL_LEN], rcx
    jmp .loop
.done:
    add rsp, 64
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Relational: <, <=, >, >=
; ============================================================================
js_parse_rel:
    push rbx
    push r12
    push r13
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_add
.loop:
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_LT
    je .op
    cmp eax, TOK_LE
    je .op
    cmp eax, TOK_GT
    je .op
    cmp eax, TOK_GE
    je .op
    jmp .done
.op:
    mov r13d, eax
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_add
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 8]
    call val_to_int
    mov rcx, rax
    pop rax
    cmp r13d, TOK_LT
    je .c_lt
    cmp r13d, TOK_LE
    je .c_le
    cmp r13d, TOK_GT
    je .c_gt
    cmp rax, rcx
    setge al
    jmp .set_b
.c_lt:
    cmp rax, rcx
    setl al
    jmp .set_b
.c_le:
    cmp rax, rcx
    setle al
    jmp .set_b
.c_gt:
    cmp rax, rcx
    setg al
.set_b:
    movzx eax, al
    mov dword [r12 + VAL_TYPE], JVT_BOOL
    mov [r12 + VAL_DATA], rax
    jmp .loop
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Equality: ==, ===, !=, !==
; ============================================================================
js_parse_eq:
    push rbx
    push r12
    push r13
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_rel
.loop:
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_EQ
    je .op
    cmp eax, TOK_NEQ
    je .op
    jmp .done
.op:
    mov r13d, eax
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_rel
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop

    ; Compare r12 and [rsp]
    mov eax, [r12 + VAL_TYPE]
    mov ecx, [rsp + VAL_TYPE]
    cmp eax, JVT_STR
    jne .cmp_non_str
    cmp ecx, JVT_STR
    jne .not_eq
    mov rdi, [r12 + VAL_DATA]
    mov rsi, [r12 + VAL_LEN]
    mov rdx, [rsp + VAL_DATA]
    mov rcx, [rsp + VAL_LEN]
    call str_eq
    jmp .got_eq
.cmp_non_str:
    cmp eax, JVT_NULL
    je .both_null
    cmp ecx, JVT_NULL
    je .not_eq
    cmp eax, JVT_NODE
    je .cmp_raw
    cmp ecx, JVT_NODE
    je .not_eq
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 8]
    call val_to_int
    pop rcx
    cmp rax, rcx
    sete al
    movzx eax, al
    jmp .got_eq
.both_null:
    cmp ecx, JVT_NULL
    sete al
    movzx eax, al
    jmp .got_eq
.cmp_raw:
    cmp ecx, JVT_NODE
    jne .not_eq
    mov rax, [r12 + VAL_DATA]
    cmp rax, [rsp + VAL_DATA]
    sete al
    movzx eax, al
    jmp .got_eq
.not_eq:
    xor eax, eax
.got_eq:
    cmp r13d, TOK_NEQ
    jne .st_eq
    xor eax, 1
.st_eq:
    mov dword [r12 + VAL_TYPE], JVT_BOOL
    mov [r12 + VAL_DATA], rax
    jmp .loop
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Logical AND: && (short-circuit)
; ============================================================================
js_parse_and:
    push rbx
    push r12
    push r13
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_eq
.loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_AND
    jne .done
    mov rdi, rbx
    call js_lex_next
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov r13d, [rbx + VM_SKIPPING]
    mov rdi, r12
    call val_is_truthy
    test eax, eax
    jnz .eval_rhs
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_eq
    mov [rbx + VM_SKIPPING], r13d
    jmp .loop
.eval_rhs:
    mov rdi, rbx
    mov rsi, r12
    call js_parse_eq
    jmp .loop
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Logical OR: || (short-circuit)
; ============================================================================
js_parse_or:
    push rbx
    push r12
    push r13
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_and
.loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_OR
    jne .done
    mov rdi, rbx
    call js_lex_next
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov r13d, [rbx + VM_SKIPPING]
    mov rdi, r12
    call val_is_truthy
    test eax, eax
    jz .eval_rhs
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_and
    mov [rbx + VM_SKIPPING], r13d
    jmp .loop
.eval_rhs:
    mov rdi, rbx
    mov rsi, r12
    call js_parse_and
    jmp .loop
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Ternary: cond ? a : b
; ============================================================================
js_parse_ternary:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_or
    cmp dword [rbx + VM_TOK_KIND], TOK_QMARK
    jne .done
    mov rdi, rbx
    call js_lex_next
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE

    mov r13d, [rbx + VM_SKIPPING]
    mov rdi, r12
    call val_is_truthy
    mov r14d, eax               ; cond_truthy

    test r14d, r14d
    jnz .t_true
    ; Cond false: skip then-branch, eval else-branch
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_assign
    mov [rbx + VM_SKIPPING], r13d
    mov rdi, rbx
    mov esi, TOK_COLON
    call js_expect
    mov rdi, rbx
    mov rsi, r12
    call js_parse_assign
    jmp .done

.t_true:
    mov rdi, rbx
    mov rsi, r12
    call js_parse_assign
    mov rdi, rbx
    mov esi, TOK_COLON
    call js_expect
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_assign
    mov [rbx + VM_SKIPPING], r13d

.done:
    add rsp, 32
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Assignment: =, +=, -=, *=, /= (right-associative)
; ============================================================================
js_parse_assign:
    push rbx
    push r12
    push r13
    sub rsp, 88                 ; [rsp..23]=saved_lv, [rsp+24..47]=rhs, [rsp+48..79]=p1/l1/p2/l2
    mov rbx, rdi
    mov r12, rsi
    call js_parse_ternary

    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_ASSIGN
    je .is_ass
    cmp eax, TOK_PLUSEQ
    je .is_ass
    cmp eax, TOK_MINUSEQ
    je .is_ass
    cmp eax, TOK_STAREQ
    je .is_ass
    cmp eax, TOK_SLASHEQ
    je .is_ass
    jmp .done

.is_ass:
    mov r13d, eax
    ; Save LValue before evaluating RHS
    mov rdi, rsp
    lea rsi, [rbx + VM_LAST_LV]
    call val_copy

    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    lea rsi, [rsp + 24]
    call js_parse_assign
    cmp dword [rbx + VM_SKIPPING], 0
    jne .done
    cmp dword [rbx + VM_ERROR], 0
    jne .done

    cmp r13d, TOK_ASSIGN
    je .plain_assign
    cmp r13d, TOK_PLUSEQ
    je .pluseq
    ; Numeric compound -=, *=, /=
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 24 + 8]
    call val_to_int
    mov rcx, rax
    pop rax
    cmp r13d, TOK_MINUSEQ
    je .c_sub
    cmp r13d, TOK_STAREQ
    je .c_mul
    test rcx, rcx
    jz .c_div0
    cqo
    idiv rcx
    jmp .c_store_int
.c_div0:
    xor eax, eax
    jmp .c_store_int
.c_sub:
    sub rax, rcx
    jmp .c_store_int
.c_mul:
    imul rax, rcx
.c_store_int:
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .do_store

.pluseq:
    cmp dword [r12 + VAL_TYPE], JVT_STR
    je .pe_str
    cmp dword [rsp + 24 + VAL_TYPE], JVT_STR
    je .pe_str
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 24 + 8]
    call val_to_int
    pop rcx
    add rax, rcx
    jmp .c_store_int

.pe_str:
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rsp + 48]
    lea rcx, [rsp + 56]
    call val_to_str
    mov rdi, rbx
    lea rsi, [rsp + 24]
    lea rdx, [rsp + 64]
    lea rcx, [rsp + 72]
    call val_to_str
    mov rsi, [rsp + 56]
    add rsi, [rsp + 72]
    inc rsi
    mov rdi, rbx
    call vm_arena_alloc
    test rax, rax
    jz .done
    push rax
    mov rdi, rax
    mov rsi, [rsp + 48 + 8]
    mov rdx, [rsp + 56 + 8]
    call mem_copy
    mov rdi, [rsp]
    add rdi, [rsp + 56 + 8]
    mov rsi, [rsp + 64 + 8]
    mov rdx, [rsp + 72 + 8]
    call mem_copy
    pop rax
    mov rcx, [rsp + 56]
    add rcx, [rsp + 72]
    mov byte [rax + rcx], 0
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov [r12 + VAL_LEN], rcx
    jmp .do_store

.plain_assign:
    mov rdi, r12
    lea rsi, [rsp + 24]
    call val_copy

.do_store:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call js_lval_store
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE

.done:
    add rsp, 88
    pop r13
    pop r12
    pop rbx
    ret

; Top-level expression (alias for js_parse_assign)
js_parse_expr:
    jmp js_parse_assign

; ============================================================================
; Statement Parser: js_parse_stmt(rdi=vm)
; ============================================================================
js_parse_stmt:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 80                 ; [rsp..23]=val, [rsp+24..79]=loop positions/state
    mov rbx, rdi

    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_RETURNING], 0
    jne .done

    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_EOF
    je .done
    cmp eax, TOK_SEMI
    je .s_empty
    cmp eax, TOK_LBRACE
    je .s_block
    cmp eax, KW_LET
    je .s_var
    cmp eax, KW_VAR
    je .s_var
    cmp eax, KW_CONST
    je .s_var
    cmp eax, KW_IF
    je .s_if
    cmp eax, KW_WHILE
    je .s_while
    cmp eax, KW_FOR
    je .s_for
    cmp eax, KW_FUNCTION
    je .s_func
    cmp eax, KW_RETURN
    je .s_return
    cmp eax, KW_UNSUP
    je .s_unsup
    cmp eax, TOK_BAD
    je .s_unsup

    ; Expression statement
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
    cmp dword [rbx + VM_SKIPPING], 0
    jne .opt_semi
    lea rdi, [rbx + VM_LAST_VAL]
    mov rsi, rsp
    call val_copy
    jmp .opt_semi

.s_empty:
    mov rdi, rbx
    call js_lex_next
    jmp .done

.s_unsup:
    mov rdi, rbx
    lea rsi, [rel err_syntax]
    call vm_set_error
    jmp .done

.s_block:
    mov rdi, rbx
    call js_lex_next            ; consume '{'
.blk_loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_RETURNING], 0
    jne .blk_skip_to_rb
    cmp dword [rbx + VM_TOK_KIND], TOK_RBRACE
    je .blk_end
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .s_unexp
    mov rdi, rbx
    call js_parse_stmt
    jmp .blk_loop
.blk_skip_to_rb:
    ; Function returned early inside block; caller will restore VM cursor
    jmp .done
.blk_end:
    mov rdi, rbx
    call js_lex_next            ; consume '}'
    jmp .done

.s_var:
    mov rdi, rbx
    call js_lex_next            ; consume let/var/const
.var_loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    jne .s_unexp
    mov r12, [rbx + VM_TOK_PTR]
    mov r13, [rbx + VM_TOK_LEN]
    mov rdi, rbx
    call js_lex_next
    mov rdi, rsp
    call val_set_null
    cmp dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    jne .var_decl
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_assign
.var_decl:
    cmp dword [rbx + VM_SKIPPING], 0
    jne .var_more
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, rsp
    call vm_decl_var
.var_more:
    cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    jne .opt_semi
    mov rdi, rbx
    call js_lex_next
    jmp .var_loop

.s_if:
    mov rdi, rbx
    call js_lex_next            ; consume 'if'
    mov rdi, rbx
    mov esi, TOK_LPAREN
    call js_expect
    test eax, eax
    jz .done
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
    mov rdi, rbx
    mov esi, TOK_RPAREN
    call js_expect
    test eax, eax
    jz .done

    mov r12d, [rbx + VM_SKIPPING]
    test r12d, r12d
    jnz .if_skip_both

    mov rdi, rsp
    call val_is_truthy
    test eax, eax
    jz .if_false

    ; Condition true: execute then, skip else
    mov rdi, rbx
    call js_parse_stmt
    cmp dword [rbx + VM_TOK_KIND], KW_ELSE
    jne .done
    mov rdi, rbx
    call js_lex_next
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    call js_parse_stmt
    mov [rbx + VM_SKIPPING], r12d
    jmp .done

.if_false:
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    call js_parse_stmt
    mov [rbx + VM_SKIPPING], r12d
    cmp dword [rbx + VM_TOK_KIND], KW_ELSE
    jne .done
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    call js_parse_stmt
    jmp .done

.if_skip_both:
    mov rdi, rbx
    call js_parse_stmt
    cmp dword [rbx + VM_TOK_KIND], KW_ELSE
    jne .done
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    call js_parse_stmt
    jmp .done

.s_while:
    mov rdi, rbx
    call js_lex_next            ; consume 'while'
    ; Save position at '(' so we can re-evaluate condition on each iteration
    mov r12d, [rbx + VM_SKIPPING]
    cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    jne .s_unexp
    mov r13, [rbx + VM_POS]     ; position right after '('

    test r12d, r12d
    jnz .while_skip_once

.while_loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_RETURNING], 0
    jne .done
    ; Reset lexer to just after '('
    mov [rbx + VM_POS], r13
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    mov rdi, rbx
    mov esi, TOK_RPAREN
    call js_expect
    test eax, eax
    jz .done
    mov rdi, rsp
    call val_is_truthy
    test eax, eax
    jz .while_exit
    mov rdi, rbx
    call js_parse_stmt
    jmp .while_loop

.while_exit:
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    call js_parse_stmt
    mov [rbx + VM_SKIPPING], r12d
    jmp .done

.while_skip_once:
    mov rdi, rbx
    call js_lex_next            ; consume '('
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
    mov rdi, rbx
    mov esi, TOK_RPAREN
    call js_expect
    mov rdi, rbx
    call js_parse_stmt
    jmp .done

.s_for:
    mov rdi, rbx
    call js_lex_next            ; consume 'for'
    mov rdi, rbx
    mov esi, TOK_LPAREN
    call js_expect
    test eax, eax
    jz .done

    mov r12d, [rbx + VM_SKIPPING]
    ; 1. Init clause
    cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    je .for_init_semi
    cmp dword [rbx + VM_TOK_KIND], KW_LET
    je .for_init_var
    cmp dword [rbx + VM_TOK_KIND], KW_VAR
    je .for_init_var
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
    mov rdi, rbx
    mov esi, TOK_SEMI
    call js_expect
    test eax, eax
    jz .done
    jmp .for_after_init
.for_init_var:
    mov rdi, rbx
    call js_parse_stmt          ; consumes ';' via .opt_semi
    jmp .for_after_init
.for_init_semi:
    mov rdi, rbx
    call js_lex_next

.for_after_init:
    ; Save cond start (lexer currently holds first token of cond, so save pos+tok)
    ; Even cleaner: save position BEFORE current token by computing token start?
    ; Better: [rsp+24] = VM_POS, [rsp+32] = VM_TOK_KIND, [rsp+40] = VM_TOK_PTR, [rsp+48] = VM_TOK_LEN, [rsp+56] = VM_TOK_INT
    mov rax, [rbx + VM_POS]
    mov [rsp + 24], rax
    mov eax, [rbx + VM_TOK_KIND]
    mov [rsp + 32], eax
    mov rax, [rbx + VM_TOK_PTR]
    mov [rsp + 40], rax
    mov rax, [rbx + VM_TOK_LEN]
    mov [rsp + 48], rax
    mov rax, [rbx + VM_TOK_INT]
    mov [rsp + 56], rax

    test r12d, r12d
    jnz .for_skip_once

.for_loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_RETURNING], 0
    jne .done
    ; Restore cond start
    mov rax, [rsp + 24]
    mov [rbx + VM_POS], rax
    mov eax, [rsp + 32]
    mov [rbx + VM_TOK_KIND], eax
    mov rax, [rsp + 40]
    mov [rbx + VM_TOK_PTR], rax
    mov rax, [rsp + 48]
    mov [rbx + VM_TOK_LEN], rax
    mov rax, [rsp + 56]
    mov [rbx + VM_TOK_INT], rax

    ; 2. Cond clause
    mov r14d, 1                 ; default true if empty
    cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    je .for_cond_semi
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    mov rdi, rsp
    call val_is_truthy
    mov r14d, eax
.for_cond_semi:
    cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    jne .s_unexp
    mov r13, [rbx + VM_POS]     ; exact byte pos right after second ';' (start of step)
    mov rdi, rbx
    call js_lex_next

    ; Skip step clause during header scan
    mov dword [rbx + VM_SKIPPING], 1
    cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    je .for_step_rp
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
.for_step_rp:
    mov [rbx + VM_SKIPPING], r12d
    mov rdi, rbx
    mov esi, TOK_RPAREN
    call js_expect
    test eax, eax
    jz .done

    ; 3. Execute or skip body
    test r14d, r14d
    jz .for_exit
    mov rdi, rbx
    call js_parse_stmt
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_RETURNING], 0
    jne .done

    ; 4. Execute step clause
    mov [rbx + VM_POS], r13
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    je .for_loop
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
    jmp .for_loop

.for_exit:
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    call js_parse_stmt
    mov [rbx + VM_SKIPPING], r12d
    jmp .done

.for_skip_once:
    cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    je .fs1
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
.fs1:
    mov rdi, rbx
    mov esi, TOK_SEMI
    call js_expect
    cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    je .fs2
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
.fs2:
    mov rdi, rbx
    mov esi, TOK_RPAREN
    call js_expect
    mov rdi, rbx
    call js_parse_stmt
    jmp .done

.s_func:
    mov rdi, rbx
    call js_lex_next            ; consume 'function'
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 1
    call js_parse_func_lit
    jmp .done

.s_return:
    mov rdi, rbx
    call js_lex_next            ; consume 'return'
    mov rdi, rsp
    call val_set_null
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_SEMI
    je .ret_fin
    cmp eax, TOK_RBRACE
    je .ret_fin
    cmp eax, TOK_EOF
    je .ret_fin
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
.ret_fin:
    cmp dword [rbx + VM_SKIPPING], 0
    jne .opt_semi
    lea rdi, [rbx + VM_RET_VAL]
    mov rsi, rsp
    call val_copy
    mov dword [rbx + VM_RETURNING], 1
    jmp .opt_semi

.opt_semi:
    cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    jne .done
    mov rdi, rbx
    call js_lex_next
    jmp .done

.s_unexp:
    mov rdi, rbx
    lea rsi, [rel err_unexpected]
    call vm_set_error

.done:
    add rsp, 80
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; js_eval(rdi=doc, rsi=code, rdx=code_len, rcx=out_buf, r8=out_cap, r9=out_len_ptr) -> rax=0/-1
; ============================================================================
js_eval:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp]=out_buf, [rsp+8]=out_cap, [rsp+16]=out_len_ptr, [rsp+24]=sptr, [rsp+32]? make 48
    sub rsp, 16
    mov [rsp], rcx
    mov [rsp + 8], r8
    mov [rsp + 16], r9
    mov r12, rdi                ; doc
    mov r13, rsi                ; code
    mov r14, rdx                ; code_len

    cmp qword [r12 + DOC_JS_VM_PTR], 0
    jne .have_vm
    mov rdi, r12
    call js_vm_init
    test rax, rax
    js .init_err
.have_vm:
    mov rbx, [r12 + DOC_JS_VM_PTR]

    ; Reset per-eval transient state (keep vars, funcs, listeners, arena!)
    mov [rbx + VM_SRC], r13
    mov [rbx + VM_SRC_LEN], r14
    mov qword [rbx + VM_POS], 0
    mov dword [rbx + VM_STEPS], 0
    mov dword [rbx + VM_ERROR], 0
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_CALL_DEPTH], 0
    mov dword [rbx + VM_SKIPPING], 0
    mov dword [rbx + VM_ERR_LEN], 0
    lea rdi, [rbx + VM_LAST_VAL]
    call val_set_null
    lea rdi, [rbx + VM_RET_VAL]
    call val_set_null

    ; Lex first token & run statements
    mov rdi, rbx
    call js_lex_next
.eval_loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .eval_done
    cmp dword [rbx + VM_ERROR], 0
    jne .eval_done
    mov rdi, rbx
    call js_parse_stmt
    jmp .eval_loop

.eval_done:
    cmp dword [rbx + VM_ERROR], 0
    jne .eval_err

    ; Success: stringify VM_LAST_VAL into out_buf if provided
    cmp qword [rsp], 0
    je .ret_ok_len
    cmp qword [rsp + 8], 0
    je .ret_ok_len
    mov rdi, rbx
    lea rsi, [rbx + VM_LAST_VAL]
    lea rdx, [rsp + 24]
    lea rcx, [rsp + 32]
    call val_to_str
    mov rcx, [rsp + 32]
    mov rdx, [rsp + 8]
    dec rdx                     ; leave NUL
    cmp rcx, rdx
    cmova rcx, rdx
    mov rdi, [rsp]
    mov rsi, [rsp + 24]
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    mov rdi, [rsp]
    mov byte [rdi + rcx], 0
    mov rax, [rsp + 16]
    test rax, rax
    jz .ret_ok
    mov [rax], rcx
    jmp .ret_ok

.ret_ok_len:
    mov rax, [rsp + 16]
    test rax, rax
    jz .ret_ok
    mov qword [rax], 0
.ret_ok:
    xor eax, eax
    jmp .ret

.eval_err:
    cmp qword [rsp], 0
    je .err_len0
    cmp qword [rsp + 8], 0
    je .err_len0
    mov ecx, [rbx + VM_ERR_LEN]
    mov rdx, [rsp + 8]
    dec rdx
    cmp rcx, rdx
    cmova rcx, rdx
    mov rdi, [rsp]
    lea rsi, [rbx + VM_ERR_MSG]
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    mov rdi, [rsp]
    mov byte [rdi + rcx], 0
    mov rax, [rsp + 16]
    test rax, rax
    jz .init_err
    mov [rax], rcx
    jmp .init_err
.err_len0:
    mov rax, [rsp + 16]
    test rax, rax
    jz .init_err
    mov qword [rax], 0
.init_err:
    mov rax, -1
.ret:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; js_run_scripts(rdi=doc_ptr)
; Executes inline <script> elements in document order; skips external src scripts
; and ignores unsupported syntax errors gracefully.
; ============================================================================
js_run_scripts:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 24                 ; [rsp]=vp, [rsp+8]=vl
    mov rbx, rdi

    cmp qword [rbx + DOC_JS_VM_PTR], 0
    jne .vm_ok
    mov rdi, rbx
    call js_vm_init
    test rax, rax
    js .done
.vm_ok:
    mov r12d, [rbx + DOC_NODE_COUNT]
    xor r13d, r13d
.loop:
    cmp r13d, r12d
    jae .done
    mov rax, [rbx + DOC_NODES_PTR]
    mov rcx, r13
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    jne .next
    cmp dword [rax + rcx + NODE_TAG_ID], TAG_SCRIPT
    jne .next

    ; Skip external scripts (<script src="...">)
    mov rdi, rbx
    mov esi, r13d
    lea rdx, [rel s_src]
    mov ecx, 3
    xor r8d, r8d
    xor r9d, r9d
    call dom_get_attr
    test eax, eax
    jnz .next

    ; Check type attribute if present (skip application/ld+json etc.)
    mov rdi, rbx
    mov esi, r13d
    lea rdx, [rel s_type]
    mov ecx, 4
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .run_children
    cmp qword [rsp + 8], 0
    je .run_children
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    lea rdx, [rel s_text_js]
    mov ecx, 15
    call str_eq_ci
    test eax, eax
    jnz .run_children
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    lea rdx, [rel s_app_js]
    mov ecx, 22
    call str_eq_ci
    test eax, eax
    jz .next

.run_children:
    mov rax, [rbx + DOC_NODES_PTR]
    mov rcx, r13
    shl rcx, 7
    mov r14d, [rax + rcx + NODE_FIRST_CHILD]
.cloop:
    test r14d, r14d
    js .next
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r14d
    shl rcx, 7
    cmp dword [rax + rcx + NODE_TYPE], NODE_TEXT
    jne .cnext
    mov rsi, [rax + rcx + NODE_TEXT_PTR]
    mov edx, [rax + rcx + NODE_TEXT_LEN]
    test edx, edx
    jz .cnext
    cmp edx, 65536
    ja .cnext
    mov rdi, rbx
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call js_eval
.cnext:
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r14d
    shl rcx, 7
    mov r14d, [rax + rcx + NODE_NEXT_SIBLING]
    jmp .cloop

.next:
    inc r13d
    jmp .loop
.done:
    add rsp, 24
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; js_trigger_click(rdi=doc_ptr, rsi=node_idx) -> rax = 1 if handler ran, 0 if none
; ============================================================================
js_trigger_click:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48                 ; [rsp]=vp, [rsp+8]=vl, [rsp+16..39]=dummy_ret
    mov rbx, rdi                ; doc
    mov r12d, esi               ; node_idx
    xor r13d, r13d              ; ran = 0

    cmp qword [rbx + DOC_JS_VM_PTR], 0
    jne .vm_ready
    mov rdi, rbx
    call js_vm_init
    test rax, rax
    js .done
.vm_ready:
    ; 1. Check inline onclick="..." attribute
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel s_onclick]
    mov ecx, 7
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call dom_get_attr
    test eax, eax
    jz .chk_listeners
    cmp qword [rsp + 8], 0
    je .chk_listeners
    mov rdi, rbx
    mov rsi, [rsp]
    mov rdx, [rsp + 8]
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call js_eval
    mov r13d, 1

.chk_listeners:
    mov r14, [rbx + DOC_JS_VM_PTR]
    mov eax, [r14 + VM_LST_COUNT]
    xor r15d, r15d
.lst_loop:
    cmp r15d, eax
    jae .done
    lea rcx, [r14 + VM_LSTS_OFF + r15 * 8]
    cmp [rcx + LST_NODE_IDX], r12d
    jne .lst_next
    push rax
    mov dword [r14 + VM_STEPS], 0
    mov dword [r14 + VM_ERROR], 0
    mov dword [r14 + VM_SKIPPING], 0
    mov rdi, r14
    mov esi, [rcx + LST_FN_IDX]
    xor edx, edx
    xor ecx, ecx
    lea r8, [rsp + 16 + 8]
    call js_call_fn
    pop rax
    mov r13d, 1
.lst_next:
    inc r15d
    jmp .lst_loop

.done:
    mov eax, r13d
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
