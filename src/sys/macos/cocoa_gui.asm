; src/sys/macos/cocoa_gui.asm - Native macOS AppKit / CoreGraphics Display Backend
; 100% Pure x86-64 NASM Assembly (nasm -f macho64 -Iinclude/), zero C/ObjC source files.
;
; Speaks directly to Objective-C runtime (_objc_getClass, _sel_registerName,
; _objc_msgSend, _objc_msgSend_stret, _objc_autoreleasePoolPush/Pop), AppKit
; (NSApplication, NSWindow, NSView, NSEvent, CALayer), Foundation (NSString, NSDate),
; and CoreGraphics (CGColorSpaceCreateDeviceRGB, CGDataProviderCreateWithData,
; CGImageCreate, CGBitmapContextCreate, CGContextDrawImage, CGBitmapContextCreateImage)
; to present Assemblium's 32-bit BGRA software framebuffer at 60 FPS on macOS x64/Rosetta 2.
;
; Headless modes NEVER invoke x11_connect, so AppKit is never initialized in CI/CLI.
;
; Exports:
;   x11_connect, x11_set_title, x11_present, x11_poll_event, x11_close
;   wl_is_available (returns 0), wl_connect, wl_set_title, wl_present, wl_poll_event, wl_close

default rel

%include "syscall.inc"
%include "abi.inc"

; ============================================================================
; External Apple Framework Symbols (AppKit, CoreGraphics, Foundation, libobjc)
; ============================================================================
extern _objc_getClass
extern _sel_registerName
extern _objc_msgSend
extern _objc_msgSend_stret
extern _objc_autoreleasePoolPush
extern _objc_autoreleasePoolPop

extern _CGColorSpaceCreateDeviceRGB
extern _CGColorSpaceRelease
extern _CGDataProviderCreateWithData
extern _CGDataProviderRelease
extern _CGImageCreate
extern _CGImageRelease
extern _CGBitmapContextCreate
extern _CGBitmapContextCreateImage
extern _CGContextDrawImage
extern _CGContextRelease

extern sys_poll
extern mem_zero

; ============================================================================
; AppKit / CoreGraphics Constants
; ============================================================================
; NSWindowStyleMask: Titled(1) | Closable(2) | Miniaturizable(4) | Resizable(8)
%define NS_WIN_STYLE_MASK       15
%define NS_BACKING_BUFFERED     2
%define NS_APP_POLICY_REGULAR   0
%define NS_EVENT_MASK_ANY       -1

; NSEventType values
%define NS_EV_LEFT_MOUSE_DOWN   1
%define NS_EV_MOUSE_MOVED       5
%define NS_EV_LEFT_MOUSE_DRAG   6
%define NS_EV_KEY_DOWN          10
%define NS_EV_SCROLL_WHEEL      22

; NSEventModifierFlags
%define NS_MOD_SHIFT            0x00020000
%define NS_MOD_CTRL             0x00040000
%define NS_MOD_OPTION           0x00080000
%define NS_MOD_COMMAND          0x00100000

; CoreGraphics BGRA8888 (0xAARRGGBB little-endian):
; kCGImageAlphaNoneSkipFirst (6) | kCGBitmapByteOrder32Little (0x2000)
%define CG_BITMAP_INFO_BGRA     0x2006

; ============================================================================
; Read-Only Objective-C Class & Selector Names
; ============================================================================
section .rodata

cls_NSApplication:      db "NSApplication", 0
cls_NSWindow:           db "NSWindow", 0
cls_NSString:           db "NSString", 0
cls_NSDate:             db "NSDate", 0

sel_sharedApplication:  db "sharedApplication", 0
sel_setActPolicy:       db "setActivationPolicy:", 0
sel_finishLaunching:    db "finishLaunching", 0
sel_activateIgnoring:   db "activateIgnoringOtherApps:", 0
sel_alloc:              db "alloc", 0
sel_initWithRect:       db "initWithContentRect:styleMask:backing:defer:", 0
sel_setTitle:           db "setTitle:", 0
sel_center:             db "center", 0
sel_makeKeyAndOrder:    db "makeKeyAndOrderFront:", 0
sel_setAcceptsMouse:    db "setAcceptsMouseMovedEvents:", 0
sel_setReleasedClose:   db "setReleasedWhenClosed:", 0
sel_contentView:        db "contentView", 0
sel_setWantsLayer:      db "setWantsLayer:", 0
sel_layer:              db "layer", 0
sel_setContents:        db "setContents:", 0
sel_setNeedsDisplay:    db "setNeedsDisplay", 0
sel_bounds:             db "bounds", 0
sel_isVisible:          db "isVisible", 0
sel_close:              db "close", 0
sel_strWithUTF8:        db "stringWithUTF8String:", 0
sel_retain:             db "retain", 0
sel_UTF8String:         db "UTF8String", 0
sel_distantPast:        db "distantPast", 0
sel_dateWithInterval:   db "dateWithTimeIntervalSinceNow:", 0
sel_nextEvent:          db "nextEventMatchingMask:untilDate:inMode:dequeue:", 0
sel_sendEvent:          db "sendEvent:", 0
sel_updateWindows:      db "updateWindows", 0
sel_type:               db "type", 0
sel_locationInWindow:   db "locationInWindow", 0
sel_scrollingDeltaY:    db "scrollingDeltaY", 0
sel_modifierFlags:      db "modifierFlags", 0
sel_keyCode:            db "keyCode", 0
sel_characters:         db "characters", 0

str_default_title:      db "Assemblium", 0
str_runloop_mode:       db "kCFRunLoopDefaultMode", 0

align 8
dbl_1000:               dq 1000.0
dbl_zero:               dq 0.0
dbl_100:                dq 100.0

; ============================================================================
; BSS State (Cocoa Objects & Cached Selectors)
; ============================================================================
section .bss
alignb 8
g_cocoa_ready:          resd 1
g_cocoa_w:              resd 1
g_cocoa_h:              resd 1
g_cocoa_pad:            resd 1

g_ns_app:               resq 1
g_ns_win:               resq 1
g_ns_view:              resq 1
g_cg_cs:                resq 1
g_ns_runloop_mode:      resq 1

g_cls_nsstring:         resq 1
g_cls_nsdate:           resq 1

g_sel_str_utf8:         resq 1
g_sel_utf8_str:         resq 1
g_sel_set_title:        resq 1
g_sel_layer:            resq 1
g_sel_set_contents:     resq 1
g_sel_set_needs_disp:   resq 1
g_sel_bounds:           resq 1
g_sel_is_visible:       resq 1
g_sel_close:            resq 1
g_sel_distant_past:     resq 1
g_sel_date_interval:    resq 1
g_sel_next_event:       resq 1
g_sel_send_event:       resq 1
g_sel_update_windows:   resq 1
g_sel_type:             resq 1
g_sel_loc_in_win:       resq 1
g_sel_scroll_dy:        resq 1
g_sel_mod_flags:        resq 1
g_sel_key_code:         resq 1
g_sel_characters:       resq 1

section .text

; ============================================================================
; Public Exports
; ============================================================================
global x11_connect, x11_set_title, x11_present, x11_poll_event, x11_close
global wl_is_available, wl_connect, wl_set_title, wl_present, wl_poll_event, wl_close

; ============================================================================
; Wayland Stubs (macOS always routes through Cocoa via x11_* backend)
; ============================================================================
wl_is_available:
    xor eax, eax
    ret

wl_connect:
    mov rax, -1
    ret

wl_set_title:
    ret

wl_present:
    mov rax, -1
    ret

wl_poll_event:
    mov rax, -1
    ret

wl_close:
    ret

; ============================================================================
; x11_connect(rdi=x11_ptr, esi=width, edx=height, rcx=envp) -> rax (0 ok, -1 err)
; Initializes NSApplication + NSWindow + layer-backed contentView + CGColorSpace.
; ============================================================================
x11_connect:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    and rsp, -16
    sub rsp, 64

    mov rbx, rdi                ; x11_ptr
    mov r12d, esi               ; width
    mov r13d, edx               ; height

    ; Zero X11State and populate basic fields
    mov rdi, rbx
    mov esi, X11_SIZE
    call mem_zero
    mov dword [rbx + X11_FD], -1

    test r12d, r12d
    jg .w_ok
    mov r12d, ASSEMBLIUM_DEFAULT_W
.w_ok:
    test r13d, r13d
    jg .h_ok
    mov r13d, ASSEMBLIUM_DEFAULT_H
.h_ok:
    mov [rbx + X11_WIDTH], r12d
    mov [rbx + X11_HEIGHT], r13d
    mov [rel g_cocoa_w], r12d
    mov [rel g_cocoa_h], r13d

    call _objc_autoreleasePoolPush
    mov r14, rax                ; pool

    ; Cache frequently used classes & selectors
    lea rdi, [rel cls_NSString]
    call _objc_getClass
    mov [rel g_cls_nsstring], rax

    lea rdi, [rel cls_NSDate]
    call _objc_getClass
    mov [rel g_cls_nsdate], rax

    lea rdi, [rel sel_strWithUTF8]
    call _sel_registerName
    mov [rel g_sel_str_utf8], rax

    lea rdi, [rel sel_UTF8String]
    call _sel_registerName
    mov [rel g_sel_utf8_str], rax

    lea rdi, [rel sel_setTitle]
    call _sel_registerName
    mov [rel g_sel_set_title], rax

    lea rdi, [rel sel_layer]
    call _sel_registerName
    mov [rel g_sel_layer], rax

    lea rdi, [rel sel_setContents]
    call _sel_registerName
    mov [rel g_sel_set_contents], rax

    lea rdi, [rel sel_setNeedsDisplay]
    call _sel_registerName
    mov [rel g_sel_set_needs_disp], rax

    lea rdi, [rel sel_bounds]
    call _sel_registerName
    mov [rel g_sel_bounds], rax

    lea rdi, [rel sel_isVisible]
    call _sel_registerName
    mov [rel g_sel_is_visible], rax

    lea rdi, [rel sel_close]
    call _sel_registerName
    mov [rel g_sel_close], rax

    lea rdi, [rel sel_distantPast]
    call _sel_registerName
    mov [rel g_sel_distant_past], rax

    lea rdi, [rel sel_dateWithInterval]
    call _sel_registerName
    mov [rel g_sel_date_interval], rax

    lea rdi, [rel sel_nextEvent]
    call _sel_registerName
    mov [rel g_sel_next_event], rax

    lea rdi, [rel sel_sendEvent]
    call _sel_registerName
    mov [rel g_sel_send_event], rax

    lea rdi, [rel sel_updateWindows]
    call _sel_registerName
    mov [rel g_sel_update_windows], rax

    lea rdi, [rel sel_type]
    call _sel_registerName
    mov [rel g_sel_type], rax

    lea rdi, [rel sel_locationInWindow]
    call _sel_registerName
    mov [rel g_sel_loc_in_win], rax

    lea rdi, [rel sel_scrollingDeltaY]
    call _sel_registerName
    mov [rel g_sel_scroll_dy], rax

    lea rdi, [rel sel_modifierFlags]
    call _sel_registerName
    mov [rel g_sel_mod_flags], rax

    lea rdi, [rel sel_keyCode]
    call _sel_registerName
    mov [rel g_sel_key_code], rax

    lea rdi, [rel sel_characters]
    call _sel_registerName
    mov [rel g_sel_characters], rax

    ; 1. app = [NSApplication sharedApplication]
    lea rdi, [rel cls_NSApplication]
    call _objc_getClass
    test rax, rax
    jz .fail
    mov [rsp + 48], rax
    lea rdi, [rel sel_sharedApplication]
    call _sel_registerName
    mov rdi, [rsp + 48]
    mov rsi, rax
    call _objc_msgSend
    test rax, rax
    jz .fail
    mov [rel g_ns_app], rax

    ; [app setActivationPolicy:NSApplicationActivationPolicyRegular (0)]
    lea rdi, [rel sel_setActPolicy]
    call _sel_registerName
    mov rdi, [rel g_ns_app]
    mov rsi, rax
    mov edx, NS_APP_POLICY_REGULAR
    call _objc_msgSend

    ; [app finishLaunching]
    lea rdi, [rel sel_finishLaunching]
    call _sel_registerName
    mov rdi, [rel g_ns_app]
    mov rsi, rax
    call _objc_msgSend

    ; 2. win = [[NSWindow alloc] initWithContentRect:{100,100,w,h}
    ;           styleMask:15 backing:2 defer:NO]
    lea rdi, [rel cls_NSWindow]
    call _objc_getClass
    test rax, rax
    jz .fail
    mov [rsp + 48], rax
    lea rdi, [rel sel_alloc]
    call _sel_registerName
    mov rdi, [rsp + 48]
    mov rsi, rax
    call _objc_msgSend
    test rax, rax
    jz .fail
    mov [rsp + 48], rax         ; allocated NSWindow

    lea rdi, [rel sel_initWithRect]
    call _sel_registerName
    mov rsi, rax                ; sel

    ; Pass 32-byte NSRect by value on stack [rsp + 0..31] (SysV AMD64 MEMORY class)
    movsd xmm0, [rel dbl_100]
    movsd [rsp + 0], xmm0       ; origin.x = 100.0
    movsd [rsp + 8], xmm0       ; origin.y = 100.0
    cvtsi2sd xmm1, r12d
    movsd [rsp + 16], xmm1      ; size.width = (double)w
    cvtsi2sd xmm2, r13d
    movsd [rsp + 24], xmm2      ; size.height = (double)h

    mov rdi, [rsp + 48]         ; self
    mov edx, NS_WIN_STYLE_MASK  ; styleMask = 15
    mov ecx, NS_BACKING_BUFFERED ; backing = 2
    xor r8d, r8d                ; defer = NO
    call _objc_msgSend
    test rax, rax
    jz .fail
    mov [rel g_ns_win], rax

    ; [win setReleasedWhenClosed:NO]
    lea rdi, [rel sel_setReleasedClose]
    call _sel_registerName
    mov rdi, [rel g_ns_win]
    mov rsi, rax
    xor edx, edx
    call _objc_msgSend

    ; [win setAcceptsMouseMovedEvents:YES]
    lea rdi, [rel sel_setAcceptsMouse]
    call _sel_registerName
    mov rdi, [rel g_ns_win]
    mov rsi, rax
    mov edx, 1
    call _objc_msgSend

    ; [win center]
    lea rdi, [rel sel_center]
    call _sel_registerName
    mov rdi, [rel g_ns_win]
    mov rsi, rax
    call _objc_msgSend

    ; contentView = [win contentView]; [contentView setWantsLayer:YES]
    lea rdi, [rel sel_contentView]
    call _sel_registerName
    mov rdi, [rel g_ns_win]
    mov rsi, rax
    call _objc_msgSend
    test rax, rax
    jz .fail
    mov [rel g_ns_view], rax

    lea rdi, [rel sel_setWantsLayer]
    call _sel_registerName
    mov rdi, [rel g_ns_view]
    mov rsi, rax
    mov edx, 1
    call _objc_msgSend

    ; Set default title "Assemblium"
    mov rdi, [rel g_cls_nsstring]
    mov rsi, [rel g_sel_str_utf8]
    lea rdx, [rel str_default_title]
    call _objc_msgSend
    test rax, rax
    jz .skip_title
    mov rdi, [rel g_ns_win]
    mov rsi, [rel g_sel_set_title]
    mov rdx, rax
    call _objc_msgSend
.skip_title:

    ; [win makeKeyAndOrderFront:nil]
    lea rdi, [rel sel_makeKeyAndOrder]
    call _sel_registerName
    mov rdi, [rel g_ns_win]
    mov rsi, rax
    xor edx, edx
    call _objc_msgSend

    ; [app activateIgnoringOtherApps:YES]
    lea rdi, [rel sel_activateIgnoring]
    call _sel_registerName
    mov rdi, [rel g_ns_app]
    mov rsi, rax
    mov edx, 1
    call _objc_msgSend

    ; Create persistent DeviceRGB CGColorSpace for BGRA frame blits
    call _CGColorSpaceCreateDeviceRGB
    test rax, rax
    jz .fail
    mov [rel g_cg_cs], rax

    ; Cache retained NSString @"kCFRunLoopDefaultMode" (zero external data relocs)
    mov rdi, [rel g_cls_nsstring]
    mov rsi, [rel g_sel_str_utf8]
    lea rdx, [rel str_runloop_mode]
    call _objc_msgSend
    test rax, rax
    jz .fail
    mov [rsp + 48], rax
    lea rdi, [rel sel_retain]
    call _sel_registerName
    mov rdi, [rsp + 48]
    mov rsi, rax
    call _objc_msgSend
    mov [rel g_ns_runloop_mode], rax

    mov dword [rbx + X11_FD], 1
    mov dword [rel g_cocoa_ready], 1

    mov rdi, r14
    call _objc_autoreleasePoolPop
    xor eax, eax
    jmp .done

.fail:
    mov rdi, r14
    call _objc_autoreleasePoolPop
    mov rax, -1
.done:
    lea rsp, [rbp - 32]
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; x11_set_title(rdi=x11_ptr, rsi=title_ptr, rdx=title_len)
; ============================================================================
x11_set_title:
    cmp dword [rel g_cocoa_ready], 0
    je .ret_fast
    test rsi, rsi
    jz .ret_fast
    test rdx, rdx
    jz .ret_fast

    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16
    sub rsp, 288

    ; Copy NUL-terminated UTF-8 title (capped at 255 bytes)
    mov rcx, rdx
    cmp rcx, 255
    jbe .len_ok
    mov rcx, 255
.len_ok:
    xor eax, eax
.cp:
    cmp rax, rcx
    jae .cp_done
    mov dl, [rsi + rax]
    mov [rsp + rax], dl
    inc rax
    jmp .cp
.cp_done:
    mov byte [rsp + rcx], 0

    call _objc_autoreleasePoolPush
    mov rbx, rax

    mov rdi, [rel g_cls_nsstring]
    mov rsi, [rel g_sel_str_utf8]
    mov rdx, rsp
    call _objc_msgSend
    test rax, rax
    jz .pop_pool

    mov rdi, [rel g_ns_win]
    mov rsi, [rel g_sel_set_title]
    mov rdx, rax
    call _objc_msgSend

.pop_pool:
    mov rdi, rbx
    call _objc_autoreleasePoolPop
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
.ret_fast:
    ret

; ============================================================================
; x11_present(rdi=x11_ptr, rsi=fb_ptr) -> rax (0 ok, -1 err)
; Wraps FB_PIXELS via CGDataProviderCreateWithData + CGImageCreate, renders via
; CGContextDrawImage into a CGBitmapContext snapshot, and assigns CALayer.contents.
; ============================================================================
x11_present:
    cmp dword [rel g_cocoa_ready], 0
    je .err_fast
    test rsi, rsi
    jz .err_fast
    cmp qword [rsi + FB_PIXELS], 0
    je .err_fast

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    and rsp, -16
    sub rsp, 96                 ; [rsp+0..39]=call args, [rsp+48..87]=locals

    mov rbx, rsi                ; fb_ptr
    mov r12d, [rbx + FB_WIDTH]
    mov r13d, [rbx + FB_HEIGHT]
    test r12d, r12d
    jle .ok_early
    test r13d, r13d
    jle .ok_early

    call _objc_autoreleasePoolPush
    mov [rsp + 48], rax         ; pool

    ; 1. CGDataProviderCreateWithData(NULL, pixels, stride * h, NULL)
    mov eax, [rbx + FB_STRIDE]
    imul rax, r13               ; total bytes
    xor edi, edi
    mov rsi, [rbx + FB_PIXELS]
    mov rdx, rax
    xor ecx, ecx
    call _CGDataProviderCreateWithData
    test rax, rax
    jz .fail_pool
    mov r14, rax                ; provider

    ; 2. CGImageCreate(w, h, 8, 32, stride, cs, 0x2006, provider, NULL, 0, 0)
    mov edi, r12d               ; width
    mov esi, r13d               ; height
    mov edx, 8                  ; bitsPerComponent
    mov ecx, 32                 ; bitsPerPixel
    mov r8d, [rbx + FB_STRIDE]  ; bytesPerRow
    mov r9, [rel g_cg_cs]       ; colorspace
    mov qword [rsp + 0], CG_BITMAP_INFO_BGRA
    mov [rsp + 8], r14          ; provider
    mov qword [rsp + 16], 0     ; decode
    mov qword [rsp + 24], 0     ; shouldInterpolate
    mov qword [rsp + 32], 0     ; intent
    call _CGImageCreate
    mov r15, rax                ; src_img

    ; Release provider (retained by src_img)
    mov rdi, r14
    call _CGDataProviderRelease

    test r15, r15
    jz .fail_pool

    ; 3. CGBitmapContextCreate(NULL, w, h, 8, stride, cs, 0x2006)
    xor edi, edi                ; NULL -> CoreGraphics allocates safe snapshot buffer
    mov esi, r12d
    mov edx, r13d
    mov ecx, 8
    mov r8d, [rbx + FB_STRIDE]
    mov r9, [rel g_cg_cs]
    mov qword [rsp + 0], CG_BITMAP_INFO_BGRA
    call _CGBitmapContextCreate
    mov [rsp + 56], rax         ; cg_ctx
    test rax, rax
    jz .direct_layer

    ; 4. CGContextDrawImage(cg_ctx, CGRect{0,0,w,h}, src_img)
    movsd xmm0, [rel dbl_zero]
    movsd [rsp + 0], xmm0
    movsd [rsp + 8], xmm0
    cvtsi2sd xmm1, r12d
    movsd [rsp + 16], xmm1
    cvtsi2sd xmm2, r13d
    movsd [rsp + 24], xmm2
    mov rdi, [rsp + 56]         ; CGContextRef
    mov rsi, r15                ; CGImageRef
    call _CGContextDrawImage

    ; 5. out_img = CGBitmapContextCreateImage(cg_ctx)
    mov rdi, [rsp + 56]
    call _CGBitmapContextCreateImage
    mov [rsp + 64], rax         ; out_img

    mov rdi, [rsp + 56]
    call _CGContextRelease
    mov rdi, r15
    call _CGImageRelease

    mov r15, [rsp + 64]
    test r15, r15
    jz .fail_pool

.direct_layer:
    ; 6. layer = [contentView layer]; [layer setContents:out_img]; [layer setNeedsDisplay]
    mov rdi, [rel g_ns_view]
    mov rsi, [rel g_sel_layer]
    call _objc_msgSend
    test rax, rax
    jz .rel_img
    mov [rsp + 72], rax         ; layer

    mov rdi, rax
    mov rsi, [rel g_sel_set_contents]
    mov rdx, r15
    call _objc_msgSend

    mov rdi, [rsp + 72]
    mov rsi, [rel g_sel_set_needs_disp]
    call _objc_msgSend

.rel_img:
    mov rdi, r15
    call _CGImageRelease

    mov rdi, [rel g_ns_app]
    mov rsi, [rel g_sel_update_windows]
    call _objc_msgSend

    mov rdi, [rsp + 48]
    call _objc_autoreleasePoolPop
.ok_early:
    xor eax, eax
    jmp .done

.fail_pool:
    mov rdi, [rsp + 48]
    call _objc_autoreleasePoolPop
    mov rax, -1
.done:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.err_fast:
    mov rax, -1
    ret

; ============================================================================
; x11_poll_event(rdi=x11_ptr, esi=extra_fd, edx=timeout_ms, rcx=out_ev_ptr) -> rax
; Returns: 1 = UI event in out_ev_ptr, 2 = extra_fd readable, 0 = timeout, -1 = err
; ============================================================================
x11_poll_event:
    cmp dword [rel g_cocoa_ready], 0
    je .err_fast

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    and rsp, -16
    sub rsp, 96                 ; [rsp+0..31]=NSRect, [rsp+32..39]=pollfd, [rsp+48]=pool

    mov rbx, rdi                ; x11_ptr
    mov r12d, esi               ; extra_fd
    mov r13d, edx               ; timeout_ms
    mov r14, rcx                ; out_ev_ptr

    ; Zero output UI event struct
    mov rdi, r14
    mov esi, EV_SIZE
    call mem_zero

    ; 1. Non-blocking poll on extra_fd (CDP server socket) if active
    test r12d, r12d
    js .no_extra
    mov [rsp + 32], r12d
    mov word [rsp + 36], POLLIN
    mov word [rsp + 38], 0
    lea rdi, [rsp + 32]
    mov esi, 1
    xor edx, edx
    call sys_poll
    test rax, rax
    jle .no_extra
    mov eax, 2
    jmp .done_no_pool
.no_extra:

    call _objc_autoreleasePoolPush
    mov [rsp + 48], rax         ; pool

    ; 2. Check if user closed the window ([win isVisible] == 0)
    mov rdi, [rel g_ns_win]
    mov rsi, [rel g_sel_is_visible]
    call _objc_msgSend
    test al, al
    jnz .chk_resize
    mov dword [r14 + EV_TYPE], EV_CLOSE
    mov eax, 1
    jmp .done_pop

.chk_resize:
    ; 3. Check contentView bounds for window resize (_objc_msgSend_stret for NSRect)
    lea rdi, [rsp + 0]          ; hidden NSRect* return pointer
    mov rsi, [rel g_ns_view]
    mov rdx, [rel g_sel_bounds]
    call _objc_msgSend_stret
    cvttsd2si eax, [rsp + 16]   ; width
    cvttsd2si ecx, [rsp + 24]   ; height
    cmp eax, 64
    jl .pump_event
    cmp ecx, 64
    jl .pump_event
    cmp eax, [rel g_cocoa_w]
    jne .emit_resize
    cmp ecx, [rel g_cocoa_h]
    je .pump_event
.emit_resize:
    mov [rel g_cocoa_w], eax
    mov [rel g_cocoa_h], ecx
    mov [rbx + X11_WIDTH], eax
    mov [rbx + X11_HEIGHT], ecx
    mov dword [r14 + EV_TYPE], EV_RESIZE
    mov [r14 + EV_W], eax
    mov [r14 + EV_H], ecx
    mov eax, 1
    jmp .done_pop

.pump_event:
    ; 4. Build untilDate from timeout_ms
    test r13d, r13d
    jle .use_distant_past
    ; Cap wait to 16ms when extra_fd is active so CDP stays responsive
    test r12d, r12d
    js .calc_date
    cmp r13d, 16
    jle .calc_date
    mov r13d, 16
.calc_date:
    cvtsi2sd xmm0, r13d
    divsd xmm0, [rel dbl_1000]
    mov rdi, [rel g_cls_nsdate]
    mov rsi, [rel g_sel_date_interval]
    call _objc_msgSend
    jmp .got_date
.use_distant_past:
    mov rdi, [rel g_cls_nsdate]
    mov rsi, [rel g_sel_distant_past]
    call _objc_msgSend
.got_date:
    mov rcx, rax                ; untilDate

    ; 5. ev = [NSApp nextEventMatchingMask:ANY untilDate:date inMode:NSDefaultRunLoopMode dequeue:YES]
    mov rdi, [rel g_ns_app]
    mov rsi, [rel g_sel_next_event]
    mov rdx, NS_EVENT_MASK_ANY
    mov r8, [rel g_ns_runloop_mode]
    mov r9d, 1                  ; dequeue = YES
    call _objc_msgSend
    test rax, rax
    jz .timeout
    mov r15, rax                ; NSEvent*

    ; Classify event type
    mov rdi, r15
    mov rsi, [rel g_sel_type]
    call _objc_msgSend

    cmp rax, NS_EV_LEFT_MOUSE_DOWN
    je .ev_mouse_down
    cmp rax, NS_EV_MOUSE_MOVED
    je .ev_mouse_move
    cmp rax, NS_EV_LEFT_MOUSE_DRAG
    je .ev_mouse_move
    cmp rax, NS_EV_SCROLL_WHEEL
    je .ev_scroll
    cmp rax, NS_EV_KEY_DOWN
    je .ev_key_down

    ; Forward unhandled AppKit event (window drag, resize, menu, close button)
    mov rdi, [rel g_ns_app]
    mov rsi, [rel g_sel_send_event]
    mov rdx, r15
    call _objc_msgSend
    xor eax, eax
    jmp .done_pop

.ev_mouse_down:
    mov rdi, r15
    mov rsi, [rel g_sel_loc_in_win]
    call _objc_msgSend          ; xmm0 = x, xmm1 = y (bottom-left origin)
    cvttsd2si eax, xmm0
    cvttsd2si ecx, xmm1
    mov edx, [rel g_cocoa_h]
    sub edx, ecx                ; flip to top-left origin
    mov dword [r14 + EV_TYPE], EV_MOUSE_DOWN
    mov [r14 + EV_X], eax
    mov [r14 + EV_Y], edx
    mov dword [r14 + EV_BUTTON], 1
    ; Forward to AppKit so window focus & titlebar clicks work
    mov rdi, [rel g_ns_app]
    mov rsi, [rel g_sel_send_event]
    mov rdx, r15
    call _objc_msgSend
    mov eax, 1
    jmp .done_pop

.ev_mouse_move:
    mov rdi, r15
    mov rsi, [rel g_sel_loc_in_win]
    call _objc_msgSend
    cvttsd2si eax, xmm0
    cvttsd2si ecx, xmm1
    mov edx, [rel g_cocoa_h]
    sub edx, ecx
    mov dword [r14 + EV_TYPE], EV_MOUSE_MOVE
    mov [r14 + EV_X], eax
    mov [r14 + EV_Y], edx
    mov rdi, [rel g_ns_app]
    mov rsi, [rel g_sel_send_event]
    mov rdx, r15
    call _objc_msgSend
    mov eax, 1
    jmp .done_pop

.ev_scroll:
    mov rdi, r15
    mov rsi, [rel g_sel_scroll_dy]
    call _objc_msgSend          ; xmm0 = scrollingDeltaY
    xorpd xmm1, xmm1
    ucomisd xmm0, xmm1
    je .timeout
    mov dword [r14 + EV_TYPE], EV_MOUSE_DOWN
    ja .scroll_up
    mov dword [r14 + EV_BUTTON], 5      ; wheel down
    mov eax, 1
    jmp .done_pop
.scroll_up:
    mov dword [r14 + EV_BUTTON], 4      ; wheel up
    mov eax, 1
    jmp .done_pop

.ev_key_down:
    ; Translate Cocoa modifierFlags -> MOD_SHIFT | MOD_CTRL | MOD_ALT
    mov rdi, r15
    mov rsi, [rel g_sel_mod_flags]
    call _objc_msgSend
    xor ecx, ecx
    test eax, NS_MOD_SHIFT
    jz .m1
    or ecx, MOD_SHIFT
.m1:
    test eax, (NS_MOD_CTRL | NS_MOD_COMMAND)
    jz .m2
    or ecx, MOD_CTRL
.m2:
    test eax, NS_MOD_OPTION
    jz .m3
    or ecx, MOD_ALT
.m3:
    mov [r14 + EV_MODS], ecx

    ; Inspect macOS virtual keyCode for special keys
    mov rdi, r15
    mov rsi, [rel g_sel_key_code]
    call _objc_msgSend
    movzx eax, ax

    cmp eax, 0x33
    je .k_bs
    cmp eax, 0x24
    je .k_ret
    cmp eax, 0x4C
    je .k_ret
    cmp eax, 0x35
    je .k_esc
    cmp eax, 0x30
    je .k_tab
    cmp eax, 0x7E
    je .k_up
    cmp eax, 0x7D
    je .k_down
    cmp eax, 0x7B
    je .k_left
    cmp eax, 0x7C
    je .k_right
    cmp eax, 0x74
    je .k_pgup
    cmp eax, 0x79
    je .k_pgdn
    cmp eax, 0x73
    je .k_home
    cmp eax, 0x77
    je .k_end
    cmp eax, 0x75
    je .k_del
    cmp eax, 0x6F
    je .k_f12

    ; Printable ASCII from [[ev characters] UTF8String]
    mov rdi, r15
    mov rsi, [rel g_sel_characters]
    call _objc_msgSend
    test rax, rax
    jz .timeout
    mov rdi, rax
    mov rsi, [rel g_sel_utf8_str]
    call _objc_msgSend
    test rax, rax
    jz .timeout
    movzx eax, byte [rax]
    cmp eax, 0x20
    jb .timeout
    cmp eax, 0x7E
    ja .timeout
    jmp .emit_key

.k_bs:    mov eax, UIKEY_BACKSPACE
          jmp .emit_key
.k_ret:   mov eax, UIKEY_ENTER
          jmp .emit_key
.k_esc:   mov eax, UIKEY_ESCAPE
          jmp .emit_key
.k_tab:   mov eax, UIKEY_TAB
          jmp .emit_key
.k_up:    mov eax, UIKEY_UP
          jmp .emit_key
.k_down:  mov eax, UIKEY_DOWN
          jmp .emit_key
.k_left:  mov eax, UIKEY_LEFT
          jmp .emit_key
.k_right: mov eax, UIKEY_RIGHT
          jmp .emit_key
.k_pgup:  mov eax, UIKEY_PGUP
          jmp .emit_key
.k_pgdn:  mov eax, UIKEY_PGDN
          jmp .emit_key
.k_home:  mov eax, UIKEY_HOME
          jmp .emit_key
.k_end:   mov eax, UIKEY_END
          jmp .emit_key
.k_del:   mov eax, UIKEY_DELETE
          jmp .emit_key
.k_f12:   mov eax, UIKEY_F12

.emit_key:
    mov dword [r14 + EV_TYPE], EV_KEYPRESS
    mov [r14 + EV_KEY], eax
    mov eax, 1
    jmp .done_pop

.timeout:
    xor eax, eax
.done_pop:
    push rax
    sub rsp, 8
    mov rdi, [rsp + 16 + 48]
    call _objc_autoreleasePoolPop
    add rsp, 8
    pop rax
.done_no_pool:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.err_fast:
    mov rax, -1
    ret

; ============================================================================
; x11_close(rdi=x11_ptr)
; Closes NSWindow and releases CGColorSpace cleanly.
; ============================================================================
x11_close:
    cmp dword [rel g_cocoa_ready], 0
    je .ret_fast

    push rbp
    mov rbp, rsp
    push rbx
    and rsp, -16

    mov rbx, rdi
    mov dword [rel g_cocoa_ready], 0

    mov rdi, [rel g_ns_win]
    test rdi, rdi
    jz .rel_cs
    mov rsi, [rel g_sel_close]
    call _objc_msgSend
    mov qword [rel g_ns_win], 0

.rel_cs:
    mov rdi, [rel g_cg_cs]
    test rdi, rdi
    jz .clear_fd
    call _CGColorSpaceRelease
    mov qword [rel g_cg_cs], 0

.clear_fd:
    test rbx, rbx
    jz .done
    mov dword [rbx + X11_FD], -1
.done:
    lea rsp, [rbp - 8]
    pop rbx
    pop rbp
.ret_fast:
    ret
