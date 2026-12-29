// Translated from src/js/vm.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/js/vm.asm - Pure x86-64 JavaScript Engine, DOM, Canvas 2D & WASM Bindings
// Zero libc, zero external libraries.

// ============================================================================
// VM Value Types & Built-in Object IDs
// ============================================================================

// Built-in singleton/callable handles (stored in VAL_DATA when VAL_TYPE == JVT_OBJ)

// LValue kinds

// JsVal (24 bytes)

// LValue (24 bytes)

// JsVar (64 bytes)

// JsFunc (384 bytes, max 2048) — first 184 bytes locked to jit.asm FnInfo!

// JsListener (8 bytes, max 64)

// KeyListener (8 bytes, max 16)

// JsTimer (32 bytes, max 64)

// Tracked mmap block (16 bytes, max 1024)

// Tracked WasmInstance* (8 bytes, max 16)

// Shared Lexical Scope Frame JsScope (32 bytes, max 65536)

// Heap Object JsHeapObj (3872 bytes, max 4096)

// localStorage KV entry (320 bytes, 64 entries in .bss)

// WebSocket client slot (512 bytes, 8 slots in .bss)

// Heap Array JsHeapArr (32 bytes, max 16384)

// JsVm Struct (17,174,528 bytes demand-paged) + separate 8 MB arena
// Phase 6 VM Header Fields (364..511)
// Scaled Demand-Paged Tables (exact match with es_std.asm! 0 KB RSS until touched!)

// Token Kinds

.section .rodata, "a", %progbits
.balign 16

.balign 8
f64_pi:
    .xword 0x400921fb54442d18    // 3.14159265358979323846
f64_ten:
    .xword 0x4024000000000000    // 10.0
f64_one:
    .xword 0x3ff0000000000000    // 1.0
f64_half:
    .xword 0x3fe0000000000000    // 0.5
f64_1e6:
    .xword 0x412e848000000000    // 1000000.0
f64_1e15:
    .xword 0x430c6bf526340000    // 1e15
.balign 16
f64_abs_mask:
    .xword 0x7fffffffffffffff, 0
.balign 16
f64_sign_mask:
    .xword 0x8000000000000000, 0

// Keywords
s_kw_let:
    .ascii "let"
    .byte 0
s_kw_var:
    .ascii "var"
    .byte 0
s_kw_const:
    .ascii "const"
    .byte 0
s_kw_if:
    .ascii "if"
    .byte 0
s_kw_else:
    .ascii "else"
    .byte 0
s_kw_while:
    .ascii "while"
    .byte 0
s_kw_for:
    .ascii "for"
    .byte 0
s_kw_function:
    .ascii "function"
    .byte 0
s_kw_return:
    .ascii "return"
    .byte 0
s_kw_true:
    .ascii "true"
    .byte 0
s_kw_false:
    .ascii "false"
    .byte 0
s_kw_null:
    .ascii "null"
    .byte 0
s_kw_undefined:
    .ascii "undefined"
    .byte 0
s_kw_typeof:
    .ascii "typeof"
    .byte 0
s_kw_try:
    .ascii "try"
    .byte 0
s_kw_catch:
    .ascii "catch"
    .byte 0
s_kw_finally:
    .ascii "finally"
    .byte 0
s_kw_throw:
    .ascii "throw"
    .byte 0
s_kw_new:
    .ascii "new"
    .byte 0
s_kw_break:
    .ascii "break"
    .byte 0
s_kw_continue:
    .ascii "continue"
    .byte 0
s_kw_class:
    .ascii "class"
    .byte 0
s_kw_extends:
    .ascii "extends"
    .byte 0
s_kw_this:
    .ascii "this"
    .byte 0
s_kw_super:
    .ascii "super"
    .byte 0
s_kw_import:
    .ascii "import"
    .byte 0
s_kw_export:
    .ascii "export"
    .byte 0
s_kw_async:
    .ascii "async"
    .byte 0
s_kw_await:
    .ascii "await"
    .byte 0
s_kw_switch:
    .ascii "switch"
    .byte 0
s_kw_do:
    .ascii "do"
    .byte 0
s_kw_case:
    .ascii "case"
    .byte 0
s_kw_default:
    .ascii "default"
    .byte 0
s_kw_in:
    .ascii "in"
    .byte 0
s_kw_instanceof:
    .ascii "instanceof"
    .byte 0
s_kw_delete:
    .ascii "delete"
    .byte 0
s_kw_void:
    .ascii "void"
    .byte 0
s_module_type:
    .ascii "module"
    .byte 0
s_arguments:
    .ascii "arguments"
    .byte 0
s_of_ctx:
    .ascii "of"
    .byte 0
s_typeof_sym:
    .ascii "symbol"
    .byte 0
s_typeof_bigint:
    .ascii "bigint"
    .byte 0
s_sym_pfx:
    .ascii "Symbol("
    .byte 0
s_NaN_kw:
    .ascii "NaN"
    .byte 0
s_Infinity_kw:
    .ascii "Infinity"
    .byte 0
s_apply_k:
    .ascii "apply"
    .byte 0
s_deleteProp_k:
    .ascii "deleteProperty"
    .byte 0
s_bubbles_k:
    .ascii "bubbles"
    .byte 0
s_cancelable_k:
    .ascii "cancelable"
    .byte 0
s_removeEvLst_k:
    .ascii "removeEventListener"
    .byte 0
s_dispatchEvent_k:
    .ascii "dispatchEvent"
    .byte 0
s_get_k:
    .ascii "get"
    .byte 0
s_set_k:
    .ascii "set"
    .byte 0

.balign 8
kw_table:
    .xword s_kw_let
    .word 3, 50
    .xword s_kw_var
    .word 3, 51
    .xword s_kw_const
    .word 5, 52
    .xword s_kw_if
    .word 2, 53
    .xword s_kw_else
    .word 4, 54
    .xword s_kw_while
    .word 5, 55
    .xword s_kw_for
    .word 3, 56
    .xword s_kw_function
    .word 8, 57
    .xword s_kw_return
    .word 6, 58
    .xword s_kw_true
    .word 4, 59
    .xword s_kw_false
    .word 5, 60
    .xword s_kw_null
    .word 4, 61
    .xword s_kw_undefined
    .word 9, 62
    .xword s_kw_typeof
    .word 6, 63
    .xword s_kw_try
    .word 3, 64
    .xword s_kw_catch
    .word 5, 65
    .xword s_kw_finally
    .word 7, 66
    .xword s_kw_throw
    .word 5, 67
    .xword s_kw_new
    .word 3, 68
    .xword s_kw_break
    .word 5, 69
    .xword s_kw_continue
    .word 8, 70
    .xword s_kw_class
    .word 5, 72
    .xword s_kw_extends
    .word 7, 73
    .xword s_kw_this
    .word 4, 74
    .xword s_kw_super
    .word 5, 75
    .xword s_kw_import
    .word 6, 71
    .xword s_kw_export
    .word 6, 71
    .xword s_kw_async
    .word 5, 76
    .xword s_kw_await
    .word 5, 77
    .xword s_kw_switch
    .word 6, 101
    .xword s_kw_do
    .word 2, 100
    .xword s_kw_case
    .word 4, 102
    .xword s_kw_default
    .word 7, 103
    .xword s_kw_in
    .word 2, 104
    .xword s_kw_instanceof
    .word 10, 105
    .xword s_kw_delete
    .word 6, 106
    .xword s_kw_void
    .word 4, 107

// Built-in globals & namespaces
s_document:
    .ascii "document"
    .byte 0
s_window:
    .ascii "window"
    .byte 0
s_console:
    .ascii "console"
    .byte 0
s_Math:
    .ascii "Math"
    .byte 0
s_JSON:
    .ascii "JSON"
    .byte 0
s_WebAssembly:
    .ascii "WebAssembly"
    .byte 0
s_fetch:
    .ascii "fetch"
    .byte 0
s_setTimeout:
    .ascii "setTimeout"
    .byte 0
s_raf:
    .ascii "requestAnimationFrame"
    .byte 0
s_parseInt:
    .ascii "parseInt"
    .byte 0
s_parseFloat:
    .ascii "parseFloat"
    .byte 0
s_Uint8Array:
    .ascii "Uint8Array"
    .byte 0
s_jit_bench_fn:
    .ascii "assembliumJitBench"
    .byte 0

// Properties & methods
s_log:
    .ascii "log"
    .byte 0
s_title:
    .ascii "title"
    .byte 0
s_body:
    .ascii "body"
    .byte 0
s_getElementById:
    .ascii "getElementById"
    .byte 0
s_querySelector:
    .ascii "querySelector"
    .byte 0
s_querySelectorAll:
    .ascii "querySelectorAll"
    .byte 0
s_createElement:
    .ascii "createElement"
    .byte 0
s_appendChild:
    .ascii "appendChild"
    .byte 0
s_removeChild:
    .ascii "removeChild"
    .byte 0
s_classList:
    .ascii "classList"
    .byte 0
s_add:
    .ascii "add"
    .byte 0
s_remove:
    .ascii "remove"
    .byte 0
s_toggle:
    .ascii "toggle"
    .byte 0
s_contains:
    .ascii "contains"
    .byte 0
s_textContent:
    .ascii "textContent"
    .byte 0
s_innerHTML:
    .ascii "innerHTML"
    .byte 0
s_value:
    .ascii "value"
    .byte 0
s_style:
    .ascii "style"
    .byte 0
s_id:
    .ascii "id"
    .byte 0
s_className:
    .ascii "className"
    .byte 0
s_class:
    .ascii "class"
    .byte 0
s_setAttribute:
    .ascii "setAttribute"
    .byte 0
s_getAttribute:
    .ascii "getAttribute"
    .byte 0
s_addEventListener:
    .ascii "addEventListener"
    .byte 0
s_click:
    .ascii "click"
    .byte 0
s_keydown:
    .ascii "keydown"
    .byte 0
s_keyup:
    .ascii "keyup"
    .byte 0
s_onclick:
    .ascii "onclick"
    .byte 0
s_src:
    .ascii "src"
    .byte 0
s_type:
    .ascii "type"
    .byte 0
s_text_js:
    .ascii "text/javascript"
    .byte 0
s_app_js:
    .ascii "application/javascript"
    .byte 0
s_length:
    .ascii "length"
    .byte 0
s_push:
    .ascii "push"
    .byte 0
s_pop:
    .ascii "pop"
    .byte 0
s_join:
    .ascii "join"
    .byte 0
s_slice:
    .ascii "slice"
    .byte 0
s_indexOf:
    .ascii "indexOf"
    .byte 0
s_split:
    .ascii "split"
    .byte 0
s_toUpperCase:
    .ascii "toUpperCase"
    .byte 0
s_toLowerCase:
    .ascii "toLowerCase"
    .byte 0
s_trim:
    .ascii "trim"
    .byte 0
s_charCodeAt:
    .ascii "charCodeAt"
    .byte 0
s_charAt:
    .ascii "charAt"
    .byte 0
s_subarray:
    .ascii "subarray"
    .byte 0
s_PI:
    .ascii "PI"
    .byte 0
s_sin:
    .ascii "sin"
    .byte 0
s_cos:
    .ascii "cos"
    .byte 0
s_sqrt:
    .ascii "sqrt"
    .byte 0
s_floor:
    .ascii "floor"
    .byte 0
s_ceil:
    .ascii "ceil"
    .byte 0
s_round:
    .ascii "round"
    .byte 0
s_abs:
    .ascii "abs"
    .byte 0
s_min:
    .ascii "min"
    .byte 0
s_max:
    .ascii "max"
    .byte 0
s_imul:
    .ascii "imul"
    .byte 0
s_parse:
    .ascii "parse"
    .byte 0
s_stringify:
    .ascii "stringify"
    .byte 0
s_then:
    .ascii "then"
    .byte 0
s_ok:
    .ascii "ok"
    .byte 0
s_status:
    .ascii "status"
    .byte 0
s_text:
    .ascii "text"
    .byte 0
s_json:
    .ascii "json"
    .byte 0
s_arrayBuffer:
    .ascii "arrayBuffer"
    .byte 0
s_pv_key:
    .ascii "__v"
    .byte 0
s_getContext:
    .ascii "getContext"
    .byte 0
s_fillStyle:
    .ascii "fillStyle"
    .byte 0
s_fillRect:
    .ascii "fillRect"
    .byte 0
s_clearRect:
    .ascii "clearRect"
    .byte 0
s_fillText:
    .ascii "fillText"
    .byte 0
s_createImageData:
    .ascii "createImageData"
    .byte 0
s_putImageData:
    .ascii "putImageData"
    .byte 0
s_putMemoryImage:
    .ascii "putMemoryImage"
    .byte 0
s_width:
    .ascii "width"
    .byte 0
s_height:
    .ascii "height"
    .byte 0
s_data:
    .ascii "data"
    .byte 0
s_instantiate:
    .ascii "instantiate"
    .byte 0
s_instance:
    .ascii "instance"
    .byte 0
s_exports:
    .ascii "exports"
    .byte 0
s_memory:
    .ascii "memory"
    .byte 0
s_memorySlice:
    .ascii "memorySlice"
    .byte 0
s_key:
    .ascii "key"
    .byte 0
s_keyCode:
    .ascii "keyCode"
    .byte 0

// Key name strings for js_dispatch_key
s_k_up:
    .ascii "ArrowUp"
    .byte 0
s_k_down:
    .ascii "ArrowDown"
    .byte 0
s_k_left:
    .ascii "ArrowLeft"
    .byte 0
s_k_right:
    .ascii "ArrowRight"
    .byte 0
s_k_enter:
    .ascii "Enter"
    .byte 0
s_k_esc:
    .ascii "Escape"
    .byte 0
s_k_bs:
    .ascii "Backspace"
    .byte 0
s_k_tab:
    .ascii "Tab"
    .byte 0

// Style property JS -> CSS names
s_js_color:
    .ascii "color"
    .byte 0
s_js_bgColor:
    .ascii "backgroundColor"
    .byte 0
s_css_bgColor:
    .ascii "background-color"
    .byte 0
s_js_display:
    .ascii "display"
    .byte 0
s_js_fontWeight:
    .ascii "fontWeight"
    .byte 0
s_css_fontWeight:
    .ascii "font-weight"
    .byte 0
s_js_fontStyle:
    .ascii "fontStyle"
    .byte 0
s_css_fontStyle:
    .ascii "font-style"
    .byte 0
s_js_textAlign:
    .ascii "textAlign"
    .byte 0
s_css_textAlign:
    .ascii "text-align"
    .byte 0
s_js_textDec:
    .ascii "textDecoration"
    .byte 0
s_css_textDec:
    .ascii "text-decoration"
    .byte 0

// Display strings
s_disp_none:
    .ascii "none"
    .byte 0
s_disp_block:
    .ascii "block"
    .byte 0
s_disp_inline:
    .ascii "inline"
    .byte 0
s_disp_ib:
    .ascii "inline-block"
    .byte 0
s_disp_flex:
    .ascii "flex"
    .byte 0

// JIT benchmark output fragments
s_jb_1:
    .ascii "Interp: "
s_jb_2:
    .ascii " us | x86-64 JIT: "
s_jb_3:
    .ascii " us ("
s_jb_4:
    .ascii "x speedup, result="

// Stringification literals
s_elem_str:
    .ascii "[Element]"
    .byte 0
s_fn_str:
    .ascii "[Function]"
    .byte 0
s_obj_str:
    .ascii "[Object]"
    .byte 0
s_nan_str:
    .ascii "NaN"
    .byte 0
s_inf_str:
    .ascii "Infinity"
    .byte 0
s_typeof_num:
    .ascii "number"
    .byte 0
s_typeof_str:
    .ascii "string"
    .byte 0
s_typeof_bool:
    .ascii "boolean"
    .byte 0
s_typeof_obj:
    .ascii "object"
    .byte 0
s_typeof_fn:
    .ascii "function"
    .byte 0
s_typeof_undef:
    .ascii "undefined"
    .byte 0
s_comma:
    .byte 0x2c, 0
s_sp:
    .byte 0x20
s_nl:
    .byte 10

// Error messages
err_syntax:
    .ascii "SyntaxError: unsupported expression"
    .byte 0
err_unexpected:
    .ascii "SyntaxError: unexpected token"
    .byte 0
err_steps:
    .ascii "RuntimeError: step limit exceeded"
    .byte 0
err_depth:
    .ascii "RuntimeError: stack overflow"
    .byte 0
err_lval:
    .ascii "SyntaxError: invalid assignment target"
    .byte 0
err_oom:
    .ascii "RuntimeError: out of memory"
    .byte 0
err_json:
    .ascii "SyntaxError: invalid JSON"
    .byte 0
err_wasm:
    .ascii "RuntimeError: WebAssembly instantiate failed"
    .byte 0

// Phase 4 Web APIs: localStorage, cookie, WebSocket, WebGL, Web Audio
.balign 8
f64_255:
    .xword 0x406fe00000000000    // 255.0
f64_440:
    .xword 0x407b800000000000    // 440.0

s_localStorage:
    .ascii "localStorage"
    .byte 0
s_getItem:
    .ascii "getItem"
    .byte 0
s_setItem:
    .ascii "setItem"
    .byte 0
s_removeItem:
    .ascii "removeItem"
    .byte 0
s_clear:
    .ascii "clear"
    .byte 0
s_cookie:
    .ascii "cookie"
    .byte 0
s_localhost:
    .ascii "localhost"
    .byte 0

s_WebSocket:
    .ascii "WebSocket"
    .byte 0
s_readyState:
    .ascii "readyState"
    .byte 0
s_onmessage:
    .ascii "onmessage"
    .byte 0
s_onopen:
    .ascii "onopen"
    .byte 0
s_onclose:
    .ascii "onclose"
    .byte 0
s_send:
    .ascii "send"
    .byte 0
s_close:
    .ascii "close"
    .byte 0
s_poll:
    .ascii "poll"
    .byte 0
s_ws_hdr1:
    .ascii "GET "
s_ws_hdr2:
    .ascii " HTTP/1.1"
    .byte 13, 10
    .ascii "Host: "
s_ws_hdr3:
    .byte 13, 10
    .ascii "Upgrade: websocket"
    .byte 13, 10
    .ascii "Connection: Upgrade"
    .byte 13, 10
    .ascii "Sec-WebSocket-Key: "
s_ws_hdr4:
    .byte 13, 10
    .ascii "Sec-WebSocket-Version: 13"
    .byte 13, 10, 13, 10
s_ws_101:
    .ascii " 101 "
    .byte 0

s_webgl:
    .ascii "webgl"
    .byte 0
s_exp_webgl:
    .ascii "experimental-webgl"
    .byte 0
s_clearColor:
    .ascii "clearColor"
    .byte 0
s_viewport:
    .ascii "viewport"
    .byte 0
s_enable:
    .ascii "enable"
    .byte 0
s_setMVP:
    .ascii "setMVP"
    .byte 0
s_setLight:
    .ascii "setLight"
    .byte 0
s_setWireframe:
    .ascii "setWireframe"
    .byte 0
s_drawTriangles:
    .ascii "drawTriangles"
    .byte 0
s_drawTorus:
    .ascii "drawTorus"
    .byte 0
s_drawIcosahedron:
    .ascii "drawIcosahedron"
    .byte 0
s_drawCube:
    .ascii "drawCube"
    .byte 0
s_drawPreset:
    .ascii "drawPreset"
    .byte 0
s_COLOR_BUF_BIT:
    .ascii "COLOR_BUFFER_BIT"
    .byte 0
s_DEPTH_BUF_BIT:
    .ascii "DEPTH_BUFFER_BIT"
    .byte 0
s_DEPTH_TEST:
    .ascii "DEPTH_TEST"
    .byte 0
s_TRIANGLES:
    .ascii "TRIANGLES"
    .byte 0

s_AudioContext:
    .ascii "AudioContext"
    .byte 0
s_OfflineAudioCtx:
    .ascii "OfflineAudioContext"
    .byte 0
s_createOsc:
    .ascii "createOscillator"
    .byte 0
s_createGain:
    .ascii "createGain"
    .byte 0
s_getWaveform:
    .ascii "getWaveform"
    .byte 0
s_reset:
    .ascii "reset"
    .byte 0
s_destination:
    .ascii "destination"
    .byte 0
s_sampleRate:
    .ascii "sampleRate"
    .byte 0
s_currentTime:
    .ascii "currentTime"
    .byte 0
s_frequency:
    .ascii "frequency"
    .byte 0
s_gain:
    .ascii "gain"
    .byte 0
s_connect:
    .ascii "connect"
    .byte 0
s_start:
    .ascii "start"
    .byte 0
s_stop:
    .ascii "stop"
    .byte 0
s_sine:
    .ascii "sine"
    .byte 0
s_square:
    .ascii "square"
    .byte 0
s_sawtooth:
    .ascii "sawtooth"
    .byte 0
s_triangle:
    .ascii "triangle"
    .byte 0

// Phase 5 SPA / ES6 / Web API Strings
s_Promise:
    .ascii "Promise"
    .byte 0
s_Map:
    .ascii "Map"
    .byte 0
s_Set:
    .ascii "Set"
    .byte 0
s_ArrayBuffer:
    .ascii "ArrayBuffer"
    .byte 0
s_Int32Array:
    .ascii "Int32Array"
    .byte 0
s_Float32Array:
    .ascii "Float32Array"
    .byte 0
s_Float64Array:
    .ascii "Float64Array"
    .byte 0
s_webgpu:
    .ascii "webgpu"
    .byte 0
s_RegExp:
    .ascii "RegExp"
    .byte 0
s_URL:
    .ascii "URL"
    .byte 0
s_URLSearchParams:
    .ascii "URLSearchParams"
    .byte 0
s_FormData:
    .ascii "FormData"
    .byte 0
s_MutationObserver:
    .ascii "MutationObserver"
    .byte 0
s_Object:
    .ascii "Object"
    .byte 0
s_Array:
    .ascii "Array"
    .byte 0

s_dunder_proto:
    .ascii "__proto__"
    .byte 0
s_prototype:
    .ascii "prototype"
    .byte 0
s_constructor:
    .ascii "constructor"
    .byte 0
s_dunder_ctor:
    .ascii "__ctor__"
    .byte 0
s_dunder_super:
    .ascii "__super__"
    .byte 0
s_dunder_err:
    .ascii "__err"
    .byte 0
s_dunder_on_ok:
    .ascii "__on_ok"
    .byte 0
s_dunder_on_err:
    .ascii "__on_err"
    .byte 0
s_dunder_next_p:
    .ascii "__next_p"
    .byte 0

s_resolve:
    .ascii "resolve"
    .byte 0
s_reject:
    .ascii "reject"
    .byte 0
s_catch:
    .ascii "catch"
    .byte 0
s_set:
    .ascii "set"
    .byte 0
s_get:
    .ascii "get"
    .byte 0
s_has:
    .ascii "has"
    .byte 0
s_delete:
    .ascii "delete"
    .byte 0
s_size:
    .ascii "size"
    .byte 0
s_byteLength:
    .ascii "byteLength"
    .byte 0
s_test:
    .ascii "test"
    .byte 0
s_exec:
    .ascii "exec"
    .byte 0
s_match:
    .ascii "match"
    .byte 0
s_replace:
    .ascii "replace"
    .byte 0
s_source:
    .ascii "source"
    .byte 0
s_flags:
    .ascii "flags"
    .byte 0
s_protocol:
    .ascii "protocol"
    .byte 0
s_hostname:
    .ascii "hostname"
    .byte 0
s_pathname:
    .ascii "pathname"
    .byte 0
s_search:
    .ascii "search"
    .byte 0
s_searchParams:
    .ascii "searchParams"
    .byte 0
s_href:
    .ascii "href"
    .byte 0
s_toString:
    .ascii "toString"
    .byte 0
s_valueOf_vm:
    .ascii "valueOf"
    .byte 0
s_description_vm:
    .ascii "description"
    .byte 0
s_prim_key_vm:
    .ascii "__prim__"
    .byte 0
s_err_null_obj_vm:
    .ascii "Cannot convert undefined or null to object"
    .byte 0
s_err_json_vm:
    .ascii "Invalid JSON"
    .byte 0
s_date_iso_vm:
    .ascii "2026-01-01T00:00:00.000Z"
    .byte 0
.balign 8
f64_nan_vm:
    .xword 0x7ff8000000000000
f64_inf_vm:
    .xword 0x7ff0000000000000
f64_ninf_vm:
    .xword 0xfff0000000000000
f64_2p52_vm:
    .xword 0x4330000000000000
s_append:
    .ascii "append"
    .byte 0
s_observe:
    .ascii "observe"
    .byte 0
s_disconnect:
    .ascii "disconnect"
    .byte 0
s_takeRecords:
    .ascii "takeRecords"
    .byte 0
s_attachShadow:
    .ascii "attachShadow"
    .byte 0
s_shadowRoot:
    .ascii "shadowRoot"
    .byte 0
s_mode:
    .ascii "mode"
    .byte 0
s_closed:
    .ascii "closed"
    .byte 0
s_method:
    .ascii "method"
    .byte 0
s_POST:
    .ascii "POST"
    .byte 0
s_target:
    .ascii "target"
    .byte 0
s_childList:
    .ascii "childList"
    .byte 0
s_attributes:
    .ascii "attributes"
    .byte 0
s_characterData:
    .ascii "characterData"
    .byte 0
s_map:
    .ascii "map"
    .byte 0
s_filter:
    .ascii "filter"
    .byte 0
s_forEach:
    .ascii "forEach"
    .byte 0
s_keys:
    .ascii "keys"
    .byte 0
s_assign:
    .ascii "assign"
    .byte 0
s_create:
    .ascii "create"
    .byte 0
s_isArray:
    .ascii "isArray"
    .byte 0
s_slash_root:
    .byte 0x2f, 0
s_empty_str:
    .ascii ""
    .byte 0

.section .bss, "aw", %nobits
.balign 16
.balign 16
g_local_storage:
    .skip 20480
g_ws_slots:
    .skip 4096
g_webgl_clear_col:
    .skip 32
g_vm_strict:
    .skip 4

.section .data, "aw", %progbits
.balign 4
.global g_js_jit_enabled
.global g_js_jit_used
g_js_jit_enabled:
    .word 1
g_js_jit_used:
    .word 0

.section .text, "ax", %progbits
.balign 16

.global js_vm_init
.global js_vm_free
.global js_run_scripts
.global js_eval
.global js_trigger_click
.global js_vm_get_fn_info
.global js_vm_get_jit_used
.global js_has_raf
.global js_tick_timers
.global js_dispatch_key
// Exports for src/js/es_std.asm & src/js/modules.asm
.global vm_arena_alloc
.global vm_arena_strdup
.global vm_set_error
.global val_copy
.global val_set_null
.global val_set_js_null
.global val_is_truthy
.global val_to_int
.global val_to_f64
.global val_to_str
.global vm_val_eq
.global vm_val_strict_eq
.global vm_hobj_new
.global vm_hobj_get
.global vm_hobj_set
.global vm_hobj_delete
.global vm_hobj_has_own
.global vm_hobj_get_raw
.global vm_harr_new
.global vm_harr_push
.global vm_harr_pop
.global vm_harr_get
.global vm_harr_set
.global vm_harr_join
.global vm_decl_var
.global vm_set_var
.global vm_find_var
.global vm_promise_wrap
.global vm_promise_make_rejected
.global vm_promise_settle
.global vm_promise_then_catch
.global vm_enqueue_mt
.global vm_drain_microtasks
.global js_call_fn
.global js_call_val
.global vm_get_fn_obj
.global vm_get_node_expando
.global json_parse_str
.global json_stringify_val
.global vm_notify_mutation
.global map_js_style_prop
.global vm_exec_arr
.global vm_exec_str
.global vm_exec_map_method
.global vm_exec_set_method
.global vm_exec_regexp_method
.global vm_exec_promise_ns

// ============================================================================
// js_vm_init(rdi=doc_ptr) -> rax = 0 ok, -1 err
// Demand-paged anonymous mmap (kernel zero-initialized; no full memset!).
// ============================================================================
js_vm_init:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    // cmp qword [rbx + DOC_JS_VM_PTR], 0
    ldr x14, [x19, #104]
    cbnz x14, js_vm_init.already
    movz w0, #0x8000    // mov rdi, VM_TOTAL_SIZE
    movk w0, #0x429, lsl #16
    call mem_alloc_pages
    cbz x8, js_vm_init.fail
    mov x21, x8
    mov w0, #0x4000000    // mov rdi, VM_ARENA_CAP
    call mem_alloc_pages
    cbz x8, js_vm_init.fail_vm
    str x8, [x21, #240]    // mov [r12 + VM_ARENA_PTR], rax
    str x19, [x21]    // mov [r12 + VM_DOC], rbx
    mov w14, #-1    // mov dword [r12 + VM_RAF_FN], -1
    str w14, [x21, #264]
    mov w14, #-1    // mov dword [r12 + VM_KEY_EV_OBJ], -1
    str w14, [x21, #284]
    mov w14, #-1    // mov dword [r12 + VM_CUR_CTOR], -1
    str w14, [x21, #336]
    mov w14, #1    // mov dword [r12 + VM_CAN_REGEX], 1
    str w14, [x21, #360]
// Initialize global lexical scope 0
    str wzr, [x21, #364]    // mov dword [r12 + VM_CUR_SCOPE], 0
    mov w14, #1    // mov dword [r12 + VM_SCOPE_COUNT], 1
    str w14, [x21, #368]
    mov w14, #-1    // mov dword [r12 + VM_SCOPES_OFF + SCP_PARENT], -1
    movz x17, #0x7000
    movk x17, #0x409, lsl #16
    str w14, [x21, x17]
    movz x17, #0x7004    // mov dword [r12 + VM_SCOPES_OFF + SCP_COUNT], 0
    movk x17, #0x409, lsl #16
    str wzr, [x21, x17]
    mov w14, #64    // mov dword [r12 + VM_SCOPES_OFF + SCP_CAP], 64
    movz x17, #0x7008
    movk x17, #0x409, lsl #16
    str w14, [x21, x17]
    mov w14, #3    // mov dword [r12 + VM_SCOPES_OFF + SCP_FLAGS], 3
    movz x17, #0x700c
    movk x17, #0x409, lsl #16
    str w14, [x21, x17]
    mov x0, x21
    mov w1, #4096    // mov rsi, 64 * VAR_SIZE
    call vm_arena_alloc
    movz x17, #0x7010    // mov [r12 + VM_SCOPES_OFF + SCP_VARS_PTR], rax
    movk x17, #0x409, lsl #16
    str x8, [x21, x17]
    str x21, [x19, #104]    // mov [rbx + DOC_JS_VM_PTR], r12
// Initialize ES2022+ stdlib, window HOBJ, prototypes & Symbols
    mov x0, x21
    call es_init_vm
js_vm_init.already:
    mov w8, #0
    ldp x21, x19, [x28], #16
    return
js_vm_init.fail_vm:
    mov x0, x21
    movz w1, #0x8000    // mov rsi, VM_TOTAL_SIZE
    movk w1, #0x429, lsl #16
    call mem_free_pages
js_vm_init.fail:
    mov x8, #-1
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// js_vm_free(rdi=doc_ptr)
// ============================================================================
js_vm_free:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x0, x19
    call js_module_reset
    ldr x21, [x19, #104]    // mov r12, [rbx + DOC_JS_VM_PTR]
    cbz x21, js_vm_free.done

// Free JIT code pages
    mov x0, x21
    call js_jit_free

// Close any WebSocket connections owned by this VM
    mov x0, x21
    call vm_ws_close_all

// Free tracked WasmInstance* handles
    mov w22, #0
js_vm_free.wasm_l:
    ldr w15, [x21, #280]    // cmp r13d, [r12 + VM_WASM_COUNT]
    cmp w22, w15
    b.hs js_vm_free.mmaps
    add x16, x21, x22, lsl #3    // mov rdi, [r12 + VM_WASMS_OFF + r13 * 8]
    add x16, x16, #3686400
    ldr x0, [x16, #3200]
    cbz x0, js_vm_free.wasm_n
    call wasm_free
js_vm_free.wasm_n:
    add w22, w22, #1
    b js_vm_free.wasm_l

js_vm_free.mmaps:
    mov w22, #0
js_vm_free.mm_l:
    ldr w15, [x21, #276]    // cmp r13d, [r12 + VM_MMAP_COUNT]
    cmp w22, w15
    b.hs js_vm_free.free_arena
    lsl x22, x22, #4
    add x16, x21, x22    // mov rdi, [r12 + VM_MMAPS_OFF + r13 + MMAP_PTR]
    add x16, x16, #3670016
    ldr x0, [x16, #3200]
    add x16, x21, x22    // mov rsi, [r12 + VM_MMAPS_OFF + r13 + MMAP_LEN]
    add x16, x16, #3670016
    ldr x1, [x16, #3208]
    lsr x22, x22, #4
    cbz x0, js_vm_free.mm_n
    call mem_free_pages
js_vm_free.mm_n:
    add w22, w22, #1
    b js_vm_free.mm_l

js_vm_free.free_arena:
    ldr x0, [x21, #240]    // mov rdi, [r12 + VM_ARENA_PTR]
    cbz x0, js_vm_free.free_vm
    mov w1, #0x4000000    // mov rsi, VM_ARENA_CAP
    call mem_free_pages
js_vm_free.free_vm:
    mov x0, x21
    movz w1, #0x8000    // mov rsi, VM_TOTAL_SIZE
    movk w1, #0x429, lsl #16
    call mem_free_pages
    str xzr, [x19, #104]    // mov qword [rbx + DOC_JS_VM_PTR], 0
js_vm_free.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: vm_mmap_alloc(rdi=vm, rsi=size) -> rax = ptr or 0 (tracked for free)
// ============================================================================
vm_mmap_alloc:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    ldr w8, [x19, #276]    // mov eax, [rbx + VM_MMAP_COUNT]
    cmp w8, #1024    // cmp eax, VM_MAX_MMAPS
    b.hs vm_mmap_alloc.oom
    mov x0, x21
    call mem_alloc_pages
    cbz x8, vm_mmap_alloc.oom
    ldr w3, [x19, #276]    // mov ecx, [rbx + VM_MMAP_COUNT]
    ldr w14, [x19, #276]    // inc dword [rbx + VM_MMAP_COUNT]
    add w14, w14, #1
    str w14, [x19, #276]
    lsl x3, x3, #4
    add x16, x19, x3    // mov [rbx + VM_MMAPS_OFF + rcx + MMAP_PTR], rax
    add x16, x16, #3670016
    str x8, [x16, #3200]
    add x16, x19, x3    // mov [rbx + VM_MMAPS_OFF + rcx + MMAP_LEN], r12
    add x16, x16, #3670016
    str x21, [x16, #3208]
    ldp x21, x19, [x28], #16
    return
vm_mmap_alloc.oom:
    mov x0, x19
    adrp x1, err_oom
    add x1, x1, :lo12:err_oom
    call vm_set_error
    mov w8, #0
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// js_vm_get_fn_info(rdi=vm_ptr, rsi=fn_idx, rdx=out_info_ptr) -> rax = 0 ok, -1 err
// Returns -1 for closure/arrow-expr functions so JIT safely falls back to VM.
// ============================================================================
js_vm_get_fn_info:
    cbz x0, js_vm_get_fn_info.bad
    cbz x2, js_vm_get_fn_info.bad
    cmp w1, #0
    b.mi js_vm_get_fn_info.bad
    ldr w15, [x0, #56]    // cmp esi, [rdi + VM_FN_COUNT]
    cmp w1, w15
    b.hs js_vm_get_fn_info.bad
    mov w8, w1
    mov x13, #384    // imul rax, FN_SIZE
    mul x8, x8, x13
    add x3, x0, x8    // lea rcx, [rdi + VM_FUNCS_OFF + rax]
    add x3, x3, #524288
    add x3, x3, #512
// Skip JIT for closure-capturing, arrow-expr, bound, rest, param-src, or >8-param functions
    ldr w14, [x3, #312]    // cmp dword [rcx + FN_ENV_ID], 0
    cmp w14, #0
    b.ge js_vm_get_fn_info.bad
    ldr w14, [x3, #36]    // cmp dword [rcx + FN_PARAM_COUNT], 8
    cmp w14, #8
    b.hi js_vm_get_fn_info.bad
    ldr w14, [x3, #316]    // test dword [rcx + FN_FLAGS], FN_FLAG_EXPR | FN_FLAG_REST | FN_FLAG_PSRC | FN_FLAG_BOUND
    mov w13, #29
    tst w14, w13
    b.ne js_vm_get_fn_info.bad
    mov x8, x3    // lea rax, [rcx + FN_NAME]
    str x8, [x2]
    ldr w8, [x3, #32]    // mov eax, [rcx + FN_NAME_LEN]
    str w8, [x2, #8]
    ldr w8, [x3, #36]    // mov eax, [rcx + FN_PARAM_COUNT]
    str w8, [x2, #12]
    ldr x8, [x3, #40]    // mov rax, [rcx + FN_BODY_PTR]
    str x8, [x2, #16]
    ldr x8, [x3, #48]    // mov rax, [rcx + FN_BODY_LEN]
    str x8, [x2, #24]
    add x8, x3, #56    // lea rax, [rcx + FN_PARAMS]
    str x8, [x2, #32]
    mov w8, #0
    return
js_vm_get_fn_info.bad:
    mov x8, #-1
    return

// ============================================================================
// js_vm_get_jit_used(rdi=doc_ptr) -> rax = 1 if x86-64 JIT ran on doc, else 0
// ============================================================================
js_vm_get_jit_used:
    cbz x0, js_vm_get_jit_used.global
    ldr x8, [x0, #104]    // mov rax, [rdi + DOC_JS_VM_PTR]
    cbz x8, js_vm_get_jit_used.zero
    ldr w8, [x8, #236]    // mov eax, [rax + VM_JIT_USED]
    return
js_vm_get_jit_used.global:
    adrp x16, g_js_jit_used
    ldr w8, [x16, :lo12:g_js_jit_used]
    return
js_vm_get_jit_used.zero:
    mov w8, #0
    return

// ============================================================================
// Internal: vm_set_error(rdi=vm, rsi=cstr_msg)
// ============================================================================
vm_set_error:
    // cmp dword [rdi + VM_ERROR], 0
    ldr w14, [x0, #36]
    cbnz w14, vm_set_error.done
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov w14, #1    // mov dword [rbx + VM_ERROR], 1
    str w14, [x19, #36]
    mov x0, x21
    call str_len
    cmp x8, #63
    b.ls vm_set_error.len_ok
    mov w8, #63
vm_set_error.len_ok:
    str w8, [x19, #232]    // mov [rbx + VM_ERR_LEN], eax
    add x0, x19, #168    // lea rdi, [rbx + VM_ERR_MSG]
    mov x1, x21
    mov x2, x8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    add x16, x19, x8    // mov byte [rbx + VM_ERR_MSG + rax], 0
    strb wzr, [x16, #168]
    ldp x21, x19, [x28], #16
vm_set_error.done:
    return

// ============================================================================
// Internal: vm_arena_alloc(rdi=vm, rsi=size) -> rax = 8-byte aligned ptr (or 0)
// ============================================================================
vm_arena_alloc:
    ldr w8, [x0, #64]    // mov eax, [rdi + VM_ARENA_USED]
    add w8, w8, #7
    and w8, w8, #0xfffffff8
    mov x3, x8
    add x3, x3, x1
    mov x13, #0x4000000    // cmp rcx, VM_ARENA_CAP
    cmp x3, x13
    b.hi vm_arena_alloc.oom
    str w3, [x0, #64]    // mov [rdi + VM_ARENA_USED], ecx
    ldr x15, [x0, #240]    // add rax, [rdi + VM_ARENA_PTR]
    add x8, x8, x15
    return
vm_arena_alloc.oom:
    adrp x1, err_oom
    add x1, x1, :lo12:err_oom
    call vm_set_error
    mov w8, #0
    return

// ============================================================================
// Internal: vm_arena_strdup(rdi=vm, rsi=src, rdx=len) -> rax = ptr
// ============================================================================
vm_arena_strdup:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    add x1, x22, #1
    call vm_arena_alloc
    cbz x8, vm_arena_strdup.done
    str x8, [x28, #-8]!
    mov x0, x8
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr x8, [x28], #8
    strb wzr, [x8, x22]
vm_arena_strdup.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal: vm_maybe_gc(rdi=vm)
// With 8 MB demand-paged arena & 4096-entry tables, GC stays non-destructive
// to shared lexical scopes while still reclaiming arena if truly needed.
// ============================================================================
vm_maybe_gc:
    return

// ============================================================================
// Value Helpers
// ============================================================================
val_copy:
    ldr x8, [x1]
    str x8, [x0]
    ldr x8, [x1, #8]
    str x8, [x0, #8]
    ldr x8, [x1, #16]
    str x8, [x0, #16]
    return

val_set_null:
    str xzr, [x0]    // mov qword [rdi], JVT_NULL
    str xzr, [x0, #8]
    str xzr, [x0, #16]
    return

// val_set_js_null(rdi=val) -> sets JS `null` (distinct from `undefined` where VAL_DATA=0)
val_set_js_null:
    str xzr, [x0]    // mov qword [rdi], JVT_NULL
    mov x14, #1
    str x14, [x0, #8]
    str xzr, [x0, #16]
    return

// val_is_truthy(rdi=val) -> eax = 1/0
val_is_truthy:
    ldr w8, [x0]    // mov eax, [rdi + VAL_TYPE]
    // cmp eax, JVT_NULL
    cbz w8, val_is_truthy.false
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq val_is_truthy.chk_data
    cmp w8, #17    // cmp eax, JVT_BIGINT
    b.eq val_is_truthy.chk_data
    cmp w8, #3    // cmp eax, JVT_BOOL
    b.eq val_is_truthy.chk_data
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq val_is_truthy.chk_len
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq val_is_truthy.chk_flt
    mov w8, #1
    return
val_is_truthy.chk_data:
    ldr x14, [x0, #8]    // cmp qword [rdi + VAL_DATA], 0
    cmp x14, #0
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return
val_is_truthy.chk_len:
    ldr x14, [x0, #16]    // cmp qword [rdi + VAL_LEN], 0
    cmp x14, #0
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return
val_is_truthy.chk_flt:
    ldr d0, [x0, #8]    // movsd xmm0, [rdi + VAL_DATA]
    movi v1.2d, #0
    fcmp d0, d1
    b.vs val_is_truthy.false
    b.vs .Lt1
    b.ne val_is_truthy.true
.Lt1:
val_is_truthy.false:
    mov w8, #0
    return
val_is_truthy.true:
    mov w8, #1
    return

// str_to_f64(rdi=ptr, rsi=len, rdx=out_f64_ptr) -> rax = consumed bytes
// Parses optional whitespace, sign, integer, .fraction, e/E exponent.
str_to_f64:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // ptr
    mov x21, x1    // len
    mov x22, x2    // out_f64_ptr
    mov w23, #0    // pos
    mov w3, #0    // neg = 0
    movi v0.2d, #0    // val = 0.0

str_to_f64.skip_ws:
    cmp x23, x21
    b.hs str_to_f64.done
    ldrb w14, [x19, x23]
    cmp w14, #32
    b.hi str_to_f64.chk_sign
    add x23, x23, #1
    b str_to_f64.skip_ws

str_to_f64.chk_sign:
    ldrb w14, [x19, x23]
    cmp w14, #45
    b.ne str_to_f64.chk_plus
    mov w3, #1
    add x23, x23, #1
    b str_to_f64.int_part
str_to_f64.chk_plus:
    ldrb w14, [x19, x23]
    cmp w14, #43
    b.ne str_to_f64.int_part
    add x23, x23, #1

str_to_f64.int_part:
    cmp x23, x21
    b.hs str_to_f64.apply_sign
    ldrb w8, [x19, x23]
    sub w8, w8, #48
    cmp w8, #9
    b.hi str_to_f64.chk_dot
    adrp x16, f64_ten
    ldr d16, [x16, :lo12:f64_ten]
    fmul d0, d0, d16
    scvtf d1, w8
    fadd d0, d0, d1
    add x23, x23, #1
    b str_to_f64.int_part

str_to_f64.chk_dot:
    cmp x23, x21
    b.hs str_to_f64.apply_sign
    ldrb w14, [x19, x23]
    cmp w14, #46
    b.ne str_to_f64.chk_exp
    add x23, x23, #1
    adrp x16, f64_one    // scale = 1.0
    ldr d2, [x16, :lo12:f64_one]
str_to_f64.frac_loop:
    cmp x23, x21
    b.hs str_to_f64.chk_exp
    ldrb w8, [x19, x23]
    sub w8, w8, #48
    cmp w8, #9
    b.hi str_to_f64.chk_exp
    adrp x16, f64_ten
    ldr d16, [x16, :lo12:f64_ten]
    fmul d2, d2, d16
    scvtf d1, w8
    fdiv d1, d1, d2
    fadd d0, d0, d1
    add x23, x23, #1
    b str_to_f64.frac_loop

str_to_f64.chk_exp:
    cmp x23, x21
    b.hs str_to_f64.apply_sign
    ldrb w8, [x19, x23]
    and w14, w8, #0xff
    cmp w14, #101
    b.eq str_to_f64.do_exp
    and w14, w8, #0xff
    cmp w14, #69
    b.ne str_to_f64.apply_sign
str_to_f64.do_exp:
    add x23, x23, #1
    mov w2, #0    // exp_neg = 0
    cmp x23, x21
    b.hs str_to_f64.apply_sign
    ldrb w14, [x19, x23]
    cmp w14, #45
    b.ne str_to_f64.exp_plus
    mov w2, #1
    add x23, x23, #1
    b str_to_f64.exp_digits
str_to_f64.exp_plus:
    ldrb w14, [x19, x23]
    cmp w14, #43
    b.ne str_to_f64.exp_digits
    add x23, x23, #1
str_to_f64.exp_digits:
    mov w4, #0    // exp_val
str_to_f64.ed_l:
    cmp x23, x21
    b.hs str_to_f64.exp_apply
    ldrb w8, [x19, x23]
    sub w8, w8, #48
    cmp w8, #9
    b.hi str_to_f64.exp_apply
    mov w13, #10
    mul w4, w4, w13
    add w4, w4, w8
    add x23, x23, #1
    b str_to_f64.ed_l
str_to_f64.exp_apply:
    cmp w4, #308
    b.ls str_to_f64.ea_l
    mov w4, #308
str_to_f64.ea_l:
    cbz w4, str_to_f64.apply_sign
    cbnz w2, str_to_f64.ea_div
    adrp x16, f64_ten
    ldr d16, [x16, :lo12:f64_ten]
    fmul d0, d0, d16
    b str_to_f64.ea_n
str_to_f64.ea_div:
    adrp x16, f64_ten
    ldr d16, [x16, :lo12:f64_ten]
    fdiv d0, d0, d16
str_to_f64.ea_n:
    sub w4, w4, #1
    b str_to_f64.ea_l

str_to_f64.apply_sign:
    cbz w3, str_to_f64.done
    adrp x16, f64_sign_mask
    ldr q16, [x16, :lo12:f64_sign_mask]
    eor v0.16b, v0.16b, v16.16b
str_to_f64.done:
    str d0, [x22]
    mov x8, x23
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// val_to_int(rdi=val) -> rax = int64
val_to_int:
    ldr w8, [x0]    // mov eax, [rdi + VAL_TYPE]
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq val_to_int.ret_data
    cmp w8, #17    // cmp eax, JVT_BIGINT
    b.eq val_to_int.ret_data
    cmp w8, #3    // cmp eax, JVT_BOOL
    b.eq val_to_int.ret_data
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq val_to_int.from_flt
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq val_to_int.parse_str
    mov w8, #0
    return
val_to_int.ret_data:
    ldr x8, [x0, #8]    // mov rax, [rdi + VAL_DATA]
    return
val_to_int.from_flt:
    ldr d16, [x0, #8]    // cvttsd2si rax, qword [rdi + VAL_DATA]
    fmov x12, d16
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d16
    tbnz w12, #31, .Lt2
    mov x8, #0x8000000000000000
.Lt2:
    return
val_to_int.parse_str:
    sub x28, x28, #16
    ldr x1, [x0, #16]    // mov rsi, [rdi + VAL_LEN]
    ldr x0, [x0, #8]    // mov rdi, [rdi + VAL_DATA]
    mov x2, x28
    call dec_to_i64
    ldr x8, [x28]
    add x28, x28, #16
    return

// val_to_f64(rdi=val) -> xmm0 = double
val_to_f64:
    ldr w8, [x0]    // mov eax, [rdi + VAL_TYPE]
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq val_to_f64.ret_flt
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq val_to_f64.from_int
    cmp w8, #3    // cmp eax, JVT_BOOL
    b.eq val_to_f64.from_int
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq val_to_f64.from_str
    movi v0.2d, #0
    return
val_to_f64.ret_flt:
    ldr d0, [x0, #8]    // movsd xmm0, [rdi + VAL_DATA]
    return
val_to_f64.from_int:
    ldr x14, [x0, #8]    // cvtsi2sd xmm0, qword [rdi + VAL_DATA]
    scvtf d0, x14
    return
val_to_f64.from_str:
    sub x28, x28, #24
    ldr x1, [x0, #16]    // mov rsi, [rdi + VAL_LEN]
    ldr x0, [x0, #8]    // mov rdi, [rdi + VAL_DATA]
    mov x2, x28
    call str_to_f64
    ldr d0, [x28]
    add x28, x28, #24
    return

// f64_to_str(xmm0=val, rdi=buf) -> rax = len (buf >= 48 bytes)
f64_to_str:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // buf
    mov w21, #0    // pos

    fcmp d0, d0
    b.vs f64_to_str.is_nan
    fmov x8, d0
    cmp x8, #0
    b.pl f64_to_str.non_neg
    mov w14, #45
    strb w14, [x19]
    add x21, x21, #1
    adrp x16, f64_abs_mask
    ldr q16, [x16, :lo12:f64_abs_mask]
    and v0.16b, v0.16b, v16.16b
f64_to_str.non_neg:
    adrp x16, f64_1e15
    ldr d16, [x16, :lo12:f64_1e15]
    fcmp d0, d16
    b.ge f64_to_str.is_inf

    fmov x12, d0    // int part
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x22, d0
    tbnz w12, #31, .Lt3
    mov x22, #0x8000000000000000
.Lt3:
    scvtf d1, x22
    fsub d0, d0, d1    // frac [0, 1)
    adrp x16, f64_1e6
    ldr d16, [x16, :lo12:f64_1e6]
    fmul d0, d0, d16
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0    // frac_int (0..1000000)
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt4
    mov x8, #0x8000000000000000
.Lt4:
    movz x13, #0x4240
    movk x13, #0xf, lsl #16
    cmp x8, x13
    b.lo f64_to_str.no_carry
    add x22, x22, #1
    sub x8, x8, #999424
    sub x8, x8, #576
f64_to_str.no_carry:
    str x8, [x28, #-8]!    // save frac_int
    mov x0, x22
    add x1, x19, x21
    call i64_to_dec
    add x21, x21, x8
    ldr x8, [x28], #8    // frac_int
    cbz x8, f64_to_str.fin
    mov w14, #46
    strb w14, [x19, x21]
    add x21, x21, #1
// Emit 6 fractional digits
    mov w3, #6
    add x4, x19, x21
    add x4, x4, #5
f64_to_str.fd_l:
    mov w2, #0
    mov w5, #10
    udiv x12, x8, x5
    msub x2, x12, x5, x8
    mov x8, x12
    add w14, w2, #48
    bfi x2, x14, #0, #8
    strb w2, [x4]
    sub x4, x4, #1
    subs w3, w3, #1
    b.ne f64_to_str.fd_l
    add x21, x21, #6
// Trim trailing zeros
f64_to_str.trim0:
    add x16, x19, x21
    ldrb w14, [x16, #-1]
    cmp w14, #48
    b.ne f64_to_str.fin
    sub x21, x21, #1
    b f64_to_str.trim0

f64_to_str.is_nan:
    movz w14, #0x614e
    movk w14, #0x4e, lsl #16
    str w14, [x19]
    mov w8, #3
    b f64_to_str.ret
f64_to_str.is_inf:
    add x0, x19, x21
    adrp x1, s_inf_str
    add x1, x1, :lo12:s_inf_str
    mov w2, #8
    call mem_copy
    add x21, x21, #8
f64_to_str.fin:
    strb wzr, [x19, x21]
    mov x8, x21
f64_to_str.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// val_to_str(rdi=vm, rsi=val, rdx=out_ptr_ptr, rcx=out_len_ptr)
val_to_str:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #56
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3

    ldr w8, [x21]    // mov eax, [r12 + VAL_TYPE]
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq val_to_str.s_str
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq val_to_str.s_int
    cmp w8, #17    // cmp eax, JVT_BIGINT
    b.eq val_to_str.s_int
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq val_to_str.s_flt
    cmp w8, #3    // cmp eax, JVT_BOOL
    b.eq val_to_str.s_bool
    cmp w8, #4    // cmp eax, JVT_NODE
    b.eq val_to_str.s_node
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq val_to_str.s_fn
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.eq val_to_str.s_fn
    cmp w8, #16    // cmp eax, JVT_SYMBOL
    b.eq val_to_str.s_sym
    cmp w8, #6    // cmp eax, JVT_OBJ
    b.eq val_to_str.s_obj
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq val_to_str.s_hobj
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq val_to_str.s_arr
    cmp w8, #10    // cmp eax, JVT_BYTES
    b.eq val_to_str.s_obj
    cmp w8, #11    // cmp eax, JVT_CTX2D
    b.eq val_to_str.s_obj
    cmp w8, #12    // cmp eax, JVT_WASM
    b.eq val_to_str.s_obj
    cmp w8, #13    // cmp eax, JVT_WS
    b.eq val_to_str.s_obj
    cmp w8, #14    // cmp eax, JVT_WEBGL
    b.eq val_to_str.s_obj
    cmp w8, #15    // cmp eax, JVT_AUDIOCTX
    b.eq val_to_str.s_obj
    ldr x14, [x21, #8]    // cmp qword [r12 + VAL_DATA], 1
    cmp x14, #1
    b.eq val_to_str.s_js_null
    adrp x8, s_kw_undefined
    add x8, x8, :lo12:s_kw_undefined
    mov w3, #9
    b val_to_str.store
val_to_str.s_js_null:
    adrp x8, s_kw_null
    add x8, x8, :lo12:s_kw_null
    mov w3, #4
    b val_to_str.store
val_to_str.s_sym:
// Format "Symbol(desc)"
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    mov x2, x28
    add x3, x28, #8
    call es_symbol_desc
    ldr x4, [x28, #8]
    add x1, x4, #9
    mov x0, x19
    call vm_arena_alloc
    cbz x8, val_to_str.s_obj
    str x8, [x28, #-8]!
    mov x0, x8
    adrp x1, s_sym_pfx
    add x1, x1, :lo12:s_sym_pfx
    mov w2, #7
    call mem_copy
    ldr x0, [x28]
    add x0, x0, #7
    ldr x1, [x28, #8]
    ldr x2, [x28, #16]
    call mem_copy
    ldr x8, [x28], #8
    ldr x3, [x28, #8]
    mov w14, #41
    add x16, x8, x3
    strb w14, [x16, #7]
    add x16, x8, x3
    strb wzr, [x16, #8]
    add x3, x3, #8
    b val_to_str.store

val_to_str.s_str:
    ldr x8, [x21, #8]    // mov rax, [r12 + VAL_DATA]
    ldr x3, [x21, #16]    // mov rcx, [r12 + VAL_LEN]
    b val_to_str.store

val_to_str.s_int:
    ldr x0, [x21, #8]    // mov rdi, [r12 + VAL_DATA]
    mov x1, x28
    call i64_to_dec
    mov x0, x19
    mov x1, x28
    mov x2, x8
    str x8, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    b val_to_str.store

val_to_str.s_flt:
    ldr d0, [x21, #8]    // movsd xmm0, [r12 + VAL_DATA]
    mov x0, x28
    call f64_to_str
    mov x0, x19
    mov x1, x28
    mov x2, x8
    str x8, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    b val_to_str.store

val_to_str.s_bool:
    // cmp qword [r12 + VAL_DATA], 0
    ldr x14, [x21, #8]
    cbz x14, val_to_str.s_false
    adrp x8, s_kw_true
    add x8, x8, :lo12:s_kw_true
    mov w3, #4
    b val_to_str.store
val_to_str.s_false:
    adrp x8, s_kw_false
    add x8, x8, :lo12:s_kw_false
    mov w3, #5
    b val_to_str.store

val_to_str.s_arr:
// Join array with ","
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_comma
    add x2, x2, :lo12:s_comma
    mov w3, #1
    mov x4, x22
    mov x5, x23
    call vm_harr_join
    b val_to_str.done_raw

val_to_str.s_node:
    adrp x8, s_elem_str
    add x8, x8, :lo12:s_elem_str
    mov w3, #9
    b val_to_str.store
val_to_str.s_fn:
    adrp x8, s_fn_str
    add x8, x8, :lo12:s_fn_str
    mov w3, #10
    b val_to_str.store
val_to_str.s_hobj:
// Unwrap boxed __prim__ or invoke custom toString() on HOBJ!
    sub x28, x28, #64
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_prim_key_vm
    add x2, x2, :lo12:s_prim_key_vm
    mov w3, #8
    mov x4, x28
    call vm_hobj_get_raw
    cbz w8, val_to_str.sh_ts
    mov x0, x19
    mov x1, x28
    mov x2, x22
    mov x3, x23
    call val_to_str
    add x28, x28, #64
    b val_to_str.done_raw
val_to_str.sh_ts:
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    cbz w8, val_to_str.sh_fb
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.eq val_to_str.sh_call
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    cmp w14, #18
    b.ne val_to_str.sh_fb
    ldr x14, [x28, #8]    // cmp qword [rsp + VAL_DATA], 2  ; NFN_OBJ_TOSTRING -> default
    cmp x14, #2
    b.eq val_to_str.sh_fb
val_to_str.sh_call:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    mov w3, #0
    mov w4, #0
    add x5, x28, #24
    call js_call_val
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq val_to_str.sh_fb
    mov x0, x19
    add x1, x28, #24
    mov x2, x22
    mov x3, x23
    call val_to_str
    add x28, x28, #64
    b val_to_str.done_raw
val_to_str.sh_fb:
    add x28, x28, #64
val_to_str.s_obj:
    adrp x8, s_obj_str
    add x8, x8, :lo12:s_obj_str
    mov w3, #8

val_to_str.store:
    str x8, [x22]
    str x3, [x23]
val_to_str.done_raw:
    add x28, x28, #56
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Heap Object Helpers (JVT_HOBJ)
// ============================================================================

// vm_hobj_new(rdi=vm) -> eax = obj_id (0..255) or -1
vm_hobj_new:
    str x19, [x28, #-8]!
    mov x19, x0
// First try sequential allocation if < VM_MAX_OBJS
    ldr w8, [x19, #248]    // mov eax, [rbx + VM_OBJ_COUNT]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_hobj_new.scan_free
    ldr w14, [x19, #248]    // inc dword [rbx + VM_OBJ_COUNT]
    add w14, w14, #1
    str w14, [x19, #248]
    b vm_hobj_new.init
vm_hobj_new.scan_free:
    mov w8, #0
vm_hobj_new.sf_l:
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_hobj_new.oom
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ACTIVE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x1
    b.eq vm_hobj_new.init
    add w8, w8, #1
    b vm_hobj_new.sf_l
vm_hobj_new.init:
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov dword [rbx + VM_OBJS_OFF + rcx + HOBJ_PROP_COUNT], 0
    add x16, x16, #4288512
    str wzr, [x16, #0]
    mov w14, #1    // mov dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ACTIVE
    add x16, x19, x3
    add x16, x16, #4288512
    str w14, [x16, #4]
    add x16, x19, x3    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], 0
    add x16, x16, #4288512
    str xzr, [x16, #8]
    add x16, x19, x3    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], 0
    add x16, x16, #4288512
    str xzr, [x16, #16]
    ldr x19, [x28], #8
    return
vm_hobj_new.oom:
    mov x0, x19
    adrp x1, err_oom
    add x1, x1, :lo12:err_oom
    call vm_set_error
    mov w8, #-1
    ldr x19, [x28], #8
    return

// vm_hobj_get_raw(rdi=vm, esi=obj_id, rdx=key, rcx=klen, r8=out_val) -> eax = 1 found, 0 miss
// Own-property raw read (does NOT invoke getter or Proxy trap).
vm_hobj_get_raw:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x21, x2
    mov x22, x3
    mov x23, x4
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs vm_hobj_get_raw.miss
    mov x13, #3872    // imul rax, rsi, HOBJ_SIZE
    mul x8, x1, x13
    add x24, x19, x8    // lea r15, [rbx + VM_OBJS_OFF + rax]
    add x24, x24, #4288512
    mov w5, #0
vm_hobj_get_raw.loop:
    ldr w15, [x24]    // cmp r9d, [r15 + HOBJ_PROP_COUNT]
    cmp w5, w15
    b.hs vm_hobj_get_raw.miss
    mov x13, #40    // imul rax, r9, PROP_SIZE
    mul x8, x5, x13
    add x16, x24, x8    // cmp [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN], r13
    ldr x14, [x16, #32]
    cmp x14, x22
    b.ne vm_hobj_get_raw.next
    stp x5, x8, [x28, #-16]!
    add x16, x24, x8    // mov rdi, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x0, [x16, #24]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldp x5, x3, [x28], #16
    cbnz w8, vm_hobj_get_raw.found
vm_hobj_get_raw.next:
    add w5, w5, #1
    b vm_hobj_get_raw.loop
vm_hobj_get_raw.found:
    mov x0, x23
    add x1, x24, x3    // lea rsi, [r15 + HOBJ_PROPS + rcx + PROP_VAL]
    add x1, x1, #40
    call val_copy
    mov w8, #1
    b vm_hobj_get_raw.ret
vm_hobj_get_raw.miss:
    mov w8, #0
vm_hobj_get_raw.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_hobj_has_own(rdi=vm, esi=obj_id, rdx=key, rcx=klen) -> eax = 1/0
vm_hobj_has_own:
    sub x28, x28, #32
    mov x4, x28
    call vm_hobj_get_raw
    add x28, x28, #32
    return

// vm_hobj_delete(rdi=vm, esi=obj_id, rdx=key, rcx=klen) -> eax = 1 deleted, 0 not found
vm_hobj_delete:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #80
    mov x19, x0
    mov w23, w1
    mov x21, x2
    mov x22, x3
    cmp w23, #16384    // cmp r14d, VM_MAX_OBJS
    b.hs vm_hobj_delete.miss
    mov x13, #3872    // imul rax, r14, HOBJ_SIZE
    mul x8, x23, x13
    add x24, x19, x8    // lea r15, [rbx + VM_OBJS_OFF + rax]
    add x24, x24, #4288512
    ldr w14, [x24, #4]    // test dword [r15 + HOBJ_FLAGS], OBJF_FROZEN
    tst w14, #0x80000
    b.ne vm_hobj_delete.miss
// Proxy deleteProperty trap
    ldr w14, [x24, #4]    // test dword [r15 + HOBJ_FLAGS], OBJF_PROXY
    tst w14, #0x10000
    b.eq vm_hobj_delete.del_own
    ldr w1, [x24, #16]    // mov esi, [r15 + HOBJ_EXTRA2]
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs vm_hobj_delete.del_proxy_fwd
    mov x0, x19
    adrp x2, s_deleteProp_k
    add x2, x2, :lo12:s_deleteProp_k
    mov w3, #14
    mov x4, x28
    call vm_hobj_get_raw
    cbz w8, vm_hobj_delete.del_proxy_fwd
// Call handler.deleteProperty(target, key)
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr x8, [x24, #8]    // mov rax, [r15 + HOBJ_EXTRA]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov w14, #2    // mov dword [rsp + 48 + VAL_TYPE], JVT_STR
    str w14, [x28, #48]
    str x21, [x28, #56]    // mov [rsp + 48 + VAL_DATA], r12
    str x22, [x28, #64]    // mov [rsp + 48 + VAL_LEN], r13
    mov x0, x19
    mov x1, x28
    mov w2, #0
    add x3, x28, #24
    mov w4, #2
    add x5, x28, #72
    sub x28, x28, #32
    mov x5, x28
    call js_call_val
    mov x0, x28
    call val_is_truthy
    add x28, x28, #32
    b vm_hobj_delete.ret
vm_hobj_delete.del_proxy_fwd:
    mov x0, x19
    ldr w1, [x24, #8]    // mov esi, [r15 + HOBJ_EXTRA]
    mov x2, x21
    mov x3, x22
    call vm_hobj_delete
    b vm_hobj_delete.ret
vm_hobj_delete.del_own:
    mov w5, #0
vm_hobj_delete.dl:
    ldr w15, [x24]    // cmp r9d, [r15 + HOBJ_PROP_COUNT]
    cmp w5, w15
    b.hs vm_hobj_delete.miss
    mov x13, #40    // imul rax, r9, PROP_SIZE
    mul x8, x5, x13
    add x16, x24, x8    // cmp [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN], r13
    ldr x14, [x16, #32]
    cmp x14, x22
    b.ne vm_hobj_delete.dn
    stp x5, x8, [x28, #-16]!
    add x16, x24, x8    // mov rdi, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x0, [x16, #24]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldp x5, x3, [x28], #16
    cbnz w8, vm_hobj_delete.dfound
vm_hobj_delete.dn:
    add w5, w5, #1
    b vm_hobj_delete.dl
vm_hobj_delete.dfound:
// Swap with last property and decrement HOBJ_PROP_COUNT
    ldr w8, [x24]    // mov eax, [r15 + HOBJ_PROP_COUNT]
    sub w8, w8, #1
    str w8, [x24]    // mov [r15 + HOBJ_PROP_COUNT], eax
    cmp w5, w8
    b.eq vm_hobj_delete.dok
    mov x13, #40    // imul rdx, rax, PROP_SIZE
    mul x2, x8, x13
    add x0, x24, x3    // lea rdi, [r15 + HOBJ_PROPS + rcx]
    add x0, x0, #24
    add x1, x24, x2    // lea rsi, [r15 + HOBJ_PROPS + rdx]
    add x1, x1, #24
    mov w2, #40    // mov edx, PROP_SIZE
    call mem_copy
vm_hobj_delete.dok:
    mov w8, #1
    b vm_hobj_delete.ret
vm_hobj_delete.miss:
    mov w8, #0
vm_hobj_delete.ret:
    add x28, x28, #80
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_hobj_get(rdi=vm, esi=obj_id, rdx=key, rcx=klen, r8=out_val) -> eax = 1 found, 0 miss
// Walks __proto__ prototype chain up to depth 8, invokes Proxy get trap & JVT_ACCESSOR getters!
vm_hobj_get:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #104
    mov x19, x0    // vm
    str w1, [x28, #96]    // orig receiver obj_id
    mov x21, x2    // key
    mov x22, x3    // klen
    mov x23, x4    // out_val
    mov w20, #8    // max prototype chain depth

// Check Proxy get trap on receiver
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs vm_hobj_get.miss
    mov x13, #3872    // imul rax, rsi, HOBJ_SIZE
    mul x8, x1, x13
    add x24, x19, x8    // lea r15, [rbx + VM_OBJS_OFF + rax]
    add x24, x24, #4288512
    ldr w14, [x24, #4]    // test dword [r15 + HOBJ_FLAGS], OBJF_PROXY
    tst w14, #0x10000
    b.eq vm_hobj_get.proto_walk
    ldr w0, [x24, #16]    // mov edi, [r15 + HOBJ_EXTRA2]  ; handler_id
    cmp w0, #16384    // cmp edi, VM_MAX_OBJS
    b.hs vm_hobj_get.proxy_fwd
    mov x0, x19
    ldr w1, [x24, #16]    // mov esi, [r15 + HOBJ_EXTRA2]
    adrp x2, s_get_k
    add x2, x2, :lo12:s_get_k
    mov w3, #3
    mov x4, x28    // trap fn val
    call vm_hobj_get_raw
    cbz w8, vm_hobj_get.proxy_fwd
// Call handler.get(target, key, receiver) with this = handler!
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr x8, [x24, #8]    // mov rax, [r15 + HOBJ_EXTRA]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov w14, #2    // mov dword [rsp + 48 + VAL_TYPE], JVT_STR
    str w14, [x28, #48]
    str x21, [x28, #56]    // mov [rsp + 48 + VAL_DATA], r12
    str x22, [x28, #64]    // mov [rsp + 48 + VAL_LEN], r13
    mov w14, #8    // mov dword [rsp + 72 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #72]
    ldr w8, [x28, #96]
    str x8, [x28, #80]    // mov [rsp + 72 + VAL_DATA], rax
    sub x28, x28, #32
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr x8, [x24, #16]    // mov rax, [r15 + HOBJ_EXTRA2]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    add x1, x28, #32
    mov x2, x28    // this = handler!
    add x3, x28, #56
    mov w4, #3
    mov x5, x23
    call js_call_val
    add x28, x28, #32
    mov w8, #1
    b vm_hobj_get.ret
vm_hobj_get.proxy_fwd:
    ldr w1, [x24, #8]    // mov esi, [r15 + HOBJ_EXTRA]
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs vm_hobj_get.miss

vm_hobj_get.proto_walk:
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs vm_hobj_get.miss
    mov x13, #3872    // imul rax, rsi, HOBJ_SIZE
    mul x8, x1, x13
    add x24, x19, x8    // lea r15, [rbx + VM_OBJS_OFF + rax]
    add x24, x24, #4288512
    mov w5, #0
vm_hobj_get.loop:
    ldr w15, [x24]    // cmp r9d, [r15 + HOBJ_PROP_COUNT]
    cmp w5, w15
    b.hs vm_hobj_get.try_proto
    mov x13, #40    // imul rax, r9, PROP_SIZE
    mul x8, x5, x13
    add x16, x24, x8    // cmp [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN], r13
    ldr x14, [x16, #32]
    cmp x14, x22
    b.ne vm_hobj_get.next
    stp x5, x8, [x28, #-16]!
    str x1, [x28, #-8]!
    add x16, x24, x8    // mov rdi, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x0, [x16, #24]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldp x1, x5, [x28], #16
    ldr x3, [x28], #8
    cbnz w8, vm_hobj_get.found
vm_hobj_get.next:
    add w5, w5, #1
    b vm_hobj_get.loop

vm_hobj_get.try_proto:
    subs w20, w20, #1
    b.eq vm_hobj_get.miss
    mov w5, #0
vm_hobj_get.ploop:
    ldr w15, [x24]    // cmp r9d, [r15 + HOBJ_PROP_COUNT]
    cmp w5, w15
    b.hs vm_hobj_get.try_obj_proto
    mov x13, #40    // imul rax, r9, PROP_SIZE
    mul x8, x5, x13
    add x16, x24, x8    // cmp qword [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN], 9
    ldr x14, [x16, #32]
    cmp x14, #9
    b.ne vm_hobj_get.pnext
    stp x5, x8, [x28, #-16]!
    add x16, x24, x8    // mov rdi, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x0, [x16, #24]
    mov w1, #9
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    call str_eq
    ldp x5, x3, [x28], #16
    cbnz w8, vm_hobj_get.pfound
vm_hobj_get.pnext:
    add w5, w5, #1
    b vm_hobj_get.ploop
vm_hobj_get.pfound:
    add x16, x24, x3    // cmp dword [r15 + HOBJ_PROPS + rcx + PROP_VAL + VAL_TYPE], JVT_HOBJ
    ldr w14, [x16, #40]
    cmp w14, #8
    b.ne vm_hobj_get.miss
    add x16, x24, x3    // mov esi, [r15 + HOBJ_PROPS + rcx + PROP_VAL + VAL_DATA]
    ldr w1, [x16, #48]
    b vm_hobj_get.proto_walk
vm_hobj_get.try_obj_proto:
// Fall back to Object.prototype once (if not already on Object.prototype and key != "__proto__")
    ldr w15, [x19, #376]    // cmp esi, [rbx + VM_PROTO_OBJ]
    cmp w1, w15
    b.eq vm_hobj_get.miss
    cmp x22, #9
    b.ne vm_hobj_get.hop_op
    mov x0, x21
    mov w1, #9
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    call str_eq
    cbnz w8, vm_hobj_get.miss
vm_hobj_get.hop_op:
// If current object is a Promise, hop to Promise.prototype (g_proto_prom) first!
    ldr w14, [x24, #4]    // test dword [r15 + HOBJ_FLAGS], OBJF_PROMISE
    tst w14, #0x2
    b.eq vm_hobj_get.hop_real_op
    adrp x16, g_proto_prom
    ldr w8, [x16, :lo12:g_proto_prom]
    cmp w1, w8
    b.eq vm_hobj_get.hop_real_op
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_hobj_get.hop_real_op
    mov w1, w8
    mov w20, #2
    b vm_hobj_get.proto_walk
vm_hobj_get.hop_real_op:
    ldr w1, [x19, #376]    // mov esi, [rbx + VM_PROTO_OBJ]
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs vm_hobj_get.miss
    mov w20, #1
    b vm_hobj_get.proto_walk

vm_hobj_get.found:
    add x16, x24, x3    // cmp dword [r15 + HOBJ_PROPS + rcx + PROP_VAL + VAL_TYPE], JVT_ACCESSOR
    ldr w14, [x16, #40]
    cmp w14, #19
    b.eq vm_hobj_get.invoke_getter
    mov x0, x23
    add x1, x24, x3    // lea rsi, [r15 + HOBJ_PROPS + rcx + PROP_VAL]
    add x1, x1, #40
    call val_copy
    mov w8, #1
    b vm_hobj_get.ret
vm_hobj_get.invoke_getter:
    add x16, x24, x3    // mov eax, [r15 + HOBJ_PROPS + rcx + PROP_VAL + VAL_DATA]  ; get_fn
    ldr w8, [x16, #48]
    cmp w8, #0
    b.mi vm_hobj_get.get_undef
    mov w14, #5    // mov dword [rsp + VAL_TYPE], JVT_FN
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr w3, [x28, #96]
    str x3, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rcx
    mov x0, x19
    mov x1, x28
    add x2, x28, #24
    mov w3, #0
    mov w4, #0
    mov x5, x23
    call js_call_val
    mov w8, #1
    b vm_hobj_get.ret
vm_hobj_get.get_undef:
    mov x0, x23
    call val_set_null
    mov w8, #1
    b vm_hobj_get.ret
vm_hobj_get.miss:
    mov w8, #0
vm_hobj_get.ret:
    add x28, x28, #104
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_hobj_set(rdi=vm, esi=obj_id, rdx=key, rcx=klen, r8=val_ptr) -> eax = 0 ok, -1 err
// Honors OBJF_FROZEN, Proxy set trap, and JVT_ACCESSOR setters!
vm_hobj_set:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #128
    mov x19, x0    // vm
    str w1, [x28, #112]    // obj_id
    mov x21, x2    // key
    mov x22, x3    // klen
    mov x23, x4    // val_ptr
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs vm_hobj_set.fail
    mov x13, #3872    // imul rax, rsi, HOBJ_SIZE
    mul x8, x1, x13
    add x24, x19, x8    // lea r15, [rbx + VM_OBJS_OFF + rax]
    add x24, x24, #4288512
    ldr w14, [x24, #4]    // test dword [r15 + HOBJ_FLAGS], OBJF_FROZEN
    tst w14, #0x80000
    b.ne vm_hobj_set.ok_ret
// Proxy set trap
    ldr w14, [x24, #4]    // test dword [r15 + HOBJ_FLAGS], OBJF_PROXY
    tst w14, #0x10000
    b.eq vm_hobj_set.own_set
    ldr w1, [x24, #16]    // mov esi, [r15 + HOBJ_EXTRA2]
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs vm_hobj_set.pr_set_fwd
    mov x0, x19
    adrp x2, s_set_k
    add x2, x2, :lo12:s_set_k
    mov w3, #3
    mov x4, x28
    call vm_hobj_get_raw
    cbz w8, vm_hobj_set.pr_set_fwd
// handler.set(target, key, val, receiver) with this = handler!
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr x8, [x24, #8]    // mov rax, [r15 + HOBJ_EXTRA]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov w14, #2    // mov dword [rsp + 48 + VAL_TYPE], JVT_STR
    str w14, [x28, #48]
    str x21, [x28, #56]    // mov [rsp + 48 + VAL_DATA], r12
    str x22, [x28, #64]    // mov [rsp + 48 + VAL_LEN], r13
    add x0, x28, #72
    mov x1, x23
    call val_copy
    sub x28, x28, #32
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr x8, [x24, #16]    // mov rax, [r15 + HOBJ_EXTRA2]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    add x1, x28, #32
    mov x2, x28    // this = handler!
    add x3, x28, #56
    mov w4, #3
    add x5, x28, #128
    call js_call_val
    add x28, x28, #32
    b vm_hobj_set.ok_ret
vm_hobj_set.pr_set_fwd:
    mov x0, x19
    ldr w1, [x24, #8]    // mov esi, [r15 + HOBJ_EXTRA]
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call vm_hobj_set
    b vm_hobj_set.ret

vm_hobj_set.own_set:
    mov w3, #0
vm_hobj_set.loop:
    ldr w15, [x24]    // cmp ecx, [r15 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs vm_hobj_set.add
    mov x13, #40    // imul rax, rcx, PROP_SIZE
    mul x8, x3, x13
    add x16, x24, x8    // cmp [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN], r13
    ldr x14, [x16, #32]
    cmp x14, x22
    b.ne vm_hobj_set.next
    stp x8, x3, [x28, #-16]!
    add x16, x24, x8    // mov rdi, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x0, [x16, #24]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldp x2, x3, [x28], #16
    cbnz w8, vm_hobj_set.upd
vm_hobj_set.next:
    add w3, w3, #1
    b vm_hobj_set.loop
vm_hobj_set.add:
    ldr w3, [x24]    // mov ecx, [r15 + HOBJ_PROP_COUNT]
    cmp w3, #96    // cmp ecx, HOBJ_MAX_PROPS
    b.hs vm_hobj_set.fail
    ldr w14, [x24]    // inc dword [r15 + HOBJ_PROP_COUNT]
    add w14, w14, #1
    str w14, [x24]
    mov x13, #40    // imul rdx, rcx, PROP_SIZE
    mul x2, x3, x13
    str x2, [x28, #-8]!
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_arena_strdup
    ldr x2, [x28], #8
    cbz x8, vm_hobj_set.fail
    add x16, x24, x2    // mov [r15 + HOBJ_PROPS + rdx + PROP_KEY_PTR], rax
    str x8, [x16, #24]
    add x16, x24, x2    // mov [r15 + HOBJ_PROPS + rdx + PROP_KEY_LEN], r13
    str x22, [x16, #32]
    b vm_hobj_set.do_copy
vm_hobj_set.upd:
// If existing slot is JVT_ACCESSOR and new value is NOT JVT_ACCESSOR, invoke setter!
    ldr w14, [x23]    // cmp dword [r14 + VAL_TYPE], JVT_ACCESSOR
    cmp w14, #19
    b.eq vm_hobj_set.do_copy
    add x16, x24, x2    // cmp dword [r15 + HOBJ_PROPS + rdx + PROP_VAL + VAL_TYPE], JVT_ACCESSOR
    ldr w14, [x16, #40]
    cmp w14, #19
    b.ne vm_hobj_set.do_copy
    add x16, x24, x2    // mov eax, [r15 + HOBJ_PROPS + rdx + PROP_VAL + VAL_DATA + 4]  ; set_fn
    ldr w8, [x16, #52]
    cmp w8, #0
    b.mi vm_hobj_set.ok_ret
    mov w14, #5    // mov dword [rsp + VAL_TYPE], JVT_FN
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr w3, [x28, #112]
    str x3, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rcx
    mov x0, x19
    mov x1, x28
    add x2, x28, #24
    mov x3, x23
    mov w4, #1
    add x5, x28, #96
    call js_call_val
    b vm_hobj_set.ok_ret
vm_hobj_set.do_copy:
    add x0, x24, x2    // lea rdi, [r15 + HOBJ_PROPS + rdx + PROP_VAL]
    add x0, x0, #40
    mov x1, x23
    call val_copy
vm_hobj_set.ok_ret:
    mov w8, #0
    b vm_hobj_set.ret
vm_hobj_set.fail:
    mov w8, #-1
vm_hobj_set.ret:
    add x28, x28, #128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// vm_get_fn_obj(rdi=vm, esi=fn_idx) -> eax = HOBJ id (lazily creates .prototype!)
// ============================================================================
vm_get_fn_obj:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov w21, w1
    ldr w15, [x19, #56]    // cmp r12d, [rbx + VM_FN_COUNT]
    cmp w21, w15
    b.hs vm_get_fn_obj.bad
    mov x13, #384    // imul rax, r12, FN_SIZE
    mul x8, x21, x13
    add x16, x19, x8    // mov ecx, [rbx + VM_FUNCS_OFF + rax + FN_OBJ_ID]
    add x16, x16, #524288
    ldr w3, [x16, #832]
    cmp w3, #0
    b.pl vm_get_fn_obj.have
// Lazily allocate backing HOBJ + .prototype HOBJ
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_get_fn_obj.bad
    mov w22, w8
    mov x13, #384    // imul rcx, r12, FN_SIZE
    mul x3, x21, x13
    add x16, x19, x3    // mov [rbx + VM_FUNCS_OFF + rcx + FN_OBJ_ID], r13d
    add x16, x16, #524288
    str w22, [x16, #832]
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_get_fn_obj.ret_r13
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, w22
    adrp x2, s_prototype
    add x2, x2, :lo12:s_prototype
    mov w3, #9
    add x4, x28, #8
    call vm_hobj_set
// proto.constructor = fn
    ldr x1, [x28], #8
    mov w14, #5    // mov dword [rsp + VAL_TYPE], JVT_FN
    str w14, [x28]
    str x21, [x28, #8]    // mov [rsp + VAL_DATA], r12
    mov x0, x19
    adrp x2, s_constructor
    add x2, x2, :lo12:s_constructor
    mov w3, #11
    mov x4, x28
    call vm_hobj_set
vm_get_fn_obj.ret_r13:
    mov w8, w22
    b vm_get_fn_obj.done
vm_get_fn_obj.have:
    mov w8, w3
    b vm_get_fn_obj.done
vm_get_fn_obj.bad:
    mov w8, #-1
vm_get_fn_obj.done:
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// vm_get_node_expando(rdi=vm, esi=node_idx) -> eax = HOBJ id
// Enables arbitrary JS expando properties on DOM nodes (Preact/React/htmx!)
// ============================================================================
vm_get_node_expando:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, w1
    mov w3, #0
    ldr w2, [x19, #416]    // mov edx, [rbx + VM_EXPANDO_CNT]
vm_get_node_expando.l:
    cmp w3, w2
    b.hs vm_get_node_expando.alloc
    add x16, x19, x3, lsl #3    // cmp [rbx + VM_EXPANDOS_OFF + rcx*8], r12d
    add x16, x16, #4247552
    ldr w14, [x16, #256]
    cmp w14, w21
    b.eq vm_get_node_expando.hit
    add w3, w3, #1
    b vm_get_node_expando.l
vm_get_node_expando.hit:
    add x16, x19, x3, lsl #3    // mov eax, [rbx + VM_EXPANDOS_OFF + rcx*8 + 4]
    add x16, x16, #4247552
    ldr w8, [x16, #260]
    ldp x21, x19, [x28], #16
    return
vm_get_node_expando.alloc:
    cmp w2, #4096    // cmp edx, VM_MAX_EXPANDOS
    b.hs vm_get_node_expando.bad
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_get_node_expando.bad
    ldr w3, [x19, #416]    // mov ecx, [rbx + VM_EXPANDO_CNT]
    ldr w14, [x19, #416]    // inc dword [rbx + VM_EXPANDO_CNT]
    add w14, w14, #1
    str w14, [x19, #416]
    add x16, x19, x3, lsl #3    // mov [rbx + VM_EXPANDOS_OFF + rcx*8], r12d
    add x16, x16, #4247552
    str w21, [x16, #256]
    add x16, x19, x3, lsl #3    // mov [rbx + VM_EXPANDOS_OFF + rcx*8 + 4], eax
    add x16, x16, #4247552
    str w8, [x16, #260]
    ldp x21, x19, [x28], #16
    return
vm_get_node_expando.bad:
    mov w8, #-1
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// js_call_val(rdi=vm, rsi=callee_val, rdx=this_val_or_0, rcx=args, r8d=argc, r9=out_val)
// Universal callable invoker: JVT_FN, JVT_NATIVE_FN, Proxy apply trap
// ============================================================================
js_call_val:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64    // [rsp..23]=saved_this, [rsp+24..47]=tmp_val
    mov x19, x0
    mov x21, x1    // callee
    mov x22, x2    // this_val or 0
    mov x23, x3    // args
    mov w24, w4    // argc
    str x5, [x28, #48]    // out_val

    mov x0, x5
    call val_set_null
    cbz x21, js_call_val.done

    ldr w8, [x21]    // mov eax, [r12 + VAL_TYPE]
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq js_call_val.call_fn
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.eq js_call_val.call_nfn
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq js_call_val.call_proxy
    b js_call_val.done

js_call_val.call_fn:
// Save & set VM_THIS_VAL per ES5 strict/non-strict this coercion rules
    mov x0, x28
    add x1, x19, #312    // lea rsi, [rbx + VM_THIS_VAL]
    call val_copy
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #384    // imul rcx, rax, FN_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edx, [rbx + VM_FUNCS_OFF + rcx + FN_FLAGS]
    add x16, x16, #524288
    ldr w2, [x16, #828]
    cbnz x22, js_call_val.cf_has_this
// Plain call (no explicit this): strict -> undefined, non-strict -> window if currently null/undef
    tst w2, #0x20    // test edx, FN_FLAG_STRICT
    b.eq js_call_val.cf_nonstrict_plain
    add x0, x19, #312    // lea rdi, [rbx + VM_THIS_VAL]
    call val_set_null
    b js_call_val.cf_go
js_call_val.cf_nonstrict_plain:
    // cmp dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_NULL
    ldr w14, [x19, #312]
    cbnz w14, js_call_val.cf_go
    mov w14, #8    // mov dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_HOBJ
    str w14, [x19, #312]
    ldr w8, [x19, #372]    // mov eax, [rbx + VM_WINDOW_OBJ]
    str x8, [x19, #320]    // mov [rbx + VM_THIS_VAL + VAL_DATA], rax
    str xzr, [x19, #328]    // mov qword [rbx + VM_THIS_VAL + VAL_LEN], 0
    b js_call_val.cf_go
js_call_val.cf_has_this:
    tst w2, #0x20    // test edx, FN_FLAG_STRICT
    b.ne js_call_val.cf_copy_this
    ldr w8, [x22]    // mov eax, [r13 + VAL_TYPE]
    // cmp eax, JVT_NULL
    cbz w8, js_call_val.cf_win_this
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq js_call_val.cf_box_this
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq js_call_val.cf_box_this
    cmp w8, #3    // cmp eax, JVT_BOOL
    b.eq js_call_val.cf_box_this
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq js_call_val.cf_box_this
js_call_val.cf_copy_this:
    add x0, x19, #312    // lea rdi, [rbx + VM_THIS_VAL]
    mov x1, x22
    call val_copy
    b js_call_val.cf_go
js_call_val.cf_win_this:
    mov w14, #8    // mov dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_HOBJ
    str w14, [x19, #312]
    ldr w8, [x19, #372]    // mov eax, [rbx + VM_WINDOW_OBJ]
    str x8, [x19, #320]    // mov [rbx + VM_THIS_VAL + VAL_DATA], rax
    str xzr, [x19, #328]    // mov qword [rbx + VM_THIS_VAL + VAL_LEN], 0
    b js_call_val.cf_go
js_call_val.cf_box_this:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi js_call_val.cf_copy_this
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, w8
    adrp x2, s_prim_key_vm
    add x2, x2, :lo12:s_prim_key_vm
    mov w3, #8
    mov x4, x22
    call vm_hobj_set
    ldr x8, [x28], #8
    mov w14, #8    // mov dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_HOBJ
    str w14, [x19, #312]
    str x8, [x19, #320]    // mov [rbx + VM_THIS_VAL + VAL_DATA], rax
    str xzr, [x19, #328]    // mov qword [rbx + VM_THIS_VAL + VAL_LEN], 0
js_call_val.cf_go:
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    mov x2, x23
    mov w3, w24
    ldr x4, [x28, #48]
    call js_call_fn
    add x0, x19, #312    // lea rdi, [rbx + VM_THIS_VAL]
    mov x1, x28
    call val_copy
    b js_call_val.done

js_call_val.call_nfn:
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    mov x2, x22
    mov x3, x23
    mov w4, w24
    ldr x5, [x28, #48]
    call es_call_native_fn
    b js_call_val.done

js_call_val.call_proxy:
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs js_call_val.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROXY
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x10000
    b.eq js_call_val.done
    add x16, x19, x3    // mov esi, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr w1, [x16, #16]
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs js_call_val.done
    str x3, [x28, #-8]!
    mov x0, x19
    adrp x2, s_apply_k
    add x2, x2, :lo12:s_apply_k
    mov w3, #5
    add x4, x28, #32
    call vm_hobj_get_raw
    ldr x3, [x28], #8
    cbz w8, js_call_val.done
// Call handler.apply(target, thisArg, argsArr)
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #56]
    mov w3, #0
js_call_val.pa_l:
    cmp w3, w24
    b.hs js_call_val.pa_go
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    mov x0, x19
    ldr w1, [x28, #64]
    add x2, x23, x8
    call vm_harr_push
    ldr x3, [x28], #8
    add w3, w3, #1
    b js_call_val.pa_l
js_call_val.pa_go:
    sub x28, x28, #80
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    mov x0, x19
    mov w1, w8
    adrp x2, s_target
    add x2, x2, :lo12:s_target
    mov w3, #6
    mov x4, x28
    call vm_hobj_get_raw
    add x0, x28, #24
    cbz x22, js_call_val.pa_nt
    mov x1, x22
    call val_copy
    b js_call_val.pa_a3
js_call_val.pa_nt:
    call val_set_null
js_call_val.pa_a3:
    mov w14, #9    // mov dword [rsp + 48 + VAL_TYPE], JVT_ARR
    str w14, [x28, #48]
    ldr w8, [x28, #136]
    str x8, [x28, #56]    // mov [rsp + 48 + VAL_DATA], rax
    mov x0, x19
    add x1, x28, #104
    mov w2, #0
    mov x3, x28
    mov w4, #3
    ldr x5, [x28, #128]
    call js_call_val
    add x28, x28, #80

js_call_val.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Heap Array Helpers (JVT_ARR)
// ============================================================================

// vm_harr_new(rdi=vm, esi=init_cap) -> eax = arr_id or -1
vm_harr_new:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    cmp w21, #8
    b.hs vm_harr_new.cap_ok
    mov w21, #8
vm_harr_new.cap_ok:
    ldr w8, [x19, #252]    // mov eax, [rbx + VM_ARR_COUNT]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs vm_harr_new.scan_free
    mov w22, w8
    ldr w14, [x19, #252]    // inc dword [rbx + VM_ARR_COUNT]
    add w14, w14, #1
    str w14, [x19, #252]
    b vm_harr_new.alloc_arr
vm_harr_new.scan_free:
    mov w22, #0
vm_harr_new.sf_a:
    cmp w22, #16384    // cmp r13d, VM_MAX_ARRS
    b.hs vm_harr_new.oom
    mov x3, x22
    lsl x3, x3, #5
    add x16, x19, x3    // test dword [rbx + VM_ARRS_OFF + rcx + HARR_FLAGS], 1
    add x16, x16, #3686400
    ldr w14, [x16, #3344]
    tst w14, #0x1
    b.eq vm_harr_new.alloc_arr
    add w22, w22, #1
    b vm_harr_new.sf_a
vm_harr_new.alloc_arr:
    mov x13, #24    // imul rsi, r12, VAL_SIZE
    mul x1, x21, x13
    mov x0, x19
    call vm_arena_alloc
    cbz x8, vm_harr_new.fail
    mov x3, x22
    lsl x3, x3, #5
    add x2, x19, x3    // lea rdx, [rbx + VM_ARRS_OFF + rcx]
    add x2, x2, #3686400
    add x2, x2, #3328
    str wzr, [x2]    // mov dword [rdx + HARR_LEN], 0
    str w21, [x2, #4]    // mov [rdx + HARR_CAP], r12d
    str x8, [x2, #8]    // mov [rdx + HARR_DATA], rax
    mov w14, #1    // mov dword [rdx + HARR_FLAGS], 1
    str w14, [x2, #16]
    str wzr, [x2, #20]    // mov dword [rdx + HARR_ALLOC_SZ], 0
    mov w8, w22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
vm_harr_new.oom:
    mov x0, x19
    adrp x1, err_oom
    add x1, x1, :lo12:err_oom
    call vm_set_error
vm_harr_new.fail:
    mov w8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_harr_ensure(rdi=vm, rsi=arr_desc_ptr, edx=need_cap) -> eax = 0 ok, -1 err
vm_harr_ensure:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    ldr w15, [x21, #4]    // cmp edx, [r12 + HARR_CAP]
    cmp w2, w15
    b.ls vm_harr_ensure.ok
    ldr w22, [x21, #4]    // mov r13d, [r12 + HARR_CAP]
    cbnz w22, vm_harr_ensure.grow
    mov w22, #8
vm_harr_ensure.grow:
    cmp w22, w2
    b.hs vm_harr_ensure.alloc
    lsl w22, w22, #1
    cmp w22, #65536
    b.hi vm_harr_ensure.fail
    b vm_harr_ensure.grow
vm_harr_ensure.alloc:
    mov x13, #24    // imul r14, r13, VAL_SIZE
    mul x23, x22, x13
    cmp x23, #16384
    b.hi vm_harr_ensure.use_mmap
    mov x0, x19
    mov x1, x23
    call vm_arena_alloc
    cbz x8, vm_harr_ensure.fail
    mov w3, #0
    b vm_harr_ensure.copy
vm_harr_ensure.use_mmap:
    mov x0, x19
    mov x1, x23
    call vm_mmap_alloc
    cbz x8, vm_harr_ensure.fail
    mov w3, #2
vm_harr_ensure.copy:
    stp x3, x8, [x28, #-16]!
    mov x0, x8
    ldr x1, [x21, #8]    // mov rsi, [r12 + HARR_DATA]
    ldr w8, [x21]    // mov eax, [r12 + HARR_LEN]
    mov x13, #24    // imul rdx, rax, VAL_SIZE
    mul x2, x8, x13
    cbz x2, vm_harr_ensure.no_cp
    call mem_copy
vm_harr_ensure.no_cp:
    ldp x3, x8, [x28], #16
    str x8, [x21, #8]    // mov [r12 + HARR_DATA], rax
    str w22, [x21, #4]    // mov [r12 + HARR_CAP], r13d
    orr w3, w3, #0x1
    str w3, [x21, #16]    // mov [r12 + HARR_FLAGS], ecx
    str w23, [x21, #20]    // mov [r12 + HARR_ALLOC_SZ], r14d
vm_harr_ensure.ok:
    mov w8, #0
    b vm_harr_ensure.ret
vm_harr_ensure.fail:
    mov w8, #-1
vm_harr_ensure.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_harr_push(rdi=vm, esi=arr_id, rdx=val_ptr) -> rax = new_len
vm_harr_push:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x22, x2
    cmp w1, #16384    // cmp esi, VM_MAX_ARRS
    b.hs vm_harr_push.fail
    lsl x1, x1, #5
    add x21, x19, x1    // lea r12, [rbx + VM_ARRS_OFF + rsi]
    add x21, x21, #3686400
    add x21, x21, #3328
    ldr w2, [x21]    // mov edx, [r12 + HARR_LEN]
    add w2, w2, #1
    mov x0, x19
    mov x1, x21
    call vm_harr_ensure
    cmp w8, #0
    b.mi vm_harr_push.fail
    ldr w8, [x21]    // mov eax, [r12 + HARR_LEN]
    mov x13, #24    // imul rcx, rax, VAL_SIZE
    mul x3, x8, x13
    ldr x0, [x21, #8]    // mov rdi, [r12 + HARR_DATA]
    add x0, x0, x3
    mov x1, x22
    call val_copy
    ldr w14, [x21]    // inc dword [r12 + HARR_LEN]
    add w14, w14, #1
    str w14, [x21]
    ldr w8, [x21]    // mov eax, [r12 + HARR_LEN]
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
vm_harr_push.fail:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_harr_get(rdi=vm, esi=arr_id, rdx=idx, rcx=out_val)
vm_harr_get:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x3
    mov x0, x21
    call val_set_null
    cmp w1, #16384    // cmp esi, VM_MAX_ARRS
    b.hs vm_harr_get.done
    cmp x2, #0
    b.mi vm_harr_get.done
    lsl x1, x1, #5
    add x8, x19, x1    // lea rax, [rbx + VM_ARRS_OFF + rsi]
    add x8, x8, #3686400
    add x8, x8, #3328
    ldr w15, [x8]    // cmp edx, [rax + HARR_LEN]
    cmp w2, w15
    b.hs vm_harr_get.done
    mov x13, #24    // imul rcx, rdx, VAL_SIZE
    mul x3, x2, x13
    ldr x1, [x8, #8]    // mov rsi, [rax + HARR_DATA]
    add x1, x1, x3
    mov x0, x21
    call val_copy
vm_harr_get.done:
    ldp x21, x19, [x28], #16
    return

// vm_harr_set(rdi=vm, esi=arr_id, rdx=idx, rcx=val_ptr)
vm_harr_set:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x22, x2    // idx
    mov x23, x3    // val_ptr
    cmp w1, #16384    // cmp esi, VM_MAX_ARRS
    b.hs vm_harr_set.done
    cmp x22, #0
    b.mi vm_harr_set.done
    mov x13, #65535
    cmp x22, x13
    b.hi vm_harr_set.done
    lsl x1, x1, #5
    add x21, x19, x1    // lea r12, [rbx + VM_ARRS_OFF + rsi]
    add x21, x21, #3686400
    add x21, x21, #3328
    add w2, w22, #1
    mov x0, x19
    mov x1, x21
    call vm_harr_ensure
    cmp w8, #0
    b.mi vm_harr_set.done
// Zero-init any gap elements between old len and idx
    ldr w8, [x21]    // mov eax, [r12 + HARR_LEN]
vm_harr_set.gap:
    cmp w8, w22
    b.hs vm_harr_set.store
    mov x13, #24    // imul rcx, rax, VAL_SIZE
    mul x3, x8, x13
    ldr x0, [x21, #8]    // mov rdi, [r12 + HARR_DATA]
    add x0, x0, x3
    str x8, [x28, #-8]!
    call val_set_null
    ldr x8, [x28], #8
    add w8, w8, #1
    b vm_harr_set.gap
vm_harr_set.store:
    mov x13, #24    // imul rcx, r13, VAL_SIZE
    mul x3, x22, x13
    ldr x0, [x21, #8]    // mov rdi, [r12 + HARR_DATA]
    add x0, x0, x3
    mov x1, x23
    call val_copy
    add w8, w22, #1
    ldr w15, [x21]    // cmp eax, [r12 + HARR_LEN]
    cmp w8, w15
    b.ls vm_harr_set.done
    str w8, [x21]    // mov [r12 + HARR_LEN], eax
vm_harr_set.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_harr_pop(rdi=vm, esi=arr_id, rdx=out_val)
vm_harr_pop:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x2
    mov x0, x21
    call val_set_null
    cmp w1, #16384    // cmp esi, VM_MAX_ARRS
    b.hs vm_harr_pop.done
    lsl x1, x1, #5
    add x8, x19, x1    // lea rax, [rbx + VM_ARRS_OFF + rsi]
    add x8, x8, #3686400
    add x8, x8, #3328
    ldr w3, [x8]    // mov ecx, [rax + HARR_LEN]
    cbz w3, vm_harr_pop.done
    sub w3, w3, #1
    str w3, [x8]    // mov [rax + HARR_LEN], ecx
    mov x13, #24    // imul rdx, rcx, VAL_SIZE
    mul x2, x3, x13
    ldr x1, [x8, #8]    // mov rsi, [rax + HARR_DATA]
    add x1, x1, x2
    mov x0, x21
    call val_copy
vm_harr_pop.done:
    ldp x21, x19, [x28], #16
    return

// vm_harr_join(rdi=vm, esi=arr_id, rdx=sep_ptr, rcx=sep_len, r8=out_ptr_ptr, r9=out_len_ptr)
vm_harr_join:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #4096    // [rsp..4095]=join_buf, [rsp+4096..]=saved args/tmp
    sub x28, x28, #64
    mov x19, x0    // vm
    str x2, [x28, #4096]    // sep_ptr
    str x3, [x28, #4104]    // sep_len
    str x4, [x28, #4112]    // out_ptr_ptr
    str x5, [x28, #4120]    // out_len_ptr
    mov w21, #0    // out_pos

    cmp w1, #16384    // cmp esi, VM_MAX_ARRS
    b.hs vm_harr_join.fin
    lsl x1, x1, #5
    add x22, x19, x1    // lea r13, [rbx + VM_ARRS_OFF + rsi]
    add x22, x22, #3686400
    add x22, x22, #3328
    mov w23, #0    // i = 0
vm_harr_join.loop:
    ldr w15, [x22]    // cmp r14d, [r13 + HARR_LEN]
    cmp w23, w15
    b.hs vm_harr_join.fin
    cbz w23, vm_harr_join.elem
    ldr x2, [x28, #4104]
    add x8, x21, x2
    cmp x8, #4090
    b.hi vm_harr_join.fin
    add x0, x28, x21
    ldr x1, [x28, #4096]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x21, x21, x2
vm_harr_join.elem:
    mov x13, #24    // imul rax, r14, VAL_SIZE
    mul x8, x23, x13
    ldr x1, [x22, #8]    // mov rsi, [r13 + HARR_DATA]
    add x1, x1, x8
    // cmp dword [rsi + VAL_TYPE], JVT_NULL
    ldr w14, [x1]
    cbz w14, vm_harr_join.next
    mov x0, x19
    add x2, x28, #4096    // ep
    add x2, x2, #32
    add x3, x28, #4096    // el
    add x3, x3, #40
    call val_to_str
    ldr x2, [x28, #4136]
    mov w3, #4094
    sub x3, x3, x21
    cmp x2, x3
    csel x2, x3, x2, hi
    add x0, x28, x21
    ldr x1, [x28, #4128]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x21, x21, x2
vm_harr_join.next:
    add w23, w23, #1
    b vm_harr_join.loop

vm_harr_join.fin:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_arena_strdup
    ldr x4, [x28, #4112]
    ldr x5, [x28, #4120]
    str x8, [x4]
    str x21, [x5]
    add x28, x28, #4096
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_promise_wrap(rdi=vm, rsi=val_ptr, rdx=out_val)
// Wraps any JsVal in a resolved Promise HOBJ (flattens if already a Promise).
vm_promise_wrap:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_promise_wrap.make_new
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_promise_wrap.make_new
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROMISE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x2
    b.eq vm_promise_wrap.make_new
    mov x0, x22
    mov x1, x21
    call val_copy
    b vm_promise_wrap.ret
vm_promise_wrap.make_new:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_promise_wrap.fail
    mov w3, w8
    mov x13, #3872    // imul rdx, rcx, HOBJ_SIZE
    mul x2, x3, x13
    add x16, x19, x2    // or dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_PROMISE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x2
    str w14, [x16, #4]
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    adrp x2, s_pv_key
    add x2, x2, :lo12:s_pv_key
    mov w3, #3
    mov x4, x21
    call vm_hobj_set
    ldr x3, [x28], #8
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x3, [x22, #8]    // mov [r13 + VAL_DATA], rcx
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b vm_promise_wrap.ret
vm_promise_wrap.fail:
    mov x0, x22
    call val_set_null
vm_promise_wrap.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Lexer
// ============================================================================
is_ident_start:
    and w14, w8, #0xff
    cmp w14, #95
    b.eq is_ident_start.yes
    and w14, w8, #0xff
    cmp w14, #36
    b.eq is_ident_start.yes
    and w3, w8, #0xff
    orr w3, w3, #0x20
    and w14, w3, #0xff
    cmp w14, #97
    b.lo is_ident_start.no
    and w14, w3, #0xff
    cmp w14, #122
    b.hi is_ident_start.no
is_ident_start.yes:
    mov w8, #1
    return
is_ident_start.no:
    mov w8, #0
    return

is_ident_char:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo is_ident_start
    and w14, w8, #0xff
    cmp w14, #57
    b.ls is_ident_char.yes
    b is_ident_start
is_ident_char.yes:
    mov w8, #1
    return

js_lex_next:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0

    ldr w14, [x19, #32]    // inc dword [rbx + VM_STEPS]
    add w14, w14, #1
    str w14, [x19, #32]
    ldr w14, [x19, #32]    // cmp dword [rbx + VM_STEPS], VM_MAX_STEPS
    movz w13, #0xf080
    movk w13, #0x2fa, lsl #16
    cmp w14, w13
    b.ls js_lex_next.steps_ok
    mov x0, x19
    adrp x1, err_steps
    add x1, x1, :lo12:err_steps
    call vm_set_error
    str wzr, [x19, #68]    // mov dword [rbx + VM_TOK_KIND], TOK_EOF
    b js_lex_next.ret

js_lex_next.steps_ok:
    ldr x21, [x19, #8]    // mov r12, [rbx + VM_SRC]
    ldr x22, [x19, #16]    // mov r13, [rbx + VM_SRC_LEN]
    ldr x23, [x19, #24]    // mov r14, [rbx + VM_POS]

js_lex_next.skip:
    cmp x23, x22
    b.hs js_lex_next.eof
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls js_lex_next.skip_inc
    and w14, w8, #0xff
    cmp w14, #47
    b.ne js_lex_next.tok_start
    add x3, x23, #1
    cmp x3, x22
    b.hs js_lex_next.tok_start
    ldrb w2, [x21, x3]
    and w14, w2, #0xff
    cmp w14, #47
    b.eq js_lex_next.line_cmt
    and w14, w2, #0xff
    cmp w14, #42
    b.eq js_lex_next.block_cmt
    b js_lex_next.tok_start

js_lex_next.skip_inc:
    add x23, x23, #1
    b js_lex_next.skip

js_lex_next.line_cmt:
    add x23, x23, #2
js_lex_next.lc_loop:
    cmp x23, x22
    b.hs js_lex_next.eof
    ldrb w14, [x21, x23]
    cmp w14, #10
    b.eq js_lex_next.skip_inc
    add x23, x23, #1
    b js_lex_next.lc_loop

js_lex_next.block_cmt:
    add x23, x23, #2
js_lex_next.bc_loop:
    add x3, x23, #1
    cmp x3, x22
    b.hs js_lex_next.eof
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.ne js_lex_next.bc_inc
    ldrb w14, [x21, x3]
    cmp w14, #47
    b.ne js_lex_next.bc_inc
    add x23, x23, #2
    b js_lex_next.skip
js_lex_next.bc_inc:
    add x23, x23, #1
    b js_lex_next.bc_loop

js_lex_next.eof:
    str x23, [x19, #24]    // mov [rbx + VM_POS], r14
    str wzr, [x19, #68]    // mov dword [rbx + VM_TOK_KIND], TOK_EOF
    str xzr, [x19, #72]    // mov qword [rbx + VM_TOK_PTR], 0
    str xzr, [x19, #80]    // mov qword [rbx + VM_TOK_LEN], 0
    b js_lex_next.ret

js_lex_next.tok_start:
    add x8, x21, x23
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    mov x14, #1    // mov qword [rbx + VM_TOK_LEN], 1
    str x14, [x19, #80]
    ldrb w8, [x21, x23]

    and w14, w8, #0xff
    cmp w14, #34
    b.eq js_lex_next.lex_str
    and w14, w8, #0xff
    cmp w14, #39
    b.eq js_lex_next.lex_str
    and w14, w8, #0xff
    cmp w14, #96
    b.eq js_lex_next.lex_tmpl
    and w14, w8, #0xff
    cmp w14, #48
    b.lo js_lex_next.chk_ident
    and w14, w8, #0xff
    cmp w14, #57
    b.ls js_lex_next.lex_num

js_lex_next.chk_ident:
    call is_ident_start
    cbnz w8, js_lex_next.lex_ident

    ldrb w8, [x21, x23]
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #40
    b.eq js_lex_next.t_lparen
    and w14, w8, #0xff
    cmp w14, #41
    b.eq js_lex_next.t_rparen
    and w14, w8, #0xff
    cmp w14, #123
    b.eq js_lex_next.t_lbrace
    and w14, w8, #0xff
    cmp w14, #125
    b.eq js_lex_next.t_rbrace
    and w14, w8, #0xff
    cmp w14, #91
    b.eq js_lex_next.t_lbrack
    and w14, w8, #0xff
    cmp w14, #93
    b.eq js_lex_next.t_rbrack
    and w14, w8, #0xff
    cmp w14, #59
    b.eq js_lex_next.t_semi
    and w14, w8, #0xff
    cmp w14, #44
    b.eq js_lex_next.t_comma
    and w14, w8, #0xff
    cmp w14, #46
    b.eq js_lex_next.t_dot
    and w14, w8, #0xff
    cmp w14, #63
    b.eq js_lex_next.t_qmark
    and w14, w8, #0xff
    cmp w14, #58
    b.eq js_lex_next.t_colon
    and w14, w8, #0xff
    cmp w14, #37
    b.eq js_lex_next.t_percent
    and w14, w8, #0xff
    cmp w14, #94
    b.eq js_lex_next.t_bxor
    and w14, w8, #0xff
    cmp w14, #126
    b.eq js_lex_next.t_bnot
    and w14, w8, #0xff
    cmp w14, #43
    b.eq js_lex_next.t_plus
    and w14, w8, #0xff
    cmp w14, #45
    b.eq js_lex_next.t_minus
    and w14, w8, #0xff
    cmp w14, #42
    b.eq js_lex_next.t_star
    and w14, w8, #0xff
    cmp w14, #47
    b.eq js_lex_next.t_slash
    and w14, w8, #0xff
    cmp w14, #33
    b.eq js_lex_next.t_bang
    and w14, w8, #0xff
    cmp w14, #61
    b.eq js_lex_next.t_eq
    and w14, w8, #0xff
    cmp w14, #60
    b.eq js_lex_next.t_lt
    and w14, w8, #0xff
    cmp w14, #62
    b.eq js_lex_next.t_gt
    and w14, w8, #0xff
    cmp w14, #38
    b.eq js_lex_next.t_amp
    and w14, w8, #0xff
    cmp w14, #124
    b.eq js_lex_next.t_pipe
    str x23, [x19, #24]    // mov [rbx + VM_POS], r14
    mov w14, #99    // mov dword [rbx + VM_TOK_KIND], TOK_BAD
    str w14, [x19, #68]
    b js_lex_next.ret

js_lex_next.t_lparen:
    mov w14, #4    // .t_lparen:  mov dword [rbx + VM_TOK_KIND], TOK_LPAREN
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_rparen:
    mov w14, #5    // .t_rparen:  mov dword [rbx + VM_TOK_KIND], TOK_RPAREN
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_lbrace:
    mov w14, #6    // .t_lbrace:  mov dword [rbx + VM_TOK_KIND], TOK_LBRACE
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_rbrace:
    mov w14, #7    // .t_rbrace:  mov dword [rbx + VM_TOK_KIND], TOK_RBRACE
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_lbrack:
    mov w14, #35    // .t_lbrack:  mov dword [rbx + VM_TOK_KIND], TOK_LBRACK
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_rbrack:
    mov w14, #36    // .t_rbrack:  mov dword [rbx + VM_TOK_KIND], TOK_RBRACK
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_semi:
    mov w14, #8    // .t_semi:    mov dword [rbx + VM_TOK_KIND], TOK_SEMI
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_comma:
    mov w14, #9    // .t_comma:   mov dword [rbx + VM_TOK_KIND], TOK_COMMA
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_dot:
// Check '...' (TOK_DOTDOTDOT) or leading-dot float '.5'
    add x3, x23, #1
    cmp x3, x22
    b.hs js_lex_next.t_dot_chk_f
    ldrb w14, [x21, x23]
    cmp w14, #46
    b.ne js_lex_next.t_dot_chk_f
    ldrb w14, [x21, x3]
    cmp w14, #46
    b.ne js_lex_next.t_dot_chk_f
    add x23, x23, #2
    mov w14, #48    // mov dword [rbx + VM_TOK_KIND], TOK_DOTDOTDOT
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_dot_chk_f:
    cmp x23, x22
    b.hs js_lex_next.t_dot1
    ldrb w8, [x21, x23]
    sub w8, w8, #48
    cmp w8, #9
    b.hi js_lex_next.t_dot1
    sub x23, x23, #1    // back to '.'
    mov x24, x23
    b js_lex_next.flt_num
js_lex_next.t_dot1:
    mov w14, #10    // mov dword [rbx + VM_TOK_KIND], TOK_DOT
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_qmark:
    cmp x23, x22
    b.hs js_lex_next.t_qm1
    ldrb w14, [x21, x23]
    cmp w14, #63
    b.eq js_lex_next.t_qq
    ldrb w14, [x21, x23]
    cmp w14, #46
    b.ne js_lex_next.t_qm1
// Don't treat ?.5 as optional chaining (that's ternary ? .5)
    add x3, x23, #1
    cmp x3, x22
    b.hs js_lex_next.t_qdot
    ldrb w8, [x21, x3]
    sub w8, w8, #48
    cmp w8, #9
    b.ls js_lex_next.t_qm1
js_lex_next.t_qdot:
    add x23, x23, #1
    mov w14, #49    // mov dword [rbx + VM_TOK_KIND], TOK_QDOT
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_qq:
    add x23, x23, #1
    cmp x23, x22
    b.hs js_lex_next.t_qq2
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_qq2
    add x23, x23, #1
    mov w14, #92    // mov dword [rbx + VM_TOK_KIND], TOK_QQ_EQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_qq2:
    mov w14, #80    // mov dword [rbx + VM_TOK_KIND], TOK_QQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_qm1:
    mov w14, #11    // mov dword [rbx + VM_TOK_KIND], TOK_QMARK
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_colon:
    mov w14, #12    // .t_colon:   mov dword [rbx + VM_TOK_KIND], TOK_COLON
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_percent:
    cmp x23, x22
    b.hs js_lex_next.t_pct1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_pct1
    add x23, x23, #1
    mov w14, #83    // mov dword [rbx + VM_TOK_KIND], TOK_MODEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_pct1:
    mov w14, #17    // mov dword [rbx + VM_TOK_KIND], TOK_PERCENT
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_bxor:
    cmp x23, x22
    b.hs js_lex_next.t_bxor1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_bxor1
    add x23, x23, #1
    mov w14, #86    // mov dword [rbx + VM_TOK_KIND], TOK_XOREQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_bxor1:
    mov w14, #39    // mov dword [rbx + VM_TOK_KIND], TOK_BITXOR
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_bnot:
    mov w14, #40    // .t_bnot:    mov dword [rbx + VM_TOK_KIND], TOK_BITNOT
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_plus:
    cmp x23, x22
    b.hs js_lex_next.t_plus1
    ldrb w14, [x21, x23]
    cmp w14, #43
    b.eq js_lex_next.t_pp
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.eq js_lex_next.t_peq
js_lex_next.t_plus1:
    mov w14, #13    // mov dword [rbx + VM_TOK_KIND], TOK_PLUS
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_pp:
    add x23, x23, #1
    mov w14, #24    // mov dword [rbx + VM_TOK_KIND], TOK_PLUSPLUS
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_peq:
    add x23, x23, #1
    mov w14, #20    // mov dword [rbx + VM_TOK_KIND], TOK_PLUSEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_minus:
    cmp x23, x22
    b.hs js_lex_next.t_minus1
    ldrb w14, [x21, x23]
    cmp w14, #45
    b.eq js_lex_next.t_mm
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.eq js_lex_next.t_meq
js_lex_next.t_minus1:
    mov w14, #14    // mov dword [rbx + VM_TOK_KIND], TOK_MINUS
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_mm:
    add x23, x23, #1
    mov w14, #25    // mov dword [rbx + VM_TOK_KIND], TOK_MINUSMINUS
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_meq:
    add x23, x23, #1
    mov w14, #21    // mov dword [rbx + VM_TOK_KIND], TOK_MINUSEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_star:
    cmp x23, x22
    b.hs js_lex_next.t_star1
    ldrb w14, [x21, x23]
    cmp w14, #42
    b.eq js_lex_next.t_pow
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.eq js_lex_next.t_seq
js_lex_next.t_star1:
    mov w14, #15    // mov dword [rbx + VM_TOK_KIND], TOK_STAR
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_pow:
    add x23, x23, #1
    cmp x23, x22
    b.hs js_lex_next.t_pow1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_pow1
    add x23, x23, #1
    mov w14, #82    // mov dword [rbx + VM_TOK_KIND], TOK_POWEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_pow1:
    mov w14, #81    // mov dword [rbx + VM_TOK_KIND], TOK_POW
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_seq:
    add x23, x23, #1
    mov w14, #22    // mov dword [rbx + VM_TOK_KIND], TOK_STAREQ
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_slash:
    // cmp dword [rbx + VM_CAN_REGEX], 0
    ldr w14, [x19, #360]
    cbnz w14, js_lex_next.lex_regex
    cmp x23, x22
    b.hs js_lex_next.t_slash1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.eq js_lex_next.t_sleq
js_lex_next.t_slash1:
    mov w14, #16    // mov dword [rbx + VM_TOK_KIND], TOK_SLASH
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_sleq:
    add x23, x23, #1
    mov w14, #23    // mov dword [rbx + VM_TOK_KIND], TOK_SLASHEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.lex_regex:
// Scan /pattern/flags literal into VM_TOK_PTR, VM_TOK_LEN, VM_TOK_INT (flags bitmask)
    mov x24, x23    // pattern start (right after opening '/')
    mov w4, #0    // in_class = 0
js_lex_next.rx_scan:
    cmp x23, x22
    b.hs js_lex_next.rx_unterm
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #10
    b.eq js_lex_next.rx_unterm
    and w14, w8, #0xff
    cmp w14, #92
    b.ne js_lex_next.rx_chk_cls
    add x23, x23, #2
    cmp x23, x22
    b.hi js_lex_next.rx_unterm
    b js_lex_next.rx_scan
js_lex_next.rx_chk_cls:
    and w14, w8, #0xff
    cmp w14, #91
    b.ne js_lex_next.rx_chk_clse
    mov w4, #1
    add x23, x23, #1
    b js_lex_next.rx_scan
js_lex_next.rx_chk_clse:
    and w14, w8, #0xff
    cmp w14, #93
    b.ne js_lex_next.rx_chk_end
    mov w4, #0
    add x23, x23, #1
    b js_lex_next.rx_scan
js_lex_next.rx_chk_end:
    cbnz w4, js_lex_next.rx_next
    and w14, w8, #0xff
    cmp w14, #47
    b.eq js_lex_next.rx_found_end
js_lex_next.rx_next:
    add x23, x23, #1
    b js_lex_next.rx_scan
js_lex_next.rx_found_end:
    add x8, x21, x24
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    mov x8, x23
    sub x8, x8, x24
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    add x23, x23, #1    // skip closing '/'
    mov w5, #0    // flags bitmask: bit0='i', bit1='g'
js_lex_next.rx_flags:
    cmp x23, x22
    b.hs js_lex_next.rx_done
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #105
    b.eq js_lex_next.rx_fi
    and w14, w8, #0xff
    cmp w14, #103
    b.eq js_lex_next.rx_fg
    and w14, w8, #0xff
    cmp w14, #109
    b.eq js_lex_next.rx_fskip
    and w14, w8, #0xff
    cmp w14, #115
    b.eq js_lex_next.rx_fskip
    and w14, w8, #0xff
    cmp w14, #117
    b.eq js_lex_next.rx_fskip
    b js_lex_next.rx_done
js_lex_next.rx_fi:
    orr w5, w5, #0x1
    add x23, x23, #1
    b js_lex_next.rx_flags
js_lex_next.rx_fg:
    orr w5, w5, #0x2
    add x23, x23, #1
    b js_lex_next.rx_flags
js_lex_next.rx_fskip:
    add x23, x23, #1
    b js_lex_next.rx_flags
js_lex_next.rx_done:
    str x5, [x19, #88]    // mov [rbx + VM_TOK_INT], r9
    mov w14, #45    // mov dword [rbx + VM_TOK_KIND], TOK_REGEX
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.rx_unterm:
    str x23, [x19, #24]    // mov [rbx + VM_POS], r14
    mov w14, #99    // mov dword [rbx + VM_TOK_KIND], TOK_BAD
    str w14, [x19, #68]
    b js_lex_next.ret

js_lex_next.t_bang:
    cmp x23, x22
    b.hs js_lex_next.t_bang1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_bang1
    add x23, x23, #1
    cmp x23, x22
    b.hs js_lex_next.t_neq
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_neq
    add x23, x23, #1
    mov w14, #47    // mov dword [rbx + VM_TOK_KIND], TOK_SNEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_neq:
    mov w14, #27    // mov dword [rbx + VM_TOK_KIND], TOK_NEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_bang1:
    mov w14, #18    // mov dword [rbx + VM_TOK_KIND], TOK_BANG
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_eq:
    cmp x23, x22
    b.hs js_lex_next.t_ass
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.eq js_lex_next.t_arrow
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_ass
    add x23, x23, #1
    cmp x23, x22
    b.hs js_lex_next.t_eq2
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_eq2
    add x23, x23, #1
    mov w14, #46    // mov dword [rbx + VM_TOK_KIND], TOK_SEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_eq2:
    mov w14, #26    // mov dword [rbx + VM_TOK_KIND], TOK_EQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_arrow:
    add x23, x23, #1
    mov w14, #44    // mov dword [rbx + VM_TOK_KIND], TOK_ARROW
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_ass:
    mov w14, #19    // mov dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_lt:
    cmp x23, x22
    b.hs js_lex_next.t_lt1
    ldrb w14, [x21, x23]
    cmp w14, #60
    b.eq js_lex_next.t_shl
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_lt1
    add x23, x23, #1
    mov w14, #29    // mov dword [rbx + VM_TOK_KIND], TOK_LE
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_shl:
    add x23, x23, #1
    cmp x23, x22
    b.hs js_lex_next.t_shl1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_shl1
    add x23, x23, #1
    mov w14, #87    // mov dword [rbx + VM_TOK_KIND], TOK_SHLEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_shl1:
    mov w14, #41    // mov dword [rbx + VM_TOK_KIND], TOK_SHL
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_lt1:
    mov w14, #28    // mov dword [rbx + VM_TOK_KIND], TOK_LT
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_gt:
    cmp x23, x22
    b.hs js_lex_next.t_gt1
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.eq js_lex_next.t_gt_sh
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_gt1
    add x23, x23, #1
    mov w14, #31    // mov dword [rbx + VM_TOK_KIND], TOK_GE
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_gt_sh:
    add x23, x23, #1
    cmp x23, x22
    b.hs js_lex_next.t_sar
    ldrb w14, [x21, x23]
    cmp w14, #62
    b.eq js_lex_next.t_shr_chk
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_sar
    add x23, x23, #1
    mov w14, #88    // mov dword [rbx + VM_TOK_KIND], TOK_SAREQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_shr_chk:
    add x23, x23, #1
    cmp x23, x22
    b.hs js_lex_next.t_shr1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_shr1
    add x23, x23, #1
    mov w14, #89    // mov dword [rbx + VM_TOK_KIND], TOK_SHREQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_shr1:
    mov w14, #43    // mov dword [rbx + VM_TOK_KIND], TOK_SHR
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_sar:
    mov w14, #42    // mov dword [rbx + VM_TOK_KIND], TOK_SAR
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_gt1:
    mov w14, #30    // mov dword [rbx + VM_TOK_KIND], TOK_GT
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_amp:
    cmp x23, x22
    b.hs js_lex_next.t_band
    ldrb w14, [x21, x23]
    cmp w14, #38
    b.eq js_lex_next.t_land
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_band
    add x23, x23, #1
    mov w14, #84    // mov dword [rbx + VM_TOK_KIND], TOK_ANDEQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_land:
    add x23, x23, #1
    cmp x23, x22
    b.hs js_lex_next.t_land1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_land1
    add x23, x23, #1
    mov w14, #90    // mov dword [rbx + VM_TOK_KIND], TOK_LAND_EQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_land1:
    mov w14, #32    // mov dword [rbx + VM_TOK_KIND], TOK_AND
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_band:
    mov w14, #37    // mov dword [rbx + VM_TOK_KIND], TOK_BITAND
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.t_pipe:
    cmp x23, x22
    b.hs js_lex_next.t_bor
    ldrb w14, [x21, x23]
    cmp w14, #124
    b.eq js_lex_next.t_lor
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_bor
    add x23, x23, #1
    mov w14, #85    // mov dword [rbx + VM_TOK_KIND], TOK_OREQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_lor:
    add x23, x23, #1
    cmp x23, x22
    b.hs js_lex_next.t_lor1
    ldrb w14, [x21, x23]
    cmp w14, #61
    b.ne js_lex_next.t_lor1
    add x23, x23, #1
    mov w14, #91    // mov dword [rbx + VM_TOK_KIND], TOK_LOR_EQ
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_lor1:
    mov w14, #33    // mov dword [rbx + VM_TOK_KIND], TOK_OR
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.t_bor:
    mov w14, #38    // mov dword [rbx + VM_TOK_KIND], TOK_BITOR
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.lex_tmpl:
// Scan template literal `...${...}...` into raw slice TOK_TMPL
    add x23, x23, #1    // skip opening '`'
    mov x24, x23
    mov w4, #0    // ${...} brace depth
js_lex_next.tm_l:
    cmp x23, x22
    b.hs js_lex_next.str_unterm
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne js_lex_next.tm_c1
    add x23, x23, #2
    b js_lex_next.tm_l
js_lex_next.tm_c1:
    cbnz w4, js_lex_next.tm_in_expr
    and w14, w8, #0xff
    cmp w14, #96
    b.eq js_lex_next.tm_end
    and w14, w8, #0xff
    cmp w14, #36
    b.ne js_lex_next.tm_inc
    add x3, x23, #1
    cmp x3, x22
    b.hs js_lex_next.tm_inc
    ldrb w14, [x21, x3]
    cmp w14, #123
    b.ne js_lex_next.tm_inc
    add w4, w4, #1
    add x23, x23, #2
    b js_lex_next.tm_l
js_lex_next.tm_in_expr:
    and w14, w8, #0xff
    cmp w14, #123
    b.ne js_lex_next.tm_rb
    add w4, w4, #1
    b js_lex_next.tm_inc
js_lex_next.tm_rb:
    and w14, w8, #0xff
    cmp w14, #125
    b.ne js_lex_next.tm_inc
    sub w4, w4, #1
js_lex_next.tm_inc:
    add x23, x23, #1
    b js_lex_next.tm_l
js_lex_next.tm_end:
    add x8, x21, x24
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    mov x8, x23
    sub x8, x8, x24
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    add x23, x23, #1    // skip closing '`'
    mov w14, #94    // mov dword [rbx + VM_TOK_KIND], TOK_TMPL
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.lex_num:
    mov x24, x23
    ldrb w14, [x21, x23]
    cmp w14, #48
    b.ne js_lex_next.dec_num
    add x3, x23, #1
    cmp x3, x22
    b.hs js_lex_next.dec_num
    ldrb w8, [x21, x3]
    and w14, w8, #0xff
    cmp w14, #120
    b.eq js_lex_next.hex_num
    and w14, w8, #0xff
    cmp w14, #88
    b.eq js_lex_next.hex_num
    and w14, w8, #0xff
    cmp w14, #98
    b.eq js_lex_next.bin_num
    and w14, w8, #0xff
    cmp w14, #66
    b.eq js_lex_next.bin_num
    and w14, w8, #0xff
    cmp w14, #111
    b.eq js_lex_next.oct_num
    and w14, w8, #0xff
    cmp w14, #79
    b.eq js_lex_next.oct_num
js_lex_next.dec_num:
    mov w8, #0
js_lex_next.dn_loop:
    cmp x23, x22
    b.hs js_lex_next.num_done
    ldrb w3, [x21, x23]
    and w14, w3, #0xff
    cmp w14, #95
    b.ne js_lex_next.dn_c1
    add x23, x23, #1
    b js_lex_next.dn_loop
js_lex_next.dn_c1:
    and w14, w3, #0xff
    cmp w14, #46
    b.eq js_lex_next.flt_num
    and w14, w3, #0xff
    cmp w14, #101
    b.eq js_lex_next.flt_num
    and w14, w3, #0xff
    cmp w14, #69
    b.eq js_lex_next.flt_num
    and w14, w3, #0xff
    cmp w14, #110
    b.eq js_lex_next.bigint_num
    sub w3, w3, #48
    cmp w3, #9
    b.hi js_lex_next.num_done
    mov x13, #10
    mul x8, x8, x13
    add x8, x8, x3
    add x23, x23, #1
    b js_lex_next.dn_loop

js_lex_next.bin_num:
    add x23, x23, #2
    mov w8, #0
js_lex_next.bn_l:
    cmp x23, x22
    b.hs js_lex_next.num_done
    ldrb w3, [x21, x23]
    and w14, w3, #0xff
    cmp w14, #95
    b.eq js_lex_next.bn_sk
    and w14, w3, #0xff
    cmp w14, #110
    b.eq js_lex_next.bigint_num
    sub w3, w3, #48
    cmp w3, #1
    b.hi js_lex_next.num_done
    lsl x8, x8, #1
    orr x8, x8, x3
js_lex_next.bn_sk:
    add x23, x23, #1
    b js_lex_next.bn_l

js_lex_next.oct_num:
    add x23, x23, #2
    mov w8, #0
js_lex_next.on_l:
    cmp x23, x22
    b.hs js_lex_next.num_done
    ldrb w3, [x21, x23]
    and w14, w3, #0xff
    cmp w14, #95
    b.eq js_lex_next.on_sk
    and w14, w3, #0xff
    cmp w14, #110
    b.eq js_lex_next.bigint_num
    sub w3, w3, #48
    cmp w3, #7
    b.hi js_lex_next.num_done
    lsl x8, x8, #3
    orr x8, x8, x3
js_lex_next.on_sk:
    add x23, x23, #1
    b js_lex_next.on_l

js_lex_next.bigint_num:
    add x23, x23, #1    // consume 'n'
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
    mov w14, #93    // mov dword [rbx + VM_TOK_KIND], TOK_BIGINT
    str w14, [x19, #68]
    mov x8, x23
    sub x8, x8, x24
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    b js_lex_next.save_pos

js_lex_next.flt_num:
    add x0, x21, x24
    mov x1, x22
    sub x1, x1, x24
    add x2, x19, #88    // lea rdx, [rbx + VM_TOK_INT]
    call str_to_f64
    add x23, x24, x8
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    mov w14, #34    // mov dword [rbx + VM_TOK_KIND], TOK_FLOAT
    str w14, [x19, #68]
    b js_lex_next.save_pos

js_lex_next.hex_num:
    add x23, x23, #2
    add x0, x21, x23
    mov x1, x22
    sub x1, x1, x23
    add x2, x19, #88    // lea rdx, [rbx + VM_TOK_INT]
    call hex_to_u64
    add x23, x23, x8
    cmp x23, x22
    b.hs js_lex_next.hex_int
    ldrb w14, [x21, x23]
    cmp w14, #110
    b.ne js_lex_next.hex_int
    add x23, x23, #1
    mov w14, #93    // mov dword [rbx + VM_TOK_KIND], TOK_BIGINT
    str w14, [x19, #68]
    b js_lex_next.hex_len
js_lex_next.hex_int:
    mov w14, #1    // mov dword [rbx + VM_TOK_KIND], TOK_INT
    str w14, [x19, #68]
js_lex_next.hex_len:
    mov x8, x23
    sub x8, x8, x24
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    b js_lex_next.save_pos

js_lex_next.num_done:
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
    mov w14, #1    // mov dword [rbx + VM_TOK_KIND], TOK_INT
    str w14, [x19, #68]
    mov x8, x23
    sub x8, x8, x24
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    b js_lex_next.save_pos

js_lex_next.lex_str:
    bfi x24, x8, #0, #8    // quote char
    add x23, x23, #1
    ldr w8, [x19, #64]    // mov eax, [rbx + VM_ARENA_USED]
    add w8, w8, #7
    and w8, w8, #0xfffffff8
    ldr x4, [x19, #240]    // mov r8, [rbx + VM_ARENA_PTR]
    add x4, x4, x8    // dst start
    mov w5, #0    // out_len
    mov w9, #0x4000000    // mov r10, VM_ARENA_CAP
    sub x9, x9, x8
    cmp x9, #2
    b.lo js_lex_next.str_oom
    sub x9, x9, #1
js_lex_next.str_loop:
    cmp x23, x22
    b.hs js_lex_next.str_unterm
    ldrb w8, [x21, x23]
    add x23, x23, #1
    and w14, w8, #0xff
    and w15, w24, #0xff
    cmp w14, w15
    b.eq js_lex_next.str_done
    and w14, w8, #0xff
    cmp w14, #92
    b.ne js_lex_next.str_emit
    cmp x23, x22
    b.hs js_lex_next.str_unterm
    ldrb w8, [x21, x23]
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #110
    b.ne js_lex_next.esc_t
    mov w14, #10
    bfi x8, x14, #0, #8
    b js_lex_next.str_emit
js_lex_next.esc_t:
    and w14, w8, #0xff
    cmp w14, #116
    b.ne js_lex_next.esc_r
    mov w14, #9
    bfi x8, x14, #0, #8
    b js_lex_next.str_emit
js_lex_next.esc_r:
    and w14, w8, #0xff
    cmp w14, #114
    b.ne js_lex_next.esc_0
    mov w14, #13
    bfi x8, x14, #0, #8
    b js_lex_next.str_emit
js_lex_next.esc_0:
    and w14, w8, #0xff
    cmp w14, #48
    b.ne js_lex_next.esc_x
    mov w8, #0
    b js_lex_next.str_emit
js_lex_next.esc_x:
    and w14, w8, #0xff
    cmp w14, #120
    b.ne js_lex_next.esc_u
    add x3, x23, #2
    cmp x3, x22
    b.hi js_lex_next.str_emit
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    sub x28, x28, #16
    add x0, x21, x23
    mov w1, #2
    mov x2, x28
    call hex_to_u64
    ldr x8, [x28]
    add x28, x28, #16
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x23, x23, #2
    b js_lex_next.str_emit
js_lex_next.esc_u:
    and w14, w8, #0xff
    cmp w14, #117
    b.ne js_lex_next.esc_nlc
    add x3, x23, #4
    cmp x3, x22
    b.hi js_lex_next.str_emit
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    sub x28, x28, #16
    add x0, x21, x23
    mov w1, #4
    mov x2, x28
    call hex_to_u64
    ldr x8, [x28]
    add x28, x28, #16
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x23, x23, #4
    b js_lex_next.str_emit
js_lex_next.esc_nlc:
    and w14, w8, #0xff
    cmp w14, #10
    b.eq js_lex_next.str_loop
js_lex_next.str_emit:
    cmp x5, x9
    b.hs js_lex_next.str_loop
    strb w8, [x4, x5]
    add x5, x5, #1
    b js_lex_next.str_loop
js_lex_next.str_done:
    strb wzr, [x4, x5]
    mov x8, x4
    ldr x15, [x19, #240]    // sub rax, [rbx + VM_ARENA_PTR]
    sub x8, x8, x15
    add x8, x8, x5
    add x8, x8, #1
    str w8, [x19, #64]    // mov [rbx + VM_ARENA_USED], eax
    str x4, [x19, #72]    // mov [rbx + VM_TOK_PTR], r8
    str x5, [x19, #80]    // mov [rbx + VM_TOK_LEN], r9
    mov w14, #2    // mov dword [rbx + VM_TOK_KIND], TOK_STR
    str w14, [x19, #68]
    b js_lex_next.save_pos
js_lex_next.str_unterm:
    str x23, [x19, #24]    // mov [rbx + VM_POS], r14
    mov w14, #99    // mov dword [rbx + VM_TOK_KIND], TOK_BAD
    str w14, [x19, #68]
    b js_lex_next.ret
js_lex_next.str_oom:
    mov x0, x19
    adrp x1, err_oom
    add x1, x1, :lo12:err_oom
    call vm_set_error
    str wzr, [x19, #68]    // mov dword [rbx + VM_TOK_KIND], TOK_EOF
    b js_lex_next.ret

js_lex_next.lex_ident:
    mov x24, x23
    add x23, x23, #1
js_lex_next.id_loop:
    cmp x23, x22
    b.hs js_lex_next.id_done
    ldrb w8, [x21, x23]
    call is_ident_char
    cbz w8, js_lex_next.id_done
    add x23, x23, #1
    b js_lex_next.id_loop
js_lex_next.id_done:
    mov x4, x23
    sub x4, x4, x24
    str x4, [x19, #80]    // mov [rbx + VM_TOK_LEN], r8
    str x23, [x19, #24]    // mov [rbx + VM_POS], r14

    mov w3, #0
    adrp x5, kw_table
    add x5, x5, :lo12:kw_table
js_lex_next.kw_loop:
    cmp w3, #37    // cmp ecx, KW_COUNT
    b.hs js_lex_next.is_ident
    mov x8, x3
    lsl x8, x8, #4
    add x16, x5, x8
    ldr w2, [x16, #8]
    cmp x2, x4
    b.ne js_lex_next.kw_next
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    add x0, x21, x24
    mov x1, x4
    ldr x2, [x5, x8]
    mov x3, x4
    call str_eq
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    cbnz w8, js_lex_next.kw_hit
js_lex_next.kw_next:
    add w3, w3, #1
    b js_lex_next.kw_loop
js_lex_next.kw_hit:
    mov x8, x3
    lsl x8, x8, #4
    add x16, x5, x8
    ldr w8, [x16, #12]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    b js_lex_next.ret

js_lex_next.is_ident:
    mov w14, #3    // mov dword [rbx + VM_TOK_KIND], TOK_IDENT
    str w14, [x19, #68]
    b js_lex_next.ret

js_lex_next.save_pos:
    str x23, [x19, #24]    // mov [rbx + VM_POS], r14
js_lex_next.ret:
// Update VM_CAN_REGEX based on emitted token kind
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    mov w14, #1    // mov dword [rbx + VM_CAN_REGEX], 1
    str w14, [x19, #360]
    cmp w8, #1    // cmp eax, TOK_INT
    b.eq js_lex_next.no_rx
    cmp w8, #34    // cmp eax, TOK_FLOAT
    b.eq js_lex_next.no_rx
    cmp w8, #2    // cmp eax, TOK_STR
    b.eq js_lex_next.no_rx
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.eq js_lex_next.no_rx
    cmp w8, #5    // cmp eax, TOK_RPAREN
    b.eq js_lex_next.no_rx
    cmp w8, #36    // cmp eax, TOK_RBRACK
    b.eq js_lex_next.no_rx
    cmp w8, #7    // cmp eax, TOK_RBRACE
    b.eq js_lex_next.no_rx
    cmp w8, #24    // cmp eax, TOK_PLUSPLUS
    b.eq js_lex_next.no_rx
    cmp w8, #25    // cmp eax, TOK_MINUSMINUS
    b.eq js_lex_next.no_rx
    cmp w8, #45    // cmp eax, TOK_REGEX
    b.eq js_lex_next.no_rx
    cmp w8, #93    // cmp eax, TOK_BIGINT
    b.eq js_lex_next.no_rx
    cmp w8, #94    // cmp eax, TOK_TMPL
    b.eq js_lex_next.no_rx
    cmp w8, #59    // cmp eax, KW_TRUE
    b.eq js_lex_next.no_rx
    cmp w8, #60    // cmp eax, KW_FALSE
    b.eq js_lex_next.no_rx
    cmp w8, #61    // cmp eax, KW_NULL
    b.eq js_lex_next.no_rx
    cmp w8, #62    // cmp eax, KW_UNDEFINED
    b.eq js_lex_next.no_rx
    cmp w8, #74    // cmp eax, KW_THIS
    b.ne js_lex_next.ret_pop
js_lex_next.no_rx:
    str wzr, [x19, #360]    // mov dword [rbx + VM_CAN_REGEX], 0
js_lex_next.ret_pop:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

js_expect:
    ldr w14, [x0, #68]    // cmp [rdi + VM_TOK_KIND], esi
    cmp w14, w1
    b.ne js_expect.bad
    call js_lex_next
    mov w8, #1
    return
js_expect.bad:
    adrp x1, err_unexpected
    add x1, x1, :lo12:err_unexpected
    call vm_set_error
    mov w8, #0
    return

// ============================================================================
// Source Scanners: vm_scan_brace & vm_scan_arrow_expr
// ============================================================================

// vm_scan_brace(rdi=vm) -> rax = byte index of matching '}' (or -1)
// Assumes VM_TOK_KIND == TOK_LBRACE, so VM_POS is right after '{'.
vm_scan_brace:
    ldr x4, [x0, #8]    // mov r8, [rdi + VM_SRC]
    ldr x5, [x0, #16]    // mov r9, [rdi + VM_SRC_LEN]
    ldr x8, [x0, #24]    // mov rax, [rdi + VM_POS]
    mov w3, #1    // brace depth
vm_scan_brace.loop:
    cmp x8, x5
    b.hs vm_scan_brace.fail
    ldrb w2, [x4, x8]
    and w14, w2, #0xff
    cmp w14, #34
    b.eq vm_scan_brace.str
    and w14, w2, #0xff
    cmp w14, #39
    b.eq vm_scan_brace.str
    and w14, w2, #0xff
    cmp w14, #47
    b.eq vm_scan_brace.cmt
    and w14, w2, #0xff
    cmp w14, #123
    b.ne vm_scan_brace.chk_rb
    add w3, w3, #1
    add x8, x8, #1
    b vm_scan_brace.loop
vm_scan_brace.chk_rb:
    and w14, w2, #0xff
    cmp w14, #125
    b.ne vm_scan_brace.inc
    subs w3, w3, #1
    b.eq vm_scan_brace.found
    add x8, x8, #1
    b vm_scan_brace.loop
vm_scan_brace.str:
    bfi x9, x2, #0, #8
    add x8, x8, #1
vm_scan_brace.str_l:
    cmp x8, x5
    b.hs vm_scan_brace.fail
    ldrb w2, [x4, x8]
    add x8, x8, #1
    and w14, w2, #0xff
    cmp w14, #92
    b.ne vm_scan_brace.str_q
    add x8, x8, #1
    b vm_scan_brace.str_l
vm_scan_brace.str_q:
    and w14, w2, #0xff
    and w15, w9, #0xff
    cmp w14, w15
    b.ne vm_scan_brace.str_l
    b vm_scan_brace.loop
vm_scan_brace.cmt:
    add x9, x8, #1
    cmp x9, x5
    b.hs vm_scan_brace.inc
    ldrb w14, [x4, x9]
    cmp w14, #47
    b.eq vm_scan_brace.lcmt
    ldrb w14, [x4, x9]
    cmp w14, #42
    b.eq vm_scan_brace.bcmt
    b vm_scan_brace.inc
vm_scan_brace.lcmt:
    add x8, x8, #2
vm_scan_brace.lcl:
    cmp x8, x5
    b.hs vm_scan_brace.loop
    ldrb w14, [x4, x8]
    cmp w14, #10
    b.eq vm_scan_brace.inc
    add x8, x8, #1
    b vm_scan_brace.lcl
vm_scan_brace.bcmt:
    add x8, x8, #2
vm_scan_brace.bcl:
    add x9, x8, #1
    cmp x9, x5
    b.hs vm_scan_brace.fail
    ldrb w14, [x4, x8]
    cmp w14, #42
    b.ne vm_scan_brace.bci
    ldrb w14, [x4, x9]
    cmp w14, #47
    b.ne vm_scan_brace.bci
    add x8, x8, #2
    b vm_scan_brace.loop
vm_scan_brace.bci:
    add x8, x8, #1
    b vm_scan_brace.bcl
vm_scan_brace.inc:
    add x8, x8, #1
    b vm_scan_brace.loop
vm_scan_brace.found:
    return
vm_scan_brace.fail:
    mov x8, #-1
    return

// vm_scan_arrow_expr(rdi=vm, rsi=start_pos) -> rax = end_pos
// Scans single-expression arrow body until unnested ',', ')', ']', '}', ';', or EOF.
vm_scan_arrow_expr:
    ldr x4, [x0, #8]    // mov r8, [rdi + VM_SRC]
    ldr x5, [x0, #16]    // mov r9, [rdi + VM_SRC_LEN]
    mov x8, x1
    mov w3, #0    // nesting depth
vm_scan_arrow_expr.loop:
    cmp x8, x5
    b.hs vm_scan_arrow_expr.done
    ldrb w2, [x4, x8]
    and w14, w2, #0xff
    cmp w14, #34
    b.eq vm_scan_arrow_expr.str
    and w14, w2, #0xff
    cmp w14, #39
    b.eq vm_scan_arrow_expr.str
    and w14, w2, #0xff
    cmp w14, #40
    b.eq vm_scan_arrow_expr.open
    and w14, w2, #0xff
    cmp w14, #91
    b.eq vm_scan_arrow_expr.open
    and w14, w2, #0xff
    cmp w14, #123
    b.eq vm_scan_arrow_expr.open
    and w14, w2, #0xff
    cmp w14, #41
    b.eq vm_scan_arrow_expr.close
    and w14, w2, #0xff
    cmp w14, #93
    b.eq vm_scan_arrow_expr.close
    and w14, w2, #0xff
    cmp w14, #125
    b.eq vm_scan_arrow_expr.close
    cbnz w3, vm_scan_arrow_expr.inc
    and w14, w2, #0xff
    cmp w14, #44
    b.eq vm_scan_arrow_expr.done
    and w14, w2, #0xff
    cmp w14, #59
    b.eq vm_scan_arrow_expr.done
    b vm_scan_arrow_expr.inc
vm_scan_arrow_expr.open:
    add w3, w3, #1
    add x8, x8, #1
    b vm_scan_arrow_expr.loop
vm_scan_arrow_expr.close:
    cbz w3, vm_scan_arrow_expr.done
    sub w3, w3, #1
    add x8, x8, #1
    b vm_scan_arrow_expr.loop
vm_scan_arrow_expr.str:
    bfi x9, x2, #0, #8
    add x8, x8, #1
vm_scan_arrow_expr.str_l:
    cmp x8, x5
    b.hs vm_scan_arrow_expr.done
    ldrb w2, [x4, x8]
    add x8, x8, #1
    and w14, w2, #0xff
    cmp w14, #92
    b.ne vm_scan_arrow_expr.str_q
    add x8, x8, #1
    b vm_scan_arrow_expr.str_l
vm_scan_arrow_expr.str_q:
    and w14, w2, #0xff
    and w15, w9, #0xff
    cmp w14, w15
    b.ne vm_scan_arrow_expr.str_l
    b vm_scan_arrow_expr.loop
vm_scan_arrow_expr.inc:
    add x8, x8, #1
    b vm_scan_arrow_expr.loop
vm_scan_arrow_expr.done:
    return

// ============================================================================
// Shared Lexical Scope Chain & Function Hoisting Engine
// ============================================================================

// vm_scope_new(rdi=vm, esi=parent_id, edx=is_fn_scope) -> eax = scope_id (or 0 on overflow)
vm_scope_new:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov w22, w2
    ldr w8, [x19, #368]    // mov eax, [rbx + VM_SCOPE_COUNT]
    cmp w8, #65536    // cmp eax, VM_MAX_SCOPES
    b.hs vm_scope_new.full
    ldr w14, [x19, #368]    // inc dword [rbx + VM_SCOPE_COUNT]
    add w14, w14, #1
    str w14, [x19, #368]
    mov w3, w8
    lsl x3, x3, #5
    add x2, x19, x3    // lea rdx, [rbx + VM_SCOPES_OFF + rcx]
    movz x13, #0x7000
    movk x13, #0x409, lsl #16
    add x2, x2, x13
    str w21, [x2]    // mov [rdx + SCP_PARENT], r12d
    str wzr, [x2, #4]    // mov dword [rdx + SCP_COUNT], 0
    str wzr, [x2, #8]    // mov dword [rdx + SCP_CAP], 0
    mov w8, #1
    cbz w22, vm_scope_new.nf
    orr w8, w8, #0x2
vm_scope_new.nf:
    str w8, [x2, #12]    // mov [rdx + SCP_FLAGS], eax
    str xzr, [x2, #16]    // mov qword [rdx + SCP_VARS_PTR], 0
    ldr w8, [x19, #368]    // mov eax, [rbx + VM_SCOPE_COUNT]
    sub w8, w8, #1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
vm_scope_new.full:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: vm_scope_ensure(rdi=vm, rsi=scope_ptr, edx=need) -> eax = 0 ok, -1 err
vm_scope_ensure:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    ldr w15, [x21, #8]    // cmp edx, [r12 + SCP_CAP]
    cmp w2, w15
    b.ls vm_scope_ensure.ok
    ldr w22, [x21, #8]    // mov r13d, [r12 + SCP_CAP]
    cbnz w22, vm_scope_ensure.dbl
    mov w22, #4
    b vm_scope_ensure.alloc
vm_scope_ensure.dbl:
    lsl w22, w22, #1
    cmp w22, #1024
    b.ls vm_scope_ensure.alloc
    mov w22, #1024
    cmp w2, #1024
    b.hi vm_scope_ensure.fail
vm_scope_ensure.alloc:
    mov x1, x22
    lsl x1, x1, #6    // * VAR_SIZE (64)
    mov x0, x19
    call vm_arena_alloc
    cbz x8, vm_scope_ensure.fail
    str x8, [x28, #-8]!
    ldr w3, [x21, #4]    // mov ecx, [r12 + SCP_COUNT]
    cbz w3, vm_scope_ensure.no_cp
    mov x0, x8
    ldr x1, [x21, #16]    // mov rsi, [r12 + SCP_VARS_PTR]
    mov x2, x3
    lsl x2, x2, #6
    call mem_copy
vm_scope_ensure.no_cp:
    ldr x8, [x28], #8
    str x8, [x21, #16]    // mov [r12 + SCP_VARS_PTR], rax
    str w22, [x21, #8]    // mov [r12 + SCP_CAP], r13d
vm_scope_ensure.ok:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
vm_scope_ensure.fail:
    mov w8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_find_var(rdi=vm, rsi=name, rdx=len) -> rax = JsVar* or 0 (walks lexical scope chain!)
vm_find_var:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr w23, [x19, #364]    // mov r14d, [rbx + VM_CUR_SCOPE]
    mov w24, #64    // max lexical chain depth
vm_find_var.scope_l:
    cmp w23, #0
    b.mi vm_find_var.not_found
    cmp w23, #65536    // cmp r14d, VM_MAX_SCOPES
    b.hs vm_find_var.not_found
    mov x8, x23
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_SCOPES_OFF + rax]
    movz x13, #0x7000
    movk x13, #0x409, lsl #16
    add x4, x4, x13
    ldr w3, [x4, #4]    // mov ecx, [r8 + SCP_COUNT]
    ldr x5, [x4, #16]    // mov r9, [r8 + SCP_VARS_PTR]
vm_find_var.var_l:
    cbz w3, vm_find_var.next_scope
    sub w3, w3, #1
    mov x8, x3
    lsl x8, x8, #6
    add x9, x5, x8
    ldr w14, [x9, #32]    // cmp [r10 + VAR_NAME_LEN], r13d
    cmp w14, w22
    b.ne vm_find_var.var_l
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    mov x0, x9    // lea rdi, [r10 + VAR_NAME]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldp x9, x5, [x28], #16
    ldp x4, x3, [x28], #16
    cbnz w8, vm_find_var.found
    b vm_find_var.var_l
vm_find_var.next_scope:
    subs w24, w24, #1
    b.eq vm_find_var.not_found
    ldr w23, [x4]    // mov r14d, [r8 + SCP_PARENT]
    b vm_find_var.scope_l
vm_find_var.found:
    mov x8, x9
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
vm_find_var.not_found:
    mov w8, #0
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_decl_var_in_scope(rdi=vm, esi=scope_id, rdx=name, rcx=len, r8=val_ptr)
vm_decl_var_in_scope:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x21, x2
    mov x22, x3
    mov x23, x4
    cmp x22, #31
    b.ls vm_decl_var_in_scope.l_ok
    mov w22, #31
vm_decl_var_in_scope.l_ok:
    cmp w1, #65536    // cmp esi, VM_MAX_SCOPES
    b.hs vm_decl_var_in_scope.done
    mov x8, x1
    lsl x8, x8, #5
    add x24, x19, x8    // lea r15, [rbx + VM_SCOPES_OFF + rax]  ; scope*
    movz x13, #0x7000
    movk x13, #0x409, lsl #16
    add x24, x24, x13
    ldr w3, [x24, #4]    // mov ecx, [r15 + SCP_COUNT]
    ldr x5, [x24, #16]    // mov r9, [r15 + SCP_VARS_PTR]
vm_decl_var_in_scope.chk:
    cbz w3, vm_decl_var_in_scope.create
    sub w3, w3, #1
    mov x8, x3
    lsl x8, x8, #6
    add x9, x5, x8
    ldr w14, [x9, #32]    // cmp [r10 + VAR_NAME_LEN], r13d
    cmp w14, w22
    b.ne vm_decl_var_in_scope.chk
    stp x5, x3, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x0, x9    // lea rdi, [r10 + VAR_NAME]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldp x9, x5, [x28], #16
    ldr x3, [x28], #8
    cbnz w8, vm_decl_var_in_scope.update
    b vm_decl_var_in_scope.chk
vm_decl_var_in_scope.create:
    ldr w2, [x24, #4]    // mov edx, [r15 + SCP_COUNT]
    add w2, w2, #1
    mov x0, x19
    mov x1, x24
    call vm_scope_ensure
    cmp w8, #0
    b.mi vm_decl_var_in_scope.done
    ldr w8, [x24, #4]    // mov eax, [r15 + SCP_COUNT]
    ldr w14, [x24, #4]    // inc dword [r15 + SCP_COUNT]
    add w14, w14, #1
    str w14, [x24, #4]
    lsl x8, x8, #6
    ldr x9, [x24, #16]    // mov r10, [r15 + SCP_VARS_PTR]
    add x9, x9, x8
    str x9, [x28, #-8]!
    mov x0, x9    // lea rdi, [r10 + VAR_NAME]
    mov x1, x21
    mov x2, x22
    call mem_copy
    ldr x9, [x28], #8
    strb wzr, [x9, x22]    // mov byte [r10 + VAR_NAME + r13], 0
    str w22, [x9, #32]    // mov [r10 + VAR_NAME_LEN], r13d
    str wzr, [x9, #36]    // mov dword [r10 + VAR_SCOPE], 0
vm_decl_var_in_scope.update:
    add x0, x9, #40    // lea rdi, [r10 + VAR_VAL]
    mov x1, x23
    call val_copy
vm_decl_var_in_scope.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_decl_var(rdi=vm, rsi=name, rdx=len, rcx=val_ptr) -> declares in VM_CUR_SCOPE (let/const)
vm_decl_var:
    mov x4, x3
    mov x3, x2
    mov x2, x1
    ldr w1, [x0, #364]    // mov esi, [rdi + VM_CUR_SCOPE]
    b vm_decl_var_in_scope

// vm_decl_var_fn(rdi=vm, rsi=name, rdx=len, rcx=val_ptr) -> declares in nearest fn scope (var/function)
vm_decl_var_fn:
    mov x4, x3
    mov x3, x2
    mov x2, x1
    ldr w1, [x0, #364]    // mov esi, [rdi + VM_CUR_SCOPE]
vm_decl_var_fn.walk:
    cmp w1, #0
    b.le vm_decl_var_fn.use0
    mov x8, x1
    lsl x8, x8, #5
    add x16, x0, x8    // test dword [rdi + VM_SCOPES_OFF + rax + SCP_FLAGS], 2
    movz x17, #0x700c
    movk x17, #0x409, lsl #16
    add x16, x16, x17
    ldr w14, [x16]
    tst w14, #0x2
    b.ne vm_decl_var_fn.go
    add x16, x0, x8    // mov esi, [rdi + VM_SCOPES_OFF + rax + SCP_PARENT]
    movz x17, #0x7000
    movk x17, #0x409, lsl #16
    add x16, x16, x17
    ldr w1, [x16]
    b vm_decl_var_fn.walk
vm_decl_var_fn.use0:
    mov w1, #0
vm_decl_var_fn.go:
    b vm_decl_var_in_scope

// vm_set_var(rdi=vm, rsi=name, rdx=len, rcx=val_ptr)
vm_set_var:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    call vm_find_var
    cbz x8, vm_set_var.decl_global
    add x0, x8, #40    // lea rdi, [rax + VAR_VAL]
    mov x1, x23
    call val_copy
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
vm_set_var.decl_global:
// Undeclared assignment creates global var in scope 0 AND mirrors onto window HOBJ!
    mov x0, x19
    mov w1, #0
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call vm_decl_var_in_scope
    mov x0, x19
    ldr w1, [x19, #372]    // mov esi, [rbx + VM_WINDOW_OBJ]
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call vm_hobj_set
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_find_func(rdi=vm, rsi=name, rdx=len) -> rax = fn_idx or -1
vm_find_func:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr w23, [x19, #56]    // mov r14d, [rbx + VM_FN_COUNT]
vm_find_func.loop:
    cbz w23, vm_find_func.not_found
    sub w23, w23, #1
    mov x13, #384    // imul rax, r14, FN_SIZE
    mul x8, x23, x13
    add x3, x19, x8    // lea rcx, [rbx + VM_FUNCS_OFF + rax]
    add x3, x3, #524288
    add x3, x3, #512
    ldr w14, [x3, #32]    // cmp [rcx + FN_NAME_LEN], r13d
    cmp w14, w22
    b.ne vm_find_func.loop
    str x3, [x28, #-8]!
    mov x0, x3    // lea rdi, [rcx + FN_NAME]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldr x3, [x28], #8
    cbnz w8, vm_find_func.found
    b vm_find_func.loop
vm_find_func.found:
    mov w8, w23
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
vm_find_func.not_found:
    mov x8, #-1
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_capture_env(rdi=vm) -> eax = scope_id (or -1 if global scope 0)
// O(1) shared lexical closure capture!
vm_capture_env:
    ldr w8, [x0, #364]    // mov eax, [rdi + VM_CUR_SCOPE]
    cbz w8, vm_capture_env.global
    return
vm_capture_env.global:
    mov w8, #-1
    return

// vm_hoist_body(rdi=vm, rsi=src, rdx=src_len)
// Pre-scans depth-0 `function name(...) { ... }` declarations in src and binds them
// into the current function scope BEFORE statement execution (CRITICAL for Preact, React, htmx)!
vm_hoist_body:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #120    // [rsp..71]=saved lexer state, [rsp+72..95]=tmp JsVal
    mov x19, x0
    cbz x1, vm_hoist_body.done
    cbz x2, vm_hoist_body.done

// Save VM lexer state
    ldr x8, [x19, #8]    // mov rax, [rbx + VM_SRC]
    str x8, [x28]
    ldr x8, [x19, #16]    // mov rax, [rbx + VM_SRC_LEN]
    str x8, [x28, #8]
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #16]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #24]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #32]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #40]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #48]
    ldr w8, [x19, #360]    // mov eax, [rbx + VM_CAN_REGEX]
    str w8, [x28, #56]

    str x1, [x19, #8]    // mov [rbx + VM_SRC], rsi
    str x2, [x19, #16]    // mov [rbx + VM_SRC_LEN], rdx
    str xzr, [x19, #24]    // mov qword [rbx + VM_POS], 0
    mov w14, #1    // mov dword [rbx + VM_CAN_REGEX], 1
    str w14, [x19, #360]
    mov w23, #0    // brace depth = 0
    mov w24, #0    // paren depth = 0
    mov w14, #1    // prev_allows_fn_decl = 1 (start / ; / { / })
    str w14, [x28, #104]

    mov x0, x19
    call js_lex_next
vm_hoist_body.hl:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_hoist_body.restore
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    // cmp eax, TOK_EOF
    cbz w8, vm_hoist_body.restore
    cmp w8, #6    // cmp eax, TOK_LBRACE
    b.eq vm_hoist_body.h_lb
    cmp w8, #7    // cmp eax, TOK_RBRACE
    b.eq vm_hoist_body.h_rb
    cmp w8, #4    // cmp eax, TOK_LPAREN
    b.eq vm_hoist_body.h_lp
    cmp w8, #5    // cmp eax, TOK_RPAREN
    b.eq vm_hoist_body.h_rp
    cmp w8, #57    // cmp eax, KW_FUNCTION
    b.ne vm_hoist_body.h_other
    cbnz w23, vm_hoist_body.h_other
    cbnz w24, vm_hoist_body.h_other
    ldr w14, [x28, #104]
    cbz w14, vm_hoist_body.h_other
// Peek if next token is TOK_IDENT (named function declaration!)
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne vm_hoist_body.h_skip_expr
    mov x0, x19
    add x1, x28, #72
    mov w2, #1
    call js_parse_func_lit
    mov w14, #1
    str w14, [x28, #104]
    b vm_hoist_body.hl
vm_hoist_body.h_skip_expr:
    str wzr, [x28, #104]
    b vm_hoist_body.hl
vm_hoist_body.h_lb:
    add w23, w23, #1
    mov w14, #1
    str w14, [x28, #104]
    b vm_hoist_body.h_next
vm_hoist_body.h_rb:
    cbz w23, vm_hoist_body.h_rb0
    sub w23, w23, #1
vm_hoist_body.h_rb0:
    mov w14, #1
    str w14, [x28, #104]
    b vm_hoist_body.h_next
vm_hoist_body.h_lp:
    add w24, w24, #1
    str wzr, [x28, #104]
    b vm_hoist_body.h_next
vm_hoist_body.h_rp:
    cbz w24, vm_hoist_body.h_rp0
    sub w24, w24, #1
vm_hoist_body.h_rp0:
    str wzr, [x28, #104]
    b vm_hoist_body.h_next
vm_hoist_body.h_other:
    mov w3, #0
    cmp w8, #8    // cmp eax, TOK_SEMI
    cset w12, eq
    bfi x3, x12, #0, #8
    cmp w8, #54    // cmp eax, KW_ELSE
    b.ne vm_hoist_body.h_s
    mov w3, #1
vm_hoist_body.h_s:
    str w3, [x28, #104]
vm_hoist_body.h_next:
    mov x0, x19
    call js_lex_next
    b vm_hoist_body.hl

vm_hoist_body.restore:
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    ldr x8, [x28]
    str x8, [x19, #8]    // mov [rbx + VM_SRC], rax
    ldr x8, [x28, #8]
    str x8, [x19, #16]    // mov [rbx + VM_SRC_LEN], rax
    ldr x8, [x28, #16]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #24]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #32]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #40]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #48]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
    ldr w8, [x28, #56]
    str w8, [x19, #360]    // mov [rbx + VM_CAN_REGEX], eax
vm_hoist_body.done:
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Recursive-Descent JSON Parser & Recursive JSON Serializer
// ============================================================================

// json_skip_ws(rdi=buf, rsi=pos, rdx=end) -> rax = new_pos
json_skip_ws:
    mov x8, x1
json_skip_ws.l:
    cmp x8, x2
    b.hs json_skip_ws.d
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #32
    b.eq json_skip_ws.i
    and w14, w3, #0xff
    cmp w14, #9
    b.eq json_skip_ws.i
    and w14, w3, #0xff
    cmp w14, #10
    b.eq json_skip_ws.i
    and w14, w3, #0xff
    cmp w14, #13
    b.eq json_skip_ws.i
    return
json_skip_ws.i:
    add x8, x8, #1
    b json_skip_ws.l
json_skip_ws.d:
    return

// json_parse_string(rdi=vm, rsi=buf, rdx=pos_ptr, rcx=end, r8=out_ptr_ptr, r9=out_len_ptr) -> eax=0/-1
json_parse_string:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // vm
    mov x21, x1    // buf
    mov x22, x2    // pos_ptr
    mov x23, x3    // end
    ldr x24, [x22]    // pos
    cmp x24, x23
    b.hs json_parse_string.err
    ldrb w14, [x21, x24]
    cmp w14, #34
    b.ne json_parse_string.err
    add x24, x24, #1
    stp x5, x4, [x28, #-16]!

    ldr w8, [x19, #64]    // mov eax, [rbx + VM_ARENA_USED]
    add w8, w8, #7
    and w8, w8, #0xfffffff8
    ldr x4, [x19, #240]    // mov r8, [rbx + VM_ARENA_PTR]
    add x4, x4, x8    // dst
    mov w5, #0    // len
    mov w9, #0x4000000    // mov r10, VM_ARENA_CAP
    sub x9, x9, x8
    cmp x9, #2
    b.lo json_parse_string.err_pop
    sub x9, x9, #1
json_parse_string.loop:
    cmp x24, x23
    b.hs json_parse_string.err_pop
    ldrb w8, [x21, x24]
    add x24, x24, #1
    and w14, w8, #0xff
    cmp w14, #34
    b.eq json_parse_string.done
    and w14, w8, #0xff
    cmp w14, #92
    b.ne json_parse_string.emit
    cmp x24, x23
    b.hs json_parse_string.err_pop
    ldrb w8, [x21, x24]
    add x24, x24, #1
    and w14, w8, #0xff
    cmp w14, #110
    b.eq json_parse_string.en
    and w14, w8, #0xff
    cmp w14, #116
    b.eq json_parse_string.et
    and w14, w8, #0xff
    cmp w14, #114
    b.eq json_parse_string.er
    and w14, w8, #0xff
    cmp w14, #98
    b.eq json_parse_string.eb
    and w14, w8, #0xff
    cmp w14, #102
    b.eq json_parse_string.ef
    and w14, w8, #0xff
    cmp w14, #117
    b.eq json_parse_string.eu
    b json_parse_string.emit
json_parse_string.en:
    mov w14, #10
    bfi x8, x14, #0, #8
    b json_parse_string.emit
json_parse_string.et:
    mov w14, #9
    bfi x8, x14, #0, #8
    b json_parse_string.emit
json_parse_string.er:
    mov w14, #13
    bfi x8, x14, #0, #8
    b json_parse_string.emit
json_parse_string.eb:
    mov w14, #8
    bfi x8, x14, #0, #8
    b json_parse_string.emit
json_parse_string.ef:
    mov w14, #12
    bfi x8, x14, #0, #8
    b json_parse_string.emit
json_parse_string.eu:
// Basic \uXXXX -> low byte if <= 0x7F else '?'
    add x3, x24, #4
    cmp x3, x23
    b.hi json_parse_string.err_pop
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    sub x28, x28, #16
    add x0, x21, x24
    mov w1, #4
    mov x2, x28
    call hex_to_u64
    ldr x8, [x28]
    add x28, x28, #16
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x24, x24, #4
    cmp x8, #127
    b.ls json_parse_string.emit
    mov w14, #63
    bfi x8, x14, #0, #8
json_parse_string.emit:
    cmp x5, x9
    b.hs json_parse_string.loop
    strb w8, [x4, x5]
    add x5, x5, #1
    b json_parse_string.loop
json_parse_string.done:
    strb wzr, [x4, x5]
    mov x8, x4
    ldr x15, [x19, #240]    // sub rax, [rbx + VM_ARENA_PTR]
    sub x8, x8, x15
    add x8, x8, x5
    add x8, x8, #1
    str w8, [x19, #64]    // mov [rbx + VM_ARENA_USED], eax
    str x24, [x22]
    ldr x3, [x28], #8    // out_len_ptr
    ldr x2, [x28], #8    // out_ptr_ptr
    str x4, [x2]
    str x5, [x3]
    mov w8, #0
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
json_parse_string.err_pop:
    ldp x5, x4, [x28], #16
json_parse_string.err:
    mov w8, #-1
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// json_parse_val(rdi=vm, rsi=buf, rdx=pos_ptr, rcx=end, r8=out_val, r9d=depth) -> eax=0/-1
json_parse_val:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64    // [rsp..23]=tmp_val, [rsp+24]=kp, [rsp+32]=kl, [rsp+40]=depth, [rsp+48]=id
    mov x19, x0    // vm
    mov x21, x1    // buf
    mov x22, x2    // pos_ptr
    mov x23, x3    // end
    mov x24, x4    // out_val
    str w5, [x28, #40]

    cmp w5, #32
    b.hs json_parse_val.err
    mov x0, x24
    call val_set_null

    mov x0, x21
    ldr x1, [x22]
    mov x2, x23
    call json_skip_ws
    str x8, [x22]
    cmp x8, x23
    b.hs json_parse_val.err

    ldrb w3, [x21, x8]
    and w14, w3, #0xff
    cmp w14, #34
    b.eq json_parse_val.j_str
    and w14, w3, #0xff
    cmp w14, #123
    b.eq json_parse_val.j_obj
    and w14, w3, #0xff
    cmp w14, #91
    b.eq json_parse_val.j_arr
    and w14, w3, #0xff
    cmp w14, #116
    b.eq json_parse_val.j_true
    and w14, w3, #0xff
    cmp w14, #102
    b.eq json_parse_val.j_false
    and w14, w3, #0xff
    cmp w14, #110
    b.eq json_parse_val.j_null
    and w14, w3, #0xff
    cmp w14, #45
    b.eq json_parse_val.j_num
    and w14, w3, #0xff
    cmp w14, #48
    b.lo json_parse_val.err
    and w14, w3, #0xff
    cmp w14, #57
    b.ls json_parse_val.j_num
    b json_parse_val.err

json_parse_val.j_str:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    add x4, x28, #24
    add x5, x28, #32
    call json_parse_string
    cmp w8, #0
    b.mi json_parse_val.err
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    ldr x8, [x28, #24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    ldr x8, [x28, #32]
    str x8, [x24, #16]    // mov [r15 + VAL_LEN], rax
    b json_parse_val.ok

json_parse_val.j_true:
    add x2, x8, #4
    cmp x2, x23
    b.hi json_parse_val.err
    add x0, x21, x8
    mov w1, #4
    adrp x2, s_kw_true
    add x2, x2, :lo12:s_kw_true
    mov w3, #4
    call str_eq
    cbz w8, json_parse_val.err
    ldr x14, [x22]
    add x14, x14, #4
    str x14, [x22]
    mov w14, #3    // mov dword [r15 + VAL_TYPE], JVT_BOOL
    str w14, [x24]
    mov x14, #1    // mov qword [r15 + VAL_DATA], 1
    str x14, [x24, #8]
    b json_parse_val.ok

json_parse_val.j_false:
    add x2, x8, #5
    cmp x2, x23
    b.hi json_parse_val.err
    add x0, x21, x8
    mov w1, #5
    adrp x2, s_kw_false
    add x2, x2, :lo12:s_kw_false
    mov w3, #5
    call str_eq
    cbz w8, json_parse_val.err
    ldr x14, [x22]
    add x14, x14, #5
    str x14, [x22]
    mov w14, #3    // mov dword [r15 + VAL_TYPE], JVT_BOOL
    str w14, [x24]
    str xzr, [x24, #8]    // mov qword [r15 + VAL_DATA], 0
    b json_parse_val.ok

json_parse_val.j_null:
    add x2, x8, #4
    cmp x2, x23
    b.hi json_parse_val.err
    add x0, x21, x8
    mov w1, #4
    adrp x2, s_kw_null
    add x2, x2, :lo12:s_kw_null
    mov w3, #4
    call str_eq
    cbz w8, json_parse_val.err
    ldr x14, [x22]
    add x14, x14, #4
    str x14, [x22]
    b json_parse_val.ok

json_parse_val.j_num:
// Scan ahead to detect whether float ('.', 'e', 'E') or integer
    mov x3, x8
    ldrb w14, [x21, x3]
    cmp w14, #45
    b.ne json_parse_val.jn_d
    add x3, x3, #1
    cmp x3, x23
    b.hs json_parse_val.err
json_parse_val.jn_d:
    ldrb w2, [x21, x3]
    sub w2, w2, #48
    cmp w2, #9
    b.hi json_parse_val.err
    mov w4, #0    // is_flt = 0
json_parse_val.jn_s:
    cmp x3, x23
    b.hs json_parse_val.jn_end
    ldrb w2, [x21, x3]
    and w14, w2, #0xff
    cmp w14, #46
    b.eq json_parse_val.jn_f
    and w14, w2, #0xff
    cmp w14, #101
    b.eq json_parse_val.jn_f
    and w14, w2, #0xff
    cmp w14, #69
    b.eq json_parse_val.jn_f
    sub w2, w2, #48
    cmp w2, #9
    b.hi json_parse_val.jn_end
    add x3, x3, #1
    b json_parse_val.jn_s
json_parse_val.jn_f:
    mov w4, #1
json_parse_val.jn_end:
    cbnz w4, json_parse_val.jn_flt
    add x0, x21, x8
    mov x1, x23
    sub x1, x1, x8
    add x2, x28, #24
    call dec_to_i64
    cbz x8, json_parse_val.err
    ldr x14, [x22]
    add x14, x14, x8
    str x14, [x22]
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    ldr x8, [x28, #24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    b json_parse_val.ok
json_parse_val.jn_flt:
    add x0, x21, x8
    mov x1, x23
    sub x1, x1, x8
    add x2, x28, #24
    call str_to_f64
    cbz x8, json_parse_val.err
    ldr x14, [x22]
    add x14, x14, x8
    str x14, [x22]
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    ldr x8, [x28, #24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    b json_parse_val.ok

json_parse_val.j_arr:
    ldr x14, [x22]    // skip '['
    add x14, x14, #1
    str x14, [x22]
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi json_parse_val.err
    str w8, [x28, #48]
    mov w14, #9    // mov dword [r15 + VAL_TYPE], JVT_ARR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax

    mov x0, x21
    ldr x1, [x22]
    mov x2, x23
    call json_skip_ws
    str x8, [x22]
    cmp x8, x23
    b.hs json_parse_val.err
    ldrb w14, [x21, x8]
    cmp w14, #93
    b.eq json_parse_val.ja_end
json_parse_val.ja_l:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    mov x4, x28
    ldr w5, [x28, #40]
    add w5, w5, #1
    call json_parse_val
    cmp w8, #0
    b.mi json_parse_val.err
    mov x0, x19
    ldr w1, [x28, #48]
    mov x2, x28
    call vm_harr_push
    mov x0, x21
    ldr x1, [x22]
    mov x2, x23
    call json_skip_ws
    str x8, [x22]
    cmp x8, x23
    b.hs json_parse_val.err
    ldrb w14, [x21, x8]
    cmp w14, #93
    b.eq json_parse_val.ja_end
    ldrb w14, [x21, x8]
    cmp w14, #44
    b.ne json_parse_val.err
    ldr x14, [x22]
    add x14, x14, #1
    str x14, [x22]
    b json_parse_val.ja_l
json_parse_val.ja_end:
    ldr x14, [x22]
    add x14, x14, #1
    str x14, [x22]
    b json_parse_val.ok

json_parse_val.j_obj:
    ldr x14, [x22]    // skip '{'
    add x14, x14, #1
    str x14, [x22]
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi json_parse_val.err
    str w8, [x28, #48]
    mov w14, #8    // mov dword [r15 + VAL_TYPE], JVT_HOBJ
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax

    mov x0, x21
    ldr x1, [x22]
    mov x2, x23
    call json_skip_ws
    str x8, [x22]
    cmp x8, x23
    b.hs json_parse_val.err
    ldrb w14, [x21, x8]
    cmp w14, #125
    b.eq json_parse_val.jo_end
json_parse_val.jo_l:
    mov x0, x21
    ldr x1, [x22]
    mov x2, x23
    call json_skip_ws
    str x8, [x22]
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    add x4, x28, #24
    add x5, x28, #32
    call json_parse_string
    cmp w8, #0
    b.mi json_parse_val.err
    mov x0, x21
    ldr x1, [x22]
    mov x2, x23
    call json_skip_ws
    str x8, [x22]
    cmp x8, x23
    b.hs json_parse_val.err
    ldrb w14, [x21, x8]
    cmp w14, #58
    b.ne json_parse_val.err
    ldr x14, [x22]
    add x14, x14, #1
    str x14, [x22]
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    mov x4, x28
    ldr w5, [x28, #40]
    add w5, w5, #1
    call json_parse_val
    cmp w8, #0
    b.mi json_parse_val.err
    mov x0, x19
    ldr w1, [x28, #48]
    ldr x2, [x28, #24]
    ldr x3, [x28, #32]
    mov x4, x28
    call vm_hobj_set
    mov x0, x21
    ldr x1, [x22]
    mov x2, x23
    call json_skip_ws
    str x8, [x22]
    cmp x8, x23
    b.hs json_parse_val.err
    ldrb w14, [x21, x8]
    cmp w14, #125
    b.eq json_parse_val.jo_end
    ldrb w14, [x21, x8]
    cmp w14, #44
    b.ne json_parse_val.err
    ldr x14, [x22]
    add x14, x14, #1
    str x14, [x22]
    b json_parse_val.jo_l
json_parse_val.jo_end:
    ldr x14, [x22]
    add x14, x14, #1
    str x14, [x22]
json_parse_val.ok:
    mov w8, #0
    b json_parse_val.ret
json_parse_val.err:
    mov w8, #-1
json_parse_val.ret:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// json_parse_str(rdi=vm, rsi=str_ptr, rdx=str_len, rcx=out_val)
json_parse_str:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #16    // [rsp]=pos
    mov x19, x0
    mov x21, x1
    mov x22, x2
    str xzr, [x28]
    mov x4, x3
    mov x2, x28
    mov x3, x22
    mov w5, #0
    call json_parse_val
    cmp w8, #0
    b.mi json_parse_str.bad
// Verify no trailing garbage
    mov x0, x21
    ldr x1, [x28]
    mov x2, x22
    call json_skip_ws
    cmp x8, x22
    b.ne json_parse_str.bad
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
json_parse_str.bad:
    mov x0, x19
    mov w1, #45    // mov esi, OBJ_SYNTAXERR_CTOR
    adrp x2, s_err_json_vm
    add x2, x2, :lo12:s_err_json_vm
    mov w3, #12
    call es_throw_err
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// json_emit_escaped(rdi=buf, rsi=pos_ptr, rdx=cap, rcx=str_ptr, r8=str_len)
json_emit_escaped:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21]
    cmp x23, x22
    b.hs json_emit_escaped.done
    mov w14, #34
    strb w14, [x19, x23]
    add x23, x23, #1
    mov w5, #0
json_emit_escaped.loop:
    cmp x5, x4
    b.hs json_emit_escaped.close
    add x8, x23, #2
    cmp x8, x22
    b.hs json_emit_escaped.close
    ldrb w8, [x3, x5]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq json_emit_escaped.esc_same
    and w14, w8, #0xff
    cmp w14, #92
    b.eq json_emit_escaped.esc_same
    and w14, w8, #0xff
    cmp w14, #10
    b.eq json_emit_escaped.esc_n
    and w14, w8, #0xff
    cmp w14, #13
    b.eq json_emit_escaped.esc_r
    and w14, w8, #0xff
    cmp w14, #9
    b.eq json_emit_escaped.esc_t
    strb w8, [x19, x23]
    add x23, x23, #1
    b json_emit_escaped.next
json_emit_escaped.esc_n:
    mov w14, #110
    bfi x8, x14, #0, #8
    b json_emit_escaped.esc_same
json_emit_escaped.esc_r:
    mov w14, #114
    bfi x8, x14, #0, #8
    b json_emit_escaped.esc_same
json_emit_escaped.esc_t:
    mov w14, #116
    bfi x8, x14, #0, #8
json_emit_escaped.esc_same:
    mov w14, #92
    strb w14, [x19, x23]
    add x16, x19, x23
    strb w8, [x16, #1]
    add x23, x23, #2
json_emit_escaped.next:
    add x5, x5, #1
    b json_emit_escaped.loop
json_emit_escaped.close:
    cmp x23, x22
    b.hs json_emit_escaped.done
    mov w14, #34
    strb w14, [x19, x23]
    add x23, x23, #1
json_emit_escaped.done:
    str x23, [x21]
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// json_stringify_rec(rdi=vm, rsi=val, rdx=buf, rcx=pos_ptr, r8=cap, r9d=depth)
json_stringify_rec:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64    // [rsp..47]=num_buf, [rsp+48]=cap, [rsp+56]=depth
    mov x19, x0    // vm
    mov x21, x1    // val
    mov x22, x2    // buf
    mov x23, x3    // pos_ptr
    str x4, [x28, #48]
    str w5, [x28, #56]

    cmp w5, #24
    b.hs json_stringify_rec.emit_null
    ldr w8, [x21]    // mov eax, [r12 + VAL_TYPE]
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq json_stringify_rec.s_int
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq json_stringify_rec.s_flt
    cmp w8, #3    // cmp eax, JVT_BOOL
    b.eq json_stringify_rec.s_bool
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq json_stringify_rec.s_str
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq json_stringify_rec.s_arr
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq json_stringify_rec.s_obj

json_stringify_rec.emit_null:
    adrp x1, s_kw_null
    add x1, x1, :lo12:s_kw_null
    mov w2, #4
    call json_stringify_rec.append_raw
    b json_stringify_rec.done

json_stringify_rec.s_bool:
    // cmp qword [r12 + VAL_DATA], 0
    ldr x14, [x21, #8]
    cbz x14, json_stringify_rec.sb_f
    adrp x1, s_kw_true
    add x1, x1, :lo12:s_kw_true
    mov w2, #4
    call json_stringify_rec.append_raw
    b json_stringify_rec.done
json_stringify_rec.sb_f:
    adrp x1, s_kw_false
    add x1, x1, :lo12:s_kw_false
    mov w2, #5
    call json_stringify_rec.append_raw
    b json_stringify_rec.done

json_stringify_rec.s_int:
    ldr x0, [x21, #8]    // mov rdi, [r12 + VAL_DATA]
    mov x1, x28
    call i64_to_dec
    mov x1, x28
    mov x2, x8
    call json_stringify_rec.append_raw
    b json_stringify_rec.done

json_stringify_rec.s_flt:
    ldr d0, [x21, #8]    // movsd xmm0, [r12 + VAL_DATA]
    mov x0, x28
    call f64_to_str
    mov x1, x28
    mov x2, x8
    call json_stringify_rec.append_raw
    b json_stringify_rec.done

json_stringify_rec.s_str:
    mov x0, x22
    mov x1, x23
    ldr x2, [x28, #48]
    ldr x3, [x21, #8]    // mov rcx, [r12 + VAL_DATA]
    ldr x4, [x21, #16]    // mov r8, [r12 + VAL_LEN]
    call json_emit_escaped
    b json_stringify_rec.done

json_stringify_rec.s_arr:
    mov w14, #91
    bfi x8, x14, #0, #8
    call json_stringify_rec.append_ch
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs json_stringify_rec.sa_end
    lsl x8, x8, #5
    add x24, x19, x8    // lea r15, [rbx + VM_ARRS_OFF + rax]
    add x24, x24, #3686400
    add x24, x24, #3328
    mov w3, #0
json_stringify_rec.sa_l:
    ldr w15, [x24]    // cmp ecx, [r15 + HARR_LEN]
    cmp w3, w15
    b.hs json_stringify_rec.sa_end
    str x3, [x28, #-8]!
    cbz w3, json_stringify_rec.sa_el
    mov w14, #44
    bfi x8, x14, #0, #8
    call json_stringify_rec.append_ch
json_stringify_rec.sa_el:
    ldr x3, [x28]
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    ldr x1, [x24, #8]    // mov rsi, [r15 + HARR_DATA]
    add x1, x1, x8
    mov x0, x19
    mov x2, x22
    mov x3, x23
    ldr x4, [x28, #56]
    ldr w5, [x28, #64]
    add w5, w5, #1
    call json_stringify_rec
    ldr x3, [x28], #8
    add w3, w3, #1
    b json_stringify_rec.sa_l
json_stringify_rec.sa_end:
    mov w14, #93
    bfi x8, x14, #0, #8
    call json_stringify_rec.append_ch
    b json_stringify_rec.done

json_stringify_rec.s_obj:
    mov w14, #123
    bfi x8, x14, #0, #8
    call json_stringify_rec.append_ch
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs json_stringify_rec.so_end
    mov x13, #3872    // imul rax, HOBJ_SIZE
    mul x8, x8, x13
    add x24, x19, x8    // lea r15, [rbx + VM_OBJS_OFF + rax]
    add x24, x24, #4288512
    mov w3, #0
json_stringify_rec.so_l:
    ldr w15, [x24]    // cmp ecx, [r15 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs json_stringify_rec.so_end
    str x3, [x28, #-8]!
    cbz w3, json_stringify_rec.so_pr
    mov w14, #44
    bfi x8, x14, #0, #8
    call json_stringify_rec.append_ch
json_stringify_rec.so_pr:
    ldr x3, [x28]
    mov x13, #40    // imul rax, rcx, PROP_SIZE
    mul x8, x3, x13
    str x8, [x28, #-8]!
    mov x0, x22
    mov x1, x23
    ldr x2, [x28, #64]
    add x16, x24, x8    // mov rcx, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x3, [x16, #24]
    add x16, x24, x8    // mov r8, [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x4, [x16, #32]
    call json_emit_escaped
    mov w14, #58
    bfi x8, x14, #0, #8
    call json_stringify_rec.append_ch
    ldr x8, [x28], #8
    add x1, x24, x8    // lea rsi, [r15 + HOBJ_PROPS + rax + PROP_VAL]
    add x1, x1, #40
    mov x0, x19
    mov x2, x22
    mov x3, x23
    ldr x4, [x28, #56]
    ldr w5, [x28, #64]
    add w5, w5, #1
    call json_stringify_rec
    ldr x3, [x28], #8
    add w3, w3, #1
    b json_stringify_rec.so_l
json_stringify_rec.so_end:
    mov w14, #125
    bfi x8, x14, #0, #8
    call json_stringify_rec.append_ch
    b json_stringify_rec.done

// Local helpers (use r13=buf, r14=pos_ptr; cap is at [rbp - 56] regardless of push depth!)
json_stringify_rec.append_ch:
    ldr x3, [x23]
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hs json_stringify_rec.ac_ret
    strb w8, [x22, x3]
    ldr x14, [x23]
    add x14, x14, #1
    str x14, [x23]
json_stringify_rec.ac_ret:
    return

json_stringify_rec.append_raw:
    ldr x3, [x23]
    ldr x4, [x20, #-56]
    sub x4, x4, x3
    cmp x2, x4
    csel x2, x4, x2, hi
    cbz x2, json_stringify_rec.ac_ret
    add x0, x22, x3
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    ldr x14, [x23]
    add x14, x14, x2
    str x14, [x23]
    return

json_stringify_rec.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// json_stringify_val(rdi=vm, rsi=val, rdx=out_val)
json_stringify_val:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #4096    // [rsp..4095]=buf, [rsp+4096]=pos
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2
    str xzr, [x28, #4096]

    mov x0, x19
    mov x1, x21
    mov x2, x28
    add x3, x28, #4096
    mov w4, #4095
    mov w5, #0
    call json_stringify_rec

    mov x0, x19
    mov x1, x28
    ldr x2, [x28, #4096]
    call vm_arena_strdup
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x28, #4096]
    str x8, [x22, #16]    // mov [r13 + VAL_LEN], rax

    add x28, x28, #4096
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Style Property JS -> CSS Mapping & LValue Store
// ============================================================================
map_js_style_prop:
    stp x22, x21, [x28, #-16]!
    mov x21, x0
    mov x22, x1
    adrp x2, s_js_bgColor
    add x2, x2, :lo12:s_js_bgColor
    mov w3, #15
    call str_eq
    cbz w8, map_js_style_prop.m2
    adrp x8, s_css_bgColor
    add x8, x8, :lo12:s_css_bgColor
    mov w2, #16
    b map_js_style_prop.ret
map_js_style_prop.m2:
    mov x0, x21
    mov x1, x22
    adrp x2, s_js_fontWeight
    add x2, x2, :lo12:s_js_fontWeight
    mov w3, #10
    call str_eq
    cbz w8, map_js_style_prop.m3
    adrp x8, s_css_fontWeight
    add x8, x8, :lo12:s_css_fontWeight
    mov w2, #11
    b map_js_style_prop.ret
map_js_style_prop.m3:
    mov x0, x21
    mov x1, x22
    adrp x2, s_js_fontStyle
    add x2, x2, :lo12:s_js_fontStyle
    mov w3, #9
    call str_eq
    cbz w8, map_js_style_prop.m4
    adrp x8, s_css_fontStyle
    add x8, x8, :lo12:s_css_fontStyle
    mov w2, #10
    b map_js_style_prop.ret
map_js_style_prop.m4:
    mov x0, x21
    mov x1, x22
    adrp x2, s_js_textAlign
    add x2, x2, :lo12:s_js_textAlign
    mov w3, #9
    call str_eq
    cbz w8, map_js_style_prop.m5
    adrp x8, s_css_textAlign
    add x8, x8, :lo12:s_css_textAlign
    mov w2, #10
    b map_js_style_prop.ret
map_js_style_prop.m5:
    mov x0, x21
    mov x1, x22
    adrp x2, s_js_textDec
    add x2, x2, :lo12:s_js_textDec
    mov w3, #14
    call str_eq
    cbz w8, map_js_style_prop.m_pass
    adrp x8, s_css_textDec
    add x8, x8, :lo12:s_css_textDec
    mov w2, #15
    b map_js_style_prop.ret
map_js_style_prop.m_pass:
    mov x8, x21
    mov x2, x22
map_js_style_prop.ret:
    ldp x22, x21, [x28], #16
    return

// js_lval_store(rdi=vm, rsi=lv_ptr, rdx=val_ptr)
js_lval_store:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1088
    mov x19, x0
    mov x21, x1
    mov x22, x2

    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_lval_store.done
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_lval_store.done

    ldr w8, [x21]    // mov eax, [r12 + LV_KIND]
    cmp w8, #1    // cmp eax, LV_VAR
    b.eq js_lval_store.st_var
    cmp w8, #2    // cmp eax, LV_DOC_TITLE
    b.eq js_lval_store.st_title
    cmp w8, #3    // cmp eax, LV_NODE_PROP
    b.eq js_lval_store.st_node_prop
    cmp w8, #4    // cmp eax, LV_STYLE_PROP
    b.eq js_lval_store.st_style_prop
    cmp w8, #5    // cmp eax, LV_OBJ_PROP
    b.eq js_lval_store.st_obj_prop
    cmp w8, #6    // cmp eax, LV_ARR_ELEM
    b.eq js_lval_store.st_arr_elem
    cmp w8, #7    // cmp eax, LV_BYTES_ELEM
    b.eq js_lval_store.st_bytes_elem
    cmp w8, #8    // cmp eax, LV_CTX2D_PROP
    b.eq js_lval_store.st_ctx2d_prop
    cmp w8, #9    // cmp eax, LV_DOC_COOKIE
    b.eq js_lval_store.st_doc_cookie
    cmp w8, #10    // cmp eax, LV_WS_PROP
    b.eq js_lval_store.st_ws_prop
    cmp w8, #11    // cmp eax, LV_INT32_ELEM
    b.eq js_lval_store.st_int32_elem
    cmp w8, #12    // cmp eax, LV_F64_ELEM
    b.eq js_lval_store.st_f64_elem
    cmp w8, #17    // cmp eax, LV_F32_ELEM
    b.eq js_lval_store.st_f32_elem
    cmp w8, #13    // cmp eax, LV_FN_PROP
    b.eq js_lval_store.st_fn_prop
    cmp w8, #14    // cmp eax, LV_DATASET_PROP
    b.eq js_lval_store.st_dataset_prop
    cmp w8, #15    // cmp eax, LV_DOC_EXPANDO
    b.eq js_lval_store.st_doc_expando
    cmp w8, #16    // cmp eax, LV_ARR_LEN
    b.eq js_lval_store.st_arr_len
    mov x0, x19
    adrp x1, err_lval
    add x1, x1, :lo12:err_lval
    call vm_set_error
    b js_lval_store.done

js_lval_store.st_arr_len:
    ldr w8, [x21, #4]    // mov eax, [r12 + LV_NODE_IDX]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs js_lval_store.done
    str x8, [x28, #-8]!
    mov x0, x22
    call val_to_int
    cmp x8, #0
    b.pl js_lval_store.sal_pos
    mov w8, #0
js_lval_store.sal_pos:
    ldr x3, [x28], #8
    lsl x3, x3, #5
    add x4, x19, x3    // lea r8, [rbx + VM_ARRS_OFF + rcx]
    add x4, x4, #3686400
    add x4, x4, #3328
    ldr w2, [x4, #4]    // mov edx, [r8 + HARR_CAP]
    cmp w8, w2
    b.ls js_lval_store.sal_set
    mov w8, w2
js_lval_store.sal_set:
    str w8, [x4]    // mov [r8 + HARR_LEN], eax
    b js_lval_store.done

js_lval_store.st_fn_prop:
    mov x0, x19
    ldr w1, [x21, #4]    // mov esi, [r12 + LV_NODE_IDX]
    call vm_get_fn_obj
    cmp w8, #0
    b.mi js_lval_store.done
    mov x0, x19
    mov w1, w8
    ldr x2, [x21, #8]    // mov rdx, [r12 + LV_NAME_PTR]
    ldr x3, [x21, #16]    // mov rcx, [r12 + LV_NAME_LEN]
    mov x4, x22
    call vm_hobj_set
    b js_lval_store.done

js_lval_store.st_dataset_prop:
    mov x0, x19
    ldr w1, [x21, #4]    // mov esi, [r12 + LV_NODE_IDX]
    ldr x2, [x21, #8]    // mov rdx, [r12 + LV_NAME_PTR]
    ldr x3, [x21, #16]    // mov rcx, [r12 + LV_NAME_LEN]
    mov x4, x22
    call es_dataset_set
    b js_lval_store.done

js_lval_store.st_doc_expando:
    mov x0, x19
    ldr w1, [x19, #464]    // mov esi, [rbx + VM_DOC_OBJ]
    ldr x2, [x21, #8]    // mov rdx, [r12 + LV_NAME_PTR]
    ldr x3, [x21, #16]    // mov rcx, [r12 + LV_NAME_LEN]
    mov x4, x22
    call vm_hobj_set
    b js_lval_store.done

js_lval_store.st_doc_cookie:
    mov x0, x19
    mov x1, x22
    add x2, x28, #1024
    add x3, x28, #1032
    call val_to_str
    mov x0, x19
    add x1, x28, #1040
    add x2, x28, #1048
    call vm_get_cookie_host
    ldr x0, [x28, #1040]
    ldr x1, [x28, #1048]
    ldr x2, [x28, #1024]
    ldr x3, [x28, #1032]
    call http_cookie_set
    b js_lval_store.done

js_lval_store.st_ws_prop:
    mov x0, x19
    ldr w1, [x21, #4]    // mov esi, [r12 + LV_NODE_IDX]
    ldr x2, [x21, #8]    // mov rdx, [r12 + LV_NAME_PTR]
    ldr x3, [x21, #16]    // mov rcx, [r12 + LV_NAME_LEN]
    mov x4, x22
    call vm_ws_set_prop
    b js_lval_store.done

js_lval_store.st_var:
    mov x0, x19
    ldr x1, [x21, #8]    // mov rsi, [r12 + LV_NAME_PTR]
    ldr x2, [x21, #16]    // mov rdx, [r12 + LV_NAME_LEN]
    mov x3, x22
    call vm_set_var
    b js_lval_store.done

js_lval_store.st_obj_prop:
    mov x0, x19
    ldr w1, [x21, #4]    // mov esi, [r12 + LV_NODE_IDX]
    ldr x2, [x21, #8]    // mov rdx, [r12 + LV_NAME_PTR]
    ldr x3, [x21, #16]    // mov rcx, [r12 + LV_NAME_LEN]
    mov x4, x22
    call vm_hobj_set
    b js_lval_store.done

js_lval_store.st_arr_elem:
    mov x0, x19
    ldr w1, [x21, #4]    // mov esi, [r12 + LV_NODE_IDX]
    ldr x2, [x21, #8]    // mov rdx, [r12 + LV_NAME_PTR]
    mov x3, x22
    call vm_harr_set
    b js_lval_store.done

js_lval_store.st_bytes_elem:
    ldr x23, [x21, #16]    // mov r14, [r12 + LV_NAME_LEN]  ; index
    ldr w8, [x21, #4]    // mov eax, [r12 + LV_NODE_IDX]  ; length
    cmp x23, x8
    b.hs js_lval_store.done
    mov x0, x22
    call val_to_int
    ldr x3, [x21, #8]    // mov rcx, [r12 + LV_NAME_PTR]
    strb w8, [x3, x23]
    b js_lval_store.done

js_lval_store.st_int32_elem:
    ldr x23, [x21, #16]    // mov r14, [r12 + LV_NAME_LEN]  ; elem index
    ldr w8, [x21, #4]    // mov eax, [r12 + LV_NODE_IDX]  ; elem count
    cmp x23, x8
    b.hs js_lval_store.done
    mov x0, x22
    call val_to_int
    ldr x3, [x21, #8]    // mov rcx, [r12 + LV_NAME_PTR]
    str w8, [x3, x23, lsl #2]
    b js_lval_store.done

js_lval_store.st_f64_elem:
    ldr x23, [x21, #16]    // mov r14, [r12 + LV_NAME_LEN]  ; elem index
    ldr w8, [x21, #4]    // mov eax, [r12 + LV_NODE_IDX]  ; elem count
    cmp x23, x8
    b.hs js_lval_store.done
    mov x0, x22
    call val_to_f64
    ldr x3, [x21, #8]    // mov rcx, [r12 + LV_NAME_PTR]
    str d0, [x3, x23, lsl #3]
    b js_lval_store.done

js_lval_store.st_f32_elem:
    ldr x23, [x21, #16]    // mov r14, [r12 + LV_NAME_LEN]  ; elem index
    ldr w8, [x21, #4]    // mov eax, [r12 + LV_NODE_IDX]  ; elem count
    cmp x23, x8
    b.hs js_lval_store.done
    mov x0, x22
    call val_to_f64
    fcvt s0, d0
    ldr x3, [x21, #8]    // mov rcx, [r12 + LV_NAME_PTR]
    str s0, [x3, x23, lsl #2]
    b js_lval_store.done

js_lval_store.st_ctx2d_prop:
// ctx.fillStyle = colorStr
    ldr x0, [x21, #8]    // mov rdi, [r12 + LV_NAME_PTR]
    ldr x1, [x21, #16]    // mov rsi, [r12 + LV_NAME_LEN]
    adrp x2, s_fillStyle
    add x2, x2, :lo12:s_fillStyle
    mov w3, #9
    call str_eq
    cbz w8, js_lval_store.done
    mov x0, x19
    mov x1, x22
    add x2, x28, #1024
    add x3, x28, #1032
    call val_to_str
    ldr x0, [x28, #1024]
    ldr x1, [x28, #1032]
    add x2, x28, #1040
    call css_parse_color
    cbz w8, js_lval_store.done
    ldr w0, [x21, #4]    // mov edi, [r12 + LV_NODE_IDX]
    ldr w1, [x28, #1040]
    call canvas_set_fill_style
    b js_lval_store.done

js_lval_store.st_title:
    mov x0, x19
    mov x1, x22
    add x2, x28, #1024
    add x3, x28, #1032
    call val_to_str
    ldr x23, [x19]    // mov r14, [rbx + VM_DOC]
    mov x0, x23    // lea rdi, [r14 + DOC_ARENA]
    ldr x1, [x28, #1024]
    ldr x2, [x28, #1032]
    call arena_strdup
    cbz x8, js_lval_store.done
    str x8, [x23, #56]    // mov [r14 + DOC_TITLE_PTR], rax
    ldr w8, [x28, #1032]
    str w8, [x23, #64]    // mov [r14 + DOC_TITLE_LEN], eax
    mov w14, #1    // mov dword [r14 + DOC_DIRTY], 1
    str w14, [x23, #132]
    b js_lval_store.done

js_lval_store.st_node_prop:
    mov x0, x19
    mov x1, x22
    add x2, x28, #1024
    add x3, x28, #1032
    call val_to_str
    ldr x23, [x19]    // mov r14, [rbx + VM_DOC]
    ldr w24, [x21, #4]    // mov r15d, [r12 + LV_NODE_IDX]

    ldr x0, [x21, #8]    // mov rdi, [r12 + LV_NAME_PTR]
    ldr x1, [x21, #16]    // mov rsi, [r12 + LV_NAME_LEN]
    adrp x2, s_textContent
    add x2, x2, :lo12:s_textContent
    mov w3, #11
    call str_eq
    cbz w8, js_lval_store.np_inner
    mov x0, x23
    mov w1, w24
    ldr x2, [x28, #1024]
    ldr x3, [x28, #1032]
    call dom_set_text_content
    mov x0, x19
    mov w1, w24
    adrp x2, s_characterData
    add x2, x2, :lo12:s_characterData
    mov w3, #13
    call vm_notify_mutation
    b js_lval_store.done

js_lval_store.np_inner:
    ldr x0, [x21, #8]    // mov rdi, [r12 + LV_NAME_PTR]
    ldr x1, [x21, #16]    // mov rsi, [r12 + LV_NAME_LEN]
    adrp x2, s_innerHTML
    add x2, x2, :lo12:s_innerHTML
    mov w3, #9
    call str_eq
    cbz w8, js_lval_store.np_val
    mov x0, x23
    mov w1, w24
    ldr x2, [x28, #1024]
    ldr x3, [x28, #1032]
    call dom_set_inner_html
    mov x0, x19
    mov w1, w24
    call es_ce_on_connect
    mov x0, x19
    mov w1, w24
    adrp x2, s_childList
    add x2, x2, :lo12:s_childList
    mov w3, #9
    call vm_notify_mutation
    b js_lval_store.done

js_lval_store.np_val:
    ldr x0, [x21, #8]    // mov rdi, [r12 + LV_NAME_PTR]
    ldr x1, [x21, #16]    // mov rsi, [r12 + LV_NAME_LEN]
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    call str_eq
    cbz w8, js_lval_store.np_id
    ldr x8, [x23, #24]    // mov rax, [r14 + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    add x8, x8, x3
    ldr x0, [x8, #108]    // mov rdi, [rax + NODE_INPUT_BUF]
    cbz x0, js_lval_store.np_val_attr
    ldr x2, [x28, #1032]
    cmp x2, #255
    b.ls js_lval_store.np_vl_ok
    mov w2, #255
js_lval_store.np_vl_ok:
    stp x2, x8, [x28, #-16]!
    ldr x1, [x28, #1040]
    call mem_copy
    ldp x2, x8, [x28], #16
    ldr x0, [x8, #108]    // mov rdi, [rax + NODE_INPUT_BUF]
    strb wzr, [x0, x2]
    str w2, [x8, #116]    // mov [rax + NODE_INPUT_LEN], edx
js_lval_store.np_val_attr:
    mov x0, x23
    mov w1, w24
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    ldr x4, [x28, #1024]
    ldr x5, [x28, #1032]
    call dom_set_attr
    mov w14, #1    // mov dword [r14 + DOC_DIRTY], 1
    str w14, [x23, #132]
    b js_lval_store.done

js_lval_store.np_id:
    ldr x0, [x21, #8]    // mov rdi, [r12 + LV_NAME_PTR]
    ldr x1, [x21, #16]    // mov rsi, [r12 + LV_NAME_LEN]
    adrp x2, s_id
    add x2, x2, :lo12:s_id
    mov w3, #2
    call str_eq
    cbz w8, js_lval_store.np_cls
    mov x0, x23
    mov w1, w24
    adrp x2, s_id
    add x2, x2, :lo12:s_id
    mov w3, #2
    ldr x4, [x28, #1024]
    ldr x5, [x28, #1032]
    call dom_set_attr
    mov w14, #1    // mov dword [r14 + DOC_DIRTY], 1
    str w14, [x23, #132]
    b js_lval_store.done

js_lval_store.np_cls:
    ldr x0, [x21, #8]    // mov rdi, [r12 + LV_NAME_PTR]
    ldr x1, [x21, #16]    // mov rsi, [r12 + LV_NAME_LEN]
    adrp x2, s_className
    add x2, x2, :lo12:s_className
    mov w3, #9
    call str_eq
    cbz w8, js_lval_store.np_es_ext
    mov x0, x23
    mov w1, w24
    adrp x2, s_class
    add x2, x2, :lo12:s_class
    mov w3, #5
    ldr x4, [x28, #1024]
    ldr x5, [x28, #1032]
    call dom_set_attr
    mov w14, #1    // mov dword [r14 + DOC_DIRTY], 1
    str w14, [x23, #132]
    b js_lval_store.done
js_lval_store.np_es_ext:
// nodeValue / data / innerText / arbitrary DOM expando properties (Preact/React/htmx!)
    mov x0, x19
    mov w1, w24
    ldr x2, [x21, #8]    // mov rdx, [r12 + LV_NAME_PTR]
    ldr x3, [x21, #16]    // mov rcx, [r12 + LV_NAME_LEN]
    mov x4, x22
    call es_dom_set_prop
    b js_lval_store.done

js_lval_store.st_style_prop:
    mov x0, x19
    mov x1, x22
    add x2, x28, #1024
    add x3, x28, #1032
    call val_to_str

    ldr x0, [x21, #8]    // mov rdi, [r12 + LV_NAME_PTR]
    ldr x1, [x21, #16]    // mov rsi, [r12 + LV_NAME_LEN]
    call map_js_style_prop
    str x8, [x28, #1056]
    str x2, [x28, #1064]

    ldr x23, [x19]    // mov r14, [rbx + VM_DOC]
    ldr w24, [x21, #4]    // mov r15d, [r12 + LV_NODE_IDX]
    ldr x8, [x23, #24]    // mov rax, [r14 + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    add x0, x8, x3
    ldr x1, [x28, #1056]
    ldr x2, [x28, #1064]
    ldr x3, [x28, #1024]
    ldr x4, [x28, #1032]
    call css_parse_inline_prop

    str xzr, [x28, #1040]
    str xzr, [x28, #1048]
    mov x0, x23
    mov w1, w24
    adrp x2, s_style
    add x2, x2, :lo12:s_style
    mov w3, #5
    add x4, x28, #1040
    add x5, x28, #1048
    call dom_get_attr

    mov w4, #0
    ldr x2, [x28, #1048]
    cbz x2, js_lval_store.sp_prop
    cmp x2, #800
    b.ls js_lval_store.sp_old_ok
    mov w2, #800
js_lval_store.sp_old_ok:
    mov x0, x28
    ldr x1, [x28, #1040]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x4, [x28], #8
    mov w14, #59
    strb w14, [x28, x4]
    add x4, x4, #1
js_lval_store.sp_prop:
    ldr x2, [x28, #1064]
    add x3, x4, x2
    add x3, x3, #2
    cmp x3, #1020
    b.hi js_lval_store.sp_set
    add x0, x28, x4
    ldr x1, [x28, #1056]
    stp x2, x4, [x28, #-16]!
    call mem_copy
    ldp x2, x4, [x28], #16
    add x4, x4, x2
    mov w14, #58
    strb w14, [x28, x4]
    add x4, x4, #1
    ldr x2, [x28, #1032]
    mov w3, #1020
    sub x3, x3, x4
    cmp x2, x3
    csel x2, x3, x2, hi
    add x0, x28, x4
    ldr x1, [x28, #1024]
    stp x2, x4, [x28, #-16]!
    call mem_copy
    ldp x2, x4, [x28], #16
    add x4, x4, x2
js_lval_store.sp_set:
    mov x0, x23
    mov w1, w24
    adrp x2, s_style
    add x2, x2, :lo12:s_style
    mov w3, #5
    mov x5, x4
    mov x4, x28
    call dom_set_attr
    mov w14, #1    // mov dword [r14 + DOC_DIRTY], 1
    str w14, [x23, #132]

js_lval_store.done:
    add x28, x28, #1088
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// ============================================================================
// Function Execution: js_call_fn(rdi=vm, esi=fn_idx, rdx=args_arr, ecx=argc, r8=out_val)
// Supports 6-arg x86-64 JIT fast path, bound functions, shared lexical scope
// frames, arguments object, rest/default/destructured params, and hoisting!
// ============================================================================
js_call_fn:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: [rsp..71]=saved VM state, [rsp+72..119]=jit_args[6], [rsp+120]=jit_ret,
//        [rsp+128]=fn_ptr, [rsp+136]=saved_cur_scope, [rsp+144]=saved_scope_depth,
//        [rsp+160..223]=scratch/tmp_val
    sub x28, x28, #240
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov w23, w3
    mov x24, x4

    mov x0, x24
    call val_set_null

    cmp w21, #0
    b.lt js_call_fn.done
    ldr w15, [x19, #56]    // cmp r12d, [rbx + VM_FN_COUNT]
    cmp w21, w15
    b.hs js_call_fn.done
    ldr w14, [x19, #44]    // cmp dword [rbx + VM_CALL_DEPTH], VM_MAX_DEPTH
    cmp w14, #256
    b.lo js_call_fn.depth_ok
    mov x0, x19
    adrp x1, err_depth
    add x1, x1, :lo12:err_depth
    call vm_set_error
    b js_call_fn.done

js_call_fn.depth_ok:
// Check bound function (fn.bind(thisArg, ...boundArgs))
    mov x13, #384    // imul rax, r12, FN_SIZE
    mul x8, x21, x13
    add x4, x19, x8    // lea r8, [rbx + VM_FUNCS_OFF + rax]
    add x4, x4, #524288
    add x4, x4, #512
    ldr w14, [x4, #316]    // test dword [r8 + FN_FLAGS], FN_FLAG_BOUND
    tst w14, #0x10
    b.eq js_call_fn.not_bound
    sub x28, x28, #416    // merged args[16] (384B) + callee val (24B)
    mov w5, #0    // merged_argc = 0
    ldr w8, [x4, #332]    // mov eax, [r8 + FN_BOUND_ARGS]
    cmp w8, #0
    b.mi js_call_fn.bnd_call_args
    lsl x8, x8, #5
    add x16, x19, x8    // mov ecx, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w3, [x16, #3328]
    add x16, x19, x8    // mov r10, [rbx + VM_ARRS_OFF + rax + HARR_DATA]
    add x16, x16, #3686400
    ldr x9, [x16, #3336]
    mov w2, #0
js_call_fn.bnd_l1:
    cmp w2, w3
    b.hs js_call_fn.bnd_call_args
    cmp w5, #16
    b.hs js_call_fn.bnd_call_args
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    mov x13, #24    // imul r11, rdx, VAL_SIZE
    mul x10, x2, x13
    add x0, x28, x8
    add x1, x9, x10
    stp x2, x3, [x28, #-16]!
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call val_copy
    ldp x9, x5, [x28], #16
    ldp x4, x2, [x28], #16
    ldr x3, [x28], #8
    add w5, w5, #1
    add w2, w2, #1
    b js_call_fn.bnd_l1
js_call_fn.bnd_call_args:
    mov w2, #0
js_call_fn.bnd_l2:
    cmp w2, w23
    b.hs js_call_fn.bnd_invoke
    cmp w5, #16
    b.hs js_call_fn.bnd_invoke
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    mov x13, #24    // imul r11, rdx, VAL_SIZE
    mul x10, x2, x13
    add x0, x28, x8
    add x1, x22, x10
    stp x4, x2, [x28, #-16]!
    str x5, [x28, #-8]!
    call val_copy
    ldp x5, x4, [x28], #16
    ldr x2, [x28], #8
    add w5, w5, #1
    add w2, w2, #1
    b js_call_fn.bnd_l2
js_call_fn.bnd_invoke:
    mov w8, #5    // mov eax, JVT_FN
    // cmp dword [r8 + FN_BOUND_IS_NAT], 0
    ldr w14, [x4, #376]
    cbz w14, js_call_fn.bnd_t
    mov w8, #18    // mov eax, JVT_NATIVE_FN
js_call_fn.bnd_t:
    str w8, [x28, #384]    // mov [rsp + 384 + VAL_TYPE], eax
    ldr w8, [x4, #328]    // mov eax, [r8 + FN_BOUND_TARGET]
    str x8, [x28, #392]    // mov [rsp + 384 + VAL_DATA], rax
    str xzr, [x28, #400]    // mov qword [rsp + 384 + VAL_LEN], 0
    mov x0, x19
    add x1, x28, #384
    add x2, x4, #336    // lea rdx, [r8 + FN_BOUND_THIS]
    mov x3, x28
    mov w4, w5
    mov x5, x24
    call js_call_val
    add x28, x28, #416
    b js_call_fn.done

js_call_fn.not_bound:
// Fast-path: pure-ASM W^X x86-64 JIT execution (up to 6 int/bool args, simple global fn)
    adrp x16, g_js_jit_enabled
    ldr w14, [x16, :lo12:g_js_jit_enabled]
    cbz w14, js_call_fn.interp_exec
    // cmp dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_NULL
    ldr w14, [x19, #312]
    cbz w14, js_call_fn.jit_this_ok
// Also allow top-level window 'this' for pure numeric JIT functions!
    ldr w14, [x19, #312]    // cmp dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_call_fn.interp_exec
    ldr w8, [x19, #372]    // mov eax, [rbx + VM_WINDOW_OBJ]
    ldr w14, [x19, #320]    // cmp [rbx + VM_THIS_VAL + VAL_DATA], eax
    cmp w14, w8
    b.ne js_call_fn.interp_exec
js_call_fn.jit_this_ok:
    ldr w14, [x4, #316]    // test dword [r8 + FN_FLAGS], FN_FLAG_ASYNC | FN_FLAG_EXPR | FN_FLAG_REST | FN_FLAG_PSRC | FN_FLAG_STRICT
    mov w13, #47
    tst w14, w13
    b.ne js_call_fn.interp_exec
    ldr w14, [x4, #312]    // cmp dword [r8 + FN_ENV_ID], 0
    cmp w14, #0
    b.ge js_call_fn.interp_exec
    cmp w23, #6
    b.hi js_call_fn.interp_exec
    mov w3, #0
js_call_fn.jit_arg_chk:
    cmp w3, w23
    b.hs js_call_fn.jit_try
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    ldr w2, [x22, x8]    // mov edx, [r13 + rax + VAL_TYPE]
    cmp w2, #1    // cmp edx, JVT_INT
    b.eq js_call_fn.jit_arg_ok
    cmp w2, #3    // cmp edx, JVT_BOOL
    b.ne js_call_fn.interp_exec
js_call_fn.jit_arg_ok:
    add x16, x22, x8    // mov rdx, [r13 + rax + VAL_DATA]
    ldr x2, [x16, #8]
    add x16, x28, x3, lsl #3
    str x2, [x16, #72]
    add w3, w3, #1
    b js_call_fn.jit_arg_chk
js_call_fn.jit_try:
    mov x0, x19
    mov w1, w21
    add x2, x28, #72
    mov w3, w23
    add x4, x28, #120
    call js_jit_call_fn
    cbnz x8, js_call_fn.interp_exec
    mov w14, #1    // mov dword [rbx + VM_JIT_USED], 1
    str w14, [x19, #236]
    mov w14, #1
    adrp x16, g_js_jit_used
    str w14, [x16, :lo12:g_js_jit_used]
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    ldr x8, [x28, #120]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str xzr, [x24, #16]    // mov qword [r15 + VAL_LEN], 0
    b js_call_fn.done

js_call_fn.interp_exec:
    ldr x8, [x19, #8]    // mov rax, [rbx + VM_SRC]
    str x8, [x28]
    ldr x8, [x19, #16]    // mov rax, [rbx + VM_SRC_LEN]
    str x8, [x28, #8]
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #16]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #24]
    ldr w8, [x19, #364]    // mov eax, [rbx + VM_CUR_SCOPE]
    str w8, [x28, #136]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #32]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #40]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #48]
    ldr w8, [x19, #40]    // mov eax, [rbx + VM_RETURNING]
    str w8, [x28, #56]
    ldr w8, [x19, #260]    // mov eax, [rbx + VM_BREAK_FLAG]
    str w8, [x28, #60]
    ldr w8, [x19, #256]    // mov eax, [rbx + VM_SCOPE_DEPTH]
    str w8, [x28, #144]
    adrp x16, g_vm_strict
    ldr w8, [x16, :lo12:g_vm_strict]
    str w8, [x28, #148]

    ldr w14, [x19, #44]    // inc dword [rbx + VM_CALL_DEPTH]
    add w14, w14, #1
    str w14, [x19, #44]
    ldr w14, [x19, #256]    // inc dword [rbx + VM_SCOPE_DEPTH]
    add w14, w14, #1
    str w14, [x19, #256]

    mov x13, #384    // imul rax, r12, FN_SIZE
    mul x8, x21, x13
    add x4, x19, x8    // lea r8, [rbx + VM_FUNCS_OFF + rax]
    add x4, x4, #524288
    add x4, x4, #512
    str x4, [x28, #128]
    mov w8, #0
    ldr w14, [x4, #316]    // test dword [r8 + FN_FLAGS], FN_FLAG_STRICT
    tst w14, #0x20
    cset w12, ne
    bfi x8, x12, #0, #8
    adrp x16, g_vm_strict
    str w8, [x16, :lo12:g_vm_strict]

// Allocate fresh shared lexical function scope whose parent = fn.FN_ENV_ID (or 0)!
    ldr w1, [x4, #312]    // mov esi, [r8 + FN_ENV_ID]
    cmp w1, #0
    b.pl js_call_fn.have_par
    mov w1, #0
js_call_fn.have_par:
    mov x0, x19
    mov w2, #1    // is_fn_scope = 1
    call vm_scope_new
    str w8, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], eax

// Bind `arguments` array-like HOBJ (CRITICAL for Preact & React!)
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi js_call_fn.bind_params_start
    str w8, [x28, #152]    // args_obj_id
    mov w14, #1    // mov dword [rsp + 160 + VAL_TYPE], JVT_INT
    str w14, [x28, #160]
    str x23, [x28, #168]    // mov [rsp + 160 + VAL_DATA], r14
    str xzr, [x28, #176]    // mov qword [rsp + 160 + VAL_LEN], 0
    mov x0, x19
    mov w1, w8
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    add x4, x28, #160
    call vm_hobj_set
    mov w5, #0
js_call_fn.ba_loop:
    cmp w5, w23
    b.hs js_call_fn.ba_decl
    mov x0, x5
    add x1, x28, #192
    str x5, [x28, #-8]!
    call i64_to_dec
    ldr x5, [x28]
    mov x13, #24    // imul rcx, r9, VAL_SIZE
    mul x3, x5, x13
    add x4, x22, x3
    mov x0, x19
    ldr w1, [x28, #160]
    add x2, x28, #200
    mov x3, x8
    call vm_hobj_set
    ldr x5, [x28], #8
    add w5, w5, #1
    b js_call_fn.ba_loop
js_call_fn.ba_decl:
    mov w14, #8    // mov dword [rsp + 160 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #160]
    ldr w8, [x28, #152]
    str x8, [x28, #168]    // mov [rsp + 160 + VAL_DATA], rax
    mov x0, x19
    adrp x1, s_arguments
    add x1, x1, :lo12:s_arguments
    mov w2, #9
    add x3, x28, #160
    call vm_decl_var

js_call_fn.bind_params_start:
    ldr x4, [x28, #128]
// If function has default/destructured/rest param source, bind via js_bind_param_src!
    ldr w14, [x4, #316]    // test dword [r8 + FN_FLAGS], FN_FLAG_PSRC
    tst w14, #0x8
    b.eq js_call_fn.bind_simple_params
    mov x0, x19
    ldr x1, [x4, #360]    // mov rsi, [r8 + FN_PARAM_SRC_PTR]
    ldr x2, [x4, #368]    // mov rdx, [r8 + FN_PARAM_SRC_LEN]
    mov x3, x22
    mov w4, w23
    call js_bind_param_src
    b js_call_fn.run_body

js_call_fn.bind_simple_params:
    mov w5, #0
js_call_fn.bind_params:
    ldr w15, [x4, #36]    // cmp r9d, [r8 + FN_PARAM_COUNT]
    cmp w5, w15
    b.hs js_call_fn.run_body
// Check rest param index
    ldr w15, [x4, #324]    // cmp r9d, [r8 + FN_REST_IDX]
    cmp w5, w15
    b.eq js_call_fn.bind_rest_param
    lsl x8, x5, #4
    add x1, x4, x8    // lea rsi, [r8 + FN_PARAMS + rax]
    add x1, x1, #56
    stp x5, x4, [x28, #-16]!
    mov x0, x1
    call str_len
    mov x2, x8
    ldp x5, x4, [x28], #16
    lsl x8, x5, #4
    add x1, x4, x8    // lea rsi, [r8 + FN_PARAMS + rax]
    add x1, x1, #56
    cmp w5, w23
    b.hs js_call_fn.param_undef
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    add x3, x22, x8
    b js_call_fn.do_bind
js_call_fn.param_undef:
    add x3, x28, #160
    stp x2, x1, [x28, #-16]!
    stp x5, x4, [x28, #-16]!
    mov x0, x3
    call val_set_null
    ldp x5, x4, [x28], #16
    ldp x2, x1, [x28], #16
    add x3, x28, #160
js_call_fn.do_bind:
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    call vm_decl_var
    ldp x5, x4, [x28], #16
    add w5, w5, #1
    b js_call_fn.bind_params

js_call_fn.bind_rest_param:
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    mov w9, w8
    ldp x5, x4, [x28], #16
    mov w3, w5
js_call_fn.brp_l:
    cmp w3, w23
    b.hs js_call_fn.brp_set
    stp x5, x4, [x28, #-16]!
    stp x3, x9, [x28, #-16]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    mov x0, x19
    mov w1, w9
    add x2, x22, x8
    call vm_harr_push
    ldp x3, x9, [x28], #16
    ldp x5, x4, [x28], #16
    add w3, w3, #1
    b js_call_fn.brp_l
js_call_fn.brp_set:
    mov w14, #9    // mov dword [rsp + 160 + VAL_TYPE], JVT_ARR
    str w14, [x28, #160]
    str x9, [x28, #168]    // mov [rsp + 160 + VAL_DATA], r10
    lsl x8, x5, #4
    add x1, x4, x8    // lea rsi, [r8 + FN_PARAMS + rax]
    add x1, x1, #56
    stp x5, x4, [x28, #-16]!
    mov x0, x1
    call str_len
    mov x2, x8
    ldp x5, x4, [x28], #16
    lsl x8, x5, #4
    add x1, x4, x8    // lea rsi, [r8 + FN_PARAMS + rax]
    add x1, x1, #56
    add x3, x28, #160
    mov x0, x19
    call vm_decl_var

js_call_fn.run_body:
    ldr x4, [x28, #128]
// Hoist nested named function declarations inside block function bodies!
    ldr w14, [x4, #316]    // test dword [r8 + FN_FLAGS], FN_FLAG_EXPR
    tst w14, #0x1
    b.ne js_call_fn.no_hoist
    mov x0, x19
    ldr x1, [x4, #40]    // mov rsi, [r8 + FN_BODY_PTR]
    ldr x2, [x4, #48]    // mov rdx, [r8 + FN_BODY_LEN]
    call vm_hoist_body
    ldr x4, [x28, #128]
js_call_fn.no_hoist:
    ldr x8, [x4, #40]    // mov rax, [r8 + FN_BODY_PTR]
    str x8, [x19, #8]    // mov [rbx + VM_SRC], rax
    ldr x8, [x4, #48]    // mov rax, [r8 + FN_BODY_LEN]
    str x8, [x19, #16]    // mov [rbx + VM_SRC_LEN], rax
    str xzr, [x19, #24]    // mov qword [rbx + VM_POS], 0
    mov w14, #1    // mov dword [rbx + VM_CAN_REGEX], 1
    str w14, [x19, #360]
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    add x0, x19, #96    // lea rdi, [rbx + VM_RET_VAL]
    call val_set_null

    mov x0, x19
    call js_lex_next
    ldr x4, [x28, #128]
    ldr w14, [x4, #316]    // test dword [r8 + FN_FLAGS], FN_FLAG_EXPR
    tst w14, #0x1
    b.ne js_call_fn.run_arrow_expr

js_call_fn.body_loop:
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_call_fn.body_end
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_call_fn.body_end
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_call_fn.body_end
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbnz w14, js_call_fn.body_end
    ldr x14, [x19, #24]    // push qword [rbx + VM_POS]
    str x14, [x28, #-8]!
    ldr x14, [x19, #68]    // push qword [rbx + VM_TOK_KIND]
    str x14, [x28, #-8]!
    mov x0, x19
    call js_parse_stmt
    ldp x3, x8, [x28], #16
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_call_fn.body_end
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_call_fn.body_end
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_call_fn.body_end
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbnz w14, js_call_fn.body_end
    ldr x15, [x19, #24]    // cmp rax, [rbx + VM_POS]
    cmp x8, x15
    b.ne js_call_fn.body_loop
    ldr w15, [x19, #68]    // cmp ecx, [rbx + VM_TOK_KIND]
    cmp w3, w15
    b.ne js_call_fn.body_loop
    mov w14, #1    // mov dword [rbx + VM_ERROR], 1
    str w14, [x19, #36]
    b js_call_fn.body_end

js_call_fn.run_arrow_expr:
    mov x0, x19
    add x1, x19, #96    // lea rsi, [rbx + VM_RET_VAL]
    call js_parse_expr

js_call_fn.body_end:
    mov x0, x24
    add x1, x19, #96    // lea rsi, [rbx + VM_RET_VAL]
    call val_copy

// If async function: wrap return value (or caught exception) in a Promise!
    ldr x4, [x28, #128]
    ldr w14, [x4, #316]    // test dword [r8 + FN_FLAGS], FN_FLAG_ASYNC
    tst w14, #0x2
    b.eq js_call_fn.restore_state
    ldr w14, [x19, #36]    // cmp dword [rbx + VM_ERROR], 2
    cmp w14, #2
    b.ne js_call_fn.async_ok
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    mov x0, x19
    add x1, x19, #288    // lea rsi, [rbx + VM_THROW_VAL]
    mov x2, x24
    call vm_promise_make_rejected
    b js_call_fn.restore_state
js_call_fn.async_ok:
    mov x0, x19
    mov x1, x24
    mov x2, x24
    call vm_promise_wrap

js_call_fn.restore_state:
    ldr w14, [x19, #44]    // dec dword [rbx + VM_CALL_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #44]
    ldr w8, [x28, #148]
    adrp x16, g_vm_strict
    str w8, [x16, :lo12:g_vm_strict]
    ldr w8, [x28, #144]
    str w8, [x19, #256]    // mov [rbx + VM_SCOPE_DEPTH], eax
    ldr w8, [x28, #136]
    str w8, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], eax
    ldr x8, [x28]
    str x8, [x19, #8]    // mov [rbx + VM_SRC], rax
    ldr x8, [x28, #8]
    str x8, [x19, #16]    // mov [rbx + VM_SRC_LEN], rax
    ldr x8, [x28, #16]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #24]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #32]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #40]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #48]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
    ldr w8, [x28, #56]
    str w8, [x19, #40]    // mov [rbx + VM_RETURNING], eax
    ldr w8, [x28, #60]
    str w8, [x19, #260]    // mov [rbx + VM_BREAK_FLAG], eax

js_call_fn.done:
    add x28, x28, #240
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// js_bind_param_src(rdi=vm, rsi=psrc, rdx=plen, rcx=args, r8d=argc)
// Binds parameters supporting defaults (a = expr), rest (...args), and
// destructuring ({a, b: c = 1}, [x, y = 2, ...r])!
// ============================================================================
js_bind_param_src:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64    // [rsp..23]=arg_val, [rsp+24]=idx
    mov x19, x0
    mov x21, x3    // args
    mov w22, w4    // argc
    str x1, [x19, #8]    // mov [rbx + VM_SRC], rsi
    str x2, [x19, #16]    // mov [rbx + VM_SRC_LEN], rdx
    str xzr, [x19, #24]    // mov qword [rbx + VM_POS], 0
    mov w14, #1    // mov dword [rbx + VM_CAN_REGEX], 1
    str w14, [x19, #360]
    str xzr, [x28, #24]

    mov x0, x19
    call js_lex_next
js_bind_param_src.loop:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    // cmp eax, TOK_EOF
    cbz w8, js_bind_param_src.done
    cmp w8, #5    // cmp eax, TOK_RPAREN
    b.eq js_bind_param_src.done
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_bind_param_src.done

// Rest parameter: ...name
    cmp w8, #48    // cmp eax, TOK_DOTDOTDOT
    b.ne js_bind_param_src.chk_destr
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_bind_param_src.done
    ldr x23, [x19, #72]    // mov r14, [rbx + VM_TOK_PTR]
    ldr x24, [x19, #80]    // mov r15, [rbx + VM_TOK_LEN]
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #32]
    ldr x3, [x28, #24]
js_bind_param_src.rl:
    cmp w3, w22
    b.hs js_bind_param_src.r_bind
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    mov x0, x19
    ldr w1, [x28, #40]
    add x2, x21, x8
    call vm_harr_push
    ldr x3, [x28], #8
    add w3, w3, #1
    b js_bind_param_src.rl
js_bind_param_src.r_bind:
    mov w14, #9    // mov dword [rsp + VAL_TYPE], JVT_ARR
    str w14, [x28]
    ldr w8, [x28, #32]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov x1, x23
    mov x2, x24
    mov x3, x28
    call vm_decl_var
    mov x0, x19
    call js_lex_next
    b js_bind_param_src.done

js_bind_param_src.chk_destr:
// Load current arg value (or undefined if idx >= argc)
    mov x0, x28
    call val_set_null
    ldr x3, [x28, #24]
    cmp w3, w22
    b.hs js_bind_param_src.got_arg
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    mov x0, x28
    add x1, x21, x8
    call val_copy
js_bind_param_src.got_arg:
    ldr x14, [x28, #24]
    add x14, x14, #1
    str x14, [x28, #24]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #6    // cmp eax, TOK_LBRACE
    b.eq js_bind_param_src.do_destr
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.eq js_bind_param_src.do_destr
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.ne js_bind_param_src.next_c
    ldr x23, [x19, #72]    // mov r14, [rbx + VM_TOK_PTR]
    ldr x24, [x19, #80]    // mov r15, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    cmp w14, #19
    b.ne js_bind_param_src.decl_simple
    mov x0, x19
    call js_lex_next
// Evaluate default expression ONLY if arg is undefined (JVT_NULL && VAL_DATA==0)
    // cmp dword [rsp + VAL_TYPE], JVT_NULL
    ldr w14, [x28]
    cbnz w14, js_bind_param_src.skip_def
    // cmp qword [rsp + VAL_DATA], 0
    ldr x14, [x28, #8]
    cbnz x14, js_bind_param_src.skip_def
    mov x0, x19
    mov x1, x28
    call js_parse_assign
    b js_bind_param_src.decl_simple
js_bind_param_src.skip_def:
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    add x1, x28, #32
    call js_parse_assign
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
js_bind_param_src.decl_simple:
    mov x0, x19
    mov x1, x23
    mov x2, x24
    mov x3, x28
    call vm_decl_var
    b js_bind_param_src.next_c

js_bind_param_src.do_destr:
    mov x0, x19
    mov x1, x28
    mov w2, #0    // is_var = 0 (local param)
    call js_bind_pattern
// Optional default on destructured param `= {}` (already bound if undefined)
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    cmp w14, #19
    b.ne js_bind_param_src.next_c
    mov x0, x19
    call js_lex_next
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    add x1, x28, #32
    call js_parse_assign
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0

js_bind_param_src.next_c:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_bind_param_src.loop
    mov x0, x19
    call js_lex_next
    b js_bind_param_src.loop

js_bind_param_src.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Function Literal & Arrow Function Parsers
// ============================================================================

// js_parse_func_lit(rdi=vm, rsi=out_val, edx=allow_name)
js_parse_func_lit:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
    mov x19, x0
    mov x21, x1
    str w2, [x28, #40]    // save allow_name (1=decl, 0=expr)
    str xzr, [x28]
    str xzr, [x28, #8]

    mov x0, x21
    call val_set_null

    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_parse_func_lit.params
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #8]
    mov x0, x19
    call js_lex_next

js_parse_func_lit.params:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    cmp w14, #4
    b.ne js_parse_func_lit.bad_fn
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]  ; byte right after '('
    str x8, [x28, #32]    // psrc_start
    mov x0, x19
    call js_lex_next

    ldr w8, [x19, #56]    // mov eax, [rbx + VM_FN_COUNT]
    cmp w8, #8192    // cmp eax, VM_MAX_FUNCS
    b.hs js_parse_func_lit.oom_fn
    str w8, [x28, #16]
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_func_lit.skip_param_alloc
    ldr w14, [x19, #56]    // inc dword [rbx + VM_FN_COUNT]
    add w14, w14, #1
    str w14, [x19, #56]
    mov x13, #384    // imul rcx, rax, FN_SIZE
    mul x3, x8, x13
    add x22, x19, x3    // lea r13, [rbx + VM_FUNCS_OFF + rcx]
    add x22, x22, #524288
    add x22, x22, #512
    mov x0, x22
    mov w1, #384    // mov esi, FN_SIZE
    call mem_zero
    mov w14, #-1    // mov dword [r13 + FN_ENV_ID], -1
    str w14, [x22, #312]
    mov w14, #-1    // mov dword [r13 + FN_OBJ_ID], -1
    str w14, [x22, #320]
    mov w14, #-1    // mov dword [r13 + FN_REST_IDX], -1
    str w14, [x22, #324]
    ldr x2, [x28, #8]
    cbz x2, js_parse_func_lit.p_loop
    cmp x2, #31
    b.ls js_parse_func_lit.fn_nl_ok
    mov w2, #31
js_parse_func_lit.fn_nl_ok:
    str w2, [x22, #32]    // mov [r13 + FN_NAME_LEN], edx
    mov x0, x22    // lea rdi, [r13 + FN_NAME]
    ldr x1, [x28]
    call mem_copy
    b js_parse_func_lit.p_loop
js_parse_func_lit.skip_param_alloc:
    mov w22, #0

js_parse_func_lit.p_loop:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    cmp w14, #5
    b.eq js_parse_func_lit.p_end
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_parse_func_lit.bad_fn
// Handle complex params: ...rest, {a,b}, [x,y], or a = default
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #48    // cmp eax, TOK_DOTDOTDOT
    b.eq js_parse_func_lit.p_complex
    cmp w8, #6    // cmp eax, TOK_LBRACE
    b.eq js_parse_func_lit.p_complex
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.eq js_parse_func_lit.p_complex
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.ne js_parse_func_lit.bad_fn
    cbz x22, js_parse_func_lit.p_adv
    ldr w8, [x22, #36]    // mov eax, [r13 + FN_PARAM_COUNT]
    cmp w8, #16    // cmp eax, FN_MAX_PARAMS
    b.hs js_parse_func_lit.p_adv
    ldr w14, [x22, #36]    // inc dword [r13 + FN_PARAM_COUNT]
    add w14, w14, #1
    str w14, [x22, #36]
    lsl x3, x8, #4
    ldr x2, [x19, #80]    // mov rdx, [rbx + VM_TOK_LEN]
    cmp x2, #15
    b.hi js_parse_func_lit.p_complex
    add x0, x22, x3    // lea rdi, [r13 + FN_PARAMS + rcx]
    add x0, x0, #56
    ldr x1, [x19, #72]    // mov rsi, [rbx + VM_TOK_PTR]
    stp x2, x0, [x28, #-16]!
    call mem_copy
    ldp x2, x0, [x28], #16
    strb wzr, [x0, x2]
js_parse_func_lit.p_adv:
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    cmp w14, #19
    b.eq js_parse_func_lit.p_complex
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_parse_func_lit.p_loop
    mov x0, x19
    call js_lex_next
    b js_parse_func_lit.p_loop

js_parse_func_lit.p_complex:
// Scan balanced parens to closing ')' and store raw param source slice for js_bind_param_src!
    ldr x4, [x19, #8]    // mov r8, [rbx + VM_SRC]
    ldr x5, [x19, #16]    // mov r9, [rbx + VM_SRC_LEN]
    ldr x8, [x28, #32]
    mov w3, #1    // paren depth
js_parse_func_lit.pc_sc:
    cmp x8, x5
    b.hs js_parse_func_lit.bad_fn
    ldrb w2, [x4, x8]
    and w14, w2, #0xff
    cmp w14, #34
    b.eq js_parse_func_lit.pc_q
    and w14, w2, #0xff
    cmp w14, #39
    b.eq js_parse_func_lit.pc_q
    and w14, w2, #0xff
    cmp w14, #40
    b.ne js_parse_func_lit.pc_rp
    add w3, w3, #1
    add x8, x8, #1
    b js_parse_func_lit.pc_sc
js_parse_func_lit.pc_rp:
    and w14, w2, #0xff
    cmp w14, #41
    b.ne js_parse_func_lit.pc_i
    subs w3, w3, #1
    b.eq js_parse_func_lit.pc_found
js_parse_func_lit.pc_i:
    add x8, x8, #1
    b js_parse_func_lit.pc_sc
js_parse_func_lit.pc_q:
    bfi x9, x2, #0, #8
    add x8, x8, #1
js_parse_func_lit.pc_ql:
    cmp x8, x5
    b.hs js_parse_func_lit.bad_fn
    ldrb w2, [x4, x8]
    add x8, x8, #1
    and w14, w2, #0xff
    cmp w14, #92
    b.ne js_parse_func_lit.pc_qe
    add x8, x8, #1
    b js_parse_func_lit.pc_ql
js_parse_func_lit.pc_qe:
    and w14, w2, #0xff
    and w15, w9, #0xff
    cmp w14, w15
    b.ne js_parse_func_lit.pc_ql
    b js_parse_func_lit.pc_sc
js_parse_func_lit.pc_found:
    cbz x22, js_parse_func_lit.pc_pos
    mov x2, x8
    ldr x15, [x28, #32]
    sub x2, x2, x15
    ldr x1, [x28, #32]
    ldr x15, [x19, #8]    // add rsi, [rbx + VM_SRC]
    add x1, x1, x15
    stp x2, x8, [x28, #-16]!
    mov x0, x19
    call vm_arena_strdup
    ldr x2, [x28], #8
    str x8, [x22, #360]    // mov [r13 + FN_PARAM_SRC_PTR], rax
    str x2, [x22, #368]    // mov [r13 + FN_PARAM_SRC_LEN], rdx
    ldr w14, [x22, #316]    // or dword [r13 + FN_FLAGS], FN_FLAG_PSRC
    orr w14, w14, #0x8
    str w14, [x22, #316]
    ldr x8, [x28], #8
js_parse_func_lit.pc_pos:
    add x8, x8, #1    // skip ')'
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov x0, x19
    call js_lex_next
    b js_parse_func_lit.p_body

js_parse_func_lit.p_end:
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    cbz w8, js_parse_func_lit.done
js_parse_func_lit.p_body:

    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LBRACE
    cmp w14, #6
    b.ne js_parse_func_lit.bad_fn
    ldr x23, [x19, #24]    // mov r14, [rbx + VM_POS]  ; body start
    str x23, [x28, #24]
    mov x0, x19
    call vm_scan_brace
    cmp x8, #0
    b.mi js_parse_func_lit.bad_fn
    mov x23, x8    // index of '}'
    mov x2, x23
    ldr x15, [x28, #24]
    sub x2, x2, x15
    add x8, x23, #1
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax

    cbz x22, js_parse_func_lit.fn_next_tok
    ldr x1, [x28, #24]
    ldr x15, [x19, #8]    // add rsi, [rbx + VM_SRC]
    add x1, x1, x15
    str x2, [x28, #-8]!
    mov x0, x19
    call vm_arena_strdup
    ldr x2, [x28], #8
    str x8, [x22, #40]    // mov [r13 + FN_BODY_PTR], rax
    str x2, [x22, #48]    // mov [r13 + FN_BODY_LEN], rdx
// Inherit strict mode or detect "use strict" / 'use strict' directive prologue!
    adrp x16, g_vm_strict
    ldr w14, [x16, :lo12:g_vm_strict]
    cbnz w14, js_parse_func_lit.fn_set_strict
    mov x4, x8
    mov x5, x2
js_parse_func_lit.fsc_ws:
    cbz x5, js_parse_func_lit.fn_strict_done
    ldrb w14, [x4]
    bfi x3, x14, #0, #8
    and w14, w3, #0xff
    cmp w14, #32
    b.eq js_parse_func_lit.fsc_ws_n
    and w14, w3, #0xff
    cmp w14, #9
    b.eq js_parse_func_lit.fsc_ws_n
    and w14, w3, #0xff
    cmp w14, #10
    b.eq js_parse_func_lit.fsc_ws_n
    and w14, w3, #0xff
    cmp w14, #13
    b.eq js_parse_func_lit.fsc_ws_n
    b js_parse_func_lit.fsc_chk
js_parse_func_lit.fsc_ws_n:
    add x4, x4, #1
    sub x5, x5, #1
    b js_parse_func_lit.fsc_ws
js_parse_func_lit.fsc_chk:
    cmp x5, #12
    b.lo js_parse_func_lit.fn_strict_done
    and w14, w3, #0xff
    cmp w14, #34
    b.eq js_parse_func_lit.fsc_q
    and w14, w3, #0xff
    cmp w14, #39
    b.ne js_parse_func_lit.fn_strict_done
js_parse_func_lit.fsc_q:
    ldrb w14, [x4, #11]
    and w15, w3, #0xff
    cmp w14, w15
    b.ne js_parse_func_lit.fn_strict_done
    ldr w14, [x4, #1]    // "use "
    movz w13, #0x7375
    movk w13, #0x2065, lsl #16
    cmp w14, w13
    b.ne js_parse_func_lit.fn_strict_done
    ldr w14, [x4, #5]    // "stri"
    movz w13, #0x7473
    movk w13, #0x6972, lsl #16
    cmp w14, w13
    b.ne js_parse_func_lit.fn_strict_done
    ldrh w14, [x4, #9]    // "ct"
    mov w13, #29795
    cmp w14, w13
    b.ne js_parse_func_lit.fn_strict_done
js_parse_func_lit.fn_set_strict:
    ldr w14, [x22, #316]    // or dword [r13 + FN_FLAGS], FN_FLAG_STRICT
    orr w14, w14, #0x20
    str w14, [x22, #316]
js_parse_func_lit.fn_strict_done:

// Capture lexical closure environment if inside a block/function scope!
    mov x0, x19
    call vm_capture_env
    str w8, [x22, #312]    // mov [r13 + FN_ENV_ID], eax

    mov w14, #5    // mov dword [r12 + VAL_TYPE], JVT_FN
    str w14, [x21]
    ldr w8, [x28, #16]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str xzr, [x21, #16]    // mov qword [r12 + VAL_LEN], 0

    // only bind name in enclosing scope for declarations!
    ldr w14, [x28, #40]
    cbz w14, js_parse_func_lit.fn_next_tok
    ldr x14, [x28, #8]
    cbz x14, js_parse_func_lit.fn_next_tok
    mov x0, x19
    ldr x1, [x28]
    ldr x2, [x28, #8]
    mov x3, x21
    call vm_decl_var_fn

js_parse_func_lit.fn_next_tok:
    mov x0, x19
    call js_lex_next
    b js_parse_func_lit.done

js_parse_func_lit.oom_fn:
    mov x0, x19
    adrp x1, err_oom
    add x1, x1, :lo12:err_oom
    call vm_set_error
    b js_parse_func_lit.done
js_parse_func_lit.bad_fn:
    mov x0, x19
    adrp x1, err_unexpected
    add x1, x1, :lo12:err_unexpected
    call vm_set_error
js_parse_func_lit.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// js_parse_arrow_body(rdi=vm, rsi=fn_ptr_or_0, edx=fn_idx, rcx=out_val)
// Called right when current token is TOK_ARROW ('=>').
js_parse_arrow_body:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // vm
    mov x21, x1    // fn_ptr (or 0 if skipping)
    mov w22, w2    // fn_idx
    mov x23, x3    // out_val

    ldr x24, [x19, #24]    // mov r15, [rbx + VM_POS]  ; byte right after '=>'
    mov x0, x19
    call js_lex_next    // advance to first token of body

    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LBRACE
    cmp w14, #6
    b.eq js_parse_arrow_body.block_body

// Single-expression arrow body: scan from r15 (skipping leading ws)
    ldr x4, [x19, #8]    // mov r8, [rbx + VM_SRC]
    ldr x5, [x19, #16]    // mov r9, [rbx + VM_SRC_LEN]
js_parse_arrow_body.ws:
    cmp x24, x5
    b.hs js_parse_arrow_body.scan_e
    ldrb w14, [x4, x24]
    cmp w14, #32
    b.hi js_parse_arrow_body.scan_e
    add x24, x24, #1
    b js_parse_arrow_body.ws
js_parse_arrow_body.scan_e:
    mov x0, x19
    mov x1, x24
    call vm_scan_arrow_expr
    mov x2, x8
    sub x2, x2, x24    // body_len
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax  ; stop right at delimiter
    cbz x21, js_parse_arrow_body.adv
    ldr x1, [x19, #8]    // mov rsi, [rbx + VM_SRC]
    add x1, x1, x24
    str x2, [x28, #-8]!
    mov x0, x19
    call vm_arena_strdup
    ldr x2, [x28], #8
    str x8, [x21, #40]    // mov [r12 + FN_BODY_PTR], rax
    str x2, [x21, #48]    // mov [r12 + FN_BODY_LEN], rdx
    mov w14, #1    // mov dword [r12 + FN_FLAGS], FN_FLAG_EXPR
    str w14, [x21, #316]
    b js_parse_arrow_body.fin_fn

js_parse_arrow_body.block_body:
    ldr x24, [x19, #24]    // mov r15, [rbx + VM_POS]  ; byte right after '{'
    mov x0, x19
    call vm_scan_brace
    cmp x8, #0
    b.mi js_parse_arrow_body.bad
    mov x2, x8
    sub x2, x2, x24
    add x8, x8, #1
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    cbz x21, js_parse_arrow_body.adv
    ldr x1, [x19, #8]    // mov rsi, [rbx + VM_SRC]
    add x1, x1, x24
    str x2, [x28, #-8]!
    mov x0, x19
    call vm_arena_strdup
    ldr x2, [x28], #8
    str x8, [x21, #40]    // mov [r12 + FN_BODY_PTR], rax
    str x2, [x21, #48]    // mov [r12 + FN_BODY_LEN], rdx

js_parse_arrow_body.fin_fn:
    mov x0, x19
    call vm_capture_env
    str w8, [x21, #312]    // mov [r12 + FN_ENV_ID], eax
    mov w14, #5    // mov dword [r14 + VAL_TYPE], JVT_FN
    str w14, [x23]
    str x22, [x23, #8]    // mov [r14 + VAL_DATA], r13
    str xzr, [x23, #16]    // mov qword [r14 + VAL_LEN], 0

js_parse_arrow_body.adv:
    mov x0, x19
    call js_lex_next
    b js_parse_arrow_body.done
js_parse_arrow_body.bad:
    mov x0, x19
    adrp x1, err_unexpected
    add x1, x1, :lo12:err_unexpected
    call vm_set_error
js_parse_arrow_body.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Postfix Frame Layout (shared with method helpers below)
// ============================================================================

// ============================================================================
// Math.* Method Dispatcher: vm_exec_math(rdi=vm, rsi=pf, rdx=out_val)
// Supports: sin, cos, sqrt, floor, ceil, round, abs, min, max, imul
// ============================================================================
vm_exec_math:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]

// Check Math.min / Math.max BEFORE argc<1 guard (0 args -> +Inf / -Inf!)
    mov x0, x23
    mov x1, x24
    adrp x2, s_min
    add x2, x2, :lo12:s_min
    mov w3, #3
    call str_eq
    cbnz w8, vm_exec_math.do_minmax_early
    mov x0, x23
    mov x1, x24
    adrp x2, s_max
    add x2, x2, :lo12:s_max
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_math.m_argc_chk
    mov w3, #1
    b vm_exec_math.mm_go
vm_exec_math.do_minmax_early:
    mov w3, #0
    b vm_exec_math.mm_go

vm_exec_math.m_argc_chk:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.hs vm_exec_math.m_sin
// 0 args for floor/ceil/round/abs/sqrt/sin/cos -> NaN!
    adrp x16, f64_nan_vm
    ldr x8, [x16, :lo12:f64_nan_vm]
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_math.done
vm_exec_math.m_sin:

// Math.sin(x)
    mov x0, x23
    mov x1, x24
    adrp x2, s_sin
    add x2, x2, :lo12:s_sin
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_math.m_cos
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    str d0, [x28]
    ldr d20, [x28]
    fmov d16, d20
    bl __sincos
    fmov d20, d16
    str d20, [x28]
    ldr x8, [x28]
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_math.done

vm_exec_math.m_cos:
    mov x0, x23
    mov x1, x24
    adrp x2, s_cos
    add x2, x2, :lo12:s_cos
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_math.m_sqrt
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    str d0, [x28]
    ldr d20, [x28]
    fmov d16, d20
    bl __sincos
    fmov d20, d17
    str d20, [x28]
    ldr x8, [x28]
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_math.done

vm_exec_math.m_sqrt:
    mov x0, x23
    mov x1, x24
    adrp x2, s_sqrt
    add x2, x2, :lo12:s_sqrt
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_math.m_floor
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    fsqrt d0, d0
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str d0, [x22, #8]    // movsd [r13 + VAL_DATA], xmm0
    b vm_exec_math.done

vm_exec_math.m_floor:
    mov x0, x23
    mov x1, x24
    adrp x2, s_floor
    add x2, x2, :lo12:s_floor
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_math.m_ceil
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_INT
    cmp w14, #1
    b.ne vm_exec_math.mf_flt
    ldr x8, [x21, #8]    // mov rax, [r12 + PF_ARGS + VAL_DATA]
    b vm_exec_math.ret_int
vm_exec_math.mf_flt:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call vm_val_to_num_f64
    fcmp d0, d0
    b.vs vm_exec_math.ret_flt_xmm0
    mov v1.d[0], v0.d[0]
    adrp x16, f64_abs_mask
    ldr q16, [x16, :lo12:f64_abs_mask]
    and v1.16b, v1.16b, v16.16b
    adrp x16, f64_2p52_vm
    ldr d16, [x16, :lo12:f64_2p52_vm]
    fcmp d1, d16
    b.ge vm_exec_math.ret_flt_xmm0
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt5
    mov x8, #0x8000000000000000
.Lt5:
    scvtf d1, x8
    fcmp d0, d1
    b.ge vm_exec_math.ret_int
    sub x8, x8, #1
    b vm_exec_math.ret_int

vm_exec_math.m_ceil:
    mov x0, x23
    mov x1, x24
    adrp x2, s_ceil
    add x2, x2, :lo12:s_ceil
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_math.m_round
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_INT
    cmp w14, #1
    b.ne vm_exec_math.mc_flt
    ldr x8, [x21, #8]    // mov rax, [r12 + PF_ARGS + VAL_DATA]
    b vm_exec_math.ret_int
vm_exec_math.mc_flt:
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt6
    mov x8, #0x8000000000000000
.Lt6:
    scvtf d1, x8
    fcmp d0, d1
    b.le vm_exec_math.ret_int
    add x8, x8, #1
    b vm_exec_math.ret_int

vm_exec_math.m_round:
    mov x0, x23
    mov x1, x24
    adrp x2, s_round
    add x2, x2, :lo12:s_round
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_math.m_abs
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_INT
    cmp w14, #1
    b.ne vm_exec_math.mr_flt
    ldr x8, [x21, #8]    // mov rax, [r12 + PF_ARGS + VAL_DATA]
    b vm_exec_math.ret_int
vm_exec_math.mr_flt:
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    adrp x16, f64_half
    ldr d16, [x16, :lo12:f64_half]
    fadd d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt7
    mov x8, #0x8000000000000000
.Lt7:
    scvtf d1, x8
    fcmp d0, d1
    b.ge vm_exec_math.ret_int
    sub x8, x8, #1
    b vm_exec_math.ret_int

vm_exec_math.m_abs:
    mov x0, x23
    mov x1, x24
    adrp x2, s_abs
    add x2, x2, :lo12:s_abs
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_math.m_imul
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq vm_exec_math.ma_flt
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp x8, #0
    b.pl vm_exec_math.ret_int
    neg x8, x8
    b vm_exec_math.ret_int
vm_exec_math.ma_flt:
    ldr d0, [x21, #8]    // movsd xmm0, [r12 + PF_ARGS + VAL_DATA]
    adrp x16, f64_abs_mask
    ldr q16, [x16, :lo12:f64_abs_mask]
    and v0.16b, v0.16b, v16.16b
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str d0, [x22, #8]    // movsd [r13 + VAL_DATA], xmm0
    b vm_exec_math.done

vm_exec_math.m_imul:
    mov x0, x23
    mov x1, x24
    adrp x2, s_imul
    add x2, x2, :lo12:s_imul
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_math.m_min
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_math.done
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    ldr x3, [x28], #8
    mul w8, w3, w8
    sxtw x8, w8
    b vm_exec_math.ret_int

vm_exec_math.m_min:
    mov x0, x23
    mov x1, x24
    adrp x2, s_min
    add x2, x2, :lo12:s_min
    mov w3, #3
    call str_eq
    cbnz w8, vm_exec_math.do_minmax
    mov x0, x23
    mov x1, x24
    adrp x2, s_max
    add x2, x2, :lo12:s_max
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_math.done
    mov w3, #1    // is_max = 1
    b vm_exec_math.mm_go
vm_exec_math.do_minmax:
    mov w3, #0    // is_max = 0
vm_exec_math.mm_go:
// Spec-compliant Math.min / Math.max: coerce EVERY arg left-to-right via ToNumber!
// ecx = is_max (0=min, 1=max)
    str w3, [x28, #16]    // save is_max
    // cmp qword [r12 + PF_ARGC], 0
    ldr x14, [x21, #448]
    cbnz x14, vm_exec_math.mm_nonempty
    cbnz w3, vm_exec_math.mm_0_max
    adrp x16, f64_inf_vm
    ldr x8, [x16, :lo12:f64_inf_vm]
    b vm_exec_math.mm_ret_f64_rax
vm_exec_math.mm_0_max:
    adrp x16, f64_ninf_vm
    ldr x8, [x16, :lo12:f64_ninf_vm]
vm_exec_math.mm_ret_f64_rax:
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_math.done
vm_exec_math.mm_nonempty:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call vm_val_to_num_f64
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_exec_math.done
    str d0, [x28]    // best
    mov w23, #0    // saw_nan = 0
    fcmp d0, d0
    b.vc vm_exec_math.mm_loop_init
    mov w23, #1
vm_exec_math.mm_loop_init:
    mov w24, #1
vm_exec_math.mmf_l:
    ldr x15, [x21, #448]    // cmp r15, [r12 + PF_ARGC]
    cmp x24, x15
    b.hs vm_exec_math.mmf_end
    mov x13, #24    // imul rax, r15, VAL_SIZE
    mul x8, x24, x13
    mov x0, x19
    add x1, x21, x8    // lea rsi, [r12 + PF_ARGS + rax]
    call vm_val_to_num_f64
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_exec_math.done
    fcmp d0, d0
    b.vc vm_exec_math.mmf_cmp
    mov w23, #1
    b vm_exec_math.mmf_next
vm_exec_math.mmf_cmp:
    cbnz w23, vm_exec_math.mmf_next
    ldr d1, [x28]
    ldr w14, [x28, #16]
    cbnz w14, vm_exec_math.mmf_max
    fcmp d0, d1
    b.ge vm_exec_math.mmf_next
    str d0, [x28]
    b vm_exec_math.mmf_next
vm_exec_math.mmf_max:
    fcmp d0, d1
    b.le vm_exec_math.mmf_next
    str d0, [x28]
vm_exec_math.mmf_next:
    add x24, x24, #1
    b vm_exec_math.mmf_l
vm_exec_math.mmf_end:
    cbz w23, vm_exec_math.mmf_ok
    adrp x16, f64_nan_vm
    ldr x8, [x16, :lo12:f64_nan_vm]
    b vm_exec_math.mm_ret_f64_rax
vm_exec_math.mmf_ok:
    ldr d0, [x28]
// Return JVT_INT if exact small integer (and not -0.0)
    fmov x8, d0
    mov x3, #0x8000000000000000
    cmp x8, x3
    b.eq vm_exec_math.ret_flt_xmm0
    mov v1.d[0], v0.d[0]
    adrp x16, f64_abs_mask
    ldr q16, [x16, :lo12:f64_abs_mask]
    and v1.16b, v1.16b, v16.16b
    adrp x16, f64_2p52_vm
    ldr d16, [x16, :lo12:f64_2p52_vm]
    fcmp d1, d16
    b.ge vm_exec_math.ret_flt_xmm0
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt8
    mov x8, #0x8000000000000000
.Lt8:
    scvtf d1, x8
    fcmp d0, d1
    b.vs vm_exec_math.ret_flt_xmm0
    b.vs .Lt9
    b.ne vm_exec_math.ret_flt_xmm0
.Lt9:
    b vm_exec_math.ret_int
vm_exec_math.ret_flt_xmm0:
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str d0, [x22, #8]    // movsd [r13 + VAL_DATA], xmm0
    b vm_exec_math.done

vm_exec_math.ret_int:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
vm_exec_math.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_val_to_num_f64(rdi=vm, rsi=val) -> xmm0 = ES ToNumber(val)
vm_val_to_num_f64:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #72    // [rsp..23]=fn_val, [rsp+24..47]=res_val, [rsp+48..71]=tmp
    mov x19, x0
    mov x21, x1
vm_val_to_num_f64.retry:
    ldr w8, [x21]    // mov eax, [r12 + VAL_TYPE]
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq vm_val_to_num_f64.f_flt
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq vm_val_to_num_f64.f_int
    cmp w8, #3    // cmp eax, JVT_BOOL
    b.eq vm_val_to_num_f64.f_int
    // cmp eax, JVT_NULL
    cbz w8, vm_val_to_num_f64.f_null
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq vm_val_to_num_f64.f_str
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq vm_val_to_num_f64.f_hobj
    adrp x16, f64_nan_vm
    ldr d0, [x16, :lo12:f64_nan_vm]
    b vm_val_to_num_f64.ret
vm_val_to_num_f64.f_flt:
    ldr d0, [x21, #8]    // movsd xmm0, [r12 + VAL_DATA]
    b vm_val_to_num_f64.ret
vm_val_to_num_f64.f_int:
    ldr x14, [x21, #8]    // cvtsi2sd xmm0, qword [r12 + VAL_DATA]
    scvtf d0, x14
    b vm_val_to_num_f64.ret
vm_val_to_num_f64.f_null:
    ldr x14, [x21, #8]    // cmp qword [r12 + VAL_DATA], 1
    cmp x14, #1
    b.eq vm_val_to_num_f64.f_zero
    adrp x16, f64_nan_vm    // undefined -> NaN
    ldr d0, [x16, :lo12:f64_nan_vm]
    b vm_val_to_num_f64.ret
vm_val_to_num_f64.f_zero:
    movi v0.2d, #0
    b vm_val_to_num_f64.ret
vm_val_to_num_f64.f_str:
// Empty / whitespace-only -> 0.0; parseable number -> float; else NaN
    ldr x0, [x21, #8]    // mov rdi, [r12 + VAL_DATA]
    ldr x1, [x21, #16]    // mov rsi, [r12 + VAL_LEN]
vm_val_to_num_f64.ws_s:
    cbz x1, vm_val_to_num_f64.f_zero
    ldrb w14, [x0]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq vm_val_to_num_f64.ws_n
    and w14, w8, #0xff
    cmp w14, #9
    b.eq vm_val_to_num_f64.ws_n
    and w14, w8, #0xff
    cmp w14, #10
    b.eq vm_val_to_num_f64.ws_n
    and w14, w8, #0xff
    cmp w14, #13
    b.eq vm_val_to_num_f64.ws_n
    b vm_val_to_num_f64.f_str_p
vm_val_to_num_f64.ws_n:
    add x0, x0, #1
    sub x1, x1, #1
    b vm_val_to_num_f64.ws_s
vm_val_to_num_f64.f_str_p:
// Quick check: must start with digit, '+', '-', '.'
    ldrb w14, [x0]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #45
    b.eq vm_val_to_num_f64.f_str_go
    and w14, w8, #0xff
    cmp w14, #43
    b.eq vm_val_to_num_f64.f_str_go
    and w14, w8, #0xff
    cmp w14, #46
    b.eq vm_val_to_num_f64.f_str_go
    and w14, w8, #0xff
    cmp w14, #48
    b.lo vm_val_to_num_f64.f_str_nan
    and w14, w8, #0xff
    cmp w14, #57
    b.hi vm_val_to_num_f64.f_str_nan
vm_val_to_num_f64.f_str_go:
    add x2, x28, #48
    call str_to_f64
    ldr d0, [x28, #48]
    b vm_val_to_num_f64.ret
vm_val_to_num_f64.f_str_nan:
    adrp x16, f64_nan_vm
    ldr d0, [x16, :lo12:f64_nan_vm]
    b vm_val_to_num_f64.ret
vm_val_to_num_f64.f_hobj:
// Unwrap __prim__ if boxed primitive
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_prim_key_vm
    add x2, x2, :lo12:s_prim_key_vm
    mov w3, #8
    add x4, x28, #24
    call vm_hobj_get_raw
    cbz w8, vm_val_to_num_f64.f_hobj_vo
    add x21, x28, #24
    b vm_val_to_num_f64.retry
vm_val_to_num_f64.f_hobj_vo:
// Try calling obj.valueOf()
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_valueOf_vm
    add x2, x2, :lo12:s_valueOf_vm
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_val_to_num_f64.f_hobj_ts
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_val_to_num_f64.f_hobj_ts
    mov x0, x19
    mov x1, x28
    mov x2, x21
    mov w3, #0
    mov w4, #0
    add x5, x28, #24
    call js_call_val
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_val_to_num_f64.f_zero
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq vm_val_to_num_f64.f_hobj_ts
    add x21, x28, #24
    b vm_val_to_num_f64.retry
vm_val_to_num_f64.f_hobj_ts:
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_val_to_num_f64.f_str_nan
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_val_to_num_f64.f_str_nan
    mov x0, x19
    mov x1, x28
    mov x2, x21
    mov w3, #0
    mov w4, #0
    add x5, x28, #24
    call js_call_val
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_val_to_num_f64.f_zero
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq vm_val_to_num_f64.f_str_nan
    add x21, x28, #24
    b vm_val_to_num_f64.retry
vm_val_to_num_f64.ret:
    add x28, x28, #72
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// String Method Dispatcher: vm_exec_str(rdi=vm, rsi=pf, rdx=out_val)
// Supports: slice, indexOf, split, toUpperCase, toLowerCase, trim, charCodeAt, charAt
// ============================================================================
vm_exec_str:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [rsp]=p1, [rsp+8]=l1, [rsp+16]=arr_id
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]

// Coerce non-string receiver (e.g. new String("hello") or Object(true)) via ToString!
    ldr w14, [x21, #384]    // cmp dword [r12 + PF_OBJ + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.eq vm_exec_str.str_recv_ok
    // cmp dword [r12 + PF_OBJ + VAL_TYPE], JVT_NULL
    ldr w14, [x21, #384]
    cbnz w14, vm_exec_str.str_recv_conv
    mov x0, x19
    mov w1, #43    // mov esi, OBJ_TYPEERROR_CTOR
    adrp x2, s_err_null_obj_vm
    add x2, x2, :lo12:s_err_null_obj_vm
    mov w3, #42
    call es_throw_err
    b vm_exec_str.done
vm_exec_str.str_recv_conv:
    mov x0, x19
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_exec_str.done
    mov w14, #2    // mov dword [r12 + PF_OBJ + VAL_TYPE], JVT_STR
    str w14, [x21, #384]
    ldr x8, [x28]
    str x8, [x21, #392]    // mov [r12 + PF_OBJ + VAL_DATA], rax
    ldr x8, [x28, #8]
    str x8, [x21, #400]    // mov [r12 + PF_OBJ + VAL_LEN], rax
vm_exec_str.str_recv_ok:

// s.slice(a, b)
    mov x0, x23
    mov x1, x24
    adrp x2, s_slice
    add x2, x2, :lo12:s_slice
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_str.st_indexof
    ldr x4, [x21, #400]    // mov r8, [r12 + PF_OBJ + VAL_LEN]  ; slen
    mov w5, #0    // start = 0
    mov x9, x4    // end = slen
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_str.sl_do
    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbnz w14, vm_exec_str.sl_a_eval
    // cmp qword [r12 + PF_ARGS + VAL_DATA], 0
    ldr x14, [x21, #8]
    cbz x14, vm_exec_str.sl_chk_b
vm_exec_str.sl_a_eval:
    stp x9, x4, [x28, #-16]!
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call vm_val_to_num_f64
    ldp x9, x4, [x28], #16
    mov w8, #0
    fcmp d0, d0
    b.vs vm_exec_str.sl_a_set
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt10
    mov x8, #0x8000000000000000
.Lt10:
vm_exec_str.sl_a_set:
    mov x5, x8
    cmp x5, #0
    b.pl vm_exec_str.sl_a_pos
    adds x5, x5, x4
    b.pl vm_exec_str.sl_a_pos
    mov w5, #0
vm_exec_str.sl_a_pos:
    cmp x5, x4
    csel x5, x4, x5, hi
vm_exec_str.sl_chk_b:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_str.sl_do
    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_NULL
    ldr w14, [x21, #24]
    cbnz w14, vm_exec_str.sl_b_eval
    // cmp qword [r12 + PF_ARGS + VAL_SIZE + VAL_DATA], 0
    ldr x14, [x21, #32]
    cbz x14, vm_exec_str.sl_do
vm_exec_str.sl_b_eval:
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    call vm_val_to_num_f64
    ldp x5, x4, [x28], #16
    mov w8, #0
    fcmp d0, d0
    b.vs vm_exec_str.sl_b_set
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt11
    mov x8, #0x8000000000000000
.Lt11:
vm_exec_str.sl_b_set:
    mov x9, x8
    cmp x9, #0
    b.pl vm_exec_str.sl_b_pos
    adds x9, x9, x4
    b.pl vm_exec_str.sl_b_pos
    mov w9, #0
vm_exec_str.sl_b_pos:
    cmp x9, x4
    csel x9, x4, x9, hi
vm_exec_str.sl_do:
    mov x2, x9
    subs x2, x2, x5
    b.pl vm_exec_str.sl_len_ok
    mov w2, #0
vm_exec_str.sl_len_ok:
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add x1, x1, x5
    str x2, [x28, #-8]!
    mov x0, x19
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b vm_exec_str.done

vm_exec_str.st_indexof:
    mov x0, x23
    mov x1, x24
    adrp x2, s_indexOf
    add x2, x2, :lo12:s_indexOf
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_str.st_split
    mov x8, #-1
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_str.io_ret
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov w4, #0    // from = 0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_str.io_go
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    call vm_val_to_num_f64
    mov w8, #0
    fcmp d0, d0
    b.vs vm_exec_str.io_go
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt12
    mov x8, #0x8000000000000000
.Lt12:
    cmp x8, #0
    b.mi vm_exec_str.io_go
    mov x4, x8
vm_exec_str.io_go:
    ldr x1, [x21, #400]    // mov rsi, [r12 + PF_OBJ + VAL_LEN]
    cmp x4, x1
    b.hi vm_exec_str.io_neg
    ldr x0, [x21, #392]    // mov rdi, [r12 + PF_OBJ + VAL_DATA]
    add x0, x0, x4
    sub x1, x1, x4
    ldr x2, [x28]
    ldr x3, [x28, #8]
    str x4, [x28, #-8]!
    call str_find_substr
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi vm_exec_str.io_ret
    add x8, x8, x4
    b vm_exec_str.io_ret
vm_exec_str.io_neg:
    mov x8, #-1
vm_exec_str.io_ret:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_str.done

vm_exec_str.st_split:
    mov x0, x23
    mov x1, x24
    adrp x2, s_split
    add x2, x2, :lo12:s_split
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_str.st_upper
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_str.done
    str w8, [x28, #16]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_str.sp_whole
// Check RegExp separator (e.g. new RegExp -> empty pattern splits chars!)
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_str.sp_str_sep
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_exec_str.sp_str_sep
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_REGEXP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x400
    b.eq vm_exec_str.sp_str_sep
    ldr x4, [x21, #392]    // mov r8, [r12 + PF_OBJ + VAL_DATA]
    ldr x5, [x21, #400]    // mov r9, [r12 + PF_OBJ + VAL_LEN]
    add x16, x19, x3    // mov rax, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x8, [x16, #8]
    add x16, x19, x3    // mov rdx, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr x2, [x16, #16]
    str x8, [x28]
    str x2, [x28, #8]
    cbz x2, vm_exec_str.sp_chars
// Also treat "(?:)" as empty regex pattern
    cmp x2, #4
    b.ne vm_exec_str.sp_loop
    ldr w14, [x8]    // "(?:)"
    movz w13, #0x3f28
    movk w13, #0x293a, lsl #16
    cmp w14, w13
    b.eq vm_exec_str.sp_chars
    b vm_exec_str.sp_loop
vm_exec_str.sp_str_sep:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28    // sep_ptr
    add x3, x28, #8    // sep_len
    call val_to_str
    ldr x4, [x21, #392]    // mov r8, [r12 + PF_OBJ + VAL_DATA]  ; cur_ptr
    ldr x5, [x21, #400]    // mov r9, [r12 + PF_OBJ + VAL_LEN]  ; rem_len
    ldr x14, [x28, #8]
    cbz x14, vm_exec_str.sp_chars

vm_exec_str.sp_loop:
    mov x0, x4
    mov x1, x5
    ldr x2, [x28]
    ldr x3, [x28, #8]
    stp x5, x4, [x28, #-16]!
    call str_find_substr
    ldp x5, x4, [x28], #16
    cmp x8, #0
    b.mi vm_exec_str.sp_tail
// Push slice [r8 .. r8+rax]
    stp x4, x8, [x28, #-16]!
    str x5, [x28, #-8]!
    mov x0, x19
    mov x1, x4
    mov x2, x8
    call vm_arena_strdup
    ldr x3, [x28, #16]    // slice len
    sub x28, x28, #32
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x3, [x28, #16]    // mov [rsp + VAL_LEN], rcx
    mov x0, x19
    ldr w1, [x28, #72]    // arr_id
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    ldp x5, x4, [x28], #16
    ldr x8, [x28], #8
    ldr x15, [x28, #8]    // advance past sep
    add x8, x8, x15
    add x4, x4, x8
    sub x5, x5, x8
    b vm_exec_str.sp_loop

vm_exec_str.sp_tail:
    mov x0, x19
    mov x1, x4
    mov x2, x5
    str x5, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    sub x28, x28, #32
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x3, [x28, #16]    // mov [rsp + VAL_LEN], rcx
    mov x0, x19
    ldr w1, [x28, #48]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    b vm_exec_str.done

vm_exec_str.sp_chars:
    mov w9, #0
vm_exec_str.spc_l:
    cmp x9, x5
    b.hs vm_exec_str.done
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x0, x19
    add x1, x4, x9
    mov w2, #1
    call vm_arena_strdup
    sub x28, x28, #32
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #1    // mov qword [rsp + VAL_LEN], 1
    str x14, [x28, #16]
    mov x0, x19
    ldr w1, [x28, #72]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    b vm_exec_str.spc_l

vm_exec_str.sp_whole:
    mov x0, x19
    ldr w1, [x28, #16]
    add x2, x21, #384    // lea rdx, [r12 + PF_OBJ]
    call vm_harr_push
    b vm_exec_str.done

vm_exec_str.st_upper:
    mov x0, x23
    mov x1, x24
    adrp x2, s_toUpperCase
    add x2, x2, :lo12:s_toUpperCase
    mov w3, #11
    call str_eq
    cbz w8, vm_exec_str.st_lower
    mov x0, x19
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    ldr x2, [x21, #400]    // mov rdx, [r12 + PF_OBJ + VAL_LEN]
    call vm_arena_strdup
    cbz x8, vm_exec_str.done
    ldr x3, [x21, #400]    // mov rcx, [r12 + PF_OBJ + VAL_LEN]
    mov w2, #0
vm_exec_str.up_l:
    cmp x2, x3
    b.hs vm_exec_str.up_d
    ldrb w14, [x8, x2]
    bfi x4, x14, #0, #8
    and w14, w4, #0xff
    cmp w14, #97
    b.lo vm_exec_str.up_n
    and w14, w4, #0xff
    cmp w14, #122
    b.hi vm_exec_str.up_n
    sub w14, w4, #32
    bfi x4, x14, #0, #8
    strb w4, [x8, x2]
vm_exec_str.up_n:
    add x2, x2, #1
    b vm_exec_str.up_l
vm_exec_str.up_d:
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b vm_exec_str.done

vm_exec_str.st_lower:
    mov x0, x23
    mov x1, x24
    adrp x2, s_toLowerCase
    add x2, x2, :lo12:s_toLowerCase
    mov w3, #11
    call str_eq
    cbz w8, vm_exec_str.st_trim
    mov x0, x19
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    ldr x2, [x21, #400]    // mov rdx, [r12 + PF_OBJ + VAL_LEN]
    call vm_arena_strdup
    cbz x8, vm_exec_str.done
    ldr x3, [x21, #400]    // mov rcx, [r12 + PF_OBJ + VAL_LEN]
    mov w2, #0
vm_exec_str.lo_l:
    cmp x2, x3
    b.hs vm_exec_str.lo_d
    ldrb w14, [x8, x2]
    bfi x4, x14, #0, #8
    and w14, w4, #0xff
    cmp w14, #65
    b.lo vm_exec_str.lo_n
    and w14, w4, #0xff
    cmp w14, #90
    b.hi vm_exec_str.lo_n
    add w14, w4, #32
    bfi x4, x14, #0, #8
    strb w4, [x8, x2]
vm_exec_str.lo_n:
    add x2, x2, #1
    b vm_exec_str.lo_l
vm_exec_str.lo_d:
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b vm_exec_str.done

vm_exec_str.st_trim:
    mov x0, x23
    mov x1, x24
    adrp x2, s_trim
    add x2, x2, :lo12:s_trim
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_str.st_cca
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    ldr x2, [x21, #400]    // mov rdx, [r12 + PF_OBJ + VAL_LEN]
vm_exec_str.tr_l:
    cbz x2, vm_exec_str.tr_d
    ldrb w14, [x1]
    cmp w14, #32
    b.hi vm_exec_str.tr_r
    add x1, x1, #1
    sub x2, x2, #1
    b vm_exec_str.tr_l
vm_exec_str.tr_r:
    cbz x2, vm_exec_str.tr_d
    add x16, x1, x2
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi vm_exec_str.tr_d
    sub x2, x2, #1
    b vm_exec_str.tr_r
vm_exec_str.tr_d:
    str x2, [x28, #-8]!
    mov x0, x19
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b vm_exec_str.done

vm_exec_str.st_cca:
    mov x0, x23
    mov x1, x24
    adrp x2, s_charCodeAt
    add x2, x2, :lo12:s_charCodeAt
    mov w3, #10
    call str_eq
    cbz w8, vm_exec_str.st_ca
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_str.cca_idx
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
vm_exec_str.cca_idx:
    ldr x15, [x21, #400]    // cmp rax, [r12 + PF_OBJ + VAL_LEN]
    cmp x8, x15
    b.hs vm_exec_str.cca_0
    ldr x3, [x21, #392]    // mov rcx, [r12 + PF_OBJ + VAL_DATA]
    ldrb w8, [x3, x8]
    b vm_exec_str.cca_ret
vm_exec_str.cca_0:
    mov w8, #0
vm_exec_str.cca_ret:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_str.done

vm_exec_str.st_ca:
    mov x0, x23
    mov x1, x24
    adrp x2, s_charAt
    add x2, x2, :lo12:s_charAt
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_str.st_match
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_str.ca_idx
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
vm_exec_str.ca_idx:
    ldr x15, [x21, #400]    // cmp rax, [r12 + PF_OBJ + VAL_LEN]
    cmp x8, x15
    b.hs vm_exec_str.done
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add x1, x1, x8
    mov w2, #1
    mov x0, x19
    call vm_arena_strdup
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    mov x14, #1    // mov qword [r13 + VAL_LEN], 1
    str x14, [x22, #16]
    b vm_exec_str.done

vm_exec_str.st_match:
    mov x0, x23
    mov x1, x24
    adrp x2, s_match
    add x2, x2, :lo12:s_match
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_str.st_replace
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_str_match
    b vm_exec_str.done

vm_exec_str.st_replace:
    mov x0, x23
    mov x1, x24
    adrp x2, s_replace
    add x2, x2, :lo12:s_replace
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_str.st_ext
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_str_replace
    b vm_exec_str.done
vm_exec_str.st_ext:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call es_exec_str_ext

vm_exec_str.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Array Method Dispatcher: vm_exec_arr(rdi=vm, rsi=pf, rdx=out_val)
// Supports: push, pop, join, slice, indexOf
// ============================================================================
vm_exec_arr:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #16
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]

// arr.push(...)
    mov x0, x23
    mov x1, x24
    adrp x2, s_push
    add x2, x2, :lo12:s_push
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_arr.a_pop
    mov w23, #0
vm_exec_arr.ap_l:
    ldr x15, [x21, #448]    // cmp r14, [r12 + PF_ARGC]
    cmp x23, x15
    b.hs vm_exec_arr.ap_d
    mov x13, #24    // imul rax, r14, VAL_SIZE
    mul x8, x23, x13
    add x2, x21, x8    // lea rdx, [r12 + PF_ARGS + rax]
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    call vm_harr_push
    add x23, x23, #1
    b vm_exec_arr.ap_l
vm_exec_arr.ap_d:
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w8, [x16, #3328]
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_arr.done

vm_exec_arr.a_pop:
    mov x0, x23
    mov x1, x24
    adrp x2, s_pop
    add x2, x2, :lo12:s_pop
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_arr.a_join
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    mov x2, x22
    call vm_harr_pop
    b vm_exec_arr.done

vm_exec_arr.a_join:
    mov x0, x23
    mov x1, x24
    adrp x2, s_join
    add x2, x2, :lo12:s_join
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_arr.a_slice
    adrp x2, s_comma
    add x2, x2, :lo12:s_comma
    mov w3, #1
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_arr.aj_go
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x2, [x28]
    ldr x3, [x28, #8]
vm_exec_arr.aj_go:
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    mov x4, x28
    add x5, x28, #8
    call vm_harr_join
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    ldr x8, [x28]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x28, #8]
    str x8, [x22, #16]    // mov [r13 + VAL_LEN], rax
    b vm_exec_arr.done

vm_exec_arr.a_slice:
    mov x0, x23
    mov x1, x24
    adrp x2, s_slice
    add x2, x2, :lo12:s_slice
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_arr.a_map
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs vm_exec_arr.done
    lsl x8, x8, #5
    add x16, x19, x8    // mov r8d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    mov w5, #0
    mov x9, x4
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_arr.asl_do
    stp x9, x4, [x28, #-16]!
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    ldp x9, x4, [x28], #16
    mov x5, x8
    cmp x5, #0
    b.pl vm_exec_arr.asl_a
    adds x5, x5, x4
    b.pl vm_exec_arr.asl_a
    mov w5, #0
vm_exec_arr.asl_a:
    cmp x5, x4
    csel x5, x4, x5, hi
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_arr.asl_do
    stp x5, x4, [x28, #-16]!
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    ldp x5, x4, [x28], #16
    mov x9, x8
    cmp x9, #0
    b.pl vm_exec_arr.asl_b
    adds x9, x9, x4
    b.pl vm_exec_arr.asl_b
    mov w9, #0
vm_exec_arr.asl_b:
    cmp x9, x4
    csel x9, x4, x9, hi
vm_exec_arr.asl_do:
    stp x9, x5, [x28, #-16]!
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    ldp x9, x5, [x28], #16
    cmp w8, #0
    b.mi vm_exec_arr.done
    mov w23, w8
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
vm_exec_arr.asl_l:
    cmp x5, x9
    b.hs vm_exec_arr.done
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov rdx, [rbx + VM_ARRS_OFF + rax + HARR_DATA]
    add x16, x16, #3686400
    ldr x2, [x16, #3336]
    mov x13, #24    // imul rcx, r9, VAL_SIZE
    mul x3, x5, x13
    add x2, x2, x3
    stp x9, x5, [x28, #-16]!
    mov x0, x19
    mov w1, w23
    call vm_harr_push
    ldp x9, x5, [x28], #16
    add x5, x5, #1
    b vm_exec_arr.asl_l

vm_exec_arr.a_map:
    mov x0, x23
    mov x1, x24
    adrp x2, s_map
    add x2, x2, :lo12:s_map
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_arr.a_filter
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w3, #0    // mode 0 = map
    call vm_arr_hof
    b vm_exec_arr.done

vm_exec_arr.a_filter:
    mov x0, x23
    mov x1, x24
    adrp x2, s_filter
    add x2, x2, :lo12:s_filter
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_arr.a_foreach
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w3, #1    // mode 1 = filter
    call vm_arr_hof
    b vm_exec_arr.done

vm_exec_arr.a_foreach:
    mov x0, x23
    mov x1, x24
    adrp x2, s_forEach
    add x2, x2, :lo12:s_forEach
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_arr.a_ext
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w3, #2    // mode 2 = forEach
    call vm_arr_hof
    b vm_exec_arr.done
vm_exec_arr.a_ext:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call es_exec_arr_ext

vm_exec_arr.done:
    add x28, x28, #16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// classList Method Dispatcher: vm_exec_classlist(rdi=vm, rsi=pf, rdx=out_val)
// Supports: contains(cls), add(cls), remove(cls), toggle(cls)
// ============================================================================
vm_exec_classlist:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..1023]=new_class_buf, [rsp+1024]=cls_p, [rsp+1032]=cls_l, [rsp+1040]=old_p, [rsp+1048]=old_l, [rsp+1056]=op
    sub x28, x28, #1072
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_classlist.done

// Identify op: 0=contains, 1=add, 2=remove, 3=toggle
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_contains
    add x2, x2, :lo12:s_contains
    mov w3, #8
    call str_eq
    cbz w8, vm_exec_classlist.chk_add
    str wzr, [x28, #1056]
    b vm_exec_classlist.got_op
vm_exec_classlist.chk_add:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_add
    add x2, x2, :lo12:s_add
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_classlist.chk_rem
    mov w14, #1
    str w14, [x28, #1056]
    b vm_exec_classlist.got_op
vm_exec_classlist.chk_rem:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_remove
    add x2, x2, :lo12:s_remove
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_classlist.chk_tog
    mov w14, #2
    str w14, [x28, #1056]
    b vm_exec_classlist.got_op
vm_exec_classlist.chk_tog:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_toggle
    add x2, x2, :lo12:s_toggle
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_classlist.done
    mov w14, #3
    str w14, [x28, #1056]

vm_exec_classlist.got_op:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #1024
    add x3, x28, #1032
    call val_to_str
    ldr x14, [x28, #1032]
    cbz x14, vm_exec_classlist.done

    str xzr, [x28, #1040]
    str xzr, [x28, #1048]
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr w1, [x21, #388]    // mov esi, [r12 + PF_OBJ + VAL_EXTRA]
    adrp x2, s_class
    add x2, x2, :lo12:s_class
    mov w3, #5
    add x4, x28, #1040
    add x5, x28, #1048
    call dom_get_attr

// Scan space-delimited tokens in old class string:
// Build filtered output (without target cls) into [rsp..1023], track r14d=found, r15=out_len
    mov w23, #0    // found = 0
    mov w24, #0    // out_len = 0
    ldr x4, [x28, #1040]
    ldr x5, [x28, #1048]
    mov w9, #0    // pos = 0
vm_exec_classlist.scan:
    cmp x9, x5
    b.hs vm_exec_classlist.scan_done
    ldrb w14, [x4, x9]
    cmp w14, #32
    b.hi vm_exec_classlist.tok_s
    add x9, x9, #1
    b vm_exec_classlist.scan
vm_exec_classlist.tok_s:
    mov x10, x9
vm_exec_classlist.tok_e:
    cmp x9, x5
    b.hs vm_exec_classlist.tok_chk
    ldrb w14, [x4, x9]
    cmp w14, #32
    b.ls vm_exec_classlist.tok_chk
    add x9, x9, #1
    b vm_exec_classlist.tok_e
vm_exec_classlist.tok_chk:
    mov x3, x9
    sub x3, x3, x10    // tok_len
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    str x3, [x28, #-8]!
    add x0, x4, x10
    mov x1, x3
    ldr x2, [x28, #1064]
    ldr x3, [x28, #1072]
    call str_eq
    ldp x3, x10, [x28], #16
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbz w8, vm_exec_classlist.keep_tok
    mov w23, #1
    b vm_exec_classlist.scan
vm_exec_classlist.keep_tok:
    add x8, x24, x3
    add x8, x8, #2
    cmp x8, #1020
    b.hi vm_exec_classlist.scan
    cbz x24, vm_exec_classlist.kt_cp
    mov w14, #32
    strb w14, [x28, x24]
    add x24, x24, #1
vm_exec_classlist.kt_cp:
    stp x5, x4, [x28, #-16]!
    stp x3, x9, [x28, #-16]!
    add x0, x28, x24
    add x0, x0, #32
    add x1, x4, x10
    mov x2, x3
    call mem_copy
    ldp x3, x9, [x28], #16
    ldp x5, x4, [x28], #16
    add x24, x24, x3
    b vm_exec_classlist.scan

vm_exec_classlist.scan_done:
    ldr w8, [x28, #1056]
    cbnz w8, vm_exec_classlist.not_contains
// contains -> bool(r14d)
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b vm_exec_classlist.done

vm_exec_classlist.not_contains:
    cmp w8, #1
    b.eq vm_exec_classlist.do_add
    cmp w8, #2
    b.eq vm_exec_classlist.do_remove
// toggle: if found -> remove & return false; else add & return true
    cbnz w23, vm_exec_classlist.tog_rem
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    mov x14, #1    // mov qword [r13 + VAL_DATA], 1
    str x14, [x22, #8]
    b vm_exec_classlist.append_cls
vm_exec_classlist.tog_rem:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str xzr, [x22, #8]    // mov qword [r13 + VAL_DATA], 0
    b vm_exec_classlist.commit

vm_exec_classlist.do_add:
    cbnz w23, vm_exec_classlist.done    // already present
vm_exec_classlist.append_cls:
    ldr x2, [x28, #1032]
    add x8, x24, x2
    add x8, x8, #2
    cmp x8, #1020
    b.hi vm_exec_classlist.done
    cbz x24, vm_exec_classlist.ac_cp
    mov w14, #32
    strb w14, [x28, x24]
    add x24, x24, #1
vm_exec_classlist.ac_cp:
    add x0, x28, x24
    ldr x1, [x28, #1024]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x24, x24, x2
    b vm_exec_classlist.commit

vm_exec_classlist.do_remove:
    cbz w23, vm_exec_classlist.done

vm_exec_classlist.commit:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr w1, [x21, #388]    // mov esi, [r12 + PF_OBJ + VAL_EXTRA]
    adrp x2, s_class
    add x2, x2, :lo12:s_class
    mov w3, #5
    mov x4, x28
    mov x5, x24
    call dom_set_attr
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]

vm_exec_classlist.done:
    add x28, x28, #1072
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Canvas 2D Method Dispatcher: vm_exec_ctx2d(rdi=vm, rsi=pf, rdx=out_val)
// Supports: fillRect, clearRect, fillText, createImageData, putImageData, putMemoryImage
// ============================================================================
vm_exec_ctx2d:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..71]=3 JsVals (w,h,data), [rsp+72..119]=6 int args
    sub x28, x28, #128
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]

// fillRect(x, y, w, h)
    mov x0, x23
    mov x1, x24
    adrp x2, s_fillRect
    add x2, x2, :lo12:s_fillRect
    mov w3, #8
    call str_eq
    cbz w8, vm_exec_ctx2d.c_clear
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 4
    cmp x14, #4
    b.lo vm_exec_ctx2d.done
    call vm_exec_ctx2d.load_4_ints
    ldr w0, [x21, #392]    // mov edi, [r12 + PF_OBJ + VAL_DATA]
    ldr x1, [x28, #72]
    ldr x2, [x28, #80]
    ldr x3, [x28, #88]
    ldr x4, [x28, #96]
    call canvas_fill_rect
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b vm_exec_ctx2d.done

vm_exec_ctx2d.c_clear:
    mov x0, x23
    mov x1, x24
    adrp x2, s_clearRect
    add x2, x2, :lo12:s_clearRect
    mov w3, #9
    call str_eq
    cbz w8, vm_exec_ctx2d.c_text
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 4
    cmp x14, #4
    b.lo vm_exec_ctx2d.done
    call vm_exec_ctx2d.load_4_ints
    ldr w0, [x21, #392]    // mov edi, [r12 + PF_OBJ + VAL_DATA]
    ldr x1, [x28, #72]
    ldr x2, [x28, #80]
    ldr x3, [x28, #88]
    ldr x4, [x28, #96]
    call canvas_clear_rect
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b vm_exec_ctx2d.done

vm_exec_ctx2d.c_text:
    mov x0, x23
    mov x1, x24
    adrp x2, s_fillText
    add x2, x2, :lo12:s_fillText
    mov w3, #8
    call str_eq
    cbz w8, vm_exec_ctx2d.c_create_img
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo vm_exec_ctx2d.done
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #72
    add x3, x28, #80
    call val_to_str
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    str x8, [x28, #88]
    add x0, x21, #48    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    str x8, [x28, #96]
    ldr w0, [x21, #392]    // mov edi, [r12 + PF_OBJ + VAL_DATA]
    ldr x1, [x28, #72]
    ldr x2, [x28, #80]
    ldr x3, [x28, #88]
    ldr x4, [x28, #96]
    call canvas_fill_text
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b vm_exec_ctx2d.done

vm_exec_ctx2d.c_create_img:
    mov x0, x23
    mov x1, x24
    adrp x2, s_createImageData
    add x2, x2, :lo12:s_createImageData
    mov w3, #15
    call str_eq
    cbz w8, vm_exec_ctx2d.c_put_img
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_ctx2d.done
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    str x8, [x28, #72]    // w
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    str x8, [x28, #80]    // h
    ldr x4, [x28, #72]
    ldr x5, [x28, #80]
    cmp x4, #1
    b.lt vm_exec_ctx2d.done
    cmp x5, #1
    b.lt vm_exec_ctx2d.done
    cmp x4, #4096
    b.hi vm_exec_ctx2d.done
    cmp x5, #4096
    b.hi vm_exec_ctx2d.done
    mul x4, x5, x4
    lsl x4, x4, #2    // byte_len = w * h * 4
    str x4, [x28, #88]
    cmp x4, #16384
    b.hi vm_exec_ctx2d.ci_mmap
    mov x0, x19
    mov x1, x4
    call vm_arena_alloc
    cbz x8, vm_exec_ctx2d.done
    str x8, [x28, #-8]!
    mov x0, x8
    ldr x1, [x28, #96]
    call mem_zero
    ldr x8, [x28], #8
    b vm_exec_ctx2d.ci_obj
vm_exec_ctx2d.ci_mmap:
    mov x0, x19
    mov x1, x4
    call vm_mmap_alloc
    cbz x8, vm_exec_ctx2d.done
vm_exec_ctx2d.ci_obj:
    str x8, [x28, #96]    // data_ptr
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_ctx2d.done
    mov w23, w8
// width
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    ldr x8, [x28, #72]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w23
    adrp x2, s_width
    add x2, x2, :lo12:s_width
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
// height
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    ldr x8, [x28, #80]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w23
    adrp x2, s_height
    add x2, x2, :lo12:s_height
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
// data
    mov w14, #10    // mov dword [rsp + VAL_TYPE], JVT_BYTES
    str w14, [x28]
    ldr x8, [x28, #96]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #88]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x0, x19
    mov w1, w23
    adrp x2, s_data
    add x2, x2, :lo12:s_data
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b vm_exec_ctx2d.done

vm_exec_ctx2d.c_put_img:
    mov x0, x23
    mov x1, x24
    adrp x2, s_putImageData
    add x2, x2, :lo12:s_putImageData
    mov w3, #12
    call str_eq
    cbz w8, vm_exec_ctx2d.c_put_mem
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo vm_exec_ctx2d.done
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_ctx2d.done
    ldr w23, [x21, #8]    // mov r14d, [r12 + PF_ARGS + VAL_DATA]
// Fetch width, height, data
    mov x0, x19
    mov w1, w23
    adrp x2, s_width
    add x2, x2, :lo12:s_width
    mov w3, #5
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_exec_ctx2d.done
    mov x0, x19
    mov w1, w23
    adrp x2, s_height
    add x2, x2, :lo12:s_height
    mov w3, #6
    add x4, x28, #24
    call vm_hobj_get
    cbz w8, vm_exec_ctx2d.done
    mov x0, x19
    mov w1, w23
    adrp x2, s_data
    add x2, x2, :lo12:s_data
    mov w3, #4
    add x4, x28, #48
    call vm_hobj_get
    cbz w8, vm_exec_ctx2d.done
    ldr w14, [x28, #48]    // cmp dword [rsp + 48 + VAL_TYPE], JVT_BYTES
    cmp w14, #10
    b.ne vm_exec_ctx2d.done
    mov x0, x28
    call val_to_int
    str x8, [x28, #72]    // w
    add x0, x28, #24
    call val_to_int
    str x8, [x28, #80]    // h
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    str x8, [x28, #88]    // dx
    add x0, x21, #48    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    str x8, [x28, #96]    // dy
// Bounds check: w * h * 4 <= data.len
    ldr x8, [x28, #72]
    cmp x8, #1
    b.lt vm_exec_ctx2d.done
    ldr x3, [x28, #80]
    cmp x3, #1
    b.lt vm_exec_ctx2d.done
    mul x8, x3, x8
    lsl x8, x8, #2
    ldr x15, [x28, #64]    // cmp rax, [rsp + 48 + VAL_LEN]
    cmp x8, x15
    b.hi vm_exec_ctx2d.done
    ldr w0, [x21, #392]    // mov edi, [r12 + PF_OBJ + VAL_DATA]
    ldr x1, [x28, #56]    // mov rsi, [rsp + 48 + VAL_DATA]
    ldr x2, [x28, #72]
    ldr x3, [x28, #80]
    ldr x4, [x28, #88]
    ldr x5, [x28, #96]
    call canvas_put_rgba
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b vm_exec_ctx2d.done

vm_exec_ctx2d.c_put_mem:
    mov x0, x23
    mov x1, x24
    adrp x2, s_putMemoryImage
    add x2, x2, :lo12:s_putMemoryImage
    mov w3, #14
    call str_eq
    cbz w8, vm_exec_ctx2d.done
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 6
    cmp x14, #6
    b.lo vm_exec_ctx2d.done
// arg0: JVT_WASM (or HOBJ with exports)
    mov w23, #0
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_WASM
    cmp w14, #12
    b.ne vm_exec_ctx2d.pm_hobj
    ldr x23, [x21, #8]    // mov r14, [r12 + PF_ARGS + VAL_DATA]
    b vm_exec_ctx2d.pm_have
vm_exec_ctx2d.pm_hobj:
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_ctx2d.done
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    adrp x2, s_exports
    add x2, x2, :lo12:s_exports
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_exec_ctx2d.done
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_WASM
    cmp w14, #12
    b.ne vm_exec_ctx2d.done
    ldr x23, [x28, #8]    // mov r14, [rsp + VAL_DATA]
vm_exec_ctx2d.pm_have:
    cbz x23, vm_exec_ctx2d.done
// Args 1..5 -> off, w, h, dx, dy
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    str x8, [x28, #72]    // off
    add x0, x21, #48    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    str x8, [x28, #80]    // w
    add x0, x21, #72    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_to_int
    str x8, [x28, #88]    // h
    add x0, x21, #96    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 4]
    call val_to_int
    str x8, [x28, #96]    // dx
    add x0, x21, #120    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 5]
    call val_to_int
    str x8, [x28, #104]    // dy

    mov x0, x23
    add x1, x28, #112    // out_mem_len
    call wasm_get_memory
    cbz x8, vm_exec_ctx2d.done
    mov x24, x8    // mem_ptr
    ldr x4, [x28, #72]    // off
    cmp x4, #0
    b.mi vm_exec_ctx2d.done
    ldr x5, [x28, #80]    // w
    ldr x9, [x28, #88]    // h
    cmp x5, #1
    b.lt vm_exec_ctx2d.done
    cmp x9, #1
    b.lt vm_exec_ctx2d.done
    mul x5, x9, x5
    lsl x5, x5, #2
    add x5, x5, x4
    ldr x15, [x28, #112]
    cmp x5, x15
    b.hi vm_exec_ctx2d.done
    ldr w0, [x21, #392]    // mov edi, [r12 + PF_OBJ + VAL_DATA]
    add x1, x24, x4
    ldr x2, [x28, #80]
    ldr x3, [x28, #88]
    ldr x4, [x28, #96]
    ldr x5, [x28, #104]
    call canvas_put_rgba
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b vm_exec_ctx2d.done

vm_exec_ctx2d.load_4_ints:
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    str x8, [x28, #80]
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    str x8, [x28, #88]
    add x0, x21, #48    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    str x8, [x28, #96]
    add x0, x21, #72    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_to_int
    str x8, [x28, #104]
    return

vm_exec_ctx2d.done:
    add x28, x28, #128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// WebAssembly Export Call & memorySlice: vm_exec_wasm(rdi=vm, rsi=pf, rdx=out_val)
// ============================================================================
vm_exec_wasm:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
// [rsp..63]=args_i64[8], [rsp+64]=ret_i64, [rsp+72]=mem_len
    sub x28, x28, #80
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #392]    // mov r14, [r12 + PF_OBJ + VAL_DATA]  ; WasmInstance*
    cbz x23, vm_exec_wasm.done

// Check memorySlice(off, len)
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_memorySlice
    add x2, x2, :lo12:s_memorySlice
    mov w3, #11
    call str_eq
    cbz w8, vm_exec_wasm.call_export
    mov x0, x23
    add x1, x28, #72
    call wasm_get_memory
    cbz x8, vm_exec_wasm.done
    mov x4, x8    // mem_ptr
    mov w5, #0    // off = 0
    ldr x9, [x28, #72]    // mem_len
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_wasm.ms_ok
    stp x9, x4, [x28, #-16]!
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    ldp x9, x4, [x28], #16
    mov x5, x8
    cmp x5, #0
    b.pl vm_exec_wasm.ms_off_ok
    mov w5, #0
vm_exec_wasm.ms_off_ok:
    cmp x5, x9
    csel x5, x9, x5, hi
    sub x9, x9, x5    // remaining
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_wasm.ms_ok
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cmp x8, #0
    b.pl vm_exec_wasm.ms_l_pos
    mov w8, #0
vm_exec_wasm.ms_l_pos:
    cmp x8, x9
    csel x9, x8, x9, lo
vm_exec_wasm.ms_ok:
    mov w14, #10    // mov dword [r13 + VAL_TYPE], JVT_BYTES
    str w14, [x22]
    add x8, x4, x5
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x9, [x22, #16]    // mov [r13 + VAL_LEN], r10
    b vm_exec_wasm.done

vm_exec_wasm.call_export:
    mov w3, #0
vm_exec_wasm.marshal:
    ldr x15, [x21, #448]    // cmp rcx, [r12 + PF_ARGC]
    cmp x3, x15
    b.hs vm_exec_wasm.invoke
    cmp w3, #8
    b.hs vm_exec_wasm.invoke
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    add x0, x21, x8    // lea rdi, [r12 + PF_ARGS + rax]
    call val_to_int
    ldr x3, [x28], #8
    str x8, [x28, x3, lsl #3]
    add w3, w3, #1
    b vm_exec_wasm.marshal

vm_exec_wasm.invoke:
    str xzr, [x28, #64]
    mov x0, x23
    ldr x1, [x21, #432]    // mov rsi, [r12 + PF_MPTR]
    ldr x2, [x21, #440]    // mov rdx, [r12 + PF_MLEN]
    mov x3, x28
    ldr x4, [x21, #448]    // mov r8, [r12 + PF_ARGC]
    add x5, x28, #64
    call wasm_call_export
    cmp x8, #0
    b.mi vm_exec_wasm.done
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    ldr x8, [x28, #64]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

vm_exec_wasm.done:
    add x28, x28, #80
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// fetch(url) Built-in: vm_exec_fetch(rdi=vm, rsi=pf, rdx=out_val)
// Resolves URL against DOC_BASE_URL_PTR, calls real http_fetch (TLS 1.3 + h2),
// returns Response/Promise HOBJ supporting .ok, .status, .text(), .json(),
// .arrayBuffer(), AND .then(fn)!
// ============================================================================
vm_exec_fetch:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: [rsp..1343]=HttpResponse, [rsp+1344..2367]=resolved_url(1024),
//        [rsp+2368]=uptr, [rsp+2376]=ulen, [rsp+2384..2407]=tmp_val,
//        [rsp+2408]=http_method, [rsp+2416]=post_ptr, [rsp+2424]=post_len
    sub x28, x28, #2448
    mov x19, x0
    mov x21, x1
    mov x22, x2

// Zero HttpResponse
    mov x0, x28
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero

    mov w23, #0    // status = 0
    mov w24, #0    // body_ptr = 0
    str xzr, [x28, #2376]    // body_len = 0
    str xzr, [x28, #2408]    // mov qword [rsp + 2408], HTTP_GET
    str xzr, [x28, #2416]
    str xzr, [x28, #2424]

    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_fetch.mk_resp
// Parse optional 2nd argument opts = { method, headers, body }
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_fetch.f_url
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_fetch.f_url
    ldr w1, [x21, #32]    // mov esi, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    str x1, [x28, #-8]!
    mov x0, x19
    adrp x2, s_method
    add x2, x2, :lo12:s_method
    mov w3, #6
    add x4, x28, #2392
    call vm_hobj_get
    cbz w8, vm_exec_fetch.f_opt_body
    mov x0, x19
    add x1, x28, #2392
    add x2, x28, #2376
    add x3, x28, #2384
    call val_to_str
    ldr x0, [x28, #2376]
    ldr x1, [x28, #2384]
    adrp x2, s_POST
    add x2, x2, :lo12:s_POST
    mov w3, #4
    call str_eq_ci
    cbz w8, vm_exec_fetch.f_opt_body
    mov x14, #1    // mov qword [rsp + 8 + 2408], HTTP_POST
    str x14, [x28, #2416]
vm_exec_fetch.f_opt_body:
    ldr x1, [x28], #8
    mov x0, x19
    adrp x2, s_body
    add x2, x2, :lo12:s_body
    mov w3, #4
    add x4, x28, #2384
    call vm_hobj_get
    cbz w8, vm_exec_fetch.f_url
    ldr w8, [x28, #2384]    // mov eax, [rsp + 2384 + VAL_TYPE]
    // cmp eax, JVT_NULL
    cbz w8, vm_exec_fetch.f_url
    cmp w8, #10    // cmp eax, JVT_BYTES
    b.eq vm_exec_fetch.f_body_raw
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq vm_exec_fetch.f_body_raw
    mov x0, x19
    add x1, x28, #2384
    add x2, x28, #2416
    add x3, x28, #2424
    call val_to_str
    b vm_exec_fetch.f_url
vm_exec_fetch.f_body_raw:
    ldr x8, [x28, #2392]    // mov rax, [rsp + 2384 + VAL_DATA]
    str x8, [x28, #2416]
    ldr x8, [x28, #2400]    // mov rax, [rsp + 2384 + VAL_LEN]
    str x8, [x28, #2424]

vm_exec_fetch.f_url:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #2368
    add x3, x28, #2376
    call val_to_str

// Resolve URL if DOC_BASE_URL_PTR != 0
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    ldr x0, [x8, #112]    // mov rdi, [rax + DOC_BASE_URL_PTR]
    cbz x0, vm_exec_fetch.raw_url
    ldr x1, [x28, #2368]
    ldr x2, [x28, #2376]
    add x3, x28, #1344
    mov w4, #1024
    call url_resolve
    add x0, x28, #1344
    mov x1, x8
    b vm_exec_fetch.do_http
vm_exec_fetch.raw_url:
    ldr x0, [x28, #2368]
    ldr x1, [x28, #2376]
vm_exec_fetch.do_http:
    ldr x2, [x28, #2408]
    ldr x3, [x28, #2416]
    ldr x4, [x28, #2424]
    mov x5, x28
    call http_fetch
    ldr w23, [x28]    // mov r14d, [rsp + RESP_STATUS]
    ldr x3, [x28, #16]    // mov rcx, [rsp + RESP_BODY_LEN]
    str x3, [x28, #2376]
    cbz x3, vm_exec_fetch.free_http
// Copy response body into VM-owned arena or tracked mmap
    cmp x3, #65536
    b.hi vm_exec_fetch.body_mmap
    mov x0, x19
    add x1, x3, #1
    call vm_arena_alloc
    b vm_exec_fetch.body_cp
vm_exec_fetch.body_mmap:
    mov x0, x19
    add x1, x3, #1
    call vm_mmap_alloc
vm_exec_fetch.body_cp:
    cbz x8, vm_exec_fetch.free_http
    mov x24, x8
    mov x0, x24
    ldr x1, [x28, #8]    // mov rsi, [rsp + RESP_BODY_PTR]
    ldr x2, [x28, #16]    // mov rdx, [rsp + RESP_BODY_LEN]
    call mem_copy
    ldr x3, [x28, #16]    // mov rcx, [rsp + RESP_BODY_LEN]
    strb wzr, [x24, x3]
vm_exec_fetch.free_http:
    mov x0, x28
    call http_response_free

vm_exec_fetch.mk_resp:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_fetch.done
    mov w3, w8
    mov x13, #3872    // imul rdx, rcx, HOBJ_SIZE
    mul x2, x3, x13
    add x16, x19, x2    // or dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_RESPONSE | OBJF_SELF_RESOLVE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0xe
    str w14, [x16, #4]
    add x16, x19, x2    // mov [rbx + VM_OBJS_OFF + rdx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    ldr x8, [x28, #2376]
    add x16, x19, x2    // mov [rbx + VM_OBJS_OFF + rdx + HOBJ_EXTRA2], rax
    add x16, x16, #4288512
    str x8, [x16, #16]
    str x3, [x28, #-8]!

// status
    mov w14, #1    // mov dword [rsp + 8 + 2384 + VAL_TYPE], JVT_INT
    str w14, [x28, #2392]
    str x23, [x28, #2400]    // mov [rsp + 8 + 2384 + VAL_DATA], r14
    mov x0, x19
    mov w1, w3
    adrp x2, s_status
    add x2, x2, :lo12:s_status
    mov w3, #6
    add x4, x28, #2392
    call vm_hobj_set

// ok = (status >= 200 && status < 300)
    mov w8, #0
    cmp w23, #200
    b.lo vm_exec_fetch.set_ok
    cmp w23, #300
    b.hs vm_exec_fetch.set_ok
    mov w8, #1
vm_exec_fetch.set_ok:
    mov w14, #3    // mov dword [rsp + 8 + 2384 + VAL_TYPE], JVT_BOOL
    str w14, [x28, #2392]
    str x8, [x28, #2400]    // mov [rsp + 8 + 2384 + VAL_DATA], rax
    mov x0, x19
    ldr w1, [x28]
    adrp x2, s_ok
    add x2, x2, :lo12:s_ok
    mov w3, #2
    add x4, x28, #2392
    call vm_hobj_set

    ldr x8, [x28], #8
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

vm_exec_fetch.done:
    add x28, x28, #2448
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// WebAssembly.instantiate(bytes | array | url): vm_exec_wasm_inst(rdi=vm, rsi=pf, rdx=out_val)
// ============================================================================
vm_exec_wasm_inst:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=tmp_val, [rsp+24..47]=fetch_out, [rsp+48]=bytes_ptr, [rsp+56]=bytes_len
    sub x28, x28, #64
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_wasm_inst.fail

    ldr w8, [x21]    // mov eax, [r12 + PF_ARGS + VAL_TYPE]
    cmp w8, #10    // cmp eax, JVT_BYTES
    b.eq vm_exec_wasm_inst.from_bytes
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq vm_exec_wasm_inst.from_arr
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq vm_exec_wasm_inst.from_url
    b vm_exec_wasm_inst.fail

vm_exec_wasm_inst.from_bytes:
    ldr x23, [x21, #8]    // mov r14, [r12 + PF_ARGS + VAL_DATA]
    ldr x24, [x21, #16]    // mov r15, [r12 + PF_ARGS + VAL_LEN]
    b vm_exec_wasm_inst.do_inst

vm_exec_wasm_inst.from_arr:
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs vm_exec_wasm_inst.fail
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    ldr w24, [x4]    // mov r15d, [r8 + HARR_LEN]
    cbz x24, vm_exec_wasm_inst.fail
    str x4, [x28, #-8]!
    mov x0, x19
    mov x1, x24
    call vm_arena_alloc
    ldr x4, [x28], #8
    cbz x8, vm_exec_wasm_inst.fail
    mov x23, x8
    mov w3, #0
vm_exec_wasm_inst.fa_l:
    cmp x3, x24
    b.hs vm_exec_wasm_inst.do_inst
    stp x4, x3, [x28, #-16]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    call val_to_int
    ldp x4, x3, [x28], #16
    strb w8, [x23, x3]
    add x3, x3, #1
    b vm_exec_wasm_inst.fa_l

vm_exec_wasm_inst.from_url:
// Reuse vm_exec_fetch to fetch the .wasm bytes
    mov x0, x19
    mov x1, x21
    add x2, x28, #24
    call vm_exec_fetch
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_wasm_inst.fail
    ldr w8, [x28, #32]    // mov eax, [rsp + 24 + VAL_DATA]
    mov x13, #3872    // imul rax, HOBJ_SIZE
    mul x8, x8, x13
    add x16, x19, x8    // mov r14, [rbx + VM_OBJS_OFF + rax + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x23, [x16, #8]
    add x16, x19, x8    // mov r15, [rbx + VM_OBJS_OFF + rax + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr x24, [x16, #16]
    cbz x23, vm_exec_wasm_inst.fail
    cbz x24, vm_exec_wasm_inst.fail

vm_exec_wasm_inst.do_inst:
    mov x0, x23
    mov x1, x24
    call wasm_instantiate
    cbz x8, vm_exec_wasm_inst.fail
    mov x23, x8    // WasmInstance*

// Track for cleanup in js_vm_free
    ldr w3, [x19, #280]    // mov ecx, [rbx + VM_WASM_COUNT]
    cmp w3, #16    // cmp ecx, VM_MAX_WASMS
    b.hs vm_exec_wasm_inst.mk_objs
    ldr w14, [x19, #280]    // inc dword [rbx + VM_WASM_COUNT]
    add w14, w14, #1
    str w14, [x19, #280]
    add x16, x19, x3, lsl #3    // mov [rbx + VM_WASMS_OFF + rcx * 8], r14
    add x16, x16, #3686400
    str x23, [x16, #3200]

vm_exec_wasm_inst.mk_objs:
// inst_obj = { exports: JVT_WASM(r14) }
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_wasm_inst.done
    mov w24, w8    // inst_obj_id
    mov w14, #12    // mov dword [rsp + VAL_TYPE], JVT_WASM
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w24
    adrp x2, s_exports
    add x2, x2, :lo12:s_exports
    mov w3, #7
    mov x4, x28
    call vm_hobj_set

// res_obj = { instance: inst_obj } with OBJF_PROMISE | OBJF_SELF_RESOLVE
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_wasm_inst.done
    mov w3, w8
    mov x13, #3872    // imul rdx, rcx, HOBJ_SIZE
    mul x2, x3, x13
    add x16, x19, x2    // or dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_SELF_RESOLVE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    mov w13, #10
    orr w14, w14, w13
    str w14, [x16, #4]
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x24, [x28, #8]    // mov [rsp + VAL_DATA], r15
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    adrp x2, s_instance
    add x2, x2, :lo12:s_instance
    mov w3, #8
    mov x4, x28
    add x4, x4, #8
    call vm_hobj_set
    ldr x8, [x28], #8
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_wasm_inst.done

vm_exec_wasm_inst.fail:
    mov x0, x19
    adrp x1, err_wasm
    add x1, x1, :lo12:err_wasm
    call vm_set_error
vm_exec_wasm_inst.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Heap Object Method Dispatcher: vm_exec_hobj_method(rdi=vm, rsi=pf, rdx=out_val)
// Handles Promise .then(fn), Response .text()/.json()/.arrayBuffer(), and user JVT_FN props.
// ============================================================================
vm_exec_hobj_method:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=arg_val, [rsp+24..47]=ret_val
    sub x28, x28, #48
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_exec_hobj_method.done
    mov x13, #3872    // imul rax, HOBJ_SIZE
    mul x8, x8, x13
    add x23, x19, x8    // lea r14, [rbx + VM_OBJS_OFF + rax]  ; HOBJ*
    add x23, x23, #4288512

// Promise .then(onOk, onErr) & .catch(onErr)
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_PROMISE
    tst w14, #0x2
    b.eq vm_exec_hobj_method.chk_map
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_then
    add x2, x2, :lo12:s_then
    mov w3, #4
    call str_eq
    cbnz w8, vm_exec_hobj_method.do_prom_then
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_catch
    add x2, x2, :lo12:s_catch
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_hobj_method.chk_map
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w3, #1    // is_catch = 1
    call vm_promise_then_catch
    b vm_exec_hobj_method.done
vm_exec_hobj_method.do_prom_then:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w3, #0    // is_catch = 0
    call vm_promise_then_catch
    b vm_exec_hobj_method.done

vm_exec_hobj_method.chk_map:
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_MAP
    tst w14, #0x100
    b.eq vm_exec_hobj_method.chk_set
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call vm_exec_map_method
    b vm_exec_hobj_method.done

vm_exec_hobj_method.chk_set:
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_SET
    tst w14, #0x200
    b.eq vm_exec_hobj_method.chk_regexp
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call vm_exec_set_method
    b vm_exec_hobj_method.done

vm_exec_hobj_method.chk_regexp:
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_REGEXP
    tst w14, #0x400
    b.eq vm_exec_hobj_method.chk_urlsp
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call vm_exec_regexp_method
    b vm_exec_hobj_method.done

vm_exec_hobj_method.chk_urlsp:
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_URLSP
    tst w14, #0x1000
    b.eq vm_exec_hobj_method.chk_formdata
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call vm_exec_urlsp_method
    b vm_exec_hobj_method.done

vm_exec_hobj_method.chk_formdata:
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_FORMDATA
    tst w14, #0x2000
    b.eq vm_exec_hobj_method.chk_mutobs
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call vm_exec_formdata_method
    b vm_exec_hobj_method.done

vm_exec_hobj_method.chk_mutobs:
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_MUTOBS
    tst w14, #0x4000
    b.eq vm_exec_hobj_method.chk_resp
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call vm_exec_mutobs_method
    b vm_exec_hobj_method.done

vm_exec_hobj_method.chk_resp:
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_AUDIONODE
    tst w14, #0x10
    b.eq vm_exec_hobj_method.chk_resp_real
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call vm_exec_audionode
    b vm_exec_hobj_method.done
vm_exec_hobj_method.chk_resp_real:
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_RESPONSE
    tst w14, #0x4
    b.eq vm_exec_hobj_method.user_prop
// r.text()
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_text
    add x2, x2, :lo12:s_text
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_hobj_method.r_json
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    ldr x8, [x23, #8]    // mov rax, [r14 + HOBJ_EXTRA]
    cbnz x8, vm_exec_hobj_method.rt_ok
    adrp x8, s_sp
    add x8, x8, :lo12:s_sp
vm_exec_hobj_method.rt_ok:
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x23, #16]    // mov rax, [r14 + HOBJ_EXTRA2]
    str x8, [x22, #16]    // mov [r13 + VAL_LEN], rax
    b vm_exec_hobj_method.done

vm_exec_hobj_method.r_json:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_json
    add x2, x2, :lo12:s_json
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_hobj_method.r_ab
    ldr x1, [x23, #8]    // mov rsi, [r14 + HOBJ_EXTRA]
    ldr x2, [x23, #16]    // mov rdx, [r14 + HOBJ_EXTRA2]
    cbz x1, vm_exec_hobj_method.done
    mov x0, x19
    mov x3, x22
    call json_parse_str
    b vm_exec_hobj_method.done

vm_exec_hobj_method.r_ab:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_arrayBuffer
    add x2, x2, :lo12:s_arrayBuffer
    mov w3, #11
    call str_eq
    cbz w8, vm_exec_hobj_method.user_prop
    mov w14, #10    // mov dword [r13 + VAL_TYPE], JVT_BYTES
    str w14, [x22]
    ldr x8, [x23, #8]    // mov rax, [r14 + HOBJ_EXTRA]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x23, #16]    // mov rax, [r14 + HOBJ_EXTRA2]
    str x8, [x22, #16]    // mov [r13 + VAL_LEN], rax
    b vm_exec_hobj_method.done

vm_exec_hobj_method.user_prop:
// Check Phase 6 HOBJ built-ins (MessagePort, AbortController, Headers, XHR, Event, SW Cache, IDB, WebRTC, Date, Object.prototype)
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x23
    call es_exec_hobj_ext
    cbnz w8, vm_exec_hobj_method.done
// If this is the global window HOBJ, also support window.addEventListener/removeEventListener/dispatchEvent & global builtins!
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    ldr w15, [x19, #372]    // cmp eax, [rbx + VM_WINDOW_OBJ]
    cmp w8, w15
    b.ne vm_exec_hobj_method.up_lookup
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_addEventListener
    add x2, x2, :lo12:s_addEventListener
    mov w3, #16
    call str_eq
    cbz w8, vm_exec_hobj_method.up_w_rem
    mov x0, x19
    mov w1, #-2    // window
    mov x2, x21
    call es_add_ev_listener
    b vm_exec_hobj_method.done
vm_exec_hobj_method.up_w_rem:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_removeEvLst_k
    add x2, x2, :lo12:s_removeEvLst_k
    mov w3, #19
    call str_eq
    cbz w8, vm_exec_hobj_method.up_w_disp
    mov x0, x19
    mov w1, #-2
    mov x2, x21
    call es_remove_ev_listener
    b vm_exec_hobj_method.done
vm_exec_hobj_method.up_w_disp:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_dispatchEvent_k
    add x2, x2, :lo12:s_dispatchEvent_k
    mov w3, #13
    call str_eq
    cbz w8, vm_exec_hobj_method.up_lookup
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_hobj_method.done
    mov x0, x19
    mov w1, #-2
    mov x2, x21    // lea rdx, [r12 + PF_ARGS]
    call es_dispatch_event
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_hobj_method.done
vm_exec_hobj_method.up_lookup:
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    ldr x2, [x21, #432]    // mov rdx, [r12 + PF_MPTR]
    ldr x3, [x21, #440]    // mov rcx, [r12 + PF_MLEN]
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_exec_hobj_method.done
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.eq vm_exec_hobj_method.up_call
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    cmp w14, #18
    b.ne vm_exec_hobj_method.done
vm_exec_hobj_method.up_call:
    mov x0, x19
    mov x1, x28
    add x2, x21, #384    // lea rdx, [r12 + PF_OBJ]
    mov x3, x21    // lea rcx, [r12 + PF_ARGS]
    ldr w4, [x21, #448]    // mov r8d, [r12 + PF_ARGC]
    mov x5, x22
    call js_call_val

vm_exec_hobj_method.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Expression Parser: Primary
// ============================================================================
js_parse_primary:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: [rsp..39]=saved lexer state, [rsp+40..63]=tmp_val, [rsp+64]=kp, [rsp+72]=kl, [rsp+80]=obj_or_arr_id
    sub x28, x28, #96
    mov x19, x0
    mov x21, x1

js_parse_primary.restart:
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov x0, x21
    call val_set_null

    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #1    // cmp eax, TOK_INT
    b.eq js_parse_primary.p_int
    cmp w8, #34    // cmp eax, TOK_FLOAT
    b.eq js_parse_primary.p_float
    cmp w8, #93    // cmp eax, TOK_BIGINT
    b.eq js_parse_primary.p_bigint
    cmp w8, #2    // cmp eax, TOK_STR
    b.eq js_parse_primary.p_str
    cmp w8, #94    // cmp eax, TOK_TMPL
    b.eq js_parse_primary.p_tmpl
    cmp w8, #45    // cmp eax, TOK_REGEX
    b.eq js_parse_primary.p_regex
    cmp w8, #59    // cmp eax, KW_TRUE
    b.eq js_parse_primary.p_true
    cmp w8, #60    // cmp eax, KW_FALSE
    b.eq js_parse_primary.p_false
    cmp w8, #61    // cmp eax, KW_NULL
    b.eq js_parse_primary.p_js_null
    cmp w8, #62    // cmp eax, KW_UNDEFINED
    b.eq js_parse_primary.p_null
    cmp w8, #68    // cmp eax, KW_NEW
    b.eq js_parse_primary.p_new
    cmp w8, #74    // cmp eax, KW_THIS
    b.eq js_parse_primary.p_this
    cmp w8, #75    // cmp eax, KW_SUPER
    b.eq js_parse_primary.p_super
    cmp w8, #76    // cmp eax, KW_ASYNC
    b.eq js_parse_primary.p_async
    cmp w8, #4    // cmp eax, TOK_LPAREN
    b.eq js_parse_primary.p_paren
    cmp w8, #6    // cmp eax, TOK_LBRACE
    b.eq js_parse_primary.p_obj_lit
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.eq js_parse_primary.p_arr_lit
    cmp w8, #57    // cmp eax, KW_FUNCTION
    b.eq js_parse_primary.p_func
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.eq js_parse_primary.p_ident

    mov x0, x19
    adrp x1, err_syntax
    add x1, x1, :lo12:err_syntax
    call vm_set_error
    b js_parse_primary.done

js_parse_primary.p_new:
    mov w14, #1    // mov dword [rbx + VM_IN_NEW], 1
    str w14, [x19, #340]
    mov x0, x19
    call js_lex_next
    b js_parse_primary.restart

js_parse_primary.p_this:
    mov x0, x21
    add x1, x19, #312    // lea rsi, [rbx + VM_THIS_VAL]
    call val_copy
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

js_parse_primary.p_super:
    mov x0, x19
    mov x1, x21
    call vm_call_super
    b js_parse_primary.done

js_parse_primary.p_regex:
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.p_rx_adv
    mov x0, x19
    ldr x1, [x19, #72]    // mov rsi, [rbx + VM_TOK_PTR]
    ldr x2, [x19, #80]    // mov rdx, [rbx + VM_TOK_LEN]
    ldr w3, [x19, #88]    // mov ecx, [rbx + VM_TOK_INT]
    mov x4, x21
    call vm_regexp_new
js_parse_primary.p_rx_adv:
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

js_parse_primary.p_async:
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_FUNCTION
    cmp w14, #57
    b.eq js_parse_primary.p_async_fn
// async (...) => ... or async x => ...
    mov x0, x19
    mov x1, x21
    call js_parse_primary
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne js_parse_primary.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #384    // imul rax, FN_SIZE
    mul x8, x8, x13
    add x16, x19, x8    // or dword [rbx + VM_FUNCS_OFF + rax + FN_FLAGS], FN_FLAG_ASYNC
    add x16, x16, #524288
    ldr w14, [x16, #828]
    orr w14, w14, #0x2
    str w14, [x16, #828]
    b js_parse_primary.done
js_parse_primary.p_async_fn:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    mov w2, #0    // expression: do NOT clobber enclosing scope!
    call js_parse_func_lit
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne js_parse_primary.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #384    // imul rax, FN_SIZE
    mul x8, x8, x13
    add x16, x19, x8    // or dword [rbx + VM_FUNCS_OFF + rax + FN_FLAGS], FN_FLAG_ASYNC
    add x16, x16, #524288
    ldr w14, [x16, #828]
    orr w14, w14, #0x2
    str w14, [x16, #828]
    b js_parse_primary.done

js_parse_primary.p_int:
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

js_parse_primary.p_float:
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

js_parse_primary.p_bigint:
    mov w14, #17    // mov dword [r12 + VAL_TYPE], JVT_BIGINT
    str w14, [x21]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

js_parse_primary.p_tmpl:
    ldr x22, [x19, #72]    // mov r13, [rbx + VM_TOK_PTR]
    ldr x23, [x19, #80]    // mov r14, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.done
    mov x0, x19
    mov x1, x22
    mov x2, x23
    mov x3, x21
    call vm_eval_tmpl
    b js_parse_primary.done

js_parse_primary.p_str:
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

js_parse_primary.p_true:
    mov w14, #3    // mov dword [r12 + VAL_TYPE], JVT_BOOL
    str w14, [x21]
    mov x14, #1    // mov qword [r12 + VAL_DATA], 1
    str x14, [x21, #8]
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

js_parse_primary.p_false:
    mov w14, #3    // mov dword [r12 + VAL_TYPE], JVT_BOOL
    str w14, [x21]
    str xzr, [x21, #8]    // mov qword [r12 + VAL_DATA], 0
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

js_parse_primary.p_js_null:
    mov x0, x21
    call val_set_js_null
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

js_parse_primary.p_null:
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

// --- Object Literal: { key: expr, ...spread, [expr]: val, get/set k() {}, m() {} } ---
js_parse_primary.p_obj_lit:
    mov x0, x19
    call js_lex_next    // consume '{'
    mov w14, #-1
    str w14, [x28, #80]
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.ol_loop
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi js_parse_primary.done
    str w8, [x28, #80]
    mov w14, #8    // mov dword [r12 + VAL_TYPE], JVT_HOBJ
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
js_parse_primary.ol_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_primary.done
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RBRACE
    cmp w14, #7
    b.eq js_parse_primary.ol_end
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_parse_primary.ol_bad
// Object spread: { ...expr }
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_DOTDOTDOT
    cmp w14, #48
    b.eq js_parse_primary.ol_spread
// Computed property key: { [expr]: val }
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LBRACK
    cmp w14, #35
    b.eq js_parse_primary.ol_computed
// Check contextual `get prop() {}` or `set prop(v) {}`
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_parse_primary.ol_norm_key
    ldr x14, [x19, #80]    // cmp qword [rbx + VM_TOK_LEN], 3
    cmp x14, #3
    b.ne js_parse_primary.ol_norm_key
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    ldrb w14, [x8]
    cmp w14, #103
    b.ne js_parse_primary.ol_chk_set
    ldrh w14, [x8, #1]
    mov w13, #29797
    cmp w14, w13
    b.eq js_parse_primary.ol_maybe_acc
js_parse_primary.ol_chk_set:
    ldrb w14, [x8]
    cmp w14, #115
    b.ne js_parse_primary.ol_norm_key
    ldrh w14, [x8, #1]
    mov w13, #29797
    cmp w14, w13
    b.ne js_parse_primary.ol_norm_key
js_parse_primary.ol_maybe_acc:
// Save kind (0=get, 1=set) in [rsp+84], check if next token is NOT ':' / ',' / '}' / '('
    mov w24, #0
    ldrb w14, [x8]
    cmp w14, #115
    cset w12, eq
    bfi x24, x12, #0, #8
    str w24, [x28, #84]
    ldr x22, [x19, #72]    // mov r13, [rbx + VM_TOK_PTR]
    ldr x23, [x19, #80]    // mov r14, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #12    // cmp eax, TOK_COLON
    b.eq js_parse_primary.ol_acc_fallback
    cmp w8, #9    // cmp eax, TOK_COMMA
    b.eq js_parse_primary.ol_acc_fallback
    cmp w8, #7    // cmp eax, TOK_RBRACE
    b.eq js_parse_primary.ol_acc_fallback
    cmp w8, #4    // cmp eax, TOK_LPAREN
    b.eq js_parse_primary.ol_acc_fallback
// Confirmed getter/setter! Current token is property name
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #64]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #72]
    mov x0, x19
    call js_lex_next
// Parse accessor function `(params) { body }`
    mov x0, x19
    add x1, x28, #40
    mov w2, #0
    call js_parse_func_lit
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.ol_comma
    ldr w1, [x28, #80]
    cmp w1, #0
    b.mi js_parse_primary.ol_comma
// Merge with existing JVT_ACCESSOR if present!
    sub x28, x28, #32
    mov x0, x19
    ldr w2, [x28, #112]
    mov w1, w2
    ldr x2, [x28, #96]
    ldr x3, [x28, #104]
    mov x4, x28
    call vm_hobj_get_raw
    cbz w8, js_parse_primary.ol_acc_new
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_ACCESSOR
    cmp w14, #19
    b.eq js_parse_primary.ol_acc_upd
js_parse_primary.ol_acc_new:
    mov w14, #19    // mov dword [rsp + VAL_TYPE], JVT_ACCESSOR
    str w14, [x28]
    mov w14, #-1    // mov dword [rsp + VAL_DATA], -1
    str w14, [x28, #8]
    mov w14, #-1    // mov dword [rsp + VAL_DATA + 4], -1
    str w14, [x28, #12]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
js_parse_primary.ol_acc_upd:
    ldr w8, [x28, #80]    // mov eax, [rsp + 32 + 40 + VAL_DATA]  ; fn_idx
    ldr w14, [x28, #116]
    cbnz w14, js_parse_primary.ol_acc_s
    str w8, [x28, #8]    // mov [rsp + VAL_DATA], eax
    b js_parse_primary.ol_acc_st
js_parse_primary.ol_acc_s:
    str w8, [x28, #12]    // mov [rsp + VAL_DATA + 4], eax
js_parse_primary.ol_acc_st:
    mov x0, x19
    ldr w1, [x28, #112]
    ldr x2, [x28, #96]
    ldr x3, [x28, #104]
    mov x4, x28
    call vm_hobj_set
    add x28, x28, #32
    b js_parse_primary.ol_comma
js_parse_primary.ol_acc_fallback:
    str x22, [x28, #64]
    str x23, [x28, #72]
    b js_parse_primary.ol_after_key

js_parse_primary.ol_spread:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    add x1, x28, #40
    call js_parse_assign
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.ol_comma
    ldr w1, [x28, #80]
    cmp w1, #0
    b.mi js_parse_primary.ol_comma
    ldr w14, [x28, #40]    // cmp dword [rsp + 40 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_primary.ol_comma
    ldr w8, [x28, #48]    // mov eax, [rsp + 40 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs js_parse_primary.ol_comma
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x22, x19, x3    // lea r13, [rbx + VM_OBJS_OFF + rcx]
    add x22, x22, #4288512
    mov w23, #0
js_parse_primary.ols_l:
    ldr w15, [x22]    // cmp r14d, [r13 + HOBJ_PROP_COUNT]
    cmp w23, w15
    b.hs js_parse_primary.ol_comma
    mov x13, #40    // imul rax, r14, PROP_SIZE
    mul x8, x23, x13
    mov x0, x19
    ldr w1, [x28, #80]
    add x16, x22, x8    // mov rdx, [r13 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x2, [x16, #24]
    add x16, x22, x8    // mov rcx, [r13 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x3, [x16, #32]
    add x4, x22, x8    // lea r8, [r13 + HOBJ_PROPS + rax + PROP_VAL]
    add x4, x4, #40
    call vm_hobj_set
    add w23, w23, #1
    b js_parse_primary.ols_l

js_parse_primary.ol_computed:
    mov x0, x19
    call js_lex_next    // consume '['
    mov x0, x19
    add x1, x28, #40
    call js_parse_expr
    mov x0, x19
    mov w1, #36    // mov esi, TOK_RBRACK
    call js_expect
    cbz w8, js_parse_primary.done
    mov x0, x19
    add x1, x28, #40
    add x2, x28, #64
    add x3, x28, #72
    call val_to_str
    b js_parse_primary.ol_after_key

js_parse_primary.ol_norm_key:
// Key: IDENT, STR, INT, or any KW_*
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #2    // cmp eax, TOK_STR
    b.eq js_parse_primary.ol_key_tok
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.eq js_parse_primary.ol_key_tok
    cmp w8, #1    // cmp eax, TOK_INT
    b.eq js_parse_primary.ol_key_tok
    cmp w8, #50    // cmp eax, KW_LET
    b.lo js_parse_primary.ol_bad
    cmp w8, #77    // cmp eax, KW_AWAIT
    b.ls js_parse_primary.ol_key_tok
    cmp w8, #100    // cmp eax, KW_DO
    b.lo js_parse_primary.ol_bad
    cmp w8, #107    // cmp eax, KW_VOID
    b.hi js_parse_primary.ol_bad
js_parse_primary.ol_key_tok:
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #64]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #72]
    mov x0, x19
    call js_lex_next
js_parse_primary.ol_after_key:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COLON
    cmp w14, #12
    b.eq js_parse_primary.ol_colon
// Method shorthand: { foo(a, b) { ... } }
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    cmp w14, #4
    b.ne js_parse_primary.ol_shorthand
    mov x0, x19
    add x1, x28, #40
    mov w2, #0
    call js_parse_func_lit
    b js_parse_primary.ol_store
js_parse_primary.ol_shorthand:
// Shorthand property { x } -> x: x
    add x0, x28, #40
    call val_set_null
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.ol_store
    mov x0, x19
    ldr x1, [x28, #64]
    ldr x2, [x28, #72]
    call vm_find_var
    cbz x8, js_parse_primary.ol_store
    add x0, x28, #40
    add x1, x8, #40    // lea rsi, [rax + VAR_VAL]
    call val_copy
    b js_parse_primary.ol_store
js_parse_primary.ol_colon:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    add x1, x28, #40
    call js_parse_assign
js_parse_primary.ol_store:
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.ol_comma
    ldr w1, [x28, #80]
    cmp w1, #0
    b.mi js_parse_primary.ol_comma
    mov x0, x19
    ldr x2, [x28, #64]
    ldr x3, [x28, #72]
    add x4, x28, #40
    call vm_hobj_set
js_parse_primary.ol_comma:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_parse_primary.ol_loop
    mov x0, x19
    call js_lex_next
    b js_parse_primary.ol_loop
js_parse_primary.ol_end:
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done
js_parse_primary.ol_bad:
    mov x0, x19
    adrp x1, err_unexpected
    add x1, x1, :lo12:err_unexpected
    call vm_set_error
    b js_parse_primary.done

// --- Array Literal: [expr, ...spread, , expr, ...] ---
js_parse_primary.p_arr_lit:
    mov x0, x19
    call js_lex_next    // consume '['
    mov w14, #-1
    str w14, [x28, #80]
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.al_loop
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi js_parse_primary.done
    str w8, [x28, #80]
    mov w14, #9    // mov dword [r12 + VAL_TYPE], JVT_ARR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
js_parse_primary.al_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_primary.done
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RBRACK
    cmp w14, #36
    b.eq js_parse_primary.al_end
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_parse_primary.ol_bad
// Sparse hole: [, 2]
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_parse_primary.al_chk_spread
    add x0, x28, #40
    call val_set_null
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.al_comma
    ldr w1, [x28, #80]
    cmp w1, #0
    b.mi js_parse_primary.al_comma
    mov x0, x19
    add x2, x28, #40
    call vm_harr_push
    b js_parse_primary.al_comma
js_parse_primary.al_chk_spread:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_DOTDOTDOT
    cmp w14, #48
    b.ne js_parse_primary.al_elem
    mov x0, x19
    call js_lex_next
    mov x0, x19
    add x1, x28, #40
    call js_parse_assign
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.al_comma
    ldr w1, [x28, #80]
    cmp w1, #0
    b.mi js_parse_primary.al_comma
    mov x0, x19
    add x2, x28, #40
    call vm_harr_push_spread
    b js_parse_primary.al_comma
js_parse_primary.al_elem:
    mov x0, x19
    add x1, x28, #40
    call js_parse_assign
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.al_comma
    ldr w1, [x28, #80]
    cmp w1, #0
    b.mi js_parse_primary.al_comma
    mov x0, x19
    add x2, x28, #40
    call vm_harr_push
js_parse_primary.al_comma:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_parse_primary.al_loop
    mov x0, x19
    call js_lex_next
    b js_parse_primary.al_loop
js_parse_primary.al_end:
    mov x0, x19
    call js_lex_next
    b js_parse_primary.done

// --- Parenthesized expr OR Arrow function (a, b) => ... ---
js_parse_primary.p_paren:
// Save lexer state for arrow-function lookahead
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #8]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #16]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #24]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #32]

    mov x0, x19
    call js_lex_next    // consume '('
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    cmp w14, #5
    b.eq js_parse_primary.pa_rp
js_parse_primary.pa_scan:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_parse_primary.pa_not_arrow
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_parse_primary.pa_chk_rp
    mov x0, x19
    call js_lex_next
    b js_parse_primary.pa_scan
js_parse_primary.pa_chk_rp:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    cmp w14, #5
    b.ne js_parse_primary.pa_not_arrow
js_parse_primary.pa_rp:
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_ARROW
    cmp w14, #44
    b.ne js_parse_primary.pa_not_arrow

// Confirmed arrow function! Restore state right after '(' and bind params
    ldr x8, [x28]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov x0, x19
    call js_lex_next    // first token after '('

    ldr w8, [x19, #56]    // mov eax, [rbx + VM_FN_COUNT]
    cmp w8, #8192    // cmp eax, VM_MAX_FUNCS
    b.hs js_parse_primary.pa_oom
    mov w23, w8    // fn_idx
    mov w24, #0    // fn_ptr = 0 if skipping
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.pa_ploop
    ldr w14, [x19, #56]    // inc dword [rbx + VM_FN_COUNT]
    add w14, w14, #1
    str w14, [x19, #56]
    mov x13, #384    // imul rcx, rax, FN_SIZE
    mul x3, x8, x13
    add x24, x19, x3    // lea r15, [rbx + VM_FUNCS_OFF + rcx]
    add x24, x24, #524288
    add x24, x24, #512
    mov x0, x24
    mov w1, #384    // mov esi, FN_SIZE
    call mem_zero
    mov w14, #-1    // mov dword [r15 + FN_ENV_ID], -1
    str w14, [x24, #312]
    mov w14, #-1    // mov dword [r15 + FN_OBJ_ID], -1
    str w14, [x24, #320]
    mov w14, #-1    // mov dword [r15 + FN_REST_IDX], -1
    str w14, [x24, #324]
js_parse_primary.pa_ploop:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    cmp w14, #5
    b.eq js_parse_primary.pa_pend
    cbz x24, js_parse_primary.pa_padv
    ldr w8, [x24, #36]    // mov eax, [r15 + FN_PARAM_COUNT]
    cmp w8, #16    // cmp eax, FN_MAX_PARAMS
    b.hs js_parse_primary.pa_padv
    ldr w14, [x24, #36]    // inc dword [r15 + FN_PARAM_COUNT]
    add w14, w14, #1
    str w14, [x24, #36]
    lsl x3, x8, #4
    ldr x2, [x19, #80]    // mov rdx, [rbx + VM_TOK_LEN]
    cmp x2, #15
    b.ls js_parse_primary.pa_plok
    mov w2, #15
js_parse_primary.pa_plok:
    add x0, x24, x3    // lea rdi, [r15 + FN_PARAMS + rcx]
    add x0, x0, #56
    ldr x1, [x19, #72]    // mov rsi, [rbx + VM_TOK_PTR]
    stp x2, x0, [x28, #-16]!
    call mem_copy
    ldp x2, x0, [x28], #16
    strb wzr, [x0, x2]
js_parse_primary.pa_padv:
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_parse_primary.pa_ploop
    mov x0, x19
    call js_lex_next
    b js_parse_primary.pa_ploop
js_parse_primary.pa_pend:
    mov x0, x19
    call js_lex_next    // consume ')' -> now on TOK_ARROW
    mov x0, x19
    mov x1, x24
    mov w2, w23
    mov x3, x21
    call js_parse_arrow_body
    b js_parse_primary.done

js_parse_primary.pa_oom:
    mov x0, x19
    adrp x1, err_oom
    add x1, x1, :lo12:err_oom
    call vm_set_error
    b js_parse_primary.done

js_parse_primary.pa_not_arrow:
// Restore lexer state and parse normal (expr)
    ldr x8, [x28]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov w14, #1    // mov dword [rbx + VM_CAN_REGEX], 1
    str w14, [x19, #360]
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_expr
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    b js_parse_primary.done

js_parse_primary.p_func:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    mov w2, #0    // expression: do NOT clobber enclosing scope!
    call js_parse_func_lit
    b js_parse_primary.done

// --- Identifier OR single-param arrow function `x => ...` ---
js_parse_primary.p_ident:
    ldr x22, [x19, #72]    // mov r13, [rbx + VM_TOK_PTR]
    ldr x23, [x19, #80]    // mov r14, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next

    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_ARROW
    cmp w14, #44
    b.ne js_parse_primary.not_single_arrow
// Single-param arrow function: r13/r14 => ...
    ldr w8, [x19, #56]    // mov eax, [rbx + VM_FN_COUNT]
    cmp w8, #8192    // cmp eax, VM_MAX_FUNCS
    b.hs js_parse_primary.pa_oom
    mov w2, w8
    mov w24, #0
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.sa_body
    ldr w14, [x19, #56]    // inc dword [rbx + VM_FN_COUNT]
    add w14, w14, #1
    str w14, [x19, #56]
    mov x13, #384    // imul rcx, rax, FN_SIZE
    mul x3, x8, x13
    add x24, x19, x3    // lea r15, [rbx + VM_FUNCS_OFF + rcx]
    add x24, x24, #524288
    add x24, x24, #512
    str x2, [x28, #-8]!
    mov x0, x24
    mov w1, #384    // mov esi, FN_SIZE
    call mem_zero
    mov w14, #-1    // mov dword [r15 + FN_ENV_ID], -1
    str w14, [x24, #312]
    mov w14, #-1    // mov dword [r15 + FN_OBJ_ID], -1
    str w14, [x24, #320]
    mov w14, #-1    // mov dword [r15 + FN_REST_IDX], -1
    str w14, [x24, #324]
    mov w14, #1    // mov dword [r15 + FN_PARAM_COUNT], 1
    str w14, [x24, #36]
    mov x2, x23
    cmp x2, #15
    b.ls js_parse_primary.sa_pl
    mov w2, #15
js_parse_primary.sa_pl:
    add x0, x24, #56    // lea rdi, [r15 + FN_PARAMS]
    mov x1, x22
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x16, x24, x2    // mov byte [r15 + FN_PARAMS + rdx], 0
    strb wzr, [x16, #56]
    ldr x2, [x28], #8
js_parse_primary.sa_body:
    mov x0, x19
    mov x1, x24
    mov x3, x21
    call js_parse_arrow_body
    b js_parse_primary.done

js_parse_primary.not_single_arrow:
// Always record LV_VAR so assignment `x = ...` works even for globals
    mov w14, #1    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_VAR
    str w14, [x19, #144]
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_primary.done

// 1. Lexical scope chain FIRST (local vars/params cleanly shadow built-in globals!)
    mov x0, x19
    mov x1, x22
    mov x2, x23
    call vm_find_var
    cbz x8, js_parse_primary.chk_win_prop
    mov x0, x21
    add x1, x8, #40    // lea rsi, [rax + VAR_VAL]
    call val_copy
    b js_parse_primary.done

js_parse_primary.chk_win_prop:
// 2. Properties defined on global `window` object (e.g. window.preact, window.React, window.ReactDOM!)
    mov x0, x19
    ldr w1, [x19, #372]    // mov esi, [rbx + VM_WINDOW_OBJ]
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call vm_hobj_get_raw
    cbnz w8, js_parse_primary.done

// 3. Special numeric globals NaN & Infinity
    cmp x23, #3
    b.ne js_parse_primary.chk_inf_g
    mov x0, x22
    mov w1, #3
    adrp x2, s_NaN_kw
    add x2, x2, :lo12:s_NaN_kw
    mov w3, #3
    call str_eq
    cbz w8, js_parse_primary.chk_inf_g
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    mov x8, #0x7ff8000000000000
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_primary.done
js_parse_primary.chk_inf_g:
    cmp x23, #8
    b.ne js_parse_primary.chk_builtins_g
    mov x0, x22
    mov w1, #8
    adrp x2, s_Infinity_kw
    add x2, x2, :lo12:s_Infinity_kw
    mov w3, #8
    call str_eq
    cbz w8, js_parse_primary.chk_builtins_g
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    mov x8, #0x7ff0000000000000
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_primary.done

js_parse_primary.chk_builtins_g:
    mov x0, x19
    mov x1, x22
    mov x2, x23
    mov x3, x21
    call vm_resolve_builtin
    cbnz w8, js_parse_primary.done

// 4. Fallback to named functions table
    mov x0, x19
    mov x1, x22
    mov x2, x23
    call vm_find_func
    cmp x8, #0
    b.mi js_parse_primary.done
    mov w14, #5    // mov dword [r12 + VAL_TYPE], JVT_FN
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax

js_parse_primary.done:
    add x28, x28, #96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// vm_resolve_builtin(rdi=vm, rsi=name, rdx=len, rcx=out_val) -> eax=1 found, 0 miss
// Resolves built-in global objects/constructors (window/self/globalThis -> VM_WINDOW_OBJ!)
// ============================================================================
vm_resolve_builtin:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x22, x1
    mov x23, x2
    mov x21, x3

    mov x0, x22
    mov x1, x23
    adrp x2, s_document
    add x2, x2, :lo12:s_document
    mov w3, #8
    call str_eq
    cbz w8, vm_resolve_builtin.chk_window
    mov w8, #1    // mov eax, OBJ_DOCUMENT
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_window:
    mov x0, x22
    mov x1, x23
    adrp x2, s_window
    add x2, x2, :lo12:s_window
    mov w3, #6
    call str_eq
    cbz w8, vm_resolve_builtin.chk_console
vm_resolve_builtin.ret_win:
    mov w14, #8    // mov dword [r12 + VAL_TYPE], JVT_HOBJ
    str w14, [x21]
    ldr w8, [x19, #372]    // mov eax, [rbx + VM_WINDOW_OBJ]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str xzr, [x21, #16]    // mov qword [r12 + VAL_LEN], 0
    mov w8, #1
    b vm_resolve_builtin.ret
vm_resolve_builtin.chk_console:
    mov x0, x22
    mov x1, x23
    adrp x2, s_console
    add x2, x2, :lo12:s_console
    mov w3, #7
    call str_eq
    cbz w8, vm_resolve_builtin.chk_math
    mov w8, #2    // mov eax, OBJ_CONSOLE
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_math:
    mov x0, x22
    mov x1, x23
    adrp x2, s_Math
    add x2, x2, :lo12:s_Math
    mov w3, #4
    call str_eq
    cbz w8, vm_resolve_builtin.chk_json
    mov w8, #5    // mov eax, OBJ_MATH
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_json:
    mov x0, x22
    mov x1, x23
    adrp x2, s_JSON
    add x2, x2, :lo12:s_JSON
    mov w3, #4
    call str_eq
    cbz w8, vm_resolve_builtin.chk_wasm
    mov w8, #6    // mov eax, OBJ_JSON
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_wasm:
    mov x0, x22
    mov x1, x23
    adrp x2, s_WebAssembly
    add x2, x2, :lo12:s_WebAssembly
    mov w3, #11
    call str_eq
    cbz w8, vm_resolve_builtin.chk_fetch
    mov w8, #8    // mov eax, OBJ_WASM_NS
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_fetch:
    mov x0, x22
    mov x1, x23
    adrp x2, s_fetch
    add x2, x2, :lo12:s_fetch
    mov w3, #5
    call str_eq
    cbz w8, vm_resolve_builtin.chk_setto
    mov w8, #10    // mov eax, OBJ_FETCH_FN
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_setto:
    mov x0, x22
    mov x1, x23
    adrp x2, s_setTimeout
    add x2, x2, :lo12:s_setTimeout
    mov w3, #10
    call str_eq
    cbz w8, vm_resolve_builtin.chk_raf
    mov w8, #11    // mov eax, OBJ_SETTIMEOUT_FN
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_raf:
    mov x0, x22
    mov x1, x23
    adrp x2, s_raf
    add x2, x2, :lo12:s_raf
    mov w3, #21
    call str_eq
    cbz w8, vm_resolve_builtin.chk_pint
    mov w8, #12    // mov eax, OBJ_RAF_FN
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_pint:
    mov x0, x22
    mov x1, x23
    adrp x2, s_parseInt
    add x2, x2, :lo12:s_parseInt
    mov w3, #8
    call str_eq
    cbz w8, vm_resolve_builtin.chk_pflt
    mov w8, #13    // mov eax, OBJ_PARSEINT_FN
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_pflt:
    mov x0, x22
    mov x1, x23
    adrp x2, s_parseFloat
    add x2, x2, :lo12:s_parseFloat
    mov w3, #10
    call str_eq
    cbz w8, vm_resolve_builtin.chk_u8
    mov w8, #14    // mov eax, OBJ_PARSEFLOAT_FN
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_u8:
    mov x0, x22
    mov x1, x23
    adrp x2, s_Uint8Array
    add x2, x2, :lo12:s_Uint8Array
    mov w3, #10
    call str_eq
    cbz w8, vm_resolve_builtin.chk_jb
    mov w8, #15    // mov eax, OBJ_UINT8ARRAY_CTOR
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_jb:
    mov x0, x22
    mov x1, x23
    adrp x2, s_jit_bench_fn
    add x2, x2, :lo12:s_jit_bench_fn
    mov w3, #18
    call str_eq
    cbz w8, vm_resolve_builtin.chk_ls
    mov w8, #4    // mov eax, OBJ_JIT_BENCH
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_ls:
    mov x0, x22
    mov x1, x23
    adrp x2, s_localStorage
    add x2, x2, :lo12:s_localStorage
    mov w3, #12
    call str_eq
    cbz w8, vm_resolve_builtin.chk_ws
    mov w8, #16    // mov eax, OBJ_LOCALSTORAGE
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_ws:
    mov x0, x22
    mov x1, x23
    adrp x2, s_WebSocket
    add x2, x2, :lo12:s_WebSocket
    mov w3, #9
    call str_eq
    cbz w8, vm_resolve_builtin.chk_ac
    mov w8, #17    // mov eax, OBJ_WEBSOCKET_CTOR
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_ac:
    mov x0, x22
    mov x1, x23
    adrp x2, s_AudioContext
    add x2, x2, :lo12:s_AudioContext
    mov w3, #12
    call str_eq
    cbz w8, vm_resolve_builtin.chk_oac
    mov w8, #18    // mov eax, OBJ_AUDIOCTX_CTOR
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_oac:
    mov x0, x22
    mov x1, x23
    adrp x2, s_OfflineAudioCtx
    add x2, x2, :lo12:s_OfflineAudioCtx
    mov w3, #19
    call str_eq
    cbz w8, vm_resolve_builtin.chk_p5
    mov w8, #19    // mov eax, OBJ_OFFLINEAUDIO_CT
    b vm_resolve_builtin.ret_b
vm_resolve_builtin.chk_p5:
    mov x0, x22
    mov x1, x23
    call vm_lookup_p5_builtin
    cbnz w8, vm_resolve_builtin.ret_b
    mov x0, x22
    mov x1, x23
    call es_lookup_builtin
    cbz w8, vm_resolve_builtin.miss
    cmp w8, #7    // cmp eax, OBJ_WINDOW
    b.eq vm_resolve_builtin.ret_win
vm_resolve_builtin.ret_b:
    mov w14, #6    // mov dword [r12 + VAL_TYPE], JVT_OBJ
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str xzr, [x21, #16]    // mov qword [r12 + VAL_LEN], 0
    mov w8, #1
    b vm_resolve_builtin.ret
vm_resolve_builtin.miss:
    mov w8, #0
vm_resolve_builtin.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Helper: vm_harr_push_spread(rdi=vm, esi=dst_arr_id, rdx=iterable_val_ptr)
vm_harr_push_spread:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #32
    mov x19, x0
    mov w21, w1
    mov x22, x2
    ldr w8, [x22]    // mov eax, [r13 + VAL_TYPE]
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq vm_harr_push_spread.sp_arr
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq vm_harr_push_spread.sp_str
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.ne vm_harr_push_spread.done
// Set spread
    ldr w8, [x22, #8]    // mov eax, [r13 + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_SET
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x200
    b.eq vm_harr_push_spread.done
    add x16, x19, x3    // mov r14d, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr w23, [x16, #8]
    b vm_harr_push_spread.sp_arr_id
vm_harr_push_spread.sp_arr:
    ldr w23, [x22, #8]    // mov r14d, [r13 + VAL_DATA]
vm_harr_push_spread.sp_arr_id:
    lsl x23, x23, #5
    add x16, x19, x23    // mov ecx, [rbx + VM_ARRS_OFF + r14 + HARR_LEN]
    add x16, x16, #3686400
    ldr w3, [x16, #3328]
    lsr x23, x23, #5
    mov w2, #0
vm_harr_push_spread.spa_l:
    cmp w2, w3
    b.hs vm_harr_push_spread.done
    stp x2, x3, [x28, #-16]!
    mov x0, x19
    mov w1, w23
    add x3, x28, #16
    call vm_harr_get
    mov x0, x19
    mov w1, w21
    add x2, x28, #16
    call vm_harr_push
    ldp x2, x3, [x28], #16
    add w2, w2, #1
    b vm_harr_push_spread.spa_l
vm_harr_push_spread.sp_str:
    ldr x23, [x22, #8]    // mov r14, [r13 + VAL_DATA]
    ldr x3, [x22, #16]    // mov rcx, [r13 + VAL_LEN]
    mov w2, #0
vm_harr_push_spread.sps_l:
    cmp x2, x3
    b.hs vm_harr_push_spread.done
    stp x2, x3, [x28, #-16]!
    mov x0, x19
    add x1, x23, x2
    mov w2, #1
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + 16 + VAL_TYPE], JVT_STR
    str w14, [x28, #16]
    str x8, [x28, #24]    // mov [rsp + 16 + VAL_DATA], rax
    mov x14, #1    // mov qword [rsp + 16 + VAL_LEN], 1
    str x14, [x28, #32]
    mov x0, x19
    mov w1, w21
    add x2, x28, #16
    call vm_harr_push
    ldp x2, x3, [x28], #16
    add x2, x2, #1
    b vm_harr_push_spread.sps_l
vm_harr_push_spread.done:
    add x28, x28, #32
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Helper: vm_eval_tmpl(rdi=vm, rsi=raw_ptr, rdx=raw_len, rcx=out_val)
// Evaluates template literal `text ${expr} text` dynamically!
vm_eval_tmpl:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1184    // [rsp..1023]=out_buf, [rsp+1024..1119]=saved lexer, [rsp+1120..1167]=tmp
    mov x19, x0
    mov x21, x1    // raw_ptr
    mov x22, x2    // raw_len
    str x3, [x28, #1168]    // out_val
    mov w23, #0    // raw_pos
    mov w24, #0    // out_len

vm_eval_tmpl.loop:
    cmp x23, x22
    b.hs vm_eval_tmpl.fin
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne vm_eval_tmpl.chk_interp
    add x23, x23, #1
    cmp x23, x22
    b.hs vm_eval_tmpl.fin
    ldrb w8, [x21, x23]
    add x23, x23, #1
    and w14, w8, #0xff
    cmp w14, #110
    b.ne vm_eval_tmpl.te_t
    mov w14, #10
    bfi x8, x14, #0, #8
    b vm_eval_tmpl.emit_c
vm_eval_tmpl.te_t:
    and w14, w8, #0xff
    cmp w14, #116
    b.ne vm_eval_tmpl.te_r
    mov w14, #9
    bfi x8, x14, #0, #8
    b vm_eval_tmpl.emit_c
vm_eval_tmpl.te_r:
    and w14, w8, #0xff
    cmp w14, #114
    b.ne vm_eval_tmpl.emit_c
    mov w14, #13
    bfi x8, x14, #0, #8
vm_eval_tmpl.emit_c:
    cmp x24, #1020
    b.hs vm_eval_tmpl.loop
    strb w8, [x28, x24]
    add x24, x24, #1
    b vm_eval_tmpl.loop

vm_eval_tmpl.chk_interp:
    and w14, w8, #0xff
    cmp w14, #36
    b.ne vm_eval_tmpl.lit_c
    add x3, x23, #1
    cmp x3, x22
    b.hs vm_eval_tmpl.lit_c
    ldrb w14, [x21, x3]
    cmp w14, #123
    b.ne vm_eval_tmpl.lit_c
    add x23, x23, #2
    mov x4, x23    // expr start
    mov w3, #1    // brace depth
vm_eval_tmpl.scan_e:
    cmp x23, x22
    b.hs vm_eval_tmpl.fin
    ldrb w8, [x21, x23]
    and w14, w8, #0xff
    cmp w14, #123
    b.ne vm_eval_tmpl.se_rb
    add w3, w3, #1
    add x23, x23, #1
    b vm_eval_tmpl.scan_e
vm_eval_tmpl.se_rb:
    and w14, w8, #0xff
    cmp w14, #125
    b.ne vm_eval_tmpl.se_inc
    subs w3, w3, #1
    b.eq vm_eval_tmpl.eval_sub
vm_eval_tmpl.se_inc:
    add x23, x23, #1
    b vm_eval_tmpl.scan_e

vm_eval_tmpl.eval_sub:
    mov x5, x23
    sub x5, x5, x4    // expr_len
    add x23, x23, #1    // skip '}'
// Save lexer state
    ldr x8, [x19, #8]    // mov rax, [rbx + VM_SRC]
    str x8, [x28, #1024]
    ldr x8, [x19, #16]    // mov rax, [rbx + VM_SRC_LEN]
    str x8, [x28, #1032]
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #1040]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #1048]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #1056]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #1064]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #1072]
    ldr w8, [x19, #360]    // mov eax, [rbx + VM_CAN_REGEX]
    str w8, [x28, #1080]

    add x8, x21, x4
    str x8, [x19, #8]    // mov [rbx + VM_SRC], rax
    str x5, [x19, #16]    // mov [rbx + VM_SRC_LEN], r9
    str xzr, [x19, #24]    // mov qword [rbx + VM_POS], 0
    mov w14, #1    // mov dword [rbx + VM_CAN_REGEX], 1
    str w14, [x19, #360]
    mov x0, x19
    call js_lex_next
    mov x0, x19
    add x1, x28, #1120
    call js_parse_expr

// Restore lexer state
    ldr x8, [x28, #1024]
    str x8, [x19, #8]    // mov [rbx + VM_SRC], rax
    ldr x8, [x28, #1032]
    str x8, [x19, #16]    // mov [rbx + VM_SRC_LEN], rax
    ldr x8, [x28, #1040]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #1048]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #1056]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #1064]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #1072]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
    ldr w8, [x28, #1080]
    str w8, [x19, #360]    // mov [rbx + VM_CAN_REGEX], eax

// Stringify result and append to [rsp + r15]
    mov x0, x19
    add x1, x28, #1120
    add x2, x28, #1144
    add x3, x28, #1152
    call val_to_str
    ldr x2, [x28, #1152]
    mov w3, #1020
    sub x3, x3, x24
    cmp x2, x3
    csel x2, x3, x2, hi
    add x0, x28, x24
    ldr x1, [x28, #1144]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x24, x24, x2
    b vm_eval_tmpl.loop

vm_eval_tmpl.lit_c:
    add x23, x23, #1
    b vm_eval_tmpl.emit_c

vm_eval_tmpl.fin:
    mov x0, x19
    mov x1, x28
    mov x2, x24
    call vm_arena_strdup
    ldr x3, [x28, #1168]
    mov w14, #2    // mov dword [rcx + VAL_TYPE], JVT_STR
    str w14, [x3]
    str x8, [x3, #8]    // mov [rcx + VAL_DATA], rax
    str x24, [x3, #16]    // mov [rcx + VAL_LEN], r15
    add x28, x28, #1184
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Expression Parser: Postfix (.prop, [idx], (args), ++, --)
// ============================================================================
js_parse_postfix:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1552    // sub rsp, PF_FRAME
    mov x19, x0
    mov x21, x1

    call js_parse_primary

js_parse_postfix.loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_postfix.done
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #10    // cmp eax, TOK_DOT
    b.eq js_parse_postfix.do_dot
    cmp w8, #49    // cmp eax, TOK_QDOT
    b.eq js_parse_postfix.do_qdot
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.eq js_parse_postfix.do_bracket
    cmp w8, #4    // cmp eax, TOK_LPAREN
    b.eq js_parse_postfix.do_call
    cmp w8, #24    // cmp eax, TOK_PLUSPLUS
    b.eq js_parse_postfix.do_post_inc
    cmp w8, #25    // cmp eax, TOK_MINUSMINUS
    b.eq js_parse_postfix.do_post_dec
// Support argumentless `new Ctor` (without `()`, e.g. `new Y`, `new MessageChannel`, `new Set`!)
    // cmp dword [rbx + VM_IN_NEW], 0
    ldr w14, [x19, #340]
    cbz w14, js_parse_postfix.done
    str wzr, [x19, #340]    // mov dword [rbx + VM_IN_NEW], 0
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.done
    add x0, x28, #384    // lea rdi, [rsp + PF_OBJ]
    mov x1, x21
    call val_copy
    str xzr, [x28, #448]    // mov qword [rsp + PF_ARGC], 0
    mov w14, #1    // mov dword [rsp + PF_IS_NEW], 1
    str w14, [x28, #488]
    mov x0, x21
    call val_set_null
    ldr w14, [x28, #384]    // cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.eq js_parse_postfix.new_noarg_fn
    ldr w14, [x28, #384]    // cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq js_parse_postfix.new_noarg_cls
    ldr w14, [x28, #384]    // cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    cmp w14, #6
    b.ne js_parse_postfix.done
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_ctor
    cbnz w8, js_parse_postfix.done
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_p5_ctor
    b js_parse_postfix.done
js_parse_postfix.new_noarg_fn:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_instantiate_fn
    b js_parse_postfix.done
js_parse_postfix.new_noarg_cls:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_instantiate_class
    b js_parse_postfix.done

// --- Optional Chaining: a?.b, a?.[k], a?.(args) ---
js_parse_postfix.do_qdot:
    // cmp dword [r12 + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbnz w14, js_parse_postfix.qdot_nonnull
// Short-circuit to undefined and skip the chained operation!
    mov x0, x21
    call val_set_null
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov x0, x19
    call js_lex_next    // consume '?.'
    ldr w24, [x19, #48]    // mov r15d, [rbx + VM_SKIPPING]
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.eq js_parse_postfix.qd_skip_br
    cmp w8, #4    // cmp eax, TOK_LPAREN
    b.eq js_parse_postfix.qd_skip_call
// Skip property ident/kw (and optional call parens if method call!)
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    cmp w14, #4
    b.ne js_parse_postfix.qd_rest
js_parse_postfix.qd_skip_call:
    call js_parse_postfix.parse_arg_list
    b js_parse_postfix.qd_rest
js_parse_postfix.qd_skip_br:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    call js_parse_expr
    mov x0, x19
    mov w1, #36    // mov esi, TOK_RBRACK
    call js_expect
js_parse_postfix.qd_rest:
    str w24, [x19, #48]    // mov [rbx + VM_SKIPPING], r15d
    b js_parse_postfix.loop
js_parse_postfix.qdot_nonnull:
// Base is non-nullish: dispatch based on token after '?.'
    add x0, x28, #384    // lea rdi, [rsp + PF_OBJ]
    mov x1, x21
    call val_copy
    mov x0, x19
    call js_lex_next    // consume '?.'
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LBRACK
    cmp w14, #35
    b.eq js_parse_postfix.do_bracket
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    cmp w14, #4
    b.eq js_parse_postfix.do_call
    b js_parse_postfix.dot_got_tok

// --- Postfix ++ / -- ---
js_parse_postfix.do_post_inc:
    mov w22, #1
    b js_parse_postfix.post_incdec
js_parse_postfix.do_post_dec:
    mov w22, #-1
js_parse_postfix.post_incdec:
    mov x0, x19
    call js_lex_next
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    add x0, x28, #408    // lea rdi, [rsp + PF_LV]
    add x1, x19, #144    // lea rsi, [rbx + VM_LAST_LV]
    call val_copy
    mov x0, x21
    call val_to_int
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    sxtw x22, w22
    add x8, x8, x22
    mov w14, #1    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_INT
    str w14, [x28, #384]
    str x8, [x28, #392]    // mov [rsp + PF_OBJ + VAL_DATA], rax
    mov x0, x19
    add x1, x28, #408    // lea rsi, [rsp + PF_LV]
    add x2, x28, #384    // lea rdx, [rsp + PF_OBJ]
    call js_lval_store
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    b js_parse_postfix.loop

// --- Bracket Indexing: base[expr] ---
js_parse_postfix.do_bracket:
    add x0, x28, #384    // lea rdi, [rsp + PF_OBJ]
    mov x1, x21
    call val_copy
    mov x0, x19
    call js_lex_next    // consume '['
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    call js_parse_expr
    mov x0, x19
    mov w1, #36    // mov esi, TOK_RBRACK
    call js_expect
    cbz w8, js_parse_postfix.done

    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov x0, x21
    call val_set_null
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop

    ldr w8, [x28, #384]    // mov eax, [rsp + PF_OBJ + VAL_TYPE]
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq js_parse_postfix.br_arr
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq js_parse_postfix.br_hobj
    cmp w8, #10    // cmp eax, JVT_BYTES
    b.eq js_parse_postfix.br_bytes
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq js_parse_postfix.br_str
    cmp w8, #4    // cmp eax, JVT_NODE
    b.eq js_parse_postfix.br_node
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq js_parse_postfix.br_fn
    cmp w8, #6    // cmp eax, JVT_OBJ
    b.eq js_parse_postfix.br_obj
    b js_parse_postfix.loop

js_parse_postfix.br_node:
// Bracket access on DOM node (CRITICAL: React __reactFiber$..., htmx["htmx-internal-data"]!)
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    ldr w23, [x28, #392]    // mov r14d, [rsp + PF_OBJ + VAL_DATA]
    mov w14, #3    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NODE_PROP
    str w14, [x19, #144]
    str w23, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r14d
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], rax
    mov x0, x19
    mov w1, w23
    ldr x2, [x28, #456]    // mov rdx, [rsp + PF_P1]
    ldr x3, [x28, #464]    // mov rcx, [rsp + PF_L1]
    mov x4, x21
    call es_dom_get_prop
    b js_parse_postfix.loop

js_parse_postfix.br_fn:
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    mov x0, x19
    ldr w1, [x28, #392]    // mov esi, [rsp + PF_OBJ + VAL_DATA]
    call vm_get_fn_obj
    cmp w8, #0
    b.mi js_parse_postfix.loop
    mov w23, w8
    mov w14, #5    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_OBJ_PROP
    str w14, [x19, #144]
    str w23, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r14d
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], rax
    mov x0, x19
    mov w1, w23
    ldr x2, [x28, #456]    // mov rdx, [rsp + PF_P1]
    ldr x3, [x28, #464]    // mov rcx, [rsp + PF_L1]
    mov x4, x21
    call vm_hobj_get
    b js_parse_postfix.loop

js_parse_postfix.br_obj:
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    ldr x8, [x28, #392]    // mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp x8, #3    // cmp rax, OBJ_STYLE
    b.eq js_parse_postfix.br_style
    cmp x8, #68    // cmp rax, OBJ_DATASET
    b.eq js_parse_postfix.br_dataset
    cmp x8, #1    // cmp rax, OBJ_DOCUMENT
    b.eq js_parse_postfix.br_doc
    cmp x8, #5    // cmp rax, OBJ_MATH
    b.eq js_parse_postfix.br_math
    cmp x8, #6    // cmp rax, OBJ_JSON
    b.eq js_parse_postfix.br_json
    b js_parse_postfix.loop
js_parse_postfix.br_math:
    adrp x16, g_math_hobj
    ldr w23, [x16, :lo12:g_math_hobj]
    b js_parse_postfix.br_ns_hobj
js_parse_postfix.br_json:
    adrp x16, g_json_hobj
    ldr w23, [x16, :lo12:g_json_hobj]
js_parse_postfix.br_ns_hobj:
    mov w14, #5    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_OBJ_PROP
    str w14, [x19, #144]
    str w23, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r14d
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], rax
    mov x0, x19
    mov w1, w23
    ldr x2, [x28, #456]    // mov rdx, [rsp + PF_P1]
    ldr x3, [x28, #464]    // mov rcx, [rsp + PF_L1]
    mov x4, x21
    call vm_hobj_get
    b js_parse_postfix.loop
js_parse_postfix.br_style:
    ldr w23, [x28, #388]    // mov r14d, [rsp + PF_OBJ + VAL_EXTRA]
    mov w14, #4    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_STYLE_PROP
    str w14, [x19, #144]
    str w23, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r14d
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], rax
    b js_parse_postfix.loop
js_parse_postfix.br_dataset:
    ldr w23, [x28, #388]    // mov r14d, [rsp + PF_OBJ + VAL_EXTRA]
    mov w14, #14    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_DATASET_PROP
    str w14, [x19, #144]
    str w23, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r14d
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], rax
    mov x0, x19
    mov w1, w23
    ldr x2, [x28, #456]    // mov rdx, [rsp + PF_P1]
    ldr x3, [x28, #464]    // mov rcx, [rsp + PF_L1]
    mov x4, x21
    call es_dataset_get
    b js_parse_postfix.loop
js_parse_postfix.br_doc:
    mov w14, #15    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_DOC_EXPANDO
    str w14, [x19, #144]
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], rax
    mov x0, x19
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    ldr x2, [x28, #464]    // mov rdx, [rsp + PF_L1]
    mov x3, x21
    call es_doc_get_prop
    b js_parse_postfix.loop

js_parse_postfix.br_arr:
    mov x0, x28    // lea rdi, [rsp + PF_ARGS]
    call val_to_int
    mov x22, x8
    ldr w23, [x28, #392]    // mov r14d, [rsp + PF_OBJ + VAL_DATA]
    mov w14, #6    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_ARR_ELEM
    str w14, [x19, #144]
    str w23, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r14d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    mov x0, x19
    mov w1, w23
    mov x2, x22
    mov x3, x21
    call vm_harr_get
    b js_parse_postfix.loop

js_parse_postfix.br_hobj:
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    ldr w23, [x28, #392]    // mov r14d, [rsp + PF_OBJ + VAL_DATA]
    mov w14, #5    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_OBJ_PROP
    str w14, [x19, #144]
    str w23, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r14d
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], rax
    mov x0, x19
    mov w1, w23
    ldr x2, [x28, #456]    // mov rdx, [rsp + PF_P1]
    ldr x3, [x28, #464]    // mov rcx, [rsp + PF_L1]
    mov x4, x21
    call vm_hobj_get
    b js_parse_postfix.loop

js_parse_postfix.br_bytes:
    mov x0, x28    // lea rdi, [rsp + PF_ARGS]
    call val_to_int
    mov x22, x8    // elem index
    ldr x23, [x28, #392]    // mov r14, [rsp + PF_OBJ + VAL_DATA]
    ldr x24, [x28, #400]    // mov r15, [rsp + PF_OBJ + VAL_LEN]  ; byteLength
    ldr w3, [x28, #388]    // mov ecx, [rsp + PF_OBJ + VAL_EXTRA]
    cmp w3, #1
    b.eq js_parse_postfix.br_i32arr
    cmp w3, #2
    b.eq js_parse_postfix.br_f64arr
    cmp w3, #3
    b.eq js_parse_postfix.br_f32arr
// Uint8Array (1 byte/elem)
    mov w14, #7    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_BYTES_ELEM
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x23, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r14
    str x22, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r13
    cmp x22, x24
    b.hs js_parse_postfix.br_b0
    ldrb w8, [x23, x22]
    b js_parse_postfix.br_bret
js_parse_postfix.br_i32arr:
    lsr x24, x24, #2    // elem count
    mov w14, #11    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_INT32_ELEM
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x23, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r14
    str x22, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r13
    cmp x22, x24
    b.hs js_parse_postfix.br_b0
    ldrsw x8, [x23, x22, lsl #2]
    b js_parse_postfix.br_bret
js_parse_postfix.br_f64arr:
    lsr x24, x24, #3    // elem count
    mov w14, #12    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_F64_ELEM
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x23, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r14
    str x22, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r13
    cmp x22, x24
    b.hs js_parse_postfix.br_b0
    ldr x8, [x23, x22, lsl #3]
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.br_f32arr:
    lsr x24, x24, #2    // elem count
    mov w14, #17    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_F32_ELEM
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x23, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r14
    str x22, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r13
    cmp x22, x24
    b.hs js_parse_postfix.br_b0
    ldr s0, [x23, x22, lsl #2]
    fcvt d0, s0
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    str d0, [x21, #8]    // movsd [r12 + VAL_DATA], xmm0
    b js_parse_postfix.loop
js_parse_postfix.br_b0:
    mov w8, #0
js_parse_postfix.br_bret:
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

js_parse_postfix.br_str:
    mov x0, x28    // lea rdi, [rsp + PF_ARGS]
    call val_to_int
    ldr x15, [x28, #400]    // cmp rax, [rsp + PF_OBJ + VAL_LEN]
    cmp x8, x15
    b.hs js_parse_postfix.loop
    ldr x1, [x28, #392]    // mov rsi, [rsp + PF_OBJ + VAL_DATA]
    add x1, x1, x8
    mov w2, #1
    mov x0, x19
    call vm_arena_strdup
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    mov x14, #1    // mov qword [r12 + VAL_LEN], 1
    str x14, [x21, #16]
    b js_parse_postfix.loop

// --- Member Access: obj.prop or obj.method(...) ---
js_parse_postfix.do_dot:
    add x0, x28, #384    // lea rdi, [rsp + PF_OBJ]
    mov x1, x21
    call val_copy
    mov x0, x19
    call js_lex_next
js_parse_postfix.dot_got_tok:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.eq js_parse_postfix.got_prop
    cmp w8, #50    // cmp eax, KW_LET
    b.lo js_parse_postfix.bad_dot
    cmp w8, #77    // cmp eax, KW_AWAIT
    b.ls js_parse_postfix.got_prop
    cmp w8, #100    // cmp eax, KW_DO
    b.lo js_parse_postfix.bad_dot
    cmp w8, #107    // cmp eax, KW_VOID
    b.ls js_parse_postfix.got_prop
js_parse_postfix.bad_dot:
    mov x0, x19
    adrp x1, err_unexpected
    add x1, x1, :lo12:err_unexpected
    call vm_set_error
    b js_parse_postfix.done

js_parse_postfix.got_prop:
    ldr x22, [x19, #72]    // mov r13, [rbx + VM_TOK_PTR]
    ldr x23, [x19, #80]    // mov r14, [rbx + VM_TOK_LEN]
    str x22, [x28, #432]    // mov [rsp + PF_MPTR], r13
    str x23, [x28, #440]    // mov [rsp + PF_MLEN], r14
    mov x0, x19
    call js_lex_next

    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    cmp w14, #4
    b.eq js_parse_postfix.do_method_call

// Property GET
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov x0, x21
    call val_set_null

    ldr w8, [x28, #384]    // mov eax, [rsp + PF_OBJ + VAL_TYPE]
    cmp w8, #6    // cmp eax, JVT_OBJ
    b.eq js_parse_postfix.get_obj_prop
    cmp w8, #4    // cmp eax, JVT_NODE
    b.eq js_parse_postfix.get_node_prop
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq js_parse_postfix.get_str_prop
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq js_parse_postfix.get_hobj_prop
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq js_parse_postfix.get_arr_prop
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq js_parse_postfix.get_fn_prop
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.eq js_parse_postfix.get_nfn_prop
    cmp w8, #16    // cmp eax, JVT_SYMBOL
    b.eq js_parse_postfix.get_sym_prop
    cmp w8, #10    // cmp eax, JVT_BYTES
    b.eq js_parse_postfix.get_bytes_prop
    cmp w8, #11    // cmp eax, JVT_CTX2D
    b.eq js_parse_postfix.get_ctx2d_prop
    cmp w8, #12    // cmp eax, JVT_WASM
    b.eq js_parse_postfix.get_wasm_prop
    cmp w8, #13    // cmp eax, JVT_WS
    b.eq js_parse_postfix.get_ws_prop
    cmp w8, #14    // cmp eax, JVT_WEBGL
    b.eq js_parse_postfix.get_webgl_prop
    cmp w8, #15    // cmp eax, JVT_AUDIOCTX
    b.eq js_parse_postfix.get_audioctx_prop
    b js_parse_postfix.loop

js_parse_postfix.get_fn_prop:
    ldr w24, [x28, #392]    // mov r15d, [rsp + PF_OBJ + VAL_DATA]
    mov w14, #13    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_FN_PROP
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
// Check .length / .name on JVT_FN first
    mov x0, x22
    mov x1, x23
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbz w8, js_parse_postfix.gfp_obj
    mov x13, #384    // imul rax, r15, FN_SIZE
    mul x8, x24, x13
    add x16, x19, x8    // mov eax, [rbx + VM_FUNCS_OFF + rax + FN_PARAM_COUNT]
    add x16, x16, #524288
    ldr w8, [x16, #548]
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.gfp_obj:
    mov x0, x19
    mov w1, w24
    call vm_get_fn_obj
    cmp w8, #0
    b.mi js_parse_postfix.get_nfn_prop
    mov x0, x19
    mov w1, w8
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call vm_hobj_get
    cbnz w8, js_parse_postfix.loop
js_parse_postfix.get_nfn_prop:
// Check .length on JVT_NATIVE_FN before Function.prototype
    ldr w14, [x28, #384]    // cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_NATIVE_FN
    cmp w14, #18
    b.ne js_parse_postfix.gnp_proto
    mov x0, x22
    mov x1, x23
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbz w8, js_parse_postfix.gnp_proto
    ldr w0, [x28, #392]    // mov edi, [rsp + PF_OBJ + VAL_DATA]
    call es_nfn_length
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.gnp_proto:
// Look up Function.prototype (call/apply/bind/toString)
    mov x0, x19
    ldr w1, [x19, #388]    // mov esi, [rbx + VM_PROTO_FN]
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call vm_hobj_get
    b js_parse_postfix.loop

js_parse_postfix.get_sym_prop:
    mov x0, x22
    mov x1, x23
    adrp x2, s_description_vm
    add x2, x2, :lo12:s_description_vm
    mov w3, #11
    call str_eq
    cbz w8, js_parse_postfix.loop
    mov x0, x19
    ldr w1, [x28, #392]    // mov esi, [rsp + PF_OBJ + VAL_DATA]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call es_symbol_desc
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
    b js_parse_postfix.loop

js_parse_postfix.get_ws_prop:
    mov x0, x19
    ldr w1, [x28, #392]    // mov esi, [rsp + PF_OBJ + VAL_DATA]
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call vm_ws_get_prop
    b js_parse_postfix.loop

js_parse_postfix.get_webgl_prop:
    mov x0, x22
    mov x1, x23
    mov x2, x21
    call vm_webgl_get_prop
    b js_parse_postfix.loop

js_parse_postfix.get_audioctx_prop:
    ldr x0, [x28, #392]    // mov rdi, [rsp + PF_OBJ + VAL_DATA]
    mov x1, x22
    mov x2, x23
    mov x3, x21
    call vm_audioctx_get_prop
    b js_parse_postfix.loop

js_parse_postfix.get_hobj_prop:
    ldr w24, [x28, #392]    // mov r15d, [rsp + PF_OBJ + VAL_DATA]
    mov w14, #5    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_OBJ_PROP
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
// Special dynamic properties: Map/Set .size and ArrayBuffer .byteLength
    cmp w24, #16384    // cmp r15d, VM_MAX_OBJS
    b.hs js_parse_postfix.loop
    mov x13, #3872    // imul rax, r15, HOBJ_SIZE
    mul x8, x24, x13
    add x4, x19, x8    // lea r8, [rbx + VM_OBJS_OFF + rax]
    add x4, x4, #4288512
    ldr w14, [x4, #4]    // test dword [r8 + HOBJ_FLAGS], OBJF_MAP | OBJF_SET
    tst w14, #0x300
    b.eq js_parse_postfix.ghp_ab
    str x4, [x28, #-8]!
    mov x0, x22
    mov x1, x23
    adrp x2, s_size
    add x2, x2, :lo12:s_size
    mov w3, #4
    call str_eq
    ldr x4, [x28], #8
    cbz w8, js_parse_postfix.ghp_ab
    ldr w8, [x4, #8]    // mov eax, [r8 + HOBJ_EXTRA]  ; keys/items arr_id
    lsl x8, x8, #5
    add x16, x19, x8    // mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w8, [x16, #3328]
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.ghp_ab:
    ldr w14, [x4, #4]    // test dword [r8 + HOBJ_FLAGS], OBJF_ARRAYBUF
    tst w14, #0x8000
    b.eq js_parse_postfix.ghp_norm
    str x4, [x28, #-8]!
    mov x0, x22
    mov x1, x23
    adrp x2, s_byteLength
    add x2, x2, :lo12:s_byteLength
    mov w3, #10
    call str_eq
    ldr x4, [x28], #8
    cbz w8, js_parse_postfix.ghp_norm
    ldr x8, [x4, #16]    // mov rax, [r8 + HOBJ_EXTRA2]
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.ghp_norm:
    mov x0, x19
    mov w1, w24
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call vm_hobj_get
// Restore VM_LAST_LV AFTER vm_hobj_get in case getter / Proxy trap clobbered it!
    mov w14, #5    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_OBJ_PROP
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    cbnz w8, js_parse_postfix.loop
// If this is the global window HOBJ, also resolve built-in globals (window.document, window.MessageChannel, etc.)!
    ldr w15, [x19, #372]    // cmp r15d, [rbx + VM_WINDOW_OBJ]
    cmp w24, w15
    b.ne js_parse_postfix.loop
    mov x0, x19
    mov x1, x22
    mov x2, x23
    mov x3, x21
    call vm_resolve_builtin
    b js_parse_postfix.loop

js_parse_postfix.get_arr_prop:
    mov x0, x22
    mov x1, x23
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbz w8, js_parse_postfix.gap_proto
    ldr w8, [x28, #392]    // mov eax, [rsp + PF_OBJ + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs js_parse_postfix.loop
    mov w14, #16    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_ARR_LEN
    str w14, [x19, #144]
    str w8, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], eax
    lsl x8, x8, #5
    add x16, x19, x8    // mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w8, [x16, #3328]
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.gap_proto:
// Look up Array.prototype (CRITICAL: `[].slice` in Preact!)
    mov x0, x19
    ldr w1, [x19, #380]    // mov esi, [rbx + VM_PROTO_ARR]
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call vm_hobj_get
    b js_parse_postfix.loop

js_parse_postfix.get_bytes_prop:
    mov x0, x22
    mov x1, x23
    adrp x2, s_byteLength
    add x2, x2, :lo12:s_byteLength
    mov w3, #10
    call str_eq
    cbz w8, js_parse_postfix.gbp_len
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    ldr x8, [x28, #400]    // mov rax, [rsp + PF_OBJ + VAL_LEN]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.gbp_len:
    mov x0, x22
    mov x1, x23
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbz w8, js_parse_postfix.loop
    ldr x8, [x28, #400]    // mov rax, [rsp + PF_OBJ + VAL_LEN]
    ldr w3, [x28, #388]    // mov ecx, [rsp + PF_OBJ + VAL_EXTRA]
    cmp w3, #1
    b.eq js_parse_postfix.gbp_sh2
    cmp w3, #3
    b.eq js_parse_postfix.gbp_sh2
    cmp w3, #2
    b.ne js_parse_postfix.gbp_st
    lsr x8, x8, #3
    b js_parse_postfix.gbp_st
js_parse_postfix.gbp_sh2:
    lsr x8, x8, #2
js_parse_postfix.gbp_st:
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

js_parse_postfix.get_str_prop:
    mov x0, x22
    mov x1, x23
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbz w8, js_parse_postfix.gsp_proto
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    ldr x8, [x28, #400]    // mov rax, [rsp + PF_OBJ + VAL_LEN]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.gsp_proto:
    mov x0, x19
    ldr w1, [x19, #384]    // mov esi, [rbx + VM_PROTO_STR]
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call vm_hobj_get
    b js_parse_postfix.loop

js_parse_postfix.get_ctx2d_prop:
    ldr w24, [x28, #392]    // mov r15d, [rsp + PF_OBJ + VAL_DATA]
    mov w14, #8    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_CTX2D_PROP
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    b js_parse_postfix.loop

js_parse_postfix.get_wasm_prop:
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    mov x0, x22
    mov x1, x23
    adrp x2, s_memory
    add x2, x2, :lo12:s_memory
    mov w3, #6
    call str_eq
    cbz w8, js_parse_postfix.loop
    ldr x0, [x28, #392]    // mov rdi, [rsp + PF_OBJ + VAL_DATA]
    cbz x0, js_parse_postfix.loop
    add x1, x28, #464    // lea rsi, [rsp + PF_L1]
    call wasm_get_memory
    cbz x8, js_parse_postfix.loop
    mov w14, #10    // mov dword [r12 + VAL_TYPE], JVT_BYTES
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
    b js_parse_postfix.loop

js_parse_postfix.get_obj_prop:
    ldr x8, [x28, #392]    // mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp x8, #1    // cmp rax, OBJ_DOCUMENT
    b.eq js_parse_postfix.get_doc_prop
    cmp x8, #3    // cmp rax, OBJ_STYLE
    b.eq js_parse_postfix.get_style_prop
    cmp x8, #68    // cmp rax, OBJ_DATASET
    b.eq js_parse_postfix.get_dataset_prop
    cmp x8, #5    // cmp rax, OBJ_MATH
    b.eq js_parse_postfix.get_math_prop
    cmp x8, #6    // cmp rax, OBJ_JSON
    b.eq js_parse_postfix.get_json_prop
    cmp x8, #16    // cmp rax, OBJ_LOCALSTORAGE
    b.eq js_parse_postfix.get_ls_prop
    b js_parse_postfix.get_obj_es
js_parse_postfix.get_json_prop:
    adrp x16, g_json_hobj
    ldr w24, [x16, :lo12:g_json_hobj]
    mov w14, #5    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_OBJ_PROP
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    mov x0, x19
    add x1, x28, #384    // lea rsi, [rsp + PF_OBJ]
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call es_get_obj_prop
    cbnz w8, js_parse_postfix.loop
    mov x0, x19
    mov w1, w24
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call vm_hobj_get
    b js_parse_postfix.loop
js_parse_postfix.get_dataset_prop:
    ldr w24, [x28, #388]    // mov r15d, [rsp + PF_OBJ + VAL_EXTRA]
    mov w14, #14    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_DATASET_PROP
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    mov x0, x19
    mov w1, w24
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call es_dataset_get
    b js_parse_postfix.loop
js_parse_postfix.get_obj_es:
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    mov x0, x19
    add x1, x28, #384    // lea rsi, [rsp + PF_OBJ]
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call es_get_obj_prop
    b js_parse_postfix.loop

js_parse_postfix.get_ls_prop:
    mov x0, x22
    mov x1, x23
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbz w8, js_parse_postfix.loop
    call vm_ls_get_length
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

js_parse_postfix.get_math_prop:
    adrp x16, g_math_hobj
    ldr w24, [x16, :lo12:g_math_hobj]
    mov w14, #5    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_OBJ_PROP
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    mov x0, x22
    mov x1, x23
    adrp x2, s_PI
    add x2, x2, :lo12:s_PI
    mov w3, #2
    call str_eq
    cbnz w8, js_parse_postfix.gmp_pi
    mov x0, x19
    add x1, x28, #384    // lea rsi, [rsp + PF_OBJ]
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call es_get_obj_prop
    cbnz w8, js_parse_postfix.loop
    mov x0, x19
    mov w1, w24
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call vm_hobj_get
    b js_parse_postfix.loop
js_parse_postfix.gmp_pi:
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    adrp x16, f64_pi
    ldr x8, [x16, :lo12:f64_pi]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

js_parse_postfix.get_doc_prop:
    mov x0, x22
    mov x1, x23
    adrp x2, s_title
    add x2, x2, :lo12:s_title
    mov w3, #5
    call str_eq
    cbz w8, js_parse_postfix.gd_body
    mov w14, #2    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_DOC_TITLE
    str w14, [x19, #144]
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    ldr x24, [x19]    // mov r15, [rbx + VM_DOC]
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    ldr x8, [x24, #56]    // mov rax, [r15 + DOC_TITLE_PTR]
    cbnz x8, js_parse_postfix.dt_ok
    adrp x8, s_sp
    add x8, x8, :lo12:s_sp
js_parse_postfix.dt_ok:
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    ldr w8, [x24, #64]    // mov eax, [r15 + DOC_TITLE_LEN]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
    b js_parse_postfix.loop
js_parse_postfix.gd_body:
    mov x0, x22
    mov x1, x23
    adrp x2, s_body
    add x2, x2, :lo12:s_body
    mov w3, #4
    call str_eq
    cbz w8, js_parse_postfix.gd_cookie
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    ldr x24, [x19]    // mov r15, [rbx + VM_DOC]
    ldr w8, [x24, #68]    // mov eax, [r15 + DOC_BODY_NODE]
    cmp w8, #0
    b.mi js_parse_postfix.loop
    mov w14, #4    // mov dword [r12 + VAL_TYPE], JVT_NODE
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.gd_cookie:
    mov x0, x22
    mov x1, x23
    adrp x2, s_cookie
    add x2, x2, :lo12:s_cookie
    mov w3, #6
    call str_eq
    cbz w8, js_parse_postfix.gd_es_prop
    mov w14, #9    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_DOC_COOKIE
    str w14, [x19, #144]
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    mov x0, x19
    add x1, x28, #456    // lea rsi, [rsp + PF_P1]
    add x2, x28, #464    // lea rdx, [rsp + PF_L1]
    call vm_get_cookie_host
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    mov w2, #0
    mov w3, #0
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    cbz x8, js_parse_postfix.gd_ck_call
    ldr x8, [x8, #112]    // mov rax, [rax + DOC_BASE_URL_PTR]
    cbz x8, js_parse_postfix.gd_ck_call
    add x2, x8, #272    // lea rdx, [rax + URL_PATH]
    ldr w3, [x8, #12]    // mov ecx, [rax + URL_PATH_LEN]
js_parse_postfix.gd_ck_call:
    add x4, x28, #520    // lea r8, [rsp + PF_SCRATCH]
    mov w5, #1023
    call http_cookie_get_path
    cmp x8, #0
    b.mi js_parse_postfix.gd_ck_empty
    mov x24, x8
    mov x0, x19
    add x1, x28, #520    // lea rsi, [rsp + PF_SCRATCH]
    mov x2, x24
    call vm_arena_strdup
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str x24, [x21, #16]    // mov [r12 + VAL_LEN], r15
    b js_parse_postfix.loop
js_parse_postfix.gd_ck_empty:
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    adrp x8, s_sp
    add x8, x8, :lo12:s_sp
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str xzr, [x21, #16]    // mov qword [r12 + VAL_LEN], 0
    b js_parse_postfix.loop
js_parse_postfix.gd_es_prop:
    mov w14, #15    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_DOC_EXPANDO
    str w14, [x19, #144]
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop
    mov x0, x19
    mov x1, x22
    mov x2, x23
    mov x3, x21
    call es_doc_get_prop
    b js_parse_postfix.loop

js_parse_postfix.get_style_prop:
    ldr w24, [x28, #388]    // mov r15d, [rsp + PF_OBJ + VAL_EXTRA]
    mov w14, #4    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_STYLE_PROP
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop

    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x8, [x4, #24]    // mov rax, [r8 + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    add x4, x8, x3

    mov x0, x22
    mov x1, x23
    adrp x2, s_js_display
    add x2, x2, :lo12:s_js_display
    mov w3, #7
    str x4, [x28, #-8]!
    call str_eq
    ldr x4, [x28], #8
    cbz w8, js_parse_postfix.gs_color
    ldrb w8, [x4, #56]    // movzx eax, byte [r8 + NODE_STYLE_DISPLAY]
    // cmp eax, DISPLAY_NONE
    cbz w8, js_parse_postfix.gd_none
    cmp w8, #1    // cmp eax, DISPLAY_BLOCK
    b.eq js_parse_postfix.gd_blk
    cmp w8, #2    // cmp eax, DISPLAY_INLINE
    b.eq js_parse_postfix.gd_inl
    cmp w8, #4    // cmp eax, DISPLAY_FLEX
    b.eq js_parse_postfix.gd_flex
    adrp x8, s_disp_ib
    add x8, x8, :lo12:s_disp_ib
    mov w3, #12
    b js_parse_postfix.gd_set
js_parse_postfix.gd_flex:
    adrp x8, s_disp_flex
    add x8, x8, :lo12:s_disp_flex
    mov w3, #4
    b js_parse_postfix.gd_set
js_parse_postfix.gd_none:
    adrp x8, s_disp_none
    add x8, x8, :lo12:s_disp_none
    mov w3, #4
    b js_parse_postfix.gd_set
js_parse_postfix.gd_blk:
    adrp x8, s_disp_block
    add x8, x8, :lo12:s_disp_block
    mov w3, #5
    b js_parse_postfix.gd_set
js_parse_postfix.gd_inl:
    adrp x8, s_disp_inline
    add x8, x8, :lo12:s_disp_inline
    mov w3, #6
js_parse_postfix.gd_set:
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str x3, [x21, #16]    // mov [r12 + VAL_LEN], rcx
    b js_parse_postfix.loop

js_parse_postfix.gs_color:
    mov x0, x22
    mov x1, x23
    adrp x2, s_js_color
    add x2, x2, :lo12:s_js_color
    mov w3, #5
    str x4, [x28, #-8]!
    call str_eq
    ldr x4, [x28], #8
    cbz w8, js_parse_postfix.gs_bg
    ldr w0, [x4, #48]    // mov edi, [r8 + NODE_STYLE_FG]
    and w0, w0, #0xffffff
    b js_parse_postfix.fmt_hex_col
js_parse_postfix.gs_bg:
    mov x0, x22
    mov x1, x23
    adrp x2, s_js_bgColor
    add x2, x2, :lo12:s_js_bgColor
    mov w3, #15
    str x4, [x28, #-8]!
    call str_eq
    ldr x4, [x28], #8
    cbz w8, js_parse_postfix.loop
    ldr w0, [x4, #52]    // mov edi, [r8 + NODE_STYLE_BG]
    and w0, w0, #0xffffff
js_parse_postfix.fmt_hex_col:
    mov w14, #35    // mov byte [rsp + PF_SCRATCH], '#'
    strb w14, [x28, #520]
    add x1, x28, #521    // lea rsi, [rsp + PF_SCRATCH + 1]
    mov w2, #6
    call u64_to_hex
    mov x0, x19
    add x1, x28, #520    // lea rsi, [rsp + PF_SCRATCH]
    mov w2, #7
    call vm_arena_strdup
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    mov x14, #7    // mov qword [r12 + VAL_LEN], 7
    str x14, [x21, #16]
    b js_parse_postfix.loop

js_parse_postfix.get_node_prop:
    ldr w24, [x28, #392]    // mov r15d, [rsp + PF_OBJ + VAL_DATA]
// el.style
    mov x0, x22
    mov x1, x23
    adrp x2, s_style
    add x2, x2, :lo12:s_style
    mov w3, #5
    call str_eq
    cbz w8, js_parse_postfix.gn_cl
    mov w14, #6    // mov dword [r12 + VAL_TYPE], JVT_OBJ
    str w14, [x21]
    str w24, [x21, #4]    // mov [r12 + VAL_EXTRA], r15d
    mov x14, #3    // mov qword [r12 + VAL_DATA], OBJ_STYLE
    str x14, [x21, #8]
    b js_parse_postfix.loop
js_parse_postfix.gn_cl:
// el.classList
    mov x0, x22
    mov x1, x23
    adrp x2, s_classList
    add x2, x2, :lo12:s_classList
    mov w3, #9
    call str_eq
    cbz w8, js_parse_postfix.gn_sr
    mov w14, #6    // mov dword [r12 + VAL_TYPE], JVT_OBJ
    str w14, [x21]
    str w24, [x21, #4]    // mov [r12 + VAL_EXTRA], r15d
    mov x14, #9    // mov qword [r12 + VAL_DATA], OBJ_CLASSLIST
    str x14, [x21, #8]
    b js_parse_postfix.loop
js_parse_postfix.gn_sr:
// el.shadowRoot
    mov x0, x22
    mov x1, x23
    adrp x2, s_shadowRoot
    add x2, x2, :lo12:s_shadowRoot
    mov w3, #10
    call str_eq
    cbz w8, js_parse_postfix.gn_lval
    mov x0, x19
    mov w1, w24
    call vm_get_shadow_root
    cmp w8, #0
    b.mi js_parse_postfix.loop
    mov w14, #4    // mov dword [r12 + VAL_TYPE], JVT_NODE
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

js_parse_postfix.gn_lval:
    mov w14, #3    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NODE_PROP
    str w14, [x19, #144]
    str w24, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r15d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop

    mov x0, x22
    mov x1, x23
    adrp x2, s_textContent
    add x2, x2, :lo12:s_textContent
    mov w3, #11
    call str_eq
    cbz w8, js_parse_postfix.gn_inner
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    add x2, x28, #520    // lea rdx, [rsp + PF_SCRATCH]
    mov w3, #1024
    call dom_get_text_content
    str x8, [x28, #-8]!
    mov x0, x19
    add x1, x28, #528    // lea rsi, [rsp + PF_SCRATCH + 8]
    mov x2, x8
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str x3, [x21, #16]    // mov [r12 + VAL_LEN], rcx
    b js_parse_postfix.loop

js_parse_postfix.gn_inner:
    mov x0, x22
    mov x1, x23
    adrp x2, s_innerHTML
    add x2, x2, :lo12:s_innerHTML
    mov w3, #9
    call str_eq
    cbz w8, js_parse_postfix.gn_value
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    add x2, x28, #520    // lea rdx, [rsp + PF_SCRATCH]
    mov w3, #1024
    call dom_get_outer_html
    str x8, [x28, #-8]!
    mov x0, x19
    add x1, x28, #528    // lea rsi, [rsp + PF_SCRATCH + 8]
    mov x2, x8
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str x3, [x21, #16]    // mov [r12 + VAL_LEN], rcx
    b js_parse_postfix.loop

js_parse_postfix.gn_value:
    mov x0, x22
    mov x1, x23
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    call str_eq
    cbz w8, js_parse_postfix.gn_id
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x8, [x4, #24]    // mov rax, [r8 + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    add x16, x8, x3    // mov rdx, [rax + rcx + NODE_INPUT_BUF]
    ldr x2, [x16, #108]
    cbz x2, js_parse_postfix.gn_val_attr
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x2, [x21, #8]    // mov [r12 + VAL_DATA], rdx
    add x16, x8, x3    // mov eax, [rax + rcx + NODE_INPUT_LEN]
    ldr w8, [x16, #116]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
    b js_parse_postfix.loop
js_parse_postfix.gn_val_attr:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    add x4, x28, #456    // lea r8, [rsp + PF_P1]
    add x5, x28, #464    // lea r9, [rsp + PF_L1]
    call dom_get_attr
    cbz w8, js_parse_postfix.loop
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
    b js_parse_postfix.loop

js_parse_postfix.gn_id:
    mov x0, x22
    mov x1, x23
    adrp x2, s_id
    add x2, x2, :lo12:s_id
    mov w3, #2
    call str_eq
    cbz w8, js_parse_postfix.gn_cls
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    adrp x2, s_id
    add x2, x2, :lo12:s_id
    mov w3, #2
    add x4, x28, #456    // lea r8, [rsp + PF_P1]
    add x5, x28, #464    // lea r9, [rsp + PF_L1]
    call dom_get_attr
    cbz w8, js_parse_postfix.loop
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
    b js_parse_postfix.loop

js_parse_postfix.gn_cls:
    mov x0, x22
    mov x1, x23
    adrp x2, s_className
    add x2, x2, :lo12:s_className
    mov w3, #9
    call str_eq
    cbz w8, js_parse_postfix.gn_wh
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    adrp x2, s_class
    add x2, x2, :lo12:s_class
    mov w3, #5
    add x4, x28, #456    // lea r8, [rsp + PF_P1]
    add x5, x28, #464    // lea r9, [rsp + PF_L1]
    call dom_get_attr
    cbz w8, js_parse_postfix.loop
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    ldr x8, [x28, #464]    // mov rax, [rsp + PF_L1]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
    b js_parse_postfix.loop

js_parse_postfix.gn_wh:
// canvasEl.width / canvasEl.height
    mov x0, x22
    mov x1, x23
    adrp x2, s_width
    add x2, x2, :lo12:s_width
    mov w3, #5
    call str_eq
    cbz w8, js_parse_postfix.gn_h
    mov w4, #300
    b js_parse_postfix.gn_ai_chk
js_parse_postfix.gn_h:
    mov x0, x22
    mov x1, x23
    adrp x2, s_height
    add x2, x2, :lo12:s_height
    mov w3, #6
    call str_eq
    cbz w8, js_parse_postfix.gn_es_dom
    mov w4, #150
js_parse_postfix.gn_ai_chk:
    str x4, [x28, #-8]!
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    mov x2, x22
    mov x3, x23
    add x4, x28, #464    // lea r8, [rsp + 8 + PF_P1]
    add x5, x28, #472    // lea r9, [rsp + 8 + PF_L1]
    call dom_get_attr
    ldr x4, [x28], #8
    cbz w8, js_parse_postfix.gn_ai_def
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    add x2, x28, #472    // lea rdx, [rsp + PF_P2]
    call dec_to_i64
    cbz x8, js_parse_postfix.gn_ai_def
    ldr x4, [x28, #472]    // mov r8, [rsp + PF_P2]
js_parse_postfix.gn_ai_def:
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x4, [x21, #8]    // mov [r12 + VAL_DATA], r8
    b js_parse_postfix.loop
js_parse_postfix.gn_es_dom:
    mov x0, x19
    mov w1, w24
    mov x2, x22
    mov x3, x23
    mov x4, x21
    call es_dom_get_prop
    b js_parse_postfix.loop

// --- Method Call: obj.method(args...) ---
js_parse_postfix.do_method_call:
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov x0, x21
    call val_set_null
    call js_parse_postfix.parse_arg_list
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_postfix.done
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop

    ldr x22, [x28, #432]    // mov r13, [rsp + PF_MPTR]
    ldr x23, [x28, #440]    // mov r14, [rsp + PF_MLEN]
    ldr w8, [x28, #384]    // mov eax, [rsp + PF_OBJ + VAL_TYPE]
    cmp w8, #6    // cmp eax, JVT_OBJ
    b.eq js_parse_postfix.mc_obj
    cmp w8, #4    // cmp eax, JVT_NODE
    b.eq js_parse_postfix.mc_node
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq js_parse_postfix.mc_str
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq js_parse_postfix.mc_arr
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq js_parse_postfix.mc_fn
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.eq js_parse_postfix.mc_fn
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq js_parse_postfix.mc_num
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq js_parse_postfix.mc_num
    cmp w8, #17    // cmp eax, JVT_BIGINT
    b.eq js_parse_postfix.mc_num
    cmp w8, #10    // cmp eax, JVT_BYTES
    b.eq js_parse_postfix.mc_bytes
    cmp w8, #11    // cmp eax, JVT_CTX2D
    b.eq js_parse_postfix.mc_ctx2d
    cmp w8, #12    // cmp eax, JVT_WASM
    b.eq js_parse_postfix.mc_wasm
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq js_parse_postfix.mc_hobj
    cmp w8, #13    // cmp eax, JVT_WS
    b.eq js_parse_postfix.mc_ws
    cmp w8, #14    // cmp eax, JVT_WEBGL
    b.eq js_parse_postfix.mc_webgl
    cmp w8, #15    // cmp eax, JVT_AUDIOCTX
    b.eq js_parse_postfix.mc_audioctx
    b js_parse_postfix.loop

js_parse_postfix.mc_fn:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_fn_method
    b js_parse_postfix.loop

js_parse_postfix.mc_num:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_num_method
    b js_parse_postfix.loop

js_parse_postfix.mc_ws:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_ws
    b js_parse_postfix.loop

js_parse_postfix.mc_webgl:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_webgl
    b js_parse_postfix.loop

js_parse_postfix.mc_audioctx:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_audioctx
    b js_parse_postfix.loop

js_parse_postfix.mc_str:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_str
    b js_parse_postfix.loop

js_parse_postfix.mc_arr:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_arr
    b js_parse_postfix.loop

js_parse_postfix.mc_ctx2d:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_ctx2d
    b js_parse_postfix.loop

js_parse_postfix.mc_wasm:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_wasm
    b js_parse_postfix.loop

js_parse_postfix.mc_hobj:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_hobj_method
    b js_parse_postfix.loop

js_parse_postfix.mc_bytes:
// bytes.subarray(start, end)
    mov x0, x22
    mov x1, x23
    adrp x2, s_subarray
    add x2, x2, :lo12:s_subarray
    mov w3, #8
    call str_eq
    cbnz w8, js_parse_postfix.bs_sub
// Allow .then(fn) directly on JVT_BYTES (e.g. resp.arrayBuffer().then(buf => ...))!
    mov x0, x22
    mov x1, x23
    adrp x2, s_then
    add x2, x2, :lo12:s_then
    mov w3, #4
    call str_eq
    cbz w8, js_parse_postfix.loop
    sub x28, x28, #32
    mov x0, x19
    add x1, x28, #416    // lea rsi, [rsp + 32 + PF_OBJ]
    mov x2, x28
    call vm_promise_wrap
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    add x28, x28, #32
    mov x0, x19
    mov x2, x28
    mov x3, x21
    mov w4, #0
    call vm_promise_then_catch
    b js_parse_postfix.loop
js_parse_postfix.bs_sub:
    ldr x4, [x28, #400]    // mov r8, [rsp + PF_OBJ + VAL_LEN]
    mov w5, #0
    mov x9, x4
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.bs_ok
    stp x9, x4, [x28, #-16]!
    add x0, x28, #16    // lea rdi, [rsp + 16 + PF_ARGS]
    call val_to_int
    ldp x9, x4, [x28], #16
    mov x5, x8
    cmp x5, #0
    b.pl js_parse_postfix.bs_a
    mov w5, #0
js_parse_postfix.bs_a:
    cmp x5, x4
    csel x5, x4, x5, hi
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 2
    cmp x14, #2
    b.lo js_parse_postfix.bs_ok
    stp x5, x4, [x28, #-16]!
    add x0, x28, #40    // lea rdi, [rsp + 16 + PF_ARGS + VAL_SIZE]
    call val_to_int
    ldp x5, x4, [x28], #16
    mov x9, x8
    cmp x9, #0
    b.pl js_parse_postfix.bs_b
    mov w9, #0
js_parse_postfix.bs_b:
    cmp x9, x4
    csel x9, x4, x9, hi
js_parse_postfix.bs_ok:
    subs x9, x9, x5
    b.pl js_parse_postfix.bs_l
    mov w9, #0
js_parse_postfix.bs_l:
    mov w14, #10    // mov dword [r12 + VAL_TYPE], JVT_BYTES
    str w14, [x21]
    ldr x8, [x28, #392]    // mov rax, [rsp + PF_OBJ + VAL_DATA]
    add x8, x8, x5
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str x9, [x21, #16]    // mov [r12 + VAL_LEN], r10
    b js_parse_postfix.loop

js_parse_postfix.mc_obj:
    ldr x8, [x28, #392]    // mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp x8, #2    // cmp rax, OBJ_CONSOLE
    b.eq js_parse_postfix.mc_console
    cmp x8, #1    // cmp rax, OBJ_DOCUMENT
    b.eq js_parse_postfix.mc_document
    cmp x8, #7    // cmp rax, OBJ_WINDOW
    b.eq js_parse_postfix.mc_window
    cmp x8, #3    // cmp rax, OBJ_STYLE
    b.eq js_parse_postfix.mc_style
    cmp x8, #5    // cmp rax, OBJ_MATH
    b.eq js_parse_postfix.mc_math
    cmp x8, #6    // cmp rax, OBJ_JSON
    b.eq js_parse_postfix.mc_json
    cmp x8, #8    // cmp rax, OBJ_WASM_NS
    b.eq js_parse_postfix.mc_wasm_ns
    cmp x8, #9    // cmp rax, OBJ_CLASSLIST
    b.eq js_parse_postfix.mc_classlist
    cmp x8, #16    // cmp rax, OBJ_LOCALSTORAGE
    b.eq js_parse_postfix.mc_localstorage
    cmp x8, #21    // cmp rax, OBJ_PROMISE_CTOR
    b.eq js_parse_postfix.mc_promise_ns
    cmp x8, #34    // cmp rax, OBJ_OBJECT_NS
    b.eq js_parse_postfix.mc_object_ns
    cmp x8, #35    // cmp rax, OBJ_ARRAY_NS
    b.eq js_parse_postfix.mc_array_ns
// Phase 6 ES2022+ namespaces (Symbol, Reflect, String, Number, Date, performance, history, sessionStorage, SW, caches, indexedDB)
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_ns_method
    b js_parse_postfix.loop

js_parse_postfix.mc_style:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_style_method
    b js_parse_postfix.loop

js_parse_postfix.mc_promise_ns:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_ns_method
    cbnz w8, js_parse_postfix.loop
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_promise_ns
    b js_parse_postfix.loop

js_parse_postfix.mc_object_ns:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_ns_method
    cbnz w8, js_parse_postfix.loop
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_object_ns
    b js_parse_postfix.loop

js_parse_postfix.mc_array_ns:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_ns_method
    cbnz w8, js_parse_postfix.loop
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_array_ns
    b js_parse_postfix.loop

js_parse_postfix.mc_localstorage:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_localstorage
    b js_parse_postfix.loop

js_parse_postfix.mc_math:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_ns_method
    cbnz w8, js_parse_postfix.loop
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_math
    b js_parse_postfix.loop

js_parse_postfix.mc_classlist:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_classlist
    b js_parse_postfix.loop

js_parse_postfix.mc_json:
    mov x0, x22
    mov x1, x23
    adrp x2, s_parse
    add x2, x2, :lo12:s_parse
    mov w3, #5
    call str_eq
    cbz w8, js_parse_postfix.mc_jstr
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    mov x0, x19
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    ldr x2, [x28, #464]    // mov rdx, [rsp + PF_L1]
    mov x3, x21
    call json_parse_str
    b js_parse_postfix.loop
js_parse_postfix.mc_jstr:
    mov x0, x22
    mov x1, x23
    adrp x2, s_stringify
    add x2, x2, :lo12:s_stringify
    mov w3, #9
    call str_eq
    cbz w8, js_parse_postfix.loop
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    mov x2, x21
    call json_stringify_val
    b js_parse_postfix.loop

js_parse_postfix.mc_wasm_ns:
    mov x0, x22
    mov x1, x23
    adrp x2, s_instantiate
    add x2, x2, :lo12:s_instantiate
    mov w3, #11
    call str_eq
    cbz w8, js_parse_postfix.loop
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_wasm_inst
    b js_parse_postfix.loop

js_parse_postfix.mc_console:
    mov x0, x22
    mov x1, x23
    adrp x2, s_log
    add x2, x2, :lo12:s_log
    mov w3, #3
    call str_eq
    cbnz w8, js_parse_postfix.cl_start
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_ns_method
    b js_parse_postfix.loop
js_parse_postfix.cl_start:
    mov w24, #0
js_parse_postfix.cl_loop:
    ldr x15, [x28, #448]    // cmp r15, [rsp + PF_ARGC]
    cmp x24, x15
    b.hs js_parse_postfix.cl_nl
    cbz w24, js_parse_postfix.cl_no_sp
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, s_sp
    add x1, x1, :lo12:s_sp
    mov w2, #1
    call sys_write_all
js_parse_postfix.cl_no_sp:
    mov x13, #24    // imul rax, r15, VAL_SIZE
    mul x8, x24, x13
    mov x0, x19
    add x1, x28, x8    // lea rsi, [rsp + PF_ARGS + rax]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    mov w0, #2    // mov edi, STDERR_FD
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    ldr x2, [x28, #464]    // mov rdx, [rsp + PF_L1]
    call sys_write_all
    add w24, w24, #1
    b js_parse_postfix.cl_loop
js_parse_postfix.cl_nl:
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, s_nl
    add x1, x1, :lo12:s_nl
    mov w2, #1
    call sys_write_all
    b js_parse_postfix.loop

js_parse_postfix.mc_window:
// window.addEventListener("keydown"|"keyup", fn)
    mov x0, x22
    mov x1, x23
    adrp x2, s_addEventListener
    add x2, x2, :lo12:s_addEventListener
    mov w3, #16
    call str_eq
    cbz w8, js_parse_postfix.loop
js_parse_postfix.reg_key_lst:
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 2
    cmp x14, #2
    b.lo js_parse_postfix.loop
    ldr w14, [x28, #24]    // cmp dword [rsp + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne js_parse_postfix.loop
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    adrp x2, s_keydown
    add x2, x2, :lo12:s_keydown
    mov w3, #7
    call str_eq_ci
    mov w24, #1
    cbnz w8, js_parse_postfix.rkl_add
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    adrp x2, s_keyup
    add x2, x2, :lo12:s_keyup
    mov w3, #5
    call str_eq_ci
    cbz w8, js_parse_postfix.loop
    mov w24, #2
js_parse_postfix.rkl_add:
    ldr w8, [x19, #268]    // mov eax, [rbx + VM_KEY_LST_CNT]
    cmp w8, #16    // cmp eax, VM_MAX_KEY_LSTS
    b.hs js_parse_postfix.loop
    ldr w14, [x19, #268]    // inc dword [rbx + VM_KEY_LST_CNT]
    add w14, w14, #1
    str w14, [x19, #268]
    add x3, x19, x8, lsl #3    // lea rcx, [rbx + VM_KEY_LSTS_OFF + rax * 8]
    add x3, x3, #3670016
    add x3, x3, #1024
    str w24, [x3]    // mov [rcx + KLST_TYPE], r15d
    ldr w2, [x28, #32]    // mov edx, [rsp + PF_ARGS + VAL_SIZE + VAL_DATA]
    str w2, [x3, #4]    // mov [rcx + KLST_FN_IDX], edx
    b js_parse_postfix.loop

js_parse_postfix.mc_document:
// document.addEventListener(type, fn, opts) -> register both key & generalized DOM event listener!
    mov x0, x22
    mov x1, x23
    adrp x2, s_addEventListener
    add x2, x2, :lo12:s_addEventListener
    mov w3, #16
    call str_eq
    cbz w8, js_parse_postfix.mc_doc_es_first
    mov x0, x19
    mov w1, #-1    // document
    mov x2, x28
    call es_add_ev_listener
    b js_parse_postfix.reg_key_lst
js_parse_postfix.mc_doc_es_first:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_doc_method
    cbnz w8, js_parse_postfix.loop

    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str

// document.getElementById
    mov x0, x22
    mov x1, x23
    adrp x2, s_getElementById
    add x2, x2, :lo12:s_getElementById
    mov w3, #14
    call str_eq
    cbz w8, js_parse_postfix.mc_qsel
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    ldr x2, [x28, #464]    // mov rdx, [rsp + PF_L1]
    call dom_get_by_id
    cmp x8, #0
    b.mi js_parse_postfix.loop
    mov w14, #4    // mov dword [r12 + VAL_TYPE], JVT_NODE
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

js_parse_postfix.mc_qsel:
    mov x0, x22
    mov x1, x23
    adrp x2, s_querySelector
    add x2, x2, :lo12:s_querySelector
    mov w3, #13
    call str_eq
    cbz w8, js_parse_postfix.mc_qsel_all
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    ldr x2, [x28, #464]    // mov rdx, [rsp + PF_L1]
    add x3, x28, #520    // lea rcx, [rsp + PF_SCRATCH]
    mov w4, #1
    call es_qsa_split
    cmp x8, #0
    b.le js_parse_postfix.loop
    ldr w8, [x28, #520]    // mov eax, [rsp + PF_SCRATCH]
    mov w14, #4    // mov dword [r12 + VAL_TYPE], JVT_NODE
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

js_parse_postfix.mc_qsel_all:
    mov x0, x22
    mov x1, x23
    adrp x2, s_querySelectorAll
    add x2, x2, :lo12:s_querySelectorAll
    mov w3, #16
    call str_eq
    cbz w8, js_parse_postfix.mc_create_el
// Allocate temporary 256 KB buffer (65,536 node IDs) so large DOMs (>256 matches) never truncate
    mov w0, #0x40000
    call mem_alloc_pages
    mov x22, x8    // temp_buf (or 0 on OOM -> fallback to PF_SCRATCH)
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    ldr x2, [x28, #464]    // mov rdx, [rsp + PF_L1]
    cbz x22, js_parse_postfix.qsa_fallback_buf
    mov x3, x22
    mov w4, #0x10000
    b js_parse_postfix.qsa_call_split
js_parse_postfix.qsa_fallback_buf:
    add x3, x28, #520    // lea rcx, [rsp + PF_SCRATCH]
    mov w4, #256
js_parse_postfix.qsa_call_split:
    call es_qsa_split
    mov x24, x8    // match count
    mov x0, x19
    mov w1, w24
    call vm_harr_new
    cmp w8, #0
    b.mi js_parse_postfix.qsa_cleanup
    mov w23, w8    // arr_id
    mov w14, #9    // mov dword [r12 + VAL_TYPE], JVT_ARR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    mov w3, #0
js_parse_postfix.qsa_l:
    cmp x3, x24
    b.hs js_parse_postfix.qsa_cleanup
    str x3, [x28, #-8]!
    cbz x22, js_parse_postfix.qsa_load_fb
    ldr w8, [x22, x3, lsl #2]
    b js_parse_postfix.qsa_do_push
js_parse_postfix.qsa_load_fb:
    add x16, x28, x3, lsl #2    // mov eax, [rsp + 8 + PF_SCRATCH + rcx * 4]
    ldr w8, [x16, #528]
js_parse_postfix.qsa_do_push:
    sub x28, x28, #32
    mov w14, #4    // mov dword [rsp + VAL_TYPE], JVT_NODE
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    ldr x3, [x28], #8
    add x3, x3, #1
    b js_parse_postfix.qsa_l
js_parse_postfix.qsa_cleanup:
    cbz x22, js_parse_postfix.loop
    mov x0, x22
    mov w1, #0x40000
    call mem_free_pages
    b js_parse_postfix.loop

js_parse_postfix.mc_create_el:
    mov x0, x22
    mov x1, x23
    adrp x2, s_createElement
    add x2, x2, :lo12:s_createElement
    mov w3, #13
    call str_eq
    cbz w8, js_parse_postfix.loop
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    call dom_tag_from_name
    mov w23, w8    // tag_id
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, #1    // mov esi, NODE_ELEMENT
    mov w2, w23
    call dom_create_node
    cmp x8, #0
    b.mi js_parse_postfix.loop
    mov x24, x8    // new node_idx
// If TAG_UNKNOWN (e.g. custom element <my-player>), store lowercase tag name in NODE_TEXT_PTR/LEN
    cmp w23, #56    // cmp r14d, TAG_UNKNOWN
    b.ne js_parse_postfix.ce_el_done
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    // lea rdi, [rdi + DOC_ARENA]
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    ldr x2, [x28, #464]    // mov rdx, [rsp + PF_L1]
    call arena_strdup
    cbz x8, js_parse_postfix.ce_el_done
    ldr x3, [x28, #464]    // mov rcx, [rsp + PF_L1]
    mov w4, #0
js_parse_postfix.ce_el_lc:
    cmp x4, x3
    b.hs js_parse_postfix.ce_el_st
    ldrb w2, [x8, x4]
    and w14, w2, #0xff
    cmp w14, #65
    b.lo js_parse_postfix.ce_el_lcn
    and w14, w2, #0xff
    cmp w14, #90
    b.hi js_parse_postfix.ce_el_lcn
    orr w14, w2, #0x20
    bfi x2, x14, #0, #8
    strb w2, [x8, x4]
js_parse_postfix.ce_el_lcn:
    add x4, x4, #1
    b js_parse_postfix.ce_el_lc
js_parse_postfix.ce_el_st:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr x2, [x0, #24]    // mov rdx, [rdi + DOC_NODES_PTR]
    mov x4, x24
    lsl x4, x4, #7
    add x16, x2, x4    // mov [rdx + r8 + NODE_TEXT_PTR], rax
    str x8, [x16, #24]
    add x16, x2, x4    // mov [rdx + r8 + NODE_TEXT_LEN], ecx
    str w3, [x16, #32]
    mov x0, x19
    mov w1, w24
    call es_ce_upgrade_if_defined
js_parse_postfix.ce_el_done:
    mov w14, #4    // mov dword [r12 + VAL_TYPE], JVT_NODE
    str w14, [x21]
    str x24, [x21, #8]    // mov [r12 + VAL_DATA], r15
    b js_parse_postfix.loop

js_parse_postfix.mc_node:
    ldr w24, [x28, #392]    // mov r15d, [rsp + PF_OBJ + VAL_DATA]
// appendChild(child)
    mov x0, x22
    mov x1, x23
    adrp x2, s_appendChild
    add x2, x2, :lo12:s_appendChild
    mov w3, #11
    call str_eq
    cbz w8, js_parse_postfix.mc_remchild
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    ldr w14, [x28]    // cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne js_parse_postfix.loop
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    ldr w2, [x28, #8]    // mov edx, [rsp + PF_ARGS + VAL_DATA]
    call dom_append_child
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + PF_ARGS + VAL_DATA]
    call es_ce_on_connect
    mov x0, x19
    mov w1, w24
    adrp x2, s_childList
    add x2, x2, :lo12:s_childList
    mov w3, #9
    call vm_notify_mutation
    mov x0, x21
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    call val_copy
    b js_parse_postfix.loop

js_parse_postfix.mc_remchild:
    mov x0, x22
    mov x1, x23
    adrp x2, s_removeChild
    add x2, x2, :lo12:s_removeChild
    mov w3, #11
    call str_eq
    cbz w8, js_parse_postfix.mc_getctx
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    ldr w14, [x28]    // cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne js_parse_postfix.loop
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    ldr w2, [x28, #8]    // mov edx, [rsp + PF_ARGS + VAL_DATA]
    call dom_remove_child
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + PF_ARGS + VAL_DATA]
    call es_ce_on_disconnect
    mov x0, x19
    mov w1, w24
    adrp x2, s_childList
    add x2, x2, :lo12:s_childList
    mov w3, #9
    call vm_notify_mutation
    mov x0, x21
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    call val_copy
    b js_parse_postfix.loop

js_parse_postfix.mc_getctx:
// canvasEl.getContext("2d" | "webgl" | "experimental-webgl")
    mov x0, x22
    mov x1, x23
    adrp x2, s_getContext
    add x2, x2, :lo12:s_getContext
    mov w3, #10
    call str_eq
    cbz w8, js_parse_postfix.mc_setattr
// Check if arg0 requests WebGL
    mov w23, #0    // r14d = is_webgl (0=2d, 1=webgl)
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.gc_find
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    adrp x2, s_webgl
    add x2, x2, :lo12:s_webgl
    mov w3, #5
    call str_eq_ci
    cbnz w8, js_parse_postfix.gc_is_gl
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    adrp x2, s_exp_webgl
    add x2, x2, :lo12:s_exp_webgl
    mov w3, #18
    call str_eq_ci
    cbnz w8, js_parse_postfix.gc_is_gl
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    adrp x2, s_webgpu
    add x2, x2, :lo12:s_webgpu
    mov w3, #6
    call str_eq_ci
    cbz w8, js_parse_postfix.gc_find
    mov w23, #2
    b js_parse_postfix.gc_find
js_parse_postfix.gc_is_gl:
    mov w23, #1
js_parse_postfix.gc_find:
    mov w0, w24
    call canvas_find_by_node
    cmp x8, #0
    b.pl js_parse_postfix.gc_have
// Parse width & height attrs (default 300x150)
    mov x14, #300    // mov qword [rsp + PF_P2], 300
    str x14, [x28, #472]
    mov x14, #150    // mov qword [rsp + PF_L2], 150
    str x14, [x28, #480]
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    adrp x2, s_width
    add x2, x2, :lo12:s_width
    mov w3, #5
    add x4, x28, #456    // lea r8, [rsp + PF_P1]
    add x5, x28, #464    // lea r9, [rsp + PF_L1]
    call dom_get_attr
    cbz w8, js_parse_postfix.gc_h
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    add x2, x28, #472    // lea rdx, [rsp + PF_P2]
    call dec_to_i64
js_parse_postfix.gc_h:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    adrp x2, s_height
    add x2, x2, :lo12:s_height
    mov w3, #6
    add x4, x28, #456    // lea r8, [rsp + PF_P1]
    add x5, x28, #464    // lea r9, [rsp + PF_L1]
    call dom_get_attr
    cbz w8, js_parse_postfix.gc_mk
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    ldr x1, [x28, #464]    // mov rsi, [rsp + PF_L1]
    add x2, x28, #480    // lea rdx, [rsp + PF_L2]
    call dec_to_i64
js_parse_postfix.gc_mk:
    ldr x1, [x28, #472]    // mov rsi, [rsp + PF_P2]
    cmp x1, #1
    b.ge js_parse_postfix.gc_w1
    mov w1, #300
js_parse_postfix.gc_w1:
    cmp x1, #2048
    b.ls js_parse_postfix.gc_w2
    mov w1, #2048
js_parse_postfix.gc_w2:
    ldr x2, [x28, #480]    // mov rdx, [rsp + PF_L2]
    cmp x2, #1
    b.ge js_parse_postfix.gc_h1
    mov w2, #150
js_parse_postfix.gc_h1:
    cmp x2, #2048
    b.ls js_parse_postfix.gc_h2
    mov w2, #2048
js_parse_postfix.gc_h2:
    mov w0, w24
    call canvas_create
    cmp x8, #0
    b.mi js_parse_postfix.loop
js_parse_postfix.gc_have:
    cmp w23, #2
    b.eq js_parse_postfix.gc_ret_webgpu
    cbnz w23, js_parse_postfix.gc_ret_webgl
    mov w14, #11    // mov dword [r12 + VAL_TYPE], JVT_CTX2D
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop
js_parse_postfix.gc_ret_webgpu:
    mov x0, x19
    mov w1, w8
    mov x2, x21
    call es_webgpu_make_ctx
    b js_parse_postfix.loop
js_parse_postfix.gc_ret_webgl:
    mov x24, x8    // canvas_idx
    mov x0, x24
    mov w1, #0
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call canvas_get_info
    mov w0, w24
    ldr w1, [x28, #456]    // mov esi, [rsp + PF_P1]
    ldr w2, [x28, #464]    // mov edx, [rsp + PF_L1]
    call webgl_init_canvas
    adrp x3, g_webgl_clear_col
    add x3, x3, :lo12:g_webgl_clear_col
    mov w14, #0xff000000
    str w14, [x3, x24, lsl #2]
    mov w14, #14    // mov dword [r12 + VAL_TYPE], JVT_WEBGL
    str w14, [x21]
    str x24, [x21, #8]    // mov [r12 + VAL_DATA], r15
    b js_parse_postfix.loop

js_parse_postfix.mc_setattr:
    mov x0, x22
    mov x1, x23
    adrp x2, s_setAttribute
    add x2, x2, :lo12:s_setAttribute
    mov w3, #12
    call str_eq
    cbz w8, js_parse_postfix.mc_getattr
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 2
    cmp x14, #2
    b.lo js_parse_postfix.loop
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    mov x0, x19
    add x1, x28, #24    // lea rsi, [rsp + PF_ARGS + VAL_SIZE]
    add x2, x28, #472    // lea rdx, [rsp + PF_P2]
    add x3, x28, #480    // lea rcx, [rsp + PF_L2]
    call val_to_str
// Capture previous attribute value for Custom Elements attributeChangedCallback
    sub x28, x28, #32
    str xzr, [x28]
    str xzr, [x28, #8]
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    ldr x2, [x28, #488]    // mov rdx, [rsp + 32 + PF_P1]
    ldr x3, [x28, #496]    // mov rcx, [rsp + 32 + PF_L1]
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    str w8, [x28, #16]    // had_old
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    ldr x2, [x28, #488]    // mov rdx, [rsp + 32 + PF_P1]
    ldr x3, [x28, #496]    // mov rcx, [rsp + 32 + PF_L1]
    ldr x4, [x28, #504]    // mov r8, [rsp + 32 + PF_P2]
    ldr x5, [x28, #512]    // mov r9, [rsp + 32 + PF_L2]
    call dom_set_attr
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
// Fire Custom Element attributeChangedCallback if registered
    mov x0, x19
    mov w1, w24
    ldr x2, [x28, #488]    // mov rdx, [rsp + 32 + PF_P1]
    ldr x3, [x28, #496]    // mov rcx, [rsp + 32 + PF_L1]
    ldr x4, [x28]
    ldr x5, [x28, #8]
    ldr w14, [x28, #16]
    cbnz w14, js_parse_postfix.sa_old_ok
    mov w4, #0
    mov w5, #0
js_parse_postfix.sa_old_ok:
    ldr x14, [x28, #512]    // push qword [rsp + 32 + PF_L2]
    str x14, [x28, #-8]!
    ldr x14, [x28, #512]    // push qword [rsp + 40 + PF_P2]
    str x14, [x28, #-8]!
    call es_ce_on_attr
    add x28, x28, #16
// If setting "src" on <video>/<audio>, check MSE blob:assemblium/<id> binding!
    ldr x0, [x28, #488]    // mov rdi, [rsp + 32 + PF_P1]
    ldr x1, [x28, #496]    // mov rsi, [rsp + 32 + PF_L1]
    adrp x2, s_src
    add x2, x2, :lo12:s_src
    mov w3, #3
    call str_eq_ci
    cbz w8, js_parse_postfix.sa_mut
    mov x0, x19
    mov w1, w24
    ldr x2, [x28, #504]    // mov rdx, [rsp + 32 + PF_P2]
    ldr x3, [x28, #512]    // mov rcx, [rsp + 32 + PF_L2]
    call es_mse_on_video_src
js_parse_postfix.sa_mut:
    add x28, x28, #32
    mov x0, x19
    mov w1, w24
    adrp x2, s_attributes
    add x2, x2, :lo12:s_attributes
    mov w3, #10
    call vm_notify_mutation
    b js_parse_postfix.loop

js_parse_postfix.mc_getattr:
    mov x0, x22
    mov x1, x23
    adrp x2, s_getAttribute
    add x2, x2, :lo12:s_getAttribute
    mov w3, #12
    call str_eq
    cbz w8, js_parse_postfix.mc_addlst
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w24
    ldr x2, [x28, #456]    // mov rdx, [rsp + PF_P1]
    ldr x3, [x28, #464]    // mov rcx, [rsp + PF_L1]
    add x4, x28, #472    // lea r8, [rsp + PF_P2]
    add x5, x28, #480    // lea r9, [rsp + PF_L2]
    call dom_get_attr
    cbz w8, js_parse_postfix.loop
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    ldr x8, [x28, #472]    // mov rax, [rsp + PF_P2]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    ldr x8, [x28, #480]    // mov rax, [rsp + PF_L2]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
    b js_parse_postfix.loop

js_parse_postfix.mc_addlst:
    mov x0, x22
    mov x1, x23
    adrp x2, s_addEventListener
    add x2, x2, :lo12:s_addEventListener
    mov w3, #16
    call str_eq
    cbz w8, js_parse_postfix.mc_node_p5
// Register in generalized W3C bubbling/capturing listener registry (ALL event types!)
    mov x0, x19
    mov w1, w24
    mov x2, x28
    call es_add_ev_listener
    b js_parse_postfix.loop

js_parse_postfix.mc_node_p5:
// Phase 6 full DOM methods (insertBefore, replaceChild, cloneNode, remove, contains, removeAttribute, hasAttribute, setAttributeNS, removeEventListener, dispatchEvent, matches, closest, getBoundingClientRect, click, etc.)
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_dom_method
    cbnz w8, js_parse_postfix.loop
// el.attachShadow({mode:"open"}) & el.querySelector(sel)
    mov x0, x22
    mov x1, x23
    adrp x2, s_attachShadow
    add x2, x2, :lo12:s_attachShadow
    mov w3, #12
    call str_eq
    cbz w8, js_parse_postfix.mc_node_qs
    mov x0, x19
    mov w1, w24
    mov x2, x21
    mov x3, x28
    call vm_attach_shadow
    b js_parse_postfix.loop
js_parse_postfix.mc_node_qs:
    mov x0, x22
    mov x1, x23
    adrp x2, s_querySelector
    add x2, x2, :lo12:s_querySelector
    mov w3, #13
    call str_eq
    cbz w8, js_parse_postfix.loop
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    ldr x2, [x28, #464]    // mov rdx, [rsp + PF_L1]
    call dom_query_selector
    cmp x8, #0
    b.mi js_parse_postfix.loop
    mov w14, #4    // mov dword [r12 + VAL_TYPE], JVT_NODE
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

// --- Direct Call: fn(args...) ---
js_parse_postfix.do_call:
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    ldr w8, [x19, #340]    // mov eax, [rbx + VM_IN_NEW]
    str w8, [x28, #488]    // mov [rsp + PF_IS_NEW], eax
    str wzr, [x19, #340]    // mov dword [rbx + VM_IN_NEW], 0
    add x0, x28, #384    // lea rdi, [rsp + PF_OBJ]
    mov x1, x21
    call val_copy
    mov x0, x21
    call val_set_null
    call js_parse_postfix.parse_arg_list
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_postfix.done
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.loop

    ldr w14, [x28, #384]    // cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    cmp w14, #6
    b.ne js_parse_postfix.chk_user_fn
    ldr x8, [x28, #392]    // mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp x8, #10    // cmp rax, OBJ_FETCH_FN
    b.eq js_parse_postfix.call_fetch
    cmp x8, #11    // cmp rax, OBJ_SETTIMEOUT_FN
    b.eq js_parse_postfix.call_setto
    cmp x8, #12    // cmp rax, OBJ_RAF_FN
    b.eq js_parse_postfix.call_raf
    cmp x8, #13    // cmp rax, OBJ_PARSEINT_FN
    b.eq js_parse_postfix.call_pint
    cmp x8, #14    // cmp rax, OBJ_PARSEFLOAT_FN
    b.eq js_parse_postfix.call_pflt
    cmp x8, #15    // cmp rax, OBJ_UINT8ARRAY_CTOR
    b.eq js_parse_postfix.call_u8
    cmp x8, #4    // cmp rax, OBJ_JIT_BENCH
    b.eq js_parse_postfix.call_jit_bench
    cmp x8, #17    // cmp rax, OBJ_WEBSOCKET_CTOR
    b.eq js_parse_postfix.call_ws_ctor
    cmp x8, #18    // cmp rax, OBJ_AUDIOCTX_CTOR
    b.eq js_parse_postfix.call_audioctx_ctor
    cmp x8, #19    // cmp rax, OBJ_OFFLINEAUDIO_CT
    b.eq js_parse_postfix.call_offlineaudio_ctor
// Try Phase 6 constructors & global functions first!
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call es_exec_ctor
    cbnz w8, js_parse_postfix.loop
    ldr x8, [x28, #392]    // mov rax, [rsp + PF_OBJ + VAL_DATA]
    cmp x8, #21    // cmp rax, OBJ_PROMISE_CTOR
    b.lo js_parse_postfix.loop
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_p5_ctor
    b js_parse_postfix.loop

js_parse_postfix.call_ws_ctor:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_ws_ctor
    b js_parse_postfix.loop

js_parse_postfix.call_audioctx_ctor:
    mov w14, #15    // mov dword [r12 + VAL_TYPE], JVT_AUDIOCTX
    str w14, [x21]
    mov x14, #44100    // mov qword [r12 + VAL_DATA], 44100
    str x14, [x21, #8]
    b js_parse_postfix.loop

js_parse_postfix.call_offlineaudio_ctor:
    mov w8, #44100
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 3
    cmp x14, #3
    b.lo js_parse_postfix.oac_set
    add x0, x28, #48    // lea rdi, [rsp + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    mov x13, #8000
    cmp x8, x13
    b.lt js_parse_postfix.oac_def
    movz x13, #0xee00
    movk x13, #0x2, lsl #16
    cmp x8, x13
    b.le js_parse_postfix.oac_set
js_parse_postfix.oac_def:
    mov w8, #44100
js_parse_postfix.oac_set:
    mov w14, #15    // mov dword [r12 + VAL_TYPE], JVT_AUDIOCTX
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

js_parse_postfix.call_fetch:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_exec_fetch
    b js_parse_postfix.loop

js_parse_postfix.call_setto:
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    ldr w14, [x28]    // cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne js_parse_postfix.loop
    mov w22, #0    // delay_ms = 0
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 2
    cmp x14, #2
    b.lo js_parse_postfix.st_reg
    add x0, x28, #24    // lea rdi, [rsp + PF_ARGS + VAL_SIZE]
    call val_to_int
    cmp x8, #0
    b.mi js_parse_postfix.st_reg
    mov x22, x8
js_parse_postfix.st_reg:
    call sys_now_us
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    add x22, x22, x8    // due_ms
    mov w3, #0
js_parse_postfix.st_find:
    cmp w3, #64    // cmp ecx, VM_MAX_TIMERS
    b.hs js_parse_postfix.loop
    lsl x8, x3, #5    // imul rax, rcx, TMR_SIZE
    // cmp dword [rbx + VM_TIMERS_OFF + rax + TMR_ACTIVE], 0
    add x16, x19, x8
    add x16, x16, #3670016
    ldr w14, [x16, #1152]
    cbz w14, js_parse_postfix.st_claim
    add w3, w3, #1
    b js_parse_postfix.st_find
js_parse_postfix.st_claim:
    ldr w14, [x19, #460]    // inc dword [rbx + VM_NEXT_TMR_ID]
    add w14, w14, #1
    str w14, [x19, #460]
    ldr w4, [x19, #460]    // mov r8d, [rbx + VM_NEXT_TMR_ID]
    mov w14, #1    // mov dword [rbx + VM_TIMERS_OFF + rax + TMR_ACTIVE], 1
    add x16, x19, x8
    add x16, x16, #3670016
    str w14, [x16, #1152]
    ldr w2, [x28, #8]    // mov edx, [rsp + PF_ARGS + VAL_DATA]
    add x16, x19, x8    // mov [rbx + VM_TIMERS_OFF + rax + TMR_FN_IDX], edx
    add x16, x16, #3670016
    str w2, [x16, #1156]
    add x16, x19, x8    // mov [rbx + VM_TIMERS_OFF + rax + TMR_DUE_MS], r13
    add x16, x16, #3670016
    str x22, [x16, #1160]
    add x16, x19, x8    // mov qword [rbx + VM_TIMERS_OFF + rax + TMR_INTERVAL_MS], 0
    add x16, x16, #3670016
    str xzr, [x16, #1168]
    add x16, x19, x8    // mov [rbx + VM_TIMERS_OFF + rax + TMR_ID], r8d
    add x16, x16, #3670016
    str w4, [x16, #1176]
    add x16, x19, x8    // mov dword [rbx + VM_TIMERS_OFF + rax + TMR_IS_INTERVAL], 0
    add x16, x16, #3670016
    str wzr, [x16, #1180]
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x4, [x21, #8]    // mov [r12 + VAL_DATA], r8
    b js_parse_postfix.loop

js_parse_postfix.call_raf:
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    ldr w14, [x28]    // cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne js_parse_postfix.loop
    ldr w8, [x28, #8]    // mov eax, [rsp + PF_ARGS + VAL_DATA]
    str w8, [x19, #264]    // mov [rbx + VM_RAF_FN], eax
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    mov x14, #1    // mov qword [r12 + VAL_DATA], 1
    str x14, [x21, #8]
    b js_parse_postfix.loop

js_parse_postfix.call_pint:
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    mov x0, x28    // lea rdi, [rsp + PF_ARGS]
    call val_to_int
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_postfix.loop

js_parse_postfix.call_pflt:
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo js_parse_postfix.loop
    mov x0, x28    // lea rdi, [rsp + PF_ARGS]
    call val_to_f64
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    str d0, [x21, #8]    // movsd [r12 + VAL_DATA], xmm0
    b js_parse_postfix.loop

js_parse_postfix.call_u8:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    mov w3, #0    // kind 0 = Uint8Array
    call vm_exec_typed_ctor
    b js_parse_postfix.loop

js_parse_postfix.call_jit_bench:
    add x0, x28, #456    // lea rdi, [rsp + PF_P1]
    add x1, x28, #464    // lea rsi, [rsp + PF_L1]
    add x2, x28, #472    // lea rdx, [rsp + PF_P2]
    add x3, x28, #480    // lea rcx, [rsp + PF_L2]
    call js_jit_bench
    mov w14, #1    // mov dword [rbx + VM_JIT_USED], 1
    str w14, [x19, #236]
    mov w14, #1
    adrp x16, g_js_jit_used
    str w14, [x16, :lo12:g_js_jit_used]
    add x22, x28, #520    // lea r13, [rsp + PF_SCRATCH]
    mov x0, x22
    adrp x1, s_jb_1
    add x1, x1, :lo12:s_jb_1
    mov w2, #8
    call mem_copy
    add x22, x22, #8
    ldr x0, [x28, #456]    // mov rdi, [rsp + PF_P1]
    mov x1, x22
    call i64_to_dec
    add x22, x22, x8
    mov x0, x22
    adrp x1, s_jb_2
    add x1, x1, :lo12:s_jb_2
    mov w2, #18
    call mem_copy
    add x22, x22, #18
    ldr x0, [x28, #464]    // mov rdi, [rsp + PF_L1]
    mov x1, x22
    call i64_to_dec
    add x22, x22, x8
    mov x0, x22
    adrp x1, s_jb_3
    add x1, x1, :lo12:s_jb_3
    mov w2, #5
    call mem_copy
    add x22, x22, #5
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    ldr x3, [x28, #464]    // mov rcx, [rsp + PF_L1]
    cmp x3, #1
    b.hs js_parse_postfix.jb_div
    mov w3, #1
js_parse_postfix.jb_div:
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    mov x0, x8
    mov x1, x22
    call i64_to_dec
    add x22, x22, x8
    mov x0, x22
    adrp x1, s_jb_4
    add x1, x1, :lo12:s_jb_4
    mov w2, #18
    call mem_copy
    add x22, x22, #18
    ldr x0, [x28, #480]    // mov rdi, [rsp + PF_L2]
    mov x1, x22
    call i64_to_dec
    add x22, x22, x8
    mov w14, #41
    strb w14, [x22]
    add x22, x22, #1
    add x1, x28, #520    // lea rsi, [rsp + PF_SCRATCH]
    mov x2, x22
    sub x2, x2, x1
    mov x0, x19
    str x2, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str x3, [x21, #16]    // mov [r12 + VAL_LEN], rcx
    b js_parse_postfix.loop

js_parse_postfix.chk_user_fn:
    ldr w14, [x28, #384]    // cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq js_parse_postfix.chk_class_call
    ldr w14, [x28, #384]    // cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_NATIVE_FN
    cmp w14, #18
    b.eq js_parse_postfix.call_native_direct
    ldr w14, [x28, #384]    // cmp dword [rsp + PF_OBJ + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne js_parse_postfix.loop
    // cmp dword [rsp + PF_IS_NEW], 0
    ldr w14, [x28, #488]
    cbnz w14, js_parse_postfix.call_fn_new
    mov x0, x19
    add x1, x28, #384    // lea rsi, [rsp + PF_OBJ]
    mov w2, #0
    mov x3, x28    // lea rcx, [rsp + PF_ARGS]
    ldr w4, [x28, #448]    // mov r8d, [rsp + PF_ARGC]
    mov x5, x21
    call js_call_val
    b js_parse_postfix.loop
js_parse_postfix.call_native_direct:
    mov x0, x19
    ldr w1, [x28, #392]    // mov esi, [rsp + PF_OBJ + VAL_DATA]
    mov w2, #0
    mov x3, x28    // lea rcx, [rsp + PF_ARGS]
    ldr w4, [x28, #448]    // mov r8d, [rsp + PF_ARGC]
    mov x5, x21
    call es_call_native_fn
    b js_parse_postfix.loop
js_parse_postfix.call_fn_new:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_instantiate_fn
    b js_parse_postfix.loop
js_parse_postfix.chk_class_call:
// Check Proxy apply trap vs ES6 class constructor
    ldr w8, [x28, #392]    // mov eax, [rsp + PF_OBJ + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs js_parse_postfix.loop
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROXY
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x10000
    b.eq js_parse_postfix.do_inst_cls
    mov x0, x19
    add x1, x28, #384    // lea rsi, [rsp + PF_OBJ]
    mov w2, #0
    mov x3, x28    // lea rcx, [rsp + PF_ARGS]
    ldr w4, [x28, #448]    // mov r8d, [rsp + PF_ARGC]
    mov x5, x21
    call js_call_val
    b js_parse_postfix.loop
js_parse_postfix.do_inst_cls:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call vm_instantiate_class
    b js_parse_postfix.loop

js_parse_postfix.parse_arg_list:
    mov x0, x19
    call js_lex_next
    str xzr, [x28, #456]    // mov qword [rsp + 8 + PF_ARGC], 0
js_parse_postfix.pal_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_postfix.pal_ret
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    cmp w14, #5
    b.eq js_parse_postfix.pal_end
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_parse_postfix.pal_err
// Support spread argument: fn(...arr)
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_DOTDOTDOT
    cmp w14, #48
    b.ne js_parse_postfix.pal_norm
    mov x0, x19
    call js_lex_next
    sub x28, x28, #32
    mov x0, x19
    mov x1, x28
    call js_parse_assign
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_postfix.pal_sp_end
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne js_parse_postfix.pal_sp_end
    ldr w4, [x28, #8]    // mov r8d, [rsp + VAL_DATA]
    lsl x4, x4, #5
    add x16, x19, x4    // mov r9d, [rbx + VM_ARRS_OFF + r8 + HARR_LEN]
    add x16, x16, #3686400
    ldr w5, [x16, #3328]
    add x16, x19, x4    // mov r10, [rbx + VM_ARRS_OFF + r8 + HARR_DATA]
    add x16, x16, #3686400
    ldr x9, [x16, #3336]
    mov w3, #0
js_parse_postfix.pal_sp_l:
    cmp w3, w5
    b.hs js_parse_postfix.pal_sp_end
    ldr x8, [x28, #488]    // mov rax, [rsp + 32 + 8 + PF_ARGC]
    cmp x8, #16    // cmp rax, FN_MAX_PARAMS
    b.hs js_parse_postfix.pal_sp_end
    mov x13, #24    // imul rdx, rax, VAL_SIZE
    mul x2, x8, x13
    mov x13, #24    // imul r11, rcx, VAL_SIZE
    mul x10, x3, x13
    stp x5, x3, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x28, x2    // lea rdi, [rsp + 24 + 32 + 8 + PF_ARGS + rdx]
    add x0, x0, #64
    add x1, x9, x10
    call val_copy
    ldp x9, x5, [x28], #16
    ldr x3, [x28], #8
    ldr x14, [x28, #488]    // inc qword [rsp + 32 + 8 + PF_ARGC]
    add x14, x14, #1
    str x14, [x28, #488]
    add w3, w3, #1
    b js_parse_postfix.pal_sp_l
js_parse_postfix.pal_sp_end:
    add x28, x28, #32
    b js_parse_postfix.pal_comma
js_parse_postfix.pal_norm:
    ldr x8, [x28, #456]    // mov rax, [rsp + 8 + PF_ARGC]
    cmp x8, #16    // cmp rax, FN_MAX_PARAMS
    b.hs js_parse_postfix.pal_discard
    mov x13, #24    // imul rcx, rax, VAL_SIZE
    mul x3, x8, x13
    add x1, x28, x3    // lea rsi, [rsp + 8 + PF_ARGS + rcx]
    add x1, x1, #8
    mov x0, x19
    call js_parse_assign
    ldr x14, [x28, #456]    // inc qword [rsp + 8 + PF_ARGC]
    add x14, x14, #1
    str x14, [x28, #456]
    b js_parse_postfix.pal_comma
js_parse_postfix.pal_discard:
    sub x28, x28, #24
    mov x0, x19
    mov x1, x28
    call js_parse_assign
    add x28, x28, #24
js_parse_postfix.pal_comma:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_parse_postfix.pal_loop
    mov x0, x19
    call js_lex_next
    b js_parse_postfix.pal_loop
js_parse_postfix.pal_end:
    mov x0, x19
    call js_lex_next
    return
js_parse_postfix.pal_err:
    mov x0, x19
    adrp x1, err_unexpected
    add x1, x1, :lo12:err_unexpected
    call vm_set_error
js_parse_postfix.pal_ret:
    return

js_parse_postfix.done:
    add x28, x28, #1552    // add rsp, PF_FRAME
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Unary Expressions: !, -, +, ~, ++, --, typeof
// ============================================================================
js_parse_unary:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1

    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #18    // cmp eax, TOK_BANG
    b.eq js_parse_unary.u_bang
    cmp w8, #14    // cmp eax, TOK_MINUS
    b.eq js_parse_unary.u_minus
    cmp w8, #13    // cmp eax, TOK_PLUS
    b.eq js_parse_unary.u_plus
    cmp w8, #40    // cmp eax, TOK_BITNOT
    b.eq js_parse_unary.u_bnot
    cmp w8, #24    // cmp eax, TOK_PLUSPLUS
    b.eq js_parse_unary.u_inc
    cmp w8, #25    // cmp eax, TOK_MINUSMINUS
    b.eq js_parse_unary.u_dec
    cmp w8, #63    // cmp eax, KW_TYPEOF
    b.eq js_parse_unary.u_typeof
    cmp w8, #107    // cmp eax, KW_VOID
    b.eq js_parse_unary.u_void
    cmp w8, #106    // cmp eax, KW_DELETE
    b.eq js_parse_unary.u_delete
    cmp w8, #77    // cmp eax, KW_AWAIT
    b.eq js_parse_unary.u_await

    mov x0, x19
    mov x1, x21
    call js_parse_postfix
    b js_parse_unary.done

js_parse_unary.u_void:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov x0, x21
    call val_set_null
    b js_parse_unary.done

js_parse_unary.u_delete:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_unary.ud_true
    ldr w8, [x19, #144]    // mov eax, [rbx + VM_LAST_LV + LV_KIND]
    cmp w8, #5    // cmp eax, LV_OBJ_PROP
    b.ne js_parse_unary.ud_fn
    mov x0, x19
    ldr w1, [x19, #148]    // mov esi, [rbx + VM_LAST_LV + LV_NODE_IDX]
    ldr x2, [x19, #152]    // mov rdx, [rbx + VM_LAST_LV + LV_NAME_PTR]
    ldr x3, [x19, #160]    // mov rcx, [rbx + VM_LAST_LV + LV_NAME_LEN]
    call vm_hobj_delete
    b js_parse_unary.ud_true
js_parse_unary.ud_fn:
    cmp w8, #13    // cmp eax, LV_FN_PROP
    b.ne js_parse_unary.ud_node
    mov x0, x19
    ldr w1, [x19, #148]    // mov esi, [rbx + VM_LAST_LV + LV_NODE_IDX]
    call vm_get_fn_obj
    cmp w8, #0
    b.mi js_parse_unary.ud_true
    mov x0, x19
    mov w1, w8
    ldr x2, [x19, #152]    // mov rdx, [rbx + VM_LAST_LV + LV_NAME_PTR]
    ldr x3, [x19, #160]    // mov rcx, [rbx + VM_LAST_LV + LV_NAME_LEN]
    call vm_hobj_delete
    b js_parse_unary.ud_true
js_parse_unary.ud_node:
    cmp w8, #3    // cmp eax, LV_NODE_PROP
    b.ne js_parse_unary.ud_true
    mov x0, x19
    ldr w1, [x19, #148]    // mov esi, [rbx + VM_LAST_LV + LV_NODE_IDX]
    call vm_get_node_expando
    cmp w8, #0
    b.mi js_parse_unary.ud_true
    mov x0, x19
    mov w1, w8
    ldr x2, [x19, #152]    // mov rdx, [rbx + VM_LAST_LV + LV_NAME_PTR]
    ldr x3, [x19, #160]    // mov rcx, [rbx + VM_LAST_LV + LV_NAME_LEN]
    call vm_hobj_delete
js_parse_unary.ud_true:
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov w14, #3    // mov dword [r12 + VAL_TYPE], JVT_BOOL
    str w14, [x21]
    mov x14, #1    // mov qword [r12 + VAL_DATA], 1
    str x14, [x21, #8]
    b js_parse_unary.done

js_parse_unary.u_await:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_unary.done
    mov x0, x19
    mov x1, x21
    call vm_await_val
    b js_parse_unary.done

js_parse_unary.u_bang:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov x0, x21
    call val_is_truthy
    eor w8, w8, #0x1
    mov w14, #3    // mov dword [r12 + VAL_TYPE], JVT_BOOL
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_unary.done

js_parse_unary.u_minus:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_unary.um_flt
    mov x0, x21
    call val_to_int
    neg x8, x8
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_unary.done
js_parse_unary.um_flt:
    ldr d0, [x21, #8]    // movsd xmm0, [r12 + VAL_DATA]
    adrp x16, f64_sign_mask
    ldr q16, [x16, :lo12:f64_sign_mask]
    eor v0.16b, v0.16b, v16.16b
    str d0, [x21, #8]    // movsd [r12 + VAL_DATA], xmm0
    b js_parse_unary.done

js_parse_unary.u_plus:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_unary.done
    mov x0, x21
    call val_to_int
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_unary.done

js_parse_unary.u_bnot:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov x0, x21
    call val_to_int
    mvn x8, x8
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_unary.done

js_parse_unary.u_inc:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_unary.done
    mov x0, x28
    add x1, x19, #144    // lea rsi, [rbx + VM_LAST_LV]
    call val_copy
    mov x0, x21
    call val_to_int
    add x8, x8, #1
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call js_lval_store
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    b js_parse_unary.done

js_parse_unary.u_dec:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_unary.done
    mov x0, x28
    add x1, x19, #144    // lea rsi, [rbx + VM_LAST_LV]
    call val_copy
    mov x0, x21
    call val_to_int
    sub x8, x8, #1
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call js_lval_store
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    b js_parse_unary.done

js_parse_unary.u_typeof:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x21
    call js_parse_unary
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    ldr w8, [x21]    // mov eax, [r12 + VAL_TYPE]
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq js_parse_unary.to_num
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq js_parse_unary.to_num
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq js_parse_unary.to_str
    cmp w8, #3    // cmp eax, JVT_BOOL
    b.eq js_parse_unary.to_bool
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq js_parse_unary.to_fn
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.eq js_parse_unary.to_fn
    cmp w8, #16    // cmp eax, JVT_SYMBOL
    b.eq js_parse_unary.to_sym
    cmp w8, #17    // cmp eax, JVT_BIGINT
    b.eq js_parse_unary.to_bi
    // cmp eax, JVT_NULL
    cbz w8, js_parse_unary.to_null_u
    cmp w8, #6    // cmp eax, JVT_OBJ
    b.ne js_parse_unary.to_obj
// Built-in constructors & global functions have typeof === "function"!
    ldr x3, [x21, #8]    // mov rcx, [r12 + VAL_DATA]
    cmp x3, #10    // cmp rcx, OBJ_FETCH_FN
    b.lo js_parse_unary.to_obj
    cmp x3, #16    // cmp rcx, OBJ_LOCALSTORAGE
    b.eq js_parse_unary.to_obj
    cmp x3, #20    // cmp rcx, OBJ_AUDIO_DEST
    b.eq js_parse_unary.to_obj
    cmp x3, #38    // OBJ_REFLECT_NS
    b.eq js_parse_unary.to_obj
    cmp x3, #52    // OBJ_PERF_NS
    b.eq js_parse_unary.to_obj
    cmp x3, #60    // OBJ_HISTORY_NS..OBJ_INDEXEDDB_NS (60..66)
    b.lo js_parse_unary.to_fn
    cmp x3, #66
    b.ls js_parse_unary.to_obj
    cmp x3, #68    // cmp rcx, OBJ_DATASET
    b.eq js_parse_unary.to_obj
    cmp x3, #91    // OBJ_NAVIGATOR_GPU, OBJ_CHROME_* namespace objects
    b.hs js_parse_unary.to_obj
    b js_parse_unary.to_fn
js_parse_unary.to_obj:
    adrp x8, s_typeof_obj
    add x8, x8, :lo12:s_typeof_obj
    mov w3, #6
    b js_parse_unary.to_set
js_parse_unary.to_null_u:
    ldr x14, [x21, #8]    // cmp qword [r12 + VAL_DATA], 1
    cmp x14, #1
    b.eq js_parse_unary.to_obj    // typeof null === "object"!
    adrp x8, s_typeof_undef
    add x8, x8, :lo12:s_typeof_undef
    mov w3, #9
    b js_parse_unary.to_set
js_parse_unary.to_sym:
    adrp x8, s_typeof_sym
    add x8, x8, :lo12:s_typeof_sym
    mov w3, #6
    b js_parse_unary.to_set
js_parse_unary.to_bi:
    adrp x8, s_typeof_bigint
    add x8, x8, :lo12:s_typeof_bigint
    mov w3, #6
    b js_parse_unary.to_set
js_parse_unary.to_num:
    adrp x8, s_typeof_num
    add x8, x8, :lo12:s_typeof_num
    mov w3, #6
    b js_parse_unary.to_set
js_parse_unary.to_str:
    adrp x8, s_typeof_str
    add x8, x8, :lo12:s_typeof_str
    mov w3, #6
    b js_parse_unary.to_set
js_parse_unary.to_bool:
    adrp x8, s_typeof_bool
    add x8, x8, :lo12:s_typeof_bool
    mov w3, #7
    b js_parse_unary.to_set
js_parse_unary.to_fn:
    adrp x8, s_typeof_fn
    add x8, x8, :lo12:s_typeof_fn
    mov w3, #8
js_parse_unary.to_set:
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str x3, [x21, #16]    // mov [r12 + VAL_LEN], rcx

js_parse_unary.done:
    add x28, x28, #32
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Exponentiation: ** (right-associative, supports int & BigInt)
// ============================================================================
js_parse_pow:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    call js_parse_unary
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_POW
    cmp w14, #81
    b.ne js_parse_pow.done
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_pow
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_pow.done
    ldr w4, [x21]    // mov r8d, [r12 + VAL_TYPE]
    str x4, [x28, #-8]!
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #16
    call val_to_int
    mov x5, x8
    ldp x4, x9, [x28], #16
    mov w8, #1
    cmp x5, #0
    b.mi js_parse_pow.p_zero
js_parse_pow.p_l:
    cbz x5, js_parse_pow.p_st
    tst x5, #0x1
    b.eq js_parse_pow.p_sq
    mul x8, x4, x8
js_parse_pow.p_sq:
    mul x4, x4, x4
    lsr x5, x5, #1
    b js_parse_pow.p_l
js_parse_pow.p_zero:
    mov w8, #0
js_parse_pow.p_st:
    cmp w9, #17    // cmp r10d, JVT_BIGINT
    b.eq js_parse_pow.p_bi
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_pow.done
js_parse_pow.p_bi:
    mov w14, #17    // mov dword [r12 + VAL_TYPE], JVT_BIGINT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
js_parse_pow.done:
    add x28, x28, #32
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Multiplicative: *, /, % (int/BigInt fast-path + automatic SSE2 float promotion)
// ============================================================================
js_parse_mul:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #48    // [rsp..23]=rhs, [rsp+24]=f1, [rsp+32]=f2
    mov x19, x0
    mov x21, x1
    call js_parse_pow
js_parse_mul.loop:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #15    // cmp eax, TOK_STAR
    b.eq js_parse_mul.op
    cmp w8, #16    // cmp eax, TOK_SLASH
    b.eq js_parse_mul.op
    cmp w8, #17    // cmp eax, TOK_PERCENT
    b.eq js_parse_mul.op
    b js_parse_mul.done
js_parse_mul.op:
    mov w22, w8
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_pow
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_mul.loop

    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_mul.flt_op
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_mul.flt_op

// Integer fast path
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #8
    call val_to_int
    mov x3, x8
    ldr x8, [x28], #8
    cmp w22, #15    // cmp r13d, TOK_STAR
    b.eq js_parse_mul.do_mul
    cbz x3, js_parse_mul.div0
    mov x4, x8
    asr x2, x8, #63
    mov x15, x3
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    cmp w22, #16    // cmp r13d, TOK_SLASH
    b.eq js_parse_mul.chk_exact_div
    mov x8, x2    // modulo
    b js_parse_mul.store_int
js_parse_mul.chk_exact_div:
    cbz x2, js_parse_mul.store_int
// Non-exact integer division -> promote to IEEE-754 double!
    scvtf d0, x4
    scvtf d1, x3
    fdiv d0, d0, d1
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    str d0, [x21, #8]    // movsd [r12 + VAL_DATA], xmm0
    b js_parse_mul.loop
js_parse_mul.div0:
    mov w8, #0
    b js_parse_mul.store_int
js_parse_mul.do_mul:
    mul x8, x3, x8
js_parse_mul.store_int:
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_mul.loop

js_parse_mul.flt_op:
    mov x0, x21
    call val_to_f64
    str d0, [x28, #24]
    mov x0, x28
    call val_to_f64
    mov v1.d[0], v0.d[0]
    ldr d0, [x28, #24]
    cmp w22, #15    // cmp r13d, TOK_STAR
    b.eq js_parse_mul.fmul
    cmp w22, #16    // cmp r13d, TOK_SLASH
    b.eq js_parse_mul.fdiv
// Float modulo: a - trunc(a/b)*b
    movi v2.2d, #0
    fcmp d1, d2
    b.eq js_parse_mul.fzero
    b.vs js_parse_mul.fzero
    mov v2.d[0], v0.d[0]
    fdiv d2, d2, d1
    fmov x12, d2
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d2
    tbnz w12, #31, .Lt13
    mov x8, #0x8000000000000000
.Lt13:
    scvtf d2, x8
    fmul d2, d2, d1
    fsub d0, d0, d2
    b js_parse_mul.store_flt
js_parse_mul.fzero:
    movi v0.2d, #0
    b js_parse_mul.store_flt
js_parse_mul.fmul:
    fmul d0, d0, d1
    b js_parse_mul.store_flt
js_parse_mul.fdiv:
    fdiv d0, d0, d1
js_parse_mul.store_flt:
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    str d0, [x21, #8]    // movsd [r12 + VAL_DATA], xmm0
    b js_parse_mul.loop
js_parse_mul.done:
    add x28, x28, #48
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Additive: + (string concat OR float/int add), - (float/int sub)
// ============================================================================
js_parse_add:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #64
    mov x19, x0
    mov x21, x1
    call js_parse_mul
js_parse_add.loop:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #13    // cmp eax, TOK_PLUS
    b.eq js_parse_add.op
    cmp w8, #14    // cmp eax, TOK_MINUS
    b.eq js_parse_add.op
    b js_parse_add.done
js_parse_add.op:
    mov w22, w8
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_mul
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_add.loop

    cmp w22, #14    // cmp r13d, TOK_MINUS
    b.eq js_parse_add.do_sub
// ES ToPrimitive for JVT_HOBJ operands on '+' (valueOf / toString; Date prefers toString!)
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_add.add_p2
    mov x0, x19
    mov x1, x21
    call vm_to_primitive_in_place
js_parse_add.add_p2:
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_add.add_chk_t
    mov x0, x19
    mov x1, x28
    call vm_to_primitive_in_place
js_parse_add.add_chk_t:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.eq js_parse_add.do_concat
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.eq js_parse_add.do_concat
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_add.flt_addsub
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_add.flt_addsub

    ldr w8, [x21]    // mov eax, [r12 + VAL_TYPE]
    str x8, [x28, #-8]!
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #16
    call val_to_int
    ldr x3, [x28], #8
    add x8, x8, x3
    ldr x3, [x28], #8
    cmp w3, #17    // cmp ecx, JVT_BIGINT
    b.eq js_parse_add.add_bi
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_add.loop
js_parse_add.add_bi:
    mov w14, #17    // mov dword [r12 + VAL_TYPE], JVT_BIGINT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_add.loop

js_parse_add.do_sub:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_add.flt_addsub
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_add.flt_addsub
    ldr w8, [x21]    // mov eax, [r12 + VAL_TYPE]
    str x8, [x28, #-8]!
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #16
    call val_to_int
    mov x3, x8
    ldr x8, [x28], #8
    sub x8, x8, x3
    ldr x3, [x28], #8
    cmp w3, #17    // cmp ecx, JVT_BIGINT
    b.eq js_parse_add.add_bi
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_add.loop

js_parse_add.flt_addsub:
    mov x0, x21
    call val_to_f64
    str d0, [x28, #24]
    mov x0, x28
    call val_to_f64
    mov v1.d[0], v0.d[0]
    ldr d0, [x28, #24]
    cmp w22, #14    // cmp r13d, TOK_MINUS
    b.eq js_parse_add.fsub
    fadd d0, d0, d1
    b js_parse_add.fst
js_parse_add.fsub:
    fsub d0, d0, d1
js_parse_add.fst:
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    str d0, [x21, #8]    // movsd [r12 + VAL_DATA], xmm0
    b js_parse_add.loop

js_parse_add.do_concat:
    mov x0, x19
    mov x1, x21
    add x2, x28, #24
    add x3, x28, #32
    call val_to_str
    mov x0, x19
    mov x1, x28
    add x2, x28, #40
    add x3, x28, #48
    call val_to_str
    ldr x1, [x28, #32]
    ldr x15, [x28, #48]
    add x1, x1, x15
    add x1, x1, #1
    mov x0, x19
    call vm_arena_alloc
    cbz x8, js_parse_add.done
    str x8, [x28, #-8]!
    mov x0, x8
    ldr x1, [x28, #32]
    ldr x2, [x28, #40]
    call mem_copy
    ldr x0, [x28]
    ldr x15, [x28, #40]
    add x0, x0, x15
    ldr x1, [x28, #48]
    ldr x2, [x28, #56]
    call mem_copy
    ldr x8, [x28], #8
    ldr x3, [x28, #32]
    ldr x15, [x28, #48]
    add x3, x3, x15
    strb wzr, [x8, x3]
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str x3, [x21, #16]    // mov [r12 + VAL_LEN], rcx
    b js_parse_add.loop
js_parse_add.done:
    add x28, x28, #64
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Bitwise Shifts: <<, >>, >>>
// ============================================================================
js_parse_shift:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    call js_parse_add
js_parse_shift.loop:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #41    // cmp eax, TOK_SHL
    b.eq js_parse_shift.op
    cmp w8, #42    // cmp eax, TOK_SAR
    b.eq js_parse_shift.op
    cmp w8, #43    // cmp eax, TOK_SHR
    b.eq js_parse_shift.op
    b js_parse_shift.done
js_parse_shift.op:
    mov w22, w8
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_add
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_shift.loop
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #8
    call val_to_int
    mov x3, x8
    ldr x8, [x28], #8
    cmp w22, #41    // cmp r13d, TOK_SHL
    b.eq js_parse_shift.s_shl
    cmp w22, #42    // cmp r13d, TOK_SAR
    b.eq js_parse_shift.s_sar
    lsr w8, w8, w3    // unsigned 32-bit >>> (zero-extends to rax)
    b js_parse_shift.s_st
js_parse_shift.s_shl:
    lsl x8, x8, x3
    b js_parse_shift.s_st
js_parse_shift.s_sar:
    asr x8, x8, x3
js_parse_shift.s_st:
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_shift.loop
js_parse_shift.done:
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Relational: <, <=, >, >=, in, instanceof (float/string/prototype-aware)
// ============================================================================
js_parse_rel:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #80    // [rsp..23]=rhs, [rsp+24..47]=tmp, [rsp+48]=p, [rsp+56]=l
    mov x19, x0
    mov x21, x1
    call js_parse_shift
js_parse_rel.loop:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #28    // cmp eax, TOK_LT
    b.eq js_parse_rel.op
    cmp w8, #29    // cmp eax, TOK_LE
    b.eq js_parse_rel.op
    cmp w8, #30    // cmp eax, TOK_GT
    b.eq js_parse_rel.op
    cmp w8, #31    // cmp eax, TOK_GE
    b.eq js_parse_rel.op
    cmp w8, #104    // cmp eax, KW_IN
    b.eq js_parse_rel.op_in
    cmp w8, #105    // cmp eax, KW_INSTANCEOF
    b.eq js_parse_rel.op_inst
    b js_parse_rel.done

js_parse_rel.op_in:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_shift
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_rel.loop
    mov x0, x19
    mov x1, x21
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    mov w8, #0
    ldr w3, [x28]    // mov ecx, [rsp + VAL_TYPE]
    cmp w3, #8    // cmp ecx, JVT_HOBJ
    b.eq js_parse_rel.in_hobj
    cmp w3, #9    // cmp ecx, JVT_ARR
    b.eq js_parse_rel.in_arr
    cmp w3, #4    // cmp ecx, JVT_NODE
    b.eq js_parse_rel.in_node
    b js_parse_rel.set_b
js_parse_rel.in_hobj:
    ldr w22, [x28, #8]    // mov r13d, [rsp + VAL_DATA]
    mov w14, #8    // max prototype chain walk depth
    str w14, [x28, #64]
js_parse_rel.in_hobj_walk:
    cmp w22, #16384    // cmp r13d, VM_MAX_OBJS
    b.hs js_parse_rel.set_b
    mov x13, #3872    // imul rcx, r13, HOBJ_SIZE
    mul x3, x22, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROXY
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x10000
    b.eq js_parse_rel.in_hobj_get
// Proxy `has` trap!
    add x16, x19, x3    // mov esi, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr w1, [x16, #16]
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs js_parse_rel.in_hobj_pfwd
    str x3, [x28, #-8]!
    mov x0, x19
    adrp x2, s_has
    add x2, x2, :lo12:s_has
    mov w3, #3
    add x4, x28, #32
    call vm_hobj_get_raw
    ldr x3, [x28], #8
    cbz w8, js_parse_rel.in_hobj_pfwd
    sub x28, x28, #96
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    add x16, x19, x3    // mov rax, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x8, [x16, #8]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov w14, #2    // mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    ldr x8, [x28, #144]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    ldr x8, [x28, #152]
    str x8, [x28, #40]    // mov [rsp + 24 + VAL_LEN], rax
// this = handler HOBJ in [rsp + 48..71]
    mov w14, #8    // mov dword [rsp + 48 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #48]
    add x16, x19, x3    // mov rax, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr x8, [x16, #16]
    str x8, [x28, #56]    // mov [rsp + 48 + VAL_DATA], rax
    str xzr, [x28, #64]    // mov qword [rsp + 48 + VAL_LEN], 0
    mov x0, x19
    add x1, x28, #120
    add x2, x28, #48    // this = handler!
    mov x3, x28
    mov w4, #2
    add x5, x28, #72
    call js_call_val
    add x0, x28, #72
    call val_is_truthy
    add x28, x28, #96
    b js_parse_rel.set_b
js_parse_rel.in_hobj_pfwd:
    add x16, x19, x3    // mov r13d, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr w22, [x16, #8]
js_parse_rel.in_hobj_get:
    mov x0, x19
    mov w1, w22
    ldr x2, [x28, #48]
    ldr x3, [x28, #56]
    add x4, x28, #24
    call vm_hobj_get_raw
    cbnz w8, js_parse_rel.set_b
    ldr w14, [x28, #64]
    subs w14, w14, #1
    str w14, [x28, #64]
    b.eq js_parse_rel.set_b
    mov x0, x19
    mov w1, w22
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    add x4, x28, #24
    call vm_hobj_get_raw
    cbz w8, js_parse_rel.set_b
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_rel.in_hobj_miss
    ldr w22, [x28, #32]    // mov r13d, [rsp + 24 + VAL_DATA]
    b js_parse_rel.in_hobj_walk
js_parse_rel.in_hobj_miss:
    mov w8, #0
    b js_parse_rel.set_b
    cbnz w8, js_parse_rel.set_b
// Walk prototype chain (ignoring Object.prototype)
    mov x0, x19
    mov w1, w22
    ldr x2, [x28, #48]
    ldr x3, [x28, #56]
    add x4, x28, #24
    call vm_hobj_get
    b js_parse_rel.set_b
js_parse_rel.in_arr:
    mov x0, x21
    call val_to_int
    ldr w3, [x28, #8]    // mov ecx, [rsp + VAL_DATA]
    lsl x3, x3, #5
    cmp x8, #0
    b.lt js_parse_rel.in_false
    add x16, x19, x3    // cmp eax, [rbx + VM_ARRS_OFF + rcx + HARR_LEN]
    add x16, x16, #3686400
    ldr w15, [x16, #3328]
    cmp w8, w15
    cset w12, lo
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b js_parse_rel.set_b
js_parse_rel.in_node:
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    ldr x2, [x28, #48]
    ldr x3, [x28, #56]
    add x4, x28, #24
    call es_dom_get_prop
    b js_parse_rel.set_b
js_parse_rel.in_false:
    mov w8, #0
    b js_parse_rel.set_b

js_parse_rel.op_inst:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_shift
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_rel.loop
    mov w8, #0
// Built-in constructor checks (Array, Node, Element, HTMLElement, Error, Event, Function, Object)
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_OBJ
    cmp w14, #6
    b.ne js_parse_rel.inst_user
    ldr x3, [x28, #8]    // mov rcx, [rsp + VAL_DATA]
    cmp x3, #35    // cmp rcx, OBJ_ARRAY_NS
    b.eq js_parse_rel.inst_chk_arr
    cmp x3, #34    // cmp rcx, OBJ_OBJECT_NS
    b.eq js_parse_rel.inst_chk_obj
    cmp x3, #50    // OBJ_FUNCTION_CTOR
    b.eq js_parse_rel.inst_chk_fn
    cmp x3, #42    // OBJ_ERROR_CTOR..OBJ_REFERROR_CTOR (42..46)
    b.lo js_parse_rel.inst_chk_node
    cmp x3, #46
    b.ls js_parse_rel.inst_chk_err
js_parse_rel.inst_chk_node:
    cmp x3, #58    // OBJ_EVENT_CTOR / OBJ_CUSTOMEV_CTOR
    b.eq js_parse_rel.inst_chk_ev
    cmp x3, #59
    b.eq js_parse_rel.inst_chk_ev
    cmp x3, #27    // cmp rcx, OBJ_REGEXP_CTOR  ; 27
    b.eq js_parse_rel.inst_is_re
    cmp x3, #51    // OBJ_DATE_CTOR
    b.eq js_parse_rel.inst_is_date
    cmp x3, #30    // cmp rcx, OBJ_FORMDATA_CTOR  ; 30
    b.eq js_parse_rel.inst_is_fd
    cmp x3, #81    // OBJ_NODE_CTOR..OBJ_HTMLEL_CTOR (81..83)
    b.lo js_parse_rel.set_b
    cmp x3, #83
    b.ls js_parse_rel.inst_is_node
    cmp x3, #84    // OBJ_DOCUMENT_CTOR
    b.eq js_parse_rel.inst_is_doc
    cmp x3, #88    // OBJ_DOCFRAG_CTOR
    b.eq js_parse_rel.inst_is_frag
    b js_parse_rel.set_b
js_parse_rel.inst_is_re:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_rel.set_b
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #3872    // imul rdx, rax, HOBJ_SIZE
    mul x2, x8, x13
    add x16, x19, x2    // test dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_REGEXP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x400
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b js_parse_rel.set_b
js_parse_rel.inst_is_date:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_rel.set_b
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #3872    // imul rdx, rax, HOBJ_SIZE
    mul x2, x8, x13
    add x16, x19, x2    // test dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], 0x80000000  ; OBJF_DATE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x80000000
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b js_parse_rel.set_b
js_parse_rel.inst_is_fd:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_rel.set_b
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #3872    // imul rdx, rax, HOBJ_SIZE
    mul x2, x8, x13
    add x16, x19, x2    // test dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], 0x01000000
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x1000000
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b js_parse_rel.set_b
js_parse_rel.inst_is_node:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_NODE
    cmp w14, #4
    cset w12, eq
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.inst_is_doc:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_OBJ
    cmp w14, #6
    b.ne js_parse_rel.set_b
    ldr x14, [x21, #8]    // cmp qword [r12 + VAL_DATA], OBJ_DOCUMENT
    cmp x14, #1
    cset w12, eq
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.inst_is_frag:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne js_parse_rel.set_b
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    ldr x4, [x8, #24]    // mov r8, [rax + DOC_NODES_PTR]
    ldrsw x2, [x21, #8]    // movsxd rdx, dword [r12 + VAL_DATA]
    lsl x2, x2, #7
    ldr w14, [x4, x2]    // cmp dword [r8 + rdx + NODE_TYPE], NODE_DOCUMENT
    cmp w14, #3
    cset w12, eq
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.inst_chk_arr:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    cset w12, eq
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.inst_chk_obj:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    cset w12, eq
    bfi x8, x12, #0, #8
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne js_parse_rel.set_b
    mov w8, #1
    b js_parse_rel.set_b
js_parse_rel.inst_chk_fn:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FN
    cmp w14, #5
    cset w12, eq
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.inst_chk_err:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_rel.set_b
    ldr w4, [x21, #8]    // mov r8d, [r12 + VAL_DATA]
    mov x13, #3872    // imul rdx, r8, HOBJ_SIZE
    mul x2, x4, x13
    add x16, x19, x2    // test dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_ERROR
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x100000
    b.eq js_parse_rel.set_b
    cmp x3, #42    // cmp rcx, OBJ_ERROR_CTOR
    b.ne js_parse_rel.inst_err_sub
    mov w8, #1
    b js_parse_rel.set_b
js_parse_rel.inst_err_sub:
    str x3, [x28, #-8]!
    sub x28, x28, #32
    mov x0, x19
    mov w1, w4
    adrp x2, s_constructor
    add x2, x2, :lo12:s_constructor
    mov w3, #11
    mov x4, x28
    call vm_hobj_get_raw
    cbz w8, js_parse_rel.ies_no
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_OBJ
    cmp w14, #6
    b.ne js_parse_rel.ies_no
    ldr x2, [x28, #8]    // mov rdx, [rsp + VAL_DATA]
    ldr x15, [x28, #32]
    cmp x2, x15
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b js_parse_rel.ies_d
js_parse_rel.ies_no:
    mov w8, #0
js_parse_rel.ies_d:
    add x28, x28, #40
    b js_parse_rel.set_b
js_parse_rel.inst_chk_ev:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_rel.set_b
    ldr w3, [x21, #8]    // mov ecx, [r12 + VAL_DATA]
    mov x13, #3872    // imul rdx, rcx, HOBJ_SIZE
    mul x2, x3, x13
    add x16, x19, x2    // test dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_EVENT
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x200000
    cset w12, ne
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.inst_user:
// User function or class constructor: walk lhs.__proto__ checking against rhs.prototype
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_rel.set_b
    ldr w3, [x28]    // mov ecx, [rsp + VAL_TYPE]
    cmp w3, #5    // cmp ecx, JVT_FN
    b.eq js_parse_rel.iu_fn
    cmp w3, #8    // cmp ecx, JVT_HOBJ
    b.ne js_parse_rel.set_b
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    b js_parse_rel.iu_getp
js_parse_rel.iu_fn:
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    call vm_get_fn_obj
    cmp w8, #0
    b.mi js_parse_rel.in_false
    mov w1, w8
js_parse_rel.iu_getp:
    mov x0, x19
    adrp x2, s_prototype
    add x2, x2, :lo12:s_prototype
    mov w3, #9
    add x4, x28, #24
    call vm_hobj_get_raw
    cbz w8, js_parse_rel.in_false
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_rel.in_false
    ldr w22, [x28, #32]    // mov r13d, [rsp + 24 + VAL_DATA]  ; target_proto_id
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov w3, #8
js_parse_rel.iu_walk:
    cbz w3, js_parse_rel.in_false
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, w8
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    add x4, x28, #32
    call vm_hobj_get_raw
    ldr x3, [x28], #8
    cbz w8, js_parse_rel.in_false
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_rel.in_false
    ldr w8, [x28, #32]    // mov eax, [rsp + 24 + VAL_DATA]
    cmp w8, w22
    b.eq js_parse_rel.iu_yes
    sub w3, w3, #1
    b js_parse_rel.iu_walk
js_parse_rel.iu_yes:
    mov w8, #1
    b js_parse_rel.set_b

js_parse_rel.op:
    mov w22, w8
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_shift
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_rel.loop

    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_rel.flt_rel
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_rel.flt_rel

    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #8
    call val_to_int
    mov x3, x8
    ldr x8, [x28], #8
    cmp w22, #28    // cmp r13d, TOK_LT
    b.eq js_parse_rel.c_lt
    cmp w22, #29    // cmp r13d, TOK_LE
    b.eq js_parse_rel.c_le
    cmp w22, #30    // cmp r13d, TOK_GT
    b.eq js_parse_rel.c_gt
    cmp x8, x3
    cset w12, ge
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.c_lt:
    cmp x8, x3
    cset w12, lt
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.c_le:
    cmp x8, x3
    cset w12, le
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.c_gt:
    cmp x8, x3
    cset w12, gt
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b

js_parse_rel.flt_rel:
    mov x0, x21
    call val_to_f64
    str d0, [x28, #24]
    mov x0, x28
    call val_to_f64
    mov v1.d[0], v0.d[0]
    ldr d0, [x28, #24]
    fcmp d0, d1
    b.vs js_parse_rel.f_false
    cmp w22, #28    // cmp r13d, TOK_LT
    b.eq js_parse_rel.f_lt
    cmp w22, #29    // cmp r13d, TOK_LE
    b.eq js_parse_rel.f_le
    cmp w22, #30    // cmp r13d, TOK_GT
    b.eq js_parse_rel.f_gt
    cset w12, hs
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.f_lt:
    cset w12, lo
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.f_le:
    cset w12, ls
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.f_gt:
    cset w12, hi
    bfi x8, x12, #0, #8
    b js_parse_rel.set_b
js_parse_rel.f_false:
    mov w8, #0
js_parse_rel.set_b:
    and w8, w8, #0xff
    mov w14, #3    // mov dword [r12 + VAL_TYPE], JVT_BOOL
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_rel.loop
js_parse_rel.done:
    add x28, x28, #80
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Equality: ==, != (loose) vs ===, !== (strict: null !== undefined!)
// ============================================================================
js_parse_eq:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #48
    mov x19, x0
    mov x21, x1
    call js_parse_rel
js_parse_eq.loop:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #26    // cmp eax, TOK_EQ
    b.eq js_parse_eq.op
    cmp w8, #27    // cmp eax, TOK_NEQ
    b.eq js_parse_eq.op
    cmp w8, #46    // cmp eax, TOK_SEQ
    b.eq js_parse_eq.op
    cmp w8, #47    // cmp eax, TOK_SNEQ
    b.eq js_parse_eq.op
    b js_parse_eq.done
js_parse_eq.op:
    mov w22, w8
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_rel
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_eq.loop

    cmp w22, #46    // cmp r13d, TOK_SEQ
    b.eq js_parse_eq.do_strict
    cmp w22, #47    // cmp r13d, TOK_SNEQ
    b.eq js_parse_eq.do_strict
// Loose equality: null == undefined is TRUE!
    mov x0, x21
    mov x1, x28
    call vm_val_eq
    cmp w22, #27    // cmp r13d, TOK_NEQ
    b.ne js_parse_eq.st_eq
    eor w8, w8, #0x1
    b js_parse_eq.st_eq
js_parse_eq.do_strict:
    mov x0, x21
    mov x1, x28
    call vm_val_strict_eq
    cmp w22, #47    // cmp r13d, TOK_SNEQ
    b.ne js_parse_eq.st_eq
    eor w8, w8, #0x1
js_parse_eq.st_eq:
    mov w14, #3    // mov dword [r12 + VAL_TYPE], JVT_BOOL
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_eq.loop
js_parse_eq.done:
    add x28, x28, #48
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Bitwise &, ^, |
// ============================================================================
js_parse_bitand:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    call js_parse_eq
js_parse_bitand.loop:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_BITAND
    cmp w14, #37
    b.ne js_parse_bitand.done
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_eq
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_bitand.loop
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #8
    call val_to_int
    ldr x3, [x28], #8
    and x8, x8, x3
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_bitand.loop
js_parse_bitand.done:
    add x28, x28, #32
    ldp x21, x19, [x28], #16
    return

js_parse_bitxor:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    call js_parse_bitand
js_parse_bitxor.loop:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_BITXOR
    cmp w14, #39
    b.ne js_parse_bitxor.done
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_bitand
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_bitxor.loop
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #8
    call val_to_int
    ldr x3, [x28], #8
    eor x8, x8, x3
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_bitxor.loop
js_parse_bitxor.done:
    add x28, x28, #32
    ldp x21, x19, [x28], #16
    return

js_parse_bitor:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    call js_parse_bitxor
js_parse_bitor.loop:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_BITOR
    cmp w14, #38
    b.ne js_parse_bitor.done
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_bitxor
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_bitor.loop
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #8
    call val_to_int
    ldr x3, [x28], #8
    orr x8, x8, x3
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_bitor.loop
js_parse_bitor.done:
    add x28, x28, #32
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Logical &&, ||, Ternary ? :, Assignment =, +=, -=, *=, /=
// ============================================================================
js_parse_and:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    call js_parse_bitor
js_parse_and.loop:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_AND
    cmp w14, #32
    b.ne js_parse_and.done
    mov x0, x19
    call js_lex_next
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    ldr w22, [x19, #48]    // mov r13d, [rbx + VM_SKIPPING]
    mov x0, x21
    call val_is_truthy
    cbnz w8, js_parse_and.eval_rhs
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    mov x1, x28
    call js_parse_bitor
    str w22, [x19, #48]    // mov [rbx + VM_SKIPPING], r13d
    b js_parse_and.loop
js_parse_and.eval_rhs:
    mov x0, x19
    mov x1, x21
    call js_parse_bitor
    b js_parse_and.loop
js_parse_and.done:
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

js_parse_or:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    call js_parse_and
js_parse_or.loop:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #33    // cmp eax, TOK_OR
    b.eq js_parse_or.do_or
    cmp w8, #80    // cmp eax, TOK_QQ
    b.eq js_parse_or.do_qq
    b js_parse_or.done
js_parse_or.do_or:
    mov x0, x19
    call js_lex_next
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    ldr w22, [x19, #48]    // mov r13d, [rbx + VM_SKIPPING]
    mov x0, x21
    call val_is_truthy
    cbz w8, js_parse_or.eval_rhs
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    mov x1, x28
    call js_parse_and
    str w22, [x19, #48]    // mov [rbx + VM_SKIPPING], r13d
    b js_parse_or.loop
js_parse_or.do_qq:
// Nullish coalescing `a ?? b`: evaluate RHS only if LHS is null or undefined (JVT_NULL)!
    mov x0, x19
    call js_lex_next
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    ldr w22, [x19, #48]    // mov r13d, [rbx + VM_SKIPPING]
    // cmp dword [r12 + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbz w14, js_parse_or.eval_rhs
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    mov x1, x28
    call js_parse_and
    str w22, [x19, #48]    // mov [rbx + VM_SKIPPING], r13d
    b js_parse_or.loop
js_parse_or.eval_rhs:
    mov x0, x19
    mov x1, x21
    call js_parse_and
    b js_parse_or.loop
js_parse_or.done:
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

js_parse_ternary:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    call js_parse_or
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_QMARK
    cmp w14, #11
    b.ne js_parse_ternary.done
    mov x0, x19
    call js_lex_next
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    ldr w22, [x19, #48]    // mov r13d, [rbx + VM_SKIPPING]
    mov x0, x21
    call val_is_truthy
    cbnz w8, js_parse_ternary.t_true
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    mov x1, x28
    call js_parse_assign
    str w22, [x19, #48]    // mov [rbx + VM_SKIPPING], r13d
    mov x0, x19
    mov w1, #12    // mov esi, TOK_COLON
    call js_expect
    mov x0, x19
    mov x1, x21
    call js_parse_assign
    b js_parse_ternary.done
js_parse_ternary.t_true:
    mov x0, x19
    mov x1, x21
    call js_parse_assign
    mov x0, x19
    mov w1, #12    // mov esi, TOK_COLON
    call js_expect
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    mov x1, x28
    call js_parse_assign
    str w22, [x19, #48]    // mov [rbx + VM_SKIPPING], r13d
js_parse_ternary.done:
    add x28, x28, #32
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

js_parse_assign:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #88
    mov x19, x0
    mov x21, x1
    call js_parse_ternary

    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #19    // cmp eax, TOK_ASSIGN
    b.eq js_parse_assign.is_ass
    cmp w8, #20    // cmp eax, TOK_PLUSEQ
    b.eq js_parse_assign.is_ass
    cmp w8, #21    // cmp eax, TOK_MINUSEQ
    b.eq js_parse_assign.is_ass
    cmp w8, #22    // cmp eax, TOK_STAREQ
    b.eq js_parse_assign.is_ass
    cmp w8, #23    // cmp eax, TOK_SLASHEQ
    b.eq js_parse_assign.is_ass
    cmp w8, #83    // cmp eax, TOK_MODEQ
    b.eq js_parse_assign.is_ass
    cmp w8, #84    // cmp eax, TOK_ANDEQ
    b.eq js_parse_assign.is_ass
    cmp w8, #85    // cmp eax, TOK_OREQ
    b.eq js_parse_assign.is_ass
    cmp w8, #86    // cmp eax, TOK_XOREQ
    b.eq js_parse_assign.is_ass
    cmp w8, #87    // cmp eax, TOK_SHLEQ
    b.eq js_parse_assign.is_ass
    cmp w8, #88    // cmp eax, TOK_SAREQ
    b.eq js_parse_assign.is_ass
    cmp w8, #89    // cmp eax, TOK_SHREQ
    b.eq js_parse_assign.is_ass
    cmp w8, #82    // cmp eax, TOK_POWEQ
    b.eq js_parse_assign.is_ass
    cmp w8, #90    // cmp eax, TOK_LAND_EQ
    b.eq js_parse_assign.is_ass
    cmp w8, #91    // cmp eax, TOK_LOR_EQ
    b.eq js_parse_assign.is_ass
    cmp w8, #92    // cmp eax, TOK_QQ_EQ
    b.eq js_parse_assign.is_ass
    b js_parse_assign.done

js_parse_assign.is_ass:
    mov w22, w8
    mov x0, x28
    add x1, x19, #144    // lea rsi, [rbx + VM_LAST_LV]
    call val_copy

    mov x0, x19
    call js_lex_next
    mov x0, x19
    add x1, x28, #24
    call js_parse_assign
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_assign.done
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_assign.done

    cmp w22, #19    // cmp r13d, TOK_ASSIGN
    b.eq js_parse_assign.plain_assign
    cmp w22, #20    // cmp r13d, TOK_PLUSEQ
    b.eq js_parse_assign.pluseq
    cmp w22, #90    // cmp r13d, TOK_LAND_EQ
    b.eq js_parse_assign.land_eq
    cmp w22, #91    // cmp r13d, TOK_LOR_EQ
    b.eq js_parse_assign.lor_eq
    cmp w22, #92    // cmp r13d, TOK_QQ_EQ
    b.eq js_parse_assign.qq_eq
    cmp w22, #83    // cmp r13d, TOK_MODEQ
    b.hs js_parse_assign.ext_compound
// Float check for -=, *=, /=
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_assign.c_flt
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_assign.c_flt
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #32
    call val_to_int
    mov x3, x8
    ldr x8, [x28], #8
    cmp w22, #21    // cmp r13d, TOK_MINUSEQ
    b.eq js_parse_assign.c_sub
    cmp w22, #22    // cmp r13d, TOK_STAREQ
    b.eq js_parse_assign.c_mul
    cbz x3, js_parse_assign.c_div0
    mov x4, x8
    asr x2, x8, #63
    mov x15, x3
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    cbz x2, js_parse_assign.c_store_int
    scvtf d0, x4
    scvtf d1, x3
    fdiv d0, d0, d1
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    str d0, [x21, #8]    // movsd [r12 + VAL_DATA], xmm0
    b js_parse_assign.do_store
js_parse_assign.land_eq:
    mov x0, x21
    call val_is_truthy
    cbz w8, js_parse_assign.done
    b js_parse_assign.plain_assign
js_parse_assign.lor_eq:
    mov x0, x21
    call val_is_truthy
    cbnz w8, js_parse_assign.done
    b js_parse_assign.plain_assign
js_parse_assign.qq_eq:
    // cmp dword [r12 + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbnz w14, js_parse_assign.done
    b js_parse_assign.plain_assign
js_parse_assign.ext_compound:
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #32
    call val_to_int
    mov x3, x8
    ldr x8, [x28], #8
    cmp w22, #84    // cmp r13d, TOK_ANDEQ
    b.eq js_parse_assign.ec_and
    cmp w22, #85    // cmp r13d, TOK_OREQ
    b.eq js_parse_assign.ec_or
    cmp w22, #86    // cmp r13d, TOK_XOREQ
    b.eq js_parse_assign.ec_xor
    cmp w22, #87    // cmp r13d, TOK_SHLEQ
    b.eq js_parse_assign.ec_shl
    cmp w22, #88    // cmp r13d, TOK_SAREQ
    b.eq js_parse_assign.ec_sar
    cmp w22, #89    // cmp r13d, TOK_SHREQ
    b.eq js_parse_assign.ec_shr
    cmp w22, #83    // cmp r13d, TOK_MODEQ
    b.eq js_parse_assign.ec_mod
// TOK_POWEQ
    mov x4, x8
    mov w8, #1
js_parse_assign.ec_pl:
    cmp x3, #0
    b.le js_parse_assign.c_store_int
    mul x8, x4, x8
    sub x3, x3, #1
    b js_parse_assign.ec_pl
js_parse_assign.ec_and:
    and x8, x8, x3
    b js_parse_assign.c_store_int
js_parse_assign.ec_or:
    orr x8, x8, x3
    b js_parse_assign.c_store_int
js_parse_assign.ec_xor:
    eor x8, x8, x3
    b js_parse_assign.c_store_int
js_parse_assign.ec_shl:
    lsl x8, x8, x3
    b js_parse_assign.c_store_int
js_parse_assign.ec_sar:
    asr x8, x8, x3
    b js_parse_assign.c_store_int
js_parse_assign.ec_shr:
    lsr w8, w8, w3
    b js_parse_assign.c_store_int
js_parse_assign.ec_mod:
    cbz x3, js_parse_assign.c_div0
    asr x2, x8, #63
    mov x15, x3
    sdiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    mov x8, x2
    b js_parse_assign.c_store_int
js_parse_assign.c_div0:
    mov w8, #0
    b js_parse_assign.c_store_int
js_parse_assign.c_sub:
    sub x8, x8, x3
    b js_parse_assign.c_store_int
js_parse_assign.c_mul:
    mul x8, x3, x8
js_parse_assign.c_store_int:
    mov w14, #1    // mov dword [r12 + VAL_TYPE], JVT_INT
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    b js_parse_assign.do_store

js_parse_assign.pluseq:
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.eq js_parse_assign.pe_str
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.eq js_parse_assign.pe_str
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_assign.c_flt
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq js_parse_assign.c_flt
    mov x0, x21
    call val_to_int
    str x8, [x28, #-8]!
    add x0, x28, #32
    call val_to_int
    ldr x3, [x28], #8
    add x8, x8, x3
    b js_parse_assign.c_store_int

js_parse_assign.c_flt:
    mov x0, x21
    call val_to_f64
    str d0, [x28, #48]
    add x0, x28, #24
    call val_to_f64
    mov v1.d[0], v0.d[0]
    ldr d0, [x28, #48]
    cmp w22, #20    // cmp r13d, TOK_PLUSEQ
    b.eq js_parse_assign.cf_add
    cmp w22, #21    // cmp r13d, TOK_MINUSEQ
    b.eq js_parse_assign.cf_sub
    cmp w22, #22    // cmp r13d, TOK_STAREQ
    b.eq js_parse_assign.cf_mul
    fdiv d0, d0, d1
    b js_parse_assign.cf_st
js_parse_assign.cf_add:
    fadd d0, d0, d1
    b js_parse_assign.cf_st
js_parse_assign.cf_sub:
    fsub d0, d0, d1
    b js_parse_assign.cf_st
js_parse_assign.cf_mul:
    fmul d0, d0, d1
js_parse_assign.cf_st:
    mov w14, #7    // mov dword [r12 + VAL_TYPE], JVT_FLOAT
    str w14, [x21]
    str d0, [x21, #8]    // movsd [r12 + VAL_DATA], xmm0
    b js_parse_assign.do_store

js_parse_assign.pe_str:
    mov x0, x19
    mov x1, x21
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    mov x0, x19
    add x1, x28, #24
    add x2, x28, #64
    add x3, x28, #72
    call val_to_str
    ldr x1, [x28, #56]
    ldr x15, [x28, #72]
    add x1, x1, x15
    add x1, x1, #1
    mov x0, x19
    call vm_arena_alloc
    cbz x8, js_parse_assign.done
    str x8, [x28, #-8]!
    mov x0, x8
    ldr x1, [x28, #56]
    ldr x2, [x28, #64]
    call mem_copy
    ldr x0, [x28]
    ldr x15, [x28, #64]
    add x0, x0, x15
    ldr x1, [x28, #72]
    ldr x2, [x28, #80]
    call mem_copy
    ldr x8, [x28], #8
    ldr x3, [x28, #56]
    ldr x15, [x28, #72]
    add x3, x3, x15
    strb wzr, [x8, x3]
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    str x3, [x21, #16]    // mov [r12 + VAL_LEN], rcx
    b js_parse_assign.do_store

js_parse_assign.plain_assign:
    mov x0, x21
    add x1, x28, #24
    call val_copy

js_parse_assign.do_store:
    mov x0, x19
    mov x1, x28
    mov x2, x21
    call js_lval_store
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE

js_parse_assign.done:
    add x28, x28, #88
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Comma operator: expr1, expr2, ... (CRITICAL for minified Preact, React 18, htmx!)
js_parse_expr:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    call js_parse_assign
js_parse_expr.comma_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_expr.done
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_parse_expr.done
    mov x0, x19
    call js_lex_next
    str wzr, [x19, #144]    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_NONE
    mov x0, x19
    mov x1, x21
    call js_parse_assign
    b js_parse_expr.comma_loop
js_parse_expr.done:
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Recursive Destructuring Binder: js_bind_pattern(rdi=vm, rsi=val_ptr, edx=decl_mode)
// decl_mode: 0=let/const (vm_decl_var), 1=var (vm_decl_var_fn), 2=assign (vm_set_var)
// Handles `{ a, b: c = 1, ...rest }` and `[x, y = 2, ...rest]`!
// ============================================================================
js_bind_pattern:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #96    // [rsp..23]=elem_val, [rsp+24..47]=tmp, [rsp+48]=kp, [rsp+56]=kl, [rsp+64]=idx, [rsp+72]=used_arr
    mov x19, x0
    mov x21, x1    // rhs val_ptr
    mov w22, w2    // decl_mode

    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #6    // cmp eax, TOK_LBRACE
    b.eq js_bind_pattern.bp_obj
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.eq js_bind_pattern.bp_arr
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.ne js_bind_pattern.done
    ldr x23, [x19, #72]    // mov r14, [rbx + VM_TOK_PTR]
    ldr x24, [x19, #80]    // mov r15, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.done
    mov x0, x19
    mov x1, x23
    mov x2, x24
    mov x3, x21
    call js_bind_pattern.store_id
    b js_bind_pattern.done

js_bind_pattern.bp_obj:
    mov x0, x19
    call js_lex_next    // consume '{'
// Track consumed keys in a small temp array if needed for ...rest
    mov w14, #-1
    str w14, [x28, #72]
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.bpo_l
    // cmp dword [r12 + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbnz w14, js_bind_pattern.bpo_ok
    mov x0, x19
    mov w1, #43    // mov esi, OBJ_TYPEERROR_CTOR
    adrp x2, s_err_null_obj_vm
    add x2, x2, :lo12:s_err_null_obj_vm
    mov w3, #42
    call es_throw_err
    b js_bind_pattern.done
js_bind_pattern.bpo_ok:
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #72]
js_bind_pattern.bpo_l:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_bind_pattern.done
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #7    // cmp eax, TOK_RBRACE
    b.eq js_bind_pattern.bpo_end
    // cmp eax, TOK_EOF
    cbz w8, js_bind_pattern.done
// Rest property: ...rest
    cmp w8, #48    // cmp eax, TOK_DOTDOTDOT
    b.eq js_bind_pattern.bpo_rest
// Property key (ident, str, or keyword)
    ldr x23, [x19, #72]    // mov r14, [rbx + VM_TOK_PTR]  ; key_ptr
    ldr x24, [x19, #80]    // mov r15, [rbx + VM_TOK_LEN]  ; key_len
    str x23, [x28, #48]
    str x24, [x28, #56]
    mov x0, x19
    call js_lex_next
// Record key as consumed
    ldr w14, [x28, #72]
    cmp w14, #0
    b.lt js_bind_pattern.bpo_fetch
    mov w14, #2    // mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    str x23, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r14
    str x24, [x28, #40]    // mov [rsp + 24 + VAL_LEN], r15
    mov x0, x19
    ldr w1, [x28, #72]
    add x2, x28, #24
    call vm_harr_push
js_bind_pattern.bpo_fetch:
    mov x0, x28
    call val_set_null
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.bpo_target
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_bind_pattern.bpo_target
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    ldr x2, [x28, #48]
    ldr x3, [x28, #56]
    mov x4, x28
    call vm_hobj_get
js_bind_pattern.bpo_target:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COLON
    cmp w14, #12
    b.ne js_bind_pattern.bpo_shorthand
    mov x0, x19
    call js_lex_next    // consume ':'
// Target may be nested pattern or ident with optional `= default`
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #6    // cmp eax, TOK_LBRACE
    b.eq js_bind_pattern.bpo_nest
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.eq js_bind_pattern.bpo_nest
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.ne js_bind_pattern.bp_err
    ldr x23, [x19, #72]    // mov r14, [rbx + VM_TOK_PTR]
    ldr x24, [x19, #80]    // mov r15, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    b js_bind_pattern.bpo_def
js_bind_pattern.bpo_nest:
    mov x0, x19
    mov x1, x28
    mov w2, w22
    call js_bind_pattern
    b js_bind_pattern.bpo_comma
js_bind_pattern.bpo_shorthand:
    ldr x23, [x28, #48]
    ldr x24, [x28, #56]
js_bind_pattern.bpo_def:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    cmp w14, #19
    b.ne js_bind_pattern.bpo_store
    mov x0, x19
    call js_lex_next
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.bpo_skip_d
    // cmp dword [rsp + VAL_TYPE], JVT_NULL
    ldr w14, [x28]
    cbnz w14, js_bind_pattern.bpo_skip_d
    // cmp qword [rsp + VAL_DATA], 0
    ldr x14, [x28, #8]
    cbnz x14, js_bind_pattern.bpo_skip_d
    mov x0, x19
    mov x1, x28
    call js_parse_assign
    b js_bind_pattern.bpo_store
js_bind_pattern.bpo_skip_d:
    str x22, [x28, #-8]!
    ldr w22, [x19, #48]    // mov r13d, [rbx + VM_SKIPPING]
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    add x1, x28, #32
    call js_parse_assign
    str w22, [x19, #48]    // mov [rbx + VM_SKIPPING], r13d
    ldr x22, [x28], #8
js_bind_pattern.bpo_store:
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.bpo_comma
    mov x0, x19
    mov x1, x23
    mov x2, x24
    mov x3, x28
    call js_bind_pattern.store_id
js_bind_pattern.bpo_comma:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.eq js_bind_pattern.bpo_cnext
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RBRACE
    cmp w14, #7
    b.eq js_bind_pattern.bpo_end
    b js_bind_pattern.bp_err
js_bind_pattern.bpo_cnext:
    mov x0, x19
    call js_lex_next
    b js_bind_pattern.bpo_l
js_bind_pattern.bpo_rest:
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_bind_pattern.bp_err
    ldr x23, [x19, #72]    // mov r14, [rbx + VM_TOK_PTR]
    ldr x24, [x19, #80]    // mov r15, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.bpo_comma
    mov x0, x19
    call vm_hobj_new
    str w8, [x28, #80]
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_bind_pattern.bpo_r_st
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x4, x19, x3    // lea r8, [rbx + VM_OBJS_OFF + rcx]
    add x4, x4, #4288512
    mov w3, #0
js_bind_pattern.bpor_l:
    ldr w15, [x4]    // cmp ecx, [r8 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs js_bind_pattern.bpo_r_st
    mov x13, #40    // imul rax, rcx, PROP_SIZE
    mul x8, x3, x13
    stp x4, x3, [x28, #-16]!
    str x8, [x28, #-8]!
// Check if key already consumed in [rsp+72]
    add x16, x4, x8    // mov r9, [r8 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x5, [x16, #24]
    add x16, x4, x8    // mov r10, [r8 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x9, [x16, #32]
    ldr w2, [x28, #96]
    lsl x2, x2, #5
    add x16, x19, x2    // mov r11d, [rbx + VM_ARRS_OFF + rdx + HARR_LEN]
    add x16, x16, #3686400
    ldr w10, [x16, #3328]
    add x16, x19, x2    // mov rdx, [rbx + VM_ARRS_OFF + rdx + HARR_DATA]
    add x16, x16, #3686400
    ldr x2, [x16, #3336]
    mov w1, #0
js_bind_pattern.bpor_chk:
    cmp w1, w10
    b.hs js_bind_pattern.bpor_cp
    mov x13, #24    // imul rdi, rsi, VAL_SIZE
    mul x0, x1, x13
    add x16, x2, x0    // cmp [rdx + rdi + VAL_LEN], r10
    ldr x14, [x16, #16]
    cmp x14, x9
    b.ne js_bind_pattern.bpor_cn
    stp x2, x1, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    add x16, x2, x0    // mov rdi, [rdx + rdi + VAL_DATA]
    ldr x0, [x16, #8]
    mov x1, x9
    mov x2, x5
    mov x3, x9
    call str_eq
    ldp x10, x9, [x28], #16
    ldp x5, x2, [x28], #16
    ldr x1, [x28], #8
    cbnz w8, js_bind_pattern.bpor_skip
js_bind_pattern.bpor_cn:
    add w1, w1, #1
    b js_bind_pattern.bpor_chk
js_bind_pattern.bpor_cp:
    ldp x8, x4, [x28], #16
    stp x8, x4, [x28, #-16]!
    mov x0, x19
    ldr w1, [x28, #104]
    add x16, x4, x8    // mov rdx, [r8 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x2, [x16, #24]
    add x16, x4, x8    // mov rcx, [r8 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x3, [x16, #32]
    add x4, x4, x8    // lea r8, [r8 + HOBJ_PROPS + rax + PROP_VAL]
    add x4, x4, #40
    call vm_hobj_set
js_bind_pattern.bpor_skip:
    ldp x8, x4, [x28], #16
    ldr x3, [x28], #8
    add w3, w3, #1
    b js_bind_pattern.bpor_l
js_bind_pattern.bpo_r_st:
    mov x0, x19
    mov x1, x23
    mov x2, x24
    mov x3, x28
    call js_bind_pattern.store_id
    b js_bind_pattern.bpo_comma
js_bind_pattern.bpo_end:
    mov x0, x19
    call js_lex_next
    b js_bind_pattern.done

js_bind_pattern.bp_arr:
    mov x0, x19
    call js_lex_next    // consume '['
    str xzr, [x28, #64]    // idx = 0
js_bind_pattern.bpa_l:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_bind_pattern.done
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #36    // cmp eax, TOK_RBRACK
    b.eq js_bind_pattern.bpa_end
    // cmp eax, TOK_EOF
    cbz w8, js_bind_pattern.done
// Elided hole: [, b]
    cmp w8, #9    // cmp eax, TOK_COMMA
    b.ne js_bind_pattern.bpa_chk_rest
    ldr x14, [x28, #64]
    add x14, x14, #1
    str x14, [x28, #64]
    mov x0, x19
    call js_lex_next
    b js_bind_pattern.bpa_l
js_bind_pattern.bpa_chk_rest:
    cmp w8, #48    // cmp eax, TOK_DOTDOTDOT
    b.eq js_bind_pattern.bpa_rest
// Fetch element at [rsp+64]
    mov x0, x28
    call val_set_null
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.bpa_bind
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne js_bind_pattern.bpa_bind
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    ldr x2, [x28, #64]
    mov x3, x28
    call vm_harr_get
js_bind_pattern.bpa_bind:
    ldr x14, [x28, #64]
    add x14, x14, #1
    str x14, [x28, #64]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #6    // cmp eax, TOK_LBRACE
    b.eq js_bind_pattern.bpa_nest
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.eq js_bind_pattern.bpa_nest
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.ne js_bind_pattern.bp_err
    ldr x23, [x19, #72]    // mov r14, [rbx + VM_TOK_PTR]
    ldr x24, [x19, #80]    // mov r15, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    cmp w14, #19
    b.ne js_bind_pattern.bpa_store
    mov x0, x19
    call js_lex_next
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.bpa_skip_d
    // cmp dword [rsp + VAL_TYPE], JVT_NULL
    ldr w14, [x28]
    cbnz w14, js_bind_pattern.bpa_skip_d
    // cmp qword [rsp + VAL_DATA], 0
    ldr x14, [x28, #8]
    cbnz x14, js_bind_pattern.bpa_skip_d
    mov x0, x19
    mov x1, x28
    call js_parse_assign
    b js_bind_pattern.bpa_store
js_bind_pattern.bpa_skip_d:
    str x22, [x28, #-8]!
    ldr w22, [x19, #48]    // mov r13d, [rbx + VM_SKIPPING]
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    add x1, x28, #32
    call js_parse_assign
    str w22, [x19, #48]    // mov [rbx + VM_SKIPPING], r13d
    ldr x22, [x28], #8
js_bind_pattern.bpa_store:
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.bpa_comma
    mov x0, x19
    mov x1, x23
    mov x2, x24
    mov x3, x28
    call js_bind_pattern.store_id
    b js_bind_pattern.bpa_comma
js_bind_pattern.bpa_nest:
    mov x0, x19
    mov x1, x28
    mov w2, w22
    call js_bind_pattern
js_bind_pattern.bpa_comma:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.eq js_bind_pattern.bpa_cnext
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RBRACK
    cmp w14, #36
    b.eq js_bind_pattern.bpa_end
    b js_bind_pattern.bp_err
js_bind_pattern.bpa_cnext:
    mov x0, x19
    call js_lex_next
    b js_bind_pattern.bpa_l
js_bind_pattern.bpa_rest:
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_bind_pattern.bp_err
    ldr x23, [x19, #72]    // mov r14, [rbx + VM_TOK_PTR]
    ldr x24, [x19, #80]    // mov r15, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_bind_pattern.bpa_comma
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #80]
    mov w14, #9    // mov dword [rsp + VAL_TYPE], JVT_ARR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne js_bind_pattern.bpa_rst
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r8d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    ldr x3, [x28, #64]
js_bind_pattern.bpar_l:
    cmp w3, w4
    b.hs js_bind_pattern.bpa_rst
    stp x4, x3, [x28, #-16]!
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    mov w2, w3
    add x3, x28, #40
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #96]
    add x2, x28, #40
    call vm_harr_push
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b js_bind_pattern.bpar_l
js_bind_pattern.bpa_rst:
    mov x0, x19
    mov x1, x23
    mov x2, x24
    mov x3, x28
    call js_bind_pattern.store_id
    b js_bind_pattern.bpa_comma
js_bind_pattern.bpa_end:
    mov x0, x19
    call js_lex_next
    b js_bind_pattern.done
js_bind_pattern.bp_err:
    mov w14, #1    // mov dword [rbx + VM_ERROR], 1
    str w14, [x19, #36]
    b js_bind_pattern.done

js_bind_pattern.done:
    add x28, x28, #96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

js_bind_pattern.store_id:
    cbz w22, vm_decl_var
    cmp w22, #1
    b.eq vm_decl_var_fn
    b vm_set_var

// ============================================================================
// Statement Parser: js_parse_stmt(rdi=vm)
// Supports lexical block scoping, destructuring, switch/case/default,
// do...while, for...in, for...of, labeled statements, try/catch/finally!
// ============================================================================
js_parse_stmt:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=val, [rsp+24..143]=loop/try/switch/for-in-of saved state
    sub x28, x28, #160
    mov x19, x0

    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.done
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.s_dispatch
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.done
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbnz w14, js_parse_stmt.done
js_parse_stmt.s_dispatch:

    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    // cmp eax, TOK_EOF
    cbz w8, js_parse_stmt.done
    cmp w8, #8    // cmp eax, TOK_SEMI
    b.eq js_parse_stmt.s_empty
    cmp w8, #6    // cmp eax, TOK_LBRACE
    b.eq js_parse_stmt.s_block
    cmp w8, #50    // cmp eax, KW_LET
    b.eq js_parse_stmt.s_let
    cmp w8, #52    // cmp eax, KW_CONST
    b.eq js_parse_stmt.s_let
    cmp w8, #51    // cmp eax, KW_VAR
    b.eq js_parse_stmt.s_var
    cmp w8, #53    // cmp eax, KW_IF
    b.eq js_parse_stmt.s_if
    cmp w8, #55    // cmp eax, KW_WHILE
    b.eq js_parse_stmt.s_while
    cmp w8, #100    // cmp eax, KW_DO
    b.eq js_parse_stmt.s_dowhile
    cmp w8, #56    // cmp eax, KW_FOR
    b.eq js_parse_stmt.s_for
    cmp w8, #101    // cmp eax, KW_SWITCH
    b.eq js_parse_stmt.s_switch
    cmp w8, #57    // cmp eax, KW_FUNCTION
    b.eq js_parse_stmt.s_func
    cmp w8, #72    // cmp eax, KW_CLASS
    b.eq js_parse_stmt.s_class
    cmp w8, #76    // cmp eax, KW_ASYNC
    b.eq js_parse_stmt.s_async
    cmp w8, #58    // cmp eax, KW_RETURN
    b.eq js_parse_stmt.s_return
    cmp w8, #64    // cmp eax, KW_TRY
    b.eq js_parse_stmt.s_try
    cmp w8, #67    // cmp eax, KW_THROW
    b.eq js_parse_stmt.s_throw
    cmp w8, #69    // cmp eax, KW_BREAK
    b.eq js_parse_stmt.s_break
    cmp w8, #70    // cmp eax, KW_CONTINUE
    b.eq js_parse_stmt.s_continue
    cmp w8, #71    // cmp eax, KW_UNSUP
    b.eq js_parse_stmt.s_unsup
    cmp w8, #99    // cmp eax, TOK_BAD
    b.eq js_parse_stmt.s_unsup

// Check for labeled statement: `ident : stmt` (used in React 18 & Preact!)
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.ne js_parse_stmt.s_chk_arr_destr_assign
// Peek if next byte after whitespace is ':'
    ldr x4, [x19, #8]    // mov r8, [rbx + VM_SRC]
    ldr x5, [x19, #16]    // mov r9, [rbx + VM_SRC_LEN]
    ldr x9, [x19, #24]    // mov r10, [rbx + VM_POS]
js_parse_stmt.lbl_ws:
    cmp x9, x5
    b.hs js_parse_stmt.s_expr_stmt
    ldrb w14, [x4, x9]
    cmp w14, #32
    b.hi js_parse_stmt.lbl_chk
    add x9, x9, #1
    b js_parse_stmt.lbl_ws
js_parse_stmt.lbl_chk:
    ldrb w14, [x4, x9]
    cmp w14, #58
    b.ne js_parse_stmt.s_expr_stmt
// Labeled statement! Save label in VM_CUR_LBL_P/L and execute inner stmt
    ldr x21, [x19, #72]    // mov r12, [rbx + VM_TOK_PTR]
    ldr x22, [x19, #80]    // mov r13, [rbx + VM_TOK_LEN]
    str x21, [x19, #440]    // mov [rbx + VM_CUR_LBL_P], r12
    str x22, [x19, #448]    // mov [rbx + VM_CUR_LBL_L], r13
    mov x0, x19
    call js_lex_next    // consume label ident
    mov x0, x19
    call js_lex_next    // consume ':'
    mov x0, x19
    call js_parse_stmt
// If labeled break matched THIS label, clear VM_BREAK_FLAG!
    ldr w14, [x19, #260]    // cmp dword [rbx + VM_BREAK_FLAG], 1
    cmp w14, #1
    b.ne js_parse_stmt.lbl_clr
    // cmp qword [rbx + VM_BREAK_LBL_L], 0
    ldr x14, [x19, #432]
    cbz x14, js_parse_stmt.lbl_clr
    ldr x14, [x19, #432]    // cmp [rbx + VM_BREAK_LBL_L], r13
    cmp x14, x22
    b.ne js_parse_stmt.lbl_clr
    ldr x0, [x19, #424]    // mov rdi, [rbx + VM_BREAK_LBL_P]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    cbz w8, js_parse_stmt.lbl_clr
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    str xzr, [x19, #432]    // mov qword [rbx + VM_BREAK_LBL_L], 0
js_parse_stmt.lbl_clr:
    str xzr, [x19, #448]    // mov qword [rbx + VM_CUR_LBL_L], 0
    b js_parse_stmt.done

js_parse_stmt.s_chk_arr_destr_assign:
// Check array destructuring assignment `[a, b] = expr`
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.ne js_parse_stmt.s_expr_stmt
// Scan balanced '[...]' to see if immediately followed by '=' (not '==')
    ldr x4, [x19, #8]    // mov r8, [rbx + VM_SRC]
    ldr x5, [x19, #16]    // mov r9, [rbx + VM_SRC_LEN]
    ldr x9, [x19, #24]    // mov r10, [rbx + VM_POS]
    mov w3, #1
js_parse_stmt.ada_sc:
    cmp x9, x5
    b.hs js_parse_stmt.s_expr_stmt
    ldrb w14, [x4, x9]
    bfi x8, x14, #0, #8
    add x9, x9, #1
    and w14, w8, #0xff
    cmp w14, #91
    b.ne js_parse_stmt.ada_rb
    add w3, w3, #1
    b js_parse_stmt.ada_sc
js_parse_stmt.ada_rb:
    and w14, w8, #0xff
    cmp w14, #93
    b.ne js_parse_stmt.ada_sc
    subs w3, w3, #1
    b.ne js_parse_stmt.ada_sc
js_parse_stmt.ada_ws:
    cmp x9, x5
    b.hs js_parse_stmt.s_expr_stmt
    ldrb w14, [x4, x9]
    cmp w14, #32
    b.hi js_parse_stmt.ada_eq
    add x9, x9, #1
    b js_parse_stmt.ada_ws
js_parse_stmt.ada_eq:
    ldrb w14, [x4, x9]
    cmp w14, #61
    b.ne js_parse_stmt.s_expr_stmt
    add x10, x9, #1
    cmp x10, x5
    b.hs js_parse_stmt.ada_yes
    ldrb w14, [x4, x10]
    cmp w14, #61
    b.eq js_parse_stmt.s_expr_stmt
js_parse_stmt.ada_yes:
// Save pattern start, evaluate RHS after '=', then run js_bind_pattern(mode=2)!
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #24]    // pattern start (after '[')
    add x9, x9, #1    // byte after '='
    str x9, [x19, #24]    // mov [rbx + VM_POS], r10
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28    // RHS value
    call js_parse_assign
// Save after-RHS pos/tok
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #32]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #40]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #48]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #56]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #64]
// Rewind to '[' and bind pattern
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov w14, #35    // mov dword [rbx + VM_TOK_KIND], TOK_LBRACK
    str w14, [x19, #68]
    mov x0, x19
    mov x1, x28
    mov w2, #2    // assign mode
    call js_bind_pattern
// Restore after-RHS lexer state
    ldr x8, [x28, #32]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #40]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #48]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #56]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #64]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
    b js_parse_stmt.opt_semi

js_parse_stmt.s_expr_stmt:
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.opt_semi
    add x0, x19, #120    // lea rdi, [rbx + VM_LAST_VAL]
    mov x1, x28
    call val_copy
    b js_parse_stmt.opt_semi

js_parse_stmt.s_empty:
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.done

js_parse_stmt.s_unsup:
    mov x0, x19
    adrp x1, err_syntax
    add x1, x1, :lo12:err_syntax
    call vm_set_error
    b js_parse_stmt.done

js_parse_stmt.s_block:
// Scan matching '}' so labeled break cleanly positions after this block!
    mov x14, #-1
    str x14, [x28, #24]
    mov x0, x19
    call vm_scan_brace
    cmp x8, #0
    b.mi js_parse_stmt.blk_c
    add x8, x8, #1
    str x8, [x28, #24]
js_parse_stmt.blk_c:
    mov x0, x19
    call js_lex_next    // consume '{'
    ldr w21, [x19, #364]    // mov r12d, [rbx + VM_CUR_SCOPE]
    ldr w22, [x19, #256]    // mov r13d, [rbx + VM_SCOPE_DEPTH]
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.blk_loop
    mov x0, x19
    mov w1, w21
    mov w2, #0    // is_fn_scope = 0 (block scope!)
    call vm_scope_new
    str w8, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], eax
    ldr w14, [x19, #256]    // inc dword [rbx + VM_SCOPE_DEPTH]
    add w14, w14, #1
    str w14, [x19, #256]
js_parse_stmt.blk_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.blk_unwind
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.blk_unwind
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbnz w14, js_parse_stmt.blk_break_seek
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RBRACE
    cmp w14, #7
    b.eq js_parse_stmt.blk_end
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_parse_stmt.s_unexp
    ldr x14, [x19, #24]    // push qword [rbx + VM_POS]
    str x14, [x28, #-8]!
    ldr x14, [x19, #68]    // push qword [rbx + VM_TOK_KIND]
    str x14, [x28, #-8]!
    mov x0, x19
    call js_parse_stmt
    ldp x3, x8, [x28], #16
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.blk_unwind
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.blk_unwind
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbnz w14, js_parse_stmt.blk_break_seek
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RBRACE
    cmp w14, #7
    b.eq js_parse_stmt.blk_end
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_parse_stmt.s_unexp
    ldr x15, [x19, #24]    // cmp rax, [rbx + VM_POS]
    cmp x8, x15
    b.ne js_parse_stmt.blk_loop
    ldr w15, [x19, #68]    // cmp ecx, [rbx + VM_TOK_KIND]
    cmp w3, w15
    b.ne js_parse_stmt.blk_loop
    mov w14, #1    // mov dword [rbx + VM_ERROR], 1
    str w14, [x19, #36]
    b js_parse_stmt.blk_unwind
js_parse_stmt.blk_break_seek:
    ldr x14, [x28, #24]
    cmp x14, #0
    b.lt js_parse_stmt.blk_unwind
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.blk_unwind
js_parse_stmt.blk_end:
    mov x0, x19
    call js_lex_next
js_parse_stmt.blk_unwind:
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.done
    str w21, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], r12d
    str w22, [x19, #256]    // mov [rbx + VM_SCOPE_DEPTH], r13d
    b js_parse_stmt.done

js_parse_stmt.s_let:
    str wzr, [x28, #120]    // let/const -> block scope
    b js_parse_stmt.s_var_common
js_parse_stmt.s_var:
    mov w14, #1    // var -> function scope!
    str w14, [x28, #120]
js_parse_stmt.s_var_common:
    mov x0, x19
    call js_lex_next
js_parse_stmt.var_loop:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #6    // cmp eax, TOK_LBRACE
    b.eq js_parse_stmt.var_destr
    cmp w8, #35    // cmp eax, TOK_LBRACK
    b.eq js_parse_stmt.var_destr
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.ne js_parse_stmt.s_unexp
    ldr x21, [x19, #72]    // mov r12, [rbx + VM_TOK_PTR]
    ldr x22, [x19, #80]    // mov r13, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    mov x0, x28
    call val_set_null
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    cmp w14, #19
    b.ne js_parse_stmt.var_decl
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_assign
js_parse_stmt.var_decl:
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.var_more
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x28
    ldr w14, [x28, #120]
    cbnz w14, js_parse_stmt.vd_fn
    call vm_decl_var
    b js_parse_stmt.var_more
js_parse_stmt.vd_fn:
    call vm_decl_var_fn
    b js_parse_stmt.var_more

js_parse_stmt.var_destr:
// Save pattern start token & pos, skip pattern to '=', eval RHS, then rewind & bind!
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #24]
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #32]
// Skip balanced pattern using VM_SKIPPING=1
    ldr w23, [x19, #48]    // mov r14d, [rbx + VM_SKIPPING]
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    mov x1, x28
    mov w2, #0
    call js_bind_pattern
    str w23, [x19, #48]    // mov [rbx + VM_SKIPPING], r14d
    mov x0, x28
    call val_set_null
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_ASSIGN
    cmp w14, #19
    b.ne js_parse_stmt.var_more
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_assign
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.var_more
// Save post-RHS lexer state
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #40]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #48]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #56]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #64]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #72]
// Rewind and bind!
    ldr w8, [x28, #24]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #32]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov x0, x19
    mov x1, x28
    ldr w2, [x28, #120]
    call js_bind_pattern
// Restore post-RHS lexer state
    ldr x8, [x28, #40]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #48]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #56]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #64]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #72]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax

js_parse_stmt.var_more:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne js_parse_stmt.opt_semi
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.var_loop

js_parse_stmt.s_if:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov w1, #4    // mov esi, TOK_LPAREN
    call js_expect
    cbz w8, js_parse_stmt.done
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    cbz w8, js_parse_stmt.done

    ldr w21, [x19, #48]    // mov r12d, [rbx + VM_SKIPPING]
    cbnz w21, js_parse_stmt.if_skip_both
    mov x0, x28
    call val_is_truthy
    cbz w8, js_parse_stmt.if_false
    mov x0, x19
    call js_parse_stmt
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_ELSE
    cmp w14, #54
    b.ne js_parse_stmt.done
    mov x0, x19
    call js_lex_next
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    b js_parse_stmt.done
js_parse_stmt.if_false:
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_ELSE
    cmp w14, #54
    b.ne js_parse_stmt.done
    mov x0, x19
    call js_lex_next
    mov x0, x19
    call js_parse_stmt
    b js_parse_stmt.done
js_parse_stmt.if_skip_both:
    mov x0, x19
    call js_parse_stmt
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_ELSE
    cmp w14, #54
    b.ne js_parse_stmt.done
    mov x0, x19
    call js_lex_next
    mov x0, x19
    call js_parse_stmt
    b js_parse_stmt.done

js_parse_stmt.s_while:
    mov x0, x19
    call js_lex_next
    ldr w21, [x19, #48]    // mov r12d, [rbx + VM_SKIPPING]
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    cmp w14, #4
    b.ne js_parse_stmt.s_unexp
    ldr x22, [x19, #24]    // mov r13, [rbx + VM_POS]
    cbnz w21, js_parse_stmt.while_skip_once

js_parse_stmt.while_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.done
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.done
    str x22, [x19, #24]    // mov [rbx + VM_POS], r13
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.done
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    cbz w8, js_parse_stmt.done
    mov x0, x28
    call val_is_truthy
    cbz w8, js_parse_stmt.while_exit
// Save body start pos so break/continue can skip cleanly
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #64]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #72]
    mov x0, x19
    call js_parse_stmt
    ldr w8, [x19, #260]    // mov eax, [rbx + VM_BREAK_FLAG]
    cbz w8, js_parse_stmt.while_loop
    // cmp qword [rbx + VM_BREAK_LBL_L], 0
    ldr x14, [x19, #432]
    cbnz x14, js_parse_stmt.while_lbl_brk
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    cmp w8, #2    // continue -> next iteration
    b.eq js_parse_stmt.while_loop
// break -> re-seek body start and skip body once
    ldr x8, [x28, #64]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #72]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    b js_parse_stmt.while_exit
js_parse_stmt.while_lbl_brk:
// Labeled break/continue: skip remaining body while preserving VM_BREAK_FLAG for outer label!
    str x8, [x28, #-8]!
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    ldr x8, [x28, #72]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #80]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    ldr x8, [x28], #8
    str w8, [x19, #260]    // mov [rbx + VM_BREAK_FLAG], eax
    b js_parse_stmt.done

js_parse_stmt.while_exit:
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    b js_parse_stmt.done

js_parse_stmt.while_skip_once:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    mov x0, x19
    call js_parse_stmt
    b js_parse_stmt.done

// --- do { ... } while (cond) ---
js_parse_stmt.s_dowhile:
    mov x0, x19
    call js_lex_next    // consume 'do'
    ldr w21, [x19, #48]    // mov r12d, [rbx + VM_SKIPPING]
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #24]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #32]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #40]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #48]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #56]
    cbnz w21, js_parse_stmt.dw_skip_once
js_parse_stmt.dw_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.done
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.done
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #32]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #40]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #48]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #56]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
    mov x0, x19
    call js_parse_stmt
    ldr w8, [x19, #260]    // mov eax, [rbx + VM_BREAK_FLAG]
    cbz w8, js_parse_stmt.dw_cond
    // cmp qword [rbx + VM_BREAK_LBL_L], 0
    ldr x14, [x19, #432]
    cbnz x14, js_parse_stmt.dw_lbl_brk
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    cmp w8, #2    // continue -> check while(cond)
    b.eq js_parse_stmt.dw_cond
// break -> skip remaining body/while(cond)
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #32]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_WHILE
    cmp w14, #55
    b.ne js_parse_stmt.dw_rest_s
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.dw_skip_cond
js_parse_stmt.dw_lbl_brk:
    str x8, [x28, #-8]!
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    ldr x8, [x28, #32]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #40]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_WHILE
    cmp w14, #55
    b.ne js_parse_stmt.dw_lb_rest
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov w1, #4    // mov esi, TOK_LPAREN
    call js_expect
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
js_parse_stmt.dw_lb_rest:
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    ldr x8, [x28], #8
    str w8, [x19, #260]    // mov [rbx + VM_BREAK_FLAG], eax
    b js_parse_stmt.done
js_parse_stmt.dw_skip_cond:
    mov x0, x19
    mov w1, #4    // mov esi, TOK_LPAREN
    call js_expect
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
js_parse_stmt.dw_rest_s:
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    b js_parse_stmt.opt_semi
js_parse_stmt.dw_cond:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.done
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.done
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_WHILE
    cmp w14, #55
    b.ne js_parse_stmt.s_unexp
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov w1, #4    // mov esi, TOK_LPAREN
    call js_expect
    cbz w8, js_parse_stmt.done
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    cbz w8, js_parse_stmt.done
    mov x0, x28
    call val_is_truthy
    cbnz w8, js_parse_stmt.dw_loop
    b js_parse_stmt.opt_semi
js_parse_stmt.dw_skip_once:
    mov x0, x19
    call js_parse_stmt
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_WHILE
    cmp w14, #55
    b.ne js_parse_stmt.opt_semi
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov w1, #4    // mov esi, TOK_LPAREN
    call js_expect
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    b js_parse_stmt.opt_semi

// --- switch (expr) { case v: ... default: ... } ---
js_parse_stmt.s_switch:
    mov x0, x19
    call js_lex_next    // consume 'switch'
    mov x0, x19
    mov w1, #4    // mov esi, TOK_LPAREN
    call js_expect
    cbz w8, js_parse_stmt.done
    mov x0, x19
    mov x1, x28    // discriminant value in [rsp..23]
    call js_parse_expr
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    cbz w8, js_parse_stmt.done
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LBRACE
    cmp w14, #6
    b.ne js_parse_stmt.s_unexp
// Scan matching '}' so break jumps straight out cleanly!
    mov x0, x19
    call vm_scan_brace
    cmp x8, #0
    b.mi js_parse_stmt.s_unexp
    add x8, x8, #1
    str x8, [x28, #24]    // pos right after switch's '}'
    mov x0, x19
    call js_lex_next    // consume '{'

    ldr w21, [x19, #48]    // mov r12d, [rbx + VM_SKIPPING]
    cbnz w21, js_parse_stmt.sw_skip_body
// Pass 1: find matching case (or remember default pos)
    mov w23, #0    // matched = 0
    str xzr, [x28, #32]    // default_pos = 0 (not seen)
js_parse_stmt.sw_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.done
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.done
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbnz w14, js_parse_stmt.sw_break
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #7    // cmp eax, TOK_RBRACE
    b.eq js_parse_stmt.sw_end_pass
    // cmp eax, TOK_EOF
    cbz w8, js_parse_stmt.s_unexp
    cmp w8, #102    // cmp eax, KW_CASE
    b.eq js_parse_stmt.sw_case
    cmp w8, #103    // cmp eax, KW_DEFAULT
    b.eq js_parse_stmt.sw_default
// Statement inside case/default
    cbz w23, js_parse_stmt.sw_skip_st
    mov x0, x19
    call js_parse_stmt
    b js_parse_stmt.sw_loop
js_parse_stmt.sw_skip_st:
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
    b js_parse_stmt.sw_loop
js_parse_stmt.sw_case:
    mov x0, x19
    call js_lex_next    // consume 'case'
    cbnz w23, js_parse_stmt.sw_case_fall
    mov x0, x19
    add x1, x28, #96    // case val
    call js_parse_expr
    mov x0, x19
    mov w1, #12    // mov esi, TOK_COLON
    call js_expect
    cbz w8, js_parse_stmt.done
    mov x0, x28
    add x1, x28, #96
    call vm_val_strict_eq
    cbz w8, js_parse_stmt.sw_loop
    mov w23, #1    // matched!
    b js_parse_stmt.sw_loop
js_parse_stmt.sw_case_fall:
// Already matched (fallthrough): skip case expr & ':'
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    add x1, x28, #96
    call js_parse_expr
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
    mov x0, x19
    mov w1, #12    // mov esi, TOK_COLON
    call js_expect
    b js_parse_stmt.sw_loop
js_parse_stmt.sw_default:
    mov x0, x19
    call js_lex_next    // consume 'default'
    mov x0, x19
    mov w1, #12    // mov esi, TOK_COLON
    call js_expect
    cbz w8, js_parse_stmt.done
    cbnz w23, js_parse_stmt.sw_loop    // already falling through
// Record default body position in case no later `case` matches
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #32]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #40]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #48]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #56]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #64]
    b js_parse_stmt.sw_loop
js_parse_stmt.sw_end_pass:
// If no case matched and we saw a default:, jump to default and run!
    cbnz w23, js_parse_stmt.sw_exit_ok
    ldr x14, [x28, #32]
    cbz x14, js_parse_stmt.sw_exit_ok
    ldr x8, [x28, #32]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #40]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #48]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #56]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #64]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
    str xzr, [x28, #32]
    mov w23, #1
    b js_parse_stmt.sw_loop
js_parse_stmt.sw_break:
// Clear unlabeled break (only break == 1 with no label)
    ldr w14, [x19, #260]    // cmp dword [rbx + VM_BREAK_FLAG], 1
    cmp w14, #1
    b.ne js_parse_stmt.sw_exit_pos
    // cmp qword [rbx + VM_BREAK_LBL_L], 0
    ldr x14, [x19, #432]
    cbnz x14, js_parse_stmt.sw_exit_pos
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
js_parse_stmt.sw_exit_pos:
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.done
js_parse_stmt.sw_exit_ok:
    mov x0, x19
    call js_lex_next    // consume '}'
    b js_parse_stmt.done
js_parse_stmt.sw_skip_body:
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.done

// --- for (init; cond; step) OR for (k in obj) OR for (v of iterable) ---
js_parse_stmt.s_for:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov w1, #4    // mov esi, TOK_LPAREN
    call js_expect
    cbz w8, js_parse_stmt.done

    ldr w21, [x19, #48]    // mov r12d, [rbx + VM_SKIPPING]
    ldr w8, [x19, #364]    // mov eax, [rbx + VM_CUR_SCOPE]
    str w8, [x28, #80]
    ldr w8, [x19, #256]    // mov eax, [rbx + VM_SCOPE_DEPTH]
    str w8, [x28, #84]
    cbnz w21, js_parse_stmt.for_chk_inof
    mov x0, x19
    ldr w1, [x28, #80]
    mov w2, #0
    call vm_scope_new
    str w8, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], eax
    ldr w14, [x19, #256]    // inc dword [rbx + VM_SCOPE_DEPTH]
    add w14, w14, #1
    str w14, [x19, #256]

js_parse_stmt.for_chk_inof:
// Lookahead to detect `for ([var|let|const] ident in/of expr)`!
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #24]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #32]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #40]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #48]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #56]

    mov w14, #2    // decl_mode: 2=assign, 0=let/const, 1=var
    str w14, [x28, #120]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #51    // cmp eax, KW_VAR
    b.eq js_parse_stmt.fio_var
    cmp w8, #50    // cmp eax, KW_LET
    b.eq js_parse_stmt.fio_let
    cmp w8, #52    // cmp eax, KW_CONST
    b.eq js_parse_stmt.fio_let
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.eq js_parse_stmt.fio_id
    b js_parse_stmt.for_not_inof
js_parse_stmt.fio_var:
    mov w14, #1
    str w14, [x28, #120]
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.fio_id
js_parse_stmt.fio_let:
    str wzr, [x28, #120]
    mov x0, x19
    call js_lex_next
js_parse_stmt.fio_id:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_parse_stmt.for_restore_classic
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #96]    // loop var name ptr
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #104]    // loop var name len
    mov x0, x19
    call js_lex_next
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #104    // cmp eax, KW_IN
    b.eq js_parse_stmt.fio_is_in
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.ne js_parse_stmt.for_restore_classic
    ldr x14, [x19, #80]    // cmp qword [rbx + VM_TOK_LEN], 2
    cmp x14, #2
    b.ne js_parse_stmt.for_restore_classic
    ldr x3, [x19, #72]    // mov rcx, [rbx + VM_TOK_PTR]
    ldrh w14, [x3]
    mov w13, #26223
    cmp w14, w13
    b.ne js_parse_stmt.for_restore_classic
    mov w14, #1    // is_of = 1
    str w14, [x28, #124]
    b js_parse_stmt.fio_parse_rhs
js_parse_stmt.fio_is_in:
    str wzr, [x28, #124]    // is_of = 0 (for..in)
js_parse_stmt.fio_parse_rhs:
    mov x0, x19
    call js_lex_next    // consume 'in' / 'of'
    mov x0, x19
    mov x1, x28    // target obj/iterable in [rsp..23]
    call js_parse_expr
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    cbz w8, js_parse_stmt.for_pop_scope
    cbnz w21, js_parse_stmt.fio_skip_body
// Collect keys (for..in) or elements (for..of) into temp array [rsp+128]
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #128]
    ldr w14, [x28, #124]
    cmp w14, #1
    b.eq js_parse_stmt.fio_collect_of
// Collect keys for `for (k in obj)`
    ldr w8, [x28]    // mov eax, [rsp + VAL_TYPE]
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq js_parse_stmt.fio_in_hobj
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq js_parse_stmt.fio_in_arr
    b js_parse_stmt.fio_run
js_parse_stmt.fio_in_hobj:
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs js_parse_stmt.fio_run
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x4, x19, x3    // lea r8, [rbx + VM_OBJS_OFF + rcx]
    add x4, x4, #4288512
    mov w3, #0
js_parse_stmt.fio_ih_l:
    ldr w15, [x4]    // cmp ecx, [r8 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs js_parse_stmt.fio_run
    mov x13, #40    // imul rax, rcx, PROP_SIZE
    mul x8, x3, x13
    add x16, x4, x8    // mov r9, [r8 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x5, [x16, #24]
    add x16, x4, x8    // mov r10, [r8 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x9, [x16, #32]
// Skip internal __proto__ / __ctor__ / __super__
    cmp x9, #9
    b.ne js_parse_stmt.fio_ih_p
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    mov x0, x5
    mov w1, #9
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    call str_eq
    ldp x9, x5, [x28], #16
    ldp x4, x3, [x28], #16
    cbnz w8, js_parse_stmt.fio_ih_n
js_parse_stmt.fio_ih_p:
    stp x4, x3, [x28, #-16]!
    sub x28, x28, #32
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x5, [x28, #8]    // mov [rsp + VAL_DATA], r9
    str x9, [x28, #16]    // mov [rsp + VAL_LEN], r10
    mov x0, x19
    ldr w1, [x28, #176]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    ldp x4, x3, [x28], #16
js_parse_stmt.fio_ih_n:
    add w3, w3, #1
    b js_parse_stmt.fio_ih_l
js_parse_stmt.fio_in_arr:
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r8d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    mov w3, #0
js_parse_stmt.fio_ia_l:
    cmp w3, w4
    b.hs js_parse_stmt.fio_run
    stp x4, x3, [x28, #-16]!
    sub x28, x28, #48
    mov x0, x3
    add x1, x28, #24
    call i64_to_dec
    mov x0, x19
    add x1, x28, #24
    mov x2, x8
    str x8, [x28, #-8]!
    call vm_arena_strdup
    ldr x2, [x28], #8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x2, [x28, #16]    // mov [rsp + VAL_LEN], rdx
    mov x0, x19
    ldr w1, [x28, #192]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #48
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b js_parse_stmt.fio_ia_l
js_parse_stmt.fio_collect_of:
    mov x0, x19
    ldr w1, [x28, #128]
    mov x2, x28
    call vm_harr_push_spread
js_parse_stmt.fio_run:
// Save body start pos/tok
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #24]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #32]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #40]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #48]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #56]
    ldr w8, [x28, #128]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]  ; count
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    mov w24, #0
    cbz w23, js_parse_stmt.fio_skip_body
js_parse_stmt.fio_loop:
    cmp w24, w23
    b.hs js_parse_stmt.for_pop_scope
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.for_pop_scope
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.for_pop_scope
    mov x0, x19
    ldr w1, [x28, #128]
    mov w2, w24
    mov x3, x28
    call vm_harr_get
    mov x0, x19
    ldr x1, [x28, #96]
    ldr x2, [x28, #104]
    mov x3, x28
    ldr w8, [x28, #120]
    cbz w8, js_parse_stmt.fio_d0
    cmp w8, #1
    b.eq js_parse_stmt.fio_d1
    call vm_set_var
    b js_parse_stmt.fio_exec
js_parse_stmt.fio_d0:
    call vm_decl_var
    b js_parse_stmt.fio_exec
js_parse_stmt.fio_d1:
    call vm_decl_var_fn
js_parse_stmt.fio_exec:
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #32]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #40]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #48]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #56]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
    mov x0, x19
    call js_parse_stmt
    ldr w8, [x19, #260]    // mov eax, [rbx + VM_BREAK_FLAG]
    cbz w8, js_parse_stmt.fio_next
    // cmp qword [rbx + VM_BREAK_LBL_L], 0
    ldr x14, [x19, #432]
    cbnz x14, js_parse_stmt.fio_lbl_brk
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    cmp w8, #2
    b.eq js_parse_stmt.fio_next
// break -> skip body from start
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #32]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    b js_parse_stmt.fio_skip_body
js_parse_stmt.fio_lbl_brk:
    str x8, [x28, #-8]!
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    ldr x8, [x28, #32]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #40]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    ldr x8, [x28], #8
    str w8, [x19, #260]    // mov [rbx + VM_BREAK_FLAG], eax
    b js_parse_stmt.for_pop_scope
js_parse_stmt.fio_next:
    add w24, w24, #1
    b js_parse_stmt.fio_loop
js_parse_stmt.fio_skip_body:
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    b js_parse_stmt.for_pop_scope

js_parse_stmt.for_restore_classic:
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #32]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #40]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #48]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #56]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax
js_parse_stmt.for_not_inof:
js_parse_stmt.for_init_chk:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    cmp w14, #8
    b.eq js_parse_stmt.for_init_semi
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_LET
    cmp w14, #50
    b.eq js_parse_stmt.for_init_var
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_CONST
    cmp w14, #52
    b.eq js_parse_stmt.for_init_var
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_VAR
    cmp w14, #51
    b.eq js_parse_stmt.for_init_var
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    mov x0, x19
    mov w1, #8    // mov esi, TOK_SEMI
    call js_expect
    cbz w8, js_parse_stmt.for_pop_scope
    b js_parse_stmt.for_after_init
js_parse_stmt.for_init_var:
    mov x0, x19
    call js_parse_stmt
    b js_parse_stmt.for_after_init
js_parse_stmt.for_init_semi:
    mov x0, x19
    call js_lex_next

js_parse_stmt.for_after_init:
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #24]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #32]
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #40]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #48]
    ldr x8, [x19, #88]    // mov rax, [rbx + VM_TOK_INT]
    str x8, [x28, #56]

    cbnz w21, js_parse_stmt.for_skip_once

js_parse_stmt.for_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.for_pop_scope
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.for_pop_scope
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #32]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    ldr x8, [x28, #40]
    str x8, [x19, #72]    // mov [rbx + VM_TOK_PTR], rax
    ldr x8, [x28, #48]
    str x8, [x19, #80]    // mov [rbx + VM_TOK_LEN], rax
    ldr x8, [x28, #56]
    str x8, [x19, #88]    // mov [rbx + VM_TOK_INT], rax

    mov w23, #1
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    cmp w14, #8
    b.eq js_parse_stmt.for_cond_semi
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.for_pop_scope
    mov x0, x28
    call val_is_truthy
    mov w23, w8
js_parse_stmt.for_cond_semi:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    cmp w14, #8
    b.ne js_parse_stmt.s_unexp
    ldr x22, [x19, #24]    // mov r13, [rbx + VM_POS]
    mov x0, x19
    call js_lex_next

    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    cmp w14, #5
    b.eq js_parse_stmt.for_step_rp
    mov x0, x19
    mov x1, x28
    call js_parse_expr
js_parse_stmt.for_step_rp:
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    cbz w8, js_parse_stmt.for_pop_scope

    cbz w23, js_parse_stmt.for_exit
// Save body start in case of break
    ldr x8, [x19, #24]    // mov rax, [rbx + VM_POS]
    str x8, [x28, #64]
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    str w8, [x28, #72]
    mov x0, x19
    call js_parse_stmt
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.for_pop_scope
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.for_pop_scope
    ldr w8, [x19, #260]    // mov eax, [rbx + VM_BREAK_FLAG]
    cbz w8, js_parse_stmt.for_step
    // cmp qword [rbx + VM_BREAK_LBL_L], 0
    ldr x14, [x19, #432]
    cbnz x14, js_parse_stmt.for_lbl_brk
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    cmp w8, #2    // continue -> run step
    b.eq js_parse_stmt.for_step
// break -> re-seek body start and skip body
    ldr x8, [x28, #64]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #72]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    b js_parse_stmt.for_exit
js_parse_stmt.for_lbl_brk:
// Labeled break/continue: skip remaining body while preserving VM_BREAK_FLAG for outer label!
    str x8, [x28, #-8]!
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    ldr x8, [x28, #72]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    ldr w8, [x28, #80]
    str w8, [x19, #68]    // mov [rbx + VM_TOK_KIND], eax
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    ldr x8, [x28], #8
    str w8, [x19, #260]    // mov [rbx + VM_BREAK_FLAG], eax
    b js_parse_stmt.for_pop_scope

js_parse_stmt.for_step:
    str x22, [x19, #24]    // mov [rbx + VM_POS], r13
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    cmp w14, #5
    b.eq js_parse_stmt.for_loop
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    b js_parse_stmt.for_loop

js_parse_stmt.for_exit:
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
js_parse_stmt.for_pop_scope:
    cbnz w21, js_parse_stmt.done
    ldr w8, [x28, #80]
    str w8, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], eax
    ldr w8, [x28, #84]
    str w8, [x19, #256]    // mov [rbx + VM_SCOPE_DEPTH], eax
    b js_parse_stmt.done

js_parse_stmt.for_skip_once:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    cmp w14, #8
    b.eq js_parse_stmt.fs1
    mov x0, x19
    mov x1, x28
    call js_parse_expr
js_parse_stmt.fs1:
    mov x0, x19
    mov w1, #8    // mov esi, TOK_SEMI
    call js_expect
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    cmp w14, #5
    b.eq js_parse_stmt.fs2
    mov x0, x19
    mov x1, x28
    call js_parse_expr
js_parse_stmt.fs2:
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    mov x0, x19
    call js_parse_stmt
    b js_parse_stmt.done

// --- try { ... } catch (e) { ... } [finally { ... }] ---
js_parse_stmt.s_try:
    mov x0, x19
    call js_lex_next    // consume 'try'
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LBRACE
    cmp w14, #6
    b.ne js_parse_stmt.s_unexp
// Scan matching '}' BEFORE executing try block so mid-block errors jump right to catch!
    mov x0, x19
    call vm_scan_brace
    cmp x8, #0
    b.mi js_parse_stmt.s_unexp
    add x8, x8, #1
    str x8, [x28, #24]    // pos right after try's '}'
    ldr w21, [x19, #48]    // mov r12d, [rbx + VM_SKIPPING]
    ldr w8, [x19, #364]    // mov eax, [rbx + VM_CUR_SCOPE]
    str w8, [x28, #32]
    ldr w8, [x19, #256]    // mov eax, [rbx + VM_SCOPE_DEPTH]
    str w8, [x28, #36]

// Execute try block
    mov x0, x19
    call js_parse_stmt

// Check if exception or abrupt return/break/continue occurred inside try block
    mov w23, #0    // caught = 0
    cbnz w21, js_parse_stmt.try_chk_catch
    ldr w8, [x19, #36]    // mov eax, [rbx + VM_ERROR]
    cbnz w8, js_parse_stmt.try_handle_err
// If return/break/continue exited try block early, advance VM_POS past try's '}'
// so catch can be skipped and finally will ALWAYS execute!
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.try_abrupt_reseek
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbz w14, js_parse_stmt.try_chk_catch
js_parse_stmt.try_abrupt_reseek:
    ldr w8, [x28, #32]
    str w8, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], eax
    ldr w8, [x28, #36]
    str w8, [x19, #256]    // mov [rbx + VM_SCOPE_DEPTH], eax
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.try_chk_catch
js_parse_stmt.try_handle_err:
    mov w23, #1    // caught = 1
    cmp w8, #2
    b.eq js_parse_stmt.try_got_tval
// Runtime/parse error (VM_ERROR == 1): build JVT_STR from VM_ERR_MSG
    mov x0, x19
    add x1, x19, #168    // lea rsi, [rbx + VM_ERR_MSG]
    ldr w2, [x19, #232]    // mov edx, [rbx + VM_ERR_LEN]
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr w8, [x19, #232]    // mov eax, [rbx + VM_ERR_LEN]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    b js_parse_stmt.try_clear_err
js_parse_stmt.try_got_tval:
    mov x0, x28
    add x1, x19, #288    // lea rsi, [rbx + VM_THROW_VAL]
    call val_copy
js_parse_stmt.try_clear_err:
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    ldr w8, [x28, #32]
    str w8, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], eax
    ldr w8, [x28, #36]
    str w8, [x19, #256]    // mov [rbx + VM_SCOPE_DEPTH], eax
    ldr x8, [x28, #24]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov x0, x19
    call js_lex_next

js_parse_stmt.try_chk_catch:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_CATCH
    cmp w14, #65
    b.ne js_parse_stmt.try_chk_finally
    mov x0, x19
    call js_lex_next    // consume 'catch'
    str xzr, [x28, #40]    // err var name ptr
    str xzr, [x28, #48]    // err var name len
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    cmp w14, #4
    b.ne js_parse_stmt.catch_body
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_parse_stmt.s_unexp
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #40]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #48]
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov w1, #5    // mov esi, TOK_RPAREN
    call js_expect
    cbz w8, js_parse_stmt.done
js_parse_stmt.catch_body:
    cbz w23, js_parse_stmt.skip_catch
// Execute catch block with err var bound in its own lexical scope
    ldr w22, [x19, #364]    // mov r13d, [rbx + VM_CUR_SCOPE]
    ldr w24, [x19, #256]    // mov r15d, [rbx + VM_SCOPE_DEPTH]
    mov x0, x19
    mov w1, w22
    mov w2, #0
    call vm_scope_new
    str w8, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], eax
    ldr w14, [x19, #256]    // inc dword [rbx + VM_SCOPE_DEPTH]
    add w14, w14, #1
    str w14, [x19, #256]
    ldr x14, [x28, #48]
    cbz x14, js_parse_stmt.run_catch
    mov x0, x19
    ldr x1, [x28, #40]
    ldr x2, [x28, #48]
    mov x3, x28
    call vm_decl_var
js_parse_stmt.run_catch:
// Scan catch block matching '}' so abrupt return/throw in catch still reaches finally
    mov x14, #-1
    str x14, [x28, #56]
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LBRACE
    cmp w14, #6
    b.ne js_parse_stmt.rc_exec
    mov x0, x19
    call vm_scan_brace
    cmp x8, #0
    b.mi js_parse_stmt.rc_exec
    add x8, x8, #1
    str x8, [x28, #56]
js_parse_stmt.rc_exec:
    mov x0, x19
    call js_parse_stmt
    str w22, [x19, #364]    // mov [rbx + VM_CUR_SCOPE], r13d
    str w24, [x19, #256]    // mov [rbx + VM_SCOPE_DEPTH], r15d
    mov w23, #0    // handled by catch
// If catch exited abruptly (return/break/throw), reposition right after catch's '}'
    ldr x14, [x28, #56]
    cmp x14, #0
    b.lt js_parse_stmt.try_chk_finally
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.rc_reseek
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.rc_reseek
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbz w14, js_parse_stmt.try_chk_finally
js_parse_stmt.rc_reseek:
    ldr x8, [x28, #56]
    str x8, [x19, #24]    // mov [rbx + VM_POS], rax
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.try_chk_finally
js_parse_stmt.skip_catch:
// Skip catch block even if VM_RETURNING/VM_BREAK_FLAG is set
    ldr w22, [x19, #40]    // mov r13d, [rbx + VM_RETURNING]
    ldr w24, [x19, #260]    // mov r15d, [rbx + VM_BREAK_FLAG]
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    mov w14, #1    // mov dword [rbx + VM_SKIPPING], 1
    str w14, [x19, #48]
    mov x0, x19
    call js_parse_stmt
    str w21, [x19, #48]    // mov [rbx + VM_SKIPPING], r12d
    str w22, [x19, #40]    // mov [rbx + VM_RETURNING], r13d
    str w24, [x19, #260]    // mov [rbx + VM_BREAK_FLAG], r15d

js_parse_stmt.try_chk_finally:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_FINALLY
    cmp w14, #66
    b.ne js_parse_stmt.try_rethrow
    mov x0, x19
    call js_lex_next
    cbnz w21, js_parse_stmt.fin_skip
// Save pending abrupt completion (return/break/continue/throw) while running finally!
    sub x28, x28, #64
    ldr w8, [x19, #40]    // mov eax, [rbx + VM_RETURNING]
    str w8, [x28]
    ldr w8, [x19, #260]    // mov eax, [rbx + VM_BREAK_FLAG]
    str w8, [x28, #4]
    ldr w8, [x19, #36]    // mov eax, [rbx + VM_ERROR]
    str w8, [x28, #8]
    add x0, x28, #16
    add x1, x19, #96    // lea rsi, [rbx + VM_RET_VAL]
    call val_copy
    add x0, x28, #40
    add x1, x19, #288    // lea rsi, [rbx + VM_THROW_VAL]
    call val_copy
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    mov x0, x19
    call js_parse_stmt
// If finally itself did not abruptly complete, restore saved completion
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_stmt.fin_override
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_parse_stmt.fin_override
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbnz w14, js_parse_stmt.fin_override
    ldr w8, [x28]
    str w8, [x19, #40]    // mov [rbx + VM_RETURNING], eax
    ldr w8, [x28, #4]
    str w8, [x19, #260]    // mov [rbx + VM_BREAK_FLAG], eax
    ldr w8, [x28, #8]
    str w8, [x19, #36]    // mov [rbx + VM_ERROR], eax
    add x0, x19, #96    // lea rdi, [rbx + VM_RET_VAL]
    add x1, x28, #16
    call val_copy
    add x0, x19, #288    // lea rdi, [rbx + VM_THROW_VAL]
    add x1, x28, #40
    call val_copy
    b js_parse_stmt.fin_done
js_parse_stmt.fin_override:
    mov w23, #0    // finally's own throw/return overrides pending try throw
js_parse_stmt.fin_done:
    add x28, x28, #64
    b js_parse_stmt.try_rethrow
js_parse_stmt.fin_skip:
    mov x0, x19
    call js_parse_stmt
js_parse_stmt.try_rethrow:
    cbz w23, js_parse_stmt.done
// Uncaught exception (try without catch) -> re-raise
    add x0, x19, #288    // lea rdi, [rbx + VM_THROW_VAL]
    mov x1, x28
    call val_copy
    mov w14, #2    // mov dword [rbx + VM_ERROR], 2
    str w14, [x19, #36]
    b js_parse_stmt.done

// --- throw expr; ---
js_parse_stmt.s_throw:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_expr
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.opt_semi
    add x0, x19, #288    // lea rdi, [rbx + VM_THROW_VAL]
    mov x1, x28
    call val_copy
// Also populate VM_ERR_MSG in case uncaught!
    mov x0, x19
    mov x1, x28
    add x2, x28, #40
    add x3, x28, #48
    call val_to_str
    ldr x8, [x28, #48]
    cmp x8, #63
    b.ls js_parse_stmt.th_l
    mov w8, #63
js_parse_stmt.th_l:
    str w8, [x19, #232]    // mov [rbx + VM_ERR_LEN], eax
    add x0, x19, #168    // lea rdi, [rbx + VM_ERR_MSG]
    ldr x1, [x28, #40]
    mov x2, x8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    add x16, x19, x8    // mov byte [rbx + VM_ERR_MSG + rax], 0
    strb wzr, [x16, #168]
    mov w14, #2    // mov dword [rbx + VM_ERROR], 2
    str w14, [x19, #36]
    b js_parse_stmt.done

js_parse_stmt.s_break:
    mov x0, x19
    call js_lex_next
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.sb_skip_lbl
    str xzr, [x19, #432]    // mov qword [rbx + VM_BREAK_LBL_L], 0
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_parse_stmt.sb_set
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x19, #424]    // mov [rbx + VM_BREAK_LBL_P], rax
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x19, #432]    // mov [rbx + VM_BREAK_LBL_L], rax
    mov x0, x19
    call js_lex_next
js_parse_stmt.sb_set:
    mov w14, #1    // mov dword [rbx + VM_BREAK_FLAG], 1
    str w14, [x19, #260]
    b js_parse_stmt.opt_semi
js_parse_stmt.sb_skip_lbl:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_parse_stmt.opt_semi
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.opt_semi

js_parse_stmt.s_continue:
    mov x0, x19
    call js_lex_next
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.sb_skip_lbl
    str xzr, [x19, #432]    // mov qword [rbx + VM_BREAK_LBL_L], 0
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_parse_stmt.sc_set
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x19, #424]    // mov [rbx + VM_BREAK_LBL_P], rax
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x19, #432]    // mov [rbx + VM_BREAK_LBL_L], rax
    mov x0, x19
    call js_lex_next
js_parse_stmt.sc_set:
    mov w14, #2    // mov dword [rbx + VM_BREAK_FLAG], 2
    str w14, [x19, #260]
    b js_parse_stmt.opt_semi

js_parse_stmt.s_func:
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    mov w2, #1
    call js_parse_func_lit
    b js_parse_stmt.done

js_parse_stmt.s_class:
    mov x0, x19
    call js_parse_class_stmt
    b js_parse_stmt.done

js_parse_stmt.s_async:
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_FUNCTION
    cmp w14, #57
    b.ne js_parse_stmt.s_unexp
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    mov w2, #1
    call js_parse_func_lit
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne js_parse_stmt.done
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    mov x13, #384    // imul rax, FN_SIZE
    mul x8, x8, x13
    add x16, x19, x8    // or dword [rbx + VM_FUNCS_OFF + rax + FN_FLAGS], FN_FLAG_ASYNC
    add x16, x16, #524288
    ldr w14, [x16, #828]
    orr w14, w14, #0x2
    str w14, [x16, #828]
    b js_parse_stmt.done

js_parse_stmt.s_return:
    mov x0, x19
    call js_lex_next
    mov x0, x28
    call val_set_null
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #8    // cmp eax, TOK_SEMI
    b.eq js_parse_stmt.ret_fin
    cmp w8, #7    // cmp eax, TOK_RBRACE
    b.eq js_parse_stmt.ret_fin
    // cmp eax, TOK_EOF
    cbz w8, js_parse_stmt.ret_fin
    mov x0, x19
    mov x1, x28
    call js_parse_expr
js_parse_stmt.ret_fin:
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_stmt.opt_semi
    add x0, x19, #96    // lea rdi, [rbx + VM_RET_VAL]
    mov x1, x28
    call val_copy
    mov w14, #1    // mov dword [rbx + VM_RETURNING], 1
    str w14, [x19, #40]
    b js_parse_stmt.opt_semi

js_parse_stmt.opt_semi:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    cmp w14, #8
    b.ne js_parse_stmt.done
    mov x0, x19
    call js_lex_next
    b js_parse_stmt.done

js_parse_stmt.s_unexp:
    mov x0, x19
    adrp x1, err_unexpected
    add x1, x1, :lo12:err_unexpected
    call vm_set_error

js_parse_stmt.done:
    add x28, x28, #160
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// js_eval(rdi=doc, rsi=code, rdx=code_len, rcx=out_buf, r8=out_cap, r9=out_len_ptr) -> rax=0/-1
// ============================================================================
js_eval:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
    str x3, [x28]
    str x4, [x28, #8]
    str x5, [x28, #16]
    mov x21, x0
    mov x22, x1
    mov x23, x2

    // cmp qword [r12 + DOC_JS_VM_PTR], 0
    ldr x14, [x21, #104]
    cbnz x14, js_eval.have_vm
    mov x0, x21
    call js_vm_init
    cmp x8, #0
    b.mi js_eval.init_err
js_eval.have_vm:
    ldr x19, [x21, #104]    // mov rbx, [r12 + DOC_JS_VM_PTR]
    mov x0, x19
    call vm_maybe_gc
    mov x0, x19
    call es_rtc_poll_all

    str x22, [x19, #8]    // mov [rbx + VM_SRC], r13
    str x23, [x19, #16]    // mov [rbx + VM_SRC_LEN], r14
    str xzr, [x19, #24]    // mov qword [rbx + VM_POS], 0
    mov w14, #1    // mov dword [rbx + VM_CAN_REGEX], 1
    str w14, [x19, #360]
    str wzr, [x19, #32]    // mov dword [rbx + VM_STEPS], 0
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    str wzr, [x19, #44]    // mov dword [rbx + VM_CALL_DEPTH], 0
    str wzr, [x19, #256]    // mov dword [rbx + VM_SCOPE_DEPTH], 0
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
    str wzr, [x19, #232]    // mov dword [rbx + VM_ERR_LEN], 0
    add x0, x19, #120    // lea rdi, [rbx + VM_LAST_VAL]
    call val_set_null
    add x0, x19, #96    // lea rdi, [rbx + VM_RET_VAL]
    call val_set_null

// Hoist top-level function declarations before running statements!
    mov x0, x19
    mov x1, x22
    mov x2, x23
    call vm_hoist_body

    mov x0, x19
    call js_lex_next
js_eval.eval_loop:
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_eval.eval_done
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_eval.eval_done
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_eval.eval_done
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbnz w14, js_eval.eval_done
    mov x0, x19
    call vm_maybe_gc
    ldr x14, [x19, #24]    // push qword [rbx + VM_POS]
    str x14, [x28, #-8]!
    ldr x14, [x19, #68]    // push qword [rbx + VM_TOK_KIND]
    str x14, [x28, #-8]!
    mov x0, x19
    call js_parse_stmt
    ldp x3, x8, [x28], #16
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_eval.eval_done
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_eval.eval_done
    // cmp dword [rbx + VM_RETURNING], 0
    ldr w14, [x19, #40]
    cbnz w14, js_eval.eval_done
    // cmp dword [rbx + VM_BREAK_FLAG], 0
    ldr w14, [x19, #260]
    cbnz w14, js_eval.eval_done
    ldr x15, [x19, #24]    // cmp rax, [rbx + VM_POS]
    cmp x8, x15
    b.ne js_eval.eval_loop
    ldr w15, [x19, #68]    // cmp ecx, [rbx + VM_TOK_KIND]
    cmp w3, w15
    b.ne js_eval.eval_loop
    mov w14, #1    // mov dword [rbx + VM_ERROR], 1
    str w14, [x19, #36]
    b js_eval.eval_done

js_eval.eval_done:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_eval.eval_err
    mov x0, x19
    call vm_drain_microtasks
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_eval.eval_err

    ldr x14, [x28]
    cbz x14, js_eval.ret_ok_len
    ldr x14, [x28, #8]
    cbz x14, js_eval.ret_ok_len
    mov x0, x19
    add x1, x19, #120    // lea rsi, [rbx + VM_LAST_VAL]
    add x2, x28, #24
    add x3, x28, #32
    call val_to_str
    ldr x3, [x28, #32]
    ldr x2, [x28, #8]
    sub x2, x2, #1
    cmp x3, x2
    csel x3, x2, x3, hi
    ldr x0, [x28]
    ldr x1, [x28, #24]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    ldr x0, [x28]
    strb wzr, [x0, x3]
    ldr x8, [x28, #16]
    cmp x8, #65536
    b.lo js_eval.ret_ok
    str x3, [x8]
    b js_eval.ret_ok

js_eval.ret_ok_len:
    ldr x8, [x28, #16]
    cmp x8, #65536
    b.lo js_eval.ret_ok
    str xzr, [x8]
js_eval.ret_ok:
    mov w8, #0
    b js_eval.ret

js_eval.eval_err:
    ldr x14, [x28]
    cbz x14, js_eval.err_len0
    ldr x14, [x28, #8]
    cbz x14, js_eval.err_len0
    ldr w3, [x19, #232]    // mov ecx, [rbx + VM_ERR_LEN]
    ldr x2, [x28, #8]
    sub x2, x2, #1
    cmp x3, x2
    csel x3, x2, x3, hi
    ldr x0, [x28]
    add x1, x19, #168    // lea rsi, [rbx + VM_ERR_MSG]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    ldr x0, [x28]
    strb wzr, [x0, x3]
    ldr x8, [x28, #16]
    cmp x8, #65536
    b.lo js_eval.init_err
    str x3, [x8]
    b js_eval.init_err
js_eval.err_len0:
    ldr x8, [x28, #16]
    cmp x8, #65536
    b.lo js_eval.init_err
    str xzr, [x8]
js_eval.init_err:
    mov x8, #-1
js_eval.ret:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// js_run_scripts(rdi=doc_ptr)
// Supports inline & external <script src="..."> AND <script type="module">!
// ============================================================================
js_run_scripts:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1920    // sub rsp, RESP_SIZE + 576  ; [rsp..31]=attr ptrs/lens, [rsp+32]=is_module, [rsp+40..551]=url_buf, [rsp+560..]=HttpResponse
    mov x19, x0

    // cmp qword [rbx + DOC_JS_VM_PTR], 0
    ldr x14, [x19, #104]
    cbnz x14, js_run_scripts.vm_ok
    mov x0, x19
    call js_vm_init
    cmp x8, #0
    b.mi js_run_scripts.done
js_run_scripts.vm_ok:
    ldr w21, [x19, #32]    // mov r12d, [rbx + DOC_NODE_COUNT]
    mov w22, #0
js_run_scripts.loop:
    cmp w22, w21
    b.hs js_run_scripts.done
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    mov x3, x22
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne js_run_scripts.next
    add x16, x8, x3    // cmp dword [rax + rcx + NODE_TAG_ID], TAG_SCRIPT
    ldr w14, [x16, #4]
    cmp w14, #5
    b.ne js_run_scripts.next

// Check type attribute: empty / text/javascript / application/javascript / module
    str wzr, [x28, #32]    // is_module = 0
    mov x0, x19
    mov w1, w22
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, js_run_scripts.chk_src
    ldr x14, [x28, #8]
    cbz x14, js_run_scripts.chk_src
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, s_module_type
    add x2, x2, :lo12:s_module_type
    mov w3, #6
    call str_eq_ci
    cbz w8, js_run_scripts.chk_js_type
    mov w14, #1
    str w14, [x28, #32]
    b js_run_scripts.chk_src
js_run_scripts.chk_js_type:
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, s_text_js
    add x2, x2, :lo12:s_text_js
    mov w3, #15
    call str_eq_ci
    cbnz w8, js_run_scripts.chk_src
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, s_app_js
    add x2, x2, :lo12:s_app_js
    mov w3, #22
    call str_eq_ci
    cbz w8, js_run_scripts.next

js_run_scripts.chk_src:
// External <script src="...">?
    mov x0, x19
    mov w1, w22
    adrp x2, s_src
    add x2, x2, :lo12:s_src
    mov w3, #3
    add x4, x28, #16
    add x5, x28, #24
    call dom_get_attr
    cbz w8, js_run_scripts.run_children
    ldr x14, [x28, #24]
    cbz x14, js_run_scripts.run_children
// Resolve src URL against DOC_BASE_URL_PTR (Url* struct) and fetch via http_fetch!
    ldr x0, [x19, #112]    // mov rdi, [rbx + DOC_BASE_URL_PTR]
    cbz x0, js_run_scripts.src_raw
    ldr x1, [x28, #16]
    ldr x2, [x28, #24]
    add x3, x28, #40
    mov w4, #511
    call url_resolve
    cmp x8, #0
    b.gt js_run_scripts.src_fetch
js_run_scripts.src_raw:
    ldr x8, [x28, #24]
    cmp x8, #511
    b.ls js_run_scripts.src_cp
    mov w8, #511
js_run_scripts.src_cp:
    str x8, [x28, #-8]!
    add x0, x28, #48
    ldr x1, [x28, #24]
    mov x2, x8
    call mem_copy
    ldr x8, [x28], #8
    add x16, x28, x8
    strb wzr, [x16, #40]
js_run_scripts.src_fetch:
    mov x24, x8    // resolved url len
    add x0, x28, #560
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero
    add x0, x28, #40
    mov x1, x24
    mov w2, #0    // mov edx, HTTP_GET
    mov w3, #0
    mov w4, #0
    add x5, x28, #560
    call http_fetch
    cmp x8, #0
    b.mi js_run_scripts.next
    // cmp qword [rsp + 560 + RESP_BODY_PTR], 0
    ldr x14, [x28, #568]
    cbz x14, js_run_scripts.src_free
    ldr x14, [x28, #576]    // cmp qword [rsp + 560 + RESP_BODY_LEN], 8388608
    cmp x14, #8388608
    b.hi js_run_scripts.src_free
    ldr w14, [x28, #32]
    cbnz w14, js_run_scripts.src_run_mod
    mov x0, x19
    ldr x1, [x28, #568]    // mov rsi, [rsp + 560 + RESP_BODY_PTR]
    ldr x2, [x28, #576]    // mov rdx, [rsp + 560 + RESP_BODY_LEN]
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call js_eval
    b js_run_scripts.src_free
js_run_scripts.src_run_mod:
    mov x0, x19
    ldr x1, [x28, #568]    // mov rsi, [rsp + 560 + RESP_BODY_PTR]
    ldr x2, [x28, #576]    // mov rdx, [rsp + 560 + RESP_BODY_LEN]
    add x3, x28, #40
    mov x4, x24
    call js_run_module
js_run_scripts.src_free:
    add x0, x28, #560
    call http_response_free
    b js_run_scripts.next

js_run_scripts.run_children:
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    mov x3, x22
    lsl x3, x3, #7
    add x16, x8, x3    // mov r14d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w23, [x16, #12]
js_run_scripts.cloop:
    cmp w23, #0
    b.mi js_run_scripts.next
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    ldr w14, [x8, x3]    // cmp dword [rax + rcx + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.ne js_run_scripts.cnext
    add x16, x8, x3    // mov rsi, [rax + rcx + NODE_TEXT_PTR]
    ldr x1, [x16, #24]
    add x16, x8, x3    // mov edx, [rax + rcx + NODE_TEXT_LEN]
    ldr w2, [x16, #32]
    cbz w2, js_run_scripts.cnext
    cmp w2, #8388608
    b.hi js_run_scripts.cnext
    ldr w14, [x28, #32]
    cbnz w14, js_run_scripts.run_inline_mod
    mov x0, x19
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call js_eval
    b js_run_scripts.cnext
js_run_scripts.run_inline_mod:
    mov x0, x19
    mov w3, #0
    mov w4, #0
    call js_run_module
js_run_scripts.cnext:
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x16, x8, x3    // mov r14d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w23, [x16, #20]
    b js_run_scripts.cloop

js_run_scripts.next:
    add w22, w22, #1
    b js_run_scripts.loop
js_run_scripts.done:
    add x28, x28, #1920    // add rsp, RESP_SIZE + 576
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// js_trigger_click(rdi=doc_ptr, rsi=node_idx) -> rax = 1 if handler ran, 0 if none
// Dispatches real bubbling W3C click Event (so React 18 / Preact / htmx work!)
// ============================================================================
js_trigger_click:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64
    mov x19, x0
    mov w21, w1
    mov w22, #0

    // cmp qword [rbx + DOC_JS_VM_PTR], 0
    ldr x14, [x19, #104]
    cbnz x14, js_trigger_click.vm_ready
    mov x0, x19
    call js_vm_init
    cmp x8, #0
    b.mi js_trigger_click.done
js_trigger_click.vm_ready:
    mov x0, x19
    mov w1, w21
    adrp x2, s_onclick
    add x2, x2, :lo12:s_onclick
    mov w3, #7
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, js_trigger_click.dispatch_dom_ev
    ldr x14, [x28, #8]
    cbz x14, js_trigger_click.dispatch_dom_ev
    mov x0, x19
    ldr x1, [x28]
    ldr x2, [x28, #8]
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call js_eval
    mov w22, #1

js_trigger_click.dispatch_dom_ev:
// Dispatch a real bubbling click Event via es_dispatch_event!
    ldr x23, [x19, #104]    // mov r14, [rbx + DOC_JS_VM_PTR]
    str wzr, [x23, #32]    // mov dword [r14 + VM_STEPS], 0
    str wzr, [x23, #36]    // mov dword [r14 + VM_ERROR], 0
    str wzr, [x23, #48]    // mov dword [r14 + VM_SKIPPING], 0
    mov x0, x23
    call vm_hobj_new
    cmp w8, #0
    b.mi js_trigger_click.done
    mov w24, w8
    mov x13, #3872    // imul rcx, r15, HOBJ_SIZE
    mul x3, x24, x13
    add x16, x23, x3    // or dword [r14 + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_EVENT
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x200000
    str w14, [x16, #4]
    mov w14, #2    // mov dword [rsp + 16 + VAL_TYPE], JVT_STR
    str w14, [x28, #16]
    adrp x8, s_click
    add x8, x8, :lo12:s_click
    str x8, [x28, #24]    // mov [rsp + 16 + VAL_DATA], rax
    mov x14, #5    // mov qword [rsp + 16 + VAL_LEN], 5
    str x14, [x28, #32]
    mov x0, x23
    mov w1, w24
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    add x4, x28, #16
    call vm_hobj_set
    mov w14, #3    // mov dword [rsp + 16 + VAL_TYPE], JVT_BOOL
    str w14, [x28, #16]
    mov x14, #1    // mov qword [rsp + 16 + VAL_DATA], 1
    str x14, [x28, #24]
    mov x0, x23
    mov w1, w24
    adrp x2, s_bubbles_k
    add x2, x2, :lo12:s_bubbles_k
    mov w3, #7
    add x4, x28, #16
    call vm_hobj_set
    mov x0, x23
    mov w1, w24
    adrp x2, s_cancelable_k
    add x2, x2, :lo12:s_cancelable_k
    mov w3, #10
    add x4, x28, #16
    call vm_hobj_set
    mov w14, #8    // mov dword [rsp + 16 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #16]
    str x24, [x28, #24]    // mov [rsp + 16 + VAL_DATA], r15
    mov x0, x23
    mov w1, w21
    add x2, x28, #16
    call es_dispatch_event
    mov w22, #1

js_trigger_click.done:
    mov w8, w22
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// js_has_raf(rdi=doc_ptr) -> rax = 1 if rAF queued or active timer pending
// ============================================================================
js_has_raf:
    cbz x0, js_has_raf.no
    ldr x2, [x0, #104]    // mov rdx, [rdi + DOC_JS_VM_PTR]
    cbz x2, js_has_raf.no
    ldr w14, [x2, #264]    // cmp dword [rdx + VM_RAF_FN], 0
    cmp w14, #0
    b.ge js_has_raf.yes
    mov w3, #0
js_has_raf.tl:
    cmp w3, #64    // cmp ecx, VM_MAX_TIMERS
    b.hs js_has_raf.chk_ws_open
    lsl x8, x3, #5    // imul rax, rcx, TMR_SIZE
    // cmp dword [rdx + VM_TIMERS_OFF + rax + TMR_ACTIVE], 0
    add x16, x2, x8
    add x16, x16, #3670016
    ldr w14, [x16, #1152]
    cbnz w14, js_has_raf.yes
    add w3, w3, #1
    b js_has_raf.tl
js_has_raf.chk_ws_open:
    adrp x16, g_rtc_peer_count
    ldr w14, [x16, :lo12:g_rtc_peer_count]
    cbnz w14, js_has_raf.yes
    mov x0, x2
    call vm_ws_has_open
    return
js_has_raf.yes:
    mov w8, #1
    return
js_has_raf.no:
    mov w8, #0
    return

// ============================================================================
// js_tick_timers(rdi=doc_ptr, rsi=now_ms) -> rax = 1 if any timer/rAF ran
// ============================================================================
js_tick_timers:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64    // [rsp..23]=ts_arg, [rsp+24..47]=dummy_ret
    mov w22, #0    // ran = 0
    cbz x0, js_tick_timers.done
    ldr x19, [x0, #104]    // mov rbx, [rdi + DOC_JS_VM_PTR]
    cbz x19, js_tick_timers.done
    mov x21, x1    // now_ms

    adrp x16, g_rtc_peer_count
    ldr w14, [x16, :lo12:g_rtc_peer_count]
    cbz w14, js_tick_timers.after_rtc_tick
    mov x0, x19
    call es_rtc_poll_all
    mov w22, #1
js_tick_timers.after_rtc_tick:

    mov x0, x19
    call vm_maybe_gc

// 1. Fire any due setTimeout / setInterval timers
    mov w23, #0
js_tick_timers.tmr_l:
    cmp w23, #64    // cmp r14d, VM_MAX_TIMERS
    b.hs js_tick_timers.chk_raf
    lsl x8, x23, #5    // imul rax, r14, TMR_SIZE
    add x24, x19, x8    // lea r15, [rbx + VM_TIMERS_OFF + rax]
    add x24, x24, #3670016
    add x24, x24, #1152
    // cmp dword [r15 + TMR_ACTIVE], 0
    ldr w14, [x24]
    cbz w14, js_tick_timers.tmr_n
    ldr x15, [x24, #8]    // cmp r12, [r15 + TMR_DUE_MS]
    cmp x21, x15
    b.lo js_tick_timers.tmr_n
    // cmp dword [r15 + TMR_IS_INTERVAL], 0
    ldr w14, [x24, #28]
    cbnz w14, js_tick_timers.tmr_rearm
    str wzr, [x24]    // mov dword [r15 + TMR_ACTIVE], 0
    b js_tick_timers.tmr_fire
js_tick_timers.tmr_rearm:
    mov x8, x21
    ldr x15, [x24, #16]    // add rax, [r15 + TMR_INTERVAL_MS]
    add x8, x8, x15
    str x8, [x24, #8]    // mov [r15 + TMR_DUE_MS], rax
js_tick_timers.tmr_fire:
    str wzr, [x19, #32]    // mov dword [rbx + VM_STEPS], 0
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    mov x0, x19
    ldr w1, [x24, #4]    // mov esi, [r15 + TMR_FN_IDX]
    mov w2, #0
    mov w3, #0
    add x4, x28, #24
    call js_call_fn
    mov w22, #1
js_tick_timers.tmr_n:
    add w23, w23, #1
    b js_tick_timers.tmr_l

js_tick_timers.chk_raf:
    ldr w23, [x19, #264]    // mov r14d, [rbx + VM_RAF_FN]
    cmp w23, #0
    b.mi js_tick_timers.done
// Clear slot BEFORE invoking so callback can re-schedule next frame!
    mov w14, #-1    // mov dword [rbx + VM_RAF_FN], -1
    str w14, [x19, #264]
    str wzr, [x19, #32]    // mov dword [rbx + VM_STEPS], 0
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    str x21, [x28, #8]    // mov [rsp + VAL_DATA], r12
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    mov x2, x28
    mov w3, #1
    add x4, x28, #24
    call js_call_fn
    mov w22, #1

js_tick_timers.done:
// Drain any microtasks & poll any open WebSockets owned by this VM
    cbz x19, js_tick_timers.ret_tick
    mov x0, x19
    call vm_drain_microtasks
    mov x0, x19
    call vm_ws_poll_all
    orr w22, w22, w8
js_tick_timers.ret_tick:
    mov w8, w22
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// js_dispatch_key(rdi=doc_ptr, rsi=key_u32, rdx=is_down) -> rax = 1 if any listener ran
// Maps key_u32 to standard DOM KeyboardEvent { key: "ArrowUp"|..., keyCode }
// ============================================================================
js_dispatch_key:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=ev_arg, [rsp+24..47]=tmp_val, [rsp+48..71]=dummy_ret, [rsp+72]=char_buf
    sub x28, x28, #80
    mov w24, #0    // ran = 0
    cbz x0, js_dispatch_key.done
    ldr x19, [x0, #104]    // mov rbx, [rdi + DOC_JS_VM_PTR]
    cbz x19, js_dispatch_key.done
    // cmp dword [rbx + VM_KEY_LST_CNT], 0
    ldr w14, [x19, #268]
    cbz w14, js_dispatch_key.done

    mov w21, w1    // key_u32
    mov w22, #2    // target type = keyup (2)
    cbz w2, js_dispatch_key.map_key
    mov w22, #1    // keydown (1)

js_dispatch_key.map_key:
// Map key_u32 -> (r8=str_ptr, r9=str_len)
    cmp w21, #261    // cmp r12d, UIKEY_UP
    b.eq js_dispatch_key.ku
    cmp w21, #262    // cmp r12d, UIKEY_DOWN
    b.eq js_dispatch_key.kd
    cmp w21, #263    // cmp r12d, UIKEY_LEFT
    b.eq js_dispatch_key.kl
    cmp w21, #264    // cmp r12d, UIKEY_RIGHT
    b.eq js_dispatch_key.kr
    cmp w21, #258    // cmp r12d, UIKEY_ENTER
    b.eq js_dispatch_key.kent
    cmp w21, #259    // cmp r12d, UIKEY_ESCAPE
    b.eq js_dispatch_key.kesc
    cmp w21, #257    // cmp r12d, UIKEY_BACKSPACE
    b.eq js_dispatch_key.kbs
    cmp w21, #260    // cmp r12d, UIKEY_TAB
    b.eq js_dispatch_key.ktab
    cmp w21, #32
    b.lo js_dispatch_key.done
    cmp w21, #126
    b.hi js_dispatch_key.done
    strb w21, [x28, #72]
    strb wzr, [x28, #73]
    mov x0, x19
    add x1, x28, #72
    mov w2, #1
    call vm_arena_strdup
    mov x4, x8
    mov w5, #1
    b js_dispatch_key.prep_ev
js_dispatch_key.ku:
    adrp x4, s_k_up
    add x4, x4, :lo12:s_k_up
    mov w5, #7
    b js_dispatch_key.prep_ev
js_dispatch_key.kd:
    adrp x4, s_k_down
    add x4, x4, :lo12:s_k_down
    mov w5, #9
    b js_dispatch_key.prep_ev
js_dispatch_key.kl:
    adrp x4, s_k_left
    add x4, x4, :lo12:s_k_left
    mov w5, #9
    b js_dispatch_key.prep_ev
js_dispatch_key.kr:
    adrp x4, s_k_right
    add x4, x4, :lo12:s_k_right
    mov w5, #10
    b js_dispatch_key.prep_ev
js_dispatch_key.kent:
    adrp x4, s_k_enter
    add x4, x4, :lo12:s_k_enter
    mov w5, #5
    b js_dispatch_key.prep_ev
js_dispatch_key.kesc:
    adrp x4, s_k_esc
    add x4, x4, :lo12:s_k_esc
    mov w5, #6
    b js_dispatch_key.prep_ev
js_dispatch_key.kbs:
    adrp x4, s_k_bs
    add x4, x4, :lo12:s_k_bs
    mov w5, #9
    b js_dispatch_key.prep_ev
js_dispatch_key.ktab:
    adrp x4, s_k_tab
    add x4, x4, :lo12:s_k_tab
    mov w5, #3

js_dispatch_key.prep_ev:
// Reuse a single event HOBJ slot across keypresses (zero slot leak!)
    ldr w8, [x19, #284]    // mov eax, [rbx + VM_KEY_EV_OBJ]
    cmp w8, #0
    b.pl js_dispatch_key.have_ev
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    call vm_hobj_new
    ldp x5, x4, [x28], #16
    cmp w8, #0
    b.mi js_dispatch_key.done
    str w8, [x19, #284]    // mov [rbx + VM_KEY_EV_OBJ], eax
js_dispatch_key.have_ev:
    mov w23, w8    // ev_obj_id
// Set .key
    mov w14, #2    // mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    str x4, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r8
    str x5, [x28, #40]    // mov [rsp + 24 + VAL_LEN], r9
    mov x0, x19
    mov w1, w23
    adrp x2, s_key
    add x2, x2, :lo12:s_key
    mov w3, #3
    add x4, x28, #24
    call vm_hobj_set
// Set .keyCode
    mov w14, #1    // mov dword [rsp + 24 + VAL_TYPE], JVT_INT
    str w14, [x28, #24]
    str x21, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r12
    str xzr, [x28, #40]    // mov qword [rsp + 24 + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_keyCode
    add x2, x2, :lo12:s_keyCode
    mov w3, #7
    add x4, x28, #24
    call vm_hobj_set

    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0

    mov w23, #0
js_dispatch_key.kl_l:
    ldr w15, [x19, #268]    // cmp r14d, [rbx + VM_KEY_LST_CNT]
    cmp w23, w15
    b.hs js_dispatch_key.done
    add x3, x19, x23, lsl #3    // lea rcx, [rbx + VM_KEY_LSTS_OFF + r14 * 8]
    add x3, x3, #3670016
    add x3, x3, #1024
    ldr w14, [x3]    // cmp [rcx + KLST_TYPE], r13d
    cmp w14, w22
    b.ne js_dispatch_key.kl_n
    str wzr, [x19, #32]    // mov dword [rbx + VM_STEPS], 0
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    mov x0, x19
    ldr w1, [x3, #4]    // mov esi, [rcx + KLST_FN_IDX]
    mov x2, x28
    mov w3, #1
    add x4, x28, #48
    call js_call_fn
    mov w24, #1
js_dispatch_key.kl_n:
    add w23, w23, #1
    b js_dispatch_key.kl_l

js_dispatch_key.done:
    mov w8, w24
    add x28, x28, #80
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Phase 4 Web APIs: document.cookie, localStorage, WebSocket, WebGL, Web Audio
// ============================================================================

// ----------------------------------------------------------------------------
// vm_get_cookie_host(rdi=vm, rsi=out_host_ptr, rdx=out_host_len)
// Extracts host from DOC_BASE_URL_PTR (Url*), falling back to "localhost".
// ----------------------------------------------------------------------------
vm_get_cookie_host:
    ldr x8, [x0]    // mov rax, [rdi + VM_DOC]
    cbz x8, vm_get_cookie_host.def
    ldr x3, [x8, #112]    // mov rcx, [rax + DOC_BASE_URL_PTR]
    cbz x3, vm_get_cookie_host.def
    ldr w8, [x3, #8]    // mov eax, [rcx + URL_HOST_LEN]
    cbz w8, vm_get_cookie_host.def
    add x4, x3, #16    // lea r8, [rcx + URL_HOST]
    str x4, [x1]
    str x8, [x2]
    return
vm_get_cookie_host.def:
    adrp x4, s_localhost
    add x4, x4, :lo12:s_localhost
    str x4, [x1]
    mov x14, #9
    str x14, [x2]
    return

// ----------------------------------------------------------------------------
// localStorage Helpers (64-entry in-memory KV store in .bss)
// ----------------------------------------------------------------------------
vm_ls_get_length:
    adrp x3, g_local_storage
    add x3, x3, :lo12:g_local_storage
    mov w8, #0
    mov w2, #0
vm_ls_get_length.l:
    cmp w2, #64    // cmp edx, LS_MAX_ENTRIES
    b.hs vm_ls_get_length.d
    // cmp dword [rcx + LS_ACTIVE], 0
    ldr w14, [x3]
    cbz w14, vm_ls_get_length.n
    add w8, w8, #1
vm_ls_get_length.n:
    add x3, x3, #320    // add rcx, LS_ENTRY_SIZE
    add w2, w2, #1
    b vm_ls_get_length.l
vm_ls_get_length.d:
    return

// vm_ls_find(rdi=key_ptr, rsi=key_len) -> rax = entry_ptr or 0
vm_ls_find:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x21, x0
    mov x22, x1
    adrp x19, g_local_storage
    add x19, x19, :lo12:g_local_storage
    mov w23, #0
vm_ls_find.l:
    cmp w23, #64    // cmp r14d, LS_MAX_ENTRIES
    b.hs vm_ls_find.miss
    // cmp dword [rbx + LS_ACTIVE], 0
    ldr w14, [x19]
    cbz w14, vm_ls_find.n
    ldr w14, [x19, #4]    // cmp [rbx + LS_KEY_LEN], r13d
    cmp w14, w22
    b.ne vm_ls_find.n
    add x0, x19, #16    // lea rdi, [rbx + LS_KEY]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    cbnz w8, vm_ls_find.hit
vm_ls_find.n:
    add x19, x19, #320    // add rbx, LS_ENTRY_SIZE
    add w23, w23, #1
    b vm_ls_find.l
vm_ls_find.hit:
    mov x8, x19
    b vm_ls_find.ret
vm_ls_find.miss:
    mov w8, #0
vm_ls_find.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_exec_localstorage(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_localstorage:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [0]=kptr, [8]=klen, [16]=vptr, [24]=vlen
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]

// localStorage.clear()
    mov x0, x23
    mov x1, x24
    adrp x2, s_clear
    add x2, x2, :lo12:s_clear
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_localstorage.chk_get
    adrp x0, g_local_storage
    add x0, x0, :lo12:g_local_storage
    mov w1, #20480    // mov esi, LS_MAX_ENTRIES * LS_ENTRY_SIZE
    call mem_zero
    b vm_exec_localstorage.done

vm_exec_localstorage.chk_get:
    mov x0, x23
    mov x1, x24
    adrp x2, s_getItem
    add x2, x2, :lo12:s_getItem
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_localstorage.chk_set
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_localstorage.done
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call vm_ls_find
    cbz x8, vm_exec_localstorage.done
    mov x23, x8
    ldr w2, [x23, #8]    // mov edx, [r14 + LS_VAL_LEN]
    str x2, [x28, #-8]!
    mov x0, x19
    add x1, x23, #80    // lea rsi, [r14 + LS_VAL]
    call vm_arena_strdup
    ldr x3, [x28], #8
    cbz x8, vm_exec_localstorage.done
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b vm_exec_localstorage.done

vm_exec_localstorage.chk_set:
    mov x0, x23
    mov x1, x24
    adrp x2, s_setItem
    add x2, x2, :lo12:s_setItem
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_localstorage.chk_rem
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_localstorage.done
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #16
    add x3, x28, #24
    call val_to_str
    ldr x14, [x28, #8]
    cmp x14, #63
    b.ls vm_exec_localstorage.kl_ok
    mov x14, #63
    str x14, [x28, #8]
vm_exec_localstorage.kl_ok:
    ldr x14, [x28, #24]
    cmp x14, #239
    b.ls vm_exec_localstorage.vl_ok
    mov x14, #239
    str x14, [x28, #24]
vm_exec_localstorage.vl_ok:
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call vm_ls_find
    cbnz x8, vm_exec_localstorage.ls_write
// Find first free slot
    adrp x8, g_local_storage
    add x8, x8, :lo12:g_local_storage
    mov w3, #0
vm_exec_localstorage.ls_free:
    cmp w3, #64    // cmp ecx, LS_MAX_ENTRIES
    b.hs vm_exec_localstorage.done
    // cmp dword [rax + LS_ACTIVE], 0
    ldr w14, [x8]
    cbz w14, vm_exec_localstorage.ls_write
    add x8, x8, #320    // add rax, LS_ENTRY_SIZE
    add w3, w3, #1
    b vm_exec_localstorage.ls_free
vm_exec_localstorage.ls_write:
    mov x23, x8
    mov w14, #1    // mov dword [r14 + LS_ACTIVE], 1
    str w14, [x23]
    ldr w3, [x28, #8]
    str w3, [x23, #4]    // mov [r14 + LS_KEY_LEN], ecx
    add x0, x23, #16    // lea rdi, [r14 + LS_KEY]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call mem_copy
    ldr x3, [x28, #8]
    add x16, x23, x3    // mov byte [r14 + LS_KEY + rcx], 0
    strb wzr, [x16, #16]
    ldr w3, [x28, #24]
    str w3, [x23, #8]    // mov [r14 + LS_VAL_LEN], ecx
    add x0, x23, #80    // lea rdi, [r14 + LS_VAL]
    ldr x1, [x28, #16]
    ldr x2, [x28, #24]
    call mem_copy
    ldr x3, [x28, #24]
    add x16, x23, x3    // mov byte [r14 + LS_VAL + rcx], 0
    strb wzr, [x16, #80]
    b vm_exec_localstorage.done

vm_exec_localstorage.chk_rem:
    mov x0, x23
    mov x1, x24
    adrp x2, s_removeItem
    add x2, x2, :lo12:s_removeItem
    mov w3, #10
    call str_eq
    cbz w8, vm_exec_localstorage.done
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_localstorage.done
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call vm_ls_find
    cbz x8, vm_exec_localstorage.done
    str wzr, [x8]    // mov dword [rax + LS_ACTIVE], 0

vm_exec_localstorage.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// RFC 6455 WebSocket Client (ws:// over TCP & wss:// over TLS 1.3)
// ============================================================================

// vm_ws_slot_ptr(edi=slot_idx) -> rax = slot* or 0
vm_ws_slot_ptr:
    cmp w0, #8    // cmp edi, WS_MAX_SLOTS
    b.hs vm_ws_slot_ptr.bad
    mov w8, w0
    lsl x8, x8, #9    // * 512
    adrp x3, g_ws_slots
    add x3, x3, :lo12:g_ws_slots
    add x8, x8, x3
    return
vm_ws_slot_ptr.bad:
    mov w8, #0
    return

// vm_ws_raw_write(rdi=slot, rsi=buf, rdx=len) -> rax
vm_ws_raw_write:
    // cmp dword [rdi + WS_IS_TLS], 0
    ldr w14, [x0, #12]
    cbnz w14, vm_ws_raw_write.tls
    ldr w0, [x0, #8]    // mov edi, [rdi + WS_FD]
    b sys_write_all
vm_ws_raw_write.tls:
    add x0, x0, #64    // lea rdi, [rdi + WS_TLS_OFF]
    b tls_write

// vm_ws_raw_read(rdi=slot, rsi=buf, rdx=cap) -> rax
vm_ws_raw_read:
    // cmp dword [rdi + WS_IS_TLS], 0
    ldr w14, [x0, #12]
    cbnz w14, vm_ws_raw_read.tls
    ldr w0, [x0, #8]    // mov edi, [rdi + WS_FD]
    b sys_read
vm_ws_raw_read.tls:
    add x0, x0, #64    // lea rdi, [rdi + WS_TLS_OFF]
    b tls_read

// vm_ws_read_exact(rdi=slot, rsi=buf, rdx=len) -> rax (len or <=0 on err/EOF)
vm_ws_read_exact:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, #0
vm_ws_read_exact.l:
    cbz x22, vm_ws_read_exact.ok
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_ws_raw_read
    cmn x8, #4
    b.eq vm_ws_read_exact.l
    cmp x8, #0
    b.le vm_ws_read_exact.err
    add x21, x21, x8
    sub x22, x22, x8
    add x23, x23, x8
    b vm_ws_read_exact.l
vm_ws_read_exact.ok:
    mov x8, x23
    b vm_ws_read_exact.ret
vm_ws_read_exact.err:
    mov w8, #0
vm_ws_read_exact.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_ws_send_frame(rdi=slot, esi=opcode, rdx=payload, rcx=len) -> rax (0 ok, -1 err)
vm_ws_send_frame:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #4096    // frame buffer (up to 4096 payload + 16 header + 4 mask)
    sub x28, x28, #32
    mov x19, x0
    mov w21, w1    // opcode
    mov x22, x2    // payload
    mov x23, x3    // len
    ldr w14, [x19, #16]    // cmp dword [rbx + WS_STATE], 1
    cmp w14, #1
    b.ne vm_ws_send_frame.err
    cmp x23, #4096
    b.ls vm_ws_send_frame.len_ok
    mov w23, #4096
vm_ws_send_frame.len_ok:
// Generate 4-byte random masking key at [rsp + 4112]
    add x0, x28, #4096
    add x0, x0, #16
    mov w1, #4
    mov w2, #0
    call sys_getrandom

// Build RFC 6455 masked client header
    mov w8, w21
    orr w8, w8, #0x80    // FIN=1
    strb w8, [x28]
    mov w24, #2    // hdr_len
    cmp x23, #126
    b.hs vm_ws_send_frame.ext16
    mov w8, w23
    orr w8, w8, #0x80    // MASK=1
    strb w8, [x28, #1]
    b vm_ws_send_frame.put_mask
vm_ws_send_frame.ext16:
    mov w14, #254    // MASK=1 | 126
    strb w14, [x28, #1]
    mov w8, w23
    ubfx w14, w8, #8, #8
    strb w14, [x28, #2]
    strb w8, [x28, #3]
    mov w24, #4
vm_ws_send_frame.put_mask:
    ldr w8, [x28, #4112]
    str w8, [x28, x24]
    add w24, w24, #4

// Mask payload bytes with 4-byte key
    add x0, x28, x24
    mov w3, #0
vm_ws_send_frame.mask_l:
    cmp x3, x23
    b.hs vm_ws_send_frame.send_it
    ldrb w14, [x22, x3]
    bfi x8, x14, #0, #8
    mov w2, w3
    and w2, w2, #0x3
    add x16, x28, x2
    add x16, x16, #4096
    ldrb w15, [x16, #16]
    eor w14, w8, w15
    bfi x8, x14, #0, #8
    strb w8, [x0, x3]
    add x3, x3, #1
    b vm_ws_send_frame.mask_l

vm_ws_send_frame.send_it:
    mov x0, x19
    mov x1, x28
    add x2, x24, x23
    call vm_ws_raw_write
    cmp x8, #0
    b.mi vm_ws_send_frame.err
    mov w8, #0
    b vm_ws_send_frame.ret
vm_ws_send_frame.err:
    mov x8, #-1
vm_ws_send_frame.ret:
    add x28, x28, #4096
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_ws_close_slot(rdi=slot)
vm_ws_close_slot:
    cbz x0, vm_ws_close_slot.ret
    str x19, [x28, #-8]!
    mov x19, x0
    ldr w14, [x19, #16]    // cmp dword [rbx + WS_STATE], 1
    cmp w14, #1
    b.ne vm_ws_close_slot.do_close
    mov x0, x19
    mov w1, #8    // Close frame
    adrp x2, s_sp
    add x2, x2, :lo12:s_sp
    mov w3, #0
    call vm_ws_send_frame
vm_ws_close_slot.do_close:
    mov w14, #3    // mov dword [rbx + WS_STATE], 3
    str w14, [x19, #16]
    // cmp dword [rbx + WS_IS_TLS], 0
    ldr w14, [x19, #12]
    cbz w14, vm_ws_close_slot.close_fd
    add x0, x19, #64    // lea rdi, [rbx + WS_TLS_OFF]
    call tls_close
    str wzr, [x19, #12]    // mov dword [rbx + WS_IS_TLS], 0
vm_ws_close_slot.close_fd:
    ldr w0, [x19, #8]    // mov edi, [rbx + WS_FD]
    cmp w0, #0
    b.mi vm_ws_close_slot.done
    call sys_close
    mov w14, #-1    // mov dword [rbx + WS_FD], -1
    str w14, [x19, #8]
vm_ws_close_slot.done:
    ldr x19, [x28], #8
vm_ws_close_slot.ret:
    return

// vm_ws_close_all(rdi=vm)
vm_ws_close_all:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    adrp x21, g_ws_slots
    add x21, x21, :lo12:g_ws_slots
    mov w22, #0
vm_ws_close_all.l:
    cmp w22, #8    // cmp r13d, WS_MAX_SLOTS
    b.hs vm_ws_close_all.d
    ldr x14, [x21]    // cmp [r12 + WS_VM_PTR], rbx
    cmp x14, x19
    b.ne vm_ws_close_all.n
    mov x0, x21
    call vm_ws_close_slot
    str xzr, [x21]    // mov qword [r12 + WS_VM_PTR], 0
vm_ws_close_all.n:
    add x21, x21, #512    // add r12, WS_SLOT_SIZE
    add w22, w22, #1
    b vm_ws_close_all.l
vm_ws_close_all.d:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_ws_has_open(rdi=vm) -> eax (1 if any open WS slot owned by vm)
vm_ws_has_open:
    adrp x3, g_ws_slots
    add x3, x3, :lo12:g_ws_slots
    mov w2, #0
vm_ws_has_open.l:
    cmp w2, #8    // cmp edx, WS_MAX_SLOTS
    b.hs vm_ws_has_open.no
    ldr x14, [x3]    // cmp [rcx + WS_VM_PTR], rdi
    cmp x14, x0
    b.ne vm_ws_has_open.n
    ldr w14, [x3, #16]    // cmp dword [rcx + WS_STATE], 1
    cmp w14, #1
    b.eq vm_ws_has_open.yes
vm_ws_has_open.n:
    add x3, x3, #512    // add rcx, WS_SLOT_SIZE
    add w2, w2, #1
    b vm_ws_has_open.l
vm_ws_has_open.yes:
    mov w8, #1
    return
vm_ws_has_open.no:
    mov w8, #0
    return

// vm_ws_poll_slot(rdi=vm, esi=slot_idx, edx=timeout_ms) -> eax (1 if callback ran)
vm_ws_poll_slot:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: [rsp..4095]=payload_buf, [4096..4119]=ev_val, [4120..4143]=tmp_val,
//        [4144..4167]=ret_val, [4168..4175]=pollfd, [4176..4191]=hdr_tmp
    sub x28, x28, #4096
    sub x28, x28, #112
    mov x19, x0    // vm
    mov w22, w2    // timeout_ms
    mov w24, #0    // ran = 0

    mov w0, w1
    call vm_ws_slot_ptr
    cbz x8, vm_ws_poll_slot.done
    mov x21, x8    // slot*
    ldr w14, [x21, #16]    // cmp dword [r12 + WS_STATE], 1
    cmp w14, #1
    b.ne vm_ws_poll_slot.done

// Fire deferred onopen callback once if registered
    // cmp dword [r12 + WS_OPEN_FIRED], 0
    ldr w14, [x21, #32]
    cbnz w14, vm_ws_poll_slot.chk_readable
    ldr w8, [x21, #20]    // mov eax, [r12 + WS_ONOPEN_FN]
    cmp w8, #0
    b.mi vm_ws_poll_slot.chk_readable
    mov w14, #1    // mov dword [r12 + WS_OPEN_FIRED], 1
    str w14, [x21, #32]
    str wzr, [x19, #32]    // mov dword [rbx + VM_STEPS], 0
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    mov x0, x19
    mov w1, w8
    mov w2, #0
    mov w3, #0
    add x4, x28, #4096
    add x4, x4, #48
    call js_call_fn
    mov w24, #1

vm_ws_poll_slot.chk_readable:
    ldr w14, [x21, #16]    // cmp dword [r12 + WS_STATE], 1
    cmp w14, #1
    b.ne vm_ws_poll_slot.done
// If TLS already has buffered plaintext, skip poll
    // cmp dword [r12 + WS_IS_TLS], 0
    ldr w14, [x21, #12]
    cbz w14, vm_ws_poll_slot.do_poll
    ldr w14, [x21, #428]    // cmp dword [r12 + WS_TLS_OFF + TLS_PT_LEN], 0
    cmp w14, #0
    b.hi vm_ws_poll_slot.read_hdr
vm_ws_poll_slot.do_poll:
    ldr w8, [x21, #8]    // mov eax, [r12 + WS_FD]
    cmp w8, #0
    b.mi vm_ws_poll_slot.done
    str w8, [x28, #4168]    // pfd.fd
    mov w14, #1
    strh w14, [x28, #4172]
    strh wzr, [x28, #4174]
    add x0, x28, #4096
    add x0, x0, #72
    mov w1, #1
    mov w2, w22
    call sys_poll
    cmp x8, #1
    b.lt vm_ws_poll_slot.done
    ldrh w14, [x28, #4174]
    tst w14, #0x1
    b.eq vm_ws_poll_slot.chk_hup

vm_ws_poll_slot.read_hdr:
// Read 2-byte RFC 6455 frame header
    mov x0, x21
    add x1, x28, #4096
    add x1, x1, #80
    mov w2, #2
    call vm_ws_read_exact
    cmp x8, #2
    b.ne vm_ws_poll_slot.closed_peer

    add x16, x28, #4096    // b0 (opcode = low 4 bits)
    ldrb w22, [x16, #80]
    and w22, w22, #0xf
    add x16, x28, #4096    // b1
    ldrb w8, [x16, #81]
    mov w23, w8
    and w23, w23, #0x7f    // payload len
    and w8, w8, #0x80    // masked flag
    str w8, [x28, #4188]

    cmp w23, #126
    b.lo vm_ws_poll_slot.chk_mask
    b.eq vm_ws_poll_slot.len16
// 64-bit length
    mov x0, x21
    add x1, x28, #4096
    add x1, x1, #82
    mov w2, #8
    call vm_ws_read_exact
    cmp x8, #8
    b.ne vm_ws_poll_slot.closed_peer
    add x16, x28, #4096
    add x16, x16, #86
    ldr w8, [x16]
    rev w8, w8
    mov w23, w8
    b vm_ws_poll_slot.chk_mask
vm_ws_poll_slot.len16:
    mov x0, x21
    add x1, x28, #4096
    add x1, x1, #82
    mov w2, #2
    call vm_ws_read_exact
    cmp x8, #2
    b.ne vm_ws_poll_slot.closed_peer
    add x16, x28, #4096
    ldrb w8, [x16, #82]
    lsl w8, w8, #8
    add x16, x28, #4096
    ldrb w3, [x16, #83]
    orr w8, w8, w3
    mov w23, w8

vm_ws_poll_slot.chk_mask:
    ldr w14, [x28, #4188]
    cbz w14, vm_ws_poll_slot.read_payload
    mov x0, x21
    add x1, x28, #4096
    add x1, x1, #84
    mov w2, #4
    call vm_ws_read_exact
    cmp x8, #4
    b.ne vm_ws_poll_slot.closed_peer

vm_ws_poll_slot.read_payload:
    cmp w23, #4095
    b.ls vm_ws_poll_slot.pl_ok
    mov w23, #4095
vm_ws_poll_slot.pl_ok:
    cbz w23, vm_ws_poll_slot.handle_op
    mov x0, x21
    mov x1, x28
    mov w2, w23
    call vm_ws_read_exact
    cmp w8, w23
    b.ne vm_ws_poll_slot.closed_peer
    strb wzr, [x28, x23]

    ldr w14, [x28, #4188]
    cbz w14, vm_ws_poll_slot.handle_op
    mov w3, #0
vm_ws_poll_slot.unmask:
    cmp w3, w23
    b.hs vm_ws_poll_slot.handle_op
    mov w2, w3
    and w2, w2, #0x3
    add x16, x28, x2
    add x16, x16, #4096
    ldrb w14, [x16, #84]
    bfi x8, x14, #0, #8
    ldrb w14, [x28, x3]
    eor w14, w14, w8
    strb w14, [x28, x3]
    add w3, w3, #1
    b vm_ws_poll_slot.unmask

vm_ws_poll_slot.handle_op:
    cmp w22, #8    // Close frame
    b.eq vm_ws_poll_slot.closed_peer
    cmp w22, #9    // Ping -> reply Pong
    b.eq vm_ws_poll_slot.do_pong
    cmp w22, #1    // Text
    b.eq vm_ws_poll_slot.do_msg
    cmp w22, #2    // Binary
    b.eq vm_ws_poll_slot.do_msg
    b vm_ws_poll_slot.done

vm_ws_poll_slot.do_pong:
    mov x0, x21
    mov w1, #10
    mov x2, x28
    mov w3, w23
    call vm_ws_send_frame
    b vm_ws_poll_slot.done

vm_ws_poll_slot.do_msg:
    ldr w8, [x21, #24]    // mov eax, [r12 + WS_ONMSG_FN]
    cmp w8, #0
    b.mi vm_ws_poll_slot.done
    str x8, [x28, #-8]!
    mov x0, x19
    mov x1, x28
    add x1, x1, #8    // payload_buf
    mov x2, x23
    call vm_arena_strdup
    str x8, [x28, #4136]    // mov [rsp + 8 + 4120 + VAL_DATA], rax
    mov w14, #2    // mov dword [rsp + 8 + 4120 + VAL_TYPE], JVT_STR
    str w14, [x28, #4128]
    str x23, [x28, #4144]    // mov [rsp + 8 + 4120 + VAL_LEN], r14
    mov x0, x19
    call vm_hobj_new
    ldr x3, [x28], #8    // fn_idx
    cmp w8, #0
    b.mi vm_ws_poll_slot.done
    stp x8, x3, [x28, #-16]!
    mov x0, x19
    mov w1, w8
    adrp x2, s_data
    add x2, x2, :lo12:s_data
    mov w3, #4
    add x4, x28, #4096
    add x4, x4, #40
    call vm_hobj_set
    ldr x8, [x28], #8    // ev_obj_id
    ldr x3, [x28], #8    // fn_idx
    mov w14, #8    // mov dword [rsp + 4096 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #4096]
    str x8, [x28, #4104]    // mov [rsp + 4096 + VAL_DATA], rax
    str xzr, [x28, #4112]    // mov qword [rsp + 4096 + VAL_LEN], 0
    str wzr, [x19, #32]    // mov dword [rbx + VM_STEPS], 0
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    mov x0, x19
    mov w1, w3
    add x2, x28, #4096
    mov w3, #1
    add x4, x28, #4096
    add x4, x4, #48
    call js_call_fn
    mov w24, #1
    b vm_ws_poll_slot.done

vm_ws_poll_slot.chk_hup:
    ldrh w14, [x28, #4174]
    tst w14, #0x18
    b.eq vm_ws_poll_slot.done
vm_ws_poll_slot.closed_peer:
    mov x0, x21
    call vm_ws_close_slot
    ldr w8, [x21, #28]    // mov eax, [r12 + WS_ONCLOSE_FN]
    cmp w8, #0
    b.mi vm_ws_poll_slot.done
    str wzr, [x19, #32]    // mov dword [rbx + VM_STEPS], 0
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    str wzr, [x19, #48]    // mov dword [rbx + VM_SKIPPING], 0
    str wzr, [x19, #40]    // mov dword [rbx + VM_RETURNING], 0
    str wzr, [x19, #260]    // mov dword [rbx + VM_BREAK_FLAG], 0
    mov x0, x19
    mov w1, w8
    mov w2, #0
    mov w3, #0
    add x4, x28, #4096
    add x4, x4, #48
    call js_call_fn
    mov w24, #1

vm_ws_poll_slot.done:
    mov w8, w24
    add x28, x28, #4096
    add x28, x28, #112
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_ws_poll_all(rdi=vm) -> eax (1 if any WS callback ran)
vm_ws_poll_all:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, #0
    mov w22, #0
vm_ws_poll_all.l:
    cmp w21, #8    // cmp r12d, WS_MAX_SLOTS
    b.hs vm_ws_poll_all.d
    mov w0, w21
    call vm_ws_slot_ptr
    ldr x14, [x8]    // cmp [rax + WS_VM_PTR], rbx
    cmp x14, x19
    b.ne vm_ws_poll_all.n
    ldr w14, [x8, #16]    // cmp dword [rax + WS_STATE], 1
    cmp w14, #1
    b.ne vm_ws_poll_all.n
    mov x0, x19
    mov w1, w21
    mov w2, #0    // non-blocking 0ms poll
    call vm_ws_poll_slot
    orr w22, w22, w8
vm_ws_poll_all.n:
    add w21, w21, #1
    b vm_ws_poll_all.l
vm_ws_poll_all.d:
    mov w8, w22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_ws_get_prop(rdi=vm, esi=slot_idx, rdx=name_ptr, rcx=name_len, r8=out_val)
vm_ws_get_prop:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov x23, x3
    mov x24, x4

    mov w14, #10    // mov dword [rbx + VM_LAST_LV + LV_KIND], LV_WS_PROP
    str w14, [x19, #144]
    str w21, [x19, #148]    // mov [rbx + VM_LAST_LV + LV_NODE_IDX], r12d
    str x22, [x19, #152]    // mov [rbx + VM_LAST_LV + LV_NAME_PTR], r13
    str x23, [x19, #160]    // mov [rbx + VM_LAST_LV + LV_NAME_LEN], r14

    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, vm_ws_get_prop.done

    mov w0, w21
    call vm_ws_slot_ptr
    cbz x8, vm_ws_get_prop.done
    mov x21, x8

    mov x0, x22
    mov x1, x23
    adrp x2, s_readyState
    add x2, x2, :lo12:s_readyState
    mov w3, #10
    call str_eq
    cbz w8, vm_ws_get_prop.done
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    ldr w8, [x21, #16]    // mov eax, [r12 + WS_STATE]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
vm_ws_get_prop.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_ws_set_prop(rdi=vm, esi=slot_idx, rdx=name_ptr, rcx=name_len, r8=val_ptr)
vm_ws_set_prop:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x22, x2
    mov x23, x3
    mov x24, x4
    mov w0, w1
    call vm_ws_slot_ptr
    cbz x8, vm_ws_set_prop.done
    mov x21, x8

    mov w8, #-1
    ldr w14, [x24]    // cmp dword [r15 + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_ws_set_prop.have_fn
    ldr w8, [x24, #8]    // mov eax, [r15 + VAL_DATA]
vm_ws_set_prop.have_fn:
    str w8, [x28]

    mov x0, x22
    mov x1, x23
    adrp x2, s_onmessage
    add x2, x2, :lo12:s_onmessage
    mov w3, #9
    call str_eq
    cbz w8, vm_ws_set_prop.chk_open
    ldr w8, [x28]
    str w8, [x21, #24]    // mov [r12 + WS_ONMSG_FN], eax
    b vm_ws_set_prop.done

vm_ws_set_prop.chk_open:
    mov x0, x22
    mov x1, x23
    adrp x2, s_onopen
    add x2, x2, :lo12:s_onopen
    mov w3, #6
    call str_eq
    cbz w8, vm_ws_set_prop.chk_close
    ldr w8, [x28]
    str w8, [x21, #20]    // mov [r12 + WS_ONOPEN_FN], eax
// If already OPEN and not yet fired, invoke onopen immediately!
    ldr w14, [x21, #16]    // cmp dword [r12 + WS_STATE], 1
    cmp w14, #1
    b.ne vm_ws_set_prop.done
    // cmp dword [r12 + WS_OPEN_FIRED], 0
    ldr w14, [x21, #32]
    cbnz w14, vm_ws_set_prop.done
    cmp w8, #0
    b.mi vm_ws_set_prop.done
    mov w14, #1    // mov dword [r12 + WS_OPEN_FIRED], 1
    str w14, [x21, #32]
    mov x0, x19
    mov w1, w8
    mov w2, #0
    mov w3, #0
    add x4, x28, #8
    call js_call_fn
    b vm_ws_set_prop.done

vm_ws_set_prop.chk_close:
    mov x0, x22
    mov x1, x23
    adrp x2, s_onclose
    add x2, x2, :lo12:s_onclose
    mov w3, #7
    call str_eq
    cbz w8, vm_ws_set_prop.done
    ldr w8, [x28]
    str w8, [x21, #28]    // mov [r12 + WS_ONCLOSE_FN], eax
vm_ws_set_prop.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_exec_ws_ctor(rdi=vm, rsi=pf, rdx=out_val)
// Connects RFC 6455 WebSocket client over ws:// (TCP) or wss:// (TLS 1.3).
vm_exec_ws_ctor:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: [0..1023]=io_buf, [1024..1279]=host, [1280..1535]=path,
//        [1536..1551]=rand16, [1552..1583]=b64_key, [1584..1599]=sockaddr,
//        [1600]=uptr, [1608]=ulen, [1616]=host_len, [1624]=path_len,
//        [1632]=port, [1636]=is_tls, [1640]=slot_idx, [1644]=ip_be32
    sub x28, x28, #1664
    mov x19, x0
    mov x21, x1
    mov x22, x2

// Claim a free or closed WS slot
    adrp x23, g_ws_slots
    add x23, x23, :lo12:g_ws_slots
    mov w3, #0
vm_exec_ws_ctor.find_slot:
    cmp w3, #8    // cmp ecx, WS_MAX_SLOTS
    b.hs vm_exec_ws_ctor.reuse_closed
    // cmp qword [r14 + WS_VM_PTR], 0
    ldr x14, [x23]
    cbz x14, vm_exec_ws_ctor.got_slot
    add x23, x23, #512    // add r14, WS_SLOT_SIZE
    add w3, w3, #1
    b vm_exec_ws_ctor.find_slot
vm_exec_ws_ctor.reuse_closed:
    adrp x23, g_ws_slots
    add x23, x23, :lo12:g_ws_slots
    mov w3, #0
vm_exec_ws_ctor.rc_l:
    cmp w3, #8    // cmp ecx, WS_MAX_SLOTS
    b.hs vm_exec_ws_ctor.done
    ldr w14, [x23, #16]    // cmp dword [r14 + WS_STATE], 3
    cmp w14, #3
    b.eq vm_exec_ws_ctor.got_slot
    add x23, x23, #512    // add r14, WS_SLOT_SIZE
    add w3, w3, #1
    b vm_exec_ws_ctor.rc_l

vm_exec_ws_ctor.got_slot:
    str w3, [x28, #1640]
    mov x0, x23
    mov w1, #512    // mov esi, WS_SLOT_SIZE
    call mem_zero
    str x19, [x23]    // mov [r14 + WS_VM_PTR], rbx
    mov w14, #-1    // mov dword [r14 + WS_FD], -1
    str w14, [x23, #8]
    mov w14, #3    // mov dword [r14 + WS_STATE], 3
    str w14, [x23, #16]
    mov w14, #-1    // mov dword [r14 + WS_ONOPEN_FN], -1
    str w14, [x23, #20]
    mov w14, #-1    // mov dword [r14 + WS_ONMSG_FN], -1
    str w14, [x23, #24]
    mov w14, #-1    // mov dword [r14 + WS_ONCLOSE_FN], -1
    str w14, [x23, #28]

// Always return JVT_WS handle (readyState=3 if connect fails)
    mov w14, #13    // mov dword [r13 + VAL_TYPE], JVT_WS
    str w14, [x22]
    ldr w8, [x28, #1640]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_ws_ctor.done
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #1600
    add x3, x28, #1608
    call val_to_str

// Parse ws:// or wss:// URL
    ldr x1, [x28, #1600]
    ldr x3, [x28, #1608]
    str wzr, [x28, #1636]
    mov w14, #80
    str w14, [x28, #1632]
    cmp x3, #6
    b.lo vm_exec_ws_ctor.done
    ldr w14, [x1]
    movz w13, #0x7377
    movk w13, #0x3a73, lsl #16
    cmp w14, w13
    b.ne vm_exec_ws_ctor.chk_ws
    ldrh w14, [x1, #4]
    mov w13, #12079
    cmp w14, w13
    b.ne vm_exec_ws_ctor.done
    mov w14, #1
    str w14, [x28, #1636]
    mov w14, #443
    str w14, [x28, #1632]
    add x1, x1, #6
    sub x3, x3, #6
    b vm_exec_ws_ctor.parse_host
vm_exec_ws_ctor.chk_ws:
    ldr w14, [x1]
    movz w13, #0x7377
    movk w13, #0x2f3a, lsl #16
    cmp w14, w13
    b.ne vm_exec_ws_ctor.done
    ldrb w14, [x1, #4]
    cmp w14, #47
    b.ne vm_exec_ws_ctor.done
    add x1, x1, #5
    sub x3, x3, #5

vm_exec_ws_ctor.parse_host:
// Extract host up to ':', '/', or end
    mov w2, #0
vm_exec_ws_ctor.ph_l:
    cmp x2, x3
    b.hs vm_exec_ws_ctor.ph_end
    ldrb w14, [x1, x2]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #58
    b.eq vm_exec_ws_ctor.ph_end
    and w14, w8, #0xff
    cmp w14, #47
    b.eq vm_exec_ws_ctor.ph_end
    cmp w2, #254
    b.hs vm_exec_ws_ctor.ph_end
    add x16, x28, x2
    strb w8, [x16, #1024]
    add w2, w2, #1
    b vm_exec_ws_ctor.ph_l
vm_exec_ws_ctor.ph_end:
    add x16, x28, x2
    strb wzr, [x16, #1024]
    str x2, [x28, #1616]
    cbz x2, vm_exec_ws_ctor.done
    add x1, x1, x2
    sub x3, x3, x2

// Optional :port
    cbz x3, vm_exec_ws_ctor.def_path
    ldrb w14, [x1]
    cmp w14, #58
    b.ne vm_exec_ws_ctor.parse_path
    add x1, x1, #1
    sub x3, x3, #1
    mov w8, #0
vm_exec_ws_ctor.pp_l:
    cbz x3, vm_exec_ws_ctor.pp_d
    ldrb w2, [x1]
    sub w2, w2, #48
    cmp w2, #9
    b.hi vm_exec_ws_ctor.pp_d
    mov w13, #10
    mul w8, w8, w13
    add w8, w8, w2
    add x1, x1, #1
    sub x3, x3, #1
    b vm_exec_ws_ctor.pp_l
vm_exec_ws_ctor.pp_d:
    cbz w8, vm_exec_ws_ctor.parse_path
    str w8, [x28, #1632]

vm_exec_ws_ctor.parse_path:
    cbz x3, vm_exec_ws_ctor.def_path
    cmp x3, #254
    b.ls vm_exec_ws_ctor.pl_ok
    mov w3, #254
vm_exec_ws_ctor.pl_ok:
    str x3, [x28, #1624]
    add x0, x28, #1280
    mov x2, x3
    call mem_copy
    ldr x3, [x28, #1624]
    add x16, x28, x3
    strb wzr, [x16, #1280]
    b vm_exec_ws_ctor.do_dns
vm_exec_ws_ctor.def_path:
    mov w14, #47
    strh w14, [x28, #1280]
    mov x14, #1
    str x14, [x28, #1624]

vm_exec_ws_ctor.do_dns:
    add x0, x28, #1024
    ldr x1, [x28, #1616]
    add x2, x28, #1644
    call dns_resolve
    cmp x8, #0
    b.mi vm_exec_ws_ctor.done

// TCP socket + connect
    mov w0, #2    // mov edi, AF_INET
    mov w1, #1    // mov esi, SOCK_STREAM
    mov w2, #0
    call sys_socket
    cmp x8, #0
    b.mi vm_exec_ws_ctor.done
    str w8, [x23, #8]    // mov [r14 + WS_FD], eax
    mov w24, w8

// Fill sockaddr_in
    str xzr, [x28, #1584]
    str xzr, [x28, #1592]
    mov w14, #2    // mov word [rsp + 1584], AF_INET
    strh w14, [x28, #1584]
    ldr w8, [x28, #1632]
    rev16 w12, w8    // htons(port)
    bfi x8, x12, #0, #16
    strh w8, [x28, #1586]
    ldr w8, [x28, #1644]
    str w8, [x28, #1588]

    mov w0, w24
    add x1, x28, #1584
    mov w2, #16
    call sys_connect
    cmp x8, #0
    b.mi vm_exec_ws_ctor.fail_conn

// Optional TLS 1.3 handshake for wss://
    ldr w14, [x28, #1636]
    cbz w14, vm_exec_ws_ctor.build_req
    add x0, x23, #64    // lea rdi, [r14 + WS_TLS_OFF]
    mov w1, w24
    add x2, x28, #1024
    ldr x3, [x28, #1616]
    call tls_connect
    cmp x8, #0
    b.mi vm_exec_ws_ctor.fail_conn
    mov w14, #1    // mov dword [r14 + WS_IS_TLS], 1
    str w14, [x23, #12]

vm_exec_ws_ctor.build_req:
// Generate 16 random bytes -> Base64 Sec-WebSocket-Key
    add x0, x28, #1536
    mov w1, #16
    mov w2, #0
    call sys_getrandom
    add x0, x28, #1536
    mov w1, #16
    add x2, x28, #1552
    mov w3, #32
    call base64_encode
    mov x24, x8    // key_len

// Build HTTP/1.1 Upgrade request into [rsp..1023]
    mov x0, x28
    adrp x1, s_ws_hdr1
    add x1, x1, :lo12:s_ws_hdr1
    mov w2, #4
    call mem_copy
    add x0, x28, #4
    add x1, x28, #1280
    ldr x2, [x28, #1624]
    str x0, [x28, #-8]!
    call mem_copy
    ldr x0, [x28], #8
    ldr x15, [x28, #1624]
    add x0, x0, x15
    adrp x1, s_ws_hdr2
    add x1, x1, :lo12:s_ws_hdr2
    mov w2, #17
    str x0, [x28, #-8]!
    call mem_copy
    ldr x0, [x28], #8
    add x0, x0, #17
    add x1, x28, #1024
    ldr x2, [x28, #1616]
    str x0, [x28, #-8]!
    call mem_copy
    ldr x0, [x28], #8
    ldr x15, [x28, #1616]
    add x0, x0, x15
    adrp x1, s_ws_hdr3
    add x1, x1, :lo12:s_ws_hdr3
    mov w2, #64
    str x0, [x28, #-8]!
    call mem_copy
    ldr x0, [x28], #8
    add x0, x0, #64
    add x1, x28, #1552
    mov x2, x24
    str x0, [x28, #-8]!
    call mem_copy
    ldr x0, [x28], #8
    add x0, x0, x24
    adrp x1, s_ws_hdr4
    add x1, x1, :lo12:s_ws_hdr4
    mov w2, #31
    str x0, [x28, #-8]!
    call mem_copy
    ldr x0, [x28], #8
    add x0, x0, #31
    sub x0, x0, x28    // total req len

    mov x2, x0
    mov x0, x23
    mov x1, x28
    call vm_ws_raw_write
    cmp x8, #0
    b.mi vm_exec_ws_ctor.fail_conn

// Read HTTP/1.1 101 Switching Protocols response until \r\n\r\n
    mov w24, #0
vm_exec_ws_ctor.read_resp:
    cmp w24, #1020
    b.hs vm_exec_ws_ctor.fail_conn
    mov x0, x23
    add x1, x28, x24
    mov w2, #1
    call vm_ws_raw_read
    cmp x8, #1
    b.ne vm_exec_ws_ctor.fail_conn
    add w24, w24, #1
    cmp w24, #4
    b.lo vm_exec_ws_ctor.read_resp
    add x16, x28, x24
    ldr w14, [x16, #-4]
    movz w13, #0xa0d
    movk w13, #0xa0d, lsl #16
    cmp w14, w13
    b.ne vm_exec_ws_ctor.read_resp
    strb wzr, [x28, x24]

// Verify " 101 " in response status line
    mov x0, x28
    mov x1, x24
    adrp x2, s_ws_101
    add x2, x2, :lo12:s_ws_101
    mov w3, #5
    call str_find_substr
    cmp x8, #0
    b.mi vm_exec_ws_ctor.fail_conn

    mov w14, #1    // mov dword [r14 + WS_STATE], 1  ; OPEN!
    str w14, [x23, #16]
    b vm_exec_ws_ctor.done

vm_exec_ws_ctor.fail_conn:
    mov x0, x23
    call vm_ws_close_slot
vm_exec_ws_ctor.done:
    add x28, x28, #1664
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_exec_ws(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_ws:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr w23, [x21, #392]    // mov r14d, [r12 + PF_OBJ + VAL_DATA]  ; slot_idx
    mov w0, w23
    call vm_ws_slot_ptr
    cbz x8, vm_exec_ws.done
    mov x24, x8

// ws.send(str)
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_send
    add x2, x2, :lo12:s_send
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_ws.chk_close
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_ws.done
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x24
    mov w1, #1    // text frame
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call vm_ws_send_frame
// Poll briefly (5ms) so fast echo servers dispatch onmessage right away
    mov x0, x19
    mov w1, w23
    mov w2, #5
    call vm_ws_poll_slot
    b vm_exec_ws.done

vm_exec_ws.chk_close:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_close
    add x2, x2, :lo12:s_close
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_ws.chk_poll
    mov x0, x24
    call vm_ws_close_slot
    b vm_exec_ws.done

vm_exec_ws.chk_poll:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_poll
    add x2, x2, :lo12:s_poll
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_ws.done
    mov w2, #10
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_ws.do_poll
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov w2, w8
vm_exec_ws.do_poll:
    mov x0, x19
    mov w1, w23
    call vm_ws_poll_slot
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

vm_exec_ws.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// WebGL 3D Context Bindings (calls src/render/webgl.asm)
// ============================================================================
vm_webgl_get_prop:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2

    mov x0, x19
    mov x1, x21
    adrp x2, s_COLOR_BUF_BIT
    add x2, x2, :lo12:s_COLOR_BUF_BIT
    mov w3, #16
    call str_eq
    cbz w8, vm_webgl_get_prop.p2
    mov w8, #16384
    b vm_webgl_get_prop.set_i
vm_webgl_get_prop.p2:
    mov x0, x19
    mov x1, x21
    adrp x2, s_DEPTH_BUF_BIT
    add x2, x2, :lo12:s_DEPTH_BUF_BIT
    mov w3, #16
    call str_eq
    cbz w8, vm_webgl_get_prop.p3
    mov w8, #256
    b vm_webgl_get_prop.set_i
vm_webgl_get_prop.p3:
    mov x0, x19
    mov x1, x21
    adrp x2, s_DEPTH_TEST
    add x2, x2, :lo12:s_DEPTH_TEST
    mov w3, #10
    call str_eq
    cbz w8, vm_webgl_get_prop.p4
    mov w8, #2929
    b vm_webgl_get_prop.set_i
vm_webgl_get_prop.p4:
    mov x0, x19
    mov x1, x21
    adrp x2, s_TRIANGLES
    add x2, x2, :lo12:s_TRIANGLES
    mov w3, #9
    call str_eq
    cbz w8, vm_webgl_get_prop.done
    mov w8, #4
vm_webgl_get_prop.set_i:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
vm_webgl_get_prop.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Helper: f64 in [rdi] (JsVal*) -> clamped 0..255 byte in eax
vm_val_to_u8_norm:
    call val_to_f64
    adrp x16, f64_255
    ldr d16, [x16, :lo12:f64_255]
    fmul d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt14
    mov w8, #0x80000000
.Lt14:
    cmp w8, #0
    b.pl vm_val_to_u8_norm.c255
    mov w8, #0
vm_val_to_u8_norm.c255:
    cmp w8, #255
    b.ls vm_val_to_u8_norm.ok
    mov w8, #255
vm_val_to_u8_norm.ok:
    return

// vm_exec_webgl(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_webgl:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #128    // [0..63]=f32[16] MVP/light, [64..87]=rx/ry/rz f64
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr w23, [x21, #392]    // mov r14d, [r12 + PF_OBJ + VAL_DATA]  ; canvas_idx
    cmp w23, #8    // cmp r14d, MAX_CANVASES
    b.hs vm_exec_webgl.done

// gl.clearColor(r, g, b, a)
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_clearColor
    add x2, x2, :lo12:s_clearColor
    mov w3, #10
    call str_eq
    cbz w8, vm_exec_webgl.chk_clear
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo vm_exec_webgl.done
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call vm_val_to_u8_norm
    lsl w8, w8, #16    // R
    mov w24, w8
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call vm_val_to_u8_norm
    lsl w8, w8, #8    // G
    orr w24, w24, w8
    add x0, x21, #48    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call vm_val_to_u8_norm    // B
    orr w24, w24, w8
    mov w8, #255
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 4
    cmp x14, #4
    b.lo vm_exec_webgl.cc_a
    add x0, x21, #72    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call vm_val_to_u8_norm
vm_exec_webgl.cc_a:
    lsl w8, w8, #24    // A
    orr w24, w24, w8
    adrp x3, g_webgl_clear_col
    add x3, x3, :lo12:g_webgl_clear_col
    str w24, [x3, x23, lsl #2]
    b vm_exec_webgl.done

vm_exec_webgl.chk_clear:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_clear
    add x2, x2, :lo12:s_clear
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_webgl.chk_mvp
    adrp x3, g_webgl_clear_col
    add x3, x3, :lo12:g_webgl_clear_col
    ldr w1, [x3, x23, lsl #2]
    mov w0, w23
    call webgl_clear
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b vm_exec_webgl.done

vm_exec_webgl.chk_mvp:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_setMVP
    add x2, x2, :lo12:s_setMVP
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_webgl.chk_light
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_webgl.done
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne vm_exec_webgl.done
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs vm_exec_webgl.done
    lsl x8, x8, #5
    add x24, x19, x8    // lea r15, [rbx + VM_ARRS_OFF + rax]
    add x24, x24, #3686400
    add x24, x24, #3328
    ldr w3, [x24]    // mov ecx, [r15 + HARR_LEN]
    cmp w3, #16
    b.lo vm_exec_webgl.done
    mov w3, #0
vm_exec_webgl.mvp_l:
    cmp w3, #16
    b.hs vm_exec_webgl.mvp_go
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    ldr x0, [x24, #8]    // mov rdi, [r15 + HARR_DATA]
    add x0, x0, x8
    call val_to_f64
    fcvt s0, d0
    ldr x3, [x28], #8
    str s0, [x28, x3, lsl #2]
    add w3, w3, #1
    b vm_exec_webgl.mvp_l
vm_exec_webgl.mvp_go:
    mov w0, w23
    mov x1, x28
    call webgl_set_mvp
    b vm_exec_webgl.done

vm_exec_webgl.chk_light:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_setLight
    add x2, x2, :lo12:s_setLight
    mov w3, #8
    call str_eq
    cbz w8, vm_exec_webgl.chk_wire
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo vm_exec_webgl.done
    mov w3, #0
vm_exec_webgl.lt_l:
    cmp w3, #3
    b.hs vm_exec_webgl.lt_go
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    add x0, x21, x8    // lea rdi, [r12 + PF_ARGS + rax]
    call val_to_f64
    fcvt s0, d0
    ldr x3, [x28], #8
    str s0, [x28, x3, lsl #2]
    add w3, w3, #1
    b vm_exec_webgl.lt_l
vm_exec_webgl.lt_go:
    mov w0, w23
    mov x1, x28
    call webgl_set_light
    b vm_exec_webgl.done

vm_exec_webgl.chk_wire:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_setWireframe
    add x2, x2, :lo12:s_setWireframe
    mov w3, #12
    call str_eq
    cbz w8, vm_exec_webgl.chk_torus
    mov w1, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_webgl.wf_go
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_is_truthy
    mov w1, w8
vm_exec_webgl.wf_go:
    mov w0, w23
    call webgl_set_wireframe
    b vm_exec_webgl.done

vm_exec_webgl.chk_torus:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_drawTorus
    add x2, x2, :lo12:s_drawTorus
    mov w3, #9
    call str_eq
    cbz w8, vm_exec_webgl.chk_ico
    mov w24, #0    // mesh_id = 0 (torus)
    b vm_exec_webgl.do_preset

vm_exec_webgl.chk_ico:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_drawIcosahedron
    add x2, x2, :lo12:s_drawIcosahedron
    mov w3, #15
    call str_eq
    cbz w8, vm_exec_webgl.chk_cube
    mov w24, #1    // mesh_id = 1 (icosahedron)
    b vm_exec_webgl.do_preset

vm_exec_webgl.chk_cube:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_drawCube
    add x2, x2, :lo12:s_drawCube
    mov w3, #8
    call str_eq
    cbz w8, vm_exec_webgl.chk_preset
    mov w24, #2    // mesh_id = 2 (dual/cube)
    b vm_exec_webgl.do_preset

vm_exec_webgl.chk_preset:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_drawPreset
    add x2, x2, :lo12:s_drawPreset
    mov w3, #10
    call str_eq
    cbz w8, vm_exec_webgl.chk_tris
    mov w24, #0
    movi v0.2d, #0
    str d0, [x28, #64]
    str d0, [x28, #72]
    str d0, [x28, #80]
    str wzr, [x28, #88]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_webgl.pr_go
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov w24, w8    // mesh_id
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_webgl.pr_go
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_f64
    str d0, [x28, #64]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo vm_exec_webgl.pr_go
    add x0, x21, #48    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_f64
    str d0, [x28, #72]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 4
    cmp x14, #4
    b.lo vm_exec_webgl.pr_go
    add x0, x21, #72    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_to_f64
    str d0, [x28, #80]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 5
    cmp x14, #5
    b.lo vm_exec_webgl.pr_go
    add x0, x21, #96    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 4]
    call val_is_truthy
    str w8, [x28, #88]
    b vm_exec_webgl.pr_go

vm_exec_webgl.do_preset:
    movi v0.2d, #0
    str d0, [x28, #64]
    str d0, [x28, #72]
    str d0, [x28, #80]
    str wzr, [x28, #88]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_webgl.pr_go
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    str d0, [x28, #64]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_webgl.pr_go
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_f64
    str d0, [x28, #72]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo vm_exec_webgl.pr_go
    add x0, x21, #48    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_f64
    str d0, [x28, #80]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 4
    cmp x14, #4
    b.lo vm_exec_webgl.pr_go
    add x0, x21, #72    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_is_truthy
    str w8, [x28, #88]
vm_exec_webgl.pr_go:
    mov w0, w23    // canvas_idx
    mov w1, w24    // mesh_id
    ldr d0, [x28, #64]
    ldr d1, [x28, #72]
    ldr d2, [x28, #80]
    ldr w2, [x28, #88]    // wireframe
    call webgl_draw_preset
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b vm_exec_webgl.done

vm_exec_webgl.chk_tris:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_drawTriangles
    add x2, x2, :lo12:s_drawTriangles
    mov w3, #13
    call str_eq
    cbz w8, vm_exec_webgl.done    // viewport / enable safely no-op
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 4
    cmp x14, #4
    b.lo vm_exec_webgl.done
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne vm_exec_webgl.done
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne vm_exec_webgl.done
    ldr w14, [x21, #48]    // cmp dword [r12 + PF_ARGS + VAL_SIZE * 2 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne vm_exec_webgl.done
    add x0, x21, #72    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 3]
    call val_to_int
    cmp x8, #1
    b.lt vm_exec_webgl.done
    cmp x8, #1024
    b.le vm_exec_webgl.tc_ok
    mov w8, #1024
vm_exec_webgl.tc_ok:
    mov w24, w8    // tri_count
// Allocate temp buffer: verts(9*4) + norms(9*4) + cols(4) = 76 bytes/tri
    mov x13, #76
    mul x0, x24, x13
    add x0, x0, #64
    str x0, [x28, #96]
    call mem_alloc_pages
    cbz x8, vm_exec_webgl.done
    str x8, [x28, #104]    // buf_base (verts)
    mov x13, #36
    mul x3, x24, x13
    add x2, x8, x3
    str x2, [x28, #112]    // norms
    add x2, x2, x3
    str x2, [x28, #120]    // cols

// Convert vertsArr -> f32[tri_count * 9]
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs vm_exec_webgl.free_tris
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    mov w13, #9
    mul w5, w24, w13
    ldr x9, [x28, #104]
    mov w3, #0
vm_exec_webgl.cv_v:
    cmp w3, w5
    b.hs vm_exec_webgl.cv_n_init
    ldr w15, [x4]    // cmp ecx, [r8 + HARR_LEN]
    cmp w3, w15
    b.hs vm_exec_webgl.cv_n_init
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    call val_to_f64
    fcvt s0, d0
    ldp x9, x5, [x28], #16
    ldp x4, x3, [x28], #16
    str s0, [x9, x3, lsl #2]
    add w3, w3, #1
    b vm_exec_webgl.cv_v

vm_exec_webgl.cv_n_init:
    ldr w8, [x21, #32]    // mov eax, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs vm_exec_webgl.free_tris
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    ldr x9, [x28, #112]
    mov w3, #0
vm_exec_webgl.cv_n:
    cmp w3, w5
    b.hs vm_exec_webgl.cv_c_init
    ldr w15, [x4]    // cmp ecx, [r8 + HARR_LEN]
    cmp w3, w15
    b.hs vm_exec_webgl.cv_c_init
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    call val_to_f64
    fcvt s0, d0
    ldp x9, x5, [x28], #16
    ldp x4, x3, [x28], #16
    str s0, [x9, x3, lsl #2]
    add w3, w3, #1
    b vm_exec_webgl.cv_n

vm_exec_webgl.cv_c_init:
    ldr w8, [x21, #56]    // mov eax, [r12 + PF_ARGS + VAL_SIZE * 2 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs vm_exec_webgl.free_tris
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    ldr x9, [x28, #120]
    mov w3, #0
vm_exec_webgl.cv_c:
    cmp w3, w24
    b.hs vm_exec_webgl.draw_tris_go
    ldr w15, [x4]    // cmp ecx, [r8 + HARR_LEN]
    cmp w3, w15
    b.hs vm_exec_webgl.draw_tris_go
    stp x4, x3, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    call val_to_int
    ldp x9, x4, [x28], #16
    ldr x3, [x28], #8
    str w8, [x9, x3, lsl #2]
    add w3, w3, #1
    b vm_exec_webgl.cv_c

vm_exec_webgl.draw_tris_go:
    mov w0, w23
    ldr x1, [x28, #104]
    ldr x2, [x28, #112]
    ldr x3, [x28, #120]
    mov w4, w24
    call webgl_draw_triangles
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15

vm_exec_webgl.free_tris:
    ldr x0, [x28, #104]
    ldr x1, [x28, #96]
    call mem_free_pages

vm_exec_webgl.done:
    add x28, x28, #128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Web Audio API Bindings (AudioContext / OfflineAudioContext -> audio.asm)
// ============================================================================
vm_audioctx_get_prop:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // sampleRate
    mov x21, x1    // name_ptr
    mov x22, x2    // name_len
    mov x23, x3    // out_val

    mov x0, x21
    mov x1, x22
    adrp x2, s_destination
    add x2, x2, :lo12:s_destination
    mov w3, #11
    call str_eq
    cbz w8, vm_audioctx_get_prop.chk_sr
    mov w14, #6    // mov dword [r14 + VAL_TYPE], JVT_OBJ
    str w14, [x23]
    mov x14, #20    // mov qword [r14 + VAL_DATA], OBJ_AUDIO_DEST
    str x14, [x23, #8]
    b vm_audioctx_get_prop.done
vm_audioctx_get_prop.chk_sr:
    mov x0, x21
    mov x1, x22
    adrp x2, s_sampleRate
    add x2, x2, :lo12:s_sampleRate
    mov w3, #10
    call str_eq
    cbz w8, vm_audioctx_get_prop.chk_ct
    mov w14, #1    // mov dword [r14 + VAL_TYPE], JVT_INT
    str w14, [x23]
    str x19, [x23, #8]    // mov [r14 + VAL_DATA], rbx
    b vm_audioctx_get_prop.done
vm_audioctx_get_prop.chk_ct:
    mov x0, x21
    mov x1, x22
    adrp x2, s_currentTime
    add x2, x2, :lo12:s_currentTime
    mov w3, #11
    call str_eq
    cbz w8, vm_audioctx_get_prop.done
    mov w14, #7    // mov dword [r14 + VAL_TYPE], JVT_FLOAT
    str w14, [x23]
    str xzr, [x23, #8]    // mov qword [r14 + VAL_DATA], 0
vm_audioctx_get_prop.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_exec_audioctx(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_audioctx:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #2096    // [0..2047]=f32[512] waveform, [2048..2071]=tmp_val
    mov x19, x0
    mov x21, x1
    mov x22, x2

// ctx.createOscillator()
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_createOsc
    add x2, x2, :lo12:s_createOsc
    mov w3, #16
    call str_eq
    cbz w8, vm_exec_audioctx.chk_gain

// Create frequency AudioParam { value: 440.0 }
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_audioctx.done
    mov w23, w8    // freq_obj_id
    mov w14, #7    // mov dword [rsp + 2048 + VAL_TYPE], JVT_FLOAT
    str w14, [x28, #2048]
    adrp x16, f64_440
    ldr x8, [x16, :lo12:f64_440]
    str x8, [x28, #2056]    // mov [rsp + 2048 + VAL_DATA], rax
    mov x0, x19
    mov w1, w23
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    add x4, x28, #2048
    call vm_hobj_set

// Create osc HOBJ { type: "sine", frequency: freq_obj }
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_audioctx.done
    mov w24, w8    // osc_obj_id
    mov x13, #3872    // imul rcx, r15, HOBJ_SIZE
    mul x3, x24, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_AUDIONODE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x10
    str w14, [x16, #4]
    mov x14, #1    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], 1  ; kind = osc
    add x16, x19, x3
    add x16, x16, #4288512
    str x14, [x16, #8]
    mov x14, #-1    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], -1  ; connected gain = none
    add x16, x19, x3
    add x16, x16, #4288512
    str x14, [x16, #16]

    mov w14, #2    // mov dword [rsp + 2048 + VAL_TYPE], JVT_STR
    str w14, [x28, #2048]
    adrp x8, s_sine
    add x8, x8, :lo12:s_sine
    str x8, [x28, #2056]    // mov [rsp + 2048 + VAL_DATA], rax
    mov x14, #4    // mov qword [rsp + 2048 + VAL_LEN], 4
    str x14, [x28, #2064]
    mov x0, x19
    mov w1, w24
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    add x4, x28, #2048
    call vm_hobj_set

    mov w14, #8    // mov dword [rsp + 2048 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #2048]
    str x23, [x28, #2056]    // mov [rsp + 2048 + VAL_DATA], r14
    mov x0, x19
    mov w1, w24
    adrp x2, s_frequency
    add x2, x2, :lo12:s_frequency
    mov w3, #9
    add x4, x28, #2048
    call vm_hobj_set

    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    b vm_exec_audioctx.done

vm_exec_audioctx.chk_gain:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_createGain
    add x2, x2, :lo12:s_createGain
    mov w3, #10
    call str_eq
    cbz w8, vm_exec_audioctx.chk_wf

// Create gain AudioParam { value: 1.0 }
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_audioctx.done
    mov w23, w8
    mov w14, #7    // mov dword [rsp + 2048 + VAL_TYPE], JVT_FLOAT
    str w14, [x28, #2048]
    adrp x16, f64_one
    ldr x8, [x16, :lo12:f64_one]
    str x8, [x28, #2056]    // mov [rsp + 2048 + VAL_DATA], rax
    mov x0, x19
    mov w1, w23
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    add x4, x28, #2048
    call vm_hobj_set

    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_audioctx.done
    mov w24, w8
    mov x13, #3872    // imul rcx, r15, HOBJ_SIZE
    mul x3, x24, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_AUDIONODE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x10
    str w14, [x16, #4]
    mov x14, #2    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], 2  ; kind = gain
    add x16, x19, x3
    add x16, x16, #4288512
    str x14, [x16, #8]
    mov x14, #-1    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], -1
    add x16, x19, x3
    add x16, x16, #4288512
    str x14, [x16, #16]

    mov w14, #8    // mov dword [rsp + 2048 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #2048]
    str x23, [x28, #2056]    // mov [rsp + 2048 + VAL_DATA], r14
    mov x0, x19
    mov w1, w24
    adrp x2, s_gain
    add x2, x2, :lo12:s_gain
    mov w3, #4
    add x4, x28, #2048
    call vm_hobj_set

    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    b vm_exec_audioctx.done

vm_exec_audioctx.chk_wf:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_getWaveform
    add x2, x2, :lo12:s_getWaveform
    mov w3, #11
    call str_eq
    cbz w8, vm_exec_audioctx.chk_reset

    mov w23, #128    // default n
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_audioctx.wf_t
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp x8, #1
    b.lt vm_exec_audioctx.wf_t
    cmp x8, #512
    b.le vm_exec_audioctx.wf_n_ok
    mov w8, #512
vm_exec_audioctx.wf_n_ok:
    mov w23, w8
vm_exec_audioctx.wf_t:
    movi v0.2d, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_audioctx.wf_call
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_f64
vm_exec_audioctx.wf_call:
    mov x0, x28
    mov w1, w23
    call audio_get_waveform

    mov x0, x19
    mov w1, w23
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_audioctx.done
    mov w24, w8
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

    mov w3, #0
vm_exec_audioctx.wf_push:
    cmp w3, w23
    b.hs vm_exec_audioctx.done
    str x3, [x28, #-8]!
    add x16, x28, x3, lsl #2
    ldr s16, [x16, #8]
    fcvt d0, s16
    mov w14, #7    // mov dword [rsp + 8 + 2048 + VAL_TYPE], JVT_FLOAT
    str w14, [x28, #2056]
    str d0, [x28, #2064]    // movsd [rsp + 8 + 2048 + VAL_DATA], xmm0
    mov x0, x19
    mov w1, w24
    add x2, x28, #2056
    call vm_harr_push
    ldr x3, [x28], #8
    add w3, w3, #1
    b vm_exec_audioctx.wf_push

vm_exec_audioctx.chk_reset:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_reset
    add x2, x2, :lo12:s_reset
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_audioctx.done
    call audio_reset

vm_exec_audioctx.done:
    add x28, x28, #2096
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_exec_audionode(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_audionode:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [0..23]=tmp1, [24..47]=tmp2, [48]=freq, [56]=gain, [64]=start, [72]=dur, [80]=p1, [88]=l1
    sub x28, x28, #96
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3

// node.connect(dest)
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_connect
    add x2, x2, :lo12:s_connect
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_audionode.chk_start
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_audionode.done
// If osc connecting to gain HOBJ, save gain HOBJ id in HOBJ_EXTRA2
    ldr x14, [x23, #8]    // cmp qword [r14 + HOBJ_EXTRA], 1
    cmp x14, #1
    b.ne vm_exec_audionode.conn_ret
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_audionode.conn_ret
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_exec_audionode.conn_ret
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_AUDIONODE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x10
    b.eq vm_exec_audionode.conn_ret
    add x16, x19, x3    // cmp qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], 2
    add x16, x16, #4288512
    ldr x14, [x16, #8]
    cmp x14, #2
    b.ne vm_exec_audionode.conn_ret
    str x8, [x23, #16]    // mov [r14 + HOBJ_EXTRA2], rax
vm_exec_audionode.conn_ret:
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    b vm_exec_audionode.done

vm_exec_audionode.chk_start:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_start
    add x2, x2, :lo12:s_start
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_audionode.done    // stop() cleanly no-ops
    ldr x14, [x23, #8]    // cmp qword [r14 + HOBJ_EXTRA], 1
    cmp x14, #1
    b.ne vm_exec_audionode.done

// Defaults: wave=0(sine), freq=440.0, gain=0.5, start=0.0, dur=10.0
    mov w24, #0
    adrp x16, f64_440
    ldr x8, [x16, :lo12:f64_440]
    str x8, [x28, #48]
    adrp x16, f64_half
    ldr x8, [x16, :lo12:f64_half]
    str x8, [x28, #56]
    str xzr, [x28, #64]
    adrp x16, f64_ten
    ldr x8, [x16, :lo12:f64_ten]
    str x8, [x28, #72]

// Read osc.type
    mov x0, x28
    call val_set_null
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    ldr w14, [x28]    // cmp dword [rsp + 0 + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.ne vm_exec_audionode.get_freq
    ldr x0, [x28, #8]    // mov rdi, [rsp + 0 + VAL_DATA]
    ldr x1, [x28, #16]    // mov rsi, [rsp + 0 + VAL_LEN]
    adrp x2, s_square
    add x2, x2, :lo12:s_square
    mov w3, #6
    call str_eq_ci
    cbz w8, vm_exec_audionode.chk_saw
    mov w24, #1
    b vm_exec_audionode.get_freq
vm_exec_audionode.chk_saw:
    ldr x0, [x28, #8]    // mov rdi, [rsp + 0 + VAL_DATA]
    ldr x1, [x28, #16]    // mov rsi, [rsp + 0 + VAL_LEN]
    adrp x2, s_sawtooth
    add x2, x2, :lo12:s_sawtooth
    mov w3, #8
    call str_eq_ci
    cbz w8, vm_exec_audionode.chk_tri
    mov w24, #2
    b vm_exec_audionode.get_freq
vm_exec_audionode.chk_tri:
    ldr x0, [x28, #8]    // mov rdi, [rsp + 0 + VAL_DATA]
    ldr x1, [x28, #16]    // mov rsi, [rsp + 0 + VAL_LEN]
    adrp x2, s_triangle
    add x2, x2, :lo12:s_triangle
    mov w3, #8
    call str_eq_ci
    cbz w8, vm_exec_audionode.get_freq
    mov w24, #3

vm_exec_audionode.get_freq:
    mov x0, x28
    call val_set_null
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_frequency
    add x2, x2, :lo12:s_frequency
    mov w3, #9
    mov x4, x28
    call vm_hobj_get
    ldr w14, [x28]    // cmp dword [rsp + 0 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_audionode.get_gain
    add x0, x28, #24
    call val_set_null
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + 0 + VAL_DATA]
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    add x4, x28, #24
    call vm_hobj_get
    add x0, x28, #24
    call val_to_f64
    str d0, [x28, #48]

vm_exec_audionode.get_gain:
    ldr x8, [x23, #16]    // mov rax, [r14 + HOBJ_EXTRA2]
    cmp x8, #0
    b.mi vm_exec_audionode.get_args
    mov x0, x28
    call val_set_null
    mov x0, x19
    mov w1, w8
    adrp x2, s_gain
    add x2, x2, :lo12:s_gain
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    ldr w14, [x28]    // cmp dword [rsp + 0 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_audionode.get_args
    add x0, x28, #24
    call val_set_null
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + 0 + VAL_DATA]
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    add x4, x28, #24
    call vm_hobj_get
    add x0, x28, #24
    call val_to_f64
    str d0, [x28, #56]

vm_exec_audionode.get_args:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_audionode.call_audio
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    str d0, [x28, #64]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_audionode.call_audio
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_f64
    str d0, [x28, #72]

vm_exec_audionode.call_audio:
    mov w0, w24
    ldr d0, [x28, #48]
    ldr d1, [x28, #56]
    ldr d2, [x28, #64]
    ldr d3, [x28, #72]
    call audio_add_osc

vm_exec_audionode.done:
    add x28, x28, #96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Phase 5 SPA / ES6+ / Web API Runtime
// Prototypes, class/extends/super/this, Promise + Microtasks + async/await,
// Map/Set, ArrayBuffer + TypedArrays, RegExp (-> regex.asm), URL/URLSearchParams,
// FormData, MutationObserver, ShadowDOM, Object/Array SPA helpers.
// ============================================================================

// vm_lookup_p5_builtin(rdi=name_ptr, rsi=name_len) -> eax = OBJ_* or 0
vm_lookup_p5_builtin:
    stp x22, x21, [x28, #-16]!
    mov x21, x0
    mov x22, x1

    mov x0, x21
    mov x1, x22
    adrp x2, s_Promise
    add x2, x2, :lo12:s_Promise
    mov w3, #7
    call str_eq
    cbz w8, .Lm68_next
    mov w8, #21
    b vm_lookup_p5_builtin.ret
.Lm68_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_Map
    add x2, x2, :lo12:s_Map
    mov w3, #3
    call str_eq
    cbz w8, .Lm69_next
    mov w8, #22
    b vm_lookup_p5_builtin.ret
.Lm69_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_Set
    add x2, x2, :lo12:s_Set
    mov w3, #3
    call str_eq
    cbz w8, .Lm70_next
    mov w8, #23
    b vm_lookup_p5_builtin.ret
.Lm70_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_ArrayBuffer
    add x2, x2, :lo12:s_ArrayBuffer
    mov w3, #11
    call str_eq
    cbz w8, .Lm71_next
    mov w8, #24
    b vm_lookup_p5_builtin.ret
.Lm71_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_Int32Array
    add x2, x2, :lo12:s_Int32Array
    mov w3, #10
    call str_eq
    cbz w8, .Lm72_next
    mov w8, #25
    b vm_lookup_p5_builtin.ret
.Lm72_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_Float32Array
    add x2, x2, :lo12:s_Float32Array
    mov w3, #12
    call str_eq
    cbz w8, .Lm73_next
    mov w8, #90
    b vm_lookup_p5_builtin.ret
.Lm73_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_Float64Array
    add x2, x2, :lo12:s_Float64Array
    mov w3, #12
    call str_eq
    cbz w8, .Lm74_next
    mov w8, #26
    b vm_lookup_p5_builtin.ret
.Lm74_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_RegExp
    add x2, x2, :lo12:s_RegExp
    mov w3, #6
    call str_eq
    cbz w8, .Lm75_next
    mov w8, #27
    b vm_lookup_p5_builtin.ret
.Lm75_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_URL
    add x2, x2, :lo12:s_URL
    mov w3, #3
    call str_eq
    cbz w8, .Lm76_next
    mov w8, #28
    b vm_lookup_p5_builtin.ret
.Lm76_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_URLSearchParams
    add x2, x2, :lo12:s_URLSearchParams
    mov w3, #15
    call str_eq
    cbz w8, .Lm77_next
    mov w8, #29
    b vm_lookup_p5_builtin.ret
.Lm77_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_FormData
    add x2, x2, :lo12:s_FormData
    mov w3, #8
    call str_eq
    cbz w8, .Lm78_next
    mov w8, #30
    b vm_lookup_p5_builtin.ret
.Lm78_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_MutationObserver
    add x2, x2, :lo12:s_MutationObserver
    mov w3, #16
    call str_eq
    cbz w8, .Lm79_next
    mov w8, #31
    b vm_lookup_p5_builtin.ret
.Lm79_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_Object
    add x2, x2, :lo12:s_Object
    mov w3, #6
    call str_eq
    cbz w8, .Lm80_next
    mov w8, #34
    b vm_lookup_p5_builtin.ret
.Lm80_next:
    mov x0, x21
    mov x1, x22
    adrp x2, s_Array
    add x2, x2, :lo12:s_Array
    mov w3, #5
    call str_eq
    cbz w8, .Lm81_next
    mov w8, #35
    b vm_lookup_p5_builtin.ret
.Lm81_next:

    mov w8, #0
vm_lookup_p5_builtin.ret:
    ldp x22, x21, [x28], #16
    return

// vm_val_eq(rdi=val1, rsi=val2) -> eax (1 loose-equal, 0 not equal)
vm_val_eq:
    ldr w8, [x0]    // mov eax, [rdi + VAL_TYPE]
    ldr w15, [x1]    // cmp eax, [rsi + VAL_TYPE]
    cmp w8, w15
    b.ne vm_val_eq.chk_num_eq
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq vm_val_eq.str_eq
    // cmp eax, JVT_NULL
    cbz w8, vm_val_eq.eq1
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq vm_val_eq.flt_eq
    ldr x3, [x0, #8]    // mov rcx, [rdi + VAL_DATA]
    ldr x15, [x1, #8]    // cmp rcx, [rsi + VAL_DATA]
    cmp x3, x15
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return
vm_val_eq.chk_num_eq:
// int == float or int == bool loose comparison
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq vm_val_eq.cne_r
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.ne vm_val_eq.ne
vm_val_eq.cne_r:
    ldr w3, [x1]    // mov ecx, [rsi + VAL_TYPE]
    cmp w3, #1    // cmp ecx, JVT_INT
    b.eq vm_val_eq.flt_eq
    cmp w3, #7    // cmp ecx, JVT_FLOAT
    b.ne vm_val_eq.ne
vm_val_eq.flt_eq:
    str x1, [x28, #-8]!
    call val_to_f64
    sub x28, x28, #16
    str d0, [x28]
    ldr x0, [x28, #16]
    call val_to_f64
    ldr d16, [x28]
    fcmp d0, d16
    add x28, x28, #24
    b.vs vm_val_eq.ne
    cset w12, eq
    csinc w12, w12, wzr, vc
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return
vm_val_eq.str_eq:
    ldr x8, [x0, #16]    // mov rax, [rdi + VAL_LEN]
    ldr x15, [x1, #16]    // cmp rax, [rsi + VAL_LEN]
    cmp x8, x15
    b.ne vm_val_eq.ne
    ldr x2, [x1, #8]    // mov rdx, [rsi + VAL_DATA]
    ldr x3, [x1, #16]    // mov rcx, [rsi + VAL_LEN]
    ldr x0, [x0, #8]    // mov rdi, [rdi + VAL_DATA]
    mov x1, x8
    call str_eq
    return
vm_val_eq.eq1:
    mov w8, #1
    return
vm_val_eq.ne:
    mov w8, #0
    return

// vm_val_strict_eq(rdi=val1, rsi=val2) -> eax (1 ===, 0 !==)
// Distinguishes null (VAL_DATA=1) from undefined (VAL_DATA=0), and NaN !== NaN!
vm_val_strict_eq:
    ldr w8, [x0]    // mov eax, [rdi + VAL_TYPE]
    ldr w3, [x1]    // mov ecx, [rsi + VAL_TYPE]
    cmp w8, w3
    b.ne vm_val_strict_eq.chk_if
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq vm_val_strict_eq.str_eq
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq vm_val_strict_eq.flt_eq
    ldr x3, [x0, #8]    // mov rcx, [rdi + VAL_DATA]
    ldr x15, [x1, #8]    // cmp rcx, [rsi + VAL_DATA]
    cmp x3, x15
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return
vm_val_strict_eq.chk_if:
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq vm_val_strict_eq.if2
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.ne vm_val_strict_eq.ne
vm_val_strict_eq.if2:
    cmp w3, #1    // cmp ecx, JVT_INT
    b.eq vm_val_strict_eq.flt_eq
    cmp w3, #7    // cmp ecx, JVT_FLOAT
    b.ne vm_val_strict_eq.ne
vm_val_strict_eq.flt_eq:
    str x1, [x28, #-8]!
    call val_to_f64
    sub x28, x28, #16
    str d0, [x28]
    ldr x0, [x28, #16]
    call val_to_f64
    ldr d16, [x28]
    fcmp d0, d16
    add x28, x28, #24
    b.vs vm_val_strict_eq.ne
    cset w12, eq
    csinc w12, w12, wzr, vc
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    return
vm_val_strict_eq.str_eq:
    ldr x8, [x0, #16]    // mov rax, [rdi + VAL_LEN]
    ldr x15, [x1, #16]    // cmp rax, [rsi + VAL_LEN]
    cmp x8, x15
    b.ne vm_val_strict_eq.ne
    ldr x2, [x1, #8]    // mov rdx, [rsi + VAL_DATA]
    ldr x3, [x1, #16]    // mov rcx, [rsi + VAL_LEN]
    ldr x0, [x0, #8]    // mov rdi, [rdi + VAL_DATA]
    mov x1, x8
    call str_eq
    return
vm_val_strict_eq.ne:
    mov w8, #0
    return

// ============================================================================
// Microtask Queue & Promise Engine
// ============================================================================

// vm_enqueue_mt(rdi=vm, esi=fn_idx, edx=next_promise_id, rcx=arg_val_ptr, r8d=is_catch)
vm_enqueue_mt:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    ldr w8, [x19, #348]    // mov eax, [rbx + VM_MT_TAIL]
    mov w5, w8
    ldr w15, [x19, #344]    // sub r9d, [rbx + VM_MT_HEAD]
    sub w5, w5, w15
    cmp w5, #256    // cmp r9d, VM_MT_CAP
    b.hs vm_enqueue_mt.full
    ldr w14, [x19, #348]    // inc dword [rbx + VM_MT_TAIL]
    add w14, w14, #1
    str w14, [x19, #348]
    and w8, w8, #0xff    // and eax, VM_MT_CAP - 1
    lsl x8, x8, #6
    add x21, x19, x8    // lea r12, [rbx + VM_MT_OFF + rax]
    add x21, x21, #4210688
    add x21, x21, #3328
    str w1, [x21]    // mov [r12 + MT_FN_IDX], esi
    str w2, [x21, #4]    // mov [r12 + MT_PROMISE_ID], edx
    str w4, [x21, #32]    // mov [r12 + MT_IS_CATCH], r8d
    add x0, x21, #8    // lea rdi, [r12 + MT_ARG]
    cbz x3, vm_enqueue_mt.null_arg
    mov x1, x3
    call val_copy
    b vm_enqueue_mt.full
vm_enqueue_mt.null_arg:
    call val_set_null
vm_enqueue_mt.full:
    ldp x21, x19, [x28], #16
    return

// vm_drain_microtasks(rdi=vm)
// Drains queued Promise/MutationObserver microtasks in FIFO order.
vm_drain_microtasks:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=arg_copy, [rsp+24..47]=ret_val, [rsp+48]=saved_err, [rsp+56]=budget, [rsp+64..87]=saved_last_val
    sub x28, x28, #96
    mov x19, x0
    ldr w8, [x19, #344]    // mov eax, [rbx + VM_MT_HEAD]
    ldr w15, [x19, #348]    // cmp eax, [rbx + VM_MT_TAIL]
    cmp w8, w15
    b.eq vm_drain_microtasks.done_nosave
    add x0, x28, #64
    add x1, x19, #120    // lea rsi, [rbx + VM_LAST_VAL]
    call val_copy
    mov w14, #64    // max microtasks per drain
    str w14, [x28, #56]

vm_drain_microtasks.loop:
    ldr w14, [x28, #56]
    cbz w14, vm_drain_microtasks.done
    ldr w14, [x28, #56]
    sub w14, w14, #1
    str w14, [x28, #56]
    ldr w8, [x19, #344]    // mov eax, [rbx + VM_MT_HEAD]
    ldr w15, [x19, #348]    // cmp eax, [rbx + VM_MT_TAIL]
    cmp w8, w15
    b.eq vm_drain_microtasks.done
    ldr w14, [x19, #344]    // inc dword [rbx + VM_MT_HEAD]
    add w14, w14, #1
    str w14, [x19, #344]
    and w8, w8, #0xff    // and eax, VM_MT_CAP - 1
    lsl x8, x8, #6
    add x21, x19, x8    // lea r12, [rbx + VM_MT_OFF + rax]
    add x21, x21, #4210688
    add x21, x21, #3328
    ldr w22, [x21]    // mov r13d, [r12 + MT_FN_IDX]
    ldr w23, [x21, #4]    // mov r14d, [r12 + MT_PROMISE_ID]
    mov x0, x28
    add x1, x21, #8    // lea rsi, [r12 + MT_ARG]
    call val_copy

// Save & clear error around microtask invocation
    ldr w8, [x19, #36]    // mov eax, [rbx + VM_ERROR]
    str w8, [x28, #48]
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0

    mov x0, x19
    mov w1, w22
    mov x2, x28
    mov w3, #1
    add x4, x28, #24
    call js_call_fn

// Settle downstream promise if MT_PROMISE_ID >= 0
    cmp w23, #0
    b.mi vm_drain_microtasks.restore_err
    ldr w14, [x19, #36]    // cmp dword [rbx + VM_ERROR], 2
    cmp w14, #2
    b.eq vm_drain_microtasks.mt_threw
// If callback returned a Promise, flatten/chain it!
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_drain_microtasks.mt_resolve
    ldr w8, [x28, #32]    // mov eax, [rsp + 24 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_drain_microtasks.mt_resolve
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    add x16, x16, #4288512
    ldr w2, [x16, #4]
    tst w2, #0x2    // test edx, OBJF_PROMISE
    b.eq vm_drain_microtasks.mt_resolve
    tst w2, #0x40    // test edx, OBJF_PENDING
    b.ne vm_drain_microtasks.mt_resolve
    tst w2, #0x20    // test edx, OBJF_REJECTED
    b.ne vm_drain_microtasks.mt_inner_rej
    tst w2, #0x8    // test edx, OBJF_SELF_RESOLVE
    b.ne vm_drain_microtasks.mt_resolve
// Unwrap resolved inner promise value
    mov x0, x19
    mov w1, w8
    adrp x2, s_pv_key
    add x2, x2, :lo12:s_pv_key
    mov w3, #3
    add x4, x28, #24
    call vm_hobj_get
    b vm_drain_microtasks.mt_resolve
vm_drain_microtasks.mt_inner_rej:
    mov x0, x19
    mov w1, w8
    adrp x2, s_dunder_err
    add x2, x2, :lo12:s_dunder_err
    mov w3, #5
    add x4, x28, #24
    call vm_hobj_get
    mov x0, x19
    mov w1, w23
    add x2, x28, #24
    mov w3, #1
    call vm_promise_settle
    b vm_drain_microtasks.restore_err
vm_drain_microtasks.mt_resolve:
    mov x0, x19
    mov w1, w23
    add x2, x28, #24
    mov w3, #0
    call vm_promise_settle
    b vm_drain_microtasks.restore_err
vm_drain_microtasks.mt_threw:
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    mov x0, x19
    mov w1, w23
    add x2, x19, #288    // lea rdx, [rbx + VM_THROW_VAL]
    mov w3, #1
    call vm_promise_settle

vm_drain_microtasks.restore_err:
    ldr w8, [x28, #48]
    cbz w8, vm_drain_microtasks.loop
    str w8, [x19, #36]    // mov [rbx + VM_ERROR], eax
    b vm_drain_microtasks.loop

vm_drain_microtasks.done:
    add x0, x19, #120    // lea rdi, [rbx + VM_LAST_VAL]
    add x1, x28, #64
    call val_copy
vm_drain_microtasks.done_nosave:
    add x28, x28, #96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_promise_make_rejected(rdi=vm, rsi=err_val, rdx=out_val)
vm_promise_make_rejected:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_promise_make_rejected.fail
    mov w3, w8
    mov x13, #3872    // imul rdx, rcx, HOBJ_SIZE
    mul x2, x3, x13
    add x16, x19, x2    // or dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_REJECTED
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    mov w13, #34
    orr w14, w14, w13
    str w14, [x16, #4]
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    adrp x2, s_dunder_err
    add x2, x2, :lo12:s_dunder_err
    mov w3, #5
    mov x4, x21
    call vm_hobj_set
    ldr x3, [x28], #8
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x3, [x22, #8]    // mov [r13 + VAL_DATA], rcx
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b vm_promise_make_rejected.ret
vm_promise_make_rejected.fail:
    mov x0, x22
    call val_set_null
vm_promise_make_rejected.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_promise_settle(rdi=vm, esi=p_id, rdx=val_ptr, ecx=is_reject)
vm_promise_settle:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48    // [rsp..23]=cb_val, [rsp+24..47]=nextp_val
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov w23, w3
    cmp w21, #16384    // cmp r12d, VM_MAX_OBJS
    b.hs vm_promise_settle.done
    mov x13, #3872    // imul rax, r12, HOBJ_SIZE
    mul x8, x21, x13
    add x24, x19, x8    // lea r15, [rbx + VM_OBJS_OFF + rax]
    add x24, x24, #4288512
    ldr w14, [x24, #4]    // test dword [r15 + HOBJ_FLAGS], OBJF_PENDING
    tst w14, #0x40
    b.eq vm_promise_settle.done
    ldr w14, [x24, #4]    // and dword [r15 + HOBJ_FLAGS], ~OBJF_PENDING
    and w14, w14, #0xffffffbf
    str w14, [x24, #4]

    cbnz w23, vm_promise_settle.do_rej
// Fulfill
    mov x0, x19
    mov w1, w21
    adrp x2, s_pv_key
    add x2, x2, :lo12:s_pv_key
    mov w3, #3
    mov x4, x22
    call vm_hobj_set
// Check attached __next_p & __on_ok
    mov x0, x19
    mov w1, w21
    adrp x2, s_dunder_next_p
    add x2, x2, :lo12:s_dunder_next_p
    mov w3, #8
    add x4, x28, #24
    call vm_hobj_get
    cbz w8, vm_promise_settle.done
    mov x0, x19
    mov w1, w21
    adrp x2, s_dunder_on_ok
    add x2, x2, :lo12:s_dunder_on_ok
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_promise_settle.pass_ok
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_promise_settle.pass_ok
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    ldr w2, [x28, #32]    // mov edx, [rsp + 24 + VAL_DATA]
    mov x3, x22
    mov w4, #0
    call vm_enqueue_mt
    b vm_promise_settle.done
vm_promise_settle.pass_ok:
    mov x0, x19
    ldr w1, [x28, #32]    // mov esi, [rsp + 24 + VAL_DATA]
    mov x2, x22
    mov w3, #0
    call vm_promise_settle
    b vm_promise_settle.done

vm_promise_settle.do_rej:
    ldr w14, [x24, #4]    // or dword [r15 + HOBJ_FLAGS], OBJF_REJECTED
    orr w14, w14, #0x20
    str w14, [x24, #4]
    mov x0, x19
    mov w1, w21
    adrp x2, s_dunder_err
    add x2, x2, :lo12:s_dunder_err
    mov w3, #5
    mov x4, x22
    call vm_hobj_set
    mov x0, x19
    mov w1, w21
    adrp x2, s_dunder_next_p
    add x2, x2, :lo12:s_dunder_next_p
    mov w3, #8
    add x4, x28, #24
    call vm_hobj_get
    cbz w8, vm_promise_settle.done
    mov x0, x19
    mov w1, w21
    adrp x2, s_dunder_on_err
    add x2, x2, :lo12:s_dunder_on_err
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_promise_settle.pass_err
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_promise_settle.pass_err
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    ldr w2, [x28, #32]    // mov edx, [rsp + 24 + VAL_DATA]
    mov x3, x22
    mov w4, #1
    call vm_enqueue_mt
    b vm_promise_settle.done
vm_promise_settle.pass_err:
    mov x0, x19
    ldr w1, [x28, #32]    // mov esi, [rsp + 24 + VAL_DATA]
    mov x2, x22
    mov w3, #1
    call vm_promise_settle

vm_promise_settle.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_promise_then_catch(rdi=vm, rsi=pf, rdx=out_val, ecx=is_catch)
vm_promise_then_catch:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48    // [rsp..23]=val_tmp, [rsp+24..47]=next_p_val
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, w3    // is_catch

// Allocate downstream pending Promise next_p
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_promise_then_catch.done
    mov w24, w8    // next_p id
    mov x13, #3872    // imul rcx, r15, HOBJ_SIZE
    mul x3, x24, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_PENDING
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    mov w13, #66
    orr w14, w14, w13
    str w14, [x16, #4]
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    str x24, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r15
    str xzr, [x28, #40]    // mov qword [rsp + 24 + VAL_LEN], 0
    mov x0, x22
    add x1, x28, #24
    call val_copy

// Determine onOk (r8d) and onErr (r9d) fn indices (-1 if absent)
    mov w4, #-1
    mov w5, #-1
    cbnz w23, vm_promise_then_catch.is_catch_args
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_promise_then_catch.chk_state
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_promise_then_catch.chk_arg2
    ldr w4, [x21, #8]    // mov r8d, [r12 + PF_ARGS + VAL_DATA]
vm_promise_then_catch.chk_arg2:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_promise_then_catch.chk_state
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_promise_then_catch.chk_state
    ldr w5, [x21, #32]    // mov r9d, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    b vm_promise_then_catch.chk_state
vm_promise_then_catch.is_catch_args:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_promise_then_catch.chk_state
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_promise_then_catch.chk_state
    ldr w5, [x21, #8]    // mov r9d, [r12 + PF_ARGS + VAL_DATA]

vm_promise_then_catch.chk_state:
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    add x16, x16, #4288512
    ldr w2, [x16, #4]
    tst w2, #0x40    // test edx, OBJF_PENDING
    b.ne vm_promise_then_catch.attach_pending
    tst w2, #0x20    // test edx, OBJF_REJECTED
    b.ne vm_promise_then_catch.already_rej

// Already fulfilled: extract resolved value into [rsp]
    tst w2, #0x8    // test edx, OBJF_SELF_RESOLVE
    b.eq vm_promise_then_catch.unw_ok
    str x4, [x28, #-8]!
    mov x0, x28
    add x0, x0, #8
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    ldr x4, [x28], #8
    b vm_promise_then_catch.disp_ok
vm_promise_then_catch.unw_ok:
    str x4, [x28, #-8]!
    mov x0, x28
    add x0, x0, #8
    call val_set_null
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_pv_key
    add x2, x2, :lo12:s_pv_key
    mov w3, #3
    add x4, x28, #8
    call vm_hobj_get
    ldr x4, [x28], #8
vm_promise_then_catch.disp_ok:
    cmp w4, #0
    b.mi vm_promise_then_catch.fwd_ok
    mov x0, x19
    mov w1, w4
    mov w2, w24
    mov x3, x28
    mov w4, #0
    call vm_enqueue_mt
    b vm_promise_then_catch.done
vm_promise_then_catch.fwd_ok:
    mov x0, x19
    mov w1, w24
    mov x2, x28
    mov w3, #0
    call vm_promise_settle
    b vm_promise_then_catch.done

vm_promise_then_catch.already_rej:
    str x5, [x28, #-8]!
    mov x0, x28
    add x0, x0, #8
    call val_set_null
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_err
    add x2, x2, :lo12:s_dunder_err
    mov w3, #5
    add x4, x28, #8
    call vm_hobj_get
    ldr x5, [x28], #8
    cmp w5, #0
    b.mi vm_promise_then_catch.fwd_err
    mov x0, x19
    mov w1, w5
    mov w2, w24
    mov x3, x28
    mov w4, #1
    call vm_enqueue_mt
    b vm_promise_then_catch.done
vm_promise_then_catch.fwd_err:
    mov x0, x19
    mov w1, w24
    mov x2, x28
    mov w3, #1
    call vm_promise_settle
    b vm_promise_then_catch.done

vm_promise_then_catch.attach_pending:
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_next_p
    add x2, x2, :lo12:s_dunder_next_p
    mov w3, #8
    add x4, x28, #40
    call vm_hobj_set
    ldp x5, x4, [x28], #16
    cmp w4, #0
    b.mi vm_promise_then_catch.att_err
    str x5, [x28, #-8]!
    mov w14, #5    // mov dword [rsp + 8 + VAL_TYPE], JVT_FN
    str w14, [x28, #8]
    str x4, [x28, #16]    // mov [rsp + 8 + VAL_DATA], r8
    str xzr, [x28, #24]    // mov qword [rsp + 8 + VAL_LEN], 0
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_on_ok
    add x2, x2, :lo12:s_dunder_on_ok
    mov w3, #7
    add x4, x28, #8
    call vm_hobj_set
    ldr x5, [x28], #8
vm_promise_then_catch.att_err:
    cmp w5, #0
    b.mi vm_promise_then_catch.done
    mov w14, #5    // mov dword [rsp + VAL_TYPE], JVT_FN
    str w14, [x28]
    str x5, [x28, #8]    // mov [rsp + VAL_DATA], r9
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_on_err
    add x2, x2, :lo12:s_dunder_on_err
    mov w3, #8
    mov x4, x28
    call vm_hobj_set

vm_promise_then_catch.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_exec_promise_ns(rdi=vm, rsi=pf, rdx=out_val)
// Handles Promise.resolve(v) and Promise.reject(e)
vm_exec_promise_ns:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x0, x28
    call val_set_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_promise_ns.chk_m
    mov x0, x28
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
vm_exec_promise_ns.chk_m:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_resolve
    add x2, x2, :lo12:s_resolve
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_promise_ns.chk_rej
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b vm_exec_promise_ns.done
vm_exec_promise_ns.chk_rej:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_reject
    add x2, x2, :lo12:s_reject
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_promise_ns.done
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_make_rejected
vm_exec_promise_ns.done:
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_await_val(rdi=vm, rsi=val_inout)
// Drains microtasks and unwraps Promise (throwing if rejected).
vm_await_val:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x0, x19
    call vm_drain_microtasks
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_await_val.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_await_val.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    add x16, x16, #4288512
    ldr w2, [x16, #4]
    tst w2, #0x2    // test edx, OBJF_PROMISE
    b.eq vm_await_val.done
    tst w2, #0x20    // test edx, OBJF_REJECTED
    b.ne vm_await_val.rej
    tst w2, #0x8    // test edx, OBJF_SELF_RESOLVE
    b.ne vm_await_val.done
    mov x0, x19
    mov w1, w8
    adrp x2, s_pv_key
    add x2, x2, :lo12:s_pv_key
    mov w3, #3
    mov x4, x21
    call vm_hobj_get
    b vm_await_val.done
vm_await_val.rej:
    mov x0, x19
    mov w1, w8
    adrp x2, s_dunder_err
    add x2, x2, :lo12:s_dunder_err
    mov w3, #5
    add x4, x19, #288    // lea r8, [rbx + VM_THROW_VAL]
    call vm_hobj_get
    mov w14, #2    // mov dword [rbx + VM_ERROR], 2
    str w14, [x19, #36]
vm_await_val.done:
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Phase 5 Built-in Constructor Dispatcher: vm_exec_p5_ctor(rdi=vm, rsi=pf, rdx=out_val)
// ============================================================================
vm_exec_p5_ctor:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x8, [x21, #392]    // mov rax, [r12 + PF_OBJ + VAL_DATA]

    cmp x8, #32    // cmp rax, OBJ_PROM_RESOLVE_FN
    b.eq vm_exec_p5_ctor.c_prom_res
    cmp x8, #33    // cmp rax, OBJ_PROM_REJECT_FN
    b.eq vm_exec_p5_ctor.c_prom_rej
    cmp x8, #21    // cmp rax, OBJ_PROMISE_CTOR
    b.eq vm_exec_p5_ctor.c_promise
    cmp x8, #22    // cmp rax, OBJ_MAP_CTOR
    b.eq vm_exec_p5_ctor.c_map
    cmp x8, #23    // cmp rax, OBJ_SET_CTOR
    b.eq vm_exec_p5_ctor.c_set
    cmp x8, #24    // cmp rax, OBJ_ARRAYBUF_CTOR
    b.eq vm_exec_p5_ctor.c_arraybuf
    cmp x8, #25    // cmp rax, OBJ_INT32ARRAY_CTOR
    b.eq vm_exec_p5_ctor.c_i32arr
    cmp x8, #90    // cmp rax, OBJ_FLOAT32ARRAY_CT
    b.eq vm_exec_p5_ctor.c_f32arr
    cmp x8, #26    // cmp rax, OBJ_FLOAT64ARRAY_CT
    b.eq vm_exec_p5_ctor.c_f64arr
    cmp x8, #27    // cmp rax, OBJ_REGEXP_CTOR
    b.eq vm_exec_p5_ctor.c_regexp
    cmp x8, #28    // cmp rax, OBJ_URL_CTOR
    b.eq vm_exec_p5_ctor.c_url
    cmp x8, #29    // cmp rax, OBJ_URLSP_CTOR
    b.eq vm_exec_p5_ctor.c_urlsp
    cmp x8, #30    // cmp rax, OBJ_FORMDATA_CTOR
    b.eq vm_exec_p5_ctor.c_formdata
    cmp x8, #31    // cmp rax, OBJ_MUTOBS_CTOR
    b.eq vm_exec_p5_ctor.c_mutobs
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_prom_res:
    mov w3, #0
    b vm_exec_p5_ctor.c_prom_settle
vm_exec_p5_ctor.c_prom_rej:
    mov w3, #1
vm_exec_p5_ctor.c_prom_settle:
    str x3, [x28, #-8]!
    mov x0, x28
    add x0, x0, #8
    call val_set_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_p5_ctor.cps_go
    mov x0, x28
    add x0, x0, #8
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
vm_exec_p5_ctor.cps_go:
    ldr x3, [x28], #8
    mov x0, x19
    ldr w1, [x21, #388]    // mov esi, [r12 + PF_OBJ + VAL_EXTRA]
    mov x2, x28
    call vm_promise_settle
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_promise:
// new Promise((resolve, reject) => ...)
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov w23, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROMISE | OBJF_PENDING
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    mov w13, #66
    orr w14, w14, w13
    str w14, [x16, #4]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_p5_ctor.done
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_exec_p5_ctor.done
// Build [resolve_fn, reject_fn] args on stack [rsp..47]
    mov w14, #6    // mov dword [rsp + VAL_TYPE], JVT_OBJ
    str w14, [x28]
    str w23, [x28, #4]    // mov [rsp + VAL_EXTRA], r14d
    mov x14, #32    // mov qword [rsp + VAL_DATA], OBJ_PROM_RESOLVE_FN
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov w14, #6    // mov dword [rsp + VAL_SIZE + VAL_TYPE], JVT_OBJ
    str w14, [x28, #24]
    str w23, [x28, #28]    // mov [rsp + VAL_SIZE + VAL_EXTRA], r14d
    mov x14, #33    // mov qword [rsp + VAL_SIZE + VAL_DATA], OBJ_PROM_REJECT_FN
    str x14, [x28, #32]
    str xzr, [x28, #40]    // mov qword [rsp + VAL_SIZE + VAL_LEN], 0
    sub x28, x28, #32
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    add x2, x28, #32
    mov w3, #2
    mov x4, x28
    call js_call_fn
    add x28, x28, #32
    ldr w14, [x19, #36]    // cmp dword [rbx + VM_ERROR], 2
    cmp w14, #2
    b.ne vm_exec_p5_ctor.done
    str wzr, [x19, #36]    // mov dword [rbx + VM_ERROR], 0
    mov x0, x19
    mov w1, w23
    add x2, x19, #288    // lea rdx, [rbx + VM_THROW_VAL]
    mov w3, #1
    call vm_promise_settle
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_map:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov w23, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov w24, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_MAP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x100
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    add x16, x16, #4288512
    str x8, [x16, #16]
// Set __proto__ = Map.prototype
    sub x28, x28, #32
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    adrp x16, g_proto_map
    ldr w8, [x16, :lo12:g_proto_map]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
    add x28, x28, #32
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
// Optional initial iterable array of [k, v] pairs
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_p5_ctor.done
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne vm_exec_p5_ctor.done
    ldr w4, [x21, #8]    // mov r8d, [r12 + PF_ARGS + VAL_DATA]
    lsl x4, x4, #5
    add x16, x19, x4    // mov r9d, [rbx + VM_ARRS_OFF + r8 + HARR_LEN]
    add x16, x16, #3686400
    ldr w5, [x16, #3328]
    mov w3, #0
    sub x28, x28, #80
vm_exec_p5_ctor.cmap_l:
    cmp w3, w5
    b.hs vm_exec_p5_ctor.cmap_d
    stp x5, x3, [x28, #-16]!
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    mov w2, w3
    add x3, x28, #16
    call vm_harr_get
    ldr w14, [x28, #16]    // cmp dword [rsp + 16 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne vm_exec_p5_ctor.cmap_n
    ldr w8, [x28, #24]    // mov eax, [rsp + 16 + VAL_DATA]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, w8
    mov w2, #0
    add x3, x28, #48
    call vm_harr_get
    ldr x8, [x28], #8
    mov x0, x19
    mov w1, w8
    mov w2, #1
    add x3, x28, #64
    call vm_harr_get
    mov x0, x19
    mov w1, w24
    add x2, x28, #40
    call vm_harr_push
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // mov esi, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr w1, [x16, #16]
    mov x0, x19
    add x2, x28, #64
    call vm_harr_push
vm_exec_p5_ctor.cmap_n:
    ldp x5, x3, [x28], #16
    add w3, w3, #1
    b vm_exec_p5_ctor.cmap_l
vm_exec_p5_ctor.cmap_d:
    add x28, x28, #80
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_set:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov w23, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov w24, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_SET
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x200
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
// Set __proto__ = Set.prototype
    sub x28, x28, #32
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    adrp x16, g_proto_set
    ldr w8, [x16, :lo12:g_proto_set]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
    add x28, x28, #32
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
// Optional initial iterable array (normalizing -0.0 -> 0)
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_p5_ctor.done
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne vm_exec_p5_ctor.done
    ldr w4, [x21, #8]    // mov r8d, [r12 + PF_ARGS + VAL_DATA]
    lsl x4, x4, #5
    add x16, x19, x4    // mov r9d, [rbx + VM_ARRS_OFF + r8 + HARR_LEN]
    add x16, x16, #3686400
    ldr w5, [x16, #3328]
    mov w3, #0
    sub x28, x28, #32
vm_exec_p5_ctor.cset_l:
    cmp w3, w5
    b.hs vm_exec_p5_ctor.cset_d
    stp x5, x3, [x28, #-16]!
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    mov w2, w3
    add x3, x28, #16
    call vm_harr_get
// Normalize -0.0 to int 0
    ldr w14, [x28, #16]    // cmp dword [rsp + 16 + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.ne vm_exec_p5_ctor.cset_dedup
    ldr x8, [x28, #24]    // mov rax, [rsp + 16 + VAL_DATA]
    mov x2, #0x7fffffffffffffff
    tst x8, x2
    b.ne vm_exec_p5_ctor.cset_dedup
    mov w14, #1    // mov dword [rsp + 16 + VAL_TYPE], JVT_INT
    str w14, [x28, #16]
    str xzr, [x28, #24]    // mov qword [rsp + 16 + VAL_DATA], 0
vm_exec_p5_ctor.cset_dedup:
    mov x8, x24
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    mov w2, #0
vm_exec_p5_ctor.cset_dl:
    ldr w15, [x4]    // cmp edx, [r8 + HARR_LEN]
    cmp w2, w15
    b.hs vm_exec_p5_ctor.cset_push
    mov x13, #24    // imul rax, rdx, VAL_SIZE
    mul x8, x2, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    add x1, x28, #16
    stp x4, x2, [x28, #-16]!
    call vm_val_strict_eq
    ldp x4, x2, [x28], #16
    cbnz w8, vm_exec_p5_ctor.cset_n
    add w2, w2, #1
    b vm_exec_p5_ctor.cset_dl
vm_exec_p5_ctor.cset_push:
    mov x0, x19
    mov w1, w24
    add x2, x28, #16
    call vm_harr_push
vm_exec_p5_ctor.cset_n:
    ldp x5, x3, [x28], #16
    add w3, w3, #1
    b vm_exec_p5_ctor.cset_l
vm_exec_p5_ctor.cset_d:
    add x28, x28, #32
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_arraybuf:
    mov w23, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_p5_ctor.ab_alloc
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp x8, #0
    b.mi vm_exec_p5_ctor.ab_alloc
    mov x13, #0x1000000
    cmp x8, x13
    b.hi vm_exec_p5_ctor.done
    mov x23, x8
vm_exec_p5_ctor.ab_alloc:
    mov x24, x23
    cbnz x24, vm_exec_p5_ctor.ab_szok
    mov w24, #8
vm_exec_p5_ctor.ab_szok:
    cmp x24, #16384
    b.hi vm_exec_p5_ctor.ab_mm
    mov x0, x19
    mov x1, x24
    call vm_arena_alloc
    cbz x8, vm_exec_p5_ctor.done
    str x8, [x28, #-8]!
    mov x0, x8
    mov x1, x24
    call mem_zero
    ldr x8, [x28], #8
    b vm_exec_p5_ctor.ab_obj
vm_exec_p5_ctor.ab_mm:
    mov x0, x19
    mov x1, x24
    call vm_mmap_alloc
    cbz x8, vm_exec_p5_ctor.done
vm_exec_p5_ctor.ab_obj:
    mov x24, x8    // buf ptr
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ARRAYBUF
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x8000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], r14
    add x16, x16, #4288512
    str x23, [x16, #16]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_i32arr:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w3, #1    // kind 1 = Int32Array
    call vm_exec_typed_ctor
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_f32arr:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w3, #3    // kind 3 = Float32Array
    call vm_exec_typed_ctor
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_f64arr:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w3, #2    // kind 2 = Float64Array
    call vm_exec_typed_ctor
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_regexp:
// new RegExp(pat, flags)
    adrp x23, s_empty_str
    add x23, x23, :lo12:s_empty_str
    mov w24, #0
    mov w3, #0    // flags bitmask
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_p5_ctor.crx_mk
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x23, [x28]
    ldr x24, [x28, #8]
    mov w3, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_p5_ctor.crx_mk
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #16
    add x3, x28, #24
    call val_to_str
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    mov w3, #0
    mov w9, #0
vm_exec_p5_ctor.crx_fl:
    cmp x9, x5
    b.hs vm_exec_p5_ctor.crx_mk
    ldrb w14, [x4, x9]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #105
    b.ne vm_exec_p5_ctor.crx_fg
    orr w3, w3, #0x1
vm_exec_p5_ctor.crx_fg:
    and w14, w8, #0xff
    cmp w14, #103
    b.ne vm_exec_p5_ctor.crx_fn
    orr w3, w3, #0x2
vm_exec_p5_ctor.crx_fn:
    add x9, x9, #1
    b vm_exec_p5_ctor.crx_fl
vm_exec_p5_ctor.crx_mk:
    mov x0, x19
    mov x1, x23
    mov x2, x24
    mov x4, x22
    call vm_regexp_new
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_url:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_exec_url_ctor
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_urlsp:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_exec_urlsp_ctor
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_formdata:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov w23, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov w24, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_FORMDATA
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x2000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    add x16, x16, #4288512
    str x8, [x16, #16]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b vm_exec_p5_ctor.done

vm_exec_p5_ctor.c_mutobs:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_p5_ctor.done
    mov w23, w8
    mov w24, #-1
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_p5_ctor.cmo_st
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_exec_p5_ctor.cmo_st
    ldr w24, [x21, #8]    // mov r15d, [r12 + PF_ARGS + VAL_DATA]
vm_exec_p5_ctor.cmo_st:
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_MUTOBS
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x4000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    mov x14, #-1    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], -1
    add x16, x19, x3
    add x16, x16, #4288512
    str x14, [x16, #16]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14

vm_exec_p5_ctor.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// ES6 Classes, extends, new, this, super
// ============================================================================

// js_parse_class_stmt(rdi=vm)
// Parses: class Name [extends Base] { constructor(...) { ... } method(...) { ... } }
js_parse_class_stmt:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=tmp_val, [rsp+24]=name_ptr, [rsp+32]=name_len, [rsp+40]=cls_id, [rsp+48]=proto_id,
// [rsp+56]=mname_ptr, [rsp+64]=mname_len, [rsp+72]=is_async
    sub x28, x28, #88
    mov x19, x0

    mov x0, x19
    call js_lex_next    // consume 'class'
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_IDENT
    cmp w14, #3
    b.ne js_parse_class_stmt.bad
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #24]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #32]
    mov x0, x19
    call js_lex_next

// Allocate cls HOBJ & proto HOBJ (unless skipping)
    mov w14, #-1
    str w14, [x28, #40]
    mov w14, #-1
    str w14, [x28, #48]
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_class_stmt.chk_ext
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi js_parse_class_stmt.done
    str w8, [x28, #40]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_CLASS
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x80
    str w14, [x16, #4]
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi js_parse_class_stmt.done
    str w8, [x28, #48]
// cls.prototype = proto
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    ldr w1, [x28, #40]
    adrp x2, s_prototype
    add x2, x2, :lo12:s_prototype
    mov w3, #9
    mov x4, x28
    call vm_hobj_set

js_parse_class_stmt.chk_ext:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_EXTENDS
    cmp w14, #73
    b.ne js_parse_class_stmt.expect_lbrace
    mov x0, x19
    call js_lex_next
    mov x0, x19
    mov x1, x28
    call js_parse_primary
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_class_stmt.expect_lbrace
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne js_parse_class_stmt.expect_lbrace
// cls.__super__ = Base
    mov x0, x19
    ldr w1, [x28, #40]
    adrp x2, s_dunder_super
    add x2, x2, :lo12:s_dunder_super
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
// Link proto.__proto__ = Base.prototype
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    mov x0, x19
    adrp x2, s_prototype
    add x2, x2, :lo12:s_prototype
    mov w3, #9
    mov x4, x28
    call vm_hobj_get
    cbz w8, js_parse_class_stmt.expect_lbrace
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x28
    call vm_hobj_set

js_parse_class_stmt.expect_lbrace:
    mov x0, x19
    mov w1, #6    // mov esi, TOK_LBRACE
    call js_expect
    cbz w8, js_parse_class_stmt.done

js_parse_class_stmt.m_loop:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_class_stmt.done
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RBRACE
    cmp w14, #7
    b.eq js_parse_class_stmt.m_end
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, js_parse_class_stmt.bad
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_SEMI
    cmp w14, #8
    b.ne js_parse_class_stmt.m_chk_async
    mov x0, x19
    call js_lex_next
    b js_parse_class_stmt.m_loop

js_parse_class_stmt.m_chk_async:
    str wzr, [x28, #72]
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], KW_ASYNC
    cmp w14, #76
    b.ne js_parse_class_stmt.m_name
    mov w14, #1
    str w14, [x28, #72]
    mov x0, x19
    call js_lex_next

js_parse_class_stmt.m_name:
    ldr w8, [x19, #68]    // mov eax, [rbx + VM_TOK_KIND]
    cmp w8, #3    // cmp eax, TOK_IDENT
    b.eq js_parse_class_stmt.m_got_name
    cmp w8, #50    // cmp eax, KW_LET
    b.lo js_parse_class_stmt.bad
    cmp w8, #77    // cmp eax, KW_AWAIT
    b.hi js_parse_class_stmt.bad
js_parse_class_stmt.m_got_name:
    ldr x8, [x19, #72]    // mov rax, [rbx + VM_TOK_PTR]
    str x8, [x28, #56]
    ldr x8, [x19, #80]    // mov rax, [rbx + VM_TOK_LEN]
    str x8, [x28, #64]
    mov x0, x19
    call js_lex_next

// Parse method as function literal starting at '('
    mov x0, x19
    mov x1, x28
    mov w2, #0
    call js_parse_func_lit
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, js_parse_class_stmt.done
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_class_stmt.m_loop
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne js_parse_class_stmt.m_loop

    ldr w14, [x28, #72]
    cbz w14, js_parse_class_stmt.m_store
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    mov x13, #384    // imul rax, FN_SIZE
    mul x8, x8, x13
    add x16, x19, x8    // or dword [rbx + VM_FUNCS_OFF + rax + FN_FLAGS], FN_FLAG_ASYNC
    add x16, x16, #524288
    ldr w14, [x16, #828]
    orr w14, w14, #0x2
    str w14, [x16, #828]

js_parse_class_stmt.m_store:
// Check if method name == "constructor"
    ldr x0, [x28, #56]
    ldr x1, [x28, #64]
    adrp x2, s_constructor
    add x2, x2, :lo12:s_constructor
    mov w3, #11
    call str_eq
    cbz w8, js_parse_class_stmt.m_proto
    mov x0, x19
    ldr w1, [x28, #40]
    adrp x2, s_dunder_ctor
    add x2, x2, :lo12:s_dunder_ctor
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
    b js_parse_class_stmt.m_loop
js_parse_class_stmt.m_proto:
    mov x0, x19
    ldr w1, [x28, #48]
    ldr x2, [x28, #56]
    ldr x3, [x28, #64]
    mov x4, x28
    call vm_hobj_set
    b js_parse_class_stmt.m_loop

js_parse_class_stmt.m_end:
    mov x0, x19
    call js_lex_next    // consume '}'
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, js_parse_class_stmt.done
// Declare variable ClassName = cls_hobj
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr w8, [x28, #40]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    ldr x1, [x28, #24]
    ldr x2, [x28, #32]
    mov x3, x28
    call vm_decl_var
    b js_parse_class_stmt.done

js_parse_class_stmt.bad:
    mov x0, x19
    adrp x1, err_unexpected
    add x1, x1, :lo12:err_unexpected
    call vm_set_error
js_parse_class_stmt.done:
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_instantiate_class(rdi=vm, rsi=pf, rdx=out_val)
vm_instantiate_class:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=saved_this, [rsp+24..47]=tmp_val, [rsp+48..71]=ctor_val, [rsp+72]=saved_ctor, [rsp+80]=inst_id
    sub x28, x28, #96
    mov x19, x0
    mov x21, x1
    mov x22, x2

    ldr w23, [x21, #392]    // mov r14d, [r12 + PF_OBJ + VAL_DATA]  ; cls_id
    cmp w23, #16384    // cmp r14d, VM_MAX_OBJS
    b.hs vm_instantiate_class.done
    mov x13, #3872    // imul rax, r14, HOBJ_SIZE
    mul x8, x23, x13
    add x16, x19, x8    // test dword [rbx + VM_OBJS_OFF + rax + HOBJ_FLAGS], OBJF_CLASS
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x80
    b.eq vm_instantiate_class.done

// Allocate instance HOBJ
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_instantiate_class.done
    mov w24, w8    // inst_id
    str w8, [x28, #80]

// Link inst.__proto__ = cls.prototype
    mov x0, x19
    mov w1, w23
    adrp x2, s_prototype
    add x2, x2, :lo12:s_prototype
    mov w3, #9
    add x4, x28, #24
    call vm_hobj_get
    cbz w8, vm_instantiate_class.find_ctor
    mov x0, x19
    mov w1, w24
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    add x4, x28, #24
    call vm_hobj_set

vm_instantiate_class.find_ctor:
// Walk cls -> __super__ chain to find __ctor__
    mov w8, w23
    mov w5, #8
vm_instantiate_class.fc_l:
    stp x5, x8, [x28, #-16]!
    mov x0, x19
    mov w1, w8
    adrp x2, s_dunder_ctor
    add x2, x2, :lo12:s_dunder_ctor
    mov w3, #8
    add x4, x28, #64
    call vm_hobj_get
    ldp x5, x3, [x28], #16
    cbnz w8, vm_instantiate_class.run_ctor
    subs w5, w5, #1
    b.eq vm_instantiate_class.ret_inst
    str x5, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    adrp x2, s_dunder_super
    add x2, x2, :lo12:s_dunder_super
    mov w3, #9
    add x4, x28, #32
    call vm_hobj_get
    ldr x5, [x28], #8
    cbz w8, vm_instantiate_class.ret_inst
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_instantiate_class.ret_inst
    ldr w8, [x28, #32]    // mov eax, [rsp + 24 + VAL_DATA]
    b vm_instantiate_class.fc_l

vm_instantiate_class.run_ctor:
    ldr w14, [x28, #48]    // cmp dword [rsp + 48 + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_instantiate_class.ret_inst
// Save VM_THIS_VAL & VM_CUR_CTOR
    mov x0, x28
    add x1, x19, #312    // lea rsi, [rbx + VM_THIS_VAL]
    call val_copy
    ldr w8, [x19, #336]    // mov eax, [rbx + VM_CUR_CTOR]
    str w8, [x28, #72]

// Bind this = inst, VM_CUR_CTOR = cls_id (ecx)
    mov w14, #8    // mov dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_HOBJ
    str w14, [x19, #312]
    str x24, [x19, #320]    // mov [rbx + VM_THIS_VAL + VAL_DATA], r15
    str xzr, [x19, #328]    // mov qword [rbx + VM_THIS_VAL + VAL_LEN], 0
    str w3, [x19, #336]    // mov [rbx + VM_CUR_CTOR], ecx

    mov x0, x19
    ldr w1, [x28, #56]    // mov esi, [rsp + 48 + VAL_DATA]
    mov x2, x21    // lea rdx, [r12 + PF_ARGS]
    ldr w3, [x21, #448]    // mov ecx, [r12 + PF_ARGC]
    add x4, x28, #24
    call js_call_fn

// Restore VM_THIS_VAL & VM_CUR_CTOR
    add x0, x19, #312    // lea rdi, [rbx + VM_THIS_VAL]
    mov x1, x28
    call val_copy
    ldr w8, [x28, #72]
    str w8, [x19, #336]    // mov [rbx + VM_CUR_CTOR], eax

vm_instantiate_class.ret_inst:
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    ldr w8, [x28, #80]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0

vm_instantiate_class.done:
    add x28, x28, #96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_instantiate_fn(rdi=vm, rsi=pf, rdx=out_val)
// Handles `new Fn(args...)` for classic function constructors!
vm_instantiate_fn:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #56    // [rsp..23]=saved_this, [rsp+24..47]=ret_tmp
    mov x19, x0
    mov x21, x1
    mov x22, x2

    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_instantiate_fn.done
    mov w23, w8

// Link inst.__proto__ = fn.prototype (CRITICAL for Preact & React 18 constructors!)
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    call vm_get_fn_obj
    cmp w8, #0
    b.mi vm_instantiate_fn.ifn_call
    mov x0, x19
    mov w1, w8
    adrp x2, s_prototype
    add x2, x2, :lo12:s_prototype
    mov w3, #9
    add x4, x28, #24
    call vm_hobj_get_raw
    cbz w8, vm_instantiate_fn.ifn_call
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    add x4, x28, #24
    call vm_hobj_set
vm_instantiate_fn.ifn_call:

    mov x0, x28
    add x1, x19, #312    // lea rsi, [rbx + VM_THIS_VAL]
    call val_copy
    mov w14, #8    // mov dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_HOBJ
    str w14, [x19, #312]
    str x23, [x19, #320]    // mov [rbx + VM_THIS_VAL + VAL_DATA], r14
    str xzr, [x19, #328]    // mov qword [rbx + VM_THIS_VAL + VAL_LEN], 0

    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    mov x2, x21    // lea rdx, [r12 + PF_ARGS]
    ldr w3, [x21, #448]    // mov ecx, [r12 + PF_ARGC]
    add x4, x28, #24
    call js_call_fn

    add x0, x19, #312    // lea rdi, [rbx + VM_THIS_VAL]
    mov x1, x28
    call val_copy

    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq vm_instantiate_fn.ret_explicit
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b vm_instantiate_fn.done
vm_instantiate_fn.ret_explicit:
    mov x0, x22
    add x1, x28, #24
    call val_copy
vm_instantiate_fn.done:
    add x28, x28, #56
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_call_super(rdi=vm, rsi=out_val)
// Handles `super(args...)` and `super.method(args...)`!
vm_call_super:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..191]=args[8], [rsp+192..215]=tmp1, [rsp+216..239]=tmp2, [rsp+240]=argc, [rsp+248]=saved_ctor
    sub x28, x28, #264
    mov x19, x0
    mov x21, x1
    mov x0, x21
    call val_set_null

    mov x0, x19
    call js_lex_next    // consume 'super'

// Look up parent class from VM_CUR_CTOR.__super__
    mov w22, #-1    // super_cls_id
    ldr w8, [x19, #336]    // mov eax, [rbx + VM_CUR_CTOR]
    cmp w8, #0
    b.mi vm_call_super.parse_kind
    mov x0, x19
    mov w1, w8
    adrp x2, s_dunder_super
    add x2, x2, :lo12:s_dunder_super
    mov w3, #9
    add x4, x28, #192
    call vm_hobj_get
    cbz w8, vm_call_super.parse_kind
    ldr w14, [x28, #192]    // cmp dword [rsp + 192 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_call_super.parse_kind
    ldr w22, [x28, #200]    // mov r13d, [rsp + 192 + VAL_DATA]

vm_call_super.parse_kind:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    cmp w14, #4
    b.eq vm_call_super.super_ctor
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_DOT
    cmp w14, #10
    b.ne vm_call_super.done
// super.method(args...)
    mov x0, x19
    call js_lex_next
    ldr x23, [x19, #72]    // mov r14, [rbx + VM_TOK_PTR]
    ldr x24, [x19, #80]    // mov r15, [rbx + VM_TOK_LEN]
    mov x0, x19
    call js_lex_next
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_LPAREN
    cmp w14, #4
    b.ne vm_call_super.done
    call vm_call_super.parse_sargs
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, vm_call_super.done
    cmp w22, #0
    b.mi vm_call_super.done
// Get super_cls.prototype -> method
    mov x0, x19
    mov w1, w22
    adrp x2, s_prototype
    add x2, x2, :lo12:s_prototype
    mov w3, #9
    add x4, x28, #192
    call vm_hobj_get
    cbz w8, vm_call_super.done
    mov x0, x19
    ldr w1, [x28, #200]    // mov esi, [rsp + 192 + VAL_DATA]
    mov x2, x23
    mov x3, x24
    add x4, x28, #216
    call vm_hobj_get
    cbz w8, vm_call_super.done
    ldr w14, [x28, #216]    // cmp dword [rsp + 216 + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_call_super.done
    ldr w8, [x19, #336]    // mov eax, [rbx + VM_CUR_CTOR]
    str w8, [x28, #248]
    str w22, [x19, #336]    // mov [rbx + VM_CUR_CTOR], r13d
    mov x0, x19
    ldr w1, [x28, #224]    // mov esi, [rsp + 216 + VAL_DATA]
    mov x2, x28
    ldr w3, [x28, #240]
    mov x4, x21
    call js_call_fn
    ldr w8, [x28, #248]
    str w8, [x19, #336]    // mov [rbx + VM_CUR_CTOR], eax
    b vm_call_super.done

vm_call_super.super_ctor:
    call vm_call_super.parse_sargs
    // cmp dword [rbx + VM_SKIPPING], 0
    ldr w14, [x19, #48]
    cbnz w14, vm_call_super.done
    cmp w22, #0
    b.mi vm_call_super.done
    mov x0, x19
    mov w1, w22
    adrp x2, s_dunder_ctor
    add x2, x2, :lo12:s_dunder_ctor
    mov w3, #8
    add x4, x28, #216
    call vm_hobj_get
    cbz w8, vm_call_super.done
    ldr w14, [x28, #216]    // cmp dword [rsp + 216 + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_call_super.done
    ldr w8, [x19, #336]    // mov eax, [rbx + VM_CUR_CTOR]
    str w8, [x28, #248]
    str w22, [x19, #336]    // mov [rbx + VM_CUR_CTOR], r13d
    mov x0, x19
    ldr w1, [x28, #224]    // mov esi, [rsp + 216 + VAL_DATA]
    mov x2, x28
    ldr w3, [x28, #240]
    mov x4, x21
    call js_call_fn
    ldr w8, [x28, #248]
    str w8, [x19, #336]    // mov [rbx + VM_CUR_CTOR], eax
    b vm_call_super.done

vm_call_super.parse_sargs:
    mov x0, x19
    call js_lex_next    // consume '('
    str xzr, [x28, #248]
vm_call_super.psa_l:
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_call_super.psa_r
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_RPAREN
    cmp w14, #5
    b.eq vm_call_super.psa_e
    // cmp dword [rbx + VM_TOK_KIND], TOK_EOF
    ldr w14, [x19, #68]
    cbz w14, vm_call_super.psa_r
    ldr x8, [x28, #248]
    cmp x8, #16    // cmp rax, FN_MAX_PARAMS
    b.hs vm_call_super.psa_skip
    mov x13, #24    // imul rcx, rax, VAL_SIZE
    mul x3, x8, x13
    add x1, x28, x3
    add x1, x1, #8
    mov x0, x19
    call js_parse_assign
    ldr x14, [x28, #248]
    add x14, x14, #1
    str x14, [x28, #248]
    b vm_call_super.psa_c
vm_call_super.psa_skip:
    sub x28, x28, #24
    mov x0, x19
    mov x1, x28
    call js_parse_assign
    add x28, x28, #24
vm_call_super.psa_c:
    ldr w14, [x19, #68]    // cmp dword [rbx + VM_TOK_KIND], TOK_COMMA
    cmp w14, #9
    b.ne vm_call_super.psa_l
    mov x0, x19
    call js_lex_next
    b vm_call_super.psa_l
vm_call_super.psa_e:
    mov x0, x19
    call js_lex_next
vm_call_super.psa_r:
    return

vm_call_super.done:
    add x28, x28, #264
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Map & Set Methods
// ============================================================================

// vm_exec_map_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_map_method:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3    // HOBJ*
    ldr w24, [x23, #8]    // mov r15d, [r14 + HOBJ_EXTRA]  ; keys arr_id
    str w24, [x28]
    ldr w8, [x23, #16]    // mov eax, [r14 + HOBJ_EXTRA2]  ; vals arr_id
    str w8, [x28, #4]

// .set(k, v)
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_set
    add x2, x2, :lo12:s_set
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_map_method.m_get
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_map_method.ret_self
// Search existing key
    ldr w8, [x28]
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    mov w5, #0
vm_exec_map_method.ms_find:
    ldr w15, [x4]    // cmp r9d, [r8 + HARR_LEN]
    cmp w5, w15
    b.hs vm_exec_map_method.ms_add
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    stp x5, x4, [x28, #-16]!
    call vm_val_eq
    ldp x5, x4, [x28], #16
    cbnz w8, vm_exec_map_method.ms_upd
    add w5, w5, #1
    b vm_exec_map_method.ms_find
vm_exec_map_method.ms_upd:
    mov x0, x19
    ldr w1, [x28, #4]
    mov w2, w5
    add x3, x21, #24    // lea rcx, [r12 + PF_ARGS + VAL_SIZE]
    call vm_harr_set
    b vm_exec_map_method.ret_self
vm_exec_map_method.ms_add:
    mov x0, x19
    ldr w1, [x28]
    mov x2, x21    // lea rdx, [r12 + PF_ARGS]
    call vm_harr_push
    mov x0, x19
    ldr w1, [x28, #4]
    add x2, x21, #24    // lea rdx, [r12 + PF_ARGS + VAL_SIZE]
    call vm_harr_push
vm_exec_map_method.ret_self:
    mov x0, x22
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    b vm_exec_map_method.done

vm_exec_map_method.m_get:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_get
    add x2, x2, :lo12:s_get
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_map_method.m_has
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_map_method.done
    ldr w8, [x28]
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    mov w5, #0
vm_exec_map_method.mg_l:
    ldr w15, [x4]    // cmp r9d, [r8 + HARR_LEN]
    cmp w5, w15
    b.hs vm_exec_map_method.done
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    stp x5, x4, [x28, #-16]!
    call vm_val_eq
    ldp x5, x4, [x28], #16
    cbnz w8, vm_exec_map_method.mg_hit
    add w5, w5, #1
    b vm_exec_map_method.mg_l
vm_exec_map_method.mg_hit:
    mov x0, x19
    ldr w1, [x28, #4]
    mov w2, w5
    mov x3, x22
    call vm_harr_get
    b vm_exec_map_method.done

vm_exec_map_method.m_has:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_has
    add x2, x2, :lo12:s_has
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_map_method.m_del
    mov w9, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_map_method.mh_ret
    ldr w8, [x28]
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    mov w5, #0
vm_exec_map_method.mh_l:
    ldr w15, [x4]    // cmp r9d, [r8 + HARR_LEN]
    cmp w5, w15
    b.hs vm_exec_map_method.mh_ret
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    stp x5, x4, [x28, #-16]!
    call vm_val_eq
    ldp x5, x4, [x28], #16
    cbnz w8, vm_exec_map_method.mh_yes
    add w5, w5, #1
    b vm_exec_map_method.mh_l
vm_exec_map_method.mh_yes:
    mov w9, #1
vm_exec_map_method.mh_ret:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x9, [x22, #8]    // mov [r13 + VAL_DATA], r10
    b vm_exec_map_method.done

vm_exec_map_method.m_del:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_delete
    add x2, x2, :lo12:s_delete
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_map_method.m_clr
    mov w9, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_map_method.md_ret
    ldr w8, [x28]
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    mov w5, #0
vm_exec_map_method.md_l:
    ldr w15, [x4]    // cmp r9d, [r8 + HARR_LEN]
    cmp w5, w15
    b.hs vm_exec_map_method.md_ret
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    stp x5, x4, [x28, #-16]!
    call vm_val_eq
    ldp x5, x4, [x28], #16
    cbnz w8, vm_exec_map_method.md_rm
    add w5, w5, #1
    b vm_exec_map_method.md_l
vm_exec_map_method.md_rm:
    mov w9, #1
// Shift elements [r9+1..len-1] left by 1 in both keys & vals
    ldr w3, [x4]    // mov ecx, [r8 + HARR_LEN]
    sub w3, w3, #1
    str w3, [x4]    // mov [r8 + HARR_LEN], ecx
    ldr w8, [x28, #4]
    lsl x8, x8, #5
    add x10, x19, x8    // lea r11, [rbx + VM_ARRS_OFF + rax]
    add x10, x10, #3686400
    add x10, x10, #3328
    str w3, [x10]    // mov [r11 + HARR_LEN], ecx
vm_exec_map_method.md_sh:
    cmp w5, w3
    b.hs vm_exec_map_method.md_ret
    add w2, w5, #1
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    mov x13, #24    // imul r15, rdx, VAL_SIZE
    mul x24, x2, x13
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    ldr x1, [x4, #8]    // mov rsi, [r8 + HARR_DATA]
    add x1, x1, x24
    call val_copy
    ldr x10, [x28]
    ldr x5, [x28, #16]
    add w2, w5, #1
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    mov x13, #24    // imul r15, rdx, VAL_SIZE
    mul x24, x2, x13
    ldr x0, [x10, #8]    // mov rdi, [r11 + HARR_DATA]
    add x0, x0, x8
    ldr x1, [x10, #8]    // mov rsi, [r11 + HARR_DATA]
    add x1, x1, x24
    call val_copy
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    add w5, w5, #1
    b vm_exec_map_method.md_sh
vm_exec_map_method.md_ret:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x9, [x22, #8]    // mov [r13 + VAL_DATA], r10
    b vm_exec_map_method.done

vm_exec_map_method.m_clr:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_clear
    add x2, x2, :lo12:s_clear
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_map_method.m_foreach
    ldr w8, [x28]
    lsl x8, x8, #5
    add x16, x19, x8    // mov dword [rbx + VM_ARRS_OFF + rax + HARR_LEN], 0
    add x16, x16, #3686400
    str wzr, [x16, #3328]
    ldr w8, [x28, #4]
    lsl x8, x8, #5
    add x16, x19, x8    // mov dword [rbx + VM_ARRS_OFF + rax + HARR_LEN], 0
    add x16, x16, #3686400
    str wzr, [x16, #3328]
    b vm_exec_map_method.done

vm_exec_map_method.m_foreach:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_forEach
    add x2, x2, :lo12:s_forEach
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_map_method.done
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_map_method.done
    ldr w8, [x28]    // keys arr_id
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    mov w24, #0
    sub x28, x28, #112    // [rsp..71]=args[3], [rsp+72..95]=ret
vm_exec_map_method.mfe_l:
    cmp w24, w23
    b.hs vm_exec_map_method.mfe_d
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_exec_map_method.mfe_d
    mov x0, x19
    ldr w1, [x28, #116]    // vals arr_id
    mov w2, w24
    mov x3, x28    // arg0 = val
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #112]    // keys arr_id
    mov w2, w24
    add x3, x28, #24    // lea rcx, [rsp + VAL_SIZE]  ; arg1 = key
    call vm_harr_get
    add x0, x28, #48    // lea rdi, [rsp + VAL_SIZE*2]  ; arg2 = map
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    mov w2, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_map_method.mfe_c
    add x2, x21, #24    // lea rdx, [r12 + PF_ARGS + VAL_SIZE]
vm_exec_map_method.mfe_c:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x3, x28
    mov w4, #3
    add x5, x28, #72
    call js_call_val
    add w24, w24, #1
    b vm_exec_map_method.mfe_l
vm_exec_map_method.mfe_d:
    add x28, x28, #112

vm_exec_map_method.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_exec_set_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_set_method:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr w23, [x3, #8]    // mov r14d, [rcx + HOBJ_EXTRA]  ; items arr_id

// .add(v)
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_add
    add x2, x2, :lo12:s_add
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_set_method.s_has
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_set_method.ret_self
    mov x8, x23
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    mov w5, #0
vm_exec_set_method.sa_l:
    ldr w15, [x4]    // cmp r9d, [r8 + HARR_LEN]
    cmp w5, w15
    b.hs vm_exec_set_method.sa_push
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    stp x5, x4, [x28, #-16]!
    call vm_val_eq
    ldp x5, x4, [x28], #16
    cbnz w8, vm_exec_set_method.ret_self
    add w5, w5, #1
    b vm_exec_set_method.sa_l
vm_exec_set_method.sa_push:
    mov x0, x19
    mov w1, w23
    mov x2, x21    // lea rdx, [r12 + PF_ARGS]
    call vm_harr_push
vm_exec_set_method.ret_self:
    mov x0, x22
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    b vm_exec_set_method.done

vm_exec_set_method.s_has:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_has
    add x2, x2, :lo12:s_has
    mov w3, #3
    call str_eq
    cbz w8, vm_exec_set_method.s_del
    mov w9, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_set_method.sh_ret
    mov x8, x23
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    mov w5, #0
vm_exec_set_method.sh_l:
    ldr w15, [x4]    // cmp r9d, [r8 + HARR_LEN]
    cmp w5, w15
    b.hs vm_exec_set_method.sh_ret
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    stp x5, x4, [x28, #-16]!
    call vm_val_eq
    ldp x5, x4, [x28], #16
    cbnz w8, vm_exec_set_method.sh_yes
    add w5, w5, #1
    b vm_exec_set_method.sh_l
vm_exec_set_method.sh_yes:
    mov w9, #1
vm_exec_set_method.sh_ret:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x9, [x22, #8]    // mov [r13 + VAL_DATA], r10
    b vm_exec_set_method.done

vm_exec_set_method.s_del:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_delete
    add x2, x2, :lo12:s_delete
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_set_method.s_clr
    mov w9, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_set_method.sd_ret
    mov x8, x23
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    mov w5, #0
vm_exec_set_method.sd_l:
    ldr w15, [x4]    // cmp r9d, [r8 + HARR_LEN]
    cmp w5, w15
    b.hs vm_exec_set_method.sd_ret
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    stp x5, x4, [x28, #-16]!
    call vm_val_eq
    ldp x5, x4, [x28], #16
    cbnz w8, vm_exec_set_method.sd_rm
    add w5, w5, #1
    b vm_exec_set_method.sd_l
vm_exec_set_method.sd_rm:
    mov w9, #1
    ldr w3, [x4]    // mov ecx, [r8 + HARR_LEN]
    sub w3, w3, #1
    str w3, [x4]    // mov [r8 + HARR_LEN], ecx
vm_exec_set_method.sd_sh:
    cmp w5, w3
    b.hs vm_exec_set_method.sd_ret
    add w2, w5, #1
    mov x13, #24    // imul rax, r9, VAL_SIZE
    mul x8, x5, x13
    mov x13, #24    // imul r15, rdx, VAL_SIZE
    mul x24, x2, x13
    stp x4, x3, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    ldr x0, [x4, #8]    // mov rdi, [r8 + HARR_DATA]
    add x0, x0, x8
    ldr x1, [x4, #8]    // mov rsi, [r8 + HARR_DATA]
    add x1, x1, x24
    call val_copy
    ldp x9, x5, [x28], #16
    ldp x4, x3, [x28], #16
    add w5, w5, #1
    b vm_exec_set_method.sd_sh
vm_exec_set_method.sd_ret:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x9, [x22, #8]    // mov [r13 + VAL_DATA], r10
    b vm_exec_set_method.done

vm_exec_set_method.s_clr:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_clear
    add x2, x2, :lo12:s_clear
    mov w3, #5
    call str_eq
    cbz w8, vm_exec_set_method.s_foreach
    mov x8, x23
    lsl x8, x8, #5
    add x16, x19, x8    // mov dword [rbx + VM_ARRS_OFF + rax + HARR_LEN], 0
    add x16, x16, #3686400
    str wzr, [x16, #3328]
    b vm_exec_set_method.done

vm_exec_set_method.s_foreach:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_forEach
    add x2, x2, :lo12:s_forEach
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_set_method.done
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_set_method.done
    mov x8, x23
    lsl x8, x8, #5
    add x16, x19, x8    // mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w8, [x16, #3328]
    str x8, [x28, #-8]!    // [rsp] = len
    sub x28, x28, #112    // [rsp..71]=args[3], [rsp+72..95]=ret
    mov w24, #0
vm_exec_set_method.sfe_l:
    ldr w15, [x28, #112]
    cmp w24, w15
    b.hs vm_exec_set_method.sfe_d
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_exec_set_method.sfe_d
    mov x0, x19
    mov w1, w23
    mov w2, w24
    mov x3, x28    // arg0 = val
    call vm_harr_get
    add x0, x28, #24    // lea rdi, [rsp + VAL_SIZE]  ; arg1 = val
    mov x1, x28
    call val_copy
    add x0, x28, #48    // lea rdi, [rsp + VAL_SIZE*2]  ; arg2 = set
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    mov w2, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_set_method.sfe_c
    add x2, x21, #24    // lea rdx, [r12 + PF_ARGS + VAL_SIZE]
vm_exec_set_method.sfe_c:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x3, x28
    mov w4, #3
    add x5, x28, #72
    call js_call_val
    add w24, w24, #1
    b vm_exec_set_method.sfe_l
vm_exec_set_method.sfe_d:
    add x28, x28, #120

vm_exec_set_method.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Typed Arrays Constructor: vm_exec_typed_ctor(rdi=vm, rsi=pf, rdx=out_val, ecx=kind)
// kind: 0=Uint8Array (1B), 1=Int32Array (4B), 2=Float64Array (8B)
// Supports: (len), (ArrayBuffer[, byteOff, len]), (JVT_BYTES[, off, len]), (JVT_ARR)
// ============================================================================
vm_exec_typed_ctor:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, w3    // kind (0, 1, 2) -> shift = 0, 2, 3
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_typed_ctor.done

// Check ArrayBuffer argument
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_typed_ctor.chk_bytes
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_exec_typed_ctor.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ARRAYBUF
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x8000
    b.eq vm_exec_typed_ctor.done
    add x16, x19, x3    // mov r8, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]  ; data ptr
    add x16, x16, #4288512
    ldr x4, [x16, #8]
    add x16, x19, x3    // mov r9, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]  ; byteLength
    add x16, x16, #4288512
    ldr x5, [x16, #16]
    b vm_exec_typed_ctor.view_buf

vm_exec_typed_ctor.chk_bytes:
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_BYTES
    cmp w14, #10
    b.ne vm_exec_typed_ctor.chk_arr
    ldr x4, [x21, #8]    // mov r8, [r12 + PF_ARGS + VAL_DATA]
    ldr x5, [x21, #16]    // mov r9, [r12 + PF_ARGS + VAL_LEN]
vm_exec_typed_ctor.view_buf:
    mov w9, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_typed_ctor.vb_ok
    stp x5, x4, [x28, #-16]!
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    ldp x5, x4, [x28], #16
    mov x9, x8
    cmp x9, #0
    b.pl vm_exec_typed_ctor.vb_o
    mov w9, #0
vm_exec_typed_ctor.vb_o:
    cmp x9, x5
    csel x9, x5, x9, hi
    sub x5, x5, x9
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo vm_exec_typed_ctor.vb_ok
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x21, #48    // lea rdi, [r12 + PF_ARGS + VAL_SIZE * 2]
    call val_to_int
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi vm_exec_typed_ctor.vb_ok
    cmp w23, #1
    b.eq vm_exec_typed_ctor.vb_sh4
    cmp w23, #3
    b.eq vm_exec_typed_ctor.vb_sh4
    cmp w23, #2
    b.ne vm_exec_typed_ctor.vb_lchk
    lsl x8, x8, #3
    b vm_exec_typed_ctor.vb_lchk
vm_exec_typed_ctor.vb_sh4:
    lsl x8, x8, #2
vm_exec_typed_ctor.vb_lchk:
    cmp x8, x5
    csel x5, x8, x5, lo
vm_exec_typed_ctor.vb_ok:
    mov w14, #10    // mov dword [r13 + VAL_TYPE], JVT_BYTES
    str w14, [x22]
    str w23, [x22, #4]    // mov [r13 + VAL_EXTRA], r14d
    add x8, x4, x9
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x5, [x22, #16]    // mov [r13 + VAL_LEN], r9
    b vm_exec_typed_ctor.done

vm_exec_typed_ctor.chk_arr:
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne vm_exec_typed_ctor.from_len
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs vm_exec_typed_ctor.done
    lsl x8, x8, #5
    add x16, x19, x8    // mov r15d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]  ; elem count
    add x16, x16, #3686400
    ldr w24, [x16, #3328]
    mov x4, x24
    cmp w23, #1
    b.eq vm_exec_typed_ctor.fa_sh4
    cmp w23, #3
    b.eq vm_exec_typed_ctor.fa_sh4
    cmp w23, #2
    b.ne vm_exec_typed_ctor.fa_alloc
    lsl x4, x4, #3
    b vm_exec_typed_ctor.fa_alloc
vm_exec_typed_ctor.fa_sh4:
    lsl x4, x4, #2
vm_exec_typed_ctor.fa_alloc:
    mov x1, x4
    cbnz x1, vm_exec_typed_ctor.fa_szok
    mov w1, #8
vm_exec_typed_ctor.fa_szok:
    str x4, [x28, #-8]!
    mov x0, x19
    call vm_arena_alloc
    ldr x4, [x28], #8
    cbz x8, vm_exec_typed_ctor.done
    mov x5, x8    // dst ptr
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r10, [rbx + VM_ARRS_OFF + rax + HARR_DATA]
    add x16, x16, #3686400
    ldr x9, [x16, #3336]
    mov w10, #0
vm_exec_typed_ctor.fa_cp:
    cmp w10, w24
    b.hs vm_exec_typed_ctor.fa_ret
    mov x13, #24    // imul rcx, r11, VAL_SIZE
    mul x3, x10, x13
    add x0, x9, x3
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    cmp w23, #2
    b.eq vm_exec_typed_ctor.fa_f64
    cmp w23, #3
    b.eq vm_exec_typed_ctor.fa_f32
    call val_to_int
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cmp w23, #1
    b.eq vm_exec_typed_ctor.fa_i32
    strb w8, [x5, x10]
    b vm_exec_typed_ctor.fa_n
vm_exec_typed_ctor.fa_i32:
    str w8, [x5, x10, lsl #2]
    b vm_exec_typed_ctor.fa_n
vm_exec_typed_ctor.fa_f32:
    call val_to_f64
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    fcvt s0, d0
    str s0, [x5, x10, lsl #2]
    b vm_exec_typed_ctor.fa_n
vm_exec_typed_ctor.fa_f64:
    call val_to_f64
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    str d0, [x5, x10, lsl #3]
vm_exec_typed_ctor.fa_n:
    add w10, w10, #1
    b vm_exec_typed_ctor.fa_cp
vm_exec_typed_ctor.fa_ret:
    mov w14, #10    // mov dword [r13 + VAL_TYPE], JVT_BYTES
    str w14, [x22]
    str w23, [x22, #4]    // mov [r13 + VAL_EXTRA], r14d
    str x5, [x22, #8]    // mov [r13 + VAL_DATA], r9
    str x4, [x22, #16]    // mov [r13 + VAL_LEN], r8
    b vm_exec_typed_ctor.done

vm_exec_typed_ctor.from_len:
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp x8, #1
    b.lt vm_exec_typed_ctor.done
    cmp w23, #1
    b.eq vm_exec_typed_ctor.fl_sh4
    cmp w23, #3
    b.eq vm_exec_typed_ctor.fl_sh4
    cmp w23, #2
    b.ne vm_exec_typed_ctor.fl_cap
    lsl x8, x8, #3
    b vm_exec_typed_ctor.fl_cap
vm_exec_typed_ctor.fl_sh4:
    lsl x8, x8, #2
vm_exec_typed_ctor.fl_cap:
    mov x13, #0x1000000
    cmp x8, x13
    b.hi vm_exec_typed_ctor.done
    mov x24, x8    // byteLength
    cmp x24, #16384
    b.hi vm_exec_typed_ctor.fl_mm
    mov x0, x19
    mov x1, x24
    call vm_arena_alloc
    cbz x8, vm_exec_typed_ctor.done
    str x8, [x28, #-8]!
    mov x0, x8
    mov x1, x24
    call mem_zero
    ldr x8, [x28], #8
    b vm_exec_typed_ctor.fl_ret
vm_exec_typed_ctor.fl_mm:
    mov x0, x19
    mov x1, x24
    call vm_mmap_alloc
    cbz x8, vm_exec_typed_ctor.done
vm_exec_typed_ctor.fl_ret:
    mov w14, #10    // mov dword [r13 + VAL_TYPE], JVT_BYTES
    str w14, [x22]
    str w23, [x22, #4]    // mov [r13 + VAL_EXTRA], r14d
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x24, [x22, #16]    // mov [r13 + VAL_LEN], r15

vm_exec_typed_ctor.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// RegExp Integration (wired directly to src/js/regex.asm)
// ============================================================================

// vm_regexp_new(rdi=vm, rsi=pat_ptr, rdx=pat_len, ecx=flags_mask, r8=out_val)
vm_regexp_new:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, w3
    mov x24, x4

    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_arena_strdup
    str x8, [x28, #24]    // dup pat ptr

    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_regexp_new.done
    str w8, [x28, #32]    // obj_id
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_REGEXP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x400
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r14
    add x16, x16, #4288512
    str x23, [x16, #8]

// Set .source = pat
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    ldr x8, [x28, #24]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x22, [x28, #16]    // mov [rsp + VAL_LEN], r13
    mov x0, x19
    ldr w1, [x28, #32]
    adrp x2, s_source
    add x2, x2, :lo12:s_source
    mov w3, #6
    mov x4, x28
    call vm_hobj_set

// Build flags string ("", "i", "g", "gi")
    mov w3, #0
    tst w23, #0x2
    b.eq vm_regexp_new.rf_i
    mov w14, #103
    add x16, x28, x3
    strb w14, [x16, #40]
    add w3, w3, #1
vm_regexp_new.rf_i:
    tst w23, #0x1
    b.eq vm_regexp_new.rf_set
    mov w14, #105
    add x16, x28, x3
    strb w14, [x16, #40]
    add w3, w3, #1
vm_regexp_new.rf_set:
    add x16, x28, x3
    strb wzr, [x16, #40]
    str x3, [x28, #-8]!
    mov x0, x19
    add x1, x28, #48
    mov x2, x3
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x3, [x28, #16]    // mov [rsp + VAL_LEN], rcx
    mov x0, x19
    ldr w1, [x28, #32]
    adrp x2, s_flags
    add x2, x2, :lo12:s_flags
    mov w3, #5
    mov x4, x28
    call vm_hobj_set

    mov w14, #8    // mov dword [r15 + VAL_TYPE], JVT_HOBJ
    str w14, [x24]
    ldr w8, [x28, #32]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str xzr, [x24, #16]    // mov qword [r15 + VAL_LEN], 0

vm_regexp_new.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_exec_regexp_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_regexp_method:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #48    // [rsp..23]=src_val, [rsp+24]=sp, [rsp+32]=sl
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3

    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_test
    add x2, x2, :lo12:s_test
    mov w3, #4
    call str_eq
    cbnz w8, vm_exec_regexp_method.re_do_test
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_exec
    add x2, x2, :lo12:s_exec
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_regexp_method.done
// RegExp.prototype.exec(str) -> match array or null!
    mov x0, x22
    call val_set_js_null
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_source
    add x2, x2, :lo12:s_source
    mov w3, #6
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_exec_regexp_method.done
    adrp x8, s_kw_undefined
    add x8, x8, :lo12:s_kw_undefined
    str x8, [x28, #24]
    mov x14, #9
    str x14, [x28, #32]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_regexp_method.re_exec_go
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #24
    add x3, x28, #32
    call val_to_str
vm_exec_regexp_method.re_exec_go:
    sub x28, x28, #32    // [rsp]=st_out, [rsp+4]=en_out
    ldr x0, [x28, #40]    // mov rdi, [rsp + 32 + VAL_DATA]
    ldr w1, [x28, #48]    // mov esi, [rsp + 32 + VAL_LEN]
    ldr x2, [x23, #8]    // mov rdx, [r14 + HOBJ_EXTRA]
    ldr x3, [x28, #56]
    ldr w4, [x28, #64]
    mov w5, #0
    str x20, [x28, #-8]!
    add x8, x28, #12    // &en_out
    str x8, [x28, #-8]!
    add x8, x28, #16    // &st_out
    str x8, [x28, #-8]!
    call regex_find
    add x28, x28, #16
    ldr x20, [x28], #8
    cbz w8, vm_exec_regexp_method.re_exec_nomatch
    ldr w4, [x28]    // st
    ldr w5, [x28, #4]    // en
    sub w5, w5, w4    // match_len
    mov x0, x19
    mov w1, #4
    stp x5, x4, [x28, #-16]!
    call vm_harr_new
    ldp x5, x4, [x28], #16
    cmp w8, #0
    b.mi vm_exec_regexp_method.re_exec_nomatch
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    mov x0, x19
    ldr x1, [x28, #56]
    add x1, x1, x4
    mov x2, x5
    stp x8, x5, [x28, #-16]!
    call vm_arena_strdup
    ldr x3, [x28], #8    // arr_id
    ldr x5, [x28], #8    // match_len
    mov w14, #2    // mov dword [rsp + 8 + VAL_TYPE], JVT_STR
    str w14, [x28, #8]
    str x8, [x28, #16]    // mov [rsp + 8 + VAL_DATA], rax
    str x5, [x28, #24]    // mov [rsp + 8 + VAL_LEN], r9
    mov x0, x19
    mov w1, w3
    add x2, x28, #8
    call vm_harr_push
vm_exec_regexp_method.re_exec_nomatch:
    add x28, x28, #32
    b vm_exec_regexp_method.done
vm_exec_regexp_method.re_do_test:

// Get .source
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_source
    add x2, x2, :lo12:s_source
    mov w3, #6
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_exec_regexp_method.ret_false

    adrp x8, s_empty_str
    add x8, x8, :lo12:s_empty_str
    str x8, [x28, #24]
    str xzr, [x28, #32]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_regexp_method.call_rt
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #24
    add x3, x28, #32
    call val_to_str
vm_exec_regexp_method.call_rt:
    ldr x0, [x28, #8]    // mov rdi, [rsp + VAL_DATA]
    ldr w1, [x28, #16]    // mov esi, [rsp + VAL_LEN]
    ldr x2, [x23, #8]    // mov rdx, [r14 + HOBJ_EXTRA]
    ldr x3, [x28, #24]
    ldr w4, [x28, #32]
    call regex_test
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b vm_exec_regexp_method.done
vm_exec_regexp_method.ret_false:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str xzr, [x22, #8]    // mov qword [r13 + VAL_DATA], 0
vm_exec_regexp_method.done:
    add x28, x28, #48
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_str_match(rdi=vm, rsi=pf, rdx=out_val)
vm_str_match:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=pat_val, [rsp+24..55]=starts[8], [rsp+56..87]=ends[8],
// [rsp+88]=flags, [rsp+96]=st_out, [rsp+100]=en_out, [rsp+104]=arr_id, [rsp+112]=off
    sub x28, x28, #128
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_str_match.done

// Extract pattern & flags from RegExp HOBJ or string
    str xzr, [x28, #88]
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_str_match.pat_str
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_str_match.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_REGEXP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x400
    b.eq vm_str_match.pat_str
    add x16, x19, x3    // mov rdx, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x2, [x16, #8]
    str x2, [x28, #88]
    mov x0, x19
    mov w1, w8
    adrp x2, s_source
    add x2, x2, :lo12:s_source
    mov w3, #6
    mov x4, x28
    call vm_hobj_get
    b vm_str_match.do_match
vm_str_match.pat_str:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #8    // lea rdx, [rsp + VAL_DATA]
    add x3, x28, #16    // lea rcx, [rsp + VAL_LEN]
    call val_to_str

vm_str_match.do_match:
    ldr x14, [x28, #88]    // global flag 'g'?
    tst x14, #0x2
    b.ne vm_str_match.global_match

// Single match with captures
    add x8, x28, #100
    str x8, [x28, #-8]!
    ldr x0, [x28, #16]    // mov rdi, [rsp + 8 + VAL_DATA]
    ldr w1, [x28, #24]    // mov esi, [rsp + 8 + VAL_LEN]
    ldr x2, [x28, #96]
    ldr x3, [x21, #392]    // mov rcx, [r12 + PF_OBJ + VAL_DATA]
    ldr w4, [x21, #400]    // mov r8d, [r12 + PF_OBJ + VAL_LEN]
    add x5, x28, #104
    call regex_find
    add x28, x28, #8
    cbz w8, vm_str_match.done    // returns null on no match!

    add x0, x28, #24
    add x1, x28, #56
    call regex_get_captures
    mov w23, w8    // grp_cnt
    mov x0, x19
    mov w1, w23
    call vm_harr_new
    cmp w8, #0
    b.mi vm_str_match.done
    str w8, [x28, #104]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

    mov w24, #0
vm_str_match.cap_l:
    cmp w24, w23
    b.hs vm_str_match.done
    add x16, x28, x24, lsl #2    // start
    ldr w8, [x16, #24]
    add x16, x28, x24, lsl #2    // end
    ldr w3, [x16, #56]
    sub x28, x28, #32
    mov x0, x28
    call val_set_null
    cmp w8, #0
    b.mi vm_str_match.cap_push
    cmp w3, w8
    b.lo vm_str_match.cap_push
    sub w3, w3, w8
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add x1, x1, x8
    mov w2, w3
    str x3, [x28, #-8]!
    mov x0, x19
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x3, [x28, #16]    // mov [rsp + VAL_LEN], rcx
vm_str_match.cap_push:
    mov x0, x19
    ldr w1, [x28, #136]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    add w24, w24, #1
    b vm_str_match.cap_l

vm_str_match.global_match:
    mov w14, #-1    // arr_id (allocated on first match)
    str w14, [x28, #104]
    str xzr, [x28, #112]    // off = 0
vm_str_match.gm_l:
    ldr x23, [x28, #112]
    ldr x15, [x21, #400]    // cmp r14, [r12 + PF_OBJ + VAL_LEN]
    cmp x23, x15
    b.hi vm_str_match.gm_done
    add x8, x28, #100
    str x8, [x28, #-8]!
    ldr x0, [x28, #16]    // mov rdi, [rsp + 8 + VAL_DATA]
    ldr w1, [x28, #24]    // mov esi, [rsp + 8 + VAL_LEN]
    ldr x2, [x28, #96]
    ldr x3, [x21, #392]    // mov rcx, [r12 + PF_OBJ + VAL_DATA]
    add x3, x3, x23
    ldr x4, [x21, #400]    // mov r8, [r12 + PF_OBJ + VAL_LEN]
    sub x4, x4, x23
    add x5, x28, #104
    call regex_find
    add x28, x28, #8
    cbz w8, vm_str_match.gm_done
    ldr w14, [x28, #104]
    cmp w14, #0
    b.ge vm_str_match.gm_have_arr
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_str_match.done
    str w8, [x28, #104]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
vm_str_match.gm_have_arr:
    ldr w8, [x28, #96]
    ldr w3, [x28, #100]
    mov w2, w3
    sub w2, w2, w8
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add x1, x1, x23
    add x1, x1, x8
    stp x2, x3, [x28, #-16]!
    mov x0, x19
    call vm_arena_strdup
    ldp x2, x3, [x28], #16
    sub x28, x28, #32
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x2, [x28, #16]    // mov [rsp + VAL_LEN], rdx
    mov x0, x19
    ldr w1, [x28, #136]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
// Advance off
    ldr w8, [x28, #96]
    ldr w3, [x28, #100]
    cmp w3, w8
    b.hi vm_str_match.gm_adv
    add w3, w3, #1
vm_str_match.gm_adv:
    ldr x14, [x28, #112]
    add x14, x14, x3
    str x14, [x28, #112]
    b vm_str_match.gm_l
vm_str_match.gm_done:

vm_str_match.done:
    add x28, x28, #128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_str_replace(rdi=vm, rsi=pf, rdx=out_val)
vm_str_replace:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..4095]=out_buf, [rsp+4096..4119]=pat_val, [rsp+4120]=repl_ptr, [rsp+4128]=repl_len, [rsp+4136]=flags
    sub x28, x28, #4096
    sub x28, x28, #64
    mov x19, x0
    mov x21, x1
    mov x22, x2

// Default: return original string
    mov x0, x22
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_str_replace.done

// Get replacement string (unless arg1 is a replacer callback function!)
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.eq vm_str_replace.chk_re_repl
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #4096
    add x2, x2, #24
    add x3, x28, #4096
    add x3, x3, #32
    call val_to_str
vm_str_replace.chk_re_repl:

// Check if arg0 is RegExp HOBJ
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_str_replace.plain_replace
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_str_replace.plain_replace
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_REGEXP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x400
    b.eq vm_str_replace.plain_replace
    add x16, x19, x3    // mov rdx, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x2, [x16, #8]
    str x2, [x28, #4136]
    mov x0, x19
    mov w1, w8
    adrp x2, s_source
    add x2, x2, :lo12:s_source
    mov w3, #6
    add x4, x28, #4096
    call vm_hobj_get

// Call regex_replace(pat, pat_len, flags, str, str_len, repl_ptr, [rsp+8]=repl_len, [rsp+16]=out_buf, [rsp+24]=4096)
    mov x14, #4096
    str x14, [x28, #-8]!
    add x8, x28, #8    // out_buf
    str x8, [x28, #-8]!
    ldr x14, [x28, #4144]    // repl_len
    str x14, [x28, #-8]!
    ldr x0, [x28, #4128]    // mov rdi, [rsp + 24 + 4096 + VAL_DATA]
    ldr w1, [x28, #4136]    // mov esi, [rsp + 24 + 4096 + VAL_LEN]
    ldr x2, [x28, #4160]
    ldr x3, [x21, #392]    // mov rcx, [r12 + PF_OBJ + VAL_DATA]
    ldr w4, [x21, #400]    // mov r8d, [r12 + PF_OBJ + VAL_LEN]
    ldr x5, [x28, #4144]
    call regex_replace
    add x28, x28, #24
    mov x23, x8    // out_len
    mov x0, x19
    mov x1, x28
    mov x2, x23
    call vm_arena_strdup
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x23, [x22, #16]    // mov [r13 + VAL_LEN], r14
    b vm_str_replace.done

vm_str_replace.plain_replace:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #4096    // needle_ptr
    add x3, x28, #4096    // needle_len
    add x3, x3, #8
    call val_to_str
    ldr x0, [x21, #392]    // mov rdi, [r12 + PF_OBJ + VAL_DATA]
    ldr x1, [x21, #400]    // mov rsi, [r12 + PF_OBJ + VAL_LEN]
    ldr x2, [x28, #4096]
    ldr x3, [x28, #4104]
    call str_find_substr
    cmp x8, #0
    b.mi vm_str_replace.done
    mov x23, x8    // match pos
// If arg1 is a replacer callback function, invoke cb(match, offset, orig_str) with this=0!
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_str_replace.pr_have_repl
    sub x28, x28, #128
    mov w14, #2    // mov dword [rsp + 0 + VAL_TYPE], JVT_STR
    str w14, [x28]
    ldr x8, [x28, #4224]
    str x8, [x28, #8]    // mov [rsp + 0 + VAL_DATA], rax
    ldr x8, [x28, #4232]
    str x8, [x28, #16]    // mov [rsp + 0 + VAL_LEN], rax
    mov w14, #1    // mov dword [rsp + 24 + VAL_TYPE], JVT_INT
    str w14, [x28, #24]
    str x23, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r14
    str xzr, [x28, #40]    // mov qword [rsp + 24 + VAL_LEN], 0
    add x0, x28, #48
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov w2, #0
    mov x3, x28
    mov w4, #3
    add x5, x28, #72
    call js_call_val
    mov x0, x19
    add x1, x28, #72
    add x2, x28, #4096
    add x2, x2, #152
    add x3, x28, #4096
    add x3, x3, #160
    call val_to_str
    add x28, x28, #128
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_str_replace.done
vm_str_replace.pr_have_repl:
    mov w24, #0    // out_pos
// Copy prefix [0..r14)
    cmp x23, #4090
    b.hi vm_str_replace.done
    mov x0, x28
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    mov x2, x23
    call mem_copy
    add x24, x24, x23
// Copy repl
    ldr x2, [x28, #4128]
    mov w3, #4090
    sub x3, x3, x24
    cmp x2, x3
    csel x2, x3, x2, hi
    add x0, x28, x24
    ldr x1, [x28, #4120]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x24, x24, x2
// Copy tail [r14 + needle_len .. str_len)
    mov x8, x23
    ldr x15, [x28, #4104]
    add x8, x8, x15
    ldr x2, [x21, #400]    // mov rdx, [r12 + PF_OBJ + VAL_LEN]
    cmp x8, x2
    b.hs vm_str_replace.pr_fin
    sub x2, x2, x8
    mov w3, #4090
    sub x3, x3, x24
    cmp x2, x3
    csel x2, x3, x2, hi
    add x0, x28, x24
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add x1, x1, x8
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x24, x24, x2
vm_str_replace.pr_fin:
    mov x0, x19
    mov x1, x28
    mov x2, x24
    call vm_arena_strdup
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x24, [x22, #16]    // mov [r13 + VAL_LEN], r15

vm_str_replace.done:
    add x28, x28, #4096
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// URL, URLSearchParams & FormData
// ============================================================================

// vm_urlsp_parse_into(rdi=vm, esi=keys_arr, edx=vals_arr, rcx=str_ptr, r8=str_len)
vm_urlsp_parse_into:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48    // [rsp..23]=kv_tmp, [rsp+24]=keys_arr, [rsp+28]=vals_arr
    mov x19, x0
    str w1, [x28, #24]
    str w2, [x28, #28]
    mov x21, x3
    mov x22, x4
    cbz x22, vm_urlsp_parse_into.done
    ldrb w14, [x21]
    cmp w14, #63
    b.ne vm_urlsp_parse_into.loop
    add x21, x21, #1
    sub x22, x22, #1

vm_urlsp_parse_into.loop:
    cbz x22, vm_urlsp_parse_into.done
// Find '&' or end
    mov w23, #0
vm_urlsp_parse_into.find_amp:
    cmp x23, x22
    b.hs vm_urlsp_parse_into.got_pair
    ldrb w14, [x21, x23]
    cmp w14, #38
    b.eq vm_urlsp_parse_into.got_pair
    add x23, x23, #1
    b vm_urlsp_parse_into.find_amp
vm_urlsp_parse_into.got_pair:
    cbz x23, vm_urlsp_parse_into.next_pair
// Find '=' inside [r12 .. r12+r14)
    mov w24, #0
vm_urlsp_parse_into.find_eq:
    cmp x24, x23
    b.hs vm_urlsp_parse_into.no_eq
    ldrb w14, [x21, x24]
    cmp w14, #61
    b.eq vm_urlsp_parse_into.has_eq
    add x24, x24, #1
    b vm_urlsp_parse_into.find_eq
vm_urlsp_parse_into.has_eq:
// key = [r12, r15], val = [r12+r15+1, r14-r15-1]
    mov x0, x19
    mov x1, x21
    mov x2, x24
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x24, [x28, #16]    // mov [rsp + VAL_LEN], r15
    mov x0, x19
    ldr w1, [x28, #24]
    mov x2, x28
    call vm_harr_push

    add x1, x21, x24
    add x1, x1, #1
    mov x2, x23
    sub x2, x2, x24
    sub x2, x2, #1
    str x2, [x28, #-8]!
    mov x0, x19
    call vm_arena_strdup
    ldr x2, [x28], #8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x2, [x28, #16]    // mov [rsp + VAL_LEN], rdx
    mov x0, x19
    ldr w1, [x28, #28]
    mov x2, x28
    call vm_harr_push
    b vm_urlsp_parse_into.next_pair

vm_urlsp_parse_into.no_eq:
    mov x0, x19
    mov x1, x21
    mov x2, x23
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x23, [x28, #16]    // mov [rsp + VAL_LEN], r14
    mov x0, x19
    ldr w1, [x28, #24]
    mov x2, x28
    call vm_harr_push
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_empty_str
    add x8, x8, :lo12:s_empty_str
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    ldr w1, [x28, #28]
    mov x2, x28
    call vm_harr_push

vm_urlsp_parse_into.next_pair:
    add x21, x21, x23
    sub x22, x22, x23
    cbz x22, vm_urlsp_parse_into.done
    add x21, x21, #1    // skip '&'
    sub x22, x22, #1
    b vm_urlsp_parse_into.loop

vm_urlsp_parse_into.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_exec_urlsp_ctor(rdi=vm, rsi=pf, rdx=out_val)
vm_exec_urlsp_ctor:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2

    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_urlsp_ctor.done
    mov w23, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_urlsp_ctor.done
    mov w24, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_urlsp_ctor.done
    str w8, [x28, #16]
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_URLSP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x1000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    add x16, x16, #4288512
    str x8, [x16, #16]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0

    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_urlsp_ctor.done
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x19
    mov w1, w24
    ldr w2, [x28, #16]
    ldr x3, [x28]
    ldr x4, [x28, #8]
    call vm_urlsp_parse_into

vm_exec_urlsp_ctor.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_exec_url_ctor(rdi=vm, rsi=pf, rdx=out_val)
// Parses scheme://hostname[:port]/pathname?search into HOBJ properties + searchParams!
vm_exec_url_ctor:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=val_tmp, [rsp+24]=url_ptr, [rsp+32]=url_len, [rsp+40]=obj_id, [rsp+48]=sp_ptr, [rsp+56]=sp_len
    sub x28, x28, #64
    mov x19, x0
    mov x21, x1
    mov x22, x2

    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_url_ctor.done
    str w8, [x28, #40]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_URL
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x800
    str w14, [x16, #4]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0

    adrp x8, s_empty_str
    add x8, x8, :lo12:s_empty_str
    str x8, [x28, #24]
    str xzr, [x28, #32]
    str x8, [x28, #48]
    str xzr, [x28, #56]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_url_ctor.mk_sp
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #24
    add x3, x28, #32
    call val_to_str

// Set .href
    mov x0, x19
    ldr x1, [x28, #24]
    ldr x2, [x28, #32]
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x3, [x28, #32]
    str x3, [x28, #16]    // mov [rsp + VAL_LEN], rcx
    mov x0, x19
    ldr w1, [x28, #40]
    adrp x2, s_href
    add x2, x2, :lo12:s_href
    mov w3, #4
    mov x4, x28
    call vm_hobj_set

// Parse protocol (up to ':' inclusive)
    ldr x23, [x28, #24]    // cur
    ldr x24, [x28, #32]    // rem
    mov w3, #0
vm_exec_url_ctor.find_col:
    cmp x3, x24
    b.hs vm_exec_url_ctor.no_proto
    ldrb w14, [x23, x3]
    cmp w14, #58
    b.eq vm_exec_url_ctor.got_proto
    add x3, x3, #1
    b vm_exec_url_ctor.find_col
vm_exec_url_ctor.got_proto:
    add x3, x3, #1    // include ':'
    str x3, [x28, #-8]!
    mov x0, x19
    mov x1, x23
    mov x2, x3
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x3, [x28, #16]    // mov [rsp + VAL_LEN], rcx
    str x3, [x28, #-8]!
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_protocol
    add x2, x2, :lo12:s_protocol
    mov w3, #8
    add x4, x28, #8
    call vm_hobj_set
    ldr x3, [x28], #8
    add x23, x23, x3
    sub x24, x24, x3
// Skip '//'
    cmp x24, #2
    b.lo vm_exec_url_ctor.no_proto
    ldrb w14, [x23]
    cmp w14, #47
    b.ne vm_exec_url_ctor.no_proto
    ldrb w14, [x23, #1]
    cmp w14, #47
    b.ne vm_exec_url_ctor.no_proto
    add x23, x23, #2
    sub x24, x24, #2
vm_exec_url_ctor.no_proto:
// Parse hostname (up to ':', '/', '?', '#', or end)
    mov w3, #0
vm_exec_url_ctor.find_host:
    cmp x3, x24
    b.hs vm_exec_url_ctor.got_host
    ldrb w14, [x23, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #58
    b.eq vm_exec_url_ctor.got_host
    and w14, w8, #0xff
    cmp w14, #47
    b.eq vm_exec_url_ctor.got_host
    and w14, w8, #0xff
    cmp w14, #63
    b.eq vm_exec_url_ctor.got_host
    and w14, w8, #0xff
    cmp w14, #35
    b.eq vm_exec_url_ctor.got_host
    add x3, x3, #1
    b vm_exec_url_ctor.find_host
vm_exec_url_ctor.got_host:
    str x3, [x28, #-8]!
    mov x0, x19
    mov x1, x23
    mov x2, x3
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x3, [x28, #16]    // mov [rsp + VAL_LEN], rcx
    str x3, [x28, #-8]!
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_hostname
    add x2, x2, :lo12:s_hostname
    mov w3, #8
    add x4, x28, #8
    call vm_hobj_set
    ldr x3, [x28], #8
    add x23, x23, x3
    sub x24, x24, x3
// Skip optional :port
    cbz x24, vm_exec_url_ctor.set_def_path
    ldrb w14, [x23]
    cmp w14, #58
    b.ne vm_exec_url_ctor.parse_path
vm_exec_url_ctor.skip_port:
    cbz x24, vm_exec_url_ctor.set_def_path
    ldrb w14, [x23]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #47
    b.eq vm_exec_url_ctor.parse_path
    and w14, w8, #0xff
    cmp w14, #63
    b.eq vm_exec_url_ctor.parse_path
    and w14, w8, #0xff
    cmp w14, #35
    b.eq vm_exec_url_ctor.parse_path
    add x23, x23, #1
    sub x24, x24, #1
    b vm_exec_url_ctor.skip_port

vm_exec_url_ctor.parse_path:
    mov w3, #0
vm_exec_url_ctor.find_path:
    cmp x3, x24
    b.hs vm_exec_url_ctor.got_path
    ldrb w14, [x23, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #63
    b.eq vm_exec_url_ctor.got_path
    and w14, w8, #0xff
    cmp w14, #35
    b.eq vm_exec_url_ctor.got_path
    add x3, x3, #1
    b vm_exec_url_ctor.find_path
vm_exec_url_ctor.got_path:
    cbz x3, vm_exec_url_ctor.set_def_path
    str x3, [x28, #-8]!
    mov x0, x19
    mov x1, x23
    mov x2, x3
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x3, [x28, #16]    // mov [rsp + VAL_LEN], rcx
    str x3, [x28, #-8]!
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_pathname
    add x2, x2, :lo12:s_pathname
    mov w3, #8
    add x4, x28, #8
    call vm_hobj_set
    ldr x3, [x28], #8
    add x23, x23, x3
    sub x24, x24, x3
    b vm_exec_url_ctor.parse_search

vm_exec_url_ctor.set_def_path:
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_slash_root
    add x8, x8, :lo12:s_slash_root
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #1    // mov qword [rsp + VAL_LEN], 1
    str x14, [x28, #16]
    mov x0, x19
    ldr w1, [x28, #40]
    adrp x2, s_pathname
    add x2, x2, :lo12:s_pathname
    mov w3, #8
    mov x4, x28
    call vm_hobj_set

vm_exec_url_ctor.parse_search:
    cbz x24, vm_exec_url_ctor.set_empty_search
    ldrb w14, [x23]
    cmp w14, #63
    b.ne vm_exec_url_ctor.set_empty_search
    mov w3, #0
vm_exec_url_ctor.find_q:
    cmp x3, x24
    b.hs vm_exec_url_ctor.got_q
    ldrb w14, [x23, x3]
    cmp w14, #35
    b.eq vm_exec_url_ctor.got_q
    add x3, x3, #1
    b vm_exec_url_ctor.find_q
vm_exec_url_ctor.got_q:
    str x23, [x28, #48]
    str x3, [x28, #56]
    str x3, [x28, #-8]!
    mov x0, x19
    mov x1, x23
    mov x2, x3
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x3, [x28, #16]    // mov [rsp + VAL_LEN], rcx
    mov x0, x19
    ldr w1, [x28, #40]
    adrp x2, s_search
    add x2, x2, :lo12:s_search
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    b vm_exec_url_ctor.mk_sp

vm_exec_url_ctor.set_empty_search:
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_empty_str
    add x8, x8, :lo12:s_empty_str
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    ldr w1, [x28, #40]
    adrp x2, s_search
    add x2, x2, :lo12:s_search
    mov w3, #6
    mov x4, x28
    call vm_hobj_set

vm_exec_url_ctor.mk_sp:
// Create searchParams HOBJ (OBJF_URLSP)
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_url_ctor.done
    mov w23, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_url_ctor.done
    mov w24, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_url_ctor.done
    str x8, [x28, #-8]!
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_URLSP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x1000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    add x16, x16, #4288512
    str x8, [x16, #16]
    ldr x2, [x28], #8
    mov x0, x19
    mov w1, w24
    ldr x3, [x28, #48]
    ldr x4, [x28, #56]
    call vm_urlsp_parse_into

    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    ldr w1, [x28, #40]
    adrp x2, s_searchParams
    add x2, x2, :lo12:s_searchParams
    mov w3, #12
    mov x4, x28
    call vm_hobj_set

vm_exec_url_ctor.done:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_exec_urlsp_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
// Supports: get, set, append, has, delete, toString
vm_exec_urlsp_method:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1088    // [rsp..1023]=str_buf, [rsp+1024..]=kv locals
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr w23, [x3, #8]    // mov r14d, [rcx + HOBJ_EXTRA]  ; keys arr
    ldr w24, [x3, #16]    // mov r15d, [rcx + HOBJ_EXTRA2]  ; vals arr

// .toString()
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    call str_eq
    cbz w8, vm_exec_urlsp_method.usp_append
    mov w4, #0    // out_pos
    mov x8, x23
    lsl x8, x8, #5
    add x5, x19, x8    // lea r9, [rbx + VM_ARRS_OFF + rax]
    add x5, x5, #3686400
    add x5, x5, #3328
    mov x8, x24
    lsl x8, x8, #5
    add x9, x19, x8    // lea r10, [rbx + VM_ARRS_OFF + rax]
    add x9, x9, #3686400
    add x9, x9, #3328
    mov w10, #0
vm_exec_urlsp_method.ts_l:
    ldr w15, [x5]    // cmp r11d, [r9 + HARR_LEN]
    cmp w10, w15
    b.hs vm_exec_urlsp_method.ts_fin
    cbz w10, vm_exec_urlsp_method.ts_k
    cmp x4, #1020
    b.hs vm_exec_urlsp_method.ts_fin
    mov w14, #38
    strb w14, [x28, x4]
    add x4, x4, #1
vm_exec_urlsp_method.ts_k:
    mov x13, #24    // imul rax, r11, VAL_SIZE
    mul x8, x10, x13
    ldr x1, [x5, #8]    // mov rsi, [r9 + HARR_DATA]
    add x16, x1, x8    // mov rdx, [rsi + rax + VAL_LEN]
    ldr x2, [x16, #16]
    add x16, x1, x8    // mov rsi, [rsi + rax + VAL_DATA]
    ldr x1, [x16, #8]
    mov w3, #1018
    sub x3, x3, x4
    cmp x2, x3
    csel x2, x3, x2, hi
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    str x2, [x28, #-8]!
    add x0, x28, x4
    add x0, x0, #40
    call mem_copy
    ldp x2, x10, [x28], #16
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x4, x4, x2
    mov w14, #61
    strb w14, [x28, x4]
    add x4, x4, #1
    mov x13, #24    // imul rax, r11, VAL_SIZE
    mul x8, x10, x13
    ldr x1, [x9, #8]    // mov rsi, [r10 + HARR_DATA]
    add x16, x1, x8    // mov rdx, [rsi + rax + VAL_LEN]
    ldr x2, [x16, #16]
    add x16, x1, x8    // mov rsi, [rsi + rax + VAL_DATA]
    ldr x1, [x16, #8]
    mov w3, #1020
    sub x3, x3, x4
    cmp x2, x3
    csel x2, x3, x2, hi
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    str x2, [x28, #-8]!
    add x0, x28, x4
    add x0, x0, #40
    call mem_copy
    ldp x2, x10, [x28], #16
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x4, x4, x2
    add w10, w10, #1
    b vm_exec_urlsp_method.ts_l
vm_exec_urlsp_method.ts_fin:
    mov x0, x19
    mov x1, x28
    mov x2, x4
    str x4, [x28, #-8]!
    call vm_arena_strdup
    ldr x4, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x4, [x22, #16]    // mov [r13 + VAL_LEN], r8
    b vm_exec_urlsp_method.done

vm_exec_urlsp_method.usp_append:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_append
    add x2, x2, :lo12:s_append
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_urlsp_method.usp_map
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo vm_exec_urlsp_method.done
// Convert both args to string and push
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #1024
    add x3, x28, #1032
    call val_to_str
    mov x0, x19
    ldr x1, [x28, #1024]
    ldr x2, [x28, #1032]
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + 1040 + VAL_TYPE], JVT_STR
    str w14, [x28, #1040]
    str x8, [x28, #1048]    // mov [rsp + 1040 + VAL_DATA], rax
    ldr x8, [x28, #1032]
    str x8, [x28, #1056]    // mov [rsp + 1040 + VAL_LEN], rax
    mov x0, x19
    mov w1, w23
    add x2, x28, #1040
    call vm_harr_push

    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #1024
    add x3, x28, #1032
    call val_to_str
    mov x0, x19
    ldr x1, [x28, #1024]
    ldr x2, [x28, #1032]
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + 1040 + VAL_TYPE], JVT_STR
    str w14, [x28, #1040]
    str x8, [x28, #1048]    // mov [rsp + 1040 + VAL_DATA], rax
    ldr x8, [x28, #1032]
    str x8, [x28, #1056]    // mov [rsp + 1040 + VAL_LEN], rax
    mov x0, x19
    mov w1, w24
    add x2, x28, #1040
    call vm_harr_push
    b vm_exec_urlsp_method.done

vm_exec_urlsp_method.usp_map:
// Delegate .get / .set / .has / .delete directly to vm_exec_map_method!
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    mov x13, #3872    // imul rax, HOBJ_SIZE
    mul x8, x8, x13
    add x3, x19, x8    // lea rcx, [rbx + VM_OBJS_OFF + rax]
    add x3, x3, #4288512
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_exec_map_method

vm_exec_urlsp_method.done:
    add x28, x28, #1088
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_exec_formdata_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
// Reuses URLSearchParams/Map logic: .append, .set, .get, .has, .delete
vm_exec_formdata_method:
    b vm_exec_urlsp_method

// ============================================================================
// MutationObserver & ShadowDOM
// ============================================================================

// vm_exec_mutobs_method(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr)
vm_exec_mutobs_method:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3

    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_observe
    add x2, x2, :lo12:s_observe
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_mutobs_method.mo_disc
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_mutobs_method.done
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne vm_exec_mutobs_method.done
// Claim an observer slot in VM_OBS_OFF
    mov w3, #0
vm_exec_mutobs_method.find_slot:
    cmp w3, #32    // cmp ecx, VM_OBS_CAP
    b.hs vm_exec_mutobs_method.done
    mov x8, x3
    lsl x8, x8, #4
    // cmp dword [rbx + VM_OBS_OFF + rax + OBS_ACTIVE], 0
    add x16, x19, x8
    add x16, x16, #4227072
    ldr w14, [x16, #3328]
    cbz w14, vm_exec_mutobs_method.claim
    add w3, w3, #1
    b vm_exec_mutobs_method.find_slot
vm_exec_mutobs_method.claim:
    mov w14, #1    // mov dword [rbx + VM_OBS_OFF + rax + OBS_ACTIVE], 1
    add x16, x19, x8
    add x16, x16, #4227072
    str w14, [x16, #3328]
    ldr w2, [x21, #8]    // mov edx, [r12 + PF_ARGS + VAL_DATA]
    add x16, x19, x8    // mov [rbx + VM_OBS_OFF + rax + OBS_TARGET], edx
    add x16, x16, #4227072
    str w2, [x16, #3332]
    ldr w2, [x23, #8]    // mov edx, [r14 + HOBJ_EXTRA]
    add x16, x19, x8    // mov [rbx + VM_OBS_OFF + rax + OBS_CB_FN], edx
    add x16, x16, #4227072
    str w2, [x16, #3336]
    ldr w2, [x21, #392]    // mov edx, [r12 + PF_OBJ + VAL_DATA]
    add x16, x19, x8    // mov [rbx + VM_OBS_OFF + rax + OBS_OBJ_ID], edx
    add x16, x16, #4227072
    str w2, [x16, #3340]
    str x3, [x23, #16]    // mov [r14 + HOBJ_EXTRA2], rcx
    b vm_exec_mutobs_method.done

vm_exec_mutobs_method.mo_disc:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_disconnect
    add x2, x2, :lo12:s_disconnect
    mov w3, #10
    call str_eq
    cbz w8, vm_exec_mutobs_method.mo_tr
    ldr w2, [x21, #392]    // mov edx, [r12 + PF_OBJ + VAL_DATA]
    mov w3, #0
vm_exec_mutobs_method.disc_l:
    cmp w3, #32    // cmp ecx, VM_OBS_CAP
    b.hs vm_exec_mutobs_method.done
    mov x8, x3
    lsl x8, x8, #4
    add x16, x19, x8    // cmp [rbx + VM_OBS_OFF + rax + OBS_OBJ_ID], edx
    add x16, x16, #4227072
    ldr w14, [x16, #3340]
    cmp w14, w2
    b.ne vm_exec_mutobs_method.disc_n
    add x16, x19, x8    // mov dword [rbx + VM_OBS_OFF + rax + OBS_ACTIVE], 0
    add x16, x16, #4227072
    str wzr, [x16, #3328]
vm_exec_mutobs_method.disc_n:
    add w3, w3, #1
    b vm_exec_mutobs_method.disc_l

vm_exec_mutobs_method.mo_tr:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_takeRecords
    add x2, x2, :lo12:s_takeRecords
    mov w3, #11
    call str_eq
    cbz w8, vm_exec_mutobs_method.done
    mov x0, x19
    mov w1, #4
    call vm_harr_new
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

vm_exec_mutobs_method.done:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_notify_mutation(rdi=vm, esi=node_idx, rdx=type_str, ecx=type_len)
vm_notify_mutation:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48    // [rsp..23]=rec_val, [rsp+24..47]=arr_val
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov w23, w3

    mov w24, #0
vm_notify_mutation.loop:
    cmp w24, #32    // cmp r15d, VM_OBS_CAP
    b.hs vm_notify_mutation.done
    mov x8, x24
    lsl x8, x8, #4
    // cmp dword [rbx + VM_OBS_OFF + rax + OBS_ACTIVE], 0
    add x16, x19, x8
    add x16, x16, #4227072
    ldr w14, [x16, #3328]
    cbz w14, vm_notify_mutation.next
    add x16, x19, x8    // mov ecx, [rbx + VM_OBS_OFF + rax + OBS_TARGET]
    add x16, x16, #4227072
    ldr w3, [x16, #3332]
    cmp w3, w21
    b.eq vm_notify_mutation.fire
// Also fire if target is immediate parent of mutated node
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x9, w21
    lsl x9, x9, #7
    add x16, x5, x9    // cmp [r9 + r10 + NODE_PARENT], ecx
    ldr w14, [x16, #8]
    cmp w14, w3
    b.ne vm_notify_mutation.next
vm_notify_mutation.fire:
// Build MutationRecord { type: type_str, target: node } inside 1-element array
    str x8, [x28, #-8]!
    mov x0, x19
    call vm_hobj_new
    ldr x2, [x28], #8
    cmp w8, #0
    b.mi vm_notify_mutation.next
    stp x8, x2, [x28, #-16]!
    mov w14, #2    // mov dword [rsp + 16 + VAL_TYPE], JVT_STR
    str w14, [x28, #16]
    str x22, [x28, #24]    // mov [rsp + 16 + VAL_DATA], r13
    str x23, [x28, #32]    // mov [rsp + 16 + VAL_LEN], r14
    mov x0, x19
    mov w1, w8
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    add x4, x28, #16
    call vm_hobj_set
    ldr w8, [x28]
    mov w14, #4    // mov dword [rsp + 16 + VAL_TYPE], JVT_NODE
    str w14, [x28, #16]
    str x21, [x28, #24]    // mov [rsp + 16 + VAL_DATA], r12
    str xzr, [x28, #32]    // mov qword [rsp + 16 + VAL_LEN], 0
    mov x0, x19
    mov w1, w8
    adrp x2, s_target
    add x2, x2, :lo12:s_target
    mov w3, #6
    add x4, x28, #16
    call vm_hobj_set

    mov x0, x19
    mov w1, #4
    call vm_harr_new
    ldr x3, [x28], #8    // rec obj_id
    ldr x2, [x28], #8    // obs offset
    cmp w8, #0
    b.mi vm_notify_mutation.next
    stp x8, x2, [x28, #-16]!
    mov w14, #8    // mov dword [rsp + 16 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #16]
    str x3, [x28, #24]    // mov [rsp + 16 + VAL_DATA], rcx
    str xzr, [x28, #32]    // mov qword [rsp + 16 + VAL_LEN], 0
    mov x0, x19
    mov w1, w8
    add x2, x28, #16
    call vm_harr_push
    ldr x8, [x28], #8    // arr_id
    ldr x2, [x28], #8    // obs offset
    mov w14, #9    // mov dword [rsp + 24 + VAL_TYPE], JVT_ARR
    str w14, [x28, #24]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    str xzr, [x28, #40]    // mov qword [rsp + 24 + VAL_LEN], 0
    add x16, x19, x2    // mov esi, [rbx + VM_OBS_OFF + rdx + OBS_CB_FN]
    add x16, x16, #4227072
    ldr w1, [x16, #3336]
    cmp w1, #0
    b.mi vm_notify_mutation.next
    mov x0, x19
    mov w2, #-1
    add x3, x28, #24
    mov w4, #0
    call vm_enqueue_mt
vm_notify_mutation.next:
    add w24, w24, #1
    b vm_notify_mutation.loop

vm_notify_mutation.done:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_attach_shadow(rdi=vm, esi=host_node_idx, rdx=out_val, rcx=pf)
vm_attach_shadow:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #40    // [rsp..23]=tmp_val, [rsp+24]=p, [rsp+32]=l
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov x23, x3

// Return existing shadowRoot if already attached
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w21
    call dom_get_shadow_root
    cmp w8, #0
    b.pl vm_attach_shadow.ret_sr

// Parse optional { mode: "closed" | "open" }
    mov w2, #0    // mode = 0 ("open")
    cbz x23, vm_attach_shadow.do_attach
    ldr x14, [x23, #448]    // cmp qword [r14 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_attach_shadow.do_attach
    ldr w14, [x23]    // cmp dword [r14 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_attach_shadow.do_attach
    mov x0, x19
    ldr w1, [x23, #8]    // mov esi, [r14 + PF_ARGS + VAL_DATA]
    adrp x2, s_mode
    add x2, x2, :lo12:s_mode
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    mov w2, #0
    cbz w8, vm_attach_shadow.do_attach
    mov x0, x19
    mov x1, x28
    add x2, x28, #24
    add x3, x28, #32
    call val_to_str
    ldr x0, [x28, #24]
    ldr x1, [x28, #32]
    adrp x2, s_closed
    add x2, x2, :lo12:s_closed
    mov w3, #6
    call str_eq
    mov w2, w8    // 1 if "closed", 0 otherwise

vm_attach_shadow.do_attach:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w21
    call dom_attach_shadow
    cmp w8, #0
    b.mi vm_attach_shadow.done
vm_attach_shadow.ret_sr:
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
vm_attach_shadow.done:
    add x28, x28, #40
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// vm_get_shadow_root(rdi=vm, esi=host_node_idx) -> eax = shadow_node_idx or -1 (null if closed)
vm_get_shadow_root:
    ldr x4, [x0]    // mov r8, [rdi + VM_DOC]
    mov x0, x4
    str x4, [x28, #-8]!
    call dom_get_shadow_root
    ldr x4, [x28], #8
    cmp w8, #0
    b.mi vm_get_shadow_root.miss
// Per Shadow DOM v1 spec, element.shadowRoot returns null for closed shadow roots (flag 0x100)
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x3, w8
    lsl x3, x3, #7
    add x16, x5, x3    // test dword [r9 + rcx + NODE_FLAGS], 0x100
    ldr w14, [x16, #36]
    tst w14, #0x100
    b.ne vm_get_shadow_root.miss
    return
vm_get_shadow_root.miss:
    mov w8, #-1
    return

// ============================================================================
// SPA Array & Object Helpers: .map/.filter/.forEach, Object.*, Array.isArray
// ============================================================================

// vm_arr_hof(rdi=vm, rsi=pf, rdx=out_val, ecx=mode: 0=map, 1=filter, 2=forEach)
vm_arr_hof:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..71]=cb_args[3], [rsp+72..95]=cb_ret, [rsp+96]=res_arr_id, [rsp+100]=mode,
// [rsp+104]=src_id, [rsp+108]=src_kind (0=ARR, 1=HOBJ), [rsp+112]=alen, [rsp+120..143]=idx_buf
    sub x28, x28, #160
    mov x19, x0
    mov x21, x1
    mov x22, x2
    str w3, [x28, #100]

// Null/undefined receiver -> throw TypeError per ES spec!
    // cmp dword [r12 + PF_OBJ + VAL_TYPE], JVT_NULL
    ldr w14, [x21, #384]
    cbnz w14, vm_arr_hof.not_null_recv
    mov x0, x19
    mov w1, #43    // mov esi, OBJ_TYPEERROR_CTOR
    adrp x2, s_err_null_obj_vm
    add x2, x2, :lo12:s_err_null_obj_vm
    mov w3, #42
    call es_throw_err
    b vm_arr_hof.done
vm_arr_hof.not_null_recv:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_arr_hof.done
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_arr_hof.done
    ldr w23, [x21, #8]    // mov r14d, [r12 + PF_ARGS + VAL_DATA]  ; cb fn_idx

// Determine source kind: JVT_ARR vs array-like JVT_HOBJ / Math / JSON
    ldr w8, [x21, #384]    // mov eax, [r12 + PF_OBJ + VAL_TYPE]
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq vm_arr_hof.src_arr
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq vm_arr_hof.src_hobj
    cmp w8, #6    // cmp eax, JVT_OBJ
    b.ne vm_arr_hof.done
    ldr x8, [x21, #392]    // mov rax, [r12 + PF_OBJ + VAL_DATA]
    cmp x8, #5    // cmp rax, OBJ_MATH
    b.eq vm_arr_hof.src_math
    cmp x8, #6    // cmp rax, OBJ_JSON
    b.eq vm_arr_hof.src_json
    b vm_arr_hof.done
vm_arr_hof.src_math:
    adrp x16, g_math_hobj
    ldr w8, [x16, :lo12:g_math_hobj]
    b vm_arr_hof.src_hobj_id
vm_arr_hof.src_json:
    adrp x16, g_json_hobj
    ldr w8, [x16, :lo12:g_json_hobj]
    b vm_arr_hof.src_hobj_id
vm_arr_hof.src_hobj:
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
vm_arr_hof.src_hobj_id:
    str w8, [x28, #104]
    mov w14, #1
    str w14, [x28, #108]
    mov x0, x19
    mov w1, w8
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    add x4, x28, #72
    call vm_hobj_get
    mov w8, #0
// Read length from [rsp + 72]
    add x0, x28, #72
    call val_to_int
    cmp x8, #0
    b.pl vm_arr_hof.len_pos
    mov w8, #0
vm_arr_hof.len_pos:
    str w8, [x28, #112]
    b vm_arr_hof.alloc_res
vm_arr_hof.src_arr:
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    str w8, [x28, #104]
    str wzr, [x28, #108]
    lsl x8, x8, #5
    add x16, x19, x8    // mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w8, [x16, #3328]
    str w8, [x28, #112]

vm_arr_hof.alloc_res:
    mov w14, #-1
    str w14, [x28, #96]
    ldr w14, [x28, #100]
    cmp w14, #2
    b.eq vm_arr_hof.loop_init
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_arr_hof.done
    str w8, [x28, #96]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

vm_arr_hof.loop_init:
    mov w24, #0
vm_arr_hof.loop:
    ldr w15, [x28, #112]
    cmp w24, w15
    b.hs vm_arr_hof.done
    ldr w14, [x28, #108]
    cbnz w14, vm_arr_hof.get_hobj_elem
    ldr w8, [x28, #104]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs vm_arr_hof.done
    mov x0, x19
    mov w1, w8
    mov w2, w24
    mov x3, x28
    call vm_harr_get
    b vm_arr_hof.prep_cb
vm_arr_hof.get_hobj_elem:
    mov x0, x24
    add x1, x28, #120
    call i64_to_dec
    mov x0, x19
    ldr w1, [x28, #104]
    add x2, x28, #120
    mov x3, x8
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_arr_hof.next    // skip missing properties in array-likes!
vm_arr_hof.prep_cb:
// cb_args[1] = i, cb_args[2] = PF_OBJ
    mov w14, #1    // mov dword [rsp + VAL_SIZE + VAL_TYPE], JVT_INT
    str w14, [x28, #24]
    str x24, [x28, #32]    // mov [rsp + VAL_SIZE + VAL_DATA], r15
    str xzr, [x28, #40]    // mov qword [rsp + VAL_SIZE + VAL_LEN], 0
    add x0, x28, #48    // lea rdi, [rsp + VAL_SIZE*2]
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy

    mov x0, x19
    mov w1, w23
    mov x2, x28
    mov w3, #3
    add x4, x28, #72
    call js_call_fn
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, vm_arr_hof.done

    ldr w8, [x28, #100]
    cbz w8, vm_arr_hof.do_map
    cmp w8, #1
    b.ne vm_arr_hof.next
// filter: push original elem if truthy
    add x0, x28, #72
    call val_is_truthy
    cbz w8, vm_arr_hof.next
    mov x0, x19
    ldr w1, [x28, #96]
    mov x2, x28
    call vm_harr_push
    b vm_arr_hof.next
vm_arr_hof.do_map:
    mov x0, x19
    ldr w1, [x28, #96]
    add x2, x28, #72
    call vm_harr_push
vm_arr_hof.next:
    add w24, w24, #1
    b vm_arr_hof.loop

vm_arr_hof.done:
    add x28, x28, #160
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// vm_exec_object_ns(rdi=vm, rsi=pf, rdx=out_val)
// Supports Object.keys(obj), Object.assign(dst, src), Object.create(proto)
vm_exec_object_ns:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2

// Object.keys(obj)
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_keys
    add x2, x2, :lo12:s_keys
    mov w3, #4
    call str_eq
    cbz w8, vm_exec_object_ns.obj_assign
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_object_ns.ok_throw_null
    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbz w14, vm_exec_object_ns.ok_throw_null
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi vm_exec_object_ns.done
    mov w23, w8
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_object_ns.done
    b vm_exec_object_ns.ok_hobj_go
vm_exec_object_ns.ok_throw_null:
    mov x0, x19
    mov w1, #43    // mov esi, OBJ_TYPEERROR_CTOR
    adrp x2, s_err_null_obj_vm
    add x2, x2, :lo12:s_err_null_obj_vm
    mov w3, #42
    call es_throw_err
    b vm_exec_object_ns.done
vm_exec_object_ns.ok_hobj_go:
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_exec_object_ns.done
    mov x13, #3872    // imul rax, HOBJ_SIZE
    mul x8, x8, x13
    add x24, x19, x8    // lea r15, [rbx + VM_OBJS_OFF + rax]
    add x24, x24, #4288512
    mov w3, #0
vm_exec_object_ns.ok_l:
    ldr w15, [x24]    // cmp ecx, [r15 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs vm_exec_object_ns.done
    mov x13, #40    // imul rax, rcx, PROP_SIZE
    mul x8, x3, x13
// Skip internal __* keys
    add x16, x24, x8    // mov r8, [r15 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x4, [x16, #24]
    add x16, x24, x8    // mov r9, [r15 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x5, [x16, #32]
    cmp x5, #2
    b.lo vm_exec_object_ns.ok_push
    ldrh w14, [x4]
    mov w13, #24415
    cmp w14, w13
    b.eq vm_exec_object_ns.ok_n
vm_exec_object_ns.ok_push:
    str x3, [x28, #-8]!
    mov w14, #2    // mov dword [rsp + 8 + VAL_TYPE], JVT_STR
    str w14, [x28, #8]
    str x4, [x28, #16]    // mov [rsp + 8 + VAL_DATA], r8
    str x5, [x28, #24]    // mov [rsp + 8 + VAL_LEN], r9
    mov x0, x19
    mov w1, w23
    add x2, x28, #8
    call vm_harr_push
    ldr x3, [x28], #8
vm_exec_object_ns.ok_n:
    add w3, w3, #1
    b vm_exec_object_ns.ok_l

vm_exec_object_ns.obj_assign:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_assign
    add x2, x2, :lo12:s_assign
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_object_ns.obj_create
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_object_ns.ok_throw_null
    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbz w14, vm_exec_object_ns.ok_throw_null
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq vm_exec_object_ns.oa_have_dst
// Box primitive target into HOBJ (ES Object.assign ToObject(target)!)
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_object_ns.done
    mov w23, w8
    mov x0, x19
    mov w1, w23
    adrp x2, s_prim_key_vm
    add x2, x2, :lo12:s_prim_key_vm
    mov w3, #8
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr w8, [x19, #376]    // mov eax, [rbx + VM_PROTO_OBJ]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b vm_exec_object_ns.oa_start_srcs
vm_exec_object_ns.oa_have_dst:
    ldr w23, [x21, #8]    // mov r14d, [r12 + PF_ARGS + VAL_DATA]
vm_exec_object_ns.oa_start_srcs:
    mov w24, #1
vm_exec_object_ns.oa_arg:
    ldr x15, [x21, #448]    // cmp r15, [r12 + PF_ARGC]
    cmp x24, x15
    b.hs vm_exec_object_ns.done
    mov x13, #24    // imul rax, r15, VAL_SIZE
    mul x8, x24, x13
    ldr w14, [x21, x8]    // cmp dword [r12 + PF_ARGS + rax + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.eq vm_exec_object_ns.oa_str_src
    ldr w14, [x21, x8]    // cmp dword [r12 + PF_ARGS + rax + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_object_ns.oa_na
    add x16, x21, x8    // mov eax, [r12 + PF_ARGS + rax + VAL_DATA]
    ldr w8, [x16, #8]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_exec_object_ns.oa_na
    mov x13, #3872    // imul rax, HOBJ_SIZE
    mul x8, x8, x13
    add x4, x19, x8    // lea r8, [rbx + VM_OBJS_OFF + rax]
    add x4, x4, #4288512
    mov w3, #0
vm_exec_object_ns.oa_p:
    ldr w15, [x4]    // cmp ecx, [r8 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs vm_exec_object_ns.oa_na
    mov x13, #40    // imul rdx, rcx, PROP_SIZE
    mul x2, x3, x13
    stp x4, x3, [x28, #-16]!
    mov x0, x19
    mov w1, w23
    mov x5, x2
    add x16, x4, x5    // mov rdx, [r8 + HOBJ_PROPS + r9 + PROP_KEY_PTR]
    ldr x2, [x16, #24]
    add x16, x4, x5    // mov rcx, [r8 + HOBJ_PROPS + r9 + PROP_KEY_LEN]
    ldr x3, [x16, #32]
    add x4, x4, x5    // lea r8, [r8 + HOBJ_PROPS + r9 + PROP_VAL]
    add x4, x4, #40
    call vm_hobj_set
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b vm_exec_object_ns.oa_p
vm_exec_object_ns.oa_str_src:
// Copy own enumerable indices "0".."len-1" from string source!
    add x16, x21, x8    // mov r8, [r12 + PF_ARGS + rax + VAL_DATA]
    ldr x4, [x16, #8]
    add x16, x21, x8    // mov r9, [r12 + PF_ARGS + rax + VAL_LEN]
    ldr x5, [x16, #16]
    mov w3, #0
vm_exec_object_ns.oa_sl:
    cmp x3, x5
    b.hs vm_exec_object_ns.oa_na
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    sub x28, x28, #48
    mov x0, x3
    add x1, x28, #24
    call i64_to_dec
    str x8, [x28, #-8]!
    mov x0, x19
    ldr x1, [x28, #64]    // r8
    ldr x15, [x28, #72]    // rcx
    add x1, x1, x15
    mov w2, #1
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + 8 + VAL_TYPE], JVT_STR
    str w14, [x28, #8]
    str x8, [x28, #16]    // mov [rsp + 8 + VAL_DATA], rax
    mov x14, #1    // mov qword [rsp + 8 + VAL_LEN], 1
    str x14, [x28, #24]
    ldr x3, [x28], #8    // key_len
    mov x0, x19
    mov w1, w23
    add x2, x28, #24
    mov x4, x28
    call vm_hobj_set
    add x28, x28, #48
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    add x3, x3, #1
    b vm_exec_object_ns.oa_sl
vm_exec_object_ns.oa_na:
    add w24, w24, #1
    b vm_exec_object_ns.oa_arg

vm_exec_object_ns.obj_create:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_create
    add x2, x2, :lo12:s_create
    mov w3, #6
    call str_eq
    cbz w8, vm_exec_object_ns.done
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi vm_exec_object_ns.done
    mov w23, w8
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_object_ns.done
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne vm_exec_object_ns.done
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set

vm_exec_object_ns.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// vm_exec_array_ns(rdi=vm, rsi=pf, rdx=out_val)
// Supports Array.isArray(v)
vm_exec_array_ns:
    stp x22, x21, [x28, #-16]!
    mov x21, x1
    mov x22, x2
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_isArray
    add x2, x2, :lo12:s_isArray
    mov w3, #7
    call str_eq
    cbz w8, vm_exec_array_ns.done
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo vm_exec_array_ns.ret_b
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    cset w12, eq
    bfi x8, x12, #0, #8
vm_exec_array_ns.ret_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
vm_exec_array_ns.done:
    ldp x22, x21, [x28], #16
    return

// vm_to_primitive_in_place(rdi=vm, rsi=val_ptr)
// Converts JVT_HOBJ in-place via __prim__ / valueOf() / toString() (Date prefers toString!).
vm_to_primitive_in_place:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #72    // [rsp..23]=fn, [rsp+24..47]=res
    mov x19, x0
    mov x21, x1
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs vm_to_primitive_in_place.ret
// 1. Unwrap boxed __prim__
    mov x0, x19
    mov w1, w8
    adrp x2, s_prim_key_vm
    add x2, x2, :lo12:s_prim_key_vm
    mov w3, #8
    add x4, x28, #24
    call vm_hobj_get_raw
    cbz w8, vm_to_primitive_in_place.chk_date
    mov x0, x21
    add x1, x28, #24
    call val_copy
    b vm_to_primitive_in_place.ret
vm_to_primitive_in_place.chk_date:
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], 0x80000000  ; OBJF_DATE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x80000000
    b.ne vm_to_primitive_in_place.try_ts
// 2. Try .valueOf()
    mov x0, x19
    mov w1, w8
    adrp x2, s_valueOf_vm
    add x2, x2, :lo12:s_valueOf_vm
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_to_primitive_in_place.try_ts
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_to_primitive_in_place.try_ts
    mov x0, x19
    mov x1, x28
    mov x2, x21
    mov w3, #0
    mov w4, #0
    add x5, x28, #24
    call js_call_val
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq vm_to_primitive_in_place.try_ts
    mov x0, x21
    add x1, x28, #24
    call val_copy
    b vm_to_primitive_in_place.ret
vm_to_primitive_in_place.try_ts:
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    cbz w8, vm_to_primitive_in_place.try_date_str
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne vm_to_primitive_in_place.try_date_str
    mov x0, x19
    mov x1, x28
    mov x2, x21
    mov w3, #0
    mov w4, #0
    add x5, x28, #24
    call js_call_val
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq vm_to_primitive_in_place.tp_throw
    mov x0, x21
    add x1, x28, #24
    call val_copy
    b vm_to_primitive_in_place.ret
vm_to_primitive_in_place.tp_throw:
    mov x0, x19
    mov w1, #43    // mov esi, OBJ_TYPEERROR_CTOR
    adrp x2, s_err_null_obj_vm
    add x2, x2, :lo12:s_err_null_obj_vm
    mov w3, #42
    call es_throw_err
    b vm_to_primitive_in_place.ret
vm_to_primitive_in_place.try_date_str:
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], 0x80000000
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x80000000
    b.eq vm_to_primitive_in_place.ret
// Date default ToPrimitive string matches Date.prototype.toString() ("2026-01-01T00:00:00.000Z")
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    adrp x8, s_date_iso_vm
    add x8, x8, :lo12:s_date_iso_vm
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    mov x14, #24    // mov qword [r12 + VAL_LEN], 24
    str x14, [x21, #16]
vm_to_primitive_in_place.ret:
    add x28, x28, #72
    ldp x21, x19, [x28], #16
    return
