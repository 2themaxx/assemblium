// Translated from src/js/es_std.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/js/es_std.asm - ES2022+ Standard Library, Full DOM/Events API, & Phase 6 JS Bindings
// 100% Pure x86-64 NASM Assembly - Zero C, zero libc, zero external libraries.
//
// Implements:
//   - Symbol (Symbol(), Symbol.for, Symbol.keyFor, Symbol.iterator, Symbol.toStringTag)
//   - Proxy & Reflect (get, set, has, deleteProperty, apply, construct, ownKeys)
//   - WeakMap & WeakSet (.get, .set, .has, .delete)
//   - BigInt (BigInt(n), toString, arithmetic helpers)
//   - Object.* (create, assign, keys, values, entries, fromEntries, freeze, isFrozen,
//               seal, is, defineProperty, getOwnPropertyDescriptor, getOwnPropertyNames,
//               getPrototypeOf, setPrototypeOf, hasOwn) + Object.prototype.*
//   - Function.prototype.call, .apply, .bind (for both JVT_FN and JVT_NATIVE_FN!)
//   - Full Array.prototype.* (shift, unshift, splice, concat, indexOf, lastIndexOf,
//     includes, find, findIndex, some, every, reduce, reduceRight, sort, reverse,
//     flat, fill, at, toString) + Array.from, Array.of, Array(n)
//   - Full String.prototype.* (substring, substr, lastIndexOf, includes, startsWith,
//     endsWith, trimStart, trimEnd, replaceAll, search, repeat, padStart, padEnd,
//     concat, at, toString) + String.fromCharCode, String.fromCodePoint, String(x)
//   - Number.*, Number.prototype.toString(radix 2..36), toFixed, isNaN, isFinite, Boolean
//   - Error / TypeError / RangeError / SyntaxError / ReferenceError subclasses
//   - Promise.all, Promise.race, Promise.allSettled, queueMicrotask, MessageChannel
//   - AbortController, Headers, Response, XMLHttpRequest, Date, performance.now()
//   - history.pushState/replaceState, location, sessionStorage, setInterval/clearInterval
//   - Full DOM APIs (createTextNode, createComment, createDocumentFragment, insertBefore,
//     replaceChild, cloneNode, remove, contains, nodeType/nodeName/tagName/parentNode/
//     childNodes/children/firstChild/lastChild/nextSibling/previousSibling/nodeValue/data,
//     setAttributeNS/removeAttribute/hasAttribute/dataset/style/outerHTML/getBoundingClientRect,
//     matches/closest) + real bubbling/capturing Event & CustomEvent
//   - Phase 6 Bindings: RTCPeerConnection/RTCDataChannel (webrtc_*),
//     navigator.serviceWorker/caches (sw_*), indexedDB (storage_idb_*)

// VM exports from src/js/vm.asm

// Phase 6 Subsystem Externs (sw.asm, storage.asm, webrtc.asm)

// Phase 8 (v0.8.0) Subsystem Externs (webgpu.asm, extensions.asm, mp4.asm)

// ============================================================================
// Shared VM Constants (must stay synchronized with src/js/vm.asm)
// ============================================================================

// Extra internal DOM node types (beyond abi.inc NODE_ELEMENT=1, NODE_TEXT=2, NODE_DOCUMENT=3)

// Built-in OBJ_* IDs

// First-class native function IDs (JVT_NATIVE_FN)
// v0.10.0 Web Platform Native Functions (80..93)

// Custom Elements registry entry (48 bytes, max 64)

// WebGPU recorded command slot (32 bytes, 16 slots in .bss)

// Well-known Symbol IDs (1..4 reserved at VM init)

// JsVal (24 bytes)

// PF_FRAME (must match src/js/vm.asm)

// Heap Object Flags & Layout (must match src/js/vm.asm)

// JsFunc layout (must match src/js/vm.asm)

// JsTimer layout (32 bytes, max 64)

// Generalized DOM Event Listener layout (32 bytes, max 512)

// Symbol Table entry (24 bytes, max 256)

// JsVm Offsets (must match src/js/vm.asm!)

// sessionStorage entry (320 bytes, 64 entries in .bss)

.section .rodata, "a", %progbits
.balign 8

.balign 8
es_f64_1000:
    .xword 0x408f400000000000    // 1000.0
es_f64_nan:
    .xword 0x7ff8000000000000    // NaN
es_f64_inf:
    .xword 0x7ff0000000000000    // +Infinity
es_f64_e:
    .xword 0x4005bf0a8b145769    // Math.E
es_f64_ln2:
    .xword 0x3fe62e42fefa39ef    // Math.LN2
es_f64_sqrt2:
    .xword 0x3ff6a09e667f3bcc    // Math.SQRT2
es_f64_max_u32:
    .xword 0x41f0000000000000    // 2^32
es_f64_max_val:
    .xword 0x7fefffffffffffff    // Number.MAX_VALUE
es_f64_min_val:
    .xword 1    // Number.MIN_VALUE
es_f64_neg_inf:
    .xword 0xfff0000000000000    // -Infinity
es_f64_epsilon:
    .xword 0x3cb0000000000000    // Number.EPSILON

// ES spec .length for NFN_ID 0..61
es_nfn_len_tbl:
    .byte 0    // 0
    .byte 1, 0, 0    // 1..3: hasOwnProperty, toString, valueOf
    .byte 2, 1, 0, 0, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1    // 4..19: Array.prototype.*
    .byte 2, 2, 2, 1, 0    // 20..24: String.prototype.slice/split/replace/indexOf/trim
    .byte 1, 2, 1, 0    // 25..28: Function.prototype.call/apply/bind/toString
    .byte 2, 0, 0    // 29..31: Promise.prototype.then, msg, idb
    .byte 2, 1, 2, 2, 3, 1, 0, 0, 1, 1, 2, 2    // 32..43: Object.*/Array.isArray/now/DOMParser
    .byte 0    // 44: Error.prototype.toString
    .byte 1, 2, 1, 1, 0    // 45..49: Map.prototype.get/set/has/delete/clear
    .byte 1, 1, 1, 0    // 50..53: Set.prototype.add/has/delete/clear
    .byte 1, 1    // 54..55: RegExp.prototype.exec/test
    .byte 1, 1    // 56..57: Promise.resolve/reject
    .byte 1, 1    // 58..59: Symbol.for/keyFor
    .byte 2, 3    // 60..61: JSON.parse/stringify

// Global built-in names
s_Symbol:
    .ascii "Symbol"
    .byte 0
s_Proxy:
    .ascii "Proxy"
    .byte 0
s_Reflect:
    .ascii "Reflect"
    .byte 0
s_WeakMap:
    .ascii "WeakMap"
    .byte 0
s_WeakSet:
    .ascii "WeakSet"
    .byte 0
s_BigInt:
    .ascii "BigInt"
    .byte 0
s_Error:
    .ascii "Error"
    .byte 0
s_TypeError:
    .ascii "TypeError"
    .byte 0
s_RangeError:
    .ascii "RangeError"
    .byte 0
s_SyntaxError:
    .ascii "SyntaxError"
    .byte 0
s_ReferenceError:
    .ascii "ReferenceError"
    .byte 0
s_String:
    .ascii "String"
    .byte 0
s_Number:
    .ascii "Number"
    .byte 0
s_Boolean:
    .ascii "Boolean"
    .byte 0
s_Function:
    .ascii "Function"
    .byte 0
s_Date:
    .ascii "Date"
    .byte 0
s_performance:
    .ascii "performance"
    .byte 0
s_MessageChannel:
    .ascii "MessageChannel"
    .byte 0
s_AbortController:
    .ascii "AbortController"
    .byte 0
s_Headers:
    .ascii "Headers"
    .byte 0
s_Response:
    .ascii "Response"
    .byte 0
s_XMLHttpRequest:
    .ascii "XMLHttpRequest"
    .byte 0
s_Event:
    .ascii "Event"
    .byte 0
s_CustomEvent:
    .ascii "CustomEvent"
    .byte 0
s_history:
    .ascii "history"
    .byte 0
s_location:
    .ascii "location"
    .byte 0
s_sessionStorage:
    .ascii "sessionStorage"
    .byte 0
s_navigator:
    .ascii "navigator"
    .byte 0
s_caches:
    .ascii "caches"
    .byte 0
s_indexedDB:
    .ascii "indexedDB"
    .byte 0
s_RTCPeerConn:
    .ascii "RTCPeerConnection"
    .byte 0
s_queueMicrotask:
    .ascii "queueMicrotask"
    .byte 0
s_setInterval:
    .ascii "setInterval"
    .byte 0
s_clearInterval:
    .ascii "clearInterval"
    .byte 0
s_clearTimeout:
    .ascii "clearTimeout"
    .byte 0
s_cancelRAF:
    .ascii "cancelAnimationFrame"
    .byte 0
s_isNaN:
    .ascii "isNaN"
    .byte 0
s_isFinite:
    .ascii "isFinite"
    .byte 0
s_encURIC:
    .ascii "encodeURIComponent"
    .byte 0
s_decURIC:
    .ascii "decodeURIComponent"
    .byte 0
s_encURI:
    .ascii "encodeURI"
    .byte 0
s_decURI:
    .ascii "decodeURI"
    .byte 0
s_self:
    .ascii "self"
    .byte 0
s_globalThis:
    .ascii "globalThis"
    .byte 0
s_DOMParser:
    .ascii "DOMParser"
    .byte 0
s_Node:
    .ascii "Node"
    .byte 0
s_Element:
    .ascii "Element"
    .byte 0
s_HTMLElement:
    .ascii "HTMLElement"
    .byte 0
s_Document:
    .ascii "Document"
    .byte 0
s_DocumentFragment:
    .ascii "DocumentFragment"
    .byte 0
s_ShadowRoot:
    .ascii "ShadowRoot"
    .byte 0
s_URL:
    .ascii "URL"
    .byte 0
s_FormData:
    .ascii "FormData"
    .byte 0
s_overrideMimeType:
    .ascii "overrideMimeType"
    .byte 0
s_next:
    .ascii "next"
    .byte 0
s_done:
    .ascii "done"
    .byte 0
s_Window:
    .ascii "Window"
    .byte 0
s_TextEncoder:
    .ascii "TextEncoder"
    .byte 0
s_TextDecoder:
    .ascii "TextDecoder"
    .byte 0

// Method & Property names
s_prototype:
    .ascii "prototype"
    .byte 0
s_dunder_proto:
    .ascii "__proto__"
    .byte 0
s_hasOwnProperty:
    .ascii "hasOwnProperty"
    .byte 0
s_toString:
    .ascii "toString"
    .byte 0
s_valueOf:
    .ascii "valueOf"
    .byte 0
s_call:
    .ascii "call"
    .byte 0
s_apply:
    .ascii "apply"
    .byte 0
s_bind:
    .ascii "bind"
    .byte 0
s_slice:
    .ascii "slice"
    .byte 0
s_push:
    .ascii "push"
    .byte 0
s_pop:
    .ascii "pop"
    .byte 0
s_shift:
    .ascii "shift"
    .byte 0
s_unshift:
    .ascii "unshift"
    .byte 0
s_splice:
    .ascii "splice"
    .byte 0
s_concat:
    .ascii "concat"
    .byte 0
s_join:
    .ascii "join"
    .byte 0
s_indexOf:
    .ascii "indexOf"
    .byte 0
s_lastIndexOf:
    .ascii "lastIndexOf"
    .byte 0
s_includes:
    .ascii "includes"
    .byte 0
s_find:
    .ascii "find"
    .byte 0
s_findIndex:
    .ascii "findIndex"
    .byte 0
s_some:
    .ascii "some"
    .byte 0
s_every:
    .ascii "every"
    .byte 0
s_map:
    .ascii "map"
    .byte 0
s_filter:
    .ascii "filter"
    .byte 0
s_reduce:
    .ascii "reduce"
    .byte 0
s_reduceRight:
    .ascii "reduceRight"
    .byte 0
s_forEach:
    .ascii "forEach"
    .byte 0
s_sort:
    .ascii "sort"
    .byte 0
s_reverse:
    .ascii "reverse"
    .byte 0
s_flat:
    .ascii "flat"
    .byte 0
s_fill:
    .ascii "fill"
    .byte 0
s_at:
    .ascii "at"
    .byte 0
s_from:
    .ascii "from"
    .byte 0
s_of:
    .ascii "of"
    .byte 0
s_isArray:
    .ascii "isArray"
    .byte 0
s_substring:
    .ascii "substring"
    .byte 0
s_substr:
    .ascii "substr"
    .byte 0
s_startsWith:
    .ascii "startsWith"
    .byte 0
s_endsWith:
    .ascii "endsWith"
    .byte 0
s_trim:
    .ascii "trim"
    .byte 0
s_trimStart:
    .ascii "trimStart"
    .byte 0
s_trimEnd:
    .ascii "trimEnd"
    .byte 0
s_trimLeft:
    .ascii "trimLeft"
    .byte 0
s_trimRight:
    .ascii "trimRight"
    .byte 0
s_replace:
    .ascii "replace"
    .byte 0
s_replaceAll:
    .ascii "replaceAll"
    .byte 0
s_search:
    .ascii "search"
    .byte 0
s_repeat:
    .ascii "repeat"
    .byte 0
s_padStart:
    .ascii "padStart"
    .byte 0
s_padEnd:
    .ascii "padEnd"
    .byte 0
s_split:
    .ascii "split"
    .byte 0
s_fromCharCode:
    .ascii "fromCharCode"
    .byte 0
s_fromCodePoint:
    .ascii "fromCodePoint"
    .byte 0
s_toFixed:
    .ascii "toFixed"
    .byte 0
s_isInteger:
    .ascii "isInteger"
    .byte 0
s_parseInt:
    .ascii "parseInt"
    .byte 0
s_parseFloat:
    .ascii "parseFloat"
    .byte 0
s_MAX_SAFE_INT:
    .ascii "MAX_SAFE_INTEGER"
    .byte 0
s_MIN_SAFE_INT:
    .ascii "MIN_SAFE_INTEGER"
    .byte 0
s_NaN:
    .ascii "NaN"
    .byte 0
s_POS_INF:
    .ascii "POSITIVE_INFINITY"
    .byte 0
s_NEG_INF:
    .ascii "NEGATIVE_INFINITY"
    .byte 0
s_MAX_VALUE:
    .ascii "MAX_VALUE"
    .byte 0
s_MIN_VALUE:
    .ascii "MIN_VALUE"
    .byte 0
s_EPSILON:
    .ascii "EPSILON"
    .byte 0
s_Infinity:
    .ascii "Infinity"
    .byte 0
s_isExtensible:
    .ascii "isExtensible"
    .byte 0
s_constructor:
    .ascii "constructor"
    .byte 0
s_exec:
    .ascii "exec"
    .byte 0
s_test:
    .ascii "test"
    .byte 0
s_parse:
    .ascii "parse"
    .byte 0
s_stringify:
    .ascii "stringify"
    .byte 0
s_Array:
    .ascii "Array"
    .byte 0
s_Object:
    .ascii "Object"
    .byte 0
s_Map:
    .ascii "Map"
    .byte 0
s_Set:
    .ascii "Set"
    .byte 0
s_Promise:
    .ascii "Promise"
    .byte 0
s_RegExp:
    .ascii "RegExp"
    .byte 0
s_tag_math:
    .ascii "[object Math]"
    .byte 0
s_tag_json:
    .ascii "[object JSON]"
    .byte 0
s_tag_regexp:
    .ascii "[object RegExp]"
    .byte 0
s_tag_map:
    .ascii "[object Map]"
    .byte 0
s_tag_set:
    .ascii "[object Set]"
    .byte 0
s_colon_sp:
    .ascii ": "
    .byte 0
s_prim_key:
    .ascii "__prim__"
    .byte 0
s_err_not_map:
    .ascii "Method Map.prototype called on incompatible receiver"
    .byte 0
s_err_not_set:
    .ascii "Method Set.prototype called on incompatible receiver"
    .byte 0
s_err_null_obj:
    .ascii "Cannot convert undefined or null to object"
    .byte 0
s_err_not_obj:
    .ascii "Receiver is not an object"
    .byte 0

// Object.* & Reflect.* & Symbol.*
s_keys:
    .ascii "keys"
    .byte 0
s_values:
    .ascii "values"
    .byte 0
s_entries:
    .ascii "entries"
    .byte 0
s_fromEntries:
    .ascii "fromEntries"
    .byte 0
s_assign:
    .ascii "assign"
    .byte 0
s_create:
    .ascii "create"
    .byte 0
s_freeze:
    .ascii "freeze"
    .byte 0
s_isFrozen:
    .ascii "isFrozen"
    .byte 0
s_seal:
    .ascii "seal"
    .byte 0
s_is:
    .ascii "is"
    .byte 0
s_defineProperty:
    .ascii "defineProperty"
    .byte 0
s_defineProps:
    .ascii "defineProperties"
    .byte 0
s_getOwnPropDesc:
    .ascii "getOwnPropertyDescriptor"
    .byte 0
s_getOwnPropNames:
    .ascii "getOwnPropertyNames"
    .byte 0
s_getOwnPropSyms:
    .ascii "getOwnPropertySymbols"
    .byte 0
s_getPrototypeOf:
    .ascii "getPrototypeOf"
    .byte 0
s_setPrototypeOf:
    .ascii "setPrototypeOf"
    .byte 0
s_hasOwn:
    .ascii "hasOwn"
    .byte 0
s_get:
    .ascii "get"
    .byte 0
s_set:
    .ascii "set"
    .byte 0
s_has:
    .ascii "has"
    .byte 0
s_delete:
    .ascii "delete"
    .byte 0
s_deleteProperty:
    .ascii "deleteProperty"
    .byte 0
s_construct:
    .ascii "construct"
    .byte 0
s_ownKeys:
    .ascii "ownKeys"
    .byte 0
s_for:
    .ascii "for"
    .byte 0
s_keyFor:
    .ascii "keyFor"
    .byte 0
s_iterator:
    .ascii "iterator"
    .byte 0
s_toStringTag:
    .ascii "toStringTag"
    .byte 0
s_hasInstance:
    .ascii "hasInstance"
    .byte 0
s_toPrimitive:
    .ascii "toPrimitive"
    .byte 0
s_sym_iter_d:
    .ascii "Symbol.iterator"
    .byte 0
s_sym_tag_d:
    .ascii "Symbol.toStringTag"
    .byte 0
s_sym_inst_d:
    .ascii "Symbol.hasInstance"
    .byte 0
s_sym_prim_d:
    .ascii "Symbol.toPrimitive"
    .byte 0
s_value:
    .ascii "value"
    .byte 0
s_writable:
    .ascii "writable"
    .byte 0
s_enumerable:
    .ascii "enumerable"
    .byte 0
s_configurable:
    .ascii "configurable"
    .byte 0

// Promise / Timer / MessageChannel / Abort / Headers / XHR / Event
s_all:
    .ascii "all"
    .byte 0
s_race:
    .ascii "race"
    .byte 0
s_allSettled:
    .ascii "allSettled"
    .byte 0
s_resolve:
    .ascii "resolve"
    .byte 0
s_reject:
    .ascii "reject"
    .byte 0
s_then:
    .ascii "then"
    .byte 0
s_now:
    .ascii "now"
    .byte 0
s_getTime:
    .ascii "getTime"
    .byte 0
s_toISOString:
    .ascii "toISOString"
    .byte 0
s_iso_stub:
    .ascii "2026-01-01T00:00:00.000Z"
    .byte 0
s_port1:
    .ascii "port1"
    .byte 0
s_port2:
    .ascii "port2"
    .byte 0
s_postMessage:
    .ascii "postMessage"
    .byte 0
s_onmessage:
    .ascii "onmessage"
    .byte 0
s_data:
    .ascii "data"
    .byte 0
s_signal:
    .ascii "signal"
    .byte 0
s_aborted:
    .ascii "aborted"
    .byte 0
s_abort:
    .ascii "abort"
    .byte 0
s_append:
    .ascii "append"
    .byte 0
s_status:
    .ascii "status"
    .byte 0
s_statusText:
    .ascii "statusText"
    .byte 0
s_ok:
    .ascii "ok"
    .byte 0
s_headers:
    .ascii "headers"
    .byte 0
s_open:
    .ascii "open"
    .byte 0
s_send:
    .ascii "send"
    .byte 0
s_setReqHeader:
    .ascii "setRequestHeader"
    .byte 0
s_getRespHeader:
    .ascii "getResponseHeader"
    .byte 0
s_getAllRespHdrs:
    .ascii "getAllResponseHeaders"
    .byte 0
s_responseText:
    .ascii "responseText"
    .byte 0
s_response:
    .ascii "response"
    .byte 0
s_readyState:
    .ascii "readyState"
    .byte 0
s_onload:
    .ascii "onload"
    .byte 0
s_onreadystatechg:
    .ascii "onreadystatechange"
    .byte 0
s_onerror:
    .ascii "onerror"
    .byte 0
s_responseURL:
    .ascii "responseURL"
    .byte 0
s_status_ok_str:
    .ascii "OK"
    .byte 0
s_ct_html:
    .ascii "text/html; charset=utf-8"
    .byte 0
s_type:
    .ascii "type"
    .byte 0
s_detail:
    .ascii "detail"
    .byte 0
s_bubbles:
    .ascii "bubbles"
    .byte 0
s_cancelable:
    .ascii "cancelable"
    .byte 0
s_defaultPrevented:
    .ascii "defaultPrevented"
    .byte 0
s_target:
    .ascii "target"
    .byte 0
s_currentTarget:
    .ascii "currentTarget"
    .byte 0
s_preventDefault:
    .ascii "preventDefault"
    .byte 0
s_stopPropagation:
    .ascii "stopPropagation"
    .byte 0
s_stopImmProp:
    .ascii "stopImmediatePropagation"
    .byte 0
s_dunder_stopped:
    .ascii "__stopped"
    .byte 0
s_dunder_immstop:
    .ascii "__immstop"
    .byte 0
s_message:
    .ascii "message"
    .byte 0
s_name:
    .ascii "name"
    .byte 0
s_stack:
    .ascii "stack"
    .byte 0
s_warn:
    .ascii "warn"
    .byte 0
s_error:
    .ascii "error"
    .byte 0
s_info:
    .ascii "info"
    .byte 0
s_debug:
    .ascii "debug"
    .byte 0

// History / Location / Navigator / SessionStorage / Math extras
s_pushState:
    .ascii "pushState"
    .byte 0
s_replaceState:
    .ascii "replaceState"
    .byte 0
s_back:
    .ascii "back"
    .byte 0
s_forward:
    .ascii "forward"
    .byte 0
s_length:
    .ascii "length"
    .byte 0
s_state:
    .ascii "state"
    .byte 0
s_href:
    .ascii "href"
    .byte 0
s_pathname:
    .ascii "pathname"
    .byte 0
s_hash:
    .ascii "hash"
    .byte 0
s_origin:
    .ascii "origin"
    .byte 0
s_protocol:
    .ascii "protocol"
    .byte 0
s_host:
    .ascii "host"
    .byte 0
s_hostname:
    .ascii "hostname"
    .byte 0
s_port:
    .ascii "port"
    .byte 0
s_userAgent:
    .ascii "userAgent"
    .byte 0
s_language:
    .ascii "language"
    .byte 0
s_platform:
    .ascii "platform"
    .byte 0
s_serviceWorker:
    .ascii "serviceWorker"
    .byte 0
s_ua_val:
    .ascii "Assemblium/0.6.0 (Linux aarch64) PureASM"
    .byte 0
s_lang_val:
    .ascii "en-US"
    .byte 0
s_plat_val:
    .ascii "Linux aarch64"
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
s_key:
    .ascii "key"
    .byte 0
s_pow:
    .ascii "pow"
    .byte 0
s_trunc:
    .ascii "trunc"
    .byte 0
s_sign:
    .ascii "sign"
    .byte 0
s_clz32:
    .ascii "clz32"
    .byte 0
s_random:
    .ascii "random"
    .byte 0
s_E:
    .byte 0x45, 0
s_LN2:
    .ascii "LN2"
    .byte 0
s_SQRT2:
    .ascii "SQRT2"
    .byte 0

// DOM Properties & Methods
s_createTextNode:
    .ascii "createTextNode"
    .byte 0
s_createComment:
    .ascii "createComment"
    .byte 0
s_createDocFrag:
    .ascii "createDocumentFragment"
    .byte 0
s_createElNS:
    .ascii "createElementNS"
    .byte 0
s_createEvent:
    .ascii "createEvent"
    .byte 0
s_getElsByTag:
    .ascii "getElementsByTagName"
    .byte 0
s_getElsByCls:
    .ascii "getElementsByClassName"
    .byte 0
s_docElement:
    .ascii "documentElement"
    .byte 0
s_head:
    .ascii "head"
    .byte 0
s_activeElement:
    .ascii "activeElement"
    .byte 0
s_defaultView:
    .ascii "defaultView"
    .byte 0
s_complete:
    .ascii "complete"
    .byte 0
s_insertBefore:
    .ascii "insertBefore"
    .byte 0
s_replaceChild:
    .ascii "replaceChild"
    .byte 0
s_cloneNode:
    .ascii "cloneNode"
    .byte 0
s_remove:
    .ascii "remove"
    .byte 0
s_contains:
    .ascii "contains"
    .byte 0
s_removeAttribute:
    .ascii "removeAttribute"
    .byte 0
s_hasAttribute:
    .ascii "hasAttribute"
    .byte 0
s_setAttributeNS:
    .ascii "setAttributeNS"
    .byte 0
s_remAttributeNS:
    .ascii "removeAttributeNS"
    .byte 0
s_removeEvLst:
    .ascii "removeEventListener"
    .byte 0
s_dispatchEvent:
    .ascii "dispatchEvent"
    .byte 0
s_matches:
    .ascii "matches"
    .byte 0
s_closest:
    .ascii "closest"
    .byte 0
s_getBCR:
    .ascii "getBoundingClientRect"
    .byte 0
s_nodeType:
    .ascii "nodeType"
    .byte 0
s_nodeName:
    .ascii "nodeName"
    .byte 0
s_tagName:
    .ascii "tagName"
    .byte 0
s_localName:
    .ascii "localName"
    .byte 0
s_parentNode:
    .ascii "parentNode"
    .byte 0
s_parentElement:
    .ascii "parentElement"
    .byte 0
s_childNodes:
    .ascii "childNodes"
    .byte 0
s_children:
    .ascii "children"
    .byte 0
s_firstChild:
    .ascii "firstChild"
    .byte 0
s_lastChild:
    .ascii "lastChild"
    .byte 0
s_firstElChild:
    .ascii "firstElementChild"
    .byte 0
s_lastElChild:
    .ascii "lastElementChild"
    .byte 0
s_nextSibling:
    .ascii "nextSibling"
    .byte 0
s_prevSibling:
    .ascii "previousSibling"
    .byte 0
s_nextElSib:
    .ascii "nextElementSibling"
    .byte 0
s_prevElSib:
    .ascii "previousElementSibling"
    .byte 0
s_nodeValue:
    .ascii "nodeValue"
    .byte 0
s_outerHTML:
    .ascii "outerHTML"
    .byte 0
s_innerText:
    .ascii "innerText"
    .byte 0
s_dataset:
    .ascii "dataset"
    .byte 0
s_namespaceURI:
    .ascii "namespaceURI"
    .byte 0
s_ownerDocument:
    .ascii "ownerDocument"
    .byte 0
s_setProperty:
    .ascii "setProperty"
    .byte 0
s_remProperty:
    .ascii "removeProperty"
    .byte 0
s_getPropVal:
    .ascii "getPropertyValue"
    .byte 0
s_cssText:
    .ascii "cssText"
    .byte 0
s_checked:
    .ascii "checked"
    .byte 0
s_disabled:
    .ascii "disabled"
    .byte 0
s_click:
    .ascii "click"
    .byte 0
s_focus:
    .ascii "focus"
    .byte 0
s_blur:
    .ascii "blur"
    .byte 0
s_querySelectorAll:
    .ascii "querySelectorAll"
    .byte 0
s_querySelector:
    .ascii "querySelector"
    .byte 0
s_getAttribute:
    .ascii "getAttribute"
    .byte 0
s_setAttribute:
    .ascii "setAttribute"
    .byte 0
s_addEventListener:
    .ascii "addEventListener"
    .byte 0
s_appendChild:
    .ascii "appendChild"
    .byte 0
s_removeChild:
    .ascii "removeChild"
    .byte 0
s_getRootNode:
    .ascii "getRootNode"
    .byte 0
s_load:
    .ascii "load"
    .byte 0
s_readystatechange:
    .ascii "readystatechange"
    .byte 0
s_xhtml_ns:
    .ascii "http://www.w3.org/1999/xhtml"
    .byte 0
s_hash_text:
    .ascii "#text"
    .byte 0
s_hash_comment:
    .ascii "#comment"
    .byte 0
s_hash_doc:
    .ascii "#document"
    .byte 0
s_hash_frag:
    .ascii "#document-fragment"
    .byte 0
s_data_dash:
    .ascii "data-"
    .byte 0
s_style_attr:
    .ascii "style"
    .byte 0
s_capture:
    .ascii "capture"
    .byte 0
s_once:
    .ascii "once"
    .byte 0
s_onclick:
    .ascii "onclick"
    .byte 0
s_x:
    .byte 0x78, 0
s_y:
    .byte 0x79, 0
s_top:
    .ascii "top"
    .byte 0
s_left:
    .ascii "left"
    .byte 0
s_right:
    .ascii "right"
    .byte 0
s_bottom:
    .ascii "bottom"
    .byte 0
s_width:
    .ascii "width"
    .byte 0
s_height:
    .ascii "height"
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
s_parseFromString:
    .ascii "parseFromString"
    .byte 0
s_content:
    .ascii "content"
    .byte 0
s_template:
    .ascii "template"
    .byte 0
s_body:
    .ascii "body"
    .byte 0
s_title:
    .ascii "title"
    .byte 0
s_tmpl_open:
    .ascii "<template"
    .byte 0
s_tmpl_close:
    .ascii "</template>"
    .byte 0
s_iso_anchor:
    .ascii "2026-01-01T00:00:00.000Z"
    .byte 0
s_encode:
    .ascii "encode"
    .byte 0
s_decode:
    .ascii "decode"
    .byte 0

// Phase 6 SW / Cache / IndexedDB / WebRTC method & prop names
s_register:
    .ascii "register"
    .byte 0
s_put:
    .ascii "put"
    .byte 0
s_match:
    .ascii "match"
    .byte 0
s_add:
    .ascii "add"
    .byte 0
s_createObjStore:
    .ascii "createObjectStore"
    .byte 0
s_transaction:
    .ascii "transaction"
    .byte 0
s_objectStore:
    .ascii "objectStore"
    .byte 0
s_getAll:
    .ascii "getAll"
    .byte 0
s_result:
    .ascii "result"
    .byte 0
s_onsuccess:
    .ascii "onsuccess"
    .byte 0
s_onupgradeneeded:
    .ascii "onupgradeneeded"
    .byte 0
s_createOffer:
    .ascii "createOffer"
    .byte 0
s_createAnswer:
    .ascii "createAnswer"
    .byte 0
s_setLocalDesc:
    .ascii "setLocalDescription"
    .byte 0
s_setRemoteDesc:
    .ascii "setRemoteDescription"
    .byte 0
s_createDataChan:
    .ascii "createDataChannel"
    .byte 0
s_connectStep:
    .ascii "connectStep"
    .byte 0
s_close:
    .ascii "close"
    .byte 0
s_connState:
    .ascii "connectionState"
    .byte 0
s_iceConnState:
    .ascii "iceConnectionState"
    .byte 0
s_ondatachannel:
    .ascii "ondatachannel"
    .byte 0
s_connecting:
    .ascii "connecting"
    .byte 0
s_failed:
    .ascii "failed"
    .byte 0
s_channel:
    .ascii "channel"
    .byte 0
s_dunder_dc:
    .ascii "__dc"
    .byte 0
s_dunder_opened:
    .ascii "__opened"
    .byte 0
s_onopen:
    .ascii "onopen"
    .byte 0
s_id_key:
    .ascii "id"
    .byte 0
s_sdp:
    .ascii "sdp"
    .byte 0
s_label:
    .ascii "label"
    .byte 0
s_offer:
    .ascii "offer"
    .byte 0
s_answer:
    .ascii "answer"
    .byte 0
s_connected:
    .ascii "connected"
    .byte 0
s_new:
    .ascii "new"
    .byte 0
s_closed:
    .ascii "closed"
    .byte 0
s_recv_es:
    .ascii "recv"
    .byte 0
s_dunder_cname:
    .ascii "__cname"
    .byte 0
s_dunder_sname:
    .ascii "__sname"
    .byte 0
s_dunder_url:
    .ascii "__url"
    .byte 0
s_dunder_method:
    .ascii "__method"
    .byte 0

// Object.prototype.toString tags
s_tag_obj:
    .ascii "[object Object]"
    .byte 0
s_tag_arr:
    .ascii "[object Array]"
    .byte 0
s_tag_str:
    .ascii "[object String]"
    .byte 0
s_tag_num:
    .ascii "[object Number]"
    .byte 0
s_tag_bool:
    .ascii "[object Boolean]"
    .byte 0
s_tag_fn:
    .ascii "[object Function]"
    .byte 0
s_tag_null:
    .ascii "[object Null]"
    .byte 0
s_tag_undef:
    .ascii "[object Undefined]"
    .byte 0
s_tag_sym:
    .ascii "[object Symbol]"
    .byte 0
s_tag_bigint:
    .ascii "[object BigInt]"
    .byte 0
s_tag_err:
    .ascii "[object Error]"
    .byte 0
s_tag_node:
    .ascii "[object HTMLElement]"
    .byte 0
s_tag_date:
    .ascii "[object Date]"
    .byte 0
s_fn_src_str:
    .ascii "function () { [native code] }"
    .byte 0
s_base36_digits:
    .ascii "0123456789abcdefghijklmnopqrstuvwxyz"
    .byte 0
s_comma:
    .byte 0x2c, 0
s_empty:
    .ascii ""
    .byte 0
s_slash:
    .byte 0x2f, 0
s_http_proto:
    .ascii "http:"
    .byte 0
s_https_proto:
    .ascii "https:"
    .byte 0
s_file_proto:
    .ascii "file:"
    .byte 0
s_localhost_def:
    .ascii "http://localhost/"
    .byte 0
s_sp:
    .byte 0x20
s_nl:
    .byte 10

// v0.8.0 WebGPU, Chrome MV3, and HTMLMediaElement strings
s_gpu:
    .ascii "gpu"
    .byte 0
s_hasAVX2:
    .ascii "hasAVX2"
    .byte 0
s_requestAdapter:
    .ascii "requestAdapter"
    .byte 0
s_requestDevice:
    .ascii "requestDevice"
    .byte 0
s_avx2:
    .ascii "avx2"
    .byte 0
s_queue:
    .ascii "queue"
    .byte 0
s_writeBuffer:
    .ascii "writeBuffer"
    .byte 0
s_submit:
    .ascii "submit"
    .byte 0
s_createShaderMod:
    .ascii "createShaderModule"
    .byte 0
s_createRenderPipe:
    .ascii "createRenderPipeline"
    .byte 0
s_createCompPipe:
    .ascii "createComputePipeline"
    .byte 0
s_createBuffer:
    .ascii "createBuffer"
    .byte 0
s_createCmdEnc:
    .ascii "createCommandEncoder"
    .byte 0
s_configure:
    .ascii "configure"
    .byte 0
s_getCurrentTex:
    .ascii "getCurrentTexture"
    .byte 0
s_createView:
    .ascii "createView"
    .byte 0
s_dunder_canvasId:
    .ascii "__canvasId"
    .byte 0
s_beginRenderPass:
    .ascii "beginRenderPass"
    .byte 0
s_beginCompPass:
    .ascii "beginComputePass"
    .byte 0
s_finish:
    .ascii "finish"
    .byte 0
s_setPipeline:
    .ascii "setPipeline"
    .byte 0
s_draw:
    .ascii "draw"
    .byte 0
s_dispatchWg:
    .ascii "dispatchWorkgroups"
    .byte 0
s_end_k:
    .ascii "end"
    .byte 0
s_code_k:
    .ascii "code"
    .byte 0
s_wgsl_def:
    .ascii "wgsl"
    .byte 0
s_fragment_k:
    .ascii "fragment"
    .byte 0
s_compute_k:
    .ascii "compute"
    .byte 0
s_module_k:
    .ascii "module"
    .byte 0
s_size_k:
    .ascii "size"
    .byte 0
s_usage_k:
    .ascii "usage"
    .byte 0
s_colorAttach:
    .ascii "colorAttachments"
    .byte 0
s_view_k:
    .ascii "view"
    .byte 0
s_chrome:
    .ascii "chrome"
    .byte 0
s_storage_k:
    .ascii "storage"
    .byte 0
s_local_k:
    .ascii "local"
    .byte 0
s_runtime_k:
    .ascii "runtime"
    .byte 0
s_dnr_k:
    .ascii "declarativeNetRequest"
    .byte 0
s_getBlockedCnt:
    .ascii "getBlockedCount"
    .byte 0
s_ext_id_val:
    .ascii "assemblium-mv3"
    .byte 0
s_play_k:
    .ascii "play"
    .byte 0
s_pause_k:
    .ascii "pause"
    .byte 0
s_currentTime_k:
    .ascii "currentTime"
    .byte 0
s_duration_k:
    .ascii "duration"
    .byte 0
s_paused_k:
    .ascii "paused"
    .byte 0
s_muted_k:
    .ascii "muted"
    .byte 0
s_ended_k:
    .ascii "ended"
    .byte 0
s_videoWidth_k:
    .ascii "videoWidth"
    .byte 0
s_videoHeight_k:
    .ascii "videoHeight"
    .byte 0

// v0.10.0 Web Components, MSE & Modern SPA Platform Strings
sv10_customElements:
    .ascii "customElements"
    .byte 0
sv10_MediaSource:
    .ascii "MediaSource"
    .byte 0
sv10_trustedTypes:
    .ascii "trustedTypes"
    .byte 0
sv10_ResizeObserver:
    .ascii "ResizeObserver"
    .byte 0
sv10_InterObserver:
    .ascii "IntersectionObserver"
    .byte 0
sv10_structClone:
    .ascii "structuredClone"
    .byte 0
sv10_EventTarget:
    .ascii "EventTarget"
    .byte 0
sv10_AbortSignal:
    .ascii "AbortSignal"
    .byte 0
sv10_define:
    .ascii "define"
    .byte 0
sv10_whenDefined:
    .ascii "whenDefined"
    .byte 0
sv10_isTypeSupp:
    .ascii "isTypeSupported"
    .byte 0
sv10_addSourceBuf:
    .ascii "addSourceBuffer"
    .byte 0
sv10_endOfStream:
    .ascii "endOfStream"
    .byte 0
sv10_appendBuffer:
    .ascii "appendBuffer"
    .byte 0
sv10_readyState:
    .ascii "readyState"
    .byte 0
sv10_sourceBuffers:
    .ascii "sourceBuffers"
    .byte 0
sv10_sourceopen:
    .ascii "sourceopen"
    .byte 0
sv10_updateend:
    .ascii "updateend"
    .byte 0
sv10_updating:
    .ascii "updating"
    .byte 0
sv10_buffered:
    .ascii "buffered"
    .byte 0
sv10_blob_pfx:
    .ascii "blob:assemblium/"
    .byte 0
sv10_createObjURL:
    .ascii "createObjectURL"
    .byte 0
sv10_revokeObjURL:
    .ascii "revokeObjectURL"
    .byte 0
sv10_createPolicy:
    .ascii "createPolicy"
    .byte 0
sv10_createHTML:
    .ascii "createHTML"
    .byte 0
sv10_createScript:
    .ascii "createScript"
    .byte 0
sv10_createScrURL:
    .ascii "createScriptURL"
    .byte 0
sv10_isHTML:
    .ascii "isHTML"
    .byte 0
sv10_isScript:
    .ascii "isScript"
    .byte 0
sv10_isScriptURL:
    .ascii "isScriptURL"
    .byte 0
sv10_emptyHTML:
    .ascii "emptyHTML"
    .byte 0
sv10_emptyScript:
    .ascii "emptyScript"
    .byte 0
sv10_defaultPolicy:
    .ascii "defaultPolicy"
    .byte 0
sv10_observe:
    .ascii "observe"
    .byte 0
sv10_unobserve:
    .ascii "unobserve"
    .byte 0
sv10_disconnect:
    .ascii "disconnect"
    .byte 0
sv10_takeRecords:
    .ascii "takeRecords"
    .byte 0
sv10_contentRect:
    .ascii "contentRect"
    .byte 0
sv10_isIntersect:
    .ascii "isIntersecting"
    .byte 0
sv10_interRatio:
    .ascii "intersectionRatio"
    .byte 0
sv10_width:
    .ascii "width"
    .byte 0
sv10_height:
    .ascii "height"
    .byte 0
sv10_top:
    .ascii "top"
    .byte 0
sv10_left:
    .ascii "left"
    .byte 0
sv10_right:
    .ascii "right"
    .byte 0
sv10_bottom:
    .ascii "bottom"
    .byte 0
sv10_encoding:
    .ascii "encoding"
    .byte 0
sv10_utf8:
    .ascii "utf-8"
    .byte 0
sv10_mode:
    .ascii "mode"
    .byte 0
sv10_src:
    .ascii "src"
    .byte 0
sv10_any:
    .ascii "any"
    .byte 0
sv10_fulfilled:
    .ascii "fulfilled"
    .byte 0
sv10_rejected:
    .ascii "rejected"
    .byte 0
sv10_reason:
    .ascii "reason"
    .byte 0
sv10_connectedCb:
    .ascii "connectedCallback"
    .byte 0
sv10_disconnCb:
    .ascii "disconnectedCallback"
    .byte 0
sv10_attrChgCb:
    .ascii "attributeChangedCallback"
    .byte 0
sv10_obsAttrs:
    .ascii "observedAttributes"
    .byte 0
sv10_ce_up:
    .ascii "__ce_up"
    .byte 0
sv10_mse_id:
    .ascii "__mse_id"
    .byte 0
sv10_is_audio:
    .ascii "__isaud"
    .byte 0
sv10_rules:
    .ascii "__rules"
    .byte 0
sv10_cb:
    .ascii "__cb"
    .byte 0
sv10_et:
    .ascii "__et"
    .byte 0
sv10_audio_pfx:
    .ascii "audio/"
    .byte 0
sv10_onsourceopen:
    .ascii "onsourceopen"
    .byte 0
sv10_onupdateend:
    .ascii "onupdateend"
    .byte 0
sv10_onabort:
    .ascii "onabort"
    .byte 0
sv10_proto_key:
    .ascii "__proto__"
    .byte 0
sv10_ended:
    .ascii "ended"
    .byte 0

.section .bss, "aw", %nobits
.balign 16
.balign 16
g_ce_count:
    .skip 4
g_mse_hobjs:
    .skip 64
g_ce_table:
    .skip 3072
g_wgpu_canvas_id:
    .skip 4
g_wgpu_ubuf_id:
    .skip 4
g_wgpu_sbuf_id:
    .skip 4
g_wgpu_cmd_next:
    .skip 4
g_wgpu_cmds:
    .skip 512
g_session_storage:
    .skip 20480
g_loc_href:
    .skip 1024
g_loc_href_len:
    .skip 4
g_hist_len:
    .skip 4
g_hist_state_str:
    .skip 512
g_hist_state_len:
    .skip 4
g_prng_state:
    .skip 8
g_proto_prom:
    .skip 4
g_proto_map:
    .skip 4
g_proto_set:
    .skip 4
g_proto_regexp:
    .skip 4
g_math_hobj:
    .skip 4
g_json_hobj:
    .skip 4
g_loc_synced:
    .skip 4
g_rtc_peer_count:
    .skip 4
g_rtc_peer_hobjs:
    .skip 32
g_rtc_polling:
    .skip 4

.section .text, "ax", %progbits
.balign 16

.global es_init_vm
.global es_lookup_builtin
.global es_exec_ctor
.global es_exec_ns_method
.global es_exec_hobj_ext
.global es_exec_arr_ext
.global es_exec_str_ext
.global es_exec_num_method
.global es_exec_fn_method
.global es_call_native_fn
.global es_get_obj_prop
.global es_dom_get_prop
.global es_dom_set_prop
.global es_dom_method
.global es_doc_get_prop
.global es_doc_method
.global es_dispatch_event
.global es_add_ev_listener
.global es_remove_ev_listener
.global es_style_method
.global es_dataset_get
.global es_dataset_set
.global es_symbol_desc
.global es_qsa_split
.global g_proto_prom
.global g_proto_map
.global g_proto_set
.global g_proto_regexp
.global g_math_hobj
.global g_json_hobj
.global es_throw_err
.global es_nfn_length
.global es_rtc_poll_all
.global g_rtc_peer_count
.global es_webgpu_make_ctx
.global es_ce_on_connect
.global es_ce_on_disconnect
.global es_ce_on_attr
.global es_ce_upgrade_if_defined
.global es_mse_on_video_src

// ============================================================================
// es_init_vm(rdi=vm)
// Initializes global window HOBJ, core prototypes with JVT_NATIVE_FN methods,
// well-known Symbols, location URL, and history state.
// ============================================================================
es_init_vm:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32    // JsVal tmp
    mov x19, x0

// Reset WebGPU JS host binding state + Custom Elements + MSE table
    mov w14, #-1
    adrp x16, g_wgpu_canvas_id
    str w14, [x16, :lo12:g_wgpu_canvas_id]
    mov w14, #-1
    adrp x16, g_wgpu_ubuf_id
    str w14, [x16, :lo12:g_wgpu_ubuf_id]
    mov w14, #-1
    adrp x16, g_wgpu_sbuf_id
    str w14, [x16, :lo12:g_wgpu_sbuf_id]
    adrp x16, g_wgpu_cmd_next
    str wzr, [x16, :lo12:g_wgpu_cmd_next]
    adrp x16, g_ce_count
    str wzr, [x16, :lo12:g_ce_count]
    adrp x0, g_mse_hobjs
    add x0, x0, :lo12:g_mse_hobjs
    mov w8, #-1
    mov w3, #16
    bl __rep_stosd

// Seed PRNG if 0
    adrp x16, g_prng_state
    ldr x14, [x16, :lo12:g_prng_state]
    cbnz x14, es_init_vm.rng_ok
    call sys_now_us
    movz x3, #0x7c15
    movk x3, #0x7f4a, lsl #16
    movk x3, #0x79b9, lsl #32
    movk x3, #0x9e37, lsl #48
    eor x8, x8, x3
    adrp x16, g_prng_state
    str x8, [x16, :lo12:g_prng_state]
es_init_vm.rng_ok:

// Initialize 4 well-known Symbols (IDs 1..4)
    mov w14, #4    // mov dword [rbx + VM_SYM_COUNT], 4
    str w14, [x19, #408]
    add x21, x19, #4280320    // lea r12, [rbx + VM_SYMS_OFF]
    add x21, x21, #256
    adrp x8, s_sym_iter_d
    add x8, x8, :lo12:s_sym_iter_d
    str x8, [x21]    // mov [r12 + 0*SYM_SIZE + SYM_DESC_PTR], rax
    mov x14, #15    // mov qword [r12 + 0*SYM_SIZE + SYM_DESC_LEN], 15
    str x14, [x21, #8]
    adrp x8, s_sym_tag_d
    add x8, x8, :lo12:s_sym_tag_d
    str x8, [x21, #24]    // mov [r12 + 1*SYM_SIZE + SYM_DESC_PTR], rax
    mov x14, #18    // mov qword [r12 + 1*SYM_SIZE + SYM_DESC_LEN], 18
    str x14, [x21, #32]
    adrp x8, s_sym_inst_d
    add x8, x8, :lo12:s_sym_inst_d
    str x8, [x21, #48]    // mov [r12 + 2*SYM_SIZE + SYM_DESC_PTR], rax
    mov x14, #18    // mov qword [r12 + 2*SYM_SIZE + SYM_DESC_LEN], 18
    str x14, [x21, #56]
    adrp x8, s_sym_prim_d
    add x8, x8, :lo12:s_sym_prim_d
    str x8, [x21, #72]    // mov [r12 + 3*SYM_SIZE + SYM_DESC_PTR], rax
    mov x14, #18    // mov qword [r12 + 3*SYM_SIZE + SYM_DESC_LEN], 18
    str x14, [x21, #80]

// Allocate real global window HOBJ & document expando HOBJ
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #372]    // mov [rbx + VM_WINDOW_OBJ], eax
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #464]    // mov [rbx + VM_DOC_OBJ], eax

// Allocate core prototypes
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #376]    // mov [rbx + VM_PROTO_OBJ], eax
    mov w21, w8

// Populate Object.prototype
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #1    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_hasOwnProperty
    add x2, x2, :lo12:s_hasOwnProperty
    mov w3, #14
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #2    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #3    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_valueOf
    add x2, x2, :lo12:s_valueOf
    mov w3, #7
    mov x4, x28
    call vm_hobj_set

// Array.prototype
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #380]    // mov [rbx + VM_PROTO_ARR], eax
    mov w21, w8
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #4    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_slice
    add x2, x2, :lo12:s_slice
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #5    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_push
    add x2, x2, :lo12:s_push
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #6    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_pop
    add x2, x2, :lo12:s_pop
    mov w3, #3
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #7    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_shift
    add x2, x2, :lo12:s_shift
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #8    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_unshift
    add x2, x2, :lo12:s_unshift
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #9    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_splice
    add x2, x2, :lo12:s_splice
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #10    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_concat
    add x2, x2, :lo12:s_concat
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #11    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_join
    add x2, x2, :lo12:s_join
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #12    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_indexOf
    add x2, x2, :lo12:s_indexOf
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #13    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_map
    add x2, x2, :lo12:s_map
    mov w3, #3
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #14    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_filter
    add x2, x2, :lo12:s_filter
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #15    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_forEach
    add x2, x2, :lo12:s_forEach
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #16    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_reduce
    add x2, x2, :lo12:s_reduce
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #17    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_some
    add x2, x2, :lo12:s_some
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #18    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_every
    add x2, x2, :lo12:s_every
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #19    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_find
    add x2, x2, :lo12:s_find
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #6    // mov dword [rsp + VAL_TYPE], JVT_OBJ
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #35    // mov qword [rsp + VAL_DATA], OBJ_ARRAY_NS
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_constructor
    add x2, x2, :lo12:s_constructor
    mov w3, #11
    mov x4, x28
    call vm_hobj_set

// String.prototype
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #384]    // mov [rbx + VM_PROTO_STR], eax
    mov w21, w8
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #20    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_slice
    add x2, x2, :lo12:s_slice
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #21    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_split
    add x2, x2, :lo12:s_split
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #22    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_replace
    add x2, x2, :lo12:s_replace
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #23    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_indexOf
    add x2, x2, :lo12:s_indexOf
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #24    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_trim
    add x2, x2, :lo12:s_trim
    mov w3, #4
    mov x4, x28
    call vm_hobj_set

// Function.prototype
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #388]    // mov [rbx + VM_PROTO_FN], eax
    mov w21, w8
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #25    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_call
    add x2, x2, :lo12:s_call
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #26    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_apply
    add x2, x2, :lo12:s_apply
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #27    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_bind
    add x2, x2, :lo12:s_bind
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #28    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    mov x4, x28
    call vm_hobj_set

// Number.prototype, Error.prototype, Event.prototype, Node.prototype
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #392]    // mov [rbx + VM_PROTO_NUM], eax
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #396]    // mov [rbx + VM_PROTO_ERR], eax
    mov w21, w8
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #44    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #400]    // mov [rbx + VM_PROTO_EVT], eax
    mov x0, x19
    call vm_hobj_new
    str w8, [x19, #404]    // mov [rbx + VM_PROTO_NODE], eax

// Promise.prototype (needed by Preact/React microtask schedulers: Promise.prototype.then.bind(...))
    mov x0, x19
    call vm_hobj_new
    adrp x16, g_proto_prom
    str w8, [x16, :lo12:g_proto_prom]
    mov w21, w8
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #29    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_then
    add x2, x2, :lo12:s_then
    mov w3, #4
    mov x4, x28
    call vm_hobj_set

// Map.prototype
    mov x0, x19
    call vm_hobj_new
    adrp x16, g_proto_map
    str w8, [x16, :lo12:g_proto_map]
    mov w21, w8
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #45    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_get
    add x2, x2, :lo12:s_get
    mov w3, #3
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #46    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_set
    add x2, x2, :lo12:s_set
    mov w3, #3
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #47    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_has
    add x2, x2, :lo12:s_has
    mov w3, #3
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #48    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_delete
    add x2, x2, :lo12:s_delete
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #49    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_clear
    add x2, x2, :lo12:s_clear
    mov w3, #5
    mov x4, x28
    call vm_hobj_set

// Set.prototype
    mov x0, x19
    call vm_hobj_new
    adrp x16, g_proto_set
    str w8, [x16, :lo12:g_proto_set]
    mov w21, w8
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #50    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_add
    add x2, x2, :lo12:s_add
    mov w3, #3
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #51    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_has
    add x2, x2, :lo12:s_has
    mov w3, #3
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #52    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_delete
    add x2, x2, :lo12:s_delete
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #53    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_clear
    add x2, x2, :lo12:s_clear
    mov w3, #5
    mov x4, x28
    call vm_hobj_set

// RegExp.prototype
    mov x0, x19
    call vm_hobj_new
    adrp x16, g_proto_regexp
    str w8, [x16, :lo12:g_proto_regexp]
    mov w21, w8
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #54    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_exec
    add x2, x2, :lo12:s_exec
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    mov x14, #55    // mov qword [rsp + VAL_DATA], %4
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w21
    adrp x2, s_test
    add x2, x2, :lo12:s_test
    mov w3, #4
    mov x4, x28
    call vm_hobj_set

// Backing expando HOBJs for Math & JSON namespaces
    mov x0, x19
    call vm_hobj_new
    adrp x16, g_math_hobj
    str w8, [x16, :lo12:g_math_hobj]
    mov x0, x19
    call vm_hobj_new
    adrp x16, g_json_hobj
    str w8, [x16, :lo12:g_json_hobj]

// Initialize location.href from DOC_BASE_URL_PTR (Url* struct) or default http://localhost/
    adrp x16, g_rtc_peer_count
    str wzr, [x16, :lo12:g_rtc_peer_count]
    adrp x16, g_rtc_polling
    str wzr, [x16, :lo12:g_rtc_polling]
    mov w14, #1
    adrp x16, g_hist_len
    str w14, [x16, :lo12:g_hist_len]
    adrp x16, g_hist_state_len
    str wzr, [x16, :lo12:g_hist_state_len]
    adrp x16, g_loc_synced
    str wzr, [x16, :lo12:g_loc_synced]
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    ldr x0, [x8, #112]    // mov rdi, [rax + DOC_BASE_URL_PTR]
    cbz x0, es_init_vm.def_url
    adrp x1, s_empty
    add x1, x1, :lo12:s_empty
    mov w2, #0
    adrp x3, g_loc_href
    add x3, x3, :lo12:g_loc_href
    mov w4, #1020
    call url_resolve
    cmp x8, #0
    b.le es_init_vm.def_url
    mov w14, #1
    adrp x16, g_loc_synced
    str w14, [x16, :lo12:g_loc_synced]
    b es_init_vm.ul_done
es_init_vm.def_url:
    adrp x0, g_loc_href
    add x0, x0, :lo12:g_loc_href
    adrp x1, s_localhost_def
    add x1, x1, :lo12:s_localhost_def
    mov w2, #17
    call mem_copy
    mov w8, #17
es_init_vm.ul_done:
    adrp x16, g_loc_href_len
    str w8, [x16, :lo12:g_loc_href_len]
    adrp x3, g_loc_href
    add x3, x3, :lo12:g_loc_href
    strb wzr, [x3, x8]

// Default top-level 'this' = window HOBJ (so UMD `(this, function...)` binds globals!)
    mov w14, #8    // mov dword [rbx + VM_THIS_VAL + VAL_TYPE], JVT_HOBJ
    str w14, [x19, #312]
    str wzr, [x19, #316]    // mov dword [rbx + VM_THIS_VAL + VAL_EXTRA], 0
    ldr w8, [x19, #372]    // mov eax, [rbx + VM_WINDOW_OBJ]
    str x8, [x19, #320]    // mov [rbx + VM_THIS_VAL + VAL_DATA], rax
    str xzr, [x19, #328]    // mov qword [rbx + VM_THIS_VAL + VAL_LEN], 0

    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_symbol_desc(rdi=vm, esi=sym_id, rdx=out_ptr_ptr, rcx=out_len_ptr)
// ============================================================================
es_symbol_desc:
    cbz w1, es_symbol_desc.empty
    sub w1, w1, #1
    ldr w15, [x0, #408]    // cmp esi, [rdi + VM_SYM_COUNT]
    cmp w1, w15
    b.hs es_symbol_desc.empty
    mov x13, #24    // imul rax, rsi, SYM_SIZE
    mul x8, x1, x13
    add x16, x0, x8    // mov r8, [rdi + VM_SYMS_OFF + rax + SYM_DESC_PTR]
    add x16, x16, #4280320
    ldr x4, [x16, #256]
    add x16, x0, x8    // mov r9, [rdi + VM_SYMS_OFF + rax + SYM_DESC_LEN]
    add x16, x16, #4280320
    ldr x5, [x16, #264]
    cbz x4, es_symbol_desc.empty
    str x4, [x2]
    str x5, [x3]
    return
es_symbol_desc.empty:
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x2]
    str xzr, [x3]
    return

// ============================================================================
// es_lookup_builtin(rdi=name_ptr, rsi=name_len) -> eax = OBJ_* or 0
// ============================================================================
es_lookup_builtin:
    stp x22, x21, [x28, #-16]!
    mov x21, x0
    mov x22, x1

    cmp x22, #4
    b.ne .Lm116_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_self
    add x2, x2, :lo12:s_self
    mov w3, #4
    call str_eq
    cbz w8, .Lm116_n
    mov w8, #7
    b es_lookup_builtin.ret
.Lm116_n:
    cmp x22, #10
    b.ne .Lm117_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_globalThis
    add x2, x2, :lo12:s_globalThis
    mov w3, #10
    call str_eq
    cbz w8, .Lm117_n
    mov w8, #7
    b es_lookup_builtin.ret
.Lm117_n:
    cmp x22, #6
    b.ne .Lm118_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Symbol
    add x2, x2, :lo12:s_Symbol
    mov w3, #6
    call str_eq
    cbz w8, .Lm118_n
    mov w8, #36
    b es_lookup_builtin.ret
.Lm118_n:
    cmp x22, #5
    b.ne .Lm119_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Proxy
    add x2, x2, :lo12:s_Proxy
    mov w3, #5
    call str_eq
    cbz w8, .Lm119_n
    mov w8, #37
    b es_lookup_builtin.ret
.Lm119_n:
    cmp x22, #7
    b.ne .Lm120_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Reflect
    add x2, x2, :lo12:s_Reflect
    mov w3, #7
    call str_eq
    cbz w8, .Lm120_n
    mov w8, #38
    b es_lookup_builtin.ret
.Lm120_n:
    cmp x22, #7
    b.ne .Lm121_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_WeakMap
    add x2, x2, :lo12:s_WeakMap
    mov w3, #7
    call str_eq
    cbz w8, .Lm121_n
    mov w8, #39
    b es_lookup_builtin.ret
.Lm121_n:
    cmp x22, #7
    b.ne .Lm122_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_WeakSet
    add x2, x2, :lo12:s_WeakSet
    mov w3, #7
    call str_eq
    cbz w8, .Lm122_n
    mov w8, #40
    b es_lookup_builtin.ret
.Lm122_n:
    cmp x22, #6
    b.ne .Lm123_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_BigInt
    add x2, x2, :lo12:s_BigInt
    mov w3, #6
    call str_eq
    cbz w8, .Lm123_n
    mov w8, #41
    b es_lookup_builtin.ret
.Lm123_n:
    cmp x22, #5
    b.ne .Lm124_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Error
    add x2, x2, :lo12:s_Error
    mov w3, #5
    call str_eq
    cbz w8, .Lm124_n
    mov w8, #42
    b es_lookup_builtin.ret
.Lm124_n:
    cmp x22, #9
    b.ne .Lm125_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_TypeError
    add x2, x2, :lo12:s_TypeError
    mov w3, #9
    call str_eq
    cbz w8, .Lm125_n
    mov w8, #43
    b es_lookup_builtin.ret
.Lm125_n:
    cmp x22, #10
    b.ne .Lm126_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_RangeError
    add x2, x2, :lo12:s_RangeError
    mov w3, #10
    call str_eq
    cbz w8, .Lm126_n
    mov w8, #44
    b es_lookup_builtin.ret
.Lm126_n:
    cmp x22, #11
    b.ne .Lm127_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_SyntaxError
    add x2, x2, :lo12:s_SyntaxError
    mov w3, #11
    call str_eq
    cbz w8, .Lm127_n
    mov w8, #45
    b es_lookup_builtin.ret
.Lm127_n:
    cmp x22, #14
    b.ne .Lm128_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_ReferenceError
    add x2, x2, :lo12:s_ReferenceError
    mov w3, #14
    call str_eq
    cbz w8, .Lm128_n
    mov w8, #46
    b es_lookup_builtin.ret
.Lm128_n:
    cmp x22, #6
    b.ne .Lm129_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_String
    add x2, x2, :lo12:s_String
    mov w3, #6
    call str_eq
    cbz w8, .Lm129_n
    mov w8, #47
    b es_lookup_builtin.ret
.Lm129_n:
    cmp x22, #6
    b.ne .Lm130_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Number
    add x2, x2, :lo12:s_Number
    mov w3, #6
    call str_eq
    cbz w8, .Lm130_n
    mov w8, #48
    b es_lookup_builtin.ret
.Lm130_n:
    cmp x22, #7
    b.ne .Lm131_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Boolean
    add x2, x2, :lo12:s_Boolean
    mov w3, #7
    call str_eq
    cbz w8, .Lm131_n
    mov w8, #49
    b es_lookup_builtin.ret
.Lm131_n:
    cmp x22, #8
    b.ne .Lm132_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Function
    add x2, x2, :lo12:s_Function
    mov w3, #8
    call str_eq
    cbz w8, .Lm132_n
    mov w8, #50
    b es_lookup_builtin.ret
.Lm132_n:
    cmp x22, #4
    b.ne .Lm133_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Date
    add x2, x2, :lo12:s_Date
    mov w3, #4
    call str_eq
    cbz w8, .Lm133_n
    mov w8, #51
    b es_lookup_builtin.ret
.Lm133_n:
    cmp x22, #11
    b.ne .Lm134_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_performance
    add x2, x2, :lo12:s_performance
    mov w3, #11
    call str_eq
    cbz w8, .Lm134_n
    mov w8, #52
    b es_lookup_builtin.ret
.Lm134_n:
    cmp x22, #14
    b.ne .Lm135_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_MessageChannel
    add x2, x2, :lo12:s_MessageChannel
    mov w3, #14
    call str_eq
    cbz w8, .Lm135_n
    mov w8, #53
    b es_lookup_builtin.ret
.Lm135_n:
    cmp x22, #15
    b.ne .Lm136_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_AbortController
    add x2, x2, :lo12:s_AbortController
    mov w3, #15
    call str_eq
    cbz w8, .Lm136_n
    mov w8, #54
    b es_lookup_builtin.ret
.Lm136_n:
    cmp x22, #7
    b.ne .Lm137_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Headers
    add x2, x2, :lo12:s_Headers
    mov w3, #7
    call str_eq
    cbz w8, .Lm137_n
    mov w8, #55
    b es_lookup_builtin.ret
.Lm137_n:
    cmp x22, #8
    b.ne .Lm138_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Response
    add x2, x2, :lo12:s_Response
    mov w3, #8
    call str_eq
    cbz w8, .Lm138_n
    mov w8, #56
    b es_lookup_builtin.ret
.Lm138_n:
    cmp x22, #14
    b.ne .Lm139_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_XMLHttpRequest
    add x2, x2, :lo12:s_XMLHttpRequest
    mov w3, #14
    call str_eq
    cbz w8, .Lm139_n
    mov w8, #57
    b es_lookup_builtin.ret
.Lm139_n:
    cmp x22, #5
    b.ne .Lm140_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Event
    add x2, x2, :lo12:s_Event
    mov w3, #5
    call str_eq
    cbz w8, .Lm140_n
    mov w8, #58
    b es_lookup_builtin.ret
.Lm140_n:
    cmp x22, #11
    b.ne .Lm141_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_CustomEvent
    add x2, x2, :lo12:s_CustomEvent
    mov w3, #11
    call str_eq
    cbz w8, .Lm141_n
    mov w8, #59
    b es_lookup_builtin.ret
.Lm141_n:
    cmp x22, #7
    b.ne .Lm142_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_history
    add x2, x2, :lo12:s_history
    mov w3, #7
    call str_eq
    cbz w8, .Lm142_n
    mov w8, #60
    b es_lookup_builtin.ret
.Lm142_n:
    cmp x22, #8
    b.ne .Lm143_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_location
    add x2, x2, :lo12:s_location
    mov w3, #8
    call str_eq
    cbz w8, .Lm143_n
    mov w8, #61
    b es_lookup_builtin.ret
.Lm143_n:
    cmp x22, #14
    b.ne .Lm144_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_sessionStorage
    add x2, x2, :lo12:s_sessionStorage
    mov w3, #14
    call str_eq
    cbz w8, .Lm144_n
    mov w8, #62
    b es_lookup_builtin.ret
.Lm144_n:
    cmp x22, #9
    b.ne .Lm145_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_navigator
    add x2, x2, :lo12:s_navigator
    mov w3, #9
    call str_eq
    cbz w8, .Lm145_n
    mov w8, #63
    b es_lookup_builtin.ret
.Lm145_n:
    cmp x22, #6
    b.ne .Lm146_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_caches
    add x2, x2, :lo12:s_caches
    mov w3, #6
    call str_eq
    cbz w8, .Lm146_n
    mov w8, #65
    b es_lookup_builtin.ret
.Lm146_n:
    cmp x22, #9
    b.ne .Lm147_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_indexedDB
    add x2, x2, :lo12:s_indexedDB
    mov w3, #9
    call str_eq
    cbz w8, .Lm147_n
    mov w8, #66
    b es_lookup_builtin.ret
.Lm147_n:
    cmp x22, #17
    b.ne .Lm148_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_RTCPeerConn
    add x2, x2, :lo12:s_RTCPeerConn
    mov w3, #17
    call str_eq
    cbz w8, .Lm148_n
    mov w8, #67
    b es_lookup_builtin.ret
.Lm148_n:
    cmp x22, #14
    b.ne .Lm149_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_queueMicrotask
    add x2, x2, :lo12:s_queueMicrotask
    mov w3, #14
    call str_eq
    cbz w8, .Lm149_n
    mov w8, #69
    b es_lookup_builtin.ret
.Lm149_n:
    cmp x22, #11
    b.ne .Lm150_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_setInterval
    add x2, x2, :lo12:s_setInterval
    mov w3, #11
    call str_eq
    cbz w8, .Lm150_n
    mov w8, #70
    b es_lookup_builtin.ret
.Lm150_n:
    cmp x22, #13
    b.ne .Lm151_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_clearInterval
    add x2, x2, :lo12:s_clearInterval
    mov w3, #13
    call str_eq
    cbz w8, .Lm151_n
    mov w8, #71
    b es_lookup_builtin.ret
.Lm151_n:
    cmp x22, #12
    b.ne .Lm152_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_clearTimeout
    add x2, x2, :lo12:s_clearTimeout
    mov w3, #12
    call str_eq
    cbz w8, .Lm152_n
    mov w8, #72
    b es_lookup_builtin.ret
.Lm152_n:
    cmp x22, #20
    b.ne .Lm153_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_cancelRAF
    add x2, x2, :lo12:s_cancelRAF
    mov w3, #20
    call str_eq
    cbz w8, .Lm153_n
    mov w8, #73
    b es_lookup_builtin.ret
.Lm153_n:
    cmp x22, #5
    b.ne .Lm154_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_isNaN
    add x2, x2, :lo12:s_isNaN
    mov w3, #5
    call str_eq
    cbz w8, .Lm154_n
    mov w8, #74
    b es_lookup_builtin.ret
.Lm154_n:
    cmp x22, #8
    b.ne .Lm155_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_isFinite
    add x2, x2, :lo12:s_isFinite
    mov w3, #8
    call str_eq
    cbz w8, .Lm155_n
    mov w8, #75
    b es_lookup_builtin.ret
.Lm155_n:
    cmp x22, #18
    b.ne .Lm156_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_encURIC
    add x2, x2, :lo12:s_encURIC
    mov w3, #18
    call str_eq
    cbz w8, .Lm156_n
    mov w8, #76
    b es_lookup_builtin.ret
.Lm156_n:
    cmp x22, #18
    b.ne .Lm157_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_decURIC
    add x2, x2, :lo12:s_decURIC
    mov w3, #18
    call str_eq
    cbz w8, .Lm157_n
    mov w8, #77
    b es_lookup_builtin.ret
.Lm157_n:
    cmp x22, #9
    b.ne .Lm158_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_encURI
    add x2, x2, :lo12:s_encURI
    mov w3, #9
    call str_eq
    cbz w8, .Lm158_n
    mov w8, #78
    b es_lookup_builtin.ret
.Lm158_n:
    cmp x22, #9
    b.ne .Lm159_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_decURI
    add x2, x2, :lo12:s_decURI
    mov w3, #9
    call str_eq
    cbz w8, .Lm159_n
    mov w8, #79
    b es_lookup_builtin.ret
.Lm159_n:
    cmp x22, #9
    b.ne .Lm160_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_DOMParser
    add x2, x2, :lo12:s_DOMParser
    mov w3, #9
    call str_eq
    cbz w8, .Lm160_n
    mov w8, #80
    b es_lookup_builtin.ret
.Lm160_n:
    cmp x22, #4
    b.ne .Lm161_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Node
    add x2, x2, :lo12:s_Node
    mov w3, #4
    call str_eq
    cbz w8, .Lm161_n
    mov w8, #81
    b es_lookup_builtin.ret
.Lm161_n:
    cmp x22, #7
    b.ne .Lm162_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Element
    add x2, x2, :lo12:s_Element
    mov w3, #7
    call str_eq
    cbz w8, .Lm162_n
    mov w8, #82
    b es_lookup_builtin.ret
.Lm162_n:
    cmp x22, #11
    b.ne .Lm163_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_HTMLElement
    add x2, x2, :lo12:s_HTMLElement
    mov w3, #11
    call str_eq
    cbz w8, .Lm163_n
    mov w8, #83
    b es_lookup_builtin.ret
.Lm163_n:
    cmp x22, #8
    b.ne .Lm164_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Document
    add x2, x2, :lo12:s_Document
    mov w3, #8
    call str_eq
    cbz w8, .Lm164_n
    mov w8, #84
    b es_lookup_builtin.ret
.Lm164_n:
    cmp x22, #6
    b.ne .Lm165_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_Window
    add x2, x2, :lo12:s_Window
    mov w3, #6
    call str_eq
    cbz w8, .Lm165_n
    mov w8, #85
    b es_lookup_builtin.ret
.Lm165_n:
    cmp x22, #11
    b.ne .Lm166_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_TextEncoder
    add x2, x2, :lo12:s_TextEncoder
    mov w3, #11
    call str_eq
    cbz w8, .Lm166_n
    mov w8, #86
    b es_lookup_builtin.ret
.Lm166_n:
    cmp x22, #11
    b.ne .Lm167_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_TextDecoder
    add x2, x2, :lo12:s_TextDecoder
    mov w3, #11
    call str_eq
    cbz w8, .Lm167_n
    mov w8, #87
    b es_lookup_builtin.ret
.Lm167_n:
    cmp x22, #16
    b.ne .Lm168_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_DocumentFragment
    add x2, x2, :lo12:s_DocumentFragment
    mov w3, #16
    call str_eq
    cbz w8, .Lm168_n
    mov w8, #88
    b es_lookup_builtin.ret
.Lm168_n:
    cmp x22, #10
    b.ne .Lm169_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_ShadowRoot
    add x2, x2, :lo12:s_ShadowRoot
    mov w3, #10
    call str_eq
    cbz w8, .Lm169_n
    mov w8, #89
    b es_lookup_builtin.ret
.Lm169_n:
    cmp x22, #3
    b.ne .Lm170_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_URL
    add x2, x2, :lo12:s_URL
    mov w3, #3
    call str_eq
    cbz w8, .Lm170_n
    mov w8, #28
    b es_lookup_builtin.ret
.Lm170_n:
    cmp x22, #8
    b.ne .Lm171_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_FormData
    add x2, x2, :lo12:s_FormData
    mov w3, #8
    call str_eq
    cbz w8, .Lm171_n
    mov w8, #30
    b es_lookup_builtin.ret
.Lm171_n:
    cmp x22, #6
    b.ne .Lm172_n
    mov x0, x21
    mov x1, x22
    adrp x2, s_chrome
    add x2, x2, :lo12:s_chrome
    mov w3, #6
    call str_eq
    cbz w8, .Lm172_n
    mov w8, #92
    b es_lookup_builtin.ret
.Lm172_n:
    cmp x22, #14
    b.ne .Lm173_n
    mov x0, x21
    mov x1, x22
    adrp x2, sv10_customElements
    add x2, x2, :lo12:sv10_customElements
    mov w3, #14
    call str_eq
    cbz w8, .Lm173_n
    mov w8, #97
    b es_lookup_builtin.ret
.Lm173_n:
    cmp x22, #11
    b.ne .Lm174_n
    mov x0, x21
    mov x1, x22
    adrp x2, sv10_MediaSource
    add x2, x2, :lo12:sv10_MediaSource
    mov w3, #11
    call str_eq
    cbz w8, .Lm174_n
    mov w8, #98
    b es_lookup_builtin.ret
.Lm174_n:
    cmp x22, #12
    b.ne .Lm175_n
    mov x0, x21
    mov x1, x22
    adrp x2, sv10_trustedTypes
    add x2, x2, :lo12:sv10_trustedTypes
    mov w3, #12
    call str_eq
    cbz w8, .Lm175_n
    mov w8, #99
    b es_lookup_builtin.ret
.Lm175_n:
    cmp x22, #14
    b.ne .Lm176_n
    mov x0, x21
    mov x1, x22
    adrp x2, sv10_ResizeObserver
    add x2, x2, :lo12:sv10_ResizeObserver
    mov w3, #14
    call str_eq
    cbz w8, .Lm176_n
    mov w8, #100
    b es_lookup_builtin.ret
.Lm176_n:
    cmp x22, #20
    b.ne .Lm177_n
    mov x0, x21
    mov x1, x22
    adrp x2, sv10_InterObserver
    add x2, x2, :lo12:sv10_InterObserver
    mov w3, #20
    call str_eq
    cbz w8, .Lm177_n
    mov w8, #101
    b es_lookup_builtin.ret
.Lm177_n:
    cmp x22, #15
    b.ne .Lm178_n
    mov x0, x21
    mov x1, x22
    adrp x2, sv10_structClone
    add x2, x2, :lo12:sv10_structClone
    mov w3, #15
    call str_eq
    cbz w8, .Lm178_n
    mov w8, #102
    b es_lookup_builtin.ret
.Lm178_n:
    cmp x22, #11
    b.ne .Lm179_n
    mov x0, x21
    mov x1, x22
    adrp x2, sv10_EventTarget
    add x2, x2, :lo12:sv10_EventTarget
    mov w3, #11
    call str_eq
    cbz w8, .Lm179_n
    mov w8, #103
    b es_lookup_builtin.ret
.Lm179_n:
    cmp x22, #11
    b.ne .Lm180_n
    mov x0, x21
    mov x1, x22
    adrp x2, sv10_AbortSignal
    add x2, x2, :lo12:sv10_AbortSignal
    mov w3, #11
    call str_eq
    cbz w8, .Lm180_n
    mov w8, #104
    b es_lookup_builtin.ret
.Lm180_n:

    mov w8, #0
es_lookup_builtin.ret:
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// es_get_obj_prop(rdi=vm, rsi=pf_obj, rdx=name_ptr, rcx=name_len, r8=out_val) -> eax=1/0
// Handles .prototype on built-in ctors, Symbol.*, location.*, history.*,
// navigator.*, Number.*, Math.*, dataset.*, sessionStorage.length
// ============================================================================
es_get_obj_prop:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1    // pf_obj (JsVal*)
    mov x22, x2    // name_ptr
    mov x23, x3    // name_len
    mov x24, x4    // out_val

    ldr x8, [x21, #8]    // mov rax, [r12 + VAL_DATA]

// Check ".prototype" on built-in constructors
    cmp x23, #9
    b.ne es_get_obj_prop.not_proto
    mov x0, x22
    mov x1, x23
    adrp x2, s_prototype
    add x2, x2, :lo12:s_prototype
    mov w3, #9
    str x8, [x28, #-8]!
    call str_eq
    ldr x3, [x28], #8
    cmp w8, #0
    mov x8, x3
    b.eq es_get_obj_prop.not_proto

    cmp x8, #34    // cmp rax, OBJ_OBJECT_NS
    b.eq es_get_obj_prop.gp_obj
    cmp x8, #35    // cmp rax, OBJ_ARRAY_NS
    b.eq es_get_obj_prop.gp_arr
    cmp x8, #47    // cmp rax, OBJ_STRING_CTOR
    b.eq es_get_obj_prop.gp_str
    cmp x8, #50    // cmp rax, OBJ_FUNCTION_CTOR
    b.eq es_get_obj_prop.gp_fn
    cmp x8, #48    // cmp rax, OBJ_NUMBER_CTOR
    b.eq es_get_obj_prop.gp_num
    cmp x8, #42    // cmp rax, OBJ_ERROR_CTOR
    b.eq es_get_obj_prop.gp_err
    cmp x8, #43    // cmp rax, OBJ_TYPEERROR_CTOR
    b.eq es_get_obj_prop.gp_err
    cmp x8, #44    // cmp rax, OBJ_RANGEERROR_CTOR
    b.eq es_get_obj_prop.gp_err
    cmp x8, #45    // cmp rax, OBJ_SYNTAXERR_CTOR
    b.eq es_get_obj_prop.gp_err
    cmp x8, #46    // cmp rax, OBJ_REFERROR_CTOR
    b.eq es_get_obj_prop.gp_err
    cmp x8, #58    // cmp rax, OBJ_EVENT_CTOR
    b.eq es_get_obj_prop.gp_evt
    cmp x8, #81    // cmp rax, OBJ_NODE_CTOR
    b.eq es_get_obj_prop.gp_node
    cmp x8, #82    // cmp rax, OBJ_ELEMENT_CTOR
    b.eq es_get_obj_prop.gp_node
    cmp x8, #83    // cmp rax, OBJ_HTMLEL_CTOR
    b.eq es_get_obj_prop.gp_node
    cmp x8, #21    // cmp rax, OBJ_PROMISE_CTOR
    b.eq es_get_obj_prop.gp_prom
    cmp x8, #22    // cmp rax, OBJ_MAP_CTOR
    b.eq es_get_obj_prop.gp_map
    cmp x8, #23    // cmp rax, OBJ_SET_CTOR
    b.eq es_get_obj_prop.gp_set
    cmp x8, #27    // cmp rax, OBJ_REGEXP_CTOR
    b.eq es_get_obj_prop.gp_regexp
    b es_get_obj_prop.not_proto

es_get_obj_prop.gp_prom:
    adrp x16, g_proto_prom
    ldr w8, [x16, :lo12:g_proto_prom]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_map:
    adrp x16, g_proto_map
    ldr w8, [x16, :lo12:g_proto_map]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_set:
    adrp x16, g_proto_set
    ldr w8, [x16, :lo12:g_proto_set]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_regexp:
    adrp x16, g_proto_regexp
    ldr w8, [x16, :lo12:g_proto_regexp]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_obj:
    ldr w8, [x19, #376]    // .gp_obj:  mov eax, [rbx + VM_PROTO_OBJ]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_arr:
    ldr w8, [x19, #380]    // .gp_arr:  mov eax, [rbx + VM_PROTO_ARR]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_str:
    ldr w8, [x19, #384]    // .gp_str:  mov eax, [rbx + VM_PROTO_STR]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_fn:
    ldr w8, [x19, #388]    // .gp_fn:   mov eax, [rbx + VM_PROTO_FN]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_num:
    ldr w8, [x19, #392]    // .gp_num:  mov eax, [rbx + VM_PROTO_NUM]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_err:
    ldr w8, [x19, #396]    // .gp_err:  mov eax, [rbx + VM_PROTO_ERR]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_evt:
    ldr w8, [x19, #400]    // .gp_evt:  mov eax, [rbx + VM_PROTO_EVT]
    b es_get_obj_prop.gp_ret
es_get_obj_prop.gp_node:
    ldr w8, [x19, #404]    // .gp_node: mov eax, [rbx + VM_PROTO_NODE]
es_get_obj_prop.gp_ret:
    mov w14, #8    // mov dword [r15 + VAL_TYPE], JVT_HOBJ
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str xzr, [x24, #16]    // mov qword [r15 + VAL_LEN], 0
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.not_proto:
// Check ".name" on built-in constructors (required by assert.throws & ES spec!)
    cmp x23, #4
    b.ne es_get_obj_prop.not_name_prop
    mov x0, x22
    mov x1, x23
    adrp x2, s_name
    add x2, x2, :lo12:s_name
    mov w3, #4
    str x8, [x28, #-8]!
    call str_eq
    ldr x3, [x28], #8
    cmp w8, #0
    mov x8, x3
    b.eq es_get_obj_prop.not_name_prop
    cmp x8, #42    // cmp rax, OBJ_ERROR_CTOR
    b.eq es_get_obj_prop.gn_err
    cmp x8, #43    // cmp rax, OBJ_TYPEERROR_CTOR
    b.eq es_get_obj_prop.gn_terr
    cmp x8, #44    // cmp rax, OBJ_RANGEERROR_CTOR
    b.eq es_get_obj_prop.gn_rerr
    cmp x8, #45    // cmp rax, OBJ_SYNTAXERR_CTOR
    b.eq es_get_obj_prop.gn_serr
    cmp x8, #46    // cmp rax, OBJ_REFERROR_CTOR
    b.eq es_get_obj_prop.gn_referr
    cmp x8, #34    // cmp rax, OBJ_OBJECT_NS
    b.eq es_get_obj_prop.gn_obj
    cmp x8, #35    // cmp rax, OBJ_ARRAY_NS
    b.eq es_get_obj_prop.gn_arr
    cmp x8, #47    // cmp rax, OBJ_STRING_CTOR
    b.eq es_get_obj_prop.gn_str
    cmp x8, #48    // cmp rax, OBJ_NUMBER_CTOR
    b.eq es_get_obj_prop.gn_num
    cmp x8, #49    // cmp rax, OBJ_BOOLEAN_CTOR
    b.eq es_get_obj_prop.gn_bool
    cmp x8, #50    // cmp rax, OBJ_FUNCTION_CTOR
    b.eq es_get_obj_prop.gn_fn
    cmp x8, #22    // cmp rax, OBJ_MAP_CTOR
    b.eq es_get_obj_prop.gn_map
    cmp x8, #23    // cmp rax, OBJ_SET_CTOR
    b.eq es_get_obj_prop.gn_set
    cmp x8, #21    // cmp rax, OBJ_PROMISE_CTOR
    b.eq es_get_obj_prop.gn_prom
    cmp x8, #36    // cmp rax, OBJ_SYMBOL_CTOR
    b.eq es_get_obj_prop.gn_sym
    cmp x8, #27    // cmp rax, OBJ_REGEXP_CTOR
    b.eq es_get_obj_prop.gn_re
    cmp x8, #37    // cmp rax, OBJ_PROXY_CTOR
    b.eq es_get_obj_prop.gn_px
    b es_get_obj_prop.not_name_prop
es_get_obj_prop.gn_err:
    adrp x8, s_Error
    add x8, x8, :lo12:s_Error
    mov w3, #5
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_terr:
    adrp x8, s_TypeError
    add x8, x8, :lo12:s_TypeError
    mov w3, #9
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_rerr:
    adrp x8, s_RangeError
    add x8, x8, :lo12:s_RangeError
    mov w3, #10
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_serr:
    adrp x8, s_SyntaxError
    add x8, x8, :lo12:s_SyntaxError
    mov w3, #11
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_referr:
    adrp x8, s_ReferenceError
    add x8, x8, :lo12:s_ReferenceError
    mov w3, #14
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_obj:
    adrp x8, s_Object
    add x8, x8, :lo12:s_Object
    mov w3, #6
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_arr:
    adrp x8, s_Array
    add x8, x8, :lo12:s_Array
    mov w3, #5
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_str:
    adrp x8, s_String
    add x8, x8, :lo12:s_String
    mov w3, #6
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_num:
    adrp x8, s_Number
    add x8, x8, :lo12:s_Number
    mov w3, #6
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_bool:
    adrp x8, s_Boolean
    add x8, x8, :lo12:s_Boolean
    mov w3, #7
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_fn:
    adrp x8, s_Function
    add x8, x8, :lo12:s_Function
    mov w3, #8
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_map:
    adrp x8, s_Map
    add x8, x8, :lo12:s_Map
    mov w3, #3
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_set:
    adrp x8, s_Set
    add x8, x8, :lo12:s_Set
    mov w3, #3
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_prom:
    adrp x8, s_Promise
    add x8, x8, :lo12:s_Promise
    mov w3, #7
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_sym:
    adrp x8, s_Symbol
    add x8, x8, :lo12:s_Symbol
    mov w3, #6
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_re:
    adrp x8, s_RegExp
    add x8, x8, :lo12:s_RegExp
    mov w3, #6
    b es_get_obj_prop.ret_str
es_get_obj_prop.gn_px:
    adrp x8, s_Proxy
    add x8, x8, :lo12:s_Proxy
    mov w3, #5
    b es_get_obj_prop.ret_str

es_get_obj_prop.not_name_prop:
    cmp x8, #34    // cmp rax, OBJ_OBJECT_NS
    b.eq es_get_obj_prop.p_object_ns
    cmp x8, #35    // cmp rax, OBJ_ARRAY_NS
    b.eq es_get_obj_prop.p_array_ns
    cmp x8, #21    // cmp rax, OBJ_PROMISE_CTOR
    b.eq es_get_obj_prop.p_promise_ns
    cmp x8, #6    // cmp rax, OBJ_JSON
    b.eq es_get_obj_prop.p_json_ns
    cmp x8, #52    // cmp rax, OBJ_PERF_NS
    b.eq es_get_obj_prop.p_perf_ns
    cmp x8, #51    // cmp rax, OBJ_DATE_CTOR
    b.eq es_get_obj_prop.p_date_ns
    cmp x8, #36    // cmp rax, OBJ_SYMBOL_CTOR
    b.eq es_get_obj_prop.p_symbol
    cmp x8, #61    // cmp rax, OBJ_LOCATION_NS
    b.eq es_get_obj_prop.p_location
    cmp x8, #60    // cmp rax, OBJ_HISTORY_NS
    b.eq es_get_obj_prop.p_history
    cmp x8, #63    // cmp rax, OBJ_NAVIGATOR_NS
    b.eq es_get_obj_prop.p_navigator
    cmp x8, #48    // cmp rax, OBJ_NUMBER_CTOR
    b.eq es_get_obj_prop.p_number
    cmp x8, #5    // cmp rax, OBJ_MATH
    b.eq es_get_obj_prop.p_math
    cmp x8, #62    // cmp rax, OBJ_SESSIONSTORAGE
    b.eq es_get_obj_prop.p_ss
    cmp x8, #68    // cmp rax, OBJ_DATASET
    b.eq es_get_obj_prop.p_dataset
    cmp x8, #81    // cmp rax, OBJ_NODE_CTOR
    b.eq es_get_obj_prop.p_node_const
    cmp x8, #91    // cmp rax, OBJ_NAVIGATOR_GPU
    b.eq es_get_obj_prop.p_nav_gpu
    cmp x8, #92    // cmp rax, OBJ_CHROME_NS
    b.eq es_get_obj_prop.p_chrome
    cmp x8, #93    // cmp rax, OBJ_CHROME_STORAGE
    b.eq es_get_obj_prop.p_chrome_storage
    cmp x8, #96    // cmp rax, OBJ_CHROME_RUNTIME
    b.eq es_get_obj_prop.p_chrome_runtime
    cmp x8, #99    // cmp rax, OBJ_TRUSTEDTYPES
    b.eq es_get_obj_prop.p_trustedtypes
    mov w8, #0
    b es_get_obj_prop.ret

es_get_obj_prop.p_trustedtypes:
    mov x0, x22
    mov x1, x23
    adrp x2, sv10_emptyHTML
    add x2, x2, :lo12:sv10_emptyHTML
    mov w3, #9
    call str_eq
    cbnz w8, es_get_obj_prop.ptt_empty
    mov x0, x22
    mov x1, x23
    adrp x2, sv10_emptyScript
    add x2, x2, :lo12:sv10_emptyScript
    mov w3, #11
    call str_eq
    cbnz w8, es_get_obj_prop.ptt_empty
    mov x0, x22
    mov x1, x23
    adrp x2, sv10_defaultPolicy
    add x2, x2, :lo12:sv10_defaultPolicy
    mov w3, #13
    call str_eq
    cbz w8, es_get_obj_prop.ret_zero_miss
    mov x0, x24
    call val_set_js_null
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.ptt_empty:
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    mov w3, #0
    b es_get_obj_prop.ret_str
es_get_obj_prop.ret_zero_miss:
    mov w8, #0
    b es_get_obj_prop.ret

es_get_obj_prop.p_object_ns:
    mov x0, x22
    mov x1, x23
    adrp x2, s_assign
    add x2, x2, :lo12:s_assign
    mov w3, #6
    call str_eq
    cbnz w8, es_get_obj_prop.pon_assign
    mov x0, x22
    mov x1, x23
    adrp x2, s_keys
    add x2, x2, :lo12:s_keys
    mov w3, #4
    call str_eq
    cbnz w8, es_get_obj_prop.pon_keys
    mov x0, x22
    mov x1, x23
    adrp x2, s_is
    add x2, x2, :lo12:s_is
    mov w3, #2
    call str_eq
    cbnz w8, es_get_obj_prop.pon_is
    mov x0, x22
    mov x1, x23
    adrp x2, s_create
    add x2, x2, :lo12:s_create
    mov w3, #6
    call str_eq
    cbnz w8, es_get_obj_prop.pon_create
    mov x0, x22
    mov x1, x23
    adrp x2, s_defineProperty
    add x2, x2, :lo12:s_defineProperty
    mov w3, #14
    call str_eq
    cbnz w8, es_get_obj_prop.pon_defprop
    mov x0, x22
    mov x1, x23
    adrp x2, s_freeze
    add x2, x2, :lo12:s_freeze
    mov w3, #6
    call str_eq
    cbnz w8, es_get_obj_prop.pon_freeze
    mov x0, x22
    mov x1, x23
    adrp x2, s_getPrototypeOf
    add x2, x2, :lo12:s_getPrototypeOf
    mov w3, #14
    call str_eq
    cbnz w8, es_get_obj_prop.pon_getp
    mov x0, x22
    mov x1, x23
    adrp x2, s_setPrototypeOf
    add x2, x2, :lo12:s_setPrototypeOf
    mov w3, #14
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w8, #42    // mov eax, NFN_OBJ_SETPROTO
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.pon_assign:
    mov w8, #32    // .pon_assign:  mov eax, NFN_OBJ_ASSIGN
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.pon_keys:
    mov w8, #33    // .pon_keys:    mov eax, NFN_OBJ_KEYS
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.pon_is:
    mov w8, #34    // .pon_is:      mov eax, NFN_OBJ_IS
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.pon_create:
    mov w8, #35    // .pon_create:  mov eax, NFN_OBJ_CREATE
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.pon_defprop:
    mov w8, #36    // .pon_defprop: mov eax, NFN_OBJ_DEFPROP
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.pon_freeze:
    mov w8, #40    // .pon_freeze:  mov eax, NFN_OBJ_FREEZE
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.pon_getp:
    mov w8, #41    // .pon_getp:    mov eax, NFN_OBJ_GETPROTO
    b es_get_obj_prop.ret_nfn

es_get_obj_prop.p_array_ns:
    mov x0, x22
    mov x1, x23
    adrp x2, s_isArray
    add x2, x2, :lo12:s_isArray
    mov w3, #7
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w8, #37    // mov eax, NFN_ARR_ISARRAY
    b es_get_obj_prop.ret_nfn

es_get_obj_prop.p_promise_ns:
    mov x0, x22
    mov x1, x23
    adrp x2, s_resolve
    add x2, x2, :lo12:s_resolve
    mov w3, #7
    call str_eq
    cbnz w8, es_get_obj_prop.ppn_res
    mov x0, x22
    mov x1, x23
    adrp x2, s_reject
    add x2, x2, :lo12:s_reject
    mov w3, #6
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w8, #57    // mov eax, NFN_PROM_REJECT
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.ppn_res:
    mov w8, #56    // mov eax, NFN_PROM_RESOLVE
    b es_get_obj_prop.ret_nfn

es_get_obj_prop.p_json_ns:
    mov x0, x22
    mov x1, x23
    adrp x2, s_parse
    add x2, x2, :lo12:s_parse
    mov w3, #5
    call str_eq
    cbnz w8, es_get_obj_prop.pjn_parse
    mov x0, x22
    mov x1, x23
    adrp x2, s_stringify
    add x2, x2, :lo12:s_stringify
    mov w3, #9
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w8, #61    // mov eax, NFN_JSON_STRINGIFY
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.pjn_parse:
    mov w8, #60    // mov eax, NFN_JSON_PARSE
    b es_get_obj_prop.ret_nfn

es_get_obj_prop.p_perf_ns:
    mov x0, x22
    mov x1, x23
    adrp x2, s_now
    add x2, x2, :lo12:s_now
    mov w3, #3
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w8, #38    // mov eax, NFN_PERF_NOW
    b es_get_obj_prop.ret_nfn

es_get_obj_prop.p_date_ns:
    mov x0, x22
    mov x1, x23
    adrp x2, s_now
    add x2, x2, :lo12:s_now
    mov w3, #3
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w8, #39    // mov eax, NFN_DATE_NOW
es_get_obj_prop.ret_nfn:
    mov w14, #18    // mov dword [r15 + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x24]
    str wzr, [x24, #4]    // mov dword [r15 + VAL_EXTRA], 0
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str xzr, [x24, #16]    // mov qword [r15 + VAL_LEN], 0
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_symbol:
    mov x0, x22
    mov x1, x23
    adrp x2, s_iterator
    add x2, x2, :lo12:s_iterator
    mov w3, #8
    call str_eq
    cbz w8, es_get_obj_prop.ps_tag
    mov w8, #1    // mov eax, SYM_ITERATOR
    b es_get_obj_prop.ps_ret
es_get_obj_prop.ps_tag:
    mov x0, x22
    mov x1, x23
    adrp x2, s_toStringTag
    add x2, x2, :lo12:s_toStringTag
    mov w3, #11
    call str_eq
    cbz w8, es_get_obj_prop.ps_inst
    mov w8, #2    // mov eax, SYM_TOSTRINGTAG
    b es_get_obj_prop.ps_ret
es_get_obj_prop.ps_inst:
    mov x0, x22
    mov x1, x23
    adrp x2, s_hasInstance
    add x2, x2, :lo12:s_hasInstance
    mov w3, #11
    call str_eq
    cbz w8, es_get_obj_prop.ps_prim
    mov w8, #3    // mov eax, SYM_HASINSTANCE
    b es_get_obj_prop.ps_ret
es_get_obj_prop.ps_prim:
    mov x0, x22
    mov x1, x23
    adrp x2, s_toPrimitive
    add x2, x2, :lo12:s_toPrimitive
    mov w3, #11
    call str_eq
    cbz w8, es_get_obj_prop.ps_for
    mov w8, #4    // mov eax, SYM_TOPRIMITIVE
    b es_get_obj_prop.ps_ret
es_get_obj_prop.ps_for:
    mov x0, x22
    mov x1, x23
    adrp x2, s_for
    add x2, x2, :lo12:s_for
    mov w3, #3
    call str_eq
    cbz w8, es_get_obj_prop.ps_keyfor
    mov w8, #58    // mov eax, NFN_SYM_FOR
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.ps_keyfor:
    mov x0, x22
    mov x1, x23
    adrp x2, s_keyFor
    add x2, x2, :lo12:s_keyFor
    mov w3, #6
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w8, #59    // mov eax, NFN_SYM_KEYFOR
    b es_get_obj_prop.ret_nfn
es_get_obj_prop.ps_ret:
    mov w14, #16    // mov dword [r15 + VAL_TYPE], JVT_SYMBOL
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str xzr, [x24, #16]    // mov qword [r15 + VAL_LEN], 0
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_location:
// Lazily sync g_loc_href from DOC_BASE_URL_PTR (set after js_vm_init!)
    mov x0, x19
    call es_sync_loc
// href, pathname, search, hash, origin, protocol, host, hostname
    adrp x4, g_loc_href
    add x4, x4, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w5, [x16, :lo12:g_loc_href_len]
    mov x0, x22
    mov x1, x23
    adrp x2, s_href
    add x2, x2, :lo12:s_href
    mov w3, #4
    call str_eq
    cbnz w8, es_get_obj_prop.loc_href
    mov x0, x22
    mov x1, x23
    adrp x2, s_pathname
    add x2, x2, :lo12:s_pathname
    mov w3, #8
    call str_eq
    cbnz w8, es_get_obj_prop.loc_path
    mov x0, x22
    mov x1, x23
    adrp x2, s_search
    add x2, x2, :lo12:s_search
    mov w3, #6
    call str_eq
    cbnz w8, es_get_obj_prop.loc_search
    mov x0, x22
    mov x1, x23
    adrp x2, s_hash
    add x2, x2, :lo12:s_hash
    mov w3, #4
    call str_eq
    cbnz w8, es_get_obj_prop.loc_hash
    mov x0, x22
    mov x1, x23
    adrp x2, s_origin
    add x2, x2, :lo12:s_origin
    mov w3, #6
    call str_eq
    cbnz w8, es_get_obj_prop.loc_origin
    mov x0, x22
    mov x1, x23
    adrp x2, s_protocol
    add x2, x2, :lo12:s_protocol
    mov w3, #8
    call str_eq
    cbnz w8, es_get_obj_prop.loc_proto
    mov x0, x22
    mov x1, x23
    adrp x2, s_hostname
    add x2, x2, :lo12:s_hostname
    mov w3, #8
    call str_eq
    cbnz w8, es_get_obj_prop.loc_host
    mov x0, x22
    mov x1, x23
    adrp x2, s_host
    add x2, x2, :lo12:s_host
    mov w3, #4
    call str_eq
    cbnz w8, es_get_obj_prop.loc_host
    b es_get_obj_prop.miss

es_get_obj_prop.loc_href:
    mov x0, x19
    adrp x1, g_loc_href
    add x1, x1, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w2, [x16, :lo12:g_loc_href_len]
    call vm_arena_strdup
    adrp x16, g_loc_href_len
    ldr w3, [x16, :lo12:g_loc_href_len]
    b es_get_obj_prop.ret_str
es_get_obj_prop.loc_proto:
    adrp x4, g_loc_href
    add x4, x4, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w5, [x16, :lo12:g_loc_href_len]
    mov w3, #0
es_get_obj_prop.lp_l:
    cmp w3, w5
    b.hs es_get_obj_prop.lp_def
    ldrb w14, [x4, x3]
    cmp w14, #58
    b.eq es_get_obj_prop.lp_f
    add w3, w3, #1
    b es_get_obj_prop.lp_l
es_get_obj_prop.lp_f:
    add w3, w3, #1
    mov x0, x19
    mov x1, x4
    mov x2, x3
    str x3, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    b es_get_obj_prop.ret_str
es_get_obj_prop.lp_def:
    adrp x8, s_http_proto
    add x8, x8, :lo12:s_http_proto
    mov w3, #5
    b es_get_obj_prop.ret_str
es_get_obj_prop.loc_origin:
    adrp x4, g_loc_href
    add x4, x4, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w5, [x16, :lo12:g_loc_href_len]
    mov w3, #0
// skip scheme://
es_get_obj_prop.lo_s:
    add w8, w3, #3
    cmp w8, w5
    b.hi es_get_obj_prop.loc_href
    ldrb w14, [x4, x3]
    cmp w14, #58
    b.ne es_get_obj_prop.lo_sn
    add x16, x4, x3
    ldrb w14, [x16, #1]
    cmp w14, #47
    b.ne es_get_obj_prop.lo_sn
    add x16, x4, x3
    ldrb w14, [x16, #2]
    cmp w14, #47
    b.eq es_get_obj_prop.lo_h
es_get_obj_prop.lo_sn:
    add w3, w3, #1
    b es_get_obj_prop.lo_s
es_get_obj_prop.lo_h:
    add w3, w3, #3
es_get_obj_prop.lo_hl:
    cmp w3, w5
    b.hs es_get_obj_prop.lo_done
    ldrb w14, [x4, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #47
    b.eq es_get_obj_prop.lo_done
    and w14, w8, #0xff
    cmp w14, #63
    b.eq es_get_obj_prop.lo_done
    and w14, w8, #0xff
    cmp w14, #35
    b.eq es_get_obj_prop.lo_done
    add w3, w3, #1
    b es_get_obj_prop.lo_hl
es_get_obj_prop.lo_done:
    mov x0, x19
    mov x1, x4
    mov x2, x3
    str x3, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    b es_get_obj_prop.ret_str
es_get_obj_prop.loc_host:
    adrp x4, g_loc_href
    add x4, x4, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w5, [x16, :lo12:g_loc_href_len]
    mov w3, #0
es_get_obj_prop.lh_s:
    add w8, w3, #3
    cmp w8, w5
    b.hi es_get_obj_prop.ret_empty
    ldrb w14, [x4, x3]
    cmp w14, #58
    b.ne es_get_obj_prop.lh_sn
    add x16, x4, x3
    ldrb w14, [x16, #1]
    cmp w14, #47
    b.ne es_get_obj_prop.lh_sn
    add x16, x4, x3
    ldrb w14, [x16, #2]
    cmp w14, #47
    b.eq es_get_obj_prop.lh_b
es_get_obj_prop.lh_sn:
    add w3, w3, #1
    b es_get_obj_prop.lh_s
es_get_obj_prop.lh_b:
    add w3, w3, #3
    mov w2, w3
es_get_obj_prop.lh_e:
    cmp w3, w5
    b.hs es_get_obj_prop.lh_d
    ldrb w14, [x4, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #47
    b.eq es_get_obj_prop.lh_d
    and w14, w8, #0xff
    cmp w14, #63
    b.eq es_get_obj_prop.lh_d
    and w14, w8, #0xff
    cmp w14, #35
    b.eq es_get_obj_prop.lh_d
    add w3, w3, #1
    b es_get_obj_prop.lh_e
es_get_obj_prop.lh_d:
    sub w3, w3, w2
    add x1, x4, x2
    mov x0, x19
    mov x2, x3
    str x3, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    b es_get_obj_prop.ret_str
es_get_obj_prop.loc_path:
    adrp x4, g_loc_href
    add x4, x4, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w5, [x16, :lo12:g_loc_href_len]
    mov w3, #0
es_get_obj_prop.lpa_s:
    add w8, w3, #3
    cmp w8, w5
    b.hi es_get_obj_prop.lpa_sl
    ldrb w14, [x4, x3]
    cmp w14, #58
    b.ne es_get_obj_prop.lpa_sn
    add x16, x4, x3
    ldrb w14, [x16, #1]
    cmp w14, #47
    b.ne es_get_obj_prop.lpa_sn
    add x16, x4, x3
    ldrb w14, [x16, #2]
    cmp w14, #47
    b.eq es_get_obj_prop.lpa_h
es_get_obj_prop.lpa_sn:
    add w3, w3, #1
    b es_get_obj_prop.lpa_s
es_get_obj_prop.lpa_h:
    add w3, w3, #3
es_get_obj_prop.lpa_f:
    cmp w3, w5
    b.hs es_get_obj_prop.lpa_sl
    ldrb w14, [x4, x3]
    cmp w14, #47
    b.eq es_get_obj_prop.lpa_b
    add w3, w3, #1
    b es_get_obj_prop.lpa_f
es_get_obj_prop.lpa_b:
    mov w2, w3
es_get_obj_prop.lpa_e:
    cmp w3, w5
    b.hs es_get_obj_prop.lpa_d
    ldrb w14, [x4, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #63
    b.eq es_get_obj_prop.lpa_d
    and w14, w8, #0xff
    cmp w14, #35
    b.eq es_get_obj_prop.lpa_d
    add w3, w3, #1
    b es_get_obj_prop.lpa_e
es_get_obj_prop.lpa_d:
    sub w3, w3, w2
    add x1, x4, x2
    mov x0, x19
    mov x2, x3
    str x3, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    b es_get_obj_prop.ret_str
es_get_obj_prop.lpa_sl:
    adrp x8, s_slash
    add x8, x8, :lo12:s_slash
    mov w3, #1
    b es_get_obj_prop.ret_str
es_get_obj_prop.loc_search:
    adrp x4, g_loc_href
    add x4, x4, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w5, [x16, :lo12:g_loc_href_len]
    mov w3, #0
es_get_obj_prop.ls_f:
    cmp w3, w5
    b.hs es_get_obj_prop.ret_empty
    ldrb w14, [x4, x3]
    cmp w14, #63
    b.eq es_get_obj_prop.ls_b
    ldrb w14, [x4, x3]
    cmp w14, #35
    b.eq es_get_obj_prop.ret_empty
    add w3, w3, #1
    b es_get_obj_prop.ls_f
es_get_obj_prop.ls_b:
    mov w2, w3
es_get_obj_prop.ls_e:
    cmp w3, w5
    b.hs es_get_obj_prop.ls_d
    ldrb w14, [x4, x3]
    cmp w14, #35
    b.eq es_get_obj_prop.ls_d
    add w3, w3, #1
    b es_get_obj_prop.ls_e
es_get_obj_prop.ls_d:
    sub w3, w3, w2
    add x1, x4, x2
    mov x0, x19
    mov x2, x3
    str x3, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    b es_get_obj_prop.ret_str
es_get_obj_prop.loc_hash:
    adrp x4, g_loc_href
    add x4, x4, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w5, [x16, :lo12:g_loc_href_len]
    mov w3, #0
es_get_obj_prop.lha_f:
    cmp w3, w5
    b.hs es_get_obj_prop.ret_empty
    ldrb w14, [x4, x3]
    cmp w14, #35
    b.eq es_get_obj_prop.lha_b
    add w3, w3, #1
    b es_get_obj_prop.lha_f
es_get_obj_prop.lha_b:
    mov w3, w5
    sub w3, w3, w8    // wait, recompute cleanly
    mov w2, #0
    mov w3, #0
es_get_obj_prop.lha_f2:
    cmp w3, w5
    b.hs es_get_obj_prop.ret_empty
    ldrb w14, [x4, x3]
    cmp w14, #35
    b.eq es_get_obj_prop.lha_d
    add w3, w3, #1
    b es_get_obj_prop.lha_f2
es_get_obj_prop.lha_d:
    mov w8, w5
    sub w8, w8, w3
    add x1, x4, x3
    mov x0, x19
    mov x2, x8
    str x8, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    b es_get_obj_prop.ret_str

es_get_obj_prop.p_history:
    mov x0, x22
    mov x1, x23
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbz w8, es_get_obj_prop.ph_st
    adrp x16, g_hist_len
    ldr w8, [x16, :lo12:g_hist_len]
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.ph_st:
    mov x0, x22
    mov x1, x23
    adrp x2, s_state
    add x2, x2, :lo12:s_state
    mov w3, #5
    call str_eq
    cbz w8, es_get_obj_prop.miss
    adrp x16, g_hist_state_len
    ldr w2, [x16, :lo12:g_hist_state_len]
    cbz w2, es_get_obj_prop.ph_null
    mov x0, x19
    adrp x1, g_hist_state_str
    add x1, x1, :lo12:g_hist_state_str
    mov x3, x24
    call json_parse_str
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.ph_null:
    mov x0, x24
    call val_set_js_null
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_navigator:
    mov x0, x22
    mov x1, x23
    adrp x2, s_userAgent
    add x2, x2, :lo12:s_userAgent
    mov w3, #9
    call str_eq
    cbz w8, es_get_obj_prop.pn_lang
    adrp x8, s_ua_val
    add x8, x8, :lo12:s_ua_val
    mov w3, #39
    b es_get_obj_prop.ret_str
es_get_obj_prop.pn_lang:
    mov x0, x22
    mov x1, x23
    adrp x2, s_language
    add x2, x2, :lo12:s_language
    mov w3, #8
    call str_eq
    cbz w8, es_get_obj_prop.pn_plat
    adrp x8, s_lang_val
    add x8, x8, :lo12:s_lang_val
    mov w3, #5
    b es_get_obj_prop.ret_str
es_get_obj_prop.pn_plat:
    mov x0, x22
    mov x1, x23
    adrp x2, s_platform
    add x2, x2, :lo12:s_platform
    mov w3, #8
    call str_eq
    cbz w8, es_get_obj_prop.pn_sw
    adrp x8, s_plat_val
    add x8, x8, :lo12:s_plat_val
    mov w3, #12
    b es_get_obj_prop.ret_str
es_get_obj_prop.pn_sw:
    mov x0, x22
    mov x1, x23
    adrp x2, s_serviceWorker
    add x2, x2, :lo12:s_serviceWorker
    mov w3, #13
    call str_eq
    cbz w8, es_get_obj_prop.pn_gpu
    mov w14, #6    // mov dword [r15 + VAL_TYPE], JVT_OBJ
    str w14, [x24]
    mov x14, #64    // mov qword [r15 + VAL_DATA], OBJ_SERVICEWORKER
    str x14, [x24, #8]
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pn_gpu:
    mov x0, x22
    mov x1, x23
    adrp x2, s_gpu
    add x2, x2, :lo12:s_gpu
    mov w3, #3
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w14, #6    // mov dword [r15 + VAL_TYPE], JVT_OBJ
    str w14, [x24]
    mov x14, #91    // mov qword [r15 + VAL_DATA], OBJ_NAVIGATOR_GPU
    str x14, [x24, #8]
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_nav_gpu:
    mov x0, x22
    mov x1, x23
    adrp x2, s_hasAVX2
    add x2, x2, :lo12:s_hasAVX2
    mov w3, #7
    call str_eq
    cbz w8, es_get_obj_prop.miss
    call webgpu_has_avx2
    mov w14, #3    // mov dword [r15 + VAL_TYPE], JVT_BOOL
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_chrome:
    mov x0, x22
    mov x1, x23
    adrp x2, s_storage_k
    add x2, x2, :lo12:s_storage_k
    mov w3, #7
    call str_eq
    cbz w8, es_get_obj_prop.pch_rt
    mov w14, #6    // mov dword [r15 + VAL_TYPE], JVT_OBJ
    str w14, [x24]
    mov x14, #93    // mov qword [r15 + VAL_DATA], OBJ_CHROME_STORAGE
    str x14, [x24, #8]
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pch_rt:
    mov x0, x22
    mov x1, x23
    adrp x2, s_runtime_k
    add x2, x2, :lo12:s_runtime_k
    mov w3, #7
    call str_eq
    cbz w8, es_get_obj_prop.pch_dnr
    mov w14, #6    // mov dword [r15 + VAL_TYPE], JVT_OBJ
    str w14, [x24]
    mov x14, #96    // mov qword [r15 + VAL_DATA], OBJ_CHROME_RUNTIME
    str x14, [x24, #8]
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pch_dnr:
    mov x0, x22
    mov x1, x23
    adrp x2, s_dnr_k
    add x2, x2, :lo12:s_dnr_k
    mov w3, #21
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w14, #6    // mov dword [r15 + VAL_TYPE], JVT_OBJ
    str w14, [x24]
    mov x14, #95    // mov qword [r15 + VAL_DATA], OBJ_CHROME_DNR
    str x14, [x24, #8]
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_chrome_storage:
    mov x0, x22
    mov x1, x23
    adrp x2, s_local_k
    add x2, x2, :lo12:s_local_k
    mov w3, #5
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w14, #6    // mov dword [r15 + VAL_TYPE], JVT_OBJ
    str w14, [x24]
    mov x14, #94    // mov qword [r15 + VAL_DATA], OBJ_CHROME_LOCAL
    str x14, [x24, #8]
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_chrome_runtime:
    mov x0, x22
    mov x1, x23
    adrp x2, s_id_key
    add x2, x2, :lo12:s_id_key
    mov w3, #2
    call str_eq
    cbz w8, es_get_obj_prop.miss
    adrp x8, s_ext_id_val
    add x8, x8, :lo12:s_ext_id_val
    mov w3, #14
    b es_get_obj_prop.ret_str

es_get_obj_prop.p_number:
    mov x0, x22
    mov x1, x23
    adrp x2, s_MAX_SAFE_INT
    add x2, x2, :lo12:s_MAX_SAFE_INT
    mov w3, #16
    call str_eq
    cbz w8, es_get_obj_prop.pnum_min
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    mov x8, #0x1fffffffffffff
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pnum_min:
    mov x0, x22
    mov x1, x23
    adrp x2, s_MIN_SAFE_INT
    add x2, x2, :lo12:s_MIN_SAFE_INT
    mov w3, #16
    call str_eq
    cbz w8, es_get_obj_prop.pnum_nan
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    mov x8, #0xffe0000000000001
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pnum_nan:
    mov x0, x22
    mov x1, x23
    adrp x2, s_NaN
    add x2, x2, :lo12:s_NaN
    mov w3, #3
    call str_eq
    cbz w8, es_get_obj_prop.pnum_inf
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    adrp x16, es_f64_nan
    ldr x8, [x16, :lo12:es_f64_nan]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pnum_inf:
    mov x0, x22
    mov x1, x23
    adrp x2, s_POS_INF
    add x2, x2, :lo12:s_POS_INF
    mov w3, #17
    call str_eq
    cbz w8, es_get_obj_prop.pnum_ninf
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    adrp x16, es_f64_inf
    ldr x8, [x16, :lo12:es_f64_inf]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pnum_ninf:
    mov x0, x22
    mov x1, x23
    adrp x2, s_NEG_INF
    add x2, x2, :lo12:s_NEG_INF
    mov w3, #17
    call str_eq
    cbz w8, es_get_obj_prop.pnum_maxv
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    adrp x16, es_f64_neg_inf
    ldr x8, [x16, :lo12:es_f64_neg_inf]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pnum_maxv:
    mov x0, x22
    mov x1, x23
    adrp x2, s_MAX_VALUE
    add x2, x2, :lo12:s_MAX_VALUE
    mov w3, #9
    call str_eq
    cbz w8, es_get_obj_prop.pnum_minv
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    adrp x16, es_f64_max_val
    ldr x8, [x16, :lo12:es_f64_max_val]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pnum_minv:
    mov x0, x22
    mov x1, x23
    adrp x2, s_MIN_VALUE
    add x2, x2, :lo12:s_MIN_VALUE
    mov w3, #9
    call str_eq
    cbz w8, es_get_obj_prop.pnum_eps
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    adrp x16, es_f64_min_val
    ldr x8, [x16, :lo12:es_f64_min_val]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.pnum_eps:
    mov x0, x22
    mov x1, x23
    adrp x2, s_EPSILON
    add x2, x2, :lo12:s_EPSILON
    mov w3, #7
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    adrp x16, es_f64_epsilon
    ldr x8, [x16, :lo12:es_f64_epsilon]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_math:
    mov x0, x22
    mov x1, x23
    adrp x2, s_E
    add x2, x2, :lo12:s_E
    mov w3, #1
    call str_eq
    cbz w8, es_get_obj_prop.pm_ln2
    adrp x16, es_f64_e
    ldr x8, [x16, :lo12:es_f64_e]
    b es_get_obj_prop.pm_ret
es_get_obj_prop.pm_ln2:
    mov x0, x22
    mov x1, x23
    adrp x2, s_LN2
    add x2, x2, :lo12:s_LN2
    mov w3, #3
    call str_eq
    cbz w8, es_get_obj_prop.pm_s2
    adrp x16, es_f64_ln2
    ldr x8, [x16, :lo12:es_f64_ln2]
    b es_get_obj_prop.pm_ret
es_get_obj_prop.pm_s2:
    mov x0, x22
    mov x1, x23
    adrp x2, s_SQRT2
    add x2, x2, :lo12:s_SQRT2
    mov w3, #5
    call str_eq
    cbz w8, es_get_obj_prop.miss
    adrp x16, es_f64_sqrt2
    ldr x8, [x16, :lo12:es_f64_sqrt2]
es_get_obj_prop.pm_ret:
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_ss:
    mov x0, x22
    mov x1, x23
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbz w8, es_get_obj_prop.miss
    mov w8, #0
    mov w3, #0
    adrp x4, g_session_storage
    add x4, x4, :lo12:g_session_storage
es_get_obj_prop.ss_cl:
    cmp w3, #64    // cmp ecx, SS_MAX_ENTRIES
    b.hs es_get_obj_prop.ss_cd
    mov x13, #320    // imul rdx, rcx, SS_ENTRY_SIZE
    mul x2, x3, x13
    // cmp dword [r8 + rdx + SS_ACTIVE], 0
    ldr w14, [x4, x2]
    cbz w14, es_get_obj_prop.ss_cn
    add w8, w8, #1
es_get_obj_prop.ss_cn:
    add w3, w3, #1
    b es_get_obj_prop.ss_cl
es_get_obj_prop.ss_cd:
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_dataset:
    mov x0, x19
    ldr w1, [x21, #4]    // mov esi, [r12 + VAL_EXTRA]
    mov x2, x22
    mov x3, x23
    mov x4, x24
    call es_dataset_get
    mov w8, #1
    b es_get_obj_prop.ret

es_get_obj_prop.p_node_const:
// Node.ELEMENT_NODE=1, TEXT_NODE=3, COMMENT_NODE=8, DOCUMENT_NODE=9, DOCUMENT_FRAGMENT_NODE=11
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    mov w8, #1
    cmp x23, #12
    b.eq es_get_obj_prop.pnc_el
    cmp x23, #9
    b.eq es_get_obj_prop.pnc_tx
    cmp x23, #13
    b.eq es_get_obj_prop.pnc_doc
    cmp x23, #22
    b.eq es_get_obj_prop.pnc_fr
    b es_get_obj_prop.miss
es_get_obj_prop.pnc_el:
    mov x14, #1    // .pnc_el:  mov qword [r15 + VAL_DATA], 1
    str x14, [x24, #8]
    b es_get_obj_prop.ret
es_get_obj_prop.pnc_tx:
    mov x14, #3    // .pnc_tx:  mov qword [r15 + VAL_DATA], 3
    str x14, [x24, #8]
    b es_get_obj_prop.ret
es_get_obj_prop.pnc_doc:
    mov x14, #9    // .pnc_doc: mov qword [r15 + VAL_DATA], 9
    str x14, [x24, #8]
    b es_get_obj_prop.ret
es_get_obj_prop.pnc_fr:
    mov x14, #11    // .pnc_fr:  mov qword [r15 + VAL_DATA], 11
    str x14, [x24, #8]
    b es_get_obj_prop.ret

es_get_obj_prop.ret_empty:
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    mov w3, #0
es_get_obj_prop.ret_str:
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str x3, [x24, #16]    // mov [r15 + VAL_LEN], rcx
    mov w8, #1
    b es_get_obj_prop.ret
es_get_obj_prop.miss:
    mov w8, #0
es_get_obj_prop.ret:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// es_dataset_get(rdi=vm, esi=node_idx, rdx=camel_key, rcx=klen, r8=out_val)
// es_dataset_set(rdi=vm, esi=node_idx, rdx=camel_key, rcx=klen, r8=val_ptr)
// Converts camelCase <-> data-kebab-case
// ============================================================================
es_camel_to_data:
// rdi=out_buf (128B), rsi=camel_ptr, rdx=camel_len -> rax=out_len
    movz w14, #0x6164
    movk w14, #0x6174, lsl #16
    str w14, [x0]
    mov w14, #45
    strb w14, [x0, #4]
    mov w8, #5
    mov w3, #0
es_camel_to_data.l:
    cmp x3, x2
    b.hs es_camel_to_data.d
    cmp x8, #120
    b.hs es_camel_to_data.d
    ldrb w4, [x1, x3]
    and w14, w4, #0xff
    cmp w14, #65
    b.lo es_camel_to_data.em
    and w14, w4, #0xff
    cmp w14, #90
    b.hi es_camel_to_data.em
    mov w14, #45
    strb w14, [x0, x8]
    add x8, x8, #1
    add w14, w4, #32
    bfi x4, x14, #0, #8
es_camel_to_data.em:
    strb w4, [x0, x8]
    add x8, x8, #1
    add x3, x3, #1
    b es_camel_to_data.l
es_camel_to_data.d:
    strb wzr, [x0, x8]
    return

es_dataset_get:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #160    // [rsp..127]=attr_name, [rsp+128]=p, [rsp+136]=l
    mov x19, x0
    mov x21, x4
    str x1, [x28, #-8]!
    mov x0, x28
    add x0, x0, #8
    mov x1, x2
    mov x2, x3
    call es_camel_to_data
    ldr x1, [x28], #8
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov x2, x28
    mov x3, x8
    add x4, x28, #128
    add x5, x28, #136
    call dom_get_attr
    cbz w8, es_dataset_get.done
    mov w14, #2    // mov dword [r12 + VAL_TYPE], JVT_STR
    str w14, [x21]
    ldr x8, [x28, #128]
    str x8, [x21, #8]    // mov [r12 + VAL_DATA], rax
    ldr x8, [x28, #136]
    str x8, [x21, #16]    // mov [r12 + VAL_LEN], rax
es_dataset_get.done:
    add x28, x28, #160
    ldp x21, x19, [x28], #16
    return

es_dataset_set:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #160
    mov x19, x0
    mov w21, w1
    mov x22, x4
    mov x0, x28
    mov x1, x2
    mov x2, x3
    call es_camel_to_data
    str x8, [x28, #144]    // attr_len
    mov x0, x19
    mov x1, x22
    add x2, x28, #128
    add x3, x28, #136
    call val_to_str
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w21
    mov x2, x28
    ldr x3, [x28, #144]
    ldr x4, [x28, #128]
    ldr x5, [x28, #136]
    call dom_set_attr
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    add x28, x28, #160
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// es_style_method(rdi=vm, rsi=pf, rdx=out_val)
// Supports el.style.setProperty(k,v), removeProperty(k), getPropertyValue(k)
// ============================================================================
es_style_method:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #48
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_setProperty
    add x2, x2, :lo12:s_setProperty
    mov w3, #11
    call str_eq
    cbz w8, es_style_method.chk_gpv
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_style_method.done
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
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr w8, [x21, #388]    // mov eax, [r12 + PF_OBJ + VAL_EXTRA]
    sxtw x3, w8
    lsl x3, x3, #7
    ldr x0, [x4, #24]    // mov rdi, [r8 + DOC_NODES_PTR]
    add x0, x0, x3
    ldr x1, [x28]
    ldr x2, [x28, #8]
    ldr x3, [x28, #16]
    ldr x4, [x28, #24]
    call css_parse_inline_prop
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b es_style_method.done
es_style_method.chk_gpv:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_getPropVal
    add x2, x2, :lo12:s_getPropVal
    mov w3, #16
    call str_eq
    cbz w8, es_style_method.done
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
es_style_method.done:
    add x28, x28, #48
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// es_exec_ctor(rdi=vm, rsi=pf, rdx=out_val) -> eax = 1 handled, 0 not handled
// Handles Symbol, Proxy, WeakMap, WeakSet, BigInt, Error subclasses, String,
// Number, Boolean, Array, Object, Date, MessageChannel, AbortController,
// Headers, Response, XMLHttpRequest, Event, CustomEvent, RTCPeerConnection,
// queueMicrotask, setInterval, clearInterval, clearTimeout, isNaN, isFinite,
// encodeURIComponent, decodeURIComponent
// ============================================================================
es_exec_ctor:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #80
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x8, [x21, #392]    // mov rax, [r12 + PF_OBJ + VAL_DATA]

    cmp x8, #36    // cmp rax, OBJ_SYMBOL_CTOR
    b.eq es_exec_ctor.c_symbol
    cmp x8, #37    // cmp rax, OBJ_PROXY_CTOR
    b.eq es_exec_ctor.c_proxy
    cmp x8, #39    // cmp rax, OBJ_WEAKMAP_CTOR
    b.eq es_exec_ctor.c_weakmap
    cmp x8, #40    // cmp rax, OBJ_WEAKSET_CTOR
    b.eq es_exec_ctor.c_weakset
    cmp x8, #41    // cmp rax, OBJ_BIGINT_CTOR
    b.eq es_exec_ctor.c_bigint
    cmp x8, #42    // cmp rax, OBJ_ERROR_CTOR
    b.eq es_exec_ctor.c_err
    cmp x8, #43    // cmp rax, OBJ_TYPEERROR_CTOR
    b.eq es_exec_ctor.c_terr
    cmp x8, #44    // cmp rax, OBJ_RANGEERROR_CTOR
    b.eq es_exec_ctor.c_rerr
    cmp x8, #45    // cmp rax, OBJ_SYNTAXERR_CTOR
    b.eq es_exec_ctor.c_serr
    cmp x8, #46    // cmp rax, OBJ_REFERROR_CTOR
    b.eq es_exec_ctor.c_referr
    cmp x8, #47    // cmp rax, OBJ_STRING_CTOR
    b.eq es_exec_ctor.c_string
    cmp x8, #48    // cmp rax, OBJ_NUMBER_CTOR
    b.eq es_exec_ctor.c_number
    cmp x8, #49    // cmp rax, OBJ_BOOLEAN_CTOR
    b.eq es_exec_ctor.c_boolean
    cmp x8, #35    // cmp rax, OBJ_ARRAY_NS
    b.eq es_exec_ctor.c_array
    cmp x8, #34    // cmp rax, OBJ_OBJECT_NS
    b.eq es_exec_ctor.c_object
    cmp x8, #51    // cmp rax, OBJ_DATE_CTOR
    b.eq es_exec_ctor.c_date
    cmp x8, #53    // cmp rax, OBJ_MSGCHAN_CTOR
    b.eq es_exec_ctor.c_msgchan
    cmp x8, #54    // cmp rax, OBJ_ABORTCTRL_CTOR
    b.eq es_exec_ctor.c_abortctrl
    cmp x8, #55    // cmp rax, OBJ_HEADERS_CTOR
    b.eq es_exec_ctor.c_headers
    cmp x8, #56    // cmp rax, OBJ_RESPONSE_CTOR
    b.eq es_exec_ctor.c_response
    cmp x8, #57    // cmp rax, OBJ_XHR_CTOR
    b.eq es_exec_ctor.c_xhr
    cmp x8, #58    // cmp rax, OBJ_EVENT_CTOR
    b.eq es_exec_ctor.c_event
    cmp x8, #59    // cmp rax, OBJ_CUSTOMEV_CTOR
    b.eq es_exec_ctor.c_customev
    cmp x8, #67    // cmp rax, OBJ_RTCPC_CTOR
    b.eq es_exec_ctor.c_rtcpc
    cmp x8, #69    // cmp rax, OBJ_QUEUEMT_FN
    b.eq es_exec_ctor.c_queuemt
    cmp x8, #70    // cmp rax, OBJ_SETINTERVAL_FN
    b.eq es_exec_ctor.c_setinterval
    cmp x8, #71    // cmp rax, OBJ_CLEARINTERVAL_F
    b.eq es_exec_ctor.c_cleartimer
    cmp x8, #72    // cmp rax, OBJ_CLEARTIMEOUT_FN
    b.eq es_exec_ctor.c_cleartimer
    cmp x8, #73    // cmp rax, OBJ_CANCELRAF_FN
    b.eq es_exec_ctor.c_cancelraf
    cmp x8, #74    // cmp rax, OBJ_ISNAN_FN
    b.eq es_exec_ctor.c_isnan
    cmp x8, #75    // cmp rax, OBJ_ISFINITE_FN
    b.eq es_exec_ctor.c_isfinite
    cmp x8, #76    // cmp rax, OBJ_ENC_URIC_FN
    b.eq es_exec_ctor.c_enc_uri
    cmp x8, #77    // cmp rax, OBJ_DEC_URIC_FN
    b.eq es_exec_ctor.c_dec_uri
    cmp x8, #78    // cmp rax, OBJ_ENC_URI_FN
    b.eq es_exec_ctor.c_enc_uri
    cmp x8, #79    // cmp rax, OBJ_DEC_URI_FN
    b.eq es_exec_ctor.c_dec_uri
    cmp x8, #80    // cmp rax, OBJ_DOMPARSER_CTOR
    b.eq es_exec_ctor.c_domparser
    cmp x8, #88    // cmp rax, OBJ_DOCFRAG_CTOR
    b.eq es_exec_ctor.c_docfrag
    cmp x8, #86    // cmp rax, OBJ_TEXTENC_CTOR
    b.eq es_exec_ctor.c_textenc
    cmp x8, #87    // cmp rax, OBJ_TEXTDEC_CTOR
    b.eq es_exec_ctor.c_textdec
    cmp x8, #28    // cmp rax, OBJ_URL_CTOR
    b.eq es_exec_ctor.c_url
    cmp x8, #30    // cmp rax, OBJ_FORMDATA_CTOR
    b.eq es_exec_ctor.c_headers
    cmp x8, #98    // cmp rax, OBJ_MEDIASOURCE_CTOR
    b.eq es_exec_ctor.c_mediasource
    cmp x8, #100    // cmp rax, OBJ_RESIZEOBS_CTOR
    b.eq es_exec_ctor.c_resizeobs
    cmp x8, #101    // cmp rax, OBJ_INTEROBS_CTOR
    b.eq es_exec_ctor.c_interobs
    cmp x8, #102    // cmp rax, OBJ_STRUCTCLONE_FN
    b.eq es_exec_ctor.c_structclone
    cmp x8, #103    // cmp rax, OBJ_EVENTTARGET_CTOR
    b.eq es_exec_ctor.c_eventtarget
    mov w8, #0
    b es_exec_ctor.ret

es_exec_ctor.c_symbol:
    ldr w8, [x19, #408]    // mov eax, [rbx + VM_SYM_COUNT]
    cmp w8, #256    // cmp eax, VM_MAX_SYMS
    b.hs es_exec_ctor.handled
    mov w23, w8
    ldr w14, [x19, #408]    // inc dword [rbx + VM_SYM_COUNT]
    add w14, w14, #1
    str w14, [x19, #408]
    mov x13, #24    // imul rcx, r14, SYM_SIZE
    mul x3, x23, x13
    add x24, x19, x3    // lea r15, [rbx + VM_SYMS_OFF + rcx]
    add x24, x24, #4280320
    add x24, x24, #256
    str xzr, [x24]    // mov qword [r15 + SYM_DESC_PTR], 0
    str xzr, [x24, #8]    // mov qword [r15 + SYM_DESC_LEN], 0
    str wzr, [x24, #16]    // mov dword [r15 + SYM_IS_REG], 0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.csym_ret
    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbz w14, es_exec_ctor.csym_ret
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x8, [x28]
    str x8, [x24]    // mov [r15 + SYM_DESC_PTR], rax
    ldr x8, [x28, #8]
    str x8, [x24, #8]    // mov [r15 + SYM_DESC_LEN], rax
es_exec_ctor.csym_ret:
    add w23, w23, #1    // 1-based sym_id
    mov w14, #16    // mov dword [r13 + VAL_TYPE], JVT_SYMBOL
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_ctor.handled

es_exec_ctor.c_proxy:
// new Proxy(target, handler)
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_PROXY
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x10000
    str w14, [x16, #4]
    mov x14, #-1    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], -1
    add x16, x19, x3
    add x16, x16, #4288512
    str x14, [x16, #8]
    mov x14, #-1    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], -1
    add x16, x19, x3
    add x16, x16, #4288512
    str x14, [x16, #16]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ctor.cpr_ret
// Store target_id (or raw val in __target) and handler_id
    mov x0, x19
    mov w1, w23
    adrp x2, s_target
    add x2, x2, :lo12:s_target
    mov w3, #6
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ctor.cpr_h
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
es_exec_ctor.cpr_h:
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ctor.cpr_ret
    ldr w8, [x21, #32]    // mov eax, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    add x16, x16, #4288512
    str x8, [x16, #16]
es_exec_ctor.cpr_ret:
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_weakmap:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    mov w24, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_MAP | OBJF_WEAKMAP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    movz w13, #0x100
    movk w13, #0x2, lsl #16
    orr w14, w14, w13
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
    b es_exec_ctor.handled

es_exec_ctor.c_weakset:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_SET | OBJF_WEAKSET
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    movz w13, #0x200
    movk w13, #0x4, lsl #16
    orr w14, w14, w13
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_bigint:
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cbi_st
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
es_exec_ctor.cbi_st:
    mov w14, #17    // mov dword [r13 + VAL_TYPE], JVT_BIGINT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_ctor.handled

es_exec_ctor.c_err:
    adrp x23, s_Error
    add x23, x23, :lo12:s_Error
    mov w24, #5
    mov x14, #42    // mov qword [rsp + 56], OBJ_ERROR_CTOR
    str x14, [x28, #56]
    b es_exec_ctor.c_err_go
es_exec_ctor.c_terr:
    adrp x23, s_TypeError
    add x23, x23, :lo12:s_TypeError
    mov w24, #9
    mov x14, #43    // mov qword [rsp + 56], OBJ_TYPEERROR_CTOR
    str x14, [x28, #56]
    b es_exec_ctor.c_err_go
es_exec_ctor.c_rerr:
    adrp x23, s_RangeError
    add x23, x23, :lo12:s_RangeError
    mov w24, #10
    mov x14, #44    // mov qword [rsp + 56], OBJ_RANGEERROR_CTOR
    str x14, [x28, #56]
    b es_exec_ctor.c_err_go
es_exec_ctor.c_serr:
    adrp x23, s_SyntaxError
    add x23, x23, :lo12:s_SyntaxError
    mov w24, #11
    mov x14, #45    // mov qword [rsp + 56], OBJ_SYNTAXERR_CTOR
    str x14, [x28, #56]
    b es_exec_ctor.c_err_go
es_exec_ctor.c_referr:
    adrp x23, s_ReferenceError
    add x23, x23, :lo12:s_ReferenceError
    mov w24, #14
    mov x14, #46    // mov qword [rsp + 56], OBJ_REFERROR_CTOR
    str x14, [x28, #56]
es_exec_ctor.c_err_go:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    str w8, [x28, #48]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ERROR
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x100000
    str w14, [x16, #4]
// .name
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
    str x24, [x28, #16]    // mov [rsp + VAL_LEN], r15
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_name
    add x2, x2, :lo12:s_name
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
// .message
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cer_m
    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbz w14, es_exec_ctor.cer_m
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    ldr x8, [x28, #32]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #40]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
es_exec_ctor.cer_m:
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_message
    add x2, x2, :lo12:s_message
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
// .stack = name
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
    str x24, [x28, #16]    // mov [rsp + VAL_LEN], r15
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_stack
    add x2, x2, :lo12:s_stack
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
// __proto__ = Error.prototype
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr w8, [x19, #396]    // mov eax, [rbx + VM_PROTO_ERR]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
// .constructor = ctor OBJ_*
    mov w14, #6    // mov dword [rsp + VAL_TYPE], JVT_OBJ
    str w14, [x28]
    ldr x8, [x28, #56]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_constructor
    add x2, x2, :lo12:s_constructor
    mov w3, #11
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    ldr w8, [x28, #48]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ctor.handled

es_exec_ctor.c_string:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cstr_e
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    ldr x8, [x28]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x28, #8]
    str x8, [x22, #16]    // mov [r13 + VAL_LEN], rax
    b es_exec_ctor.cstr_box
es_exec_ctor.cstr_e:
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
es_exec_ctor.cstr_box:
    // cmp dword [r12 + PF_IS_NEW], 0
    ldr w14, [x21, #488]
    cbz w14, es_exec_ctor.handled
    ldr w23, [x19, #384]    // mov r14d, [rbx + VM_PROTO_STR]
    b es_exec_ctor.c_box_prim

es_exec_ctor.c_number:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cnum_0
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.eq es_exec_ctor.cnum_cp
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_INT
    cmp w14, #1
    b.eq es_exec_ctor.cnum_cp
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    fcmp d0, d0
    b.vs es_exec_ctor.cnum_f
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt1
    mov x8, #0x8000000000000000
.Lt1:
    scvtf d1, x8
    fcmp d0, d1
    b.vs es_exec_ctor.cnum_f
    b.vs .Lt2
    b.ne es_exec_ctor.cnum_f
.Lt2:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ctor.cnum_box
es_exec_ctor.cnum_f:
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str d0, [x22, #8]    // movsd [r13 + VAL_DATA], xmm0
    b es_exec_ctor.cnum_box
es_exec_ctor.cnum_cp:
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    b es_exec_ctor.cnum_box
es_exec_ctor.cnum_0:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str xzr, [x22, #8]    // mov qword [r13 + VAL_DATA], 0
es_exec_ctor.cnum_box:
    // cmp dword [r12 + PF_IS_NEW], 0
    ldr w14, [x21, #488]
    cbz w14, es_exec_ctor.handled
    ldr w23, [x19, #392]    // mov r14d, [rbx + VM_PROTO_NUM]
    b es_exec_ctor.c_box_prim

es_exec_ctor.c_boolean:
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cbool_s
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_is_truthy
es_exec_ctor.cbool_s:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    // cmp dword [r12 + PF_IS_NEW], 0
    ldr w14, [x21, #488]
    cbz w14, es_exec_ctor.handled
    ldr w23, [x19, #376]    // mov r14d, [rbx + VM_PROTO_OBJ]

es_exec_ctor.c_box_prim:
// Box primitive in [r13] into an HOBJ with __prim__ and __proto__=r14d
    mov x0, x28
    mov x1, x22
    call val_copy
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w24, w8
    mov x0, x19
    mov w1, w24
    adrp x2, s_prim_key
    add x2, x2, :lo12:s_prim_key
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
    mov x0, x19
    mov w1, w24
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    b es_exec_ctor.handled

es_exec_ctor.c_array:
// Array(n) or Array(a, b, ...)
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.ne es_exec_ctor.carr_items
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_INT
    cmp w14, #1
    b.ne es_exec_ctor.carr_items
    ldr x24, [x21, #8]    // mov r15, [r12 + PF_ARGS + VAL_DATA]
    cmp x24, #0
    b.mi es_exec_ctor.handled
    mov x13, #65535
    cmp x24, x13
    b.hi es_exec_ctor.handled
    mov x0, x28
    call val_set_null
    mov w3, #0
es_exec_ctor.carr_fill:
    cmp x3, x24
    b.hs es_exec_ctor.handled
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, w23
    add x2, x28, #8
    call vm_harr_push
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_exec_ctor.carr_fill
es_exec_ctor.carr_items:
    mov w24, #0
es_exec_ctor.carr_il:
    ldr x15, [x21, #448]    // cmp r15, [r12 + PF_ARGC]
    cmp x24, x15
    b.hs es_exec_ctor.handled
    mov x13, #24    // imul rax, r15, VAL_SIZE
    mul x8, x24, x13
    mov x0, x19
    mov w1, w23
    add x2, x21, x8    // lea rdx, [r12 + PF_ARGS + rax]
    call vm_harr_push
    add x24, x24, #1
    b es_exec_ctor.carr_il

es_exec_ctor.c_object:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cobj_new
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq es_exec_ctor.cobj_cp
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.eq es_exec_ctor.cobj_cp
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.eq es_exec_ctor.cobj_cp
    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbz w14, es_exec_ctor.cobj_new
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    ldr w23, [x19, #376]    // mov r14d, [rbx + VM_PROTO_OBJ]
    b es_exec_ctor.c_box_prim
es_exec_ctor.cobj_new:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ctor.handled
es_exec_ctor.cobj_cp:
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    b es_exec_ctor.handled

es_exec_ctor.c_date:
// Date() called without `new` returns string per ES spec!
    // cmp dword [r12 + PF_IS_NEW], 0
    ldr w14, [x21, #488]
    cbnz w14, es_exec_ctor.cd_obj
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    adrp x8, s_iso_anchor
    add x8, x8, :lo12:s_iso_anchor
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    mov x14, #24    // mov qword [r13 + VAL_LEN], 24
    str x14, [x22, #16]
    b es_exec_ctor.handled
es_exec_ctor.cd_obj:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    call sys_now_us
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    movz x3, #0xa800    // epoch ms anchor
    movk x3, #0x76da, lsl #16
    movk x3, #0x19b, lsl #32
    add x8, x8, x3
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    mov w2, #0x80000000    // mov edx, OBJF_DATE
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], edx
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, w2
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_msgchan:
// new MessageChannel() -> { port1, port2 } (CRITICAL for React 18 Scheduler!)
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8    // ch obj
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w24, w8    // port1
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    str w8, [x28, #48]    // port2
// Link port1 <-> port2 via HOBJ_EXTRA (peer port obj_id)
    mov x13, #3872    // imul rcx, r15, HOBJ_SIZE
    mul x3, x24, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_MSGPORT
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x400000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_MSGPORT
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x400000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
// ch.port1 = port1, ch.port2 = port2
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x24, [x28, #8]    // mov [rsp + VAL_DATA], r15
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_port1
    add x2, x2, :lo12:s_port1
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    ldr w8, [x28, #48]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w23
    adrp x2, s_port2
    add x2, x2, :lo12:s_port2
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_abortctrl:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8    // ctrl
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w24, w8    // signal
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ABORTCTRL
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x800000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
// signal.aborted = false + EventTarget methods on signal!
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    str xzr, [x28, #8]    // mov qword [rsp + VAL_DATA], 0
    mov x0, x19
    mov w1, w24
    adrp x2, s_aborted
    add x2, x2, :lo12:s_aborted
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w24
    call _es_attach_event_target
// ctrl.signal = signal
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x24, [x28, #8]    // mov [rsp + VAL_DATA], r15
    mov x0, x19
    mov w1, w23
    adrp x2, s_signal
    add x2, x2, :lo12:s_signal
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_headers:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    mov w24, w8
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_HEADERS
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x1000000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    add x16, x16, #4288512
    str x8, [x16, #16]
// If init object passed, copy its own props
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.chdr_ret
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ctor.chdr_ret
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x4, x19, x3    // lea r8, [rbx + VM_OBJS_OFF + rcx]
    add x4, x4, #4288512
    mov w5, #0
es_exec_ctor.chdr_cp:
    ldr w15, [x4]    // cmp r9d, [r8 + HOBJ_PROP_COUNT]
    cmp w5, w15
    b.hs es_exec_ctor.chdr_ret
    mov x13, #40    // imul rdx, r9, PROP_SIZE
    mul x2, x5, x13
    stp x5, x4, [x28, #-16]!
    mov w14, #2    // mov dword [rsp + 16 + VAL_TYPE], JVT_STR
    str w14, [x28, #16]
    add x16, x4, x2    // mov rax, [r8 + HOBJ_PROPS + rdx + PROP_KEY_PTR]
    ldr x8, [x16, #24]
    str x8, [x28, #24]    // mov [rsp + 16 + VAL_DATA], rax
    add x16, x4, x2    // mov rax, [r8 + HOBJ_PROPS + rdx + PROP_KEY_LEN]
    ldr x8, [x16, #32]
    str x8, [x28, #32]    // mov [rsp + 16 + VAL_LEN], rax
    str x2, [x28, #-8]!
    mov x0, x19
    mov w1, w24
    add x2, x28, #24
    call vm_harr_push
    ldr x2, [x28], #8
    ldr x4, [x28, #8]
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // mov esi, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr w1, [x16, #16]
    mov x0, x19
    add x2, x4, x2    // lea rdx, [r8 + HOBJ_PROPS + rdx + PROP_VAL]
    add x2, x2, #40
    call vm_harr_push
    ldp x5, x4, [x28], #16
    add w5, w5, #1
    b es_exec_ctor.chdr_cp
es_exec_ctor.chdr_ret:
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_response:
// new Response(body, init)
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_RESPONSE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x4
    str w14, [x16, #4]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
    add x16, x19, x3    // mov qword [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], 0
    add x16, x16, #4288512
    str xzr, [x16, #16]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cresp_st
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    ldr x8, [x28]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
    ldr x8, [x28, #8]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    add x16, x16, #4288512
    str x8, [x16, #16]
es_exec_ctor.cresp_st:
    mov w24, #200
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ctor.cresp_p
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ctor.cresp_p
    mov x0, x19
    ldr w1, [x21, #32]    // mov esi, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    adrp x2, s_status
    add x2, x2, :lo12:s_status
    mov w3, #6
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_ctor.cresp_p
    mov x0, x28
    call val_to_int
    mov w24, w8
es_exec_ctor.cresp_p:
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    str x24, [x28, #8]    // mov [rsp + VAL_DATA], r15
    mov x0, x19
    mov w1, w23
    adrp x2, s_status
    add x2, x2, :lo12:s_status
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w8, #0
    cmp w24, #200
    b.lo es_exec_ctor.cresp_ok
    cmp w24, #299
    b.hi es_exec_ctor.cresp_ok
    mov w8, #1
es_exec_ctor.cresp_ok:
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w23
    adrp x2, s_ok
    add x2, x2, :lo12:s_ok
    mov w3, #2
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_xhr:
// new XMLHttpRequest() (used by htmx.min.js!)
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_XHR
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x2000000
    str w14, [x16, #4]
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    str xzr, [x28, #8]    // mov qword [rsp + VAL_DATA], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_readyState
    add x2, x2, :lo12:s_readyState
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_status
    add x2, x2, :lo12:s_status
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_responseText
    add x2, x2, :lo12:s_responseText
    mov w3, #12
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_event:
    mov w24, #0    // is_custom = 0
    b es_exec_ctor.c_ev_go
es_exec_ctor.c_customev:
    mov w24, #1    // is_custom = 1
es_exec_ctor.c_ev_go:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_EVENT
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x200000
    str w14, [x16, #4]
// .type
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cev_set_t
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    ldr x8, [x28, #32]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #40]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
es_exec_ctor.cev_set_t:
    mov x0, x19
    mov w1, w23
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
// Defaults: bubbles=false, cancelable=false, defaultPrevented=false
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    str xzr, [x28, #8]    // mov qword [rsp + VAL_DATA], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_bubbles
    add x2, x2, :lo12:s_bubbles
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_cancelable
    add x2, x2, :lo12:s_cancelable
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_defaultPrevented
    add x2, x2, :lo12:s_defaultPrevented
    mov w3, #16
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_stopped
    add x2, x2, :lo12:s_dunder_stopped
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_immstop
    add x2, x2, :lo12:s_dunder_immstop
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
// Parse opts object (arg 1): {bubbles, cancelable, detail}
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ctor.cev_proto
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ctor.cev_proto
    ldr w8, [x21, #32]    // mov eax, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    str w8, [x28, #48]
    mov x0, x19
    mov w1, w8
    adrp x2, s_bubbles
    add x2, x2, :lo12:s_bubbles
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_ctor.cev_c
    mov x0, x19
    mov w1, w23
    adrp x2, s_bubbles
    add x2, x2, :lo12:s_bubbles
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
es_exec_ctor.cev_c:
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_cancelable
    add x2, x2, :lo12:s_cancelable
    mov w3, #10
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_ctor.cev_d
    mov x0, x19
    mov w1, w23
    adrp x2, s_cancelable
    add x2, x2, :lo12:s_cancelable
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
es_exec_ctor.cev_d:
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_detail
    add x2, x2, :lo12:s_detail
    mov w3, #6
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_ctor.cev_proto
    mov x0, x19
    mov w1, w23
    adrp x2, s_detail
    add x2, x2, :lo12:s_detail
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
es_exec_ctor.cev_proto:
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr w8, [x19, #400]    // mov eax, [rbx + VM_PROTO_EVT]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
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
    b es_exec_ctor.handled

es_exec_ctor.c_rtcpc:
// new RTCPeerConnection() -> extern webrtc_create_peer()
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    call webrtc_create_peer
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_RTCPC
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x4000000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_new
    add x8, x8, :lo12:s_new
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #3    // mov qword [rsp + VAL_LEN], 3
    str x14, [x28, #16]
    mov x0, x19
    mov w1, w23
    adrp x2, s_connState
    add x2, x2, :lo12:s_connState
    mov w3, #15
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_iceConnState
    add x2, x2, :lo12:s_iceConnState
    mov w3, #18
    mov x4, x28
    call vm_hobj_set
// Track active peer HOBJ for automatic STUN/DTLS/SCTP polling
    adrp x16, g_rtc_peer_count
    ldr w8, [x16, :lo12:g_rtc_peer_count]
    cmp w8, #8
    b.hs es_exec_ctor.rtcpc_tracked
    adrp x3, g_rtc_peer_hobjs
    add x3, x3, :lo12:g_rtc_peer_hobjs
    str w23, [x3, x8, lsl #2]
    add w8, w8, #1
    adrp x16, g_rtc_peer_count
    str w8, [x16, :lo12:g_rtc_peer_count]
es_exec_ctor.rtcpc_tracked:
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_queuemt:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_ctor.handled
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    mov w2, #-1
    mov w3, #0
    mov w4, #0
    call vm_enqueue_mt
    b es_exec_ctor.handled

es_exec_ctor.c_setinterval:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_ctor.handled
    mov w23, #16
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ctor.si_reg
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    cmp x8, #1
    b.lt es_exec_ctor.si_reg
    mov x23, x8
es_exec_ctor.si_reg:
    call sys_now_us
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    add x8, x8, x23    // due_ms
    mov x24, x8
    mov w3, #0
es_exec_ctor.si_find:
    cmp w3, #64    // cmp ecx, VM_MAX_TIMERS
    b.hs es_exec_ctor.handled
    lsl x2, x3, #5    // imul rdx, rcx, TMR_SIZE
    // cmp dword [rbx + VM_TIMERS_OFF + rdx + TMR_ACTIVE], 0
    add x16, x19, x2
    add x16, x16, #3670016
    ldr w14, [x16, #1152]
    cbz w14, es_exec_ctor.si_claim
    add w3, w3, #1
    b es_exec_ctor.si_find
es_exec_ctor.si_claim:
    ldr w14, [x19, #460]    // inc dword [rbx + VM_NEXT_TMR_ID]
    add w14, w14, #1
    str w14, [x19, #460]
    ldr w8, [x19, #460]    // mov eax, [rbx + VM_NEXT_TMR_ID]
    mov w14, #1    // mov dword [rbx + VM_TIMERS_OFF + rdx + TMR_ACTIVE], 1
    add x16, x19, x2
    add x16, x16, #3670016
    str w14, [x16, #1152]
    ldr w4, [x21, #8]    // mov r8d, [r12 + PF_ARGS + VAL_DATA]
    add x16, x19, x2    // mov [rbx + VM_TIMERS_OFF + rdx + TMR_FN_IDX], r8d
    add x16, x16, #3670016
    str w4, [x16, #1156]
    add x16, x19, x2    // mov [rbx + VM_TIMERS_OFF + rdx + TMR_DUE_MS], r15
    add x16, x16, #3670016
    str x24, [x16, #1160]
    add x16, x19, x2    // mov [rbx + VM_TIMERS_OFF + rdx + TMR_INTERVAL_MS], r14
    add x16, x16, #3670016
    str x23, [x16, #1168]
    add x16, x19, x2    // mov [rbx + VM_TIMERS_OFF + rdx + TMR_ID], eax
    add x16, x16, #3670016
    str w8, [x16, #1176]
    mov w14, #1    // mov dword [rbx + VM_TIMERS_OFF + rdx + TMR_IS_INTERVAL], 1
    add x16, x19, x2
    add x16, x16, #3670016
    str w14, [x16, #1180]
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ctor.handled

es_exec_ctor.c_cleartimer:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.handled
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov w3, #0
es_exec_ctor.ct_l:
    cmp w3, #64    // cmp ecx, VM_MAX_TIMERS
    b.hs es_exec_ctor.handled
    lsl x2, x3, #5    // imul rdx, rcx, TMR_SIZE
    // cmp dword [rbx + VM_TIMERS_OFF + rdx + TMR_ACTIVE], 0
    add x16, x19, x2
    add x16, x16, #3670016
    ldr w14, [x16, #1152]
    cbz w14, es_exec_ctor.ct_n
    add x16, x19, x2    // cmp [rbx + VM_TIMERS_OFF + rdx + TMR_ID], eax
    add x16, x16, #3670016
    ldr w14, [x16, #1176]
    cmp w14, w8
    b.ne es_exec_ctor.ct_n
    add x16, x19, x2    // mov dword [rbx + VM_TIMERS_OFF + rdx + TMR_ACTIVE], 0
    add x16, x16, #3670016
    str wzr, [x16, #1152]
    b es_exec_ctor.handled
es_exec_ctor.ct_n:
    add w3, w3, #1
    b es_exec_ctor.ct_l

es_exec_ctor.c_cancelraf:
    mov w14, #-1    // mov dword [rbx + VM_RAF_FN], -1
    str w14, [x19, #264]
    b es_exec_ctor.handled

es_exec_ctor.c_isnan:
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cnan_true
    ldr w3, [x21]    // mov ecx, [r12 + PF_ARGS + VAL_TYPE]
    cmp w3, #7    // cmp ecx, JVT_FLOAT
    b.ne es_exec_ctor.cnan_chk_u
    ldr d0, [x21, #8]    // movsd xmm0, [r12 + PF_ARGS + VAL_DATA]
    fcmp d0, d0
    cset w12, vs
    bfi x8, x12, #0, #8
    b es_exec_ctor.cnan_st
es_exec_ctor.cnan_chk_u:
    // cmp ecx, JVT_NULL
    cbnz w3, es_exec_ctor.cnan_st
    // cmp qword [r12 + PF_ARGS + VAL_DATA], 0
    ldr x14, [x21, #8]
    cbnz x14, es_exec_ctor.cnan_st
es_exec_ctor.cnan_true:
    mov w8, #1
es_exec_ctor.cnan_st:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ctor.handled

es_exec_ctor.c_isfinite:
    mov w8, #1
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cf_f
    ldr w3, [x21]    // mov ecx, [r12 + PF_ARGS + VAL_TYPE]
    cmp w3, #7    // cmp ecx, JVT_FLOAT
    b.ne es_exec_ctor.cf_st
    ldr x8, [x21, #8]    // mov rax, [r12 + PF_ARGS + VAL_DATA]
    lsr x8, x8, #52
    and w8, w8, #0x7ff
    cmp w8, #2047
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b es_exec_ctor.cf_st
es_exec_ctor.cf_f:
    mov w8, #0
es_exec_ctor.cf_st:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ctor.handled

es_exec_ctor.c_enc_uri:
// Minimal percent-encoder for encodeURIComponent / encodeURI
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cstr_e
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x1, [x28, #8]
    mov x13, #3
    mul x1, x1, x13
    add x1, x1, #1
    mov x0, x19
    call vm_arena_alloc
    cbz x8, es_exec_ctor.handled
    mov x23, x8
    ldr x4, [x28]
    ldr x5, [x28, #8]
    mov w9, #0
    mov w10, #0
es_exec_ctor.eu_l:
    cmp x9, x5
    b.hs es_exec_ctor.eu_d
    ldrb w8, [x4, x9]
// Unreserved: A-Z a-z 0-9 - _ . ! ~ * ' ( )
    and w14, w8, #0xff
    cmp w14, #65
    b.lo es_exec_ctor.eu_d2
    and w14, w8, #0xff
    cmp w14, #90
    b.ls es_exec_ctor.eu_lit
es_exec_ctor.eu_d2:
    and w14, w8, #0xff
    cmp w14, #97
    b.lo es_exec_ctor.eu_d3
    and w14, w8, #0xff
    cmp w14, #122
    b.ls es_exec_ctor.eu_lit
es_exec_ctor.eu_d3:
    and w14, w8, #0xff
    cmp w14, #48
    b.lo es_exec_ctor.eu_d4
    and w14, w8, #0xff
    cmp w14, #57
    b.ls es_exec_ctor.eu_lit
es_exec_ctor.eu_d4:
    and w14, w8, #0xff
    cmp w14, #45
    b.eq es_exec_ctor.eu_lit
    and w14, w8, #0xff
    cmp w14, #95
    b.eq es_exec_ctor.eu_lit
    and w14, w8, #0xff
    cmp w14, #46
    b.eq es_exec_ctor.eu_lit
    and w14, w8, #0xff
    cmp w14, #126
    b.eq es_exec_ctor.eu_lit
    mov w14, #37
    strb w14, [x23, x10]
    adrp x3, s_base36_digits
    add x3, x3, :lo12:s_base36_digits
    mov w2, w8
    lsr w2, w2, #4
    ldrb w14, [x3, x2]
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    cmp w14, #97
    b.lo es_exec_ctor.eu_h1
    sub w14, w2, #32
    bfi x2, x14, #0, #8
es_exec_ctor.eu_h1:
    add x16, x23, x10
    strb w2, [x16, #1]
    and w8, w8, #0xf
    ldrb w14, [x3, x8]
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    cmp w14, #97
    b.lo es_exec_ctor.eu_h2
    sub w14, w2, #32
    bfi x2, x14, #0, #8
es_exec_ctor.eu_h2:
    add x16, x23, x10
    strb w2, [x16, #2]
    add x10, x10, #3
    b es_exec_ctor.eu_n
es_exec_ctor.eu_lit:
    strb w8, [x23, x10]
    add x10, x10, #1
es_exec_ctor.eu_n:
    add x9, x9, #1
    b es_exec_ctor.eu_l
es_exec_ctor.eu_d:
    strb wzr, [x23, x10]
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str x10, [x22, #16]    // mov [r13 + VAL_LEN], r11
    b es_exec_ctor.handled

es_exec_ctor.c_dec_uri:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cstr_e
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x1, [x28, #8]
    add x1, x1, #1
    mov x0, x19
    call vm_arena_alloc
    cbz x8, es_exec_ctor.handled
    mov x23, x8
    ldr x4, [x28]
    ldr x5, [x28, #8]
    mov w9, #0
    mov w10, #0
es_exec_ctor.du_l:
    cmp x9, x5
    b.hs es_exec_ctor.du_d
    ldrb w8, [x4, x9]
    and w14, w8, #0xff
    cmp w14, #37
    b.ne es_exec_ctor.du_lit
    add x3, x9, #2
    cmp x3, x5
    b.hs es_exec_ctor.du_lit
    add x16, x4, x9
    ldrb w3, [x16, #1]
    call es_exec_ctor.hex_nib
    lsl w8, w8, #4
    mov w2, w8
    add x16, x4, x9
    ldrb w3, [x16, #2]
    call es_exec_ctor.hex_nib
    orr w8, w8, w2
    strb w8, [x23, x10]
    add x10, x10, #1
    add x9, x9, #3
    b es_exec_ctor.du_l
es_exec_ctor.du_lit:
    strb w8, [x23, x10]
    add x10, x10, #1
    add x9, x9, #1
    b es_exec_ctor.du_l
es_exec_ctor.du_d:
    strb wzr, [x23, x10]
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str x10, [x22, #16]    // mov [r13 + VAL_LEN], r11
    b es_exec_ctor.handled
es_exec_ctor.hex_nib:
    mov w8, w3
    and w14, w8, #0xff
    cmp w14, #57
    b.ls es_exec_ctor.hn_d
    orr w14, w8, #0x20
    bfi x8, x14, #0, #8
    sub w14, w8, #87
    bfi x8, x14, #0, #8
    and w8, w8, #0xf
    return
es_exec_ctor.hn_d:
    sub w14, w8, #48
    bfi x8, x14, #0, #8
    and w8, w8, #0xf
    return

es_exec_ctor.c_url:
// new URL(input, base?) -> HOBJ { href, origin, pathname }
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8    // url_obj_id
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28    // rel_ptr
    add x3, x28, #8    // rel_len
    call val_to_str
// Resolve against arg1 (if given) or g_loc_href
    sub x28, x28, #1120    // sub rsp, URL_SIZE + 32
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ctor.cu_use_loc
    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_NULL
    ldr w14, [x21, #24]
    cbz w14, es_exec_ctor.cu_use_loc
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #1088    // lea rdx, [rsp + URL_SIZE]
    add x3, x28, #1096    // lea rcx, [rsp + URL_SIZE + 8]
    call val_to_str
    ldr x0, [x28, #1088]    // mov rdi, [rsp + URL_SIZE]
    ldr x1, [x28, #1096]    // mov rsi, [rsp + URL_SIZE + 8]
    mov x2, x28
    call url_parse
    cmp x8, #0
    b.pl es_exec_ctor.cu_do_res
es_exec_ctor.cu_use_loc:
    mov x0, x19
    call es_sync_loc
    adrp x0, g_loc_href
    add x0, x0, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w1, [x16, :lo12:g_loc_href_len]
    mov x2, x28
    call url_parse
    cmp x8, #0
    b.mi es_exec_ctor.cu_raw
es_exec_ctor.cu_do_res:
    mov x0, x28
    ldr x1, [x28, #1120]    // mov rsi, [rsp + URL_SIZE + 32 + 0]
    ldr x2, [x28, #1128]    // mov rdx, [rsp + URL_SIZE + 32 + 8]
    add x3, x21, #520    // lea rcx, [r12 + PF_SCRATCH]
    mov w4, #1020
    call url_resolve
    cmp x8, #0
    b.gt es_exec_ctor.cu_got_href
es_exec_ctor.cu_raw:
    ldr x8, [x28, #1128]    // mov rax, [rsp + URL_SIZE + 32 + 8]
    cmp x8, #1020
    b.ls es_exec_ctor.cu_cp
    mov w8, #1020
es_exec_ctor.cu_cp:
    str x8, [x28, #-8]!
    add x0, x21, #520    // lea rdi, [r12 + PF_SCRATCH]
    ldr x1, [x28, #1128]    // mov rsi, [rsp + 8 + URL_SIZE + 32 + 0]
    mov x2, x8
    call mem_copy
    ldr x8, [x28], #8
    add x16, x21, x8    // mov byte [r12 + PF_SCRATCH + rax], 0
    strb wzr, [x16, #520]
es_exec_ctor.cu_got_href:
    mov x24, x8    // full href len in PF_SCRATCH
    add x28, x28, #1120    // add rsp, URL_SIZE + 32
// Dup href into arena & store .href
    mov x0, x19
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    mov x2, x24
    call vm_arena_strdup
    str x8, [x28, #16]    // href_ptr
    str x24, [x28, #24]    // href_len
    mov w14, #2    // mov dword [rsp + 32 + VAL_TYPE], JVT_STR
    str w14, [x28, #32]
    str x8, [x28, #40]    // mov [rsp + 32 + VAL_DATA], rax
    str x24, [x28, #48]    // mov [rsp + 32 + VAL_LEN], r15
    mov x0, x19
    mov w1, w23
    adrp x2, s_href
    add x2, x2, :lo12:s_href
    mov w3, #4
    add x4, x28, #32
    call vm_hobj_set
// Extract origin (up to 3rd '/') and pathname from [rsp+16..24]
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    mov w3, #0
es_exec_ctor.cu_sc:
    cmp x3, x5
    b.hs es_exec_ctor.cu_no_orig
    ldrb w14, [x4, x3]
    cmp w14, #58
    b.eq es_exec_ctor.cu_col
    add x3, x3, #1
    b es_exec_ctor.cu_sc
es_exec_ctor.cu_col:
    add x3, x3, #3
    cmp x3, x5
    b.hs es_exec_ctor.cu_no_orig
es_exec_ctor.cu_oe:
    cmp x3, x5
    b.hs es_exec_ctor.cu_got_orig
    ldrb w8, [x4, x3]
    and w14, w8, #0xff
    cmp w14, #47
    b.eq es_exec_ctor.cu_got_orig
    and w14, w8, #0xff
    cmp w14, #63
    b.eq es_exec_ctor.cu_got_orig
    and w14, w8, #0xff
    cmp w14, #35
    b.eq es_exec_ctor.cu_got_orig
    add x3, x3, #1
    b es_exec_ctor.cu_oe
es_exec_ctor.cu_got_orig:
    str x3, [x28, #8]    // origin_len
    mov x0, x19
    mov x1, x4
    mov x2, x3
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + 32 + VAL_TYPE], JVT_STR
    str w14, [x28, #32]
    str x8, [x28, #40]    // mov [rsp + 32 + VAL_DATA], rax
    ldr x8, [x28, #8]
    str x8, [x28, #48]    // mov [rsp + 32 + VAL_LEN], rax
    mov x0, x19
    mov w1, w23
    adrp x2, s_origin
    add x2, x2, :lo12:s_origin
    mov w3, #6
    add x4, x28, #32
    call vm_hobj_set
// pathname = rest from origin_len up to '?' or '#'
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    ldr x3, [x28, #8]
    mov x2, x3
es_exec_ctor.cu_pe:
    cmp x2, x5
    b.hs es_exec_ctor.cu_sp
    ldrb w8, [x4, x2]
    and w14, w8, #0xff
    cmp w14, #63
    b.eq es_exec_ctor.cu_sp
    and w14, w8, #0xff
    cmp w14, #35
    b.eq es_exec_ctor.cu_sp
    add x2, x2, #1
    b es_exec_ctor.cu_pe
es_exec_ctor.cu_sp:
    sub x2, x2, x3
    add x1, x4, x3
    cbnz x2, es_exec_ctor.cu_sp2
    adrp x1, s_slash
    add x1, x1, :lo12:s_slash
    mov w2, #1
es_exec_ctor.cu_sp2:
    mov x0, x19
    str x2, [x28, #-8]!
    call vm_arena_strdup
    ldr x2, [x28], #8
    mov w14, #2    // mov dword [rsp + 32 + VAL_TYPE], JVT_STR
    str w14, [x28, #32]
    str x8, [x28, #40]    // mov [rsp + 32 + VAL_DATA], rax
    str x2, [x28, #48]    // mov [rsp + 32 + VAL_LEN], rdx
    mov x0, x19
    mov w1, w23
    adrp x2, s_pathname
    add x2, x2, :lo12:s_pathname
    mov w3, #8
    add x4, x28, #32
    call vm_hobj_set
    b es_exec_ctor.handled
es_exec_ctor.cu_no_orig:
    mov w14, #2    // mov dword [rsp + 32 + VAL_TYPE], JVT_STR
    str w14, [x28, #32]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x28, #40]    // mov [rsp + 32 + VAL_DATA], rax
    str xzr, [x28, #48]    // mov qword [rsp + 32 + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_origin
    add x2, x2, :lo12:s_origin
    mov w3, #6
    add x4, x28, #32
    call vm_hobj_set
    b es_exec_ctor.handled

es_exec_ctor.c_domparser:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    mov x14, #43    // mov qword [rsp + VAL_DATA], NFN_DOMPARSER_PARSE
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_parseFromString
    add x2, x2, :lo12:s_parseFromString
    mov w3, #15
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_docfrag:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, #5    // mov esi, NODE_FRAGMENT
    mov w2, #56    // mov edx, TAG_UNKNOWN
    call dom_create_node
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ctor.handled

es_exec_ctor.c_generic_obj:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ctor.handled

es_exec_ctor.c_textenc:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, sv10_utf8
    add x8, x8, :lo12:sv10_utf8
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #5    // mov qword [rsp + VAL_LEN], 5
    str x14, [x28, #16]
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_encoding
    add x2, x2, :lo12:sv10_encoding
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_encode
    add x2, x2, :lo12:s_encode
    mov w3, #6
    mov w4, #80    // mov r8d, NFN_TEXTENC_ENCODE
    call es_set_nfn_prop
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_textdec:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, sv10_utf8
    add x8, x8, :lo12:sv10_utf8
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #5    // mov qword [rsp + VAL_LEN], 5
    str x14, [x28, #16]
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_encoding
    add x2, x2, :lo12:sv10_encoding
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_decode
    add x2, x2, :lo12:s_decode
    mov w3, #6
    mov w4, #81    // mov r8d, NFN_TEXTDEC_DECODE
    call es_set_nfn_prop
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_eventtarget:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    mov x0, x19
    mov w1, w23
    call _es_attach_event_target
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_mediasource:
    call mse_create
    mov w24, w8    // mse_id
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8    // ms_hobj_id
// Record g_mse_hobjs[mse_id] = ms_hobj_id
    cmp w24, #16
    b.hs es_exec_ctor.cms_no_slot
    adrp x3, g_mse_hobjs
    add x3, x3, :lo12:g_mse_hobjs
    str w23, [x3, x24, lsl #2]
es_exec_ctor.cms_no_slot:
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    sxtw x8, w24
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_mse_id
    add x2, x2, :lo12:sv10_mse_id
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
// ms.readyState = "open"
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_open
    add x8, x8, :lo12:s_open
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #4    // mov qword [rsp + VAL_LEN], 4
    str x14, [x28, #16]
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_readyState
    add x2, x2, :lo12:sv10_readyState
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
// ms.sourceBuffers = []
    mov x0, x19
    mov w1, #4
    call vm_harr_new
    mov w14, #9    // mov dword [rsp + VAL_TYPE], JVT_ARR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_sourceBuffers
    add x2, x2, :lo12:sv10_sourceBuffers
    mov w3, #13
    mov x4, x28
    call vm_hobj_set
// Attach addSourceBuffer, endOfStream, and EventTarget methods
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_addSourceBuf
    add x2, x2, :lo12:sv10_addSourceBuf
    mov w3, #15
    mov w4, #85    // mov r8d, NFN_MSE_ADDSB
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_endOfStream
    add x2, x2, :lo12:sv10_endOfStream
    mov w3, #11
    mov w4, #86    // mov r8d, NFN_MSE_END
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    call _es_attach_event_target
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_resizeobs:
es_exec_ctor.c_interobs:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ctor.handled
    mov w23, w8
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.cobs_m
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_cb
    add x2, x2, :lo12:sv10_cb
    mov w3, #4
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set
es_exec_ctor.cobs_m:
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_observe
    add x2, x2, :lo12:sv10_observe
    mov w3, #7
    mov w4, #91    // mov r8d, NFN_OBS_OBSERVE
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_unobserve
    add x2, x2, :lo12:sv10_unobserve
    mov w3, #9
    mov w4, #93    // mov r8d, NFN_NOOP
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_disconnect
    add x2, x2, :lo12:sv10_disconnect
    mov w3, #10
    mov w4, #93    // mov r8d, NFN_NOOP
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_takeRecords
    add x2, x2, :lo12:sv10_takeRecords
    mov w3, #11
    mov w4, #92    // mov r8d, NFN_EMPTY_ARR
    call es_set_nfn_prop
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ctor.handled

es_exec_ctor.c_structclone:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ctor.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x22
    mov w3, #0
    call _es_structured_clone
    b es_exec_ctor.handled

es_exec_ctor.handled:
    mov w8, #1
es_exec_ctor.ret:
    add x28, x28, #80
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_exec_ns_method(rdi=vm, rsi=pf, rdx=out_val) -> eax = 1 handled, 0 not handled
// Handles Object.*, Array.*, String.*, Number.*, Symbol.*, Reflect.*,
// Promise.all/race/allSettled, Date.now, performance.now, console.*,
// history.*, sessionStorage.*, navigator.serviceWorker.*, caches.*, indexedDB.*,
// Math.* extras
// ============================================================================
es_exec_ns_method:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #128
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]
    ldr x8, [x21, #392]    // mov rax, [r12 + PF_OBJ + VAL_DATA]

    cmp x8, #34    // cmp rax, OBJ_OBJECT_NS
    b.eq es_exec_ns_method.ns_object
    cmp x8, #35    // cmp rax, OBJ_ARRAY_NS
    b.eq es_exec_ns_method.ns_array
    cmp x8, #47    // cmp rax, OBJ_STRING_CTOR
    b.eq es_exec_ns_method.ns_string
    cmp x8, #48    // cmp rax, OBJ_NUMBER_CTOR
    b.eq es_exec_ns_method.ns_number
    cmp x8, #36    // cmp rax, OBJ_SYMBOL_CTOR
    b.eq es_exec_ns_method.ns_symbol
    cmp x8, #38    // cmp rax, OBJ_REFLECT_NS
    b.eq es_exec_ns_method.ns_reflect
    cmp x8, #21    // cmp rax, OBJ_PROMISE_CTOR
    b.eq es_exec_ns_method.ns_promise
    cmp x8, #51    // cmp rax, OBJ_DATE_CTOR
    b.eq es_exec_ns_method.ns_date
    cmp x8, #52    // cmp rax, OBJ_PERF_NS
    b.eq es_exec_ns_method.ns_perf
    cmp x8, #2    // cmp rax, OBJ_CONSOLE
    b.eq es_exec_ns_method.ns_console
    cmp x8, #60    // cmp rax, OBJ_HISTORY_NS
    b.eq es_exec_ns_method.ns_history
    cmp x8, #62    // cmp rax, OBJ_SESSIONSTORAGE
    b.eq es_exec_ns_method.ns_sessionstorage
    cmp x8, #64    // cmp rax, OBJ_SERVICEWORKER
    b.eq es_exec_ns_method.ns_sw
    cmp x8, #65    // cmp rax, OBJ_CACHES_NS
    b.eq es_exec_ns_method.ns_caches
    cmp x8, #66    // cmp rax, OBJ_INDEXEDDB_NS
    b.eq es_exec_ns_method.ns_idb
    cmp x8, #5    // cmp rax, OBJ_MATH
    b.eq es_exec_ns_method.ns_math
    cmp x8, #91    // cmp rax, OBJ_NAVIGATOR_GPU
    b.eq es_exec_ns_method.ns_nav_gpu
    cmp x8, #94    // cmp rax, OBJ_CHROME_LOCAL
    b.eq es_exec_ns_method.ns_chrome_local
    cmp x8, #95    // cmp rax, OBJ_CHROME_DNR
    b.eq es_exec_ns_method.ns_chrome_dnr
    cmp x8, #97    // cmp rax, OBJ_CUSTOMELEMS
    b.eq es_exec_ns_method.ns_customelems
    cmp x8, #98    // cmp rax, OBJ_MEDIASOURCE_CTOR
    b.eq es_exec_ns_method.ns_mediasource
    cmp x8, #28    // cmp rax, OBJ_URL_CTOR
    b.eq es_exec_ns_method.ns_url
    cmp x8, #99    // cmp rax, OBJ_TRUSTEDTYPES
    b.eq es_exec_ns_method.ns_trustedtypes
    cmp x8, #104    // cmp rax, OBJ_ABORTSIG_CTOR
    b.eq es_exec_ns_method.ns_abortsig
    mov w8, #0
    b es_exec_ns_method.ret

// --- Object.* ---
es_exec_ns_method.ns_object:
// Object.is(a, b)
    mov x0, x23
    mov x1, x24
    adrp x2, s_is
    add x2, x2, :lo12:s_is
    mov w3, #2
    call str_eq
    cbz w8, es_exec_ns_method.o_values
    // cmp qword [r12 + PF_ARGC], 0
    ldr x14, [x21, #448]
    cbnz x14, es_exec_ns_method.ois_chk1
    mov w8, #1    // Object.is() === Object.is(undefined, undefined) -> true
    b es_exec_ns_method.ois_ret
es_exec_ns_method.ois_chk1:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.ne es_exec_ns_method.ois_chk2
    mov w8, #0
    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbnz w14, es_exec_ns_method.ois_ret
    ldr x14, [x21, #8]    // cmp qword [r12 + PF_ARGS + VAL_DATA], 0
    cmp x14, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    b es_exec_ns_method.ois_ret
es_exec_ns_method.ois_chk2:
    mov w8, #0
// Handle NaN === NaN -> true in Object.is!
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.ne es_exec_ns_method.ois_norm
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.ne es_exec_ns_method.ois_norm
    ldr d0, [x21, #8]    // movsd xmm0, [r12 + PF_ARGS + VAL_DATA]
    fcmp d0, d0
    b.vc es_exec_ns_method.ois_norm
    ldr d1, [x21, #32]    // movsd xmm1, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    fcmp d1, d1
    cset w12, vs
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b es_exec_ns_method.ois_ret
es_exec_ns_method.ois_norm:
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    call vm_val_strict_eq
es_exec_ns_method.ois_ret:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

es_exec_ns_method.o_values:
    mov x0, x23
    mov x1, x24
    adrp x2, s_values
    add x2, x2, :lo12:s_values
    mov w3, #6
    call str_eq
    cbz w8, es_exec_ns_method.o_entries
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    str w8, [x28, #64]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.handled
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x4, x19, x3    // lea r8, [rbx + VM_OBJS_OFF + rcx]
    add x4, x4, #4288512
    mov w3, #0
es_exec_ns_method.ov_l:
    ldr w15, [x4]    // cmp ecx, [r8 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs es_exec_ns_method.handled
    mov x13, #40    // imul rax, rcx, PROP_SIZE
    mul x8, x3, x13
    add x16, x4, x8    // mov r9, [r8 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x5, [x16, #24]
    add x16, x4, x8    // mov r10, [r8 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x9, [x16, #32]
    cmp x9, #2
    b.lo es_exec_ns_method.ov_p
    ldrh w14, [x5]
    mov w13, #24415
    cmp w14, w13
    b.eq es_exec_ns_method.ov_n
es_exec_ns_method.ov_p:
    stp x4, x3, [x28, #-16]!
    mov x0, x19
    ldr w1, [x28, #80]
    add x2, x4, x8    // lea rdx, [r8 + HOBJ_PROPS + rax + PROP_VAL]
    add x2, x2, #40
    call vm_harr_push
    ldp x4, x3, [x28], #16
es_exec_ns_method.ov_n:
    add w3, w3, #1
    b es_exec_ns_method.ov_l

es_exec_ns_method.o_entries:
    mov x0, x23
    mov x1, x24
    adrp x2, s_entries
    add x2, x2, :lo12:s_entries
    mov w3, #7
    call str_eq
    cbz w8, es_exec_ns_method.o_fromEntries
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    str w8, [x28, #64]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.handled
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x4, x19, x3    // lea r8, [rbx + VM_OBJS_OFF + rcx]
    add x4, x4, #4288512
    mov w3, #0
es_exec_ns_method.oe_l:
    ldr w15, [x4]    // cmp ecx, [r8 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs es_exec_ns_method.handled
    mov x13, #40    // imul rax, rcx, PROP_SIZE
    mul x8, x3, x13
    add x16, x4, x8    // mov r9, [r8 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x5, [x16, #24]
    add x16, x4, x8    // mov r10, [r8 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x9, [x16, #32]
    cmp x9, #2
    b.lo es_exec_ns_method.oe_p
    ldrh w14, [x5]
    mov w13, #24415
    cmp w14, w13
    b.eq es_exec_ns_method.oe_n
es_exec_ns_method.oe_p:
    stp x4, x3, [x28, #-16]!
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, #2
    call vm_harr_new
    mov w10, w8
    ldr x8, [x28], #8
    ldr x4, [x28]
    stp x8, x10, [x28, #-16]!
    mov w14, #2    // mov dword [rsp + 32 + VAL_TYPE], JVT_STR
    str w14, [x28, #32]
    add x16, x4, x8    // mov r9, [r8 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x5, [x16, #24]
    str x5, [x28, #40]    // mov [rsp + 32 + VAL_DATA], r9
    add x16, x4, x8    // mov r9, [r8 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x5, [x16, #32]
    str x5, [x28, #48]    // mov [rsp + 32 + VAL_LEN], r9
    mov x0, x19
    mov w1, w10
    add x2, x28, #32
    call vm_harr_push
    ldr x8, [x28], #8
    ldr x10, [x28]
    ldr x4, [x28, #8]
    mov x0, x19
    mov w1, w10
    add x2, x4, x8    // lea rdx, [r8 + HOBJ_PROPS + rax + PROP_VAL]
    add x2, x2, #40
    call vm_harr_push
    ldr x10, [x28], #8
    mov w14, #9    // mov dword [rsp + 16 + VAL_TYPE], JVT_ARR
    str w14, [x28, #16]
    str x10, [x28, #24]    // mov [rsp + 16 + VAL_DATA], r11
    mov x0, x19
    ldr w1, [x28, #80]
    add x2, x28, #16
    call vm_harr_push
    ldp x4, x3, [x28], #16
es_exec_ns_method.oe_n:
    add w3, w3, #1
    b es_exec_ns_method.oe_l

es_exec_ns_method.o_fromEntries:
    mov x0, x23
    mov x1, x24
    adrp x2, s_fromEntries
    add x2, x2, :lo12:s_fromEntries
    mov w3, #11
    call str_eq
    cbz w8, es_exec_ns_method.o_freeze
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    str w8, [x28, #64]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_ns_method.handled
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r8d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    mov w3, #0
es_exec_ns_method.ofe_l:
    cmp w3, w4
    b.hs es_exec_ns_method.handled
    stp x4, x3, [x28, #-16]!
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    mov w2, w3
    add x3, x28, #16
    call vm_harr_get
    ldr w14, [x28, #16]    // cmp dword [rsp + 16 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_ns_method.ofe_n
    ldr w10, [x28, #24]    // mov r11d, [rsp + 16 + VAL_DATA]
    mov x0, x19
    mov w1, w10
    mov w2, #0
    add x3, x28, #40    // key val
    str x10, [x28, #-8]!
    call vm_harr_get
    ldr x10, [x28], #8
    mov x0, x19
    mov w1, w10
    mov w2, #1
    add x3, x28, #64    // val
    call vm_harr_get
    mov x0, x19
    add x1, x28, #40
    add x2, x28, #88
    add x3, x28, #96
    call val_to_str
    mov x0, x19
    ldr w1, [x28, #80]
    ldr x2, [x28, #88]
    ldr x3, [x28, #96]
    add x4, x28, #64
    call vm_hobj_set
es_exec_ns_method.ofe_n:
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b es_exec_ns_method.ofe_l

es_exec_ns_method.o_freeze:
    mov x0, x23
    mov x1, x24
    adrp x2, s_freeze
    add x2, x2, :lo12:s_freeze
    mov w3, #6
    call str_eq
    cbz w8, es_exec_ns_method.o_isfrozen
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.handled
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_FROZEN
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x80000
    str w14, [x16, #4]
    b es_exec_ns_method.handled

es_exec_ns_method.o_isfrozen:
    mov x0, x23
    mov x1, x24
    adrp x2, s_isFrozen
    add x2, x2, :lo12:s_isFrozen
    mov w3, #8
    call str_eq
    cbz w8, es_exec_ns_method.o_seal
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.oif_r
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.oif_t
    ldr w3, [x21, #8]    // mov ecx, [r12 + PF_ARGS + VAL_DATA]
    mov x13, #3872    // imul rdx, rcx, HOBJ_SIZE
    mul x2, x3, x13
    add x16, x19, x2    // test dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_FROZEN
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x80000
    cset w12, ne
    bfi x8, x12, #0, #8
    b es_exec_ns_method.oif_r
es_exec_ns_method.oif_t:
    mov w8, #1
es_exec_ns_method.oif_r:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

es_exec_ns_method.o_seal:
    mov x0, x23
    mov x1, x24
    adrp x2, s_seal
    add x2, x2, :lo12:s_seal
    mov w3, #4
    call str_eq
    cbz w8, es_exec_ns_method.o_defprop
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    b es_exec_ns_method.handled

es_exec_ns_method.o_defprop:
    mov x0, x23
    mov x1, x24
    adrp x2, s_defineProperty
    add x2, x2, :lo12:s_defineProperty
    mov w3, #14
    call str_eq
    cbz w8, es_exec_ns_method.o_getdesc
// Object.defineProperty(obj, key, desc)
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo es_exec_ns_method.handled
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq es_exec_ns_method.odp_have_id
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_ns_method.odp_chk_node
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    call vm_get_fn_obj
    str w8, [x28, #64]
    b es_exec_ns_method.odp_key
es_exec_ns_method.odp_chk_node:
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne es_exec_ns_method.handled
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    call vm_get_node_expando
    str w8, [x28, #64]
    b es_exec_ns_method.odp_key
es_exec_ns_method.odp_have_id:
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    str w8, [x28, #64]
es_exec_ns_method.odp_key:
    ldr w14, [x21, #48]    // cmp dword [r12 + PF_ARGS + VAL_SIZE*2 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.handled
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #72
    add x3, x28, #80
    call val_to_str
    ldr w8, [x21, #56]    // mov eax, [r12 + PF_ARGS + VAL_SIZE*2 + VAL_DATA]
    str w8, [x28, #68]    // desc_id
// Check for get or set in desc
    mov w14, #-1    // get_fn
    str w14, [x28, #88]
    mov w14, #-1    // set_fn
    str w14, [x28, #92]
    mov w23, #0    // has_acc = 0
    mov x0, x19
    ldr w1, [x28, #68]
    adrp x2, s_get
    add x2, x2, :lo12:s_get
    mov w3, #3
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_ns_method.odp_set
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_ns_method.odp_set
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    str w8, [x28, #88]
    mov w23, #1
es_exec_ns_method.odp_set:
    mov x0, x19
    ldr w1, [x28, #68]
    adrp x2, s_set
    add x2, x2, :lo12:s_set
    mov w3, #3
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_ns_method.odp_chk_acc
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_ns_method.odp_chk_acc
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    str w8, [x28, #92]
    mov w23, #1
es_exec_ns_method.odp_chk_acc:
    cbz w23, es_exec_ns_method.odp_val
    mov w14, #19    // mov dword [rsp + VAL_TYPE], JVT_ACCESSOR
    str w14, [x28]
    ldr w8, [x28, #88]
    str w8, [x28, #8]    // mov [rsp + VAL_DATA], eax
    ldr w8, [x28, #92]
    str w8, [x28, #12]    // mov [rsp + VAL_DATA + 4], eax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    b es_exec_ns_method.odp_store
es_exec_ns_method.odp_val:
    mov x0, x28
    call val_set_null
    mov x0, x19
    ldr w1, [x28, #68]
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    mov x4, x28
    call vm_hobj_get
es_exec_ns_method.odp_store:
    mov x0, x19
    ldr w1, [x28, #64]
    ldr x2, [x28, #72]
    ldr x3, [x28, #80]
    mov x4, x28
    call vm_hobj_set
    b es_exec_ns_method.handled

es_exec_ns_method.o_getdesc:
    mov x0, x23
    mov x1, x24
    adrp x2, s_getOwnPropDesc
    add x2, x2, :lo12:s_getOwnPropDesc
    mov w3, #24
    call str_eq
    cbz w8, es_exec_ns_method.o_getproto
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.handled
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #72
    add x3, x28, #80
    call val_to_str
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    ldr x2, [x28, #72]
    ldr x3, [x28, #80]
    mov x4, x28
    call vm_hobj_get_raw
    cbz w8, es_exec_ns_method.handled
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    str w8, [x28, #64]
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_ACCESSOR
    cmp w14, #19
    b.eq es_exec_ns_method.ogd_acc
    mov x0, x19
    ldr w1, [x28, #64]
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #3    // mov dword [rsp + 24 + VAL_TYPE], JVT_BOOL
    str w14, [x28, #24]
    mov x14, #1    // mov qword [rsp + 24 + VAL_DATA], 1
    str x14, [x28, #32]
    mov x0, x19
    ldr w1, [x28, #64]
    adrp x2, s_writable
    add x2, x2, :lo12:s_writable
    mov w3, #8
    add x4, x28, #24
    call vm_hobj_set
    b es_exec_ns_method.ogd_flags
es_exec_ns_method.ogd_acc:
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    cmp w8, #0
    b.mi es_exec_ns_method.ogd_s
    mov w14, #5    // mov dword [rsp + 24 + VAL_TYPE], JVT_FN
    str w14, [x28, #24]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov x0, x19
    ldr w1, [x28, #64]
    adrp x2, s_get
    add x2, x2, :lo12:s_get
    mov w3, #3
    add x4, x28, #24
    call vm_hobj_set
es_exec_ns_method.ogd_s:
    ldr w8, [x28, #12]    // mov eax, [rsp + VAL_DATA + 4]
    cmp w8, #0
    b.mi es_exec_ns_method.ogd_flags
    mov w14, #5    // mov dword [rsp + 24 + VAL_TYPE], JVT_FN
    str w14, [x28, #24]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov x0, x19
    ldr w1, [x28, #64]
    adrp x2, s_set
    add x2, x2, :lo12:s_set
    mov w3, #3
    add x4, x28, #24
    call vm_hobj_set
es_exec_ns_method.ogd_flags:
    mov w14, #3    // mov dword [rsp + 24 + VAL_TYPE], JVT_BOOL
    str w14, [x28, #24]
    mov x14, #1    // mov qword [rsp + 24 + VAL_DATA], 1
    str x14, [x28, #32]
    mov x0, x19
    ldr w1, [x28, #64]
    adrp x2, s_enumerable
    add x2, x2, :lo12:s_enumerable
    mov w3, #10
    add x4, x28, #24
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x28, #64]
    adrp x2, s_configurable
    add x2, x2, :lo12:s_configurable
    mov w3, #12
    add x4, x28, #24
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    ldr w8, [x28, #64]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

es_exec_ns_method.o_getproto:
    mov x0, x23
    mov x1, x24
    adrp x2, s_getPrototypeOf
    add x2, x2, :lo12:s_getPrototypeOf
    mov w3, #14
    call str_eq
    cbz w8, es_exec_ns_method.o_setproto
    mov x0, x22
    call val_set_js_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.ogp_arr
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x22
    call vm_hobj_get_raw
    cbnz w8, es_exec_ns_method.handled
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    ldr w8, [x19, #376]    // mov eax, [rbx + VM_PROTO_OBJ]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled
es_exec_ns_method.ogp_arr:
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_ns_method.ogp_fn
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    ldr w8, [x19, #380]    // mov eax, [rbx + VM_PROTO_ARR]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled
es_exec_ns_method.ogp_fn:
    ldr w8, [x21]    // mov eax, [r12 + PF_ARGS + VAL_TYPE]
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq es_exec_ns_method.ogp_fnp
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.ne es_exec_ns_method.handled
es_exec_ns_method.ogp_fnp:
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    ldr w8, [x19, #388]    // mov eax, [rbx + VM_PROTO_FN]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

es_exec_ns_method.o_setproto:
    mov x0, x23
    mov x1, x24
    adrp x2, s_setPrototypeOf
    add x2, x2, :lo12:s_setPrototypeOf
    mov w3, #14
    call str_eq
    cbz w8, es_exec_ns_method.o_hasown
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.handled
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.handled
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    add x4, x21, #24    // lea r8, [r12 + PF_ARGS + VAL_SIZE]
    call vm_hobj_set
    b es_exec_ns_method.handled

es_exec_ns_method.o_hasown:
    mov x0, x23
    mov x1, x24
    adrp x2, s_hasOwn
    add x2, x2, :lo12:s_hasOwn
    mov w3, #6
    call str_eq
    cbz w8, es_exec_ns_method.o_getnames
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.oho_r
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.oho_r
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call vm_hobj_has_own
es_exec_ns_method.oho_r:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

es_exec_ns_method.o_getnames:
    mov x0, x23
    mov x1, x24
    adrp x2, s_isExtensible
    add x2, x2, :lo12:s_isExtensible
    mov w3, #12
    call str_eq
    cbz w8, es_exec_ns_method.o_getnames_real
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.oie_ret
    ldr w3, [x21]    // mov ecx, [r12 + PF_ARGS + VAL_TYPE]
    cmp w3, #8    // cmp ecx, JVT_HOBJ
    b.eq es_exec_ns_method.oie_hobj
    cmp w3, #9    // cmp ecx, JVT_ARR
    b.eq es_exec_ns_method.oie_t
    cmp w3, #5    // cmp ecx, JVT_FN
    b.eq es_exec_ns_method.oie_t
    cmp w3, #18    // cmp ecx, JVT_NATIVE_FN
    b.eq es_exec_ns_method.oie_t
    cmp w3, #6    // cmp ecx, JVT_OBJ
    b.eq es_exec_ns_method.oie_t
    b es_exec_ns_method.oie_ret
es_exec_ns_method.oie_hobj:
    ldr w3, [x21, #8]    // mov ecx, [r12 + PF_ARGS + VAL_DATA]
    mov x13, #3872    // imul rdx, rcx, HOBJ_SIZE
    mul x2, x3, x13
    add x16, x19, x2    // test dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_FROZEN
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x80000
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b es_exec_ns_method.oie_ret
es_exec_ns_method.oie_t:
    mov w8, #1
es_exec_ns_method.oie_ret:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

es_exec_ns_method.o_getnames_real:
    mov x0, x23
    mov x1, x24
    adrp x2, s_getOwnPropNames
    add x2, x2, :lo12:s_getOwnPropNames
    mov w3, #19
    call str_eq
    cbz w8, es_exec_ns_method.miss
// Delegate to keys logic
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #64]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.handled
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x4, x19, x3    // lea r8, [rbx + VM_OBJS_OFF + rcx]
    add x4, x4, #4288512
    mov w3, #0
es_exec_ns_method.ogn_l:
    ldr w15, [x4]    // cmp ecx, [r8 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs es_exec_ns_method.handled
    mov x13, #40    // imul rax, rcx, PROP_SIZE
    mul x8, x3, x13
    add x16, x4, x8    // mov r9, [r8 + HOBJ_PROPS + rax + PROP_KEY_PTR]
    ldr x5, [x16, #24]
    add x16, x4, x8    // mov r10, [r8 + HOBJ_PROPS + rax + PROP_KEY_LEN]
    ldr x9, [x16, #32]
    cmp x9, #2
    b.lo es_exec_ns_method.ogn_p
    ldrh w14, [x5]
    mov w13, #24415
    cmp w14, w13
    b.eq es_exec_ns_method.ogn_n
es_exec_ns_method.ogn_p:
    stp x4, x3, [x28, #-16]!
    mov w14, #2    // mov dword [rsp + 16 + VAL_TYPE], JVT_STR
    str w14, [x28, #16]
    str x5, [x28, #24]    // mov [rsp + 16 + VAL_DATA], r9
    str x9, [x28, #32]    // mov [rsp + 16 + VAL_LEN], r10
    mov x0, x19
    ldr w1, [x28, #80]
    add x2, x28, #16
    call vm_harr_push
    ldp x4, x3, [x28], #16
es_exec_ns_method.ogn_n:
    add w3, w3, #1
    b es_exec_ns_method.ogn_l

// --- Array.from / Array.of ---
es_exec_ns_method.ns_array:
    mov x0, x23
    mov x1, x24
    adrp x2, s_from
    add x2, x2, :lo12:s_from
    mov w3, #4
    call str_eq
    cbz w8, es_exec_ns_method.na_of
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    str w8, [x28, #64]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    ldr w8, [x21]    // mov eax, [r12 + PF_ARGS + VAL_TYPE]
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq es_exec_ns_method.af_arr
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq es_exec_ns_method.af_str
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq es_exec_ns_method.af_hobj
    b es_exec_ns_method.handled
es_exec_ns_method.af_arr:
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r8d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    mov w3, #0
es_exec_ns_method.afa_l:
    cmp w3, w4
    b.hs es_exec_ns_method.handled
    stp x4, x3, [x28, #-16]!
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    mov w2, w3
    add x3, x28, #16
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #80]
    add x2, x28, #16
    call vm_harr_push
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b es_exec_ns_method.afa_l
es_exec_ns_method.af_str:
    ldr x4, [x21, #8]    // mov r8, [r12 + PF_ARGS + VAL_DATA]
    ldr x5, [x21, #16]    // mov r9, [r12 + PF_ARGS + VAL_LEN]
    mov w9, #0
es_exec_ns_method.afs_l:
    cmp x9, x5
    b.hs es_exec_ns_method.handled
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    mov x0, x19
    add x1, x4, x9
    mov w2, #1
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov x14, #1    // mov qword [rsp + 24 + VAL_LEN], 1
    str x14, [x28, #40]
    mov x0, x19
    ldr w1, [x28, #88]
    add x2, x28, #24
    call vm_harr_push
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, #1
    b es_exec_ns_method.afs_l
es_exec_ns_method.af_hobj:
// Set or array-like {length: N, 0: ..., 1: ...}
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_SET
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x200
    b.eq es_exec_ns_method.af_arrlike
    add x16, x19, x3    // mov r14d, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]  ; backing arr
    add x16, x16, #4288512
    ldr w23, [x16, #8]
    lsl x23, x23, #5
    add x16, x19, x23    // mov r8d, [rbx + VM_ARRS_OFF + r14 + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    lsr x23, x23, #5
    mov w3, #0
es_exec_ns_method.afset_l:
    cmp w3, w4
    b.hs es_exec_ns_method.handled
    stp x4, x3, [x28, #-16]!
    mov x0, x19
    mov w1, w23
    mov w2, w3
    add x3, x28, #16
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #80]
    add x2, x28, #16
    call vm_harr_push
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b es_exec_ns_method.afset_l
es_exec_ns_method.af_arrlike:
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_ns_method.handled
    mov x0, x28
    call val_to_int
    mov x4, x8
    mov w3, #0
es_exec_ns_method.afal_l:
    cmp x3, x4
    b.hs es_exec_ns_method.handled
    stp x4, x3, [x28, #-16]!
    mov x0, x3
    add x1, x28, #112
    call i64_to_dec
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    add x2, x28, #112
    mov x3, x8
    add x4, x28, #16
    call vm_hobj_get
    mov x0, x19
    ldr w1, [x28, #80]
    add x2, x28, #16
    call vm_harr_push
    ldp x4, x3, [x28], #16
    add x3, x3, #1
    b es_exec_ns_method.afal_l

es_exec_ns_method.na_of:
    mov x0, x23
    mov x1, x24
    adrp x2, s_of
    add x2, x2, :lo12:s_of
    mov w3, #2
    call str_eq
    cbz w8, es_exec_ns_method.miss
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #64]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    mov w3, #0
es_exec_ns_method.naof_l:
    ldr x15, [x21, #448]    // cmp rcx, [r12 + PF_ARGC]
    cmp x3, x15
    b.hs es_exec_ns_method.handled
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    mov x0, x19
    ldr w1, [x28, #72]
    add x2, x21, x8    // lea rdx, [r12 + PF_ARGS + rax]
    call vm_harr_push
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_exec_ns_method.naof_l

// --- String.fromCharCode / fromCodePoint ---
es_exec_ns_method.ns_string:
    mov x0, x23
    mov x1, x24
    adrp x2, s_fromCharCode
    add x2, x2, :lo12:s_fromCharCode
    mov w3, #12
    call str_eq
    cbnz w8, es_exec_ns_method.sfcc
    mov x0, x23
    mov x1, x24
    adrp x2, s_fromCodePoint
    add x2, x2, :lo12:s_fromCodePoint
    mov w3, #13
    call str_eq
    cbz w8, es_exec_ns_method.miss
es_exec_ns_method.sfcc:
    ldr x1, [x21, #448]    // mov rsi, [r12 + PF_ARGC]
    add x1, x1, #1
    mov x0, x19
    call vm_arena_alloc
    cbz x8, es_exec_ns_method.handled
    mov x23, x8
    mov w3, #0
es_exec_ns_method.sfcc_l:
    ldr x15, [x21, #448]    // cmp rcx, [r12 + PF_ARGC]
    cmp x3, x15
    b.hs es_exec_ns_method.sfcc_d
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    add x0, x21, x8    // lea rdi, [r12 + PF_ARGS + rax]
    call val_to_int
    ldr x3, [x28], #8
    strb w8, [x23, x3]
    add x3, x3, #1
    b es_exec_ns_method.sfcc_l
es_exec_ns_method.sfcc_d:
    strb wzr, [x23, x3]
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_exec_ns_method.handled

// --- Number.* ---
es_exec_ns_method.ns_number:
    mov x0, x23
    mov x1, x24
    adrp x2, s_isNaN
    add x2, x2, :lo12:s_isNaN
    mov w3, #5
    call str_eq
    cbz w8, es_exec_ns_method.nn_fin
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nn_b
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.ne es_exec_ns_method.nn_b
    ldr d0, [x21, #8]    // movsd xmm0, [r12 + PF_ARGS + VAL_DATA]
    fcmp d0, d0
    cset w12, vs
    bfi x8, x12, #0, #8
    b es_exec_ns_method.nn_b
es_exec_ns_method.nn_fin:
    mov x0, x23
    mov x1, x24
    adrp x2, s_isFinite
    add x2, x2, :lo12:s_isFinite
    mov w3, #8
    call str_eq
    cbz w8, es_exec_ns_method.nn_int
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nn_b
    ldr w3, [x21]    // mov ecx, [r12 + PF_ARGS + VAL_TYPE]
    cmp w3, #1    // cmp ecx, JVT_INT
    b.eq es_exec_ns_method.nn_b1
    cmp w3, #7    // cmp ecx, JVT_FLOAT
    b.ne es_exec_ns_method.nn_b
    ldr x8, [x21, #8]    // mov rax, [r12 + PF_ARGS + VAL_DATA]
    lsr x8, x8, #52
    and w8, w8, #0x7ff
    cmp w8, #2047
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b es_exec_ns_method.nn_b
es_exec_ns_method.nn_int:
    mov x0, x23
    mov x1, x24
    adrp x2, s_isInteger
    add x2, x2, :lo12:s_isInteger
    mov w3, #9
    call str_eq
    cbz w8, es_exec_ns_method.nn_pi
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nn_b
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_INT
    cmp w14, #1
    b.eq es_exec_ns_method.nn_b1
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_FLOAT
    cmp w14, #7
    b.ne es_exec_ns_method.nn_b
    ldr d0, [x21, #8]    // movsd xmm0, [r12 + PF_ARGS + VAL_DATA]
    fcmp d0, d0
    b.vs es_exec_ns_method.nn_b
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x3, d0
    tbnz w12, #31, .Lt3
    mov x3, #0x8000000000000000
.Lt3:
    scvtf d1, x3
    fcmp d0, d1
    cset w12, eq
    csinc w12, w12, wzr, vc
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b es_exec_ns_method.nn_b
es_exec_ns_method.nn_pi:
    mov x0, x23
    mov x1, x24
    adrp x2, s_parseInt
    add x2, x2, :lo12:s_parseInt
    mov w3, #8
    call str_eq
    cbz w8, es_exec_ns_method.nn_pf
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nn_pi_s
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
es_exec_ns_method.nn_pi_s:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled
es_exec_ns_method.nn_pf:
    mov x0, x23
    mov x1, x24
    adrp x2, s_parseFloat
    add x2, x2, :lo12:s_parseFloat
    mov w3, #10
    call str_eq
    cbz w8, es_exec_ns_method.miss
    movi v0.2d, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nn_pf_s
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
es_exec_ns_method.nn_pf_s:
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str d0, [x22, #8]    // movsd [r13 + VAL_DATA], xmm0
    b es_exec_ns_method.handled
es_exec_ns_method.nn_b1:
    mov w8, #1
es_exec_ns_method.nn_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

// --- Symbol.for / Symbol.keyFor ---
es_exec_ns_method.ns_symbol:
    mov x0, x23
    mov x1, x24
    adrp x2, s_for
    add x2, x2, :lo12:s_for
    mov w3, #3
    call str_eq
    cbz w8, es_exec_ns_method.ns_keyfor
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
// Search existing registered symbols
    mov w23, #0
es_exec_ns_method.sf_l:
    ldr w15, [x19, #408]    // cmp r14d, [rbx + VM_SYM_COUNT]
    cmp w23, w15
    b.hs es_exec_ns_method.sf_new
    mov x13, #24    // imul rcx, r14, SYM_SIZE
    mul x3, x23, x13
    add x4, x19, x3    // lea r8, [rbx + VM_SYMS_OFF + rcx]
    add x4, x4, #4280320
    add x4, x4, #256
    // cmp dword [r8 + SYM_IS_REG], 0
    ldr w14, [x4, #16]
    cbz w14, es_exec_ns_method.sf_n
    ldr x8, [x28, #8]
    ldr x14, [x4, #8]    // cmp [r8 + SYM_DESC_LEN], rax
    cmp x14, x8
    b.ne es_exec_ns_method.sf_n
    ldr x0, [x4]    // mov rdi, [r8 + SYM_DESC_PTR]
    mov x1, x8
    ldr x2, [x28]
    mov x3, x8
    call str_eq
    cbnz w8, es_exec_ns_method.sf_hit
es_exec_ns_method.sf_n:
    add w23, w23, #1
    b es_exec_ns_method.sf_l
es_exec_ns_method.sf_new:
    ldr w23, [x19, #408]    // mov r14d, [rbx + VM_SYM_COUNT]
    cmp w23, #256    // cmp r14d, VM_MAX_SYMS
    b.hs es_exec_ns_method.handled
    ldr w14, [x19, #408]    // inc dword [rbx + VM_SYM_COUNT]
    add w14, w14, #1
    str w14, [x19, #408]
    mov x13, #24    // imul rcx, r14, SYM_SIZE
    mul x3, x23, x13
    add x4, x19, x3    // lea r8, [rbx + VM_SYMS_OFF + rcx]
    add x4, x4, #4280320
    add x4, x4, #256
    ldr x8, [x28]
    str x8, [x4]    // mov [r8 + SYM_DESC_PTR], rax
    ldr x8, [x28, #8]
    str x8, [x4, #8]    // mov [r8 + SYM_DESC_LEN], rax
    mov w14, #1    // mov dword [r8 + SYM_IS_REG], 1
    str w14, [x4, #16]
es_exec_ns_method.sf_hit:
    add w23, w23, #1
    mov w14, #16    // mov dword [r13 + VAL_TYPE], JVT_SYMBOL
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ns_method.handled

es_exec_ns_method.ns_keyfor:
    mov x0, x23
    mov x1, x24
    adrp x2, s_keyFor
    add x2, x2, :lo12:s_keyFor
    mov w3, #6
    call str_eq
    cbz w8, es_exec_ns_method.miss
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nkf_terr
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_SYMBOL
    cmp w14, #16
    b.eq es_exec_ns_method.nkf_sym
es_exec_ns_method.nkf_terr:
    mov x0, x19
    mov w1, #43    // mov esi, OBJ_TYPEERROR_CTOR
    adrp x2, s_err_not_obj
    add x2, x2, :lo12:s_err_not_obj
    mov w3, #25
    call es_throw_err
    b es_exec_ns_method.handled
es_exec_ns_method.nkf_sym:
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cbz w8, es_exec_ns_method.handled
    sub w8, w8, #1
    ldr w15, [x19, #408]    // cmp eax, [rbx + VM_SYM_COUNT]
    cmp w8, w15
    b.hs es_exec_ns_method.handled
    mov x13, #24    // imul rcx, rax, SYM_SIZE
    mul x3, x8, x13
    add x4, x19, x3    // lea r8, [rbx + VM_SYMS_OFF + rcx]
    add x4, x4, #4280320
    add x4, x4, #256
    // cmp dword [r8 + SYM_IS_REG], 0
    ldr w14, [x4, #16]
    cbz w14, es_exec_ns_method.handled
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    ldr x8, [x4]    // mov rax, [r8 + SYM_DESC_PTR]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x4, #8]    // mov rax, [r8 + SYM_DESC_LEN]
    str x8, [x22, #16]    // mov [r13 + VAL_LEN], rax
    b es_exec_ns_method.handled

// --- Reflect.* ---
es_exec_ns_method.ns_reflect:
    mov x0, x23
    mov x1, x24
    adrp x2, s_get
    add x2, x2, :lo12:s_get
    mov w3, #3
    call str_eq
    cbz w8, es_exec_ns_method.rf_set
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.handled
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    mov x4, x22
    call vm_hobj_get
    b es_exec_ns_method.handled
es_exec_ns_method.rf_set:
    mov x0, x23
    mov x1, x24
    adrp x2, s_set
    add x2, x2, :lo12:s_set
    mov w3, #3
    call str_eq
    cbz w8, es_exec_ns_method.rf_has
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo es_exec_ns_method.rf_b
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.rf_b
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
// Check Proxy set trap so booleanTrapResult == false returns false!
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_ns_method.rf_b_false
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x23, x19, x3    // lea r14, [rbx + VM_OBJS_OFF + rcx]
    add x23, x23, #4288512
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_PROXY
    tst w14, #0x10000
    b.eq es_exec_ns_method.rf_set_plain
    ldr w1, [x23, #16]    // mov esi, [r14 + HOBJ_EXTRA2]
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs es_exec_ns_method.rf_set_plain
    mov x0, x19
    adrp x2, s_set
    add x2, x2, :lo12:s_set
    mov w3, #3
    add x4, x28, #16
    call vm_hobj_get_raw
    cbz w8, es_exec_ns_method.rf_set_pfwd
// Call handler.set(target, prop, value, receiver) with this = handler!
    sub x28, x28, #160
    mov w14, #8    // mov dword [rsp + 0 + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr x8, [x23, #8]    // mov rax, [r14 + HOBJ_EXTRA]
    str x8, [x28, #8]    // mov [rsp + 0 + VAL_DATA], rax
    mov w14, #2    // mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    ldr x8, [x28, #160]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    ldr x8, [x28, #168]
    str x8, [x28, #40]    // mov [rsp + 24 + VAL_LEN], rax
    add x0, x28, #48
    add x1, x21, #48    // lea rsi, [r12 + PF_ARGS + VAL_SIZE*2]
    call val_copy
    add x0, x28, #72
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 4
    cmp x14, #4
    b.lo es_exec_ns_method.rfs_recv
    add x1, x21, #72    // lea rsi, [r12 + PF_ARGS + VAL_SIZE*3]
es_exec_ns_method.rfs_recv:
    call val_copy
// this = handler at [rsp + 96]
    mov w14, #8    // mov dword [rsp + 96 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #96]
    ldr x8, [x23, #16]    // mov rax, [r14 + HOBJ_EXTRA2]
    str x8, [x28, #104]    // mov [rsp + 96 + VAL_DATA], rax
    str xzr, [x28, #112]    // mov qword [rsp + 96 + VAL_LEN], 0
    mov x0, x19
    add x1, x28, #176
    add x2, x28, #96
    mov x3, x28
    mov w4, #4
    add x5, x28, #120
    call js_call_val
    add x0, x28, #120
    call val_is_truthy
    add x28, x28, #160
    b es_exec_ns_method.rf_b
es_exec_ns_method.rf_set_pfwd:
    mov x0, x19
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    add x4, x21, #48    // lea r8, [r12 + PF_ARGS + VAL_SIZE*2]
    call vm_hobj_set
    cmp w8, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b es_exec_ns_method.rf_b
es_exec_ns_method.rf_b_false:
    mov w8, #0
    b es_exec_ns_method.rf_b
es_exec_ns_method.rf_set_plain:
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    add x4, x21, #48    // lea r8, [r12 + PF_ARGS + VAL_SIZE*2]
    call vm_hobj_set
    cmp w8, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b es_exec_ns_method.rf_b
es_exec_ns_method.rf_has:
    mov x0, x23
    mov x1, x24
    adrp x2, s_has
    add x2, x2, :lo12:s_has
    mov w3, #3
    call str_eq
    cbz w8, es_exec_ns_method.rf_del
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.rf_b
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.rf_b
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    add x4, x28, #16
    call vm_hobj_get
    b es_exec_ns_method.rf_b
es_exec_ns_method.rf_del:
    mov x0, x23
    mov x1, x24
    adrp x2, s_deleteProperty
    add x2, x2, :lo12:s_deleteProperty
    mov w3, #14
    call str_eq
    cbz w8, es_exec_ns_method.rf_apply
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.rf_b
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.rf_b
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call vm_hobj_delete
    mov w8, #1
    b es_exec_ns_method.rf_b
es_exec_ns_method.rf_apply:
    mov x0, x23
    mov x1, x24
    adrp x2, s_apply
    add x2, x2, :lo12:s_apply
    mov w3, #5
    call str_eq
    cbz w8, es_exec_ns_method.rf_own
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo es_exec_ns_method.handled
// Reflect.apply(target, thisArg, argsList)
    mov w4, #0
    mov w5, #0
    ldr w14, [x21, #48]    // cmp dword [r12 + PF_ARGS + VAL_SIZE*2 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_ns_method.rfa_go
    ldr w8, [x21, #56]    // mov eax, [r12 + PF_ARGS + VAL_SIZE*2 + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r8d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    add x16, x19, x8    // mov r9, [rbx + VM_ARRS_OFF + rax + HARR_DATA]
    add x16, x16, #3686400
    ldr x5, [x16, #3336]
es_exec_ns_method.rfa_go:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x21, #24    // lea rdx, [r12 + PF_ARGS + VAL_SIZE]
    mov x3, x5
    mov x5, x22
    call js_call_val
    b es_exec_ns_method.handled
es_exec_ns_method.rf_own:
    mov x0, x23
    mov x1, x24
    adrp x2, s_ownKeys
    add x2, x2, :lo12:s_ownKeys
    mov w3, #7
    call str_eq
    cbz w8, es_exec_ns_method.miss
    b es_exec_ns_method.o_getnames
es_exec_ns_method.rf_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

// --- Promise.all / Promise.race / Promise.allSettled ---
es_exec_ns_method.ns_promise:
    mov x0, x23
    mov x1, x24
    adrp x2, s_all
    add x2, x2, :lo12:s_all
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_ns_method.prom_all
    mov x0, x23
    mov x1, x24
    adrp x2, s_race
    add x2, x2, :lo12:s_race
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_ns_method.prom_race
    mov x0, x23
    mov x1, x24
    adrp x2, s_allSettled
    add x2, x2, :lo12:s_allSettled
    mov w3, #10
    call str_eq
    cbnz w8, es_exec_ns_method.prom_allsettled
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_any
    add x2, x2, :lo12:sv10_any
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_ns_method.prom_any
    b es_exec_ns_method.miss

es_exec_ns_method.prom_allsettled:
// Promise.allSettled(arr) -> [{ status: "fulfilled", value } | { status: "rejected", reason }]
    mov x0, x19
    call vm_drain_microtasks
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #64]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.pa_wrap
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_ns_method.pa_wrap
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    mov w24, #0
es_exec_ns_method.pas_l:
    cmp w24, w23
    b.hs es_exec_ns_method.pa_wrap
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    mov w2, w24
    mov x3, x28
    call vm_harr_get
    str wzr, [x28, #72]    // is_rej = 0
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.pas_mk
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    add x16, x16, #4288512
    ldr w2, [x16, #4]
    tst w2, #0x2    // test edx, OBJF_PROMISE
    b.eq es_exec_ns_method.pas_mk
    tst w2, #0x20    // test edx, OBJF_REJECTED
    b.ne es_exec_ns_method.pas_is_rej
    mov x0, x19
    mov w1, w8
    adrp x2, s_pv_key_es
    add x2, x2, :lo12:s_pv_key_es
    mov w3, #3
    mov x4, x28
    call vm_hobj_get
    b es_exec_ns_method.pas_mk
es_exec_ns_method.pas_is_rej:
    mov w14, #1
    str w14, [x28, #72]
    mov x0, x19
    mov w1, w8
    adrp x2, s_dunder_err_es
    add x2, x2, :lo12:s_dunder_err_es
    mov w3, #5
    mov x4, x28
    call vm_hobj_get
es_exec_ns_method.pas_mk:
    mov x0, x19
    call vm_hobj_new
    str w8, [x28, #68]
    ldr w14, [x28, #72]
    cbnz w14, es_exec_ns_method.pas_set_rej
    mov w14, #2    // mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    adrp x8, sv10_fulfilled
    add x8, x8, :lo12:sv10_fulfilled
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov x14, #9    // mov qword [rsp + 24 + VAL_LEN], 9
    str x14, [x28, #40]
    mov x0, x19
    ldr w1, [x28, #68]
    adrp x2, s_status
    add x2, x2, :lo12:s_status
    mov w3, #6
    add x4, x28, #24
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x28, #68]
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    b es_exec_ns_method.pas_push
es_exec_ns_method.pas_set_rej:
    mov w14, #2    // mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    adrp x8, sv10_rejected
    add x8, x8, :lo12:sv10_rejected
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov x14, #8    // mov qword [rsp + 24 + VAL_LEN], 8
    str x14, [x28, #40]
    mov x0, x19
    ldr w1, [x28, #68]
    adrp x2, s_status
    add x2, x2, :lo12:s_status
    mov w3, #6
    add x4, x28, #24
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x28, #68]
    adrp x2, sv10_reason
    add x2, x2, :lo12:sv10_reason
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
es_exec_ns_method.pas_push:
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr w8, [x28, #68]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov x0, x19
    ldr w1, [x28, #64]
    add x2, x28, #24
    call vm_harr_push
    add w24, w24, #1
    b es_exec_ns_method.pas_l

es_exec_ns_method.prom_any:
// Promise.any(arr): resolves with first fulfilled promise/value, else rejects!
    mov x0, x19
    call vm_drain_microtasks
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.pany_rej
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_ns_method.pany_rej
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    mov w24, #0
es_exec_ns_method.pany_l:
    cmp w24, w23
    b.hs es_exec_ns_method.pany_rej
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    mov w2, w24
    mov x3, x28
    call vm_harr_get
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.pany_ok
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    add x16, x16, #4288512
    ldr w2, [x16, #4]
    tst w2, #0x2    // test edx, OBJF_PROMISE
    b.eq es_exec_ns_method.pany_ok
    tst w2, #0x20    // test edx, OBJF_REJECTED
    b.ne es_exec_ns_method.pany_n
    mov x0, x19
    mov w1, w8
    adrp x2, s_pv_key_es
    add x2, x2, :lo12:s_pv_key_es
    mov w3, #3
    mov x4, x28
    call vm_hobj_get
es_exec_ns_method.pany_ok:
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_ns_method.handled
es_exec_ns_method.pany_n:
    add w24, w24, #1
    b es_exec_ns_method.pany_l
es_exec_ns_method.pany_rej:
    mov x0, x28
    call val_set_null
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_make_rejected
    b es_exec_ns_method.handled

es_exec_ns_method.prom_all:
    mov x0, x19
    call vm_drain_microtasks
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #64]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.pa_wrap
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_ns_method.pa_wrap
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    mov w24, #0
es_exec_ns_method.pa_l:
    cmp w24, w23
    b.hs es_exec_ns_method.pa_wrap
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    mov w2, w24
    mov x3, x28
    call vm_harr_get
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.pa_push
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    add x16, x16, #4288512
    ldr w2, [x16, #4]
    tst w2, #0x2    // test edx, OBJF_PROMISE
    b.eq es_exec_ns_method.pa_push
    tst w2, #0x20    // test edx, OBJF_REJECTED
    b.ne es_exec_ns_method.pa_rej
    mov x0, x19
    mov w1, w8
    adrp x2, s_pv_key_es
    add x2, x2, :lo12:s_pv_key_es
    mov w3, #3
    mov x4, x28
    call vm_hobj_get
es_exec_ns_method.pa_push:
    mov x0, x19
    ldr w1, [x28, #64]
    mov x2, x28
    call vm_harr_push
    add w24, w24, #1
    b es_exec_ns_method.pa_l
es_exec_ns_method.pa_rej:
    mov x0, x19
    mov w1, w8
    adrp x2, s_dunder_err_es
    add x2, x2, :lo12:s_dunder_err_es
    mov w3, #5
    mov x4, x28
    call vm_hobj_get
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_make_rejected
    b es_exec_ns_method.handled
es_exec_ns_method.pa_wrap:
    mov w14, #9    // mov dword [rsp + VAL_TYPE], JVT_ARR
    str w14, [x28]
    ldr w8, [x28, #64]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_ns_method.handled

es_exec_ns_method.prom_race:
    mov x0, x19
    call vm_drain_microtasks
    mov x0, x28
    call val_set_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.pr_w
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_ns_method.pr_w
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    mov w2, #0
    mov x3, x28
    call vm_harr_get
es_exec_ns_method.pr_w:
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_ns_method.handled

// --- Date.now() / performance.now() ---
es_exec_ns_method.ns_date:
    mov x0, x23
    mov x1, x24
    adrp x2, s_now
    add x2, x2, :lo12:s_now
    mov w3, #3
    call str_eq
    cbz w8, es_exec_ns_method.miss
    call sys_now_us
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    movz x3, #0xa800
    movk x3, #0x76da, lsl #16
    movk x3, #0x19b, lsl #32
    add x8, x8, x3
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

es_exec_ns_method.ns_perf:
    mov x0, x23
    mov x1, x24
    adrp x2, s_now
    add x2, x2, :lo12:s_now
    mov w3, #3
    call str_eq
    cbz w8, es_exec_ns_method.miss
    call sys_now_us
    scvtf d0, x8
    adrp x16, es_f64_1000
    ldr d16, [x16, :lo12:es_f64_1000]
    fdiv d0, d0, d16
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str d0, [x22, #8]    // movsd [r13 + VAL_DATA], xmm0
    b es_exec_ns_method.handled

// --- console.warn / error / info / debug ---
es_exec_ns_method.ns_console:
    mov x0, x23
    mov x1, x24
    adrp x2, s_warn
    add x2, x2, :lo12:s_warn
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_ns_method.nc_print
    mov x0, x23
    mov x1, x24
    adrp x2, s_error
    add x2, x2, :lo12:s_error
    mov w3, #5
    call str_eq
    cbnz w8, es_exec_ns_method.nc_print
    mov x0, x23
    mov x1, x24
    adrp x2, s_info
    add x2, x2, :lo12:s_info
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_ns_method.nc_print
    mov x0, x23
    mov x1, x24
    adrp x2, s_debug
    add x2, x2, :lo12:s_debug
    mov w3, #5
    call str_eq
    cbz w8, es_exec_ns_method.miss
es_exec_ns_method.nc_print:
    mov w23, #0
es_exec_ns_method.nc_l:
    ldr x15, [x21, #448]    // cmp r14, [r12 + PF_ARGC]
    cmp x23, x15
    b.hs es_exec_ns_method.nc_nl
    cbz w23, es_exec_ns_method.nc_ns
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, s_sp
    add x1, x1, :lo12:s_sp
    mov w2, #1
    call sys_write_all
es_exec_ns_method.nc_ns:
    mov x13, #24    // imul rax, r14, VAL_SIZE
    mul x8, x23, x13
    mov x0, x19
    add x1, x21, x8    // lea rsi, [r12 + PF_ARGS + rax]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov w0, #2    // mov edi, STDERR_FD
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call sys_write_all
    add w23, w23, #1
    b es_exec_ns_method.nc_l
es_exec_ns_method.nc_nl:
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, s_nl
    add x1, x1, :lo12:s_nl
    mov w2, #1
    call sys_write_all
    b es_exec_ns_method.handled

// --- history.pushState / replaceState / back / forward ---
es_exec_ns_method.ns_history:
    mov x0, x23
    mov x1, x24
    adrp x2, s_pushState
    add x2, x2, :lo12:s_pushState
    mov w3, #9
    call str_eq
    cbnz w8, es_exec_ns_method.nh_push
    mov x0, x23
    mov x1, x24
    adrp x2, s_replaceState
    add x2, x2, :lo12:s_replaceState
    mov w3, #12
    call str_eq
    cbnz w8, es_exec_ns_method.nh_repl
    mov x0, x23
    mov x1, x24
    adrp x2, s_back
    add x2, x2, :lo12:s_back
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_ns_method.handled
    mov x0, x23
    mov x1, x24
    adrp x2, s_forward
    add x2, x2, :lo12:s_forward
    mov w3, #7
    call str_eq
    cbnz w8, es_exec_ns_method.handled
    b es_exec_ns_method.miss
es_exec_ns_method.nh_push:
    adrp x16, g_hist_len
    ldr w14, [x16, :lo12:g_hist_len]
    add w14, w14, #1
    str w14, [x16, :lo12:g_hist_len]
es_exec_ns_method.nh_repl:
// arg0 = state, arg2 = url (optional)
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nh_url
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    call json_stringify_val
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.ne es_exec_ns_method.nh_url
    ldr x2, [x28, #16]    // mov rdx, [rsp + VAL_LEN]
    cmp x2, #511
    b.ls es_exec_ns_method.nh_sl
    mov w2, #511
es_exec_ns_method.nh_sl:
    adrp x16, g_hist_state_len
    str w2, [x16, :lo12:g_hist_state_len]
    adrp x0, g_hist_state_str
    add x0, x0, :lo12:g_hist_state_str
    ldr x1, [x28, #8]    // mov rsi, [rsp + VAL_DATA]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    adrp x8, g_hist_state_str
    add x8, x8, :lo12:g_hist_state_str
    strb wzr, [x8, x2]
es_exec_ns_method.nh_url:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo es_exec_ns_method.handled
    // cmp dword [r12 + PF_ARGS + VAL_SIZE*2 + VAL_TYPE], JVT_NULL
    ldr w14, [x21, #48]
    cbz w14, es_exec_ns_method.handled
    mov x0, x19
    add x1, x21, #48    // lea rsi, [r12 + PF_ARGS + VAL_SIZE*2]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x28]
    ldr x1, [x28, #8]
    add x2, x21, #520    // lea rdx, [r12 + PF_SCRATCH]
    mov w3, #1020
    mov x4, x19
    call es_resolve_href
    mov w14, #1
    adrp x16, g_loc_synced
    str w14, [x16, :lo12:g_loc_synced]
    cmp x8, #0
    b.le es_exec_ns_method.nh_raw
    adrp x16, g_loc_href_len
    str w8, [x16, :lo12:g_loc_href_len]
    adrp x0, g_loc_href
    add x0, x0, :lo12:g_loc_href
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    mov x2, x8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    adrp x3, g_loc_href
    add x3, x3, :lo12:g_loc_href
    strb wzr, [x3, x8]
    b es_exec_ns_method.handled
es_exec_ns_method.nh_raw:
    ldr x2, [x28, #8]
    cmp x2, #1020
    b.ls es_exec_ns_method.nh_rl
    mov w2, #1020
es_exec_ns_method.nh_rl:
    adrp x16, g_loc_href_len
    str w2, [x16, :lo12:g_loc_href_len]
    adrp x0, g_loc_href
    add x0, x0, :lo12:g_loc_href
    ldr x1, [x28]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    adrp x3, g_loc_href
    add x3, x3, :lo12:g_loc_href
    strb wzr, [x3, x2]
    b es_exec_ns_method.handled

// --- sessionStorage ---
es_exec_ns_method.ns_sessionstorage:
    mov x0, x23
    mov x1, x24
    adrp x2, s_clear
    add x2, x2, :lo12:s_clear
    mov w3, #5
    call str_eq
    cbz w8, es_exec_ns_method.ss_get
    adrp x0, g_session_storage
    add x0, x0, :lo12:g_session_storage
    mov w1, #20480    // mov esi, SS_MAX_ENTRIES * SS_ENTRY_SIZE
    call mem_zero
    b es_exec_ns_method.handled
es_exec_ns_method.ss_get:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x23
    mov x1, x24
    adrp x2, s_getItem
    add x2, x2, :lo12:s_getItem
    mov w3, #7
    call str_eq
    cbz w8, es_exec_ns_method.ss_set
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call es_exec_ns_method.ss_find
    cbz x8, es_exec_ns_method.ss_null
    mov x0, x19
    add x1, x8, #80    // lea rsi, [rax + SS_VAL]
    ldr w2, [x8, #8]    // mov edx, [rax + SS_VAL_LEN]
    str x2, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_exec_ns_method.handled
es_exec_ns_method.ss_null:
    mov x0, x22
    call val_set_js_null
    b es_exec_ns_method.handled
es_exec_ns_method.ss_set:
    mov x0, x23
    mov x1, x24
    adrp x2, s_setItem
    add x2, x2, :lo12:s_setItem
    mov w3, #7
    call str_eq
    cbz w8, es_exec_ns_method.ss_rem
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.handled
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #16
    add x3, x28, #24
    call val_to_str
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call es_exec_ns_method.ss_find
    cbnz x8, es_exec_ns_method.ss_upd
// Claim free slot
    mov w3, #0
    adrp x4, g_session_storage
    add x4, x4, :lo12:g_session_storage
es_exec_ns_method.ss_fl:
    cmp w3, #64    // cmp ecx, SS_MAX_ENTRIES
    b.hs es_exec_ns_method.handled
    mov x13, #320    // imul rdx, rcx, SS_ENTRY_SIZE
    mul x2, x3, x13
    // cmp dword [r8 + rdx + SS_ACTIVE], 0
    ldr w14, [x4, x2]
    cbz w14, es_exec_ns_method.ss_fc
    add w3, w3, #1
    b es_exec_ns_method.ss_fl
es_exec_ns_method.ss_fc:
    add x8, x4, x2
    mov w14, #1    // mov dword [rax + SS_ACTIVE], 1
    str w14, [x8]
    ldr x2, [x28, #8]
    cmp x2, #63
    b.ls es_exec_ns_method.ss_kl
    mov w2, #63
es_exec_ns_method.ss_kl:
    str w2, [x8, #4]    // mov [rax + SS_KEY_LEN], edx
    str x8, [x28, #-8]!
    add x0, x8, #16    // lea rdi, [rax + SS_KEY]
    ldr x1, [x28, #8]
    call mem_copy
    ldr x8, [x28], #8
es_exec_ns_method.ss_upd:
    ldr x2, [x28, #24]
    cmp x2, #239
    b.ls es_exec_ns_method.ss_vl
    mov w2, #239
es_exec_ns_method.ss_vl:
    str w2, [x8, #8]    // mov [rax + SS_VAL_LEN], edx
    str x8, [x28, #-8]!
    add x0, x8, #80    // lea rdi, [rax + SS_VAL]
    ldr x1, [x28, #24]
    call mem_copy
    ldr x8, [x28], #8
    b es_exec_ns_method.handled
es_exec_ns_method.ss_rem:
    mov x0, x23
    mov x1, x24
    adrp x2, s_removeItem
    add x2, x2, :lo12:s_removeItem
    mov w3, #10
    call str_eq
    cbz w8, es_exec_ns_method.handled
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call es_exec_ns_method.ss_find
    cbz x8, es_exec_ns_method.handled
    str wzr, [x8]    // mov dword [rax + SS_ACTIVE], 0
    b es_exec_ns_method.handled
es_exec_ns_method.ss_find:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov w19, #0
es_exec_ns_method.ssf_l:
    cmp w19, #64    // cmp ebx, SS_MAX_ENTRIES
    b.hs es_exec_ns_method.ssf_no
    adrp x8, g_session_storage
    add x8, x8, :lo12:g_session_storage
    mov x13, #320    // imul rcx, rbx, SS_ENTRY_SIZE
    mul x3, x19, x13
    add x3, x8, x3
    // cmp dword [rcx + SS_ACTIVE], 0
    ldr w14, [x3]
    cbz w14, es_exec_ns_method.ssf_n
    ldr w14, [x3, #4]    // cmp [rcx + SS_KEY_LEN], r13d
    cmp w14, w22
    b.ne es_exec_ns_method.ssf_n
    str x3, [x28, #-8]!
    add x0, x3, #16    // lea rdi, [rcx + SS_KEY]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldr x3, [x28], #8
    cbnz w8, es_exec_ns_method.ssf_hit
es_exec_ns_method.ssf_n:
    add w19, w19, #1
    b es_exec_ns_method.ssf_l
es_exec_ns_method.ssf_hit:
    mov x8, x3
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
es_exec_ns_method.ssf_no:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// --- navigator.serviceWorker.register(url) -> sw_register ---
es_exec_ns_method.ns_sw:
    mov x0, x23
    mov x1, x24
    adrp x2, s_register
    add x2, x2, :lo12:s_register
    mov w3, #8
    call str_eq
    cbz w8, es_exec_ns_method.miss
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x19
    call es_sync_loc
    adrp x0, g_loc_href
    add x0, x0, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w1, [x16, :lo12:g_loc_href_len]
    ldr x2, [x28]
    ldr w3, [x28, #8]
    call sw_register
// Return resolved Promise with registration object
    mov x0, x19
    call vm_hobj_new
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov x0, x19
    add x1, x28, #24
    mov x2, x22
    call vm_promise_wrap
    b es_exec_ns_method.handled

// --- caches.open(name) -> Promise<Cache> ---
es_exec_ns_method.ns_caches:
    mov x0, x23
    mov x1, x24
    adrp x2, s_open
    add x2, x2, :lo12:s_open
    mov w3, #4
    call str_eq
    cbz w8, es_exec_ns_method.miss
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    mov w23, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_SWCACHE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x10000000
    str w14, [x16, #4]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nc_w
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_cname
    add x2, x2, :lo12:s_dunder_cname
    mov w3, #7
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set
es_exec_ns_method.nc_w:
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_ns_method.handled

// --- indexedDB.open(name) -> IDBOpenDBRequest ---
es_exec_ns_method.ns_idb:
    mov x0, x23
    mov x1, x24
    adrp x2, s_open
    add x2, x2, :lo12:s_open
    mov w3, #4
    call str_eq
    cbz w8, es_exec_ns_method.miss
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x28]
    str xzr, [x28, #8]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nidb_o
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
es_exec_ns_method.nidb_o:
    ldr x0, [x28]
    ldr w1, [x28, #8]
    call storage_idb_open
    mov w24, w8    // db_id
// Create DB object (also acts as request with .result = self so both sync & async patterns work!)
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    mov w23, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_IDBDB
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x20000000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    str x23, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r14
    mov x0, x19
    mov w1, w23
    adrp x2, s_result
    add x2, x2, :lo12:s_result
    mov w3, #6
    add x4, x28, #24
    call vm_hobj_set
// Expose method properties so `typeof db.transaction === "function"` passes
    mov w14, #18    // mov dword [rsp + 24 + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28, #24]
    str wzr, [x28, #28]    // mov dword [rsp + 24 + VAL_EXTRA], 0
    str xzr, [x28, #32]    // mov qword [rsp + 24 + VAL_DATA], 0
    str xzr, [x28, #40]    // mov qword [rsp + 24 + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_transaction
    add x2, x2, :lo12:s_transaction
    mov w3, #11
    add x4, x28, #24
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_createObjStore
    add x2, x2, :lo12:s_createObjStore
    mov w3, #17
    add x4, x28, #24
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_put
    add x2, x2, :lo12:s_put
    mov w3, #3
    add x4, x28, #24
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_getAll
    add x2, x2, :lo12:s_getAll
    mov w3, #6
    add x4, x28, #24
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ns_method.handled

// --- Math.* extras: pow, trunc, sign, clz32, random ---
es_exec_ns_method.ns_math:
    mov x0, x23
    mov x1, x24
    adrp x2, s_pow
    add x2, x2, :lo12:s_pow
    mov w3, #3
    call str_eq
    cbz w8, es_exec_ns_method.nm_trunc
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.handled
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov x4, x8
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    mov x5, x8
    cmp x5, #0
    b.mi es_exec_ns_method.nm_pow_f
    mov w8, #1
es_exec_ns_method.nmp_l:
    cbz x5, es_exec_ns_method.nmp_d
    tst x5, #0x1
    b.eq es_exec_ns_method.nmp_sq
    mul x8, x4, x8
es_exec_ns_method.nmp_sq:
    mul x4, x4, x4
    lsr x5, x5, #1
    b es_exec_ns_method.nmp_l
es_exec_ns_method.nmp_d:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled
es_exec_ns_method.nm_pow_f:
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    mov v1.d[0], v0.d[0]
    mov w8, #1
    scvtf d0, x8
    neg x5, x5
es_exec_ns_method.nmpf_l:
    cbz x5, es_exec_ns_method.nmpf_d
    fdiv d0, d0, d1
    sub x5, x5, #1
    b es_exec_ns_method.nmpf_l
es_exec_ns_method.nmpf_d:
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str d0, [x22, #8]    // movsd [r13 + VAL_DATA], xmm0
    b es_exec_ns_method.handled
es_exec_ns_method.nm_trunc:
    mov x0, x23
    mov x1, x24
    adrp x2, s_trunc
    add x2, x2, :lo12:s_trunc
    mov w3, #5
    call str_eq
    cbz w8, es_exec_ns_method.nm_sign
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt4
    mov x8, #0x8000000000000000
.Lt4:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled
es_exec_ns_method.nm_sign:
    mov x0, x23
    mov x1, x24
    adrp x2, s_sign
    add x2, x2, :lo12:s_sign
    mov w3, #4
    call str_eq
    cbz w8, es_exec_ns_method.nm_clz
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nms_s
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_f64
    movi v1.2d, #0
    fcmp d0, d1
    b.eq es_exec_ns_method.nms_s
    b.vs es_exec_ns_method.nms_s
    b.gt es_exec_ns_method.nms_p
    mov x8, #-1
    b es_exec_ns_method.nms_s
es_exec_ns_method.nms_p:
    mov w8, #1
es_exec_ns_method.nms_s:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled
es_exec_ns_method.nm_clz:
    mov x0, x23
    mov x1, x24
    adrp x2, s_clz32
    add x2, x2, :lo12:s_clz32
    mov w3, #5
    call str_eq
    cbz w8, es_exec_ns_method.nm_rand
    mov w8, #32
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.nmc_s
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cbz w8, es_exec_ns_method.nmc_32
    clz w3, w8
    eor w3, w3, #31
    mov w8, #31
    sub w8, w8, w3
    b es_exec_ns_method.nmc_s
es_exec_ns_method.nmc_32:
    mov w8, #32
es_exec_ns_method.nmc_s:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled
es_exec_ns_method.nm_rand:
    mov x0, x23
    mov x1, x24
    adrp x2, s_random
    add x2, x2, :lo12:s_random
    mov w3, #6
    call str_eq
    cbz w8, es_exec_ns_method.miss
    adrp x16, g_prng_state
    ldr x8, [x16, :lo12:g_prng_state]
    mov x3, x8
    lsl x3, x3, #13
    eor x8, x8, x3
    mov x3, x8
    lsr x3, x3, #7
    eor x8, x8, x3
    mov x3, x8
    lsl x3, x3, #17
    eor x8, x8, x3
    adrp x16, g_prng_state
    str x8, [x16, :lo12:g_prng_state]
    mov w8, w8    // 32-bit unsigned
    scvtf d0, x8
    adrp x16, es_f64_max_u32
    ldr d16, [x16, :lo12:es_f64_max_u32]
    fdiv d0, d0, d16
    mov w14, #7    // mov dword [r13 + VAL_TYPE], JVT_FLOAT
    str w14, [x22]
    str d0, [x22, #8]    // movsd [r13 + VAL_DATA], xmm0
    b es_exec_ns_method.handled

// --- navigator.gpu.* (WebGPU) ---
es_exec_ns_method.ns_nav_gpu:
    mov x0, x23
    mov x1, x24
    adrp x2, s_requestAdapter
    add x2, x2, :lo12:s_requestAdapter
    mov w3, #14
    call str_eq
    cbz w8, es_exec_ns_method.miss
    call webgpu_request_adapter
    mov w23, w8
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    mov w24, w8
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r14
    add x16, x16, #4288512
    str x23, [x16, #8]
    mov x0, x19
    mov w1, w24
    adrp x2, s_requestDevice
    add x2, x2, :lo12:s_requestDevice
    mov w3, #13
    mov w4, #62    // mov r8d, NFN_WGPU_REQ_DEV
    call es_set_nfn_prop
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x24, [x28, #8]    // mov [rsp + VAL_DATA], r15
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_ns_method.handled

// --- chrome.storage.local.{set, get} ---
es_exec_ns_method.ns_chrome_local:
    mov x0, x23
    mov x1, x24
    adrp x2, s_set
    add x2, x2, :lo12:s_set
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_ns_method.chl_set
    mov x0, x23
    mov x1, x24
    adrp x2, s_get
    add x2, x2, :lo12:s_get
    mov w3, #3
    call str_eq
    cbz w8, es_exec_ns_method.miss

// chrome.storage.local.get(keyOrArrOrObj, cb?) -> res HOBJ
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    mov w23, w8    // res_id
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0

    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.chl_get_cb
    ldr w8, [x21]    // mov eax, [r12 + PF_ARGS + VAL_TYPE]
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq es_exec_ns_method.chl_get_str
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq es_exec_ns_method.chl_get_arr
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq es_exec_ns_method.chl_get_obj
    b es_exec_ns_method.chl_get_cb

es_exec_ns_method.chl_get_str:
    ldr x0, [x21, #8]    // mov rdi, [r12 + PF_ARGS + VAL_DATA]
    ldr w1, [x21, #16]    // mov esi, [r12 + PF_ARGS + VAL_LEN]
    add x2, x28, #32    // out_vp
    add x3, x28, #40    // out_vl
    call ext_storage_get
    cbz w8, es_exec_ns_method.chl_get_cb
    mov x0, x19
    ldr x1, [x28, #32]
    ldr x2, [x28, #40]
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #40]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x0, x19
    mov w1, w23
    ldr x2, [x21, #8]    // mov rdx, [r12 + PF_ARGS + VAL_DATA]
    ldr x3, [x21, #16]    // mov rcx, [r12 + PF_ARGS + VAL_LEN]
    mov x4, x28
    call vm_hobj_set
    b es_exec_ns_method.chl_get_cb

es_exec_ns_method.chl_get_arr:
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs es_exec_ns_method.chl_get_cb
    str w8, [x28, #64]    // arr_id
    lsl x8, x8, #5
    add x16, x19, x8    // mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w8, [x16, #3328]
    str w8, [x28, #68]    // arr_len
    mov w24, #0    // i = 0
es_exec_ns_method.chl_ga_l:
    ldr w15, [x28, #68]
    cmp w24, w15
    b.hs es_exec_ns_method.chl_get_cb
    mov x0, x19
    ldr w1, [x28, #64]
    mov w2, w24
    add x3, x28, #72    // elem JsVal (72..95)
    call vm_harr_get
    mov x0, x19
    add x1, x28, #72
    add x2, x28, #48    // kp
    add x3, x28, #56    // kl
    call val_to_str
    ldr x0, [x28, #48]
    ldr w1, [x28, #56]
    add x2, x28, #32    // vp
    add x3, x28, #40    // vl
    call ext_storage_get
    cbz w8, es_exec_ns_method.chl_ga_n
    mov x0, x19
    ldr x1, [x28, #32]
    ldr x2, [x28, #40]
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #40]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x0, x19
    mov w1, w23
    ldr x2, [x28, #48]
    ldr x3, [x28, #56]
    mov x4, x28
    call vm_hobj_set
es_exec_ns_method.chl_ga_n:
    add w24, w24, #1
    b es_exec_ns_method.chl_ga_l

es_exec_ns_method.chl_get_obj:
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_ns_method.chl_get_cb
    mov x13, #3872    // imul rax, rax, HOBJ_SIZE
    mul x8, x8, x13
    add x8, x19, x8    // lea rax, [rbx + VM_OBJS_OFF + rax]
    add x8, x8, #4288512
    str x8, [x28, #64]    // src_hobj_ptr
    mov w24, #0
es_exec_ns_method.chl_go_l:
    ldr x4, [x28, #64]
    ldr w15, [x4]    // cmp r15d, [r8 + HOBJ_PROP_COUNT]
    cmp w24, w15
    b.hs es_exec_ns_method.chl_get_cb
    mov x13, #40    // imul rcx, r15, PROP_SIZE
    mul x3, x24, x13
    add x5, x4, x3    // lea r9, [r8 + HOBJ_PROPS + rcx]
    add x5, x5, #24
    str x5, [x28, #72]
    ldr x0, [x5]    // mov rdi, [r9 + PROP_KEY_PTR]
    ldr w1, [x5, #8]    // mov esi, [r9 + PROP_KEY_LEN]
    add x2, x28, #32
    add x3, x28, #40
    call ext_storage_get
    ldr x5, [x28, #72]
    cbz w8, es_exec_ns_method.chl_go_def
    mov x0, x19
    ldr x1, [x28, #32]
    ldr x2, [x28, #40]
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #40]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x4, x28
    b es_exec_ns_method.chl_go_st
es_exec_ns_method.chl_go_def:
    add x4, x5, #16    // lea r8, [r9 + PROP_VAL]
es_exec_ns_method.chl_go_st:
    ldr x5, [x28, #72]
    mov x0, x19
    mov w1, w23
    ldr x2, [x5]    // mov rdx, [r9 + PROP_KEY_PTR]
    ldr x3, [x5, #8]    // mov rcx, [r9 + PROP_KEY_LEN]
    call vm_hobj_set
    add w24, w24, #1
    b es_exec_ns_method.chl_go_l

es_exec_ns_method.chl_get_cb:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.handled
    ldr w8, [x21, #24]    // mov eax, [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE]
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq es_exec_ns_method.chl_gcb_go
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.ne es_exec_ns_method.handled
es_exec_ns_method.chl_gcb_go:
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov w2, #0
    mov x3, x22
    mov w4, #1
    add x5, x28, #96
    call js_call_val
    b es_exec_ns_method.handled

es_exec_ns_method.chl_set:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.chl_set_cb
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.chl_set_cb
    ldr w8, [x21, #8]    // mov eax, [r12 + PF_ARGS + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_ns_method.chl_set_cb
    mov x13, #3872    // imul rax, rax, HOBJ_SIZE
    mul x8, x8, x13
    add x8, x19, x8    // lea rax, [rbx + VM_OBJS_OFF + rax]
    add x8, x8, #4288512
    str x8, [x28, #64]
    mov w24, #0
es_exec_ns_method.chl_s_l:
    ldr x4, [x28, #64]
    ldr w15, [x4]    // cmp r15d, [r8 + HOBJ_PROP_COUNT]
    cmp w24, w15
    b.hs es_exec_ns_method.chl_set_cb
    mov x13, #40    // imul rcx, r15, PROP_SIZE
    mul x3, x24, x13
    add x5, x4, x3    // lea r9, [r8 + HOBJ_PROPS + rcx]
    add x5, x5, #24
    str x5, [x28, #72]
    mov x0, x19
    add x1, x5, #16    // lea rsi, [r9 + PROP_VAL]
    add x2, x28, #32    // vp
    add x3, x28, #40    // vl
    call val_to_str
    ldr x5, [x28, #72]
    ldr x0, [x5]    // mov rdi, [r9 + PROP_KEY_PTR]
    ldr w1, [x5, #8]    // mov esi, [r9 + PROP_KEY_LEN]
    ldr x2, [x28, #32]
    ldr w3, [x28, #40]
    call ext_storage_set
    add w24, w24, #1
    b es_exec_ns_method.chl_s_l
es_exec_ns_method.chl_set_cb:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.chl_set_ret
    ldr w8, [x21, #24]    // mov eax, [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE]
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq es_exec_ns_method.chl_scb_go
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.ne es_exec_ns_method.chl_set_ret
es_exec_ns_method.chl_scb_go:
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov w2, #0
    mov w3, #0
    mov w4, #0
    add x5, x28, #96
    call js_call_val
es_exec_ns_method.chl_set_ret:
    mov x0, x28
    call val_set_null
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_ns_method.handled

// --- chrome.declarativeNetRequest.getBlockedCount() ---
es_exec_ns_method.ns_chrome_dnr:
    mov x0, x23
    mov x1, x24
    adrp x2, s_getBlockedCnt
    add x2, x2, :lo12:s_getBlockedCnt
    mov w3, #15
    call str_eq
    cbz w8, es_exec_ns_method.miss
    call ext_get_blocked_count
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

// --- customElements.{define, get, whenDefined} ---
es_exec_ns_method.ns_customelems:
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_define
    add x2, x2, :lo12:sv10_define
    mov w3, #6
    call str_eq
    cbnz w8, es_exec_ns_method.ce_define
    mov x0, x23
    mov x1, x24
    adrp x2, s_get
    add x2, x2, :lo12:s_get
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_ns_method.ce_get
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_whenDefined
    add x2, x2, :lo12:sv10_whenDefined
    mov w3, #11
    call str_eq
    cbz w8, es_exec_ns_method.miss
// customElements.whenDefined(name) -> Promise resolved with Ctor (or undefined)
    mov x0, x28
    call val_set_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.ce_wd_w
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    ldr x0, [x28, #32]
    ldr x1, [x28, #40]
    call _es_ce_lookup
    cbz x8, es_exec_ns_method.ce_wd_w
    mov x0, x28
    add x1, x8, #16    // lea rsi, [rax + CE_CTOR_VAL]
    call val_copy
es_exec_ns_method.ce_wd_w:
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_ns_method.handled

es_exec_ns_method.ce_get:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    ldr x0, [x28, #32]
    ldr x1, [x28, #40]
    call _es_ce_lookup
    cbz x8, es_exec_ns_method.handled
    mov x0, x22
    add x1, x8, #16    // lea rsi, [rax + CE_CTOR_VAL]
    call val_copy
    b es_exec_ns_method.handled

es_exec_ns_method.ce_define:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    mov x0, x19
    ldr x1, [x28, #32]
    ldr x2, [x28, #40]
    add x3, x21, #24    // lea rcx, [r12 + PF_ARGS + VAL_SIZE]
    call _es_ce_define
    b es_exec_ns_method.handled

// --- MediaSource.isTypeSupported(mime) ---
es_exec_ns_method.ns_mediasource:
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_isTypeSupp
    add x2, x2, :lo12:sv10_isTypeSupp
    mov w3, #15
    call str_eq
    cbz w8, es_exec_ns_method.miss
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.ms_its_ret
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    ldr x0, [x28, #32]
    ldr w1, [x28, #40]
    call mse_is_type_supported
    cmp w8, #0
    cset w12, ne
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
es_exec_ns_method.ms_its_ret:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled

// --- URL.createObjectURL(obj) / URL.revokeObjectURL(url) ---
es_exec_ns_method.ns_url:
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_createObjURL
    add x2, x2, :lo12:sv10_createObjURL
    mov w3, #15
    call str_eq
    cbnz w8, es_exec_ns_method.url_create_obj
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_revokeObjURL
    add x2, x2, :lo12:sv10_revokeObjURL
    mov w3, #15
    call str_eq
    cbnz w8, es_exec_ns_method.handled
    b es_exec_ns_method.miss
es_exec_ns_method.url_create_obj:
    mov w23, #0    // mse_id = 0 default
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.url_fmt
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_ns_method.url_fmt
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    adrp x2, sv10_mse_id
    add x2, x2, :lo12:sv10_mse_id
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_ns_method.url_fmt
    mov x0, x28
    call val_to_int
    mov w23, w8
es_exec_ns_method.url_fmt:
// Build "blob:assemblium/<mse_id>" in [rsp+48..95]
    add x0, x28, #48
    adrp x1, sv10_blob_pfx
    add x1, x1, :lo12:sv10_blob_pfx
    mov w2, #16
    call mem_copy
    sxtw x0, w23
    add x1, x28, #64
    call i64_to_dec
    add x8, x8, #16
    mov x24, x8
    mov x0, x19
    add x1, x28, #48
    mov x2, x24
    call vm_arena_strdup
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x24, [x22, #16]    // mov [r13 + VAL_LEN], r15
    b es_exec_ns_method.handled

// --- trustedTypes.{createPolicy, isHTML, isScript, isScriptURL} ---
es_exec_ns_method.ns_trustedtypes:
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_createPolicy
    add x2, x2, :lo12:sv10_createPolicy
    mov w3, #12
    call str_eq
    cbnz w8, es_exec_ns_method.tt_create
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_isHTML
    add x2, x2, :lo12:sv10_isHTML
    mov w3, #6
    call str_eq
    cbnz w8, es_exec_ns_method.tt_is_str
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_isScript
    add x2, x2, :lo12:sv10_isScript
    mov w3, #8
    call str_eq
    cbnz w8, es_exec_ns_method.tt_is_str
    mov x0, x23
    mov x1, x24
    adrp x2, sv10_isScriptURL
    add x2, x2, :lo12:sv10_isScriptURL
    mov w3, #11
    call str_eq
    cbz w8, es_exec_ns_method.miss
es_exec_ns_method.tt_is_str:
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.tt_b
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_STR
    cmp w14, #2
    cset w12, eq
    bfi x8, x12, #0, #8
es_exec_ns_method.tt_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_ns_method.handled
es_exec_ns_method.tt_create:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    mov w23, w8
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.tt_p_m
    mov x0, x19
    mov w1, w23
    adrp x2, s_name
    add x2, x2, :lo12:s_name
    mov w3, #4
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_ns_method.tt_p_m
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_rules
    add x2, x2, :lo12:sv10_rules
    mov w3, #7
    add x4, x21, #24    // lea r8, [r12 + PF_ARGS + VAL_SIZE]
    call vm_hobj_set
es_exec_ns_method.tt_p_m:
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_createHTML
    add x2, x2, :lo12:sv10_createHTML
    mov w3, #10
    mov w4, #88    // mov r8d, NFN_TT_HTML
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_createScript
    add x2, x2, :lo12:sv10_createScript
    mov w3, #12
    mov w4, #89    // mov r8d, NFN_TT_SCRIPT
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_createScrURL
    add x2, x2, :lo12:sv10_createScrURL
    mov w3, #15
    mov w4, #90    // mov r8d, NFN_TT_URL
    call es_set_nfn_prop
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ns_method.handled

// --- AbortSignal.abort(reason) ---
es_exec_ns_method.ns_abortsig:
    mov x0, x23
    mov x1, x24
    adrp x2, s_abort
    add x2, x2, :lo12:s_abort
    mov w3, #5
    call str_eq
    cbz w8, es_exec_ns_method.miss
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_ns_method.handled
    mov w23, w8
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, s_aborted
    add x2, x2, :lo12:s_aborted
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_ns_method.as_et
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_reason
    add x2, x2, :lo12:sv10_reason
    mov w3, #6
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set
es_exec_ns_method.as_et:
    mov x0, x19
    mov w1, w23
    call _es_attach_event_target
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_exec_ns_method.handled

es_exec_ns_method.handled:
    mov w8, #1
    b es_exec_ns_method.ret
es_exec_ns_method.miss:
    mov w8, #0
es_exec_ns_method.ret:
    add x28, x28, #128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

s_pv_key_es:
    .ascii "__v"
    .byte 0
.balign 4
s_dunder_err_es:
    .ascii "__err"
    .byte 0
.balign 4

// ============================================================================
// es_exec_hobj_ext(rdi=vm, rsi=pf, rdx=out_val, rcx=hobj_ptr) -> eax=1/0
// Handles MessagePort, AbortController, Headers, XMLHttpRequest, Event,
// RTCPeerConnection, RTCDataChannel, Cache, IDB, Date, Object.prototype methods
// ============================================================================
es_exec_hobj_ext:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1440    // sub rsp, RESP_SIZE + 96
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3    // HOBJ*
    ldr w24, [x23, #4]    // mov r15d, [r14 + HOBJ_FLAGS]

// MessagePort.postMessage(data)
    tst w24, #0x400000    // test r15d, OBJF_MSGPORT
    b.eq es_exec_hobj_ext.chk_abort
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_postMessage
    add x2, x2, :lo12:s_postMessage
    mov w3, #11
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_abort
// Look up peer port's onmessage handler and enqueue microtask!
    ldr w4, [x23, #8]    // mov r8d, [r14 + HOBJ_EXTRA]  ; peer port obj_id
    mov x0, x19
    mov w1, w4
    adrp x2, s_onmessage
    add x2, x2, :lo12:s_onmessage
    mov w3, #9
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_hobj_ext.handled
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_hobj_ext.handled
    ldr w24, [x28, #8]    // mov r15d, [rsp + VAL_DATA]  ; onmessage fn_idx
// Create { data: arg0 } event object
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_hobj_ext.handled
    str w8, [x28, #64]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.mp_enq
    mov x0, x19
    ldr w1, [x28, #64]
    adrp x2, s_data
    add x2, x2, :lo12:s_data
    mov w3, #4
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set
es_exec_hobj_ext.mp_enq:
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr w8, [x28, #64]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov x0, x19
    mov w1, w24
    mov w2, #-1
    add x3, x28, #24
    mov w4, #0
    call vm_enqueue_mt
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.chk_abort:
    tst w24, #0x800000    // test r15d, OBJF_ABORTCTRL
    b.eq es_exec_hobj_ext.chk_headers
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_abort
    add x2, x2, :lo12:s_abort
    mov w3, #5
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_headers
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    mov x0, x19
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]  ; signal obj_id
    adrp x2, s_aborted
    add x2, x2, :lo12:s_aborted
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]
    adrp x2, s_abort
    add x2, x2, :lo12:s_abort
    mov w3, #5
    call _es_et_dispatch_type
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.chk_headers:
    tst w24, #0x40000000    // test r15d, OBJF_ITER
    b.ne es_exec_hobj_ext.chk_iter
    tst w24, #0x1000000    // test r15d, OBJF_HEADERS
    b.eq es_exec_hobj_ext.chk_event
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_keys
    add x2, x2, :lo12:s_keys
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_hobj_ext.hdr_keys
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_set
    add x2, x2, :lo12:s_set
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_hobj_ext.hdr_set
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_append
    add x2, x2, :lo12:s_append
    mov w3, #6
    call str_eq
    cbnz w8, es_exec_hobj_ext.hdr_set
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_get
    add x2, x2, :lo12:s_get
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_hobj_ext.hdr_get
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_has
    add x2, x2, :lo12:s_has
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_hobj_ext.hdr_has
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_delete
    add x2, x2, :lo12:s_delete
    mov w3, #6
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_event
// Headers.delete(k)
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]
    call es_exec_hobj_ext.hdr_find
    cmp w8, #0
    b.mi es_exec_hobj_ext.handled
    mov x0, x28
    call val_set_null
    mov x0, x19
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]
    mov w2, w8
    mov x3, x28
    call vm_harr_set
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.hdr_keys:
// Headers/FormData.keys() -> iterator HOBJ with OBJF_ITER
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_hobj_ext.handled
    ldr w3, [x23, #8]    // mov ecx, [r14 + HOBJ_EXTRA]
    mov x13, #3872    // imul rdx, rax, HOBJ_SIZE
    mul x2, x8, x13
    add x16, x19, x2    // or dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_ITER
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x40000000
    str w14, [x16, #4]
    add x16, x19, x2    // mov [rbx + VM_OBJS_OFF + rdx + HOBJ_EXTRA], rcx
    add x16, x16, #4288512
    str x3, [x16, #8]
    add x16, x19, x2    // mov qword [rbx + VM_OBJS_OFF + rdx + HOBJ_EXTRA2], 0
    add x16, x16, #4288512
    str xzr, [x16, #16]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.chk_iter:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_next
    add x2, x2, :lo12:s_next
    mov w3, #4
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_event
// Advance iterator: return { value, done }
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_hobj_ext.handled
    str w8, [x28, #32]    // res HOBJ
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr w8, [x23, #8]    // mov eax, [r14 + HOBJ_EXTRA]  ; keys arr_id
    lsl x8, x8, #5
    add x16, x19, x8    // mov ecx, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w3, [x16, #3328]
    ldr w2, [x23, #16]    // mov edx, [r14 + HOBJ_EXTRA2]  ; cur idx
es_exec_hobj_ext.it_skip_null:
    cmp w2, w3
    b.hs es_exec_hobj_ext.it_eof
    stp x2, x3, [x28, #-16]!
    sub x28, x28, #32
    mov x0, x19
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]
    mov x3, x28
    call vm_harr_get
    ldr w8, [x28]    // mov eax, [rsp + VAL_TYPE]
    cbnz w8, es_exec_hobj_ext.it_got
    add x28, x28, #32
    ldp x2, x3, [x28], #16
    add w2, w2, #1
    b es_exec_hobj_ext.it_skip_null
es_exec_hobj_ext.it_got:
// Set res.value = [rsp], res.done = false, advance HOBJ_EXTRA2 = edx + 1
    mov x0, x19
    ldr w1, [x28, #80]
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    add x28, x28, #32
    ldp x2, x3, [x28], #16
    add w2, w2, #1
    str x2, [x23, #16]    // mov [r14 + HOBJ_EXTRA2], rdx
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    str xzr, [x28, #8]    // mov qword [rsp + VAL_DATA], 0
    mov x0, x19
    ldr w1, [x28, #32]
    adrp x2, s_done
    add x2, x2, :lo12:s_done
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.it_eof:
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    mov x0, x19
    ldr w1, [x28, #32]
    adrp x2, s_done
    add x2, x2, :lo12:s_done
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.hdr_set:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]
    call es_exec_hobj_ext.hdr_find
    cmp w8, #0
    b.mi es_exec_hobj_ext.hdr_push
    mov x0, x19
    ldr w1, [x23, #16]    // mov esi, [r14 + HOBJ_EXTRA2]
    mov w2, w8
    add x3, x21, #24    // lea rcx, [r12 + PF_ARGS + VAL_SIZE]
    call vm_harr_set
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.hdr_push:
    mov x0, x19
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]
    mov x2, x21    // lea rdx, [r12 + PF_ARGS]
    call vm_harr_push
    mov x0, x19
    ldr w1, [x23, #16]    // mov esi, [r14 + HOBJ_EXTRA2]
    add x2, x21, #24    // lea rdx, [r12 + PF_ARGS + VAL_SIZE]
    call vm_harr_push
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.hdr_get:
    mov x0, x22
    call val_set_js_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]
    call es_exec_hobj_ext.hdr_find
    cmp w8, #0
    b.mi es_exec_hobj_ext.handled
    mov x0, x19
    ldr w1, [x23, #16]    // mov esi, [r14 + HOBJ_EXTRA2]
    mov w2, w8
    mov x3, x22
    call vm_harr_get
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.hdr_has:
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.hh_b
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr w1, [x23, #8]    // mov esi, [r14 + HOBJ_EXTRA]
    call es_exec_hobj_ext.hdr_find
    cmp w8, #0
    cset w12, pl
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
es_exec_hobj_ext.hh_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.hdr_find:
// esi=keys_arr_id, [rsp+8]=key_ptr, [rsp+16]=key_len -> eax=idx or -1
    stp x22, x21, [x28, #-16]!
    mov w21, w1
    lsl x1, x1, #5
    add x16, x19, x1    // mov r13d, [rbx + VM_ARRS_OFF + rsi + HARR_LEN]
    add x16, x16, #3686400
    ldr w22, [x16, #3328]
    mov w3, #0
es_exec_hobj_ext.hf_l:
    cmp w3, w22
    b.hs es_exec_hobj_ext.hf_no
    str x3, [x28, #-8]!
    sub x28, x28, #32
    mov x0, x19
    mov w1, w21
    mov w2, w3
    mov x3, x28
    call vm_harr_get
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.ne es_exec_hobj_ext.hf_n
    ldr x0, [x28, #8]    // mov rdi, [rsp + VAL_DATA]
    ldr x1, [x28, #16]    // mov rsi, [rsp + VAL_LEN]
    ldr x2, [x28, #64]
    ldr x3, [x28, #72]
    call str_eq_ci
    cbnz w8, es_exec_hobj_ext.hf_hit
es_exec_hobj_ext.hf_n:
    add x28, x28, #32
    ldr x3, [x28], #8
    add w3, w3, #1
    b es_exec_hobj_ext.hf_l
es_exec_hobj_ext.hf_hit:
    add x28, x28, #32
    ldp x8, x22, [x28], #16
    ldr x21, [x28], #8
    return
es_exec_hobj_ext.hf_no:
    mov w8, #-1
    ldp x22, x21, [x28], #16
    return

es_exec_hobj_ext.chk_event:
    tst w24, #0x200000    // test r15d, OBJF_EVENT
    b.eq es_exec_hobj_ext.chk_xhr
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_preventDefault
    add x2, x2, :lo12:s_preventDefault
    mov w3, #14
    call str_eq
    cbz w8, es_exec_hobj_ext.ev_sp
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_defaultPrevented
    add x2, x2, :lo12:s_defaultPrevented
    mov w3, #16
    mov x4, x28
    call vm_hobj_set
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.ev_sp:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_stopPropagation
    add x2, x2, :lo12:s_stopPropagation
    mov w3, #15
    call str_eq
    cbz w8, es_exec_hobj_ext.ev_sip
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_stopped
    add x2, x2, :lo12:s_dunder_stopped
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.ev_sip:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_stopImmProp
    add x2, x2, :lo12:s_stopImmProp
    mov w3, #24
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_xhr
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_stopped
    add x2, x2, :lo12:s_dunder_stopped
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_immstop
    add x2, x2, :lo12:s_dunder_immstop
    mov w3, #9
    mov x4, x28
    call vm_hobj_set
    b es_exec_hobj_ext.handled

// --- XMLHttpRequest (CRITICAL for unmodified htmx.min.js!) ---
es_exec_hobj_ext.chk_xhr:
    tst w24, #0x2000000    // test r15d, OBJF_XHR
    b.eq es_exec_hobj_ext.chk_swcache
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_open
    add x2, x2, :lo12:s_open
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_hobj_ext.xhr_open
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_send
    add x2, x2, :lo12:s_send
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_hobj_ext.xhr_send
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_setReqHeader
    add x2, x2, :lo12:s_setReqHeader
    mov w3, #16
    call str_eq
    cbnz w8, es_exec_hobj_ext.handled
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_overrideMimeType
    add x2, x2, :lo12:s_overrideMimeType
    mov w3, #16
    call str_eq
    cbnz w8, es_exec_hobj_ext.handled
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_getRespHeader
    add x2, x2, :lo12:s_getRespHeader
    mov w3, #17
    call str_eq
    cbnz w8, es_exec_hobj_ext.xhr_grh
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_getAllRespHdrs
    add x2, x2, :lo12:s_getAllRespHdrs
    mov w3, #21
    call str_eq
    cbnz w8, es_exec_hobj_ext.xhr_garh
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_addEventListener
    add x2, x2, :lo12:s_addEventListener
    mov w3, #16
    call str_eq
    cbnz w8, es_exec_hobj_ext.xhr_addel
    b es_exec_hobj_ext.chk_swcache

es_exec_hobj_ext.xhr_addel:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    ldr x0, [x28, #32]
    ldr x1, [x28, #40]
    adrp x2, s_load
    add x2, x2, :lo12:s_load
    mov w3, #4
    call str_eq
    cbz w8, es_exec_hobj_ext.xae_rsc
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_onload
    add x2, x2, :lo12:s_onload
    mov w3, #6
    add x4, x21, #24    // lea r8, [r12 + PF_ARGS + VAL_SIZE]
    call vm_hobj_set
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.xae_rsc:
    ldr x0, [x28, #32]
    ldr x1, [x28, #40]
    adrp x2, s_readystatechange
    add x2, x2, :lo12:s_readystatechange
    mov w3, #16
    call str_eq
    cbz w8, es_exec_hobj_ext.handled
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_onreadystatechg
    add x2, x2, :lo12:s_onreadystatechg
    mov w3, #18
    add x4, x21, #24    // lea r8, [r12 + PF_ARGS + VAL_SIZE]
    call vm_hobj_set
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.xhr_open:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_method
    add x2, x2, :lo12:s_dunder_method
    mov w3, #8
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_url
    add x2, x2, :lo12:s_dunder_url
    mov w3, #5
    add x4, x21, #24    // lea r8, [r12 + PF_ARGS + VAL_SIZE]
    call vm_hobj_set
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_readyState
    add x2, x2, :lo12:s_readyState
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.xhr_send:
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_url
    add x2, x2, :lo12:s_dunder_url
    mov w3, #5
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_hobj_ext.handled
    mov x0, x19
    mov x1, x28
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
// Resolve URL against g_loc_href
    ldr x0, [x28, #32]
    ldr x1, [x28, #40]
    add x2, x21, #520    // lea rdx, [r12 + PF_SCRATCH]
    mov w3, #1020
    mov x4, x19
    call es_resolve_href
    cmp x8, #0
    b.gt es_exec_hobj_ext.xs_have_url
    ldr x2, [x28, #40]
    cmp x2, #1020
    b.ls es_exec_hobj_ext.xs_cl
    mov w2, #1020
es_exec_hobj_ext.xs_cl:
    add x0, x21, #520    // lea rdi, [r12 + PF_SCRATCH]
    ldr x1, [x28, #32]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
es_exec_hobj_ext.xs_have_url:
    str x8, [x28, #48]    // resolved url len
// Determine HTTP method (GET=0, POST=1)
    str wzr, [x28, #56]    // mov dword [rsp + 56], HTTP_GET
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_method
    add x2, x2, :lo12:s_dunder_method
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_hobj_ext.xs_fetch
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.ne es_exec_hobj_ext.xs_fetch
    ldr x8, [x28, #8]    // mov rax, [rsp + VAL_DATA]
    ldrb w14, [x8]
    cmp w14, #80
    b.eq es_exec_hobj_ext.xs_post
    ldrb w14, [x8]
    cmp w14, #112
    b.ne es_exec_hobj_ext.xs_fetch
es_exec_hobj_ext.xs_post:
    mov w14, #1    // mov dword [rsp + 56], HTTP_POST
    str w14, [x28, #56]
es_exec_hobj_ext.xs_fetch:
// Optional POST body
    mov w4, #0
    mov w5, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.xs_do
    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NULL
    ldr w14, [x21]
    cbz w14, es_exec_hobj_ext.xs_do
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #64
    add x3, x28, #72
    call val_to_str
    ldr x4, [x28, #64]
    ldr x5, [x28, #72]
es_exec_hobj_ext.xs_do:
    add x0, x28, #96
    mov w1, #1344    // mov esi, RESP_SIZE
    stp x5, x4, [x28, #-16]!
    call mem_zero
    ldr x4, [x28], #8    // body_len -> r8
    ldr x3, [x28], #8    // body_ptr -> rcx
    add x0, x21, #520    // lea rdi, [r12 + PF_SCRATCH]
    ldr x1, [x28, #48]
    ldr w2, [x28, #56]
    add x5, x28, #96
    call http_fetch
// Copy response body into VM arena
    ldr w24, [x28, #96]    // mov r15d, [rsp + 96 + RESP_STATUS]
    mov x0, x19
    ldr x1, [x28, #104]    // mov rsi, [rsp + 96 + RESP_BODY_PTR]
    ldr x2, [x28, #112]    // mov rdx, [rsp + 96 + RESP_BODY_LEN]
    cbz x1, es_exec_hobj_ext.xs_ebody
    str x2, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    b es_exec_hobj_ext.xs_sbody
es_exec_hobj_ext.xs_ebody:
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    mov w3, #0
es_exec_hobj_ext.xs_sbody:
    str x8, [x28, #64]
    str x3, [x28, #72]
    add x0, x28, #96
    call http_response_free
// Set xhr.status, xhr.readyState=4, xhr.responseText, xhr.response, xhr.responseURL
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    str x24, [x28, #8]    // mov [rsp + VAL_DATA], r15
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_status
    add x2, x2, :lo12:s_status
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov x14, #4    // mov qword [rsp + VAL_DATA], 4
    str x14, [x28, #8]
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_readyState
    add x2, x2, :lo12:s_readyState
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    ldr x8, [x28, #64]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #72]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_responseText
    add x2, x2, :lo12:s_responseText
    mov w3, #12
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_response
    add x2, x2, :lo12:s_response
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
// Set xhr.responseURL = resolved URL
    mov x0, x19
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    ldr x2, [x28, #48]
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #48]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_responseURL
    add x2, x2, :lo12:s_responseURL
    mov w3, #11
    mov x4, x28
    call vm_hobj_set
// Fire onload / onreadystatechange if set!
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_onload
    add x2, x2, :lo12:s_onload
    mov w3, #6
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_hobj_ext.xs_rsc
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_hobj_ext.xs_rsc
    mov x0, x19
    mov x1, x28
    add x2, x21, #384    // lea rdx, [r12 + PF_OBJ]
    mov w3, #0
    mov w4, #0
    add x5, x28, #24
    call js_call_val
es_exec_hobj_ext.xs_rsc:
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_onreadystatechg
    add x2, x2, :lo12:s_onreadystatechg
    mov w3, #18
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_hobj_ext.handled
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_hobj_ext.handled
    mov x0, x19
    mov x1, x28
    add x2, x21, #384    // lea rdx, [r12 + PF_OBJ]
    mov w3, #0
    mov w4, #0
    add x5, x28, #24
    call js_call_val
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.xhr_grh:
    mov x0, x22
    call val_set_js_null
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.xhr_garh:
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_hobj_ext.handled

// --- ServiceWorker CacheStorage (OBJF_SWCACHE) ---
es_exec_hobj_ext.chk_swcache:
    tst w24, #0x10000000    // test r15d, OBJF_SWCACHE
    b.eq es_exec_hobj_ext.chk_idb
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_put
    add x2, x2, :lo12:s_put
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_hobj_ext.swc_put
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_match
    add x2, x2, :lo12:s_match
    mov w3, #5
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_idb
// cache.match(url) -> Promise<Response|undefined>
    mov x0, x28
    call val_set_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.swcm_w
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    ldr x0, [x28, #32]
    ldr w1, [x28, #40]
    add x2, x28, #48    // out_ptr
    add x3, x28, #56    // out_len
    add x4, x28, #64    // out_cap
    call sw_cache_match
    cbz w8, es_exec_hobj_ext.swcm_w
// Copy cached body into arena and free mmap'd buffer
    mov x0, x19
    ldr x1, [x28, #48]
    ldr x2, [x28, #56]
    call vm_arena_strdup
    str x8, [x28, #72]
    ldr x0, [x28, #48]
    ldr x1, [x28, #64]
    call mem_free_pages
// Wrap in Response HOBJ
    mov x0, x19
    call vm_hobj_new
    mov w23, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_RESPONSE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x4
    str w14, [x16, #4]
    ldr x8, [x28, #72]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
    ldr x8, [x28, #56]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rax
    add x16, x16, #4288512
    str x8, [x16, #16]
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
es_exec_hobj_ext.swcm_w:
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.swc_put:
// cache.put(url, resp_or_str) -> Promise<undefined>
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_hobj_ext.swcp_w
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_cname
    add x2, x2, :lo12:s_dunder_cname
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    mov x0, x19
    mov x1, x28
    add x2, x28, #32    // cname_ptr
    add x3, x28, #40    // cname_len
    call val_to_str
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #48    // url_ptr
    add x3, x28, #56    // url_len
    call val_to_str
// Extract body from arg1 (Response HOBJ or string)
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_hobj_ext.swcp_str
    ldr w8, [x21, #32]    // mov eax, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_RESPONSE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x4
    b.eq es_exec_hobj_ext.swcp_str
    add x16, x19, x3    // mov r8, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x4, [x16, #8]
    add x16, x19, x3    // mov r9, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr x5, [x16, #16]
    b es_exec_hobj_ext.swcp_call
es_exec_hobj_ext.swcp_str:
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #64
    add x3, x28, #72
    call val_to_str
    ldr x4, [x28, #64]
    ldr x5, [x28, #72]
es_exec_hobj_ext.swcp_call:
    ldr x0, [x28, #32]
    ldr w1, [x28, #40]
    ldr x2, [x28, #48]
    ldr w3, [x28, #56]
    call sw_cache_put
es_exec_hobj_ext.swcp_w:
    mov x0, x28
    call val_set_null
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_hobj_ext.handled

// --- IndexedDB (OBJF_IDBDB / OBJF_IDBSTORE) -> storage_idb_* ---
es_exec_hobj_ext.chk_idb:
    tst w24, #0x60000000    // test r15d, OBJF_IDBDB | OBJF_IDBSTORE
    b.eq es_exec_hobj_ext.chk_rtcpc
// db.createObjectStore(name) / db.transaction(name) / tx.objectStore(name)
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_createObjStore
    add x2, x2, :lo12:s_createObjStore
    mov w3, #17
    call str_eq
    cbnz w8, es_exec_hobj_ext.idb_mk_store
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_transaction
    add x2, x2, :lo12:s_transaction
    mov w3, #11
    call str_eq
    cbnz w8, es_exec_hobj_ext.idb_mk_store
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_objectStore
    add x2, x2, :lo12:s_objectStore
    mov w3, #11
    call str_eq
    cbnz w8, es_exec_hobj_ext.idb_mk_store
// store.put(val, key) / store.get(key) / store.delete(key) / store.getAll()
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_put
    add x2, x2, :lo12:s_put
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_hobj_ext.idb_put
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_get
    add x2, x2, :lo12:s_get
    mov w3, #3
    call str_eq
    cbnz w8, es_exec_hobj_ext.idb_get
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_delete
    add x2, x2, :lo12:s_delete
    mov w3, #6
    call str_eq
    cbnz w8, es_exec_hobj_ext.idb_del
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_getAll
    add x2, x2, :lo12:s_getAll
    mov w3, #6
    call str_eq
    cbnz w8, es_exec_hobj_ext.idb_getall
    b es_exec_hobj_ext.chk_rtcpc

es_exec_hobj_ext.idb_mk_store:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_hobj_ext.handled
    mov w24, w8
    mov x13, #3872    // imul rcx, r15, HOBJ_SIZE
    mul x3, x24, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_IDBSTORE
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x40000000
    str w14, [x16, #4]
    ldr x8, [x23, #8]    // mov rax, [r14 + HOBJ_EXTRA]  ; inherit db_id
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.ims_ret
    mov x0, x19
    mov w1, w24
    adrp x2, s_dunder_sname
    add x2, x2, :lo12:s_dunder_sname
    mov w3, #7
    mov x4, x21    // lea r8, [r12 + PF_ARGS]
    call vm_hobj_set
es_exec_hobj_ext.ims_ret:
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.idb_put:
// Standard W3C IDB store.put(value, key) when arg0 is HOBJ/HARR (serialize value to JSON!),
// OR legacy store.put(key, valStr) when arg0 is scalar string/int.
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_sname
    add x2, x2, :lo12:s_dunder_sname
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    mov x0, x19
    mov x1, x28
    add x2, x28, #32    // store_ptr
    add x3, x28, #40    // store_len
    call val_to_str

    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq es_exec_hobj_ext.idb_put_obj
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.eq es_exec_hobj_ext.idb_put_obj

// Scalar put(key, val)
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #48    // key_ptr
    add x3, x28, #56    // key_len
    call val_to_str
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #64    // val_ptr
    add x3, x28, #72    // val_len
    call val_to_str
    b es_exec_hobj_ext.idb_put_call

es_exec_hobj_ext.idb_put_obj:
// W3C IDB store.put(valueObj, [key]): JSON-stringify arg0 -> val, key from arg1 (or arg0.id)
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28    // serialized JSON JsVal
    call json_stringify_val
    mov x0, x19
    mov x1, x28
    add x2, x28, #64    // val_ptr
    add x3, x28, #72    // val_len
    call val_to_str
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.hs es_exec_hobj_ext.idb_put_k_arg1
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    adrp x2, s_id_key
    add x2, x2, :lo12:s_id_key
    mov w3, #2
    mov x4, x28
    call vm_hobj_get
    mov x0, x19
    mov x1, x28
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    b es_exec_hobj_ext.idb_put_call
es_exec_hobj_ext.idb_put_k_arg1:
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #48    // key_ptr
    add x3, x28, #56    // key_len
    call val_to_str

es_exec_hobj_ext.idb_put_call:
// storage_idb_put(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen, r9=val, [rsp+8]=vlen)
    ldr w8, [x28, #72]
    str x8, [x28, #-8]!
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    ldr x1, [x28, #40]
    ldr w2, [x28, #48]
    ldr x3, [x28, #56]
    ldr w4, [x28, #64]
    ldr x5, [x28, #72]
    call storage_idb_put
    add x28, x28, #8
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    cmp w8, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.idb_get:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_sname
    add x2, x2, :lo12:s_dunder_sname
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    mov x0, x19
    mov x1, x28
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
// storage_idb_get(edi=db_id, rsi=store, edx=slen, rcx=key, r8d=klen, r9=out_buf, [rsp+8]=out_cap)
    mov x14, #1020
    str x14, [x28, #-8]!
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    ldr x1, [x28, #40]
    ldr w2, [x28, #48]
    ldr x3, [x28, #56]
    ldr w4, [x28, #64]
    add x5, x21, #520    // lea r9, [r12 + PF_SCRATCH]
    call storage_idb_get
    add x28, x28, #8
    cmp x8, #0
    b.mi es_exec_hobj_ext.handled
    mov x0, x19
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    mov x2, x8
    str x8, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.idb_del:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_sname
    add x2, x2, :lo12:s_dunder_sname
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    mov x0, x19
    mov x1, x28
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    ldr x1, [x28, #32]
    ldr w2, [x28, #40]
    ldr x3, [x28, #48]
    ldr w4, [x28, #56]
    call storage_idb_delete
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.idb_getall:
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_sname
    add x2, x2, :lo12:s_dunder_sname
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    mov x0, x19
    mov x1, x28
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    ldr x1, [x28, #32]
    ldr w2, [x28, #40]
    add x3, x21, #520    // lea rcx, [r12 + PF_SCRATCH]
    mov w4, #1020
    call storage_idb_getall
    cmp x8, #0
    b.le es_exec_hobj_ext.handled
    mov x0, x19
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    mov x2, x8
    mov x3, x22
    call json_parse_str
    b es_exec_hobj_ext.handled

// --- WebRTC RTCPeerConnection / RTCDataChannel -> extern webrtc_* ---
es_exec_hobj_ext.chk_rtcpc:
    tst w24, #0x4000000    // test r15d, OBJF_RTCPC
    b.eq es_exec_hobj_ext.chk_rtcdc
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_createOffer
    add x2, x2, :lo12:s_createOffer
    mov w3, #11
    call str_eq
    cbnz w8, es_exec_hobj_ext.rtc_offer
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_createAnswer
    add x2, x2, :lo12:s_createAnswer
    mov w3, #12
    call str_eq
    cbnz w8, es_exec_hobj_ext.rtc_answer
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_setLocalDesc
    add x2, x2, :lo12:s_setLocalDesc
    mov w3, #19
    call str_eq
    cbnz w8, es_exec_hobj_ext.rtc_setloc
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_setRemoteDesc
    add x2, x2, :lo12:s_setRemoteDesc
    mov w3, #20
    call str_eq
    cbnz w8, es_exec_hobj_ext.rtc_setrem
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_createDataChan
    add x2, x2, :lo12:s_createDataChan
    mov w3, #17
    call str_eq
    cbnz w8, es_exec_hobj_ext.rtc_dc
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_connectStep
    add x2, x2, :lo12:s_connectStep
    mov w3, #11
    call str_eq
    cbnz w8, es_exec_hobj_ext.rtc_step
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_close
    add x2, x2, :lo12:s_close
    mov w3, #5
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_rtcdc
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    call webrtc_close
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_closed
    add x8, x8, :lo12:s_closed
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #6    // mov qword [rsp + VAL_LEN], 6
    str x14, [x28, #16]
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_connState
    add x2, x2, :lo12:s_connState
    mov w3, #15
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_iceConnState
    add x2, x2, :lo12:s_iceConnState
    mov w3, #18
    mov x4, x28
    call vm_hobj_set
    mov x14, #-1    // mov qword [r14 + HOBJ_EXTRA], -1
    str x14, [x23, #8]
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.rtc_offer:
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    mov w2, #1020
    call webrtc_create_offer
    adrp x24, s_offer
    add x24, x24, :lo12:s_offer
    mov x14, #5
    str x14, [x28, #56]
    b es_exec_hobj_ext.rtc_sdp_wrap
es_exec_hobj_ext.rtc_answer:
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    mov w2, #1020
    call webrtc_create_answer
    adrp x24, s_answer
    add x24, x24, :lo12:s_answer
    mov x14, #6
    str x14, [x28, #56]
es_exec_hobj_ext.rtc_sdp_wrap:
    cmp x8, #0
    b.pl es_exec_hobj_ext.rsw_ok
    mov w8, #0
es_exec_hobj_ext.rsw_ok:
    mov x0, x19
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    mov x2, x8
    str x8, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    str x8, [x28, #64]
    str x3, [x28, #72]
    mov x0, x19
    call vm_hobj_new
    str w8, [x28, #48]
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x24, [x28, #8]    // mov [rsp + VAL_DATA], r15
    ldr x8, [x28, #56]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    ldr x8, [x28, #64]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #72]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x0, x19
    ldr w1, [x28, #48]
    adrp x2, s_sdp
    add x2, x2, :lo12:s_sdp
    mov w3, #3
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr w8, [x28, #48]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.rtc_setloc:
    mov w24, #0
    b es_exec_hobj_ext.rtc_setdesc
es_exec_hobj_ext.rtc_setrem:
    mov w24, #1
es_exec_hobj_ext.rtc_setdesc:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.rsd_w
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_hobj_ext.rsd_str
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    adrp x2, s_sdp
    add x2, x2, :lo12:s_sdp
    mov w3, #3
    mov x4, x28
    call vm_hobj_get
    mov x0, x19
    mov x1, x28
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    b es_exec_hobj_ext.rsd_call
es_exec_hobj_ext.rsd_str:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
es_exec_hobj_ext.rsd_call:
    cbz w24, es_exec_hobj_ext.rsd_w
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    ldr x1, [x28, #32]
    ldr w2, [x28, #40]
    call webrtc_set_remote_desc
es_exec_hobj_ext.rsd_w:
    mov x0, x28
    call val_set_null
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.rtc_dc:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_hobj_ext.handled
    mov w24, w8
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x28, #32]
    str xzr, [x28, #40]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.rdc_c
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
es_exec_hobj_ext.rdc_c:
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    ldr x1, [x28, #32]
    ldr w2, [x28, #40]
    call webrtc_create_channel
    mov x13, #3872    // imul rcx, r15, HOBJ_SIZE
    mul x3, x24, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_RTCDC
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x8000000
    str w14, [x16, #4]
    ldr x8, [x23, #8]    // mov rax, [r14 + HOBJ_EXTRA]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rax
    add x16, x16, #4288512
    str x8, [x16, #8]
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    ldr x8, [x28, #32]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    ldr x8, [x28, #40]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x0, x19
    mov w1, w24
    adrp x2, s_label
    add x2, x2, :lo12:s_label
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_connecting
    add x8, x8, :lo12:s_connecting
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #10    // mov qword [rsp + VAL_LEN], 10
    str x14, [x28, #16]
    mov x0, x19
    mov w1, w24
    adrp x2, s_readyState
    add x2, x2, :lo12:s_readyState
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
// Link peer.__dc = chan so es_rtc_poll_all delivers onmessage & readyState!
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x24, [x28, #8]    // mov [rsp + VAL_DATA], r15
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_dunder_dc
    add x2, x2, :lo12:s_dunder_dc
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.rtc_step:
    mov w1, #50
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.rs_go
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov w1, w8
es_exec_hobj_ext.rs_go:
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    call webrtc_connect_step
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    call webrtc_get_state
    cmp w8, #2
    b.lt es_exec_hobj_ext.handled
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_connected
    add x8, x8, :lo12:s_connected
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #9    // mov qword [rsp + VAL_LEN], 9
    str x14, [x28, #16]
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_connState
    add x2, x2, :lo12:s_connState
    mov w3, #15
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_iceConnState
    add x2, x2, :lo12:s_iceConnState
    mov w3, #18
    mov x4, x28
    call vm_hobj_set
    mov x14, #-1    // mov qword [r14 + HOBJ_EXTRA], -1
    str x14, [x23, #8]
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.chk_rtcdc:
    tst w24, #0x8000000    // test r15d, OBJF_RTCDC
    b.eq es_exec_hobj_ext.chk_date
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_send
    add x2, x2, :lo12:s_send
    mov w3, #4
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_rtcdc_recv
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    add x2, x28, #32
    add x3, x28, #40
    call val_to_str
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    ldr x1, [x28, #32]
    ldr w2, [x28, #40]
    call webrtc_send
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.chk_rtcdc_recv:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_recv_es
    add x2, x2, :lo12:s_recv_es
    mov w3, #4
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_date
    mov w3, #50
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.rdc_rv
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    mov w3, w8
es_exec_hobj_ext.rdc_rv:
    ldr w0, [x23, #8]    // mov edi, [r14 + HOBJ_EXTRA]
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    mov w2, #1020
    call webrtc_recv
    cmp x8, #0
    b.le es_exec_hobj_ext.handled
    mov x0, x19
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    mov x2, x8
    str x8, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.chk_date:
    tst w24, #0x80000000    // test r15d, OBJF_DATE
    b.eq es_exec_hobj_ext.chk_objproto
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_getTime
    add x2, x2, :lo12:s_getTime
    mov w3, #7
    call str_eq
    cbnz w8, es_exec_hobj_ext.dt_time
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_toISOString
    add x2, x2, :lo12:s_toISOString
    mov w3, #11
    call str_eq
    cbz w8, es_exec_hobj_ext.chk_objproto
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    adrp x8, s_iso_stub
    add x8, x8, :lo12:s_iso_stub
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    mov x14, #24    // mov qword [r13 + VAL_LEN], 24
    str x14, [x22, #16]
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.dt_time:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    ldr x8, [x23, #8]    // mov rax, [r14 + HOBJ_EXTRA]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_hobj_ext.handled

// --- Object.prototype fallback methods on any HOBJ ---
es_exec_hobj_ext.chk_objproto:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_hasOwnProperty
    add x2, x2, :lo12:s_hasOwnProperty
    mov w3, #14
    call str_eq
    cbz w8, es_exec_hobj_ext.cop_ts
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_hobj_ext.cop_b
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call vm_hobj_has_own
es_exec_hobj_ext.cop_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_hobj_ext.handled
es_exec_hobj_ext.cop_ts:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    call str_eq
    cbz w8, es_exec_hobj_ext.miss
// Only handle if object has no own/proto toString method
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    cbnz w8, es_exec_hobj_ext.miss
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    adrp x8, s_tag_obj
    add x8, x8, :lo12:s_tag_obj
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    mov x14, #15    // mov qword [r13 + VAL_LEN], 15
    str x14, [x22, #16]
    b es_exec_hobj_ext.handled

es_exec_hobj_ext.handled:
    mov w8, #1
    b es_exec_hobj_ext.ret
es_exec_hobj_ext.miss:
    mov w8, #0
es_exec_hobj_ext.ret:
    add x28, x28, #1440    // add rsp, RESP_SIZE + 96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_exec_fn_method(rdi=vm, rsi=pf, rdx=out_val)
// Handles Function.prototype.call, .apply, .bind, .toString
// Works on BOTH JVT_FN and JVT_NATIVE_FN!
// ============================================================================
es_exec_fn_method:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #448    // [rsp..383]=args_tmp (16*24), [rsp+384..407]=this_tmp
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]

// fn.call(thisArg, ...args)
    mov x0, x23
    mov x1, x24
    adrp x2, s_call
    add x2, x2, :lo12:s_call
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_fn_method.do_call

// fn.apply(thisArg, argsArr)
    mov x0, x23
    mov x1, x24
    adrp x2, s_apply
    add x2, x2, :lo12:s_apply
    mov w3, #5
    call str_eq
    cbnz w8, es_exec_fn_method.do_apply

// fn.bind(thisArg, ...boundArgs)
    mov x0, x23
    mov x1, x24
    adrp x2, s_bind
    add x2, x2, :lo12:s_bind
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_fn_method.do_bind

// fn.toString()
    mov x0, x23
    mov x1, x24
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    call str_eq
    cbz w8, es_exec_fn_method.chk_fn_hasown
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    adrp x8, s_fn_src_str
    add x8, x8, :lo12:s_fn_src_str
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    mov x14, #29    // mov qword [r13 + VAL_LEN], 29
    str x14, [x22, #16]
    b es_exec_fn_method.done

es_exec_fn_method.chk_fn_hasown:
    mov x0, x23
    mov x1, x24
    adrp x2, s_hasOwnProperty
    add x2, x2, :lo12:s_hasOwnProperty
    mov w3, #14
    call str_eq
    cbz w8, es_exec_fn_method.chk_fn_prop_call
    mov x0, x19
    mov w1, #1    // mov esi, NFN_OBJ_HASOWN
    add x2, x21, #384    // lea rdx, [r12 + PF_OBJ]
    mov x3, x21    // lea rcx, [r12 + PF_ARGS]
    ldr w4, [x21, #448]    // mov r8d, [r12 + PF_ARGC]
    mov x5, x22
    call es_call_native_fn
    b es_exec_fn_method.done

es_exec_fn_method.chk_fn_prop_call:
// Method attached as property on function object (e.g. fn.helper())
    ldr w14, [x21, #384]    // cmp dword [r12 + PF_OBJ + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_fn_method.done
    mov x0, x19
    ldr w1, [x21, #392]    // mov esi, [r12 + PF_OBJ + VAL_DATA]
    call vm_get_fn_obj
    cmp w8, #0
    b.mi es_exec_fn_method.done
    mov x0, x19
    mov w1, w8
    mov x2, x23
    mov x3, x24
    add x4, x28, #384
    call vm_hobj_get
    cbz w8, es_exec_fn_method.done
    mov x0, x19
    add x1, x28, #384
    add x2, x21, #384    // lea rdx, [r12 + PF_OBJ]
    mov x3, x21    // lea rcx, [r12 + PF_ARGS]
    ldr w4, [x21, #448]    // mov r8d, [r12 + PF_ARGC]
    mov x5, x22
    call js_call_val
    b es_exec_fn_method.done

es_exec_fn_method.do_call:
    add x0, x28, #384
    call val_set_null
    mov w4, #0
    add x3, x21, #24    // lea rcx, [r12 + PF_ARGS + VAL_SIZE]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_fn_method.call_go
    add x0, x28, #384
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    ldr x4, [x21, #448]    // mov r8, [r12 + PF_ARGC]
    sub x4, x4, #1
es_exec_fn_method.call_go:
    mov x0, x19
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    add x2, x28, #384
    mov x5, x22
    call js_call_val
    b es_exec_fn_method.done

es_exec_fn_method.do_apply:
    add x0, x28, #384
    call val_set_null
    mov w4, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_fn_method.apply_go
    add x0, x28, #384
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_fn_method.apply_go
    ldr w8, [x21, #24]    // mov eax, [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE]
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq es_exec_fn_method.apply_arr
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.ne es_exec_fn_method.apply_go
// Array-like (e.g. arguments HOBJ!)
    ldr w23, [x21, #32]    // mov r14d, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    mov x0, x19
    mov w1, w23
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    add x4, x28, #416
    call vm_hobj_get
    cbz w8, es_exec_fn_method.apply_go
    add x0, x28, #416
    call val_to_int
    cmp x8, #16
    b.ls es_exec_fn_method.aal_ok
    mov w8, #16
es_exec_fn_method.aal_ok:
    mov w24, w8
    mov w3, #0
es_exec_fn_method.aal_l:
    cmp w3, w24
    b.hs es_exec_fn_method.aal_d
    str x3, [x28, #-8]!
    mov x0, x3
    add x1, x28, #424
    call i64_to_dec
    ldr x3, [x28]
    mov x13, #24    // imul rdx, rcx, VAL_SIZE
    mul x2, x3, x13
    add x4, x28, x2
    add x4, x4, #8
    mov x0, x19
    mov w1, w23
    add x2, x28, #424
    mov x3, x8
    call vm_hobj_get
    ldr x3, [x28], #8
    add w3, w3, #1
    b es_exec_fn_method.aal_l
es_exec_fn_method.aal_d:
    mov w4, w24
    b es_exec_fn_method.apply_go
es_exec_fn_method.apply_arr:
    ldr w23, [x21, #32]    // mov r14d, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    lsl x23, x23, #5
    add x16, x19, x23    // mov r8d, [rbx + VM_ARRS_OFF + r14 + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    cmp w4, #16
    b.ls es_exec_fn_method.aa_cp
    mov w4, #16
es_exec_fn_method.aa_cp:
    add x16, x19, x23    // mov rsi, [rbx + VM_ARRS_OFF + r14 + HARR_DATA]
    add x16, x16, #3686400
    ldr x1, [x16, #3336]
    mov x0, x28
    mov x13, #24    // imul rdx, r8, VAL_SIZE
    mul x2, x4, x13
    str x4, [x28, #-8]!
    cbz x2, es_exec_fn_method.aa_nc
    call mem_copy
es_exec_fn_method.aa_nc:
    ldr x4, [x28], #8
es_exec_fn_method.apply_go:
    mov x0, x19
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    add x2, x28, #384
    mov x3, x28
    mov x5, x22
    call js_call_val
    b es_exec_fn_method.done

es_exec_fn_method.do_bind:
// Allocate a new JsFunc marked FN_FLAG_BOUND wrapping PF_OBJ + thisArg + boundArgs!
    ldr w8, [x19, #56]    // mov eax, [rbx + VM_FN_COUNT]
    cmp w8, #8192    // cmp eax, VM_MAX_FUNCS
    b.hs es_exec_fn_method.done
    mov w23, w8
    ldr w14, [x19, #56]    // inc dword [rbx + VM_FN_COUNT]
    add w14, w14, #1
    str w14, [x19, #56]
    mov x13, #384    // imul rcx, r14, FN_SIZE
    mul x3, x23, x13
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
    mov w14, #16    // mov dword [r15 + FN_FLAGS], FN_FLAG_BOUND
    str w14, [x24, #316]
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    str w8, [x24, #328]    // mov [r15 + FN_BOUND_TARGET], eax
    mov w3, #0
    ldr w14, [x21, #384]    // cmp dword [r12 + PF_OBJ + VAL_TYPE], JVT_NATIVE_FN
    cmp w14, #18
    cset w12, eq
    bfi x3, x12, #0, #8
    str w3, [x24, #376]    // mov [r15 + FN_BOUND_IS_NAT], ecx
    mov w14, #-1    // mov dword [r15 + FN_BOUND_ARGS], -1
    str w14, [x24, #332]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_fn_method.bind_ret
    add x0, x24, #336    // lea rdi, [r15 + FN_BOUND_THIS]
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_fn_method.bind_ret
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x24, #332]    // mov [r15 + FN_BOUND_ARGS], eax
    mov w3, #1
es_exec_fn_method.ba_l:
    ldr x15, [x21, #448]    // cmp rcx, [r12 + PF_ARGC]
    cmp x3, x15
    b.hs es_exec_fn_method.bind_ret
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    mov x0, x19
    ldr w1, [x24, #332]    // mov esi, [r15 + FN_BOUND_ARGS]
    add x2, x21, x8    // lea rdx, [r12 + PF_ARGS + rax]
    call vm_harr_push
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_exec_fn_method.ba_l
es_exec_fn_method.bind_ret:
    mov w14, #5    // mov dword [r13 + VAL_TYPE], JVT_FN
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0

es_exec_fn_method.done:
    add x28, x28, #448
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_call_native_fn(rdi=vm, esi=nfn_id, rdx=this_val, rcx=args, r8d=argc, r9=out_val)
// Executes first-class built-in prototype methods (e.g. [].slice.call(arguments, 2),
// Object.prototype.hasOwnProperty.call(obj, key), Object.prototype.toString.call(v))!
// ============================================================================
es_call_native_fn:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1616    // sub rsp, PF_FRAME + 64
    mov x19, x0    // vm
    mov w23, w1    // nfn_id
    mov x21, x2    // this_val
    mov x22, x5    // out_val
    str x3, [x28, #1552]    // mov [rsp + PF_FRAME + 0], rcx  ; args
    str x4, [x28, #1560]    // mov [rsp + PF_FRAME + 8], r8  ; argc

    mov x0, x22
    call val_set_null

// v0.10.0 Web Platform Native Functions (NFN_V10_FIRST .. NFN_V10_LAST)
    cmp w23, #80    // cmp r14d, NFN_V10_FIRST
    b.lo es_call_native_fn.nf_chk_wgpu
    cmp w23, #93    // cmp r14d, NFN_V10_LAST
    b.hi es_call_native_fn.nf_chk_wgpu
    mov x0, x19
    mov w1, w23
    mov x2, x21
    ldr x3, [x28, #1552]    // mov rcx, [rsp + PF_FRAME + 0]
    ldr w4, [x28, #1560]    // mov r8d, [rsp + PF_FRAME + 8]
    mov x5, x22
    call es_exec_v10_nfn
    b es_call_native_fn.done

es_call_native_fn.nf_chk_wgpu:
// v0.8.0 WebGPU Native Functions (NFN_WGPU_REQ_DEV .. NFN_WGPU_NOOP)
    cmp w23, #62    // cmp r14d, NFN_WGPU_REQ_DEV
    b.lo es_call_native_fn.nf_chk_hasown
    cmp w23, #79    // cmp r14d, NFN_WGPU_NOOP
    b.hi es_call_native_fn.nf_chk_hasown
    mov x0, x19
    mov w1, w23
    mov x2, x21
    ldr x3, [x28, #1552]    // mov rcx, [rsp + PF_FRAME + 0]
    ldr w4, [x28, #1560]    // mov r8d, [rsp + PF_FRAME + 8]
    mov x5, x22
    call es_exec_wgpu_nfn
    b es_call_native_fn.done

es_call_native_fn.nf_chk_hasown:
// NFN_OBJ_HASOWN: Object.prototype.hasOwnProperty.call(obj, key)
    cmp w23, #1    // cmp r14d, NFN_OBJ_HASOWN
    b.ne es_call_native_fn.nf_tostring
    mov w8, #0
    ldr x14, [x28, #1560]    // cmp qword [rsp + PF_FRAME + 8], 1
    cmp x14, #1
    b.lo es_call_native_fn.nf_ho_b
    cbz x21, es_call_native_fn.nf_ho_b
    mov x0, x19
    ldr x1, [x28, #1552]    // mov rsi, [rsp + PF_FRAME + 0]
    add x2, x28, #1568    // lea rdx, [rsp + PF_FRAME + 16]
    add x3, x28, #1576    // lea rcx, [rsp + PF_FRAME + 24]
    call val_to_str
    ldr w3, [x21]    // mov ecx, [r12 + VAL_TYPE]
    cmp w3, #8    // cmp ecx, JVT_HOBJ
    b.eq es_call_native_fn.nf_ho_hobj
    cmp w3, #18    // cmp ecx, JVT_NATIVE_FN
    b.eq es_call_native_fn.nf_ho_nfn
    cmp w3, #5    // cmp ecx, JVT_FN
    b.eq es_call_native_fn.nf_ho_fn
    mov w8, #0
    b es_call_native_fn.nf_ho_b
es_call_native_fn.nf_ho_nfn:
// Built-in functions have own "length" and "name", NOT "prototype"
    ldr x0, [x28, #1568]    // mov rdi, [rsp + PF_FRAME + 16]
    ldr x1, [x28, #1576]    // mov rsi, [rsp + PF_FRAME + 24]
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbnz w8, es_call_native_fn.nf_ho_b
    ldr x0, [x28, #1568]    // mov rdi, [rsp + PF_FRAME + 16]
    ldr x1, [x28, #1576]    // mov rsi, [rsp + PF_FRAME + 24]
    adrp x2, s_name
    add x2, x2, :lo12:s_name
    mov w3, #4
    call str_eq
    b es_call_native_fn.nf_ho_b
es_call_native_fn.nf_ho_fn:
    ldr x0, [x28, #1568]    // mov rdi, [rsp + PF_FRAME + 16]
    ldr x1, [x28, #1576]    // mov rsi, [rsp + PF_FRAME + 24]
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    call str_eq
    cbnz w8, es_call_native_fn.nf_ho_b
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    call vm_get_fn_obj
    cmp w8, #0
    b.mi es_call_native_fn.nf_ho_zero
    mov x0, x19
    mov w1, w8
    ldr x2, [x28, #1568]    // mov rdx, [rsp + PF_FRAME + 16]
    ldr x3, [x28, #1576]    // mov rcx, [rsp + PF_FRAME + 24]
    call vm_hobj_has_own
    b es_call_native_fn.nf_ho_b
es_call_native_fn.nf_ho_zero:
    mov w8, #0
    b es_call_native_fn.nf_ho_b
es_call_native_fn.nf_ho_hobj:
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    ldr x2, [x28, #1568]    // mov rdx, [rsp + PF_FRAME + 16]
    ldr x3, [x28, #1576]    // mov rcx, [rsp + PF_FRAME + 24]
    call vm_hobj_has_own
es_call_native_fn.nf_ho_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_call_native_fn.done

es_call_native_fn.nf_tostring:
    cmp w23, #2    // cmp r14d, NFN_OBJ_TOSTRING
    b.ne es_call_native_fn.nf_err_tostring
    cbz x21, es_call_native_fn.nts_undef
    ldr w8, [x21]    // mov eax, [r12 + VAL_TYPE]
    // cmp eax, JVT_NULL
    cbz w8, es_call_native_fn.nts_null_u
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq es_call_native_fn.nts_arr
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq es_call_native_fn.nts_str
    cmp w8, #1    // cmp eax, JVT_INT
    b.eq es_call_native_fn.nts_num
    cmp w8, #7    // cmp eax, JVT_FLOAT
    b.eq es_call_native_fn.nts_num
    cmp w8, #3    // cmp eax, JVT_BOOL
    b.eq es_call_native_fn.nts_bool
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq es_call_native_fn.nts_fn
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.eq es_call_native_fn.nts_fn
    cmp w8, #16    // cmp eax, JVT_SYMBOL
    b.eq es_call_native_fn.nts_sym
    cmp w8, #17    // cmp eax, JVT_BIGINT
    b.eq es_call_native_fn.nts_bi
    cmp w8, #4    // cmp eax, JVT_NODE
    b.eq es_call_native_fn.nts_node
    cmp w8, #6    // cmp eax, JVT_OBJ
    b.eq es_call_native_fn.nts_builtin_obj
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.ne es_call_native_fn.nts_obj
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS]
    add x16, x16, #4288512
    ldr w2, [x16, #4]
    tst w2, #0x100000    // test edx, OBJF_ERROR
    b.ne es_call_native_fn.nts_err
    tst w2, #0x80000000    // test edx, OBJF_DATE
    b.ne es_call_native_fn.nts_date
    tst w2, #0x400    // test edx, OBJF_REGEXP
    b.ne es_call_native_fn.nts_regexp
    tst w2, #0x100    // test edx, OBJF_MAP
    b.ne es_call_native_fn.nts_map
    tst w2, #0x200    // test edx, OBJF_SET
    b.ne es_call_native_fn.nts_set
    b es_call_native_fn.nts_obj
es_call_native_fn.nts_builtin_obj:
    ldr x8, [x21, #8]    // mov rax, [r12 + VAL_DATA]
    cmp x8, #5    // cmp rax, OBJ_MATH
    b.eq es_call_native_fn.nts_math
    cmp x8, #6    // cmp rax, OBJ_JSON
    b.eq es_call_native_fn.nts_json
    b es_call_native_fn.nts_obj
es_call_native_fn.nts_math:
    adrp x8, s_tag_math
    add x8, x8, :lo12:s_tag_math
    mov w3, #13
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_json:
    adrp x8, s_tag_json
    add x8, x8, :lo12:s_tag_json
    mov w3, #13
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_regexp:
    adrp x8, s_tag_regexp
    add x8, x8, :lo12:s_tag_regexp
    mov w3, #15
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_map:
    adrp x8, s_tag_map
    add x8, x8, :lo12:s_tag_map
    mov w3, #12
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_set:
    adrp x8, s_tag_set
    add x8, x8, :lo12:s_tag_set
    mov w3, #12
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_null_u:
    // cmp qword [r12 + VAL_DATA], 0
    ldr x14, [x21, #8]
    cbz x14, es_call_native_fn.nts_undef
    adrp x8, s_tag_null
    add x8, x8, :lo12:s_tag_null
    mov w3, #13
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_undef:
    adrp x8, s_tag_undef
    add x8, x8, :lo12:s_tag_undef
    mov w3, #18
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_arr:
    adrp x8, s_tag_arr
    add x8, x8, :lo12:s_tag_arr
    mov w3, #14
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_str:
    adrp x8, s_tag_str
    add x8, x8, :lo12:s_tag_str
    mov w3, #15
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_num:
    adrp x8, s_tag_num
    add x8, x8, :lo12:s_tag_num
    mov w3, #15
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_bool:
    adrp x8, s_tag_bool
    add x8, x8, :lo12:s_tag_bool
    mov w3, #16
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_fn:
    adrp x8, s_tag_fn
    add x8, x8, :lo12:s_tag_fn
    mov w3, #17
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_sym:
    adrp x8, s_tag_sym
    add x8, x8, :lo12:s_tag_sym
    mov w3, #15
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_bi:
    adrp x8, s_tag_bigint
    add x8, x8, :lo12:s_tag_bigint
    mov w3, #15
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_node:
    adrp x8, s_tag_node
    add x8, x8, :lo12:s_tag_node
    mov w3, #20
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_err:
    adrp x8, s_tag_err
    add x8, x8, :lo12:s_tag_err
    mov w3, #14
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_date:
    adrp x8, s_tag_date
    add x8, x8, :lo12:s_tag_date
    mov w3, #13
    b es_call_native_fn.nts_ret
es_call_native_fn.nts_obj:
    adrp x8, s_tag_obj
    add x8, x8, :lo12:s_tag_obj
    mov w3, #15
es_call_native_fn.nts_ret:
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_call_native_fn.done

es_call_native_fn.nf_err_tostring:
    cmp w23, #3    // cmp r14d, NFN_OBJ_VALUEOF
    b.ne es_call_native_fn.nf_err_tostring_chk
    cbz x21, es_call_native_fn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_call_native_fn.nf_vo_cp
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_prim_key
    add x2, x2, :lo12:s_prim_key
    mov w3, #8
    mov x4, x22
    call vm_hobj_get_raw
    cbnz w8, es_call_native_fn.done
es_call_native_fn.nf_vo_cp:
    mov x0, x22
    mov x1, x21
    call val_copy
    b es_call_native_fn.done
es_call_native_fn.nf_err_tostring_chk:
    cmp w23, #44    // cmp r14d, NFN_ERR_TOSTRING
    b.ne es_call_native_fn.nf_arr_slice
    cbz x21, es_call_native_fn.nets_terr
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq es_call_native_fn.nets_ok
es_call_native_fn.nets_terr:
    mov x0, x19
    mov w1, #43    // mov esi, OBJ_TYPEERROR_CTOR
    adrp x2, s_err_not_obj
    add x2, x2, :lo12:s_err_not_obj
    mov w3, #25
    call es_throw_err
    b es_call_native_fn.done
es_call_native_fn.nets_ok:
// Step 3-4: name = (this.name === undefined) ? "Error" : ToString(this.name)
    adrp x8, s_Error
    add x8, x8, :lo12:s_Error
    str x8, [x28, #1568]    // mov [rsp + PF_FRAME + 16], rax
    mov x14, #5    // mov qword [rsp + PF_FRAME + 24], 5
    str x14, [x28, #1576]
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_name
    add x2, x2, :lo12:s_name
    mov w3, #4
    add x4, x28, #1584    // lea r8, [rsp + PF_FRAME + 32]
    call vm_hobj_get
    cbz w8, es_call_native_fn.nets_msg
    // cmp dword [rsp + PF_FRAME + 32 + VAL_TYPE], JVT_NULL
    ldr w14, [x28, #1584]
    cbnz w14, es_call_native_fn.nets_name_s
    // cmp qword [rsp + PF_FRAME + 32 + VAL_DATA], 0
    ldr x14, [x28, #1592]
    cbz x14, es_call_native_fn.nets_msg
es_call_native_fn.nets_name_s:
    mov x0, x19
    add x1, x28, #1584    // lea rsi, [rsp + PF_FRAME + 32]
    add x2, x28, #1568    // lea rdx, [rsp + PF_FRAME + 16]
    add x3, x28, #1576    // lea rcx, [rsp + PF_FRAME + 24]
    call val_to_str
es_call_native_fn.nets_msg:
// Step 5-6: msg = (this.message === undefined) ? "" : ToString(this.message)
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x28, #456]    // mov [rsp + PF_P1], rax
    str xzr, [x28, #464]    // mov qword [rsp + PF_L1], 0
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_message
    add x2, x2, :lo12:s_message
    mov w3, #7
    add x4, x28, #1584    // lea r8, [rsp + PF_FRAME + 32]
    call vm_hobj_get
    cbz w8, es_call_native_fn.nets_fmt
    // cmp dword [rsp + PF_FRAME + 32 + VAL_TYPE], JVT_NULL
    ldr w14, [x28, #1584]
    cbnz w14, es_call_native_fn.nets_msg_s
    // cmp qword [rsp + PF_FRAME + 32 + VAL_DATA], 0
    ldr x14, [x28, #1592]
    cbz x14, es_call_native_fn.nets_fmt
es_call_native_fn.nets_msg_s:
    mov x0, x19
    add x1, x28, #1584    // lea rsi, [rsp + PF_FRAME + 32]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
es_call_native_fn.nets_fmt:
    ldr x4, [x28, #1576]    // mov r8, [rsp + PF_FRAME + 24]  ; name_len
    ldr x5, [x28, #464]    // mov r9, [rsp + PF_L1]  ; msg_len
    cbz x4, es_call_native_fn.nets_ret_msg
    cbz x5, es_call_native_fn.nets_ret_name
// name + ": " + msg in PF_SCRATCH
    mov x9, x4
    add x9, x9, #2
    add x9, x9, x5
    cmp x9, #1020
    b.ls es_call_native_fn.nets_c
    mov w9, #1020
es_call_native_fn.nets_c:
    add x0, x28, #520    // lea rdi, [rsp + PF_SCRATCH]
    ldr x1, [x28, #1568]    // mov rsi, [rsp + PF_FRAME + 16]
    mov x2, x4
    stp x5, x4, [x28, #-16]!
    call mem_copy
    ldp x5, x4, [x28], #16
    mov w14, #8250    // mov word [rsp + PF_SCRATCH + r8], ': '
    add x16, x28, x4
    strh w14, [x16, #520]
    add x0, x28, x4    // lea rdi, [rsp + PF_SCRATCH + r8 + 2]
    add x0, x0, #522
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    mov x2, x5
    stp x5, x4, [x28, #-16]!
    call mem_copy
    ldp x5, x4, [x28], #16
    add x2, x4, x5
    add x2, x2, #2
    mov x0, x19
    add x1, x28, #520    // lea rsi, [rsp + PF_SCRATCH]
    str x2, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_call_native_fn.done
es_call_native_fn.nets_ret_msg:
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    ldr x8, [x28, #456]    // mov rax, [rsp + PF_P1]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x5, [x22, #16]    // mov [r13 + VAL_LEN], r9
    b es_call_native_fn.done
es_call_native_fn.nets_ret_name:
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    ldr x8, [x28, #1568]    // mov rax, [rsp + PF_FRAME + 16]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x4, [x22, #16]    // mov [r13 + VAL_LEN], r8
    b es_call_native_fn.done

es_call_native_fn.nf_arr_slice:
// CRITICAL for Preact: [].slice.call(arguments, 2)!
// Handles BOTH JVT_ARR and array-like JVT_HOBJ (arguments, NodeList)!
    cmp w23, #4    // cmp r14d, NFN_ARR_SLICE
    b.ne es_call_native_fn.nf_dispatch_pf
    cbz x21, es_call_native_fn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.eq es_call_native_fn.nf_dispatch_pf
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_call_native_fn.done
// Convert array-like HOBJ slice to a new JVT_ARR
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, s_length
    add x2, x2, :lo12:s_length
    mov w3, #6
    add x4, x28, #1584    // lea r8, [rsp + PF_FRAME + 32]
    call vm_hobj_get
    cbz w8, es_call_native_fn.nas_empty
    add x0, x28, #1584    // lea rdi, [rsp + PF_FRAME + 32]
    call val_to_int
    mov x23, x8    // len
    mov w24, #0    // start = 0
    str x23, [x28, #1568]    // mov [rsp + PF_FRAME + 16], r14  ; end = len
    ldr x14, [x28, #1560]    // cmp qword [rsp + PF_FRAME + 8], 1
    cmp x14, #1
    b.lo es_call_native_fn.nas_go
    ldr x0, [x28, #1552]    // mov rdi, [rsp + PF_FRAME + 0]
    call val_to_int
    mov x24, x8
    cmp x24, #0
    b.pl es_call_native_fn.nas_s_ok
    adds x24, x24, x23
    b.pl es_call_native_fn.nas_s_ok
    mov w24, #0
es_call_native_fn.nas_s_ok:
    cmp x24, x23
    csel x24, x23, x24, hi
    ldr x14, [x28, #1560]    // cmp qword [rsp + PF_FRAME + 8], 2
    cmp x14, #2
    b.lo es_call_native_fn.nas_go
    ldr x0, [x28, #1552]    // mov rdi, [rsp + PF_FRAME + 0]
    add x0, x0, #24    // add rdi, VAL_SIZE
    call val_to_int
    cmp x8, #0
    b.pl es_call_native_fn.nas_e_ok
    adds x8, x8, x23
    b.pl es_call_native_fn.nas_e_ok
    mov w8, #0
es_call_native_fn.nas_e_ok:
    cmp x8, x23
    csel x8, x23, x8, hi
    str x8, [x28, #1568]    // mov [rsp + PF_FRAME + 16], rax
es_call_native_fn.nas_go:
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #1576]    // mov [rsp + PF_FRAME + 24], eax
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
es_call_native_fn.nas_l:
    ldr x15, [x28, #1568]    // cmp r15, [rsp + PF_FRAME + 16]
    cmp x24, x15
    b.hs es_call_native_fn.done
    mov x0, x24
    add x1, x28, #520    // lea rsi, [rsp + PF_SCRATCH]
    call i64_to_dec
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    add x2, x28, #520    // lea rdx, [rsp + PF_SCRATCH]
    mov x3, x8
    add x4, x28, #1584    // lea r8, [rsp + PF_FRAME + 32]
    call vm_hobj_get
    mov x0, x19
    ldr w1, [x28, #1576]    // mov esi, [rsp + PF_FRAME + 24]
    add x2, x28, #1584    // lea rdx, [rsp + PF_FRAME + 32]
    call vm_harr_push
    add x24, x24, #1
    b es_call_native_fn.nas_l
es_call_native_fn.nas_empty:
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_call_native_fn.done

es_call_native_fn.nf_dispatch_pf:
// Handle static native functions (Object.assign, Array.isArray, performance.now, Date.now, etc.)
    cmp w23, #45    // cmp r14d, NFN_MAP_GET
    b.hs es_call_native_fn.nf_chk_ext_nfn
    cmp w23, #32    // cmp r14d, NFN_OBJ_ASSIGN
    b.lo es_call_native_fn.nf_dispatch_inst
    b es_call_native_fn.nf_static_setup
es_call_native_fn.nf_chk_ext_nfn:
    cmp w23, #56    // cmp r14d, NFN_PROM_RESOLVE
    b.lo es_call_native_fn.nf_dispatch_inst
es_call_native_fn.nf_static_setup:
    ldr x3, [x28, #1560]    // mov rcx, [rsp + PF_FRAME + 8]
    cmp x3, #16
    b.ls es_call_native_fn.nfs_ac
    mov w3, #16
es_call_native_fn.nfs_ac:
    str x3, [x28, #448]    // mov [rsp + PF_ARGC], rcx
    cbz x3, es_call_native_fn.nfs_sel
    mov x13, #24    // imul rdx, rcx, VAL_SIZE
    mul x2, x3, x13
    mov x0, x28
    ldr x1, [x28, #1552]    // mov rsi, [rsp + PF_FRAME + 0]
    call mem_copy
es_call_native_fn.nfs_sel:
    cmp w23, #37    // cmp r14d, NFN_ARR_ISARRAY
    b.eq es_call_native_fn.nfs_isarr
    cmp w23, #38    // cmp r14d, NFN_PERF_NOW
    b.eq es_call_native_fn.nfs_pnow
    cmp w23, #39    // cmp r14d, NFN_DATE_NOW
    b.eq es_call_native_fn.nfs_dnow
    cmp w23, #32    // cmp r14d, NFN_OBJ_ASSIGN
    b.eq es_call_native_fn.nfs_oass
    cmp w23, #33    // cmp r14d, NFN_OBJ_KEYS
    b.eq es_call_native_fn.nfs_okeys
    cmp w23, #34    // cmp r14d, NFN_OBJ_IS
    b.eq es_call_native_fn.nfs_ois
    cmp w23, #35    // cmp r14d, NFN_OBJ_CREATE
    b.eq es_call_native_fn.nfs_ocreate
    cmp w23, #36    // cmp r14d, NFN_OBJ_DEFPROP
    b.eq es_call_native_fn.nfs_odef
    cmp w23, #40    // cmp r14d, NFN_OBJ_FREEZE
    b.eq es_call_native_fn.nfs_ofrz
    cmp w23, #41    // cmp r14d, NFN_OBJ_GETPROTO
    b.eq es_call_native_fn.nfs_ogp
    cmp w23, #42    // cmp r14d, NFN_OBJ_SETPROTO
    b.eq es_call_native_fn.nfs_osp
    cmp w23, #43    // cmp r14d, NFN_DOMPARSER_PARSE
    b.eq es_call_native_fn.nfs_domparse
    cmp w23, #56    // cmp r14d, NFN_PROM_RESOLVE
    b.eq es_call_native_fn.nfs_pres
    cmp w23, #57    // cmp r14d, NFN_PROM_REJECT
    b.eq es_call_native_fn.nfs_prej
    cmp w23, #58    // cmp r14d, NFN_SYM_FOR
    b.eq es_call_native_fn.nfs_sfor
    cmp w23, #59    // cmp r14d, NFN_SYM_KEYFOR
    b.eq es_call_native_fn.nfs_skf
    cmp w23, #60    // cmp r14d, NFN_JSON_PARSE
    b.eq es_call_native_fn.nfs_jparse
    cmp w23, #61    // cmp r14d, NFN_JSON_STRINGIFY
    b.eq es_call_native_fn.nfs_jstr
    b es_call_native_fn.done
es_call_native_fn.nfs_pres:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #21    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_PROMISE_CTOR
    str x14, [x28, #392]
    adrp x8, s_resolve
    add x8, x8, :lo12:s_resolve
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #7    // mov qword [rsp + PF_MLEN], 7
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_promise_ns
    b es_call_native_fn.done
es_call_native_fn.nfs_prej:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #21    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_PROMISE_CTOR
    str x14, [x28, #392]
    adrp x8, s_reject
    add x8, x8, :lo12:s_reject
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #6    // mov qword [rsp + PF_MLEN], 6
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_promise_ns
    b es_call_native_fn.done
es_call_native_fn.nfs_sfor:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #36    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_SYMBOL_CTOR
    str x14, [x28, #392]
    adrp x8, s_for
    add x8, x8, :lo12:s_for
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #3    // mov qword [rsp + PF_MLEN], 3
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done
es_call_native_fn.nfs_skf:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #36    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_SYMBOL_CTOR
    str x14, [x28, #392]
    adrp x8, s_keyFor
    add x8, x8, :lo12:s_keyFor
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #6    // mov qword [rsp + PF_MLEN], 6
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done
es_call_native_fn.nfs_jparse:
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo es_call_native_fn.done
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #456    // lea rdx, [rsp + PF_P1]
    add x3, x28, #464    // lea rcx, [rsp + PF_L1]
    call val_to_str
    mov x0, x19
    ldr x1, [x28, #456]    // mov rsi, [rsp + PF_P1]
    ldr x2, [x28, #464]    // mov rdx, [rsp + PF_L1]
    mov x3, x22
    call json_parse_str
    b es_call_native_fn.done
es_call_native_fn.nfs_jstr:
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo es_call_native_fn.done
    str xzr, [x28, #1568]    // mov qword [rsp + PF_FRAME + 16], 0
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #520    // lea rdx, [rsp + PF_SCRATCH]
    add x3, x28, #1568    // lea rcx, [rsp + PF_FRAME + 16]
    mov w4, #1020
    mov w5, #0
    call json_stringify_val
    mov x0, x19
    add x1, x28, #520    // lea rsi, [rsp + PF_SCRATCH]
    ldr x2, [x28, #1568]    // mov rdx, [rsp + PF_FRAME + 16]
    str x2, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_call_native_fn.done
es_call_native_fn.nfs_domparse:
// DOMParser.prototype.parseFromString(html, mime) -> detached fragment node with parsed HTML!
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, #5    // mov esi, NODE_FRAGMENT
    mov w2, #56    // mov edx, TAG_UNKNOWN
    call dom_create_node
    cmp w8, #0
    b.mi es_call_native_fn.done
    mov w23, w8    // frag_node_idx
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo es_call_native_fn.done
    mov x0, x19
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    add x2, x28, #1568    // lea rdx, [rsp + PF_FRAME + 16]  ; html_ptr
    add x3, x28, #1576    // lea rcx, [rsp + PF_FRAME + 24]  ; html_len
    call val_to_str
    ldr x4, [x28, #1568]    // mov r8, [rsp + PF_FRAME + 16]
    ldr x5, [x28, #1576]    // mov r9, [rsp + PF_FRAME + 24]
// If HTML contains `<template`, extract inner HTML between `<template...>` and `</template>` (htmx P()!)
    stp x5, x4, [x28, #-16]!
    mov x0, x4
    mov x1, x5
    adrp x2, s_tmpl_open
    add x2, x2, :lo12:s_tmpl_open
    mov w3, #9
    call str_find_substr
    ldp x5, x4, [x28], #16
    cmp x8, #0
    b.mi es_call_native_fn.ndp_parse
// Advance past '>' of <template ...>
    mov x3, x8
    add x3, x3, #9
es_call_native_fn.ndp_gt:
    cmp x3, x5
    b.hs es_call_native_fn.ndp_parse
    ldrb w14, [x4, x3]
    cmp w14, #62
    b.eq es_call_native_fn.ndp_after_gt
    add x3, x3, #1
    b es_call_native_fn.ndp_gt
es_call_native_fn.ndp_after_gt:
    add x3, x3, #1
    add x4, x4, x3
    sub x5, x5, x3
// Find closing `</template>`
    mov x0, x4
    mov x1, x5
    adrp x2, s_tmpl_close
    add x2, x2, :lo12:s_tmpl_close
    mov w3, #11
    stp x5, x4, [x28, #-16]!
    call str_find_substr
    ldp x5, x4, [x28], #16
    cmp x8, #0
    b.mi es_call_native_fn.ndp_parse
    mov x5, x8
es_call_native_fn.ndp_parse:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w23
    mov x2, x4
    mov x3, x5
    call dom_set_inner_html
    b es_call_native_fn.done
es_call_native_fn.nfs_isarr:
    mov w8, #0
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo es_call_native_fn.nfs_isarr_s
    ldr w14, [x28]    // cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_ARR
    cmp w14, #9
    cset w12, eq
    bfi x8, x12, #0, #8
es_call_native_fn.nfs_isarr_s:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_call_native_fn.done
es_call_native_fn.nfs_pnow:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #52    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_PERF_NS
    str x14, [x28, #392]
    adrp x8, s_now
    add x8, x8, :lo12:s_now
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #3    // mov qword [rsp + PF_MLEN], 3
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done
es_call_native_fn.nfs_dnow:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #51    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_DATE_CTOR
    str x14, [x28, #392]
    adrp x8, s_now
    add x8, x8, :lo12:s_now
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #3    // mov qword [rsp + PF_MLEN], 3
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done
es_call_native_fn.nfs_oass:
// Object.assign(dst, ...srcs)
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo es_call_native_fn.done
    mov x0, x22
    mov x1, x28    // lea rsi, [rsp + PF_ARGS]
    call val_copy
    ldr w14, [x28]    // cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_call_native_fn.done
    ldr w23, [x28, #8]    // mov r14d, [rsp + PF_ARGS + VAL_DATA]
    mov w24, #1
es_call_native_fn.nfs_oa_l:
    ldr x15, [x28, #448]    // cmp r15, [rsp + PF_ARGC]
    cmp x24, x15
    b.hs es_call_native_fn.done
    mov x13, #24    // imul rax, r15, VAL_SIZE
    mul x8, x24, x13
    ldr w14, [x28, x8]    // cmp dword [rsp + PF_ARGS + rax + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_call_native_fn.nfs_oa_n
    add x16, x28, x8    // mov eax, [rsp + PF_ARGS + rax + VAL_DATA]
    ldr w8, [x16, #8]
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x4, x19, x3    // lea r8, [rbx + VM_OBJS_OFF + rcx]
    add x4, x4, #4288512
    mov w3, #0
es_call_native_fn.nfs_oa_p:
    ldr w15, [x4]    // cmp ecx, [r8 + HOBJ_PROP_COUNT]
    cmp w3, w15
    b.hs es_call_native_fn.nfs_oa_n
    mov x13, #40    // imul rdx, rcx, PROP_SIZE
    mul x2, x3, x13
    stp x4, x3, [x28, #-16]!
    mov x5, x2
    mov x0, x19
    mov w1, w23
    add x16, x4, x5    // mov rdx, [r8 + HOBJ_PROPS + r9 + PROP_KEY_PTR]
    ldr x2, [x16, #24]
    add x16, x4, x5    // mov rcx, [r8 + HOBJ_PROPS + r9 + PROP_KEY_LEN]
    ldr x3, [x16, #32]
    add x4, x4, x5    // lea r8, [r8 + HOBJ_PROPS + r9 + PROP_VAL]
    add x4, x4, #40
    call vm_hobj_set
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b es_call_native_fn.nfs_oa_p
es_call_native_fn.nfs_oa_n:
    add w24, w24, #1
    b es_call_native_fn.nfs_oa_l
es_call_native_fn.nfs_okeys:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #34    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_OBJECT_NS
    str x14, [x28, #392]
    adrp x8, s_getOwnPropNames
    add x8, x8, :lo12:s_getOwnPropNames
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #19    // mov qword [rsp + PF_MLEN], 19
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done
es_call_native_fn.nfs_ois:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #34    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_OBJECT_NS
    str x14, [x28, #392]
    adrp x8, s_is
    add x8, x8, :lo12:s_is
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #2    // mov qword [rsp + PF_MLEN], 2
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done
es_call_native_fn.nfs_ocreate:
    mov x0, x19
    call vm_hobj_new
    mov w23, w8
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x28, #448]    // cmp qword [rsp + PF_ARGC], 1
    cmp x14, #1
    b.lo es_call_native_fn.done
    ldr w14, [x28]    // cmp dword [rsp + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_call_native_fn.done
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x28    // lea r8, [rsp + PF_ARGS]
    call vm_hobj_set
    b es_call_native_fn.done
es_call_native_fn.nfs_odef:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #34    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_OBJECT_NS
    str x14, [x28, #392]
    adrp x8, s_defineProperty
    add x8, x8, :lo12:s_defineProperty
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #14    // mov qword [rsp + PF_MLEN], 14
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done
es_call_native_fn.nfs_ofrz:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #34    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_OBJECT_NS
    str x14, [x28, #392]
    adrp x8, s_freeze
    add x8, x8, :lo12:s_freeze
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #6    // mov qword [rsp + PF_MLEN], 6
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done
es_call_native_fn.nfs_ogp:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #34    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_OBJECT_NS
    str x14, [x28, #392]
    adrp x8, s_getPrototypeOf
    add x8, x8, :lo12:s_getPrototypeOf
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #14    // mov qword [rsp + PF_MLEN], 14
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done
es_call_native_fn.nfs_osp:
    mov w14, #6    // mov dword [rsp + PF_OBJ + VAL_TYPE], JVT_OBJ
    str w14, [x28, #384]
    mov x14, #34    // mov qword [rsp + PF_OBJ + VAL_DATA], OBJ_OBJECT_NS
    str x14, [x28, #392]
    adrp x8, s_setPrototypeOf
    add x8, x8, :lo12:s_setPrototypeOf
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    mov x14, #14    // mov qword [rsp + PF_MLEN], 14
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call es_exec_ns_method
    b es_call_native_fn.done

es_call_native_fn.nf_dispatch_inst:
// Populate synthetic PF_FRAME on stack and dispatch to vm_exec_arr / vm_exec_str!
    cbz x21, es_call_native_fn.done
    add x0, x28, #384    // lea rdi, [rsp + PF_OBJ]
    mov x1, x21
    call val_copy
    ldr x3, [x28, #1560]    // mov rcx, [rsp + PF_FRAME + 8]
    cmp x3, #16
    b.ls es_call_native_fn.nfp_ac
    mov w3, #16
es_call_native_fn.nfp_ac:
    str x3, [x28, #448]    // mov [rsp + PF_ARGC], rcx
    cbz x3, es_call_native_fn.nfp_sel
    mov x13, #24    // imul rdx, rcx, VAL_SIZE
    mul x2, x3, x13
    mov x0, x28
    ldr x1, [x28, #1552]    // mov rsi, [rsp + PF_FRAME + 0]
    call mem_copy
es_call_native_fn.nfp_sel:
    cmp w23, #4    // cmp r14d, NFN_ARR_SLICE
    b.eq es_call_native_fn.nfp_aslice
    cmp w23, #29    // cmp r14d, NFN_PROM_THEN
    b.eq es_call_native_fn.nfp_pthen
    cmp w23, #5    // cmp r14d, NFN_ARR_PUSH
    b.eq es_call_native_fn.nfp_apush
    cmp w23, #6    // cmp r14d, NFN_ARR_POP
    b.eq es_call_native_fn.nfp_apop
    cmp w23, #7    // cmp r14d, NFN_ARR_SHIFT
    b.eq es_call_native_fn.nfp_ashift
    cmp w23, #8    // cmp r14d, NFN_ARR_UNSHIFT
    b.eq es_call_native_fn.nfp_aunshift
    cmp w23, #9    // cmp r14d, NFN_ARR_SPLICE
    b.eq es_call_native_fn.nfp_asplice
    cmp w23, #10    // cmp r14d, NFN_ARR_CONCAT
    b.eq es_call_native_fn.nfp_aconcat
    cmp w23, #11    // cmp r14d, NFN_ARR_JOIN
    b.eq es_call_native_fn.nfp_ajoin
    cmp w23, #12    // cmp r14d, NFN_ARR_INDEXOF
    b.eq es_call_native_fn.nfp_aindexof
    cmp w23, #13    // cmp r14d, NFN_ARR_MAP
    b.eq es_call_native_fn.nfp_amap
    cmp w23, #14    // cmp r14d, NFN_ARR_FILTER
    b.eq es_call_native_fn.nfp_afilter
    cmp w23, #15    // cmp r14d, NFN_ARR_FOREACH
    b.eq es_call_native_fn.nfp_aforeach
    cmp w23, #16    // cmp r14d, NFN_ARR_REDUCE
    b.eq es_call_native_fn.nfp_areduce
    cmp w23, #17    // cmp r14d, NFN_ARR_SOME
    b.eq es_call_native_fn.nfp_asome
    cmp w23, #18    // cmp r14d, NFN_ARR_EVERY
    b.eq es_call_native_fn.nfp_aevery
    cmp w23, #19    // cmp r14d, NFN_ARR_FIND
    b.eq es_call_native_fn.nfp_afind
    cmp w23, #20    // cmp r14d, NFN_STR_SLICE
    b.eq es_call_native_fn.nfp_sslice
    cmp w23, #21    // cmp r14d, NFN_STR_SPLIT
    b.eq es_call_native_fn.nfp_ssplit
    cmp w23, #22    // cmp r14d, NFN_STR_REPLACE
    b.eq es_call_native_fn.nfp_srepl
    cmp w23, #23    // cmp r14d, NFN_STR_INDEXOF
    b.eq es_call_native_fn.nfp_sio
    cmp w23, #24    // cmp r14d, NFN_STR_TRIM
    b.eq es_call_native_fn.nfp_strim
    cmp w23, #45    // cmp r14d, NFN_MAP_GET
    b.eq es_call_native_fn.nfp_mget
    cmp w23, #46    // cmp r14d, NFN_MAP_SET
    b.eq es_call_native_fn.nfp_mset
    cmp w23, #47    // cmp r14d, NFN_MAP_HAS
    b.eq es_call_native_fn.nfp_mhas
    cmp w23, #48    // cmp r14d, NFN_MAP_DELETE
    b.eq es_call_native_fn.nfp_mdel
    cmp w23, #49    // cmp r14d, NFN_MAP_CLEAR
    b.eq es_call_native_fn.nfp_mclr
    cmp w23, #50    // cmp r14d, NFN_SET_ADD
    b.eq es_call_native_fn.nfp_sadd
    cmp w23, #51    // cmp r14d, NFN_SET_HAS
    b.eq es_call_native_fn.nfp_shas
    cmp w23, #52    // cmp r14d, NFN_SET_DELETE
    b.eq es_call_native_fn.nfp_sdel
    cmp w23, #53    // cmp r14d, NFN_SET_CLEAR
    b.eq es_call_native_fn.nfp_sclr
    cmp w23, #54    // cmp r14d, NFN_REGEXP_EXEC
    b.eq es_call_native_fn.nfp_rexec
    cmp w23, #55    // cmp r14d, NFN_REGEXP_TEST
    b.eq es_call_native_fn.nfp_rtest
    b es_call_native_fn.done

es_call_native_fn.nfp_aslice:
    adrp x8, s_slice
    add x8, x8, :lo12:s_slice
    str x8, [x28, #432]
    mov x14, #5
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_apush:
    adrp x8, s_push
    add x8, x8, :lo12:s_push
    str x8, [x28, #432]
    mov x14, #4
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_apop:
    adrp x8, s_pop
    add x8, x8, :lo12:s_pop
    str x8, [x28, #432]
    mov x14, #3
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_ashift:
    adrp x8, s_shift
    add x8, x8, :lo12:s_shift
    str x8, [x28, #432]
    mov x14, #5
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_aunshift:
    adrp x8, s_unshift
    add x8, x8, :lo12:s_unshift
    str x8, [x28, #432]
    mov x14, #7
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_asplice:
    adrp x8, s_splice
    add x8, x8, :lo12:s_splice
    str x8, [x28, #432]
    mov x14, #6
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_aconcat:
    adrp x8, s_concat
    add x8, x8, :lo12:s_concat
    str x8, [x28, #432]
    mov x14, #6
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_ajoin:
    adrp x8, s_join
    add x8, x8, :lo12:s_join
    str x8, [x28, #432]
    mov x14, #4
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_aindexof:
    adrp x8, s_indexOf
    add x8, x8, :lo12:s_indexOf
    str x8, [x28, #432]
    mov x14, #7
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_amap:
    adrp x8, s_map
    add x8, x8, :lo12:s_map
    str x8, [x28, #432]
    mov x14, #3
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_afilter:
    adrp x8, s_filter
    add x8, x8, :lo12:s_filter
    str x8, [x28, #432]
    mov x14, #6
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_aforeach:
    adrp x8, s_forEach
    add x8, x8, :lo12:s_forEach
    str x8, [x28, #432]
    mov x14, #7
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_areduce:
    adrp x8, s_reduce
    add x8, x8, :lo12:s_reduce
    str x8, [x28, #432]
    mov x14, #6
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_asome:
    adrp x8, s_some
    add x8, x8, :lo12:s_some
    str x8, [x28, #432]
    mov x14, #4
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_aevery:
    adrp x8, s_every
    add x8, x8, :lo12:s_every
    str x8, [x28, #432]
    mov x14, #5
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_afind:
    adrp x8, s_find
    add x8, x8, :lo12:s_find
    str x8, [x28, #432]
    mov x14, #4
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_arr
    b es_call_native_fn.done
es_call_native_fn.nfp_sslice:
    adrp x8, s_slice
    add x8, x8, :lo12:s_slice
    str x8, [x28, #432]
    mov x14, #5
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_str
    b es_call_native_fn.done
es_call_native_fn.nfp_ssplit:
    adrp x8, s_split
    add x8, x8, :lo12:s_split
    str x8, [x28, #432]
    mov x14, #5
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_str
    b es_call_native_fn.done
es_call_native_fn.nfp_srepl:
    adrp x8, s_replace
    add x8, x8, :lo12:s_replace
    str x8, [x28, #432]
    mov x14, #7
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_str
    b es_call_native_fn.done
es_call_native_fn.nfp_sio:
    adrp x8, s_indexOf
    add x8, x8, :lo12:s_indexOf
    str x8, [x28, #432]
    mov x14, #7
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_str
    b es_call_native_fn.done
es_call_native_fn.nfp_strim:
    adrp x8, s_trim
    add x8, x8, :lo12:s_trim
    str x8, [x28, #432]
    mov x14, #4
    str x14, [x28, #440]
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_str
    b es_call_native_fn.done
es_call_native_fn.nfp_pthen:
    mov x0, x19
    mov x1, x28
    mov x2, x22
    mov w3, #0
    call vm_promise_then_catch
    b es_call_native_fn.done

es_call_native_fn.nfp_mget:
    adrp x8, s_get
    add x8, x8, :lo12:s_get
    mov w3, #3
    b es_call_native_fn.nfp_map_go
es_call_native_fn.nfp_mset:
    adrp x8, s_set
    add x8, x8, :lo12:s_set
    mov w3, #3
    b es_call_native_fn.nfp_map_go
es_call_native_fn.nfp_mhas:
    adrp x8, s_has
    add x8, x8, :lo12:s_has
    mov w3, #3
    b es_call_native_fn.nfp_map_go
es_call_native_fn.nfp_mdel:
    adrp x8, s_delete
    add x8, x8, :lo12:s_delete
    mov w3, #6
    b es_call_native_fn.nfp_map_go
es_call_native_fn.nfp_mclr:
    adrp x8, s_clear
    add x8, x8, :lo12:s_clear
    mov w3, #5
es_call_native_fn.nfp_map_go:
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    str x3, [x28, #440]    // mov [rsp + PF_MLEN], rcx
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_call_native_fn.nfp_not_map
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_call_native_fn.nfp_not_map
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x3, x19, x3    // lea rcx, [rbx + VM_OBJS_OFF + rcx]
    add x3, x3, #4288512
    ldr w2, [x3, #4]    // mov edx, [rcx + HOBJ_FLAGS]
    movz w13, #0x100    // and edx, OBJF_MAP | OBJF_WEAKMAP
    movk w13, #0x2, lsl #16
    and w2, w2, w13
    cmp w2, #256    // cmp edx, OBJF_MAP
    b.ne es_call_native_fn.nfp_not_map
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_map_method
    b es_call_native_fn.done
es_call_native_fn.nfp_not_map:
    mov x0, x19
    mov w1, #43    // mov esi, OBJ_TYPEERROR_CTOR
    adrp x2, s_err_not_map
    add x2, x2, :lo12:s_err_not_map
    mov w3, #52
    call es_throw_err
    b es_call_native_fn.done

es_call_native_fn.nfp_sadd:
    adrp x8, s_add
    add x8, x8, :lo12:s_add
    mov w3, #3
    b es_call_native_fn.nfp_set_go
es_call_native_fn.nfp_shas:
    adrp x8, s_has
    add x8, x8, :lo12:s_has
    mov w3, #3
    b es_call_native_fn.nfp_set_go
es_call_native_fn.nfp_sdel:
    adrp x8, s_delete
    add x8, x8, :lo12:s_delete
    mov w3, #6
    b es_call_native_fn.nfp_set_go
es_call_native_fn.nfp_sclr:
    adrp x8, s_clear
    add x8, x8, :lo12:s_clear
    mov w3, #5
es_call_native_fn.nfp_set_go:
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    str x3, [x28, #440]    // mov [rsp + PF_MLEN], rcx
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_call_native_fn.nfp_not_set
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_call_native_fn.nfp_not_set
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x3, x19, x3    // lea rcx, [rbx + VM_OBJS_OFF + rcx]
    add x3, x3, #4288512
    ldr w2, [x3, #4]    // mov edx, [rcx + HOBJ_FLAGS]
    movz w13, #0x200    // and edx, OBJF_SET | OBJF_WEAKSET
    movk w13, #0x4, lsl #16
    and w2, w2, w13
    cmp w2, #512    // cmp edx, OBJF_SET
    b.ne es_call_native_fn.nfp_not_set
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_set_method
    b es_call_native_fn.done
es_call_native_fn.nfp_not_set:
    mov x0, x19
    mov w1, #43    // mov esi, OBJ_TYPEERROR_CTOR
    adrp x2, s_err_not_set
    add x2, x2, :lo12:s_err_not_set
    mov w3, #52
    call es_throw_err
    b es_call_native_fn.done

es_call_native_fn.nfp_rexec:
    adrp x8, s_exec
    add x8, x8, :lo12:s_exec
    mov w3, #4
    b es_call_native_fn.nfp_re_go
es_call_native_fn.nfp_rtest:
    adrp x8, s_test
    add x8, x8, :lo12:s_test
    mov w3, #4
es_call_native_fn.nfp_re_go:
    str x8, [x28, #432]    // mov [rsp + PF_MPTR], rax
    str x3, [x28, #440]    // mov [rsp + PF_MLEN], rcx
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_call_native_fn.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_call_native_fn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x3, x19, x3    // lea rcx, [rbx + VM_OBJS_OFF + rcx]
    add x3, x3, #4288512
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_exec_regexp_method
    b es_call_native_fn.done

es_call_native_fn.done:
    add x28, x28, #1616    // add rsp, PF_FRAME + 64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_nfn_length(edi=nfn_id) -> eax = ES spec .length
// ============================================================================
es_nfn_length:
    mov w8, #0
    cmp w0, #61
    b.hi es_nfn_length.ret
    adrp x3, es_nfn_len_tbl
    add x3, x3, :lo12:es_nfn_len_tbl
    ldrb w8, [x3, x0]
es_nfn_length.ret:
    return

// ============================================================================
// v0.8.0 WebGPU JS Host Bindings Helpers
// ============================================================================

// es_set_nfn_prop(rdi=vm, esi=hobj_id, rdx=key_ptr, rcx=key_len, r8d=nfn_id)
es_set_nfn_prop:
    sub x28, x28, #40
    mov w14, #18    // mov dword [rsp + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x28]
    str wzr, [x28, #4]    // mov dword [rsp + VAL_EXTRA], 0
    str x4, [x28, #8]    // mov [rsp + VAL_DATA], r8
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x4, x28
    call vm_hobj_set
    add x28, x28, #40
    return

// es_webgpu_make_ctx(rdi=vm, esi=canvas_id, rdx=out_val)
es_webgpu_make_ctx:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0
    mov w21, w1
    mov x22, x2
    adrp x16, g_wgpu_canvas_id
    str w21, [x16, :lo12:g_wgpu_canvas_id]
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_webgpu_make_ctx.fail
    mov w23, w8
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r12
    add x16, x16, #4288512
    str x21, [x16, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, s_configure
    add x2, x2, :lo12:s_configure
    mov w3, #9
    mov w4, #70    // mov r8d, NFN_WGPU_CTX_CFG
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_getCurrentTex
    add x2, x2, :lo12:s_getCurrentTex
    mov w3, #17
    mov w4, #71    // mov r8d, NFN_WGPU_CTX_TEX
    call es_set_nfn_prop
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
es_webgpu_make_ctx.fail:
    add x28, x28, #8
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// es_wgpu_exec_cmd(rdi=vm, esi=cmd_hobj_id)
es_wgpu_exec_cmd:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0
    cmp w1, #16384    // cmp esi, VM_MAX_OBJS
    b.hs es_wgpu_exec_cmd.ret
    mov x13, #3872    // imul rcx, rsi, HOBJ_SIZE
    mul x3, x1, x13
    add x16, x19, x3    // mov rax, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x8, [x16, #8]
    cmp x8, #16
    b.hs es_wgpu_exec_cmd.ret
    lsl x8, x8, #5
    adrp x21, g_wgpu_cmds
    add x21, x21, :lo12:g_wgpu_cmds
    add x21, x21, x8
    // cmp dword [r12 + WGCMD_DRAWN], 0
    ldr w14, [x21, #24]
    cbz w14, es_wgpu_exec_cmd.ret
    ldr w0, [x21, #4]    // mov edi, [r12 + WGCMD_PIPE]
    cmp w0, #0
    b.mi es_wgpu_exec_cmd.ret
    ldr w8, [x21]    // mov eax, [r12 + WGCMD_KIND]
    cmp w8, #1
    b.eq es_wgpu_exec_cmd.do_render
    cmp w8, #2
    b.ne es_wgpu_exec_cmd.ret
    ldr w1, [x21, #12]    // mov esi, [r12 + WGCMD_WX]
    ldr w2, [x21, #16]    // mov edx, [r12 + WGCMD_WY]
    ldr w3, [x21, #20]    // mov ecx, [r12 + WGCMD_WZ]
    adrp x16, g_wgpu_ubuf_id
    ldr w4, [x16, :lo12:g_wgpu_ubuf_id]
    adrp x16, g_wgpu_sbuf_id
    ldr w5, [x16, :lo12:g_wgpu_sbuf_id]
    call webgpu_dispatch
    b es_wgpu_exec_cmd.ret
es_wgpu_exec_cmd.do_render:
    ldr w1, [x21, #8]    // mov esi, [r12 + WGCMD_CANVAS]
    cmp w1, #0
    b.pl es_wgpu_exec_cmd.cid_ok
    adrp x16, g_wgpu_canvas_id
    ldr w1, [x16, :lo12:g_wgpu_canvas_id]
es_wgpu_exec_cmd.cid_ok:
    adrp x16, g_wgpu_ubuf_id
    ldr w2, [x16, :lo12:g_wgpu_ubuf_id]
    call webgpu_present_canvas
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    cbz x8, es_wgpu_exec_cmd.ret
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
es_wgpu_exec_cmd.ret:
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// es_exec_wgpu_nfn(rdi=vm, esi=nfn_id, rdx=this_val, rcx=args, r8d=argc, r9=out_val)
es_exec_wgpu_nfn:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #136
    mov x19, x0    // vm
    mov w23, w1    // nfn_id
    mov x21, x2    // this_val
    mov x22, x5    // out_val
    str x3, [x28, #72]    // args
    str x4, [x28, #80]    // argc

    cmp w23, #62    // cmp r14d, NFN_WGPU_REQ_DEV
    b.eq es_exec_wgpu_nfn.wg_req_dev
    cmp w23, #63    // cmp r14d, NFN_WGPU_SHADER
    b.eq es_exec_wgpu_nfn.wg_shader
    cmp w23, #64    // cmp r14d, NFN_WGPU_RPIPE
    b.eq es_exec_wgpu_nfn.wg_rpipe
    cmp w23, #65    // cmp r14d, NFN_WGPU_CPIPE
    b.eq es_exec_wgpu_nfn.wg_cpipe
    cmp w23, #66    // cmp r14d, NFN_WGPU_BUF
    b.eq es_exec_wgpu_nfn.wg_buf
    cmp w23, #67    // cmp r14d, NFN_WGPU_ENC
    b.eq es_exec_wgpu_nfn.wg_enc
    cmp w23, #68    // cmp r14d, NFN_WGPU_WRITE_BUF
    b.eq es_exec_wgpu_nfn.wg_write_buf
    cmp w23, #69    // cmp r14d, NFN_WGPU_SUBMIT
    b.eq es_exec_wgpu_nfn.wg_submit
    cmp w23, #70    // cmp r14d, NFN_WGPU_CTX_CFG
    b.eq es_exec_wgpu_nfn.wg_ctx_cfg
    cmp w23, #71    // cmp r14d, NFN_WGPU_CTX_TEX
    b.eq es_exec_wgpu_nfn.wg_ctx_tex
    cmp w23, #72    // cmp r14d, NFN_WGPU_TEX_VIEW
    b.eq es_exec_wgpu_nfn.wg_tex_view
    cmp w23, #73    // cmp r14d, NFN_WGPU_BEGIN_RP
    b.eq es_exec_wgpu_nfn.wg_begin_rp
    cmp w23, #74    // cmp r14d, NFN_WGPU_BEGIN_CP
    b.eq es_exec_wgpu_nfn.wg_begin_cp
    cmp w23, #75    // cmp r14d, NFN_WGPU_FINISH
    b.eq es_exec_wgpu_nfn.wg_finish
    cmp w23, #76    // cmp r14d, NFN_WGPU_PASS_PIPE
    b.eq es_exec_wgpu_nfn.wg_pass_pipe
    cmp w23, #77    // cmp r14d, NFN_WGPU_RP_DRAW
    b.eq es_exec_wgpu_nfn.wg_rp_draw
    cmp w23, #78    // cmp r14d, NFN_WGPU_CP_DISP
    b.eq es_exec_wgpu_nfn.wg_cp_disp
    b es_exec_wgpu_nfn.done    // NFN_WGPU_NOOP

es_exec_wgpu_nfn.wg_req_dev:
    mov w0, #1
    cbz x21, es_exec_wgpu_nfn.wrd_call
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.wrd_call
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.wrd_call
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edi, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr w0, [x16, #8]
es_exec_wgpu_nfn.wrd_call:
    call webgpu_request_device
// Create queue HOBJ
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov w24, w8    // queue_id
    mov x0, x19
    mov w1, w24
    adrp x2, s_writeBuffer
    add x2, x2, :lo12:s_writeBuffer
    mov w3, #11
    mov w4, #68    // mov r8d, NFN_WGPU_WRITE_BUF
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w24
    adrp x2, s_submit
    add x2, x2, :lo12:s_submit
    mov w3, #6
    mov w4, #69    // mov r8d, NFN_WGPU_SUBMIT
    call es_set_nfn_prop

// Create device HOBJ
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov w23, w8    // dev_id
// dev.queue = queue_id
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x24, [x28, #8]    // mov [rsp + VAL_DATA], r15
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_queue
    add x2, x2, :lo12:s_queue
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
// dev.avx2 = webgpu_has_avx2()
    call webgpu_has_avx2
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_avx2
    add x2, x2, :lo12:s_avx2
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
// Attach device methods
    mov x0, x19
    mov w1, w23
    adrp x2, s_createShaderMod
    add x2, x2, :lo12:s_createShaderMod
    mov w3, #18
    mov w4, #63    // mov r8d, NFN_WGPU_SHADER
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_createRenderPipe
    add x2, x2, :lo12:s_createRenderPipe
    mov w3, #20
    mov w4, #64    // mov r8d, NFN_WGPU_RPIPE
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_createCompPipe
    add x2, x2, :lo12:s_createCompPipe
    mov w3, #21
    mov w4, #65    // mov r8d, NFN_WGPU_CPIPE
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_createBuffer
    add x2, x2, :lo12:s_createBuffer
    mov w3, #12
    mov w4, #66    // mov r8d, NFN_WGPU_BUF
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_createCmdEnc
    add x2, x2, :lo12:s_createCmdEnc
    mov w3, #20
    mov w4, #67    // mov r8d, NFN_WGPU_ENC
    call es_set_nfn_prop
// Wrap device HOBJ in resolved Promise
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_shader:
    ldr x14, [x28, #80]
    cmp x14, #1
    b.lo es_exec_wgpu_nfn.done
    ldr x24, [x28, #72]
    ldr w14, [x24]    // cmp dword [r15 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w23, [x24, #8]    // mov r14d, [r15 + VAL_DATA]  ; desc_id
// code
    mov x0, x19
    mov w1, w23
    adrp x2, s_code_k
    add x2, x2, :lo12:s_code_k
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_wgpu_nfn.done
    mov x0, x19
    mov x1, x28
    add x2, x28, #88    // code_ptr
    add x3, x28, #96    // code_len
    call val_to_str
// optional label
    adrp x8, s_wgsl_def
    add x8, x8, :lo12:s_wgsl_def
    str x8, [x28, #104]
    mov x14, #4
    str x14, [x28, #112]
    mov x0, x19
    mov w1, w23
    adrp x2, s_label
    add x2, x2, :lo12:s_label
    mov w3, #5
    add x4, x28, #24
    call vm_hobj_get
    cbz w8, es_exec_wgpu_nfn.wsh_call
    mov x0, x19
    add x1, x28, #24
    add x2, x28, #104
    add x3, x28, #112
    call val_to_str
es_exec_wgpu_nfn.wsh_call:
    ldr x0, [x28, #88]
    ldr w1, [x28, #96]
    ldr x2, [x28, #104]
    ldr w3, [x28, #112]
    call webgpu_create_shader
    mov w24, w8    // shader_id
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    sxtw x2, w24
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rdx
    add x16, x16, #4288512
    str x2, [x16, #8]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_rpipe:
    mov w14, #1    // kind = 1 (render/fragment)
    str w14, [x28, #120]
    adrp x2, s_fragment_k
    add x2, x2, :lo12:s_fragment_k
    mov w3, #8
    b es_exec_wgpu_nfn.wg_mk_pipe
es_exec_wgpu_nfn.wg_cpipe:
    str wzr, [x28, #120]    // kind = 0 (compute)
    adrp x2, s_compute_k
    add x2, x2, :lo12:s_compute_k
    mov w3, #7
es_exec_wgpu_nfn.wg_mk_pipe:
    ldr x14, [x28, #80]
    cmp x14, #1
    b.lo es_exec_wgpu_nfn.done
    ldr x24, [x28, #72]
    ldr w14, [x24]    // cmp dword [r15 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    mov x0, x19
    ldr w1, [x24, #8]    // mov esi, [r15 + VAL_DATA]
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_wgpu_nfn.done
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    adrp x2, s_module_k
    add x2, x2, :lo12:s_module_k
    mov w3, #6
    add x4, x28, #24
    call vm_hobj_get
    cbz w8, es_exec_wgpu_nfn.done
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x28, #32]    // mov eax, [rsp + 24 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edi, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr w0, [x16, #8]
    ldr w1, [x28, #120]
    call webgpu_create_pipeline
    mov w24, w8    // pipe_id
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    sxtw x2, w24
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rdx
    add x16, x16, #4288512
    str x2, [x16, #8]
    ldr w2, [x28, #120]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rdx
    add x16, x16, #4288512
    str x2, [x16, #16]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_buf:
    ldr x14, [x28, #80]
    cmp x14, #1
    b.lo es_exec_wgpu_nfn.done
    ldr x24, [x28, #72]
    ldr w14, [x24]    // cmp dword [r15 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w23, [x24, #8]    // mov r14d, [r15 + VAL_DATA]
    mov x0, x19
    mov w1, w23
    adrp x2, s_size_k
    add x2, x2, :lo12:s_size_k
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_wgpu_nfn.done
    mov x0, x28
    call val_to_int
    str x8, [x28, #88]    // byte_size
    str xzr, [x28, #96]    // usage
    mov x0, x19
    mov w1, w23
    adrp x2, s_usage_k
    add x2, x2, :lo12:s_usage_k
    mov w3, #5
    add x4, x28, #24
    call vm_hobj_get
    cbz w8, es_exec_wgpu_nfn.wb_call
    add x0, x28, #24
    call val_to_int
    str x8, [x28, #96]
es_exec_wgpu_nfn.wb_call:
    ldr x0, [x28, #88]
    ldr w1, [x28, #96]
    call webgpu_create_buffer
    mov w24, w8    // buf_id
    cmp w24, #0
    b.mi es_exec_wgpu_nfn.wb_wrap
    ldr w8, [x28, #96]
    tst w8, #0x40    // GPUBufferUsage.UNIFORM
    b.eq es_exec_wgpu_nfn.wb_chk_s
    adrp x16, g_wgpu_ubuf_id
    str w24, [x16, :lo12:g_wgpu_ubuf_id]
es_exec_wgpu_nfn.wb_chk_s:
    tst w8, #0x80    // GPUBufferUsage.STORAGE
    b.eq es_exec_wgpu_nfn.wb_wrap
    adrp x16, g_wgpu_sbuf_id
    str w24, [x16, :lo12:g_wgpu_sbuf_id]
es_exec_wgpu_nfn.wb_wrap:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    sxtw x2, w24
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rdx
    add x16, x16, #4288512
    str x2, [x16, #8]
    ldr x2, [x28, #96]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2], rdx
    add x16, x16, #4288512
    str x2, [x16, #16]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_write_buf:
    ldr x14, [x28, #80]
    cmp x14, #3
    b.lo es_exec_wgpu_nfn.done
    ldr x24, [x28, #72]
    ldr w14, [x24]    // cmp dword [r15 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x24, #8]    // mov eax, [r15 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov r14d, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]  ; buf_id
    add x16, x16, #4288512
    ldr w23, [x16, #8]
    add x16, x19, x3    // mov eax, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]  ; usage
    add x16, x16, #4288512
    ldr w8, [x16, #16]
    tst w8, #0x40
    b.eq es_exec_wgpu_nfn.wwb_s
    adrp x16, g_wgpu_ubuf_id
    str w23, [x16, :lo12:g_wgpu_ubuf_id]
es_exec_wgpu_nfn.wwb_s:
    tst w8, #0x80
    b.eq es_exec_wgpu_nfn.wwb_off
    adrp x16, g_wgpu_sbuf_id
    str w23, [x16, :lo12:g_wgpu_sbuf_id]
es_exec_wgpu_nfn.wwb_off:
    add x0, x24, #24    // lea rdi, [r15 + VAL_SIZE]
    call val_to_int
    str x8, [x28, #88]    // offset
    add x4, x24, #48    // lea r8, [r15 + VAL_SIZE * 2]
    ldr w14, [x4]    // cmp dword [r8 + VAL_TYPE], JVT_BYTES
    cmp w14, #10
    b.eq es_exec_wgpu_nfn.wwb_bytes
    ldr w14, [x4]    // cmp dword [r8 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x4, #8]    // mov eax, [r8 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // test dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ARRAYBUF
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x8000
    b.eq es_exec_wgpu_nfn.done
    add x16, x19, x3    // mov rdx, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x2, [x16, #8]
    add x16, x19, x3    // mov rcx, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr x3, [x16, #16]
    b es_exec_wgpu_nfn.wwb_go
es_exec_wgpu_nfn.wwb_bytes:
    ldr x2, [x4, #8]    // mov rdx, [r8 + VAL_DATA]
    ldr x3, [x4, #16]    // mov rcx, [r8 + VAL_LEN]
es_exec_wgpu_nfn.wwb_go:
    mov w0, w23
    ldr x1, [x28, #88]
    call webgpu_write_buffer
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_submit:
    ldr x14, [x28, #80]
    cmp x14, #1
    b.lo es_exec_wgpu_nfn.done
    ldr x24, [x28, #72]
    ldr w14, [x24]    // cmp dword [r15 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.eq es_exec_wgpu_nfn.wsub_arr
    ldr w14, [x24]    // cmp dword [r15 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    mov x0, x19
    ldr w1, [x24, #8]    // mov esi, [r15 + VAL_DATA]
    call es_wgpu_exec_cmd
    b es_exec_wgpu_nfn.done
es_exec_wgpu_nfn.wsub_arr:
    ldr w23, [x24, #8]    // mov r14d, [r15 + VAL_DATA]
    cmp w23, #16384    // cmp r14d, VM_MAX_ARRS
    b.hs es_exec_wgpu_nfn.done
    lsl x23, x23, #5
    add x16, x19, x23    // mov eax, [rbx + VM_ARRS_OFF + r14 + HARR_LEN]
    add x16, x16, #3686400
    ldr w8, [x16, #3328]
    str w8, [x28, #88]
    ldr w23, [x24, #8]    // mov r14d, [r15 + VAL_DATA]  ; arr_id
    mov w24, #0
es_exec_wgpu_nfn.wsub_l:
    ldr w15, [x28, #88]
    cmp w24, w15
    b.hs es_exec_wgpu_nfn.done
    mov x0, x19
    mov w1, w23
    mov w2, w24
    mov x3, x28
    call vm_harr_get
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.wsub_n
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    call es_wgpu_exec_cmd
es_exec_wgpu_nfn.wsub_n:
    add w24, w24, #1
    b es_exec_wgpu_nfn.wsub_l

es_exec_wgpu_nfn.wg_ctx_cfg:
    cbz x21, es_exec_wgpu_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov eax, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr w8, [x16, #8]
    adrp x16, g_wgpu_canvas_id
    str w8, [x16, :lo12:g_wgpu_canvas_id]
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_ctx_tex:
    adrp x16, g_wgpu_canvas_id
    ldr w24, [x16, :lo12:g_wgpu_canvas_id]
    cbz x21, es_exec_wgpu_nfn.wct_mk
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.wct_mk
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.wct_mk
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov r15d, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr w24, [x16, #8]
es_exec_wgpu_nfn.wct_mk:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov w23, w8
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    sxtw x2, w24
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rdx
    add x16, x16, #4288512
    str x2, [x16, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, s_createView
    add x2, x2, :lo12:s_createView
    mov w3, #10
    mov w4, #72    // mov r8d, NFN_WGPU_TEX_VIEW
    call es_set_nfn_prop
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_tex_view:
    adrp x16, g_wgpu_canvas_id
    ldr w24, [x16, :lo12:g_wgpu_canvas_id]
    cbz x21, es_exec_wgpu_nfn.wtv_mk
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.wtv_mk
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.wtv_mk
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov r15d, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr w24, [x16, #8]
es_exec_wgpu_nfn.wtv_mk:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov w23, w8
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    sxtw x2, w24
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], rdx
    add x16, x16, #4288512
    str x2, [x16, #8]
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    str x2, [x28, #8]    // mov [rsp + VAL_DATA], rdx
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_dunder_canvasId
    add x2, x2, :lo12:s_dunder_canvasId
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_enc:
    adrp x16, g_wgpu_cmd_next
    ldr w24, [x16, :lo12:g_wgpu_cmd_next]
    and w24, w24, #0xf
    adrp x16, g_wgpu_cmd_next
    ldr w14, [x16, :lo12:g_wgpu_cmd_next]
    add w14, w14, #1
    str w14, [x16, :lo12:g_wgpu_cmd_next]
    mov w8, w24
    lsl x8, x8, #5
    adrp x4, g_wgpu_cmds
    add x4, x4, :lo12:g_wgpu_cmds
    add x4, x4, x8
    str wzr, [x4]    // mov dword [r8 + WGCMD_KIND], 0
    mov w14, #-1    // mov dword [r8 + WGCMD_PIPE], -1
    str w14, [x4, #4]
    adrp x16, g_wgpu_canvas_id
    ldr w8, [x16, :lo12:g_wgpu_canvas_id]
    str w8, [x4, #8]    // mov [r8 + WGCMD_CANVAS], eax
    mov w14, #1    // mov dword [r8 + WGCMD_WX], 1
    str w14, [x4, #12]
    mov w14, #1    // mov dword [r8 + WGCMD_WY], 1
    str w14, [x4, #16]
    mov w14, #1    // mov dword [r8 + WGCMD_WZ], 1
    str w14, [x4, #20]
    str wzr, [x4, #24]    // mov dword [r8 + WGCMD_DRAWN], 0
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov w23, w8
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, s_beginRenderPass
    add x2, x2, :lo12:s_beginRenderPass
    mov w3, #15
    mov w4, #73    // mov r8d, NFN_WGPU_BEGIN_RP
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_beginCompPass
    add x2, x2, :lo12:s_beginCompPass
    mov w3, #16
    mov w4, #74    // mov r8d, NFN_WGPU_BEGIN_CP
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_finish
    add x2, x2, :lo12:s_finish
    mov w3, #6
    mov w4, #75    // mov r8d, NFN_WGPU_FINISH
    call es_set_nfn_prop
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_begin_rp:
    cbz x21, es_exec_wgpu_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov r15, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]  ; slot (0..15)
    add x16, x16, #4288512
    ldr x24, [x16, #8]
    cmp x24, #16
    b.hs es_exec_wgpu_nfn.done
    mov x8, x24
    lsl x8, x8, #5
    adrp x4, g_wgpu_cmds
    add x4, x4, :lo12:g_wgpu_cmds
    add x4, x4, x8
    mov w14, #1    // mov dword [r8 + WGCMD_KIND], 1
    str w14, [x4]
    str wzr, [x4, #24]    // mov dword [r8 + WGCMD_DRAWN], 0
    adrp x16, g_wgpu_canvas_id
    ldr w8, [x16, :lo12:g_wgpu_canvas_id]
    str w8, [x4, #8]    // mov [r8 + WGCMD_CANVAS], eax
// Optional desc.colorAttachments[0].view.__canvasId
    ldr x14, [x28, #80]
    cmp x14, #1
    b.lo es_exec_wgpu_nfn.wbr_mk
    ldr x5, [x28, #72]
    ldr w14, [x5]    // cmp dword [r9 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.wbr_mk
    mov x0, x19
    ldr w1, [x5, #8]    // mov esi, [r9 + VAL_DATA]
    adrp x2, s_colorAttach
    add x2, x2, :lo12:s_colorAttach
    mov w3, #16
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_wgpu_nfn.wbr_mk
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_wgpu_nfn.wbr_mk
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    mov w2, #0
    add x3, x28, #24
    call vm_harr_get
    ldr w14, [x28, #24]    // cmp dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.wbr_mk
    mov x0, x19
    ldr w1, [x28, #32]    // mov esi, [rsp + 24 + VAL_DATA]
    adrp x2, s_view_k
    add x2, x2, :lo12:s_view_k
    mov w3, #4
    add x4, x28, #48
    call vm_hobj_get
    cbz w8, es_exec_wgpu_nfn.wbr_mk
    ldr w14, [x28, #48]    // cmp dword [rsp + 48 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.wbr_mk
    ldr w8, [x28, #56]    // mov eax, [rsp + 48 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.wbr_mk
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov eax, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr w8, [x16, #8]
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.wbr_mk
    mov x3, x24
    lsl x3, x3, #5
    adrp x4, g_wgpu_cmds
    add x4, x4, :lo12:g_wgpu_cmds
    add x16, x4, x3    // mov [r8 + rcx + WGCMD_CANVAS], eax
    str w8, [x16, #8]
es_exec_wgpu_nfn.wbr_mk:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov w23, w8
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, s_setPipeline
    add x2, x2, :lo12:s_setPipeline
    mov w3, #11
    mov w4, #76    // mov r8d, NFN_WGPU_PASS_PIPE
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_draw
    add x2, x2, :lo12:s_draw
    mov w3, #4
    mov w4, #77    // mov r8d, NFN_WGPU_RP_DRAW
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_end_k
    add x2, x2, :lo12:s_end_k
    mov w3, #3
    mov w4, #79    // mov r8d, NFN_WGPU_NOOP
    call es_set_nfn_prop
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_begin_cp:
    cbz x21, es_exec_wgpu_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov r15, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x24, [x16, #8]
    cmp x24, #16
    b.hs es_exec_wgpu_nfn.done
    mov x8, x24
    lsl x8, x8, #5
    adrp x4, g_wgpu_cmds
    add x4, x4, :lo12:g_wgpu_cmds
    add x4, x4, x8
    mov w14, #2    // mov dword [r8 + WGCMD_KIND], 2
    str w14, [x4]
    str wzr, [x4, #24]    // mov dword [r8 + WGCMD_DRAWN], 0
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_wgpu_nfn.done
    mov w23, w8
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, s_setPipeline
    add x2, x2, :lo12:s_setPipeline
    mov w3, #11
    mov w4, #76    // mov r8d, NFN_WGPU_PASS_PIPE
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_dispatchWg
    add x2, x2, :lo12:s_dispatchWg
    mov w3, #18
    mov w4, #78    // mov r8d, NFN_WGPU_CP_DISP
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w23
    adrp x2, s_end_k
    add x2, x2, :lo12:s_end_k
    mov w3, #3
    mov w4, #79    // mov r8d, NFN_WGPU_NOOP
    call es_set_nfn_prop
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_finish:
    cbz x21, es_exec_wgpu_nfn.done
    mov x0, x22
    mov x1, x21
    call val_copy
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_pass_pipe:
    cbz x21, es_exec_wgpu_nfn.done
    ldr x14, [x28, #80]
    cmp x14, #1
    b.lo es_exec_wgpu_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov r15, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x24, [x16, #8]
    cmp x24, #16
    b.hs es_exec_wgpu_nfn.done
    ldr x5, [x28, #72]
    ldr w14, [x5]    // cmp dword [r9 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x5, #8]    // mov eax, [r9 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov edx, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr w2, [x16, #8]
    lsl x24, x24, #5
    adrp x4, g_wgpu_cmds
    add x4, x4, :lo12:g_wgpu_cmds
    add x16, x4, x24    // mov [r8 + r15 + WGCMD_PIPE], edx
    str w2, [x16, #4]
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_rp_draw:
    cbz x21, es_exec_wgpu_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov r15, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x24, [x16, #8]
    cmp x24, #16
    b.hs es_exec_wgpu_nfn.done
    lsl x24, x24, #5
    adrp x4, g_wgpu_cmds
    add x4, x4, :lo12:g_wgpu_cmds
    mov w14, #1    // mov dword [r8 + r15 + WGCMD_DRAWN], 1
    add x16, x4, x24
    str w14, [x16, #24]
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.wg_cp_disp:
    cbz x21, es_exec_wgpu_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_wgpu_nfn.done
    ldr w8, [x21, #8]    // mov eax, [r12 + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_wgpu_nfn.done
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // mov r15, [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x24, [x16, #8]
    cmp x24, #16
    b.hs es_exec_wgpu_nfn.done
    lsl x24, x24, #5
    adrp x23, g_wgpu_cmds
    add x23, x23, :lo12:g_wgpu_cmds
    add x23, x23, x24
    mov w14, #1    // mov dword [r14 + WGCMD_WX], 1
    str w14, [x23, #12]
    mov w14, #1    // mov dword [r14 + WGCMD_WY], 1
    str w14, [x23, #16]
    mov w14, #1    // mov dword [r14 + WGCMD_WZ], 1
    str w14, [x23, #20]
    mov w14, #1    // mov dword [r14 + WGCMD_DRAWN], 1
    str w14, [x23, #24]
    ldr x24, [x28, #72]
    ldr x14, [x28, #80]
    cmp x14, #1
    b.lo es_exec_wgpu_nfn.done
    mov x0, x24
    call val_to_int
    str w8, [x23, #12]    // mov [r14 + WGCMD_WX], eax
    ldr x14, [x28, #80]
    cmp x14, #2
    b.lo es_exec_wgpu_nfn.done
    add x0, x24, #24    // lea rdi, [r15 + VAL_SIZE]
    call val_to_int
    str w8, [x23, #16]    // mov [r14 + WGCMD_WY], eax
    ldr x14, [x28, #80]
    cmp x14, #3
    b.lo es_exec_wgpu_nfn.done
    add x0, x24, #48    // lea rdi, [r15 + VAL_SIZE * 2]
    call val_to_int
    str w8, [x23, #20]    // mov [r14 + WGCMD_WZ], eax
    b es_exec_wgpu_nfn.done

es_exec_wgpu_nfn.done:
    add x28, x28, #136
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_throw_err(rdi=vm, esi=ctor_obj_id, rdx=msg_ptr, rcx=msg_len)
// Throws a real Error/TypeError/SyntaxError/ReferenceError/RangeError object!
// ============================================================================
es_throw_err:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov x23, x3

    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, es_throw_err.et_done
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_throw_err.et_done
    mov w24, w8
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_ERROR
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x100000
    str w14, [x16, #4]

// Pick error name string from ctor_obj_id
    adrp x4, s_Error
    add x4, x4, :lo12:s_Error
    mov w5, #5
    cmp w21, #43    // cmp r12d, OBJ_TYPEERROR_CTOR
    b.ne es_throw_err.et_c2
    adrp x4, s_TypeError
    add x4, x4, :lo12:s_TypeError
    mov w5, #9
    b es_throw_err.et_sn
es_throw_err.et_c2:
    cmp w21, #44    // cmp r12d, OBJ_RANGEERROR_CTOR
    b.ne es_throw_err.et_c3
    adrp x4, s_RangeError
    add x4, x4, :lo12:s_RangeError
    mov w5, #10
    b es_throw_err.et_sn
es_throw_err.et_c3:
    cmp w21, #45    // cmp r12d, OBJ_SYNTAXERR_CTOR
    b.ne es_throw_err.et_c4
    adrp x4, s_SyntaxError
    add x4, x4, :lo12:s_SyntaxError
    mov w5, #11
    b es_throw_err.et_sn
es_throw_err.et_c4:
    cmp w21, #46    // cmp r12d, OBJ_REFERROR_CTOR
    b.ne es_throw_err.et_sn
    adrp x4, s_ReferenceError
    add x4, x4, :lo12:s_ReferenceError
    mov w5, #14
es_throw_err.et_sn:
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x4, [x28, #8]    // mov [rsp + VAL_DATA], r8
    str x5, [x28, #16]    // mov [rsp + VAL_LEN], r9
    mov x0, x19
    mov w1, w24
    adrp x2, s_name
    add x2, x2, :lo12:s_name
    mov w3, #4
    mov x4, x28
    call vm_hobj_set

// .message
    mov x0, x19
    mov x1, x22
    mov x2, x23
    call vm_arena_strdup
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str x23, [x28, #16]    // mov [rsp + VAL_LEN], r14
    mov x0, x19
    mov w1, w24
    adrp x2, s_message
    add x2, x2, :lo12:s_message
    mov w3, #7
    mov x4, x28
    call vm_hobj_set

// .constructor = JVT_OBJ(ctor_obj_id)
    mov w14, #6    // mov dword [rsp + VAL_TYPE], JVT_OBJ
    str w14, [x28]
    str x21, [x28, #8]    // mov [rsp + VAL_DATA], r12
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w24
    adrp x2, s_constructor
    add x2, x2, :lo12:s_constructor
    mov w3, #11
    mov x4, x28
    call vm_hobj_set

// __proto__ = Error.prototype
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr w8, [x19, #396]    // mov eax, [rbx + VM_PROTO_ERR]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w24
    adrp x2, s_dunder_proto
    add x2, x2, :lo12:s_dunder_proto
    mov w3, #9
    mov x4, x28
    call vm_hobj_set

// Set VM_THROW_VAL and VM_ERROR = 2
    mov w14, #8    // mov dword [rbx + VM_THROW_VAL + VAL_TYPE], JVT_HOBJ
    str w14, [x19, #288]
    str x24, [x19, #296]    // mov [rbx + VM_THROW_VAL + VAL_DATA], r15
    str xzr, [x19, #304]    // mov qword [rbx + VM_THROW_VAL + VAL_LEN], 0
    mov x8, x23
    cmp x8, #63
    b.ls es_throw_err.et_ml
    mov w8, #63
es_throw_err.et_ml:
    str w8, [x19, #232]    // mov [rbx + VM_ERR_LEN], eax
    add x0, x19, #168    // lea rdi, [rbx + VM_ERR_MSG]
    mov x1, x22
    mov x2, x8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    add x16, x19, x8    // mov byte [rbx + VM_ERR_MSG + rax], 0
    strb wzr, [x16, #168]
    mov w14, #2    // mov dword [rbx + VM_ERROR], 2
    str w14, [x19, #36]
es_throw_err.et_done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal helper: es_sync_loc(rdi=vm)
// Lazily syncs g_loc_href from DOC_BASE_URL_PTR (which main.asm sets after js_vm_init).
// ============================================================================
es_sync_loc:
    adrp x16, g_loc_synced
    ldr w14, [x16, :lo12:g_loc_synced]
    cbnz w14, es_sync_loc.esl_done
    ldr x8, [x0]    // mov rax, [rdi + VM_DOC]
    cbz x8, es_sync_loc.esl_done
    ldr x0, [x8, #112]    // mov rdi, [rax + DOC_BASE_URL_PTR]
    cbz x0, es_sync_loc.esl_done
    adrp x1, s_empty
    add x1, x1, :lo12:s_empty
    mov w2, #0
    adrp x3, g_loc_href
    add x3, x3, :lo12:g_loc_href
    mov w4, #1020
    call url_resolve
    cmp x8, #0
    b.le es_sync_loc.esl_done
    adrp x16, g_loc_href_len
    str w8, [x16, :lo12:g_loc_href_len]
    adrp x3, g_loc_href
    add x3, x3, :lo12:g_loc_href
    strb wzr, [x3, x8]
    mov w14, #1
    adrp x16, g_loc_synced
    str w14, [x16, :lo12:g_loc_synced]
es_sync_loc.esl_done:
    return

// ============================================================================
// Internal helper: es_resolve_href(rdi=rel_ptr, rsi=rel_len, rdx=out_buf, ecx=out_cap, r8=vm) -> rax=len
// Parses g_loc_href into a stack Url struct and resolves rel against it.
// ============================================================================
es_resolve_href:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #1104    // sub rsp, URL_SIZE + 16
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, w3
    mov x0, x4
    call es_sync_loc
    adrp x0, g_loc_href
    add x0, x0, :lo12:g_loc_href
    adrp x16, g_loc_href_len
    ldr w1, [x16, :lo12:g_loc_href_len]
    mov x2, x28
    call url_parse
    cmp x8, #0
    b.mi es_resolve_href.erh_fail
    mov x0, x28
    mov x1, x19
    mov x2, x21
    mov x3, x22
    mov w4, w23
    call url_resolve
    b es_resolve_href.erh_ret
es_resolve_href.erh_fail:
    mov w8, #0
es_resolve_href.erh_ret:
    add x28, x28, #1104    // add rsp, URL_SIZE + 16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// es_exec_arr_ext(rdi=vm, rsi=pf, rdx=out_val) -> eax = 1 handled, 0 miss
// Full ES2022 Array.prototype.*: shift, unshift, splice, concat, indexOf,
// lastIndexOf, includes, find, findIndex, some, every, reduce, reduceRight,
// sort, reverse, flat, fill, at, toString
// ============================================================================
es_exec_arr_ext:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #128    // [rsp..71]=cb_args[3], [rsp+72..95]=cb_ret, [rsp+96..]=locals
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]

    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs es_exec_arr_ext.miss
    str w8, [x28, #96]    // arr_id

// shift()
    mov x0, x23
    mov x1, x24
    adrp x2, s_shift
    add x2, x2, :lo12:s_shift
    mov w3, #5
    call str_eq
    cbz w8, es_exec_arr_ext.a_unshift
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x4, x19, x8    // lea r8, [rbx + VM_ARRS_OFF + rax]
    add x4, x4, #3686400
    add x4, x4, #3328
    ldr w3, [x4]    // mov ecx, [r8 + HARR_LEN]
    cbz w3, es_exec_arr_ext.handled
    ldr x5, [x4, #8]    // mov r9, [r8 + HARR_DATA]
    mov x0, x22
    mov x1, x5
    call val_copy
    sub w3, w3, #1
    str w3, [x4]    // mov [r8 + HARR_LEN], ecx
    mov w2, #0
es_exec_arr_ext.sh_l:
    cmp w2, w3
    b.hs es_exec_arr_ext.handled
    mov x13, #24    // imul r10, rdx, VAL_SIZE
    mul x9, x2, x13
    add x0, x5, x9
    add x1, x5, x9    // lea rsi, [r9 + r10 + VAL_SIZE]
    add x1, x1, #24
    call val_copy
    add w2, w2, #1
    b es_exec_arr_ext.sh_l

es_exec_arr_ext.a_unshift:
    mov x0, x23
    mov x1, x24
    adrp x2, s_unshift
    add x2, x2, :lo12:s_unshift
    mov w3, #7
    call str_eq
    cbz w8, es_exec_arr_ext.a_splice
    ldr x23, [x21, #448]    // mov r14, [r12 + PF_ARGC]  ; k
    cbz x23, es_exec_arr_ext.aun_ret
// Push k dummy elements to grow array, shift right by k, write args at 0..k-1
    mov x0, x28
    call val_set_null
    mov w24, #0
es_exec_arr_ext.aun_g:
    cmp x24, x23
    b.hs es_exec_arr_ext.aun_sh
    mov x0, x19
    ldr w1, [x28, #96]
    mov x2, x28
    call vm_harr_push
    add x24, x24, #1
    b es_exec_arr_ext.aun_g
es_exec_arr_ext.aun_sh:
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov ecx, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w3, [x16, #3328]
    add x16, x19, x8    // mov r9, [rbx + VM_ARRS_OFF + rax + HARR_DATA]
    add x16, x16, #3686400
    ldr x5, [x16, #3336]
es_exec_arr_ext.aun_sl:
    cmp x3, x23
    b.ls es_exec_arr_ext.aun_w
    sub x3, x3, #1
    mov x8, x3
    sub x8, x8, x23
    mov x13, #24    // imul r10, rcx, VAL_SIZE
    mul x9, x3, x13
    mov x13, #24    // imul r11, rax, VAL_SIZE
    mul x10, x8, x13
    add x0, x5, x9
    add x1, x5, x10
    call val_copy
    b es_exec_arr_ext.aun_sl
es_exec_arr_ext.aun_w:
    mov w3, #0
es_exec_arr_ext.aun_wl:
    cmp x3, x23
    b.hs es_exec_arr_ext.aun_ret
    mov x13, #24    // imul r10, rcx, VAL_SIZE
    mul x9, x3, x13
    add x0, x5, x9
    add x1, x21, x9    // lea rsi, [r12 + PF_ARGS + r10]
    call val_copy
    add x3, x3, #1
    b es_exec_arr_ext.aun_wl
es_exec_arr_ext.aun_ret:
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w8, [x16, #3328]
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_arr_ext.handled

es_exec_arr_ext.a_splice:
    mov x0, x23
    mov x1, x24
    adrp x2, s_splice
    add x2, x2, :lo12:s_splice
    mov w3, #6
    call str_eq
    cbz w8, es_exec_arr_ext.a_concat
// splice(start, deleteCount, ...items) -> returns removed array
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #100]    // removed arr_id
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_arr_ext.handled
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]  ; old_len
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp x8, #0
    b.pl es_exec_arr_ext.sp_spos
    adds x8, x8, x23
    b.pl es_exec_arr_ext.sp_spos
    mov w8, #0
es_exec_arr_ext.sp_spos:
    cmp x8, x23
    csel x8, x23, x8, hi
    str x8, [x28, #104]    // start
    mov x24, x23
    sub x24, x24, x8    // default del = old_len - start
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_arr_ext.sp_have_d
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    cmp x8, #0
    b.pl es_exec_arr_ext.sp_dpos
    mov w8, #0
es_exec_arr_ext.sp_dpos:
    cmp x8, x24
    csel x24, x8, x24, lo
es_exec_arr_ext.sp_have_d:
    str x24, [x28, #112]    // del_count
// Collect removed elements [start .. start+del)
    mov w3, #0
es_exec_arr_ext.sp_rm:
    cmp x3, x24
    b.hs es_exec_arr_ext.sp_rebuild
    str x3, [x28, #-8]!
    ldr w2, [x28, #112]
    add w2, w2, w3
    mov x0, x19
    ldr w1, [x28, #104]
    add x3, x28, #8
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #108]
    add x2, x28, #8
    call vm_harr_push
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_exec_arr_ext.sp_rm
es_exec_arr_ext.sp_rebuild:
// Build temp array: [0..start) + inserted items + [start+del..old_len)
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #120]    // tmp_arr
    mov w3, #0
es_exec_arr_ext.sp_pre:
    ldr x15, [x28, #104]
    cmp x3, x15
    b.hs es_exec_arr_ext.sp_ins
    str x3, [x28, #-8]!
    mov x0, x19
    ldr w1, [x28, #104]
    mov w2, w3
    add x3, x28, #8
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #128]
    add x2, x28, #8
    call vm_harr_push
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_exec_arr_ext.sp_pre
es_exec_arr_ext.sp_ins:
    mov w3, #2
es_exec_arr_ext.sp_il:
    ldr x15, [x21, #448]    // cmp rcx, [r12 + PF_ARGC]
    cmp x3, x15
    b.hs es_exec_arr_ext.sp_post
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    mov x0, x19
    ldr w1, [x28, #128]
    add x2, x21, x8    // lea rdx, [r12 + PF_ARGS + rax]
    call vm_harr_push
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_exec_arr_ext.sp_il
es_exec_arr_ext.sp_post:
    ldr x3, [x28, #104]
    ldr x15, [x28, #112]
    add x3, x3, x15
es_exec_arr_ext.sp_pl:
    cmp w3, w23
    b.hs es_exec_arr_ext.sp_swap
    str x3, [x28, #-8]!
    mov x0, x19
    ldr w1, [x28, #104]
    mov w2, w3
    add x3, x28, #8
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #128]
    add x2, x28, #8
    call vm_harr_push
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_exec_arr_ext.sp_pl
es_exec_arr_ext.sp_swap:
// Swap descriptor fields from tmp_arr into original arr_id!
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    ldr w3, [x28, #120]
    lsl x3, x3, #5
    add x16, x19, x3    // mov edx, [rbx + VM_ARRS_OFF + rcx + HARR_LEN]
    add x16, x16, #3686400
    ldr w2, [x16, #3328]
    add x16, x19, x8    // mov [rbx + VM_ARRS_OFF + rax + HARR_LEN], edx
    add x16, x16, #3686400
    str w2, [x16, #3328]
    add x16, x19, x3    // mov edx, [rbx + VM_ARRS_OFF + rcx + HARR_CAP]
    add x16, x16, #3686400
    ldr w2, [x16, #3332]
    add x16, x19, x8    // mov [rbx + VM_ARRS_OFF + rax + HARR_CAP], edx
    add x16, x16, #3686400
    str w2, [x16, #3332]
    add x16, x19, x3    // mov rdx, [rbx + VM_ARRS_OFF + rcx + HARR_DATA]
    add x16, x16, #3686400
    ldr x2, [x16, #3336]
    add x16, x19, x8    // mov [rbx + VM_ARRS_OFF + rax + HARR_DATA], rdx
    add x16, x16, #3686400
    str x2, [x16, #3336]
    b es_exec_arr_ext.handled

es_exec_arr_ext.a_concat:
    mov x0, x23
    mov x1, x24
    adrp x2, s_concat
    add x2, x2, :lo12:s_concat
    mov w3, #6
    call str_eq
    cbz w8, es_exec_arr_ext.a_indexof
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #100]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
// Push elements of self
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    mov w3, #0
es_exec_arr_ext.ac_s:
    cmp w3, w23
    b.hs es_exec_arr_ext.ac_args
    str x3, [x28, #-8]!
    mov x0, x19
    ldr w1, [x28, #104]
    mov w2, w3
    add x3, x28, #8
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #108]
    add x2, x28, #8
    call vm_harr_push
    ldr x3, [x28], #8
    add w3, w3, #1
    b es_exec_arr_ext.ac_s
es_exec_arr_ext.ac_args:
    mov w23, #0
es_exec_arr_ext.ac_al:
    ldr x15, [x21, #448]    // cmp r14, [r12 + PF_ARGC]
    cmp x23, x15
    b.hs es_exec_arr_ext.handled
    mov x13, #24    // imul rax, r14, VAL_SIZE
    mul x8, x23, x13
    ldr w14, [x21, x8]    // cmp dword [r12 + PF_ARGS + rax + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_arr_ext.ac_one
    add x16, x21, x8    // mov r15d, [r12 + PF_ARGS + rax + VAL_DATA]
    ldr w24, [x16, #8]
    lsl x24, x24, #5
    add x16, x19, x24    // mov r8d, [rbx + VM_ARRS_OFF + r15 + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    lsr x24, x24, #5
    mov w3, #0
es_exec_arr_ext.ac_sub:
    cmp w3, w4
    b.hs es_exec_arr_ext.ac_an
    stp x4, x3, [x28, #-16]!
    mov x0, x19
    mov w1, w24
    mov w2, w3
    add x3, x28, #16
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #116]
    add x2, x28, #16
    call vm_harr_push
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b es_exec_arr_ext.ac_sub
es_exec_arr_ext.ac_one:
    mov x0, x19
    ldr w1, [x28, #100]
    add x2, x21, x8    // lea rdx, [r12 + PF_ARGS + rax]
    call vm_harr_push
es_exec_arr_ext.ac_an:
    add x23, x23, #1
    b es_exec_arr_ext.ac_al

es_exec_arr_ext.a_indexof:
    mov x0, x23
    mov x1, x24
    adrp x2, s_indexOf
    add x2, x2, :lo12:s_indexOf
    mov w3, #7
    call str_eq
    cbnz w8, es_exec_arr_ext.do_idxof
    mov x0, x23
    mov x1, x24
    adrp x2, s_includes
    add x2, x2, :lo12:s_includes
    mov w3, #8
    call str_eq
    cbnz w8, es_exec_arr_ext.do_incl
    mov x0, x23
    mov x1, x24
    adrp x2, s_lastIndexOf
    add x2, x2, :lo12:s_lastIndexOf
    mov w3, #11
    call str_eq
    cbz w8, es_exec_arr_ext.a_find
// lastIndexOf
    mov x8, #-1
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_arr_ext.ai_ret_i
    ldr w3, [x28, #96]
    lsl x3, x3, #5
    add x16, x19, x3    // mov r14d, [rbx + VM_ARRS_OFF + rcx + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
es_exec_arr_ext.ali_l:
    cbz w23, es_exec_arr_ext.ai_neg
    sub w23, w23, #1
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, w23
    mov x3, x28
    call vm_harr_get
    mov x0, x28
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call vm_val_strict_eq
    cbz w8, es_exec_arr_ext.ali_l
    mov w8, w23
    b es_exec_arr_ext.ai_ret_i
es_exec_arr_ext.do_idxof:
    mov w24, #0    // mode 0 = indexOf
    b es_exec_arr_ext.aio_go
es_exec_arr_ext.do_incl:
    mov w24, #1    // mode 1 = includes
es_exec_arr_ext.aio_go:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_arr_ext.aio_nf
    mov w23, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_arr_ext.aio_l
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    cmp x8, #0
    b.mi es_exec_arr_ext.aio_l
    mov w23, w8
es_exec_arr_ext.aio_l:
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // cmp r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w15, [x16, #3328]
    cmp w23, w15
    b.hs es_exec_arr_ext.aio_nf
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, w23
    mov x3, x28
    call vm_harr_get
    mov x0, x28
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call vm_val_strict_eq
    cbnz w8, es_exec_arr_ext.aio_f
    add w23, w23, #1
    b es_exec_arr_ext.aio_l
es_exec_arr_ext.aio_f:
    cbnz w24, es_exec_arr_ext.aio_true
    mov w8, w23
    b es_exec_arr_ext.ai_ret_i
es_exec_arr_ext.aio_true:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    mov x14, #1    // mov qword [r13 + VAL_DATA], 1
    str x14, [x22, #8]
    b es_exec_arr_ext.handled
es_exec_arr_ext.aio_nf:
    cbz w24, es_exec_arr_ext.ai_neg
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str xzr, [x22, #8]    // mov qword [r13 + VAL_DATA], 0
    b es_exec_arr_ext.handled
es_exec_arr_ext.ai_neg:
    mov x8, #-1
es_exec_arr_ext.ai_ret_i:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_arr_ext.handled

es_exec_arr_ext.a_find:
// find (0), findIndex (1), some (2), every (3)
    mov w8, #0
    mov x0, x23
    mov x1, x24
    adrp x2, s_find
    add x2, x2, :lo12:s_find
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_arr_ext.af_m0
    mov x0, x23
    mov x1, x24
    adrp x2, s_findIndex
    add x2, x2, :lo12:s_findIndex
    mov w3, #9
    call str_eq
    cbnz w8, es_exec_arr_ext.af_m1
    mov x0, x23
    mov x1, x24
    adrp x2, s_some
    add x2, x2, :lo12:s_some
    mov w3, #4
    call str_eq
    cbnz w8, es_exec_arr_ext.af_m2
    mov x0, x23
    mov x1, x24
    adrp x2, s_every
    add x2, x2, :lo12:s_every
    mov w3, #5
    call str_eq
    cbz w8, es_exec_arr_ext.a_reduce
    mov w14, #3
    str w14, [x28, #100]
    b es_exec_arr_ext.af_run
es_exec_arr_ext.af_m0:
    str wzr, [x28, #100]
    b es_exec_arr_ext.af_run
es_exec_arr_ext.af_m1:
    mov w14, #1
    str w14, [x28, #100]
    b es_exec_arr_ext.af_run
es_exec_arr_ext.af_m2:
    mov w14, #2
    str w14, [x28, #100]
es_exec_arr_ext.af_run:
// Set default return value
    ldr w8, [x28, #100]
    cmp w8, #1
    b.ne es_exec_arr_ext.af_d2
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    mov x14, #-1    // mov qword [r13 + VAL_DATA], -1
    str x14, [x22, #8]
    b es_exec_arr_ext.af_chk
es_exec_arr_ext.af_d2:
    cmp w8, #2
    b.lo es_exec_arr_ext.af_chk
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    mov w3, #0
    cmp w8, #3
    cset w12, eq    // every defaults to true, some to false
    bfi x3, x12, #0, #8
    str x3, [x22, #8]    // mov [r13 + VAL_DATA], rcx
es_exec_arr_ext.af_chk:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_arr_ext.handled
    mov w24, #0
es_exec_arr_ext.af_l:
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // cmp r15d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w15, [x16, #3328]
    cmp w24, w15
    b.hs es_exec_arr_ext.handled
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, w24
    mov x3, x28
    call vm_harr_get
    mov w14, #1    // mov dword [rsp + VAL_SIZE + VAL_TYPE], JVT_INT
    str w14, [x28, #24]
    str x24, [x28, #32]    // mov [rsp + VAL_SIZE + VAL_DATA], r15
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov w2, #0
    mov x3, x28
    mov w4, #2
    add x5, x28, #72
    call js_call_val
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, es_exec_arr_ext.handled
    add x0, x28, #72
    call val_is_truthy
    ldr w3, [x28, #100]
    cmp w3, #3
    b.eq es_exec_arr_ext.af_ev
    cbz w8, es_exec_arr_ext.af_n
    cbz w3, es_exec_arr_ext.af_hit_v
    cmp w3, #1
    b.eq es_exec_arr_ext.af_hit_i
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    mov x14, #1    // mov qword [r13 + VAL_DATA], 1
    str x14, [x22, #8]
    b es_exec_arr_ext.handled
es_exec_arr_ext.af_hit_v:
    mov x0, x22
    mov x1, x28
    call val_copy
    b es_exec_arr_ext.handled
es_exec_arr_ext.af_hit_i:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    b es_exec_arr_ext.handled
es_exec_arr_ext.af_ev:
    cbnz w8, es_exec_arr_ext.af_n
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str xzr, [x22, #8]    // mov qword [r13 + VAL_DATA], 0
    b es_exec_arr_ext.handled
es_exec_arr_ext.af_n:
    add w24, w24, #1
    b es_exec_arr_ext.af_l

es_exec_arr_ext.a_reduce:
    mov x0, x23
    mov x1, x24
    adrp x2, s_reduce
    add x2, x2, :lo12:s_reduce
    mov w3, #6
    call str_eq
    cbnz w8, es_exec_arr_ext.ared_l
    mov x0, x23
    mov x1, x24
    adrp x2, s_reduceRight
    add x2, x2, :lo12:s_reduceRight
    mov w3, #11
    call str_eq
    cbz w8, es_exec_arr_ext.a_sort
// reduceRight
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_arr_ext.handled
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r15d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w24, [x16, #3328]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.hs es_exec_arr_ext.arr_init
    cbz w24, es_exec_arr_ext.handled
    sub w24, w24, #1
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, w24
    mov x3, x22
    call vm_harr_get
    b es_exec_arr_ext.arr_loop
es_exec_arr_ext.arr_init:
    mov x0, x22
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    call val_copy
es_exec_arr_ext.arr_loop:
    cbz w24, es_exec_arr_ext.handled
    sub w24, w24, #1
    mov x0, x28
    mov x1, x22
    call val_copy
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, w24
    add x3, x28, #24    // lea rcx, [rsp + VAL_SIZE]
    call vm_harr_get
    mov w14, #1    // mov dword [rsp + VAL_SIZE*2 + VAL_TYPE], JVT_INT
    str w14, [x28, #48]
    str x24, [x28, #56]    // mov [rsp + VAL_SIZE*2 + VAL_DATA], r15
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov w2, #0
    mov x3, x28
    mov w4, #3
    mov x5, x22
    call js_call_val
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, es_exec_arr_ext.handled
    b es_exec_arr_ext.arr_loop

es_exec_arr_ext.ared_l:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_arr_ext.handled
    mov w24, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.hs es_exec_arr_ext.arl_init
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    // cmp dword [rbx + VM_ARRS_OFF + rax + HARR_LEN], 0
    add x16, x19, x8
    add x16, x16, #3686400
    ldr w14, [x16, #3328]
    cbz w14, es_exec_arr_ext.handled
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, #0
    mov x3, x22
    call vm_harr_get
    mov w24, #1
    b es_exec_arr_ext.arl_loop
es_exec_arr_ext.arl_init:
    mov x0, x22
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    call val_copy
es_exec_arr_ext.arl_loop:
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // cmp r15d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w15, [x16, #3328]
    cmp w24, w15
    b.hs es_exec_arr_ext.handled
    mov x0, x28
    mov x1, x22
    call val_copy
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, w24
    add x3, x28, #24    // lea rcx, [rsp + VAL_SIZE]
    call vm_harr_get
    mov w14, #1    // mov dword [rsp + VAL_SIZE*2 + VAL_TYPE], JVT_INT
    str w14, [x28, #48]
    str x24, [x28, #56]    // mov [rsp + VAL_SIZE*2 + VAL_DATA], r15
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov w2, #0
    mov x3, x28
    mov w4, #3
    mov x5, x22
    call js_call_val
    // cmp dword [rbx + VM_ERROR], 0
    ldr w14, [x19, #36]
    cbnz w14, es_exec_arr_ext.handled
    add w24, w24, #1
    b es_exec_arr_ext.arl_loop

es_exec_arr_ext.a_sort:
    mov x0, x23
    mov x1, x24
    adrp x2, s_sort
    add x2, x2, :lo12:s_sort
    mov w3, #4
    call str_eq
    cbz w8, es_exec_arr_ext.a_reverse
// Insertion sort in-place (with optional comparator fn — used by Preact T()!)
    mov x0, x22
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    cmp w23, #2
    b.lo es_exec_arr_ext.handled
    mov w24, #1    // i = 1
es_exec_arr_ext.as_outer:
    cmp w24, w23
    b.hs es_exec_arr_ext.handled
    str w24, [x28, #104]    // j = i
es_exec_arr_ext.as_inner:
    ldr w3, [x28, #104]
    cbz w3, es_exec_arr_ext.as_next
// Compare arr[j-1] and arr[j]
    mov x0, x19
    ldr w1, [x28, #96]
    sub w2, w3, #1
    mov x3, x28    // args[0] = arr[j-1]
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #96]
    ldr w2, [x28, #104]
    add x3, x28, #24    // lea rcx, [rsp + VAL_SIZE]  ; args[1] = arr[j]
    call vm_harr_get
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_arr_ext.as_def_cmp
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov w2, #0
    mov x3, x28
    mov w4, #2
    add x5, x28, #72
    call js_call_val
    add x0, x28, #72
    call val_to_f64
    movi v1.2d, #0
    fcmp d0, d1
    b.le es_exec_arr_ext.as_next
    b es_exec_arr_ext.as_swap
es_exec_arr_ext.as_def_cmp:
// Lexicographic default sort
    mov x0, x19
    mov x1, x28
    add x2, x28, #72
    add x3, x28, #80
    call val_to_str
    mov x0, x19
    add x1, x28, #24    // lea rsi, [rsp + VAL_SIZE]
    add x2, x28, #88
    add x3, x28, #112
    call val_to_str
    ldr x4, [x28, #72]
    ldr x5, [x28, #88]
    ldr x9, [x28, #80]
    ldr x15, [x28, #112]
    cmp x9, x15
    ldr x14, [x28, #112]
    csel x9, x14, x9, hi
    mov w3, #0
es_exec_arr_ext.as_scmp:
    cmp x3, x9
    b.hs es_exec_arr_ext.as_slen
    ldrb w14, [x4, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x5, x3]
    cmp w14, w15
    b.hi es_exec_arr_ext.as_swap
    b.lo es_exec_arr_ext.as_next
    add x3, x3, #1
    b es_exec_arr_ext.as_scmp
es_exec_arr_ext.as_slen:
    ldr x8, [x28, #80]
    ldr x15, [x28, #112]
    cmp x8, x15
    b.ls es_exec_arr_ext.as_next
es_exec_arr_ext.as_swap:
    ldr w3, [x28, #104]
    mov x0, x19
    ldr w1, [x28, #96]
    sub w2, w3, #1
    add x3, x28, #24    // lea rcx, [rsp + VAL_SIZE]
    call vm_harr_set
    mov x0, x19
    ldr w1, [x28, #96]
    ldr w2, [x28, #104]
    mov x3, x28
    call vm_harr_set
    ldr w14, [x28, #104]
    sub w14, w14, #1
    str w14, [x28, #104]
    b es_exec_arr_ext.as_inner
es_exec_arr_ext.as_next:
    add w24, w24, #1
    b es_exec_arr_ext.as_outer

es_exec_arr_ext.a_reverse:
    mov x0, x23
    mov x1, x24
    adrp x2, s_reverse
    add x2, x2, :lo12:s_reverse
    mov w3, #7
    call str_eq
    cbz w8, es_exec_arr_ext.a_flat
    mov x0, x22
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    cmp w23, #2
    b.lo es_exec_arr_ext.handled
    mov w3, #0
    sub w23, w23, #1
es_exec_arr_ext.arev_l:
    cmp w3, w23
    b.hs es_exec_arr_ext.handled
    str x3, [x28, #-8]!
    mov x0, x19
    ldr w1, [x28, #104]
    mov w2, w3
    add x3, x28, #8
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #104]
    mov w2, w23
    add x3, x28, #32    // lea rcx, [rsp + 8 + VAL_SIZE]
    call vm_harr_get
    ldr x2, [x28]
    mov x0, x19
    ldr w1, [x28, #104]
    add x3, x28, #32    // lea rcx, [rsp + 8 + VAL_SIZE]
    call vm_harr_set
    mov x0, x19
    ldr w1, [x28, #104]
    mov w2, w23
    add x3, x28, #8
    call vm_harr_set
    ldr x3, [x28], #8
    add w3, w3, #1
    sub w23, w23, #1
    b es_exec_arr_ext.arev_l

es_exec_arr_ext.a_flat:
    mov x0, x23
    mov x1, x24
    adrp x2, s_flat
    add x2, x2, :lo12:s_flat
    mov w3, #4
    call str_eq
    cbz w8, es_exec_arr_ext.a_fill
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #100]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    mov w24, #0
es_exec_arr_ext.afl_l:
    cmp w24, w23
    b.hs es_exec_arr_ext.handled
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, w24
    mov x3, x28
    call vm_harr_get
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_arr_ext.afl_one
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    str w8, [x28, #104]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r8d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w4, [x16, #3328]
    mov w3, #0
es_exec_arr_ext.afl_sub:
    cmp w3, w4
    b.hs es_exec_arr_ext.afl_n
    stp x4, x3, [x28, #-16]!
    mov x0, x19
    ldr w1, [x28, #120]
    mov w2, w3
    add x3, x28, #40    // lea rcx, [rsp + 16 + VAL_SIZE]
    call vm_harr_get
    mov x0, x19
    ldr w1, [x28, #116]
    add x2, x28, #40    // lea rdx, [rsp + 16 + VAL_SIZE]
    call vm_harr_push
    ldp x4, x3, [x28], #16
    add w3, w3, #1
    b es_exec_arr_ext.afl_sub
es_exec_arr_ext.afl_one:
    mov x0, x19
    ldr w1, [x28, #100]
    mov x2, x28
    call vm_harr_push
es_exec_arr_ext.afl_n:
    add w24, w24, #1
    b es_exec_arr_ext.afl_l

es_exec_arr_ext.a_fill:
    mov x0, x23
    mov x1, x24
    adrp x2, s_fill
    add x2, x2, :lo12:s_fill
    mov w3, #4
    call str_eq
    cbz w8, es_exec_arr_ext.a_at
    mov x0, x22
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy
    ldr w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov r14d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w23, [x16, #3328]
    mov w24, #0
    str x23, [x28, #104]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_arr_ext.afi_go
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    cmp x8, #0
    b.pl es_exec_arr_ext.afi_s
    adds x8, x8, x23
    b.pl es_exec_arr_ext.afi_s
    mov w8, #0
es_exec_arr_ext.afi_s:
    mov x24, x8
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo es_exec_arr_ext.afi_go
    add x0, x21, #48    // lea rdi, [r12 + PF_ARGS + VAL_SIZE*2]
    call val_to_int
    cmp x8, #0
    b.pl es_exec_arr_ext.afi_e
    adds x8, x8, x23
    b.pl es_exec_arr_ext.afi_e
    mov w8, #0
es_exec_arr_ext.afi_e:
    cmp x8, x23
    csel x8, x23, x8, hi
    str x8, [x28, #104]
es_exec_arr_ext.afi_go:
    mov x0, x28
    call val_set_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_arr_ext.afi_l
    mov x0, x28
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
es_exec_arr_ext.afi_l:
    ldr x15, [x28, #104]
    cmp x24, x15
    b.hs es_exec_arr_ext.handled
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, w24
    mov x3, x28
    call vm_harr_set
    add x24, x24, #1
    b es_exec_arr_ext.afi_l

es_exec_arr_ext.a_at:
    mov x0, x23
    mov x1, x24
    adrp x2, s_at
    add x2, x2, :lo12:s_at
    mov w3, #2
    call str_eq
    cbz w8, es_exec_arr_ext.a_tostring
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_arr_ext.handled
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    ldr w3, [x28, #96]
    lsl x3, x3, #5
    add x16, x19, x3    // mov edx, [rbx + VM_ARRS_OFF + rcx + HARR_LEN]
    add x16, x16, #3686400
    ldr w2, [x16, #3328]
    cmp x8, #0
    b.pl es_exec_arr_ext.aat_ok
    add x8, x8, x2
es_exec_arr_ext.aat_ok:
    mov x0, x19
    ldr w1, [x28, #96]
    mov x2, x8
    mov x3, x22
    call vm_harr_get
    b es_exec_arr_ext.handled

es_exec_arr_ext.a_tostring:
    mov x0, x23
    mov x1, x24
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    call str_eq
    cbz w8, es_exec_arr_ext.miss
    mov x0, x19
    ldr w1, [x28, #96]
    adrp x2, s_comma
    add x2, x2, :lo12:s_comma
    mov w3, #1
    mov x4, x28
    add x5, x28, #8
    call vm_harr_join
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    ldr x8, [x28]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x28, #8]
    str x8, [x22, #16]    // mov [r13 + VAL_LEN], rax

es_exec_arr_ext.handled:
    mov w8, #1
    b es_exec_arr_ext.ret
es_exec_arr_ext.miss:
    mov w8, #0
es_exec_arr_ext.ret:
    add x28, x28, #128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_exec_str_ext(rdi=vm, rsi=pf, rdx=out_val) -> eax = 1 handled, 0 miss
// Full ES2022 String.prototype.*: substring, substr, lastIndexOf, includes,
// startsWith, endsWith, trimStart, trimEnd, replaceAll, search, repeat,
// padStart, padEnd, concat, at, toString, valueOf
// ============================================================================
es_exec_str_ext:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]

// substring(a, b)
    mov x0, x23
    mov x1, x24
    adrp x2, s_substring
    add x2, x2, :lo12:s_substring
    mov w3, #9
    call str_eq
    cbz w8, es_exec_str_ext.s_substr
    ldr x4, [x21, #400]    // mov r8, [r12 + PF_OBJ + VAL_LEN]
    mov w5, #0
    mov x9, x4
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.ssub_go
    stp x9, x4, [x28, #-16]!
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    ldp x9, x4, [x28], #16
    cmp x8, #0
    b.pl es_exec_str_ext.ssub_a
    mov w8, #0
es_exec_str_ext.ssub_a:
    cmp x8, x4
    csel x8, x4, x8, hi
    mov x5, x8
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_str_ext.ssub_go
    stp x5, x4, [x28, #-16]!
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    ldp x5, x4, [x28], #16
    cmp x8, #0
    b.pl es_exec_str_ext.ssub_b
    mov w8, #0
es_exec_str_ext.ssub_b:
    cmp x8, x4
    csel x8, x4, x8, hi
    mov x9, x8
es_exec_str_ext.ssub_go:
    cmp x5, x9
    b.ls es_exec_str_ext.ssub_ok
    mov x12, x5
    mov x5, x9
    mov x9, x12
es_exec_str_ext.ssub_ok:
    mov x2, x9
    sub x2, x2, x5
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
    b es_exec_str_ext.handled

es_exec_str_ext.s_substr:
    mov x0, x23
    mov x1, x24
    adrp x2, s_substr
    add x2, x2, :lo12:s_substr
    mov w3, #6
    call str_eq
    cbz w8, es_exec_str_ext.s_incl
    ldr x4, [x21, #400]    // mov r8, [r12 + PF_OBJ + VAL_LEN]
    mov w5, #0
    mov x9, x4
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.sbs_go
    str x4, [x28, #-8]!
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    ldr x4, [x28], #8
    cmp x8, #0
    b.pl es_exec_str_ext.sbs_s
    adds x8, x8, x4
    b.pl es_exec_str_ext.sbs_s
    mov w8, #0
es_exec_str_ext.sbs_s:
    cmp x8, x4
    csel x8, x4, x8, hi
    mov x5, x8
    mov x9, x4
    sub x9, x9, x5
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_str_ext.sbs_go
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x21, #24    // lea rdi, [r12 + PF_ARGS + VAL_SIZE]
    call val_to_int
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cmp x8, #0
    b.pl es_exec_str_ext.sbs_l
    mov w8, #0
es_exec_str_ext.sbs_l:
    cmp x8, x9
    csel x9, x8, x9, lo
es_exec_str_ext.sbs_go:
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    add x1, x1, x5
    mov x2, x9
    str x9, [x28, #-8]!
    mov x0, x19
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_exec_str_ext.handled

es_exec_str_ext.s_incl:
    mov x0, x23
    mov x1, x24
    adrp x2, s_includes
    add x2, x2, :lo12:s_includes
    mov w3, #8
    call str_eq
    cbz w8, es_exec_str_ext.s_starts
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.s_ret_b
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x21, #392]    // mov rdi, [r12 + PF_OBJ + VAL_DATA]
    ldr x1, [x21, #400]    // mov rsi, [r12 + PF_OBJ + VAL_LEN]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call str_find_substr
    cmp x8, #0
    cset w12, pl
    bfi x8, x12, #0, #8
    and w8, w8, #0xff
    b es_exec_str_ext.s_ret_b

es_exec_str_ext.s_starts:
    mov x0, x23
    mov x1, x24
    adrp x2, s_startsWith
    add x2, x2, :lo12:s_startsWith
    mov w3, #10
    call str_eq
    cbz w8, es_exec_str_ext.s_ends
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.s_ret_b
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x3, [x28, #8]
    ldr x15, [x21, #400]    // cmp rcx, [r12 + PF_OBJ + VAL_LEN]
    cmp x3, x15
    b.hi es_exec_str_ext.s_ret_b0
    ldr x0, [x21, #392]    // mov rdi, [r12 + PF_OBJ + VAL_DATA]
    mov x1, x3
    ldr x2, [x28]
    call str_eq
    b es_exec_str_ext.s_ret_b

es_exec_str_ext.s_ends:
    mov x0, x23
    mov x1, x24
    adrp x2, s_endsWith
    add x2, x2, :lo12:s_endsWith
    mov w3, #8
    call str_eq
    cbz w8, es_exec_str_ext.s_lastio
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.s_ret_b
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x3, [x28, #8]
    ldr x4, [x21, #400]    // mov r8, [r12 + PF_OBJ + VAL_LEN]
    cmp x3, x4
    b.hi es_exec_str_ext.s_ret_b0
    ldr x0, [x21, #392]    // mov rdi, [r12 + PF_OBJ + VAL_DATA]
    add x0, x0, x4
    sub x0, x0, x3
    mov x1, x3
    ldr x2, [x28]
    call str_eq
    b es_exec_str_ext.s_ret_b

es_exec_str_ext.s_ret_b0:
    mov w8, #0
es_exec_str_ext.s_ret_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_str_ext.handled

es_exec_str_ext.s_lastio:
    mov x0, x23
    mov x1, x24
    adrp x2, s_lastIndexOf
    add x2, x2, :lo12:s_lastIndexOf
    mov w3, #11
    call str_eq
    cbz w8, es_exec_str_ext.s_trims
    mov x8, #-1
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.slio_r
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x4, [x21, #400]    // mov r8, [r12 + PF_OBJ + VAL_LEN]
    ldr x5, [x28, #8]
    cmp x5, x4
    b.hi es_exec_str_ext.slio_neg
    mov x9, x4
    sub x9, x9, x5
es_exec_str_ext.slio_l:
    ldr x0, [x21, #392]    // mov rdi, [r12 + PF_OBJ + VAL_DATA]
    add x0, x0, x9
    mov x1, x5
    ldr x2, [x28]
    mov x3, x5
    stp x9, x5, [x28, #-16]!
    call str_eq
    ldp x9, x5, [x28], #16
    cbnz w8, es_exec_str_ext.slio_hit
    cbz x9, es_exec_str_ext.slio_neg
    sub x9, x9, #1
    b es_exec_str_ext.slio_l
es_exec_str_ext.slio_hit:
    mov x8, x9
    b es_exec_str_ext.slio_r
es_exec_str_ext.slio_neg:
    mov x8, #-1
es_exec_str_ext.slio_r:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_str_ext.handled

es_exec_str_ext.s_trims:
    mov x0, x23
    mov x1, x24
    adrp x2, s_trimStart
    add x2, x2, :lo12:s_trimStart
    mov w3, #9
    call str_eq
    cbnz w8, es_exec_str_ext.do_trims
    mov x0, x23
    mov x1, x24
    adrp x2, s_trimLeft
    add x2, x2, :lo12:s_trimLeft
    mov w3, #8
    call str_eq
    cbz w8, es_exec_str_ext.s_trime
es_exec_str_ext.do_trims:
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    ldr x2, [x21, #400]    // mov rdx, [r12 + PF_OBJ + VAL_LEN]
es_exec_str_ext.ts_l:
    cbz x2, es_exec_str_ext.ts_d
    ldrb w14, [x1]
    cmp w14, #32
    b.hi es_exec_str_ext.ts_d
    add x1, x1, #1
    sub x2, x2, #1
    b es_exec_str_ext.ts_l
es_exec_str_ext.ts_d:
    str x2, [x28, #-8]!
    mov x0, x19
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_exec_str_ext.handled

es_exec_str_ext.s_trime:
    mov x0, x23
    mov x1, x24
    adrp x2, s_trimEnd
    add x2, x2, :lo12:s_trimEnd
    mov w3, #7
    call str_eq
    cbnz w8, es_exec_str_ext.do_trime
    mov x0, x23
    mov x1, x24
    adrp x2, s_trimRight
    add x2, x2, :lo12:s_trimRight
    mov w3, #9
    call str_eq
    cbz w8, es_exec_str_ext.s_replall
es_exec_str_ext.do_trime:
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    ldr x2, [x21, #400]    // mov rdx, [r12 + PF_OBJ + VAL_LEN]
es_exec_str_ext.te_l:
    cbz x2, es_exec_str_ext.ts_d
    add x16, x1, x2
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi es_exec_str_ext.ts_d
    sub x2, x2, #1
    b es_exec_str_ext.te_l

es_exec_str_ext.s_replall:
    mov x0, x23
    mov x1, x24
    adrp x2, s_replaceAll
    add x2, x2, :lo12:s_replaceAll
    mov w3, #10
    call str_eq
    cbz w8, es_exec_str_ext.s_repeat
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_str_ext.s_self
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28    // needle
    add x3, x28, #8    // nlen
    call val_to_str
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    add x2, x28, #16    // repl
    add x3, x28, #24    // rlen
    call val_to_str
    ldr x14, [x28, #8]
    cbz x14, es_exec_str_ext.s_self
    add x23, x21, #520    // lea r14, [r12 + PF_SCRATCH]
    mov w24, #0    // out_len
    ldr x4, [x21, #392]    // mov r8, [r12 + PF_OBJ + VAL_DATA]
    ldr x5, [x21, #400]    // mov r9, [r12 + PF_OBJ + VAL_LEN]
es_exec_str_ext.ra_l:
    mov x0, x4
    mov x1, x5
    ldr x2, [x28]
    ldr x3, [x28, #8]
    stp x5, x4, [x28, #-16]!
    call str_find_substr
    ldp x5, x4, [x28], #16
    cmp x8, #0
    b.mi es_exec_str_ext.ra_tail
// Copy prefix [r8..r8+rax]
    mov x2, x8
    mov w3, #1020
    sub x3, x3, x24
    cmp x2, x3
    csel x2, x3, x2, hi
    stp x4, x8, [x28, #-16]!
    str x5, [x28, #-8]!
    add x0, x23, x24
    mov x1, x4
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x24, x24, x2
// Copy repl
    ldr x2, [x28, #48]
    mov w3, #1020
    sub x3, x3, x24
    cmp x2, x3
    csel x2, x3, x2, hi
    add x0, x23, x24
    ldr x1, [x28, #40]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x24, x24, x2
    ldp x5, x4, [x28], #16
    ldr x8, [x28], #8
    ldr x15, [x28, #8]
    add x8, x8, x15
    add x4, x4, x8
    sub x5, x5, x8
    b es_exec_str_ext.ra_l
es_exec_str_ext.ra_tail:
    mov x2, x5
    mov w3, #1020
    sub x3, x3, x24
    cmp x2, x3
    csel x2, x3, x2, hi
    add x0, x23, x24
    mov x1, x4
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x24, x24, x2
    mov x0, x19
    mov x1, x23
    mov x2, x24
    call vm_arena_strdup
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x24, [x22, #16]    // mov [r13 + VAL_LEN], r15
    b es_exec_str_ext.handled

es_exec_str_ext.s_repeat:
    mov x0, x23
    mov x1, x24
    adrp x2, s_repeat
    add x2, x2, :lo12:s_repeat
    mov w3, #6
    call str_eq
    cbz w8, es_exec_str_ext.s_pad
    mov w4, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.srp_a
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp x8, #0
    b.mi es_exec_str_ext.srp_a
    cmp x8, #1024
    b.ls es_exec_str_ext.srp_ok
    mov w8, #1024
es_exec_str_ext.srp_ok:
    mov x4, x8
es_exec_str_ext.srp_a:
    ldr x5, [x21, #400]    // mov r9, [r12 + PF_OBJ + VAL_LEN]
    mov x1, x4
    mul x1, x5, x1
    str x1, [x28, #32]
    add x1, x1, #1
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    call vm_arena_alloc
    ldp x5, x4, [x28], #16
    cbz x8, es_exec_str_ext.handled
    mov x23, x8
    mov w9, #0
es_exec_str_ext.srp_l:
    cbz x4, es_exec_str_ext.srp_d
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    add x0, x23, x9
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    mov x2, x5
    call mem_copy
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x9, x9, x5
    sub x4, x4, #1
    b es_exec_str_ext.srp_l
es_exec_str_ext.srp_d:
    strb wzr, [x23, x9]
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    str x9, [x22, #16]    // mov [r13 + VAL_LEN], r10
    b es_exec_str_ext.handled

es_exec_str_ext.s_pad:
    mov x0, x23
    mov x1, x24
    adrp x2, s_padStart
    add x2, x2, :lo12:s_padStart
    mov w3, #8
    call str_eq
    cbnz w8, es_exec_str_ext.spad_s
    mov x0, x23
    mov x1, x24
    adrp x2, s_padEnd
    add x2, x2, :lo12:s_padEnd
    mov w3, #6
    call str_eq
    cbz w8, es_exec_str_ext.s_concat
    mov w14, #1    // is_end = 1
    str w14, [x28, #40]
    b es_exec_str_ext.spad_go
es_exec_str_ext.spad_s:
    str wzr, [x28, #40]    // is_end = 0
es_exec_str_ext.spad_go:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.s_self
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    ldr x15, [x21, #400]    // cmp rax, [r12 + PF_OBJ + VAL_LEN]
    cmp x8, x15
    b.le es_exec_str_ext.s_self
    cmp x8, #1020
    b.ls es_exec_str_ext.spad_tl
    mov w8, #1020
es_exec_str_ext.spad_tl:
    mov x23, x8    // target_len
    adrp x8, s_sp
    add x8, x8, :lo12:s_sp
    str x8, [x28]
    mov x14, #1
    str x14, [x28, #8]
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_exec_str_ext.spad_mk
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x14, [x28, #8]
    cbz x14, es_exec_str_ext.s_self
es_exec_str_ext.spad_mk:
    mov x0, x19
    add x1, x23, #1
    call vm_arena_alloc
    cbz x8, es_exec_str_ext.handled
    mov x24, x8    // out_buf
    mov x4, x23
    ldr x15, [x21, #400]    // sub r8, [r12 + PF_OBJ + VAL_LEN]  ; pad_needed
    sub x4, x4, x15
    ldr w14, [x28, #40]
    cbnz w14, es_exec_str_ext.spad_end_fill
// padStart: fill [0..r8), then copy orig at [r8..r14)
    mov w5, #0
es_exec_str_ext.sps_l:
    cmp x5, x4
    b.hs es_exec_str_ext.sps_cp
    mov x8, x5
    mov w2, #0
    ldr x15, [x28, #8]
    udiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    ldr x3, [x28]
    ldrb w14, [x3, x2]
    bfi x3, x14, #0, #8
    strb w3, [x24, x5]
    add x5, x5, #1
    b es_exec_str_ext.sps_l
es_exec_str_ext.sps_cp:
    add x0, x24, x4
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    ldr x2, [x21, #400]    // mov rdx, [r12 + PF_OBJ + VAL_LEN]
    call mem_copy
    b es_exec_str_ext.spad_fin
es_exec_str_ext.spad_end_fill:
    mov x0, x24
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    ldr x2, [x21, #400]    // mov rdx, [r12 + PF_OBJ + VAL_LEN]
    call mem_copy
    ldr x5, [x21, #400]    // mov r9, [r12 + PF_OBJ + VAL_LEN]
    mov w9, #0
es_exec_str_ext.spe_l:
    cmp x5, x23
    b.hs es_exec_str_ext.spad_fin
    mov x8, x9
    mov w2, #0
    ldr x15, [x28, #8]
    udiv x12, x8, x15
    msub x2, x12, x15, x8
    mov x8, x12
    ldr x3, [x28]
    ldrb w14, [x3, x2]
    bfi x3, x14, #0, #8
    strb w3, [x24, x5]
    add x5, x5, #1
    add x9, x9, #1
    b es_exec_str_ext.spe_l
es_exec_str_ext.spad_fin:
    strb wzr, [x24, x23]
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    str x23, [x22, #16]    // mov [r13 + VAL_LEN], r14
    b es_exec_str_ext.handled

es_exec_str_ext.s_concat:
    mov x0, x23
    mov x1, x24
    adrp x2, s_concat
    add x2, x2, :lo12:s_concat
    mov w3, #6
    call str_eq
    cbz w8, es_exec_str_ext.s_search
    add x23, x21, #520    // lea r14, [r12 + PF_SCRATCH]
    ldr x2, [x21, #400]    // mov rdx, [r12 + PF_OBJ + VAL_LEN]
    cmp x2, #1020
    b.ls es_exec_str_ext.sc_0
    mov w2, #1020
es_exec_str_ext.sc_0:
    mov x24, x2
    mov x0, x23
    ldr x1, [x21, #392]    // mov rsi, [r12 + PF_OBJ + VAL_DATA]
    call mem_copy
    mov w3, #0
es_exec_str_ext.sc_l:
    ldr x15, [x21, #448]    // cmp rcx, [r12 + PF_ARGC]
    cmp x3, x15
    b.hs es_exec_str_ext.sc_d
    str x3, [x28, #-8]!
    mov x13, #24    // imul rax, rcx, VAL_SIZE
    mul x8, x3, x13
    mov x0, x19
    add x1, x21, x8    // lea rsi, [r12 + PF_ARGS + rax]
    add x2, x28, #8
    add x3, x28, #16
    call val_to_str
    ldr x2, [x28, #16]
    mov w3, #1020
    sub x3, x3, x24
    cmp x2, x3
    csel x2, x3, x2, hi
    add x0, x23, x24
    ldr x1, [x28, #8]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x24, x24, x2
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_exec_str_ext.sc_l
es_exec_str_ext.sc_d:
    mov x0, x19
    mov x1, x23
    mov x2, x24
    call vm_arena_strdup
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x24, [x22, #16]    // mov [r13 + VAL_LEN], r15
    b es_exec_str_ext.handled

es_exec_str_ext.s_search:
    mov x0, x23
    mov x1, x24
    adrp x2, s_search
    add x2, x2, :lo12:s_search
    mov w3, #6
    call str_eq
    cbz w8, es_exec_str_ext.s_at
    mov x8, #-1
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.sse_r
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_str_ext.sse_str
    ldr w3, [x21, #8]    // mov ecx, [r12 + PF_ARGS + VAL_DATA]
    mov x13, #3872    // imul rdx, rcx, HOBJ_SIZE
    mul x2, x3, x13
    add x16, x19, x2    // test dword [rbx + VM_OBJS_OFF + rdx + HOBJ_FLAGS], OBJF_REGEXP
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    tst w14, #0x400
    b.eq es_exec_str_ext.sse_str
    add x16, x19, x2    // mov rdi, [rbx + VM_OBJS_OFF + rdx + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x0, [x16, #8]
    add x16, x19, x2    // mov esi, [rbx + VM_OBJS_OFF + rdx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr w1, [x16, #16]
    add x16, x19, x2    // mov rdx, [rbx + VM_OBJS_OFF + rdx + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr x2, [x16, #16]
    lsr x2, x2, #32
    ldr x3, [x21, #392]    // mov rcx, [r12 + PF_OBJ + VAL_DATA]
    ldr w4, [x21, #400]    // mov r8d, [r12 + PF_OBJ + VAL_LEN]
    mov x5, x28
    add x8, x28, #8
    str x8, [x28, #-8]!
    call regex_find
    add x28, x28, #8
    cbz w8, es_exec_str_ext.sse_neg
    ldr w8, [x28]
    b es_exec_str_ext.sse_r
es_exec_str_ext.sse_str:
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x21, #392]    // mov rdi, [r12 + PF_OBJ + VAL_DATA]
    ldr x1, [x21, #400]    // mov rsi, [r12 + PF_OBJ + VAL_LEN]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call str_find_substr
    b es_exec_str_ext.sse_r
es_exec_str_ext.sse_neg:
    mov x8, #-1
es_exec_str_ext.sse_r:
    mov w14, #1    // mov dword [r13 + VAL_TYPE], JVT_INT
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_exec_str_ext.handled

es_exec_str_ext.s_at:
    mov x0, x23
    mov x1, x24
    adrp x2, s_at
    add x2, x2, :lo12:s_at
    mov w3, #2
    call str_eq
    cbz w8, es_exec_str_ext.s_tos
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_str_ext.handled
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    ldr x4, [x21, #400]    // mov r8, [r12 + PF_OBJ + VAL_LEN]
    cmp x8, #0
    b.pl es_exec_str_ext.sat_ok
    add x8, x8, x4
es_exec_str_ext.sat_ok:
    cmp x8, x4
    b.hs es_exec_str_ext.handled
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
    b es_exec_str_ext.handled

es_exec_str_ext.s_tos:
    mov x0, x23
    mov x1, x24
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    call str_eq
    cbnz w8, es_exec_str_ext.s_self
    mov x0, x23
    mov x1, x24
    adrp x2, s_valueOf
    add x2, x2, :lo12:s_valueOf
    mov w3, #7
    call str_eq
    cbz w8, es_exec_str_ext.miss
es_exec_str_ext.s_self:
    mov x0, x22
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    call val_copy

es_exec_str_ext.handled:
    mov w8, #1
    b es_exec_str_ext.ret
es_exec_str_ext.miss:
    mov w8, #0
es_exec_str_ext.ret:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_exec_num_method(rdi=vm, rsi=pf, rdx=out_val)
// Supports num.toString(radix 2..36) (CRITICAL for React 18's b.toString(36)!)
// and num.toFixed(n)
// ============================================================================
es_exec_num_method:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #96
    mov x19, x0
    mov x21, x1
    mov x22, x2

    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_toString
    add x2, x2, :lo12:s_toString
    mov w3, #8
    call str_eq
    cbz w8, es_exec_num_method.chk_fixed

    mov w23, #10    // default radix 10
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_num_method.do_base
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp x8, #2
    b.lt es_exec_num_method.do_base
    cmp x8, #36
    b.gt es_exec_num_method.do_base
    mov x23, x8
es_exec_num_method.do_base:
    cmp x23, #10
    b.ne es_exec_num_method.non10
// Base 10 -> reuse val_to_str
    mov x0, x19
    add x1, x21, #384    // lea rsi, [r12 + PF_OBJ]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    ldr x8, [x28]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x28, #8]
    str x8, [x22, #16]    // mov [r13 + VAL_LEN], rax
    b es_exec_num_method.done

es_exec_num_method.non10:
    add x0, x21, #384    // lea rdi, [r12 + PF_OBJ]
    call val_to_int
    add x4, x28, #80
    strb wzr, [x4]
    mov w5, #0    // neg = 0
    cmp x8, #0
    b.pl es_exec_num_method.b_pos
    mov w5, #1
    neg x8, x8
es_exec_num_method.b_pos:
    cbnz x8, es_exec_num_method.b_l
    sub x4, x4, #1
    mov w14, #48
    strb w14, [x4]
    b es_exec_num_method.b_sign
es_exec_num_method.b_l:
    cbz x8, es_exec_num_method.b_sign
    mov w2, #0
    udiv x12, x8, x23
    msub x2, x12, x23, x8
    mov x8, x12
    adrp x3, s_base36_digits
    add x3, x3, :lo12:s_base36_digits
    ldrb w14, [x3, x2]
    bfi x2, x14, #0, #8
    sub x4, x4, #1
    strb w2, [x4]
    b es_exec_num_method.b_l
es_exec_num_method.b_sign:
    cbz w5, es_exec_num_method.b_dup
    sub x4, x4, #1
    mov w14, #45
    strb w14, [x4]
es_exec_num_method.b_dup:
    add x2, x28, #80
    sub x2, x2, x4
    str x2, [x28, #-8]!
    mov x0, x19
    mov x1, x4
    call vm_arena_strdup
    ldr x3, [x28], #8
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x3, [x22, #16]    // mov [r13 + VAL_LEN], rcx
    b es_exec_num_method.done

es_exec_num_method.chk_fixed:
    ldr x0, [x21, #432]    // mov rdi, [r12 + PF_MPTR]
    ldr x1, [x21, #440]    // mov rsi, [r12 + PF_MLEN]
    adrp x2, s_toFixed
    add x2, x2, :lo12:s_toFixed
    mov w3, #7
    call str_eq
    cbz w8, es_exec_num_method.done
// Simple toFixed(n) via scaled integer formatting
    mov w23, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_exec_num_method.tf_go
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_to_int
    cmp x8, #0
    b.lt es_exec_num_method.tf_go
    cmp x8, #6
    b.le es_exec_num_method.tf_ok
    mov w8, #6
es_exec_num_method.tf_ok:
    mov w23, w8
es_exec_num_method.tf_go:
    add x0, x21, #384    // lea rdi, [r12 + PF_OBJ]
    call val_to_f64
    mov w3, #1
    mov w2, w23
es_exec_num_method.tf_p10:
    cbz w2, es_exec_num_method.tf_sc
    mov x13, #10
    mul x3, x3, x13
    sub w2, w2, #1
    b es_exec_num_method.tf_p10
es_exec_num_method.tf_sc:
    scvtf d1, x3
    fmul d0, d0, d1
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtns x8, d0
    tbnz w12, #31, .Lt5
    mov x8, #0x8000000000000000
.Lt5:
    add x4, x28, #16
    mov w5, #0
    cmp x8, #0
    b.pl es_exec_num_method.tf_pos
    mov w14, #45
    strb w14, [x4]
    add x5, x5, #1
    neg x8, x8
es_exec_num_method.tf_pos:
    mov w2, #0
    udiv x12, x8, x3    // rax = int part, rdx = frac part
    msub x2, x12, x3, x8
    mov x8, x12
    str x2, [x28, #-8]!
    mov x0, x8
    add x1, x4, x5
    call i64_to_dec
    add x5, x5, x8
    ldr x2, [x28], #8
    cbz w23, es_exec_num_method.tf_fin
    mov w14, #46
    strb w14, [x4, x5]
    add x5, x5, #1
// Format r14d zero-padded digits of rdx
    mov w3, w23
    add x9, x4, x5
    add x9, x9, x3
es_exec_num_method.tf_fl:
    cbz w3, es_exec_num_method.tf_fd
    mov x8, x2
    mov w2, #0
    mov w10, #10
    udiv x12, x8, x10
    msub x2, x12, x10, x8
    mov x8, x12
    add w14, w2, #48
    bfi x2, x14, #0, #8
    sub x9, x9, #1
    strb w2, [x9]
    mov x2, x8
    sub w3, w3, #1
    b es_exec_num_method.tf_fl
es_exec_num_method.tf_fd:
    add x5, x5, x23
es_exec_num_method.tf_fin:
    mov x0, x19
    mov x1, x4
    mov x2, x5
    call vm_arena_strdup
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x5, [x22, #16]    // mov [r13 + VAL_LEN], r9

es_exec_num_method.done:
    add x28, x28, #96
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// FULL DOM TREE & EVENT SYSTEM
//   es_doc_get_prop, es_doc_method, es_dom_get_prop, es_dom_set_prop,
//   es_dom_method, es_add_ev_listener, es_remove_ev_listener, es_dispatch_event
// ============================================================================

// Internal: dom_insert_before_raw(rdi=doc, esi=parent, edx=new_node, ecx=ref_node)
// Handles NODE_FRAGMENT (inserts all children of fragment), detaches new_node from old parent!
dom_insert_before_raw:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // doc
    mov w21, w1    // parent
    mov w22, w2    // new_node
    mov w23, w3    // ref_node (-1 => append at end)

    ldr x24, [x19, #24]    // mov r15, [rbx + DOC_NODES_PTR]
    sxtw x8, w22
    lsl x8, x8, #7
    ldr w14, [x24, x8]    // cmp dword [r15 + rax + NODE_TYPE], NODE_FRAGMENT
    cmp w14, #5
    b.ne dom_insert_before_raw.single_node

// Move all children of fragment into parent before ref_node
    add x16, x24, x8    // mov ecx, [r15 + rax + NODE_FIRST_CHILD]
    ldr w3, [x16, #12]
dom_insert_before_raw.frag_l:
    cmp w3, #0
    b.mi dom_insert_before_raw.frag_done
    sxtw x4, w3
    lsl x4, x4, #7
    add x16, x24, x4    // mov r9d, [r15 + r8 + NODE_NEXT_SIBLING]
    ldr w5, [x16, #20]
    str x5, [x28, #-8]!
    mov x0, x19
    mov w1, w21
    mov w2, w3
    mov w3, w23
    call dom_insert_before_raw
    ldr x3, [x28], #8
    b dom_insert_before_raw.frag_l
dom_insert_before_raw.frag_done:
    sxtw x8, w22
    lsl x8, x8, #7
    mov w14, #-1    // mov dword [r15 + rax + NODE_FIRST_CHILD], -1
    add x16, x24, x8
    str w14, [x16, #12]
    mov w14, #-1    // mov dword [r15 + rax + NODE_LAST_CHILD], -1
    add x16, x24, x8
    str w14, [x16, #16]
    b dom_insert_before_raw.done

dom_insert_before_raw.single_node:
// If new_node already has a parent, detach it first
    add x16, x24, x8    // mov esi, [r15 + rax + NODE_PARENT]
    ldr w1, [x16, #8]
    cmp w1, #0
    b.mi dom_insert_before_raw.do_ins
    mov x0, x19
    mov w2, w22
    call dom_remove_child
dom_insert_before_raw.do_ins:
    cmp w23, #0
    b.mi dom_insert_before_raw.append_end
// Insert r13d right before r14d in r12d's child list
    sxtw x4, w21
    lsl x4, x4, #7
    add x4, x24, x4    // parent*
    sxtw x5, w22
    lsl x5, x5, #7
    add x5, x24, x5    // new*
    str w21, [x5, #8]    // mov [r9 + NODE_PARENT], r12d
    ldr w8, [x4, #12]    // mov eax, [r8 + NODE_FIRST_CHILD]
    cmp w8, w23
    b.ne dom_insert_before_raw.find_prev
// Insert at head
    str w8, [x5, #20]    // mov [r9 + NODE_NEXT_SIBLING], eax
    str w22, [x4, #12]    // mov [r8 + NODE_FIRST_CHILD], r13d
    b dom_insert_before_raw.done
dom_insert_before_raw.find_prev:
    cmp w8, #0
    b.mi dom_insert_before_raw.append_end
    sxtw x9, w8
    lsl x9, x9, #7
    add x16, x24, x9    // mov ecx, [r15 + r10 + NODE_NEXT_SIBLING]
    ldr w3, [x16, #20]
    cmp w3, w23
    b.eq dom_insert_before_raw.link_after
    mov w8, w3
    b dom_insert_before_raw.find_prev
dom_insert_before_raw.link_after:
    str w23, [x5, #20]    // mov [r9 + NODE_NEXT_SIBLING], r14d
    add x16, x24, x9    // mov [r15 + r10 + NODE_NEXT_SIBLING], r13d
    str w22, [x16, #20]
    b dom_insert_before_raw.done
dom_insert_before_raw.append_end:
    mov x0, x19
    mov w1, w21
    mov w2, w22
    call dom_append_child
dom_insert_before_raw.done:
    mov w14, #1    // mov dword [rbx + DOC_DIRTY], 1
    str w14, [x19, #132]
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: dom_clone_node_rec(rdi=doc, esi=src_idx, edx=deep) -> eax = new_node_idx
dom_clone_node_rec:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov w22, w2
    ldr x23, [x19, #24]    // mov r14, [rbx + DOC_NODES_PTR]
    sxtw x8, w21
    lsl x8, x8, #7
    ldr w1, [x23, x8]    // mov esi, [r14 + rax + NODE_TYPE]
    add x16, x23, x8    // mov edx, [r14 + rax + NODE_TAG_ID]
    ldr w2, [x16, #4]
    mov x0, x19
    call dom_create_node
    cmp w8, #0
    b.mi dom_clone_node_rec.done
    mov w24, w8    // new_idx
// Copy text ptr/len & copy attributes
    sxtw x4, w21
    lsl x4, x4, #7
    sxtw x5, w24
    lsl x5, x5, #7
    add x16, x23, x4    // mov rcx, [r14 + r8 + NODE_TEXT_PTR]
    ldr x3, [x16, #24]
    add x16, x23, x5    // mov [r14 + r9 + NODE_TEXT_PTR], rcx
    str x3, [x16, #24]
    add x16, x23, x4    // mov ecx, [r14 + r8 + NODE_TEXT_LEN]
    ldr w3, [x16, #32]
    add x16, x23, x5    // mov [r14 + r9 + NODE_TEXT_LEN], ecx
    str w3, [x16, #32]
// Clone attributes
    add x16, x23, x4    // mov ecx, [r14 + r8 + NODE_FIRST_ATTR]
    ldr w3, [x16, #40]
dom_clone_node_rec.ca_l:
    cmp w3, #0
    b.mi dom_clone_node_rec.chk_deep
    ldr x9, [x19, #40]    // mov r10, [rbx + DOC_ATTRS_PTR]
    sxtw x10, w3
    lsl x10, x10, #5
    add x16, x9, x10    // mov eax, [r10 + r11 + ATTR_NEXT]
    ldr w8, [x16, #12]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, w24
    ldr x2, [x9, x10]    // mov rdx, [r10 + r11 + ATTR_NAME_PTR]
    add x16, x9, x10    // mov ecx, [r10 + r11 + ATTR_NAME_LEN]
    ldr w3, [x16, #8]
    add x16, x9, x10    // mov r8, [r10 + r11 + ATTR_VAL_PTR]
    ldr x4, [x16, #16]
    add x16, x9, x10    // mov r9d, [r10 + r11 + ATTR_VAL_LEN]
    ldr w5, [x16, #24]
    call dom_set_attr
    ldr x3, [x28], #8
    b dom_clone_node_rec.ca_l
dom_clone_node_rec.chk_deep:
    cbz w22, dom_clone_node_rec.ret_new
    sxtw x4, w21
    lsl x4, x4, #7
    add x16, x23, x4    // mov ecx, [r14 + r8 + NODE_FIRST_CHILD]
    ldr w3, [x16, #12]
dom_clone_node_rec.cd_l:
    cmp w3, #0
    b.mi dom_clone_node_rec.ret_new
    sxtw x9, w3
    lsl x9, x9, #7
    add x16, x23, x9    // mov eax, [r14 + r10 + NODE_NEXT_SIBLING]
    ldr w8, [x16, #20]
    str x8, [x28, #-8]!
    mov x0, x19
    mov w1, w3
    mov w2, #1
    call dom_clone_node_rec
    cmp w8, #0
    b.mi dom_clone_node_rec.cd_n
    mov x0, x19
    mov w1, w24
    mov w2, w8
    call dom_append_child
dom_clone_node_rec.cd_n:
    ldr x3, [x28], #8
    b dom_clone_node_rec.cd_l
dom_clone_node_rec.ret_new:
    mov w8, w24
dom_clone_node_rec.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// es_doc_get_prop(rdi=vm, rsi=name_ptr, rdx=name_len, rcx=out_val) -> eax=1/0
es_doc_get_prop:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3

// document.nodeType -> 9
    mov x0, x21
    mov x1, x22
    adrp x2, s_nodeType
    add x2, x2, :lo12:s_nodeType
    mov w3, #8
    call str_eq
    cbz w8, es_doc_get_prop.dg_el
    mov w14, #1    // mov dword [r14 + VAL_TYPE], JVT_INT
    str w14, [x23]
    mov x14, #9    // mov qword [r14 + VAL_DATA], 9
    str x14, [x23, #8]
    b es_doc_get_prop.hit
es_doc_get_prop.dg_el:
// document.documentElement -> first TAG_HTML or node 0
    mov x0, x21
    mov x1, x22
    adrp x2, s_docElement
    add x2, x2, :lo12:s_docElement
    mov w3, #15
    call str_eq
    cbz w8, es_doc_get_prop.dg_head
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    mov w3, #0
es_doc_get_prop.dge_l:
    ldr w15, [x4, #32]    // cmp ecx, [r8 + DOC_NODE_COUNT]
    cmp w3, w15
    b.hs es_doc_get_prop.dge_0
    mov x8, x3
    lsl x8, x8, #7
    add x16, x5, x8    // cmp dword [r9 + rax + NODE_TAG_ID], TAG_HTML
    ldr w14, [x16, #4]
    cmp w14, #1
    b.eq es_doc_get_prop.dge_f
    add w3, w3, #1
    b es_doc_get_prop.dge_l
es_doc_get_prop.dge_0:
    mov w3, #0
es_doc_get_prop.dge_f:
    mov w14, #4    // mov dword [r14 + VAL_TYPE], JVT_NODE
    str w14, [x23]
    str x3, [x23, #8]    // mov [r14 + VAL_DATA], rcx
    b es_doc_get_prop.hit
es_doc_get_prop.dg_head:
    mov x0, x21
    mov x1, x22
    adrp x2, s_head
    add x2, x2, :lo12:s_head
    mov w3, #4
    call str_eq
    cbz w8, es_doc_get_prop.dg_rs
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    mov w3, #0
es_doc_get_prop.dgh_l:
    ldr w15, [x4, #32]    // cmp ecx, [r8 + DOC_NODE_COUNT]
    cmp w3, w15
    b.hs es_doc_get_prop.dge_0
    mov x8, x3
    lsl x8, x8, #7
    add x16, x5, x8    // cmp dword [r9 + rax + NODE_TAG_ID], TAG_HEAD
    ldr w14, [x16, #4]
    cmp w14, #2
    b.eq es_doc_get_prop.dge_f
    add w3, w3, #1
    b es_doc_get_prop.dgh_l
es_doc_get_prop.dg_rs:
    mov x0, x21
    mov x1, x22
    adrp x2, s_readyState
    add x2, x2, :lo12:s_readyState
    mov w3, #10
    call str_eq
    cbz w8, es_doc_get_prop.dg_dv
    mov w14, #2    // mov dword [r14 + VAL_TYPE], JVT_STR
    str w14, [x23]
    adrp x8, s_complete
    add x8, x8, :lo12:s_complete
    str x8, [x23, #8]    // mov [r14 + VAL_DATA], rax
    mov x14, #8    // mov qword [r14 + VAL_LEN], 8
    str x14, [x23, #16]
    b es_doc_get_prop.hit
es_doc_get_prop.dg_dv:
    mov x0, x21
    mov x1, x22
    adrp x2, s_defaultView
    add x2, x2, :lo12:s_defaultView
    mov w3, #11
    call str_eq
    cbz w8, es_doc_get_prop.dg_loc
    mov w14, #8    // mov dword [r14 + VAL_TYPE], JVT_HOBJ
    str w14, [x23]
    ldr w8, [x19, #372]    // mov eax, [rbx + VM_WINDOW_OBJ]
    str x8, [x23, #8]    // mov [r14 + VAL_DATA], rax
    b es_doc_get_prop.hit
es_doc_get_prop.dg_loc:
    mov x0, x21
    mov x1, x22
    adrp x2, s_location
    add x2, x2, :lo12:s_location
    mov w3, #8
    call str_eq
    cbz w8, es_doc_get_prop.dg_ae
    mov w14, #6    // mov dword [r14 + VAL_TYPE], JVT_OBJ
    str w14, [x23]
    mov x14, #61    // mov qword [r14 + VAL_DATA], OBJ_LOCATION_NS
    str x14, [x23, #8]
    b es_doc_get_prop.hit
es_doc_get_prop.dg_ae:
    mov x0, x21
    mov x1, x22
    adrp x2, s_activeElement
    add x2, x2, :lo12:s_activeElement
    mov w3, #13
    call str_eq
    cbz w8, es_doc_get_prop.dg_exp
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr w8, [x4, #68]    // mov eax, [r8 + DOC_BODY_NODE]
    cmp w8, #0
    b.mi es_doc_get_prop.dg_null
    mov w14, #4    // mov dword [r14 + VAL_TYPE], JVT_NODE
    str w14, [x23]
    str x8, [x23, #8]    // mov [r14 + VAL_DATA], rax
    b es_doc_get_prop.hit
es_doc_get_prop.dg_null:
    mov x0, x23
    call val_set_js_null
    b es_doc_get_prop.hit
es_doc_get_prop.dg_exp:
// Fallback to document expando HOBJ (React 18 / htmx attach properties to document!)
    mov x0, x19
    ldr w1, [x19, #464]    // mov esi, [rbx + VM_DOC_OBJ]
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call vm_hobj_get
    cbnz w8, es_doc_get_prop.hit
    mov w8, #0
    b es_doc_get_prop.ret
es_doc_get_prop.hit:
    mov w8, #1
es_doc_get_prop.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// es_doc_method(rdi=vm, rsi=pf, rdx=out_val) -> eax=1/0
// Handles createTextNode, createComment, createDocumentFragment, createElementNS,
// createEvent, getElementsByTagName, getElementsByClassName, contains,
// removeEventListener, dispatchEvent
es_doc_method:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]

// createTextNode(s)
    mov x0, x23
    mov x1, x24
    adrp x2, s_createTextNode
    add x2, x2, :lo12:s_createTextNode
    mov w3, #14
    call str_eq
    cbnz w8, es_doc_method.dm_text
// createComment(s)
    mov x0, x23
    mov x1, x24
    adrp x2, s_createComment
    add x2, x2, :lo12:s_createComment
    mov w3, #13
    call str_eq
    cbnz w8, es_doc_method.dm_comment
// createDocumentFragment()
    mov x0, x23
    mov x1, x24
    adrp x2, s_createDocFrag
    add x2, x2, :lo12:s_createDocFrag
    mov w3, #22
    call str_eq
    cbnz w8, es_doc_method.dm_frag
// createElementNS(ns, tag)
    mov x0, x23
    mov x1, x24
    adrp x2, s_createElNS
    add x2, x2, :lo12:s_createElNS
    mov w3, #15
    call str_eq
    cbnz w8, es_doc_method.dm_elns
// createEvent(type)
    mov x0, x23
    mov x1, x24
    adrp x2, s_createEvent
    add x2, x2, :lo12:s_createEvent
    mov w3, #11
    call str_eq
    cbnz w8, es_doc_method.dm_crev
// getElementsByTagName(tag)
    mov x0, x23
    mov x1, x24
    adrp x2, s_getElsByTag
    add x2, x2, :lo12:s_getElsByTag
    mov w3, #20
    call str_eq
    cbnz w8, es_doc_method.dm_bytag
// getElementsByClassName(cls)
    mov x0, x23
    mov x1, x24
    adrp x2, s_getElsByCls
    add x2, x2, :lo12:s_getElsByCls
    mov w3, #22
    call str_eq
    cbnz w8, es_doc_method.dm_bycls
// document.removeEventListener(type, fn, opts)
    mov x0, x23
    mov x1, x24
    adrp x2, s_removeEvLst
    add x2, x2, :lo12:s_removeEvLst
    mov w3, #19
    call str_eq
    cbnz w8, es_doc_method.dm_remlst
// document.dispatchEvent(ev)
    mov x0, x23
    mov x1, x24
    adrp x2, s_dispatchEvent
    add x2, x2, :lo12:s_dispatchEvent
    mov w3, #13
    call str_eq
    cbnz w8, es_doc_method.dm_disp
// document.contains(node)
    mov x0, x23
    mov x1, x24
    adrp x2, s_contains
    add x2, x2, :lo12:s_contains
    mov w3, #8
    call str_eq
    cbz w8, es_doc_method.miss
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_doc_method.dm_cb
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NODE
    cmp w14, #4
    cset w12, eq
    bfi x8, x12, #0, #8
es_doc_method.dm_cb:
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_doc_method.handled

es_doc_method.dm_text:
    mov w23, #2    // mov r14d, NODE_TEXT
    b es_doc_method.dm_tc
es_doc_method.dm_comment:
    mov w23, #4    // mov r14d, NODE_COMMENT
es_doc_method.dm_tc:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w23
    mov w2, #0
    call dom_create_node
    cmp x8, #0
    b.mi es_doc_method.handled
    mov x24, x8
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_doc_method.dm_tret
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    mov x0, x4    // lea rdi, [r8 + DOC_ARENA]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call arena_strdup
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    mov x3, x24
    lsl x3, x3, #7
    add x16, x5, x3    // mov [r9 + rcx + NODE_TEXT_PTR], rax
    str x8, [x16, #24]
    ldr w8, [x28, #8]
    add x16, x5, x3    // mov [r9 + rcx + NODE_TEXT_LEN], eax
    str w8, [x16, #32]
es_doc_method.dm_tret:
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    b es_doc_method.handled

es_doc_method.dm_frag:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, #5    // mov esi, NODE_FRAGMENT
    mov w2, #0
    call dom_create_node
    cmp x8, #0
    b.mi es_doc_method.handled
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_doc_method.handled

es_doc_method.dm_elns:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_doc_method.handled
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call dom_tag_from_name
    mov w2, w8
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, #1    // mov esi, NODE_ELEMENT
    call dom_create_node
    cmp x8, #0
    b.mi es_doc_method.handled
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_doc_method.handled

es_doc_method.dm_crev:
    mov x0, x19
    call vm_hobj_new
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_EVENT
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x200000
    str w14, [x16, #4]
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_doc_method.handled

es_doc_method.dm_bytag:
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #16]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_doc_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call dom_tag_from_name
    mov w23, w8
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr w24, [x4, #32]    // mov r15d, [r8 + DOC_NODE_COUNT]
    mov w3, #0
es_doc_method.dbt_l:
    cmp w3, w24
    b.hs es_doc_method.handled
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    mov x8, x3
    lsl x8, x8, #7
    ldr w14, [x5, x8]    // cmp dword [r9 + rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne es_doc_method.dbt_n
    add x16, x5, x8    // cmp [r9 + rax + NODE_TAG_ID], r14d
    ldr w14, [x16, #4]
    cmp w14, w23
    b.ne es_doc_method.dbt_n
    str x3, [x28, #-8]!
    sub x28, x28, #32
    mov w14, #4    // mov dword [rsp + VAL_TYPE], JVT_NODE
    str w14, [x28]
    str x3, [x28, #8]    // mov [rsp + VAL_DATA], rcx
    mov x0, x19
    ldr w1, [x28, #56]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    ldr x3, [x28], #8
es_doc_method.dbt_n:
    add w3, w3, #1
    b es_doc_method.dbt_l

es_doc_method.dm_bycls:
// Delegate via querySelectorAll(".cls")
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #16]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_doc_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov w14, #46    // mov byte [r12 + PF_SCRATCH], '.'
    strb w14, [x21, #520]
    ldr x2, [x28, #8]
    cmp x2, #250
    b.ls es_doc_method.dbc_l
    mov w2, #250
es_doc_method.dbc_l:
    add x0, x21, #521    // lea rdi, [r12 + PF_SCRATCH + 1]
    ldr x1, [x28]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x2, x2, #1
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    add x1, x21, #520    // lea rsi, [r12 + PF_SCRATCH]
    add x3, x21, #776    // lea rcx, [r12 + PF_SCRATCH + 256]
    mov w4, #180
    call dom_query_selector_all
    mov x23, x8
    mov w3, #0
es_doc_method.dbc_p:
    cmp x3, x23
    b.hs es_doc_method.handled
    str x3, [x28, #-8]!
    add x16, x21, x3, lsl #2    // mov eax, [r12 + PF_SCRATCH + 256 + rcx*4]
    ldr w8, [x16, #776]
    sub x28, x28, #32
    mov w14, #4    // mov dword [rsp + VAL_TYPE], JVT_NODE
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    ldr w1, [x28, #56]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_doc_method.dbc_p

es_doc_method.dm_remlst:
    mov x0, x19
    mov w1, #-1    // document
    mov x2, x21
    call es_remove_ev_listener
    b es_doc_method.handled

es_doc_method.dm_disp:
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_doc_method.handled
    mov x0, x19
    mov w1, #-1
    mov x2, x21    // lea rdx, [r12 + PF_ARGS]
    call es_dispatch_event
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

es_doc_method.handled:
    mov w8, #1
    b es_doc_method.ret
es_doc_method.miss:
    mov w8, #0
es_doc_method.ret:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// es_dom_get_prop(rdi=vm, esi=node_idx, rdx=name_ptr, rcx=name_len, r8=out_val) -> eax=1/0
// Handles ALL standard DOM node properties + expando property fallback!
// ============================================================================
es_dom_get_prop:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov w21, w1    // node_idx
    mov x22, x2    // name_ptr
    mov x23, x3    // name_len
    mov x24, x4    // out_val

    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr w15, [x4, #32]    // cmp r12d, [r8 + DOC_NODE_COUNT]
    cmp w21, w15
    b.hs es_dom_get_prop.miss
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x8, w21
    lsl x8, x8, #7
    add x4, x5, x8    // DomNode*
    str x4, [x28]

// dataset -> OBJ_DATASET
    mov x0, x22
    mov x1, x23
    adrp x2, s_dataset
    add x2, x2, :lo12:s_dataset
    mov w3, #7
    call str_eq
    cbz w8, es_dom_get_prop.g_sr_props
    mov w14, #6    // mov dword [r15 + VAL_TYPE], JVT_OBJ
    str w14, [x24]
    str w21, [x24, #4]    // mov [r15 + VAL_EXTRA], r12d
    mov x14, #68    // mov qword [r15 + VAL_DATA], OBJ_DATASET
    str x14, [x24, #8]
    b es_dom_get_prop.hit

es_dom_get_prop.g_sr_props:
// ShadowRoot properties: shadowRoot.host & shadowRoot.mode
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w21
    call dom_get_shadow_host
    cmp w8, #0
    b.mi es_dom_get_prop.g_src_attr
    str w8, [x28, #8]    // host_idx
    mov x0, x22
    mov x1, x23
    adrp x2, s_host
    add x2, x2, :lo12:s_host
    mov w3, #4
    call str_eq
    cbz w8, es_dom_get_prop.g_sr_mode
    ldr w8, [x28, #8]
    mov w14, #4    // mov dword [r15 + VAL_TYPE], JVT_NODE
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    b es_dom_get_prop.hit
es_dom_get_prop.g_sr_mode:
    mov x0, x22
    mov x1, x23
    adrp x2, sv10_mode
    add x2, x2, :lo12:sv10_mode
    mov w3, #4
    call str_eq
    cbz w8, es_dom_get_prop.g_nt
    ldr x4, [x28]
    ldr w14, [x4, #36]    // test dword [r8 + NODE_FLAGS], 0x100
    tst w14, #0x100
    b.ne es_dom_get_prop.g_sr_closed
    adrp x8, s_open
    add x8, x8, :lo12:s_open
    mov w3, #4
    b es_dom_get_prop.g_sr_mret
es_dom_get_prop.g_sr_closed:
    adrp x8, s_closed
    add x8, x8, :lo12:s_closed
    mov w3, #6
es_dom_get_prop.g_sr_mret:
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str x3, [x24, #16]    // mov [r15 + VAL_LEN], rcx
    b es_dom_get_prop.hit

es_dom_get_prop.g_src_attr:
// el.src getter (returns "src" attribute if set on <video>/<audio>/<img>/<script>)
    mov x0, x22
    mov x1, x23
    adrp x2, sv10_src
    add x2, x2, :lo12:sv10_src
    mov w3, #3
    call str_eq
    cbz w8, es_dom_get_prop.g_nt
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w21
    adrp x2, sv10_src
    add x2, x2, :lo12:sv10_src
    mov w3, #3
    add x4, x28, #16
    add x5, x28, #24
    call dom_get_attr
    cbz w8, es_dom_get_prop.g_nt
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    ldr x8, [x28, #16]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    ldr x8, [x28, #24]
    str x8, [x24, #16]    // mov [r15 + VAL_LEN], rax
    b es_dom_get_prop.hit

es_dom_get_prop.g_nt:
// HTMLMediaElement properties on <video> / <audio>
    ldr x4, [x28]
    ldr w8, [x4, #4]    // mov eax, [r8 + NODE_TAG_ID]
    cmp w8, #46    // cmp eax, TAG_VIDEO
    b.eq es_dom_get_prop.g_media
    cmp w8, #57    // cmp eax, TAG_AUDIO
    b.ne es_dom_get_prop.g_nt_real
es_dom_get_prop.g_media:
    sub x28, x28, #64
    ldr w0, [x4, #100]    // mov edi, [r8 + NODE_IMG_INDEX]
    cmp w0, #4
    b.lo es_dom_get_prop.gm_sl
    mov w0, #0
es_dom_get_prop.gm_sl:
    mov x1, x28
    call mp4_video_get_state
    cbz w8, es_dom_get_prop.gm_chk
// Inactive slot -> zero state (paused=true)
    mov x0, x28
    mov w1, #64
    call mem_zero
es_dom_get_prop.gm_chk:
    mov x0, x22
    mov x1, x23
    adrp x2, s_currentTime_k
    add x2, x2, :lo12:s_currentTime_k
    mov w3, #11
    call str_eq
    cbz w8, es_dom_get_prop.gm_dur
    ldr w8, [x28, #12]
    scvtf d0, x8
    adrp x16, es_f64_1000
    ldr d16, [x16, :lo12:es_f64_1000]
    fdiv d0, d0, d16
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    str d0, [x24, #8]    // movsd [r15 + VAL_DATA], xmm0
    add x28, x28, #64
    b es_dom_get_prop.hit
es_dom_get_prop.gm_dur:
    mov x0, x22
    mov x1, x23
    adrp x2, s_duration_k
    add x2, x2, :lo12:s_duration_k
    mov w3, #8
    call str_eq
    cbz w8, es_dom_get_prop.gm_paused
    ldr w8, [x28, #16]
    scvtf d0, x8
    adrp x16, es_f64_1000
    ldr d16, [x16, :lo12:es_f64_1000]
    fdiv d0, d0, d16
    mov w14, #7    // mov dword [r15 + VAL_TYPE], JVT_FLOAT
    str w14, [x24]
    str d0, [x24, #8]    // movsd [r15 + VAL_DATA], xmm0
    add x28, x28, #64
    b es_dom_get_prop.hit
es_dom_get_prop.gm_paused:
    mov x0, x22
    mov x1, x23
    adrp x2, s_paused_k
    add x2, x2, :lo12:s_paused_k
    mov w3, #6
    call str_eq
    cbz w8, es_dom_get_prop.gm_muted
    mov w8, #0
    ldr w14, [x28]
    cmp w14, #0
    cset w12, eq
    bfi x8, x12, #0, #8
    mov w14, #3    // mov dword [r15 + VAL_TYPE], JVT_BOOL
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    add x28, x28, #64
    b es_dom_get_prop.hit
es_dom_get_prop.gm_muted:
    mov x0, x22
    mov x1, x23
    adrp x2, s_muted_k
    add x2, x2, :lo12:s_muted_k
    mov w3, #5
    call str_eq
    cbz w8, es_dom_get_prop.gm_ended
    mov w8, #0
    ldr w14, [x28, #4]
    cmp w14, #0
    cset w12, ne
    bfi x8, x12, #0, #8
    mov w14, #3    // mov dword [r15 + VAL_TYPE], JVT_BOOL
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    add x28, x28, #64
    b es_dom_get_prop.hit
es_dom_get_prop.gm_ended:
    mov x0, x22
    mov x1, x23
    adrp x2, s_ended_k
    add x2, x2, :lo12:s_ended_k
    mov w3, #5
    call str_eq
    cbz w8, es_dom_get_prop.gm_vw
    mov w8, #0
    ldr w14, [x28, #8]
    cmp w14, #0
    cset w12, ne
    bfi x8, x12, #0, #8
    mov w14, #3    // mov dword [r15 + VAL_TYPE], JVT_BOOL
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    add x28, x28, #64
    b es_dom_get_prop.hit
es_dom_get_prop.gm_vw:
    mov x0, x22
    mov x1, x23
    adrp x2, s_videoWidth_k
    add x2, x2, :lo12:s_videoWidth_k
    mov w3, #10
    call str_eq
    cbz w8, es_dom_get_prop.gm_vh
    ldr w8, [x28, #20]
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    add x28, x28, #64
    b es_dom_get_prop.hit
es_dom_get_prop.gm_vh:
    mov x0, x22
    mov x1, x23
    adrp x2, s_videoHeight_k
    add x2, x2, :lo12:s_videoHeight_k
    mov w3, #11
    call str_eq
    cbz w8, es_dom_get_prop.gm_done
    ldr w8, [x28, #24]
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    add x28, x28, #64
    b es_dom_get_prop.hit
es_dom_get_prop.gm_done:
    add x28, x28, #64
es_dom_get_prop.g_nt_real:
// nodeType (W3C: 1=ELEMENT, 3=TEXT, 8=COMMENT, 9=DOCUMENT, 11=FRAGMENT)
    mov x0, x22
    mov x1, x23
    adrp x2, s_nodeType
    add x2, x2, :lo12:s_nodeType
    mov w3, #8
    call str_eq
    cbz w8, es_dom_get_prop.g_nn
    ldr x4, [x28]
    ldr w8, [x4]    // mov eax, [r8 + NODE_TYPE]
    cmp w8, #1    // cmp eax, NODE_ELEMENT
    b.eq es_dom_get_prop.nt_1
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.eq es_dom_get_prop.nt_3
    cmp w8, #4    // cmp eax, NODE_COMMENT
    b.eq es_dom_get_prop.nt_8
    cmp w8, #3    // cmp eax, NODE_DOCUMENT
    b.eq es_dom_get_prop.nt_9
    cmp w8, #5    // cmp eax, NODE_FRAGMENT
    b.eq es_dom_get_prop.nt_11
    mov w8, #1
    b es_dom_get_prop.nt_s
es_dom_get_prop.nt_1:
    mov w8, #1
    b es_dom_get_prop.nt_s
es_dom_get_prop.nt_3:
    mov w8, #3
    b es_dom_get_prop.nt_s
es_dom_get_prop.nt_8:
    mov w8, #8
    b es_dom_get_prop.nt_s
es_dom_get_prop.nt_9:
    mov w8, #9
    b es_dom_get_prop.nt_s
es_dom_get_prop.nt_11:
    mov w8, #11
es_dom_get_prop.nt_s:
    mov w14, #1    // mov dword [r15 + VAL_TYPE], JVT_INT
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    b es_dom_get_prop.hit

es_dom_get_prop.g_nn:
// nodeName / tagName (UPPERCASE for elements!) / localName (lowercase)
    mov x0, x22
    mov x1, x23
    adrp x2, s_nodeName
    add x2, x2, :lo12:s_nodeName
    mov w3, #8
    call str_eq
    cbnz w8, es_dom_get_prop.do_upper_tag
    mov x0, x22
    mov x1, x23
    adrp x2, s_tagName
    add x2, x2, :lo12:s_tagName
    mov w3, #7
    call str_eq
    cbnz w8, es_dom_get_prop.do_upper_tag
    mov x0, x22
    mov x1, x23
    adrp x2, s_localName
    add x2, x2, :lo12:s_localName
    mov w3, #9
    call str_eq
    cbz w8, es_dom_get_prop.g_parent
// localName (lowercase) — preserve custom-element tag names stored on TAG_UNKNOWN!
    ldr x4, [x28]
    ldr w0, [x4, #4]    // mov edi, [r8 + NODE_TAG_ID]
    cmp w0, #56    // cmp edi, TAG_UNKNOWN
    b.ne es_dom_get_prop.ln_known
    ldr x8, [x4, #24]    // mov rax, [r8 + NODE_TEXT_PTR]
    cbz x8, es_dom_get_prop.ln_known
    ldr w3, [x4, #32]    // mov ecx, [r8 + NODE_TEXT_LEN]
    cmp w3, #0
    b.le es_dom_get_prop.ln_known
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str x3, [x24, #16]    // mov [r15 + VAL_LEN], rcx
    b es_dom_get_prop.hit
es_dom_get_prop.ln_known:
    call dom_tag_name
    mov x0, x8
    str x8, [x28, #-8]!
    call str_len
    ldr x4, [x28], #8
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    str x4, [x24, #8]    // mov [r15 + VAL_DATA], r8
    str x8, [x24, #16]    // mov [r15 + VAL_LEN], rax
    b es_dom_get_prop.hit

es_dom_get_prop.do_upper_tag:
    ldr x4, [x28]
    ldr w8, [x4]    // mov eax, [r8 + NODE_TYPE]
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.eq es_dom_get_prop.tn_text
    cmp w8, #4    // cmp eax, NODE_COMMENT
    b.eq es_dom_get_prop.tn_cmt
    cmp w8, #3    // cmp eax, NODE_DOCUMENT
    b.eq es_dom_get_prop.tn_doc
    cmp w8, #5    // cmp eax, NODE_FRAGMENT
    b.eq es_dom_get_prop.tn_frag
    ldr w0, [x4, #4]    // mov edi, [r8 + NODE_TAG_ID]
    cmp w0, #56    // cmp edi, TAG_UNKNOWN
    b.ne es_dom_get_prop.ut_known
    ldr x21, [x4, #24]    // mov r12, [r8 + NODE_TEXT_PTR]
    cbz x21, es_dom_get_prop.ut_known
    ldr w22, [x4, #32]    // mov r13d, [r8 + NODE_TEXT_LEN]
    cmp w22, #0
    b.gt es_dom_get_prop.ut_dup
es_dom_get_prop.ut_known:
    call dom_tag_name
    mov x21, x8
    mov x0, x8
    call str_len
    mov x22, x8
es_dom_get_prop.ut_dup:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_arena_strdup
    mov w3, #0
es_dom_get_prop.up_tl:
    cmp x3, x22
    b.hs es_dom_get_prop.up_td
    ldrb w14, [x8, x3]
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    cmp w14, #97
    b.lo es_dom_get_prop.up_tn
    and w14, w2, #0xff
    cmp w14, #122
    b.hi es_dom_get_prop.up_tn
    sub w14, w2, #32
    bfi x2, x14, #0, #8
    strb w2, [x8, x3]
es_dom_get_prop.up_tn:
    add x3, x3, #1
    b es_dom_get_prop.up_tl
es_dom_get_prop.up_td:
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str x22, [x24, #16]    // mov [r15 + VAL_LEN], r13
    b es_dom_get_prop.hit
es_dom_get_prop.tn_text:
    adrp x8, s_hash_text
    add x8, x8, :lo12:s_hash_text
    mov w3, #5
    b es_dom_get_prop.tn_st
es_dom_get_prop.tn_cmt:
    adrp x8, s_hash_comment
    add x8, x8, :lo12:s_hash_comment
    mov w3, #8
    b es_dom_get_prop.tn_st
es_dom_get_prop.tn_doc:
    adrp x8, s_hash_doc
    add x8, x8, :lo12:s_hash_doc
    mov w3, #9
    b es_dom_get_prop.tn_st
es_dom_get_prop.tn_frag:
    adrp x8, s_hash_frag
    add x8, x8, :lo12:s_hash_frag
    mov w3, #18
es_dom_get_prop.tn_st:
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str x3, [x24, #16]    // mov [r15 + VAL_LEN], rcx
    b es_dom_get_prop.hit

es_dom_get_prop.g_parent:
    mov x0, x22
    mov x1, x23
    adrp x2, s_parentNode
    add x2, x2, :lo12:s_parentNode
    mov w3, #10
    call str_eq
    cbnz w8, es_dom_get_prop.do_parent
    mov x0, x22
    mov x1, x23
    adrp x2, s_parentElement
    add x2, x2, :lo12:s_parentElement
    mov w3, #13
    call str_eq
    cbz w8, es_dom_get_prop.g_first
es_dom_get_prop.do_parent:
    ldr x4, [x28]
    ldr w8, [x4, #8]    // mov eax, [r8 + NODE_PARENT]
    cmp w8, #0
    b.mi es_dom_get_prop.ret_js_null
    mov w14, #4    // mov dword [r15 + VAL_TYPE], JVT_NODE
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    b es_dom_get_prop.hit

es_dom_get_prop.g_first:
    mov x0, x22
    mov x1, x23
    adrp x2, s_firstChild
    add x2, x2, :lo12:s_firstChild
    mov w3, #10
    call str_eq
    cbz w8, es_dom_get_prop.g_last
    ldr x4, [x28]
    ldr w8, [x4, #12]    // mov eax, [r8 + NODE_FIRST_CHILD]
    cmp w8, #0
    b.mi es_dom_get_prop.ret_js_null
    mov w14, #4    // mov dword [r15 + VAL_TYPE], JVT_NODE
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    b es_dom_get_prop.hit

es_dom_get_prop.g_last:
    mov x0, x22
    mov x1, x23
    adrp x2, s_lastChild
    add x2, x2, :lo12:s_lastChild
    mov w3, #9
    call str_eq
    cbz w8, es_dom_get_prop.g_next
    ldr x4, [x28]
    ldr w8, [x4, #16]    // mov eax, [r8 + NODE_LAST_CHILD]
    cmp w8, #0
    b.mi es_dom_get_prop.ret_js_null
    mov w14, #4    // mov dword [r15 + VAL_TYPE], JVT_NODE
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    b es_dom_get_prop.hit

es_dom_get_prop.g_next:
    mov x0, x22
    mov x1, x23
    adrp x2, s_nextSibling
    add x2, x2, :lo12:s_nextSibling
    mov w3, #11
    call str_eq
    cbz w8, es_dom_get_prop.g_prev
    ldr x4, [x28]
    ldr w8, [x4, #20]    // mov eax, [r8 + NODE_NEXT_SIBLING]
    cmp w8, #0
    b.mi es_dom_get_prop.ret_js_null
    mov w14, #4    // mov dword [r15 + VAL_TYPE], JVT_NODE
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    b es_dom_get_prop.hit

es_dom_get_prop.g_prev:
    mov x0, x22
    mov x1, x23
    adrp x2, s_prevSibling
    add x2, x2, :lo12:s_prevSibling
    mov w3, #15
    call str_eq
    cbz w8, es_dom_get_prop.g_cns
    ldr x4, [x28]
    ldr w8, [x4, #8]    // mov eax, [r8 + NODE_PARENT]
    cmp w8, #0
    b.mi es_dom_get_prop.ret_js_null
    ldr x5, [x19]    // mov r9, [rbx + VM_DOC]
    ldr x9, [x5, #24]    // mov r10, [r9 + DOC_NODES_PTR]
    lsl x8, x8, #7
    add x16, x9, x8    // mov ecx, [r10 + rax + NODE_FIRST_CHILD]
    ldr w3, [x16, #12]
    mov w2, #-1
es_dom_get_prop.gp_l:
    cmp w3, #0
    b.mi es_dom_get_prop.ret_js_null
    cmp w3, w21
    b.eq es_dom_get_prop.gp_f
    mov w2, w3
    sxtw x8, w3
    lsl x8, x8, #7
    add x16, x9, x8    // mov ecx, [r10 + rax + NODE_NEXT_SIBLING]
    ldr w3, [x16, #20]
    b es_dom_get_prop.gp_l
es_dom_get_prop.gp_f:
    cmp w2, #0
    b.mi es_dom_get_prop.ret_js_null
    mov w14, #4    // mov dword [r15 + VAL_TYPE], JVT_NODE
    str w14, [x24]
    str x2, [x24, #8]    // mov [r15 + VAL_DATA], rdx
    b es_dom_get_prop.hit

es_dom_get_prop.g_cns:
// childNodes (all children) / children (elements only)
    mov x0, x22
    mov x1, x23
    adrp x2, s_childNodes
    add x2, x2, :lo12:s_childNodes
    mov w3, #10
    call str_eq
    cbnz w8, es_dom_get_prop.do_cns_all
    mov x0, x22
    mov x1, x23
    adrp x2, s_children
    add x2, x2, :lo12:s_children
    mov w3, #8
    call str_eq
    cbz w8, es_dom_get_prop.g_nval
    mov w14, #1    // elements only
    str w14, [x28, #8]
    b es_dom_get_prop.do_cns
es_dom_get_prop.do_cns_all:
    str wzr, [x28, #8]
es_dom_get_prop.do_cns:
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #12]
    mov w14, #9    // mov dword [r15 + VAL_TYPE], JVT_ARR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    ldr x4, [x28]
    ldr w3, [x4, #12]    // mov ecx, [r8 + NODE_FIRST_CHILD]
es_dom_get_prop.cn_l:
    cmp w3, #0
    b.mi es_dom_get_prop.hit
    ldr x5, [x19]    // mov r9, [rbx + VM_DOC]
    ldr x9, [x5, #24]    // mov r10, [r9 + DOC_NODES_PTR]
    sxtw x8, w3
    lsl x8, x8, #7
    add x16, x9, x8    // mov edx, [r10 + rax + NODE_NEXT_SIBLING]
    ldr w2, [x16, #20]
    ldr w14, [x28, #8]
    cbz w14, es_dom_get_prop.cn_push
    ldr w14, [x9, x8]    // cmp dword [r10 + rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne es_dom_get_prop.cn_next
es_dom_get_prop.cn_push:
    str x2, [x28, #-8]!
    sub x28, x28, #32
    mov w14, #4    // mov dword [rsp + VAL_TYPE], JVT_NODE
    str w14, [x28]
    str x3, [x28, #8]    // mov [rsp + VAL_DATA], rcx
    mov x0, x19
    ldr w1, [x28, #52]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    ldr x2, [x28], #8
es_dom_get_prop.cn_next:
    mov w3, w2
    b es_dom_get_prop.cn_l

es_dom_get_prop.g_nval:
// nodeValue / data (for Text & Comment nodes)
    mov x0, x22
    mov x1, x23
    adrp x2, s_nodeValue
    add x2, x2, :lo12:s_nodeValue
    mov w3, #9
    call str_eq
    cbnz w8, es_dom_get_prop.do_nval
    mov x0, x22
    mov x1, x23
    adrp x2, s_data
    add x2, x2, :lo12:s_data
    mov w3, #4
    call str_eq
    cbz w8, es_dom_get_prop.g_outer
es_dom_get_prop.do_nval:
    ldr x4, [x28]
    ldr w8, [x4]    // mov eax, [r8 + NODE_TYPE]
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.eq es_dom_get_prop.nv_tx
    cmp w8, #4    // cmp eax, NODE_COMMENT
    b.ne es_dom_get_prop.ret_js_null
es_dom_get_prop.nv_tx:
    ldr x8, [x4, #24]    // mov rax, [r8 + NODE_TEXT_PTR]
    cbnz x8, es_dom_get_prop.nv_ok
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
es_dom_get_prop.nv_ok:
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    ldr w8, [x4, #32]    // mov eax, [r8 + NODE_TEXT_LEN]
    str x8, [x24, #16]    // mov [r15 + VAL_LEN], rax
    b es_dom_get_prop.hit

es_dom_get_prop.g_outer:
    mov x0, x22
    mov x1, x23
    adrp x2, s_outerHTML
    add x2, x2, :lo12:s_outerHTML
    mov w3, #9
    call str_eq
    cbz w8, es_dom_get_prop.g_nsuri
    sub x28, x28, #1024
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w21
    mov x2, x28
    mov w3, #1020
    call dom_get_outer_html
    mov x0, x19
    mov x1, x28
    mov x2, x8
    str x8, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    add x28, x28, #1024
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    str x3, [x24, #16]    // mov [r15 + VAL_LEN], rcx
    b es_dom_get_prop.hit

es_dom_get_prop.g_nsuri:
    mov x0, x22
    mov x1, x23
    adrp x2, s_namespaceURI
    add x2, x2, :lo12:s_namespaceURI
    mov w3, #12
    call str_eq
    cbz w8, es_dom_get_prop.g_owndoc
    mov w14, #2    // mov dword [r15 + VAL_TYPE], JVT_STR
    str w14, [x24]
    adrp x8, s_xhtml_ns
    add x8, x8, :lo12:s_xhtml_ns
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    mov x14, #28    // mov qword [r15 + VAL_LEN], 28
    str x14, [x24, #16]
    b es_dom_get_prop.hit

es_dom_get_prop.g_owndoc:
    mov x0, x22
    mov x1, x23
    adrp x2, s_ownerDocument
    add x2, x2, :lo12:s_ownerDocument
    mov w3, #13
    call str_eq
    cbz w8, es_dom_get_prop.g_content
    mov w14, #6    // mov dword [r15 + VAL_TYPE], JVT_OBJ
    str w14, [x24]
    mov x14, #1    // mov qword [r15 + VAL_DATA], OBJ_DOCUMENT
    str x14, [x24, #8]
    b es_dom_get_prop.hit

es_dom_get_prop.g_content:
// <template>.content -> self (fragment/container node); parsedDoc.body -> self if NODE_FRAGMENT
    mov x0, x22
    mov x1, x23
    adrp x2, s_content
    add x2, x2, :lo12:s_content
    mov w3, #7
    call str_eq
    cbnz w8, es_dom_get_prop.gc_self
    mov x0, x22
    mov x1, x23
    adrp x2, s_body
    add x2, x2, :lo12:s_body
    mov w3, #4
    call str_eq
    cbz w8, es_dom_get_prop.g_attrs
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x8, w21
    lsl x8, x8, #7
    ldr w14, [x5, x8]    // cmp dword [r9 + rax + NODE_TYPE], NODE_FRAGMENT
    cmp w14, #5
    b.ne es_dom_get_prop.g_attrs
es_dom_get_prop.gc_self:
    mov w14, #4    // mov dword [r15 + VAL_TYPE], JVT_NODE
    str w14, [x24]
    str x21, [x24, #8]    // mov [r15 + VAL_DATA], r12
    b es_dom_get_prop.hit

es_dom_get_prop.g_attrs:
    mov x0, x22
    mov x1, x23
    adrp x2, s_attributes
    add x2, x2, :lo12:s_attributes
    mov w3, #10
    call str_eq
    cbz w8, es_dom_get_prop.g_expando
// Build Array of {name, value} HOBJs for all attributes on node r12d
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28]    // arr_id
    mov w14, #9    // mov dword [r15 + VAL_TYPE], JVT_ARR
    str w14, [x24]
    str x8, [x24, #8]    // mov [r15 + VAL_DATA], rax
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x8, w21
    lsl x8, x8, #7
    add x16, x5, x8    // mov eax, [r9 + rax + NODE_FIRST_ATTR]
    ldr w8, [x16, #40]
es_dom_get_prop.ga_l:
    cmp w8, #0
    b.mi es_dom_get_prop.hit
    str w8, [x28, #4]    // cur attr idx
    mov x0, x19
    call vm_hobj_new
    str w8, [x28, #8]    // attr hobj
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #40]    // mov r9, [r8 + DOC_ATTRS_PTR]
    ldrsw x3, [x28, #4]
    lsl x3, x3, #5    // * ATTR_SIZE (32)
    add x16, x5, x3    // mov eax, [r9 + rcx + ATTR_NEXT]
    ldr w8, [x16, #12]
    str w8, [x28, #12]    // next attr idx
    sub x28, x28, #32
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    ldr x8, [x5, x3]    // mov rax, [r9 + rcx + ATTR_NAME_PTR]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    add x16, x5, x3    // mov eax, [r9 + rcx + ATTR_NAME_LEN]
    ldr w8, [x16, #8]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    stp x3, x5, [x28, #-16]!
    mov x0, x19
    ldr w1, [x28, #56]
    adrp x2, s_name
    add x2, x2, :lo12:s_name
    mov w3, #4
    add x4, x28, #16
    call vm_hobj_set
    ldp x3, x5, [x28], #16
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    add x16, x5, x3    // mov rax, [r9 + rcx + ATTR_VAL_PTR]
    ldr x8, [x16, #16]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    add x16, x5, x3    // mov eax, [r9 + rcx + ATTR_VAL_LEN]
    ldr w8, [x16, #24]
    str x8, [x28, #16]    // mov [rsp + VAL_LEN], rax
    mov x0, x19
    ldr w1, [x28, #40]
    adrp x2, s_value
    add x2, x2, :lo12:s_value
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    ldr w8, [x28, #40]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    ldr w1, [x28, #32]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
    ldr w8, [x28, #12]
    b es_dom_get_prop.ga_l

es_dom_get_prop.g_expando:
// Check node's expando HOBJ (CRITICAL for Preact __k/_listeners, React __reactFiber$, htmx!)
    mov x0, x19
    mov w1, w21
    call vm_get_node_expando
    cmp w8, #0
    b.mi es_dom_get_prop.g_on_chk
    mov x0, x19
    mov w1, w8
    mov x2, x22
    mov x3, x23
    mov x4, x24
    call vm_hobj_get
    cbnz w8, es_dom_get_prop.hit
es_dom_get_prop.g_on_chk:
// Standard DOM on* event handler properties exist on Element (returns null if unset),
// so `"onclick" in el` evaluates to true (CRITICAL for Preact!).
    cmp x23, #4
    b.lo es_dom_get_prop.g_dom_mchk
    ldrh w14, [x22]
    mov w13, #28271
    cmp w14, w13
    b.ne es_dom_get_prop.g_dom_mchk
    mov x0, x24
    call val_set_js_null
    b es_dom_get_prop.hit
es_dom_get_prop.g_dom_mchk:
// Feature detection for DOM methods as properties (CRITICAL for htmx: `!!e.hasAttribute`, `if(e.querySelectorAll)`, `if(e.closest)`)
    mov x0, x22
    mov x1, x23
    adrp x2, s_hasAttribute
    add x2, x2, :lo12:s_hasAttribute
    mov w3, #12
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_getAttribute
    add x2, x2, :lo12:s_getAttribute
    mov w3, #12
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_setAttribute
    add x2, x2, :lo12:s_setAttribute
    mov w3, #12
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_removeAttribute
    add x2, x2, :lo12:s_removeAttribute
    mov w3, #15
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_querySelectorAll
    add x2, x2, :lo12:s_querySelectorAll
    mov w3, #16
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_querySelector
    add x2, x2, :lo12:s_querySelector
    mov w3, #13
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_closest
    add x2, x2, :lo12:s_closest
    mov w3, #7
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_matches
    add x2, x2, :lo12:s_matches
    mov w3, #7
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_addEventListener
    add x2, x2, :lo12:s_addEventListener
    mov w3, #16
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_removeEvLst
    add x2, x2, :lo12:s_removeEvLst
    mov w3, #19
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_dispatchEvent
    add x2, x2, :lo12:s_dispatchEvent
    mov w3, #13
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_appendChild
    add x2, x2, :lo12:s_appendChild
    mov w3, #11
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_removeChild
    add x2, x2, :lo12:s_removeChild
    mov w3, #11
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_insertBefore
    add x2, x2, :lo12:s_insertBefore
    mov w3, #12
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_replaceChild
    add x2, x2, :lo12:s_replaceChild
    mov w3, #12
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_cloneNode
    add x2, x2, :lo12:s_cloneNode
    mov w3, #9
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_contains
    add x2, x2, :lo12:s_contains
    mov w3, #8
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_getRootNode
    add x2, x2, :lo12:s_getRootNode
    mov w3, #11
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_getBCR
    add x2, x2, :lo12:s_getBCR
    mov w3, #21
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    mov x0, x22
    mov x1, x23
    adrp x2, s_click
    add x2, x2, :lo12:s_click
    mov w3, #5
    call str_eq
    cbnz w8, es_dom_get_prop.g_ret_dmfn
    b es_dom_get_prop.miss
es_dom_get_prop.g_ret_dmfn:
    mov w14, #18    // mov dword [r15 + VAL_TYPE], JVT_NATIVE_FN
    str w14, [x24]
    mov x14, #31    // mov qword [r15 + VAL_DATA], NFN_IDB_NOOP
    str x14, [x24, #8]
    str xzr, [x24, #16]    // mov qword [r15 + VAL_LEN], 0
    b es_dom_get_prop.hit

es_dom_get_prop.ret_js_null:
    mov x0, x24
    call val_set_js_null
es_dom_get_prop.hit:
    mov w8, #1
    b es_dom_get_prop.ret
es_dom_get_prop.miss:
    mov w8, #0
es_dom_get_prop.ret:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_dom_set_prop(rdi=vm, esi=node_idx, rdx=name_ptr, rcx=name_len, r8=val_ptr) -> eax=1/0
// Handles nodeValue/data (CRITICAL for React & Preact text updates!), innerText,
// checked/disabled/type, and falls back to node expando HOBJ for ANY custom prop!
// ============================================================================
es_dom_set_prop:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov x23, x3
    mov x24, x4

// nodeValue / data
    mov x0, x22
    mov x1, x23
    adrp x2, s_nodeValue
    add x2, x2, :lo12:s_nodeValue
    mov w3, #9
    call str_eq
    cbnz w8, es_dom_set_prop.set_nval
    mov x0, x22
    mov x1, x23
    adrp x2, s_data
    add x2, x2, :lo12:s_data
    mov w3, #4
    call str_eq
    cbz w8, es_dom_set_prop.chk_it
es_dom_set_prop.set_nval:
    mov x0, x19
    mov x1, x24
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    mov x0, x4    // lea rdi, [r8 + DOC_ARENA]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call arena_strdup
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x5, x3    // mov [r9 + rcx + NODE_TEXT_PTR], rax
    str x8, [x16, #24]
    ldr w8, [x28, #8]
    add x16, x5, x3    // mov [r9 + rcx + NODE_TEXT_LEN], eax
    str w8, [x16, #32]
    mov w14, #1    // mov dword [r8 + DOC_DIRTY], 1
    str w14, [x4, #132]
    b es_dom_set_prop.hit

es_dom_set_prop.chk_it:
    mov x0, x22
    mov x1, x23
    adrp x2, s_innerText
    add x2, x2, :lo12:s_innerText
    mov w3, #9
    call str_eq
    cbz w8, es_dom_set_prop.chk_src_set
    mov x0, x19
    mov x1, x24
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w21
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call dom_set_text_content
    b es_dom_set_prop.hit

es_dom_set_prop.chk_src_set:
// el.src = url -> sets "src" attribute & binds MSE if "blob:assemblium/<id>"!
    mov x0, x22
    mov x1, x23
    adrp x2, sv10_src
    add x2, x2, :lo12:sv10_src
    mov w3, #3
    call str_eq
    cbz w8, es_dom_set_prop.set_expando
    mov x0, x19
    mov x1, x24
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w21
    adrp x2, sv10_src
    add x2, x2, :lo12:sv10_src
    mov w3, #3
    ldr x4, [x28]
    ldr x5, [x28, #8]
    call dom_set_attr
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    mov x0, x19
    mov w1, w21
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call es_mse_on_video_src
    b es_dom_set_prop.hit

es_dom_set_prop.set_expando:
// HTMLMediaElement setters on <video> / <audio>: currentTime, muted
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr w15, [x4, #32]    // cmp r12d, [r8 + DOC_NODE_COUNT]
    cmp w21, w15
    b.hs es_dom_set_prop.set_expando_real
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x8, w21
    lsl x8, x8, #7
    add x4, x5, x8
    ldr w8, [x4, #4]    // mov eax, [r8 + NODE_TAG_ID]
    cmp w8, #46    // cmp eax, TAG_VIDEO
    b.eq es_dom_set_prop.sm_chk
    cmp w8, #57    // cmp eax, TAG_AUDIO
    b.ne es_dom_set_prop.set_expando_real
es_dom_set_prop.sm_chk:
    str x4, [x28, #16]
    mov x0, x22
    mov x1, x23
    adrp x2, s_currentTime_k
    add x2, x2, :lo12:s_currentTime_k
    mov w3, #11
    call str_eq
    cbz w8, es_dom_set_prop.sm_muted
    mov x0, x24
    call val_to_f64
    adrp x16, es_f64_1000
    ldr d16, [x16, :lo12:es_f64_1000]
    fmul d0, d0, d16
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w2, d0
    tbnz w12, #31, .Lt6
    mov w2, #0x80000000
.Lt6:
    ldr x4, [x28, #16]
    ldr w0, [x4, #100]    // mov edi, [r8 + NODE_IMG_INDEX]
    cmp w0, #4
    b.lo es_dom_set_prop.sm_sk
    mov w0, #0
es_dom_set_prop.sm_sk:
    mov w1, #3    // cmd=3 seek
    call mp4_video_control
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    mov w14, #1    // mov dword [r8 + DOC_DIRTY], 1
    str w14, [x4, #132]
    b es_dom_set_prop.hit
es_dom_set_prop.sm_muted:
    mov x0, x22
    mov x1, x23
    adrp x2, s_muted_k
    add x2, x2, :lo12:s_muted_k
    mov w3, #5
    call str_eq
    cbz w8, es_dom_set_prop.set_expando_real
    mov x0, x24
    call val_is_truthy
    mov w2, w8
    ldr x4, [x28, #16]
    ldr w0, [x4, #100]    // mov edi, [r8 + NODE_IMG_INDEX]
    cmp w0, #4
    b.lo es_dom_set_prop.sm_mt
    mov w0, #0
es_dom_set_prop.sm_mt:
    mov w1, #5    // cmd=5 set mute
    call mp4_video_control
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    mov w14, #1    // mov dword [r8 + DOC_DIRTY], 1
    str w14, [x4, #132]
    b es_dom_set_prop.hit

es_dom_set_prop.set_expando_real:
// Store arbitrary property in node's expando HOBJ!
    mov x0, x19
    mov w1, w21
    call vm_get_node_expando
    cmp w8, #0
    b.mi es_dom_set_prop.hit
    mov x0, x19
    mov w1, w8
    mov x2, x22
    mov x3, x23
    mov x4, x24
    call vm_hobj_set
// If setting el.onclick = fn, also mark node NFLAG_HAS_CLICK so GUI/click hits work!
    mov x0, x22
    mov x1, x23
    adrp x2, s_onclick
    add x2, x2, :lo12:s_onclick
    mov w3, #7
    call str_eq
    cbz w8, es_dom_set_prop.hit
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x5, x3    // or dword [r9 + rcx + NODE_FLAGS], NFLAG_HAS_CLICK
    ldr w14, [x16, #36]
    orr w14, w14, #0x4
    str w14, [x16, #36]
es_dom_set_prop.hit:
    mov w8, #1
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// es_dom_method(rdi=vm, rsi=pf, rdx=out_val) -> eax=1/0
// Handles insertBefore, replaceChild, cloneNode, remove, contains,
// removeAttribute, hasAttribute, setAttributeNS, removeAttributeNS,
// removeEventListener, dispatchEvent, matches, closest, getBoundingClientRect,
// querySelectorAll, getElementsByTagName, click, focus, blur
// ============================================================================
es_dom_method:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #48
    mov x19, x0
    mov x21, x1
    mov x22, x2
    ldr x23, [x21, #432]    // mov r14, [r12 + PF_MPTR]
    ldr x24, [x21, #440]    // mov r15, [r12 + PF_MLEN]
    ldr w8, [x21, #392]    // mov eax, [r12 + PF_OBJ + VAL_DATA]
    str w8, [x28, #32]    // node_idx

// insertBefore(newNode, refNode)
    mov x0, x23
    mov x1, x24
    adrp x2, s_insertBefore
    add x2, x2, :lo12:s_insertBefore
    mov w3, #12
    call str_eq
    cbz w8, es_dom_method.dm_repl
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne es_dom_method.handled
    mov w3, #-1
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_dom_method.dib_go
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne es_dom_method.dib_go
    ldr w3, [x21, #32]    // mov ecx, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
es_dom_method.dib_go:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr w1, [x28, #32]
    ldr w2, [x21, #8]    // mov edx, [r12 + PF_ARGS + VAL_DATA]
    call dom_insert_before_raw
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    call es_ce_on_connect
    mov x0, x22
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    call val_copy
    b es_dom_method.handled

es_dom_method.dm_repl:
// replaceChild(newNode, oldNode)
    mov x0, x23
    mov x1, x24
    adrp x2, s_replaceChild
    add x2, x2, :lo12:s_replaceChild
    mov w3, #12
    call str_eq
    cbz w8, es_dom_method.dm_clone
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_dom_method.handled
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne es_dom_method.handled
    ldr w14, [x21, #24]    // cmp dword [r12 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne es_dom_method.handled
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr w1, [x28, #32]
    ldr w2, [x21, #8]    // mov edx, [r12 + PF_ARGS + VAL_DATA]
    ldr w3, [x21, #32]    // mov ecx, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    call dom_insert_before_raw
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr w1, [x28, #32]
    ldr w2, [x21, #32]    // mov edx, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    call dom_remove_child
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + PF_ARGS + VAL_DATA]
    call es_ce_on_connect
    mov x0, x19
    ldr w1, [x21, #32]    // mov esi, [r12 + PF_ARGS + VAL_SIZE + VAL_DATA]
    call es_ce_on_disconnect
    mov x0, x22
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    call val_copy
    b es_dom_method.handled

es_dom_method.dm_clone:
    mov x0, x23
    mov x1, x24
    adrp x2, s_cloneNode
    add x2, x2, :lo12:s_cloneNode
    mov w3, #9
    call str_eq
    cbz w8, es_dom_method.dm_rem
    mov w2, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.dcl_go
    mov x0, x21    // lea rdi, [r12 + PF_ARGS]
    call val_is_truthy
    mov w2, w8
es_dom_method.dcl_go:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr w1, [x28, #32]
    call dom_clone_node_rec
    cmp w8, #0
    b.mi es_dom_method.handled
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_dom_method.handled

es_dom_method.dm_rem:
    mov x0, x23
    mov x1, x24
    adrp x2, s_remove
    add x2, x2, :lo12:s_remove
    mov w3, #6
    call str_eq
    cbz w8, es_dom_method.dm_cont
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    ldrsw x3, [x28, #32]
    lsl x3, x3, #7
    add x16, x5, x3    // mov esi, [r9 + rcx + NODE_PARENT]
    ldr w1, [x16, #8]
    cmp w1, #0
    b.mi es_dom_method.handled
    mov x0, x4
    ldr w2, [x28, #32]
    call dom_remove_child
    mov x0, x19
    ldr w1, [x28, #32]
    call es_ce_on_disconnect
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b es_dom_method.handled

es_dom_method.dm_cont:
    mov x0, x23
    mov x1, x24
    adrp x2, s_contains
    add x2, x2, :lo12:s_contains
    mov w3, #8
    call str_eq
    cbz w8, es_dom_method.dm_remattr
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.dco_b
    ldr w14, [x21]    // cmp dword [r12 + PF_ARGS + VAL_TYPE], JVT_NODE
    cmp w14, #4
    b.ne es_dom_method.dco_b
    ldr w3, [x21, #8]    // mov ecx, [r12 + PF_ARGS + VAL_DATA]
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
es_dom_method.dco_l:
    cmp w3, #0
    b.mi es_dom_method.dco_b
    ldr w15, [x28, #32]
    cmp w3, w15
    b.eq es_dom_method.dco_y
    sxtw x2, w3
    lsl x2, x2, #7
    add x16, x5, x2    // mov ecx, [r9 + rdx + NODE_PARENT]
    ldr w3, [x16, #8]
    b es_dom_method.dco_l
es_dom_method.dco_y:
    mov w8, #1
es_dom_method.dco_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_dom_method.handled

es_dom_method.dm_remattr:
    mov x0, x23
    mov x1, x24
    adrp x2, s_removeAttribute
    add x2, x2, :lo12:s_removeAttribute
    mov w3, #15
    call str_eq
    cbz w8, es_dom_method.dm_hasattr
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
// Unlink matching DomAttr from node's attr chain
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    ldr x9, [x4, #40]    // mov r10, [r8 + DOC_ATTRS_PTR]
    ldrsw x8, [x28, #32]
    lsl x8, x8, #7
    add x10, x5, x8    // lea r11, [r9 + rax + NODE_FIRST_ATTR]
    add x10, x10, #40
es_dom_method.dra_l:
    ldr w3, [x10]
    cmp w3, #0
    b.mi es_dom_method.handled
    sxtw x2, w3
    lsl x2, x2, #5
    stp x10, x9, [x28, #-16]!
    str x2, [x28, #-8]!
    ldr x0, [x9, x2]    // mov rdi, [r10 + rdx + ATTR_NAME_PTR]
    add x16, x9, x2    // mov esi, [r10 + rdx + ATTR_NAME_LEN]
    ldr w1, [x16, #8]
    ldr x2, [x28, #24]
    ldr x3, [x28, #32]
    call str_eq_ci
    ldp x2, x10, [x28], #16
    ldr x9, [x28], #8
    cbnz w8, es_dom_method.dra_un
    add x10, x9, x2    // lea r11, [r10 + rdx + ATTR_NEXT]
    add x10, x10, #12
    b es_dom_method.dra_l
es_dom_method.dra_un:
    add x16, x9, x2    // mov eax, [r10 + rdx + ATTR_NEXT]
    ldr w8, [x16, #12]
    str w8, [x10]
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b es_dom_method.handled

es_dom_method.dm_hasattr:
    mov x0, x23
    mov x1, x24
    adrp x2, s_hasAttribute
    add x2, x2, :lo12:s_hasAttribute
    mov w3, #12
    call str_eq
    cbz w8, es_dom_method.dm_satns
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.dha_b
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr w1, [x28, #32]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    mov w4, #0
    mov w5, #0
    call dom_get_attr
es_dom_method.dha_b:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_dom_method.handled

es_dom_method.dm_satns:
    mov x0, x23
    mov x1, x24
    adrp x2, s_setAttributeNS
    add x2, x2, :lo12:s_setAttributeNS
    mov w3, #14
    call str_eq
    cbz w8, es_dom_method.dm_remns
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 3
    cmp x14, #3
    b.lo es_dom_method.handled
    mov x0, x19
    add x1, x21, #24    // lea rsi, [r12 + PF_ARGS + VAL_SIZE]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    mov x0, x19
    add x1, x21, #48    // lea rsi, [r12 + PF_ARGS + VAL_SIZE*2]
    add x2, x28, #16
    add x3, x28, #24
    call val_to_str
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr w1, [x28, #32]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    call dom_set_attr
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
    b es_dom_method.handled

es_dom_method.dm_remns:
    mov x0, x23
    mov x1, x24
    adrp x2, s_remAttributeNS
    add x2, x2, :lo12:s_remAttributeNS
    mov w3, #17
    call str_eq
    cbnz w8, es_dom_method.handled

// removeEventListener(type, fn, opts)
    mov x0, x23
    mov x1, x24
    adrp x2, s_removeEvLst
    add x2, x2, :lo12:s_removeEvLst
    mov w3, #19
    call str_eq
    cbz w8, es_dom_method.dm_disp
    mov x0, x19
    ldr w1, [x28, #32]
    mov x2, x21
    call es_remove_ev_listener
    b es_dom_method.handled

es_dom_method.dm_disp:
// dispatchEvent(ev)
    mov x0, x23
    mov x1, x24
    adrp x2, s_dispatchEvent
    add x2, x2, :lo12:s_dispatchEvent
    mov w3, #13
    call str_eq
    cbz w8, es_dom_method.dm_click
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.handled
    mov x0, x19
    ldr w1, [x28, #32]
    mov x2, x21    // lea rdx, [r12 + PF_ARGS]
    call es_dispatch_event
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_dom_method.handled

es_dom_method.dm_click:
// el.click() -> synthesize bubbling click Event and dispatch!
    mov x0, x23
    mov x1, x24
    adrp x2, s_click
    add x2, x2, :lo12:s_click
    mov w3, #5
    call str_eq
    cbz w8, es_dom_method.dm_matches
    mov x0, x19
    call vm_hobj_new
    mov w23, w8
    mov x13, #3872    // imul rcx, r14, HOBJ_SIZE
    mul x3, x23, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_EVENT
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x200000
    str w14, [x16, #4]
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_click
    add x8, x8, :lo12:s_click
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #5    // mov qword [rsp + VAL_LEN], 5
    str x14, [x28, #16]
    mov x0, x19
    mov w1, w23
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, s_bubbles
    add x2, x2, :lo12:s_bubbles
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_cancelable
    add x2, x2, :lo12:s_cancelable
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x23, [x28, #8]    // mov [rsp + VAL_DATA], r14
    mov x0, x19
    ldr w1, [x28, #32]
    mov x2, x28
    call es_dispatch_event
    b es_dom_method.handled

es_dom_method.dm_matches:
    mov x0, x23
    mov x1, x24
    adrp x2, s_matches
    add x2, x2, :lo12:s_matches
    mov w3, #7
    call str_eq
    cbz w8, es_dom_method.dm_closest
    mov w8, #0
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.dm_mb
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr w1, [x28, #32]
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call dom_node_matches_simple
es_dom_method.dm_mb:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_dom_method.handled

es_dom_method.dm_closest:
    mov x0, x23
    mov x1, x24
    adrp x2, s_closest
    add x2, x2, :lo12:s_closest
    mov w3, #7
    call str_eq
    cbz w8, es_dom_method.dm_bcr
    mov x0, x22
    call val_set_js_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr w23, [x28, #32]
es_dom_method.dcl_l:
    cmp w23, #0
    b.mi es_dom_method.handled
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    mov w1, w23
    ldr x2, [x28]
    ldr x3, [x28, #8]
    call dom_node_matches_simple
    cbnz w8, es_dom_method.dcl_hit
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x8, w23
    lsl x8, x8, #7
    add x16, x5, x8    // mov r14d, [r9 + rax + NODE_PARENT]
    ldr w23, [x16, #8]
    b es_dom_method.dcl_l
es_dom_method.dcl_hit:
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_dom_method.handled

es_dom_method.dm_bcr:
// getBoundingClientRect() -> {x:0, y:0, top:0, left:0, right:100, bottom:30, width:100, height:30}
    mov x0, x23
    mov x1, x24
    adrp x2, s_getBCR
    add x2, x2, :lo12:s_getBCR
    mov w3, #21
    call str_eq
    cbz w8, es_dom_method.dm_qsa
    mov x0, x19
    call vm_hobj_new
    mov w23, w8
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    str xzr, [x28, #8]    // mov qword [rsp + VAL_DATA], 0
    mov x0, x19
    mov w1, w23
    adrp x2, s_x
    add x2, x2, :lo12:s_x
    mov w3, #1
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_y
    add x2, x2, :lo12:s_y
    mov w3, #1
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_top
    add x2, x2, :lo12:s_top
    mov w3, #3
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_left
    add x2, x2, :lo12:s_left
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov x14, #100    // mov qword [rsp + VAL_DATA], 100
    str x14, [x28, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, s_width
    add x2, x2, :lo12:s_width
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_right
    add x2, x2, :lo12:s_right
    mov w3, #5
    mov x4, x28
    call vm_hobj_set
    mov x14, #30    // mov qword [rsp + VAL_DATA], 30
    str x14, [x28, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, s_height
    add x2, x2, :lo12:s_height
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w23
    adrp x2, s_bottom
    add x2, x2, :lo12:s_bottom
    mov w3, #6
    mov x4, x28
    call vm_hobj_set
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x23, [x22, #8]    // mov [r13 + VAL_DATA], r14
    b es_dom_method.handled

es_dom_method.dm_qsa:
// el.querySelectorAll(sel)
    mov x0, x23
    mov x1, x24
    adrp x2, s_querySelectorAll
    add x2, x2, :lo12:s_querySelectorAll
    mov w3, #16
    call str_eq
    cbz w8, es_dom_method.dm_fb
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    str w8, [x28, #36]
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    add x3, x21, #520    // lea rcx, [r12 + PF_SCRATCH]
    mov w4, #256
    call es_qsa_split
    mov x23, x8
    mov w3, #0
es_dom_method.dqsa_l:
    cmp x3, x23
    b.hs es_dom_method.handled
    str x3, [x28, #-8]!
    add x16, x21, x3, lsl #2    // mov eax, [r12 + PF_SCRATCH + rcx*4]
    ldr w8, [x16, #520]
// Verify descendant of node_idx [rsp+8+32] (strict descendant: skip self!)
    ldr w15, [x28, #40]
    cmp w8, w15
    b.eq es_dom_method.dqsa_n
    mov w4, w8
    ldr x5, [x19]    // mov r9, [rbx + VM_DOC]
    ldr x9, [x5, #24]    // mov r10, [r9 + DOC_NODES_PTR]
es_dom_method.dqsa_up:
    cmp w4, #0
    b.mi es_dom_method.dqsa_n
    ldr w15, [x28, #40]
    cmp w4, w15
    b.eq es_dom_method.dqsa_add
    sxtw x2, w4
    lsl x2, x2, #7
    add x16, x9, x2    // mov r8d, [r10 + rdx + NODE_PARENT]
    ldr w4, [x16, #8]
    b es_dom_method.dqsa_up
es_dom_method.dqsa_add:
    sub x28, x28, #32
    mov w14, #4    // mov dword [rsp + VAL_TYPE], JVT_NODE
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    ldr w1, [x28, #76]
    mov x2, x28
    call vm_harr_push
    add x28, x28, #32
es_dom_method.dqsa_n:
    ldr x3, [x28], #8
    add x3, x3, #1
    b es_dom_method.dqsa_l

es_dom_method.dm_fb:
// el.querySelector(sel)
    mov x0, x23
    mov x1, x24
    adrp x2, s_querySelector
    add x2, x2, :lo12:s_querySelector
    mov w3, #13
    call str_eq
    cbz w8, es_dom_method.dm_getroot
    mov x0, x22
    call val_set_js_null
    ldr x14, [x21, #448]    // cmp qword [r12 + PF_ARGC], 1
    cmp x14, #1
    b.lo es_dom_method.handled
    mov x0, x19
    mov x1, x21    // lea rsi, [r12 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
// Special case: parsedDoc.querySelector("template") on NODE_FRAGMENT returns self (htmx!)
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, s_template
    add x2, x2, :lo12:s_template
    mov w3, #8
    call str_eq
    cbz w8, es_dom_method.dqs_normal
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    ldrsw x8, [x28, #32]
    lsl x8, x8, #7
    ldr w14, [x5, x8]    // cmp dword [r9 + rax + NODE_TYPE], NODE_FRAGMENT
    cmp w14, #5
    b.ne es_dom_method.dqs_normal
    ldr w8, [x28, #32]
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_dom_method.handled
es_dom_method.dqs_normal:
    ldr x0, [x19]    // mov rdi, [rbx + VM_DOC]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    add x3, x21, #520    // lea rcx, [r12 + PF_SCRATCH]
    mov w4, #256
    call es_qsa_split
    mov x23, x8
    mov w3, #0
es_dom_method.dqs_l:
    cmp x3, x23
    b.hs es_dom_method.handled
    add x16, x21, x3, lsl #2    // mov eax, [r12 + PF_SCRATCH + rcx*4]
    ldr w8, [x16, #520]
    ldr w15, [x28, #32]
    cmp w8, w15
    b.eq es_dom_method.dqs_n
    mov w4, w8
    ldr x5, [x19]    // mov r9, [rbx + VM_DOC]
    ldr x9, [x5, #24]    // mov r10, [r9 + DOC_NODES_PTR]
es_dom_method.dqs_up:
    cmp w4, #0
    b.mi es_dom_method.dqs_n
    ldr w15, [x28, #32]
    cmp w4, w15
    b.eq es_dom_method.dqs_hit
    sxtw x2, w4
    lsl x2, x2, #7
    add x16, x9, x2    // mov r8d, [r10 + rdx + NODE_PARENT]
    ldr w4, [x16, #8]
    b es_dom_method.dqs_up
es_dom_method.dqs_hit:
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    b es_dom_method.handled
es_dom_method.dqs_n:
    add x3, x3, #1
    b es_dom_method.dqs_l

es_dom_method.dm_getroot:
    mov x0, x23
    mov x1, x24
    adrp x2, s_getRootNode
    add x2, x2, :lo12:s_getRootNode
    mov w3, #11
    call str_eq
    cbz w8, es_dom_method.dm_fb_real
    ldr w4, [x28, #32]
    ldr x5, [x19]    // mov r9, [rbx + VM_DOC]
    ldr x9, [x5, #24]    // mov r10, [r9 + DOC_NODES_PTR]
es_dom_method.dgr_up:
    sxtw x2, w4
    lsl x2, x2, #7
    add x16, x9, x2    // mov eax, [r10 + rdx + NODE_PARENT]
    ldr w8, [x16, #8]
    cmp w8, #0
    b.mi es_dom_method.dgr_top
    mov w4, w8
    b es_dom_method.dgr_up
es_dom_method.dgr_top:
    cbz w4, es_dom_method.dgr_doc
    mov w14, #4    // mov dword [r13 + VAL_TYPE], JVT_NODE
    str w14, [x22]
    str x4, [x22, #8]    // mov [r13 + VAL_DATA], r8
    b es_dom_method.handled
es_dom_method.dgr_doc:
    mov w14, #6    // mov dword [r13 + VAL_TYPE], JVT_OBJ
    str w14, [x22]
    mov x14, #1    // mov qword [r13 + VAL_DATA], OBJ_DOCUMENT
    str x14, [x22, #8]
    b es_dom_method.handled

es_dom_method.dm_fb_real:
// HTMLMediaElement methods on <video> / <audio>: play(), pause()
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr w8, [x28, #32]
    ldr w15, [x4, #32]    // cmp eax, [r8 + DOC_NODE_COUNT]
    cmp w8, w15
    b.hs es_dom_method.dm_fb_focus
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x3, w8
    lsl x3, x3, #7
    add x4, x5, x3
    ldr w8, [x4, #4]    // mov eax, [r8 + NODE_TAG_ID]
    cmp w8, #46    // cmp eax, TAG_VIDEO
    b.eq es_dom_method.dm_med
    cmp w8, #57    // cmp eax, TAG_AUDIO
    b.ne es_dom_method.dm_fb_focus
es_dom_method.dm_med:
    str x4, [x28, #40]
    mov x0, x23
    mov x1, x24
    adrp x2, s_play_k
    add x2, x2, :lo12:s_play_k
    mov w3, #4
    call str_eq
    cbz w8, es_dom_method.dm_med_pause
    mov w1, #1    // cmd=1 play
    b es_dom_method.dm_med_go
es_dom_method.dm_med_pause:
    mov x0, x23
    mov x1, x24
    adrp x2, s_pause_k
    add x2, x2, :lo12:s_pause_k
    mov w3, #5
    call str_eq
    cbz w8, es_dom_method.dm_fb_focus
    mov w1, #2    // cmd=2 pause
es_dom_method.dm_med_go:
    ldr x4, [x28, #40]
    ldr w0, [x4, #100]    // mov edi, [r8 + NODE_IMG_INDEX]
    cmp w0, #4
    b.lo es_dom_method.dm_med_sl
    mov w0, #0
es_dom_method.dm_med_sl:
    mov w2, #0
    str x1, [x28, #-8]!
    call mp4_video_control
    ldr x1, [x28], #8
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    mov w14, #1    // mov dword [r8 + DOC_DIRTY], 1
    str w14, [x4, #132]
    cmp w1, #1    // play() returns a resolved Promise per HTMLMediaElement spec!
    b.ne es_dom_method.handled
    mov x0, x28
    call val_set_null
    mov x0, x19
    mov x1, x28
    mov x2, x22
    call vm_promise_wrap
    b es_dom_method.handled

es_dom_method.dm_fb_focus:
// focus() / blur() -> no-op success
    mov x0, x23
    mov x1, x24
    adrp x2, s_focus
    add x2, x2, :lo12:s_focus
    mov w3, #5
    call str_eq
    cbnz w8, es_dom_method.handled
    mov x0, x23
    mov x1, x24
    adrp x2, s_blur
    add x2, x2, :lo12:s_blur
    mov w3, #4
    call str_eq
    cbnz w8, es_dom_method.handled
// Expando method on node?
    mov x0, x19
    ldr w1, [x28, #32]
    call vm_get_node_expando
    cmp w8, #0
    b.mi es_dom_method.miss
    mov x0, x19
    mov w1, w8
    mov x2, x23
    mov x3, x24
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_dom_method.miss
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_dom_method.miss
    mov x0, x19
    mov x1, x28
    add x2, x21, #384    // lea rdx, [r12 + PF_OBJ]
    mov x3, x21    // lea rcx, [r12 + PF_ARGS]
    ldr w4, [x21, #448]    // mov r8d, [r12 + PF_ARGC]
    mov x5, x22
    call js_call_val

es_dom_method.handled:
    mov w8, #1
    b es_dom_method.ret
es_dom_method.miss:
    mov w8, #0
es_dom_method.ret:
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_qsa_split(rdi=doc, rsi=sel_ptr, rdx=sel_len, rcx=out_ids, r8d=max_ids) -> rax=count
// Splits comma-separated CSS selector lists (respecting [...] and quotes),
// calls dom_query_selector_all for each sub-selector, and deduplicates node IDs.
// ============================================================================
es_qsa_split:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1088    // [rsp..1023]=tmp_ids[256], [rsp+1024..]=locals
    str x0, [x28, #1024]    // doc
    mov x19, x1    // sel_ptr
    mov x21, x2    // sel_len
    str x3, [x28, #1032]    // out_ids
    str w4, [x28, #1040]    // max_ids
    mov w24, #0    // total unique count

    mov w22, #0    // start idx
es_qsa_split.qs_chunk:
    cmp x22, x21
    b.hs es_qsa_split.qs_done
// Scan to next top-level ',' (outside [...] and quotes)
    mov x23, x22
    mov w3, #0    // bracket depth
    mov w2, #0    // quote char (0, '\'', '"')
es_qsa_split.qs_scan:
    cmp x23, x21
    b.hs es_qsa_split.qs_found_end
    ldrb w8, [x19, x23]
    cbnz w2, es_qsa_split.qs_in_q
    and w14, w8, #0xff    // '\''
    cmp w14, #39
    b.eq es_qsa_split.qs_open_q
    and w14, w8, #0xff
    cmp w14, #34
    b.eq es_qsa_split.qs_open_q
    and w14, w8, #0xff
    cmp w14, #91
    b.eq es_qsa_split.qs_inc_b
    and w14, w8, #0xff
    cmp w14, #93
    b.eq es_qsa_split.qs_dec_b
    and w14, w8, #0xff
    cmp w14, #44
    b.ne es_qsa_split.qs_next_c
    cbz w3, es_qsa_split.qs_found_end
    b es_qsa_split.qs_next_c
es_qsa_split.qs_open_q:
    mov w2, w8
    b es_qsa_split.qs_next_c
es_qsa_split.qs_in_q:
    cmp w8, w2
    b.ne es_qsa_split.qs_next_c
    mov w2, #0
    b es_qsa_split.qs_next_c
es_qsa_split.qs_inc_b:
    add w3, w3, #1
    b es_qsa_split.qs_next_c
es_qsa_split.qs_dec_b:
    cbz w3, es_qsa_split.qs_next_c
    sub w3, w3, #1
es_qsa_split.qs_next_c:
    add x23, x23, #1
    b es_qsa_split.qs_scan

es_qsa_split.qs_found_end:
// Sub-selector is [rbx + r13 .. rbx + r14); trim whitespace
    mov x1, x22
    mov x0, x23
es_qsa_split.qs_tl:
    cmp x1, x0
    b.hs es_qsa_split.qs_adv
    ldrb w8, [x19, x1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq es_qsa_split.qs_tl_i
    and w14, w8, #0xff
    cmp w14, #9
    b.eq es_qsa_split.qs_tl_i
    and w14, w8, #0xff
    cmp w14, #10
    b.eq es_qsa_split.qs_tl_i
    and w14, w8, #0xff
    cmp w14, #13
    b.eq es_qsa_split.qs_tl_i
    b es_qsa_split.qs_tr
es_qsa_split.qs_tl_i:
    add x1, x1, #1
    b es_qsa_split.qs_tl
es_qsa_split.qs_tr:
    cmp x0, x1
    b.ls es_qsa_split.qs_adv
    add x16, x19, x0
    ldrb w8, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq es_qsa_split.qs_tr_d
    and w14, w8, #0xff
    cmp w14, #9
    b.eq es_qsa_split.qs_tr_d
    and w14, w8, #0xff
    cmp w14, #10
    b.eq es_qsa_split.qs_tr_d
    and w14, w8, #0xff
    cmp w14, #13
    b.eq es_qsa_split.qs_tr_d
    b es_qsa_split.qs_run
es_qsa_split.qs_tr_d:
    sub x0, x0, #1
    b es_qsa_split.qs_tr

es_qsa_split.qs_run:
    mov x2, x0
    sub x2, x2, x1
    cbz x2, es_qsa_split.qs_adv
    add x1, x19, x1
// Fast-path: single selector (no comma) -> write directly into out_ids up to full max_ids!
    cbnz x22, es_qsa_split.qs_multi
    cmp x23, x21
    b.lo es_qsa_split.qs_multi
    ldr x0, [x28, #1024]
    ldr x3, [x28, #1032]    // out_ids
    ldr w4, [x28, #1040]    // max_ids
    call dom_query_selector_all
    mov x24, x8
    b es_qsa_split.qs_done
es_qsa_split.qs_multi:
    ldr x0, [x28, #1024]
    mov x3, x28    // tmp_ids[256]
    mov w4, #256
    call dom_query_selector_all
// Merge unique matches into out_ids
    mov w3, #0
    ldr x4, [x28, #1032]    // out_ids
    ldr w5, [x28, #1040]    // max_ids
es_qsa_split.qs_m:
    cmp x3, x8
    b.hs es_qsa_split.qs_adv
    cmp w24, w5
    b.hs es_qsa_split.qs_done
    ldr w2, [x28, x3, lsl #2]
// Deduplicate
    mov w9, #0
es_qsa_split.qs_dup:
    cmp w9, w24
    b.hs es_qsa_split.qs_add
    ldr w14, [x4, x9, lsl #2]
    cmp w14, w2
    b.eq es_qsa_split.qs_mn
    add w9, w9, #1
    b es_qsa_split.qs_dup
es_qsa_split.qs_add:
    str w2, [x4, x24, lsl #2]
    add w24, w24, #1
es_qsa_split.qs_mn:
    add x3, x3, #1
    b es_qsa_split.qs_m

es_qsa_split.qs_adv:
    add x22, x23, #1
    b es_qsa_split.qs_chunk

es_qsa_split.qs_done:
    mov w8, w24
    add x28, x28, #1088
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Real DOM Event Listener Registry & Capturing/Target/Bubbling Dispatcher
// ============================================================================

// es_add_ev_listener(rdi=vm, esi=node_id (-1=doc, -2=win), rdx=pf)
es_add_ev_listener:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #32
    mov x19, x0
    mov w21, w1
    mov x22, x2
    ldr x14, [x22, #448]    // cmp qword [r13 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_add_ev_listener.done
    ldr w14, [x22, #24]    // cmp dword [r13 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_add_ev_listener.done
    mov x0, x19
    mov x1, x22    // lea rsi, [r13 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
// Parse capture / once from optional arg 2
    mov w23, #0
    ldr x14, [x22, #448]    // cmp qword [r13 + PF_ARGC], 3
    cmp x14, #3
    b.lo es_add_ev_listener.find_slot
    ldr w14, [x22, #48]    // cmp dword [r13 + PF_ARGS + VAL_SIZE*2 + VAL_TYPE], JVT_BOOL
    cmp w14, #3
    b.ne es_add_ev_listener.chk_opt_obj
    // cmp qword [r13 + PF_ARGS + VAL_SIZE*2 + VAL_DATA], 0
    ldr x14, [x22, #56]
    cbz x14, es_add_ev_listener.find_slot
    orr w23, w23, #0x1
    b es_add_ev_listener.find_slot
es_add_ev_listener.chk_opt_obj:
    ldr w14, [x22, #48]    // cmp dword [r13 + PF_ARGS + VAL_SIZE*2 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_add_ev_listener.find_slot
    mov x0, x19
    ldr w1, [x22, #56]    // mov esi, [r13 + PF_ARGS + VAL_SIZE*2 + VAL_DATA]
    adrp x2, s_capture
    add x2, x2, :lo12:s_capture
    mov w3, #7
    add x4, x28, #16
    call vm_hobj_get
    cbz w8, es_add_ev_listener.chk_once
    add x0, x28, #16
    call val_is_truthy
    cbz w8, es_add_ev_listener.chk_once
    orr w23, w23, #0x1
es_add_ev_listener.chk_once:
    mov x0, x19
    ldr w1, [x22, #56]    // mov esi, [r13 + PF_ARGS + VAL_SIZE*2 + VAL_DATA]
    adrp x2, s_once
    add x2, x2, :lo12:s_once
    mov w3, #4
    add x4, x28, #16
    call vm_hobj_get
    cbz w8, es_add_ev_listener.find_slot
    add x0, x28, #16
    call val_is_truthy
    cbz w8, es_add_ev_listener.find_slot
    orr w23, w23, #0x2
es_add_ev_listener.find_slot:
    mov w3, #0
es_add_ev_listener.fs_l:
    cmp w3, #512    // cmp ecx, VM_MAX_EV_LSTS
    b.hs es_add_ev_listener.done
    lsl x8, x3, #5    // imul rax, rcx, EVL_SIZE
    // cmp dword [rbx + VM_EV_LSTS_OFF + rax + EVL_ACTIVE], 0
    add x16, x19, x8
    add x16, x16, #4231168
    ldr w14, [x16, #280]
    cbz w14, es_add_ev_listener.claim
    add w3, w3, #1
    b es_add_ev_listener.fs_l
es_add_ev_listener.claim:
    add x4, x19, x8    // lea r8, [rbx + VM_EV_LSTS_OFF + rax]
    add x4, x4, #4231168
    add x4, x4, #256
    str w21, [x4]    // mov [r8 + EVL_NODE], r12d
    ldr w2, [x22, #32]    // mov edx, [r13 + PF_ARGS + VAL_SIZE + VAL_DATA]
    str w2, [x4, #4]    // mov [r8 + EVL_FN], edx
    str w23, [x4, #8]    // mov [r8 + EVL_FLAGS], r14d
    ldr x8, [x28]
    str x8, [x4, #16]    // mov [r8 + EVL_TYPE_PTR], rax
    ldr w8, [x28, #8]
    str w8, [x4, #12]    // mov [r8 + EVL_TYPE_LEN], eax
    mov w14, #1    // mov dword [r8 + EVL_ACTIVE], 1
    str w14, [x4, #24]
    add w3, w3, #1
    ldr w15, [x19, #412]    // cmp ecx, [rbx + VM_EV_LST_COUNT]
    cmp w3, w15
    b.ls es_add_ev_listener.mark_click
    str w3, [x19, #412]    // mov [rbx + VM_EV_LST_COUNT], ecx
es_add_ev_listener.mark_click:
    cmp w21, #0
    b.mi es_add_ev_listener.done
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x5, x3    // or dword [r9 + rcx + NODE_FLAGS], NFLAG_HAS_CLICK
    ldr w14, [x16, #36]
    orr w14, w14, #0x4
    str w14, [x16, #36]
es_add_ev_listener.done:
    add x28, x28, #32
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// es_remove_ev_listener(rdi=vm, esi=node_id, rdx=pf)
es_remove_ev_listener:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #16
    mov x19, x0
    mov w21, w1
    mov x22, x2
    ldr x14, [x22, #448]    // cmp qword [r13 + PF_ARGC], 2
    cmp x14, #2
    b.lo es_remove_ev_listener.done
    ldr w14, [x22, #24]    // cmp dword [r13 + PF_ARGS + VAL_SIZE + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_remove_ev_listener.done
    mov x0, x19
    mov x1, x22    // lea rsi, [r13 + PF_ARGS]
    mov x2, x28
    add x3, x28, #8
    call val_to_str
    ldr w23, [x22, #32]    // mov r14d, [r13 + PF_ARGS + VAL_SIZE + VAL_DATA]
    mov w3, #0
es_remove_ev_listener.rl_l:
    ldr w15, [x19, #412]    // cmp ecx, [rbx + VM_EV_LST_COUNT]
    cmp w3, w15
    b.hs es_remove_ev_listener.done
    lsl x8, x3, #5    // imul rax, rcx, EVL_SIZE
    add x4, x19, x8    // lea r8, [rbx + VM_EV_LSTS_OFF + rax]
    add x4, x4, #4231168
    add x4, x4, #256
    // cmp dword [r8 + EVL_ACTIVE], 0
    ldr w14, [x4, #24]
    cbz w14, es_remove_ev_listener.rl_n
    ldr w14, [x4]    // cmp [r8 + EVL_NODE], r12d
    cmp w14, w21
    b.ne es_remove_ev_listener.rl_n
    ldr w14, [x4, #4]    // cmp [r8 + EVL_FN], r14d
    cmp w14, w23
    b.ne es_remove_ev_listener.rl_n
    stp x4, x3, [x28, #-16]!
    ldr x0, [x4, #16]    // mov rdi, [r8 + EVL_TYPE_PTR]
    ldr w1, [x4, #12]    // mov esi, [r8 + EVL_TYPE_LEN]
    ldr x2, [x28, #16]
    ldr x3, [x28, #24]
    call str_eq_ci
    ldp x4, x3, [x28], #16
    cbz w8, es_remove_ev_listener.rl_n
    str wzr, [x4, #24]    // mov dword [r8 + EVL_ACTIVE], 0
es_remove_ev_listener.rl_n:
    add w3, w3, #1
    b es_remove_ev_listener.rl_l
es_remove_ev_listener.done:
    add x28, x28, #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// es_dispatch_event(rdi=vm, esi=target_node_id, rdx=ev_val_ptr) -> eax = !defaultPrevented
// Full W3C 3-phase event dispatch: Capture -> Target -> Bubble!
es_dispatch_event:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..255]=path[64] (dwords, target at [0], ancestors up to doc=-1, win=-2)
// [rsp+256]=path_len, [rsp+260]=ev_obj_id, [rsp+264]=type_ptr, [rsp+272]=type_len
// [rsp+280]=bubbles, [rsp+288..311]=tmp_val, [rsp+312..335]=ret_val, [rsp+336..359]=this_tmp
    sub x28, x28, #368
    mov x19, x0
    mov w21, w1    // target node_id
    mov x22, x2    // ev_val_ptr
    ldr w14, [x22]    // cmp dword [r13 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_dispatch_event.ret_true
    ldr w8, [x22, #8]    // mov eax, [r13 + VAL_DATA]
    str w8, [x28, #260]

// Read ev.type and ev.bubbles
    mov x0, x19
    mov w1, w8
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    add x4, x28, #288
    call vm_hobj_get
    cbz w8, es_dispatch_event.ret_true
    mov x0, x19
    add x1, x28, #288
    add x2, x28, #264
    add x3, x28, #272
    call val_to_str

    str wzr, [x28, #280]
    mov x0, x19
    ldr w1, [x28, #260]
    adrp x2, s_bubbles
    add x2, x2, :lo12:s_bubbles
    mov w3, #7
    add x4, x28, #288
    call vm_hobj_get
    cbz w8, es_dispatch_event.set_tgt
    add x0, x28, #288
    call val_is_truthy
    str w8, [x28, #280]

es_dispatch_event.set_tgt:
// Set ev.target = target_node (or document/window)
    call es_dispatch_event.make_node_val_r12
    mov x0, x19
    ldr w1, [x28, #260]
    adrp x2, s_target
    add x2, x2, :lo12:s_target
    mov w3, #6
    add x4, x28, #336
    call vm_hobj_set

// Build propagation path: path[0]=target, ..., doc (-1), win (-2)
    mov w23, #0
    mov w3, w21
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
es_dispatch_event.build_path:
    cmp w23, #60
    b.hs es_dispatch_event.path_add_dw
    cmp w3, #0
    b.mi es_dispatch_event.path_add_dw
    str w3, [x28, x23, lsl #2]
    add w23, w23, #1
    sxtw x8, w3
    lsl x8, x8, #7
    add x16, x5, x8    // mov ecx, [r9 + rax + NODE_PARENT]
    ldr w3, [x16, #8]
    b es_dispatch_event.build_path
es_dispatch_event.path_add_dw:
    cmn w21, #1
    b.eq es_dispatch_event.add_doc_only
    cmn w21, #2
    b.eq es_dispatch_event.add_win_only
    mov w14, #-1    // document
    str w14, [x28, x23, lsl #2]
    add w23, w23, #1
    mov w14, #-2    // window
    str w14, [x28, x23, lsl #2]
    add w23, w23, #1
    b es_dispatch_event.path_ready
es_dispatch_event.add_doc_only:
    mov w14, #-1
    str w14, [x28, x23, lsl #2]
    add w23, w23, #1
    mov w14, #-2
    str w14, [x28, x23, lsl #2]
    add w23, w23, #1
    b es_dispatch_event.path_ready
es_dispatch_event.add_win_only:
    mov w14, #-2
    str w14, [x28, x23, lsl #2]
    add w23, w23, #1
es_dispatch_event.path_ready:
    str w23, [x28, #256]

// Phase 1: Capture (from path[len-1] down to path[1], capture listeners only)
    mov w24, w23
    sub w24, w24, #1
es_dispatch_event.cap_loop:
    cmp w24, #0
    b.le es_dispatch_event.target_phase
    ldr w0, [x28, x24, lsl #2]
    mov w1, #1    // capture_only = 1
    call es_dispatch_event.fire_node_listeners
    call es_dispatch_event.is_stopped
    cbnz w8, es_dispatch_event.finish
    sub w24, w24, #1
    b es_dispatch_event.cap_loop

es_dispatch_event.target_phase:
// Phase 2: Target (path[0], both capture & bubble listeners + expando onclick!)
    ldr w0, [x28]
    mov w1, #2    // all listeners on target
    call es_dispatch_event.fire_node_listeners
// Also fire el.onclick expando if click event!
    ldr x14, [x28, #272]
    cmp x14, #5
    b.ne es_dispatch_event.chk_bubble
    ldr x0, [x28, #264]
    mov w1, #5
    adrp x2, s_click
    add x2, x2, :lo12:s_click
    mov w3, #5
    call str_eq_ci
    cbz w8, es_dispatch_event.chk_bubble
    ldr w0, [x28]
    cmp w0, #0
    b.mi es_dispatch_event.chk_bubble
    mov x0, x19
    ldr w1, [x28]
    call vm_get_node_expando
    cmp w8, #0
    b.mi es_dispatch_event.chk_bubble
    mov x0, x19
    mov w1, w8
    adrp x2, s_onclick
    add x2, x2, :lo12:s_onclick
    mov w3, #7
    add x4, x28, #288
    call vm_hobj_get
    cbz w8, es_dispatch_event.chk_bubble
    ldr w14, [x28, #288]    // cmp dword [rsp + 288 + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_dispatch_event.chk_bubble
    ldr w21, [x28]
    call es_dispatch_event.make_node_val_r12
    mov x0, x19
    add x1, x28, #288
    add x2, x28, #336
    mov x3, x22
    mov w4, #1
    add x5, x28, #312
    call js_call_val

es_dispatch_event.chk_bubble:
    ldr w14, [x28, #280]
    cbz w14, es_dispatch_event.finish
    call es_dispatch_event.is_stopped
    cbnz w8, es_dispatch_event.finish
// Phase 3: Bubble (path[1] up to path[len-1], non-capture listeners!)
    mov w24, #1
es_dispatch_event.bub_loop:
    ldr w15, [x28, #256]
    cmp w24, w15
    b.hs es_dispatch_event.finish
    ldr w0, [x28, x24, lsl #2]
    mov w1, #0    // bubble_only = 0
    call es_dispatch_event.fire_node_listeners
    call es_dispatch_event.is_stopped
    cbnz w8, es_dispatch_event.finish
    add w24, w24, #1
    b es_dispatch_event.bub_loop

es_dispatch_event.finish:
    mov x0, x19
    call vm_drain_microtasks
// Return !ev.defaultPrevented
    mov x0, x19
    ldr w1, [x28, #260]
    adrp x2, s_defaultPrevented
    add x2, x2, :lo12:s_defaultPrevented
    mov w3, #16
    add x4, x28, #288
    call vm_hobj_get
    cbz w8, es_dispatch_event.ret_true
    add x0, x28, #288
    call val_is_truthy
    eor w8, w8, #0x1
    b es_dispatch_event.ret
es_dispatch_event.ret_true:
    mov w8, #1
es_dispatch_event.ret:
    add x28, x28, #368
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Local helper: .make_node_val_r12 -> writes JsVal into [rsp+8+336]
es_dispatch_event.make_node_val_r12:
    cmn w21, #1
    b.eq es_dispatch_event.mnv_doc
    cmn w21, #2
    b.eq es_dispatch_event.mnv_win
    mov w14, #4    // mov dword [rsp + 8 + 336 + VAL_TYPE], JVT_NODE
    str w14, [x28, #344]
    str x21, [x28, #352]    // mov [rsp + 8 + 336 + VAL_DATA], r12
    return
es_dispatch_event.mnv_doc:
    mov w14, #6    // mov dword [rsp + 8 + 336 + VAL_TYPE], JVT_OBJ
    str w14, [x28, #344]
    mov x14, #1    // mov qword [rsp + 8 + 336 + VAL_DATA], OBJ_DOCUMENT
    str x14, [x28, #352]
    return
es_dispatch_event.mnv_win:
    mov w14, #8    // mov dword [rsp + 8 + 336 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #344]
    ldr w8, [x19, #372]    // mov eax, [rbx + VM_WINDOW_OBJ]
    str x8, [x28, #352]    // mov [rsp + 8 + 336 + VAL_DATA], rax
    return

// Local helper: .is_stopped -> eax=1 if ev.__stopped is truthy
es_dispatch_event.is_stopped:
    mov x0, x19
    ldr w1, [x28, #268]
    adrp x2, s_dunder_stopped
    add x2, x2, :lo12:s_dunder_stopped
    mov w3, #9
    add x4, x28, #296
    call vm_hobj_get
    cbz w8, es_dispatch_event.is_no
    add x0, x28, #296
    call val_is_truthy
    return
es_dispatch_event.is_no:
    mov w8, #0
    return

// Local helper: .fire_node_listeners(edi=node_id, esi=phase_mode: 0=bubble, 1=capture, 2=target_all)
es_dispatch_event.fire_node_listeners:
    stp x23, x21, [x28, #-16]!
    str x24, [x28, #-8]!
    mov w21, w0
    mov w23, w1
// Update ev.currentTarget
    mov x8, x21
    cmn w21, #1
    b.eq es_dispatch_event.fnl_ct_d
    cmn w21, #2
    b.eq es_dispatch_event.fnl_ct_w
    mov w14, #4    // mov dword [rsp + 32 + 336 + VAL_TYPE], JVT_NODE
    str w14, [x28, #368]
    str x21, [x28, #376]    // mov [rsp + 32 + 336 + VAL_DATA], r12
    b es_dispatch_event.fnl_ct_s
es_dispatch_event.fnl_ct_d:
    mov w14, #6    // mov dword [rsp + 32 + 336 + VAL_TYPE], JVT_OBJ
    str w14, [x28, #368]
    mov x14, #1    // mov qword [rsp + 32 + 336 + VAL_DATA], OBJ_DOCUMENT
    str x14, [x28, #376]
    b es_dispatch_event.fnl_ct_s
es_dispatch_event.fnl_ct_w:
    mov w14, #8    // mov dword [rsp + 32 + 336 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #368]
    ldr w8, [x19, #372]    // mov eax, [rbx + VM_WINDOW_OBJ]
    str x8, [x28, #376]    // mov [rsp + 32 + 336 + VAL_DATA], rax
es_dispatch_event.fnl_ct_s:
    mov x0, x19
    ldr w1, [x28, #292]
    adrp x2, s_currentTarget
    add x2, x2, :lo12:s_currentTarget
    mov w3, #13
    add x4, x28, #368
    call vm_hobj_set

    mov w24, #0
es_dispatch_event.fnl_l:
    ldr w15, [x19, #412]    // cmp r15d, [rbx + VM_EV_LST_COUNT]
    cmp w24, w15
    b.hs es_dispatch_event.fnl_done
    lsl x8, x24, #5    // imul rax, r15, EVL_SIZE
    add x4, x19, x8    // lea r8, [rbx + VM_EV_LSTS_OFF + rax]
    add x4, x4, #4231168
    add x4, x4, #256
    // cmp dword [r8 + EVL_ACTIVE], 0
    ldr w14, [x4, #24]
    cbz w14, es_dispatch_event.fnl_n
    ldr w14, [x4]    // cmp [r8 + EVL_NODE], r12d
    cmp w14, w21
    b.ne es_dispatch_event.fnl_n
// Phase match check
    cmp w23, #2
    b.eq es_dispatch_event.fnl_tchk
    ldr w2, [x4, #8]    // mov edx, [r8 + EVL_FLAGS]
    and w2, w2, #0x1
    cmp w2, w23
    b.ne es_dispatch_event.fnl_n
es_dispatch_event.fnl_tchk:
    str x4, [x28, #-8]!
    ldr x0, [x4, #16]    // mov rdi, [r8 + EVL_TYPE_PTR]
    ldr w1, [x4, #12]    // mov esi, [r8 + EVL_TYPE_LEN]
    ldr x2, [x28, #304]
    ldr x3, [x28, #312]
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, es_dispatch_event.fnl_n
// Honor once flag
    ldr w14, [x4, #8]    // test dword [r8 + EVL_FLAGS], 2
    tst w14, #0x2
    b.eq es_dispatch_event.fnl_call
    str wzr, [x4, #24]    // mov dword [r8 + EVL_ACTIVE], 0
es_dispatch_event.fnl_call:
    mov w14, #5    // mov dword [rsp + 32 + 288 + VAL_TYPE], JVT_FN
    str w14, [x28, #320]
    ldr w8, [x4, #4]    // mov eax, [r8 + EVL_FN]
    str x8, [x28, #328]    // mov [rsp + 32 + 288 + VAL_DATA], rax
    mov x0, x19
    add x1, x28, #320
    add x2, x28, #368
    mov x3, x22
    mov w4, #1
    add x5, x28, #344
    call js_call_val
// Check stopImmediatePropagation
    mov x0, x19
    ldr w1, [x28, #292]
    adrp x2, s_dunder_immstop
    add x2, x2, :lo12:s_dunder_immstop
    mov w3, #9
    add x4, x28, #320
    call vm_hobj_get
    cbz w8, es_dispatch_event.fnl_n
    add x0, x28, #320
    call val_is_truthy
    cbnz w8, es_dispatch_event.fnl_done
es_dispatch_event.fnl_n:
    add w24, w24, #1
    b es_dispatch_event.fnl_l
es_dispatch_event.fnl_done:
    ldp x24, x23, [x28], #16
    ldr x21, [x28], #8
    return

// ============================================================================
// es_rtc_poll_all(rdi=vm)
// Non-blockingly advances active WebRTC STUN/ICE/DTLS/SCTP state machines,
// updates iceConnectionState/connectionState/readyState, fires ondatachannel,
// and delivers incoming DataChannel messages to onmessage callbacks.
// ============================================================================
es_rtc_poll_all:
    adrp x16, g_rtc_peer_count
    ldr w14, [x16, :lo12:g_rtc_peer_count]
    cbz w14, es_rtc_poll_all.ret_fast
    adrp x16, g_rtc_polling
    ldr w14, [x16, :lo12:g_rtc_polling]
    cbnz w14, es_rtc_poll_all.ret_fast
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1280    // [0..23]=v1, [24..47]=v2, [48..71]=v3, [72..95]=v4, [96..1119]=rxbuf
    mov w14, #1
    adrp x16, g_rtc_polling
    str w14, [x16, :lo12:g_rtc_polling]
    mov x19, x0    // vm
    mov w21, #0    // i = 0

es_rtc_poll_all.loop:
    adrp x16, g_rtc_peer_count
    ldr w15, [x16, :lo12:g_rtc_peer_count]
    cmp w21, w15
    b.hs es_rtc_poll_all.done
    adrp x8, g_rtc_peer_hobjs
    add x8, x8, :lo12:g_rtc_peer_hobjs
    ldr w22, [x8, x21, lsl #2]    // peer_hobj_id
    cmp w22, #16384    // cmp r13d, VM_MAX_OBJS
    b.hs es_rtc_poll_all.next
    mov x13, #3872    // imul rcx, r13, HOBJ_SIZE
    mul x3, x22, x13
    add x23, x19, x3    // lea r14, [rbx + VM_OBJS_OFF + rcx]
    add x23, x23, #4288512
    ldr w14, [x23, #4]    // test dword [r14 + HOBJ_FLAGS], OBJF_RTCPC
    tst w14, #0x4000000
    b.eq es_rtc_poll_all.next
    ldr w24, [x23, #8]    // mov r15d, [r14 + HOBJ_EXTRA]  ; peer_id (0..3, or -1 if closed)
    cmp w24, #0
    b.mi es_rtc_poll_all.next

// Non-blocking step (5 ms poll)
    mov w0, w24
    mov w1, #5
    call webrtc_connect_step
    str w8, [x28, #1200]    // step_rc (<0 on DTLS fingerprint failure!)

    mov w0, w24
    call webrtc_get_state
    str w8, [x28, #1204]    // rtc_state (0=new,1=connecting,2=open,3=closed)

// Determine state string
    ldr w14, [x28, #1200]
    cmp w14, #0
    b.lt es_rtc_poll_all.st_failed
    cbz w8, es_rtc_poll_all.st_new
    cmp w8, #1
    b.eq es_rtc_poll_all.st_conn_ing
    cmp w8, #2
    b.eq es_rtc_poll_all.st_connected
// Closed (3)
    adrp x1, s_closed
    add x1, x1, :lo12:s_closed
    mov w2, #6
    b es_rtc_poll_all.set_st
es_rtc_poll_all.st_failed:
    adrp x1, s_failed
    add x1, x1, :lo12:s_failed
    mov w2, #6
    b es_rtc_poll_all.set_st
es_rtc_poll_all.st_new:
    adrp x1, s_new
    add x1, x1, :lo12:s_new
    mov w2, #3
    b es_rtc_poll_all.set_st
es_rtc_poll_all.st_conn_ing:
    adrp x1, s_connecting
    add x1, x1, :lo12:s_connecting
    mov w2, #10
    b es_rtc_poll_all.set_st
es_rtc_poll_all.st_connected:
    adrp x1, s_connected
    add x1, x1, :lo12:s_connected
    mov w2, #9
es_rtc_poll_all.set_st:
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x1, [x28, #8]    // mov [rsp + VAL_DATA], rsi
    str x2, [x28, #16]    // mov [rsp + VAL_LEN], rdx
    mov x0, x19
    mov w1, w22
    adrp x2, s_connState
    add x2, x2, :lo12:s_connState
    mov w3, #15
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w22
    adrp x2, s_iceConnState
    add x2, x2, :lo12:s_iceConnState
    mov w3, #18
    mov x4, x28
    call vm_hobj_set

// Only pump DataChannel if state == OPEN (2)
    ldr w14, [x28, #1204]
    cmp w14, #2
    b.ne es_rtc_poll_all.next

// Check if peer.__dc already exists
    mov x0, x19
    mov w1, w22
    adrp x2, s_dunder_dc
    add x2, x2, :lo12:s_dunder_dc
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_rtc_poll_all.create_remote_dc
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.eq es_rtc_poll_all.have_dc

es_rtc_poll_all.create_remote_dc:
// Create incoming RTCDataChannel for answerer & fire peer.ondatachannel({channel: dc})
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_rtc_poll_all.next
    str w8, [x28, #1208]    // dc_hobj_id
    mov x13, #3872    // imul rcx, rax, HOBJ_SIZE
    mul x3, x8, x13
    add x16, x19, x3    // or dword [rbx + VM_OBJS_OFF + rcx + HOBJ_FLAGS], OBJF_RTCDC
    add x16, x16, #4288512
    ldr w14, [x16, #4]
    orr w14, w14, #0x8000000
    str w14, [x16, #4]
    add x16, x19, x3    // mov [rbx + VM_OBJS_OFF + rcx + HOBJ_EXTRA], r15
    add x16, x16, #4288512
    str x24, [x16, #8]
// peer.__dc = dc
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w22
    adrp x2, s_dunder_dc
    add x2, x2, :lo12:s_dunder_dc
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
// Set dc.readyState = "open"
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_open
    add x8, x8, :lo12:s_open
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #4    // mov qword [rsp + VAL_LEN], 4
    str x14, [x28, #16]
    mov x0, x19
    ldr w1, [x28, #1208]
    adrp x2, s_readyState
    add x2, x2, :lo12:s_readyState
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
// Fire peer.ondatachannel({channel: dc}) if set
    mov x0, x19
    mov w1, w22
    adrp x2, s_ondatachannel
    add x2, x2, :lo12:s_ondatachannel
    mov w3, #13
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_rtc_poll_all.poll_rx_dc
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_rtc_poll_all.poll_rx_dc
// Build event object { channel: dc }
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_rtc_poll_all.poll_rx_dc
    str w8, [x28, #1212]
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr w3, [x28, #1208]
    str x3, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rcx
    str xzr, [x28, #40]    // mov qword [rsp + 24 + VAL_LEN], 0
    mov x0, x19
    mov w1, w8
    adrp x2, s_channel
    add x2, x2, :lo12:s_channel
    mov w3, #7
    add x4, x28, #24
    call vm_hobj_set
// arg0 = ev_obj in [rsp+24], this = peer in [rsp+48]
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr w8, [x28, #1212]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov w14, #8    // mov dword [rsp + 48 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #48]
    str x22, [x28, #56]    // mov [rsp + 48 + VAL_DATA], r13
    mov x0, x19
    mov x1, x28    // ondatachannel fn
    add x2, x28, #48    // this = peer
    add x3, x28, #24    // args = [ev]
    mov w4, #1
    add x5, x28, #72    // ret_out
    call js_call_val
    b es_rtc_poll_all.poll_rx_dc

es_rtc_poll_all.have_dc:
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    str w8, [x28, #1208]
// Ensure dc.readyState = "open"
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, s_open
    add x8, x8, :lo12:s_open
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #4    // mov qword [rsp + VAL_LEN], 4
    str x14, [x28, #16]
    mov x0, x19
    ldr w1, [x28, #1208]
    adrp x2, s_readyState
    add x2, x2, :lo12:s_readyState
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
// Fire dc.onopen() once when transitioning to open!
    mov x0, x19
    ldr w1, [x28, #1208]
    adrp x2, s_dunder_opened
    add x2, x2, :lo12:s_dunder_opened
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    cbnz w8, es_rtc_poll_all.poll_rx_dc
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    ldr w1, [x28, #1208]
    adrp x2, s_dunder_opened
    add x2, x2, :lo12:s_dunder_opened
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    ldr w1, [x28, #1208]
    adrp x2, s_onopen
    add x2, x2, :lo12:s_onopen
    mov w3, #6
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_rtc_poll_all.poll_rx_dc
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_rtc_poll_all.poll_rx_dc
    mov w14, #8    // mov dword [rsp + 48 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #48]
    ldr w8, [x28, #1208]
    str x8, [x28, #56]    // mov [rsp + 48 + VAL_DATA], rax
    mov x0, x19
    mov x1, x28
    add x2, x28, #48
    add x3, x28, #24
    mov w4, #0
    add x5, x28, #72
    call js_call_val
    b es_rtc_poll_all.poll_rx_dc

es_rtc_poll_all.poll_rx_dc:
// Non-blocking receive (0 ms timeout)
    mov w0, w24
    add x1, x28, #96
    mov w2, #1020
    mov w3, #0
    call webrtc_recv
    cmp x8, #0
    b.le es_rtc_poll_all.next
// Copy received message into VM arena
    mov x0, x19
    add x1, x28, #96
    mov x2, x8
    str x8, [x28, #-8]!
    call vm_arena_strdup
    ldr x3, [x28], #8
    str x8, [x28, #1216]    // msg_ptr
    str x3, [x28, #1224]    // msg_len
// Look up dc.onmessage
    mov x0, x19
    ldr w1, [x28, #1208]
    adrp x2, s_onmessage
    add x2, x2, :lo12:s_onmessage
    mov w3, #9
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_rtc_poll_all.next
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_rtc_poll_all.next
// Build event { data: msg }
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_rtc_poll_all.next
    str w8, [x28, #1212]
    mov w14, #2    // mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    ldr x3, [x28, #1216]
    str x3, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rcx
    ldr x3, [x28, #1224]
    str x3, [x28, #40]    // mov [rsp + 24 + VAL_LEN], rcx
    mov x0, x19
    mov w1, w8
    adrp x2, s_data
    add x2, x2, :lo12:s_data
    mov w3, #4
    add x4, x28, #24
    call vm_hobj_set
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    ldr w8, [x28, #1212]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    mov w14, #8    // mov dword [rsp + 48 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #48]
    ldr w8, [x28, #1208]
    str x8, [x28, #56]    // mov [rsp + 48 + VAL_DATA], rax
    mov x0, x19
    mov x1, x28    // onmessage fn
    add x2, x28, #48    // this = dc
    add x3, x28, #24    // args = [ev]
    mov w4, #1
    add x5, x28, #72
    call js_call_val
    b es_rtc_poll_all.poll_rx_dc    // drain any additional queued messages

es_rtc_poll_all.next:
    add w21, w21, #1
    b es_rtc_poll_all.loop

es_rtc_poll_all.done:
    adrp x16, g_rtc_polling
    str wzr, [x16, :lo12:g_rtc_polling]
    add x28, x28, #1280
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
es_rtc_poll_all.ret_fast:
    return

// ============================================================================
// v0.10.0 Web Components, MSE, EventTarget, TrustedTypes, TextEncoder/Decoder,
// ResizeObserver/IntersectionObserver & structuredClone Implementation
// ============================================================================

// Internal: _es_attach_event_target(rdi=vm, esi=hobj_id)
_es_attach_event_target:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, w1
    adrp x2, s_addEventListener
    add x2, x2, :lo12:s_addEventListener
    mov w3, #16
    mov w4, #82    // mov r8d, NFN_ET_ADD
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w21
    adrp x2, s_removeEvLst
    add x2, x2, :lo12:s_removeEvLst
    mov w3, #19
    mov w4, #83    // mov r8d, NFN_ET_REM
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w21
    adrp x2, s_dispatchEvent
    add x2, x2, :lo12:s_dispatchEvent
    mov w3, #13
    mov w4, #84    // mov r8d, NFN_ET_DISP
    call es_set_nfn_prop
    ldp x21, x19, [x28], #16
    return

// Internal: _es_et_dispatch_ev(rdi=vm, esi=hobj_id, rdx=type_ptr, rcx=type_len, r8=ev_val_ptr)
// Invokes all matching listeners in hobj.__et AND hobj["on" + type] if set!
_es_et_dispatch_ev:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp+0..23]=tmp1, [rsp+24..47]=tmp2, [rsp+48..71]=this_val, [rsp+72..95]=ret_val
// [rsp+96]=arr_id, [rsp+100]=arr_len, [rsp+104]=ev_val_ptr, [rsp+112]=tp, [rsp+120]=tl
// [rsp+128..191]=on_buf[64]
    sub x28, x28, #200
    mov x19, x0
    mov w21, w1    // hobj_id
    mov x22, x2    // type_ptr
    mov x23, x3    // type_len
    str x4, [x28, #104]
    str x2, [x28, #112]
    str x3, [x28, #120]

    mov w14, #8    // mov dword [rsp + 48 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #48]
    str x21, [x28, #56]    // mov [rsp + 48 + VAL_DATA], r12
    str xzr, [x28, #64]    // mov qword [rsp + 48 + VAL_LEN], 0

// 1. Check inline property "on<type>" on hobj
    cmp x23, #58
    b.hi _es_et_dispatch_ev.chk_arr
    mov w14, #111
    strb w14, [x28, #128]
    mov w14, #110
    strb w14, [x28, #129]
    add x0, x28, #130
    mov x1, x22
    mov x2, x23
    call mem_copy
    mov x0, x19
    mov w1, w21
    add x2, x28, #128
    add x3, x23, #2
    mov x4, x28
    call vm_hobj_get
    cbz w8, _es_et_dispatch_ev.chk_arr
    ldr w8, [x28]    // mov eax, [rsp + VAL_TYPE]
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq _es_et_dispatch_ev.call_on
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.ne _es_et_dispatch_ev.chk_arr
_es_et_dispatch_ev.call_on:
    mov x0, x19
    mov x1, x28
    add x2, x28, #48
    ldr x3, [x28, #104]
    mov w4, #1
    add x5, x28, #72
    call js_call_val

_es_et_dispatch_ev.chk_arr:
// 2. Walk hobj.__et alternating [type_str, fn_val, ...]
    mov x0, x19
    mov w1, w21
    adrp x2, sv10_et
    add x2, x2, :lo12:sv10_et
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    cbz w8, _es_et_dispatch_ev.done
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne _es_et_dispatch_ev.done
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_ARRS
    b.hs _es_et_dispatch_ev.done
    str w8, [x28, #96]
    lsl x8, x8, #5
    add x16, x19, x8    // mov eax, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w8, [x16, #3328]
    str w8, [x28, #100]
    mov w24, #0
_es_et_dispatch_ev.lp:
    add w8, w24, #1
    ldr w15, [x28, #100]
    cmp w8, w15
    b.hs _es_et_dispatch_ev.done
    mov x0, x19
    ldr w1, [x28, #96]
    mov w2, w24
    mov x3, x28
    call vm_harr_get
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.ne _es_et_dispatch_ev.nxt
    ldr x0, [x28, #8]    // mov rdi, [rsp + VAL_DATA]
    ldr x1, [x28, #16]    // mov rsi, [rsp + VAL_LEN]
    ldr x2, [x28, #112]
    ldr x3, [x28, #120]
    call str_eq
    cbz w8, _es_et_dispatch_ev.nxt
    mov x0, x19
    ldr w1, [x28, #96]
    add w2, w24, #1
    add x3, x28, #24
    call vm_harr_get
    mov x0, x19
    add x1, x28, #24
    add x2, x28, #48
    ldr x3, [x28, #104]
    mov w4, #1
    add x5, x28, #72
    call js_call_val
_es_et_dispatch_ev.nxt:
    add w24, w24, #2
    b _es_et_dispatch_ev.lp

_es_et_dispatch_ev.done:
    add x28, x28, #200
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: _es_et_dispatch_type(rdi=vm, esi=hobj_id, rdx=type_ptr, ecx=type_len)
// Builds a simple { type: type_str, target: hobj } event and dispatches it!
_es_et_dispatch_type:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #56    // [rsp..23]=tmp, [rsp+24..47]=ev_val
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov w23, w3
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi _es_et_dispatch_type.done
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    str xzr, [x28, #40]    // mov qword [rsp + 24 + VAL_LEN], 0
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x22, [x28, #8]    // mov [rsp + VAL_DATA], r13
    str x23, [x28, #16]    // mov [rsp + VAL_LEN], r14
    mov x0, x19
    mov w1, w8
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w21
    mov x2, x22
    mov x3, x23
    add x4, x28, #24
    call _es_et_dispatch_ev
_es_et_dispatch_type.done:
    add x28, x28, #56
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: _es_structured_clone(rdi=vm, rsi=in_val, rdx=out_val, ecx=depth)
_es_structured_clone:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // [rsp..23]=elem_in, [rsp+24..47]=elem_out, [rsp+48]=depth
    mov x19, x0
    mov x21, x1
    mov x22, x2
    str w3, [x28, #48]

// Default: shallow copy (exact for primitives, strings, functions, null/undef/bool/int/float)
    mov x0, x22
    mov x1, x21
    call val_copy
    ldr w14, [x28, #48]
    cmp w14, #16
    b.hs _es_structured_clone.done

    ldr w8, [x21]    // mov eax, [r12 + VAL_TYPE]
    cmp w8, #10    // cmp eax, JVT_BYTES
    b.eq _es_structured_clone.cl_bytes
    cmp w8, #9    // cmp eax, JVT_ARR
    b.eq _es_structured_clone.cl_arr
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq _es_structured_clone.cl_hobj
    b _es_structured_clone.done

_es_structured_clone.cl_bytes:
    ldr x23, [x21, #16]    // mov r14, [r12 + VAL_LEN]
    cbz x23, _es_structured_clone.done
    mov x0, x19
    mov x1, x23
    call vm_arena_alloc
    cbz x8, _es_structured_clone.done
    mov x24, x8
    mov x0, x24
    ldr x1, [x21, #8]    // mov rsi, [r12 + VAL_DATA]
    mov x2, x23
    call mem_copy
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    b _es_structured_clone.done

_es_structured_clone.cl_arr:
    ldr w23, [x21, #8]    // mov r14d, [r12 + VAL_DATA]
    cmp w23, #16384    // cmp r14d, VM_MAX_ARRS
    b.hs _es_structured_clone.done
    mov x8, x23
    lsl x8, x8, #5
    add x16, x19, x8    // mov r15d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w24, [x16, #3328]
    mov x0, x19
    mov w1, w24
    cmp w1, #4
    b.hs _es_structured_clone.ca_new
    mov w1, #4
_es_structured_clone.ca_new:
    call vm_harr_new
    cmp w8, #0
    b.mi _es_structured_clone.done
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str w8, [x28, #52]    // dst_arr
    mov w3, #0
_es_structured_clone.ca_l:
    cmp w3, w24
    b.hs _es_structured_clone.done
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, w23
    mov w2, w3
    add x3, x28, #8
    call vm_harr_get
    mov x0, x19
    add x1, x28, #8
    add x2, x28, #32
    ldr w3, [x28, #56]
    add w3, w3, #1
    call _es_structured_clone
    mov x0, x19
    ldr w1, [x28, #60]
    add x2, x28, #32
    call vm_harr_push
    ldr x3, [x28], #8
    add w3, w3, #1
    b _es_structured_clone.ca_l

_es_structured_clone.cl_hobj:
    ldr w23, [x21, #8]    // mov r14d, [r12 + VAL_DATA]
    cmp w23, #16384    // cmp r14d, VM_MAX_OBJS
    b.hs _es_structured_clone.done
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi _es_structured_clone.done
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str w8, [x28, #52]    // dst_obj
    mov x13, #3872    // imul rax, r14, HOBJ_SIZE
    mul x8, x23, x13
    add x23, x19, x8    // lea r14, [rbx + VM_OBJS_OFF + rax]
    add x23, x23, #4288512
    ldr w24, [x23]    // mov r15d, [r14 + HOBJ_PROP_COUNT]
    mov w3, #0
_es_structured_clone.co_l:
    cmp w3, w24
    b.hs _es_structured_clone.done
    str x3, [x28, #-8]!
    mov x13, #40    // imul rax, rcx, PROP_SIZE
    mul x8, x3, x13
    add x4, x23, x8    // lea r8, [r14 + HOBJ_PROPS + rax]
    add x4, x4, #24
    str x4, [x28, #-8]!
    mov x0, x19
    add x1, x4, #16    // lea rsi, [r8 + PROP_VAL]
    add x2, x28, #40
    ldr w3, [x28, #64]
    add w3, w3, #1
    call _es_structured_clone
    ldr x4, [x28], #8
    mov x0, x19
    ldr w1, [x28, #60]
    ldr x2, [x4]    // mov rdx, [r8 + PROP_KEY_PTR]
    ldr x3, [x4, #8]    // mov rcx, [r8 + PROP_KEY_LEN]
    add x4, x28, #32
    call vm_hobj_set
    ldr x3, [x28], #8
    add w3, w3, #1
    b _es_structured_clone.co_l

_es_structured_clone.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// es_exec_v10_nfn(rdi=vm, esi=nfn_id, rdx=this_val, rcx=args, r8d=argc, r9=out_val)
// Handles TextEncoder/Decoder, EventTarget, MediaSource/SourceBuffer,
// TrustedTypes policy, ResizeObserver/IntersectionObserver!
// ============================================================================
es_exec_v10_nfn:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..23]=tmp1, [rsp+24..47]=tmp2, [rsp+48]=p1, [rsp+56]=l1, [rsp+64]=args, [rsp+72]=argc
    sub x28, x28, #88
    mov x19, x0
    mov w23, w1    // nfn_id
    mov x21, x2    // this_val
    str x3, [x28, #64]    // args
    str x4, [x28, #72]    // argc
    mov x22, x5    // out_val

    cmp w23, #80    // cmp r14d, NFN_TEXTENC_ENCODE
    b.eq es_exec_v10_nfn.v10_encode
    cmp w23, #81    // cmp r14d, NFN_TEXTDEC_DECODE
    b.eq es_exec_v10_nfn.v10_decode
    cmp w23, #82    // cmp r14d, NFN_ET_ADD
    b.eq es_exec_v10_nfn.v10_et_add
    cmp w23, #83    // cmp r14d, NFN_ET_REM
    b.eq es_exec_v10_nfn.v10_et_rem
    cmp w23, #84    // cmp r14d, NFN_ET_DISP
    b.eq es_exec_v10_nfn.v10_et_disp
    cmp w23, #85    // cmp r14d, NFN_MSE_ADDSB
    b.eq es_exec_v10_nfn.v10_mse_addsb
    cmp w23, #86    // cmp r14d, NFN_MSE_END
    b.eq es_exec_v10_nfn.v10_mse_end
    cmp w23, #87    // cmp r14d, NFN_SB_APPEND
    b.eq es_exec_v10_nfn.v10_sb_append
    cmp w23, #88    // cmp r14d, NFN_TT_HTML
    b.eq es_exec_v10_nfn.v10_tt_call
    cmp w23, #89    // cmp r14d, NFN_TT_SCRIPT
    b.eq es_exec_v10_nfn.v10_tt_call
    cmp w23, #90    // cmp r14d, NFN_TT_URL
    b.eq es_exec_v10_nfn.v10_tt_call
    cmp w23, #91    // cmp r14d, NFN_OBS_OBSERVE
    b.eq es_exec_v10_nfn.v10_obs_observe
    cmp w23, #92    // cmp r14d, NFN_EMPTY_ARR
    b.eq es_exec_v10_nfn.v10_empty_arr
    b es_exec_v10_nfn.done

// --- TextEncoder.encode(str) -> Uint8Array (JVT_BYTES) ---
es_exec_v10_nfn.v10_encode:
    mov w24, #0
    ldr x14, [x28, #72]
    cmp x14, #1
    b.lo es_exec_v10_nfn.enc_empty
    mov x0, x19
    ldr x1, [x28, #64]
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    ldr x24, [x28, #56]
    cbz x24, es_exec_v10_nfn.enc_empty
    mov x0, x19
    mov x1, x24
    call vm_arena_alloc
    cbz x8, es_exec_v10_nfn.done
    str x8, [x28, #-8]!
    mov x0, x8
    ldr x1, [x28, #56]
    mov x2, x24
    call mem_copy
    ldr x8, [x28], #8
    mov w14, #10    // mov dword [r13 + VAL_TYPE], JVT_BYTES
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x24, [x22, #16]    // mov [r13 + VAL_LEN], r15
    b es_exec_v10_nfn.done
es_exec_v10_nfn.enc_empty:
    mov w14, #10    // mov dword [r13 + VAL_TYPE], JVT_BYTES
    str w14, [x22]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    b es_exec_v10_nfn.done

// --- TextDecoder.decode(buf) -> string ---
es_exec_v10_nfn.v10_decode:
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    adrp x8, s_empty
    add x8, x8, :lo12:s_empty
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str xzr, [x22, #16]    // mov qword [r13 + VAL_LEN], 0
    ldr x14, [x28, #72]
    cmp x14, #1
    b.lo es_exec_v10_nfn.done
    ldr x1, [x28, #64]
    ldr w8, [x1]    // mov eax, [rsi + VAL_TYPE]
    cmp w8, #10    // cmp eax, JVT_BYTES
    b.eq es_exec_v10_nfn.dec_raw
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq es_exec_v10_nfn.dec_raw
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.ne es_exec_v10_nfn.done
    ldr w8, [x1, #8]    // mov eax, [rsi + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_v10_nfn.done
    mov x13, #3872    // imul rax, HOBJ_SIZE
    mul x8, x8, x13
    add x16, x19, x8    // mov rdx, [rbx + VM_OBJS_OFF + rax + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x2, [x16, #8]
    add x16, x19, x8    // mov rcx, [rbx + VM_OBJS_OFF + rax + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr x3, [x16, #16]
    b es_exec_v10_nfn.dec_copy
es_exec_v10_nfn.dec_raw:
    ldr x2, [x1, #8]    // mov rdx, [rsi + VAL_DATA]
    ldr x3, [x1, #16]    // mov rcx, [rsi + VAL_LEN]
es_exec_v10_nfn.dec_copy:
    cbz x2, es_exec_v10_nfn.done
    cbz x3, es_exec_v10_nfn.done
    mov x24, x3
    mov x0, x19
    mov x1, x2
    mov x2, x24
    call vm_arena_strdup
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    str x24, [x22, #16]    // mov [r13 + VAL_LEN], r15
    b es_exec_v10_nfn.done

// --- EventTarget.addEventListener(type, fn) ---
es_exec_v10_nfn.v10_et_add:
    cbz x21, es_exec_v10_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.done
    ldr x14, [x28, #72]
    cmp x14, #2
    b.lo es_exec_v10_nfn.done
    ldr w23, [x21, #8]    // mov r14d, [r12 + VAL_DATA]
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_et
    add x2, x2, :lo12:sv10_et
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_v10_nfn.eta_new
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.eq es_exec_v10_nfn.eta_have
es_exec_v10_nfn.eta_new:
    mov x0, x19
    mov w1, #8
    call vm_harr_new
    cmp w8, #0
    b.mi es_exec_v10_nfn.done
    mov w14, #9    // mov dword [rsp + VAL_TYPE], JVT_ARR
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_et
    add x2, x2, :lo12:sv10_et
    mov w3, #4
    mov x4, x28
    call vm_hobj_set
es_exec_v10_nfn.eta_have:
    ldr w24, [x28, #8]    // mov r15d, [rsp + VAL_DATA]  ; arr_id
    mov x0, x19
    ldr x1, [x28, #64]
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    mov w14, #2    // mov dword [rsp + 24 + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    ldr x8, [x28, #48]
    str x8, [x28, #32]    // mov [rsp + 24 + VAL_DATA], rax
    ldr x8, [x28, #56]
    str x8, [x28, #40]    // mov [rsp + 24 + VAL_LEN], rax
    mov x0, x19
    mov w1, w24
    add x2, x28, #24
    call vm_harr_push
    mov x0, x19
    mov w1, w24
    ldr x2, [x28, #64]
    add x2, x2, #24    // add rdx, VAL_SIZE
    call vm_harr_push
    b es_exec_v10_nfn.done

// --- EventTarget.removeEventListener(type, fn) ---
es_exec_v10_nfn.v10_et_rem:
    cbz x21, es_exec_v10_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.done
    ldr x14, [x28, #72]
    cmp x14, #2
    b.lo es_exec_v10_nfn.done
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, sv10_et
    add x2, x2, :lo12:sv10_et
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_v10_nfn.done
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_v10_nfn.done
    ldr w23, [x28, #8]    // mov r14d, [rsp + VAL_DATA]
    mov x0, x19
    ldr x1, [x28, #64]
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    mov x8, x23
    lsl x8, x8, #5
    add x16, x19, x8    // mov r15d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w24, [x16, #3328]
    mov w3, #0
es_exec_v10_nfn.etr_l:
    add w8, w3, #1
    cmp w8, w24
    b.hs es_exec_v10_nfn.done
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, w23
    mov w2, w3
    add x3, x28, #8
    call vm_harr_get
    ldr w14, [x28, #8]    // cmp dword [rsp + 8 + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.ne es_exec_v10_nfn.etr_n
    ldr x0, [x28, #16]    // mov rdi, [rsp + 8 + VAL_DATA]
    ldr x1, [x28, #24]    // mov rsi, [rsp + 8 + VAL_LEN]
    ldr x2, [x28, #56]
    ldr x3, [x28, #64]
    call str_eq
    cbz w8, es_exec_v10_nfn.etr_n
    mov x0, x19
    mov w1, w23
    ldr w2, [x28]
    add w2, w2, #1
    add x3, x28, #32
    call vm_harr_get
    ldr x4, [x28, #72]
    add x4, x4, #24    // add r8, VAL_SIZE
    ldr x8, [x28, #40]    // mov rax, [rsp + 8 + 24 + VAL_DATA]
    ldr x15, [x4, #8]    // cmp rax, [r8 + VAL_DATA]
    cmp x8, x15
    b.ne es_exec_v10_nfn.etr_n
// Clear matched slot by setting type to null
    add x0, x28, #8
    call val_set_null
    mov x0, x19
    mov w1, w23
    ldr w2, [x28]
    add x3, x28, #8
    call vm_harr_set
es_exec_v10_nfn.etr_n:
    ldr x3, [x28], #8
    add w3, w3, #2
    b es_exec_v10_nfn.etr_l

// --- EventTarget.dispatchEvent(ev) ---
es_exec_v10_nfn.v10_et_disp:
    mov w14, #3    // mov dword [r13 + VAL_TYPE], JVT_BOOL
    str w14, [x22]
    mov x14, #1    // mov qword [r13 + VAL_DATA], 1
    str x14, [x22, #8]
    cbz x21, es_exec_v10_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.done
    ldr x14, [x28, #72]
    cmp x14, #1
    b.lo es_exec_v10_nfn.done
    ldr x1, [x28, #64]
    ldr w14, [x1]    // cmp dword [rsi + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.etd_str
    mov x0, x19
    ldr w1, [x1, #8]    // mov esi, [rsi + VAL_DATA]
    adrp x2, s_type
    add x2, x2, :lo12:s_type
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_v10_nfn.done
    mov x0, x19
    mov x1, x28
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    ldr x2, [x28, #48]
    ldr x3, [x28, #56]
    ldr x4, [x28, #64]
    call _es_et_dispatch_ev
    b es_exec_v10_nfn.done
es_exec_v10_nfn.etd_str:
    mov x0, x19
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    ldr x2, [x28, #48]
    ldr w3, [x28, #56]
    call _es_et_dispatch_type
    b es_exec_v10_nfn.done

// --- MediaSource.addSourceBuffer(mime) -> SourceBuffer HOBJ ---
es_exec_v10_nfn.v10_mse_addsb:
    cbz x21, es_exec_v10_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.done
    ldr w23, [x21, #8]    // mov r14d, [r12 + VAL_DATA]  ; ms_hobj_id
// Get mse_id
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_mse_id
    add x2, x2, :lo12:sv10_mse_id
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    mov x0, x28
    call val_to_int
    str x8, [x28, #48]    // mse_id
// Detect if mime starts with "audio/"
    str xzr, [x28, #56]
    ldr x14, [x28, #72]
    cmp x14, #1
    b.lo es_exec_v10_nfn.sb_mk
    mov x0, x19
    ldr x1, [x28, #64]
    add x2, x28, #24
    add x3, x28, #32
    call val_to_str
    ldr x14, [x28, #32]
    cmp x14, #6
    b.lo es_exec_v10_nfn.sb_mk
    ldr x0, [x28, #24]
    adrp x1, sv10_audio_pfx
    add x1, x1, :lo12:sv10_audio_pfx
    mov w2, #6
    call str_casecmp
    cbnz x8, es_exec_v10_nfn.sb_mk
    mov x14, #1    // is_audio = 1
    str x14, [x28, #56]
es_exec_v10_nfn.sb_mk:
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_v10_nfn.done
    mov w24, w8    // sb_hobj_id
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    ldr x8, [x28, #48]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_mse_id
    add x2, x2, :lo12:sv10_mse_id
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
    mov w14, #1    // mov dword [rsp + VAL_TYPE], JVT_INT
    str w14, [x28]
    ldr x8, [x28, #56]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_is_audio
    add x2, x2, :lo12:sv10_is_audio
    mov w3, #7
    mov x4, x28
    call vm_hobj_set
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    str xzr, [x28, #8]    // mov qword [rsp + VAL_DATA], 0
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_updating
    add x2, x2, :lo12:sv10_updating
    mov w3, #8
    mov x4, x28
    call vm_hobj_set
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_appendBuffer
    add x2, x2, :lo12:sv10_appendBuffer
    mov w3, #12
    mov w4, #87    // mov r8d, NFN_SB_APPEND
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w24
    adrp x2, s_abort
    add x2, x2, :lo12:s_abort
    mov w3, #5
    mov w4, #93    // mov r8d, NFN_NOOP
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w24
    adrp x2, s_remove
    add x2, x2, :lo12:s_remove
    mov w3, #6
    mov w4, #93    // mov r8d, NFN_NOOP
    call es_set_nfn_prop
    mov x0, x19
    mov w1, w24
    call _es_attach_event_target
// Push sb onto ms.sourceBuffers
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_sourceBuffers
    add x2, x2, :lo12:sv10_sourceBuffers
    mov w3, #13
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_v10_nfn.sb_ret
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_exec_v10_nfn.sb_ret
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    str x24, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r15
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    add x2, x28, #24
    call vm_harr_push
es_exec_v10_nfn.sb_ret:
    mov w14, #8    // mov dword [r13 + VAL_TYPE], JVT_HOBJ
    str w14, [x22]
    str x24, [x22, #8]    // mov [r13 + VAL_DATA], r15
    b es_exec_v10_nfn.done

// --- MediaSource.endOfStream() ---
es_exec_v10_nfn.v10_mse_end:
    cbz x21, es_exec_v10_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.done
    mov w14, #2    // mov dword [rsp + VAL_TYPE], JVT_STR
    str w14, [x28]
    adrp x8, sv10_ended
    add x8, x8, :lo12:sv10_ended
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    mov x14, #5    // mov qword [rsp + VAL_LEN], 5
    str x14, [x28, #16]
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, sv10_readyState
    add x2, x2, :lo12:sv10_readyState
    mov w3, #10
    mov x4, x28
    call vm_hobj_set
    b es_exec_v10_nfn.done

// --- SourceBuffer.appendBuffer(uint8ArrayOrArrayBuffer) ---
es_exec_v10_nfn.v10_sb_append:
    cbz x21, es_exec_v10_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.done
    ldr x14, [x28, #72]
    cmp x14, #1
    b.lo es_exec_v10_nfn.done
    ldr w23, [x21, #8]    // mov r14d, [r12 + VAL_DATA]  ; sb_hobj_id
// Extract (data_ptr, data_len) from JVT_BYTES or OBJF_ARRAYBUF HOBJ
    ldr x1, [x28, #64]
    ldr w8, [x1]    // mov eax, [rsi + VAL_TYPE]
    cmp w8, #10    // cmp eax, JVT_BYTES
    b.eq es_exec_v10_nfn.sba_bytes
    cmp w8, #2    // cmp eax, JVT_STR
    b.eq es_exec_v10_nfn.sba_bytes
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.ne es_exec_v10_nfn.done
    ldr w8, [x1, #8]    // mov eax, [rsi + VAL_DATA]
    cmp w8, #16384    // cmp eax, VM_MAX_OBJS
    b.hs es_exec_v10_nfn.done
    mov x13, #3872    // imul rax, HOBJ_SIZE
    mul x8, x8, x13
    add x16, x19, x8    // mov rdx, [rbx + VM_OBJS_OFF + rax + HOBJ_EXTRA]
    add x16, x16, #4288512
    ldr x2, [x16, #8]
    add x16, x19, x8    // mov rcx, [rbx + VM_OBJS_OFF + rax + HOBJ_EXTRA2]
    add x16, x16, #4288512
    ldr x3, [x16, #16]
    b es_exec_v10_nfn.sba_got
es_exec_v10_nfn.sba_bytes:
    ldr x2, [x1, #8]    // mov rdx, [rsi + VAL_DATA]
    ldr x3, [x1, #16]    // mov rcx, [rsi + VAL_LEN]
es_exec_v10_nfn.sba_got:
    str x2, [x28, #48]    // data_ptr
    str x3, [x28, #56]    // data_len
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_mse_id
    add x2, x2, :lo12:sv10_mse_id
    mov w3, #8
    mov x4, x28
    call vm_hobj_get
    mov x0, x28
    call val_to_int
    mov w24, w8    // mse_id
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_is_audio
    add x2, x2, :lo12:sv10_is_audio
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    mov x0, x28
    call val_to_int
    mov w3, w8    // is_audio
    mov w0, w24
    ldr x1, [x28, #48]
    ldr x2, [x28, #56]
    call mse_append_buffer
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
// Fire "updateend" event on SourceBuffer!
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_updateend
    add x2, x2, :lo12:sv10_updateend
    mov w3, #9
    call _es_et_dispatch_type
    b es_exec_v10_nfn.done

// --- TrustedTypePolicy.{createHTML, createScript, createScriptURL} ---
es_exec_v10_nfn.v10_tt_call:
// Select rule callback name by nfn_id
    adrp x24, sv10_createHTML
    add x24, x24, :lo12:sv10_createHTML
    mov w3, #10
    cmp w23, #89    // cmp r14d, NFN_TT_SCRIPT
    b.ne es_exec_v10_nfn.ttc_chk_u
    adrp x24, sv10_createScript
    add x24, x24, :lo12:sv10_createScript
    mov w3, #12
    b es_exec_v10_nfn.ttc_go
es_exec_v10_nfn.ttc_chk_u:
    cmp w23, #90    // cmp r14d, NFN_TT_URL
    b.ne es_exec_v10_nfn.ttc_go
    adrp x24, sv10_createScrURL
    add x24, x24, :lo12:sv10_createScrURL
    mov w3, #15
es_exec_v10_nfn.ttc_go:
    str x3, [x28, #56]    // cb_name_len
    cbz x21, es_exec_v10_nfn.ttc_pass
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.ttc_pass
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, sv10_rules
    add x2, x2, :lo12:sv10_rules
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_v10_nfn.ttc_pass
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.ttc_pass
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]
    mov x2, x24
    ldr x3, [x28, #56]
    add x4, x28, #24
    call vm_hobj_get
    cbz w8, es_exec_v10_nfn.ttc_pass
    ldr w8, [x28, #24]    // mov eax, [rsp + 24 + VAL_TYPE]
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq es_exec_v10_nfn.ttc_invoke
    cmp w8, #18    // cmp eax, JVT_NATIVE_FN
    b.ne es_exec_v10_nfn.ttc_pass
es_exec_v10_nfn.ttc_invoke:
    mov x0, x19
    add x1, x28, #24
    mov x2, x28    // this = rules
    ldr x3, [x28, #64]
    ldr w4, [x28, #72]
    mov x5, x22
    call js_call_val
    b es_exec_v10_nfn.done
es_exec_v10_nfn.ttc_pass:
// Passthrough String(arg0)
    ldr x14, [x28, #72]
    cmp x14, #1
    b.lo es_exec_v10_nfn.done
    mov x0, x19
    ldr x1, [x28, #64]
    add x2, x28, #48
    add x3, x28, #56
    call val_to_str
    mov w14, #2    // mov dword [r13 + VAL_TYPE], JVT_STR
    str w14, [x22]
    ldr x8, [x28, #48]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax
    ldr x8, [x28, #56]
    str x8, [x22, #16]    // mov [r13 + VAL_LEN], rax
    b es_exec_v10_nfn.done

// --- ResizeObserver / IntersectionObserver .observe(target) ---
es_exec_v10_nfn.v10_obs_observe:
    cbz x21, es_exec_v10_nfn.done
    ldr w14, [x21]    // cmp dword [r12 + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne es_exec_v10_nfn.done
    mov x0, x19
    ldr w1, [x21, #8]    // mov esi, [r12 + VAL_DATA]
    adrp x2, sv10_cb
    add x2, x2, :lo12:sv10_cb
    mov w3, #4
    mov x4, x28
    call vm_hobj_get
    cbz w8, es_exec_v10_nfn.done
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_exec_v10_nfn.done
// Build entry { target, contentRect: { width:1280, height:720, top:0, left:0, right:1280, bottom:720 }, isIntersecting:true, intersectionRatio:1 }
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_v10_nfn.done
    mov w23, w8    // entry_id
    mov x0, x19
    call vm_hobj_new
    cmp w8, #0
    b.mi es_exec_v10_nfn.done
    mov w24, w8    // rect_id
    mov w14, #1    // mov dword [rsp + 24 + VAL_TYPE], JVT_INT
    str w14, [x28, #24]
    mov x14, #1280    // mov qword [rsp + 24 + VAL_DATA], 1280
    str x14, [x28, #32]
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_width
    add x2, x2, :lo12:sv10_width
    mov w3, #5
    add x4, x28, #24
    call vm_hobj_set
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_right
    add x2, x2, :lo12:sv10_right
    mov w3, #5
    add x4, x28, #24
    call vm_hobj_set
    mov x14, #720    // mov qword [rsp + 24 + VAL_DATA], 720
    str x14, [x28, #32]
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_height
    add x2, x2, :lo12:sv10_height
    mov w3, #6
    add x4, x28, #24
    call vm_hobj_set
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_bottom
    add x2, x2, :lo12:sv10_bottom
    mov w3, #6
    add x4, x28, #24
    call vm_hobj_set
    str xzr, [x28, #32]    // mov qword [rsp + 24 + VAL_DATA], 0
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_top
    add x2, x2, :lo12:sv10_top
    mov w3, #3
    add x4, x28, #24
    call vm_hobj_set
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_left
    add x2, x2, :lo12:sv10_left
    mov w3, #4
    add x4, x28, #24
    call vm_hobj_set
// Attach contentRect, isIntersecting, intersectionRatio, target onto entry
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    str x24, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r15
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_contentRect
    add x2, x2, :lo12:sv10_contentRect
    mov w3, #11
    add x4, x28, #24
    call vm_hobj_set
    mov w14, #3    // mov dword [rsp + 24 + VAL_TYPE], JVT_BOOL
    str w14, [x28, #24]
    mov x14, #1    // mov qword [rsp + 24 + VAL_DATA], 1
    str x14, [x28, #32]
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_isIntersect
    add x2, x2, :lo12:sv10_isIntersect
    mov w3, #14
    add x4, x28, #24
    call vm_hobj_set
    mov w14, #1    // mov dword [rsp + 24 + VAL_TYPE], JVT_INT
    str w14, [x28, #24]
    mov x14, #1    // mov qword [rsp + 24 + VAL_DATA], 1
    str x14, [x28, #32]
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_interRatio
    add x2, x2, :lo12:sv10_interRatio
    mov w3, #17
    add x4, x28, #24
    call vm_hobj_set
    ldr x14, [x28, #72]
    cmp x14, #1
    b.lo es_exec_v10_nfn.obs_arr
    mov x0, x19
    mov w1, w23
    adrp x2, s_target
    add x2, x2, :lo12:s_target
    mov w3, #6
    ldr x4, [x28, #64]
    call vm_hobj_set
es_exec_v10_nfn.obs_arr:
    mov x0, x19
    mov w1, #2
    call vm_harr_new
    cmp w8, #0
    b.mi es_exec_v10_nfn.done
    mov w24, w8
    mov w14, #8    // mov dword [rsp + 24 + VAL_TYPE], JVT_HOBJ
    str w14, [x28, #24]
    str x23, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r14
    mov x0, x19
    mov w1, w24
    add x2, x28, #24
    call vm_harr_push
// Enqueue microtask: cb([entry])
    mov w14, #9    // mov dword [rsp + 24 + VAL_TYPE], JVT_ARR
    str w14, [x28, #24]
    str x24, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r15
    mov x0, x19
    ldr w1, [x28, #8]    // mov esi, [rsp + VAL_DATA]  ; cb fn_idx
    mov w2, #-1
    add x3, x28, #24
    mov w4, #0
    call vm_enqueue_mt
    b es_exec_v10_nfn.done

es_exec_v10_nfn.v10_empty_arr:
    mov x0, x19
    mov w1, #2
    call vm_harr_new
    mov w14, #9    // mov dword [r13 + VAL_TYPE], JVT_ARR
    str w14, [x22]
    str x8, [x22, #8]    // mov [r13 + VAL_DATA], rax

es_exec_v10_nfn.done:
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Custom Elements v1 Registry & Lifecycle Engine
// ============================================================================

// Internal: _es_ce_lookup(rdi=name_ptr, rsi=name_len) -> rax = CeEntry* or 0
_es_ce_lookup:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x21, x0
    mov x22, x1
    adrp x16, g_ce_count
    ldr w23, [x16, :lo12:g_ce_count]
    mov w19, #0
_es_ce_lookup.l:
    cmp w19, w23
    b.hs _es_ce_lookup.miss
    mov x13, #48    // imul rax, rbx, CE_ENTRY_SIZE
    mul x8, x19, x13
    adrp x4, g_ce_table
    add x4, x4, :lo12:g_ce_table
    add x4, x4, x8
    // cmp dword [r8 + CE_ACTIVE], 0
    ldr w14, [x4, #40]
    cbz w14, _es_ce_lookup.n
    ldr x0, [x4]    // mov rdi, [r8 + CE_NAME_PTR]
    ldr w1, [x4, #8]    // mov esi, [r8 + CE_NAME_LEN]
    mov x2, x21
    mov x3, x22
    str x4, [x28, #-8]!
    call str_eq_ci
    ldr x4, [x28], #8
    cbz w8, _es_ce_lookup.n
    mov x8, x4
    b _es_ce_lookup.ret
_es_ce_lookup.n:
    add w19, w19, #1
    b _es_ce_lookup.l
_es_ce_lookup.miss:
    mov w8, #0
_es_ce_lookup.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: _es_ce_find_for_node(rdi=vm, esi=node_idx) -> rax = CeEntry* or 0
_es_ce_find_for_node:
    adrp x16, g_ce_count
    ldr w14, [x16, :lo12:g_ce_count]
    cbz w14, _es_ce_find_for_node.miss
    ldr x4, [x0]    // mov r8, [rdi + VM_DOC]
    cmp w1, #0
    b.mi _es_ce_find_for_node.miss
    ldr w15, [x4, #32]    // cmp esi, [r8 + DOC_NODE_COUNT]
    cmp w1, w15
    b.hs _es_ce_find_for_node.miss
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x8, w1
    lsl x8, x8, #7
    add x4, x5, x8
    ldr w14, [x4]    // cmp dword [r8 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne _es_ce_find_for_node.miss
    ldr w14, [x4, #4]    // cmp dword [r8 + NODE_TAG_ID], TAG_UNKNOWN
    cmp w14, #56
    b.ne _es_ce_find_for_node.miss
    ldr x0, [x4, #24]    // mov rdi, [r8 + NODE_TEXT_PTR]
    ldr w1, [x4, #32]    // mov esi, [r8 + NODE_TEXT_LEN]
    cbz x0, _es_ce_find_for_node.miss
    cmp w1, #0
    b.le _es_ce_find_for_node.miss
    b _es_ce_lookup
_es_ce_find_for_node.miss:
    mov w8, #0
    return

// Internal: _es_ce_upgrade_node(rdi=vm, esi=node_idx, rdx=ce_entry)
_es_ce_upgrade_node:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88    // [rsp..23]=tmp, [rsp+24..47]=this_node, [rsp+48..71]=ret_val
    mov x19, x0
    mov w21, w1
    mov x22, x2

    mov x0, x19
    mov w1, w21
    call vm_get_node_expando
    cmp w8, #0
    b.mi _es_ce_upgrade_node.done
    mov w23, w8    // expando_id

// Already upgraded?
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_ce_up
    add x2, x2, :lo12:sv10_ce_up
    mov w3, #7
    mov x4, x28
    call vm_hobj_get
    cbnz w8, _es_ce_upgrade_node.done

// Mark upgraded
    mov w14, #3    // mov dword [rsp + VAL_TYPE], JVT_BOOL
    str w14, [x28]
    mov x14, #1    // mov qword [rsp + VAL_DATA], 1
    str x14, [x28, #8]
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_ce_up
    add x2, x2, :lo12:sv10_ce_up
    mov w3, #7
    mov x4, x28
    call vm_hobj_set

// Bind expando.__proto__ = Ctor.prototype
    ldr w8, [x22, #12]    // mov eax, [r13 + CE_PROTO_ID]
    cmp w8, #0
    b.mi _es_ce_upgrade_node.call_ctor
    mov w14, #8    // mov dword [rsp + VAL_TYPE], JVT_HOBJ
    str w14, [x28]
    str x8, [x28, #8]    // mov [rsp + VAL_DATA], rax
    str xzr, [x28, #16]    // mov qword [rsp + VAL_LEN], 0
    mov x0, x19
    mov w1, w23
    adrp x2, sv10_proto_key
    add x2, x2, :lo12:sv10_proto_key
    mov w3, #9
    mov x4, x28
    call vm_hobj_set

_es_ce_upgrade_node.call_ctor:
// Invoke Ctor (or class constructor) with this = JVT_NODE(node_idx)
    mov w14, #4    // mov dword [rsp + 24 + VAL_TYPE], JVT_NODE
    str w14, [x28, #24]
    str x21, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r12
    str xzr, [x28, #40]    // mov qword [rsp + 24 + VAL_LEN], 0
    ldr w8, [x22, #16]    // mov eax, [r13 + CE_CTOR_VAL + VAL_TYPE]
    cmp w8, #5    // cmp eax, JVT_FN
    b.eq _es_ce_upgrade_node.cc_fn
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.ne _es_ce_upgrade_node.done
// Class HOBJ: look up "constructor" on class or prototype
    mov x0, x19
    ldr w1, [x22, #24]    // mov esi, [r13 + CE_CTOR_VAL + VAL_DATA]
    adrp x2, s_constructor
    add x2, x2, :lo12:s_constructor
    mov w3, #11
    mov x4, x28
    call vm_hobj_get
    cbnz w8, _es_ce_upgrade_node.cc_chk_fn
    ldr w1, [x22, #12]    // mov esi, [r13 + CE_PROTO_ID]
    cmp w1, #0
    b.mi _es_ce_upgrade_node.done
    mov x0, x19
    adrp x2, s_constructor
    add x2, x2, :lo12:s_constructor
    mov w3, #11
    mov x4, x28
    call vm_hobj_get
    cbz w8, _es_ce_upgrade_node.done
_es_ce_upgrade_node.cc_chk_fn:
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne _es_ce_upgrade_node.done
    mov x0, x19
    mov x1, x28
    b _es_ce_upgrade_node.cc_go
_es_ce_upgrade_node.cc_fn:
    mov x0, x19
    add x1, x22, #16    // lea rsi, [r13 + CE_CTOR_VAL]
_es_ce_upgrade_node.cc_go:
    ldr w24, [x19, #36]    // mov r15d, [rbx + VM_ERROR]
    add x2, x28, #24    // this = node
    mov w3, #0
    mov w4, #0
    add x5, x28, #48
    call js_call_val
    str w24, [x19, #36]    // mov [rbx + VM_ERROR], r15d  ; isolate upgrade errors from page script
_es_ce_upgrade_node.done:
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: _es_ce_define(rdi=vm, rsi=name_ptr, rdx=name_len, rcx=ctor_val)
_es_ce_define:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // [rsp..23]=tmp, [rsp+24]=entry_ptr
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3

    adrp x16, g_ce_count
    ldr w8, [x16, :lo12:g_ce_count]
    cmp w8, #64    // cmp eax, CE_MAX_DEFS
    b.hs _es_ce_define.done
// Duplicate name?
    mov x0, x21
    mov x1, x22
    call _es_ce_lookup
    cbnz x8, _es_ce_define.done

// Duplicate lowercase name into VM arena
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call vm_arena_strdup
    cbz x8, _es_ce_define.done
    mov x24, x8
    mov w3, #0
_es_ce_define.lc:
    cmp x3, x22
    b.hs _es_ce_define.store
    ldrb w2, [x24, x3]
    and w14, w2, #0xff
    cmp w14, #65
    b.lo _es_ce_define.lcn
    and w14, w2, #0xff
    cmp w14, #90
    b.hi _es_ce_define.lcn
    orr w14, w2, #0x20
    bfi x2, x14, #0, #8
    strb w2, [x24, x3]
_es_ce_define.lcn:
    add x3, x3, #1
    b _es_ce_define.lc

_es_ce_define.store:
    adrp x16, g_ce_count
    ldr w8, [x16, :lo12:g_ce_count]
    adrp x16, g_ce_count
    ldr w14, [x16, :lo12:g_ce_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_ce_count]
    mov x13, #48    // imul rax, CE_ENTRY_SIZE
    mul x8, x8, x13
    adrp x4, g_ce_table
    add x4, x4, :lo12:g_ce_table
    add x4, x4, x8
    str x4, [x28, #24]
    str x24, [x4]    // mov [r8 + CE_NAME_PTR], r15
    str w22, [x4, #8]    // mov [r8 + CE_NAME_LEN], r13d
    mov w14, #-1    // mov dword [r8 + CE_PROTO_ID], -1
    str w14, [x4, #12]
    mov w14, #1    // mov dword [r8 + CE_ACTIVE], 1
    str w14, [x4, #40]
    add x0, x4, #16    // lea rdi, [r8 + CE_CTOR_VAL]
    mov x1, x23
    call val_copy

// Resolve Ctor.prototype HOBJ id (for both JVT_HOBJ class and JVT_FN function)
    ldr w8, [x23]    // mov eax, [r14 + VAL_TYPE]
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq _es_ce_define.gp_hobj
    cmp w8, #5    // cmp eax, JVT_FN
    b.ne _es_ce_define.upgrade_all
    mov x0, x19
    ldr w1, [x23, #8]    // mov esi, [r14 + VAL_DATA]
    call vm_get_fn_obj
    cmp w8, #0
    b.mi _es_ce_define.upgrade_all
    b _es_ce_define.gp_lookup
_es_ce_define.gp_hobj:
    ldr w8, [x23, #8]    // mov eax, [r14 + VAL_DATA]
_es_ce_define.gp_lookup:
    mov x0, x19
    mov w1, w8
    adrp x2, s_prototype
    add x2, x2, :lo12:s_prototype
    mov w3, #9
    mov x4, x28
    call vm_hobj_get
    cbz w8, _es_ce_define.upgrade_all
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_HOBJ
    cmp w14, #8
    b.ne _es_ce_define.upgrade_all
    ldr w8, [x28, #8]    // mov eax, [rsp + VAL_DATA]
    ldr x4, [x28, #24]
    str w8, [x4, #12]    // mov [r8 + CE_PROTO_ID], eax

_es_ce_define.upgrade_all:
// Upgrade all existing matching nodes in document & fire connectedCallback!
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    ldr w23, [x8, #32]    // mov r14d, [rax + DOC_NODE_COUNT]
    mov w24, #0
_es_ce_define.up_l:
    cmp w24, w23
    b.hs _es_ce_define.done
    mov x0, x19
    mov w1, w24
    call _es_ce_find_for_node
    ldr x15, [x28, #24]
    cmp x8, x15
    b.ne _es_ce_define.up_n
    mov x0, x19
    mov w1, w24
    mov x2, x8
    call _es_ce_upgrade_node
// Call connectedCallback if node has a parent (connected in DOM)
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x3, w24
    lsl x3, x3, #7
    add x16, x5, x3    // cmp dword [r9 + rcx + NODE_PARENT], 0
    ldr w14, [x16, #8]
    cmp w14, #0
    b.lt _es_ce_define.up_n
    mov x0, x19
    mov w1, w24
    adrp x2, sv10_connectedCb
    add x2, x2, :lo12:sv10_connectedCb
    mov w3, #17
    call _es_ce_invoke_simple
_es_ce_define.up_n:
    add w24, w24, #1
    b _es_ce_define.up_l

_es_ce_define.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// Internal: _es_ce_invoke_simple(rdi=vm, esi=node_idx, rdx=cb_name, ecx=cb_len)
_es_ce_invoke_simple:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #80    // [rsp..23]=cb_val, [rsp+24..47]=this_node, [rsp+48..71]=ret_val
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov w23, w3
    mov x0, x19
    mov w1, w21
    call vm_get_node_expando
    cmp w8, #0
    b.mi _es_ce_invoke_simple.done
    mov x0, x19
    mov w1, w8
    mov x2, x22
    mov x3, x23
    mov x4, x28
    call vm_hobj_get
    cbz w8, _es_ce_invoke_simple.done
    ldr w14, [x28]    // cmp dword [rsp + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne _es_ce_invoke_simple.done
    mov w14, #4    // mov dword [rsp + 24 + VAL_TYPE], JVT_NODE
    str w14, [x28, #24]
    str x21, [x28, #32]    // mov [rsp + 24 + VAL_DATA], r12
    str xzr, [x28, #40]    // mov qword [rsp + 24 + VAL_LEN], 0
    mov x0, x19
    mov x1, x28
    add x2, x28, #24
    mov w3, #0
    mov w4, #0
    add x5, x28, #48
    call js_call_val
_es_ce_invoke_simple.done:
    add x28, x28, #80
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Exported: es_ce_upgrade_if_defined(rdi=vm, esi=node_idx)
es_ce_upgrade_if_defined:
    adrp x16, g_ce_count
    ldr w14, [x16, :lo12:g_ce_count]
    cbz w14, es_ce_upgrade_if_defined.ret_fast
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, w1
    call _es_ce_find_for_node
    cbz x8, es_ce_upgrade_if_defined.done
    mov x0, x19
    mov w1, w21
    mov x2, x8
    call _es_ce_upgrade_node
es_ce_upgrade_if_defined.done:
    ldp x21, x19, [x28], #16
es_ce_upgrade_if_defined.ret_fast:
    return

// Exported: es_ce_on_connect(rdi=vm, esi=node_idx)
es_ce_on_connect:
    adrp x16, g_ce_count
    ldr w14, [x16, :lo12:g_ce_count]
    cbz w14, es_ce_on_connect.ret_fast
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov x0, x19
    mov w1, w21
    call _es_ce_find_for_node
    cbz x8, es_ce_on_connect.walk_ch
    mov x0, x19
    mov w1, w21
    mov x2, x8
    call _es_ce_upgrade_node
    mov x0, x19
    mov w1, w21
    adrp x2, sv10_connectedCb
    add x2, x2, :lo12:sv10_connectedCb
    mov w3, #17
    call _es_ce_invoke_simple
es_ce_on_connect.walk_ch:
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr w15, [x4, #32]    // cmp r12d, [r8 + DOC_NODE_COUNT]
    cmp w21, w15
    b.hs es_ce_on_connect.done
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x5, x3    // mov r13d, [r9 + rcx + NODE_FIRST_CHILD]
    ldr w22, [x16, #12]
es_ce_on_connect.cl:
    cmp w22, #0
    b.mi es_ce_on_connect.done
    mov x0, x19
    mov w1, w22
    call es_ce_on_connect
    ldr x4, [x19]    // mov r8, [rbx + VM_DOC]
    ldr x5, [x4, #24]    // mov r9, [r8 + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    add x16, x5, x3    // mov r13d, [r9 + rcx + NODE_NEXT_SIBLING]
    ldr w22, [x16, #20]
    b es_ce_on_connect.cl
es_ce_on_connect.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
es_ce_on_connect.ret_fast:
    return

// Exported: es_ce_on_disconnect(rdi=vm, esi=node_idx)
es_ce_on_disconnect:
    adrp x16, g_ce_count
    ldr w14, [x16, :lo12:g_ce_count]
    cbz w14, es_ce_on_disconnect.ret_fast
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov w21, w1
    call _es_ce_find_for_node
    cbz x8, es_ce_on_disconnect.done
    mov x0, x19
    mov w1, w21
    adrp x2, sv10_disconnCb
    add x2, x2, :lo12:sv10_disconnCb
    mov w3, #20
    call _es_ce_invoke_simple
es_ce_on_disconnect.done:
    ldp x21, x19, [x28], #16
es_ce_on_disconnect.ret_fast:
    return

// Exported: es_ce_on_attr(rdi=vm, esi=node_idx, rdx=name_p, rcx=name_l, r8=old_p, r9=old_l, [rsp+8]=new_p, [rsp+16]=new_l)
es_ce_on_attr:
    adrp x16, g_ce_count
    ldr w14, [x16, :lo12:g_ce_count]
    cbz w14, es_ce_on_attr.ret_fast
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// [rsp..71]=args[3], [rsp+72..95]=cb_val, [rsp+96..119]=this_node, [rsp+120..143]=ret_val, [rsp+144..167]=obs_val
    sub x28, x28, #184
    mov x19, x0
    mov w21, w1
    mov x22, x2    // name_p
    mov x23, x3    // name_l
    str x4, [x28, #168]    // old_p
    str x5, [x28, #176]    // old_l

    mov x0, x19
    mov w1, w21
    call _es_ce_find_for_node
    cbz x8, es_ce_on_attr.done
    mov x24, x8    // CeEntry*

// Check static observedAttributes on Ctor (if defined as an array, require match!)
    ldr w8, [x24, #16]    // mov eax, [r15 + CE_CTOR_VAL + VAL_TYPE]
    cmp w8, #8    // cmp eax, JVT_HOBJ
    b.eq es_ce_on_attr.oa_hobj
    cmp w8, #5    // cmp eax, JVT_FN
    b.ne es_ce_on_attr.call_cb
    mov x0, x19
    ldr w1, [x24, #24]    // mov esi, [r15 + CE_CTOR_VAL + VAL_DATA]
    call vm_get_fn_obj
    cmp w8, #0
    b.mi es_ce_on_attr.call_cb
    b es_ce_on_attr.oa_get
es_ce_on_attr.oa_hobj:
    ldr w8, [x24, #24]    // mov eax, [r15 + CE_CTOR_VAL + VAL_DATA]
es_ce_on_attr.oa_get:
    mov x0, x19
    mov w1, w8
    adrp x2, sv10_obsAttrs
    add x2, x2, :lo12:sv10_obsAttrs
    mov w3, #18
    add x4, x28, #144
    call vm_hobj_get
    cbz w8, es_ce_on_attr.call_cb
    ldr w14, [x28, #144]    // cmp dword [rsp + 144 + VAL_TYPE], JVT_ARR
    cmp w14, #9
    b.ne es_ce_on_attr.call_cb
    ldr w4, [x28, #152]    // mov r8d, [rsp + 144 + VAL_DATA]
    mov x8, x4
    lsl x8, x8, #5
    add x16, x19, x8    // mov r9d, [rbx + VM_ARRS_OFF + rax + HARR_LEN]
    add x16, x16, #3686400
    ldr w5, [x16, #3328]
    mov w3, #0
es_ce_on_attr.oa_l:
    cmp w3, w5
    b.hs es_ce_on_attr.done    // not in observedAttributes -> skip!
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    mov x0, x19
    mov w1, w4
    mov w2, w3
    add x3, x28, #96
    call vm_harr_get
    ldr w14, [x28, #96]    // cmp dword [rsp + 24 + 72 + VAL_TYPE], JVT_STR
    cmp w14, #2
    b.ne es_ce_on_attr.oa_n
    ldr x0, [x28, #104]    // mov rdi, [rsp + 24 + 72 + VAL_DATA]
    ldr x1, [x28, #112]    // mov rsi, [rsp + 24 + 72 + VAL_LEN]
    mov x2, x22
    mov x3, x23
    call str_eq_ci
    cbnz w8, es_ce_on_attr.oa_hit
es_ce_on_attr.oa_n:
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    add w3, w3, #1
    b es_ce_on_attr.oa_l
es_ce_on_attr.oa_hit:
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8

es_ce_on_attr.call_cb:
    mov x0, x19
    mov w1, w21
    call vm_get_node_expando
    cmp w8, #0
    b.mi es_ce_on_attr.done
    mov x0, x19
    mov w1, w8
    adrp x2, sv10_attrChgCb
    add x2, x2, :lo12:sv10_attrChgCb
    mov w3, #24
    add x4, x28, #72
    call vm_hobj_get
    cbz w8, es_ce_on_attr.done
    ldr w14, [x28, #72]    // cmp dword [rsp + 72 + VAL_TYPE], JVT_FN
    cmp w14, #5
    b.ne es_ce_on_attr.done
// args[0] = name
    mov w14, #2    // mov dword [rsp + 0 + VAL_TYPE], JVT_STR
    str w14, [x28]
    str x22, [x28, #8]    // mov [rsp + 0 + VAL_DATA], r13
    str x23, [x28, #16]    // mov [rsp + 0 + VAL_LEN], r14
// args[1] = oldVal or null
    ldr x14, [x28, #168]
    cbz x14, es_ce_on_attr.oa_old_null
    mov w14, #2    // mov dword [rsp + VAL_SIZE + VAL_TYPE], JVT_STR
    str w14, [x28, #24]
    ldr x8, [x28, #168]
    str x8, [x28, #32]    // mov [rsp + VAL_SIZE + VAL_DATA], rax
    ldr x8, [x28, #176]
    str x8, [x28, #40]    // mov [rsp + VAL_SIZE + VAL_LEN], rax
    b es_ce_on_attr.oa_new
es_ce_on_attr.oa_old_null:
    add x0, x28, #24    // lea rdi, [rsp + VAL_SIZE]
    call val_set_js_null
es_ce_on_attr.oa_new:
// args[2] = newVal ([rbp+16] = new_p, [rbp+24] = new_l)
    mov w14, #2    // mov dword [rsp + 2*VAL_SIZE + VAL_TYPE], JVT_STR
    str w14, [x28, #48]
    ldr x8, [x20, #16]
    str x8, [x28, #56]    // mov [rsp + 2*VAL_SIZE + VAL_DATA], rax
    ldr x8, [x20, #24]
    str x8, [x28, #64]    // mov [rsp + 2*VAL_SIZE + VAL_LEN], rax
    mov w14, #4    // mov dword [rsp + 96 + VAL_TYPE], JVT_NODE
    str w14, [x28, #96]
    str x21, [x28, #104]    // mov [rsp + 96 + VAL_DATA], r12
    str xzr, [x28, #112]    // mov qword [rsp + 96 + VAL_LEN], 0
    mov x0, x19
    add x1, x28, #72
    add x2, x28, #96
    mov x3, x28
    mov w4, #3
    add x5, x28, #120
    call js_call_val
es_ce_on_attr.done:
    add x28, x28, #184
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
es_ce_on_attr.ret_fast:
    return

// Exported: es_mse_on_video_src(rdi=vm, esi=node_idx, rdx=url_ptr, rcx=url_len)
// When video.src = "blob:assemblium/<mse_id>", calls mse_bind_node and fires "sourceopen"!
es_mse_on_video_src:
    cmp x3, #17
    b.lo es_mse_on_video_src.ret_fast
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #24
    mov x19, x0
    mov w21, w1    // video node_idx
    mov x22, x2    // url_ptr
    mov x23, x3    // url_len
    mov x0, x22
    adrp x1, sv10_blob_pfx
    add x1, x1, :lo12:sv10_blob_pfx
    mov w2, #16
    call str_casecmp
    cbnz x8, es_mse_on_video_src.done
    add x0, x22, #16
    sub x1, x23, #16
    mov x2, x28
    call dec_to_i64
    ldr w22, [x28]    // mse_id
    mov w0, w22
    mov w1, w21
    call mse_bind_node
    ldr x8, [x19]    // mov rax, [rbx + VM_DOC]
    mov w14, #1    // mov dword [rax + DOC_DIRTY], 1
    str w14, [x8, #132]
// Fire "sourceopen" on the bound MediaSource object!
    cmp w22, #16
    b.hs es_mse_on_video_src.done
    adrp x3, g_mse_hobjs
    add x3, x3, :lo12:g_mse_hobjs
    ldr w1, [x3, x22, lsl #2]
    cmp w1, #0
    b.mi es_mse_on_video_src.done
    mov x0, x19
    adrp x2, sv10_sourceopen
    add x2, x2, :lo12:sv10_sourceopen
    mov w3, #10
    call _es_et_dispatch_type
es_mse_on_video_src.done:
    add x28, x28, #24
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
es_mse_on_video_src.ret_fast:
    return

