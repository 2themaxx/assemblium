; src/js/vm.asm - Pure x86-64 JavaScript Engine, DOM, Canvas 2D & WASM Bindings
; Zero libc, zero external libraries.

%include "syscall.inc"
%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern arena_strdup
extern sys_write_all, sys_now_us
extern sys_socket, sys_connect, sys_close, sys_poll, sys_read, sys_getrandom
extern str_len, str_eq, str_eq_ci, str_casecmp, str_find_substr
extern i64_to_dec, u64_to_hex, dec_to_i64, hex_to_u64, url_resolve
extern http_fetch, http_response_free, http_cookie_get, http_cookie_set
extern dns_resolve, tls_connect, tls_write, tls_read, tls_close, base64_encode
extern dom_create_node, dom_append_child, dom_remove_child, dom_tag_from_name
extern dom_get_attr, dom_set_attr, dom_get_by_id, dom_query_selector, dom_query_selector_all
extern dom_get_text_content, dom_set_text_content
extern dom_set_inner_html, dom_get_outer_html
extern css_parse_inline_prop, css_parse_color
extern canvas_create, canvas_find_by_node, canvas_get_info, canvas_set_fill_style
extern canvas_fill_rect, canvas_clear_rect, canvas_fill_text, canvas_put_rgba
extern webgl_init_canvas, webgl_clear, webgl_set_mvp, webgl_set_light
extern webgl_set_wireframe, webgl_draw_triangles, webgl_draw_preset
extern audio_add_osc, audio_get_waveform, audio_reset
extern wasm_instantiate, wasm_call_export, wasm_get_memory, wasm_free
extern js_jit_call_fn, js_jit_bench, js_jit_free
extern regex_test, regex_find, regex_replace, regex_get_captures

; ============================================================================
; VM Value Types & Built-in Object IDs
; ============================================================================
%define JVT_NULL        0
%define JVT_INT         1
%define JVT_STR         2
%define JVT_BOOL        3
%define JVT_NODE        4
%define JVT_FN          5
%define JVT_OBJ         6
%define JVT_FLOAT       7
%define JVT_HOBJ        8
%define JVT_ARR         9
%define JVT_BYTES       10
%define JVT_CTX2D       11
%define JVT_WASM        12
%define JVT_WS          13
%define JVT_WEBGL       14
%define JVT_AUDIOCTX    15

; Built-in singleton/callable handles (stored in VAL_DATA when VAL_TYPE == JVT_OBJ)
%define OBJ_DOCUMENT        1
%define OBJ_CONSOLE         2
%define OBJ_STYLE           3
%define OBJ_JIT_BENCH       4
%define OBJ_MATH            5
%define OBJ_JSON            6
%define OBJ_WINDOW          7
%define OBJ_WASM_NS         8
%define OBJ_CLASSLIST       9
%define OBJ_FETCH_FN        10
%define OBJ_SETTIMEOUT_FN   11
%define OBJ_RAF_FN          12
%define OBJ_PARSEINT_FN     13
%define OBJ_PARSEFLOAT_FN   14
%define OBJ_UINT8ARRAY_CTOR 15
%define OBJ_LOCALSTORAGE    16
%define OBJ_WEBSOCKET_CTOR  17
%define OBJ_AUDIOCTX_CTOR   18
%define OBJ_OFFLINEAUDIO_CT 19
%define OBJ_AUDIO_DEST      20
%define OBJ_PROMISE_CTOR    21
%define OBJ_MAP_CTOR        22
%define OBJ_SET_CTOR        23
%define OBJ_ARRAYBUF_CTOR   24
%define OBJ_INT32ARRAY_CTOR 25
%define OBJ_FLOAT64ARRAY_CT 26
%define OBJ_REGEXP_CTOR     27
%define OBJ_URL_CTOR        28
%define OBJ_URLSP_CTOR      29
%define OBJ_FORMDATA_CTOR   30
%define OBJ_MUTOBS_CTOR     31
%define OBJ_PROM_RESOLVE_FN 32
%define OBJ_PROM_REJECT_FN  33
%define OBJ_OBJECT_NS       34
%define OBJ_ARRAY_NS        35

; LValue kinds
%define LV_NONE         0
%define LV_VAR          1
%define LV_DOC_TITLE    2
%define LV_NODE_PROP    3
%define LV_STYLE_PROP   4
%define LV_OBJ_PROP     5
%define LV_ARR_ELEM     6
%define LV_BYTES_ELEM   7
%define LV_CTX2D_PROP   8
%define LV_DOC_COOKIE   9
%define LV_WS_PROP      10
%define LV_INT32_ELEM   11
%define LV_F64_ELEM     12

; JsVal (24 bytes)
%define VAL_TYPE        0       ; dword
%define VAL_EXTRA       4       ; dword (node_idx for OBJ_STYLE/OBJ_CLASSLIST)
%define VAL_DATA        8       ; qword (int64, f64 bits, ptr, id, WasmInstance*)
%define VAL_LEN         16      ; qword (str/bytes len)
%define VAL_SIZE        24

; LValue (24 bytes)
%define LV_KIND         0       ; dword
%define LV_NODE_IDX     4       ; dword (node_idx / obj_id / arr_id / canvas_id / bytes_len)
%define LV_NAME_PTR     8       ; qword (name_ptr / bytes_ptr / arr_idx)
%define LV_NAME_LEN     16      ; qword (name_len / bytes_idx)
%define LV_SIZE         24

; JsVar (64 bytes, max 256)
%define VAR_NAME        0       ; 32 bytes
%define VAR_NAME_LEN    32      ; dword
%define VAR_SCOPE       36      ; dword
%define VAR_VAL         40      ; JsVal (24 bytes)
%define VAR_SIZE        64
%define VM_MAX_VARS     256

; JsFunc (192 bytes, max 128) — first 184 bytes locked to jit.asm FnInfo!
%define FN_NAME         0       ; 32 bytes
%define FN_NAME_LEN     32      ; dword
%define FN_PARAM_COUNT  36      ; dword
%define FN_BODY_PTR     40      ; qword
%define FN_BODY_LEN     48      ; qword
%define FN_PARAMS       56      ; 8 * 16 = 128 bytes
%define FN_ENV_ID       184     ; dword (-1 if none)
%define FN_FLAGS        188     ; dword (bit0=arrow expr, bit1=async)
%define FN_SIZE         192
%define FN_FLAG_EXPR    1
%define FN_FLAG_ASYNC   2
%define VM_MAX_FUNCS    128
%define FN_MAX_PARAMS   8

; JsListener (8 bytes, max 64)
%define LST_NODE_IDX    0       ; dword
%define LST_FN_IDX      4       ; dword
%define LST_SIZE        8
%define VM_MAX_LSTS     64

; KeyListener (8 bytes, max 16)
%define KLST_TYPE       0       ; dword (1=keydown, 2=keyup)
%define KLST_FN_IDX     4       ; dword
%define KLST_SIZE       8
%define VM_MAX_KEY_LSTS 16

; JsTimer (16 bytes, max 32)
%define TMR_ACTIVE      0       ; dword
%define TMR_FN_IDX      4       ; dword
%define TMR_DUE_MS      8       ; qword
%define TMR_SIZE        16
%define VM_MAX_TIMERS   32

; Tracked mmap block (16 bytes, max 64)
%define MMAP_PTR        0       ; qword
%define MMAP_LEN        8       ; qword
%define MMAP_SIZE       16
%define VM_MAX_MMAPS    64

; Tracked WasmInstance* (8 bytes, max 16)
%define VM_MAX_WASMS    16

; Closure environment JsEnv (1040 bytes, max 64)
%define ENV_VAR_COUNT   0       ; dword (0..16)
%define ENV_PAD         4       ; dword
%define ENV_VARS        8       ; 16 * 64 = 1024 bytes (JsVar)
%define ENV_MAX_VARS    16
%define ENV_SIZE        1040
%define VM_MAX_ENVS     64

; Heap Object JsHeapObj (1312 bytes, max 256)
%define OBJF_ACTIVE         0x01
%define OBJF_PROMISE        0x02
%define OBJF_RESPONSE       0x04
%define OBJF_SELF_RESOLVE   0x08
%define OBJF_AUDIONODE      0x10
%define OBJF_REJECTED       0x20
%define OBJF_PENDING        0x40
%define OBJF_CLASS          0x80
%define OBJF_MAP            0x100
%define OBJF_SET            0x200
%define OBJF_REGEXP         0x400
%define OBJF_URL            0x800
%define OBJF_URLSP          0x1000
%define OBJF_FORMDATA       0x2000
%define OBJF_MUTOBS         0x4000
%define OBJF_ARRAYBUF       0x8000

; localStorage KV entry (320 bytes, 64 entries in .bss)
%define LS_ACTIVE           0
%define LS_KEY_LEN          4
%define LS_VAL_LEN          8
%define LS_KEY              16          ; 64 bytes
%define LS_VAL              80          ; 240 bytes
%define LS_ENTRY_SIZE       320
%define LS_MAX_ENTRIES      64

; WebSocket client slot (512 bytes, 8 slots in .bss)
%define WS_VM_PTR           0           ; qword
%define WS_FD               8           ; dword (-1 if closed)
%define WS_IS_TLS           12          ; dword (1=wss, 0=ws)
%define WS_STATE            16          ; dword (0=connecting, 1=open, 2=closing, 3=closed)
%define WS_ONOPEN_FN        20          ; dword (-1 if none)
%define WS_ONMSG_FN         24          ; dword (-1 if none)
%define WS_ONCLOSE_FN       28          ; dword (-1 if none)
%define WS_OPEN_FIRED       32          ; dword
%define WS_TLS_OFF          64          ; TlsConn (448 bytes)
%define WS_SLOT_SIZE        512
%define WS_MAX_SLOTS        8

%define PROP_KEY_PTR    0       ; qword
%define PROP_KEY_LEN    8       ; qword
%define PROP_VAL        16      ; JsVal (24 bytes)
%define PROP_SIZE       40
%define HOBJ_MAX_PROPS  32

%define HOBJ_PROP_COUNT 0       ; dword
%define HOBJ_FLAGS      4       ; dword
%define HOBJ_EXTRA      8       ; qword (resp body_ptr)
%define HOBJ_EXTRA2     16      ; qword (resp body_len)
%define HOBJ_PROPS      24      ; 32 * 40 = 1280 bytes
%define HOBJ_SIZE       1312
%define VM_MAX_OBJS     256

; Heap Array JsHeapArr (32 bytes, max 256)
%define HARR_LEN        0       ; dword
%define HARR_CAP        4       ; dword
%define HARR_DATA       8       ; qword (JsVal* array)
%define HARR_FLAGS      16      ; dword (bit0=active, bit1=mmap_backed)
%define HARR_ALLOC_SZ   20      ; dword
%define HARR_SIZE       32
%define VM_MAX_ARRS     256

; JsVm Struct (458752 bytes = 448 KB demand-paged) + separate 512 KB GC arena
%define VM_DOC          0
%define VM_SRC          8
%define VM_SRC_LEN      16
%define VM_POS          24
%define VM_STEPS        32
%define VM_ERROR        36      ; 0=ok, 1=runtime/parse err, 2=JS throw
%define VM_RETURNING    40      ; 1 if returning from fn
%define VM_CALL_DEPTH   44
%define VM_SKIPPING     48
%define VM_VAR_COUNT    52
%define VM_FN_COUNT     56
%define VM_LST_COUNT    60
%define VM_ARENA_USED   64      ; dword
%define VM_TOK_KIND     68
%define VM_TOK_PTR      72
%define VM_TOK_LEN      80
%define VM_TOK_INT      88      ; int64 OR double bits for TOK_FLOAT
%define VM_RET_VAL      96      ; 24 bytes
%define VM_LAST_VAL     120     ; 24 bytes
%define VM_LAST_LV      144     ; 24 bytes
%define VM_ERR_MSG      168     ; 64 bytes
%define VM_ERR_LEN      232     ; dword
%define VM_JIT_USED     236     ; dword
%define VM_ARENA_PTR    240     ; qword (512 KB demand-paged arena)
%define VM_OBJ_COUNT    248     ; dword
%define VM_ARR_COUNT    252     ; dword
%define VM_SCOPE_DEPTH  256     ; dword
%define VM_BREAK_FLAG   260     ; dword (0=none, 1=break, 2=continue)
%define VM_RAF_FN       264     ; dword (-1 if none)
%define VM_KEY_LST_CNT  268     ; dword
%define VM_ENV_COUNT    272     ; dword
%define VM_MMAP_COUNT   276     ; dword
%define VM_WASM_COUNT   280     ; dword
%define VM_KEY_EV_OBJ   284     ; dword (-1 until allocated)
%define VM_THROW_VAL    288     ; 24 bytes (JsVal)
%define VM_THIS_VAL     312     ; 24 bytes (current 'this' JsVal)
%define VM_CUR_CTOR     336     ; dword (active class HOBJ id for super())
%define VM_IN_NEW       340     ; dword (1 while parsing 'new Ctor(...)')
%define VM_MT_HEAD      344     ; dword (microtask queue head)
%define VM_MT_TAIL      348     ; dword (microtask queue tail)
%define VM_OBS_CNT      352     ; dword (MutationObserver count, max 16)
%define VM_SHADOW_CNT   356     ; dword (ShadowRoot binding count, max 32)
%define VM_CAN_REGEX    360     ; dword (1 if '/' starts regex literal)
%define VM_VARS_OFF     512     ; 256 * 64 = 16384 -> 16896
%define VM_FUNCS_OFF    16896   ; 128 * 192 = 24576 -> 41472
%define VM_LSTS_OFF     41472   ; 64 * 8 = 512 -> 41984
%define VM_KEY_LSTS_OFF 41984   ; 16 * 8 = 128 -> 42112
%define VM_TIMERS_OFF   42112   ; 32 * 16 = 512 -> 42624
%define VM_MMAPS_OFF    42624   ; 64 * 16 = 1024 -> 43648
%define VM_WASMS_OFF    43648   ; 16 * 8 = 128 -> 43776
%define VM_ENVS_OFF     44032   ; 64 * 1040 = 66560 -> 110592
%define VM_OBJS_OFF     110592  ; 256 * 1312 = 335872 -> 446464
%define VM_ARRS_OFF     446464  ; 256 * 32 = 8192 -> 454656
; Phase 5 Tables in reserved JsVm tail (454656..458751 = 4096 bytes)
%define VM_MT_OFF       454656  ; 32 * 64 = 2048 bytes (Microtask queue)
%define VM_MT_CAP       32
%define MT_FN_IDX       0       ; dword
%define MT_PROMISE_ID   4       ; dword (-1 if none)
%define MT_ARG          8       ; 24 bytes (JsVal)
%define MT_IS_CATCH     32      ; dword
%define MT_SIZE         64
%define VM_OBS_OFF      456704  ; 16 * 16 = 256 bytes (MutationObservers)
%define VM_OBS_CAP      16
%define OBS_ACTIVE      0       ; dword
%define OBS_TARGET      4       ; dword (node_idx)
%define OBS_CB_FN       8       ; dword (fn_idx)
%define OBS_OBJ_ID      12      ; dword (observer HOBJ id)
%define OBS_SIZE        16
%define VM_SHADOW_OFF   456960  ; 32 * 8 = 256 bytes (ShadowRoot bindings)
%define VM_SHADOW_CAP   32
%define SHD_HOST        0       ; dword (host node_idx)
%define SHD_ROOT        4       ; dword (shadow root node_idx)
%define SHD_SIZE        8
%define VM_TOTAL_SIZE   458752
%define VM_ARENA_CAP    524288  ; 512 KB demand-paged swappable arena
%define VM_MAX_STEPS    2000000
%define VM_MAX_DEPTH    48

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
%define TOK_FLOAT       34
%define TOK_LBRACK      35
%define TOK_RBRACK      36
%define TOK_BITAND      37
%define TOK_BITOR       38
%define TOK_BITXOR      39
%define TOK_BITNOT      40
%define TOK_SHL         41
%define TOK_SAR         42
%define TOK_SHR         43
%define TOK_ARROW       44
%define TOK_REGEX       45

%define KW_LET          50
%define KW_VAR          51
%define KW_CONST        52
%define KW_IF           53
%define KW_ELSE         54
%define KW_WHILE        55
%define KW_FOR          56
%define KW_FUNCTION     57
%define KW_RETURN       58
%define KW_TRUE         59
%define KW_FALSE        60
%define KW_NULL         61
%define KW_UNDEFINED    62
%define KW_TYPEOF       63
%define KW_TRY          64
%define KW_CATCH        65
%define KW_FINALLY      66
%define KW_THROW        67
%define KW_NEW          68
%define KW_BREAK        69
%define KW_CONTINUE     70
%define KW_UNSUP        71
%define KW_CLASS        72
%define KW_EXTENDS      73
%define KW_THIS         74
%define KW_SUPER        75
%define KW_ASYNC        76
%define KW_AWAIT        77
%define TOK_BAD         99

section .rodata

align 8
f64_pi:             dq 0x400921FB54442D18       ; 3.14159265358979323846
f64_ten:            dq 0x4024000000000000       ; 10.0
f64_one:            dq 0x3FF0000000000000       ; 1.0
f64_half:           dq 0x3FE0000000000000       ; 0.5
f64_1e6:            dq 0x412E848000000000       ; 1000000.0
f64_1e15:           dq 0x430C6BF526340000       ; 1e15
f64_abs_mask:       dq 0x7FFFFFFFFFFFFFFF
f64_sign_mask:      dq 0x8000000000000000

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
s_kw_try:           db "try", 0
s_kw_catch:         db "catch", 0
s_kw_finally:       db "finally", 0
s_kw_throw:         db "throw", 0
s_kw_new:           db "new", 0
s_kw_break:         db "break", 0
s_kw_continue:      db "continue", 0
s_kw_class:         db "class", 0
s_kw_extends:       db "extends", 0
s_kw_this:          db "this", 0
s_kw_super:         db "super", 0
s_kw_import:        db "import", 0
s_kw_export:        db "export", 0
s_kw_async:         db "async", 0
s_kw_await:         db "await", 0
s_kw_switch:        db "switch", 0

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
    dq s_kw_try
    dd 3, KW_TRY
    dq s_kw_catch
    dd 5, KW_CATCH
    dq s_kw_finally
    dd 7, KW_FINALLY
    dq s_kw_throw
    dd 5, KW_THROW
    dq s_kw_new
    dd 3, KW_NEW
    dq s_kw_break
    dd 5, KW_BREAK
    dq s_kw_continue
    dd 8, KW_CONTINUE
    dq s_kw_class
    dd 5, KW_CLASS
    dq s_kw_extends
    dd 7, KW_EXTENDS
    dq s_kw_this
    dd 4, KW_THIS
    dq s_kw_super
    dd 5, KW_SUPER
    dq s_kw_import
    dd 6, KW_UNSUP
    dq s_kw_export
    dd 6, KW_UNSUP
    dq s_kw_async
    dd 5, KW_ASYNC
    dq s_kw_await
    dd 5, KW_AWAIT
    dq s_kw_switch
    dd 6, KW_UNSUP
%define KW_COUNT 30

; Built-in globals & namespaces
s_document:         db "document", 0
s_window:           db "window", 0
s_console:          db "console", 0
s_Math:             db "Math", 0
s_JSON:             db "JSON", 0
s_WebAssembly:      db "WebAssembly", 0
s_fetch:            db "fetch", 0
s_setTimeout:       db "setTimeout", 0
s_raf:              db "requestAnimationFrame", 0
s_parseInt:         db "parseInt", 0
s_parseFloat:       db "parseFloat", 0
s_Uint8Array:       db "Uint8Array", 0
s_jit_bench_fn:     db "assembliumJitBench", 0

; Properties & methods
s_log:              db "log", 0
s_title:            db "title", 0
s_body:             db "body", 0
s_getElementById:   db "getElementById", 0
s_querySelector:    db "querySelector", 0
s_querySelectorAll: db "querySelectorAll", 0
s_createElement:    db "createElement", 0
s_appendChild:      db "appendChild", 0
s_removeChild:      db "removeChild", 0
s_classList:        db "classList", 0
s_add:              db "add", 0
s_remove:           db "remove", 0
s_toggle:           db "toggle", 0
s_contains:         db "contains", 0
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
s_keydown:          db "keydown", 0
s_keyup:            db "keyup", 0
s_onclick:          db "onclick", 0
s_src:              db "src", 0
s_type:             db "type", 0
s_text_js:          db "text/javascript", 0
s_app_js:           db "application/javascript", 0
s_length:           db "length", 0
s_push:             db "push", 0
s_pop:              db "pop", 0
s_join:             db "join", 0
s_slice:            db "slice", 0
s_indexOf:          db "indexOf", 0
s_split:            db "split", 0
s_toUpperCase:      db "toUpperCase", 0
s_toLowerCase:      db "toLowerCase", 0
s_trim:             db "trim", 0
s_charCodeAt:       db "charCodeAt", 0
s_charAt:           db "charAt", 0
s_subarray:         db "subarray", 0
s_PI:               db "PI", 0
s_sin:              db "sin", 0
s_cos:              db "cos", 0
s_sqrt:             db "sqrt", 0
s_floor:            db "floor", 0
s_ceil:             db "ceil", 0
s_round:            db "round", 0
s_abs:              db "abs", 0
s_min:              db "min", 0
s_max:              db "max", 0
s_imul:             db "imul", 0
s_parse:            db "parse", 0
s_stringify:        db "stringify", 0
s_then:             db "then", 0
s_ok:               db "ok", 0
s_status:           db "status", 0
s_text:             db "text", 0
s_json:             db "json", 0
s_arrayBuffer:      db "arrayBuffer", 0
s_pv_key:           db "__v", 0
s_getContext:       db "getContext", 0
s_fillStyle:        db "fillStyle", 0
s_fillRect:         db "fillRect", 0
s_clearRect:        db "clearRect", 0
s_fillText:         db "fillText", 0
s_createImageData:  db "createImageData", 0
s_putImageData:     db "putImageData", 0
s_putMemoryImage:   db "putMemoryImage", 0
s_width:            db "width", 0
s_height:           db "height", 0
s_data:             db "data", 0
s_instantiate:      db "instantiate", 0
s_instance:         db "instance", 0
s_exports:          db "exports", 0
s_memory:           db "memory", 0
s_memorySlice:      db "memorySlice", 0
s_key:              db "key", 0
s_keyCode:          db "keyCode", 0

; Key name strings for js_dispatch_key
s_k_up:             db "ArrowUp", 0
s_k_down:           db "ArrowDown", 0
s_k_left:           db "ArrowLeft", 0
s_k_right:          db "ArrowRight", 0
s_k_enter:          db "Enter", 0
s_k_esc:            db "Escape", 0
s_k_bs:             db "Backspace", 0
s_k_tab:            db "Tab", 0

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

; Stringification literals
s_elem_str:         db "[Element]", 0
s_fn_str:           db "[Function]", 0
s_obj_str:          db "[Object]", 0
s_nan_str:          db "NaN", 0
s_inf_str:          db "Infinity", 0
s_typeof_num:       db "number", 0
s_typeof_str:       db "string", 0
s_typeof_bool:      db "boolean", 0
s_typeof_obj:       db "object", 0
s_typeof_fn:        db "function", 0
s_typeof_undef:     db "undefined", 0
s_comma:            db ",", 0
s_sp:               db " "
s_nl:               db 10

; Error messages
err_syntax:         db "SyntaxError: unsupported expression", 0
err_unexpected:     db "SyntaxError: unexpected token", 0
err_steps:          db "RuntimeError: step limit exceeded", 0
err_depth:          db "RuntimeError: stack overflow", 0
err_lval:           db "SyntaxError: invalid assignment target", 0
err_oom:            db "RuntimeError: out of memory", 0
err_json:           db "SyntaxError: invalid JSON", 0
err_wasm:           db "RuntimeError: WebAssembly instantiate failed", 0

; Phase 4 Web APIs: localStorage, cookie, WebSocket, WebGL, Web Audio
align 8
f64_255:            dq 0x406FE00000000000       ; 255.0
f64_440:            dq 0x407B800000000000       ; 440.0

s_localStorage:     db "localStorage", 0
s_getItem:          db "getItem", 0
s_setItem:          db "setItem", 0
s_removeItem:       db "removeItem", 0
s_clear:            db "clear", 0
s_cookie:           db "cookie", 0
s_localhost:        db "localhost", 0

s_WebSocket:        db "WebSocket", 0
s_readyState:       db "readyState", 0
s_onmessage:        db "onmessage", 0
s_onopen:           db "onopen", 0
s_onclose:          db "onclose", 0
s_send:             db "send", 0
s_close:            db "close", 0
s_poll:             db "poll", 0
s_ws_hdr1:          db "GET "
s_ws_hdr2:          db " HTTP/1.1", 13, 10, "Host: "
s_ws_hdr3:          db 13, 10, "Upgrade: websocket", 13, 10, "Connection: Upgrade", 13, 10, "Sec-WebSocket-Key: "
s_ws_hdr4:          db 13, 10, "Sec-WebSocket-Version: 13", 13, 10, 13, 10
s_ws_101:           db " 101 ", 0

s_webgl:            db "webgl", 0
s_exp_webgl:        db "experimental-webgl", 0
s_clearColor:       db "clearColor", 0
s_viewport:         db "viewport", 0
s_enable:           db "enable", 0
s_setMVP:           db "setMVP", 0
s_setLight:         db "setLight", 0
s_setWireframe:     db "setWireframe", 0
s_drawTriangles:    db "drawTriangles", 0
s_drawTorus:        db "drawTorus", 0
s_drawIcosahedron:  db "drawIcosahedron", 0
s_drawCube:         db "drawCube", 0
s_drawPreset:       db "drawPreset", 0
s_COLOR_BUF_BIT:    db "COLOR_BUFFER_BIT", 0
s_DEPTH_BUF_BIT:    db "DEPTH_BUFFER_BIT", 0
s_DEPTH_TEST:       db "DEPTH_TEST", 0
s_TRIANGLES:        db "TRIANGLES", 0

s_AudioContext:     db "AudioContext", 0
s_OfflineAudioCtx:  db "OfflineAudioContext", 0
s_createOsc:        db "createOscillator", 0
s_createGain:       db "createGain", 0
s_getWaveform:      db "getWaveform", 0
s_reset:            db "reset", 0
s_destination:      db "destination", 0
s_sampleRate:       db "sampleRate", 0
s_currentTime:      db "currentTime", 0
s_frequency:        db "frequency", 0
s_gain:             db "gain", 0
s_connect:          db "connect", 0
s_start:            db "start", 0
s_stop:             db "stop", 0
s_sine:             db "sine", 0
s_square:           db "square", 0
s_sawtooth:         db "sawtooth", 0
s_triangle:         db "triangle", 0

; Phase 5 SPA / ES6 / Web API Strings
s_Promise:          db "Promise", 0
s_Map:              db "Map", 0
s_Set:              db "Set", 0
s_ArrayBuffer:      db "ArrayBuffer", 0
s_Int32Array:       db "Int32Array", 0
s_Float64Array:     db "Float64Array", 0
s_RegExp:           db "RegExp", 0
s_URL:              db "URL", 0
s_URLSearchParams:  db "URLSearchParams", 0
s_FormData:         db "FormData", 0
s_MutationObserver: db "MutationObserver", 0
s_Object:           db "Object", 0
s_Array:            db "Array", 0

s_dunder_proto:     db "__proto__", 0
s_prototype:        db "prototype", 0
s_constructor:      db "constructor", 0
s_dunder_ctor:      db "__ctor__", 0
s_dunder_super:     db "__super__", 0
s_dunder_err:       db "__err", 0
s_dunder_on_ok:     db "__on_ok", 0
s_dunder_on_err:    db "__on_err", 0
s_dunder_next_p:    db "__next_p", 0

s_resolve:          db "resolve", 0
s_reject:           db "reject", 0
s_catch:            db "catch", 0
s_set:              db "set", 0
s_get:              db "get", 0
s_has:              db "has", 0
s_delete:           db "delete", 0
s_size:             db "size", 0
s_byteLength:       db "byteLength", 0
s_test:             db "test", 0
s_match:            db "match", 0
s_replace:          db "replace", 0
s_source:           db "source", 0
s_flags:            db "flags", 0
s_protocol:         db "protocol", 0
s_hostname:         db "hostname", 0
s_pathname:         db "pathname", 0
s_search:           db "search", 0
s_searchParams:     db "searchParams", 0
s_href:             db "href", 0
s_toString:         db "toString", 0
s_append:           db "append", 0
s_observe:          db "observe", 0
s_disconnect:       db "disconnect", 0
s_attachShadow:     db "attachShadow", 0
s_shadowRoot:       db "shadowRoot", 0
s_target:           db "target", 0
s_childList:        db "childList", 0
s_attributes:       db "attributes", 0
s_characterData:    db "characterData", 0
s_map:              db "map", 0
s_filter:           db "filter", 0
s_forEach:          db "forEach", 0
s_keys:             db "keys", 0
s_assign:           db "assign", 0
s_create:           db "create", 0
s_isArray:          db "isArray", 0
s_slash_root:       db "/", 0
s_empty_str:        db "", 0

section .bss
alignb 16
g_local_storage:    resb LS_MAX_ENTRIES * LS_ENTRY_SIZE
g_ws_slots:         resb WS_MAX_SLOTS * WS_SLOT_SIZE
g_webgl_clear_col:  resd MAX_CANVASES

section .data
global g_js_jit_enabled, g_js_jit_used
g_js_jit_enabled:   dd 1
g_js_jit_used:      dd 0

section .text

global js_vm_init, js_vm_free, js_run_scripts, js_eval, js_trigger_click
global js_vm_get_fn_info, js_vm_get_jit_used
global js_has_raf, js_tick_timers, js_dispatch_key

; ============================================================================
; js_vm_init(rdi=doc_ptr) -> rax = 0 ok, -1 err
; Demand-paged anonymous mmap (kernel zero-initialized; no full memset!).
; ============================================================================
js_vm_init:
    push rbx
    push r12
    mov rbx, rdi
    cmp qword [rbx + DOC_JS_VM_PTR], 0
    jne .already
    mov rdi, VM_TOTAL_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov r12, rax
    mov rdi, VM_ARENA_CAP
    call mem_alloc_pages
    test rax, rax
    jz .fail_vm
    mov [r12 + VM_ARENA_PTR], rax
    mov [r12 + VM_DOC], rbx
    mov dword [r12 + VM_RAF_FN], -1
    mov dword [r12 + VM_KEY_EV_OBJ], -1
    mov dword [r12 + VM_CUR_CTOR], -1
    mov dword [r12 + VM_CAN_REGEX], 1
    mov [rbx + DOC_JS_VM_PTR], r12
.already:
    xor eax, eax
    pop r12
    pop rbx
    ret
.fail_vm:
    mov rdi, r12
    mov rsi, VM_TOTAL_SIZE
    call mem_free_pages
.fail:
    mov rax, -1
    pop r12
    pop rbx
    ret

; ============================================================================
; js_vm_free(rdi=doc_ptr)
; ============================================================================
js_vm_free:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, [rbx + DOC_JS_VM_PTR]
    test r12, r12
    jz .done

    ; Free JIT code pages
    mov rdi, r12
    call js_jit_free

    ; Close any WebSocket connections owned by this VM
    mov rdi, r12
    call vm_ws_close_all

    ; Free tracked WasmInstance* handles
    xor r13d, r13d
.wasm_l:
    cmp r13d, [r12 + VM_WASM_COUNT]
    jae .mmaps
    mov rdi, [r12 + VM_WASMS_OFF + r13 * 8]
    test rdi, rdi
    jz .wasm_n
    call wasm_free
.wasm_n:
    inc r13d
    jmp .wasm_l

.mmaps:
    xor r13d, r13d
.mm_l:
    cmp r13d, [r12 + VM_MMAP_COUNT]
    jae .free_arena
    shl r13, 4
    mov rdi, [r12 + VM_MMAPS_OFF + r13 + MMAP_PTR]
    mov rsi, [r12 + VM_MMAPS_OFF + r13 + MMAP_LEN]
    shr r13, 4
    test rdi, rdi
    jz .mm_n
    call mem_free_pages
.mm_n:
    inc r13d
    jmp .mm_l

.free_arena:
    mov rdi, [r12 + VM_ARENA_PTR]
    test rdi, rdi
    jz .free_vm
    mov rsi, VM_ARENA_CAP
    call mem_free_pages
.free_vm:
    mov rdi, r12
    mov rsi, VM_TOTAL_SIZE
    call mem_free_pages
    mov qword [rbx + DOC_JS_VM_PTR], 0
.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: vm_mmap_alloc(rdi=vm, rsi=size) -> rax = ptr or 0 (tracked for free)
; ============================================================================
vm_mmap_alloc:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    mov eax, [rbx + VM_MMAP_COUNT]
    cmp eax, VM_MAX_MMAPS
    jae .oom
    mov rdi, r12
    call mem_alloc_pages
    test rax, rax
    jz .oom
    mov ecx, [rbx + VM_MMAP_COUNT]
    inc dword [rbx + VM_MMAP_COUNT]
    shl rcx, 4
    mov [rbx + VM_MMAPS_OFF + rcx + MMAP_PTR], rax
    mov [rbx + VM_MMAPS_OFF + rcx + MMAP_LEN], r12
    pop r12
    pop rbx
    ret
.oom:
    mov rdi, rbx
    lea rsi, [rel err_oom]
    call vm_set_error
    xor eax, eax
    pop r12
    pop rbx
    ret

; ============================================================================
; js_vm_get_fn_info(rdi=vm_ptr, rsi=fn_idx, rdx=out_info_ptr) -> rax = 0 ok, -1 err
; Returns -1 for closure/arrow-expr functions so JIT safely falls back to VM.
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
    ; Skip JIT for closure-capturing or single-expr arrow functions
    cmp dword [rcx + FN_ENV_ID], 0
    jge .bad
    test dword [rcx + FN_FLAGS], FN_FLAG_EXPR
    jnz .bad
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
; Internal: vm_arena_alloc(rdi=vm, rsi=size) -> rax = 8-byte aligned ptr (or 0)
; ============================================================================
vm_arena_alloc:
    mov eax, [rdi + VM_ARENA_USED]
    add eax, 7
    and eax, ~7
    mov rcx, rax
    add rcx, rsi
    cmp rcx, VM_ARENA_CAP
    ja .oom
    mov [rdi + VM_ARENA_USED], ecx
    add rax, [rdi + VM_ARENA_PTR]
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
; Internal: vm_maybe_gc(rdi=vm)
; Safe stop-the-world arena compactor & dead HOBJ reclaimer called ONLY at
; frame boundaries (VM_CALL_DEPTH == 0) so 60 FPS rAF loops never OOM.
; ============================================================================
vm_maybe_gc:
    cmp dword [rdi + VM_CALL_DEPTH], 0
    jne .ret_fast
    cmp dword [rdi + VM_ARENA_USED], 327680
    ja .do_gc
    cmp dword [rdi + VM_OBJ_COUNT], 120
    jae .do_gc
    cmp dword [rdi + VM_ARR_COUNT], 120
    jae .do_gc
.ret_fast:
    ret
.do_gc:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [rsp..31]=live_obj_bitmap (256 bits), [rsp+32..63]=live_arr_bitmap (256 bits),
    ;        [rsp+64..79]=live_fn_bitmap (128 bits), [rsp+80]=old_arena, [rsp+88]=new_arena
    sub rsp, 112
    mov rbx, rdi
    mov rdi, rsp
    mov esi, 80
    call mem_zero

    ; Step 1: Mark root HOBJ/HARR/FN IDs from key_ev, this, microtasks, listeners, timers, rAF, observers, vars
    mov eax, [rbx + VM_KEY_EV_OBJ]
    test eax, eax
    js .m_this
    bts [rsp], eax
.m_this:
    lea rsi, [rbx + VM_THIS_VAL]
    call .mark_val
.m_raf:
    mov eax, [rbx + VM_RAF_FN]
    cmp eax, VM_MAX_FUNCS
    jae .m_lsts
    bts [rsp + 64], eax
.m_lsts:
    xor ecx, ecx
.ml_l:
    cmp ecx, [rbx + VM_LST_COUNT]
    jae .m_klsts
    mov eax, [rbx + VM_LSTS_OFF + rcx*8 + LST_FN_IDX]
    cmp eax, VM_MAX_FUNCS
    jae .ml_n
    bts [rsp + 64], eax
.ml_n:
    inc ecx
    jmp .ml_l
.m_klsts:
    xor ecx, ecx
.mkl_l:
    cmp ecx, [rbx + VM_KEY_LST_CNT]
    jae .m_tmrs
    mov eax, [rbx + VM_KEY_LSTS_OFF + rcx*8 + KLST_FN_IDX]
    cmp eax, VM_MAX_FUNCS
    jae .mkl_n
    bts [rsp + 64], eax
.mkl_n:
    inc ecx
    jmp .mkl_l
.m_tmrs:
    xor ecx, ecx
.mtm_l:
    cmp ecx, VM_MAX_TIMERS
    jae .m_obs
    mov rax, rcx
    shl rax, 4
    cmp dword [rbx + VM_TIMERS_OFF + rax + TMR_ACTIVE], 0
    je .mtm_n
    mov eax, [rbx + VM_TIMERS_OFF + rax + TMR_FN_IDX]
    cmp eax, VM_MAX_FUNCS
    jae .mtm_n
    bts [rsp + 64], eax
.mtm_n:
    inc ecx
    jmp .mtm_l
.m_obs:
    xor ecx, ecx
.mob_l:
    cmp ecx, VM_OBS_CAP
    jae .m_mt
    mov rax, rcx
    shl rax, 4
    cmp dword [rbx + VM_OBS_OFF + rax + OBS_ACTIVE], 0
    je .mob_n
    mov edx, [rbx + VM_OBS_OFF + rax + OBS_CB_FN]
    cmp edx, VM_MAX_FUNCS
    jae .mob_o
    bts [rsp + 64], edx
.mob_o:
    mov edx, [rbx + VM_OBS_OFF + rax + OBS_OBJ_ID]
    cmp edx, VM_MAX_OBJS
    jae .mob_n
    bts [rsp], edx
.mob_n:
    inc ecx
    jmp .mob_l
.m_mt:
    mov ecx, [rbx + VM_MT_HEAD]
.mmt_l:
    cmp ecx, [rbx + VM_MT_TAIL]
    je .m_vars
    mov eax, ecx
    and eax, VM_MT_CAP - 1
    shl rax, 6
    lea r8, [rbx + VM_MT_OFF + rax]
    mov edx, [r8 + MT_FN_IDX]
    cmp edx, VM_MAX_FUNCS
    jae .mmt_p
    bts [rsp + 64], edx
.mmt_p:
    mov edx, [r8 + MT_PROMISE_ID]
    cmp edx, VM_MAX_OBJS
    jae .mmt_arg
    bts [rsp], edx
.mmt_arg:
    lea rsi, [r8 + MT_ARG]
    call .mark_val
    inc ecx
    jmp .mmt_l
.m_vars:
    xor ecx, ecx
.mv_l:
    cmp ecx, [rbx + VM_VAR_COUNT]
    jae .m_trans_pass
    mov rax, rcx
    shl rax, 6
    lea rsi, [rbx + VM_VARS_OFF + rax + VAR_VAL]
    call .mark_val
    inc ecx
    jmp .mv_l

.m_trans_pass:
    ; 6 transitive passes across marked objects, arrays, and closure envs of reachable functions!
    mov r15d, 6
.mp_outer:
    ; Mark envs of reachable functions ONLY (dead arrow closures do NOT pin old VDOM trees!)
    xor ecx, ecx
.mf_l:
    cmp ecx, [rbx + VM_FN_COUNT]
    jae .mp_s
    bt [rsp + 64], ecx
    jnc .mf_n
    imul rax, rcx, FN_SIZE
    mov edx, [rbx + VM_FUNCS_OFF + rax + FN_ENV_ID]
    test edx, edx
    js .mf_n
    cmp edx, [rbx + VM_ENV_COUNT]
    jae .mf_n
    imul rax, rdx, ENV_SIZE
    lea r8, [rbx + VM_ENVS_OFF + rax]
    xor r9d, r9d
.mf_ev:
    cmp r9d, [r8 + ENV_VAR_COUNT]
    jae .mf_n
    mov rdx, r9
    shl rdx, 6
    lea rsi, [r8 + ENV_VARS + rdx + VAR_VAL]
    call .mark_val
    inc r9d
    jmp .mf_ev
.mf_n:
    inc ecx
    jmp .mf_l

.mp_s:
    ; Mark children of marked HOBJs
    xor ecx, ecx
.mp_l:
    cmp ecx, [rbx + VM_OBJ_COUNT]
    jae .ma_pass
    bt [rsp], ecx
    jnc .mp_n
    imul rax, rcx, HOBJ_SIZE
    lea r8, [rbx + VM_OBJS_OFF + rax]
    ; Mark internal backing arrays of Map/Set/URLSearchParams/FormData
    test dword [r8 + HOBJ_FLAGS], OBJF_MAP | OBJF_SET | OBJF_URLSP | OBJF_FORMDATA
    jz .mp_props
    mov edx, [r8 + HOBJ_EXTRA]
    cmp edx, VM_MAX_ARRS
    jae .mp_ex2
    bts [rsp + 32], edx
.mp_ex2:
    test dword [r8 + HOBJ_FLAGS], OBJF_MAP | OBJF_URLSP | OBJF_FORMDATA
    jz .mp_props
    mov edx, [r8 + HOBJ_EXTRA2]
    cmp edx, VM_MAX_ARRS
    jae .mp_props
    bts [rsp + 32], edx
.mp_props:
    xor r9d, r9d
.mp_p:
    cmp r9d, [r8 + HOBJ_PROP_COUNT]
    jae .mp_n
    imul rdx, r9, PROP_SIZE
    lea rsi, [r8 + HOBJ_PROPS + rdx + PROP_VAL]
    call .mark_val
    inc r9d
    jmp .mp_p
.mp_n:
    inc ecx
    jmp .mp_l

.ma_pass:
    ; Mark elements of marked HARRs
    xor ecx, ecx
.ma_l:
    cmp ecx, [rbx + VM_ARR_COUNT]
    jae .mp_od
    bt [rsp + 32], ecx
    jnc .ma_n
    mov rax, rcx
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    test dword [r8 + HARR_FLAGS], 1
    jz .ma_n
    mov r9, [r8 + HARR_DATA]
    xor r10d, r10d
.ma_e:
    cmp r10d, [r8 + HARR_LEN]
    jae .ma_n
    imul rdx, r10, VAL_SIZE
    lea rsi, [r9 + rdx]
    call .mark_val
    inc r10d
    jmp .ma_e
.ma_n:
    inc ecx
    jmp .ma_l

.mp_od:
    dec r15d
    jnz .mp_outer

    ; Sweep unmarked HOBJ slots
    xor ecx, ecx
.sw_l:
    cmp ecx, [rbx + VM_OBJ_COUNT]
    jae .sw_arrs
    bt [rsp], ecx
    jc .sw_n
    imul rax, rcx, HOBJ_SIZE
    mov dword [rbx + VM_OBJS_OFF + rax + HOBJ_FLAGS], 0
    mov dword [rbx + VM_OBJS_OFF + rax + HOBJ_PROP_COUNT], 0
.sw_n:
    inc ecx
    jmp .sw_l

    ; Sweep unmarked HARR slots
.sw_arrs:
    xor ecx, ecx
.swa_l:
    cmp ecx, [rbx + VM_ARR_COUNT]
    jae .arena_swap
    bt [rsp + 32], ecx
    jc .swa_n
    mov rax, rcx
    shl rax, 5
    mov dword [rbx + VM_ARRS_OFF + rax + HARR_FLAGS], 0
    mov dword [rbx + VM_ARRS_OFF + rax + HARR_LEN], 0
    mov dword [rbx + VM_ARRS_OFF + rax + HARR_CAP], 0
    mov qword [rbx + VM_ARRS_OFF + rax + HARR_DATA], 0
.swa_n:
    inc ecx
    jmp .swa_l

.arena_swap:
    cmp dword [rbx + VM_ARENA_USED], 327680
    jbe .gc_done
    cmp dword [rbx + VM_TOK_KIND], TOK_STR
    je .gc_done
    mov rdi, VM_ARENA_CAP
    call mem_alloc_pages
    test rax, rax
    jz .gc_done
    mov r12, [rbx + VM_ARENA_PTR]       ; old_arena
    mov [rsp + 80], r12
    mov [rsp + 88], rax                 ; new_arena
    mov [rbx + VM_ARENA_PTR], rax
    mov dword [rbx + VM_ARENA_USED], 0

    ; Relocate helper macro-like local call: .reloc_ptr(rdi=ptr, rsi=byte_len) -> rax=new_ptr
    ; 1. Functions
    xor r13d, r13d
.rf_l:
    cmp r13d, [rbx + VM_FN_COUNT]
    jae .rv_s
    imul rax, r13, FN_SIZE
    lea r14, [rbx + VM_FUNCS_OFF + rax]
    mov rdi, [r14 + FN_BODY_PTR]
    mov rsi, [r14 + FN_BODY_LEN]
    inc rsi
    call .reloc_ptr
    mov [r14 + FN_BODY_PTR], rax
    inc r13d
    jmp .rf_l

    ; 2. Variables
.rv_s:
    xor r13d, r13d
.rv_l:
    cmp r13d, [rbx + VM_VAR_COUNT]
    jae .re_s
    mov rax, r13
    shl rax, 6
    lea r14, [rbx + VM_VARS_OFF + rax + VAR_VAL]
    call .reloc_val
    inc r13d
    jmp .rv_l

    ; 3. Closure Envs
.re_s:
    xor r13d, r13d
.re_l:
    cmp r13d, [rbx + VM_ENV_COUNT]
    jae .ro_s
    imul rax, r13, ENV_SIZE
    lea r14, [rbx + VM_ENVS_OFF + rax]
    xor r15d, r15d
.re_v:
    cmp r15d, [r14 + ENV_VAR_COUNT]
    jae .re_n
    mov rax, r15
    shl rax, 6
    push r14
    lea r14, [r14 + ENV_VARS + rax + VAR_VAL]
    call .reloc_val
    pop r14
    inc r15d
    jmp .re_v
.re_n:
    inc r13d
    jmp .re_l

    ; 4. Active Heap Objects
.ro_s:
    xor r13d, r13d
.ro_l:
    cmp r13d, [rbx + VM_OBJ_COUNT]
    jae .ra_s
    imul rax, r13, HOBJ_SIZE
    lea r14, [rbx + VM_OBJS_OFF + rax]
    test dword [r14 + HOBJ_FLAGS], OBJF_ACTIVE
    jz .ro_n
    ; Response body or ArrayBuffer if in old arena
    test dword [r14 + HOBJ_FLAGS], OBJF_RESPONSE | OBJF_ARRAYBUF
    jz .ro_props
    mov rdi, [r14 + HOBJ_EXTRA]
    mov rsi, [r14 + HOBJ_EXTRA2]
    inc rsi
    call .reloc_ptr
    mov [r14 + HOBJ_EXTRA], rax
.ro_props:
    xor r15d, r15d
.ro_p:
    cmp r15d, [r14 + HOBJ_PROP_COUNT]
    jae .ro_n
    imul rax, r15, PROP_SIZE
    mov rdi, [r14 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    mov rsi, [r14 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    inc rsi
    push rax
    call .reloc_ptr
    pop rcx
    mov [r14 + HOBJ_PROPS + rcx + PROP_KEY_PTR], rax
    push r14
    lea r14, [r14 + HOBJ_PROPS + rcx + PROP_VAL]
    call .reloc_val
    pop r14
    inc r15d
    jmp .ro_p
.ro_n:
    inc r13d
    jmp .ro_l

    ; 5. Active Heap Arrays
.ra_s:
    xor r13d, r13d
.ra_l:
    cmp r13d, [rbx + VM_ARR_COUNT]
    jae .free_old_arena
    mov rax, r13
    shl rax, 5
    lea r14, [rbx + VM_ARRS_OFF + rax]
    test dword [r14 + HARR_FLAGS], 1
    jz .ra_n
    mov eax, [r14 + HARR_CAP]
    imul rsi, rax, VAL_SIZE
    mov rdi, [r14 + HARR_DATA]
    call .reloc_ptr
    mov [r14 + HARR_DATA], rax
    xor r15d, r15d
.ra_e:
    cmp r15d, [r14 + HARR_LEN]
    jae .ra_n
    imul rcx, r15, VAL_SIZE
    push r14
    mov r14, [r14 + HARR_DATA]
    add r14, rcx
    call .reloc_val
    pop r14
    inc r15d
    jmp .ra_e
.ra_n:
    inc r13d
    jmp .ra_l

.free_old_arena:
    mov rdi, r12
    mov rsi, VM_ARENA_CAP
    call mem_free_pages

.gc_done:
    add rsp, 112
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; Local helper: .mark_val(rsi=JsVal*, [rsp+8]=obj_bmp, [rsp+40]=arr_bmp, [rsp+72]=fn_bmp)
.mark_val:
    mov eax, [rsi + VAL_TYPE]
    cmp eax, JVT_HOBJ
    je .mv_obj
    cmp eax, JVT_ARR
    je .mv_arr
    cmp eax, JVT_FN
    jne .mv_ret
    mov edx, [rsi + VAL_DATA]
    cmp edx, VM_MAX_FUNCS
    jae .mv_ret
    bts [rsp + 8 + 64], edx
    ret
.mv_arr:
    mov edx, [rsi + VAL_DATA]
    cmp edx, VM_MAX_ARRS
    jae .mv_ret
    bts [rsp + 8 + 32], edx
    ret
.mv_obj:
    mov edx, [rsi + VAL_DATA]
    cmp edx, VM_MAX_OBJS
    jae .mv_ret
    bts [rsp + 8], edx
.mv_ret:
    ret

; Local helper: .reloc_ptr(rdi=ptr, rsi=size) -> rax=relocated_ptr (uses rbx=vm, r12=old_arena)
.reloc_ptr:
    mov rax, rdi
    cmp rdi, r12
    jb .rp_ret
    lea rcx, [r12 + VM_ARENA_CAP]
    cmp rdi, rcx
    jae .rp_ret
    push rdi
    push rsi
    mov rdi, rbx
    call vm_arena_alloc
    pop rdx
    pop rsi
    test rax, rax
    jz .rp_ret
    push rax
    mov rdi, rax
    call mem_copy
    pop rax
.rp_ret:
    ret

; Local helper: .reloc_val(r14=JsVal*)
.reloc_val:
    mov eax, [r14 + VAL_TYPE]
    cmp eax, JVT_STR
    je .rv_do
    cmp eax, JVT_BYTES
    jne .rv_ret
.rv_do:
    mov rdi, [r14 + VAL_DATA]
    mov rsi, [r14 + VAL_LEN]
    inc rsi
    call .reloc_ptr
    mov [r14 + VAL_DATA], rax
.rv_ret:
    ret

; ============================================================================
; Value Helpers
; ============================================================================
val_copy:
    mov rax, [rsi]
    mov [rdi], rax
    mov rax, [rsi + 8]
    mov [rdi + 8], rax
    mov rax, [rsi + 16]
    mov [rdi + 16], rax
    ret

val_set_null:
    mov qword [rdi], JVT_NULL
    mov qword [rdi + 8], 0
    mov qword [rdi + 16], 0
    ret

; val_is_truthy(rdi=val) -> eax = 1/0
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
    cmp eax, JVT_FLOAT
    je .chk_flt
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
.chk_flt:
    movsd xmm0, [rdi + VAL_DATA]
    xorpd xmm1, xmm1
    ucomisd xmm0, xmm1
    jp .false
    jne .true
.false:
    xor eax, eax
    ret
.true:
    mov eax, 1
    ret

; str_to_f64(rdi=ptr, rsi=len, rdx=out_f64_ptr) -> rax = consumed bytes
; Parses optional whitespace, sign, integer, .fraction, e/E exponent.
str_to_f64:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                ; ptr
    mov r12, rsi                ; len
    mov r13, rdx                ; out_f64_ptr
    xor r14, r14                ; pos
    xor ecx, ecx                ; neg = 0
    xorpd xmm0, xmm0            ; val = 0.0

.skip_ws:
    cmp r14, r12
    jae .done
    cmp byte [rbx + r14], ' '
    ja .chk_sign
    inc r14
    jmp .skip_ws

.chk_sign:
    cmp byte [rbx + r14], '-'
    jne .chk_plus
    mov ecx, 1
    inc r14
    jmp .int_part
.chk_plus:
    cmp byte [rbx + r14], '+'
    jne .int_part
    inc r14

.int_part:
    cmp r14, r12
    jae .apply_sign
    movzx eax, byte [rbx + r14]
    sub eax, '0'
    cmp eax, 9
    ja .chk_dot
    mulsd xmm0, [rel f64_ten]
    cvtsi2sd xmm1, eax
    addsd xmm0, xmm1
    inc r14
    jmp .int_part

.chk_dot:
    cmp r14, r12
    jae .apply_sign
    cmp byte [rbx + r14], '.'
    jne .chk_exp
    inc r14
    movsd xmm2, [rel f64_one]   ; scale = 1.0
.frac_loop:
    cmp r14, r12
    jae .chk_exp
    movzx eax, byte [rbx + r14]
    sub eax, '0'
    cmp eax, 9
    ja .chk_exp
    mulsd xmm2, [rel f64_ten]
    cvtsi2sd xmm1, eax
    divsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r14
    jmp .frac_loop

.chk_exp:
    cmp r14, r12
    jae .apply_sign
    movzx eax, byte [rbx + r14]
    cmp al, 'e'
    je .do_exp
    cmp al, 'E'
    jne .apply_sign
.do_exp:
    inc r14
    xor edx, edx                ; exp_neg = 0
    cmp r14, r12
    jae .apply_sign
    cmp byte [rbx + r14], '-'
    jne .exp_plus
    mov edx, 1
    inc r14
    jmp .exp_digits
.exp_plus:
    cmp byte [rbx + r14], '+'
    jne .exp_digits
    inc r14
.exp_digits:
    xor r8d, r8d                ; exp_val
.ed_l:
    cmp r14, r12
    jae .exp_apply
    movzx eax, byte [rbx + r14]
    sub eax, '0'
    cmp eax, 9
    ja .exp_apply
    imul r8d, 10
    add r8d, eax
    inc r14
    jmp .ed_l
.exp_apply:
    cmp r8d, 308
    jbe .ea_l
    mov r8d, 308
.ea_l:
    test r8d, r8d
    jz .apply_sign
    test edx, edx
    jnz .ea_div
    mulsd xmm0, [rel f64_ten]
    jmp .ea_n
.ea_div:
    divsd xmm0, [rel f64_ten]
.ea_n:
    dec r8d
    jmp .ea_l

.apply_sign:
    test ecx, ecx
    jz .done
    xorpd xmm0, [rel f64_sign_mask]
.done:
    movsd [r13], xmm0
    mov rax, r14
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; val_to_int(rdi=val) -> rax = int64
val_to_int:
    mov eax, [rdi + VAL_TYPE]
    cmp eax, JVT_INT
    je .ret_data
    cmp eax, JVT_BOOL
    je .ret_data
    cmp eax, JVT_FLOAT
    je .from_flt
    cmp eax, JVT_STR
    je .parse_str
    xor eax, eax
    ret
.ret_data:
    mov rax, [rdi + VAL_DATA]
    ret
.from_flt:
    cvttsd2si rax, qword [rdi + VAL_DATA]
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

; val_to_f64(rdi=val) -> xmm0 = double
val_to_f64:
    mov eax, [rdi + VAL_TYPE]
    cmp eax, JVT_FLOAT
    je .ret_flt
    cmp eax, JVT_INT
    je .from_int
    cmp eax, JVT_BOOL
    je .from_int
    cmp eax, JVT_STR
    je .from_str
    xorpd xmm0, xmm0
    ret
.ret_flt:
    movsd xmm0, [rdi + VAL_DATA]
    ret
.from_int:
    cvtsi2sd xmm0, qword [rdi + VAL_DATA]
    ret
.from_str:
    sub rsp, 24
    mov rsi, [rdi + VAL_LEN]
    mov rdi, [rdi + VAL_DATA]
    mov rdx, rsp
    call str_to_f64
    movsd xmm0, [rsp]
    add rsp, 24
    ret

; f64_to_str(xmm0=val, rdi=buf) -> rax = len (buf >= 48 bytes)
f64_to_str:
    push rbx
    push r12
    push r13
    mov rbx, rdi                ; buf
    xor r12, r12                ; pos

    ucomisd xmm0, xmm0
    jp .is_nan
    movq rax, xmm0
    test rax, rax
    jns .non_neg
    mov byte [rbx], '-'
    inc r12
    andpd xmm0, [rel f64_abs_mask]
.non_neg:
    ucomisd xmm0, [rel f64_1e15]
    jae .is_inf

    cvttsd2si r13, xmm0         ; int part
    cvtsi2sd xmm1, r13
    subsd xmm0, xmm1            ; frac [0, 1)
    mulsd xmm0, [rel f64_1e6]
    addsd xmm0, [rel f64_half]
    cvttsd2si rax, xmm0         ; frac_int (0..1000000)
    cmp rax, 1000000
    jb .no_carry
    inc r13
    sub rax, 1000000
.no_carry:
    push rax                    ; save frac_int
    mov rdi, r13
    lea rsi, [rbx + r12]
    call i64_to_dec
    add r12, rax
    pop rax                     ; frac_int
    test rax, rax
    jz .fin
    mov byte [rbx + r12], '.'
    inc r12
    ; Emit 6 fractional digits
    mov ecx, 6
    lea r8, [rbx + r12 + 5]
.fd_l:
    xor edx, edx
    mov r9d, 10
    div r9
    add dl, '0'
    mov [r8], dl
    dec r8
    dec ecx
    jnz .fd_l
    add r12, 6
    ; Trim trailing zeros
.trim0:
    cmp byte [rbx + r12 - 1], '0'
    jne .fin
    dec r12
    jmp .trim0

.is_nan:
    mov dword [rbx], "NaN"
    mov eax, 3
    jmp .ret
.is_inf:
    lea rdi, [rbx + r12]
    lea rsi, [rel s_inf_str]
    mov edx, 8
    call mem_copy
    add r12, 8
.fin:
    mov byte [rbx + r12], 0
    mov rax, r12
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; val_to_str(rdi=vm, rsi=val, rdx=out_ptr_ptr, rcx=out_len_ptr)
val_to_str:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 56
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

    mov eax, [r12 + VAL_TYPE]
    cmp eax, JVT_STR
    je .s_str
    cmp eax, JVT_INT
    je .s_int
    cmp eax, JVT_FLOAT
    je .s_flt
    cmp eax, JVT_BOOL
    je .s_bool
    cmp eax, JVT_NODE
    je .s_node
    cmp eax, JVT_FN
    je .s_fn
    cmp eax, JVT_OBJ
    je .s_obj
    cmp eax, JVT_HOBJ
    je .s_obj
    cmp eax, JVT_ARR
    je .s_arr
    cmp eax, JVT_BYTES
    je .s_obj
    cmp eax, JVT_CTX2D
    je .s_obj
    cmp eax, JVT_WASM
    je .s_obj
    cmp eax, JVT_WS
    je .s_obj
    cmp eax, JVT_WEBGL
    je .s_obj
    cmp eax, JVT_AUDIOCTX
    je .s_obj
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

.s_flt:
    movsd xmm0, [r12 + VAL_DATA]
    mov rdi, rsp
    call f64_to_str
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

.s_arr:
    ; Join array with ","
    mov rdi, rbx
    mov esi, [r12 + VAL_DATA]
    lea rdx, [rel s_comma]
    mov ecx, 1
    mov r8, r13
    mov r9, r14
    call vm_harr_join
    jmp .done_raw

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
.done_raw:
    add rsp, 56
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Heap Object Helpers (JVT_HOBJ)
; ============================================================================

; vm_hobj_new(rdi=vm) -> eax = obj_id (0..255) or -1
vm_hobj_new:
    push rbx
    mov rbx, rdi
    ; First try sequential allocation if < VM_MAX_OBJS
    mov eax, [rbx + VM_OBJ_COUNT]
    cmp eax, VM_MAX_OBJS
    jae .scan_free
    inc dword [rbx + VM_OBJ_COUNT]
    jmp .init
.scan_free:
    xor eax, eax
.sf_l:
    cmp eax, VM_MAX_OBJS
    jae .oom
    imul rcx, rax, HOBJ_SIZE
    test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ACTIVE
    jz .init
    inc eax
    jmp .sf_l
.init:
    imul rcx, rax, HOBJ_SIZE
    mov dword [rbx + VM_OBJS_OFF + rcx + HOBJ_PROP_COUNT], 0
    mov dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ACTIVE
    mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], 0
    mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], 0
    pop rbx
    ret
.oom:
    mov rdi, rbx
    lea rsi, [rel err_oom]
    call vm_set_error
    mov eax, -1
    pop rbx
    ret

; vm_hobj_get(rdi=vm, esi=obj_id, rdx=key, rcx=klen, r8=out_val) -> eax = 1 found, 0 miss
; Walks __proto__ prototype chain up to depth 8!
vm_hobj_get:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    mov rbx, rdi                ; vm
    mov r12, rdx                ; key
    mov r13, rcx                ; klen
    mov r14, r8                 ; out_val
    mov ebp, 8                  ; max prototype chain depth

.proto_walk:
    cmp esi, VM_MAX_OBJS
    jae .miss
    imul rax, rsi, HOBJ_SIZE
    lea r15, [rbx + VM_OBJS_OFF + rax]
    xor r9d, r9d
.loop:
    cmp r9d, [r15 + HOBJ_PROP_COUNT]
    jae .try_proto
    imul rax, r9, PROP_SIZE
    cmp [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN], r13
    jne .next
    push rax
    push r9
    push rsi
    mov rdi, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    mov rsi, r13
    mov rdx, r12
    mov rcx, r13
    call str_eq
    pop rsi
    pop r9
    pop rcx
    test eax, eax
    jnz .found
.next:
    inc r9d
    jmp .loop

.try_proto:
    dec ebp
    jz .miss
    ; Look for own "__proto__" (len 9) property on r15
    xor r9d, r9d
.ploop:
    cmp r9d, [r15 + HOBJ_PROP_COUNT]
    jae .miss
    imul rax, r9, PROP_SIZE
    cmp qword [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN], 9
    jne .pnext
    push rax
    push r9
    mov rdi, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    mov esi, 9
    lea rdx, [rel s_dunder_proto]
    mov ecx, 9
    call str_eq
    pop r9
    pop rcx
    test eax, eax
    jnz .pfound
.pnext:
    inc r9d
    jmp .ploop
.pfound:
    cmp dword [r15 + HOBJ_PROPS + rcx + PROP_VAL + VAL_TYPE], JVT_HOBJ
    jne .miss
    mov esi, [r15 + HOBJ_PROPS + rcx + PROP_VAL + VAL_DATA]
    jmp .proto_walk

.found:
    mov rdi, r14
    lea rsi, [r15 + HOBJ_PROPS + rcx + PROP_VAL]
    call val_copy
    mov eax, 1
    jmp .ret
.miss:
    xor eax, eax
.ret:
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_hobj_set(rdi=vm, esi=obj_id, rdx=key, rcx=klen, r8=val_ptr) -> eax = 0 ok, -1 err
vm_hobj_set:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; vm
    mov r12, rdx                ; key
    mov r13, rcx                ; klen
    mov r14, r8                 ; val_ptr
    cmp esi, VM_MAX_OBJS
    jae .fail
    imul rax, rsi, HOBJ_SIZE
    lea r15, [rbx + VM_OBJS_OFF + rax]
    xor ecx, ecx
.loop:
    cmp ecx, [r15 + HOBJ_PROP_COUNT]
    jae .add
    imul rax, rcx, PROP_SIZE
    cmp [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN], r13
    jne .next
    push rcx
    push rax
    mov rdi, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    mov rsi, r13
    mov rdx, r12
    mov rcx, r13
    call str_eq
    pop rdx
    pop rcx
    test eax, eax
    jnz .upd
.next:
    inc ecx
    jmp .loop
.add:
    mov ecx, [r15 + HOBJ_PROP_COUNT]
    cmp ecx, HOBJ_MAX_PROPS
    jae .fail
    inc dword [r15 + HOBJ_PROP_COUNT]
    imul rdx, rcx, PROP_SIZE
    push rdx
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call vm_arena_strdup
    pop rdx
    test rax, rax
    jz .fail
    mov [r15 + HOBJ_PROPS + rdx + PROP_KEY_PTR], rax
    mov [r15 + HOBJ_PROPS + rdx + PROP_KEY_LEN], r13
.upd:
    lea rdi, [r15 + HOBJ_PROPS + rdx + PROP_VAL]
    mov rsi, r14
    call val_copy
    xor eax, eax
    jmp .ret
.fail:
    mov eax, -1
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Heap Array Helpers (JVT_ARR)
; ============================================================================

; vm_harr_new(rdi=vm, esi=init_cap) -> eax = arr_id or -1
vm_harr_new:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    cmp r12d, 8
    jae .cap_ok
    mov r12d, 8
.cap_ok:
    mov eax, [rbx + VM_ARR_COUNT]
    cmp eax, VM_MAX_ARRS
    jae .scan_free
    mov r13d, eax
    inc dword [rbx + VM_ARR_COUNT]
    jmp .alloc_arr
.scan_free:
    xor r13d, r13d
.sf_a:
    cmp r13d, VM_MAX_ARRS
    jae .oom
    mov rcx, r13
    shl rcx, 5
    test dword [rbx + VM_ARRS_OFF + rcx + HARR_FLAGS], 1
    jz .alloc_arr
    inc r13d
    jmp .sf_a
.alloc_arr:
    imul rsi, r12, VAL_SIZE
    mov rdi, rbx
    call vm_arena_alloc
    test rax, rax
    jz .fail
    mov rcx, r13
    shl rcx, 5
    lea rdx, [rbx + VM_ARRS_OFF + rcx]
    mov dword [rdx + HARR_LEN], 0
    mov [rdx + HARR_CAP], r12d
    mov [rdx + HARR_DATA], rax
    mov dword [rdx + HARR_FLAGS], 1
    mov dword [rdx + HARR_ALLOC_SZ], 0
    mov eax, r13d
    pop r13
    pop r12
    pop rbx
    ret
.oom:
    mov rdi, rbx
    lea rsi, [rel err_oom]
    call vm_set_error
.fail:
    mov eax, -1
    pop r13
    pop r12
    pop rbx
    ret

; vm_harr_ensure(rdi=vm, rsi=arr_desc_ptr, edx=need_cap) -> eax = 0 ok, -1 err
vm_harr_ensure:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    cmp edx, [r12 + HARR_CAP]
    jbe .ok
    mov r13d, [r12 + HARR_CAP]
    test r13d, r13d
    jnz .grow
    mov r13d, 8
.grow:
    cmp r13d, edx
    jae .alloc
    shl r13d, 1
    cmp r13d, 65536
    ja .fail
    jmp .grow
.alloc:
    imul r14, r13, VAL_SIZE
    cmp r14, 16384
    ja .use_mmap
    mov rdi, rbx
    mov rsi, r14
    call vm_arena_alloc
    test rax, rax
    jz .fail
    xor ecx, ecx
    jmp .copy
.use_mmap:
    mov rdi, rbx
    mov rsi, r14
    call vm_mmap_alloc
    test rax, rax
    jz .fail
    mov ecx, 2
.copy:
    push rax
    push rcx
    mov rdi, rax
    mov rsi, [r12 + HARR_DATA]
    mov eax, [r12 + HARR_LEN]
    imul rdx, rax, VAL_SIZE
    test rdx, rdx
    jz .no_cp
    call mem_copy
.no_cp:
    pop rcx
    pop rax
    mov [r12 + HARR_DATA], rax
    mov [r12 + HARR_CAP], r13d
    or ecx, 1
    mov [r12 + HARR_FLAGS], ecx
    mov [r12 + HARR_ALLOC_SZ], r14d
.ok:
    xor eax, eax
    jmp .ret
.fail:
    mov eax, -1
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_harr_push(rdi=vm, esi=arr_id, rdx=val_ptr) -> rax = new_len
vm_harr_push:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r13, rdx
    cmp esi, VM_MAX_ARRS
    jae .fail
    shl rsi, 5
    lea r12, [rbx + VM_ARRS_OFF + rsi]
    mov edx, [r12 + HARR_LEN]
    inc edx
    mov rdi, rbx
    mov rsi, r12
    call vm_harr_ensure
    test eax, eax
    js .fail
    mov eax, [r12 + HARR_LEN]
    imul rcx, rax, VAL_SIZE
    mov rdi, [r12 + HARR_DATA]
    add rdi, rcx
    mov rsi, r13
    call val_copy
    inc dword [r12 + HARR_LEN]
    mov eax, [r12 + HARR_LEN]
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; vm_harr_get(rdi=vm, esi=arr_id, rdx=idx, rcx=out_val)
vm_harr_get:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rcx
    mov rdi, r12
    call val_set_null
    cmp esi, VM_MAX_ARRS
    jae .done
    test rdx, rdx
    js .done
    shl rsi, 5
    lea rax, [rbx + VM_ARRS_OFF + rsi]
    cmp edx, [rax + HARR_LEN]
    jae .done
    imul rcx, rdx, VAL_SIZE
    mov rsi, [rax + HARR_DATA]
    add rsi, rcx
    mov rdi, r12
    call val_copy
.done:
    pop r12
    pop rbx
    ret

; vm_harr_set(rdi=vm, esi=arr_id, rdx=idx, rcx=val_ptr)
vm_harr_set:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r13, rdx                ; idx
    mov r14, rcx                ; val_ptr
    cmp esi, VM_MAX_ARRS
    jae .done
    test r13, r13
    js .done
    cmp r13, 65535
    ja .done
    shl rsi, 5
    lea r12, [rbx + VM_ARRS_OFF + rsi]
    lea edx, [r13d + 1]
    mov rdi, rbx
    mov rsi, r12
    call vm_harr_ensure
    test eax, eax
    js .done
    ; Zero-init any gap elements between old len and idx
    mov eax, [r12 + HARR_LEN]
.gap:
    cmp eax, r13d
    jae .store
    imul rcx, rax, VAL_SIZE
    mov rdi, [r12 + HARR_DATA]
    add rdi, rcx
    push rax
    call val_set_null
    pop rax
    inc eax
    jmp .gap
.store:
    imul rcx, r13, VAL_SIZE
    mov rdi, [r12 + HARR_DATA]
    add rdi, rcx
    mov rsi, r14
    call val_copy
    lea eax, [r13d + 1]
    cmp eax, [r12 + HARR_LEN]
    jbe .done
    mov [r12 + HARR_LEN], eax
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_harr_pop(rdi=vm, esi=arr_id, rdx=out_val)
vm_harr_pop:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rdx
    mov rdi, r12
    call val_set_null
    cmp esi, VM_MAX_ARRS
    jae .done
    shl rsi, 5
    lea rax, [rbx + VM_ARRS_OFF + rsi]
    mov ecx, [rax + HARR_LEN]
    test ecx, ecx
    jz .done
    dec ecx
    mov [rax + HARR_LEN], ecx
    imul rdx, rcx, VAL_SIZE
    mov rsi, [rax + HARR_DATA]
    add rsi, rdx
    mov rdi, r12
    call val_copy
.done:
    pop r12
    pop rbx
    ret

; vm_harr_join(rdi=vm, esi=arr_id, rdx=sep_ptr, rcx=sep_len, r8=out_ptr_ptr, r9=out_len_ptr)
vm_harr_join:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 4160               ; [rsp..4095]=join_buf, [rsp+4096..]=saved args/tmp
    mov rbx, rdi                ; vm
    mov [rsp + 4096], rdx       ; sep_ptr
    mov [rsp + 4104], rcx       ; sep_len
    mov [rsp + 4112], r8        ; out_ptr_ptr
    mov [rsp + 4120], r9        ; out_len_ptr
    xor r12, r12                ; out_pos

    cmp esi, VM_MAX_ARRS
    jae .fin
    shl rsi, 5
    lea r13, [rbx + VM_ARRS_OFF + rsi]
    xor r14d, r14d              ; i = 0
.loop:
    cmp r14d, [r13 + HARR_LEN]
    jae .fin
    test r14d, r14d
    jz .elem
    mov rdx, [rsp + 4104]
    lea rax, [r12 + rdx]
    cmp rax, 4090
    ja .fin
    lea rdi, [rsp + r12]
    mov rsi, [rsp + 4096]
    push rdx
    call mem_copy
    pop rdx
    add r12, rdx
.elem:
    imul rax, r14, VAL_SIZE
    mov rsi, [r13 + HARR_DATA]
    add rsi, rax
    cmp dword [rsi + VAL_TYPE], JVT_NULL
    je .next
    mov rdi, rbx
    lea rdx, [rsp + 4128]       ; ep
    lea rcx, [rsp + 4136]       ; el
    call val_to_str
    mov rdx, [rsp + 4136]
    mov rcx, 4094
    sub rcx, r12
    cmp rdx, rcx
    cmova rdx, rcx
    lea rdi, [rsp + r12]
    mov rsi, [rsp + 4128]
    push rdx
    call mem_copy
    pop rdx
    add r12, rdx
.next:
    inc r14d
    jmp .loop

.fin:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_arena_strdup
    mov r8, [rsp + 4112]
    mov r9, [rsp + 4120]
    mov [r8], rax
    mov [r9], r12
    add rsp, 4160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_promise_wrap(rdi=vm, rsi=val_ptr, rdx=out_val)
; Wraps any JsVal in a resolved Promise HOBJ (flattens if already a Promise).
vm_promise_wrap:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    jne .make_new
    mov eax, [r12 + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .make_new
    imul rcx, rax, HOBJ_SIZE
    test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROMISE
    jz .make_new
    mov rdi, r13
    mov rsi, r12
    call val_copy
    jmp .ret
.make_new:
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .fail
    mov ecx, eax
    imul rdx, rcx, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_PROMISE
    push rcx
    mov rdi, rbx
    mov esi, ecx
    lea rdx, [rel s_pv_key]
    mov ecx, 3
    mov r8, r12
    call vm_hobj_set
    pop rcx
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], rcx
    mov qword [r13 + VAL_LEN], 0
    jmp .ret
.fail:
    mov rdi, r13
    call val_set_null
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Lexer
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

js_lex_next:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi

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

    cmp al, '"'
    je .lex_str
    cmp al, "'"
    je .lex_str
    cmp al, '0'
    jb .chk_ident
    cmp al, '9'
    jbe .lex_num

.chk_ident:
    call is_ident_start
    test eax, eax
    jnz .lex_ident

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
    cmp al, '['
    je .t_lbrack
    cmp al, ']'
    je .t_rbrack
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
    cmp al, '^'
    je .t_bxor
    cmp al, '~'
    je .t_bnot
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
.t_lbrack:  mov dword [rbx + VM_TOK_KIND], TOK_LBRACK
            jmp .save_pos
.t_rbrack:  mov dword [rbx + VM_TOK_KIND], TOK_RBRACK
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
.t_bxor:    mov dword [rbx + VM_TOK_KIND], TOK_BITXOR
            jmp .save_pos
.t_bnot:    mov dword [rbx + VM_TOK_KIND], TOK_BITNOT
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
    cmp dword [rbx + VM_CAN_REGEX], 0
    jne .lex_regex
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

.lex_regex:
    ; Scan /pattern/flags literal into VM_TOK_PTR, VM_TOK_LEN, VM_TOK_INT (flags bitmask)
    mov r15, r14                ; pattern start (right after opening '/')
    xor r8d, r8d                ; in_class = 0
.rx_scan:
    cmp r14, r13
    jae .rx_unterm
    movzx eax, byte [r12 + r14]
    cmp al, 10
    je .rx_unterm
    cmp al, '\'
    jne .rx_chk_cls
    add r14, 2
    cmp r14, r13
    ja .rx_unterm
    jmp .rx_scan
.rx_chk_cls:
    cmp al, '['
    jne .rx_chk_clse
    mov r8d, 1
    inc r14
    jmp .rx_scan
.rx_chk_clse:
    cmp al, ']'
    jne .rx_chk_end
    xor r8d, r8d
    inc r14
    jmp .rx_scan
.rx_chk_end:
    test r8d, r8d
    jnz .rx_next
    cmp al, '/'
    je .rx_found_end
.rx_next:
    inc r14
    jmp .rx_scan
.rx_found_end:
    lea rax, [r12 + r15]
    mov [rbx + VM_TOK_PTR], rax
    mov rax, r14
    sub rax, r15
    mov [rbx + VM_TOK_LEN], rax
    inc r14                     ; skip closing '/'
    xor r9d, r9d                ; flags bitmask: bit0='i', bit1='g'
.rx_flags:
    cmp r14, r13
    jae .rx_done
    movzx eax, byte [r12 + r14]
    cmp al, 'i'
    je .rx_fi
    cmp al, 'g'
    je .rx_fg
    cmp al, 'm'
    je .rx_fskip
    cmp al, 's'
    je .rx_fskip
    cmp al, 'u'
    je .rx_fskip
    jmp .rx_done
.rx_fi:
    or r9d, 1
    inc r14
    jmp .rx_flags
.rx_fg:
    or r9d, 2
    inc r14
    jmp .rx_flags
.rx_fskip:
    inc r14
    jmp .rx_flags
.rx_done:
    mov [rbx + VM_TOK_INT], r9
    mov dword [rbx + VM_TOK_KIND], TOK_REGEX
    jmp .save_pos
.rx_unterm:
    mov [rbx + VM_POS], r14
    mov dword [rbx + VM_TOK_KIND], TOK_BAD
    jmp .ret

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
    mov dword [rbx + VM_TOK_KIND], TOK_ARROW
    jmp .save_pos
.t_ass:
    mov dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    jmp .save_pos

.t_lt:
    cmp r14, r13
    jae .t_lt1
    cmp byte [r12 + r14], '<'
    je .t_shl
    cmp byte [r12 + r14], '='
    jne .t_lt1
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_LE
    jmp .save_pos
.t_shl:
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_SHL
    jmp .save_pos
.t_lt1:
    mov dword [rbx + VM_TOK_KIND], TOK_LT
    jmp .save_pos

.t_gt:
    cmp r14, r13
    jae .t_gt1
    cmp byte [r12 + r14], '>'
    je .t_gt_sh
    cmp byte [r12 + r14], '='
    jne .t_gt1
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_GE
    jmp .save_pos
.t_gt_sh:
    inc r14
    cmp r14, r13
    jae .t_sar
    cmp byte [r12 + r14], '>'
    jne .t_sar
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_SHR
    jmp .save_pos
.t_sar:
    mov dword [rbx + VM_TOK_KIND], TOK_SAR
    jmp .save_pos
.t_gt1:
    mov dword [rbx + VM_TOK_KIND], TOK_GT
    jmp .save_pos

.t_amp:
    cmp r14, r13
    jae .t_band
    cmp byte [r12 + r14], '&'
    jne .t_band
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_AND
    jmp .save_pos
.t_band:
    mov dword [rbx + VM_TOK_KIND], TOK_BITAND
    jmp .save_pos

.t_pipe:
    cmp r14, r13
    jae .t_bor
    cmp byte [r12 + r14], '|'
    jne .t_bor
    inc r14
    mov dword [rbx + VM_TOK_KIND], TOK_OR
    jmp .save_pos
.t_bor:
    mov dword [rbx + VM_TOK_KIND], TOK_BITOR
    jmp .save_pos

.lex_num:
    mov r15, r14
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
    cmp cl, '.'
    je .flt_num
    cmp cl, 'e'
    je .flt_num
    cmp cl, 'E'
    je .flt_num
    sub ecx, '0'
    cmp ecx, 9
    ja .num_done
    imul rax, 10
    add rax, rcx
    inc r14
    jmp .dn_loop

.flt_num:
    lea rdi, [r12 + r15]
    mov rsi, r13
    sub rsi, r15
    lea rdx, [rbx + VM_TOK_INT]
    call str_to_f64
    lea r14, [r15 + rax]
    mov [rbx + VM_TOK_LEN], rax
    mov dword [rbx + VM_TOK_KIND], TOK_FLOAT
    jmp .save_pos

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
    mov r15b, al                ; quote char
    inc r14
    mov eax, [rbx + VM_ARENA_USED]
    add eax, 7
    and eax, ~7
    mov r8, [rbx + VM_ARENA_PTR]
    add r8, rax                 ; dst start
    xor r9, r9                  ; out_len
    mov r10, VM_ARENA_CAP
    sub r10, rax
    cmp r10, 2
    jb .str_oom
    dec r10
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
    mov rax, r8
    sub rax, [rbx + VM_ARENA_PTR]
    lea rax, [rax + r9 + 1]
    mov [rbx + VM_ARENA_USED], eax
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
    sub r8, r15
    mov [rbx + VM_TOK_LEN], r8
    mov [rbx + VM_POS], r14

    xor ecx, ecx
    lea r9, [rel kw_table]
.kw_loop:
    cmp ecx, KW_COUNT
    jae .is_ident
    mov rax, rcx
    shl rax, 4
    mov edx, [r9 + rax + 8]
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
    ; Update VM_CAN_REGEX based on emitted token kind
    mov eax, [rbx + VM_TOK_KIND]
    mov dword [rbx + VM_CAN_REGEX], 1
    cmp eax, TOK_INT
    je .no_rx
    cmp eax, TOK_FLOAT
    je .no_rx
    cmp eax, TOK_STR
    je .no_rx
    cmp eax, TOK_IDENT
    je .no_rx
    cmp eax, TOK_RPAREN
    je .no_rx
    cmp eax, TOK_RBRACK
    je .no_rx
    cmp eax, TOK_RBRACE
    je .no_rx
    cmp eax, TOK_PLUSPLUS
    je .no_rx
    cmp eax, TOK_MINUSMINUS
    je .no_rx
    cmp eax, TOK_REGEX
    je .no_rx
    cmp eax, KW_TRUE
    je .no_rx
    cmp eax, KW_FALSE
    je .no_rx
    cmp eax, KW_NULL
    je .no_rx
    cmp eax, KW_UNDEFINED
    je .no_rx
    cmp eax, KW_THIS
    jne .ret_pop
.no_rx:
    mov dword [rbx + VM_CAN_REGEX], 0
.ret_pop:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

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
; Source Scanners: vm_scan_brace & vm_scan_arrow_expr
; ============================================================================

; vm_scan_brace(rdi=vm) -> rax = byte index of matching '}' (or -1)
; Assumes VM_TOK_KIND == TOK_LBRACE, so VM_POS is right after '{'.
vm_scan_brace:
    mov r8, [rdi + VM_SRC]
    mov r9, [rdi + VM_SRC_LEN]
    mov rax, [rdi + VM_POS]
    mov ecx, 1                  ; brace depth
.loop:
    cmp rax, r9
    jae .fail
    movzx edx, byte [r8 + rax]
    cmp dl, '"'
    je .str
    cmp dl, "'"
    je .str
    cmp dl, '/'
    je .cmt
    cmp dl, '{'
    jne .chk_rb
    inc ecx
    inc rax
    jmp .loop
.chk_rb:
    cmp dl, '}'
    jne .inc
    dec ecx
    jz .found
    inc rax
    jmp .loop
.str:
    mov r10b, dl
    inc rax
.str_l:
    cmp rax, r9
    jae .fail
    movzx edx, byte [r8 + rax]
    inc rax
    cmp dl, '\'
    jne .str_q
    inc rax
    jmp .str_l
.str_q:
    cmp dl, r10b
    jne .str_l
    jmp .loop
.cmt:
    lea r10, [rax + 1]
    cmp r10, r9
    jae .inc
    cmp byte [r8 + r10], '/'
    je .lcmt
    cmp byte [r8 + r10], '*'
    je .bcmt
    jmp .inc
.lcmt:
    add rax, 2
.lcl:
    cmp rax, r9
    jae .loop
    cmp byte [r8 + rax], 10
    je .inc
    inc rax
    jmp .lcl
.bcmt:
    add rax, 2
.bcl:
    lea r10, [rax + 1]
    cmp r10, r9
    jae .fail
    cmp byte [r8 + rax], '*'
    jne .bci
    cmp byte [r8 + r10], '/'
    jne .bci
    add rax, 2
    jmp .loop
.bci:
    inc rax
    jmp .bcl
.inc:
    inc rax
    jmp .loop
.found:
    ret
.fail:
    mov rax, -1
    ret

; vm_scan_arrow_expr(rdi=vm, rsi=start_pos) -> rax = end_pos
; Scans single-expression arrow body until unnested ',', ')', ']', '}', ';', or EOF.
vm_scan_arrow_expr:
    mov r8, [rdi + VM_SRC]
    mov r9, [rdi + VM_SRC_LEN]
    mov rax, rsi
    xor ecx, ecx                ; nesting depth
.loop:
    cmp rax, r9
    jae .done
    movzx edx, byte [r8 + rax]
    cmp dl, '"'
    je .str
    cmp dl, "'"
    je .str
    cmp dl, '('
    je .open
    cmp dl, '['
    je .open
    cmp dl, '{'
    je .open
    cmp dl, ')'
    je .close
    cmp dl, ']'
    je .close
    cmp dl, '}'
    je .close
    test ecx, ecx
    jnz .inc
    cmp dl, ','
    je .done
    cmp dl, ';'
    je .done
    jmp .inc
.open:
    inc ecx
    inc rax
    jmp .loop
.close:
    test ecx, ecx
    jz .done
    dec ecx
    inc rax
    jmp .loop
.str:
    mov r10b, dl
    inc rax
.str_l:
    cmp rax, r9
    jae .done
    movzx edx, byte [r8 + rax]
    inc rax
    cmp dl, '\'
    jne .str_q
    inc rax
    jmp .str_l
.str_q:
    cmp dl, r10b
    jne .str_l
    jmp .loop
.inc:
    inc rax
    jmp .loop
.done:
    ret

; ============================================================================
; Variable, Closure Environment & Function Tables
; ============================================================================

; vm_find_var(rdi=vm, rsi=name, rdx=len) -> rax = JsVar* or 0 (newest -> oldest)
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
    shl rax, 6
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

; vm_decl_var(rdi=vm, rsi=name, rdx=len, rcx=val_ptr) -> declares in VM_SCOPE_DEPTH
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
    mov ecx, [rbx + VM_VAR_COUNT]
    mov r8d, [rbx + VM_SCOPE_DEPTH]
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
    mov eax, [rbx + VM_SCOPE_DEPTH]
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

; vm_capture_env(rdi=vm) -> eax = env_id (0..63) or -1 if no local vars to capture
vm_capture_env:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    cmp dword [rbx + VM_SCOPE_DEPTH], 0
    je .none
    mov eax, [rbx + VM_ENV_COUNT]
    cmp eax, VM_MAX_ENVS
    jae .none

    ; Check if any variable has VAR_SCOPE > 0
    mov ecx, [rbx + VM_VAR_COUNT]
    xor edx, edx
.cnt_l:
    test ecx, ecx
    jz .chk_any
    dec ecx
    mov rax, rcx
    shl rax, 6
    cmp dword [rbx + VM_VARS_OFF + rax + VAR_SCOPE], 0
    je .cnt_l
    inc edx
    jmp .cnt_l
.chk_any:
    test edx, edx
    jz .none

    mov r12d, [rbx + VM_ENV_COUNT]
    inc dword [rbx + VM_ENV_COUNT]
    imul rax, r12, ENV_SIZE
    lea r13, [rbx + VM_ENVS_OFF + rax]
    mov dword [r13 + ENV_VAR_COUNT], 0

    ; Copy up to ENV_MAX_VARS local vars (VAR_SCOPE > 0) oldest -> newest
    xor r14d, r14d
.cp_l:
    cmp r14d, [rbx + VM_VAR_COUNT]
    jae .done
    mov rax, r14
    shl rax, 6
    lea rsi, [rbx + VM_VARS_OFF + rax]
    cmp dword [rsi + VAR_SCOPE], 0
    je .cp_n
    mov eax, [r13 + ENV_VAR_COUNT]
    cmp eax, ENV_MAX_VARS
    jae .done
    inc dword [r13 + ENV_VAR_COUNT]
    shl rax, 6
    lea rdi, [r13 + ENV_VARS + rax]
    mov edx, VAR_SIZE
    call mem_copy
.cp_n:
    inc r14d
    jmp .cp_l
.done:
    mov eax, r12d
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.none:
    mov eax, -1
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Recursive-Descent JSON Parser & Recursive JSON Serializer
; ============================================================================

; json_skip_ws(rdi=buf, rsi=pos, rdx=end) -> rax = new_pos
json_skip_ws:
    mov rax, rsi
.l:
    cmp rax, rdx
    jae .d
    movzx ecx, byte [rdi + rax]
    cmp cl, ' '
    je .i
    cmp cl, 9
    je .i
    cmp cl, 10
    je .i
    cmp cl, 13
    je .i
    ret
.i:
    inc rax
    jmp .l
.d:
    ret

; json_parse_string(rdi=vm, rsi=buf, rdx=pos_ptr, rcx=end, r8=out_ptr_ptr, r9=out_len_ptr) -> eax=0/-1
json_parse_string:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; vm
    mov r12, rsi                ; buf
    mov r13, rdx                ; pos_ptr
    mov r14, rcx                ; end
    mov r15, [r13]              ; pos
    cmp r15, r14
    jae .err
    cmp byte [r12 + r15], '"'
    jne .err
    inc r15
    push r8
    push r9

    mov eax, [rbx + VM_ARENA_USED]
    add eax, 7
    and eax, ~7
    mov r8, [rbx + VM_ARENA_PTR]
    add r8, rax                 ; dst
    xor r9, r9                  ; len
    mov r10, VM_ARENA_CAP
    sub r10, rax
    cmp r10, 2
    jb .err_pop
    dec r10
.loop:
    cmp r15, r14
    jae .err_pop
    movzx eax, byte [r12 + r15]
    inc r15
    cmp al, '"'
    je .done
    cmp al, '\'
    jne .emit
    cmp r15, r14
    jae .err_pop
    movzx eax, byte [r12 + r15]
    inc r15
    cmp al, 'n'
    je .en
    cmp al, 't'
    je .et
    cmp al, 'r'
    je .er
    cmp al, 'b'
    je .eb
    cmp al, 'f'
    je .ef
    cmp al, 'u'
    je .eu
    jmp .emit
.en: mov al, 10
     jmp .emit
.et: mov al, 9
     jmp .emit
.er: mov al, 13
     jmp .emit
.eb: mov al, 8
     jmp .emit
.ef: mov al, 12
     jmp .emit
.eu:
    ; Basic \uXXXX -> low byte if <= 0x7F else '?'
    lea rcx, [r15 + 4]
    cmp rcx, r14
    ja .err_pop
    push r8
    push r9
    push r10
    sub rsp, 16
    lea rdi, [r12 + r15]
    mov esi, 4
    mov rdx, rsp
    call hex_to_u64
    mov rax, [rsp]
    add rsp, 16
    pop r10
    pop r9
    pop r8
    add r15, 4
    cmp rax, 127
    jbe .emit
    mov al, '?'
.emit:
    cmp r9, r10
    jae .loop
    mov [r8 + r9], al
    inc r9
    jmp .loop
.done:
    mov byte [r8 + r9], 0
    mov rax, r8
    sub rax, [rbx + VM_ARENA_PTR]
    lea rax, [rax + r9 + 1]
    mov [rbx + VM_ARENA_USED], eax
    mov [r13], r15
    pop rcx                     ; out_len_ptr
    pop rdx                     ; out_ptr_ptr
    mov [rdx], r8
    mov [rcx], r9
    xor eax, eax
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.err_pop:
    pop r9
    pop r8
.err:
    mov eax, -1
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; json_parse_val(rdi=vm, rsi=buf, rdx=pos_ptr, rcx=end, r8=out_val, r9d=depth) -> eax=0/-1
json_parse_val:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64                 ; [rsp..23]=tmp_val, [rsp+24]=kp, [rsp+32]=kl, [rsp+40]=depth, [rsp+48]=id
    mov rbx, rdi                ; vm
    mov r12, rsi                ; buf
    mov r13, rdx                ; pos_ptr
    mov r14, rcx                ; end
    mov r15, r8                 ; out_val
    mov [rsp + 40], r9d

    cmp r9d, 32
    jae .err
    mov rdi, r15
    call val_set_null

    mov rdi, r12
    mov rsi, [r13]
    mov rdx, r14
    call json_skip_ws
    mov [r13], rax
    cmp rax, r14
    jae .err

    movzx ecx, byte [r12 + rax]
    cmp cl, '"'
    je .j_str
    cmp cl, '{'
    je .j_obj
    cmp cl, '['
    je .j_arr
    cmp cl, 't'
    je .j_true
    cmp cl, 'f'
    je .j_false
    cmp cl, 'n'
    je .j_null
    cmp cl, '-'
    je .j_num
    cmp cl, '0'
    jb .err
    cmp cl, '9'
    jbe .j_num
    jmp .err

.j_str:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    lea r8, [rsp + 24]
    lea r9, [rsp + 32]
    call json_parse_string
    test eax, eax
    js .err
    mov dword [r15 + VAL_TYPE], JVT_STR
    mov rax, [rsp + 24]
    mov [r15 + VAL_DATA], rax
    mov rax, [rsp + 32]
    mov [r15 + VAL_LEN], rax
    jmp .ok

.j_true:
    lea rdx, [rax + 4]
    cmp rdx, r14
    ja .err
    lea rdi, [r12 + rax]
    mov esi, 4
    lea rdx, [rel s_kw_true]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .err
    add qword [r13], 4
    mov dword [r15 + VAL_TYPE], JVT_BOOL
    mov qword [r15 + VAL_DATA], 1
    jmp .ok

.j_false:
    lea rdx, [rax + 5]
    cmp rdx, r14
    ja .err
    lea rdi, [r12 + rax]
    mov esi, 5
    lea rdx, [rel s_kw_false]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .err
    add qword [r13], 5
    mov dword [r15 + VAL_TYPE], JVT_BOOL
    mov qword [r15 + VAL_DATA], 0
    jmp .ok

.j_null:
    lea rdx, [rax + 4]
    cmp rdx, r14
    ja .err
    lea rdi, [r12 + rax]
    mov esi, 4
    lea rdx, [rel s_kw_null]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .err
    add qword [r13], 4
    jmp .ok

.j_num:
    ; Scan ahead to detect whether float ('.', 'e', 'E') or integer
    mov rcx, rax
    cmp byte [r12 + rcx], '-'
    jne .jn_d
    inc rcx
    cmp rcx, r14
    jae .err
.jn_d:
    movzx edx, byte [r12 + rcx]
    sub edx, '0'
    cmp edx, 9
    ja .err
    xor r8d, r8d                ; is_flt = 0
.jn_s:
    cmp rcx, r14
    jae .jn_end
    movzx edx, byte [r12 + rcx]
    cmp dl, '.'
    je .jn_f
    cmp dl, 'e'
    je .jn_f
    cmp dl, 'E'
    je .jn_f
    sub edx, '0'
    cmp edx, 9
    ja .jn_end
    inc rcx
    jmp .jn_s
.jn_f:
    mov r8d, 1
.jn_end:
    test r8d, r8d
    jnz .jn_flt
    lea rdi, [r12 + rax]
    mov rsi, r14
    sub rsi, rax
    lea rdx, [rsp + 24]
    call dec_to_i64
    test rax, rax
    jz .err
    add [r13], rax
    mov dword [r15 + VAL_TYPE], JVT_INT
    mov rax, [rsp + 24]
    mov [r15 + VAL_DATA], rax
    jmp .ok
.jn_flt:
    lea rdi, [r12 + rax]
    mov rsi, r14
    sub rsi, rax
    lea rdx, [rsp + 24]
    call str_to_f64
    test rax, rax
    jz .err
    add [r13], rax
    mov dword [r15 + VAL_TYPE], JVT_FLOAT
    mov rax, [rsp + 24]
    mov [r15 + VAL_DATA], rax
    jmp .ok

.j_arr:
    inc qword [r13]             ; skip '['
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .err
    mov [rsp + 48], eax
    mov dword [r15 + VAL_TYPE], JVT_ARR
    mov [r15 + VAL_DATA], rax

    mov rdi, r12
    mov rsi, [r13]
    mov rdx, r14
    call json_skip_ws
    mov [r13], rax
    cmp rax, r14
    jae .err
    cmp byte [r12 + rax], ']'
    je .ja_end
.ja_l:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    mov r8, rsp
    mov r9d, [rsp + 40]
    inc r9d
    call json_parse_val
    test eax, eax
    js .err
    mov rdi, rbx
    mov esi, [rsp + 48]
    mov rdx, rsp
    call vm_harr_push
    mov rdi, r12
    mov rsi, [r13]
    mov rdx, r14
    call json_skip_ws
    mov [r13], rax
    cmp rax, r14
    jae .err
    cmp byte [r12 + rax], ']'
    je .ja_end
    cmp byte [r12 + rax], ','
    jne .err
    inc qword [r13]
    jmp .ja_l
.ja_end:
    inc qword [r13]
    jmp .ok

.j_obj:
    inc qword [r13]             ; skip '{'
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .err
    mov [rsp + 48], eax
    mov dword [r15 + VAL_TYPE], JVT_HOBJ
    mov [r15 + VAL_DATA], rax

    mov rdi, r12
    mov rsi, [r13]
    mov rdx, r14
    call json_skip_ws
    mov [r13], rax
    cmp rax, r14
    jae .err
    cmp byte [r12 + rax], '}'
    je .jo_end
.jo_l:
    mov rdi, r12
    mov rsi, [r13]
    mov rdx, r14
    call json_skip_ws
    mov [r13], rax
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    lea r8, [rsp + 24]
    lea r9, [rsp + 32]
    call json_parse_string
    test eax, eax
    js .err
    mov rdi, r12
    mov rsi, [r13]
    mov rdx, r14
    call json_skip_ws
    mov [r13], rax
    cmp rax, r14
    jae .err
    cmp byte [r12 + rax], ':'
    jne .err
    inc qword [r13]
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    mov r8, rsp
    mov r9d, [rsp + 40]
    inc r9d
    call json_parse_val
    test eax, eax
    js .err
    mov rdi, rbx
    mov esi, [rsp + 48]
    mov rdx, [rsp + 24]
    mov rcx, [rsp + 32]
    mov r8, rsp
    call vm_hobj_set
    mov rdi, r12
    mov rsi, [r13]
    mov rdx, r14
    call json_skip_ws
    mov [r13], rax
    cmp rax, r14
    jae .err
    cmp byte [r12 + rax], '}'
    je .jo_end
    cmp byte [r12 + rax], ','
    jne .err
    inc qword [r13]
    jmp .jo_l
.jo_end:
    inc qword [r13]
.ok:
    xor eax, eax
    jmp .ret
.err:
    mov eax, -1
.ret:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; json_parse_str(rdi=vm, rsi=str_ptr, rdx=str_len, rcx=out_val)
json_parse_str:
    push rbx
    push r12
    push r13
    sub rsp, 16                 ; [rsp]=pos
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov qword [rsp], 0
    mov r8, rcx
    mov rdx, rsp
    mov rcx, r13
    xor r9d, r9d
    call json_parse_val
    test eax, eax
    js .bad
    ; Verify no trailing garbage
    mov rdi, r12
    mov rsi, [rsp]
    mov rdx, r13
    call json_skip_ws
    cmp rax, r13
    jne .bad
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret
.bad:
    mov rdi, rbx
    lea rsi, [rel err_json]
    call vm_set_error
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; json_emit_escaped(rdi=buf, rsi=pos_ptr, rdx=cap, rcx=str_ptr, r8=str_len)
json_emit_escaped:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, [r12]
    cmp r14, r13
    jae .done
    mov byte [rbx + r14], '"'
    inc r14
    xor r9, r9
.loop:
    cmp r9, r8
    jae .close
    lea rax, [r14 + 2]
    cmp rax, r13
    jae .close
    movzx eax, byte [rcx + r9]
    cmp al, '"'
    je .esc_same
    cmp al, '\'
    je .esc_same
    cmp al, 10
    je .esc_n
    cmp al, 13
    je .esc_r
    cmp al, 9
    je .esc_t
    mov [rbx + r14], al
    inc r14
    jmp .next
.esc_n: mov al, 'n'
        jmp .esc_same
.esc_r: mov al, 'r'
        jmp .esc_same
.esc_t: mov al, 't'
.esc_same:
    mov byte [rbx + r14], '\'
    mov [rbx + r14 + 1], al
    add r14, 2
.next:
    inc r9
    jmp .loop
.close:
    cmp r14, r13
    jae .done
    mov byte [rbx + r14], '"'
    inc r14
.done:
    mov [r12], r14
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; json_stringify_rec(rdi=vm, rsi=val, rdx=buf, rcx=pos_ptr, r8=cap, r9d=depth)
json_stringify_rec:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64                 ; [rsp..47]=num_buf, [rsp+48]=cap, [rsp+56]=depth
    mov rbx, rdi                ; vm
    mov r12, rsi                ; val
    mov r13, rdx                ; buf
    mov r14, rcx                ; pos_ptr
    mov [rsp + 48], r8
    mov [rsp + 56], r9d

    cmp r9d, 24
    jae .emit_null
    mov eax, [r12 + VAL_TYPE]
    cmp eax, JVT_INT
    je .s_int
    cmp eax, JVT_FLOAT
    je .s_flt
    cmp eax, JVT_BOOL
    je .s_bool
    cmp eax, JVT_STR
    je .s_str
    cmp eax, JVT_ARR
    je .s_arr
    cmp eax, JVT_HOBJ
    je .s_obj

.emit_null:
    lea rsi, [rel s_kw_null]
    mov edx, 4
    call .append_raw
    jmp .done

.s_bool:
    cmp qword [r12 + VAL_DATA], 0
    je .sb_f
    lea rsi, [rel s_kw_true]
    mov edx, 4
    call .append_raw
    jmp .done
.sb_f:
    lea rsi, [rel s_kw_false]
    mov edx, 5
    call .append_raw
    jmp .done

.s_int:
    mov rdi, [r12 + VAL_DATA]
    mov rsi, rsp
    call i64_to_dec
    mov rsi, rsp
    mov rdx, rax
    call .append_raw
    jmp .done

.s_flt:
    movsd xmm0, [r12 + VAL_DATA]
    mov rdi, rsp
    call f64_to_str
    mov rsi, rsp
    mov rdx, rax
    call .append_raw
    jmp .done

.s_str:
    mov rdi, r13
    mov rsi, r14
    mov rdx, [rsp + 48]
    mov rcx, [r12 + VAL_DATA]
    mov r8, [r12 + VAL_LEN]
    call json_emit_escaped
    jmp .done

.s_arr:
    mov al, '['
    call .append_ch
    mov eax, [r12 + VAL_DATA]
    cmp eax, VM_MAX_ARRS
    jae .sa_end
    shl rax, 5
    lea r15, [rbx + VM_ARRS_OFF + rax]
    xor ecx, ecx
.sa_l:
    cmp ecx, [r15 + HARR_LEN]
    jae .sa_end
    push rcx
    test ecx, ecx
    jz .sa_el
    mov al, ','
    call .append_ch
.sa_el:
    mov rcx, [rsp]
    imul rax, rcx, VAL_SIZE
    mov rsi, [r15 + HARR_DATA]
    add rsi, rax
    mov rdi, rbx
    mov rdx, r13
    mov rcx, r14
    mov r8, [rsp + 48 + 8]
    mov r9d, [rsp + 56 + 8]
    inc r9d
    call json_stringify_rec
    pop rcx
    inc ecx
    jmp .sa_l
.sa_end:
    mov al, ']'
    call .append_ch
    jmp .done

.s_obj:
    mov al, '{'
    call .append_ch
    mov eax, [r12 + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .so_end
    imul rax, HOBJ_SIZE
    lea r15, [rbx + VM_OBJS_OFF + rax]
    xor ecx, ecx
.so_l:
    cmp ecx, [r15 + HOBJ_PROP_COUNT]
    jae .so_end
    push rcx
    test ecx, ecx
    jz .so_pr
    mov al, ','
    call .append_ch
.so_pr:
    mov rcx, [rsp]
    imul rax, rcx, PROP_SIZE
    push rax
    mov rdi, r13
    mov rsi, r14
    mov rdx, [rsp + 48 + 16]
    mov rcx, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    mov r8, [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    call json_emit_escaped
    mov al, ':'
    call .append_ch
    pop rax
    lea rsi, [r15 + HOBJ_PROPS + rax + PROP_VAL]
    mov rdi, rbx
    mov rdx, r13
    mov rcx, r14
    mov r8, [rsp + 48 + 8]
    mov r9d, [rsp + 56 + 8]
    inc r9d
    call json_stringify_rec
    pop rcx
    inc ecx
    jmp .so_l
.so_end:
    mov al, '}'
    call .append_ch
    jmp .done

; Local helpers (use r13=buf, r14=pos_ptr; cap is at [rbp - 56] regardless of push depth!)
.append_ch:
    mov rcx, [r14]
    cmp rcx, [rbp - 56]
    jae .ac_ret
    mov [r13 + rcx], al
    inc qword [r14]
.ac_ret:
    ret

.append_raw:
    mov rcx, [r14]
    mov r8, [rbp - 56]
    sub r8, rcx
    cmp rdx, r8
    cmova rdx, r8
    test rdx, rdx
    jz .ac_ret
    lea rdi, [r13 + rcx]
    push rdx
    call mem_copy
    pop rdx
    add [r14], rdx
    ret

.done:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; json_stringify_val(rdi=vm, rsi=val, rdx=out_val)
json_stringify_val:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 4128               ; [rsp..4095]=buf, [rsp+4096]=pos
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov qword [rsp + 4096], 0

    mov rdi, rbx
    mov rsi, r12
    mov rdx, rsp
    lea rcx, [rsp + 4096]
    mov r8d, 4095
    xor r9d, r9d
    call json_stringify_rec

    mov rdi, rbx
    mov rsi, rsp
    mov rdx, [rsp + 4096]
    call vm_arena_strdup
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov rax, [rsp + 4096]
    mov [r13 + VAL_LEN], rax

    add rsp, 4128
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Style Property JS -> CSS Mapping & LValue Store
; ============================================================================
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

; js_lval_store(rdi=vm, rsi=lv_ptr, rdx=val_ptr)
js_lval_store:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1088
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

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
    cmp eax, LV_OBJ_PROP
    je .st_obj_prop
    cmp eax, LV_ARR_ELEM
    je .st_arr_elem
    cmp eax, LV_BYTES_ELEM
    je .st_bytes_elem
    cmp eax, LV_CTX2D_PROP
    je .st_ctx2d_prop
    cmp eax, LV_DOC_COOKIE
    je .st_doc_cookie
    cmp eax, LV_WS_PROP
    je .st_ws_prop
    cmp eax, LV_INT32_ELEM
    je .st_int32_elem
    cmp eax, LV_F64_ELEM
    je .st_f64_elem
    mov rdi, rbx
    lea rsi, [rel err_lval]
    call vm_set_error
    jmp .done

.st_doc_cookie:
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 1024]
    lea rcx, [rsp + 1032]
    call val_to_str
    mov rdi, rbx
    lea rsi, [rsp + 1040]
    lea rdx, [rsp + 1048]
    call vm_get_cookie_host
    mov rdi, [rsp + 1040]
    mov rsi, [rsp + 1048]
    mov rdx, [rsp + 1024]
    mov rcx, [rsp + 1032]
    call http_cookie_set
    jmp .done

.st_ws_prop:
    mov rdi, rbx
    mov esi, [r12 + LV_NODE_IDX]
    mov rdx, [r12 + LV_NAME_PTR]
    mov rcx, [r12 + LV_NAME_LEN]
    mov r8, r13
    call vm_ws_set_prop
    jmp .done

.st_var:
    mov rdi, rbx
    mov rsi, [r12 + LV_NAME_PTR]
    mov rdx, [r12 + LV_NAME_LEN]
    mov rcx, r13
    call vm_set_var
    jmp .done

.st_obj_prop:
    mov rdi, rbx
    mov esi, [r12 + LV_NODE_IDX]
    mov rdx, [r12 + LV_NAME_PTR]
    mov rcx, [r12 + LV_NAME_LEN]
    mov r8, r13
    call vm_hobj_set
    jmp .done

.st_arr_elem:
    mov rdi, rbx
    mov esi, [r12 + LV_NODE_IDX]
    mov rdx, [r12 + LV_NAME_PTR]
    mov rcx, r13
    call vm_harr_set
    jmp .done

.st_bytes_elem:
    mov r14, [r12 + LV_NAME_LEN] ; index
    mov eax, [r12 + LV_NODE_IDX] ; length
    cmp r14, rax
    jae .done
    mov rdi, r13
    call val_to_int
    mov rcx, [r12 + LV_NAME_PTR]
    mov [rcx + r14], al
    jmp .done

.st_int32_elem:
    mov r14, [r12 + LV_NAME_LEN] ; elem index
    mov eax, [r12 + LV_NODE_IDX] ; elem count
    cmp r14, rax
    jae .done
    mov rdi, r13
    call val_to_int
    mov rcx, [r12 + LV_NAME_PTR]
    mov [rcx + r14 * 4], eax
    jmp .done

.st_f64_elem:
    mov r14, [r12 + LV_NAME_LEN] ; elem index
    mov eax, [r12 + LV_NODE_IDX] ; elem count
    cmp r14, rax
    jae .done
    mov rdi, r13
    call val_to_f64
    mov rcx, [r12 + LV_NAME_PTR]
    movsd [rcx + r14 * 8], xmm0
    jmp .done

.st_ctx2d_prop:
    ; ctx.fillStyle = colorStr
    mov rdi, [r12 + LV_NAME_PTR]
    mov rsi, [r12 + LV_NAME_LEN]
    lea rdx, [rel s_fillStyle]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .done
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 1024]
    lea rcx, [rsp + 1032]
    call val_to_str
    mov rdi, [rsp + 1024]
    mov rsi, [rsp + 1032]
    lea rdx, [rsp + 1040]
    call css_parse_color
    test eax, eax
    jz .done
    mov edi, [r12 + LV_NODE_IDX]
    mov esi, [rsp + 1040]
    call canvas_set_fill_style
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
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_characterData]
    mov ecx, 13
    call vm_notify_mutation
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
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_childList]
    mov ecx, 9
    call vm_notify_mutation
    jmp .done

.np_val:
    mov rdi, [r12 + LV_NAME_PTR]
    mov rsi, [r12 + LV_NAME_LEN]
    lea rdx, [rel s_value]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .np_id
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
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rsp + 1024]
    lea rcx, [rsp + 1032]
    call val_to_str

    mov rdi, [r12 + LV_NAME_PTR]
    mov rsi, [r12 + LV_NAME_LEN]
    call map_js_style_prop
    mov [rsp + 1056], rax
    mov [rsp + 1064], rdx

    mov r14, [rbx + VM_DOC]
    mov r15d, [r12 + LV_NODE_IDX]
    mov rax, [r14 + DOC_NODES_PTR]
    movsxd rcx, r15d
    shl rcx, 7
    lea rdi, [rax + rcx]
    mov rsi, [rsp + 1056]
    mov rdx, [rsp + 1064]
    mov rcx, [rsp + 1024]
    mov r8, [rsp + 1032]
    call css_parse_inline_prop

    mov qword [rsp + 1040], 0
    mov qword [rsp + 1048], 0
    mov rdi, r14
    mov esi, r15d
    lea rdx, [rel s_style]
    mov ecx, 5
    lea r8, [rsp + 1040]
    lea r9, [rsp + 1048]
    call dom_get_attr

    xor r8, r8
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
; Supports 6-arg x86-64 JIT fast path, lexical closures (with writeback!),
; and single-expression arrow functions.
; ============================================================================
js_call_fn:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [rsp..71]=saved VM state, [rsp+72..119]=jit_args[6], [rsp+120]=jit_ret,
    ;        [rsp+128]=fn_ptr, [rsp+136]=env_var_start, [rsp+144]=saved_scope_depth
    sub rsp, 160
    mov rbx, rdi
    mov r12d, esi
    mov r13, rdx
    mov r14d, ecx
    mov r15, r8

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
    ; Fast-path: pure-ASM W^X x86-64 JIT execution (up to 6 int/bool args, no 'this' or async)
    cmp dword [rel g_js_jit_enabled], 0
    je .interp_exec
    cmp dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_NULL
    jne .interp_exec
    imul rax, r12, FN_SIZE
    test dword [rbx + VM_FUNCS_OFF + rax + FN_FLAGS], FN_FLAG_ASYNC
    jnz .interp_exec
    cmp r14d, 6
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
    lea rdx, [rsp + 72]
    mov ecx, r14d
    lea r8, [rsp + 120]
    call js_jit_call_fn
    test rax, rax
    jnz .interp_exec
    mov dword [rbx + VM_JIT_USED], 1
    mov dword [rel g_js_jit_used], 1
    mov dword [r15 + VAL_TYPE], JVT_INT
    mov rax, [rsp + 120]
    mov [r15 + VAL_DATA], rax
    mov qword [r15 + VAL_LEN], 0
    jmp .done

.interp_exec:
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
    mov eax, [rbx + VM_BREAK_FLAG]
    mov [rsp + 60], eax
    mov eax, [rbx + VM_SCOPE_DEPTH]
    mov [rsp + 144], eax

    inc dword [rbx + VM_CALL_DEPTH]
    inc dword [rbx + VM_SCOPE_DEPTH]

    imul rax, r12, FN_SIZE
    lea r8, [rbx + VM_FUNCS_OFF + rax]
    mov [rsp + 128], r8

    ; Restore captured closure environment variables (if FN_ENV_ID >= 0)
    mov eax, [rbx + VM_VAR_COUNT]
    mov [rsp + 136], eax
    mov eax, [r8 + FN_ENV_ID]
    test eax, eax
    js .bind_params_start
    imul rax, ENV_SIZE
    lea r9, [rbx + VM_ENVS_OFF + rax]
    xor r10d, r10d
.push_env_l:
    cmp r10d, [r9 + ENV_VAR_COUNT]
    jae .bind_params_start
    mov eax, [rbx + VM_VAR_COUNT]
    cmp eax, VM_MAX_VARS
    jae .bind_params_start
    inc dword [rbx + VM_VAR_COUNT]
    shl rax, 6
    lea rdi, [rbx + VM_VARS_OFF + rax]
    mov rcx, r10
    shl rcx, 6
    lea rsi, [r9 + ENV_VARS + rcx]
    push rdi
    push r8
    push r9
    push r10
    mov edx, VAR_SIZE
    call mem_copy
    pop r10
    pop r9
    pop r8
    pop rdi
    mov eax, [rbx + VM_SCOPE_DEPTH]
    mov [rdi + VAR_SCOPE], eax
    inc r10d
    jmp .push_env_l

.bind_params_start:
    mov r8, [rsp + 128]
    xor r9d, r9d
.bind_params:
    cmp r9d, [r8 + FN_PARAM_COUNT]
    jae .run_body
    imul rax, r9, 16
    lea rsi, [r8 + FN_PARAMS + rax]
    push r8
    push r9
    mov rdi, rsi
    call str_len
    mov rdx, rax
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
    mov r8, [rsp + 128]
    mov rax, [r8 + FN_BODY_PTR]
    mov [rbx + VM_SRC], rax
    mov rax, [r8 + FN_BODY_LEN]
    mov [rbx + VM_SRC_LEN], rax
    mov qword [rbx + VM_POS], 0
    mov dword [rbx + VM_CAN_REGEX], 1
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_BREAK_FLAG], 0
    lea rdi, [rbx + VM_RET_VAL]
    call val_set_null

    mov rdi, rbx
    call js_lex_next
    mov r8, [rsp + 128]
    test dword [r8 + FN_FLAGS], FN_FLAG_EXPR
    jnz .run_arrow_expr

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

.run_arrow_expr:
    mov rdi, rbx
    lea rsi, [rbx + VM_RET_VAL]
    call js_parse_expr

.body_end:
    mov rdi, r15
    lea rsi, [rbx + VM_RET_VAL]
    call val_copy

    ; If async function: wrap return value (or caught exception) in a Promise!
    mov r8, [rsp + 128]
    test dword [r8 + FN_FLAGS], FN_FLAG_ASYNC
    jz .chk_wb
    cmp dword [rbx + VM_ERROR], 2
    jne .async_ok
    mov dword [rbx + VM_ERROR], 0
    mov rdi, rbx
    lea rsi, [rbx + VM_THROW_VAL]
    mov rdx, r15
    call vm_promise_make_rejected
    jmp .chk_wb
.async_ok:
    mov rdi, rbx
    mov rsi, r15
    mov rdx, r15
    call vm_promise_wrap

.chk_wb:
    ; Write back modified captured closure variables into JsEnv!
    mov r8, [rsp + 128]
    mov eax, [r8 + FN_ENV_ID]
    test eax, eax
    js .restore_state
    imul rax, ENV_SIZE
    lea r9, [rbx + VM_ENVS_OFF + rax]
    mov r10d, [rsp + 136]       ; base var slot where env was pushed
    xor ecx, ecx
.wb_l:
    cmp ecx, [r9 + ENV_VAR_COUNT]
    jae .restore_state
    lea eax, [r10d + ecx]
    cmp eax, [rbx + VM_VAR_COUNT]
    jae .restore_state
    shl rax, 6
    lea rsi, [rbx + VM_VARS_OFF + rax + VAR_VAL]
    mov rdx, rcx
    shl rdx, 6
    lea rdi, [r9 + ENV_VARS + rdx + VAR_VAL]
    push rcx
    push r9
    push r10
    call val_copy
    pop r10
    pop r9
    pop rcx
    inc ecx
    jmp .wb_l

.restore_state:
    dec dword [rbx + VM_CALL_DEPTH]
    mov eax, [rsp + 144]
    mov [rbx + VM_SCOPE_DEPTH], eax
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
    mov eax, [rsp + 60]
    mov [rbx + VM_BREAK_FLAG], eax

.done:
    add rsp, 160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Function Literal & Arrow Function Parsers
; ============================================================================

; js_parse_func_lit(rdi=vm, rsi=out_val, edx=allow_name)
js_parse_func_lit:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48
    mov rbx, rdi
    mov r12, rsi
    mov qword [rsp], 0
    mov qword [rsp + 8], 0

    mov rdi, r12
    call val_set_null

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
    mov dword [r13 + FN_ENV_ID], -1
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

    cmp dword [rbx + VM_TOK_KIND], TOK_LBRACE
    jne .bad_fn
    mov r14, [rbx + VM_POS]     ; body start
    mov [rsp + 24], r14
    mov rdi, rbx
    call vm_scan_brace
    test rax, rax
    js .bad_fn
    mov r14, rax                ; index of '}'
    mov rdx, r14
    sub rdx, [rsp + 24]
    lea rax, [r14 + 1]
    mov [rbx + VM_POS], rax

    test r13, r13
    jz .fn_next_tok
    mov rsi, [rsp + 24]
    add rsi, [rbx + VM_SRC]
    push rdx
    mov rdi, rbx
    call vm_arena_strdup
    pop rdx
    mov [r13 + FN_BODY_PTR], rax
    mov [r13 + FN_BODY_LEN], rdx

    ; Capture lexical closure environment if inside a block/function scope!
    mov rdi, rbx
    call vm_capture_env
    mov [r13 + FN_ENV_ID], eax

    mov dword [r12 + VAL_TYPE], JVT_FN
    mov eax, [rsp + 16]
    mov [r12 + VAL_DATA], rax
    mov qword [r12 + VAL_LEN], 0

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

; js_parse_arrow_body(rdi=vm, rsi=fn_ptr_or_0, edx=fn_idx, rcx=out_val)
; Called right when current token is TOK_ARROW ('=>').
js_parse_arrow_body:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; vm
    mov r12, rsi                ; fn_ptr (or 0 if skipping)
    mov r13d, edx               ; fn_idx
    mov r14, rcx                ; out_val

    mov r15, [rbx + VM_POS]     ; byte right after '=>'
    mov rdi, rbx
    call js_lex_next            ; advance to first token of body

    cmp dword [rbx + VM_TOK_KIND], TOK_LBRACE
    je .block_body

    ; Single-expression arrow body: scan from r15 (skipping leading ws)
    mov r8, [rbx + VM_SRC]
    mov r9, [rbx + VM_SRC_LEN]
.ws:
    cmp r15, r9
    jae .scan_e
    cmp byte [r8 + r15], ' '
    ja .scan_e
    inc r15
    jmp .ws
.scan_e:
    mov rdi, rbx
    mov rsi, r15
    call vm_scan_arrow_expr
    mov rdx, rax
    sub rdx, r15                ; body_len
    mov [rbx + VM_POS], rax     ; stop right at delimiter
    test r12, r12
    jz .adv
    mov rsi, [rbx + VM_SRC]
    add rsi, r15
    push rdx
    mov rdi, rbx
    call vm_arena_strdup
    pop rdx
    mov [r12 + FN_BODY_PTR], rax
    mov [r12 + FN_BODY_LEN], rdx
    mov dword [r12 + FN_FLAGS], FN_FLAG_EXPR
    jmp .fin_fn

.block_body:
    mov r15, [rbx + VM_POS]     ; byte right after '{'
    mov rdi, rbx
    call vm_scan_brace
    test rax, rax
    js .bad
    mov rdx, rax
    sub rdx, r15
    inc rax
    mov [rbx + VM_POS], rax
    test r12, r12
    jz .adv
    mov rsi, [rbx + VM_SRC]
    add rsi, r15
    push rdx
    mov rdi, rbx
    call vm_arena_strdup
    pop rdx
    mov [r12 + FN_BODY_PTR], rax
    mov [r12 + FN_BODY_LEN], rdx

.fin_fn:
    mov rdi, rbx
    call vm_capture_env
    mov [r12 + FN_ENV_ID], eax
    mov dword [r14 + VAL_TYPE], JVT_FN
    mov [r14 + VAL_DATA], r13
    mov qword [r14 + VAL_LEN], 0

.adv:
    mov rdi, rbx
    call js_lex_next
    jmp .done
.bad:
    mov rdi, rbx
    lea rsi, [rel err_unexpected]
    call vm_set_error
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Postfix Frame Layout (shared with method helpers below)
; ============================================================================
%define PF_ARGS     0           ; 8 * 24 = 192
%define PF_OBJ      192         ; 24
%define PF_LV       216         ; 24
%define PF_MPTR     240         ; 8
%define PF_MLEN     248         ; 8
%define PF_ARGC     256         ; 8
%define PF_P1       264         ; 8
%define PF_L1       272         ; 8
%define PF_P2       280         ; 8
%define PF_L2       288         ; 8
%define PF_IS_NEW   296         ; 4 (saved VM_IN_NEW before parsing args)
%define PF_SCRATCH  328         ; 1024
%define PF_FRAME    1360

; ============================================================================
; Math.* Method Dispatcher: vm_exec_math(rdi=vm, rsi=pf, rdx=out_val)
; Supports: sin, cos, sqrt, floor, ceil, round, abs, min, max, imul
; ============================================================================
vm_exec_math:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, [r12 + PF_MPTR]
    mov r15, [r12 + PF_MLEN]

    cmp qword [r12 + PF_ARGC], 1
    jb .done

    ; Math.sin(x)
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_sin]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .m_cos
    lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    movsd [rsp], xmm0
    fld qword [rsp]
    fsin
    fstp qword [rsp]
    mov rax, [rsp]
    mov dword [r13 + VAL_TYPE], JVT_FLOAT
    mov [r13 + VAL_DATA], rax
    jmp .done

.m_cos:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_cos]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .m_sqrt
    lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    movsd [rsp], xmm0
    fld qword [rsp]
    fcos
    fstp qword [rsp]
    mov rax, [rsp]
    mov dword [r13 + VAL_TYPE], JVT_FLOAT
    mov [r13 + VAL_DATA], rax
    jmp .done

.m_sqrt:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_sqrt]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .m_floor
    lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    sqrtsd xmm0, xmm0
    mov dword [r13 + VAL_TYPE], JVT_FLOAT
    movsd [r13 + VAL_DATA], xmm0
    jmp .done

.m_floor:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_floor]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .m_ceil
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_INT
    jne .mf_flt
    mov rax, [r12 + PF_ARGS + VAL_DATA]
    jmp .ret_int
.mf_flt:
    lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    cvttsd2si rax, xmm0
    cvtsi2sd xmm1, rax
    ucomisd xmm0, xmm1
    jae .ret_int
    dec rax
    jmp .ret_int

.m_ceil:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_ceil]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .m_round
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_INT
    jne .mc_flt
    mov rax, [r12 + PF_ARGS + VAL_DATA]
    jmp .ret_int
.mc_flt:
    lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    cvttsd2si rax, xmm0
    cvtsi2sd xmm1, rax
    ucomisd xmm0, xmm1
    jbe .ret_int
    inc rax
    jmp .ret_int

.m_round:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_round]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .m_abs
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_INT
    jne .mr_flt
    mov rax, [r12 + PF_ARGS + VAL_DATA]
    jmp .ret_int
.mr_flt:
    lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    addsd xmm0, [rel f64_half]
    cvttsd2si rax, xmm0
    cvtsi2sd xmm1, rax
    ucomisd xmm0, xmm1
    jae .ret_int
    dec rax
    jmp .ret_int

.m_abs:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_abs]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .m_imul
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FLOAT
    je .ma_flt
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    test rax, rax
    jns .ret_int
    neg rax
    jmp .ret_int
.ma_flt:
    movsd xmm0, [r12 + PF_ARGS + VAL_DATA]
    andpd xmm0, [rel f64_abs_mask]
    mov dword [r13 + VAL_TYPE], JVT_FLOAT
    movsd [r13 + VAL_DATA], xmm0
    jmp .done

.m_imul:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_imul]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .m_min
    cmp qword [r12 + PF_ARGC], 2
    jb .done
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    push rax
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    pop rcx
    imul eax, ecx
    movsxd rax, eax
    jmp .ret_int

.m_min:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_min]
    mov ecx, 3
    call str_eq
    test eax, eax
    jnz .do_minmax
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_max]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .done
    mov ecx, 1                  ; is_max = 1
    jmp .mm_go
.do_minmax:
    xor ecx, ecx                ; is_max = 0
.mm_go:
    ; Check if any arg is JVT_FLOAT
    mov r8, [r12 + PF_ARGC]
    xor r9d, r9d
    xor r10d, r10d              ; has_flt = 0
.mm_chk:
    cmp r9, r8
    jae .mm_run
    imul rax, r9, VAL_SIZE
    cmp dword [r12 + PF_ARGS + rax + VAL_TYPE], JVT_FLOAT
    jne .mm_cn
    mov r10d, 1
.mm_cn:
    inc r9
    jmp .mm_chk
.mm_run:
    test r10d, r10d
    jnz .mm_flt
    push rcx
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov r14, rax                ; best int
    pop rcx
    mov r9d, 1
.mmi_l:
    cmp r9, [r12 + PF_ARGC]
    jae .mmi_end
    push rcx
    push r9
    imul rax, r9, VAL_SIZE
    lea rdi, [r12 + PF_ARGS + rax]
    call val_to_int
    pop r9
    pop rcx
    test ecx, ecx
    jnz .mmi_max
    cmp rax, r14
    cmovl r14, rax
    jmp .mmi_n
.mmi_max:
    cmp rax, r14
    cmovg r14, rax
.mmi_n:
    inc r9
    jmp .mmi_l
.mmi_end:
    mov rax, r14
    jmp .ret_int

.mm_flt:
    push rcx
    lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    movsd [rsp + 8], xmm0       ; best double
    pop rcx
    mov r9d, 1
.mmf_l:
    cmp r9, [r12 + PF_ARGC]
    jae .mmf_end
    push rcx
    push r9
    imul rax, r9, VAL_SIZE
    lea rdi, [r12 + PF_ARGS + rax]
    call val_to_f64
    pop r9
    pop rcx
    movsd xmm1, [rsp]
    test ecx, ecx
    jnz .mmf_max
    minsd xmm1, xmm0
    jmp .mmf_st
.mmf_max:
    maxsd xmm1, xmm0
.mmf_st:
    movsd [rsp], xmm1
    inc r9
    jmp .mmf_l
.mmf_end:
    mov rax, [rsp]
    mov dword [r13 + VAL_TYPE], JVT_FLOAT
    mov [r13 + VAL_DATA], rax
    jmp .done

.ret_int:
    mov dword [r13 + VAL_TYPE], JVT_INT
    mov [r13 + VAL_DATA], rax
.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; String Method Dispatcher: vm_exec_str(rdi=vm, rsi=pf, rdx=out_val)
; Supports: slice, indexOf, split, toUpperCase, toLowerCase, trim, charCodeAt, charAt
; ============================================================================
vm_exec_str:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [rsp]=p1, [rsp+8]=l1, [rsp+16]=arr_id
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, [r12 + PF_MPTR]
    mov r15, [r12 + PF_MLEN]

    ; s.slice(a, b)
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_slice]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .st_indexof
    mov r8, [r12 + PF_OBJ + VAL_LEN] ; slen
    xor r9, r9                  ; start = 0
    mov r10, r8                 ; end = slen
    cmp qword [r12 + PF_ARGC], 1
    jb .sl_do
    push r8
    push r10
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    pop r10
    pop r8
    mov r9, rax
    test r9, r9
    jns .sl_a_pos
    add r9, r8
    jns .sl_a_pos
    xor r9, r9
.sl_a_pos:
    cmp r9, r8
    cmova r9, r8
    cmp qword [r12 + PF_ARGC], 2
    jb .sl_do
    push r8
    push r9
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    pop r9
    pop r8
    mov r10, rax
    test r10, r10
    jns .sl_b_pos
    add r10, r8
    jns .sl_b_pos
    xor r10, r10
.sl_b_pos:
    cmp r10, r8
    cmova r10, r8
.sl_do:
    mov rdx, r10
    sub rdx, r9
    jns .sl_len_ok
    xor edx, edx
.sl_len_ok:
    mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add rsi, r9
    push rdx
    mov rdi, rbx
    call vm_arena_strdup
    pop rcx
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], rcx
    jmp .done

.st_indexof:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_indexOf]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .st_split
    mov rax, -1
    cmp qword [r12 + PF_ARGC], 1
    jb .io_ret
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp]
    lea rcx, [rsp + 8]
    call val_to_str
    xor r8, r8                  ; from = 0
    cmp qword [r12 + PF_ARGC], 2
    jb .io_go
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    test rax, rax
    js .io_go
    mov r8, rax
.io_go:
    mov rsi, [r12 + PF_OBJ + VAL_LEN]
    cmp r8, rsi
    ja .io_neg
    mov rdi, [r12 + PF_OBJ + VAL_DATA]
    add rdi, r8
    sub rsi, r8
    mov rdx, [rsp]
    mov rcx, [rsp + 8]
    push r8
    call str_find_substr
    pop r8
    test rax, rax
    js .io_ret
    add rax, r8
    jmp .io_ret
.io_neg:
    mov rax, -1
.io_ret:
    mov dword [r13 + VAL_TYPE], JVT_INT
    mov [r13 + VAL_DATA], rax
    jmp .done

.st_split:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_split]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .st_upper
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov [rsp + 16], eax
    mov dword [r13 + VAL_TYPE], JVT_ARR
    mov [r13 + VAL_DATA], rax

    cmp qword [r12 + PF_ARGC], 1
    jb .sp_whole
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp]              ; sep_ptr
    lea rcx, [rsp + 8]          ; sep_len
    call val_to_str
    mov r8, [r12 + PF_OBJ + VAL_DATA] ; cur_ptr
    mov r9, [r12 + PF_OBJ + VAL_LEN]  ; rem_len
    cmp qword [rsp + 8], 0
    je .sp_chars

.sp_loop:
    mov rdi, r8
    mov rsi, r9
    mov rdx, [rsp]
    mov rcx, [rsp + 8]
    push r8
    push r9
    call str_find_substr
    pop r9
    pop r8
    test rax, rax
    js .sp_tail
    ; Push slice [r8 .. r8+rax]
    push rax
    push r8
    push r9
    mov rdi, rbx
    mov rsi, r8
    mov rdx, rax
    call vm_arena_strdup
    mov rcx, [rsp + 16]         ; slice len
    sub rsp, 32
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rcx
    mov rdi, rbx
    mov esi, [rsp + 32 + 24 + 16] ; arr_id
    mov rdx, rsp
    call vm_harr_push
    add rsp, 32
    pop r9
    pop r8
    pop rax
    add rax, [rsp + 8]          ; advance past sep
    add r8, rax
    sub r9, rax
    jmp .sp_loop

.sp_tail:
    mov rdi, rbx
    mov rsi, r8
    mov rdx, r9
    push r9
    call vm_arena_strdup
    pop rcx
    sub rsp, 32
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rcx
    mov rdi, rbx
    mov esi, [rsp + 32 + 16]
    mov rdx, rsp
    call vm_harr_push
    add rsp, 32
    jmp .done

.sp_chars:
    xor r10, r10
.spc_l:
    cmp r10, r9
    jae .done
    push r8
    push r9
    push r10
    mov rdi, rbx
    lea rsi, [r8 + r10]
    mov edx, 1
    call vm_arena_strdup
    sub rsp, 32
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov qword [rsp + VAL_LEN], 1
    mov rdi, rbx
    mov esi, [rsp + 32 + 24 + 16]
    mov rdx, rsp
    call vm_harr_push
    add rsp, 32
    pop r10
    pop r9
    pop r8
    inc r10
    jmp .spc_l

.sp_whole:
    mov rdi, rbx
    mov esi, [rsp + 16]
    lea rdx, [r12 + PF_OBJ]
    call vm_harr_push
    jmp .done

.st_upper:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_toUpperCase]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .st_lower
    mov rdi, rbx
    mov rsi, [r12 + PF_OBJ + VAL_DATA]
    mov rdx, [r12 + PF_OBJ + VAL_LEN]
    call vm_arena_strdup
    test rax, rax
    jz .done
    mov rcx, [r12 + PF_OBJ + VAL_LEN]
    xor rdx, rdx
.up_l:
    cmp rdx, rcx
    jae .up_d
    mov r8b, [rax + rdx]
    cmp r8b, 'a'
    jb .up_n
    cmp r8b, 'z'
    ja .up_n
    sub r8b, 32
    mov [rax + rdx], r8b
.up_n:
    inc rdx
    jmp .up_l
.up_d:
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], rcx
    jmp .done

.st_lower:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_toLowerCase]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .st_trim
    mov rdi, rbx
    mov rsi, [r12 + PF_OBJ + VAL_DATA]
    mov rdx, [r12 + PF_OBJ + VAL_LEN]
    call vm_arena_strdup
    test rax, rax
    jz .done
    mov rcx, [r12 + PF_OBJ + VAL_LEN]
    xor rdx, rdx
.lo_l:
    cmp rdx, rcx
    jae .lo_d
    mov r8b, [rax + rdx]
    cmp r8b, 'A'
    jb .lo_n
    cmp r8b, 'Z'
    ja .lo_n
    add r8b, 32
    mov [rax + rdx], r8b
.lo_n:
    inc rdx
    jmp .lo_l
.lo_d:
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], rcx
    jmp .done

.st_trim:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_trim]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .st_cca
    mov rsi, [r12 + PF_OBJ + VAL_DATA]
    mov rdx, [r12 + PF_OBJ + VAL_LEN]
.tr_l:
    test rdx, rdx
    jz .tr_d
    cmp byte [rsi], ' '
    ja .tr_r
    inc rsi
    dec rdx
    jmp .tr_l
.tr_r:
    test rdx, rdx
    jz .tr_d
    cmp byte [rsi + rdx - 1], ' '
    ja .tr_d
    dec rdx
    jmp .tr_r
.tr_d:
    push rdx
    mov rdi, rbx
    call vm_arena_strdup
    pop rcx
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], rcx
    jmp .done

.st_cca:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_charCodeAt]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .st_ca
    xor eax, eax
    cmp qword [r12 + PF_ARGC], 1
    jb .cca_idx
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
.cca_idx:
    cmp rax, [r12 + PF_OBJ + VAL_LEN]
    jae .cca_0
    mov rcx, [r12 + PF_OBJ + VAL_DATA]
    movzx eax, byte [rcx + rax]
    jmp .cca_ret
.cca_0:
    xor eax, eax
.cca_ret:
    mov dword [r13 + VAL_TYPE], JVT_INT
    mov [r13 + VAL_DATA], rax
    jmp .done

.st_ca:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_charAt]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .st_match
    xor eax, eax
    cmp qword [r12 + PF_ARGC], 1
    jb .ca_idx
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
.ca_idx:
    cmp rax, [r12 + PF_OBJ + VAL_LEN]
    jae .done
    mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add rsi, rax
    mov edx, 1
    mov rdi, rbx
    call vm_arena_strdup
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov qword [r13 + VAL_LEN], 1
    jmp .done

.st_match:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_match]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .st_replace
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call vm_str_match
    jmp .done

.st_replace:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_replace]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .done
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call vm_str_replace

.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Array Method Dispatcher: vm_exec_arr(rdi=vm, rsi=pf, rdx=out_val)
; Supports: push, pop, join, slice, indexOf
; ============================================================================
vm_exec_arr:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, [r12 + PF_MPTR]
    mov r15, [r12 + PF_MLEN]

    ; arr.push(...)
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_push]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .a_pop
    xor r14d, r14d
.ap_l:
    cmp r14, [r12 + PF_ARGC]
    jae .ap_d
    imul rax, r14, VAL_SIZE
    lea rdx, [r12 + PF_ARGS + rax]
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    call vm_harr_push
    inc r14
    jmp .ap_l
.ap_d:
    mov eax, [r12 + PF_OBJ + VAL_DATA]
    shl rax, 5
    mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    mov dword [r13 + VAL_TYPE], JVT_INT
    mov [r13 + VAL_DATA], rax
    jmp .done

.a_pop:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_pop]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .a_join
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    mov rdx, r13
    call vm_harr_pop
    jmp .done

.a_join:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_join]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .a_slice
    lea rdx, [rel s_comma]
    mov ecx, 1
    cmp qword [r12 + PF_ARGC], 1
    jb .aj_go
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp]
    lea rcx, [rsp + 8]
    call val_to_str
    mov rdx, [rsp]
    mov rcx, [rsp + 8]
.aj_go:
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea r8, [rsp]
    lea r9, [rsp + 8]
    call vm_harr_join
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov rax, [rsp]
    mov [r13 + VAL_DATA], rax
    mov rax, [rsp + 8]
    mov [r13 + VAL_LEN], rax
    jmp .done

.a_slice:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_slice]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .a_map
    mov eax, [r12 + PF_OBJ + VAL_DATA]
    cmp eax, VM_MAX_ARRS
    jae .done
    shl rax, 5
    mov r8d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    xor r9, r9
    mov r10, r8
    cmp qword [r12 + PF_ARGC], 1
    jb .asl_do
    push r8
    push r10
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    pop r10
    pop r8
    mov r9, rax
    test r9, r9
    jns .asl_a
    add r9, r8
    jns .asl_a
    xor r9, r9
.asl_a:
    cmp r9, r8
    cmova r9, r8
    cmp qword [r12 + PF_ARGC], 2
    jb .asl_do
    push r8
    push r9
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    pop r9
    pop r8
    mov r10, rax
    test r10, r10
    jns .asl_b
    add r10, r8
    jns .asl_b
    xor r10, r10
.asl_b:
    cmp r10, r8
    cmova r10, r8
.asl_do:
    push r9
    push r10
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    pop r10
    pop r9
    test eax, eax
    js .done
    mov r14d, eax
    mov dword [r13 + VAL_TYPE], JVT_ARR
    mov [r13 + VAL_DATA], rax
.asl_l:
    cmp r9, r10
    jae .done
    mov eax, [r12 + PF_OBJ + VAL_DATA]
    shl rax, 5
    mov rdx, [rbx + VM_ARRS_OFF + rax + HARR_DATA]
    imul rcx, r9, VAL_SIZE
    add rdx, rcx
    push r9
    push r10
    mov rdi, rbx
    mov esi, r14d
    call vm_harr_push
    pop r10
    pop r9
    inc r9
    jmp .asl_l

.a_map:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_map]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .a_filter
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    xor ecx, ecx                ; mode 0 = map
    call vm_arr_hof
    jmp .done

.a_filter:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_filter]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .a_foreach
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov ecx, 1                  ; mode 1 = filter
    call vm_arr_hof
    jmp .done

.a_foreach:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_forEach]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .done
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov ecx, 2                  ; mode 2 = forEach
    call vm_arr_hof

.done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; classList Method Dispatcher: vm_exec_classlist(rdi=vm, rsi=pf, rdx=out_val)
; Supports: contains(cls), add(cls), remove(cls), toggle(cls)
; ============================================================================
vm_exec_classlist:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..1023]=new_class_buf, [rsp+1024]=cls_p, [rsp+1032]=cls_l, [rsp+1040]=old_p, [rsp+1048]=old_l, [rsp+1056]=op
    sub rsp, 1072
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    cmp qword [r12 + PF_ARGC], 1
    jb .done

    ; Identify op: 0=contains, 1=add, 2=remove, 3=toggle
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_contains]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .chk_add
    mov dword [rsp + 1056], 0
    jmp .got_op
.chk_add:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_add]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .chk_rem
    mov dword [rsp + 1056], 1
    jmp .got_op
.chk_rem:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_remove]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .chk_tog
    mov dword [rsp + 1056], 2
    jmp .got_op
.chk_tog:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_toggle]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .done
    mov dword [rsp + 1056], 3

.got_op:
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 1024]
    lea rcx, [rsp + 1032]
    call val_to_str
    cmp qword [rsp + 1032], 0
    je .done

    mov qword [rsp + 1040], 0
    mov qword [rsp + 1048], 0
    mov rdi, [rbx + VM_DOC]
    mov esi, [r12 + PF_OBJ + VAL_EXTRA]
    lea rdx, [rel s_class]
    mov ecx, 5
    lea r8, [rsp + 1040]
    lea r9, [rsp + 1048]
    call dom_get_attr

    ; Scan space-delimited tokens in old class string:
    ; Build filtered output (without target cls) into [rsp..1023], track r14d=found, r15=out_len
    xor r14d, r14d              ; found = 0
    xor r15, r15                ; out_len = 0
    mov r8, [rsp + 1040]
    mov r9, [rsp + 1048]
    xor r10, r10                ; pos = 0
.scan:
    cmp r10, r9
    jae .scan_done
    cmp byte [r8 + r10], ' '
    ja .tok_s
    inc r10
    jmp .scan
.tok_s:
    mov r11, r10
.tok_e:
    cmp r10, r9
    jae .tok_chk
    cmp byte [r8 + r10], ' '
    jbe .tok_chk
    inc r10
    jmp .tok_e
.tok_chk:
    mov rcx, r10
    sub rcx, r11                ; tok_len
    push r8
    push r9
    push r10
    push r11
    push rcx
    lea rdi, [r8 + r11]
    mov rsi, rcx
    mov rdx, [rsp + 40 + 1024]
    mov rcx, [rsp + 40 + 1032]
    call str_eq
    pop rcx
    pop r11
    pop r10
    pop r9
    pop r8
    test eax, eax
    jz .keep_tok
    mov r14d, 1
    jmp .scan
.keep_tok:
    lea rax, [r15 + rcx + 2]
    cmp rax, 1020
    ja .scan
    test r15, r15
    jz .kt_cp
    mov byte [rsp + r15], ' '
    inc r15
.kt_cp:
    push r8
    push r9
    push r10
    push rcx
    lea rdi, [rsp + 32 + r15]
    lea rsi, [r8 + r11]
    mov rdx, rcx
    call mem_copy
    pop rcx
    pop r10
    pop r9
    pop r8
    add r15, rcx
    jmp .scan

.scan_done:
    mov eax, [rsp + 1056]
    test eax, eax
    jnz .not_contains
    ; contains -> bool(r14d)
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov [r13 + VAL_DATA], r14
    jmp .done

.not_contains:
    cmp eax, 1
    je .do_add
    cmp eax, 2
    je .do_remove
    ; toggle: if found -> remove & return false; else add & return true
    test r14d, r14d
    jnz .tog_rem
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov qword [r13 + VAL_DATA], 1
    jmp .append_cls
.tog_rem:
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov qword [r13 + VAL_DATA], 0
    jmp .commit

.do_add:
    test r14d, r14d
    jnz .done                   ; already present
.append_cls:
    mov rdx, [rsp + 1032]
    lea rax, [r15 + rdx + 2]
    cmp rax, 1020
    ja .done
    test r15, r15
    jz .ac_cp
    mov byte [rsp + r15], ' '
    inc r15
.ac_cp:
    lea rdi, [rsp + r15]
    mov rsi, [rsp + 1024]
    push rdx
    call mem_copy
    pop rdx
    add r15, rdx
    jmp .commit

.do_remove:
    test r14d, r14d
    jz .done

.commit:
    mov rdi, [rbx + VM_DOC]
    mov esi, [r12 + PF_OBJ + VAL_EXTRA]
    lea rdx, [rel s_class]
    mov ecx, 5
    mov r8, rsp
    mov r9, r15
    call dom_set_attr
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1

.done:
    add rsp, 1072
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Canvas 2D Method Dispatcher: vm_exec_ctx2d(rdi=vm, rsi=pf, rdx=out_val)
; Supports: fillRect, clearRect, fillText, createImageData, putImageData, putMemoryImage
; ============================================================================
vm_exec_ctx2d:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..71]=3 JsVals (w,h,data), [rsp+72..119]=6 int args
    sub rsp, 128
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, [r12 + PF_MPTR]
    mov r15, [r12 + PF_MLEN]

    ; fillRect(x, y, w, h)
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_fillRect]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .c_clear
    cmp qword [r12 + PF_ARGC], 4
    jb .done
    call .load_4_ints
    mov edi, [r12 + PF_OBJ + VAL_DATA]
    mov rsi, [rsp + 72]
    mov rdx, [rsp + 80]
    mov rcx, [rsp + 88]
    mov r8, [rsp + 96]
    call canvas_fill_rect
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    jmp .done

.c_clear:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_clearRect]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .c_text
    cmp qword [r12 + PF_ARGC], 4
    jb .done
    call .load_4_ints
    mov edi, [r12 + PF_OBJ + VAL_DATA]
    mov rsi, [rsp + 72]
    mov rdx, [rsp + 80]
    mov rcx, [rsp + 88]
    mov r8, [rsp + 96]
    call canvas_clear_rect
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    jmp .done

.c_text:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_fillText]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .c_create_img
    cmp qword [r12 + PF_ARGC], 3
    jb .done
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 72]
    lea rcx, [rsp + 80]
    call val_to_str
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    mov [rsp + 88], rax
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    mov [rsp + 96], rax
    mov edi, [r12 + PF_OBJ + VAL_DATA]
    mov rsi, [rsp + 72]
    mov rdx, [rsp + 80]
    mov rcx, [rsp + 88]
    mov r8, [rsp + 96]
    call canvas_fill_text
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    jmp .done

.c_create_img:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_createImageData]
    mov ecx, 15
    call str_eq
    test eax, eax
    jz .c_put_img
    cmp qword [r12 + PF_ARGC], 2
    jb .done
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov [rsp + 72], rax         ; w
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    mov [rsp + 80], rax         ; h
    mov r8, [rsp + 72]
    mov r9, [rsp + 80]
    cmp r8, 1
    jl .done
    cmp r9, 1
    jl .done
    cmp r8, 4096
    ja .done
    cmp r9, 4096
    ja .done
    imul r8, r9
    shl r8, 2                   ; byte_len = w * h * 4
    mov [rsp + 88], r8
    cmp r8, 16384
    ja .ci_mmap
    mov rdi, rbx
    mov rsi, r8
    call vm_arena_alloc
    test rax, rax
    jz .done
    push rax
    mov rdi, rax
    mov rsi, [rsp + 88 + 8]
    call mem_zero
    pop rax
    jmp .ci_obj
.ci_mmap:
    mov rdi, rbx
    mov rsi, r8
    call vm_mmap_alloc
    test rax, rax
    jz .done
.ci_obj:
    mov [rsp + 96], rax         ; data_ptr
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    ; width
    mov dword [rsp + VAL_TYPE], JVT_INT
    mov rax, [rsp + 72]
    mov [rsp + VAL_DATA], rax
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_width]
    mov ecx, 5
    mov r8, rsp
    call vm_hobj_set
    ; height
    mov dword [rsp + VAL_TYPE], JVT_INT
    mov rax, [rsp + 80]
    mov [rsp + VAL_DATA], rax
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_height]
    mov ecx, 6
    mov r8, rsp
    call vm_hobj_set
    ; data
    mov dword [rsp + VAL_TYPE], JVT_BYTES
    mov rax, [rsp + 96]
    mov [rsp + VAL_DATA], rax
    mov rax, [rsp + 88]
    mov [rsp + VAL_LEN], rax
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_data]
    mov ecx, 4
    mov r8, rsp
    call vm_hobj_set
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r14
    jmp .done

.c_put_img:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_putImageData]
    mov ecx, 12
    call str_eq
    test eax, eax
    jz .c_put_mem
    cmp qword [r12 + PF_ARGC], 3
    jb .done
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    jne .done
    mov r14d, [r12 + PF_ARGS + VAL_DATA]
    ; Fetch width, height, data
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_width]
    mov ecx, 5
    lea r8, [rsp]
    call vm_hobj_get
    test eax, eax
    jz .done
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_height]
    mov ecx, 6
    lea r8, [rsp + 24]
    call vm_hobj_get
    test eax, eax
    jz .done
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_data]
    mov ecx, 4
    lea r8, [rsp + 48]
    call vm_hobj_get
    test eax, eax
    jz .done
    cmp dword [rsp + 48 + VAL_TYPE], JVT_BYTES
    jne .done
    mov rdi, rsp
    call val_to_int
    mov [rsp + 72], rax         ; w
    lea rdi, [rsp + 24]
    call val_to_int
    mov [rsp + 80], rax         ; h
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    mov [rsp + 88], rax         ; dx
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    mov [rsp + 96], rax         ; dy
    ; Bounds check: w * h * 4 <= data.len
    mov rax, [rsp + 72]
    cmp rax, 1
    jl .done
    mov rcx, [rsp + 80]
    cmp rcx, 1
    jl .done
    imul rax, rcx
    shl rax, 2
    cmp rax, [rsp + 48 + VAL_LEN]
    ja .done
    mov edi, [r12 + PF_OBJ + VAL_DATA]
    mov rsi, [rsp + 48 + VAL_DATA]
    mov rdx, [rsp + 72]
    mov rcx, [rsp + 80]
    mov r8, [rsp + 88]
    mov r9, [rsp + 96]
    call canvas_put_rgba
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    jmp .done

.c_put_mem:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_putMemoryImage]
    mov ecx, 14
    call str_eq
    test eax, eax
    jz .done
    cmp qword [r12 + PF_ARGC], 6
    jb .done
    ; arg0: JVT_WASM (or HOBJ with exports)
    xor r14, r14
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_WASM
    jne .pm_hobj
    mov r14, [r12 + PF_ARGS + VAL_DATA]
    jmp .pm_have
.pm_hobj:
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    jne .done
    mov rdi, rbx
    mov esi, [r12 + PF_ARGS + VAL_DATA]
    lea rdx, [rel s_exports]
    mov ecx, 7
    mov r8, rsp
    call vm_hobj_get
    test eax, eax
    jz .done
    cmp dword [rsp + VAL_TYPE], JVT_WASM
    jne .done
    mov r14, [rsp + VAL_DATA]
.pm_have:
    test r14, r14
    jz .done
    ; Args 1..5 -> off, w, h, dx, dy
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    mov [rsp + 72], rax         ; off
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    mov [rsp + 80], rax         ; w
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_to_int
    mov [rsp + 88], rax         ; h
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 4]
    call val_to_int
    mov [rsp + 96], rax         ; dx
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 5]
    call val_to_int
    mov [rsp + 104], rax        ; dy

    mov rdi, r14
    lea rsi, [rsp + 112]        ; out_mem_len
    call wasm_get_memory
    test rax, rax
    jz .done
    mov r15, rax                ; mem_ptr
    mov r8, [rsp + 72]          ; off
    test r8, r8
    js .done
    mov r9, [rsp + 80]          ; w
    mov r10, [rsp + 88]         ; h
    cmp r9, 1
    jl .done
    cmp r10, 1
    jl .done
    imul r9, r10
    shl r9, 2
    add r9, r8
    cmp r9, [rsp + 112]
    ja .done
    mov edi, [r12 + PF_OBJ + VAL_DATA]
    lea rsi, [r15 + r8]
    mov rdx, [rsp + 80]
    mov rcx, [rsp + 88]
    mov r8, [rsp + 96]
    mov r9, [rsp + 104]
    call canvas_put_rgba
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    jmp .done

.load_4_ints:
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov [rsp + 8 + 72], rax
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    mov [rsp + 8 + 80], rax
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    mov [rsp + 8 + 88], rax
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_to_int
    mov [rsp + 8 + 96], rax
    ret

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
; WebAssembly Export Call & memorySlice: vm_exec_wasm(rdi=vm, rsi=pf, rdx=out_val)
; ============================================================================
vm_exec_wasm:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    ; [rsp..63]=args_i64[8], [rsp+64]=ret_i64, [rsp+72]=mem_len
    sub rsp, 80
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, [r12 + PF_OBJ + VAL_DATA] ; WasmInstance*
    test r14, r14
    jz .done

    ; Check memorySlice(off, len)
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_memorySlice]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .call_export
    mov rdi, r14
    lea rsi, [rsp + 72]
    call wasm_get_memory
    test rax, rax
    jz .done
    mov r8, rax                 ; mem_ptr
    xor r9, r9                  ; off = 0
    mov r10, [rsp + 72]         ; mem_len
    cmp qword [r12 + PF_ARGC], 1
    jb .ms_ok
    push r8
    push r10
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    pop r10
    pop r8
    mov r9, rax
    test r9, r9
    jns .ms_off_ok
    xor r9, r9
.ms_off_ok:
    cmp r9, r10
    cmova r9, r10
    sub r10, r9                 ; remaining
    cmp qword [r12 + PF_ARGC], 2
    jb .ms_ok
    push r8
    push r9
    push r10
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    pop r10
    pop r9
    pop r8
    test rax, rax
    jns .ms_l_pos
    xor eax, eax
.ms_l_pos:
    cmp rax, r10
    cmovb r10, rax
.ms_ok:
    mov dword [r13 + VAL_TYPE], JVT_BYTES
    lea rax, [r8 + r9]
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], r10
    jmp .done

.call_export:
    xor ecx, ecx
.marshal:
    cmp rcx, [r12 + PF_ARGC]
    jae .invoke
    cmp ecx, 8
    jae .invoke
    push rcx
    imul rax, rcx, VAL_SIZE
    lea rdi, [r12 + PF_ARGS + rax]
    call val_to_int
    pop rcx
    mov [rsp + rcx * 8], rax
    inc ecx
    jmp .marshal

.invoke:
    mov qword [rsp + 64], 0
    mov rdi, r14
    mov rsi, [r12 + PF_MPTR]
    mov rdx, [r12 + PF_MLEN]
    mov rcx, rsp
    mov r8, [r12 + PF_ARGC]
    lea r9, [rsp + 64]
    call wasm_call_export
    test rax, rax
    js .done
    mov dword [r13 + VAL_TYPE], JVT_INT
    mov rax, [rsp + 64]
    mov [r13 + VAL_DATA], rax

.done:
    add rsp, 80
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; fetch(url) Built-in: vm_exec_fetch(rdi=vm, rsi=pf, rdx=out_val)
; Resolves URL against DOC_BASE_URL_PTR, calls real http_fetch (TLS 1.3 + h2),
; returns Response/Promise HOBJ supporting .ok, .status, .text(), .json(),
; .arrayBuffer(), AND .then(fn)!
; ============================================================================
vm_exec_fetch:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [rsp..1343]=HttpResponse, [rsp+1344..2367]=resolved_url(1024),
    ;        [rsp+2368]=uptr, [rsp+2376]=ulen, [rsp+2384..2407]=tmp_val
    sub rsp, 2416
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    ; Zero HttpResponse
    mov rdi, rsp
    mov esi, RESP_SIZE
    call mem_zero

    xor r14d, r14d              ; status = 0
    xor r15, r15                ; body_ptr = 0
    mov qword [rsp + 2376], 0   ; body_len = 0

    cmp qword [r12 + PF_ARGC], 1
    jb .mk_resp
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 2368]
    lea rcx, [rsp + 2376]
    call val_to_str

    ; Resolve URL if DOC_BASE_URL_PTR != 0
    mov rax, [rbx + VM_DOC]
    mov rdi, [rax + DOC_BASE_URL_PTR]
    test rdi, rdi
    jz .raw_url
    mov rsi, [rsp + 2368]
    mov rdx, [rsp + 2376]
    lea rcx, [rsp + 1344]
    mov r8d, 1024
    call url_resolve
    lea rdi, [rsp + 1344]
    mov rsi, rax
    jmp .do_http
.raw_url:
    mov rdi, [rsp + 2368]
    mov rsi, [rsp + 2376]
.do_http:
    mov edx, HTTP_GET
    xor ecx, ecx
    xor r8d, r8d
    mov r9, rsp
    call http_fetch
    mov r14d, [rsp + RESP_STATUS]
    mov rcx, [rsp + RESP_BODY_LEN]
    mov [rsp + 2376], rcx
    test rcx, rcx
    jz .free_http
    ; Copy response body into VM-owned arena or tracked mmap
    cmp rcx, 65536
    ja .body_mmap
    mov rdi, rbx
    lea rsi, [rcx + 1]
    call vm_arena_alloc
    jmp .body_cp
.body_mmap:
    mov rdi, rbx
    lea rsi, [rcx + 1]
    call vm_mmap_alloc
.body_cp:
    test rax, rax
    jz .free_http
    mov r15, rax
    mov rdi, r15
    mov rsi, [rsp + RESP_BODY_PTR]
    mov rdx, [rsp + RESP_BODY_LEN]
    call mem_copy
    mov rcx, [rsp + RESP_BODY_LEN]
    mov byte [r15 + rcx], 0
.free_http:
    mov rdi, rsp
    call http_response_free

.mk_resp:
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov ecx, eax
    imul rdx, rcx, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_RESPONSE | OBJF_SELF_RESOLVE
    mov [rbx + VM_OBJS_OFF + rdx + HOBJ_EXTRA], r15
    mov rax, [rsp + 2376]
    mov [rbx + VM_OBJS_OFF + rdx + HOBJ_EXTRA2], rax
    push rcx

    ; status
    mov dword [rsp + 8 + 2384 + VAL_TYPE], JVT_INT
    mov [rsp + 8 + 2384 + VAL_DATA], r14
    mov rdi, rbx
    mov esi, ecx
    lea rdx, [rel s_status]
    mov ecx, 6
    lea r8, [rsp + 8 + 2384]
    call vm_hobj_set

    ; ok = (status >= 200 && status < 300)
    xor eax, eax
    cmp r14d, 200
    jb .set_ok
    cmp r14d, 300
    jae .set_ok
    mov eax, 1
.set_ok:
    mov dword [rsp + 8 + 2384 + VAL_TYPE], JVT_BOOL
    mov [rsp + 8 + 2384 + VAL_DATA], rax
    mov rdi, rbx
    mov esi, [rsp]
    lea rdx, [rel s_ok]
    mov ecx, 2
    lea r8, [rsp + 8 + 2384]
    call vm_hobj_set

    pop rax
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], rax

.done:
    add rsp, 2416
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; WebAssembly.instantiate(bytes | array | url): vm_exec_wasm_inst(rdi=vm, rsi=pf, rdx=out_val)
; ============================================================================
vm_exec_wasm_inst:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..23]=tmp_val, [rsp+24..47]=fetch_out, [rsp+48]=bytes_ptr, [rsp+56]=bytes_len
    sub rsp, 64
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    cmp qword [r12 + PF_ARGC], 1
    jb .fail

    mov eax, [r12 + PF_ARGS + VAL_TYPE]
    cmp eax, JVT_BYTES
    je .from_bytes
    cmp eax, JVT_ARR
    je .from_arr
    cmp eax, JVT_STR
    je .from_url
    jmp .fail

.from_bytes:
    mov r14, [r12 + PF_ARGS + VAL_DATA]
    mov r15, [r12 + PF_ARGS + VAL_LEN]
    jmp .do_inst

.from_arr:
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp eax, VM_MAX_ARRS
    jae .fail
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    mov r15d, [r8 + HARR_LEN]
    test r15, r15
    jz .fail
    push r8
    mov rdi, rbx
    mov rsi, r15
    call vm_arena_alloc
    pop r8
    test rax, rax
    jz .fail
    mov r14, rax
    xor ecx, ecx
.fa_l:
    cmp rcx, r15
    jae .do_inst
    push rcx
    push r8
    imul rax, rcx, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    call val_to_int
    pop r8
    pop rcx
    mov [r14 + rcx], al
    inc rcx
    jmp .fa_l

.from_url:
    ; Reuse vm_exec_fetch to fetch the .wasm bytes
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rsp + 24]
    call vm_exec_fetch
    cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    jne .fail
    mov eax, [rsp + 24 + VAL_DATA]
    imul rax, HOBJ_SIZE
    mov r14, [rbx + VM_OBJS_OFF + rax + HOBJ_EXTRA]
    mov r15, [rbx + VM_OBJS_OFF + rax + HOBJ_EXTRA2]
    test r14, r14
    jz .fail
    test r15, r15
    jz .fail

.do_inst:
    mov rdi, r14
    mov rsi, r15
    call wasm_instantiate
    test rax, rax
    jz .fail
    mov r14, rax                ; WasmInstance*

    ; Track for cleanup in js_vm_free
    mov ecx, [rbx + VM_WASM_COUNT]
    cmp ecx, VM_MAX_WASMS
    jae .mk_objs
    inc dword [rbx + VM_WASM_COUNT]
    mov [rbx + VM_WASMS_OFF + rcx * 8], r14

.mk_objs:
    ; inst_obj = { exports: JVT_WASM(r14) }
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r15d, eax               ; inst_obj_id
    mov dword [rsp + VAL_TYPE], JVT_WASM
    mov [rsp + VAL_DATA], r14
    mov qword [rsp + VAL_LEN], 0
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_exports]
    mov ecx, 7
    mov r8, rsp
    call vm_hobj_set

    ; res_obj = { instance: inst_obj } with OBJF_PROMISE | OBJF_SELF_RESOLVE
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov ecx, eax
    imul rdx, rcx, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_SELF_RESOLVE
    mov dword [rsp + VAL_TYPE], JVT_HOBJ
    mov [rsp + VAL_DATA], r15
    push rcx
    mov rdi, rbx
    mov esi, ecx
    lea rdx, [rel s_instance]
    mov ecx, 8
    mov r8, rsp
    add r8, 8
    call vm_hobj_set
    pop rax
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], rax
    jmp .done

.fail:
    mov rdi, rbx
    lea rsi, [rel err_wasm]
    call vm_set_error
.done:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Heap Object Method Dispatcher: vm_exec_hobj_method(rdi=vm, rsi=pf, rdx=out_val)
; Handles Promise .then(fn), Response .text()/.json()/.arrayBuffer(), and user JVT_FN props.
; ============================================================================
vm_exec_hobj_method:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..23]=arg_val, [rsp+24..47]=ret_val
    sub rsp, 48
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov eax, [r12 + PF_OBJ + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .done
    imul rax, HOBJ_SIZE
    lea r14, [rbx + VM_OBJS_OFF + rax] ; HOBJ*

    ; Promise .then(onOk, onErr) & .catch(onErr)
    test dword [r14 + HOBJ_FLAGS], OBJF_PROMISE
    jz .chk_map
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_then]
    mov ecx, 4
    call str_eq
    test eax, eax
    jnz .do_prom_then
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_catch]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .chk_map
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov ecx, 1                  ; is_catch = 1
    call vm_promise_then_catch
    jmp .done
.do_prom_then:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    xor ecx, ecx                ; is_catch = 0
    call vm_promise_then_catch
    jmp .done

.chk_map:
    test dword [r14 + HOBJ_FLAGS], OBJF_MAP
    jz .chk_set
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call vm_exec_map_method
    jmp .done

.chk_set:
    test dword [r14 + HOBJ_FLAGS], OBJF_SET
    jz .chk_regexp
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call vm_exec_set_method
    jmp .done

.chk_regexp:
    test dword [r14 + HOBJ_FLAGS], OBJF_REGEXP
    jz .chk_urlsp
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call vm_exec_regexp_method
    jmp .done

.chk_urlsp:
    test dword [r14 + HOBJ_FLAGS], OBJF_URLSP
    jz .chk_formdata
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call vm_exec_urlsp_method
    jmp .done

.chk_formdata:
    test dword [r14 + HOBJ_FLAGS], OBJF_FORMDATA
    jz .chk_mutobs
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call vm_exec_formdata_method
    jmp .done

.chk_mutobs:
    test dword [r14 + HOBJ_FLAGS], OBJF_MUTOBS
    jz .chk_resp
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call vm_exec_mutobs_method
    jmp .done

.chk_resp:
    test dword [r14 + HOBJ_FLAGS], OBJF_AUDIONODE
    jz .chk_resp_real
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call vm_exec_audionode
    jmp .done
.chk_resp_real:
    test dword [r14 + HOBJ_FLAGS], OBJF_RESPONSE
    jz .user_prop
    ; r.text()
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_text]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .r_json
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov rax, [r14 + HOBJ_EXTRA]
    test rax, rax
    jnz .rt_ok
    lea rax, [rel s_sp]
.rt_ok:
    mov [r13 + VAL_DATA], rax
    mov rax, [r14 + HOBJ_EXTRA2]
    mov [r13 + VAL_LEN], rax
    jmp .done

.r_json:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_json]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .r_ab
    mov rsi, [r14 + HOBJ_EXTRA]
    mov rdx, [r14 + HOBJ_EXTRA2]
    test rsi, rsi
    jz .done
    mov rdi, rbx
    mov rcx, r13
    call json_parse_str
    jmp .done

.r_ab:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_arrayBuffer]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .user_prop
    mov dword [r13 + VAL_TYPE], JVT_BYTES
    mov rax, [r14 + HOBJ_EXTRA]
    mov [r13 + VAL_DATA], rax
    mov rax, [r14 + HOBJ_EXTRA2]
    mov [r13 + VAL_LEN], rax
    jmp .done

.user_prop:
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    mov rdx, [r12 + PF_MPTR]
    mov rcx, [r12 + PF_MLEN]
    mov r8, rsp
    call vm_hobj_get
    test eax, eax
    jz .done
    cmp dword [rsp + VAL_TYPE], JVT_FN
    jne .done
    ; Bind 'this' = PF_OBJ around method call!
    sub rsp, 32
    mov rdi, rsp
    lea rsi, [rbx + VM_THIS_VAL]
    call val_copy
    lea rdi, [rbx + VM_THIS_VAL]
    lea rsi, [r12 + PF_OBJ]
    call val_copy
    mov rdi, rbx
    mov esi, [rsp + 32 + VAL_DATA]
    lea rdx, [r12 + PF_ARGS]
    mov ecx, [r12 + PF_ARGC]
    mov r8, r13
    call js_call_fn
    lea rdi, [rbx + VM_THIS_VAL]
    mov rsi, rsp
    call val_copy
    add rsp, 32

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
; Expression Parser: Primary
; ============================================================================
js_parse_primary:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [rsp..39]=saved lexer state, [rsp+40..63]=tmp_val, [rsp+64]=kp, [rsp+72]=kl, [rsp+80]=obj_or_arr_id
    sub rsp, 96
    mov rbx, rdi
    mov r12, rsi

.restart:
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov rdi, r12
    call val_set_null

    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_INT
    je .p_int
    cmp eax, TOK_FLOAT
    je .p_float
    cmp eax, TOK_STR
    je .p_str
    cmp eax, TOK_REGEX
    je .p_regex
    cmp eax, KW_TRUE
    je .p_true
    cmp eax, KW_FALSE
    je .p_false
    cmp eax, KW_NULL
    je .p_null
    cmp eax, KW_UNDEFINED
    je .p_null
    cmp eax, KW_NEW
    je .p_new
    cmp eax, KW_THIS
    je .p_this
    cmp eax, KW_SUPER
    je .p_super
    cmp eax, KW_ASYNC
    je .p_async
    cmp eax, TOK_LPAREN
    je .p_paren
    cmp eax, TOK_LBRACE
    je .p_obj_lit
    cmp eax, TOK_LBRACK
    je .p_arr_lit
    cmp eax, KW_FUNCTION
    je .p_func
    cmp eax, TOK_IDENT
    je .p_ident

    mov rdi, rbx
    lea rsi, [rel err_syntax]
    call vm_set_error
    jmp .done

.p_new:
    mov dword [rbx + VM_IN_NEW], 1
    mov rdi, rbx
    call js_lex_next
    jmp .restart

.p_this:
    mov rdi, r12
    lea rsi, [rbx + VM_THIS_VAL]
    call val_copy
    mov rdi, rbx
    call js_lex_next
    jmp .done

.p_super:
    mov rdi, rbx
    mov rsi, r12
    call vm_call_super
    jmp .done

.p_regex:
    cmp dword [rbx + VM_SKIPPING], 0
    jne .p_rx_adv
    mov rdi, rbx
    mov rsi, [rbx + VM_TOK_PTR]
    mov rdx, [rbx + VM_TOK_LEN]
    mov ecx, [rbx + VM_TOK_INT]
    mov r8, r12
    call vm_regexp_new
.p_rx_adv:
    mov rdi, rbx
    call js_lex_next
    jmp .done

.p_async:
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], KW_FUNCTION
    je .p_async_fn
    ; async (...) => ... or async x => ...
    mov rdi, rbx
    mov rsi, r12
    call js_parse_primary
    cmp dword [r12 + VAL_TYPE], JVT_FN
    jne .done
    mov eax, [r12 + VAL_DATA]
    imul rax, FN_SIZE
    or dword [rbx + VM_FUNCS_OFF + rax + FN_FLAGS], FN_FLAG_ASYNC
    jmp .done
.p_async_fn:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    mov edx, 1
    call js_parse_func_lit
    cmp dword [r12 + VAL_TYPE], JVT_FN
    jne .done
    mov eax, [r12 + VAL_DATA]
    imul rax, FN_SIZE
    or dword [rbx + VM_FUNCS_OFF + rax + FN_FLAGS], FN_FLAG_ASYNC
    jmp .done

.p_int:
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov rax, [rbx + VM_TOK_INT]
    mov [r12 + VAL_DATA], rax
    mov rdi, rbx
    call js_lex_next
    jmp .done

.p_float:
    mov dword [r12 + VAL_TYPE], JVT_FLOAT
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

; --- Object Literal: { key: expr, "str": expr, ... } ---
.p_obj_lit:
    mov rdi, rbx
    call js_lex_next            ; consume '{'
    mov dword [rsp + 80], -1
    cmp dword [rbx + VM_SKIPPING], 0
    jne .ol_loop
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov [rsp + 80], eax
    mov dword [r12 + VAL_TYPE], JVT_HOBJ
    mov [r12 + VAL_DATA], rax
.ol_loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_TOK_KIND], TOK_RBRACE
    je .ol_end
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .ol_bad
    ; Key: IDENT, STR, INT, or any KW_*
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_STR
    je .ol_key_tok
    cmp eax, TOK_IDENT
    je .ol_key_tok
    cmp eax, TOK_INT
    je .ol_key_tok
    cmp eax, KW_LET
    jb .ol_bad
    cmp eax, KW_AWAIT
    ja .ol_bad
.ol_key_tok:
    mov rax, [rbx + VM_TOK_PTR]
    mov [rsp + 64], rax
    mov rax, [rbx + VM_TOK_LEN]
    mov [rsp + 72], rax
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], TOK_COLON
    je .ol_colon
    ; Shorthand property { x } -> x: x
    lea rdi, [rsp + 40]
    call val_set_null
    cmp dword [rbx + VM_SKIPPING], 0
    jne .ol_store
    mov rdi, rbx
    mov rsi, [rsp + 64]
    mov rdx, [rsp + 72]
    call vm_find_var
    test rax, rax
    jz .ol_store
    lea rdi, [rsp + 40]
    lea rsi, [rax + VAR_VAL]
    call val_copy
    jmp .ol_store
.ol_colon:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    lea rsi, [rsp + 40]
    call js_parse_assign
.ol_store:
    cmp dword [rbx + VM_SKIPPING], 0
    jne .ol_comma
    mov esi, [rsp + 80]
    test esi, esi
    js .ol_comma
    mov rdi, rbx
    mov rdx, [rsp + 64]
    mov rcx, [rsp + 72]
    lea r8, [rsp + 40]
    call vm_hobj_set
.ol_comma:
    cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    jne .ol_loop
    mov rdi, rbx
    call js_lex_next
    jmp .ol_loop
.ol_end:
    mov rdi, rbx
    call js_lex_next
    jmp .done
.ol_bad:
    mov rdi, rbx
    lea rsi, [rel err_unexpected]
    call vm_set_error
    jmp .done

; --- Array Literal: [expr, expr, ...] ---
.p_arr_lit:
    mov rdi, rbx
    call js_lex_next            ; consume '['
    mov dword [rsp + 80], -1
    cmp dword [rbx + VM_SKIPPING], 0
    jne .al_loop
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov [rsp + 80], eax
    mov dword [r12 + VAL_TYPE], JVT_ARR
    mov [r12 + VAL_DATA], rax
.al_loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_TOK_KIND], TOK_RBRACK
    je .al_end
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .ol_bad
    mov rdi, rbx
    lea rsi, [rsp + 40]
    call js_parse_assign
    cmp dword [rbx + VM_SKIPPING], 0
    jne .al_comma
    mov esi, [rsp + 80]
    test esi, esi
    js .al_comma
    mov rdi, rbx
    lea rdx, [rsp + 40]
    call vm_harr_push
.al_comma:
    cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    jne .al_loop
    mov rdi, rbx
    call js_lex_next
    jmp .al_loop
.al_end:
    mov rdi, rbx
    call js_lex_next
    jmp .done

; --- Parenthesized expr OR Arrow function (a, b) => ... ---
.p_paren:
    ; Save lexer state for arrow-function lookahead
    mov rax, [rbx + VM_POS]
    mov [rsp], rax
    mov eax, [rbx + VM_TOK_KIND]
    mov [rsp + 8], eax
    mov rax, [rbx + VM_TOK_PTR]
    mov [rsp + 16], rax
    mov rax, [rbx + VM_TOK_LEN]
    mov [rsp + 24], rax
    mov rax, [rbx + VM_TOK_INT]
    mov [rsp + 32], rax

    mov rdi, rbx
    call js_lex_next            ; consume '('
    cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    je .pa_rp
.pa_scan:
    cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    jne .pa_not_arrow
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    jne .pa_chk_rp
    mov rdi, rbx
    call js_lex_next
    jmp .pa_scan
.pa_chk_rp:
    cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    jne .pa_not_arrow
.pa_rp:
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], TOK_ARROW
    jne .pa_not_arrow

    ; Confirmed arrow function! Restore state right after '(' and bind params
    mov rax, [rsp]
    mov [rbx + VM_POS], rax
    mov rdi, rbx
    call js_lex_next            ; first token after '('

    mov eax, [rbx + VM_FN_COUNT]
    cmp eax, VM_MAX_FUNCS
    jae .pa_oom
    mov r14d, eax               ; fn_idx
    xor r15, r15                ; fn_ptr = 0 if skipping
    cmp dword [rbx + VM_SKIPPING], 0
    jne .pa_ploop
    inc dword [rbx + VM_FN_COUNT]
    imul rcx, rax, FN_SIZE
    lea r15, [rbx + VM_FUNCS_OFF + rcx]
    mov rdi, r15
    mov esi, FN_SIZE
    call mem_zero
    mov dword [r15 + FN_ENV_ID], -1
.pa_ploop:
    cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    je .pa_pend
    test r15, r15
    jz .pa_padv
    mov eax, [r15 + FN_PARAM_COUNT]
    cmp eax, FN_MAX_PARAMS
    jae .pa_padv
    inc dword [r15 + FN_PARAM_COUNT]
    imul rcx, rax, 16
    mov rdx, [rbx + VM_TOK_LEN]
    cmp rdx, 15
    jbe .pa_plok
    mov rdx, 15
.pa_plok:
    lea rdi, [r15 + FN_PARAMS + rcx]
    mov rsi, [rbx + VM_TOK_PTR]
    push rdi
    push rdx
    call mem_copy
    pop rdx
    pop rdi
    mov byte [rdi + rdx], 0
.pa_padv:
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    jne .pa_ploop
    mov rdi, rbx
    call js_lex_next
    jmp .pa_ploop
.pa_pend:
    mov rdi, rbx
    call js_lex_next            ; consume ')' -> now on TOK_ARROW
    mov rdi, rbx
    mov rsi, r15
    mov edx, r14d
    mov rcx, r12
    call js_parse_arrow_body
    jmp .done

.pa_oom:
    mov rdi, rbx
    lea rsi, [rel err_oom]
    call vm_set_error
    jmp .done

.pa_not_arrow:
    ; Restore lexer state and parse normal (expr)
    mov rax, [rsp]
    mov [rbx + VM_POS], rax
    mov dword [rbx + VM_CAN_REGEX], 1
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

; --- Identifier OR single-param arrow function `x => ...` ---
.p_ident:
    mov r13, [rbx + VM_TOK_PTR]
    mov r14, [rbx + VM_TOK_LEN]
    mov rdi, rbx
    call js_lex_next

    cmp dword [rbx + VM_TOK_KIND], TOK_ARROW
    jne .not_single_arrow
    ; Single-param arrow function: r13/r14 => ...
    mov eax, [rbx + VM_FN_COUNT]
    cmp eax, VM_MAX_FUNCS
    jae .pa_oom
    mov edx, eax
    xor r15, r15
    cmp dword [rbx + VM_SKIPPING], 0
    jne .sa_body
    inc dword [rbx + VM_FN_COUNT]
    imul rcx, rax, FN_SIZE
    lea r15, [rbx + VM_FUNCS_OFF + rcx]
    push rdx
    mov rdi, r15
    mov esi, FN_SIZE
    call mem_zero
    mov dword [r15 + FN_ENV_ID], -1
    mov dword [r15 + FN_PARAM_COUNT], 1
    mov rdx, r14
    cmp rdx, 15
    jbe .sa_pl
    mov rdx, 15
.sa_pl:
    lea rdi, [r15 + FN_PARAMS]
    mov rsi, r13
    push rdx
    call mem_copy
    pop rdx
    mov byte [r15 + FN_PARAMS + rdx], 0
    pop rdx
.sa_body:
    mov rdi, rbx
    mov rsi, r15
    mov rcx, r12
    call js_parse_arrow_body
    jmp .done

.not_single_arrow:
    ; Check built-in globals first (only if not shadowed by a local variable? Check built-ins first for speed)
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_document]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .chk_window
    mov eax, OBJ_DOCUMENT
    jmp .ret_builtin
.chk_window:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_window]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .chk_console
    mov eax, OBJ_WINDOW
    jmp .ret_builtin
.chk_console:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_console]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .chk_math
    mov eax, OBJ_CONSOLE
    jmp .ret_builtin
.chk_math:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_Math]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .chk_json
    mov eax, OBJ_MATH
    jmp .ret_builtin
.chk_json:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_JSON]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .chk_wasm
    mov eax, OBJ_JSON
    jmp .ret_builtin
.chk_wasm:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_WebAssembly]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .chk_fetch
    mov eax, OBJ_WASM_NS
    jmp .ret_builtin
.chk_fetch:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_fetch]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .chk_setto
    mov eax, OBJ_FETCH_FN
    jmp .ret_builtin
.chk_setto:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_setTimeout]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .chk_raf
    mov eax, OBJ_SETTIMEOUT_FN
    jmp .ret_builtin
.chk_raf:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_raf]
    mov ecx, 21
    call str_eq
    test eax, eax
    jz .chk_pint
    mov eax, OBJ_RAF_FN
    jmp .ret_builtin
.chk_pint:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_parseInt]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .chk_pflt
    mov eax, OBJ_PARSEINT_FN
    jmp .ret_builtin
.chk_pflt:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_parseFloat]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .chk_u8
    mov eax, OBJ_PARSEFLOAT_FN
    jmp .ret_builtin
.chk_u8:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_Uint8Array]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .chk_jb
    mov eax, OBJ_UINT8ARRAY_CTOR
    jmp .ret_builtin
.chk_jb:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_jit_bench_fn]
    mov ecx, 18
    call str_eq
    test eax, eax
    jz .chk_ls
    mov eax, OBJ_JIT_BENCH
    jmp .ret_builtin
.chk_ls:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_localStorage]
    mov ecx, 12
    call str_eq
    test eax, eax
    jz .chk_ws
    mov eax, OBJ_LOCALSTORAGE
    jmp .ret_builtin
.chk_ws:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_WebSocket]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .chk_ac
    mov eax, OBJ_WEBSOCKET_CTOR
    jmp .ret_builtin
.chk_ac:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_AudioContext]
    mov ecx, 12
    call str_eq
    test eax, eax
    jz .chk_oac
    mov eax, OBJ_AUDIOCTX_CTOR
    jmp .ret_builtin
.chk_oac:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_OfflineAudioCtx]
    mov ecx, 19
    call str_eq
    test eax, eax
    jz .chk_p5_builtins
    mov eax, OBJ_OFFLINEAUDIO_CT
    jmp .ret_builtin
.chk_p5_builtins:
    mov rdi, r13
    mov rsi, r14
    call vm_lookup_p5_builtin
    test eax, eax
    jz .lookup_var
.ret_builtin:
    mov dword [r12 + VAL_TYPE], JVT_OBJ
    mov [r12 + VAL_DATA], rax
    jmp .done

.lookup_var:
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
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Expression Parser: Postfix (.prop, [idx], (args), ++, --)
; ============================================================================
js_parse_postfix:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, PF_FRAME
    mov rbx, rdi
    mov r12, rsi

    call js_parse_primary

.loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_DOT
    je .do_dot
    cmp eax, TOK_LBRACK
    je .do_bracket
    cmp eax, TOK_LPAREN
    je .do_call
    cmp eax, TOK_PLUSPLUS
    je .do_post_inc
    cmp eax, TOK_MINUSMINUS
    je .do_post_dec
    jmp .done

; --- Postfix ++ / -- ---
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
    lea rdi, [rsp + PF_LV]
    lea rsi, [rbx + VM_LAST_LV]
    call val_copy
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

; --- Bracket Indexing: base[expr] ---
.do_bracket:
    lea rdi, [rsp + PF_OBJ]
    mov rsi, r12
    call val_copy
    mov rdi, rbx
    call js_lex_next            ; consume '['
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    call js_parse_expr
    mov rdi, rbx
    mov esi, TOK_RBRACK
    call js_expect
    test eax, eax
    jz .done

    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov rdi, r12
    call val_set_null
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop

    mov eax, [rsp + PF_OBJ + VAL_TYPE]
    cmp eax, JVT_ARR
    je .br_arr
    cmp eax, JVT_HOBJ
    je .br_hobj
    cmp eax, JVT_BYTES
    je .br_bytes
    cmp eax, JVT_STR
    je .br_str
    jmp .loop

.br_arr:
    lea rdi, [rsp + PF_ARGS]
    call val_to_int
    mov r13, rax
    mov r14d, [rsp + PF_OBJ + VAL_DATA]
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_ARR_ELEM
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r14d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    mov rdi, rbx
    mov esi, r14d
    mov rdx, r13
    mov rcx, r12
    call vm_harr_get
    jmp .loop

.br_hobj:
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str
    mov r14d, [rsp + PF_OBJ + VAL_DATA]
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_OBJ_PROP
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r14d
    mov rax, [rsp + PF_P1]
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], rax
    mov rax, [rsp + PF_L1]
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], rax
    mov rdi, rbx
    mov esi, r14d
    mov rdx, [rsp + PF_P1]
    mov rcx, [rsp + PF_L1]
    mov r8, r12
    call vm_hobj_get
    jmp .loop

.br_bytes:
    lea rdi, [rsp + PF_ARGS]
    call val_to_int
    mov r13, rax                ; elem index
    mov r14, [rsp + PF_OBJ + VAL_DATA]
    mov r15, [rsp + PF_OBJ + VAL_LEN] ; byteLength
    mov ecx, [rsp + PF_OBJ + VAL_EXTRA]
    cmp ecx, 1
    je .br_i32arr
    cmp ecx, 2
    je .br_f64arr
    ; Uint8Array (1 byte/elem)
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_BYTES_ELEM
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r14
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r13
    cmp r13, r15
    jae .br_b0
    movzx eax, byte [r14 + r13]
    jmp .br_bret
.br_i32arr:
    shr r15, 2                  ; elem count
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_INT32_ELEM
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r14
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r13
    cmp r13, r15
    jae .br_b0
    movsxd rax, dword [r14 + r13 * 4]
    jmp .br_bret
.br_f64arr:
    shr r15, 3                  ; elem count
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_F64_ELEM
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r14
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r13
    cmp r13, r15
    jae .br_b0
    mov rax, [r14 + r13 * 8]
    mov dword [r12 + VAL_TYPE], JVT_FLOAT
    mov [r12 + VAL_DATA], rax
    jmp .loop
.br_b0:
    xor eax, eax
.br_bret:
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop

.br_str:
    lea rdi, [rsp + PF_ARGS]
    call val_to_int
    cmp rax, [rsp + PF_OBJ + VAL_LEN]
    jae .loop
    mov rsi, [rsp + PF_OBJ + VAL_DATA]
    add rsi, rax
    mov edx, 1
    mov rdi, rbx
    call vm_arena_strdup
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov qword [r12 + VAL_LEN], 1
    jmp .loop

; --- Member Access: obj.prop or obj.method(...) ---
.do_dot:
    lea rdi, [rsp + PF_OBJ]
    mov rsi, r12
    call val_copy
    mov rdi, rbx
    call js_lex_next
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_IDENT
    je .got_prop
    cmp eax, KW_LET
    jb .bad_dot
    cmp eax, KW_AWAIT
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

    cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    je .do_method_call

    ; Property GET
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
    cmp eax, JVT_HOBJ
    je .get_hobj_prop
    cmp eax, JVT_ARR
    je .get_arr_prop
    cmp eax, JVT_BYTES
    je .get_bytes_prop
    cmp eax, JVT_CTX2D
    je .get_ctx2d_prop
    cmp eax, JVT_WASM
    je .get_wasm_prop
    cmp eax, JVT_WS
    je .get_ws_prop
    cmp eax, JVT_WEBGL
    je .get_webgl_prop
    cmp eax, JVT_AUDIOCTX
    je .get_audioctx_prop
    jmp .loop

.get_ws_prop:
    mov rdi, rbx
    mov esi, [rsp + PF_OBJ + VAL_DATA]
    mov rdx, r13
    mov rcx, r14
    mov r8, r12
    call vm_ws_get_prop
    jmp .loop

.get_webgl_prop:
    mov rdi, r13
    mov rsi, r14
    mov rdx, r12
    call vm_webgl_get_prop
    jmp .loop

.get_audioctx_prop:
    mov rdi, [rsp + PF_OBJ + VAL_DATA]
    mov rsi, r13
    mov rdx, r14
    mov rcx, r12
    call vm_audioctx_get_prop
    jmp .loop

.get_hobj_prop:
    mov r15d, [rsp + PF_OBJ + VAL_DATA]
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_OBJ_PROP
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    ; Special dynamic properties: Map/Set .size and ArrayBuffer .byteLength
    cmp r15d, VM_MAX_OBJS
    jae .loop
    imul rax, r15, HOBJ_SIZE
    lea r8, [rbx + VM_OBJS_OFF + rax]
    test dword [r8 + HOBJ_FLAGS], OBJF_MAP | OBJF_SET
    jz .ghp_ab
    push r8
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_size]
    mov ecx, 4
    call str_eq
    pop r8
    test eax, eax
    jz .ghp_ab
    mov eax, [r8 + HOBJ_EXTRA]  ; keys/items arr_id
    shl rax, 5
    mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop
.ghp_ab:
    test dword [r8 + HOBJ_FLAGS], OBJF_ARRAYBUF
    jz .ghp_norm
    push r8
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_byteLength]
    mov ecx, 10
    call str_eq
    pop r8
    test eax, eax
    jz .ghp_norm
    mov rax, [r8 + HOBJ_EXTRA2]
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop
.ghp_norm:
    mov rdi, rbx
    mov esi, r15d
    mov rdx, r13
    mov rcx, r14
    mov r8, r12
    call vm_hobj_get
    jmp .loop

.get_arr_prop:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_length]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .loop
    mov eax, [rsp + PF_OBJ + VAL_DATA]
    cmp eax, VM_MAX_ARRS
    jae .loop
    shl rax, 5
    mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop

.get_bytes_prop:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_byteLength]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .gbp_len
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov rax, [rsp + PF_OBJ + VAL_LEN]
    mov [r12 + VAL_DATA], rax
    jmp .loop
.gbp_len:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_length]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .loop
    mov rax, [rsp + PF_OBJ + VAL_LEN]
    mov ecx, [rsp + PF_OBJ + VAL_EXTRA]
    cmp ecx, 1
    jne .gbp_f64
    shr rax, 2
    jmp .gbp_st
.gbp_f64:
    cmp ecx, 2
    jne .gbp_st
    shr rax, 3
.gbp_st:
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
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

.get_ctx2d_prop:
    mov r15d, [rsp + PF_OBJ + VAL_DATA]
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_CTX2D_PROP
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    jmp .loop

.get_wasm_prop:
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_memory]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .loop
    mov rdi, [rsp + PF_OBJ + VAL_DATA]
    test rdi, rdi
    jz .loop
    lea rsi, [rsp + PF_L1]
    call wasm_get_memory
    test rax, rax
    jz .loop
    mov dword [r12 + VAL_TYPE], JVT_BYTES
    mov [r12 + VAL_DATA], rax
    mov rax, [rsp + PF_L1]
    mov [r12 + VAL_LEN], rax
    jmp .loop

.get_obj_prop:
    mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp rax, OBJ_DOCUMENT
    je .get_doc_prop
    cmp rax, OBJ_STYLE
    je .get_style_prop
    cmp rax, OBJ_MATH
    je .get_math_prop
    cmp rax, OBJ_LOCALSTORAGE
    je .get_ls_prop
    jmp .loop

.get_ls_prop:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_length]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .loop
    call vm_ls_get_length
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop

.get_math_prop:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_PI]
    mov ecx, 2
    call str_eq
    test eax, eax
    jz .loop
    mov dword [r12 + VAL_TYPE], JVT_FLOAT
    mov rax, [rel f64_pi]
    mov [r12 + VAL_DATA], rax
    jmp .loop

.get_doc_prop:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_title]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .gd_body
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
.gd_body:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_body]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .gd_cookie
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    mov r15, [rbx + VM_DOC]
    mov eax, [r15 + DOC_BODY_NODE]
    test eax, eax
    js .loop
    mov dword [r12 + VAL_TYPE], JVT_NODE
    mov [r12 + VAL_DATA], rax
    jmp .loop
.gd_cookie:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_cookie]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .loop
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_DOC_COOKIE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    mov rdi, rbx
    lea rsi, [rsp + PF_P1]
    lea rdx, [rsp + PF_L1]
    call vm_get_cookie_host
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    lea rdx, [rsp + PF_SCRATCH]
    mov ecx, 1023
    call http_cookie_get
    test rax, rax
    js .gd_ck_empty
    mov r15, rax
    mov rdi, rbx
    lea rsi, [rsp + PF_SCRATCH]
    mov rdx, r15
    call vm_arena_strdup
    mov dword [r12 + VAL_TYPE], JVT_STR
    mov [r12 + VAL_DATA], rax
    mov [r12 + VAL_LEN], r15
    jmp .loop
.gd_ck_empty:
    mov dword [r12 + VAL_TYPE], JVT_STR
    lea rax, [rel s_sp]
    mov [r12 + VAL_DATA], rax
    mov qword [r12 + VAL_LEN], 0
    jmp .loop

.get_style_prop:
    mov r15d, [rsp + PF_OBJ + VAL_EXTRA]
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
    lea r8, [rax + rcx]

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
    mov r15d, [rsp + PF_OBJ + VAL_DATA]
    ; el.style
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_style]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .gn_cl
    mov dword [r12 + VAL_TYPE], JVT_OBJ
    mov [r12 + VAL_EXTRA], r15d
    mov qword [r12 + VAL_DATA], OBJ_STYLE
    jmp .loop
.gn_cl:
    ; el.classList
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_classList]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .gn_sr
    mov dword [r12 + VAL_TYPE], JVT_OBJ
    mov [r12 + VAL_EXTRA], r15d
    mov qword [r12 + VAL_DATA], OBJ_CLASSLIST
    jmp .loop
.gn_sr:
    ; el.shadowRoot
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_shadowRoot]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .gn_lval
    mov rdi, rbx
    mov esi, r15d
    call vm_get_shadow_root
    test eax, eax
    js .loop
    mov dword [r12 + VAL_TYPE], JVT_NODE
    mov [r12 + VAL_DATA], rax
    jmp .loop

.gn_lval:
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NODE_PROP
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop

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
    jz .gn_wh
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

.gn_wh:
    ; canvasEl.width / canvasEl.height
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_width]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .gn_h
    mov r8d, 300
    jmp .gn_ai_chk
.gn_h:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_height]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .loop
    mov r8d, 150
.gn_ai_chk:
    push r8
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    mov rdx, r13
    mov rcx, r14
    lea r8, [rsp + 8 + PF_P1]
    lea r9, [rsp + 8 + PF_L1]
    call dom_get_attr
    pop r8
    test eax, eax
    jz .gn_ai_def
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    lea rdx, [rsp + PF_P2]
    call dec_to_i64
    test rax, rax
    jz .gn_ai_def
    mov r8, [rsp + PF_P2]
.gn_ai_def:
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], r8
    jmp .loop

; --- Method Call: obj.method(args...) ---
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
    cmp eax, JVT_STR
    je .mc_str
    cmp eax, JVT_ARR
    je .mc_arr
    cmp eax, JVT_BYTES
    je .mc_bytes
    cmp eax, JVT_CTX2D
    je .mc_ctx2d
    cmp eax, JVT_WASM
    je .mc_wasm
    cmp eax, JVT_HOBJ
    je .mc_hobj
    cmp eax, JVT_WS
    je .mc_ws
    cmp eax, JVT_WEBGL
    je .mc_webgl
    cmp eax, JVT_AUDIOCTX
    je .mc_audioctx
    jmp .loop

.mc_ws:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_ws
    jmp .loop

.mc_webgl:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_webgl
    jmp .loop

.mc_audioctx:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_audioctx
    jmp .loop

.mc_str:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_str
    jmp .loop

.mc_arr:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_arr
    jmp .loop

.mc_ctx2d:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_ctx2d
    jmp .loop

.mc_wasm:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_wasm
    jmp .loop

.mc_hobj:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_hobj_method
    jmp .loop

.mc_bytes:
    ; bytes.subarray(start, end)
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_subarray]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .loop
    mov r8, [rsp + PF_OBJ + VAL_LEN]
    xor r9, r9
    mov r10, r8
    cmp qword [rsp + PF_ARGC], 1
    jb .bs_ok
    push r8
    push r10
    lea rdi, [rsp + 16 + PF_ARGS]
    call val_to_int
    pop r10
    pop r8
    mov r9, rax
    test r9, r9
    jns .bs_a
    xor r9, r9
.bs_a:
    cmp r9, r8
    cmova r9, r8
    cmp qword [rsp + PF_ARGC], 2
    jb .bs_ok
    push r8
    push r9
    lea rdi, [rsp + 16 + PF_ARGS + VAL_SIZE]
    call val_to_int
    pop r9
    pop r8
    mov r10, rax
    test r10, r10
    jns .bs_b
    xor r10, r10
.bs_b:
    cmp r10, r8
    cmova r10, r8
.bs_ok:
    sub r10, r9
    jns .bs_l
    xor r10, r10
.bs_l:
    mov dword [r12 + VAL_TYPE], JVT_BYTES
    mov rax, [rsp + PF_OBJ + VAL_DATA]
    add rax, r9
    mov [r12 + VAL_DATA], rax
    mov [r12 + VAL_LEN], r10
    jmp .loop

.mc_obj:
    mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp rax, OBJ_CONSOLE
    je .mc_console
    cmp rax, OBJ_DOCUMENT
    je .mc_document
    cmp rax, OBJ_WINDOW
    je .mc_window
    cmp rax, OBJ_MATH
    je .mc_math
    cmp rax, OBJ_JSON
    je .mc_json
    cmp rax, OBJ_WASM_NS
    je .mc_wasm_ns
    cmp rax, OBJ_CLASSLIST
    je .mc_classlist
    cmp rax, OBJ_LOCALSTORAGE
    je .mc_localstorage
    cmp rax, OBJ_PROMISE_CTOR
    je .mc_promise_ns
    cmp rax, OBJ_OBJECT_NS
    je .mc_object_ns
    cmp rax, OBJ_ARRAY_NS
    je .mc_array_ns
    jmp .loop

.mc_promise_ns:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_promise_ns
    jmp .loop

.mc_object_ns:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_object_ns
    jmp .loop

.mc_array_ns:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_array_ns
    jmp .loop

.mc_localstorage:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_localstorage
    jmp .loop

.mc_math:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_math
    jmp .loop

.mc_classlist:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_classlist
    jmp .loop

.mc_json:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_parse]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .mc_jstr
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str
    mov rdi, rbx
    mov rsi, [rsp + PF_P1]
    mov rdx, [rsp + PF_L1]
    mov rcx, r12
    call json_parse_str
    jmp .loop
.mc_jstr:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_stringify]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .loop
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    mov rdx, r12
    call json_stringify_val
    jmp .loop

.mc_wasm_ns:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_instantiate]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .loop
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_wasm_inst
    jmp .loop

.mc_console:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_log]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .loop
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

.mc_window:
    ; window.addEventListener("keydown"|"keyup", fn)
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_addEventListener]
    mov ecx, 16
    call str_eq
    test eax, eax
    jz .loop
.reg_key_lst:
    cmp qword [rsp + PF_ARGC], 2
    jb .loop
    cmp dword [rsp + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FN
    jne .loop
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    lea rdx, [rel s_keydown]
    mov ecx, 7
    call str_eq_ci
    mov r15d, 1
    test eax, eax
    jnz .rkl_add
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    lea rdx, [rel s_keyup]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jz .loop
    mov r15d, 2
.rkl_add:
    mov eax, [rbx + VM_KEY_LST_CNT]
    cmp eax, VM_MAX_KEY_LSTS
    jae .loop
    inc dword [rbx + VM_KEY_LST_CNT]
    lea rcx, [rbx + VM_KEY_LSTS_OFF + rax * 8]
    mov [rcx + KLST_TYPE], r15d
    mov edx, [rsp + PF_ARGS + VAL_SIZE + VAL_DATA]
    mov [rcx + KLST_FN_IDX], edx
    jmp .loop

.mc_document:
    ; document.addEventListener("keydown"|"keyup", fn)
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_addEventListener]
    mov ecx, 16
    call str_eq
    test eax, eax
    jnz .reg_key_lst

    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str

    ; document.getElementById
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
    jz .mc_qsel_all
    mov rdi, [rbx + VM_DOC]
    mov rsi, [rsp + PF_P1]
    mov rdx, [rsp + PF_L1]
    call dom_query_selector
    test rax, rax
    js .loop
    mov dword [r12 + VAL_TYPE], JVT_NODE
    mov [r12 + VAL_DATA], rax
    jmp .loop

.mc_qsel_all:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_querySelectorAll]
    mov ecx, 16
    call str_eq
    test eax, eax
    jz .mc_create_el
    mov rdi, [rbx + VM_DOC]
    mov rsi, [rsp + PF_P1]
    mov rdx, [rsp + PF_L1]
    lea rcx, [rsp + PF_SCRATCH]
    mov r8d, 256
    call dom_query_selector_all
    mov r15, rax                ; match count
    mov rdi, rbx
    mov esi, r15d
    call vm_harr_new
    test eax, eax
    js .loop
    mov r14d, eax               ; arr_id
    mov dword [r12 + VAL_TYPE], JVT_ARR
    mov [r12 + VAL_DATA], rax
    xor ecx, ecx
.qsa_l:
    cmp rcx, r15
    jae .loop
    push rcx
    mov eax, [rsp + 8 + PF_SCRATCH + rcx * 4]
    sub rsp, 32
    mov dword [rsp + VAL_TYPE], JVT_NODE
    mov [rsp + VAL_DATA], rax
    mov qword [rsp + VAL_LEN], 0
    mov rdi, rbx
    mov esi, r14d
    mov rdx, rsp
    call vm_harr_push
    add rsp, 32
    pop rcx
    inc rcx
    jmp .qsa_l

.mc_create_el:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_createElement]
    mov ecx, 13
    call str_eq
    test eax, eax
    jz .loop
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    call dom_tag_from_name
    mov edx, eax
    mov rdi, [rbx + VM_DOC]
    mov esi, NODE_ELEMENT
    call dom_create_node
    test rax, rax
    js .loop
    mov dword [r12 + VAL_TYPE], JVT_NODE
    mov [r12 + VAL_DATA], rax
    jmp .loop

.mc_node:
    mov r15d, [rsp + PF_OBJ + VAL_DATA]
    ; appendChild(child)
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_appendChild]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .mc_remchild
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_NODE
    jne .loop
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    mov edx, [rsp + PF_ARGS + VAL_DATA]
    call dom_append_child
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_childList]
    mov ecx, 9
    call vm_notify_mutation
    mov rdi, r12
    lea rsi, [rsp + PF_ARGS]
    call val_copy
    jmp .loop

.mc_remchild:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_removeChild]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .mc_getctx
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_NODE
    jne .loop
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    mov edx, [rsp + PF_ARGS + VAL_DATA]
    call dom_remove_child
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_childList]
    mov ecx, 9
    call vm_notify_mutation
    mov rdi, r12
    lea rsi, [rsp + PF_ARGS]
    call val_copy
    jmp .loop

.mc_getctx:
    ; canvasEl.getContext("2d" | "webgl" | "experimental-webgl")
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_getContext]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .mc_setattr
    ; Check if arg0 requests WebGL
    xor r14d, r14d              ; r14d = is_webgl (0=2d, 1=webgl)
    cmp qword [rsp + PF_ARGC], 1
    jb .gc_find
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    lea rdx, [rel s_webgl]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .gc_is_gl
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    lea rdx, [rel s_exp_webgl]
    mov ecx, 18
    call str_eq_ci
    test eax, eax
    jz .gc_find
.gc_is_gl:
    mov r14d, 1
.gc_find:
    mov edi, r15d
    call canvas_find_by_node
    test rax, rax
    jns .gc_have
    ; Parse width & height attrs (default 300x150)
    mov qword [rsp + PF_P2], 300
    mov qword [rsp + PF_L2], 150
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    lea rdx, [rel s_width]
    mov ecx, 5
    lea r8, [rsp + PF_P1]
    lea r9, [rsp + PF_L1]
    call dom_get_attr
    test eax, eax
    jz .gc_h
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    lea rdx, [rsp + PF_P2]
    call dec_to_i64
.gc_h:
    mov rdi, [rbx + VM_DOC]
    mov esi, r15d
    lea rdx, [rel s_height]
    mov ecx, 6
    lea r8, [rsp + PF_P1]
    lea r9, [rsp + PF_L1]
    call dom_get_attr
    test eax, eax
    jz .gc_mk
    mov rdi, [rsp + PF_P1]
    mov rsi, [rsp + PF_L1]
    lea rdx, [rsp + PF_L2]
    call dec_to_i64
.gc_mk:
    mov rsi, [rsp + PF_P2]
    cmp rsi, 1
    jge .gc_w1
    mov esi, 300
.gc_w1:
    cmp rsi, 2048
    jbe .gc_w2
    mov esi, 2048
.gc_w2:
    mov rdx, [rsp + PF_L2]
    cmp rdx, 1
    jge .gc_h1
    mov edx, 150
.gc_h1:
    cmp rdx, 2048
    jbe .gc_h2
    mov edx, 2048
.gc_h2:
    mov edi, r15d
    call canvas_create
    test rax, rax
    js .loop
.gc_have:
    test r14d, r14d
    jnz .gc_ret_webgl
    mov dword [r12 + VAL_TYPE], JVT_CTX2D
    mov [r12 + VAL_DATA], rax
    jmp .loop
.gc_ret_webgl:
    mov r15, rax                ; canvas_idx
    mov rdi, r15
    xor esi, esi
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call canvas_get_info
    mov edi, r15d
    mov esi, [rsp + PF_P1]
    mov edx, [rsp + PF_L1]
    call webgl_init_canvas
    lea rcx, [rel g_webgl_clear_col]
    mov dword [rcx + r15 * 4], 0xFF000000
    mov dword [r12 + VAL_TYPE], JVT_WEBGL
    mov [r12 + VAL_DATA], r15
    jmp .loop

.mc_setattr:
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
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_attributes]
    mov ecx, 10
    call vm_notify_mutation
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
    jz .mc_node_p5
    cmp qword [rsp + PF_ARGC], 2
    jb .loop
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
    mov r8, [rbx + VM_DOC]
    mov rax, [r8 + DOC_NODES_PTR]
    movsxd rcx, r15d
    shl rcx, 7
    or dword [rax + rcx + NODE_FLAGS], NFLAG_HAS_CLICK
    mov [rax + rcx + NODE_JS_CLICK_FN], edx
    jmp .loop

.mc_node_p5:
    ; el.attachShadow({mode:"open"}) & el.querySelector(sel)
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_attachShadow]
    mov ecx, 12
    call str_eq
    test eax, eax
    jz .mc_node_qs
    mov rdi, rbx
    mov esi, r15d
    mov rdx, r12
    call vm_attach_shadow
    jmp .loop
.mc_node_qs:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_querySelector]
    mov ecx, 13
    call str_eq
    test eax, eax
    jz .loop
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    mov rdi, rbx
    lea rsi, [rsp + PF_ARGS]
    lea rdx, [rsp + PF_P1]
    lea rcx, [rsp + PF_L1]
    call val_to_str
    mov rdi, [rbx + VM_DOC]
    mov rsi, [rsp + PF_P1]
    mov rdx, [rsp + PF_L1]
    call dom_query_selector
    test rax, rax
    js .loop
    mov dword [r12 + VAL_TYPE], JVT_NODE
    mov [r12 + VAL_DATA], rax
    jmp .loop

; --- Direct Call: fn(args...) ---
.do_call:
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov eax, [rbx + VM_IN_NEW]
    mov [rsp + PF_IS_NEW], eax
    mov dword [rbx + VM_IN_NEW], 0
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

    cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    jne .chk_user_fn
    mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp rax, OBJ_FETCH_FN
    je .call_fetch
    cmp rax, OBJ_SETTIMEOUT_FN
    je .call_setto
    cmp rax, OBJ_RAF_FN
    je .call_raf
    cmp rax, OBJ_PARSEINT_FN
    je .call_pint
    cmp rax, OBJ_PARSEFLOAT_FN
    je .call_pflt
    cmp rax, OBJ_UINT8ARRAY_CTOR
    je .call_u8
    cmp rax, OBJ_JIT_BENCH
    je .call_jit_bench
    cmp rax, OBJ_WEBSOCKET_CTOR
    je .call_ws_ctor
    cmp rax, OBJ_AUDIOCTX_CTOR
    je .call_audioctx_ctor
    cmp rax, OBJ_OFFLINEAUDIO_CT
    je .call_offlineaudio_ctor
    cmp rax, OBJ_PROMISE_CTOR
    jb .loop
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_p5_ctor
    jmp .loop

.call_ws_ctor:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_ws_ctor
    jmp .loop

.call_audioctx_ctor:
    mov dword [r12 + VAL_TYPE], JVT_AUDIOCTX
    mov qword [r12 + VAL_DATA], 44100
    jmp .loop

.call_offlineaudio_ctor:
    mov eax, 44100
    cmp qword [rsp + PF_ARGC], 3
    jb .oac_set
    lea rdi, [rsp + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    cmp rax, 8000
    jl .oac_def
    cmp rax, 192000
    jle .oac_set
.oac_def:
    mov eax, 44100
.oac_set:
    mov dword [r12 + VAL_TYPE], JVT_AUDIOCTX
    mov [r12 + VAL_DATA], rax
    jmp .loop

.call_fetch:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_exec_fetch
    jmp .loop

.call_setto:
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_FN
    jne .loop
    xor r13, r13                ; delay_ms = 0
    cmp qword [rsp + PF_ARGC], 2
    jb .st_reg
    lea rdi, [rsp + PF_ARGS + VAL_SIZE]
    call val_to_int
    test rax, rax
    js .st_reg
    mov r13, rax
.st_reg:
    call sys_now_us
    xor edx, edx
    mov ecx, 1000
    div rcx
    add r13, rax                ; due_ms
    xor ecx, ecx
.st_find:
    cmp ecx, VM_MAX_TIMERS
    jae .loop
    mov rax, rcx
    shl rax, 4
    cmp dword [rbx + VM_TIMERS_OFF + rax + TMR_ACTIVE], 0
    je .st_claim
    inc ecx
    jmp .st_find
.st_claim:
    mov dword [rbx + VM_TIMERS_OFF + rax + TMR_ACTIVE], 1
    mov edx, [rsp + PF_ARGS + VAL_DATA]
    mov [rbx + VM_TIMERS_OFF + rax + TMR_FN_IDX], edx
    mov [rbx + VM_TIMERS_OFF + rax + TMR_DUE_MS], r13
    inc ecx
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rcx
    jmp .loop

.call_raf:
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_FN
    jne .loop
    mov eax, [rsp + PF_ARGS + VAL_DATA]
    mov [rbx + VM_RAF_FN], eax
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov qword [r12 + VAL_DATA], 1
    jmp .loop

.call_pint:
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    lea rdi, [rsp + PF_ARGS]
    call val_to_int
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop

.call_pflt:
    cmp qword [rsp + PF_ARGC], 1
    jb .loop
    lea rdi, [rsp + PF_ARGS]
    call val_to_f64
    mov dword [r12 + VAL_TYPE], JVT_FLOAT
    movsd [r12 + VAL_DATA], xmm0
    jmp .loop

.call_u8:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    xor ecx, ecx                ; kind 0 = Uint8Array
    call vm_exec_typed_ctor
    jmp .loop

.call_jit_bench:
    lea rdi, [rsp + PF_P1]
    lea rsi, [rsp + PF_L1]
    lea rdx, [rsp + PF_P2]
    lea rcx, [rsp + PF_L2]
    call js_jit_bench
    mov dword [rbx + VM_JIT_USED], 1
    mov dword [rel g_js_jit_used], 1
    lea r13, [rsp + PF_SCRATCH]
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
    cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_HOBJ
    je .chk_class_call
    cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_FN
    jne .loop
    cmp dword [rsp + PF_IS_NEW], 0
    jne .call_fn_new
    mov rdi, rbx
    mov esi, [rsp + PF_OBJ + VAL_DATA]
    lea rdx, [rsp + PF_ARGS]
    mov ecx, [rsp + PF_ARGC]
    mov r8, r12
    call js_call_fn
    jmp .loop
.call_fn_new:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_instantiate_fn
    jmp .loop
.chk_class_call:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r12
    call vm_instantiate_class
    jmp .loop

.parse_arg_list:
    mov rdi, rbx
    call js_lex_next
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
    call js_lex_next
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
; Unary Expressions: !, -, +, ~, ++, --, typeof
; ============================================================================
js_parse_unary:
    push rbx
    push r12
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi

    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_BANG
    je .u_bang
    cmp eax, TOK_MINUS
    je .u_minus
    cmp eax, TOK_PLUS
    je .u_plus
    cmp eax, TOK_BITNOT
    je .u_bnot
    cmp eax, TOK_PLUSPLUS
    je .u_inc
    cmp eax, TOK_MINUSMINUS
    je .u_dec
    cmp eax, KW_TYPEOF
    je .u_typeof
    cmp eax, KW_AWAIT
    je .u_await

    mov rdi, rbx
    mov rsi, r12
    call js_parse_postfix
    jmp .done

.u_await:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_unary
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .done
    mov rdi, rbx
    mov rsi, r12
    call vm_await_val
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
    cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    je .um_flt
    mov rdi, r12
    call val_to_int
    neg rax
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .done
.um_flt:
    movsd xmm0, [r12 + VAL_DATA]
    xorpd xmm0, [rel f64_sign_mask]
    movsd [r12 + VAL_DATA], xmm0
    jmp .done

.u_plus:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_unary
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    je .done
    mov rdi, r12
    call val_to_int
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .done

.u_bnot:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, r12
    call js_parse_unary
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov rdi, r12
    call val_to_int
    not rax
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
    cmp eax, JVT_FLOAT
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
; Multiplicative: *, /, % (int fast-path + automatic SSE2 float promotion)
; ============================================================================
js_parse_mul:
    push rbx
    push r12
    push r13
    sub rsp, 48                 ; [rsp..23]=rhs, [rsp+24]=f1, [rsp+32]=f2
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

    cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    je .flt_op
    cmp dword [rsp + VAL_TYPE], JVT_FLOAT
    je .flt_op

    ; Integer fast path
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 8]
    call val_to_int
    mov rcx, rax
    pop rax
    cmp r13d, TOK_STAR
    je .do_mul
    test rcx, rcx
    jz .div0
    mov r8, rax
    cqo
    idiv rcx
    cmp r13d, TOK_SLASH
    je .chk_exact_div
    mov rax, rdx                ; modulo
    jmp .store_int
.chk_exact_div:
    test rdx, rdx
    jz .store_int
    ; Non-exact integer division -> promote to IEEE-754 double!
    cvtsi2sd xmm0, r8
    cvtsi2sd xmm1, rcx
    divsd xmm0, xmm1
    mov dword [r12 + VAL_TYPE], JVT_FLOAT
    movsd [r12 + VAL_DATA], xmm0
    jmp .loop
.div0:
    xor eax, eax
    jmp .store_int
.do_mul:
    imul rax, rcx
.store_int:
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop

.flt_op:
    mov rdi, r12
    call val_to_f64
    movsd [rsp + 24], xmm0
    mov rdi, rsp
    call val_to_f64
    movsd xmm1, xmm0
    movsd xmm0, [rsp + 24]
    cmp r13d, TOK_STAR
    je .fmul
    cmp r13d, TOK_SLASH
    je .fdiv
    ; Float modulo: a - trunc(a/b)*b
    xorpd xmm2, xmm2
    ucomisd xmm1, xmm2
    je .fzero
    movsd xmm2, xmm0
    divsd xmm2, xmm1
    cvttsd2si rax, xmm2
    cvtsi2sd xmm2, rax
    mulsd xmm2, xmm1
    subsd xmm0, xmm2
    jmp .store_flt
.fzero:
    xorpd xmm0, xmm0
    jmp .store_flt
.fmul:
    mulsd xmm0, xmm1
    jmp .store_flt
.fdiv:
    divsd xmm0, xmm1
.store_flt:
    mov dword [r12 + VAL_TYPE], JVT_FLOAT
    movsd [r12 + VAL_DATA], xmm0
    jmp .loop
.done:
    add rsp, 48
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Additive: + (string concat OR float/int add), - (float/int sub)
; ============================================================================
js_parse_add:
    push rbx
    push r12
    push r13
    sub rsp, 64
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
    cmp dword [r12 + VAL_TYPE], JVT_STR
    je .do_concat
    cmp dword [rsp + VAL_TYPE], JVT_STR
    je .do_concat
    cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    je .flt_addsub
    cmp dword [rsp + VAL_TYPE], JVT_FLOAT
    je .flt_addsub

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
    cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    je .flt_addsub
    cmp dword [rsp + VAL_TYPE], JVT_FLOAT
    je .flt_addsub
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

.flt_addsub:
    mov rdi, r12
    call val_to_f64
    movsd [rsp + 24], xmm0
    mov rdi, rsp
    call val_to_f64
    movsd xmm1, xmm0
    movsd xmm0, [rsp + 24]
    cmp r13d, TOK_MINUS
    je .fsub
    addsd xmm0, xmm1
    jmp .fst
.fsub:
    subsd xmm0, xmm1
.fst:
    mov dword [r12 + VAL_TYPE], JVT_FLOAT
    movsd [r12 + VAL_DATA], xmm0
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
; Bitwise Shifts: <<, >>, >>>
; ============================================================================
js_parse_shift:
    push rbx
    push r12
    push r13
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_add
.loop:
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_SHL
    je .op
    cmp eax, TOK_SAR
    je .op
    cmp eax, TOK_SHR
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
    cmp r13d, TOK_SHL
    je .s_shl
    cmp r13d, TOK_SAR
    je .s_sar
    shr eax, cl                 ; unsigned 32-bit >>> (zero-extends to rax)
    jmp .s_st
.s_shl:
    shl rax, cl
    jmp .s_st
.s_sar:
    sar rax, cl
.s_st:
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
; Relational: <, <=, >, >= (float-aware)
; ============================================================================
js_parse_rel:
    push rbx
    push r12
    push r13
    sub rsp, 48
    mov rbx, rdi
    mov r12, rsi
    call js_parse_shift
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
    call js_parse_shift
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop

    cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    je .flt_rel
    cmp dword [rsp + VAL_TYPE], JVT_FLOAT
    je .flt_rel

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
    jmp .set_b

.flt_rel:
    mov rdi, r12
    call val_to_f64
    movsd [rsp + 24], xmm0
    mov rdi, rsp
    call val_to_f64
    movsd xmm1, xmm0
    movsd xmm0, [rsp + 24]
    ucomisd xmm0, xmm1
    jp .f_false
    cmp r13d, TOK_LT
    je .f_lt
    cmp r13d, TOK_LE
    je .f_le
    cmp r13d, TOK_GT
    je .f_gt
    setae al
    jmp .set_b
.f_lt:
    setb al
    jmp .set_b
.f_le:
    setbe al
    jmp .set_b
.f_gt:
    seta al
    jmp .set_b
.f_false:
    xor eax, eax
.set_b:
    movzx eax, al
    mov dword [r12 + VAL_TYPE], JVT_BOOL
    mov [r12 + VAL_DATA], rax
    jmp .loop
.done:
    add rsp, 48
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Equality: ==, ===, !=, !== (float-aware)
; ============================================================================
js_parse_eq:
    push rbx
    push r12
    push r13
    sub rsp, 48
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
    cmp eax, JVT_HOBJ
    je .cmp_raw
    cmp eax, JVT_ARR
    je .cmp_raw
    cmp eax, JVT_FLOAT
    je .cmp_flt
    cmp ecx, JVT_FLOAT
    je .cmp_flt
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
.cmp_flt:
    mov rdi, r12
    call val_to_f64
    movsd [rsp + 24], xmm0
    mov rdi, rsp
    call val_to_f64
    ucomisd xmm0, [rsp + 24]
    jp .not_eq
    sete al
    movzx eax, al
    jmp .got_eq
.both_null:
    cmp ecx, JVT_NULL
    sete al
    movzx eax, al
    jmp .got_eq
.cmp_raw:
    cmp eax, ecx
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
    add rsp, 48
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Bitwise &, ^, |
; ============================================================================
js_parse_bitand:
    push rbx
    push r12
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_eq
.loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_BITAND
    jne .done
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_eq
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 8]
    call val_to_int
    pop rcx
    and rax, rcx
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop
.done:
    add rsp, 32
    pop r12
    pop rbx
    ret

js_parse_bitxor:
    push rbx
    push r12
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_bitand
.loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_BITXOR
    jne .done
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_bitand
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 8]
    call val_to_int
    pop rcx
    xor rax, rcx
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop
.done:
    add rsp, 32
    pop r12
    pop rbx
    ret

js_parse_bitor:
    push rbx
    push r12
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_bitxor
.loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_BITOR
    jne .done
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_bitxor
    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    cmp dword [rbx + VM_SKIPPING], 0
    jne .loop
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 8]
    call val_to_int
    pop rcx
    or rax, rcx
    mov dword [r12 + VAL_TYPE], JVT_INT
    mov [r12 + VAL_DATA], rax
    jmp .loop
.done:
    add rsp, 32
    pop r12
    pop rbx
    ret

; ============================================================================
; Logical &&, ||, Ternary ? :, Assignment =, +=, -=, *=, /=
; ============================================================================
js_parse_and:
    push rbx
    push r12
    push r13
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    call js_parse_bitor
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
    call js_parse_bitor
    mov [rbx + VM_SKIPPING], r13d
    jmp .loop
.eval_rhs:
    mov rdi, rbx
    mov rsi, r12
    call js_parse_bitor
    jmp .loop
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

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
    test eax, eax
    jnz .t_true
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

js_parse_assign:
    push rbx
    push r12
    push r13
    sub rsp, 88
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
    ; Float check for -=, *=, /=
    cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    je .c_flt
    cmp dword [rsp + 24 + VAL_TYPE], JVT_FLOAT
    je .c_flt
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
    mov r8, rax
    cqo
    idiv rcx
    test rdx, rdx
    jz .c_store_int
    cvtsi2sd xmm0, r8
    cvtsi2sd xmm1, rcx
    divsd xmm0, xmm1
    mov dword [r12 + VAL_TYPE], JVT_FLOAT
    movsd [r12 + VAL_DATA], xmm0
    jmp .do_store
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
    cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    je .c_flt
    cmp dword [rsp + 24 + VAL_TYPE], JVT_FLOAT
    je .c_flt
    mov rdi, r12
    call val_to_int
    push rax
    lea rdi, [rsp + 24 + 8]
    call val_to_int
    pop rcx
    add rax, rcx
    jmp .c_store_int

.c_flt:
    mov rdi, r12
    call val_to_f64
    movsd [rsp + 48], xmm0
    lea rdi, [rsp + 24]
    call val_to_f64
    movsd xmm1, xmm0
    movsd xmm0, [rsp + 48]
    cmp r13d, TOK_PLUSEQ
    je .cf_add
    cmp r13d, TOK_MINUSEQ
    je .cf_sub
    cmp r13d, TOK_STAREQ
    je .cf_mul
    divsd xmm0, xmm1
    jmp .cf_st
.cf_add: addsd xmm0, xmm1
         jmp .cf_st
.cf_sub: subsd xmm0, xmm1
         jmp .cf_st
.cf_mul: mulsd xmm0, xmm1
.cf_st:
    mov dword [r12 + VAL_TYPE], JVT_FLOAT
    movsd [r12 + VAL_DATA], xmm0
    jmp .do_store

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

js_parse_expr:
    jmp js_parse_assign

; ============================================================================
; Statement Parser: js_parse_stmt(rdi=vm)
; Supports lexical block scoping, try/catch/finally, throw, break, continue!
; ============================================================================
js_parse_stmt:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..23]=val, [rsp+24..111]=loop/try saved state
    sub rsp, 128
    mov rbx, rdi

    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_RETURNING], 0
    jne .done
    cmp dword [rbx + VM_BREAK_FLAG], 0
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
    cmp eax, KW_CLASS
    je .s_class
    cmp eax, KW_ASYNC
    je .s_async
    cmp eax, KW_RETURN
    je .s_return
    cmp eax, KW_TRY
    je .s_try
    cmp eax, KW_THROW
    je .s_throw
    cmp eax, KW_BREAK
    je .s_break
    cmp eax, KW_CONTINUE
    je .s_continue
    cmp eax, KW_UNSUP
    je .s_unsup
    cmp eax, TOK_BAD
    je .s_unsup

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
    mov r12d, [rbx + VM_VAR_COUNT]
    mov r13d, [rbx + VM_SCOPE_DEPTH]
    cmp dword [rbx + VM_SKIPPING], 0
    jne .blk_loop
    inc dword [rbx + VM_SCOPE_DEPTH]
.blk_loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .blk_unwind
    cmp dword [rbx + VM_RETURNING], 0
    jne .blk_unwind
    cmp dword [rbx + VM_BREAK_FLAG], 0
    jne .blk_unwind
    cmp dword [rbx + VM_TOK_KIND], TOK_RBRACE
    je .blk_end
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .s_unexp
    mov rdi, rbx
    call js_parse_stmt
    jmp .blk_loop
.blk_end:
    mov rdi, rbx
    call js_lex_next
.blk_unwind:
    cmp dword [rbx + VM_SKIPPING], 0
    jne .done
    mov [rbx + VM_VAR_COUNT], r12d
    mov [rbx + VM_SCOPE_DEPTH], r13d
    jmp .done

.s_var:
    mov rdi, rbx
    call js_lex_next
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
    call js_lex_next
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
    call js_lex_next
    mov r12d, [rbx + VM_SKIPPING]
    cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    jne .s_unexp
    mov r13, [rbx + VM_POS]
    test r12d, r12d
    jnz .while_skip_once

.while_loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_RETURNING], 0
    jne .done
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
    ; Save body start pos so break/continue can skip cleanly
    mov rax, [rbx + VM_POS]
    mov [rsp + 64], rax
    mov eax, [rbx + VM_TOK_KIND]
    mov [rsp + 72], eax
    mov rdi, rbx
    call js_parse_stmt
    mov eax, [rbx + VM_BREAK_FLAG]
    test eax, eax
    jz .while_loop
    mov dword [rbx + VM_BREAK_FLAG], 0
    cmp eax, 2                  ; continue -> next iteration
    je .while_loop
    ; break -> re-seek body start and skip body once
    mov rax, [rsp + 64]
    mov [rbx + VM_POS], rax
    mov eax, [rsp + 72]
    mov [rbx + VM_TOK_KIND], eax
    jmp .while_exit

.while_exit:
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    call js_parse_stmt
    mov [rbx + VM_SKIPPING], r12d
    jmp .done

.while_skip_once:
    mov rdi, rbx
    call js_lex_next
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
    call js_lex_next
    mov rdi, rbx
    mov esi, TOK_LPAREN
    call js_expect
    test eax, eax
    jz .done

    mov r12d, [rbx + VM_SKIPPING]
    mov eax, [rbx + VM_VAR_COUNT]
    mov [rsp + 80], eax
    mov eax, [rbx + VM_SCOPE_DEPTH]
    mov [rsp + 84], eax
    test r12d, r12d
    jnz .for_init_chk
    inc dword [rbx + VM_SCOPE_DEPTH]
.for_init_chk:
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
    jz .for_pop_scope
    jmp .for_after_init
.for_init_var:
    mov rdi, rbx
    call js_parse_stmt
    jmp .for_after_init
.for_init_semi:
    mov rdi, rbx
    call js_lex_next

.for_after_init:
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
    jne .for_pop_scope
    cmp dword [rbx + VM_RETURNING], 0
    jne .for_pop_scope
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

    mov r14d, 1
    cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    je .for_cond_semi
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
    cmp dword [rbx + VM_ERROR], 0
    jne .for_pop_scope
    mov rdi, rsp
    call val_is_truthy
    mov r14d, eax
.for_cond_semi:
    cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    jne .s_unexp
    mov r13, [rbx + VM_POS]
    mov rdi, rbx
    call js_lex_next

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
    jz .for_pop_scope

    test r14d, r14d
    jz .for_exit
    ; Save body start in case of break
    mov rax, [rbx + VM_POS]
    mov [rsp + 64], rax
    mov eax, [rbx + VM_TOK_KIND]
    mov [rsp + 72], eax
    mov rdi, rbx
    call js_parse_stmt
    cmp dword [rbx + VM_ERROR], 0
    jne .for_pop_scope
    cmp dword [rbx + VM_RETURNING], 0
    jne .for_pop_scope
    mov eax, [rbx + VM_BREAK_FLAG]
    test eax, eax
    jz .for_step
    mov dword [rbx + VM_BREAK_FLAG], 0
    cmp eax, 2                  ; continue -> run step
    je .for_step
    ; break -> re-seek body start and skip body
    mov rax, [rsp + 64]
    mov [rbx + VM_POS], rax
    mov eax, [rsp + 72]
    mov [rbx + VM_TOK_KIND], eax
    jmp .for_exit

.for_step:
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
.for_pop_scope:
    test r12d, r12d
    jnz .done
    mov eax, [rsp + 80]
    mov [rbx + VM_VAR_COUNT], eax
    mov eax, [rsp + 84]
    mov [rbx + VM_SCOPE_DEPTH], eax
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

; --- try { ... } catch (e) { ... } [finally { ... }] ---
.s_try:
    mov rdi, rbx
    call js_lex_next            ; consume 'try'
    cmp dword [rbx + VM_TOK_KIND], TOK_LBRACE
    jne .s_unexp
    ; Scan matching '}' BEFORE executing try block so mid-block errors jump right to catch!
    mov rdi, rbx
    call vm_scan_brace
    test rax, rax
    js .s_unexp
    inc rax
    mov [rsp + 24], rax         ; pos right after try's '}'
    mov r12d, [rbx + VM_SKIPPING]
    mov eax, [rbx + VM_VAR_COUNT]
    mov [rsp + 32], eax
    mov eax, [rbx + VM_SCOPE_DEPTH]
    mov [rsp + 36], eax

    ; Execute try block
    mov rdi, rbx
    call js_parse_stmt

    ; Check if exception occurred inside try block
    xor r14d, r14d              ; caught = 0
    test r12d, r12d
    jnz .try_chk_catch
    mov eax, [rbx + VM_ERROR]
    test eax, eax
    jz .try_chk_catch
    mov r14d, 1                 ; caught = 1
    cmp eax, 2
    je .try_got_tval
    ; Runtime/parse error (VM_ERROR == 1): build JVT_STR from VM_ERR_MSG
    mov rdi, rbx
    lea rsi, [rbx + VM_ERR_MSG]
    mov edx, [rbx + VM_ERR_LEN]
    call vm_arena_strdup
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov eax, [rbx + VM_ERR_LEN]
    mov [rsp + VAL_LEN], rax
    jmp .try_clear_err
.try_got_tval:
    mov rdi, rsp
    lea rsi, [rbx + VM_THROW_VAL]
    call val_copy
.try_clear_err:
    mov dword [rbx + VM_ERROR], 0
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_BREAK_FLAG], 0
    mov eax, [rsp + 32]
    mov [rbx + VM_VAR_COUNT], eax
    mov eax, [rsp + 36]
    mov [rbx + VM_SCOPE_DEPTH], eax
    mov rax, [rsp + 24]
    mov [rbx + VM_POS], rax
    mov rdi, rbx
    call js_lex_next

.try_chk_catch:
    cmp dword [rbx + VM_TOK_KIND], KW_CATCH
    jne .try_chk_finally
    mov rdi, rbx
    call js_lex_next            ; consume 'catch'
    mov qword [rsp + 40], 0     ; err var name ptr
    mov qword [rsp + 48], 0     ; err var name len
    cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    jne .catch_body
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    jne .s_unexp
    mov rax, [rbx + VM_TOK_PTR]
    mov [rsp + 40], rax
    mov rax, [rbx + VM_TOK_LEN]
    mov [rsp + 48], rax
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov esi, TOK_RPAREN
    call js_expect
    test eax, eax
    jz .done
.catch_body:
    test r14d, r14d
    jz .skip_catch
    ; Execute catch block with err var bound in its own lexical scope
    mov r13d, [rbx + VM_VAR_COUNT]
    mov r15d, [rbx + VM_SCOPE_DEPTH]
    inc dword [rbx + VM_SCOPE_DEPTH]
    cmp qword [rsp + 48], 0
    je .run_catch
    mov rdi, rbx
    mov rsi, [rsp + 40]
    mov rdx, [rsp + 48]
    mov rcx, rsp
    call vm_decl_var
.run_catch:
    mov rdi, rbx
    call js_parse_stmt
    mov [rbx + VM_VAR_COUNT], r13d
    mov [rbx + VM_SCOPE_DEPTH], r15d
    xor r14d, r14d              ; handled by catch
    jmp .try_chk_finally
.skip_catch:
    mov dword [rbx + VM_SKIPPING], 1
    mov rdi, rbx
    call js_parse_stmt
    mov [rbx + VM_SKIPPING], r12d

.try_chk_finally:
    cmp dword [rbx + VM_TOK_KIND], KW_FINALLY
    jne .try_rethrow
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    call js_parse_stmt
.try_rethrow:
    test r14d, r14d
    jz .done
    ; Uncaught exception (try without catch) -> re-raise
    lea rdi, [rbx + VM_THROW_VAL]
    mov rsi, rsp
    call val_copy
    mov dword [rbx + VM_ERROR], 2
    jmp .done

; --- throw expr; ---
.s_throw:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_expr
    cmp dword [rbx + VM_SKIPPING], 0
    jne .opt_semi
    lea rdi, [rbx + VM_THROW_VAL]
    mov rsi, rsp
    call val_copy
    ; Also populate VM_ERR_MSG in case uncaught!
    mov rdi, rbx
    mov rsi, rsp
    lea rdx, [rsp + 40]
    lea rcx, [rsp + 48]
    call val_to_str
    mov rax, [rsp + 48]
    cmp rax, 63
    jbe .th_l
    mov rax, 63
.th_l:
    mov [rbx + VM_ERR_LEN], eax
    lea rdi, [rbx + VM_ERR_MSG]
    mov rsi, [rsp + 40]
    mov rdx, rax
    push rax
    call mem_copy
    pop rax
    mov byte [rbx + VM_ERR_MSG + rax], 0
    mov dword [rbx + VM_ERROR], 2
    jmp .done

.s_break:
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_SKIPPING], 0
    jne .opt_semi
    mov dword [rbx + VM_BREAK_FLAG], 1
    jmp .opt_semi

.s_continue:
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_SKIPPING], 0
    jne .opt_semi
    mov dword [rbx + VM_BREAK_FLAG], 2
    jmp .opt_semi

.s_func:
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 1
    call js_parse_func_lit
    jmp .done

.s_class:
    mov rdi, rbx
    call js_parse_class_stmt
    jmp .done

.s_async:
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], KW_FUNCTION
    jne .s_unexp
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    mov edx, 1
    call js_parse_func_lit
    cmp dword [rsp + VAL_TYPE], JVT_FN
    jne .done
    mov eax, [rsp + VAL_DATA]
    imul rax, FN_SIZE
    or dword [rbx + VM_FUNCS_OFF + rax + FN_FLAGS], FN_FLAG_ASYNC
    jmp .done

.s_return:
    mov rdi, rbx
    call js_lex_next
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
    add rsp, 128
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
    sub rsp, 48
    mov [rsp], rcx
    mov [rsp + 8], r8
    mov [rsp + 16], r9
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx

    cmp qword [r12 + DOC_JS_VM_PTR], 0
    jne .have_vm
    mov rdi, r12
    call js_vm_init
    test rax, rax
    js .init_err
.have_vm:
    mov rbx, [r12 + DOC_JS_VM_PTR]
    mov rdi, rbx
    call vm_maybe_gc

    mov [rbx + VM_SRC], r13
    mov [rbx + VM_SRC_LEN], r14
    mov qword [rbx + VM_POS], 0
    mov dword [rbx + VM_CAN_REGEX], 1
    mov dword [rbx + VM_STEPS], 0
    mov dword [rbx + VM_ERROR], 0
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_BREAK_FLAG], 0
    mov dword [rbx + VM_CALL_DEPTH], 0
    mov dword [rbx + VM_SCOPE_DEPTH], 0
    mov dword [rbx + VM_SKIPPING], 0
    mov dword [rbx + VM_ERR_LEN], 0
    lea rdi, [rbx + VM_LAST_VAL]
    call val_set_null
    lea rdi, [rbx + VM_RET_VAL]
    call val_set_null

    mov rdi, rbx
    call js_lex_next
.eval_loop:
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .eval_done
    cmp dword [rbx + VM_ERROR], 0
    jne .eval_done
    mov rdi, rbx
    call vm_maybe_gc
    mov rdi, rbx
    call js_parse_stmt
    jmp .eval_loop

.eval_done:
    cmp dword [rbx + VM_ERROR], 0
    jne .eval_err
    mov rdi, rbx
    call vm_drain_microtasks
    cmp dword [rbx + VM_ERROR], 0
    jne .eval_err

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
    dec rdx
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
; ============================================================================
js_run_scripts:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 24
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

    mov rdi, rbx
    mov esi, r13d
    lea rdx, [rel s_src]
    mov ecx, 3
    xor r8d, r8d
    xor r9d, r9d
    call dom_get_attr
    test eax, eax
    jnz .next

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
    cmp edx, 131072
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
    sub rsp, 48
    mov rbx, rdi
    mov r12d, esi
    xor r13d, r13d

    cmp qword [rbx + DOC_JS_VM_PTR], 0
    jne .vm_ready
    mov rdi, rbx
    call js_vm_init
    test rax, rax
    js .done
.vm_ready:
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
    mov rdi, r14
    call vm_drain_microtasks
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

; ============================================================================
; js_has_raf(rdi=doc_ptr) -> rax = 1 if rAF queued or active timer pending
; ============================================================================
js_has_raf:
    test rdi, rdi
    jz .no
    mov rdx, [rdi + DOC_JS_VM_PTR]
    test rdx, rdx
    jz .no
    cmp dword [rdx + VM_RAF_FN], 0
    jge .yes
    xor ecx, ecx
.tl:
    cmp ecx, VM_MAX_TIMERS
    jae .chk_ws_open
    mov rax, rcx
    shl rax, 4
    cmp dword [rdx + VM_TIMERS_OFF + rax + TMR_ACTIVE], 0
    jne .yes
    inc ecx
    jmp .tl
.chk_ws_open:
    mov rdi, rdx
    call vm_ws_has_open
    ret
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; ============================================================================
; js_tick_timers(rdi=doc_ptr, rsi=now_ms) -> rax = 1 if any timer/rAF ran
; ============================================================================
js_tick_timers:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64                 ; [rsp..23]=ts_arg, [rsp+24..47]=dummy_ret
    xor r13d, r13d              ; ran = 0
    test rdi, rdi
    jz .done
    mov rbx, [rdi + DOC_JS_VM_PTR]
    test rbx, rbx
    jz .done
    mov r12, rsi                ; now_ms

    ; Frame-boundary GC so 60 FPS canvas animations never OOM
    mov rdi, rbx
    call vm_maybe_gc

    ; 1. Fire any due setTimeout timers
    xor r14d, r14d
.tmr_l:
    cmp r14d, VM_MAX_TIMERS
    jae .chk_raf
    mov rax, r14
    shl rax, 4
    lea r15, [rbx + VM_TIMERS_OFF + rax]
    cmp dword [r15 + TMR_ACTIVE], 0
    je .tmr_n
    cmp r12, [r15 + TMR_DUE_MS]
    jb .tmr_n
    mov dword [r15 + TMR_ACTIVE], 0
    mov dword [rbx + VM_STEPS], 0
    mov dword [rbx + VM_ERROR], 0
    mov dword [rbx + VM_SKIPPING], 0
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_BREAK_FLAG], 0
    mov rdi, rbx
    mov esi, [r15 + TMR_FN_IDX]
    xor edx, edx
    xor ecx, ecx
    lea r8, [rsp + 24]
    call js_call_fn
    mov r13d, 1
.tmr_n:
    inc r14d
    jmp .tmr_l

.chk_raf:
    mov r14d, [rbx + VM_RAF_FN]
    test r14d, r14d
    js .done
    ; Clear slot BEFORE invoking so callback can re-schedule next frame!
    mov dword [rbx + VM_RAF_FN], -1
    mov dword [rbx + VM_STEPS], 0
    mov dword [rbx + VM_ERROR], 0
    mov dword [rbx + VM_SKIPPING], 0
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_BREAK_FLAG], 0
    mov dword [rsp + VAL_TYPE], JVT_INT
    mov [rsp + VAL_DATA], r12
    mov qword [rsp + VAL_LEN], 0
    mov rdi, rbx
    mov esi, r14d
    mov rdx, rsp
    mov ecx, 1
    lea r8, [rsp + 24]
    call js_call_fn
    mov r13d, 1

.done:
    ; Drain any microtasks & poll any open WebSockets owned by this VM
    test rbx, rbx
    jz .ret_tick
    mov rdi, rbx
    call vm_drain_microtasks
    mov rdi, rbx
    call vm_ws_poll_all
    or r13d, eax
.ret_tick:
    mov eax, r13d
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; js_dispatch_key(rdi=doc_ptr, rsi=key_u32, rdx=is_down) -> rax = 1 if any listener ran
; Maps key_u32 to standard DOM KeyboardEvent { key: "ArrowUp"|..., keyCode }
; ============================================================================
js_dispatch_key:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..23]=ev_arg, [rsp+24..47]=tmp_val, [rsp+48..71]=dummy_ret, [rsp+72]=char_buf
    sub rsp, 80
    xor r15d, r15d              ; ran = 0
    test rdi, rdi
    jz .done
    mov rbx, [rdi + DOC_JS_VM_PTR]
    test rbx, rbx
    jz .done
    cmp dword [rbx + VM_KEY_LST_CNT], 0
    je .done

    mov r12d, esi               ; key_u32
    mov r13d, 2                 ; target type = keyup (2)
    test edx, edx
    jz .map_key
    mov r13d, 1                 ; keydown (1)

.map_key:
    ; Map key_u32 -> (r8=str_ptr, r9=str_len)
    cmp r12d, UIKEY_UP
    je .ku
    cmp r12d, UIKEY_DOWN
    je .kd
    cmp r12d, UIKEY_LEFT
    je .kl
    cmp r12d, UIKEY_RIGHT
    je .kr
    cmp r12d, UIKEY_ENTER
    je .kent
    cmp r12d, UIKEY_ESCAPE
    je .kesc
    cmp r12d, UIKEY_BACKSPACE
    je .kbs
    cmp r12d, UIKEY_TAB
    je .ktab
    cmp r12d, 0x20
    jb .done
    cmp r12d, 0x7E
    ja .done
    mov [rsp + 72], r12b
    mov byte [rsp + 73], 0
    mov rdi, rbx
    lea rsi, [rsp + 72]
    mov edx, 1
    call vm_arena_strdup
    mov r8, rax
    mov r9d, 1
    jmp .prep_ev
.ku:   lea r8, [rel s_k_up]
       mov r9d, 7
       jmp .prep_ev
.kd:   lea r8, [rel s_k_down]
       mov r9d, 9
       jmp .prep_ev
.kl:   lea r8, [rel s_k_left]
       mov r9d, 9
       jmp .prep_ev
.kr:   lea r8, [rel s_k_right]
       mov r9d, 10
       jmp .prep_ev
.kent: lea r8, [rel s_k_enter]
       mov r9d, 5
       jmp .prep_ev
.kesc: lea r8, [rel s_k_esc]
       mov r9d, 6
       jmp .prep_ev
.kbs:  lea r8, [rel s_k_bs]
       mov r9d, 9
       jmp .prep_ev
.ktab: lea r8, [rel s_k_tab]
       mov r9d, 3

.prep_ev:
    ; Reuse a single event HOBJ slot across keypresses (zero slot leak!)
    mov eax, [rbx + VM_KEY_EV_OBJ]
    test eax, eax
    jns .have_ev
    push r8
    push r9
    mov rdi, rbx
    call vm_hobj_new
    pop r9
    pop r8
    test eax, eax
    js .done
    mov [rbx + VM_KEY_EV_OBJ], eax
.have_ev:
    mov r14d, eax               ; ev_obj_id
    ; Set .key
    mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    mov [rsp + 24 + VAL_DATA], r8
    mov [rsp + 24 + VAL_LEN], r9
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_key]
    mov ecx, 3
    lea r8, [rsp + 24]
    call vm_hobj_set
    ; Set .keyCode
    mov dword [rsp + 24 + VAL_TYPE], JVT_INT
    mov [rsp + 24 + VAL_DATA], r12
    mov qword [rsp + 24 + VAL_LEN], 0
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_keyCode]
    mov ecx, 7
    lea r8, [rsp + 24]
    call vm_hobj_set

    mov dword [rsp + VAL_TYPE], JVT_HOBJ
    mov [rsp + VAL_DATA], r14
    mov qword [rsp + VAL_LEN], 0

    xor r14d, r14d
.kl_l:
    cmp r14d, [rbx + VM_KEY_LST_CNT]
    jae .done
    lea rcx, [rbx + VM_KEY_LSTS_OFF + r14 * 8]
    cmp [rcx + KLST_TYPE], r13d
    jne .kl_n
    mov dword [rbx + VM_STEPS], 0
    mov dword [rbx + VM_ERROR], 0
    mov dword [rbx + VM_SKIPPING], 0
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_BREAK_FLAG], 0
    mov rdi, rbx
    mov esi, [rcx + KLST_FN_IDX]
    mov rdx, rsp
    mov ecx, 1
    lea r8, [rsp + 48]
    call js_call_fn
    mov r15d, 1
.kl_n:
    inc r14d
    jmp .kl_l

.done:
    mov eax, r15d
    add rsp, 80
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Phase 4 Web APIs: document.cookie, localStorage, WebSocket, WebGL, Web Audio
; ============================================================================

; ----------------------------------------------------------------------------
; vm_get_cookie_host(rdi=vm, rsi=out_host_ptr, rdx=out_host_len)
; Extracts host from DOC_BASE_URL_PTR (Url*), falling back to "localhost".
; ----------------------------------------------------------------------------
vm_get_cookie_host:
    mov rax, [rdi + VM_DOC]
    test rax, rax
    jz .def
    mov rcx, [rax + DOC_BASE_URL_PTR]
    test rcx, rcx
    jz .def
    mov eax, [rcx + URL_HOST_LEN]
    test eax, eax
    jz .def
    lea r8, [rcx + URL_HOST]
    mov [rsi], r8
    mov [rdx], rax
    ret
.def:
    lea r8, [rel s_localhost]
    mov [rsi], r8
    mov qword [rdx], 9
    ret

; ----------------------------------------------------------------------------
; localStorage Helpers (64-entry in-memory KV store in .bss)
; ----------------------------------------------------------------------------
vm_ls_get_length:
    lea rcx, [rel g_local_storage]
    xor eax, eax
    xor edx, edx
.l:
    cmp edx, LS_MAX_ENTRIES
    jae .d
    cmp dword [rcx + LS_ACTIVE], 0
    je .n
    inc eax
.n:
    add rcx, LS_ENTRY_SIZE
    inc edx
    jmp .l
.d:
    ret

; vm_ls_find(rdi=key_ptr, rsi=key_len) -> rax = entry_ptr or 0
vm_ls_find:
    push rbx
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    lea rbx, [rel g_local_storage]
    xor r14d, r14d
.l:
    cmp r14d, LS_MAX_ENTRIES
    jae .miss
    cmp dword [rbx + LS_ACTIVE], 0
    je .n
    cmp [rbx + LS_KEY_LEN], r13d
    jne .n
    lea rdi, [rbx + LS_KEY]
    mov rsi, r13
    mov rdx, r12
    mov rcx, r13
    call str_eq
    test eax, eax
    jnz .hit
.n:
    add rbx, LS_ENTRY_SIZE
    inc r14d
    jmp .l
.hit:
    mov rax, rbx
    jmp .ret
.miss:
    xor eax, eax
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_exec_localstorage(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_localstorage:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [0]=kptr, [8]=klen, [16]=vptr, [24]=vlen
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, [r12 + PF_MPTR]
    mov r15, [r12 + PF_MLEN]

    ; localStorage.clear()
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_clear]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .chk_get
    lea rdi, [rel g_local_storage]
    mov esi, LS_MAX_ENTRIES * LS_ENTRY_SIZE
    call mem_zero
    jmp .done

.chk_get:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_getItem]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .chk_set
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 0]
    lea rcx, [rsp + 8]
    call val_to_str
    mov rdi, [rsp + 0]
    mov rsi, [rsp + 8]
    call vm_ls_find
    test rax, rax
    jz .done
    mov r14, rax
    mov edx, [r14 + LS_VAL_LEN]
    push rdx
    mov rdi, rbx
    lea rsi, [r14 + LS_VAL]
    call vm_arena_strdup
    pop rcx
    test rax, rax
    jz .done
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], rcx
    jmp .done

.chk_set:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_setItem]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .chk_rem
    cmp qword [r12 + PF_ARGC], 2
    jb .done
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 0]
    lea rcx, [rsp + 8]
    call val_to_str
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    lea rdx, [rsp + 16]
    lea rcx, [rsp + 24]
    call val_to_str
    cmp qword [rsp + 8], 63
    jbe .kl_ok
    mov qword [rsp + 8], 63
.kl_ok:
    cmp qword [rsp + 24], 239
    jbe .vl_ok
    mov qword [rsp + 24], 239
.vl_ok:
    mov rdi, [rsp + 0]
    mov rsi, [rsp + 8]
    call vm_ls_find
    test rax, rax
    jnz .ls_write
    ; Find first free slot
    lea rax, [rel g_local_storage]
    xor ecx, ecx
.ls_free:
    cmp ecx, LS_MAX_ENTRIES
    jae .done
    cmp dword [rax + LS_ACTIVE], 0
    je .ls_write
    add rax, LS_ENTRY_SIZE
    inc ecx
    jmp .ls_free
.ls_write:
    mov r14, rax
    mov dword [r14 + LS_ACTIVE], 1
    mov ecx, [rsp + 8]
    mov [r14 + LS_KEY_LEN], ecx
    lea rdi, [r14 + LS_KEY]
    mov rsi, [rsp + 0]
    mov rdx, [rsp + 8]
    call mem_copy
    mov rcx, [rsp + 8]
    mov byte [r14 + LS_KEY + rcx], 0
    mov ecx, [rsp + 24]
    mov [r14 + LS_VAL_LEN], ecx
    lea rdi, [r14 + LS_VAL]
    mov rsi, [rsp + 16]
    mov rdx, [rsp + 24]
    call mem_copy
    mov rcx, [rsp + 24]
    mov byte [r14 + LS_VAL + rcx], 0
    jmp .done

.chk_rem:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_removeItem]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .done
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 0]
    lea rcx, [rsp + 8]
    call val_to_str
    mov rdi, [rsp + 0]
    mov rsi, [rsp + 8]
    call vm_ls_find
    test rax, rax
    jz .done
    mov dword [rax + LS_ACTIVE], 0

.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; RFC 6455 WebSocket Client (ws:// over TCP & wss:// over TLS 1.3)
; ============================================================================

; vm_ws_slot_ptr(edi=slot_idx) -> rax = slot* or 0
vm_ws_slot_ptr:
    cmp edi, WS_MAX_SLOTS
    jae .bad
    mov eax, edi
    shl rax, 9                  ; * 512
    lea rcx, [rel g_ws_slots]
    add rax, rcx
    ret
.bad:
    xor eax, eax
    ret

; vm_ws_raw_write(rdi=slot, rsi=buf, rdx=len) -> rax
vm_ws_raw_write:
    cmp dword [rdi + WS_IS_TLS], 0
    jne .tls
    mov edi, [rdi + WS_FD]
    jmp sys_write_all
.tls:
    lea rdi, [rdi + WS_TLS_OFF]
    jmp tls_write

; vm_ws_raw_read(rdi=slot, rsi=buf, rdx=cap) -> rax
vm_ws_raw_read:
    cmp dword [rdi + WS_IS_TLS], 0
    jne .tls
    mov edi, [rdi + WS_FD]
    jmp sys_read
.tls:
    lea rdi, [rdi + WS_TLS_OFF]
    jmp tls_read

; vm_ws_read_exact(rdi=slot, rsi=buf, rdx=len) -> rax (len or <=0 on err/EOF)
vm_ws_read_exact:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    xor r14, r14
.l:
    test r13, r13
    jz .ok
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call vm_ws_raw_read
    cmp rax, -EINTR
    je .l
    test rax, rax
    jle .err
    add r12, rax
    sub r13, rax
    add r14, rax
    jmp .l
.ok:
    mov rax, r14
    jmp .ret
.err:
    xor eax, eax
.ret:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_ws_send_frame(rdi=slot, esi=opcode, rdx=payload, rcx=len) -> rax (0 ok, -1 err)
vm_ws_send_frame:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 4128               ; frame buffer (up to 4096 payload + 16 header + 4 mask)
    mov rbx, rdi
    mov r12d, esi               ; opcode
    mov r13, rdx                ; payload
    mov r14, rcx                ; len
    cmp dword [rbx + WS_STATE], 1
    jne .err
    cmp r14, 4096
    jbe .len_ok
    mov r14, 4096
.len_ok:
    ; Generate 4-byte random masking key at [rsp + 4112]
    lea rdi, [rsp + 4112]
    mov esi, 4
    xor edx, edx
    call sys_getrandom

    ; Build RFC 6455 masked client header
    mov eax, r12d
    or eax, 0x80                ; FIN=1
    mov [rsp], al
    mov r15d, 2                 ; hdr_len
    cmp r14, 126
    jae .ext16
    mov eax, r14d
    or eax, 0x80                ; MASK=1
    mov [rsp + 1], al
    jmp .put_mask
.ext16:
    mov byte [rsp + 1], 0xFE    ; MASK=1 | 126
    mov eax, r14d
    mov [rsp + 2], ah
    mov [rsp + 3], al
    mov r15d, 4
.put_mask:
    mov eax, [rsp + 4112]
    mov [rsp + r15], eax
    add r15d, 4

    ; Mask payload bytes with 4-byte key
    lea rdi, [rsp + r15]
    xor ecx, ecx
.mask_l:
    cmp rcx, r14
    jae .send_it
    mov al, [r13 + rcx]
    mov edx, ecx
    and edx, 3
    xor al, [rsp + 4112 + rdx]
    mov [rdi + rcx], al
    inc rcx
    jmp .mask_l

.send_it:
    mov rdi, rbx
    mov rsi, rsp
    lea rdx, [r15 + r14]
    call vm_ws_raw_write
    test rax, rax
    js .err
    xor eax, eax
    jmp .ret
.err:
    mov rax, -1
.ret:
    add rsp, 4128
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_ws_close_slot(rdi=slot)
vm_ws_close_slot:
    test rdi, rdi
    jz .ret
    push rbx
    mov rbx, rdi
    cmp dword [rbx + WS_STATE], 1
    jne .do_close
    mov rdi, rbx
    mov esi, 0x08               ; Close frame
    lea rdx, [rel s_sp]
    xor ecx, ecx
    call vm_ws_send_frame
.do_close:
    mov dword [rbx + WS_STATE], 3
    cmp dword [rbx + WS_IS_TLS], 0
    je .close_fd
    lea rdi, [rbx + WS_TLS_OFF]
    call tls_close
    mov dword [rbx + WS_IS_TLS], 0
.close_fd:
    mov edi, [rbx + WS_FD]
    test edi, edi
    js .done
    call sys_close
    mov dword [rbx + WS_FD], -1
.done:
    pop rbx
.ret:
    ret

; vm_ws_close_all(rdi=vm)
vm_ws_close_all:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    lea r12, [rel g_ws_slots]
    xor r13d, r13d
.l:
    cmp r13d, WS_MAX_SLOTS
    jae .d
    cmp [r12 + WS_VM_PTR], rbx
    jne .n
    mov rdi, r12
    call vm_ws_close_slot
    mov qword [r12 + WS_VM_PTR], 0
.n:
    add r12, WS_SLOT_SIZE
    inc r13d
    jmp .l
.d:
    pop r13
    pop r12
    pop rbx
    ret

; vm_ws_has_open(rdi=vm) -> eax (1 if any open WS slot owned by vm)
vm_ws_has_open:
    lea rcx, [rel g_ws_slots]
    xor edx, edx
.l:
    cmp edx, WS_MAX_SLOTS
    jae .no
    cmp [rcx + WS_VM_PTR], rdi
    jne .n
    cmp dword [rcx + WS_STATE], 1
    je .yes
.n:
    add rcx, WS_SLOT_SIZE
    inc edx
    jmp .l
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; vm_ws_poll_slot(rdi=vm, esi=slot_idx, edx=timeout_ms) -> eax (1 if callback ran)
vm_ws_poll_slot:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [rsp..4095]=payload_buf, [4096..4119]=ev_val, [4120..4143]=tmp_val,
    ;        [4144..4167]=ret_val, [4168..4175]=pollfd, [4176..4191]=hdr_tmp
    sub rsp, 4208
    mov rbx, rdi                ; vm
    mov r13d, edx               ; timeout_ms
    xor r15d, r15d              ; ran = 0

    mov edi, esi
    call vm_ws_slot_ptr
    test rax, rax
    jz .done
    mov r12, rax                ; slot*
    cmp dword [r12 + WS_STATE], 1
    jne .done

    ; Fire deferred onopen callback once if registered
    cmp dword [r12 + WS_OPEN_FIRED], 0
    jne .chk_readable
    mov eax, [r12 + WS_ONOPEN_FN]
    test eax, eax
    js .chk_readable
    mov dword [r12 + WS_OPEN_FIRED], 1
    mov dword [rbx + VM_STEPS], 0
    mov dword [rbx + VM_ERROR], 0
    mov dword [rbx + VM_SKIPPING], 0
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_BREAK_FLAG], 0
    mov rdi, rbx
    mov esi, eax
    xor edx, edx
    xor ecx, ecx
    lea r8, [rsp + 4144]
    call js_call_fn
    mov r15d, 1

.chk_readable:
    cmp dword [r12 + WS_STATE], 1
    jne .done
    ; If TLS already has buffered plaintext, skip poll
    cmp dword [r12 + WS_IS_TLS], 0
    je .do_poll
    cmp dword [r12 + WS_TLS_OFF + TLS_PT_LEN], 0
    ja .read_hdr
.do_poll:
    mov eax, [r12 + WS_FD]
    test eax, eax
    js .done
    mov [rsp + 4168], eax       ; pfd.fd
    mov word [rsp + 4172], POLLIN
    mov word [rsp + 4174], 0
    lea rdi, [rsp + 4168]
    mov esi, 1
    mov edx, r13d
    call sys_poll
    cmp rax, 1
    jl .done
    test word [rsp + 4174], POLLIN
    jz .chk_hup

.read_hdr:
    ; Read 2-byte RFC 6455 frame header
    mov rdi, r12
    lea rsi, [rsp + 4176]
    mov edx, 2
    call vm_ws_read_exact
    cmp rax, 2
    jne .closed_peer

    movzx r13d, byte [rsp + 4176] ; b0 (opcode = low 4 bits)
    and r13d, 0x0F
    movzx eax, byte [rsp + 4177]  ; b1
    mov r14d, eax
    and r14d, 0x7F                ; payload len
    and eax, 0x80                 ; masked flag
    mov [rsp + 4188], eax

    cmp r14d, 126
    jb .chk_mask
    je .len16
    ; 64-bit length
    mov rdi, r12
    lea rsi, [rsp + 4178]
    mov edx, 8
    call vm_ws_read_exact
    cmp rax, 8
    jne .closed_peer
    mov eax, [rsp + 4182]
    bswap eax
    mov r14d, eax
    jmp .chk_mask
.len16:
    mov rdi, r12
    lea rsi, [rsp + 4178]
    mov edx, 2
    call vm_ws_read_exact
    cmp rax, 2
    jne .closed_peer
    movzx eax, byte [rsp + 4178]
    shl eax, 8
    movzx ecx, byte [rsp + 4179]
    or eax, ecx
    mov r14d, eax

.chk_mask:
    cmp dword [rsp + 4188], 0
    je .read_payload
    mov rdi, r12
    lea rsi, [rsp + 4180]
    mov edx, 4
    call vm_ws_read_exact
    cmp rax, 4
    jne .closed_peer

.read_payload:
    cmp r14d, 4095
    jbe .pl_ok
    mov r14d, 4095
.pl_ok:
    test r14d, r14d
    jz .handle_op
    mov rdi, r12
    mov rsi, rsp
    mov edx, r14d
    call vm_ws_read_exact
    cmp eax, r14d
    jne .closed_peer
    mov byte [rsp + r14], 0

    cmp dword [rsp + 4188], 0
    je .handle_op
    xor ecx, ecx
.unmask:
    cmp ecx, r14d
    jae .handle_op
    mov edx, ecx
    and edx, 3
    mov al, [rsp + 4180 + rdx]
    xor [rsp + rcx], al
    inc ecx
    jmp .unmask

.handle_op:
    cmp r13d, 0x08              ; Close frame
    je .closed_peer
    cmp r13d, 0x09              ; Ping -> reply Pong
    je .do_pong
    cmp r13d, 0x01              ; Text
    je .do_msg
    cmp r13d, 0x02              ; Binary
    je .do_msg
    jmp .done

.do_pong:
    mov rdi, r12
    mov esi, 0x0A
    mov rdx, rsp
    mov ecx, r14d
    call vm_ws_send_frame
    jmp .done

.do_msg:
    mov eax, [r12 + WS_ONMSG_FN]
    test eax, eax
    js .done
    push rax
    mov rdi, rbx
    mov rsi, rsp
    add rsi, 8                  ; payload_buf
    mov rdx, r14
    call vm_arena_strdup
    mov [rsp + 8 + 4120 + VAL_DATA], rax
    mov dword [rsp + 8 + 4120 + VAL_TYPE], JVT_STR
    mov [rsp + 8 + 4120 + VAL_LEN], r14
    mov rdi, rbx
    call vm_hobj_new
    pop rcx                     ; fn_idx
    test eax, eax
    js .done
    push rcx
    push rax
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_data]
    mov ecx, 4
    lea r8, [rsp + 16 + 4120]
    call vm_hobj_set
    pop rax                     ; ev_obj_id
    pop rcx                     ; fn_idx
    mov dword [rsp + 4096 + VAL_TYPE], JVT_HOBJ
    mov [rsp + 4096 + VAL_DATA], rax
    mov qword [rsp + 4096 + VAL_LEN], 0
    mov dword [rbx + VM_STEPS], 0
    mov dword [rbx + VM_ERROR], 0
    mov dword [rbx + VM_SKIPPING], 0
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_BREAK_FLAG], 0
    mov rdi, rbx
    mov esi, ecx
    lea rdx, [rsp + 4096]
    mov ecx, 1
    lea r8, [rsp + 4144]
    call js_call_fn
    mov r15d, 1
    jmp .done

.chk_hup:
    test word [rsp + 4174], POLLHUP | POLLERR
    jz .done
.closed_peer:
    mov rdi, r12
    call vm_ws_close_slot
    mov eax, [r12 + WS_ONCLOSE_FN]
    test eax, eax
    js .done
    mov dword [rbx + VM_STEPS], 0
    mov dword [rbx + VM_ERROR], 0
    mov dword [rbx + VM_SKIPPING], 0
    mov dword [rbx + VM_RETURNING], 0
    mov dword [rbx + VM_BREAK_FLAG], 0
    mov rdi, rbx
    mov esi, eax
    xor edx, edx
    xor ecx, ecx
    lea r8, [rsp + 4144]
    call js_call_fn
    mov r15d, 1

.done:
    mov eax, r15d
    add rsp, 4208
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_ws_poll_all(rdi=vm) -> eax (1 if any WS callback ran)
vm_ws_poll_all:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    xor r12d, r12d
    xor r13d, r13d
.l:
    cmp r12d, WS_MAX_SLOTS
    jae .d
    mov edi, r12d
    call vm_ws_slot_ptr
    cmp [rax + WS_VM_PTR], rbx
    jne .n
    cmp dword [rax + WS_STATE], 1
    jne .n
    mov rdi, rbx
    mov esi, r12d
    xor edx, edx                ; non-blocking 0ms poll
    call vm_ws_poll_slot
    or r13d, eax
.n:
    inc r12d
    jmp .l
.d:
    mov eax, r13d
    pop r13
    pop r12
    pop rbx
    ret

; vm_ws_get_prop(rdi=vm, esi=slot_idx, rdx=name_ptr, rcx=name_len, r8=out_val)
vm_ws_get_prop:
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

    mov dword [rbx + VM_LAST_LV + LV_KIND], LV_WS_PROP
    mov [rbx + VM_LAST_LV + LV_NODE_IDX], r12d
    mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14

    cmp dword [rbx + VM_SKIPPING], 0
    jne .done

    mov edi, r12d
    call vm_ws_slot_ptr
    test rax, rax
    jz .done
    mov r12, rax

    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_readyState]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .done
    mov dword [r15 + VAL_TYPE], JVT_INT
    mov eax, [r12 + WS_STATE]
    mov [r15 + VAL_DATA], rax
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_ws_set_prop(rdi=vm, esi=slot_idx, rdx=name_ptr, rcx=name_len, r8=val_ptr)
vm_ws_set_prop:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov rbx, rdi
    mov r13, rdx
    mov r14, rcx
    mov r15, r8
    mov edi, esi
    call vm_ws_slot_ptr
    test rax, rax
    jz .done
    mov r12, rax

    mov eax, -1
    cmp dword [r15 + VAL_TYPE], JVT_FN
    jne .have_fn
    mov eax, [r15 + VAL_DATA]
.have_fn:
    mov [rsp], eax

    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_onmessage]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .chk_open
    mov eax, [rsp]
    mov [r12 + WS_ONMSG_FN], eax
    jmp .done

.chk_open:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_onopen]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .chk_close
    mov eax, [rsp]
    mov [r12 + WS_ONOPEN_FN], eax
    ; If already OPEN and not yet fired, invoke onopen immediately!
    cmp dword [r12 + WS_STATE], 1
    jne .done
    cmp dword [r12 + WS_OPEN_FIRED], 0
    jne .done
    test eax, eax
    js .done
    mov dword [r12 + WS_OPEN_FIRED], 1
    mov rdi, rbx
    mov esi, eax
    xor edx, edx
    xor ecx, ecx
    lea r8, [rsp + 8]
    call js_call_fn
    jmp .done

.chk_close:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel s_onclose]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .done
    mov eax, [rsp]
    mov [r12 + WS_ONCLOSE_FN], eax
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_exec_ws_ctor(rdi=vm, rsi=pf, rdx=out_val)
; Connects RFC 6455 WebSocket client over ws:// (TCP) or wss:// (TLS 1.3).
vm_exec_ws_ctor:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Stack: [0..1023]=io_buf, [1024..1279]=host, [1280..1535]=path,
    ;        [1536..1551]=rand16, [1552..1583]=b64_key, [1584..1599]=sockaddr,
    ;        [1600]=uptr, [1608]=ulen, [1616]=host_len, [1624]=path_len,
    ;        [1632]=port, [1636]=is_tls, [1640]=slot_idx, [1644]=ip_be32
    sub rsp, 1664
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    ; Claim a free or closed WS slot
    lea r14, [rel g_ws_slots]
    xor ecx, ecx
.find_slot:
    cmp ecx, WS_MAX_SLOTS
    jae .reuse_closed
    cmp qword [r14 + WS_VM_PTR], 0
    je .got_slot
    add r14, WS_SLOT_SIZE
    inc ecx
    jmp .find_slot
.reuse_closed:
    lea r14, [rel g_ws_slots]
    xor ecx, ecx
.rc_l:
    cmp ecx, WS_MAX_SLOTS
    jae .done
    cmp dword [r14 + WS_STATE], 3
    je .got_slot
    add r14, WS_SLOT_SIZE
    inc ecx
    jmp .rc_l

.got_slot:
    mov [rsp + 1640], ecx
    mov rdi, r14
    mov esi, WS_SLOT_SIZE
    call mem_zero
    mov [r14 + WS_VM_PTR], rbx
    mov dword [r14 + WS_FD], -1
    mov dword [r14 + WS_STATE], 3
    mov dword [r14 + WS_ONOPEN_FN], -1
    mov dword [r14 + WS_ONMSG_FN], -1
    mov dword [r14 + WS_ONCLOSE_FN], -1

    ; Always return JVT_WS handle (readyState=3 if connect fails)
    mov dword [r13 + VAL_TYPE], JVT_WS
    mov eax, [rsp + 1640]
    mov [r13 + VAL_DATA], rax

    cmp qword [r12 + PF_ARGC], 1
    jb .done
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 1600]
    lea rcx, [rsp + 1608]
    call val_to_str

    ; Parse ws:// or wss:// URL
    mov rsi, [rsp + 1600]
    mov rcx, [rsp + 1608]
    mov dword [rsp + 1636], 0
    mov dword [rsp + 1632], 80
    cmp rcx, 6
    jb .done
    cmp dword [rsi], "wss:"
    jne .chk_ws
    cmp word [rsi + 4], "//"
    jne .done
    mov dword [rsp + 1636], 1
    mov dword [rsp + 1632], 443
    add rsi, 6
    sub rcx, 6
    jmp .parse_host
.chk_ws:
    cmp dword [rsi], "ws:/"
    jne .done
    cmp byte [rsi + 4], '/'
    jne .done
    add rsi, 5
    sub rcx, 5

.parse_host:
    ; Extract host up to ':', '/', or end
    xor edx, edx
.ph_l:
    cmp rdx, rcx
    jae .ph_end
    mov al, [rsi + rdx]
    cmp al, ':'
    je .ph_end
    cmp al, '/'
    je .ph_end
    cmp edx, 254
    jae .ph_end
    mov [rsp + 1024 + rdx], al
    inc edx
    jmp .ph_l
.ph_end:
    mov byte [rsp + 1024 + rdx], 0
    mov [rsp + 1616], rdx
    test rdx, rdx
    jz .done
    add rsi, rdx
    sub rcx, rdx

    ; Optional :port
    test rcx, rcx
    jz .def_path
    cmp byte [rsi], ':'
    jne .parse_path
    inc rsi
    dec rcx
    xor eax, eax
.pp_l:
    test rcx, rcx
    jz .pp_d
    movzx edx, byte [rsi]
    sub edx, '0'
    cmp edx, 9
    ja .pp_d
    imul eax, 10
    add eax, edx
    inc rsi
    dec rcx
    jmp .pp_l
.pp_d:
    test eax, eax
    jz .parse_path
    mov [rsp + 1632], eax

.parse_path:
    test rcx, rcx
    jz .def_path
    cmp rcx, 254
    jbe .pl_ok
    mov rcx, 254
.pl_ok:
    mov [rsp + 1624], rcx
    lea rdi, [rsp + 1280]
    mov rdx, rcx
    call mem_copy
    mov rcx, [rsp + 1624]
    mov byte [rsp + 1280 + rcx], 0
    jmp .do_dns
.def_path:
    mov word [rsp + 1280], '/'
    mov qword [rsp + 1624], 1

.do_dns:
    lea rdi, [rsp + 1024]
    mov rsi, [rsp + 1616]
    lea rdx, [rsp + 1644]
    call dns_resolve
    test rax, rax
    js .done

    ; TCP socket + connect
    mov edi, AF_INET
    mov esi, SOCK_STREAM
    xor edx, edx
    call sys_socket
    test rax, rax
    js .done
    mov [r14 + WS_FD], eax
    mov r15d, eax

    ; Fill sockaddr_in
    mov qword [rsp + 1584], 0
    mov qword [rsp + 1592], 0
    mov word [rsp + 1584], AF_INET
    mov eax, [rsp + 1632]
    xchg al, ah                 ; htons(port)
    mov [rsp + 1586], ax
    mov eax, [rsp + 1644]
    mov [rsp + 1588], eax

    mov edi, r15d
    lea rsi, [rsp + 1584]
    mov edx, 16
    call sys_connect
    test rax, rax
    js .fail_conn

    ; Optional TLS 1.3 handshake for wss://
    cmp dword [rsp + 1636], 0
    je .build_req
    lea rdi, [r14 + WS_TLS_OFF]
    mov esi, r15d
    lea rdx, [rsp + 1024]
    mov rcx, [rsp + 1616]
    call tls_connect
    test rax, rax
    js .fail_conn
    mov dword [r14 + WS_IS_TLS], 1

.build_req:
    ; Generate 16 random bytes -> Base64 Sec-WebSocket-Key
    lea rdi, [rsp + 1536]
    mov esi, 16
    xor edx, edx
    call sys_getrandom
    lea rdi, [rsp + 1536]
    mov esi, 16
    lea rdx, [rsp + 1552]
    mov ecx, 32
    call base64_encode
    mov r15, rax                ; key_len

    ; Build HTTP/1.1 Upgrade request into [rsp..1023]
    mov rdi, rsp
    lea rsi, [rel s_ws_hdr1]
    mov edx, 4
    call mem_copy
    lea rdi, [rsp + 4]
    lea rsi, [rsp + 1280]
    mov rdx, [rsp + 1624]
    push rdi
    call mem_copy
    pop rdi
    add rdi, [rsp + 1624]
    lea rsi, [rel s_ws_hdr2]
    mov edx, 17
    push rdi
    call mem_copy
    pop rdi
    add rdi, 17
    lea rsi, [rsp + 1024]
    mov rdx, [rsp + 1616]
    push rdi
    call mem_copy
    pop rdi
    add rdi, [rsp + 1616]
    lea rsi, [rel s_ws_hdr3]
    mov edx, 64
    push rdi
    call mem_copy
    pop rdi
    add rdi, 64
    lea rsi, [rsp + 1552]
    mov rdx, r15
    push rdi
    call mem_copy
    pop rdi
    add rdi, r15
    lea rsi, [rel s_ws_hdr4]
    mov edx, 31
    push rdi
    call mem_copy
    pop rdi
    add rdi, 31
    sub rdi, rsp                ; total req len

    mov rdx, rdi
    mov rdi, r14
    mov rsi, rsp
    call vm_ws_raw_write
    test rax, rax
    js .fail_conn

    ; Read HTTP/1.1 101 Switching Protocols response until \r\n\r\n
    xor r15d, r15d
.read_resp:
    cmp r15d, 1020
    jae .fail_conn
    mov rdi, r14
    lea rsi, [rsp + r15]
    mov edx, 1
    call vm_ws_raw_read
    cmp rax, 1
    jne .fail_conn
    inc r15d
    cmp r15d, 4
    jb .read_resp
    cmp dword [rsp + r15 - 4], 0x0A0D0A0D
    jne .read_resp
    mov byte [rsp + r15], 0

    ; Verify " 101 " in response status line
    mov rdi, rsp
    mov rsi, r15
    lea rdx, [rel s_ws_101]
    mov ecx, 5
    call str_find_substr
    test rax, rax
    js .fail_conn

    mov dword [r14 + WS_STATE], 1 ; OPEN!
    jmp .done

.fail_conn:
    mov rdi, r14
    call vm_ws_close_slot
.done:
    add rsp, 1664
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_exec_ws(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_ws:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, [r12 + PF_OBJ + VAL_DATA] ; slot_idx
    mov edi, r14d
    call vm_ws_slot_ptr
    test rax, rax
    jz .done
    mov r15, rax

    ; ws.send(str)
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_send]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .chk_close
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp]
    lea rcx, [rsp + 8]
    call val_to_str
    mov rdi, r15
    mov esi, 0x01               ; text frame
    mov rdx, [rsp]
    mov rcx, [rsp + 8]
    call vm_ws_send_frame
    ; Poll briefly (5ms) so fast echo servers dispatch onmessage right away
    mov rdi, rbx
    mov esi, r14d
    mov edx, 5
    call vm_ws_poll_slot
    jmp .done

.chk_close:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_close]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .chk_poll
    mov rdi, r15
    call vm_ws_close_slot
    jmp .done

.chk_poll:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_poll]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .done
    mov edx, 10
    cmp qword [r12 + PF_ARGC], 1
    jb .do_poll
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov edx, eax
.do_poll:
    mov rdi, rbx
    mov esi, r14d
    call vm_ws_poll_slot
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov [r13 + VAL_DATA], rax

.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; WebGL 3D Context Bindings (calls src/render/webgl.asm)
; ============================================================================
vm_webgl_get_prop:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel s_COLOR_BUF_BIT]
    mov ecx, 16
    call str_eq
    test eax, eax
    jz .p2
    mov eax, 0x4000
    jmp .set_i
.p2:
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel s_DEPTH_BUF_BIT]
    mov ecx, 16
    call str_eq
    test eax, eax
    jz .p3
    mov eax, 0x0100
    jmp .set_i
.p3:
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel s_DEPTH_TEST]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .p4
    mov eax, 0x0B71
    jmp .set_i
.p4:
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rel s_TRIANGLES]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .done
    mov eax, 4
.set_i:
    mov dword [r13 + VAL_TYPE], JVT_INT
    mov [r13 + VAL_DATA], rax
.done:
    pop r13
    pop r12
    pop rbx
    ret

; Helper: f64 in [rdi] (JsVal*) -> clamped 0..255 byte in eax
vm_val_to_u8_norm:
    call val_to_f64
    mulsd xmm0, [rel f64_255]
    cvttsd2si eax, xmm0
    test eax, eax
    jns .c255
    xor eax, eax
.c255:
    cmp eax, 255
    jbe .ok
    mov eax, 255
.ok:
    ret

; vm_exec_webgl(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_webgl:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 128                ; [0..63]=f32[16] MVP/light, [64..87]=rx/ry/rz f64
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, [r12 + PF_OBJ + VAL_DATA] ; canvas_idx
    cmp r14d, MAX_CANVASES
    jae .done

    ; gl.clearColor(r, g, b, a)
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_clearColor]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .chk_clear
    cmp qword [r12 + PF_ARGC], 3
    jb .done
    lea rdi, [r12 + PF_ARGS]
    call vm_val_to_u8_norm
    shl eax, 16                 ; R
    mov r15d, eax
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call vm_val_to_u8_norm
    shl eax, 8                  ; G
    or r15d, eax
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call vm_val_to_u8_norm      ; B
    or r15d, eax
    mov eax, 255
    cmp qword [r12 + PF_ARGC], 4
    jb .cc_a
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call vm_val_to_u8_norm
.cc_a:
    shl eax, 24                 ; A
    or r15d, eax
    lea rcx, [rel g_webgl_clear_col]
    mov [rcx + r14 * 4], r15d
    jmp .done

.chk_clear:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_clear]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .chk_mvp
    lea rcx, [rel g_webgl_clear_col]
    mov esi, [rcx + r14 * 4]
    mov edi, r14d
    call webgl_clear
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    jmp .done

.chk_mvp:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_setMVP]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .chk_light
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    jne .done
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp eax, VM_MAX_ARRS
    jae .done
    shl rax, 5
    lea r15, [rbx + VM_ARRS_OFF + rax]
    mov ecx, [r15 + HARR_LEN]
    cmp ecx, 16
    jb .done
    xor ecx, ecx
.mvp_l:
    cmp ecx, 16
    jae .mvp_go
    push rcx
    imul rax, rcx, VAL_SIZE
    mov rdi, [r15 + HARR_DATA]
    add rdi, rax
    call val_to_f64
    cvtsd2ss xmm0, xmm0
    pop rcx
    movss [rsp + rcx * 4], xmm0
    inc ecx
    jmp .mvp_l
.mvp_go:
    mov edi, r14d
    mov rsi, rsp
    call webgl_set_mvp
    jmp .done

.chk_light:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_setLight]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .chk_wire
    cmp qword [r12 + PF_ARGC], 3
    jb .done
    xor ecx, ecx
.lt_l:
    cmp ecx, 3
    jae .lt_go
    push rcx
    imul rax, rcx, VAL_SIZE
    lea rdi, [r12 + PF_ARGS + rax]
    call val_to_f64
    cvtsd2ss xmm0, xmm0
    pop rcx
    movss [rsp + rcx * 4], xmm0
    inc ecx
    jmp .lt_l
.lt_go:
    mov edi, r14d
    mov rsi, rsp
    call webgl_set_light
    jmp .done

.chk_wire:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_setWireframe]
    mov ecx, 12
    call str_eq
    test eax, eax
    jz .chk_torus
    xor esi, esi
    cmp qword [r12 + PF_ARGC], 1
    jb .wf_go
    lea rdi, [r12 + PF_ARGS]
    call val_is_truthy
    mov esi, eax
.wf_go:
    mov edi, r14d
    call webgl_set_wireframe
    jmp .done

.chk_torus:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_drawTorus]
    mov ecx, 9
    call str_eq
    test eax, eax
    jz .chk_ico
    xor r15d, r15d              ; mesh_id = 0 (torus)
    jmp .do_preset

.chk_ico:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_drawIcosahedron]
    mov ecx, 15
    call str_eq
    test eax, eax
    jz .chk_cube
    mov r15d, 1                 ; mesh_id = 1 (icosahedron)
    jmp .do_preset

.chk_cube:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_drawCube]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .chk_preset
    mov r15d, 2                 ; mesh_id = 2 (dual/cube)
    jmp .do_preset

.chk_preset:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_drawPreset]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .chk_tris
    xor r15d, r15d
    xorpd xmm0, xmm0
    movsd [rsp + 64], xmm0
    movsd [rsp + 72], xmm0
    movsd [rsp + 80], xmm0
    mov dword [rsp + 88], 0
    cmp qword [r12 + PF_ARGC], 1
    jb .pr_go
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov r15d, eax               ; mesh_id
    cmp qword [r12 + PF_ARGC], 2
    jb .pr_go
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_f64
    movsd [rsp + 64], xmm0
    cmp qword [r12 + PF_ARGC], 3
    jb .pr_go
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_f64
    movsd [rsp + 72], xmm0
    cmp qword [r12 + PF_ARGC], 4
    jb .pr_go
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_to_f64
    movsd [rsp + 80], xmm0
    cmp qword [r12 + PF_ARGC], 5
    jb .pr_go
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 4]
    call val_is_truthy
    mov [rsp + 88], eax
    jmp .pr_go

.do_preset:
    xorpd xmm0, xmm0
    movsd [rsp + 64], xmm0
    movsd [rsp + 72], xmm0
    movsd [rsp + 80], xmm0
    mov dword [rsp + 88], 0
    cmp qword [r12 + PF_ARGC], 1
    jb .pr_go
    lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    movsd [rsp + 64], xmm0
    cmp qword [r12 + PF_ARGC], 2
    jb .pr_go
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_f64
    movsd [rsp + 72], xmm0
    cmp qword [r12 + PF_ARGC], 3
    jb .pr_go
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_f64
    movsd [rsp + 80], xmm0
    cmp qword [r12 + PF_ARGC], 4
    jb .pr_go
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_is_truthy
    mov [rsp + 88], eax
.pr_go:
    mov edi, r14d               ; canvas_idx
    mov esi, r15d               ; mesh_id
    movsd xmm0, [rsp + 64]
    movsd xmm1, [rsp + 72]
    movsd xmm2, [rsp + 80]
    mov edx, [rsp + 88]         ; wireframe
    call webgl_draw_preset
    mov dword [r13 + VAL_TYPE], JVT_INT
    mov [r13 + VAL_DATA], rax
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    jmp .done

.chk_tris:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_drawTriangles]
    mov ecx, 13
    call str_eq
    test eax, eax
    jz .done                    ; viewport / enable safely no-op
    cmp qword [r12 + PF_ARGC], 4
    jb .done
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    jne .done
    cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_ARR
    jne .done
    cmp dword [r12 + PF_ARGS + VAL_SIZE * 2 + VAL_TYPE], JVT_ARR
    jne .done
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_to_int
    cmp rax, 1
    jl .done
    cmp rax, 1024
    jle .tc_ok
    mov eax, 1024
.tc_ok:
    mov r15d, eax               ; tri_count
    ; Allocate temp buffer: verts(9*4) + norms(9*4) + cols(4) = 76 bytes/tri
    imul rdi, r15, 76
    add rdi, 64
    mov [rsp + 96], rdi
    call mem_alloc_pages
    test rax, rax
    jz .done
    mov [rsp + 104], rax        ; buf_base (verts)
    imul rcx, r15, 36
    lea rdx, [rax + rcx]
    mov [rsp + 112], rdx        ; norms
    lea rdx, [rdx + rcx]
    mov [rsp + 120], rdx        ; cols

    ; Convert vertsArr -> f32[tri_count * 9]
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp eax, VM_MAX_ARRS
    jae .free_tris
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    imul r9d, r15d, 9
    mov r10, [rsp + 104]
    xor ecx, ecx
.cv_v:
    cmp ecx, r9d
    jae .cv_n_init
    cmp ecx, [r8 + HARR_LEN]
    jae .cv_n_init
    push rcx
    push r8
    push r9
    push r10
    imul rax, rcx, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    call val_to_f64
    cvtsd2ss xmm0, xmm0
    pop r10
    pop r9
    pop r8
    pop rcx
    movss [r10 + rcx * 4], xmm0
    inc ecx
    jmp .cv_v

.cv_n_init:
    mov eax, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    cmp eax, VM_MAX_ARRS
    jae .free_tris
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    mov r10, [rsp + 112]
    xor ecx, ecx
.cv_n:
    cmp ecx, r9d
    jae .cv_c_init
    cmp ecx, [r8 + HARR_LEN]
    jae .cv_c_init
    push rcx
    push r8
    push r9
    push r10
    imul rax, rcx, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    call val_to_f64
    cvtsd2ss xmm0, xmm0
    pop r10
    pop r9
    pop r8
    pop rcx
    movss [r10 + rcx * 4], xmm0
    inc ecx
    jmp .cv_n

.cv_c_init:
    mov eax, [r12 + PF_ARGS + VAL_SIZE * 2 + VAL_DATA]
    cmp eax, VM_MAX_ARRS
    jae .free_tris
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    mov r10, [rsp + 120]
    xor ecx, ecx
.cv_c:
    cmp ecx, r15d
    jae .draw_tris_go
    cmp ecx, [r8 + HARR_LEN]
    jae .draw_tris_go
    push rcx
    push r8
    push r10
    imul rax, rcx, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    call val_to_int
    pop r10
    pop r8
    pop rcx
    mov [r10 + rcx * 4], eax
    inc ecx
    jmp .cv_c

.draw_tris_go:
    mov edi, r14d
    mov rsi, [rsp + 104]
    mov rdx, [rsp + 112]
    mov rcx, [rsp + 120]
    mov r8d, r15d
    call webgl_draw_triangles
    mov rax, [rbx + VM_DOC]
    mov dword [rax + DOC_DIRTY], 1
    mov dword [r13 + VAL_TYPE], JVT_INT
    mov [r13 + VAL_DATA], r15

.free_tris:
    mov rdi, [rsp + 104]
    mov rsi, [rsp + 96]
    call mem_free_pages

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
; Web Audio API Bindings (AudioContext / OfflineAudioContext -> audio.asm)
; ============================================================================
vm_audioctx_get_prop:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi                ; sampleRate
    mov r12, rsi                ; name_ptr
    mov r13, rdx                ; name_len
    mov r14, rcx                ; out_val

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel s_destination]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .chk_sr
    mov dword [r14 + VAL_TYPE], JVT_OBJ
    mov qword [r14 + VAL_DATA], OBJ_AUDIO_DEST
    jmp .done
.chk_sr:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel s_sampleRate]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .chk_ct
    mov dword [r14 + VAL_TYPE], JVT_INT
    mov [r14 + VAL_DATA], rbx
    jmp .done
.chk_ct:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel s_currentTime]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .done
    mov dword [r14 + VAL_TYPE], JVT_FLOAT
    mov qword [r14 + VAL_DATA], 0
.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_exec_audioctx(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_audioctx:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 2096               ; [0..2047]=f32[512] waveform, [2048..2071]=tmp_val
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    ; ctx.createOscillator()
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_createOsc]
    mov ecx, 16
    call str_eq
    test eax, eax
    jz .chk_gain

    ; Create frequency AudioParam { value: 440.0 }
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax               ; freq_obj_id
    mov dword [rsp + 2048 + VAL_TYPE], JVT_FLOAT
    mov rax, [rel f64_440]
    mov [rsp + 2048 + VAL_DATA], rax
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_value]
    mov ecx, 5
    lea r8, [rsp + 2048]
    call vm_hobj_set

    ; Create osc HOBJ { type: "sine", frequency: freq_obj }
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r15d, eax               ; osc_obj_id
    imul rcx, r15, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_AUDIONODE
    mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], 1     ; kind = osc
    mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], -1   ; connected gain = none

    mov dword [rsp + 2048 + VAL_TYPE], JVT_STR
    lea rax, [rel s_sine]
    mov [rsp + 2048 + VAL_DATA], rax
    mov qword [rsp + 2048 + VAL_LEN], 4
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_type]
    mov ecx, 4
    lea r8, [rsp + 2048]
    call vm_hobj_set

    mov dword [rsp + 2048 + VAL_TYPE], JVT_HOBJ
    mov [rsp + 2048 + VAL_DATA], r14
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_frequency]
    mov ecx, 9
    lea r8, [rsp + 2048]
    call vm_hobj_set

    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r15
    jmp .done

.chk_gain:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_createGain]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .chk_wf

    ; Create gain AudioParam { value: 1.0 }
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    mov dword [rsp + 2048 + VAL_TYPE], JVT_FLOAT
    mov rax, [rel f64_one]
    mov [rsp + 2048 + VAL_DATA], rax
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_value]
    mov ecx, 5
    lea r8, [rsp + 2048]
    call vm_hobj_set

    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r15d, eax
    imul rcx, r15, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_AUDIONODE
    mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], 2     ; kind = gain
    mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], -1

    mov dword [rsp + 2048 + VAL_TYPE], JVT_HOBJ
    mov [rsp + 2048 + VAL_DATA], r14
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_gain]
    mov ecx, 4
    lea r8, [rsp + 2048]
    call vm_hobj_set

    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r15
    jmp .done

.chk_wf:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_getWaveform]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .chk_reset

    mov r14d, 128               ; default n
    cmp qword [r12 + PF_ARGC], 1
    jb .wf_t
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp rax, 1
    jl .wf_t
    cmp rax, 512
    jle .wf_n_ok
    mov eax, 512
.wf_n_ok:
    mov r14d, eax
.wf_t:
    xorpd xmm0, xmm0
    cmp qword [r12 + PF_ARGC], 2
    jb .wf_call
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_f64
.wf_call:
    mov rdi, rsp
    mov esi, r14d
    call audio_get_waveform

    mov rdi, rbx
    mov esi, r14d
    call vm_harr_new
    test eax, eax
    js .done
    mov r15d, eax
    mov dword [r13 + VAL_TYPE], JVT_ARR
    mov [r13 + VAL_DATA], rax

    xor ecx, ecx
.wf_push:
    cmp ecx, r14d
    jae .done
    push rcx
    cvtss2sd xmm0, [rsp + 8 + rcx * 4]
    mov dword [rsp + 8 + 2048 + VAL_TYPE], JVT_FLOAT
    movsd [rsp + 8 + 2048 + VAL_DATA], xmm0
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rsp + 8 + 2048]
    call vm_harr_push
    pop rcx
    inc ecx
    jmp .wf_push

.chk_reset:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_reset]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .done
    call audio_reset

.done:
    add rsp, 2096
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_exec_audionode(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_audionode:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [0..23]=tmp1, [24..47]=tmp2, [48]=freq, [56]=gain, [64]=start, [72]=dur, [80]=p1, [88]=l1
    sub rsp, 96
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

    ; node.connect(dest)
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_connect]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .chk_start
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    ; If osc connecting to gain HOBJ, save gain HOBJ id in HOBJ_EXTRA2
    cmp qword [r14 + HOBJ_EXTRA], 1
    jne .conn_ret
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    jne .conn_ret
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .conn_ret
    imul rcx, rax, HOBJ_SIZE
    test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_AUDIONODE
    jz .conn_ret
    cmp qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], 2
    jne .conn_ret
    mov [r14 + HOBJ_EXTRA2], rax
.conn_ret:
    mov rdi, r13
    lea rsi, [r12 + PF_ARGS]
    call val_copy
    jmp .done

.chk_start:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_start]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .done                    ; stop() cleanly no-ops
    cmp qword [r14 + HOBJ_EXTRA], 1
    jne .done

    ; Defaults: wave=0(sine), freq=440.0, gain=0.5, start=0.0, dur=10.0
    xor r15d, r15d
    mov rax, [rel f64_440]
    mov [rsp + 48], rax
    mov rax, [rel f64_half]
    mov [rsp + 56], rax
    mov qword [rsp + 64], 0
    mov rax, [rel f64_ten]
    mov [rsp + 72], rax

    ; Read osc.type
    lea rdi, [rsp + 0]
    call val_set_null
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea rdx, [rel s_type]
    mov ecx, 4
    lea r8, [rsp + 0]
    call vm_hobj_get
    cmp dword [rsp + 0 + VAL_TYPE], JVT_STR
    jne .get_freq
    mov rdi, [rsp + 0 + VAL_DATA]
    mov rsi, [rsp + 0 + VAL_LEN]
    lea rdx, [rel s_square]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jz .chk_saw
    mov r15d, 1
    jmp .get_freq
.chk_saw:
    mov rdi, [rsp + 0 + VAL_DATA]
    mov rsi, [rsp + 0 + VAL_LEN]
    lea rdx, [rel s_sawtooth]
    mov ecx, 8
    call str_eq_ci
    test eax, eax
    jz .chk_tri
    mov r15d, 2
    jmp .get_freq
.chk_tri:
    mov rdi, [rsp + 0 + VAL_DATA]
    mov rsi, [rsp + 0 + VAL_LEN]
    lea rdx, [rel s_triangle]
    mov ecx, 8
    call str_eq_ci
    test eax, eax
    jz .get_freq
    mov r15d, 3

.get_freq:
    lea rdi, [rsp + 0]
    call val_set_null
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea rdx, [rel s_frequency]
    mov ecx, 9
    lea r8, [rsp + 0]
    call vm_hobj_get
    cmp dword [rsp + 0 + VAL_TYPE], JVT_HOBJ
    jne .get_gain
    lea rdi, [rsp + 24]
    call val_set_null
    mov rdi, rbx
    mov esi, [rsp + 0 + VAL_DATA]
    lea rdx, [rel s_value]
    mov ecx, 5
    lea r8, [rsp + 24]
    call vm_hobj_get
    lea rdi, [rsp + 24]
    call val_to_f64
    movsd [rsp + 48], xmm0

.get_gain:
    mov rax, [r14 + HOBJ_EXTRA2]
    test rax, rax
    js .get_args
    lea rdi, [rsp + 0]
    call val_set_null
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_gain]
    mov ecx, 4
    lea r8, [rsp + 0]
    call vm_hobj_get
    cmp dword [rsp + 0 + VAL_TYPE], JVT_HOBJ
    jne .get_args
    lea rdi, [rsp + 24]
    call val_set_null
    mov rdi, rbx
    mov esi, [rsp + 0 + VAL_DATA]
    lea rdx, [rel s_value]
    mov ecx, 5
    lea r8, [rsp + 24]
    call vm_hobj_get
    lea rdi, [rsp + 24]
    call val_to_f64
    movsd [rsp + 56], xmm0

.get_args:
    cmp qword [r12 + PF_ARGC], 1
    jb .call_audio
    lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    movsd [rsp + 64], xmm0
    cmp qword [r12 + PF_ARGC], 2
    jb .call_audio
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_f64
    movsd [rsp + 72], xmm0

.call_audio:
    mov edi, r15d
    movsd xmm0, [rsp + 48]
    movsd xmm1, [rsp + 56]
    movsd xmm2, [rsp + 64]
    movsd xmm3, [rsp + 72]
    call audio_add_osc

.done:
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret


; ============================================================================
; Phase 5 SPA / ES6+ / Web API Runtime
; Prototypes, class/extends/super/this, Promise + Microtasks + async/await,
; Map/Set, ArrayBuffer + TypedArrays, RegExp (-> regex.asm), URL/URLSearchParams,
; FormData, MutationObserver, ShadowDOM, Object/Array SPA helpers.
; ============================================================================

; vm_lookup_p5_builtin(rdi=name_ptr, rsi=name_len) -> eax = OBJ_* or 0
vm_lookup_p5_builtin:
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi

%macro CHK_P5B 3
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel %1]
    mov ecx, %2
    call str_eq
    test eax, eax
    jz %%next
    mov eax, %3
    jmp .ret
%%next:
%endmacro

    CHK_P5B s_Promise,          7,  OBJ_PROMISE_CTOR
    CHK_P5B s_Map,              3,  OBJ_MAP_CTOR
    CHK_P5B s_Set,              3,  OBJ_SET_CTOR
    CHK_P5B s_ArrayBuffer,      11, OBJ_ARRAYBUF_CTOR
    CHK_P5B s_Int32Array,       10, OBJ_INT32ARRAY_CTOR
    CHK_P5B s_Float64Array,     12, OBJ_FLOAT64ARRAY_CT
    CHK_P5B s_RegExp,           6,  OBJ_REGEXP_CTOR
    CHK_P5B s_URL,              3,  OBJ_URL_CTOR
    CHK_P5B s_URLSearchParams,  15, OBJ_URLSP_CTOR
    CHK_P5B s_FormData,         8,  OBJ_FORMDATA_CTOR
    CHK_P5B s_MutationObserver, 16, OBJ_MUTOBS_CTOR
    CHK_P5B s_Object,           6,  OBJ_OBJECT_NS
    CHK_P5B s_Array,            5,  OBJ_ARRAY_NS

    xor eax, eax
.ret:
    pop r13
    pop r12
    ret

; vm_val_eq(rdi=val1, rsi=val2) -> eax (1 equal, 0 not equal)
vm_val_eq:
    mov eax, [rdi + VAL_TYPE]
    cmp eax, [rsi + VAL_TYPE]
    jne .ne
    cmp eax, JVT_STR
    je .str_eq
    cmp eax, JVT_NULL
    je .eq1
    mov rcx, [rdi + VAL_DATA]
    cmp rcx, [rsi + VAL_DATA]
    sete al
    movzx eax, al
    ret
.str_eq:
    mov rax, [rdi + VAL_LEN]
    cmp rax, [rsi + VAL_LEN]
    jne .ne
    mov rdx, [rsi + VAL_DATA]
    mov rcx, [rsi + VAL_LEN]
    mov rdi, [rdi + VAL_DATA]
    mov rsi, rax
    call str_eq
    ret
.eq1:
    mov eax, 1
    ret
.ne:
    xor eax, eax
    ret

; ============================================================================
; Microtask Queue & Promise Engine
; ============================================================================

; vm_enqueue_mt(rdi=vm, esi=fn_idx, edx=next_promise_id, rcx=arg_val_ptr, r8d=is_catch)
vm_enqueue_mt:
    push rbx
    push r12
    mov rbx, rdi
    mov eax, [rbx + VM_MT_TAIL]
    mov r9d, eax
    sub r9d, [rbx + VM_MT_HEAD]
    cmp r9d, VM_MT_CAP
    jae .full
    inc dword [rbx + VM_MT_TAIL]
    and eax, VM_MT_CAP - 1
    shl rax, 6
    lea r12, [rbx + VM_MT_OFF + rax]
    mov [r12 + MT_FN_IDX], esi
    mov [r12 + MT_PROMISE_ID], edx
    mov [r12 + MT_IS_CATCH], r8d
    lea rdi, [r12 + MT_ARG]
    test rcx, rcx
    jz .null_arg
    mov rsi, rcx
    call val_copy
    jmp .full
.null_arg:
    call val_set_null
.full:
    pop r12
    pop rbx
    ret

; vm_drain_microtasks(rdi=vm)
; Drains queued Promise/MutationObserver microtasks in FIFO order.
vm_drain_microtasks:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..23]=arg_copy, [rsp+24..47]=ret_val, [rsp+48]=saved_err, [rsp+56]=budget, [rsp+64..87]=saved_last_val
    sub rsp, 96
    mov rbx, rdi
    mov eax, [rbx + VM_MT_HEAD]
    cmp eax, [rbx + VM_MT_TAIL]
    je .done_nosave
    lea rdi, [rsp + 64]
    lea rsi, [rbx + VM_LAST_VAL]
    call val_copy
    mov dword [rsp + 56], 64    ; max microtasks per drain

.loop:
    cmp dword [rsp + 56], 0
    je .done
    dec dword [rsp + 56]
    mov eax, [rbx + VM_MT_HEAD]
    cmp eax, [rbx + VM_MT_TAIL]
    je .done
    inc dword [rbx + VM_MT_HEAD]
    and eax, VM_MT_CAP - 1
    shl rax, 6
    lea r12, [rbx + VM_MT_OFF + rax]
    mov r13d, [r12 + MT_FN_IDX]
    mov r14d, [r12 + MT_PROMISE_ID]
    mov rdi, rsp
    lea rsi, [r12 + MT_ARG]
    call val_copy

    ; Save & clear error around microtask invocation
    mov eax, [rbx + VM_ERROR]
    mov [rsp + 48], eax
    mov dword [rbx + VM_ERROR], 0

    mov rdi, rbx
    mov esi, r13d
    mov rdx, rsp
    mov ecx, 1
    lea r8, [rsp + 24]
    call js_call_fn

    ; Settle downstream promise if MT_PROMISE_ID >= 0
    test r14d, r14d
    js .restore_err
    cmp dword [rbx + VM_ERROR], 2
    je .mt_threw
    ; If callback returned a Promise, flatten/chain it!
    cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    jne .mt_resolve
    mov eax, [rsp + 24 + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .mt_resolve
    imul rcx, rax, HOBJ_SIZE
    mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    test edx, OBJF_PROMISE
    jz .mt_resolve
    test edx, OBJF_PENDING
    jnz .mt_resolve
    test edx, OBJF_REJECTED
    jnz .mt_inner_rej
    test edx, OBJF_SELF_RESOLVE
    jnz .mt_resolve
    ; Unwrap resolved inner promise value
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_pv_key]
    mov ecx, 3
    lea r8, [rsp + 24]
    call vm_hobj_get
    jmp .mt_resolve
.mt_inner_rej:
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_dunder_err]
    mov ecx, 5
    lea r8, [rsp + 24]
    call vm_hobj_get
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rsp + 24]
    mov ecx, 1
    call vm_promise_settle
    jmp .restore_err
.mt_resolve:
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rsp + 24]
    xor ecx, ecx
    call vm_promise_settle
    jmp .restore_err
.mt_threw:
    mov dword [rbx + VM_ERROR], 0
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rbx + VM_THROW_VAL]
    mov ecx, 1
    call vm_promise_settle

.restore_err:
    mov eax, [rsp + 48]
    test eax, eax
    jz .loop
    mov [rbx + VM_ERROR], eax
    jmp .loop

.done:
    lea rdi, [rbx + VM_LAST_VAL]
    lea rsi, [rsp + 64]
    call val_copy
.done_nosave:
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_promise_make_rejected(rdi=vm, rsi=err_val, rdx=out_val)
vm_promise_make_rejected:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .fail
    mov ecx, eax
    imul rdx, rcx, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_REJECTED
    push rcx
    mov rdi, rbx
    mov esi, ecx
    lea rdx, [rel s_dunder_err]
    mov ecx, 5
    mov r8, r12
    call vm_hobj_set
    pop rcx
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], rcx
    mov qword [r13 + VAL_LEN], 0
    jmp .ret
.fail:
    mov rdi, r13
    call val_set_null
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; vm_promise_settle(rdi=vm, esi=p_id, rdx=val_ptr, ecx=is_reject)
vm_promise_settle:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48                 ; [rsp..23]=cb_val, [rsp+24..47]=nextp_val
    mov rbx, rdi
    mov r12d, esi
    mov r13, rdx
    mov r14d, ecx
    cmp r12d, VM_MAX_OBJS
    jae .done
    imul rax, r12, HOBJ_SIZE
    lea r15, [rbx + VM_OBJS_OFF + rax]
    test dword [r15 + HOBJ_FLAGS], OBJF_PENDING
    jz .done
    and dword [r15 + HOBJ_FLAGS], ~OBJF_PENDING

    test r14d, r14d
    jnz .do_rej
    ; Fulfill
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel s_pv_key]
    mov ecx, 3
    mov r8, r13
    call vm_hobj_set
    ; Check attached __next_p & __on_ok
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel s_dunder_next_p]
    mov ecx, 8
    lea r8, [rsp + 24]
    call vm_hobj_get
    test eax, eax
    jz .done
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel s_dunder_on_ok]
    mov ecx, 7
    mov r8, rsp
    call vm_hobj_get
    test eax, eax
    jz .pass_ok
    cmp dword [rsp + VAL_TYPE], JVT_FN
    jne .pass_ok
    mov rdi, rbx
    mov esi, [rsp + VAL_DATA]
    mov edx, [rsp + 24 + VAL_DATA]
    mov rcx, r13
    xor r8d, r8d
    call vm_enqueue_mt
    jmp .done
.pass_ok:
    mov rdi, rbx
    mov esi, [rsp + 24 + VAL_DATA]
    mov rdx, r13
    xor ecx, ecx
    call vm_promise_settle
    jmp .done

.do_rej:
    or dword [r15 + HOBJ_FLAGS], OBJF_REJECTED
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel s_dunder_err]
    mov ecx, 5
    mov r8, r13
    call vm_hobj_set
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel s_dunder_next_p]
    mov ecx, 8
    lea r8, [rsp + 24]
    call vm_hobj_get
    test eax, eax
    jz .done
    mov rdi, rbx
    mov esi, r12d
    lea rdx, [rel s_dunder_on_err]
    mov ecx, 8
    mov r8, rsp
    call vm_hobj_get
    test eax, eax
    jz .pass_err
    cmp dword [rsp + VAL_TYPE], JVT_FN
    jne .pass_err
    mov rdi, rbx
    mov esi, [rsp + VAL_DATA]
    mov edx, [rsp + 24 + VAL_DATA]
    mov rcx, r13
    mov r8d, 1
    call vm_enqueue_mt
    jmp .done
.pass_err:
    mov rdi, rbx
    mov esi, [rsp + 24 + VAL_DATA]
    mov rdx, r13
    mov ecx, 1
    call vm_promise_settle

.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_promise_then_catch(rdi=vm, rsi=pf, rdx=out_val, ecx=is_catch)
vm_promise_then_catch:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48                 ; [rsp..23]=val_tmp, [rsp+24..47]=next_p_val
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, ecx               ; is_catch

    ; Allocate downstream pending Promise next_p
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r15d, eax               ; next_p id
    imul rcx, r15, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_PENDING
    mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    mov [rsp + 24 + VAL_DATA], r15
    mov qword [rsp + 24 + VAL_LEN], 0
    mov rdi, r13
    lea rsi, [rsp + 24]
    call val_copy

    ; Determine onOk (r8d) and onErr (r9d) fn indices (-1 if absent)
    mov r8d, -1
    mov r9d, -1
    test r14d, r14d
    jnz .is_catch_args
    cmp qword [r12 + PF_ARGC], 1
    jb .chk_state
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    jne .chk_arg2
    mov r8d, [r12 + PF_ARGS + VAL_DATA]
.chk_arg2:
    cmp qword [r12 + PF_ARGC], 2
    jb .chk_state
    cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FN
    jne .chk_state
    mov r9d, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    jmp .chk_state
.is_catch_args:
    cmp qword [r12 + PF_ARGC], 1
    jb .chk_state
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    jne .chk_state
    mov r9d, [r12 + PF_ARGS + VAL_DATA]

.chk_state:
    mov eax, [r12 + PF_OBJ + VAL_DATA]
    imul rcx, rax, HOBJ_SIZE
    mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    test edx, OBJF_PENDING
    jnz .attach_pending
    test edx, OBJF_REJECTED
    jnz .already_rej

    ; Already fulfilled: extract resolved value into [rsp]
    test edx, OBJF_SELF_RESOLVE
    jz .unw_ok
    push r8
    mov rdi, rsp
    add rdi, 8
    lea rsi, [r12 + PF_OBJ]
    call val_copy
    pop r8
    jmp .disp_ok
.unw_ok:
    push r8
    mov rdi, rsp
    add rdi, 8
    call val_set_null
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea rdx, [rel s_pv_key]
    mov ecx, 3
    lea r8, [rsp + 8]
    call vm_hobj_get
    pop r8
.disp_ok:
    test r8d, r8d
    js .fwd_ok
    mov rdi, rbx
    mov esi, r8d
    mov edx, r15d
    mov rcx, rsp
    xor r8d, r8d
    call vm_enqueue_mt
    jmp .done
.fwd_ok:
    mov rdi, rbx
    mov esi, r15d
    mov rdx, rsp
    xor ecx, ecx
    call vm_promise_settle
    jmp .done

.already_rej:
    push r9
    mov rdi, rsp
    add rdi, 8
    call val_set_null
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea rdx, [rel s_dunder_err]
    mov ecx, 5
    lea r8, [rsp + 8]
    call vm_hobj_get
    pop r9
    test r9d, r9d
    js .fwd_err
    mov rdi, rbx
    mov esi, r9d
    mov edx, r15d
    mov rcx, rsp
    mov r8d, 1
    call vm_enqueue_mt
    jmp .done
.fwd_err:
    mov rdi, rbx
    mov esi, r15d
    mov rdx, rsp
    mov ecx, 1
    call vm_promise_settle
    jmp .done

.attach_pending:
    push r8
    push r9
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea rdx, [rel s_dunder_next_p]
    mov ecx, 8
    lea r8, [rsp + 16 + 24]
    call vm_hobj_set
    pop r9
    pop r8
    test r8d, r8d
    js .att_err
    push r9
    mov dword [rsp + 8 + VAL_TYPE], JVT_FN
    mov [rsp + 8 + VAL_DATA], r8
    mov qword [rsp + 8 + VAL_LEN], 0
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea rdx, [rel s_dunder_on_ok]
    mov ecx, 7
    lea r8, [rsp + 8]
    call vm_hobj_set
    pop r9
.att_err:
    test r9d, r9d
    js .done
    mov dword [rsp + VAL_TYPE], JVT_FN
    mov [rsp + VAL_DATA], r9
    mov qword [rsp + VAL_LEN], 0
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea rdx, [rel s_dunder_on_err]
    mov ecx, 8
    mov r8, rsp
    call vm_hobj_set

.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_exec_promise_ns(rdi=vm, rsi=pf, rdx=out_val)
; Handles Promise.resolve(v) and Promise.reject(e)
vm_exec_promise_ns:
    push rbx
    push r12
    push r13
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov rdi, rsp
    call val_set_null
    cmp qword [r12 + PF_ARGC], 1
    jb .chk_m
    mov rdi, rsp
    lea rsi, [r12 + PF_ARGS]
    call val_copy
.chk_m:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_resolve]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .chk_rej
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r13
    call vm_promise_wrap
    jmp .done
.chk_rej:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_reject]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .done
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r13
    call vm_promise_make_rejected
.done:
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; vm_await_val(rdi=vm, rsi=val_inout)
; Drains microtasks and unwraps Promise (throwing if rejected).
vm_await_val:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    mov rdi, rbx
    call vm_drain_microtasks
    cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    jne .done
    mov eax, [r12 + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .done
    imul rcx, rax, HOBJ_SIZE
    mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    test edx, OBJF_PROMISE
    jz .done
    test edx, OBJF_REJECTED
    jnz .rej
    test edx, OBJF_SELF_RESOLVE
    jnz .done
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_pv_key]
    mov ecx, 3
    mov r8, r12
    call vm_hobj_get
    jmp .done
.rej:
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_dunder_err]
    mov ecx, 5
    lea r8, [rbx + VM_THROW_VAL]
    call vm_hobj_get
    mov dword [rbx + VM_ERROR], 2
.done:
    pop r12
    pop rbx
    ret

; ============================================================================
; Phase 5 Built-in Constructor Dispatcher: vm_exec_p5_ctor(rdi=vm, rsi=pf, rdx=out_val)
; ============================================================================
vm_exec_p5_ctor:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov rax, [r12 + PF_OBJ + VAL_DATA]

    cmp rax, OBJ_PROM_RESOLVE_FN
    je .c_prom_res
    cmp rax, OBJ_PROM_REJECT_FN
    je .c_prom_rej
    cmp rax, OBJ_PROMISE_CTOR
    je .c_promise
    cmp rax, OBJ_MAP_CTOR
    je .c_map
    cmp rax, OBJ_SET_CTOR
    je .c_set
    cmp rax, OBJ_ARRAYBUF_CTOR
    je .c_arraybuf
    cmp rax, OBJ_INT32ARRAY_CTOR
    je .c_i32arr
    cmp rax, OBJ_FLOAT64ARRAY_CT
    je .c_f64arr
    cmp rax, OBJ_REGEXP_CTOR
    je .c_regexp
    cmp rax, OBJ_URL_CTOR
    je .c_url
    cmp rax, OBJ_URLSP_CTOR
    je .c_urlsp
    cmp rax, OBJ_FORMDATA_CTOR
    je .c_formdata
    cmp rax, OBJ_MUTOBS_CTOR
    je .c_mutobs
    jmp .done

.c_prom_res:
    xor ecx, ecx
    jmp .c_prom_settle
.c_prom_rej:
    mov ecx, 1
.c_prom_settle:
    push rcx
    mov rdi, rsp
    add rdi, 8
    call val_set_null
    cmp qword [r12 + PF_ARGC], 1
    jb .cps_go
    mov rdi, rsp
    add rdi, 8
    lea rsi, [r12 + PF_ARGS]
    call val_copy
.cps_go:
    pop rcx
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_EXTRA]
    mov rdx, rsp
    call vm_promise_settle
    jmp .done

.c_promise:
    ; new Promise((resolve, reject) => ...)
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    imul rcx, r14, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_PENDING
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r14
    mov qword [r13 + VAL_LEN], 0
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    jne .done
    ; Build [resolve_fn, reject_fn] args on stack [rsp..47]
    mov dword [rsp + VAL_TYPE], JVT_OBJ
    mov [rsp + VAL_EXTRA], r14d
    mov qword [rsp + VAL_DATA], OBJ_PROM_RESOLVE_FN
    mov qword [rsp + VAL_LEN], 0
    mov dword [rsp + VAL_SIZE + VAL_TYPE], JVT_OBJ
    mov [rsp + VAL_SIZE + VAL_EXTRA], r14d
    mov qword [rsp + VAL_SIZE + VAL_DATA], OBJ_PROM_REJECT_FN
    mov qword [rsp + VAL_SIZE + VAL_LEN], 0
    sub rsp, 32
    mov rdi, rbx
    mov esi, [r12 + PF_ARGS + VAL_DATA]
    lea rdx, [rsp + 32]
    mov ecx, 2
    mov r8, rsp
    call js_call_fn
    add rsp, 32
    cmp dword [rbx + VM_ERROR], 2
    jne .done
    mov dword [rbx + VM_ERROR], 0
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rbx + VM_THROW_VAL]
    mov ecx, 1
    call vm_promise_settle
    jmp .done

.c_map:
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov r15d, eax
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    imul rcx, r14, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_MAP
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r14
    jmp .done

.c_set:
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    imul rcx, r14, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_SET
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r14
    jmp .done

.c_arraybuf:
    xor r14, r14
    cmp qword [r12 + PF_ARGC], 1
    jb .ab_alloc
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    test rax, rax
    js .ab_alloc
    cmp rax, 16777216
    ja .done
    mov r14, rax
.ab_alloc:
    mov r15, r14
    test r15, r15
    jnz .ab_szok
    mov r15d, 8
.ab_szok:
    cmp r15, 16384
    ja .ab_mm
    mov rdi, rbx
    mov rsi, r15
    call vm_arena_alloc
    test rax, rax
    jz .done
    push rax
    mov rdi, rax
    mov rsi, r15
    call mem_zero
    pop rax
    jmp .ab_obj
.ab_mm:
    mov rdi, rbx
    mov rsi, r15
    call vm_mmap_alloc
    test rax, rax
    jz .done
.ab_obj:
    mov r15, rax                ; buf ptr
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    imul rcx, rax, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ARRAYBUF
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], r14
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], rax
    jmp .done

.c_i32arr:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov ecx, 1                  ; kind 1 = Int32Array
    call vm_exec_typed_ctor
    jmp .done

.c_f64arr:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov ecx, 2                  ; kind 2 = Float64Array
    call vm_exec_typed_ctor
    jmp .done

.c_regexp:
    ; new RegExp(pat, flags)
    lea r14, [rel s_empty_str]
    xor r15, r15
    xor ecx, ecx                ; flags bitmask
    cmp qword [r12 + PF_ARGC], 1
    jb .crx_mk
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp]
    lea rcx, [rsp + 8]
    call val_to_str
    mov r14, [rsp]
    mov r15, [rsp + 8]
    xor ecx, ecx
    cmp qword [r12 + PF_ARGC], 2
    jb .crx_mk
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    lea rdx, [rsp + 16]
    lea rcx, [rsp + 24]
    call val_to_str
    mov r8, [rsp + 16]
    mov r9, [rsp + 24]
    xor ecx, ecx
    xor r10, r10
.crx_fl:
    cmp r10, r9
    jae .crx_mk
    mov al, [r8 + r10]
    cmp al, 'i'
    jne .crx_fg
    or ecx, 1
.crx_fg:
    cmp al, 'g'
    jne .crx_fn
    or ecx, 2
.crx_fn:
    inc r10
    jmp .crx_fl
.crx_mk:
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r15
    mov r8, r13
    call vm_regexp_new
    jmp .done

.c_url:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call vm_exec_url_ctor
    jmp .done

.c_urlsp:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call vm_exec_urlsp_ctor
    jmp .done

.c_formdata:
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov r15d, eax
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    imul rcx, r14, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_FORMDATA
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r14
    jmp .done

.c_mutobs:
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    mov r15d, -1
    cmp qword [r12 + PF_ARGC], 1
    jb .cmo_st
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    jne .cmo_st
    mov r15d, [r12 + PF_ARGS + VAL_DATA]
.cmo_st:
    imul rcx, r14, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_MUTOBS
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], -1
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r14

.done:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; ES6 Classes, extends, new, this, super
; ============================================================================

; js_parse_class_stmt(rdi=vm)
; Parses: class Name [extends Base] { constructor(...) { ... } method(...) { ... } }
js_parse_class_stmt:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..23]=tmp_val, [rsp+24]=name_ptr, [rsp+32]=name_len, [rsp+40]=cls_id, [rsp+48]=proto_id,
    ; [rsp+56]=mname_ptr, [rsp+64]=mname_len, [rsp+72]=is_async
    sub rsp, 88
    mov rbx, rdi

    mov rdi, rbx
    call js_lex_next            ; consume 'class'
    cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    jne .bad
    mov rax, [rbx + VM_TOK_PTR]
    mov [rsp + 24], rax
    mov rax, [rbx + VM_TOK_LEN]
    mov [rsp + 32], rax
    mov rdi, rbx
    call js_lex_next

    ; Allocate cls HOBJ & proto HOBJ (unless skipping)
    mov dword [rsp + 40], -1
    mov dword [rsp + 48], -1
    cmp dword [rbx + VM_SKIPPING], 0
    jne .chk_ext
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov [rsp + 40], eax
    imul rcx, rax, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_CLASS
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov [rsp + 48], eax
    ; cls.prototype = proto
    mov dword [rsp + VAL_TYPE], JVT_HOBJ
    mov [rsp + VAL_DATA], rax
    mov qword [rsp + VAL_LEN], 0
    mov rdi, rbx
    mov esi, [rsp + 40]
    lea rdx, [rel s_prototype]
    mov ecx, 9
    mov r8, rsp
    call vm_hobj_set

.chk_ext:
    cmp dword [rbx + VM_TOK_KIND], KW_EXTENDS
    jne .expect_lbrace
    mov rdi, rbx
    call js_lex_next
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_primary
    cmp dword [rbx + VM_SKIPPING], 0
    jne .expect_lbrace
    cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    jne .expect_lbrace
    ; cls.__super__ = Base
    mov rdi, rbx
    mov esi, [rsp + 40]
    lea rdx, [rel s_dunder_super]
    mov ecx, 9
    mov r8, rsp
    call vm_hobj_set
    ; Link proto.__proto__ = Base.prototype
    mov esi, [rsp + VAL_DATA]
    mov rdi, rbx
    lea rdx, [rel s_prototype]
    mov ecx, 9
    mov r8, rsp
    call vm_hobj_get
    test eax, eax
    jz .expect_lbrace
    mov rdi, rbx
    mov esi, [rsp + 48]
    lea rdx, [rel s_dunder_proto]
    mov ecx, 9
    mov r8, rsp
    call vm_hobj_set

.expect_lbrace:
    mov rdi, rbx
    mov esi, TOK_LBRACE
    call js_expect
    test eax, eax
    jz .done

.m_loop:
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_TOK_KIND], TOK_RBRACE
    je .m_end
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .bad
    cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    jne .m_chk_async
    mov rdi, rbx
    call js_lex_next
    jmp .m_loop

.m_chk_async:
    mov dword [rsp + 72], 0
    cmp dword [rbx + VM_TOK_KIND], KW_ASYNC
    jne .m_name
    mov dword [rsp + 72], 1
    mov rdi, rbx
    call js_lex_next

.m_name:
    mov eax, [rbx + VM_TOK_KIND]
    cmp eax, TOK_IDENT
    je .m_got_name
    cmp eax, KW_LET
    jb .bad
    cmp eax, KW_AWAIT
    ja .bad
.m_got_name:
    mov rax, [rbx + VM_TOK_PTR]
    mov [rsp + 56], rax
    mov rax, [rbx + VM_TOK_LEN]
    mov [rsp + 64], rax
    mov rdi, rbx
    call js_lex_next

    ; Parse method as function literal starting at '('
    mov rdi, rbx
    mov rsi, rsp
    xor edx, edx
    call js_parse_func_lit
    cmp dword [rbx + VM_ERROR], 0
    jne .done
    cmp dword [rbx + VM_SKIPPING], 0
    jne .m_loop
    cmp dword [rsp + VAL_TYPE], JVT_FN
    jne .m_loop

    cmp dword [rsp + 72], 0
    je .m_store
    mov eax, [rsp + VAL_DATA]
    imul rax, FN_SIZE
    or dword [rbx + VM_FUNCS_OFF + rax + FN_FLAGS], FN_FLAG_ASYNC

.m_store:
    ; Check if method name == "constructor"
    mov rdi, [rsp + 56]
    mov rsi, [rsp + 64]
    lea rdx, [rel s_constructor]
    mov ecx, 11
    call str_eq
    test eax, eax
    jz .m_proto
    mov rdi, rbx
    mov esi, [rsp + 40]
    lea rdx, [rel s_dunder_ctor]
    mov ecx, 8
    mov r8, rsp
    call vm_hobj_set
    jmp .m_loop
.m_proto:
    mov rdi, rbx
    mov esi, [rsp + 48]
    mov rdx, [rsp + 56]
    mov rcx, [rsp + 64]
    mov r8, rsp
    call vm_hobj_set
    jmp .m_loop

.m_end:
    mov rdi, rbx
    call js_lex_next            ; consume '}'
    cmp dword [rbx + VM_SKIPPING], 0
    jne .done
    ; Declare variable ClassName = cls_hobj
    mov dword [rsp + VAL_TYPE], JVT_HOBJ
    mov eax, [rsp + 40]
    mov [rsp + VAL_DATA], rax
    mov qword [rsp + VAL_LEN], 0
    mov rdi, rbx
    mov rsi, [rsp + 24]
    mov rdx, [rsp + 32]
    mov rcx, rsp
    call vm_decl_var
    jmp .done

.bad:
    mov rdi, rbx
    lea rsi, [rel err_unexpected]
    call vm_set_error
.done:
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_instantiate_class(rdi=vm, rsi=pf, rdx=out_val)
vm_instantiate_class:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..23]=saved_this, [rsp+24..47]=tmp_val, [rsp+48..71]=ctor_val, [rsp+72]=saved_ctor, [rsp+80]=inst_id
    sub rsp, 96
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    mov r14d, [r12 + PF_OBJ + VAL_DATA] ; cls_id
    cmp r14d, VM_MAX_OBJS
    jae .done
    imul rax, r14, HOBJ_SIZE
    test dword [rbx + VM_OBJS_OFF + rax + HOBJ_FLAGS], OBJF_CLASS
    jz .done

    ; Allocate instance HOBJ
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r15d, eax               ; inst_id
    mov [rsp + 80], eax

    ; Link inst.__proto__ = cls.prototype
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_prototype]
    mov ecx, 9
    lea r8, [rsp + 24]
    call vm_hobj_get
    test eax, eax
    jz .find_ctor
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rel s_dunder_proto]
    mov ecx, 9
    lea r8, [rsp + 24]
    call vm_hobj_set

.find_ctor:
    ; Walk cls -> __super__ chain to find __ctor__
    mov eax, r14d
    mov r9d, 8
.fc_l:
    push rax
    push r9
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_dunder_ctor]
    mov ecx, 8
    lea r8, [rsp + 16 + 48]
    call vm_hobj_get
    pop r9
    pop rcx
    test eax, eax
    jnz .run_ctor
    dec r9d
    jz .ret_inst
    push r9
    mov rdi, rbx
    mov esi, ecx
    lea rdx, [rel s_dunder_super]
    mov ecx, 9
    lea r8, [rsp + 8 + 24]
    call vm_hobj_get
    pop r9
    test eax, eax
    jz .ret_inst
    cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    jne .ret_inst
    mov eax, [rsp + 24 + VAL_DATA]
    jmp .fc_l

.run_ctor:
    cmp dword [rsp + 48 + VAL_TYPE], JVT_FN
    jne .ret_inst
    ; Save VM_THIS_VAL & VM_CUR_CTOR
    mov rdi, rsp
    lea rsi, [rbx + VM_THIS_VAL]
    call val_copy
    mov eax, [rbx + VM_CUR_CTOR]
    mov [rsp + 72], eax

    ; Bind this = inst, VM_CUR_CTOR = cls_id (ecx)
    mov dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_HOBJ
    mov [rbx + VM_THIS_VAL + VAL_DATA], r15
    mov qword [rbx + VM_THIS_VAL + VAL_LEN], 0
    mov [rbx + VM_CUR_CTOR], ecx

    mov rdi, rbx
    mov esi, [rsp + 48 + VAL_DATA]
    lea rdx, [r12 + PF_ARGS]
    mov ecx, [r12 + PF_ARGC]
    lea r8, [rsp + 24]
    call js_call_fn

    ; Restore VM_THIS_VAL & VM_CUR_CTOR
    lea rdi, [rbx + VM_THIS_VAL]
    mov rsi, rsp
    call val_copy
    mov eax, [rsp + 72]
    mov [rbx + VM_CUR_CTOR], eax

.ret_inst:
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov eax, [rsp + 80]
    mov [r13 + VAL_DATA], rax
    mov qword [r13 + VAL_LEN], 0

.done:
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_instantiate_fn(rdi=vm, rsi=pf, rdx=out_val)
; Handles `new Fn(args...)` for classic function constructors!
vm_instantiate_fn:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 56                 ; [rsp..23]=saved_this, [rsp+24..47]=ret_tmp
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax

    mov rdi, rsp
    lea rsi, [rbx + VM_THIS_VAL]
    call val_copy
    mov dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_HOBJ
    mov [rbx + VM_THIS_VAL + VAL_DATA], r14
    mov qword [rbx + VM_THIS_VAL + VAL_LEN], 0

    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea rdx, [r12 + PF_ARGS]
    mov ecx, [r12 + PF_ARGC]
    lea r8, [rsp + 24]
    call js_call_fn

    lea rdi, [rbx + VM_THIS_VAL]
    mov rsi, rsp
    call val_copy

    cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    je .ret_explicit
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r14
    mov qword [r13 + VAL_LEN], 0
    jmp .done
.ret_explicit:
    mov rdi, r13
    lea rsi, [rsp + 24]
    call val_copy
.done:
    add rsp, 56
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_call_super(rdi=vm, rsi=out_val)
; Handles `super(args...)` and `super.method(args...)`!
vm_call_super:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..191]=args[8], [rsp+192..215]=tmp1, [rsp+216..239]=tmp2, [rsp+240]=argc, [rsp+248]=saved_ctor
    sub rsp, 264
    mov rbx, rdi
    mov r12, rsi
    mov rdi, r12
    call val_set_null

    mov rdi, rbx
    call js_lex_next            ; consume 'super'

    ; Look up parent class from VM_CUR_CTOR.__super__
    mov r13d, -1                ; super_cls_id
    mov eax, [rbx + VM_CUR_CTOR]
    test eax, eax
    js .parse_kind
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_dunder_super]
    mov ecx, 9
    lea r8, [rsp + 192]
    call vm_hobj_get
    test eax, eax
    jz .parse_kind
    cmp dword [rsp + 192 + VAL_TYPE], JVT_HOBJ
    jne .parse_kind
    mov r13d, [rsp + 192 + VAL_DATA]

.parse_kind:
    cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    je .super_ctor
    cmp dword [rbx + VM_TOK_KIND], TOK_DOT
    jne .done
    ; super.method(args...)
    mov rdi, rbx
    call js_lex_next
    mov r14, [rbx + VM_TOK_PTR]
    mov r15, [rbx + VM_TOK_LEN]
    mov rdi, rbx
    call js_lex_next
    cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    jne .done
    call .parse_sargs
    cmp dword [rbx + VM_SKIPPING], 0
    jne .done
    test r13d, r13d
    js .done
    ; Get super_cls.prototype -> method
    mov rdi, rbx
    mov esi, r13d
    lea rdx, [rel s_prototype]
    mov ecx, 9
    lea r8, [rsp + 192]
    call vm_hobj_get
    test eax, eax
    jz .done
    mov rdi, rbx
    mov esi, [rsp + 192 + VAL_DATA]
    mov rdx, r14
    mov rcx, r15
    lea r8, [rsp + 216]
    call vm_hobj_get
    test eax, eax
    jz .done
    cmp dword [rsp + 216 + VAL_TYPE], JVT_FN
    jne .done
    mov eax, [rbx + VM_CUR_CTOR]
    mov [rsp + 248], eax
    mov [rbx + VM_CUR_CTOR], r13d
    mov rdi, rbx
    mov esi, [rsp + 216 + VAL_DATA]
    mov rdx, rsp
    mov ecx, [rsp + 240]
    mov r8, r12
    call js_call_fn
    mov eax, [rsp + 248]
    mov [rbx + VM_CUR_CTOR], eax
    jmp .done

.super_ctor:
    call .parse_sargs
    cmp dword [rbx + VM_SKIPPING], 0
    jne .done
    test r13d, r13d
    js .done
    mov rdi, rbx
    mov esi, r13d
    lea rdx, [rel s_dunder_ctor]
    mov ecx, 8
    lea r8, [rsp + 216]
    call vm_hobj_get
    test eax, eax
    jz .done
    cmp dword [rsp + 216 + VAL_TYPE], JVT_FN
    jne .done
    mov eax, [rbx + VM_CUR_CTOR]
    mov [rsp + 248], eax
    mov [rbx + VM_CUR_CTOR], r13d
    mov rdi, rbx
    mov esi, [rsp + 216 + VAL_DATA]
    mov rdx, rsp
    mov ecx, [rsp + 240]
    mov r8, r12
    call js_call_fn
    mov eax, [rsp + 248]
    mov [rbx + VM_CUR_CTOR], eax
    jmp .done

.parse_sargs:
    mov rdi, rbx
    call js_lex_next            ; consume '('
    mov qword [rsp + 8 + 240], 0
.psa_l:
    cmp dword [rbx + VM_ERROR], 0
    jne .psa_r
    cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    je .psa_e
    cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    je .psa_r
    mov rax, [rsp + 8 + 240]
    cmp rax, FN_MAX_PARAMS
    jae .psa_skip
    imul rcx, rax, VAL_SIZE
    lea rsi, [rsp + 8 + rcx]
    mov rdi, rbx
    call js_parse_assign
    inc qword [rsp + 8 + 240]
    jmp .psa_c
.psa_skip:
    sub rsp, 24
    mov rdi, rbx
    mov rsi, rsp
    call js_parse_assign
    add rsp, 24
.psa_c:
    cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    jne .psa_l
    mov rdi, rbx
    call js_lex_next
    jmp .psa_l
.psa_e:
    mov rdi, rbx
    call js_lex_next
.psa_r:
    ret

.done:
    add rsp, 264
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Map & Set Methods
; ============================================================================

; vm_exec_map_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_map_method:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx                ; HOBJ*
    mov r15d, [r14 + HOBJ_EXTRA] ; keys arr_id
    mov [rsp], r15d
    mov eax, [r14 + HOBJ_EXTRA2] ; vals arr_id
    mov [rsp + 4], eax

    ; .set(k, v)
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_set]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .m_get
    cmp qword [r12 + PF_ARGC], 2
    jb .ret_self
    ; Search existing key
    mov eax, [rsp]
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    xor r9d, r9d
.ms_find:
    cmp r9d, [r8 + HARR_LEN]
    jae .ms_add
    imul rax, r9, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    lea rsi, [r12 + PF_ARGS]
    push r8
    push r9
    call vm_val_eq
    pop r9
    pop r8
    test eax, eax
    jnz .ms_upd
    inc r9d
    jmp .ms_find
.ms_upd:
    mov rdi, rbx
    mov esi, [rsp + 4]
    mov edx, r9d
    lea rcx, [r12 + PF_ARGS + VAL_SIZE]
    call vm_harr_set
    jmp .ret_self
.ms_add:
    mov rdi, rbx
    mov esi, [rsp]
    lea rdx, [r12 + PF_ARGS]
    call vm_harr_push
    mov rdi, rbx
    mov esi, [rsp + 4]
    lea rdx, [r12 + PF_ARGS + VAL_SIZE]
    call vm_harr_push
.ret_self:
    mov rdi, r13
    lea rsi, [r12 + PF_OBJ]
    call val_copy
    jmp .done

.m_get:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_get]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .m_has
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    mov eax, [rsp]
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    xor r9d, r9d
.mg_l:
    cmp r9d, [r8 + HARR_LEN]
    jae .done
    imul rax, r9, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    lea rsi, [r12 + PF_ARGS]
    push r8
    push r9
    call vm_val_eq
    pop r9
    pop r8
    test eax, eax
    jnz .mg_hit
    inc r9d
    jmp .mg_l
.mg_hit:
    mov rdi, rbx
    mov esi, [rsp + 4]
    mov edx, r9d
    mov rcx, r13
    call vm_harr_get
    jmp .done

.m_has:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_has]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .m_del
    xor r10d, r10d
    cmp qword [r12 + PF_ARGC], 1
    jb .mh_ret
    mov eax, [rsp]
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    xor r9d, r9d
.mh_l:
    cmp r9d, [r8 + HARR_LEN]
    jae .mh_ret
    imul rax, r9, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    lea rsi, [r12 + PF_ARGS]
    push r8
    push r9
    call vm_val_eq
    pop r9
    pop r8
    test eax, eax
    jnz .mh_yes
    inc r9d
    jmp .mh_l
.mh_yes:
    mov r10d, 1
.mh_ret:
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov [r13 + VAL_DATA], r10
    jmp .done

.m_del:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_delete]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .m_clr
    xor r10d, r10d
    cmp qword [r12 + PF_ARGC], 1
    jb .md_ret
    mov eax, [rsp]
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    xor r9d, r9d
.md_l:
    cmp r9d, [r8 + HARR_LEN]
    jae .md_ret
    imul rax, r9, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    lea rsi, [r12 + PF_ARGS]
    push r8
    push r9
    call vm_val_eq
    pop r9
    pop r8
    test eax, eax
    jnz .md_rm
    inc r9d
    jmp .md_l
.md_rm:
    mov r10d, 1
    ; Shift elements [r9+1..len-1] left by 1 in both keys & vals
    mov ecx, [r8 + HARR_LEN]
    dec ecx
    mov [r8 + HARR_LEN], ecx
    mov eax, [rsp + 4]
    shl rax, 5
    lea r11, [rbx + VM_ARRS_OFF + rax]
    mov [r11 + HARR_LEN], ecx
.md_sh:
    cmp r9d, ecx
    jae .md_ret
    lea edx, [r9d + 1]
    imul rax, r9, VAL_SIZE
    imul r15, rdx, VAL_SIZE
    push rcx
    push r8
    push r9
    push r10
    push r11
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    mov rsi, [r8 + HARR_DATA]
    add rsi, r15
    call val_copy
    mov r11, [rsp]
    mov r9, [rsp + 16]
    lea edx, [r9d + 1]
    imul rax, r9, VAL_SIZE
    imul r15, rdx, VAL_SIZE
    mov rdi, [r11 + HARR_DATA]
    add rdi, rax
    mov rsi, [r11 + HARR_DATA]
    add rsi, r15
    call val_copy
    pop r11
    pop r10
    pop r9
    pop r8
    pop rcx
    inc r9d
    jmp .md_sh
.md_ret:
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov [r13 + VAL_DATA], r10
    jmp .done

.m_clr:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_clear]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .done
    mov eax, [rsp]
    shl rax, 5
    mov dword [rbx + VM_ARRS_OFF + rax + HARR_LEN], 0
    mov eax, [rsp + 4]
    shl rax, 5
    mov dword [rbx + VM_ARRS_OFF + rax + HARR_LEN], 0

.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_exec_set_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_set_method:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, [rcx + HOBJ_EXTRA] ; items arr_id

    ; .add(v)
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_add]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .s_has
    cmp qword [r12 + PF_ARGC], 1
    jb .ret_self
    mov rax, r14
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    xor r9d, r9d
.sa_l:
    cmp r9d, [r8 + HARR_LEN]
    jae .sa_push
    imul rax, r9, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    lea rsi, [r12 + PF_ARGS]
    push r8
    push r9
    call vm_val_eq
    pop r9
    pop r8
    test eax, eax
    jnz .ret_self
    inc r9d
    jmp .sa_l
.sa_push:
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [r12 + PF_ARGS]
    call vm_harr_push
.ret_self:
    mov rdi, r13
    lea rsi, [r12 + PF_OBJ]
    call val_copy
    jmp .done

.s_has:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_has]
    mov ecx, 3
    call str_eq
    test eax, eax
    jz .s_del
    xor r10d, r10d
    cmp qword [r12 + PF_ARGC], 1
    jb .sh_ret
    mov rax, r14
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    xor r9d, r9d
.sh_l:
    cmp r9d, [r8 + HARR_LEN]
    jae .sh_ret
    imul rax, r9, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    lea rsi, [r12 + PF_ARGS]
    push r8
    push r9
    call vm_val_eq
    pop r9
    pop r8
    test eax, eax
    jnz .sh_yes
    inc r9d
    jmp .sh_l
.sh_yes:
    mov r10d, 1
.sh_ret:
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov [r13 + VAL_DATA], r10
    jmp .done

.s_del:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_delete]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .s_clr
    xor r10d, r10d
    cmp qword [r12 + PF_ARGC], 1
    jb .sd_ret
    mov rax, r14
    shl rax, 5
    lea r8, [rbx + VM_ARRS_OFF + rax]
    xor r9d, r9d
.sd_l:
    cmp r9d, [r8 + HARR_LEN]
    jae .sd_ret
    imul rax, r9, VAL_SIZE
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    lea rsi, [r12 + PF_ARGS]
    push r8
    push r9
    call vm_val_eq
    pop r9
    pop r8
    test eax, eax
    jnz .sd_rm
    inc r9d
    jmp .sd_l
.sd_rm:
    mov r10d, 1
    mov ecx, [r8 + HARR_LEN]
    dec ecx
    mov [r8 + HARR_LEN], ecx
.sd_sh:
    cmp r9d, ecx
    jae .sd_ret
    lea edx, [r9d + 1]
    imul rax, r9, VAL_SIZE
    imul r15, rdx, VAL_SIZE
    push rcx
    push r8
    push r9
    push r10
    mov rdi, [r8 + HARR_DATA]
    add rdi, rax
    mov rsi, [r8 + HARR_DATA]
    add rsi, r15
    call val_copy
    pop r10
    pop r9
    pop r8
    pop rcx
    inc r9d
    jmp .sd_sh
.sd_ret:
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov [r13 + VAL_DATA], r10
    jmp .done

.s_clr:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_clear]
    mov ecx, 5
    call str_eq
    test eax, eax
    jz .done
    mov rax, r14
    shl rax, 5
    mov dword [rbx + VM_ARRS_OFF + rax + HARR_LEN], 0

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Typed Arrays Constructor: vm_exec_typed_ctor(rdi=vm, rsi=pf, rdx=out_val, ecx=kind)
; kind: 0=Uint8Array (1B), 1=Int32Array (4B), 2=Float64Array (8B)
; Supports: (len), (ArrayBuffer[, byteOff, len]), (JVT_BYTES[, off, len]), (JVT_ARR)
; ============================================================================
vm_exec_typed_ctor:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, ecx               ; kind (0, 1, 2) -> shift = 0, 2, 3
    cmp qword [r12 + PF_ARGC], 1
    jb .done

    ; Check ArrayBuffer argument
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    jne .chk_bytes
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .done
    imul rcx, rax, HOBJ_SIZE
    test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ARRAYBUF
    jz .done
    mov r8, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]   ; data ptr
    mov r9, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]  ; byteLength
    jmp .view_buf

.chk_bytes:
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_BYTES
    jne .chk_arr
    mov r8, [r12 + PF_ARGS + VAL_DATA]
    mov r9, [r12 + PF_ARGS + VAL_LEN]
.view_buf:
    xor r10, r10
    cmp qword [r12 + PF_ARGC], 2
    jb .vb_ok
    push r8
    push r9
    lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    pop r9
    pop r8
    mov r10, rax
    test r10, r10
    jns .vb_o
    xor r10, r10
.vb_o:
    cmp r10, r9
    cmova r10, r9
    sub r9, r10
    cmp qword [r12 + PF_ARGC], 3
    jb .vb_ok
    push r8
    push r9
    push r10
    lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    pop r10
    pop r9
    pop r8
    test rax, rax
    js .vb_ok
    cmp r14d, 1
    jne .vb_sh2
    shl rax, 2
    jmp .vb_lchk
.vb_sh2:
    cmp r14d, 2
    jne .vb_lchk
    shl rax, 3
.vb_lchk:
    cmp rax, r9
    cmovb r9, rax
.vb_ok:
    mov dword [r13 + VAL_TYPE], JVT_BYTES
    mov [r13 + VAL_EXTRA], r14d
    lea rax, [r8 + r10]
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], r9
    jmp .done

.chk_arr:
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    jne .from_len
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp eax, VM_MAX_ARRS
    jae .done
    shl rax, 5
    mov r15d, [rbx + VM_ARRS_OFF + rax + HARR_LEN] ; elem count
    mov r8, r15
    cmp r14d, 1
    jne .fa_sh2
    shl r8, 2
    jmp .fa_alloc
.fa_sh2:
    cmp r14d, 2
    jne .fa_alloc
    shl r8, 3
.fa_alloc:
    mov rsi, r8
    test rsi, rsi
    jnz .fa_szok
    mov esi, 8
.fa_szok:
    push r8
    mov rdi, rbx
    call vm_arena_alloc
    pop r8
    test rax, rax
    jz .done
    mov r9, rax                 ; dst ptr
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    shl rax, 5
    mov r10, [rbx + VM_ARRS_OFF + rax + HARR_DATA]
    xor r11d, r11d
.fa_cp:
    cmp r11d, r15d
    jae .fa_ret
    imul rcx, r11, VAL_SIZE
    lea rdi, [r10 + rcx]
    push r8
    push r9
    push r10
    push r11
    cmp r14d, 2
    je .fa_f64
    call val_to_int
    pop r11
    pop r10
    pop r9
    pop r8
    cmp r14d, 1
    je .fa_i32
    mov [r9 + r11], al
    jmp .fa_n
.fa_i32:
    mov [r9 + r11 * 4], eax
    jmp .fa_n
.fa_f64:
    call val_to_f64
    pop r11
    pop r10
    pop r9
    pop r8
    movsd [r9 + r11 * 8], xmm0
.fa_n:
    inc r11d
    jmp .fa_cp
.fa_ret:
    mov dword [r13 + VAL_TYPE], JVT_BYTES
    mov [r13 + VAL_EXTRA], r14d
    mov [r13 + VAL_DATA], r9
    mov [r13 + VAL_LEN], r8
    jmp .done

.from_len:
    lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp rax, 1
    jl .done
    cmp r14d, 1
    jne .fl_sh2
    shl rax, 2
    jmp .fl_cap
.fl_sh2:
    cmp r14d, 2
    jne .fl_cap
    shl rax, 3
.fl_cap:
    cmp rax, 16777216
    ja .done
    mov r15, rax                ; byteLength
    cmp r15, 16384
    ja .fl_mm
    mov rdi, rbx
    mov rsi, r15
    call vm_arena_alloc
    test rax, rax
    jz .done
    push rax
    mov rdi, rax
    mov rsi, r15
    call mem_zero
    pop rax
    jmp .fl_ret
.fl_mm:
    mov rdi, rbx
    mov rsi, r15
    call vm_mmap_alloc
    test rax, rax
    jz .done
.fl_ret:
    mov dword [r13 + VAL_TYPE], JVT_BYTES
    mov [r13 + VAL_EXTRA], r14d
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], r15

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; RegExp Integration (wired directly to src/js/regex.asm)
; ============================================================================

; vm_regexp_new(rdi=vm, rsi=pat_ptr, rdx=pat_len, ecx=flags_mask, r8=out_val)
vm_regexp_new:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, ecx
    mov r15, r8

    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call vm_arena_strdup
    mov [rsp + 24], rax         ; dup pat ptr

    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov [rsp + 32], eax         ; obj_id
    imul rcx, rax, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_REGEXP
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r14

    ; Set .source = pat
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov rax, [rsp + 24]
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], r13
    mov rdi, rbx
    mov esi, [rsp + 32]
    lea rdx, [rel s_source]
    mov ecx, 6
    mov r8, rsp
    call vm_hobj_set

    ; Build flags string ("", "i", "g", "gi")
    xor ecx, ecx
    test r14d, 2
    jz .rf_i
    mov byte [rsp + 40 + rcx], 'g'
    inc ecx
.rf_i:
    test r14d, 1
    jz .rf_set
    mov byte [rsp + 40 + rcx], 'i'
    inc ecx
.rf_set:
    mov byte [rsp + 40 + rcx], 0
    push rcx
    mov rdi, rbx
    lea rsi, [rsp + 8 + 40]
    mov rdx, rcx
    call vm_arena_strdup
    pop rcx
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rcx
    mov rdi, rbx
    mov esi, [rsp + 32]
    lea rdx, [rel s_flags]
    mov ecx, 5
    mov r8, rsp
    call vm_hobj_set

    mov dword [r15 + VAL_TYPE], JVT_HOBJ
    mov eax, [rsp + 32]
    mov [r15 + VAL_DATA], rax
    mov qword [r15 + VAL_LEN], 0

.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_exec_regexp_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_regexp_method:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 48                 ; [rsp..23]=src_val, [rsp+24]=sp, [rsp+32]=sl
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_test]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .done

    ; Get .source
    mov rdi, rbx
    mov esi, [r12 + PF_OBJ + VAL_DATA]
    lea rdx, [rel s_source]
    mov ecx, 6
    mov r8, rsp
    call vm_hobj_get
    test eax, eax
    jz .ret_false

    lea rax, [rel s_empty_str]
    mov [rsp + 24], rax
    mov qword [rsp + 32], 0
    cmp qword [r12 + PF_ARGC], 1
    jb .call_rt
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 24]
    lea rcx, [rsp + 32]
    call val_to_str
.call_rt:
    mov rdi, [rsp + VAL_DATA]
    mov esi, [rsp + VAL_LEN]
    mov rdx, [r14 + HOBJ_EXTRA]
    mov rcx, [rsp + 24]
    mov r8d, [rsp + 32]
    call regex_test
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov [r13 + VAL_DATA], rax
    jmp .done
.ret_false:
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov qword [r13 + VAL_DATA], 0
.done:
    add rsp, 48
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_str_match(rdi=vm, rsi=pf, rdx=out_val)
vm_str_match:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..23]=pat_val, [rsp+24..55]=starts[8], [rsp+56..87]=ends[8],
    ; [rsp+88]=flags, [rsp+96]=st_out, [rsp+100]=en_out, [rsp+104]=arr_id, [rsp+112]=off
    sub rsp, 128
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    cmp qword [r12 + PF_ARGC], 1
    jb .done

    ; Extract pattern & flags from RegExp HOBJ or string
    mov qword [rsp + 88], 0
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    jne .pat_str
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .done
    imul rcx, rax, HOBJ_SIZE
    test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_REGEXP
    jz .pat_str
    mov rdx, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    mov [rsp + 88], rdx
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_source]
    mov ecx, 6
    mov r8, rsp
    call vm_hobj_get
    jmp .do_match
.pat_str:
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + VAL_DATA]
    lea rcx, [rsp + VAL_LEN]
    call val_to_str

.do_match:
    test qword [rsp + 88], 2    ; global flag 'g'?
    jnz .global_match

    ; Single match with captures
    lea rax, [rsp + 100]
    push rax
    mov rdi, [rsp + 8 + VAL_DATA]
    mov esi, [rsp + 8 + VAL_LEN]
    mov rdx, [rsp + 8 + 88]
    mov rcx, [r12 + PF_OBJ + VAL_DATA]
    mov r8d, [r12 + PF_OBJ + VAL_LEN]
    lea r9, [rsp + 8 + 96]
    call regex_find
    add rsp, 8
    test eax, eax
    jz .done                    ; returns null on no match!

    lea rdi, [rsp + 24]
    lea rsi, [rsp + 56]
    call regex_get_captures
    mov r14d, eax               ; grp_cnt
    mov rdi, rbx
    mov esi, r14d
    call vm_harr_new
    test eax, eax
    js .done
    mov [rsp + 104], eax
    mov dword [r13 + VAL_TYPE], JVT_ARR
    mov [r13 + VAL_DATA], rax

    xor r15d, r15d
.cap_l:
    cmp r15d, r14d
    jae .done
    mov eax, [rsp + 24 + r15*4] ; start
    mov ecx, [rsp + 56 + r15*4] ; end
    sub rsp, 32
    mov rdi, rsp
    call val_set_null
    test eax, eax
    js .cap_push
    cmp ecx, eax
    jb .cap_push
    sub ecx, eax
    mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add rsi, rax
    mov edx, ecx
    push rcx
    mov rdi, rbx
    call vm_arena_strdup
    pop rcx
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rcx
.cap_push:
    mov rdi, rbx
    mov esi, [rsp + 32 + 104]
    mov rdx, rsp
    call vm_harr_push
    add rsp, 32
    inc r15d
    jmp .cap_l

.global_match:
    mov dword [rsp + 104], -1   ; arr_id (allocated on first match)
    mov qword [rsp + 112], 0    ; off = 0
.gm_l:
    mov r14, [rsp + 112]
    cmp r14, [r12 + PF_OBJ + VAL_LEN]
    ja .gm_done
    lea rax, [rsp + 100]
    push rax
    mov rdi, [rsp + 8 + VAL_DATA]
    mov esi, [rsp + 8 + VAL_LEN]
    mov rdx, [rsp + 8 + 88]
    mov rcx, [r12 + PF_OBJ + VAL_DATA]
    add rcx, r14
    mov r8, [r12 + PF_OBJ + VAL_LEN]
    sub r8, r14
    lea r9, [rsp + 8 + 96]
    call regex_find
    add rsp, 8
    test eax, eax
    jz .gm_done
    cmp dword [rsp + 104], 0
    jge .gm_have_arr
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov [rsp + 104], eax
    mov dword [r13 + VAL_TYPE], JVT_ARR
    mov [r13 + VAL_DATA], rax
.gm_have_arr:
    mov eax, [rsp + 96]
    mov ecx, [rsp + 100]
    mov edx, ecx
    sub edx, eax
    mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add rsi, r14
    add rsi, rax
    push rcx
    push rdx
    mov rdi, rbx
    call vm_arena_strdup
    pop rdx
    pop rcx
    sub rsp, 32
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rdx
    mov rdi, rbx
    mov esi, [rsp + 32 + 104]
    mov rdx, rsp
    call vm_harr_push
    add rsp, 32
    ; Advance off
    mov eax, [rsp + 96]
    mov ecx, [rsp + 100]
    cmp ecx, eax
    ja .gm_adv
    inc ecx
.gm_adv:
    add [rsp + 112], rcx
    jmp .gm_l
.gm_done:

.done:
    add rsp, 128
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_str_replace(rdi=vm, rsi=pf, rdx=out_val)
vm_str_replace:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..4095]=out_buf, [rsp+4096..4119]=pat_val, [rsp+4120]=repl_ptr, [rsp+4128]=repl_len, [rsp+4136]=flags
    sub rsp, 4160
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    ; Default: return original string
    mov rdi, r13
    lea rsi, [r12 + PF_OBJ]
    call val_copy
    cmp qword [r12 + PF_ARGC], 2
    jb .done

    ; Get replacement string
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    lea rdx, [rsp + 4120]
    lea rcx, [rsp + 4128]
    call val_to_str

    ; Check if arg0 is RegExp HOBJ
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    jne .plain_replace
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .plain_replace
    imul rcx, rax, HOBJ_SIZE
    test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_REGEXP
    jz .plain_replace
    mov rdx, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    mov [rsp + 4136], rdx
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_source]
    mov ecx, 6
    lea r8, [rsp + 4096]
    call vm_hobj_get

    ; Call regex_replace(pat, pat_len, flags, str, str_len, repl_ptr, [rsp+8]=repl_len, [rsp+16]=out_buf, [rsp+24]=4096)
    push 4096
    lea rax, [rsp + 8]          ; out_buf
    push rax
    push qword [rsp + 16 + 4128] ; repl_len
    mov rdi, [rsp + 24 + 4096 + VAL_DATA]
    mov esi, [rsp + 24 + 4096 + VAL_LEN]
    mov rdx, [rsp + 24 + 4136]
    mov rcx, [r12 + PF_OBJ + VAL_DATA]
    mov r8d, [r12 + PF_OBJ + VAL_LEN]
    mov r9, [rsp + 24 + 4120]
    call regex_replace
    add rsp, 24
    mov r14, rax                ; out_len
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r14
    call vm_arena_strdup
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], r14
    jmp .done

.plain_replace:
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 4096]       ; needle_ptr
    lea rcx, [rsp + 4104]       ; needle_len
    call val_to_str
    mov rdi, [r12 + PF_OBJ + VAL_DATA]
    mov rsi, [r12 + PF_OBJ + VAL_LEN]
    mov rdx, [rsp + 4096]
    mov rcx, [rsp + 4104]
    call str_find_substr
    test rax, rax
    js .done
    mov r14, rax                ; match pos
    xor r15, r15                ; out_pos
    ; Copy prefix [0..r14)
    cmp r14, 4090
    ja .done
    mov rdi, rsp
    mov rsi, [r12 + PF_OBJ + VAL_DATA]
    mov rdx, r14
    call mem_copy
    add r15, r14
    ; Copy repl
    mov rdx, [rsp + 4128]
    mov rcx, 4090
    sub rcx, r15
    cmp rdx, rcx
    cmova rdx, rcx
    lea rdi, [rsp + r15]
    mov rsi, [rsp + 4120]
    push rdx
    call mem_copy
    pop rdx
    add r15, rdx
    ; Copy tail [r14 + needle_len .. str_len)
    mov rax, r14
    add rax, [rsp + 4104]
    mov rdx, [r12 + PF_OBJ + VAL_LEN]
    cmp rax, rdx
    jae .pr_fin
    sub rdx, rax
    mov rcx, 4090
    sub rcx, r15
    cmp rdx, rcx
    cmova rdx, rcx
    lea rdi, [rsp + r15]
    mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add rsi, rax
    push rdx
    call mem_copy
    pop rdx
    add r15, rdx
.pr_fin:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r15
    call vm_arena_strdup
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], r15

.done:
    add rsp, 4160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; URL, URLSearchParams & FormData
; ============================================================================

; vm_urlsp_parse_into(rdi=vm, esi=keys_arr, edx=vals_arr, rcx=str_ptr, r8=str_len)
vm_urlsp_parse_into:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48                 ; [rsp..23]=kv_tmp, [rsp+24]=keys_arr, [rsp+28]=vals_arr
    mov rbx, rdi
    mov [rsp + 24], esi
    mov [rsp + 28], edx
    mov r12, rcx
    mov r13, r8
    test r13, r13
    jz .done
    cmp byte [r12], '?'
    jne .loop
    inc r12
    dec r13

.loop:
    test r13, r13
    jz .done
    ; Find '&' or end
    xor r14, r14
.find_amp:
    cmp r14, r13
    jae .got_pair
    cmp byte [r12 + r14], '&'
    je .got_pair
    inc r14
    jmp .find_amp
.got_pair:
    test r14, r14
    jz .next_pair
    ; Find '=' inside [r12 .. r12+r14)
    xor r15, r15
.find_eq:
    cmp r15, r14
    jae .no_eq
    cmp byte [r12 + r15], '='
    je .has_eq
    inc r15
    jmp .find_eq
.has_eq:
    ; key = [r12, r15], val = [r12+r15+1, r14-r15-1]
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r15
    call vm_arena_strdup
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], r15
    mov rdi, rbx
    mov esi, [rsp + 24]
    mov rdx, rsp
    call vm_harr_push

    lea rsi, [r12 + r15 + 1]
    mov rdx, r14
    sub rdx, r15
    dec rdx
    push rdx
    mov rdi, rbx
    call vm_arena_strdup
    pop rdx
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rdx
    mov rdi, rbx
    mov esi, [rsp + 28]
    mov rdx, rsp
    call vm_harr_push
    jmp .next_pair

.no_eq:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r14
    call vm_arena_strdup
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], r14
    mov rdi, rbx
    mov esi, [rsp + 24]
    mov rdx, rsp
    call vm_harr_push
    mov dword [rsp + VAL_TYPE], JVT_STR
    lea rax, [rel s_empty_str]
    mov [rsp + VAL_DATA], rax
    mov qword [rsp + VAL_LEN], 0
    mov rdi, rbx
    mov esi, [rsp + 28]
    mov rdx, rsp
    call vm_harr_push

.next_pair:
    add r12, r14
    sub r13, r14
    test r13, r13
    jz .done
    inc r12                     ; skip '&'
    dec r13
    jmp .loop

.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_exec_urlsp_ctor(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_urlsp_ctor:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov r15d, eax
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov [rsp + 16], eax
    imul rcx, r14, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_URLSP
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r14
    mov qword [r13 + VAL_LEN], 0

    cmp qword [r12 + PF_ARGC], 1
    jb .done
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp]
    lea rcx, [rsp + 8]
    call val_to_str
    mov rdi, rbx
    mov esi, r15d
    mov edx, [rsp + 16]
    mov rcx, [rsp]
    mov r8, [rsp + 8]
    call vm_urlsp_parse_into

.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_exec_url_ctor(rdi=vm, rsi=pf, rdx=out_val)
; Parses scheme://hostname[:port]/pathname?search into HOBJ properties + searchParams!
vm_exec_url_ctor:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..23]=val_tmp, [rsp+24]=url_ptr, [rsp+32]=url_len, [rsp+40]=obj_id, [rsp+48]=sp_ptr, [rsp+56]=sp_len
    sub rsp, 64
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov [rsp + 40], eax
    imul rcx, rax, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_URL
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], rax
    mov qword [r13 + VAL_LEN], 0

    lea rax, [rel s_empty_str]
    mov [rsp + 24], rax
    mov qword [rsp + 32], 0
    mov [rsp + 48], rax
    mov qword [rsp + 56], 0
    cmp qword [r12 + PF_ARGC], 1
    jb .mk_sp
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 24]
    lea rcx, [rsp + 32]
    call val_to_str

    ; Set .href
    mov rdi, rbx
    mov rsi, [rsp + 24]
    mov rdx, [rsp + 32]
    call vm_arena_strdup
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov rcx, [rsp + 32]
    mov [rsp + VAL_LEN], rcx
    mov rdi, rbx
    mov esi, [rsp + 40]
    lea rdx, [rel s_href]
    mov ecx, 4
    mov r8, rsp
    call vm_hobj_set

    ; Parse protocol (up to ':' inclusive)
    mov r14, [rsp + 24]         ; cur
    mov r15, [rsp + 32]         ; rem
    xor rcx, rcx
.find_col:
    cmp rcx, r15
    jae .no_proto
    cmp byte [r14 + rcx], ':'
    je .got_proto
    inc rcx
    jmp .find_col
.got_proto:
    inc rcx                     ; include ':'
    push rcx
    mov rdi, rbx
    mov rsi, r14
    mov rdx, rcx
    call vm_arena_strdup
    pop rcx
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rcx
    push rcx
    mov rdi, rbx
    mov esi, [rsp + 48]
    lea rdx, [rel s_protocol]
    mov ecx, 8
    lea r8, [rsp + 8]
    call vm_hobj_set
    pop rcx
    add r14, rcx
    sub r15, rcx
    ; Skip '//'
    cmp r15, 2
    jb .no_proto
    cmp byte [r14], '/'
    jne .no_proto
    cmp byte [r14 + 1], '/'
    jne .no_proto
    add r14, 2
    sub r15, 2
.no_proto:
    ; Parse hostname (up to ':', '/', '?', '#', or end)
    xor rcx, rcx
.find_host:
    cmp rcx, r15
    jae .got_host
    mov al, [r14 + rcx]
    cmp al, ':'
    je .got_host
    cmp al, '/'
    je .got_host
    cmp al, '?'
    je .got_host
    cmp al, '#'
    je .got_host
    inc rcx
    jmp .find_host
.got_host:
    push rcx
    mov rdi, rbx
    mov rsi, r14
    mov rdx, rcx
    call vm_arena_strdup
    pop rcx
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rcx
    push rcx
    mov rdi, rbx
    mov esi, [rsp + 48]
    lea rdx, [rel s_hostname]
    mov ecx, 8
    lea r8, [rsp + 8]
    call vm_hobj_set
    pop rcx
    add r14, rcx
    sub r15, rcx
    ; Skip optional :port
    test r15, r15
    jz .set_def_path
    cmp byte [r14], ':'
    jne .parse_path
.skip_port:
    test r15, r15
    jz .set_def_path
    mov al, [r14]
    cmp al, '/'
    je .parse_path
    cmp al, '?'
    je .parse_path
    cmp al, '#'
    je .parse_path
    inc r14
    dec r15
    jmp .skip_port

.parse_path:
    xor rcx, rcx
.find_path:
    cmp rcx, r15
    jae .got_path
    mov al, [r14 + rcx]
    cmp al, '?'
    je .got_path
    cmp al, '#'
    je .got_path
    inc rcx
    jmp .find_path
.got_path:
    test rcx, rcx
    jz .set_def_path
    push rcx
    mov rdi, rbx
    mov rsi, r14
    mov rdx, rcx
    call vm_arena_strdup
    pop rcx
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rcx
    push rcx
    mov rdi, rbx
    mov esi, [rsp + 48]
    lea rdx, [rel s_pathname]
    mov ecx, 8
    lea r8, [rsp + 8]
    call vm_hobj_set
    pop rcx
    add r14, rcx
    sub r15, rcx
    jmp .parse_search

.set_def_path:
    mov dword [rsp + VAL_TYPE], JVT_STR
    lea rax, [rel s_slash_root]
    mov [rsp + VAL_DATA], rax
    mov qword [rsp + VAL_LEN], 1
    mov rdi, rbx
    mov esi, [rsp + 40]
    lea rdx, [rel s_pathname]
    mov ecx, 8
    mov r8, rsp
    call vm_hobj_set

.parse_search:
    test r15, r15
    jz .set_empty_search
    cmp byte [r14], '?'
    jne .set_empty_search
    xor rcx, rcx
.find_q:
    cmp rcx, r15
    jae .got_q
    cmp byte [r14 + rcx], '#'
    je .got_q
    inc rcx
    jmp .find_q
.got_q:
    mov [rsp + 48], r14
    mov [rsp + 56], rcx
    push rcx
    mov rdi, rbx
    mov rsi, r14
    mov rdx, rcx
    call vm_arena_strdup
    pop rcx
    mov dword [rsp + VAL_TYPE], JVT_STR
    mov [rsp + VAL_DATA], rax
    mov [rsp + VAL_LEN], rcx
    mov rdi, rbx
    mov esi, [rsp + 40]
    lea rdx, [rel s_search]
    mov ecx, 6
    mov r8, rsp
    call vm_hobj_set
    jmp .mk_sp

.set_empty_search:
    mov dword [rsp + VAL_TYPE], JVT_STR
    lea rax, [rel s_empty_str]
    mov [rsp + VAL_DATA], rax
    mov qword [rsp + VAL_LEN], 0
    mov rdi, rbx
    mov esi, [rsp + 40]
    lea rdx, [rel s_search]
    mov ecx, 6
    mov r8, rsp
    call vm_hobj_set

.mk_sp:
    ; Create searchParams HOBJ (OBJF_URLSP)
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov r15d, eax
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    push rax
    imul rcx, r14, HOBJ_SIZE
    or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_URLSP
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    pop rdx
    mov rdi, rbx
    mov esi, r15d
    mov rcx, [rsp + 48]
    mov r8, [rsp + 56]
    call vm_urlsp_parse_into

    mov dword [rsp + VAL_TYPE], JVT_HOBJ
    mov [rsp + VAL_DATA], r14
    mov qword [rsp + VAL_LEN], 0
    mov rdi, rbx
    mov esi, [rsp + 40]
    lea rdx, [rel s_searchParams]
    mov ecx, 12
    mov r8, rsp
    call vm_hobj_set

.done:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_exec_urlsp_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
; Supports: get, set, append, has, delete, toString
vm_exec_urlsp_method:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1088               ; [rsp..1023]=str_buf, [rsp+1024..]=kv locals
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14d, [rcx + HOBJ_EXTRA]   ; keys arr
    mov r15d, [rcx + HOBJ_EXTRA2]  ; vals arr

    ; .toString()
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_toString]
    mov ecx, 8
    call str_eq
    test eax, eax
    jz .usp_append
    xor r8, r8                  ; out_pos
    mov rax, r14
    shl rax, 5
    lea r9, [rbx + VM_ARRS_OFF + rax]
    mov rax, r15
    shl rax, 5
    lea r10, [rbx + VM_ARRS_OFF + rax]
    xor r11d, r11d
.ts_l:
    cmp r11d, [r9 + HARR_LEN]
    jae .ts_fin
    test r11d, r11d
    jz .ts_k
    cmp r8, 1020
    jae .ts_fin
    mov byte [rsp + r8], '&'
    inc r8
.ts_k:
    imul rax, r11, VAL_SIZE
    mov rsi, [r9 + HARR_DATA]
    mov rdx, [rsi + rax + VAL_LEN]
    mov rsi, [rsi + rax + VAL_DATA]
    mov rcx, 1018
    sub rcx, r8
    cmp rdx, rcx
    cmova rdx, rcx
    push r8
    push r9
    push r10
    push r11
    push rdx
    lea rdi, [rsp + 40 + r8]
    call mem_copy
    pop rdx
    pop r11
    pop r10
    pop r9
    pop r8
    add r8, rdx
    mov byte [rsp + r8], '='
    inc r8
    imul rax, r11, VAL_SIZE
    mov rsi, [r10 + HARR_DATA]
    mov rdx, [rsi + rax + VAL_LEN]
    mov rsi, [rsi + rax + VAL_DATA]
    mov rcx, 1020
    sub rcx, r8
    cmp rdx, rcx
    cmova rdx, rcx
    push r8
    push r9
    push r10
    push r11
    push rdx
    lea rdi, [rsp + 40 + r8]
    call mem_copy
    pop rdx
    pop r11
    pop r10
    pop r9
    pop r8
    add r8, rdx
    inc r11d
    jmp .ts_l
.ts_fin:
    mov rdi, rbx
    mov rsi, rsp
    mov rdx, r8
    push r8
    call vm_arena_strdup
    pop r8
    mov dword [r13 + VAL_TYPE], JVT_STR
    mov [r13 + VAL_DATA], rax
    mov [r13 + VAL_LEN], r8
    jmp .done

.usp_append:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_append]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .usp_map
    cmp qword [r12 + PF_ARGC], 2
    jb .done
    ; Convert both args to string and push
    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS]
    lea rdx, [rsp + 1024]
    lea rcx, [rsp + 1032]
    call val_to_str
    mov rdi, rbx
    mov rsi, [rsp + 1024]
    mov rdx, [rsp + 1032]
    call vm_arena_strdup
    mov dword [rsp + 1040 + VAL_TYPE], JVT_STR
    mov [rsp + 1040 + VAL_DATA], rax
    mov rax, [rsp + 1032]
    mov [rsp + 1040 + VAL_LEN], rax
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rsp + 1040]
    call vm_harr_push

    mov rdi, rbx
    lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    lea rdx, [rsp + 1024]
    lea rcx, [rsp + 1032]
    call val_to_str
    mov rdi, rbx
    mov rsi, [rsp + 1024]
    mov rdx, [rsp + 1032]
    call vm_arena_strdup
    mov dword [rsp + 1040 + VAL_TYPE], JVT_STR
    mov [rsp + 1040 + VAL_DATA], rax
    mov rax, [rsp + 1032]
    mov [rsp + 1040 + VAL_LEN], rax
    mov rdi, rbx
    mov esi, r15d
    lea rdx, [rsp + 1040]
    call vm_harr_push
    jmp .done

.usp_map:
    ; Delegate .get / .set / .has / .delete directly to vm_exec_map_method!
    mov eax, [r12 + PF_OBJ + VAL_DATA]
    imul rax, HOBJ_SIZE
    lea rcx, [rbx + VM_OBJS_OFF + rax]
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call vm_exec_map_method

.done:
    add rsp, 1088
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_exec_formdata_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
; Reuses URLSearchParams/Map logic: .append, .set, .get, .has, .delete
vm_exec_formdata_method:
    jmp vm_exec_urlsp_method

; ============================================================================
; MutationObserver & ShadowDOM
; ============================================================================

; vm_exec_mutobs_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_mutobs_method:
    push rbx
    push r12
    push r13
    push r14
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_observe]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .mo_disc
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NODE
    jne .done
    ; Claim an observer slot in VM_OBS_OFF
    xor ecx, ecx
.find_slot:
    cmp ecx, VM_OBS_CAP
    jae .done
    mov rax, rcx
    shl rax, 4
    cmp dword [rbx + VM_OBS_OFF + rax + OBS_ACTIVE], 0
    je .claim
    inc ecx
    jmp .find_slot
.claim:
    mov dword [rbx + VM_OBS_OFF + rax + OBS_ACTIVE], 1
    mov edx, [r12 + PF_ARGS + VAL_DATA]
    mov [rbx + VM_OBS_OFF + rax + OBS_TARGET], edx
    mov edx, [r14 + HOBJ_EXTRA]
    mov [rbx + VM_OBS_OFF + rax + OBS_CB_FN], edx
    mov edx, [r12 + PF_OBJ + VAL_DATA]
    mov [rbx + VM_OBS_OFF + rax + OBS_OBJ_ID], edx
    mov [r14 + HOBJ_EXTRA2], rcx
    jmp .done

.mo_disc:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_disconnect]
    mov ecx, 10
    call str_eq
    test eax, eax
    jz .done
    mov edx, [r12 + PF_OBJ + VAL_DATA]
    xor ecx, ecx
.disc_l:
    cmp ecx, VM_OBS_CAP
    jae .done
    mov rax, rcx
    shl rax, 4
    cmp [rbx + VM_OBS_OFF + rax + OBS_OBJ_ID], edx
    jne .disc_n
    mov dword [rbx + VM_OBS_OFF + rax + OBS_ACTIVE], 0
.disc_n:
    inc ecx
    jmp .disc_l

.done:
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_notify_mutation(rdi=vm, esi=node_idx, rdx=type_str, ecx=type_len)
vm_notify_mutation:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48                 ; [rsp..23]=rec_val, [rsp+24..47]=arr_val
    mov rbx, rdi
    mov r12d, esi
    mov r13, rdx
    mov r14d, ecx

    xor r15d, r15d
.loop:
    cmp r15d, VM_OBS_CAP
    jae .done
    mov rax, r15
    shl rax, 4
    cmp dword [rbx + VM_OBS_OFF + rax + OBS_ACTIVE], 0
    je .next
    mov ecx, [rbx + VM_OBS_OFF + rax + OBS_TARGET]
    cmp ecx, r12d
    je .fire
    ; Also fire if target is immediate parent of mutated node
    mov r8, [rbx + VM_DOC]
    mov r9, [r8 + DOC_NODES_PTR]
    movsxd r10, r12d
    shl r10, 7
    cmp [r9 + r10 + NODE_PARENT], ecx
    jne .next
.fire:
    ; Build MutationRecord { type: type_str, target: node } inside 1-element array
    push rax
    mov rdi, rbx
    call vm_hobj_new
    pop rdx
    test eax, eax
    js .next
    push rdx
    push rax
    mov dword [rsp + 16 + VAL_TYPE], JVT_STR
    mov [rsp + 16 + VAL_DATA], r13
    mov [rsp + 16 + VAL_LEN], r14
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_type]
    mov ecx, 4
    lea r8, [rsp + 16]
    call vm_hobj_set
    mov eax, [rsp]
    mov dword [rsp + 16 + VAL_TYPE], JVT_NODE
    mov [rsp + 16 + VAL_DATA], r12
    mov qword [rsp + 16 + VAL_LEN], 0
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rel s_target]
    mov ecx, 6
    lea r8, [rsp + 16]
    call vm_hobj_set

    mov rdi, rbx
    mov esi, 4
    call vm_harr_new
    pop rcx                     ; rec obj_id
    pop rdx                     ; obs offset
    test eax, eax
    js .next
    push rdx
    push rax
    mov dword [rsp + 16 + VAL_TYPE], JVT_HOBJ
    mov [rsp + 16 + VAL_DATA], rcx
    mov qword [rsp + 16 + VAL_LEN], 0
    mov rdi, rbx
    mov esi, eax
    lea rdx, [rsp + 16]
    call vm_harr_push
    pop rax                     ; arr_id
    pop rdx                     ; obs offset
    mov dword [rsp + 24 + VAL_TYPE], JVT_ARR
    mov [rsp + 24 + VAL_DATA], rax
    mov qword [rsp + 24 + VAL_LEN], 0
    mov esi, [rbx + VM_OBS_OFF + rdx + OBS_CB_FN]
    test esi, esi
    js .next
    mov rdi, rbx
    mov edx, -1
    lea rcx, [rsp + 24]
    xor r8d, r8d
    call vm_enqueue_mt
.next:
    inc r15d
    jmp .loop

.done:
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_attach_shadow(rdi=vm, esi=host_node_idx, rdx=out_val)
vm_attach_shadow:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov r13, rdx

    ; Return existing shadowRoot if already attached
    mov rdi, rbx
    mov esi, r12d
    call vm_get_shadow_root
    test eax, eax
    jns .ret_sr

    mov rdi, [rbx + VM_DOC]
    mov esi, NODE_ELEMENT
    mov edx, TAG_DIV
    call dom_create_node
    test rax, rax
    js .done
    push rax
    mov rdi, [rbx + VM_DOC]
    mov esi, r12d
    mov edx, eax
    call dom_append_child
    pop rax
    ; Mark host node with NFLAG_HAS_SHADOW
    mov r8, [rbx + VM_DOC]
    mov r9, [r8 + DOC_NODES_PTR]
    movsxd rcx, r12d
    shl rcx, 7
    or dword [r9 + rcx + NODE_FLAGS], NFLAG_HAS_SHADOW
    mov dword [r8 + DOC_DIRTY], 1
    ; Record binding in VM_SHADOW_OFF
    mov ecx, [rbx + VM_SHADOW_CNT]
    cmp ecx, VM_SHADOW_CAP
    jae .ret_sr
    inc dword [rbx + VM_SHADOW_CNT]
    mov [rbx + VM_SHADOW_OFF + rcx*8 + SHD_HOST], r12d
    mov [rbx + VM_SHADOW_OFF + rcx*8 + SHD_ROOT], eax
.ret_sr:
    mov dword [r13 + VAL_TYPE], JVT_NODE
    mov [r13 + VAL_DATA], rax
    mov qword [r13 + VAL_LEN], 0
.done:
    pop r13
    pop r12
    pop rbx
    ret

; vm_get_shadow_root(rdi=vm, esi=host_node_idx) -> eax = shadow_node_idx or -1
vm_get_shadow_root:
    xor ecx, ecx
.l:
    cmp ecx, [rdi + VM_SHADOW_CNT]
    jae .miss
    cmp [rdi + VM_SHADOW_OFF + rcx*8 + SHD_HOST], esi
    je .hit
    inc ecx
    jmp .l
.hit:
    mov eax, [rdi + VM_SHADOW_OFF + rcx*8 + SHD_ROOT]
    ret
.miss:
    mov eax, -1
    ret

; ============================================================================
; SPA Array & Object Helpers: .map/.filter/.forEach, Object.*, Array.isArray
; ============================================================================

; vm_arr_hof(rdi=vm, rsi=pf, rdx=out_val, ecx=mode: 0=map, 1=filter, 2=forEach)
vm_arr_hof:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; [rsp..47]=cb_args[2], [rsp+48..71]=cb_ret, [rsp+72]=res_arr_id, [rsp+76]=mode, [rsp+80]=src_arr_id
    sub rsp, 96
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov [rsp + 76], ecx
    mov eax, [r12 + PF_OBJ + VAL_DATA]
    mov [rsp + 80], eax
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    jne .done
    mov r14d, [r12 + PF_ARGS + VAL_DATA] ; cb fn_idx

    mov dword [rsp + 72], -1
    cmp dword [rsp + 76], 2
    je .loop_init
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov [rsp + 72], eax
    mov dword [r13 + VAL_TYPE], JVT_ARR
    mov [r13 + VAL_DATA], rax

.loop_init:
    xor r15d, r15d
.loop:
    mov eax, [rsp + 80]
    cmp eax, VM_MAX_ARRS
    jae .done
    shl rax, 5
    cmp r15d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    jae .done
    ; cb_args[0] = arr[i], cb_args[1] = i
    mov rdi, rbx
    mov esi, [rsp + 80]
    mov edx, r15d
    mov rcx, rsp
    call vm_harr_get
    mov dword [rsp + VAL_SIZE + VAL_TYPE], JVT_INT
    mov [rsp + VAL_SIZE + VAL_DATA], r15
    mov qword [rsp + VAL_SIZE + VAL_LEN], 0

    mov rdi, rbx
    mov esi, r14d
    mov rdx, rsp
    mov ecx, 2
    lea r8, [rsp + 48]
    call js_call_fn
    cmp dword [rbx + VM_ERROR], 0
    jne .done

    mov eax, [rsp + 76]
    test eax, eax
    jz .do_map
    cmp eax, 1
    jne .next
    ; filter: push original elem if truthy
    lea rdi, [rsp + 48]
    call val_is_truthy
    test eax, eax
    jz .next
    mov rdi, rbx
    mov esi, [rsp + 72]
    mov rdx, rsp
    call vm_harr_push
    jmp .next
.do_map:
    mov rdi, rbx
    mov esi, [rsp + 72]
    lea rdx, [rsp + 48]
    call vm_harr_push
.next:
    inc r15d
    jmp .loop

.done:
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; vm_exec_object_ns(rdi=vm, rsi=pf, rdx=out_val)
; Supports Object.keys(obj), Object.assign(dst, src), Object.create(proto)
vm_exec_object_ns:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    ; Object.keys(obj)
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_keys]
    mov ecx, 4
    call str_eq
    test eax, eax
    jz .obj_assign
    mov rdi, rbx
    mov esi, 8
    call vm_harr_new
    test eax, eax
    js .done
    mov r14d, eax
    mov dword [r13 + VAL_TYPE], JVT_ARR
    mov [r13 + VAL_DATA], rax
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    jne .done
    mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .done
    imul rax, HOBJ_SIZE
    lea r15, [rbx + VM_OBJS_OFF + rax]
    xor ecx, ecx
.ok_l:
    cmp ecx, [r15 + HOBJ_PROP_COUNT]
    jae .done
    imul rax, rcx, PROP_SIZE
    ; Skip internal __* keys
    mov r8, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    mov r9, [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    cmp r9, 2
    jb .ok_push
    cmp word [r8], '__'
    je .ok_n
.ok_push:
    push rcx
    mov dword [rsp + 8 + VAL_TYPE], JVT_STR
    mov [rsp + 8 + VAL_DATA], r8
    mov [rsp + 8 + VAL_LEN], r9
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rsp + 8]
    call vm_harr_push
    pop rcx
.ok_n:
    inc ecx
    jmp .ok_l

.obj_assign:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_assign]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .obj_create
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    mov rdi, r13
    lea rsi, [r12 + PF_ARGS]
    call val_copy
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    jne .done
    mov r14d, [r12 + PF_ARGS + VAL_DATA]
    mov r15d, 1
.oa_arg:
    cmp r15, [r12 + PF_ARGC]
    jae .done
    imul rax, r15, VAL_SIZE
    cmp dword [r12 + PF_ARGS + rax + VAL_TYPE], JVT_HOBJ
    jne .oa_na
    mov eax, [r12 + PF_ARGS + rax + VAL_DATA]
    cmp eax, VM_MAX_OBJS
    jae .oa_na
    imul rax, HOBJ_SIZE
    lea r8, [rbx + VM_OBJS_OFF + rax]
    xor ecx, ecx
.oa_p:
    cmp ecx, [r8 + HOBJ_PROP_COUNT]
    jae .oa_na
    imul rdx, rcx, PROP_SIZE
    push rcx
    push r8
    mov rdi, rbx
    mov esi, r14d
    mov r9, rdx
    mov rdx, [r8 + HOBJ_PROPS + r9 + PROP_KEY_PTR]
    mov rcx, [r8 + HOBJ_PROPS + r9 + PROP_KEY_LEN]
    lea r8, [r8 + HOBJ_PROPS + r9 + PROP_VAL]
    call vm_hobj_set
    pop r8
    pop rcx
    inc ecx
    jmp .oa_p
.oa_na:
    inc r15d
    jmp .oa_arg

.obj_create:
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_create]
    mov ecx, 6
    call str_eq
    test eax, eax
    jz .done
    mov rdi, rbx
    call vm_hobj_new
    test eax, eax
    js .done
    mov r14d, eax
    mov dword [r13 + VAL_TYPE], JVT_HOBJ
    mov [r13 + VAL_DATA], r14
    cmp qword [r12 + PF_ARGC], 1
    jb .done
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    jne .done
    mov rdi, rbx
    mov esi, r14d
    lea rdx, [rel s_dunder_proto]
    mov ecx, 9
    lea r8, [r12 + PF_ARGS]
    call vm_hobj_set

.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; vm_exec_array_ns(rdi=vm, rsi=pf, rdx=out_val)
; Supports Array.isArray(v)
vm_exec_array_ns:
    push r12
    push r13
    mov r12, rsi
    mov r13, rdx
    mov rdi, [r12 + PF_MPTR]
    mov rsi, [r12 + PF_MLEN]
    lea rdx, [rel s_isArray]
    mov ecx, 7
    call str_eq
    test eax, eax
    jz .done
    xor eax, eax
    cmp qword [r12 + PF_ARGC], 1
    jb .ret_b
    cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    sete al
.ret_b:
    mov dword [r13 + VAL_TYPE], JVT_BOOL
    mov [r13 + VAL_DATA], rax
.done:
    pop r13
    pop r12
    ret
