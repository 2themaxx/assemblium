; include/syscall.inc - Linux arm64 syscall numbers and constants
; Assemblium - 100% Pure arm64 Assembly Web Browser

%ifndef SYSCALL_INC
%define SYSCALL_INC
%define AARCH64

; touch events, see arm64/include/android.inc
%define EV_SCROLL           7

; Linux arm64 syscall numbers
%define SYS_read            63
%define SYS_write           64
; SYS_open does not exist on arm64
%define SYS_close           57
%define SYS_stat            79
%define SYS_fstat           80
%define SYS_poll            73
%define SYS_lseek           62
%define SYS_mmap            222
%define SYS_mprotect        226
%define SYS_munmap          215
%define SYS_ioctl           29
%define SYS_pread64         67
%define SYS_pwrite64        68
%define SYS_sched_yield     124
%define SYS_nanosleep       101
%define SYS_getpid          172
%define SYS_socket          198
%define SYS_connect         203
%define SYS_accept          242     ; accept4: Android refuses accept in apps
%define SYS_sendto          206
%define SYS_getsockname     204
%define SYS_ptrace          117
%define SYS_recvfrom        207
%define SYS_sendmsg         211
%define SYS_recvmsg         212
%define SYS_shutdown        210
%define SYS_bind            200
%define SYS_listen          201
%define SYS_socketpair      199
%define SYS_setsockopt      208
%define SYS_clone           220
%define SYS_fork            220     ; clone, see arm64/overrides/sys.S
%define SYS_exit            93
%define SYS_wait4           260
%define SYS_kill            129
%define SYS_fcntl           25
%define SYS_fsync           82
%define SYS_ftruncate       46
%define SYS_prctl           167
%define SYS_futex           98
%define SYS_getdents64      61
%define SYS_clock_gettime   113
%define SYS_exit_group      94
%define SYS_openat          56
%define SYS_mkdirat         34
%define SYS_unlinkat        35
%define SYS_renameat        38
%define SYS_unshare         97
%define SYS_seccomp         277
%define SYS_getrandom       278
%define SYS_memfd_create    279
%define SYS_landlock_create_ruleset 444
%define SYS_landlock_add_rule       445
%define SYS_landlock_restrict_self  446

; Standard file descriptors
%define STDIN_FD            0
%define STDOUT_FD           1
%define STDERR_FD           2

; openat constants
%define AT_FDCWD            -100
%define O_RDONLY            0
%define O_WRONLY            1
%define O_RDWR              2
%define O_CREAT             0x40
%define O_TRUNC             0x200
%define O_NONBLOCK          0x800
%define O_DIRECTORY         0x4000

; fcntl constants
%define F_GETFL             3
%define F_SETFL             4

; mmap constants
%define PROT_NONE           0
%define PROT_READ           1
%define PROT_WRITE          2
%define PROT_RW             3
%define PROT_EXEC           4
%define PROT_RX             5
%define MAP_SHARED          0x01
%define MAP_PRIVATE         0x02
%define MAP_ANONYMOUS       0x20
%define MAP_PRIV_ANON       0x22

; socket constants
%define AF_UNIX             1
%define AF_INET             2
%define SOCK_STREAM         1
%define SOCK_DGRAM          2
%define SOCK_SEQPACKET      5
%define SOL_SOCKET          1
%define SCM_RIGHTS          1
%define SO_REUSEADDR        2
%define IPPROTO_TCP         6
%define TCP_NODELAY         1
%define SHUT_RDWR           2
%define O_PATH              0x200000
%define WNOHANG             1
%define SIGKILL             9
%define SIGTERM             15
%define CLONE_NEWUSER       0x10000000
%define CLONE_NEWNET        0x40000000

; Landlock LSM constants (Linux >= 5.13, zero libc)
%define LANDLOCK_RULE_PATH_BENEATH      1
%define LANDLOCK_ACCESS_FS_EXECUTE      0x0001
%define LANDLOCK_ACCESS_FS_WRITE_FILE   0x0002
%define LANDLOCK_ACCESS_FS_READ_FILE    0x0004
%define LANDLOCK_ACCESS_FS_READ_DIR     0x0008
%define LANDLOCK_ACCESS_FS_REMOVE_DIR   0x0010
%define LANDLOCK_ACCESS_FS_REMOVE_FILE  0x0020
%define LANDLOCK_ACCESS_FS_MAKE_CHAR    0x0040
%define LANDLOCK_ACCESS_FS_MAKE_DIR     0x0080
%define LANDLOCK_ACCESS_FS_MAKE_REG     0x0100
%define LANDLOCK_ACCESS_FS_MAKE_SOCK    0x0200
%define LANDLOCK_ACCESS_FS_MAKE_FIFO    0x0400
%define LANDLOCK_ACCESS_FS_MAKE_BLOCK   0x0800
%define LANDLOCK_ACCESS_FS_MAKE_SYM     0x1000
%define LANDLOCK_ACCESS_FS_ALL_V1       0x1FFF

; poll constants
%define POLLIN              0x0001
%define POLLOUT             0x0004
%define POLLERR             0x0008
%define POLLHUP             0x0010

; clock_gettime
%define CLOCK_REALTIME      0
%define CLOCK_MONOTONIC     1

; errno values (negated in syscall return)
%define EINTR               4
%define EAGAIN              11
%define EINPROGRESS         115

; stat struct (Linux arm64, 144 bytes)
%define STAT_SIZE           144
%define STAT_ST_SIZE        48

; clone(2) flags for raw Linux OS threads (zero libpthread)
%define CLONE_VM            0x00000100
%define CLONE_FS            0x00000200
%define CLONE_FILES         0x00000400
%define CLONE_SIGHAND       0x00000800
%define CLONE_THREAD        0x00010000
%define CLONE_SYSVSEM       0x00040000
%define CLONE_THREAD_FLAGS  (CLONE_VM | CLONE_FS | CLONE_FILES | CLONE_SIGHAND | CLONE_THREAD | CLONE_SYSVSEM)

; futex(2) operations
%define FUTEX_WAIT          0
%define FUTEX_WAKE          1
%define FUTEX_PRIVATE_FLAG  128
%define FUTEX_WAIT_PRIVATE  128
%define FUTEX_WAKE_PRIVATE  129

; prctl(2) & seccomp(2) BPF constants (zero libseccomp)
%define PR_SET_NO_NEW_PRIVS     38
%define SECCOMP_SET_MODE_FILTER 1
%define AUDIT_ARCH_X86_64       0xC00000B7      ; AUDIT_ARCH_AARCH64, name kept for the shared sources
%define SECCOMP_RET_KILL_PROC   0x80000000
%define SECCOMP_RET_KILL_THREAD 0x00000000
%define SECCOMP_RET_ERRNO       0x00050000
%define SECCOMP_RET_ALLOW       0x7FFF0000

; Classic BPF instruction opcodes
%define BPF_LD_W_ABS        0x20
%define BPF_JMP_JEQ_K       0x15
%define BPF_JMP_JGE_K       0x35
%define BPF_RET_K           0x06

; A64 "insn", "insn", ... - JIT code templates. x2a.py turns the strings into real
; instructions in .rodata and points rsi/ecx at them; A64_EMIT (defined by each JIT)
; is the routine that copies ecx bytes from rsi to the code buffer.
%macro A64 1+
    db 'A64!', %1
    call A64_EMIT
%endmacro

%endif
