// Translated from src/js/wasi.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/js/wasi.asm - Pure x86-64 WASI Preview1 + DOOM Host Import Runtime
// Translates wasi_snapshot_preview1.* and env.dg_* WASM imports directly to Linux syscalls
// and Assemblium's raw ALSA PCM driver (src/sys/alsa.asm).
// Zero libc, zero external libraries.
//
// Exports:
//   wasi_set_wad_path(rdi=path_cstr)
//   wasi_init_env(rdi=argc, rsi=argv_ptrs, rdx=wad_path_or_0)
//   wasi_dispatch_import(rdi=inst, rsi=imp_ptr, rdx=args_qword_ptr, ecx=argc, r8=ret_out_ptr) -> rax
//   wasi_get_stdout_buf(rdi=out_len_ptr) -> rax (buf_ptr)
//   wasi_get_last_fb(rdi=out_w_ptr, rsi=out_h_ptr, rdx=out_frames_ptr) -> rax (fb_ptr)
//   wasi_set_fb_target(rdi=out_ptr, esi=w, edx=h)
//   wasi_push_key(edi=pressed, esi=doom_key)

// ============================================================================
// Shared WasmInstance Offsets (must match src/js/wasm.asm & src/js/wasm_jit.asm)
// ============================================================================

// WASI Preview1 Errno Codes

// WASI Filetypes

.section .rodata, "a", %progbits
.balign 4
s_mod_wasi:
    .ascii "wasi_snapshot_preview1"
s_mod_env:
    .ascii "env"

// WASI function names
s_fd_read:
    .ascii "fd_read"
s_fd_write:
    .ascii "fd_write"
s_fd_seek:
    .ascii "fd_seek"
s_fd_close:
    .ascii "fd_close"
s_fd_fdstat_get:
    .ascii "fd_fdstat_get"
s_fd_fdstat_set_flags:
    .ascii "fd_fdstat_set_flags"
s_fd_filestat_get:
    .ascii "fd_filestat_get"
s_fd_filestat_set_size:
    .ascii "fd_filestat_set_size"
s_fd_sync:
    .ascii "fd_sync"
s_fd_prestat_get:
    .ascii "fd_prestat_get"
s_fd_prestat_dir_name:
    .ascii "fd_prestat_dir_name"
s_path_open:
    .ascii "path_open"
s_path_filestat_get:
    .ascii "path_filestat_get"
s_path_filestat_set_times:
    .ascii "path_filestat_set_times"
s_path_create_directory:
    .ascii "path_create_directory"
s_path_remove_directory:
    .ascii "path_remove_directory"
s_path_unlink_file:
    .ascii "path_unlink_file"
s_path_rename:
    .ascii "path_rename"
s_path_readlink:
    .ascii "path_readlink"
s_clock_time_get:
    .ascii "clock_time_get"
s_args_sizes_get:
    .ascii "args_sizes_get"
s_args_get:
    .ascii "args_get"
s_environ_sizes_get:
    .ascii "environ_sizes_get"
s_environ_get:
    .ascii "environ_get"
s_proc_exit:
    .ascii "proc_exit"
s_random_get:
    .ascii "random_get"
s_sched_yield:
    .ascii "sched_yield"
s_poll_oneoff:
    .ascii "poll_oneoff"

// DOOM host import names
s_dg_draw_frame:
    .ascii "dg_draw_frame"
s_dg_get_ticks_ms:
    .ascii "dg_get_ticks_ms"
s_dg_get_key:
    .ascii "dg_get_key"
s_dg_sleep_ms:
    .ascii "dg_sleep_ms"
s_dg_play_audio:
    .ascii "dg_play_audio"

// Preopen dir names & default argv
s_preopen_wad:
    .ascii "/wad"
s_preopen_dot:
    .byte 0x2e
s_def_arg0:
    .ascii "doomgeneric"
    .byte 0
s_def_arg1:
    .ascii "-iwad"
    .byte 0
s_def_arg2:
    .ascii "/wad/doom.wad"
    .byte 0
s_def_wad_path:
    .ascii "build/third_party/freedoom1.wad"
    .byte 0

.section .data, "aw", %progbits
.balign 8
.balign 8
g_wasi_inited:
    .word 0
g_wasi_realtime:
    .word 0    // 0 = fast virtual sleep for headless tests, 1 = nanosleep
g_wasi_argc:
    .word 3
g_wasi_fb_w:
    .word 0
g_wasi_fb_h:
    .word 0
g_wasi_fb_frames:
    .xword 0
g_wasi_fb_buf:
    .xword 0
g_wasi_fb_target:
    .xword 0
g_wasi_fb_tgt_w:
    .word 0
g_wasi_fb_tgt_h:
    .word 0
g_wasi_start_us:
    .xword 0
g_wasi_virt_ms:
    .xword 0
g_wasi_stdout_len:
    .word 0
g_wasi_key_head:
    .word 0
g_wasi_key_tail:
    .word 0

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_wasi_fd_map:
    .skip 256    // host Linux fd per WASI fd (-1 = unused)
g_wasi_argv_ptrs:
    .skip 128
g_wasi_wad_path:
    .skip 512
g_wasi_path_tmp:
    .skip 512
g_wasi_stdout_buf:
    .skip 65536
g_wasi_keyq_press:
    .skip 256
g_wasi_keyq_code:
    .skip 64

.section .text, "ax", %progbits
.balign 16

.global wasi_set_wad_path
.global wasi_init_env
.global wasi_dispatch_import
.global wasi_get_stdout_buf
.global wasi_get_last_fb
.global wasi_set_fb_target
.global wasi_push_key

// ============================================================================
// wasi_set_wad_path(rdi=path_cstr)
// Copies NUL-terminated path into g_wasi_wad_path.
// ============================================================================
wasi_set_wad_path:
    cbz x0, wasi_set_wad_path.done
    ldrb w14, [x0]
    cbz w14, wasi_set_wad_path.done
    str x19, [x28, #-8]!
    mov x19, x0
    call str_len
    cmp x8, #510
    b.ls wasi_set_wad_path.len_ok
    mov w8, #510
wasi_set_wad_path.len_ok:
    adrp x0, g_wasi_wad_path
    add x0, x0, :lo12:g_wasi_wad_path
    mov x1, x19
    mov x2, x8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    adrp x3, g_wasi_wad_path
    add x3, x3, :lo12:g_wasi_wad_path
    strb wzr, [x3, x8]
    ldr x19, [x28], #8
wasi_set_wad_path.done:
    return

// ============================================================================
// wasi_set_fb_target(rdi=out_ptr, esi=w, edx=h)
// Registers an optional caller framebuffer to receive frames from dg_draw_frame.
// ============================================================================
wasi_set_fb_target:
    adrp x16, g_wasi_fb_target
    add x16, x16, :lo12:g_wasi_fb_target
    str x0, [x16]
    adrp x16, g_wasi_fb_tgt_w
    str w1, [x16, :lo12:g_wasi_fb_tgt_w]
    adrp x16, g_wasi_fb_tgt_h
    str w2, [x16, :lo12:g_wasi_fb_tgt_h]
    return

// ============================================================================
// wasi_push_key(edi=pressed, esi=doom_key)
// Enqueues a DOOM key event for env.dg_get_key.
// ============================================================================
wasi_push_key:
    adrp x16, g_wasi_key_tail
    ldr w8, [x16, :lo12:g_wasi_key_tail]
    add w3, w8, #1
    and w3, w3, #0x3f    // and ecx, (WASI_KEYQ_CAP - 1)
    adrp x16, g_wasi_key_head
    ldr w15, [x16, :lo12:g_wasi_key_head]
    cmp w3, w15
    b.eq wasi_push_key.full
    adrp x2, g_wasi_keyq_press
    add x2, x2, :lo12:g_wasi_keyq_press
    str w0, [x2, x8, lsl #2]
    adrp x2, g_wasi_keyq_code
    add x2, x2, :lo12:g_wasi_keyq_code
    strb w1, [x2, x8]
    adrp x16, g_wasi_key_tail
    str w3, [x16, :lo12:g_wasi_key_tail]
wasi_push_key.full:
    return

// ============================================================================
// wasi_init_env(rdi=argc, rsi=argv_ptrs, rdx=wad_path_or_0)
// Resets WASI file descriptors, stdout capture buffer, frame counter, and clock.
// ============================================================================
wasi_init_env:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x21, x0    // argc
    mov x22, x1    // argv_ptrs
    mov x19, x2    // wad_path_or_0

// Close any previously opened host fds >= 5
    adrp x16, g_wasi_inited
    ldr w14, [x16, :lo12:g_wasi_inited]
    cbz w14, wasi_init_env.reset_fds
    mov w3, #5
wasi_init_env.close_old:
    cmp w3, #64    // cmp ecx, WASI_MAX_FDS
    b.hs wasi_init_env.reset_fds
    adrp x8, g_wasi_fd_map
    add x8, x8, :lo12:g_wasi_fd_map
    ldr w0, [x8, x3, lsl #2]
    cmp w0, #0
    b.mi wasi_init_env.co_next
    str x3, [x28, #-8]!
    call sys_close
    ldr x3, [x28], #8
wasi_init_env.co_next:
    add w3, w3, #1
    b wasi_init_env.close_old

wasi_init_env.reset_fds:
    adrp x8, g_wasi_fd_map
    add x8, x8, :lo12:g_wasi_fd_map
    mov w3, #0
wasi_init_env.init_fd_l:
    cmp w3, #64    // cmp ecx, WASI_MAX_FDS
    b.hs wasi_init_env.fd_defaults
    mov w14, #-1
    str w14, [x8, x3, lsl #2]
    add w3, w3, #1
    b wasi_init_env.init_fd_l

wasi_init_env.fd_defaults:
    str wzr, [x8]    // stdin
    mov w14, #1    // stdout
    str w14, [x8, #4]
    mov w14, #2    // stderr
    str w14, [x8, #8]
    mov w14, #-2    // preopen /wad
    str w14, [x8, #12]
    mov w14, #-3    // preopen .
    str w14, [x8, #16]

// Reset stdout capture, frame counter, virtual timer, key queue
    adrp x16, g_wasi_stdout_len
    str wzr, [x16, :lo12:g_wasi_stdout_len]
    adrp x16, g_wasi_stdout_buf
    strb wzr, [x16, :lo12:g_wasi_stdout_buf]
    adrp x16, g_wasi_fb_w
    str wzr, [x16, :lo12:g_wasi_fb_w]
    adrp x16, g_wasi_fb_h
    str wzr, [x16, :lo12:g_wasi_fb_h]
    adrp x16, g_wasi_fb_frames
    add x16, x16, :lo12:g_wasi_fb_frames
    str xzr, [x16]
    adrp x16, g_wasi_virt_ms
    add x16, x16, :lo12:g_wasi_virt_ms
    str xzr, [x16]
    adrp x16, g_wasi_key_head
    str wzr, [x16, :lo12:g_wasi_key_head]
    adrp x16, g_wasi_key_tail
    str wzr, [x16, :lo12:g_wasi_key_tail]

    call sys_now_us
    adrp x16, g_wasi_start_us
    add x16, x16, :lo12:g_wasi_start_us
    str x8, [x16]

// Set WAD path if supplied or default if empty
    cbz x19, wasi_init_env.chk_def_wad
    mov x0, x19
    call wasi_set_wad_path
    b wasi_init_env.set_argv
wasi_init_env.chk_def_wad:
    adrp x16, g_wasi_wad_path
    ldrb w14, [x16, :lo12:g_wasi_wad_path]
    cbnz w14, wasi_init_env.set_argv
    adrp x0, s_def_wad_path
    add x0, x0, :lo12:s_def_wad_path
    call wasi_set_wad_path

wasi_init_env.set_argv:
    cmp x21, #0
    b.le wasi_init_env.def_argv
    cbz x22, wasi_init_env.def_argv
    cmp x21, #16
    b.ls wasi_init_env.cp_argv
    mov w21, #16
wasi_init_env.cp_argv:
    adrp x16, g_wasi_argc
    str w21, [x16, :lo12:g_wasi_argc]
    mov w3, #0
    adrp x2, g_wasi_argv_ptrs
    add x2, x2, :lo12:g_wasi_argv_ptrs
wasi_init_env.av_l:
    cmp w3, w21
    b.hs wasi_init_env.done_init
    ldr x8, [x22, x3, lsl #3]
    str x8, [x2, x3, lsl #3]
    add w3, w3, #1
    b wasi_init_env.av_l

wasi_init_env.def_argv:
    mov w14, #3
    adrp x16, g_wasi_argc
    str w14, [x16, :lo12:g_wasi_argc]
    adrp x2, g_wasi_argv_ptrs
    add x2, x2, :lo12:g_wasi_argv_ptrs
    adrp x8, s_def_arg0
    add x8, x8, :lo12:s_def_arg0
    str x8, [x2]
    adrp x8, s_def_arg1
    add x8, x8, :lo12:s_def_arg1
    str x8, [x2, #8]
    adrp x8, s_def_arg2
    add x8, x8, :lo12:s_def_arg2
    str x8, [x2, #16]

wasi_init_env.done_init:
    mov w14, #1
    adrp x16, g_wasi_inited
    str w14, [x16, :lo12:g_wasi_inited]
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// wasi_get_stdout_buf(rdi=out_len_ptr) -> rax = ptr to NUL-terminated stdout capture
// ============================================================================
wasi_get_stdout_buf:
    cbz x0, wasi_get_stdout_buf.no_len
    adrp x16, g_wasi_stdout_len
    ldr w8, [x16, :lo12:g_wasi_stdout_len]
    str x8, [x0]
wasi_get_stdout_buf.no_len:
    adrp x8, g_wasi_stdout_buf
    add x8, x8, :lo12:g_wasi_stdout_buf
    return

// ============================================================================
// wasi_get_last_fb(rdi=out_w_ptr, rsi=out_h_ptr, rdx=out_frames_ptr) -> rax = fb_ptr
// ============================================================================
wasi_get_last_fb:
    cbz x0, wasi_get_last_fb.no_w
    adrp x16, g_wasi_fb_w
    ldr w8, [x16, :lo12:g_wasi_fb_w]
    str w8, [x0]
wasi_get_last_fb.no_w:
    cbz x1, wasi_get_last_fb.no_h
    adrp x16, g_wasi_fb_h
    ldr w8, [x16, :lo12:g_wasi_fb_h]
    str w8, [x1]
wasi_get_last_fb.no_h:
    cbz x2, wasi_get_last_fb.no_f
    adrp x16, g_wasi_fb_frames
    add x16, x16, :lo12:g_wasi_fb_frames
    ldr x8, [x16]
    str x8, [x2]
wasi_get_last_fb.no_f:
    adrp x16, g_wasi_fb_buf
    add x16, x16, :lo12:g_wasi_fb_buf
    ldr x8, [x16]
    return

// ============================================================================
// Helper macro: match import name against string literal
// ============================================================================

// ============================================================================
// wasi_dispatch_import(rdi=inst, rsi=imp_ptr, rdx=args_qword_ptr,
//                      ecx=argc, r8=ret_out_ptr) -> rax
// Returns:
//   0  = success (return value stored in *ret_out_ptr if non-null)
//   1  = clean proc_exit (exit code saved in [inst + WI_EXIT_CODE])
//  -1  = unknown import or memory trap
// ============================================================================
wasi_dispatch_import:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #200    // scratch for stat(144B), timespec(16B), locals

// Ensure WASI environment is initialized at least once
    adrp x16, g_wasi_inited
    ldr w14, [x16, :lo12:g_wasi_inited]
    cbnz w14, wasi_dispatch_import.inited
    stp x1, x0, [x28, #-16]!
    stp x3, x2, [x28, #-16]!
    str x4, [x28, #-8]!
    mov w0, #0
    mov w1, #0
    mov w2, #0
    call wasi_init_env
    ldp x4, x3, [x28], #16
    ldp x2, x1, [x28], #16
    ldr x0, [x28], #8
wasi_dispatch_import.inited:

    mov x21, x0    // WasmInstance*
    mov x22, x1    // WasmImport*
    mov x23, x2    // args_qword_ptr
    mov x24, x4    // ret_out_ptr
    str w3, [x20, #-48]    // argc (saved)

    ldr x19, [x21, #24]    // mov rbx, [r12 + WI_MEM_PTR]  ; linear memory base
    ldr x8, [x21, #32]    // mov rax, [r12 + WI_MEM_LEN]
    str x8, [x20, #-56]    // linear memory len

// Check module name: "env" vs "wasi_snapshot_preview1"
    ldr x0, [x22]    // mov rdi, [r13 + WIMP_MOD_PTR]
    ldr w1, [x22, #8]    // mov esi, [r13 + WIMP_MOD_LEN]
    adrp x2, s_mod_env
    add x2, x2, :lo12:s_mod_env
    mov w3, #3    // mov ecx, L_MOD_ENV
    call str_eq
    cbnz w8, wasi_dispatch_import.dispatch_env

    ldr x0, [x22]    // mov rdi, [r13 + WIMP_MOD_PTR]
    ldr w1, [x22, #8]    // mov esi, [r13 + WIMP_MOD_LEN]
    adrp x2, s_mod_wasi
    add x2, x2, :lo12:s_mod_wasi
    mov w3, #22    // mov ecx, L_MOD_WASI
    call str_eq
    cbnz w8, wasi_dispatch_import.dispatch_wasi

// Unknown module -> return 0 cleanly for optional host imports
    b wasi_dispatch_import.ret_zero_ok

// ============================================================================
// env.* DOOM Host Imports
// ============================================================================
wasi_dispatch_import.dispatch_env:
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_dg_draw_frame
    add x2, x2, :lo12:s_dg_draw_frame
    mov w3, #13
    call str_eq
    cbnz w8, wasi_dispatch_import.env_dg_draw_frame
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_dg_get_ticks_ms
    add x2, x2, :lo12:s_dg_get_ticks_ms
    mov w3, #15
    call str_eq
    cbnz w8, wasi_dispatch_import.env_dg_get_ticks_ms
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_dg_get_key
    add x2, x2, :lo12:s_dg_get_key
    mov w3, #10
    call str_eq
    cbnz w8, wasi_dispatch_import.env_dg_get_key
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_dg_sleep_ms
    add x2, x2, :lo12:s_dg_sleep_ms
    mov w3, #11
    call str_eq
    cbnz w8, wasi_dispatch_import.env_dg_sleep_ms
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_dg_play_audio
    add x2, x2, :lo12:s_dg_play_audio
    mov w3, #13
    call str_eq
    cbnz w8, wasi_dispatch_import.env_dg_play_audio
    b wasi_dispatch_import.ret_zero_ok

// dg_draw_frame(fb_ptr, width, height)
wasi_dispatch_import.env_dg_draw_frame:
    ldr w8, [x23]    // fb_ptr (u32)
    ldr w3, [x23, #8]    // w
    ldr w2, [x23, #16]    // h
    cmp w3, #0
    b.le wasi_dispatch_import.ret_zero_ok
    cmp w2, #0
    b.le wasi_dispatch_import.ret_zero_ok
// byte_size = w * h * 4
    mov w4, w3
    mul x4, x2, x4
    lsl x4, x4, #2
    cmp x4, #4194304    // cmp r8, WASI_FB_MAX_BYTES
    b.hi wasi_dispatch_import.ret_zero_ok
    add x5, x8, x4
    ldr x15, [x20, #-56]
    cmp x5, x15
    b.hi wasi_dispatch_import.ret_zero_ok

// Lazily allocate persistent framebuffer copy buffer
    str x8, [x20, #-64]    // fb_ptr
    str x3, [x20, #-72]    // w
    str x2, [x20, #-80]    // h
    str x4, [x20, #-88]    // byte_size
    adrp x16, g_wasi_fb_buf
    add x16, x16, :lo12:g_wasi_fb_buf
    ldr x14, [x16]
    cbnz x14, wasi_dispatch_import.fb_have_buf
    mov w0, #0x400000    // mov rdi, WASI_FB_MAX_BYTES
    call mem_alloc_pages
    cbz x8, wasi_dispatch_import.ret_zero_ok
    adrp x16, g_wasi_fb_buf
    add x16, x16, :lo12:g_wasi_fb_buf
    str x8, [x16]
wasi_dispatch_import.fb_have_buf:
    adrp x16, g_wasi_fb_buf
    add x16, x16, :lo12:g_wasi_fb_buf
    ldr x0, [x16]
    ldr x1, [x20, #-64]
    add x1, x1, x19    // src = mem + fb_ptr
    ldr x2, [x20, #-88]
    call mem_copy

// Convert DG_ScreenBuffer in WASM memory in-place from 0x00RRGGBB ([B,G,R,0])
// to HTML5 Canvas RGBA ([R,G,B,0xFF]) so demo/doom_real.html putImageData renders
// vivid full-color DOOM frames directly onto <canvas> (g_wasi_fb_buf stays untouched).
    ldr x1, [x20, #-64]
    add x1, x1, x19
    ldr x3, [x20, #-88]
    lsr x3, x3, #2
wasi_dispatch_import.fb_to_rgba:
    cbz x3, wasi_dispatch_import.fb_rgba_done
    ldr w8, [x1]    // 0x00_RR_GG_BB
    mov w2, w8
    and w8, w8, #0xff00    // 0x00_00_GG_00
    rev w2, w2    // 0xBB_GG_RR_00
    lsr w2, w2, #8    // 0x00_BB_GG_RR
    and w2, w2, #0xff00ff    // 0x00_BB_00_RR
    orr w8, w8, w2
    orr w8, w8, #0xff000000    // 0xFF_BB_GG_RR = bytes [R, G, B, 0xFF]
    str w8, [x1]
    add x1, x1, #4
    sub x3, x3, #1
    b wasi_dispatch_import.fb_to_rgba
wasi_dispatch_import.fb_rgba_done:

    ldr w8, [x20, #-72]
    adrp x16, g_wasi_fb_w
    str w8, [x16, :lo12:g_wasi_fb_w]
    ldr w8, [x20, #-80]
    adrp x16, g_wasi_fb_h
    str w8, [x16, :lo12:g_wasi_fb_h]
    adrp x16, g_wasi_fb_frames
    add x16, x16, :lo12:g_wasi_fb_frames
    ldr x14, [x16]
    add x14, x14, #1
    str x14, [x16]

// Also mirror into caller target buffer if registered with matching size
    adrp x16, g_wasi_fb_target
    add x16, x16, :lo12:g_wasi_fb_target
    ldr x0, [x16]
    cbz x0, wasi_dispatch_import.ret_zero_ok
    adrp x16, g_wasi_fb_tgt_w
    ldr w8, [x16, :lo12:g_wasi_fb_tgt_w]
    adrp x16, g_wasi_fb_tgt_h
    ldr w14, [x16, :lo12:g_wasi_fb_tgt_h]
    mul w8, w14, w8
    lsl x8, x8, #2
    ldr x2, [x20, #-88]
    cmp x2, x8
    b.ls wasi_dispatch_import.fb_cp_tgt
    mov x2, x8
wasi_dispatch_import.fb_cp_tgt:
    adrp x16, g_wasi_fb_buf
    add x16, x16, :lo12:g_wasi_fb_buf
    ldr x1, [x16]
    call mem_copy
    b wasi_dispatch_import.ret_zero_ok

// dg_get_ticks_ms() -> i32
wasi_dispatch_import.env_dg_get_ticks_ms:
    call sys_now_us
    adrp x16, g_wasi_start_us
    add x16, x16, :lo12:g_wasi_start_us
    ldr x15, [x16]
    sub x8, x8, x15
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3    // real elapsed ms
    msub x2, x12, x3, x8
    mov x8, x12
    adrp x16, g_wasi_virt_ms
    add x16, x16, :lo12:g_wasi_virt_ms
    ldr x15, [x16]
    add x8, x8, x15
    mov w8, w8
    b wasi_dispatch_import.ret_val_ok

// dg_get_key(pressed_ptr, key_ptr) -> i32 (1 if event popped, 0 if empty)
wasi_dispatch_import.env_dg_get_key:
    adrp x16, g_wasi_key_head
    ldr w8, [x16, :lo12:g_wasi_key_head]
    adrp x16, g_wasi_key_tail
    ldr w15, [x16, :lo12:g_wasi_key_tail]
    cmp w8, w15
    b.eq wasi_dispatch_import.ret_zero_ok
// Pop event
    adrp x3, g_wasi_keyq_press
    add x3, x3, :lo12:g_wasi_keyq_press
    ldr w2, [x3, x8, lsl #2]
    adrp x3, g_wasi_keyq_code
    add x3, x3, :lo12:g_wasi_keyq_code
    ldrb w4, [x3, x8]
    add w8, w8, #1
    and w8, w8, #0x3f    // and eax, (WASI_KEYQ_CAP - 1)
    adrp x16, g_wasi_key_head
    str w8, [x16, :lo12:g_wasi_key_head]

    ldr w8, [x23]    // pressed_ptr
    add x3, x8, #4
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.ret_zero_ok
    str w2, [x19, x8]

    ldr w8, [x23, #8]    // key_ptr
    add x3, x8, #1
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.ret_zero_ok
    strb w4, [x19, x8]

    mov w8, #1
    b wasi_dispatch_import.ret_val_ok

// dg_sleep_ms(ms)
wasi_dispatch_import.env_dg_sleep_ms:
    ldr w8, [x23]
    adrp x16, g_wasi_realtime
    ldr w14, [x16, :lo12:g_wasi_realtime]
    cbnz w14, wasi_dispatch_import.sleep_real
// Fast headless virtual clock advance (keeps DOOM 35Hz loop blazing fast!)
    cmp w8, #50
    b.ls wasi_dispatch_import.sm_ok
    mov w8, #50
wasi_dispatch_import.sm_ok:
    cbnz w8, wasi_dispatch_import.sm_add
    mov w8, #1
wasi_dispatch_import.sm_add:
    adrp x16, g_wasi_virt_ms
    add x16, x16, :lo12:g_wasi_virt_ms
    ldr x14, [x16]
    add x14, x14, x8
    str x14, [x16]
    b wasi_dispatch_import.ret_zero_ok
wasi_dispatch_import.sleep_real:
// nanosleep(ms)
    mov w2, #0
    mov w3, #1000
    mov w15, w3    // rax = sec, rdx = ms_rem
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str x8, [x28]
    movz x13, #0x4240
    movk x13, #0xf, lsl #16
    mul x2, x2, x13
    str x2, [x28, #8]
    mov x0, x28
    mov w1, #0
    call sys_nanosleep
    b wasi_dispatch_import.ret_zero_ok

// dg_play_audio(pcm_ptr, frames)
wasi_dispatch_import.env_dg_play_audio:
    ldr w8, [x23]    // pcm_ptr
    ldr w1, [x23, #8]    // frames
    cmp w1, #0
    b.le wasi_dispatch_import.ret_zero_ok
    mov x3, x1
    lsl x3, x3, #2    // stereo S16_LE = 4 bytes/frame
    add x2, x8, x3
    ldr x15, [x20, #-56]
    cmp x2, x15
    b.hi wasi_dispatch_import.ret_zero_ok
    add x0, x19, x8
    call alsa_write_pcm
    b wasi_dispatch_import.ret_zero_ok

// ============================================================================
// wasi_snapshot_preview1.* Imports
// ============================================================================
wasi_dispatch_import.dispatch_wasi:
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_write
    add x2, x2, :lo12:s_fd_write
    mov w3, #8
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_fd_write
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_read
    add x2, x2, :lo12:s_fd_read
    mov w3, #7
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_fd_read
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_seek
    add x2, x2, :lo12:s_fd_seek
    mov w3, #7
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_fd_seek
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_close
    add x2, x2, :lo12:s_fd_close
    mov w3, #8
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_fd_close
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_fdstat_get
    add x2, x2, :lo12:s_fd_fdstat_get
    mov w3, #13
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_fd_fdstat_get
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_fdstat_set_flags
    add x2, x2, :lo12:s_fd_fdstat_set_flags
    mov w3, #19
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_esuccess
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_filestat_get
    add x2, x2, :lo12:s_fd_filestat_get
    mov w3, #15
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_fd_filestat_get
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_filestat_set_size
    add x2, x2, :lo12:s_fd_filestat_set_size
    mov w3, #20
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_esuccess
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_sync
    add x2, x2, :lo12:s_fd_sync
    mov w3, #7
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_esuccess
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_prestat_get
    add x2, x2, :lo12:s_fd_prestat_get
    mov w3, #14
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_fd_prestat_get
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_fd_prestat_dir_name
    add x2, x2, :lo12:s_fd_prestat_dir_name
    mov w3, #19
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_fd_prestat_dir_name
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_path_open
    add x2, x2, :lo12:s_path_open
    mov w3, #9
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_path_open
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_path_filestat_get
    add x2, x2, :lo12:s_path_filestat_get
    mov w3, #17
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_path_filestat_get
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_path_filestat_set_times
    add x2, x2, :lo12:s_path_filestat_set_times
    mov w3, #23
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_esuccess
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_path_create_directory
    add x2, x2, :lo12:s_path_create_directory
    mov w3, #21
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_enosys
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_path_remove_directory
    add x2, x2, :lo12:s_path_remove_directory
    mov w3, #21
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_enosys
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_path_unlink_file
    add x2, x2, :lo12:s_path_unlink_file
    mov w3, #16
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_enosys
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_path_rename
    add x2, x2, :lo12:s_path_rename
    mov w3, #11
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_enosys
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_path_readlink
    add x2, x2, :lo12:s_path_readlink
    mov w3, #13
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_enoent
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_clock_time_get
    add x2, x2, :lo12:s_clock_time_get
    mov w3, #14
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_clock_time_get
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_args_sizes_get
    add x2, x2, :lo12:s_args_sizes_get
    mov w3, #14
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_args_sizes_get
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_args_get
    add x2, x2, :lo12:s_args_get
    mov w3, #8
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_args_get
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_environ_sizes_get
    add x2, x2, :lo12:s_environ_sizes_get
    mov w3, #17
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_environ_sizes_get
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_environ_get
    add x2, x2, :lo12:s_environ_get
    mov w3, #11
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_ret_esuccess
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_proc_exit
    add x2, x2, :lo12:s_proc_exit
    mov w3, #9
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_proc_exit
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_random_get
    add x2, x2, :lo12:s_random_get
    mov w3, #10
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_random_get
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_sched_yield
    add x2, x2, :lo12:s_sched_yield
    mov w3, #11
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_sched_yield
    ldr x0, [x22, #16]
    ldr w1, [x22, #12]
    adrp x2, s_poll_oneoff
    add x2, x2, :lo12:s_poll_oneoff
    mov w3, #11
    call str_eq
    cbnz w8, wasi_dispatch_import.wasi_poll_oneoff
    b wasi_dispatch_import.wasi_ret_enosys

// ---- proc_exit(code) ----
wasi_dispatch_import.wasi_proc_exit:
    ldr w8, [x23]
    str w8, [x21, #156]    // mov [r12 + WI_EXIT_CODE], eax
    mov w14, #1    // mov dword [r12 + WI_EXIT_FLAG], 1
    str w14, [x21, #152]
    cbz x24, wasi_dispatch_import.pe_ret
    str xzr, [x24]
wasi_dispatch_import.pe_ret:
    mov w8, #1    // signal clean proc_exit
    b wasi_dispatch_import.epilogue

// ---- args_sizes_get(argc_ptr, argv_buf_size_ptr) -> errno ----
wasi_dispatch_import.wasi_args_sizes_get:
    ldr w8, [x23]    // argc_ptr
    add x3, x8, #4
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    adrp x16, g_wasi_argc
    ldr w2, [x16, :lo12:g_wasi_argc]
    str w2, [x19, x8]

// Sum strlen(argv[i]) + 1
    mov w4, #0    // total bytes
    mov w5, #0    // i
wasi_dispatch_import.asg_l:
    adrp x16, g_wasi_argc
    ldr w15, [x16, :lo12:g_wasi_argc]
    cmp w5, w15
    b.hs wasi_dispatch_import.asg_store
    adrp x3, g_wasi_argv_ptrs
    add x3, x3, :lo12:g_wasi_argv_ptrs
    ldr x0, [x3, x5, lsl #3]
    stp x5, x4, [x28, #-16]!
    call str_len
    ldp x5, x4, [x28], #16
    add w4, w4, w8
    add w4, w4, #1
    add w5, w5, #1
    b wasi_dispatch_import.asg_l
wasi_dispatch_import.asg_store:
    ldr w8, [x23, #8]    // argv_buf_size_ptr
    add x3, x8, #4
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str w4, [x19, x8]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- args_get(argv_ptr, argv_buf_ptr) -> errno ----
wasi_dispatch_import.wasi_args_get:
    ldr w4, [x23]    // argv_ptr (u32)
    ldr w5, [x23, #8]    // argv_buf_ptr (u32)
    mov w9, #0    // i = 0
wasi_dispatch_import.ag_l:
    adrp x16, g_wasi_argc
    ldr w15, [x16, :lo12:g_wasi_argc]
    cmp w9, w15
    b.hs wasi_dispatch_import.wasi_ret_esuccess
    add x3, x4, #4
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str w5, [x19, x4]    // argv[i] = cur_buf_ptr
    add x4, x4, #4

    adrp x3, g_wasi_argv_ptrs
    add x3, x3, :lo12:g_wasi_argv_ptrs
    ldr x0, [x3, x9, lsl #3]
    stp x5, x4, [x28, #-16]!
    stp x0, x9, [x28, #-16]!
    call str_len
    ldr x1, [x28], #8    // src
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    add x10, x8, #1    // len + NUL
    add x3, x5, x10
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    add x0, x19, x5
    mov x2, x10
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    call mem_copy
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    add x5, x5, x10
    add w9, w9, #1
    b wasi_dispatch_import.ag_l

// ---- environ_sizes_get(cnt_ptr, sz_ptr) -> errno ----
wasi_dispatch_import.wasi_environ_sizes_get:
    ldr w8, [x23]
    add x3, x8, #4
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str wzr, [x19, x8]
    ldr w8, [x23, #8]
    add x3, x8, #4
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str wzr, [x19, x8]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- fd_prestat_get(fd, buf_ptr) -> errno ----
wasi_dispatch_import.wasi_fd_prestat_get:
    ldr w8, [x23]    // fd
    ldr w3, [x23, #8]    // buf_ptr
    add x2, x3, #8
    ldr x15, [x20, #-56]
    cmp x2, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    cmp w8, #3
    b.eq wasi_dispatch_import.pre_wad
    cmp w8, #4
    b.eq wasi_dispatch_import.pre_dot
    b wasi_dispatch_import.wasi_ret_ebadf
wasi_dispatch_import.pre_wad:
    str wzr, [x19, x3]    // PREOPENTYPE_DIR
    mov w14, #4    // len("/wad")
    add x16, x19, x3
    str w14, [x16, #4]
    b wasi_dispatch_import.wasi_ret_esuccess
wasi_dispatch_import.pre_dot:
    str wzr, [x19, x3]
    mov w14, #1    // len(".")
    add x16, x19, x3
    str w14, [x16, #4]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- fd_prestat_dir_name(fd, path_ptr, path_len) -> errno ----
wasi_dispatch_import.wasi_fd_prestat_dir_name:
    ldr w8, [x23]    // fd
    ldr w3, [x23, #8]    // path_ptr
    ldr w2, [x23, #16]    // path_len
    add x4, x3, x2
    ldr x15, [x20, #-56]
    cmp x4, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    cmp w8, #3
    b.eq wasi_dispatch_import.pdn_wad
    cmp w8, #4
    b.eq wasi_dispatch_import.pdn_dot
    b wasi_dispatch_import.wasi_ret_ebadf
wasi_dispatch_import.pdn_wad:
    cmp w2, #4
    b.ls wasi_dispatch_import.pdn_w_cp
    mov w2, #4
wasi_dispatch_import.pdn_w_cp:
    add x0, x19, x3
    adrp x1, s_preopen_wad
    add x1, x1, :lo12:s_preopen_wad
    call mem_copy
    b wasi_dispatch_import.wasi_ret_esuccess
wasi_dispatch_import.pdn_dot:
    cmp w2, #1
    b.ls wasi_dispatch_import.pdn_d_cp
    mov w2, #1
wasi_dispatch_import.pdn_d_cp:
    add x0, x19, x3
    adrp x1, s_preopen_dot
    add x1, x1, :lo12:s_preopen_dot
    call mem_copy
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- fd_fdstat_get(fd, stat_ptr) -> errno ----
wasi_dispatch_import.wasi_fd_fdstat_get:
    ldr w8, [x23]    // fd
    cmp w8, #64    // cmp eax, WASI_MAX_FDS
    b.hs wasi_dispatch_import.wasi_ret_ebadf
    adrp x3, g_wasi_fd_map
    add x3, x3, :lo12:g_wasi_fd_map
    ldr w2, [x3, x8, lsl #2]
    cmn w2, #1
    b.eq wasi_dispatch_import.wasi_ret_ebadf

    ldr w3, [x23, #8]    // stat_ptr
    add x4, x3, #24
    ldr x15, [x20, #-56]
    cmp x4, x15
    b.hi wasi_dispatch_import.wasi_ret_einval

// Zero 24-byte fdstat struct
    str xzr, [x19, x3]
    mov x14, #-1    // rights_base = all
    add x16, x19, x3
    str x14, [x16, #8]
    mov x14, #-1    // rights_inheriting = all
    add x16, x19, x3
    str x14, [x16, #16]
    cmp w8, #3
    b.lo wasi_dispatch_import.fdst_char
    cmp w8, #5
    b.lo wasi_dispatch_import.fdst_dir
    mov w14, #4    // mov byte [rbx + rcx + 0], WASI_FT_REGFILE
    strb w14, [x19, x3]
    b wasi_dispatch_import.wasi_ret_esuccess
wasi_dispatch_import.fdst_char:
    mov w14, #2    // mov byte [rbx + rcx + 0], WASI_FT_CHARDEV
    strb w14, [x19, x3]
    b wasi_dispatch_import.wasi_ret_esuccess
wasi_dispatch_import.fdst_dir:
    mov w14, #3    // mov byte [rbx + rcx + 0], WASI_FT_DIRECTORY
    strb w14, [x19, x3]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- fd_filestat_get(fd, buf_ptr) -> errno ----
wasi_dispatch_import.wasi_fd_filestat_get:
    ldr w8, [x23]    // fd
    cmp w8, #64    // cmp eax, WASI_MAX_FDS
    b.hs wasi_dispatch_import.wasi_ret_ebadf
    adrp x3, g_wasi_fd_map
    add x3, x3, :lo12:g_wasi_fd_map
    ldr w2, [x3, x8, lsl #2]
    cmn w2, #1
    b.eq wasi_dispatch_import.wasi_ret_ebadf

    ldr w3, [x23, #8]    // buf_ptr
    add x4, x3, #64
    ldr x15, [x20, #-56]
    cmp x4, x15
    b.hi wasi_dispatch_import.wasi_ret_einval

    stp x2, x3, [x28, #-16]!
    str x8, [x28, #-8]!
    add x0, x19, x3
    mov w1, #64
    call mem_zero
    ldp x8, x2, [x28], #16
    ldr x3, [x28], #8

    mov x14, #1    // nlink = 1
    add x16, x19, x3
    str x14, [x16, #24]
    cmp w8, #3
    b.lo wasi_dispatch_import.fs_char
    cmp w8, #5
    b.lo wasi_dispatch_import.fs_dir
    mov w14, #4    // mov byte [rbx + rcx + 16], WASI_FT_REGFILE
    add x16, x19, x3
    strb w14, [x16, #16]
// fstat host fd
    mov w0, w2
    mov x1, x28
    str x3, [x28, #-8]!
    call sys_fstat
    ldr x3, [x28], #8
    cmp x8, #0
    b.mi wasi_dispatch_import.wasi_ret_esuccess
    ldr x8, [x28, #48]    // mov rax, [rsp + STAT_ST_SIZE]
    add x16, x19, x3
    str x8, [x16, #32]
    b wasi_dispatch_import.wasi_ret_esuccess
wasi_dispatch_import.fs_char:
    mov w14, #2    // mov byte [rbx + rcx + 16], WASI_FT_CHARDEV
    add x16, x19, x3
    strb w14, [x16, #16]
    b wasi_dispatch_import.wasi_ret_esuccess
wasi_dispatch_import.fs_dir:
    mov w14, #3    // mov byte [rbx + rcx + 16], WASI_FT_DIRECTORY
    add x16, x19, x3
    strb w14, [x16, #16]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- Internal helper: resolve WASI path -> host path ptr in rax (0 if rejected) ----
// r8d = dirfd, r9d = path_ptr, r10d = path_len
wasi_dispatch_import.resolve_wasi_path:
    cmp w9, #500
    b.hi wasi_dispatch_import.rp_bad
    add x3, x5, x9
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.rp_bad
// Copy into g_wasi_path_tmp + NUL
    adrp x0, g_wasi_path_tmp
    add x0, x0, :lo12:g_wasi_path_tmp
    add x1, x19, x5
    mov w2, w9
    stp x9, x4, [x28, #-16]!
    call mem_copy
    ldp x9, x4, [x28], #16
    adrp x0, g_wasi_path_tmp
    add x0, x0, :lo12:g_wasi_path_tmp
    strb wzr, [x0, x9]

// If dirfd == 3 (/wad) or path ends with .wad/.WAD -> map directly to g_wasi_wad_path!
    cmp w4, #3
    b.eq wasi_dispatch_import.rp_check_wad_dir
    cmp w9, #4
    b.lo wasi_dispatch_import.rp_direct
    add x16, x0, x9
    ldr w8, [x16, #-4]
    movz w13, #0x2000    // ASCII lowercase last 3 chars
    movk w13, #0x2020, lsl #16
    orr w8, w8, w13
    movz w13, #0x772e    // ".wad" little-endian
    movk w13, #0x6461, lsl #16
    cmp w8, w13
    b.eq wasi_dispatch_import.rp_use_wad
    b wasi_dispatch_import.rp_direct

wasi_dispatch_import.rp_check_wad_dir:
// Inside /wad preopen, map any .wad file (doom.wad, doom1.wad, freedoom1.wad) to g_wasi_wad_path
    cmp w9, #4
    b.lo wasi_dispatch_import.rp_bad
    add x16, x0, x9
    ldr w8, [x16, #-4]
    movz w13, #0x2000
    movk w13, #0x2020, lsl #16
    orr w8, w8, w13
    movz w13, #0x772e
    movk w13, #0x6461, lsl #16
    cmp w8, w13
    b.eq wasi_dispatch_import.rp_use_wad
    b wasi_dispatch_import.rp_bad

wasi_dispatch_import.rp_use_wad:
    adrp x8, g_wasi_wad_path
    add x8, x8, :lo12:g_wasi_wad_path
    return
wasi_dispatch_import.rp_direct:
    adrp x8, g_wasi_path_tmp
    add x8, x8, :lo12:g_wasi_path_tmp
    return
wasi_dispatch_import.rp_bad:
    mov w8, #0
    return

// ---- path_filestat_get(dirfd, flags, path_ptr, path_len, buf_ptr) -> errno ----
wasi_dispatch_import.wasi_path_filestat_get:
    ldr w4, [x23]    // dirfd
    ldr w5, [x23, #16]    // path_ptr
    ldr w9, [x23, #24]    // path_len
    call wasi_dispatch_import.resolve_wasi_path
    cbz x8, wasi_dispatch_import.wasi_ret_enoent

    mov x0, x8
    mov x1, x28
    call sys_stat
    cmp x8, #0
    b.mi wasi_dispatch_import.wasi_ret_enoent

    ldr w3, [x23, #32]    // buf_ptr
    add x4, x3, #64
    ldr x15, [x20, #-56]
    cmp x4, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str x3, [x28, #-8]!
    add x0, x19, x3
    mov w1, #64
    call mem_zero
    ldr x3, [x28], #8
    mov w14, #4    // mov byte [rbx + rcx + 16], WASI_FT_REGFILE
    add x16, x19, x3
    strb w14, [x16, #16]
    mov x14, #1
    add x16, x19, x3
    str x14, [x16, #24]
    ldr x8, [x28, #48]    // mov rax, [rsp + STAT_ST_SIZE]
    add x16, x19, x3
    str x8, [x16, #32]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- path_open(dirfd, dirflags, path_ptr, path_len, oflags, rights_b, rights_i, fdflags, opened_fd_ptr) ----
wasi_dispatch_import.wasi_path_open:
    ldr w4, [x23]    // dirfd
    ldr w5, [x23, #16]    // path_ptr
    ldr w9, [x23, #24]    // path_len
    call wasi_dispatch_import.resolve_wasi_path
    cbz x8, wasi_dispatch_import.wasi_ret_enoent
    mov x1, x8    // host path

// Only allow O_RDONLY for WAD files; avoid creating junk config files
    ldr w10, [x23, #32]    // WASI oflags (bit0=CREAT, bit3=TRUNC)
    tst w10, #0x1    // O_CREAT?
    b.ne wasi_dispatch_import.wasi_ret_enoent

    mov w0, #-100    // mov edi, AT_FDCWD
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi wasi_dispatch_import.wasi_ret_enoent

// Allocate a free WASI fd slot in 5..63
    mov w4, w8    // host Linux fd
    adrp x5, g_wasi_fd_map
    add x5, x5, :lo12:g_wasi_fd_map
    mov w3, #5
wasi_dispatch_import.find_slot:
    cmp w3, #64    // cmp ecx, WASI_MAX_FDS
    b.hs wasi_dispatch_import.po_close_fail
    ldr w14, [x5, x3, lsl #2]
    cmn w14, #1
    b.eq wasi_dispatch_import.po_found
    add w3, w3, #1
    b wasi_dispatch_import.find_slot

wasi_dispatch_import.po_found:
    str w4, [x5, x3, lsl #2]
    ldr w8, [x23, #64]    // opened_fd_ptr (arg 8)
    add x2, x8, #4
    ldr x15, [x20, #-56]
    cmp x2, x15
    b.hi wasi_dispatch_import.po_unmap_fail
    str w3, [x19, x8]
    b wasi_dispatch_import.wasi_ret_esuccess

wasi_dispatch_import.po_unmap_fail:
    mov w14, #-1
    str w14, [x5, x3, lsl #2]
wasi_dispatch_import.po_close_fail:
    mov w0, w4
    call sys_close
    b wasi_dispatch_import.wasi_ret_einval

// ---- fd_read(fd, iovs_ptr, iovs_len, nread_ptr) -> errno ----
wasi_dispatch_import.wasi_fd_read:
    ldr w8, [x23]    // fd
    cmp w8, #64    // cmp eax, WASI_MAX_FDS
    b.hs wasi_dispatch_import.wasi_ret_ebadf
    adrp x3, g_wasi_fd_map
    add x3, x3, :lo12:g_wasi_fd_map
    ldr w4, [x3, x8, lsl #2]    // host_fd
    cmp w4, #0
    b.mi wasi_dispatch_import.wasi_ret_ebadf

    ldr w5, [x23, #8]    // iovs_ptr
    ldr w9, [x23, #16]    // iovs_len
    mov w10, #0    // total_read
wasi_dispatch_import.fdr_loop:
    cbz w9, wasi_dispatch_import.fdr_done
    add x3, x5, #8
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    ldr w8, [x19, x5]    // buf_ptr
    add x16, x19, x5    // buf_len
    ldr w2, [x16, #4]
    add x5, x5, #8
    sub w9, w9, #1
    cbz w2, wasi_dispatch_import.fdr_loop
    add x3, x8, x2
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval

    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    str x2, [x28, #-8]!
    mov w0, w4
    add x1, x19, x8
    call sys_read
    ldp x2, x10, [x28], #16
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cmp x8, #0
    b.mi wasi_dispatch_import.wasi_ret_einval
    add w10, w10, w8
    cmp x8, x2
    b.lo wasi_dispatch_import.fdr_done    // short read or EOF
    b wasi_dispatch_import.fdr_loop

wasi_dispatch_import.fdr_done:
    ldr w8, [x23, #24]    // nread_ptr
    add x3, x8, #4
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str w10, [x19, x8]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- fd_write(fd, iovs_ptr, iovs_len, nwritten_ptr) -> errno ----
wasi_dispatch_import.wasi_fd_write:
    ldr w8, [x23]    // fd
    cmp w8, #64    // cmp eax, WASI_MAX_FDS
    b.hs wasi_dispatch_import.wasi_ret_ebadf
    str w8, [x20, #-64]    // save wasi fd
    adrp x3, g_wasi_fd_map
    add x3, x3, :lo12:g_wasi_fd_map
    ldr w4, [x3, x8, lsl #2]    // host_fd
    cmp w4, #0
    b.mi wasi_dispatch_import.wasi_ret_ebadf

    ldr w5, [x23, #8]    // iovs_ptr
    ldr w9, [x23, #16]    // iovs_len
    mov w10, #0    // total_written
wasi_dispatch_import.fdw_loop:
    cbz w9, wasi_dispatch_import.fdw_done
    add x3, x5, #8
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    ldr w8, [x19, x5]    // buf_ptr
    add x16, x19, x5    // buf_len
    ldr w2, [x16, #4]
    add x5, x5, #8
    sub w9, w9, #1
    cbz w2, wasi_dispatch_import.fdw_loop
    add x3, x8, x2
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval

// fd == 1 (stdout): capture into g_wasi_stdout_buf
    ldr w14, [x20, #-64]
    cmp w14, #1
    b.eq wasi_dispatch_import.fdw_capture_stdout
// fd == 2 (stderr): accept cleanly without polluting stdout capture
    ldr w14, [x20, #-64]
    cmp w14, #2
    b.eq wasi_dispatch_import.fdw_count_only

// Regular file fd >= 5
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    mov w0, w4
    add x1, x19, x8
    call sys_write
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    cmp x8, #0
    b.mi wasi_dispatch_import.wasi_ret_einval
    add w10, w10, w8
    b wasi_dispatch_import.fdw_loop

wasi_dispatch_import.fdw_capture_stdout:
    add w10, w10, w2
    adrp x16, g_wasi_stdout_len
    ldr w3, [x16, :lo12:g_wasi_stdout_len]
    mov w1, #65535    // mov esi, (WASI_STDOUT_CAP - 1)
    subs w1, w1, w3    // remaining cap
    b.le wasi_dispatch_import.fdw_loop
    cmp w2, w1
    b.ls wasi_dispatch_import.fdw_cp_ok
    mov w2, w1
wasi_dispatch_import.fdw_cp_ok:
    adrp x0, g_wasi_stdout_buf
    add x0, x0, :lo12:g_wasi_stdout_buf
    add x0, x0, x3
    add x1, x19, x8
    stp x5, x4, [x28, #-16]!
    stp x10, x9, [x28, #-16]!
    stp x2, x3, [x28, #-16]!
    call mem_copy
    ldp x2, x3, [x28], #16
    ldp x10, x9, [x28], #16
    ldp x5, x4, [x28], #16
    add w3, w3, w2
    adrp x16, g_wasi_stdout_len
    str w3, [x16, :lo12:g_wasi_stdout_len]
    adrp x0, g_wasi_stdout_buf
    add x0, x0, :lo12:g_wasi_stdout_buf
    strb wzr, [x0, x3]
    b wasi_dispatch_import.fdw_loop

wasi_dispatch_import.fdw_count_only:
    add w10, w10, w2
    b wasi_dispatch_import.fdw_loop

wasi_dispatch_import.fdw_done:
    ldr w8, [x23, #24]    // nwritten_ptr
    add x3, x8, #4
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str w10, [x19, x8]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- fd_seek(fd, offset_i64, whence_i32, newoffset_ptr) -> errno ----
wasi_dispatch_import.wasi_fd_seek:
    ldr w8, [x23]    // fd
    cmp w8, #64    // cmp eax, WASI_MAX_FDS
    b.hs wasi_dispatch_import.wasi_ret_ebadf
    adrp x3, g_wasi_fd_map
    add x3, x3, :lo12:g_wasi_fd_map
    ldr w0, [x3, x8, lsl #2]    // host_fd
    cmp w0, #0
    b.mi wasi_dispatch_import.wasi_ret_ebadf
    cmp w8, #3
    b.lo wasi_dispatch_import.wasi_ret_espipe

    ldr x1, [x23, #8]    // offset (i64)
    ldr w2, [x23, #16]    // whence (0=SET, 1=CUR, 2=END)
    call sys_lseek
    cmp x8, #0
    b.mi wasi_dispatch_import.wasi_ret_einval

    ldr w3, [x23, #24]    // newoffset_ptr
    add x2, x3, #8
    ldr x15, [x20, #-56]
    cmp x2, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str x8, [x19, x3]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- fd_close(fd) -> errno ----
wasi_dispatch_import.wasi_fd_close:
    ldr w8, [x23]
    cmp w8, #64    // cmp eax, WASI_MAX_FDS
    b.hs wasi_dispatch_import.wasi_ret_ebadf
    cmp w8, #5
    b.lo wasi_dispatch_import.wasi_ret_esuccess
    adrp x3, g_wasi_fd_map
    add x3, x3, :lo12:g_wasi_fd_map
    ldr w0, [x3, x8, lsl #2]
    cmp w0, #0
    b.mi wasi_dispatch_import.wasi_ret_ebadf
    mov w14, #-1
    str w14, [x3, x8, lsl #2]
    call sys_close
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- clock_time_get(clock_id, precision_i64, time_out_ptr) -> errno ----
wasi_dispatch_import.wasi_clock_time_get:
    ldr w8, [x23]    // 0=REALTIME, 1=MONOTONIC
    mov w0, #0    // mov edi, CLOCK_REALTIME
    cmp w8, #1
    b.ne wasi_dispatch_import.ctg_go
    mov w0, #1    // mov edi, CLOCK_MONOTONIC
wasi_dispatch_import.ctg_go:
    mov x1, x28
    call sys_clock_gettime
    ldr x8, [x28]    // tv_sec
    movz x13, #0xca00
    movk x13, #0x3b9a, lsl #16
    mul x8, x8, x13
    ldr x15, [x28, #8]    // tv_nsec
    add x8, x8, x15
    ldr w3, [x23, #16]    // time_out_ptr
    add x2, x3, #8
    ldr x15, [x20, #-56]
    cmp x2, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str x8, [x19, x3]
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- random_get(buf_ptr, buf_len) -> errno ----
wasi_dispatch_import.wasi_random_get:
    ldr w8, [x23]    // buf_ptr
    ldr w1, [x23, #8]    // buf_len
    add x3, x8, x1
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    add x0, x19, x8
    mov w2, #0
    call sys_getrandom
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- sched_yield() -> errno ----
wasi_dispatch_import.wasi_sched_yield:
    call sys_sched_yield
    b wasi_dispatch_import.wasi_ret_esuccess

// ---- poll_oneoff(in, out, nsubs, nevents_ptr) -> errno ----
wasi_dispatch_import.wasi_poll_oneoff:
    ldr w8, [x23, #24]
    add x3, x8, #4
    ldr x15, [x20, #-56]
    cmp x3, x15
    b.hi wasi_dispatch_import.wasi_ret_einval
    str wzr, [x19, x8]
    b wasi_dispatch_import.wasi_ret_esuccess

// ============================================================================
// Common Return Paths
// ============================================================================
wasi_dispatch_import.wasi_ret_esuccess:
    mov w8, #0
    b wasi_dispatch_import.ret_val_ok
wasi_dispatch_import.wasi_ret_ebadf:
    mov w8, #8    // mov eax, WASI_EBADF
    b wasi_dispatch_import.ret_val_ok
wasi_dispatch_import.wasi_ret_einval:
    mov w8, #28    // mov eax, WASI_EINVAL
    b wasi_dispatch_import.ret_val_ok
wasi_dispatch_import.wasi_ret_enoent:
    mov w8, #44    // mov eax, WASI_ENOENT
    b wasi_dispatch_import.ret_val_ok
wasi_dispatch_import.wasi_ret_enosys:
    mov w8, #52    // mov eax, WASI_ENOSYS
    b wasi_dispatch_import.ret_val_ok
wasi_dispatch_import.wasi_ret_espipe:
    mov w8, #70    // mov eax, WASI_ESPIPE
    b wasi_dispatch_import.ret_val_ok

wasi_dispatch_import.ret_zero_ok:
    mov w8, #0
wasi_dispatch_import.ret_val_ok:
    cbz x24, wasi_dispatch_import.ret_ok
    str x8, [x24]
wasi_dispatch_import.ret_ok:
    mov w8, #0
wasi_dispatch_import.epilogue:
    add x28, x28, #200
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
