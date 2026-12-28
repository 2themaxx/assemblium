; src/sys/macos/macos_threads.asm - macOS POSIX pthread Worker Thread Pool
; 100% Pure x86-64 NASM Assembly (nasm -f macho64 -Iinclude/).
; Uses Apple libSystem pthreads (_pthread_create, _pthread_join, mutex, cond).
;
; Exports:
;   g_thread_count
;   threads_init(edi=num_workers) -> eax = active worker count
;   threads_shutdown()
;   threads_get_count() -> eax = active worker count
;   threads_parallel_for(edi=start, esi=end, rdx=fn_ptr, rcx=user_ctx)

default rel

%define THREADS_MAX_WORKERS     4

extern _pthread_create
extern _pthread_join
extern _pthread_mutex_init
extern _pthread_mutex_lock
extern _pthread_mutex_unlock
extern _pthread_mutex_destroy
extern _pthread_cond_init
extern _pthread_cond_wait
extern _pthread_cond_signal
extern _pthread_cond_broadcast
extern _pthread_cond_destroy

section .bss
alignb 64
global g_thread_count
g_thread_count:         resd 1
g_pool_initialized:     resd 1
g_pool_shutdown:        resd 1
g_pool_busy:            resd 1

alignb 64
g_pool_epoch:           resd 1
g_job_start:            resd 1
g_job_end:              resd 1
g_job_nworkers:         resd 1
g_job_remaining:        resd 1
                        resd 1
g_job_fn:               resq 1
g_job_ctx:              resq 1

alignb 64
g_worker_pthreads:      resq THREADS_MAX_WORKERS

; macOS x86-64 sizeof(pthread_mutex_t)=64, sizeof(pthread_cond_t)=48; reserve 128B each
alignb 64
g_pool_mtx:             resb 128
g_job_cond:             resb 128
g_done_cond:            resb 128

section .text

global threads_init, threads_shutdown, threads_get_count, threads_parallel_for

; ============================================================================
; threads_get_count() -> eax = active worker count (0..4)
; ============================================================================
threads_get_count:
    mov eax, [rel g_thread_count]
    ret

; ============================================================================
; worker_entry(rdi=worker_id) -> rax = NULL
; Persistent pthread worker waiting on g_job_cond, executing its stripe,
; and signaling g_done_cond when g_job_remaining reaches 0.
; ============================================================================
worker_entry:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    and rsp, -16

    mov r12d, edi               ; worker_id (0..3)
    xor r13d, r13d              ; local_epoch = 0

.wait_loop:
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_lock

.cond_check:
    mov eax, [rel g_pool_epoch]
    cmp eax, r13d
    jne .got_work
    cmp dword [rel g_pool_shutdown], 0
    jne .unlock_exit

    lea rdi, [rel g_job_cond]
    lea rsi, [rel g_pool_mtx]
    call _pthread_cond_wait
    jmp .cond_check

.unlock_exit:
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_unlock
    xor eax, eax
    lea rsp, [rbp - 32]
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.got_work:
    mov r13d, eax               ; update local_epoch
    mov r14d, [rel g_pool_shutdown]
    ; Snapshot job descriptor under lock
    mov r8d, [rel g_job_nworkers]
    mov r9d, [rel g_job_start]
    mov r10d, [rel g_job_end]
    mov rbx, [rel g_job_fn]
    mov rcx, [rel g_job_ctx]

    push r8
    push r9
    push r10
    push rcx
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_unlock
    pop rcx
    pop r10
    pop r9
    pop r8

    test r14d, r14d
    jnz .exit_now

    ; Execute this worker's stripe if worker_id < nworkers
    cmp r12d, r8d
    jae .job_done

    ; T = nworkers + 1, k = worker_id + 1, total = end - start
    sub r10d, r9d               ; total
    lea r11d, [r8d + 1]         ; T (2..5)

    ; stripe_start = start + (total * k) / T
    lea eax, [r12d + 1]
    imul rax, r10
    xor edx, edx
    div r11
    lea edi, [r9d + eax]        ; stripe_start

    ; stripe_end = start + (total * (k + 1)) / T
    lea eax, [r12d + 2]
    imul rax, r10
    xor edx, edx
    div r11
    lea esi, [r9d + eax]        ; stripe_end

    cmp edi, esi
    jae .job_done

    mov rdx, rcx                ; user_ctx
    call rbx                    ; fn_ptr(stripe_start, stripe_end, user_ctx)

.job_done:
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_lock

    dec dword [rel g_job_remaining]
    jnz .unlock_next
    lea rdi, [rel g_done_cond]
    call _pthread_cond_signal

.unlock_next:
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_unlock
    jmp .wait_loop

.exit_now:
    xor eax, eax
    lea rsp, [rbp - 32]
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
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
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    and rsp, -16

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

    lea rdi, [rel g_pool_mtx]
    xor esi, esi
    call _pthread_mutex_init
    test eax, eax
    jnz .fail

    lea rdi, [rel g_job_cond]
    xor esi, esi
    call _pthread_cond_init
    test eax, eax
    jnz .fail

    lea rdi, [rel g_done_cond]
    xor esi, esi
    call _pthread_cond_init
    test eax, eax
    jnz .fail

    xor r12d, r12d
.spawn_loop:
    cmp r12d, ebx
    jae .spawn_done

    lea rdi, [rel g_worker_pthreads]
    lea rdi, [rdi + r12 * 8]
    xor esi, esi                ; attr = NULL
    lea rdx, [rel worker_entry]
    mov rcx, r12                ; arg = (void*)worker_id
    call _pthread_create
    test eax, eax
    jnz .spawn_done

    inc r12d
    jmp .spawn_loop

.spawn_done:
    mov [rel g_thread_count], r12d
    test r12d, r12d
    jz .ret_cnt
    mov dword [rel g_pool_initialized], 1
.ret_cnt:
    mov eax, r12d
    jmp .done

.fail:
    xor eax, eax
.done:
    lea rsp, [rbp - 16]
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; threads_shutdown()
; Signals all workers to exit, joins every pthread, destroys sync primitives.
; ============================================================================
threads_shutdown:
    cmp dword [rel g_pool_initialized], 0
    je .ret_fast

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    and rsp, -16

    mov ebx, [rel g_thread_count]

    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_lock
    mov dword [rel g_pool_shutdown], 1
    inc dword [rel g_pool_epoch]
    lea rdi, [rel g_job_cond]
    call _pthread_cond_broadcast
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_unlock

    xor r12d, r12d
.join_loop:
    cmp r12d, ebx
    jae .join_done
    lea rax, [rel g_worker_pthreads]
    mov rdi, [rax + r12 * 8]
    xor esi, esi
    call _pthread_join
    inc r12d
    jmp .join_loop

.join_done:
    lea rdi, [rel g_done_cond]
    call _pthread_cond_destroy
    lea rdi, [rel g_job_cond]
    call _pthread_cond_destroy
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_destroy

    mov dword [rel g_thread_count], 0
    mov dword [rel g_pool_initialized], 0
    mov dword [rel g_pool_shutdown], 0
    mov dword [rel g_pool_epoch], 0
    mov dword [rel g_pool_busy], 0

    lea rsp, [rbp - 16]
    pop r12
    pop rbx
    pop rbp
.ret_fast:
    ret

; ============================================================================
; threads_parallel_for(edi=start, esi=end, rdx=fn_ptr, rcx=user_ctx)
; Splits [start, end) across active pthread workers + calling thread.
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

    ; Re-entrancy guard (nested parallel_for runs inline safely)
    mov r8d, 1
    xchg [rel g_pool_busy], r8d
    test r8d, r8d
    jnz .run_inline

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    and rsp, -16

    mov r12d, edi               ; start
    mov r13d, esi               ; end
    mov r14, rdx                ; fn_ptr
    mov r15, rcx                ; user_ctx
    mov ebx, [rel g_thread_count]

    ; Publish job under mutex and wake all workers
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_lock

    mov [rel g_job_start], r12d
    mov [rel g_job_end], r13d
    mov [rel g_job_fn], r14
    mov [rel g_job_ctx], r15
    mov [rel g_job_nworkers], ebx
    mov [rel g_job_remaining], ebx
    inc dword [rel g_pool_epoch]

    lea rdi, [rel g_job_cond]
    call _pthread_cond_broadcast

    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_unlock

    ; Calling thread executes stripe 0: [start, start + total / (W + 1))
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
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_lock
.wait_cond:
    cmp dword [rel g_job_remaining], 0
    je .all_done
    lea rdi, [rel g_done_cond]
    lea rsi, [rel g_pool_mtx]
    call _pthread_cond_wait
    jmp .wait_cond

.all_done:
    lea rdi, [rel g_pool_mtx]
    call _pthread_mutex_unlock
    mov dword [rel g_pool_busy], 0

    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.run_inline:
    mov rax, rdx
    mov rdx, rcx
    jmp rax

.ret_empty:
    ret
