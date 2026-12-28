; src/sys/win64/abi_win64.inc - System V AMD64 <-> Microsoft x64 ABI Bridge
; Assemblium v0.9.1 - Pure x86-64 NASM Assembly (zero C, zero libc)
;
; Assemblium's 51 shared core modules use System V AMD64 calling convention:
;   Args: rdi, rsi, rdx, rcx, r8, r9   Callee-saved: rbx, rbp, r12-r15
; Windows x64 OS DLL APIs use Microsoft x64 calling convention:
;   Args: rcx, rdx, r8, r9, [rsp+32].. Callee-saved: rbx, rbp, rdi, rsi, r12-r15, xmm6-xmm15
;   Mandatory 32-byte shadow space at [rsp+0..31] and 16-byte alignment before CALL.

%ifndef ABI_WIN64_INC
%define ABI_WIN64_INC

; ----------------------------------------------------------------------------
; WIN64_CALL target
; Calls a Win64 DLL API with 0..4 args already loaded in rcx, rdx, r8, r9.
; Dynamically enforces 16-byte stack alignment + 32-byte shadow space.
; Preserves rbp, rbx, rdi, rsi, r12-r15, xmm6-xmm15 (per Win64 ABI).
; ----------------------------------------------------------------------------
%macro WIN64_CALL 1
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 32
    call %1
    mov rsp, rbp
    pop rbp
%endmacro

; ----------------------------------------------------------------------------
; win64_call target, nargs
; Maps first nargs System V registers (rdi, rsi, rdx, rcx) -> Win64 (rcx, rdx, r8, r9),
; aligns stack to 16 bytes with 32-byte shadow space, and invokes target.
; ----------------------------------------------------------------------------
%macro win64_call 2
%if %2 == 4
    mov r9, rcx
    mov r8, rdx
    mov rdx, rsi
    mov rcx, rdi
%elif %2 == 3
    mov r8, rdx
    mov rdx, rsi
    mov rcx, rdi
%elif %2 == 2
    mov rdx, rsi
    mov rcx, rdi
%elif %2 == 1
    mov rcx, rdi
%endif
    WIN64_CALL %1
%endmacro

; ----------------------------------------------------------------------------
; WIN64_CB_ENTER / WIN64_CB_LEAVE
; Prologue/epilogue for callbacks invoked BY Windows (WndProc, ThreadProc).
; Preserves all Win64 non-volatile GPRs (rbx, rbp, rdi, rsi, r12-r15) and
; non-volatile XMM registers (xmm6-xmm15) across internal System V calls.
; ----------------------------------------------------------------------------
%macro WIN64_CB_ENTER 0
    push rbp
    mov rbp, rsp
    push rbx
    push rdi
    push rsi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 168
    movdqu [rbp - 224 +   0], xmm6
    movdqu [rbp - 224 +  16], xmm7
    movdqu [rbp - 224 +  32], xmm8
    movdqu [rbp - 224 +  48], xmm9
    movdqu [rbp - 224 +  64], xmm10
    movdqu [rbp - 224 +  80], xmm11
    movdqu [rbp - 224 +  96], xmm12
    movdqu [rbp - 224 + 112], xmm13
    movdqu [rbp - 224 + 128], xmm14
    movdqu [rbp - 224 + 144], xmm15
    and rsp, -16
%endmacro

%macro WIN64_CB_LEAVE 0
    movdqu xmm6,  [rbp - 224 +   0]
    movdqu xmm7,  [rbp - 224 +  16]
    movdqu xmm8,  [rbp - 224 +  32]
    movdqu xmm9,  [rbp - 224 +  48]
    movdqu xmm10, [rbp - 224 +  64]
    movdqu xmm11, [rbp - 224 +  80]
    movdqu xmm12, [rbp - 224 +  96]
    movdqu xmm13, [rbp - 224 + 112]
    movdqu xmm14, [rbp - 224 + 128]
    movdqu xmm15, [rbp - 224 + 144]
    lea rsp, [rbp - 56]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rsi
    pop rdi
    pop rbx
    pop rbp
%endmacro

%endif
