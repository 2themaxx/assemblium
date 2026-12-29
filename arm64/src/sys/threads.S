// Translated from src/sys/threads.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/sys/threads.asm - Pure x86-64 Raw Linux clone + futex Worker Thread Pool
// Zero C, zero libc, zero libpthread.
//
// Exports:
//   threads_init(edi=num_workers) -> eax = active worker count
//   threads_shutdown()
//   threads_get_count() -> eax = active worker count
//   threads_parallel_for(edi=start, esi=end, rdx=fn_ptr, rcx=user_ctx)

.section .bss, "aw", %nobits
.balign 64
.balign 64
.global g_thread_count
g_thread_count:
    .skip 4
g_pool_initialized:
    .skip 4
g_pool_shutdown:
    .skip 4
g_pool_busy:
    .skip 4

.balign 64
g_pool_epoch:
    .skip 4
g_job_start:
    .skip 4
g_job_end:
    .skip 4
g_job_nworkers:
    .skip 4
g_job_fn:
    .skip 8
g_job_ctx:
    .skip 8

.balign 64
g_job_remaining:
    .skip 4
    .skip 60

.balign 64
g_worker_stacks:
    .skip 32
g_worker_tids:
    .skip 16

.section .text, "ax", %progbits
.balign 16

.global threads_init
.global threads_shutdown
.global threads_get_count
.global threads_parallel_for

// ============================================================================
// threads_get_count() -> eax = active worker count (0..4)
// ============================================================================
threads_get_count:
    adrp x16, g_thread_count
    add x16, x16, :lo12:g_thread_count
    ldar w8, [x16]
    return

// ============================================================================
// threads_init(edi=num_workers) -> eax = active worker count
// Idempotent; spawns min(num_workers, 4) raw clone() workers with 64KB stacks.
// ============================================================================
threads_init:
    adrp x16, g_pool_initialized
    add x16, x16, :lo12:g_pool_initialized
    ldar w14, [x16]
    cbz w14, threads_init.do_init
    adrp x16, g_thread_count
    add x16, x16, :lo12:g_thread_count
    ldar w8, [x16]
    return

threads_init.do_init:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov w19, w0
    cmp w19, #0
    b.gt threads_init.clamp_max
    mov w19, #4    // mov ebx, THREADS_MAX_WORKERS
threads_init.clamp_max:
    cmp w19, #4    // cmp ebx, THREADS_MAX_WORKERS
    b.ls threads_init.reset_state
    mov w19, #4    // mov ebx, THREADS_MAX_WORKERS

threads_init.reset_state:
    adrp x16, g_pool_shutdown
    add x16, x16, :lo12:g_pool_shutdown
    stlr wzr, [x16]
    adrp x16, g_pool_epoch
    add x16, x16, :lo12:g_pool_epoch
    stlr wzr, [x16]
    adrp x16, g_job_remaining
    add x16, x16, :lo12:g_job_remaining
    stlr wzr, [x16]
    adrp x16, g_pool_busy
    add x16, x16, :lo12:g_pool_busy
    stlr wzr, [x16]
    adrp x16, g_thread_count
    add x16, x16, :lo12:g_thread_count
    stlr wzr, [x16]

    mov w21, #0    // spawned worker index i = 0
threads_init.spawn_loop:
    cmp w21, w19
    b.hs threads_init.spawn_done

// Allocate 64 KB anonymous RW stack for worker i
    mov w0, #0
    mov w1, #0x10000    // mov esi, THREAD_STACK_SIZE
    mov w2, #3    // mov edx, PROT_RW
    mov w3, #34    // mov ecx, MAP_PRIV_ANON
    mov x4, #-1
    mov w5, #0
    call sys_mmap
    cmn x8, #4096
    b.hs threads_init.spawn_done    // mmap failed; stop spawning more workers

    adrp x3, g_worker_stacks
    add x3, x3, :lo12:g_worker_stacks
    str x8, [x3, x21, lsl #3]
    adrp x2, g_worker_tids
    add x2, x2, :lo12:g_worker_tids
    str wzr, [x2, x21, lsl #2]

// Prepare child's private stack top (16-byte aligned) and store worker_id there
    add x1, x8, #61440    // lea rsi, [rax + THREAD_STACK_SIZE - 16]
    add x1, x1, #4080
    str x21, [x1, #8]

// Raw Linux clone(CLONE_POOL_FLAGS, child_stack, &tid, &tid, 0)
// Child NEVER touches parent's stack: jumps directly to .child_trampoline!
    movz w0, #0xf00    // mov edi, CLONE_POOL_FLAGS
    movk w0, #0x35, lsl #16
// rsi = child_stack (already set)
    add x2, x2, x21, lsl #2
    mov x4, x2    // arm64 clone takes (flags, stack, ptid, tls, ctid)
    mov w9, #0
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt1:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt1
    dmb ish
    mov w8, #220
    syscall

    cmp x8, #0
    b.eq threads_init.child_trampoline    // rax == 0 -> we are the new worker thread on child_stack!
    b.mi threads_init.clone_failed    // negative -> error in parent

    add w21, w21, #1
    b threads_init.spawn_loop

threads_init.clone_failed:
// Unmap unused stack on clone error
    adrp x3, g_worker_stacks
    add x3, x3, :lo12:g_worker_stacks
    ldr x0, [x3, x21, lsl #3]
    str xzr, [x3, x21, lsl #3]
    mov w1, #0x10000    // mov esi, THREAD_STACK_SIZE
    call sys_munmap
    b threads_init.spawn_done

threads_init.spawn_done:
    adrp x16, g_thread_count
    add x16, x16, :lo12:g_thread_count
    stlr w21, [x16]
    cbz w21, threads_init.no_workers
    mov w14, #1
    adrp x16, g_pool_initialized
    add x16, x16, :lo12:g_pool_initialized
    stlr w14, [x16]
threads_init.no_workers:
    mov w8, w21
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Child thread entry point right after clone(2) syscall.
// Running strictly on the child's own 64 KB stack (16-byte aligned).
// ----------------------------------------------------------------------------
threads_init.child_trampoline:
    mov x28, x1    // the kernel only set the arm64 SP
    call rt_thread_start    // give the runtime helpers their own stack area
    ldr w21, [x28, #8]    // r12d = worker_id (0..3)
    mov w20, #0
    b worker_entry

// ============================================================================
// worker_entry (r12d = worker_id, 0..3)
// Waits on g_pool_epoch via short spin + FUTEX_WAIT_PRIVATE, executes stripe,
// atomically decrements g_job_remaining and wakes caller when 0.
// ============================================================================
worker_entry:
    mov w22, #0    // r13d = local_epoch = 0

worker_entry.wait_loop:
// Fast check for new epoch or shutdown
    adrp x16, g_pool_epoch
    add x16, x16, :lo12:g_pool_epoch
    ldar w8, [x16]
    cmp w8, w22
    b.ne worker_entry.have_epoch
    adrp x16, g_pool_shutdown
    add x16, x16, :lo12:g_pool_shutdown
    ldar w14, [x16]
    cbnz w14, worker_entry.exit_thread

// Brief user-space spin to avoid syscall latency on rapid frames
    mov w3, #512
worker_entry.spin:
    yield
    adrp x16, g_pool_epoch
    add x16, x16, :lo12:g_pool_epoch
    ldar w8, [x16]
    cmp w8, w22
    b.ne worker_entry.have_epoch
    adrp x16, g_pool_shutdown
    add x16, x16, :lo12:g_pool_shutdown
    ldar w14, [x16]
    cbnz w14, worker_entry.exit_thread
    subs w3, w3, #1
    b.ne worker_entry.spin

// Sleep in kernel via FUTEX_WAIT_PRIVATE(&g_pool_epoch, local_epoch)
    adrp x0, g_pool_epoch
    add x0, x0, :lo12:g_pool_epoch
    mov w1, #128    // mov esi, FUTEX_WAIT_PRIVATE
    mov w2, w22
    mov w9, #0
    mov w4, #0
    mov w5, #0
    mov w8, #98
    syscall
    b worker_entry.wait_loop

worker_entry.have_epoch:
    mov w22, w8
    adrp x16, g_pool_shutdown
    add x16, x16, :lo12:g_pool_shutdown
    ldar w14, [x16]
    cbnz w14, worker_entry.exit_thread

// Execute this worker's stripe if r12d < g_job_nworkers
    adrp x16, g_job_nworkers
    add x16, x16, :lo12:g_job_nworkers
    ldar w4, [x16]
    cmp w21, w4
    b.hs worker_entry.job_done

// T = nworkers + 1, k = worker_id + 1, total = end - start
    adrp x16, g_job_start
    add x16, x16, :lo12:g_job_start
    ldar w5, [x16]
    adrp x16, g_job_end
    add x16, x16, :lo12:g_job_end
    ldar w9, [x16]
    sub w9, w9, w5    // total (positive)
    add w3, w4, #1    // T (2..5)

// stripe_start = start + (total * k) / T
    add w8, w21, #1    // k
    mul x8, x9, x8    // total * k
    mov w2, #0
    udiv x12, x8, x3    // rax = (total * k) / T
    msub x2, x12, x3, x8
    mov x8, x12
    add w0, w5, w8    // stripe_start

// stripe_end = start + (total * (k + 1)) / T
    add w8, w21, #2    // k + 1
    mul x8, x9, x8
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    add w1, w5, w8    // stripe_end

    cmp w0, w1
    b.hs worker_entry.job_done

    adrp x16, g_job_ctx
    add x16, x16, :lo12:g_job_ctx
    ldar x2, [x16]
    adrp x16, g_job_fn
    add x16, x16, :lo12:g_job_fn
    ldar x8, [x16]
    callr x8

worker_entry.job_done:
// Atomically decrement g_job_remaining; wake caller if we hit 0
    mov w8, #-1
    adrp x16, g_job_remaining
    add x16, x16, :lo12:g_job_remaining
.Lt2:
    ldaxr w14, [x16]
    add w15, w14, w8
    stlxr w13, w15, [x16]
    cbnz w13, .Lt2
    dmb ish
    mov w8, w14
    cmp w8, #1
    b.ne worker_entry.wait_loop

    adrp x0, g_job_remaining
    add x0, x0, :lo12:g_job_remaining
    mov w1, #129    // mov esi, FUTEX_WAKE_PRIVATE
    mov w2, #1
    mov w9, #0
    mov w4, #0
    mov w5, #0
    mov w8, #98
    syscall
    b worker_entry.wait_loop

worker_entry.exit_thread:
// Terminate ONLY this worker thread with zero stack accesses.
// Kernel CLONE_CHILD_CLEARTID clears g_worker_tids[id] and wakes parent.
    mov w0, #0
    mov w8, #93
    syscall
    brk #0

// ============================================================================
// threads_shutdown()
// Signals all workers to exit via futex, waits until kernel clears each TID,
// and unmaps all 64 KB worker stacks cleanly.
// ============================================================================
threads_shutdown:
    adrp x16, g_pool_initialized
    add x16, x16, :lo12:g_pool_initialized
    ldar w14, [x16]
    cbz w14, threads_shutdown.ret_fast

    stp x21, x19, [x28, #-16]!

    adrp x16, g_thread_count
    add x16, x16, :lo12:g_thread_count
    ldar w19, [x16]

// Signal shutdown and wake every sleeping worker
    mov w14, #1
    adrp x16, g_pool_shutdown
    add x16, x16, :lo12:g_pool_shutdown
    stlr w14, [x16]
    mov w12, #1
    adrp x16, g_pool_epoch
    add x16, x16, :lo12:g_pool_epoch
.Lt3:
    ldaxr w14, [x16]
    add w15, w14, w12
    stlxr w13, w15, [x16]
    cbnz w13, .Lt3
    dmb ish

    adrp x0, g_pool_epoch
    add x0, x0, :lo12:g_pool_epoch
    mov w1, #129    // mov esi, FUTEX_WAKE_PRIVATE
    mov w2, #16
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call sys_futex

// Wait for each worker's TID to be cleared by kernel CLONE_CHILD_CLEARTID
    mov w21, #0
threads_shutdown.join_loop:
    cmp w21, w19
    b.hs threads_shutdown.join_done

threads_shutdown.wait_tid:
    adrp x0, g_worker_tids
    add x0, x0, :lo12:g_worker_tids
    add x0, x0, x21, lsl #2
    ldr w2, [x0]
    cbz w2, threads_shutdown.unmap_stack
// Wait on shared futex (kernel CLONE_CHILD_CLEARTID wakes FUTEX_WAKE)
    mov w1, #0    // mov esi, FUTEX_WAIT
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call sys_futex
    b threads_shutdown.wait_tid

threads_shutdown.unmap_stack:
    adrp x3, g_worker_stacks
    add x3, x3, :lo12:g_worker_stacks
    ldr x0, [x3, x21, lsl #3]
    cbz x0, threads_shutdown.next_join
    str xzr, [x3, x21, lsl #3]
    mov w1, #0x10000    // mov esi, THREAD_STACK_SIZE
    call sys_munmap

threads_shutdown.next_join:
    add w21, w21, #1
    b threads_shutdown.join_loop

threads_shutdown.join_done:
    adrp x16, g_thread_count
    add x16, x16, :lo12:g_thread_count
    stlr wzr, [x16]
    adrp x16, g_pool_initialized
    add x16, x16, :lo12:g_pool_initialized
    stlr wzr, [x16]
    adrp x16, g_pool_shutdown
    add x16, x16, :lo12:g_pool_shutdown
    stlr wzr, [x16]
    adrp x16, g_pool_epoch
    add x16, x16, :lo12:g_pool_epoch
    stlr wzr, [x16]
    adrp x16, g_pool_busy
    add x16, x16, :lo12:g_pool_busy
    stlr wzr, [x16]

    ldp x21, x19, [x28], #16
threads_shutdown.ret_fast:
    return

// ============================================================================
// threads_parallel_for(edi=start, esi=end, rdx=fn_ptr, rcx=user_ctx)
// Splits [start, end) evenly across active workers + calling thread.
// Calls fn_ptr(edi=stripe_start, esi=stripe_end, rdx=user_ctx).
// Runs inline safely if pool uninitialized, end - start < 8, or nested call.
// ============================================================================
threads_parallel_for:
    cbz x2, threads_parallel_for.ret_empty
    cmp w0, w1
    b.ge threads_parallel_for.ret_empty

    mov w8, w1
    sub w8, w8, w0    // total = end - start
    cmp w8, #8
    b.lt threads_parallel_for.run_inline
    adrp x16, g_thread_count
    add x16, x16, :lo12:g_thread_count
    ldar w14, [x16]
    cbz w14, threads_parallel_for.run_inline

// Guard against nested parallel_for calls (re-entrancy runs inline)
    mov w4, #1
    adrp x16, g_pool_busy
    add x16, x16, :lo12:g_pool_busy
.Lt4:
    ldaxr w14, [x16]
    stlxr w13, w4, [x16]
    cbnz w13, .Lt4
    dmb ish
    mov w4, w14
    cbnz w4, threads_parallel_for.run_inline

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov w21, w0    // start
    mov w22, w1    // end
    mov x23, x2    // fn_ptr
    mov x24, x3    // user_ctx
    adrp x16, g_thread_count    // W = active workers (1..4)
    add x16, x16, :lo12:g_thread_count
    ldar w19, [x16]

// Publish job descriptor
    adrp x16, g_job_start
    add x16, x16, :lo12:g_job_start
    stlr w21, [x16]
    adrp x16, g_job_end
    add x16, x16, :lo12:g_job_end
    stlr w22, [x16]
    adrp x16, g_job_fn
    add x16, x16, :lo12:g_job_fn
    stlr x23, [x16]
    adrp x16, g_job_ctx
    add x16, x16, :lo12:g_job_ctx
    stlr x24, [x16]
    adrp x16, g_job_nworkers
    add x16, x16, :lo12:g_job_nworkers
    stlr w19, [x16]
    adrp x16, g_job_remaining
    add x16, x16, :lo12:g_job_remaining
    stlr w19, [x16]

// Advance epoch (lock inc provides full release barrier on x86-64)
    mov w12, #1
    adrp x16, g_pool_epoch
    add x16, x16, :lo12:g_pool_epoch
.Lt5:
    ldaxr w14, [x16]
    add w15, w14, w12
    stlxr w13, w15, [x16]
    cbnz w13, .Lt5
    dmb ish

// Wake all workers via FUTEX_WAKE_PRIVATE
    adrp x0, g_pool_epoch
    add x0, x0, :lo12:g_pool_epoch
    mov w1, #129    // mov esi, FUTEX_WAKE_PRIVATE
    mov w2, w19
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call sys_futex

// Calling thread executes stripe 0: [start, start + total / (W + 1))
    mov w8, w22
    sub w8, w8, w21    // total
    add w3, w19, #1    // T = W + 1
    mov w2, #0
    mov w15, w3    // eax = total / T
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w0, w21    // stripe 0 start
    add w1, w21, w8    // stripe 0 end
    mov x2, x24    // user_ctx
    cmp w0, w1
    b.hs threads_parallel_for.wait_workers
    callr x23

threads_parallel_for.wait_workers:
// Spin briefly before sleeping on futex
    mov w3, #4096
threads_parallel_for.w_spin:
    adrp x16, g_job_remaining
    add x16, x16, :lo12:g_job_remaining
    ldar w8, [x16]
    cbz w8, threads_parallel_for.all_done
    yield
    subs w3, w3, #1
    b.ne threads_parallel_for.w_spin

threads_parallel_for.w_futex:
    adrp x16, g_job_remaining
    add x16, x16, :lo12:g_job_remaining
    ldar w2, [x16]
    cbz w2, threads_parallel_for.all_done
    adrp x0, g_job_remaining
    add x0, x0, :lo12:g_job_remaining
    mov w1, #128    // mov esi, FUTEX_WAIT_PRIVATE
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call sys_futex
    b threads_parallel_for.w_futex

threads_parallel_for.all_done:
    adrp x16, g_pool_busy
    add x16, x16, :lo12:g_pool_busy
    stlr wzr, [x16]
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

threads_parallel_for.run_inline:
    mov x8, x2    // fn_ptr
    mov x2, x3    // user_ctx
    br x8    // tail-call fn_ptr(edi=start, esi=end, rdx=user_ctx)

threads_parallel_for.ret_empty:
    return
