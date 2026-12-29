// Translated from src/net/cdp.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/cdp.asm - Chrome DevTools Protocol (CDP) + RFC 6455 WebSocket + SHA-1 + Base64
// Assemblium - 100% Pure x86-64 Assembly Web Browser

// Buffer layout inside the 2 MB demand-paged CDP_IO_BUF

// Local fields stored in reserved tail of CdpState (offsets 32..63 of CDP_SIZE=64)

// Syscall, memory, and string helpers

// Browser / DOM / JS / Render / A11y / Cookie externs

// Multi-tab target table slot (256 bytes x MAX_TABS=8 in .bss)

.section .rodata, "a", %progbits
.balign 4

b64_table:
    .ascii "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
hex_digits_lc:
    .ascii "0123456789abcdef"

ws_guid:
    .ascii "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

hdr_crlfcrlf:
    .byte 13, 10, 13, 10
hdr_ws_key:
    .ascii "sec-websocket-key:"
hdr_upgrade:
    .ascii "upgrade:"

req_json_ver:
    .ascii "GET /json/version"
req_json_list:
    .ascii "GET /json/list"
req_json_root:
    .ascii "GET /json"

http_101_pre:
    .ascii "HTTP/1.1 101 Switching Protocols"
    .byte 13, 10
    .ascii "Upgrade: websocket"
    .byte 13, 10
    .ascii "Connection: Upgrade"
    .byte 13, 10
    .ascii "Sec-WebSocket-Accept: "
    .byte 0
http_crlfcrlf:
    .byte 13, 10, 13, 10, 0

http_200_pre:
    .ascii "HTTP/1.1 200 OK"
    .byte 13, 10
    .ascii "Content-Type: application/json"
    .byte 13, 10
    .ascii "Content-Length: "
    .byte 0
http_200_mid:
    .byte 13, 10
    .ascii "Connection: close"
    .byte 13, 10, 13, 10, 0

http_404_resp:
    .ascii "HTTP/1.1 404 Not Found"
    .byte 13, 10
    .ascii "Content-Length: 0"
    .byte 13, 10
    .ascii "Connection: close"
    .byte 13, 10, 13, 10

// /json/version fragments
j_ver_pre:
    .ascii "{\042Browser\042:\042Assemblium/0.10.1\042,\042Protocol-Version\042:\0421.3\042,"
    .ascii "\042User-Agent\042:\042Assemblium/0.10.1 (aarch64; Pure ASM)\042,"
    .ascii "\042V8-Version\042:\0420.10.1-asm\042,"
    .ascii "\042webSocketDebuggerUrl\042:\042ws://127.0.0.1:"
    .byte 0
j_ver_ws_suf:
    .ascii "/devtools/browser/1\042}"
    .byte 0

// /json/list fragments
j_list_item_p1:
    .ascii "{\042description\042:\042\042,\042devtoolsFrontendUrl\042:\042\042,\042id\042:\042"
    .byte 0
j_list_item_p2:
    .ascii "\042,\042title\042:\042"
    .byte 0
j_list_mid1:
    .ascii "\042,\042type\042:\042page\042,\042url\042:\042"
    .byte 0
j_list_mid2:
    .ascii "\042,\042webSocketDebuggerUrl\042:\042ws://127.0.0.1:"
    .byte 0
j_list_item_p3:
    .ascii "/devtools/page/"
    .byte 0
j_list_item_p4:
    .ascii "\042}"
    .byte 0

s_dev_browser:
    .ascii "/devtools/browser"
s_def_title:
    .ascii "Assemblium"
s_about_blank:
    .ascii "about:blank"
s_page1:
    .ascii "PAGE1"
    .byte 0
s_s1:
    .ascii "S1"
    .byte 0
s_page_pre:
    .ascii "page-"
    .byte 0
s_slash:
    .byte 0x2f, 0

// JSON-RPC keys
k_id:
    .ascii "id"
k_method:
    .ascii "method"
k_params:
    .ascii "params"
k_sessionId:
    .ascii "sessionId"
k_url:
    .ascii "url"
k_selector:
    .ascii "selector"
k_nodeId:
    .ascii "nodeId"
k_backendId:
    .ascii "backendNodeId"
k_objectId:
    .ascii "objectId"
k_expression:
    .ascii "expression"
k_fn_decl:
    .ascii "functionDeclaration"
k_ret_by_val:
    .ascii "returnByValue"
k_world_name:
    .ascii "worldName"
k_edits:
    .ascii "edits"
k_text:
    .ascii "text"
k_type:
    .ascii "type"
k_x:
    .byte 0x78
k_y:
    .byte 0x79
k_deltaY:
    .ascii "deltaY"
k_key:
    .ascii "key"
k_width:
    .ascii "width"
k_height:
    .ascii "height"
k_name:
    .ascii "name"
k_value:
    .ascii "value"
k_domain:
    .ascii "domain"
k_path:
    .ascii "path"
k_secure:
    .ascii "secure"
k_httpOnly:
    .ascii "httpOnly"
k_cookies:
    .ascii "cookies"
k_targetId:
    .ascii "targetId"

// Attribute / input / event keyword literals
ca_href:
    .ascii "href"
ca_type:
    .ascii "type"
ca_value:
    .ascii "value"
ca_checked:
    .ascii "checked"
cv_checkbox:
    .ascii "checkbox"
cv_radio:
    .ascii "radio"
cv_submit:
    .ascii "submit"
cv_button:
    .ascii "button"
cv_mouseMoved:
    .ascii "mouseMoved"
cv_mousePress:
    .ascii "mousePressed"
cv_mouseRel:
    .ascii "mouseReleased"
cv_mouseWheel:
    .ascii "mouseWheel"
cv_keyUp:
    .ascii "keyUp"
cv_Backspace:
    .ascii "Backspace"
cv_Enter:
    .ascii "Enter"

// CDP method names
m_browser_ver:
    .ascii "Browser.getVersion"
m_browser_ctxs:
    .ascii "Browser.getBrowserContexts"
m_set_auto_att:
    .ascii "Target.setAutoAttach"
m_set_discover:
    .ascii "Target.setDiscoverTargets"
m_get_targets:
    .ascii "Target.getTargets"
m_get_tgt_info:
    .ascii "Target.getTargetInfo"
m_attach_tgt:
    .ascii "Target.attachToTarget"
m_create_tgt:
    .ascii "Target.createTarget"
m_close_tgt:
    .ascii "Target.closeTarget"
m_page_enable:
    .ascii "Page.enable"
m_page_ftree:
    .ascii "Page.getFrameTree"
m_page_lce:
    .ascii "Page.setLifecycleEventsEnabled"
m_page_addscr:
    .ascii "Page.addScriptToEvaluateOnNewDocument"
m_page_isow:
    .ascii "Page.createIsolatedWorld"
m_page_metrics:
    .ascii "Page.getLayoutMetrics"
m_page_nav:
    .ascii "Page.navigate"
m_page_shot:
    .ascii "Page.captureScreenshot"
m_rt_enable:
    .ascii "Runtime.enable"
m_rt_eval:
    .ascii "Runtime.evaluate"
m_rt_callfn:
    .ascii "Runtime.callFunctionOn"
m_dom_doc:
    .ascii "DOM.getDocument"
m_dom_qs:
    .ascii "DOM.querySelector"
m_dom_qsa:
    .ascii "DOM.querySelectorAll"
m_dom_outer:
    .ascii "DOM.getOuterHTML"
m_dom_box:
    .ascii "DOM.getBoxModel"
m_dom_quads:
    .ascii "DOM.getContentQuads"
m_dom_desc:
    .ascii "DOM.describeNode"
m_dom_resolve:
    .ascii "DOM.resolveNode"
m_css_set_txt:
    .ascii "CSS.setStyleTexts"
m_a11y_tree:
    .ascii "Accessibility.getFullAXTree"
m_inp_mouse:
    .ascii "Input.dispatchMouseEvent"
m_inp_key:
    .ascii "Input.dispatchKeyEvent"
m_inp_text:
    .ascii "Input.insertText"
m_emu_metrics:
    .ascii "Emulation.setDeviceMetricsOverride"
m_net_getck:
    .ascii "Network.getCookies"
m_sto_getck:
    .ascii "Storage.getCookies"
m_net_setck:
    .ascii "Network.setCookie"
m_net_setcks:
    .ascii "Network.setCookies"
m_sto_setcks:
    .ascii "Storage.setCookies"
m_net_delck:
    .ascii "Network.deleteCookies"

// Playwright expression pattern detectors
p_commonjs:
    .ascii "__commonJS"
p_util_eval:
    .ascii "utilityScript.evaluate("
p_inner_width:
    .ascii "window.innerWidth"
p_h_result:
    .ascii "=> h.result"
p_prep_shot:
    .ascii "inPagePrepareForScreenshots"
p_fonts_ready:
    .ascii "document.fonts.ready"
p_cleanup_shot:
    .ascii "__pwCleanupScreenshot"
p_doc_title:
    .ascii "document.title"
p_pw_qsa:
    .ascii "injected2.querySelectorAll("
p_pw_r_box:
    .ascii "r.box"
p_pw_r_att:
    .ascii "r.attached"
p_pw_r_elem:
    .ascii "r.element"
p_pw_fill:
    .ascii "injected.fill("
p_pw_chk_st:
    .ascii "checkElementStates"
p_pw_hit_int:
    .ascii "setupHitTargetInterceptor"
p_pw_h_stop:
    .ascii "h.stop()"
p_pw_scroll:
    .ascii "scrollIntoView"
p_pw_vp_wh:
    .ascii "width: innerWidth"
p_pw_bdr_w:
    .ascii "getElementBorderWidth"
p_pw_exp_hit:
    .ascii "expectHitTarget"
p_pw_is_conn:
    .ascii "isConnected"
p_pw_focus_n:
    .ascii "focusNode"
p_pw_preview:
    .ascii "previewNode"
p_pw_bcr:
    .ascii "getBoundingClientRect"
p_pw_txt_cnt:
    .ascii "textContent"
p_pw_inp_val:
    .ascii ".value"
p_pw_el_len:
    .ascii "=> elements.length"
p_node_pre:
    .ascii "\042node-"
p_res_pre:
    .ascii "\042res-"
p_res_none:
    .ascii "\042res-none\042"
p_src_comma:
    .ascii "\042source\042,\042"
p_src_colon:
    .ascii "\042source\042:\042"
p_arrow:
    .ascii "=>"
p_function:
    .ascii "function"
p_return:
    .ascii "return"
p_true:
    .ascii "true"
p_false:
    .ascii "false"
p_null:
    .ascii "null"
p_undefined:
    .ascii "undefined"

// CDP JSON response & event fragments
r_id_pre:
    .ascii "{\042id\042:"
    .byte 0
r_sid_mid:
    .ascii ",\042sessionId\042:\042"
    .byte 0
r_quote:
    .byte 0x22, 0
r_browser_ver:
    .ascii ",\042result\042:{\042protocolVersion\042:\0421.3\042,\042product\042:\042Assemblium/0.10.1\042,"
    .ascii "\042revision\042:\042v0.10.1\042,\042userAgent\042:\042Assemblium/0.10.1 (aarch64; Pure ASM)\042,"
    .ascii "\042jsVersion\042:\0420.10.1-asm\042}}"
    .byte 0
r_browser_ctxs:
    .ascii ",\042result\042:{\042browserContextIds\042:[]}}"
    .byte 0
r_targets_open:
    .ascii ",\042result\042:{\042targetInfos\042:["
    .byte 0
r_tgt_item_p1:
    .ascii "{\042targetId\042:\042"
    .byte 0
r_tgt_item_p2:
    .ascii "\042,\042type\042:\042page\042,\042title\042:\042"
    .byte 0
r_targets_mid:
    .ascii "\042,\042url\042:\042"
    .byte 0
r_tgt_item_p3:
    .ascii "\042,\042attached\042:true,\042canAccessOpener\042:false,\042browserContextId\042:\042DEFAULT\042}"
    .byte 0
r_targets_close:
    .ascii "]}}"
    .byte 0
r_tgt_info_pre:
    .ascii ",\042result\042:{\042targetInfo\042:{\042targetId\042:\042PAGE1\042,\042type\042:\042page\042,\042title\042:\042"
    .byte 0
r_tgt_info_suf:
    .ascii "\042,\042attached\042:true,\042canAccessOpener\042:false,\042browserContextId\042:\042DEFAULT\042}}}"
    .byte 0
r_attach_pre:
    .ascii ",\042result\042:{\042sessionId\042:\042"
    .byte 0
r_attach_suf:
    .ascii "\042}}"
    .byte 0
r_createtgt_pre:
    .ascii ",\042result\042:{\042targetId\042:\042"
    .byte 0
r_createtgt_suf:
    .ascii "\042}}"
    .byte 0
r_success_true:
    .ascii ",\042result\042:{\042success\042:true}}"
    .byte 0
r_res_colon:
    .ascii ",\042result\042:"
    .byte 0
r_close_brace:
    .byte 0x7d, 0
r_cookies_pre:
    .ascii ",\042result\042:{\042cookies\042:"
    .byte 0
r_cookies_exp:
    .ascii ",\042expires\042:-1"
r_cookies_suf:
    .ascii "}}"
    .byte 0
r_box_p1:
    .ascii ",\042result\042:{\042model\042:{\042content\042:["
    .byte 0
r_box_p2:
    .ascii "],\042padding\042:["
    .byte 0
r_box_p3:
    .ascii "],\042border\042:["
    .byte 0
r_box_p4:
    .ascii "],\042margin\042:["
    .byte 0
r_box_p5:
    .ascii "],\042width\042:"
    .byte 0
r_box_p6:
    .ascii ",\042height\042:"
    .byte 0
r_box_p7:
    .ascii "}}}"
    .byte 0
r_quads_pre:
    .ascii ",\042result\042:{\042quads\042:[["
    .byte 0
r_quads_suf:
    .ascii "]]}}"
    .byte 0
r_desc_pre:
    .ascii ",\042result\042:{\042node\042:{\042nodeId\042:"
    .byte 0
r_desc_mid:
    .ascii ",\042backendNodeId\042:"
    .byte 0
r_desc_suf:
    .ascii ",\042nodeType\042:1,\042nodeName\042:\042DIV\042,\042localName\042:\042div\042,\042nodeValue\042:\042\042,\042frameId\042:\0421\042}}}"
    .byte 0
r_resnode_pre:
    .ascii ",\042result\042:{\042object\042:{\042type\042:\042object\042,\042subtype\042:\042node\042,\042objectId\042:\042node-"
    .byte 0
r_resnode_suf:
    .ascii "\042}}}"
    .byte 0
r_node_err:
    .ascii ",\042error\042:{\042code\042:-32000,\042message\042:\042Could not find node with given id\042}}"
    .byte 0
r_pw_res_pre:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042objectId\042:\042res-"
    .byte 0
r_pw_node_pre:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042subtype\042:\042node\042,\042objectId\042:\042node-"
    .byte 0
r_pw_id_suf:
    .ascii "\042}}}"
    .byte 0
r_pw_hit_obj:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042objectId\042:\042hit-1\042}}}"
    .byte 0
r_pw_att_true:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042value\042:[\042o\042,\042log\042,\042\042,\042visible\042,true,\042attached\042,true]}}}"
    .byte 0
r_pw_att_false:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042value\042:[\042o\042,\042log\042,\042\042,\042visible\042,false,\042attached\042,false]}}}"
    .byte 0
r_pw_needsinp:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042string\042,\042value\042:\042needsinput\042}}}"
    .byte 0
r_pw_done_str:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042string\042,\042value\042:\042done\042}}}"
    .byte 0
r_pw_bdr_zero:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042value\042:[\042o\042,\042left\042,0,\042top\042,0]}}}"
    .byte 0
r_pw_bool_true:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042boolean\042,\042value\042:true}}}"
    .byte 0
r_pw_prev_str:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042string\042,\042value\042:\042JSHandle@node\042}}}"
    .byte 0
r_pw_no_res:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042string\042,\042value\042:\042--playwright--no--result--value--\042}}}"
    .byte 0
r_pw_vp_p1:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042value\042:[\042o\042,\042width\042,"
    .byte 0
r_pw_vp_p2:
    .ascii ",\042height\042,"
    .byte 0
r_pw_vp_p3:
    .ascii "]}}}"
    .byte 0
r_pw_box_p1:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042value\042:[\042o\042,\042log\042,\042\042,\042success\042,true,\042box\042,[\042o\042,\042x\042,"
    .byte 0
r_pw_box_p2:
    .ascii ",\042y\042,"
    .byte 0
r_pw_box_p3:
    .ascii ",\042width\042,"
    .byte 0
r_pw_box_p4:
    .ascii ",\042height\042,"
    .byte 0
r_pw_box_p5:
    .ascii "]]}}}"
    .byte 0
r_pw_wf_pre:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042value\042:[\042o\042,\042log\042,\042\042,\042success\042,true,\042value\042,[\042o\042,\042result\042,\042"
    .byte 0
r_pw_wf_suf:
    .ascii "\042]]}}}"
    .byte 0
r_pw_wf_fail:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042value\042:[\042o\042,\042success\042,false]}}}"
    .byte 0
r_pw_bcr_p1:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042value\042:{\042x\042:"
    .byte 0
r_pw_bcr_p2:
    .ascii ",\042y\042:"
    .byte 0
r_pw_bcr_p3:
    .ascii ",\042width\042:"
    .byte 0
r_pw_bcr_p4:
    .ascii ",\042height\042:"
    .byte 0
r_pw_bcr_p5:
    .ascii "}}}"
    .byte 0
r_empty_res:
    .ascii ",\042result\042:{}}"
    .byte 0
r_addscr_res:
    .ascii ",\042result\042:{\042identifier\042:\0421\042}}"
    .byte 0
r_isow_pre:
    .ascii ",\042result\042:{\042executionContextId\042:"
    .byte 0
r_isow_suf:
    .ascii "}}"
    .byte 0
r_ftree_pre:
    .ascii ",\042result\042:{\042frameTree\042:{\042frame\042:{\042id\042:\0421\042,\042loaderId\042:\042L1\042,\042url\042:\042"
    .byte 0
r_ftree_suf:
    .ascii "\042,\042domainAndRegistry\042:\042\042,\042securityOrigin\042:\042http://127.0.0.1\042,"
    .ascii "\042mimeType\042:\042text/html\042,\042adFrameStatus\042:{\042adFrameType\042:\042none\042},"
    .ascii "\042secureContextType\042:\042Secure\042,\042crossOriginIsolatedContextType\042:\042NotIsolated\042,"
    .ascii "\042gatedAPIFeatures\042:[]}}}}"
    .byte 0
r_nav_pre:
    .ascii ",\042result\042:{\042frameId\042:\0421\042,\042loaderId\042:\042L"
    .byte 0
r_nav_suf:
    .ascii "\042}}"
    .byte 0
r_shot_pre:
    .ascii ",\042result\042:{\042data\042:\042"
    .byte 0
r_shot_suf:
    .ascii "\042}}"
    .byte 0
r_shot_err:
    .ascii ",\042error\042:{\042code\042:-32000,\042message\042:\042Screenshot failed\042}}"
    .byte 0
r_doc_pre:
    .ascii ",\042result\042:{\042root\042:{\042nodeId\042:1,\042backendNodeId\042:1,\042nodeType\042:9,"
    .ascii "\042nodeName\042:\042#document\042,\042localName\042:\042\042,\042nodeValue\042:\042\042,\042childNodeCount\042:"
    .byte 0
r_doc_suf:
    .ascii "}}}"
    .byte 0
r_qs_pre:
    .ascii ",\042result\042:{\042nodeId\042:"
    .byte 0
r_qs_suf:
    .ascii "}}"
    .byte 0
r_qsa_pre:
    .ascii ",\042result\042:{\042nodeIds\042:["
    .byte 0
r_qsa_suf:
    .ascii "]}}"
    .byte 0
r_outer_pre:
    .ascii ",\042result\042:{\042outerHTML\042:\042"
    .byte 0
r_outer_suf:
    .ascii "\042}}"
    .byte 0
r_css_styles:
    .ascii ",\042result\042:{\042styles\042:[]}}"
    .byte 0

// Typed RemoteObject fragments
r_res_wrap_pre:
    .ascii ",\042result\042:{\042result\042:"
    .byte 0
r_res_wrap_suf:
    .ascii "}}"
    .byte 0
r_val_str_pre:
    .ascii "{\042type\042:\042string\042,\042value\042:\042"
    .byte 0
r_val_str_suf:
    .ascii "\042}"
    .byte 0
r_val_num_pre:
    .ascii "{\042type\042:\042number\042,\042value\042:"
    .byte 0
r_val_num_suf:
    .byte 0x7d, 0
r_val_true:
    .ascii "{\042type\042:\042boolean\042,\042value\042:true}"
    .byte 0
r_val_false:
    .ascii "{\042type\042:\042boolean\042,\042value\042:false}"
    .byte 0
r_val_null:
    .ascii "{\042type\042:\042object\042,\042subtype\042:\042null\042,\042value\042:null}"
    .byte 0
r_val_undef:
    .ascii "{\042type\042:\042undefined\042}"
    .byte 0
r_val_util:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042objectId\042:\042util-1\042}}}"
    .byte 0
r_val_vp:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042objectId\042:\042vp-1\042}}}"
    .byte 0
r_val_obj:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042object\042,\042objectId\042:\042obj-1\042}}}"
    .byte 0
r_val_undef_res:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042undefined\042}}}"
    .byte 0
r_vp_json_p1:
    .ascii ",\042result\042:{\042result\042:{\042type\042:\042string\042,\042value\042:\042{\134\042width\134\042:"
    .byte 0
r_vp_json_p2:
    .ascii ",\134\042height\134\042:"
    .byte 0
r_vp_json_p3:
    .ascii "}\042}}}"
    .byte 0
r_eval_ex_pre:
    .ascii ",\042result\042:{\042exceptionDetails\042:{\042text\042:\042"
    .byte 0
r_eval_ex_suf:
    .ascii "\042}}}"
    .byte 0
r_eval_def_err:
    .ascii "Evaluation error"

// Page.getLayoutMetrics fragments
r_met_p1:
    .ascii ",\042result\042:{\042layoutViewport\042:{\042pageX\042:0,\042pageY\042:0,\042clientWidth\042:"
    .byte 0
r_met_p2:
    .ascii ",\042clientHeight\042:"
    .byte 0
r_met_p3:
    .ascii "},\042visualViewport\042:{\042offsetX\042:0,\042offsetY\042:0,\042pageX\042:0,\042pageY\042:0,\042clientWidth\042:"
    .byte 0
r_met_p4:
    .ascii ",\042clientHeight\042:"
    .byte 0
r_met_p5:
    .ascii ",\042scale\042:1,\042zoom\042:1},\042contentSize\042:{\042x\042:0,\042y\042:0,\042width\042:"
    .byte 0
r_met_p6:
    .ascii ",\042height\042:"
    .byte 0
r_met_p7:
    .ascii "},\042cssLayoutViewport\042:{\042pageX\042:0,\042pageY\042:0,\042clientWidth\042:"
    .byte 0
r_met_p8:
    .ascii ",\042clientHeight\042:"
    .byte 0
r_met_p9:
    .ascii "},\042cssVisualViewport\042:{\042offsetX\042:0,\042offsetY\042:0,\042pageX\042:0,\042pageY\042:0,\042clientWidth\042:"
    .byte 0
r_met_p10:
    .ascii ",\042clientHeight\042:"
    .byte 0
r_met_p11:
    .ascii ",\042scale\042:1,\042zoom\042:1},\042cssContentSize\042:{\042x\042:0,\042y\042:0,\042width\042:"
    .byte 0
r_met_p12:
    .ascii ",\042height\042:"
    .byte 0
r_met_p13:
    .ascii "}}}"
    .byte 0

// CDP Event fragments
e_meth_pre:
    .ascii "{\042method\042:\042"
    .byte 0
e_params_mid:
    .ascii "\042,\042params\042:"
    .byte 0
e_params_sid:
    .ascii ",\042params\042:"
    .byte 0
e_close_obj:
    .byte 0x7d, 0

ev_attached:
    .ascii "Target.attachedToTarget"
    .byte 0
ev_detached:
    .ascii "Target.detachedFromTarget"
    .byte 0
ev_tgt_created:
    .ascii "Target.targetCreated"
    .byte 0
ev_tgt_destr:
    .ascii "Target.targetDestroyed"
    .byte 0
ev_exec_ctx:
    .ascii "Runtime.executionContextCreated"
    .byte 0
ev_f_start:
    .ascii "Page.frameStartedLoading"
    .byte 0
ev_f_nav:
    .ascii "Page.frameNavigated"
    .byte 0
ev_dcl:
    .ascii "Page.domContentEventFired"
    .byte 0
ev_load:
    .ascii "Page.loadEventFired"
    .byte 0
ev_lifecycle:
    .ascii "Page.lifecycleEvent"
    .byte 0
ev_f_stop:
    .ascii "Page.frameStoppedLoading"
    .byte 0

ep_att_s0:
    .ascii "{\042sessionId\042:\042"
    .byte 0
ep_att_s1:
    .ascii "\042,\042targetInfo\042:{\042targetId\042:\042"
    .byte 0
ep_att_s2:
    .ascii "\042,\042type\042:\042page\042,\042title\042:\042"
    .byte 0
ep_att_p1:
    .ascii "{\042sessionId\042:\042S1\042,\042targetInfo\042:{\042targetId\042:\042PAGE1\042,\042type\042:\042page\042,\042title\042:\042"
    .byte 0
ep_att_p2:
    .ascii "\042,\042url\042:\042"
    .byte 0
ep_att_p3:
    .ascii "\042,\042attached\042:true,\042canAccessOpener\042:false,\042browserContextId\042:\042DEFAULT\042},\042waitingForDebugger\042:false}"
    .byte 0
ep_det_p1:
    .ascii "{\042sessionId\042:\042"
    .byte 0
ep_det_p2:
    .ascii "\042,\042targetId\042:\042"
    .byte 0
ep_det_p3:
    .ascii "\042}"
    .byte 0
ep_td_p1:
    .ascii "{\042targetId\042:\042"
    .byte 0
ep_td_p2:
    .ascii "\042}"
    .byte 0
ep_tc_p1:
    .ascii "{\042targetInfo\042:{\042targetId\042:\042PAGE1\042,\042type\042:\042page\042,\042title\042:\042"
    .byte 0
ep_tc_p3:
    .ascii "\042,\042attached\042:true,\042canAccessOpener\042:false,\042browserContextId\042:\042DEFAULT\042}}"
    .byte 0

ep_ctx_p1:
    .ascii "{\042context\042:{\042id\042:"
    .byte 0
ep_ctx_p2:
    .ascii ",\042origin\042:\042http://127.0.0.1\042,\042name\042:\042"
    .byte 0
ep_ctx_p3:
    .ascii "\042,\042uniqueId\042:\042"
    .byte 0
ep_ctx_p4_def:
    .ascii ".1\042,\042auxData\042:{\042isDefault\042:true,\042type\042:\042default\042,\042frameId\042:\0421\042}}}"
    .byte 0
ep_ctx_p4_iso:
    .ascii ".1\042,\042auxData\042:{\042isDefault\042:false,\042type\042:\042isolated\042,\042frameId\042:\0421\042}}}"
    .byte 0

ep_f_frame1:
    .ascii "{\042frameId\042:\0421\042}"
    .byte 0
ep_fnav_p1:
    .ascii "{\042frame\042:{\042id\042:\0421\042,\042loaderId\042:\042L"
    .byte 0
ep_fnav_p2:
    .ascii "\042,\042url\042:\042"
    .byte 0
ep_fnav_p3:
    .ascii "\042,\042mimeType\042:\042text/html\042,\042securityOrigin\042:\042http://127.0.0.1\042}}"
    .byte 0
ep_ts_dcl:
    .ascii "{\042timestamp\042:1.0}"
    .byte 0
ep_ts_load:
    .ascii "{\042timestamp\042:1.1}"
    .byte 0
ep_lc_dcl_p1:
    .ascii "{\042frameId\042:\0421\042,\042loaderId\042:\042L"
    .byte 0
ep_lc_dcl_p2:
    .ascii "\042,\042name\042:\042DOMContentLoaded\042,\042timestamp\042:1.0}"
    .byte 0
ep_lc_load_p2:
    .ascii "\042,\042name\042:\042load\042,\042timestamp\042:1.1}"
    .byte 0

.section .bss, "aw", %nobits
.balign 16
.balign 8
g_cdp_next_tgt:
    .skip 4
g_cdp_act_tgt:
    .skip 4
.balign 16
g_cdp_targets:
    .skip 2048

.section .text, "ax", %progbits
.balign 16

.global sha1_oneshot
.global base64_encode
.global cdp_init
.global cdp_close
.global cdp_serve_once

// ============================================================================
// 1. FIPS 180-4 SHA-1
// ============================================================================

// ----------------------------------------------------------------------------
// sha1_compress(rdi=state20_ptr, rsi=block64_ptr)
// Compresses one 64-byte big-endian block into 5x32-bit state at rdi.
// ----------------------------------------------------------------------------
sha1_compress:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #320    // W[80] (80 * 4 bytes)

// Load W[0..15] from big-endian block
    mov w3, #0
sha1_compress.load_w:
    ldr w8, [x1, x3, lsl #2]
    rev w8, w8
    str w8, [x28, x3, lsl #2]
    add w3, w3, #1
    cmp w3, #16
    b.lo sha1_compress.load_w

// Expand W[16..79]
sha1_compress.exp_w:
    add x16, x28, x3, lsl #2    // W[t-3]
    ldr w8, [x16, #-12]
    add x16, x28, x3, lsl #2    // W[t-8]
    ldr w15, [x16, #-32]
    eor w8, w8, w15
    add x16, x28, x3, lsl #2    // W[t-14]
    ldr w15, [x16, #-56]
    eor w8, w8, w15
    add x16, x28, x3, lsl #2    // W[t-16]
    ldr w15, [x16, #-64]
    eor w8, w8, w15
    ror w8, w8, #31
    str w8, [x28, x3, lsl #2]
    add w3, w3, #1
    cmp w3, #80
    b.lo sha1_compress.exp_w

// a=r8d, b=r9d, c=r10d, d=r11d, e=r12d
    ldr w4, [x0]
    ldr w5, [x0, #4]
    ldr w9, [x0, #8]
    ldr w10, [x0, #12]
    ldr w21, [x0, #16]

    mov w3, #0
sha1_compress.round:
    cmp w3, #20
    b.lo sha1_compress.r0
    cmp w3, #40
    b.lo sha1_compress.r1
    cmp w3, #60
    b.lo sha1_compress.r2
// Rounds 60..79: f = b ^ c ^ d, k = 0xCA62C1D6
    mov w8, w5
    eor w8, w8, w9
    eor w8, w8, w10
    movz w2, #0xc1d6
    movk w2, #0xca62, lsl #16
    b sha1_compress.mix
sha1_compress.r0:
// Rounds 0..19: f = ((c ^ d) & b) ^ d, k = 0x5A827999
    mov w8, w9
    eor w8, w8, w10
    and w8, w8, w5
    eor w8, w8, w10
    movz w2, #0x7999
    movk w2, #0x5a82, lsl #16
    b sha1_compress.mix
sha1_compress.r1:
// Rounds 20..39: f = b ^ c ^ d, k = 0x6ED9EBA1
    mov w8, w5
    eor w8, w8, w9
    eor w8, w8, w10
    movz w2, #0xeba1
    movk w2, #0x6ed9, lsl #16
    b sha1_compress.mix
sha1_compress.r2:
// Rounds 40..59: f = (b & c) | (d & (b | c)), k = 0x8F1BBCDC
    mov w8, w5
    orr w8, w8, w9
    and w8, w8, w10
    mov w19, w5
    and w19, w19, w9
    orr w8, w8, w19
    movz w2, #0xbcdc
    movk w2, #0x8f1b, lsl #16
sha1_compress.mix:
    mov w19, w4
    ror w19, w19, #27
    add w8, w8, w19
    add w8, w8, w21
    add w8, w8, w2
    ldr w15, [x28, x3, lsl #2]
    add w8, w8, w15

    mov w21, w10    // e = d
    mov w10, w9    // d = c
    mov w9, w5    // c = rol32(b, 30)
    ror w9, w9, #2
    mov w5, w4    // b = a
    mov w4, w8    // a = temp

    add w3, w3, #1
    cmp w3, #80
    b.lo sha1_compress.round

    ldr w14, [x0]
    add w14, w14, w4
    str w14, [x0]
    ldr w14, [x0, #4]
    add w14, w14, w5
    str w14, [x0, #4]
    ldr w14, [x0, #8]
    add w14, w14, w9
    str w14, [x0, #8]
    ldr w14, [x0, #12]
    add w14, w14, w10
    str w14, [x0, #12]
    ldr w14, [x0, #16]
    add w14, w14, w21
    str w14, [x0, #16]

    add x28, x28, #320
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// sha1_oneshot(rdi=data, rsi=len, rdx=out20)
// Standard FIPS 180-4 SHA-1 hashing, outputs 20 bytes big-endian.
// ----------------------------------------------------------------------------
sha1_oneshot:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #96    // [rsp..rsp+19]=state, [rsp+32..rsp+95]=block64

    mov x21, x0    // data
    mov x22, x1    // rem len
    mov x23, x2    // out20
    mov x24, x1    // original len (for bit length)

// Initialize H0..H4
    movz w14, #0x2301
    movk w14, #0x6745, lsl #16
    str w14, [x28]
    movz w14, #0xab89
    movk w14, #0xefcd, lsl #16
    str w14, [x28, #4]
    movz w14, #0xdcfe
    movk w14, #0x98ba, lsl #16
    str w14, [x28, #8]
    movz w14, #0x5476
    movk w14, #0x1032, lsl #16
    str w14, [x28, #12]
    movz w14, #0xe1f0
    movk w14, #0xc3d2, lsl #16
    str w14, [x28, #16]

// Process full 64-byte blocks directly
sha1_oneshot.full_blocks:
    cmp x22, #64
    b.lo sha1_oneshot.pad
    mov x0, x28
    mov x1, x21
    call sha1_compress
    add x21, x21, #64
    sub x22, x22, #64
    b sha1_oneshot.full_blocks

sha1_oneshot.pad:
// Zero 64-byte scratch block
    add x0, x28, #32
    mov w1, #64
    call mem_zero

// Copy remaining bytes (0..63)
    cbz x22, sha1_oneshot.put_80
    add x0, x28, #32
    mov x1, x21
    mov x2, x22
    call mem_copy
sha1_oneshot.put_80:
    mov w14, #128
    add x16, x28, x22
    strb w14, [x16, #32]

// If rem >= 56, compress this block and start a fresh block for length
    cmp x22, #56
    b.lo sha1_oneshot.write_len
    mov x0, x28
    add x1, x28, #32
    call sha1_compress
    add x0, x28, #32
    mov w1, #64
    call mem_zero

sha1_oneshot.write_len:
    mov x8, x24
    lsl x8, x8, #3    // bit length = len * 8
    rev x8, x8
    str x8, [x28, #88]

    mov x0, x28
    add x1, x28, #32
    call sha1_compress

// Emit 20 bytes big-endian
    mov w3, #0
sha1_oneshot.out_loop:
    ldr w8, [x28, x3, lsl #2]
    rev w8, w8
    str w8, [x23, x3, lsl #2]
    add w3, w3, #1
    cmp w3, #5
    b.lo sha1_oneshot.out_loop

    add x28, x28, #96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// 2. RFC 4648 Base64 Encoder
// ============================================================================

// ----------------------------------------------------------------------------
// base64_encode(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax = encoded_len
// NUL-terminates dst if space permits.
// ----------------------------------------------------------------------------
base64_encode:
    str x19, [x28, #-8]!
    adrp x5, b64_table
    add x5, x5, :lo12:b64_table
    mov w4, #0    // out_pos = 0
    mov w9, #0    // in_pos = 0

base64_encode.triples:
    add x8, x9, #3
    cmp x8, x1
    b.hi base64_encode.tail
    add x8, x4, #4
    cmp x8, x3
    b.hi base64_encode.done

    ldrb w8, [x0, x9]
    lsl w8, w8, #16
    add x16, x0, x9
    ldrb w19, [x16, #1]
    lsl w19, w19, #8
    orr w8, w8, w19
    add x16, x0, x9
    ldrb w19, [x16, #2]
    orr w8, w8, w19

    mov w19, w8
    lsr w19, w19, #18
    and w19, w19, #0x3f
    ldrb w14, [x5, x19]
    bfi x19, x14, #0, #8
    strb w19, [x2, x4]

    mov w19, w8
    lsr w19, w19, #12
    and w19, w19, #0x3f
    ldrb w14, [x5, x19]
    bfi x19, x14, #0, #8
    add x16, x2, x4
    strb w19, [x16, #1]

    mov w19, w8
    lsr w19, w19, #6
    and w19, w19, #0x3f
    ldrb w14, [x5, x19]
    bfi x19, x14, #0, #8
    add x16, x2, x4
    strb w19, [x16, #2]

    and w8, w8, #0x3f
    ldrb w14, [x5, x8]
    bfi x8, x14, #0, #8
    add x16, x2, x4
    strb w8, [x16, #3]

    add x9, x9, #3
    add x4, x4, #4
    b base64_encode.triples

base64_encode.tail:
    mov x10, x1
    sub x10, x10, x9    // remaining = 0, 1, or 2
    cbz x10, base64_encode.done
    add x8, x4, #4
    cmp x8, x3
    b.hi base64_encode.done

    cmp x10, #1
    b.ne base64_encode.rem2

// 1 remaining byte
    ldrb w8, [x0, x9]
    mov w19, w8
    lsr w19, w19, #2
    ldrb w14, [x5, x19]
    bfi x19, x14, #0, #8
    strb w19, [x2, x4]
    and w8, w8, #0x3
    lsl w8, w8, #4
    ldrb w14, [x5, x8]
    bfi x8, x14, #0, #8
    add x16, x2, x4
    strb w8, [x16, #1]
    mov w14, #61
    add x16, x2, x4
    strb w14, [x16, #2]
    mov w14, #61
    add x16, x2, x4
    strb w14, [x16, #3]
    add x4, x4, #4
    b base64_encode.done

base64_encode.rem2:
// 2 remaining bytes
    ldrb w8, [x0, x9]
    lsl w8, w8, #8
    add x16, x0, x9
    ldrb w19, [x16, #1]
    orr w8, w8, w19

    mov w19, w8
    lsr w19, w19, #10
    and w19, w19, #0x3f
    ldrb w14, [x5, x19]
    bfi x19, x14, #0, #8
    strb w19, [x2, x4]

    mov w19, w8
    lsr w19, w19, #4
    and w19, w19, #0x3f
    ldrb w14, [x5, x19]
    bfi x19, x14, #0, #8
    add x16, x2, x4
    strb w19, [x16, #1]

    and w8, w8, #0xf
    lsl w8, w8, #2
    ldrb w14, [x5, x8]
    bfi x8, x14, #0, #8
    add x16, x2, x4
    strb w8, [x16, #2]
    mov w14, #61
    add x16, x2, x4
    strb w14, [x16, #3]
    add x4, x4, #4

base64_encode.done:
    cmp x4, x3
    b.hs base64_encode.no_nul
    strb wzr, [x2, x4]
base64_encode.no_nul:
    mov x8, x4
    ldr x19, [x28], #8
    return

// ============================================================================
// 3. Socket, Buffer & JSON Helpers
// ============================================================================

// ----------------------------------------------------------------------------
// cdp_send_all(rdi=fd, rsi=buf, rdx=len) -> rax = 0 ok, -1 err
// Uses sys_sendto with MSG_NOSIGNAL to avoid SIGPIPE on abrupt peer close.
// ----------------------------------------------------------------------------
cdp_send_all:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
cdp_send_all.loop:
    cbz x22, cdp_send_all.ok
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w3, #16384    // mov ecx, MSG_NOSIGNAL
    mov w4, #0
    mov w5, #0
    call sys_sendto
    cmn x8, #4
    b.eq cdp_send_all.loop
    cmn x8, #11
    b.eq cdp_send_all.loop
    cmp x8, #0
    b.le cdp_send_all.err
    add x21, x21, x8
    sub x22, x22, x8
    b cdp_send_all.loop
cdp_send_all.ok:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
cdp_send_all.err:
    mov x8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// buf_append(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax = new_pos
// ----------------------------------------------------------------------------
buf_append:
    cmp x1, x2
    b.hs buf_append.done
    mov x8, x2
    sub x8, x8, x1
    cmp x4, x8
    b.ls buf_append.copy
    mov x4, x8
buf_append.copy:
    cbz x4, buf_append.done
    stp x4, x1, [x28, #-16]!
    add x0, x0, x1
    mov x1, x3
    mov x2, x4
    call mem_copy
    ldp x4, x1, [x28], #16
    add x8, x1, x4
    return
buf_append.done:
    mov x8, x1
    return

// ----------------------------------------------------------------------------
// buf_append_cstr(rdi=dst, rsi=pos, rdx=cap, rcx=cstr) -> rax = new_pos
// ----------------------------------------------------------------------------
buf_append_cstr:
    stp x1, x0, [x28, #-16]!
    stp x3, x2, [x28, #-16]!
    mov x0, x3
    call str_len
    mov x4, x8
    ldp x3, x2, [x28], #16
    ldp x1, x0, [x28], #16
    b buf_append

// ----------------------------------------------------------------------------
// buf_append_i64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax = new_pos
// ----------------------------------------------------------------------------
buf_append_i64:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x0, x3
    mov x1, x28
    call i64_to_dec
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x28
    mov x4, x8
    call buf_append
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// buf_append_u64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax = new_pos
// ----------------------------------------------------------------------------
buf_append_u64:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x0, x3
    mov x1, x28
    call u64_to_dec
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x28
    mov x4, x8
    call buf_append
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// json_escape_append(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=src_len) -> rax = new_pos
// Escapes JSON string content without surrounding quotes.
// ----------------------------------------------------------------------------
json_escape_append:
    cbz x3, json_escape_append.ret_pos
    cbz x4, json_escape_append.ret_pos
    str x19, [x28, #-8]!
    adrp x10, hex_digits_lc
    add x10, x10, :lo12:hex_digits_lc
    mov w5, #0    // i = 0
json_escape_append.loop:
    cmp x5, x4
    b.hs json_escape_append.done
    ldrb w8, [x3, x5]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq json_escape_append.esc_simple
    and w14, w8, #0xff
    cmp w14, #92
    b.eq json_escape_append.esc_simple
    and w14, w8, #0xff
    cmp w14, #10
    b.eq json_escape_append.esc_n
    and w14, w8, #0xff
    cmp w14, #13
    b.eq json_escape_append.esc_r
    and w14, w8, #0xff
    cmp w14, #9
    b.eq json_escape_append.esc_t
    and w14, w8, #0xff
    cmp w14, #8
    b.eq json_escape_append.esc_b
    and w14, w8, #0xff
    cmp w14, #12
    b.eq json_escape_append.esc_f
    and w14, w8, #0xff
    cmp w14, #32
    b.lo json_escape_append.esc_ctrl
// Ordinary byte
    cmp x1, x2
    b.hs json_escape_append.done
    strb w8, [x0, x1]
    add x1, x1, #1
    b json_escape_append.next
json_escape_append.esc_n:
    mov w14, #110
    bfi x8, x14, #0, #8
    b json_escape_append.esc_simple
json_escape_append.esc_r:
    mov w14, #114
    bfi x8, x14, #0, #8
    b json_escape_append.esc_simple
json_escape_append.esc_t:
    mov w14, #116
    bfi x8, x14, #0, #8
    b json_escape_append.esc_simple
json_escape_append.esc_b:
    mov w14, #98
    bfi x8, x14, #0, #8
    b json_escape_append.esc_simple
json_escape_append.esc_f:
    mov w14, #102
    bfi x8, x14, #0, #8
json_escape_append.esc_simple:
    add x9, x1, #2
    cmp x9, x2
    b.hi json_escape_append.done
    mov w14, #92
    strb w14, [x0, x1]
    add x16, x0, x1
    strb w8, [x16, #1]
    add x1, x1, #2
    b json_escape_append.next
json_escape_append.esc_ctrl:
    add x9, x1, #6
    cmp x9, x2
    b.hi json_escape_append.done
    mov w14, #92
    strb w14, [x0, x1]
    mov w14, #117
    add x16, x0, x1
    strb w14, [x16, #1]
    mov w14, #48
    add x16, x0, x1
    strb w14, [x16, #2]
    mov w14, #48
    add x16, x0, x1
    strb w14, [x16, #3]
    mov w19, w8
    lsr w19, w19, #4
    and w19, w19, #0xf
    ldrb w14, [x10, x19]
    bfi x19, x14, #0, #8
    add x16, x0, x1
    strb w19, [x16, #4]
    and w8, w8, #0xf
    ldrb w14, [x10, x8]
    bfi x8, x14, #0, #8
    add x16, x0, x1
    strb w8, [x16, #5]
    add x1, x1, #6
json_escape_append.next:
    add x5, x5, #1
    b json_escape_append.loop
json_escape_append.done:
    ldr x19, [x28], #8
json_escape_append.ret_pos:
    mov x8, x1
    return

// ----------------------------------------------------------------------------
// json_skip_ws(rdi=buf, rsi=len, rdx=pos) -> rax = new_pos
// ----------------------------------------------------------------------------
json_skip_ws:
    mov x8, x2
json_skip_ws.loop:
    cmp x8, x1
    b.hs json_skip_ws.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #32
    b.eq json_skip_ws.inc
    and w14, w3, #0xff
    cmp w14, #9
    b.eq json_skip_ws.inc
    and w14, w3, #0xff
    cmp w14, #10
    b.eq json_skip_ws.inc
    and w14, w3, #0xff
    cmp w14, #13
    b.eq json_skip_ws.inc
    return
json_skip_ws.inc:
    add x8, x8, #1
    b json_skip_ws.loop
json_skip_ws.done:
    return

// ----------------------------------------------------------------------------
// json_skip_str(rdi=buf, rsi=len, rdx=pos) -> rax = pos after closing '"'
// Assumes buf[pos] == '"'.
// ----------------------------------------------------------------------------
json_skip_str:
    add x8, x2, #1
json_skip_str.loop:
    cmp x8, x1
    b.hs json_skip_str.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #92
    b.eq json_skip_str.esc
    and w14, w3, #0xff
    cmp w14, #34
    b.eq json_skip_str.end_q
    add x8, x8, #1
    b json_skip_str.loop
json_skip_str.esc:
    add x8, x8, #2
    cmp x8, x1
    b.ls json_skip_str.loop
    mov x8, x1
    return
json_skip_str.end_q:
    add x8, x8, #1
json_skip_str.done:
    return

// ----------------------------------------------------------------------------
// json_skip_value(rdi=buf, rsi=len, rdx=pos) -> rax = pos after value
// ----------------------------------------------------------------------------
json_skip_value:
    call json_skip_ws
    cmp x8, x1
    b.hs json_skip_value.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #34
    b.ne json_skip_value.chk_nest
    mov x2, x8
    b json_skip_str
json_skip_value.chk_nest:
    and w14, w3, #0xff
    cmp w14, #123
    b.eq json_skip_value.nested
    and w14, w3, #0xff
    cmp w14, #91
    b.eq json_skip_value.nested
// Primitive token (number, true, false, null)
json_skip_value.prim:
    cmp x8, x1
    b.hs json_skip_value.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #44
    b.eq json_skip_value.done
    and w14, w3, #0xff
    cmp w14, #125
    b.eq json_skip_value.done
    and w14, w3, #0xff
    cmp w14, #93
    b.eq json_skip_value.done
    and w14, w3, #0xff
    cmp w14, #32
    b.eq json_skip_value.done
    and w14, w3, #0xff
    cmp w14, #9
    b.eq json_skip_value.done
    and w14, w3, #0xff
    cmp w14, #10
    b.eq json_skip_value.done
    and w14, w3, #0xff
    cmp w14, #13
    b.eq json_skip_value.done
    add x8, x8, #1
    b json_skip_value.prim
json_skip_value.nested:
    mov w4, #1    // depth = 1
    add x8, x8, #1
json_skip_value.nloop:
    cmp x8, x1
    b.hs json_skip_value.done
    cbz w4, json_skip_value.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #34
    b.ne json_skip_value.n_not_str
    str x4, [x28, #-8]!
    mov x2, x8
    call json_skip_str
    ldr x4, [x28], #8
    b json_skip_value.nloop
json_skip_value.n_not_str:
    and w14, w3, #0xff
    cmp w14, #123
    b.eq json_skip_value.n_inc
    and w14, w3, #0xff
    cmp w14, #91
    b.eq json_skip_value.n_inc
    and w14, w3, #0xff
    cmp w14, #125
    b.eq json_skip_value.n_dec
    and w14, w3, #0xff
    cmp w14, #93
    b.eq json_skip_value.n_dec
    add x8, x8, #1
    b json_skip_value.nloop
json_skip_value.n_inc:
    add w4, w4, #1
    add x8, x8, #1
    b json_skip_value.nloop
json_skip_value.n_dec:
    sub w4, w4, #1
    add x8, x8, #1
    b json_skip_value.nloop
json_skip_value.done:
    return

// ----------------------------------------------------------------------------
// json_find_key_in_obj(rdi=obj, rsi=len, rdx=key, rcx=key_len) -> rax = value offset or -1
// Only matches top-level keys of the JSON object starting at obj.
// ----------------------------------------------------------------------------
json_find_key_in_obj:
    cbz x0, json_find_key_in_obj.nf_early
    cbz x1, json_find_key_in_obj.nf_early
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // obj
    mov x21, x1    // len
    mov x22, x2    // key
    mov x23, x3    // key_len

    mov w2, #0
    call json_skip_ws
    cmp x8, x21
    b.hs json_find_key_in_obj.not_found
    ldrb w14, [x19, x8]
    cmp w14, #123
    b.ne json_find_key_in_obj.not_found
    add x8, x8, #1    // skip '{'

json_find_key_in_obj.pair:
    mov x0, x19
    mov x1, x21
    mov x2, x8
    call json_skip_ws
    cmp x8, x21
    b.hs json_find_key_in_obj.not_found
    ldrb w3, [x19, x8]
    and w14, w3, #0xff
    cmp w14, #44
    b.ne json_find_key_in_obj.chk_end
    add x8, x8, #1
    b json_find_key_in_obj.pair
json_find_key_in_obj.chk_end:
    and w14, w3, #0xff
    cmp w14, #125
    b.eq json_find_key_in_obj.not_found
    and w14, w3, #0xff
    cmp w14, #34
    b.ne json_find_key_in_obj.not_found

// Parse key bounds
    add x24, x8, #1    // key start
    mov x0, x19
    mov x1, x21
    mov x2, x8
    call json_skip_str
    mov x4, x8
    sub x4, x4, x24
    sub x4, x4, #1    // key content length (excluding closing '"')

// Expect ':'
    mov x0, x19
    mov x1, x21
    mov x2, x8
    str x4, [x28, #-8]!
    call json_skip_ws
    ldr x4, [x28], #8
    cmp x8, x21
    b.hs json_find_key_in_obj.not_found
    ldrb w14, [x19, x8]
    cmp w14, #58
    b.ne json_find_key_in_obj.not_found
    add x8, x8, #1
    mov x0, x19
    mov x1, x21
    mov x2, x8
    str x4, [x28, #-8]!
    call json_skip_ws
    ldr x4, [x28], #8
    cmp x8, x21
    b.hs json_find_key_in_obj.not_found

// Compare key with target
    str x8, [x28, #-8]!    // save value offset
    add x0, x19, x24
    mov x1, x4
    mov x2, x22
    mov x3, x23
    call str_eq
    cmp x8, #0
    ldr x8, [x28], #8
    b.ne json_find_key_in_obj.found

// Skip non-matching value
    mov x0, x19
    mov x1, x21
    mov x2, x8
    call json_skip_value
    b json_find_key_in_obj.pair

json_find_key_in_obj.found:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
json_find_key_in_obj.not_found:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
json_find_key_in_obj.nf_early:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// json_parse_string(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax = decoded_len or -1
// Decodes a JSON string literal, handling \", \\, \/, \n, \r, \t, \b, \f, \uXXXX.
// ----------------------------------------------------------------------------
json_parse_string:
    cbz x0, json_parse_string.fail_early
    cbz x3, json_parse_string.fail_early
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // src
    mov x21, x1    // src_len
    mov x22, x2    // dst
    sub x23, x3, #1    // max writable bytes (reserve 1 for NUL)

    mov w2, #0
    call json_skip_ws
    cmp x8, x21
    b.hs json_parse_string.fail
    ldrb w14, [x19, x8]
    cmp w14, #34
    b.ne json_parse_string.fail
    add x8, x8, #1    // skip opening '"'
    mov x24, x8    // in_pos
    mov w4, #0    // out_pos

json_parse_string.loop:
    cmp x24, x21
    b.hs json_parse_string.finish
    ldrb w8, [x19, x24]
    add x24, x24, #1
    and w14, w8, #0xff
    cmp w14, #34
    b.eq json_parse_string.finish
    and w14, w8, #0xff
    cmp w14, #92
    b.eq json_parse_string.esc
    cmp x4, x23
    b.hs json_parse_string.loop
    strb w8, [x22, x4]
    add x4, x4, #1
    b json_parse_string.loop

json_parse_string.esc:
    cmp x24, x21
    b.hs json_parse_string.finish
    ldrb w8, [x19, x24]
    add x24, x24, #1
    and w14, w8, #0xff
    cmp w14, #110
    b.eq json_parse_string.e_n
    and w14, w8, #0xff
    cmp w14, #114
    b.eq json_parse_string.e_r
    and w14, w8, #0xff
    cmp w14, #116
    b.eq json_parse_string.e_t
    and w14, w8, #0xff
    cmp w14, #98
    b.eq json_parse_string.e_b
    and w14, w8, #0xff
    cmp w14, #102
    b.eq json_parse_string.e_f
    and w14, w8, #0xff
    cmp w14, #117
    b.eq json_parse_string.e_u
// '"', '\', '/', or other -> emit literally
    b json_parse_string.emit1
json_parse_string.e_n:
    mov w14, #10
    bfi x8, x14, #0, #8
    b json_parse_string.emit1
json_parse_string.e_r:
    mov w14, #13
    bfi x8, x14, #0, #8
    b json_parse_string.emit1
json_parse_string.e_t:
    mov w14, #9
    bfi x8, x14, #0, #8
    b json_parse_string.emit1
json_parse_string.e_b:
    mov w14, #8
    bfi x8, x14, #0, #8
    b json_parse_string.emit1
json_parse_string.e_f:
    mov w14, #12
    bfi x8, x14, #0, #8
json_parse_string.emit1:
    cmp x4, x23
    b.hs json_parse_string.loop
    strb w8, [x22, x4]
    add x4, x4, #1
    b json_parse_string.loop

json_parse_string.e_u:
    add x8, x24, #4
    cmp x8, x21
    b.hi json_parse_string.loop
// Parse 4 hex digits
    str x4, [x28, #-8]!
    sub x28, x28, #16
    add x0, x19, x24
    mov w1, #4
    mov x2, x28
    call hex_to_u64
    ldr w8, [x28]
    add x28, x28, #16
    ldr x4, [x28], #8
    add x24, x24, #4
// Encode BMP codepoint as UTF-8
    cmp w8, #128
    b.lo json_parse_string.emit1
    cmp w8, #2048
    b.lo json_parse_string.utf8_2
    add x3, x4, #3
    cmp x3, x23
    b.hi json_parse_string.loop
    mov w3, w8
    lsr w3, w3, #12
    orr w3, w3, #0xe0
    strb w3, [x22, x4]
    mov w3, w8
    lsr w3, w3, #6
    and w3, w3, #0x3f
    orr w3, w3, #0x80
    add x16, x22, x4
    strb w3, [x16, #1]
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    add x16, x22, x4
    strb w8, [x16, #2]
    add x4, x4, #3
    b json_parse_string.loop
json_parse_string.utf8_2:
    add x3, x4, #2
    cmp x3, x23
    b.hi json_parse_string.loop
    mov w3, w8
    lsr w3, w3, #6
    orr w3, w3, #0xc0
    strb w3, [x22, x4]
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    add x16, x22, x4
    strb w8, [x16, #1]
    add x4, x4, #2
    b json_parse_string.loop

json_parse_string.finish:
    strb wzr, [x22, x4]
    mov x8, x4
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
json_parse_string.fail:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
json_parse_string.fail_early:
    mov x8, #-1
    return

// ============================================================================
// 4. RFC 6455 WebSocket Frame Writer
// ============================================================================

// ----------------------------------------------------------------------------
// ws_send_frame(rdi=fd, rsi=first_byte, rdx=payload, rcx=len) -> rax = 0 ok, -1 err
// Server frames are unmasked; supports 7-bit, 16-bit (126), and 64-bit (127) lengths.
// ----------------------------------------------------------------------------
ws_send_frame:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #16    // frame header buffer (max 10 bytes)
    mov x19, x0    // fd
    mov x21, x2    // payload
    mov x22, x3    // len

    strb w1, [x28]    // FIN | opcode
    cmp x22, #126
    b.lo ws_send_frame.len7
    cmp x22, #65536
    b.lo ws_send_frame.len16

// 64-bit extended length (127 + BE64)
    mov w14, #127
    strb w14, [x28, #1]
    mov x8, x22
    rev x8, x8
    str x8, [x28, #2]
    mov w2, #10
    b ws_send_frame.send_hdr

ws_send_frame.len16:
// 16-bit extended length (126 + BE16)
    mov w14, #126
    strb w14, [x28, #1]
    mov w8, w22
    rev16 w12, w8
    bfi x8, x12, #0, #16
    strh w8, [x28, #2]
    mov w2, #4
    b ws_send_frame.send_hdr

ws_send_frame.len7:
    strb w22, [x28, #1]
    mov w2, #2

ws_send_frame.send_hdr:
    mov x0, x19
    mov x1, x28
    call cdp_send_all
    cmp x8, #0
    b.mi ws_send_frame.err

    cbz x22, ws_send_frame.ok
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call cdp_send_all
    cmp x8, #0
    b.mi ws_send_frame.err
ws_send_frame.ok:
    mov w8, #0
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
ws_send_frame.err:
    mov x8, #-1
    add x28, x28, #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// ws_send_text(rdi=fd, rsi=ptr, rdx=len) -> rax = 0 ok, -1 err
// ----------------------------------------------------------------------------
ws_send_text:
    mov x3, x2
    mov x2, x1
    mov w1, #129    // FIN=1, opcode=Text(1)
    b ws_send_frame

// ============================================================================
// 5. CDP Server Lifecycle
// ============================================================================

// ----------------------------------------------------------------------------
// cdp_init(rdi=cdp_ptr, rsi=port) -> rax = 0 ok, -1 err
// Binds strictly to 127.0.0.1:port with SO_REUSEADDR=1, allocates 256 KB IO buf.
// ----------------------------------------------------------------------------
cdp_init:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32    // [rsp..rsp+15]=sockaddr_in, [rsp+16]=optval

    mov x19, x0    // cdp_ptr
    mov w21, w1    // port

// Zero & initialize defaults
    mov x0, x19
    mov w1, #64    // mov esi, CDP_SIZE
    call mem_zero
    mov w14, #-1    // mov dword [rbx + CDP_LISTEN_FD], -1
    str w14, [x19]
    mov w14, #-1    // mov dword [rbx + CDP_CLIENT_FD], -1
    str w14, [x19, #4]
    str w21, [x19, #8]    // mov [rbx + CDP_PORT], r12d

// Initialize multi-tab target table with default slot 0 ("PAGE1", "S1")
    adrp x0, g_cdp_targets
    add x0, x0, :lo12:g_cdp_targets
    mov w1, #2048    // mov esi, MAX_TABS * CTGT_SIZE
    call mem_zero
    adrp x0, g_cdp_targets
    add x0, x0, :lo12:g_cdp_targets
    mov w14, #1    // mov dword [rdi + CTGT_USED], 1
    str w14, [x0]
    mov w14, #1    // mov dword [rdi + CTGT_ID_NUM], 1
    str w14, [x0, #4]
    adrp x1, s_page1
    add x1, x1, :lo12:s_page1
    adrp x0, g_cdp_targets+8    // lea rdi, [rel g_cdp_targets + CTGT_TID]
    add x0, x0, :lo12:g_cdp_targets+8
    mov w2, #6
    call mem_copy
    adrp x1, s_s1
    add x1, x1, :lo12:s_s1
    adrp x0, g_cdp_targets+32    // lea rdi, [rel g_cdp_targets + CTGT_SID]
    add x0, x0, :lo12:g_cdp_targets+32
    mov w2, #3
    call mem_copy
    mov w14, #2
    adrp x16, g_cdp_next_tgt
    str w14, [x16, :lo12:g_cdp_next_tgt]
    adrp x16, g_cdp_act_tgt
    str wzr, [x16, :lo12:g_cdp_act_tgt]

// Allocate 256 KB IO buffer
    mov w0, #0x200000    // mov edi, CDP_IO_SIZE
    call mem_alloc_pages
    cbz x8, cdp_init.fail
    str x8, [x19, #16]    // mov [rbx + CDP_IO_BUF], rax
    mov x14, #0x200000    // mov qword [rbx + CDP_IO_CAP], CDP_IO_SIZE
    str x14, [x19, #24]

// Create TCP socket
    mov w0, #2    // mov edi, AF_INET
    mov w1, #1    // mov esi, SOCK_STREAM
    mov w2, #0
    call sys_socket
    cmp x8, #0
    b.mi cdp_init.fail_buf
    mov w22, w8    // listen_fd

// setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &1, 4)
    mov w14, #1
    str w14, [x28, #16]
    mov w0, w22
    mov w1, #1    // mov esi, SOL_SOCKET
    mov w2, #2    // mov edx, SO_REUSEADDR
    add x3, x28, #16
    mov w4, #4
    call sys_setsockopt

// setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &1, 4) to prevent Nagle+Delayed-ACK stalls
    mov w14, #1
    str w14, [x28, #16]
    mov w0, w22
    mov w1, #6    // mov esi, IPPROTO_TCP
    mov w2, #1    // mov edx, TCP_NODELAY
    add x3, x28, #16
    mov w4, #4
    call sys_setsockopt

// sockaddr_in for 127.0.0.1:port
    str xzr, [x28]
    str xzr, [x28, #8]
    mov w14, #2    // mov word [rsp], AF_INET
    strh w14, [x28]
    mov w8, w21
    rev16 w12, w8    // htons(port)
    bfi x8, x12, #0, #16
    strh w8, [x28, #2]
    movz w14, #0x7f    // 127.0.0.1 strictly
    movk w14, #0x100, lsl #16
    str w14, [x28, #4]

    mov w0, w22
    mov x1, x28
    mov w2, #16
    call sys_bind
    cmp x8, #0
    b.mi cdp_init.fail_fd

    mov w0, w22
    mov w1, #16
    call sys_listen
    cmp x8, #0
    b.mi cdp_init.fail_fd

    str w22, [x19]    // mov [rbx + CDP_LISTEN_FD], r13d
    mov w8, #0
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

cdp_init.fail_fd:
    mov w0, w22
    call sys_close
cdp_init.fail_buf:
    ldr x0, [x19, #16]    // mov rdi, [rbx + CDP_IO_BUF]
    ldr x1, [x19, #24]    // mov rsi, [rbx + CDP_IO_CAP]
    call mem_free_pages
    str xzr, [x19, #16]    // mov qword [rbx + CDP_IO_BUF], 0
    str xzr, [x19, #24]    // mov qword [rbx + CDP_IO_CAP], 0
cdp_init.fail:
    mov x8, #-1
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// cdp_close(rdi=cdp_ptr)
// ----------------------------------------------------------------------------
cdp_close:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr w8, [x19, #4]    // mov eax, [rbx + CDP_CLIENT_FD]
    cmp w8, #0
    b.mi cdp_close.no_client
    mov w0, w8
    call sys_close
    mov w14, #-1    // mov dword [rbx + CDP_CLIENT_FD], -1
    str w14, [x19, #4]
    str wzr, [x19, #12]    // mov dword [rbx + CDP_IS_WS], 0
cdp_close.no_client:
    ldr w8, [x19]    // mov eax, [rbx + CDP_LISTEN_FD]
    cmp w8, #0
    b.mi cdp_close.no_listen
    mov w0, w8
    call sys_close
    mov w14, #-1    // mov dword [rbx + CDP_LISTEN_FD], -1
    str w14, [x19]
cdp_close.no_listen:
    ldr x0, [x19, #16]    // mov rdi, [rbx + CDP_IO_BUF]
    cbz x0, cdp_close.done
    ldr x1, [x19, #24]    // mov rsi, [rbx + CDP_IO_CAP]
    call mem_free_pages
    str xzr, [x19, #16]    // mov qword [rbx + CDP_IO_BUF], 0
    str xzr, [x19, #24]    // mov qword [rbx + CDP_IO_CAP], 0
cdp_close.done:
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// cdp_drop_client(rdi=cdp_ptr) - closes active WebSocket client cleanly
// ----------------------------------------------------------------------------
cdp_drop_client:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr w8, [x19, #4]    // mov eax, [rbx + CDP_CLIENT_FD]
    cmp w8, #0
    b.mi cdp_drop_client.done
    mov w0, w8
    call sys_close
    mov w14, #-1    // mov dword [rbx + CDP_CLIENT_FD], -1
    str w14, [x19, #4]
    str wzr, [x19, #12]    // mov dword [rbx + CDP_IS_WS], 0
cdp_drop_client.done:
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// cdp_serve_once(rdi=cdp_ptr, rsi=state_ptr, rdx=timeout_ms) -> rax = 1 if active, 0 idle
// ----------------------------------------------------------------------------
cdp_serve_once:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #24    // [rsp..rsp+15]=pollfd[2]

    mov x19, x0    // cdp_ptr
    mov x21, x1    // state_ptr

    ldr w8, [x19]    // mov eax, [rbx + CDP_LISTEN_FD]
    cmp w8, #0
    b.mi cdp_serve_once.idle

// pollfd[0] = listen_fd
    str w8, [x28]
    mov w14, #1
    strh w14, [x28, #4]
    strh wzr, [x28, #6]
    mov w1, #1    // nfds = 1

// pollfd[1] = client_fd if active
    ldr w22, [x19, #4]    // mov r13d, [rbx + CDP_CLIENT_FD]
    cmp w22, #0
    b.mi cdp_serve_once.do_poll
    str w22, [x28, #8]
    mov w14, #1
    strh w14, [x28, #12]
    strh wzr, [x28, #14]
    mov w1, #2    // nfds = 2

cdp_serve_once.do_poll:
    mov x0, x28
// rdx already holds timeout_ms
    call sys_poll
    cmp x8, #0
    b.le cdp_serve_once.idle

    mov w23, #0    // handled = 0

// 1. Handle incoming connection on listen_fd
    ldrh w14, [x28, #6]
    tst w14, #0x1
    b.eq cdp_serve_once.chk_client
    ldr w0, [x19]    // mov edi, [rbx + CDP_LISTEN_FD]
    mov w1, #0
    mov w2, #0
    call sys_accept
    cmp x8, #0
    b.mi cdp_serve_once.chk_client
    mov w23, w8    // save accepted new_fd
    mov w14, #1    // reuse 4 bytes of stack scratch for optval=1
    str w14, [x28, #16]
    mov w0, w23
    mov w1, #6    // mov esi, IPPROTO_TCP
    mov w2, #1    // mov edx, TCP_NODELAY
    add x3, x28, #16
    mov w4, #4
    call sys_setsockopt
    mov x0, x19
    mov x1, x21
    mov w2, w23    // new_fd
    call cdp_handle_new_conn
    mov w23, #1

cdp_serve_once.chk_client:
// 2. Handle incoming WebSocket frame on existing client_fd (if unchanged)
    cmp w22, #0
    b.mi cdp_serve_once.ret_handled
    ldr w15, [x19, #4]    // cmp r13d, [rbx + CDP_CLIENT_FD]
    cmp w22, w15
    b.ne cdp_serve_once.ret_handled
    ldrh w8, [x28, #14]
    tst w8, #0x1
    b.ne cdp_serve_once.ws_read
    tst w8, #0x18
    b.eq cdp_serve_once.ret_handled
    mov x0, x19
    call cdp_drop_client
    mov w23, #1
    b cdp_serve_once.ret_handled

cdp_serve_once.ws_read:
    mov x0, x19
    mov x1, x21
    call cdp_handle_ws_frame
    mov w23, #1

cdp_serve_once.ret_handled:
    mov w8, w23
    add x28, x28, #24
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
cdp_serve_once.idle:
    mov w8, #0
    add x28, x28, #24
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// 6. HTTP Endpoints & WebSocket Upgrade Handshake
// ============================================================================

// ----------------------------------------------------------------------------
// cdp_send_http_json(rdi=fd, rsi=tx_buf, rdx=body_ptr, rcx=body_len)
// Formats HTTP/1.1 200 OK JSON response headers and sends header + body.
// ----------------------------------------------------------------------------
cdp_send_http_json:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #128    // header scratch buffer
    mov x19, x0    // fd
    mov x21, x2    // body_ptr
    mov x22, x3    // body_len

    mov x0, x28
    mov w1, #0
    mov w2, #128
    adrp x3, http_200_pre
    add x3, x3, :lo12:http_200_pre
    call buf_append_cstr

    mov x0, x28
    mov x1, x8
    mov w2, #128
    mov x3, x22
    call buf_append_u64

    mov x0, x28
    mov x1, x8
    mov w2, #128
    adrp x3, http_200_mid
    add x3, x3, :lo12:http_200_mid
    call buf_append_cstr

    mov x0, x19
    mov x1, x28
    mov x2, x8
    call cdp_send_all
    cmp x8, #0
    b.mi cdp_send_http_json.done

    mov x0, x19
    mov x1, x21
    mov x2, x22
    call cdp_send_all
cdp_send_http_json.done:
    add x28, x28, #128
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// cdp_handle_new_conn(rdi=cdp_ptr, rsi=state_ptr, edx=new_fd)
// Reads HTTP request headers. Answers /json/version & /json/list and closes
// temp fd without disturbing an active WebSocket session. Upgrades WS requests
// and stores new_fd as CDP_CLIENT_FD.
// ----------------------------------------------------------------------------
cdp_handle_new_conn:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #256    // [0..7]=pollfd, [16..175]=ws_concat, [176..195]=sha1, [200..247]=b64

    mov x19, x0    // cdp_ptr
    mov x21, x1    // state_ptr
    mov w22, w2    // new_fd

    ldr x23, [x19, #16]    // mov r14, [rbx + CDP_IO_BUF]  ; RX_BUF = CDP_IO_BUF + 0
    mov w24, #0    // total_read = 0

// Read HTTP request headers up to 16 KB until "\r\n\r\n"
cdp_handle_new_conn.read_hdr:
    mov x13, #16380
    cmp x24, x13
    b.hs cdp_handle_new_conn.parse_req
    str w22, [x28]
    mov w14, #1
    strh w14, [x28, #4]
    strh wzr, [x28, #6]
    mov x0, x28
    mov w1, #1
    mov w2, #2000    // 2s timeout
    call sys_poll
    cmp x8, #0
    b.le cdp_handle_new_conn.close_temp

    mov w0, w22
    add x1, x23, x24
    mov w2, #16380
    sub x2, x2, x24
    call sys_read
    cmn x8, #4
    b.eq cdp_handle_new_conn.read_hdr
    cmp x8, #0
    b.le cdp_handle_new_conn.parse_req
    add x24, x24, x8
    strb wzr, [x23, x24]

// Check for end of headers "\r\n\r\n"
    mov x0, x23
    mov x1, x24
    adrp x2, hdr_crlfcrlf
    add x2, x2, :lo12:hdr_crlfcrlf
    mov w3, #4
    call str_find_substr
    cmp x8, #0
    b.mi cdp_handle_new_conn.read_hdr

cdp_handle_new_conn.parse_req:
    cbz x24, cdp_handle_new_conn.close_temp

// Check for WebSocket upgrade ("Sec-WebSocket-Key:")
    mov x0, x23
    mov x1, x24
    adrp x2, hdr_ws_key
    add x2, x2, :lo12:hdr_ws_key
    mov w3, #18
    call str_find_substr_ci
    cmp x8, #0
    b.pl cdp_handle_new_conn.do_ws_upgrade

// Check GET /json/version (allow ' ', '?', or '/' — Playwright fetches /json/version/)
    cmp x24, #18
    b.lo cdp_handle_new_conn.chk_list
    mov x0, x23
    adrp x1, req_json_ver
    add x1, x1, :lo12:req_json_ver
    mov w2, #17
    call str_casecmp
    cbnz x8, cdp_handle_new_conn.chk_list
    ldrb w8, [x23, #17]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_handle_new_conn.serve_version
    and w14, w8, #0xff
    cmp w14, #63
    b.eq cdp_handle_new_conn.serve_version
    and w14, w8, #0xff
    cmp w14, #47
    b.eq cdp_handle_new_conn.serve_version

cdp_handle_new_conn.chk_list:
// Check GET /json/list (allow ' ', '?', or '/')
    cmp x24, #15
    b.lo cdp_handle_new_conn.chk_json_root
    mov x0, x23
    adrp x1, req_json_list
    add x1, x1, :lo12:req_json_list
    mov w2, #14
    call str_casecmp
    cbnz x8, cdp_handle_new_conn.chk_json_root
    ldrb w8, [x23, #14]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_handle_new_conn.serve_list
    and w14, w8, #0xff
    cmp w14, #63
    b.eq cdp_handle_new_conn.serve_list
    and w14, w8, #0xff
    cmp w14, #47
    b.eq cdp_handle_new_conn.serve_list

cdp_handle_new_conn.chk_json_root:
// Check GET /json (followed by ' ', '?', or '/')
    cmp x24, #10
    b.lo cdp_handle_new_conn.serve_404
    mov x0, x23
    adrp x1, req_json_root
    add x1, x1, :lo12:req_json_root
    mov w2, #9
    call str_casecmp
    cbnz x8, cdp_handle_new_conn.serve_404
    ldrb w8, [x23, #9]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_handle_new_conn.serve_list
    and w14, w8, #0xff
    cmp w14, #63
    b.eq cdp_handle_new_conn.serve_list
    and w14, w8, #0xff
    cmp w14, #47
    b.eq cdp_handle_new_conn.serve_list

cdp_handle_new_conn.serve_404:
    mov w0, w22
    adrp x1, http_404_resp
    add x1, x1, :lo12:http_404_resp
    mov w2, #64
    call cdp_send_all
    b cdp_handle_new_conn.close_temp

cdp_handle_new_conn.serve_version:
// Build /json/version in TX_BUF
    ldr x23, [x19, #16]    // mov r14, [rbx + CDP_IO_BUF]
    add x23, x23, #1048576    // add r14, CDP_TX_OFF
    mov x0, x23
    mov w1, #0
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, j_ver_pre
    add x3, x3, :lo12:j_ver_pre
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr w3, [x19, #8]    // mov ecx, [rbx + CDP_PORT]
    call buf_append_u64
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, j_ver_ws_suf
    add x3, x3, :lo12:j_ver_ws_suf
    call buf_append_cstr

    mov w0, w22
    mov x1, x23
    mov x2, x23
    mov x3, x8
    call cdp_send_http_json
    b cdp_handle_new_conn.close_temp

cdp_handle_new_conn.serve_list:
// Build /json/list in TX_BUF for all active targets
    ldr x23, [x19, #16]    // mov r14, [rbx + CDP_IO_BUF]
    add x23, x23, #1048576    // add r14, CDP_TX_OFF
    mov w14, #91
    strb w14, [x23]
    mov w24, #1    // tx_pos
    mov w3, #0    // slot idx
    mov w2, #0    // emitted count
cdp_handle_new_conn.sl_loop:
    cmp w3, #8    // cmp ecx, MAX_TABS
    b.hs cdp_handle_new_conn.sl_done
    adrp x8, g_cdp_targets
    add x8, x8, :lo12:g_cdp_targets
    mov x1, x3
    lsl x1, x1, #8    // * CTGT_SIZE (256)
    add x8, x8, x1
    // cmp dword [rax + CTGT_USED], 0
    ldr w14, [x8]
    cbz w14, cdp_handle_new_conn.sl_next
    stp x2, x3, [x28, #-16]!
    str x8, [x28, #-8]!
    cbz w2, cdp_handle_new_conn.sl_no_c
    mov w14, #44
    strb w14, [x23, x24]
    add x24, x24, #1
cdp_handle_new_conn.sl_no_c:
    mov x0, x23
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, j_list_item_p1
    add x3, x3, :lo12:j_list_item_p1
    call buf_append_cstr
    ldr x3, [x28]
    add x3, x3, #8    // lea rcx, [rcx + CTGT_TID]
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, j_list_item_p2
    add x3, x3, :lo12:j_list_item_p2
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr x3, [x21, #56]    // mov rcx, [r12 + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x21, #64]    // mov r8d, [r12 + BS_DOC + DOC_TITLE_LEN]
    call json_escape_append
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, j_list_mid1
    add x3, x3, :lo12:j_list_mid1
    call buf_append_cstr
    mov x24, x8
    ldr x8, [x28]
    // cmp byte [rax + CTGT_URL], 0
    ldrb w14, [x8, #56]
    cbz w14, cdp_handle_new_conn.sl_cur_url
    add x0, x8, #56    // lea rdi, [rax + CTGT_URL]
    str x0, [x28, #-8]!
    call str_len
    ldr x3, [x28], #8
    mov x4, x8
    b cdp_handle_new_conn.sl_esc_url
cdp_handle_new_conn.sl_cur_url:
    add x3, x21, #1672    // lea rcx, [r12 + BS_URL_BUF]
    ldr w4, [x21, #1596]    // mov r8d, [r12 + BS_URL_LEN]
cdp_handle_new_conn.sl_esc_url:
    mov x0, x23
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    call json_escape_append
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, j_list_mid2
    add x3, x3, :lo12:j_list_mid2
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr w3, [x19, #8]    // mov ecx, [rbx + CDP_PORT]
    call buf_append_u64
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, j_list_item_p3
    add x3, x3, :lo12:j_list_item_p3
    call buf_append_cstr
    ldr x3, [x28]
    ldr w3, [x3, #4]    // mov ecx, [rcx + CTGT_ID_NUM]
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    call buf_append_u64
    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, j_list_item_p4
    add x3, x3, :lo12:j_list_item_p4
    call buf_append_cstr
    mov x24, x8
    ldp x8, x2, [x28], #16
    ldr x3, [x28], #8
    add w2, w2, #1
cdp_handle_new_conn.sl_next:
    add w3, w3, #1
    b cdp_handle_new_conn.sl_loop
cdp_handle_new_conn.sl_done:
    mov w14, #93
    strb w14, [x23, x24]
    add x24, x24, #1
    mov w0, w22
    mov x1, x23
    mov x2, x23
    mov x3, x24
    call cdp_send_http_json
    b cdp_handle_new_conn.close_temp

cdp_handle_new_conn.do_ws_upgrade:
// rax = offset of "Sec-WebSocket-Key:"
    add x8, x8, #18
// Skip spaces/tabs
cdp_handle_new_conn.ws_ws:
    cmp x8, x24
    b.hs cdp_handle_new_conn.close_temp
    ldrb w3, [x23, x8]
    and w14, w3, #0xff
    cmp w14, #32
    b.eq cdp_handle_new_conn.ws_ws_inc
    and w14, w3, #0xff
    cmp w14, #9
    b.eq cdp_handle_new_conn.ws_ws_inc
    b cdp_handle_new_conn.ws_key_start
cdp_handle_new_conn.ws_ws_inc:
    add x8, x8, #1
    b cdp_handle_new_conn.ws_ws
cdp_handle_new_conn.ws_key_start:
    mov x4, x8    // key start offset
cdp_handle_new_conn.ws_key_end:
    cmp x8, x24
    b.hs cdp_handle_new_conn.ws_key_done
    ldrb w3, [x23, x8]
    and w14, w3, #0xff
    cmp w14, #13
    b.eq cdp_handle_new_conn.ws_key_done
    and w14, w3, #0xff
    cmp w14, #10
    b.eq cdp_handle_new_conn.ws_key_done
    and w14, w3, #0xff
    cmp w14, #32
    b.eq cdp_handle_new_conn.ws_key_done
    and w14, w3, #0xff
    cmp w14, #9
    b.eq cdp_handle_new_conn.ws_key_done
    add x8, x8, #1
    b cdp_handle_new_conn.ws_key_end
cdp_handle_new_conn.ws_key_done:
    sub x8, x8, x4    // key_len
    cbz x8, cdp_handle_new_conn.close_temp
    cmp x8, #120
    b.hi cdp_handle_new_conn.close_temp

// Concatenate key + RFC 6455 GUID into [rsp+16]
    str x8, [x28, #-8]!
    add x0, x28, #24    // +8 due to push
    add x1, x23, x4
    mov x2, x8
    call mem_copy
    ldr x8, [x28], #8

    str x8, [x28, #-8]!
    add x0, x28, x8
    add x0, x0, #24
    adrp x1, ws_guid
    add x1, x1, :lo12:ws_guid
    mov w2, #36
    call mem_copy
    ldr x8, [x28], #8
    add x8, x8, #36

// Detect whether upgrade path is /devtools/browser/* before overwriting r14
    str x8, [x28, #-8]!
    sub x28, x28, #8    // keep 16-byte stack alignment for call
    mov x0, x23
    mov x1, x24
    adrp x2, s_dev_browser
    add x2, x2, :lo12:s_dev_browser
    mov w3, #17
    call str_find_substr
    str wzr, [x28, #24]    // [rsp+8] before push+sub = is_browser flag
    cmp x8, #0
    b.mi cdp_handle_new_conn.ws_not_browser
    mov w14, #1
    str w14, [x28, #24]
cdp_handle_new_conn.ws_not_browser:
    add x28, x28, #8
    ldr x8, [x28], #8

// SHA-1 -> [rsp+176]
    add x0, x28, #16
    mov x1, x8
    add x2, x28, #176
    call sha1_oneshot

// Base64 -> [rsp+200]
    add x0, x28, #176
    mov w1, #20
    add x2, x28, #200
    mov w3, #48
    call base64_encode
    mov x4, x8    // b64_len

// Format 101 Switching Protocols into TX_BUF
    ldr x23, [x19, #16]    // mov r14, [rbx + CDP_IO_BUF]
    add x23, x23, #1048576    // add r14, CDP_TX_OFF
    str x4, [x28, #-8]!
    mov x0, x23
    mov w1, #0
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, http_101_pre
    add x3, x3, :lo12:http_101_pre
    call buf_append_cstr
    ldr x4, [x28], #8

    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    add x3, x28, #200
    call buf_append

    mov x0, x23
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, http_crlfcrlf
    add x3, x3, :lo12:http_crlfcrlf
    call buf_append_cstr

    mov w0, w22
    mov x1, x23
    mov x2, x8
    call cdp_send_all
    cmp x8, #0
    b.mi cdp_handle_new_conn.close_temp

// Replace any previous WS client with this new one
    mov x0, x19
    call cdp_drop_client
    str w22, [x19, #4]    // mov [rbx + CDP_CLIENT_FD], r13d
    mov w14, #1    // mov dword [rbx + CDP_IS_WS], 1
    str w14, [x19, #12]
    str wzr, [x19, #32]    // mov dword [rbx + CDP_NEXT_CTX_ID], 0
    mov w14, #1    // mov dword [rbx + CDP_NEXT_LOADER], 1
    str w14, [x19, #36]
    ldr w8, [x28, #8]
    str w8, [x19, #40]    // mov [rbx + CDP_IS_BROWSER], eax
    str w8, [x19, #44]    // mov [rbx + CDP_EVENTS_ENABLED], eax
    b cdp_handle_new_conn.done

cdp_handle_new_conn.close_temp:
    mov w0, w22
    call sys_close
cdp_handle_new_conn.done:
    add x28, x28, #256
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// 7. RFC 6455 WebSocket Frame Reader
// ============================================================================

// ----------------------------------------------------------------------------
// cdp_handle_ws_frame(rdi=cdp_ptr, rsi=state_ptr)
// Reads one RFC 6455 frame from CDP_CLIENT_FD, unmasks if masked, handles
// Close (0x8), Ping (0x9), and Text (0x1 -> CDP JSON-RPC dispatch).
// ----------------------------------------------------------------------------
cdp_handle_ws_frame:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // [0..1]=hdr, [4..11]=extlen, [12..15]=mask4

    mov x19, x0    // cdp_ptr
    mov x21, x1    // state_ptr
    ldr w22, [x19, #4]    // mov r13d, [rbx + CDP_CLIENT_FD]

// Read 2-byte header
    mov w0, w22
    mov x1, x28
    mov w2, #2
    call sys_read_full
    cmp x8, #2
    b.ne cdp_handle_ws_frame.drop

    ldrb w23, [x28]    // byte0: fin|opcode
    and w23, w23, #0xf    // opcode
    ldrb w8, [x28, #1]    // byte1: mask|len7
    mov w24, w8
    lsr w24, w24, #7    // masked flag (0 or 1)
    and w8, w8, #0x7f    // len7

    cmp w8, #126
    b.eq cdp_handle_ws_frame.ext16
    cmp w8, #127
    b.eq cdp_handle_ws_frame.ext64
    mov x4, x8    // payload_len
    b cdp_handle_ws_frame.read_mask

cdp_handle_ws_frame.ext16:
    mov w0, w22
    add x1, x28, #4
    mov w2, #2
    call sys_read_full
    cmp x8, #2
    b.ne cdp_handle_ws_frame.drop
    ldrh w8, [x28, #4]
    rev16 w12, w8
    bfi x8, x12, #0, #16
    mov x4, x8
    b cdp_handle_ws_frame.read_mask

cdp_handle_ws_frame.ext64:
    mov w0, w22
    add x1, x28, #4
    mov w2, #8
    call sys_read_full
    cmp x8, #8
    b.ne cdp_handle_ws_frame.drop
    ldr x4, [x28, #4]
    rev x4, x4

cdp_handle_ws_frame.read_mask:
    str x4, [x28, #-8]!    // save payload_len
    cbz w24, cdp_handle_ws_frame.read_payload
    mov w0, w22
    add x1, x28, #20    // rsp+12 + 8 (due to push r8)
    mov w2, #4
    call sys_read_full
    cmp x8, #4
    b.ne cdp_handle_ws_frame.drop_pop

cdp_handle_ws_frame.read_payload:
    ldr x4, [x28], #8    // payload_len
    mov x13, #0xfffff    // cmp r8, CDP_RX_CAP - 1
    cmp x4, x13
    b.hi cdp_handle_ws_frame.drop

    ldr x5, [x19, #16]    // mov r9, [rbx + CDP_IO_BUF]  ; RX_BUF
    cbz x4, cdp_handle_ws_frame.unmask_done

    stp x5, x4, [x28, #-16]!
    mov w0, w22
    mov x1, x5
    mov x2, x4
    call sys_read_full
    ldp x5, x4, [x28], #16
    cmp x8, x4
    b.ne cdp_handle_ws_frame.drop

// Unmask in-place if masked
    cbz w24, cdp_handle_ws_frame.unmask_done
    mov w3, #0
cdp_handle_ws_frame.unmask:
    cmp x3, x4
    b.hs cdp_handle_ws_frame.unmask_done
    mov x8, x3
    and w8, w8, #0x3
    add x16, x28, x8
    ldrb w14, [x16, #12]
    bfi x8, x14, #0, #8
    ldrb w14, [x5, x3]
    eor w14, w14, w8
    strb w14, [x5, x3]
    add x3, x3, #1
    b cdp_handle_ws_frame.unmask

cdp_handle_ws_frame.unmask_done:
    strb wzr, [x5, x4]

// Dispatch opcode
    cmp w23, #8    // Close
    b.eq cdp_handle_ws_frame.op_close
    cmp w23, #9    // Ping
    b.eq cdp_handle_ws_frame.op_ping
    cmp w23, #1    // Text
    b.eq cdp_handle_ws_frame.op_text
    b cdp_handle_ws_frame.done

cdp_handle_ws_frame.op_close:
    mov w14, #136    // FIN|Close (0x88), len=0 (0x00)
    strh w14, [x28]
    mov w0, w22
    mov x1, x28
    mov w2, #2
    call cdp_send_all
    b cdp_handle_ws_frame.drop

cdp_handle_ws_frame.op_ping:
    mov w0, w22
    mov w1, #138    // FIN|Pong
    mov x2, x5
    mov x3, x4
    call ws_send_frame
    cmp x8, #0
    b.mi cdp_handle_ws_frame.drop
    b cdp_handle_ws_frame.done

cdp_handle_ws_frame.op_text:
    mov x0, x19
    mov x1, x21
    mov x2, x5    // payload
    mov x3, x4    // payload_len
    call cdp_dispatch_json
    b cdp_handle_ws_frame.done

cdp_handle_ws_frame.drop_pop:
    ldr x4, [x28], #8
cdp_handle_ws_frame.drop:
    mov x0, x19
    call cdp_drop_client
cdp_handle_ws_frame.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// 8. CDP JSON-RPC & Playwright Compatibility Helpers + Dispatcher
// ============================================================================

// ----------------------------------------------------------------------------
// cdp_json_bool_true(rdi=obj, rsi=len, rdx=key, rcx=key_len) -> eax = 1 if true else 0
// ----------------------------------------------------------------------------
cdp_json_bool_true:
    cbz x0, cdp_json_bool_true.no_early
    cbz x1, cdp_json_bool_true.no_early
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!    // 3 pushes + ret = 32B (16B aligned)
    mov x19, x0
    mov x21, x1
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_json_bool_true.no
    add x3, x8, #4
    cmp x3, x21
    b.hi cdp_json_bool_true.no
    ldr w14, [x19, x8]    // "true"
    movz w13, #0x7274
    movk w13, #0x6575, lsl #16
    cmp w14, w13
    b.ne cdp_json_bool_true.no
    mov w8, #1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
cdp_json_bool_true.no:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
cdp_json_bool_true.no_early:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// cdp_is_json_number(rdi=ptr, rsi=len) -> eax = 1 if valid JSON number, else 0
// ----------------------------------------------------------------------------
cdp_is_json_number:
    cbz x0, cdp_is_json_number.no
    cbz x1, cdp_is_json_number.no
    mov w3, #0
    ldrb w14, [x0]
    cmp w14, #45
    b.ne cdp_is_json_number.int_part
    add x3, x3, #1
    cmp x3, x1
    b.hs cdp_is_json_number.no
cdp_is_json_number.int_part:
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #48
    b.eq cdp_is_json_number.zero_lead
    and w14, w8, #0xff
    cmp w14, #49
    b.lo cdp_is_json_number.no
    and w14, w8, #0xff
    cmp w14, #57
    b.hi cdp_is_json_number.no
    add x3, x3, #1
cdp_is_json_number.int_digits:
    cmp x3, x1
    b.hs cdp_is_json_number.yes
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo cdp_is_json_number.chk_dot
    and w14, w8, #0xff
    cmp w14, #57
    b.hi cdp_is_json_number.chk_dot
    add x3, x3, #1
    b cdp_is_json_number.int_digits
cdp_is_json_number.zero_lead:
    add x3, x3, #1
    cmp x3, x1
    b.hs cdp_is_json_number.yes
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo cdp_is_json_number.chk_dot
    and w14, w8, #0xff
    cmp w14, #57
    b.ls cdp_is_json_number.no    // leading zero followed by digit is invalid JSON
cdp_is_json_number.chk_dot:
    and w14, w8, #0xff
    cmp w14, #46
    b.ne cdp_is_json_number.no
    add x3, x3, #1
    cmp x3, x1
    b.hs cdp_is_json_number.no    // trailing dot without fraction digits
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo cdp_is_json_number.no
    and w14, w8, #0xff
    cmp w14, #57
    b.hi cdp_is_json_number.no
    add x3, x3, #1
cdp_is_json_number.frac_digits:
    cmp x3, x1
    b.hs cdp_is_json_number.yes
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo cdp_is_json_number.no
    and w14, w8, #0xff
    cmp w14, #57
    b.hi cdp_is_json_number.no
    add x3, x3, #1
    b cdp_is_json_number.frac_digits
cdp_is_json_number.yes:
    mov w8, #1
    return
cdp_is_json_number.no:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// cdp_append_typed_result(rdi=dst, rsi=pos, rdx=cap, rcx=val_ptr, r8=val_len, r9d=force_str)
// -> rax = new_pos. Appends RemoteObject JSON {"type":...,"value":...}.
// ----------------------------------------------------------------------------
cdp_append_typed_result:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!    // 5 pushes + ret = 48B (16B aligned)
    mov x19, x0    // dst
    mov x21, x1    // pos
    mov x22, x2    // cap
    mov x23, x3    // val_ptr
    mov x24, x4    // val_len

    cbnz w5, cdp_append_typed_result.as_string

// Check "undefined"
    cmp x24, #9
    b.ne cdp_append_typed_result.chk_true
    mov x0, x23
    mov w1, #9
    adrp x2, p_undefined
    add x2, x2, :lo12:p_undefined
    mov w3, #9
    call str_eq
    cbz x8, cdp_append_typed_result.chk_true
    mov x0, x19
    mov x1, x21
    mov x2, x22
    adrp x3, r_val_undef
    add x3, x3, :lo12:r_val_undef
    call buf_append_cstr
    b cdp_append_typed_result.ret

cdp_append_typed_result.chk_true:
    cmp x24, #4
    b.ne cdp_append_typed_result.chk_false
    mov x0, x23
    mov w1, #4
    adrp x2, p_true
    add x2, x2, :lo12:p_true
    mov w3, #4
    call str_eq
    cbz x8, cdp_append_typed_result.chk_null
    mov x0, x19
    mov x1, x21
    mov x2, x22
    adrp x3, r_val_true
    add x3, x3, :lo12:r_val_true
    call buf_append_cstr
    b cdp_append_typed_result.ret

cdp_append_typed_result.chk_null:
    mov x0, x23
    mov w1, #4
    adrp x2, p_null
    add x2, x2, :lo12:p_null
    mov w3, #4
    call str_eq
    cbz x8, cdp_append_typed_result.chk_num
    mov x0, x19
    mov x1, x21
    mov x2, x22
    adrp x3, r_val_null
    add x3, x3, :lo12:r_val_null
    call buf_append_cstr
    b cdp_append_typed_result.ret

cdp_append_typed_result.chk_false:
    cmp x24, #5
    b.ne cdp_append_typed_result.chk_num
    mov x0, x23
    mov w1, #5
    adrp x2, p_false
    add x2, x2, :lo12:p_false
    mov w3, #5
    call str_eq
    cbz x8, cdp_append_typed_result.chk_num
    mov x0, x19
    mov x1, x21
    mov x2, x22
    adrp x3, r_val_false
    add x3, x3, :lo12:r_val_false
    call buf_append_cstr
    b cdp_append_typed_result.ret

cdp_append_typed_result.chk_num:
    mov x0, x23
    mov x1, x24
    call cdp_is_json_number
    cbz w8, cdp_append_typed_result.as_string
    mov x0, x19
    mov x1, x21
    mov x2, x22
    adrp x3, r_val_num_pre
    add x3, x3, :lo12:r_val_num_pre
    call buf_append_cstr
    mov x0, x19
    mov x1, x8
    mov x2, x22
    mov x3, x23
    mov x4, x24
    call buf_append
    mov x0, x19
    mov x1, x8
    mov x2, x22
    adrp x3, r_val_num_suf
    add x3, x3, :lo12:r_val_num_suf
    call buf_append_cstr
    b cdp_append_typed_result.ret

cdp_append_typed_result.as_string:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    adrp x3, r_val_str_pre
    add x3, x3, :lo12:r_val_str_pre
    call buf_append_cstr
    mov x0, x19
    mov x1, x8
    mov x2, x22
    mov x3, x23
    mov x4, x24
    call json_escape_append
    mov x0, x19
    mov x1, x8
    mov x2, x22
    adrp x3, r_val_str_suf
    add x3, x3, :lo12:r_val_str_suf
    call buf_append_cstr

cdp_append_typed_result.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// cdp_get_cur_title(rdi=state_ptr, rsi=out_len_ptr) -> rax = title_ptr
// ----------------------------------------------------------------------------
cdp_get_cur_title:
    ldr x8, [x0, #56]    // mov rax, [rdi + BS_DOC + DOC_TITLE_PTR]
    ldr w3, [x0, #64]    // mov ecx, [rdi + BS_DOC + DOC_TITLE_LEN]
    cbz x8, cdp_get_cur_title.def
    cmp w3, #0
    b.le cdp_get_cur_title.def
    str x3, [x1]
    return
cdp_get_cur_title.def:
    adrp x8, s_def_title
    add x8, x8, :lo12:s_def_title
    mov x14, #10
    str x14, [x1]
    return

// ----------------------------------------------------------------------------
// cdp_get_cur_url(rdi=state_ptr, rsi=out_len_ptr) -> rax = url_ptr
// ----------------------------------------------------------------------------
cdp_get_cur_url:
    ldr w3, [x0, #1596]    // mov ecx, [rdi + BS_URL_LEN]
    cmp w3, #0
    b.le cdp_get_cur_url.def
    add x8, x0, #1672    // lea rax, [rdi + BS_URL_BUF]
    str x3, [x1]
    return
cdp_get_cur_url.def:
    adrp x8, s_about_blank
    add x8, x8, :lo12:s_about_blank
    mov x14, #11
    str x14, [x1]
    return

// ----------------------------------------------------------------------------
// cdp_begin_reply(rdi=dst, rsi=cap, rdx=cmd_id, rcx=sid_ptr, r8=sid_len) -> rax = pos
// Writes '{"id":<cmd_id>' and optional ',"sessionId":"<sid>"'.
// ----------------------------------------------------------------------------
cdp_begin_reply:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!    // 16B aligned
    mov x19, x0    // dst
    mov x21, x1    // cap
    mov x22, x2    // cmd_id
    mov x23, x3    // sid_ptr
    mov x24, x4    // sid_len

    mov x0, x19
    mov w1, #0
    mov x2, x21
    adrp x3, r_id_pre
    add x3, x3, :lo12:r_id_pre
    call buf_append_cstr

    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov x3, x22
    call buf_append_i64

    cmp x24, #0
    b.le cdp_begin_reply.done
    mov x0, x19
    mov x1, x8
    mov x2, x21
    adrp x3, r_sid_mid
    add x3, x3, :lo12:r_sid_mid
    call buf_append_cstr

    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov x3, x23
    mov x4, x24
    call json_escape_append

    mov x0, x19
    mov x1, x8
    mov x2, x21
    adrp x3, r_quote
    add x3, x3, :lo12:r_quote
    call buf_append_cstr
cdp_begin_reply.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// cdp_send_event_raw(rdi=cdp_ptr, rsi=method_cstr, rdx=params_ptr, rcx=params_len,
//                    r8=sid_ptr, r9=sid_len)
// Builds {"method":"<method>"(,"sessionId":"<sid>"),"params":<params>} in EVT_BUF
// and sends over CDP_CLIENT_FD. Does not touch TX_BUF or TMP_BUF.
// ----------------------------------------------------------------------------
cdp_send_event_raw:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // 5 pushes + 32 + ret = 80B (16B aligned)
    mov x19, x0    // cdp_ptr
    str x2, [x28]    // params_ptr
    str x3, [x28, #8]    // params_len
    str x4, [x28, #16]    // sid_ptr
    str x5, [x28, #24]    // sid_len
    mov x22, x1    // method_cstr

    ldr x21, [x19, #16]    // mov r12, [rbx + CDP_IO_BUF]
    add x21, x21, #1966080    // add r12, CDP_EVT_OFF  ; evt_buf

    mov x0, x21
    mov w1, #0
    mov w2, #0x20000    // mov edx, CDP_EVT_CAP
    adrp x3, e_meth_pre
    add x3, x3, :lo12:e_meth_pre
    call buf_append_cstr

    mov x0, x21
    mov x1, x8
    mov w2, #0x20000    // mov edx, CDP_EVT_CAP
    mov x3, x22
    call buf_append_cstr

    mov x0, x21
    mov x1, x8
    mov w2, #0x20000    // mov edx, CDP_EVT_CAP
    adrp x3, r_quote
    add x3, x3, :lo12:r_quote
    call buf_append_cstr

    ldr x14, [x28, #24]
    cmp x14, #0
    b.le cdp_send_event_raw.no_sid
    mov x0, x21
    mov x1, x8
    mov w2, #0x20000    // mov edx, CDP_EVT_CAP
    adrp x3, r_sid_mid
    add x3, x3, :lo12:r_sid_mid
    call buf_append_cstr

    mov x0, x21
    mov x1, x8
    mov w2, #0x20000    // mov edx, CDP_EVT_CAP
    ldr x3, [x28, #16]
    ldr x4, [x28, #24]
    call json_escape_append

    mov x0, x21
    mov x1, x8
    mov w2, #0x20000    // mov edx, CDP_EVT_CAP
    adrp x3, r_quote
    add x3, x3, :lo12:r_quote
    call buf_append_cstr

cdp_send_event_raw.no_sid:
    mov x0, x21
    mov x1, x8
    mov w2, #0x20000    // mov edx, CDP_EVT_CAP
    adrp x3, e_params_sid
    add x3, x3, :lo12:e_params_sid
    call buf_append_cstr

    mov x0, x21
    mov x1, x8
    mov w2, #0x20000    // mov edx, CDP_EVT_CAP
    ldr x3, [x28]
    ldr x4, [x28, #8]
    call buf_append

    mov x0, x21
    mov x1, x8
    mov w2, #0x20000    // mov edx, CDP_EVT_CAP
    adrp x3, e_close_obj
    add x3, x3, :lo12:e_close_obj
    call buf_append_cstr

    ldr w0, [x19, #4]    // mov edi, [rbx + CDP_CLIENT_FD]
    mov x1, x21
    mov x2, x8
    call ws_send_text

    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// cdp_emit_exec_ctx(rdi=cdp_ptr, rsi=ctx_id, rdx=world_ptr, rcx=world_len,
//                   r8d=is_default, r9=sid_cstr_or_null)
// Emits Runtime.executionContextCreated event.
// ----------------------------------------------------------------------------
cdp_emit_exec_ctx:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #544    // [0..511]=params_buf, [512]=ctx_id, [520]=world_ptr, [528]=world_len, [536]=is_def
    mov x19, x0    // cdp_ptr
    str x1, [x28, #512]    // ctx_id
    str x2, [x28, #520]    // world_ptr
    str x3, [x28, #528]    // world_len
    str x4, [x28, #536]    // is_default
    mov x23, x5    // sid_cstr

    mov x0, x28
    mov w1, #0
    mov w2, #512
    adrp x3, ep_ctx_p1
    add x3, x3, :lo12:ep_ctx_p1
    call buf_append_cstr

    mov x0, x28
    mov x1, x8
    mov w2, #512
    ldr x3, [x28, #512]
    call buf_append_u64

    mov x0, x28
    mov x1, x8
    mov w2, #512
    adrp x3, ep_ctx_p2
    add x3, x3, :lo12:ep_ctx_p2
    call buf_append_cstr

    mov x0, x28
    mov x1, x8
    mov w2, #512
    ldr x3, [x28, #520]
    ldr x4, [x28, #528]
    call json_escape_append

    mov x0, x28
    mov x1, x8
    mov w2, #512
    adrp x3, ep_ctx_p3
    add x3, x3, :lo12:ep_ctx_p3
    call buf_append_cstr

    mov x0, x28
    mov x1, x8
    mov w2, #512
    ldr x3, [x28, #512]
    call buf_append_u64

    adrp x3, ep_ctx_p4_iso
    add x3, x3, :lo12:ep_ctx_p4_iso
    ldr x14, [x28, #536]
    cbz x14, cdp_emit_exec_ctx.ctx_tail
    adrp x3, ep_ctx_p4_def
    add x3, x3, :lo12:ep_ctx_p4_def
cdp_emit_exec_ctx.ctx_tail:
    mov x0, x28
    mov x1, x8
    mov w2, #512
    call buf_append_cstr
    mov x21, x8    // params_len

    mov w24, #0    // sid_len = 0
    cbz x23, cdp_emit_exec_ctx.send_ctx
    mov x0, x23
    call str_len
    mov x24, x8
cdp_emit_exec_ctx.send_ctx:
    mov x0, x19
    adrp x1, ev_exec_ctx
    add x1, x1, :lo12:ev_exec_ctx
    mov x2, x28
    mov x3, x21
    mov x4, x23
    mov x5, x24
    call cdp_send_event_raw

    add x28, x28, #544
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// cdp_dispatch_json(rdi=cdp_ptr, rsi=state_ptr, rdx=json, rcx=json_len)
// Parses id, sessionId, method, params and executes the corresponding CDP command.
// ----------------------------------------------------------------------------
cdp_dispatch_json:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Local stack layout (288 bytes, 16-byte aligned with 5 pushes + ret):
//   [rsp + 0]   qword: cmd_id
//   [rsp + 8]   qword: params_ptr
//   [rsp + 16]  qword: params_len
//   [rsp + 24]  qword: method_len
//   [rsp + 32]  qword: tmp_val0 (res_len / png_ptr / expr_ptr)
//   [rsp + 40]  qword: tmp_val1 (eval_rc / png_len / expr_len)
//   [rsp + 48]  qword: tmp_val2 (png_alloc / rbv_flag)
//   [rsp + 56]  qword: tmp_val3 (b64_buf / force_str)
//   [rsp + 64]  qword: tmp_val4 (b64_cap / loader_id)
//   [rsp + 72]  qword: tx_buf
//   [rsp + 80]  qword: sid_len
//   [rsp + 88]  qword: tmp_val5 (ctx_id / scratch)
//   [rsp + 96]  64 bytes: sid_buf (NUL-terminated)
//   [rsp + 160] 96 bytes: method_buf
//   [rsp + 256] 32 bytes: scratch_buf
    sub x28, x28, #288

    mov x19, x0    // cdp_ptr
    mov x21, x1    // state_ptr
    mov x22, x2    // json
    mov x23, x3    // json_len

    str xzr, [x28]    // default id = 0
    str xzr, [x28, #8]    // params_ptr = 0
    str xzr, [x28, #16]    // params_len = 0
    str xzr, [x28, #24]    // method_len = 0
    str xzr, [x28, #80]    // sid_len = 0
    strb wzr, [x28, #96]    // sid_buf[0] = 0

    ldr x8, [x19, #16]    // mov rax, [rbx + CDP_IO_BUF]
    add x8, x8, #1048576    // add rax, CDP_TX_OFF
    str x8, [x28, #72]    // tx_buf

// 1. Extract "id"
    mov x0, x22
    mov x1, x23
    adrp x2, k_id
    add x2, x2, :lo12:k_id
    mov w3, #2
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.find_sid
    add x0, x22, x8
    mov x1, x23
    sub x1, x1, x8
    mov x2, x28
    call dec_to_i64

cdp_dispatch_json.find_sid:
// 2. Extract optional "sessionId"
    mov x0, x22
    mov x1, x23
    adrp x2, k_sessionId
    add x2, x2, :lo12:k_sessionId
    mov w3, #9
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.find_method
    add x0, x22, x8
    mov x1, x23
    sub x1, x1, x8
    add x2, x28, #96
    mov w3, #64
    call json_parse_string
    cmp x8, #0
    b.le cdp_dispatch_json.find_method
    str x8, [x28, #80]    // sid_len
    mov w14, #1    // mov dword [rbx + CDP_EVENTS_ENABLED], 1
    str w14, [x19, #44]

cdp_dispatch_json.find_method:
// 3. Extract "method"
    mov x0, x22
    mov x1, x23
    adrp x2, k_method
    add x2, x2, :lo12:k_method
    mov w3, #6
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.done
    add x0, x22, x8
    mov x1, x23
    sub x1, x1, x8
    add x2, x28, #160
    mov w3, #96
    call json_parse_string
    cmp x8, #0
    b.mi cdp_dispatch_json.done
    str x8, [x28, #24]    // method_len

// 4. Locate "params" object (optional)
    mov x0, x22
    mov x1, x23
    adrp x2, k_params
    add x2, x2, :lo12:k_params
    mov w3, #6
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.begin_resp
    add x3, x22, x8
    str x3, [x28, #8]    // params_ptr
    mov x3, x23
    sub x3, x3, x8
    str x3, [x28, #16]    // params_len

cdp_dispatch_json.begin_resp:
// Start standard TX_BUF response prefix: '{"id":<ID>(,"sessionId":"<sid>")'
    ldr x0, [x28, #72]
    mov w1, #0x80000    // mov rsi, CDP_TX_CAP
    ldr x2, [x28]
    add x3, x28, #96
    ldr x4, [x28, #80]
    call cdp_begin_reply
    mov x24, x8    // r15 = tx_pos

// Match method name
// 1) Browser.getVersion
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_browser_ver
    add x2, x2, :lo12:m_browser_ver
    mov w3, #18
    call str_eq
    cbnz x8, cdp_dispatch_json.h_browser_ver

// 2) Browser.getBrowserContexts
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_browser_ctxs
    add x2, x2, :lo12:m_browser_ctxs
    mov w3, #26
    call str_eq
    cbnz x8, cdp_dispatch_json.h_browser_ctxs

// 3) Target.setAutoAttach
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_set_auto_att
    add x2, x2, :lo12:m_set_auto_att
    mov w3, #20
    call str_eq
    cbnz x8, cdp_dispatch_json.h_set_auto_att

// 4) Target.setDiscoverTargets
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_set_discover
    add x2, x2, :lo12:m_set_discover
    mov w3, #25
    call str_eq
    cbnz x8, cdp_dispatch_json.h_set_discover

// 5) Target.getTargets
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_get_targets
    add x2, x2, :lo12:m_get_targets
    mov w3, #17
    call str_eq
    cbnz x8, cdp_dispatch_json.h_get_targets

// 6) Target.getTargetInfo
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_get_tgt_info
    add x2, x2, :lo12:m_get_tgt_info
    mov w3, #20
    call str_eq
    cbnz x8, cdp_dispatch_json.h_get_tgt_info

// 7) Target.attachToTarget
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_attach_tgt
    add x2, x2, :lo12:m_attach_tgt
    mov w3, #21
    call str_eq
    cbnz x8, cdp_dispatch_json.h_attach_tgt

// 7b) Target.createTarget
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_create_tgt
    add x2, x2, :lo12:m_create_tgt
    mov w3, #19
    call str_eq
    cbnz x8, cdp_dispatch_json.h_create_tgt

// 7c) Target.closeTarget
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_close_tgt
    add x2, x2, :lo12:m_close_tgt
    mov w3, #18
    call str_eq
    cbnz x8, cdp_dispatch_json.h_close_tgt

// 8) Page.enable
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_page_enable
    add x2, x2, :lo12:m_page_enable
    mov w3, #11
    call str_eq
    cbnz x8, cdp_dispatch_json.h_empty_ok

// 9) Page.getFrameTree
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_page_ftree
    add x2, x2, :lo12:m_page_ftree
    mov w3, #17
    call str_eq
    cbnz x8, cdp_dispatch_json.h_page_ftree

// 10) Page.setLifecycleEventsEnabled
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_page_lce
    add x2, x2, :lo12:m_page_lce
    mov w3, #30
    call str_eq
    cbnz x8, cdp_dispatch_json.h_page_lce

// 11) Page.addScriptToEvaluateOnNewDocument
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_page_addscr
    add x2, x2, :lo12:m_page_addscr
    mov w3, #37
    call str_eq
    cbnz x8, cdp_dispatch_json.h_page_addscr

// 12) Page.createIsolatedWorld
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_page_isow
    add x2, x2, :lo12:m_page_isow
    mov w3, #24
    call str_eq
    cbnz x8, cdp_dispatch_json.h_page_isow

// 13) Page.getLayoutMetrics
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_page_metrics
    add x2, x2, :lo12:m_page_metrics
    mov w3, #21
    call str_eq
    cbnz x8, cdp_dispatch_json.h_page_metrics

// 14) Page.navigate
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_page_nav
    add x2, x2, :lo12:m_page_nav
    mov w3, #13
    call str_eq
    cbnz x8, cdp_dispatch_json.h_page_nav

// 15) Page.captureScreenshot
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_page_shot
    add x2, x2, :lo12:m_page_shot
    mov w3, #22
    call str_eq
    cbnz x8, cdp_dispatch_json.h_page_shot

// 16) Runtime.enable
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_rt_enable
    add x2, x2, :lo12:m_rt_enable
    mov w3, #14
    call str_eq
    cbnz x8, cdp_dispatch_json.h_rt_enable

// 17) Runtime.evaluate
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_rt_eval
    add x2, x2, :lo12:m_rt_eval
    mov w3, #16
    call str_eq
    cbnz x8, cdp_dispatch_json.h_rt_eval

// 18) Runtime.callFunctionOn
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_rt_callfn
    add x2, x2, :lo12:m_rt_callfn
    mov w3, #22
    call str_eq
    cbnz x8, cdp_dispatch_json.h_rt_callfn

// 19) DOM.getDocument
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_dom_doc
    add x2, x2, :lo12:m_dom_doc
    mov w3, #15
    call str_eq
    cbnz x8, cdp_dispatch_json.h_dom_doc

// 20) DOM.querySelector
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_dom_qs
    add x2, x2, :lo12:m_dom_qs
    mov w3, #17
    call str_eq
    cbnz x8, cdp_dispatch_json.h_dom_qs

// 21) DOM.querySelectorAll
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_dom_qsa
    add x2, x2, :lo12:m_dom_qsa
    mov w3, #20
    call str_eq
    cbnz x8, cdp_dispatch_json.h_dom_qsa

// 22) DOM.getOuterHTML
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_dom_outer
    add x2, x2, :lo12:m_dom_outer
    mov w3, #16
    call str_eq
    cbnz x8, cdp_dispatch_json.h_dom_outer

// 22b) CSS.setStyleTexts .. 35) Network.deleteCookies via compact matcher
    add x22, x28, #160    // method_buf
    ldr x23, [x28, #24]    // method_len
    mov x0, x22
    mov x1, x23
    adrp x2, m_css_set_txt
    add x2, x2, :lo12:m_css_set_txt
    mov w3, #17
    call str_eq
    cbnz w8, cdp_dispatch_json.h_css_set_txt
    mov x0, x22
    mov x1, x23
    adrp x2, m_a11y_tree
    add x2, x2, :lo12:m_a11y_tree
    mov w3, #27
    call str_eq
    cbnz w8, cdp_dispatch_json.h_a11y_tree
    mov x0, x22
    mov x1, x23
    adrp x2, m_dom_box
    add x2, x2, :lo12:m_dom_box
    mov w3, #15
    call str_eq
    cbnz w8, cdp_dispatch_json.h_dom_box
    mov x0, x22
    mov x1, x23
    adrp x2, m_dom_quads
    add x2, x2, :lo12:m_dom_quads
    mov w3, #19
    call str_eq
    cbnz w8, cdp_dispatch_json.h_dom_quads
    mov x0, x22
    mov x1, x23
    adrp x2, m_dom_desc
    add x2, x2, :lo12:m_dom_desc
    mov w3, #16
    call str_eq
    cbnz w8, cdp_dispatch_json.h_dom_desc
    mov x0, x22
    mov x1, x23
    adrp x2, m_dom_resolve
    add x2, x2, :lo12:m_dom_resolve
    mov w3, #15
    call str_eq
    cbnz w8, cdp_dispatch_json.h_dom_resolve
    mov x0, x22
    mov x1, x23
    adrp x2, m_inp_mouse
    add x2, x2, :lo12:m_inp_mouse
    mov w3, #24
    call str_eq
    cbnz w8, cdp_dispatch_json.h_inp_mouse
    mov x0, x22
    mov x1, x23
    adrp x2, m_inp_key
    add x2, x2, :lo12:m_inp_key
    mov w3, #22
    call str_eq
    cbnz w8, cdp_dispatch_json.h_inp_key
    mov x0, x22
    mov x1, x23
    adrp x2, m_inp_text
    add x2, x2, :lo12:m_inp_text
    mov w3, #16
    call str_eq
    cbnz w8, cdp_dispatch_json.h_inp_text
    mov x0, x22
    mov x1, x23
    adrp x2, m_emu_metrics
    add x2, x2, :lo12:m_emu_metrics
    mov w3, #34
    call str_eq
    cbnz w8, cdp_dispatch_json.h_emu_metrics
    mov x0, x22
    mov x1, x23
    adrp x2, m_net_getck
    add x2, x2, :lo12:m_net_getck
    mov w3, #18
    call str_eq
    cbnz w8, cdp_dispatch_json.h_get_cookies
    mov x0, x22
    mov x1, x23
    adrp x2, m_sto_getck
    add x2, x2, :lo12:m_sto_getck
    mov w3, #18
    call str_eq
    cbnz w8, cdp_dispatch_json.h_get_cookies
    mov x0, x22
    mov x1, x23
    adrp x2, m_net_setck
    add x2, x2, :lo12:m_net_setck
    mov w3, #17
    call str_eq
    cbnz w8, cdp_dispatch_json.h_set_cookie
    mov x0, x22
    mov x1, x23
    adrp x2, m_net_setcks
    add x2, x2, :lo12:m_net_setcks
    mov w3, #18
    call str_eq
    cbnz w8, cdp_dispatch_json.h_set_cookies
    mov x0, x22
    mov x1, x23
    adrp x2, m_sto_setcks
    add x2, x2, :lo12:m_sto_setcks
    mov w3, #18
    call str_eq
    cbnz w8, cdp_dispatch_json.h_set_cookies
    mov x0, x22
    mov x1, x23
    adrp x2, m_net_delck
    add x2, x2, :lo12:m_net_delck
    mov w3, #21
    call str_eq
    cbnz w8, cdp_dispatch_json.h_del_cookies

// Graceful fallback for Playwright setup/teardown commands -> {"result":{}}
cdp_dispatch_json.h_empty_ok:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_empty_res
    add x3, x3, :lo12:r_empty_res
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Browser.getVersion ---
cdp_dispatch_json.h_browser_ver:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_browser_ver
    add x3, x3, :lo12:r_browser_ver
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Browser.getBrowserContexts ---
cdp_dispatch_json.h_browser_ctxs:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_browser_ctxs
    add x3, x3, :lo12:r_browser_ctxs
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Target.setAutoAttach ---
cdp_dispatch_json.h_set_auto_att:
    mov w14, #1    // mov dword [rbx + CDP_EVENTS_ENABLED], 1
    str w14, [x19, #44]
// Only attach PAGE1 on browser-level call (no incoming sessionId)
    ldr x14, [x28, #80]
    cbnz x14, cdp_dispatch_json.h_empty_ok

// Build Target.attachedToTarget params in TMP_BUF
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    mov x0, x22
    mov w1, #0
    mov w2, #4096
    adrp x3, ep_att_p1
    add x3, x3, :lo12:ep_att_p1
    call buf_append_cstr
    mov x23, x8

    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_title
    mov x0, x22
    mov x1, x23
    mov w2, #4096
    mov x3, x8
    ldr x4, [x28, #88]
    call json_escape_append

    mov x0, x22
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_att_p2
    add x3, x3, :lo12:ep_att_p2
    call buf_append_cstr
    mov x23, x8

    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_url
    mov x0, x22
    mov x1, x23
    mov w2, #4096
    mov x3, x8
    ldr x4, [x28, #88]
    call json_escape_append

    mov x0, x22
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_att_p3
    add x3, x3, :lo12:ep_att_p3
    call buf_append_cstr

    mov x0, x19
    adrp x1, ev_attached
    add x1, x1, :lo12:ev_attached
    mov x2, x22
    mov x3, x8
    mov w4, #0
    mov w5, #0
    call cdp_send_event_raw
    b cdp_dispatch_json.h_empty_ok

// --- Target.setDiscoverTargets ---
cdp_dispatch_json.h_set_discover:
    mov w14, #1    // mov dword [rbx + CDP_EVENTS_ENABLED], 1
    str w14, [x19, #44]
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    mov x0, x22
    mov w1, #0
    mov w2, #4096
    adrp x3, ep_tc_p1
    add x3, x3, :lo12:ep_tc_p1
    call buf_append_cstr
    mov x23, x8

    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_title
    mov x0, x22
    mov x1, x23
    mov w2, #4096
    mov x3, x8
    ldr x4, [x28, #88]
    call json_escape_append

    mov x0, x22
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_att_p2
    add x3, x3, :lo12:ep_att_p2
    call buf_append_cstr
    mov x23, x8

    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_url
    mov x0, x22
    mov x1, x23
    mov w2, #4096
    mov x3, x8
    ldr x4, [x28, #88]
    call json_escape_append

    mov x0, x22
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_tc_p3
    add x3, x3, :lo12:ep_tc_p3
    call buf_append_cstr

    mov x0, x19
    adrp x1, ev_tgt_created
    add x1, x1, :lo12:ev_tgt_created
    mov x2, x22
    mov x3, x8
    mov w4, #0
    mov w5, #0
    call cdp_send_event_raw
    b cdp_dispatch_json.h_empty_ok

// --- Target.getTargets ---
cdp_dispatch_json.h_get_targets:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_targets_open
    add x3, x3, :lo12:r_targets_open
    call buf_append_cstr
    mov x24, x8

    mov w22, #0    // slot idx
    mov w23, #0    // emitted count
cdp_dispatch_json.gt_loop:
    cmp w22, #8    // cmp r13d, MAX_TABS
    b.hs cdp_dispatch_json.gt_close
    adrp x8, g_cdp_targets
    add x8, x8, :lo12:g_cdp_targets
    mov x3, x22
    lsl x3, x3, #8
    add x8, x8, x3
    // cmp dword [rax + CTGT_USED], 0
    ldr w14, [x8]
    cbz w14, cdp_dispatch_json.gt_next
    str x8, [x28, #32]    // slot_ptr

    cbz w23, cdp_dispatch_json.gt_no_c
    ldr x0, [x28, #72]
    mov w14, #44
    strb w14, [x0, x24]
    add x24, x24, #1
cdp_dispatch_json.gt_no_c:
    add w23, w23, #1

    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_tgt_item_p1
    add x3, x3, :lo12:r_tgt_item_p1
    call buf_append_cstr
    ldr x3, [x28, #32]
    add x3, x3, #8    // lea rcx, [rcx + CTGT_TID]
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_tgt_item_p2
    add x3, x3, :lo12:r_tgt_item_p2
    call buf_append_cstr
    mov x24, x8

    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_title
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x8
    ldr x4, [x28, #88]
    call json_escape_append

    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_targets_mid
    add x3, x3, :lo12:r_targets_mid
    call buf_append_cstr
    mov x24, x8

    ldr x8, [x28, #32]
    // cmp byte [rax + CTGT_URL], 0
    ldrb w14, [x8, #56]
    cbz w14, cdp_dispatch_json.gt_cur_u
    add x0, x8, #56    // lea rdi, [rax + CTGT_URL]
    str x0, [x28, #-8]!
    sub x28, x28, #8
    call str_len
    add x28, x28, #8
    ldr x3, [x28], #8
    mov x4, x8
    b cdp_dispatch_json.gt_esc_u
cdp_dispatch_json.gt_cur_u:
    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_url
    mov x3, x8
    ldr x4, [x28, #88]
cdp_dispatch_json.gt_esc_u:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    call json_escape_append

    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_tgt_item_p3
    add x3, x3, :lo12:r_tgt_item_p3
    call buf_append_cstr
    mov x24, x8

cdp_dispatch_json.gt_next:
    add w22, w22, #1
    b cdp_dispatch_json.gt_loop

cdp_dispatch_json.gt_close:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_targets_close
    add x3, x3, :lo12:r_targets_close
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Target.getTargetInfo ---
cdp_dispatch_json.h_get_tgt_info:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_tgt_info_pre
    add x3, x3, :lo12:r_tgt_info_pre
    call buf_append_cstr
    mov x24, x8

    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_title
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x8
    ldr x4, [x28, #88]
    call json_escape_append

    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_targets_mid
    add x3, x3, :lo12:r_targets_mid
    call buf_append_cstr
    mov x24, x8

    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_url
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x8
    ldr x4, [x28, #88]
    call json_escape_append

    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_tgt_info_suf
    add x3, x3, :lo12:r_tgt_info_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Target.attachToTarget ---
cdp_dispatch_json.h_attach_tgt:
    adrp x22, s_s1
    add x22, x22, :lo12:s_s1
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_targetId
    add x2, x2, :lo12:k_targetId
    mov w3, #8
    add x4, x28, #256
    mov w5, #32
    call cdp_param_str
    cmp x8, #0
    b.le cdp_dispatch_json.att_emit
    mov x23, x8
    mov w3, #0
cdp_dispatch_json.att_find:
    cmp w3, #8    // cmp ecx, MAX_TABS
    b.hs cdp_dispatch_json.att_emit
    adrp x8, g_cdp_targets
    add x8, x8, :lo12:g_cdp_targets
    mov x2, x3
    lsl x2, x2, #8
    add x8, x8, x2
    // cmp dword [rax + CTGT_USED], 0
    ldr w14, [x8]
    cbz w14, cdp_dispatch_json.att_fnxt
    stp x8, x3, [x28, #-16]!
    add x0, x8, #8    // lea rdi, [rax + CTGT_TID]
    call str_len
    mov x1, x8
    ldr x8, [x28]
    add x0, x8, #8    // lea rdi, [rax + CTGT_TID]
    add x2, x28, #272
    mov x3, x23
    call str_eq
    ldp x2, x3, [x28], #16
    cbz x8, cdp_dispatch_json.att_fnxt
    adrp x16, g_cdp_act_tgt
    str w3, [x16, :lo12:g_cdp_act_tgt]
    add x22, x2, #32    // lea r13, [rdx + CTGT_SID]
    b cdp_dispatch_json.att_emit
cdp_dispatch_json.att_fnxt:
    add w3, w3, #1
    b cdp_dispatch_json.att_find
cdp_dispatch_json.att_emit:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_attach_pre
    add x3, x3, :lo12:r_attach_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x22
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_attach_suf
    add x3, x3, :lo12:r_attach_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Target.createTarget ---
cdp_dispatch_json.h_create_tgt:
// Find free slot in g_cdp_targets[0..MAX_TABS-1]
    mov w3, #0
cdp_dispatch_json.ct_find:
    cmp w3, #8    // cmp ecx, MAX_TABS
    b.hs cdp_dispatch_json.ct_reuse
    adrp x8, g_cdp_targets
    add x8, x8, :lo12:g_cdp_targets
    mov x2, x3
    lsl x2, x2, #8
    add x8, x8, x2
    // cmp dword [rax + CTGT_USED], 0
    ldr w14, [x8]
    cbz w14, cdp_dispatch_json.ct_got
    add w3, w3, #1
    b cdp_dispatch_json.ct_find
cdp_dispatch_json.ct_reuse:
    mov w3, #7    // mov ecx, MAX_TABS - 1
    adrp x8, g_cdp_targets+1792    // lea rax, [rel g_cdp_targets + (MAX_TABS - 1) * CTGT_SIZE]
    add x8, x8, :lo12:g_cdp_targets+1792
cdp_dispatch_json.ct_got:
    mov x22, x8    // slot_ptr
    adrp x16, g_cdp_act_tgt
    str w3, [x16, :lo12:g_cdp_act_tgt]
    mov w14, #1    // mov dword [r13 + CTGT_USED], 1
    str w14, [x22]
    adrp x16, g_cdp_next_tgt
    ldr w2, [x16, :lo12:g_cdp_next_tgt]
    adrp x16, g_cdp_next_tgt
    ldr w14, [x16, :lo12:g_cdp_next_tgt]
    add w14, w14, #1
    str w14, [x16, :lo12:g_cdp_next_tgt]
    str w2, [x22, #4]    // mov [r13 + CTGT_ID_NUM], edx
    str x2, [x28, #32]    // id_num

// Format tid = "page-<N>", sid = "S<N>"
    add x0, x22, #8    // lea rdi, [r13 + CTGT_TID]
    adrp x1, s_page_pre
    add x1, x1, :lo12:s_page_pre
    mov w2, #5
    call mem_copy
    ldr x0, [x28, #32]
    add x1, x22, #13    // lea rsi, [r13 + CTGT_TID + 5]
    call u64_to_dec
    add x16, x22, x8    // mov byte [r13 + CTGT_TID + 5 + rax], 0
    strb wzr, [x16, #13]

    mov w14, #83    // mov byte [r13 + CTGT_SID], 'S'
    strb w14, [x22, #32]
    ldr x0, [x28, #32]
    add x1, x22, #33    // lea rsi, [r13 + CTGT_SID + 1]
    call u64_to_dec
    add x16, x22, x8    // mov byte [r13 + CTGT_SID + 1 + rax], 0
    strb wzr, [x16, #33]

// Parse optional url (default "about:blank")
    add x0, x22, #56    // lea rdi, [r13 + CTGT_URL]
    adrp x1, s_about_blank
    add x1, x1, :lo12:s_about_blank
    mov w2, #12
    call mem_copy

    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.ct_emit_evt
    ldr x0, [x28, #8]
    add x0, x0, x8
    ldr x1, [x28, #16]
    sub x1, x1, x8
    add x2, x22, #56    // lea rdx, [r13 + CTGT_URL]
    mov w3, #199
    call json_parse_string
    cmp x8, #0
    b.le cdp_dispatch_json.ct_emit_evt
    mov x23, x8    // url_len
// Navigate if url != "about:blank"
    add x0, x22, #56    // lea rdi, [r13 + CTGT_URL]
    mov x1, x23
    adrp x2, s_about_blank
    add x2, x2, :lo12:s_about_blank
    mov w3, #11
    call str_eq
    cbnz x8, cdp_dispatch_json.ct_emit_evt
    mov x0, x21
    add x1, x22, #56    // lea rsi, [r13 + CTGT_URL]
    mov x2, x23
    call browser_navigate

cdp_dispatch_json.ct_emit_evt:
// Emit Target.attachedToTarget BEFORE replying (Playwright registers crPage from event!)
    // cmp dword [rbx + CDP_EVENTS_ENABLED], 0
    ldr w14, [x19, #44]
    cbz w14, cdp_dispatch_json.ct_reply
    ldr x23, [x19, #16]    // mov r14, [rbx + CDP_IO_BUF]
    add x23, x23, #1572864    // add r14, CDP_TMP_OFF
    mov x0, x23
    mov w1, #0
    mov w2, #4096
    adrp x3, ep_att_s0
    add x3, x3, :lo12:ep_att_s0
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #4096
    add x3, x22, #32    // lea rcx, [r13 + CTGT_SID]
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_att_s1
    add x3, x3, :lo12:ep_att_s1
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #4096
    add x3, x22, #8    // lea rcx, [r13 + CTGT_TID]
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_att_s2
    add x3, x3, :lo12:ep_att_s2
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_att_p2
    add x3, x3, :lo12:ep_att_p2
    call buf_append_cstr
    str x8, [x28, #40]
    add x0, x22, #56    // lea rdi, [r13 + CTGT_URL]
    call str_len
    mov x4, x8
    mov x0, x23
    ldr x1, [x28, #40]
    mov w2, #4096
    add x3, x22, #56    // lea rcx, [r13 + CTGT_URL]
    call json_escape_append
    mov x0, x23
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_att_p3
    add x3, x3, :lo12:ep_att_p3
    call buf_append_cstr

    mov x0, x19
    adrp x1, ev_attached
    add x1, x1, :lo12:ev_attached
    mov x2, x23
    mov x3, x8
    mov w4, #0
    mov w5, #0
    call cdp_send_event_raw

cdp_dispatch_json.ct_reply:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_createtgt_pre
    add x3, x3, :lo12:r_createtgt_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    add x3, x22, #8    // lea rcx, [r13 + CTGT_TID]
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_createtgt_suf
    add x3, x3, :lo12:r_createtgt_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Target.closeTarget ---
cdp_dispatch_json.h_close_tgt:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_targetId
    add x2, x2, :lo12:k_targetId
    mov w3, #8
    add x4, x28, #256
    mov w5, #32
    call cdp_param_str
    cmp x8, #0
    b.le cdp_dispatch_json.clt_reply
    mov x23, x8    // tid_len

    mov w3, #0
cdp_dispatch_json.clt_find:
    cmp w3, #8    // cmp ecx, MAX_TABS
    b.hs cdp_dispatch_json.clt_reply
    adrp x8, g_cdp_targets
    add x8, x8, :lo12:g_cdp_targets
    mov x2, x3
    lsl x2, x2, #8
    add x8, x8, x2
    // cmp dword [rax + CTGT_USED], 0
    ldr w14, [x8]
    cbz w14, cdp_dispatch_json.clt_fnxt
    stp x8, x3, [x28, #-16]!
    add x0, x8, #8    // lea rdi, [rax + CTGT_TID]
    call str_len
    mov x1, x8
    ldr x8, [x28]
    add x0, x8, #8    // lea rdi, [rax + CTGT_TID]
    add x2, x28, #272
    mov x3, x23
    call str_eq
    ldp x22, x3, [x28], #16
    cbnz x8, cdp_dispatch_json.clt_found
cdp_dispatch_json.clt_fnxt:
    add w3, w3, #1
    b cdp_dispatch_json.clt_find

cdp_dispatch_json.clt_found:
    str wzr, [x22]    // mov dword [r13 + CTGT_USED], 0
// Switch active target to slot 0 if needed
    adrp x16, g_cdp_act_tgt
    str wzr, [x16, :lo12:g_cdp_act_tgt]
    // cmp dword [rbx + CDP_EVENTS_ENABLED], 0
    ldr w14, [x19, #44]
    cbz w14, cdp_dispatch_json.clt_reply

// Emit Target.detachedFromTarget
    ldr x23, [x19, #16]    // mov r14, [rbx + CDP_IO_BUF]
    add x23, x23, #1572864    // add r14, CDP_TMP_OFF
    mov x0, x23
    mov w1, #0
    mov w2, #512
    adrp x3, ep_det_p1
    add x3, x3, :lo12:ep_det_p1
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #512
    add x3, x22, #32    // lea rcx, [r13 + CTGT_SID]
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #512
    adrp x3, ep_det_p2
    add x3, x3, :lo12:ep_det_p2
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #512
    add x3, x22, #8    // lea rcx, [r13 + CTGT_TID]
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #512
    adrp x3, ep_det_p3
    add x3, x3, :lo12:ep_det_p3
    call buf_append_cstr
    mov x0, x19
    adrp x1, ev_detached
    add x1, x1, :lo12:ev_detached
    mov x2, x23
    mov x3, x8
    mov w4, #0
    mov w5, #0
    call cdp_send_event_raw

// Emit Target.targetDestroyed
    mov x0, x23
    mov w1, #0
    mov w2, #512
    adrp x3, ep_td_p1
    add x3, x3, :lo12:ep_td_p1
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #512
    add x3, x22, #8    // lea rcx, [r13 + CTGT_TID]
    call buf_append_cstr
    mov x0, x23
    mov x1, x8
    mov w2, #512
    adrp x3, ep_td_p2
    add x3, x3, :lo12:ep_td_p2
    call buf_append_cstr
    mov x0, x19
    adrp x1, ev_tgt_destr
    add x1, x1, :lo12:ev_tgt_destr
    mov x2, x23
    mov x3, x8
    mov w4, #0
    mov w5, #0
    call cdp_send_event_raw

cdp_dispatch_json.clt_reply:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_success_true
    add x3, x3, :lo12:r_success_true
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Page.getFrameTree ---
cdp_dispatch_json.h_page_ftree:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_ftree_pre
    add x3, x3, :lo12:r_ftree_pre
    call buf_append_cstr
    mov x24, x8

    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_url
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x8
    ldr x4, [x28, #88]
    call json_escape_append

    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_ftree_suf
    add x3, x3, :lo12:r_ftree_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Page.setLifecycleEventsEnabled ---
cdp_dispatch_json.h_page_lce:
    mov w14, #1    // mov dword [rbx + CDP_EVENTS_ENABLED], 1
    str w14, [x19, #44]
    b cdp_dispatch_json.h_empty_ok

// --- Page.addScriptToEvaluateOnNewDocument ---
cdp_dispatch_json.h_page_addscr:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_addscr_res
    add x3, x3, :lo12:r_addscr_res
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Page.createIsolatedWorld ---
cdp_dispatch_json.h_page_isow:
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF  ; worldName buf
    strb wzr, [x22]
    mov w23, #0    // worldName len = 0

    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_world_name
    add x2, x2, :lo12:k_world_name
    mov w3, #9
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.isow_emit
    ldr x0, [x28, #8]
    add x0, x0, x8
    ldr x1, [x28, #16]
    sub x1, x1, x8
    mov x2, x22
    mov w3, #256
    call json_parse_string
    cmp x8, #0
    b.mi cdp_dispatch_json.isow_emit
    mov x23, x8

cdp_dispatch_json.isow_emit:
    ldr w14, [x19, #32]    // inc dword [rbx + CDP_NEXT_CTX_ID]
    add w14, w14, #1
    str w14, [x19, #32]
    ldr w8, [x19, #32]    // mov eax, [rbx + CDP_NEXT_CTX_ID]
    str x8, [x28, #88]

    mov x0, x19
    mov x1, x8    // ctx_id
    mov x2, x22    // worldName
    mov x3, x23    // worldName len
    mov w4, #0    // isDefault = false
    add x5, x28, #96    // sid_buf
    call cdp_emit_exec_ctx

    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_isow_pre
    add x3, x3, :lo12:r_isow_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr x3, [x28, #88]
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_isow_suf
    add x3, x3, :lo12:r_isow_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Page.getLayoutMetrics ---
cdp_dispatch_json.h_page_metrics:
    ldr w22, [x21, #272]    // mov r13d, [r12 + BS_FB + FB_WIDTH]
    cmp w22, #0
    b.gt cdp_dispatch_json.met_w_ok
    mov w22, #800
cdp_dispatch_json.met_w_ok:
    ldr w23, [x21, #276]    // mov r14d, [r12 + BS_FB + FB_HEIGHT]
    cmp w23, #0
    b.gt cdp_dispatch_json.met_h_ok
    mov w23, #600
cdp_dispatch_json.met_h_ok:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov w3, w22
    mov w4, w23
    call cdp_emit_metrics
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Runtime.enable ---
cdp_dispatch_json.h_rt_enable:
    mov w14, #1    // mov dword [rbx + CDP_EVENTS_ENABLED], 1
    str w14, [x19, #44]
    ldr w14, [x19, #32]    // inc dword [rbx + CDP_NEXT_CTX_ID]
    add w14, w14, #1
    str w14, [x19, #32]
    ldr w1, [x19, #32]    // mov esi, [rbx + CDP_NEXT_CTX_ID]
    mov x0, x19
    mov w2, #0    // worldName = ""
    mov w3, #0
    mov w4, #1    // isDefault = true
    add x5, x28, #96    // sid_buf
    call cdp_emit_exec_ctx
    b cdp_dispatch_json.h_empty_ok

// --- Page.navigate ---
cdp_dispatch_json.h_page_nav:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.nav_after
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF  ; url buffer
    ldr x0, [x28, #8]
    add x0, x0, x8
    ldr x1, [x28, #16]
    sub x1, x1, x8
    mov x2, x22
    mov w3, #1024    // mov ecx, URL_MAX_LEN
    call json_parse_string
    cmp x8, #0
    b.le cdp_dispatch_json.nav_after
    mov x0, x21    // state_ptr
    mov x1, x22    // url_ptr
    mov x2, x8    // url_len
    call browser_navigate

cdp_dispatch_json.nav_after:
    ldr w14, [x19, #36]    // inc dword [rbx + CDP_NEXT_LOADER]
    add w14, w14, #1
    str w14, [x19, #36]
    ldr w8, [x19, #36]    // mov eax, [rbx + CDP_NEXT_LOADER]
    str x8, [x28, #64]    // loader_num

// Only emit CDP navigation lifecycle events if events are active (Playwright / session)
    // cmp dword [rbx + CDP_EVENTS_ENABLED], 0
    ldr w14, [x19, #44]
    cbz w14, cdp_dispatch_json.nav_reply

// 1. Page.frameStartedLoading
    mov x0, x19
    adrp x1, ev_f_start
    add x1, x1, :lo12:ev_f_start
    adrp x2, ep_f_frame1
    add x2, x2, :lo12:ep_f_frame1
    mov w3, #15
    add x4, x28, #96
    ldr x5, [x28, #80]
    call cdp_send_event_raw

// 2. Page.frameNavigated
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    mov x0, x22
    mov w1, #0
    mov w2, #4096
    adrp x3, ep_fnav_p1
    add x3, x3, :lo12:ep_fnav_p1
    call buf_append_cstr
    mov x0, x22
    mov x1, x8
    mov w2, #4096
    ldr x3, [x28, #64]
    call buf_append_u64
    mov x0, x22
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_fnav_p2
    add x3, x3, :lo12:ep_fnav_p2
    call buf_append_cstr
    mov x23, x8

    mov x0, x21
    add x1, x28, #88
    call cdp_get_cur_url
    mov x0, x22
    mov x1, x23
    mov w2, #4096
    mov x3, x8
    ldr x4, [x28, #88]
    call json_escape_append

    mov x0, x22
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_fnav_p3
    add x3, x3, :lo12:ep_fnav_p3
    call buf_append_cstr

    mov x0, x19
    adrp x1, ev_f_nav
    add x1, x1, :lo12:ev_f_nav
    mov x2, x22
    mov x3, x8
    add x4, x28, #96
    ldr x5, [x28, #80]
    call cdp_send_event_raw

// 3. Runtime.executionContextCreated (new default world for navigated document)
    ldr w14, [x19, #32]    // inc dword [rbx + CDP_NEXT_CTX_ID]
    add w14, w14, #1
    str w14, [x19, #32]
    ldr w1, [x19, #32]    // mov esi, [rbx + CDP_NEXT_CTX_ID]
    mov x0, x19
    mov w2, #0
    mov w3, #0
    mov w4, #1
    add x5, x28, #96
    call cdp_emit_exec_ctx

// 4. Page.domContentEventFired
    mov x0, x19
    adrp x1, ev_dcl
    add x1, x1, :lo12:ev_dcl
    adrp x2, ep_ts_dcl
    add x2, x2, :lo12:ep_ts_dcl
    mov w3, #17
    add x4, x28, #96
    ldr x5, [x28, #80]
    call cdp_send_event_raw

// 5. Page.loadEventFired
    mov x0, x19
    adrp x1, ev_load
    add x1, x1, :lo12:ev_load
    adrp x2, ep_ts_load
    add x2, x2, :lo12:ep_ts_load
    mov w3, #17
    add x4, x28, #96
    ldr x5, [x28, #80]
    call cdp_send_event_raw

// 6. Page.lifecycleEvent (DOMContentLoaded)
    mov x0, x22
    mov w1, #0
    mov w2, #4096
    adrp x3, ep_lc_dcl_p1
    add x3, x3, :lo12:ep_lc_dcl_p1
    call buf_append_cstr
    mov x0, x22
    mov x1, x8
    mov w2, #4096
    ldr x3, [x28, #64]
    call buf_append_u64
    mov x0, x22
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_lc_dcl_p2
    add x3, x3, :lo12:ep_lc_dcl_p2
    call buf_append_cstr
    mov x0, x19
    adrp x1, ev_lifecycle
    add x1, x1, :lo12:ev_lifecycle
    mov x2, x22
    mov x3, x8
    add x4, x28, #96
    ldr x5, [x28, #80]
    call cdp_send_event_raw

// 7. Page.lifecycleEvent (load)
    mov x0, x22
    mov w1, #0
    mov w2, #4096
    adrp x3, ep_lc_dcl_p1
    add x3, x3, :lo12:ep_lc_dcl_p1
    call buf_append_cstr
    mov x0, x22
    mov x1, x8
    mov w2, #4096
    ldr x3, [x28, #64]
    call buf_append_u64
    mov x0, x22
    mov x1, x8
    mov w2, #4096
    adrp x3, ep_lc_load_p2
    add x3, x3, :lo12:ep_lc_load_p2
    call buf_append_cstr
    mov x0, x19
    adrp x1, ev_lifecycle
    add x1, x1, :lo12:ev_lifecycle
    mov x2, x22
    mov x3, x8
    add x4, x28, #96
    ldr x5, [x28, #80]
    call cdp_send_event_raw

// 8. Page.frameStoppedLoading
    mov x0, x19
    adrp x1, ev_f_stop
    add x1, x1, :lo12:ev_f_stop
    adrp x2, ep_f_frame1
    add x2, x2, :lo12:ep_f_frame1
    mov w3, #15
    add x4, x28, #96
    ldr x5, [x28, #80]
    call cdp_send_event_raw

cdp_dispatch_json.nav_reply:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_nav_pre
    add x3, x3, :lo12:r_nav_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr x3, [x28, #64]
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_nav_suf
    add x3, x3, :lo12:r_nav_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 6: Page.captureScreenshot ---
cdp_dispatch_json.h_page_shot:
// Repaint without chrome (draw_chrome = 0)
    mov x0, x21
    mov w1, #0
    call layout_paint

    str xzr, [x28, #32]    // png_ptr
    str xzr, [x28, #40]    // png_len
    str xzr, [x28, #48]    // png_alloc

    ldr x0, [x21, #256]    // mov rdi, [r12 + BS_FB + FB_PIXELS]
    cbz x0, cdp_dispatch_json.shot_fail
    ldr w1, [x21, #272]    // mov esi, [r12 + BS_FB + FB_WIDTH]
    ldr w2, [x21, #276]    // mov edx, [r12 + BS_FB + FB_HEIGHT]
    ldr w3, [x21, #280]    // mov ecx, [r12 + BS_FB + FB_STRIDE]
    cbz w1, cdp_dispatch_json.shot_fail
    cbz w2, cdp_dispatch_json.shot_fail
    add x4, x28, #32    // &png_ptr
    add x5, x28, #40    // &png_len
    add x8, x28, #48    // &png_alloc
    sub x28, x28, #16    // 7th arg at [rsp] -> [rsp+8] in callee; keeps 16B align
    str x8, [x28]
    call png_encode
    add x28, x28, #16

    cbnz x8, cdp_dispatch_json.shot_fail_png
    ldr x22, [x28, #32]    // png_ptr
    ldr x23, [x28, #40]    // png_len
    cbz x22, cdp_dispatch_json.shot_fail_png
    cbz x23, cdp_dispatch_json.shot_fail_png

// Allocate Base64 + JSON response buffer: (png_len * 4 / 3) + 256
    mov x8, x23
    add x8, x8, #2
    mov w2, #0
    mov w3, #3
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    lsl x8, x8, #2
    add x8, x8, #256
    str x8, [x28, #64]    // b64_cap
    mov x0, x8
    call mem_alloc_pages
    cbz x8, cdp_dispatch_json.shot_fail_png
    str x8, [x28, #56]    // b64_buf

// Build '{"id":ID(,"sessionId":"<sid>"),"result":{"data":"' + base64 + '"}}'
    ldr x0, [x28, #56]
    ldr x1, [x28, #64]
    ldr x2, [x28]
    add x3, x28, #96
    ldr x4, [x28, #80]
    call cdp_begin_reply
    ldr x0, [x28, #56]
    mov x1, x8
    ldr x2, [x28, #64]
    adrp x3, r_shot_pre
    add x3, x3, :lo12:r_shot_pre
    call buf_append_cstr
    mov x24, x8    // current pos in b64_buf

    mov x0, x22    // png_ptr
    mov x1, x23    // png_len
    ldr x2, [x28, #56]
    add x2, x2, x24    // dst
    ldr x3, [x28, #64]
    sub x3, x3, x24
    sub x3, x3, #16    // leave room for suffix
    call base64_encode
    add x24, x24, x8

    ldr x0, [x28, #56]
    mov x1, x24
    ldr x2, [x28, #64]
    adrp x3, r_shot_suf
    add x3, x3, :lo12:r_shot_suf
    call buf_append_cstr
    mov x24, x8

// Send via WebSocket (uses 64-bit extended length when >= 65536)
    ldr w0, [x19, #4]    // mov edi, [rbx + CDP_CLIENT_FD]
    ldr x1, [x28, #56]
    mov x2, x24
    call ws_send_text
    cmp x8, #0
    b.pl cdp_dispatch_json.shot_free
    mov x0, x19
    call cdp_drop_client
cdp_dispatch_json.shot_free:

// Free Base64 buffer and PNG buffer
    ldr x0, [x28, #56]
    ldr x1, [x28, #64]
    call mem_free_pages
    ldr x0, [x28, #32]
    ldr x1, [x28, #48]
    call mem_free_pages
    b cdp_dispatch_json.done

cdp_dispatch_json.shot_fail_png:
    ldr x0, [x28, #32]
    cbz x0, cdp_dispatch_json.shot_fail
    ldr x1, [x28, #48]
    call mem_free_pages
cdp_dispatch_json.shot_fail:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_shot_err
    add x3, x3, :lo12:r_shot_err
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 7: DOM.getDocument ---
cdp_dispatch_json.h_dom_doc:
// Count direct children of root node 0
    mov w22, #0    // child_count = 0
    ldr x8, [x21, #24]    // mov rax, [r12 + BS_DOC + DOC_NODES_PTR]
    cbz x8, cdp_dispatch_json.doc_emit
    ldr w3, [x21, #32]    // mov ecx, [r12 + BS_DOC + DOC_NODE_COUNT]
    cbz w3, cdp_dispatch_json.doc_emit
    ldr w2, [x8, #12]    // mov edx, [rax + NODE_FIRST_CHILD]
cdp_dispatch_json.doc_cnt_loop:
    cmp w2, #0
    b.mi cdp_dispatch_json.doc_emit
    cmp w2, w3
    b.hs cdp_dispatch_json.doc_emit
    cmp w22, w3
    b.hs cdp_dispatch_json.doc_emit
    add w22, w22, #1
    mov x4, x2
    lsl x4, x4, #7    // * NODE_SIZE (128)
    add x16, x8, x4    // mov edx, [rax + r8 + NODE_NEXT_SIBLING]
    ldr w2, [x16, #20]
    b cdp_dispatch_json.doc_cnt_loop

cdp_dispatch_json.doc_emit:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_doc_pre
    add x3, x3, :lo12:r_doc_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov w3, w22
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_doc_suf
    add x3, x3, :lo12:r_doc_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 8: DOM.querySelector ---
cdp_dispatch_json.h_dom_qs:
    mov w22, #0    // default nodeId = 0
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_selector
    add x2, x2, :lo12:k_selector
    mov w3, #8
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.qs_emit
    ldr x23, [x19, #16]    // mov r14, [rbx + CDP_IO_BUF]
    add x23, x23, #1572864    // add r14, CDP_TMP_OFF
    ldr x0, [x28, #8]
    add x0, x0, x8
    ldr x1, [x28, #16]
    sub x1, x1, x8
    mov x2, x23
    mov w3, #4096
    call json_parse_string
    cmp x8, #0
    b.le cdp_dispatch_json.qs_emit

    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov x1, x23
    mov x2, x8
    call dom_query_selector
    cmp x8, #0
    b.mi cdp_dispatch_json.qs_emit
    add w22, w8, #1    // nodeId = idx + 1

cdp_dispatch_json.qs_emit:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_qs_pre
    add x3, x3, :lo12:r_qs_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov w3, w22
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_qs_suf
    add x3, x3, :lo12:r_qs_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 9: DOM.querySelectorAll ---
cdp_dispatch_json.h_dom_qsa:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_qsa_pre
    add x3, x3, :lo12:r_qsa_pre
    call buf_append_cstr
    mov x24, x8

    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_selector
    add x2, x2, :lo12:k_selector
    mov w3, #8
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.qsa_close

    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF  ; selector buf (4 KB)
    ldr x0, [x28, #8]
    add x0, x0, x8
    ldr x1, [x28, #16]
    sub x1, x1, x8
    mov x2, x22
    mov w3, #4096
    call json_parse_string
    cmp x8, #0
    b.le cdp_dispatch_json.qsa_close

    add x23, x22, #4096    // out_dword_arr (up to 1024 dwords)
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov x1, x22
    mov x2, x8
    mov x3, x23
    mov w4, #1024
    call dom_query_selector_all
    cmp x8, #0
    b.le cdp_dispatch_json.qsa_close
    cmp x8, #1024
    b.ls cdp_dispatch_json.qsa_cnt_ok
    mov w8, #1024
cdp_dispatch_json.qsa_cnt_ok:
    mov x22, x8    // count
    mov w4, #0    // i = 0
cdp_dispatch_json.qsa_loop:
    cmp x4, x22
    b.hs cdp_dispatch_json.qsa_close
    cbz x4, cdp_dispatch_json.qsa_no_comma
    ldr x0, [x28, #72]
    cmp x24, #524288    // cmp r15, CDP_TX_CAP
    b.hs cdp_dispatch_json.qsa_close
    mov w14, #44
    strb w14, [x0, x24]
    add x24, x24, #1
cdp_dispatch_json.qsa_no_comma:
    str x4, [x28, #-8]!
    ldr w3, [x23, x4, lsl #2]
    add w3, w3, #1    // nodeId = idx + 1
    ldr x0, [x28, #80]    // [rsp+72] + 8
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    call buf_append_u64
    mov x24, x8
    ldr x4, [x28], #8
    add x4, x4, #1
    b cdp_dispatch_json.qsa_loop

cdp_dispatch_json.qsa_close:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_qsa_suf
    add x3, x3, :lo12:r_qsa_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 10: DOM.getOuterHTML ---
cdp_dispatch_json.h_dom_outer:
    mov x14, #1    // default nodeId = 1 -> node_idx = 0
    str x14, [x28, #32]
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_nodeId
    add x2, x2, :lo12:k_nodeId
    mov w3, #6
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.outer_call
    ldr x0, [x28, #8]
    add x0, x0, x8
    ldr x1, [x28, #16]
    sub x1, x1, x8
    add x2, x28, #32
    call dec_to_i64

cdp_dispatch_json.outer_call:
    ldr x1, [x28, #32]
    sub x1, x1, #1    // node_idx = nodeId - 1
    cmp x1, #0
    b.pl cdp_dispatch_json.outer_idx_ok
    mov w1, #0
cdp_dispatch_json.outer_idx_ok:
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov x2, x22
    movn w3, #0xfffa, lsl #16    // mov ecx, CDP_TMP_CAP - 1
    call dom_get_outer_html
    cmp x8, #0
    b.pl cdp_dispatch_json.outer_len_ok
    mov w8, #0
cdp_dispatch_json.outer_len_ok:
    movz x13, #0xffff    // cmp rax, CDP_TMP_CAP - 1
    movk x13, #0x5, lsl #16
    cmp x8, x13
    b.ls cdp_dispatch_json.outer_emit
    movn w8, #0xfffa, lsl #16    // mov eax, CDP_TMP_CAP - 1
cdp_dispatch_json.outer_emit:
    mov x23, x8    // html_len
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_outer_pre
    add x3, x3, :lo12:r_outer_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x22
    mov x4, x23
    call json_escape_append
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_outer_suf
    add x3, x3, :lo12:r_outer_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 22b: CSS.setStyleTexts ---
cdp_dispatch_json.h_css_set_txt:
    mov x14, #-1    // optional nodeId
    str x14, [x28, #32]
// Check top-level "nodeId" in params
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_nodeId
    add x2, x2, :lo12:k_nodeId
    mov w3, #6
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.cst_find_edit
    ldr x0, [x28, #8]
    add x0, x0, x8
    ldr x1, [x28, #16]
    sub x1, x1, x8
    add x2, x28, #32
    call dec_to_i64

cdp_dispatch_json.cst_find_edit:
// Look for "edits":[{...}] first, else fall back to top-level params
    ldr x22, [x28, #8]    // search_obj = params
    ldr x23, [x28, #16]    // search_len = params_len
    mov x0, x22
    mov x1, x23
    adrp x2, k_edits
    add x2, x2, :lo12:k_edits
    mov w3, #5
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.cst_get_text
    add x22, x22, x8
    sub x23, x23, x8
    cbz x23, cdp_dispatch_json.cst_fb_params
    ldrb w14, [x22]
    cmp w14, #91
    b.ne cdp_dispatch_json.cst_fb_params
    add x22, x22, #1
    sub x23, x23, #1
// Skip whitespace until '{'
cdp_dispatch_json.cst_ws:
    cbz x23, cdp_dispatch_json.cst_fb_params
    ldrb w8, [x22]
    and w14, w8, #0xff
    cmp w14, #123
    b.eq cdp_dispatch_json.cst_in_edit
    and w14, w8, #0xff
    cmp w14, #32
    b.hi cdp_dispatch_json.cst_fb_params
    add x22, x22, #1
    sub x23, x23, #1
    b cdp_dispatch_json.cst_ws
cdp_dispatch_json.cst_in_edit:
// Also check "nodeId" inside edits[0] if not set at top level
    ldr x14, [x28, #32]
    cmp x14, #0
    b.gt cdp_dispatch_json.cst_get_text
    mov x0, x22
    mov x1, x23
    adrp x2, k_nodeId
    add x2, x2, :lo12:k_nodeId
    mov w3, #6
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.cst_get_text
    add x0, x22, x8
    mov x1, x23
    sub x1, x1, x8
    add x2, x28, #32
    call dec_to_i64
    b cdp_dispatch_json.cst_get_text
cdp_dispatch_json.cst_fb_params:
    ldr x22, [x28, #8]
    ldr x23, [x28, #16]

cdp_dispatch_json.cst_get_text:
    mov x0, x22
    mov x1, x23
    adrp x2, k_text
    add x2, x2, :lo12:k_text
    mov w3, #4
    call json_find_key_in_obj
    cmp x8, #0
    b.pl cdp_dispatch_json.cst_parse_txt
// Fallback to top-level params if we searched edits[0] and missed
    ldr x15, [x28, #8]
    cmp x22, x15
    b.eq cdp_dispatch_json.cst_reply
    ldr x22, [x28, #8]
    ldr x23, [x28, #16]
    mov x0, x22
    mov x1, x23
    adrp x2, k_text
    add x2, x2, :lo12:k_text
    mov w3, #4
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.cst_reply

cdp_dispatch_json.cst_parse_txt:
    add x0, x22, x8
    mov x1, x23
    sub x1, x1, x8
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    mov x2, x22
    mov w3, #4096
    call json_parse_string
    cmp x8, #0
    b.le cdp_dispatch_json.cst_reply
    mov x23, x8    // text_len

// Resolve target node into BS_SELECTED_NODE
    ldr x8, [x28, #32]
    cmp x8, #1
    b.lt cdp_dispatch_json.cst_def_node
    sub x8, x8, #1    // node_idx = nodeId - 1
    ldr w15, [x21, #32]    // cmp eax, [r12 + BS_DOC + DOC_NODE_COUNT]
    cmp w8, w15
    b.hs cdp_dispatch_json.cst_def_node
    str w8, [x21, #4056]    // mov [r12 + BS_SELECTED_NODE], eax
    b cdp_dispatch_json.cst_apply
cdp_dispatch_json.cst_def_node:
    ldr w14, [x21, #4056]    // cmp dword [r12 + BS_SELECTED_NODE], 0
    cmp w14, #0
    b.ge cdp_dispatch_json.cst_apply
    ldr w8, [x21, #68]    // mov eax, [r12 + BS_DOC + DOC_BODY_NODE]
    cmp w8, #0
    b.pl cdp_dispatch_json.cst_set_sel
    mov w8, #0
cdp_dispatch_json.cst_set_sel:
    str w8, [x21, #4056]    // mov [r12 + BS_SELECTED_NODE], eax

cdp_dispatch_json.cst_apply:
    mov x0, x21
    mov x1, x22
    mov w2, w23
    call devtools_apply_style_edit
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov x0, x21
    call layout_build
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0

cdp_dispatch_json.cst_reply:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_css_styles
    add x3, x3, :lo12:r_css_styles
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 23: Accessibility.getFullAXTree ---
cdp_dispatch_json.h_a11y_tree:
    // cmp dword [r12 + BS_DOC + DOC_NODE_COUNT], 0
    ldr w14, [x21, #32]
    cbz w14, cdp_dispatch_json.ax_fmt
    // cmp dword [r12 + BS_LAYOUT + LAY_ITEM_COUNT], 0
    ldr w14, [x21, #296]
    cbnz w14, cdp_dispatch_json.ax_fmt
    mov x0, x21
    call layout_build
cdp_dispatch_json.ax_fmt:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    add x1, x21, #288    // lea rsi, [r12 + BS_LAYOUT]
    call a11y_build
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    mov x0, x22
    mov w1, #0x20000
    call a11y_format_cdp_json
    mov w23, w8

    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_res_colon
    add x3, x3, :lo12:r_res_colon
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x22
    mov x4, x23
    call buf_append
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_close_brace
    add x3, x3, :lo12:r_close_brace
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 24: DOM.getBoxModel ---
cdp_dispatch_json.h_dom_box:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_resolve_dom_param
    cmp w8, #0
    b.mi cdp_dispatch_json.dom_node_err
    add x2, x28, #256    // rect4 (16 bytes)
    mov x0, x21
    mov w1, w8
    call cdp_find_node_rect
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    add x0, x28, #256
    mov x1, x22
    mov w2, #256
    call cdp_fmt_quad
    mov x23, x8    // quad_len

// Emit content/padding/border/margin quads + width/height via helper
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x22
    mov x4, x23
    add x5, x28, #256
    call cdp_emit_box_model
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.dom_node_err:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_node_err
    add x3, x3, :lo12:r_node_err
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 25: DOM.getContentQuads ---
cdp_dispatch_json.h_dom_quads:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_resolve_dom_param
    cmp w8, #0
    b.mi cdp_dispatch_json.dom_node_err
    add x2, x28, #256
    mov x0, x21
    mov w1, w8
    call cdp_find_node_rect
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    add x0, x28, #256
    mov x1, x22
    mov w2, #256
    call cdp_fmt_quad
    mov x23, x8
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_quads_pre
    add x3, x3, :lo12:r_quads_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x22
    mov x4, x23
    call buf_append
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_quads_suf
    add x3, x3, :lo12:r_quads_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 26: DOM.describeNode ---
cdp_dispatch_json.h_dom_desc:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_resolve_dom_param
    cmp w8, #0
    b.pl cdp_dispatch_json.desc_ok
    mov w8, #0
cdp_dispatch_json.desc_ok:
    add w8, w8, #1    // 1-based nodeId
    mov w22, w8
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_desc_pre
    add x3, x3, :lo12:r_desc_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov w3, w22
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_desc_mid
    add x3, x3, :lo12:r_desc_mid
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov w3, w22
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_desc_suf
    add x3, x3, :lo12:r_desc_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 27: DOM.resolveNode ---
cdp_dispatch_json.h_dom_resolve:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_resolve_dom_param
    cmp w8, #0
    b.pl cdp_dispatch_json.resn_ok
    mov w8, #0
cdp_dispatch_json.resn_ok:
    mov w22, w8
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_resnode_pre
    add x3, x3, :lo12:r_resnode_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov w3, w22
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_resnode_suf
    add x3, x3, :lo12:r_resnode_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 28: Input.dispatchMouseEvent ---
cdp_dispatch_json.h_inp_mouse:
    str xzr, [x28, #32]
    str xzr, [x28, #40]
    str xzr, [x28, #48]
    strb wzr, [x28, #256]

    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_x
    add x2, x2, :lo12:k_x
    mov w3, #1
    add x4, x28, #32
    call cdp_param_i64

    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_y
    add x2, x2, :lo12:k_y
    mov w3, #1
    add x4, x28, #40
    call cdp_param_i64

    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_type
    add x2, x2, :lo12:k_type
    mov w3, #4
    add x4, x28, #256
    mov w5, #32
    call cdp_param_str
    cmp x8, #0
    b.le cdp_dispatch_json.h_empty_ok
    mov x23, x8    // type_len

    ldr w8, [x28, #32]
    str w8, [x21, #4384]    // mov [r12 + BS_MOUSE_X], eax
    ldr w8, [x28, #40]
    str w8, [x21, #4388]    // mov [r12 + BS_MOUSE_Y], eax

    add x0, x28, #256
    mov x1, x23
    adrp x2, cv_mouseWheel
    add x2, x2, :lo12:cv_mouseWheel
    mov w3, #10
    call str_eq
    cbnz x8, cdp_dispatch_json.im_wheel

    add x0, x28, #256
    mov x1, x23
    adrp x2, cv_mousePress
    add x2, x2, :lo12:cv_mousePress
    mov w3, #12
    call str_eq
    cbz x8, cdp_dispatch_json.h_empty_ok

    // cmp dword [r12 + BS_LAYOUT + LAY_ITEM_COUNT], 0
    ldr w14, [x21, #296]
    cbnz w14, cdp_dispatch_json.im_hit
    mov x0, x21
    call layout_build
cdp_dispatch_json.im_hit:
    str wzr, [x28, #56]    // mov dword [rsp + 56], HKIND_NONE
    mov w14, #-1
    str w14, [x28, #60]
    mov x0, x21
    ldr w1, [x28, #32]
    ldr w2, [x28, #40]
    add x3, x28, #56
    add x4, x28, #60
    call layout_hit_test
    ldr w22, [x28, #60]
    cmp w22, #0
    b.pl cdp_dispatch_json.im_click_node
    mov x0, x21
    ldr w1, [x28, #32]
    ldr w2, [x28, #40]
    call cdp_item_hit_fallback
    mov w22, w8
    cmp w22, #0
    b.mi cdp_dispatch_json.h_empty_ok

cdp_dispatch_json.im_click_node:
    mov x0, x21
    mov w1, w22
    ldr x2, [x19, #16]    // mov rdx, [rbx + CDP_IO_BUF]
    add x2, x2, #1572864    // add rdx, CDP_TMP_OFF
    call cdp_perform_click
    b cdp_dispatch_json.h_empty_ok

cdp_dispatch_json.im_wheel:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_deltaY
    add x2, x2, :lo12:k_deltaY
    mov w3, #6
    add x4, x28, #48
    call cdp_param_i64
    cbz x8, cdp_dispatch_json.h_empty_ok
    ldr w8, [x21, #1584]    // mov eax, [r12 + BS_SCROLL_Y]
    ldr w15, [x28, #48]
    add w8, w8, w15
    cmp w8, #0
    b.pl cdp_dispatch_json.im_w_lo
    mov w8, #0
cdp_dispatch_json.im_w_lo:
    ldr w3, [x21, #320]    // mov ecx, [r12 + BS_LAYOUT + LAY_CONTENT_H]
    ldr w15, [x21, #276]    // sub ecx, [r12 + BS_FB + FB_HEIGHT]
    sub w3, w3, w15
    cmp w3, #0
    b.pl cdp_dispatch_json.im_w_max
    mov w3, #0
cdp_dispatch_json.im_w_max:
    cmp w8, w3
    b.le cdp_dispatch_json.im_w_set
    mov w8, w3
cdp_dispatch_json.im_w_set:
    str w8, [x21, #1584]    // mov [r12 + BS_SCROLL_Y], eax
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b cdp_dispatch_json.h_empty_ok

// --- Method 29: Input.dispatchKeyEvent ---
cdp_dispatch_json.h_inp_key:
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    strb wzr, [x28, #256]
    strb wzr, [x22]
    strb wzr, [x22, #256]
    str xzr, [x28, #32]    // key_len
    str xzr, [x28, #40]    // text_len

    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_type
    add x2, x2, :lo12:k_type
    mov w3, #4
    add x4, x28, #256
    mov w5, #32
    call cdp_param_str
    mov w23, #0
    cmp x8, #0
    b.mi cdp_dispatch_json.ik_k
    mov x23, x8
cdp_dispatch_json.ik_k:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_key
    add x2, x2, :lo12:k_key
    mov w3, #3
    mov x4, x22
    mov w5, #64
    call cdp_param_str
    cmp x8, #0
    b.mi cdp_dispatch_json.ik_t
    str x8, [x28, #32]
cdp_dispatch_json.ik_t:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_text
    add x2, x2, :lo12:k_text
    mov w3, #4
    add x4, x22, #256
    mov w5, #250
    call cdp_param_str
    cmp x8, #0
    b.mi cdp_dispatch_json.ik_dispatch
    str x8, [x28, #40]

cdp_dispatch_json.ik_dispatch:
    add x0, x28, #256
    mov x1, x23
    adrp x2, cv_keyUp
    add x2, x2, :lo12:cv_keyUp
    mov w3, #5
    call str_eq
    cbz x8, cdp_dispatch_json.ik_down
    mov x0, x22
    ldr x1, [x28, #32]
    call cdp_map_key_code
    cbz w8, cdp_dispatch_json.h_empty_ok
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w8
    mov w2, #0
    call js_dispatch_key
    b cdp_dispatch_json.h_empty_ok

cdp_dispatch_json.ik_down:
    mov x0, x22
    ldr x1, [x28, #32]
    adrp x2, cv_Backspace
    add x2, x2, :lo12:cv_Backspace
    mov w3, #9
    call str_eq
    cbz x8, cdp_dispatch_json.ik_chk_enter
    mov x0, x21
    call cdp_input_backspace
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, #257    // mov esi, UIKEY_BACKSPACE
    mov w2, #1
    call js_dispatch_key
    b cdp_dispatch_json.ik_relayout

cdp_dispatch_json.ik_chk_enter:
    mov x0, x22
    ldr x1, [x28, #32]
    adrp x2, cv_Enter
    add x2, x2, :lo12:cv_Enter
    mov w3, #5
    call str_eq
    cbz x8, cdp_dispatch_json.ik_chk_text
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, #258    // mov esi, UIKEY_ENTER
    mov w2, #1
    call js_dispatch_key
    ldr w1, [x21, #1588]    // mov esi, [r12 + BS_FOCUSED_NODE]
    cmp w1, #0
    b.mi cdp_dispatch_json.ik_relayout
    mov x0, x21
    call browser_submit_form
    b cdp_dispatch_json.ik_relayout

cdp_dispatch_json.ik_chk_text:
    ldr x14, [x28, #40]
    cmp x14, #0
    b.le cdp_dispatch_json.ik_single_key
    mov x0, x21
    add x1, x22, #256
    ldr x2, [x28, #40]
    call cdp_append_input_text
    b cdp_dispatch_json.ik_relayout

cdp_dispatch_json.ik_single_key:
    mov x0, x22
    ldr x1, [x28, #32]
    call cdp_map_key_code
    cbz w8, cdp_dispatch_json.h_empty_ok
    cmp w8, #32
    b.lt cdp_dispatch_json.ik_disp_only
    cmp w8, #126
    b.gt cdp_dispatch_json.ik_disp_only
    strb w8, [x28, #256]
    mov x0, x21
    add x1, x28, #256
    mov w2, #1
    call cdp_append_input_text
    b cdp_dispatch_json.ik_relayout
cdp_dispatch_json.ik_disp_only:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w8
    mov w2, #1
    call js_dispatch_key

cdp_dispatch_json.ik_relayout:
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbz w14, cdp_dispatch_json.ik_lay
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0
cdp_dispatch_json.ik_lay:
    mov x0, x21
    call layout_build
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b cdp_dispatch_json.h_empty_ok

// --- Method 30: Input.insertText ---
cdp_dispatch_json.h_inp_text:
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_text
    add x2, x2, :lo12:k_text
    mov w3, #4
    mov x4, x22
    mov w5, #250
    call cdp_param_str
    cmp x8, #0
    b.le cdp_dispatch_json.h_empty_ok
    mov x0, x21
    mov x1, x22
    mov x2, x8
    call cdp_append_input_text
    b cdp_dispatch_json.ik_relayout

// --- Method 31: Emulation.setDeviceMetricsOverride ---
cdp_dispatch_json.h_emu_metrics:
    str xzr, [x28, #32]
    str xzr, [x28, #40]
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_width
    add x2, x2, :lo12:k_width
    mov w3, #5
    add x4, x28, #32
    call cdp_param_i64
    cbz x8, cdp_dispatch_json.h_empty_ok
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_height
    add x2, x2, :lo12:k_height
    mov w3, #6
    add x4, x28, #40
    call cdp_param_i64
    cbz x8, cdp_dispatch_json.h_empty_ok

    ldr x22, [x28, #32]
    ldr x23, [x28, #40]
    cmp x22, #1
    b.lt cdp_dispatch_json.h_empty_ok
    cmp x22, #4096
    b.gt cdp_dispatch_json.h_empty_ok
    cmp x23, #1
    b.lt cdp_dispatch_json.h_empty_ok
    cmp x23, #4096
    b.gt cdp_dispatch_json.h_empty_ok

    add x0, x21, #256    // lea rdi, [r12 + BS_FB]
    mov w1, w22
    mov w2, w23
    call fb_resize
    mov w0, w22
    mov w1, w23
    call css_set_viewport
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov x0, x21
    call layout_build
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b cdp_dispatch_json.h_empty_ok

// --- Method 32: Network.getCookies / Storage.getCookies ---
cdp_dispatch_json.h_get_cookies:
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF
    mov x0, x22
    mov w1, #0x20000
    call http_cookie_get_all_json
    mov w23, w8
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_cookies_pre
    add x3, x3, :lo12:r_cookies_pre
    call buf_append_cstr
    mov x24, x8
// Copy JSON array, injecting ,"expires":-1 before each '}' for Playwright schema compliance
    mov w4, #0    // i = 0
    mov w5, #0    // in_str = 0
cdp_dispatch_json.gck_lp:
    cmp x4, x23
    b.hs cdp_dispatch_json.gck_done
    ldrb w8, [x22, x4]
    and w14, w8, #0xff
    cmp w14, #92
    b.ne cdp_dispatch_json.gck_chk_q
    cbz w5, cdp_dispatch_json.gck_put
// Escaped char inside string: copy both bytes
    ldr x0, [x28, #72]
    strb w8, [x0, x24]
    add x24, x24, #1
    add x4, x4, #1
    cmp x4, x23
    b.hs cdp_dispatch_json.gck_done
    ldrb w14, [x22, x4]
    bfi x8, x14, #0, #8
    strb w8, [x0, x24]
    add x24, x24, #1
    add x4, x4, #1
    b cdp_dispatch_json.gck_lp
cdp_dispatch_json.gck_chk_q:
    and w14, w8, #0xff
    cmp w14, #34
    b.ne cdp_dispatch_json.gck_chk_r
    eor w5, w5, #0x1
    b cdp_dispatch_json.gck_put
cdp_dispatch_json.gck_chk_r:
    cbnz w5, cdp_dispatch_json.gck_put
    and w14, w8, #0xff
    cmp w14, #125
    b.ne cdp_dispatch_json.gck_put
    stp x5, x4, [x28, #-16]!
    ldr x0, [x28, #88]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_cookies_exp
    add x3, x3, :lo12:r_cookies_exp
    mov w4, #13
    call buf_append
    mov x24, x8
    ldp x5, x4, [x28], #16
    mov w14, #125
    bfi x8, x14, #0, #8
cdp_dispatch_json.gck_put:
    mov x13, #0x7fff0    // cmp r15, CDP_TX_CAP - 16
    cmp x24, x13
    b.hs cdp_dispatch_json.gck_done
    ldr x0, [x28, #72]
    strb w8, [x0, x24]
    add x24, x24, #1
    add x4, x4, #1
    b cdp_dispatch_json.gck_lp
cdp_dispatch_json.gck_done:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_cookies_suf
    add x3, x3, :lo12:r_cookies_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 33: Network.setCookie ---
cdp_dispatch_json.h_set_cookie:
    mov x0, x21
    ldr x1, [x28, #8]
    ldr x2, [x28, #16]
    ldr x3, [x19, #16]    // mov rcx, [rbx + CDP_IO_BUF]
    add x3, x3, #1572864    // add rcx, CDP_TMP_OFF
    call cdp_set_one_cookie
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_success_true
    add x3, x3, :lo12:r_success_true
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

// --- Method 34: Network.setCookies / Storage.setCookies ---
cdp_dispatch_json.h_set_cookies:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_cookies
    add x2, x2, :lo12:k_cookies
    mov w3, #7
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.h_empty_ok
    ldr x22, [x28, #8]
    add x22, x22, x8
    ldr x23, [x28, #16]
    sub x23, x23, x8
    cbz x23, cdp_dispatch_json.h_empty_ok
    ldrb w14, [x22]
    cmp w14, #91
    b.ne cdp_dispatch_json.h_empty_ok
    add x22, x22, #1
    sub x23, x23, #1
cdp_dispatch_json.scks_loop:
    cbz x23, cdp_dispatch_json.h_empty_ok
    ldrb w8, [x22]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq cdp_dispatch_json.h_empty_ok
    and w14, w8, #0xff
    cmp w14, #123
    b.eq cdp_dispatch_json.scks_obj
    add x22, x22, #1
    sub x23, x23, #1
    b cdp_dispatch_json.scks_loop
cdp_dispatch_json.scks_obj:
// Set cookie from object starting at r13 (len r14)
    mov x0, x21
    mov x1, x22
    mov x2, x23
    ldr x3, [x19, #16]    // mov rcx, [rbx + CDP_IO_BUF]
    add x3, x3, #1572864    // add rcx, CDP_TMP_OFF
    call cdp_set_one_cookie
// Advance past this JSON object
    mov x0, x22
    mov x1, x23
    mov w2, #0
    call json_skip_value
    add x22, x22, x8
    sub x23, x23, x8
    b cdp_dispatch_json.scks_loop

// --- Method 35: Network.deleteCookies ---
cdp_dispatch_json.h_del_cookies:
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF  ; name at +0 (256B), domain at +256 (256B)
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_name
    add x2, x2, :lo12:k_name
    mov w3, #4
    mov x4, x22
    mov w5, #255
    call cdp_param_str
    cmp x8, #0
    b.le cdp_dispatch_json.h_empty_ok
    mov w23, #0    // domain_ptr = NULL
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_domain
    add x2, x2, :lo12:k_domain
    mov w3, #6
    add x4, x22, #256
    mov w5, #255
    call cdp_param_str
    cmp x8, #0
    b.le cdp_dispatch_json.dc_call
    add x23, x22, #256
cdp_dispatch_json.dc_call:
    mov x0, x22
    mov x1, x23
    call http_cookie_delete_cdp
    b cdp_dispatch_json.h_empty_ok

// --- Runtime.evaluate ---
cdp_dispatch_json.h_rt_eval:
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF  ; expr_buf (128 KB)
    add x23, x22, #262144    // res_buf  (128 KB)
    str xzr, [x28, #32]    // res_len = 0
    str xzr, [x28, #48]    // rbv = 0
    str xzr, [x28, #56]    // force_str = 0

// Check returnByValue
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_ret_by_val
    add x2, x2, :lo12:k_ret_by_val
    mov w3, #13
    call cdp_json_bool_true
    str x8, [x28, #48]

    mov w8, #0    // expr_len = 0
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_expression
    add x2, x2, :lo12:k_expression
    mov w3, #10
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.eval_got_expr
    ldr x0, [x28, #8]
    add x0, x0, x8
    ldr x1, [x28, #16]
    sub x1, x1, x8
    mov x2, x22
    mov w3, #0x1ffff
    call json_parse_string
    cmp x8, #0
    b.pl cdp_dispatch_json.eval_got_expr
    mov w8, #0

cdp_dispatch_json.eval_got_expr:
    str x8, [x28, #40]    // expr_len

// Detect Playwright utility/injected script injection (not returnByValue)
    ldr x14, [x28, #48]
    cbnz x14, cdp_dispatch_json.eval_check_title
    cmp x8, #2048
    b.hi cdp_dispatch_json.eval_ret_util
    mov x1, x8
    cmp x1, #512
    b.ls cdp_dispatch_json.eval_scan_ok
    mov w1, #512
cdp_dispatch_json.eval_scan_ok:
    mov x0, x22
    adrp x2, p_commonjs
    add x2, x2, :lo12:p_commonjs
    mov w3, #10
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.eval_ret_util
    b cdp_dispatch_json.eval_check_title

cdp_dispatch_json.eval_ret_util:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_val_util
    add x3, x3, :lo12:r_val_util
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.eval_check_title:
// Direct fast-path for document.title (always string type)
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_doc_title
    add x2, x2, :lo12:p_doc_title
    mov w3, #14
    call str_eq
    cbnz x8, cdp_dispatch_json.eval_emit_doc_title

// When returnByValue is NOT set (e.g. legacy CDP callers), force string type
    ldr x14, [x28, #48]
    cbnz x14, cdp_dispatch_json.eval_run_js
    mov x14, #1    // force_str = 1
    str x14, [x28, #56]
    b cdp_dispatch_json.eval_run_js

// --- Runtime.callFunctionOn ---
cdp_dispatch_json.h_rt_callfn:
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF  ; raw_buf   (128 KB)
    add x23, x22, #262144    // res_buf   (128 KB)
    str xzr, [x28, #32]    // res_len = 0
    str xzr, [x28, #48]    // rbv = 0
    str xzr, [x28, #56]    // force_str = 0

    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_ret_by_val
    add x2, x2, :lo12:k_ret_by_val
    mov w3, #13
    call cdp_json_bool_true
    str x8, [x28, #48]

    mov w8, #0
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    adrp x2, k_fn_decl
    add x2, x2, :lo12:k_fn_decl
    mov w3, #19
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_dispatch_json.cfn_undef
    ldr x0, [x28, #8]
    add x0, x0, x8
    ldr x1, [x28, #16]
    sub x1, x1, x8
    mov x2, x22
    mov w3, #0x1ffff
    call json_parse_string
    cmp x8, #0
    b.le cdp_dispatch_json.cfn_undef
    str x8, [x28, #40]    // raw_len

// 1. Check Playwright screenshot viewport probe (window.innerWidth in raw functionDeclaration)
    str x8, [x28, #64]    // save raw_len in [rsp+64] for Playwright arg inspection
    mov x0, x22
    mov x1, x8
    adrp x2, p_inner_width
    add x2, x2, :lo12:p_inner_width
    mov w3, #17
    call str_find_substr
    cmp x8, #0
    b.mi cdp_dispatch_json.cfn_unwrap_util
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_val_vp
    add x3, x3, :lo12:r_val_vp
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.cfn_unwrap_util:
// 2. If Playwright wrapped expression in utilityScript.evaluate(..., "<INNER>", ...), decode <INNER>
    ldr x1, [x28, #40]
    cmp x1, #256
    b.ls cdp_dispatch_json.cfn_u_lim
    mov w1, #256
cdp_dispatch_json.cfn_u_lim:
    mov x0, x22
    adrp x2, p_util_eval
    add x2, x2, :lo12:p_util_eval
    mov w3, #23
    call str_find_substr
    cmp x8, #0
    b.mi cdp_dispatch_json.cfn_check_special
    add x8, x8, #23
    ldr x3, [x28, #40]
cdp_dispatch_json.cfn_find_q:
    cmp x8, x3
    b.hs cdp_dispatch_json.cfn_check_special
    ldrb w14, [x22, x8]
    cmp w14, #34
    b.eq cdp_dispatch_json.cfn_parse_inner
    add x8, x8, #1
    b cdp_dispatch_json.cfn_find_q
cdp_dispatch_json.cfn_parse_inner:
    add x2, x22, #131072    // inner_buf (128 KB)
    add x0, x22, x8
    mov x1, x3
    sub x1, x1, x8
    mov w3, #0x1ffff
    call json_parse_string
    cmp x8, #0
    b.mi cdp_dispatch_json.cfn_check_special
    add x22, x22, #131072    // switch expr_ptr to inner_buf
    str x8, [x28, #40]    // expr_len

cdp_dispatch_json.cfn_check_special:
// 3. Check Playwright "(h) => h.result" (returns JSON string of live viewport W x H)
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_h_result
    add x2, x2, :lo12:p_h_result
    mov w3, #11
    call str_find_substr
    cmp x8, #0
    b.mi cdp_dispatch_json.cfn_chk_prep
    ldr w8, [x21, #272]    // mov eax, [r12 + BS_FB + FB_WIDTH]
    cmp w8, #0
    b.gt cdp_dispatch_json.vp_w_ok
    mov w8, #800
cdp_dispatch_json.vp_w_ok:
    str x8, [x28, #88]
    ldr w8, [x21, #276]    // mov eax, [r12 + BS_FB + FB_HEIGHT]
    cmp w8, #0
    b.gt cdp_dispatch_json.vp_h_ok
    mov w8, #600
cdp_dispatch_json.vp_h_ok:
    str x8, [x28, #64]
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_vp_json_p1
    add x3, x3, :lo12:r_vp_json_p1
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr x3, [x28, #88]
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_vp_json_p2
    add x3, x3, :lo12:r_vp_json_p2
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr x3, [x28, #64]
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_vp_json_p3
    add x3, x3, :lo12:r_vp_json_p3
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.cfn_chk_prep:
// 4. Check Playwright screenshot prep/fonts/cleanup helpers -> undefined
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_prep_shot
    add x2, x2, :lo12:p_prep_shot
    mov w3, #27
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_undef

    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_fonts_ready
    add x2, x2, :lo12:p_fonts_ready
    mov w3, #20
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_undef

    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_cleanup_shot
    add x2, x2, :lo12:p_cleanup_shot
    mov w3, #21
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_undef

// 4b. Interactive Playwright callFunctionOn handlers via compact sub-matcher
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_qsa
    add x2, x2, :lo12:p_pw_qsa
    mov w3, #27
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_qsa
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_r_box
    add x2, x2, :lo12:p_pw_r_box
    mov w3, #5
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_r_box
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_r_att
    add x2, x2, :lo12:p_pw_r_att
    mov w3, #10
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_r_att
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_r_elem
    add x2, x2, :lo12:p_pw_r_elem
    mov w3, #9
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_r_elem
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_fill
    add x2, x2, :lo12:p_pw_fill
    mov w3, #14
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_fill
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_hit_int
    add x2, x2, :lo12:p_pw_hit_int
    mov w3, #25
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_hit_int
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_h_stop
    add x2, x2, :lo12:p_pw_h_stop
    mov w3, #8
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_done
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_scroll
    add x2, x2, :lo12:p_pw_scroll
    mov w3, #14
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_done
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_vp_wh
    add x2, x2, :lo12:p_pw_vp_wh
    mov w3, #17
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_vp_wh
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_chk_st
    add x2, x2, :lo12:p_pw_chk_st
    mov w3, #18
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_undef
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_exp_hit
    add x2, x2, :lo12:p_pw_exp_hit
    mov w3, #15
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_undef
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_bdr_w
    add x2, x2, :lo12:p_pw_bdr_w
    mov w3, #21
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_bdr_w
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_is_conn
    add x2, x2, :lo12:p_pw_is_conn
    mov w3, #11
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_true
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_focus_n
    add x2, x2, :lo12:p_pw_focus_n
    mov w3, #9
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_focus
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_preview
    add x2, x2, :lo12:p_pw_preview
    mov w3, #11
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_preview
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_bcr
    add x2, x2, :lo12:p_pw_bcr
    mov w3, #21
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_bcr
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_pw_txt_cnt
    add x2, x2, :lo12:p_pw_txt_cnt
    mov w3, #11
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_direct_txt

// 5. Strip outer whitespace, arrow "() => ", "function() ", "{ return ...; }"
    ldr x3, [x28, #40]
cdp_dispatch_json.cfn_ltrim1:
    cbz x3, cdp_dispatch_json.cfn_undef
    ldrb w8, [x22]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_dispatch_json.cfn_lt1_inc
    and w14, w8, #0xff
    cmp w14, #9
    b.eq cdp_dispatch_json.cfn_lt1_inc
    and w14, w8, #0xff
    cmp w14, #10
    b.eq cdp_dispatch_json.cfn_lt1_inc
    and w14, w8, #0xff
    cmp w14, #13
    b.eq cdp_dispatch_json.cfn_lt1_inc
    b cdp_dispatch_json.cfn_rtrim1
cdp_dispatch_json.cfn_lt1_inc:
    add x22, x22, #1
    sub x3, x3, #1
    b cdp_dispatch_json.cfn_ltrim1

cdp_dispatch_json.cfn_rtrim1:
    cbz x3, cdp_dispatch_json.cfn_undef
    add x16, x22, x3
    ldrb w8, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_dispatch_json.cfn_rt1_dec
    and w14, w8, #0xff
    cmp w14, #9
    b.eq cdp_dispatch_json.cfn_rt1_dec
    and w14, w8, #0xff
    cmp w14, #10
    b.eq cdp_dispatch_json.cfn_rt1_dec
    and w14, w8, #0xff
    cmp w14, #13
    b.eq cdp_dispatch_json.cfn_rt1_dec
    b cdp_dispatch_json.cfn_strip_arrow
cdp_dispatch_json.cfn_rt1_dec:
    sub x3, x3, #1
    b cdp_dispatch_json.cfn_rtrim1

cdp_dispatch_json.cfn_strip_arrow:
    str x3, [x28, #40]
// Check "(...) => " within first 32 bytes
    ldrb w14, [x22]
    cmp w14, #40
    b.ne cdp_dispatch_json.cfn_chk_func
    mov x1, x3
    cmp x1, #32
    b.ls cdp_dispatch_json.cfn_ar_lim
    mov w1, #32
cdp_dispatch_json.cfn_ar_lim:
    mov x0, x22
    adrp x2, p_arrow
    add x2, x2, :lo12:p_arrow
    mov w3, #2
    call str_find_substr
    cmp x8, #0
    b.mi cdp_dispatch_json.cfn_chk_brace
    add x8, x8, #2
    add x22, x22, x8
    ldr x14, [x28, #40]
    sub x14, x14, x8
    str x14, [x28, #40]
    b cdp_dispatch_json.cfn_ltrim2

cdp_dispatch_json.cfn_chk_func:
    ldr x14, [x28, #40]
    cmp x14, #8
    b.lo cdp_dispatch_json.cfn_chk_brace
    mov x0, x22
    mov w1, #8
    adrp x2, p_function
    add x2, x2, :lo12:p_function
    mov w3, #8
    call str_eq
    cbz x8, cdp_dispatch_json.cfn_chk_brace
// Advance to first '{'
    ldr x3, [x28, #40]
    mov w8, #0
cdp_dispatch_json.cfn_find_lb:
    cmp x8, x3
    b.hs cdp_dispatch_json.cfn_chk_brace
    ldrb w14, [x22, x8]
    cmp w14, #123
    b.eq cdp_dispatch_json.cfn_at_lb
    add x8, x8, #1
    b cdp_dispatch_json.cfn_find_lb
cdp_dispatch_json.cfn_at_lb:
    add x22, x22, x8
    ldr x14, [x28, #40]
    sub x14, x14, x8
    str x14, [x28, #40]

cdp_dispatch_json.cfn_ltrim2:
    ldr x3, [x28, #40]
cdp_dispatch_json.cfn_lt2:
    cbz x3, cdp_dispatch_json.cfn_undef
    ldrb w8, [x22]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_dispatch_json.cfn_lt2_inc
    and w14, w8, #0xff
    cmp w14, #9
    b.eq cdp_dispatch_json.cfn_lt2_inc
    and w14, w8, #0xff
    cmp w14, #10
    b.eq cdp_dispatch_json.cfn_lt2_inc
    and w14, w8, #0xff
    cmp w14, #13
    b.eq cdp_dispatch_json.cfn_lt2_inc
    str x3, [x28, #40]
    b cdp_dispatch_json.cfn_chk_brace
cdp_dispatch_json.cfn_lt2_inc:
    add x22, x22, #1
    sub x3, x3, #1
    b cdp_dispatch_json.cfn_lt2

cdp_dispatch_json.cfn_chk_brace:
    ldr x3, [x28, #40]
    cmp x3, #2
    b.lo cdp_dispatch_json.cfn_chk_title
    ldrb w14, [x22]
    cmp w14, #123
    b.ne cdp_dispatch_json.cfn_chk_title
    add x16, x22, x3
    ldrb w14, [x16, #-1]
    cmp w14, #125
    b.ne cdp_dispatch_json.cfn_chk_title
    add x22, x22, #1
    sub x3, x3, #2
// Trim inner whitespace
cdp_dispatch_json.cfn_blt:
    cbz x3, cdp_dispatch_json.cfn_undef
    ldrb w8, [x22]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_dispatch_json.cfn_blt_i
    and w14, w8, #0xff
    cmp w14, #9
    b.eq cdp_dispatch_json.cfn_blt_i
    and w14, w8, #0xff
    cmp w14, #10
    b.eq cdp_dispatch_json.cfn_blt_i
    and w14, w8, #0xff
    cmp w14, #13
    b.eq cdp_dispatch_json.cfn_blt_i
    b cdp_dispatch_json.cfn_brt
cdp_dispatch_json.cfn_blt_i:
    add x22, x22, #1
    sub x3, x3, #1
    b cdp_dispatch_json.cfn_blt
cdp_dispatch_json.cfn_brt:
    cbz x3, cdp_dispatch_json.cfn_undef
    add x16, x22, x3
    ldrb w8, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_dispatch_json.cfn_brt_d
    and w14, w8, #0xff
    cmp w14, #9
    b.eq cdp_dispatch_json.cfn_brt_d
    and w14, w8, #0xff
    cmp w14, #10
    b.eq cdp_dispatch_json.cfn_brt_d
    and w14, w8, #0xff
    cmp w14, #13
    b.eq cdp_dispatch_json.cfn_brt_d
    and w14, w8, #0xff
    cmp w14, #59
    b.eq cdp_dispatch_json.cfn_brt_d
    b cdp_dispatch_json.cfn_strip_ret
cdp_dispatch_json.cfn_brt_d:
    sub x3, x3, #1
    b cdp_dispatch_json.cfn_brt
cdp_dispatch_json.cfn_strip_ret:
    str x3, [x28, #40]
    cmp x3, #7
    b.lo cdp_dispatch_json.cfn_chk_title
    mov x0, x22
    mov w1, #6
    adrp x2, p_return
    add x2, x2, :lo12:p_return
    mov w3, #6
    call str_eq
    cbz x8, cdp_dispatch_json.cfn_chk_title
    ldrb w8, [x22, #6]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_dispatch_json.cfn_do_ret
    and w14, w8, #0xff
    cmp w14, #9
    b.eq cdp_dispatch_json.cfn_do_ret
    and w14, w8, #0xff
    cmp w14, #10
    b.ne cdp_dispatch_json.cfn_chk_title
cdp_dispatch_json.cfn_do_ret:
    add x22, x22, #7
    ldr x14, [x28, #40]
    sub x14, x14, #7
    str x14, [x28, #40]
    ldr x3, [x28, #40]
cdp_dispatch_json.cfn_rlt:
    cbz x3, cdp_dispatch_json.cfn_undef
    ldrb w8, [x22]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cdp_dispatch_json.cfn_rlt_i
    and w14, w8, #0xff
    cmp w14, #9
    b.eq cdp_dispatch_json.cfn_rlt_i
    str x3, [x28, #40]
    b cdp_dispatch_json.cfn_chk_title
cdp_dispatch_json.cfn_rlt_i:
    add x22, x22, #1
    sub x3, x3, #1
    b cdp_dispatch_json.cfn_rlt

cdp_dispatch_json.cfn_chk_title:
// Check exact "document.title"
    mov x0, x22
    ldr x1, [x28, #40]
    adrp x2, p_doc_title
    add x2, x2, :lo12:p_doc_title
    mov w3, #14
    call str_eq
    cbnz x8, cdp_dispatch_json.eval_emit_doc_title
    b cdp_dispatch_json.eval_run_js

cdp_dispatch_json.cfn_undef:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_val_undef_res
    add x3, x3, :lo12:r_val_undef_res
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.cfn_pw_qsa:
// Playwright unified injected2.querySelectorAll wrapper (handles fill/click/locator/textContent/count)
// Raw functionDeclaration (with serialized args) is at CDP_TMP_OFF, len in [rsp+64]
    ldr x22, [x19, #16]    // mov r13, [rbx + CDP_IO_BUF]
    add x22, x22, #1572864    // add r13, CDP_TMP_OFF  ; raw_buf
    mov x0, x22
    ldr x1, [x28, #64]
    mov x2, x23    // res_buf as selector scratch
    mov w3, #1024
    call cdp_extract_pw_selector
    cmp x8, #0
    b.le cdp_dispatch_json.cfn_pw_no_res
    str x8, [x28, #88]    // sel_len

// Check if queryCount ("=> elements.length") vs textContent/inputValue
    // returnByValue?
    ldr x14, [x28, #48]
    cbz x14, cdp_dispatch_json.cfn_pw_qsa_handle
    mov x0, x22
    ldr x1, [x28, #64]
    adrp x2, p_pw_el_len
    add x2, x2, :lo12:p_pw_el_len
    mov w3, #18
    call str_find_substr
    cmp x8, #0
    b.pl cdp_dispatch_json.cfn_pw_count

// returnByValue=true: locator.textContent() / innerText() / inputValue()
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov x1, x23
    ldr x2, [x28, #88]
    call dom_query_selector
    cmp x8, #0
    b.mi cdp_dispatch_json.cfn_pw_no_res
    mov w22, w8    // node_idx
// Check if callback asks for .value (inputValue)
    ldr x0, [x19, #16]    // mov rdi, [rbx + CDP_IO_BUF]
    add x0, x0, #1572864    // add rdi, CDP_TMP_OFF
    ldr x1, [x28, #64]
    adrp x2, p_pw_inp_val
    add x2, x2, :lo12:p_pw_inp_val
    mov w3, #6
    call str_find_substr
    cmp x8, #0
    b.mi cdp_dispatch_json.wf_get_txt
    ldr x8, [x21, #24]    // mov rax, [r12 + BS_DOC + DOC_NODES_PTR]
    sxtw x3, w22
    lsl x3, x3, #7
    add x16, x8, x3    // mov r8, [rax + rcx + NODE_INPUT_BUF]
    ldr x4, [x16, #108]
    cbz x4, cdp_dispatch_json.wf_val_attr
    add x16, x8, x3    // mov r9d, [rax + rcx + NODE_INPUT_LEN]
    ldr w5, [x16, #116]
    b cdp_dispatch_json.wf_emit_str
cdp_dispatch_json.wf_val_attr:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w22
    adrp x2, ca_value
    add x2, x2, :lo12:ca_value
    mov w3, #5
    add x4, x28, #32
    add x5, x28, #40
    call dom_get_attr
    ldr x4, [x28, #32]
    ldr x5, [x28, #40]
    cbnz w8, cdp_dispatch_json.wf_emit_str
    mov w5, #0
    b cdp_dispatch_json.wf_emit_str
cdp_dispatch_json.wf_get_txt:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w22
    mov x2, x23
    mov w3, #32767
    call dom_get_text_content
    mov x4, x23
    mov x5, x8
cdp_dispatch_json.wf_emit_str:
    str x4, [x28, #32]
    str x5, [x28, #40]
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_wf_pre
    add x3, x3, :lo12:r_pw_wf_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr x3, [x28, #32]
    ldr x4, [x28, #40]
    call json_escape_append
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_wf_suf
    add x3, x3, :lo12:r_pw_wf_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.cfn_pw_qsa_handle:
// returnByValue=false: return objectId "res-<node_idx>" or "--playwright--no--result--value--"
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov x1, x23
    ldr x2, [x28, #88]
    call dom_query_selector
    cmp x8, #0
    b.mi cdp_dispatch_json.cfn_pw_no_res
    mov x22, x8
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_res_pre
    add x3, x3, :lo12:r_pw_res_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x22
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_id_suf
    add x3, x3, :lo12:r_pw_id_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.cfn_pw_no_res:
    adrp x3, r_pw_no_res
    add x3, x3, :lo12:r_pw_no_res
    b cdp_dispatch_json.cfn_pw_emit_cstr

cdp_dispatch_json.cfn_pw_r_box:
// (r) => ({ log: r.log, success: r.success, box: r.box })
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_parse_any_obj_id
    cmp w8, #0
    b.mi cdp_dispatch_json.wf_not_found
    add x2, x28, #256
    mov x0, x21
    mov w1, w8
    call cdp_find_node_rect
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_box_p1
    add x3, x3, :lo12:r_pw_box_p1
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldrsw x3, [x28, #256]
    call buf_append_i64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_box_p2
    add x3, x3, :lo12:r_pw_box_p2
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldrsw x3, [x28, #260]
    call buf_append_i64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_box_p3
    add x3, x3, :lo12:r_pw_box_p3
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldrsw x3, [x28, #264]
    call buf_append_i64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_box_p4
    add x3, x3, :lo12:r_pw_box_p4
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldrsw x3, [x28, #268]
    call buf_append_i64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_box_p5
    add x3, x3, :lo12:r_pw_box_p5
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.wf_not_found:
    adrp x3, r_pw_wf_fail
    add x3, x3, :lo12:r_pw_wf_fail
    b cdp_dispatch_json.cfn_pw_emit_cstr

cdp_dispatch_json.cfn_pw_r_att:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_parse_any_obj_id
    adrp x3, r_pw_att_true
    add x3, x3, :lo12:r_pw_att_true
    cmp w8, #0
    b.pl cdp_dispatch_json.cfn_pw_emit_cstr
    adrp x3, r_pw_att_false
    add x3, x3, :lo12:r_pw_att_false
    b cdp_dispatch_json.cfn_pw_emit_cstr

cdp_dispatch_json.cfn_pw_r_elem:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_parse_any_obj_id
    cmp w8, #0
    b.mi cdp_dispatch_json.cfn_undef
    mov w22, w8
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_node_pre
    add x3, x3, :lo12:r_pw_node_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov w3, w22
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_id_suf
    add x3, x3, :lo12:r_pw_id_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.cfn_pw_fill:
// Focus target node, clear its input buffer, and return "needsinput" so Playwright calls Input.insertText!
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_parse_any_obj_id
    cmp w8, #0
    b.mi cdp_dispatch_json.cfn_pw_fill_ret
    str w8, [x21, #1588]    // mov [r12 + BS_FOCUSED_NODE], eax
    ldr x3, [x21, #24]    // mov rcx, [r12 + BS_DOC + DOC_NODES_PTR]
    sxtw x2, w8
    lsl x2, x2, #7
    add x16, x3, x2    // mov dword [rcx + rdx + NODE_INPUT_LEN], 0
    str wzr, [x16, #116]
    add x16, x3, x2    // mov r8, [rcx + rdx + NODE_INPUT_BUF]
    ldr x4, [x16, #108]
    cbz x4, cdp_dispatch_json.cfn_pw_fill_attr
    strb wzr, [x4]
cdp_dispatch_json.cfn_pw_fill_attr:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w8
    adrp x2, ca_value
    add x2, x2, :lo12:ca_value
    mov w3, #5
    adrp x4, s_slash+1    // ""
    add x4, x4, :lo12:s_slash+1
    mov w5, #0
    call dom_set_attr
cdp_dispatch_json.cfn_pw_fill_ret:
    adrp x3, r_pw_needsinp
    add x3, x3, :lo12:r_pw_needsinp
    b cdp_dispatch_json.cfn_pw_emit_cstr

cdp_dispatch_json.cfn_pw_hit_int:
    adrp x3, r_pw_hit_obj
    add x3, x3, :lo12:r_pw_hit_obj
    b cdp_dispatch_json.cfn_pw_emit_cstr

cdp_dispatch_json.cfn_pw_done:
    adrp x3, r_pw_done_str
    add x3, x3, :lo12:r_pw_done_str
    b cdp_dispatch_json.cfn_pw_emit_cstr

cdp_dispatch_json.cfn_pw_vp_wh:
    ldr w8, [x21, #272]    // mov eax, [r12 + BS_FB + FB_WIDTH]
    cmp w8, #0
    b.gt cdp_dispatch_json.pw_vp_w
    mov w8, #800
cdp_dispatch_json.pw_vp_w:
    str x8, [x28, #88]
    ldr w8, [x21, #276]    // mov eax, [r12 + BS_FB + FB_HEIGHT]
    cmp w8, #0
    b.gt cdp_dispatch_json.pw_vp_h
    mov w8, #600
cdp_dispatch_json.pw_vp_h:
    str x8, [x28, #64]
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_vp_p1
    add x3, x3, :lo12:r_pw_vp_p1
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr x3, [x28, #88]
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_vp_p2
    add x3, x3, :lo12:r_pw_vp_p2
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr x3, [x28, #64]
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_vp_p3
    add x3, x3, :lo12:r_pw_vp_p3
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.cfn_pw_bdr_w:
    adrp x3, r_pw_bdr_zero
    add x3, x3, :lo12:r_pw_bdr_zero
    b cdp_dispatch_json.cfn_pw_emit_cstr

cdp_dispatch_json.cfn_pw_true:
    adrp x3, r_pw_bool_true
    add x3, x3, :lo12:r_pw_bool_true
    b cdp_dispatch_json.cfn_pw_emit_cstr

cdp_dispatch_json.cfn_pw_preview:
    adrp x3, r_pw_prev_str
    add x3, x3, :lo12:r_pw_prev_str
    b cdp_dispatch_json.cfn_pw_emit_cstr

cdp_dispatch_json.cfn_pw_focus:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_parse_any_obj_id
    cmp w8, #0
    b.mi cdp_dispatch_json.cfn_undef
    str w8, [x21, #1588]    // mov [r12 + BS_FOCUSED_NODE], eax
    b cdp_dispatch_json.cfn_undef

cdp_dispatch_json.cfn_pw_bcr:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_parse_any_obj_id
    cmp w8, #0
    b.mi cdp_dispatch_json.cfn_undef
    add x2, x28, #256
    mov x0, x21
    mov w1, w8
    call cdp_find_node_rect
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_bcr_p1
    add x3, x3, :lo12:r_pw_bcr_p1
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldrsw x3, [x28, #256]
    call buf_append_i64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_bcr_p2
    add x3, x3, :lo12:r_pw_bcr_p2
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldrsw x3, [x28, #260]
    call buf_append_i64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_bcr_p3
    add x3, x3, :lo12:r_pw_bcr_p3
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldrsw x3, [x28, #264]
    call buf_append_i64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_bcr_p4
    add x3, x3, :lo12:r_pw_bcr_p4
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldrsw x3, [x28, #268]
    call buf_append_i64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_pw_bcr_p5
    add x3, x3, :lo12:r_pw_bcr_p5
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.cfn_pw_direct_txt:
    ldr x0, [x28, #8]
    ldr x1, [x28, #16]
    call cdp_parse_any_obj_id
    cmp w8, #0
    b.mi cdp_dispatch_json.cfn_undef
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w8
    mov x2, x23
    mov w3, #32767
    call dom_get_text_content
    str x8, [x28, #32]
    mov x14, #1    // force string
    str x14, [x28, #56]
    b cdp_dispatch_json.eval_reply_ok

cdp_dispatch_json.cfn_pw_count:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov x1, x23
    ldr x2, [x28, #88]
    add x3, x23, #2048
    mov w4, #1024
    call dom_query_selector_all
    mov w22, w8
cdp_dispatch_json.cfn_pw_cnt_emit:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_res_wrap_pre
    add x3, x3, :lo12:r_res_wrap_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_val_num_pre
    add x3, x3, :lo12:r_val_num_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov w3, w22
    call buf_append_u64
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_val_num_suf
    add x3, x3, :lo12:r_val_num_suf
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_res_wrap_suf
    add x3, x3, :lo12:r_res_wrap_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.cfn_pw_emit_cstr:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.eval_reply_ok:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_res_wrap_pre
    add x3, x3, :lo12:r_res_wrap_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x23
    ldr x4, [x28, #32]
    ldr w5, [x28, #56]
    call cdp_append_typed_result
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_res_wrap_suf
    add x3, x3, :lo12:r_res_wrap_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.eval_emit_doc_title:
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_res_wrap_pre
    add x3, x3, :lo12:r_res_wrap_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    ldr x3, [x21, #56]    // mov rcx, [r12 + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x21, #64]    // mov r8d, [r12 + BS_DOC + DOC_TITLE_LEN]
    mov w5, #1    // always string type for document.title
    call cdp_append_typed_result
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_res_wrap_suf
    add x3, x3, :lo12:r_res_wrap_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.eval_run_js:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov x1, x22    // code_ptr
    ldr x2, [x28, #40]    // code_len
    mov x3, x23    // out_res_buf
    mov w4, #32767    // out_res_cap
    add x5, x28, #32    // &res_len
    call js_eval
    str x8, [x28, #40]    // save js_eval status

// If JS mutated the DOM/styles, re-apply CSS & rebuild layout
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbz w14, cdp_dispatch_json.eval_reply
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov x0, x21
    call layout_build
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0

cdp_dispatch_json.eval_reply:
    ldr x8, [x28, #40]
    cmp x8, #0
    b.mi cdp_dispatch_json.eval_exc

// Success: {"id":ID(,"sessionId":...),"result":{"result":<typed RemoteObject>}}
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_res_wrap_pre
    add x3, x3, :lo12:r_res_wrap_pre
    call buf_append_cstr
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    mov x3, x23
    ldr x4, [x28, #32]
    ldr w5, [x28, #56]    // force_str (1 for legacy non-rbv Runtime.evaluate)
    call cdp_append_typed_result
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_res_wrap_suf
    add x3, x3, :lo12:r_res_wrap_suf
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.eval_exc:
// If callFunctionOn with returnByValue=false (Playwright internal probe), return generic handle
    ldr x14, [x28, #48]
    cbnz x14, cdp_dispatch_json.eval_exc_emit
    add x0, x28, #160
    ldr x1, [x28, #24]
    adrp x2, m_rt_callfn
    add x2, x2, :lo12:m_rt_callfn
    mov w3, #22
    call str_eq
    cbz x8, cdp_dispatch_json.eval_exc_emit
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_val_obj
    add x3, x3, :lo12:r_val_obj
    call buf_append_cstr
    mov x24, x8
    b cdp_dispatch_json.send_tx

cdp_dispatch_json.eval_exc_emit:
// Exception: {"id":ID(,"sessionId":...),"result":{"exceptionDetails":{"text":"..."}}}
    ldr x0, [x28, #72]
    mov x1, x24
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_eval_ex_pre
    add x3, x3, :lo12:r_eval_ex_pre
    call buf_append_cstr
    mov x3, x23
    ldr x4, [x28, #32]
    cbnz x4, cdp_dispatch_json.eval_exc_esc
    adrp x3, r_eval_def_err
    add x3, x3, :lo12:r_eval_def_err
    mov w4, #16
cdp_dispatch_json.eval_exc_esc:
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    call json_escape_append
    ldr x0, [x28, #72]
    mov x1, x8
    mov w2, #0x80000    // mov edx, CDP_TX_CAP
    adrp x3, r_eval_ex_suf
    add x3, x3, :lo12:r_eval_ex_suf
    call buf_append_cstr
    mov x24, x8

cdp_dispatch_json.send_tx:
    ldr w0, [x19, #4]    // mov edi, [rbx + CDP_CLIENT_FD]
    ldr x1, [x28, #72]
    mov x2, x24
    call ws_send_text
    cmp x8, #0
    b.pl cdp_dispatch_json.done
    mov x0, x19
    call cdp_drop_client

cdp_dispatch_json.done:
    add x28, x28, #288
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// 7. Interactive CDP Helpers (box model, mouse/key input, cookies, Playwright)
// ============================================================================

// cdp_parse_any_obj_id(rdi=params, rsi=len) -> eax = node_idx or -1
// Finds '"node-<N>' or '"res-<N>' anywhere inside params JSON.
cdp_parse_any_obj_id:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #24
    mov x19, x0
    mov x21, x1
    cbz x19, cdp_parse_any_obj_id.nf
    cbz x21, cdp_parse_any_obj_id.nf
    adrp x2, p_node_pre
    add x2, x2, :lo12:p_node_pre
    mov w3, #6
    call str_find_substr
    cmp x8, #0
    b.pl cdp_parse_any_obj_id.parse_at_6
    mov x0, x19
    mov x1, x21
    adrp x2, p_res_pre
    add x2, x2, :lo12:p_res_pre
    mov w3, #5
    call str_find_substr
    cmp x8, #0
    b.mi cdp_parse_any_obj_id.nf
    add x8, x8, #5
    b cdp_parse_any_obj_id.do_dec
cdp_parse_any_obj_id.parse_at_6:
    add x8, x8, #6
cdp_parse_any_obj_id.do_dec:
    add x0, x19, x8
    mov x1, x21
    sub x1, x1, x8
    mov x2, x28
    call dec_to_i64
    cbz x8, cdp_parse_any_obj_id.nf
    ldr w8, [x28]
    b cdp_parse_any_obj_id.ret
cdp_parse_any_obj_id.nf:
    mov w8, #-1
cdp_parse_any_obj_id.ret:
    add x28, x28, #24
    ldp x21, x19, [x28], #16
    return

// cdp_resolve_dom_param(rdi=params, rsi=len) -> eax = 0-based node_idx or -1
// Accepts nodeId (1-based), backendNodeId (1-based), or objectId ("node-<idx>").
cdp_resolve_dom_param:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #24
    mov x19, x0
    mov x21, x1
    cbz x19, cdp_resolve_dom_param.nf
    adrp x2, k_nodeId
    add x2, x2, :lo12:k_nodeId
    mov w3, #6
    call json_find_key_in_obj
    cmp x8, #0
    b.pl cdp_resolve_dom_param.from_id
    mov x0, x19
    mov x1, x21
    adrp x2, k_backendId
    add x2, x2, :lo12:k_backendId
    mov w3, #13
    call json_find_key_in_obj
    cmp x8, #0
    b.pl cdp_resolve_dom_param.from_id
    mov x0, x19
    mov x1, x21
    call cdp_parse_any_obj_id
    b cdp_resolve_dom_param.ret
cdp_resolve_dom_param.from_id:
    add x0, x19, x8
    mov x1, x21
    sub x1, x1, x8
    mov x2, x28
    call dec_to_i64
    cbz x8, cdp_resolve_dom_param.nf
    ldr w8, [x28]
    sub w8, w8, #1    // 1-based -> 0-based
    b cdp_resolve_dom_param.ret
cdp_resolve_dom_param.nf:
    mov w8, #-1
cdp_resolve_dom_param.ret:
    add x28, x28, #24
    ldp x21, x19, [x28], #16
    return

// cdp_find_node_rect(rdi=state_ptr, esi=node_idx, rdx=out_rect4) -> eax=1/0
cdp_find_node_rect:
    str wzr, [x2]
    str wzr, [x2, #4]
    str wzr, [x2, #8]
    str wzr, [x2, #12]
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // state_ptr
    mov w21, w1    // node_idx
    mov x22, x2    // out_rect4

    // cmp dword [rbx + BS_LAYOUT + LAY_ITEM_COUNT], 0
    ldr w14, [x19, #296]
    cbnz w14, cdp_find_node_rect.scan_hits
    // cmp dword [rbx + BS_DOC + DOC_NODE_COUNT], 0
    ldr w14, [x19, #32]
    cbz w14, cdp_find_node_rect.not_found
    mov x0, x19
    call layout_build

cdp_find_node_rect.scan_hits:
    ldr x4, [x19, #304]    // mov r8, [rbx + BS_LAYOUT + LAY_HITS_PTR]
    ldr w5, [x19, #312]    // mov r9d, [rbx + BS_LAYOUT + LAY_HIT_COUNT]
    cbz x4, cdp_find_node_rect.scan_items
    mov w3, #0
cdp_find_node_rect.hlp:
    cmp w3, w5
    b.hs cdp_find_node_rect.scan_items
    mov x8, x3
    lsl x8, x8, #5
    add x16, x4, x8    // cmp [r8 + rax + HIT_NODE_IDX], r12d
    ldr w14, [x16, #20]
    cmp w14, w21
    b.ne cdp_find_node_rect.hnxt
    add x16, x4, x8    // mov r10d, [r8 + rax + HIT_W]
    ldr w9, [x16, #12]
    cmp w9, #0
    b.le cdp_find_node_rect.hnxt
    add x16, x4, x8    // mov r11d, [r8 + rax + HIT_H]
    ldr w10, [x16, #16]
    cmp w10, #0
    b.le cdp_find_node_rect.hnxt
    add x16, x4, x8    // mov edx, [r8 + rax + HIT_X]
    ldr w2, [x16, #4]
    str w2, [x22]
    add x16, x4, x8    // mov edx, [r8 + rax + HIT_Y]
    ldr w2, [x16, #8]
    str w2, [x22, #4]
    str w9, [x22, #8]
    str w10, [x22, #12]
    mov w8, #1
    b cdp_find_node_rect.ret
cdp_find_node_rect.hnxt:
    add w3, w3, #1
    b cdp_find_node_rect.hlp

cdp_find_node_rect.scan_items:
    ldr x4, [x19, #288]    // mov r8, [rbx + BS_LAYOUT + LAY_ITEMS_PTR]
    ldr w5, [x19, #296]    // mov r9d, [rbx + BS_LAYOUT + LAY_ITEM_COUNT]
    cbz x4, cdp_find_node_rect.not_found
    mov w23, #0    // found = 0
    mov w3, #0
// Store min_x, min_y, max_x2, max_y2 directly in [r13 + 0..12]
cdp_find_node_rect.ilp:
    cmp w3, w5
    b.hs cdp_find_node_rect.idone
    mov x8, x3
    lsl x8, x8, #6
    add x16, x4, x8    // cmp [r8 + rax + LITEM_NODE_IDX], r12d
    ldr w14, [x16, #48]
    cmp w14, w21
    b.ne cdp_find_node_rect.inxt
    add x16, x4, x8    // mov r10d, [r8 + rax + LITEM_W]
    ldr w9, [x16, #12]
    cmp w9, #0
    b.le cdp_find_node_rect.inxt
    add x16, x4, x8    // mov r11d, [r8 + rax + LITEM_H]
    ldr w10, [x16, #16]
    cmp w10, #0
    b.le cdp_find_node_rect.inxt
    add x16, x4, x8    // mov edx, [r8 + rax + LITEM_X]
    ldr w2, [x16, #4]
    add x16, x4, x8    // mov r15d, [r8 + rax + LITEM_Y]
    ldr w24, [x16, #8]
    add w9, w9, w2
    add w10, w10, w24
    cbnz w23, cdp_find_node_rect.imerge
    str w2, [x22]
    str w24, [x22, #4]
    str w9, [x22, #8]
    str w10, [x22, #12]
    mov w23, #1
    b cdp_find_node_rect.inxt
cdp_find_node_rect.imerge:
    ldr w15, [x22]
    cmp w2, w15
    b.ge cdp_find_node_rect.im2
    str w2, [x22]
cdp_find_node_rect.im2:
    ldr w15, [x22, #4]
    cmp w24, w15
    b.ge cdp_find_node_rect.im3
    str w24, [x22, #4]
cdp_find_node_rect.im3:
    ldr w15, [x22, #8]
    cmp w9, w15
    b.le cdp_find_node_rect.im4
    str w9, [x22, #8]
cdp_find_node_rect.im4:
    ldr w15, [x22, #12]
    cmp w10, w15
    b.le cdp_find_node_rect.inxt
    str w10, [x22, #12]
cdp_find_node_rect.inxt:
    add w3, w3, #1
    b cdp_find_node_rect.ilp

cdp_find_node_rect.idone:
    cbz w23, cdp_find_node_rect.not_found
    ldr w8, [x22]
    ldr w14, [x22, #8]
    sub w14, w14, w8
    str w14, [x22, #8]
    ldr w8, [x22, #4]
    ldr w14, [x22, #12]
    sub w14, w14, w8
    str w14, [x22, #12]
    mov w8, #1
    b cdp_find_node_rect.ret
cdp_find_node_rect.not_found:
    mov w8, #0
cdp_find_node_rect.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// cdp_emit_metrics(rdi=tx, rsi=pos, rdx=cap, ecx=w, r8d=h) -> rax=new_pos
// Compact loop over r_met_p1..r_met_p13 (zero relocations, NUL-separated sequence!)
cdp_emit_metrics:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0    // tx
    mov x20, x1    // pos
    mov x21, x2    // cap
    mov w22, w3    // w
    mov w23, w4    // h
    adrp x24, r_met_p1
    add x24, x24, :lo12:r_met_p1
    mov w3, #0    // step 0..12
cdp_emit_metrics.lp:
    str x3, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x24
    call buf_append_cstr
    mov x20, x8
// Advance r15 past NUL to next contiguous string in r_met_p1..r_met_p13
    mov x0, x24
    call str_len
    add x24, x24, x8
    add x24, x24, #1
    add x28, x28, #8
    ldr x3, [x28], #8
    cmp w3, #12
    b.hs cdp_emit_metrics.done
    str x3, [x28, #-8]!
    sub x28, x28, #8
    mov w8, w22    // even step -> w
    tst w3, #0x1
    b.eq cdp_emit_metrics.put_n
    mov w8, w23    // odd step -> h
cdp_emit_metrics.put_n:
    mov x0, x19
    mov x1, x20
    mov x2, x21
    mov w3, w8
    call buf_append_u64
    mov x20, x8
    add x28, x28, #8
    ldr x3, [x28], #8
    add w3, w3, #1
    b cdp_emit_metrics.lp
cdp_emit_metrics.done:
    mov x8, x20
    add x28, x28, #8
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// cdp_emit_box_model(rdi=tx, rsi=pos, rdx=cap, rcx=quad, r8=qlen, r9=rect4) -> rax=new_pos
cdp_emit_box_model:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0    // tx
    mov x21, x2    // cap
    mov x22, x3    // quad
    mov x23, x4    // qlen
    mov x24, x5    // rect4
    mov x20, x1    // pos

    adrp x3, r_box_p1
    add x3, x3, :lo12:r_box_p1
    mov x0, x19
    mov x1, x20
    mov x2, x21
    call buf_append_cstr
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call buf_append
    adrp x3, r_box_p2
    add x3, x3, :lo12:r_box_p2
    mov x0, x19
    mov x1, x8
    mov x2, x21
    call buf_append_cstr
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call buf_append
    adrp x3, r_box_p3
    add x3, x3, :lo12:r_box_p3
    mov x0, x19
    mov x1, x8
    mov x2, x21
    call buf_append_cstr
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call buf_append
    adrp x3, r_box_p4
    add x3, x3, :lo12:r_box_p4
    mov x0, x19
    mov x1, x8
    mov x2, x21
    call buf_append_cstr
    mov x0, x19
    mov x1, x8
    mov x2, x21
    mov x3, x22
    mov x4, x23
    call buf_append
    adrp x3, r_box_p5
    add x3, x3, :lo12:r_box_p5
    mov x0, x19
    mov x1, x8
    mov x2, x21
    call buf_append_cstr
    ldrsw x3, [x24, #8]
    mov x0, x19
    mov x1, x8
    mov x2, x21
    call buf_append_i64
    adrp x3, r_box_p6
    add x3, x3, :lo12:r_box_p6
    mov x0, x19
    mov x1, x8
    mov x2, x21
    call buf_append_cstr
    ldrsw x3, [x24, #12]
    mov x0, x19
    mov x1, x8
    mov x2, x21
    call buf_append_i64
    adrp x3, r_box_p7
    add x3, x3, :lo12:r_box_p7
    mov x0, x19
    mov x1, x8
    mov x2, x21
    call buf_append_cstr

    add x28, x28, #8
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// cdp_param_str(rdi=obj, rsi=len, rdx=key, ecx=klen, r8=dst, r9d=cap) -> rax=len or -1
cdp_param_str:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0
    mov x21, x1
    mov x22, x4
    mov w23, w5
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_param_str.fail
    add x0, x19, x8
    mov x1, x21
    sub x1, x1, x8
    mov x2, x22
    mov w3, w23
    call json_parse_string
    b cdp_param_str.ret
cdp_param_str.fail:
    mov x8, #-1
cdp_param_str.ret:
    add x28, x28, #8
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// cdp_param_i64(rdi=obj, rsi=len, rdx=key, ecx=klen, r8=out_i64) -> rax=1/0
cdp_param_i64:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x4
    call json_find_key_in_obj
    cmp x8, #0
    b.mi cdp_param_i64.zero
    add x0, x19, x8
    mov x1, x21
    sub x1, x1, x8
    mov x2, x22
    call dec_to_i64
    b cdp_param_i64.ret
cdp_param_i64.zero:
    mov w8, #0
cdp_param_i64.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// cdp_fmt_quad(rdi=rect4_ptr, rsi=dst, rdx=cap) -> rax = len
// Emits "x,y,x2,y,x2,y2,x,y2"
cdp_fmt_quad:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #32    // 8 dwords: [x,y, x2,y, x2,y2, x,y2]
    mov x19, x1    // dst
    mov x21, x2    // cap
    ldr w8, [x0]    // x
    ldr w3, [x0, #4]    // y
    ldr w2, [x0, #8]
    add w2, w2, w8    // x2
    ldr w4, [x0, #12]
    add w4, w4, w3    // y2
    str w8, [x28]
    str w3, [x28, #4]
    str w2, [x28, #8]
    str w3, [x28, #12]
    str w2, [x28, #16]
    str w4, [x28, #20]
    str w8, [x28, #24]
    str w4, [x28, #28]
    mov w22, #0    // pos = 0
    mov w23, #0    // i = 0
cdp_fmt_quad.lp:
    cmp w23, #8
    b.hs cdp_fmt_quad.done
    cbz w23, cdp_fmt_quad.no_c
    mov w14, #44
    strb w14, [x19, x22]
    add x22, x22, #1
cdp_fmt_quad.no_c:
    ldrsw x3, [x28, x23, lsl #2]
    mov x0, x19
    mov x1, x22
    mov x2, x21
    call buf_append_i64
    mov x22, x8
    add w23, w23, #1
    b cdp_fmt_quad.lp
cdp_fmt_quad.done:
    mov x8, x22
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// cdp_item_hit_fallback(rdi=state_ptr, esi=x, edx=y) -> eax = node_idx or -1
cdp_item_hit_fallback:
    ldr x4, [x0, #288]    // mov r8, [rdi + BS_LAYOUT + LAY_ITEMS_PTR]
    ldr w3, [x0, #296]    // mov ecx, [rdi + BS_LAYOUT + LAY_ITEM_COUNT]
    cbz x4, cdp_item_hit_fallback.miss
    ldr w15, [x0, #1584]    // add edx, [rdi + BS_SCROLL_Y]
    add w2, w2, w15
cdp_item_hit_fallback.lp:
    subs w3, w3, #1
    b.mi cdp_item_hit_fallback.miss
    mov x8, x3
    lsl x8, x8, #6
    add x16, x4, x8    // mov r9d, [r8 + rax + LITEM_X]
    ldr w5, [x16, #4]
    cmp w1, w5
    b.lt cdp_item_hit_fallback.lp
    add x16, x4, x8    // add r9d, [r8 + rax + LITEM_W]
    ldr w15, [x16, #12]
    add w5, w5, w15
    cmp w1, w5
    b.ge cdp_item_hit_fallback.lp
    add x16, x4, x8    // mov r9d, [r8 + rax + LITEM_Y]
    ldr w5, [x16, #8]
    cmp w2, w5
    b.lt cdp_item_hit_fallback.lp
    add x16, x4, x8    // add r9d, [r8 + rax + LITEM_H]
    ldr w15, [x16, #16]
    add w5, w5, w15
    cmp w2, w5
    b.ge cdp_item_hit_fallback.lp
    add x16, x4, x8    // mov eax, [r8 + rax + LITEM_NODE_IDX]
    ldr w8, [x16, #48]
    cmp w8, #0
    b.mi cdp_item_hit_fallback.lp
    return
cdp_item_hit_fallback.miss:
    mov w8, #-1
    return

// cdp_perform_click(rdi=state_ptr, esi=node_idx, rdx=url_tmp_buf)
cdp_perform_click:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #24    // [0]=vp, [8]=vl
    mov x19, x0    // state
    mov w21, w1    // node_idx
    mov x22, x2    // url_tmp_buf

    str w21, [x19, #1588]    // mov [rbx + BS_FOCUSED_NODE], r12d
    ldr x8, [x19, #24]    // mov rax, [rbx + BS_DOC + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x8, x3    // mov r14d, [rax + rcx + NODE_TAG_ID]
    ldr w23, [x16, #4]

    cmp w23, #21    // cmp r14d, TAG_A
    b.eq cdp_perform_click.link
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.eq cdp_perform_click.btn
    cmp w23, #39    // cmp r14d, TAG_INPUT
    b.eq cdp_perform_click.inp
// Generic click
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w21
    call js_trigger_click
    b cdp_perform_click.finish

cdp_perform_click.inp:
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w21
    adrp x2, ca_type
    add x2, x2, :lo12:ca_type
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, cdp_perform_click.inp_text
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, cv_submit
    add x2, x2, :lo12:cv_submit
    mov w3, #6
    call str_eq_ci
    cbnz w8, cdp_perform_click.btn
    ldr x0, [x28]
    ldr x1, [x28, #8]
    adrp x2, cv_button
    add x2, x2, :lo12:cv_button
    mov w3, #6
    call str_eq_ci
    cbnz w8, cdp_perform_click.btn
cdp_perform_click.inp_text:
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w21
    call js_trigger_click
    b cdp_perform_click.finish

cdp_perform_click.btn:
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w21
    call js_trigger_click
    // cmp dword [rbx + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x19, #132]
    cbnz w14, cdp_perform_click.finish
    mov x0, x19
    mov w1, w21
    call browser_submit_form
    b cdp_perform_click.finish

cdp_perform_click.link:
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w21
    call js_trigger_click
    // cmp dword [rbx + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x19, #132]
    cbnz w14, cdp_perform_click.finish
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w21
    adrp x2, ca_href
    add x2, x2, :lo12:ca_href
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, cdp_perform_click.finish
    ldr x14, [x28, #8]
    cbz x14, cdp_perform_click.finish
    ldr x8, [x28]
    ldrb w14, [x8]
    cmp w14, #35
    b.eq cdp_perform_click.finish
    add x0, x19, #496    // lea rdi, [rbx + BS_CUR_URL]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    mov x3, x22
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    cmp x8, #0
    b.le cdp_perform_click.finish
    mov x0, x19
    mov x1, x22
    mov x2, x8
    call browser_navigate

cdp_perform_click.finish:
    // cmp dword [rbx + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x19, #132]
    cbz w14, cdp_perform_click.relayout
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call css_apply_document
    str wzr, [x19, #132]    // mov dword [rbx + BS_DOC + DOC_DIRTY], 0
cdp_perform_click.relayout:
    mov x0, x19
    call layout_build
    mov x0, x19
    mov w1, #0
    call layout_paint
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]
    add x28, x28, #24
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// cdp_append_input_text(rdi=state_ptr, rsi=str_ptr, rdx=str_len)
cdp_append_input_text:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // state
    mov x21, x1    // str
    mov x22, x2    // len
    ldr w23, [x19, #1588]    // mov r14d, [rbx + BS_FOCUSED_NODE]
    cmp w23, #0
    b.mi cdp_append_input_text.disp_keys
    ldr w15, [x19, #32]    // cmp r14d, [rbx + BS_DOC + DOC_NODE_COUNT]
    cmp w23, w15
    b.hs cdp_append_input_text.disp_keys

    ldr x8, [x19, #24]    // mov rax, [rbx + BS_DOC + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x24, x8, x3    // node_ptr
    ldr x0, [x24, #108]    // mov rdi, [r15 + NODE_INPUT_BUF]
    cbnz x0, cdp_append_input_text.have_buf
    mov x0, x19    // lea rdi, [rbx + BS_DOC + DOC_ARENA]
    mov w1, #256
    call arena_alloc
    cbz x8, cdp_append_input_text.disp_keys
    str x8, [x24, #108]    // mov [r15 + NODE_INPUT_BUF], rax
    str wzr, [x24, #116]    // mov dword [r15 + NODE_INPUT_LEN], 0
    mov x0, x8
cdp_append_input_text.have_buf:
    ldr w3, [x24, #116]    // mov ecx, [r15 + NODE_INPUT_LEN]
    mov w4, #0
cdp_append_input_text.clp:
    cmp x4, x22
    b.hs cdp_append_input_text.cdone
    cmp w3, #250
    b.hs cdp_append_input_text.cdone
    ldrb w14, [x21, x4]
    bfi x8, x14, #0, #8
    strb w8, [x0, x3]
    add w3, w3, #1
    add x4, x4, #1
    b cdp_append_input_text.clp
cdp_append_input_text.cdone:
    strb wzr, [x0, x3]
    str w3, [x24, #116]    // mov [r15 + NODE_INPUT_LEN], ecx
// Sync "value" attribute
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w23
    adrp x2, ca_value
    add x2, x2, :lo12:ca_value
    mov w3, #5
    ldr x4, [x24, #108]    // mov r8, [r15 + NODE_INPUT_BUF]
    ldr w5, [x24, #116]    // mov r9d, [r15 + NODE_INPUT_LEN]
    call dom_set_attr

cdp_append_input_text.disp_keys:
    mov w23, #0
cdp_append_input_text.klp:
    cmp x23, x22
    b.hs cdp_append_input_text.ret
    ldrb w1, [x21, x23]
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w2, #1
    call js_dispatch_key
    add x23, x23, #1
    b cdp_append_input_text.klp
cdp_append_input_text.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// cdp_input_backspace(rdi=state_ptr)
cdp_input_backspace:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr w8, [x19, #1588]    // mov eax, [rbx + BS_FOCUSED_NODE]
    cmp w8, #0
    b.mi cdp_input_backspace.ret
    ldr w15, [x19, #32]    // cmp eax, [rbx + BS_DOC + DOC_NODE_COUNT]
    cmp w8, w15
    b.hs cdp_input_backspace.ret
    ldr x3, [x19, #24]    // mov rcx, [rbx + BS_DOC + DOC_NODES_PTR]
    sxtw x2, w8
    lsl x2, x2, #7
    add x2, x3, x2
    ldr x4, [x2, #108]    // mov r8, [rdx + NODE_INPUT_BUF]
    cbz x4, cdp_input_backspace.ret
    ldr w5, [x2, #116]    // mov r9d, [rdx + NODE_INPUT_LEN]
    cmp w5, #0
    b.le cdp_input_backspace.ret
    sub w5, w5, #1
    str w5, [x2, #116]    // mov [rdx + NODE_INPUT_LEN], r9d
    strb wzr, [x4, x5]
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w8
    adrp x2, ca_value
    add x2, x2, :lo12:ca_value
    mov w3, #5
    call dom_set_attr
cdp_input_backspace.ret:
    ldr x19, [x28], #8
    return

// cdp_map_key_code(rdi=key_str, rsi=key_len) -> eax = uikey / ASCII or 0
cdp_map_key_code:
    cbz x1, cdp_map_key_code.zero
    cmp x1, #1
    b.ne cdp_map_key_code.special
    ldrb w8, [x0]
    return
cdp_map_key_code.special:
    cmp x1, #3
    b.ne cdp_map_key_code.k_esc
    ldrb w14, [x0]
    cmp w14, #84
    b.ne cdp_map_key_code.zero
    mov w8, #260    // mov eax, UIKEY_TAB
    return
cdp_map_key_code.k_esc:
    cmp x1, #6
    b.ne cdp_map_key_code.k_arr
    ldrb w14, [x0]
    cmp w14, #69
    b.ne cdp_map_key_code.zero
    mov w8, #259    // mov eax, UIKEY_ESCAPE
    return
cdp_map_key_code.k_arr:
    cmp x1, #7
    b.lo cdp_map_key_code.zero
    ldrb w14, [x0]
    cmp w14, #65
    b.ne cdp_map_key_code.zero
    ldrb w8, [x0, #5]
    and w14, w8, #0xff
    cmp w14, #85
    b.eq cdp_map_key_code.ku
    and w14, w8, #0xff
    cmp w14, #68
    b.eq cdp_map_key_code.kd
    and w14, w8, #0xff
    cmp w14, #76
    b.eq cdp_map_key_code.kl
    and w14, w8, #0xff
    cmp w14, #82
    b.eq cdp_map_key_code.kr
cdp_map_key_code.zero:
    mov w8, #0
    return
cdp_map_key_code.ku:
    mov w8, #261    // mov eax, UIKEY_UP
    return
cdp_map_key_code.kd:
    mov w8, #262    // mov eax, UIKEY_DOWN
    return
cdp_map_key_code.kl:
    mov w8, #263    // mov eax, UIKEY_LEFT
    return
cdp_map_key_code.kr:
    mov w8, #264    // mov eax, UIKEY_RIGHT
    return

// cdp_set_one_cookie(rdi=state_ptr, rsi=obj_ptr, rdx=obj_len, rcx=scratch_4kb)
// Parses {name, value, domain, url, path, secure, httpOnly} -> http_cookie_set_cdp
cdp_set_one_cookie:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1104    // sub rsp, URL_SIZE + 16  ; parsed URL scratch
    mov x19, x0    // state
    mov x21, x1    // obj
    mov x22, x2    // obj_len
    mov x23, x3    // scratch: +0=name(256), +256=val(512), +768=dom(256), +1024=path(256), +1280=url(1024)
    strb wzr, [x23]
    strb wzr, [x23, #256]
    strb wzr, [x23, #768]
    mov w14, #47    // "/" + NUL
    strh w14, [x23, #1024]
    mov w24, #0    // flags = 0

// name
    mov x0, x21
    mov x1, x22
    adrp x2, k_name
    add x2, x2, :lo12:k_name
    mov w3, #4
    mov x4, x23
    mov w5, #255
    call cdp_param_str
    cmp x8, #0
    b.le cdp_set_one_cookie.done

// value
    mov x0, x21
    mov x1, x22
    adrp x2, k_value
    add x2, x2, :lo12:k_value
    mov w3, #5
    add x4, x23, #256
    mov w5, #511
    call cdp_param_str

cdp_set_one_cookie.chk_dom:
    mov x0, x21
    mov x1, x22
    adrp x2, k_domain
    add x2, x2, :lo12:k_domain
    mov w3, #6
    add x4, x23, #768
    mov w5, #255
    call cdp_param_str
    cmp x8, #0
    b.gt cdp_set_one_cookie.chk_path

cdp_set_one_cookie.chk_url:
    mov x0, x21
    mov x1, x22
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    add x4, x23, #1280
    mov w5, #1023
    call cdp_param_str
    cmp x8, #0
    b.le cdp_set_one_cookie.def_host
    add x0, x23, #1280
    mov x1, x8
    mov x2, x28
    call url_parse
    cmp x8, #0
    b.mi cdp_set_one_cookie.def_host
    ldr w14, [x28, #8]    // cmp dword [rsp + URL_HOST_LEN], 0
    cmp w14, #0
    b.le cdp_set_one_cookie.def_host
    add x0, x23, #768
    add x1, x28, #16    // lea rsi, [rsp + URL_HOST]
    ldr w2, [x28, #8]    // mov edx, [rsp + URL_HOST_LEN]
    cmp w2, #255
    b.ls cdp_set_one_cookie.cp_uh
    mov w2, #255
cdp_set_one_cookie.cp_uh:
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x16, x23, x2
    strb wzr, [x16, #768]
    b cdp_set_one_cookie.chk_path

cdp_set_one_cookie.def_host:
    ldr w2, [x19, #504]    // mov edx, [rbx + BS_CUR_URL + URL_HOST_LEN]
    cmp w2, #0
    b.le cdp_set_one_cookie.done
    cmp w2, #255
    b.ls cdp_set_one_cookie.cp_ch
    mov w2, #255
cdp_set_one_cookie.cp_ch:
    str x2, [x28, #-8]!
    add x0, x23, #768
    add x1, x19, #512    // lea rsi, [rbx + BS_CUR_URL + URL_HOST]
    call mem_copy
    ldr x2, [x28], #8
    add x16, x23, x2
    strb wzr, [x16, #768]

cdp_set_one_cookie.chk_path:
    mov x0, x21
    mov x1, x22
    adrp x2, k_path
    add x2, x2, :lo12:k_path
    mov w3, #4
    add x4, x23, #1024
    mov w5, #255
    call cdp_param_str

cdp_set_one_cookie.chk_flags:
    mov x0, x21
    mov x1, x22
    adrp x2, k_secure
    add x2, x2, :lo12:k_secure
    mov w3, #6
    call cdp_json_bool_true
    cbz w8, cdp_set_one_cookie.chk_ho
    orr w24, w24, #0x1
cdp_set_one_cookie.chk_ho:
    mov x0, x21
    mov x1, x22
    adrp x2, k_httpOnly
    add x2, x2, :lo12:k_httpOnly
    mov w3, #8
    call cdp_json_bool_true
    cbz w8, cdp_set_one_cookie.call_set
    orr w24, w24, #0x2

cdp_set_one_cookie.call_set:
    add x0, x23, #768    // domain
    add x1, x23, #1024    // path
    mov x2, x23    // name
    add x3, x23, #256    // val
    mov w4, w24    // flags
    call http_cookie_set_cdp

cdp_set_one_cookie.done:
    add x28, x28, #1104    // add rsp, URL_SIZE + 16
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// cdp_extract_pw_selector(rdi=buf, rsi=len, rdx=dst, ecx=cap) -> rax = len
// Extracts Playwright serialized CSS selector ("source","..." or "source":"...") from raw fn decl.
cdp_extract_pw_selector:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, w3
    cbz x19, cdp_extract_pw_selector.zero
    cbz x21, cdp_extract_pw_selector.zero

    adrp x2, p_src_comma
    add x2, x2, :lo12:p_src_comma
    mov w3, #10    // '"source","'
    call str_find_substr
    cmp x8, #0
    b.pl cdp_extract_pw_selector.at_9
    mov x0, x19
    mov x1, x21
    adrp x2, p_src_colon
    add x2, x2, :lo12:p_src_colon
    mov w3, #10    // '"source":"'
    call str_find_substr
    cmp x8, #0
    b.mi cdp_extract_pw_selector.zero
cdp_extract_pw_selector.at_9:
    add x8, x8, #9    // point at opening '"'
    add x0, x19, x8
    mov x1, x21
    sub x1, x1, x8
    mov x2, x22
    mov w3, w23
    call json_parse_string
    cmp x8, #0
    b.mi cdp_extract_pw_selector.zero
    b cdp_extract_pw_selector.ret
cdp_extract_pw_selector.zero:
    mov w8, #0
cdp_extract_pw_selector.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

