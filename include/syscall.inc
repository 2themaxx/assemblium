; include/syscall.inc - Linux x86-64 syscall numbers and constants
; Assemblium - 100% Pure x86-64 Assembly Web Browser

%ifndef SYSCALL_INC
%define SYSCALL_INC

; Linux x86-64 syscall numbers
%define SYS_read            0
%define SYS_write           1
%define SYS_open            2
%define SYS_close           3
%define SYS_stat            4
%define SYS_fstat           5
%define SYS_poll            7
%define SYS_lseek           8
%define SYS_mmap            9
%define SYS_mprotect        10
%define SYS_munmap          11
%define SYS_nanosleep       35
%define SYS_getpid          39
%define SYS_socket          41
%define SYS_connect         42
%define SYS_accept          43
%define SYS_sendto          44
%define SYS_recvfrom        45
%define SYS_shutdown        48
%define SYS_bind            49
%define SYS_listen          50
%define SYS_setsockopt      54
%define SYS_exit            60
%define SYS_fcntl           72
%define SYS_clock_gettime   228
%define SYS_openat          257
%define SYS_getrandom       318
%define SYS_memfd_create    319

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

; fcntl constants
%define F_GETFL             3
%define F_SETFL             4

; mmap constants
%define PROT_READ           1
%define PROT_WRITE          2
%define PROT_RW             3
%define PROT_EXEC           4
%define PROT_RX             5
%define MAP_PRIVATE         0x02
%define MAP_ANONYMOUS       0x20
%define MAP_PRIV_ANON       0x22

; socket constants
%define AF_UNIX             1
%define AF_INET             2
%define SOCK_STREAM         1
%define SOCK_DGRAM          2
%define SOL_SOCKET          1
%define SO_REUSEADDR        2
%define IPPROTO_TCP         6
%define TCP_NODELAY         1
%define SHUT_RDWR           2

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

; stat struct (Linux x86-64, 144 bytes)
%define STAT_SIZE           144
%define STAT_ST_SIZE        48

%endif
