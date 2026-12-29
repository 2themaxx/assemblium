// Translated from src/sys.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/sys.asm - Raw Linux x86-64 syscall wrappers & telemetry helpers
// Zero libc, zero external libraries.

.section .rodata, "a", %progbits
.balign 8
proc_status_path:
    .ascii "/proc/self/status"
    .byte 0
proc_exe_path:
    .ascii "/proc/self/exe"
    .byte 0
vmrss_key:
    .ascii "VmRSS:"
    .byte 0

// Classic BPF strict syscall allowlist for --sandbox (zero libseccomp)
// struct sock_filter { uint16_t code; uint8_t jt; uint8_t jf; uint32_t k; }

.balign 8
seccomp_bpf_insns:
    .hword 32
    .byte 0, 0
    .word 4
    .hword 21
    .byte 1, 0
    .word 0xc00000b7
    .hword 6
    .byte 0, 0
    .word 0x80000000
    .hword 32
    .byte 0, 0
    .word 0
    .hword 21
    .byte 43, 0
    .word 63
    .hword 21
    .byte 42, 0
    .word 64
    .hword 21
    .byte 41, 0
    .word 57
    .hword 21
    .byte 40, 0
    .word 79
    .hword 21
    .byte 39, 0
    .word 80
    .hword 21
    .byte 38, 0
    .word 73
    .hword 21
    .byte 37, 0
    .word 62
    .hword 21
    .byte 36, 0
    .word 222
    .hword 21
    .byte 35, 0
    .word 226
    .hword 21
    .byte 34, 0
    .word 215
    .hword 21
    .byte 33, 0
    .word 29
    .hword 21
    .byte 32, 0
    .word 67
    .hword 21
    .byte 31, 0
    .word 68
    .hword 21
    .byte 30, 0
    .word 124
    .hword 21
    .byte 29, 0
    .word 101
    .hword 21
    .byte 28, 0
    .word 172
    .hword 21
    .byte 27, 0
    .word 198
    .hword 21
    .byte 26, 0
    .word 203
    .hword 21
    .byte 25, 0
    .word 242
    .hword 21
    .byte 24, 0
    .word 206
    .hword 21
    .byte 23, 0
    .word 207
    .hword 21
    .byte 22, 0
    .word 211
    .hword 21
    .byte 21, 0
    .word 212
    .hword 21
    .byte 20, 0
    .word 210
    .hword 21
    .byte 19, 0
    .word 200
    .hword 21
    .byte 18, 0
    .word 201
    .hword 21
    .byte 17, 0
    .word 204
    .hword 21
    .byte 16, 0
    .word 208
    .hword 21
    .byte 15, 0
    .word 220
    .hword 21
    .byte 14, 0
    .word 93
    .hword 21
    .byte 13, 0
    .word 25
    .hword 21
    .byte 12, 0
    .word 82
    .hword 21
    .byte 11, 0
    .word 46
    .hword 21
    .byte 10, 0
    .word 98
    .hword 21
    .byte 9, 0
    .word 61
    .hword 21
    .byte 8, 0
    .word 113
    .hword 21
    .byte 7, 0
    .word 94
    .hword 21
    .byte 6, 0
    .word 56
    .hword 21
    .byte 5, 0
    .word 34
    .hword 21
    .byte 4, 0
    .word 35
    .hword 21
    .byte 3, 0
    .word 38
    .hword 21
    .byte 2, 0
    .word 278
    .hword 21
    .byte 1, 0
    .word 279
    .hword 6
    .byte 0, 0
    .word 0x80000000
    .hword 6
    .byte 0, 0
    .word 0x7fff0000
// [0] Load seccomp_data.arch (offset 4)
// [1] If arch == AUDIT_ARCH_X86_64, skip kill to [3]
// [2] Wrong arch -> KILL_PROCESS
// [3] Load seccomp_data.nr (offset 0)
// [4..46] 43 allowlisted Linux x86-64 syscalls -> jump to [48] ALLOW
// [47] Default: KILL_PROCESS (blocks execve, ptrace, fork, mount, etc.)
// [48] ALLOW

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_sys_syscall_count:
    .skip 8
g_sys_sandbox_active:
    .skip 4
    .skip 4

.section .text, "ax", %progbits
.balign 16

.global sys_read
.global sys_write
.global sys_openat
.global sys_close
.global sys_lseek
.global sys_mmap
.global sys_mprotect
.global sys_munmap
.global sys_poll
.global sys_socket
.global sys_connect
.global sys_accept
.global sys_sendto
.global sys_recvfrom
.global sys_bind
.global sys_listen
.global sys_setsockopt
.global sys_shutdown
.global sys_getsockname
.global sys_exit
.global sys_exit_group
.global sys_clock_gettime
.global sys_getrandom
.global sys_stat
.global sys_fstat
.global sys_fcntl
.global sys_nanosleep
.global sys_getpid
.global sys_prctl
.global sys_seccomp
.global sys_futex
.global sys_sched_yield
.global sys_socketpair
.global sys_sendmsg
.global sys_recvmsg
.global sys_fork
.global sys_wait4
.global sys_kill
.global sys_ftruncate
.global sys_memfd_create
.global sys_unshare
.global sys_ioctl
.global sys_pread64
.global sys_pwrite64
.global sys_fsync
.global sys_getdents64
.global sys_mkdirat
.global sys_unlinkat
.global sys_renameat
.global sys_landlock_create_ruleset
.global sys_landlock_add_rule
.global sys_landlock_restrict_self
.global sys_install_seccomp_sandbox
.global sys_test_seccomp_violation
.global g_sys_syscall_count
.global g_sys_sandbox_active
.global sys_write_all
.global sys_read_full
.global sys_now_us
.global sys_now_unix_sec
.global sys_get_rss_kb
.global sys_get_self_size

// ----------------------------------------------------------------------------
// Thin Linux x86-64 syscall wrappers (System V AMD64 -> kernel ABI)
// Kernel uses: rax=num, rdi, rsi, rdx, r10, r8, r9; clobbers rcx, r11
// ----------------------------------------------------------------------------

sys_read:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt1:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt1
    dmb ish
    mov w8, #63
    syscall
    return

sys_write:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt2:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt2
    dmb ish
    mov w8, #64
    syscall
    return

sys_openat:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt3:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt3
    dmb ish
    mov w8, #56
    mov x9, x3
    syscall
    return

sys_close:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt4:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt4
    dmb ish
    mov w8, #57
    syscall
    return

sys_lseek:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt5:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt5
    dmb ish
    mov w8, #62
    syscall
    return

sys_mmap:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt6:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt6
    dmb ish
    mov w8, #222
    mov x9, x3
    syscall
    return

// Data and instruction caches are separate on arm64: when a JIT page turns
// executable, clean the D-cache and drop stale I-cache lines first.
sys_mprotect:
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
1:  ldxr x14, [x16]
    add x14, x14, #1
    stxr w13, x14, [x16]
    cbnz w13, 1b
    tbz w2, #2, 4f                  // PROT_EXEC
    mrs x11, ctr_el0
    ubfx w12, w11, #16, #4
    mov w13, #4
    lsl w12, w13, w12               // D-cache line size
    and w11, w11, #15
    lsl w11, w13, w11               // I-cache line size
    add x15, x0, x1
    mov x14, x0
2:  dc cvau, x14
    add x14, x14, x12
    cmp x14, x15
    b.lo 2b
    dsb ish
    mov x14, x0
3:  ic ivau, x14
    add x14, x14, x11
    cmp x14, x15
    b.lo 3b
    dsb ish
    isb
4:  mov x8, #226
    syscall
    return

sys_munmap:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt7:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt7
    dmb ish
    mov w8, #215
    syscall
    return

// arm64 has no poll: ppoll(fds, nfds, timespec or NULL, NULL sigmask)
sys_poll:
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
1:  ldxr x14, [x16]
    add x14, x14, #1
    stxr w13, x14, [x16]
    cbnz w13, 1b
    mov x12, x0
    mov x13, x2
    sub sp, sp, #16
    mov x2, #0
    tbnz w13, #31, 2f               // negative timeout waits for ever
    mov w14, #1000
    udiv w15, w13, w14
    msub w14, w15, w14, w13
    mov w16, #0x4240
    movk w16, #0xf, lsl #16         // 1000000
    mul w14, w14, w16
    stp x15, x14, [sp]
    mov x2, sp
2:  mov x3, #0
    mov x14, x4
    mov x4, #0
    mov x8, #73
    svc #0
    add sp, sp, #16
    mov x8, x0
    mov x0, x12
    mov x2, x13
    mov x4, x14
    return

sys_socket:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt8:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt8
    dmb ish
    mov w8, #198
    syscall
    return

sys_connect:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt9:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt9
    dmb ish
    mov w8, #203
    syscall
    return

sys_accept:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt10:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt10
    dmb ish
    mov w9, #0    // accept4 flags
    mov w8, #242
    syscall
    return

sys_sendto:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt11:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt11
    dmb ish
    mov w8, #206
    mov x9, x3
    syscall
    return

sys_recvfrom:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt12:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt12
    dmb ish
    mov w8, #207
    mov x9, x3
    syscall
    return

sys_bind:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt13:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt13
    dmb ish
    mov w8, #200
    syscall
    return

sys_listen:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt14:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt14
    dmb ish
    mov w8, #201
    syscall
    return

sys_setsockopt:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt15:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt15
    dmb ish
    mov w8, #208
    mov x9, x3
    syscall
    return

sys_shutdown:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt16:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt16
    dmb ish
    mov w8, #210
    syscall
    return

sys_getsockname:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt17:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt17
    dmb ish
    mov w8, #204
    syscall
    return

sys_exit:
    mov w8, #94
    syscall
    mov w8, #93
    syscall
    brk #0

sys_exit_group:
    mov w8, #94
    syscall
    brk #0

sys_clock_gettime:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt18:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt18
    dmb ish
    mov w8, #113
    syscall
    return

sys_getrandom:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt19:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt19
    dmb ish
    mov w8, #278
    syscall
    return

// arm64 has no stat: newfstatat(AT_FDCWD, path, buf, 0). st_size is at 48 on both.
sys_stat:
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
1:  ldxr x14, [x16]
    add x14, x14, #1
    stxr w13, x14, [x16]
    cbnz w13, 1b
__stat:
    mov x12, x0
    mov x13, x1
    mov x14, x2
    mov x2, x1
    mov x1, x0
    mov x0, #-100
    mov x3, #0
    mov x8, #79
    svc #0
    mov x8, x0
    mov x0, x12
    mov x1, x13
    mov x2, x14
    return

sys_fstat:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt20:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt20
    dmb ish
    mov w8, #80
    syscall
    return

sys_fcntl:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt21:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt21
    dmb ish
    mov w8, #25
    syscall
    return

sys_nanosleep:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt22:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt22
    dmb ish
    mov w8, #101
    syscall
    return

sys_getpid:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt23:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt23
    dmb ish
    mov w8, #172
    syscall
    return

sys_prctl:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt24:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt24
    dmb ish
    mov w8, #167
    mov x9, x3
    syscall
    return

sys_seccomp:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt25:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt25
    dmb ish
    mov w8, #277
    syscall
    return

sys_futex:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt26:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt26
    dmb ish
    mov w8, #98
    mov x9, x3
    syscall
    return

sys_sched_yield:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt27:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt27
    dmb ish
    mov w8, #124
    syscall
    return

sys_socketpair:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt28:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt28
    dmb ish
    mov w8, #199
    mov x9, x3
    syscall
    return

sys_sendmsg:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt29:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt29
    dmb ish
    mov w8, #211
    syscall
    return

sys_recvmsg:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt30:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt30
    dmb ish
    mov w8, #212
    syscall
    return

// arm64 has no fork: clone(SIGCHLD, 0, 0, 0, 0)
sys_fork:
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
1:  ldxr x14, [x16]
    add x14, x14, #1
    stxr w13, x14, [x16]
    cbnz w13, 1b
    stp x0, x1, [sp, #-32]!
    stp x2, x4, [sp, #16]
    mov x0, #17
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov x8, #220
    svc #0
    mov x8, x0
    ldp x2, x4, [sp, #16]
    ldp x0, x1, [sp], #32
    return

sys_wait4:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt31:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt31
    dmb ish
    mov w8, #260
    mov x9, x3
    syscall
    return

sys_kill:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt32:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt32
    dmb ish
    mov w8, #129
    syscall
    return

sys_ftruncate:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt33:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt33
    dmb ish
    mov w8, #46
    syscall
    return

sys_memfd_create:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt34:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt34
    dmb ish
    mov w8, #279
    syscall
    return

sys_unshare:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt35:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt35
    dmb ish
    mov w8, #97
    syscall
    return

sys_landlock_create_ruleset:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt36:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt36
    dmb ish
    mov w8, #444
    syscall
    return

sys_landlock_add_rule:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt37:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt37
    dmb ish
    mov w8, #445
    mov x9, x3
    syscall
    return

sys_landlock_restrict_self:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt38:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt38
    dmb ish
    mov w8, #446
    syscall
    return

sys_ioctl:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt39:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt39
    dmb ish
    mov w8, #29
    syscall
    return

sys_pread64:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt40:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt40
    dmb ish
    mov w8, #67
    mov x9, x3
    syscall
    return

sys_pwrite64:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt41:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt41
    dmb ish
    mov w8, #68
    mov x9, x3
    syscall
    return

sys_fsync:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt42:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt42
    dmb ish
    mov w8, #82
    syscall
    return

sys_getdents64:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt43:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt43
    dmb ish
    mov w8, #61
    syscall
    return

sys_mkdirat:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt44:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt44
    dmb ish
    mov w8, #34
    syscall
    return

sys_unlinkat:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt45:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt45
    dmb ish
    mov w8, #35
    syscall
    return

sys_renameat:
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt46:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt46
    dmb ish
    mov w8, #38
    mov x9, x3
    syscall
    return

// ----------------------------------------------------------------------------
// sys_install_seccomp_sandbox() -> rax = 0 ok, <0 errno
// Installs strict BPF syscall allowlist via prctl(NO_NEW_PRIVS) + seccomp().
// ----------------------------------------------------------------------------
sys_install_seccomp_sandbox:
    sub x28, x28, #24
// prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0)
    mov w0, #38    // mov edi, PR_SET_NO_NEW_PRIVS
    mov w1, #1
    mov w2, #0
    mov w9, #0
    mov w4, #0
    mov w8, #167
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt47:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt47
    dmb ish
    syscall
    cmp x8, #0
    b.mi sys_install_seccomp_sandbox.fail
// struct sock_fprog { uint16_t len; pad[6]; struct sock_filter *filter; }
    mov w14, #49    // mov word [rsp], SECCOMP_BPF_COUNT
    strh w14, [x28]
    strh wzr, [x28, #2]
    str wzr, [x28, #4]
    adrp x3, seccomp_bpf_insns
    add x3, x3, :lo12:seccomp_bpf_insns
    str x3, [x28, #8]
// seccomp(SECCOMP_SET_MODE_FILTER, 0, &fprog)
    mov w0, #1    // mov edi, SECCOMP_SET_MODE_FILTER
    mov w1, #0
    mov x2, x28
    mov w8, #277
    mov x12, #1
    adrp x16, g_sys_syscall_count
    add x16, x16, :lo12:g_sys_syscall_count
.Lt48:
    ldaxr x14, [x16]
    add x15, x14, x12
    stlxr w13, x15, [x16]
    cbnz w13, .Lt48
    dmb ish
    syscall
    cmp x8, #0
    b.mi sys_install_seccomp_sandbox.fail
    mov w14, #1
    adrp x16, g_sys_sandbox_active
    str w14, [x16, :lo12:g_sys_sandbox_active]
    mov w8, #0
sys_install_seccomp_sandbox.fail:
    add x28, x28, #24
    return

// ----------------------------------------------------------------------------
// sys_test_seccomp_violation()
// Deliberately invokes disallowed ptrace(101) to prove seccomp-bpf kills proc.
// ----------------------------------------------------------------------------
sys_test_seccomp_violation:
    mov w0, #0
    mov w1, #0
    mov w2, #0
    mov w9, #0
    mov w8, #117    // (disallowed by BPF allowlist)
    syscall
    return

// ----------------------------------------------------------------------------
// sys_write_all(rdi=fd, rsi=buf, rdx=len) -> rax = total written or <0 on error
// ----------------------------------------------------------------------------
sys_write_all:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0    // fd
    mov x21, x1    // buf
    mov x22, x2    // remaining
    mov w23, #0    // total written
sys_write_all.loop:
    cbz x22, sys_write_all.done
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w8, #64
    syscall
    cmn x8, #4
    b.eq sys_write_all.loop
    cmn x8, #11
    b.eq sys_write_all.loop
    cmp x8, #0
    b.le sys_write_all.err
    add x21, x21, x8
    sub x22, x22, x8
    add x23, x23, x8
    b sys_write_all.loop
sys_write_all.done:
    mov x8, x23
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
sys_write_all.err:
    cmp x8, #0
    b.mi sys_write_all.ret_err
    mov x8, #-1
sys_write_all.ret_err:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// sys_read_full(rdi=fd, rsi=buf, rdx=len) -> rax = bytes read (may be < len on EOF) or <0
// ----------------------------------------------------------------------------
sys_read_full:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov w23, #0
sys_read_full.loop:
    cbz x22, sys_read_full.done
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov w8, #63
    syscall
    cmn x8, #4
    b.eq sys_read_full.loop
    cmp x8, #0
    b.mi sys_read_full.err
    b.eq sys_read_full.done    // EOF
    add x21, x21, x8
    sub x22, x22, x8
    add x23, x23, x8
    b sys_read_full.loop
sys_read_full.done:
    mov x8, x23
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
sys_read_full.err:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// sys_now_us() -> rax = CLOCK_MONOTONIC timestamp in microseconds
// ----------------------------------------------------------------------------
sys_now_us:
    sub x28, x28, #24
    mov w0, #1    // mov edi, CLOCK_MONOTONIC
    mov x1, x28
    mov w8, #113
    syscall
    ldr x8, [x28]    // tv_sec
    movz x13, #0x4240
    movk x13, #0xf, lsl #16
    mul x8, x8, x13
    ldr x3, [x28, #8]    // tv_nsec
// divide tv_nsec by 1000
    mov w2, #0
    mov w4, #1000
    str x8, [x28, #-8]!
    mov x8, x3
    cbnz x2, .Lt49
    udiv x12, x8, x4
    msub x2, x12, x4, x8
    mov x8, x12
    b .Lt50
.Lt49:
    mov x15, x4
    bl __udiv128
.Lt50:
    ldr x3, [x28], #8
    add x8, x8, x3
    add x28, x28, #24
    return

// ----------------------------------------------------------------------------
// sys_now_unix_sec() -> rax = CLOCK_REALTIME seconds since 1970-01-01 UTC
// ----------------------------------------------------------------------------
sys_now_unix_sec:
    sub x28, x28, #24
    mov w0, #0    // mov edi, CLOCK_REALTIME
    mov x1, x28
    mov w8, #113
    syscall
    ldr x8, [x28]
    add x28, x28, #24
    return

// ----------------------------------------------------------------------------
// sys_get_rss_kb() -> rax = current VmRSS in KB from /proc/self/status (0 on err)
// ----------------------------------------------------------------------------
sys_get_rss_kb:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #2056    // 2048-byte read buffer + align
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, proc_status_path
    add x1, x1, :lo12:proc_status_path
    mov w2, #0    // O_RDONLY
    mov w9, #0
    mov w8, #56
    syscall
    cmp x8, #0
    b.mi sys_get_rss_kb.fail
    mov x19, x8    // fd
    mov x0, x19
    mov x1, x28
    mov w2, #2047
    mov w8, #63
    syscall
    mov x21, x8    // bytes read
    mov x0, x19
    mov w8, #57
    syscall
    cmp x21, #0
    b.le sys_get_rss_kb.fail
    strb wzr, [x28, x21]
// Scan for "VmRSS:"
    mov x1, x28
    add x0, x28, x21
sys_get_rss_kb.scan:
    cmp x1, x0
    b.hs sys_get_rss_kb.fail
    ldr w14, [x1]
    movz w13, #0x6d56
    movk w13, #0x5352, lsl #16
    cmp w14, w13
    b.ne sys_get_rss_kb.next
    ldrh w14, [x1, #4]
    mov w13, #14931
    cmp w14, w13
    b.ne sys_get_rss_kb.next
    add x1, x1, #6
// Skip whitespace
sys_get_rss_kb.ws:
    cmp x1, x0
    b.hs sys_get_rss_kb.fail
    ldrb w8, [x1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq sys_get_rss_kb.ws_inc
    and w14, w8, #0xff
    cmp w14, #9
    b.eq sys_get_rss_kb.ws_inc
    b sys_get_rss_kb.parse_num
sys_get_rss_kb.ws_inc:
    add x1, x1, #1
    b sys_get_rss_kb.ws
sys_get_rss_kb.parse_num:
    mov w8, #0
sys_get_rss_kb.dig:
    cmp x1, x0
    b.hs sys_get_rss_kb.done
    ldrb w3, [x1]
    sub w3, w3, #48
    cmp w3, #9
    b.hi sys_get_rss_kb.done
    mov x13, #10
    mul x8, x8, x13
    add x8, x8, x3
    add x1, x1, #1
    b sys_get_rss_kb.dig
sys_get_rss_kb.next:
    add x1, x1, #1
    b sys_get_rss_kb.scan
sys_get_rss_kb.fail:
    mov w8, #0
sys_get_rss_kb.done:
    add x28, x28, #2056
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// sys_get_self_size() -> rax = byte size of /proc/self/exe (0 on err)
// ----------------------------------------------------------------------------
sys_get_self_size:
    sub x28, x28, #152
    adrp x0, proc_exe_path
    add x0, x0, :lo12:proc_exe_path
    mov x1, x28
    call __stat
    tbnz x8, #63, 1f
    ldr x8, [x28, #48]
    add x28, x28, #152
    return
1:  mov x8, #0
    add x28, x28, #152
    return

