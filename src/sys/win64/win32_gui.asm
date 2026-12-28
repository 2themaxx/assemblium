; src/sys/win64/win32_gui.asm - Native Win32 GDI Window & 60 FPS StretchDIBits Blitter
; Assemblium v0.9.0 - 100% Pure x86-64 NASM Assembly (zero C, zero libc)
;
; Links strictly against standard Windows OS DLLs: kernel32.lib, user32.lib, gdi32.lib.
; Exports x11_* (backed by native Win32 HWND + top-down 32-bit BGRA StretchDIBits)
; and wl_* (Wayland unavailable on Windows -> wl_is_available returns 0).

%include "syscall.inc"
%include "abi.inc"
%include "src/sys/win64/abi_win64.inc"

extern sys_poll
extern mem_zero

; kernel32.lib
extern GetModuleHandleA

; user32.lib
extern RegisterClassExA
extern CreateWindowExA
extern AdjustWindowRectEx
extern ShowWindow
extern UpdateWindow
extern DestroyWindow
extern SetWindowTextA
extern LoadCursorA
extern PeekMessageA
extern TranslateMessage
extern DispatchMessageA
extern DefWindowProcA
extern MsgWaitForMultipleObjects
extern GetDC
extern ReleaseDC
extern ValidateRect
extern GetKeyState

; gdi32.lib
extern StretchDIBits

; Win32 Constants
%define CS_VREDRAW              0x0001
%define CS_HREDRAW              0x0002
%define CS_OWNDC                0x0020
%define IDC_ARROW               32512
%define WS_OVERLAPPEDWINDOW     0x00CF0000
%define WS_VISIBLE              0x10000000
%define CW_USEDEFAULT           0x80000000
%define SW_SHOW                 5
%define PM_REMOVE               1
%define QS_ALLINPUT             0x04FF

%define WM_DESTROY              0x0002
%define WM_SIZE                 0x0005
%define WM_PAINT                0x000F
%define WM_CLOSE                0x0010
%define WM_KEYDOWN              0x0100
%define WM_CHAR                 0x0102
%define WM_MOUSEMOVE            0x0200
%define WM_LBUTTONDOWN          0x0201
%define WM_MOUSEWHEEL           0x020A

%define VK_BACK                 0x08
%define VK_TAB                  0x09
%define VK_RETURN               0x0D
%define VK_SHIFT                0x10
%define VK_CONTROL              0x11
%define VK_MENU                 0x12
%define VK_ESCAPE               0x1B
%define VK_PRIOR                0x21
%define VK_NEXT                 0x22
%define VK_END                  0x23
%define VK_HOME                 0x24
%define VK_LEFT                 0x25
%define VK_UP                   0x26
%define VK_RIGHT                0x27
%define VK_DOWN                 0x28
%define VK_DELETE               0x2E
%define VK_F12                  0x7B

%define DIB_RGB_COLORS          0
%define SRCCOPY                 0x00CC0020

%define EV_RING_CAP             64
%define EV_RING_MASK            63

section .rodata
win32_class_name:   db "AssembliumWin32Class", 0
win32_def_title:    db "Assemblium", 0

section .bss
alignb 16
g_win32_hwnd:       resq 1
g_win32_hinst:      resq 1
g_win32_class_reg:  resd 1
g_ev_head:          resd 1
g_ev_tail:          resd 1
                    resd 1
alignb 32
g_ev_ring:          resb (EV_RING_CAP * EV_SIZE)

section .text

global x11_connect, x11_set_title, x11_present, x11_poll_event, x11_close
global wl_is_available, wl_connect, wl_set_title, wl_present, wl_poll_event, wl_close

; ============================================================================
; Wayland stubs (Windows uses native Win32 GDI via x11_*)
; ============================================================================
wl_is_available:
    xor eax, eax
    ret

wl_connect:
wl_present:
wl_poll_event:
    mov rax, -1
    ret

wl_set_title:
wl_close:
    ret

; ============================================================================
; Internal: ev_ring_push(rdi=ev_ptr32)
; ============================================================================
ev_ring_push:
    mov eax, [rel g_ev_tail]
    mov ecx, eax
    inc ecx
    and ecx, EV_RING_MASK
    cmp ecx, [rel g_ev_head]
    je .full
    shl eax, 5                  ; * EV_SIZE (32)
    lea rdx, [rel g_ev_ring]
    add rdx, rax
    mov r8, [rdi + 0]
    mov [rdx + 0], r8
    mov r8, [rdi + 8]
    mov [rdx + 8], r8
    mov r8, [rdi + 16]
    mov [rdx + 16], r8
    mov r8, [rdi + 24]
    mov [rdx + 24], r8
    mov [rel g_ev_tail], ecx
.full:
    ret

; Internal: ev_ring_pop(rdi=out_ev32) -> eax = 1 if popped, 0 if empty
ev_ring_pop:
    mov eax, [rel g_ev_head]
    cmp eax, [rel g_ev_tail]
    je .empty
    mov ecx, eax
    inc ecx
    and ecx, EV_RING_MASK
    shl eax, 5
    lea rdx, [rel g_ev_ring]
    add rdx, rax
    mov r8, [rdx + 0]
    mov [rdi + 0], r8
    mov r8, [rdx + 8]
    mov [rdi + 8], r8
    mov r8, [rdx + 16]
    mov [rdi + 16], r8
    mov r8, [rdx + 24]
    mov [rdi + 24], r8
    mov [rel g_ev_head], ecx
    mov eax, 1
    ret
.empty:
    xor eax, eax
    ret

; Internal: query_win32_mods() -> eax = MOD_SHIFT | MOD_CTRL | MOD_ALT
query_win32_mods:
    push rbx
    xor ebx, ebx
    mov ecx, VK_SHIFT
    WIN64_CALL GetKeyState
    test ax, 0x8000
    jz .chk_ctrl
    or ebx, MOD_SHIFT
.chk_ctrl:
    mov ecx, VK_CONTROL
    WIN64_CALL GetKeyState
    test ax, 0x8000
    jz .chk_alt
    or ebx, MOD_CTRL
.chk_alt:
    mov ecx, VK_MENU
    WIN64_CALL GetKeyState
    test ax, 0x8000
    jz .done
    or ebx, MOD_ALT
.done:
    mov eax, ebx
    pop rbx
    ret

; ============================================================================
; win32_wndproc(rcx=hwnd, edx=msg, r8=wParam, r9=lParam) -> rax (Win64 ABI!)
; ============================================================================
win32_wndproc:
    WIN64_CB_ENTER
    sub rsp, 48                 ; [rsp..rsp+31] = EV struct (32B)

    mov r12, rcx                ; hwnd
    mov r13d, edx               ; msg
    mov r14, r8                 ; wParam
    mov r15, r9                 ; lParam

    ; Zero local EV struct
    mov qword [rsp + 0], 0
    mov qword [rsp + 8], 0
    mov qword [rsp + 16], 0
    mov qword [rsp + 24], 0

    cmp r13d, WM_CLOSE
    je .on_close
    cmp r13d, WM_DESTROY
    je .on_close
    cmp r13d, WM_PAINT
    je .on_paint
    cmp r13d, WM_SIZE
    je .on_size
    cmp r13d, WM_MOUSEMOVE
    je .on_mousemove
    cmp r13d, WM_LBUTTONDOWN
    je .on_lbuttondown
    cmp r13d, WM_MOUSEWHEEL
    je .on_wheel
    cmp r13d, WM_KEYDOWN
    je .on_keydown
    cmp r13d, WM_CHAR
    je .on_char

    ; Default window proc
    mov rcx, r12
    mov edx, r13d
    mov r8, r14
    mov r9, r15
    WIN64_CALL DefWindowProcA
    jmp .ret_val

.on_close:
    mov dword [rsp + EV_TYPE], EV_CLOSE
    mov rdi, rsp
    call ev_ring_push
    xor eax, eax
    jmp .ret_val

.on_paint:
    mov rcx, r12
    xor edx, edx
    WIN64_CALL ValidateRect
    mov dword [rsp + EV_TYPE], EV_EXPOSE
    mov rdi, rsp
    call ev_ring_push
    xor eax, eax
    jmp .ret_val

.on_size:
    mov eax, r15d
    and eax, 0xFFFF             ; width
    mov ecx, r15d
    shr ecx, 16
    and ecx, 0xFFFF             ; height
    test eax, eax
    jz .ret_zero
    test ecx, ecx
    jz .ret_zero
    mov dword [rsp + EV_TYPE], EV_RESIZE
    mov [rsp + EV_W], eax
    mov [rsp + EV_H], ecx
    mov rdi, rsp
    call ev_ring_push
    jmp .ret_zero

.on_mousemove:
    mov dword [rsp + EV_TYPE], EV_MOUSE_MOVE
    movsx eax, r15w
    mov [rsp + EV_X], eax
    mov eax, r15d
    sar eax, 16
    mov [rsp + EV_Y], eax
    mov rdi, rsp
    call ev_ring_push
    jmp .ret_zero

.on_lbuttondown:
    mov dword [rsp + EV_TYPE], EV_MOUSE_DOWN
    mov dword [rsp + EV_BUTTON], 1
    movsx eax, r15w
    mov [rsp + EV_X], eax
    mov eax, r15d
    sar eax, 16
    mov [rsp + EV_Y], eax
    mov rdi, rsp
    call ev_ring_push
    jmp .ret_zero

.on_wheel:
    mov dword [rsp + EV_TYPE], EV_MOUSE_DOWN
    mov eax, r14d
    sar eax, 16                 ; wheel delta
    cmp eax, 0
    jg .wheel_up
    mov dword [rsp + EV_BUTTON], 5  ; wheel down
    jmp .wheel_push
.wheel_up:
    mov dword [rsp + EV_BUTTON], 4  ; wheel up
.wheel_push:
    mov rdi, rsp
    call ev_ring_push
    jmp .ret_zero

.on_keydown:
    call query_win32_mods
    mov [rsp + EV_MODS], eax
    mov ebx, eax                ; mods

    mov eax, r14d
    cmp eax, VK_BACK
    je .k_bs
    cmp eax, VK_RETURN
    je .k_enter
    cmp eax, VK_ESCAPE
    je .k_esc
    cmp eax, VK_TAB
    je .k_tab
    cmp eax, VK_UP
    je .k_up
    cmp eax, VK_DOWN
    je .k_down
    cmp eax, VK_LEFT
    je .k_left
    cmp eax, VK_RIGHT
    je .k_right
    cmp eax, VK_PRIOR
    je .k_pgup
    cmp eax, VK_NEXT
    je .k_pgdn
    cmp eax, VK_HOME
    je .k_home
    cmp eax, VK_END
    je .k_end
    cmp eax, VK_DELETE
    je .k_del
    cmp eax, VK_F12
    je .k_f12

    ; Handle Ctrl+<A..Z> shortcuts (WM_CHAR produces 1..26 instead of ASCII)
    test ebx, MOD_CTRL
    jz .ret_zero
    cmp eax, 'A'
    jb .ret_zero
    cmp eax, 'Z'
    ja .ret_zero
    add eax, 32                 ; lowercase 'a'..'z'
    jmp .k_emit

.k_bs:    mov eax, UIKEY_BACKSPACE
          jmp .k_emit
.k_enter: mov eax, UIKEY_ENTER
          jmp .k_emit
.k_esc:   mov eax, UIKEY_ESCAPE
          jmp .k_emit
.k_tab:   mov eax, UIKEY_TAB
          jmp .k_emit
.k_up:    mov eax, UIKEY_UP
          jmp .k_emit
.k_down:  mov eax, UIKEY_DOWN
          jmp .k_emit
.k_left:  mov eax, UIKEY_LEFT
          jmp .k_emit
.k_right: mov eax, UIKEY_RIGHT
          jmp .k_emit
.k_pgup:  mov eax, UIKEY_PGUP
          jmp .k_emit
.k_pgdn:  mov eax, UIKEY_PGDN
          jmp .k_emit
.k_home:  mov eax, UIKEY_HOME
          jmp .k_emit
.k_end:   mov eax, UIKEY_END
          jmp .k_emit
.k_del:   mov eax, UIKEY_DELETE
          jmp .k_emit
.k_f12:   mov eax, UIKEY_F12

.k_emit:
    mov dword [rsp + EV_TYPE], EV_KEYPRESS
    mov [rsp + EV_KEY], eax
    mov rdi, rsp
    call ev_ring_push
    jmp .ret_zero

.on_char:
    cmp r14d, 0x20
    jb .ret_zero
    cmp r14d, 0x7E
    ja .ret_zero
    call query_win32_mods
    test eax, MOD_CTRL
    jnz .ret_zero               ; already handled in WM_KEYDOWN
    mov dword [rsp + EV_TYPE], EV_KEYPRESS
    mov [rsp + EV_KEY], r14d
    mov [rsp + EV_MODS], eax
    mov rdi, rsp
    call ev_ring_push

.ret_zero:
    xor eax, eax
.ret_val:
    WIN64_CB_LEAVE
    ret

; ============================================================================
; x11_connect(rdi=x11_ptr, esi=width, edx=height, rcx=envp) -> rax = 0 ok, -1 err
; ============================================================================
x11_connect:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 128                ; [rsp..79]=WNDCLASSEXA(80B), [rsp+80..95]=RECT(16B)

    mov rbx, rdi                ; x11_ptr
    mov r12d, esi               ; width
    mov r13d, edx               ; height

    mov rdi, rbx
    mov esi, X11_SIZE
    call mem_zero

    mov dword [rbx + X11_FD], -1
    mov [rbx + X11_WIDTH], r12d
    mov [rbx + X11_HEIGHT], r13d
    mov dword [rel g_ev_head], 0
    mov dword [rel g_ev_tail], 0

    ; GetModuleHandleA(NULL)
    xor ecx, ecx
    WIN64_CALL GetModuleHandleA
    mov [rel g_win32_hinst], rax
    mov r14, rax

    ; RegisterClassExA once
    cmp dword [rel g_win32_class_reg], 0
    jne .class_ok

    mov rdi, rsp
    mov esi, 80
    call mem_zero
    mov dword [rsp + 0], 80                     ; cbSize
    mov dword [rsp + 4], (CS_OWNDC | CS_HREDRAW | CS_VREDRAW)
    lea rax, [rel win32_wndproc]
    mov [rsp + 8], rax                          ; lpfnWndProc
    mov [rsp + 24], r14                         ; hInstance
    xor ecx, ecx
    mov edx, IDC_ARROW
    WIN64_CALL LoadCursorA
    mov [rsp + 40], rax                         ; hCursor
    lea rax, [rel win32_class_name]
    mov [rsp + 64], rax                         ; lpszClassName

    mov rcx, rsp
    WIN64_CALL RegisterClassExA
    mov dword [rel g_win32_class_reg], 1

.class_ok:
    ; AdjustWindowRectEx(&rc, WS_OVERLAPPEDWINDOW, FALSE, 0)
    mov dword [rsp + 80], 0
    mov dword [rsp + 84], 0
    mov [rsp + 88], r12d
    mov [rsp + 92], r13d
    lea rcx, [rsp + 80]
    mov edx, WS_OVERLAPPEDWINDOW
    xor r8d, r8d
    xor r9d, r9d
    WIN64_CALL AdjustWindowRectEx

    mov r12d, [rsp + 88]
    sub r12d, [rsp + 80]        ; outer width
    mov r13d, [rsp + 92]
    sub r13d, [rsp + 84]        ; outer height

    ; CreateWindowExA(0, class, title, WS_OVERLAPPEDWINDOW|WS_VISIBLE, CW_USEDEFAULT, CW_USEDEFAULT, w, h, 0, 0, hInst, 0)
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 112
    xor ecx, ecx                                    ; dwExStyle
    lea rdx, [rel win32_class_name]                 ; lpClassName
    lea r8, [rel win32_def_title]                   ; lpWindowName
    mov r9d, (WS_OVERLAPPEDWINDOW | WS_VISIBLE)     ; dwStyle
    mov dword [rsp + 32], CW_USEDEFAULT             ; X
    mov dword [rsp + 40], CW_USEDEFAULT             ; Y
    mov [rsp + 48], r12d                            ; nWidth
    mov [rsp + 56], r13d                            ; nHeight
    mov qword [rsp + 64], 0                         ; hWndParent
    mov qword [rsp + 72], 0                         ; hMenu
    mov [rsp + 80], r14                             ; hInstance
    mov qword [rsp + 88], 0                         ; lpParam
    call CreateWindowExA
    mov rsp, rbp
    pop rbp

    test rax, rax
    jz .err
    mov [rel g_win32_hwnd], rax
    mov dword [rbx + X11_FD], 1

    mov rcx, rax
    mov edx, SW_SHOW
    WIN64_CALL ShowWindow

    mov rcx, [rel g_win32_hwnd]
    WIN64_CALL UpdateWindow

    ; Queue initial EV_EXPOSE
    mov rdi, rsp
    mov esi, EV_SIZE
    call mem_zero
    mov dword [rsp + EV_TYPE], EV_EXPOSE
    mov rdi, rsp
    call ev_ring_push

    xor eax, eax
    jmp .done

.err:
    mov rax, -1
.done:
    add rsp, 128
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; x11_set_title(rdi=x11_ptr, rsi=title_ptr, rdx=title_len)
; ============================================================================
x11_set_title:
    cmp qword [rel g_win32_hwnd], 0
    je .ret
    test rsi, rsi
    jz .ret
    sub rsp, 264
    cmp rdx, 255
    jbe .len_ok
    mov edx, 255
.len_ok:
    xor ecx, ecx
.cp:
    cmp ecx, edx
    jae .term
    mov al, [rsi + rcx]
    mov [rsp + rcx], al
    inc ecx
    jmp .cp
.term:
    mov byte [rsp + rcx], 0
    mov rcx, [rel g_win32_hwnd]
    mov rdx, rsp
    WIN64_CALL SetWindowTextA
    add rsp, 264
.ret:
    ret

; ============================================================================
; x11_present(rdi=x11_ptr, rsi=fb_ptr) -> rax = 0 ok, -1 err
; Blits top-down 32-bit BGRA framebuffer directly via StretchDIBits!
; ============================================================================
x11_present:
    cmp qword [rel g_win32_hwnd], 0
    je .err_fast
    test rsi, rsi
    jz .err_fast
    cmp qword [rsi + FB_PIXELS], 0
    je .err_fast

    push rbx
    push r12
    push r13
    push r14
    sub rsp, 48                 ; [rsp..rsp+39] = BITMAPINFOHEADER (40B)

    mov r12, [rsi + FB_PIXELS]
    mov r13d, [rsi + FB_WIDTH]
    mov r14d, [rsi + FB_HEIGHT]

    ; Fill top-down 32-bit BGRA BITMAPINFOHEADER
    mov rdi, rsp
    mov esi, 40
    call mem_zero
    mov dword [rsp + 0], 40     ; biSize
    mov [rsp + 4], r13d         ; biWidth
    mov eax, r14d
    neg eax
    mov [rsp + 8], eax          ; biHeight = -height (top-down!)
    mov word [rsp + 12], 1      ; biPlanes
    mov word [rsp + 14], 32     ; biBitCount (BGRA)
    mov dword [rsp + 16], 0     ; biCompression = BI_RGB

    mov rcx, [rel g_win32_hwnd]
    WIN64_CALL GetDC
    test rax, rax
    jz .fail
    mov rbx, rax                ; hdc

    ; StretchDIBits(hdc, 0, 0, w, h, 0, 0, w, h, pixels, &bmi, DIB_RGB_COLORS, SRCCOPY)
    lea r10, [rsp]              ; &bmi
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 112
    mov rcx, rbx                ; hdc
    xor edx, edx                ; xDest = 0
    xor r8d, r8d                ; yDest = 0
    mov r9d, r13d               ; DestWidth = w
    mov [rsp + 32], r14d        ; DestHeight = h
    mov dword [rsp + 40], 0     ; xSrc = 0
    mov dword [rsp + 48], 0     ; ySrc = 0
    mov [rsp + 56], r13d        ; SrcWidth = w
    mov [rsp + 64], r14d        ; SrcHeight = h
    mov [rsp + 72], r12         ; lpBits = pixels
    mov [rsp + 80], r10         ; lpbmi = &bmi
    mov dword [rsp + 88], DIB_RGB_COLORS
    mov dword [rsp + 96], SRCCOPY
    call StretchDIBits
    mov rsp, rbp
    pop rbp

    mov rcx, [rel g_win32_hwnd]
    mov rdx, rbx
    WIN64_CALL ReleaseDC

    xor eax, eax
    jmp .done
.fail:
    mov rax, -1
.done:
    add rsp, 48
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.err_fast:
    mov rax, -1
    ret

; ============================================================================
; Internal: win32_pump_messages()
; ============================================================================
win32_pump_messages:
    sub rsp, 56                 ; MSG struct (48 bytes on x64)
.loop:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 48
    lea rcx, [rbp + 8]          ; &msg
    xor edx, edx                ; hWnd = NULL
    xor r8d, r8d                ; wMsgFilterMin
    xor r9d, r9d                ; wMsgFilterMax
    mov dword [rsp + 32], PM_REMOVE
    call PeekMessageA
    mov rsp, rbp
    pop rbp
    test eax, eax
    jz .done
    mov rcx, rsp
    WIN64_CALL TranslateMessage
    mov rcx, rsp
    WIN64_CALL DispatchMessageA
    jmp .loop
.done:
    add rsp, 56
    ret

; ============================================================================
; x11_poll_event(rdi=x11_ptr, esi=extra_fd, edx=timeout_ms, rcx=out_ev_ptr) -> rax
; Returns: 1 = Win32 event, 2 = extra_fd readable, 0 = timeout, -1 = err/closed
; ============================================================================
x11_poll_event:
    cmp qword [rel g_win32_hwnd], 0
    je .err_fast

    push rbx
    push r12
    push r13
    push r14
    sub rsp, 16                 ; [rsp..rsp+7] = pollfd for extra_fd

    mov rbx, rdi                ; x11_ptr
    mov r12d, esi               ; extra_fd
    mov r13d, edx               ; timeout_ms
    mov r14, rcx                ; out_ev_ptr

    call win32_pump_messages
    mov rdi, r14
    call ev_ring_pop
    test eax, eax
    jnz .got_ev

    ; Check extra_fd non-blocking if active
    test r12d, r12d
    js .wait_msg
    mov [rsp + 0], r12d
    mov word [rsp + 4], POLLIN
    mov word [rsp + 6], 0
    mov rdi, rsp
    mov esi, 1
    xor edx, edx
    call sys_poll
    cmp rax, 1
    je .extra_ready

.wait_msg:
    test r13d, r13d
    jz .timeout
    ; Clamp wait to 10ms if extra_fd is active so CDP remains responsive
    mov eax, r13d
    test r12d, r12d
    js .do_wait
    cmp eax, 10
    jbe .do_wait
    mov eax, 10
.do_wait:
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 48
    xor ecx, ecx                ; nCount = 0
    xor edx, edx                ; pHandles = NULL
    xor r8d, r8d                ; bWaitAll = FALSE
    mov r9d, eax                ; dwMilliseconds
    mov dword [rsp + 32], QS_ALLINPUT
    call MsgWaitForMultipleObjects
    mov rsp, rbp
    pop rbp

    call win32_pump_messages
    mov rdi, r14
    call ev_ring_pop
    test eax, eax
    jnz .got_ev

    test r12d, r12d
    js .timeout
    mov [rsp + 0], r12d
    mov word [rsp + 4], POLLIN
    mov word [rsp + 6], 0
    mov rdi, rsp
    mov esi, 1
    xor edx, edx
    call sys_poll
    cmp rax, 1
    je .extra_ready

.timeout:
    xor eax, eax
    jmp .done

.got_ev:
    cmp dword [r14 + EV_TYPE], EV_RESIZE
    jne .ret1
    mov eax, [r14 + EV_W]
    mov [rbx + X11_WIDTH], eax
    mov eax, [r14 + EV_H]
    mov [rbx + X11_HEIGHT], eax
.ret1:
    mov eax, 1
    jmp .done

.extra_ready:
    mov eax, 2
.done:
    add rsp, 16
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.err_fast:
    mov rax, -1
    ret

; ============================================================================
; x11_close(rdi=x11_ptr)
; ============================================================================
x11_close:
    push rbx
    mov rbx, rdi
    mov rcx, [rel g_win32_hwnd]
    test rcx, rcx
    jz .clr
    mov qword [rel g_win32_hwnd], 0
    WIN64_CALL DestroyWindow
.clr:
    test rbx, rbx
    jz .done
    mov dword [rbx + X11_FD], -1
.done:
    pop rbx
    ret
