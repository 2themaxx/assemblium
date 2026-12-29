; src/sys/threads.asm - Pure x86-64 Raw Linux clone + futex Worker Thread Pool
; Zero C, zero libc, zero libpthread.
;
; Exports:
;   threads_init(edi=num_workers) -> eax = active worker count
;   threads_shutdown()
;   threads_get_count() -> eax = active worker count
;   threads_parallel_for(edi=start, esi=end, rdx=fn_ptr, rcx=user_ctx)

%include "syscall.inc"

extern sys_mmap, sys_munmap, sys_futex
extern g_sys_syscall_count
%ifdef AARCH64
extern rt_thread_start
%endif

%define THREADS_MAX_WORKERS     4
%define THREAD_STACK_SIZE       65536
%define CLONE_PARENT_SETTID     0x00100000
%define CLONE_CHILD_CLEARTID    0x00200000
%define CLONE_POOL_FLAGS        (CLONE_THREAD_FLAGS | CLONE_PARENT_SETTID | CLONE_CHILD_CLEARTID)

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
g_worker_stacks:    resq THREADS_MAX_WORKERS
g_worker_tids:      resd THREADS_MAX_WORKERS

section .text

global threads_init, threads_shutdown, threads_get_count, threads_parallel_for

; ============================================================================
; threads_get_count() -> eax = active worker count (0..4)
; ============================================================================
threads_get_count:
    mov eax, [rel g_thread_count]
    ret

; ============================================================================
; threads_init(edi=num_workers) -> eax = active worker count
; Idempotent; spawns min(num_workers, 4) raw clone() workers with 64KB stacks.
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
    push r14
    push r15

    mov ebx, edi
    test ebx, ebx
    jg .clamp_max
    mov ebx, THREADS_MAX_WORKERS
.clamp_max:
    cmp ebx, THREADS_MAX_WORKERS
    jbe .reset_state
    mov ebx, THREADS_MAX_WORKERS

.reset_state:
    mov dword [rel g_pool_shutdown], 0
    mov dword [rel g_pool_epoch], 0
    mov dword [rel g_job_remaining], 0
    mov dword [rel g_pool_busy], 0
    mov dword [rel g_thread_count], 0

    xor r12d, r12d              ; spawned worker index i = 0
.spawn_loop:
    cmp r12d, ebx
    jae .spawn_done

    ; Allocate 64 KB anonymous RW stack for worker i
    xor edi, edi
    mov esi, THREAD_STACK_SIZE
    mov edx, PROT_RW
    mov ecx, MAP_PRIV_ANON
    mov r8, -1
    xor r9d, r9d
    call sys_mmap
    cmp rax, -4096
    jae .spawn_done             ; mmap failed; stop spawning more workers

    lea rcx, [rel g_worker_stacks]
    mov [rcx + r12 * 8], rax
    lea rdx, [rel g_worker_tids]
    mov dword [rdx + r12 * 4], 0

    ; Prepare child's private stack top (16-byte aligned) and store worker_id there
    lea rsi, [rax + THREAD_STACK_SIZE - 16]
    mov [rsi + 8], r12

    ; Raw Linux clone(CLONE_POOL_FLAGS, child_stack, &tid, &tid, 0)
    ; Child NEVER touches parent's stack: jumps directly to .child_trampoline!
    mov edi, CLONE_POOL_FLAGS
    ; rsi = child_stack (already set)
    lea rdx, [rdx + r12 * 4]
%ifdef AARCH64
    mov r8, rdx                 ; arm64 clone takes (flags, stack, ptid, tls, ctid)
    xor r10d, r10d
%else
    mov r10, rdx
    xor r8d, r8d
%endif
    lock inc qword [rel g_sys_syscall_count]
    mov eax, SYS_clone
    syscall

    test rax, rax
    jz .child_trampoline        ; rax == 0 -> we are the new worker thread on child_stack!
    js .clone_failed            ; negative -> error in parent

    inc r12d
    jmp .spawn_loop

.clone_failed:
    ; Unmap unused stack on clone error
    lea rcx, [rel g_worker_stacks]
    mov rdi, [rcx + r12 * 8]
    mov qword [rcx + r12 * 8], 0
    mov esi, THREAD_STACK_SIZE
    call sys_munmap
    jmp .spawn_done

.spawn_done:
    mov [rel g_thread_count], r12d
    test r12d, r12d
    jz .no_workers
    mov dword [rel g_pool_initialized], 1
.no_workers:
    mov eax, r12d
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; Child thread entry point right after clone(2) syscall.
; Running strictly on the child's own 64 KB stack (16-byte aligned).
; ----------------------------------------------------------------------------
.child_trampoline:
%ifdef AARCH64
    mov rsp, rsi                ; the kernel only set the arm64 SP
    call rt_thread_start        ; give the runtime helpers their own stack area
%endif
    mov r12d, [rsp + 8]         ; r12d = worker_id (0..3)
    xor ebp, ebp
    jmp worker_entry

; ============================================================================
; worker_entry (r12d = worker_id, 0..3)
; Waits on g_pool_epoch via short spin + FUTEX_WAIT_PRIVATE, executes stripe,
; atomically decrements g_job_remaining and wakes caller when 0.
; ============================================================================
worker_entry:
    xor r13d, r13d              ; r13d = local_epoch = 0

.wait_loop:
    ; Fast check for new epoch or shutdown
    mov eax, [rel g_pool_epoch]
    cmp eax, r13d
    jne .have_epoch
    cmp dword [rel g_pool_shutdown], 0
    jne .exit_thread

    ; Brief user-space spin to avoid syscall latency on rapid frames
    mov ecx, 512
.spin:
    pause
    mov eax, [rel g_pool_epoch]
    cmp eax, r13d
    jne .have_epoch
    cmp dword [rel g_pool_shutdown], 0
    jne .exit_thread
    dec ecx
    jnz .spin

    ; Sleep in kernel via FUTEX_WAIT_PRIVATE(&g_pool_epoch, local_epoch)
    lea rdi, [rel g_pool_epoch]
    mov esi, FUTEX_WAIT_PRIVATE
    mov edx, r13d
    xor r10d, r10d
    xor r8d, r8d
    xor r9d, r9d
    mov eax, SYS_futex
    syscall
    jmp .wait_loop

.have_epoch:
    mov r13d, eax
    cmp dword [rel g_pool_shutdown], 0
    jne .exit_thread

    ; Execute this worker's stripe if r12d < g_job_nworkers
    mov r8d, [rel g_job_nworkers]
    cmp r12d, r8d
    jae .job_done

    ; T = nworkers + 1, k = worker_id + 1, total = end - start
    mov r9d, [rel g_job_start]
    mov r10d, [rel g_job_end]
    sub r10d, r9d               ; total (positive)
    lea ecx, [r8d + 1]          ; T (2..5)

    ; stripe_start = start + (total * k) / T
    lea eax, [r12d + 1]         ; k
    imul rax, r10               ; total * k
    xor edx, edx
    div rcx                     ; rax = (total * k) / T
    lea edi, [r9d + eax]        ; stripe_start

    ; stripe_end = start + (total * (k + 1)) / T
    lea eax, [r12d + 2]         ; k + 1
    imul rax, r10
    xor edx, edx
    div rcx
    lea esi, [r9d + eax]        ; stripe_end

    cmp edi, esi
    jae .job_done

    mov rdx, [rel g_job_ctx]
    mov rax, [rel g_job_fn]
    call rax

.job_done:
    ; Atomically decrement g_job_remaining; wake caller if we hit 0
    mov eax, -1
    lock xadd [rel g_job_remaining], eax
    cmp eax, 1
    jne .wait_loop

    lea rdi, [rel g_job_remaining]
    mov esi, FUTEX_WAKE_PRIVATE
    mov edx, 1
    xor r10d, r10d
    xor r8d, r8d
    xor r9d, r9d
    mov eax, SYS_futex
    syscall
    jmp .wait_loop

.exit_thread:
    ; Terminate ONLY this worker thread with zero stack accesses.
    ; Kernel CLONE_CHILD_CLEARTID clears g_worker_tids[id] and wakes parent.
    xor edi, edi
    mov eax, SYS_exit
    syscall
    hlt

; ============================================================================
; threads_shutdown()
; Signals all workers to exit via futex, waits until kernel clears each TID,
; and unmaps all 64 KB worker stacks cleanly.
; ============================================================================
threads_shutdown:
    cmp dword [rel g_pool_initialized], 0
    je .ret_fast

    push rbx
    push r12

    mov ebx, [rel g_thread_count]

    ; Signal shutdown and wake every sleeping worker
    mov dword [rel g_pool_shutdown], 1
    lock inc dword [rel g_pool_epoch]

    lea rdi, [rel g_pool_epoch]
    mov esi, FUTEX_WAKE_PRIVATE
    mov edx, 16
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call sys_futex

    ; Wait for each worker's TID to be cleared by kernel CLONE_CHILD_CLEARTID
    xor r12d, r12d
.join_loop:
    cmp r12d, ebx
    jae .join_done

.wait_tid:
    lea rdi, [rel g_worker_tids]
    lea rdi, [rdi + r12 * 4]
    mov edx, [rdi]
    test edx, edx
    jz .unmap_stack
    ; Wait on shared futex (kernel CLONE_CHILD_CLEARTID wakes FUTEX_WAKE)
    mov esi, FUTEX_WAIT
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call sys_futex
    jmp .wait_tid

.unmap_stack:
    lea rcx, [rel g_worker_stacks]
    mov rdi, [rcx + r12 * 8]
    test rdi, rdi
    jz .next_join
    mov qword [rcx + r12 * 8], 0
    mov esi, THREAD_STACK_SIZE
    call sys_munmap

.next_join:
    inc r12d
    jmp .join_loop

.join_done:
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
; Splits [start, end) evenly across active workers + calling thread.
; Calls fn_ptr(edi=stripe_start, esi=stripe_end, rdx=user_ctx).
; Runs inline safely if pool uninitialized, end - start < 8, or nested call.
; ============================================================================
threads_parallel_for:
    test rdx, rdx
    jz .ret_empty
    cmp edi, esi
    jge .ret_empty

    mov eax, esi
    sub eax, edi                ; total = end - start
    cmp eax, 8
    jl .run_inline
    cmp dword [rel g_thread_count], 0
    je .run_inline

    ; Guard against nested parallel_for calls (re-entrancy runs inline)
    mov r8d, 1
    xchg [rel g_pool_busy], r8d
    test r8d, r8d
    jnz .run_inline

    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12d, edi               ; start
    mov r13d, esi               ; end
    mov r14, rdx                ; fn_ptr
    mov r15, rcx                ; user_ctx
    mov ebx, [rel g_thread_count] ; W = active workers (1..4)

    ; Publish job descriptor
    mov [rel g_job_start], r12d
    mov [rel g_job_end], r13d
    mov [rel g_job_fn], r14
    mov [rel g_job_ctx], r15
    mov [rel g_job_nworkers], ebx
    mov [rel g_job_remaining], ebx

    ; Advance epoch (lock inc provides full release barrier on x86-64)
    lock inc dword [rel g_pool_epoch]

    ; Wake all workers via FUTEX_WAKE_PRIVATE
    lea rdi, [rel g_pool_epoch]
    mov esi, FUTEX_WAKE_PRIVATE
    mov edx, ebx
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call sys_futex

    ; Calling thread executes stripe 0: [start, start + total / (W + 1))
    mov eax, r13d
    sub eax, r12d               ; total
    lea ecx, [ebx + 1]          ; T = W + 1
    xor edx, edx
    div ecx                     ; eax = total / T
    mov edi, r12d               ; stripe 0 start
    lea esi, [r12d + eax]       ; stripe 0 end
    mov rdx, r15                ; user_ctx
    cmp edi, esi
    jae .wait_workers
    call r14

.wait_workers:
    ; Spin briefly before sleeping on futex
    mov ecx, 4096
.w_spin:
    mov eax, [rel g_job_remaining]
    test eax, eax
    jz .all_done
    pause
    dec ecx
    jnz .w_spin

.w_futex:
    mov edx, [rel g_job_remaining]
    test edx, edx
    jz .all_done
    lea rdi, [rel g_job_remaining]
    mov esi, FUTEX_WAIT_PRIVATE
    xor ecx, ecx
    xor r8d, r8d
    xor r9d, r9d
    call sys_futex
    jmp .w_futex

.all_done:
    mov dword [rel g_pool_busy], 0
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.run_inline:
    mov rax, rdx                ; fn_ptr
    mov rdx, rcx                ; user_ctx
    jmp rax                     ; tail-call fn_ptr(edi=start, esi=end, rdx=user_ctx)

.ret_empty:
    ret
