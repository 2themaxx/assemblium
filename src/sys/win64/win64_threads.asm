; src/sys/win64/win64_threads.asm - Native Win32 CreateThread Worker Pool
; Assemblium v0.9.0 - 100% Pure x86-64 NASM Assembly (zero C, zero libc)
;
; Links strictly against kernel32.lib (CreateThread, CreateEventA, SetEvent,
; WaitForSingleObject, CloseHandle).
;
; Exports:
;   g_thread_count
;   threads_init(edi=num_workers) -> eax = active worker count
;   threads_shutdown()
;   threads_get_count() -> eax = active worker count
;   threads_parallel_for(edi=start, esi=end, rdx=fn_ptr, rcx=user_ctx)
;     (fn_ptr is invoked in System V AMD64 ABI: edi=stripe_start, esi=stripe_end, rdx=ctx)

%include "syscall.inc"
%include "src/sys/win64/abi_win64.inc"

; kernel32.lib
extern CreateThread
extern CreateEventA
extern SetEvent
extern WaitForSingleObject
extern CloseHandle

%define THREADS_MAX_WORKERS     4
%define THREAD_STACK_SIZE       65536
%define INFINITE_WAIT           0xFFFFFFFF

section .bss
alignb 64
global g_thread_count
g_thread_count:     resd 1
g_pool_initialized: resd 1
g_pool_shutdown:    resd 1
g_pool_busy:        resd 1

alignb 64
g_pool_epoch:       resd 1
g_job_start:        resd 1
g_job_end:          resd 1
g_job_nworkers:     resd 1
g_job_fn:           resq 1
g_job_ctx:          resq 1

alignb 64
g_job_remaining:    resd 1
                    resd 15

alignb 64
g_worker_handles:   resq THREADS_MAX_WORKERS
g_worker_events:    resq THREADS_MAX_WORKERS
g_done_event:       resq 1

section .text

global threads_init, threads_shutdown, threads_get_count, threads_parallel_for

; ============================================================================
; threads_get_count() -> eax = active worker count (0..4)
; ============================================================================
threads_get_count:
    mov eax, [rel g_thread_count]
    ret

; ============================================================================
; win64_worker_proc(rcx=worker_id) -> eax = 0 (Microsoft x64 ThreadStartRoutine)
; ============================================================================
win64_worker_proc:
    WIN64_CB_ENTER
    mov r12d, ecx               ; r12d = worker_id (0..3)
    xor r13d, r13d              ; r13d = local_epoch = 0

.wait_loop:
    mov eax, [rel g_pool_epoch]
    cmp eax, r13d
    jne .have_epoch
    cmp dword [rel g_pool_shutdown], 0
    jne .exit_worker

    ; Short user-space spin for low-latency frame dispatch
    mov ecx, 512
.spin:
    pause
    mov eax, [rel g_pool_epoch]
    cmp eax, r13d
    jne .have_epoch
    cmp dword [rel g_pool_shutdown], 0
    jne .exit_worker
    dec ecx
    jnz .spin

    ; Wait on this worker's auto-reset Win32 Event
    lea rax, [rel g_worker_events]
    mov rcx, [rax + r12*8]
    mov edx, INFINITE_WAIT
    WIN64_CALL WaitForSingleObject
    jmp .wait_loop

.have_epoch:
    mov r13d, eax
    cmp dword [rel g_pool_shutdown], 0
    jne .exit_worker

    ; Execute this worker's stripe if r12d < g_job_nworkers
    mov r8d, [rel g_job_nworkers]
    cmp r12d, r8d
    jae .job_done

    mov r9d, [rel g_job_start]
    mov r10d, [rel g_job_end]
    sub r10d, r9d               ; total
    lea ecx, [r8d + 1]          ; T = nworkers + 1

    ; stripe_start = start + (total * (worker_id + 1)) / T
    lea eax, [r12d + 1]
    imul rax, r10
    xor edx, edx
    div rcx
    lea edi, [r9d + eax]

    ; stripe_end = start + (total * (worker_id + 2)) / T
    lea eax, [r12d + 2]
    imul rax, r10
    xor edx, edx
    div rcx
    lea esi, [r9d + eax]

    cmp edi, esi
    jae .job_done

    ; Invoke System V AMD64 callback: fn_ptr(edi=start, esi=end, rdx=ctx)
    mov rdx, [rel g_job_ctx]
    mov rax, [rel g_job_fn]
    call rax

.job_done:
    mov eax, -1
    lock xadd [rel g_job_remaining], eax
    cmp eax, 1
    jne .wait_loop

    mov rcx, [rel g_done_event]
    WIN64_CALL SetEvent
    jmp .wait_loop

.exit_worker:
    xor eax, eax
    WIN64_CB_LEAVE
    ret

; ============================================================================
; threads_init(edi=num_workers) -> eax = active worker count
; ============================================================================
threads_init:
    cmp dword [rel g_pool_initialized], 0
    je .do_init
    mov eax, [rel g_thread_count]
    ret

.do_init:
    push rbx
    push r12
    push r13

    mov ebx, edi
    test ebx, ebx
    jg .clamp
    mov ebx, THREADS_MAX_WORKERS
.clamp:
    cmp ebx, THREADS_MAX_WORKERS
    jbe .reset
    mov ebx, THREADS_MAX_WORKERS

.reset:
    mov dword [rel g_pool_shutdown], 0
    mov dword [rel g_pool_epoch], 0
    mov dword [rel g_job_remaining], 0
    mov dword [rel g_pool_busy], 0
    mov dword [rel g_thread_count], 0

    ; Create auto-reset completion event
    xor ecx, ecx
    xor edx, edx                ; bManualReset = FALSE
    xor r8d, r8d                ; bInitialState = FALSE
    xor r9d, r9d
    WIN64_CALL CreateEventA
    test rax, rax
    jz .fail_none
    mov [rel g_done_event], rax

    xor r12d, r12d              ; i = 0
.spawn_loop:
    cmp r12d, ebx
    jae .spawn_done

    ; Create auto-reset wake event for worker i
    xor ecx, ecx
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d
    WIN64_CALL CreateEventA
    test rax, rax
    jz .spawn_done
    lea rcx, [rel g_worker_events]
    mov [rcx + r12*8], rax

    ; CreateThread(NULL, 65536, win64_worker_proc, (void*)i, 0, NULL)
    push rbp
    mov rbp, rsp
    and rsp, -16
    sub rsp, 64
    xor ecx, ecx
    mov edx, THREAD_STACK_SIZE
    lea r8, [rel win64_worker_proc]
    mov r9, r12
    mov dword [rsp + 32], 0
    mov qword [rsp + 40], 0
    call CreateThread
    mov rsp, rbp
    pop rbp

    test rax, rax
    jz .close_ev_stop
    lea rcx, [rel g_worker_handles]
    mov [rcx + r12*8], rax
    inc r12d
    jmp .spawn_loop

.close_ev_stop:
    lea rcx, [rel g_worker_events]
    mov rdx, [rcx + r12*8]
    mov qword [rcx + r12*8], 0
    mov rcx, rdx
    WIN64_CALL CloseHandle

.spawn_done:
    mov [rel g_thread_count], r12d
    test r12d, r12d
    jz .no_workers
    mov dword [rel g_pool_initialized], 1
.no_workers:
    mov eax, r12d
    pop r13
    pop r12
    pop rbx
    ret

.fail_none:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; threads_shutdown()
; ============================================================================
threads_shutdown:
    cmp dword [rel g_pool_initialized], 0
    je .ret_fast

    push rbx
    push r12
    mov ebx, [rel g_thread_count]

    mov dword [rel g_pool_shutdown], 1
    lock inc dword [rel g_pool_epoch]

    ; Wake all workers
    xor r12d, r12d
.wake_loop:
    cmp r12d, ebx
    jae .join_loop_init
    lea rax, [rel g_worker_events]
    mov rcx, [rax + r12*8]
    test rcx, rcx
    jz .wake_next
    WIN64_CALL SetEvent
.wake_next:
    inc r12d
    jmp .wake_loop

.join_loop_init:
    xor r12d, r12d
.join_loop:
    cmp r12d, ebx
    jae .close_done_ev
    lea rax, [rel g_worker_handles]
    mov rcx, [rax + r12*8]
    test rcx, rcx
    jz .cl_ev
    mov qword [rax + r12*8], 0
    push rcx
    mov edx, 2000
    WIN64_CALL WaitForSingleObject
    pop rcx
    WIN64_CALL CloseHandle
.cl_ev:
    lea rax, [rel g_worker_events]
    mov rcx, [rax + r12*8]
    test rcx, rcx
    jz .next_j
    mov qword [rax + r12*8], 0
    WIN64_CALL CloseHandle
.next_j:
    inc r12d
    jmp .join_loop

.close_done_ev:
    mov rcx, [rel g_done_event]
    test rcx, rcx
    jz .clear_state
    mov qword [rel g_done_event], 0
    WIN64_CALL CloseHandle

.clear_state:
    mov dword [rel g_thread_count], 0
    mov dword [rel g_pool_initialized], 0
    mov dword [rel g_pool_shutdown], 0
    mov dword [rel g_pool_epoch], 0
    mov dword [rel g_pool_busy], 0

    pop r12
    pop rbx
.ret_fast:
    ret

; ============================================================================
; threads_parallel_for(edi=start, esi=end, rdx=fn_ptr, rcx=user_ctx)
; ============================================================================
threads_parallel_for:
    test rdx, rdx
    jz .ret_empty
    cmp edi, esi
    jge .ret_empty

    mov eax, esi
    sub eax, edi
    cmp eax, 8
    jl .run_inline
    cmp dword [rel g_thread_count], 0
    je .run_inline

    mov r8d, 1
    xchg [rel g_pool_busy], r8d
    test r8d, r8d
    jnz .run_inline

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12d, edi
    mov r13d, esi
    mov r14, rdx
    mov r15, rcx
    mov ebx, [rel g_thread_count]

    mov [rel g_job_start], r12d
    mov [rel g_job_end], r13d
    mov [rel g_job_fn], r14
    mov [rel g_job_ctx], r15
    mov [rel g_job_nworkers], ebx
    mov [rel g_job_remaining], ebx

    lock inc dword [rel g_pool_epoch]

    ; Signal each worker's event
    xor edi, edi
.sig_loop:
    cmp edi, ebx
    jae .run_stripe0
    lea rax, [rel g_worker_events]
    mov rcx, [rax + rdi*8]
    push rdi
    WIN64_CALL SetEvent
    pop rdi
    inc edi
    jmp .sig_loop

.run_stripe0:
    mov eax, r13d
    sub eax, r12d
    lea ecx, [ebx + 1]
    xor edx, edx
    div ecx
    mov edi, r12d
    lea esi, [r12d + eax]
    mov rdx, r15
    cmp edi, esi
    jae .wait_workers
    call r14

.wait_workers:
    mov ecx, 4096
.w_spin:
    cmp dword [rel g_job_remaining], 0
    je .all_done
    pause
    dec ecx
    jnz .w_spin

.w_ev:
    cmp dword [rel g_job_remaining], 0
    je .all_done
    mov rcx, [rel g_done_event]
    mov edx, 1                  ; 1ms bounded wait prevents any lost-wake hang
    WIN64_CALL WaitForSingleObject
    jmp .w_ev

.all_done:
    mov dword [rel g_pool_busy], 0
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.run_inline:
    mov rax, rdx
    mov rdx, rcx
    jmp rax

.ret_empty:
    ret
