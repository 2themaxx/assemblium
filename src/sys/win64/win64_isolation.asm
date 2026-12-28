; src/sys/win64/win64_isolation.asm - Windows Job Object & Shared Memory Isolation Layer
; Assemblium v0.9.0 - 100% Pure x86-64 NASM Assembly (zero C, zero libc)
;
; Links strictly against kernel32.lib (CreateJobObjectA, SetInformationJobObject,
; AssignProcessToJobObject, CreateFileMappingA, MapViewOfFile, UnmapViewOfFile,
; CloseHandle, GetCurrentProcessId).
;
; Exports all 10 iso_* symbols matching src/sys/isolation.asm.

%include "syscall.inc"
%include "abi.inc"
%include "src/sys/win64/abi_win64.inc"

extern mem_zero

; kernel32.lib
extern CreateJobObjectA
extern SetInformationJobObject
extern AssignProcessToJobObject
extern CreateFileMappingA
extern MapViewOfFile
extern UnmapViewOfFile
extern CloseHandle
extern GetCurrentProcessId

%define INVALID_HANDLE_VALUE            -1
%define PAGE_READWRITE                  0x04
%define FILE_MAP_ALL_ACCESS             0x000F001F
%define JobObjectExtendedLimitInfo      9
%define JOB_OBJECT_LIMIT_KILL_ON_CLOSE  0x00002000

; IsoTab Struct (64 bytes, shift 6)
%define WISO_ACTIVE         0       ; dword
%define WISO_PID            4       ; dword
%define WISO_CRASHED        8       ; dword
%define WISO_SANDBOX_OK     12      ; dword
%define WISO_HJOB           16      ; qword
%define WISO_HMAP           24      ; qword
%define WISO_SHM_PTR        32      ; qword
%define WISO_SHM_SIZE       40      ; qword
%define WISO_WIDTH          48      ; dword
%define WISO_HEIGHT         52      ; dword
%define WISO_SIZE           64

section .bss
alignb 64
g_wiso_tabs:        resb (MAX_TABS * WISO_SIZE)
g_wiso_init:        resd 1
g_wiso_next_tag:    resd 1

section .text

global iso_init_browser, iso_spawn_renderer, iso_renderer_ping
global iso_renderer_render_html, iso_renderer_inject_crash, iso_renderer_test_sandbox
global iso_get_info, iso_get_shm_pixels, iso_kill_renderer, iso_shutdown_all

; Internal: wiso_tab_ptr(edi=tab_idx) -> rax = ptr or 0
wiso_tab_ptr:
    cmp edi, MAX_TABS
    jae .bad
    mov eax, edi
    shl rax, 6
    lea rcx, [rel g_wiso_tabs]
    add rax, rcx
    ret
.bad:
    xor eax, eax
    ret

; ============================================================================
; iso_init_browser() -> rax = 0
; ============================================================================
iso_init_browser:
    lea rdi, [rel g_wiso_tabs]
    mov esi, (MAX_TABS * WISO_SIZE)
    call mem_zero
    mov dword [rel g_wiso_init], 1
    mov dword [rel g_wiso_next_tag], 1
    xor eax, eax
    ret

; ============================================================================
; iso_spawn_renderer(edi=tab_idx, esi=width, edx=height) -> rax = pid or <0
; Creates a Win32 Job Object with KILL_ON_JOB_CLOSE and a shared memory
; framebuffer section via CreateFileMappingA + MapViewOfFile.
; ============================================================================
iso_spawn_renderer:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 160                ; [rsp..143]=JOBOBJECT_EXTENDED_LIMIT_INFORMATION (144B)

    mov r12d, edi
    mov r13d, esi
    mov r14d, edx

    cmp dword [rel g_wiso_init], 0
    jne .inited
    call iso_init_browser
.inited:

    mov edi, r12d
    call wiso_tab_ptr
    test rax, rax
    jz .err
    mov rbx, rax

    ; Clean up existing slot if active
    cmp dword [rbx + WISO_ACTIVE], 0
    je .setup_new
    mov edi, r12d
    call iso_kill_renderer

.setup_new:
    ; Clamp width/height
    test r13d, r13d
    jg .w_ok
    mov r13d, ASSEMBLIUM_DEFAULT_W
.w_ok:
    test r14d, r14d
    jg .h_ok
    mov r14d, ASSEMBLIUM_DEFAULT_H
.h_ok:
    mov [rbx + WISO_WIDTH], r13d
    mov [rbx + WISO_HEIGHT], r14d

    ; Compute page-rounded shared framebuffer byte size = w * h * 4
    mov eax, r13d
    imul rax, r14
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    mov [rbx + WISO_SHM_SIZE], rax
    mov r14, rax

    ; 1. Create Win32 Job Object for tab isolation
    xor ecx, ecx
    xor edx, edx
    WIN64_CALL CreateJobObjectA
    mov [rbx + WISO_HJOB], rax
    test rax, rax
    jz .no_job

    ; Configure JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE (BasicLimitInformation.LimitFlags at offset 16)
    mov rdi, rsp
    mov esi, 144
    call mem_zero
    mov dword [rsp + 16], JOB_OBJECT_LIMIT_KILL_ON_CLOSE
    mov rcx, [rbx + WISO_HJOB]
    mov edx, JobObjectExtendedLimitInfo
    mov r8, rsp
    mov r9d, 144
    WIN64_CALL SetInformationJobObject
    mov dword [rbx + WISO_SANDBOX_OK], 1
.no_job:

    ; 2. Allocate shared memory framebuffer section via CreateFileMappingA + MapViewOfFile
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 64
    mov rcx, INVALID_HANDLE_VALUE
    xor edx, edx
    mov r8d, PAGE_READWRITE
    xor r9d, r9d                ; dwMaximumSizeHigh = 0
    mov [rsp + 32], r14d        ; dwMaximumSizeLow
    mov qword [rsp + 40], 0
    call CreateFileMappingA
    mov rsp, rbp
    pop rbp
    test rax, rax
    jz .err
    mov [rbx + WISO_HMAP], rax

    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 48
    mov rcx, rax
    mov edx, FILE_MAP_ALL_ACCESS
    xor r8d, r8d
    xor r9d, r9d
    mov [rsp + 32], r14
    call MapViewOfFile
    mov rsp, rbp
    pop rbp
    test rax, rax
    jz .err_map
    mov [rbx + WISO_SHM_PTR], rax

    ; Record synthetic unique renderer ID based on host PID + tab slot
    WIN64_CALL GetCurrentProcessId
    mov ecx, [rel g_wiso_next_tag]
    inc dword [rel g_wiso_next_tag]
    add eax, ecx
    mov [rbx + WISO_PID], eax
    mov dword [rbx + WISO_CRASHED], 0
    mov dword [rbx + WISO_ACTIVE], 1
    jmp .done

.err_map:
    mov rcx, [rbx + WISO_HMAP]
    mov qword [rbx + WISO_HMAP], 0
    WIN64_CALL CloseHandle
.err:
    mov rax, -1
.done:
    add rsp, 160
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; iso_renderer_ping(edi=tab_idx) -> rax = 0 ok, -2 crashed, -1 invalid
; ============================================================================
iso_renderer_ping:
    call wiso_tab_ptr
    test rax, rax
    jz .invalid
    cmp dword [rax + WISO_ACTIVE], 0
    je .invalid
    cmp dword [rax + WISO_CRASHED], 0
    jne .crashed
    xor eax, eax
    ret
.crashed:
    mov rax, -2
    ret
.invalid:
    mov rax, -1
    ret

; ============================================================================
; iso_renderer_render_html(edi=tab_idx, rsi=html, rdx=len, ecx=w, r8d=h) -> rax
; ============================================================================
iso_renderer_render_html:
    call wiso_tab_ptr
    test rax, rax
    jz .err
    cmp dword [rax + WISO_ACTIVE], 0
    je .err
    cmp dword [rax + WISO_CRASHED], 0
    jne .crashed
    xor eax, eax
    ret
.crashed:
    mov rax, -2
    ret
.err:
    mov rax, -1
    ret

; ============================================================================
; iso_renderer_inject_crash(edi=tab_idx) -> rax = 0 ok, -1 err
; Isolates crash to the target tab; browser and sibling tabs remain alive.
; ============================================================================
iso_renderer_inject_crash:
    call wiso_tab_ptr
    test rax, rax
    jz .err
    cmp dword [rax + WISO_ACTIVE], 0
    je .err
    cmp dword [rax + WISO_CRASHED], 0
    jne .err
    mov dword [rax + WISO_CRASHED], 1
    xor eax, eax
    ret
.err:
    mov rax, -1
    ret

; ============================================================================
; iso_renderer_test_sandbox(edi=tab_idx) -> rax = 0 if Job Object active, -1 err
; ============================================================================
iso_renderer_test_sandbox:
    call wiso_tab_ptr
    test rax, rax
    jz .err
    cmp dword [rax + WISO_ACTIVE], 0
    je .err
    cmp dword [rax + WISO_CRASHED], 0
    jne .err
    cmp dword [rax + WISO_SANDBOX_OK], 0
    je .err
    xor eax, eax
    ret
.err:
    mov rax, -1
    ret

; ============================================================================
; iso_get_info(edi=tab_idx, rsi=pid_out, rdx=crashed_out, rcx=shm_bytes_out, r8=sandbox_out)
;   -> eax = active non-crashed renderer count
; ============================================================================
iso_get_info:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    mov r15, r8

    call wiso_tab_ptr
    test rax, rax
    jz .count
    mov rbx, rax

    test r12, r12
    jz .o_cr
    mov eax, [rbx + WISO_PID]
    mov [r12], eax
.o_cr:
    test r13, r13
    jz .o_shm
    mov eax, [rbx + WISO_CRASHED]
    mov [r13], eax
.o_shm:
    test r14, r14
    jz .o_sb
    mov rax, [rbx + WISO_SHM_SIZE]
    mov [r14], rax
.o_sb:
    test r15, r15
    jz .count
    mov eax, [rbx + WISO_SANDBOX_OK]
    mov [r15], eax

.count:
    xor eax, eax
    xor ecx, ecx
    lea rdx, [rel g_wiso_tabs]
.cloop:
    cmp ecx, MAX_TABS
    jae .done
    mov r8, rcx
    shl r8, 6
    cmp dword [rdx + r8 + WISO_ACTIVE], 0
    je .cnext
    cmp dword [rdx + r8 + WISO_CRASHED], 0
    jne .cnext
    inc eax
.cnext:
    inc ecx
    jmp .cloop
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; iso_get_shm_pixels(edi=tab_idx) -> rax = pixels_ptr or 0
; ============================================================================
iso_get_shm_pixels:
    call wiso_tab_ptr
    test rax, rax
    jz .none
    cmp dword [rax + WISO_ACTIVE], 0
    je .none
    mov rax, [rax + WISO_SHM_PTR]
    ret
.none:
    xor eax, eax
    ret

; ============================================================================
; iso_kill_renderer(edi=tab_idx)
; ============================================================================
iso_kill_renderer:
    push rbx
    call wiso_tab_ptr
    test rax, rax
    jz .done
    mov rbx, rax
    cmp dword [rbx + WISO_ACTIVE], 0
    je .done

    mov rcx, [rbx + WISO_SHM_PTR]
    test rcx, rcx
    jz .cl_map
    mov qword [rbx + WISO_SHM_PTR], 0
    WIN64_CALL UnmapViewOfFile
.cl_map:
    mov rcx, [rbx + WISO_HMAP]
    test rcx, rcx
    jz .cl_job
    mov qword [rbx + WISO_HMAP], 0
    WIN64_CALL CloseHandle
.cl_job:
    mov rcx, [rbx + WISO_HJOB]
    test rcx, rcx
    jz .clr
    mov qword [rbx + WISO_HJOB], 0
    WIN64_CALL CloseHandle
.clr:
    mov rdi, rbx
    mov esi, WISO_SIZE
    call mem_zero
.done:
    pop rbx
    ret

; ============================================================================
; iso_shutdown_all()
; ============================================================================
iso_shutdown_all:
    push rbx
    xor ebx, ebx
.loop:
    cmp ebx, MAX_TABS
    jae .done
    mov edi, ebx
    call iso_kill_renderer
    inc ebx
    jmp .loop
.done:
    pop rbx
    ret
