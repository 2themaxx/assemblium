; src/js/wasi.asm - Pure x86-64 WASI Preview1 + DOOM Host Import Runtime
; Translates wasi_snapshot_preview1.* and env.dg_* WASM imports directly to Linux syscalls
; and Assemblium's raw ALSA PCM driver (src/sys/alsa.asm).
; Zero libc, zero external libraries.
;
; Exports:
;   wasi_set_wad_path(rdi=path_cstr)
;   wasi_init_env(rdi=argc, rsi=argv_ptrs, rdx=wad_path_or_0)
;   wasi_dispatch_import(rdi=inst, rsi=imp_ptr, rdx=args_qword_ptr, ecx=argc, r8=ret_out_ptr) -> rax
;   wasi_get_stdout_buf(rdi=out_len_ptr) -> rax (buf_ptr)
;   wasi_get_last_fb(rdi=out_w_ptr, rsi=out_h_ptr, rdx=out_frames_ptr) -> rax (fb_ptr)
;   wasi_set_fb_target(rdi=out_ptr, esi=w, edx=h)
;   wasi_push_key(edi=pressed, esi=doom_key)

%include "syscall.inc"
%include "abi.inc"

extern sys_read, sys_write, sys_openat, sys_close, sys_fstat, sys_stat
extern sys_clock_gettime, sys_getrandom, sys_sched_yield, sys_nanosleep, sys_now_us
extern mem_alloc_pages, mem_copy, mem_zero
extern str_eq, str_len
extern alsa_write_pcm

; ============================================================================
; Shared WasmInstance Offsets (must match src/js/wasm.asm & src/js/wasm_jit.asm)
; ============================================================================
%define WI_MEM_PTR          24
%define WI_MEM_LEN          32
%define WI_EXIT_FLAG        152
%define WI_EXIT_CODE        156

%define WIMP_MOD_PTR        0
%define WIMP_MOD_LEN        8
%define WIMP_NAME_LEN       12
%define WIMP_NAME_PTR       16

; WASI Preview1 Errno Codes
%define WASI_ESUCCESS       0
%define WASI_EBADF          8
%define WASI_EINVAL         28
%define WASI_ENOENT         44
%define WASI_ENOSYS         52
%define WASI_ESPIPE         70

; WASI Filetypes
%define WASI_FT_CHARDEV     2
%define WASI_FT_DIRECTORY   3
%define WASI_FT_REGFILE     4

%define WASI_MAX_FDS        64
%define WASI_STDOUT_CAP     65536
%define WASI_FB_MAX_BYTES   (1024 * 1024 * 4)
%define WASI_KEYQ_CAP       64

section .rodata
s_mod_wasi:         db "wasi_snapshot_preview1"
%define L_MOD_WASI  22
s_mod_env:          db "env"
%define L_MOD_ENV   3

; WASI function names
s_fd_read:                  db "fd_read"
s_fd_write:                 db "fd_write"
s_fd_seek:                  db "fd_seek"
s_fd_close:                 db "fd_close"
s_fd_fdstat_get:            db "fd_fdstat_get"
s_fd_fdstat_set_flags:      db "fd_fdstat_set_flags"
s_fd_filestat_get:          db "fd_filestat_get"
s_fd_filestat_set_size:     db "fd_filestat_set_size"
s_fd_sync:                  db "fd_sync"
s_fd_prestat_get:           db "fd_prestat_get"
s_fd_prestat_dir_name:      db "fd_prestat_dir_name"
s_path_open:                db "path_open"
s_path_filestat_get:        db "path_filestat_get"
s_path_filestat_set_times:  db "path_filestat_set_times"
s_path_create_directory:    db "path_create_directory"
s_path_remove_directory:    db "path_remove_directory"
s_path_unlink_file:         db "path_unlink_file"
s_path_rename:              db "path_rename"
s_path_readlink:            db "path_readlink"
s_clock_time_get:           db "clock_time_get"
s_args_sizes_get:           db "args_sizes_get"
s_args_get:                 db "args_get"
s_environ_sizes_get:        db "environ_sizes_get"
s_environ_get:              db "environ_get"
s_proc_exit:                db "proc_exit"
s_random_get:               db "random_get"
s_sched_yield:              db "sched_yield"
s_poll_oneoff:              db "poll_oneoff"

; DOOM host import names
s_dg_draw_frame:            db "dg_draw_frame"
s_dg_get_ticks_ms:          db "dg_get_ticks_ms"
s_dg_get_key:               db "dg_get_key"
s_dg_sleep_ms:              db "dg_sleep_ms"
s_dg_play_audio:            db "dg_play_audio"

; Preopen dir names & default argv
s_preopen_wad:              db "/wad"
s_preopen_dot:              db "."
s_def_arg0:                 db "doomgeneric", 0
s_def_arg1:                 db "-iwad", 0
s_def_arg2:                 db "/wad/doom.wad", 0
s_def_wad_path:             db "build/third_party/freedoom1.wad", 0

section .data
align 8
g_wasi_inited:      dd 0
g_wasi_realtime:    dd 0        ; 0 = fast virtual sleep for headless tests, 1 = nanosleep
g_wasi_argc:        dd 3
g_wasi_fb_w:        dd 0
g_wasi_fb_h:        dd 0
g_wasi_fb_frames:   dq 0
g_wasi_fb_buf:      dq 0
g_wasi_fb_target:   dq 0
g_wasi_fb_tgt_w:    dd 0
g_wasi_fb_tgt_h:    dd 0
g_wasi_start_us:    dq 0
g_wasi_virt_ms:     dq 0
g_wasi_stdout_len:  dd 0
g_wasi_key_head:    dd 0
g_wasi_key_tail:    dd 0

section .bss
align 8
g_wasi_fd_map:      resd WASI_MAX_FDS   ; host Linux fd per WASI fd (-1 = unused)
g_wasi_argv_ptrs:   resq 16
g_wasi_wad_path:    resb 512
g_wasi_path_tmp:    resb 512
g_wasi_stdout_buf:  resb WASI_STDOUT_CAP
g_wasi_keyq_press:  resd WASI_KEYQ_CAP
g_wasi_keyq_code:   resb WASI_KEYQ_CAP

section .text

global wasi_set_wad_path, wasi_init_env, wasi_dispatch_import
global wasi_get_stdout_buf, wasi_get_last_fb, wasi_set_fb_target, wasi_push_key

; ============================================================================
; wasi_set_wad_path(rdi=path_cstr)
; Copies NUL-terminated path into g_wasi_wad_path.
; ============================================================================
wasi_set_wad_path:
    test rdi, rdi
    jz .done
    cmp byte [rdi], 0
    je .done
    push rbx
    mov rbx, rdi
    call str_len
    cmp rax, 510
    jbe .len_ok
    mov rax, 510
.len_ok:
    lea rdi, [rel g_wasi_wad_path]
    mov rsi, rbx
    mov rdx, rax
    push rax
    call mem_copy
    pop rax
    lea rcx, [rel g_wasi_wad_path]
    mov byte [rcx + rax], 0
    pop rbx
.done:
    ret

; ============================================================================
; wasi_set_fb_target(rdi=out_ptr, esi=w, edx=h)
; Registers an optional caller framebuffer to receive frames from dg_draw_frame.
; ============================================================================
wasi_set_fb_target:
    mov [rel g_wasi_fb_target], rdi
    mov [rel g_wasi_fb_tgt_w], esi
    mov [rel g_wasi_fb_tgt_h], edx
    ret

; ============================================================================
; wasi_push_key(edi=pressed, esi=doom_key)
; Enqueues a DOOM key event for env.dg_get_key.
; ============================================================================
wasi_push_key:
    mov eax, [rel g_wasi_key_tail]
    lea ecx, [eax + 1]
    and ecx, (WASI_KEYQ_CAP - 1)
    cmp ecx, [rel g_wasi_key_head]
    je .full
    lea rdx, [rel g_wasi_keyq_press]
    mov [rdx + rax * 4], edi
    lea rdx, [rel g_wasi_keyq_code]
    mov [rdx + rax], sil
    mov [rel g_wasi_key_tail], ecx
.full:
    ret

; ============================================================================
; wasi_init_env(rdi=argc, rsi=argv_ptrs, rdx=wad_path_or_0)
; Resets WASI file descriptors, stdout capture buffer, frame counter, and clock.
; ============================================================================
wasi_init_env:
    push rbx
    push r12
    push r13
    mov r12, rdi                ; argc
    mov r13, rsi                ; argv_ptrs
    mov rbx, rdx                ; wad_path_or_0

    ; Close any previously opened host fds >= 5
    cmp dword [rel g_wasi_inited], 0
    je .reset_fds
    mov ecx, 5
.close_old:
    cmp ecx, WASI_MAX_FDS
    jae .reset_fds
    lea rax, [rel g_wasi_fd_map]
    mov edi, [rax + rcx * 4]
    test edi, edi
    js .co_next
    push rcx
    call sys_close
    pop rcx
.co_next:
    inc ecx
    jmp .close_old

.reset_fds:
    lea rax, [rel g_wasi_fd_map]
    xor ecx, ecx
.init_fd_l:
    cmp ecx, WASI_MAX_FDS
    jae .fd_defaults
    mov dword [rax + rcx * 4], -1
    inc ecx
    jmp .init_fd_l

.fd_defaults:
    mov dword [rax + 0 * 4], 0  ; stdin
    mov dword [rax + 1 * 4], 1  ; stdout
    mov dword [rax + 2 * 4], 2  ; stderr
    mov dword [rax + 3 * 4], -2 ; preopen /wad
    mov dword [rax + 4 * 4], -3 ; preopen .

    ; Reset stdout capture, frame counter, virtual timer, key queue
    mov dword [rel g_wasi_stdout_len], 0
    mov byte [rel g_wasi_stdout_buf], 0
    mov dword [rel g_wasi_fb_w], 0
    mov dword [rel g_wasi_fb_h], 0
    mov qword [rel g_wasi_fb_frames], 0
    mov qword [rel g_wasi_virt_ms], 0
    mov dword [rel g_wasi_key_head], 0
    mov dword [rel g_wasi_key_tail], 0

    call sys_now_us
    mov [rel g_wasi_start_us], rax

    ; Set WAD path if supplied or default if empty
    test rbx, rbx
    jz .chk_def_wad
    mov rdi, rbx
    call wasi_set_wad_path
    jmp .set_argv
.chk_def_wad:
    cmp byte [rel g_wasi_wad_path], 0
    jne .set_argv
    lea rdi, [rel s_def_wad_path]
    call wasi_set_wad_path

.set_argv:
    test r12, r12
    jle .def_argv
    test r13, r13
    jz .def_argv
    cmp r12, 16
    jbe .cp_argv
    mov r12, 16
.cp_argv:
    mov [rel g_wasi_argc], r12d
    xor ecx, ecx
    lea rdx, [rel g_wasi_argv_ptrs]
.av_l:
    cmp ecx, r12d
    jae .done_init
    mov rax, [r13 + rcx * 8]
    mov [rdx + rcx * 8], rax
    inc ecx
    jmp .av_l

.def_argv:
    mov dword [rel g_wasi_argc], 3
    lea rdx, [rel g_wasi_argv_ptrs]
    lea rax, [rel s_def_arg0]
    mov [rdx + 0], rax
    lea rax, [rel s_def_arg1]
    mov [rdx + 8], rax
    lea rax, [rel s_def_arg2]
    mov [rdx + 16], rax

.done_init:
    mov dword [rel g_wasi_inited], 1
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; wasi_get_stdout_buf(rdi=out_len_ptr) -> rax = ptr to NUL-terminated stdout capture
; ============================================================================
wasi_get_stdout_buf:
    test rdi, rdi
    jz .no_len
    mov eax, [rel g_wasi_stdout_len]
    mov [rdi], rax
.no_len:
    lea rax, [rel g_wasi_stdout_buf]
    ret

; ============================================================================
; wasi_get_last_fb(rdi=out_w_ptr, rsi=out_h_ptr, rdx=out_frames_ptr) -> rax = fb_ptr
; ============================================================================
wasi_get_last_fb:
    test rdi, rdi
    jz .no_w
    mov eax, [rel g_wasi_fb_w]
    mov [rdi], eax
.no_w:
    test rsi, rsi
    jz .no_h
    mov eax, [rel g_wasi_fb_h]
    mov [rsi], eax
.no_h:
    test rdx, rdx
    jz .no_f
    mov rax, [rel g_wasi_fb_frames]
    mov [rdx], rax
.no_f:
    mov rax, [rel g_wasi_fb_buf]
    ret

; ============================================================================
; Helper macro: match import name against string literal
; ============================================================================
%macro MATCH_NAME 3
    mov rdi, [r13 + WIMP_NAME_PTR]
    mov esi, [r13 + WIMP_NAME_LEN]
    lea rdx, [rel %1]
    mov ecx, %2
    call str_eq
    test eax, eax
    jnz %3
%endmacro

; ============================================================================
; wasi_dispatch_import(rdi=inst, rsi=imp_ptr, rdx=args_qword_ptr,
;                      ecx=argc, r8=ret_out_ptr) -> rax
; Returns:
;   0  = success (return value stored in *ret_out_ptr if non-null)
;   1  = clean proc_exit (exit code saved in [inst + WI_EXIT_CODE])
;  -1  = unknown import or memory trap
; ============================================================================
wasi_dispatch_import:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 200                ; scratch for stat(144B), timespec(16B), locals

    ; Ensure WASI environment is initialized at least once
    cmp dword [rel g_wasi_inited], 0
    jne .inited
    push rdi
    push rsi
    push rdx
    push rcx
    push r8
    xor edi, edi
    xor esi, esi
    xor edx, edx
    call wasi_init_env
    pop r8
    pop rcx
    pop rdx
    pop rsi
    pop rdi
.inited:

    mov r12, rdi                ; WasmInstance*
    mov r13, rsi                ; WasmImport*
    mov r14, rdx                ; args_qword_ptr
    mov r15, r8                 ; ret_out_ptr
    mov [rbp - 48], ecx         ; argc (saved)

    mov rbx, [r12 + WI_MEM_PTR] ; linear memory base
    mov rax, [r12 + WI_MEM_LEN]
    mov [rbp - 56], rax         ; linear memory len

    ; Check module name: "env" vs "wasi_snapshot_preview1"
    mov rdi, [r13 + WIMP_MOD_PTR]
    mov esi, [r13 + WIMP_MOD_LEN]
    lea rdx, [rel s_mod_env]
    mov ecx, L_MOD_ENV
    call str_eq
    test eax, eax
    jnz .dispatch_env

    mov rdi, [r13 + WIMP_MOD_PTR]
    mov esi, [r13 + WIMP_MOD_LEN]
    lea rdx, [rel s_mod_wasi]
    mov ecx, L_MOD_WASI
    call str_eq
    test eax, eax
    jnz .dispatch_wasi

    ; Unknown module -> return 0 cleanly for optional host imports
    jmp .ret_zero_ok

; ============================================================================
; env.* DOOM Host Imports
; ============================================================================
.dispatch_env:
    MATCH_NAME s_dg_draw_frame,   13, .env_dg_draw_frame
    MATCH_NAME s_dg_get_ticks_ms, 15, .env_dg_get_ticks_ms
    MATCH_NAME s_dg_get_key,      10, .env_dg_get_key
    MATCH_NAME s_dg_sleep_ms,     11, .env_dg_sleep_ms
    MATCH_NAME s_dg_play_audio,   13, .env_dg_play_audio
    jmp .ret_zero_ok

; dg_draw_frame(fb_ptr, width, height)
.env_dg_draw_frame:
    mov eax, [r14 + 0]          ; fb_ptr (u32)
    mov ecx, [r14 + 8]          ; w
    mov edx, [r14 + 16]         ; h
    test ecx, ecx
    jle .ret_zero_ok
    test edx, edx
    jle .ret_zero_ok
    ; byte_size = w * h * 4
    mov r8d, ecx
    imul r8, rdx
    shl r8, 2
    cmp r8, WASI_FB_MAX_BYTES
    ja .ret_zero_ok
    lea r9, [rax + r8]
    cmp r9, [rbp - 56]
    ja .ret_zero_ok

    ; Lazily allocate persistent framebuffer copy buffer
    mov [rbp - 64], rax         ; fb_ptr
    mov [rbp - 72], rcx         ; w
    mov [rbp - 80], rdx         ; h
    mov [rbp - 88], r8          ; byte_size
    cmp qword [rel g_wasi_fb_buf], 0
    jne .fb_have_buf
    mov rdi, WASI_FB_MAX_BYTES
    call mem_alloc_pages
    test rax, rax
    jz .ret_zero_ok
    mov [rel g_wasi_fb_buf], rax
.fb_have_buf:
    mov rdi, [rel g_wasi_fb_buf]
    mov rsi, [rbp - 64]
    add rsi, rbx                ; src = mem + fb_ptr
    mov rdx, [rbp - 88]
    call mem_copy

    ; Convert DG_ScreenBuffer in WASM memory in-place from 0x00RRGGBB ([B,G,R,0])
    ; to HTML5 Canvas RGBA ([R,G,B,0xFF]) so demo/doom_real.html putImageData renders
    ; vivid full-color DOOM frames directly onto <canvas> (g_wasi_fb_buf stays untouched).
    mov rsi, [rbp - 64]
    add rsi, rbx
    mov rcx, [rbp - 88]
    shr rcx, 2
.fb_to_rgba:
    test rcx, rcx
    jz .fb_rgba_done
    mov eax, [rsi]              ; 0x00_RR_GG_BB
    mov edx, eax
    and eax, 0x0000FF00         ; 0x00_00_GG_00
    bswap edx                   ; 0xBB_GG_RR_00
    shr edx, 8                  ; 0x00_BB_GG_RR
    and edx, 0x00FF00FF         ; 0x00_BB_00_RR
    or eax, edx
    or eax, 0xFF000000          ; 0xFF_BB_GG_RR = bytes [R, G, B, 0xFF]
    mov [rsi], eax
    add rsi, 4
    dec rcx
    jmp .fb_to_rgba
.fb_rgba_done:

    mov eax, [rbp - 72]
    mov [rel g_wasi_fb_w], eax
    mov eax, [rbp - 80]
    mov [rel g_wasi_fb_h], eax
    inc qword [rel g_wasi_fb_frames]

    ; Also mirror into caller target buffer if registered with matching size
    mov rdi, [rel g_wasi_fb_target]
    test rdi, rdi
    jz .ret_zero_ok
    mov eax, [rel g_wasi_fb_tgt_w]
    imul eax, [rel g_wasi_fb_tgt_h]
    shl rax, 2
    mov rdx, [rbp - 88]
    cmp rdx, rax
    jbe .fb_cp_tgt
    mov rdx, rax
.fb_cp_tgt:
    mov rsi, [rel g_wasi_fb_buf]
    call mem_copy
    jmp .ret_zero_ok

; dg_get_ticks_ms() -> i32
.env_dg_get_ticks_ms:
    call sys_now_us
    sub rax, [rel g_wasi_start_us]
    xor edx, edx
    mov rcx, 1000
    div rcx                     ; real elapsed ms
    add rax, [rel g_wasi_virt_ms]
    mov eax, eax
    jmp .ret_val_ok

; dg_get_key(pressed_ptr, key_ptr) -> i32 (1 if event popped, 0 if empty)
.env_dg_get_key:
    mov eax, [rel g_wasi_key_head]
    cmp eax, [rel g_wasi_key_tail]
    je .ret_zero_ok
    ; Pop event
    lea rcx, [rel g_wasi_keyq_press]
    mov edx, [rcx + rax * 4]
    lea rcx, [rel g_wasi_keyq_code]
    movzx r8d, byte [rcx + rax]
    inc eax
    and eax, (WASI_KEYQ_CAP - 1)
    mov [rel g_wasi_key_head], eax

    mov eax, [r14 + 0]          ; pressed_ptr
    lea rcx, [rax + 4]
    cmp rcx, [rbp - 56]
    ja .ret_zero_ok
    mov [rbx + rax], edx

    mov eax, [r14 + 8]          ; key_ptr
    lea rcx, [rax + 1]
    cmp rcx, [rbp - 56]
    ja .ret_zero_ok
    mov [rbx + rax], r8b

    mov eax, 1
    jmp .ret_val_ok

; dg_sleep_ms(ms)
.env_dg_sleep_ms:
    mov eax, [r14 + 0]
    cmp dword [rel g_wasi_realtime], 0
    jne .sleep_real
    ; Fast headless virtual clock advance (keeps DOOM 35Hz loop blazing fast!)
    cmp eax, 50
    jbe .sm_ok
    mov eax, 50
.sm_ok:
    test eax, eax
    jnz .sm_add
    mov eax, 1
.sm_add:
    add [rel g_wasi_virt_ms], rax
    jmp .ret_zero_ok
.sleep_real:
    ; nanosleep(ms)
    xor edx, edx
    mov ecx, 1000
    div ecx                     ; rax = sec, rdx = ms_rem
    mov [rsp + 0], rax
    imul rdx, 1000000
    mov [rsp + 8], rdx
    mov rdi, rsp
    xor esi, esi
    call sys_nanosleep
    jmp .ret_zero_ok

; dg_play_audio(pcm_ptr, frames)
.env_dg_play_audio:
    mov eax, [r14 + 0]          ; pcm_ptr
    mov esi, [r14 + 8]          ; frames
    test esi, esi
    jle .ret_zero_ok
    mov rcx, rsi
    shl rcx, 2                  ; stereo S16_LE = 4 bytes/frame
    lea rdx, [rax + rcx]
    cmp rdx, [rbp - 56]
    ja .ret_zero_ok
    lea rdi, [rbx + rax]
    call alsa_write_pcm
    jmp .ret_zero_ok

; ============================================================================
; wasi_snapshot_preview1.* Imports
; ============================================================================
.dispatch_wasi:
    MATCH_NAME s_fd_write,                 8,  .wasi_fd_write
    MATCH_NAME s_fd_read,                  7,  .wasi_fd_read
    MATCH_NAME s_fd_seek,                  7,  .wasi_fd_seek
    MATCH_NAME s_fd_close,                 8,  .wasi_fd_close
    MATCH_NAME s_fd_fdstat_get,            13, .wasi_fd_fdstat_get
    MATCH_NAME s_fd_fdstat_set_flags,      19, .wasi_ret_esuccess
    MATCH_NAME s_fd_filestat_get,          15, .wasi_fd_filestat_get
    MATCH_NAME s_fd_filestat_set_size,     20, .wasi_ret_esuccess
    MATCH_NAME s_fd_sync,                  7,  .wasi_ret_esuccess
    MATCH_NAME s_fd_prestat_get,           14, .wasi_fd_prestat_get
    MATCH_NAME s_fd_prestat_dir_name,      19, .wasi_fd_prestat_dir_name
    MATCH_NAME s_path_open,                9,  .wasi_path_open
    MATCH_NAME s_path_filestat_get,        17, .wasi_path_filestat_get
    MATCH_NAME s_path_filestat_set_times,  23, .wasi_ret_esuccess
    MATCH_NAME s_path_create_directory,    21, .wasi_ret_enosys
    MATCH_NAME s_path_remove_directory,    21, .wasi_ret_enosys
    MATCH_NAME s_path_unlink_file,         16, .wasi_ret_enosys
    MATCH_NAME s_path_rename,              11, .wasi_ret_enosys
    MATCH_NAME s_path_readlink,            13, .wasi_ret_enoent
    MATCH_NAME s_clock_time_get,           14, .wasi_clock_time_get
    MATCH_NAME s_args_sizes_get,           14, .wasi_args_sizes_get
    MATCH_NAME s_args_get,                 8,  .wasi_args_get
    MATCH_NAME s_environ_sizes_get,        17, .wasi_environ_sizes_get
    MATCH_NAME s_environ_get,              11, .wasi_ret_esuccess
    MATCH_NAME s_proc_exit,                9,  .wasi_proc_exit
    MATCH_NAME s_random_get,               10, .wasi_random_get
    MATCH_NAME s_sched_yield,              11, .wasi_sched_yield
    MATCH_NAME s_poll_oneoff,              11, .wasi_poll_oneoff
    jmp .wasi_ret_enosys

; ---- proc_exit(code) ----
.wasi_proc_exit:
    mov eax, [r14 + 0]
    mov [r12 + WI_EXIT_CODE], eax
    mov dword [r12 + WI_EXIT_FLAG], 1
    test r15, r15
    jz .pe_ret
    mov qword [r15], 0
.pe_ret:
    mov eax, 1                  ; signal clean proc_exit
    jmp .epilogue

; ---- args_sizes_get(argc_ptr, argv_buf_size_ptr) -> errno ----
.wasi_args_sizes_get:
    mov eax, [r14 + 0]          ; argc_ptr
    lea rcx, [rax + 4]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov edx, [rel g_wasi_argc]
    mov [rbx + rax], edx

    ; Sum strlen(argv[i]) + 1
    xor r8d, r8d                ; total bytes
    xor r9d, r9d                ; i
.asg_l:
    cmp r9d, [rel g_wasi_argc]
    jae .asg_store
    lea rcx, [rel g_wasi_argv_ptrs]
    mov rdi, [rcx + r9 * 8]
    push r8
    push r9
    call str_len
    pop r9
    pop r8
    lea r8d, [r8d + eax + 1]
    inc r9d
    jmp .asg_l
.asg_store:
    mov eax, [r14 + 8]          ; argv_buf_size_ptr
    lea rcx, [rax + 4]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov [rbx + rax], r8d
    jmp .wasi_ret_esuccess

; ---- args_get(argv_ptr, argv_buf_ptr) -> errno ----
.wasi_args_get:
    mov r8d, [r14 + 0]          ; argv_ptr (u32)
    mov r9d, [r14 + 8]          ; argv_buf_ptr (u32)
    xor r10d, r10d              ; i = 0
.ag_l:
    cmp r10d, [rel g_wasi_argc]
    jae .wasi_ret_esuccess
    lea rcx, [r8 + 4]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov [rbx + r8], r9d         ; argv[i] = cur_buf_ptr
    add r8, 4

    lea rcx, [rel g_wasi_argv_ptrs]
    mov rdi, [rcx + r10 * 8]
    push r8
    push r9
    push r10
    push rdi
    call str_len
    pop rsi                     ; src
    pop r10
    pop r9
    pop r8
    lea r11, [rax + 1]          ; len + NUL
    lea rcx, [r9 + r11]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    lea rdi, [rbx + r9]
    mov rdx, r11
    push r8
    push r9
    push r10
    push r11
    call mem_copy
    pop r11
    pop r10
    pop r9
    pop r8
    add r9, r11
    inc r10d
    jmp .ag_l

; ---- environ_sizes_get(cnt_ptr, sz_ptr) -> errno ----
.wasi_environ_sizes_get:
    mov eax, [r14 + 0]
    lea rcx, [rax + 4]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov dword [rbx + rax], 0
    mov eax, [r14 + 8]
    lea rcx, [rax + 4]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov dword [rbx + rax], 0
    jmp .wasi_ret_esuccess

; ---- fd_prestat_get(fd, buf_ptr) -> errno ----
.wasi_fd_prestat_get:
    mov eax, [r14 + 0]          ; fd
    mov ecx, [r14 + 8]          ; buf_ptr
    lea rdx, [rcx + 8]
    cmp rdx, [rbp - 56]
    ja .wasi_ret_einval
    cmp eax, 3
    je .pre_wad
    cmp eax, 4
    je .pre_dot
    jmp .wasi_ret_ebadf
.pre_wad:
    mov dword [rbx + rcx + 0], 0 ; PREOPENTYPE_DIR
    mov dword [rbx + rcx + 4], 4 ; len("/wad")
    jmp .wasi_ret_esuccess
.pre_dot:
    mov dword [rbx + rcx + 0], 0
    mov dword [rbx + rcx + 4], 1 ; len(".")
    jmp .wasi_ret_esuccess

; ---- fd_prestat_dir_name(fd, path_ptr, path_len) -> errno ----
.wasi_fd_prestat_dir_name:
    mov eax, [r14 + 0]          ; fd
    mov ecx, [r14 + 8]          ; path_ptr
    mov edx, [r14 + 16]         ; path_len
    lea r8, [rcx + rdx]
    cmp r8, [rbp - 56]
    ja .wasi_ret_einval
    cmp eax, 3
    je .pdn_wad
    cmp eax, 4
    je .pdn_dot
    jmp .wasi_ret_ebadf
.pdn_wad:
    cmp edx, 4
    jbe .pdn_w_cp
    mov edx, 4
.pdn_w_cp:
    lea rdi, [rbx + rcx]
    lea rsi, [rel s_preopen_wad]
    call mem_copy
    jmp .wasi_ret_esuccess
.pdn_dot:
    cmp edx, 1
    jbe .pdn_d_cp
    mov edx, 1
.pdn_d_cp:
    lea rdi, [rbx + rcx]
    lea rsi, [rel s_preopen_dot]
    call mem_copy
    jmp .wasi_ret_esuccess

; ---- fd_fdstat_get(fd, stat_ptr) -> errno ----
.wasi_fd_fdstat_get:
    mov eax, [r14 + 0]          ; fd
    cmp eax, WASI_MAX_FDS
    jae .wasi_ret_ebadf
    lea rcx, [rel g_wasi_fd_map]
    mov edx, [rcx + rax * 4]
    cmp edx, -1
    je .wasi_ret_ebadf

    mov ecx, [r14 + 8]          ; stat_ptr
    lea r8, [rcx + 24]
    cmp r8, [rbp - 56]
    ja .wasi_ret_einval

    ; Zero 24-byte fdstat struct
    mov qword [rbx + rcx + 0], 0
    mov qword [rbx + rcx + 8], -1   ; rights_base = all
    mov qword [rbx + rcx + 16], -1  ; rights_inheriting = all
    cmp eax, 3
    jb .fdst_char
    cmp eax, 5
    jb .fdst_dir
    mov byte [rbx + rcx + 0], WASI_FT_REGFILE
    jmp .wasi_ret_esuccess
.fdst_char:
    mov byte [rbx + rcx + 0], WASI_FT_CHARDEV
    jmp .wasi_ret_esuccess
.fdst_dir:
    mov byte [rbx + rcx + 0], WASI_FT_DIRECTORY
    jmp .wasi_ret_esuccess

; ---- fd_filestat_get(fd, buf_ptr) -> errno ----
.wasi_fd_filestat_get:
    mov eax, [r14 + 0]          ; fd
    cmp eax, WASI_MAX_FDS
    jae .wasi_ret_ebadf
    lea rcx, [rel g_wasi_fd_map]
    mov edx, [rcx + rax * 4]
    cmp edx, -1
    je .wasi_ret_ebadf

    mov ecx, [r14 + 8]          ; buf_ptr
    lea r8, [rcx + 64]
    cmp r8, [rbp - 56]
    ja .wasi_ret_einval

    push rcx
    push rdx
    push rax
    lea rdi, [rbx + rcx]
    mov esi, 64
    call mem_zero
    pop rax
    pop rdx
    pop rcx

    mov qword [rbx + rcx + 24], 1 ; nlink = 1
    cmp eax, 3
    jb .fs_char
    cmp eax, 5
    jb .fs_dir
    mov byte [rbx + rcx + 16], WASI_FT_REGFILE
    ; fstat host fd
    mov edi, edx
    mov rsi, rsp
    push rcx
    call sys_fstat
    pop rcx
    test rax, rax
    js .wasi_ret_esuccess
    mov rax, [rsp + STAT_ST_SIZE]
    mov [rbx + rcx + 32], rax
    jmp .wasi_ret_esuccess
.fs_char:
    mov byte [rbx + rcx + 16], WASI_FT_CHARDEV
    jmp .wasi_ret_esuccess
.fs_dir:
    mov byte [rbx + rcx + 16], WASI_FT_DIRECTORY
    jmp .wasi_ret_esuccess

; ---- Internal helper: resolve WASI path -> host path ptr in rax (0 if rejected) ----
; r8d = dirfd, r9d = path_ptr, r10d = path_len
.resolve_wasi_path:
    cmp r10d, 500
    ja .rp_bad
    lea rcx, [r9 + r10]
    cmp rcx, [rbp - 56]
    ja .rp_bad
    ; Copy into g_wasi_path_tmp + NUL
    lea rdi, [rel g_wasi_path_tmp]
    lea rsi, [rbx + r9]
    mov edx, r10d
    push r8
    push r10
    call mem_copy
    pop r10
    pop r8
    lea rdi, [rel g_wasi_path_tmp]
    mov byte [rdi + r10], 0

    ; If dirfd == 3 (/wad) or path ends with .wad/.WAD -> map directly to g_wasi_wad_path!
    cmp r8d, 3
    je .rp_check_wad_dir
    cmp r10d, 4
    jb .rp_direct
    mov eax, [rdi + r10 - 4]
    or eax, 0x20202000          ; ASCII lowercase last 3 chars
    cmp eax, 0x6461772E         ; ".wad" little-endian
    je .rp_use_wad
    jmp .rp_direct

.rp_check_wad_dir:
    ; Inside /wad preopen, map any .wad file (doom.wad, doom1.wad, freedoom1.wad) to g_wasi_wad_path
    cmp r10d, 4
    jb .rp_bad
    mov eax, [rdi + r10 - 4]
    or eax, 0x20202000
    cmp eax, 0x6461772E
    je .rp_use_wad
    jmp .rp_bad

.rp_use_wad:
    lea rax, [rel g_wasi_wad_path]
    ret
.rp_direct:
    lea rax, [rel g_wasi_path_tmp]
    ret
.rp_bad:
    xor eax, eax
    ret

; ---- path_filestat_get(dirfd, flags, path_ptr, path_len, buf_ptr) -> errno ----
.wasi_path_filestat_get:
    mov r8d, [r14 + 0]          ; dirfd
    mov r9d, [r14 + 16]         ; path_ptr
    mov r10d, [r14 + 24]        ; path_len
    call .resolve_wasi_path
    test rax, rax
    jz .wasi_ret_enoent

    mov rdi, rax
    mov rsi, rsp
    call sys_stat
    test rax, rax
    js .wasi_ret_enoent

    mov ecx, [r14 + 32]         ; buf_ptr
    lea r8, [rcx + 64]
    cmp r8, [rbp - 56]
    ja .wasi_ret_einval
    push rcx
    lea rdi, [rbx + rcx]
    mov esi, 64
    call mem_zero
    pop rcx
    mov byte [rbx + rcx + 16], WASI_FT_REGFILE
    mov qword [rbx + rcx + 24], 1
    mov rax, [rsp + STAT_ST_SIZE]
    mov [rbx + rcx + 32], rax
    jmp .wasi_ret_esuccess

; ---- path_open(dirfd, dirflags, path_ptr, path_len, oflags, rights_b, rights_i, fdflags, opened_fd_ptr) ----
.wasi_path_open:
    mov r8d, [r14 + 0]          ; dirfd
    mov r9d, [r14 + 16]         ; path_ptr
    mov r10d, [r14 + 24]        ; path_len
    call .resolve_wasi_path
    test rax, rax
    jz .wasi_ret_enoent
    mov rsi, rax                ; host path

    ; Only allow O_RDONLY for WAD files; avoid creating junk config files
    mov r11d, [r14 + 32]        ; WASI oflags (bit0=CREAT, bit3=TRUNC)
    test r11d, 1                ; O_CREAT?
    jnz .wasi_ret_enoent

    mov edi, AT_FDCWD
    xor edx, edx                ; O_RDONLY
    xor ecx, ecx
    call sys_openat
    test rax, rax
    js .wasi_ret_enoent

    ; Allocate a free WASI fd slot in 5..63
    mov r8d, eax                ; host Linux fd
    lea r9, [rel g_wasi_fd_map]
    mov ecx, 5
.find_slot:
    cmp ecx, WASI_MAX_FDS
    jae .po_close_fail
    cmp dword [r9 + rcx * 4], -1
    je .po_found
    inc ecx
    jmp .find_slot

.po_found:
    mov [r9 + rcx * 4], r8d
    mov eax, [r14 + 64]         ; opened_fd_ptr (arg 8)
    lea rdx, [rax + 4]
    cmp rdx, [rbp - 56]
    ja .po_unmap_fail
    mov [rbx + rax], ecx
    jmp .wasi_ret_esuccess

.po_unmap_fail:
    mov dword [r9 + rcx * 4], -1
.po_close_fail:
    mov edi, r8d
    call sys_close
    jmp .wasi_ret_einval

; ---- fd_read(fd, iovs_ptr, iovs_len, nread_ptr) -> errno ----
.wasi_fd_read:
    mov eax, [r14 + 0]          ; fd
    cmp eax, WASI_MAX_FDS
    jae .wasi_ret_ebadf
    lea rcx, [rel g_wasi_fd_map]
    mov r8d, [rcx + rax * 4]    ; host_fd
    test r8d, r8d
    js .wasi_ret_ebadf

    mov r9d, [r14 + 8]          ; iovs_ptr
    mov r10d, [r14 + 16]        ; iovs_len
    xor r11d, r11d              ; total_read
.fdr_loop:
    test r10d, r10d
    jz .fdr_done
    lea rcx, [r9 + 8]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov eax, [rbx + r9 + 0]     ; buf_ptr
    mov edx, [rbx + r9 + 4]     ; buf_len
    add r9, 8
    dec r10d
    test edx, edx
    jz .fdr_loop
    lea rcx, [rax + rdx]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval

    push r8
    push r9
    push r10
    push r11
    push rdx
    mov edi, r8d
    lea rsi, [rbx + rax]
    call sys_read
    pop rdx
    pop r11
    pop r10
    pop r9
    pop r8
    test rax, rax
    js .wasi_ret_einval
    add r11d, eax
    cmp rax, rdx
    jb .fdr_done                ; short read or EOF
    jmp .fdr_loop

.fdr_done:
    mov eax, [r14 + 24]         ; nread_ptr
    lea rcx, [rax + 4]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov [rbx + rax], r11d
    jmp .wasi_ret_esuccess

; ---- fd_write(fd, iovs_ptr, iovs_len, nwritten_ptr) -> errno ----
.wasi_fd_write:
    mov eax, [r14 + 0]          ; fd
    cmp eax, WASI_MAX_FDS
    jae .wasi_ret_ebadf
    mov [rbp - 64], eax         ; save wasi fd
    lea rcx, [rel g_wasi_fd_map]
    mov r8d, [rcx + rax * 4]    ; host_fd
    test r8d, r8d
    js .wasi_ret_ebadf

    mov r9d, [r14 + 8]          ; iovs_ptr
    mov r10d, [r14 + 16]        ; iovs_len
    xor r11d, r11d              ; total_written
.fdw_loop:
    test r10d, r10d
    jz .fdw_done
    lea rcx, [r9 + 8]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov eax, [rbx + r9 + 0]     ; buf_ptr
    mov edx, [rbx + r9 + 4]     ; buf_len
    add r9, 8
    dec r10d
    test edx, edx
    jz .fdw_loop
    lea rcx, [rax + rdx]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval

    ; fd == 1 (stdout): capture into g_wasi_stdout_buf
    cmp dword [rbp - 64], 1
    je .fdw_capture_stdout
    ; fd == 2 (stderr): accept cleanly without polluting stdout capture
    cmp dword [rbp - 64], 2
    je .fdw_count_only

    ; Regular file fd >= 5
    push r8
    push r9
    push r10
    push r11
    mov edi, r8d
    lea rsi, [rbx + rax]
    call sys_write
    pop r11
    pop r10
    pop r9
    pop r8
    test rax, rax
    js .wasi_ret_einval
    add r11d, eax
    jmp .fdw_loop

.fdw_capture_stdout:
    add r11d, edx
    mov ecx, [rel g_wasi_stdout_len]
    mov esi, (WASI_STDOUT_CAP - 1)
    sub esi, ecx                ; remaining cap
    jle .fdw_loop
    cmp edx, esi
    jbe .fdw_cp_ok
    mov edx, esi
.fdw_cp_ok:
    lea rdi, [rel g_wasi_stdout_buf]
    add rdi, rcx
    lea rsi, [rbx + rax]
    push r8
    push r9
    push r10
    push r11
    push rcx
    push rdx
    call mem_copy
    pop rdx
    pop rcx
    pop r11
    pop r10
    pop r9
    pop r8
    add ecx, edx
    mov [rel g_wasi_stdout_len], ecx
    lea rdi, [rel g_wasi_stdout_buf]
    mov byte [rdi + rcx], 0
    jmp .fdw_loop

.fdw_count_only:
    add r11d, edx
    jmp .fdw_loop

.fdw_done:
    mov eax, [r14 + 24]         ; nwritten_ptr
    lea rcx, [rax + 4]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov [rbx + rax], r11d
    jmp .wasi_ret_esuccess

; ---- fd_seek(fd, offset_i64, whence_i32, newoffset_ptr) -> errno ----
.wasi_fd_seek:
    mov eax, [r14 + 0]          ; fd
    cmp eax, WASI_MAX_FDS
    jae .wasi_ret_ebadf
    lea rcx, [rel g_wasi_fd_map]
    mov edi, [rcx + rax * 4]    ; host_fd
    test edi, edi
    js .wasi_ret_ebadf
    cmp eax, 3
    jb .wasi_ret_espipe

    mov rsi, [r14 + 8]          ; offset (i64)
    mov edx, [r14 + 16]         ; whence (0=SET, 1=CUR, 2=END)
    mov eax, SYS_lseek
    syscall
    test rax, rax
    js .wasi_ret_einval

    mov ecx, [r14 + 24]         ; newoffset_ptr
    lea rdx, [rcx + 8]
    cmp rdx, [rbp - 56]
    ja .wasi_ret_einval
    mov [rbx + rcx], rax
    jmp .wasi_ret_esuccess

; ---- fd_close(fd) -> errno ----
.wasi_fd_close:
    mov eax, [r14 + 0]
    cmp eax, WASI_MAX_FDS
    jae .wasi_ret_ebadf
    cmp eax, 5
    jb .wasi_ret_esuccess
    lea rcx, [rel g_wasi_fd_map]
    mov edi, [rcx + rax * 4]
    test edi, edi
    js .wasi_ret_ebadf
    mov dword [rcx + rax * 4], -1
    call sys_close
    jmp .wasi_ret_esuccess

; ---- clock_time_get(clock_id, precision_i64, time_out_ptr) -> errno ----
.wasi_clock_time_get:
    mov eax, [r14 + 0]          ; 0=REALTIME, 1=MONOTONIC
    mov edi, CLOCK_REALTIME
    cmp eax, 1
    jne .ctg_go
    mov edi, CLOCK_MONOTONIC
.ctg_go:
    mov rsi, rsp
    call sys_clock_gettime
    mov rax, [rsp + 0]          ; tv_sec
    imul rax, 1000000000
    add rax, [rsp + 8]          ; tv_nsec
    mov ecx, [r14 + 16]         ; time_out_ptr
    lea rdx, [rcx + 8]
    cmp rdx, [rbp - 56]
    ja .wasi_ret_einval
    mov [rbx + rcx], rax
    jmp .wasi_ret_esuccess

; ---- random_get(buf_ptr, buf_len) -> errno ----
.wasi_random_get:
    mov eax, [r14 + 0]          ; buf_ptr
    mov esi, [r14 + 8]          ; buf_len
    lea rcx, [rax + rsi]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    lea rdi, [rbx + rax]
    xor edx, edx
    call sys_getrandom
    jmp .wasi_ret_esuccess

; ---- sched_yield() -> errno ----
.wasi_sched_yield:
    call sys_sched_yield
    jmp .wasi_ret_esuccess

; ---- poll_oneoff(in, out, nsubs, nevents_ptr) -> errno ----
.wasi_poll_oneoff:
    mov eax, [r14 + 24]
    lea rcx, [rax + 4]
    cmp rcx, [rbp - 56]
    ja .wasi_ret_einval
    mov dword [rbx + rax], 0
    jmp .wasi_ret_esuccess

; ============================================================================
; Common Return Paths
; ============================================================================
.wasi_ret_esuccess:
    xor eax, eax
    jmp .ret_val_ok
.wasi_ret_ebadf:
    mov eax, WASI_EBADF
    jmp .ret_val_ok
.wasi_ret_einval:
    mov eax, WASI_EINVAL
    jmp .ret_val_ok
.wasi_ret_enoent:
    mov eax, WASI_ENOENT
    jmp .ret_val_ok
.wasi_ret_enosys:
    mov eax, WASI_ENOSYS
    jmp .ret_val_ok
.wasi_ret_espipe:
    mov eax, WASI_ESPIPE
    jmp .ret_val_ok

.ret_zero_ok:
    xor eax, eax
.ret_val_ok:
    test r15, r15
    jz .ret_ok
    mov [r15], rax
.ret_ok:
    xor eax, eax
.epilogue:
    add rsp, 200
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
