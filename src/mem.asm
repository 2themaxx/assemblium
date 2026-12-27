; src/mem.asm - mmap-backed page & bump-arena allocators + memory primitives

%include "syscall.inc"
%include "abi.inc"

extern sys_mmap, sys_munmap

section .bss
align 8
g_mem_mmap_count: resq 1
g_mem_mmap_bytes: resq 1

section .text

global mem_alloc_pages, mem_free_pages
global g_mem_mmap_count, g_mem_mmap_bytes
global arena_init, arena_alloc, arena_alloc_unaligned, arena_strdup, arena_reset, arena_free
global mem_copy, mem_zero, mem_set, mem_cmp

; ----------------------------------------------------------------------------
; mem_alloc_pages(rdi=size) -> rax = ptr (or 0 on failure)
; Rounds size up to 4096-byte page boundary, maps anonymous RW memory.
; ----------------------------------------------------------------------------
mem_alloc_pages:
    test rdi, rdi
    jz .fail
    add rdi, 4095
    and rdi, ~4095
    push rdi                    ; save rounded size
    mov rsi, rdi                ; length
    xor edi, edi                ; addr = NULL
    mov edx, PROT_RW
    mov ecx, MAP_PRIV_ANON
    mov r8, -1                  ; fd = -1
    xor r9d, r9d                ; offset = 0
    call sys_mmap
    pop rdi
    ; Linux mmap returns -4095..-1 on error
    cmp rax, -4096
    jae .fail
    lock inc qword [rel g_mem_mmap_count]
    lock add qword [rel g_mem_mmap_bytes], rdi
    ret
.fail:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; mem_free_pages(rdi=ptr, rsi=size) -> rax
; ----------------------------------------------------------------------------
mem_free_pages:
    test rdi, rdi
    jz .done
    test rsi, rsi
    jz .done
    add rsi, 4095
    and rsi, ~4095
    jmp sys_munmap
.done:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; arena_init(rdi=arena_ptr, rsi=capacity) -> rax = 0 ok, -1 err
; ----------------------------------------------------------------------------
arena_init:
    push rbx
    push r12
    mov rbx, rdi
    add rsi, 4095
    and rsi, ~4095
    mov r12, rsi
    mov rdi, r12
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbx + ARENA_BASE], rax
    mov qword [rbx + ARENA_USED], 0
    mov [rbx + ARENA_CAP], r12
    xor eax, eax
    pop r12
    pop rbx
    ret
.fail:
    mov qword [rbx + ARENA_BASE], 0
    mov qword [rbx + ARENA_USED], 0
    mov qword [rbx + ARENA_CAP], 0
    mov rax, -1
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; arena_alloc(rdi=arena_ptr, rsi=size) -> rax = 8-byte aligned ptr (or 0)
; ----------------------------------------------------------------------------
arena_alloc:
    mov rcx, [rdi + ARENA_USED]
    add rcx, 7
    and rcx, ~7                 ; align offset to 8
    mov rdx, rcx
    add rdx, rsi
    cmp rdx, [rdi + ARENA_CAP]
    ja .oom
    mov [rdi + ARENA_USED], rdx
    mov rax, [rdi + ARENA_BASE]
    add rax, rcx
    ret
.oom:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; arena_alloc_unaligned(rdi=arena_ptr, rsi=size) -> rax = ptr (or 0)
; ----------------------------------------------------------------------------
arena_alloc_unaligned:
    mov rcx, [rdi + ARENA_USED]
    mov rdx, rcx
    add rdx, rsi
    cmp rdx, [rdi + ARENA_CAP]
    ja .oom
    mov [rdi + ARENA_USED], rdx
    mov rax, [rdi + ARENA_BASE]
    add rax, rcx
    ret
.oom:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; arena_strdup(rdi=arena_ptr, rsi=src, rdx=len) -> rax = NUL-terminated copy (or 0)
; ----------------------------------------------------------------------------
arena_strdup:
    push rbx
    push r12
    push r13
    mov r12, rsi                ; src
    mov r13, rdx                ; len
    lea rsi, [rdx + 1]
    call arena_alloc_unaligned
    test rax, rax
    jz .fail
    mov rbx, rax
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call mem_copy
    mov byte [rbx + r13], 0
    mov rax, rbx
.fail:
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; arena_reset(rdi=arena_ptr)
; ----------------------------------------------------------------------------
arena_reset:
    mov qword [rdi + ARENA_USED], 0
    ret

; ----------------------------------------------------------------------------
; arena_free(rdi=arena_ptr)
; ----------------------------------------------------------------------------
arena_free:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx + ARENA_BASE]
    mov rsi, [rbx + ARENA_CAP]
    call mem_free_pages
    mov qword [rbx + ARENA_BASE], 0
    mov qword [rbx + ARENA_USED], 0
    mov qword [rbx + ARENA_CAP], 0
    pop rbx
    ret

; ----------------------------------------------------------------------------
; mem_copy(rdi=dst, rsi=src, rdx=len) -> rax = dst
; ----------------------------------------------------------------------------
mem_copy:
    mov rax, rdi
    mov rcx, rdx
    cld
    rep movsb
    ret

; ----------------------------------------------------------------------------
; mem_zero(rdi=dst, rsi=len) -> rax = dst
; ----------------------------------------------------------------------------
mem_zero:
    mov rax, rdi
    mov rcx, rsi
    xor edx, edx
    xchg rax, rdx               ; al = 0, rdx = original dst
    cld
    rep stosb
    mov rax, rdx
    ret

; ----------------------------------------------------------------------------
; mem_set(rdi=dst, rsi=byte_val, rdx=len) -> rax = dst
; ----------------------------------------------------------------------------
mem_set:
    mov r8, rdi
    mov eax, esi
    mov rcx, rdx
    cld
    rep stosb
    mov rax, r8
    ret

; ----------------------------------------------------------------------------
; mem_cmp(rdi=a, rsi=b, rdx=len) -> rax = 0 if equal, <0 or >0
; ----------------------------------------------------------------------------
mem_cmp:
    xor eax, eax
    test rdx, rdx
    jz .done
.loop:
    movzx ecx, byte [rdi]
    movzx r8d, byte [rsi]
    cmp ecx, r8d
    jne .diff
    inc rdi
    inc rsi
    dec rdx
    jnz .loop
    ret
.diff:
    sub ecx, r8d
    movsxd rax, ecx
.done:
    ret
